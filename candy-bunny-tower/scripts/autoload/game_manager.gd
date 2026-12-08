extends Node
## Central gameplay state & simulation controller for Candy Bunny Tower.

const FIRST_EVENT_DELAY_SEC: float = 18.0
const MAX_CONCURRENT_EVENTS: int = 3
const MAX_PHOTO_ALBUM_SIZE: int = 100
const SWEETNESS_EVERY_N_CANDIES: int = 4
const PENGUIN_AUTO_FISH_INTERVAL_SEC: float = 60.0
const REDPANDA_AUTO_CLAW_INTERVAL_SEC: float = 120.0
const CLAW_RECHARGE_SECONDS: float = 1800.0
const BUNNY_GIFT_INTERVAL_SEC: float = 150.0
const BUNNY_PLAY_INTERVAL_SEC: float = 210.0

var unlocked_floors: int = 1
var stations: Dictionary = {}
var bunnies: Dictionary = {}
var unlocked_candies: Dictionary = {}
var owned_furniture: Dictionary = {}
var furniture_shop_items: Array = []
var furniture_shop_refresh_at: int = 0
var furniture_shop_ad_refreshes_today: int = 0
var owned_collectibles: Dictionary = {}
var gacha_pity_counter: int = 0
var active_events: Dictionary = {}
var photo_album: Array = []
var daily_first_photo_claimed: bool = false
var photo_cooldown_left: float = 0.0

# --- v3.0 Cats & Soup Parity State ---
var rest_stations: Dictionary = {}
var rest_world_positions: Dictionary = {}
var sale_tray: Array = []
var choco_mole_unlocked: bool = false

var fishing_baits: int = 5
var pond_level: int = 1
var pond_xp: int = 0
var fish_inventory: Dictionary = {}
var fish_discovered: Dictionary = {}
var aquarium_fish: Array = []
var aquarium_bunnies: Array = []
var penguin_angler_unlocked: bool = false

var owned_pets: Dictionary = {}

var claw_attempts: int = 5
var redpanda_claw_unlocked: bool = false

var stored_stations: Dictionary = {}
var active_lamp_id: String = "lamp_honey_tulip"
var active_theme_id: String = "theme_mint_cream"

var station_world_positions: Dictionary = {}

var _uid_counter: int = 0
var _event_spawn_timer: float = FIRST_EVENT_DELAY_SEC
var _sweetness_tick_accum: int = 0
var _candy_rotate_index: Dictionary = {}
var _last_daily_reset_key: String = ""
var _bait_recharge_timer: float = 0.0
var _penguin_fish_timer: float = 0.0
var _claw_recharge_timer: float = 0.0
var _redpanda_claw_timer: float = 0.0
var _bunny_gift_timer: float = 90.0
var _bunny_play_timer: float = 135.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_last_daily_reset_key = _get_today_date_key()
	init_new_game(true)


func init_new_game(silent: bool = false) -> void:
	unlocked_floors = 1
	stations.clear()
	bunnies.clear()
	unlocked_candies.clear()
	owned_furniture.clear()
	furniture_shop_items.clear()
	furniture_shop_refresh_at = 0
	furniture_shop_ad_refreshes_today = 0
	owned_collectibles.clear()
	gacha_pity_counter = 0
	active_events.clear()
	photo_album.clear()
	daily_first_photo_claimed = false
	photo_cooldown_left = 0.0
	rest_stations.clear()
	rest_world_positions.clear()
	sale_tray.clear()
	choco_mole_unlocked = false
	fishing_baits = int(DataRegistry.fish_config.get("daily_free_baits", 5)) if DataRegistry != null else 5
	pond_level = 1
	pond_xp = 0
	fish_inventory.clear()
	fish_discovered.clear()
	aquarium_fish.clear()
	aquarium_bunnies.clear()
	penguin_angler_unlocked = false
	owned_pets = {"pet_mochi_duckling": true}
	claw_attempts = 5
	redpanda_claw_unlocked = false
	stored_stations.clear()
	active_lamp_id = "lamp_honey_tulip"
	active_theme_id = "theme_mint_cream"
	station_world_positions.clear()
	_uid_counter = 0
	_event_spawn_timer = FIRST_EVENT_DELAY_SEC
	_sweetness_tick_accum = 0
	_candy_rotate_index.clear()
	_bait_recharge_timer = 0.0
	_penguin_fish_timer = 0.0
	_claw_recharge_timer = 0.0
	_redpanda_claw_timer = 0.0
	_bunny_gift_timer = 90.0
	_bunny_play_timer = 135.0
	_last_daily_reset_key = _get_today_date_key()

	EconomyManager.reset_to_starter()
	StatTracker.reset()
	var sm_reset: Node = get_node_or_null("/root/SaveManager")
	if sm_reset != null:
		var rep_v: Variant = sm_reset.get("pending_offline_report")
		if rep_v is Dictionary:
			(rep_v as Dictionary).clear()
	ensure_starter_state(silent)


func ensure_starter_state(silent: bool = true) -> void:
	# Ensure starter pet friend exists
	if not owned_pets.has("pet_mochi_duckling"):
		owned_pets["pet_mochi_duckling"] = true

	# Ensure starter wallpaper, floor, and arcade console exist in inventory
	var starter_wp: String = _find_default_furniture_for_slot("wp", "wp_cinnamoroll_stripes")
	var starter_fl: String = _find_default_furniture_for_slot("fl", "fl_cinnamoroll_check")
	var arcade_id: String = _find_arcade_console_id()

	if not starter_wp.is_empty() and int(owned_furniture.get(starter_wp, 0)) <= 0:
		owned_furniture[starter_wp] = 1
	if not starter_fl.is_empty() and int(owned_furniture.get(starter_fl, 0)) <= 0:
		owned_furniture[starter_fl] = 1
	if not arcade_id.is_empty() and int(owned_furniture.get(arcade_id, 0)) <= 0:
		owned_furniture[arcade_id] = 1

	# Build starter hard candy station with adorable starter bunny "奶霜糖糖"
	var created_starter_bunny_uid: String = ""
	if stations.is_empty() and stored_stations.is_empty():
		var starter_sid: String = "master_hard_candy"
		if DataRegistry.get_station_def(starter_sid).is_empty():
			var all_defs: Array = DataRegistry.get_all_station_defs()
			if not all_defs.is_empty():
				starter_sid = str((all_defs[0] as Dictionary).get("id", "master_hard_candy"))

		var st: Dictionary = _build_station_internal(starter_sid, 1, 0, true, silent, "奶霜糖糖", true, 3)
		if not st.is_empty():
			var b_uid: String = str(st.get("bunny_uid", ""))
			created_starter_bunny_uid = b_uid
			if bunnies.has(b_uid):
				var bunny: Dictionary = bunnies[b_uid] as Dictionary
				var rf: Dictionary = bunny.get("room_furniture", {}) as Dictionary
				if not starter_wp.is_empty():
					rf["wp"] = starter_wp
				if not starter_fl.is_empty():
					rf["fl"] = starter_fl
				if not arcade_id.is_empty():
					var arcade_def: Dictionary = DataRegistry.get_furniture_def(arcade_id)
					var arcade_slot: String = str(arcade_def.get("slot", "fo"))
					if arcade_slot.is_empty():
						arcade_slot = "fo"
					rf[arcade_slot] = arcade_id
				bunny["room_furniture"] = rf

	# Normalize v3.0 pet & accessory arrays on all bunnies
	var any_pet_equipped: bool = false
	for b_uid in bunnies.keys():
		var b_v: Variant = bunnies[b_uid]
		if b_v is Dictionary:
			var bdict: Dictionary = b_v as Dictionary
			_normalize_bunny_v3_slots(bdict)
			var bpets: Array = bdict["pets"] as Array
			if not str(bpets[0]).is_empty() or not str(bpets[1]).is_empty():
				any_pet_equipped = true

	# Equip starter Mochi Duckling on starter bunny so players immediately see a pet companion on Floor 1!
	if not created_starter_bunny_uid.is_empty() and bunnies.has(created_starter_bunny_uid):
		var sb: Dictionary = bunnies[created_starter_bunny_uid] as Dictionary
		sb["pets"] = ["pet_mochi_duckling", ""]
	elif not any_pet_equipped and not bunnies.is_empty() and bool(owned_pets.get("pet_mochi_duckling", false)):
		var first_uid: String = str(bunnies.keys()[0])
		if bunnies[first_uid] is Dictionary:
			(bunnies[first_uid] as Dictionary)["pets"] = ["pet_mochi_duckling", ""]

	# Starter Rest Facility: Cotton Candy Tree built at Lv 1 on Floor 1!
	if rest_stations.is_empty():
		_build_rest_station_internal("rest_cotton_tree", 1, true, silent)

	if furniture_shop_items.is_empty():
		refresh_furniture_shop(false)


func _process(delta: float) -> void:
	_check_daily_reset()
	_tick_station_production(delta)
	_tick_rest_stations(delta)
	_tick_timed_events(delta)
	_tick_fishing_and_claw(delta)
	_tick_bunny_interactions(delta)

	if photo_cooldown_left > 0.0:
		photo_cooldown_left = maxf(0.0, photo_cooldown_left - delta)

	var now_unix: int = int(Time.get_unix_time_from_system())
	if furniture_shop_refresh_at > 0 and now_unix >= furniture_shop_refresh_at:
		refresh_furniture_shop(false)


func _tick_station_production(delta: float) -> void:
	var max_tray_slots: int = maxi(1, int(DataRegistry.get_economy_value("sale_tray_slots", 8)))
	var overflow_factor: float = clampf(float(DataRegistry.get_economy_value("overflow_sale_factor", 0.5)), 0.1, 1.0)
	var crit_rate: float = clampf(float(DataRegistry.get_economy_value("critical_candy_rate", 0.05)), 0.0, 1.0)
	var crit_mult: float = maxf(1.0, float(DataRegistry.get_economy_value("critical_candy_mult", 5.0)))

	for uid in stations.keys():
		var st_v: Variant = stations[uid]
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v as Dictionary
		var cycle_sec: float = EconomyManager.get_station_cycle_seconds(st)
		var prog: float = float(st.get("progress", 0.0)) + delta / cycle_sec
		if prog >= 1.0:
			var cycles: int = int(floor(prog))
			prog -= float(cycles)
			st["progress"] = prog

			var sid: String = str(st.get("station_id", ""))
			var sdef: Dictionary = DataRegistry.get_station_def(sid)
			var single_out: BigNumber = EconomyManager.get_station_output(st)
			var total_produced: BigNumber = BigNumber.zero()
			var last_candy_id: String = sid

			# Process up to 20 individual tray entries; batch excess if huge delta occurs
			var individual_cycles: int = mini(cycles, 20)
			var excess_cycles: int = maxi(0, cycles - individual_cycles)
			if excess_cycles > 0:
				var bulk_factor: float = 1.0 if choco_mole_unlocked else overflow_factor
				var bulk_gold: BigNumber = single_out.mul_float(float(excess_cycles) * bulk_factor)
				EconomyManager.add_gold(bulk_gold)
				total_produced = total_produced.add(bulk_gold)

			var tray_changed: bool = false
			for _c in range(individual_cycles):
				var candy_id: String = _pick_next_candy_for_station(str(uid), sid)
				last_candy_id = candy_id
				var cdef: Dictionary = DataRegistry.get_candy_def(candy_id)
				var is_crit: bool = _rng.randf() < crit_rate
				var dish_price: BigNumber = single_out.mul_float(crit_mult) if is_crit else single_out.clone()
				total_produced = total_produced.add(dish_price)

				if choco_mole_unlocked:
					EconomyManager.add_gold(dish_price)
					StatTracker.increment("tray_candies_sold", 1.0)
					SignalBus.candy_sold_from_tray.emit(candy_id, dish_price, is_crit, false, -1)
				else:
					if sale_tray.size() >= max_tray_slots:
						var oldest_v: Variant = sale_tray.pop_front()
						if oldest_v is Dictionary:
							var oldest: Dictionary = oldest_v as Dictionary
							var old_price: BigNumber = _ensure_bn(oldest.get("price", null))
							var overflow_gold: BigNumber = old_price.mul_float(overflow_factor)
							EconomyManager.add_gold(overflow_gold)
							StatTracker.increment("tray_candies_sold", 1.0)
							SignalBus.candy_sold_from_tray.emit(
								str(oldest.get("candy_id", "")),
								overflow_gold,
								bool(oldest.get("is_critical", false)),
								false,
								0
							)
					var tray_item: Dictionary = {
						"uid": _next_uid("tray"),
						"candy_id": candy_id,
						"candy_name": str(cdef.get("name", sdef.get("name", candy_id))),
						"line": str(cdef.get("master_line", sdef.get("master_line", "hard_candy"))),
						"price": dish_price,
						"is_critical": is_crit,
						"color_hex": str(cdef.get("color_hex", sdef.get("color_hex", "#F9B8CE"))),
					}
					sale_tray.append(tray_item)
					tray_changed = true

			if tray_changed:
				SignalBus.sale_tray_updated.emit()

			# Gentle sweetness trickle as bunnies craft candies
			_sweetness_tick_accum += cycles
			if _sweetness_tick_accum >= SWEETNESS_EVERY_N_CANDIES:
				var sweet_gain: int = int(floor(float(_sweetness_tick_accum) / float(SWEETNESS_EVERY_N_CANDIES)))
				_sweetness_tick_accum = _sweetness_tick_accum % SWEETNESS_EVERY_N_CANDIES
				EconomyManager.add_sweetness(BigNumber.from_float(float(sweet_gain)))

			StatTracker.increment("candies_produced", float(cycles))

			var world_pos: Vector2 = _get_station_world_pos(str(uid), st)
			SignalBus.candy_produced.emit(str(uid), last_candy_id, total_produced, world_pos)
		else:
			st["progress"] = prog


