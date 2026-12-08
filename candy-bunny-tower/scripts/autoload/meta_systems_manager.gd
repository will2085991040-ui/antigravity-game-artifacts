extends Node
## Central v2.0 Meta Systems controller: DynamicNumber bus, quests/orders/daily/achievements,
## special candies & Sugar-Cloud Island travel, candy farm & dual crafting skills,
## costume wardrobe & set bonuses, rotating caravan shop, 22-card tarot, enhanced gacha rules,
## bakery pastries, 4-season pass & 7-day login, festival shop, and commercialization simulation.

const DATA_DIR: String = "res://data/"
const MAX_ACTIVE_ORDERS: int = 3
const MAX_POSTCARDS: int = 120
const MAX_CARAVAN_SEEN: int = 12
const DEFAULT_CARAVAN_SLOTS: int = 6
const DEFAULT_CARAVAN_REFRESH_SEC: float = 14400.0
const FARM_SPEEDUP_STAR_COST: int = 5
const TRAVEL_SPEEDUP_STAR_COST: int = 5
const DEFAULT_TAROT_EXTRA_COST: int = 25

const INGREDIENT_CN: Dictionary = {
	"sugar": "白砂糖",
	"cocoa": "可可豆",
	"fruit": "蜜草莓",
	"mint_petal": "薄荷花瓣",
}

const RARITY_LABELS: Dictionary = {
	"common": "普通 N",
	"n": "普通 N",
	"rare": "稀有 R",
	"r": "稀有 R",
	"epic": "史诗 SR",
	"sr": "史诗 SR",
	"legendary": "传说 SSR",
	"ssr": "传说 SSR",
}

const RARITY_RANKS: Dictionary = {
	"common": 1,
	"n": 1,
	"rare": 2,
	"r": 2,
	"epic": 3,
	"sr": 3,
	"legendary": 4,
	"ssr": 4,
}

const CUMULATIVE_LIVE_STATE_KEYS: Array = [
	"stations_built",
	"floors_unlocked",
	"unlocked_floors",
	"furniture_owned",
	"bunnies_count",
	"bunnies_owned",
	"costumes_owned",
	"tarot_unique_owned",
	"tarot_owned",
	"collectibles_owned",
	"special_candies_owned",
	"season_level",
	"current_chapter",
]

# === Public Signals ===

@warning_ignore("unused_signal")
signal quests_updated()
@warning_ignore("unused_signal")
signal orders_updated()
@warning_ignore("unused_signal")
signal farm_updated()
@warning_ignore("unused_signal")
signal crafting_updated()
@warning_ignore("unused_signal")
signal travel_updated()
@warning_ignore("unused_signal")
signal special_candies_updated()
@warning_ignore("unused_signal")
signal costumes_updated()
@warning_ignore("unused_signal")
signal tarot_updated()
@warning_ignore("unused_signal")
signal season_updated()
@warning_ignore("unused_signal")
signal caravan_updated()
@warning_ignore("unused_signal")
signal offers_updated()
@warning_ignore("unused_signal")
signal abundance_jar_updated()

# === Loaded JSON Data ===

var quests_data: Dictionary = {}
var farm_data: Dictionary = {}
var travel_data: Dictionary = {}
var costumes_data: Dictionary = {}
var tarot_data: Dictionary = {}
var seasons_data: Dictionary = {}
var offers_data: Dictionary = {}

# === Public State ===

# ⑥ Quests, Special Orders, Daily Goals & Achievements
var current_chapter: int = 1
var claimed_chapter_tasks: Dictionary = {}
var claimed_chapters: Dictionary = {}
var active_orders: Array = []
var claimed_achievements: Dictionary = {}

# ⑦ Special Candies & Travel
var unlocked_special_candies: Dictionary = {}
var active_trips: Array = []
var postcards: Array = []

# ⑧ Farm & Dual Crafting
var farm_plots: Array = []
var crafting_skills: Dictionary = {
	"tailoring": {"level": 1, "xp": 0},
	"woodworking": {"level": 1, "xp": 0},
}

# ⑨ Costumes Wardrobe
var owned_costumes: Dictionary = {}

# ⑩+ Caravan Shop
var caravan_items: Array = []
var caravan_refresh_left: float = DEFAULT_CARAVAN_REFRESH_SEC
var caravan_seen_ids: Array = []

# ⑫+ Tarot & Enhanced Gacha
var owned_tarot: Dictionary = {}
var daily_tarot_drawn_today: bool = false
var lifetime_gacha_pulls: int = 0

# ⑭ Seasons, 7-Day Login & Festival Shop
var active_season_id: String = "spring_sakura"
var season_xp: int = 0
var season_level: int = 1
var season_premium_unlocked: bool = false
var season_claimed_free: Dictionary = {}
var season_claimed_premium: Dictionary = {}
var festival_tokens: int = 25
var festival_shop_bought: Dictionary = {}
var login_day_count: int = 1
var login_claimed_days: Dictionary = {}

# ⑮ Commercialization Simulation
var abundance_jar_fill_ratio: float = 0.0
var abundance_jar_stored_gold: BigNumber = BigNumber.zero()
var abundance_jar_claims: int = 0
var chained_offer_step: int = 0
var ad_remover_owned: bool = false

# === Internal State & Indexes ===

var _daily_date_key: String = ""
var _daily_points: int = 0
var _daily_claimed_goals: Dictionary = {}
var _daily_claimed_milestones: Dictionary = {}
var _daily_stat_baselines: Dictionary = {}
var _last_login_date_key: String = ""
var _season_progress_by_id: Dictionary = {}

var _uid_counter: int = 0
var _candy_season_xp_accum: int = 0
var _quest_notify_cooldown: float = 0.0
var _quest_notify_dirty: bool = false
var _last_observed_season: String = ""
var _last_observed_weather: String = ""
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _special_candies_by_id: Dictionary = {}
var _destinations_by_id: Dictionary = {}
var _crops_by_id: Dictionary = {}
var _plot_defs_by_id: Dictionary = {}
var _costume_pieces_by_id: Dictionary = {}
var _tarot_cards_by_id: Dictionary = {}


func _ready() -> void:
	_rng.randomize()
	reload_all_data()
	reset_to_starter()
	_connect_signals()


func _connect_signals() -> void:
	if SignalBus == null:
		return
	if not SignalBus.game_loaded.is_connected(_on_game_loaded):
		SignalBus.game_loaded.connect(_on_game_loaded)
	if not SignalBus.candy_produced.is_connected(_on_candy_produced):
		SignalBus.candy_produced.connect(_on_candy_produced)
	if not SignalBus.station_built.is_connected(_on_station_built):
		SignalBus.station_built.connect(_on_station_built)
	if not SignalBus.station_upgraded.is_connected(_on_station_upgraded):
		SignalBus.station_upgraded.connect(_on_station_upgraded)
	if not SignalBus.floor_unlocked.is_connected(_on_floor_unlocked):
		SignalBus.floor_unlocked.connect(_on_floor_unlocked)
	if not SignalBus.photo_taken.is_connected(_on_photo_taken):
		SignalBus.photo_taken.connect(_on_photo_taken)
	if not SignalBus.event_claimed.is_connected(_on_event_claimed):
		SignalBus.event_claimed.connect(_on_event_claimed)
	if not SignalBus.collectible_unlocked.is_connected(_on_collectible_unlocked):
		SignalBus.collectible_unlocked.connect(_on_collectible_unlocked)
	if not SignalBus.bunny_updated.is_connected(_on_bunny_updated):
		SignalBus.bunny_updated.connect(_on_bunny_updated)
	if not SignalBus.time_weather_changed.is_connected(_on_time_weather_changed):
		SignalBus.time_weather_changed.connect(_on_time_weather_changed)


func reload_all_data() -> void:
	quests_data = _merge_missing_defaults(_load_json_dict("quests_orders.json"), _default_quests_data())
	farm_data = _merge_missing_defaults(_load_json_dict("farm_craft.json"), _default_farm_data())
	travel_data = _merge_missing_defaults(_load_json_dict("travel_special.json"), _default_travel_data())
	costumes_data = _merge_missing_defaults(_load_json_dict("costumes.json"), _default_costumes_data())
	tarot_data = _merge_missing_defaults(_load_json_dict("tarot_22.json"), _default_tarot_data())
	seasons_data = _merge_missing_defaults(_load_json_dict("seasons_events.json"), _default_seasons_data())
	offers_data = _merge_missing_defaults(_load_json_dict("shop_offers.json"), _default_offers_data())
	_rebuild_indexes()


func reset_to_starter() -> void:
	current_chapter = 1
	claimed_chapter_tasks.clear()
	claimed_chapters.clear()
	active_orders.clear()
	claimed_achievements.clear()

	unlocked_special_candies.clear()
	active_trips.clear()
	postcards.clear()

	farm_plots.clear()
	crafting_skills = {
		"tailoring": {"level": 1, "xp": 0},
		"woodworking": {"level": 1, "xp": 0},
	}

	owned_costumes.clear()
	caravan_items.clear()
	caravan_seen_ids.clear()
	caravan_refresh_left = _get_caravan_refresh_seconds()

	owned_tarot.clear()
	daily_tarot_drawn_today = false
	lifetime_gacha_pulls = int(StatTracker.get_stat("gacha_pulls")) if StatTracker != null else 0

	active_season_id = _get_default_season_id()
	season_xp = 0
	season_level = 1
	season_premium_unlocked = false
	season_claimed_free.clear()
	season_claimed_premium.clear()
	_season_progress_by_id.clear()
	festival_tokens = 25
	festival_shop_bought.clear()
	login_day_count = 1
	login_claimed_days.clear()

	abundance_jar_fill_ratio = 0.0
	abundance_jar_stored_gold = BigNumber.zero()
	abundance_jar_claims = 0
	chained_offer_step = 0
	ad_remover_owned = false

	_daily_date_key = _get_today_date_key()
	_last_login_date_key = _daily_date_key
	_daily_points = 0
	_daily_claimed_goals.clear()
	_daily_claimed_milestones.clear()
	_daily_stat_baselines.clear()
	_uid_counter = 0
	_candy_season_xp_accum = 0
	_quest_notify_cooldown = 0.0
	_quest_notify_dirty = false

	if TimeWeatherManager != null:
		_last_observed_season = TimeWeatherManager.get_season_id()
		_last_observed_weather = TimeWeatherManager.weather

	_ensure_starter_state()


func _ensure_starter_state() -> void:
	# 1. Starter wardrobe gift (first 2 cute starter pieces)
	if owned_costumes.is_empty():
		var starter_ids: Array = []
		if _costume_pieces_by_id.has("hat_cinnamoroll_bow"):
			starter_ids.append("hat_cinnamoroll_bow")
		if _costume_pieces_by_id.has("outfit_cinnamoroll_apron"):
			starter_ids.append("outfit_cinnamoroll_apron")
		if starter_ids.is_empty():
			var pieces_v: Variant = costumes_data.get("pieces", [])
			if pieces_v is Array:
				var pieces_arr: Array = pieces_v as Array
				for i in range(mini(2, pieces_arr.size())):
					if pieces_arr[i] is Dictionary:
						var pid: String = str((pieces_arr[i] as Dictionary).get("id", ""))
						if not pid.is_empty():
							starter_ids.append(pid)
		for sid_v in starter_ids:
			var sid: String = str(sid_v)
			owned_costumes[sid] = {"level": 1, "shards": 0, "count": 1}

	# 2. Farm plots
	if farm_plots.is_empty():
		_init_farm_plots_from_data()
	else:
		_refresh_farm_plot_unlock_states()

	# 3. Dual crafting skills
	if not crafting_skills.has("tailoring") or not (crafting_skills["tailoring"] is Dictionary):
		crafting_skills["tailoring"] = {"level": 1, "xp": 0}
	if not crafting_skills.has("woodworking") or not (crafting_skills["woodworking"] is Dictionary):
		crafting_skills["woodworking"] = {"level": 1, "xp": 0}

	# 4. Concurrent timed bunny guest orders
	if active_orders.size() < MAX_ACTIVE_ORDERS:
		_refill_orders_silent()

	# 5. Caravan shop rotation
	if caravan_items.is_empty():
		_roll_caravan_rotation()

	# 6. Active season validation
	if active_season_id.is_empty():
		active_season_id = _get_default_season_id()

	if _daily_date_key.is_empty():
		_daily_date_key = _get_today_date_key()
	if _last_login_date_key.is_empty():
		_last_login_date_key = _daily_date_key


func _process(delta: float) -> void:
	_check_daily_reset()
	_tick_orders(delta)
	_tick_travel(delta)
	_tick_farm(delta)
	_tick_caravan(delta)

	if _quest_notify_dirty:
		_quest_notify_cooldown -= delta
		if _quest_notify_cooldown <= 0.0:
			_quest_notify_dirty = false
			_quest_notify_cooldown = 1.2
			quests_updated.emit()


# ============================================================================
# 1. DynamicNumber Condition Bus
# ============================================================================

func get_dynamic_number(key: String) -> float:
	if key.is_empty():
		return 0.0
	match key:
		# Live GameManager metrics
		"stations_built":
			return float(GameManager.stations.size())
		"floors_unlocked", "unlocked_floors":
			return float(GameManager.unlocked_floors)
		"furniture_owned", "owned_furniture_count":
			return float(GameManager.owned_furniture.size())
		"bunnies_count", "bunnies_owned":
			return float(GameManager.bunnies.size())
		"collectibles_owned":
			return float(GameManager.owned_collectibles.size())
		"candies_unlocked":
			return float(GameManager.unlocked_candies.size())
		"max_station_level":
			var max_lv: float = StatTracker.get_stat("max_station_level")
			for uid in GameManager.stations.keys():
				var st_v: Variant = GameManager.stations[uid]
				if st_v is Dictionary:
					max_lv = maxf(max_lv, float((st_v as Dictionary).get("level", 1)))
			return max_lv
		"max_bunny_heart":
			var max_h: float = 0.0
			for b_uid in GameManager.bunnies.keys():
				var b_v: Variant = GameManager.bunnies[b_uid]
				if b_v is Dictionary:
					max_h = maxf(max_h, float((b_v as Dictionary).get("heart_level", 1)))
			return max_h
		"max_bunny_stars":
			var max_s: float = 0.0
			for b_uid in GameManager.bunnies.keys():
				var b_v: Variant = GameManager.bunnies[b_uid]
				if b_v is Dictionary:
					max_s = maxf(max_s, float((b_v as Dictionary).get("primary_stars", 1)))
			return max_s
		"gold_exp":
			return float(EconomyManager.gold.exponent)
		"star_candy", "sweetness", "decor_points", "sugar_crystal":
			return float(EconomyManager.get_currency(key))

		# StatTracker metrics
		"station_upgrades":
			return StatTracker.get_stat("station_upgrades")
		"candies_produced":
			return StatTracker.get_stat("candies_produced")
		"photos_taken":
			return maxf(StatTracker.get_stat("photos_taken"), float(GameManager.photo_album.size()))
		"events_claimed":
			return StatTracker.get_stat("events_claimed")
		"orders_completed":
			return StatTracker.get_stat("orders_completed")
		"farm_harvested":
			return StatTracker.get_stat("farm_harvested")
		"special_candies_crafted":
			return maxf(StatTracker.get_stat("special_candies_crafted"), float(unlocked_special_candies.size()))
		"travels_completed":
			return StatTracker.get_stat("travels_completed")
		"tarot_drawn":
			return StatTracker.get_stat("tarot_drawn")
		"minigames_played":
			return StatTracker.get_stat("minigames_played")
		"gacha_pulls":
			return maxf(StatTracker.get_stat("gacha_pulls"), float(lifetime_gacha_pulls))
		"bunnies_fed":
			return StatTracker.get_stat("bunnies_fed") + StatTracker.get_stat("macarons_fed")
		"macarons_fed":
			return StatTracker.get_stat("macarons_fed")
		"recipe_upgrades":
			return StatTracker.get_stat("recipe_upgrades")
		"blueprints_crafted", "crafted_items":
			return StatTracker.get_stat("blueprints_crafted")
		"caravan_purchases":
			return StatTracker.get_stat("caravan_purchases")
		"abundance_jar_claims":
			return float(abundance_jar_claims)

		# MetaSystemsManager live metrics
		"costumes_owned":
			return float(owned_costumes.size())
		"tarot_unique_owned", "tarot_owned", "tarot_unique":
			return float(owned_tarot.size())
		"special_candies_owned":
			return float(unlocked_special_candies.size())
		"postcards_collected", "postcards_owned":
			return float(postcards.size())
		"season_level":
			return float(season_level)
		"current_chapter":
			return float(current_chapter)
		"tailoring_level":
			return float(_get_crafting_skill_level("tailoring"))
		"woodworking_level":
			return float(_get_crafting_skill_level("woodworking"))
		"farm_plots_unlocked":
			var unlocked_cnt: int = 0
			for p_v in farm_plots:
				if p_v is Dictionary:
					var st_str: String = str((p_v as Dictionary).get("state", "locked"))
					if st_str != "locked" and st_str != "unlockable":
						unlocked_cnt += 1
			return float(unlocked_cnt)
		"daily_points":
			return float(_daily_points)
		_:
			return StatTracker.get_stat(key)


# ============================================================================
# 2. ⑥ Quests, Special Orders, Daily 5 Goals & 15 Achievements
# ============================================================================

