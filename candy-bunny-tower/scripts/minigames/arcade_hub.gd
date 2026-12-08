extends PanelContainer

## Cute Pastel Retro-Arcade Hub (兔兔糖果游乐厅) — 6 Playable Minigames + 22-Tarot + Enhanced Gacha:
## Row 1 (Mini-games):
##   0: 🔨打地鼠 (Candy Whack-a-Mole, 3x3 holes, 25s, hamsters/stars/DON'T bonk bunnies!)
##   1: 🔪切糖果 (Candy Slice, gravity arcs, swipe trail, slicing a Bunny -> cream-puff explosion + instant failure!)
##   2: 🧪倒糖浆 (CandyWaterSortWidget — 6 glass tubes, 4 layered pastel syrups + Undo/Reset/Levels)
##   3: 🃏翻牌记 (CandyMemoryWidget — 4x3 hand-drawn candy pairs memory match)
## Row 2 (Fun & Fortune):
##   4: 🎯弹珠台 (CandyPlinkoWidget — 60fps bouncing candy marble peg board + 7 prize buckets)
##   5: 🧁烤马卡龙 (BakeryScrubWidget — scrub mixing bowl to bake Starlight Macarons!)
##   6: 🔮22塔罗&洗练 (Complete 22 Major Arcana Bunny Tarot + 4 Set Multipliers + Talent & Breed Reroll!)
##   7: 🎰规则扭蛋 (P&S Armoury.Gachapon: First-3-Pulls Rare+, Soft/Hard Pity, NoDuplicates toggle, Odds Modal!)

signal close_requested()

const ExtraMinigames = preload("res://scripts/minigames/extra_minigames.gd")
const ClawMachineWidgetScript = preload("res://scripts/minigames/claw_machine_widget.gd")

const TAB_WHACK: int = 0
const TAB_SLICE: int = 1
const TAB_WATERSORT: int = 2
const TAB_MEMORY: int = 3
const TAB_PLINKO: int = 4
const TAB_BAKERY: int = 5
const TAB_TAROT: int = 6
const TAB_GACHA: int = 7
const TAB_CLAW: int = 8

var active_tab: int = 0
var lbl_tickets: Label = null
var tab_scroll: ScrollContainer = null
var tab_buttons: Array = []
var tab_roots: Array = []


class _ArcadeTabPill extends Button:
	var tab_kind: String = "whack"
	var pill_color: Color = CandyTheme.STAR_YELLOW
	var pill_title: String = "打地鼠"
	var is_active_tab: bool = false

	func _init(p_kind: String, p_title: String, p_col: Color) -> void:
		tab_kind = p_kind
		pill_title = p_title
		pill_color = p_col
		text = ""
		custom_minimum_size = Vector2(96.0, 38.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		CandyTheme.attach_press_bounce(self)
		set_active_state(false)

	func set_active_state(active: bool) -> void:
		is_active_tab = active
		var border_col: Color = CandyTheme.COCOA_DARK if active else CandyTheme.COCOA
		var bw: int = 3 if active else 2
		var fill: Color = pill_color if active else pill_color.lerp(CandyTheme.CREAM, 0.52)
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(fill, border_col, bw, 999, 2.5 if active else 1.0, 10, 4))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(fill.lightened(0.06), border_col, bw, 999, 2.0, 10, 4))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(fill.darkened(0.06), CandyTheme.COCOA_DARK, bw, 999, 0.5, 10, 4))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		queue_redraw()

	func _draw() -> void:
		var h: float = size.y
		var icon_c: Vector2 = Vector2(13.0, h * 0.5)
		draw_circle(icon_c, 8.0, Color(1.0, 1.0, 1.0, 0.88))
		match tab_kind:
			"whack":
				CandyTheme.draw_outlined_circle(self, icon_c, 6.2, CandyTheme.CARAMEL, CandyTheme.COCOA, 1.6)
				draw_circle(icon_c + Vector2(-2.0, -1.0), 1.3, CandyTheme.COCOA_DARK)
				draw_circle(icon_c + Vector2(2.0, -1.0), 1.3, CandyTheme.COCOA_DARK)
			"slice":
				CandyTheme.draw_candy_icon(self, icon_c, 6.5, "hard_candy", CandyTheme.PINK_DEEP, false)
			"watersort":
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.SKY, CandyTheme.COCOA, 1, 4, 0, 0, 0), Rect2(icon_c + Vector2(-4.0, -6.0), Vector2(8.0, 12.0)))
				draw_rect(Rect2(icon_c + Vector2(-3.0, 0.0), Vector2(6.0, 5.0)), CandyTheme.PINK_DEEP)
			"memory":
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 1, 3, 0, 0, 0), Rect2(icon_c + Vector2(-5.5, -6.5), Vector2(11.0, 13.0)))
				CandyTheme.draw_heart_shape(self, icon_c + Vector2(0.0, 0.5), 4.2, CandyTheme.PINK_DEEP, Color.TRANSPARENT, 0.0)
			"plinko":
				CandyTheme.draw_outlined_circle(self, icon_c, 6.2, CandyTheme.MINT_DARK, CandyTheme.COCOA, 1.6)
				draw_circle(icon_c + Vector2(-2.0, -2.0), 1.8, CandyTheme.WHITE)
			"bakery":
				CandyTheme.draw_ellipse_filled(self, icon_c + Vector2(0.0, -2.5), 7.2, 3.2, 0.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.4)
				CandyTheme.draw_ellipse_filled(self, icon_c + Vector2(0.0, 2.5), 7.2, 3.2, 0.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.4)
				draw_line(icon_c + Vector2(-6.0, 0.0), icon_c + Vector2(6.0, 0.0), CandyTheme.CREAM, 2.0, true)
			"tarot":
				CandyTheme.draw_star_shape(self, icon_c, 7.2, 3.2, 5, CandyTheme.LAVENDER_DEEP, CandyTheme.COCOA, 1.4)
			"gacha":
				CandyTheme.draw_outlined_circle(self, icon_c, 6.5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.6)
				draw_line(icon_c + Vector2(-6.0, 0.0), icon_c + Vector2(6.0, 0.0), CandyTheme.COCOA, 1.4, true)
			"claw":
				draw_line(icon_c + Vector2(-6.0, -5.5), icon_c + Vector2(6.0, -5.5), CandyTheme.COCOA, 1.8, true)
				draw_line(icon_c + Vector2(0.0, -5.5), icon_c + Vector2(0.0, -1.0), CandyTheme.COCOA, 1.8, true)
				var lp: PackedVector2Array = PackedVector2Array([icon_c + Vector2(0.0, -1.0), icon_c + Vector2(-5.2, 2.2), icon_c + Vector2(-3.0, 6.2)])
				var rp: PackedVector2Array = PackedVector2Array([icon_c + Vector2(0.0, -1.0), icon_c + Vector2(5.2, 2.2), icon_c + Vector2(3.0, 6.2)])
				draw_polyline(lp, CandyTheme.COCOA_DARK, 1.8, true)
				draw_polyline(rp, CandyTheme.COCOA_DARK, 1.8, true)
				CandyTheme.draw_outlined_circle(self, icon_c + Vector2(0.0, 4.2), 2.8, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.1)
		var txt_x: float = 21.0
		var txt_w: float = maxf(24.0, size.x - txt_x - 3.0)
		draw_string(CandyTheme.get_font(), Vector2(txt_x, h * 0.5 + 4.0), pill_title, HORIZONTAL_ALIGNMENT_CENTER, txt_w, 11, CandyTheme.COCOA_DARK)

# --- Tab 0: Whack-a-Mole ---
var whack_running: bool = false
var whack_time_left: float = 25.0
var whack_score: int = 0
var whack_combo: int = 0
var whack_spawn_cd: float = 0.4
var lbl_whack_info: Label
var pb_whack_time: ProgressBar
var btn_whack_start: Button
var whack_holes: Array = []

# --- Tab 1: Candy Slice ---
var slice_canvas: CandySliceCanvas
var lbl_slice_info: Label
var btn_slice_start: Button

# --- Tabs 2..5 & 8: Extra Minigames + Claw Machine ---
var watersort_widget: ExtraMinigames.CandyWaterSortWidget
var memory_widget: ExtraMinigames.CandyMemoryWidget
var plinko_widget: ExtraMinigames.CandyPlinkoWidget
var bakery_widget: ExtraMinigames.BakeryScrubWidget
var claw_widget: ClawMachineWidgetScript

# --- Tab 6: Starlight Observatory (22 Major Arcana Tarot + 5-Mode Bunny Reroll) ---
var div_bunny_uid: String = ""
var lbl_tarot_progress: Label
var tarot_sets_grid: GridContainer
var tarot_reveal_panel: PanelContainer
var lbl_tarot_card_title: Label
var lbl_tarot_card_blessing: Label
var lbl_tarot_card_status: Label
var btn_tarot_free: Button
var btn_tarot_paid: Button
var tarot_gallery_grid: GridContainer
var _fallback_tarot_data: Dictionary = {}
var _fallback_owned_tarot: Dictionary = {}
var _fallback_daily_tarot_drawn: bool = false
var _last_drawn_tarot: Dictionary = {}

var obs_dome_header: ObservatoryDomeCanvas
var obs_bunny_portrait: ObservatoryBunnyPortrait
var lbl_div_bunny_info: Label
var lbl_div_reroll_result: Label
var lbl_obs_cost_hint: Label
var obs_mode_buttons: Array = []
var obs_active_mode: int = 0
var obs_lock_box: HBoxContainer
var chk_obs_lock_primary: CheckBox
var chk_obs_lock_sub: CheckBox
var obs_breed_box: HBoxContainer
var opt_obs_breed: OptionButton
var _obs_breed_ids: Array[String] = []
var btn_obs_execute: Button

# --- Tab 7: Enhanced Rule Gacha & Odds Modal ---
var gacha_canvas: GachaMachineCanvas
var lbl_gacha_pity: Label
var chk_no_duplicates: CheckBox
var btn_gacha_odds: Button
var gacha_results_box: GridContainer
var _odds_modal_overlay: Control = null


# ==============================================================================
# Inner Canvas: Whack-a-Mole Hole
# ==============================================================================
class WhackHoleCanvas extends Control:
	signal bonked(hole_idx: int)

	var hole_index: int = 0
	var entity_type: String = "" # "", "thief", "star", "bunny"
	var stay_timer: float = 0.0
	var pop_t: float = 0.0
	var hit_flash: float = 0.0
	var float_text: String = ""
	var float_color: Color = CandyTheme.COCOA_DARK
	var float_timer: float = 0.0

	func _init(idx: int) -> void:
		hole_index = idx
		custom_minimum_size = Vector2(150, 124)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func spawn_entity(etype: String, duration: float) -> void:
		entity_type = etype
		stay_timer = duration
		pop_t = 0.0
		hit_flash = 0.0
		queue_redraw()

	func clear_entity() -> void:
		entity_type = ""
		stay_timer = 0.0
		pop_t = 0.0
		queue_redraw()

	func show_float(txt: String, col: Color) -> void:
		float_text = txt
		float_color = col
		float_timer = 0.75
		hit_flash = 0.25
		queue_redraw()

	func _process(delta: float) -> void:
		var dirty: bool = false
		if not entity_type.is_empty():
			stay_timer -= delta
			pop_t = minf(1.0, pop_t + delta * 6.5)
			if stay_timer <= 0.0:
				entity_type = ""
			dirty = true
		if hit_flash > 0.0:
			hit_flash = maxf(0.0, hit_flash - delta)
			dirty = true
		if float_timer > 0.0:
			float_timer = maxf(0.0, float_timer - delta)
			dirty = true
		if dirty:
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				bonked.emit(hole_index)

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var base_y: float = h * 0.78

		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 18, 0, 0, 0), Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)))
		CandyTheme.draw_ellipse_filled(self, Vector2(cx, base_y), w * 0.36, 18.0, 0.0, Color("#7D5747"), CandyTheme.COCOA_DARK, 3.0)

		if not entity_type.is_empty():
			var rise: float = sin(pop_t * PI * 0.5)
			var ey: float = base_y - rise * 40.0
			match entity_type:
				"thief":
					CandyTheme.draw_outlined_circle(self, Vector2(cx - 18.0, ey - 20.0), 10.0, CandyTheme.CARAMEL, CandyTheme.COCOA, 2.4)
					CandyTheme.draw_outlined_circle(self, Vector2(cx + 18.0, ey - 20.0), 10.0, CandyTheme.CARAMEL, CandyTheme.COCOA, 2.4)
					CandyTheme.draw_ellipse_filled(self, Vector2(cx, ey), 26.0, 24.0, 0.0, Color("#F2C799"), CandyTheme.COCOA, 2.6)
					CandyTheme.draw_ellipse_filled(self, Vector2(cx, ey + 6.0), 16.0, 11.0, 0.0, CandyTheme.CREAM, Color.TRANSPARENT, 0.0)
					draw_circle(Vector2(cx - 9.0, ey - 4.0), 3.4, CandyTheme.COCOA_DARK)
					draw_circle(Vector2(cx + 9.0, ey - 4.0), 3.4, CandyTheme.COCOA_DARK)
					draw_circle(Vector2(cx, ey + 2.0), 3.0, CandyTheme.PINK_DEEP)
					CandyTheme.draw_candy_icon(self, Vector2(cx + 22.0, ey + 10.0), 10.0, "hard_candy", CandyTheme.PINK_BRIGHT, false)
				"star":
					CandyTheme.draw_star_shape(self, Vector2(cx, ey - 2.0), 28.0, 13.0, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.8)
					draw_circle(Vector2(cx - 7.0, ey - 4.0), 2.8, CandyTheme.COCOA_DARK)
					draw_circle(Vector2(cx + 7.0, ey - 4.0), 2.8, CandyTheme.COCOA_DARK)
					draw_arc(Vector2(cx, ey + 2.0), 5.0, 0.1, PI - 0.1, 8, CandyTheme.COCOA_DARK, 2.0, true)
				"bunny":
					CandyTheme.draw_cute_bunny(self, Vector2(cx, ey + 6.0), 0.78, Color("#FFF7EE"), CandyTheme.PINK_BRIGHT, Color("#F9A6C0"), "dizzy" if hit_flash > 0.0 else "smile", CandyTheme.MINT, 0.0, true, "upright")

		draw_rect(Rect2(Vector2(cx - w * 0.40, base_y + 2.0), Vector2(w * 0.80, h - base_y - 6.0)), CandyTheme.CREAM_ALT)
		draw_arc(Vector2(cx, base_y), w * 0.36, 0.05, PI - 0.05, 24, CandyTheme.COCOA_DARK, 3.2, true)

		if float_timer > 0.0 and not float_text.is_empty():
			var fy: float = base_y - 54.0 - (0.75 - float_timer) * 42.0
			draw_string(CandyTheme.get_font(), Vector2(0.0, fy), float_text, HORIZONTAL_ALIGNMENT_CENTER, w, 17, float_color)