func _tick_rest_stations(delta: float) -> void:
	for rest_uid in rest_stations.keys():
		var r_v: Variant = rest_stations[rest_uid]
		if not (r_v is Dictionary):
			continue
		var rest: Dictionary = r_v as Dictionary
		var rid: String = str(rest.get("rest_id", ""))
		var rdef: Dictionary = DataRegistry.get_rest_station_def(rid)
		var cycle_sec: float = maxf(1.0, float(rdef.get("cycle_seconds", 8.0)))
		var prog: float = float(rest.get("progress", 0.0)) + delta / cycle_sec
		if prog >= 1.0:
			var cycles: int = int(floor(prog))
			prog -= float(cycles)
			rest["progress"] = prog
			var single_out: BigNumber = EconomyManager.get_rest_sweetness_output(rest)
			var total_out: BigNumber = single_out.mul_float(float(cycles))
			EconomyManager.add_sweetness(total_out)
			StatTracker.increment("rest_sweetness_ticks", float(cycles))
			var wpos: Vector2 = _get_rest_world_pos(str(rest_uid), rest)
			SignalBus.sweetness_produced.emit(str(rest_uid), total_out, wpos)
		else:
			rest["progress"] = prog


func _tick_fishing_and_claw(delta: float) -> void:
	var max_baits: int = int(DataRegistry.fish_config.get("max_baits", 10))
	var bait_cd: float = maxf(60.0, float(DataRegistry.fish_config.get("bait_recharge_seconds", 1800)))
	if fishing_baits < max_baits:
		_bait_recharge_timer += delta
		if _bait_recharge_timer >= bait_cd:
			var gained: int = int(floor(_bait_recharge_timer / bait_cd))
			_bait_recharge_timer -= float(gained) * bait_cd
			fishing_baits = mini(max_baits, fishing_baits + gained)
			SignalBus.aquarium_updated.emit()
	else:
		_bait_recharge_timer = 0.0

	if penguin_angler_unlocked and fishing_baits > 0:
		_penguin_fish_timer += delta
		if _penguin_fish_timer >= PENGUIN_AUTO_FISH_INTERVAL_SEC:
			_penguin_fish_timer = 0.0
			cast_and_catch_fish()

	if claw_attempts < 5:
		_claw_recharge_timer += delta
		if _claw_recharge_timer >= CLAW_RECHARGE_SECONDS:
			var gained_c: int = int(floor(_claw_recharge_timer / CLAW_RECHARGE_SECONDS))
			_claw_recharge_timer -= float(gained_c) * CLAW_RECHARGE_SECONDS
			claw_attempts = mini(5, claw_attempts + gained_c)
			SignalBus.claw_machine_updated.emit()
	else:
		_claw_recharge_timer = 0.0

	if redpanda_claw_unlocked and claw_attempts > 0:
		_redpanda_claw_timer += delta
		if _redpanda_claw_timer >= REDPANDA_AUTO_CLAW_INTERVAL_SEC:
			_redpanda_claw_timer = 0.0
			if consume_claw_attempt():
				var kinds: Array = ["gold", "decor", "sweetness", "star_candy"]
				grant_claw_capsule_reward(str(kinds[_rng.randi_range(0, kinds.size() - 1)]))


func _tick_bunny_interactions(delta: float) -> void:
	if bunnies.is_empty():
		return
	_bunny_gift_timer -= delta
	if _bunny_gift_timer <= 0.0:
		_bunny_gift_timer = BUNNY_GIFT_INTERVAL_SEC * _rng.randf_range(0.85, 1.2)
		var bkeys: Array = bunnies.keys()
		var pick_uid: String = str(bkeys[_rng.randi_range(0, bkeys.size() - 1)])
		SignalBus.bunny_gift_ready.emit(pick_uid)

	_bunny_play_timer -= delta
	if _bunny_play_timer <= 0.0:
		_bunny_play_timer = BUNNY_PLAY_INTERVAL_SEC * _rng.randf_range(0.85, 1.2)
		var bkeys2: Array = bunnies.keys()
		var pick_uid2: String = str(bkeys2[_rng.randi_range(0, bkeys2.size() - 1)])
		SignalBus.bunny_play_ready.emit(pick_uid2)


func _pick_next_candy_for_station(station_uid: String, station_id: String) -> String:
	var sdef: Dictionary = DataRegistry.get_station_def(station_id)
	var candies_v: Variant = sdef.get("candies", [])
	if candies_v is Array and (candies_v as Array).size() > 0:
		var candies_arr: Array = candies_v as Array
		var idx: int = int(_candy_rotate_index.get(station_uid, 0)) % candies_arr.size()
		_candy_rotate_index[station_uid] = (idx + 1) % candies_arr.size()
		var c_v: Variant = candies_arr[idx]
		if c_v is Dictionary:
			return str((c_v as Dictionary).get("id", station_id))
		return str(c_v)
	return station_id


func register_station_position(station_uid: String, world_pos: Vector2) -> void:
	station_world_positions[station_uid] = world_pos


func register_rest_position(rest_uid: String, world_pos: Vector2) -> void:
	rest_world_positions[rest_uid] = world_pos


func _get_rest_world_pos(rest_uid: String, rest: Dictionary) -> Vector2:
	if rest_world_positions.has(rest_uid):
		var p: Variant = rest_world_positions[rest_uid]
		if p is Vector2:
			return p as Vector2
	var floor_idx: int = int(rest.get("floor_index", 1))
	var slot_idx: int = int(rest.get("slot_index", 0))
	return Vector2(540.0 + float(slot_idx) * 90.0, 960.0 - float(floor_idx - 1) * 240.0)


func _get_station_world_pos(station_uid: String, st: Dictionary) -> Vector2:
	if station_world_positions.has(station_uid):
		var p: Variant = station_world_positions[station_uid]
		if p is Vector2:
			return p as Vector2
	var floor_idx: int = int(st.get("floor_index", 1))
	var slot_idx: int = int(st.get("slot_index", 0))
	return Vector2(180.0 + float(slot_idx) * 180.0, 960.0 - float(floor_idx - 1) * 240.0)


# --- Timed Interactive Events ---

func _tick_timed_events(delta: float) -> void:
	# Expire active events
	var expired_uids: Array = []
	for e_uid in active_events.keys():
		var ev_v: Variant = active_events[e_uid]
		if not (ev_v is Dictionary):
			expired_uids.append(e_uid)
			continue
		var ev: Dictionary = ev_v as Dictionary
		var rem: float = float(ev.get("remaining_sec", 0.0)) - delta
		ev["remaining_sec"] = rem
		if rem <= 0.0:
			expired_uids.append(e_uid)

	for e_uid in expired_uids:
		active_events.erase(e_uid)
		SignalBus.event_expired.emit(str(e_uid))

	# Spawn new event on schedule
	if active_events.size() < MAX_CONCURRENT_EVENTS:
		_event_spawn_timer -= delta
		if _event_spawn_timer <= 0.0:
			var spawned: Dictionary = spawn_event_now()
			var next_interval: float = float(spawned.get("spawn_interval_sec", 45.0))
			_event_spawn_timer = clampf(next_interval * _rng.randf_range(0.75, 1.15), 25.0, 120.0)


func spawn_event_now(event_id: String = "") -> Dictionary:
	var all_events: Array = DataRegistry.get_all_event_defs()
	if all_events.is_empty():
		return {}
	var chosen_def: Dictionary = {}
	if not event_id.is_empty():
		chosen_def = DataRegistry.get_event_def(event_id)
	if chosen_def.is_empty():
		var pick_idx: int = _rng.randi_range(0, all_events.size() - 1)
		chosen_def = all_events[pick_idx] as Dictionary

	var e_uid: String = _next_uid("evt")
	var stay_sec: float = maxf(15.0, float(chosen_def.get("stay_duration_sec", 45.0)))
	var eid: String = str(chosen_def.get("id", "event_unknown"))
	var inst: Dictionary = {
		"uid": e_uid,
		"event_id": eid,
		"id": eid,
		"name": str(chosen_def.get("name", "糖果惊喜")),
		"icon_key": str(chosen_def.get("icon_key", "fairy")),
		"description": str(chosen_def.get("description", "")),
		"reward_type": str(chosen_def.get("reward_type", "gold_hours")),
		"reward_value": chosen_def.get("reward_value", 0.25),
		"allow_ad_double": bool(chosen_def.get("allow_ad_double", true)),
		"spawn_interval_sec": float(chosen_def.get("spawn_interval_sec", 55.0)),
		"duration": stay_sec,
		"remaining_sec": stay_sec,
		"spawn_time": int(Time.get_unix_time_from_system()),
	}
	active_events[e_uid] = inst
	SignalBus.event_spawned.emit(inst)
	_play_sfx("event")
	return inst


func claim_timed_event(event_uid: String, ad_double: bool = false) -> Array:
	if not active_events.has(event_uid):
		return []
	var ev_v: Variant = active_events[event_uid]
	active_events.erase(event_uid)
	if not (ev_v is Dictionary):
		return []
	var ev: Dictionary = ev_v as Dictionary

	var eid: String = str(ev.get("event_id", ev.get("id", "")))
	var rtype: String = str(ev.get("reward_type", "gold_hours"))
	var rval: float = float(ev.get("reward_value", 0.25))
	var can_double: bool = bool(ev.get("allow_ad_double", true))
	var mult: float = 1.0
	if ad_double and can_double:
		mult = float(DataRegistry.get_economy_value("ad_double_multiplier", 2.0))

	# Include bunny secondary skills: jar_bonus / event_bonus / balloon_bonus / rain_sprite_bonus
	var bunny_event_bonus: float = 0.0
	for b_uid in bunnies.keys():
		var b_v: Variant = bunnies[b_uid]
		if b_v is Dictionary:
			var skills_v: Variant = (b_v as Dictionary).get("secondary_skills", [])
			if skills_v is Array:
				for sk in skills_v:
					if sk is Dictionary:
						var sk_dict: Dictionary = sk as Dictionary
						var sk_id: String = str(sk_dict.get("id", sk_dict.get("type", "")))
						var sk_val: float = float(sk_dict.get("bonus_value", sk_dict.get("value", 0.25)))
						if sk_id == "jar_bonus" or sk_id == "event_bonus":
							bunny_event_bonus += sk_val
						elif sk_id == "balloon_bonus" and eid == "cloud_balloon_bunny":
							bunny_event_bonus += sk_val
						elif sk_id == "rain_sprite_bonus" and (eid == "rain_dew_frog" or eid == "star_sprite" or eid == "sugar_butterfly"):
							bunny_event_bonus += sk_val

	var granted: Array = []
	if rtype == "sweetness_hours":
		var sw_ps: BigNumber = EconomyManager.get_total_sweetness_per_sec()
		if sw_ps.is_zero():
			sw_ps = BigNumber.from_float(1.5)
		var earned_sw: BigNumber = sw_ps.mul_float(maxf(0.05, rval) * 3600.0 * mult * (1.0 + bunny_event_bonus))
		EconomyManager.add_sweetness(earned_sw)
		granted.append({
			"type": "sweetness",
			"id": "sweetness",
			"amount": earned_sw.to_dict(),
			"display": earned_sw.to_short_string(),
			"label": "+%s 甜蜜值" % earned_sw.to_short_string(),
		})
		SignalBus.reward_granted.emit(granted, "event:" + eid)
	elif rtype == "festival_tokens":
		var tok_amt: int = maxi(1, int(round(rval * mult * (1.0 + bunny_event_bonus))))
		var meta_node: Node = get_node_or_null("/root/MetaSystemsManager")
		if meta_node != null and meta_node.get("festival_tokens") != null:
			meta_node.set("festival_tokens", int(meta_node.get("festival_tokens")) + tok_amt)
			if meta_node.has_signal("season_updated"):
				meta_node.emit_signal("season_updated")
			granted.append({
				"type": "festival_tokens",
				"id": "festival_tokens",
				"amount": tok_amt,
				"display": str(tok_amt),
				"label": "+%d 节日代币" % tok_amt,
			})
			SignalBus.reward_granted.emit(granted, "event:" + eid)
		else:
			granted = RewardPipeline.grant([{"type": "sugar_crystal", "amount": tok_amt}], "event:" + eid)
	elif rtype == "bunny_gift_box":
		var choices: Array = roll_bunny_gift_choices()
		granted = claim_bunny_gift(choices, 0, ad_double)
	else:
		var reward_spec: Dictionary = {}
		if rtype == "sweetness_buff":
			reward_spec = {
				"type": "sweetness_buff",
				"mult": maxf(1.5, rval),
				"duration": 120.0 * mult,
			}
		else:
			reward_spec = {
				"type": rtype,
				"id": str(ev.get("reward_id", "")),
				"amount": rval * mult * (1.0 + bunny_event_bonus),
			}
		granted = RewardPipeline.grant([reward_spec], "event:" + eid)

	StatTracker.increment("events_claimed", 1.0)
	SignalBus.event_claimed.emit(eid, granted)
	_play_sfx("coin")
	return granted


# --- Stations, Building, Upgrading & Floors ---

func get_station_build_cost(station_id: String) -> BigNumber:
	var sdef: Dictionary = DataRegistry.get_station_def(station_id)
	if sdef.is_empty():
		return BigNumber.zero()
	return BigNumber.from_parts(
		float(sdef.get("unlock_cost_mantissa", 0.0)),
		int(sdef.get("unlock_cost_exp", 0))
	)


func can_build_station(station_id: String) -> bool:
	var sdef: Dictionary = DataRegistry.get_station_def(station_id)
	if sdef.is_empty():
		return false
	var target_floor: int = clampi(int(sdef.get("floor_index", 1)), 1, unlocked_floors)
	var slot_pair: Dictionary = _find_open_slot(target_floor, -1)
	if slot_pair.is_empty():
		return false
	return EconomyManager.can_afford_gold(get_station_build_cost(station_id))


func build_station(station_id: String, floor_index: int = -1, slot_index: int = -1) -> Dictionary:
	return _build_station_internal(station_id, floor_index, slot_index, false, false, "", false, -1)


