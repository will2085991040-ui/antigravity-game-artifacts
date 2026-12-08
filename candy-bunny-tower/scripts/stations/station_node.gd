extends Node2D
class_name StationNode
## Hand-drawn Candy Station with 4 distinct cozy themes (pot, mold, hearth, prep),
## 3-Tier visual evolution (Lv 1-24 / 25-99 / 100+), slim pastel progress bar,
## tucked top-right Lv badge & high-contrast cream name pill, crisp AI PNG support,
## and elastic squash-stretch + golden sparkle burst micro-interactions.

signal station_clicked(station_uid: String)
signal quick_upgrade_requested(station_uid: String)

const PNG_DRAW_SIZE := Vector2(112.0, 112.0)

var station_uid: String = ""
var station_id: String = ""
var station_data: Dictionary = {}
var station_def: Dictionary = {}

var level: int = 1
var visual_tier: int = 1 # 1: Lv1-24, 2: Lv25-99, 3: Lv100+
var station_style: String = "pot" # "pot", "mold", "hearth", "prep"
var candy_color: Color = CandyDraw.PINK_SOFT
var accent_color: Color = CandyDraw.WOOD_LIGHT
var station_name: String = "熬糖锅"
var progress: float = 0.0

var _time: float = 0.0
var _phase_offset: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _squash_tween: Tween = null
var _click_flash: float = 0.0
var _steam_puffs: Array = [] # [{pos, vel, age, max_age, r, color}]
var _mini_candies: Array = [] # [{pos, vel, age, max_age, color, rot}]
var _sparkle_bursts: Array = [] # [{pos, vel, age, max_age, size, color, spin}]
var _steam_timer: float = 0.0

var _level_label: Label = null
var _name_label: Label = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_phase_offset = randf() * TAU
	_ensure_labels()
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null and sb.has_signal("station_upgraded"):
		if not sb.is_connected("station_upgraded", _on_station_upgraded):
			sb.connect("station_upgraded", _on_station_upgraded)
	queue_redraw()


func _ensure_labels() -> void:
	# Lv.X badge tucked neatly at the top-right corner of the station
	_level_label = get_node_or_null("LevelBadge") as Label
	if _level_label == null:
		_level_label = Label.new()
		_level_label.name = "LevelBadge"
		add_child(_level_label)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.position = Vector2(15.0, -106.0)
	_level_label.size = Vector2(50.0, 20.0)
	_level_label.z_index = 4
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.label_settings = _make_pill_label_settings(11, CandyDraw.OUTLINE_DARK)

	# Station name tucked neatly inside a high-contrast cream pill directly below the progress bar
	_name_label = get_node_or_null("NameLabel") as Label
	if _name_label == null:
		_name_label = Label.new()
		_name_label.name = "NameLabel"
		add_child(_name_label)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-50.0, 23.0)
	_name_label.size = Vector2(100.0, 21.0)
	_name_label.z_index = 4
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.label_settings = _make_pill_label_settings(12, CandyDraw.OUTLINE_DARK)


func _make_pill_label_settings(font_size: int, font_color: Color) -> LabelSettings:
	var ls: LabelSettings = LabelSettings.new()
	ls.font_size = font_size
	ls.font_color = font_color
	ls.outline_color = Color(1.0, 0.99, 0.95, 0.85)
	ls.outline_size = 1
	return ls


func setup(p_station_uid: String, p_station_data: Dictionary = {}) -> void:
	station_uid = p_station_uid
	if not p_station_data.is_empty():
		station_data = p_station_data
	refresh_from_state()


func refresh_from_state() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not station_uid.is_empty():
		var all_st: Variant = gm.get("stations")
		if all_st is Dictionary and (all_st as Dictionary).has(station_uid):
			station_data = (all_st as Dictionary)[station_uid] as Dictionary

	station_id = str(station_data.get("station_id", station_id))
	level = int(station_data.get("level", 1))
	visual_tier = 3 if level >= 100 else (2 if level >= 25 else 1)

	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if dr != null and dr.has_method("get_station_def") and not station_id.is_empty():
		var fetched: Variant = dr.call("get_station_def", station_id)
		if fetched is Dictionary:
			station_def = fetched as Dictionary

	station_name = str(station_def.get("name", station_id if not station_id.is_empty() else "糖果工坊"))
	station_style = _detect_style()

	var default_candy: Color = _default_style_color(station_style)
	candy_color = CandyDraw.parse_hex(station_def.get("color_hex", ""), default_candy)
	var candies_arr: Variant = station_def.get("candies", [])
	if candies_arr is Array and not (candies_arr as Array).is_empty():
		var first_candy: Variant = (candies_arr as Array)[0]
		if first_candy is Dictionary:
			candy_color = CandyDraw.parse_hex((first_candy as Dictionary).get("color_hex", ""), candy_color)

	accent_color = candy_color.lightened(0.28)
	_sync_progress_value()

	if _level_label != null:
		_level_label.text = "Lv.%d" % level
	if _name_label != null:
		_name_label.text = station_name
	queue_redraw()


