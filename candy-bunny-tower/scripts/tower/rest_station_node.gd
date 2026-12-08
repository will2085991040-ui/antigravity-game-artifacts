extends Node2D
class_name RestStationNode
## Hand-drawn Storybook Rest Facility Node (12 Candy-Bunny Rest Facilities):
## - Crisp AI PNG rendering with silky mipmaps for the 4 hero rest PNGs
##   (rest_cotton_tree, rest_trampoline, rest_hot_spring, rest_piano)
## - Thick-cocoa-outlined procedural storybook art fallbacks for all 12 facilities
## - Tidy top-right Lv.X badge pill, warm cream name pill below, slim pink progress bar
## - Subtle golden "夜1.5×" crescent badge when nighttime Sweetness bonus is active
## - Animated floating Pink Sweetness (♡) Orbs rising on play_sweetness_pop()
## - Elastic squash-stretch tap bounce & upgrade sparkle celebration

signal rest_clicked(rest_uid: String)
signal upgrade_requested(rest_uid: String)

const PNG_DRAW_SIZE := Vector2(106.0, 106.0)

var rest_uid: String = ""
var rest_id: String = "rest_cotton_tree"
var rest_data: Dictionary = {}
var rest_def: Dictionary = {}

var level: int = 1
var rest_name: String = "棉花糖树荫"
var anim_style: String = "nap"
var accent_color: Color = CandyDraw.PINK_SOFT
var art_path: String = ""
var progress: float = 0.0
var is_night: bool = false

var _time: float = 0.0
var _phase_offset: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _squash_tween: Tween = null
var _click_flash: float = 0.0
var _ambient_timer: float = 0.0

var _sweetness_orbs: Array = [] # [{pos, vel, age, max_age, size, phase, tint}]
var _sparkle_bursts: Array = [] # [{pos, vel, age, max_age, size, color}]
var _ambient_puffs: Array = [] # [{pos, vel, age, max_age, r, color, kind}]
var _amount_popups: Array = [] # [{label, pos, vel, age, max_age}]

var _level_label: Label = null
var _name_label: Label = null
var _night_label: Label = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_phase_offset = randf() * TAU
	_ensure_labels()
	_sync_night_state()

	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null:
		if sb.has_signal("rest_station_upgraded") and not sb.is_connected("rest_station_upgraded", _on_rest_station_upgraded):
			sb.connect("rest_station_upgraded", _on_rest_station_upgraded)
		if sb.has_signal("sweetness_produced") and not sb.is_connected("sweetness_produced", _on_sweetness_produced):
			sb.connect("sweetness_produced", _on_sweetness_produced)
		if sb.has_signal("time_weather_changed") and not sb.is_connected("time_weather_changed", _on_time_weather_changed):
			sb.connect("time_weather_changed", _on_time_weather_changed)
	queue_redraw()


func _ensure_labels() -> void:
	# Tidy top-right Lv.X badge pill
	_level_label = get_node_or_null("LevelBadge") as Label
	if _level_label == null:
		_level_label = Label.new()
		_level_label.name = "LevelBadge"
		add_child(_level_label)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.position = Vector2(14.0, -100.0)
	_level_label.size = Vector2(46.0, 20.0)
	_level_label.z_index = 4
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.label_settings = _make_pill_label_settings(11, CandyDraw.OUTLINE_DARK)
	_level_label.text = "Lv.%d" % level

	# Warm cream name pill cleanly below progress bar
	_name_label = get_node_or_null("NameLabel") as Label
	if _name_label == null:
		_name_label = Label.new()
		_name_label.name = "NameLabel"
		add_child(_name_label)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-50.0, 20.0)
	_name_label.size = Vector2(100.0, 21.0)
	_name_label.z_index = 4
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.label_settings = _make_pill_label_settings(12, CandyDraw.OUTLINE_DARK)
	_name_label.text = rest_name

	# Subtle golden night bonus pill ("夜1.5×") at top-left
	_night_label = get_node_or_null("NightBonusBadge") as Label
	if _night_label == null:
		_night_label = Label.new()
		_night_label.name = "NightBonusBadge"
		add_child(_night_label)
	_night_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_night_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_night_label.position = Vector2(-46.0, -100.0)
	_night_label.size = Vector2(42.0, 20.0)
	_night_label.z_index = 4
	_night_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_night_label.label_settings = _make_pill_label_settings(10, Color("#7A4E16"))
	_night_label.text = "夜1.5×"
	_night_label.visible = is_night


func _make_pill_label_settings(font_size: int, font_color: Color) -> LabelSettings:
	var ls: LabelSettings = LabelSettings.new()
	ls.font_size = font_size
	ls.font_color = font_color
	ls.outline_color = Color(1.0, 0.99, 0.95, 0.88)
	ls.outline_size = 1
	return ls


func setup(p_rest_uid: String, p_rest_data: Dictionary = {}) -> void:
	rest_uid = p_rest_uid
	if not p_rest_data.is_empty():
		rest_data = p_rest_data.duplicate(true)
	refresh_from_state()


func refresh_from_state() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not rest_uid.is_empty():
		var all_rest: Variant = gm.get("rest_stations")
		if all_rest is Dictionary and (all_rest as Dictionary).has(rest_uid):
			rest_data = (all_rest as Dictionary)[rest_uid] as Dictionary

	rest_id = str(rest_data.get("rest_id", rest_id))
	level = maxi(1, int(rest_data.get("level", 1)))

	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if dr != null and dr.has_method("get_rest_station_def") and not rest_id.is_empty():
		var fetched: Variant = dr.call("get_rest_station_def", rest_id)
		if fetched is Dictionary:
			rest_def = fetched as Dictionary

	rest_name = str(rest_def.get("name", rest_id if not rest_id.is_empty() else "甜蜜休息区"))
	anim_style = str(rest_def.get("anim_style", "nap"))
	accent_color = CandyDraw.parse_hex(rest_def.get("accent_hex", ""), CandyDraw.PINK_SOFT)
	art_path = str(rest_def.get("art_path", ""))
	if art_path.is_empty() and not rest_id.is_empty():
		art_path = "rest/%s.png" % rest_id

	_sync_progress_value()
	_sync_night_state()

	if _level_label != null:
		_level_label.text = "Lv.%d" % level
	if _name_label != null:
		_name_label.text = rest_name
	if _night_label != null:
		_night_label.visible = is_night
	queue_redraw()


