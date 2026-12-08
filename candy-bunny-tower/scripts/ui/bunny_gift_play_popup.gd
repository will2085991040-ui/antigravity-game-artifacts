class_name BunnyGiftPlayPopup
extends Control

## Interactive Popup (Mounted on PopupCanvas Layer 40) with two joyful Cats & Soup modes:
## 1. open_gift_box(bunny_uid): 3-Choice Bunny Mystery Gift Box with popping lids, star bursts,
##    single-pick claim, and prominent golden "开启全部 3 个 (双倍惊喜)" button!
## 2. open_bunny_play(bunny_uid): Cozy playroom with chubby bunny (lop_cinnamoroll.png) and
##    draggable pastel star-ribbon feather wand that makes the bunny leap & swipe to fill 0..100 Happiness!

signal popup_closed()

const DEFAULT_PLAY_ART: String = "res://assets/art/bunnies/lop_cinnamoroll.png"

var _juice_overlay: Node = null
var _backdrop: ColorRect = null
var _card: PanelContainer = null
var _content_vb: VBoxContainer = null
var _open_tween: Tween = null

var _mode: String = "" # "gift" | "play"
var _bunny_uid: String = ""
var _choices: Array = []
var _gift_claimed: bool = false
var _gift_boxes: Array = []
var _lbl_gift_status: Label = null
var _btn_claim_all: Button = null
var _btn_gift_close: Button = null

var _play_arena: _BunnyPlayArena = null
var _play_bar: ProgressBar = null
var _lbl_play_score: Label = null
var _lbl_play_status: Label = null
var _btn_play_close: Button = null
var _play_completed: bool = false