func _detect_style() -> String:
	var cat: String = str(station_def.get("category", "")).to_lower()
	var line: String = str(station_def.get("master_line", "")).to_lower()
	var icon_key: String = str(station_def.get("icon_key", "")).to_lower()
	var sid: String = station_id.to_lower()

	if line == "hard_candy" or icon_key.contains("pot") or sid.contains("pot") or sid.contains("hard") or sid.contains("boil"):
		return "pot"
	if line == "gummy" or icon_key.contains("mold") or icon_key.contains("jelly") or sid.contains("gummy") or sid.contains("jelly") or sid.contains("mold"):
		return "mold"
	if line == "chocolate" or icon_key.contains("choco") or icon_key.contains("hearth") or icon_key.contains("oven") or sid.contains("choco") or sid.contains("cocoa_hearth"):
		return "hearth"
	if cat == "ingredient":
		return "prep"
	return "prep"


func _default_style_color(style: String) -> Color:
	match style:
		"pot":
			return Color("#F9B8CE")
		"mold":
			return Color("#8EE3CC")
		"hearth":
			return Color("#C67D52")
		_:
			return Color("#FFE28A")


func _on_station_upgraded(upgraded_uid: String, _new_level: int) -> void:
	if upgraded_uid == station_uid:
		var old_tier: int = visual_tier
		refresh_from_state()
		play_upgrade_celebration(visual_tier > old_tier)


func _sync_progress_value() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not station_uid.is_empty():
		var all_st: Variant = gm.get("stations")
		if all_st is Dictionary and (all_st as Dictionary).has(station_uid):
			var st: Dictionary = (all_st as Dictionary)[station_uid] as Dictionary
			var raw_p: float = float(st.get("progress", 0.0))
			var cycle: float = maxf(float(station_def.get("cycle_seconds", 4.0)), 0.2)
			# Handle both normalized [0..1] and elapsed seconds gracefully
			if raw_p > 1.001:
				progress = clampf(raw_p / cycle, 0.0, 1.0)
			else:
				progress = clampf(raw_p, 0.0, 1.0)


func set_progress(p: float) -> void:
	progress = clampf(p, 0.0, 1.0)


func get_candy_spawn_global_pos() -> Vector2:
	return to_global(Vector2(0.0, -86.0))


func is_hit(global_pos: Vector2) -> bool:
	var lp: Vector2 = to_local(global_pos)
	return Rect2(-56.0, -108.0, 112.0, 148.0).has_point(lp)


func on_tapped() -> void:
	_click_flash = 1.0
	CandyDraw.play_sfx("click")
	# Gently speed up cooking progress by +12% on manual tap for tactile joy!
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not station_uid.is_empty():
		var all_st: Variant = gm.get("stations")
		if all_st is Dictionary and (all_st as Dictionary).has(station_uid):
			var st: Dictionary = (all_st as Dictionary)[station_uid] as Dictionary
			var cur_p: float = float(st.get("progress", 0.0))
			var cycle: float = maxf(float(station_def.get("cycle_seconds", 4.0)), 0.5)
			var boost: float = 0.12 if cur_p <= 1.0 else cycle * 0.12
			st["progress"] = cur_p + boost
	_play_squash_tween(Vector2(1.16, 0.86), Vector2(0.93, 1.09))
	_spawn_steam(3, CandyDraw.STAR_YELLOW)
	_spawn_sparkle_burst(7, Vector2(0.0, -52.0), 1.0)
	station_clicked.emit(station_uid)


