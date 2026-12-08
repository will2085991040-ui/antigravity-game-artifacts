extends Node
## Loads and indexes all JSON configuration files from res://data/ safely on boot.

const DATA_DIR: String = "res://data/"

var economy: Dictionary = {}
var stations_data: Dictionary = {}
var bunnies_data: Dictionary = {}
var events_data: Dictionary = {}
var furniture_data: Dictionary = {}
var gacha_data: Dictionary = {}
var collectibles_data: Dictionary = {}
var candies_mapping: Dictionary = {}
var rest_stations_data: Dictionary = {}
var fish_aquarium_data: Dictionary = {}
var pets_friends_data: Dictionary = {}

# Public v3.0 indexes (shared contract with Specialists B/C/D)
var rest_stations_by_id: Dictionary = {}
var all_rest_station_defs: Array = []
var fish_by_id: Dictionary = {}
var all_fish_defs: Array = []
var fish_config: Dictionary = {}
var pets_by_id: Dictionary = {}
var all_pet_defs: Array = []
var pets_config: Dictionary = {}

var _stations_by_id: Dictionary = {}
var _all_station_defs: Array = []
var _floors_by_index: Dictionary = {}
var _all_floor_defs: Array = []
var _candies_by_id: Dictionary = {}
var _breeds_by_id: Dictionary = {}
var _all_breed_defs: Array = []
var _furniture_by_id: Dictionary = {}
var _all_furniture_defs: Array = []
var _collectibles_by_id: Dictionary = {}
var _all_collectible_defs: Array = []
var _events_by_id: Dictionary = {}
var _all_event_defs: Array = []


func _ready() -> void:
	reload_all()


func reload_all() -> void:
	economy = _merge_defaults(_load_json_dict("economy.json"), _default_economy())
	stations_data = _load_json_dict("stations.json")
	if stations_data.is_empty():
		stations_data = _default_stations()
	bunnies_data = _load_json_dict("bunnies.json")
	if bunnies_data.is_empty():
		bunnies_data = _default_bunnies()
	events_data = _load_json_dict("events.json")
	if events_data.is_empty():
		events_data = _default_events()
	furniture_data = _load_json_dict("furniture.json")
	if furniture_data.is_empty():
		furniture_data = _default_furniture()
	gacha_data = _load_json_dict("gacha.json")
	if gacha_data.is_empty():
		gacha_data = _default_gacha()
	collectibles_data = _load_json_dict("collectibles.json")
	if collectibles_data.is_empty():
		collectibles_data = _default_collectibles()
	candies_mapping = _load_json_dict("candies_mapping.json")
	rest_stations_data = _load_json_dict("rest_stations.json")
	if rest_stations_data.is_empty():
		rest_stations_data = _default_rest_stations()
	fish_aquarium_data = _load_json_dict("fish_aquarium.json")
	if fish_aquarium_data.is_empty():
		fish_aquarium_data = _default_fish_aquarium()
	pets_friends_data = _load_json_dict("pets_friends.json")
	if pets_friends_data.is_empty():
		pets_friends_data = _default_pets_friends()

	_rebuild_indexes()


func _load_json_dict(file_name: String) -> Dictionary:
	var full_path: String = DATA_DIR + file_name
	if not FileAccess.file_exists(full_path):
		return {}
	var file: FileAccess = FileAccess.open(full_path, FileAccess.READ)
	if file == null:
		push_warning("DataRegistry: failed to open %s" % full_path)
		return {}
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("DataRegistry: root of %s is not a Dictionary" % full_path)
	return {}


func _merge_defaults(loaded: Dictionary, defaults: Dictionary) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	for k in loaded.keys():
		out[k] = loaded[k]
	return out