func get_current_chapter_status() -> Dictionary:
	var chapters: Array = _get_chapters_list()
	if chapters.is_empty():
		return {
			"chapter": current_chapter,
			"title": "第 %d 章" % current_chapter,
			"tasks": [],
			"chapter_reward": [],
			"chapter_claimed": false,
			"all_tasks_done": false,
			"all_tasks_claimed": false,
			"can_claim_chapter": false,
			"max_chapters": 1,
		}

	var ch_def: Dictionary = _find_chapter_def(current_chapter)
	if ch_def.is_empty():
		ch_def = chapters[clampi(current_chapter - 1, 0, chapters.size() - 1)] as Dictionary

	var ch_num: int = int(ch_def.get("chapter", ch_def.get("id", current_chapter)))
	var ch_title: String = str(ch_def.get("title", ch_def.get("name", "第 %d 章" % ch_num)))
	var raw_tasks_v: Variant = ch_def.get("tasks", [])
	var raw_tasks: Array = raw_tasks_v as Array if raw_tasks_v is Array else []

	var tasks_out: Array = []
	var all_done: bool = not raw_tasks.is_empty()
	var all_claimed: bool = not raw_tasks.is_empty()
	for t_v in raw_tasks:
		if not (t_v is Dictionary):
			continue
		var td: Dictionary = t_v as Dictionary
		var tid: String = str(td.get("id", ""))
		var stat_key: String = str(td.get("stat_key", td.get("condition_key", td.get("metric", ""))))
		var target_f: float = maxf(1.0, float(td.get("target", td.get("target_value", td.get("goal", 1.0)))))
		var current_f: float = get_dynamic_number(stat_key)
		var is_done: bool = current_f >= target_f
		var is_claimed: bool = bool(claimed_chapter_tasks.get(tid, false))
		if not is_done:
			all_done = false
		if not is_claimed:
			all_claimed = false
		var rewards_arr: Array = _normalize_reward_list(td.get("rewards", td.get("reward", [])))
		tasks_out.append({
			"id": tid,
			"desc": str(td.get("desc", td.get("title", td.get("description", tid)))),
			"stat_key": stat_key,
			"target": target_f,
			"current": current_f,
			"done": is_done,
			"claimed": is_claimed,
			"nav_panel": str(td.get("nav_panel", td.get("panel", ""))),
			"rewards": rewards_arr,
		})

	var ch_reward_arr: Array = _normalize_reward_list(
		ch_def.get("chapter_reward", ch_def.get("chapter_rewards", ch_def.get("completion_rewards", ch_def.get("reward", []))))
	)
	var ch_claimed: bool = bool(claimed_chapters.get(str(ch_num), false))

	return {
		"chapter": ch_num,
		"title": ch_title,
		"story_line": str(ch_def.get("story_line", "")),
		"tasks": tasks_out,
		"chapter_reward": ch_reward_arr,
		"chapter_claimed": ch_claimed,
		"all_tasks_done": all_done,
		"all_tasks_claimed": all_claimed,
		"can_claim_chapter": all_done and not ch_claimed,
		"max_chapters": chapters.size(),
	}


func claim_chapter_task(task_id: String) -> bool:
	if task_id.is_empty() or bool(claimed_chapter_tasks.get(task_id, false)):
		return false
	var status: Dictionary = get_current_chapter_status()
	var tasks_v: Variant = status.get("tasks", [])
	if not (tasks_v is Array):
		return false
	for t_v in (tasks_v as Array):
		if not (t_v is Dictionary):
			continue
		var tdict: Dictionary = t_v as Dictionary
		if str(tdict.get("id", "")) != task_id:
			continue
		if not bool(tdict.get("done", false)):
			return false
		claimed_chapter_tasks[task_id] = true
		var rewards_arr: Array = tdict.get("rewards", []) as Array
		_grant_meta_rewards(rewards_arr, "chapter_task:" + task_id)
		add_season_xp(20)
		_play_sfx("coin")
		quests_updated.emit()
		return true
	return false


func claim_chapter_completion() -> bool:
	var status: Dictionary = get_current_chapter_status()
	if bool(status.get("chapter_claimed", false)):
		return false
	if not bool(status.get("all_tasks_done", false)):
		return false

	# Auto-grant any completed but unclaimed tasks in the chapter so no rewards are lost
	var tasks_v: Variant = status.get("tasks", [])
	if tasks_v is Array:
		for t_v in (tasks_v as Array):
			if t_v is Dictionary:
				var td: Dictionary = t_v as Dictionary
				var tid: String = str(td.get("id", ""))
				if bool(td.get("done", false)) and not bool(claimed_chapter_tasks.get(tid, false)):
					claimed_chapter_tasks[tid] = true
					_grant_meta_rewards(td.get("rewards", []), "chapter_task:" + tid)

	var ch_num: int = int(status.get("chapter", current_chapter))
	claimed_chapters[str(ch_num)] = true
	_grant_meta_rewards(status.get("chapter_reward", []), "chapter_complete:" + str(ch_num))
	add_season_xp(60)

	var max_ch: int = maxi(1, int(status.get("max_chapters", 10)))
	if current_chapter < max_ch:
		current_chapter += 1
		SignalBus.toast_message.emit("恭喜通关第 %d 章！解锁第 %d 章新篇章！" % [ch_num, current_chapter])
	else:
		SignalBus.toast_message.emit("恭喜完成全部章节主线大奖！")

	_play_sfx("unlock")
	quests_updated.emit()
	return true


func complete_order(order_uid: String) -> bool:
	var found_idx: int = -1
	for i in range(active_orders.size()):
		if active_orders[i] is Dictionary and str((active_orders[i] as Dictionary).get("uid", "")) == order_uid:
			found_idx = i
			break
	if found_idx < 0:
		return false

	var order_d: Dictionary = active_orders[found_idx] as Dictionary
	if bool(order_d.get("completed", false)):
		return false

	var order_bonus: float = _get_bunny_order_bonus()
	var gold_bn: BigNumber = get_order_gold_reward(order_d)
	var decor_amt: int = maxi(5, int(round(float(order_d.get("reward_decor", 20)) * (1.0 + order_bonus))))

	var rewards: Array = [
		{"type": "gold", "amount": gold_bn},
		{"type": "decor_points", "amount": decor_amt},
	]
	RewardPipeline.grant(rewards, "special_order:" + order_uid)
	StatTracker.increment("orders_completed", 1.0)
	add_season_xp(20)

	# Replace immediately so 3 concurrent orders stay active
	active_orders.remove_at(found_idx)
	active_orders.append(_generate_single_order())

	_play_sfx("coin")
	orders_updated.emit()
	quests_updated.emit()
	return true


func refresh_orders() -> void:
	active_orders.clear()
	_refill_orders_silent()
	_play_sfx("click")
	orders_updated.emit()


func get_order_gold_reward(order_d: Dictionary) -> BigNumber:
	var mins: float = maxf(1.0, float(order_d.get("reward_cash_minutes", 5.0)))
	var order_bonus: float = _get_bunny_order_bonus()
	var cps: BigNumber = EconomyManager.get_total_cps()
	var gold_bn: BigNumber = cps.mul_float(mins * 60.0 * (1.0 + order_bonus))
	var min_gold: BigNumber = BigNumber.from_float(50.0)
	if gold_bn.lt(min_gold):
		gold_bn = min_gold
	return gold_bn


func get_daily_goals_status() -> Dictionary:
	_check_daily_reset()
	var goals_v: Variant = quests_data.get("daily_goals", [])
	var goals_raw: Array = goals_v as Array if goals_v is Array else []
	var goals_out: Array = []

	for g_v in goals_raw:
		if not (g_v is Dictionary):
			continue
		var gd: Dictionary = g_v as Dictionary
		var gid: String = str(gd.get("id", ""))
		var stat_key: String = str(gd.get("stat_key", gd.get("condition_key", gd.get("metric", ""))))
		var target_f: float = maxf(1.0, float(gd.get("target", gd.get("target_value", 1.0))))
		var current_f: float = _get_daily_progress_for_stat(stat_key)
		var is_done: bool = current_f >= target_f
		var is_claimed: bool = bool(_daily_claimed_goals.get(gid, false))
		var pts: int = maxi(5, int(gd.get("points", gd.get("activity_points", 20))))
		var rewards_arr: Array = _normalize_reward_list(gd.get("rewards", gd.get("reward", [])))
		goals_out.append({
			"id": gid,
			"desc": str(gd.get("desc", gd.get("title", gid))),
			"stat_key": stat_key,
			"target": target_f,
			"current": current_f,
			"done": is_done,
			"claimed": is_claimed,
			"points": pts,
			"rewards": rewards_arr,
			"nav_panel": str(gd.get("nav_panel", "")),
		})

	var miles_v: Variant = quests_data.get("daily_milestones", quests_data.get("daily_chests", []))
	var miles_raw: Array = miles_v as Array if miles_v is Array else []
	var miles_out: Array = []
	for m_v in miles_raw:
		if not (m_v is Dictionary):
			continue
		var md: Dictionary = m_v as Dictionary
		var mid: String = str(md.get("id", ""))
		var req_pts: int = maxi(1, int(md.get("points", md.get("points_required", md.get("target_points", md.get("threshold", 25))))))
		var is_claimed: bool = bool(_daily_claimed_milestones.get(mid, false))
		var rewards_arr: Array = _normalize_reward_list(md.get("rewards", md.get("reward", [])))
		var m_title: String = str(md.get("title", md.get("name", "活跃宝箱 %d" % req_pts)))
		miles_out.append({
			"id": mid,
			"name": m_title,
			"title": m_title,
			"points": req_pts,
			"threshold": req_pts,
			"points_required": req_pts,
			"target_points": req_pts,
			"reached": _daily_points >= req_pts,
			"claimed": is_claimed,
			"rewards": rewards_arr,
		})

	return {
		"date": _daily_date_key,
		"points": _daily_points,
		"goals": goals_out,
		"milestones": miles_out,
	}


func claim_daily_goal(goal_id: String) -> bool:
	_check_daily_reset()
	if goal_id.is_empty() or bool(_daily_claimed_goals.get(goal_id, false)):
		return false
	var status: Dictionary = get_daily_goals_status()
	var goals_v: Variant = status.get("goals", [])
	if not (goals_v is Array):
		return false
	for g_v in (goals_v as Array):
		if not (g_v is Dictionary):
			continue
		var gd: Dictionary = g_v as Dictionary
		if str(gd.get("id", "")) != goal_id:
			continue
		if not bool(gd.get("done", false)):
			return false
		_daily_claimed_goals[goal_id] = true
		_daily_points += int(gd.get("points", 20))
		_grant_meta_rewards(gd.get("rewards", []), "daily_goal:" + goal_id)
		add_season_xp(25)
		_play_sfx("coin")
		quests_updated.emit()
		return true
	return false


func claim_daily_milestone(milestone_id: String) -> bool:
	_check_daily_reset()
	if milestone_id.is_empty() or bool(_daily_claimed_milestones.get(milestone_id, false)):
		return false
	var status: Dictionary = get_daily_goals_status()
	var miles_v: Variant = status.get("milestones", [])
	if not (miles_v is Array):
		return false
	for m_v in (miles_v as Array):
		if not (m_v is Dictionary):
			continue
		var md: Dictionary = m_v as Dictionary
		if str(md.get("id", "")) != milestone_id:
			continue
		if not bool(md.get("reached", false)):
			return false
		_daily_claimed_milestones[milestone_id] = true
		_grant_meta_rewards(md.get("rewards", []), "daily_milestone:" + milestone_id)
		add_season_xp(30)
		_play_sfx("unlock")
		quests_updated.emit()
		return true
	return false


func get_achievements_status() -> Array:
	var raw_v: Variant = quests_data.get("achievements", [])
	var raw_arr: Array = raw_v as Array if raw_v is Array else []
	var out: Array = []
	for a_v in raw_arr:
		if not (a_v is Dictionary):
			continue
		var ad: Dictionary = a_v as Dictionary
		var aid: String = str(ad.get("id", ""))
		var title_s: String = str(ad.get("title", ad.get("name", aid)))
		var stat_key: String = str(ad.get("stat_key", ad.get("condition_key", ad.get("metric", ""))))
		var target_f: float = maxf(1.0, float(ad.get("target", ad.get("target_value", 1.0))))
		var current_f: float = get_dynamic_number(stat_key)
		var rewards_arr: Array = _normalize_reward_list(ad.get("rewards", ad.get("reward", [])))
		out.append({
			"id": aid,
			"title": title_s,
			"name": title_s,
			"desc": str(ad.get("desc", ad.get("description", title_s))),
			"stat_key": stat_key,
			"target": target_f,
			"current": current_f,
			"done": current_f >= target_f,
			"claimed": bool(claimed_achievements.get(aid, false)),
			"rewards": rewards_arr,
			"icon_key": str(ad.get("icon_key", ad.get("emoji", "🏆"))),
		})
	return out


func claim_achievement(ach_id: String) -> bool:
	if ach_id.is_empty() or bool(claimed_achievements.get(ach_id, false)):
		return false
	var list: Array = get_achievements_status()
	for a_v in list:
		if not (a_v is Dictionary):
			continue
		var ad: Dictionary = a_v as Dictionary
		if str(ad.get("id", "")) != ach_id:
			continue
		if not bool(ad.get("done", false)):
			return false
		claimed_achievements[ach_id] = true
		_grant_meta_rewards(ad.get("rewards", []), "achievement:" + ach_id)
		add_season_xp(40)
		_play_sfx("unlock")
		quests_updated.emit()
		return true
	return false


# ============================================================================
# 3. ⑦ Special Candies & Sugar-Cloud Island Travel
# ============================================================================

func can_craft_special_candy(id: String) -> Dictionary:
	if not _special_candies_by_id.has(id):
		return {"ok": false, "reason": "未找到该特别糖果配方"}
	if bool(unlocked_special_candies.get(id, false)):
		return {"ok": false, "reason": "已解锁该特别糖果"}

	var sdef: Dictionary = _special_candies_by_id[id] as Dictionary
	var base_id: String = str(sdef.get("base_candy_id", sdef.get("requires_candy_id", "")))
	if not base_id.is_empty() and not base_id.begins_with("candy_base_") and not GameManager.unlocked_candies.has(base_id):
		var cdef: Dictionary = DataRegistry.get_candy_def(base_id)
		var base_name: String = str(cdef.get("name", base_id))
		return {"ok": false, "reason": "需先解锁基础糖果：%s" % base_name}

	var ing_costs: Dictionary = _parse_ingredient_costs(sdef)
	for ing_k in ing_costs.keys():
		var ing_id: String = str(ing_k)
		var need: int = int(ing_costs[ing_k])
		var have: int = EconomyManager.get_ingredient(ing_id)
		if have < need:
			return {"ok": false, "reason": "%s不足 (%d/%d)" % [_ingredient_cn(ing_id), have, need]}

	var crystal_cost: int = _get_crystal_cost(sdef)
	if crystal_cost > 0 and not EconomyManager.can_afford_currency("sugar_crystal", crystal_cost):
		var have_c: int = EconomyManager.get_currency("sugar_crystal")
		return {"ok": false, "reason": "糖晶不足 (%d/%d)" % [have_c, crystal_cost]}

	return {"ok": true, "reason": "可以研发"}


func craft_special_candy(id: String) -> bool:
	var check: Dictionary = can_craft_special_candy(id)
	if not bool(check.get("ok", false)):
		SignalBus.toast_message.emit(str(check.get("reason", "无法研发")))
		_play_sfx("error")
		return false

	var sdef: Dictionary = _special_candies_by_id[id] as Dictionary
	var ing_costs: Dictionary = _parse_ingredient_costs(sdef)
	for ing_k in ing_costs.keys():
		EconomyManager.spend_ingredient(str(ing_k), int(ing_costs[ing_k]))
	var crystal_cost: int = _get_crystal_cost(sdef)
	if crystal_cost > 0:
		EconomyManager.spend_currency("sugar_crystal", crystal_cost)

	unlocked_special_candies[id] = true
	StatTracker.increment("special_candies_crafted", 1.0)
	add_season_xp(35)

	var cname: String = str(sdef.get("name", id))
	SignalBus.toast_message.emit("研发成功！获得特别糖果「%s」！" % cname)
	_play_sfx("sparkle")
	special_candies_updated.emit()
	quests_updated.emit()
	return true


func start_travel(dest_id: String, bunny_uid: String) -> Dictionary:
	if not _destinations_by_id.has(dest_id):
		return {"ok": false, "reason": "未知的糖云岛目的地"}

	var resolved_bunny_uid: String = bunny_uid
	if resolved_bunny_uid.is_empty():
		for b_k in GameManager.bunnies.keys():
			var candidate: String = str(b_k)
			if not _is_bunny_traveling(candidate):
				resolved_bunny_uid = candidate
				break

	if resolved_bunny_uid.is_empty() or not GameManager.bunnies.has(resolved_bunny_uid):
		return {"ok": false, "reason": "当前没有空闲的小兔可出发"}

	if _is_bunny_traveling(resolved_bunny_uid):
		SignalBus.toast_message.emit("这只小兔正在糖云岛旅行中哦！")
		_play_sfx("error")
		return {"ok": false, "reason": "这只小兔正在旅行中"}

	var ddef: Dictionary = _destinations_by_id[dest_id] as Dictionary
	var sweet_cost: int = maxi(0, int(ddef.get("cost_sweetness", ddef.get("sweetness_cost", 10))))
	if sweet_cost > 0 and not EconomyManager.spend_currency("sweetness", sweet_cost):
		SignalBus.toast_message.emit("甜蜜点不足（出发需要 %d 甜蜜点）" % sweet_cost)
		_play_sfx("error")
		return {"ok": false, "reason": "甜蜜点不足"}

	var bdict: Dictionary = GameManager.bunnies[resolved_bunny_uid] as Dictionary
	var bname: String = str(bdict.get("name", "糖果小兔"))
	var dur: float = maxf(10.0, float(ddef.get("duration_sec", ddef.get("duration", 45.0))))
	var trip: Dictionary = {
		"uid": _next_uid("trip"),
		"dest_id": dest_id,
		"dest_name": str(ddef.get("name", dest_id)),
		"bunny_uid": resolved_bunny_uid,
		"bunny_name": bname,
		"started_at": int(Time.get_unix_time_from_system()),
		"duration_sec": dur,
		"time_left": dur,
		"finished": false,
	}
	active_trips.append(trip)
	_play_sfx("pop")
	travel_updated.emit()
	return {"ok": true, "trip": trip, "reason": ""}


func speedup_travel(trip_uid: String) -> bool:
	for t_v in active_trips:
		if t_v is Dictionary and str((t_v as Dictionary).get("uid", "")) == trip_uid:
			var trip: Dictionary = t_v as Dictionary
			if bool(trip.get("finished", false)):
				return false
			if not ad_remover_owned:
				if not EconomyManager.spend_currency("star_candy", TRAVEL_SPEEDUP_STAR_COST):
					SignalBus.toast_message.emit("星星糖不足（需 %d 星星糖快速返航）" % TRAVEL_SPEEDUP_STAR_COST)
					_play_sfx("error")
					return false
			trip["time_left"] = 0.0
			trip["finished"] = true
			_play_sfx("sparkle")
			travel_updated.emit()
			return true
	return false