func play_produce_pop(override_color: Color = Color.TRANSPARENT) -> void:
	var c: Color = override_color if override_color.a > 0.1 else candy_color
	_play_squash_tween(Vector2(1.16, 0.85), Vector2(0.92, 1.12))
	_spawn_steam(4, Color(1.0, 0.98, 0.94, 0.85))
	_spawn_sparkle_burst(5, Vector2(0.0, -76.0), 0.82)
	_mini_candies.append({
		"pos": Vector2(randf_range(-8.0, 8.0), -74.0),
		"vel": Vector2(randf_range(-18.0, 18.0), -66.0),
		"age": 0.0,
		"max_age": 0.72,
		"color": c,
		"rot": randf_range(-0.6, 0.6),
	})


func play_upgrade_celebration(tiered_up: bool = false) -> void:
	CandyDraw.play_sfx("upgrade")
	_click_flash = 1.0
	_play_squash_tween(Vector2(1.20, 0.82), Vector2(0.90, 1.16))
	_spawn_steam(8 if tiered_up else 4, CandyDraw.STAR_YELLOW)
	_spawn_sparkle_burst(14 if tiered_up else 9, Vector2(0.0, -56.0), 1.25 if tiered_up else 1.05)


func _play_squash_tween(peak_in: Vector2, peak_out: Vector2) -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", peak_in, 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_property(self, "_squash", peak_out, 0.10).set_trans(Tween.TRANS_SINE)
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_steam(count: int, col: Color) -> void:
	for _i in range(count):
		_steam_puffs.append({
			"pos": Vector2(randf_range(-18.0, 18.0), randf_range(-74.0, -56.0)),
			"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-34.0, -20.0)),
			"age": 0.0,
			"max_age": randf_range(0.65, 1.15),
			"r": randf_range(4.0, 8.0),
			"color": col,
		})


func _spawn_sparkle_burst(count: int, origin: Vector2, speed_mult: float = 1.0) -> void:
	var cols: Array = [CandyDraw.STAR_GOLD, CandyDraw.STAR_YELLOW, Color("#FFF7D4"), CandyDraw.PINK_SOFT]
	for i in range(count):
		var ang: float = (TAU * float(i) / float(maxi(count, 1))) + randf_range(-0.32, 0.32)
		var spd: float = randf_range(58.0, 128.0) * speed_mult
		_sparkle_bursts.append({
			"pos": origin + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang) - 0.25) * spd,
			"age": 0.0,
			"max_age": randf_range(0.45, 0.78),
			"size": randf_range(5.5, 9.5) * speed_mult,
			"color": cols[i % cols.size()],
			"spin": randf_range(-4.5, 4.5),
		})


func _process(delta: float) -> void:
	_time += delta
	if _click_flash > 0.0:
		_click_flash = maxf(0.0, _click_flash - delta * 2.8)

	_sync_progress_value()

	# Ambient cozy steam / aroma puffs for pot & hearth
	_steam_timer += delta
	if (station_style == "pot" or station_style == "hearth") and _steam_timer >= 0.76:
		_steam_timer = 0.0
		var puff_col: Color = Color(1.0, 0.98, 0.95, 0.60) if station_style == "pot" else Color(0.92, 0.80, 0.72, 0.52)
		_steam_puffs.append({
			"pos": Vector2(randf_range(-10.0, 10.0), -74.0 if station_style == "pot" else -90.0),
			"vel": Vector2(randf_range(-6.0, 8.0), randf_range(-24.0, -16.0)),
			"age": 0.0,
			"max_age": 1.15,
			"r": randf_range(4.2, 7.2),
			"color": puff_col,
		})

	var i: int = _steam_puffs.size() - 1
	while i >= 0:
		var p: Dictionary = _steam_puffs[i] as Dictionary
		p["age"] = float(p["age"]) + delta
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		if float(p["age"]) >= float(p["max_age"]):
			_steam_puffs.remove_at(i)
		i -= 1

	var j: int = _mini_candies.size() - 1
	while j >= 0:
		var mc: Dictionary = _mini_candies[j] as Dictionary
		mc["age"] = float(mc["age"]) + delta
		mc["pos"] = (mc["pos"] as Vector2) + (mc["vel"] as Vector2) * delta
		var v: Vector2 = mc["vel"] as Vector2
		v.y += 45.0 * delta
		mc["vel"] = v
		mc["rot"] = float(mc["rot"]) + delta * 3.0
		if float(mc["age"]) >= float(mc["max_age"]):
			_mini_candies.remove_at(j)
		j -= 1

	var k: int = _sparkle_bursts.size() - 1
	while k >= 0:
		var sp: Dictionary = _sparkle_bursts[k] as Dictionary
		sp["age"] = float(sp["age"]) + delta
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
		var sv: Vector2 = sp["vel"] as Vector2
		sv = sv * exp(-3.8 * delta)
		sv.y += 38.0 * delta
		sp["vel"] = sv
		if float(sp["age"]) >= float(sp["max_age"]):
			_sparkle_bursts.remove_at(k)
		k -= 1

	queue_redraw()


