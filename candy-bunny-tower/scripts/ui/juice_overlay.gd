class_name JuiceOverlay
extends Control

## Potions & Spells inspired HUD Micro-Interactions Overlay (CanvasLayer 35):
## 1. Bezier CurrencyBurst flying hand-drawn vector particles (coins, star candies,
##    pink hearts, pastel ribbons) arching cleanly into Top HUD pills + elastic pop + ring flash.
## 2. CurrencyCounterAnimation smooth rolling interpolation for BigNumber Gold & int currencies.
## 3. GoalToastView clickable pastel slide-down banner when chapter tasks, daily goals,
##    or achievements newly become claimable.

signal goal_toast_clicked()

const MAX_ACTIVE_PARTICLES: int = 64
const PILL_POP_COOLDOWN: float = 0.065

# Registered HUD targets (Control pill container + Label)
var _targets: Dictionary = {} # key -> {"pill": Control, "label": Label}
var _origin_resolver: Callable = Callable()
var _modal_open_checker: Callable = Callable()

# Flying Bezier currency particles & arrival flash rings
var _particles: Array = []
var _rings: Array = []
var _pill_pop_cd: Dictionary = {}
var _last_pointer_pos: Vector2 = Vector2(360.0, 640.0)
var _arrival_sfx_cd: float = 0.0
var _t: float = 0.0

# Smooth CurrencyCounterAnimation state
var _counter_initialized: bool = false
var _disp_gold: BigNumber = BigNumber.zero()
var _target_gold: BigNumber = BigNumber.zero()
var _gold_pulse: float = 0.0
var _disp_ints: Dictionary = {
	"star_candy": 0.0,
	"sweetness": 0.0,
	"decor_points": 0.0,
}
var _target_ints: Dictionary = {
	"star_candy": 0,
	"sweetness": 0,
	"decor_points": 0,
}
var _int_pulses: Dictionary = {
	"star_candy": 0.0,
	"sweetness": 0.0,
	"decor_points": 0.0,
}

# GoalToastView slide-down banner
var _goal_toast_btn: Button = null
var _goal_toast_title: Label = null
var _goal_toast_sub: Label = null
var _goal_toast_tween: Tween = null
var _goal_toast_visible: bool = false
var _known_claimable: Dictionary = {}
var _goals_baseline_ready: bool = false