func claim_travel(trip_uid: String) -> Dictionary:
	var found_idx: int = -1
	for i in range(active_trips.size()):
		if active_trips[i] is Dictionary and str((active_trips[i] as Dictionary).get("uid", "")) == trip_uid:
			found_idx = i
			break
	if found_idx < 0:
		return {}

	var trip: Dictionary = active_trips[found_idx] as Dictionary
	if not bool(trip.get("finished", false)) and float(trip.get("time_left", 1.0)) > 0.0:
		return {}

	active_trips.remove_at(found_idx)
	var dest_id: String = str(trip.get("dest_id", ""))
	var ddef: Dictionary = _destinations_by_id.get(dest_id, {}) as Dictionary
	var bname: String = str(trip.get("bunny_name", "糖果小兔"))

	var raw_rewards: Array = []
	var guaranteed_v: Variant = ddef.get("guaranteed_ingredients", {})
	if guaranteed_v is Dictionary:
		var gdict: Dictionary = guaranteed_v as Dictionary
		for ing_k in gdict.keys():
			var qty: int = maxi(1, int(gdict[ing_k]))
			raw_rewards.append({"type": "ingredient", "id": str(ing_k), "amount": qty})
	elif guaranteed_v is Array:
		for item_v in (guaranteed_v as Array):
			raw_rewards.append(item_v)

	if raw_rewards.is_empty():
		raw_rewards.append({"type": "ingredient", "id": "sugar", "amount": 4})

	var star_amt: int = int(ddef.get("star_candy_reward", ddef.get("reward_star_candy", 12)))
	if star_amt > 0:
		raw_rewards.append({"type": "star_candy", "amount": star_amt})

	# Rare bunny encounter celebration roll
	var rare_chance: float = clampf(float(ddef.get("rare_bunny_chance", 0.15)), 0.0, 1.0)
	var new_bunny_name: String = ""
	if _rng.randf() < rare_chance:
		var bonus_star: int = maxi(20, int(round(float(star_amt) * 1.5)))
		raw_rewards.append({"type": "star_candy", "amount": bonus_star})
		raw_rewards.append({"type": "sugar_crystal", "amount": 2})
		var rare_pool: Array = ["星云旅伴兔", "云朵邮差兔", "草莓航海兔", "薄荷极光兔", "落樱浮岛兔"]
		new_bunny_name = str(ddef.get("rare_bunny_name", rare_pool[_rng.randi_range(0, rare_pool.size() - 1)]))
		SignalBus.toast_message.emit("奇遇！%s 邂逅了「%s」，带回额外星星糖与糖晶！" % [bname, new_bunny_name])

	var granted: Array = _grant_meta_rewards(raw_rewards, "travel:" + dest_id)

	# Build postcard with live Season & Weather from TimeWeatherManager
	var pc_title: String = "%s 的甜蜜手信" % str(ddef.get("name", dest_id))
	var titles_v: Variant = ddef.get("postcard_titles", [])
	if titles_v is Array and not (titles_v as Array).is_empty():
		var t_arr: Array = titles_v as Array
		pc_title = str(t_arr[_rng.randi_range(0, t_arr.size() - 1)])
	elif ddef.has("postcard_title"):
		pc_title = str(ddef.get("postcard_title", pc_title))

	var season_id: String = TimeWeatherManager.get_season_id() if TimeWeatherManager != null else "spring"
	var season_cn: String = TimeWeatherManager.get_season_cn() if TimeWeatherManager != null else "春樱"
	var weather_id: String = TimeWeatherManager.weather if TimeWeatherManager != null else "sunny"
	var weather_cn: String = TimeWeatherManager.get_weather_cn() if TimeWeatherManager != null else "晴朗"

	var postcard: Dictionary = {
		"id": _next_uid("pc"),
		"dest_id": dest_id,
		"dest_name": str(ddef.get("name", dest_id)),
		"title": pc_title,
		"bunny_name": bname,
		"season": season_id,
		"season_cn": season_cn,
		"weather": weather_id,
		"weather_cn": weather_cn,
		"timestamp": int(Time.get_unix_time_from_system()),
	}
	postcards.append(postcard)
	while postcards.size() > MAX_POSTCARDS:
		postcards.remove_at(0)

	StatTracker.increment("travels_completed", 1.0)
	add_season_xp(30)
	_play_sfx("unlock")
	travel_updated.emit()
	quests_updated.emit()
	return {
		"rewards": granted,
		"postcard": postcard,
		"new_bunny_name": new_bunny_name,
	}


# ============================================================================
# 4. ⑧ Candy Garden Farm + Sugar Crystal Mine + Dual Crafting Skills
# ============================================================================

func get_weather_growth_multiplier() -> float:
	var weather_key: String = TimeWeatherManager.weather if TimeWeatherManager != null else "sunny"
	var wm_v: Variant = farm_data.get("weather_multipliers", {})
	if wm_v is Dictionary and (wm_v as Dictionary).has(weather_key):
		return maxf(0.25, float((wm_v as Dictionary)[weather_key]))
	match weather_key:
		"rainy":
			return 1.35
		"windy":
			return 1.10
		"snowy":
			return 0.75
		_:
			return 1.0


func is_crop_dormant_in_winter(crop_id: String) -> bool:
	if TimeWeatherManager == null or TimeWeatherManager.get_season_id() != "winter":
		return false
	if crop_id.is_empty():
		return false
	var cdef: Dictionary = get_crop_def(crop_id)
	return bool(cdef.get("winter_dormant", false))


func get_crop_def(crop_id: String) -> Dictionary:
	if _crops_by_id.has(crop_id):
		return _crops_by_id[crop_id] as Dictionary
	return {}


func unlock_farm_plot(plot_id: String) -> bool:
	var plot: Dictionary = _find_farm_plot(plot_id)
	if plot.is_empty():
		return false
	var st_str: String = str(plot.get("state", "locked"))
	if st_str != "unlockable" and st_str != "locked":
		return false

	var pdef: Dictionary = _plot_defs_by_id.get(plot_id, {}) as Dictionary
	var req_floor: int = int(pdef.get("unlock_floor", 1))
	if st_str == "locked" and GameManager.unlocked_floors < req_floor:
		SignalBus.toast_message.emit("需先解锁第 %d 层糖果塔才能开垦该地块哦！" % req_floor)
		_play_sfx("error")
		return false

	var cost_decor: int = int(pdef.get("unlock_cost_decor", 0))
	var cost_star: int = int(pdef.get("unlock_cost_star_candy", 0))
	var cost_gold: float = float(pdef.get("unlock_cost_gold", 0.0))

	if cost_decor > 0:
		if not EconomyManager.spend_currency("decor_points", cost_decor):
			SignalBus.toast_message.emit("装饰币不足（开垦需要 %d 装饰币）" % cost_decor)
			_play_sfx("error")
			return false
	elif cost_star > 0:
		if not EconomyManager.spend_currency("star_candy", cost_star):
			SignalBus.toast_message.emit("星星糖不足（开垦需要 %d 星星糖）" % cost_star)
			_play_sfx("error")
			return false
	elif cost_gold > 0.0:
		var gold_bn: BigNumber = BigNumber.from_float(cost_gold)
		if not EconomyManager.spend_gold(gold_bn):
			SignalBus.toast_message.emit("金币不足（开垦需要 %s 金币）" % gold_bn.to_short_string())
			_play_sfx("error")
			return false

	plot["state"] = "empty"
	plot["crop_id"] = ""
	plot["elapsed"] = 0.0
	plot["duration"] = 0.0
	_refresh_farm_plot_unlock_states()
	add_season_xp(25)
	_play_sfx("unlock")
	farm_updated.emit()
	quests_updated.emit()
	return true


func plant_farm_plot(plot_id: String, crop_id: String = "") -> bool:
	var plot: Dictionary = _find_farm_plot(plot_id)
	if plot.is_empty():
		return false
	if str(plot.get("state", "locked")) != "empty":
		return false

	var pdef: Dictionary = _plot_defs_by_id.get(plot_id, {}) as Dictionary
	var is_mine: bool = bool(plot.get("is_crystal_mine", false))
	var chosen_crop_id: String = crop_id

	if is_mine:
		if chosen_crop_id.is_empty() or not _crops_by_id.has(chosen_crop_id):
			chosen_crop_id = str(pdef.get("default_crop_id", "crop_sugar_crystal"))
	else:
		if chosen_crop_id.is_empty():
			chosen_crop_id = str(pdef.get("default_crop_id", ""))
		if chosen_crop_id.is_empty() or not _crops_by_id.has(chosen_crop_id):
			var crops_v: Variant = farm_data.get("crops", [])
			if crops_v is Array and not (crops_v as Array).is_empty():
				var first_c: Dictionary = (crops_v as Array)[0] as Dictionary
				chosen_crop_id = str(first_c.get("crop_id", first_c.get("id", "crop_sugar")))
			else:
				chosen_crop_id = "crop_sugar"

	var cdef: Dictionary = get_crop_def(chosen_crop_id)
	var dur: float = maxf(10.0, float(cdef.get("grow_seconds", cdef.get("duration_sec", cdef.get("duration", 45.0)))))

	plot["crop_id"] = chosen_crop_id
	plot["elapsed"] = 0.0
	plot["duration"] = dur
	plot["state"] = "seeded"

	if not is_mine and is_crop_dormant_in_winter(chosen_crop_id):
		SignalBus.toast_message.emit("冬季该作物会休眠，可使用温室催熟直接成熟哦！")

	_play_sfx("pop")
	farm_updated.emit()
	return true


func harvest_farm_plot(plot_id: String) -> Dictionary:
	var plot: Dictionary = _find_farm_plot(plot_id)
	if plot.is_empty():
		return {}
	if str(plot.get("state", "")) != "ready":
		return {}

	var cid: String = str(plot.get("crop_id", ""))
	var is_mine: bool = bool(plot.get("is_crystal_mine", false))
	var cdef: Dictionary = get_crop_def(cid)
	var yield_type: String = str(cdef.get("yield_type", "currency" if is_mine else "ingredient"))
	var yield_id: String = str(cdef.get("yield_id", "sugar_crystal" if is_mine else "sugar"))
	var yield_amt: int = maxi(1, int(cdef.get("yield_amount", 4)))

	var reward_spec: Dictionary = {}
	if yield_type == "ingredient":
		reward_spec = {"type": "ingredient", "id": yield_id, "amount": yield_amt}
	else:
		reward_spec = {"type": yield_id, "id": yield_id, "amount": yield_amt}

	var granted: Array = _grant_meta_rewards([reward_spec], "farm:" + plot_id)

	plot["state"] = "empty"
	plot["crop_id"] = ""
	plot["elapsed"] = 0.0
	plot["duration"] = 0.0

	StatTracker.increment("farm_harvested", 1.0)
	add_season_xp(12)
	_play_sfx("coin")
	farm_updated.emit()
	quests_updated.emit()

	return {
		"ok": true,
		"plot_id": plot_id,
		"crop_id": cid,
		"rewards": granted,
	}


func harvest_all_ready_plots() -> int:
	var count: int = 0
	for p_v in farm_plots:
		if p_v is Dictionary and str((p_v as Dictionary).get("state", "")) == "ready":
			var pid: String = str((p_v as Dictionary).get("plot_id", ""))
			var res: Dictionary = harvest_farm_plot(pid)
			if bool(res.get("ok", false)):
				count += 1
	return count


func speedup_farm_plot(plot_id: String) -> bool:
	var plot: Dictionary = _find_farm_plot(plot_id)
	if plot.is_empty():
		return false
	if str(plot.get("state", "")) != "seeded":
		return false

	if not ad_remover_owned:
		if not EconomyManager.spend_currency("star_candy", FARM_SPEEDUP_STAR_COST):
			SignalBus.toast_message.emit("星星糖不足（温室催熟需要 %d 星星糖）" % FARM_SPEEDUP_STAR_COST)
			_play_sfx("error")
			return false

	plot["elapsed"] = float(plot.get("duration", 45.0))
	plot["state"] = "ready"
	_play_sfx("sparkle")
	SignalBus.toast_message.emit("温室催熟完成，快来收获吧！")
	farm_updated.emit()
	return true


func craft_blueprint(skill_id: String, blueprint_id: String) -> Dictionary:
	var skill_def: Dictionary = _find_crafting_skill_def(skill_id)
	if skill_def.is_empty():
		return {"ok": false, "reason": "未知工艺技能"}

	var bp_def: Dictionary = _find_blueprint_def(skill_def, blueprint_id)
	if bp_def.is_empty():
		return {"ok": false, "reason": "未找到该制作图纸"}

	var skill_state: Dictionary = _get_or_init_crafting_skill_state(skill_id)
	var cur_lv: int = maxi(1, int(skill_state.get("level", 1)))
	var req_lv: int = maxi(1, int(bp_def.get("req_skill_level", bp_def.get("req_level", 1))))
	if cur_lv < req_lv:
		var reason_lv: String = "需要%s达到 Lv.%d" % [str(skill_def.get("name", skill_id)), req_lv]
		SignalBus.toast_message.emit(reason_lv)
		_play_sfx("error")
		return {"ok": false, "reason": reason_lv}

	var ing_costs: Dictionary = _parse_ingredient_costs(bp_def)
	for ing_k in ing_costs.keys():
		var ing_id: String = str(ing_k)
		var need: int = int(ing_costs[ing_k])
		var have: int = EconomyManager.get_ingredient(ing_id)
		if have < need:
			var reason_ing: String = "%s不足 (%d/%d)" % [_ingredient_cn(ing_id), have, need]
			SignalBus.toast_message.emit(reason_ing)
			_play_sfx("error")
			return {"ok": false, "reason": reason_ing}

	var crystal_cost: int = _get_crystal_cost(bp_def)
	if crystal_cost > 0 and not EconomyManager.can_afford_currency("sugar_crystal", crystal_cost):
		var reason_c: String = "糖晶不足（需要 %d）" % crystal_cost
		SignalBus.toast_message.emit(reason_c)
		_play_sfx("error")
		return {"ok": false, "reason": reason_c}

	# Spend resources
	for ing_k in ing_costs.keys():
		EconomyManager.spend_ingredient(str(ing_k), int(ing_costs[ing_k]))
	if crystal_cost > 0:
		EconomyManager.spend_currency("sugar_crystal", crystal_cost)

	# Grant skill XP & level up
	var xp_gain: int = maxi(10, int(bp_def.get("xp_reward", bp_def.get("xp_gain", 45))))
	var xp_per_lv: int = maxi(50, int(skill_def.get("xp_per_level", 100)))
	var xp_now: int = int(skill_state.get("xp", 0)) + xp_gain
	var leveled_up: bool = false
	while xp_now >= cur_lv * xp_per_lv:
		xp_now -= cur_lv * xp_per_lv
		cur_lv += 1
		leveled_up = true
	skill_state["level"] = cur_lv
	skill_state["xp"] = xp_now
	crafting_skills[skill_id] = skill_state

	# Grant crafted output (costume or furniture)
	var res_type: String = str(bp_def.get("result_type", bp_def.get("output_type", "costume" if skill_id == "tailoring" else "furniture")))
	var res_id: String = str(bp_def.get("result_id", bp_def.get("output_id", "")))
	var res_name: String = str(bp_def.get("name", res_id))
	var detail: Dictionary = {}

	if res_type == "costume" or res_type == "costume_piece":
		detail = grant_costume_piece(res_id)
		var pdef: Dictionary = get_costume_piece_def(res_id)
		if not pdef.is_empty():
			res_name = str(pdef.get("name", res_name))
	elif res_type == "furniture":
		if not res_id.is_empty():
			GameManager.owned_furniture[res_id] = int(GameManager.owned_furniture.get(res_id, 0)) + 1
			var fdef: Dictionary = DataRegistry.get_furniture_def(res_id)
			if not fdef.is_empty():
				res_name = str(fdef.get("name", res_name))
			detail = {"furniture_id": res_id, "count": int(GameManager.owned_furniture[res_id])}
	else:
		_grant_meta_rewards([{"type": res_type, "id": res_id, "amount": 1}], "craft:" + blueprint_id)

	StatTracker.increment("blueprints_crafted", 1.0)
	add_season_xp(25)
	_play_sfx("upgrade" if leveled_up else "sparkle")
	SignalBus.toast_message.emit("制作完成！获得「%s」(+%d 熟练度)" % [res_name, xp_gain])
	crafting_updated.emit()
	quests_updated.emit()

	return {
		"ok": true,
		"skill_id": skill_id,
		"blueprint_id": blueprint_id,
		"result_type": res_type,
		"result_id": res_id,
		"result_name": res_name,
		"xp_gained": xp_gain,
		"level": cur_lv,
		"leveled_up": leveled_up,
		"detail": detail,
	}


# ============================================================================
# 5. ⑨ Costume Wardrobe (Owned Always Active + Sets + Duplicate Shards)
# ============================================================================

func get_costume_piece_def(piece_id: String) -> Dictionary:
	if _costume_pieces_by_id.has(piece_id):
		return _costume_pieces_by_id[piece_id] as Dictionary
	return {}


func grant_costume_piece(piece_id: String) -> Dictionary:
	if piece_id.is_empty():
		return {"is_duplicate": false, "shards_added": 0, "leveled_up": false, "level": 1}

	var pdef: Dictionary = get_costume_piece_def(piece_id)
	var shards_per_level: int = maxi(1, int(pdef.get("shards_per_level", costumes_data.get("shards_per_level", 3))))
	var is_dup: bool = owned_costumes.has(piece_id)

	if not is_dup:
		owned_costumes[piece_id] = {
			"level": 1,
			"shards": 0,
			"count": 1,
		}
		_play_sfx("sparkle")
		costumes_updated.emit()
		quests_updated.emit()
		return {
			"piece_id": piece_id,
			"is_duplicate": false,
			"shards_added": 0,
			"leveled_up": false,
			"level": 1,
		}

	var entry: Dictionary = owned_costumes[piece_id] as Dictionary
	var lv: int = maxi(1, int(entry.get("level", 1)))
	var shards: int = int(entry.get("shards", 0)) + 1
	var cnt: int = int(entry.get("count", 1)) + 1
	var leveled_up: bool = false
	while shards >= shards_per_level:
		shards -= shards_per_level
		lv += 1
		leveled_up = true
	entry["level"] = lv
	entry["shards"] = shards
	entry["count"] = cnt
	owned_costumes[piece_id] = entry

	_play_sfx("upgrade" if leveled_up else "pop")
	costumes_updated.emit()
	return {
		"piece_id": piece_id,
		"is_duplicate": true,
		"shards_added": 1,
		"leveled_up": leveled_up,
		"level": lv,
	}


