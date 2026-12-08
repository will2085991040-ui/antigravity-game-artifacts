# 兔兔们的糖果屋 (Candy Bunny Tower) — 多智能体协同开发接口契约

所有模块均在 Godot 4.7（9:16 竖屏 `720x1280`）下运行，遵循严格契约以避免跨模块冲突。

## 1. 视觉规范（基于 9 张参考图提炼）
- **主色板（软萌手绘绘本风：玉桂狗×星巴克 + 兔兔岛 + 温馨树屋）**：
  - 温暖可可描边线：`#6D4C3D` / `#5C3D2E`（粗手绘感圆润描边）
  - 奶油底色：`#FFF5E4` / `#FBF3E0`
  - 粉彩薄荷条纹：`#DCECE5` / `#CFE3DA`
  - 草莓马卡龙粉：`#F9B8CE` / `#F28FB0`
  - 焦糖布丁木色：`#D6A577` / `#B88456`
  - 星星鹅黄：`#FFE28A` / `#F8C95A`
  - 梦幻薰衣草紫：`#D8C8F2` / `#A78BD9`
  - 贴纸白边：`#FFFFFF`（UI 图标和立牌外围带 3–4px 白色模切贴纸边 + 柔和暖棕阴影）
- **贴图热替换机制**：每个视觉节点（兔兔、生产站、家具、糖果、立牌、吧唧、楼层背景）均优先检查 `res://assets/art/...` 对应 PNG 是否存在；存在时直接显示真实 Google Flow 美术资源，不存在时使用精致的**手绘绘本风格程序化 Vector/Canvas 绘制**，确保游戏开箱即高颜值可玩，且无缝支持后续替换美术！

## 2. Autoload 单例与核心接口

### `BigNumber` (`res://scripts/systems/big_number.gd`, `class_name BigNumber extends RefCounted`)
- 属性：`mantissa: float`, `exponent: int`（以 10 为底，规范化为 `1.0 <= mantissa < 10.0` 或 `0.0`）
- 静态构造：`BigNumber.from_float(v: float)`, `BigNumber.from_dict(d: Dictionary)`, `BigNumber.from_parts(m: float, e: int)`, `BigNumber.zero()`
- 实例方法：`add(o: BigNumber) -> BigNumber`, `sub(o: BigNumber) -> BigNumber`, `mul(o: BigNumber) -> BigNumber`, `mul_float(k: float) -> BigNumber`, `div_float(k: float) -> BigNumber`, `gte(o: BigNumber) -> bool`, `gt(o: BigNumber) -> bool`, `to_dict() -> Dictionary`, `to_short_string() -> String`（4位有效数字字母进位：`12.3a`, `456b`, `1.23aa`...）

### `SignalBus` (`res://scripts/autoload/signal_bus.gd`)
- `currency_changed(currency_id: String)`
- `station_built(station_uid: String, station_id: String, floor_index: int)`
- `station_upgraded(station_uid: String, new_level: int)`
- `candy_produced(station_uid: String, candy_id: String, amount: BigNumber, world_pos: Vector2)`
- `recipe_upgraded(candy_id: String, new_level: int)`
- `bunny_spawned(bunny_uid: String)`
- `bunny_updated(bunny_uid: String)`
- `floor_unlocked(floor_index: int)`
- `event_spawned(event_instance: Dictionary)`
- `event_claimed(event_id: String, rewards: Array)`
- `event_expired(event_uid: String)`
- `room_furniture_changed(bunny_uid: String)`
- `furniture_shop_refreshed()`
- `photo_taken(photo_meta: Dictionary)`
- `collectible_unlocked(collectible_id: String, is_duplicate: bool)`
- `time_weather_changed(hour: float, is_night: bool, season: String, weather: String)`
- `reward_granted(rewards: Array, source: String)`
- `focus_floor_requested(floor_index: int)`
- `open_room_requested(bunny_uid: String)`
- `open_photo_studio_requested(bunny_uid: String)`
- `toast_message(text: String)`

### `StatTracker` (`res://scripts/autoload/stat_tracker.gd`)
- `increment(stat_key: String, delta: float = 1.0)`
- `set_max(stat_key: String, value: float)`
- `get_stat(stat_key: String) -> float`
- `serialize() -> Dictionary` / `deserialize(d: Dictionary)`