func _rebuild_indexes() -> void:
	_stations_by_id.clear()
	_all_station_defs.clear()
	_floors_by_index.clear()
	_all_floor_defs.clear()
	_candies_by_id.clear()
	_breeds_by_id.clear()
	_all_breed_defs.clear()
	_furniture_by_id.clear()
	_all_furniture_defs.clear()
	_collectibles_by_id.clear()
	_all_collectible_defs.clear()
	_events_by_id.clear()
	_all_event_defs.clear()
	rest_stations_by_id.clear()
	all_rest_station_defs.clear()
	fish_by_id.clear()
	all_fish_defs.clear()
	fish_config.clear()
	pets_by_id.clear()
	all_pet_defs.clear()
	pets_config.clear()

	# Index stations (master + ingredient)
	var master_list: Variant = stations_data.get("master_stations", [])
	if master_list is Array:
		for item in master_list:
			if item is Dictionary:
				_index_station(item as Dictionary)
	var ing_list: Variant = stations_data.get("ingredient_stations", [])
	if ing_list is Array:
		for item in ing_list:
			if item is Dictionary:
				_index_station(item as Dictionary)

	_all_station_defs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("unlock_order", 0)) < int(b.get("unlock_order", 0))
	)

	# Index floors
	var floors_list: Variant = stations_data.get("floors", [])
	if floors_list is Array:
		for item in floors_list:
			if item is Dictionary:
				var fdict: Dictionary = item as Dictionary
				var fidx: int = int(fdict.get("floor_index", 1))
				_floors_by_index[fidx] = fdict
				_all_floor_defs.append(fdict)
	_all_floor_defs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("floor_index", 0)) < int(b.get("floor_index", 0))
	)

	# Index optional standalone candies from candies_mapping if any
	var extra_candies: Variant = candies_mapping.get("candies", [])
	if extra_candies is Array:
		for item in extra_candies:
			if item is Dictionary:
				var cdict: Dictionary = item as Dictionary
				var cid: String = str(cdict.get("id", ""))
				if not cid.is_empty() and not _candies_by_id.has(cid):
					_candies_by_id[cid] = cdict

	# Index bunny breeds
	var breeds_list: Variant = bunnies_data.get("breeds", [])
	if breeds_list is Array:
		for item in breeds_list:
			if item is Dictionary:
				var bdict: Dictionary = item as Dictionary
				var bid: String = str(bdict.get("id", ""))
				if not bid.is_empty():
					_breeds_by_id[bid] = bdict
					_all_breed_defs.append(bdict)

	# Index furniture
	var furn_list: Variant = furniture_data.get("items", [])
	if furn_list is Array:
		for item in furn_list:
			if item is Dictionary:
				var fitem: Dictionary = item as Dictionary
				var fid: String = str(fitem.get("id", ""))
				if not fid.is_empty():
					_furniture_by_id[fid] = fitem
					_all_furniture_defs.append(fitem)

	# Index collectibles
	var col_list: Variant = collectibles_data.get("items", [])
	if col_list is Array:
		for item in col_list:
			if item is Dictionary:
				var citem: Dictionary = item as Dictionary
				var col_id: String = str(citem.get("id", ""))
				if not col_id.is_empty():
					_collectibles_by_id[col_id] = citem
					_all_collectible_defs.append(citem)

	# Index events
	var ev_list: Variant = events_data.get("events", [])
	if ev_list is Array:
		for item in ev_list:
			if item is Dictionary:
				var eitem: Dictionary = item as Dictionary
				var eid: String = str(eitem.get("id", ""))
				if not eid.is_empty():
					_events_by_id[eid] = eitem
					_all_event_defs.append(eitem)

	# Index v3.0 rest facilities
	var rest_list: Variant = rest_stations_data.get("rest_stations", [])
	if rest_list is Array:
		for item in rest_list:
			if item is Dictionary:
				var ritem: Dictionary = item as Dictionary
				var rid: String = str(ritem.get("id", ""))
				if not rid.is_empty():
					rest_stations_by_id[rid] = ritem
					all_rest_station_defs.append(ritem)
	all_rest_station_defs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: int = int(a.get("floor_index", 1))
		var fb: int = int(b.get("floor_index", 1))
		if fa != fb:
			return fa < fb
		return int(a.get("unlock_order", 0)) < int(b.get("unlock_order", 0))
	)

	# Index v3.0 fish & aquarium config
	fish_config = {
		"daily_free_baits": int(fish_aquarium_data.get("daily_free_baits", 5)),
		"max_baits": int(fish_aquarium_data.get("max_baits", 10)),
		"bait_recharge_seconds": int(fish_aquarium_data.get("bait_recharge_seconds", 1800)),
		"aquarium_max_fish": int(fish_aquarium_data.get("aquarium_max_fish", 80)),
		"aquarium_max_bunnies": int(fish_aquarium_data.get("aquarium_max_bunnies", 3)),
	}
	var fish_list: Variant = fish_aquarium_data.get("fish", [])
	if fish_list is Array:
		for item in fish_list:
			if item is Dictionary:
				var fitem: Dictionary = item as Dictionary
				var fid: String = str(fitem.get("id", ""))
				if not fid.is_empty():
					fish_by_id[fid] = fitem
					all_fish_defs.append(fitem)

	# Index v3.0 mini-pet friends & unlock thresholds
	pets_config = {
		"heart_unlock_pet_slot_2": int(pets_friends_data.get("heart_unlock_pet_slot_2", 5)),
		"heart_unlock_acc_slot_2": int(pets_friends_data.get("heart_unlock_acc_slot_2", 7)),
	}
	var pets_list: Variant = pets_friends_data.get("pets", [])
	if pets_list is Array:
		for item in pets_list:
			if item is Dictionary:
				var pitem: Dictionary = item as Dictionary
				var pid: String = str(pitem.get("id", ""))
				if not pid.is_empty():
					pets_by_id[pid] = pitem
					all_pet_defs.append(pitem)