func _build_station_internal(
	station_id: String,
	floor_index: int,
	slot_index: int,
	free_build: bool,
	silent: bool,
	forced_bunny_name: String,
	force_skill_match: bool,
	forced_stars: int
) -> Dictionary:
	var sdef: Dictionary = DataRegistry.get_station_def(station_id)
	if sdef.is_empty():
		push_warning("GameManager: unknown station_id '%s'" % station_id)
		return {}

	var preferred_floor: int = floor_index if floor_index > 0 else clampi(int(sdef.get("floor_index", 1)), 1, unlocked_floors)
	var slot_loc: Dictionary = _find_open_slot(preferred_floor, slot_index)
	if slot_loc.is_empty():
		if not silent:
			SignalBus.toast_message.emit("当前已解锁楼层已满，请先解锁新楼层！")
			_play_sfx("error")
		return {}

	if not free_build:
		var cost: BigNumber = get_station_build_cost(station_id)
		if not EconomyManager.spend_gold(cost):
			if not silent:
				SignalBus.toast_message.emit("金币不足，需要 %s 金币" % cost.to_short_string())
				_play_sfx("error")
			return {}

	var resolved_floor: int = int(slot_loc["floor_index"])
	var resolved_slot: int = int(slot_loc["slot_index"])

	# 同类继承等级: inherit highest level of same station_id OR same master_line ingredient station
	var inherited_level: int = 1
	var my_cat: String = str(sdef.get("category", ""))
	var my_line: String = str(sdef.get("master_line", ""))
	for existing_uid in stations.keys():
		var ex_v: Variant = stations[existing_uid]
		if not (ex_v is Dictionary):
			continue
		var ex: Dictionary = ex_v as Dictionary
		var ex_sid: String = str(ex.get("station_id", ""))
		var ex_lv: int = maxi(1, int(ex.get("level", 1)))
		if ex_sid == station_id:
			inherited_level = maxi(inherited_level, ex_lv)
		elif my_cat == "ingredient" and not my_line.is_empty():
			var ex_def: Dictionary = DataRegistry.get_station_def(ex_sid)
			if str(ex_def.get("category", "")) == "ingredient" and str(ex_def.get("master_line", "")) == my_line:
				inherited_level = maxi(inherited_level, ex_lv)

	var station_uid: String = _next_uid("st")
	var station_inst: Dictionary = {
		"uid": station_uid,
		"station_id": station_id,
		"floor_index": resolved_floor,
		"slot_index": resolved_slot,
		"level": inherited_level,
		"bunny_uid": "",
		"progress": 0.0,
	}
	stations[station_uid] = station_inst

	# 一建三筑: automatically unlock all candies belonging to this station (3 candies per ingredient station)
	var candies_v: Variant = sdef.get("candies", [])
	if candies_v is Array:
		for c_v in candies_v:
			var cid: String = ""
			if c_v is Dictionary:
				cid = str((c_v as Dictionary).get("id", ""))
			else:
				cid = str(c_v)
			if not cid.is_empty() and not unlocked_candies.has(cid):
				unlocked_candies[cid] = {"level": 1}

	# 每站自带兔兔: spawn a dedicated charming bunny for this station
	var bunny_inst: Dictionary = _spawn_bunny_for_station(
		station_uid,
		station_id,
		forced_bunny_name,
		force_skill_match,
		forced_stars
	)
	var bunny_uid: String = str(bunny_inst.get("uid", ""))
	station_inst["bunny_uid"] = bunny_uid

	StatTracker.increment("stations_built", 1.0)
	StatTracker.increment("bunnies_adopted", 1.0)
	StatTracker.set_max("max_station_level", float(inherited_level))

	if not silent:
		SignalBus.station_built.emit(station_uid, station_id, resolved_floor)
		SignalBus.bunny_spawned.emit(bunny_uid)
		_play_sfx("build")

	return station_inst


func _find_open_slot(preferred_floor: int, preferred_slot: int) -> Dictionary:
	# Try preferred floor first
	var clamped_floor: int = clampi(preferred_floor, 1, unlocked_floors)
	var res: Dictionary = _find_slot_on_floor(clamped_floor, preferred_slot)
	if not res.is_empty():
		return res
	# Scan all unlocked floors for an available slot
	for fidx in range(1, unlocked_floors + 1):
		if fidx == clamped_floor:
			continue
		res = _find_slot_on_floor(fidx, -1)
		if not res.is_empty():
			return res
	return {}


func _find_slot_on_floor(floor_idx: int, preferred_slot: int) -> Dictionary:
	var fdef: Dictionary = DataRegistry.get_floor_def(floor_idx)
	var slots_count: int = maxi(1, int(fdef.get("slots_count", 3)))
	var occupied: Dictionary = {}
	for uid in stations.keys():
		var st_v: Variant = stations[uid]
		if st_v is Dictionary and int((st_v as Dictionary).get("floor_index", 0)) == floor_idx:
			occupied[int((st_v as Dictionary).get("slot_index", -1))] = true

	if preferred_slot >= 0 and preferred_slot < slots_count and not occupied.has(preferred_slot):
		return {"floor_index": floor_idx, "slot_index": preferred_slot}

	for s in range(slots_count):
		if not occupied.has(s):
			return {"floor_index": floor_idx, "slot_index": s}
	return {}


func upgrade_station(station_uid: String) -> bool:
	if not stations.has(station_uid):
		return false
	var st: Dictionary = stations[station_uid] as Dictionary
	var count: int = EconomyManager.buy_multiplier
	if count == -1:
		count = EconomyManager.get_max_affordable_upgrades(st)
		if count <= 0:
			_play_sfx("error")
			return false
	else:
		count = maxi(1, count)
	return _upgrade_station_steps(station_uid, count)


func _upgrade_station_steps(station_uid: String, steps: int) -> bool:
	if not stations.has(station_uid):
		return false
	var st: Dictionary = stations[station_uid] as Dictionary
	var cur_lv: int = maxi(1, int(st.get("level", 1)))
	var max_lv: int = int(DataRegistry.get_economy_value("max_station_level", 24000))
	if cur_lv >= max_lv:
		return false
	var count: int = clampi(steps, 1, max_lv - cur_lv)
	var cost: BigNumber = EconomyManager.get_station_upgrade_cost(st, count)
	if not EconomyManager.spend_gold(cost):
		_play_sfx("error")
		return false

	var new_lv: int = cur_lv + count
	st["level"] = new_lv
	StatTracker.increment("station_upgrades", float(count))
	StatTracker.set_max("max_station_level", float(new_lv))
	SignalBus.station_upgraded.emit(station_uid, new_lv)
	_play_sfx("upgrade")
	return true


func swap_stations(uid_a: String, uid_b: String) -> bool:
	if uid_a == uid_b or not stations.has(uid_a) or not stations.has(uid_b):
		return false
	var st_a: Dictionary = stations[uid_a] as Dictionary
	var st_b: Dictionary = stations[uid_b] as Dictionary
	var fa: int = int(st_a.get("floor_index", 1))
	var sa: int = int(st_a.get("slot_index", 0))
	st_a["floor_index"] = int(st_b.get("floor_index", 1))
	st_a["slot_index"] = int(st_b.get("slot_index", 0))
	st_b["floor_index"] = fa
	st_b["slot_index"] = sa
	_play_sfx("click")
	SignalBus.game_loaded.emit()
	return true


func upgrade_recipe(candy_id: String, steps: int = 1) -> bool:
	if not unlocked_candies.has(candy_id):
		return false
	var entry: Dictionary = unlocked_candies[candy_id] as Dictionary
	var cur_lv: int = maxi(1, int(entry.get("level", 1)))
	var max_lv: int = int(DataRegistry.get_economy_value("max_recipe_level", 1100))
	if cur_lv >= max_lv:
		return false
	var actual_steps: int = clampi(steps, 1, max_lv - cur_lv)
	var cost: BigNumber = EconomyManager.get_recipe_upgrade_cost(candy_id, actual_steps)
	if not EconomyManager.spend_sweetness(cost):
		_play_sfx("error")
		return false
	var new_lv: int = cur_lv + actual_steps
	entry["level"] = new_lv
	StatTracker.increment("recipe_upgrades", float(actual_steps))
	SignalBus.recipe_upgraded.emit(candy_id, new_lv)
	_play_sfx("sparkle")
	return true


# --- v3.0 Rest Facilities (Sweetness Generators) ---

func get_rest_build_cost(rest_id: String) -> BigNumber:
	var rdef: Dictionary = DataRegistry.get_rest_station_def(rest_id)
	if rdef.is_empty():
		return BigNumber.zero()
	return BigNumber.from_parts(
		float(rdef.get("unlock_cost_mantissa", 1.2)),
		int(rdef.get("unlock_cost_exp", 2))
	)


func is_rest_station_built(rest_id: String) -> bool:
	for uid in rest_stations.keys():
		var r_v: Variant = rest_stations[uid]
		if r_v is Dictionary and str((r_v as Dictionary).get("rest_id", "")) == rest_id:
			return true
	return false


func can_build_rest_station(rest_id: String) -> bool:
	var rdef: Dictionary = DataRegistry.get_rest_station_def(rest_id)
	if rdef.is_empty() or is_rest_station_built(rest_id):
		return false
	var req_floor: int = int(rdef.get("floor_index", 1))
	if req_floor > unlocked_floors:
		return false
	return EconomyManager.can_afford_gold(get_rest_build_cost(rest_id))


func build_rest_station(rest_id: String, floor_index: int = -1) -> Dictionary:
	return _build_rest_station_internal(rest_id, floor_index, false, false)


func _build_rest_station_internal(rest_id: String, floor_index: int, free_build: bool, silent: bool) -> Dictionary:
	var rdef: Dictionary = DataRegistry.get_rest_station_def(rest_id)
	if rdef.is_empty():
		push_warning("GameManager: unknown rest_id '%s'" % rest_id)
		return {}
	if is_rest_station_built(rest_id):
		if not silent:
			SignalBus.toast_message.emit("该休息设施已经建造过啦！")
		return {}

	var def_floor: int = maxi(1, int(rdef.get("floor_index", 1)))
	var target_floor: int = clampi(floor_index, 1, unlocked_floors) if floor_index > 0 else def_floor
	if target_floor > unlocked_floors:
		if not silent:
			SignalBus.toast_message.emit("请先解锁第 %d 层再建造该休息设施！" % target_floor)
			_play_sfx("error")
		return {}

	if not free_build:
		var cost: BigNumber = get_rest_build_cost(rest_id)
		if not EconomyManager.spend_gold(cost):
			if not silent:
				SignalBus.toast_message.emit("金币不足，需要 %s 金币" % cost.to_short_string())
				_play_sfx("error")
			return {}

	var rest_uid: String = _next_uid("rest")
	var slot_idx: int = get_rest_stations_on_floor(target_floor).size()
	var rest_inst: Dictionary = {
		"uid": rest_uid,
		"rest_id": rest_id,
		"floor_index": target_floor,
		"slot_index": slot_idx,
		"level": 1,
		"progress": 0.0,
	}
	rest_stations[rest_uid] = rest_inst
	StatTracker.increment("rest_stations_built", 1.0)
	if not silent:
		SignalBus.rest_station_built.emit(rest_uid, rest_id, target_floor)
		_play_sfx("build")
	return rest_inst


func upgrade_rest_station(rest_uid: String, steps: int = 1) -> bool:
	if not rest_stations.has(rest_uid):
		return false
	var rest: Dictionary = rest_stations[rest_uid] as Dictionary
	var cur_lv: int = maxi(1, int(rest.get("level", 1)))
	var max_lv: int = int(DataRegistry.get_economy_value("max_station_level", 24000))
	if cur_lv >= max_lv:
		return false
	var actual_steps: int = clampi(steps, 1, max_lv - cur_lv)
	var cost: BigNumber = EconomyManager.get_rest_upgrade_cost(rest, actual_steps)
	if not EconomyManager.spend_gold(cost):
		_play_sfx("error")
		return false
	var new_lv: int = cur_lv + actual_steps
	rest["level"] = new_lv
	StatTracker.increment("rest_upgrades", float(actual_steps))
	SignalBus.rest_station_upgraded.emit(rest_uid, new_lv)
	_play_sfx("upgrade")
	return true


func get_rest_stations_on_floor(floor_idx: int) -> Array:
	var list: Array = []
	for uid in rest_stations.keys():
		var r_v: Variant = rest_stations[uid]
		if r_v is Dictionary and int((r_v as Dictionary).get("floor_index", 1)) == floor_idx:
			list.append(r_v)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot_index", 0)) < int(b.get("slot_index", 0))
	)
	return list


# --- v3.0 8-Slot Candy Sale Tray & Choco Mole Auto-Seller ---

func sell_tray_candy(slot_idx: int, manual: bool = true) -> Dictionary:
	if slot_idx < 0 or slot_idx >= sale_tray.size():
		return {"ok": false, "reason": "invalid_slot"}
	var item_v: Variant = sale_tray[slot_idx]
	sale_tray.remove_at(slot_idx)
	if not (item_v is Dictionary):
		SignalBus.sale_tray_updated.emit()
		return {"ok": false, "reason": "corrupt_slot"}
	var item: Dictionary = item_v as Dictionary
	var cid: String = str(item.get("candy_id", ""))
	var cname: String = str(item.get("candy_name", cid))
	var is_crit: bool = bool(item.get("is_critical", false))
	var price_bn: BigNumber = _ensure_bn(item.get("price", null))

	EconomyManager.add_gold(price_bn)
	StatTracker.increment("tray_candies_sold", 1.0)
	SignalBus.candy_sold_from_tray.emit(cid, price_bn, is_crit, manual, slot_idx)
	SignalBus.sale_tray_updated.emit()
	if manual:
		_play_sfx("tray_sell")
	return {
		"ok": true,
		"candy_id": cid,
		"candy_name": cname,
		"gold_earned": price_bn,
		"is_critical": is_crit,
		"manual": manual,
		"slot_index": slot_idx,
	}


func sell_all_tray_candies(manual: bool = true) -> int:
	if sale_tray.is_empty():
		return 0
	var sold_count: int = 0
	var snapshot: Array = sale_tray.duplicate()
	sale_tray.clear()
	for idx in range(snapshot.size()):
		var item_v: Variant = snapshot[idx]
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		var cid: String = str(item.get("candy_id", ""))
		var is_crit: bool = bool(item.get("is_critical", false))
		var price_bn: BigNumber = _ensure_bn(item.get("price", null))
		EconomyManager.add_gold(price_bn)
		sold_count += 1
		SignalBus.candy_sold_from_tray.emit(cid, price_bn, is_crit, manual, idx)
	if sold_count > 0:
		StatTracker.increment("tray_candies_sold", float(sold_count))
		SignalBus.sale_tray_updated.emit()
		if manual:
			_play_sfx("tray_sell")
	return sold_count


func unlock_choco_mole_helper() -> bool:
	if choco_mole_unlocked:
		return true
	var cost: int = int(DataRegistry.get_economy_value("choco_mole_unlock_stars", 150))
	if not EconomyManager.spend_currency("star_candy", cost):
		SignalBus.toast_message.emit("星星糖不足（需要 %d 星星糖）" % cost)
		_play_sfx("error")
		return false
	choco_mole_unlocked = true
	sell_all_tray_candies(false)
	SignalBus.sale_tray_updated.emit()
	SignalBus.toast_message.emit("巧克力鼹鼠助手已上岗！糖果将自动 100% 售出！")
	_play_sfx("unlock")
	return true