func _sync_night_state() -> void:
	var twm: Node = CandyDraw.get_singleton("TimeWeatherManager")
	if twm != null and twm.has_method("is_night"):
		is_night = bool(twm.call("is_night"))
	if _night_label != null:
		_night_label.visible = is_night


func set_night_state(p_is_night: bool) -> void:
	if is_night == p_is_night:
		return
	is_night = p_is_night
	if _night_label != null:
		_night_label.visible = is_night
	queue_redraw()


func _sync_progress_value() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not rest_uid.is_empty():
		var all_rest: Variant = gm.get("rest_stations")
		if all_rest is Dictionary and (all_rest as Dictionary).has(rest_uid):
			var r: Dictionary = (all_rest as Dictionary)[rest_uid] as Dictionary
			var raw_p: float = float(r.get("progress", 0.0))
			var cycle: float = maxf(float(rest_def.get("cycle_seconds", 8.0)), 0.5)
			if raw_p > 1.001:
				progress = clampf(raw_p / cycle, 0.0, 1.0)
			else:
				progress = clampf(raw_p, 0.0, 1.0)


func get_sweetness_spawn_global_pos() -> Vector2:
	return to_global(Vector2(0.0, -72.0))


func get_rest_visit_global_pos() -> Vector2:
	return to_global(Vector2(24.0, 4.0))


func is_hit(global_pos: Vector2) -> bool:
	var lp: Vector2 = to_local(global_pos)
	return Rect2(-56.0, -104.0, 112.0, 146.0).has_point(lp)


func on_tapped() -> void:
	_click_flash = 1.0
	CandyDraw.play_sfx("click")
	# Gently boost rest sweetness cycle on tap for crisp tactile delight
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not rest_uid.is_empty():
		var all_rest: Variant = gm.get("rest_stations")
		if all_rest is Dictionary and (all_rest as Dictionary).has(rest_uid):
			var r: Dictionary = (all_rest as Dictionary)[rest_uid] as Dictionary
			r["progress"] = float(r.get("progress", 0.0)) + 0.10
	_play_squash_tween(Vector2(1.16, 0.85), Vector2(0.92, 1.10))
	_spawn_sweetness_orbs(3)
	_spawn_sparkle_burst(6, Vector2(0.0, -48.0), 0.92)
	rest_clicked.emit(rest_uid)
	upgrade_requested.emit(rest_uid)


func play_sweetness_pop(amount: Variant = null, show_popup_text: bool = false) -> void:
	_play_squash_tween(Vector2(1.14, 0.87), Vector2(0.94, 1.09))
	_spawn_sweetness_orbs(5 if is_night else 4)
	_spawn_sparkle_burst(6, Vector2(0.0, -68.0), 0.88)
	if show_popup_text and amount != null:
		var txt: String = "+%s ♡" % CandyDraw.format_amount(amount)
		_spawn_amount_popup(txt)


func play_upgrade_celebration(play_sound: bool = true) -> void:
	if play_sound:
		CandyDraw.play_sfx("upgrade")
	_click_flash = 1.0
	_play_squash_tween(Vector2(1.22, 0.80), Vector2(0.90, 1.15))
	_spawn_sweetness_orbs(6)
	_spawn_sparkle_burst(14, Vector2(0.0, -54.0), 1.2)


func _on_rest_station_upgraded(upgraded_uid: String, _new_level: int) -> void:
	if upgraded_uid == rest_uid:
		refresh_from_state()
		play_upgrade_celebration()


func _on_sweetness_produced(prod_rest_uid: String, amount: Variant, _world_pos: Vector2) -> void:
	if prod_rest_uid == rest_uid:
		play_sweetness_pop(amount, false)


func _on_time_weather_changed(_hour: float, night: bool, _season: String, _weather: String) -> void:
	set_night_state(night)


func _play_squash_tween(peak_in: Vector2, peak_out: Vector2) -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", peak_in, 0.075).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_property(self, "_squash", peak_out, 0.10).set_trans(Tween.TRANS_SINE)
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_sweetness_orbs(count: int) -> void:
	var tints: Array = [Color("#FF8EB5"), CandyDraw.PINK_DEEP, Color("#FFB3CE"), CandyDraw.STAR_YELLOW]
	for i in range(count):
		_sweetness_orbs.append({
			"pos": Vector2(randf_range(-24.0, 24.0), randf_range(-74.0, -44.0)),
			"vel": Vector2(randf_range(-16.0, 16.0), randf_range(-62.0, -38.0)),
			"age": 0.0,
			"max_age": randf_range(0.95, 1.45),
			"size": randf_range(10.5, 14.5),
			"phase": randf() * TAU,
			"tint": tints[i % tints.size()],
		})