func _index_station(sdict: Dictionary) -> void:
	var sid: String = str(sdict.get("id", ""))
	if sid.is_empty():
		return
	_stations_by_id[sid] = sdict
	_all_station_defs.append(sdict)
	var candies: Variant = sdict.get("candies", [])
	if candies is Array:
		for c in candies:
			if c is Dictionary:
				var cdict: Dictionary = c as Dictionary
				var cid: String = str(cdict.get("id", ""))
				if not cid.is_empty():
					var merged: Dictionary = cdict.duplicate(true)
					if not merged.has("station_id"):
						merged["station_id"] = sid
					_candies_by_id[cid] = merged


func get_station_def(id: String) -> Dictionary:
	var val: Variant = _stations_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_floor_def(idx: int) -> Dictionary:
	var val: Variant = _floors_by_index.get(idx, {})
	return val as Dictionary if val is Dictionary else {}


func get_candy_def(id: String) -> Dictionary:
	var val: Variant = _candies_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_breed_def(id: String) -> Dictionary:
	var val: Variant = _breeds_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_furniture_def(id: String) -> Dictionary:
	var val: Variant = _furniture_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_collectible_def(id: String) -> Dictionary:
	var val: Variant = _collectibles_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_event_def(id: String) -> Dictionary:
	var val: Variant = _events_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_all_station_defs() -> Array:
	return _all_station_defs


func get_all_floor_defs() -> Array:
	return _all_floor_defs


func get_all_breed_defs() -> Array:
	return _all_breed_defs


func get_all_furniture_defs() -> Array:
	return _all_furniture_defs


func get_all_collectible_defs() -> Array:
	return _all_collectible_defs


func get_all_event_defs() -> Array:
	return _all_event_defs


func get_rest_station_def(id: String) -> Dictionary:
	var val: Variant = rest_stations_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_all_rest_station_defs() -> Array:
	return all_rest_station_defs


func get_fish_def(id: String) -> Dictionary:
	var val: Variant = fish_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_all_fish_defs() -> Array:
	return all_fish_defs


func get_pet_def(id: String) -> Dictionary:
	var val: Variant = pets_by_id.get(id, {})
	return val as Dictionary if val is Dictionary else {}


func get_all_pet_defs() -> Array:
	return all_pet_defs


func get_economy_value(key: String, default_val: Variant) -> Variant:
	return economy.get(key, default_val)