# ==============================================================================
# Inner Canvas: Candy Slice Minigame (Swipe to slice, Bunny -> Cream-Puff Fail!)
# ==============================================================================
class CandySliceCanvas extends Control:
	signal stats_updated(score: int, time_left: float, state: String)
	signal round_finished(score: int, sliced_bunny: bool)

	var running: bool = false
	var failed_by_bunny: bool = false
	var score: int = 0
	var time_left: float = 30.0
	var _spawn_timer: float = 0.4
	var _items: Array = []
	var _halves: Array = []
	var _puffs: Array = []
	var _popups: Array = []
	var _trail: Array = []
	var _dragging: bool = false
	var _last_drag_pos: Vector2 = Vector2.ZERO
	var _shake: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 440)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		clip_contents = true

	func start_round() -> void:
		running = true
		failed_by_bunny = false
		score = 0
		time_left = 30.0
		_spawn_timer = 0.25
		_items.clear()
		_halves.clear()
		_puffs.clear()
		_popups.clear()
		_trail.clear()
		_shake = 0.0
		stats_updated.emit(score, time_left, "playing")
		queue_redraw()

	func _process(delta: float) -> void:
		if _shake > 0.0:
			_shake = maxf(0.0, _shake - delta * 28.0)

		for i in range(_trail.size() - 1, -1, -1):
			var tr: Dictionary = _trail[i] as Dictionary
			tr["age"] = float(tr["age"]) + delta
			if float(tr["age"]) > 0.18:
				_trail.remove_at(i)

		for i in range(_puffs.size() - 1, -1, -1):
			var p: Dictionary = _puffs[i] as Dictionary
			p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
			p["r"] = float(p["r"]) + float(p["grow"]) * delta
			p["life"] = float(p["life"]) - delta
			if float(p["life"]) <= 0.0:
				_puffs.remove_at(i)

		for i in range(_halves.size() - 1, -1, -1):
			var hf: Dictionary = _halves[i] as Dictionary
			var vel: Vector2 = hf["vel"] as Vector2
			vel.y += 720.0 * delta
			hf["vel"] = vel
			hf["pos"] = (hf["pos"] as Vector2) + vel * delta
			hf["life"] = float(hf["life"]) - delta
			if float(hf["life"]) <= 0.0:
				_halves.remove_at(i)

		for i in range(_popups.size() - 1, -1, -1):
			var pop: Dictionary = _popups[i] as Dictionary
			pop["pos"] = (pop["pos"] as Vector2) + Vector2(0.0, -48.0) * delta
			pop["life"] = float(pop["life"]) - delta
			if float(pop["life"]) <= 0.0:
				_popups.remove_at(i)

		if running:
			time_left -= delta
			if time_left <= 0.0:
				time_left = 0.0
				running = false
				stats_updated.emit(score, 0.0, "won")
				round_finished.emit(score, false)
			else:
				_spawn_timer -= delta
				if _spawn_timer <= 0.0:
					_spawn_wave()
					_spawn_timer = randf_range(0.65, 1.05)

				var grav: float = 620.0
				for i in range(_items.size() - 1, -1, -1):
					var it: Dictionary = _items[i] as Dictionary
					var vel: Vector2 = it["vel"] as Vector2
					vel.y += grav * delta
					it["vel"] = vel
					it["pos"] = (it["pos"] as Vector2) + vel * delta
					it["rot"] = float(it["rot"]) + float(it["vrot"]) * delta
					if (it["pos"] as Vector2).y > size.y + 80.0 and vel.y > 0.0:
						_items.remove_at(i)
				stats_updated.emit(score, time_left, "playing")

		queue_redraw()

	func _spawn_wave() -> void:
		var count: int = 1 if randf() < 0.45 else 2
		var w: float = maxf(300.0, size.x)
		var h: float = maxf(360.0, size.y)
		for _i in range(count):
			var roll: float = randf()
			var kind: String = "candy"
			var lines_pool: Array[String] = ["hard_candy", "gummy", "chocolate"]
			var cols_pool: Array[Color] = [CandyTheme.PINK_BRIGHT, CandyTheme.MINT_DARK, CandyTheme.LAVENDER_DEEP, CandyTheme.STAR_GOLD, Color("#F28FB0")]
			var line: String = lines_pool[randi() % lines_pool.size()]
			var col: Color = cols_pool[randi() % cols_pool.size()]
			var radius: float = 28.0
			if roll < 0.20:
				kind = "bunny"
				radius = 32.0
			elif roll < 0.34:
				kind = "star"
				col = CandyTheme.STAR_YELLOW
				radius = 28.0
			var sx: float = randf_range(70.0, w - 70.0)
			var target_x: float = randf_range(w * 0.25, w * 0.75)
			var vx: float = (target_x - sx) * randf_range(0.75, 1.15)
			var vy: float = -sqrt(2.0 * 620.0 * randf_range(h * 0.62, h * 0.86))
			_items.append({
				"pos": Vector2(sx, h + 30.0),
				"vel": Vector2(vx, vy),
				"rot": randf() * TAU,
				"vrot": randf_range(-3.0, 3.0),
				"radius": radius,
				"kind": kind,
				"line": line,
				"col": col,
			})

	func _gui_input(event: InputEvent) -> void:
		if not running:
			return
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				if _dragging:
					_last_drag_pos = mb.position
					_trail.append({"pos": mb.position, "age": 0.0})
					_check_slice(mb.position, mb.position)
		elif event is InputEventMouseMotion and _dragging:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var cur: Vector2 = mm.position
			_trail.append({"pos": cur, "age": 0.0})
			_check_slice(_last_drag_pos, cur)
			_last_drag_pos = cur

	func _check_slice(p1: Vector2, p2: Vector2) -> void:
		for i in range(_items.size() - 1, -1, -1):
			var it: Dictionary = _items[i] as Dictionary
			var center: Vector2 = it["pos"] as Vector2
			var rad: float = float(it["radius"]) + 8.0
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(center, p1, p2)
			if closest.distance_to(center) <= rad:
				_items.remove_at(i)
				_handle_sliced_item(it)
				if not running:
					return

	func _handle_sliced_item(it: Dictionary) -> void:
		var pos: Vector2 = it["pos"] as Vector2
		var kind: String = str(it["kind"])
		if kind == "bunny":
			CandyTheme.play_sfx("error")
			running = false
			failed_by_bunny = true
			_shake = 14.0
			_items.clear()
			for k in range(24):
				var ang: float = float(k) / 24.0 * TAU + randf_range(-0.15, 0.15)
				var spd: float = randf_range(70.0, 220.0)
				_puffs.append({
					"pos": pos,
					"vel": Vector2(cos(ang) * spd, sin(ang) * spd),
					"r": randf_range(16.0, 32.0),
					"grow": 38.0,
					"col": CandyTheme.WHITE if k % 3 == 0 else (CandyTheme.PINK if k % 3 == 1 else CandyTheme.CREAM),
					"life": randf_range(0.7, 1.3),
				})
			stats_updated.emit(score, time_left, "failed_bunny")
			round_finished.emit(score, true)
			return

		CandyTheme.play_sfx("pop")
		var pts: int = 35 if kind == "star" else 15
		score += pts
		var col: Color = it["col"] as Color
		_popups.append({"pos": pos - Vector2(0.0, 12.0), "txt": "+%d" % pts, "col": CandyTheme.STAR_GOLD if kind == "star" else CandyTheme.PINK_DEEP, "life": 0.7})
		_halves.append({"pos": pos + Vector2(-8.0, 0.0), "vel": Vector2(-130.0, -140.0), "col": col, "life": 0.7})
		_halves.append({"pos": pos + Vector2(8.0, 0.0), "vel": Vector2(130.0, -140.0), "col": col, "life": 0.7})
		for _s in range(7):
			var a: float = randf() * TAU
			_puffs.append({
				"pos": pos,
				"vel": Vector2(cos(a), sin(a)) * randf_range(60.0, 160.0),
				"r": randf_range(4.0, 8.0),
				"grow": -4.0,
				"col": col.lightened(0.25),
				"life": 0.45,
			})

	func _draw() -> void:
		var shake_off: Vector2 = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)) if _shake > 0.2 else Vector2.ZERO
		draw_style_box(CandyTheme.make_panel_style(Color("#FFF2DF"), CandyTheme.COCOA, 3, 20, 0, 0, 0), Rect2(Vector2.ZERO, size))
		for i in range(0, int(size.x) + 120, 48):
			draw_line(Vector2(float(i), 0.0), Vector2(float(i) - 100.0, size.y), Color(1.0, 0.91, 0.94, 0.55), 18.0)

		for it_v in _items:
			var it: Dictionary = it_v as Dictionary
			var p: Vector2 = (it["pos"] as Vector2) + shake_off
			var kind: String = str(it["kind"])
			if kind == "bunny":
				CandyTheme.draw_cute_bunny(self, p, 0.85, Color("#FFF7EE"), CandyTheme.PINK_BRIGHT, Color("#F9A6C0"), "sparkle", CandyTheme.SKY, 0.0, true, "lop")
				draw_string(CandyTheme.get_font(), p + Vector2(-34.0, -46.0), "别切我!", HORIZONTAL_ALIGNMENT_CENTER, 68.0, 12, CandyTheme.RED_WARN)
			elif kind == "star":
				CandyTheme.draw_star_shape(self, p, 26.0, 12.0, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.6, float(it["rot"]))
			else:
				CandyTheme.draw_candy_icon(self, p, 24.0, str(it["line"]), it["col"] as Color, true)

		for hf_v in _halves:
			var hf: Dictionary = hf_v as Dictionary
			var hp: Vector2 = (hf["pos"] as Vector2) + shake_off
			var hc: Color = hf["col"] as Color
			CandyTheme.draw_outlined_circle(self, hp, 12.0, hc, CandyTheme.COCOA, 2.0)

		for pf_v in _puffs:
			var pf: Dictionary = pf_v as Dictionary
			var pp: Vector2 = (pf["pos"] as Vector2) + shake_off
			var pr: float = maxf(2.0, float(pf["r"]))
			var pc: Color = pf["col"] as Color
			var alpha: float = clampf(float(pf["life"]) * 1.2, 0.0, 1.0)
			draw_circle(pp, pr, Color(pc.r, pc.g, pc.b, alpha))
			draw_arc(pp, pr, 0.0, TAU, 18, Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, alpha * 0.6), 2.0, true)

		if _trail.size() >= 2:
			for i in range(1, _trail.size()):
				var prev_tr: Dictionary = _trail[i - 1] as Dictionary
				var cur_tr: Dictionary = _trail[i] as Dictionary
				var a: Vector2 = prev_tr["pos"] as Vector2
				var b: Vector2 = cur_tr["pos"] as Vector2
				var fade: float = clampf(1.0 - float(cur_tr["age"]) / 0.18, 0.0, 1.0)
				draw_line(a, b, Color(CandyTheme.PINK_DEEP.r, CandyTheme.PINK_DEEP.g, CandyTheme.PINK_DEEP.b, fade), 10.0 * fade, true)
				draw_line(a, b, Color(1.0, 1.0, 1.0, fade), 4.5 * fade, true)

		for pop_v in _popups:
			var pop: Dictionary = pop_v as Dictionary
			var pp: Vector2 = pop["pos"] as Vector2
			draw_string(CandyTheme.get_font(), pp - Vector2(36.0, 0.0), str(pop["txt"]), HORIZONTAL_ALIGNMENT_CENTER, 72.0, 20, pop["col"] as Color)

		if failed_by_bunny:
			var banner: Rect2 = Rect2(Vector2(size.x * 0.1, size.y * 0.34), Vector2(size.x * 0.8, 132.0))
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.RED_SOFT, CandyTheme.RED_WARN, 4, 22, 6, 0, 0), banner)
			draw_string(CandyTheme.get_font(), Vector2(banner.position.x, banner.position.y + 52.0), "切到兔兔啦！嘭💥 挑战失败", HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 24, CandyTheme.COCOA_DARK)
			draw_string(CandyTheme.get_font(), Vector2(banner.position.x, banner.position.y + 88.0), "奶油泡芙炸开了一朵大云朵！点击下方重新挑战吧～", HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 14, CandyTheme.COCOA_SOFT)
		elif not running:
			var hint: Rect2 = Rect2(Vector2(size.x * 0.12, size.y * 0.36), Vector2(size.x * 0.76, 114.0))
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 3, 20, 4, 0, 0), hint)
			draw_string(CandyTheme.get_font(), Vector2(hint.position.x, hint.position.y + 46.0), "🍬 滑动手指切开飞舞的糖果！", HORIZONTAL_ALIGNMENT_CENTER, hint.size.x, 20, CandyTheme.COCOA_DARK)
			draw_string(CandyTheme.get_font(), Vector2(hint.position.x, hint.position.y + 78.0), "注意躲开跃起的兔兔，切到兔兔会立刻爆炸失败哦！", HORIZONTAL_ALIGNMENT_CENTER, hint.size.x, 14, CandyTheme.RED_WARN)