func equip_costume_piece(bunny_uid: String, piece_id: String) -> bool:
	if not GameManager.bunnies.has(bunny_uid):
		return false
	if piece_id.is_empty() or not owned_costumes.has(piece_id):
		return false

	var pdef: Dictionary = get_costume_piece_def(piece_id)
	var slot_raw: String = str(pdef.get("slot", "outfit")).to_lower()
	var field_name: String = "outfit_id"
	match slot_raw:
		"hat", "head", "hat_id":
			field_name = "hat_id"
		"outfit", "body", "clothes", "outfit_id":
			field_name = "outfit_id"
		"hand", "held", "accessory", "hand_id":
			field_name = "hand_id"
		"face", "glasses", "blush", "face_id":
			field_name = "face_id"
		_:
			field_name = "outfit_id"

	var bunny: Dictionary = GameManager.bunnies[bunny_uid] as Dictionary
	bunny[field_name] = piece_id
	GameManager.bunnies[bunny_uid] = bunny

	_play_sfx("pop")
	SignalBus.bunny_updated.emit(bunny_uid)
	costumes_updated.emit()
	return true


func get_completed_costume_sets() -> Array:
	var sets_v: Variant = costumes_data.get("sets", [])
	if not (sets_v is Array):
		return []
	var completed: Array = []
	for s_v in (sets_v as Array):
		if not (s_v is Dictionary):
			continue
		var sdict: Dictionary = s_v as Dictionary
		var pids_v: Variant = sdict.get("piece_ids", sdict.get("pieces", []))
		if not (pids_v is Array) or (pids_v as Array).is_empty():
			continue
		var all_owned: bool = true
		for pid_v in (pids_v as Array):
			if not owned_costumes.has(str(pid_v)):
				all_owned = false
				break
		if all_owned:
			completed.append(sdict)
	return completed


func get_total_costume_multiplier() -> float:
	var piece_bonus_sum: float = 0.0
	for pid_k in owned_costumes.keys():
		var pid: String = str(pid_k)
		var entry_v: Variant = owned_costumes[pid_k]
		if not (entry_v is Dictionary):
			continue
		var lv: int = maxi(1, int((entry_v as Dictionary).get("level", 1)))
		var pdef: Dictionary = get_costume_piece_def(pid)
		var base_raw: float = float(pdef.get("base_bonus_mult", pdef.get("bonus_mult", 0.04)))
		var base_b: float = (base_raw - 1.0) if base_raw >= 1.0 else base_raw
		var step_b: float = float(pdef.get("level_bonus_step", pdef.get("bonus_per_level", base_b * 0.5)))
		piece_bonus_sum += maxf(0.0, base_b) + float(lv - 1) * maxf(0.0, step_b)

	var set_bonus_sum: float = 0.0
	for s_v in get_completed_costume_sets():
		if s_v is Dictionary:
			var sdict: Dictionary = s_v as Dictionary
			var s_raw: float = float(sdict.get("set_bonus_mult", sdict.get("bonus_mult", 0.15)))
			var s_b: float = (s_raw - 1.0) if s_raw >= 1.0 else s_raw
			set_bonus_sum += maxf(0.0, s_b)

	return 1.0 + piece_bonus_sum + set_bonus_sum


# ============================================================================
# 6. ⑩+ Caravan Rotating Shop (CaravanShopRotation)
# ============================================================================

func buy_caravan_item(index: int) -> bool:
	if index < 0 or index >= caravan_items.size():
		return false
	if not (caravan_items[index] is Dictionary):
		return false
	var item: Dictionary = caravan_items[index] as Dictionary
	var stock: int = int(item.get("stock_left", 0))
	if stock <= 0:
		SignalBus.toast_message.emit("该商品已售罄，等待马车刷新吧！")
		_play_sfx("error")
		return false

	var cost_type: String = str(item.get("cost_type", "star_candy"))
	var cost_amount: float = float(item.get("cost_amount", 0))
	if not _spend_generic_cost(cost_type, cost_amount):
		return false

	item["stock_left"] = stock - 1
	caravan_items[index] = item

	var offer_id: String = str(item.get("offer_id", "caravan"))
	_grant_meta_rewards(item.get("reward", item.get("rewards", [])), "caravan:" + offer_id)
	StatTracker.increment("caravan_purchases", 1.0)
	add_season_xp(15)
	_play_sfx("coin")
	caravan_updated.emit()
	quests_updated.emit()
	return true


func refresh_caravan_shop(free_or_ad: bool = false) -> bool:
	if not free_or_ad and not ad_remover_owned:
		var refresh_cost: int = maxi(0, int(offers_data.get("caravan_refresh_cost", 20)))
		if refresh_cost > 0 and not EconomyManager.spend_currency("star_candy", refresh_cost):
			SignalBus.toast_message.emit("星星糖不足（刷新马车商店需要 %d 星星糖）" % refresh_cost)
			_play_sfx("error")
			return false
	_roll_caravan_rotation()
	_play_sfx("sparkle")
	caravan_updated.emit()
	return true


# ============================================================================
# 7. ⑫+ 22-Card Bunny Tarot + Enhanced Gachapon Rules + Bakery Pastries
# ============================================================================

func get_tarot_card_def(card_id: String) -> Dictionary:
	if _tarot_cards_by_id.has(card_id):
		return _tarot_cards_by_id[card_id] as Dictionary
	return {}


func get_completed_tarot_sets() -> Array:
	var sets_v: Variant = tarot_data.get("sets", [])
	if not (sets_v is Array):
		return []
	var completed: Array = []
	for s_v in (sets_v as Array):
		if not (s_v is Dictionary):
			continue
		var sdict: Dictionary = s_v as Dictionary
		var cids_v: Variant = sdict.get("card_ids", sdict.get("cards", []))
		if not (cids_v is Array) or (cids_v as Array).is_empty():
			continue
		var all_have: bool = true
		for cid_v in (cids_v as Array):
			if not owned_tarot.has(str(cid_v)):
				all_have = false
				break
		if all_have:
			completed.append(sdict)
	return completed


func draw_tarot_card(use_free_daily: bool = true) -> Dictionary:
	_check_daily_reset()
	var cards_v: Variant = tarot_data.get("cards", [])
	var cards_arr: Array = cards_v as Array if cards_v is Array else []
	if cards_arr.is_empty():
		return {"ok": false, "card": {}, "is_new": false, "blessing_text": "", "set_completed": ""}

	if use_free_daily:
		if daily_tarot_drawn_today:
			return {
				"ok": false,
				"card": {},
				"is_new": false,
				"blessing_text": "",
				"set_completed": "",
				"reason": "今日免费占卜已领取，可使用占卜券或星星糖继续占卜！",
			}
		daily_tarot_drawn_today = true
	else:
		var extra_cost: int = maxi(1, int(tarot_data.get("extra_draw_star_cost", DEFAULT_TAROT_EXTRA_COST)))
		if EconomyManager.can_afford_currency("divination_ticket", 1):
			EconomyManager.spend_currency("divination_ticket", 1)
		elif EconomyManager.can_afford_currency("star_candy", extra_cost):
			EconomyManager.spend_currency("star_candy", extra_cost)
		else:
			var reason_str: String = "占卜券或星星糖不足（需 1 张占卜券或 %d 星星糖）" % extra_cost
			SignalBus.toast_message.emit(reason_str)
			_play_sfx("error")
			return {
				"ok": false,
				"card": {},
				"is_new": false,
				"blessing_text": "",
				"set_completed": "",
				"reason": reason_str,
			}

	var before_set_ids: Dictionary = {}
	for bs_v in get_completed_tarot_sets():
		if bs_v is Dictionary:
			before_set_ids[str((bs_v as Dictionary).get("id", ""))] = true

	# Slight weighted favor toward unowned cards so completing 22 Arcana feels exciting
	var total_w: float = 0.0
	var weights: Array = []
	for c_v in cards_arr:
		var cdict: Dictionary = c_v as Dictionary
		var cid_w: String = str(cdict.get("id", ""))
		var w: float = 1.65 if not owned_tarot.has(cid_w) else 1.0
		weights.append(w)
		total_w += w

	var roll: float = _rng.randf() * total_w
	var acc: float = 0.0
	var picked: Dictionary = cards_arr[0] as Dictionary
	for i in range(cards_arr.size()):
		acc += float(weights[i])
		if roll <= acc:
			picked = cards_arr[i] as Dictionary
			break

	var picked_id: String = str(picked.get("id", ""))
	var is_new: bool = not owned_tarot.has(picked_id)
	owned_tarot[picked_id] = int(owned_tarot.get(picked_id, 0)) + 1

	var newly_completed_set: String = ""
	for as_v in get_completed_tarot_sets():
		if as_v is Dictionary:
			var asdict: Dictionary = as_v as Dictionary
			var sid: String = str(asdict.get("id", ""))
			if not before_set_ids.has(sid):
				newly_completed_set = str(asdict.get("name", sid))
				SignalBus.toast_message.emit("大阿卡纳共鸣！集齐「%s」套装！" % newly_completed_set)
				break

	var blessing_raw: Variant = picked.get("blessing_reward", picked.get("reward", {"type": "sweetness", "amount": 25}))
	var granted: Array = _grant_meta_rewards(blessing_raw, "tarot:" + picked_id)
	var blessing_text: String = str(picked.get("blessing_text", picked.get("blessing", "星光祝福照耀整座糖果屋！")))

	StatTracker.increment("tarot_drawn", 1.0)
	add_season_xp(25)
	_play_sfx("sparkle")
	tarot_updated.emit()
	quests_updated.emit()

	return {
		"ok": true,
		"card": picked.duplicate(true),
		"is_new": is_new,
		"blessing_text": blessing_text,
		"set_completed": newly_completed_set,
		"rewards": granted,
	}


func get_tarot_multiplier() -> float:
	var card_bonus_sum: float = 0.0
	for cid_k in owned_tarot.keys():
		var cid: String = str(cid_k)
		var cdef: Dictionary = get_tarot_card_def(cid)
		var c_raw: float = float(cdef.get("owned_bonus_mult", 0.02))
		var c_b: float = (c_raw - 1.0) if c_raw >= 1.0 else c_raw
		card_bonus_sum += maxf(0.0, c_b)

	var set_bonus_sum: float = 0.0
	for s_v in get_completed_tarot_sets():
		if s_v is Dictionary:
			var sdict: Dictionary = s_v as Dictionary
			var s_raw: float = float(sdict.get("set_bonus_mult", sdict.get("bonus_mult", 0.15)))
			var s_b: float = (s_raw - 1.0) if s_raw >= 1.0 else s_raw
			set_bonus_sum += maxf(0.0, s_b)

	return 1.0 + card_bonus_sum + set_bonus_sum


func get_gacha_odds_summary() -> Array:
	var pools_v: Variant = DataRegistry.gacha_data.get("pools", [])
	var pools: Array = pools_v as Array if pools_v is Array else []
	if pools.is_empty():
		return []

	var total_w: float = 0.0
	for p_v in pools:
		if p_v is Dictionary:
			total_w += maxf(0.1, float((p_v as Dictionary).get("weight", 1.0)))

	var summary: Array = []
	for p_v in pools:
		if not (p_v is Dictionary):
			continue
		var pdict: Dictionary = p_v as Dictionary
		var r_key: String = str(pdict.get("rarity", "common"))
		var w: float = maxf(0.1, float(pdict.get("weight", 1.0)))
		var pct: float = (w / maxf(0.1, total_w)) * 100.0
		var label_str: String = str(RARITY_LABELS.get(r_key.to_lower(), r_key.to_upper()))

		var sample_names: Array = []
		var items_v: Variant = pdict.get("items", [])
		if items_v is Array:
			for item_v in (items_v as Array):
				if sample_names.size() >= 3:
					break
				if item_v is Dictionary:
					var idict: Dictionary = item_v as Dictionary
					var item_n: String = str(idict.get("name", idict.get("id", "")))
					if not item_n.is_empty():
						sample_names.append(item_n)
				else:
					var cid: String = str(item_v)
					var cdef: Dictionary = DataRegistry.get_collectible_def(cid)
					sample_names.append(str(cdef.get("name", cid)))

		summary.append({
			"rarity": r_key,
			"label": label_str,
			"chance_pct": snappedf(pct, 0.1),
			"sample_names": sample_names,
		})
	return summary


func pull_enhanced_gacha(count: int = 1, no_duplicates: bool = false) -> Array:
	var pulls: int = clampi(count, 1, 10)
	var tickets_have: int = EconomyManager.get_currency("gacha_ticket")
	var tickets_used: int = mini(tickets_have, pulls)
	var rem_pulls: int = pulls - tickets_used
	var unit_star_cost: int = int(DataRegistry.get_economy_value("gacha_star_candy_cost", 100))
	var star_needed: int = rem_pulls * unit_star_cost

	if star_needed > 0 and not EconomyManager.can_afford_currency("star_candy", star_needed):
		SignalBus.toast_message.emit("盲盒券或星星糖不足（还需 %d 星星糖）" % star_needed)
		_play_sfx("error")
		return []

	if tickets_used > 0:
		EconomyManager.spend_currency("gacha_ticket", tickets_used)
	if star_needed > 0:
		EconomyManager.spend_currency("star_candy", star_needed)

	var pools_v: Variant = DataRegistry.gacha_data.get("pools", [])
	var pools: Array = pools_v as Array if pools_v is Array else []
	if pools.is_empty():
		return []

	var pity_threshold: int = maxi(1, int(DataRegistry.gacha_data.get("pity_threshold", 10)))
	var pity_min_rarity: String = str(DataRegistry.gacha_data.get("pity_min_rarity", "epic"))
	var hard_pity_pools: Array = _filter_pools_by_min_rank(pools, _rarity_rank(pity_min_rarity))
	var starter_force_pools: Array = _filter_pools_by_min_rank(pools, 2) # Rare+ for ForceSourceForRange
	var results: Array = []

	for _i in range(pulls):
		lifetime_gacha_pulls += 1
		GameManager.gacha_pity_counter += 1
		var rule_tag: String = "normal"
		var chosen_pool: Dictionary = {}

		# Rule 1: Hard Pity at threshold (10) -> Epic/Legendary
		if GameManager.gacha_pity_counter >= pity_threshold:
			chosen_pool = _roll_weighted_pool(hard_pity_pools, false)
			GameManager.gacha_pity_counter = 0
			rule_tag = "hard_pity"
		# Rule 2: ForceSourceForRange -> First 3 lifetime pulls guarantee Rare+
		elif lifetime_gacha_pulls <= 3 and not starter_force_pools.is_empty():
			chosen_pool = _roll_weighted_pool(starter_force_pools, false)
			rule_tag = "force_starter"
			if _rarity_rank(str(chosen_pool.get("rarity", "common"))) >= _rarity_rank(pity_min_rarity):
				GameManager.gacha_pity_counter = 0
		# Rule 3: Soft Pity boost after 7 pulls
		elif GameManager.gacha_pity_counter >= 7:
			chosen_pool = _roll_weighted_pool(pools, true)
			rule_tag = "soft_pity"
			if _rarity_rank(str(chosen_pool.get("rarity", "common"))) >= _rarity_rank(pity_min_rarity):
				GameManager.gacha_pity_counter = 0
		else:
			chosen_pool = _roll_weighted_pool(pools, false)
			if _rarity_rank(str(chosen_pool.get("rarity", "common"))) >= _rarity_rank(pity_min_rarity):
				GameManager.gacha_pity_counter = 0

		# Rule 4: Optional NoDuplicatesRule
		var item_spec: Dictionary = _pick_enhanced_gacha_item(chosen_pool, pools, no_duplicates)
		if item_spec.is_empty():
			continue

		var granted_arr: Array = _grant_meta_rewards([item_spec], "enhanced_gacha")
		var g_item: Dictionary = granted_arr[0] as Dictionary if not granted_arr.is_empty() and granted_arr[0] is Dictionary else {}
		var item_type: String = str(item_spec.get("type", "collectible"))
		var item_id: String = str(item_spec.get("id", ""))
		var cdef: Dictionary = DataRegistry.get_collectible_def(item_id) if item_type == "collectible" else {}
		var disp_name: String = str(item_spec.get("name", cdef.get("name", g_item.get("label", item_id))))

		results.append({
			"type": item_type,
			"id": item_id,
			"collectible_id": item_id if item_type == "collectible" else "",
			"name": disp_name,
			"amount": int(item_spec.get("amount", 1)),
			"rarity": str(cdef.get("rarity", chosen_pool.get("rarity", "common"))),
			"is_duplicate": bool(g_item.get("is_duplicate", false)),
			"level": int(g_item.get("level", 1)),
			"shards": int(g_item.get("shards", 0)),
			"label": str(g_item.get("label", disp_name)),
			"rule_tag": rule_tag,
			"rule_triggered": rule_tag,
			"no_duplicates": no_duplicates,
			"def": cdef,
		})

	StatTracker.increment("gacha_pulls", float(pulls))
	add_season_xp(pulls * 12)
	_play_sfx("sparkle")
	quests_updated.emit()
	return results


