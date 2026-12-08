# 兔兔们的糖果屋 v2.0 全模块复刻契约（糖果屋 ⑥–⑮ + P&S 核心中台与 6 小游戏）

所有新增模块在 Godot 4.7（9:16 竖屏 `720x1280`）下运行，遵循与 v1.0 相同的软萌绘本风视觉规范（`CandyTheme` / `CandyDraw`）与严格无冲突文件边界。

## 1. 新增 Autoload：`MetaSystemsManager` (`res://scripts/autoload/meta_systems_manager.gd`)
加载顺序位于 `SaveManager` 之前（`RewardPipeline` 之后），所有 UI 与扩展逻辑通过 `MetaSystemsManager` 交互。

### 对外公开信号（定义在 `MetaSystemsManager` 上，避免修改 `signal_bus.gd` 产生多 Agent 冲突）
- `quests_updated()`
- `orders_updated()`
- `farm_updated()`
- `crafting_updated()`
- `travel_updated()`
- `special_candies_updated()`
- `costumes_updated()`
- `tarot_updated()`
- `season_updated()`
- `caravan_updated()`
- `offers_updated()`
- `abundance_jar_updated()`

### 对外核心属性与方法契约
1. **数据访问**：
   - `quests_data: Dictionary`, `farm_data: Dictionary`, `travel_data: Dictionary`, `costumes_data: Dictionary`, `tarot_data: Dictionary`, `seasons_data: Dictionary`, `offers_data: Dictionary`
2. **动态数值总线 & ⑥ 任务/订单/每日/成就**：
   - `current_chapter: int` (1..10)
   - `get_dynamic_number(key: String) -> float`
   - `get_current_chapter_status() -> Dictionary` (`{chapter, title, tasks: [{id, desc, stat_key, target, current, done, claimed, nav_panel, rewards}], chapter_reward, chapter_claimed}`)
   - `claim_chapter_task(task_id: String) -> bool` / `claim_chapter_completion() -> bool`
   - `active_orders: Array` (`[{uid, guest_name, guest_emoji, candy_id, candy_name, count_needed, time_left, reward_cash_minutes, reward_decor, completed}]`)
   - `complete_order(order_uid: String) -> bool` / `refresh_orders() -> void`
   - `get_daily_goals_status() -> Dictionary` (`{points, goals: [...], milestones: [...]}`)
   - `claim_daily_goal(goal_id: String) -> bool` / `claim_daily_milestone(milestone_id: String) -> bool`
   - `get_achievements_status() -> Array` / `claim_achievement(ach_id: String) -> bool`
3. **⑦ 特别糖果 & 糖云岛旅行**：
   - `unlocked_special_candies: Dictionary` (`id -> true`)
   - `can_craft_special_candy(id: String) -> Dictionary` (`{ok, reason}`)
   - `craft_special_candy(id: String) -> bool`
   - `active_trips: Array` (`[{uid, dest_id, bunny_uid, bunny_name, started_at, duration_sec, time_left, finished}]`)
   - `postcards: Array` (`[{dest_id, title, bunny_name, season, weather, timestamp}]`)
   - `start_travel(dest_id: String, bunny_uid: String) -> Dictionary`
   - `claim_travel(trip_uid: String) -> Dictionary` (`{rewards, postcard, new_bunny_name}`)
4. **⑧ 糖果园农场 & 裁缝/木工双工艺**：
   - `farm_plots: Array` (`[{plot_id, name, state ("locked"|"unlockable"|"empty"|"seeded"|"ready"), crop_id, elapsed, duration, is_crystal_mine}]`)
   - `get_weather_growth_multiplier() -> float`
   - `is_crop_dormant_in_winter(crop_id: String) -> bool`
   - `unlock_farm_plot(plot_id: String) -> bool`
   - `plant_farm_plot(plot_id: String, crop_id: String = "") -> bool`
   - `harvest_farm_plot(plot_id: String) -> Dictionary`
   - `harvest_all_ready_plots() -> int`
   - `speedup_farm_plot(plot_id: String) -> bool`
   - `crafting_skills: Dictionary` (`{"tailoring": {"level": 1, "xp": 0}, "woodworking": {"level": 1, "xp": 0}}`)
   - `craft_blueprint(skill_id: String, blueprint_id: String) -> Dictionary`
5. **⑨ 装扮衣橱（拥有即生效 + 套装倍率 + 重复转碎片）**：
   - `owned_costumes: Dictionary` (`piece_id -> {level, shards, count}`)
   - `grant_costume_piece(piece_id: String) -> Dictionary` (`{is_duplicate, shards_added, leveled_up, level}`)
   - `equip_costume_piece(bunny_uid: String, piece_id: String) -> bool`
   - `get_total_costume_multiplier() -> float`
   - `get_completed_costume_sets() -> Array`
