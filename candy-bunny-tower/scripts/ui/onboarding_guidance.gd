class_name OnboardingGuidance
extends Control

## Potions & Spells Armoury.Guidance inspired non-blocking First-Time Onboarding (CanvasLayer 45):
## - Activates ONLY on brand-new saves (StatTracker.get_stat("onboarding_done") < 1.0
##   and GameManager.stations.size() <= 1).
## - Renders a soft pulsing oval spotlight glow & animated bouncing pastel pointer arrow
##   pointing at the relevant world/HUD element without blocking gameplay interaction.
## - Displays an adorable bottom-center storybook welcome card narrated by "奶霜糖糖"
##   with 4 guided steps, step dots, "下一步 →" and "跳过引导" buttons.
## - Automatically hides whenever a modal is open and persists onboarding_done = 1.0 on finish/skip.

signal onboarding_completed()

const STEPS: Array = [
	{
		"badge": "第 1/4 步 · 熬糖初体验",
		"expr": "happy",
		"text": "欢迎来到兔兔们的糖果屋！点一点熬糖锅，感受软萌的糖果冒泡与金币飞入吧~",
		"target_key": "pot",
		"arrow_dir": "down",
	},
	{
		"badge": "第 2/4 步 · 昼夜与建造",
		"expr": "sparkle",
		"text": "试着点顶部「☀️/🌙」切换昼夜灯火，或点底部「🏗️ 建造」解锁你的第 2 座糖果站（苹果站）！",
		"target_key": "build_or_time",
		"arrow_dir": "down",
	},
	{
		"badge": "第 3/4 步 · 萌系拍立得",
		"expr": "wink",
		"text": "点底部「📷 相册」或兔兔头顶相机，拍下带季节天气水印的萌系拍立得吧！",
		"target_key": "photo",
		"arrow_dir": "down",
	},
	{
		"badge": "第 4/4 步 · 农场与游乐厅",
		"expr": "smile",
		"text": "点左侧「🌱 农场旅行」种糖果园，或点「🕹️ 游乐」畅玩 6 合 1 复古游戏机与 22 张塔罗！",
		"target_key": "farm_or_arcade",
		"arrow_dir": "left",
	},
]

var _step_idx: int = 0
var _active: bool = false
var _suppressed: bool = false
var _target_resolver: Callable = Callable()
var _t: float = 0.0

var _card: PanelContainer = null
var _avatar: _NarratorBunnyAvatar = null
var _lbl_badge: Label = null
var _lbl_body: Label = null
var _lbl_dots: Label = null
var _btn_next: Button = null
var _btn_skip: Button = null


class _NarratorBunnyAvatar extends Control:
	var expression: String = "happy"
	var _t: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(86.0, 96.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = Vector2(size.x * 0.5, size.y * 0.55)
		CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, 4.0), 38.0, CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2.5)
		CandyTheme.draw_cute_bunny(
			self,
			c + Vector2(0.0, 6.0),
			0.82,
			Color("#FFF7EE"),
			CandyTheme.PINK_BRIGHT,
			Color("#F9A6C0"),
			expression,
			CandyTheme.MINT,
			_t,
			true,
			"upright"
		)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_banner_card()
	visible = false


func setup(target_resolver: Callable = Callable()) -> void:
	_target_resolver = target_resolver
	call_deferred("evaluate_and_start")


func evaluate_and_start() -> void:
	if _should_show_onboarding():
		_active = true
		_step_idx = 0
		_sync_step_ui()
		_update_visibility(true)
	else:
		_active = false
		visible = false


func _get_autoload(autoload_name: String) -> Node:
	return get_node_or_null("/root/" + autoload_name)


func _should_show_onboarding() -> bool:
	var st: Node = _get_autoload("StatTracker")
	if st != null and st.has_method("get_stat") and float(st.call("get_stat", "onboarding_done")) >= 1.0:
		return false
	var gm: Node = _get_autoload("GameManager")
	if gm != null:
		var stations_v: Variant = gm.get("stations")
		if stations_v is Dictionary and (stations_v as Dictionary).size() > 1:
			return false
	return true


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_update_visibility(false)