# --- Safe fallback defaults (used only if data/*.json files are absent during tests) ---

func _default_economy() -> Dictionary:
	return {
		"big_number_suffixes": ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"],
		"base_upgrade_growth_rate": 1.07,
		"base_output_growth_rate": 1.06,
		"recipe_upgrade_growth_rate": 1.18,
		"offline_cap_seconds": 10800,
		"offline_rate_factor": 0.6,
		"sweetness_mult_per_point": 0.005,
		"ad_double_multiplier": 2.0,
		"reroll_star_candy_cost": 50,
		"gacha_star_candy_cost": 100,
		"furniture_shop_refresh_seconds": 3600,
		"furniture_shop_daily_ad_limit": 5,
		"photo_cooldown_seconds": 60,
		"photo_base_reward_decor": 25,
		"daily_first_photo_multiplier": 2.0,
		"feed_candy_sweetness_cost": 10,
		"max_station_level": 24000,
		"max_recipe_level": 1100,
		"sale_tray_slots": 8,
		"overflow_sale_factor": 0.5,
		"critical_candy_rate": 0.05,
		"critical_candy_mult": 5.0,
		"night_sweetness_mult": 1.5,
		"fever_speed_mult": 2.0,
		"fever_duration_sec": 300.0,
		"choco_mole_unlock_stars": 150,
		"penguin_angler_unlock_stars": 120,
		"redpanda_claw_unlock_stars": 120,
		"rest_upgrade_growth_rate": 1.134,
		"rest_sweetness_growth_per_level": 0.055,
		"starter_sweetness": 600,
	}


func _default_stations() -> Dictionary:
	return {
		"master_stations": [
			{
				"id": "master_hard_candy",
				"name": "熬糖锅",
				"category": "master",
				"master_line": "hard_candy",
				"unlock_order": 1,
				"floor_index": 1,
				"unlock_cost_mantissa": 0.0,
				"unlock_cost_exp": 0,
				"base_output_mantissa": 1.0,
				"base_output_exp": 1,
				"cycle_seconds": 3.0,
				"price_bonus_per_level": 0.05,
				"candies": [
					{"id": "candy_milk_drop", "name": "奶霜水果糖", "master_line": "hard_candy", "color_hex": "#F9B8CE"}
				],
				"cats_and_soup_origin": "熬汤锅",
				"color_hex": "#F9B8CE",
				"icon_key": "master_hard_candy",
			},
			{
				"id": "master_gummy",
				"name": "果胶煮锅",
				"category": "master",
				"master_line": "gummy",
				"unlock_order": 2,
				"floor_index": 1,
				"unlock_cost_mantissa": 1.5,
				"unlock_cost_exp": 2,
				"base_output_mantissa": 2.5,
				"base_output_exp": 1,
				"cycle_seconds": 3.5,
				"price_bonus_per_level": 0.06,
				"candies": [
					{"id": "candy_peach_gummy", "name": "蜜桃软糖", "master_line": "gummy", "color_hex": "#FFE28A"}
				],
				"cats_and_soup_origin": "榨汁机",
				"color_hex": "#FFE28A",
				"icon_key": "master_gummy",
			},
			{
				"id": "master_chocolate",
				"name": "巧克力熔炉",
				"category": "master",
				"master_line": "chocolate",
				"unlock_order": 3,
				"floor_index": 1,
				"unlock_cost_mantissa": 1.0,
				"unlock_cost_exp": 3,
				"base_output_mantissa": 6.0,
				"base_output_exp": 1,
				"cycle_seconds": 4.0,
				"price_bonus_per_level": 0.08,
				"candies": [
					{"id": "candy_cocoa_truffle", "name": "可可松露", "master_line": "chocolate", "color_hex": "#D6A577"}
				],
				"cats_and_soup_origin": "炒菜锅",
				"color_hex": "#D6A577",
				"icon_key": "master_chocolate",
			},
		],
		"ingredient_stations": [],
		"floors": [
			{
				"floor_index": 1,
				"name": "奶油糖果工坊",
				"theme_id": "cream_mint",
				"unlock_cost_mantissa": 0.0,
				"unlock_cost_exp": 0,
				"wall_color_hex": "#FFF5E4",
				"stripe_color_hex": "#DCECE5",
				"wood_color_hex": "#D6A577",
				"slots_count": 3,
			},
			{
				"floor_index": 2,
				"name": "草莓烘焙夹层",
				"theme_id": "strawberry",
				"unlock_cost_mantissa": 5.0,
				"unlock_cost_exp": 3,
				"wall_color_hex": "#FFF0F4",
				"stripe_color_hex": "#F9D8E4",
				"wood_color_hex": "#D6A577",
				"slots_count": 3,
			},
		],
	}


