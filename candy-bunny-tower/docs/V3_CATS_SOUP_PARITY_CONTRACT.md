# Candy Bunny Tower v3.0 — Cats & Soup 90% Parity Contract

> Shared API, Data Schema, Signal & Save Contract across Specialist A (Core), Specialist B (Living World & AI), Specialist C (HUD Heartbeat & Popups), and Specialist D (Daily Rituals & ASMR Audio).
> **Strict Rule:** Preserve 100% of existing v1/v2 APIs, signals, and scenes; extend cleanly with backward-compatible defaults (`SCHEMA_VERSION = 3`).

---

## 1. New Data Files (`res://data/`)

### 1.1 `data/rest_stations.json` (12 Candy-Bunny Rest Facilities)
```json
{
  "rest_stations": [
    {
      "id": "rest_cotton_tree",
      "name": "棉花糖树荫",
      "desc": "兔兔们最爱在蓬松棉花糖树下打盹，醒来就能收获满满甜蜜值！",
      "floor_index": 1,
      "unlock_cost_mantissa": 1.2,
      "unlock_cost_exp": 2,
      "base_sweetness": 12.0,
      "cycle_seconds": 8.0,
      "anim_style": "nap",
      "accent_hex": "#FAD4E2",
      "art_path": "rest/rest_cotton_tree.png"
    }
  ]
}
```
Required 12 IDs (distributed across Floors 1–6, 2 per floor; Floor 1 gets `rest_cotton_tree` & `rest_trampoline`):
1. `rest_cotton_tree` (1F, 棉花糖树荫, `nap`, `rest/rest_cotton_tree.png`)
2. `rest_trampoline` (1F, 棉花糖蹦床, `bounce`, `rest/rest_trampoline.png`)
3. `rest_sugar_garden` (2F, 糖花小圃, `smell`)
4. `rest_waffle_hammock` (2F, 华夫吊床, `sway`)
5. `rest_hot_spring` (3F, 焦糖温泉池, `soak`, `rest/rest_hot_spring.png`)
6. `rest_macaron_swing` (3F, 马卡龙秋千, `swing`)
7. `rest_pudding_picnic` (4F, 布丁野餐垫, `picnic`)
8. `rest_cinnamon_piano` (4F, 肉桂小钢琴, `music`, `rest/rest_piano.png`)
9. `rest_lollipop_carousel` (5F, 棒棒糖木马, `bounce`)
10. `rest_star_campfire` (5F, 星光烤糖营火, `warm`)
11. `rest_bubble_fountain` (6F, 珍珠泡泡机, `play`)
12. `rest_cloud_observatory` (6F, 云朵观星毯, `nap`)

### 1.2 `data/fish_aquarium.json` (24 Original Candy Fish)
```json
{
  "daily_free_baits": 5,
  "max_baits": 10,
  "bait_recharge_seconds": 1800,
  "aquarium_max_fish": 80,
  "aquarium_max_bunnies": 3,
  "fish": [
    {
      "id": "fish_sugar_minnow",
      "name": "砂糖小银鱼",
      "rarity": "common",
      "heart_exp": 5,
      "aquarium_food_bonus": 0.02,
      "aquarium_sweet_bonus": 0.02,
      "color_hex": "#BFE8F5",
      "accent_hex": "#FFF9F0",
      "weight": 30
    }
  ]
}
```
Rarities: `common` (10 fish, `heart_exp` 5–8), `rare` (7 fish, `heart_exp` 12–18), `epic` (5 fish, `heart_exp` 25–35), `legendary` (2 fish: `fish_starlight_jelly`, `fish_caramel_whale`, `heart_exp` 50–80).

### 1.3 `data/pets_friends.json` (16 Collectible Mini-Pet Companions)
```json
{
  "heart_unlock_pet_slot_2": 5,
  "heart_unlock_acc_slot_2": 7,
  "pets": [
    {
      "id": "pet_sugar_hedgehog",
      "name": "糖果小刺猬",
      "rarity": "rare",
      "motion": "ground",
      "passive_bonus_type": "candy_price",
      "passive_bonus_value": 0.06,
      "unlock_cost_stars": 80,
      "color_hex": "#F8C8D8",
      "art_path": "pets/pet_sugar_hedgehog.png"
    }
  ]
}
```
Includes `pet_sugar_hedgehog` (`pets/pet_sugar_hedgehog.png`, starter-friendly / gift drop) & `pet_mochi_duckling` (`pets/pet_mochi_duckling.png`, starter unlocked!) + 14 more ground/air cozy companions (`motion`: `"ground"` or `"air"`).

### 1.4 `data/economy.json` Additions
- `max_station_level`: `24000`, `max_recipe_level`: `1100`
- `sale_tray_slots`: `8`
- `overflow_sale_factor`: `0.5`
- `critical_candy_rate`: `0.05`
- `critical_candy_mult`: `5.0`
- `night_sweetness_mult`: `1.5`
- `fever_speed_mult`: `2.0`, `fever_duration_sec`: `300.0`
- `choco_mole_unlock_stars`: `150`
- `penguin_angler_unlock_stars`: `120`
- `redpanda_claw_unlock_stars`: `120`