# ==============================================================================
# Inner Canvases: Starlight Observatory Dome Header & Bunny Portrait
# ==============================================================================
class ObservatoryDomeCanvas extends Control:
	var _t: float = 0.0
	var _flash_t: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0.0, 114.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func trigger_starlight_flash() -> void:
		_flash_t = 1.0
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		if _flash_t > 0.0:
			_flash_t = maxf(0.0, _flash_t - delta * 1.4)
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var font: Font = CandyTheme.get_font()

		# Dreamy pastel twilight sky backdrop
		draw_style_box(CandyTheme.make_panel_style(Color("#3F3563"), CandyTheme.COCOA_DARK, 3, 18, 2, 0, 0), Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(Vector2(3.0, h * 0.45), Vector2(w - 6.0, h * 0.52)), Color(0.39, 0.31, 0.58, 0.65))
		draw_rect(Rect2(Vector2(3.0, h * 0.72), Vector2(w - 6.0, h * 0.26)), Color(0.55, 0.44, 0.74, 0.55))

		# Spinning constellation zodiac ring behind the dome
		var ring_c: Vector2 = Vector2(cx, h * 0.78)
		var ring_r: float = minf(w * 0.38, 128.0)
		draw_arc(ring_c, ring_r, PI, TAU, 36, Color(1.0, 0.91, 0.64, 0.35), 1.8, true)
		for i in range(8):
			var ang: float = _t * 0.45 + float(i) / 8.0 * TAU
			var sp: Vector2 = ring_c + Vector2(cos(ang) * ring_r, sin(ang) * ring_r * 0.62)
			if sp.y > 10.0 and sp.y < h - 8.0:
				var sr: float = 4.6 + sin(_t * 4.0 + float(i)) * 1.4 + _flash_t * 3.0
				CandyTheme.draw_star_shape(self, sp, sr, sr * 0.44, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 1.0, ang)

		# Crescent Moon on upper-left
		var moon_c: Vector2 = Vector2(54.0, 34.0 + sin(_t * 1.8) * 2.0)
		CandyTheme.draw_outlined_circle(self, moon_c, 15.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 2.0)
		draw_circle(moon_c + Vector2(6.5, -3.5), 12.2, Color("#3F3563"))

		# Sweeping Brass Telescope peeking out from dome slit
		var dome_c: Vector2 = Vector2(cx, h - 16.0)
		var scope_ang: float = -0.68 + sin(_t * 1.1) * 0.16 + _flash_t * 0.25
		var scope_dir: Vector2 = Vector2(cos(scope_ang), sin(scope_ang))
		var scope_base: Vector2 = dome_c + Vector2(8.0, -32.0)
		var scope_tip: Vector2 = scope_base + scope_dir * 48.0
		draw_line(scope_base, scope_tip, CandyTheme.COCOA_DARK, 13.0, true)
		draw_line(scope_base, scope_tip, CandyTheme.STAR_GOLD, 8.2, true)
		CandyTheme.draw_outlined_circle(self, scope_tip, 6.2, CandyTheme.SKY, CandyTheme.COCOA_DARK, 2.0)

		# Pastel Cream & Lavender Observatory Dome
		var dome_pts: PackedVector2Array = PackedVector2Array()
		var segs: int = 24
		for i in range(segs + 1):
			var a: float = PI + float(i) / float(segs) * PI
			dome_pts.append(dome_c + Vector2(cos(a) * 58.0, sin(a) * 48.0))
		draw_colored_polygon(dome_pts, CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.42))
		var dome_outline: PackedVector2Array = PackedVector2Array(dome_pts)
		dome_outline.append(dome_pts[0])
		draw_polyline(dome_outline, CandyTheme.COCOA_DARK, 2.8, true)
		# Dome observation slit & base balcony rim
		draw_arc(dome_c, 46.0, -2.05, -1.10, 14, Color("#4E3C73"), 7.0, true)
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA_DARK, 2, 8, 0, 0, 0), Rect2(Vector2(cx - 66.0, h - 22.0), Vector2(132.0, 16.0)))
		CandyTheme.draw_star_shape(self, dome_c + Vector2(0.0, -52.0), 8.5 + _flash_t * 4.0, 3.8, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 1.6, _t * 0.8)

		# Title overlay ribbons on left & right
		draw_string(font, Vector2(16.0, h - 18.0), "星光天文台", HORIZONTAL_ALIGNMENT_LEFT, 160.0, 16, CandyTheme.STAR_YELLOW)
		draw_string(font, Vector2(w - 200.0, h - 18.0), "5模式观星洗练 · 22大阿卡纳", HORIZONTAL_ALIGNMENT_RIGHT, 184.0, 12, CandyTheme.CREAM)

		# Radiant starlight flash veil on reroll
		if _flash_t > 0.01:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.96, 0.82, _flash_t * 0.42))


class ObservatoryBunnyPortrait extends Control:
	var breed_id: String = ""
	var breed_def: Dictionary = {}
	var _t: float = 0.0

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(68.0, 68.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_bunny_breed(p_breed_id: String, p_def: Dictionary) -> void:
		breed_id = p_breed_id
		breed_def = p_def
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var rar: String = str(breed_def.get("rarity", "common"))
		var r_col: Color = CandyTheme.get_rarity_color(rar)
		var r_bdr: Color = CandyTheme.get_rarity_border(rar)
		draw_style_box(CandyTheme.make_panel_style(r_col.lerp(CandyTheme.WHITE, 0.55), r_bdr, 2, 16, 1, 0, 0), r)
		var drawn_png: bool = false
		if not breed_id.is_empty():
			drawn_png = CandyDraw.draw_art_override(self, "bunnies/%s.png" % breed_id, Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0)), Color.WHITE, false, false)
		if not drawn_png:
			var pal: Dictionary = CandyTheme.get_breed_palette(breed_def)
			CandyTheme.draw_cute_bunny(
				self,
				Vector2(size.x * 0.5, size.y * 0.54),
				0.54,
				pal["fur"] as Color,
				pal["ear"] as Color,
				pal["blush"] as Color,
				"sparkle",
				Color.TRANSPARENT,
				_t,
				false,
				str(pal["pattern"])
			)


# ==============================================================================
# Inner Canvas: Pastel Gacha Machine
# ==============================================================================
class GachaMachineCanvas extends Control:
	var _t: float = 0.0
	var _spin_timer: float = 0.0
	var _capsule_drop: float = 0.0
	var _drop_col: Color = CandyTheme.PINK_BRIGHT

	func _init() -> void:
		custom_minimum_size = Vector2(0, 212)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func play_dispense(col: Color) -> void:
		_spin_timer = 0.75
		_capsule_drop = 0.01
		_drop_col = col
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		if _spin_timer > 0.0:
			_spin_timer = maxf(0.0, _spin_timer - delta)
		if _capsule_drop > 0.0:
			_capsule_drop = minf(1.0, _capsule_drop + delta * 1.8)
		queue_redraw()

	func _draw() -> void:
		var cx: float = size.x * 0.5
		var base_y: float = size.y - 12.0
		var rattle: float = sin(_t * 42.0) * 4.0 if _spin_timer > 0.0 else 0.0

		CandyTheme.draw_ellipse_filled(self, Vector2(cx, base_y - 4.0), 96.0, 14.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)

		var body: Rect2 = Rect2(Vector2(cx - 68.0 + rattle * 0.4, base_y - 88.0), Vector2(136.0, 84.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK, CandyTheme.COCOA, 3, 20, 4, 0, 0), body)
		var chute: Rect2 = Rect2(Vector2(cx - 44.0, base_y - 38.0), Vector2(40.0, 26.0))
		draw_style_box(CandyTheme.make_panel_style(Color("#5C3D2E"), CandyTheme.COCOA_DARK, 2, 8, 0, 0, 0), chute)
		var knob_c: Vector2 = Vector2(cx + 28.0, base_y - 46.0)
		CandyTheme.draw_outlined_circle(self, knob_c, 18.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.8)
		var kang: float = _spin_timer * 14.0
		draw_line(knob_c - Vector2(cos(kang), sin(kang)) * 13.0, knob_c + Vector2(cos(kang), sin(kang)) * 13.0, CandyTheme.COCOA_DARK, 4.2, true)

		var dome_c: Vector2 = Vector2(cx + rattle, base_y - 128.0)
		CandyTheme.draw_outlined_circle(self, dome_c, 60.0, Color(0.95, 0.99, 1.0, 0.92), CandyTheme.COCOA, 3.5)
		var cap_cols: Array[Color] = [CandyTheme.PINK_BRIGHT, CandyTheme.STAR_YELLOW, CandyTheme.MINT_DARK, CandyTheme.LAVENDER, CandyTheme.SKY, CandyTheme.PEACH]
		var offsets: Array[Vector2] = [Vector2(-28.0, 16.0), Vector2(0.0, 22.0), Vector2(26.0, 14.0), Vector2(-16.0, -4.0), Vector2(16.0, -6.0), Vector2(0.0, -22.0)]
		for i in range(offsets.size()):
			var j: Vector2 = Vector2(sin(_t * 14.0 + float(i)) * 4.0, cos(_t * 12.0 + float(i)) * 4.0) if _spin_timer > 0.0 else Vector2.ZERO
			var cp: Vector2 = dome_c + offsets[i] + j
			CandyTheme.draw_outlined_circle(self, cp, 13.5, cap_cols[i], CandyTheme.COCOA, 2.2)
			draw_arc(cp, 12.5, 0.0, PI, 14, CandyTheme.WHITE, 5.2, true)
			draw_line(cp - Vector2(12.5, 0.0), cp + Vector2(12.5, 0.0), CandyTheme.COCOA, 2.0)

		draw_arc(dome_c, 48.0, -2.5, -1.6, 12, CandyTheme.WHITE, 4.5, true)
		CandyTheme.draw_ellipse_filled(self, dome_c + Vector2(-20.0, -64.0), 9.0, 18.0, -0.2, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2.6)
		CandyTheme.draw_ellipse_filled(self, dome_c + Vector2(20.0, -64.0), 9.0, 18.0, 0.2, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2.6)
		CandyTheme.draw_ribbon_bow(self, dome_c + Vector2(0.0, -59.0), 11.0, CandyTheme.STAR_GOLD, CandyTheme.COCOA)

		if _capsule_drop > 0.0:
			var drop_p: Vector2 = Vector2(chute.get_center().x - _capsule_drop * 14.0, chute.get_center().y + sin(_capsule_drop * PI) * -12.0 + _capsule_drop * 14.0)
			CandyTheme.draw_outlined_circle(self, drop_p, 14.0, _drop_col, CandyTheme.COCOA, 2.4)
			CandyTheme.draw_star_shape(self, drop_p, 6.5, 2.8, 4, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)


func _ready() -> void:
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_load_fallback_tarot_json()
	_build_ui()
	SignalBus.currency_changed.connect(func(_c: String) -> void:
		if visible:
			_refresh_ticket_bar()
			_refresh_gacha_pity()
	)
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null and meta_mgr.has_signal("tarot_updated"):
		meta_mgr.connect("tarot_updated", func() -> void:
			if visible:
				_refresh_tarot_section()
		)
	refresh_view()


func _process(delta: float) -> void:
	if not visible:
		return
	if whack_running:
		_process_whack(delta)


func _get_meta_manager() -> Node:
	return get_node_or_null("/root/MetaSystemsManager")