func _spawn_sparkle_burst(count: int, origin: Vector2, speed_mult: float = 1.0) -> void:
	var cols: Array = [CandyDraw.STAR_GOLD, CandyDraw.PINK_SOFT, Color("#FFF7D8"), CandyDraw.LAVENDER]
	for i in range(count):
		var ang: float = (TAU * float(i) / float(maxi(count, 1))) + randf_range(-0.3, 0.3)
		var spd: float = randf_range(52.0, 118.0) * speed_mult
		_sparkle_bursts.append({
			"pos": origin + Vector2(randf_range(-10.0, 10.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang) - 0.25) * spd,
			"age": 0.0,
			"max_age": randf_range(0.45, 0.80),
			"size": randf_range(5.0, 8.8) * speed_mult,
			"color": cols[i % cols.size()],
		})


func _spawn_amount_popup(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(116.0, 24.0)
	lbl.position = Vector2(-58.0, -96.0)
	lbl.z_index = 8
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.label_settings = CandyDraw.make_label_settings(14, Color("#FFD6E6"), CandyDraw.OUTLINE, 4)
	add_child(lbl)
	_amount_popups.append({
		"label": lbl,
		"pos": lbl.position,
		"vel": Vector2(randf_range(-8.0, 8.0), -42.0),
		"age": 0.0,
		"max_age": 1.05,
	})


func _process(delta: float) -> void:
	_time += delta
	if _click_flash > 0.0:
		_click_flash = maxf(0.0, _click_flash - delta * 2.8)

	_sync_progress_value()

	# Ambient storybook particles tailored to rest anim_style
	_ambient_timer += delta
	if _ambient_timer >= 0.92:
		_ambient_timer = 0.0
		if anim_style == "soak":
			_ambient_puffs.append({
				"pos": Vector2(randf_range(-20.0, 20.0), -46.0),
				"vel": Vector2(randf_range(-6.0, 6.0), randf_range(-24.0, -15.0)),
				"age": 0.0,
				"max_age": 1.35,
				"r": randf_range(5.0, 8.5),
				"color": Color(1.0, 0.98, 0.95, 0.56),
				"kind": "steam",
			})
		elif anim_style == "play":
			_ambient_puffs.append({
				"pos": Vector2(randf_range(-16.0, 16.0), -64.0),
				"vel": Vector2(randf_range(-10.0, 10.0), randf_range(-30.0, -18.0)),
				"age": 0.0,
				"max_age": 1.5,
				"r": randf_range(4.0, 7.0),
				"color": Color(0.84, 0.96, 1.0, 0.72),
				"kind": "bubble",
			})
		elif anim_style == "warm":
			_ambient_puffs.append({
				"pos": Vector2(randf_range(-10.0, 10.0), -44.0),
				"vel": Vector2(randf_range(-12.0, 12.0), randf_range(-36.0, -22.0)),
				"age": 0.0,
				"max_age": 1.1,
				"r": randf_range(3.5, 5.5),
				"color": CandyDraw.STAR_GOLD,
				"kind": "ember",
			})

	# Update floating pink Sweetness Orbs
	var i: int = _sweetness_orbs.size() - 1
	while i >= 0:
		var o: Dictionary = _sweetness_orbs[i] as Dictionary
		o["age"] = float(o["age"]) + delta
		var sway: float = sin(_time * 5.2 + float(o["phase"])) * 16.0
		var pos: Vector2 = o["pos"] as Vector2
		var vel: Vector2 = o["vel"] as Vector2
		pos += (vel + Vector2(sway, 0.0)) * delta
		vel *= exp(-0.9 * delta)
		o["pos"] = pos
		o["vel"] = vel
		if float(o["age"]) >= float(o["max_age"]):
			_sweetness_orbs.remove_at(i)
		i -= 1

	# Update sparkle bursts
	var j: int = _sparkle_bursts.size() - 1
	while j >= 0:
		var sp: Dictionary = _sparkle_bursts[j] as Dictionary
		sp["age"] = float(sp["age"]) + delta
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
		var sv: Vector2 = sp["vel"] as Vector2
		sv = sv * exp(-3.6 * delta)
		sv.y += 34.0 * delta
		sp["vel"] = sv
		if float(sp["age"]) >= float(sp["max_age"]):
			_sparkle_bursts.remove_at(j)
		j -= 1

	# Update ambient puffs
	var k: int = _ambient_puffs.size() - 1
	while k >= 0:
		var ap: Dictionary = _ambient_puffs[k] as Dictionary
		ap["age"] = float(ap["age"]) + delta
		ap["pos"] = (ap["pos"] as Vector2) + (ap["vel"] as Vector2) * delta
		if float(ap["age"]) >= float(ap["max_age"]):
			_ambient_puffs.remove_at(k)
		k -= 1

	# Update floating amount popups
	var m: int = _amount_popups.size() - 1
	while m >= 0:
		var pop: Dictionary = _amount_popups[m] as Dictionary
		pop["age"] = float(pop["age"]) + delta
		pop["pos"] = (pop["pos"] as Vector2) + (pop["vel"] as Vector2) * delta
		var t: float = float(pop["age"]) / float(pop["max_age"])
		var lbl: Label = pop["label"] as Label
		if is_instance_valid(lbl):
			lbl.position = pop["pos"] as Vector2
			lbl.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.5) / 0.5), 0.0, 1.0)
		if t >= 1.0:
			if is_instance_valid(lbl):
				lbl.queue_free()
			_amount_popups.remove_at(m)
		m -= 1

	queue_redraw()


