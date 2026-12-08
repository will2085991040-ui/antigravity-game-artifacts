# 《兔兔们的糖果屋 (Candy Bunny Tower)》v4.0 全量 1:1 对标主台账与模块化工作室生产指南

> **文档定位**：本项目最高优先级「**单一真相源（Single Source of Truth）**」总台账与内容工业化生产手册。  
> **对标依据**：基于本地静态逆向拆解报告 [`cats-soup-teardown/REPORT.md`](file:///C:/Users/mine/.gemini/antigravity/scratch/cats-soup-teardown/REPORT.md)（*Cats & Soup* `base.apk.1`，9,619 个 AssetBundle、194 张实体数据表）与 [`potions-spells-teardown/REPORT.md`](file:///C:/Users/mine/.gemini/antigravity/scratch/potions-spells-teardown/REPORT.md)（*Potions & Spells* `v0.10.0`，Unity 6.3 + Armoury 42 DLL 商业化与 LiveOps 中台）的洁净室结构比对，全部设计均为 **100% 原创糖果 + 兔兔绘本风（Godot 4.7 · 9:16 竖屏 `720×1280`）**。

---

## 第一部分：四维全景 1:1 资产与系统对标矩阵

下表覆盖游戏内全部 15 大核心内容与技术资产维度的横向精确对标（精确到具体文件与数量）：

| 资产 / 系统类别 | 《猫咪和汤》`base.apk.1` | 《Potions & Spells》`v0.10.0` | 本作 v3.0 基线 | **本作 v4.0 当前落盘 & 终极目标** | 单源配置文件 / 代码入口 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **主烹饪线 & 原料工坊站** | `3 Cook` (`Soup/Juice/Fry`) + `63 Material` = **66 站**（192 道菜谱） | 原料货架 + 坩埚/蒸馏器/附魔台（按章节扩展） | `3 Master + 42 Material` = **45 站**（129 糖果） | **100% 1:1 达成：`3 Master + 63 Material = 66 站`，`192` 道独特糖果** | [`data/stations.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/stations.json)、[`data/candies_mapping.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/candies_mapping.json) |
| **休息设施（双货币核心）** | `59` 座 `defWorkType.Energy` 设施（+1 幼猫跳球），产出菜谱点，夜间加成 | `CurrencyGenerator` + 宁静水池等纯产出建筑 | `12` 座（分布 1F–6F） | **100% 1:1 达成：`59` 座糖果兔休息设施**（分布 1F–18F，夜间 1.5× 甜蜜值） | [`data/rest_stations.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/rest_stations.json) |
| **塔层架构 / 主题 / 夜灯** | `26` 套森林主题 + `122` 盏夜灯 + `22` 脚步特效 + 森林扩环 | 单主场景大地图 + 可移动/交换/镜像建筑地块 | `12` 层竖版糖果塔（1F–12F） | **v4.0 已落盘 `18` 层竖版糖果塔**（全套暖色粉彩壁纸/木地板）；目标扩展 `12+` 主题皮肤 & `24+` 挂灯 | [`data/stations.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/stations.json) (`floors`) |
| **角色品种与成长系统** | `50+` 猫咪品种 + `1–5★` 专精 + `1–10♥` 爱心 + `6` 全局副词条 | 女巫 Spine 10 部位染色 + 天赋匹配 + 星级/好感甜点喂养 | `16` 种兔兔 + `7` 副词条 + 5×10 矩阵 | **100% 1:1 达成：`50` 种原创绘本兔兔**（常见 18 / 稀有 15 / 史诗 11 / 传说 6）+ 4 耳型 + 7 全局副词条 | [`data/bunnies.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/bunnies.json) |
| **糖果产物与配方等级** | `192` 道汤/果汁/炒菜，最高配方等级 `MAX.RECIPELV = 1,100` | `RecipeService` + `CostCurve` 批量升级（x1/x10/Max） | `129` 道糖果，`max_recipe_level = 1,100` | **100% 1:1 达成：`192` 道原创糖果**，使用甜蜜值升级（上限 `1,100`），8 槽售卖托盘 + 5% 暴击金糖 | [`data/stations.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/stations.json)、[`data/economy.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/economy.json) |
| **装扮换装（纸娃娃）** | `1,629` 装备 Prefab（694 帽 / 503 饰 / 拥有即生效 / Lv10 碎片） | 62 帽 + 100+ 服装 + 35+ 法杖，碎片升星 + 套装加成 | `24` 件 / `6` 套（4 槽位） | **v4.0 翻倍至 `48` 件 / `12` 套完整 4 槽位套装**（`hat/outfit/hand/face`，全量绑定 `art_path`，拥有即生效） | [`data/costumes.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/costumes.json) |
| **迷你萌宠伙伴** | `290` 只 Pet Prefab（地面寻路 `Pet_Ground` + 空中漂浮 `Pet`），5♥解锁第2槽 | 11 种主题蛋孵化屋 + 6 屏首蛋情感引导 + 魔宠取名 | `16` 只（地面 11 + 飞行 5） | **v4.0 翻倍至 `32` 只地面/飞行迷你萌宠**（5♥解锁第2槽，全图跟随+被动加成）；中长期可扩展至 64–120 只 | [`data/pets_friends.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/pets_friends.json) |
| **钓鱼池 & 水晶水族馆** | `126` 鱼类/饵料贴图，水族馆容量 `100` 鱼 + `3` 观鱼猫，双全局加成 | 烘焙/农场等外围循环 | `24` 种鱼（容量 80） | **v4.0 扩充至 `60` 种原创糖果鱼**（常见 24 / 稀有 18 / 史诗 12 / 传说 6，**10 种差异剪影**，水族馆容量 `100`）；目标 120+ | [`data/fish_aquarium.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/fish_aquarium.json) |
| **家具装修与迷你房间** | `2,111` 迷你屋家具 + `1,127` 猫塔 3D 道具（50 层 Z 轴 / 6 预设） | `1,386` 家具资产（30+ 主题 / 展厅购物车 / 套装增益） | `38` 件家具（5 主题 5 槽位 + 展厅试装车） | **v4.0 保持 `38` 件高精家具 + 复古街机**，支持自由试装购物车；v4.x 路线扩至 `120+` 件 / `12` 主题 + 顶层派对厅 | [`data/furniture.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/furniture.json) |
| **收藏谷子 / 塔罗 / 特别糖** | `67` 收藏套装 + `121` 幼猫旅行明信片 + `150` 冰箱贴板 | `22` 张大阿卡纳塔罗 + `80+` 烘焙甜点 + 12 星座赛季 | `16` 立牌吧唧 + `22` 塔罗 + `15` 特别糖 + `6` 旅行地 | **融合双大作精华**：16 立牌吧唧 + 22 完整大阿卡纳塔罗 + 15 特别糖果 + 6 旅行目的地 + 100 拍立得相册 | [`data/collectibles.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/collectibles.json)、[`data/tarot_22.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/tarot_22.json)、[`data/travel_special.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/travel_special.json) |
| **功能建筑与内置小游戏** | 钓鱼/水族馆/抓娃娃机/5模式天文台/商队象/9冒险小游戏/2子游戏/刮刮卡 | 6 大内置休闲小游戏（倒水/连水晶/骰子/翻牌/弹珠/烘焙擦拭）+ 农场双工艺 | 钓鱼+水族馆+抓娃娃机+5模式占卜+6合1街机+双农场双工艺 | **全功能矩阵已实装**：涵盖 *Cats & Soup* 全部日常仪式 + *Potions & Spells* 6 大街机 + 农场裁缝/木工双工艺 | [`data/events.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/events.json)、[`data/farm_craft.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/farm_craft.json) |
| **任务、LiveOps 与商业化** | 每日/成就/活动蜗牛/7日签到/月卡/免广告树懒/时间券 | Armoury 中台：DynamicNumber / 保底抽卡 / 商队轮换 / 12 赛季 / 丰饶之罐 / 连环礼包 | 10 章节 + 每日 + 15 成就 + 12 特殊订单 + 4 赛季 + 丰饶之罐 + 连环礼包 | **Armoury 级中台已实装**：支持保底扭蛋、商队权重轮换、四季通行证、7日签到、丰饶之罐、时间扭曲、连环礼包 | [`data/quests_orders.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/quests_orders.json)、[`data/seasons_events.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/seasons_events.json)、[`data/shop_offers.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/shop_offers.json) |
| **着色器与光影氛围** | `32` 自定义 Shader（`OutlineUnit` 描边、`GlowRimLight`、`MapGrass`、`SleekRender` 泛光） | Unity 6.3 URP 2D + 液体分层 Shader（倒水瓶） | Godot 2D 矢量描边 + 昼夜四季天气粒子 + 窗光叠加 | **v4.0 已实装 `6` 组核心 CanvasItem Shader**（描边边缘光、绘本纸纹、暖灯泛光、水波焦散、微风摇曳、水彩卡片）+ 昼夜天气氛围节点 | `assets/shaders/*.gdshader`（见 Zone 6） |
| **动画集与活态世界 AI** | `26` 动画包（`cat1` 1.35MB、工作/搬运/休息循环、青蛙/抓娃娃/煮汤） | Spine 2D 骨骼动画 + DOTween 弹性动效 | 4 状态活态 AI（工作/搬运送糖/巡游休息/互动）+ 10 种休息动效 | **活态 4 状态 AI 已实装**；v4.x 支持 6 帧横向精灵表（`idle/work/walk`）与 Godot `AnimationPlayer` 无缝挂载 | [`scripts/bunnies/bunny_actor.gd`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/scripts/bunnies/bunny_actor.gd) |
| **音乐 BGM 与 ASMR/SFX** | `73` 首 BGM（点唱机自选）+ `64` 组 ASMR/SFX + `9` 通道 AudioMixer | 3 连防疲劳拟音池 + 界面配对音效 | `5` 通道独立滑块 + 点唱机 + 程序化 Major-9th 摇篮曲 + Lyria 6 轨 + TTS 16 句 | **4 层 5 通道引擎已实装**；v4.x 借助 Lyria 3.5 + Gemini 3.8 TTS 扩充至 `24+` BGM（点唱机歌单）+ `36+` ASMR/拟音 + `32+` 语音 | [`scripts/autoload/audio_manager.gd`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/scripts/autoload/audio_manager.gd)、[`tools/gemini_studio_pipeline.py`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/tools/gemini_studio_pipeline.py) |

---

## 第二部分：v4.0 数据扩充精确台账（Before → After）

| JSON 数据文件 | 核心数据项 | v3.0 改造前 | **v4.0 改造后** | 向后兼容保障 |
| :--- | :--- | ---: | ---: | :--- |
| `data/stations.json` | 主生产站 (`master_stations`) | 3 | **3** | 100% 字节级保留 |
| `data/stations.json` | 原料工坊站 (`ingredient_stations`) | 42 | **63** (+21) | 原 42 站 ID/成本/产出/129 糖果 ID 100% 未动 |
| `data/stations.json` | 竖版糖果塔楼层 (`floors`) | 12 | **18** (+6) | 原 1F–12F 100% 未动，新增 13F–18F（每层 4 槽） |
| `data/candies_mapping.json` | 独特糖果总数 (`all_candies_index`) | 129 | **192** (+63) | 原 129 糖果 ID（含 `candy_poppcola_*`）100% 未动 |
| `data/rest_stations.json` | 治愈休息设施 (`rest_stations`) | 12 | **59** (+47) | 原 12 座 ID 与 `art_path`（含 `rest_piano.png`）100% 未动 |
| `data/bunnies.json` | 可爱兔兔品种 (`breeds`) | 16 | **50** (+34) | 原 16 品种 100% 未动；分布 18 常见 / 15 稀有 / 11 史诗 / 6 传说 |
| `data/fish_aquarium.json` | 原创糖果鱼种 (`fish`) | 24 | **60** (+36) | 原 24 鱼 ID 与数值 100% 保留；补齐 10 剪影与 `art_path`，水族馆容量 80→100 |
| `data/pets_friends.json` | 迷你萌宠伙伴 (`pets`) | 16 | **32** (+16) | 原 16 萌宠 100% 未动；地面 + 飞行双形态全配 `art_path` |
| `data/costumes.json` | 换装单品 / 4 件套装 (`pieces` / `sets`) | 24 / 6 套 | **48 / 12 套** | 原 24 单品与 6 套装 100% 保留；全量绑定 `bunnies/<slot>s/<id>.png` |
| `tools/gemini_studio_pipeline.py` | 登记可自动生成美术资产数 | 121 | **587** (+466) | 新增 `rest/fish/pets/costumes` 品类，开放全 18 层 / 66 站 / 192 糖果 |

### 2.1 新增 21 座原料站（#43–#63，13F–18F）与 *Cats & Soup* 1:1 映射表

> 现有 1–42 号原料站（1F–12F）与 3 大主站（`master_hard_candy` / `master_gummy` / `master_chocolate`）全部原样保留，完整索引见 [`data/candies_mapping.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/candies_mapping.json)。

| 序 | 解锁序 | 楼层 | `station_id` | 本作中文站名 | *Cats & Soup* 原版对应 | 熬糖锅（硬糖） | 果冻模具（软糖） | 巧克力炉（生巧） |
| :-: | :-: | :-: | :--- | :--- | :--- | :--- | :--- | :--- |
| 43 | 46 | 13F | `ing_sweet_potato` | 烤蜜薯糖站 | Sweet Potato (红薯) | 焦糖烤蜜薯硬糖 | 蜜薯流心麻薯冻 | 焦香蜜薯松露巧 |
| 44 | 47 | 13F | `ing_gingerbread` | 姜饼蜂蜜站 | Ginseng (人参) | 暖冬姜饼蜂蜜糖 | 姜汁红糖QQ冻 | 肉桂姜饼脆心巧 |
| 45 | 48 | 13F | `ing_espresso_mocha` | 手冲摩卡站 | Coffee Beans (咖啡豆) | 丝滑摩卡咖啡糖 | 浓缩拿铁咖啡冻 | 特浓摩卡可可生巧 |
| 46 | 49 | 13F | `ing_buckwheat_tea` | 焦香荞麦茶站 | Buckwheat (荞麦) | 焙香荞麦麦芽糖 | 黄金荞麦茶奶冻 | 荞麦脆米牛奶巧 |
| 47 | 50 | 14F | `ing_fig` | 蜜酿无花果站 | Fig (无花果) | 蜜酿无花果水晶糖 | 红心无花果软冻 | 无花果红酒黑巧 |
| 48 | 51 | 14F | `ing_apricot` | 金杏果酱站 | Peach / Apricot (油桃/杏) | 阳光金杏酸甜糖 | 杏子果酱爆浆冻 | 蜜杏杏仁白巧块 |
| 49 | 52 | 14F | `ing_banana_split` | 焦糖香蕉站 | Banana (香蕉) | 香蕉牛奶太妃糖 | 香蕉布丁QQ软糖 | 焦糖香蕉脆皮巧 |
| 50 | 53 | 14F | `ing_dragonfruit` | 火龙果红心站 | Dragon Fruit (火龙果) | 红心火龙果冰晶糖 | 火龙果椰奶冻冻 | 玫红火龙果粉巧 |
| 51 | 54 | 15F | `ing_walnut_praline` | 核桃帕林糖站 | Walnut Crack (砸核桃) | 法式核桃帕林硬糖 | 琥珀核桃奶酪冻 | 焦糖核桃仁黑巧 |
| 52 | 55 | 15F | `ing_cucumber_lime` | 青瓜青柠站 | Cucumber Peeling (削黄瓜) | 青瓜青柠冰爽糖 | 青柠苏打水滴冻 | 青柠薄荷白巧片 |
| 53 | 56 | 15F | `ing_chestnut_montblanc` | 栗子蒙布朗站 | Chickpeas (鹰嘴豆) | 糖炒板栗酥心糖 | 蒙布朗栗蓉软冻 | 法式栗子奶油松露 |
| 54 | 57 | 15F | `ing_ruby_cocoa` | 红宝石可可站 | Cacao (可可豆) | 红宝石可可琉璃糖 | 莓果可可奶冻 | 厄瓜多尔红宝生巧 |
| 55 | 58 | 16F | `ing_snow_pear` | 秋月雪梨站 | Pear (梨子) | 冰糖秋月雪梨糖 | 川贝雪梨水晶冻 | 雪梨桂花白巧块 |
| 56 | 59 | 16F | `ing_madagascar_vanilla` | 马达加斯加香草站 | Vanilla Bean (香草荚) | 海盐香草荚硬糖 | 波本香草籽奶冻 | 香草荚白巧松露 |
| 57 | 60 | 16F | `ing_violet_sugar` | 星霜紫罗兰站 | Violet (紫罗兰) | 法式糖渍紫罗兰 | 紫罗兰露水晶冻 | 紫罗兰蓝莓白巧 |
| 58 | 61 | 17F | `ing_musk_melon` | 蜜汁哈密瓜站 | Melon (哈密瓜) | 静冈哈密瓜硬糖 | 蜜瓜爆汁果冻 | 哈密瓜奶霜白巧 |
| 59 | 62 | 17F | `ing_earl_grey` | 伯爵红茶站 | Leek (大葱) | 佛手柑伯爵茶糖 | 伯爵奶茶波波冻 | 伯爵红茶丝绒巧 |
| 60 | 63 | 17F | `ing_cloud_berry` | 云端极光莓站 | Sky Apple (天空苹果) | 极光云莓玻璃糖 | 天空果冻星云块 | 云端蓝莓银河巧 |
| 61 | 64 | 18F | `ing_golden_kiwi` | 黄金奇异果站 | Kiwi (猕猴桃) | 黄金奇异果维C糖 | 奇异果籽爆珠冻 | 奇异果青柠白巧 |
| 62 | 65 | 18F | `ing_macadamia` | 夏威夷果奶油站 | Classic Walnut (经典核桃) | 海盐夏威夷果牛轧 | 夏威夷果奶霜冻 | 整颗夏威夷果巧 |
| 63 | 66 | 18F | `ing_starlight_honeydew` | 星夜露水糖站 | Classic Cucumber (经典青瓜) | 星穹露水水晶糖 | 流星蜜露星辰冻 | 星夜金箔皇家巧 |

### 2.2 全量 59 座休息设施 1:1 对照分布总览（`data/rest_stations.json`）

| 楼层区间 | 数量 | 休息设施清单（含 *Cats & Soup* 原版对应） |
| :--- | :-: | :--- |
| **1F–6F（原有 12 座，100% 保留）** | 12 | 1F 棉花糖树荫(`Tree`)、棉花糖蹦床(`Trampolin`) · 2F 糖花小圃(`Flower`)、华夫吊床(`Hammock`) · 3F 焦糖温泉池(`Spring`)、马卡龙秋千(`Swing`) · 4F 布丁野餐垫(`Picnic`)、肉桂小钢琴(`Piano`, `rest_piano.png`) · 5F 棒棒糖木马(`MarryGoRound`)、星光烤糖营火(`CampFire`) · 6F 珍珠泡泡机(`Bubble`)、云朵观星毯(`Telescope`) |
| **7F–9F（新增 12 座）** | 12 | 7F 奶油软绒躺椅(`Chair`)、跳跳糖烟花台(`FireWork`)、蛋筒帐篷屋(`Tent`)、糖霜画架角(`Paint`) · 8F 焦糖吉他舞台(`Guitar`)、曲奇小马车(`Horse`)、芭菲甜品吧台(`Bar`)、甜甜圈跑轮(`CatWheel`) · 9F 马卡龙小推车(`ToyCar`)、棉花糖复古电视(`WatchTV`)、枫糖水车屋(`Watermill`)、麻薯元气健身角(`HomeGym`) |
| **10F–12F（新增 12 座）** | 12 | 10F 宇治下午茶亭(`TeaTime`)、草莓八音盒K歌台(`Karaoke`)、星糖皮纳塔架(`Pinata`)、威化摇摇木马(`RockingHorse`) · 11F 黑胶糖果DJ台(`DiscJockey`)、云棉编织暖角(`Knitting`)、布丁定音鼓台(`Timpani`)、薄荷玻璃花房(`Gardening`) · 12F 意式冰淇淋车(`IceCream`)、糖丝毛线球堆(`Catball`)、奶油双层兔爬架(`CatTower`)、方糖积木城堡(`Block`) |
| **13F–15F（新增 12 座）** | 12 | 13F 果冻气球飞镖摊(`BalloonDart`)、可颂暖暖窝(`Nest`)、薄荷糖果小球场(`Soccer`)、百奇饼干跷跷板(`Neolttwigi`) · 14F 波波蹦蹦球场(`JumpingBall`)、刨冰雪橇滑道(`IceSledding`)、浆果糖弹弓架(`Slingshot`)、可可打地鼠台(`WhackAMole`) · 15F 像素糖果街机亭(`Arcadegame`)、樱花糖艺插花台(`FlowerArrange`)、薄荷奶油迷你高尔夫(`Golf`)、苏打海浪冲浪池(`Surfing`) |
| **16F–18F（新增 11 座）** | 11 | 16F 戚风蛋糕自助席(`CakeEating`)、云朵伸展瑜伽垫(`Yoga`)、丝带十字绣花架(`CrossStitch`)、热可可棉花糖壁炉(`CocoaDrink`) · 17F 奶油手拉胚陶艺台(`Pottery`)、樱花信笺笔友桌(`Penpal`)、手冲拿铁咖啡角(`CoffeeTime`)、锦鲤糖风铃挂架(`FishMobile`) · 18F 星糖魔术礼帽台(`MagicShow`)、彩虹云端大秋千(`CloudSwing`)、蜜桃糖浆水上滑梯(`WaterSlide`) |

---

## 第三部分：Zone 0 – Zone 7 模块化工作室工业化生产指南

本工作室采用「**数据驱动 + 零代码热替换 + 自动化质检**」工业管线。任何策划、美术或音频同学均可按以下 **8 个独立生产分区（Zone 0 – Zone 7）** 在**不修改任何 `.gd` 业务脚本**的前提下，安全地新增或替换任意内容。

```mermaid
flowchart LR
    Z0["Zone 0<br/>单一真相源 JSON"] --> Z1["Zone 1<br/>经济数值仿真与校准"]
    Z0 --> Z2["Zone 2<br/>角色/时装/萌宠工坊"]
    Z0 --> Z3["Zone 3<br/>钓鱼/家具/收藏工坊"]
    Z1 & Z2 & Z3 --> Z4["Zone 4<br/>AI 美术与抠图工厂"]
    Z0 --> Z5["Zone 5<br/>治愈 BGM/ASMR/TTS 工厂"]
    Z4 & Z5 --> Z6["Zone 6<br/>Shader 与精灵表动效管线"]
    Z6 --> Z7["Zone 7<br/>Headless 质检与发版门禁"]
```

---

### Zone 0：单一真相源架构与命名铁律（必读基础）

1. **18 份核心配置清单（`res://data/*.json`）**：
   - 底层由 [`DataRegistry`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/scripts/autoload/data_registry.gd) 与 [`MetaSystemsManager`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/scripts/autoload/meta_systems_manager.gd) 启动自动加载并建索引。
   - **向后兼容红线**：任何既有 `id`（工坊站、糖果、楼层、休息站、兔兔品种、鱼类、萌宠、时装、家具）一旦发布**禁止改名或删除**，否则会导致老存档映射丢失。新增内容一律追加在数组末尾或按单调序号扩展。
2. **零代码热替换约定（Drop-in Override）**：
   - 美术放进 `assets/art/<category>/<id>.png`（或 JSON 内显式声明的 `art_path`），Godot 4.7 导入后即自动覆盖程序化矢量绘本兜底图。
   - 音频放进 `assets/audio/{bgm,ambient,sfx,voice}/<id>.wav`（或 `.ogg`/`.mp3`），`AudioManager` 启动自动热切换。
3. **官方色板锁死（Style Bible 8 色）**：
   - 描边 `#6D4C3D`（严禁纯黑 `#000000`）、奶油 `#FFF5E4`、薄荷 `#DCECE5`、草莓粉 `#F9B8CE`、焦糖木 `#D6A577`、星黄 `#FFE28A`、薰衣草 `#D8C8F2`、贴纸白边 `#FFFFFF`。

---

### Zone 1：核心经营与数值平衡工厂（楼层 / 生产站 / 休息站）

**如何新增 1 个新楼层或 1 批新工坊站：**
1. 打开 [`tools/economy_simulator.py`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/tools/economy_simulator.py)：
   - 在 `FLOORS_SPEC` 末尾追加新楼层元组 `(floor_index, 中文名, theme_id, wall_hex, stripe_hex, wood_hex, slots_count)`；
   - 在 `INGREDIENT_STATIONS_SPEC` 末尾追加新原料站及其 3 条主线糖果定义；
   - 在 `UNLOCK_LOG10_BY_ORDER` 中补充平滑递增的 `log10(unlock_cost)`（确保低于后缀表上限 `gz = 10^624`）。
2. 一键重新生成 `data/stations.json` 与 `data/candies_mapping.json` 并运行 **30 日全自动玩家仿真**（不破坏 `economy.json`）：
   ```powershell
   & "C:\Users\mine\AppData\Roaming\uv\python\cpython-3.12-windows-x86_64-none\python.exe" -B tools/economy_simulator.py --write-stations
   ```
3. **强制验收红线**：5 项节奏指标必须全部通过（ExitCode `0`）——第 2 站 `≤ 10 min`、Day 1 `3–5 站`、Day 3 `6–10 站 / ≥2F`、Day 7 `10–14 站 / ≥2F`、Day 30 `5–7F / CPS 指数 60–120`。
4. **如何新增休息设施**：在 [`data/rest_stations.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/rest_stations.json) 的 `rest_stations` 末尾追加条目，保持 `floor_index` 与 `unlock_order` 同步单调递增，`base_sweetness` 控制在 `1e300` 以内，并将 `anim_style` 选定为引擎支持的 10 种风格之一（`nap/bounce/smell/sway/soak/swing/picnic/music/warm/play`）。

---

### Zone 2：角色、纸娃娃装扮与迷你萌宠工坊

1. **新增兔兔品种（[`data/bunnies.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/bunnies.json)）**：
   - 在 `breeds` 数组追加新条目：指定 `id`、`name`、`rarity`（`common/rare/epic/legendary`）、4 组粉彩 Hex（`fur_color_hex/ear_inner_hex/blush_hex/accent_hex`）、`ear_style`（`fluffy_lop/lop/upright/mini_upright`）、`icon_key` 与中文人设描述。
   - **立绘热替换路径**：`assets/art/bunnies/<id>.png`（`384×384` 或 `512×512` 透明 PNG，脚底居中对齐）。
2. **新增 4 件套纸娃娃时装（[`data/costumes.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/costumes.json)）**：
   - 先在 `sets` 添加套装定义（含 `piece_ids` 4 个单品 ID 与 `set_bonus_mult`），再在 `pieces` 添加对应 `hat/outfit/hand/face` 4 件单品，务必填写 `art_path: "bunnies/<slot>s/<piece_id>.png"`。
3. **新增迷你萌宠（[`data/pets_friends.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/pets_friends.json)）**：
   - 在 `pets` 追加条目，设定 `motion`（`"ground"` 地面蹦跳跟随 或 `"air"` 空中漂浮环绕）、`passive_bonus_type`（`"candy_price"` 或 `"sweetness_output"`）、`unlock_cost_stars` 及 `art_path: "pets/<id>.png"`。

---

### Zone 3：钓鱼、水族馆、家具、塔罗与 LiveOps 工坊

1. **新增原创糖果鱼（[`data/fish_aquarium.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/fish_aquarium.json)）**：
   - 在 `fish` 数组追加条目，指定 `rarity`、`heart_exp`、双水族馆加成（`aquarium_food_bonus` / `aquarium_sweet_bonus`）、抽中权重 `weight`、`silhouette`（10 种标准剪影：`koi/minnow/angel/jelly/whale/stingray/ribbon/puffer/seahorse/dolphin`）及 `art_path: "fish/<id>.png"`。
   - 技巧：将剪影关键词写入鱼 ID（如 `*_jelly`、`*_whale`、`*_puffer`、`*_stingray`、`*_angel`、`*_ribbon`）可同时触发 `pond_aquarium_panel.gd` 的精准矢量兜底绘制！
2. **新增迷你屋家具与主题（[`data/furniture.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/furniture.json)）**：
   - 按 5 槽位（`wp` 壁纸、`fl` 地板、`fo` 地面家具、`wo` 墙饰、`de` 桌面小摆件）成套录入，自动接入 6 小时刷新家具店与展厅试装购物车。
3. **扩展赛季通行证、商队与限时彩蛋**：
   - 赛季与 7 日签到见 [`data/seasons_events.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/seasons_events.json)；
   - 商队轮换、丰饶之罐与连环礼包见 [`data/shop_offers.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/shop_offers.json)；
   - 定时世界彩蛋见 [`data/events.json`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/data/events.json)（支持 `weather_preferred` 绑定雨雪天气触发）。

---

### Zone 4：2D 绘本美术全自动生产工厂（Nano Banana 2.1 + Google Flow）

所有在 Zone 1–3 录入的新 JSON 条目，都会被 [`tools/gemini_studio_pipeline.py`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/tools/gemini_studio_pipeline.py) **自动扫描并编入生产清单**，无需手写任何 Prompt 列表！

1. **官方 Gemini API 一键批量生产（断点续传 + 自动洪泛绿幕抠图）**：
   ```powershell
   # 1) 零计费盘点全量 587 项视觉资产（已存在的自动 [SKIP]）
   $env:HTTP_PROXY = "http://127.0.0.1:7890"
   uv run tools/gemini_studio_pipeline.py --dry-run

   # 2) 按品类精准分批生产（支持全部 11 大品类，用 --limit 控费试跑）
   uv run tools/gemini_studio_pipeline.py --only images --category bunnies --limit 5
   uv run tools/gemini_studio_pipeline.py --only images --category stations --limit 5
   uv run tools/gemini_studio_pipeline.py --only images --category rest --limit 5
   uv run tools/gemini_studio_pipeline.py --only images --category floors --limit 3
   uv run tools/gemini_studio_pipeline.py --only images --category fish --limit 6
   uv run tools/gemini_studio_pipeline.py --only images --category pets --limit 4
   uv run tools/gemini_studio_pipeline.py --only images --category costumes --limit 4
   uv run tools/gemini_studio_pipeline.py --only images --category candies --limit 10
   ```
2. **绿幕保护原理**：[`tools/process_sprites.py`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/tools/process_sprites.py) 使用画布四边起点的 4 邻域 BFS 洪泛去底，精准剔除外部 `#00FF00` 绿幕而 **100% 保护薄荷兔/抹茶站内部的绿色细节**。
3. **Google Flow + GravityPort 手选精修工作流**：对需要人工多抽优选的招牌立绘，配合 [`docs/GOOGLE_FLOW_ART_AUDIO_GUIDE.md`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/docs/GOOGLE_FLOW_ART_AUDIO_GUIDE.md) 挂载 `docs/style_references/ref_01.jpg` & `ref_05.jpg` 双锚点图生成，通过 GravityPort 归档入库后直接落盘到约定路径即可热生效。

---

### Zone 5：治愈系音乐、ASMR 与中文配音工厂（Lyria 3.5 + Gemini 3.8 Flash TTS）

1. **5 通道独立治愈音频总线（[`AudioManager`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/scripts/autoload/audio_manager.gd)）**：
   - 通道：`bgm`（昼夜四季 BGM + 点唱机歌单）、`cook_asmr`（熬糖咕嘟/切果/烘焙拟音）、`rest_foley`（温泉水声/钢琴/泡泡/营火）、`voice`（兔兔软萌语音，自动触发 BGM `-4 dB` 闪避）、`weather`（木窗细雨/壁炉暖火）。
2. **一键生成音乐与配音**：
   ```powershell
   # 生成 6 首 Lyria 3.5 纯器乐治愈 BGM & 厨房 ASMR（72-86 BPM，零刺耳鼓点）
   uv run tools/gemini_studio_pipeline.py --only music

   # 生成 16 条 Gemini 3.8 Flash TTS 带情绪标签中文兔兔语音
   uv run tools/gemini_studio_pipeline.py --only tts
   ```
3. **扩充点唱机歌单与 3 连防疲劳 SFX**：
   - 本地零 API 离线 ASMR/BGM 合成工坊：[`tools/asmr_audio_studio.py`](file:///C:/Users/mine/.gemini/antigravity/scratch/candy-bunny-tower/tools/asmr_audio_studio.py)（批量产出 `assets/audio/{bgm,ambient,sfx,voice}/*.wav`）；
   - 云端 AI 音乐扩展：在 `tools/gemini_studio_pipeline.py` 的 `MUSIC_JOBS` 追加新曲目并放入 `assets/audio/bgm/`；
   - 扩展 3 连拟音变体：按 `assets/audio/sfx/<event>_01.wav` .. `_03.wav` 命名放入，`AudioManager` 自动轮播防听觉疲劳。

---

### Zone 6：着色器、氛围光影与精灵表动画升级管线

对标 *Cats & Soup* 的 **32 组自定义 Shader** 与 **26 组动画包**，本项目在 Godot 4.7 中的低开销 2D 着色器与骨骼/精灵表资产规范如下：

| 升级维度 | 目标资产路径 | 核心表现与性能预算 |
| :--- | :--- | :--- |
| **暖棕描边 + 传说边缘光** | `assets/shaders/kawaii_sprite_outline_glow.gdshader` | `#6D4C3D` 暖棕墨线描边 + 暴击金糖/传说兔柔和 Rim Light |
| **绘本水彩纸纹与色彩分级** | `assets/shaders/storybook_paper_overlay.gdshader` | 全屏低开销手绘纸张颗粒 + 同步 `TimeWeatherManager` 昼夜四季氛围调色 |
| **夜间暖灯叠加泛光** | `assets/shaders/warm_lantern_bloom.gdshader` | 夜间自动点亮挂灯 Additive 柔暖光晕与萤火虫微光 |
| **水族馆与糖水池焦散** | `assets/shaders/water_caustics.gdshader` | 水波折射光带 + 柔和气泡光泽，60fps 移动端 < 0.3ms GPU 开销 |
| **植物与挂饰微风摇曳** | `assets/shaders/breeze_sway.gdshader` | 顶点正弦柔风摆动，适配棉花糖树、风铃与窗帘挂饰 |
| **水彩卡片 UI 材质** | `assets/shaders/ui_watercolor_card.gdshader` | 柔和水粉笔触卡片边缘与珠光微闪 |
| **2D 兔兔活态骨骼 / 精灵表** | `scenes/bunnies/bunny_rig.tscn` & `assets/art/bunnies/spritesheets/<id>_{idle,work,walk}.png` | 独立兔兔骨骼绑定 + 预留 `3072×512` 6 帧横向精灵表与 4 状态活态 AI 无缝切换 |

---

### Zone 7：质量门禁与自动化验收清单（每次改数据必跑！）

每次修改任何 `data/*.json` 或生产管线脚本后，必须依次通过以下 **4 道自动化门禁**（全部 ExitCode `0` 方可合入/发版）：

1. **门禁 1 · 全量 18 份 JSON 语法、UTF-8 编码与核心数量断言**：
   - 验证 `66` 生产站（3 主 + 63 原料）、`192` 唯一糖果、`18` 楼层、`59` 休息站、`50` 兔兔品种（18/15/11/6）、`60` 糖果鱼（24/18/12/6，10 剪影）、`32` 萌宠、`48` 时装单品 / `12` 套装、零重复 ID。
2. **门禁 2 · 30 日经济仿真校准验收**：
   ```powershell
   & "C:\Users\mine\AppData\Roaming\uv\python\cpython-3.12-windows-x86_64-none\python.exe" -B tools/economy_simulator.py
   ```
   - 确认 ExitCode `0` 且 `ALL PACING TARGETS PASSED! (10 min, Day 1, Day 3, Day 7, Day 30)`。
3. **门禁 3 · Godot 4.7 Headless 启动与四大核心单例零报错冒烟验收**：
   ```powershell
   & "C:\Users\mine\AppData\Local\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe" --headless --path "C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower" --script res://_verify_tmp.gd
   ```
   - 验证 `DataRegistry`、`EconomyManager`、`GameManager`、`MetaSystemsManager` 完整加载全部扩展数据，且控制台 **0 Errors / 0 Warnings**（运行后删除临时验证脚本）。
4. **门禁 4 · Gemini 三模型生产管线零计费齐套演练**：
   ```powershell
   $env:HTTP_PROXY = "http://127.0.0.1:7890"
   uv run tools/gemini_studio_pipeline.py --dry-run
   ```
   - 确认 ExitCode `0`，且摘要行完整覆盖 `50` 兔兔、`66` 工坊、`59` 休息站、`18` 楼层、`32` 萌宠、`60` 糖果鱼、`48` 时装、`192` 糖果、`38` 家具、`16` 收藏、`8` 彩蛋、`6` 首音乐与 `16` 句配音！
