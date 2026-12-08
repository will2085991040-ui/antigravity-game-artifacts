extends Node
## Manages currencies, ingredients, 7-multiplier candy production math, upgrade pricing, and offline earnings.

const STARTER_GOLD: float = 100.0
const STARTER_SWEETNESS: float = 600.0
const MAX_CLAMPED_SWEETNESS_INT: int = 2000000000
const MAX_SINGLE_UPGRADE_BATCH: int = 1000
const CLOCK_ROLLBACK_THRESHOLD_SEC: float = -30.0

var gold: BigNumber = BigNumber.from_float(STARTER_GOLD)
var sweetness_bn: BigNumber = BigNumber.from_float(STARTER_SWEETNESS)
var currencies: Dictionary = {}
var ingredients: Dictionary = {}
var buy_multiplier: int = 1 # 1, 10, 100, or -1 (Max)
var active_buffs: Dictionary = {
	"sweetness_event_mult": 1.0,
	"sweetness_event_timer": 0.0,
	"fever_mult": 1.0,
	"fever_timer": 0.0,
}


func _ready() -> void:
	reset_to_starter()


func reset_to_starter() -> void:
	gold = BigNumber.from_float(STARTER_GOLD)
	var start_sweet: float = STARTER_SWEETNESS
	if DataRegistry != null:
		start_sweet = maxf(600.0, float(DataRegistry.get_economy_value("starter_sweetness", STARTER_SWEETNESS)))
	sweetness_bn = BigNumber.from_float(start_sweet)
	currencies = {
		"star_candy": 120,
		"sweetness": _bn_to_clamped_int(sweetness_bn),
		"decor_points": 150,
		"sugar_crystal": 20,
		"gacha_ticket": 3,
		"divination_ticket": 3,
		"arcade_ticket": 5,
	}
	ingredients = {
		"sugar": 10,
		"cocoa": 5,
		"fruit": 5,
		"mint_petal": 5,
	}
	buy_multiplier = 1
	active_buffs = {
		"sweetness_event_mult": 1.0,
		"sweetness_event_timer": 0.0,
		"fever_mult": 1.0,
		"fever_timer": 0.0,
	}


func _process(delta: float) -> void:
	var timer: float = float(active_buffs.get("sweetness_event_timer", 0.0))
	if timer > 0.0:
		timer = maxf(0.0, timer - delta)
		active_buffs["sweetness_event_timer"] = timer
		if timer <= 0.0:
			active_buffs["sweetness_event_mult"] = 1.0

	var f_timer: float = float(active_buffs.get("fever_timer", 0.0))
	if f_timer > 0.0:
		f_timer = maxf(0.0, f_timer - delta)
		active_buffs["fever_timer"] = f_timer
		if f_timer <= 0.0:
			active_buffs["fever_mult"] = 1.0
			if SignalBus != null:
				SignalBus.fever_buff_changed.emit(false, 0.0, 1.0)


func activate_buff(mult: float, duration_sec: float) -> void:
	var cur_mult: float = float(active_buffs.get("sweetness_event_mult", 1.0))
	var cur_timer: float = float(active_buffs.get("sweetness_event_timer", 0.0))
	active_buffs["sweetness_event_mult"] = maxf(cur_mult, maxf(1.0, mult))
	active_buffs["sweetness_event_timer"] = maxf(cur_timer, maxf(0.0, duration_sec))


func get_cooking_speed_mult() -> float:
	if get_fever_remaining() > 0.0:
		return maxf(1.0, float(active_buffs.get("fever_mult", 2.0)))
	return 1.0


func activate_cooking_fever(duration_sec: float = 300.0) -> void:
	var default_dur: float = float(DataRegistry.get_economy_value("fever_duration_sec", 300.0))
	var add_dur: float = duration_sec if duration_sec > 0.0 else default_dur
	var fever_mult: float = maxf(1.5, float(DataRegistry.get_economy_value("fever_speed_mult", 2.0)))
	var cur_timer: float = maxf(0.0, float(active_buffs.get("fever_timer", 0.0)))
	var new_timer: float = minf(1800.0, cur_timer + add_dur)
	active_buffs["fever_timer"] = new_timer
	active_buffs["fever_mult"] = fever_mult
	if SignalBus != null:
		SignalBus.fever_buff_changed.emit(true, new_timer, fever_mult)
	if AudioManager != null and is_node_ready():
		AudioManager.play_sfx("fever_on")


func get_fever_remaining() -> float:
	return maxf(0.0, float(active_buffs.get("fever_timer", 0.0)))


func set_buy_multiplier(mult: int) -> void:
	if mult == 1 or mult == 10 or mult == 100 or mult == -1:
		buy_multiplier = mult


# --- Currency & Gold Operations ---

func can_afford_gold(cost: BigNumber) -> bool:
	if cost == null or cost.is_zero():
		return true
	return gold.gte(cost)