func _load_fallback_tarot_json() -> void:
	if not FileAccess.file_exists("res://data/tarot_22.json"):
		return
	var f: FileAccess = FileAccess.open("res://data/tarot_22.json", FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_fallback_tarot_data = parsed as Dictionary


func _build_ui() -> void:
	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 6)
	add_child(root_vb)

	# Compact Cozy Header
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.SKY, CandyTheme.COCOA, 3, 16, 2, 12, 6))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title: Label = CandyTheme.make_label("兔兔糖果游乐厅 · 街机 · 星光天文台 & 抓娃娃", 17, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(38.0, 32.0)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 16)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_stop_running_minigames()
		_close_odds_modal()
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Sleek Single-Row 9-Tab Pastel Pill Strip (all 9 fit cleanly in 642px with ZERO clipping or scrollbar!)
	tab_scroll = ScrollContainer.new()
	tab_scroll.custom_minimum_size = Vector2(0.0, 40.0)
	tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	root_vb.add_child(tab_scroll)

	var tab_hbox: HBoxContainer = HBoxContainer.new()
	tab_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hbox.add_theme_constant_override("separation", 3)
	tab_scroll.add_child(tab_hbox)

	var tab_meta: Array = [
		["whack", "打地鼠", CandyTheme.STAR_YELLOW, 68.0],
		["slice", "切糖果", CandyTheme.PINK, 68.0],
		["watersort", "倒糖浆", CandyTheme.SKY, 68.0],
		["memory", "翻牌记", CandyTheme.PEACH, 68.0],
		["plinko", "弹珠台", CandyTheme.MINT, 68.0],
		["bakery", "马卡龙", CandyTheme.PINK_BRIGHT, 68.0],
		["tarot", "天文台", CandyTheme.LAVENDER, 68.0],
		["gacha", "扭蛋机", CandyTheme.STAR_GOLD, 68.0],
		["claw", "抓娃娃", CandyTheme.PINK, 68.0],
	]
	for i in range(tab_meta.size()):
		var entry: Array = tab_meta[i] as Array
		var b: _ArcadeTabPill = _ArcadeTabPill.new(str(entry[0]), str(entry[1]), entry[2] as Color)
		b.custom_minimum_size = Vector2(float(entry[3]), 34.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		b.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			set_active_tab(idx)
		)
		tab_hbox.add_child(b)
		tab_buttons.append({"btn": b, "col": entry[2]})

	# Build all 9 tab containers (0..7 preserved at exact indices + Tab 8 Claw Machine)
	tab_roots.append(_build_whack_tab(root_vb))      # 0
	tab_roots.append(_build_slice_tab(root_vb))      # 1
	tab_roots.append(_build_watersort_tab(root_vb))  # 2
	tab_roots.append(_build_memory_tab(root_vb))     # 3
	tab_roots.append(_build_plinko_tab(root_vb))     # 4
	tab_roots.append(_build_bakery_tab(root_vb))     # 5
	tab_roots.append(_build_divination_tab(root_vb)) # 6 (Starlight Observatory + 22 Tarot)
	tab_roots.append(_build_gacha_tab(root_vb))      # 7
	tab_roots.append(_build_claw_tab(root_vb))       # 8 (Candy Claw Machine)


func _style_compact_tab_pill(btn: Button, bg: Color, active: bool) -> void:
	if btn is _ArcadeTabPill:
		(btn as _ArcadeTabPill).set_active_state(active)
		return
	var border_col: Color = CandyTheme.COCOA_DARK if active else CandyTheme.COCOA
	var bw: int = 3 if active else 2
	var fill: Color = bg if active else bg.lerp(CandyTheme.CREAM, 0.48)
	btn.add_theme_stylebox_override("normal", CandyTheme.make_button_style(fill, border_col, bw, 999, 2.0 if active else 1.0, 8, 4))
	btn.add_theme_stylebox_override("hover", CandyTheme.make_button_style(fill.lightened(0.06), border_col, bw, 999, 2.0, 8, 4))
	btn.add_theme_stylebox_override("pressed", CandyTheme.make_button_style(fill.darkened(0.06), CandyTheme.COCOA_DARK, bw, 999, 0.5, 8, 4))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	btn.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
	btn.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
	btn.add_theme_font_size_override("font_size", 13)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ensure_active_tab_visible() -> void:
	if tab_scroll == null or active_tab < 0 or active_tab >= tab_buttons.size():
		return
	var info: Dictionary = tab_buttons[active_tab] as Dictionary
	var btn: Control = info["btn"] as Control
	if btn == null or not is_instance_valid(btn):
		return
	var target_x: float = btn.position.x + btn.size.x * 0.5 - tab_scroll.size.x * 0.5
	tab_scroll.scroll_horizontal = maxi(0, int(round(target_x)))


func _stop_running_minigames() -> void:
	whack_running = false
	if slice_canvas != null:
		slice_canvas.running = false
	if plinko_widget != null:
		plinko_widget.stop_activity()
	if claw_widget != null:
		claw_widget.stop_activity()