### `DataRegistry` (`res://scripts/autoload/data_registry.gd`)
- 启动时加载全部 JSON：`economy: Dictionary`, `stations_data: Dictionary`, `bunnies_data: Dictionary`, `events_data: Dictionary`, `furniture_data: Dictionary`, `gacha_data: Dictionary`, `collectibles_data: Dictionary`, `candies_mapping: Dictionary`
- 查询辅助：`get_station_def(id: String) -> Dictionary`, `get_floor_def(idx: int) -> Dictionary`, `get_candy_def(id: String) -> Dictionary`, `get_breed_def(id: String) -> Dictionary`, `get_furniture_def(id: String) -> Dictionary`, `get_collectible_def(id: String) -> Dictionary`, `get_all_station_defs() -> Array`

### `TimeWeatherManager` (`res://scripts/autoload/time_weather_manager.gd`)
- 属性：`game_hour: float` (0.0–24.0), `day_count: int`, `season_index: int` (0=spring, 1=summer, 2=autumn, 3=winter), `weather: String` (`sunny`/`windy`/`rainy`/`snowy`), `time_speed_multiplier: float`
- 方法：`is_night() -> bool`, `get_season_id() -> String`, `get_season_cn() -> String`, `get_weather_cn() -> String`, `get_time_period_cn() -> String`, `get_ambient_tint() -> Color`, `get_window_light_intensity() -> float`, `get_sunbeam_intensity() -> float`, `cycle_demo_time()` / `cycle_demo_season()` / `cycle_demo_weather()`（方便玩家拍照与测试昼夜四季！）

### `EconomyManager` (`res://scripts/autoload/economy_manager.gd`)
- `gold: BigNumber`
- `currencies: Dictionary` (`star_candy`, `sweetness`, `decor_points`, `sugar_crystal`, `gacha_ticket`, `divination_ticket`, `arcade_ticket`)
- `ingredients: Dictionary` (`sugar`, `cocoa`, `fruit`, `mint_petal`)
- `buy_multiplier: int` (`1`, `10`, `100`, or `-1` for Max)
- `active_buffs: Dictionary` (e.g., `sweetness_event_mult`, `sweetness_event_timer`)
- 核心公式：
  - `get_station_output(station_inst: Dictionary) -> BigNumber`
  - `get_total_cps() -> BigNumber`
  - `get_station_upgrade_cost(station_inst: Dictionary, count: int = 1) -> BigNumber`
  - `get_max_affordable_upgrades(station_inst: Dictionary) -> int`
  - `get_recipe_upgrade_cost(candy_id: String) -> BigNumber`
  - `can_afford_gold(cost: BigNumber) -> bool` / `spend_gold(cost: BigNumber) -> bool`
  - `add_gold(amount: BigNumber)` / `add_currency(id: String, amount: int)` / `spend_currency(id: String, amount: int) -> bool`
  - `calculate_offline_earnings(offline_seconds: float) -> Dictionary`（含防系统时间回拨检测）

### `GameManager` (`res://scripts/autoload/game_manager.gd`)
- 状态：
  - `unlocked_floors: int` (从 1 开始)
  - `stations: Dictionary` (`uid -> {uid, station_id, floor_index, slot_index, level, bunny_uid, progress}`)
  - `bunnies: Dictionary` (`uid -> {uid, breed_id, name, rarity, primary_skill_station_id, primary_stars, secondary_skills, heart_level, heart_xp, assigned_station_uid, outfit_id, hat_id, hand_id, room_furniture}`)
  - `unlocked_candies: Dictionary` (`candy_id -> {level}`)
  - `owned_furniture: Dictionary` (`furniture_id -> count`)
  - `furniture_shop_items: Array`, `furniture_shop_refresh_at: int`, `furniture_shop_ad_refreshes_today: int`
  - `owned_collectibles: Dictionary` (`collectible_id -> {count, level, shards}`)
  - `gacha_pity_counter: int`
  - `active_events: Dictionary` (`event_uid -> Dictionary`)
  - `photo_album: Array` (`[{id, path, bunny_name, season, weather, time_str, frame_id, timestamp}]`)
  - `daily_first_photo_claimed: bool`, `photo_cooldown_left: float`
- 核心操作：
  - `build_station(station_id: String, floor_index: int = -1, slot_index: int = -1) -> Dictionary`（自动一建三筑 + 同类继承等级 + 自带新兔兔！）
  - `upgrade_station(station_uid: String) -> bool`
  - `upgrade_recipe(candy_id: String) -> bool`
  - `unlock_next_floor() -> bool` / `get_next_floor_cost() -> BigNumber`
  - `feed_bunny_candy(bunny_uid: String) -> bool` / `feed_bunny_macaron(bunny_uid: String) -> bool`
  - `rename_bunny(bunny_uid: String, new_name: String)`
  - `reroll_bunny_talent(bunny_uid: String, use_ticket: bool = true) -> Dictionary`
  - `reroll_bunny_breed(bunny_uid: String, use_ticket: bool = true) -> Dictionary`
  - `claim_timed_event(event_uid: String, ad_double: bool = false) -> Array`
  - `buy_furniture(furniture_id: String) -> bool` / `refresh_furniture_shop(via_ad: bool = false) -> bool`
  - `place_room_furniture(bunny_uid: String, slot: String, furniture_id: String)`
  - `pull_gacha(count: int = 1) -> Array`
  - `record_photo(photo_path: String, bunny_uid: String, frame_id: String) -> Dictionary`