func spend_gold(cost: BigNumber) -> bool:
	if cost == null or cost.is_zero():
		return true
	if not gold.gte(cost):
		return false
	gold = gold.sub(cost)
	SignalBus.currency_changed.emit("gold")
	return true


func add_gold(amount: BigNumber) -> void:
	if amount == null or amount.is_zero():
		return
	gold = gold.add(amount)
	StatTracker.increment("total_gold_events", 1.0)
	StatTracker.set_max("max_gold_exp", float(gold.exponent))
	SignalBus.currency_changed.emit("gold")


func _bn_to_clamped_int(bn: BigNumber) -> int:
	if bn == null or bn.is_zero():
		return 0
	if bn.exponent >= 9:
		var fv: float = bn.to_float()
		if fv >= float(MAX_CLAMPED_SWEETNESS_INT):
			return MAX_CLAMPED_SWEETNESS_INT
	return clampi(int(round(bn.to_float())), 0, MAX_CLAMPED_SWEETNESS_INT)


func _sync_sweetness_currency() -> void:
	currencies["sweetness"] = _bn_to_clamped_int(sweetness_bn)


func add_sweetness(amount: BigNumber) -> void:
	if amount == null or amount.is_zero():
		return
	sweetness_bn = sweetness_bn.add(amount)
	_sync_sweetness_currency()
	StatTracker.increment("earned_sweetness", minf(amount.to_float(), 1e9))
	SignalBus.currency_changed.emit("sweetness")


func can_afford_sweetness(cost: BigNumber) -> bool:
	if cost == null or cost.is_zero():
		return true
	return sweetness_bn.gte(cost)


func spend_sweetness(cost: BigNumber) -> bool:
	if cost == null or cost.is_zero():
		return true
	if not sweetness_bn.gte(cost):
		return false
	sweetness_bn = sweetness_bn.sub(cost)
	_sync_sweetness_currency()
	SignalBus.currency_changed.emit("sweetness")
	return true


func get_currency(id: String) -> int:
	if id == "sweetness":
		return _bn_to_clamped_int(sweetness_bn)
	return int(currencies.get(id, 0))


