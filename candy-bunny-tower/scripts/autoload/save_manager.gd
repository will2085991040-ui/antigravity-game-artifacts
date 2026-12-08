extends Node
## JSON persistence with schema versioning, SHA-256 checksum, backup fallback, autosave, and offline earnings.

const SAVE_PATH: String = "user://save_v1.json"
const BACKUP_PATH: String = "user://save_v1.bak.json"
const SCHEMA_VERSION: int = 3
const AUTO_SAVE_INTERVAL_SEC: float = 20.0
const CHECKSUM_SALT: String = "cbt_v1_candy_bunny_tower_2026"

var pending_offline_report: Dictionary = {}
var has_loaded_save: bool = false

var _auto_save_timer: float = 0.0


func _ready() -> void:
	if FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(BACKUP_PATH):
		load_game()
	else:
		GameManager.ensure_starter_state(true)
		SignalBus.game_loaded.emit()


func _process(delta: float) -> void:
	_auto_save_timer += delta
	if _auto_save_timer >= AUTO_SAVE_INTERVAL_SEC:
		_auto_save_timer = 0.0
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()


func save_game() -> bool:
	var meta_node: Node = get_node_or_null("/root/MetaSystemsManager")
	var meta_payload: Dictionary = {}
	if meta_node != null and meta_node.has_method("serialize"):
		meta_payload = meta_node.call("serialize") as Dictionary
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"last_unix_time": int(Time.get_unix_time_from_system()),
		"last_monotonic_ms": Time.get_ticks_msec(),
		"economy": EconomyManager.serialize(),
		"game": GameManager.serialize(),
		"meta": meta_payload,
		"time_weather": TimeWeatherManager.serialize(),
		"stats": StatTracker.serialize(),
		"audio": AudioManager.serialize(),
	}
	payload["checksum"] = _compute_checksum(payload)

	var json_text: String = JSON.stringify(payload, "\t", true)

	# Keep last valid save as backup before overwriting
	if FileAccess.file_exists(SAVE_PATH):
		var old_file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
		if old_file != null:
			var old_text: String = old_file.get_as_text()
			old_file.close()
			if not old_text.is_empty():
				var bak: FileAccess = FileAccess.open(BACKUP_PATH, FileAccess.WRITE)
				if bak != null:
					bak.store_string(old_text)
					bak.close()

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager: failed to open %s for writing" % SAVE_PATH)
		return false
	file.store_string(json_text)
	file.close()
	return true


func load_game() -> bool:
	var data: Dictionary = _read_save_dict(SAVE_PATH)
	if data.is_empty() and FileAccess.file_exists(BACKUP_PATH):
		push_warning("SaveManager: primary save unreadable, trying backup")
		data = _read_save_dict(BACKUP_PATH)

	if data.is_empty():
		GameManager.ensure_starter_state(true)
		SignalBus.game_loaded.emit()
		return false

	# Validate integrity checksum (warn on mismatch but avoid wiping legitimate edits)
	var saved_sum: String = str(data.get("checksum", ""))
	var check_copy: Dictionary = data.duplicate(true)
	check_copy.erase("checksum")
	if not saved_sum.is_empty() and saved_sum != _compute_checksum(check_copy):
		push_warning("SaveManager: save checksum mismatch detected")

	data = migrate_save(data)

	# Restore autoload states in dependency order
	var stats_v: Variant = data.get("stats", {})
	if stats_v is Dictionary:
		StatTracker.deserialize(stats_v as Dictionary)

	var tw_v: Variant = data.get("time_weather", {})
	if tw_v is Dictionary:
		TimeWeatherManager.deserialize(tw_v as Dictionary)

	var audio_v: Variant = data.get("audio", {})
	if audio_v is Dictionary:
		AudioManager.deserialize(audio_v as Dictionary)

	var econ_v: Variant = data.get("economy", {})
	if econ_v is Dictionary:
		EconomyManager.deserialize(econ_v as Dictionary)

	var game_v: Variant = data.get("game", {})
	if game_v is Dictionary:
		GameManager.deserialize(game_v as Dictionary)

	var meta_v: Variant = data.get("meta", {})
	var meta_node: Node = get_node_or_null("/root/MetaSystemsManager")
	if meta_v is Dictionary and meta_node != null and meta_node.has_method("deserialize"):
		meta_node.call("deserialize", meta_v as Dictionary)

	has_loaded_save = true

	# Compute offline earnings with clock rollback detection
	var last_unix: float = float(data.get("last_unix_time", 0.0))
	if last_unix > 0.0:
		var now_unix: float = Time.get_unix_time_from_system()
		var offline_sec: float = now_unix - last_unix
		var report: Dictionary = EconomyManager.calculate_offline_earnings(offline_sec)
		if bool(report.get("clock_tampered", false)):
			pending_offline_report = report
			SignalBus.offline_report_ready.emit(pending_offline_report)
		else:
			var gold_bn: BigNumber = _variant_to_bn(report.get("gold", null))
			var sweet_bn: BigNumber = _variant_to_bn(report.get("sweetness", null))
			if float(report.get("capped_seconds", 0.0)) >= 10.0 and ((not gold_bn.is_zero()) or (not sweet_bn.is_zero())):
				# Auto-credit 1x base immediately so progress is never lost even if popup is skipped
				if not gold_bn.is_zero():
					EconomyManager.add_gold(gold_bn)
				if not sweet_bn.is_zero():
					EconomyManager.add_sweetness(sweet_bn)
				report["base_credited"] = true
				pending_offline_report = report
				SignalBus.offline_report_ready.emit(pending_offline_report)

	SignalBus.game_loaded.emit()
	return true


