# 《Potions & Spells》v0.10.0 拆解分析与「糖果屋」Godot 架构映射报告

> [!NOTE]
> **声明**：本报告通过 `craft-anything`（v0.6.1）对本地安装包 `Potions+&+Spells_+Witch+Games_0.10.0_APKPure.xapk` 的归档清单、Unity 序列化对象目录与类/资源命名结构进行静态结构分析，**未提取或复用任何原作美术、音频或数值内容**，一切结论仅供独立游戏系统架构与管线设计学习交流。

---

## 一、包体结构与技术栈全景（实测数据）

### 1. 安装包与体量分布

安装包为 APKPure Split XAPK（总计 **366.91 MB**，解压后 **384.73 MB**），由 `com.rogueharbour.potionsandspells.apk`（Base，343.36 MB）与 `config.arm64_v8a.apk`（ARM64 原生库，41.37 MB）组成。

| 模块分类 | 文件数 | 压缩后体积 (MB) | 说明 |
| :--- | ---: | ---: | :--- |
| `assets/bin/Data`（Unity 核心 + `resources.assets`） | 12 | 167.15 | 含 `data.unity3d`（137.1 MB，LZ4HC 压缩，解压 `.resS` ~409 MB）与 `global-metadata.dat`（15.46 MB） |
| `classes*.dex`（Java/Kotlin 与广告聚合 SDK） | 11 | 73.71 | AppLovin MAX、Meta Audience Network、Moloco、Pangle、Mintegral、Helpshift 等大量商业广告 SDK |
| `assets/furniture`（家具包） | 2 | 23.90 | **1,175 个家具 Prefab + 210 张纹理 + 1 张图集**，单件均摊仅 ~20 KB |
| `assets/main`（核心角色/灵宠/任务包） | 2 | 23.33 | 通用女巫骨架、54 只灵宠骨架、197 件基础服装、181 个任务 NPC 头像 |
| `assets/*`（功能包 + 主题服装包 + 广告模板） | 92 | 23.03 | `tarot`(3.26 MB)、`guidance`(3.49 MB)、`bakery`(1.80 MB)、`storyboard`(0.99 MB)、15 套主题服装包 |
| `assets/events`（11 个限时活动 LTE） | 22 | 10.02 | 均摊仅 **~0.91 MB / 活动**（含商店配置、UI、季节地块换皮） |
| `assets/seasons`（12 星座赛季） | 24 | 7.74 | 均摊仅 **~0.65 MB / 赛季**（`sea_aries` ~ `sea_pisces`） |
| 其他（`res/`、`META-INF`） | 1,991 | 6.43 | Android 清单、图标、多语言系统资源 |

> [!TIP]
> **对「糖果屋」的体量启示**：原作包体中有近 1/5（73.7 MB + 部分原生库）被海外多平台广告聚合 SDK 占据；在 Godot 4.7 中采用同样的「主包 + 主题/季节资源包 + 图集化家具」思路，首版（v1.0）完全可以控制在 **40–80 MB** 以内。

### 2. 引擎与核心中间件

- **引擎**：Unity **6000.3.23f1**（Unity 6.3）+ **IL2CPP**（`libil2cpp.so` 101.23 MB，元数据 v39）+ **Burst**（`lib_burst_generated.so`）
- **2D 骨骼动画**：**Spine 2D**（`SkeletonGraphic` / `SkeletonBinary` / `SpineAtlasOptimizer`），角色、灵宠、生产站、彩蛋均用 Spine `.skel` 驱动
- **UI 与动效**：全量 **UGUI (`RectTransform` + `CanvasRenderer`)** + **DOTween**（弹窗、数值滚动、金币飞入）+ **ParticleSystem**（`resources.assets` 中多达 8,122 个粒子系统实例）
- **后端与防作弊**：**PlayFab**（`PlayFabDataAPI`、`PlayFabTimeProvider` 服务端校时、`RemoteSaveSnapshotSystem`、`CloudSaveOverwriteGuard` 云存档防覆盖）+ Firebase Analytics / Crashlytics

### 3. 核心工程架构范式（最值得借鉴的 4 大支柱）

从 `globalgamemanagers.assets` 拆解出的 **4,834 个 C# `MonoScript`** 显示，该项目采用了高度统一的数据驱动架构：