func grant_bakery_pastry(quality: String) -> Dictionary:
	var q: String = quality.strip_edges().to_lower()
	var pastry_name: String = "经典奶油马卡龙"
	var mac_qty: int = 1
	var sweet_qty: int = 25
	var star_qty: int = 5
	var decor_qty: int = 18
	var raw_rewards: Array = []
	var xp_gain: int = 15

	match q:
		"legendary", "ssr", "perfect":
			q = "legendary"
			pastry_name = "传说星光金箔马卡龙塔"
			mac_qty = 2
			sweet_qty = 90
			star_qty = 25
			decor_qty = 60
			raw_rewards = [
				{"type": "macaron", "amount": mac_qty},
				{"type": "sweetness", "amount": sweet_qty},
				{"type": "star_candy", "amount": star_qty},
				{"type": "decor_points", "amount": decor_qty},
			]
			xp_gain = 40
		"rare", "sr", "great":
			q = "rare"
			pastry_name = "稀有草莓流心马卡龙"
			mac_qty = 1
			sweet_qty = 50
			star_qty = 12
			decor_qty = 35
			raw_rewards = [
				{"type": "macaron", "amount": mac_qty},
				{"type": "sweetness", "amount": sweet_qty},
				{"type": "star_candy", "amount": star_qty},
				{"type": "decor_points", "amount": decor_qty},
			]
			xp_gain = 25
		_:
			q = "common"
			pastry_name = "经典奶油马卡龙"
			mac_qty = 1
			sweet_qty = 25
			star_qty = 5
			decor_qty = 18
			raw_rewards = [
				{"type": "macaron", "amount": mac_qty},
				{"type": "sweetness", "amount": sweet_qty},
				{"type": "star_candy", "amount": star_qty},
				{"type": "decor_points", "amount": decor_qty},
			]
			xp_gain = 15

	var granted: Array = RewardPipeline.grant(raw_rewards, "minigame:bakery_" + q)
	StatTracker.increment("minigames_played", 1.0)
	add_season_xp(xp_gain)
	_play_sfx("sparkle" if q == "legendary" else "coin")
	quests_updated.emit()

	var summary_s: String = "获得 🧁马卡龙 +%d · 💗甜度 +%d · ⭐星星糖 +%d！" % [mac_qty, sweet_qty, star_qty]
	return {
		"ok": true,
		"quality": q,
		"pastry_name": pastry_name,
		"macaron": mac_qty,
		"sweetness": sweet_qty,
		"star_candy": star_qty,
		"decor_points": decor_qty,
		"summary": summary_s,
		"message": summary_s,
		"rewards": granted,
	}


# ============================================================================
# 8. ⑭ Four-Season Pass + 7-Day Login + Festival Event Shop
# ============================================================================

func get_active_season_def() -> Dictionary:
	var seasons_v: Variant = seasons_data.get("seasons", [])
	if seasons_v is Array:
		for s_v in (seasons_v as Array):
			if s_v is Dictionary and str((s_v as Dictionary).get("id", "")) == active_season_id:
				return s_v as Dictionary
		if not (seasons_v as Array).is_empty() and (seasons_v as Array)[0] is Dictionary:
			return (seasons_v as Array)[0] as Dictionary
	return {}


func add_season_xp(amount: int) -> void:
	if amount <= 0:
		return
	season_xp += amount
	var sdef: Dictionary = get_active_season_def()
	var xp_per_lv: int = maxi(20, int(sdef.get("xp_per_tier", seasons_data.get("xp_per_level", 100))))
	var max_tier: int = _get_active_season_max_tier()
	season_level = clampi(1 + int(floor(float(season_xp) / float(xp_per_lv))), 1, max_tier)
	season_updated.emit()


func claim_season_tier(tier: int, is_premium: bool) -> bool:
	if tier < 1 or tier > season_level:
		return false
	if is_premium and not season_premium_unlocked:
		SignalBus.toast_message.emit("需先解锁豪华四季通行证才可领取专属奖励！")
		_play_sfx("error")
		return false

	var claimed_map: Dictionary = season_claimed_premium if is_premium else season_claimed_free
	var tier_key: String = str(tier)
	if bool(claimed_map.get(tier_key, false)) or bool(claimed_map.get(tier, false)):
		return false

	var tier_def: Dictionary = _find_active_season_tier_def(tier)
	if tier_def.is_empty():
		return false

	var raw_reward: Variant = null
	if is_premium:
		raw_reward = tier_def.get("premium_reward", tier_def.get("premium_rewards", tier_def.get("premium", [])))
	else:
		raw_reward = tier_def.get("free_reward", tier_def.get("free_rewards", tier_def.get("free", [])))

	claimed_map[tier_key] = true
	if is_premium:
		season_claimed_premium = claimed_map
	else:
		season_claimed_free = claimed_map
	_save_active_season_progress()

	var reward_list: Array = _normalize_reward_list(raw_reward)
	var gives_tokens: bool = false
	for r_v in reward_list:
		if r_v is Dictionary:
			var rt: String = str((r_v as Dictionary).get("type", ""))
			if rt == "festival_token" or rt == "festival_tokens":
				gives_tokens = true
				break
	if not gives_tokens:
		festival_tokens += 15

	_grant_meta_rewards(reward_list, "season_pass:" + active_season_id + ":" + tier_key)
	_play_sfx("unlock" if is_premium else "coin")
	season_updated.emit()
	quests_updated.emit()
	return true


func unlock_season_premium() -> bool:
	if season_premium_unlocked:
		return false
	var sdef: Dictionary = get_active_season_def()
	var cost_star: int = maxi(0, int(sdef.get("premium_cost_star_candy", seasons_data.get("premium_cost_star_candy", seasons_data.get("premium_star_candy_cost", 300)))))
	if cost_star > 0 and not EconomyManager.spend_currency("star_candy", cost_star):
		SignalBus.toast_message.emit("星星糖不足（解锁豪华通行证需要 %d 星星糖）" % cost_star)
		_play_sfx("error")
		return false

	season_premium_unlocked = true
	festival_tokens += 50
	add_season_xp(150)
	_play_sfx("unlock")
	SignalBus.toast_message.emit("已解锁豪华四季通行证！赠送 150 赛季经验与 50 节日代币！")
	season_updated.emit()
	return true


func switch_demo_season_pass(season_id: String) -> void:
	if season_id.is_empty():
		return
	var valid: bool = false
	var seasons_v: Variant = seasons_data.get("seasons", [])
	if seasons_v is Array:
		for s_v in (seasons_v as Array):
			if s_v is Dictionary and str((s_v as Dictionary).get("id", "")) == season_id:
				valid = true
				break
	if not valid:
		if season_id in ["spring_sakura", "summer_ice", "autumn_halloween", "winter_xmas"]:
			valid = true
	if not valid:
		return

	_save_active_season_progress()
	active_season_id = season_id
	_load_active_season_progress()
	var max_tier: int = _get_active_season_max_tier()
	season_level = clampi(season_level, 1, max_tier)
	_play_sfx("click")
	season_updated.emit()


func claim_login_day(day: int) -> bool:
	_check_daily_reset()
	if day < 1 or day > 7:
		return false
	if day > login_day_count:
		SignalBus.toast_message.emit("第 %d 天签到尚未解锁，明天再来吧！" % day)
		_play_sfx("error")
		return false
	var d_key: String = str(day)
	if bool(login_claimed_days.get(d_key, false)) or bool(login_claimed_days.get(day, false)):
		return false

	var login_list_v: Variant = seasons_data.get("login_rewards", seasons_data.get("login_7day", seasons_data.get("seven_day_login", [])))
	var login_list: Array = login_list_v as Array if login_list_v is Array else []
	var day_def: Dictionary = {}
	for item_v in login_list:
		if item_v is Dictionary and int((item_v as Dictionary).get("day", 0)) == day:
			day_def = item_v as Dictionary
			break
	if day_def.is_empty() and day - 1 < login_list.size() and login_list[day - 1] is Dictionary:
		day_def = login_list[day - 1] as Dictionary
	if day_def.is_empty():
		day_def = {"day": day, "rewards": [{"type": "star_candy", "amount": day * 15}]}

	login_claimed_days[d_key] = true
	var raw_rew: Variant = day_def.get("rewards", day_def.get("reward", []))
	_grant_meta_rewards(raw_rew, "login_7day:" + d_key)
	festival_tokens += 15
	add_season_xp(30)
	_play_sfx("unlock")
	SignalBus.toast_message.emit("第 %d 日签到成功！" % day)
	season_updated.emit()
	quests_updated.emit()
	return true


func buy_festival_item(item_id: String) -> bool:
	var found: Dictionary = _find_festival_shop_item(item_id)
	if found.is_empty():
		return false

	var limit: int = int(found.get("limit", found.get("max_purchases", found.get("stock", 99))))
	var bought: int = int(festival_shop_bought.get(item_id, 0))
	if limit > 0 and bought >= limit:
		SignalBus.toast_message.emit("该节日限定好物已达限购次数！")
		_play_sfx("error")
		return false

	var cost_tokens: int = maxi(0, int(found.get("cost_tokens", found.get("cost", found.get("price", 20)))))
	if festival_tokens < cost_tokens:
		SignalBus.toast_message.emit("节日代币不足（需要 %d 代币）" % cost_tokens)
		_play_sfx("error")
		return false

	festival_tokens -= cost_tokens
	festival_shop_bought[item_id] = bought + 1
	_grant_meta_rewards(found.get("reward", found.get("rewards", [])), "festival_shop:" + item_id)
	_play_sfx("coin")
	season_updated.emit()
	return true


# ============================================================================
# 9. ⑮ Commercialization Simulation (AbundanceJar / TimeWarp / Chained / AdRemover)
# ============================================================================

func get_abundance_jar_cap() -> BigNumber:
	var jar_cfg: Dictionary = _get_abundance_jar_cfg()
	var cps: BigNumber = EconomyManager.get_total_cps()
	var base_minutes: float = float(jar_cfg.get("base_cap_minutes", 90.0))
	var floor_bonus_mins: float = float(jar_cfg.get("floor_cap_bonus_minutes", 30.0))
	var econ_mult: float = maxf(0.5, float(jar_cfg.get("economy_mult", 1.5)))
	var chapter_scale: float = 1.0 + float(maxi(0, current_chapter - 1)) * 0.15
	var total_minutes: float = (base_minutes + float(maxi(0, GameManager.unlocked_floors - 1)) * floor_bonus_mins) * chapter_scale
	var cap: BigNumber = cps.mul_float(total_minutes * 60.0 * econ_mult)
	var min_cap: BigNumber = BigNumber.from_float(300.0 * (1.0 + float(maxi(0, GameManager.unlocked_floors - 1)) * 0.35) * chapter_scale)
	if cap.lt(min_cap):
		cap = min_cap
	return cap


func claim_abundance_jar(ad_double: bool = false) -> BigNumber:
	if abundance_jar_stored_gold.is_zero() and abundance_jar_fill_ratio <= 0.0:
		SignalBus.toast_message.emit("糖果聚宝罐还在蓄能中，稍后再来领取吧！")
		_play_sfx("error")
		return BigNumber.zero()

	var payout: BigNumber = abundance_jar_stored_gold.clone()
	if payout.is_zero():
		payout = get_abundance_jar_cap().mul_float(maxf(0.05, abundance_jar_fill_ratio))

	var jar_cfg: Dictionary = _get_abundance_jar_cfg()
	var ad_mult: float = maxf(1.5, float(jar_cfg.get("ad_bonus_mult", 2.0)))
	var doubled: bool = ad_remover_owned or ad_double
	if doubled:
		payout = payout.mul_float(ad_mult)

	RewardPipeline.grant([{"type": "gold", "amount": payout}], "abundance_jar")
	abundance_jar_stored_gold = BigNumber.zero()
	abundance_jar_fill_ratio = 0.0
	abundance_jar_claims += 1
	add_season_xp(25)

	if doubled:
		SignalBus.toast_message.emit("聚宝罐双倍开启！获得 %s 金币！" % payout.to_short_string())
	else:
		SignalBus.toast_message.emit("开启聚宝罐！获得 %s 金币！" % payout.to_short_string())

	_play_sfx("unlock")
	abundance_jar_updated.emit()
	quests_updated.emit()
	return payout


func buy_time_warp(pack_id: String) -> Dictionary:
	var packs_v: Variant = offers_data.get("time_warps", offers_data.get("time_warp_packs", []))
	var packs_arr: Array = packs_v as Array if packs_v is Array else []
	var pack: Dictionary = {}
	for p_v in packs_arr:
		if p_v is Dictionary and str((p_v as Dictionary).get("id", "")) == pack_id:
			pack = p_v as Dictionary
			break
	if pack.is_empty():
		return {"ok": false, "gold_gained": BigNumber.zero(), "hours": 0.0, "reason": "未找到该时光沙漏礼包"}

	var hours: float = maxf(0.5, float(pack.get("hours", 1.0)))
	var cost_star: int = maxi(0, int(pack.get("cost_star_candy", pack.get("cost", 30))))
	if cost_star > 0 and not EconomyManager.spend_currency("star_candy", cost_star):
		SignalBus.toast_message.emit("星星糖不足（需要 %d 星星糖）" % cost_star)
		_play_sfx("error")
		return {"ok": false, "gold_gained": BigNumber.zero(), "hours": hours, "reason": "星星糖不足"}

	var cps: BigNumber = EconomyManager.get_total_cps()
	var min_cps: BigNumber = BigNumber.from_float(5.0)
	if cps.lt(min_cps):
		cps = min_cps
	var gained: BigNumber = cps.mul_float(hours * 3600.0)
	RewardPipeline.grant([{"type": "gold", "amount": gained}], "time_warp:" + pack_id)
	add_season_xp(20)
	_play_sfx("sparkle")
	SignalBus.toast_message.emit("时光沙漏生效！瞬间获得 %s 小时收益 (%s 金币)！" % [str(hours), gained.to_short_string()])
	offers_updated.emit()

	return {
		"ok": true,
		"gold_gained": gained,
		"gold_display": gained.to_short_string(),
		"hours": hours,
		"reason": "",
	}


func claim_chained_offer_step(step_idx: int) -> bool:
	if step_idx != chained_offer_step:
		SignalBus.toast_message.emit("请按顺序领取连环礼盒的前置阶段哦！")
		_play_sfx("error")
		return false

	var steps_v: Variant = offers_data.get("chained_offers", offers_data.get("chained_offer_steps", []))
	var steps_arr: Array = steps_v as Array if steps_v is Array else []
	if step_idx < 0 or step_idx >= steps_arr.size():
		return false
	var step_def: Dictionary = steps_arr[step_idx] as Dictionary

	var cost_type: String = str(step_def.get("cost_type", "free"))
	var cost_amount: float = float(step_def.get("cost_amount", step_def.get("cost", 0)))
	if cost_type != "free" and cost_amount > 0.0:
		if not _spend_generic_cost(cost_type, cost_amount):
			return false

	_grant_meta_rewards(step_def.get("rewards", step_def.get("reward", [])), "chained_offer:" + str(step_idx))
	chained_offer_step += 1
	add_season_xp(30)
	_play_sfx("unlock")
	offers_updated.emit()
	quests_updated.emit()
	return true


func toggle_ad_remover_demo() -> bool:
	ad_remover_owned = not ad_remover_owned
	if ad_remover_owned:
		SignalBus.toast_message.emit("已开启免广告特权演示：聚宝罐双倍、温室催熟、马车刷新全部免费！")
		_play_sfx("sparkle")
	else:
		SignalBus.toast_message.emit("已关闭免广告特权演示")
		_play_sfx("click")
	offers_updated.emit()
	abundance_jar_updated.emit()
	farm_updated.emit()
	caravan_updated.emit()
	return ad_remover_owned


# ============================================================================
# 10. Global Meta Multiplier & Save Serialization
# ============================================================================

func get_meta_global_multiplier() -> float:
	# 1. Special candies multiplier
	var special_bonus: float = 0.0
	for sid_k in unlocked_special_candies.keys():
		if bool(unlocked_special_candies[sid_k]):
			var sdef: Dictionary = _special_candies_by_id.get(str(sid_k), {}) as Dictionary
			var b_raw: float = float(sdef.get("price_mult_bonus", sdef.get("bonus_mult", 0.08)))
			var b_val: float = (b_raw - 1.0) if b_raw >= 1.0 else b_raw
			special_bonus += maxf(0.0, b_val)
	var special_mult: float = 1.0 + special_bonus

	# 2. 22-Card Tarot multiplier (cards + 4 Arcana sets)
	var tarot_mult: float = get_tarot_multiplier()

	# 3. Dual crafting skill mastery multiplier
	var craft_bonus: float = 0.0
	for sk_id in ["tailoring", "woodworking"]:
		var lv: int = _get_crafting_skill_level(sk_id)
		var sdef: Dictionary = _find_crafting_skill_def(sk_id)
		var per_lv: float = float(sdef.get("bonus_per_level", 0.05))
		craft_bonus += float(maxi(0, lv - 1)) * maxf(0.0, per_lv)
	var craft_mult: float = 1.0 + craft_bonus

	# 4. Season pass aura multiplier
	var active_sdef: Dictionary = get_active_season_def()
	var prem_aura: float = float(active_sdef.get("aura_bonus_mult", 0.10))
	var season_aura: float = 1.0 + float(maxi(0, season_level - 1)) * 0.02 + (prem_aura if season_premium_unlocked else 0.0)

	return special_mult * tarot_mult * craft_mult * season_aura


func serialize() -> Dictionary:
	_save_active_season_progress()
	return {
		"current_chapter": current_chapter,
		"claimed_chapter_tasks": claimed_chapter_tasks.duplicate(true),
		"claimed_chapters": claimed_chapters.duplicate(true),
		"active_orders": active_orders.duplicate(true),
		"claimed_achievements": claimed_achievements.duplicate(true),
		"daily_date_key": _daily_date_key,
		"daily_points": _daily_points,
		"daily_claimed_goals": _daily_claimed_goals.duplicate(true),
		"daily_claimed_milestones": _daily_claimed_milestones.duplicate(true),
		"daily_stat_baselines": _daily_stat_baselines.duplicate(true),
		"unlocked_special_candies": unlocked_special_candies.duplicate(true),
		"active_trips": active_trips.duplicate(true),
		"postcards": postcards.duplicate(true),
		"farm_plots": farm_plots.duplicate(true),
		"crafting_skills": crafting_skills.duplicate(true),
		"owned_costumes": owned_costumes.duplicate(true),
		"caravan_items": caravan_items.duplicate(true),
		"caravan_refresh_left": caravan_refresh_left,
		"caravan_seen_ids": caravan_seen_ids.duplicate(true),
		"owned_tarot": owned_tarot.duplicate(true),
		"daily_tarot_drawn_today": daily_tarot_drawn_today,
		"lifetime_gacha_pulls": lifetime_gacha_pulls,
		"active_season_id": active_season_id,
		"season_xp": season_xp,
		"season_level": season_level,
		"season_premium_unlocked": season_premium_unlocked,
		"season_claimed_free": season_claimed_free.duplicate(true),
		"season_claimed_premium": season_claimed_premium.duplicate(true),
		"season_progress_by_id": _season_progress_by_id.duplicate(true),
		"festival_tokens": festival_tokens,
		"festival_shop_bought": festival_shop_bought.duplicate(true),
		"login_day_count": login_day_count,
		"login_claimed_days": login_claimed_days.duplicate(true),
		"last_login_date_key": _last_login_date_key,
		"abundance_jar_fill_ratio": abundance_jar_fill_ratio,
		"abundance_jar_stored_gold": abundance_jar_stored_gold.to_dict(),
		"abundance_jar_claims": abundance_jar_claims,
		"chained_offer_step": chained_offer_step,
		"ad_remover_owned": ad_remover_owned,
		"uid_counter": _uid_counter,
	}