func _draw() -> void:
	# 1) Grounded warm oval contact shadow beneath rest facility
	CandyDraw.draw_soft_shadow(self, Vector2(0.0, 2.5), Vector2(46.0 * _squash.x, 11.0), 0.34)
	CandyDraw.draw_soft_shadow(self, Vector2(0.0, 3.5), Vector2(32.0 * _squash.x, 7.0), 0.22)

	# 2) Subtle rose-gold night halo when 1.5x nighttime Sweetness boost is active
	if is_night:
		var pulse: float = 0.84 + 0.16 * sin(_time * 2.8 + _phase_offset)
		for ring_i in range(5, 0, -1):
			var frac: float = float(ring_i) / 5.0
			var inv: float = 1.0 - frac
			var a: float = (inv * inv * 0.14 + 0.02) * pulse
			draw_circle(Vector2(0.0, -48.0), 58.0 * frac, Color(1.0, 0.84, 0.90, a))

	# 3) Gentle idle breathing sway + elastic tap squash-stretch
	var breath: float = sin(_time * 2.2 + _phase_offset) * 0.016
	var eff_sx: float = _squash.x * (1.0 + breath)
	var eff_sy: float = _squash.y * (1.0 - breath)
	var w: float = PNG_DRAW_SIZE.x * eff_sx
	var h: float = PNG_DRAW_SIZE.y * eff_sy
	var dest: Rect2 = Rect2(-w * 0.5, -h + 4.0, w, h)

	# Crisp AI PNG override with silky mipmaps (rest_cotton_tree, rest_trampoline, rest_hot_spring, rest_piano)
	var used_png: bool = false
	if not art_path.is_empty():
		used_png = CandyDraw.draw_art_override(self, art_path, dest, Color.WHITE, false, true)
	if not used_png and not rest_id.is_empty():
		used_png = CandyDraw.draw_art_override(self, "rest/%s.png" % rest_id, dest, Color.WHITE, false, true)

	if not used_png:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(eff_sx, eff_sy))
		_draw_procedural_rest_facility()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4) Ambient steam / soda bubbles / campfire embers
	for ap_v in _ambient_puffs:
		var ap: Dictionary = ap_v as Dictionary
		var t: float = float(ap["age"]) / float(ap["max_age"])
		var col: Color = ap["color"] as Color
		col.a *= clampf(1.0 - t, 0.0, 1.0)
		var pos: Vector2 = ap["pos"] as Vector2
		var r: float = float(ap["r"])
		var kind: String = str(ap["kind"])
		if kind == "bubble":
			draw_circle(pos, r * (0.8 + t * 0.35), Color(col.r, col.g, col.b, col.a * 0.45))
			draw_arc(pos, r * (0.8 + t * 0.35), 0.0, TAU, 14, col, 1.6, true)
			draw_circle(pos + Vector2(-r * 0.28, -r * 0.28), r * 0.22, Color(1.0, 1.0, 1.0, col.a))
		elif kind == "ember":
			CandyDraw.draw_sparkle(self, pos, r * (1.0 - t * 0.3), col)
		else:
			draw_circle(pos, r * (0.75 + t * 0.8), col)

	# 5) Animated floating Pink Sweetness (♡) Orbs rising on production!
	for o_v in _sweetness_orbs:
		var o: Dictionary = o_v as Dictionary
		var t: float = float(o["age"]) / float(o["max_age"])
		var alpha: float = clampf(1.0 - maxf(0.0, (t - 0.42) / 0.58), 0.0, 1.0)
		var pos: Vector2 = o["pos"] as Vector2
		var sz: float = float(o["size"]) * (0.85 + sin(minf(t * 4.0, 1.0) * PI * 0.5) * 0.30)
		var col: Color = o["tint"] as Color
		# Soft pink orb glow
		draw_circle(pos, sz * 0.95, Color(1.0, 0.80, 0.90, alpha * 0.34))
		draw_circle(pos, sz * 0.65, Color(1.0, 0.95, 0.98, alpha * 0.55))
		col.a = alpha
		var oc: Color = CandyDraw.OUTLINE
		oc.a = alpha * 0.9
		CandyDraw.draw_heart(self, pos, sz, col, oc, 1.6)

	# 6) Golden sparkle burst particles
	for sp_v in _sparkle_bursts:
		var sp: Dictionary = sp_v as Dictionary
		var t: float = float(sp["age"]) / float(sp["max_age"])
		var fade: float = clampf(1.0 - t, 0.0, 1.0)
		var pop: float = sin(minf(t * 3.5, 1.0) * PI * 0.5) * (1.0 - t * 0.3)
		var sc: Color = sp["color"] as Color
		sc.a = fade
		CandyDraw.draw_sparkle(self, sp["pos"] as Vector2, float(sp["size"]) * pop, sc)

	# 7) Tap flash radial highlight
	if _click_flash > 0.01:
		for ring_i in range(4, 0, -1):
			var frac: float = float(ring_i) / 4.0
			draw_circle(Vector2(0.0, -48.0), 44.0 * frac, Color(1.0, 0.92, 0.96, _click_flash * 0.12 * (1.1 - frac * 0.65)))

	# 8) Clean storybook HUD pills (Lv.X, optional Night 1.5x crescent badge, slim bar, Name pill)
	_draw_rest_hud_pills()