class _GoalBadgeIcon extends Control:
	var _t: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(36.0, 36.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var pulse: float = 1.0 + sin(_t * 5.2) * 0.07
		CandyTheme.draw_outlined_circle(self, c, 15.5 * pulse, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.2)
		CandyTheme.draw_star_shape(self, c, 10.0 * pulse, 4.8 * pulse, 5, CandyTheme.WHITE, CandyTheme.COCOA, 1.6, -PI * 0.5 + sin(_t * 2.5) * 0.14)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_goal_toast_view()
	_connect_signals()
	call_deferred("_snapshot_goal_baseline")


func setup_hud_targets(
	targets: Dictionary,
	origin_resolver: Callable = Callable(),
	modal_open_checker: Callable = Callable()
) -> void:
	_targets = targets.duplicate()
	_origin_resolver = origin_resolver
	_modal_open_checker = modal_open_checker
	sync_currency_counters(true)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			_last_pointer_pos = mb.position
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_last_pointer_pos = st.position


func _get_autoload(autoload_name: String) -> Node:
	return get_node_or_null("/root/" + autoload_name)


func _connect_signals() -> void:
	var sb: Node = _get_autoload("SignalBus")
	if sb != null:
		if sb.has_signal("candy_produced") and not sb.is_connected("candy_produced", _on_candy_produced):
			sb.connect("candy_produced", _on_candy_produced)
		if sb.has_signal("reward_granted") and not sb.is_connected("reward_granted", _on_reward_granted):
			sb.connect("reward_granted", _on_reward_granted)
		if sb.has_signal("currency_changed") and not sb.is_connected("currency_changed", _on_currency_changed):
			sb.connect("currency_changed", _on_currency_changed)
		if sb.has_signal("game_loaded") and not sb.is_connected("game_loaded", _on_game_loaded):
			sb.connect("game_loaded", _on_game_loaded)

	var meta_mgr: Node = _get_autoload("MetaSystemsManager")
	if meta_mgr != null:
		if meta_mgr.has_signal("quests_updated") and not meta_mgr.is_connected("quests_updated", _on_quests_or_orders_updated):
			meta_mgr.connect("quests_updated", _on_quests_or_orders_updated)
		if meta_mgr.has_signal("orders_updated") and not meta_mgr.is_connected("orders_updated", _on_quests_or_orders_updated):
			meta_mgr.connect("orders_updated", _on_quests_or_orders_updated)


func _on_game_loaded() -> void:
	sync_currency_counters(true)
	_snapshot_goal_baseline()


func _on_currency_changed(_currency_id: String) -> void:
	sync_currency_counters(false)


func sync_currency_counters(instant: bool = false) -> void:
	var econ: Node = _get_autoload("EconomyManager")
	if econ == null:
		return

	var gold_v: Variant = econ.get("gold")
	var cur_gold: BigNumber = (gold_v as BigNumber).clone() if (gold_v is BigNumber) else BigNumber.zero()
	var currencies_v: Variant = econ.get("currencies")
	var currencies_d: Dictionary = currencies_v as Dictionary if (currencies_v is Dictionary) else {}
	var cur_star: int = int(currencies_d.get("star_candy", 0))
	var cur_sweet: int = int(currencies_d.get("sweetness", 0))
	var cur_decor: int = int(currencies_d.get("decor_points", 0))

	if instant or not _counter_initialized:
		_counter_initialized = true
		_disp_gold = cur_gold.clone()
		_target_gold = cur_gold.clone()
		_disp_ints["star_candy"] = float(cur_star)
		_disp_ints["sweetness"] = float(cur_sweet)
		_disp_ints["decor_points"] = float(cur_decor)
		_target_ints["star_candy"] = cur_star
		_target_ints["sweetness"] = cur_sweet
		_target_ints["decor_points"] = cur_decor
		_apply_counter_labels()
		return

	if not cur_gold.eq(_target_gold):
		_target_gold = cur_gold.clone()
		_gold_pulse = 1.0

	var new_map: Dictionary = {
		"star_candy": cur_star,
		"sweetness": cur_sweet,
		"decor_points": cur_decor,
	}
	for k in new_map.keys():
		var nv: int = int(new_map[k])
		if nv != int(_target_ints.get(k, 0)):
			_target_ints[k] = nv
			_int_pulses[k] = 1.0


func _process(delta: float) -> void:
	_t += delta
	if _arrival_sfx_cd > 0.0:
		_arrival_sfx_cd = maxf(0.0, _arrival_sfx_cd - delta)

	for k in _pill_pop_cd.keys():
		var cd: float = float(_pill_pop_cd[k])
		if cd > 0.0:
			_pill_pop_cd[k] = maxf(0.0, cd - delta)

	_update_currency_counters(delta)
	_update_particles_and_rings(delta)


func _update_currency_counters(delta: float) -> void:
	if not _counter_initialized:
		return

	var changed: bool = false

	# Smooth BigNumber roll for Gold
	if not _disp_gold.eq(_target_gold):
		changed = true
		if _disp_gold.is_zero() or _target_gold.is_zero():
			_disp_gold = _target_gold.clone()
		else:
			var exp_diff: int = _target_gold.exponent - _disp_gold.exponent
			if absi(exp_diff) > 6:
				_disp_gold = _target_gold.clone()
			else:
				var cur_scaled: float = _disp_gold.mantissa * pow(10.0, float(-exp_diff))
				var next_m: float = lerpf(cur_scaled, _target_gold.mantissa, minf(1.0, delta * 11.5))
				if absf(next_m - _target_gold.mantissa) < 0.0025:
					_disp_gold = _target_gold.clone()
				else:
					_disp_gold = BigNumber.from_parts(next_m, _target_gold.exponent)

	if _gold_pulse > 0.0:
		_gold_pulse = maxf(0.0, _gold_pulse - delta * 3.2)
		changed = true

	# Smooth rolling interpolation for integer currencies
	for key_v in ["star_candy", "sweetness", "decor_points"]:
		var key: String = str(key_v)
		var cur_f: float = float(_disp_ints.get(key, 0.0))
		var tgt_f: float = float(_target_ints.get(key, 0))
		if absf(tgt_f - cur_f) > 0.01:
			changed = true
			var next_f: float = lerpf(cur_f, tgt_f, minf(1.0, delta * 12.0))
			if absf(tgt_f - next_f) < 0.45:
				next_f = tgt_f
			_disp_ints[key] = next_f
		var p_val: float = float(_int_pulses.get(key, 0.0))
		if p_val > 0.0:
			_int_pulses[key] = maxf(0.0, p_val - delta * 3.2)
			changed = true

	if changed:
		_apply_counter_labels()


func _apply_counter_labels() -> void:
	if _targets.has("gold"):
		var g_info: Dictionary = _targets["gold"] as Dictionary
		var g_lbl: Label = g_info.get("label", null) as Label
		if g_lbl != null and is_instance_valid(g_lbl):
			g_lbl.text = CandyTheme.format_big(_disp_gold)
			var gc: Color = CandyTheme.COCOA_DARK.lerp(Color("#B26812"), _gold_pulse * 0.55)
			g_lbl.add_theme_color_override("font_color", gc)

	var pulse_colors: Dictionary = {
		"star_candy": Color("#8A5BD6"),
		"sweetness": Color("#D95384"),
		"decor_points": Color("#2E8F6B"),
	}
	for key_v in ["star_candy", "sweetness", "decor_points"]:
		var key: String = str(key_v)
		if not _targets.has(key):
			continue
		var info: Dictionary = _targets[key] as Dictionary
		var lbl: Label = info.get("label", null) as Label
		if lbl != null and is_instance_valid(lbl):
			lbl.text = str(int(round(float(_disp_ints.get(key, 0.0)))))
			var p: float = float(_int_pulses.get(key, 0.0))
			var hi_col: Color = pulse_colors.get(key, CandyTheme.COCOA_DARK) as Color
			lbl.add_theme_color_override("font_color", CandyTheme.COCOA_DARK.lerp(hi_col, p * 0.55))


# ==============================================================================
# Bezier CurrencyBurst Flying Particles
# ==============================================================================
func _is_modal_open() -> bool:
	if _modal_open_checker.is_valid():
		return bool(_modal_open_checker.call())
	return false


func _on_candy_produced(station_uid: String, _candy_id: String, _amount: BigNumber, world_pos: Vector2) -> void:
	# Keep minigames/photo studio clean when a modal covers the tower
	if _is_modal_open():
		return
	var origin: Vector2 = world_pos
	if _origin_resolver.is_valid():
		var resolved: Variant = _origin_resolver.call(station_uid, world_pos)
		if resolved is Vector2:
			origin = resolved as Vector2
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(720.0, 1280.0)
	origin.x = clampf(origin.x, 48.0, vp.x - 48.0)
	origin.y = clampf(origin.y, 170.0, vp.y - 135.0)
	spawn_burst("gold", origin, randi_range(3, 5))


func _on_reward_granted(rewards: Array, source: String) -> void:
	if rewards.is_empty() or source == "silent":
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(720.0, 1280.0)
	var origin: Vector2 = _last_pointer_pos
	if origin.y < 140.0 or origin.y > vp.y - 60.0 or origin.x < 20.0 or origin.x > vp.x - 20.0:
		origin = Vector2(vp.x * 0.5, vp.y * 0.52)

	var total_spawned: int = 0
	for rw_v in rewards:
		if not (rw_v is Dictionary):
			continue
		var rw: Dictionary = rw_v as Dictionary
		var rtype: String = str(rw.get("type", ""))
		var amt_f: float = 0.0
		var amt_v: Variant = rw.get("amount", 0)
		if amt_v is int or amt_v is float:
			amt_f = float(amt_v)
		elif amt_v is Object and amt_v.has_method("to_float"):
			amt_f = float(amt_v.call("to_float"))
		var count: int = clampi(int(round(clampf(amt_f / 12.0, 4.0, 9.0))), 4, 10)
		match rtype:
			"gold", "gold_hours":
				spawn_burst("gold", origin, clampi(count + 2, 5, 10))
				total_spawned += 1
			"star_candy", "sugar_crystal":
				spawn_burst("star_candy", origin, clampi(count, 4, 8))
				total_spawned += 1
			"sweetness", "sweetness_buff":
				spawn_burst("sweetness", origin, clampi(count, 4, 8))
				total_spawned += 1
			"decor_points":
				spawn_burst("decor_points", origin, clampi(count, 4, 8))
				total_spawned += 1
			_:
				if total_spawned == 0:
					spawn_burst("star_candy", origin, 4)
					total_spawned += 1


func spawn_burst(currency_type: String, from_screen_pos: Vector2, count: int = 5) -> void:
	var target_key: String = currency_type
	if not _targets.has(target_key):
		target_key = "gold"
	var p3: Vector2 = _get_target_center(target_key)
	var safe_count: int = clampi(count, 1, 10)

	for i in range(safe_count):
		if _particles.size() >= MAX_ACTIVE_PARTICLES:
			_particles.remove_at(0)

		var scatter: Vector2 = Vector2(randf_range(-28.0, 28.0), randf_range(-20.0, 20.0))
		var p0: Vector2 = from_screen_pos + scatter
		var side_sign: float = -1.0 if ((i % 2) == 0) else 1.0
		var spread_x: float = side_sign * randf_range(75.0, 185.0)
		var p1: Vector2 = p0 + Vector2(spread_x, randf_range(-30.0, 72.0))
		var mid: Vector2 = p0.lerp(p3, 0.62)
		var p2: Vector2 = mid + Vector2(spread_x * 0.45, randf_range(-110.0, -35.0))

		_particles.append({
			"kind": target_key,
			"p0": p0,
			"p1": p1,
			"p2": p2,
			"p3": p3,
			"delay": float(i) * 0.042 + randf_range(0.0, 0.02),
			"elapsed": 0.0,
			"duration": randf_range(0.54, 0.78),
			"pos": p0,
			"prev_pos": p0,
			"rot": randf_range(-0.4, 0.4),
			"rot_spd": randf_range(-5.5, 5.5),
			"scale": 0.2,
			"active": false,
			"trail": [],
		})
	queue_redraw()


func _get_target_center(key: String) -> Vector2:
	if _targets.has(key):
		var info: Dictionary = _targets[key] as Dictionary
		var pill: Control = info.get("pill", null) as Control
		if pill != null and is_instance_valid(pill):
			var r: Rect2 = pill.get_global_rect()
			if r.size.x > 4.0 and r.size.y > 4.0:
				return r.get_center()
	match key:
		"star_candy": return Vector2(360.0, 44.0)
		"sweetness": return Vector2(490.0, 44.0)
		"decor_points": return Vector2(620.0, 44.0)
		_: return Vector2(145.0, 44.0)


func _update_particles_and_rings(delta: float) -> void:
	var dirty: bool = false

	for i in range(_particles.size() - 1, -1, -1):
		var pt: Dictionary = _particles[i] as Dictionary
		var dly: float = float(pt["delay"])
		if dly > 0.0:
			pt["delay"] = dly - delta
			dirty = true
			continue

		pt["active"] = true
		var el: float = float(pt["elapsed"]) + delta
		var dur: float = maxf(0.15, float(pt["duration"]))
		pt["elapsed"] = el
		var t_raw: float = clampf(el / dur, 0.0, 1.0)
		# Gentle ease-in acceleration into the HUD pill
		var u: float = pow(t_raw, 1.32)

		var p0: Vector2 = pt["p0"] as Vector2
		var p1: Vector2 = pt["p1"] as Vector2
		var p2: Vector2 = pt["p2"] as Vector2
		var p3: Vector2 = _get_target_center(str(pt["kind"]))
		pt["p3"] = p3

		var inv: float = 1.0 - u
		var pos: Vector2 = (
			inv * inv * inv * p0
			+ 3.0 * inv * inv * u * p1
			+ 3.0 * inv * u * u * p2
			+ u * u * u * p3
		)
		var trail: Array = pt["trail"] as Array
		trail.append(pos)
		if trail.size() > 6:
			trail.remove_at(0)

		pt["prev_pos"] = pt["pos"]
		pt["pos"] = pos
		pt["rot"] = float(pt["rot"]) + float(pt["rot_spd"]) * delta

		# Pop-in then slight tuck on arrival
		var sc: float = 1.0
		if t_raw < 0.18:
			sc = lerpf(0.25, 1.18, t_raw / 0.18)
		elif t_raw < 0.80:
			sc = lerpf(1.18, 1.0, (t_raw - 0.18) / 0.62)
		else:
			sc = lerpf(1.0, 0.72, (t_raw - 0.80) / 0.20)
		pt["scale"] = sc
		dirty = true

		if t_raw >= 1.0:
			_on_particle_arrived(str(pt["kind"]), p3)
			_particles.remove_at(i)

	for r_i in range(_rings.size() - 1, -1, -1):
		var ring: Dictionary = _rings[r_i] as Dictionary
		var age: float = float(ring["age"]) + delta
		ring["age"] = age
		dirty = true
		if age >= float(ring["max_age"]):
			_rings.remove_at(r_i)

	if dirty:
		queue_redraw()


func _on_particle_arrived(kind: String, pos: Vector2) -> void:
	# Spawn golden arrival ring + 4 tiny sparkles
	var ring_col: Color = CandyTheme.STAR_GOLD
	match kind:
		"star_candy": ring_col = CandyTheme.LAVENDER_DEEP
		"sweetness": ring_col = CandyTheme.PINK_DEEP
		"decor_points": ring_col = CandyTheme.MINT_DARK
	_rings.append({
		"pos": pos,
		"age": 0.0,
		"max_age": 0.34,
		"color": ring_col,
	})

	# Elastic pop-bounce on target HUD pill (scale 1.18 -> 1.0)
	if float(_pill_pop_cd.get(kind, 0.0)) <= 0.0:
		_pill_pop_cd[kind] = PILL_POP_COOLDOWN
		_pulse_target_pill(kind)

	if _arrival_sfx_cd <= 0.0:
		_arrival_sfx_cd = 0.22
		var am: Node = _get_autoload("AudioManager")
		if am != null and am.has_method("play_sfx"):
			am.call("play_sfx", "coin", true)


func _pulse_target_pill(kind: String) -> void:
	if not _targets.has(kind):
		return
	var info: Dictionary = _targets[kind] as Dictionary
	var pill: Control = info.get("pill", null) as Control
	if pill == null or not is_instance_valid(pill):
		return
	pill.pivot_offset = pill.size * 0.5
	pill.scale = Vector2(1.18, 1.18)
	var tw: Tween = pill.create_tween()
	tw.tween_property(pill, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	# 1. Expanding arrival ring flashes + 4 mini sparkles
	for ring_v in _rings:
		var ring: Dictionary = ring_v as Dictionary
		var pos: Vector2 = ring["pos"] as Vector2
		var t_r: float = clampf(float(ring["age"]) / maxf(0.05, float(ring["max_age"])), 0.0, 1.0)
		var inv: float = 1.0 - t_r
		var rad: float = lerpf(12.0, 44.0, 1.0 - inv * inv)
		var c: Color = ring["color"] as Color
		draw_arc(pos, rad, 0.0, TAU, 28, Color(CandyTheme.STAR_YELLOW.r, CandyTheme.STAR_YELLOW.g, CandyTheme.STAR_YELLOW.b, inv * 0.85), maxf(1.5, 4.5 * inv), true)
		draw_arc(pos, rad * 0.72, 0.0, TAU, 24, Color(c.r, c.g, c.b, inv * 0.55), maxf(1.0, 2.5 * inv), true)
		for s_i in range(4):
			var ang: float = float(s_i) * PI * 0.5 + PI * 0.25
			var sp: Vector2 = pos + Vector2(cos(ang), sin(ang)) * (rad * 0.88)
			CandyTheme.draw_star_shape(self, sp, 5.5 * inv, 2.2 * inv, 4, Color(1.0, 0.98, 0.82, inv), Color.TRANSPARENT, 0.0)

	# 2. Flying Bezier hand-drawn vector currency particles
	for pt_v in _particles:
		var pt: Dictionary = pt_v as Dictionary
		if not bool(pt["active"]):
			continue
		var pos: Vector2 = pt["pos"] as Vector2
		var sc: float = float(pt["scale"])
		var kind: String = str(pt["kind"])
		var rot: float = float(pt["rot"])

		# Soft glowing trail beads
		var trail: Array = pt["trail"] as Array
		var trail_col: Color = _trail_color_for(kind)
		for tr_i in range(trail.size()):
			var ratio: float = float(tr_i + 1) / float(maxi(1, trail.size()))
			var tr_p: Vector2 = trail[tr_i] as Vector2
			draw_circle(tr_p, 4.2 * ratio * sc, Color(trail_col.r, trail_col.g, trail_col.b, 0.34 * ratio))

		# White sticker halo + crisp hand-drawn currency icon
		draw_circle(pos + Vector2(0.0, 2.0), 14.5 * sc, CandyTheme.SHADOW_WARM)
		draw_circle(pos, 13.8 * sc, CandyTheme.WHITE)
		_draw_currency_vector(kind, pos, 11.5 * sc, rot)


func _trail_color_for(kind: String) -> Color:
	match kind:
		"star_candy": return CandyTheme.LAVENDER
		"sweetness": return CandyTheme.PINK_BRIGHT
		"decor_points": return CandyTheme.MINT_DARK
		_: return CandyTheme.STAR_YELLOW


func _draw_currency_vector(kind: String, pos: Vector2, r: float, rot: float) -> void:
	match kind:
		"star_candy":
			CandyTheme.draw_star_shape(self, pos, r * 1.05, r * 0.50, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.0, rot)
			draw_circle(pos + Vector2(-r * 0.22, -r * 0.20), r * 0.18, Color(1.0, 1.0, 1.0, 0.8))
		"sweetness":
			CandyTheme.draw_heart_shape(self, pos + Vector2(0.0, 1.0), r * 0.96, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 2.0)
			draw_circle(pos + Vector2(-r * 0.28, -r * 0.22), r * 0.17, Color(1.0, 1.0, 1.0, 0.78))
		"decor_points":
			CandyTheme.draw_ribbon_bow(self, pos, r * 0.88, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA)
		_:
			# Hand-drawn glossy gold coin
			CandyTheme.draw_outlined_circle(self, pos, r, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 2.1)
			CandyTheme.draw_outlined_circle(self, pos, r * 0.70, CandyTheme.STAR_YELLOW, Color("#C68E28"), 1.3)
			CandyTheme.draw_star_shape(self, pos, r * 0.38, r * 0.18, 4, CandyTheme.WHITE, Color.TRANSPARENT, 0.0, rot * 0.5)
			draw_circle(pos + Vector2(-r * 0.34, -r * 0.34), r * 0.16, Color(1.0, 1.0, 1.0, 0.85))


# ==============================================================================
# Potions & Spells GoalToastView Slide-Down Banner
# ==============================================================================
func _build_goal_toast_view() -> void:
	_goal_toast_btn = Button.new()
	_goal_toast_btn.visible = false
	_goal_toast_btn.flat = false
	_goal_toast_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_goal_toast_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_goal_toast_btn.offset_left = -255.0
	_goal_toast_btn.offset_right = 255.0
	_goal_toast_btn.offset_top = -84.0
	_goal_toast_btn.offset_bottom = -22.0
	_goal_toast_btn.add_theme_stylebox_override("normal", CandyTheme.make_panel_style(Color("#FFF5D6"), CandyTheme.COCOA_DARK, 3, 22, 6, 14, 8))
	_goal_toast_btn.add_theme_stylebox_override("hover", CandyTheme.make_panel_style(Color("#FFF9E4"), CandyTheme.COCOA_DARK, 3, 22, 6, 14, 8))
	_goal_toast_btn.add_theme_stylebox_override("pressed", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 3, 22, 3, 14, 8))
	_goal_toast_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_goal_toast_btn.pressed.connect(_on_goal_toast_pressed)
	add_child(_goal_toast_btn)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 12.0
	hb.offset_right = -12.0
	hb.offset_top = 4.0
	hb.offset_bottom = -4.0
	hb.add_theme_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_toast_btn.add_child(hb)

	var icon_badge: _GoalBadgeIcon = _GoalBadgeIcon.new()
	hb.add_child(icon_badge)

	var txt_vb: VBoxContainer = VBoxContainer.new()
	txt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	txt_vb.add_theme_constant_override("separation", 1)
	txt_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(txt_vb)

	_goal_toast_title = CandyTheme.make_label("✨ 目标达成！点此领取奖励 →", 15, CandyTheme.COCOA_DARK)
	_goal_toast_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_vb.add_child(_goal_toast_title)

	_goal_toast_sub = CandyTheme.make_label("前往任务手账领取星星糖与甜蜜奖励", 11, CandyTheme.COCOA_SOFT)
	_goal_toast_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_vb.add_child(_goal_toast_sub)


func _snapshot_goal_baseline() -> void:
	_known_claimable.clear()
	var current: Dictionary = _collect_claimable_goals()
	for k in current.keys():
		_known_claimable[k] = true
	_goals_baseline_ready = true


func _on_quests_or_orders_updated() -> void:
	if not _goals_baseline_ready:
		_snapshot_goal_baseline()
		return
	var current: Dictionary = _collect_claimable_goals()
	var newly_ready_title: String = ""
	for k in current.keys():
		if not _known_claimable.has(k):
			_known_claimable[k] = true
			if newly_ready_title.is_empty():
				newly_ready_title = str(current[k])
	# Clean up claimed items so future chapters/days can re-trigger cleanly
	for old_k in _known_claimable.keys():
		if not current.has(old_k):
			_known_claimable.erase(old_k)

	if not newly_ready_title.is_empty():
		show_goal_toast(newly_ready_title)


func _collect_claimable_goals() -> Dictionary:
	var out: Dictionary = {}
	var meta_mgr: Node = get_node_or_null("/root/MetaSystemsManager")
	if meta_mgr == null:
		return out

	# 1. Chapter tasks & chapter completion
	if meta_mgr.has_method("get_current_chapter_status"):
		var ch_v: Variant = meta_mgr.call("get_current_chapter_status")
		if ch_v is Dictionary:
			var ch: Dictionary = ch_v as Dictionary
			var tasks_v: Variant = ch.get("tasks", [])
			if tasks_v is Array:
				for t_v in (tasks_v as Array):
					if t_v is Dictionary:
						var td: Dictionary = t_v as Dictionary
						if bool(td.get("done", false)) and not bool(td.get("claimed", false)):
							var tid: String = "ch_task:" + str(td.get("id", ""))
							out[tid] = str(td.get("desc", "章节任务"))
			if bool(ch.get("can_claim_chapter", false)):
				out["ch_complete:" + str(ch.get("chapter", 1))] = str(ch.get("title", "章节完成礼盒"))

	# 2. Daily goals & active milestones
	if meta_mgr.has_method("get_daily_goals_status"):
		var dg_v: Variant = meta_mgr.call("get_daily_goals_status")
		if dg_v is Dictionary:
			var dg: Dictionary = dg_v as Dictionary
			var goals_v: Variant = dg.get("goals", [])
			if goals_v is Array:
				for g_v in (goals_v as Array):
					if g_v is Dictionary:
						var gd: Dictionary = g_v as Dictionary
						if bool(gd.get("done", false)) and not bool(gd.get("claimed", false)):
							out["daily:" + str(gd.get("id", ""))] = str(gd.get("desc", "每日目标"))
			var miles_v: Variant = dg.get("milestones", [])
			if miles_v is Array:
				for m_v in (miles_v as Array):
					if m_v is Dictionary:
						var md: Dictionary = m_v as Dictionary
						if bool(md.get("reached", false)) and not bool(md.get("claimed", false)):
							out["daily_mile:" + str(md.get("id", ""))] = str(md.get("title", "活跃度宝箱"))

	# 3. Achievements
	if meta_mgr.has_method("get_achievements_status"):
		var ach_v: Variant = meta_mgr.call("get_achievements_status")
		if ach_v is Array:
			for a_v in (ach_v as Array):
				if a_v is Dictionary:
					var ad: Dictionary = a_v as Dictionary
					if bool(ad.get("done", false)) and not bool(ad.get("claimed", false)):
						out["ach:" + str(ad.get("id", ""))] = str(ad.get("title", "糖果成就"))

	return out


func get_claimable_goal_count() -> int:
	return _collect_claimable_goals().size()


func show_goal_toast(goal_name: String = "") -> void:
	if _goal_toast_btn == null:
		return
	_goal_toast_title.text = "✨ 目标达成！点此领取奖励 →"
	if goal_name.is_empty():
		_goal_toast_sub.text = "点击打开任务订单手账领取甜蜜奖励"
	else:
		_goal_toast_sub.text = "已完成「%s」· 点击立即领取" % goal_name

	if _goal_toast_tween != null and _goal_toast_tween.is_valid():
		_goal_toast_tween.kill()

	_goal_toast_btn.visible = true
	_goal_toast_visible = true
	_goal_toast_btn.modulate.a = 0.0
	_goal_toast_btn.offset_top = -76.0
	_goal_toast_btn.offset_bottom = -14.0

	var am_ev: Node = _get_autoload("AudioManager")
	if am_ev != null and am_ev.has_method("play_sfx"):
		am_ev.call("play_sfx", "event")

	_goal_toast_tween = create_tween()
	_goal_toast_tween.set_parallel(true)
	_goal_toast_tween.tween_property(_goal_toast_btn, "modulate:a", 1.0, 0.20)
	_goal_toast_tween.tween_property(_goal_toast_btn, "offset_top", 136.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_goal_toast_tween.tween_property(_goal_toast_btn, "offset_bottom", 198.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_goal_toast_tween.set_parallel(false)
	_goal_toast_tween.tween_interval(4.0)
	_goal_toast_tween.set_parallel(true)
	_goal_toast_tween.tween_property(_goal_toast_btn, "modulate:a", 0.0, 0.25)
	_goal_toast_tween.tween_property(_goal_toast_btn, "offset_top", -76.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_goal_toast_tween.tween_property(_goal_toast_btn, "offset_bottom", -14.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_goal_toast_tween.set_parallel(false)
	_goal_toast_tween.tween_callback(func() -> void:
		_goal_toast_btn.visible = false
		_goal_toast_visible = false
	)


func hide_goal_toast() -> void:
	if _goal_toast_tween != null and _goal_toast_tween.is_valid():
		_goal_toast_tween.kill()
	if _goal_toast_btn != null:
		_goal_toast_btn.visible = false
	_goal_toast_visible = false


func _on_goal_toast_pressed() -> void:
	var am_op: Node = _get_autoload("AudioManager")
	if am_op != null and am_op.has_method("play_sfx"):
		am_op.call("play_sfx", "pop_open")
	hide_goal_toast()
	goal_toast_clicked.emit()
