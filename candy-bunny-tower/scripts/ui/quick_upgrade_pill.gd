class_name QuickUpgradePill
extends Control

## Signature Cats & Soup Bottom-Left Floating Recommended Quick-Upgrade Pill + 2x Cooking Fever Button.
## - Sits cleanly to the left of CandySaleTray (width ~112px, height ~104px).
## - Top compact pill: 2x 狂热 Cooking Fever activator (300s) with live countdown timer (e.g. 04:59).
## - Bottom card (~112x66px): Queries GameManager.get_recommended_upgrade() live.
## - Tap = 1 upgrade; Press-and-Hold > 0.24s accelerates smoothly (0.14s -> 0.09s -> 0.055s)
##   with ascending chime pitch (AudioManager.play_chime_pitch) and juicy squash-bounce!

const HOLD_START_DELAY: float = 0.24
const INTERVAL_SLOW: float = 0.14
const INTERVAL_MID: float = 0.09
const INTERVAL_FAST: float = 0.055

var _rec: Dictionary = {}
var _btn_fever: _FeverPillButton = null
var _btn_upgrade: _UpgradeCardButton = null

var _is_holding: bool = false
var _hold_elapsed: float = 0.0
var _repeat_accum: float = 0.0
var _hold_step: int = 0
var _ui_sync_timer: float = 0.0
var _floaters: Array = [] # [{pos, text, age, max_age}]