```mermaid
flowchart LR
    Data["175 份静态配置表\n(Buildings / WitchTalents / PIR / ...)"] --> Service["领域 Service + Model\n(WitchService / BuildingService / PIRSystem)"]
    Save["PersistentData + Migration 链\n(Migration0_9_0 -> 0_10_0)"] <--> Service
    Service --> DynNum["DynamicNumber 动态数值总线\n(BuildingLevel / Currency / MatchingTalent...)"]
    DynNum --> Quest["章节任务 / 每日目标 / 成就 / 新手引导\n(纯配置条件监听)"]
    Quest --> Award["AwardableHandler 统一发奖管线\n(货币 / 角色 / 服装 / 家具 / 抽卡券)"]
    PIR["定时互动彩蛋 PIRSystem"] --> Award
    Mini["6 大内置小游戏 / 扭蛋 / 商店"] --> Award
    Award --> Service
```

1. **严格分层**：每个业务域都遵循 `Model`（运行时模型）+ `PersistentData`（可序列化存档结构）+ `Service`（逻辑）+ `ServiceBootstrap`（初始化注入）+ `View` / `Popup`（表现）。
2. **`*DynamicNumber` 动态数值总线**：代码中存在数十个 `DynamicNumber` 实现（如 `BuildingLevelDynamicNumber`、`StationHasMatchingTalentDynamicNumber`、`DailyGoalsCountByStateDynamicNumber`、`EggsHatchedDynamicNumber`、`TimeWarpsUsedDynamicNumber`）。**所有任务进度、成就条件、引导触发器、商店解锁条件全部只读一个统一的数值键**，使项目可以用 988 KB 的 `ChapterSubQuests` 纯数据表驱动 18+ 章节而无需手写任务逻辑。
3. **`*AwardableHandler` 统一发奖管线**：货币、建筑、女巫、服装碎片、家具、塔罗牌、扭蛋抽次、洗练券、赛季通行证全部抽象为 `Awardable`，任何入口（任务/彩蛋/订单/小游戏/签到/礼包）都走同一套发奖与飞字特效（`CurrencyBurst`）。
4. **生产级存档迁移链**：内置 `GameMigrationStep`（`Migration0_9_0`、`Migration0_9_1`、`Migration0_10_0`、`CollectionMigration`、`CostumeMigration`、`LevelMigration`、`TimewarpInventoryMigration`）与 `CreateSnapshotOnLoadStep / OnSaveStep` 快照保护，确保长线更新不炸老玩家存档。

---

## 二、玩法系统深度拆解（基于 175 份数据表与核心类实证）

### 1. 地图与生产站体系
- **空间结构**：P&S 采用 **六边形地块图（Hex Tilemap）**（`HexagonalRuleTile`、`GameTileManager`），配合 `ConstrainedCamera` 拖拽缩放。
- **建筑分类**（`Buildings` 180 KB + `FarmingBuildings` 13.3 KB）：
  - `BuildingMapObjectView`：核心生产站（产出售卖物品，支持 `BuildingSwappingHelper` 互换位置与 `BuildingSkinCellView` 建筑换肤）
  - `BrokenBuildingMapObjectView`：待修复废墟（前置解锁仪式感，点击弹出 `BuildingRepairPopup`）
  - `FarmingBuildingMapObjectView` / `FarmingPlotMapObjectView`：农场作物与宝石地块（`FarmingPlotGeneratorGroupModel`）
  - `CraftingBuildingMapObjectView`：工艺/制作建筑（配合 `Blueprints` 114 KB、`Recipes` 118 KB、`CraftingSkills` 122 KB）
  - 功能性地图建筑：`ShopBuildingMapObjectView`、`TarotBuildingMapObjectView`、`CosmeticBuildingMapObjectView`、**`OfflineChestMapObjectView`（地图上可见的实体离线宝箱！）**
- **关键体验 QoL**：
  - `BuyMultiplierService`（x1 / x10 / x100 / Max 升级倍率切换）
  - `AutoLevelEnabledDynamicNumber` 与 `product_collector`（中后期自动收菜/自动升级减负）
  - `BuyBuildingLevelsHintSource`（智能提示性价比最高的升级站）