# ==============================================================================
# Tab Builders (0..7)
# ==============================================================================
func _build_whack_tab(parent: VBoxContainer) -> Control:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)

	var top: PanelContainer = PanelContainer.new()
	top.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 2, 14, 0, 10, 6))
	vb.add_child(top)
	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	top.add_child(tvb)
	lbl_whack_info = CandyTheme.make_label("🐹 仓鼠 +10  ·  ⭐星星糖 +30  ·  🐰别敲兔兔 -15", 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	tvb.add_child(lbl_whack_info)
	pb_whack_time = ProgressBar.new()
	pb_whack_time.min_value = 0.0
	pb_whack_time.max_value = 25.0
	pb_whack_time.value = 25.0
	pb_whack_time.show_percentage = false
	pb_whack_time.custom_minimum_size = Vector2(0, 14)
	tvb.add_child(pb_whack_time)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	for i in range(9):
		var hole: WhackHoleCanvas = WhackHoleCanvas.new(i)
		hole.bonked.connect(_on_whack_hole_bonked)
		grid.add_child(hole)
		whack_holes.append(hole)

	btn_whack_start = Button.new()
	btn_whack_start.text = "🔨 开始打地鼠（25秒挑战！）"
	btn_whack_start.custom_minimum_size = Vector2(0, 48)
	CandyTheme.style_button(btn_whack_start, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 18, 3, 17)
	btn_whack_start.pressed.connect(_start_whack_game)
	vb.add_child(btn_whack_start)
	return vb


func _build_slice_tab(parent: VBoxContainer) -> Control:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.visible = false
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)

	lbl_slice_info = CandyTheme.make_label("得分：0  ·  剩余：30.0s  ·  切糖果，千万别切到兔兔！", 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(lbl_slice_info)

	slice_canvas = CandySliceCanvas.new()
	slice_canvas.stats_updated.connect(func(sc: int, tl: float, st: String) -> void:
		if st == "failed_bunny":
			lbl_slice_info.text = "💥 切到兔兔啦！嘭💥 挑战失败（本次得分 %d）" % sc
		elif st == "won":
			lbl_slice_info.text = "🎉 挑战成功！最终得分：%d" % sc
		else:
			lbl_slice_info.text = "🍬 得分：%d   ·   ⏰ 剩余：%.1fs" % [sc, tl]
	)
	slice_canvas.round_finished.connect(_on_slice_round_finished)
	vb.add_child(slice_canvas)

	btn_slice_start = Button.new()
	btn_slice_start.text = "🔪 开始切糖果（30秒挑战！）"
	btn_slice_start.custom_minimum_size = Vector2(0, 48)
	CandyTheme.style_button(btn_slice_start, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 18, 3, 17)
	btn_slice_start.pressed.connect(func() -> void:
		CandyTheme.play_sfx("pop")
		btn_slice_start.text = "🔄 重新挑战切糖果"
		slice_canvas.start_round()
	)
	vb.add_child(btn_slice_start)
	return vb


func _build_watersort_tab(parent: VBoxContainer) -> Control:
	watersort_widget = ExtraMinigames.CandyWaterSortWidget.new()
	watersort_widget.visible = false
	watersort_widget.reward_earned.connect(_refresh_ticket_bar)
	parent.add_child(watersort_widget)
	return watersort_widget


func _build_memory_tab(parent: VBoxContainer) -> Control:
	memory_widget = ExtraMinigames.CandyMemoryWidget.new()
	memory_widget.visible = false
	memory_widget.reward_earned.connect(_refresh_ticket_bar)
	parent.add_child(memory_widget)
	return memory_widget


func _build_plinko_tab(parent: VBoxContainer) -> Control:
	plinko_widget = ExtraMinigames.CandyPlinkoWidget.new()
	plinko_widget.visible = false
	plinko_widget.reward_earned.connect(_refresh_ticket_bar)
	parent.add_child(plinko_widget)
	return plinko_widget


func _build_bakery_tab(parent: VBoxContainer) -> Control:
	bakery_widget = ExtraMinigames.BakeryScrubWidget.new()
	bakery_widget.visible = false
	bakery_widget.reward_earned.connect(_refresh_ticket_bar)
	parent.add_child(bakery_widget)
	return bakery_widget


func _build_divination_tab(parent: VBoxContainer) -> Control:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.visible = false
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	scroll.add_child(vb)

	# === Starlight Observatory Animated Dome Header ===
	obs_dome_header = ObservatoryDomeCanvas.new()
	vb.add_child(obs_dome_header)

	# === Part A: 5-Mode Starlight Observatory (Cats & Soup Parity Bunny Reroll) ===
	var p2: PanelContainer = PanelContainer.new()
	p2.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 18, 3, 12, 10))
	vb.add_child(p2)
	var p2_vb: VBoxContainer = VBoxContainer.new()
	p2_vb.add_theme_constant_override("separation", 8)
	p2.add_child(p2_vb)

	var obs_title_hb: HBoxContainer = HBoxContainer.new()
	p2_vb.add_child(obs_title_hb)
	var obs_title_lbl: Label = CandyTheme.make_label("星光天文台 · 5 模式兔兔观星洗练", 16, CandyTheme.COCOA_DARK)
	obs_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obs_title_hb.add_child(obs_title_lbl)

	# Target Bunny Selector Card
	var sel_card: PanelContainer = PanelContainer.new()
	sel_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 14, 0, 8, 6))
	p2_vb.add_child(sel_card)

	var sel_hb: HBoxContainer = HBoxContainer.new()
	sel_hb.add_theme_constant_override("separation", 8)
	sel_card.add_child(sel_hb)

	var b_prev: Button = Button.new()
	b_prev.text = "◀"
	b_prev.custom_minimum_size = Vector2(40.0, 56.0)
	CandyTheme.style_button(b_prev, CandyTheme.CREAM, CandyTheme.COCOA_DARK, 12, 2, 16)
	b_prev.pressed.connect(_cycle_div_bunny.bind(-1))
	sel_hb.add_child(b_prev)

	obs_bunny_portrait = ObservatoryBunnyPortrait.new()
	sel_hb.add_child(obs_bunny_portrait)

	lbl_div_bunny_info = CandyTheme.make_label("选择一只兔兔", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_LEFT)
	lbl_div_bunny_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_div_bunny_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sel_hb.add_child(lbl_div_bunny_info)

	var b_next: Button = Button.new()
	b_next.text = "▶"
	b_next.custom_minimum_size = Vector2(40.0, 56.0)
	CandyTheme.style_button(b_next, CandyTheme.CREAM, CandyTheme.COCOA_DARK, 12, 2, 16)
	b_next.pressed.connect(_cycle_div_bunny.bind(1))
	sel_hb.add_child(b_next)

	# 5 Observatory Mode Pills (2 clean rows: 3 on row 1, 2 on row 2)
	var mode_specs: Array = [
		{"mode": 0, "title": "重塑品种+技能", "sub": "1券/30星糖", "col": CandyTheme.LAVENDER},
		{"mode": 1, "title": "仅换外观", "sub": "保留技能 · 35星糖", "col": CandyTheme.PINK},
		{"mode": 2, "title": "仅洗技能", "sub": "可锁定 · 40星糖", "col": CandyTheme.SKY},
		{"mode": 3, "title": "指定品种券", "sub": "自选16种 · 80星糖", "col": CandyTheme.MINT},
		{"mode": 4, "title": "限定星光召唤", "sub": "保底史诗+ · 60星糖", "col": CandyTheme.STAR_YELLOW},
	]
	obs_mode_buttons.clear()
	var mode_row1: HBoxContainer = HBoxContainer.new()
	mode_row1.add_theme_constant_override("separation", 6)
	p2_vb.add_child(mode_row1)
	var mode_row2: HBoxContainer = HBoxContainer.new()
	mode_row2.add_theme_constant_override("separation", 6)
	p2_vb.add_child(mode_row2)

	for m_v in mode_specs:
		var ms: Dictionary = m_v as Dictionary
		var m_idx: int = int(ms["mode"])
		var m_btn: Button = Button.new()
		m_btn.text = "%s\n%s" % [str(ms["title"]), str(ms["sub"])]
		m_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_btn.custom_minimum_size = Vector2(0.0, 48.0)
		CandyTheme.attach_press_bounce(m_btn)
		var captured_mode: int = m_idx
		m_btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_select_observatory_mode(captured_mode)
		)
		if m_idx < 3:
			mode_row1.add_child(m_btn)
		else:
			mode_row2.add_child(m_btn)
		obs_mode_buttons.append({"mode": m_idx, "btn": m_btn, "col": ms["col"]})

	# Mode 2 Controls: Primary / Sub Skill Lock CheckBoxes
	obs_lock_box = HBoxContainer.new()
	obs_lock_box.visible = false
	obs_lock_box.add_theme_constant_override("separation", 12)
	p2_vb.add_child(obs_lock_box)

	chk_obs_lock_primary = CheckBox.new()
	chk_obs_lock_primary.text = "锁定主技能（+25 星星糖）"
	chk_obs_lock_primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk_obs_lock_primary.add_theme_font_size_override("font_size", 13)
	chk_obs_lock_primary.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_primary.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_primary.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_primary.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chk_obs_lock_primary.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chk_obs_lock_primary.toggled.connect(func(on: bool) -> void:
		CandyTheme.play_sfx("click")
		if on and chk_obs_lock_sub != null and chk_obs_lock_sub.button_pressed:
			chk_obs_lock_sub.button_pressed = false
		_update_observatory_cost_hint()
	)
	obs_lock_box.add_child(chk_obs_lock_primary)

	chk_obs_lock_sub = CheckBox.new()
	chk_obs_lock_sub.text = "锁定副技能（+25 星星糖）"
	chk_obs_lock_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk_obs_lock_sub.add_theme_font_size_override("font_size", 13)
	chk_obs_lock_sub.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_sub.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_sub.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
	chk_obs_lock_sub.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chk_obs_lock_sub.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chk_obs_lock_sub.toggled.connect(func(on: bool) -> void:
		CandyTheme.play_sfx("click")
		if on and chk_obs_lock_primary != null and chk_obs_lock_primary.button_pressed:
			chk_obs_lock_primary.button_pressed = false
		_update_observatory_cost_hint()
	)
	obs_lock_box.add_child(chk_obs_lock_sub)

	# Mode 3 Controls: Specific Breed Dropdown (All 16 breeds!)
	obs_breed_box = HBoxContainer.new()
	obs_breed_box.visible = false
	obs_breed_box.add_theme_constant_override("separation", 8)
	p2_vb.add_child(obs_breed_box)
	obs_breed_box.add_child(CandyTheme.make_label("指定目标品种：", 13, CandyTheme.COCOA_DARK))

	opt_obs_breed = OptionButton.new()
	opt_obs_breed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_obs_breed.custom_minimum_size = Vector2(0.0, 36.0)
	opt_obs_breed.add_theme_font_size_override("font_size", 13)
	opt_obs_breed.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	opt_obs_breed.add_theme_stylebox_override("normal", CandyTheme.make_button_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 12, 1.0, 10, 4))
	opt_obs_breed.add_theme_stylebox_override("hover", CandyTheme.make_button_style(CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.4), CandyTheme.COCOA, 2, 12, 1.0, 10, 4))
	opt_obs_breed.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	opt_obs_breed.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_populate_observatory_breeds()
	opt_obs_breed.item_selected.connect(func(_idx: int) -> void:
		CandyTheme.play_sfx("click")
		_update_observatory_cost_hint()
	)
	obs_breed_box.add_child(opt_obs_breed)

	# Live Cost Summary & Execute Action Button
	lbl_obs_cost_hint = CandyTheme.make_label("消耗：优先 1 张占卜券，否则 30 星星糖", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_obs_cost_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p2_vb.add_child(lbl_obs_cost_hint)

	btn_obs_execute = Button.new()
	btn_obs_execute.text = "开启星光观测洗练"
	btn_obs_execute.custom_minimum_size = Vector2(0.0, 46.0)
	CandyTheme.style_button(btn_obs_execute, CandyTheme.LAVENDER, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_obs_execute.pressed.connect(_on_execute_observatory_reroll)
	p2_vb.add_child(btn_obs_execute)

	lbl_div_reroll_result = CandyTheme.make_label("选择上方 5 种观星模式，自由定制兔兔的外观毛色、主技能星级与副技能！", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_div_reroll_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p2_vb.add_child(lbl_div_reroll_result)

	# === Part B: Complete 22 Major Arcana Bunny Candy Tarot ===
	var p1: PanelContainer = PanelContainer.new()
	p1.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 3, 18, 2, 10, 10))
	vb.add_child(p1)
	var p1_vb: VBoxContainer = VBoxContainer.new()
	p1_vb.add_theme_constant_override("separation", 8)
	p1.add_child(p1_vb)

	var t_hdr: HBoxContainer = HBoxContainer.new()
	t_hdr.add_theme_constant_override("separation", 6)
	p1_vb.add_child(t_hdr)
	var t_title: Label = CandyTheme.make_label("22 张兔兔大阿卡纳塔罗", 16, CandyTheme.COCOA_DARK)
	t_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_hdr.add_child(t_title)

	lbl_tarot_progress = CandyTheme.make_label("已收集 0/22 张 · 倍率 ×1.00", 13, CandyTheme.LAVENDER_DEEP, HORIZONTAL_ALIGNMENT_RIGHT)
	t_hdr.add_child(lbl_tarot_progress)

	# 4 Tarot Set Multipliers Grid
	tarot_sets_grid = GridContainer.new()
	tarot_sets_grid.columns = 2
	tarot_sets_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tarot_sets_grid.add_theme_constant_override("h_separation", 6)
	tarot_sets_grid.add_theme_constant_override("v_separation", 6)
	p1_vb.add_child(tarot_sets_grid)

	# Featured Tarot Reveal Card
	tarot_reveal_panel = PanelContainer.new()
	tarot_reveal_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.LAVENDER_DEEP, 3, 16, 2, 12, 10))
	p1_vb.add_child(tarot_reveal_panel)

	var rev_vb: VBoxContainer = VBoxContainer.new()
	rev_vb.add_theme_constant_override("separation", 4)
	tarot_reveal_panel.add_child(rev_vb)

	lbl_tarot_card_title = CandyTheme.make_label("点击下方抽取今日兔兔大阿卡纳牌", 16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	rev_vb.add_child(lbl_tarot_card_title)
	lbl_tarot_card_blessing = CandyTheme.make_label("集齐 22 张糖果塔罗牌与 4 套阿卡纳主题，永久提升全糖果塔产出倍率！", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_tarot_card_blessing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rev_vb.add_child(lbl_tarot_card_blessing)
	lbl_tarot_card_status = CandyTheme.make_label("每日赠送 1 次免费抽牌机会，也可消耗占卜券/星星糖继续收集～", 12, CandyTheme.PINK_DEEP, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_tarot_card_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rev_vb.add_child(lbl_tarot_card_status)

	# Draw Buttons Row
	var draw_hb: HBoxContainer = HBoxContainer.new()
	draw_hb.add_theme_constant_override("separation", 8)
	p1_vb.add_child(draw_hb)

	btn_tarot_free = Button.new()
	btn_tarot_free.text = "今日免费抽塔罗 (1/1)"
	btn_tarot_free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tarot_free.custom_minimum_size = Vector2(0, 42)
	CandyTheme.style_button(btn_tarot_free, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 14, 3, 14)
	btn_tarot_free.pressed.connect(_on_draw_tarot_pressed.bind(true))
	draw_hb.add_child(btn_tarot_free)

	btn_tarot_paid = Button.new()
	btn_tarot_paid.text = "占卜券 / 星星糖再抽"
	btn_tarot_paid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tarot_paid.custom_minimum_size = Vector2(0, 42)
	CandyTheme.style_button(btn_tarot_paid, CandyTheme.LAVENDER, CandyTheme.COCOA_DARK, 14, 3, 14)
	btn_tarot_paid.pressed.connect(_on_draw_tarot_pressed.bind(false))
	draw_hb.add_child(btn_tarot_paid)

	# Mini 22-Card Gallery
	p1_vb.add_child(CandyTheme.make_label("大阿卡纳迷你图鉴（点已收藏卡牌预览祝福）", 12, CandyTheme.COCOA_SOFT))
	tarot_gallery_grid = GridContainer.new()
	tarot_gallery_grid.columns = 4
	tarot_gallery_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tarot_gallery_grid.add_theme_constant_override("h_separation", 5)
	tarot_gallery_grid.add_theme_constant_override("v_separation", 5)
	p1_vb.add_child(tarot_gallery_grid)

	_select_observatory_mode(0)
	return scroll


func _build_gacha_tab(parent: VBoxContainer) -> Control:
	var vb: VBoxContainer = VBoxContainer.new()
	vb.visible = false
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 7)
	parent.add_child(vb)

	gacha_canvas = GachaMachineCanvas.new()
	vb.add_child(gacha_canvas)

	# Pity & First-3-Pulls status pill
	var pity_pill: PanelContainer = PanelContainer.new()
	pity_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 12, 5))
	vb.add_child(pity_pill)
	lbl_gacha_pity = CandyTheme.make_label("🌟 新手前3抽必出稀有+ · 软/硬保底机制已启用", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_gacha_pity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pity_pill.add_child(lbl_gacha_pity)

	# P&S Armoury Gachapon Rules Control Row: NoDuplicates toggle + Odds Modal button
	var rules_bar: PanelContainer = PanelContainer.new()
	rules_bar.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 14, 0, 10, 5))
	vb.add_child(rules_bar)

	var rules_hb: HBoxContainer = HBoxContainer.new()
	rules_hb.add_theme_constant_override("separation", 8)
	rules_bar.add_child(rules_hb)

	chk_no_duplicates = CheckBox.new()
	chk_no_duplicates.text = "🛡️ 防重复开关 (优先抽出未拥有)"
	chk_no_duplicates.button_pressed = true
	chk_no_duplicates.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk_no_duplicates.add_theme_font_size_override("font_size", 13)
	chk_no_duplicates.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	chk_no_duplicates.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
	chk_no_duplicates.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
	chk_no_duplicates.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	chk_no_duplicates.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chk_no_duplicates.toggled.connect(func(_on: bool) -> void: CandyTheme.play_sfx("click"))
	rules_hb.add_child(chk_no_duplicates)

	btn_gacha_odds = Button.new()
	btn_gacha_odds.text = "📊 概率公示"
	CandyTheme.style_pill_button(btn_gacha_odds, CandyTheme.SKY, true, 13)
	btn_gacha_odds.pressed.connect(_on_show_gacha_odds_pressed)
	rules_hb.add_child(btn_gacha_odds)

	# Pull buttons
	var pull_hb: HBoxContainer = HBoxContainer.new()
	pull_hb.add_theme_constant_override("separation", 10)
	vb.add_child(pull_hb)

	var btn_1: Button = Button.new()
	btn_1.text = "🎲 单抽扭蛋 (1次)"
	btn_1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_1.custom_minimum_size = Vector2(0, 46)
	CandyTheme.style_button(btn_1, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_1.pressed.connect(_on_gacha_pull.bind(1))
	pull_hb.add_child(btn_1)

	var btn_5: Button = Button.new()
	btn_5.text = "🎉 五连扭蛋 (5次)"
	btn_5.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_5.custom_minimum_size = Vector2(0, 46)
	CandyTheme.style_button(btn_5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_5.pressed.connect(_on_gacha_pull.bind(5))
	pull_hb.add_child(btn_5)

	var res_scroll: ScrollContainer = ScrollContainer.new()
	res_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	res_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(res_scroll)

	gacha_results_box = GridContainer.new()
	gacha_results_box.columns = 2
	gacha_results_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gacha_results_box.add_theme_constant_override("h_separation", 8)
	gacha_results_box.add_theme_constant_override("v_separation", 8)
	res_scroll.add_child(gacha_results_box)
	return vb


func _build_claw_tab(parent: VBoxContainer) -> Control:
	claw_widget = ClawMachineWidgetScript.new()
	claw_widget.visible = false
	claw_widget.reward_earned.connect(_refresh_ticket_bar)
	parent.add_child(claw_widget)
	return claw_widget


func open_with_context(subtab: int = 0, bunny_uid: String = "") -> void:
	var target_tab: int = subtab
	if not bunny_uid.is_empty():
		div_bunny_uid = bunny_uid
		# Backwards-compat: v1.0 callers sent subtab=2 with bunny_uid for Divination/Reroll!
		if target_tab == 2:
			target_tab = TAB_TAROT
	set_active_tab(target_tab)


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, tab_roots.size() - 1)
	if active_tab != TAB_WHACK:
		whack_running = false
	if active_tab != TAB_SLICE and slice_canvas != null:
		slice_canvas.running = false
	if active_tab != TAB_PLINKO and plinko_widget != null:
		plinko_widget.stop_activity()
	if active_tab != TAB_CLAW and claw_widget != null:
		claw_widget.stop_activity()
	if active_tab != TAB_GACHA:
		_close_odds_modal()

	for i in range(tab_roots.size()):
		(tab_roots[i] as Control).visible = (i == active_tab)
		var info: Dictionary = tab_buttons[i] as Dictionary
		_style_compact_tab_pill(info["btn"] as Button, info["col"] as Color, i == active_tab)
	call_deferred("_ensure_active_tab_visible")
	refresh_view()


func refresh_view() -> void:
	_refresh_ticket_bar()
	_refresh_tarot_section()
	_refresh_divination_bunny()
	_refresh_gacha_pity()
	if claw_widget != null:
		claw_widget.refresh_view()
	for i in range(tab_buttons.size()):
		var info: Dictionary = tab_buttons[i] as Dictionary
		_style_compact_tab_pill(info["btn"] as Button, info["col"] as Color, i == active_tab)


func _refresh_ticket_bar() -> void:
	if EconomyManager == null or lbl_tickets == null:
		return
	var star: int = int(EconomyManager.currencies.get("star_candy", 0))
	var div_t: int = int(EconomyManager.currencies.get("divination_ticket", 0))
	var gacha_t: int = int(EconomyManager.currencies.get("gacha_ticket", 0))
	var decor: int = int(EconomyManager.currencies.get("decor_points", 0))
	var sweet: int = int(EconomyManager.currencies.get("sweetness", 0))
	lbl_tickets.text = "⭐ %d · 🔮占卜券 %d · 🎟️扭蛋券 %d · 🎀装饰点 %d · 💗甜度 %d" % [star, div_t, gacha_t, decor, sweet]


# ==============================================================================
# Logic: Tab 0 Whack-a-Mole
# ==============================================================================
func _start_whack_game() -> void:
	CandyTheme.play_sfx("pop")
	whack_running = true
	whack_time_left = 25.0
	whack_score = 0
	whack_combo = 0
	whack_spawn_cd = 0.25
	for h_v in whack_holes:
		(h_v as WhackHoleCanvas).clear_entity()
	btn_whack_start.disabled = true
	btn_whack_start.text = "🔨 挑战进行中..."
	_update_whack_hud()


func _process_whack(delta: float) -> void:
	whack_time_left -= delta
	if whack_time_left <= 0.0:
		whack_time_left = 0.0
		whack_running = false
		for h_v in whack_holes:
			(h_v as WhackHoleCanvas).clear_entity()
		btn_whack_start.disabled = false
		btn_whack_start.text = "🔨 再玩一局（25秒）"
		_grant_whack_rewards()
		_update_whack_hud()
		return

	whack_spawn_cd -= delta
	if whack_spawn_cd <= 0.0:
		_spawn_whack_entity()
		whack_spawn_cd = randf_range(0.45, 0.78)
	_update_whack_hud()


func _spawn_whack_entity() -> void:
	var empty_holes: Array = []
	for h_v in whack_holes:
		var hole: WhackHoleCanvas = h_v as WhackHoleCanvas
		if hole.entity_type.is_empty():
			empty_holes.append(hole)
	if empty_holes.is_empty():
		return
	var pick: WhackHoleCanvas = empty_holes[randi() % empty_holes.size()] as WhackHoleCanvas
	var r: float = randf()
	if r < 0.22:
		pick.spawn_entity("bunny", randf_range(1.15, 1.5))
	elif r < 0.42:
		pick.spawn_entity("star", randf_range(0.85, 1.15))
	else:
		pick.spawn_entity("thief", randf_range(1.1, 1.45))


func _on_whack_hole_bonked(idx: int) -> void:
	if not whack_running or idx < 0 or idx >= whack_holes.size():
		return
	var hole: WhackHoleCanvas = whack_holes[idx] as WhackHoleCanvas
	if hole.entity_type.is_empty():
		return
	match hole.entity_type:
		"thief":
			CandyTheme.play_sfx("pop")
			whack_combo += 1
			var pts: int = 10 + mini(whack_combo, 5) * 2
			whack_score += pts
			hole.show_float("+%d" % pts, CandyTheme.GREEN_MATCH)
			hole.clear_entity()
		"star":
			CandyTheme.play_sfx("reward")
			whack_combo += 1
			whack_score += 30
			hole.show_float("+30 ⭐", CandyTheme.STAR_GOLD)
			hole.clear_entity()
		"bunny":
			CandyTheme.play_sfx("error")
			whack_combo = 0
			whack_score = maxi(0, whack_score - 15)
			hole.show_float("-15 呜呜!", CandyTheme.RED_WARN)
			hole.stay_timer = minf(hole.stay_timer, 0.28)
	_update_whack_hud()


func _update_whack_hud() -> void:
	pb_whack_time.value = whack_time_left
	lbl_whack_info.text = "得分：%d   ·   连击 x%d   ·   ⏰ %.1fs" % [whack_score, whack_combo, whack_time_left]


func _grant_whack_rewards() -> void:
	var decor: int = maxi(10, whack_score / 4)
	var stars: int = maxi(2, whack_score / 25)
	var rewards: Array = [
		{"type": "decor_points", "amount": decor},
		{"type": "star_candy", "amount": stars},
	]
	if EconomyManager != null:
		var bonus_gold: BigNumber = EconomyManager.get_total_cps().mul_float(float(maxi(15, whack_score / 2)))
		if bonus_gold.gt(BigNumber.zero()):
			rewards.append({"type": "gold", "amount": bonus_gold})
	if RewardPipeline != null:
		RewardPipeline.grant(rewards, "minigame_whack")
	if StatTracker != null:
		StatTracker.increment("minigames_played", 1.0)
	SignalBus.toast_message.emit("🔨 打地鼠完成！得分 %d，获得装饰点+%d、星星糖+%d！" % [whack_score, decor, stars])
	CandyTheme.play_sfx("reward")


# ==============================================================================
# Logic: Tab 1 Candy Slice Rewards
# ==============================================================================
func _on_slice_round_finished(sc: int, sliced_bunny: bool) -> void:
	if StatTracker != null:
		StatTracker.increment("minigames_played", 1.0)
	if sliced_bunny:
		SignalBus.toast_message.emit("💥 切到兔兔啦！嘭💥 挑战失败！下次要保护好小兔兔哦～")
		return
	var decor: int = maxi(15, sc / 5)
	var stars: int = maxi(4, sc / 30)
	var rewards: Array = [
		{"type": "decor_points", "amount": decor},
		{"type": "star_candy", "amount": stars},
	]
	if RewardPipeline != null:
		RewardPipeline.grant(rewards, "minigame_slice")
	SignalBus.toast_message.emit("🔪 切糖果通关！得分 %d，获得装饰点+%d、星星糖+%d！" % [sc, decor, stars])
	CandyTheme.play_sfx("reward")


# ==============================================================================
# Logic: Tab 6 — 22 Major Arcana Bunny Candy Tarot + Talent & Breed Reroll
# ==============================================================================
func _get_tarot_data_dict() -> Dictionary:
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null:
		var td_v: Variant = meta_mgr.get("tarot_data")
		if td_v is Dictionary and not (td_v as Dictionary).is_empty():
			return td_v as Dictionary
	return _fallback_tarot_data


func _get_owned_tarot_dict() -> Dictionary:
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null:
		var ot_v: Variant = meta_mgr.get("owned_tarot")
		if ot_v is Dictionary:
			return ot_v as Dictionary
	return _fallback_owned_tarot


func _is_daily_tarot_drawn() -> bool:
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null:
		return bool(meta_mgr.get("daily_tarot_drawn_today"))
	return _fallback_daily_tarot_drawn


func _get_tarot_mult_value() -> float:
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null and meta_mgr.has_method("get_tarot_multiplier"):
		return float(meta_mgr.call("get_tarot_multiplier"))
	# Fallback computation from _fallback_owned_tarot
	var td: Dictionary = _get_tarot_data_dict()
	var owned: Dictionary = _get_owned_tarot_dict()
	var bonus: float = 0.0
	var cards_v: Variant = td.get("cards", [])
	if cards_v is Array:
		for c_v in (cards_v as Array):
			if c_v is Dictionary:
				var c: Dictionary = c_v as Dictionary
				if int(owned.get(str(c.get("id", "")), 0)) > 0:
					bonus += float(c.get("owned_bonus_mult", 0.02))
	var sets_v: Variant = td.get("sets", [])
	if sets_v is Array:
		for s_v in (sets_v as Array):
			if s_v is Dictionary:
				var sd: Dictionary = s_v as Dictionary
				var cids_v: Variant = sd.get("card_ids", [])
				if cids_v is Array and not (cids_v as Array).is_empty():
					var all_ok: bool = true
					for cid in (cids_v as Array):
						if int(owned.get(str(cid), 0)) <= 0:
							all_ok = false
							break
					if all_ok:
						bonus += float(sd.get("set_bonus_mult", 0.15))
	return 1.0 + bonus


func _refresh_tarot_section() -> void:
	if tarot_sets_grid == null or tarot_gallery_grid == null:
		return
	var td: Dictionary = _get_tarot_data_dict()
	var owned: Dictionary = _get_owned_tarot_dict()
	var cards_v: Variant = td.get("cards", [])
	var cards: Array = cards_v as Array if cards_v is Array else []
	var sets_v: Variant = td.get("sets", [])
	var sets_arr: Array = sets_v as Array if sets_v is Array else []

	var owned_count: int = 0
	for c_v in cards:
		if c_v is Dictionary and int(owned.get(str((c_v as Dictionary).get("id", "")), 0)) > 0:
			owned_count += 1
	var total_cards: int = maxi(22, cards.size())
	var tarot_mult: float = _get_tarot_mult_value()
	lbl_tarot_progress.text = "已收集 %d/%d 张 · 全塔产速 ×%.2f" % [owned_count, total_cards, tarot_mult]

	# Update daily free draw button state
	var daily_used: bool = _is_daily_tarot_drawn()
	btn_tarot_free.disabled = daily_used
	btn_tarot_free.text = "✓ 今日免费占卜已领" if daily_used else "🎁 今日免费抽塔罗 (1/1)"

	# Rebuild 4 Tarot Set Multipliers Grid
	for ch in tarot_sets_grid.get_children():
		ch.queue_free()
	for s_v in sets_arr:
		if not (s_v is Dictionary):
			continue
		var sd: Dictionary = s_v as Dictionary
		var sname: String = str(sd.get("name", "阿卡纳套装"))
		var s_col: Color = CandyTheme.parse_color(sd.get("color_hex", "#D8C8F2"), CandyTheme.LAVENDER)
		var cids_v: Variant = sd.get("card_ids", [])
		var cids: Array = cids_v as Array if cids_v is Array else []
		var have_n: int = 0
		for cid in cids:
			if int(owned.get(str(cid), 0)) > 0:
				have_n += 1
		var completed: bool = (not cids.is_empty() and have_n >= cids.size())
		var bonus_pct: int = int(round(float(sd.get("set_bonus_mult", sd.get("bonus_mult", 0.15))) * 100.0))

		var pill: PanelContainer = PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg: Color = CandyTheme.GREEN_SOFT if completed else s_col.lerp(CandyTheme.WHITE, 0.45)
		var bdr: Color = CandyTheme.GREEN_MATCH if completed else CandyTheme.COCOA
		pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, bdr, 2, 12, 0, 8, 5))
		tarot_sets_grid.add_child(pill)

		var svb: VBoxContainer = VBoxContainer.new()
		svb.add_theme_constant_override("separation", 1)
		pill.add_child(svb)
		var tag_str: String = "✓ 已集齐" if completed else ("%d/%d" % [have_n, cids.size()])
		svb.add_child(CandyTheme.make_label("%s (%s)" % [sname, tag_str], 12, CandyTheme.COCOA_DARK))
		svb.add_child(CandyTheme.make_label("套装加成：产速 +%d%%" % bonus_pct, 11, CandyTheme.GREEN_MATCH if completed else CandyTheme.COCOA_SOFT))

	# Rebuild Mini 22-Card Gallery
	for ch in tarot_gallery_grid.get_children():
		ch.queue_free()
	for c_v in cards:
		if not (c_v is Dictionary):
			continue
		var card: Dictionary = c_v as Dictionary
		var cid: String = str(card.get("id", ""))
		var cnt: int = int(owned.get(cid, 0))
		var roman: String = str(card.get("roman", str(card.get("number", 0))))
		var emoji: String = str(card.get("emoji", "🔮"))
		var cname: String = str(card.get("name", cid))
		var short_name: String = cname
		if short_name.begins_with(roman + " "):
			short_name = short_name.substr(roman.length() + 1)
		if short_name.length() > 5:
			short_name = short_name.substr(0, 5)

		var cbtn: Button = Button.new()
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.custom_minimum_size = Vector2(0, 52)
		if cnt > 0:
			var card_col: Color = CandyTheme.parse_color(card.get("color_hex", "#FFE28A"), CandyTheme.STAR_YELLOW)
			cbtn.text = "%s %s\n%s ×%d" % [emoji, roman, short_name, cnt]
			CandyTheme.style_button(cbtn, card_col.lerp(CandyTheme.WHITE, 0.2), CandyTheme.COCOA_DARK, 12, 2, 11)
		else:
			cbtn.text = "🔮 %s\n???" % roman
			CandyTheme.style_button(cbtn, CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 12, 2, 11)
		var card_copy: Dictionary = card.duplicate(true)
		var owned_cnt: int = cnt
		cbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_preview_tarot_card(card_copy, owned_cnt)
		)
		tarot_gallery_grid.add_child(cbtn)

	if not _last_drawn_tarot.is_empty():
		var last_c: Dictionary = _last_drawn_tarot.get("card", {}) as Dictionary
		if not last_c.is_empty():
			var cid_l: String = str(last_c.get("id", ""))
			_render_tarot_showcase(last_c, bool(_last_drawn_tarot.get("is_new", false)), str(_last_drawn_tarot.get("blessing_text", "")), str(_last_drawn_tarot.get("set_completed", "")), int(owned.get(cid_l, 1)))