func _draw() -> void:
	# Subtle warm grounded oval contact shadow beneath station base
	CandyDraw.draw_soft_shadow(self, Vector2(0.0, 2.0), Vector2(44.0 * _squash.x, 9.0), 0.25)

	# Tier 3 soft golden aura behind station (smooth concentric rings, never harsh edge)
	if visual_tier >= 3:
		var aura_a: float = 0.16 + 0.06 * sin(_time * 3.2 + _phase_offset)
		for ring_i in range(6, 0, -1):
			var frac: float = float(ring_i) / 6.0
			var inv: float = 1.0 - frac
			var ring_col: Color = Color(1.0, 0.90, 0.56, aura_a * (inv * inv * 0.45 + 0.08))
			draw_circle(Vector2(0.0, -52.0), 62.0 * frac, ring_col)

	# Crisp hand-drawn AI PNG override (~112x112, with_sticker_halo = false to prevent double border!)
	var w: float = PNG_DRAW_SIZE.x * _squash.x
	var h: float = PNG_DRAW_SIZE.y * _squash.y
	var dest: Rect2 = Rect2(-w * 0.5, -h + 4.0, w, h)
	var used_tier_png: bool = false
	var used_png: bool = false
	if not station_id.is_empty():
		used_tier_png = CandyDraw.draw_art_override(self, "stations/%s_t%d.png" % [station_id, visual_tier], dest, Color.WHITE, false, true)
		used_png = used_tier_png
		if not used_png:
			used_png = CandyDraw.draw_art_override(self, "stations/%s.png" % station_id, dest, Color.WHITE, false, true)

	if not used_png:
		draw_set_transform(Vector2.ZERO, 0.0, _squash * 1.08)
		match station_style:
			"pot":
				_draw_sugar_pot()
			"mold":
				_draw_jelly_mold()
			"hearth":
				_draw_choco_hearth()
			_:
				_draw_prep_counter()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Tier 2 & 3 decorations (drawn unless a custom tier-specific PNG already includes them)
	if not used_tier_png:
		if visual_tier >= 2:
			_draw_tier2_decor()
		if visual_tier >= 3:
			_draw_tier3_crown_and_stars()

	# Steam & aroma puffs
	for p_v in _steam_puffs:
		var p: Dictionary = p_v as Dictionary
		var t: float = float(p["age"]) / float(p["max_age"])
		var col: Color = p["color"] as Color
		col.a *= clampf(1.0 - t, 0.0, 1.0)
		draw_circle(p["pos"] as Vector2, float(p["r"]) * (0.7 + t * 0.9), col)

	# Rising glossy mini candies on finish
	for mc_v in _mini_candies:
		var mc: Dictionary = mc_v as Dictionary
		var t: float = float(mc["age"]) / float(mc["max_age"])
		var fade: float = clampf(1.0 - maxf(0.0, (t - 0.55) / 0.45), 0.0, 1.0)
		var c: Color = mc["color"] as Color
		c.a = fade
		CandyDraw.draw_wrapped_candy(self, mc["pos"] as Vector2, 9.5 * (0.85 + t * 0.2), c, Color(1, 1, 1, fade), float(mc["rot"]), true)

	# Golden sparkle burst particles on click / upgrade / produce
	for sp_v in _sparkle_bursts:
		var sp: Dictionary = sp_v as Dictionary
		var t: float = float(sp["age"]) / float(sp["max_age"])
		var fade: float = clampf(1.0 - t, 0.0, 1.0)
		var pop: float = sin(minf(t * 3.5, 1.0) * PI * 0.5) * (1.0 - t * 0.35)
		var sc: Color = sp["color"] as Color
		sc.a = fade
		CandyDraw.draw_sparkle(self, sp["pos"] as Vector2, float(sp["size"]) * pop, sc)

	# Soft radial tap highlight flash
	if _click_flash > 0.01:
		for ring_i in range(4, 0, -1):
			var frac: float = float(ring_i) / 4.0
			draw_circle(Vector2(0.0, -52.0), 48.0 * frac, Color(1.0, 0.97, 0.80, _click_flash * 0.10 * (1.1 - frac * 0.7)))

	# Clean non-overlapping UI pills:
	# 1) Top-right Lv.X cream pill
	# 2) Slim pastel progress bar directly under base
	# 3) High-contrast cream name pill neatly tucked below progress bar
	_draw_station_hud_pills()