# --- v3.0 Recommended Quick-Upgrade (Hold-to-Upgrade Heartbeat) ---

func get_recommended_upgrade() -> Dictionary:
	var max_lv: int = int(DataRegistry.get_economy_value("max_station_level", 24000))
	var best: Dictionary = {}
	var best_cost: BigNumber = null

	for uid in stations.keys():
		var st_v: Variant = stations[uid]
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v as Dictionary
		var lv: int = maxi(1, int(st.get("level", 1)))
		if lv >= max_lv:
			continue
		var cost: BigNumber = EconomyManager.get_station_upgrade_cost(st, 1)
		if best_cost == null or cost.lt(best_cost):
			best_cost = cost
			var sid: String = str(st.get("station_id", ""))
			var sdef: Dictionary = DataRegistry.get_station_def(sid)
			best = {
				"valid": true,
				"kind": "station",
				"uid": str(uid),
				"def_id": sid,
				"name": str(sdef.get("name", sid)),
				"level": lv,
				"cost": cost,
				"can_afford": EconomyManager.can_afford_gold(cost),
				"floor_index": int(st.get("floor_index", 1)),
			}

	for r_uid in rest_stations.keys():
		var r_v: Variant = rest_stations[r_uid]
		if not (r_v is Dictionary):
			continue
		var rest: Dictionary = r_v as Dictionary
		var rlv: int = maxi(1, int(rest.get("level", 1)))
		if rlv >= max_lv:
			continue
		var rcost: BigNumber = EconomyManager.get_rest_upgrade_cost(rest, 1)
		if best_cost == null or rcost.lt(best_cost):
			best_cost = rcost
			var rid: String = str(rest.get("rest_id", ""))
			var rdef: Dictionary = DataRegistry.get_rest_station_def(rid)
			best = {
				"valid": true,
				"kind": "rest",
				"uid": str(r_uid),
				"def_id": rid,
				"name": str(rdef.get("name", rid)),
				"level": rlv,
				"cost": rcost,
				"can_afford": EconomyManager.can_afford_gold(rcost),
				"floor_index": int(rest.get("floor_index", 1)),
			}

	if best.is_empty():
		return {
			"valid": false,
			"kind": "",
			"uid": "",
			"def_id": "",
			"name": "",
			"level": 0,
			"cost": BigNumber.zero(),
			"can_afford": false,
			"floor_index": 1,
		}
	return best


func perform_recommended_upgrade() -> Dictionary:
	var rec: Dictionary = get_recommended_upgrade()
	if not bool(rec.get("valid", false)) or not bool(rec.get("can_afford", false)):
		return {"ok": false, "reason": "cannot_afford", "recommendation": rec}
	var kind: String = str(rec["kind"])
	var uid: String = str(rec["uid"])
	var ok: bool = false
	var new_lv: int = int(rec["level"]) + 1
	if kind == "station":
		ok = _upgrade_station_steps(uid, 1)
		if ok and stations.has(uid):
			new_lv = int((stations[uid] as Dictionary).get("level", new_lv))
	else:
		ok = upgrade_rest_station(uid, 1)
		if ok and rest_stations.has(uid):
			new_lv = int((rest_stations[uid] as Dictionary).get("level", new_lv))
	if not ok:
		return {"ok": false, "reason": "upgrade_failed", "recommendation": rec}
	SignalBus.quick_upgrade_performed.emit(kind, uid, new_lv)
	return {
		"ok": true,
		"kind": kind,
		"uid": uid,
		"def_id": str(rec["def_id"]),
		"name": str(rec["name"]),
		"new_level": new_lv,
		"cost": rec["cost"],
		"floor_index": int(rec["floor_index"]),
	}


func get_recommended_recipe_upgrade() -> Dictionary:
	var max_lv: int = int(DataRegistry.get_economy_value("max_recipe_level", 1100))
	var best: Dictionary = {}
	var best_cost: BigNumber = null
	for cid in unlocked_candies.keys():
		var entry_v: Variant = unlocked_candies[cid]
		if not (entry_v is Dictionary):
			continue
		var lv: int = maxi(1, int((entry_v as Dictionary).get("level", 1)))
		if lv >= max_lv:
			continue
		var cost: BigNumber = EconomyManager.get_recipe_upgrade_cost(str(cid), 1)
		if best_cost == null or cost.lt(best_cost):
			best_cost = cost
			var cdef: Dictionary = DataRegistry.get_candy_def(str(cid))
			best = {
				"valid": true,
				"candy_id": str(cid),
				"name": str(cdef.get("name", str(cid))),
				"level": lv,
				"cost": cost,
				"can_afford": EconomyManager.can_afford_sweetness(cost),
			}
	if best.is_empty():
		return {
			"valid": false,
			"candy_id": "",
			"name": "",
			"level": 0,
			"cost": BigNumber.zero(),
			"can_afford": false,
		}
	return best


# --- v3.0 Move / Store Station & Lamps / Themes ---

func store_station(station_uid: String) -> bool:
	if not stations.has(station_uid):
		return false
	if stations.size() <= 1:
		SignalBus.toast_message.emit("至少需要保留 1 座营业中的糖果工坊哦！")
		_play_sfx("error")
		return false
	var st: Dictionary = stations[station_uid] as Dictionary
	stations.erase(station_uid)
	st["stored"] = true
	stored_stations[station_uid] = st
	_play_sfx("click")
	SignalBus.game_loaded.emit()
	return true


func restore_station(station_uid: String, floor_index: int = -1) -> bool:
	if not stored_stations.has(station_uid):
		return false
	var st: Dictionary = stored_stations[station_uid] as Dictionary
	var preferred_floor: int = floor_index if floor_index > 0 else int(st.get("floor_index", 1))
	var slot_loc: Dictionary = _find_open_slot(preferred_floor, -1)
	if slot_loc.is_empty():
		SignalBus.toast_message.emit("当前已解锁楼层已满，无法放回工坊！")
		_play_sfx("error")
		return false
	stored_stations.erase(station_uid)
	st.erase("stored")
	st["floor_index"] = int(slot_loc["floor_index"])
	st["slot_index"] = int(slot_loc["slot_index"])
	stations[station_uid] = st
	SignalBus.station_built.emit(station_uid, str(st.get("station_id", "")), int(st["floor_index"]))
	SignalBus.game_loaded.emit()
	_play_sfx("build")
	return true


func set_active_lamp(lamp_id: String) -> void:
	if lamp_id.is_empty():
		return
	active_lamp_id = lamp_id
	SignalBus.game_loaded.emit()


func set_active_theme(theme_id: String) -> void:
	if theme_id.is_empty():
		return
	active_theme_id = theme_id
	SignalBus.game_loaded.emit()


func get_max_floors() -> int:
	return maxi(1, DataRegistry.get_all_floor_defs().size())


func get_next_floor_cost() -> BigNumber:
	var next_idx: int = unlocked_floors + 1
	var fdef: Dictionary = DataRegistry.get_floor_def(next_idx)
	if not fdef.is_empty():
		return BigNumber.from_parts(
			float(fdef.get("unlock_cost_mantissa", 5.0)),
			int(fdef.get("unlock_cost_exp", next_idx * 3))
		)
	return BigNumber.from_parts(5.0, next_idx * 3)


func unlock_next_floor() -> bool:
	if unlocked_floors >= get_max_floors():
		SignalBus.toast_message.emit("已解锁全部糖果塔楼层啦！")
		return false
	var cost: BigNumber = get_next_floor_cost()
	if not EconomyManager.spend_gold(cost):
		SignalBus.toast_message.emit("金币不足，解锁新楼层需要 %s" % cost.to_short_string())
		_play_sfx("error")
		return false
	unlocked_floors += 1
	StatTracker.set_max("unlocked_floors", float(unlocked_floors))
	SignalBus.floor_unlocked.emit(unlocked_floors)
	_play_sfx("unlock")
	return true


# --- Bunnies, Skills, Hearts & Reassignment ---

func _spawn_bunny_for_station(
	station_uid: String,
	station_id: String,
	forced_name: String = "",
	force_skill_match: bool = false,
	forced_stars: int = -1
) -> Dictionary:
	var bunny_uid: String = _next_uid("bny")
	var breed: Dictionary = _roll_random_breed("")
	var breed_id: String = str(breed.get("id", "breed_cream_lop"))
	var rarity: String = str(breed.get("rarity", "N"))

	var bname: String = forced_name if not forced_name.is_empty() else _pick_bunny_name()
	var primary_sid: String = station_id if force_skill_match else _roll_primary_skill_station(station_id)
	var stars: int = clampi(forced_stars, 1, 5) if forced_stars > 0 else _roll_primary_stars(rarity)
	var sec_skills: Array = _roll_secondary_skills()

	var starter_wp: String = _find_default_furniture_for_slot("wp", "wp_cinnamoroll_stripes")
	var starter_fl: String = _find_default_furniture_for_slot("fl", "fl_cinnamoroll_check")

	var bunny: Dictionary = {
		"uid": bunny_uid,
		"breed_id": breed_id,
		"name": bname,
		"rarity": rarity,
		"primary_skill_station_id": primary_sid,
		"primary_stars": stars,
		"secondary_skills": sec_skills,
		"heart_level": 1,
		"heart_xp": 0,
		"assigned_station_uid": station_uid,
		"outfit_id": "",
		"hat_id": "",
		"hand_id": "",
		"pets": ["", ""],
		"accessories": ["", ""],
		"room_furniture": {
			"wp": starter_wp,
			"fl": starter_fl,
			"fo": "",
			"wo": "",
			"de": "",
		},
	}
	bunnies[bunny_uid] = bunny
	return bunny


func _roll_random_breed(exclude_id: String) -> Dictionary:
	var all_breeds: Array = DataRegistry.get_all_breed_defs()
	if all_breeds.is_empty():
		return {"id": "breed_cream_lop", "name": "奶油垂耳兔", "rarity": "R"}

	var candidates: Array = []
	for b_v in all_breeds:
		if b_v is Dictionary:
			var bdict: Dictionary = b_v as Dictionary
			if all_breeds.size() > 1 and str(bdict.get("id", "")) == exclude_id:
				continue
			candidates.append(bdict)
	if candidates.is_empty():
		candidates = all_breeds

	var rarities_v: Variant = DataRegistry.bunnies_data.get("rarities", {})
	var rarities_map: Dictionary = rarities_v as Dictionary if rarities_v is Dictionary else {}

	var total_weight: float = 0.0
	var weights: Array = []
	for b_v in candidates:
		var bdict: Dictionary = b_v as Dictionary
		var rkey: String = str(bdict.get("rarity", "N"))
		var w: float = 20.0
		if rarities_map.has(rkey) and rarities_map[rkey] is Dictionary:
			w = maxf(1.0, float((rarities_map[rkey] as Dictionary).get("weight", 20.0)))
		weights.append(w)
		total_weight += w

	var roll: float = _rng.randf() * total_weight
	var acc: float = 0.0
	for i in range(candidates.size()):
		acc += float(weights[i])
		if roll <= acc:
			return candidates[i] as Dictionary
	return candidates[candidates.size() - 1] as Dictionary


func _pick_bunny_name() -> String:
	var names_v: Variant = DataRegistry.bunnies_data.get("default_names", [])
	var pool: Array = names_v as Array if names_v is Array else []
	if pool.is_empty():
		return "小糖兔#%d" % (bunnies.size() + 1)

	var used: Dictionary = {}
	for b_uid in bunnies.keys():
		var b_v: Variant = bunnies[b_uid]
		if b_v is Dictionary:
			used[str((b_v as Dictionary).get("name", ""))] = true

	var unused: Array = []
	for n in pool:
		var ns: String = str(n)
		if not used.has(ns):
			unused.append(ns)
	if not unused.is_empty():
		return str(unused[_rng.randi_range(0, unused.size() - 1)])
	return "%s%d号" % [str(pool[_rng.randi_range(0, pool.size() - 1)]), bunnies.size() + 1]


func _roll_primary_skill_station(hint_station_id: String) -> String:
	# 35% friendly chance to match current station right away
	if not hint_station_id.is_empty() and _rng.randf() < 0.35:
		return hint_station_id
	var all_st: Array = DataRegistry.get_all_station_defs()
	if all_st.is_empty():
		return hint_station_id
	var picked: Dictionary = all_st[_rng.randi_range(0, all_st.size() - 1)] as Dictionary
	return str(picked.get("id", hint_station_id))


func _roll_primary_stars(rarity: String) -> int:
	var min_s: int = 1
	var max_s: int = 5
	var rarities_v: Variant = DataRegistry.bunnies_data.get("rarities", {})
	if rarities_v is Dictionary and (rarities_v as Dictionary).has(rarity):
		var rinfo_v: Variant = (rarities_v as Dictionary)[rarity]
		if rinfo_v is Dictionary:
			min_s = clampi(int((rinfo_v as Dictionary).get("min_stars", 1)), 1, 5)
			max_s = clampi(int((rinfo_v as Dictionary).get("max_stars", 5)), min_s, 5)

	var weights_v: Variant = DataRegistry.bunnies_data.get("star_weights", [0.38, 0.30, 0.18, 0.10, 0.04])
	var weights: Array = weights_v as Array if (weights_v is Array and (weights_v as Array).size() >= 5) else [0.38, 0.30, 0.18, 0.10, 0.04]
	var total_w: float = 0.0
	for s in range(min_s, max_s + 1):
		total_w += maxf(0.01, float(weights[s - 1]))
	var roll: float = _rng.randf() * total_w
	var acc: float = 0.0
	for s in range(min_s, max_s + 1):
		acc += maxf(0.01, float(weights[s - 1]))
		if roll <= acc:
			return s
	return max_s


func _roll_secondary_skills() -> Array:
	var pool_v: Variant = DataRegistry.bunnies_data.get("secondary_skill_pool", [])
	var pool: Array = pool_v as Array if pool_v is Array else []
	if pool.is_empty():
		return []
	var count: int = 1 if _rng.randf() < 0.65 else mini(2, pool.size())
	var indices: Array = []
	for i in range(pool.size()):
		indices.append(i)
	var picked: Array = []
	for _k in range(count):
		if indices.is_empty():
			break
		var pick_pos: int = _rng.randi_range(0, indices.size() - 1)
		var idx: int = int(indices[pick_pos])
		indices.remove_at(pick_pos)
		var entry: Variant = pool[idx]
		if entry is Dictionary:
			picked.append((entry as Dictionary).duplicate(true))
		else:
			picked.append(str(entry))
	return picked