func _preview_tarot_card(card: Dictionary, owned_cnt: int) -> void:
	if owned_cnt <= 0:
		var roman: String = str(card.get("roman", ""))
		lbl_tarot_card_title.text = "🔮 阿卡纳 No.%s（尚未解锁）" % roman
		lbl_tarot_card_blessing.text = "抽中此张大阿卡纳牌即可解锁它的甜蜜祝福与永久全塔产出加成！"
		lbl_tarot_card_status.text = "提示：点击上方抽牌按钮开启收集～"
		tarot_reveal_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 16, 1, 12, 10))
		return
	_render_tarot_showcase(card, false, str(card.get("blessing_text", "")), "", owned_cnt)


func _render_tarot_showcase(card: Dictionary, is_new: bool, blessing_text: String, set_completed: String, owned_cnt: int) -> void:
	var emoji: String = str(card.get("emoji", "🔮"))
	var cname: String = str(card.get("name", "神秘阿卡纳"))
	var bless: String = blessing_text if not blessing_text.is_empty() else str(card.get("blessing_text", "甜蜜与好运常伴左右！"))
	var bg_col: Color = CandyTheme.parse_color(card.get("color_hex", "#FFF5E4"), CandyTheme.CREAM)
	var acc_col: Color = CandyTheme.parse_color(card.get("accent_hex", "#A78BD9"), CandyTheme.LAVENDER_DEEP)
	tarot_reveal_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg_col.lerp(CandyTheme.WHITE, 0.35), acc_col, 3, 16, 3, 12, 10))

	lbl_tarot_card_title.text = "%s 【%s】 %s" % [emoji, cname, emoji]
	lbl_tarot_card_blessing.text = "「%s」" % bless
	var bonus_pct: int = int(round(float(card.get("owned_bonus_mult", 0.02)) * 100.0))
	var status_parts: PackedStringArray = []
	if is_new:
		status_parts.append("🆕 新点亮阿卡纳！永久产速 +%d%%" % bonus_pct)
	else:
		status_parts.append("✨ 已收藏 ×%d（单卡加成 +%d%%）" % [maxi(1, owned_cnt), bonus_pct])
	if not set_completed.is_empty():
		status_parts.append("🎉 集齐套装【%s】！" % set_completed)
	lbl_tarot_card_status.text = "  ·  ".join(status_parts)