func can_afford_currency(id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if id == "sweetness":
		return can_afford_sweetness(BigNumber.from_float(float(amount)))
	return get_currency(id) >= amount


func add_currency(id: String, amount: int) -> void:
	if id.is_empty() or amount <= 0:
		return
	if id == "sweetness":
		add_sweetness(BigNumber.from_float(float(amount)))
		return
	currencies[id] = get_currency(id) + amount
	StatTracker.increment("earned_" + id, float(amount))
	SignalBus.currency_changed.emit(id)


func spend_currency(id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if id == "sweetness":
		return spend_sweetness(BigNumber.from_float(float(amount)))
	var cur: int = get_currency(id)
	if cur < amount:
		return false
	currencies[id] = cur - amount
	SignalBus.currency_changed.emit(id)
	return true


func get_ingredient(id: String) -> int:
	return int(ingredients.get(id, 0))


func add_ingredient(id: String, amount: int) -> void:
	if id.is_empty() or amount <= 0:
		return
	ingredients[id] = get_ingredient(id) + amount
	SignalBus.currency_changed.emit("ingredient:" + id)


func spend_ingredient(id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var cur: int = get_ingredient(id)
	if cur < amount:
		return false
	ingredients[id] = cur - amount
	SignalBus.currency_changed.emit("ingredient:" + id)
	return true


# --- 7-Multiplier Production Formula (+ v3.0 Aquarium & Friends Passives) ---
# base * (1.0 + sum_station_bonuses_for_line) * bunny_mult * costume_mult * collection_mult * sweetness_mult * event_mult * aquarium_mult * friends_mult

func get_station_output(station_inst: Dictionary) -> BigNumber:
	var breakdown: Dictionary = get_production_breakdown(station_inst)
	var base_bn: BigNumber = breakdown["base"] as BigNumber
	var total_mult: float = (
		float(breakdown["line_mult"])
		* float(breakdown["bunny_mult"])
		* float(breakdown["costume_mult"])
		* float(breakdown["collection_mult"])
		* float(breakdown["sweetness_mult"])
		* float(breakdown["event_mult"])
		* float(breakdown.get("aquarium_mult", 1.0))
		* float(breakdown.get("friends_mult", 1.0))
	)
	return base_bn.mul_float(total_mult)


func get_candy_price(station_inst: Dictionary, _candy_id: String = "") -> BigNumber:
	return get_station_output(station_inst)


func get_aquarium_food_mult() -> float:
	var bonus_sum: float = 0.0
	if GameManager != null and GameManager.aquarium_fish is Array:
		for entry_v in GameManager.aquarium_fish:
			if entry_v is Dictionary:
				var fid: String = str((entry_v as Dictionary).get("fish_id", ""))
				var fdef: Dictionary = DataRegistry.get_fish_def(fid)
				if not fdef.is_empty():
					bonus_sum += maxf(0.0, float(fdef.get("aquarium_food_bonus", 0.02)))
	return 1.0 + bonus_sum


func get_aquarium_sweetness_mult() -> float:
	var bonus_sum: float = 0.0
	if GameManager != null and GameManager.aquarium_fish is Array:
		for entry_v in GameManager.aquarium_fish:
			if entry_v is Dictionary:
				var fid: String = str((entry_v as Dictionary).get("fish_id", ""))
				var fdef: Dictionary = DataRegistry.get_fish_def(fid)
				if not fdef.is_empty():
					bonus_sum += maxf(0.0, float(fdef.get("aquarium_sweet_bonus", 0.02)))
	return 1.0 + bonus_sum


func get_friends_passive_mult() -> float:
	var bonus_sum: float = 0.0
	if GameManager != null and GameManager.owned_pets is Dictionary:
		for pid in GameManager.owned_pets.keys():
			if not bool(GameManager.owned_pets[pid]):
				continue
			var pdef: Dictionary = DataRegistry.get_pet_def(str(pid))
			if pdef.is_empty():
				continue
			var btype: String = str(pdef.get("passive_bonus_type", "candy_price"))
			var bval: float = maxf(0.0, float(pdef.get("passive_bonus_value", 0.04)))
			if btype == "candy_price" or btype == "all_output":
				bonus_sum += bval
	return 1.0 + bonus_sum


func get_friends_sweetness_mult() -> float:
	var bonus_sum: float = 0.0
	if GameManager != null and GameManager.owned_pets is Dictionary:
		for pid in GameManager.owned_pets.keys():
			if not bool(GameManager.owned_pets[pid]):
				continue
			var pdef: Dictionary = DataRegistry.get_pet_def(str(pid))
			if pdef.is_empty():
				continue
			var btype: String = str(pdef.get("passive_bonus_type", ""))
			var bval: float = maxf(0.0, float(pdef.get("passive_bonus_value", 0.05)))
			if btype == "sweetness_output":
				bonus_sum += bval
	return 1.0 + bonus_sum


func get_production_breakdown(station_inst: Dictionary) -> Dictionary:
	var sid: String = str(station_inst.get("station_id", ""))
	var sdef: Dictionary = DataRegistry.get_station_def(sid)
	var level: int = maxi(1, int(station_inst.get("level", 1)))

	# 1. Base output scaled by station level with smooth early-fast piecewise bump (Lv 1..25)
	var base_m: float = float(sdef.get("base_output_mantissa", 1.0))
	var base_e: int = int(sdef.get("base_output_exp", 1))
	var base_0: BigNumber = BigNumber.from_parts(base_m, base_e)
	if base_0.is_zero():
		base_0 = BigNumber.from_float(10.0)
	var lv_step: float = float(sdef.get("price_bonus_per_level", 0.062))
	var out_growth: float = 1.0 + maxf(0.005, lv_step)
	var early_piecewise_mult: float = 1.0
	if level <= 20:
		early_piecewise_mult = 1.0 + 0.009 * float(level - 1)
	elif level < 80:
		early_piecewise_mult = 1.0 + 0.171 * (float(80 - level) / 60.0)
	var base_bn: BigNumber = base_0.mul(BigNumber.pow_float_int(out_growth, level - 1)).mul_float(early_piecewise_mult)

	# 2. (1.0 + sum_station_bonuses_for_line): recipe + floor/line synergy + 25-level milestones
	var line: String = str(sdef.get("master_line", ""))
	var floor_idx: int = int(station_inst.get("floor_index", int(sdef.get("floor_index", 1))))
	var sum_station_bonuses: float = _compute_line_station_bonuses(sid, line, floor_idx, level)
	var line_mult: float = 1.0 + sum_station_bonuses

	# 3. bunny_mult (primary star + heart matrix + rarity + secondary skills)
	var bunny_uid: String = str(station_inst.get("bunny_uid", ""))
	var bunny_mult: float = _compute_bunny_multiplier(bunny_uid, sid)

	# 4. costume_mult
	var costume_mult: float = _compute_costume_multiplier(bunny_uid)

	# 5. collection_mult (立牌/吧唧图鉴 × 特别糖果/22塔罗/双工艺长线倍率)
	var collection_mult: float = GameManager.get_collection_multiplier()
	var meta_node: Node = get_node_or_null("/root/MetaSystemsManager")
	if meta_node != null and meta_node.has_method("get_meta_global_multiplier"):
		collection_mult *= maxf(1.0, float(meta_node.call("get_meta_global_multiplier")))

	# 6. sweetness_mult (capped cleanly at 500 effective pts to keep exponential Recipe-Point scale balanced)
	var per_pt: float = float(DataRegistry.get_economy_value("sweetness_mult_per_point", 0.002))
	var capped_sweet: float = minf(sweetness_bn.to_float(), 500.0)
	var sweetness_mult: float = 1.0 + capped_sweet * per_pt

	# 7. event_mult
	var event_mult: float = maxf(1.0, float(active_buffs.get("sweetness_event_mult", 1.0)))

	# 8. v3.0 Aquarium & Mini-Pet Friends passive multipliers
	var aquarium_mult: float = get_aquarium_food_mult()
	var friends_mult: float = get_friends_passive_mult()

	return {
		"base": base_bn,
		"line_mult": line_mult,
		"bunny_mult": bunny_mult,
		"costume_mult": costume_mult,
		"collection_mult": collection_mult,
		"sweetness_mult": sweetness_mult,
		"event_mult": event_mult,
		"aquarium_mult": aquarium_mult,
		"friends_mult": friends_mult,
	}


func _compute_line_station_bonuses(station_id: String, master_line: String, floor_idx: int, level: int) -> float:
	var bonus_sum: float = 0.0
	var synergy_per_sibling: float = float(DataRegistry.get_economy_value("station_synergy_bonus_per_sibling", 0.08))
	var recipe_per_lv: float = float(DataRegistry.get_economy_value("recipe_bonus_per_level", 0.15))
	var milestone_interval: int = maxi(1, int(DataRegistry.get_economy_value("milestone_interval", 25)))
	var milestone_step: float = float(DataRegistry.get_economy_value("milestone_bonus_step", 0.5))

	# Milestone bonus every 25 station levels
	bonus_sum += float(int(floor(float(level) / float(milestone_interval)))) * milestone_step

	# Sibling station synergy on same floor & line
	for uid in GameManager.stations.keys():
		var st_v: Variant = GameManager.stations[uid]
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v as Dictionary
		var other_id: String = str(st.get("station_id", ""))
		if other_id == station_id:
			continue
		var other_floor: int = int(st.get("floor_index", 0))
		if other_floor == floor_idx:
			bonus_sum += synergy_per_sibling
		elif not master_line.is_empty():
			var other_def: Dictionary = DataRegistry.get_station_def(other_id)
			var other_line: String = str(other_def.get("master_line", ""))
			if other_line == master_line:
				bonus_sum += synergy_per_sibling * 0.5

	# Unlocked candy recipe level bonuses matching this station or master line
	for cid in GameManager.unlocked_candies.keys():
		var centry_v: Variant = GameManager.unlocked_candies[cid]
		if not (centry_v is Dictionary):
			continue
		var clevel: int = maxi(1, int((centry_v as Dictionary).get("level", 1)))
		if clevel <= 1:
			continue
		var cdef: Dictionary = DataRegistry.get_candy_def(str(cid))
		var cline: String = str(cdef.get("master_line", ""))
		var cstation: String = str(cdef.get("station_id", ""))
		if cstation == station_id or (not master_line.is_empty() and cline == master_line):
			bonus_sum += float(clevel - 1) * recipe_per_lv

	return bonus_sum


func _compute_bunny_multiplier(bunny_uid: String, station_id: String) -> float:
	if bunny_uid.is_empty() or not GameManager.bunnies.has(bunny_uid):
		return 1.0
	var b_v: Variant = GameManager.bunnies[bunny_uid]
	if not (b_v is Dictionary):
		return 1.0
	var bunny: Dictionary = b_v as Dictionary

	var heart_lv: int = clampi(int(bunny.get("heart_level", 1)), 1, 10)
	var stars: int = clampi(int(bunny.get("primary_stars", 1)), 1, 5)
	var primary_sid: String = str(bunny.get("primary_skill_station_id", ""))
	var matched: bool = (not primary_sid.is_empty() and primary_sid == station_id)

	var matrix_mult: float = 1.0
	var matrix_v: Variant = DataRegistry.bunnies_data.get("heart_star_matrix", [])
	if matrix_v is Array and (matrix_v as Array).size() > 0:
		var matrix: Array = matrix_v as Array
		var row_idx: int = -1
		if matrix.size() >= 6:
			row_idx = stars if matched else 0
		elif matched:
			row_idx = clampi(stars - 1, 0, matrix.size() - 1)
		else:
			var unmatched_v: Variant = DataRegistry.bunnies_data.get("unmatched_heart_multipliers", [])
			if unmatched_v is Array and (unmatched_v as Array).size() > 0:
				var u_arr: Array = unmatched_v as Array
				matrix_mult = maxf(1.0, float(u_arr[clampi(heart_lv - 1, 0, u_arr.size() - 1)]))
			else:
				matrix_mult = 1.0 + float(heart_lv - 1) * 0.15
		if row_idx >= 0 and row_idx < matrix.size():
			var row_v: Variant = matrix[row_idx]
			if row_v is Array and (row_v as Array).size() > 0:
				var row: Array = row_v as Array
				var col_idx: int = clampi(heart_lv - 1, 0, row.size() - 1)
				matrix_mult = maxf(1.0, float(row[col_idx]))
	else:
		matrix_mult = (1.0 + float(stars) * 0.35 if matched else 1.0) * (1.0 + float(heart_lv - 1) * 0.15)

	# Rarity multiplier
	var rarity_mult: float = 1.0
	var rarity_key: String = str(bunny.get("rarity", "common"))
	var rarities_v: Variant = DataRegistry.bunnies_data.get("rarities", {})
	if rarities_v is Dictionary and (rarities_v as Dictionary).has(rarity_key):
		var rinfo: Variant = (rarities_v as Dictionary)[rarity_key]
		if rinfo is Dictionary:
			rarity_mult = maxf(1.0, float((rinfo as Dictionary).get("bonus_mult", (rinfo as Dictionary).get("mult", 1.0))))

	# Secondary skill output bonus (order_bonus / all_output / station_output)
	var sec_bonus: float = _get_secondary_skill_sum(bunny, ["order_bonus", "all_output", "station_output", "price_bonus", "candy_price"])
	return matrix_mult * rarity_mult * (1.0 + sec_bonus)


func _compute_costume_multiplier(bunny_uid: String) -> float:
	var mult: float = 1.0
	var per_furn: float = float(DataRegistry.get_economy_value("furniture_costume_bonus_per_item", 0.03))
	var owned_furn_count: int = GameManager.owned_furniture.size()
	mult += float(owned_furn_count) * per_furn

	var meta_node: Node = get_node_or_null("/root/MetaSystemsManager")
	if meta_node != null and meta_node.has_method("get_total_costume_multiplier"):
		# 拥有即生效的服装与套装倍率
		mult *= maxf(1.0, float(meta_node.call("get_total_costume_multiplier")))
	elif not bunny_uid.is_empty() and GameManager.bunnies.has(bunny_uid):
		var b_v: Variant = GameManager.bunnies[bunny_uid]
		if b_v is Dictionary:
			var bunny: Dictionary = b_v as Dictionary
			for slot_key in ["outfit_id", "hat_id", "hand_id"]:
				var item_id: String = str(bunny.get(slot_key, ""))
				if not item_id.is_empty():
					mult += 0.15
	return mult


func _get_secondary_skill_sum(bunny: Dictionary, matching_types: Array) -> float:
	var total: float = 0.0
	var skills_v: Variant = bunny.get("secondary_skills", [])
	if not (skills_v is Array):
		return 0.0
	for sk in skills_v:
		if sk is Dictionary:
			var sdict: Dictionary = sk as Dictionary
			var stype: String = str(sdict.get("type", ""))
			var sid: String = str(sdict.get("id", ""))
			if matching_types.has(stype) or matching_types.has(sid):
				total += float(sdict.get("bonus_value", sdict.get("value", 0.15)))
		elif sk is String:
			var sk_str: String = str(sk)
			for mt in matching_types:
				if sk_str.find(str(mt)) != -1:
					total += 0.15
					break
	return total


func get_station_cycle_seconds(station_inst: Dictionary) -> float:
	var sid: String = str(station_inst.get("station_id", ""))
	var sdef: Dictionary = DataRegistry.get_station_def(sid)
	var base_cycle: float = maxf(0.5, float(sdef.get("cycle_seconds", 4.0)))
	var bunny_uid: String = str(station_inst.get("bunny_uid", ""))
	var speed_bonus: float = 0.0
	if not bunny_uid.is_empty() and GameManager.bunnies.has(bunny_uid):
		var b_v: Variant = GameManager.bunnies[bunny_uid]
		if b_v is Dictionary:
			speed_bonus = _get_secondary_skill_sum(b_v as Dictionary, ["cook_speed", "speed_bonus", "work_speed"])
	return maxf(0.35, base_cycle / ((1.0 + speed_bonus) * get_cooking_speed_mult()))


func get_rest_sweetness_output(rest_inst: Dictionary) -> BigNumber:
	var rid: String = str(rest_inst.get("rest_id", ""))
	var rdef: Dictionary = DataRegistry.get_rest_station_def(rid)
	var level: int = maxi(1, int(rest_inst.get("level", 1)))
	var base_sweet: float = maxf(1.0, float(rdef.get("base_sweetness", 12.0)))
	var growth_step: float = float(DataRegistry.get_economy_value("rest_sweetness_growth_per_level", 0.055))
	var out_bn: BigNumber = BigNumber.from_float(base_sweet).mul(BigNumber.pow_float_int(1.0 + maxf(0.01, growth_step), level - 1))

	var milestone_interval: int = maxi(1, int(DataRegistry.get_economy_value("milestone_interval", 25)))
	var milestone_step: float = float(DataRegistry.get_economy_value("milestone_bonus_step", 0.5))
	var milestone_mult: float = 1.0 + float(int(floor(float(level) / float(milestone_interval)))) * milestone_step

	var night_mult: float = 1.0
	if TimeWeatherManager != null and TimeWeatherManager.is_night():
		night_mult = maxf(1.0, float(DataRegistry.get_economy_value("night_sweetness_mult", 1.5)))

	var aq_sweet_mult: float = get_aquarium_sweetness_mult()
	var friends_sweet_mult: float = get_friends_sweetness_mult()
	var event_mult: float = maxf(1.0, float(active_buffs.get("sweetness_event_mult", 1.0)))
	return out_bn.mul_float(milestone_mult * night_mult * aq_sweet_mult * friends_sweet_mult * event_mult)


func get_total_sweetness_per_sec() -> BigNumber:
	var total: BigNumber = BigNumber.zero()
	if GameManager != null and GameManager.rest_stations is Dictionary:
		for uid in GameManager.rest_stations.keys():
			var r_v: Variant = GameManager.rest_stations[uid]
			if not (r_v is Dictionary):
				continue
			var rest: Dictionary = r_v as Dictionary
			var rdef: Dictionary = DataRegistry.get_rest_station_def(str(rest.get("rest_id", "")))
			var cycle_sec: float = maxf(1.0, float(rdef.get("cycle_seconds", 8.0)))
			var out: BigNumber = get_rest_sweetness_output(rest)
			total = total.add(out.div_float(cycle_sec))
	return total


func _get_rest_upgrade_base_cost(rest_id: String) -> BigNumber:
	var rdef: Dictionary = DataRegistry.get_rest_station_def(rest_id)
	var unlock_cost: BigNumber = BigNumber.from_parts(
		float(rdef.get("unlock_cost_mantissa", 1.2)),
		int(rdef.get("unlock_cost_exp", 2))
	)
	var ratio: float = float(DataRegistry.get_economy_value("station_base_upgrade_cost_ratio", 0.25))
	var base_cost: BigNumber = unlock_cost.mul_float(ratio)
	var min_base: BigNumber = BigNumber.from_float(25.0)
	if base_cost.lt(min_base):
		return min_base
	return base_cost


func get_rest_upgrade_cost(rest_inst: Dictionary, count: int = 1) -> BigNumber:
	var rid: String = str(rest_inst.get("rest_id", ""))
	var level: int = maxi(1, int(rest_inst.get("level", 1)))
	var actual_count: int = clampi(count, 1, MAX_SINGLE_UPGRADE_BATCH)
	var r: float = float(DataRegistry.get_economy_value("rest_upgrade_growth_rate", DataRegistry.get_economy_value("base_upgrade_growth_rate", 1.134)))
	if r <= 1.0001:
		r = 1.134
	var base_cost: BigNumber = _get_rest_upgrade_base_cost(rid)
	var first_cost: BigNumber = base_cost.mul(BigNumber.pow_float_int(r, level - 1))
	if actual_count == 1:
		return first_cost
	var r_pow_n: BigNumber = BigNumber.pow_float_int(r, actual_count)
	var sum_factor: BigNumber = r_pow_n.sub(BigNumber.one()).div_float(r - 1.0)
	return first_cost.mul(sum_factor)


func get_total_cps() -> BigNumber:
	var total: BigNumber = BigNumber.zero()
	for uid in GameManager.stations.keys():
		var st_v: Variant = GameManager.stations[uid]
		if not (st_v is Dictionary):
			continue
		var st: Dictionary = st_v as Dictionary
		var out: BigNumber = get_station_output(st)
		var cycle: float = get_station_cycle_seconds(st)
		total = total.add(out.div_float(cycle))
	return total


# --- Upgrade & Recipe Cost Math ---

func _get_station_upgrade_base_cost(station_id: String) -> BigNumber:
	var sdef: Dictionary = DataRegistry.get_station_def(station_id)
	if sdef.has("base_upgrade_cost_mantissa"):
		var explicit_cost: BigNumber = BigNumber.from_parts(
			float(sdef.get("base_upgrade_cost_mantissa", 1.5)),
			int(sdef.get("base_upgrade_cost_exp", 1))
		)
		if not explicit_cost.is_zero():
			return explicit_cost
	if sdef.has("upgrade_base_cost_mantissa"):
		var alt_cost: BigNumber = BigNumber.from_parts(
			float(sdef.get("upgrade_base_cost_mantissa", 1.5)),
			int(sdef.get("upgrade_base_cost_exp", 1))
		)
		if not alt_cost.is_zero():
			return alt_cost
	var unlock_cost: BigNumber = BigNumber.from_parts(
		float(sdef.get("unlock_cost_mantissa", 0.0)),
		int(sdef.get("unlock_cost_exp", 0))
	)
	if unlock_cost.is_zero():
		return BigNumber.from_float(float(DataRegistry.get_economy_value("free_station_base_upgrade_cost", 15.0)))
	var ratio: float = float(DataRegistry.get_economy_value("station_base_upgrade_cost_ratio", 0.2))
	return unlock_cost.mul_float(ratio)


func get_station_upgrade_cost(station_inst: Dictionary, count: int = 1) -> BigNumber:
	var sid: String = str(station_inst.get("station_id", ""))
	var level: int = maxi(1, int(station_inst.get("level", 1)))
	var actual_count: int = count
	if actual_count == -1:
		actual_count = maxi(1, get_max_affordable_upgrades(station_inst))
	actual_count = clampi(actual_count, 1, MAX_SINGLE_UPGRADE_BATCH)

	var r: float = float(DataRegistry.get_economy_value("base_upgrade_growth_rate", 1.07))
	if r <= 1.0001:
		r = 1.07

	var base_cost: BigNumber = _get_station_upgrade_base_cost(sid)
	var first_cost: BigNumber = base_cost.mul(BigNumber.pow_float_int(r, level - 1))
	if actual_count == 1:
		return first_cost

	var r_pow_n: BigNumber = BigNumber.pow_float_int(r, actual_count)
	var sum_factor: BigNumber = r_pow_n.sub(BigNumber.one()).div_float(r - 1.0)
	return first_cost.mul(sum_factor)


func get_max_affordable_upgrades(station_inst: Dictionary) -> int:
	if gold.is_zero():
		return 0
	var first_cost: BigNumber = get_station_upgrade_cost(station_inst, 1)
	if gold.lt(first_cost):
		return 0

	var r: float = float(DataRegistry.get_economy_value("base_upgrade_growth_rate", 1.07))
	if r <= 1.0001:
		r = 1.07

	# Closed-form geometric series inversion: n = floor(log_r(1 + gold*(r-1)/first_cost))
	var ratio: BigNumber = gold.mul_float(r - 1.0).div(first_cost).add(BigNumber.one())
	var log10_r: float = log(r) / BigNumber.LOG10
	var n_est: int = int(floor(ratio.log10_value() / log10_r))
	n_est = clampi(n_est, 1, MAX_SINGLE_UPGRADE_BATCH)

	# Exact BigNumber verification (+/-1 guard against float rounding)
	while n_est > 1 and get_station_upgrade_cost(station_inst, n_est).gt(gold):
		n_est -= 1
	while n_est < MAX_SINGLE_UPGRADE_BATCH and get_station_upgrade_cost(station_inst, n_est + 1).lte(gold):
		n_est += 1
	return n_est


func get_recipe_upgrade_cost(candy_id: String, count: int = 1) -> BigNumber:
	var level: int = 1
	if GameManager.unlocked_candies.has(candy_id):
		var entry_v: Variant = GameManager.unlocked_candies[candy_id]
		if entry_v is Dictionary:
			level = maxi(1, int((entry_v as Dictionary).get("level", 1)))
	var cdef: Dictionary = DataRegistry.get_candy_def(candy_id)
	var sid: String = str(cdef.get("station_id", ""))
	var order: int = 1
	if not sid.is_empty():
		var sdef: Dictionary = DataRegistry.get_station_def(sid)
		order = maxi(1, int(sdef.get("unlock_order", 1)))
	# Calibrated Sweetness (Recipe Point) curve matching Rest Facility exponential output
	var base_cost: BigNumber = BigNumber.from_float(30.0).mul(BigNumber.pow_float_int(1.42, order - 1))
	var r: float = float(DataRegistry.get_economy_value("recipe_upgrade_growth_rate", 1.15))
	if r <= 1.0001:
		r = 1.15
	var first_cost: BigNumber = base_cost.mul(BigNumber.pow_float_int(r, level - 1))
	var actual_count: int = clampi(count, 1, MAX_SINGLE_UPGRADE_BATCH)
	if actual_count == 1:
		return first_cost
	var r_pow_n: BigNumber = BigNumber.pow_float_int(r, actual_count)
	var sum_factor: BigNumber = r_pow_n.sub(BigNumber.one()).div_float(r - 1.0)
	return first_cost.mul(sum_factor)


func get_recipe_upgrade_cost_sweetness(candy_id: String, count: int = 1) -> BigNumber:
	return get_recipe_upgrade_cost(candy_id, count)


# --- Offline Earnings (with Anti-Clock-Rollback Protection) ---

func calculate_offline_earnings(offline_seconds: float) -> Dictionary:
	if offline_seconds < CLOCK_ROLLBACK_THRESHOLD_SEC:
		return {
			"clock_tampered": true,
			"offline_seconds": offline_seconds,
			"capped_seconds": 0.0,
			"gold": BigNumber.zero(),
			"sweetness": BigNumber.zero(),
			"sweetness_int": 0,
			"offline_bonus_mult": 1.0,
			"claimed": false,
		}

	var safe_sec: float = maxf(0.0, offline_seconds)
	if safe_sec < 10.0:
		return {
			"clock_tampered": false,
			"offline_seconds": safe_sec,
			"capped_seconds": 0.0,
			"gold": BigNumber.zero(),
			"sweetness": BigNumber.zero(),
			"sweetness_int": 0,
			"offline_bonus_mult": 1.0,
			"claimed": false,
		}

	# Aggregate bunny secondary skills for offline rate & cap extensions
	var offline_rate_bonus: float = 0.0
	var offline_cap_ratio_bonus: float = 0.0
	for b_uid in GameManager.bunnies.keys():
		var b_v: Variant = GameManager.bunnies[b_uid]
		if b_v is Dictionary:
			var bdict: Dictionary = b_v as Dictionary
			var ob: float = _get_secondary_skill_sum(bdict, ["offline_bonus", "offline_rate", "offline_gold"])
			offline_rate_bonus += ob
			offline_cap_ratio_bonus += ob + _get_secondary_skill_sum(bdict, ["offline_cap", "offline_time"])

	var base_cap: float = float(DataRegistry.get_economy_value("offline_cap_seconds", 10800.0))
	var max_cap: float = base_cap * (1.0 + offline_cap_ratio_bonus)
	var capped_sec: float = minf(safe_sec, max_cap)
	var rate_factor: float = float(DataRegistry.get_economy_value("offline_rate_factor", 0.5))
	var offline_bonus_mult: float = 1.0 + offline_rate_bonus

	var cps: BigNumber = get_total_cps()
	var earned_gold: BigNumber = cps.mul_float(capped_sec * rate_factor * offline_bonus_mult)

	var sweet_ps: BigNumber = get_total_sweetness_per_sec()
	if sweet_ps.is_zero():
		sweet_ps = BigNumber.from_float(1.0 / 180.0)
	var earned_sweetness_bn: BigNumber = sweet_ps.mul_float(capped_sec * rate_factor * offline_bonus_mult)

	return {
		"clock_tampered": false,
		"offline_seconds": safe_sec,
		"capped_seconds": capped_sec,
		"gold": earned_gold,
		"sweetness": earned_sweetness_bn,
		"sweetness_int": _bn_to_clamped_int(earned_sweetness_bn),
		"offline_bonus_mult": offline_bonus_mult,
		"claimed": false,
	}


# --- Serialization ---

func serialize() -> Dictionary:
	_sync_sweetness_currency()
	return {
		"gold": gold.to_dict(),
		"sweetness_bn": sweetness_bn.to_dict(),
		"currencies": currencies.duplicate(true),
		"ingredients": ingredients.duplicate(true),
		"buy_multiplier": buy_multiplier,
		"active_buffs": active_buffs.duplicate(true),
	}


func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		return
	var g_v: Variant = d.get("gold", {})
	if g_v is Dictionary:
		gold = BigNumber.from_dict(g_v as Dictionary)
	else:
		gold = BigNumber.from_float(float(g_v))

	var cur_v: Variant = d.get("currencies", {})
	if cur_v is Dictionary:
		for k in (cur_v as Dictionary).keys():
			currencies[str(k)] = int((cur_v as Dictionary)[k])

	var sw_v: Variant = d.get("sweetness_bn", null)
	if sw_v is Dictionary:
		sweetness_bn = BigNumber.from_dict(sw_v as Dictionary)
	else:
		sweetness_bn = BigNumber.from_float(float(currencies.get("sweetness", int(STARTER_SWEETNESS))))
	_sync_sweetness_currency()

	var ing_v: Variant = d.get("ingredients", {})
	if ing_v is Dictionary:
		for k in (ing_v as Dictionary).keys():
			ingredients[str(k)] = int((ing_v as Dictionary)[k])

	var bm: int = int(d.get("buy_multiplier", 1))
	buy_multiplier = bm if (bm == 1 or bm == 10 or bm == 100 or bm == -1) else 1

	var buf_v: Variant = d.get("active_buffs", {})
	if buf_v is Dictionary:
		var bd: Dictionary = buf_v as Dictionary
		active_buffs["sweetness_event_mult"] = maxf(1.0, float(bd.get("sweetness_event_mult", 1.0)))
		active_buffs["sweetness_event_timer"] = maxf(0.0, float(bd.get("sweetness_event_timer", 0.0)))
		active_buffs["fever_mult"] = maxf(1.0, float(bd.get("fever_mult", 1.0)))
		active_buffs["fever_timer"] = maxf(0.0, float(bd.get("fever_timer", 0.0)))