func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		_ensure_starter_state()
		_emit_all_updates()
		return

	current_chapter = maxi(1, int(d.get("current_chapter", 1)))
	claimed_chapter_tasks = _copy_dict(d.get("claimed_chapter_tasks", {}))
	claimed_chapters = _copy_dict(d.get("claimed_chapters", {}))
	active_orders = _copy_array(d.get("active_orders", []))
	claimed_achievements = _copy_dict(d.get("claimed_achievements", {}))

	_daily_date_key = str(d.get("daily_date_key", _get_today_date_key()))
	_daily_points = maxi(0, int(d.get("daily_points", 0)))
	_daily_claimed_goals = _copy_dict(d.get("daily_claimed_goals", {}))
	_daily_claimed_milestones = _copy_dict(d.get("daily_claimed_milestones", {}))
	_daily_stat_baselines = _copy_dict(d.get("daily_stat_baselines", {}))

	unlocked_special_candies = _copy_dict(d.get("unlocked_special_candies", {}))
	active_trips = _copy_array(d.get("active_trips", []))
	postcards = _copy_array(d.get("postcards", []))

	farm_plots = _copy_array(d.get("farm_plots", []))
	var cs_v: Variant = d.get("crafting_skills", {})
	if cs_v is Dictionary and not (cs_v as Dictionary).is_empty():
		crafting_skills = (cs_v as Dictionary).duplicate(true)

	owned_costumes = _copy_dict(d.get("owned_costumes", {}))
	caravan_items = _copy_array(d.get("caravan_items", []))
	caravan_refresh_left = maxf(0.0, float(d.get("caravan_refresh_left", DEFAULT_CARAVAN_REFRESH_SEC)))
	caravan_seen_ids = _copy_array(d.get("caravan_seen_ids", []))

	owned_tarot = _copy_dict(d.get("owned_tarot", {}))
	daily_tarot_drawn_today = bool(d.get("daily_tarot_drawn_today", false))
	lifetime_gacha_pulls = maxi(0, int(d.get("lifetime_gacha_pulls", int(StatTracker.get_stat("gacha_pulls")))))

	active_season_id = str(d.get("active_season_id", _get_default_season_id()))
	season_xp = maxi(0, int(d.get("season_xp", 0)))
	season_level = maxi(1, int(d.get("season_level", 1)))
	season_premium_unlocked = bool(d.get("season_premium_unlocked", false))
	season_claimed_free = _copy_dict(d.get("season_claimed_free", {}))
	season_claimed_premium = _copy_dict(d.get("season_claimed_premium", {}))
	_season_progress_by_id = _copy_dict(d.get("season_progress_by_id", {}))
	festival_tokens = maxi(0, int(d.get("festival_tokens", 25)))
	festival_shop_bought = _copy_dict(d.get("festival_shop_bought", {}))
	login_day_count = clampi(int(d.get("login_day_count", 1)), 1, 7)
	login_claimed_days = _copy_dict(d.get("login_claimed_days", {}))
	_last_login_date_key = str(d.get("last_login_date_key", _get_today_date_key()))

	abundance_jar_fill_ratio = clampf(float(d.get("abundance_jar_fill_ratio", 0.0)), 0.0, 1.0)
	var jar_gold_v: Variant = d.get("abundance_jar_stored_gold", {})
	if jar_gold_v is Dictionary:
		abundance_jar_stored_gold = BigNumber.from_dict(jar_gold_v as Dictionary)
	else:
		abundance_jar_stored_gold = BigNumber.from_float(float(jar_gold_v))
	abundance_jar_claims = maxi(0, int(d.get("abundance_jar_claims", 0)))
	chained_offer_step = maxi(0, int(d.get("chained_offer_step", 0)))
	ad_remover_owned = bool(d.get("ad_remover_owned", false))
	_uid_counter = maxi(0, int(d.get("uid_counter", 0)))

	_ensure_starter_state()
	_check_daily_reset()
	_emit_all_updates()


# ============================================================================
# SignalBus Listeners
# ============================================================================

func _on_game_loaded() -> void:
	_ensure_starter_state()
	_check_daily_reset()
	_refresh_farm_plot_unlock_states()
	_emit_all_updates()


func _on_candy_produced(_station_uid: String, _candy_id: String, amount: BigNumber, _world_pos: Vector2) -> void:
	# 1. Fill Abundance Jar gently up to dynamic cap
	var cap: BigNumber = get_abundance_jar_cap()
	if not cap.is_zero():
		var jar_cfg: Dictionary = _get_abundance_jar_cfg()
		var fill_step: float = clampf(float(jar_cfg.get("fill_per_candy", 0.025)), 0.005, 0.25)
		var add_gold_bn: BigNumber = amount.mul_float(0.45) if amount != null else BigNumber.zero()
		var min_step: BigNumber = cap.mul_float(fill_step)
		if add_gold_bn.lt(min_step):
			add_gold_bn = min_step
		var updated: BigNumber = abundance_jar_stored_gold.add(add_gold_bn)
		if updated.gt(cap):
			updated = cap.clone()
		abundance_jar_stored_gold = updated
		var ratio_f: float = abundance_jar_stored_gold.div(cap).to_float()
		abundance_jar_fill_ratio = clampf(ratio_f, 0.0, 1.0)
		abundance_jar_updated.emit()

	# 2. Gentle Season XP trickle (every 3 candies produced -> +2 XP)
	_candy_season_xp_accum += 1
	if _candy_season_xp_accum >= 3:
		_candy_season_xp_accum = 0
		add_season_xp(2)

	# 3. Throttled quest refresh
	_mark_quests_dirty()


func _on_station_built(_station_uid: String, _station_id: String, _floor_index: int) -> void:
	add_season_xp(20)
	_mark_quests_dirty()


func _on_station_upgraded(_station_uid: String, _new_level: int) -> void:
	add_season_xp(3)
	_mark_quests_dirty()


func _on_floor_unlocked(_floor_index: int) -> void:
	add_season_xp(40)
	_refresh_farm_plot_unlock_states()
	farm_updated.emit()
	_mark_quests_dirty()


func _on_photo_taken(_photo_meta: Dictionary) -> void:
	add_season_xp(15)
	_mark_quests_dirty()


func _on_event_claimed(_event_id: String, _rewards: Array) -> void:
	add_season_xp(15)
	_mark_quests_dirty()


func _on_collectible_unlocked(_collectible_id: String, _is_duplicate: bool) -> void:
	_mark_quests_dirty()


func _on_bunny_updated(_bunny_uid: String) -> void:
	_mark_quests_dirty()


func _on_time_weather_changed(_hour: float, _is_night: bool, season_id: String, weather_id: String) -> void:
	if season_id != _last_observed_season or weather_id != _last_observed_weather:
		_last_observed_season = season_id
		_last_observed_weather = weather_id
		farm_updated.emit()


# ============================================================================
# Simulation Tickers
# ============================================================================

func _tick_orders(delta: float) -> void:
	var changed: bool = false
	for i in range(active_orders.size()):
		if not (active_orders[i] is Dictionary):
			continue
		var ord: Dictionary = active_orders[i] as Dictionary
		var tleft: float = float(ord.get("time_left", 0.0)) - delta
		if tleft <= 0.0:
			active_orders[i] = _generate_single_order()
			changed = true
		else:
			ord["time_left"] = tleft
	while active_orders.size() < MAX_ACTIVE_ORDERS:
		active_orders.append(_generate_single_order())
		changed = true
	if changed:
		orders_updated.emit()


func _tick_travel(delta: float) -> void:
	var any_finished: bool = false
	for t_v in active_trips:
		if not (t_v is Dictionary):
			continue
		var trip: Dictionary = t_v as Dictionary
		if bool(trip.get("finished", false)):
			continue
		var tleft: float = float(trip.get("time_left", 0.0)) - delta
		if tleft <= 0.0:
			trip["time_left"] = 0.0
			trip["finished"] = true
			any_finished = true
			SignalBus.toast_message.emit("%s 从「%s」带着明信片回来啦！" % [str(trip.get("bunny_name", "小兔")), str(trip.get("dest_name", "糖云岛"))])
		else:
			trip["time_left"] = tleft
	if any_finished:
		_play_sfx("event")
		travel_updated.emit()


func _tick_farm(delta: float) -> void:
	var any_ready: bool = false
	var w_mult: float = get_weather_growth_multiplier()
	for p_v in farm_plots:
		if not (p_v is Dictionary):
			continue
		var plot: Dictionary = p_v as Dictionary
		if str(plot.get("state", "")) != "seeded":
			continue
		var is_mine: bool = bool(plot.get("is_crystal_mine", false))
		var cid: String = str(plot.get("crop_id", ""))
		if not is_mine and is_crop_dormant_in_winter(cid):
			continue
		var rate: float = 1.0 if is_mine else w_mult
		var dur: float = maxf(1.0, float(plot.get("duration", 45.0)))
		var elap: float = float(plot.get("elapsed", 0.0)) + delta * rate
		if elap >= dur:
			plot["elapsed"] = dur
			plot["state"] = "ready"
			any_ready = true
		else:
			plot["elapsed"] = elap
	if any_ready:
		farm_updated.emit()


func _tick_caravan(delta: float) -> void:
	caravan_refresh_left -= delta
	if caravan_refresh_left <= 0.0:
		_roll_caravan_rotation()
		caravan_updated.emit()


# ============================================================================
# Internal Helpers
# ============================================================================

func _mark_quests_dirty() -> void:
	_quest_notify_dirty = true


func _emit_all_updates() -> void:
	quests_updated.emit()
	orders_updated.emit()
	farm_updated.emit()
	crafting_updated.emit()
	travel_updated.emit()
	special_candies_updated.emit()
	costumes_updated.emit()
	tarot_updated.emit()
	season_updated.emit()
	caravan_updated.emit()
	offers_updated.emit()
	abundance_jar_updated.emit()


func _check_daily_reset() -> void:
	var today: String = _get_today_date_key()
	if _daily_date_key != today:
		_daily_date_key = today
		_daily_points = 0
		_daily_claimed_goals.clear()
		_daily_claimed_milestones.clear()
		daily_tarot_drawn_today = false
		_snapshot_daily_baselines()
		if not _last_login_date_key.is_empty() and _last_login_date_key != today:
			login_day_count = clampi(login_day_count + 1, 1, 7)
		_last_login_date_key = today
		quests_updated.emit()
		tarot_updated.emit()
		season_updated.emit()


func _snapshot_daily_baselines() -> void:
	_daily_stat_baselines.clear()
	var goals_v: Variant = quests_data.get("daily_goals", [])
	if goals_v is Array:
		for g_v in (goals_v as Array):
			if g_v is Dictionary:
				var sk: String = str((g_v as Dictionary).get("stat_key", (g_v as Dictionary).get("condition_key", "")))
				if not sk.is_empty() and not CUMULATIVE_LIVE_STATE_KEYS.has(sk):
					_daily_stat_baselines[sk] = get_dynamic_number(sk)


func _get_daily_progress_for_stat(stat_key: String) -> float:
	if stat_key.is_empty():
		return 0.0
	if CUMULATIVE_LIVE_STATE_KEYS.has(stat_key):
		return get_dynamic_number(stat_key)
	var baseline: float = float(_daily_stat_baselines.get(stat_key, 0.0))
	return maxf(0.0, get_dynamic_number(stat_key) - baseline)


func _get_chapters_list() -> Array:
	var ch_v: Variant = quests_data.get("chapters", [])
	return ch_v as Array if ch_v is Array else []


func _find_chapter_def(ch_num: int) -> Dictionary:
	for c_v in _get_chapters_list():
		if c_v is Dictionary:
			var cd: Dictionary = c_v as Dictionary
			var n: int = int(cd.get("chapter", cd.get("id", 0)))
			if n == ch_num:
				return cd
	return {}


func _refill_orders_silent() -> void:
	while active_orders.size() < MAX_ACTIVE_ORDERS:
		active_orders.append(_generate_single_order())


func _generate_single_order() -> Dictionary:
	var guests_v: Variant = quests_data.get("special_order_guests", quests_data.get("order_guests", []))
	var guests: Array = guests_v as Array if guests_v is Array else []
	var guest_name: String = "奶泡小熊"
	var guest_emoji: String = "🐻"
	var dialogue_s: String = "想品尝糖果屋最新鲜的手工糖果！"
	var preferred_line: String = ""
	var mins: float = _rng.randf_range(4.0, 10.0)
	var decor_rew: int = _rng.randi_range(15, 35)
	var dur: float = _rng.randf_range(180.0, 360.0)

	if not guests.is_empty():
		var g_v: Variant = guests[_rng.randi_range(0, guests.size() - 1)]
		if g_v is Dictionary:
			var gd: Dictionary = g_v as Dictionary
			guest_name = str(gd.get("guest_name", gd.get("name", guest_name)))
			guest_emoji = str(gd.get("guest_emoji", gd.get("emoji", guest_emoji)))
			dialogue_s = str(gd.get("dialogue", dialogue_s))
			preferred_line = str(gd.get("preferred_line", ""))
			if gd.has("reward_cash_minutes"):
				mins = float(gd.get("reward_cash_minutes", mins))
			if gd.has("reward_decor"):
				decor_rew = int(gd.get("reward_decor", decor_rew))
			if gd.has("duration_sec"):
				dur = float(gd.get("duration_sec", dur))
	else:
		var fallback_guests: Array = [
			{"name": "奶泡小熊", "emoji": "🐻"},
			{"name": "草莓企鹅", "emoji": "🐧"},
			{"name": "焦糖柯基", "emoji": "🐶"},
			{"name": "薄荷小鹿", "emoji": "🦌"},
			{"name": "星尘猫头鹰", "emoji": "🦉"},
			{"name": "蜜桃刺猬", "emoji": "🦔"},
		]
		var fg: Dictionary = fallback_guests[_rng.randi_range(0, fallback_guests.size() - 1)] as Dictionary
		guest_name = str(fg["name"])
		guest_emoji = str(fg["emoji"])

	# Pick a candy from unlocked candies (preferring guest's preferred_line when available)
	var candy_id: String = "candy_base_hard_candy"
	var candy_name: String = "原味冰糖"
	var unlocked_keys: Array = GameManager.unlocked_candies.keys()
	if not unlocked_keys.is_empty():
		var matching_keys: Array = []
		if not preferred_line.is_empty():
			for uk_v in unlocked_keys:
				var uk_s: String = str(uk_v)
				var cdef_chk: Dictionary = DataRegistry.get_candy_def(uk_s)
				if str(cdef_chk.get("master_line", "")) == preferred_line:
					matching_keys.append(uk_s)
		var pick_pool: Array = matching_keys if not matching_keys.is_empty() else unlocked_keys
		candy_id = str(pick_pool[_rng.randi_range(0, pick_pool.size() - 1)])
		var cdef: Dictionary = DataRegistry.get_candy_def(candy_id)
		candy_name = str(cdef.get("name", candy_id))
	else:
		var cdef_fb: Dictionary = DataRegistry.get_candy_def(candy_id)
		if not cdef_fb.is_empty():
			candy_name = str(cdef_fb.get("name", candy_name))

	var count_needed: int = _rng.randi_range(2, 4) + mini(3, int(floor(float(current_chapter - 1) / 3.0)))
	return {
		"uid": _next_uid("ord"),
		"guest_name": guest_name,
		"guest_emoji": guest_emoji,
		"dialogue": dialogue_s,
		"candy_id": candy_id,
		"candy_name": candy_name,
		"count_needed": count_needed,
		"time_left": dur,
		"duration_sec": dur,
		"reward_cash_minutes": snappedf(mins, 0.5),
		"reward_decor": decor_rew,
		"completed": false,
	}


func _get_bunny_order_bonus() -> float:
	var bonus: float = 0.0
	for b_uid in GameManager.bunnies.keys():
		var b_v: Variant = GameManager.bunnies[b_uid]
		if not (b_v is Dictionary):
			continue
		var sk_v: Variant = (b_v as Dictionary).get("secondary_skills", [])
		if not (sk_v is Array):
			continue
		for sk in (sk_v as Array):
			if sk is Dictionary:
				var sd: Dictionary = sk as Dictionary
				var sid: String = str(sd.get("id", ""))
				var stype: String = str(sd.get("type", ""))
				if sid in ["order_bonus", "special_order", "guest_order"] or stype in ["order_bonus", "special_order", "guest_order"]:
					bonus += float(sd.get("bonus_value", sd.get("value", 0.15)))
	return bonus


func _is_bunny_traveling(bunny_uid: String) -> bool:
	for t_v in active_trips:
		if t_v is Dictionary and str((t_v as Dictionary).get("bunny_uid", "")) == bunny_uid:
			return true
	return false


func _init_farm_plots_from_data() -> void:
	farm_plots.clear()
	var plots_v: Variant = farm_data.get("plots", [])
	if plots_v is Array:
		for p_v in (plots_v as Array):
			if not (p_v is Dictionary):
				continue
			var pd: Dictionary = p_v as Dictionary
			var pid: String = str(pd.get("plot_id", pd.get("id", "")))
			if pid.is_empty():
				continue
			farm_plots.append({
				"plot_id": pid,
				"name": str(pd.get("name", pid)),
				"state": str(pd.get("initial_state", "locked")),
				"crop_id": "",
				"elapsed": 0.0,
				"duration": 0.0,
				"is_crystal_mine": bool(pd.get("is_crystal_mine", false)),
			})
	_refresh_farm_plot_unlock_states()


