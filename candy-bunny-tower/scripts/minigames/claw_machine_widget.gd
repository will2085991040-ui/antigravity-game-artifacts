class_name ClawMachineWidget
extends VBoxContainer

## Playable Pastel Arcade Candy Claw Machine (糖果抓娃娃机) matching Cats & Soup's UI_Crane.
## Features 15 colorful candy capsules, hold-to-slide trolley, telescoping animated pincers,
## prize chute celebration burst, refill button, and Red Panda auto-claw helper unlock.

signal reward_earned()

const CAPSULE_SPECS: Dictionary = {
	"decor_points": {
		"name": "粉粉装饰胶囊",
		"reward_kind": "decor",
		"color": Color("#F9B8CE"),
		"accent": Color("#FFF5F8"),
		"sparkly": false,
		"emblem": "heart",
	},
	"gold": {
		"name": "暖黄金币胶囊",
		"reward_kind": "gold",
		"color": Color("#FFE28A"),
		"accent": Color("#FFFBEF"),
		"sparkly": false,
		"emblem": "coin",
	},
	"sweetness": {
		"name": "薄荷甜蜜胶囊",
		"reward_kind": "sweetness",
		"color": Color("#A8E6CF"),
		"accent": Color("#EEFCF6"),
		"sparkly": false,
		"emblem": "drop",
	},
	"star_candy": {
		"name": "星紫糖果胶囊",
		"reward_kind": "star_candy",
		"color": Color("#D8C8F2"),
		"accent": Color("#F6F1FF"),
		"sparkly": false,
		"emblem": "star",
	},
	"furniture_rare": {
		"name": "闪耀珍藏金球",
		"reward_kind": "epic",
		"color": Color("#F8C95A"),
		"accent": Color("#FFF6CC"),
		"sparkly": true,
		"emblem": "crown",
	},
}

var _canvas: ClawCabinetCanvas = null
var _lbl_attempts: Label = null
var _btn_refill: Button = null
var _btn_redpanda: Button = null
var _btn_left: Button = null
var _btn_right: Button = null
var _btn_drop: Button = null
var _lbl_status: Label = null


class _RedPandaBadge extends Control:
	var unlocked: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(26.0, 26.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var fur: Color = Color("#D97A4A") if unlocked else Color("#C99E85")
		# Cute cocoa-outlined Red Panda face
		CandyTheme.draw_outlined_circle(self, c + Vector2(-7.0, -6.5), 4.2, CandyTheme.CREAM, CandyTheme.COCOA, 1.5)
		CandyTheme.draw_outlined_circle(self, c + Vector2(7.0, -6.5), 4.2, CandyTheme.CREAM, CandyTheme.COCOA, 1.5)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 1.0), 9.5, 8.0, 0.0, fur, CandyTheme.COCOA, 1.8)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(-4.0, 2.5), 3.6, 2.5, 0.0, CandyTheme.CREAM, Color.TRANSPARENT, 0.0)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(4.0, 2.5), 3.6, 2.5, 0.0, CandyTheme.CREAM, Color.TRANSPARENT, 0.0)
		draw_circle(c + Vector2(-3.4, -0.5), 1.4, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(3.4, -0.5), 1.4, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(0.0, 2.2), 1.6, CandyTheme.COCOA_DARK)