class _FeverPillButton extends Button:
	var active: bool = false
	var remaining_sec: float = 0.0
	var _t: float = 0.0

	func _init() -> void:
		flat = true
		custom_minimum_size = Vector2(112.0, 32.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "开启 2× 狂热熬糖（5 分钟内全塔糖果制作速度翻倍！）"
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		CandyTheme.attach_press_bounce(self)

	func sync_fever(rem: float) -> void:
		var now_active: bool = rem > 0.1
		var changed: bool = (now_active != active) or (int(ceil(rem)) != int(ceil(remaining_sec)))
		active = now_active
		remaining_sec = maxf(0.0, rem)
		if changed:
			queue_redraw()

	func _process(delta: float) -> void:
		if visible and active:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var bg: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.PINK_BRIGHT, 0.35 + 0.20 * sin(_t * 5.0)) if active else CandyTheme.PEACH.lerp(CandyTheme.STAR_YELLOW, 0.35)
		if is_hovered():
			bg = bg.lightened(0.06)
		var bd: Color = Color("#C45B2C") if active else CandyTheme.COCOA
		draw_style_box(CandyTheme.make_pill_style(bg, bd, 2, 0, 0), r)

		# Hand-drawn sparkling flame/star emblem on left (zero OS emojis)
		var ic: Vector2 = Vector2(17.0, size.y * 0.5)
		if active:
			CandyTheme.draw_star_shape(self, ic, 8.5, 3.8, 5, CandyTheme.STAR_YELLOW, Color("#B84A24"), 1.5, _t * 2.4)
		else:
			CandyTheme.draw_star_shape(self, ic, 7.6, 3.4, 4, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.5, 0.0)
			draw_circle(ic + Vector2(-1.5, -1.5), 1.6, CandyTheme.WHITE)

		var font: Font = CandyTheme.get_font()
		var txt: String = ""
		if active:
			var total_s: int = maxi(0, int(ceil(remaining_sec)))
			var mm: int = total_s / 60
			var ss: int = total_s % 60
			txt = "2× %02d:%02d" % [mm, ss]
		else:
			txt = "2× 狂热"
		draw_string(font, Vector2(26.0, size.y * 0.5 + 5.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32.0, 12, CandyTheme.COCOA_DARK)


class _UpgradeCardButton extends Button:
	var rec_data: Dictionary = {}
	var _t: float = 0.0
	var _flash: float = 0.0

	func _init() -> void:
		flat = true
		custom_minimum_size = Vector2(112.0, 66.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "点按升级推荐设施，长按可加速连续升级！"
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	func set_recommendation(rec: Dictionary) -> void:
		rec_data = rec
		queue_redraw()

	func trigger_pop_flash() -> void:
		_flash = 1.0
		pivot_offset = size * 0.5
		scale = Vector2(0.92, 1.07)
		var tw: Tween = create_tween()
		tw.tween_property(self, "scale", Vector2(1.05, 0.96), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible:
			return
		var can_buy: bool = bool(rec_data.get("can_afford", false))
		var dirty: bool = false
		if can_buy:
			_t += delta
			dirty = true
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 4.5)
			dirty = true
		if dirty:
			queue_redraw()

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var valid: bool = bool(rec_data.get("valid", false))
		var can_buy: bool = valid and bool(rec_data.get("can_afford", false))
		var kind: String = str(rec_data.get("kind", "station"))

		# Warm cream-gold glow when affordable!
		var bg: Color = CandyTheme.CREAM_DEEP
		var border: Color = CandyTheme.COCOA_SOFT
		if can_buy:
			var pulse: float = 0.5 + 0.5 * sin(_t * 4.6)
			bg = Color("#FFF0B5").lerp(CandyTheme.CREAM, 0.20 + 0.16 * pulse)
			border = Color("#C4821B").lerp(CandyTheme.COCOA, 0.35)
			if is_hovered():
				bg = bg.lightened(0.05)
			# Subtle outer warm glow rim
			draw_style_box(CandyTheme.make_panel_style(Color(1.0, 0.86, 0.38, 0.26 + 0.14 * pulse), Color.TRANSPARENT, 0, 18, 0, 0, 0), r.grow(2.5))
		elif valid:
			bg = CandyTheme.CREAM_ALT

		if _flash > 0.01:
			bg = bg.lerp(CandyTheme.WHITE, _flash * 0.5)

		draw_style_box(CandyTheme.make_panel_style(bg, border, 3 if can_buy else 2, 16, 3 if can_buy else 1, 0, 0), r)

		var font: Font = CandyTheme.get_font()
		if not valid:
			draw_string(font, Vector2(4.0, size.y * 0.5 + 5.0), "已达满级 ★", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 12, CandyTheme.COCOA_SOFT)
			return

		# Left hand-drawn facility icon (sugar pot for station, fluffy tree/leaf for rest)
		var ic: Vector2 = Vector2(21.0, 26.0)
		_draw_facility_icon(ic, kind, can_buy)

		# Station name (compactly clipped so it never spills outside 112px)
		var raw_name: String = str(rec_data.get("name", "工坊"))
		var short_name: String = raw_name if raw_name.length() <= 5 else (raw_name.substr(0, 4) + "…")
		var lvl: int = int(rec_data.get("level", 1))
		draw_string(font, Vector2(37.0, 19.0), short_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 42.0, 11, CandyTheme.COCOA_DARK)
		draw_string(font, Vector2(37.0, 34.0), "Lv.%d +" % lvl, HORIZONTAL_ALIGNMENT_LEFT, size.x - 42.0, 12, Color("#B46312") if can_buy else CandyTheme.COCOA_SOFT)

		# Gold cost pill along bottom
		var cost_r: Rect2 = Rect2(Vector2(6.0, size.y - 22.0), Vector2(size.x - 12.0, 17.0))
		var cost_bg: Color = CandyTheme.STAR_YELLOW if can_buy else CandyTheme.CREAM_DEEP
		draw_style_box(CandyTheme.make_pill_style(cost_bg, border, 1, 0, 0), cost_r)

		# Tiny vector gold coin dot inside cost pill
		var coin_c: Vector2 = Vector2(cost_r.position.x + 11.0, cost_r.get_center().y)
		CandyTheme.draw_outlined_circle(self, coin_c, 4.8, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.3)

		var cost_str: String = CandyTheme.format_big(rec_data.get("cost", BigNumber.zero()))
		draw_string(font, Vector2(cost_r.position.x + 16.0, cost_r.position.y + 13.0), cost_str, HORIZONTAL_ALIGNMENT_CENTER, cost_r.size.x - 20.0, 11, CandyTheme.COCOA_DARK if can_buy else CandyTheme.COCOA_SOFT)

		# Tiny upward sparkle arrow badge top-right when affordable
		if can_buy:
			CandyTheme.draw_star_shape(self, Vector2(size.x - 10.0, 10.0), 5.2, 2.3, 4, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.0, _t * 1.8)

	func _draw_facility_icon(c: Vector2, kind: String, affordable: bool) -> void:
		var badge_bg: Color = CandyTheme.MINT if kind == "rest" else CandyTheme.PINK
		if not affordable:
			badge_bg = badge_bg.lerp(CandyTheme.CREAM_DEEP, 0.45)
		CandyTheme.draw_outlined_circle(self, c, 13.5, badge_bg, CandyTheme.COCOA, 1.8)
		if kind == "rest":
			# Hand-drawn cozy cotton-candy tree / twin leaf
			draw_line(c + Vector2(0.0, 1.0), c + Vector2(0.0, 8.5), CandyTheme.CARAMEL_DEEP, 2.6, true)
			CandyTheme.draw_outlined_circle(self, c + Vector2(-4.2, -2.0), 5.0, Color("#F8BBD0"), CandyTheme.COCOA, 1.4)
			CandyTheme.draw_outlined_circle(self, c + Vector2(4.2, -2.0), 5.0, Color("#B4E4D1"), CandyTheme.COCOA, 1.4)
			CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, -5.5), 5.4, CandyTheme.CREAM, CandyTheme.COCOA, 1.4)
		else:
			# Hand-drawn bubbly copper candy pot
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 2.5), 8.2, 6.2, 0.0, CandyTheme.CARAMEL, CandyTheme.COCOA_DARK, 1.7)
			draw_line(c + Vector2(-8.2, -1.5), c + Vector2(8.2, -1.5), CandyTheme.COCOA_DARK, 2.0, true)
			draw_circle(c + Vector2(-2.5, -5.0), 2.2, CandyTheme.PINK_BRIGHT)
			draw_circle(c + Vector2(2.8, -6.4), 1.8, CandyTheme.STAR_YELLOW)