func claim_offline_report(ad_double: bool = false) -> Dictionary:
	if pending_offline_report.is_empty():
		return {}
	var report: Dictionary = pending_offline_report.duplicate(true)
	if not bool(report.get("clock_tampered", false)):
		var gold_bn: BigNumber = _variant_to_bn(report.get("gold", null))
		var sweet_bn: BigNumber = _variant_to_bn(report.get("sweetness", null))
		var already_credited: bool = bool(report.get("base_credited", false))
		if not already_credited:
			if not gold_bn.is_zero():
				EconomyManager.add_gold(gold_bn)
			if not sweet_bn.is_zero():
				EconomyManager.add_sweetness(sweet_bn)
		if ad_double:
			var extra_mult: float = maxf(1.0, float(DataRegistry.get_economy_value("ad_double_multiplier", 2.0)) - 1.0)
			if not gold_bn.is_zero():
				EconomyManager.add_gold(gold_bn.mul_float(extra_mult))
			if not sweet_bn.is_zero():
				EconomyManager.add_sweetness(sweet_bn.mul_float(extra_mult))
		report["claimed"] = true
		report["doubled"] = ad_double
		AudioManager.play_sfx("coin")

	pending_offline_report.clear()
	save_game()
	return report


func migrate_save(data: Dictionary) -> Dictionary:
	var migrated: Dictionary = data.duplicate(true)
	var ver: int = int(migrated.get("schema_version", 1))

	# Future migration hooks (v1 -> v2, etc.)
	if ver < 1:
		migrated["schema_version"] = 1
		ver = 1

	# v1 -> v2 migration: add MetaSystemsManager section cleanly
	if ver < 2:
		if not migrated.has("meta") or not (migrated["meta"] is Dictionary):
			migrated["meta"] = {}
		migrated["schema_version"] = 2
		ver = 2

	# Ensure top-level dictionaries exist
	for section in ["economy", "game", "meta", "time_weather", "stats", "audio"]:
		if not migrated.has(section) or not (migrated[section] is Dictionary):
			migrated[section] = {}

	# v2 -> v3 migration: Cats & Soup parity dual-currency, rest stations, sale tray, fishing, pets, claw, storage
	if ver < 3:
		var econ: Dictionary = migrated["economy"] as Dictionary
		var cur: Dictionary = econ.get("currencies", {}) as Dictionary if econ.get("currencies", {}) is Dictionary else {}
		if not econ.has("sweetness_bn") or not (econ["sweetness_bn"] is Dictionary):
			var legacy_sw: float = maxf(float(cur.get("sweetness", 0)), 600.0)
			econ["sweetness_bn"] = BigNumber.from_float(legacy_sw).to_dict()
			cur["sweetness"] = int(round(legacy_sw))
			econ["currencies"] = cur
		var ab: Dictionary = econ.get("active_buffs", {}) as Dictionary if econ.get("active_buffs", {}) is Dictionary else {}
		if not ab.has("fever_mult"):
			ab["fever_mult"] = 1.0
		if not ab.has("fever_timer"):
			ab["fever_timer"] = 0.0
		econ["active_buffs"] = ab
		migrated["economy"] = econ

		var gm: Dictionary = migrated["game"] as Dictionary
		if not gm.has("rest_stations") or not (gm["rest_stations"] is Dictionary):
			gm["rest_stations"] = {}
		if not gm.has("sale_tray") or not (gm["sale_tray"] is Array):
			gm["sale_tray"] = []
		if not gm.has("choco_mole_unlocked"):
			gm["choco_mole_unlocked"] = false
		if not gm.has("fishing_baits"):
			gm["fishing_baits"] = 5
		if not gm.has("pond_level"):
			gm["pond_level"] = 1
		if not gm.has("pond_xp"):
			gm["pond_xp"] = 0
		if not gm.has("fish_inventory") or not (gm["fish_inventory"] is Dictionary):
			gm["fish_inventory"] = {}
		if not gm.has("fish_discovered") or not (gm["fish_discovered"] is Dictionary):
			gm["fish_discovered"] = {}
		if not gm.has("aquarium_fish") or not (gm["aquarium_fish"] is Array):
			gm["aquarium_fish"] = []
		if not gm.has("aquarium_bunnies") or not (gm["aquarium_bunnies"] is Array):
			gm["aquarium_bunnies"] = []
		if not gm.has("penguin_angler_unlocked"):
			gm["penguin_angler_unlocked"] = false
		if not gm.has("owned_pets") or not (gm["owned_pets"] is Dictionary):
			gm["owned_pets"] = {"pet_mochi_duckling": true}
		if not gm.has("claw_attempts"):
			gm["claw_attempts"] = 5
		if not gm.has("redpanda_claw_unlocked"):
			gm["redpanda_claw_unlocked"] = false
		if not gm.has("stored_stations") or not (gm["stored_stations"] is Dictionary):
			gm["stored_stations"] = {}
		if not gm.has("active_lamp_id"):
			gm["active_lamp_id"] = "lamp_honey_tulip"
		if not gm.has("active_theme_id"):
			gm["active_theme_id"] = "theme_mint_cream"

		var bunnies_v: Variant = gm.get("bunnies", {})
		if bunnies_v is Dictionary:
			for b_uid in (bunnies_v as Dictionary).keys():
				var b_v: Variant = (bunnies_v as Dictionary)[b_uid]
				if b_v is Dictionary:
					var bdict: Dictionary = b_v as Dictionary
					if not bdict.has("pets") or not (bdict["pets"] is Array):
						bdict["pets"] = ["", ""]
					if not bdict.has("accessories") or not (bdict["accessories"] is Array):
						bdict["accessories"] = ["", ""]
		migrated["game"] = gm
		migrated["schema_version"] = 3
		ver = 3

	migrated["schema_version"] = SCHEMA_VERSION
	return migrated


func _variant_to_bn(v: Variant) -> BigNumber:
	if v is BigNumber:
		return (v as BigNumber).clone()
	if v is Dictionary:
		return BigNumber.from_dict(v as Dictionary)
	if v is int or v is float:
		return BigNumber.from_float(float(v))
	return BigNumber.zero()


func delete_save_and_reset() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	if FileAccess.file_exists(BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_PATH))
	pending_offline_report.clear()
	has_loaded_save = false
	GameManager.init_new_game(false)
	SignalBus.game_loaded.emit()


func _read_save_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _compute_checksum(payload_without_checksum: Dictionary) -> String:
	# Normalize int/float representation identically across pre-save and post-JSON.parse_string
	var raw: String = JSON.stringify(payload_without_checksum, "", true)
	var normalized: Variant = JSON.parse_string(raw)
	var canonical: String = JSON.stringify(normalized, "", true) if normalized != null else raw
	return (canonical + "|" + CHECKSUM_SALT).sha256_text()