### 2. 角色（女巫）养成体系
- **数据结构拆解**：角色配置拆分为极细的正交表——`WitchTypes`（19 KB 品种/基础定位）、`WitchTypeSets`（25 KB 收集套组）、`WitchTypeVisuals`（180 KB 外观映射）、`WitchTalents`（63.6 KB 天赋池）、`WitchModifierTalents`（1 KB 词条修饰）、`WitchColorTraits` / `WitchHairColorTraits` / `WitchHairstyles` / `WitchNames`。
- **星级 ⭐ × 好感度 ❤ 二维矩阵**：
  - 核心数值表直接命名为 **`HeartPointsArray`**（升级所需心值阈值）与 **`HeartStarMatrix`**（星级与好感度的二维倍率交叉表），极度简洁且方便调参！
  - 好感度喂养通过 **`Pastries`（29.9 KB 烘焙点心系统）** + `ApplyHeartAccumulatorToWitchCommand` 实现，升星通过 `ApplyStarToWitchCommand` 实现。
- **洗练与改名**：独立 `WitchRerollTicketService` + `RerollTickets`（19 KB，支持 81 种定向/随机洗练券），洗练分为 `RerollWitchTalentPanel`（洗天赋）、`RerollWitchTypePanel`（洗品种）和 `RerollWitchWithTicketPanel`（用券保底洗）。

### 3. 定时互动彩蛋系统（`PIR` 系统）
P&S 把所有定时随机互动统称为 **PIR**（配置表 `PIR` 19.7 KB + `PIRTypes` 6.2 KB），由 `PIRSystem` 统一调度：
- `PIRPotOfGoldController`（`pir_pot_o_gold.skel` + `PotOfGoldCoinShowerVFX`）→ **金罐给金币**
- `PIRTheWispsController`（`fireflies_v1.skel` + `WispsEnergyShowerVFX`）→ **精灵火给知识/提价能量**
- `PIRRavenController`（`crow_cage_2_v1.skel`）→ **乌鸦给装饰点**
- `HatcheryEggMapPIRController` → **地图随机刷出灵宠蛋**
- **体验亮点**：配备 `PIRBadgeButton` + `PIRMapIndicatorController`，当彩蛋刷在屏幕外时，UI 边缘显示追踪角标，点击直接把镜头平滑飞过去，大幅提升点击率与广告转化。

### 4. 任务、章节、订单与新手引导
- **主线强牵引**：`ChapterQuests`（83.7 KB）+ `ChapterSubQuests`（**988.6 KB**，全包最大数据表！）+ `ChapterSideQuests`（134 KB），共 18+ 章，搭配 `guidance/`（85 份聚焦手指引导）与 `storyboard/`（153 段轻剧情对话），前期完全不会让玩家迷茫。
- **日常与长线**：`DailyGoalsMilestone`（5 KB 活跃度宝箱）+ `DailyGoalsCompletedRewards` + `Objectives`（230 KB）+ `Achievements`（141 KB）+ `SpecialOrders`（特殊订单）+ `LoginRewards`（登录签到）。

### 5. 小游戏、灵宠、塔罗与扭蛋体系
P&S 的中后期留存靠「轻度小游戏 + 多维度收集」撑起：
- **6 款轻量小游戏**（全部由 `MiniGameStartPopupBase` 统一入口）：
  1. `potion_mixer`（682 KB，核心炼药合成小游戏，配 `minigame_alchemy_desk.skel`）
  2. `minigame_connect`（连线/晶石合成 `ConnectMergeSelection`）
  3. `minigame_dice`（大富翁掷骰子 `DiceGameTile`）
  4. `minigame_memory`（翻牌记忆，含冬日活动变体）
  5. `minigame_plinko`（弹珠台）
  6. `bakery_minigame`（烘焙点心喂女巫）
- **灵宠孵化（Hatchery）**：`HatcheryEggs`（5.6 KB）+ 54 只 Spine 灵宠（猫、兔、猫头鹰、狐狸、渡鸦、龙等）。
- **塔罗占卜（Tarot）**：22 张大阿尔克那牌（`TarotCards` + `TarotSets`），兼具收集加成与翻牌仪式感。
- **扭蛋（Gachapon）**：`PullSources`（368 KB）+ `PullTemplates`（39 KB）+ `PoolRewards`（36.5 KB）+ 强制公示概率弹窗 `GachaponOddsPopup` / `BlueprintGachaponOddsPopup`。