func _draw_station_hud_pills() -> void:
	# 1) Small cream Lv.X pill neatly tucked at top-right corner of station
	var lv_rect: Rect2 = Rect2(17.0, -106.0, 46.0, 20.0)
	CandyDraw.draw_rounded_rect(self, lv_rect, CandyDraw.CREAM, 9.0, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))

	# 2) Slim pastel progress bar cleanly under station base (center y = +16)
	var bar_rect: Rect2 = Rect2(-39.0, 11.5, 78.0, 9.0)
	CandyDraw.draw_rounded_rect(self, bar_rect, CandyDraw.CREAM, 4.5, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))
	var fill_w: float = maxf(0.0, (bar_rect.size.x - 4.0) * clampf(progress, 0.0, 1.0))
	if fill_w > 2.0:
		var fill_rect: Rect2 = Rect2(bar_rect.position.x + 2.0, bar_rect.position.y + 2.0, fill_w, bar_rect.size.y - 4.0)
		CandyDraw.draw_rounded_rect(self, fill_rect, candy_color, 2.5, Color.TRANSPARENT, 0.0)
		draw_line(
			Vector2(fill_rect.position.x + 2.5, fill_rect.position.y + 1.5),
			Vector2(fill_rect.end.x - 2.5, fill_rect.position.y + 1.5),
			Color(1.0, 1.0, 1.0, 0.65),
			1.6,
			true
		)

	# 3) High-contrast soft cream station name pill neatly tucked below progress bar (y = +23..+44)
	var name_pill: Rect2 = Rect2(-48.0, 23.0, 96.0, 21.0)
	CandyDraw.draw_rounded_rect(self, name_pill, CandyDraw.CREAM, 10.0, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))


func _draw_sugar_pot() -> void:
	# 1) Cozy brick/wood stove base with glowing embers
	var base_rect: Rect2 = Rect2(-38.0, -28.0, 76.0, 28.0)
	CandyDraw.draw_rounded_rect(self, base_rect, CandyDraw.WOOD_LIGHT, 8.0, CandyDraw.OUTLINE, 3.0)
	# Warm glowing stove firebox arch
	var ember_pulse: float = 0.85 + 0.15 * sin(_time * 8.0 + _phase_offset)
	CandyDraw.draw_arch_outlined(self, Rect2(-14.0, -20.0, 28.0, 19.0), Color("#4A2B1F"), CandyDraw.OUTLINE, 2.5)
	draw_circle(Vector2(0.0, -7.0), 8.5 * ember_pulse, Color("#FF9D4D", 0.9))
	draw_circle(Vector2(0.0, -6.0), 4.5 * ember_pulse, Color("#FFE28A", 0.95))

	# 2) Brass side handles
	draw_arc(Vector2(-34.0, -47.0), 8.5, PI * 0.4, PI * 1.6, 12, CandyDraw.OUTLINE, 6.0, true)
	draw_arc(Vector2(-34.0, -47.0), 8.5, PI * 0.4, PI * 1.6, 12, CandyDraw.STAR_GOLD, 2.8, true)
	draw_arc(Vector2(34.0, -47.0), 8.5, -PI * 0.6, PI * 0.6, 12, CandyDraw.OUTLINE, 6.0, true)
	draw_arc(Vector2(34.0, -47.0), 8.5, -PI * 0.6, PI * 0.6, 12, CandyDraw.STAR_GOLD, 2.8, true)

	# 3) Shiny round copper cauldron body
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -44.0), Vector2(34.0, 22.0), Color("#D88954"), CandyDraw.OUTLINE, 3.2)
	CandyDraw.draw_glossy_highlight(self, Vector2(-15.0, -46.0), Vector2(7.5, 4.0), -0.6, 0.55)

	# 4) Leaning stirring wooden spoon bobbing gently
	var stir_x: float = sin(_time * 4.5 + _phase_offset) * 6.0
	draw_line(Vector2(stir_x, -56.0), Vector2(18.0 + stir_x * 0.6, -86.0), CandyDraw.OUTLINE, 7.6, true)
	draw_line(Vector2(stir_x, -56.0), Vector2(18.0 + stir_x * 0.6, -86.0), CandyDraw.WOOD_LIGHT, 3.8, true)

	# 5) Pot rim & bubbling pastel syrup surface
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -58.0), Vector2(35.0, 10.0), Color("#E8A46D"), CandyDraw.OUTLINE, 3.0)
	var syrup_pts: PackedVector2Array = CandyDraw.make_ellipse_points(Vector2(0.0, -58.0), Vector2(29.0, 7.0), 18)
	draw_colored_polygon(syrup_pts, candy_color)
	for i in range(3):
		var ph: float = fmod(_time * 1.6 + float(i) * 0.34 + _phase_offset, 1.0)
		var bx: float = -14.0 + float(i) * 14.0
		var by: float = -58.0 - ph * 9.0
		var br: float = 2.6 + sin(ph * PI) * 3.8
		CandyDraw.draw_circle_outlined(self, Vector2(bx, by), br, candy_color.lightened(0.28), CandyDraw.OUTLINE, 1.8)
		draw_circle(Vector2(bx - 1.0, by - 1.0), br * 0.32, Color.WHITE)