func dismiss(persist: bool = true) -> void:
	_active = false
	if persist:
		var st: Node = _get_autoload("StatTracker")
		if st != null and st.has_method("set_max"):
			st.call("set_max", "onboarding_done", 1.0)
		var sm: Node = _get_autoload("SaveManager")
		if sm != null and sm.has_method("save_game"):
			sm.call("save_game")
	if _card != null and visible:
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(_card, "modulate:a", 0.0, 0.16)
		tw.tween_property(_card, "scale", Vector2(0.92, 0.92), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.set_parallel(false)
		tw.tween_callback(func() -> void:
			visible = false
			_card.scale = Vector2.ONE
			_card.modulate.a = 1.0
		)
	else:
		visible = false
	onboarding_completed.emit()


func _update_visibility(animate_in: bool) -> void:
	var should_vis: bool = _active and not _suppressed
	if not should_vis:
		visible = false
		return
	visible = true
	queue_redraw()
	if animate_in and _card != null:
		_card.pivot_offset = _card.size * 0.5
		_card.modulate.a = 0.0
		_card.scale = Vector2(0.90, 0.90)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(_card, "modulate:a", 1.0, 0.24)
		tw.tween_property(_card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_banner_card() -> void:
	_card = PanelContainer.new()
	_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_card.offset_left = -336.0
	_card.offset_right = 336.0
	_card.offset_top = -268.0
	_card.offset_bottom = -114.0
	_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA_DARK, 3, 24, 8, 14, 12))
	add_child(_card)

	var main_hb: HBoxContainer = HBoxContainer.new()
	main_hb.add_theme_constant_override("separation", 12)
	_card.add_child(main_hb)

	# Left narrator column: cute bunny avatar + name pill
	var left_vb: VBoxContainer = VBoxContainer.new()
	left_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	left_vb.add_theme_constant_override("separation", 3)
	main_hb.add_child(left_vb)

	_avatar = _NarratorBunnyAvatar.new()
	left_vb.add_child(_avatar)

	var name_pill: PanelContainer = PanelContainer.new()
	name_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PINK, CandyTheme.COCOA, 2, 8, 2))
	left_vb.add_child(name_pill)
	name_pill.add_child(CandyTheme.make_label("奶霜糖糖", 11, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	# Right dialogue & controls column
	var right_vb: VBoxContainer = VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", 6)
	main_hb.add_child(right_vb)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	right_vb.add_child(top_hb)

	var badge_pill: PanelContainer = PanelContainer.new()
	badge_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 2, 10, 2))
	top_hb.add_child(badge_pill)
	_lbl_badge = CandyTheme.make_label("第 1/4 步 · 熬糖初体验", 12, CandyTheme.COCOA_DARK)
	badge_pill.add_child(_lbl_badge)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(sp)

	_lbl_dots = CandyTheme.make_label("● ○ ○ ○", 12, CandyTheme.PINK_DEEP, HORIZONTAL_ALIGNMENT_RIGHT)
	top_hb.add_child(_lbl_dots)

	_lbl_body = CandyTheme.make_label("", 15, CandyTheme.COCOA_DARK)
	_lbl_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lbl_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vb.add_child(_lbl_body)

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 8)
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	right_vb.add_child(btn_hb)

	_btn_skip = Button.new()
	_btn_skip.text = "跳过引导"
	_btn_skip.custom_minimum_size = Vector2(96.0, 34.0)
	CandyTheme.style_pill_button(_btn_skip, CandyTheme.CREAM_ALT, false, 13)
	_btn_skip.pressed.connect(_on_skip_pressed)
	btn_hb.add_child(_btn_skip)

	_btn_next = Button.new()
	_btn_next.text = "下一步 →"
	_btn_next.custom_minimum_size = Vector2(126.0, 34.0)
	CandyTheme.style_button(_btn_next, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 2, 14)
	_btn_next.pressed.connect(_on_next_pressed)
	btn_hb.add_child(_btn_next)


func _sync_step_ui() -> void:
	var step: Dictionary = STEPS[clampi(_step_idx, 0, STEPS.size() - 1)] as Dictionary
	_lbl_badge.text = str(step["badge"])
	_lbl_body.text = str(step["text"])
	_avatar.expression = str(step["expr"])

	var dot_parts: PackedStringArray = PackedStringArray()
	for i in range(STEPS.size()):
		dot_parts.append("●" if i == _step_idx else "○")
	_lbl_dots.text = " ".join(dot_parts)

	if _step_idx >= STEPS.size() - 1:
		_btn_next.text = "开始甜蜜之旅 ✨"
		CandyTheme.style_button(_btn_next, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 2, 14)
	else:
		_btn_next.text = "下一步 →"
		CandyTheme.style_button(_btn_next, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 2, 14)
	queue_redraw()


func _on_next_pressed() -> void:
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "pop")
	if _step_idx < STEPS.size() - 1:
		_step_idx += 1
		_sync_step_ui()
		if _card != null:
			_card.pivot_offset = _card.size * 0.5
			_card.scale = Vector2(0.96, 0.96)
			var tw: Tween = create_tween()
			tw.tween_property(_card, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		dismiss(true)


func _on_skip_pressed() -> void:
	var am: Node = _get_autoload("AudioManager")
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "click")
	dismiss(true)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()