func _default_bunnies() -> Dictionary:
	return {
		"breeds": [
			{"id": "breed_cream_lop", "name": "奶油垂耳兔", "rarity": "R", "coat_hex": "#FFF5E4", "ear_hex": "#F9B8CE"},
			{"id": "breed_cocoa_dutch", "name": "可可道奇兔", "rarity": "N", "coat_hex": "#E8D2BE", "ear_hex": "#8B5E3C"},
			{"id": "breed_mint_angora", "name": "薄荷安哥拉兔", "rarity": "SR", "coat_hex": "#E6F4EE", "ear_hex": "#9FD5C0"},
			{"id": "breed_starlight_rex", "name": "星光雷克斯兔", "rarity": "SSR", "coat_hex": "#EFE8FA", "ear_hex": "#FFE28A"},
		],
		"rarities": {
			"N": {"weight": 50, "mult": 1.0},
			"R": {"weight": 32, "mult": 1.15},
			"SR": {"weight": 14, "mult": 1.35},
			"SSR": {"weight": 4, "mult": 1.6},
		},
		"secondary_skill_pool": [
			{"id": "offline_bonus", "name": "梦游煮糖", "type": "offline_rate", "value": 0.2},
			{"id": "speed_bonus", "name": "兔耳加速", "type": "cook_speed", "value": 0.1},
			{"id": "all_candy_bonus", "name": "甜蜜祝福", "type": "all_output", "value": 0.12},
			{"id": "event_bonus", "name": "招财铃铛", "type": "event_bonus", "value": 0.15},
		],
		"heart_points_array": [0, 20, 50, 100, 200, 400, 800, 1500, 3000, 6000],
		"heart_star_matrix": [
			[1.0, 1.1, 1.2, 1.35, 1.5, 1.7, 2.0, 2.4, 2.9, 3.5],
			[1.2, 1.35, 1.5, 1.7, 1.95, 2.25, 2.6, 3.1, 3.7, 4.5],
			[1.5, 1.7, 1.95, 2.2, 2.55, 2.95, 3.45, 4.1, 4.9, 6.0],
			[2.0, 2.25, 2.6, 3.0, 3.5, 4.1, 4.8, 5.7, 6.8, 8.2],
			[2.8, 3.2, 3.7, 4.3, 5.0, 5.8, 6.8, 8.0, 9.5, 11.5],
			[4.0, 4.6, 5.3, 6.2, 7.2, 8.4, 9.8, 11.5, 13.5, 16.0],
		],
		"default_names": ["奶霜糖糖", "布丁团团", "草莓泡芙", "薄荷球球", "焦糖豆豆", "蜜桃麻薯", "星尘糯糯", "可可卷卷"],
	}


func _default_events() -> Dictionary:
	return {
		"events": [
			{
				"id": "event_candy_jar_fairy",
				"name": "糖果罐精灵",
				"icon_key": "fairy",
				"spawn_interval_sec": 60,
				"stay_duration_sec": 45,
				"reward_type": "gold_hours",
				"reward_value": 0.25,
				"allow_ad_double": true,
				"description": "飘来的糖果罐精灵送来一罐热乎乎的金币！",
			},
			{
				"id": "event_star_balloon",
				"name": "星星糖气球",
				"icon_key": "balloon",
				"spawn_interval_sec": 90,
				"stay_duration_sec": 40,
				"reward_type": "star_candy",
				"reward_value": 15,
				"allow_ad_double": true,
				"description": "戳破路过的星星糖热气球获得闪亮星星糖！",
			},
		],
	}