func feed_bunny_candy(bunny_uid: String) -> bool:
	if not bunnies.has(bunny_uid):
		return false
	var cost: int = int(DataRegistry.get_economy_value("feed_candy_sweetness_cost", 10))
	if not EconomyManager.spend_currency("sweetness", cost):
		SignalBus.toast_message.emit("甜蜜点不足（需要 %d）" % cost)
		_play_sfx("error")
		return false

	var xp_gain: int = int(DataRegistry.get_economy_value("candy_feed_heart_xp", 20))
	_add_bunny_heart_xp(bunny_uid, xp_gain)
	StatTracker.increment("bunnies_fed", 1.0)
	_play_sfx("pop")
	return true


func feed_bunny_macaron(bunny_uid: String) -> bool:
	if not bunnies.has(bunny_uid):
		return false
	var paid: bool = false
	if EconomyManager.can_afford_currency("macaron", 1):
		paid = EconomyManager.spend_currency("macaron", 1)
	elif EconomyManager.can_afford_currency("sugar_crystal", 1):
		paid = EconomyManager.spend_currency("sugar_crystal", 1)
	elif EconomyManager.can_afford_currency("star_candy", 50):
		paid = EconomyManager.spend_currency("star_candy", 50)
	if not paid:
		SignalBus.toast_message.emit("星星马卡龙、糖晶或星星糖不足哦！")
		_play_sfx("error")
		return false

	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var stars: int = clampi(int(bunny.get("primary_stars", 1)), 1, 5)
	var mac_xp: int = int(DataRegistry.get_economy_value("macaron_feed_heart_xp", 100))
	if stars < 5:
		bunny["primary_stars"] = stars + 1
		_add_bunny_heart_xp(bunny_uid, mac_xp)
		SignalBus.toast_message.emit("%s 吃下马卡龙，星级升至 %d★！" % [str(bunny.get("name", "小兔")), stars + 1])
	else:
		_add_bunny_heart_xp(bunny_uid, mac_xp * 2)
		SignalBus.toast_message.emit("%s 已满星，获得大量好感度！" % str(bunny.get("name", "小兔")))

	StatTracker.increment("macarons_fed", 1.0)
	_play_sfx("sparkle")
	return true


func _add_bunny_heart_xp(bunny_uid: String, xp_gain: int) -> void:
	if not bunnies.has(bunny_uid):
		return
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var xp: int = int(bunny.get("heart_xp", 0)) + xp_gain
	bunny["heart_xp"] = xp

	var thresholds_v: Variant = DataRegistry.bunnies_data.get("heart_points_array", [0, 20, 50, 100, 200, 400, 800, 1500, 3000, 6000])
	var thresholds: Array = thresholds_v as Array if thresholds_v is Array else [0, 20, 50, 100, 200, 400, 800, 1500, 3000, 6000]
	var new_lv: int = 1
	for i in range(thresholds.size()):
		if xp >= int(thresholds[i]):
			new_lv = i + 1
	bunny["heart_level"] = clampi(new_lv, 1, maxi(1, thresholds.size()))
	SignalBus.bunny_updated.emit(bunny_uid)


func rename_bunny(bunny_uid: String, new_name: String) -> void:
	if not bunnies.has(bunny_uid):
		return
	var cleaned: String = new_name.strip_edges()
	if cleaned.is_empty():
		return
	if cleaned.length() > 16:
		cleaned = cleaned.substr(0, 16)
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	bunny["name"] = cleaned
	SignalBus.bunny_updated.emit(bunny_uid)


func reassign_bunny(bunny_uid: String, target_station_uid: String) -> bool:
	if not bunnies.has(bunny_uid) or not stations.has(target_station_uid):
		return false
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var target_st: Dictionary = stations[target_station_uid] as Dictionary
	var old_st_uid: String = str(bunny.get("assigned_station_uid", ""))
	if old_st_uid == target_station_uid:
		return true

	var displaced_bunny_uid: String = str(target_st.get("bunny_uid", ""))
	target_st["bunny_uid"] = bunny_uid
	bunny["assigned_station_uid"] = target_station_uid

	if not displaced_bunny_uid.is_empty() and displaced_bunny_uid != bunny_uid and bunnies.has(displaced_bunny_uid):
		var displaced: Dictionary = bunnies[displaced_bunny_uid] as Dictionary
		displaced["assigned_station_uid"] = old_st_uid
		if not old_st_uid.is_empty() and stations.has(old_st_uid):
			(stations[old_st_uid] as Dictionary)["bunny_uid"] = displaced_bunny_uid
		SignalBus.bunny_updated.emit(displaced_bunny_uid)
	elif not old_st_uid.is_empty() and stations.has(old_st_uid):
		(stations[old_st_uid] as Dictionary)["bunny_uid"] = ""

	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("click")
	return true


func reroll_bunny_talent(bunny_uid: String, use_ticket: bool = true) -> Dictionary:
	if not bunnies.has(bunny_uid):
		return {"ok": false, "reason": "missing_bunny"}
	if not _pay_reroll_cost(use_ticket):
		SignalBus.toast_message.emit("占卜券和星星糖不足哦！")
		_play_sfx("error")
		return {"ok": false, "reason": "insufficient_currency"}

	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var assigned_st_uid: String = str(bunny.get("assigned_station_uid", ""))
	var hint_sid: String = ""
	if stations.has(assigned_st_uid):
		hint_sid = str((stations[assigned_st_uid] as Dictionary).get("station_id", ""))

	var new_sid: String = _roll_primary_skill_station(hint_sid)
	var new_stars: int = _roll_primary_stars(str(bunny.get("rarity", "N")))
	var new_sec: Array = _roll_secondary_skills()
	bunny["primary_skill_station_id"] = new_sid
	bunny["primary_stars"] = new_stars
	bunny["secondary_skills"] = new_sec

	StatTracker.increment("talent_rerolls", 1.0)
	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("sparkle")
	return {
		"ok": true,
		"primary_skill_station_id": new_sid,
		"primary_stars": new_stars,
		"secondary_skills": new_sec,
	}


func reroll_bunny_breed(bunny_uid: String, use_ticket: bool = true) -> Dictionary:
	if not bunnies.has(bunny_uid):
		return {"ok": false, "reason": "missing_bunny"}
	if not _pay_reroll_cost(use_ticket):
		SignalBus.toast_message.emit("占卜券和星星糖不足哦！")
		_play_sfx("error")
		return {"ok": false, "reason": "insufficient_currency"}

	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var cur_breed: String = str(bunny.get("breed_id", ""))
	var next_breed: Dictionary = _roll_random_breed(cur_breed)
	var new_breed_id: String = str(next_breed.get("id", cur_breed))
	var new_rarity: String = str(next_breed.get("rarity", "N"))
	bunny["breed_id"] = new_breed_id
	bunny["rarity"] = new_rarity

	StatTracker.increment("breed_rerolls", 1.0)
	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("sparkle")
	return {
		"ok": true,
		"breed_id": new_breed_id,
		"rarity": new_rarity,
	}


func _pay_reroll_cost(use_ticket: bool) -> bool:
	if use_ticket and EconomyManager.can_afford_currency("divination_ticket", 1):
		return EconomyManager.spend_currency("divination_ticket", 1)
	var star_cost: int = int(DataRegistry.get_economy_value("reroll_star_candy_cost", 50))
	return EconomyManager.spend_currency("star_candy", star_cost)


# --- v3.0 5-Mode Starlight Observatory ---

func reroll_bunny_observatory(
	bunny_uid: String,
	mode: int,
	lock_primary: bool = false,
	lock_sub: bool = false,
	specific_breed_id: String = ""
) -> Dictionary:
	if not bunnies.has(bunny_uid):
		return {"ok": false, "reason": "missing_bunny"}

	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var cur_breed: String = str(bunny.get("breed_id", ""))
	var assigned_st_uid: String = str(bunny.get("assigned_station_uid", ""))
	var hint_sid: String = ""
	if stations.has(assigned_st_uid):
		hint_sid = str((stations[assigned_st_uid] as Dictionary).get("station_id", ""))

	match mode:
		0:
			# Mode 0: Reroll Breed + Skill (1 ticket or 30 Star Candy)
			if not _pay_observatory_cost(true, 30, 0):
				SignalBus.toast_message.emit("占卜券和星星糖不足（需 1 占卜券或 30 星星糖）")
				_play_sfx("error")
				return {"ok": false, "reason": "insufficient_currency"}
			var next_b0: Dictionary = _roll_random_breed(cur_breed)
			bunny["breed_id"] = str(next_b0.get("id", cur_breed))
			bunny["rarity"] = str(next_b0.get("rarity", "common"))
			bunny["primary_skill_station_id"] = _roll_primary_skill_station(hint_sid)
			bunny["primary_stars"] = _roll_primary_stars(str(bunny["rarity"]))
			bunny["secondary_skills"] = _roll_secondary_skills()
			StatTracker.increment("breed_rerolls", 1.0)
			StatTracker.increment("talent_rerolls", 1.0)

		1:
			# Mode 1: Reroll Breed Only, keep skill (1 ticket or 35 Star Candy)
			if not _pay_observatory_cost(true, 35, 0):
				SignalBus.toast_message.emit("占卜券和星星糖不足（需 1 占卜券或 35 星星糖）")
				_play_sfx("error")
				return {"ok": false, "reason": "insufficient_currency"}
			var next_b1: Dictionary = _roll_random_breed(cur_breed)
			bunny["breed_id"] = str(next_b1.get("id", cur_breed))
			bunny["rarity"] = str(next_b1.get("rarity", "common"))
			StatTracker.increment("breed_rerolls", 1.0)

		2:
			# Mode 2: Reroll Skill Only, optional lock_primary or lock_sub (1 ticket or 40 Star Candy, +25 per lock)
			if lock_primary and lock_sub:
				SignalBus.toast_message.emit("主技能与副技能不能同时锁定哦！")
				_play_sfx("error")
				return {"ok": false, "reason": "all_locked"}
			var lock_count: int = (1 if lock_primary else 0) + (1 if lock_sub else 0)
			var lock_surcharge: int = lock_count * 25
			if not _pay_observatory_cost(true, 40, lock_surcharge):
				SignalBus.toast_message.emit("占卜券或星星糖不足（锁定需额外 +%d 星星糖）" % lock_surcharge)
				_play_sfx("error")
				return {"ok": false, "reason": "insufficient_currency"}
			if not lock_primary:
				bunny["primary_skill_station_id"] = _roll_primary_skill_station(hint_sid)
				bunny["primary_stars"] = _roll_primary_stars(str(bunny.get("rarity", "common")))
			if not lock_sub:
				bunny["secondary_skills"] = _roll_secondary_skills()
			StatTracker.increment("talent_rerolls", 1.0)

		3:
			# Mode 3: Specific Breed Select Ticket (80 Star Candy)
			var target_def: Dictionary = DataRegistry.get_breed_def(specific_breed_id)
			if target_def.is_empty():
				return {"ok": false, "reason": "invalid_breed"}
			if not EconomyManager.spend_currency("star_candy", 80):
				SignalBus.toast_message.emit("指定兔兔品种需要 80 星星糖哦！")
				_play_sfx("error")
				return {"ok": false, "reason": "insufficient_currency"}
			bunny["breed_id"] = specific_breed_id
			bunny["rarity"] = str(target_def.get("rarity", "rare"))
			StatTracker.increment("breed_rerolls", 1.0)

		4:
			# Mode 4: Limited Seasonal Rare Breed Roll (60 Star Candy -> guaranteed Epic/Legendary!)
			if not EconomyManager.spend_currency("star_candy", 60):
				SignalBus.toast_message.emit("星夜限定稀有占卜需要 60 星星糖哦！")
				_play_sfx("error")
				return {"ok": false, "reason": "insufficient_currency"}
			var rare_pool: Array = []
			for b_v in DataRegistry.get_all_breed_defs():
				if b_v is Dictionary:
					var bd: Dictionary = b_v as Dictionary
					var rk: String = str(bd.get("rarity", "")).to_lower()
					if (rk == "epic" or rk == "legendary") and str(bd.get("id", "")) != cur_breed:
						rare_pool.append(bd)
			if rare_pool.is_empty():
				for b_v in DataRegistry.get_all_breed_defs():
					if b_v is Dictionary:
						var rk2: String = str((b_v as Dictionary).get("rarity", "")).to_lower()
						if rk2 == "epic" or rk2 == "legendary":
							rare_pool.append(b_v)
			var chosen_rare: Dictionary = rare_pool[_rng.randi_range(0, rare_pool.size() - 1)] as Dictionary if not rare_pool.is_empty() else _roll_random_breed(cur_breed)
			bunny["breed_id"] = str(chosen_rare.get("id", cur_breed))
			bunny["rarity"] = str(chosen_rare.get("rarity", "epic"))
			StatTracker.increment("breed_rerolls", 1.0)

		_:
			return {"ok": false, "reason": "invalid_mode"}

	StatTracker.increment("observatory_rerolls", 1.0)
	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("sparkle")
	return {
		"ok": true,
		"mode": mode,
		"bunny_uid": bunny_uid,
		"breed_id": str(bunny.get("breed_id", "")),
		"rarity": str(bunny.get("rarity", "")),
		"primary_skill_station_id": str(bunny.get("primary_skill_station_id", "")),
		"primary_stars": int(bunny.get("primary_stars", 1)),
		"secondary_skills": (bunny.get("secondary_skills", []) as Array).duplicate(true),
	}


func _pay_observatory_cost(allow_ticket: bool, base_stars: int, extra_lock_stars: int) -> bool:
	if allow_ticket and EconomyManager.can_afford_currency("divination_ticket", 1):
		if extra_lock_stars > 0:
			if not EconomyManager.can_afford_currency("star_candy", extra_lock_stars):
				return false
			EconomyManager.spend_currency("star_candy", extra_lock_stars)
		return EconomyManager.spend_currency("divination_ticket", 1)
	var total_stars: int = base_stars + extra_lock_stars
	return EconomyManager.spend_currency("star_candy", total_stars)