class ClawCabinetCanvas extends Control:
	signal prize_delivered(capsule_kind: String, reward_kind: String, capsule_name: String)
	signal state_changed(is_busy: bool, hint_text: String)

	enum State {
		IDLE,
		DROPPING,
		GRABBING,
		LIFTING,
		CARRYING,
		RELEASING,
		RETURNING,
	}

	var state: int = State.IDLE
	var move_dir: float = 0.0 # -1 left, 0 stop, +1 right
	var trolley_u: float = 0.58 # 0.0 = chute center, 0.24..0.95 = bin area
	var claw_drop_t: float = 0.0 # 0.0 = top rail, 1.0 = bottom target
	var claw_open: float = 0.35 # 0.0 = tightly closed, 1.0 = wide open
	var sway_angle: float = 0.0
	var sway_vel: float = 0.0

	var capsules: Array = [] # 15 capsule dicts
	var grabbed_idx: int = -1
	var _grab_target_y: float = 0.72
	var _state_timer: float = 0.0
	var _falling_capsule: Dictionary = {}
	var _particles: Array = []
	var _banner_text: String = ""
	var _banner_sub: String = ""
	var _banner_col: Color = CandyTheme.STAR_YELLOW
	var _banner_timer: float = 0.0
	var _t: float = 0.0
	var _pointer_dragging: bool = false
	var _redpanda_unlocked: bool = false

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(0.0, 430.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_populate_capsules()

	func set_redpanda_unlocked(val: bool) -> void:
		_redpanda_unlocked = val
		queue_redraw()

	func show_reward_banner(title_txt: String, sub_txt: String, col: Color) -> void:
		_banner_text = title_txt
		_banner_sub = sub_txt
		_banner_col = col
		_banner_timer = 2.6
		queue_redraw()

	func stop_activity() -> void:
		move_dir = 0.0
		_pointer_dragging = false
		if state != State.IDLE:
			# Safely restore grabbed capsule if user leaves mid-grab
			if grabbed_idx >= 0 and grabbed_idx < capsules.size():
				(capsules[grabbed_idx] as Dictionary)["grabbed"] = false
			grabbed_idx = -1
			_falling_capsule.clear()
			state = State.IDLE
			claw_drop_t = 0.0
			claw_open = 0.35
			state_changed.emit(false, "按住左右键移动抓手，对准心仪胶囊按下爪抓取！")
		queue_redraw()

	func is_busy() -> bool:
		return state != State.IDLE

	func start_drop() -> bool:
		if state != State.IDLE:
			return false
		state = State.DROPPING
		_state_timer = 0.0
		grabbed_idx = -1
		claw_drop_t = 0.0
		_grab_target_y = _compute_target_drop_ratio()
		state_changed.emit(true, "爪子稳稳下降中...")
		queue_redraw()
		return true

	func _populate_capsules() -> void:
		capsules.clear()
		var kind_pool: Array[String] = [
			"decor_points", "decor_points", "decor_points", "decor_points",
			"gold", "gold", "gold",
			"sweetness", "sweetness", "sweetness",
			"star_candy", "star_candy", "star_candy",
			"furniture_rare", "furniture_rare",
		]
		kind_pool.shuffle()

		# 3 neat staggered rows totaling 15 capsules (normalized x in bin [0.30..0.93], y in [0.64..0.85])
		var slot_coords: Array[Vector2] = [
			# Bottom row (6)
			Vector2(0.32, 0.84), Vector2(0.44, 0.85), Vector2(0.56, 0.84),
			Vector2(0.68, 0.85), Vector2(0.80, 0.84), Vector2(0.91, 0.85),
			# Middle row (5)
			Vector2(0.38, 0.74), Vector2(0.50, 0.75), Vector2(0.62, 0.74),
			Vector2(0.74, 0.75), Vector2(0.86, 0.74),
			# Top row (4)
			Vector2(0.44, 0.64), Vector2(0.56, 0.65), Vector2(0.68, 0.64),
			Vector2(0.80, 0.65),
		]
		for i in range(15):
			var k: String = kind_pool[i]
			var sp: Vector2 = slot_coords[i]
			capsules.append({
				"slot_idx": i,
				"kind": k,
				"home_u": sp.x + randf_range(-0.012, 0.012),
				"home_v": sp.y + randf_range(-0.008, 0.008),
				"u": sp.x,
				"v": sp.y,
				"rot": randf_range(-0.28, 0.28),
				"grabbed": false,
				"pop_in": 1.0,
			})

	func _respawn_capsule_slot(idx: int) -> void:
		if idx < 0 or idx >= capsules.size():
			return
		var weighted_kinds: Array[String] = [
			"decor_points", "decor_points", "decor_points",
			"gold", "gold", "gold",
			"sweetness", "sweetness", "sweetness",
			"star_candy", "star_candy", "star_candy",
			"furniture_rare", "furniture_rare",
		]
		var new_kind: String = weighted_kinds[randi() % weighted_kinds.size()]
		var cap: Dictionary = capsules[idx] as Dictionary
		cap["kind"] = new_kind
		cap["u"] = float(cap["home_u"])
		cap["v"] = float(cap["home_v"])
		cap["rot"] = randf_range(-0.26, 0.26)
		cap["grabbed"] = false
		cap["pop_in"] = 0.01

	func _get_glass_rect() -> Rect2:
		var pad_x: float = 20.0
		var top_y: float = 54.0
		var bot_y: float = maxf(top_y + 200.0, size.y - 34.0)
		return Rect2(Vector2(pad_x, top_y), Vector2(maxf(200.0, size.x - pad_x * 2.0), bot_y - top_y))

	func _u_to_x(u: float, glass: Rect2) -> float:
		return glass.position.x + clampf(u, 0.06, 0.95) * glass.size.x

	func _v_to_y(v: float, glass: Rect2) -> float:
		return glass.position.y + clampf(v, 0.12, 0.96) * glass.size.y

	func _compute_target_drop_ratio() -> float:
		var best_v: float = 0.80
		var best_dist: float = 999.0
		for c_v in capsules:
			var c: Dictionary = c_v as Dictionary
			if bool(c.get("grabbed", false)):
				continue
			var du: float = absf(float(c["u"]) - trolley_u)
			if du < 0.095:
				var cv: float = float(c["v"])
				if cv < best_v or du < best_dist * 0.6:
					best_v = minf(best_v, cv)
					best_dist = du
		return clampf(best_v - 0.03, 0.56, 0.84)

	func _find_best_capsule_under_claw() -> int:
		var best_idx: int = -1
		var best_score: float = 999.0
		for i in range(capsules.size()):
			var c: Dictionary = capsules[i] as Dictionary
			if bool(c.get("grabbed", false)):
				continue
			var du: float = absf(float(c["u"]) - trolley_u)
			# Prefer capsules directly under claw, prioritizing top-most layers
			var score: float = du * 2.6 + (float(c["v"]) - 0.60) * 0.45
			if du <= 0.13 and score < best_score:
				best_score = score
				best_idx = i
		# Generous cozy fallback: grab nearest capsule within wider tolerance
		if best_idx < 0:
			var min_du: float = 999.0
			for i in range(capsules.size()):
				var c2: Dictionary = capsules[i] as Dictionary
				if bool(c2.get("grabbed", false)):
					continue
				var du2: float = absf(float(c2["u"]) - trolley_u)
				if du2 < min_du:
					min_du = du2
					best_idx = i
		return best_idx

	func _spawn_confetti(origin: Vector2, base_col: Color) -> void:
		var cols: Array[Color] = [base_col, CandyTheme.STAR_YELLOW, CandyTheme.PINK_BRIGHT, CandyTheme.MINT_DARK, CandyTheme.WHITE]
		for _i in range(22):
			var ang: float = randf() * TAU
			var spd: float = randf_range(75.0, 210.0)
			_particles.append({
				"pos": origin,
				"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 65.0),
				"col": cols[randi() % cols.size()],
				"r": randf_range(3.5, 7.0),
				"star": randf() < 0.45,
				"life": randf_range(0.55, 1.05),
				"max_life": 1.05,
			})

	func _gui_input(event: InputEvent) -> void:
		if state != State.IDLE:
			return
		var glass: Rect2 = _get_glass_rect()
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_pointer_dragging = mb.pressed
				if mb.pressed and glass.has_point(mb.position):
					var nu: float = (mb.position.x - glass.position.x) / maxf(1.0, glass.size.x)
					trolley_u = clampf(nu, 0.27, 0.93)
					queue_redraw()
		elif event is InputEventMouseMotion and _pointer_dragging:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var nu2: float = (mm.position.x - glass.position.x) / maxf(1.0, glass.size.x)
			var prev_u: float = trolley_u
			trolley_u = clampf(nu2, 0.27, 0.93)
			sway_vel += clampf((prev_u - trolley_u) * 18.0, -2.5, 2.5)
			queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dt: float = minf(delta, 0.05)
		_t += dt

		if _banner_timer > 0.0:
			_banner_timer = maxf(0.0, _banner_timer - dt)

		for c_v in capsules:
			var c: Dictionary = c_v as Dictionary
			var pi: float = float(c.get("pop_in", 1.0))
			if pi < 1.0:
				c["pop_in"] = minf(1.0, pi + dt * 3.8)

		# Spring pendulum sway physics on claw head
		var spring_acc: float = -26.0 * sway_angle - 6.5 * sway_vel
		sway_vel += spring_acc * dt
		sway_angle = clampf(sway_angle + sway_vel * dt, -0.35, 0.35)

		match state:
			State.IDLE:
				var eff_dir: float = move_dir
				if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
					eff_dir = -1.0
				elif Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
					eff_dir = 1.0
				if absf(eff_dir) > 0.01:
					var old_u: float = trolley_u
					trolley_u = clampf(trolley_u + eff_dir * dt * 0.58, 0.27, 0.93)
					sway_vel += (old_u - trolley_u) * 28.0
				claw_open = lerpf(claw_open, 0.35, minf(1.0, dt * 8.0))
				claw_drop_t = lerpf(claw_drop_t, 0.0, minf(1.0, dt * 8.0))

			State.DROPPING:
				_state_timer += dt
				var p: float = clampf(_state_timer / 0.62, 0.0, 1.0)
				var eased: float = p * p * (3.0 - 2.0 * p)
				claw_drop_t = lerpf(0.0, _grab_target_y, eased)
				claw_open = lerpf(0.35, 1.0, minf(1.0, p * 2.2))
				if p >= 1.0:
					state = State.GRABBING
					_state_timer = 0.0
					grabbed_idx = _find_best_capsule_under_claw()
					if grabbed_idx >= 0:
						(capsules[grabbed_idx] as Dictionary)["grabbed"] = true
					CandyTheme.play_sfx("claw_grab")
					state_changed.emit(true, "咔哒！牢牢夹住糖果胶囊啦！")

			State.GRABBING:
				_state_timer += dt
				var p2: float = clampf(_state_timer / 0.30, 0.0, 1.0)
				claw_open = lerpf(1.0, 0.12, p2)
				if grabbed_idx >= 0:
					var cap: Dictionary = capsules[grabbed_idx] as Dictionary
					cap["u"] = lerpf(float(cap["u"]), trolley_u, minf(1.0, dt * 14.0))
					cap["v"] = lerpf(float(cap["v"]), claw_drop_t + 0.06, minf(1.0, dt * 14.0))
				if p2 >= 1.0:
					state = State.LIFTING
					_state_timer = 0.0

			State.LIFTING:
				_state_timer += dt
				var p3: float = clampf(_state_timer / 0.62, 0.0, 1.0)
				var eased3: float = 1.0 - pow(1.0 - p3, 2.0)
				claw_drop_t = lerpf(_grab_target_y, 0.0, eased3)
				if grabbed_idx >= 0:
					var cap3: Dictionary = capsules[grabbed_idx] as Dictionary
					cap3["u"] = trolley_u + sin(sway_angle) * 0.035
					cap3["v"] = maxf(0.24, claw_drop_t + 0.06)
				if p3 >= 1.0:
					state = State.CARRYING
					_state_timer = 0.0
					state_changed.emit(true, "运往左侧取物口中...")

			State.CARRYING:
				var chute_u: float = 0.125
				var prev_u: float = trolley_u
				trolley_u = move_toward(trolley_u, chute_u, dt * 0.65)
				sway_vel += (prev_u - trolley_u) * 16.0
				if grabbed_idx >= 0:
					var cap4: Dictionary = capsules[grabbed_idx] as Dictionary
					cap4["u"] = trolley_u + sin(sway_angle) * 0.03
					cap4["v"] = 0.25
				if absf(trolley_u - chute_u) <= 0.005:
					state = State.RELEASING
					_state_timer = 0.0
					if grabbed_idx >= 0:
						var won_cap: Dictionary = (capsules[grabbed_idx] as Dictionary).duplicate(true)
						_falling_capsule = {
							"kind": str(won_cap["kind"]),
							"u": chute_u,
							"v": 0.26,
							"vy": 0.18,
							"slot_idx": grabbed_idx,
						}
						grabbed_idx = -1
					CandyTheme.play_sfx("pop")

			State.RELEASING:
				_state_timer += dt
				claw_open = lerpf(claw_open, 1.0, minf(1.0, dt * 12.0))
				if not _falling_capsule.is_empty():
					var vy: float = float(_falling_capsule["vy"]) + 2.4 * dt
					_falling_capsule["vy"] = vy
					_falling_capsule["v"] = float(_falling_capsule["v"]) + vy * dt
					if float(_falling_capsule["v"]) >= 0.84:
						var kind_key: String = str(_falling_capsule["kind"])
						var slot_to_fill: int = int(_falling_capsule["slot_idx"])
						var spec: Dictionary = CAPSULE_SPECS.get(kind_key, CAPSULE_SPECS["decor_points"]) as Dictionary
						var glass: Rect2 = _get_glass_rect()
						var burst_pos: Vector2 = Vector2(_u_to_x(0.125, glass), _v_to_y(0.82, glass))
						_spawn_confetti(burst_pos, spec["color"] as Color)
						_falling_capsule.clear()
						_respawn_capsule_slot(slot_to_fill)
						prize_delivered.emit(kind_key, str(spec["reward_kind"]), str(spec["name"]))
						state = State.RETURNING
						_state_timer = 0.0
				elif _state_timer > 0.45:
					state = State.RETURNING
					_state_timer = 0.0

			State.RETURNING:
				trolley_u = move_toward(trolley_u, 0.56, dt * 0.85)
				claw_open = lerpf(claw_open, 0.35, minf(1.0, dt * 8.0))
				if absf(trolley_u - 0.56) <= 0.008:
					state = State.IDLE
					state_changed.emit(false, "按住左右键移动抓手，对准心仪胶囊按下爪抓取！")

		# Update celebratory particles
		for i in range(_particles.size() - 1, -1, -1):
			var pt: Dictionary = _particles[i] as Dictionary
			var vel: Vector2 = pt["vel"] as Vector2
			vel.y += 320.0 * dt
			pt["vel"] = vel
			pt["pos"] = (pt["pos"] as Vector2) + vel * dt
			pt["life"] = float(pt["life"]) - dt
			if float(pt["life"]) <= 0.0:
				_particles.remove_at(i)

		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var glass: Rect2 = _get_glass_rect()
		var font: Font = CandyTheme.get_font()

		# 1) Outer Pastel Arcade Cabinet Body
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.22), CandyTheme.COCOA, 4, 24, 5, 0, 0), Rect2(Vector2(2.0, 12.0), Vector2(w - 4.0, h - 14.0)))

		# Top Marquee Header Sign with warm glowing marquee bulbs
		var marquee: Rect2 = Rect2(Vector2(22.0, 6.0), Vector2(w - 44.0, 40.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 3, 18, 2, 0, 0), marquee)
		var bulb_count: int = 11
		for b_i in range(bulb_count):
			var bx: float = lerpf(marquee.position.x + 18.0, marquee.end.x - 18.0, float(b_i) / float(bulb_count - 1))
			var pulse: bool = ((int(_t * 3.5) + b_i) % 2 == 0)
			var bcol: Color = CandyTheme.STAR_YELLOW if pulse else CandyTheme.PINK_BRIGHT
			CandyTheme.draw_outlined_circle(self, Vector2(bx, marquee.position.y + 8.0), 3.6, bcol, CandyTheme.COCOA, 1.3)
		draw_string(font, Vector2(marquee.position.x, marquee.position.y + 30.0), "糖果抓娃娃机  ·  CANDY CRANE", HORIZONTAL_ALIGNMENT_CENTER, marquee.size.x, 15, CandyTheme.COCOA_DARK)

		# 2) Glass Display Interior with pastel sky-cream vertical stripes
		draw_style_box(CandyTheme.make_panel_style(Color("#EEF8FC"), CandyTheme.COCOA, 3, 16, 0, 0, 0), glass)
		var stripe_w: float = 34.0
		var sx: float = glass.position.x + 4.0
		var s_idx: int = 0
		while sx < glass.end.x - 6.0:
			if s_idx % 2 == 1:
				var sw: float = minf(stripe_w, glass.end.x - 4.0 - sx)
				draw_rect(Rect2(Vector2(sx, glass.position.y + 4.0), Vector2(sw, glass.size.y - 8.0)), Color(1.0, 0.96, 0.92, 0.55))
			sx += stripe_w
			s_idx += 1

		# Subtle floating cloud wall motifs inside cabinet backwall
		CandyTheme.draw_cloud_icon(self, Vector2(glass.position.x + glass.size.x * 0.36, glass.position.y + 82.0), 18.0, Color(1.0, 1.0, 1.0, 0.72))
		CandyTheme.draw_cloud_icon(self, Vector2(glass.position.x + glass.size.x * 0.76, glass.position.y + 66.0), 15.0, Color(1.0, 1.0, 1.0, 0.72))

		# 3) Left Prize Chute Compartment & Bin Divider Wall
		var divider_x: float = glass.position.x + glass.size.x * 0.235
		var bin_floor_y: float = glass.end.y - 16.0
		var chute_wall_top: float = glass.position.y + glass.size.y * 0.54
		# Cozy warm caramel-framed acrylic prize chute
		var chute_rect: Rect2 = Rect2(Vector2(glass.position.x + 8.0, chute_wall_top + 10.0), Vector2(divider_x - glass.position.x - 14.0, bin_floor_y - chute_wall_top - 10.0))
		draw_style_box(CandyTheme.make_panel_style(Color("#C99A72"), CandyTheme.COCOA, 3, 12, 0, 0, 0), chute_rect)
		draw_style_box(CandyTheme.make_panel_style(Color("#8E6548"), Color("#6D4C3D"), 2, 9, 0, 0, 0), chute_rect.grow(-5.0))
		draw_line(Vector2(chute_rect.position.x + 10.0, chute_rect.position.y + 12.0), Vector2(chute_rect.position.x + 10.0, chute_rect.end.y - 12.0), Color(1.0, 0.96, 0.90, 0.35), 3.0, true)
		# Mint cushioned rim around chute opening
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 2, 8, 0, 0, 0), Rect2(Vector2(glass.position.x + 6.0, chute_wall_top), Vector2(divider_x - glass.position.x - 6.0, 16.0)))
		draw_string(font, Vector2(chute_rect.position.x, chute_rect.get_center().y + 5.0), "取物口", HORIZONTAL_ALIGNMENT_CENTER, chute_rect.size.x, 14, CandyTheme.CREAM)

		# Bin cushioned cream platform floor
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 10, 0, 0, 0), Rect2(Vector2(divider_x, bin_floor_y - 14.0), Vector2(glass.end.x - divider_x - 6.0, 26.0)))
		# Transparent glass divider post
		draw_style_box(CandyTheme.make_panel_style(Color(1.0, 1.0, 1.0, 0.75), CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(Vector2(divider_x - 4.0, chute_wall_top), Vector2(10.0, bin_floor_y - chute_wall_top + 8.0)))

		# 4) Aiming dashed drop guide line when IDLE
		var rail_y: float = glass.position.y + 22.0
		var trolley_x: float = _u_to_x(trolley_u, glass)
		if state == State.IDLE:
			var gy: float = rail_y + 54.0
			while gy < bin_floor_y - 24.0:
				draw_line(Vector2(trolley_x, gy), Vector2(trolley_x, minf(gy + 8.0, bin_floor_y - 24.0)), Color(CandyTheme.PINK_DEEP.r, CandyTheme.PINK_DEEP.g, CandyTheme.PINK_DEEP.b, 0.45), 2.2, true)
				gy += 15.0

		# 5) Draw Capsules in the bin (back-to-front by row, skipping grabbed capsule for top pass)
		for i in range(capsules.size() - 1, -1, -1):
			if i == grabbed_idx:
				continue
			var cap: Dictionary = capsules[i] as Dictionary
			var cx: float = _u_to_x(float(cap["u"]), glass)
			var cy: float = _v_to_y(float(cap["v"]), glass)
			var sc: float = float(cap.get("pop_in", 1.0))
			_draw_candy_capsule(Vector2(cx, cy), 22.5 * sc, str(cap["kind"]), float(cap["rot"]))

		# Draw falling prize capsule inside chute if releasing
		if not _falling_capsule.is_empty():
			var fx: float = _u_to_x(float(_falling_capsule["u"]), glass)
			var fy: float = _v_to_y(float(_falling_capsule["v"]), glass)
			_draw_candy_capsule(Vector2(fx, fy), 22.5, str(_falling_capsule["kind"]), _t * 6.0)

		# 6) Overhead Rail, Trolley, Telescoping Cable & Articulated Metal Claw
		draw_rect(Rect2(Vector2(glass.position.x + 8.0, rail_y - 5.0), Vector2(glass.size.x - 16.0, 10.0)), CandyTheme.CARAMEL)
		draw_rect(Rect2(Vector2(glass.position.x + 8.0, rail_y - 5.0), Vector2(glass.size.x - 16.0, 10.0)), CandyTheme.COCOA, false, 2.2)

		var min_claw_y: float = rail_y + 44.0
		var max_claw_y: float = glass.position.y + glass.size.y * 0.86
		var claw_y: float = lerpf(min_claw_y, max_claw_y, claw_drop_t)
		var claw_head: Vector2 = Vector2(trolley_x + sin(sway_angle) * 14.0, claw_y)

		# Telescoping steel cable & brass rod
		draw_line(Vector2(trolley_x, rail_y + 8.0), claw_head - Vector2(0.0, 12.0), CandyTheme.COCOA_DARK, 4.6, true)
		draw_line(Vector2(trolley_x, rail_y + 8.0), claw_head - Vector2(0.0, 12.0), Color("#DCE6EC"), 2.0, true)

		# Sliding Trolley Box
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2, 8, 1, 0, 0), Rect2(Vector2(trolley_x - 22.0, rail_y - 12.0), Vector2(44.0, 22.0)))
		CandyTheme.draw_outlined_circle(self, Vector2(trolley_x - 11.0, rail_y - 2.0), 4.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)
		CandyTheme.draw_outlined_circle(self, Vector2(trolley_x + 11.0, rail_y - 2.0), 4.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)

		# Draw grabbed capsule nested right inside prongs
		if grabbed_idx >= 0 and grabbed_idx < capsules.size():
			var gcap: Dictionary = capsules[grabbed_idx] as Dictionary
			_draw_candy_capsule(claw_head + Vector2(0.0, 22.0), 22.5, str(gcap["kind"]), sway_angle)

		# Articulated Curved Pincer Prongs
		var spread: float = lerpf(11.0, 27.0, claw_open)
		var tip_spread: float = lerpf(6.0, 21.0, claw_open)
		var left_pts: PackedVector2Array = PackedVector2Array([
			claw_head + Vector2(-4.0, 0.0),
			claw_head + Vector2(-spread, 15.0),
			claw_head + Vector2(-tip_spread, 34.0),
		])
		var right_pts: PackedVector2Array = PackedVector2Array([
			claw_head + Vector2(4.0, 0.0),
			claw_head + Vector2(spread, 15.0),
			claw_head + Vector2(tip_spread, 34.0),
		])
		draw_polyline(left_pts, CandyTheme.COCOA_DARK, 7.6, true)
		draw_polyline(left_pts, Color("#E5EDF2"), 3.4, true)
		draw_polyline(right_pts, CandyTheme.COCOA_DARK, 7.6, true)
		draw_polyline(right_pts, Color("#E5EDF2"), 3.4, true)
		# Cute rubber pink paw-pads on claw tips
		CandyTheme.draw_outlined_circle(self, left_pts[2], 4.2, CandyTheme.PINK_DEEP, CandyTheme.COCOA_DARK, 1.6)
		CandyTheme.draw_outlined_circle(self, right_pts[2], 4.2, CandyTheme.PINK_DEEP, CandyTheme.COCOA_DARK, 1.6)
		# Claw mechanical dome hub
		CandyTheme.draw_outlined_circle(self, claw_head, 11.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.4)
		draw_circle(claw_head, 4.0, CandyTheme.WHITE)

		# 7) Optional Red Panda Helper Peeking on Lower-Right Glass Corner
		if _redpanda_unlocked:
			var rp_c: Vector2 = Vector2(glass.end.x - 36.0, glass.end.y - 26.0 + sin(_t * 3.2) * 2.0)
			CandyTheme.draw_outlined_circle(self, rp_c + Vector2(-11.0, -11.0), 6.0, CandyTheme.CREAM, CandyTheme.COCOA, 2.0)
			CandyTheme.draw_outlined_circle(self, rp_c + Vector2(11.0, -11.0), 6.0, CandyTheme.CREAM, CandyTheme.COCOA, 2.0)
			CandyTheme.draw_ellipse_filled(self, rp_c, 15.5, 13.0, 0.0, Color("#D97A4A"), CandyTheme.COCOA, 2.2)
			CandyTheme.draw_ellipse_filled(self, rp_c + Vector2(-6.0, 4.0), 5.5, 3.6, 0.0, CandyTheme.CREAM, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_ellipse_filled(self, rp_c + Vector2(6.0, 4.0), 5.5, 3.6, 0.0, CandyTheme.CREAM, Color.TRANSPARENT, 0.0)
			draw_circle(rp_c + Vector2(-5.2, -1.5), 2.1, CandyTheme.COCOA_DARK)
			draw_circle(rp_c + Vector2(5.2, -1.5), 2.1, CandyTheme.COCOA_DARK)
			draw_circle(rp_c + Vector2(0.0, 3.5), 2.2, CandyTheme.COCOA_DARK)

		# 8) Glossy Glass Diagonal Specular Streaks
		draw_line(glass.position + Vector2(22.0, 28.0), glass.position + Vector2(54.0, 74.0), Color(1.0, 1.0, 1.0, 0.42), 7.0, true)
		draw_line(glass.position + Vector2(44.0, 26.0), glass.position + Vector2(64.0, 56.0), Color(1.0, 1.0, 1.0, 0.35), 3.5, true)

		# 9) Celebratory Sparkle Particles
		for pt_v in _particles:
			var pt: Dictionary = pt_v as Dictionary
			var pp: Vector2 = pt["pos"] as Vector2
			var col: Color = pt["col"] as Color
			var alpha: float = clampf(float(pt["life"]) / float(pt["max_life"]), 0.0, 1.0)
			var c_a: Color = Color(col.r, col.g, col.b, alpha)
			if bool(pt["star"]):
				CandyTheme.draw_star_shape(self, pp, float(pt["r"]) * 1.4, float(pt["r"]) * 0.6, 4, c_a, Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, alpha), 1.2)
			else:
				draw_circle(pp, float(pt["r"]), c_a)

		# 10) Floating Prize Banner Toast inside Cabinet
		if _banner_timer > 0.0 and not _banner_text.is_empty():
			var fade: float = clampf(_banner_timer * 2.5, 0.0, 1.0)
			var bw: float = minf(360.0, glass.size.x - 36.0)
			var br: Rect2 = Rect2(Vector2(glass.get_center().x - bw * 0.5, glass.position.y + 42.0), Vector2(bw, 66.0))
			var bg_c: Color = _banner_col.lerp(CandyTheme.WHITE, 0.42)
			bg_c.a = fade * 0.96
			draw_style_box(CandyTheme.make_panel_style(bg_c, Color(CandyTheme.COCOA_DARK.r, CandyTheme.COCOA_DARK.g, CandyTheme.COCOA_DARK.b, fade), 3, 18, 4, 0, 0), br)
			draw_string(font, Vector2(br.position.x, br.position.y + 27.0), _banner_text, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 16, Color(CandyTheme.COCOA_DARK.r, CandyTheme.COCOA_DARK.g, CandyTheme.COCOA_DARK.b, fade))
			draw_string(font, Vector2(br.position.x, br.position.y + 50.0), _banner_sub, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 13, Color(CandyTheme.PINK_DEEP.r, CandyTheme.PINK_DEEP.g, CandyTheme.PINK_DEEP.b, fade))

	func _draw_candy_capsule(center: Vector2, r: float, kind: String, rot: float) -> void:
		if r < 2.0:
			return
		var spec: Dictionary = CAPSULE_SPECS.get(kind, CAPSULE_SPECS["decor_points"]) as Dictionary
		var top_col: Color = spec["color"] as Color
		var bot_col: Color = spec["accent"] as Color
		var sparkly: bool = bool(spec.get("sparkly", false))

		# Ground soft shadow
		CandyTheme.draw_ellipse_filled(self, center + Vector2(0.0, r * 0.82), r * 0.78, r * 0.28, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
		# Lower milky-cream hemisphere + upper colored pastel cap
		CandyTheme.draw_outlined_circle(self, center, r, bot_col, CandyTheme.COCOA, 2.4)
		var top_pts: PackedVector2Array = PackedVector2Array()
		var segs: int = 18
		for i in range(segs + 1):
			var a: float = PI + rot + float(i) / float(segs) * PI
			top_pts.append(center + Vector2(cos(a), sin(a)) * (r - 1.2))
		if top_pts.size() >= 3:
			draw_colored_polygon(top_pts, top_col)
		# Center seam & clasp button
		var p_left: Vector2 = center + Vector2(-r + 1.0, 0.0).rotated(rot)
		var p_right: Vector2 = center + Vector2(r - 1.0, 0.0).rotated(rot)
		draw_line(p_left, p_right, CandyTheme.COCOA, 2.2, true)
		CandyTheme.draw_outlined_circle(self, center, r * 0.24, CandyTheme.WHITE, CandyTheme.COCOA, 1.8)
		# Cute micro emblem on upper cap
		var emb_pos: Vector2 = center + Vector2(0.0, -r * 0.48).rotated(rot)
		match str(spec.get("emblem", "star")):
			"heart":
				CandyTheme.draw_heart_shape(self, emb_pos, 5.8, CandyTheme.WHITE, CandyTheme.COCOA, 1.1)
			"coin":
				CandyTheme.draw_outlined_circle(self, emb_pos, 4.6, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.2)
			"drop":
				CandyTheme.draw_outlined_circle(self, emb_pos, 4.6, CandyTheme.WHITE, CandyTheme.COCOA, 1.2)
			"crown":
				CandyTheme.draw_star_shape(self, emb_pos, 6.8, 3.0, 5, CandyTheme.WHITE, CandyTheme.COCOA, 1.2)
			_:
				CandyTheme.draw_star_shape(self, emb_pos, 5.6, 2.5, 4, CandyTheme.WHITE, CandyTheme.COCOA, 1.1)
		# Outer crisp cocoa ring + glossy shine
		draw_arc(center, r, 0.0, TAU, 28, CandyTheme.COCOA, 2.4, true)
		draw_circle(center + Vector2(-r * 0.36, -r * 0.36), r * 0.17, Color(1.0, 1.0, 1.0, 0.72))
		# Sparkly gold glints for rare gold capsules
		if sparkly:
			var pulse_s: float = 0.75 + 0.35 * sin(_t * 5.2 + center.x * 0.1)
			CandyTheme.draw_star_shape(self, center + Vector2(r * 0.68, -r * 0.62), 6.2 * pulse_s, 2.4 * pulse_s, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.2)


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_ui()
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null and sb.has_signal("claw_machine_updated"):
		var cb: Callable = Callable(self, "refresh_view")
		if not sb.is_connected("claw_machine_updated", cb):
			sb.connect("claw_machine_updated", cb)
	refresh_view()


func _build_ui() -> void:
	# Top Status & Helper Strip
	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 16, 1, 10, 6))
	add_child(top_bar)

	var thb: HBoxContainer = HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	top_bar.add_child(thb)

	_lbl_attempts = CandyTheme.make_label("今日抓娃娃次数：5/5", 14, CandyTheme.COCOA_DARK)
	_lbl_attempts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thb.add_child(_lbl_attempts)

	_btn_refill = Button.new()
	_btn_refill.text = "补充次数 (+5)"
	CandyTheme.style_pill_button(_btn_refill, CandyTheme.MINT, true, 12)
	_btn_refill.pressed.connect(_on_refill_pressed)
	thb.add_child(_btn_refill)

	var rp_wrap: HBoxContainer = HBoxContainer.new()
	rp_wrap.add_theme_constant_override("separation", 4)
	thb.add_child(rp_wrap)
	var rp_icon: _RedPandaBadge = _RedPandaBadge.new()
	rp_icon.name = "RedPandaIcon"
	rp_wrap.add_child(rp_icon)

	_btn_redpanda = Button.new()
	_btn_redpanda.text = "小熊猫自动抓手"
	CandyTheme.style_pill_button(_btn_redpanda, CandyTheme.PEACH, true, 12)
	_btn_redpanda.pressed.connect(_on_unlock_redpanda_pressed)
	rp_wrap.add_child(_btn_redpanda)

	# Playable Glass Cabinet Canvas
	_canvas = ClawCabinetCanvas.new()
	_canvas.prize_delivered.connect(_on_prize_delivered)
	_canvas.state_changed.connect(_on_canvas_state_changed)
	add_child(_canvas)

	# Tactile Arcade Controls Bar
	var ctrl_hb: HBoxContainer = HBoxContainer.new()
	ctrl_hb.add_theme_constant_override("separation", 10)
	add_child(ctrl_hb)

	_btn_left = Button.new()
	_btn_left.text = "◀ 左移"
	_btn_left.custom_minimum_size = Vector2(126.0, 52.0)
	CandyTheme.style_button(_btn_left, CandyTheme.SKY, CandyTheme.COCOA_DARK, 18, 3, 17)
	_btn_left.button_down.connect(func() -> void:
		if _canvas != null:
			_canvas.move_dir = -1.0
	)
	_btn_left.button_up.connect(func() -> void:
		if _canvas != null and _canvas.move_dir < 0.0:
			_canvas.move_dir = 0.0
	)
	ctrl_hb.add_child(_btn_left)

	_btn_drop = Button.new()
	_btn_drop.text = "▼ 下爪抓取"
	_btn_drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_drop.custom_minimum_size = Vector2(0.0, 52.0)
	CandyTheme.style_button(_btn_drop, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 18, 3, 18)
	_btn_drop.pressed.connect(_on_drop_pressed)
	ctrl_hb.add_child(_btn_drop)

	_btn_right = Button.new()
	_btn_right.text = "右移 ▶"
	_btn_right.custom_minimum_size = Vector2(126.0, 52.0)
	CandyTheme.style_button(_btn_right, CandyTheme.SKY, CandyTheme.COCOA_DARK, 18, 3, 17)
	_btn_right.button_down.connect(func() -> void:
		if _canvas != null:
			_canvas.move_dir = 1.0
	)
	_btn_right.button_up.connect(func() -> void:
		if _canvas != null and _canvas.move_dir > 0.0:
			_canvas.move_dir = 0.0
	)
	ctrl_hb.add_child(_btn_right)

	# Bottom Cozy Legend & Live Catch Status Pill
	var foot: PanelContainer = PanelContainer.new()
	foot.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 14, 0, 10, 6))
	add_child(foot)
	_lbl_status = CandyTheme.make_label("粉球装饰点 · 黄球金币 · 薄荷甜蜜值 · 紫球星星糖 · 闪耀金球稀有大奖！", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_lbl_status)