func _refresh_farm_plot_unlock_states() -> void:
	var prev_unlocked: bool = true
	for i in range(farm_plots.size()):
		if not (farm_plots[i] is Dictionary):
			continue
		var plot: Dictionary = farm_plots[i] as Dictionary
		var pid: String = str(plot.get("plot_id", ""))
		var st_str: String = str(plot.get("state", "locked"))
		var pdef: Dictionary = _plot_defs_by_id.get(pid, {}) as Dictionary
		var req_floor: int = int(pdef.get("unlock_floor", 1))

		if st_str == "locked" and (GameManager.unlocked_floors >= req_floor or (prev_unlocked and req_floor <= 1)):
			plot["state"] = "unlockable"
			st_str = "unlockable"

		prev_unlocked = (st_str != "locked" and st_str != "unlockable")


func _find_farm_plot(plot_id: String) -> Dictionary:
	for p_v in farm_plots:
		if p_v is Dictionary and str((p_v as Dictionary).get("plot_id", "")) == plot_id:
			return p_v as Dictionary
	return {}


func _find_crafting_skill_def(skill_id: String) -> Dictionary:
	var cs_v: Variant = farm_data.get("crafting_skills", [])
	if cs_v is Array:
		for s_v in (cs_v as Array):
			if s_v is Dictionary and str((s_v as Dictionary).get("id", "")) == skill_id:
				return s_v as Dictionary
	elif cs_v is Dictionary and (cs_v as Dictionary).has(skill_id):
		var val: Variant = (cs_v as Dictionary)[skill_id]
		if val is Dictionary:
			return val as Dictionary
	return {}


func _find_blueprint_def(skill_def: Dictionary, blueprint_id: String) -> Dictionary:
	var bps_v: Variant = skill_def.get("blueprints", [])
	if bps_v is Array:
		for bp_v in (bps_v as Array):
			if bp_v is Dictionary and str((bp_v as Dictionary).get("id", "")) == blueprint_id:
				return bp_v as Dictionary
	return {}


func _get_or_init_crafting_skill_state(skill_id: String) -> Dictionary:
	if not crafting_skills.has(skill_id) or not (crafting_skills[skill_id] is Dictionary):
		crafting_skills[skill_id] = {"level": 1, "xp": 0}
	return crafting_skills[skill_id] as Dictionary


func _get_crafting_skill_level(skill_id: String) -> int:
	var st: Dictionary = _get_or_init_crafting_skill_state(skill_id)
	return maxi(1, int(st.get("level", 1)))


func _get_caravan_shop_cfg() -> Dictionary:
	var cs_v: Variant = offers_data.get("caravan_shop", {})
	if cs_v is Dictionary:
		return cs_v as Dictionary
	return {}


func _get_caravan_refresh_seconds() -> float:
	var cs_cfg: Dictionary = _get_caravan_shop_cfg()
	if cs_cfg.has("refresh_seconds"):
		return maxf(60.0, float(cs_cfg.get("refresh_seconds", DEFAULT_CARAVAN_REFRESH_SEC)))
	return maxf(60.0, float(offers_data.get("caravan_refresh_seconds", DEFAULT_CARAVAN_REFRESH_SEC)))


func _get_abundance_jar_cfg() -> Dictionary:
	var j_v: Variant = offers_data.get("abundance_jar", {})
	if j_v is Dictionary:
		return j_v as Dictionary
	return {}


func _find_festival_shop_item(item_id: String) -> Dictionary:
	# 1. Active season's festival_shop
	var active_sdef: Dictionary = get_active_season_def()
	var active_shop_v: Variant = active_sdef.get("festival_shop", [])
	if active_shop_v is Array:
		for item_v in (active_shop_v as Array):
			if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == item_id:
				return item_v as Dictionary
	# 2. Any season's festival_shop
	var seasons_v: Variant = seasons_data.get("seasons", [])
	if seasons_v is Array:
		for s_v in (seasons_v as Array):
			if s_v is Dictionary:
				var fshop_v: Variant = (s_v as Dictionary).get("festival_shop", [])
				if fshop_v is Array:
					for item_v in (fshop_v as Array):
						if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == item_id:
							return item_v as Dictionary
	# 3. Top-level fallback
	var top_shop_v: Variant = seasons_data.get("festival_shop", seasons_data.get("event_shop", []))
	if top_shop_v is Array:
		for item_v in (top_shop_v as Array):
			if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == item_id:
				return item_v as Dictionary
	return {}


func _roll_caravan_rotation() -> void:
	var cs_cfg: Dictionary = _get_caravan_shop_cfg()
	var pool_v: Variant = cs_cfg.get("pool", offers_data.get("caravan_pool", offers_data.get("caravan_offers", [])))
	var pool: Array = pool_v as Array if pool_v is Array else []
	var slots: int = maxi(1, int(cs_cfg.get("slots_count", offers_data.get("caravan_slots", DEFAULT_CARAVAN_SLOTS))))
	caravan_items.clear()

	if pool.is_empty():
		caravan_refresh_left = _get_caravan_refresh_seconds()
		return

	var candidates: Array = []
	for item_v in pool:
		if not (item_v is Dictionary):
			continue
		var idict: Dictionary = item_v as Dictionary
		var oid: String = str(idict.get("offer_id", idict.get("id", "")))
		var exclude_seen: bool = bool(idict.get("exclude_if_seen", false))
		if exclude_seen and caravan_seen_ids.has(oid):
			continue
		candidates.append(idict)

	if candidates.size() < mini(slots, pool.size()):
		# Reset seen history gently when pool becomes exhausted
		caravan_seen_ids.clear()
		candidates = []
		for item_v in pool:
			if item_v is Dictionary:
				candidates.append(item_v as Dictionary)

	var picked_ids: Array = []
	while caravan_items.size() < slots and not candidates.is_empty():
		var total_w: float = 0.0
		for c_v in candidates:
			total_w += maxf(0.1, float((c_v as Dictionary).get("weight", 10.0)))
		var roll: float = _rng.randf() * total_w
		var acc: float = 0.0
		var chosen_idx: int = candidates.size() - 1
		for i in range(candidates.size()):
			acc += maxf(0.1, float((candidates[i] as Dictionary).get("weight", 10.0)))
			if roll <= acc:
				chosen_idx = i
				break
		var chosen: Dictionary = candidates[chosen_idx] as Dictionary
		candidates.remove_at(chosen_idx)

		var oid: String = str(chosen.get("offer_id", chosen.get("id", _next_uid("car"))))
		var max_stock: int = maxi(1, int(chosen.get("sales_cap", chosen.get("max_stock", 1))))
		caravan_items.append({
			"offer_id": oid,
			"name": str(chosen.get("name", oid)),
			"reward": chosen.get("reward", chosen.get("rewards", {})),
			"cost_type": str(chosen.get("cost_type", "star_candy")),
			"cost_amount": int(chosen.get("cost_amount", chosen.get("cost", 20))),
			"stock_left": max_stock,
			"max_stock": max_stock,
			"tag": str(chosen.get("tag", "")),
			"desc": str(chosen.get("desc", "")),
		})
		picked_ids.append(oid)

	for pid_v in picked_ids:
		var pid_s: String = str(pid_v)
		if not caravan_seen_ids.has(pid_s):
			caravan_seen_ids.append(pid_s)
	while caravan_seen_ids.size() > MAX_CARAVAN_SEEN:
		caravan_seen_ids.remove_at(0)

	caravan_refresh_left = _get_caravan_refresh_seconds()


func _rarity_rank(rarity_str: String) -> int:
	return int(RARITY_RANKS.get(rarity_str.to_lower(), 1))


func _filter_pools_by_min_rank(pools: Array, min_rank: int) -> Array:
	var out: Array = []
	for p_v in pools:
		if p_v is Dictionary and _rarity_rank(str((p_v as Dictionary).get("rarity", "common"))) >= min_rank:
			out.append(p_v)
	return out if not out.is_empty() else pools


func _roll_weighted_pool(pools: Array, soft_pity_boost: bool) -> Dictionary:
	var total_w: float = 0.0
	var eff_weights: Array = []
	for p_v in pools:
		var pdict: Dictionary = p_v as Dictionary
		var w: float = maxf(0.1, float(pdict.get("weight", 1.0)))
		if soft_pity_boost:
			var r_rank: int = _rarity_rank(str(pdict.get("rarity", "common")))
			if r_rank == 3:
				w *= 2.5
			elif r_rank >= 4:
				w *= 3.0
		eff_weights.append(w)
		total_w += w

	var roll: float = _rng.randf() * total_w
	var acc: float = 0.0
	for i in range(pools.size()):
		acc += float(eff_weights[i])
		if roll <= acc:
			return pools[i] as Dictionary
	return pools[pools.size() - 1] as Dictionary


func _pick_enhanced_gacha_item(pool: Dictionary, all_pools: Array, no_duplicates: bool) -> Dictionary:
	var items_v: Variant = pool.get("items", [])
	var items: Array = items_v as Array if items_v is Array else []
	if items.is_empty():
		return {}

	if no_duplicates:
		var unowned: Array = _filter_unowned_gacha_items(items)
		if not unowned.is_empty():
			return _normalize_gacha_item_spec(unowned[_rng.randi_range(0, unowned.size() - 1)])
		# Try any unowned item across all pools before falling back
		var global_unowned: Array = []
		for p_v in all_pools:
			if p_v is Dictionary:
				var p_items_v: Variant = (p_v as Dictionary).get("items", [])
				if p_items_v is Array:
					for u_v in _filter_unowned_gacha_items(p_items_v as Array):
						global_unowned.append(u_v)
		if not global_unowned.is_empty():
			return _normalize_gacha_item_spec(global_unowned[_rng.randi_range(0, global_unowned.size() - 1)])

	return _normalize_gacha_item_spec(items[_rng.randi_range(0, items.size() - 1)])


func _filter_unowned_gacha_items(items: Array) -> Array:
	var out: Array = []
	for item_v in items:
		var spec: Dictionary = _normalize_gacha_item_spec(item_v)
		var itype: String = str(spec.get("type", "collectible"))
		var iid: String = str(spec.get("id", ""))
		if itype == "collectible":
			if not GameManager.owned_collectibles.has(iid):
				out.append(item_v)
		elif itype == "costume" or itype == "costume_piece":
			if not owned_costumes.has(iid):
				out.append(item_v)
		elif itype == "furniture":
			if int(GameManager.owned_furniture.get(iid, 0)) <= 0:
				out.append(item_v)
		else:
			out.append(item_v)
	return out


