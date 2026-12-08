# /// script
# requires-python = ">=3.11"
# dependencies = ["google-genai>=3.5.0", "pillow>=10.0.0"]
# ///
"""
Candy Bunny Tower (兔兔们的糖果屋) — Official 3-Model Google AI Studio Production Pipeline.

Strictly uses the official `google-genai >= 3.5.0` Interactions API (`client.interactions.create`):
  1. Nano Banana 2.1   (`gemini-nano-banana-2.1`) — Style-anchored 2D storybook sprites & floors
     + automatic flood-fill chroma-key cutout via `tools/process_sprites.py`.
  2. Lyria 3.5         (`lyria-3.5`)              — 6 healing BGM & kitchen ASMR soundscapes.
  3. Gemini 3.8 Flash  (`gemini-3.8-flash-tts`)   — 16 expressive Chinese bunny & NPC voice lines
     using verified `speech_metadata` annotations + inline vocal tags.

Usage:
  uv run tools/gemini_studio_pipeline.py --check
  uv run tools/gemini_studio_pipeline.py --dry-run
  uv run tools/gemini_studio_pipeline.py --only tts
  uv run tools/gemini_studio_pipeline.py --only music
  uv run tools/gemini_studio_pipeline.py --only images --category bunnies --limit 5
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import os
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

# Ensure clean UTF-8 output on Windows PowerShell consoles
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
DATA_DIR = PROJECT_ROOT / "data"
ART_DIR = PROJECT_ROOT / "assets" / "art"
AUDIO_DIR = PROJECT_ROOT / "assets" / "audio"
STYLE_REF_PATHS = [
    PROJECT_ROOT / "docs" / "style_references" / "ref_01.jpg",
    PROJECT_ROOT / "docs" / "style_references" / "ref_05.jpg",
]

# Official 3-Model IDs (Interactions API)
MODEL_IMAGE = "gemini-nano-banana-2.1"
MODEL_MUSIC = "lyria-3.5"
MODEL_TTS = "gemini-3.8-flash-tts"

# Style Bible prompt anchors matching docs/style_references/ref_01.jpg & ref_05.jpg
STYLE_PREFIX_SPRITE = (
    "Match the exact cozy Japanese storybook 2D hand-drawn illustration style of the two attached "
    "reference images: Cinnamoroll x Starbucks pastel crayon aesthetic blended with Usagi Shima "
    "chibi softness. Thick slightly uneven warm cocoa brown outlines (#6D4C3D), never pure black lines. "
    "Soft pastel gouache & watercolor shading in buttercream (#FFF5E4), mint sage (#DCECE5), "
    "strawberry macaron pink (#F9B8CE), caramel wood (#D6A577), and starlight yellow (#FFE28A). "
    "Front-facing 2.5D orthographic dollhouse view, gentle cozy lighting, zero cast ground shadow, "
    "no text, no letters, no watermark. Centered single object with generous margin completely "
    "isolated on a flat uniform vivid chroma-key green background (#00FF00) for clean cutout. "
)

STYLE_PREFIX_STICKER = (
    "Match the exact cozy Japanese storybook kawaii Kamio stationery die-cut sticker style of the "
    "two attached reference images. Thick warm cocoa brown hand-drawn outlines (#6D4C3D), creamy "
    "pastel gouache shading with glossy candy highlights, surrounded by a clean uniform 4px crisp "
    "white die-cut sticker outline (#FFFFFF). Centered single collectible icon with generous margin "
    "isolated on a flat uniform vivid chroma-key green background (#00FF00), no text, no watermark. "
)

STYLE_PREFIX_BG = (
    "Match the exact cozy Japanese storybook 2D cutaway dollhouse style of the two attached "
    "reference images. Thick hand-drawn warm cocoa brown crayon outlines (#6D4C3D), never black ink. "
    "Soft pastel gouache & watercolor wash, 2.5D orthographic front cross-section with zero "
    "perspective warp, warm wooden floor planks strictly aligned along the bottom 16% horizontal "
    "baseline, uncluttered center area ready for placing bunnies and craft stations, no characters, "
    "no UI, no text, no watermark. "
)

NEGATIVE_SUFFIX = (
    " Avoid 3D render, Blender, glossy plastic toy, realistic photo, sharp sterile vector, pure "
    "black outlines, dark gritty shadows, neon oversaturation, cropped edges, text, or watermarks."
)


# ==============================================================================
# JOB DATACLASSES
# ==============================================================================

@dataclass
class ImageJob:
    job_id: str
    category: str
    label_cn: str
    output_path: Path
    prompt: str
    mode: str  # "sprite" (chroma cutout) or "background" (aspect crop)
    aspect_ratio: str = "1:1"
    image_size: str = "1K"
    target_size: int = 384
    target_w: int = 720
    target_h: int = 360


@dataclass
class MusicJob:
    job_id: str
    label_cn: str
    output_path: Path
    bpm: int
    key_sig: str
    prompt: str


@dataclass
class TtsJob:
    job_id: str
    label_cn: str
    output_path: Path
    voice: str
    style: str
    text: str


@dataclass
class PipelineStats:
    planned: int = 0
    generated: int = 0
    skipped: int = 0
    failed: int = 0
    errors: list[str] = field(default_factory=list)


# ==============================================================================
# CURATED ART DESCRIPTIONS (Aligned 1:1 with data/*.json IDs)
# ==============================================================================

BUNNY_VISUAL_HINTS: dict[str, str] = {
    "lop_cinnamoroll": "fluffy snow-cream Holland lop bunny with extra long cloud-like floppy ears, tiny pastel mint cafe bow, rosy strawberry blush",
    "lop_cream": "chubby warm buttercream Holland lop bunny with soft drooping ears, cozy rosy cheeks, tiny tucked paws",
    "strawberry_cream": "adorable pastel strawberry-milk pink upright-eared bunny with cream belly patch and pink berry ear tips",
    "caramel_pudding": "chubby golden caramel-pudding lop bunny with warm biscuit-brown ear tips and a fluffy caramel tuft on its head",
    "blueberry_mochi": "round squishy pastel periwinkle-blueberry mochi bunny with upright ears and rosy pink cheeks holding a tiny blueberry smile",
    "matcha_mochi": "peaceful soft pastel matcha-green lop bunny with creamy white cheeks and a tiny tea-leaf tuft",
    "sakura_cloud": "extra fluffy pastel cherry-blossom pink lop bunny with cloud-puffy ears and tiny sakura petal motif on one ear",
    "dark_truffle": "velvety warm cocoa-brown upright-eared bunny with creamy caramel inner ears, rosy blush, and elegant pastry-chef charm",
    "honey_cheese": "cheerful golden honey-cream upright-eared bunny with warm butter-yellow ear tips and happy sparkling dot eyes",
    "starry_violet": "dreamy pastel lavender-violet fluffy lop bunny with tiny pale golden star freckles on its long soft ears",
    "mint_soda": "breezy pastel mint-soda upright-eared bunny with snow-cream tummy and tiny sparkling fizz-bubble vibe",
    "taro_boba": "sweet pastel taro-milk purple lop bunny with chubby mochi cheeks and tiny dark-caramel boba-dot ribbon",
    "seasalt_foam": "dreamy pastel sky-blue and creamy-white fluffy lop bunny looking soft as sea-salt milk foam",
    "rose_glass": "graceful blush-rose pink upright-eared bunny with soft dusty-rose ear tips and tiny vintage pastel ribbon",
    "lemon_fizz": "lively pastel lemon-cream upright-eared bunny with sunny yellow ear tips and playful cheerful expression",
    "goldleaf_star": "royal warm vanilla-cream fluffy lop bunny adorned with delicate sparkling gold-leaf star accents on its ears and soft golden aura",
}

STATION_VISUAL_HINTS: dict[str, str] = {
    "master_hard_candy": "cozy copper candy-boiling stove cauldron bubbling with glossy amber-pink melted sugar on caramel-wood hearth with tiny ladle and sugar jars",
    "master_gummy": "pastel wooden gummy-making counter with translucent bear and star jelly molds filled with bouncy pink and mint gummies and fruit syrup pitcher",
    "master_chocolate": "miniature tiered cream-and-cocoa warm chocolate tempering fountain flowing into heart-shaped bonbon molds with wooden spatula",
    "ing_apple": "miniature caramel-wood apple slicing prep bench with pink gingham cloth, basket of glossy hand-drawn red apples, cutting board and caramel dip pot",
    "ing_strawberry": "miniature caramel-wood chopping station with pink gingham cloth, woven basket of plump hand-drawn strawberries, wooden cutting board and toy pastry knife",
    "ing_honey": "storybook wooden honey-extraction stand with dripping golden honeycomb frame, pastel-yellow hand-crank honey spinner barrel and gingham-capped honey jars",
    "ing_caramel": "vintage cream-enamel and copper hand-crank caramel sugar roaster drum with wooden scoop of amber caramel cubes and cane sugar basket",
    "ing_mint": "cozy pastel-mint botanical candy prep table with ceramic mortar and wooden pestle, potted fresh mint sprigs and glass bottle of mint essence",
    "ing_lemon": "sunny pastel-yellow wooden citrus stand with cute brass hand-lever juicer, wicker crate of plump hand-drawn lemons and sparkling lemonade pitcher",
    "ing_cherry": "charming pastel-cream wooden berry counter with woven tray of ruby-pink twin cherries, miniature brass cherry pitter and glass cherry-glaze jar",
    "ing_vanilla_cream": "patisserie whipping stand with chubby pastel-mint stand mixer overflowing with snow-white whipped cream peaks, vanilla pods and striped piping bag",
    "ing_peach": "soft-pink wooden fruit craft bench with basket of fuzzy blush Japanese white peaches, ceramic bowl of peach slices and glass peach nectar jar",
    "ing_blueberry": "rustic pastel-lavender wooden sorting tray lined with lace paper heaped with plump powder-blue blueberries and miniature brass balance scale",
    "ing_matcha": "Japanese storybook stone tea-grinding mill on low caramel-wood table dusted with pastel matcha green powder, bamboo chasen whisk and ceramic tea caddy",
    "ing_hazelnut": "rounded cream-clay storybook tabletop roasting oven with warm glowing arched glass door, tray of golden hazelnuts and checkered mini oven mitt",
    "ing_grape": "pastel-lavender wooden vineyard confectionery press with woven basket of plump translucent purple grapes and glass grape-syrup carafe",
    "ing_lychee": "delicate blush-pink wooden fruit counter with porcelain bowl of rosy translucent lychees, tiny silver peeler and floral syrup bottle",
    "ing_brown_sugar": "warm caramel-wood sugarcane simmering table with bundled cane stalks, miniature iron molasses pan and amber brown-sugar pearl jar",
    "ing_raspberry": "sweet berry-pink wooden pastry station with lace-lined crate of juicy pastel raspberries, tiny brass jam strainer and berry coulis pitcher",
    "ing_oat_milk": "cozy cream-wood grain frothing bar with miniature ceramic oat-milk pitcher, golden oat sheaves tied with ribbon and cute milk whisk",
    "ing_cinnamon": "warm autumnal bakery spice bench with tied bundles of cinnamon sticks, cute wooden spice grinder and tiny cinnamon-sugar shaker",
    "ing_pineapple": "sunny tropical honey-wood fruit table with carved pastel golden pineapple, sliced pineapple rings on wooden board and tropical nectar jar",
}

FLOOR_VISUAL_HINTS: dict[int, str] = {
    1: "Floor 1 Mint Cream Candy Lobby: alternating pastel mint (#DCECE5) and buttercream (#FFF5E4) vertical striped wallpaper, two arched wooden windows showing sunny treetops with gentle morning sunbeams, caramel wooden plank floor, hanging pastel candy ornaments from top wooden beam",
    2: "Floor 2 Caramel Pudding Bakery Workshop: warm caramel gingham and buttercream wainscoting wallpaper (#FBF0DC, #F2DFC4), warm arched bakery windows with cozy bread-oven brick accents on far sides, honey-walnut wooden plank floor, hanging copper pastry pans and cinnamon garlands along ceiling beam",
    3: "Floor 3 Strawberry Cream Berry Orchard: soft blush strawberry pink (#FFF0F4, #FADCE5) scalloped wallpaper with tiny berry motifs, arched sunlit windows framing pink cherry blossoms and clouds, warm rose-wood plank floor, pastel macaron bunting along top wooden beam",
    4: "Floor 4 Matcha Forest Tea Loft: serene pastel matcha-sage (#F3F8EE, #DCEAD3) and cream wood-panelled shoji-inspired dollhouse interior, arched windows overlooking peaceful sunlit bamboo and garden leaves, warm natural wood floor, hanging ceramic wind chimes along ceiling beam",
    5: "Floor 5 Oat & Brown Sugar Confectionery: cozy warm oat-milk cream (#F9F1E6, #EBDAC5) plaster wall with rustic caramel timber beams, tall arched cafe windows with soft afternoon honey light, warm chestnut wooden floor, hanging glass sugar jars and dried wheat garlands",
    6: "Floor 6 Tropical Sunroom Conservatory: airy butter-yellow (#FFF8E1, #FCEBB8) greenhouse glass-arch conservatory wall with pastel botanical trims, sunlit leafy canopy outside arched panes, warm golden-oak plank floor, hanging citrus and starlight lanterns along upper beam",
    7: "Floor 7 Sea-Salt Cheese Patisserie Bar: breezy pastel sky-blue (#EFF7FA, #D8ECF3) beadboard wall with crisp cream trim, porthole-arched coastal windows overlooking fluffy clouds, honey-caramel wooden floor, hanging glass bell jars and sea-salt ribbons",
    8: "Floor 8 Rose & Taro Botanical Garden: dreamy pastel lilac-lavender (#F8F0FA, #E8DAF2) floral striped wall with delicate rose vines, tall arched garden windows framed in pink petals, warm rosy-wood plank floor, hanging dried rose garlands",
    9: "Floor 9 Sakura & Osmanthus Tea Pavilion: soft blossom-blush (#FFF3F0, #FBE0DA) Japanese patisserie wall with warm lattice wood trim, arched windows showing drifting sakura and golden osmanthus, cedar plank floor, hanging pastel paper lanterns",
    10: "Floor 10 Citrus Starlight Attic: sunny tangerine-cream (#FFF7E8, #FDE5BC) cozy attic walls with slanted caramel rafters, arched gable windows glowing with golden-hour light, warm oak planks, hanging dried orange slices and star bunting",
    11: "Floor 11 Lavender Midsummer Dream Loft: soothing soft lavender (#F4F0FC, #E3D9F7) scalloped storybook wall, arched twilight windows overlooking starlit meadows, warm walnut-cream floor, hanging lavender sachets and fairy-light strings",
    12: "Floor 12 Starry Ruby Observatory: twilight pastel periwinkle (#F0EEF9, #DDD6F3) observatory wall with brass star charts and arched skylight windows showing twinkling constellations, rich warm wood floor, hanging ruby crystal prisms",
    13: "Floor 13 Mocha Roastery Coffee Loft: cozy roasted-latte cream (#F6EDE2, #E5D3BE) brick-and-timber cafe loft wall, tall arched bistro windows with warm morning espresso glow, rich mocha-wood plank floor, hanging copper coffee kettles",
    14: "Floor 14 Summer Tropical Orchard Veranda: warm peach-apricot cream (#FFF5E8, #FCDFC2) sunlit terrace interior with louvered wooden shutters, wide arched windows showing lush tropical fruit trees, golden teak floor, hanging fruit-slice bunting",
    15: "Floor 15 Cocoa Praline & Chestnut Cellar: inviting chestnut-cream (#F5ECE4, #E4D2C1) artisanal chocolate atelier wall with curved wood shelving, arched amber windows, warm cocoa-oak planks, hanging truffle ribbons and nut garlands",
    16: "Floor 16 Violet & Snow Pear Conservatory: graceful wisteria-lavender (#F6F0FA, #E5D7F4) glasshouse atelier wall with delicate pear-blossom trim, arched misty-garden windows, pale rosewood planks, hanging crystal sugar chimes",
    17: "Floor 17 Earl Grey Afternoon Tea Salon: refined pastel sage-mint (#EEF6F2, #D6E9E0) Victorian patisserie parlor wallpaper with cream molding, tall arched tea-salon windows, warm honey-oak floor, hanging porcelain teacup ornaments",
    18: "Floor 18 Celestial Cloud Sugar Dome: ethereal cloud-periwinkle (#F2F0FC, #DCE3FA) vaulted penthouse dome with pastel rainbow glass arches opening onto starry cotton-candy clouds, pearlescent rosewood floor, hanging crescent-moon lanterns",
}


# ==============================================================================
# 6 BESPOKE LYRIA 3.5 TRACKS (BGM + ASMR SOUNDSCAPE)
# ==============================================================================

MUSIC_JOBS: list[MusicJob] = [
    MusicJob(
        job_id="bgm_spring_day",
        label_cn="春日白天主旋律（玉桂糖果屋）",
        output_path=AUDIO_DIR / "bgm" / "bgm_spring_day.wav",
        bpm=78,
        key_sig="C Major",
        prompt=(
            "Cozy healing Japanese storybook idle-game background music at 78 BPM in C Major. "
            "Gentle sparkling music box and celesta melody woven with warm fingerpicked acoustic "
            "nylon-string guitar, soft felt upright piano Major-9th chords, delicate wooden kalimba "
            "accents, and ultra-subtle warm vinyl crackle. Sunny pastel cherry-blossom candy cafe "
            "atmosphere, relaxed, loop-friendly steady gentle flow, zero harsh percussion, no drums, "
            "strictly instrumental only, no vocals, no lyrics."
        ),
    ),
    MusicJob(
        job_id="bgm_night_lullaby",
        label_cn="星夜治愈摇篮曲（全季夜晚）",
        output_path=AUDIO_DIR / "bgm" / "bgm_night_lullaby.wav",
        bpm=72,
        key_sig="F Major",
        prompt=(
            "Ultra-soothing dreamy nighttime lullaby background music for a cute pastel bunny "
            "candy treehouse at 72 BPM in F Major. Intimate soft felt piano chords with warm "
            "low-pass tone, delicate slow music box melody, feathery celesta starlight harmonics, "
            "whisper-soft acoustic guitar resonance, and faint cozy vinyl warmth. Deeply peaceful "
            "sleep-friendly starry attic mood, seamless loop-friendly phrasing, zero percussion, "
            "no drums, strictly instrumental only, no vocals, no lyrics."
        ),
    ),
    MusicJob(
        job_id="bgm_rainy_cozy",
        label_cn="细雨窗边慢调（雨天专属）",
        output_path=AUDIO_DIR / "bgm" / "bgm_rainy_cozy.wav",
        bpm=74,
        key_sig="Eb Major",
        prompt=(
            "Cozy rainy afternoon candy-shop lo-fi storybook background music at 74 BPM in Eb Major. "
            "Warm mellow Rhodes felt electric piano Major-9th chords, tender nylon-string acoustic "
            "guitar arpeggios, delicate music-box raindrop plucks, soft kalimba echoes, and gentle "
            "warm vinyl crackle texture. Comforting sheltered window-rain mood, loop-friendly steady "
            "energy, zero harsh drums or cymbals, strictly instrumental only, no vocals, no lyrics."
        ),
    ),
    MusicJob(
        job_id="bgm_winter_bell",
        label_cn="冬雪八音盒圆舞曲（冬日专属）",
        output_path=AUDIO_DIR / "bgm" / "bgm_winter_bell.wav",
        bpm=80,
        key_sig="D Major",
        prompt=(
            "Dreamy winter candy-house waltz background music in 3/4 time at 80 BPM in D Major. "
            "Delicate music box and crystalline celesta melody, warm felt piano accompaniment, "
            "soft pizzicato strings, gentle acoustic nylon guitar, and ultra-delicate subtle winter "
            "bell shimmer. Cozy fireplace snowy storybook afternoon mood, loop-friendly graceful "
            "cadence, zero harsh percussion, strictly instrumental only, no vocals, no lyrics."
        ),
    ),
    MusicJob(
        job_id="bgm_arcade_cute",
        label_cn="复古糖果街机萌系小游戏",
        output_path=AUDIO_DIR / "bgm" / "bgm_arcade_cute.wav",
        bpm=86,
        key_sig="C Major",
        prompt=(
            "Adorable pastel cozy candy-arcade minigame background music at 86 BPM in C Major. "
            "Playful cheerful toy piano, rounded bouncy wooden marimba, sparkling kalimba and "
            "music box harmonies with very soft warm retro-bell tones (never piercing or shrill). "
            "Sweet whimsical kawaii charm, clean loop-friendly groove, zero harsh snare or heavy "
            "drums, strictly instrumental only, no vocals, no lyrics."
        ),
    ),
    MusicJob(
        job_id="ambient_candy_kitchen_asmr",
        label_cn="糖果屋厨房治愈 ASMR 音景",
        output_path=AUDIO_DIR / "ambient" / "ambient_candy_kitchen_asmr.wav",
        bpm=72,
        key_sig="C Major",
        prompt=(
            "Ultra-gentle cozy ASMR ambient soundscape for a miniature storybook bunny candy kitchen "
            "at 72 BPM. Feather-light warm felt-piano sustained halo and whisper-quiet distant "
            "celesta chime droplets over soothing warm vinyl hush, soft wood-hearth warmth, and "
            "calm bakery room ambiance. Extremely minimal, non-intrusive, seamless loop-friendly "
            "ambient bed, zero beat, zero percussion, strictly instrumental ambient only, no vocals."
        ),
    ),
]


# ==============================================================================
# 16 ADORABLE CHINESE BUNNY & NPC VOICE LINES (Gemini 3.8 Flash TTS)
# Uses verified prebuilt studio voices + speech_metadata.style + English inline tags
# ==============================================================================

TTS_JOBS: list[TtsJob] = [
    TtsJob(
        job_id="voice_welcome",
        label_cn="欢迎回到糖果屋（开场问候）",
        output_path=AUDIO_DIR / "voice" / "voice_welcome.wav",
        voice="Leda",
        style="warm, cheerful, gentle storybook smile",
        text="<giggle> 欢迎回到兔兔们的糖果屋！<short pause> 今天的焦糖香气超级甜哦！",
    ),
    TtsJob(
        job_id="voice_bunny_happy_01",
        label_cn="抚摸兔兔开心回应 #1",
        output_path=AUDIO_DIR / "voice" / "voice_bunny_happy_01.wav",
        voice="Leda",
        style="joyful, playful, affectionate",
        text="<giggle> 嘻嘻，贴贴！耳朵软软的好舒服呀！",
    ),
    TtsJob(
        job_id="voice_bunny_happy_02",
        label_cn="抚摸兔兔开心回应 #2",
        output_path=AUDIO_DIR / "voice" / "voice_bunny_happy_02.wav",
        voice="Zephyr",
        style="cheerful, bright, upbeat",
        text="<laugh> 哇，好开心！<short pause> 今天也要努力熬出最甜的糖果！",
    ),
    TtsJob(
        job_id="voice_bunny_happy_03",
        label_cn="抚摸兔兔开心回应 #3",
        output_path=AUDIO_DIR / "voice" / "voice_bunny_happy_03.wav",
        voice="Achernar",
        style="soft, cozy, warm and tender",
        text="<chuckle> 呼噜呼噜，被你摸头感觉整个糖果塔都变暖啦！",
    ),
    TtsJob(
        job_id="voice_candy_ready",
        label_cn="新鲜糖果出锅提醒",
        output_path=AUDIO_DIR / "voice" / "voice_candy_ready.wav",
        voice="Laomedeia",
        style="excited, bright, cheerful",
        text="<cheer> 叮咚！香喷喷的新鲜糖果出锅啦，<short pause> 快来尝一颗吧！",
    ),
    TtsJob(
        job_id="voice_photo_cheese",
        label_cn="拍立得拍照工坊喊茄子",
        output_path=AUDIO_DIR / "voice" / "voice_photo_cheese.wav",
        voice="Leda",
        style="playful, cheerful, clear pacing",
        text="准备好了吗？一、二、三！<short pause> <giggle> 茄子！完美定格！",
    ),
    TtsJob(
        job_id="voice_order_thanks",
        label_cn="客人完成星愿订单感谢",
        output_path=AUDIO_DIR / "voice" / "voice_order_thanks.wav",
        voice="Sulafat",
        style="warm, grateful, gentle smile",
        text="<sigh> 哇，这颗糖果甜到心里去了！<short pause> 谢谢店长兔，下次我还来哦！",
    ),
    TtsJob(
        job_id="voice_travel_back",
        label_cn="旅行兔兔归来报喜",
        output_path=AUDIO_DIR / "voice" / "voice_travel_back.wav",
        voice="Aoede",
        style="breezy, enthusiastic, happy",
        text="<cheer> 我旅行回来啦！<short pause> 快看我带回来的明信片和特产小糖果！",
    ),
    TtsJob(
        job_id="voice_gacha_wow",
        label_cn="扭蛋机抽出稀有立牌吧唧",
        output_path=AUDIO_DIR / "voice" / "voice_gacha_wow.wav",
        voice="Zephyr",
        style="amazed, joyful, sparkling excitement",
        text="<gasp> 哇塞！金光闪闪的稀有珍藏！<short pause> <laugh> 今天的运气爆棚啦！",
    ),
    TtsJob(
        job_id="voice_night_goodnight",
        label_cn="星夜入夜轻声晚安",
        output_path=AUDIO_DIR / "voice" / "voice_night_goodnight.wav",
        voice="Vindemiatrix",
        style="gentle, sleepy whisper, soothing lullaby",
        text="<yawn> 星星都亮起来啦……<short pause> 晚安哦，愿你今晚梦到棉花糖云朵。",
    ),
    TtsJob(
        job_id="voice_rain_cozy",
        label_cn="细雨天气治愈感叹",
        output_path=AUDIO_DIR / "voice" / "voice_rain_cozy.wav",
        voice="Achernar",
        style="soft, calm, cozy relaxed",
        text="<sigh> 外面下起温柔的小雨啦，<short pause> 在暖烘烘的糖果屋里听雨最治愈了。",
    ),
    TtsJob(
        job_id="voice_station_upgrade",
        label_cn="工坊升级成功庆祝",
        output_path=AUDIO_DIR / "voice" / "voice_station_upgrade.wav",
        voice="Laomedeia",
        style="upbeat, celebratory, cheerful",
        text="<cheer> 叮铃铃！工坊升级成功！<short pause> 糖果香气翻倍啦！",
    ),
    TtsJob(
        job_id="voice_floor_unlock",
        label_cn="解锁新楼层欢呼",
        output_path=AUDIO_DIR / "voice" / "voice_floor_unlock.wav",
        voice="Zephyr",
        style="excited, bright, joyful",
        text="<gasp> 新楼层开业啦！<short pause> <laugh> 我们的糖果高塔又长高了一层！",
    ),
    TtsJob(
        job_id="voice_bunny_feed",
        label_cn="喂食马卡龙提升好感度",
        output_path=AUDIO_DIR / "voice" / "voice_bunny_feed.wav",
        voice="Leda",
        style="delighted, sweet, warm",
        text="<giggle> 嗯唔，好好吃的马卡龙！<short pause> 感觉好感度满满升上去啦！",
    ),
    TtsJob(
        job_id="voice_arcade_start",
        label_cn="糖果复古游戏机开局语音",
        output_path=AUDIO_DIR / "voice" / "voice_arcade_start.wav",
        voice="Puck",
        style="upbeat, energetic, playful",
        text="<cheer> 复古糖果街机启动！<short pause> 准备好冲击今日最高分了吗？",
    ),
    TtsJob(
        job_id="voice_offline_welcome",
        label_cn="离线挂机收益欢迎语",
        output_path=AUDIO_DIR / "voice" / "voice_offline_welcome.wav",
        voice="Sulafat",
        style="warm, welcoming, affectionate",
        text="<chuckle> 你不在的时候，小兔们也乖乖熬了好多糖果呢，<short pause> 快来收下这份甜蜜惊喜吧！",
    ),
]


# ==============================================================================
# DATA-DRIVEN IMAGE MANIFEST BUILDER
# ==============================================================================

def _load_json(filename: str) -> dict[str, Any]:
    path = DATA_DIR / filename
    if not path.exists():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))


def build_image_jobs(category_filter: str = "all") -> list[ImageJob]:
    jobs: list[ImageJob] = []

    # 1. Bunnies (all 50 breeds from data/bunnies.json)
    if category_filter in ("all", "bunnies"):
        bunnies_data = _load_json("bunnies.json")
        for breed in bunnies_data.get("breeds", []):
            bid = str(breed["id"])
            cn_name = str(breed.get("name", bid))
            ear_style = str(breed.get("ear_style", "lop"))
            fur_hex = str(breed.get("fur_color_hex", "#FFF5E4"))
            ear_hex = str(breed.get("ear_inner_hex", "#FAD4E0"))
            acc_hex = str(breed.get("accent_hex", "#DCECE5"))
            hint = BUNNY_VISUAL_HINTS.get(
                bid,
                f"adorable chubby chibi storybook bunny ({cn_name}) in soft pastel fur {fur_hex}, "
                f"inner ears {ear_hex}, accent motif {acc_hex}, {ear_style} ears and rosy blush",
            )
            prompt = (
                f"{STYLE_PREFIX_SPRITE}"
                f"Single adorable chubby chibi bunny character standing facing front, no clothes, "
                f"tiny tucked paws, warm brown dot eyes, cute round Usagi Shima mochi silhouette: {hint}."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"bunny_{bid}",
                category="bunnies",
                label_cn=f"兔兔 · {cn_name}",
                output_path=ART_DIR / "bunnies" / f"{bid}.png",
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=384,
            ))

    # 2. All Production Stations (3 master + 63 ingredient = 66 stations across Floors 1-18)
    if category_filter in ("all", "stations"):
        stations_data = _load_json("stations.json")
        all_stations = stations_data.get("master_stations", []) + stations_data.get("ingredient_stations", [])
        for st in all_stations:
            sid = str(st["id"])
            floor_idx = int(st.get("floor_index", 1))
            cn_name = str(st.get("name", sid))
            origin = str(st.get("cats_and_soup_origin", ""))
            hint = STATION_VISUAL_HINTS.get(
                sid,
                f"miniature storybook pastel candy craft bench themed around {cn_name} ({sid.replace('ing_', '')}, "
                f"inspired by {origin}) in warm pastel color {st.get('color_hex', '#F9B8CE')} with wooden counter and jars",
            )
            prompt = (
                f"{STYLE_PREFIX_SPRITE}"
                f"Cute miniature candy-making workshop station, 2.5D orthographic front view with flat "
                f"wooden base aligned neatly at bottom: {hint}."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"station_{sid}",
                category="stations",
                label_cn=f"工坊 · {cn_name} ({floor_idx}F)",
                output_path=ART_DIR / "stations" / f"{sid}.png",
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=384,
            ))

    # 3. All 59 Candy-Bunny Rest Facilities (data/rest_stations.json)
    if category_filter in ("all", "rest"):
        rest_data = _load_json("rest_stations.json")
        for rest in rest_data.get("rest_stations", []):
            rid = str(rest["id"])
            cn_name = str(rest.get("name", rid))
            fidx = int(rest.get("floor_index", 1))
            anim_style = str(rest.get("anim_style", "nap"))
            accent_hex = str(rest.get("accent_hex", "#FAD4E2"))
            desc_cn = str(rest.get("desc", ""))
            art_rel = str(rest.get("art_path", f"rest/{rid}.png"))
            prompt = (
                f"{STYLE_PREFIX_SPRITE}"
                f"Cute miniature cozy bunny rest & play facility ({cn_name}, theme {rid.replace('rest_', '')}, "
                f"activity style {anim_style}) in soft pastel palette around {accent_hex}, 2.5D orthographic "
                f"dollhouse front view with flat base neatly aligned at bottom, no characters inside, "
                f"inspired by '{desc_cn}'."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"rest_{rid}",
                category="rest",
                label_cn=f"休息站 · {cn_name} ({fidx}F)",
                output_path=ART_DIR / art_rel,
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=384,
            ))

    # 4. All 192 Unique Candies (die-cut Kamio candy stickers from data/stations.json)
    if category_filter in ("all", "candies"):
        stations_data = _load_json("stations.json")
        all_stations = stations_data.get("master_stations", []) + stations_data.get("ingredient_stations", [])
        seen_candies: set[str] = set()
        line_styles = {
            "hard_candy": "glossy translucent pastel hard candy bonbon / swirled glass lollipop with starlight highlight",
            "gummy": "bouncy translucent sugar-dusted kawaii fruit jelly gummy candy with soft squishy gleam",
            "chocolate": "artisanal patisserie chocolate truffle bonbon drizzled with pastel icing and sugar star",
        }
        for st in all_stations:
            sid = str(st["id"])
            for candy in st.get("candies", []):
                cid = str(candy["id"])
                if cid in seen_candies:
                    continue
                seen_candies.add(cid)
                cn_name = str(candy.get("name", cid))
                mline = str(candy.get("master_line", "hard_candy"))
                color_hex = str(candy.get("color_hex", "#F9B8CE"))
                style_desc = line_styles.get(mline, line_styles["hard_candy"])
                prompt = (
                    f"{STYLE_PREFIX_STICKER}"
                    f"Single adorable Japanese confectionery candy icon ({cn_name}, flavor theme {sid.replace('ing_', '').replace('master_', '')}): "
                    f"{style_desc} in soft pastel palette around {color_hex}."
                    f"{NEGATIVE_SUFFIX}"
                )
                jobs.append(ImageJob(
                    job_id=f"candy_{cid}",
                    category="candies",
                    label_cn=f"糖果 · {cn_name}",
                    output_path=ART_DIR / "candies" / f"{cid}.png",
                    prompt=prompt,
                    mode="sprite",
                    aspect_ratio="1:1",
                    target_size=256,
                ))

    # 5. All 60 Original Candy Fish Species (data/fish_aquarium.json)
    if category_filter in ("all", "fish"):
        fish_data = _load_json("fish_aquarium.json")
        sil_hints = {
            "koi": "plump storybook kawaii koi carp fish swimming side-view with flowing pastel fins",
            "minnow": "tiny adorable round chibi minnow fish swimming side-view with bubbly tail fin",
            "angel": "graceful tall triangular kawaii angelfish with translucent ribbon fins",
            "jelly": "cute floating chibi jellyfish with scalloped translucent bell and curly pastel tentacles",
            "whale": "adorable chubby miniature baby whale with smiling face and tiny cloud water spout",
            "stingray": "cute flat diamond-cushion smiling kawaii stingray gliding gracefully",
            "ribbon": "elegant flowing pastel ribbonfish swimming in gentle wavy S-curve",
            "puffer": "super round chubby puffball kawaii pufferfish with tiny pastel dots and cute smile",
            "seahorse": "delicate adorable storybook chibi seahorse with curled tail and glossy translucent fin",
            "dolphin": "playful chubby miniature pastel baby dolphin leaping cheerfully",
        }
        for fish in fish_data.get("fish", []):
            fid = str(fish["id"])
            cn_name = str(fish.get("name", fid))
            sil = str(fish.get("silhouette", "minnow"))
            c1 = str(fish.get("color_hex", "#BFE8F5"))
            c2 = str(fish.get("accent_hex", "#FFF9F0"))
            desc_cn = str(fish.get("desc", ""))
            art_rel = str(fish.get("art_path", f"fish/{fid}.png"))
            prompt = (
                f"{STYLE_PREFIX_STICKER}"
                f"Single adorable candy-themed aquarium creature ({cn_name}, silhouette: {sil_hints.get(sil, sil_hints['minnow'])}) "
                f"in glossy pastel confectionery colors {c1} and {c2}, inspired by '{desc_cn}'."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"fish_{fid}",
                category="fish",
                label_cn=f"糖果鱼[{sil}] · {cn_name}",
                output_path=ART_DIR / art_rel,
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=256,
            ))

    # 6. All 32 Collectible Mini-Pet Companions (data/pets_friends.json)
    if category_filter in ("all", "pets"):
        pets_data = _load_json("pets_friends.json")
        for pet in pets_data.get("pets", []):
            pid = str(pet["id"])
            cn_name = str(pet.get("name", pid))
            motion = str(pet.get("motion", "ground"))
            c1 = str(pet.get("color_hex", "#FFF4CC"))
            c2 = str(pet.get("accent_hex", "#F9B8CE"))
            desc_cn = str(pet.get("desc", ""))
            art_rel = str(pet.get("art_path", f"pets/{pid}.png"))
            pose = "hovering joyfully mid-air with tiny fluttering wings" if motion == "air" else "standing happily on tiny paws facing front-three-quarter"
            prompt = (
                f"{STYLE_PREFIX_SPRITE}"
                f"Tiny adorable chibi confectionery companion mini-pet ({cn_name}, id {pid.replace('pet_', '')}), "
                f"{pose}, soft pastel palette {c1} and {c2}, rosy cheeks and warm brown dot eyes, "
                f"inspired by '{desc_cn}'."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"pet_{pid}",
                category="pets",
                label_cn=f"萌宠[{motion}] · {cn_name}",
                output_path=ART_DIR / art_rel,
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=256,
            ))

    # 7. All 48 Wearable Costume Pieces across 12 Complete 4-Piece Sets (data/costumes.json)
    if category_filter in ("all", "costumes"):
        costumes_data = _load_json("costumes.json")
        slot_hints = {
            "hat": "standalone cute miniature chibi bunny hat / headwear accessory floating upright ready for paperdoll head overlay",
            "outfit": "standalone cute miniature chibi bunny dress / apron / cape outfit displayed neatly front-facing ready for paperdoll body overlay",
            "hand": "standalone cute miniature chibi handheld patisserie prop / wand / mug ready for paperdoll paw overlay",
            "face": "standalone cute kawaii chibi blush sticker / sparkle cheek decal / tiny face accessory icon",
        }
        for piece in costumes_data.get("pieces", []):
            cid = str(piece["id"])
            cn_name = str(piece.get("name", cid))
            slot = str(piece.get("slot", "hat"))
            c1 = str(piece.get("color_hex", "#FFF5E4"))
            c2 = str(piece.get("accent_hex", "#F9B8CE"))
            art_rel = str(piece.get("art_path", f"bunnies/{slot}s/{cid}.png"))
            prompt = (
                f"{STYLE_PREFIX_SPRITE}"
                f"{slot_hints.get(slot, slot_hints['hat'])} ({cn_name}, set {piece.get('set_id', '')}): "
                f"no bunny body inside, soft pastel colors {c1} and {c2}, cozy storybook details."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"costume_{cid}",
                category="costumes",
                label_cn=f"时装[{slot}] · {cn_name}",
                output_path=ART_DIR / art_rel,
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=256,
            ))

    # 8. 5-Slot Furniture Sets (wp/fl/fo/wo/de from data/furniture.json)
    if category_filter in ("all", "furniture"):
        furn_data = _load_json("furniture.json")
        for item in furn_data.get("items", []):
            fid = str(item["id"])
            slot = str(item.get("slot", "fo"))
            cn_name = str(item.get("name", fid))
            theme = str(item.get("theme", "cinnamoroll_mint"))
            c1 = str(item.get("color_hex", "#FFF5E4"))
            c2 = str(item.get("accent_hex", "#F9B8CE"))
            desc_cn = str(item.get("description", ""))

            if slot == "wp":
                prompt = (
                    f"{STYLE_PREFIX_BG}"
                    f"Flat 2D seamless cute bunny room wallpaper ({fid}, theme {theme}): "
                    f"pastel colors {c1} and {c2}, delicate storybook pattern inspired by '{desc_cn}', "
                    f"dainty trim along top edge and warm wooden baseboard along bottom, no furniture."
                    f"{NEGATIVE_SUFFIX}"
                )
                jobs.append(ImageJob(
                    job_id=f"furn_{fid}",
                    category="furniture",
                    label_cn=f"家具[壁纸] · {cn_name}",
                    output_path=ART_DIR / "furniture" / f"{fid}.png",
                    prompt=prompt,
                    mode="background",
                    aspect_ratio="16:9",
                    target_w=720,
                    target_h=420,
                ))
            elif slot == "fl":
                prompt = (
                    f"{STYLE_PREFIX_BG}"
                    f"Flat 2.5D cozy bunny room floor surface ({fid}, theme {theme}): "
                    f"pastel colors {c1} and {c2}, inspired by '{desc_cn}', warm wood planks or plush "
                    f"pastel floor mat filling entire frame evenly, no furniture."
                    f"{NEGATIVE_SUFFIX}"
                )
                jobs.append(ImageJob(
                    job_id=f"furn_{fid}",
                    category="furniture",
                    label_cn=f"家具[地板] · {cn_name}",
                    output_path=ART_DIR / "furniture" / f"{fid}.png",
                    prompt=prompt,
                    mode="background",
                    aspect_ratio="16:9",
                    target_w=720,
                    target_h=220,
                ))
            else:
                slot_hint = {
                    "fo": "standalone miniature floor furniture piece for a chibi bunny room",
                    "wo": "standalone miniature wall-hanging ornament or framed decor for a chibi bunny room",
                    "de": "standalone tiny cute tabletop lamp or decorative trinket for a chibi bunny room",
                }.get(slot, "miniature bunny room furniture")
                size = 384 if slot == "fo" else 256
                prompt = (
                    f"{STYLE_PREFIX_SPRITE}"
                    f"{slot_hint} ({fid}, theme {theme}): pastel palette {c1} and {c2}, "
                    f"storybook design inspired by '{desc_cn}'."
                    f"{NEGATIVE_SUFFIX}"
                )
                jobs.append(ImageJob(
                    job_id=f"furn_{fid}",
                    category="furniture",
                    label_cn=f"家具[{slot.upper()}] · {cn_name}",
                    output_path=ART_DIR / "furniture" / f"{fid}.png",
                    prompt=prompt,
                    mode="sprite",
                    aspect_ratio="1:1",
                    target_size=size,
                ))

    # 9. Collectibles: Acrylic Standees & Holographic Badges (all 16 from data/collectibles.json)
    if category_filter in ("all", "collectibles"):
        col_data = _load_json("collectibles.json")
        for item in col_data.get("items", []):
            cid = str(item["id"])
            kind = str(item.get("kind", "standee"))
            cn_name = str(item.get("name", cid))
            c1 = str(item.get("color_hex", "#FFF5E4"))
            c2 = str(item.get("accent_hex", "#F9B8CE"))
            desc_cn = str(item.get("desc", ""))
            if kind == "standee":
                kind_prompt = (
                    "Collectible kawaii clear acrylic desk standee figure with thick pearlescent "
                    "transparent acrylic edge, slotted neatly into a scalloped pastel acrylic base plate"
                )
            else:
                kind_prompt = (
                    "Collectible kawaii round Japanese tin can-badge (ita-bag pin button) with soft "
                    "rose-gold metallic rim and delicate satin holographic pastel shimmer"
                )
            prompt = (
                f"{STYLE_PREFIX_STICKER}"
                f"{kind_prompt} ({cid}): pastel palette {c1} and {c2}, featuring cute chibi bunny "
                f"illustration inspired by '{desc_cn}'."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"col_{cid}",
                category="collectibles",
                label_cn=f"收藏[{'立牌' if kind == 'standee' else '吧唧'}] · {cn_name}",
                output_path=ART_DIR / "collectibles" / f"{cid}.png",
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=384,
            ))

    # 10. All 8 Timed Events (data-driven from data/events.json)
    if category_filter in ("all", "events"):
        events_data = _load_json("events.json")
        event_hints = {
            "sugar_jar_fairy": "whimsical miniature glowing glass candy jar overflowing with pastel star candies and honey, tiny translucent fairy wings and pink ribbon bow on cork lid",
            "star_sprite": "adorable chubby glowing pastel starlight sprite with rosy cheeks, tiny dot eyes, miniature translucent butterfly wings and tiny golden sugar wand",
            "little_magpie": "cute round mochi-shaped pastel storybook little magpie bird in soft sky-blue and cream feathers carrying a tiny pastel pink ribbon gift parcel in its beak",
            "cloud_balloon_bunny": "whimsical pastel hot-air balloon shaped like a fluffy cream bunny head with floppy ears and mint-and-pink striped canopy above a tiny candy basket",
            "bunny_gift_box": "adorable pastel pink and buttercream storybook mystery gift box wrapped in satin strawberry ribbon with tiny bunny-ear bow on top",
            "rain_dew_frog": "chubby pastel mint-green storybook raindrop froglet holding a tiny fresh mint-leaf umbrella with rosy cheeks and sparkling sugar dewdrop",
            "season_snail": "adorable pastel storybook festival snail with swirled pink-and-gold sugar-petal shell gliding cheerfully with tiny sparkles",
            "sugar_butterfly": "delicate pastel lavender and cotton-candy pink crystal butterfly with glowing starlight sugar dust trailing from scalloped wings",
        }
        for ev in events_data.get("events", []):
            eid = str(ev["id"])
            cn_name = str(ev.get("name", eid))
            hint = event_hints.get(eid, f"adorable storybook timed-event mascot ({cn_name}) in pastel color {ev.get('color_hex', '#FFE28A')}")
            fname = "event_rain_dew_frog.png" if eid == "rain_dew_frog" else f"{eid}.png"
            prompt = f"{STYLE_PREFIX_SPRITE}Floating whimsical storybook timed-event mascot: {hint}.{NEGATIVE_SUFFIX}"
            jobs.append(ImageJob(
                job_id=f"event_{eid}",
                category="events",
                label_cn=f"彩蛋 · {cn_name}",
                output_path=ART_DIR / "events" / fname,
                prompt=prompt,
                mode="sprite",
                aspect_ratio="1:1",
                target_size=320,
            ))

    # 11. All 18 Vertical Candy Tower Floor Cutaway Backgrounds (data/stations.json)
    if category_filter in ("all", "floors"):
        stations_data = _load_json("stations.json")
        for floor in stations_data.get("floors", []):
            fidx = int(floor.get("floor_index", 1))
            cn_name = str(floor.get("name", f"Floor {fidx}"))
            wall_hex = str(floor.get("wall_color_hex", "#FFF5E4"))
            stripe_hex = str(floor.get("stripe_color_hex", "#DCECE5"))
            wood_hex = str(floor.get("wood_color_hex", "#D6A577"))
            hint = FLOOR_VISUAL_HINTS.get(
                fidx,
                f"Floor {fidx} {cn_name}: cozy pastel storybook candy tower room in wall {wall_hex}, "
                f"stripe {stripe_hex}, wooden planks {wood_hex}",
            )
            prompt = (
                f"{STYLE_PREFIX_BG}"
                f"Wide 2:1 cutaway interior cross-section of {hint}."
                f"{NEGATIVE_SUFFIX}"
            )
            jobs.append(ImageJob(
                job_id=f"floor_{fidx}",
                category="floors",
                label_cn=f"楼层背景 · {fidx}F {cn_name}",
                output_path=ART_DIR / "floors" / f"floor_{fidx}.png",
                prompt=prompt,
                mode="background",
                aspect_ratio="16:9",
                target_w=720,
                target_h=360,
            ))

    return jobs


# ==============================================================================
# OFFICIAL INTERACTIONS API EXECUTORS
# ==============================================================================

def _extract_audio_bytes(interaction: Any) -> tuple[bytes, str]:
    """Extract base64 audio bytes + mime_type from official Interactions API response."""
    out_audio = getattr(interaction, "output_audio", None)
    if out_audio is not None and getattr(out_audio, "data", None):
        mime = str(getattr(out_audio, "mime_type", "") or "")
        return base64.b64decode(out_audio.data), mime

    # Fallback: iterate raw steps per official docs
    for step in getattr(interaction, "steps", []) or []:
        if getattr(step, "type", None) == "model_output":
            for block in getattr(step, "content", []) or []:
                if getattr(block, "type", None) == "audio" and getattr(block, "data", None):
                    mime = str(getattr(block, "mime_type", "") or "")
                    return base64.b64decode(block.data), mime
    raise RuntimeError("No audio content block found in Interactions API response.")


def _extract_image_bytes(interaction: Any) -> bytes:
    """Extract base64 image bytes from official Interactions API response."""
    out_img = getattr(interaction, "output_image", None)
    if out_img is not None and getattr(out_img, "data", None):
        return base64.b64decode(out_img.data)

    for step in getattr(interaction, "steps", []) or []:
        if getattr(step, "type", None) == "model_output":
            for block in getattr(step, "content", []) or []:
                if getattr(block, "type", None) == "image" and getattr(block, "data", None):
                    return base64.b64decode(block.data)
    raise RuntimeError("No image content block found in Interactions API response.")


def _load_style_anchor_blocks() -> list[dict[str, str]]:
    blocks: list[dict[str, str]] = []
    for ref_path in STYLE_REF_PATHS:
        if ref_path.exists():
            raw = ref_path.read_bytes()
            blocks.append({
                "type": "image",
                "data": base64.b64encode(raw).decode("utf-8"),
                "mime_type": "image/jpeg",
            })
    return blocks


def _import_sprite_processor() -> tuple[Any, Any]:
    if str(SCRIPT_DIR) not in sys.path:
        sys.path.insert(0, str(SCRIPT_DIR))
    import process_sprites  # type: ignore[import-not-found]
    return process_sprites.remove_chroma_bg, process_sprites.process_background


def run_image_job(
    client: Any,
    job: ImageJob,
    style_blocks: list[dict[str, str]],
    keep_raw: bool = False,
) -> Path:
    from PIL import Image

    remove_chroma_bg, process_background = _import_sprite_processor()

    input_blocks: list[dict[str, Any]] = [{"type": "text", "text": job.prompt}]
    input_blocks.extend(style_blocks)

    interaction = client.interactions.create(
        model=MODEL_IMAGE,
        input=input_blocks,
        response_format={
            "type": "image",
            "aspect_ratio": job.aspect_ratio,
            "image_size": job.image_size,
        },
    )
    img_bytes = _extract_image_bytes(interaction)

    if keep_raw:
        raw_dir = ART_DIR / "_raw" / job.category
        raw_dir.mkdir(parents=True, exist_ok=True)
        (raw_dir / f"{job.output_path.stem}_raw.png").write_bytes(img_bytes)

    raw_img = Image.open(io.BytesIO(img_bytes))
    if job.mode == "sprite":
        processed = remove_chroma_bg(raw_img, job.target_size)
    else:
        processed = process_background(raw_img, job.target_w, job.target_h)

    job.output_path.parent.mkdir(parents=True, exist_ok=True)
    processed.save(job.output_path, "PNG", optimize=True)
    return job.output_path


def run_music_job(client: Any, job: MusicJob) -> Path:
    interaction = client.interactions.create(
        model=MODEL_MUSIC,
        input=job.prompt,
        response_format={"type": "audio"},
    )
    audio_bytes, mime_type = _extract_audio_bytes(interaction)

    # Detect true audio container (WAV RIFF vs MP3 fallback) so Godot imports cleanly
    dest = job.output_path
    is_wav = audio_bytes[:4] == b"RIFF" or "wav" in mime_type.lower()
    is_mp3 = (not is_wav) and (
        audio_bytes[:3] == b"ID3"
        or (len(audio_bytes) >= 2 and audio_bytes[0] == 0xFF and (audio_bytes[1] & 0xE0) == 0xE0)
        or "mpeg" in mime_type.lower()
        or "mp3" in mime_type.lower()
    )
    if is_mp3 and dest.suffix.lower() != ".mp3":
        dest = dest.with_suffix(".mp3")

    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(audio_bytes)
    return dest


def run_tts_job(client: Any, job: TtsJob) -> Path:
    interaction = client.interactions.create(
        model=MODEL_TTS,
        input=[{
            "type": "user_input",
            "content": [{
                "type": "text",
                "text": job.text,
                "annotations": [{
                    "type": "speech_metadata",
                    "style": job.style,
                }],
            }],
        }],
        response_format={"type": "audio"},
        generation_config={
            "speech_config": [
                {"voice": job.voice},
            ],
        },
    )
    wav_bytes, _ = _extract_audio_bytes(interaction)
    job.output_path.parent.mkdir(parents=True, exist_ok=True)
    job.output_path.write_bytes(wav_bytes)
    return job.output_path


# ==============================================================================
# ENVIRONMENT CHECK & DRY-RUN REPORTING
# ==============================================================================

def run_check() -> int:
    print("=" * 72)
    print("  Candy Bunny Tower — Google AI Studio 3-Model Environment Check")
    print("=" * 72)

    all_ok = True
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if api_key:
        masked = f"{api_key[:6]}...{api_key[-4:]}" if len(api_key) >= 12 else "***"
        print(f"  [OK]   GEMINI_API_KEY detected ({masked})")
    else:
        print("  [WARN] GEMINI_API_KEY is NOT set yet.")
        print('         PowerShell: $env:GEMINI_API_KEY = "AIzaSy..."')
        all_ok = False

    try:
        import google.genai as genai  # type: ignore[import-not-found]
        ver = getattr(genai, "__version__", "unknown")
        has_interactions = hasattr(genai.Client, "__init__")
        print(f"  [OK]   google-genai SDK installed (version: {ver}, Interactions API ready: {has_interactions})")
    except Exception as exc:
        print(f"  [FAIL] google-genai import failed: {exc}")
        all_ok = False

    try:
        import PIL
        print(f"  [OK]   Pillow installed (version: {PIL.__version__})")
    except Exception as exc:
        print(f"  [FAIL] Pillow import failed: {exc}")
        all_ok = False

    try:
        _import_sprite_processor()
        print("  [OK]   tools/process_sprites.py flood-fill chroma-key processor ready")
    except Exception as exc:
        print(f"  [FAIL] tools/process_sprites.py import failed: {exc}")
        all_ok = False

    for ref in STYLE_REF_PATHS:
        rel = ref.relative_to(PROJECT_ROOT)
        if ref.exists():
            print(f"  [OK]   Style Anchor found: {rel} ({ref.stat().st_size // 1024} KB)")
        else:
            print(f"  [WARN] Style Anchor missing: {rel}")
            all_ok = False

    print("-" * 72)
    print(f"  Models configured (Interactions API):")
    print(f"    1. Image : {MODEL_IMAGE}")
    print(f"    2. Music : {MODEL_MUSIC}")
    print(f"    3. TTS   : {MODEL_TTS}")
    print("=" * 72)
    return 0 if all_ok else 2


def _rel(p: Path) -> str:
    try:
        return str(p.relative_to(PROJECT_ROOT)).replace("\\", "/")
    except ValueError:
        return str(p)


def _exists_audio(path: Path) -> bool:
    for ext in (".wav", ".ogg", ".mp3"):
        if path.with_suffix(ext).exists():
            return True
    return False


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Candy Bunny Tower — Official Gemini 3-Model Studio Asset Pipeline (Interactions API)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify GEMINI_API_KEY, google-genai SDK, Pillow, style references, and sprite processor.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned Interactions API calls & output paths without calling APIs or billing.",
    )
    parser.add_argument(
        "--only",
        choices=["all", "images", "music", "tts"],
        default="all",
        help="Choose which model pipeline(s) to run (default: all).",
    )
    parser.add_argument(
        "--category",
        choices=[
            "all", "bunnies", "stations", "rest", "candies", "fish", "pets",
            "costumes", "furniture", "collectibles", "events", "floors",
        ],
        default="all",
        help="Filter image generation category when running images (default: all).",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=0,
        help="Maximum number of unskipped jobs to execute across this run (0 = unlimited).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Regenerate files even if the target asset already exists on disk.",
    )
    parser.add_argument(
        "--keep-raw",
        action="store_true",
        help="Also save unprocessed Nano Banana 2.1 images under assets/art/_raw/.",
    )
    parser.add_argument(
        "--delay",
        type=float,
        default=1.2,
        help="Seconds to pause between live API calls to respect rate limits (default: 1.2).",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.check:
        return run_check()

    img_jobs = build_image_jobs(args.category) if args.only in ("all", "images") else []
    mus_jobs = list(MUSIC_JOBS) if args.only in ("all", "music") else []
    tts_jobs = list(TTS_JOBS) if args.only in ("all", "tts") else []

    mode_banner = "DRY-RUN (Zero API Calls / Zero Billing)" if args.dry_run else "LIVE GENERATION"
    print("=" * 76)
    print(f"  Candy Bunny Tower — Official Gemini 3-Model Pipeline [{mode_banner}]")
    print(f"  Scope: --only {args.only} | --category {args.category} | --limit {args.limit or 'ALL'} | --force {args.force}")
    print("=" * 76)

    client: Any = None
    style_blocks: list[dict[str, str]] = []

    if not args.dry_run:
        if not os.environ.get("GEMINI_API_KEY", "").strip():
            print("[ERROR] GEMINI_API_KEY environment variable is not set!")
            print('        Run in PowerShell: $env:GEMINI_API_KEY = "AIzaSy..."')
            print("        Or test first with: uv run tools/gemini_studio_pipeline.py --dry-run")
            return 1
        from google import genai  # type: ignore[import-not-found]
        client = genai.Client(http_options={"api_version": "v1beta"})
        if img_jobs:
            style_blocks = _load_style_anchor_blocks()
            print(f"  Loaded {len(style_blocks)} style reference anchor(s): {[p.name for p in STYLE_REF_PATHS if p.exists()]}")

    stats = PipelineStats()
    remaining_budget = args.limit if args.limit > 0 else 10**9

    # --- 1. Nano Banana 2.1 (Images) ---
    if img_jobs:
        print(f"\n[1/3] Nano Banana 2.1 ({MODEL_IMAGE}) — {len(img_jobs)} catalogued visual asset(s)")
        ref_names = ", ".join(p.name for p in STYLE_REF_PATHS if p.exists())
        for job in img_jobs:
            if not args.force and job.output_path.exists():
                stats.skipped += 1
                print(f"  [SKIP] {job.job_id:<36} -> {_rel(job.output_path)} (already exists)")
                continue
            if remaining_budget <= 0:
                print(f"  [STOP] Reached --limit {args.limit}.")
                break
            stats.planned += 1
            remaining_budget -= 1
            proc_desc = f"chroma-cutout {job.target_size}px" if job.mode == "sprite" else f"bg-crop {job.target_w}x{job.target_h}"
            if args.dry_run:
                print(
                    f"  [PLAN] {job.job_id:<36} | {job.label_cn}\n"
                    f"         API: interactions.create(model='{MODEL_IMAGE}', refs=[{ref_names}], "
                    f"response_format={{type:'image', aspect_ratio:'{job.aspect_ratio}', image_size:'{job.image_size}'}})\n"
                    f"         OUT: {_rel(job.output_path)} ({proc_desc})"
                )
            else:
                print(f"  [GEN ] {job.job_id} ({job.label_cn}) ...", flush=True)
                try:
                    out = run_image_job(client, job, style_blocks, keep_raw=args.keep_raw)
                    kb = out.stat().st_size // 1024
                    stats.generated += 1
                    print(f"  [ OK ] Saved {_rel(out)} ({kb} KB, {proc_desc})")
                except Exception as exc:
                    stats.failed += 1
                    stats.errors.append(f"{job.job_id}: {exc}")
                    print(f"  [ERR ] {job.job_id}: {exc}")
                if args.delay > 0 and remaining_budget > 0:
                    time.sleep(args.delay)

    # --- 2. Lyria 3.5 (Music & ASMR) ---
    if mus_jobs:
        print(f"\n[2/3] Lyria 3.5 ({MODEL_MUSIC}) — {len(mus_jobs)} healing BGM & ASMR track(s)")
        for job in mus_jobs:
            if not args.force and _exists_audio(job.output_path):
                stats.skipped += 1
                print(f"  [SKIP] {job.job_id:<36} -> {_rel(job.output_path)} (already exists)")
                continue
            if remaining_budget <= 0:
                print(f"  [STOP] Reached --limit {args.limit}.")
                break
            stats.planned += 1
            remaining_budget -= 1
            if args.dry_run:
                print(
                    f"  [PLAN] {job.job_id:<36} | {job.label_cn} ({job.bpm} BPM, {job.key_sig})\n"
                    f"         API: interactions.create(model='{MODEL_MUSIC}', response_format={{type:'audio'}})\n"
                    f"         OUT: {_rel(job.output_path)}"
                )
            else:
                print(f"  [GEN ] {job.job_id} ({job.label_cn}) ...", flush=True)
                try:
                    out = run_music_job(client, job)
                    kb = out.stat().st_size // 1024
                    stats.generated += 1
                    print(f"  [ OK ] Saved {_rel(out)} ({kb} KB)")
                except Exception as exc:
                    stats.failed += 1
                    stats.errors.append(f"{job.job_id}: {exc}")
                    print(f"  [ERR ] {job.job_id}: {exc}")
                if args.delay > 0 and remaining_budget > 0:
                    time.sleep(args.delay)

    # --- 3. Gemini 3.8 Flash TTS (Voice Lines) ---
    if tts_jobs:
        print(f"\n[3/3] Gemini 3.8 Flash TTS ({MODEL_TTS}) — {len(tts_jobs)} Chinese voice line(s)")
        for job in tts_jobs:
            if not args.force and _exists_audio(job.output_path):
                stats.skipped += 1
                print(f"  [SKIP] {job.job_id:<36} -> {_rel(job.output_path)} (already exists)")
                continue
            if remaining_budget <= 0:
                print(f"  [STOP] Reached --limit {args.limit}.")
                break
            stats.planned += 1
            remaining_budget -= 1
            if args.dry_run:
                print(
                    f"  [PLAN] {job.job_id:<36} | {job.label_cn} [voice={job.voice}, style='{job.style}']\n"
                    f"         API: interactions.create(model='{MODEL_TTS}', speech_metadata, response_format={{type:'audio'}})\n"
                    f"         TXT: {job.text}\n"
                    f"         OUT: {_rel(job.output_path)}"
                )
            else:
                print(f"  [GEN ] {job.job_id} ({job.label_cn}) ...", flush=True)
                try:
                    out = run_tts_job(client, job)
                    kb = out.stat().st_size // 1024
                    stats.generated += 1
                    print(f"  [ OK ] Saved {_rel(out)} ({kb} KB)")
                except Exception as exc:
                    stats.failed += 1
                    stats.errors.append(f"{job.job_id}: {exc}")
                    print(f"  [ERR ] {job.job_id}: {exc}")
                if args.delay > 0 and remaining_budget > 0:
                    time.sleep(args.delay)

    print("\n" + "=" * 76)
    if img_jobs:
        cat_counts: dict[str, int] = {}
        for j in img_jobs:
            cat_counts[j.category] = cat_counts.get(j.category, 0) + 1
        cat_summary = ", ".join(f"{k}={v}" for k, v in cat_counts.items())
        print(f"  Image Catalog ({len(img_jobs)} total): {cat_summary}")
    print(
        f"  Summary: planned={stats.planned} | generated={stats.generated} "
        f"| skipped_existing={stats.skipped} | failed={stats.failed}"
    )
    if stats.errors:
        print("  Errors:")
        for err in stats.errors:
            print(f"    - {err}")
    print("=" * 76)
    return 0 if stats.failed == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