func stop_activity() -> void:
	if _canvas != null:
		_canvas.stop_activity()


func refresh_view() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if gm == null:
		return
	var attempts: int = int(gm.get("claw_attempts"))
	if _lbl_attempts != null:
		if attempts <= 5:
			_lbl_attempts.text = "剩余抓娃娃次数：%d/5" % attempts
		else:
			_lbl_attempts.text = "剩余抓娃娃次数：%d (上限10)" % attempts
	if _btn_refill != null:
		_btn_refill.disabled = (attempts >= 10)
		_btn_refill.text = "已满 (10)" if attempts >= 10 else "补充次数 (+5)"

	var rp_unlocked: bool = bool(gm.get("redpanda_claw_unlocked"))
	var rp_cost: int = int(dr.call("get_economy_value", "redpanda_claw_unlock_stars", 120)) if (dr != null and dr.has_method("get_economy_value")) else 120
	if _btn_redpanda != null:
		if rp_unlocked:
			_btn_redpanda.text = "小熊猫自动抓手 · 已就位"
			_btn_redpanda.disabled = true
			CandyTheme.style_pill_button(_btn_redpanda, CandyTheme.GREEN_SOFT, true, 12)
		else:
			_btn_redpanda.text = "小熊猫自动抓手 (%d星糖)" % rp_cost
			_btn_redpanda.disabled = false
			CandyTheme.style_pill_button(_btn_redpanda, CandyTheme.PEACH, true, 12)
	var rp_icon: _RedPandaBadge = find_child("RedPandaIcon", true, false) as _RedPandaBadge
	if rp_icon != null:
		rp_icon.unlocked = rp_unlocked
		rp_icon.queue_redraw()
	if _canvas != null:
		_canvas.set_redpanda_unlocked(rp_unlocked)
		var busy: bool = _canvas.is_busy()
		if _btn_drop != null:
			_btn_drop.disabled = busy
			_btn_drop.text = "抓取中..." if busy else ("▼ 下爪抓取（余 %d 次）" % attempts)
		if _btn_left != null:
			_btn_left.disabled = busy
		if _btn_right != null:
			_btn_right.disabled = busy