6. **⑩+ 巡回糖果马车商店 (`CaravanShopRotation`)**：
   - `caravan_items: Array` (`[{offer_id, name, reward, cost_type, cost_amount, stock_left, max_stock, tag}]`)
   - `caravan_refresh_left: float`
   - `buy_caravan_item(index: int) -> bool` / `refresh_caravan_shop(free_or_ad: bool = false) -> bool`
7. **⑫+ 22 张大阿卡纳塔罗 + 规则化扭蛋 + 烘焙甜点**：
   - `owned_tarot: Dictionary` (`card_id -> count`)
   - `daily_tarot_drawn_today: bool`
   - `draw_tarot_card(use_free_daily: bool = true) -> Dictionary` (`{card, is_new, blessing_text, set_completed}`)
   - `get_tarot_multiplier() -> float`
   - `get_gacha_odds_summary() -> Array` (`[{rarity, label, chance_pct, sample_names}]`)
   - `pull_enhanced_gacha(count: int = 1, no_duplicates: bool = false) -> Array`
   - `grant_bakery_pastry(quality: String) -> Dictionary` (`common`/`rare`/`legendary` -> 奖励糖果心值/马卡龙/甜度点)
8. **⑭ 四季赛季通行证 & 7 日签到 & 节日商店**：
   - `active_season_id: String` (`spring_sakura` / `summer_ice` / `autumn_halloween` / `winter_xmas`)
   - `season_xp: int`, `season_level: int`, `season_premium_unlocked: bool`
   - `season_claimed_free: Dictionary`, `season_claimed_premium: Dictionary`
   - `festival_tokens: int`, `login_day_count: int`, `login_claimed_days: Dictionary`
   - `add_season_xp(amount: int)` / `claim_season_tier(tier: int, is_premium: bool) -> bool`
   - `unlock_season_premium() -> bool` / `switch_demo_season_pass(season_id: String)`
   - `claim_login_day(day: int) -> bool` / `buy_festival_item(item_id: String) -> bool`
9. **⑮ 商业化完整模拟闭环 (`AbundanceJar` / `TimeWarp` / `ChainedOffers` / `AdRemover`)**：
   - `abundance_jar_fill_ratio: float` (0.0..1.0), `abundance_jar_stored_gold: BigNumber`, `abundance_jar_claims: int`
   - `get_abundance_jar_cap() -> BigNumber` / `claim_abundance_jar() -> BigNumber`
   - `buy_time_warp(pack_id: String) -> Dictionary` (`{ok, gold_gained, hours}`)
   - `chained_offer_step: int` / `claim_chained_offer_step(step_idx: int) -> bool`
   - `ad_remover_owned: bool` / `toggle_ad_remover_demo() -> bool`
10. **全局聚合倍率 & 存档序列化**：
   - `get_meta_global_multiplier() -> float`（汇总特别糖果 + 22塔罗套装 + 工艺熟练度 + 赛季光环）
   - `serialize() -> Dictionary` / `deserialize(d: Dictionary) -> void`

## 2. 严格文件所有权（4 个并行智能体零重叠）
- **Agent A (`Meta Data & LiveOps Architect`)**: `data/quests_orders.json`, `data/farm_craft.json`, `data/travel_special.json`, `data/costumes.json`, `data/tarot_22.json`, `data/seasons_events.json`, `data/shop_offers.json`
- **Agent B (`Meta Systems Engineer`)**: `scripts/autoload/meta_systems_manager.gd`
- **Agent C (`Progression, Farm, Travel, Wardrobe & LiveOps UI Engineer`)**: `scenes/ui/quests_orders_panel.tscn`, `scripts/ui/quests_orders_panel.gd`, `scenes/ui/farm_travel_panel.tscn`, `scripts/ui/farm_travel_panel.gd`, `scenes/ui/wardrobe_season_shop_panel.tscn`, `scripts/ui/wardrobe_season_shop_panel.gd`
- **Agent D (`6-in-1 Arcade, 22-Tarot, Gacha & Showroom Engineer`)**: `scripts/minigames/extra_minigames.gd`, `scripts/minigames/arcade_hub.gd`, `scripts/room/bunny_room_view.gd`
- **Coordinator (主控)**: `project.godot`, `scripts/autoload/economy_manager.gd`, `scripts/autoload/save_manager.gd`, `scripts/autoload/game_manager.gd` (仅加 `swap_stations`), `scripts/ui/main_controller.gd`, 全量 Godot 4.7 真机验证！