func _ready() -> void:
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()
	_wire_signals()
	refresh_recommendation()
	_sync_fever_button()


func _build_ui() -> void:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 6)
	vb.alignment = BoxContainer.ALIGNMENT_END
	add_child(vb)

	_btn_fever = _FeverPillButton.new()
	_btn_fever.name = "BtnFever"
	_btn_fever.pressed.connect(_on_fever_pressed)
	vb.add_child(_btn_fever)

	_btn_upgrade = _UpgradeCardButton.new()
	_btn_upgrade.name = "BtnQuickUpgrade"
	_btn_upgrade.button_down.connect(_on_upgrade_button_down)
	_btn_upgrade.button_up.connect(_on_upgrade_button_up)
	_btn_upgrade.mouse_exited.connect(_on_upgrade_mouse_exited)
	vb.add_child(_btn_upgrade)


func _wire_signals() -> void:
	var sb: Node = get_node_or_null("/root/SignalBus")
	if sb != null:
		for sig_name in ["currency_changed", "station_upgraded", "rest_station_upgraded", "station_built", "rest_station_built", "game_loaded"]:
			if sb.has_signal(sig_name):
				var cb: Callable = Callable(self, "_on_state_changed")
				if not sb.is_connected(sig_name, cb):
					sb.connect(sig_name, cb)
		if sb.has_signal("fever_buff_changed"):
			var fcb: Callable = Callable(self, "_on_fever_buff_changed")
			if not sb.is_connected("fever_buff_changed", fcb):
				sb.connect("fever_buff_changed", fcb)