# ==============================================================================
# Custom Hand-Drawn Pastel Ribbon Gift Box Card
# ==============================================================================
class _GiftBoxCard extends Button:
	var box_index: int = 0
	var box_color: Color = CandyTheme.PINK
	var ribbon_color: Color = CandyTheme.PINK_DEEP
	var reward_title: String = ""
	var reward_detail: String = ""
	var icon_kind: String = "gold"
	var is_opened: bool = false
	var is_claimed_pick: bool = false

	var _t: float = 0.0
	var _open_anim: float = 0.0
	var _sparkles: Array = [] # [{pos, vel, age, max_age, col, r}]

	func _init(idx: int, bcol: Color, rcol: Color, title_s: String, detail_s: String, ikind: String) -> void:
		box_index = idx
		box_color = bcol
		ribbon_color = rcol
		reward_title = title_s
		reward_detail = detail_s
		icon_kind = ikind
		flat = true
		custom_minimum_size = Vector2(168.0, 214.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		_t = float(idx) * 1.15
		CandyTheme.attach_press_bounce(self)

	func reveal_box(was_claimed: bool) -> void:
		is_opened = true
		is_claimed_pick = was_claimed
		disabled = true
		_open_anim = 0.01
		if was_claimed:
			var center: Vector2 = Vector2(size.x * 0.5, size.y * 0.36)
			for i in range(12):
				var ang: float = float(i) / 12.0 * TAU + randf_range(-0.2, 0.2)
				var spd: float = randf_range(55.0, 125.0)
				_sparkles.append({
					"pos": center,
					"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 35.0),
					"age": 0.0,
					"max_age": randf_range(0.55, 0.85),
					"col": CandyTheme.STAR_YELLOW if (i % 2 == 0) else CandyTheme.PINK_DEEP,
					"r": randf_range(4.5, 7.5),
				})
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible:
			return
		_t += delta
		if is_opened and _open_anim < 1.0:
			_open_anim = minf(1.0, _open_anim + delta * 3.4)
		for i in range(_sparkles.size() - 1, -1, -1):
			var sp: Dictionary = _sparkles[i] as Dictionary
			sp["age"] = float(sp["age"]) + delta
			var vel: Vector2 = sp["vel"] as Vector2
			vel.y += 140.0 * delta
			sp["vel"] = vel
			sp["pos"] = (sp["pos"] as Vector2) + vel * delta
			if float(sp["age"]) >= float(sp["max_age"]):
				_sparkles.remove_at(i)
		queue_redraw()

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var card_bg: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.42) if is_claimed_pick else (CandyTheme.CREAM_ALT if is_opened else CandyTheme.WHITE)
		if is_hovered() and not is_opened:
			card_bg = CandyTheme.CREAM.lerp(box_color, 0.16)
		var card_bd: Color = Color("#C47A12") if is_claimed_pick else (CandyTheme.COCOA_SOFT if is_opened else CandyTheme.COCOA)
		draw_style_box(CandyTheme.make_panel_style(card_bg, card_bd, 3 if (is_claimed_pick or not is_opened) else 2, 18, 3 if not is_opened else 2, 0, 0), r)

		var font: Font = CandyTheme.get_font()
		var cx: float = size.x * 0.5
		var box_cy: float = size.y * 0.48
		var wiggle: float = sin(_t * 3.6) * 0.045 if not is_opened else 0.0
		var bob: float = sin(_t * 2.8) * 2.5 if not is_opened else 0.0

		# Soft warm halo behind claimed gift
		if is_claimed_pick:
			draw_circle(Vector2(cx, box_cy - 6.0), 46.0 + sin(_t * 5.0) * 3.0, Color(1.0, 0.88, 0.42, 0.36))

		# Draw gift box body
		draw_set_transform(Vector2(cx, box_cy + bob), wiggle, Vector2.ONE)
		var body_rect: Rect2 = Rect2(Vector2(-34.0, -14.0), Vector2(68.0, 52.0))
		var b_fill: Color = box_color if (not is_opened or is_claimed_pick) else box_color.lerp(CandyTheme.CREAM_DEEP, 0.45)
		draw_style_box(CandyTheme.make_panel_style(b_fill, CandyTheme.COCOA, 2, 10, 2, 0, 0), body_rect)
		# Vertical silk ribbon on box body
		draw_rect(Rect2(Vector2(-7.0, -12.0), Vector2(14.0, 48.0)), ribbon_color)
		draw_line(Vector2(-7.0, -12.0), Vector2(-7.0, 36.0), CandyTheme.COCOA, 1.5, true)
		draw_line(Vector2(7.0, -12.0), Vector2(7.0, 36.0), CandyTheme.COCOA, 1.5, true)

		# Popping lid offset & tilt
		var open_ease: float = 1.0 - pow(1.0 - _open_anim, 3.0)
		var lid_offset: Vector2 = Vector2(-12.0 * open_ease, -32.0 * open_ease)
		var lid_rot: float = -0.34 * open_ease
		draw_set_transform(Vector2(cx, box_cy + bob) + lid_offset, wiggle + lid_rot, Vector2.ONE)
		var lid_rect: Rect2 = Rect2(Vector2(-38.0, -28.0), Vector2(76.0, 18.0))
		draw_style_box(CandyTheme.make_panel_style(b_fill.lightened(0.08), CandyTheme.COCOA, 2, 7, 1, 0, 0), lid_rect)
		draw_rect(Rect2(Vector2(-8.0, -26.0), Vector2(16.0, 14.0)), ribbon_color)
		CandyTheme.draw_ribbon_bow(self, Vector2(0.0, -30.0), 12.0, ribbon_color, CandyTheme.COCOA)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Revealed reward emblem rising out of opened box
		if is_opened:
			var icon_c: Vector2 = Vector2(cx, box_cy - 18.0 - 16.0 * open_ease)
			_draw_reward_emblem(icon_c, icon_kind)

		# Text labels at bottom
		if is_opened:
			var tag_txt: String = "★ 已领取" if is_claimed_pick else "未选中"
			var tag_bg: Color = CandyTheme.STAR_YELLOW if is_claimed_pick else CandyTheme.CREAM_DEEP
			var tag_r: Rect2 = Rect2(Vector2(18.0, 10.0), Vector2(size.x - 36.0, 20.0))
			draw_style_box(CandyTheme.make_pill_style(tag_bg, card_bd, 1, 0, 0), tag_r)
			draw_string(font, Vector2(tag_r.position.x, tag_r.position.y + 14.5), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, 11, CandyTheme.COCOA_DARK)

			draw_string(font, Vector2(6.0, size.y - 36.0), reward_title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 12.0, 12, CandyTheme.COCOA_DARK)
			draw_string(font, Vector2(6.0, size.y - 16.0), reward_detail, HORIZONTAL_ALIGNMENT_CENTER, size.x - 12.0, 11, Color("#B46312") if is_claimed_pick else CandyTheme.COCOA_SOFT)
		else:
			var cap_r: Rect2 = Rect2(Vector2(18.0, size.y - 34.0), Vector2(size.x - 36.0, 24.0))
			draw_style_box(CandyTheme.make_pill_style(box_color.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 0, 0), cap_r)
			draw_string(font, Vector2(cap_r.position.x, cap_r.position.y + 16.5), "点我拆盒 ✦", HORIZONTAL_ALIGNMENT_CENTER, cap_r.size.x, 12, CandyTheme.COCOA_DARK)

		# Star sparkle burst particles
		for sp_v in _sparkles:
			var sp: Dictionary = sp_v as Dictionary
			var p: float = clampf(float(sp["age"]) / maxf(0.01, float(sp["max_age"])), 0.0, 1.0)
			var sc: float = (1.0 - p)
			var col: Color = sp["col"] as Color
			col.a = sc
			CandyTheme.draw_star_shape(self, sp["pos"] as Vector2, float(sp["r"]) * sc, float(sp["r"]) * 0.45 * sc, 4, col, CandyTheme.COCOA, 0.8, p * 4.0)

	func _draw_reward_emblem(c: Vector2, kind: String) -> void:
		CandyTheme.draw_outlined_circle(self, c, 21.0, CandyTheme.CREAM, CandyTheme.COCOA, 2.0)
		match kind:
			"pet":
				CandyTheme.draw_heart_shape(self, c + Vector2(0.0, 2.0), 12.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.6)
				CandyTheme.draw_star_shape(self, c + Vector2(10.0, -10.0), 6.0, 2.8, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.2)
			"decor":
				CandyTheme.draw_ribbon_bow(self, c, 10.5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA)
			"ticket":
				CandyTheme.draw_star_shape(self, c, 12.5, 5.8, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)
			_:
				CandyTheme.draw_outlined_circle(self, c, 11.5, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_star_shape(self, c, 5.5, 2.5, 4, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)


# ==============================================================================
# Interactive Drag-Wand Bunny Playroom Canvas
# ==============================================================================
class _BunnyPlayArena extends Control:
	signal happiness_changed(value: float)
	signal play_finished()

	var bunny_name: String = "小糖兔"
	var breed_id: String = "lop_cinnamoroll"
	var breed_pal: Dictionary = {}
	var happiness: float = 0.0
	var finished: bool = false

	var _t: float = 0.0
	var _wand_pos: Vector2 = Vector2(360.0, 96.0)
	var _wand_target: Vector2 = Vector2(360.0, 96.0)
	var _wand_prev: Vector2 = Vector2(360.0, 96.0)
	var _wand_dragging: bool = false
	var _wand_trail: Array[Vector2] = []

	var _bunny_x: float = 270.0
	var _bunny_jump_y: float = 0.0
	var _bunny_jump_vy: float = 0.0
	var _bunny_facing: float = 1.0
	var _bunny_happy_flash: float = 0.0
	var _swipe_cd: float = 0.0
	var _wave_accum: float = 0.0
	var _particles: Array = [] # [{pos, vel, kind, age, max_age}]

	func _init(p_name: String, p_breed: String, p_pal: Dictionary) -> void:
		bunny_name = p_name
		breed_id = p_breed
		breed_pal = p_pal
		custom_minimum_size = Vector2(536.0, 304.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _ready() -> void:
		_bunny_x = size.x * 0.5 if size.x > 40.0 else 268.0
		_wand_pos = Vector2(_bunny_x + 95.0, 88.0)
		_wand_target = _wand_pos
		_wand_prev = _wand_pos

	func _gui_input(event: InputEvent) -> void:
		if finished:
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_wand_dragging = mb.pressed
				if mb.pressed:
					_move_wand_to(mb.position, true)
				accept_event()
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			if _wand_dragging or (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				_move_wand_to(mm.position, false)
				accept_event()
		elif event is InputEventScreenTouch:
			var st: InputEventScreenTouch = event as InputEventScreenTouch
			_wand_dragging = st.pressed
			if st.pressed:
				_move_wand_to(st.position, true)
			accept_event()
		elif event is InputEventScreenDrag:
			var sd: InputEventScreenDrag = event as InputEventScreenDrag
			_move_wand_to(sd.position, false)
			accept_event()

	func _move_wand_to(pos: Vector2, is_tap: bool) -> void:
		var clamped: Vector2 = Vector2(clampf(pos.x, 36.0, maxf(60.0, size.x - 36.0)), clampf(pos.y, 34.0, maxf(80.0, size.y - 68.0)))
		var move_dist: float = clamped.distance_to(_wand_target)
		_wand_target = clamped
		if is_tap:
			_trigger_play_pulse(14.0, clamped)
		else:
			_wave_accum += move_dist
			if _wave_accum >= 52.0 and _swipe_cd <= 0.0:
				_wave_accum = 0.0
				_trigger_play_pulse(9.5, clamped)

	func _trigger_play_pulse(gain: float, fx_pos: Vector2) -> void:
		if finished:
			return
		_swipe_cd = 0.16
		_bunny_jump_vy = -290.0
		_bunny_happy_flash = 0.45
		happiness = clampf(happiness + gain, 0.0, 100.0)
		happiness_changed.emit(happiness)

		# Spawn pastel hearts & sparkles
		for i in range(4):
			_particles.append({
				"pos": Vector2(_bunny_x + randf_range(-28.0, 28.0), size.y - 110.0 + _bunny_jump_y),
				"vel": Vector2(randf_range(-42.0, 42.0), randf_range(-95.0, -45.0)),
				"kind": "heart" if (i % 2 == 0) else "star",
				"age": 0.0,
				"max_age": randf_range(0.55, 0.85),
			})
		_particles.append({
			"pos": fx_pos,
			"vel": Vector2(randf_range(-20.0, 20.0), randf_range(-50.0, -25.0)),
			"kind": "star",
			"age": 0.0,
			"max_age": 0.55,
		})

		var am: Node = get_node_or_null("/root/AudioManager")
		if am != null:
			if am.has_method("play_chime_pitch"):
				am.call("play_chime_pitch", clampi(int(happiness / 12.0) + 1, 1, 10))
			elif am.has_method("play_sfx"):
				am.call("play_sfx", "pop", true)

		if happiness >= 100.0 and not finished:
			finished = true
			_bunny_jump_vy = -360.0
			for j in range(16):
				var ang: float = float(j) / 16.0 * TAU
				_particles.append({
					"pos": Vector2(_bunny_x, size.y * 0.48),
					"vel": Vector2(cos(ang) * randf_range(60.0, 140.0), sin(ang) * randf_range(60.0, 140.0) - 55.0),
					"kind": "heart" if (j % 2 == 0) else "star",
					"age": 0.0,
					"max_age": randf_range(0.75, 1.15),
				})
			play_finished.emit()

	func _process(delta: float) -> void:
		if not visible:
			return
		_t += delta
		if _swipe_cd > 0.0:
			_swipe_cd = maxf(0.0, _swipe_cd - delta)
		if _bunny_happy_flash > 0.0:
			_bunny_happy_flash = maxf(0.0, _bunny_happy_flash - delta)

		# Smooth wand follow + silk ribbon trail
		_wand_prev = _wand_pos
		var idle_sway: Vector2 = Vector2(sin(_t * 2.2) * 18.0, cos(_t * 3.0) * 6.0) if (not _wand_dragging and not finished) else Vector2.ZERO
		_wand_pos = _wand_pos.lerp(_wand_target + idle_sway, minf(1.0, delta * 15.0))
		_wand_trail.append(_wand_pos)
		if _wand_trail.size() > 10:
			_wand_trail.remove_at(0)

		# Bunny eagerly chases wand horizontally & hops!
		var target_bx: float = clampf(_wand_pos.x, 76.0, maxf(100.0, size.x - 76.0))
		var dx: float = target_bx - _bunny_x
		if absf(dx) > 4.0:
			_bunny_facing = 1.0 if dx > 0.0 else -1.0
		_bunny_x = lerpf(_bunny_x, target_bx, minf(1.0, delta * 4.8))

		# Gravity arc for joyful leaps
		_bunny_jump_y += _bunny_jump_vy * delta
		_bunny_jump_vy += 860.0 * delta
		if _bunny_jump_y >= 0.0:
			_bunny_jump_y = 0.0
			_bunny_jump_vy = 0.0

		for i in range(_particles.size() - 1, -1, -1):
			var pt: Dictionary = _particles[i] as Dictionary
			pt["age"] = float(pt["age"]) + delta
			var v: Vector2 = pt["vel"] as Vector2
			v.y += 95.0 * delta
			pt["vel"] = v
			pt["pos"] = (pt["pos"] as Vector2) + v * delta
			if float(pt["age"]) >= float(pt["max_age"]):
				_particles.remove_at(i)

		queue_redraw()

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		# Cozy pastel playroom wall + vertical stripes
		draw_style_box(CandyTheme.make_panel_style(Color("#FFF5EA"), CandyTheme.COCOA, 3, 20, 2, 0, 0), r)
		var stripe_w: float = 36.0
		var x_cur: float = 12.0
		var idx: int = 0
		while x_cur < size.x - 16.0:
			if idx % 2 == 0:
				draw_rect(Rect2(Vector2(x_cur, 8.0), Vector2(minf(stripe_w, size.x - 12.0 - x_cur), size.y - 76.0)), Color(1.0, 0.90, 0.94, 0.45))
			x_cur += stripe_w
			idx += 1

		# Cozy wooden floor & oval pastel rug
		var floor_y: float = size.y - 74.0
		draw_rect(Rect2(Vector2(4.0, floor_y), Vector2(size.x - 8.0, 66.0)), Color("#EBD0B3"))
		draw_line(Vector2(4.0, floor_y), Vector2(size.x - 4.0, floor_y), CandyTheme.COCOA, 2.2, true)
		CandyTheme.draw_ellipse_filled(self, Vector2(size.x * 0.5, floor_y + 34.0), 175.0, 24.0, 0.0, CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.2), CandyTheme.COCOA, 2.0)
		CandyTheme.draw_ellipse_filled(self, Vector2(size.x * 0.5, floor_y + 34.0), 140.0, 16.0, 0.0, CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.3), CandyTheme.COCOA_SOFT, 1.2)

		# Playful wall bunting garland
		var garland_pts: PackedVector2Array = PackedVector2Array()
		for g_i in range(9):
			var gx: float = lerpf(24.0, size.x - 24.0, float(g_i) / 8.0)
			var gy: float = 18.0 + sin(float(g_i) / 8.0 * PI) * 16.0
			garland_pts.append(Vector2(gx, gy))
			if g_i > 0 and g_i < 8:
				var flag_col: Color = [CandyTheme.PINK, CandyTheme.MINT, CandyTheme.STAR_YELLOW, CandyTheme.LAVENDER][g_i % 4]
				var tri: PackedVector2Array = PackedVector2Array([
					Vector2(gx - 11.0, gy),
					Vector2(gx + 11.0, gy),
					Vector2(gx, gy + 16.0),
				])
				draw_colored_polygon(tri, flag_col)
				var tc: PackedVector2Array = PackedVector2Array(tri)
				tc.append(tri[0])
				draw_polyline(tc, CandyTheme.COCOA, 1.4, true)
		draw_polyline(garland_pts, CandyTheme.COCOA, 1.8, true)

		# Ground shadow beneath bunny (shrinks softly during jumps)
		var jump_ratio: float = clampf(-_bunny_jump_y / 120.0, 0.0, 1.0)
		var sh_rx: float = lerpf(44.0, 26.0, jump_ratio)
		CandyTheme.draw_ellipse_filled(self, Vector2(_bunny_x, floor_y + 26.0), sh_rx, 10.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)

		# Draw chubby interactive bunny (breed sprite -> lop_cinnamoroll.png -> CandyTheme vector bunny)
		var bunny_base: Vector2 = Vector2(_bunny_x, floor_y + 18.0 + _bunny_jump_y)
		var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/bunnies/%s.png" % breed_id)
		if tex == null:
			tex = CandyTheme.load_art_texture(DEFAULT_PLAY_ART)

		var stretch_x: float = 1.0 - jump_ratio * 0.09
		var stretch_y: float = 1.0 + jump_ratio * 0.12
		if tex != null:
			var spr_w: float = 114.0 * stretch_x
			var spr_h: float = 114.0 * stretch_y
			var draw_r: Rect2 = Rect2(Vector2(-spr_w * 0.5, -spr_h + 12.0), Vector2(spr_w, spr_h))
			draw_set_transform(bunny_base, sin(_t * 6.0) * 0.04 if _bunny_happy_flash > 0.0 else 0.0, Vector2(_bunny_facing, 1.0))
			draw_texture_rect(tex, draw_r, false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var fur: Color = breed_pal.get("fur", Color("#FFF7EE")) as Color
			var ear: Color = breed_pal.get("ear", CandyTheme.PINK_BRIGHT) as Color
			var blush: Color = breed_pal.get("blush", Color("#F9A6C0")) as Color
			var estyle: String = str(breed_pal.get("pattern", "lop"))
			var expr: String = "sparkle" if (finished or _bunny_happy_flash > 0.0) else "happy"
			CandyTheme.draw_cute_bunny(self, bunny_base + Vector2(0.0, -42.0), 1.25, fur, ear, blush, expr, CandyTheme.PINK, _t, true, estyle)

		# Draggable pastel star-ribbon feather wand!
		_draw_feather_wand()

		# Floating hearts & sparkles
		for pt_v in _particles:
			var pt: Dictionary = pt_v as Dictionary
			var p: float = clampf(float(pt["age"]) / maxf(0.01, float(pt["max_age"])), 0.0, 1.0)
			var a: float = 1.0 - p
			var pos: Vector2 = pt["pos"] as Vector2
			if str(pt["kind"]) == "heart":
				CandyTheme.draw_heart_shape(self, pos, 9.5 * (0.7 + 0.4 * a), Color(CandyTheme.PINK_DEEP.r, CandyTheme.PINK_DEEP.g, CandyTheme.PINK_DEEP.b, a), Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a), 1.4)
			else:
				CandyTheme.draw_star_shape(self, pos, 7.5 * a, 3.2 * a, 4, Color(CandyTheme.STAR_YELLOW.r, CandyTheme.STAR_YELLOW.g, CandyTheme.STAR_YELLOW.b, a), Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a), 1.0, p * 3.0)

		# Subtle instruction ribbon when happiness is still low
		if happiness < 12.0 and not finished:
			var font: Font = CandyTheme.get_font()
			var hint_r: Rect2 = Rect2(Vector2(size.x * 0.5 - 150.0, size.y - 30.0), Vector2(300.0, 22.0))
			draw_style_box(CandyTheme.make_pill_style(Color(1.0, 0.97, 0.91, 0.92), CandyTheme.COCOA, 2, 0, 0), hint_r)
			draw_string(font, Vector2(hint_r.position.x, hint_r.position.y + 15.5), "左右拖动星光羽毛逗兔棒，陪 %s 玩耍吧 ✦" % bunny_name, HORIZONTAL_ALIGNMENT_CENTER, hint_r.size.x, 12, CandyTheme.COCOA_DARK)

	func _draw_feather_wand() -> void:
		var tip: Vector2 = _wand_pos
		var handle_end: Vector2 = tip + Vector2(54.0, -48.0)
		# Trailing pastel silk ribbon
		if _wand_trail.size() >= 2:
			var rib_pts: PackedVector2Array = PackedVector2Array()
			for i in range(_wand_trail.size()):
				var frac: float = float(i) / float(maxi(1, _wand_trail.size() - 1))
				var pt: Vector2 = _wand_trail[i] + Vector2(sin(_t * 8.0 + float(i) * 0.6) * (1.0 - frac) * 10.0, (1.0 - frac) * 26.0)
				rib_pts.append(pt)
			draw_polyline(rib_pts, CandyTheme.PINK_BRIGHT, 5.0, true)
			draw_polyline(rib_pts, CandyTheme.COCOA, 1.4, true)

		# Wand stick (cocoa outline + cream candy-cane rod)
		draw_line(handle_end, tip, CandyTheme.COCOA_DARK, 7.2, true)
		draw_line(handle_end, tip, CandyTheme.CREAM, 3.6, true)

		# Fluffy pastel feathers dangling below star tip
		var sway: float = sin(_t * 6.5) * 0.25
		CandyTheme.draw_ellipse_filled(self, tip + Vector2(-8.0, 14.0), 5.0, 11.0, 0.32 + sway, CandyTheme.PINK, CandyTheme.COCOA, 1.6)
		CandyTheme.draw_ellipse_filled(self, tip + Vector2(8.0, 14.0), 5.0, 11.0, -0.32 + sway, CandyTheme.MINT, CandyTheme.COCOA, 1.6)
		CandyTheme.draw_ellipse_filled(self, tip + Vector2(0.0, 18.0), 4.5, 11.5, sway, CandyTheme.LAVENDER, CandyTheme.COCOA, 1.6)

		# Glowing golden star tip
		draw_circle(tip, 16.0, Color(1.0, 0.90, 0.45, 0.34))
		CandyTheme.draw_star_shape(self, tip, 13.0, 5.8, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.0, -PI * 0.5 + sin(_t * 4.0) * 0.15)
		draw_circle(tip + Vector2(-2.5, -2.5), 2.4, CandyTheme.WHITE)


