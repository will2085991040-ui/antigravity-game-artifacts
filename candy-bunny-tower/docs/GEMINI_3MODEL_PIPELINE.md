# 《兔兔们的糖果屋》官方 Gemini 三模型全自动视听管线指南

> **一行命令，直连 Google AI Studio 官方最新 Interactions API（`google-genai >= 3.5.0`），全自动生成并热重载整座糖果塔的绘本美术、治愈系 BGM/ASMR 与软萌中文兔兔配音！**

---

## 1. 三模型协同架构一览

本项目已内置官方 PEP 723 零配置脚本 [`tools/gemini_studio_pipeline.py`](../tools/gemini_studio_pipeline.py)（由 `uv run` 自动拉取 `google-genai >= 3.5.0` 与 `Pillow`，**无需手动创建虚拟环境或 `pip install`**），并深度对接升级后的 4 层治愈音频引擎 [`scripts/autoload/audio_manager.gd`](../scripts/autoload/audio_manager.gd) 与自动绿幕抠图工具 [`tools/process_sprites.py`](../tools/process_sprites.py)。

```mermaid
flowchart LR
    KEY["🔑 GEMINI_API_KEY<br/>Google AI Studio"] --> PIPE["⚡ tools/gemini_studio_pipeline.py<br/>uv run 一键驱动"]
    REF["🎨 风格锚点双图<br/>ref_01.jpg + ref_05.jpg"] --> NB

    PIPE --> NB["🍌 Nano Banana 2.1<br/>gemini-nano-banana-2.1<br/>多图锚定生图 + 自动洪泛抠图"]
    PIPE --> LYR["🎵 Lyria 3.5<br/>lyria-3.5<br/>44.1kHz 治愈 BGM & ASMR"]
    PIPE --> TTS["🎙️ Gemini 3.8 Flash TTS<br/>gemini-3.8-flash-tts<br/>情绪标签软萌中文配音"]

    NB --> ART["📁 assets/art/<br/>bunnies / stations / candies /<br/>furniture / collectibles / floors"]
    LYR --> BGM["📁 assets/audio/bgm & ambient/<br/>6 首治愈旋律与厨房 ASMR"]
    TTS --> VOX["📁 assets/audio/voice/<br/>16 句兔兔与客人互动语音"]

    ART --> GODOT["🐰 Godot 4.7 零代码热重载<br/>启动即切换真实画音"]
    BGM --> GODOT
    VOX --> GODOT
```

### 官方三模型分工与资产清单

| 模型家族 | 官方 Model ID | 核心职责 | 输出目录与自动化处理 |
| :--- | :--- | :--- | :--- |
| **Nano Banana 2.1** | `gemini-nano-banana-2.1` | 挂载 `ref_01.jpg` & `ref_05.jpg` 双参考锚点，锁定「玉桂狗×星巴克手绘暖棕蜡笔＋兔兔岛软萌比例」，补全剩余 **13 只兔兔**、**原料工坊站**、**糖果贴纸**、**5 槽位家具**、**亚克力立牌/吧唧**、**定时彩蛋** 与 **2F–6F 楼层横切背景** | `assets/art/{bunnies,stations,candies,furniture,collectibles,events,floors}/`（自动调用 `process_sprites.py` 洪泛抠绿幕，100% 保护画面内部薄荷绿/抹茶绿！） |
| **Lyria 3.5** | `lyria-3.5` | 生成 **6 首纯器乐 44.1 kHz 立体声治愈音轨**（八音盒、尼龙弦木吉他、毛毡钢琴、钢片琴、卡林巴、轻微黑胶暖感，72–86 BPM，零刺耳打击乐） | `assets/audio/bgm/`（5 首昼夜/四季/街机 BGM）＋ `assets/audio/ambient/`（1 首厨房 ASMR 音景） |
| **Gemini 3.8 Flash TTS** | `gemini-3.8-flash-tts` | 结合官方 `speech_metadata` 演绎风格与 `<giggle>` / `<sigh>` / `<short pause>` / `<yawn>` 等英文内联情绪标签，生成 **16 句软萌中文兔兔 & 客人语音**（24 kHz 16-bit WAV） | `assets/audio/voice/voice_*.wav`（`AudioManager.play_voice()` 自动识别 `_01.._03` 随机变体并柔和压低 BGM `-4 dB`） |