func _draw_rest_hud_pills() -> void:
	# Top-right tidy Lv.X badge pill
	var lv_rect: Rect2 = Rect2(15.0, -100.0, 44.0, 20.0)
	CandyDraw.draw_rounded_rect(self, lv_rect, CandyDraw.CREAM, 9.0, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))

	# Top-left golden "夜1.5×" crescent badge at night!
	if is_night:
		var night_rect: Rect2 = Rect2(-60.0, -100.0, 56.0, 20.0)
		CandyDraw.draw_rounded_rect(self, night_rect, Color("#FFF1BA"), 9.5, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))
		var mc: Vector2 = Vector2(night_rect.position.x + 10.5, night_rect.get_center().y)
		draw_circle(mc, 5.2, Color("#E5A230"))
		draw_circle(mc + Vector2(2.4, -1.6), 4.2, Color("#FFF1BA"))

	# Slim pastel pink Sweetness progress bar neatly beneath base
	var bar_rect: Rect2 = Rect2(-35.0, 9.0, 70.0, 8.0)
	CandyDraw.draw_rounded_rect(self, bar_rect, CandyDraw.CREAM, 4.0, CandyDraw.OUTLINE, 1.8, Vector2(0.0, 1.5))
	var fill_w: float = maxf(0.0, (bar_rect.size.x - 4.0) * clampf(progress, 0.0, 1.0))
	if fill_w > 2.0:
		var fill_rect: Rect2 = Rect2(bar_rect.position.x + 2.0, bar_rect.position.y + 2.0, fill_w, bar_rect.size.y - 4.0)
		CandyDraw.draw_rounded_rect(self, fill_rect, CandyDraw.PINK_DEEP, 2.0, Color.TRANSPARENT, 0.0)
		draw_line(
			Vector2(fill_rect.position.x + 2.0, fill_rect.position.y + 1.2),
			Vector2(fill_rect.end.x - 2.0, fill_rect.position.y + 1.2),
			Color(1.0, 1.0, 1.0, 0.65),
			1.4,
			true
		)

	# Warm cream name pill below progress bar
	var name_pill: Rect2 = Rect2(-48.0, 20.0, 96.0, 21.0)
	CandyDraw.draw_rounded_rect(self, name_pill, CandyDraw.CREAM, 10.0, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))


# ==============================================================================
# Adorable Thick-Cocoa-Outlined Storybook Procedural Art for All 12 Facilities
# ==============================================================================
func _draw_procedural_rest_facility() -> void:
	match rest_id:
		"rest_sugar_garden":
			_draw_sugar_garden()
		"rest_waffle_hammock":
			_draw_waffle_hammock()
		"rest_macaron_swing":
			_draw_macaron_swing()
		"rest_pudding_picnic":
			_draw_pudding_picnic()
		"rest_lollipop_carousel":
			_draw_lollipop_carousel()
		"rest_star_campfire":
			_draw_star_campfire()
		"rest_bubble_fountain":
			_draw_bubble_fountain()
		"rest_cloud_observatory":
			_draw_cloud_observatory()
		"rest_trampoline":
			_draw_trampoline_fallback()
		"rest_hot_spring":
			_draw_hot_spring_fallback()
		"rest_cinnamon_piano":
			_draw_piano_fallback()
		_:
			_draw_cotton_tree_fallback()