func _on_draw_tarot_pressed(use_free_daily: bool) -> void:
	var meta_mgr: Node = _get_meta_manager()
	var result: Dictionary = {}

	if meta_mgr != null and meta_mgr.has_method("draw_tarot_card"):
		var res_v: Variant = meta_mgr.call("draw_tarot_card", use_free_daily)
		if res_v is Dictionary:
			result = res_v as Dictionary
	else:
		result = _fallback_draw_tarot(use_free_daily)

	var card_v: Variant = result.get("card", {})
	var card: Dictionary = card_v as Dictionary if card_v is Dictionary else {}
	if card.is_empty() or not bool(result.get("ok", not card.is_empty())):
		if meta_mgr == null:
			CandyTheme.play_sfx("error")
			var reason: String = str(result.get("reason", "占卜券或星星糖不足（或今日免费次数已用完）"))
			SignalBus.toast_message.emit("🔮 无法抽取塔罗：%s" % reason)
		return

	_last_drawn_tarot = result
	CandyTheme.play_sfx("sparkle")

	# Cute elastic flip pop animation on the showcase card
	tarot_reveal_panel.pivot_offset = tarot_reveal_panel.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(tarot_reveal_panel, "scale:x", 0.08, 0.12)
	tw.tween_callback(func() -> void:
		_refresh_tarot_section()
		_refresh_ticket_bar()
	)
	tw.tween_property(tarot_reveal_panel, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var cname: String = str(card.get("name", "阿卡纳"))
	var set_done: String = str(result.get("set_completed", ""))
	if not set_done.is_empty():
		CandyTheme.play_sfx("unlock")
		SignalBus.toast_message.emit("🎉 抽到【%s】并集齐阿卡纳套装【%s】！" % [cname, set_done])
	else:
		SignalBus.toast_message.emit("🔮 抽到塔罗牌【%s】！" % cname)


func _fallback_draw_tarot(use_free_daily: bool) -> Dictionary:
	var cards_v: Variant = _fallback_tarot_data.get("cards", [])
	var cards: Array = cards_v as Array if cards_v is Array else []
	if cards.is_empty():
		return {}
	if use_free_daily:
		if _fallback_daily_tarot_drawn:
			return {"reason": "今日免费占卜已领取"}
		_fallback_daily_tarot_drawn = true
	else:
		var paid: bool = false
		if EconomyManager != null:
			if EconomyManager.spend_currency("divination_ticket", 1):
				paid = true
			elif EconomyManager.spend_currency("star_candy", 40):
				paid = true
		if not paid:
			return {"reason": "需要 1 张占卜券或 40 星星糖"}
	var picked: Dictionary = cards[randi() % cards.size()] as Dictionary
	var cid: String = str(picked.get("id", ""))
	var is_new: bool = int(_fallback_owned_tarot.get(cid, 0)) <= 0
	_fallback_owned_tarot[cid] = int(_fallback_owned_tarot.get(cid, 0)) + 1
	var rw_v: Variant = picked.get("blessing_reward", {})
	if rw_v is Dictionary and not (rw_v as Dictionary).is_empty() and RewardPipeline != null:
		RewardPipeline.grant([rw_v], "tarot_22")
	return {
		"card": picked,
		"is_new": is_new,
		"blessing_text": str(picked.get("blessing_text", "")),
		"set_completed": "",
	}


func _cycle_div_bunny(step: int) -> void:
	CandyTheme.play_sfx("click")
	if GameManager == null or GameManager.bunnies.is_empty():
		return
	var keys: Array = GameManager.bunnies.keys()
	var idx: int = keys.find(div_bunny_uid)
	if idx < 0:
		idx = 0
	idx = (idx + step + keys.size()) % keys.size()
	div_bunny_uid = str(keys[idx])
	_refresh_divination_bunny()


func _populate_observatory_breeds() -> void:
	if opt_obs_breed == null or DataRegistry == null:
		return
	opt_obs_breed.clear()
	_obs_breed_ids.clear()
	for b_v in DataRegistry.get_all_breed_defs():
		if not (b_v is Dictionary):
			continue
		var bd: Dictionary = b_v as Dictionary
		var bid: String = str(bd.get("id", ""))
		if bid.is_empty():
			continue
		var bname: String = str(bd.get("name", bid))
		var rar: String = CandyTheme.get_rarity_label(str(bd.get("rarity", "common")))
		_obs_breed_ids.append(bid)
		opt_obs_breed.add_item("[%s] %s" % [rar, bname])


func _select_observatory_mode(mode: int) -> void:
	obs_active_mode = clampi(mode, 0, 4)
	for entry_v in obs_mode_buttons:
		var entry: Dictionary = entry_v as Dictionary
		var m_idx: int = int(entry["mode"])
		var btn: Button = entry["btn"] as Button
		var col: Color = entry["col"] as Color
		var active: bool = (m_idx == obs_active_mode)
		var fill: Color = col if active else col.lerp(CandyTheme.CREAM, 0.56)
		var bdr: Color = CandyTheme.COCOA_DARK if active else CandyTheme.COCOA
		var bw: int = 3 if active else 2
		btn.add_theme_stylebox_override("normal", CandyTheme.make_button_style(fill, bdr, bw, 14, 2.5 if active else 1.0, 6, 4))
		btn.add_theme_stylebox_override("hover", CandyTheme.make_button_style(fill.lightened(0.06), bdr, bw, 14, 2.0, 6, 4))
		btn.add_theme_stylebox_override("pressed", CandyTheme.make_button_style(fill.darkened(0.05), CandyTheme.COCOA_DARK, bw, 14, 0.5, 6, 4))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
		btn.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
		btn.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
		btn.add_theme_font_size_override("font_size", 12)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if obs_lock_box != null:
		obs_lock_box.visible = (obs_active_mode == 2)
	if obs_breed_box != null:
		obs_breed_box.visible = (obs_active_mode == 3)
	_update_observatory_cost_hint()


func _update_observatory_cost_hint() -> void:
	if lbl_obs_cost_hint == null or btn_obs_execute == null:
		return
	var div_t: int = int(EconomyManager.currencies.get("divination_ticket", 0)) if EconomyManager != null else 0
	var stars: int = int(EconomyManager.currencies.get("star_candy", 0)) if EconomyManager != null else 0
	var lock_p: bool = chk_obs_lock_primary != null and chk_obs_lock_primary.button_pressed
	var lock_s: bool = chk_obs_lock_sub != null and chk_obs_lock_sub.button_pressed
	var lock_extra: int = (25 if lock_p else 0) + (25 if lock_s else 0)

	match obs_active_mode:
		0:
			lbl_obs_cost_hint.text = "重塑外观 + 主/副技能 · 消耗：1 张占卜券（余 %d）或 30 星星糖（余 %d）" % [div_t, stars]
			btn_obs_execute.text = "模式 1 · 重塑品种与全部技能"
			CandyTheme.style_button(btn_obs_execute, CandyTheme.LAVENDER, CandyTheme.COCOA_DARK, 16, 3, 15)
		1:
			lbl_obs_cost_hint.text = "仅焕新兔兔品种外观，100%% 保留当前星级与技能 · 消耗：1 占卜券（余 %d）或 35 星星糖（余 %d）" % [div_t, stars]
			btn_obs_execute.text = "模式 2 · 仅换兔兔外观（保留技能）"
			CandyTheme.style_button(btn_obs_execute, CandyTheme.PINK, CandyTheme.COCOA_DARK, 16, 3, 15)
		2:
			var lock_txt: String = "（额外锁定费 +%d 星星糖）" % lock_extra if lock_extra > 0 else "（可勾选锁定主技能或副技能）"
			lbl_obs_cost_hint.text = "仅洗练技能 %s · 消耗：1 占卜券（余 %d）或 %d 星星糖（余 %d）" % [lock_txt, div_t, 40 + lock_extra, stars]
			btn_obs_execute.text = "模式 3 · 仅洗练兔兔技能"
			CandyTheme.style_button(btn_obs_execute, CandyTheme.SKY, CandyTheme.COCOA_DARK, 16, 3, 15)
		3:
			var chosen_name: String = opt_obs_breed.get_item_text(opt_obs_breed.selected) if (opt_obs_breed != null and opt_obs_breed.selected >= 0) else "自选品种"
			lbl_obs_cost_hint.text = "精准变身【%s】且保留全部技能 · 消耗：80 星星糖（余 %d）" % [chosen_name, stars]
			btn_obs_execute.text = "模式 4 · 使用指定品种券 (80 星星糖)"
			CandyTheme.style_button(btn_obs_execute, CandyTheme.MINT, CandyTheme.COCOA_DARK, 16, 3, 15)
		4:
			lbl_obs_cost_hint.text = "观星呼唤限定星光毛色，必定出现史诗/传说稀有品种 · 消耗：60 星星糖（余 %d）" % stars
			btn_obs_execute.text = "模式 5 · 限定星光品种召唤 (60 星星糖)"
			CandyTheme.style_button(btn_obs_execute, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 16, 3, 15)


func _get_sub_skill_display(sub_ids: Array) -> String:
	if sub_ids.is_empty():
		return "无副技能"
	var pool_v: Variant = DataRegistry.bunnies_data.get("secondary_skill_pool", []) if DataRegistry != null else []
	var pool: Array = pool_v as Array if pool_v is Array else []
	var names: PackedStringArray = []
	for sid_v in sub_ids:
		if sid_v is Dictionary:
			var sd: Dictionary = sid_v as Dictionary
			var d_name: String = str(sd.get("name", sd.get("id", "副技能")))
			var d_val: float = float(sd.get("bonus_value", 0.0))
			if d_val > 0.0:
				names.append("%s (+%d%%)" % [d_name, int(round(d_val * 100.0))])
			else:
				names.append(d_name)
			continue
		var sid: String = str(sid_v)
		var found_name: String = sid
		for item_v in pool:
			if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == sid:
				var item_d: Dictionary = item_v as Dictionary
				var iname: String = str(item_d.get("name", sid))
				var ival: float = float(item_d.get("bonus_value", 0.0))
				found_name = ("%s (+%d%%)" % [iname, int(round(ival * 100.0))]) if ival > 0.0 else iname
				break
		names.append(found_name)
	return " · ".join(names)


func _refresh_divination_bunny() -> void:
	if lbl_div_bunny_info == null:
		return
	if GameManager == null or DataRegistry == null or GameManager.bunnies.is_empty():
		lbl_div_bunny_info.text = "暂无可洗练兔兔"
		_update_observatory_cost_hint()
		return
	if div_bunny_uid.is_empty() or not GameManager.bunnies.has(div_bunny_uid):
		div_bunny_uid = str(GameManager.bunnies.keys()[0])
	var b: Dictionary = GameManager.bunnies[div_bunny_uid] as Dictionary
	var bname: String = str(b.get("name", "小糖兔"))
	var breed_id: String = str(b.get("breed_id", ""))
	var breed_def: Dictionary = DataRegistry.get_breed_def(breed_id)
	var breed_cn: String = str(breed_def.get("name", "奶油兔"))
	var rar_cn: String = CandyTheme.get_rarity_label(str(b.get("rarity", breed_def.get("rarity", "common"))))
	var st_def: Dictionary = DataRegistry.get_station_def(str(b.get("primary_skill_station_id", "")))
	var st_cn: String = str(st_def.get("name", "通用技能"))
	var stars: int = clampi(int(b.get("primary_stars", 1)), 1, 5)
	var subs_v: Variant = b.get("secondary_skills", [])
	var sub_txt: String = _get_sub_skill_display(subs_v as Array if subs_v is Array else [])
	lbl_div_bunny_info.text = "%s · [%s] %s\n主技能：%s  %s\n副技能：%s" % [
		bname, rar_cn, breed_cn, st_cn, "★".repeat(stars) + "☆".repeat(5 - stars), sub_txt
	]
	if obs_bunny_portrait != null:
		obs_bunny_portrait.set_bunny_breed(breed_id, breed_def)
	if opt_obs_breed != null and opt_obs_breed.item_count == 0:
		_populate_observatory_breeds()
	_update_observatory_cost_hint()


func _on_execute_observatory_reroll() -> void:
	if GameManager == null or div_bunny_uid.is_empty():
		return
	var lock_p: bool = (obs_active_mode == 2) and chk_obs_lock_primary != null and chk_obs_lock_primary.button_pressed
	var lock_s: bool = (obs_active_mode == 2) and chk_obs_lock_sub != null and chk_obs_lock_sub.button_pressed
	var spec_breed: String = ""
	if obs_active_mode == 3 and opt_obs_breed != null and opt_obs_breed.selected >= 0 and opt_obs_breed.selected < _obs_breed_ids.size():
		spec_breed = _obs_breed_ids[opt_obs_breed.selected]

	var res: Dictionary = GameManager.reroll_bunny_observatory(div_bunny_uid, obs_active_mode, lock_p, lock_s, spec_breed)
	if not bool(res.get("ok", false)):
		var reason: String = str(res.get("reason", ""))
		match reason:
			"all_locked":
				lbl_div_reroll_result.text = "主技能与副技能不能同时锁定，请只勾选其中一项～"
			"invalid_breed":
				lbl_div_reroll_result.text = "请先从下拉菜单选择目标兔兔品种！"
			_:
				lbl_div_reroll_result.text = "占卜券或星星糖不足，快去收糖果或玩抓娃娃补充吧～"
		_update_observatory_cost_hint()
		return

	if obs_dome_header != null:
		obs_dome_header.trigger_starlight_flash()
	_refresh_divination_bunny()
	_refresh_ticket_bar()

	var b: Dictionary = GameManager.bunnies.get(div_bunny_uid, {}) as Dictionary
	var breed_def: Dictionary = DataRegistry.get_breed_def(str(res.get("breed_id", b.get("breed_id", ""))))
	var st_def: Dictionary = DataRegistry.get_station_def(str(res.get("primary_skill_station_id", b.get("primary_skill_station_id", ""))))
	var stars: int = clampi(int(res.get("primary_stars", b.get("primary_stars", 1))), 1, 5)
	var subs_v: Variant = res.get("secondary_skills", b.get("secondary_skills", []))
	var sub_txt: String = _get_sub_skill_display(subs_v as Array if subs_v is Array else [])
	var bname: String = str(b.get("name", "小糖兔"))
	var breed_cn: String = str(breed_def.get("name", "新品种"))
	var st_cn: String = str(st_def.get("name", "糖果专精"))

	match obs_active_mode:
		0:
			lbl_div_reroll_result.text = "星光重塑完成！%s 变身【%s】，新技能：%s %s · %s" % [bname, breed_cn, st_cn, "★".repeat(stars), sub_txt]
		1:
			lbl_div_reroll_result.text = "外观焕新成功！%s 变身【%s】（原有技能完整保留！）" % [bname, breed_cn]
		2:
			lbl_div_reroll_result.text = "技能洗练完成！主技能：%s %s  ·  副技能：%s" % [st_cn, "★".repeat(stars), sub_txt]
		3:
			lbl_div_reroll_result.text = "指定品种券生效！%s 成功变身为【%s】！" % [bname, breed_cn]
		4:
			lbl_div_reroll_result.text = "星光降临！%s 召唤出限定稀有品种【%s】！" % [bname, breed_cn]


# ==============================================================================
# Logic: Tab 7 — Enhanced Rule Gacha (P&S Armoury.Gachapon) + Odds Modal
# ==============================================================================
func _refresh_gacha_pity() -> void:
	if GameManager == null or DataRegistry == null or lbl_gacha_pity == null:
		return
	var threshold: int = maxi(1, int(DataRegistry.gacha_data.get("pity_threshold", 10)))
	var cur: int = int(GameManager.gacha_pity_counter)
	var left: int = maxi(1, threshold - cur)
	var star_cost: int = int(DataRegistry.economy.get("gacha_star_candy_cost", 100))
	var total_pulls: int = int(StatTracker.get_stat("gacha_pulls")) if StatTracker != null else 0
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null:
		total_pulls = maxi(total_pulls, int(meta_mgr.get("lifetime_gacha_pulls")))
	if total_pulls < 3:
		lbl_gacha_pity.text = "🌟 新手前3抽必出 Rare+ (已抽 %d/3) · 硬保底距 %d 抽（优先券，否则 %d⭐）" % [total_pulls, left, star_cost]
	else:
		var soft_tag: String = "🔥 软保底高概率中！" if cur >= 7 else "✨ 软/硬保底运行中"
		lbl_gacha_pity.text = "%s · 距 Epic+ 硬保底还有 %d 抽（优先券，否则 %d⭐/抽）" % [soft_tag, left, star_cost]


func _on_gacha_pull(count: int) -> void:
	var no_dup: bool = chk_no_duplicates != null and chk_no_duplicates.button_pressed
	var results: Array = []
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null and meta_mgr.has_method("pull_enhanced_gacha"):
		var res_v: Variant = meta_mgr.call("pull_enhanced_gacha", count, no_dup)
		if res_v is Array:
			results = res_v as Array
	elif GameManager != null:
		results = GameManager.pull_gacha(count)

	if results.is_empty():
		CandyTheme.play_sfx("error")
		SignalBus.toast_message.emit("🎟️ 扭蛋券和星星糖不足，去玩小游戏或收糖攒星星糖吧～")
		return
	CandyTheme.play_sfx("reward")
	var best_col: Color = CandyTheme.PINK_BRIGHT
	for r_v in results:
		if r_v is Dictionary:
			var rar: String = str((r_v as Dictionary).get("rarity", "common")).to_lower()
			if rar in ["ssr", "ur", "epic", "legendary"]:
				best_col = CandyTheme.STAR_GOLD
	gacha_canvas.play_dispense(best_col)
	_refresh_gacha_pity()
	_refresh_ticket_bar()
	_render_gacha_results(results)


func _render_gacha_results(results: Array) -> void:
	for c in gacha_results_box.get_children():
		c.queue_free()
	for r_v in results:
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var item_id: String = str(r.get("id", r.get("item_id", "")))
		var item_name: String = str(r.get("name", item_id))
		var rarity: String = str(r.get("rarity", "rare"))
		var kind: String = str(r.get("kind", r.get("type", "collectible")))
		var is_dup: bool = bool(r.get("is_duplicate", false))
		var raw_rule: String = str(r.get("rule_triggered", r.get("rule_tag", "")))
		var rule_tag: String = ""
		match raw_rule:
			"hard_pity": rule_tag = "💎硬保底"
			"force_starter": rule_tag = "🌟新手前3抽"
			"soft_pity": rule_tag = "🔥软保底"

		if DataRegistry != null and not item_id.is_empty():
			var cdef: Dictionary = DataRegistry.get_collectible_def(item_id)
			if not cdef.is_empty():
				item_name = str(cdef.get("name", item_name))
				rarity = str(cdef.get("rarity", rarity))
				kind = str(cdef.get("kind", kind))
			else:
				var fdef: Dictionary = DataRegistry.get_furniture_def(item_id)
				if not fdef.is_empty():
					item_name = str(fdef.get("name", item_name))
					kind = "furniture"

		var r_col: Color = CandyTheme.get_rarity_color(rarity)
		var r_border: Color = CandyTheme.get_rarity_border(rarity)
		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(r_col.lerp(CandyTheme.WHITE, 0.5), r_border, 3, 16, 3, 10, 8))
		gacha_results_box.add_child(card)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var kind_cn: String = "🎁 惊喜好礼"
		match kind:
			"standee": kind_cn = "🪞 电子立牌"
			"badge": kind_cn = "📛 电子吧唧"
			"furniture": kind_cn = "🛋️ 稀有家具"
			"costume": kind_cn = "🎀 兔兔装扮"
			"star_candy": kind_cn = "⭐ 星星糖罐"
			"gacha_ticket": kind_cn = "🎟️ 扭蛋礼券"
			"divination_ticket": kind_cn = "🔮 占卜礼券"
			"decor_points": kind_cn = "🎀 装饰礼袋"
			"sweetness": kind_cn = "💗 甜度礼盒"
			"arcade_ticket": kind_cn = "🕹️ 街机礼券"

		vb.add_child(CandyTheme.make_label("[%s] %s" % [CandyTheme.get_rarity_label(rarity), kind_cn], 11, r_border))
		vb.add_child(CandyTheme.make_label(item_name, 14, CandyTheme.COCOA_DARK))
		var foot_str: String = "✨ 重复转化碎片！" if is_dup else "🆕 新图鉴点亮！"
		if not rule_tag.is_empty():
			foot_str = "🌟 %s · %s" % [rule_tag, foot_str]
		vb.add_child(CandyTheme.make_label(foot_str, 11, CandyTheme.PINK_DEEP if not is_dup else CandyTheme.COCOA_SOFT))