---

## 2. 第一步：获取 Google AI Studio API Key

1. 打开 Google AI Studio 密钥控制台：[https://aistudio.google.com/apikey](https://aistudio.google.com/apikey) 并使用 Google 账号登录。
2. 点击 **Create API key（创建 API 密钥）**，选择一个新建或已有的 Google Cloud 项目，复制生成的密钥（形如 `AIzaSy...`）。
3. **关于免费层与付费层**：
   - **免费层（Free Tier）**：可立即完成接口连通与轻量测试；
   - **付费层（Pay-as-you-go）**：若需完整批量生成 **Nano Banana 2.1** 高清图包、**Lyria 3.5** 立体声长曲及高并发 **Gemini 3.8 Flash TTS**，建议在 AI Studio 左侧 **Billing（结算）** 绑定账单并开启按量计费（可同时设置每月预算上限，配合脚本的 `--limit` 参数精准控费）。

> [!CAUTION]
> **密钥安全红线**：切勿把 `AIzaSy...` 明文写入 `.gd` / `.py` 代码或提交到 Git 仓库！始终通过环境变量 `GEMINI_API_KEY` 注入。

---

## 3. 第二步：在 Windows PowerShell 配置环境变量并自检

打开 Windows PowerShell，进入糖果屋项目根目录：

```powershell
Set-Location "C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower"
```

### 3.1 注入 `GEMINI_API_KEY`

- **方式 A（推荐 · 仅当前窗口有效，关窗即销毁）**：
  ```powershell
  $env:GEMINI_API_KEY = "AIzaSy替换成你的真实Key"
  ```
- **方式 B（永久写入当前 Windows 用户环境变量，重开终端生效）**：
  ```powershell
  [Environment]::SetEnvironmentVariable("GEMINI_API_KEY", "AIzaSy替换成你的真实Key", "User")
  ```

### 3.2 一键环境自检 & 零计费演练（强烈建议先跑！）

如果本机尚未把 `uv` 加入 PATH，可直接用 `uv` 或完整路径 `& "$env:USERPROFILE\.local\bin\uv.exe"`：

```powershell
# 1) 检查 API Key、google-genai >= 3.5.0、Pillow、双参考锚点图与抠图模块
uv run tools/gemini_studio_pipeline.py --check

# 2) 零计费预览全部将要调用的模型、Prompt 摘要与目标落盘路径（不会发任何网络请求！）
uv run tools/gemini_studio_pipeline.py --dry-run
```

> [!TIP]
> 凡是目录里**已经存在**的资产（例如已内置的 3 只首发兔兔、3 大主站、苹果站、1F 背景与复古街机），脚本会自动标记 `[SKIP]` 跳过，**天然支持断点续传，绝不重复扣费**！若某张图想重抽，可删掉该文件或追加 `--force`。

---

## 4. 第三步：推荐分阶段一键生产流程

为了最快体验到糖果屋「开口说话 + 响起八音盒治愈配乐 + 满塔绘本立绘」，建议按以下 **3 个阶段**依次执行：

### 阶段 A：先生成 16 句软萌中文兔兔配音（Gemini 3.8 Flash TTS）

耗时最短、费用极低，跑完后兔兔摸头、拍照、出糖、入夜、下雨都会用超可爱的声音与你互动：

```powershell
uv run tools/gemini_studio_pipeline.py --only tts
```

<details>
<summary>查看将自动生成的 16 条中文语音文件（点击展开）</summary>

| 文件名（`assets/audio/voice/`） | 声优预设 | 触发情景 |
| :--- | :---: | :--- |
| `voice_welcome.wav` | `Leda` | 回到糖果屋欢迎语 |
| `voice_bunny_happy_01.wav` ~ `_03.wav` | `Leda` / `Zephyr` / `Achernar` | 抚摸兔兔 3 连防疲劳随机回应 |
| `voice_candy_ready.wav` | `Laomedeia` | 新鲜糖果出锅提示 |
| `voice_photo_cheese.wav` | `Leda` | 拍立得拍照喊「一、二、三、茄子！」 |
| `voice_order_thanks.wav` | `Sulafat` | 星愿订单交付感谢 |
| `voice_travel_back.wav` | `Aoede` | 旅行兔带明信片归来 |
| `voice_gacha_wow.wav` | `Zephyr` | 扭蛋机抽出稀有立牌/吧唧 |
| `voice_night_goodnight.wav` | `Vindemiatrix` | 夜晚降临轻声晚安 |
| `voice_rain_cozy.wav` | `Achernar` | 雨天窗边治愈感叹 |
| `voice_station_upgrade.wav` | `Laomedeia` | 工坊升级庆祝 |
| `voice_floor_unlock.wav` | `Zephyr` | 新楼层开业欢呼 |
| `voice_bunny_feed.wav` | `Leda` | 喂食马卡龙好感上升 |
| `voice_arcade_start.wav` | `Puck` | 复古糖果街机启动 |
| `voice_offline_welcome.wav` | `Sulafat` | 离线挂机收益欢迎语 |

</details>

### 阶段 B：生成 6 首治愈 BGM & 厨房 ASMR 音景（Lyria 3.5）

```powershell
uv run tools/gemini_studio_pipeline.py --only music
```

生成清单：
- `assets/audio/bgm/bgm_spring_day.wav` — 78 BPM · C 大调 · 春日八音盒与尼龙吉他主旋律
- `assets/audio/bgm/bgm_night_lullaby.wav` — 72 BPM · F 大调 · 星夜毛毡钢琴与八音盒摇篮曲
- `assets/audio/bgm/bgm_rainy_cozy.wav` — 74 BPM · Eb 大调 · 细雨窗边 Rhodes 电钢慢调
- `assets/audio/bgm/bgm_winter_bell.wav` — 80 BPM · D 大调 · 3/4 拍冬雪钢片琴圆舞曲
- `assets/audio/bgm/bgm_arcade_cute.wav` — 86 BPM · C 大调 · 玩具钢琴与木琴萌系街机曲
- `assets/audio/ambient/ambient_candy_kitchen_asmr.wav` — 72 BPM · 治愈糖果厨房微光 ASMR 垫底音景

### 阶段 C：分批生成高一致性绘本美术包（Nano Banana 2.1）

建议**先用 `--limit 3` 小批抽卡验收画风与抠图边缘**，满意后再按品类拉满：

```powershell
# 1) 试跑 3 只新兔兔（自动带双参考锚点 + 自动绿幕洪泛抠图输出 384x384 透明 PNG）
uv run tools/gemini_studio_pipeline.py --only images --category bunnies --limit 3

# 2) 补齐全部剩余 13 只兔兔品种
uv run tools/gemini_studio_pipeline.py --only images --category bunnies

# 3) 补齐 2F–6F 楼层横切背景（自动裁切缩放至 720x360）
uv run tools/gemini_studio_pipeline.py --only images --category floors

# 4) 补齐前 6 层全部原料加工站（草莓/蜂蜜/焦糖/薄荷/柠檬/樱桃/蜜桃/抹茶等）
uv run tools/gemini_studio_pipeline.py --only images --category stations

# 5) 补齐糖果贴纸、5 槽位家具、立牌/吧唧与剩余彩蛋
uv run tools/gemini_studio_pipeline.py --only images --category candies
uv run tools/gemini_studio_pipeline.py --only images --category furniture
uv run tools/gemini_studio_pipeline.py --only images --category collectibles
uv run tools/gemini_studio_pipeline.py --only images --category events
```

> [!TIP]
> 想保留 Nano Banana 2.1 抠图前的原始成图以便微调或二次筛选？加上 `--keep-raw` 即可同时归档到 `assets/art/_raw/`。

---

## 5. 第四步：Godot 4.7 零代码热重载与 4 层治愈音频引擎

当你运行完上述任意一条命令后，**无需修改任何一行 GDScript**：

1. **自动热重载**：切回 Godot 4.7 编辑器窗口（或点击菜单 **项目 → 重新加载当前项目 / 文件系统自动扫描**），Godot 会立即导入 `assets/art/` 与 `assets/audio/` 中的全部新 `.png` / `.wav` / `.mp3` 资源。
2. **美术即放即换**：`CandyDraw.draw_art_override()` 与 `CandyTheme.load_art_texture()` 会按 `data/*.json` 的精确 `id` 优先加载新 PNG，并自动保持贴纸描边与地板底边对齐。
3. **4 层 ASMR 治愈音频引擎（`AudioManager`）自动联动**：
   - **Layer 1 · 动态治愈 BGM 双通道交叉淡入淡出**：自动监听 `TimeWeatherManager` 的昼夜/四季/天气变化，在 `bgm_spring_day` / `bgm_night_lullaby` / `bgm_rainy_cozy` / `bgm_winter_bell` 之间平滑过渡；即使尚未生成任何外部音轨，启动时也会自动演奏内置的 **Major-9th 八音盒 + 暖感电钢琴程序化摇篮曲**。
   - **Layer 2 · 实时天气 ASMR 环境音景**：常驻轻柔的**焦糖熬糖锅咕嘟气泡声**；切到 `rainy` 细雨天时自动平滑淡入**木窗细雨雨滴 ASMR**；入夜或冬雪时自动淡入**暖炉柴火轻噼啪 ASMR**。当 `assets/audio/ambient/` 中放入外部音频后即时热替换。
   - **Layer 3 · P&S 级 3 连变体防疲劳拟音池**：包含 `click`、`pop_open`/`pop_close` 配对、`coin`、`star_gliss`、`candy_pop`、`candy_slice`、`water_pour`、`bake_scrub`、`shutter`、`bunny_squeak`、`build`/`upgrade`/`unlock`/`sparkle`/`error` 等全套拟音，自动轮换 `_01/_02/_03` 变体避免连点疲劳。
   - **Layer 4 · Gemini TTS 语音播放器 + 智能闪避**：调用 `AudioManager.play_voice("voice_welcome")` 或 `AudioManager.play_voice("bunny_happy")` 时，自动检索对应 `.wav/.ogg`（支持 `_01.._03` 随机变体），播放期间温柔地将 BGM 压低 **`-4 dB`**，说完后丝滑回升。
   - **一键静音接口**：HUD 静音按钮直接调用 `AudioManager.toggle_mute()` 与 `AudioManager.is_muted()` 即可同步控制全部 4 层音频并自动随存档持久化。

---

## 6. 常用参数速查与排错

| 参数 | 说明 | 典型示例 |
| :--- | :--- | :--- |
| `--check` | 检查 Key、SDK、Pillow、参考图与抠图脚本 | `uv run tools/gemini_studio_pipeline.py --check` |
| `--dry-run` | 打印完整生成计划，**零网络请求 / 零计费** | `uv run tools/gemini_studio_pipeline.py --dry-run` |
| `--only` | 仅跑某一模型：`images` / `music` / `tts` / `all` | `--only music` |
| `--category` | 细筛生图分类：`bunnies` / `stations` / `candies` / `furniture` / `collectibles` / `events` / `floors` | `--only images --category floors` |
| `--limit N` | 限制本次最多生成 `N` 个未跳过项（控费神器） | `--only images --limit 5` |
| `--force` | 强制覆盖本地已存在的同名资产 | `--only tts --force` |
| `--delay SEC` | 两次 API 请求之间的礼貌间隔秒数（默认 `1.2`） | `--delay 2.0` |

### 常见问题排查
- **报错 `uv : 无法将“uv”项识别为 cmdlet`**：将 `%USERPROFILE%\.local\bin` 加入系统 PATH，或直接使用 `& "$env:USERPROFILE\.local\bin\uv.exe" run tools/gemini_studio_pipeline.py ...`。
- **抠图会不会误伤薄荷绿 / 抹茶兔兔？**：不会！`tools/process_sprites.py` 采用**边缘起点 4 邻域 BFS 洪泛填充（Flood-Fill）**，只移除与画布四边连通的高饱和 `#00FF00` 绿幕，兔兔身体内部和薄荷蝴蝶结 100% 完好保留。
- **遇到 `429 RESOURCE_EXHAUSTED` 速率限制**：增加 `--delay 3.0` 并搭配 `--limit 10` 分批运行，已成功的资产会自动跳过无需重跑。