### 6. 装扮、家具与长线赛季运营
- **装扮系统**：`CostumePieces`（**903.9 KB**）+ `CostumeSets`（113 KB）。核心机制验证：**拥有即生效，重复自动转碎片用于升级服装等级（`CostumePieceShardCost` + `CostumePieceLevelDynamicNumber`）**，集齐套装再触发套装加成。
- **家具与女巫房间**：`FurniturePieces`（427 KB）+ `FurnitureSets`（209 KB）+ `FurnitureSpecialShop`。关键性能优化：**`WitchRoomSnapshotRenderer` + `WitchRoomSnapshotCache`**，玩家装修完房间后把房间渲染成缓存缩略图，浏览 50 个房间列表时无需同时实例化所有家具节点！
- **12 星座赛季 + 11 限时活动 + 巡回商队**：
  - 赛季包（`sea_aries`~`sea_pisces`）与活动包（`lte_winter`、`lte_samhain`、`lte_bakery` 等）完全解耦，甚至支持在冬日活动时动态替换地图边缘地块与雪地规则瓦片（`xmas_tile_edge_*.png` + `decorationTileRuleSnow.asset`）。
  - `CaravanShopRotation`（`lunar_caravan.skel`）提供周期轮换商店，制造回流盼头。
- **商业化细分**：`Purchasables`（457 KB）中内置非付费/付费分层折扣（`diamond_discount_nonspender` vs `diamond_discount_spender`）、阶梯礼包（`ChainedPurchasesPopup`）、存钱罐（`ShopItemPiggyBankComponent`）、免广告卡（`ad_remover`）、VIP 月卡、自动收集器与时间跳跃（`TimeWarp`）。

---

## 三、美术、动画与音频资源体系深度分析（给 Google Flow + Godot 4.7 的工业标准）

### 1. 角色与模块化换装管线（极高复用率）

P&S 没有为每个角色画一整套独立帧动画，而是采用 **「1 套通用骨架 + 运行时调色 + 4 槽位换装部件」**：
- **底模骨架**：1 个 `witch_rig.skel`（1.95 MB）+ 8 张图集页，由 `WitchSpineColorController` 动态染色皮肤/发色/瞳色，并配 `PaperdollBlinker` 自动眨眼。
- **换装 4 槽位命名规范**（跨 15 个主题包统一）：
  - `*_ou.png`：服装/连衣裙（Outfits，164 件）
  - `*_rh.png` / `*_sh.png`：常规帽 / 特殊头饰（Hats，154 件）
  - `*_wa.png`：手持物/魔杖（Wands，136 件）
  - `*_fa.png`：面部/配饰（41 件）
- **纹理打包**：全部压进 **2048×2048 ASTC 6x6 SpriteAtlas**（如 `CostumePieces` 仅占 3 张 2048 图集）。

> [!TIP]
> **糖果屋 + Google Flow + Godot 4.7 最佳实践**：
> 在 Godot 4.7 中无需购买 Spine 商业授权，可用 **Godot 原生 `Skeleton2D` + `Bone2D` + `Polygon2D`（或轻量多层 `Sprite2D` 纸娃娃 + `AnimationPlayer` Q 弹缩放/呼吸/眨眼/搅拌动画）** 复刻完全相同的结构：
> - 1 套标准兔兔身体底模（用 Shader 动态换毛色/斑纹，瞬间衍生布偶兔、垂耳兔、焦糖兔、奶油兔、草莓兔等 30+ 品种！）
> - 4 个独立透明 PNG 挂点：`hat`（头饰）、`outfit`（小裙子/围裙）、`hand`（糖勺/搅拌棒/魔杖）、`face`（腮红/眼镜/表情），在 Google Flow 中用**固定机位 + 统一比例参考图**批量生成部件图，经 GravityPort 归档后一键导入 Godot！