func _on_show_gacha_odds_pressed() -> void:
	CandyTheme.play_sfx("click")
	_close_odds_modal()

	var odds_list: Array = _fetch_gacha_odds_summary()

	var overlay: Control = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_odds_modal_overlay = overlay

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.24, 0.16, 0.12, 0.48)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				CandyTheme.play_sfx("click")
				_close_odds_modal()
	)
	overlay.add_child(dim)

	var center_box: CenterContainer = CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center_box)

	var modal: PanelContainer = PanelContainer.new()
	modal.custom_minimum_size = Vector2(580, 0)
	modal.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 16, 14))
	center_box.add_child(modal)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 10)
	modal.add_child(mvb)

	var mhdr: HBoxContainer = HBoxContainer.new()
	mhdr.add_theme_constant_override("separation", 8)
	mvb.add_child(mhdr)
	var mt: Label = CandyTheme.make_label("📊 规则扭蛋概率公示 & 保底说明", 18, CandyTheme.COCOA_DARK)
	mt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mhdr.add_child(mt)

	var mclose: Button = Button.new()
	mclose.text = "✕"
	mclose.custom_minimum_size = Vector2(36, 32)
	CandyTheme.style_button(mclose, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 2, 15)
	mclose.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_close_odds_modal()
	)
	mhdr.add_child(mclose)

	var rule_note: PanelContainer = PanelContainer.new()
	rule_note.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.5), CandyTheme.COCOA, 2, 14, 0, 10, 8))
	mvb.add_child(rule_note)
	var rlbl: Label = CandyTheme.make_label(
		"🌟 新手前3抽必出 Rare 及以上品质！\n🔥 软保底：第 7 抽起逐抽提升 Epic/Legendary 概率\n💎 硬保底：每 10 抽必出 Epic 或 Legendary 大奖\n🛡️ 防重复模式：优先抽取未拥有的立牌/吧唧/家具！",
		13, CandyTheme.COCOA_DARK
	)
	rlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule_note.add_child(rlbl)

	for entry_v in odds_list:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var rar: String = str(entry.get("rarity", "common"))
		var label_str: String = str(entry.get("label", CandyTheme.get_rarity_label(rar)))
		var pct: float = float(entry.get("chance_pct", 0.0))
		var samples_v: Variant = entry.get("sample_names", [])
		var samples: Array = samples_v as Array if samples_v is Array else []
		var sample_str_arr: PackedStringArray = []
		for sn in samples:
			sample_str_arr.append(str(sn))

		var r_col: Color = CandyTheme.get_rarity_color(rar)
		var r_bdr: Color = CandyTheme.get_rarity_border(rar)
		var row_card: PanelContainer = PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(r_col.lerp(CandyTheme.WHITE, 0.55), r_bdr, 2, 14, 0, 10, 7))
		mvb.add_child(row_card)

		var rvb: VBoxContainer = VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 3)
		row_card.add_child(rvb)

		var rhb: HBoxContainer = HBoxContainer.new()
		rvb.add_child(rhb)
		var rl: Label = CandyTheme.make_label("✨ %s" % label_str, 15, r_bdr)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rhb.add_child(rl)
		rhb.add_child(CandyTheme.make_label("%.1f%%" % pct, 15, CandyTheme.COCOA_DARK))

		var pb: ProgressBar = ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = pct
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 8)
		rvb.add_child(pb)

		if not sample_str_arr.is_empty():
			var slbl: Label = CandyTheme.make_label("包含：" + "、".join(sample_str_arr), 12, CandyTheme.COCOA_SOFT)
			slbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rvb.add_child(slbl)

	var btn_ok: Button = Button.new()
	btn_ok.text = "知道了 🍬"
	btn_ok.custom_minimum_size = Vector2(0, 42)
	CandyTheme.style_button(btn_ok, CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 3, 15)
	btn_ok.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_close_odds_modal()
	)
	mvb.add_child(btn_ok)


func _fetch_gacha_odds_summary() -> Array:
	var meta_mgr: Node = _get_meta_manager()
	if meta_mgr != null and meta_mgr.has_method("get_gacha_odds_summary"):
		var arr_v: Variant = meta_mgr.call("get_gacha_odds_summary")
		if arr_v is Array and not (arr_v as Array).is_empty():
			return arr_v as Array

	# Fallback calculation directly from DataRegistry.gacha_data
	var out: Array = []
	if DataRegistry == null:
		return out
	var pools_v: Variant = DataRegistry.gacha_data.get("pools", [])
	var pools: Array = pools_v as Array if pools_v is Array else []
	var total_w: float = 0.0
	for p_v in pools:
		if p_v is Dictionary:
			total_w += maxf(0.1, float((p_v as Dictionary).get("weight", 1.0)))
	if total_w <= 0.0:
		return out
	for p_v in pools:
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var rar: String = str(p.get("rarity", "common"))
		var w: float = maxf(0.1, float(p.get("weight", 1.0)))
		var items_v: Variant = p.get("items", [])
		var items: Array = items_v as Array if items_v is Array else []
		var samples: Array = []
		for i in range(mini(4, items.size())):
			var it_v: Variant = items[i]
			if it_v is Dictionary:
				samples.append(str((it_v as Dictionary).get("name", (it_v as Dictionary).get("id", ""))))
			else:
				samples.append(str(it_v))
		out.append({
			"rarity": rar,
			"label": CandyTheme.get_rarity_label(rar),
			"chance_pct": (w / total_w) * 100.0,
			"sample_names": samples,
		})
	return out


func _close_odds_modal() -> void:
	if _odds_modal_overlay != null and is_instance_valid(_odds_modal_overlay):
		_odds_modal_overlay.queue_free()
	_odds_modal_overlay = null