# --- v3.0 Fishing Pond & Sweet Aquarium ---

func cast_and_catch_fish() -> Dictionary:
	if fishing_baits <= 0:
		SignalBus.toast_message.emit("鱼饵用完啦，可以免费补充或稍等恢复哦！")
		_play_sfx("error")
		return {"ok": false, "reason": "no_baits"}
	var all_fish: Array = DataRegistry.get_all_fish_defs()
	if all_fish.is_empty():
		return {"ok": false, "reason": "no_fish_defs"}

	fishing_baits -= 1
	var total_w: float = 0.0
	var weights: Array = []
	var luck_boost: float = 1.0 + float(maxi(0, pond_level - 1)) * 0.08
	for f_v in all_fish:
		if not (f_v is Dictionary):
			weights.append(0.0)
			continue
		var fd: Dictionary = f_v as Dictionary
		var w: float = maxf(0.5, float(fd.get("weight", 10.0)))
		var rar: String = str(fd.get("rarity", "common"))
		if rar != "common":
			w *= luck_boost
		weights.append(w)
		total_w += w

	var roll: float = _rng.randf() * total_w
	var acc: float = 0.0
	var picked: Dictionary = all_fish[0] as Dictionary
	for i in range(all_fish.size()):
		acc += float(weights[i])
		if roll <= acc:
			picked = all_fish[i] as Dictionary
			break

	var fid: String = str(picked.get("id", "fish_sugar_minnow"))
	var is_new: bool = not bool(fish_discovered.get(fid, false))
	fish_discovered[fid] = true
	fish_inventory[fid] = int(fish_inventory.get(fid, 0)) + 1

	var rar_str: String = str(picked.get("rarity", "common"))
	var xp_gain: int = 5
	match rar_str:
		"rare":
			xp_gain = 12
		"epic":
			xp_gain = 25
		"legendary":
			xp_gain = 50
	pond_xp += xp_gain
	while pond_level < 20 and pond_xp >= pond_level * 30:
		pond_xp -= pond_level * 30
		pond_level += 1

	StatTracker.increment("fish_caught", 1.0)
	SignalBus.fish_caught.emit(fid, is_new)
	SignalBus.aquarium_updated.emit()
	_play_sfx("fish_splash")
	return {
		"ok": true,
		"fish_id": fid,
		"name": str(picked.get("name", fid)),
		"rarity": rar_str,
		"heart_exp": int(picked.get("heart_exp", 5)),
		"is_new": is_new,
		"baits_left": fishing_baits,
		"pond_level": pond_level,
		"pond_xp": pond_xp,
		"fish_def": picked,
	}


func refill_fishing_baits(free_ad: bool = true) -> int:
	if not free_ad:
		if not EconomyManager.spend_currency("star_candy", 20):
			SignalBus.toast_message.emit("星星糖不足（需要 20 星星糖）")
			_play_sfx("error")
			return 0
	var max_b: int = int(DataRegistry.fish_config.get("max_baits", 10))
	var add_b: int = int(DataRegistry.fish_config.get("daily_free_baits", 5))
	fishing_baits = mini(max_b, fishing_baits + add_b)
	SignalBus.aquarium_updated.emit()
	_play_sfx("pop")
	return fishing_baits


func place_fish_in_aquarium(fish_id: String) -> bool:
	var have: int = int(fish_inventory.get(fish_id, 0))
	if have <= 0 or DataRegistry.get_fish_def(fish_id).is_empty():
		return false
	var max_f: int = int(DataRegistry.fish_config.get("aquarium_max_fish", 80))
	if aquarium_fish.size() >= max_f:
		SignalBus.toast_message.emit("甜蜜水族馆已经住满 %d 条小鱼啦！" % max_f)
		_play_sfx("error")
		return false
	if have <= 1:
		fish_inventory.erase(fish_id)
	else:
		fish_inventory[fish_id] = have - 1
	aquarium_fish.append({
		"fish_id": fish_id,
		"uid": _next_uid("aqf"),
	})
	SignalBus.aquarium_updated.emit()
	_play_sfx("pop")
	return true


func remove_fish_from_aquarium(uid: String) -> bool:
	for i in range(aquarium_fish.size()):
		var entry_v: Variant = aquarium_fish[i]
		if entry_v is Dictionary and str((entry_v as Dictionary).get("uid", "")) == uid:
			var fid: String = str((entry_v as Dictionary).get("fish_id", ""))
			aquarium_fish.remove_at(i)
			if not fid.is_empty():
				fish_inventory[fid] = int(fish_inventory.get(fid, 0)) + 1
			SignalBus.aquarium_updated.emit()
			return true
	return false


func set_aquarium_bunnies(uids: Array) -> void:
	var max_b: int = int(DataRegistry.fish_config.get("aquarium_max_bunnies", 3))
	var cleaned: Array = []
	for u_v in uids:
		var buid: String = str(u_v)
		if bunnies.has(buid) and not cleaned.has(buid):
			cleaned.append(buid)
			if cleaned.size() >= max_b:
				break
	aquarium_bunnies = cleaned
	SignalBus.aquarium_updated.emit()


func feed_fish_to_bunny(bunny_uid: String, fish_id: String) -> Dictionary:
	if not bunnies.has(bunny_uid):
		return {"ok": false, "reason": "missing_bunny"}
	var have: int = int(fish_inventory.get(fish_id, 0))
	if have <= 0:
		return {"ok": false, "reason": "no_fish"}
	var fdef: Dictionary = DataRegistry.get_fish_def(fish_id)
	if fdef.is_empty():
		return {"ok": false, "reason": "unknown_fish"}

	if have <= 1:
		fish_inventory.erase(fish_id)
	else:
		fish_inventory[fish_id] = have - 1

	var old_heart: int = int((bunnies[bunny_uid] as Dictionary).get("heart_level", 1))
	var xp_gain: int = maxi(1, int(fdef.get("heart_exp", 5)))
	_add_bunny_heart_xp(bunny_uid, xp_gain)
	var new_heart: int = int((bunnies[bunny_uid] as Dictionary).get("heart_level", 1))

	StatTracker.increment("bunnies_fed", 1.0)
	SignalBus.aquarium_updated.emit()
	_play_sfx("pop")
	return {
		"ok": true,
		"bunny_uid": bunny_uid,
		"fish_id": fish_id,
		"xp_gained": xp_gain,
		"old_heart_level": old_heart,
		"heart_level": new_heart,
		"leveled_up": new_heart > old_heart,
	}


func unlock_penguin_angler() -> bool:
	if penguin_angler_unlocked:
		return true
	var cost: int = int(DataRegistry.get_economy_value("penguin_angler_unlock_stars", 120))
	if not EconomyManager.spend_currency("star_candy", cost):
		SignalBus.toast_message.emit("星星糖不足（需要 %d 星星糖）" % cost)
		_play_sfx("error")
		return false
	penguin_angler_unlocked = true
	SignalBus.aquarium_updated.emit()
	SignalBus.toast_message.emit("企鹅钓鱼助手已就位！会自动帮你钓糖果小鱼！")
	_play_sfx("unlock")
	return true


# --- v3.0 Mini-Pet Friends ---

func unlock_pet(pet_id: String, free: bool = false) -> bool:
	var pdef: Dictionary = DataRegistry.get_pet_def(pet_id)
	if pdef.is_empty():
		return false
	if bool(owned_pets.get(pet_id, false)):
		return true
	if not free:
		var cost: int = maxi(0, int(pdef.get("unlock_cost_stars", 80)))
		if cost > 0 and not EconomyManager.spend_currency("star_candy", cost):
			SignalBus.toast_message.emit("星星糖不足（需要 %d 星星糖）" % cost)
			_play_sfx("error")
			return false
	owned_pets[pet_id] = true
	StatTracker.increment("pets_unlocked", 1.0)
	SignalBus.pet_updated.emit("")
	_play_sfx("sparkle")
	return true


func equip_pet(bunny_uid: String, slot_idx: int, pet_id: String) -> bool:
	if not bunnies.has(bunny_uid) or (slot_idx != 0 and slot_idx != 1):
		return false
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	_normalize_bunny_v3_slots(bunny)

	var req_heart: int = int(DataRegistry.pets_config.get("heart_unlock_pet_slot_2", 5))
	if slot_idx == 1 and int(bunny.get("heart_level", 1)) < req_heart:
		SignalBus.toast_message.emit("需要好感度达到 ♥%d 才能解锁第 2 个小伙伴槽位哦！" % req_heart)
		_play_sfx("error")
		return false

	var pets_arr: Array = bunny["pets"] as Array
	if pet_id.is_empty():
		pets_arr[slot_idx] = ""
		bunny["pets"] = pets_arr
		SignalBus.pet_updated.emit(bunny_uid)
		SignalBus.bunny_updated.emit(bunny_uid)
		return true

	if not bool(owned_pets.get(pet_id, false)):
		SignalBus.toast_message.emit("尚未拥有该迷你小伙伴哦！")
		_play_sfx("error")
		return false

	# Each pet follows one bunny at a time; cleanly unequip from previous holder if any
	for other_uid in bunnies.keys():
		var ob_v: Variant = bunnies[other_uid]
		if not (ob_v is Dictionary):
			continue
		var ob: Dictionary = ob_v as Dictionary
		_normalize_bunny_v3_slots(ob)
		var opets: Array = ob["pets"] as Array
		var changed_other: bool = false
		for s in range(2):
			if str(opets[s]) == pet_id and not (str(other_uid) == bunny_uid and s == slot_idx):
				opets[s] = ""
				changed_other = true
		if changed_other and str(other_uid) != bunny_uid:
			ob["pets"] = opets
			SignalBus.pet_updated.emit(str(other_uid))

	pets_arr[slot_idx] = pet_id
	bunny["pets"] = pets_arr
	SignalBus.pet_updated.emit(bunny_uid)
	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("pop")
	return true


func get_bunny_pets(bunny_uid: String) -> Array:
	if not bunnies.has(bunny_uid):
		return ["", ""]
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	_normalize_bunny_v3_slots(bunny)
	return (bunny["pets"] as Array).duplicate()


# --- v3.0 Claw Machine ---

func consume_claw_attempt() -> bool:
	if claw_attempts <= 0:
		SignalBus.toast_message.emit("夹娃娃次数已用完，可以免费补充或稍等恢复哦！")
		_play_sfx("error")
		return false
	claw_attempts -= 1
	StatTracker.increment("claw_plays", 1.0)
	SignalBus.claw_machine_updated.emit()
	_play_sfx("claw_grab")
	return true


func refill_claw_attempts() -> int:
	claw_attempts = mini(10, claw_attempts + 5)
	SignalBus.claw_machine_updated.emit()
	_play_sfx("pop")
	return claw_attempts


func grant_claw_capsule_reward(capsule_kind: String) -> Array:
	var kind: String = capsule_kind.to_lower()
	var granted: Array = []
	match kind:
		"gold":
			granted = RewardPipeline.grant([{"type": "gold_hours", "amount": 0.25}], "claw_machine")
		"decor", "furniture":
			granted = RewardPipeline.grant([{"type": "decor_points", "amount": 45}], "claw_machine")
		"sweetness", "recipe":
			var sw_ps: BigNumber = EconomyManager.get_total_sweetness_per_sec()
			var sw_amt: BigNumber = sw_ps.mul_float(900.0)
			var min_sw: BigNumber = BigNumber.from_float(150.0)
			if sw_amt.lt(min_sw):
				sw_amt = min_sw
			EconomyManager.add_sweetness(sw_amt)
			granted = [{
				"type": "sweetness",
				"id": "sweetness",
				"amount": sw_amt.to_dict(),
				"display": sw_amt.to_short_string(),
				"label": "+%s 甜蜜值" % sw_amt.to_short_string(),
			}]
			SignalBus.reward_granted.emit(granted, "claw_machine")
		"star_candy", "gem", "rare":
			granted = RewardPipeline.grant([{"type": "star_candy", "amount": 25}], "claw_machine")
		"epic", "golden", "jackpot":
			granted = RewardPipeline.grant([
				{"type": "star_candy", "amount": 50},
				{"type": "decor_points", "amount": 60},
			], "claw_machine")
		_:
			granted = RewardPipeline.grant([
				{"type": "decor_points", "amount": 30},
				{"type": "star_candy", "amount": 10},
			], "claw_machine")
	SignalBus.claw_machine_updated.emit()
	_play_sfx("sparkle")
	return granted


func unlock_redpanda_claw() -> bool:
	if redpanda_claw_unlocked:
		return true
	var cost: int = int(DataRegistry.get_economy_value("redpanda_claw_unlock_stars", 120))
	if not EconomyManager.spend_currency("star_candy", cost):
		SignalBus.toast_message.emit("星星糖不足（需要 %d 星星糖）" % cost)
		_play_sfx("error")
		return false
	redpanda_claw_unlocked = true
	SignalBus.claw_machine_updated.emit()
	SignalBus.toast_message.emit("小熊猫抓娃娃助手已上岗！会自动为你抓取扭蛋胶囊！")
	_play_sfx("unlock")
	return true


# --- v3.0 3-Choice Bunny Gift Box & Bunny Play ---