func _on_drop_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if _canvas == null or _canvas.is_busy() or gm == null:
		return
	if not bool(gm.call("consume_claw_attempt")):
		refresh_view()
		return
	_canvas.start_drop()
	refresh_view()


func _on_refill_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null:
		return
	var new_count: int = int(gm.call("refill_claw_attempts"))
	if _lbl_status != null:
		_lbl_status.text = "已补充抓娃娃次数！当前剩余 %d 次，快瞄准闪耀金球吧～" % new_count
	refresh_view()


func _on_unlock_redpanda_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null:
		return
	if bool(gm.call("unlock_redpanda_claw")):
		reward_earned.emit()
	refresh_view()


func _on_canvas_state_changed(is_busy: bool, hint_text: String) -> void:
	if _lbl_status != null and not hint_text.is_empty():
		_lbl_status.text = hint_text
	if _btn_drop != null:
		_btn_drop.disabled = is_busy
	if _btn_left != null:
		_btn_left.disabled = is_busy
	if _btn_right != null:
		_btn_right.disabled = is_busy
	if not is_busy:
		refresh_view()


func _on_prize_delivered(capsule_kind: String, reward_kind: String, capsule_name: String) -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if gm == null:
		return
	var granted: Array = gm.call("grant_claw_capsule_reward", reward_kind) as Array
	var parts: PackedStringArray = []
	for g_v in granted:
		if g_v is Dictionary:
			var gd: Dictionary = g_v as Dictionary
			var lbl_s: String = str(gd.get("label", ""))
			if lbl_s.is_empty():
				var disp: String = str(gd.get("display", gd.get("amount", "")))
				var t: String = str(gd.get("type", ""))
				match t:
					"gold", "gold_hours":
						lbl_s = "+%s 金币" % disp
					"decor_points":
						lbl_s = "+%s 装饰点" % disp
					"star_candy":
						lbl_s = "+%s 星星糖" % disp
					"sweetness":
						lbl_s = "+%s 甜蜜值" % disp
					_:
						lbl_s = "+%s" % disp
			if not lbl_s.is_empty():
				parts.append(lbl_s)
	var reward_summary: String = "  ·  ".join(parts) if not parts.is_empty() else "获得一份惊喜糖果奖励！"
	var spec: Dictionary = CAPSULE_SPECS.get(capsule_kind, CAPSULE_SPECS["decor_points"]) as Dictionary
	if _canvas != null:
		_canvas.show_reward_banner("抓到【%s】！" % capsule_name, reward_summary, spec["color"] as Color)
	if _lbl_status != null:
		_lbl_status.text = "抓取成功！【%s】开启：%s" % [capsule_name, reward_summary]
	if sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "娃娃机收获【%s】：%s" % [capsule_name, reward_summary])
	reward_earned.emit()
	refresh_view()