### `RewardPipeline` (`res://scripts/autoload/reward_pipeline.gd`)
- `grant(rewards: Array, source: String = "") -> Array`
- 支持 reward 项：`{"type": "gold"|"gold_hours"|"star_candy"|"sweetness"|"decor_points"|"sugar_crystal"|"gacha_ticket"|"divination_ticket"|"arcade_ticket"|"collectible"|"furniture"|"sweetness_buff", "id": "...", "amount": ...}`

## 3. JSON 数据文件 Schema 契约

- **`data/economy.json`**: `{big_number_suffixes, base_upgrade_growth_rate, recipe_upgrade_growth_rate, offline_cap_seconds, offline_rate_factor, sweetness_mult_per_point, ad_double_multiplier, reroll_star_candy_cost, gacha_star_candy_cost, furniture_shop_refresh_seconds, furniture_shop_daily_ad_limit, photo_cooldown_seconds, photo_base_reward_decor, daily_first_photo_multiplier}`
- **`data/stations.json`**: `{master_stations: [...], ingredient_stations: [...], floors: [...]}`
  - 站点项字段：`{id, name, category ("master"|"ingredient"), master_line ("hard_candy"|"gummy"|"chocolate"|""), unlock_order, floor_index, unlock_cost_mantissa, unlock_cost_exp, base_output_mantissa, base_output_exp, cycle_seconds, price_bonus_per_level, candies: [{id, name, master_line, color_hex}], cats_and_soup_origin, color_hex, icon_key}`
  - 楼层项字段：`{floor_index, name, theme_id, unlock_cost_mantissa, unlock_cost_exp, wall_color_hex, stripe_color_hex, wood_color_hex, slots_count}`
- **`data/bunnies.json`**: `{breeds: [...], rarities: {...}, secondary_skill_pool: [...], heart_points_array: [...], heart_star_matrix: [[...]], default_names: [...]}`
- **`data/events.json`**: `{events: [{id, name, icon_key, spawn_interval_sec, stay_duration_sec, reward_type, reward_value, allow_ad_double, description}]}`
- **`data/furniture.json`**: `{themes: [...], items: [{id, name, theme, slot ("wp"|"fl"|"fo"|"wo"|"de"), cost_decor, is_arcade_console, color_hex, accent_hex}]}`
- **`data/gacha.json`**: `{pity_threshold, pools: [{rarity, weight, items: [...]}]}`
- **`data/collectibles.json`**: `{items: [{id, name, kind ("standee"|"badge"), rarity, series, bonus_mult, color_hex, accent_hex, desc}]}`
- **`data/candies_mapping.json`**: 完整 1:1《猫咪和汤》→《兔兔们的糖果屋》映射字典（3 主站 + 全部原料站 + 全部对应糖果 + 建筑/角色/彩蛋/货币对照）

## 4. 模块与文件所有权（严格不重叠）
- **Agent 1 (Data & Economy)**: `tools/economy_simulator.py`, `data/*.json`
- **Agent 2 (Core Systems)**: `scripts/systems/big_number.gd`, `scripts/autoload/*.gd`
- **Agent 3 (Tower World & Actors)**: `scripts/tower/*.gd`, `scripts/stations/*.gd`, `scripts/bunnies/*.gd`, `scripts/events/*.gd`, `scenes/tower/*.tscn`, `scenes/stations/*.tscn`, `scenes/bunnies/*.tscn`, `scenes/events/*.tscn`
- **Agent 4 (UI, Room, Photo, Minigames & Main)**: `scripts/ui/*.gd`, `scripts/room/*.gd`, `scripts/photo/*.gd`, `scripts/minigames/*.gd`, `scenes/ui/*.tscn`, `scenes/room/*.tscn`, `scenes/photo/*.tscn`, `scenes/minigames/*.tscn`, `scenes/main/main.tscn`
- **Agent 5 (Google Flow & Godot AI Playbook)**: `docs/GOOGLE_FLOW_ART_AUDIO_GUIDE.md`, `docs/GODOT_AI_NEON4_WORKFLOW.md`
