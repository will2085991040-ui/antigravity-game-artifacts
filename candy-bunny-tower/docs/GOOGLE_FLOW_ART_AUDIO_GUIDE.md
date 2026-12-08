# 《兔兔们的糖果屋》Google Flow 美术 / 动效 / 音频全套制作圣经

> **适用范围**：本手册为《兔兔们的糖果屋 (Candy Bunny Tower)》（Godot 4.7 · 9:16 竖屏 `720×1280`）的官方美术与音频生产规范。  
> **核心链路**：**Google Flow（生图 / 生视频 / 生音乐）→ GravityPort Chrome 插件自动捕获 → GravityPort 桌面端 Stack 分组 → Antigravity + GravityPort MCP 一键拷贝重命名入库 → Godot 4.7 零代码热替换生效**。

---

## 目录

1. [零代码热替换原理与官方色板](#1-零代码热替换原理与官方色板)
2. [统一画风锁死词（Style Bible Prompt Prefix）](#2-统一画风锁死词style-bible-prompt-prefix)
3. [完整美术资产路径映射与 Google Flow 提示词清单](#3-完整美术资产路径映射与-google-flow-提示词清单)
   - [3.1 兔兔底模、4 槽位纸娃娃与 Google Flow Video 抽帧精灵表](#31-兔兔底模4-槽位纸娃娃与-google-flow-video-抽帧精灵表)
   - [3.2 3 大主站 + 首批 12 原料站 + 3 阶外观进化](#32-3-大主站--首批-12-原料站--3-阶外观进化)
   - [3.3 糖果产物图标（模切白边贴纸风）](#33-糖果产物图标模切白边贴纸风)
   - [3.4 糖果塔楼层横切背景（昼夜双图同构法）](#34-糖果塔楼层横切背景昼夜双图同构法)
   - [3.5 5 槽位兔兔房间家具 + 糖果复古游戏机](#35-5-槽位兔兔房间家具--糖果复古游戏机)
   - [3.6 电子立牌、电子吧唧、波浪相框与拍照贴纸](#36-电子立牌电子吧唧波浪相框与拍照贴纸)
   - [3.7 4 大定时互动彩蛋](#37-4-大定时互动彩蛋)
4. [Google Flow / AI 音乐与治愈 ASMR 音效制作清单](#4-google-flow--ai-音乐与治愈-asmr-音效制作清单)
5. [Google Flow → GravityPort → Godot 4.7 自动化导入流](#5-google-flow--gravityport--godot-47-自动化导入流)
6. [资产齐套度一键自检脚本（PowerShell）](#6-资产齐套度一键自检脚本powershell)

---

## 1. 零代码热替换原理与官方色板

### 1.1 热替换机制（Drop-in Asset Override）
项目内所有视觉节点（兔兔、生产站、糖果图标、楼层横切背景、5 槽位家具、电子立牌、电子吧唧、相框、彩蛋）以及 `AudioManager` 音频总线均遵循**「路径约定优先，手绘程序化兜底」**原则：
- 当 `res://assets/art/...` 或 `res://assets/audio/...` 对应文件**不存在**时，Godot 自动渲染精致的绘本风程序化矢量/Canvas 图形或合成轻提示音，确保项目随时可玩；
- 一旦你将 Google Flow 生成并处理好的 PNG / OGG / WAV 按本手册规定路径放入 `assets/` 并执行资源重扫，**无需修改任何一行 GDScript**，游戏即刻无缝切换为真实美术与音频！

### 1.2 官方锁定色板（严格源自 9 张风格参考图）

| 色彩语义 | 主色 Hex | 辅助深/浅色 Hex | 使用规范与避坑要点 |
| :--- | :---: | :---: | :--- |
| **温暖可可描边线** | `#6D4C3D` | `#5C3D2E` | 全游戏所有轮廓线统一暖棕粗手绘蜡笔感，**严禁使用纯黑 `#000000`** |
| **奶油画纸底色** | `#FFF5E4` | `#FBF3E0` | 界面底板、拍立得留白、建筑粉刷墙基色 |
| **粉彩薄荷竖条纹** | `#DCECE5` | `#CFE3DA` | 与奶油底色交替构成标志性「玉桂狗×星巴克」糖果墙纸 |
| **草莓马卡龙粉** | `#F9B8CE` | `#F28FB0` | 腮红、糖霜顶盖、按钮强调色、礼盒丝带 |
| **焦糖布丁木色** | `#D6A577` | `#B88456` | 树屋木梁、操作台、地板纹理、货架木框 |
| **星星鹅黄** | `#FFE28A` | `#F8C95A` | 星星糖货币、窗口阳光束、夜间暖光串灯 |
| **梦幻薰衣草紫** | `#D8C8F2` | `#A78BD9` | 扭蛋稀有度、星夜主题房、梦幻糖云特效 |
| **模切贴纸白边** | `#FFFFFF` | — | 所有糖果图标、UI 图标、立牌与贴纸自带 `3–4px` 白色外描边 + 柔暖棕投影 |

---

## 2. 统一画风锁死词（Style Bible Prompt Prefix）

为了避免不同批次生图出现「3D 盲盒化」「写实照片化」「赛博高饱和」「锐利矢量扁平化」等风格漂移，**每次在 Google Flow 生成时，请直接复制下方对应品类的 Style Prefix + 具体主体词 + Negative Avoid 词**。

四大核心融合基因：
1. **玉桂狗 × 星巴克手绘蜡笔**：粗暖棕可可色不规则有机描边（`#6D4C3D`），带轻微手绘抖动温度；
2. **粉彩薄荷奶油竖条纹 + 柔和水粉晕染**：低饱和高明度马卡龙奶油质感（pastel gouache & watercolor wash）；
3. **兔兔岛 (Usagi Shima) 软萌圆脸兔兔**：糯米团子比例、小小豆豆眼、椭圆粉嫩腮红、软垂耳/短绒耳；
4. **日系 Kamio 蕾丝波浪相框 + 温馨多层糖果树屋剖面**：2.5D 正交娃娃屋正视剖面（orthographic dollhouse cutaway），无强透视畸变。

### 2.1 Prefix A：独立资产通用前缀（兔兔 / 生产站 / 家具 / 彩蛋，专供透明抠图）

> **抠图色键避坑技巧**：
> - 绝大多数彩色资产（木质工位、粉色家具、焦糖色兔兔）使用**纯白背景 `#FFFFFF`** 即可干净抠出；
> - **白色/奶油色兔兔、白色奶油蛋糕、带白色外描边的贴纸**如果用纯白底会和主体融边！生成这类主体时，将下方前缀中的 `pure solid #FFFFFF white background` 替换为 **`pure solid flat pastel sage-green chroma background (#A8E6CF)`** 或 **`pure solid flat muted magenta chroma background (#E573B8)`**，抠图时一键去底零白边残留！

**英文主前缀（直接粘贴到 Google Flow 开头）：**
```text
Cozy Japanese storybook 2D game asset, Cinnamoroll x Starbucks hand-drawn pastel crayon aesthetic combined with Usagi Shima adorable chibi softness. Thick organic slightly uneven hand-drawn warm cocoa brown outlines (#6D4C3D), never black ink lines. Soft pastel gouache and gentle watercolor brush shading in warm buttercream (#FFF5E4), mint sage (#DCECE5), strawberry macaron pink (#F9B8CE), caramel wood (#D6A577), and starlight yellow (#FFE28A). Flat front-facing 2.5D orthographic dollhouse view with minimal perspective distortion, gentle cozy lighting, no harsh shadows. Centered single object with generous margin, completely isolated on a pure solid #FFFFFF white background, clean edges for easy alpha cutout, no ground cast shadow, no text, no watermark.
```

**中文语义对照（便于你按需微调）：**
> 日系温馨绘本风 2D 游戏素材，融合玉桂狗×星巴克手绘蜡笔质感与《兔兔岛》软萌圆润美学。粗暖可可棕手绘描边（`#6D4C3D`，轻微不规则手绘温度，绝不使用纯黑线）；柔和水粉/水彩笔触着色（奶油、薄荷绿、草莓马卡龙粉、焦糖木色、鹅黄）。2.5D 正交娃娃屋正视图、几乎无透视畸变，柔和漫射暖光。单个主体居中留白，孤立于纯色背景，无地面投影、无文字、无水印，方便一键透明抠图。

### 2.2 Prefix B：贴纸 / 糖果图标 / 吧唧 / 立牌专用前缀（模切白边 Kamio 文具风）

```text
Kawaii Japanese Kamio stationery die-cut sticker illustration, Cinnamoroll x Starbucks hand-drawn pastel crayon charm. Thick rounded warm cocoa brown outlines (#6D4C3D), creamy pastel gouache shading with glossy candy highlights. Surrounded by a clean uniform 4px crisp white die-cut sticker border (#FFFFFF). Centered single icon on a pure solid flat pastel mint background (#A8E6CF) for easy cutout, crisp silhouette, super cute kawaii proportions, no text, no watermark.
```

### 2.3 Prefix C：楼层横切背景 & 树屋场景前缀（2.5D 娃娃屋剖面）

```text
Cozy Japanese storybook 2D game background, multi-story candy treehouse cutaway cross-section view (dollhouse orthographic front view, zero perspective warp). Cinnamoroll x Starbucks hand-drawn warm cocoa brown crayon linework (#6D4C3D) with soft pastel gouache and watercolor wash. Pastel mint (#DCECE5) and warm buttercream (#FFF5E4) vertical striped wallpaper, caramel wooden floor planks (#D6A577) aligned strictly along the bottom 15% horizontal baseline, arched wooden windows, cute hanging bells and candy ornaments on warm brown strings. Warm, healing, uncluttered middle working area left open for placing cute craft stations and bunnies, no characters, no UI, no text.
```

### 2.4 通用负面避坑词（Negative / Avoid Prompt）

无论使用哪套前缀，均建议在 Prompt 末尾加上 `Avoid:` 约束（或在 Negative Prompt 栏填入）：
```text
Avoid: 3D render, Blender, C4D, claymorphism, glossy plastic toy, realistic photography, sharp sterile vector, pure black outlines (#000000), dark gritty shadows, neon oversaturated colors, anime cel-shading with sharp gradients, heavy perspective distortion, isometric diamond grid, cluttered background, cropped edges, extra limbs, text, letters, numbers, signatures, watermarks.
```

### 2.5 100% 画风一致性进阶锁死法（Google Flow Reference / Ingredients）
1. **先打 3 张「定调基准母图（Style Anchors）」**：
   - 1 张奶油垂耳兔母图（`anchor_bunny`）
   - 1 张熬糖铜锅 T1 母图（`anchor_station`）
   - 1 张 1 楼白天横切背景母图（`anchor_floor`）
2. 确认这 3 张图的线宽、暖棕色值、奶油粉彩质感完全满意后，在 Google Flow 的 **Ingredients / Style Reference** 栏永久固定挂载对应母图，后续 100+ 资产全部基于母图生成，可保证整座糖果塔如同同一位画师亲手绘制！

---

## 3. 完整美术资产路径映射与 Google Flow 提示词清单

> **命名铁律**：下文 `<station_id>`、`<candy_id>`、`<breed_id>`、`<furniture_id>`、`<collectible_id>`、`<event_id>` 均与项目 `data/*.json` 中的 `id` 字段严格一一对应。替换资产前，可用文末第 6 节的 PowerShell 自检脚本直接导出当前 `data/*.json` 里的实时 ID 列表，确保文件名一字不差。

### 3.1 兔兔底模、4 槽位纸娃娃与 Google Flow Video 抽帧精灵表

#### A. 目录与画布规范
> **当前实装热替换说明**：`BunnyActor`（`scripts/bunnies/bunny_actor.gd`）优先查找整兔立绘 `assets/art/bunnies/<breed_id>.png`（由 `CandyDraw.draw_art_override` 自动加 3px 贴纸白边并底边对齐地板），同时为 v1.1 装扮换装预留了 4 槽位分层纸娃娃路径（`base/`、`outfits/`、`hats/`、`hands/`、`faces/`）：

| 目录路径（`res://` 下） | 尺寸与格式 | 锚点与对齐规范 | 说明 |
| :--- | :---: | :---: | :--- |
| `assets/art/bunnies/<breed_id>.png`（及 `base/<breed_id>.png`） | `512×512` 透明 PNG | 脚底居中 `(256, 460)` | v1.0 即放即用整兔立绘 / 纸娃娃素体底模 |
| `assets/art/bunnies/outfits/<outfit_id>.png` | `512×512` 透明 PNG | 与底模像素级叠合 | 围裙/斗篷/马卡龙裙/厨师服（透明留空头部与脚底） |
| `assets/art/bunnies/hats/<hat_id>.png` | `512×512` 透明 PNG | 叠合于头顶 `y=70~190` | 厨师帽/贝雷帽/蝴蝶结/草莓皇冠（自然避开或卡在双耳间） |
| `assets/art/bunnies/hands/<hand_id>.png` | `512×512` 透明 PNG | 叠合于右小爪 `(320, 330)` | 木勺/打蛋器/棒棒糖/裱花袋/星星魔杖 |
| `assets/art/bunnies/faces/<emotion_id>.png` | `512×512` 透明 PNG | 叠合于面部 `(256, 235)` | `happy` / `blush` / `sleepy` / `sparkle` / `eating` |
| `assets/art/bunnies/spritesheets/<breed_id>_idle.png` | `3072×512`（6 帧横向） | 每帧 `512×512` 同脚底锚点 | 待机呼吸 + 轻晃兔耳循环精灵表 |
| `assets/art/bunnies/spritesheets/<breed_id>_work.png` | `3072×512`（6 帧横向） | 每帧 `512×512` 同脚底锚点 | 小爪搅拌/切切/烘焙循环精灵表 |

#### B. 兔兔品种底模提示词清单（配合 **Prefix A**，白兔改用 `#A8E6CF` 浅绿纯底）

| 建议 `breed_id` | 中文品种名 | Google Flow 主体提示词（接在 Prefix A 后） |
| :--- | :--- | :--- |
| `cream_lop` | 奶油垂耳兔 | `Adorable chubby cream-white Holland lop bunny with soft floppy ears, Usagi Shima round mochi-like head, tiny warm brown dot eyes, rosy strawberry pink cheeks, tiny paws tucked in front, simple cute standing pose facing front, no clothes, isolated on solid flat #A8E6CF mint chroma background.` |
| `strawberry_milk` | 草莓奶昔兔 | `Adorable chubby pastel strawberry-milk pink bunny with upright soft ears and cream-white belly patch, tiny warm brown dot eyes, peachy blush, round mochi silhouette, standing pose facing front, no clothes, isolated on solid #FFFFFF white background.` |
| `caramel_dutch` | 焦糖布丁荷兰兔 | `Adorable chubby caramel-and-cream Dutch patterned bunny, warm biscuit-brown ears and half-face markings, white nose stripe, sweet round Usagi Shima face, tiny paws, standing front view, no clothes, isolated on solid #FFFFFF white background.` |
| `matcha_mochi` | 抹茶豆沙侏儒兔 | `Adorable tiny chubby pastel matcha-green and creamy-white Netherland dwarf bunny with short stubby ears, round dumpling body, rosy blush, gentle smile, standing front view, no clothes, isolated on solid #FFFFFF white background.` |
| `cocoa_angora` | 可可卷毛安哥拉兔 | `Extra fluffy cloud-like warm milk-tea cocoa Angora bunny with puffy fur cheeks and tiny peeking ears, warm brown dot eyes, soft pastel gouache fur texture, standing front view, no clothes, isolated on solid #FFFFFF white background.` |
| `sea_salt_cloud` | 海盐云朵垂耳兔 | `Adorable chubby pastel sky-blue and snow-cream lop bunny with fluffy cloud-shaped tail, gentle dreamy expression, round mochi proportions, standing front view, no clothes, isolated on solid flat #E573B8 magenta chroma background.` |
| `lavender_star` | 星夜薰衣草兔 | `Adorable chubby pastel lavender-lilac bunny with tiny pale golden star markings on floppy ears, dreamy sparkling eyes, sweet rosy cheeks, standing front view, no clothes, isolated on solid #FFFFFF white background.` |
| `honey_biscuit` | 蜂蜜饼干兔 | `Adorable chubby golden honey-beige bunny with toasted caramel ear tips and cream chest fluff, cheerful round Usagi Shima smile, standing front view, no clothes, isolated on solid #FFFFFF white background.` |

#### C. 4 槽位纸娃娃配件生成模板（直接替换 `[配件内容]`）
> **对齐诀窍**：在 Google Flow 中上传 `cream_lop.png` 底模作为 Reference，生成穿戴效果后再抠出纯配件层，或直接用下方模板生成标准正视图叠加。

- **服装 `outfits/`**（例：`apron_mint`, `pastry_chef`, `strawberry_dress`, `caramel_cape`, `sailor_ribbon`）：
  ```text
  [Prefix A] Standalone cute miniature bunny outfit ONLY (no bunny body, empty neck and arm openings), front-facing 2.5D orthographic view: [a pastel mint-and-cream striped baker apron with a tiny strawberry pocket and lace trim]. Proportioned for a chubby chibi round bunny torso, floating centered on solid #A8E6CF background.
  ```
- **帽子 `hats/`**（例：`chef_toque`, `strawberry_beret`, `ribbon_bow`, `macaron_crown`, `leaf_sprout`）：
  ```text
  [Prefix A] Standalone cute miniature bunny headwear ONLY (no bunny head), front-facing 2.5D view: [a puffy pastel cream pastry chef hat decorated with a tiny pink bow and sugar star]. Designed to sit neatly between chibi bunny ears, centered on solid #A8E6CF background.
  ```
- **手持 `hands/`**（例：`wooden_spoon`, `candy_whisk`, `lollipop_swirl`, `piping_bag`, `star_wand`）：
  ```text
  [Prefix A] Standalone cute miniature handheld prop ONLY for a chibi bunny paw, angled slightly at 30 degrees: [a chunky caramel-wooden stirring spoon dipped in glossy pink strawberry icing]. Thick warm cocoa outline (#6D4C3D), isolated on solid #FFFFFF background.
  ```
- **表情差分 `faces/`**（例：`happy`, `blush`, `sleepy`, `sparkle`, `eating`）：
  - 提示词建议直接将 `cream_lop` 底模放入 Image Edit，仅改写表情：`Keep the exact bunny silhouette and pose unchanged, only change the facial expression to [joyful curved ^_^ eyes with extra rosy cheeks / starry sparkling kawaii eyes / cozy sleepy closed eyes with a tiny bubble]`.

#### D. Google Flow Video（Veo）制作 2 秒无缝循环动画 & 抽取 4–8 帧精灵表全流程

想让兔兔在糖果锅旁有软萌「呼吸抖耳」「小爪搅糖」动画，而又不手画逐帧？用 **Google Flow Video（Frames to Video 首尾同帧闭环法）** 即可 3 分钟量产！

1. **Step 1：在 Google Flow 创建首尾同帧任务**
   - 打开 Google Flow → 选择 **Frames to Video** 模式；
   - 将同一张已定稿的兔兔单图（如 `cream_lop.png`，保留纯色底 `#A8E6CF`）同时设为 **Start Frame（首帧）** 和 **End Frame（尾帧）** —— 这一步是实现 **100% 无缝循环（Seamless Loop）** 的核心秘诀！
2. **Step 2：粘贴锁定机位的循环动作 Prompt**
   - **待机呼吸 + 抖耳朵（`idle`）**：
     ```text
     Seamless 2-second looping 2D hand-drawn storybook animation. The cute chibi bunny stays strictly in place on the flat solid #A8E6CF background: gentle soft breathing squish-and-stretch bounce, floppy ears wiggle adorably once, happy quick eye blink, returning smoothly to the exact starting pose. Static locked orthographic camera, ZERO camera zoom or pan, background color remains completely flat and unchanged, maintain thick warm cocoa crayon outline (#6D4C3D) on every frame.
     ```
   - **小爪搅拌/工作（`work`）**：
     ```text
     Seamless 2-second looping 2D hand-drawn storybook animation. The cute chibi bunny stays anchored in place on the flat solid #A8E6CF background: tiny front paws bob rhythmically up and down in a joyful candy-stirring motion, cheeks squish happily, ears bounce softly in rhythm, returning cleanly to the exact starting pose. Static locked camera, ZERO camera motion, flat unchanging background, consistent hand-drawn crayon outlines.
     ```
3. **Step 3：一键抽 6 帧 → 批量去底 → 对齐拼合横向 Spritesheet**
   - 下载视频（或由 GravityPort 自动捕获），保存为 `clip.mp4`；
   - 在 Windows PowerShell 运行以下命令，先用 `ffmpeg` 均匀抽取 6 帧，再用 Python (`Pillow`) 统一色度抠图并横向拼成 `3072×512` 精灵表（首尾帧自动去重，循环无顿挫）：

```powershell
# 1) 从 2 秒视频中均匀抽取 6 帧（避开第 6 帧与第 0 帧重复）
mkdir .\frames_raw -Force | Out-Null
ffmpeg -y -i .\clip.mp4 -vf "fps=3,scale=512:512:force_original_aspect_ratio=decrease,pad=512:512:(ow-iw)/2:(oh-ih)/2:color=0xA8E6CF" -vframes 6 .\frames_raw\f_%02d.png

# 2) 用 Python 将纯色绿底 (#A8E6CF) 柔边抠透并拼合为 3072x512 横向精灵表
python -c "
import glob, math
from PIL import Image
files = sorted(glob.glob('frames_raw/f_*.png'))
sheet = Image.new('RGBA', (512 * len(files), 512), (0, 0, 0, 0))
kr, kg, kb = 0xA8, 0xE6, 0xCF
for idx, fp in enumerate(files):
    im = Image.open(fp).convert('RGBA')
    px = im.load()
    for y in range(512):
        for x in range(512):
            r, g, b, a = px[x, y]
            dist = math.sqrt((r-kr)**2 + (g-kg)**2 + (b-kb)**2)
            if dist < 42:
                px[x, y] = (r, g, b, 0)
            elif dist < 68:
                px[x, y] = (r, g, b, int(255 * (dist - 42) / 26))
    sheet.paste(im, (idx * 512, 0))
sheet.save('assets/art/bunnies/spritesheets/cream_lop_idle.png')
print('Spritesheet saved:', sheet.size)
"
```
> **提示**：如果你安装了 `rembg`（`pip install rembg`），把色度去底换成 `rembg.remove(im)` 对纯白底复杂边缘的抠图效果会更干净；Godot 中直接把生成的横向表挂给 `Sprite2D`（设置 `hframes = 6`）或 `AnimatedSprite2D` 即可播放！

---

### 3.2 3 大主站 + 首批 12 原料站 + 3 阶外观进化

#### A. 路径与规格规范
- **路径模板**：`res://assets/art/stations/<station_id>_t1.png` / `_t2.png` / `_t3.png`
- **尺寸与视角**：`512×512` 透明底 PNG，2.5D 正交微俯 10° 正视图，底部底座平齐落于画布 `y = 468px`（与楼层地板线严丝合缝）。
- **三阶外观进化标准（渐进参考生成法）**：
  - **`_t1`（Lv.1–49 质朴手作坊）**：原木框架、简洁手作工具、1–2 个基础糖罐、温暖质朴；
  - **`_t2`（Lv.50–199 奶油糖霜小铺）**：将 `_t1` 图挂载为 Google Flow Reference，仅加提示词：`Upgrade this exact station into Tier 2: add pastel pink & mint striped awning canopy, scalloped buttercream icing trim, brass accents, stacked candy jars, and hanging tiny bells, keeping exact silhouette position.`
  - **`_t3`（Lv.200+ 皇家马卡龙星光工坊）**：挂载 `_t2` 图为 Reference，加提示词：`Upgrade this exact station into Tier 3 royal dream edition: add pastel macaron pillars, glowing golden starlight fairy lamps, heart-shaped sugar glass dome, dainty Kamio lace bunting, sparkling pastel sugar crystals.`

#### B. 3 大核心主站（Master Stations，严格对应 `data/stations.json`）

> `StationNode`（`scripts/stations/station_node.gd`）热替换加载顺序：先找 `assets/art/stations/<station_id>_t<1|2|3>.png`，未找到则回退到 `assets/art/stations/<station_id>.png`。

| 逻辑线 (`master_line`) | 精确 `<station_id>` | 中文站名（原《猫咪和汤》映射） | Google Flow `_t1` 主体提示词（接在 Prefix A 后） |
| :--- | :--- | :--- | :--- |
| `hard_candy` | `master_hard_candy` | 熬糖锅（Soup 煮汤） | `Cute cozy storybook copper candy-boiling stove station: a chunky rounded pastel-copper cauldron filled with bubbling glossy amber-pink melted sugar, sitting on a small caramel-wood brick hearth with gentle warm orange embers, tiny wooden ladle resting on rim, 2 small glass sugar jars beside it.` |
| `gummy` | `master_gummy` | 果冻模具（Juice 榨汁） | `Cute cozy storybook gummy-making pastel wooden counter: colorful translucent bear-shaped and star-shaped silicone jelly molds filled with pastel pink, mint, and yellow bouncy gummies, small glass pitcher of fruit syrup, cute ceramic mixing bowl.` |
| `chocolate` | `master_chocolate` | 巧克力炉（Stir-Fry 翻炒） | `Cute cozy storybook chocolate-tempering confectionery bench: a miniature tiered pastel-cream and cocoa-brown warm chocolate fountain flowing smoothly into heart-shaped bonbon molds, wooden spatula, cocoa powder tin with tiny ribbon.` |

#### C. 首批 12 原料加工站（Ingredient Stations，严格对应 `data/stations.json` 前 12 站）

> 全游戏完整配置了 **42 座原料站**（1:1 映射《猫咪和汤》全部食材解锁序），全部遵循「一建三筑（硬糖/软糖/巧克力 3 条线复用外观）」。下表列出前 3–4 层最先出场、最值得优先在 Google Flow 产出的 **首批 12 原料站**（以下提示词接在 **Prefix A** 后生成 `_t1`，再用 Reference 迭代 `_t2` / `_t3`）：

| 序号 | 精确 `<station_id>` | 中文原料站（原版映射） | Google Flow `_t1` 主体提示词（接在 Prefix A 后） |
| :---: | :--- | :--- | :--- |
| 1 | `ing_apple` | 苹果站（胡萝卜） | `Miniature caramel-wood apple-slicing candy prep station with pastel pink gingham cloth, woven basket of shiny hand-drawn red-blush apples with tiny leaves, wooden cutting board with neat apple slices and cute caramel dip pot.` |
| 2 | `ing_strawberry` | 草莓站（卷心菜） | `Miniature caramel-wood chopping station with a pastel pink gingham cloth, fresh plump hand-drawn strawberries in a woven wicker basket, a cute wooden cutting board with halved strawberries and a rounded toy-like pastry knife.` |
| 3 | `ing_honey` | 蜂蜜站（玉米） | `Miniature storybook honey-extraction wooden stand with a golden dripping honeycomb frame, chunky pastel-yellow hand-crank honey spinner barrel, two round honey pots tied with gingham cloth caps and wooden honey dipper.` |
| 4 | `ing_caramel` | 焦糖站（橡子） | `Miniature vintage hand-crank caramel sugar roaster drum made of warm cream enamel and copper trim, small wooden scoop filled with glossy amber caramel cubes, cozy woven basket of cane sugar sticks.` |
| 5 | `ing_mint` | 薄荷站（西兰花） | `Miniature cozy botanical candy prep table with a chunky pastel-mint ceramic mortar and wooden pestle, potted fresh mint sprigs, hanging mint leaf bundles on a tiny wooden rack, glass bottle of mint essence.` |
| 6 | `ing_lemon` | 柠檬站（柠檬） | `Miniature sunny pastel-yellow citrus squeezing wooden stand with a cute hand-lever brass juicer, wicker crate of plump hand-drawn lemons with little green leaves, glass pitcher of sparkling lemonade.` |
| 7 | `ing_cherry` | 樱桃站（蜂蜜） | `Miniature charming pastel-cream wooden berry counter with a woven tray of plump ruby-pink sweet cherries with twin stems, tiny cherry-pitting brass press, and cute glass jar of cherry glaze.` |
| 8 | `ing_vanilla_cream` | 香草奶油站（小麦） | `Miniature patisserie whipping stand with a chubby pastel-mint stand mixer bowl overflowing with fluffy snow-white whipped cream peaks, vanilla bean pods tied with twine, glass milk bottle with bow, and striped piping bag.` |
| 9 | `ing_peach` | 蜜桃站（白萝卜） | `Miniature soft-pink wooden fruit craft bench with a basket of fuzzy blush-pink Japanese white peaches, cute ceramic bowl of sliced peach petals, and glass jar of peach nectar.` |
| 10 | `ing_blueberry` | 蓝莓站（南瓜） | `Miniature rustic pastel-lavender wooden sorting tray lined with lace paper, heaped with plump glossy powder-blue blueberries, tiny woven hand baskets and brass balance scale.` |
| 11 | `ing_matcha` | 抹茶站（蘑菇） | `Miniature Japanese storybook stone tea-grinding mill sitting on a low caramel-wood table, vibrant soft pastel-matcha green powder dusting the spout, bamboo chasen whisk and ceramic tea caddy.` |
| 12 | `ing_hazelnut` | 榛果站（芹菜） | `Miniature rounded cream-clay storybook tabletop roasting oven with an arched glass door glowing warmly inside, baking tray of toasted golden hazelnuts, tiny checkered oven mitt hanging on side.` |

> 其余 30 座原料站（`ing_grape` 至 `ing_pomegranate`，覆盖 5F–12F）均按完全相同的 `<station_id>_t1/t2/t3.png` 命名规则，使用 `data/stations.json` 或 `data/candies_mapping.json` 里的 `id` 批量替换原料关键词即可无限延展！

---

### 3.3 糖果产物图标（模切白边贴纸风）

- **路径模板**：`res://assets/art/candies/<candy_id>.png`
- **尺寸与规格**：`256×256` 透明底 PNG，强制带 `4px` 模切白色贴纸边（使用 **Prefix B** + `#A8E6CF` 浅绿背景去底）。
- **三大主系通用生成模板**（把 `data/candies_mapping.json` 中 39+ 种具体糖果名填入 `[口味与造型]` 批量生产）：
  - **硬糖系（`hard_candy`）**：
    ```text
    [Prefix B] A single cute glossy translucent hard candy bonbon: [swirled pastel strawberry-and-cream glass lollipop wrapped in ruffled cellophane with a tiny ribbon / sparkling golden honey crystal rock candy]. Soft pastel watercolor glow inside, tiny white starlight sparkle highlight.
    ```
  - **软糖系（`gummy`）**：
    ```text
    [Prefix B] A single cute bouncy sugar-dusted gummy candy: [pastel mint-green chubby bunny-shaped jelly gummy coated in fine sparkling sugar crystals / translucent peach heart-shaped fruit gummy]. Soft squishy pastel gouache texture, super appetizing and kawaii.
    ```
  - **巧克力系（`chocolate`）**：
    ```text
    [Prefix B] A single cute artisanal patisserie chocolate truffle bonbon: [milk-chocolate dome drizzled with pastel pink strawberry icing and topped with a tiny gold sugar star / matcha-glazed square chocolate truffle with tiny mint leaf]. Creamy gouache highlights, warm cocoa lines.
    ```

---

### 3.4 糖果塔楼层横切背景（昼夜双图同构法）

- **路径模板**：
  - 昼夜双图规范：`res://assets/art/floors/floor_<idx>_day.png` & `res://assets/art/floors/floor_<idx>_night.png`
  - 单图快速覆盖（`TowerFloorView` 当前优先识别）：`res://assets/art/floors/floor_<idx>.png` 或 `res://assets/art/floors/<theme_id>.png`（如 `cream_mint_lobby.png`、`caramel_bakery.png`、`berry_orchard.png`、`matcha_tea_loft.png`，共 12 层对应 `data/stations.json`）
- **尺寸与结构红线（严格匹配 `TowerFloorView` 常量）**：
  - 精确 **`720×285` px**（或按 `1440×570` 高清生成后双三次缩放到 `720×285`）；
  - 内部墙面区域 `x = 46 ~ 674px`、`y = 26 ~ 248px`，**地板踩踏基准线锁定 `FLOOR_DECK_Y = 248px`**，左右两侧各留 `46px` 树屋木柱竖框，确保多层垂直堆叠成一整座连贯的糖果高塔；
  - 画面中下层留出干净壁纸与空地板区域，避免杂物遮挡 4 个工位槽（`x = 126 / 264 / 456 / 594`）与兔兔！

#### 昼夜同构双步生成法（保证昼夜无缝交叉淡入 `modulate.a` 不错位！）

1. **Step 1：先生成白天图（`floor_<idx>_day.png`）**（接在 **Prefix C** 后）：
   - `floor_0_day.png`（1F 薄荷奶油糖果厨房）：
     ```text
     [Prefix C] Wide 5:2 cutaway interior of Floor 1 Mint Cream Candy Kitchen: pastel mint (#DCECE5) and buttercream (#FFF5E4) vertical striped wallpaper, two arched wooden windows showing sunny pastel green treetops with soft golden morning sunbeams slanting diagonally across the caramel-wood plank floor, hanging gold bell and striped candy cane ornaments from the wooden ceiling beam, small empty wooden wall shelf on the far left.
     ```
   - `floor_1_day.png`（2F 草莓马卡龙烘焙坊）：把壁纸换成 `pastel strawberry pink (#F9B8CE) and warm cream (#FFF5E4) gingham & scallop trim wallpaper`，窗外可见粉白樱花枝桠与蓬松白云。
   - `floor_2_day.png`（3F 焦糖森林蜂蜜阁楼）：把壁纸换成 `warm honey-cream wainscoting and soft caramel wood panels`，窗外可见温暖树枝、小鸟屋与飘落的金叶。
   - `floor_3_day.png`（4F 薰衣草星云观星台）：把壁纸换成 `pastel lavender (#D8C8F2) and cream wallpaper with tiny gold crescent motifs`，大拱形天窗望见梦幻粉紫糖云。
2. **Step 2：用白天图做 Image-to-Image / Edit 生成夜晚图（`floor_<idx>_night.png`）**：
   - 将已定稿的 `floor_<idx>_day.png` 上传到 Google Flow **Image Edit / Reference**，输入以下锁结构改光指令：
   ```text
   Keep the EXACT layout, furniture positions, windows, wallpaper stripes, wooden beams, and lineart 100% identical to the reference image without moving any object. Transform the lighting from daytime to cozy magical nighttime: outside the arched windows becomes a deep pastel twilight-indigo starry sky with a soft glowing crescent moon; replace the daytime sunbeams with warm glowing golden fairy string lights draped along the ceiling beam and cozy amber lantern glow spilling gently onto the wooden floor; shift interior shadows to soft dreamy lavender-blue (#7E78A6) while keeping everything warm and healing.
   ```

---

### 3.5 5 槽位兔兔房间家具 + 糖果复古游戏机

严格沿用 *Potions & Spells* 经实战检验的 **5 槽位工业化家具分类法**，目录路径直接映射 `data/furniture.json` 中的 `slot`（`wp`/`fl`/`fo`/`wo`/`de`）与 `id`：

| 槽位代码 | 目录路径 | 规格与视角 | 典型件目示例 |
| :---: | :--- | :---: | :--- |
| **`wp`** | `assets/art/furniture/wp/<id>.png` | `720×420` PNG（不透明无缝墙面） | 薄荷竖纹壁纸、草莓蕾丝壁纸、焦糖木墙裙、星夜云朵壁纸 |
| **`fl`** | `assets/art/furniture/fl/<id>.png` | `720×220` PNG（2.5D 微俯地面） | 焦糖拼花木地板、奶油格纹瓷砖、草莓编织地毯地板、星光云毯 |
| **`fo`** | `assets/art/furniture/fo/<id>.png` | `384×384` 透明 PNG（地面大件） | 奶油公主床、马卡龙圆茶几、饼干懒人沙发、树桩浴缸、**糖果复古游戏机** |
| **`wo`** | `assets/art/furniture/wo/<id>.png` | `256×256` 透明 PNG（墙面挂件） | 糖果彩旗、草莓挂钟、兔兔肖像画、月亮小夜灯、蝴蝶结蕾丝窗帘 |
| **`de`** | `assets/art/furniture/de/<id>.png` | `256×256` 透明 PNG（桌面/地面小物） | 草莓盆栽、糖果玻璃罐、毛绒小熊玩偶、复古奶油唱片机、蕾丝小圆垫 |

#### 重点家具提示词范例（均接在 **Prefix A** 后）
- **糖果复古游戏机（核心交互家具，`fo/arcade_console.png` 等 `is_arcade_console: true` 家具）**：
  ```text
  [Prefix A] Adorable pastel retro mini arcade game cabinet designed like a vintage candy vending machine: creamy buttercream and strawberry-pink casing with mint-green side stripes, rounded CRT screen glowing softly with cute pixel candies, chunky pastel yellow joystick and macaron-shaped arcade buttons, tiny bunny-ear marquee sign on top, front-facing 2.5D orthographic view, isolated on #FFFFFF white background.
  ```
- **薄荷奶油床（`fo/mint_cloud_bed.png`）**：
  ```text
  [Prefix A] Cozy miniature chibi bunny wooden bed with scalloped cream headboard, fluffy pastel mint-and-white striped duvet blanket, strawberry-shaped plush pillow, tiny lace bed skirt, front-facing 2.5D dollhouse view, isolated on #A8E6CF background.
  ```
- **壁纸槽 `wp/` 模板**：
  ```text
  Flat 2D seamless pastel room wallpaper background, Cinnamoroll x Starbucks hand-drawn crayon texture: [alternating soft mint #DCECE5 and cream #FFF5E4 vertical stripes with delicate scalloped lace border along top and warm caramel wooden baseboard along bottom]. Soft watercolor wash, zero perspective, no furniture, no characters.
  ```

---

### 3.6 电子立牌、电子吧唧、波浪相框与拍照贴纸

| 资产类别 | 路径模板 | 尺寸与格式 | 核心风格要点与提示词模板 |
| :--- | :--- | :---: | :--- |
| **电子立牌 (Standee)** | `assets/art/standees/<collectible_id>.png` | `512×640` 透明 PNG | 透明亚克力厚切片质感 + 底部圆角卡槽底座 + 柔光斜反光，适合在 Godot 叠加全息流光 Shader。 |
| **电子吧唧 (Badge)** | `assets/art/badges/<collectible_id>.png` | `512×512` 透明 PNG | 圆形/心形马口铁徽章，周边带柔和金属压边、细微星点珠光反光，正中为 Q 版兔兔+甜品插画。 |
| **波浪相框 (Photo Frame)** | `assets/art/photo_frames/<frame_id>.png` | `720×960` 透明中空 PNG | 日系 Kamio 蕾丝波浪装饰框（**中心 70% 区域纯绿/纯白抠空**用于透出兔兔拍照画面）。 |
| **拍照贴纸 (Sticker)** | `assets/art/stickers/<sticker_id>.png` | `256×256` 透明 PNG | 拍照工坊可自由粘贴缩放的可爱装饰贴纸（蝴蝶结、糖果、云朵、樱花、爱心泡泡）。 |

- **电子立牌提示词模板（`standees/`）**：
  ```text
  [Prefix B] Collectible kawaii clear acrylic desk standee figure of [a chubby cream lop bunny hugging a giant pastel strawberry parfait], thick transparent acrylic contour edge with subtle pastel pearlescent sheen, slotted cleanly into a cute scalloped pastel-pink acrylic base plate with tiny stars, front-facing product illustration view, isolated on solid flat #A8E6CF mint background.
  ```
- **电子吧唧提示词模板（`badges/`）**：
  ```text
  [Prefix B] Collectible kawaii round Japanese tin can-badge (ita-bag pin button) featuring [a blushing pastel matcha bunny peeking out of a teacup with tiny sugar stars], gentle satin holographic pastel sheen across the domed circular badge surface, subtle rounded metallic rim in soft rose-gold, warm cocoa hand-drawn illustration inside, isolated on solid flat #A8E6CF background.
  ```
- **日系 Kamio 波浪蕾丝相框模板（`photo_frames/`）**：
  ```text
  Japanese Kamio stationery cute Polaroid-style scalloped lace photo frame overlay in vertical 3:4 aspect ratio, Cinnamoroll x Starbucks warm cocoa brown hand-drawn outlines (#6D4C3D). Outer border made of pastel strawberry pink and cream gingham with delicate white frilly scalloped lace, tiny bows and sugar candies tucked in the four corners, wider cream Polaroid bottom margin. The entire inner rectangular photo window in the center MUST be completely flat solid pure #00FF00 chroma green with nothing inside it, flat 2D front view, no photo inside, no text.
  ```

---

### 3.7 4 大定时互动彩蛋

严格对应 `scripts/events/timed_event_node.gd` 与 `data/events.json` 中定时飘过/降临糖果塔的 4 类互动彩蛋（`CandyDraw.draw_art_override(self, "events/%s.png" % event_id, ...)`，规格统一 `384×384` 透明底 PNG，使用 **Prefix A** + `#A8E6CF` 或 `#FFFFFF` 孤立背景）：

| 彩蛋类型 | 精确落地路径 | Google Flow 主体提示词（接在 Prefix A 后） |
| :--- | :--- | :--- |
| **糖罐精灵（罐子奖励）** | `assets/art/events/sugar_jar_fairy.png` | `Whimsical adorable miniature sugar-jar fairy: a chubby round glass candy jar overflowing with glowing pastel star candies and golden honey, wearing tiny translucent fairy wings and a pink ribbon bow on the cork lid, floating isolated on #A8E6CF.` |
| **星光小精灵（甜度狂欢/星糖）** | `assets/art/events/star_sprite.png` | `Adorable chubby glowing pastel starlight sprite with rosy cheeks, tiny dot eyes, miniature translucent butterfly wings and a tiny golden sugar wand leaving sparkle dust, floating isolated on #A8E6CF.` |
| **报喜小喜鹊（惊喜礼盒）** | `assets/art/events/little_magpie.png` | `Cute round mochi-shaped pastel storybook little magpie bird in soft sky-blue and cream feathers carrying a tiny pastel pink gift parcel tied with a gold ribbon in its beak, floating happily isolated on #FFFFFF.` |
| **云朵热气球兔（高额金币热气球）** | `assets/art/events/cloud_balloon_bunny.png` | `Whimsical pastel hot-air balloon shaped like a fluffy cream bunny head with floppy ears and pastel mint-and-pink striped balloon canopy, tiny woven wicker basket loaded with glittering candies below, floating isolated on #A8E6CF.` |

---

## 4. Google Flow / AI 音乐与治愈 ASMR 音效制作清单

### 4.1 Godot 4.7 音频技术规范（AudioManager 自动加载）

| 资产目录 | 文件格式 | 采样率 / 声道 | 目标响度 | Godot 导入设置 |
| :--- | :---: | :---: | :---: | :--- |
| `assets/audio/bgm/` | **`.ogg`** (Ogg Vorbis, Quality 0.6) | 44.1 kHz / Stereo | `-14 LUFS`（柔和不抢戏） | 勾选 **`Loop = true`**，首尾做 50ms 零交叉淡接防爆音 |
| `assets/audio/ambient/` | **`.ogg`** (Ogg Vorbis) | 44.1 kHz / Stereo | `-24 LUFS`（轻盈垫底） | 勾选 **`Loop = true`** |
| `assets/audio/sfx/` | **`.wav`** (16-bit PCM) 或 `.ogg` | 44.1 kHz / Mono | `-10 ~ -8 LUFS` | **`Loop = false`**，务必剪干净片头空白（<5ms）确保点击零延迟 |

### 4.2 昼夜 & 四季治愈 BGM 制作清单（适配 Lyria / MusicFX / Google Flow Audio / Suno）

> **编曲核心要求**：全程纯器乐（`Instrumental only, no vocals`），温暖、松弛、低侵入感，连续听 1 小时不疲劳（类似《猫咪和汤》《动物森友会》《兔兔岛》）。

| 文件路径 | 适用场景 | 推荐 BPM & 调性 | AI 音乐提示词（直接复制） |
| :--- | :--- | :---: | :--- |
| `assets/audio/bgm/bgm_day_spring.ogg` | 春日白天主旋律 | 92 BPM · C 大调 | `Cozy healing Japanese mobile game BGM, gentle music box celesta melody paired with warm nylon-string acoustic guitar fingerpicking, soft pastel pizzicato strings, light wooden marimba pulse, springtime cherry blossom cafe vibe, seamless loopable, instrumental only, no drums, warm lo-fi storybook texture.` |
| `assets/audio/bgm/bgm_day_summer.ogg` | 夏日白天主旋律 | 98 BPM · F 大调 | `Breezy cute cozy idle game BGM, playful soft ukulele chords, bubbly marimba and kalimba melody, gentle airy flute accents, pastel mint soda afternoon vibe, bright yet relaxing, seamless loopable, instrumental only, no vocals.` |
| `assets/audio/bgm/bgm_day_autumn.ogg` | 秋日白天主旋律 | 86 BPM · G 大调 | `Warm caramel autumn bakery cozy BGM, gentle French-inspired soft accordion and warm Rhodes electric piano, tender acoustic guitar arpeggios, cozy cinnamon latte afternoon atmosphere, seamless loopable, instrumental only.` |
| `assets/audio/bgm/bgm_day_winter.ogg` | 冬日白天主旋律 | 82 BPM · D 大调 | `Dreamy winter treehouse cozy BGM, sparkling celesta glockenspiel and delicate music box waltz in 3/4 time, warm muted strings, very subtle soft sleigh bell shimmer, cozy fireplace snowy day feel, seamless loopable, instrumental only.` |
| `assets/audio/bgm/bgm_night_lullaby.ogg` | 全季夜晚通用摇篮曲 | 70 BPM · Eb 大调 | `Ultra-soothing nighttime lullaby BGM for a cute bunny candy house, slow dreamy music box and felt soft piano with warm lo-fi low-pass filter, faint gentle vinyl warmth, starry pastel night sky mood, deeply relaxing sleep-friendly loop, instrumental only.` |
| `assets/audio/bgm/bgm_arcade_minigame.ogg` | 复古糖果游戏机小游戏 | 118 BPM · C 大调 | `Adorable cozy pastel 8-bit chiptune waltz blended with toy piano and soft xylophone, cheerful cute candy arcade minigame loop, rounded soft square waves never harsh or piercing, playful kawaii retro charm, seamless loopable, instrumental only.` |

### 4.3 交互音效体系（借鉴 *Potions & Spells* 工业级防疲劳设计）

#### A. 三连变体防疲劳音效组（3-Variant Round-Robin）
`AudioManager`（`scripts/autoload/audio_manager.gd`）在调用 `play_sfx("<name>")` 时会自动按 `_01` / `_02` / `_03` 轮选（依次尝试 `<name>_01.ogg` → `<name>_01.wav` → `<name>.ogg` → `<name>.wav`），并叠加 `0.98~1.02` 随机音高微抖动；未放入文件时则自动播放内置马林巴/风铃合成音兜底。**放齐下表变体文件即可零代码替换所有核心音效**：

| 音效组（代码调用键名） | 必须生成的 3 个变体文件路径 | 声音质感描述（AI SFX / Foley 提示词） |
| :--- | :--- | :--- |
| **金币 / 糖果收银 (`coin` / `reward`)** | `sfx/coin_01.wav`, `coin_02.wav`, `coin_03.wav`（及 `reward_01~03.wav`） | 3 组音高微调的清脆糖果玻璃珠落罐叮咚声（`cute crystal candy marble clink into glass jar, soft warm chime, short 0.25s, cozy kawaii UI`） |
| **按钮点击 (`click` / `btn`)** | `sfx/click_01.wav`, `click_02.wav`, `click_03.wav`（或 `btn_01~03.wav`） | 3 组温润木质积木轻敲/马卡龙软弹哒哒声（`soft warm wooden toy block tap, gentle bubbly marimba pop, short 0.1s, cozy mobile UI click`） |
| **星光升级 / 稀有闪光 (`sparkle` / `upgrade_chime`)** | `sfx/sparkle_01.wav`, `sparkle_02.wav`, `sparkle_03.wav`（及 `upgrade_chime_01~03.wav`） | 3 组清亮风铃与小竖琴泛音滑奏（`magical pastel wind-chime and tiny harp glissando sparkle, bright warm cute reward jingle, 0.7s`） |
| **糖果出锅啵啵 (`candy_pop` / `pop`)** | `sfx/candy_pop_01.wav`, `candy_pop_02.wav`, `candy_pop_03.wav` | 3 组软萌气泡啵啵弹跳声（`cute soft mouth-pop bubble sound, tiny bouncy gummy plop, warm cheerful, 0.15s`） |

#### B. 正反向弹窗配对（UI Directional Pair）
| 打开（正向） | 关闭（反向） | 声音设计要点 |
| :--- | :--- | :--- |
| `sfx/pop_open.wav` | `sfx/pop_close.wav` | 打开：轻快上行柔和气泡音 + 轻微手账翻页沙沙声（0.18s）；关闭：下行低半度温润闷啵收合（0.14s） |
| `sfx/drawer_open.wav` | `sfx/drawer_close.wav` | 打开：柔和木抽屉滑出 + 轻脆卡扣（0.2s）；关闭：轻滑归位木质咚声（0.16s） |

#### C. 糖果屋专属治愈 ASMR 音效 & 天气环境音
| 文件路径 | 触发场景 | AI SFX / ASMR 制作提示词 |
| :--- | :--- | :--- |
| `sfx/asmr_sugar_boil.ogg` | 点击/靠近熬糖锅 | `Gentle cozy ASMR thick caramel syrup slowly bubbling in a small copper pot, soft warm rhythmic plops, clean dry recording, seamless loop 4s.` |
| `sfx/asmr_jelly_wobble.wav` | 软糖出锅 / 戳果冻 | `Cute bouncy jelly pudding wobble boing-boing sound, soft playful squishy silicone jiggle, 0.35s, cozy ASMR.` |
| `sfx/asmr_choco_melt.wav` | 巧克力站生产 / 升级 | `Silky smooth warm melted chocolate slowly stirred with a wooden spoon, creamy gentle glossy swirl ASMR, 0.8s.` |
| `sfx/camera_shutter.wav`（及 `asmr_shutter_polaroid.wav`） | 拍照工坊按下快门（`BunnyActor` 直接调用 `camera_shutter`） | `Cute vintage Polaroid instant camera mechanical shutter click followed by gentle crisp photo paper slide-out whirr, cozy nostalgic ASMR, 0.9s.` |
| `sfx/asmr_bunny_purr_01.wav` / `_02.wav` | 抚摸兔兔 / 喂马卡龙 | `Adorable tiny soft happy bunny purring and gentle cozy tooth-purr rumble, super warm healing pet ASMR, 0.6s.` |
| `sfx/bunny_squeak_01.wav` / `_02.wav` / `_03.wav` | 兔兔开心互动 / 换装（`BunnyActor` 直接调用 `bunny_squeak`） | `Tiny kawaii soft stuffed-plush bunny happy mini-squeak chirp, extremely cute gentle soft voice, 0.25s.` |
| `sfx/fairy_chime_01.wav` / `_02.wav` | 定时彩蛋现身与领取（`TimedEventNode` 直接调用 `fairy_chime`） | `Sparkling delicate sugar-crystal wind chime bell trill, magical cozy pastel notification, 0.45s.` |
| `sfx/door_open.wav` | 点击兔兔房间拱门（`TowerFloorView` 直接调用 `door_open`） | `Gentle miniature wooden cottage door creak-click opening smoothly with warm cozy resonance, 0.28s.` |
| `sfx/asmr_gacha_crank.wav` | 扭蛋机摇杆转动 | `Satisfying retro capsule toy gacha machine chunky plastic-and-wood crank click-click-clunk followed by capsule drop roll, 1.1s.` |
| `sfx/asmr_gacha_reveal_ssr.wav` | 抽出 SSR 立牌/吧唧 | `Joyful pastel music-box fanfare chord with shimmering sugar-crystal chime cascade, celebratory yet gentle cozy reward sound, 1.8s.` |
| `ambient/ambient_rain_window.ogg` | 雨天环境底噪 | `Cozy gentle rain tapping softly on a warm wooden treehouse window pane, distant comforting muffled rain ASMR, seamless loop.` |
| `ambient/ambient_wind_chime.ogg` | 微风天环境底噪 | `Soft spring breeze rustling gentle leaves with occasional delicate ceramic and glass wind chime tinkles, peaceful seamless loop.` |
| `ambient/ambient_winter_fire.ogg` | 冬日雪天室内底噪 | `Tiny cozy miniature fireplace softly crackling inside a warm cabin, comforting gentle wood embers ASMR, seamless loop.` |

---

## 5. Google Flow → GravityPort → Godot 4.7 自动化导入流

借助你已安装的 **GravityPort 桌面端 + Chrome 扩展 + GravityPort MCP** 以及 **Godot AI MCP**，你**完全不需要手动下载重命名、翻找文件夹或改写代码**，全程仅需 4 步即可把 Google Flow 的产出变成游戏里活生生的贴图！

```mermaid
flowchart LR
    A["1. Google Flow<br/>按本手册 Style Prefix 生图/生视频"] --> B["2. GravityPort Chrome 插件<br/>自动捕获成图 + Prompt Recipe 血缘"]
    B --> C["3. GravityPort 桌面端<br/>拖拽归档进标准 Stack + 打目标 ID 标签"]
    C --> D["4. Antigravity + GravityPort MCP<br/>自动检索拷贝/抠图缩放到 res://assets/art/..."]
    D --> E["5. Godot AI MCP<br/>filesystem scan + reimport + 运行截图验收"]
```

### Step 1：Google Flow 生产 + 自动捕获
1. 确保 **GravityPort 桌面端**在后台运行，且浏览器已登录并开启 GravityPort Chrome 捕获扩展；
2. 粘贴第 2、3 节的提示词生成资产（同一批次连续跑 4–8 张抽卡挑最贴合画风的 1 张）；
3. GravityPort 会自动保存每张成图及其完整 Prompt、模型参数与父子迭代血缘，后续想复刻同画风时可随时追溯。

### Step 2：在 GravityPort 中使用标准 Stack 命名（核心约定）
每次选出满意的定稿图，在 GravityPort 库中将它们整理进以下 **7 个标准 Stack**（并在备注或 `tags` 中打上 `ready` 和目标 ID，例如 `cream_lop`、`hard_candy_kettle_t1`、`floor_0_day`）：

| GravityPort Stack 名称 | 存放资产类别 | 对应 Godot 落地目录 |
| :--- | :--- | :--- |
| `candy-bunnies` | 兔兔底模、4 槽纸娃娃、表情、动画视频 | `assets/art/bunnies/...` |
| `candy-stations` | 3 主站 + 12 原料站 × T1/T2/T3 | `assets/art/stations/` |
| `candy-candies` | 全部糖果产物模切图标 | `assets/art/candies/` |
| `candy-floors` | 昼夜楼层横切背景 | `assets/art/floors/` |
| `candy-furniture` | 5 槽位家具 (`wp/fl/fo/wo/de`) + 复古游戏机 | `assets/art/furniture/<slot>/` |
| `candy-standees` | 电子立牌、电子吧唧、波浪相框、贴纸 | `assets/art/standees|badges|photo_frames|stickers/` |
| `candy-events` | 4 大定时互动彩蛋 | `assets/art/events/` |

> **小技巧**：如果你的图是先手动下载到某个本地文件夹，也可以直接让 Antigravity 调用 GravityPort MCP 的 `asset_import_folder` 批量入库留档，保证全部资产可查可追溯。

### Step 3：对 Antigravity 下达「一键入库热替换」指令
直接在 Antigravity 对话框粘贴以下指令（替换 Stack 名称即可）：

```text
请通过 GravityPort MCP 查找 Stack `candy-stations`（或搜索标签 `ready`）：
1. 用 `stack_list` / `stack_get`（或 `asset_search` + `asset_get`）列出其中已定稿的素材路径与 Prompt 标签；
2. 对白底/绿底独立资产自动做透明抠图，按 `docs/GOOGLE_FLOW_ART_AUDIO_GUIDE.md` 规范缩放居中（生产站 512x512、楼层背景 720x285、糖果 256x256）；
3. 严格对照 `data/stations.json` 中的 `id`，拷贝并重命名保存到 `C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower\assets\art\stations\<id>_t1.png`；
4. 调用 Godot AI MCP 的 `filesystem_manage(op="scan")` 和 `reimport` 触发导入，然后 `project_run` 运行游戏并 `editor_screenshot(source="game")` 截图给我验收！
```

### Step 4：零代码生效验收清单
看到 Antigravity 回传的 `editor_screenshot(source="game")` 截图后，重点核对 4 项：
1. **抠图边缘**：暖棕描边外围是否干干净净，无白边/绿边残留；
2. **底边贴合**：兔兔脚底和生产站底座是否严丝合缝踩在楼层木地板线上（未悬空或下陷）；
3. **昼夜呼应**：切到夜晚后，新换上的贴图是否被 `CanvasModulate` 和窗灯自然染暖，不突兀发亮；
4. **描边比例**：在 `720×1280` 竖屏实机尺寸下，暖棕手绘描边是否清晰柔和不糊成一团。

---

## 6. 资产齐套度一键自检脚本（PowerShell）

随着项目进入美术替换阶段，随时可以在项目根目录运行下面这段 PowerShell 一键盘点：**当前 `data/*.json` 里一共定义了哪些 ID、哪些已经放好了 Google Flow 真实 PNG、还差哪些待生成**：

```powershell
Set-Location "C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower"
python -c "
import json, pathlib

root = pathlib.Path('.')
def check(label, paths):
    hit = [p for p in paths if (root / p).exists()]
    miss = [p for p in paths if not (root / p).exists()]
    print(f'[{label}] 已替换 {len(hit)}/{len(paths)}')
    if miss:
        print('  待生成前 8 项:', ', '.join(miss[:8]) + (' ...' if len(miss) > 8 else ''))

if (root / 'data/stations.json').exists():
    s = json.loads((root / 'data/stations.json').read_text(encoding='utf-8'))
    all_st = s.get('master_stations', []) + s.get('ingredient_stations', [])
    check('生产站 T1', [f'assets/art/stations/{x[\"id\"]}_t1.png' for x in all_st])
    candies = [c['id'] for x in all_st for c in x.get('candies', [])]
    check('糖果图标', [f'assets/art/candies/{cid}.png' for cid in dict.fromkeys(candies)])
    floors = s.get('floors', [])
    check('楼层白天', [f'assets/art/floors/floor_{f[\"floor_index\"]}_day.png' for f in floors])
    check('楼层夜晚', [f'assets/art/floors/floor_{f[\"floor_index\"]}_night.png' for f in floors])

if (root / 'data/bunnies.json').exists():
    b = json.loads((root / 'data/bunnies.json').read_text(encoding='utf-8'))
    check('兔兔立绘', [f'assets/art/bunnies/{x[\"id\"]}.png' for x in b.get('breeds', [])])

if (root / 'data/furniture.json').exists():
    f = json.loads((root / 'data/furniture.json').read_text(encoding='utf-8'))
    check('5槽位家具', [f'assets/art/furniture/{x[\"slot\"]}/{x[\"id\"]}.png' for x in f.get('items', [])])

if (root / 'data/collectibles.json').exists():
    c = json.loads((root / 'data/collectibles.json').read_text(encoding='utf-8'))
    check('立牌/吧唧', [f'assets/art/{(\"standees\" if x.get(\"kind\")==\"standee\" else \"badges\")}/{x[\"id\"]}.png' for x in c.get('items', [])])

if (root / 'data/events.json').exists():
    e = json.loads((root / 'data/events.json').read_text(encoding='utf-8'))
    check('定时彩蛋', [f'assets/art/events/{x[\"id\"]}.png' for x in e.get('events', [])])
"
```