### 2. 建筑 3 阶进化与小宠合图规范
- **建筑视觉成长**：从 `resources.assets` 中的 `.skel` 命名可见（如 `fairy_fountain.skel` → `fairy_fountain_2_v1.skel` → `fairy_fountain_3_v1.skel`；`bat_belfry` → `bat_belfry_3_v1`），生产站按里程碑等级分 **1~3 阶外观进化**，给玩家强烈的视觉正反馈。
- **小宠/NPC 高密度合图**：54 只灵宠全部共享 **1 张 `familiars.atlas`**（仅 8 MB 显存），避免 Draw Call 爆炸。

### 3. 家具 5 槽位工业规范（1,175 件仅 23.9 MB 的秘密）

实测 `assets/furniture.manifest` 共 **1,175 个家具 Prefab**，全部严格遵循 `<theme>_<slot>_<item>_<index>` 命名规范：

| 槽位代码 | 含义 | 数量 | 占比 | 单主题建议配比（以 24 件/主题为例） |
| :--- | :--- | ---: | ---: | :--- |
| `de` | 小摆件 Decor（蜡烛/抱枕/甜品/盆栽/灯） | 485 | 41.3% | 9–10 件（提升桌面与角落丰富度，性价比最高） |
| `wo` | 墙面挂饰 Wall Object（窗户/画框/书架/挂饰） | 301 | 25.6% | 6–7 件 |
| `fo` | 地面大件 Floor Object（床/沙发/桌椅/地毯/柜） | 252 | 21.4% | 5–6 件 |
| `fl` | 地板 Floor | 66 | 5.6% | 1–2 款 |
| `wp` | 墙纸 Wallpaper | 63 | 5.4% | 1–2 款 |

- **套系结构**：40+ 完整主题，每套约 **25–35 件**（含 12 星座套 + 季节套 + 风格套如 `cottage` / `bakery` / `starhaven` / `arcade`）。
- **糖果屋借鉴**：Google Flow 生产家具时严格按这套 **5 槽位编码**（例如 `strawberry_wp_01.png`、`strawberry_fo_bed_01.png`、`strawberry_de_macaron_01.png`），配合统一等轴/正侧透视角，能无缝放进兔兔房间网格！

### 4. 音频设计规范（实测 63 个核心音效）

从 `sharedassets0.assets` 拆解出的 63 个 `AudioClip` 命名暴露了治愈系放置游戏音频设计的 4 条黄金法则：
1. **三连变体防疲劳**：高频触发音效永远准备 3 个轻微音高/音色变体随机播放（`CoinJingle_01/02/03`、`AddItem_MN_01/02/03`、`StarGliss_Up_MN_01/02/03`、`Btn_Gen_ST_02/03`）。
2. **正反向配对**：打开/关闭弹窗共用正放与倒放音效（`Bubble_ST_01` 与 `Bubble_ST_01_rev`、`Pop_Out_ST_02` 与 `Pop_Out_ST_02_rev`），听感极度丝滑且省成本。
3. **马林巴 / 竖琴 / 铃铛音阶**：治愈感主要来自木琴按钮（`Btn_Marimba_ST_02`）、竖琴琶音（`Harp_Gliss_CSharpMA`、`Harp_Gliss_Bb9`）、风铃（`Bell_Gliss_CMA`）和泡泡咕嘟循环（`Poison_BubbleLoop_MN_01`）。
4. **声道规范**：界面反馈/音乐用立体声（`_ST`），场景物体交互用单声道（`_MN`）。

---

## 四、逐项映射到「糖果屋（兔兔糖果塔）」①–⑮ 架构与落地方案