### 1.5 `data/bunnies.json` & `data/events.json` Additions
- `secondary_skill_pool` adds `balloon_bonus` (热气球金币 +%) and `rain_sprite_bonus` (雨天糖露精灵甜蜜值 +%) for all **6 authentic sub-skills**.
- `events.json` adds `bunny_gift_box` (三选一神秘礼盒), `rain_dew_frog` (雨天糖露青蛙精灵 -> 甜蜜值爆发), `season_snail` (节气蜗牛 -> 节日代币), `sugar_butterfly` (糖云蝴蝶 -> 旅行体力/甜蜜值).

---

## 2. New Signals (`scripts/autoload/signal_bus.gd`)
Preserve ALL existing signals and add:
- `signal rest_station_built(rest_uid: String, rest_id: String, floor_index: int)`
- `signal rest_station_upgraded(rest_uid: String, new_level: int)`
- `signal sweetness_produced(rest_uid: String, amount: BigNumber, world_pos: Vector2)`
- `signal sale_tray_updated()`
- `signal candy_sold_from_tray(candy_id: String, gold_earned: BigNumber, is_critical: bool, manual: bool, slot_index: int)`
- `signal quick_upgrade_performed(kind: String, uid: String, new_level: int)`
- `signal fever_buff_changed(active: bool, remaining_sec: float, mult: float)`
- `signal fish_caught(fish_id: String, is_new: bool)`
- `signal aquarium_updated()`
- `signal pet_updated(bunny_uid: String)`
- `signal bunny_gift_ready(bunny_uid: String)`
- `signal bunny_play_ready(bunny_uid: String)`
- `signal claw_machine_updated()`
- `signal layout_mode_changed(active: bool)`
- `signal zen_mode_changed(active: bool)`

---

## 3. Shared Autoload APIs

### 3.1 `DataRegistry`
- `rest_stations_by_id: Dictionary`, `all_rest_station_defs: Array` -> `get_rest_station_def(id)`, `get_all_rest_station_defs()`
- `fish_by_id: Dictionary`, `all_fish_defs: Array`, `fish_config: Dictionary` -> `get_fish_def(id)`, `get_all_fish_defs()`
- `pets_by_id: Dictionary`, `all_pet_defs: Array` -> `get_pet_def(id)`, `get_all_pet_defs()`

### 3.2 `EconomyManager`
- `sweetness_bn: BigNumber` (synced with `currencies["sweetness"]` clamped int for legacy UI; supports arbitrarily large Recipe Points!)
- `add_sweetness(amount: BigNumber)` / `can_afford_sweetness(cost: BigNumber) -> bool` / `spend_sweetness(cost: BigNumber) -> bool`
- `get_rest_sweetness_output(rest_inst: Dictionary) -> BigNumber` (includes `NightEnergyFactor = 1.5x` when `TimeWeatherManager.is_night()` + Aquarium Sweetness bonus!)
- `get_rest_upgrade_cost(rest_inst: Dictionary) -> BigNumber` (Gold)
- `get_recipe_upgrade_cost(candy_id: String) -> BigNumber` (returns Sweetness cost; keep `get_recipe_upgrade_cost_sweetness` alias too!)
- `get_aquarium_food_mult() -> float`, `get_aquarium_sweetness_mult() -> float`, `get_friends_passive_mult() -> float`
- `get_cooking_speed_mult() -> float` (`2.0` while Cooking Fever active!)
- `activate_cooking_fever(duration_sec: float = 300.0)` / `get_fever_remaining() -> float`
- `calculate_offline_earnings(...) -> Dictionary` adds `"sweetness": BigNumber` alongside `"gold": BigNumber`!