func _default_furniture() -> Dictionary:
	return {
		"themes": ["cream_bakery", "pastel_arcade"],
		"items": [
			{"id": "wp_mint_stripe", "name": "薄荷条纹壁纸", "theme": "cream_bakery", "slot": "wp", "cost_decor": 30, "is_arcade_console": false, "color_hex": "#DCECE5", "accent_hex": "#FFF5E4"},
			{"id": "fl_caramel_wood", "name": "焦糖木纹地板", "theme": "cream_bakery", "slot": "fl", "cost_decor": 30, "is_arcade_console": false, "color_hex": "#D6A577", "accent_hex": "#B88456"},
			{"id": "arcade_candy_console", "name": "糖果街机", "theme": "pastel_arcade", "slot": "fo", "cost_decor": 120, "is_arcade_console": true, "color_hex": "#F9B8CE", "accent_hex": "#FFE28A"},
		],
	}


func _default_gacha() -> Dictionary:
	return {
		"pity_threshold": 10,
		"pools": [
			{"rarity": "R", "weight": 65, "items": ["col_standee_milk"]},
			{"rarity": "SR", "weight": 28, "items": ["col_badge_berry"]},
			{"rarity": "SSR", "weight": 7, "items": ["col_standee_starlight"]},
		],
	}


func _default_collectibles() -> Dictionary:
	return {
		"items": [
			{"id": "col_standee_milk", "name": "奶霜兔亚克力立牌", "kind": "standee", "rarity": "R", "series": "cream", "bonus_mult": 0.05, "color_hex": "#FFF5E4", "accent_hex": "#F9B8CE", "desc": "放在糖果架旁散发香甜奶香。"},
			{"id": "col_badge_berry", "name": "草莓泡芙闪耀吧唧", "kind": "badge", "rarity": "SR", "series": "berry", "bonus_mult": 0.12, "color_hex": "#F9B8CE", "accent_hex": "#FFFFFF", "desc": "珠光闪粉徽章，全塔收益提升！"},
			{"id": "col_standee_starlight", "name": "星夜主厨限定立牌", "kind": "standee", "rarity": "SSR", "series": "starlight", "bonus_mult": 0.25, "color_hex": "#D8C8F2", "accent_hex": "#FFE28A", "desc": "珍藏级限定立牌，星光熠熠！"},
		],
	}


func _default_rest_stations() -> Dictionary:
	return {
		"rest_stations": [
			{
				"id": "rest_cotton_tree",
				"name": "棉花糖树荫",
				"desc": "兔兔们最爱在蓬松棉花糖树下打盹，醒来就能收获满满甜蜜值！",
				"floor_index": 1,
				"unlock_order": 1,
				"unlock_cost_mantissa": 1.2,
				"unlock_cost_exp": 2,
				"base_sweetness": 12.0,
				"cycle_seconds": 8.0,
				"anim_style": "nap",
				"accent_hex": "#FAD4E2",
				"art_path": "rest/rest_cotton_tree.png",
			},
		],
	}


func _default_fish_aquarium() -> Dictionary:
	return {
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
				"weight": 30,
			},
		],
	}


func _default_pets_friends() -> Dictionary:
	return {
		"heart_unlock_pet_slot_2": 5,
		"heart_unlock_acc_slot_2": 7,
		"pets": [
			{
				"id": "pet_mochi_duckling",
				"name": "麻薯小鸭",
				"rarity": "common",
				"motion": "ground",
				"passive_bonus_type": "candy_price",
				"passive_bonus_value": 0.04,
				"unlock_cost_stars": 0,
				"color_hex": "#FFF4CC",
				"art_path": "pets/pet_mochi_duckling.png",
			},
		],
	}