func roll_bunny_gift_choices() -> Array:
	var unowned_pets: Array = []
	for p_v in DataRegistry.get_all_pet_defs():
		if p_v is Dictionary:
			var pd: Dictionary = p_v as Dictionary
			var pid: String = str(pd.get("id", ""))
			var rar: String = str(pd.get("rarity", "common"))
			if not bool(owned_pets.get(pid, false)) and (rar == "common" or rar == "rare"):
				unowned_pets.append(pd)

	var lucky_bundle: Dictionary = {}
	if not unowned_pets.is_empty() and _rng.randf() < 0.35:
		var pick_pet: Dictionary = unowned_pets[_rng.randi_range(0, unowned_pets.size() - 1)] as Dictionary
		lucky_bundle = {
			"title": "迷你小伙伴：%s" % str(pick_pet.get("name", "糖果小伙伴")),
			"icon": "pet",
			"rarity": "epic",
			"rewards": [{"type": "pet", "id": str(pick_pet.get("id", "pet_sugar_hedgehog")), "amount": 1}],
		}
	else:
		lucky_bundle = {
			"title": "星星幸运礼袋",
			"icon": "ticket",
			"rarity": "rare",
			"rewards": [
				{"type": "star_candy", "amount": 35},
				{"type": "divination_ticket", "amount": 1},
			],
		}

	var choices: Array = [
		{
			"title": "暖心糖果金币罐",
			"icon": "gold",
			"rarity": "common",
			"rewards": [{"type": "gold_hours", "amount": 0.35}],
		},
		{
			"title": "甜梦装饰礼盒",
			"icon": "decor",
			"rarity": "rare",
			"rewards": [
				{"type": "decor_points", "amount": 55},
				{"type": "sweetness", "amount": 180},
			],
		},
		lucky_bundle,
	]

	# Fisher-Yates shuffle so the lucky box position varies naturally
	for i in range(choices.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = choices[i]
		choices[i] = choices[j]
		choices[j] = tmp

	for idx in range(choices.size()):
		(choices[idx] as Dictionary)["index"] = idx
	return choices


func claim_bunny_gift(choices: Array, pick_index: int, claim_all: bool = false) -> Array:
	if choices.is_empty():
		return []
	var selected_bundles: Array = []
	if claim_all:
		selected_bundles = choices
	else:
		var safe_idx: int = clampi(pick_index, 0, choices.size() - 1)
		selected_bundles = [choices[safe_idx]]

	var pipeline_specs: Array = []
	var special_granted: Array = []
	for bundle_v in selected_bundles:
		if not (bundle_v is Dictionary):
			continue
		var rw_v: Variant = (bundle_v as Dictionary).get("rewards", [])
		if not (rw_v is Array):
			continue
		for spec_v in (rw_v as Array):
			if not (spec_v is Dictionary):
				continue
			var spec: Dictionary = spec_v as Dictionary
			if str(spec.get("type", "")) == "pet":
				var pid: String = str(spec.get("id", ""))
				if not pid.is_empty() and not bool(owned_pets.get(pid, false)):
					unlock_pet(pid, true)
					var pdef: Dictionary = DataRegistry.get_pet_def(pid)
					special_granted.append({
						"type": "pet",
						"id": pid,
						"amount": 1,
						"label": "获得新小伙伴：%s" % str(pdef.get("name", pid)),
					})
				else:
					pipeline_specs.append({"type": "star_candy", "amount": 40})
			else:
				pipeline_specs.append(spec)

	var granted: Array = RewardPipeline.grant(pipeline_specs, "bunny_gift") if not pipeline_specs.is_empty() else []
	for sg in special_granted:
		granted.append(sg)
	if not special_granted.is_empty() and pipeline_specs.is_empty():
		SignalBus.reward_granted.emit(granted, "bunny_gift")
	StatTracker.increment("bunny_gifts_claimed", 1.0)
	_play_sfx("gift_open")
	return granted


func complete_bunny_play(bunny_uid: String, score_pct: float) -> Array:
	var clamped: float = clampf(score_pct, 0.0, 1.0)
	if bunnies.has(bunny_uid):
		var heart_gain: int = int(round(10.0 + 30.0 * clamped))
		_add_bunny_heart_xp(bunny_uid, heart_gain)
	var specs: Array = [
		{"type": "star_candy", "amount": int(round(8.0 + 22.0 * clamped))},
		{"type": "decor_points", "amount": int(round(15.0 + 35.0 * clamped))},
	]
	if clamped >= 0.8:
		specs.append({"type": "gold_hours", "amount": 0.15})
	var granted: Array = RewardPipeline.grant(specs, "bunny_play")
	StatTracker.increment("bunny_plays_completed", 1.0)
	_play_sfx("sparkle")
	return granted


# --- Furniture Shop & Mini-Room ---

func buy_furniture(furniture_id: String) -> bool:
	var fdef: Dictionary = DataRegistry.get_furniture_def(furniture_id)
	if fdef.is_empty():
		return false
	var cost: int = maxi(0, int(fdef.get("cost_decor", 30)))
	if not EconomyManager.spend_currency("decor_points", cost):
		SignalBus.toast_message.emit("装饰币不足（需要 %d）" % cost)
		_play_sfx("error")
		return false

	owned_furniture[furniture_id] = int(owned_furniture.get(furniture_id, 0)) + 1
	StatTracker.increment("furniture_bought", 1.0)
	SignalBus.toast_message.emit("购买家具成功：%s" % str(fdef.get("name", furniture_id)))
	_play_sfx("coin")
	return true


func refresh_furniture_shop(via_ad: bool = false) -> bool:
	_check_daily_reset()
	if via_ad:
		var daily_limit: int = int(DataRegistry.get_economy_value("furniture_shop_daily_ad_limit", 5))
		if furniture_shop_ad_refreshes_today >= daily_limit:
			SignalBus.toast_message.emit("今日广告刷新次数已用完啦")
			_play_sfx("error")
			return false
		furniture_shop_ad_refreshes_today += 1

	var all_furn: Array = DataRegistry.get_all_furniture_defs()
	var pool: Array = []
	for f_v in all_furn:
		if f_v is Dictionary:
			pool.append(str((f_v as Dictionary).get("id", "")))

	furniture_shop_items.clear()
	var max_items: int = mini(6, pool.size())
	while furniture_shop_items.size() < max_items and not pool.is_empty():
		var idx: int = _rng.randi_range(0, pool.size() - 1)
		var fid: String = str(pool[idx])
		pool.remove_at(idx)
		if not fid.is_empty():
			furniture_shop_items.append(fid)

	var refresh_sec: int = int(DataRegistry.get_economy_value("furniture_shop_refresh_seconds", 3600))
	furniture_shop_refresh_at = int(Time.get_unix_time_from_system()) + refresh_sec
	SignalBus.furniture_shop_refreshed.emit()
	return true


func place_room_furniture(bunny_uid: String, slot: String, furniture_id: String) -> void:
	if not bunnies.has(bunny_uid) or slot.is_empty():
		return
	var bunny: Dictionary = bunnies[bunny_uid] as Dictionary
	var rf_v: Variant = bunny.get("room_furniture", {})
	var rf: Dictionary = rf_v as Dictionary if rf_v is Dictionary else {}

	if furniture_id.is_empty():
		rf[slot] = ""
	else:
		if int(owned_furniture.get(furniture_id, 0)) <= 0:
			SignalBus.toast_message.emit("尚未拥有该家具哦！")
			_play_sfx("error")
			return
		rf[slot] = furniture_id

	bunny["room_furniture"] = rf
	SignalBus.room_furniture_changed.emit(bunny_uid)
	SignalBus.bunny_updated.emit(bunny_uid)
	_play_sfx("pop")


# --- Gacha & Collectibles ---

func pull_gacha(count: int = 1) -> Array:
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

	var pity_threshold: int = maxi(1, int(DataRegistry.gacha_data.get("pity_threshold", 10)))
	var pity_min_rarity: String = str(DataRegistry.gacha_data.get("pity_min_rarity", "epic"))
	var pools_v: Variant = DataRegistry.gacha_data.get("pools", [])
	var pools: Array = pools_v as Array if pools_v is Array else []
	if pools.is_empty():
		return []

	var pity_pools: Array = _get_pity_pools(pools, pity_min_rarity)
	var results: Array = []

	for _i in range(pulls):
		gacha_pity_counter += 1
		var chosen_pool: Dictionary = {}
		if gacha_pity_counter >= pity_threshold:
			chosen_pool = _roll_gacha_pool(pity_pools)
			gacha_pity_counter = 0
		else:
			chosen_pool = _roll_gacha_pool(pools)
			if _is_pool_in_list(chosen_pool, pity_pools):
				gacha_pity_counter = 0

		var item_spec: Dictionary = _pick_reward_spec_from_pool(chosen_pool)
		if item_spec.is_empty():
			continue

		var granted_arr: Array = RewardPipeline.grant([item_spec], "gacha")
		var g_item: Dictionary = granted_arr[0] as Dictionary if not granted_arr.is_empty() else {}
		var item_type: String = str(item_spec.get("type", "collectible"))
		var item_id: String = str(item_spec.get("id", ""))
		var cdef: Dictionary = DataRegistry.get_collectible_def(item_id) if item_type == "collectible" else {}
		var display_name: String = str(item_spec.get("name", cdef.get("name", g_item.get("label", item_id))))
		results.append({
			"type": item_type,
			"id": item_id,
			"collectible_id": item_id if item_type == "collectible" else "",
			"name": display_name,
			"amount": int(item_spec.get("amount", 1)),
			"rarity": str(cdef.get("rarity", chosen_pool.get("rarity", "common"))),
			"is_duplicate": bool(g_item.get("is_duplicate", false)),
			"level": int(g_item.get("level", 1)),
			"shards": int(g_item.get("shards", 0)),
			"label": str(g_item.get("label", display_name)),
			"def": cdef,
		})

	StatTracker.increment("gacha_pulls", float(pulls))
	_play_sfx("sparkle")
	return results


func _get_pity_pools(pools: Array, pity_min_rarity: String) -> Array:
	var rank_order: Dictionary = {
		"common": 1, "n": 1,
		"rare": 2, "r": 2,
		"epic": 3, "sr": 3,
		"legendary": 4, "ssr": 4,
	}
	var min_rank: int = int(rank_order.get(pity_min_rarity.to_lower(), 3))
	var qualifying: Array = []
	for p_v in pools:
		if p_v is Dictionary:
			var r_str: String = str((p_v as Dictionary).get("rarity", "")).to_lower()
			if int(rank_order.get(r_str, 0)) >= min_rank:
				qualifying.append(p_v)
	if not qualifying.is_empty():
		return qualifying
	return [_find_top_gacha_pool(pools)]


func _is_pool_in_list(pool: Dictionary, list: Array) -> bool:
	var target_r: String = str(pool.get("rarity", ""))
	for p_v in list:
		if p_v is Dictionary and str((p_v as Dictionary).get("rarity", "")) == target_r:
			return true
	return false


func _find_top_gacha_pool(pools: Array) -> Dictionary:
	for p_v in pools:
		if p_v is Dictionary:
			var r_str: String = str((p_v as Dictionary).get("rarity", "")).to_lower()
			if r_str == "legendary" or r_str == "ssr":
				return p_v as Dictionary
	var rarest: Dictionary = pools[0] as Dictionary
	var lowest_w: float = float(rarest.get("weight", 100.0))
	for p_v in pools:
		if p_v is Dictionary:
			var pdict: Dictionary = p_v as Dictionary
			var w: float = float(pdict.get("weight", 100.0))
			if w < lowest_w:
				lowest_w = w
				rarest = pdict
	return rarest


func _roll_gacha_pool(pools: Array) -> Dictionary:
	var total_w: float = 0.0
	for p_v in pools:
		if p_v is Dictionary:
			total_w += maxf(0.1, float((p_v as Dictionary).get("weight", 1.0)))
	var roll: float = _rng.randf() * total_w
	var acc: float = 0.0
	for p_v in pools:
		if p_v is Dictionary:
			var pdict: Dictionary = p_v as Dictionary
			acc += maxf(0.1, float(pdict.get("weight", 1.0)))
			if roll <= acc:
				return pdict
	return pools[pools.size() - 1] as Dictionary


func _pick_reward_spec_from_pool(pool: Dictionary) -> Dictionary:
	var items_v: Variant = pool.get("items", [])
	var items: Array = items_v as Array if items_v is Array else []
	if not items.is_empty():
		var chosen: Variant = items[_rng.randi_range(0, items.size() - 1)]
		if chosen is Dictionary:
			var cdict: Dictionary = (chosen as Dictionary).duplicate(true)
			if not cdict.has("type"):
				cdict["type"] = "collectible"
			if not cdict.has("amount"):
				cdict["amount"] = 1
			return cdict
		return {"type": "collectible", "id": str(chosen), "amount": 1}

	# Fallback: match collectibles by pool rarity
	var target_r: String = str(pool.get("rarity", ""))
	var matching: Array = []
	for c_v in DataRegistry.get_all_collectible_defs():
		if c_v is Dictionary and (target_r.is_empty() or str((c_v as Dictionary).get("rarity", "")) == target_r):
			matching.append(str((c_v as Dictionary).get("id", "")))
	if not matching.is_empty():
		return {"type": "collectible", "id": str(matching[_rng.randi_range(0, matching.size() - 1)]), "amount": 1}
	var all_cols: Array = DataRegistry.get_all_collectible_defs()
	if not all_cols.is_empty():
		var fid: String = str((all_cols[_rng.randi_range(0, all_cols.size() - 1)] as Dictionary).get("id", ""))
		return {"type": "collectible", "id": fid, "amount": 1}
	return {}


func grant_collectible(collectible_id: String, amount: int = 1) -> Dictionary:
	var qty: int = maxi(1, amount)
	var is_dup: bool = owned_collectibles.has(collectible_id)
	var entry: Dictionary = {}
	if not is_dup:
		entry = {
			"count": qty,
			"level": 1,
			"shards": maxi(0, qty - 1),
		}
		owned_collectibles[collectible_id] = entry
	else:
		entry = owned_collectibles[collectible_id] as Dictionary
		entry["count"] = int(entry.get("count", 1)) + qty
		entry["shards"] = int(entry.get("shards", 0)) + qty

	# Duplicate shards automatically level up collectibles!
	var lv: int = maxi(1, int(entry.get("level", 1)))
	var shards: int = int(entry.get("shards", 0))
	var needed: int = lv * 2
	while shards >= needed:
		shards -= needed
		lv += 1
		needed = lv * 2
	entry["level"] = lv
	entry["shards"] = shards

	SignalBus.collectible_unlocked.emit(collectible_id, is_dup)
	return {
		"collectible_id": collectible_id,
		"is_duplicate": is_dup,
		"level": lv,
		"shards": shards,
		"count": int(entry["count"]),
	}


func get_collection_multiplier() -> float:
	var bonus_sum: float = 0.0
	for cid in owned_collectibles.keys():
		var entry_v: Variant = owned_collectibles[cid]
		if not (entry_v is Dictionary):
			continue
		var lv: int = maxi(1, int((entry_v as Dictionary).get("level", 1)))
		var cdef: Dictionary = DataRegistry.get_collectible_def(str(cid))
		var base_b: float = float(cdef.get("bonus_mult", 1.05))
		var step: float = (base_b - 1.0) if base_b >= 1.0 else base_b
		bonus_sum += maxf(0.0, step) * float(lv)
	return 1.0 + bonus_sum


# --- Photo Studio ---

func record_photo(photo_path: String, bunny_uid: String, frame_id: String) -> Dictionary:
	_check_daily_reset()
	var bunny_name: String = "糖果小兔"
	if bunnies.has(bunny_uid):
		bunny_name = str((bunnies[bunny_uid] as Dictionary).get("name", bunny_name))

	var meta: Dictionary = {
		"id": _next_uid("pic"),
		"path": photo_path,
		"bunny_uid": bunny_uid,
		"bunny_name": bunny_name,
		"season": TimeWeatherManager.get_season_id(),
		"season_cn": TimeWeatherManager.get_season_cn(),
		"weather": TimeWeatherManager.weather,
		"weather_cn": TimeWeatherManager.get_weather_cn(),
		"time_str": TimeWeatherManager.get_formatted_time(),
		"frame_id": frame_id,
		"timestamp": int(Time.get_unix_time_from_system()),
		"reward_decor": 0,
		"was_daily_bonus": false,
	}

	photo_album.append(meta)
	while photo_album.size() > MAX_PHOTO_ALBUM_SIZE:
		photo_album.remove_at(0)

	if photo_cooldown_left <= 0.0:
		var base_decor: int = int(DataRegistry.get_economy_value("photo_base_reward_decor", 25))
		var daily_mult: float = float(DataRegistry.get_economy_value("daily_first_photo_multiplier", 2.0))
		var photo_skill_bonus: float = 0.0
		for b_uid in bunnies.keys():
			var b_v: Variant = bunnies[b_uid]
			if b_v is Dictionary:
				var sk_v: Variant = (b_v as Dictionary).get("secondary_skills", [])
				if sk_v is Array:
					for sk in sk_v:
						if sk is Dictionary and str((sk as Dictionary).get("id", "")) == "photo_bonus":
							photo_skill_bonus += float((sk as Dictionary).get("bonus_value", 0.30))
		var reward_amt: int = int(round(float(base_decor) * (1.0 + photo_skill_bonus)))
		if not daily_first_photo_claimed:
			reward_amt = int(round(float(reward_amt) * daily_mult))
			daily_first_photo_claimed = true
			meta["was_daily_bonus"] = true
		meta["reward_decor"] = reward_amt
		photo_cooldown_left = float(DataRegistry.get_economy_value("photo_cooldown_seconds", 60.0))
		RewardPipeline.grant([{"type": "decor_points", "amount": reward_amt}], "photo_studio")

	StatTracker.increment("photos_taken", 1.0)
	_play_sfx("shutter")
	SignalBus.photo_taken.emit(meta)
	return meta


# --- Internal Helpers & Serialization ---

func _find_default_furniture_for_slot(slot_code: String, fallback_id: String) -> String:
	if not DataRegistry.get_furniture_def(fallback_id).is_empty():
		return fallback_id
	for f_v in DataRegistry.get_all_furniture_defs():
		if f_v is Dictionary and str((f_v as Dictionary).get("slot", "")) == slot_code:
			return str((f_v as Dictionary).get("id", fallback_id))
	return fallback_id


func _find_arcade_console_id() -> String:
	if not DataRegistry.get_furniture_def("arcade_candy_console").is_empty():
		return "arcade_candy_console"
	for f_v in DataRegistry.get_all_furniture_defs():
		if f_v is Dictionary and bool((f_v as Dictionary).get("is_arcade_console", false)):
			return str((f_v as Dictionary).get("id", "arcade_candy_console"))
	return "arcade_candy_console"


func _next_uid(prefix: String) -> String:
	_uid_counter += 1
	return "%s_%d" % [prefix, _uid_counter]


func _get_today_date_key() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


func _check_daily_reset() -> void:
	var today: String = _get_today_date_key()
	if today != _last_daily_reset_key:
		_last_daily_reset_key = today
		daily_first_photo_claimed = false
		furniture_shop_ad_refreshes_today = 0
		var free_b: int = int(DataRegistry.fish_config.get("daily_free_baits", 5)) if DataRegistry != null else 5
		fishing_baits = maxi(fishing_baits, free_b)
		claw_attempts = maxi(claw_attempts, 5)


func _ensure_bn(v: Variant) -> BigNumber:
	if v is BigNumber:
		return (v as BigNumber).clone()
	if v is Dictionary:
		return BigNumber.from_dict(v as Dictionary)
	if v is int or v is float:
		return BigNumber.from_float(float(v))
	return BigNumber.zero()


func _normalize_bunny_v3_slots(bunny: Dictionary) -> void:
	var pets_v: Variant = bunny.get("pets", ["", ""])
	var pets_arr: Array = ["", ""]
	if pets_v is Array:
		var pa: Array = pets_v as Array
		if pa.size() > 0:
			pets_arr[0] = str(pa[0])
		if pa.size() > 1:
			pets_arr[1] = str(pa[1])
	bunny["pets"] = pets_arr

	var acc_v: Variant = bunny.get("accessories", ["", ""])
	var acc_arr: Array = ["", ""]
	if acc_v is Array:
		var aa: Array = acc_v as Array
		if aa.size() > 0:
			acc_arr[0] = str(aa[0])
		if aa.size() > 1:
			acc_arr[1] = str(aa[1])
	bunny["accessories"] = acc_arr


func _play_sfx(sfx_name: String) -> void:
	if is_node_ready() and AudioManager != null:
		AudioManager.play_sfx(sfx_name)


func serialize() -> Dictionary:
	var serialized_tray: Array = []
	for item_v in sale_tray:
		if item_v is Dictionary:
			var item: Dictionary = (item_v as Dictionary).duplicate(true)
			item["price"] = _ensure_bn(item.get("price", null)).to_dict()
			serialized_tray.append(item)
	return {
		"unlocked_floors": unlocked_floors,
		"stations": stations.duplicate(true),
		"bunnies": bunnies.duplicate(true),
		"unlocked_candies": unlocked_candies.duplicate(true),
		"owned_furniture": owned_furniture.duplicate(true),
		"furniture_shop_items": furniture_shop_items.duplicate(true),
		"furniture_shop_refresh_at": furniture_shop_refresh_at,
		"furniture_shop_ad_refreshes_today": furniture_shop_ad_refreshes_today,
		"owned_collectibles": owned_collectibles.duplicate(true),
		"gacha_pity_counter": gacha_pity_counter,
		"photo_album": photo_album.duplicate(true),
		"daily_first_photo_claimed": daily_first_photo_claimed,
		"photo_cooldown_left": photo_cooldown_left,
		"uid_counter": _uid_counter,
		"last_daily_reset_key": _last_daily_reset_key,
		"rest_stations": rest_stations.duplicate(true),
		"sale_tray": serialized_tray,
		"choco_mole_unlocked": choco_mole_unlocked,
		"fishing_baits": fishing_baits,
		"pond_level": pond_level,
		"pond_xp": pond_xp,
		"fish_inventory": fish_inventory.duplicate(true),
		"fish_discovered": fish_discovered.duplicate(true),
		"aquarium_fish": aquarium_fish.duplicate(true),
		"aquarium_bunnies": aquarium_bunnies.duplicate(true),
		"penguin_angler_unlocked": penguin_angler_unlocked,
		"owned_pets": owned_pets.duplicate(true),
		"claw_attempts": claw_attempts,
		"redpanda_claw_unlocked": redpanda_claw_unlocked,
		"stored_stations": stored_stations.duplicate(true),
		"active_lamp_id": active_lamp_id,
		"active_theme_id": active_theme_id,
	}


func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		return
	unlocked_floors = clampi(int(d.get("unlocked_floors", 1)), 1, get_max_floors())

	stations.clear()
	var st_v: Variant = d.get("stations", {})
	if st_v is Dictionary:
		for k in (st_v as Dictionary).keys():
			if (st_v as Dictionary)[k] is Dictionary:
				stations[str(k)] = ((st_v as Dictionary)[k] as Dictionary).duplicate(true)

	bunnies.clear()
	var bn_v: Variant = d.get("bunnies", {})
	if bn_v is Dictionary:
		for k in (bn_v as Dictionary).keys():
			if (bn_v as Dictionary)[k] is Dictionary:
				var bcopy: Dictionary = ((bn_v as Dictionary)[k] as Dictionary).duplicate(true)
				_normalize_bunny_v3_slots(bcopy)
				bunnies[str(k)] = bcopy

	unlocked_candies.clear()
	var uc_v: Variant = d.get("unlocked_candies", {})
	if uc_v is Dictionary:
		for k in (uc_v as Dictionary).keys():
			if (uc_v as Dictionary)[k] is Dictionary:
				unlocked_candies[str(k)] = ((uc_v as Dictionary)[k] as Dictionary).duplicate(true)

	owned_furniture.clear()
	var of_v: Variant = d.get("owned_furniture", {})
	if of_v is Dictionary:
		for k in (of_v as Dictionary).keys():
			owned_furniture[str(k)] = int((of_v as Dictionary)[k])

	furniture_shop_items.clear()
	var fsi_v: Variant = d.get("furniture_shop_items", [])
	if fsi_v is Array:
		for item in (fsi_v as Array):
			furniture_shop_items.append(str(item))
	furniture_shop_refresh_at = int(d.get("furniture_shop_refresh_at", 0))
	furniture_shop_ad_refreshes_today = int(d.get("furniture_shop_ad_refreshes_today", 0))

	owned_collectibles.clear()
	var oc_v: Variant = d.get("owned_collectibles", {})
	if oc_v is Dictionary:
		for k in (oc_v as Dictionary).keys():
			if (oc_v as Dictionary)[k] is Dictionary:
				owned_collectibles[str(k)] = ((oc_v as Dictionary)[k] as Dictionary).duplicate(true)

	gacha_pity_counter = maxi(0, int(d.get("gacha_pity_counter", 0)))

	photo_album.clear()
	var pa_v: Variant = d.get("photo_album", [])
	if pa_v is Array:
		for p in (pa_v as Array):
			if p is Dictionary:
				photo_album.append((p as Dictionary).duplicate(true))

	daily_first_photo_claimed = bool(d.get("daily_first_photo_claimed", false))
	photo_cooldown_left = maxf(0.0, float(d.get("photo_cooldown_left", 0.0)))

	# v3.0 Rest Stations
	rest_stations.clear()
	var rs_v: Variant = d.get("rest_stations", {})
	if rs_v is Dictionary:
		for k in (rs_v as Dictionary).keys():
			if (rs_v as Dictionary)[k] is Dictionary:
				rest_stations[str(k)] = ((rs_v as Dictionary)[k] as Dictionary).duplicate(true)

	# v3.0 Sale Tray & Choco Mole
	sale_tray.clear()
	var tray_v: Variant = d.get("sale_tray", [])
	if tray_v is Array:
		for t_item in (tray_v as Array):
			if t_item is Dictionary:
				var tcopy: Dictionary = (t_item as Dictionary).duplicate(true)
				tcopy["price"] = _ensure_bn(tcopy.get("price", null))
				sale_tray.append(tcopy)
	choco_mole_unlocked = bool(d.get("choco_mole_unlocked", false))

	# v3.0 Fishing & Aquarium
	var default_baits: int = int(DataRegistry.fish_config.get("daily_free_baits", 5)) if DataRegistry != null else 5
	fishing_baits = clampi(int(d.get("fishing_baits", default_baits)), 0, int(DataRegistry.fish_config.get("max_baits", 10)) if DataRegistry != null else 10)
	pond_level = clampi(int(d.get("pond_level", 1)), 1, 20)
	pond_xp = maxi(0, int(d.get("pond_xp", 0)))

	fish_inventory.clear()
	var fi_v: Variant = d.get("fish_inventory", {})
	if fi_v is Dictionary:
		for k in (fi_v as Dictionary).keys():
			var cnt: int = int((fi_v as Dictionary)[k])
			if cnt > 0:
				fish_inventory[str(k)] = cnt

	fish_discovered.clear()
	var fd_v: Variant = d.get("fish_discovered", {})
	if fd_v is Dictionary:
		for k in (fd_v as Dictionary).keys():
			if bool((fd_v as Dictionary)[k]):
				fish_discovered[str(k)] = true

	aquarium_fish.clear()
	var aqf_v: Variant = d.get("aquarium_fish", [])
	if aqf_v is Array:
		for af in (aqf_v as Array):
			if af is Dictionary:
				aquarium_fish.append((af as Dictionary).duplicate(true))

	aquarium_bunnies.clear()
	var aqb_v: Variant = d.get("aquarium_bunnies", [])
	if aqb_v is Array:
		for ab_uid in (aqb_v as Array):
			var s_uid: String = str(ab_uid)
			if bunnies.has(s_uid) and not aquarium_bunnies.has(s_uid):
				aquarium_bunnies.append(s_uid)

	penguin_angler_unlocked = bool(d.get("penguin_angler_unlocked", false))

	# v3.0 Mini-Pet Friends
	owned_pets.clear()
	var op_v: Variant = d.get("owned_pets", {})
	if op_v is Dictionary:
		for k in (op_v as Dictionary).keys():
			if bool((op_v as Dictionary)[k]):
				owned_pets[str(k)] = true

	# v3.0 Claw Machine
	claw_attempts = clampi(int(d.get("claw_attempts", 5)), 0, 10)
	redpanda_claw_unlocked = bool(d.get("redpanda_claw_unlocked", false))

	# v3.0 Stored Stations, Lamp & Theme
	stored_stations.clear()
	var ss_v: Variant = d.get("stored_stations", {})
	if ss_v is Dictionary:
		for k in (ss_v as Dictionary).keys():
			if (ss_v as Dictionary)[k] is Dictionary:
				stored_stations[str(k)] = ((ss_v as Dictionary)[k] as Dictionary).duplicate(true)

	active_lamp_id = str(d.get("active_lamp_id", "lamp_honey_tulip"))
	if active_lamp_id.is_empty():
		active_lamp_id = "lamp_honey_tulip"
	active_theme_id = str(d.get("active_theme_id", "theme_mint_cream"))
	if active_theme_id.is_empty():
		active_theme_id = "theme_mint_cream"

	_uid_counter = maxi(0, int(d.get("uid_counter", stations.size() + bunnies.size() + rest_stations.size() + 10)))
	_last_daily_reset_key = str(d.get("last_daily_reset_key", _get_today_date_key()))
	active_events.clear()
	_event_spawn_timer = FIRST_EVENT_DELAY_SEC

	ensure_starter_state(true)
	_check_daily_reset()