func _draw_sugar_garden() -> void:
	# Wooden raised pastel flower bed with mint leaves, swaying strawberry daisies & mini watering can
	CandyDraw.draw_rounded_rect(self, Rect2(-40.0, -26.0, 80.0, 26.0), CandyDraw.WOOD_LIGHT, 7.0, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_rounded_rect(self, Rect2(-44.0, -32.0, 88.0, 9.0), CandyDraw.CREAM, 4.5, CandyDraw.OUTLINE, 2.6)
	draw_line(Vector2(-14.0, -23.0), Vector2(-14.0, -2.0), Color(0.43, 0.30, 0.24, 0.45), 2.0)
	draw_line(Vector2(14.0, -23.0), Vector2(14.0, -2.0), Color(0.43, 0.30, 0.24, 0.45), 2.0)
	# Lush soil mound + pastel foliage
	CandyDraw.draw_cloud_puff(self, Vector2(0.0, -36.0), 74.0, 26.0, Color("#8CC892"), CandyDraw.OUTLINE, 2.8)
	# 3 gently swaying sugar daisies
	var flowers: Array = [
		[Vector2(-24.0, -64.0), CandyDraw.PINK_SOFT, 0.0],
		[Vector2(0.0, -72.0), CandyDraw.STAR_YELLOW, 1.4],
		[Vector2(24.0, -62.0), CandyDraw.LAVENDER, 2.6],
	]
	for fl_v in flowers:
		var fl: Array = fl_v as Array
		var top_p: Vector2 = (fl[0] as Vector2) + Vector2(sin(_time * 2.2 + float(fl[2])) * 3.0, 0.0)
		var base_p: Vector2 = Vector2((fl[0] as Vector2).x, -36.0)
		draw_line(base_p, top_p, CandyDraw.OUTLINE, 4.4, true)
		draw_line(base_p, top_p, Color("#6BB274"), 2.2, true)
		for p_i in range(5):
			var a: float = TAU * float(p_i) / 5.0 + _time * 0.2
			CandyDraw.draw_circle_outlined(self, top_p + Vector2(cos(a), sin(a)) * 6.0, 4.8, fl[1] as Color, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_circle_outlined(self, top_p, 4.2, CandyDraw.CREAM, CandyDraw.OUTLINE, 1.8)
	# Cute tiny mint watering can on right corner
	CandyDraw.draw_rounded_rect(self, Rect2(20.0, -45.0, 16.0, 13.0), Color("#A6DFD1"), 4.0, CandyDraw.OUTLINE, 2.2)
	draw_line(Vector2(20.0, -40.0), Vector2(12.0, -46.0), CandyDraw.OUTLINE, 3.0, true)


func _draw_waffle_hammock() -> void:
	# Twin carved caramel wooden posts + gently swaying golden waffle hammock + cream pillow
	var sway: float = sin(_time * 1.9 + _phase_offset) * 3.5
	CandyDraw.draw_rounded_rect(self, Rect2(-42.0, -70.0, 11.0, 70.0), CandyDraw.WOOD_DARK, 4.5, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_rounded_rect(self, Rect2(31.0, -70.0, 11.0, 70.0), CandyDraw.WOOD_DARK, 4.5, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_circle_outlined(self, Vector2(-36.5, -72.0), 7.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_circle_outlined(self, Vector2(36.5, -72.0), 7.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.4)
	# Hammock sling polygon
	var top_arc: PackedVector2Array = PackedVector2Array()
	var bot_arc: PackedVector2Array = PackedVector2Array()
	for i in range(9):
		var t: float = float(i) / 8.0
		var x: float = lerpf(-34.0, 34.0, t)
		var sag: float = sin(t * PI)
		top_arc.append(Vector2(x, -56.0 + sag * (18.0 + sway * 0.4)))
		bot_arc.append(Vector2(x, -50.0 + sag * (34.0 + sway)))
	var poly: PackedVector2Array = PackedVector2Array()
	for p in top_arc:
		poly.append(p)
	for i in range(bot_arc.size() - 1, -1, -1):
		poly.append(bot_arc[i])
	draw_colored_polygon(poly, Color("#F4CF92"))
	# Waffle cross-grid lines
	for g_i in [2, 4, 6]:
		draw_line(top_arc[g_i], bot_arc[g_i], Color("#C69354"), 1.8, true)
	var mid_line: PackedVector2Array = PackedVector2Array()
	for i in range(9):
		mid_line.append(top_arc[i].lerp(bot_arc[i], 0.52))
	draw_polyline(mid_line, Color("#C69354"), 1.8, true)
	poly.append(poly[0])
	draw_polyline(poly, CandyDraw.OUTLINE, 2.8, true)
	# Fluffy pink-cream bolster pillow
	CandyDraw.draw_ellipse_outlined(self, Vector2(-15.0, -34.0 + sway * 0.6), Vector2(11.0, 6.5), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.2, 0.25, 14)


func _draw_macaron_swing() -> void:
	# Pastel candy arch swing frame + gently swinging double-layer raspberry macaron seat
	var swing_ang: float = sin(_time * 2.1 + _phase_offset) * 0.16
	var pivot_l: Vector2 = Vector2(-14.0, -78.0)
	var pivot_r: Vector2 = Vector2(14.0, -78.0)
	# Arch frame poles
	draw_line(Vector2(-38.0, 0.0), Vector2(-34.0, -74.0), CandyDraw.OUTLINE, 7.6, true)
	draw_line(Vector2(-38.0, 0.0), Vector2(-34.0, -74.0), CandyDraw.CREAM, 3.6, true)
	draw_line(Vector2(38.0, 0.0), Vector2(34.0, -74.0), CandyDraw.OUTLINE, 7.6, true)
	draw_line(Vector2(38.0, 0.0), Vector2(34.0, -74.0), CandyDraw.CREAM, 3.6, true)
	CandyDraw.draw_rounded_rect(self, Rect2(-40.0, -84.0, 80.0, 11.0), CandyDraw.PINK_SOFT, 5.5, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_ribbon_bow(self, Vector2(0.0, -84.0), 0.78, CandyDraw.PINK_DEEP, 2.2)
	# Swinging ropes & double macaron cushion
	var rope_len: float = 52.0
	var seat_off: Vector2 = Vector2(sin(swing_ang) * rope_len, cos(swing_ang) * rope_len)
	var end_l: Vector2 = pivot_l + seat_off
	var end_r: Vector2 = pivot_r + seat_off
	var seat_c: Vector2 = (end_l + end_r) * 0.5
	draw_line(pivot_l, end_l, CandyDraw.OUTLINE, 2.4, true)
	draw_line(pivot_r, end_r, CandyDraw.OUTLINE, 2.4, true)
	# Macaron bottom shell, cream filling, top shell
	CandyDraw.draw_ellipse_outlined(self, seat_c + Vector2(0.0, 5.0), Vector2(22.0, 7.5), Color("#F6A4C0"), CandyDraw.OUTLINE, 2.6, swing_ang * 0.5, 18)
	CandyDraw.draw_rounded_rect(self, Rect2(seat_c.x - 20.0, seat_c.y - 2.0, 40.0, 7.0), CandyDraw.CREAM, 3.5, CandyDraw.OUTLINE, 2.0)
	CandyDraw.draw_ellipse_outlined(self, seat_c + Vector2(0.0, -5.0), Vector2(22.0, 8.5), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.6, swing_ang * 0.5, 18)
	CandyDraw.draw_glossy_highlight(self, seat_c + Vector2(-7.0, -8.0), Vector2(5.5, 2.2), -0.2, 0.65)


func _draw_pudding_picnic() -> void:
	# Checkered picnic cloth on ground + wobbling caramel pudding centerpiece + tiny teacup
	var mat: PackedVector2Array = PackedVector2Array([
		Vector2(-38.0, -24.0), Vector2(38.0, -24.0), Vector2(46.0, 0.0), Vector2(-46.0, 0.0)
	])
	draw_colored_polygon(mat, CandyDraw.CREAM)
	for i in range(4):
		var sx: float = -34.0 + float(i) * 19.0
		var st: PackedVector2Array = PackedVector2Array([
			Vector2(sx, -24.0), Vector2(sx + 9.0, -24.0), Vector2(sx + 11.0, 0.0), Vector2(sx - 2.0, 0.0)
		])
		draw_colored_polygon(st, Color("#FAD9A8"))
	mat.append(mat[0])
	draw_polyline(mat, CandyDraw.OUTLINE, 2.8, true)
	# Wobbling caramel pudding on cream plate
	var wob: float = sin(_time * 5.0 + _phase_offset) * 0.08
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -14.0), Vector2(24.0, 8.0), Color.WHITE, CandyDraw.OUTLINE, 2.4)
	var pud_rect: Rect2 = Rect2(-18.0 * (1.0 + wob), -48.0 * (1.0 - wob * 0.5), 36.0 * (1.0 + wob), 34.0)
	CandyDraw.draw_arch_outlined(self, pud_rect, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.8)
	# Caramel glaze cap
	var glaze_rect: Rect2 = Rect2(-16.0 * (1.0 + wob), -48.0 * (1.0 - wob * 0.5), 32.0 * (1.0 + wob), 15.0)
	CandyDraw.draw_arch_outlined(self, glaze_rect, Color("#B97442"), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_circle_outlined(self, Vector2(0.0, -52.0), 5.5, CandyDraw.CREAM, CandyDraw.OUTLINE, 2.0)
	CandyDraw.draw_circle_outlined(self, Vector2(0.0, -56.0), 3.6, Color("#E96D88"), CandyDraw.OUTLINE, 1.8)
	# Little pastel teacup beside plate
	CandyDraw.draw_rounded_rect(self, Rect2(22.0, -26.0, 14.0, 12.0), CandyDraw.PINK_SOFT, 4.0, CandyDraw.OUTLINE, 2.2)


func _draw_lollipop_carousel() -> void:
	# Striped pastel carousel platform, central swirl-lollipop pole, bobbing candy ponies & scalloped tent
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -6.0), Vector2(40.0, 11.0), CandyDraw.CREAM_ALT, CandyDraw.OUTLINE, 2.8)
	# Central pole
	CandyDraw.draw_rounded_rect(self, Rect2(-5.0, -76.0, 10.0, 70.0), CandyDraw.STAR_YELLOW, 3.0, CandyDraw.OUTLINE, 2.4)
	# Two bobbing mini pastel candy horses
	var bob_l: float = sin(_time * 3.4 + _phase_offset) * 5.0
	var bob_r: float = -bob_l
	draw_line(Vector2(-24.0, -64.0), Vector2(-24.0, -10.0), CandyDraw.OUTLINE, 2.4, true)
	draw_line(Vector2(24.0, -64.0), Vector2(24.0, -10.0), CandyDraw.OUTLINE, 2.4, true)
	CandyDraw.draw_ellipse_outlined(self, Vector2(-24.0, -30.0 + bob_l), Vector2(11.0, 7.5), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_circle_outlined(self, Vector2(-31.0, -37.0 + bob_l), 5.0, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.0)
	CandyDraw.draw_ellipse_outlined(self, Vector2(24.0, -30.0 + bob_r), Vector2(11.0, 7.5), CandyDraw.MINT_LIGHT, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_circle_outlined(self, Vector2(31.0, -37.0 + bob_r), 5.0, CandyDraw.MINT_LIGHT, CandyDraw.OUTLINE, 2.0)
	# Circus striped canopy roof
	var tent: PackedVector2Array = PackedVector2Array([Vector2(0.0, -90.0), Vector2(42.0, -62.0), Vector2(-42.0, -62.0)])
	draw_colored_polygon(tent, CandyDraw.PINK_SOFT)
	var stripe: PackedVector2Array = PackedVector2Array([Vector2(0.0, -90.0), Vector2(15.0, -62.0), Vector2(-15.0, -62.0)])
	draw_colored_polygon(stripe, CandyDraw.CREAM)
	tent.append(tent[0])
	draw_polyline(tent, CandyDraw.OUTLINE, 2.8, true)
	# Swirl lollipop finial on top
	CandyDraw.draw_circle_outlined(self, Vector2(0.0, -94.0), 8.5, CandyDraw.PINK_DEEP, CandyDraw.OUTLINE, 2.2)
	draw_arc(Vector2(0.0, -94.0), 4.6, 0.0, PI * 1.65, 12, Color.WHITE, 2.0, true)


func _draw_star_campfire() -> void:
	# Cozy circle of marshmallow stones, warm wood logs, flickering golden-coral flames & roasting stick
	for sx_v in [-26.0, -14.0, 0.0, 14.0, 26.0]:
		var sx: float = float(sx_v)
		var sy: float = -8.0 - (1.0 - absf(sx) / 30.0) * 4.0
		CandyDraw.draw_ellipse_outlined(self, Vector2(sx, sy), Vector2(8.5, 6.0), CandyDraw.CREAM_ALT, CandyDraw.OUTLINE, 2.4)
	# Crossed caramel logs
	draw_line(Vector2(-20.0, -14.0), Vector2(20.0, -24.0), CandyDraw.OUTLINE, 9.0, true)
	draw_line(Vector2(-20.0, -14.0), Vector2(20.0, -24.0), CandyDraw.WOOD_DARK, 4.8, true)
	draw_line(Vector2(20.0, -14.0), Vector2(-20.0, -24.0), CandyDraw.OUTLINE, 9.0, true)
	draw_line(Vector2(20.0, -14.0), Vector2(-20.0, -24.0), CandyDraw.WOOD_LIGHT, 4.8, true)
	# Flickering storybook flame
	var fl: float = sin(_time * 8.5 + _phase_offset) * 3.0
	var outer_f: PackedVector2Array = PackedVector2Array([
		Vector2(-16.0, -22.0), Vector2(-12.0, -44.0), Vector2(fl * 0.5, -62.0 + fl),
		Vector2(14.0, -42.0), Vector2(16.0, -22.0)
	])
	draw_colored_polygon(outer_f, Color("#FF9B5A"))
	outer_f.append(outer_f[0])
	draw_polyline(outer_f, CandyDraw.OUTLINE, 2.6, true)
	var inner_f: PackedVector2Array = PackedVector2Array([
		Vector2(-9.0, -23.0), Vector2(fl * 0.3, -48.0 - fl * 0.5), Vector2(9.0, -23.0)
	])
	draw_colored_polygon(inner_f, CandyDraw.STAR_YELLOW)
	# Cute marshmallow skewer leaning in from right
	draw_line(Vector2(38.0, -10.0), Vector2(14.0, -44.0), CandyDraw.OUTLINE, 3.0, true)
	CandyDraw.draw_rounded_rect(self, Rect2(8.0, -52.0, 12.0, 10.0), Color.WHITE, 4.0, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_star(self, Vector2(0.0, -74.0 + sin(_time * 3.0) * 3.0), 8.5, 4.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.8)


func _draw_bubble_fountain() -> void:
	# Tiered pastel pearl soda fountain basin with iridescent floating bubbles
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -14.0), Vector2(38.0, 14.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -18.0), Vector2(32.0, 9.5), Color("#AEE6F5"), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_rounded_rect(self, Rect2(-9.0, -56.0, 18.0, 38.0), CandyDraw.CREAM_ALT, 6.0, CandyDraw.OUTLINE, 2.6)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -54.0), Vector2(22.0, 8.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.6)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -56.0), Vector2(16.0, 5.0), Color("#BCECF8"), Color.TRANSPARENT, 0.0)
	# Pearl dome nozzle on top
	CandyDraw.draw_circle_outlined(self, Vector2(0.0, -66.0), 10.0, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_glossy_highlight(self, Vector2(-3.0, -69.0), Vector2(3.2, 2.0), -0.4, 0.8)
	# Cascading water streams
	var ripple: float = sin(_time * 5.0) * 2.0
	draw_arc(Vector2(-15.0, -34.0), 14.0, -PI * 0.55, PI * 0.15, 10, Color("#B9ECFA"), 3.2, true)
	draw_arc(Vector2(15.0, -34.0), 14.0, PI * 0.85, PI * 1.55, 10, Color("#B9ECFA"), 3.2, true)
	draw_circle(Vector2(-18.0, -76.0 + ripple), 5.5, Color(0.90, 0.98, 1.0, 0.78))
	draw_arc(Vector2(-18.0, -76.0 + ripple), 5.5, 0.0, TAU, 14, CandyDraw.OUTLINE, 1.6, true)
	draw_circle(Vector2(16.0, -82.0 - ripple), 6.5, Color(1.0, 0.90, 0.96, 0.78))
	draw_arc(Vector2(16.0, -82.0 - ripple), 6.5, 0.0, TAU, 14, CandyDraw.OUTLINE, 1.6, true)


func _draw_cloud_observatory() -> void:
	# Fluffy cloud-trimmed starry lavender rug, crescent moon cushion & brass mini-telescope
	CandyDraw.draw_cloud_puff(self, Vector2(0.0, -14.0), 84.0, 30.0, Color.WHITE, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -16.0), Vector2(34.0, 12.0), Color("#7D73B5"), CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_sparkle(self, Vector2(-14.0, -18.0), 4.5, CandyDraw.STAR_YELLOW)
	CandyDraw.draw_sparkle(self, Vector2(12.0, -14.0), 4.0, CandyDraw.STAR_YELLOW)
	# Crescent moon cushion on left
	CandyDraw.draw_circle_outlined(self, Vector2(-20.0, -36.0), 13.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.4)
	draw_circle(Vector2(-14.0, -40.0), 9.5, Color(0.95, 0.93, 0.99, 0.95))
	# Cute brass mini-telescope on tripod on right
	draw_line(Vector2(18.0, -14.0), Vector2(22.0, -42.0), CandyDraw.OUTLINE, 3.0, true)
	draw_line(Vector2(28.0, -14.0), Vector2(22.0, -42.0), CandyDraw.OUTLINE, 3.0, true)
	draw_line(Vector2(10.0, -38.0), Vector2(34.0, -56.0), CandyDraw.OUTLINE, 11.0, true)
	draw_line(Vector2(10.0, -38.0), Vector2(34.0, -56.0), CandyDraw.STAR_GOLD, 6.2, true)
	CandyDraw.draw_circle_outlined(self, Vector2(35.0, -57.0), 5.5, Color("#AEE6F5"), CandyDraw.OUTLINE, 2.0)
	CandyDraw.draw_star(self, Vector2(4.0, -76.0 + sin(_time * 2.5) * 3.0), 9.5, 4.5, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.0)


func _draw_cotton_tree_fallback() -> void:
	CandyDraw.draw_rounded_rect(self, Rect2(-10.0, -50.0, 20.0, 50.0), CandyDraw.WOOD_DARK, 6.0, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_cloud_puff(self, Vector2(0.0, -64.0), 82.0, 52.0, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_cloud_puff(self, Vector2(-10.0, -72.0), 46.0, 28.0, Color("#FFE7F0"), Color.TRANSPARENT, 0.0)


func _draw_trampoline_fallback() -> void:
	draw_line(Vector2(-30.0, -24.0), Vector2(-34.0, 0.0), CandyDraw.OUTLINE, 4.5, true)
	draw_line(Vector2(30.0, -24.0), Vector2(34.0, 0.0), CandyDraw.OUTLINE, 4.5, true)
	draw_line(Vector2(0.0, -18.0), Vector2(0.0, 0.0), CandyDraw.OUTLINE, 4.5, true)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -28.0), Vector2(38.0, 15.0), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -29.0), Vector2(28.0, 10.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.2)


func _draw_hot_spring_fallback() -> void:
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -22.0), Vector2(42.0, 20.0), Color("#D2B79E"), CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, -24.0), Vector2(33.0, 14.0), Color("#F6C992"), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_glossy_highlight(self, Vector2(-10.0, -26.0), Vector2(8.0, 3.0), -0.1, 0.55)


func _draw_piano_fallback() -> void:
	CandyDraw.draw_rounded_rect(self, Rect2(-34.0, -66.0, 68.0, 66.0), CandyDraw.WOOD_LIGHT, 8.0, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_rounded_rect(self, Rect2(-30.0, -34.0, 60.0, 12.0), Color.WHITE, 3.0, CandyDraw.OUTLINE, 2.2)
	for k_i in range(6):
		draw_rect(Rect2(-24.0 + float(k_i) * 9.0, -34.0, 4.5, 7.0), CandyDraw.OUTLINE_DARK, true)
