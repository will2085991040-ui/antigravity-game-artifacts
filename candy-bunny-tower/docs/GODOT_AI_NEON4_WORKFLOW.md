# 《兔兔们的糖果屋》Gemini 4 Neon + Godot AI MCP + 工具链协作实战手册

> **目标**：手把手带你把 **Gemini 4 Neon** + **Godot AI MCP** + **agy-fast** + **ponytail** + **GravityPort MCP** 拧成一股绳，从第一次在 Godot 4.7 中亮起绿灯开始，一路丝滑迭代、实时视觉巡检、热替换 Google Flow 美术，并将《兔兔们的糖果屋》零重构演进至 **v1.0 → v1.1 → v1.2 → 长期赛季运营**。

---

## 目录

1. [五件套黄金协同架构](#1-五件套黄金协同架构)
2. [首次启动联调步骤（5 分钟绿灯通关）](#2-首次启动联调步骤5-分钟绿灯通关)
3. [常用「Neon 4 + Godot AI」实战指令模板库](#3-常用neon-4--godot-ai实战指令模板库)
   - [模板 A：实时启动游戏 + 视觉巡检 + 错误排查](#模板-a实时启动游戏--视觉巡检--错误排查)
   - [模板 B：自动模拟点击走查 + 10 秒跑遍昼夜四季截图](#模板-b自动模拟点击走查--10-秒跑遍昼夜四季截图)
   - [模板 C：实时调光、氛围粒子与手绘暖度打磨](#模板-c实时调光氛围粒子与手绘暖度打磨)
   - [模板 D：音频总线搭建与防爆音混音试听](#模板-d音频总线搭建与防爆音混音试听)
   - [模板 E：Google Flow → GravityPort 零代码热替换美术与在线重载](#模板-egoogle-flow--gravityport-零代码热替换美术与在线重载)
   - [模板 F：Python 30 天经济模拟器回归 + GDScript 单元测试](#模板-fpython-30-天经济模拟器回归--gdscript-单元测试)
   - [模板 G：Ponytail 克制迭代、PR 审查与技术债清理](#模板-gponytail-克制迭代pr-审查与技术债清理)
4. [后续版本零重构增量扩展指南（v1.0 → v1.1 → v1.2 → 赛季包）](#4-后续版本零重构增量扩展指南v10--v11--v12--赛季包)
   - [4.1 已预埋的五大「零重构扩展底座」](#41-已预埋的五大零重构扩展底座)
   - [4.2 v1.1 核心玩法扩展路线图（5 大系统零破坏接入）](#42-v11-核心玩法扩展路线图5-大系统零破坏接入)
   - [4.3 v1.2 扩展小游戏与赛季主题 `.pck` 热更包规范](#43-v12-扩展小游戏与赛季主题-pck-热更包规范)
5. [高频避坑与长会话性能卫生守则](#5-高频避坑与长会话性能卫生守则)

---

## 1. 五件套黄金协同架构

```mermaid
flowchart TB
    U["你（制作人 / 美术总监）"] --> N["Gemini 4 Neon（Antigravity 主脑）"]
    N --> G["Godot AI MCP<br/>直连 Godot 4.7 编辑器<br/>场景 / 节点 / 运行 / 截图 / Eval / 测试"]
    N --> F["agy-fast MCP<br/>batch_search / apply_edits / run_checks<br/>批处理压缩安全审查延迟至 1/N"]
    N --> P["Ponytail 技能组<br/>/ponytail 最小改动 · /ponytail-review 审查<br/>/ponytail-audit 体检 · /ponytail-debt 债单"]
    N --> GP["GravityPort MCP<br/>同步 Google Flow 资产库与血缘<br/>一键导入 res://assets/"]
    G <--> E["Godot 4.7.2 实时编辑器<br/>Candy Bunny Tower (720×1280)"]
```

| 工具 / 插件 | 角色定位 | 什么时候依赖它？ |
| :--- | :--- | :--- |
| **Gemini 4 Neon** | 首席架构师 + 多模态视觉审片官 | 规划方案、写 GDScript/JSON、看游戏实机截图提美术与 UI 调优建议 |
| **Godot AI MCP (`godot-ai`)** | 实时操作编辑器的手与眼睛 | 启动/停止游戏 (`project_run`)、实机与 2D 视口截图 (`editor_screenshot`)、读运行期/编辑期报错 (`logs_read`)、注入实时调试脚本 (`editor_manage(op="game_eval")`)、调粒子/音频总线、跑单元测试 (`test_run`) |
| **agy-fast (`agy-fast_fast`)** | 代码库读写涡轮增压器 | 多关键词跨目录检索 (`batch_search`)、原子多文件同步改代码 (`apply_edits`)、并行跑 Python 模拟器与检查脚本 (`run_checks`) |
| **Ponytail** | 防膨胀与质量守门员 | 日常修 Bug/加小功能默认最小改动 (`/ponytail`)；每次合入大特性前跑 `/ponytail-review` 查逻辑漏洞、性能瓶颈与多余抽象 |
| **GravityPort MCP** | Google Flow 美术资产中转仓 | 按 Stack (`candy-bunnies`/`candy-stations`/`candy-floors`...) 自动拉取 Google Flow 精选图并按约定路径热替换入库 |

---

## 2. 首次启动联调步骤（5 分钟绿灯通关）

### Step 1：用 Godot 4.7.2 打开项目
1. 启动 `Godot_v4.7.2-stable_win64.exe`；
2. 在项目管理器点击 **导入（Import）**，浏览选中：
   ```text
   C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower\project.godot
   ```
3. 点击 **导入并编辑（Import & Edit）** 等待首次资源导入完成。

### Step 2：确认 Godot AI 插件处于激活与绿灯连接状态
1. 项目 `project.godot` 已在 `[editor_plugins]` 预写启用 `res://addons/godot_ai/plugin.cfg`；
   - 如若界面未出现 **Godot AI** 面板，点击顶部菜单 **`项目 (Project) → 项目设置 (Project Settings) → 插件 (Plugins)`**，勾选启用 **`Godot AI`**；
2. 打开编辑器内的 **Godot AI** 停靠面板（Dock）：
   - 客户端下拉框选择 **`Antigravity`**；
   - 若首次使用该机器尚未写入配置，点击一次 **`Configure`**（插件基于 `uv` 自动配置并拉起本地 MCP 桥接服务，通过 WebSocket 与编辑器直连）；
   - 确认面板状态灯亮起 **绿色（Connected / Ready）**。

### Step 3：在 Antigravity 中设为 Active Workspace 并跑首次冒烟联调
1. 在 Antigravity 左上角将工作区切换到：
   ```text
   C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower
   ```
2. 向 Gemini 4 Neon 发送下方**首次联调冒烟口令**（直接复制粘贴）：

```text
请帮我做一次 Godot 4.7 首次联调冒烟检查：
1. 调用 `session_manage(op="list")` 确认已连上 `candy-bunny-tower`，如有多个会话用 `session_activate` 激活它；
2. 调用 `editor_state` 确认主场景 `res://scenes/main/main.tscn` 和项目配置正常；
3. 调用 `project_run(mode="main")` 启动游戏，等待 `helper_live=true`；
4. 调用 `editor_screenshot(source="game")` 截一张运行画面给我看；
5. 同时调用 `logs_read(source="editor")` 和 `logs_read(source="game")` 检查是否有任何 GDScript 解析或运行期报错。
```

> **绿灯验收标准**：
> - `editor_screenshot(source="game")` 清晰呈现 9:16 竖屏糖果塔画面（奶油薄荷竖条纹 + 暖棕粗手绘描边 + 熬糖锅与兔兔动画）；
> - `logs_read(source="editor")` 与 `logs_read(source="game")` 均无红色 `ERROR`。

---

## 3. 常用「Neon 4 + Godot AI」实战指令模板库

以下 7 个高频场景模板均可直接复制发给 Gemini 4 Neon，省去每次重新描述工具调用细节的时间。

### 模板 A：实时启动游戏 + 视觉巡检 + 错误排查
```text
请用 Godot AI 启动主场景，保持运行窗口可见，然后：
1. 截取当前游戏画面（`editor_screenshot(source="game")`）并对照 `docs/style_references/` 检查配色是否符合「暖棕描边 #6D4C3D + 薄荷奶油条纹 + 贴纸白边」；
2. 调用 `game_manage(op="get_ui_elements")` 检查顶栏 HUD、底栏按钮与主画布是否有重叠、越界或文字截断；
3. 检查 `logs_read(source="editor")` 和 `logs_read(source="game")`；
4. 给我列出最值得立刻微调的 3 个视觉或排版细节，确认后再改。
```

> **关键细节**：本游戏是纯 2D 项目！在编辑器里想截未运行的场景时，必须让 AI 用 `editor_screenshot(source="viewport_2d", view_target="...")`，**不要用默认 3D `source="viewport"`**（会报 `viewport_not_3d`）。运行游戏时统一用 `source="game"`。

### 模板 B：自动模拟点击走查 + 10 秒跑遍昼夜四季截图
不需要手动干等游戏时间流逝！利用 `TimeWeatherManager` 预埋的演示接口 + Godot AI 的 `editor_manage(op="game_eval")` 和 `game_manage`，可以让 AI 在 10 秒内自动测完所有状态：

```text
请保持游戏运行，用 `editor_manage(op="game_eval")` 帮我做全氛围 + 经济状态走查：
1. 先用 `game_eval` 依次调用 `TimeWeatherManager.cycle_demo_time()` 切换到「上午 09:30」「黄昏 18:00」「星夜 21:30」，每切一次等待 2 帧后用 `editor_screenshot(source="game")` 截图，检查白天的斜阳光束和夜晚的窗灯/串灯暖光过渡是否柔和治愈；
2. 再用 `game_eval` 调用 `TimeWeatherManager.cycle_demo_season()` 和 `cycle_demo_weather()` 重点截一张「冬雪 + 夜晚」实机图；
3. 给测试账号发放 1e6 金币（`EconomyManager.add_gold(BigNumber.from_parts(1.0, 6))`）和 500 星星糖，模拟建站、切换 `x10` 升级、打开兔兔房间与拍照工坊各截一张图验证闭环。
```

### 模板 C：实时调光、氛围粒子与手绘暖度打磨
```text
我想让糖果塔的「熬糖锅蒸汽」和「夜晚窗灯萤火糖尘」更有治愈绘本氛围：
1. 先读当前楼层与工位场景结构（`scene_get_hierarchy`）；
2. 用 `particle_manage(op="create", params={"parent_path": "...", "name": "SugarSteam", "type": "gpu_2d"})` 加柔和上升的奶油蒸汽粒子（注意 2D GPU 粒子的 gravity 参数传 `{"x": 0, "y": -25, "z": 0}`）；
3. 用 `node_set_property` 微调夜晚 `CanvasModulate` 偏薰衣草暖蓝（避免发灰发暗）并提高窗灯暖琥珀光晕；
4. 保存后 `project_run` + `editor_screenshot(source="game")` 给我看前后对比效果。
```

### 模板 D：音频总线搭建与防爆音混音试听
```text
请用 `audio_manage` 为项目配置清晰的音频总线与防爆音保护：
1. 调用 `audio_manage(op="bus_list")` 查看当前总线；
2. 若尚未创建，依次 `bus_add` 建立 `BGM`、`Ambient`、`SFX`、`UI` 四个总线（全部发送到 `Master`）；
3. 在 `SFX` 总线上用 `bus_effect_add` 挂一个 `AudioEffectCompressor` 防止连点升级或糖果丰收时多路音效叠加削波；
4. 如果我已经把昼夜 `.ogg` 放入 `assets/audio/bgm/`，帮我用 `audio_manage(op="list")` 核对时长并在编辑器内试播确认响度平衡。
```

### 模板 E：Google Flow → GravityPort 零代码热替换美术与在线重载
得益于 `CandyDraw.try_load_art()`（位于 `scripts/tower/visual_helpers.gd`）同时支持 Godot 资源加载与直接读取磁盘 PNG，并且提供了 `CandyDraw.clear_art_cache()`，**你在游戏运行过程中甚至不用重启就能实时刷新刚换上去的新贴图！**

```text
我刚把一批新生成的 Google Flow 生产站/兔兔图整理进了 GravityPort 的 `candy-stations` Stack：
1. 请通过 GravityPort MCP 的 `stack_list` / `stack_get` + `asset_get` 取出这批资产的本地路径与标签；
2. 按 `docs/GOOGLE_FLOW_ART_AUDIO_GUIDE.md` 规范做好透明去底和尺寸缩放，严格对照 `data/stations.json` 的 `id` 拷贝重命名到 `assets/art/stations/<id>_t1.png`；
3. 调用 `filesystem_manage(op="scan")` 和 `filesystem_manage(op="reimport", params={"paths": [...]})` 让 Godot 完成正式导入；
4. 如果游戏正在运行，执行 `editor_manage(op="game_eval", params={"code": "CandyDraw.clear_art_cache()"})` 并重新 `editor_screenshot(source="game")` 展示替换后的实机效果！
```

### 模板 F：Python 30 天经济模拟器回归 + GDScript 单元测试
每次修改 `data/economy.json`、`data/stations.json` 或升级公式后，务必跑一次「双保险回归」：

```text
请用 `agy-fast` 的 `run_checks` 并行执行以下验证：
1. 运行 `python tools/economy_simulator.py` 验证 10 分钟解锁第 2 站、Day 1 满 1 楼、Day 7 约 12 站、Day 30 稳定抵达约 `aa` (`10^81`) 量级，且无数值溢出或卡死；
2. 运行 `godot-ai` 的 `test_run` 执行 `res://tests/` 下全部 GDScript 单元测试（注：运行前确认主场景已打开，如改过被 preload 的依赖脚本需先重启编辑器刷新缓存）；
3. 如果某项数值曲线偏离预期，列出差异摘要并给出最小调整建议。
```

> **提示**：当你需要根据 `tools/economy_simulator.py` 中的蓝图一键重新生成并校准 `data/economy.json`、`data/stations.json`、`data/candies_mapping.json` 时，可执行：
> ```powershell
> python tools/economy_simulator.py --write
> ```

### 模板 G：Ponytail 克制迭代、PR 审查与技术债清理
- **日常加功能 / 修 Bug（防过度设计）**：
  - 默认保持 `/ponytail`（Full 档），或复杂纠结时先喊 `/ponytail ultra` 让 Neon 4 反问你「有没有更轻、不增新类的解法？」
- **完成一个里程碑（例如接完订单系统或新小游戏）后**：
  ```text
  请执行 /ponytail-review，审查我刚才改动的所有 GDScript 和 JSON：
  重点检查 BigNumber 精度/溢出、离线挂机时间回拨、存档兼容性、UI 节点内存泄漏，以及有没有可以删掉的多余封装。
  ```
- **发版前全仓体检与清债**：
  - 发 `/ponytail-audit` 对整仓做分级质量体检；
  - 发 `/ponytail-debt` 扫描代码中所有 `shortcut:` 注释，汇总成待清理的技术债清单。

---

## 4. 后续版本零重构增量扩展指南（v1.0 → v1.1 → v1.2 → 赛季包）

### 4.1 已预埋的五大「零重构扩展底座」

你在 v1.0 阶段已经拥有一套经过工业化设计的解耦骨架，后续所有中大型更新都**不需要重写主循环或推翻旧存档**：

| 预埋底座 | 文件路径 | 为后续版本预留的核心能力 |
| :--- | :--- | :--- |
| **`DataRegistry`** | `scripts/autoload/data_registry.gd` | 全配置 JSON 驱动 + 索引重建 (`reload_all()`)；新增任何楼层/站点/糖果/兔兔/家具/立牌只需追加 JSON 条目即可生效 |
| **`SignalBus`** | `scripts/autoload/signal_bus.gd` | 全事件总线解耦（`candy_produced`、`station_upgraded`、`photo_taken`、`collectible_unlocked`、`reward_granted` 等）；新玩法系统只需 `connect` 监听，零侵入 `GameManager` |
| **`StatTracker`** | `scripts/autoload/stat_tracker.gd` | 持久化生涯统计账本（`increment` / `set_max` / `get_stat`），天然支撑成就、每日委托、订单进度条与赛季通行证 |
| **`RewardPipeline`** | `scripts/autoload/reward_pipeline.gd` | 统一发奖引擎，已原生支持 `gold`、`gold_hours`、`star_candy`、`sweetness`、`decor_points`、`sugar_crystal`、`gacha_ticket`、`divination_ticket`、`arcade_ticket`、`macaron`、`ingredient`、`collectible`、`furniture`、`sweetness_buff` 共 14 类奖励！ |
| **`SaveManager`** | `scripts/autoload/save_manager.gd` | `user://save_v1.json` 持久化 + `.bak.json` 自动备份 + SHA-256 `checksum` 完整性校验 + 每 20 秒自动保存 + `SCHEMA_VERSION = 1` 与 `migrate_save(data)` 迁移链；每次加新模块只需递增版本并在迁移函数中补齐默认值，永不破坏老存档 |

---

### 4.2 v1.1 核心玩法扩展路线图（5 大系统零破坏接入）

#### 1）糖果订单外送系统（Order Delivery）
- **新增文件**：`data/orders.json` + `scripts/systems/order_manager.gd`（独立挂在主节点或 Autoload）+ `scenes/ui/order_panel.tscn`；
- **零重构接法**：
  - `OrderManager` 在 `_ready()` 中连接 `SignalBus.candy_produced`（或在订单提交时按当前已解锁 `GameManager.unlocked_candies` 抽取需求），并利用 `StatTracker.increment("orders_completed")` 记录历史完成单数；
  - 玩家交付订单时直接调用 `RewardPipeline.grant(order_def.rewards, "order_delivery")`，无缝联动飘字、音效与所有货币统计；
  - `SaveManager` 升级 `schema_version`（如 `1 → 2`），为老存档安全补齐 `"orders": {"active": [], "next_refresh_at": 0}`。

#### 2）特别糖果（稀有变异 & 节日限定配方）
- **新增数据**：在 `data/stations.json` 对应站点 `candies` 下扩展 `is_special: true` / `unlock_condition` 字段，或新建 `data/special_candies.json` 由 `DataRegistry` 合并索引；
- **零重构接法**：
  - 复用 `GameManager.unlocked_candies` 字典存储等级；
  - 美术直接按 `res://assets/art/candies/<special_candy_id>.png` 热替换，无需修改糖果渲染组件！

#### 3）糖云岛旅行（派遣闲置/喜爱的兔兔带回明信片与纪念品）
- **新增文件**：`data/expeditions.json`（目的地、耗时、偏好兔兔品种/星级、明信片池与奖励池）+ `scripts/systems/expedition_manager.gd`；
- **零重构接法**：
  - 出发时间用 UTC Unix 时间戳记录，回归时长结算直接复用 `EconomyManager` 的防系统时间回拨检测逻辑；
  - 带回的旅行明信片直接写入现有 `GameManager.photo_album`（加一个 `"source": "expedition"` 标记），限定纪念立牌/吧唧走 `RewardPipeline.grant([{"type": "collectible", "id": "...", "amount": 1}], "expedition")`！

#### 4）糖果园农场（种植收获原料反哺主塔）
- **零重构惊喜**：`EconomyManager.ingredients` 与 `RewardPipeline` 的 `"ingredient"` 分支**早已预埋了 4 大基础原料槽位**：`sugar`（甜糖）、`cocoa`（可可）、`fruit`（鲜果）、`mint_petal`（薄荷花瓣）！
- **扩展步骤**：
  - 只需新增 `data/farm_crops.json` + 独立的农场面板/顶层露台场景 `scenes/farm/candy_farm.tscn`；
  - 收获作物调用 `RewardPipeline.grant([{"type": "ingredient", "id": "fruit", "amount": 5}], "farm_harvest")`；
  - 在 `EconomyManager` 中可按需开启「消耗原料触发 15 分钟全塔烘焙加速/特制糖果暴击」Buff，完全不破坏原有无原料也能正常挂机的核心体验。

#### 5）兔兔装扮套装 & 纸娃娃套装羁绊
- **零重构惊喜**：`GameManager.bunnies[uid]` 数据结构**早已预留**了 `outfit_id`、`hat_id`、`hand_id` 字段！
- **扩展步骤**：
  - 在 `data/bunnies.json` 中新增 `wardrobe`（`outfits` / `hats` / `hands` 列表）与 `costume_sets`（穿齐同主题 3 件激活全塔 `costume_mult` 套装加成）；
  - 在 `scripts/bunnies/bunny_actor.gd` 的 `_draw()` 中，在底模 `bunnies/base/<breed_id>.png` 之上按固定 Z 顺序依次调用 `CandyDraw.draw_art_override()` 叠画 `outfits/<outfit_id>.png` → `hats/<hat_id>.png` → `hands/<hand_id>.png`；
  - 将总套装加成汇入 `EconomyManager` 的 `costume_mult` 乘区（经济模拟器公式已预留该乘区）。

---

### 4.3 v1.2 扩展小游戏与赛季主题 `.pck` 热更包规范

#### 1）零重构扩充复古街机小游戏
`data/furniture.json` 已通过 `is_arcade_console: true` 标记了房间内可点击启动小游戏的复古游戏机家具。
- **扩充方法**：
  1. 在 `data/furniture.json` 新增一台主题机台（如 `arcade_match3_console`、`arcade_rhythm_mochi`），配置 `"slot": "fo"`, `"is_arcade_console": true`, `"minigame_id": "candy_match3"`；
  2. 在 `scenes/minigames/` 新建对应小游戏场景，统一约定结束回调信号 `minigame_finished(score: int, rewards: Array)`；
  3. 消耗 `arcade_ticket`（街机币），结算统一走 `RewardPipeline.grant(rewards, "minigame_" + minigame_id)` + `StatTracker.set_max("highscore_" + minigame_id, score)`！

#### 2）赛季主题内容包（Godot `.pck` 热扩展方案）
当游戏进入春节、樱花季、万圣糖果夜、圣诞雪屋等赛季运营时，可以将**纯增量内容**打包为独立 `.pck`（例如 `user://dlc/season_sakura_2027.pck`）：
- **标准赛季包目录结构**：
  ```text
  res://seasons/<season_id>/
  ├── manifest.json             # 赛季名称、起止时间、版本号
  ├── data_patch.json           # 增量楼层 / 季节限定家具 / 限定立牌与吧唧 / 扭蛋池 / 订单
  ├── art/                      # 赛季专属 Google Flow 美术（覆盖或新增）
  └── audio/                    # 赛季专属 BGM 与环境音
  ```
- **运行时动态加载 3 步法**：
  1. 启动时扫描 `user://dlc/*.pck`，按序调用 `ProjectSettings.load_resource_pack(pck_path, true)` 挂载虚拟文件系统；
  2. 在 `DataRegistry.reload_all()` 末尾遍历 `res://seasons/*/data_patch.json`，以「按 `id` 增量追加或安全覆盖」方式合并到 `_stations_by_id` / `_furniture_by_id` / `_collectibles_by_id`；
  3. 美术资源直接落入约定的 `res://assets/art/...` 路径即可自动生效，整个赛季上线/下线无需重编译主客户端逻辑！

---

## 5. 高频避坑与长会话性能卫生守则

| 场景 | 踩坑表现 | 正确做法 |
| :--- | :--- | :--- |
| **2D 编辑器截图报错** | 调用 `editor_screenshot()` 默认参数报 `viewport_not_3d` | 本项目是 2D 游戏：编辑态必须传 `source="viewport_2d"`，运行态必须传 `source="game"` |
| **运行态截图静止不更新** | 返回 `stale_frame: true` | Windows 上 Godot 游戏窗口最小化或完全被遮挡时会暂停主循环；点击任务栏恢复游戏窗口前台焦点后重截 |
| **启动黑屏但 `game` 日志空白** | `logs_read(source="game")` 啥也没报 | 启动期 GDScript 语法/加载错误发生在 `_mcp_game_helper` 挂接前！立刻查 `logs_read(source="editor")` |
| **改完代码跑 `test_run` 仍测到旧逻辑** | `test_run` 返回 `cache_warning` | Godot 对 `preload()` 的 GDScript 有内存缓存；改了核心 Autoload 或被 preload 依赖后，先重启 Godot 编辑器再跑回归 |
| **直接改脚本后找不到新 `class_name`** | 新建类在资源面板里报错未定义 | 调一次 `filesystem_manage(op="scan")` 强制重建全局类表 |
| **长会话越来越慢 / 批量看图卡顿** | 超过 ~150k Token 或塞入大量截图后 TTFT 飙升 3–7 倍 | 单主会话控制在 ~15 轮或 <150k Token 内，阶段完成及时用 **`/compact`** 压缩或新开会话；**不要在会话中途频繁切换模型/Plan Mode**；如要一次性审 5–10 张 Google Flow 截图，让 Neon 4 派子代理看图并返回纯文字报告！ |
| **存档结构演进安全** | 新加字段导致旧存档读档崩溃 | 永远用 `dict.get("new_key", default_value)` 防御性读档，并在 `SaveManager` 中递增 `SCHEMA_VERSION` 写一次性迁移函数 |