### 3.3 `GameManager`
- **Rest Facilities**: `rest_stations: Dictionary` (`uid -> {uid, rest_id, floor_index, slot_index, level, progress}`), `build_rest_station(rest_id, floor_index=-1) -> Dictionary`, `upgrade_rest_station(rest_uid, steps=1) -> bool`, `get_rest_stations_on_floor(floor_idx: int) -> Array`. Starter game unlocks 1 free `rest_cotton_tree` on Floor 1 OR affordable at `120` Gold so players experience Rest Facilities within 2 minutes! (Let's start with `rest_cotton_tree` built on Floor 1 Lv 1 OR buildable right away — even better: start with `rest_cotton_tree` already built at Lv 1 on Floor 1 right beside the starter Hard Candy Pot so Day 1 screenshots & first-minute gameplay IMMEDIATELY showcase living bunny rest visits & Sweetness orbs!)
- **8-Slot Candy Sale Tray**:
  - `sale_tray: Array` (max 8 dicts: `{uid, candy_id, candy_name, line, price: BigNumber, is_critical: bool, color_hex: String}`)
  - `choco_mole_unlocked: bool = false`
  - `sell_tray_candy(slot_idx: int, manual: bool = true) -> Dictionary`
  - `sell_all_tray_candies(manual: bool = true) -> int`
  - `unlock_choco_mole_helper() -> bool`
  - When `_tick_station_production` completes a candy: rolls critical (`5%`, `5×` price), pushes to `sale_tray`. If `choco_mole_unlocked`, auto-sells at 100%; else if `sale_tray.size() >= 8`, pops oldest slot and sells at `50%` overflow rate!
- **Recommended Quick-Upgrade**:
  - `get_recommended_upgrade() -> Dictionary` -> `{valid: bool, kind: "station"|"rest", uid: String, def_id: String, name: String, level: int, cost: BigNumber, can_afford: bool, floor_index: int}`
  - `perform_recommended_upgrade() -> Dictionary`
  - `get_recommended_recipe_upgrade() -> Dictionary` (cheapest Sweetness-affordable recipe!)
- **Recipes**: `upgrade_recipe(candy_id: String, steps: int = 1) -> bool` spends **Sweetness (`EconomyManager.spend_sweetness`)**! Starter game grants `600` Sweetness so players can test recipe upgrades right away.
- **Fishing Pond & Sweet Aquarium**:
  - `fishing_baits: int = 5`, `pond_level: int = 1`, `pond_xp: int = 0`, `fish_inventory: Dictionary` (`fish_id -> count`), `fish_discovered: Dictionary` (`fish_id -> true`), `aquarium_fish: Array` (`[{fish_id, uid}]`), `aquarium_bunnies: Array` (up to 3 `bunny_uid`s), `penguin_angler_unlocked: bool = false`
  - `cast_and_catch_fish() -> Dictionary`, `refill_fishing_baits(free_ad: bool = true) -> int`, `place_fish_in_aquarium(fish_id: String) -> bool`, `remove_fish_from_aquarium(uid: String) -> bool`, `set_aquarium_bunnies(uids: Array) -> void`, `feed_fish_to_bunny(bunny_uid: String, fish_id: String) -> Dictionary`, `unlock_penguin_angler() -> bool`
- **Mini-Pet Friends**:
  - `owned_pets: Dictionary` (`pet_id -> true`, starter includes `"pet_mochi_duckling": true`)
  - Each bunny dict has `"pets": ["", ""]` (slot 0 open always; slot 1 requires `heart_level >= 5`!) and `"accessories": ["", ""]` (slot 1 requires `heart_level >= 7`!)
  - `unlock_pet(pet_id: String, free: bool = false) -> bool`, `equip_pet(bunny_uid: String, slot_idx: int, pet_id: String) -> bool`, `get_bunny_pets(bunny_uid: String) -> Array`
- **Claw Machine**:
  - `claw_attempts: int = 5`, `redpanda_claw_unlocked: bool = false`
  - `consume_claw_attempt() -> bool`, `refill_claw_attempts() -> int`, `grant_claw_capsule_reward(capsule_kind: String) -> Array`, `unlock_redpanda_claw() -> bool`
- **3-Choice Bunny Gift Box & Bunny Play**:
  - `roll_bunny_gift_choices() -> Array` (3 mystery reward bundles), `claim_bunny_gift(choices: Array, pick_index: int, claim_all: bool = false) -> Array`
  - `complete_bunny_play(bunny_uid: String, score_pct: float) -> Array`
- **5-Mode Starlight Observatory**:
  - `reroll_bunny_observatory(bunny_uid: String, mode: int, lock_primary: bool = false, lock_sub: bool = false, specific_breed_id: String = "") -> Dictionary`
    - `mode 0`: Reroll Breed + Skill (1 ticket or 30 Star Candy)
    - `mode 1`: Reroll Breed Only, keep skill (1 ticket or 35 Star Candy)
    - `mode 2`: Reroll Skill Only, optional `lock_primary` or `lock_sub` (1 ticket or 40 Star Candy, +25 per lock)
    - `mode 3`: Specific Breed Select Ticket (80 Star Candy)
    - `mode 4`: Limited Seasonal Rare Breed Roll (60 Star Candy)
- **Move / Store Station & Lamps / Themes**:
  - `stored_stations: Dictionary`, `store_station(station_uid: String) -> bool`, `restore_station(station_uid: String, floor_index: int = -1) -> bool`
  - `active_lamp_id: String = "lamp_honey_tulip"`, `active_theme_id: String = "theme_mint_cream"`

### 3.4 `AudioManager`
- Independent 5-channel volume controls (`0.0..1.0`): `set_channel_volume(channel: String, vol: float)` / `get_channel_volume(channel: String) -> float` for `"bgm"`, `"cook_asmr"`, `"rest_foley"`, `"voice"`, `"weather"`
- Jukebox: `JUKEBOX_TRACKS: Array`, `active_bgm_track_id: String`, `select_bgm_track(track_id: String)`, `play_chime_pitch(step: int)` (pentatonic ascending chime for Hold-to-Upgrade!), plus SFX presets `"tray_sell"`, `"fish_splash"`, `"claw_grab"`, `"gift_open"`, `"fever_on"`.