| 模块 | 糖果屋设计定位 | P&S 拆解实证参考 | Godot 4.7 落地架构与优化建议 | 版本 |
| :--- | :--- | :--- | :--- | :---: |
| **① 生产站体系** | 3 主站（熬糖锅/果冻模具/巧克力炉）+ 原料站「一建三筑」+ 同类继承等级 + 每站自带兔兔 | `Buildings`(180KB) + `BuildingSwappingHelper` + 3 阶外观进化 + `BuyMultiplierService` | 用 `stations.json` 驱动；原料站建 1 座即往 3 主站乘区注入对应糖果配方；**强烈建议 v1.0 就带 x1/x10/Max 升级切换与 3 阶站点外观进化** | **1.0** |
| **② 兔兔（角色）** | 稀有度 + 主/副技能 + ❤喂糖 / ⭐喂马卡龙 + 占卜台重抽（首版不做疲劳） | `WitchTypes` + `WitchTalents` + **`HeartStarMatrix`** + `Pastries` + `RerollTickets` | `bunnies.json` 直接采用 **二维 `heart_star_matrix` 查表**（清晰无公式漂移）；用 1 套兔兔骨骼/纸娃娃 + 换色 Shader + 自动眨眼脚本 | **1.0** |
| **③ 货币与资源** | 金币(字母进位)、星星糖、甜蜜值、装饰点、4 原料、糖晶、3 券 | `NumberShortNames` + `FourDigitShortNumberReplacer` + 独立货币飞字特效 `CurrencyBurst` | Godot Autoload `EconomyManager` + 自定义 `BigNumber`（`mantissa: float, exp: int`，4 位有效数字字母进位：`a, b, c... aa, ab...`） | **1.0** |
| **④ 经济数值框架** | 独立乘区相乘 + 指数成本 + 离线收益防回拨 + Python 模拟器跑 1/3/7/30 天曲线 | `EconomyBoosters` + `OfflineChestMapObjectView` + `GameClockService`（服务端校时） | **把离线收益做成塔底/门口的「糖果储蓄罐」实体**（比纯弹窗更有治愈感）；本地单机防回拨采用 `Time.get_unix_time_from_system()` + `Time.get_ticks_msec()` 单调时钟差值 + 存档签名校验；先用 Python 模拟器定死 `economy.json` | **1.0** |
| **⑤ 定时互动彩蛋** | 糖罐精灵、星星精灵、小喜鹊、云朵气球兔（位置随机取楼层槽位） | `PIRSystem`（金罐/精灵火/乌鸦/蛋）+ **`PIRMapIndicatorController`** 屏幕外追踪角标 | 统一 `EventController` 读 `events.json`；**因为糖果塔是纵向多层滚动，务必借鉴 P&S 做屏幕边缘「彩蛋定位气泡」，点击平滑滚屏到对应楼层** | **1.0** |
| **⑩ 楼层与装修** | 糖果塔逐层解锁 + 每兔独立房间 + 家具商店定时/广告刷新 | `furniture` 5 槽位编码（`de/wo/fo/fl/wp`）+ **`WitchRoomSnapshotCache`** 缩略图缓存 | 每层作为独立 Scene（主题背景 + 站点槽 + 兔房门入口 + 公共摆件槽）；兔房装修后用 Godot `SubViewport` 截缩略图缓存，列表滑动 0 卡顿 | **1.0** |
| **⑪ 拍照** | 兔兔头顶相机 + 相册/相框/贴纸 + 自动季节天气水印 + 每日首张双倍 | P&S 仅做内部 `WitchRoomSnapshotRenderer`，未做玩家向拍照相册——这是《猫咪和汤》+ 糖果屋的**核心差异化卖点** | Godot `SubViewport` 截取当前兔兔/楼层局部，叠加贴纸与「季节/天气/时间」印章保存至 `user://photos/`，与礼物共享冷却 | **1.0** |
| **⑥ 订单/日常/成就** | 限时兔客人订单 + 每日 5 目标 + 里程碑成就 | **`DynamicNumber` 总线** + `DailyGoalsMilestone` + `Achievements` + `SpecialOrders` | **务必在 v1.0 底层就预埋 `SignalBus` + `StatTracker`（轻量版 `DynamicNumber`）**，到 v1.1 接入订单/日常/成就零重构！ | **1.1** |
| **⑦ 特别糖果与旅行** | 主糖+配料组合 + 糖云岛旅行带回配料/明信片/新兔兔 | 对应 P&S 的 `Recipes` + `Storyboard` 明信片收集 | 复用 `SubViewport` 明信片模板 + 计时器队列（`TravelManager`），作为持续热更的核心内容承载体 | **1.1** |
| **⑧ 糖果园（农场）** | 2 层解锁果树/可可/薄荷/花瓣 + 糖晶矿 + 天气联动 | `FarmingBuildings` + `FarmingPlotGeneratorGroupModel` + `RainForecast/SunnyForecast` | 与生产站共用 `Plot` 抽象，仅切换为「种植→倒计时(雨天系数加速)→一键收割」状态机 | **1.1** |
| **⑨ 装扮与收藏** | 拥有即生效 + 套装倍率 + 立牌/吧唧图鉴 + 重复转碎片 | `CostumePieces`（重复转碎片升级）+ `CostumeSets` + `TarotSets` | 数据结构直接参考 `CostumePiece`（`id, slot, set_id, level, shards`），**收藏总倍率缓存在 `EconomyManager`，仅在获得/升级时重算** | **1.1** |
| **⑫ 小游戏与抽取** | 家具游戏机（打地鼠/切糖果/兔子占卜/云朵钓糖）+ 保底扭蛋 `gacha.json` | 6 款统一接口 `MiniGameStartPopupBase` + `PullSources`/`PullTemplates` + 概率公示弹窗 | 每个小游戏独立 Scene 继承 `BaseMiniGame`，返回统一 `Awardable` 列表；扭蛋 `gacha.json` 内置软/硬保底计数器与概率公示页 | **1.2** |
| **⑬ 昼夜/四季/天气** | 纯视觉/拍照/彩蛋表现，不改核心产出（保持和原作 90% 一致） | P&S 靠 `lte_winter` 局部换瓦片 + `RainForecast` 预埋 | Godot 4.7 中用 `CanvasModulate` + 昼夜渐变 `GradientTexture1D` + `GPUParticles2D`（樱花/萤火虫/枫叶/雪花/细雨）即可极其优雅地低成本实现 | **1.2** |
| **⑭ 赛季与运营** | 四季赛季 + 节日活动（春樱/夏冰/万圣/圣诞）+ 4–6 周小版本 | 12 `sea_*` 赛季包(0.65MB/个) + 11 `lte_*` 活动包(0.9MB/个) + `CaravanShop` | 利用 Godot `.pck` 资源包（`ProjectSettings.load_resource_pack`）实现**独立活动包/赛季包热扩展**，与主逻辑彻底解耦 | **之后** |
| **⑮ 变现** | 可选激励视频 + 钻石时间跳跃 + 礼包（无强制广告） | `AdBoostPopup` + `TimeWarp` + `ChainedPurchasesPopup` + `ShopItemPiggyBank` | v1.0 预留 `MonetizationAdapter` 抽象接口（本地 Mock 返回成功，方便测试；上线前再接真实广告/支付 SDK） | **之后** |