func _on_state_changed(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	refresh_recommendation()


func _on_fever_buff_changed(_active: bool, remaining_sec: float, _mult: float) -> void:
	if _btn_fever != null:
		_btn_fever.sync_fever(remaining_sec)


func refresh_recommendation() -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("get_recommended_upgrade"):
		_rec = gm.call("get_recommended_upgrade") as Dictionary
	else:
		_rec = {"valid": false, "can_afford": false}
	if _btn_upgrade != null:
		_btn_upgrade.set_recommendation(_rec)


func _sync_fever_button() -> void:
	var em: Node = get_node_or_null("/root/EconomyManager")
	var rem: float = 0.0
	if em != null and em.has_method("get_fever_remaining"):
		rem = float(em.call("get_fever_remaining"))
	if _btn_fever != null:
		_btn_fever.sync_fever(rem)


func _on_fever_pressed() -> void:
	var em: Node = get_node_or_null("/root/EconomyManager")
	if em == null or not em.has_method("activate_cooking_fever"):
		return
	var was_active: bool = (em.has_method("get_fever_remaining") and float(em.call("get_fever_remaining")) > 0.5)
	em.call("activate_cooking_fever", 300.0)
	_sync_fever_button()
	var sb: Node = get_node_or_null("/root/SignalBus")
	if sb != null:
		var msg: String = "✦ 2× 狂热熬糖已延长 +5 分钟！" if was_active else "✦ 2× 狂热熬糖开启！5 分钟内全塔产糖速度翻倍！"
		sb.emit_signal("toast_message", msg)


func _on_upgrade_button_down() -> void:
	_hold_elapsed = 0.0
	_repeat_accum = 0.0
	_hold_step = 0
	var ok: bool = _execute_single_upgrade(false)
	if ok:
		_is_holding = true
	else:
		_is_holding = false
		CandyTheme.play_sfx("error")
		var sb: Node = get_node_or_null("/root/SignalBus")
		if sb != null and bool(_rec.get("valid", false)):
			sb.emit_signal("toast_message", "金币不足，需要 %s 金币（滑动柜台糖果可快速变现哦~）" % CandyTheme.format_big(_rec.get("cost", BigNumber.zero())))


func _on_upgrade_button_up() -> void:
	_stop_hold()


func _on_upgrade_mouse_exited() -> void:
	if _is_holding and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_stop_hold()


func _stop_hold() -> void:
	_is_holding = false
	_hold_elapsed = 0.0
	_repeat_accum = 0.0
	_hold_step = 0


func _execute_single_upgrade(from_hold: bool) -> bool:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null or not gm.has_method("perform_recommended_upgrade"):
		return false
	var res: Dictionary = gm.call("perform_recommended_upgrade") as Dictionary
	if not bool(res.get("ok", false)):
		refresh_recommendation()
		return false

	_hold_step += 1
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		if from_hold and am.has_method("play_chime_pitch"):
			am.call("play_chime_pitch", _hold_step)
		elif am.has_method("play_chime_pitch"):
			am.call("play_chime_pitch", 1)
		elif am.has_method("play_sfx"):
			am.call("play_sfx", "upgrade", true)

	if _btn_upgrade != null:
		_btn_upgrade.trigger_pop_flash()

	var new_lv: int = int(res.get("new_level", 2))
	_spawn_floater(Vector2(size.x * 0.5, size.y - 68.0), "Lv.%d +" % new_lv)
	refresh_recommendation()
	return true


func _spawn_floater(pos: Vector2, txt: String) -> void:
	if _floaters.size() >= 8:
		_floaters.remove_at(0)
	_floaters.append({
		"pos": pos + Vector2(randf_range(-10.0, 10.0), 0.0),
		"text": txt,
		"age": 0.0,
		"max_age": 0.65,
	})
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		if _is_holding:
			_stop_hold()
		return

	_ui_sync_timer += delta
	if _ui_sync_timer >= 0.35:
		_ui_sync_timer = 0.0
		_sync_fever_button()

	# Continuous Press-and-Hold Acceleration (PressLongButton_Coroutine equivalent)
	if _is_holding:
		if _btn_upgrade == null or not _btn_upgrade.is_pressed():
			_stop_hold()
		else:
			_hold_elapsed += delta
			if _hold_elapsed > HOLD_START_DELAY:
				var interval: float = INTERVAL_SLOW
				if _hold_step >= 12:
					interval = INTERVAL_FAST
				elif _hold_step >= 5:
					interval = INTERVAL_MID
				_repeat_accum += delta
				if _repeat_accum >= interval:
					_repeat_accum -= interval
					if not _execute_single_upgrade(true):
						_stop_hold()

	if not _floaters.is_empty():
		for i in range(_floaters.size() - 1, -1, -1):
			var fl: Dictionary = _floaters[i] as Dictionary
			fl["age"] = float(fl["age"]) + delta
			if float(fl["age"]) >= float(fl["max_age"]):
				_floaters.remove_at(i)
		queue_redraw()


func _draw() -> void:
	if _floaters.is_empty():
		return
	var font: Font = CandyTheme.get_font()
	for fl_v in _floaters:
		var fl: Dictionary = fl_v as Dictionary
		var p: float = clampf(float(fl["age"]) / maxf(0.01, float(fl["max_age"])), 0.0, 1.0)
		var pos: Vector2 = (fl["pos"] as Vector2) + Vector2(0.0, -34.0 * pow(p, 0.7))
		var a: float = 1.0 if p < 0.6 else clampf(1.0 - (p - 0.6) / 0.4, 0.0, 1.0)
		var txt: String = str(fl["text"])
		var pr: Rect2 = Rect2(Vector2(pos.x - 32.0, pos.y - 10.0), Vector2(64.0, 18.0))
		draw_style_box(CandyTheme.make_pill_style(Color(1.0, 0.94, 0.72, a * 0.95), Color(0.43, 0.30, 0.24, a), 1, 0, 0), pr)
		draw_string(font, Vector2(pr.position.x, pr.position.y + 13.0), txt, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 11, Color(0.36, 0.24, 0.18, a))