func _draw_jelly_mold() -> void:
	CandyDraw.draw_rounded_rect(self, Rect2(-42.0, -34.0, 84.0, 34.0), CandyDraw.CREAM_ALT, 10.0, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_pastel_stripes(self, Rect2(-38.0, -29.0, 76.0, 24.0), CandyDraw.MINT_LIGHT, CandyDraw.CREAM, 14.0)
	CandyDraw.draw_rounded_rect(self, Rect2(-44.0, -39.0, 88.0, 10.0), CandyDraw.CREAM, 5.0, CandyDraw.OUTLINE, 2.8)

	CandyDraw.draw_rounded_rect(self, Rect2(-35.0, -53.0, 70.0, 16.0), Color("#DDF6FB"), 7.0, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_glossy_highlight(self, Vector2(-18.0, -47.0), Vector2(8.0, 2.5), -0.1, 0.72)

	var j_colors: Array = [candy_color, CandyDraw.PINK_SOFT, CandyDraw.STAR_YELLOW]
	for i in range(3):
		var wob: float = sin(_time * 6.0 + float(i) * 1.3 + _phase_offset) * 0.10
		var cx: float = -20.0 + float(i) * 20.0
		var cy: float = -58.0
		var rw: float = 9.2 * (1.0 + wob)
		var rh: float = 11.0 * (1.0 - wob)
		var jcol: Color = j_colors[i] as Color
		CandyDraw.draw_arch_outlined(self, Rect2(cx - rw, cy - rh, rw * 2.0, rh + 6.0), jcol, CandyDraw.OUTLINE, 2.5)
		CandyDraw.draw_glossy_highlight(self, Vector2(cx - 3.2, cy - rh * 0.55), Vector2(3.2, 1.8), -0.5, 0.82)

	CandyDraw.draw_rounded_rect(self, Rect2(26.0, -58.0, 11.0, 19.0), CandyDraw.PINK_SOFT, 4.0, CandyDraw.OUTLINE, 2.2)
	var nozzle: PackedVector2Array = PackedVector2Array([Vector2(28.0, -58.0), Vector2(35.0, -58.0), Vector2(31.5, -67.0)])
	draw_colored_polygon(nozzle, CandyDraw.CREAM)
	draw_polyline(PackedVector2Array([nozzle[0], nozzle[1], nozzle[2], nozzle[0]]), CandyDraw.OUTLINE, 2.0, true)


func _draw_choco_hearth() -> void:
	CandyDraw.draw_rounded_rect(self, Rect2(16.0, -86.0, 14.0, 26.0), Color("#C98A68"), 4.0, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_rounded_rect(self, Rect2(14.0, -88.0, 18.0, 6.0), Color("#A66D4F"), 3.0, CandyDraw.OUTLINE, 2.4)

	CandyDraw.draw_arch_outlined(self, Rect2(-40.0, -68.0, 80.0, 68.0), Color("#E9CFB4"), CandyDraw.OUTLINE, 3.2)
	CandyDraw.draw_rounded_rect(self, Rect2(-31.0, -48.0, 12.0, 6.0), Color("#D8B491"), 2.0, CandyDraw.OUTLINE, 1.6)
	CandyDraw.draw_rounded_rect(self, Rect2(19.0, -42.0, 13.0, 6.0), Color("#D8B491"), 2.0, CandyDraw.OUTLINE, 1.6)
	CandyDraw.draw_rounded_rect(self, Rect2(-33.0, -24.0, 11.0, 6.0), Color("#D8B491"), 2.0, CandyDraw.OUTLINE, 1.6)

	var glow: float = 0.85 + 0.15 * sin(_time * 6.5 + _phase_offset)
	CandyDraw.draw_arch_outlined(self, Rect2(-18.0, -34.0, 36.0, 32.0), Color("#46281C"), CandyDraw.OUTLINE, 2.8)
	draw_circle(Vector2(0.0, -14.0), 12.5 * glow, Color("#FF9E44", 0.78))
	draw_circle(Vector2(0.0, -11.0), 7.5 * glow, Color("#FFE78C", 0.92))

	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -66.0), Vector2(28.0, 9.0), Color("#6F3F2A"), CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_glossy_highlight(self, Vector2(-9.0, -67.0), Vector2(7.0, 2.2), -0.1, 0.55)
	var drip_len: float = 10.0 + sin(_time * 3.8 + _phase_offset) * 3.5
	CandyDraw.draw_rounded_rect(self, Rect2(-4.0, -61.0, 8.0, drip_len), Color("#7D4730"), 4.0, CandyDraw.OUTLINE, 2.0)
	CandyDraw.draw_rounded_rect(self, Rect2(8.0, -60.0, 6.0, drip_len * 0.65), Color("#7D4730"), 3.0, CandyDraw.OUTLINE, 1.8)


func _draw_prep_counter() -> void:
	CandyDraw.draw_rounded_rect(self, Rect2(-42.0, -38.0, 84.0, 38.0), CandyDraw.WOOD_LIGHT, 8.0, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_rounded_rect(self, Rect2(-35.0, -29.0, 70.0, 22.0), Color("#C49060"), 6.0, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_rounded_rect(self, Rect2(-45.0, -44.0, 90.0, 10.0), CandyDraw.CREAM, 5.0, CandyDraw.OUTLINE, 2.8)

	draw_line(Vector2(-38.0, -44.0), Vector2(-38.0, -76.0), CandyDraw.OUTLINE, 4.2, true)
	draw_line(Vector2(38.0, -44.0), Vector2(38.0, -76.0), CandyDraw.OUTLINE, 4.2, true)
	var awning_rect: Rect2 = Rect2(-44.0, -86.0, 88.0, 16.0)
	CandyDraw.draw_rounded_rect(self, awning_rect, CandyDraw.CREAM, 6.0, CandyDraw.OUTLINE, 2.8)
	for i in range(4):
		var sx: float = -40.0 + float(i) * 22.0
		draw_rect(Rect2(sx, -84.0, 11.0, 12.0), candy_color, true)
	CandyDraw.draw_rounded_rect(self, awning_rect, Color.TRANSPARENT, 6.0, CandyDraw.OUTLINE, 2.8)

	CandyDraw.draw_rounded_rect(self, Rect2(-34.0, -56.0, 32.0, 14.0), Color("#D8A164"), 5.0, CandyDraw.OUTLINE, 2.5)
	var bob: float = sin(_time * 3.5 + _phase_offset) * 1.2
	CandyDraw.draw_circle_outlined(self, Vector2(-24.0, -59.0 + bob), 7.0, candy_color, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_circle_outlined(self, Vector2(-12.0, -59.0 - bob), 7.0, candy_color.lightened(0.18), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_circle_outlined(self, Vector2(-18.0, -64.0), 6.5, candy_color.darkened(0.06), CandyDraw.OUTLINE, 2.2)

	var jar1: Rect2 = Rect2(5.0, -64.0, 15.0, 20.0)
	var jar2: Rect2 = Rect2(22.0, -60.0, 14.0, 16.0)
	CandyDraw.draw_rounded_rect(self, jar1, Color("#EBF9FF"), 5.0, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_rounded_rect(self, Rect2(7.0, -54.0, 11.0, 8.0), candy_color, 3.0, Color.TRANSPARENT, 0.0)
	CandyDraw.draw_rounded_rect(self, Rect2(8.0, -68.0, 9.0, 5.0), CandyDraw.WOOD_DARK, 2.0, CandyDraw.OUTLINE, 1.8)

	CandyDraw.draw_rounded_rect(self, jar2, Color("#EBF9FF"), 4.0, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_rounded_rect(self, Rect2(24.0, -53.0, 10.0, 7.0), CandyDraw.PINK_SOFT, 3.0, Color.TRANSPARENT, 0.0)
	CandyDraw.draw_rounded_rect(self, Rect2(25.0, -64.0, 8.0, 5.0), CandyDraw.WOOD_DARK, 2.0, CandyDraw.OUTLINE, 1.8)


func _draw_tier2_decor() -> void:
	CandyDraw.draw_ribbon_bow(self, Vector2(0.0, -16.0), 0.92, CandyDraw.STAR_GOLD, 2.2)
	var wire_pts: PackedVector2Array = PackedVector2Array([
		Vector2(-42.0, -34.0), Vector2(-21.0, -25.0), Vector2(0.0, -22.0),
		Vector2(21.0, -25.0), Vector2(42.0, -34.0)
	])
	draw_polyline(wire_pts, CandyDraw.OUTLINE, 2.0, true)
	var bulb_cols: Array = [CandyDraw.STAR_YELLOW, CandyDraw.PINK_SOFT, CandyDraw.MINT_LIGHT, CandyDraw.STAR_YELLOW]
	for i in range(4):
		var bp: Vector2 = wire_pts[i].lerp(wire_pts[i + 1], 0.5) + Vector2(0.0, 3.0)
		var tw: float = 0.65 + 0.35 * sin(_time * 4.5 + float(i) * 1.4)
		var glow_col: Color = bulb_cols[i] as Color
		draw_circle(bp, 7.5, Color(glow_col.r, glow_col.g, glow_col.b, 0.24 * tw))
		CandyDraw.draw_circle_outlined(self, bp, 3.4, glow_col, CandyDraw.OUTLINE, 1.5)


func _draw_tier3_crown_and_stars() -> void:
	var cy: float = -108.0 + sin(_time * 3.4 + _phase_offset) * 3.5
	var crown: PackedVector2Array = PackedVector2Array([
		Vector2(-15.0, cy + 7.0),
		Vector2(-18.0, cy - 6.0),
		Vector2(-7.0, cy + 1.0),
		Vector2(0.0, cy - 11.0),
		Vector2(7.0, cy + 1.0),
		Vector2(18.0, cy - 6.0),
		Vector2(15.0, cy + 7.0),
	])
	CandyDraw.draw_rounded_rect(self, Rect2(-15.0, cy + 1.0, 30.0, 7.5), CandyDraw.STAR_GOLD, 3.0, CandyDraw.OUTLINE, 2.2)
	var p_left: PackedVector2Array = PackedVector2Array([Vector2(-15.0, cy + 3.0), Vector2(-18.0, cy - 6.0), Vector2(-6.0, cy + 3.0)])
	var p_mid: PackedVector2Array = PackedVector2Array([Vector2(-8.0, cy + 3.0), Vector2(0.0, cy - 11.0), Vector2(8.0, cy + 3.0)])
	var p_right: PackedVector2Array = PackedVector2Array([Vector2(6.0, cy + 3.0), Vector2(18.0, cy - 6.0), Vector2(15.0, cy + 3.0)])
	draw_colored_polygon(p_left, CandyDraw.STAR_YELLOW)
	draw_colored_polygon(p_mid, CandyDraw.STAR_YELLOW)
	draw_colored_polygon(p_right, CandyDraw.STAR_YELLOW)
	draw_polyline(PackedVector2Array([crown[0], crown[1], crown[2], crown[3], crown[4], crown[5], crown[6], crown[0]]), CandyDraw.OUTLINE, 2.4, true)
	draw_circle(Vector2(0.0, cy + 3.5), 2.5, CandyDraw.PINK_DEEP)

	for k in range(3):
		var a: float = _time * 1.8 + float(k) * (TAU / 3.0)
		var sp: Vector2 = Vector2(cos(a) * 46.0, -56.0 + sin(a) * 18.0)
		CandyDraw.draw_sparkle(self, sp, 6.2, Color(1.0, 0.94, 0.62, 0.9))