---

## 五、5 条最关键的工程避坑建议（来自本次拆解）

1. **从 v1.0 第一天就建好「3 个底层骨架」**：
   - `StatTracker`（对应 P&S 的 `DynamicNumber`）：所有事件（升级、产糖、拍照、领彩蛋、建站）上报统一计数器，v1.1 的订单/日常/成就直接零代码配置接入。
   - `RewardPipeline`（对应 P&S 的 `AwardableHandler`）：统一发奖协议 `{type, id, amount}` + 统一飞字动效，避免每个系统各写一套加币逻辑。
   - `SaveManager` 带 `schema_version` 与迁移钩子（对应 P&S 的 `Migration0_9_0 -> 0_10_0`），保证 1.0 → 1.1 → 1.2 平滑升级不丢档。
2. **经济模拟先行于写死数值**：不要边写 Godot 边拍脑袋填数字。先把 **Python 30 天经济模拟器** 跑通，验证「前 10 分钟第 2 站、首日 3 站+1 层、首周 12 站+2 层」的爽感斜率，自动导出验证后的 `economy.json` 和 `stations.json`。
3. **兔兔与家具美术务必「编码先行」**：在用 Google Flow 批量出图前，先定死 4 槽位换装（`ou / hat / hand / face`）与 5 槽位家具（`wp / fl / fo / wo / de`）的画布尺寸、锚点位置和命名规则，再用 GravityPort 按槽位建 Stack 分组管理，避免后期返工。
4. **纵向糖果塔的防遗漏导航**：糖果塔楼层增多后，彩蛋（糖罐精灵/小喜鹊/云朵兔）、待拍照兔兔、可升级站点容易滚出视野；直接借鉴 P&S 的 `PIRMapIndicatorController`，在屏幕上下边缘提供一键跳转提示气泡。
5. **房间列表性能护城河**：兔兔超过 15 只后，切忌在楼层或房间总览里同时激活全部房间装饰节点——采用 Godot `SubViewport` 生成并缓存房间静态缩略图，点进单个房间时再加载交互节点。