func _normalize_gacha_item_spec(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		var cdict: Dictionary = (raw as Dictionary).duplicate(true)
		if not cdict.has("type"):
			cdict["type"] = "collectible"
		if not cdict.has("amount"):
			cdict["amount"] = 1
		return cdict
	return {"type": "collectible", "id": str(raw), "amount": 1}


func _get_default_season_id() -> String:
	var seasons_v: Variant = seasons_data.get("seasons", [])
	if seasons_v is Array and not (seasons_v as Array).is_empty():
		var first_v: Variant = (seasons_v as Array)[0]
		if first_v is Dictionary:
			var sid: String = str((first_v as Dictionary).get("id", ""))
			if not sid.is_empty():
				return sid
	return "spring_sakura"


func _get_active_season_max_tier() -> int:
	var sdef: Dictionary = get_active_season_def()
	var tiers_v: Variant = sdef.get("tiers", sdef.get("levels", []))
	if tiers_v is Array and not (tiers_v as Array).is_empty():
		return (tiers_v as Array).size()
	return 10


func _find_active_season_tier_def(tier: int) -> Dictionary:
	var sdef: Dictionary = get_active_season_def()
	var tiers_v: Variant = sdef.get("tiers", sdef.get("levels", []))
	if tiers_v is Array:
		var tiers_arr: Array = tiers_v as Array
		for t_v in tiers_arr:
			if t_v is Dictionary and int((t_v as Dictionary).get("tier", (t_v as Dictionary).get("level", 0))) == tier:
				return t_v as Dictionary
		if tier >= 1 and tier <= tiers_arr.size() and tiers_arr[tier - 1] is Dictionary:
			return tiers_arr[tier - 1] as Dictionary
	return {}


func _save_active_season_progress() -> void:
	if active_season_id.is_empty():
		return
	_season_progress_by_id[active_season_id] = {
		"claimed_free": season_claimed_free.duplicate(true),
		"claimed_premium": season_claimed_premium.duplicate(true),
	}


func _load_active_season_progress() -> void:
	if _season_progress_by_id.has(active_season_id) and _season_progress_by_id[active_season_id] is Dictionary:
		var prog: Dictionary = _season_progress_by_id[active_season_id] as Dictionary
		season_claimed_free = _copy_dict(prog.get("claimed_free", {}))
		season_claimed_premium = _copy_dict(prog.get("claimed_premium", {}))
	else:
		season_claimed_free = {}
		season_claimed_premium = {}


func _spend_generic_cost(cost_type: String, cost_amount: float) -> bool:
	if cost_type.is_empty() or cost_type == "free" or cost_amount <= 0.0:
		return true
	if cost_type == "gold":
		var bn: BigNumber = BigNumber.from_float(cost_amount)
		if not EconomyManager.spend_gold(bn):
			SignalBus.toast_message.emit("金币不足（需要 %s）" % bn.to_short_string())
			_play_sfx("error")
			return false
		return true
	if cost_type == "festival_token" or cost_type == "festival_tokens":
		var need_t: int = int(round(cost_amount))
		if festival_tokens < need_t:
			SignalBus.toast_message.emit("节日代币不足（需要 %d）" % need_t)
			_play_sfx("error")
			return false
		festival_tokens -= need_t
		season_updated.emit()
		return true
	var need_i: int = int(round(cost_amount))
	if not EconomyManager.spend_currency(cost_type, need_i):
		var lbl: String = str(RewardPipeline.CURRENCY_LABELS.get(cost_type, cost_type))
		SignalBus.toast_message.emit("%s不足（需要 %d）" % [lbl, need_i])
		_play_sfx("error")
		return false
	return true


func _normalize_reward_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if not d.is_empty():
			out.append(d.duplicate(true))
	elif raw is Array:
		for item_v in (raw as Array):
			if item_v is Dictionary and not (item_v as Dictionary).is_empty():
				out.append((item_v as Dictionary).duplicate(true))
	return out


func _grant_meta_rewards(raw: Variant, source: String) -> Array:
	var items: Array = _normalize_reward_list(raw)
	if items.is_empty():
		return []

	var pipeline_items: Array = []
	var granted: Array = []

	for item_v in items:
		var item: Dictionary = (item_v as Dictionary).duplicate(true)
		var rtype: String = str(item.get("type", ""))
		var rid: String = str(item.get("id", ""))
		var amt_v: Variant = item.get("amount", item.get("qty", item.get("count", item.get("value", 1))))

		match rtype:
			"costume", "costume_piece":
				if not rid.is_empty():
					var cres: Dictionary = grant_costume_piece(rid)
					var pdef: Dictionary = get_costume_piece_def(rid)
					var pname: String = str(pdef.get("name", rid))
					granted.append({
						"type": "costume",
						"id": rid,
						"is_duplicate": bool(cres.get("is_duplicate", false)),
						"level": int(cres.get("level", 1)),
						"label": "装扮：%s" % pname,
					})
			"festival_token", "festival_tokens":
				var t_amt: int = maxi(1, int(round(float(amt_v))))
				festival_tokens += t_amt
				season_updated.emit()
				granted.append({
					"type": "festival_tokens",
					"id": "festival_tokens",
					"amount": t_amt,
					"label": "+%d 节日代币" % t_amt,
				})
			"season_xp":
				var xp_amt: int = maxi(1, int(round(float(amt_v))))
				add_season_xp(xp_amt)
				granted.append({
					"type": "season_xp",
					"id": "season_xp",
					"amount": xp_amt,
					"label": "+%d 赛季经验" % xp_amt,
				})
			"sugar", "cocoa", "fruit", "mint_petal":
				pipeline_items.append({
					"type": "ingredient",
					"id": rtype,
					"amount": maxi(1, int(round(float(amt_v)))),
				})
			"gold_minutes":
				var mins_f: float = maxf(0.5, float(amt_v))
				pipeline_items.append({
					"type": "gold_hours",
					"amount": mins_f / 60.0,
				})
			_:
				if not item.has("amount"):
					item["amount"] = amt_v
				pipeline_items.append(item)

	if not pipeline_items.is_empty():
		var pipe_res: Array = RewardPipeline.grant(pipeline_items, source)
		for g_v in pipe_res:
			granted.append(g_v)

	return granted


func _parse_ingredient_costs(def: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var raw_v: Variant = def.get("cost_ingredients", def.get("ingredients", def.get("recipe_ingredients", {})))
	if raw_v is Dictionary:
		var rdict: Dictionary = raw_v as Dictionary
		for k in rdict.keys():
			var qty: int = int(rdict[k])
			if qty > 0:
				out[str(k)] = qty
	elif raw_v is Array:
		for item_v in (raw_v as Array):
			if item_v is Dictionary:
				var idict: Dictionary = item_v as Dictionary
				var iid: String = str(idict.get("id", ""))
				var qty: int = int(idict.get("amount", idict.get("qty", 0)))
				if not iid.is_empty() and qty > 0:
					out[iid] = qty
	return out


func _get_crystal_cost(def: Dictionary) -> int:
	return maxi(0, int(def.get("cost_sugar_crystal", def.get("sugar_crystal_cost", def.get("crystal_cost", 0)))))


func _ingredient_cn(ing_id: String) -> String:
	return str(INGREDIENT_CN.get(ing_id, ing_id))


func _rebuild_indexes() -> void:
	_special_candies_by_id.clear()
	_destinations_by_id.clear()
	_crops_by_id.clear()
	_plot_defs_by_id.clear()
	_costume_pieces_by_id.clear()
	_tarot_cards_by_id.clear()

	var sc_v: Variant = travel_data.get("special_candies", [])
	if sc_v is Array:
		for item_v in (sc_v as Array):
			if item_v is Dictionary:
				var sid: String = str((item_v as Dictionary).get("id", ""))
				if not sid.is_empty():
					_special_candies_by_id[sid] = item_v as Dictionary

	var dest_v: Variant = travel_data.get("destinations", [])
	if dest_v is Array:
		for item_v in (dest_v as Array):
			if item_v is Dictionary:
				var did: String = str((item_v as Dictionary).get("id", ""))
				if not did.is_empty():
					_destinations_by_id[did] = item_v as Dictionary

	var crops_v: Variant = farm_data.get("crops", [])
	if crops_v is Array:
		for item_v in (crops_v as Array):
			if item_v is Dictionary:
				var cd: Dictionary = item_v as Dictionary
				var cid: String = str(cd.get("crop_id", cd.get("id", "")))
				if not cid.is_empty():
					_crops_by_id[cid] = cd

	var plots_v: Variant = farm_data.get("plots", [])
	if plots_v is Array:
		for item_v in (plots_v as Array):
			if item_v is Dictionary:
				var pd: Dictionary = item_v as Dictionary
				var pid: String = str(pd.get("plot_id", pd.get("id", "")))
				if not pid.is_empty():
					_plot_defs_by_id[pid] = pd

	var pieces_v: Variant = costumes_data.get("pieces", costumes_data.get("items", []))
	if pieces_v is Array:
		for item_v in (pieces_v as Array):
			if item_v is Dictionary:
				var pid: String = str((item_v as Dictionary).get("id", ""))
				if not pid.is_empty():
					_costume_pieces_by_id[pid] = item_v as Dictionary

	var cards_v: Variant = tarot_data.get("cards", [])
	if cards_v is Array:
		for item_v in (cards_v as Array):
			if item_v is Dictionary:
				var cid: String = str((item_v as Dictionary).get("id", ""))
				if not cid.is_empty():
					_tarot_cards_by_id[cid] = item_v as Dictionary


func _load_json_dict(file_name: String) -> Dictionary:
	var full_path: String = DATA_DIR + file_name
	if not FileAccess.file_exists(full_path):
		return {}
	var file: FileAccess = FileAccess.open(full_path, FileAccess.READ)
	if file == null:
		push_warning("MetaSystemsManager: failed to open %s" % full_path)
		return {}
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("MetaSystemsManager: root of %s is not a Dictionary" % full_path)
	return {}


func _merge_missing_defaults(loaded: Dictionary, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	for k in loaded.keys():
		out[k] = loaded[k]
	return out


func _copy_dict(v: Variant) -> Dictionary:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return {}


func _copy_array(v: Variant) -> Array:
	if v is Array:
		return (v as Array).duplicate(true)
	return []


func _next_uid(prefix: String) -> String:
	_uid_counter += 1
	return "%s_%d" % [prefix, _uid_counter]


func _get_today_date_key() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


func _play_sfx(sfx_name: String) -> void:
	if is_node_ready() and AudioManager != null:
		AudioManager.play_sfx(sfx_name)


# ============================================================================
# Resilient Fallback Defaults (used only when any JSON file or key is absent)
# ============================================================================

func _default_quests_data() -> Dictionary:
	return {
		"chapters": [
			{
				"chapter": 1,
				"title": "第1章 · 奶油糖果屋开业",
				"tasks": [
					{"id": "ch1_t1", "desc": "制作 5 颗糖果", "stat_key": "candies_produced", "target": 5, "nav_panel": "tower", "rewards": [{"type": "star_candy", "amount": 20}]},
					{"id": "ch1_t2", "desc": "升级任意工作站 3 次", "stat_key": "station_upgrades", "target": 3, "nav_panel": "tower", "rewards": [{"type": "decor_points", "amount": 40}]},
					{"id": "ch1_t3", "desc": "完成 1 笔兔兔特别订单", "stat_key": "orders_completed", "target": 1, "nav_panel": "quests", "rewards": [{"type": "sweetness", "amount": 25}]},
				],
				"chapter_reward": [{"type": "star_candy", "amount": 50}, {"type": "gacha_ticket", "amount": 1}],
			},
			{
				"chapter": 2,
				"title": "第2章 · 糖果园与旅行手信",
				"tasks": [
					{"id": "ch2_t1", "desc": "收获糖果园作物 2 次", "stat_key": "farm_harvested", "target": 2, "nav_panel": "farm", "rewards": [{"type": "sugar_crystal", "amount": 3}]},
					{"id": "ch2_t2", "desc": "研发 1 款特别糖果", "stat_key": "special_candies_crafted", "target": 1, "nav_panel": "farm", "rewards": [{"type": "star_candy", "amount": 30}]},
					{"id": "ch2_t3", "desc": "完成 1 次糖云岛旅行", "stat_key": "travels_completed", "target": 1, "nav_panel": "farm", "rewards": [{"type": "divination_ticket", "amount": 1}]},
				],
				"chapter_reward": [{"type": "star_candy", "amount": 80}, {"type": "macaron", "amount": 1}],
			},
		],
		"special_order_guests": [
			{"guest_name": "奶泡小熊", "guest_emoji": "🐻", "dialogue": "想买几颗热乎乎的冰糖！", "reward_cash_minutes": 18.0, "reward_decor": 40, "duration_sec": 600.0},
			{"guest_name": "草莓企鹅", "guest_emoji": "🐧", "dialogue": "想要软糯的水果冻！", "reward_cash_minutes": 24.0, "reward_decor": 50, "duration_sec": 720.0},
			{"guest_name": "焦糖柯基", "guest_emoji": "🐶", "dialogue": "来几块丝滑生巧吧！", "reward_cash_minutes": 20.0, "reward_decor": 45, "duration_sec": 660.0},
		],
		"daily_goals": [
			{"id": "dg_produce", "desc": "今日累计制作 20 颗糖果", "stat_key": "candies_produced", "target": 20, "activity_points": 20, "rewards": [{"type": "star_candy", "amount": 15}]},
			{"id": "dg_upgrade", "desc": "升级任意工坊 5 次", "stat_key": "station_upgrades", "target": 5, "activity_points": 20, "rewards": [{"type": "decor_points", "amount": 30}]},
			{"id": "dg_order", "desc": "完成 2 笔兔兔特约订单", "stat_key": "orders_completed", "target": 2, "activity_points": 20, "rewards": [{"type": "star_candy", "amount": 20}]},
			{"id": "dg_farm", "desc": "在糖果园收获 2 次作物", "stat_key": "farm_harvested", "target": 2, "activity_points": 20, "rewards": [{"type": "sugar_crystal", "amount": 3}]},
			{"id": "dg_play", "desc": "游玩 1 次小游戏或抽取塔罗", "stat_key": "minigames_played", "target": 1, "activity_points": 20, "rewards": [{"type": "arcade_ticket", "amount": 1}]},
		],
		"daily_milestones": [
			{"id": "dm_20", "title": "晨光糖果袋", "points": 20, "rewards": [{"type": "star_candy", "amount": 20}]},
			{"id": "dm_50", "title": "午后茶点盒", "points": 50, "rewards": [{"type": "decor_points", "amount": 50}]},
			{"id": "dm_80", "title": "星光盲盒篮", "points": 80, "rewards": [{"type": "gacha_ticket", "amount": 1}]},
			{"id": "dm_100", "title": "满分店长宝箱", "points": 100, "rewards": [{"type": "star_candy", "amount": 80}, {"type": "divination_ticket", "amount": 1}]},
		],
		"achievements": [
			{"id": "ach_stations_3", "title": "糖果工坊起步", "desc": "累计建造 3 座工作站", "stat_key": "stations_built", "target": 3, "rewards": [{"type": "star_candy", "amount": 40}]},
			{"id": "ach_orders_10", "title": "金牌订单主厨", "desc": "累计完成 10 笔特别订单", "stat_key": "orders_completed", "target": 10, "rewards": [{"type": "star_candy", "amount": 50}, {"type": "gacha_ticket", "amount": 1}]},
			{"id": "ach_tarot_5", "title": "星夜见习占卜师", "desc": "收集 5 张不同塔罗牌", "stat_key": "tarot_unique_owned", "target": 5, "rewards": [{"type": "divination_ticket", "amount": 2}]},
			{"id": "ach_costumes_6", "title": "绘本衣橱达人", "desc": "拥有 6 件兔兔装扮", "stat_key": "costumes_owned", "target": 6, "rewards": [{"type": "star_candy", "amount": 60}]},
		],
	}


func _default_farm_data() -> Dictionary:
	return {
		"plots": [
			{"plot_id": "plot_sugar", "name": "白云甘蔗糖田", "default_crop_id": "crop_sugar", "unlock_floor": 1, "unlock_cost_decor": 0, "initial_state": "empty", "is_crystal_mine": false},
			{"plot_id": "plot_cocoa", "name": "暖阳可可豆圃", "default_crop_id": "crop_cocoa", "unlock_floor": 1, "unlock_cost_decor": 0, "initial_state": "empty", "is_crystal_mine": false},
			{"plot_id": "plot_fruit", "name": "草莓蜜果花坛", "default_crop_id": "crop_fruit", "unlock_floor": 1, "unlock_cost_decor": 60, "initial_state": "unlockable", "is_crystal_mine": false},
			{"plot_id": "plot_mint", "name": "清露薄荷花廊", "default_crop_id": "crop_mint_petal", "unlock_floor": 2, "unlock_cost_decor": 100, "initial_state": "locked", "is_crystal_mine": false},
			{"plot_id": "plot_rainbow", "name": "彩虹糖露温室", "default_crop_id": "crop_rainbow_clover", "unlock_floor": 2, "unlock_cost_decor": 150, "initial_state": "locked", "is_crystal_mine": false},
			{"plot_id": "plot_crystal_mine", "name": "星光糖晶晶洞", "default_crop_id": "crop_sugar_crystal", "unlock_floor": 3, "unlock_cost_decor": 200, "initial_state": "locked", "is_crystal_mine": true},
		],
		"crops": [
			{"crop_id": "crop_sugar", "name": "云朵甜蔗", "yield_type": "ingredient", "yield_id": "sugar", "yield_amount": 6, "grow_seconds": 45, "winter_dormant": false},
			{"crop_id": "crop_cocoa", "name": "香醇可可果", "yield_type": "ingredient", "yield_id": "cocoa", "yield_amount": 5, "grow_seconds": 60, "winter_dormant": true},
			{"crop_id": "crop_fruit", "name": "红颜蜜草莓", "yield_type": "ingredient", "yield_id": "fruit", "yield_amount": 5, "grow_seconds": 75, "winter_dormant": true},
			{"crop_id": "crop_mint_petal", "name": "薄荷花瓣草", "yield_type": "ingredient", "yield_id": "mint_petal", "yield_amount": 5, "grow_seconds": 90, "winter_dormant": false},
			{"crop_id": "crop_rainbow_clover", "name": "彩虹蜜糖四叶草", "yield_type": "currency", "yield_id": "sweetness", "yield_amount": 15, "grow_seconds": 120, "winter_dormant": false},
			{"crop_id": "crop_sugar_crystal", "name": "星光冰糖晶簇", "yield_type": "currency", "yield_id": "sugar_crystal", "yield_amount": 4, "grow_seconds": 180, "winter_dormant": false},
		],
		"weather_multipliers": {"sunny": 1.0, "windy": 1.1, "rainy": 1.35, "snowy": 0.75},
		"crafting_skills": [
			{"id": "tailoring", "name": "裁缝工坊", "xp_per_level": 100, "bonus_per_level": 0.05, "blueprints": []},
			{"id": "woodworking", "name": "木工工坊", "xp_per_level": 100, "bonus_per_level": 0.05, "blueprints": []},
		],
	}


func _default_travel_data() -> Dictionary:
	return {
		"special_candies": [
			{"id": "sp_cloud_crystal_hard", "name": "星云棉花冰糖球", "base_candy_id": "candy_base_hard_candy", "cost_ingredients": {"sugar": 3}, "cost_sugar_crystal": 1, "price_mult_bonus": 0.08},
		],
		"destinations": [
			{"id": "dest_cotton_meadow", "name": "棉花糖云朵草甸", "duration_sec": 30, "cost_sweetness": 10, "guaranteed_ingredients": {"sugar": 6}, "star_candy_reward": 12, "postcard_titles": ["在棉花糖云上打滚的午后"], "rare_bunny_chance": 0.15},
		],
	}


func _default_costumes_data() -> Dictionary:
	return {
		"sets": [
			{"id": "set_cinnamoroll", "name": "玉桂云朵咖啡师套装", "piece_ids": ["costume_cinna_hat", "costume_cinna_outfit"], "set_bonus_mult": 0.15},
		],
		"pieces": [
			{"id": "costume_cinna_hat", "name": "玉桂垂耳咖啡帽", "slot": "hat", "set_id": "set_cinnamoroll", "base_bonus_mult": 0.04, "level_bonus_step": 0.02, "shards_per_level": 3},
			{"id": "costume_cinna_outfit", "name": "薄荷条纹咖啡围裙", "slot": "outfit", "set_id": "set_cinnamoroll", "base_bonus_mult": 0.05, "level_bonus_step": 0.02, "shards_per_level": 3},
		],
	}


func _default_tarot_data() -> Dictionary:
	return {
		"sets": [
			{"id": "arcana_dawn", "name": "晨曦初遇阿卡纳", "card_ids": ["tarot_00"], "set_bonus_mult": 0.15},
		],
		"cards": [
			{"id": "tarot_00", "number": 0, "roman": "0", "name": "0 愚者棉花糖兔", "set_id": "arcana_dawn", "owned_bonus_mult": 0.02, "blessing_text": "轻装出发吧！", "blessing_reward": {"type": "star_candy", "amount": 20}},
		],
	}


func _default_seasons_data() -> Dictionary:
	return {
		"seasons": [
			{
				"id": "spring_sakura",
				"name": "春樱糖果祭",
				"premium_cost_star_candy": 300,
				"xp_per_tier": 100,
				"aura_bonus_mult": 0.1,
				"tiers": [
					{"tier": 1, "free_reward": {"type": "star_candy", "amount": 25}, "premium_reward": {"type": "gacha_ticket", "amount": 1}},
					{"tier": 2, "free_reward": {"type": "festival_tokens", "amount": 40}, "premium_reward": {"type": "festival_tokens", "amount": 80}},
					{"tier": 3, "free_reward": {"type": "decor_points", "amount": 80}, "premium_reward": {"type": "gacha_ticket", "amount": 2}},
				],
				"festival_shop": [
					{"id": "fshop_spring_gacha", "name": "春樱盲盒扭蛋券 x2", "cost_tokens": 60, "max_purchases": 3, "reward": {"type": "gacha_ticket", "amount": 2}},
				],
			},
			{"id": "summer_ice", "name": "夏日刨冰季", "premium_cost_star_candy": 300, "xp_per_tier": 100, "aura_bonus_mult": 0.1, "tiers": [{"tier": 1, "free_reward": {"type": "star_candy", "amount": 25}, "premium_reward": {"type": "gacha_ticket", "amount": 1}}], "festival_shop": []},
			{"id": "autumn_halloween", "name": "万圣南瓜糖夜", "premium_cost_star_candy": 300, "xp_per_tier": 100, "aura_bonus_mult": 0.1, "tiers": [{"tier": 1, "free_reward": {"type": "star_candy", "amount": 25}, "premium_reward": {"type": "gacha_ticket", "amount": 1}}], "festival_shop": []},
			{"id": "winter_xmas", "name": "圣诞姜饼糖屋", "premium_cost_star_candy": 300, "xp_per_tier": 100, "aura_bonus_mult": 0.12, "tiers": [{"tier": 1, "free_reward": {"type": "star_candy", "amount": 30}, "premium_reward": {"type": "gacha_ticket", "amount": 1}}], "festival_shop": []},
		],
		"login_rewards": [
			{"day": 1, "title": "第 1 天·见面礼", "rewards": [{"type": "star_candy", "amount": 40}]},
			{"day": 2, "title": "第 2 天·补给包", "rewards": [{"type": "sugar_crystal", "amount": 6}]},
			{"day": 3, "title": "第 3 天·盲盒礼", "rewards": [{"type": "gacha_ticket", "amount": 2}]},
			{"day": 4, "title": "第 4 天·占卜礼", "rewards": [{"type": "divination_ticket", "amount": 2}]},
			{"day": 5, "title": "第 5 天·衣橱礼", "rewards": [{"type": "star_candy", "amount": 60}]},
			{"day": 6, "title": "第 6 天·节日礼", "rewards": [{"type": "festival_tokens", "amount": 100}]},
			{"day": 7, "title": "第 7 天·终极礼", "rewards": [{"type": "star_candy", "amount": 150}, {"type": "gacha_ticket", "amount": 3}]},
		],
	}


func _default_offers_data() -> Dictionary:
	return {
		"time_warps": [
			{"id": "warp_1h", "name": "1小时糖果时光沙漏", "hours": 1.0, "cost_star_candy": 30},
			{"id": "warp_4h", "name": "4小时糖果时光沙漏", "hours": 4.0, "cost_star_candy": 95},
			{"id": "warp_8h", "name": "8小时糖果时光沙漏", "hours": 8.0, "cost_star_candy": 165},
		],
		"abundance_jar": {
			"fill_per_candy": 0.025,
			"base_cap_minutes": 90.0,
			"floor_cap_bonus_minutes": 30.0,
			"economy_mult": 1.5,
			"ad_bonus_mult": 2.0,
		},
		"chained_offers": [
			{"step": 0, "title": "免费见面甜心礼", "cost_type": "free", "cost_amount": 0, "rewards": [{"type": "star_candy", "amount": 25}, {"type": "sugar_crystal", "amount": 5}]},
			{"step": 1, "title": "星星糖超值券袋", "cost_type": "star_candy", "cost_amount": 40, "rewards": [{"type": "gacha_ticket", "amount": 2}, {"type": "divination_ticket", "amount": 2}]},
		],
		"caravan_shop": {
			"refresh_seconds": 14400,
			"slots_count": 6,
			"pool": [
				{"offer_id": "caravan_sugar_bag", "name": "云朵白砂糖大袋 x10", "reward": {"type": "ingredient", "id": "sugar", "amount": 10}, "cost_type": "decor_points", "cost_amount": 35, "sales_cap": 3, "weight": 28, "exclude_if_seen": false, "tag": "热卖"},
				{"offer_id": "caravan_sugar_crystal", "name": "马车特供星光糖晶 x6", "reward": {"type": "sugar_crystal", "amount": 6}, "cost_type": "star_candy", "cost_amount": 25, "sales_cap": 3, "weight": 22, "exclude_if_seen": false, "tag": "超值"},
			],
		},
	}