func _resolve_target_rect(target_key: String) -> Rect2:
	if _target_resolver.is_valid():
		var res: Variant = _target_resolver.call(target_key)
		if res is Rect2:
			var r: Rect2 = res as Rect2
			if r.size.x > 8.0 and r.size.y > 8.0:
				return r
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(720.0, 1280.0)
	match target_key:
		"pot":
			return Rect2(Vector2(148.0, 560.0), Vector2(148.0, 118.0))
		"build_or_time":
			return Rect2(Vector2(14.0, vp.y - 98.0), Vector2(96.0, 88.0))
		"photo":
			return Rect2(Vector2(vp.x - 110.0, vp.y - 98.0), Vector2(96.0, 88.0))
		"farm_or_arcade":
			return Rect2(Vector2(10.0, 224.0), Vector2(62.0, 72.0))
		_:
			return Rect2(Vector2(vp.x * 0.5 - 60.0, vp.y * 0.5 - 50.0), Vector2(120.0, 100.0))


func _draw() -> void:
	if not _active or _suppressed:
		return
	var step: Dictionary = STEPS[clampi(_step_idx, 0, STEPS.size() - 1)] as Dictionary
	var target_key: String = str(step["target_key"])
	var rect: Rect2 = _resolve_target_rect(target_key)
	var center: Vector2 = rect.get_center()
	var pulse: float = 1.0 + sin(_t * 4.2) * 0.06
	var rx: float = maxf(46.0, rect.size.x * 0.62) * pulse
	var ry: float = maxf(38.0, rect.size.y * 0.62) * pulse

	# Soft non-blocking warm oval spotlight halo (Armoury.Guidance feel!)
	CandyTheme.draw_ellipse_filled(self, center, rx + 14.0, ry + 14.0, 0.0, Color(1.0, 0.94, 0.65, 0.16), Color.TRANSPARENT, 0.0)
	CandyTheme.draw_ellipse_filled(self, center, rx + 6.0, ry + 6.0, 0.0, Color(1.0, 0.96, 0.78, 0.14), Color(1.0, 0.90, 0.48, 0.78), 3.6)
	CandyTheme.draw_ellipse_filled(self, center, rx, ry, 0.0, Color.TRANSPARENT, Color(1.0, 1.0, 1.0, 0.88), 2.2)

	# Orbiting cute golden sparkles around spotlight oval
	for s_i in range(3):
		var ang: float = _t * 1.4 + float(s_i) * (TAU / 3.0)
		var sp: Vector2 = center + Vector2(cos(ang) * (rx + 9.0), sin(ang) * (ry + 9.0))
		CandyTheme.draw_star_shape(self, sp, 7.5, 3.2, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)

	# Animated bouncing pastel pointer arrow
	var bob: float = sin(_t * 6.2) * 9.0
	var arrow_dir: String = str(step["arrow_dir"])
	if arrow_dir == "left":
		var tip: Vector2 = Vector2(center.x + rx + 14.0 + bob, center.y)
		_draw_pointer_arrow_left(tip)
	else:
		# Point down onto the spotlighted target (or up if target is near the very top)
		if center.y < 140.0:
			var tip_up: Vector2 = Vector2(center.x, center.y + ry + 14.0 + bob)
			_draw_pointer_arrow_up(tip_up)
		else:
			var tip_dn: Vector2 = Vector2(center.x, center.y - ry - 14.0 - bob)
			_draw_pointer_arrow_down(tip_dn)


func _draw_pointer_arrow_down(tip: Vector2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		tip,
		tip + Vector2(-18.0, -22.0),
		tip + Vector2(-8.0, -22.0),
		tip + Vector2(-8.0, -44.0),
		tip + Vector2(8.0, -44.0),
		tip + Vector2(8.0, -22.0),
		tip + Vector2(18.0, -22.0),
	])
	_draw_sticker_polygon(pts)


func _draw_pointer_arrow_up(tip: Vector2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		tip,
		tip + Vector2(-18.0, 22.0),
		tip + Vector2(-8.0, 22.0),
		tip + Vector2(-8.0, 44.0),
		tip + Vector2(8.0, 44.0),
		tip + Vector2(8.0, 22.0),
		tip + Vector2(18.0, 22.0),
	])
	_draw_sticker_polygon(pts)


func _draw_pointer_arrow_left(tip: Vector2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		tip,
		tip + Vector2(22.0, -18.0),
		tip + Vector2(22.0, -8.0),
		tip + Vector2(44.0, -8.0),
		tip + Vector2(44.0, 8.0),
		tip + Vector2(22.0, 8.0),
		tip + Vector2(22.0, 18.0),
	])
	_draw_sticker_polygon(pts)


func _draw_sticker_polygon(pts: PackedVector2Array) -> void:
	var closed: PackedVector2Array = PackedVector2Array(pts)
	closed.append(pts[0])
	# Soft warm drop shadow
	var shadow_pts: PackedVector2Array = PackedVector2Array()
	for p in pts:
		shadow_pts.append(p + Vector2(0.0, 4.0))
	draw_colored_polygon(shadow_pts, CandyTheme.SHADOW_WARM)
	# Crisp white sticker rim + golden pastel fill + cocoa border
	draw_polyline(closed, CandyTheme.WHITE, 7.5, true)
	draw_colored_polygon(pts, CandyTheme.STAR_YELLOW)
	draw_polyline(closed, CandyTheme.COCOA_DARK, 3.0, true)