# ==============================================================================
# Lifecycle & Public API
# ==============================================================================
func setup(juice_overlay_ref: Node = null) -> void:
	_juice_overlay = juice_overlay_ref


func _ready() -> void:
	theme = CandyTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.20, 0.14, 0.11, 0.56)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(596.0, 0.0)
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 22, 18))
	add_child(_card)

	_content_vb = VBoxContainer.new()
	_content_vb.add_theme_constant_override("separation", 12)
	_card.add_child(_content_vb)


func open_gift_box(bunny_uid: String = "") -> void:
	_mode = "gift"
	_bunny_uid = _resolve_bunny_uid(bunny_uid)
	_gift_claimed = false
	_gift_boxes.clear()
	_clear_content()

	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("roll_bunny_gift_choices"):
		_choices = gm.call("roll_bunny_gift_choices") as Array
	else:
		_choices = []

	var bname: String = _get_bunny_name(_bunny_uid)

	# Header
	var hdr: PanelContainer = PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PINK, CandyTheme.COCOA, 3, 14, 8))
	_content_vb.add_child(hdr)
	hdr.add_child(CandyTheme.make_label("★ %s 的神秘三选一礼盒" % bname, 20, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	_lbl_gift_status = CandyTheme.make_label(
		"%s 抱来 3 只系着丝带的神秘糖果礼盒，选 1 只拆开，或一口气全部开启吧！" % bname,
		14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER
	)
	_lbl_gift_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content_vb.add_child(_lbl_gift_status)

	# 3 Pastel Ribbon Gift Boxes
	var box_hb: HBoxContainer = HBoxContainer.new()
	box_hb.add_theme_constant_override("separation", 10)
	box_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_vb.add_child(box_hb)

	var box_palettes: Array = [
		[CandyTheme.PINK, CandyTheme.PINK_DEEP],
		[CandyTheme.MINT, Color("#56A888")],
		[CandyTheme.LAVENDER, CandyTheme.LAVENDER_DEEP],
	]

	for i in range(3):
		var cdict: Dictionary = (_choices[i] as Dictionary) if (i < _choices.size() and _choices[i] is Dictionary) else {
			"title": "甜蜜糖果礼盒",
			"icon": "gold",
			"rewards": [],
		}
		var pal_pair: Array = box_palettes[i % box_palettes.size()] as Array
		var detail_txt: String = _format_bundle_detail(cdict)
		var gcard: _GiftBoxCard = _GiftBoxCard.new(
			i,
			pal_pair[0] as Color,
			pal_pair[1] as Color,
			str(cdict.get("title", "神秘礼盒")),
			detail_txt,
			str(cdict.get("icon", "gold"))
		)
		var pick_i: int = i
		gcard.pressed.connect(func() -> void: _on_gift_box_picked(pick_i))
		box_hb.add_child(gcard)
		_gift_boxes.append(gcard)

	# Prominent Golden "开启全部 3 个 (双倍惊喜)" Button + Close button
	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_vb.add_child(btn_hb)

	_btn_claim_all = Button.new()
	_btn_claim_all.text = "★ 开启全部 3 个 (双倍惊喜)"
	_btn_claim_all.custom_minimum_size = Vector2(0.0, 48.0)
	_btn_claim_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(_btn_claim_all, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 16)
	_btn_claim_all.pressed.connect(_on_claim_all_gifts_pressed)
	btn_hb.add_child(_btn_claim_all)

	_btn_gift_close = Button.new()
	_btn_gift_close.text = "稍后再看"
	_btn_gift_close.custom_minimum_size = Vector2(130.0, 48.0)
	CandyTheme.style_button(_btn_gift_close, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 16, 3, 15)
	_btn_gift_close.pressed.connect(close_popup)
	btn_hb.add_child(_btn_gift_close)

	_animate_open()


func _on_gift_box_picked(idx: int) -> void:
	if _gift_claimed:
		return
	_gift_claimed = true
	var gm: Node = get_node_or_null("/root/GameManager")
	var granted: Array = []
	if gm != null and gm.has_method("claim_bunny_gift"):
		granted = gm.call("claim_bunny_gift", _choices, idx, false) as Array

	for i in range(_gift_boxes.size()):
		var box: _GiftBoxCard = _gift_boxes[i] as _GiftBoxCard
		box.reveal_box(i == idx)

	_finish_gift_ui(granted, false)


func _on_claim_all_gifts_pressed() -> void:
	if _gift_claimed:
		return
	_gift_claimed = true
	var gm: Node = get_node_or_null("/root/GameManager")
	var granted: Array = []
	if gm != null and gm.has_method("claim_bunny_gift"):
		granted = gm.call("claim_bunny_gift", _choices, 0, true) as Array

	for i in range(_gift_boxes.size()):
		var box: _GiftBoxCard = _gift_boxes[i] as _GiftBoxCard
		box.reveal_box(true)

	_finish_gift_ui(granted, true)


func _finish_gift_ui(granted: Array, all_opened: bool) -> void:
	if _btn_claim_all != null:
		_btn_claim_all.visible = false
	if _btn_gift_close != null:
		_btn_gift_close.text = "开心收下 ✓"
		_btn_gift_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		CandyTheme.style_button(_btn_gift_close, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 17)

	var summary: String = _summarize_granted_rewards(granted)
	if _lbl_gift_status != null:
		var prefix: String = "✦ 三盒齐开 · 双倍惊喜到手：" if all_opened else "✦ 礼盒开启成功！获得："
		_lbl_gift_status.text = "%s%s" % [prefix, summary if not summary.is_empty() else "满满甜蜜心意！"]

	if _juice_overlay != null and is_instance_valid(_juice_overlay) and _juice_overlay.has_method("spawn_burst"):
		_juice_overlay.call("spawn_burst", "star_candy", Vector2(360.0, 560.0), 8 if all_opened else 5)
		_juice_overlay.call("spawn_burst", "gold", Vector2(360.0, 560.0), 6 if all_opened else 4)


func open_bunny_play(bunny_uid: String = "") -> void:
	_mode = "play"
	_bunny_uid = _resolve_bunny_uid(bunny_uid)
	_play_completed = false
	_clear_content()

	var bname: String = _get_bunny_name(_bunny_uid)
	var breed_id: String = "lop_cinnamoroll"
	var pal: Dictionary = {}
	var gm: Node = get_node_or_null("/root/GameManager")
	var dr: Node = get_node_or_null("/root/DataRegistry")
	if gm != null and gm.bunnies.has(_bunny_uid):
		var bdict: Dictionary = gm.bunnies[_bunny_uid] as Dictionary
		breed_id = str(bdict.get("breed_id", "lop_cinnamoroll"))
		if dr != null and dr.has_method("get_breed_def"):
			pal = CandyTheme.get_breed_palette(dr.call("get_breed_def", breed_id) as Dictionary)

	# Header
	var hdr: PanelContainer = PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.MINT, CandyTheme.COCOA, 3, 14, 8))
	_content_vb.add_child(hdr)
	hdr.add_child(CandyTheme.make_label("♡ 和 %s 一起逗兔玩耍" % bname, 20, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	# Happiness Gauge Row
	var gauge_hb: HBoxContainer = HBoxContainer.new()
	gauge_hb.add_theme_constant_override("separation", 10)
	_content_vb.add_child(gauge_hb)

	_lbl_play_score = CandyTheme.make_label("♡ 开心度：0 / 100", 15, CandyTheme.COCOA_DARK)
	gauge_hb.add_child(_lbl_play_score)

	_play_bar = ProgressBar.new()
	_play_bar.min_value = 0.0
	_play_bar.max_value = 100.0
	_play_bar.value = 0.0
	_play_bar.show_percentage = false
	_play_bar.custom_minimum_size = Vector2(0.0, 20.0)
	_play_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge_hb.add_child(_play_bar)

	# Cozy Interactive Drag-Wand Playroom Canvas
	_play_arena = _BunnyPlayArena.new(bname, breed_id, pal)
	_play_arena.happiness_changed.connect(_on_play_happiness_changed)
	_play_arena.play_finished.connect(_on_play_finished)
	_content_vb.add_child(_play_arena)

	_lbl_play_status = CandyTheme.make_label(
		"挥动或点按羽毛星光棒，让 %s 开心跳跃即可收获大量亲密度与金币！" % bname,
		14, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER
	)
	_lbl_play_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content_vb.add_child(_lbl_play_status)

	_btn_play_close = Button.new()
	_btn_play_close.text = "先休息一下"
	_btn_play_close.custom_minimum_size = Vector2(0.0, 46.0)
	CandyTheme.style_button(_btn_play_close, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 16, 3, 15)
	_btn_play_close.pressed.connect(_on_play_close_pressed)
	_content_vb.add_child(_btn_play_close)

	_animate_open()


func _on_play_happiness_changed(val: float) -> void:
	if _play_bar != null:
		_play_bar.value = val
	if _lbl_play_score != null:
		_lbl_play_score.text = "♡ 开心度：%d / 100" % int(round(val))


func _on_play_finished() -> void:
	if _play_completed:
		return
	_play_completed = true
	var gm: Node = get_node_or_null("/root/GameManager")
	var granted: Array = []
	if gm != null and gm.has_method("complete_bunny_play"):
		granted = gm.call("complete_bunny_play", _bunny_uid, 1.0) as Array

	var summary: String = _summarize_granted_rewards(granted)
	if _lbl_play_status != null:
		_lbl_play_status.text = "★ 玩耍大成功！亲密度 +40  %s" % summary
		_lbl_play_status.add_theme_color_override("font_color", Color("#B46312"))

	if _btn_play_close != null:
		_btn_play_close.text = "太开心啦 · 收下奖励 ✓"
		CandyTheme.style_button(_btn_play_close, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 17)

	if _juice_overlay != null and is_instance_valid(_juice_overlay) and _juice_overlay.has_method("spawn_burst"):
		_juice_overlay.call("spawn_burst", "sweetness", Vector2(360.0, 560.0), 7)
		_juice_overlay.call("spawn_burst", "gold", Vector2(360.0, 560.0), 6)


func _on_play_close_pressed() -> void:
	# If player played partially (>= 25%) and exits early, still kindly award proportional rewards!
	if not _play_completed and _play_arena != null and _play_arena.happiness >= 25.0:
		_play_completed = true
		var gm: Node = get_node_or_null("/root/GameManager")
		if gm != null and gm.has_method("complete_bunny_play"):
			gm.call("complete_bunny_play", _bunny_uid, _play_arena.happiness / 100.0)
	close_popup()


func close_popup() -> void:
	if not visible:
		return
	CandyTheme.play_sfx("pop_close")
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_card.pivot_offset = _card.size * 0.5
	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.tween_property(_card, "scale", Vector2(0.90, 0.90), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_open_tween.tween_property(_card, "modulate:a", 0.0, 0.14)
	_open_tween.tween_property(_backdrop, "modulate:a", 0.0, 0.14)
	_open_tween.set_parallel(false)
	_open_tween.tween_callback(func() -> void:
		visible = false
		_card.scale = Vector2.ONE
		_card.modulate.a = 1.0
		_backdrop.modulate.a = 1.0
		popup_closed.emit()
	)


func _animate_open() -> void:
	visible = true
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	CandyTheme.play_sfx("pop_open")
	_backdrop.modulate.a = 0.0
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.86, 0.86)
	call_deferred("_sync_card_pivot")
	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.tween_property(_backdrop, "modulate:a", 1.0, 0.18)
	_open_tween.tween_property(_card, "modulate:a", 1.0, 0.18)
	_open_tween.tween_property(_card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _sync_card_pivot() -> void:
	if _card != null and is_instance_valid(_card):
		_card.pivot_offset = _card.size * 0.5


func _clear_content() -> void:
	if _content_vb == null:
		return
	for c in _content_vb.get_children():
		c.queue_free()


func _resolve_bunny_uid(uid: String) -> String:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null:
		return uid
	if not uid.is_empty() and gm.bunnies.has(uid):
		return uid
	if not gm.bunnies.is_empty():
		return str(gm.bunnies.keys()[0])
	return ""


func _get_bunny_name(uid: String) -> String:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null and gm.bunnies.has(uid):
		return str((gm.bunnies[uid] as Dictionary).get("name", "奶霜糖糖"))
	return "奶霜糖糖"


func _format_bundle_detail(bundle: Dictionary) -> String:
	var rw_v: Variant = bundle.get("rewards", [])
	if not (rw_v is Array):
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for spec_v in (rw_v as Array):
		if not (spec_v is Dictionary):
			continue
		var s: Dictionary = spec_v as Dictionary
		match str(s.get("type", "")):
			"gold_hours":
				parts.append("离线金币")
			"star_candy":
				parts.append("星星糖+%d" % int(s.get("amount", 0)))
			"decor_points":
				parts.append("装饰+%d" % int(s.get("amount", 0)))
			"sweetness":
				parts.append("甜蜜+%d" % int(s.get("amount", 0)))
			"divination_ticket":
				parts.append("占卜券+%d" % int(s.get("amount", 0)))
			"pet":
				parts.append("限定小伙伴!")
	return " · ".join(parts)


func _summarize_granted_rewards(granted: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for rw_v in granted:
		if not (rw_v is Dictionary):
			continue
		var rw: Dictionary = rw_v as Dictionary
		var lbl: String = str(rw.get("label", ""))
		if not lbl.is_empty():
			parts.append(lbl)
			continue
		var rtype: String = str(rw.get("type", ""))
		var amt: Variant = rw.get("amount", 0)
		match rtype:
			"gold", "gold_hours":
				parts.append("金币+%s" % CandyTheme.format_big(amt))
			"star_candy":
				parts.append("星星糖+%d" % int(amt))
			"sweetness":
				parts.append("甜蜜值+%s" % CandyTheme.format_big(amt))
			"decor_points":
				parts.append("装饰点+%d" % int(amt))
			"divination_ticket":
				parts.append("占卜券+%d" % int(amt))
	return "  ".join(parts)
