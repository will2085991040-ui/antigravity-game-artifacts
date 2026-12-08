class_name PondAquariumPanel
extends PanelContainer

## Daily Cozy Rituals: Candy Koi Pond Fishing Mini-Game & Sweet Crystal Aquarium.
## Tab 0: 糖果锦鲤池 (Tactile Cast -> Nibble -> Golden Bite Timing Loop + Pond Lv/XP + Penguin Angler + 24-Fish Dex)
## Tab 1: 水晶糖果水族馆 (Live Animated Crystal Tank + All Swimming Fish + 3 Watching Bunnies + Dual Multiplier Pill)

signal close_requested()

const TAB_POND: int = 0
const TAB_AQUARIUM: int = 1

var active_tab: int = TAB_POND
var _tab_buttons: Array = []
var _tab_roots: Array = []

# --- Tab 0: Fishing Pond UI ---
var _pond_canvas: CandyPondCanvas = null
var _lbl_pond_lv: Label = null
var _pb_pond_xp: ProgressBar = null
var _lbl_pond_luck: Label = null
var _lbl_baits: Label = null
var _btn_refill_baits: Button = null
var _btn_penguin: Button = null
var _penguin_glyph: _PondMiniGlyph = null
var _btn_pond_action: Button = null
var _catch_panel: PanelContainer = null
var _catch_fish_canvas: _FishIconCanvas = null
var _lbl_catch_title: Label = null
var _lbl_catch_desc: Label = null
var _btn_catch_to_aq: Button = null
var _btn_catch_keep: Button = null
var _quick_feed_box: HBoxContainer = null
var _last_catch: Dictionary = {}
var _show_quick_feed: bool = false
var _dex_expanded: bool = false
var _btn_dex_toggle: Button = null
var _dex_grid: GridContainer = null

# --- Tab 1: Crystal Aquarium UI ---
var _aq_canvas: CrystalAquariumCanvas = null
var _lbl_aq_mult: Label = null
var _lbl_aq_count: Label = null
var _aq_inv_box: VBoxContainer = null
var _aq_tank_manage_expanded: bool = false
var _btn_aq_manage_toggle: Button = null
var _aq_tank_manage_box: VBoxContainer = null
var _aq_bunny_grid: GridContainer = null
var _lbl_aq_bunny_hdr: Label = null


# ==============================================================================
# Shared Kawaii Hand-Drawn PNG + Vector Fallback Fish Renderer (60 Species!)
# ==============================================================================
static var _fish_tex_cache: Dictionary = {}


static func get_fish_texture(fid: String) -> Texture2D:
	if fid.is_empty():
		return null
	if _fish_tex_cache.has(fid):
		return _fish_tex_cache[fid] as Texture2D
	var path: String = "res://assets/art/fish/%s.png" % fid
	var tex: Texture2D = CandyTheme.load_art_texture(path)
	if tex == null:
		tex = CandyDraw.try_load_art(path)
	_fish_tex_cache[fid] = tex
	return tex


static func draw_candy_fish(
	ci: CanvasItem,
	center: Vector2,
	scale_f: float,
	fish_def: Dictionary,
	swim_t: float = 0.0,
	flip_x: bool = false,
	silhouette_only: bool = false
) -> void:
	var s: float = scale_f
	var dir: float = -1.0 if flip_x else 1.0
	var fid: String = str(fish_def.get("id", "fish_sugar_minnow"))
	if not silhouette_only:
		var fish_tex: Texture2D = get_fish_texture(fid)
		if fish_tex != null:
			var draw_sz: float = 46.0 * s
			var half: float = draw_sz * 0.5
			# Hand-drawn fish PNGs face LEFT by default; mirror horizontally when facing right (flip_x == false).
			var sx: float = 1.0 if flip_x else -1.0
			var wag_rot: float = sin(swim_t * 6.0) * 0.06
			ci.draw_set_transform(center, wag_rot, Vector2(sx, 1.0))
			ci.draw_texture_rect(fish_tex, Rect2(Vector2(-half, -half), Vector2(draw_sz, draw_sz)), false)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
	var base_col: Color = Color(0.55, 0.45, 0.40, 0.50) if silhouette_only else CandyTheme.parse_color(fish_def.get("color_hex", "#BFE8F5"), CandyTheme.SKY)
	var acc_col: Color = Color(0.65, 0.56, 0.50, 0.40) if silhouette_only else CandyTheme.parse_color(fish_def.get("accent_hex", "#FFF9F0"), CandyTheme.CREAM)
	var ink: Color = Color(0.43, 0.30, 0.24, 0.55) if silhouette_only else CandyTheme.COCOA
	var sw: float = maxf(1.5, 2.2 * s)
	var wag: float = sin(swim_t * 6.5) * 3.8 * s

	if fid.contains("jelly"):
		# Starlight Jellyfish: glowing bell + flowing star-tipped tentacles
		for k in range(-2, 3):
			var tx: float = float(k) * 5.0 * s
			var pts: PackedVector2Array = PackedVector2Array([
				center + Vector2(tx, 3.0 * s),
				center + Vector2(tx + sin(swim_t * 4.5 + float(k)) * 3.5 * s, 11.0 * s),
				center + Vector2(tx - sin(swim_t * 4.5 + float(k)) * 3.0 * s, 19.0 * s),
			])
			ci.draw_polyline(pts, ink, maxf(1.4, 2.6 * s), true)
			ci.draw_polyline(pts, acc_col, maxf(1.0, 1.4 * s), true)
		var dome: PackedVector2Array = PackedVector2Array()
		for i in range(17):
			var a: float = PI + float(i) / 16.0 * PI
			dome.append(center + Vector2(cos(a) * 16.0 * s, 4.0 * s + sin(a) * 14.0 * s))
		ci.draw_colored_polygon(dome, base_col)
		var dome_c: PackedVector2Array = PackedVector2Array(dome)
		dome_c.append(dome[0])
		ci.draw_polyline(dome_c, ink, sw, true)
		if not silhouette_only:
			ci.draw_circle(center + Vector2(-4.5 * s, -2.0 * s), 2.0 * s, CandyTheme.COCOA_DARK)
			ci.draw_circle(center + Vector2(4.5 * s, -2.0 * s), 2.0 * s, CandyTheme.COCOA_DARK)
			CandyTheme.draw_star_shape(ci, center + Vector2(0.0, -7.5 * s), 4.0 * s, 1.8 * s, 4, acc_col, ink, 1.0)
		return

	if fid.contains("whale"):
		# Caramel Cloud Whale: plump smiling body + dual tail flukes + water mist
		var tail_base: Vector2 = center + Vector2(-dir * 16.0 * s, wag * 0.4)
		CandyTheme.draw_ellipse_filled(ci, tail_base + Vector2(-dir * 7.0 * s, -5.0 * s), 7.0 * s, 3.6 * s, -0.45 * dir, base_col, ink, sw * 0.85)
		CandyTheme.draw_ellipse_filled(ci, tail_base + Vector2(-dir * 7.0 * s, 5.0 * s), 7.0 * s, 3.6 * s, 0.45 * dir, base_col, ink, sw * 0.85)
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 2.0 * s, 0.0), 19.0 * s, 13.0 * s, 0.0, base_col, ink, sw)
		if not silhouette_only:
			CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 5.0 * s, 6.0 * s), 13.5 * s, 5.5 * s, 0.0, acc_col, Color.TRANSPARENT, 0.0)
			ci.draw_circle(center + Vector2(dir * 11.0 * s, -2.0 * s), 2.4 * s, CandyTheme.COCOA_DARK)
			ci.draw_circle(center + Vector2(dir * 10.2 * s, -2.8 * s), 0.9 * s, CandyTheme.WHITE)
			CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 7.5 * s, 2.5 * s), 3.4 * s, 2.0 * s, 0.0, Color(0.98, 0.66, 0.74, 0.65), Color.TRANSPARENT, 0.0)
			# Little cloud spout
			ci.draw_arc(center + Vector2(dir * 4.0 * s, -16.0 * s), 4.2 * s, PI, TAU, 10, Color(0.85, 0.96, 1.0, 0.85), 2.0 * s, true)
		return

	if fid.contains("octopus"):
		# Pudding Octopus: caramel-topped jiggly head + wavy cute tentacles
		for k in range(-2, 3):
			var foot: Vector2 = center + Vector2(float(k) * 5.5 * s, 10.0 * s + sin(swim_t * 5.5 + float(k)) * 2.5 * s)
			CandyTheme.draw_outlined_circle(ci, foot, 4.0 * s, base_col, ink, sw * 0.8)
		CandyTheme.draw_outlined_circle(ci, center + Vector2(0.0, -2.0 * s), 13.5 * s, base_col, ink, sw)
		if not silhouette_only:
			CandyTheme.draw_ellipse_filled(ci, center + Vector2(0.0, -10.0 * s), 11.0 * s, 5.5 * s, 0.0, acc_col, ink, sw * 0.75)
			ci.draw_circle(center + Vector2(-4.8 * s, -1.0 * s), 2.2 * s, CandyTheme.COCOA_DARK)
			ci.draw_circle(center + Vector2(4.8 * s, -1.0 * s), 2.2 * s, CandyTheme.COCOA_DARK)
			CandyTheme.draw_ellipse_filled(ci, center + Vector2(-8.0 * s, 2.0 * s), 2.6 * s, 1.6 * s, 0.0, Color(0.98, 0.62, 0.70, 0.65), Color.TRANSPARENT, 0.0)
			CandyTheme.draw_ellipse_filled(ci, center + Vector2(8.0 * s, 2.0 * s), 2.6 * s, 1.6 * s, 0.0, Color(0.98, 0.62, 0.70, 0.65), Color.TRANSPARENT, 0.0)
		return

	if fid.contains("turtle"):
		# Matcha Cookie Turtle: dome shell + paddling fins + cute peeking head
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 14.0 * s, 2.0 * s), 6.2 * s, 5.2 * s, 0.0, acc_col, ink, sw * 0.85)
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(-6.0 * s, 10.0 * s + wag * 0.25), 6.0 * s, 3.2 * s, 0.3, acc_col, ink, sw * 0.8)
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(6.0 * s, 10.0 * s - wag * 0.25), 6.0 * s, 3.2 * s, -0.3, acc_col, ink, sw * 0.8)
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(-dir * 1.5 * s, 0.0), 14.5 * s, 10.5 * s, 0.0, base_col, ink, sw)
		if not silhouette_only:
			ci.draw_line(center + Vector2(-dir * 8.0 * s, -3.0 * s), center + Vector2(dir * 5.0 * s, -3.0 * s), acc_col, 1.8 * s, true)
			ci.draw_line(center + Vector2(-dir * 1.5 * s, -9.0 * s), center + Vector2(-dir * 1.5 * s, 6.0 * s), acc_col, 1.8 * s, true)
			ci.draw_circle(center + Vector2(dir * 16.0 * s, 0.5 * s), 1.9 * s, CandyTheme.COCOA_DARK)
		return

	if fid.contains("puffer"):
		# Cream Pufferfish: super round cream puff + tiny spikes + cute puckered mouth
		var tail_p: PackedVector2Array = PackedVector2Array([
			center + Vector2(-dir * 13.0 * s, 0.0),
			center + Vector2(-dir * 21.0 * s, -7.0 * s + wag),
			center + Vector2(-dir * 21.0 * s, 7.0 * s + wag),
		])
		ci.draw_colored_polygon(tail_p, acc_col)
		var tc: PackedVector2Array = PackedVector2Array(tail_p); tc.append(tail_p[0])
		ci.draw_polyline(tc, ink, sw * 0.85, true)
		CandyTheme.draw_outlined_circle(ci, center, 14.5 * s, base_col, ink, sw)
		if not silhouette_only:
			for sp_a in [0.4, 1.1, 2.0, 2.7, -0.5, -1.3, -2.2]:
				var sp: Vector2 = center + Vector2(cos(float(sp_a)), sin(float(sp_a))) * 15.8 * s
				ci.draw_circle(sp, 2.1 * s, acc_col)
			ci.draw_circle(center + Vector2(dir * 6.5 * s, -2.5 * s), 2.4 * s, CandyTheme.COCOA_DARK)
			ci.draw_circle(center + Vector2(dir * 5.8 * s, -3.3 * s), 0.9 * s, CandyTheme.WHITE)
			CandyTheme.draw_outlined_circle(ci, center + Vector2(dir * 13.5 * s, 2.0 * s), 2.4 * s, CandyTheme.PINK_BRIGHT, ink, 1.2)
		return

	if fid.contains("stingray"):
		# Macaron Stingray: wide diamond cushion + smiling face + slim tail
		ci.draw_line(center + Vector2(-dir * 11.0 * s, 0.0), center + Vector2(-dir * 25.0 * s, wag), ink, sw, true)
		var body_pts: PackedVector2Array = PackedVector2Array([
			center + Vector2(dir * 16.0 * s, 0.0),
			center + Vector2(0.0, -14.0 * s),
			center + Vector2(-dir * 14.0 * s, 0.0),
			center + Vector2(0.0, 14.0 * s),
		])
		ci.draw_colored_polygon(body_pts, base_col)
		var bc: PackedVector2Array = PackedVector2Array(body_pts); bc.append(body_pts[0])
		ci.draw_polyline(bc, ink, sw, true)
		if not silhouette_only:
			CandyTheme.draw_ellipse_filled(ci, center, 8.5 * s, 6.0 * s, 0.0, acc_col, Color.TRANSPARENT, 0.0)
			ci.draw_circle(center + Vector2(dir * 6.0 * s, -3.5 * s), 1.9 * s, CandyTheme.COCOA_DARK)
			ci.draw_circle(center + Vector2(dir * 6.0 * s, 3.5 * s), 1.9 * s, CandyTheme.COCOA_DARK)
		return

	# Classic Kawaii Candy Fish (Koi, Goldfish, Minnow, Angelfish, Betta, etc.)
	var rx: float = 16.5 * s
	var ry: float = 10.5 * s
	if fid.contains("angel") or fid.contains("butterfly"):
		rx = 14.0 * s
		ry = 14.0 * s
	elif fid.contains("ribbon") or fid.contains("loach"):
		rx = 20.0 * s
		ry = 7.2 * s

	# Forked wagging tail fin
	var tail_pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(-dir * (rx * 0.82), 0.0),
		center + Vector2(-dir * (rx + 10.0 * s), -9.5 * s + wag),
		center + Vector2(-dir * (rx + 5.0 * s), wag * 0.5),
		center + Vector2(-dir * (rx + 10.0 * s), 9.5 * s + wag),
	])
	ci.draw_colored_polygon(tail_pts, acc_col)
	var tail_c: PackedVector2Array = PackedVector2Array(tail_pts); tail_c.append(tail_pts[0])
	ci.draw_polyline(tail_c, ink, sw * 0.85, true)

	# Dorsal top fin
	CandyTheme.draw_ellipse_filled(ci, center + Vector2(-dir * 1.5 * s, -ry * 0.88), rx * 0.45, ry * 0.36, -0.22 * dir, acc_col, ink, sw * 0.8)

	# Plump fish body
	CandyTheme.draw_ellipse_filled(ci, center, rx, ry, 0.0, base_col, ink, sw)

	if not silhouette_only:
		# Accent candy stripe / koi patches
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(-dir * 2.5 * s, -1.0 * s), rx * 0.34, ry * 0.62, 0.15 * dir, Color(acc_col.r, acc_col.g, acc_col.b, 0.72), Color.TRANSPARENT, 0.0)
		# Cute pectoral side fin
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 1.0 * s, ry * 0.38), 5.2 * s, 3.0 * s, 0.35 * dir, acc_col, ink, sw * 0.7)
		# Sparkling eye & rosy cheek
		var eye_p: Vector2 = center + Vector2(dir * (rx * 0.48), -ry * 0.16)
		ci.draw_circle(eye_p, maxf(1.8, 2.5 * s), CandyTheme.COCOA_DARK)
		ci.draw_circle(eye_p + Vector2(-dir * 0.7 * s, -0.8 * s), maxf(0.8, 1.0 * s), CandyTheme.WHITE)
		CandyTheme.draw_ellipse_filled(ci, eye_p + Vector2(-dir * 1.2 * s, 4.2 * s), 2.8 * s, 1.6 * s, 0.0, Color(0.98, 0.62, 0.72, 0.68), Color.TRANSPARENT, 0.0)
		# Glossy sugar sheen on back
		CandyTheme.draw_ellipse_filled(ci, center + Vector2(dir * 1.0 * s, -ry * 0.50), rx * 0.36, ry * 0.16, 0.0, Color(1.0, 1.0, 1.0, 0.55), Color.TRANSPARENT, 0.0)


# ==============================================================================
# Mini Custom Vector Glyphs (Tab Icons, Penguin Badge, Heart, Fish Icon Card)
# ==============================================================================
class _PondTabPill extends Button:
	var icon_kind: String = "pond"
	var pill_title: String = ""
	var pill_color: Color = CandyTheme.SKY
	var is_active: bool = false

	func _init(p_kind: String, p_title: String, p_col: Color) -> void:
		icon_kind = p_kind
		pill_title = p_title
		pill_color = p_col
		text = ""
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0.0, 42.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		CandyTheme.attach_press_bounce(self)
		set_active_state(false)

	func set_active_state(active: bool) -> void:
		is_active = active
		var fill: Color = pill_color if active else pill_color.lerp(CandyTheme.CREAM, 0.55)
		var bdr: Color = CandyTheme.COCOA_DARK if active else CandyTheme.COCOA
		var bw: int = 3 if active else 2
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(fill, bdr, bw, 999, 2.5 if active else 1.0, 12, 4))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(fill.lightened(0.06), bdr, bw, 999, 2.0, 12, 4))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(fill.darkened(0.05), CandyTheme.COCOA_DARK, bw, 999, 0.5, 12, 4))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		queue_redraw()

	func _draw() -> void:
		var h: float = size.y
		var ic: Vector2 = Vector2(28.0, h * 0.5)
		draw_circle(ic, 12.0, Color(1.0, 1.0, 1.0, 0.88))
		if icon_kind == "pond":
			PondAquariumPanel.draw_candy_fish(self, ic, 0.44, {"id": "fish_rose_koi", "color_hex": "#F48FB1", "accent_hex": "#FFF5E4"}, 0.0, false, false)
		else:
			CandyTheme.draw_outlined_circle(self, ic, 9.0, Color("#BCEEF5"), CandyTheme.COCOA, 1.8)
			draw_arc(ic, 6.2, -2.5, -1.3, 8, CandyTheme.WHITE, 1.6, true)
			PondAquariumPanel.draw_candy_fish(self, ic + Vector2(0.5, 1.0), 0.28, {"id": "fish_lemon_tetra", "color_hex": "#FFE28A", "accent_hex": "#FFF9F0"}, 0.0, false, false)
		draw_string(CandyTheme.get_font(), Vector2(46.0, h * 0.5 + 5.5), pill_title, HORIZONTAL_ALIGNMENT_CENTER, maxf(40.0, size.x - 62.0), 15, CandyTheme.COCOA_DARK)


class _PondMiniGlyph extends Control:
	var kind: String = "penguin"
	var unlocked: bool = false

	func _init(p_kind: String, p_size: Vector2 = Vector2(26.0, 26.0)) -> void:
		kind = p_kind
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		if kind == "penguin":
			var body_c: Color = Color("#6B8CA6") if unlocked else Color("#9AA8B5")
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 1.5), 9.0, 10.0, 0.0, body_c, CandyTheme.COCOA, 1.8)
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 3.0), 5.8, 6.8, 0.0, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)
			draw_circle(c + Vector2(-3.0, -2.0), 1.4, CandyTheme.COCOA_DARK)
			draw_circle(c + Vector2(3.0, -2.0), 1.4, CandyTheme.COCOA_DARK)
			var beak: PackedVector2Array = PackedVector2Array([c + Vector2(-2.2, 0.0), c + Vector2(2.2, 0.0), c + Vector2(0.0, 3.2)])
			draw_colored_polygon(beak, CandyTheme.STAR_GOLD)
			draw_line(c + Vector2(-6.0, 4.5), c + Vector2(6.0, 4.5), CandyTheme.PINK_DEEP, 2.6, true)
		elif kind == "heart":
			CandyTheme.draw_heart_shape(self, c, 9.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.5)


class _FishIconCanvas extends Control:
	var fish_def: Dictionary = {}
	var discovered: bool = true
	var draw_scale: float = 1.0

	func _init(p_def: Dictionary = {}, p_discovered: bool = true, p_size: Vector2 = Vector2(64.0, 48.0), p_scale: float = 1.0) -> void:
		fish_def = p_def
		discovered = p_discovered
		draw_scale = p_scale
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_fish(p_def: Dictionary, p_discovered: bool = true) -> void:
		fish_def = p_def
		discovered = p_discovered
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var rar: String = str(fish_def.get("rarity", "common"))
		var bg: Color = CandyTheme.SKY.lerp(CandyTheme.CREAM, 0.55) if fish_def.is_empty() else (CandyTheme.get_rarity_color(rar).lerp(CandyTheme.WHITE, 0.55) if discovered else CandyTheme.CREAM_DEEP)
		draw_style_box(CandyTheme.make_panel_style(bg, CandyTheme.COCOA, 2, 12, 0, 0, 0), Rect2(Vector2.ZERO, size))
		if not fish_def.is_empty():
			PondAquariumPanel.draw_candy_fish(self, c, draw_scale, fish_def, 0.0, false, not discovered)
		else:
			# Adorable idle candy bobber & fish silhouette inside empty catch preview slot
			PondAquariumPanel.draw_candy_fish(self, c + Vector2(2.0, 4.0), 0.72, {"id": "fish_sugar_minnow"}, 0.0, false, true)
			CandyTheme.draw_outlined_circle(self, c + Vector2(-14.0, -10.0), 5.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.5)
			CandyTheme.draw_star_shape(self, c + Vector2(15.0, -11.0), 5.0, 2.2, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.2)


# ==============================================================================
# Tab 0 Canvas: Lush Animated Candy Koi Pond Fishing Mini-Game
# ==============================================================================
class CandyPondCanvas extends Control:
	signal pond_clicked_for_action()
	signal state_changed(phase: String, message: String)

	enum Phase {
		IDLE,
		CASTING,
		WAITING,
		NIBBLING,
		BITE_WINDOW,
		REELING,
	}

	var phase: int = Phase.IDLE
	var _t: float = 0.0
	var _phase_timer: float = 0.0
	var _nibbles_remaining: int = 0
	var _nibble_pause: float = 0.0
	var _bobber_pos: Vector2 = Vector2.ZERO
	var _bobber_target: Vector2 = Vector2.ZERO
	var _bobber_dip: float = 0.0
	var _ripples: Array = []
	var _shadows: Array = []
	var _splashes: Array = []
	var _reel_fish_def: Dictionary = {}
	var _reel_start: Vector2 = Vector2.ZERO
	var _penguin_unlocked: bool = false
	var _water_shimmer: ColorRect = null

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(0.0, 400.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for i in range(4):
			_shadows.append({
				"u": randf_range(0.30, 0.86),
				"v": randf_range(0.24, 0.78),
				"dir": 1.0 if (i % 2 == 0) else -1.0,
				"speed": randf_range(0.045, 0.085),
				"scale": randf_range(0.68, 1.05),
				"phase": randf() * TAU,
			})

	func _ready() -> void:
		if _water_shimmer == null:
			_water_shimmer = ColorRect.new()
			_water_shimmer.name = "PondWaterShimmer"
			_water_shimmer.anchor_left = 0.0
			_water_shimmer.anchor_top = 0.0
			_water_shimmer.anchor_right = 1.0
			_water_shimmer.anchor_bottom = 1.0
			_water_shimmer.offset_left = 6.0
			_water_shimmer.offset_top = 40.0
			_water_shimmer.offset_right = -6.0
			_water_shimmer.offset_bottom = -8.0
			_water_shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_water_shimmer.color = Color(1.0, 1.0, 1.0, 0.85)
			_water_shimmer.material = StorybookAtmosphere.make_water_material(
				Color(0.80, 0.96, 0.99, 0.22),
				Color(0.58, 0.88, 0.95, 0.18),
				0.48,
				0.45,
				8.5,
				0.0
			)
			add_child(_water_shimmer)

	func set_penguin_unlocked(val: bool) -> void:
		_penguin_unlocked = val
		queue_redraw()

	func is_fishing_active() -> bool:
		return phase != Phase.IDLE

	func is_bite_ready() -> bool:
		return phase == Phase.BITE_WINDOW

	func reset_to_idle() -> void:
		phase = Phase.IDLE
		_bobber_dip = 0.0
		_reel_fish_def.clear()
		queue_redraw()

	func start_cast() -> void:
		phase = Phase.CASTING
		_phase_timer = 0.0
		_bobber_dip = 0.0
		_nibbles_remaining = randi_range(1, 3)
		var w: float = maxf(320.0, size.x)
		var h: float = maxf(320.0, size.y)
		_bobber_target = Vector2(w * randf_range(0.50, 0.76), h * randf_range(0.42, 0.66))
		state_changed.emit("casting", "咻——鱼漂划出漂亮弧线落入糖果池！")
		queue_redraw()

	func trigger_reel_celebration(fish_def: Dictionary) -> void:
		phase = Phase.REELING
		_phase_timer = 0.0
		_reel_fish_def = fish_def
		_reel_start = _bobber_target
		_spawn_ripple(_bobber_target, 62.0, Color(1.0, 0.94, 0.68, 0.95))
		_spawn_splash_burst(_bobber_target, 16)
		state_changed.emit("reeling", "哇！钓到【%s】啦！" % str(fish_def.get("name", "糖果小鱼")))
		queue_redraw()

	func _get_rod_tip() -> Vector2:
		var w: float = maxf(320.0, size.x)
		var h: float = maxf(320.0, size.y)
		return Vector2(w * 0.27, h * 0.56 + sin(_t * 2.2) * 2.0)

	func _spawn_ripple(pos: Vector2, max_r: float, col: Color = Color(1.0, 1.0, 1.0, 0.85)) -> void:
		_ripples.append({"pos": pos, "r": 6.0, "max_r": max_r, "col": col})

	func _spawn_splash_burst(pos: Vector2, count: int) -> void:
		for _i in range(count):
			var ang: float = randf_range(-PI * 0.92, -PI * 0.08)
			var spd: float = randf_range(75.0, 195.0)
			_splashes.append({
				"pos": pos,
				"vel": Vector2(cos(ang) * spd, sin(ang) * spd),
				"r": randf_range(3.0, 6.0),
				"life": randf_range(0.35, 0.65),
			})

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				pond_clicked_for_action.emit()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dt: float = minf(delta, 0.05)
		_t += dt

		# Swim pond silhouettes gently (lead shadow darts toward bobber when nibbling/biting!)
		var w: float = maxf(320.0, size.x)
		var h: float = maxf(320.0, size.y)
		for idx in range(_shadows.size()):
			var sh: Dictionary = _shadows[idx] as Dictionary
			if idx == 0 and (phase == Phase.NIBBLING or phase == Phase.BITE_WINDOW):
				var tu: float = clampf(_bobber_target.x / w, 0.25, 0.88)
				var tv: float = clampf(_bobber_target.y / h, 0.22, 0.78)
				var cur_u: float = float(sh["u"])
				sh["dir"] = 1.0 if tu >= cur_u else -1.0
				sh["u"] = lerpf(cur_u, tu, minf(1.0, dt * 2.8))
				sh["v"] = lerpf(float(sh["v"]), tv, minf(1.0, dt * 2.8))
			else:
				var nu: float = float(sh["u"]) + float(sh["dir"]) * float(sh["speed"]) * dt
				if nu < 0.28:
					nu = 0.28
					sh["dir"] = 1.0
				elif nu > 0.88:
					nu = 0.88
					sh["dir"] = -1.0
				sh["u"] = nu

		# Update expanding water ripples
		for i in range(_ripples.size() - 1, -1, -1):
			var rp: Dictionary = _ripples[i] as Dictionary
			rp["r"] = float(rp["r"]) + dt * 62.0
			if float(rp["r"]) >= float(rp["max_r"]):
				_ripples.remove_at(i)

		# Update water splash droplets
		for i in range(_splashes.size() - 1, -1, -1):
			var sp: Dictionary = _splashes[i] as Dictionary
			var vel: Vector2 = sp["vel"] as Vector2
			vel.y += 380.0 * dt
			sp["vel"] = vel
			sp["pos"] = (sp["pos"] as Vector2) + vel * dt
			sp["life"] = float(sp["life"]) - dt
			if float(sp["life"]) <= 0.0:
				_splashes.remove_at(i)

		var rod_tip: Vector2 = _get_rod_tip()
		match phase:
			Phase.IDLE:
				_bobber_pos = rod_tip + Vector2(18.0, 26.0 + sin(_t * 2.8) * 3.0)
				_bobber_dip = lerpf(_bobber_dip, 0.0, minf(1.0, dt * 8.0))

			Phase.CASTING:
				_phase_timer += dt
				var p: float = clampf(_phase_timer / 0.42, 0.0, 1.0)
				var mid: Vector2 = (rod_tip + _bobber_target) * 0.5 + Vector2(0.0, -78.0)
				var q0: Vector2 = rod_tip.lerp(mid, p)
				var q1: Vector2 = mid.lerp(_bobber_target, p)
				_bobber_pos = q0.lerp(q1, p)
				if p >= 1.0:
					phase = Phase.WAITING
					_phase_timer = 0.0
					_nibble_pause = randf_range(0.55, 0.95)
					_spawn_ripple(_bobber_target, 52.0)
					_spawn_splash_burst(_bobber_target, 10)
					CandyTheme.play_sfx("fish_splash")
					state_changed.emit("waiting", "糖果漂浮在水面上，竖起耳朵等小鱼靠近...")

			Phase.WAITING:
				_phase_timer += dt
				_bobber_pos = _bobber_target + Vector2(0.0, sin(_t * 3.8) * 2.5)
				_bobber_dip = lerpf(_bobber_dip, 0.0, minf(1.0, dt * 8.0))
				if _phase_timer >= _nibble_pause:
					phase = Phase.NIBBLING
					_phase_timer = 0.0
					_nibble_pause = randf_range(0.62, 0.96)
					_bobber_dip = 7.5
					_spawn_ripple(_bobber_target, 38.0)
					CandyTheme.play_sfx("pop")
					state_changed.emit("nibbling", "水面轻轻荡起波纹，小鱼在试探鱼饵...")

			Phase.NIBBLING:
				_phase_timer += dt
				_bobber_dip = lerpf(_bobber_dip, 0.0, minf(1.0, dt * 5.2))
				_bobber_pos = _bobber_target + Vector2(sin(_t * 16.0) * 1.4, _bobber_dip)
				if _phase_timer >= _nibble_pause:
					_nibbles_remaining -= 1
					if _nibbles_remaining > 0:
						_phase_timer = 0.0
						_nibble_pause = randf_range(0.58, 0.92)
						_bobber_dip = 8.5
						_spawn_ripple(_bobber_target, 42.0)
						CandyTheme.play_sfx("pop")
					else:
						phase = Phase.BITE_WINDOW
						_phase_timer = 0.0
						_bobber_dip = 14.0
						_spawn_ripple(_bobber_target, 68.0, CandyTheme.STAR_YELLOW)
						_spawn_splash_burst(_bobber_target, 12)
						CandyTheme.play_sfx("event")
						state_changed.emit("bite", "! 咬钩啦！点击池塘立刻提竿！")

			Phase.BITE_WINDOW:
				_phase_timer += dt
				_bobber_dip = 11.0 + sin(_t * 24.0) * 3.2
				_bobber_pos = _bobber_target + Vector2(sin(_t * 28.0) * 2.4, _bobber_dip)
				if int(_phase_timer * 3.0) != int((_phase_timer - dt) * 3.0):
					_spawn_ripple(_bobber_target, 64.0, CandyTheme.STAR_YELLOW)
				if _phase_timer >= 2.8:
					phase = Phase.IDLE
					_bobber_dip = 0.0
					state_changed.emit("missed", "小鱼轻巧游走啦～没消耗鱼饵，随时再抛竿！")

			Phase.REELING:
				_phase_timer += dt
				var pr: float = clampf(_phase_timer / 0.58, 0.0, 1.0)
				_bobber_pos = _bobber_target.lerp(rod_tip + Vector2(20.0, 16.0), pr)
				if pr >= 1.0:
					phase = Phase.IDLE
					_reel_fish_def.clear()
					state_changed.emit("idle", "点击下方「抛竿钓鱼」继续收集 24 种糖果鱼吧！")

		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var font: Font = CandyTheme.get_font()

		# 1) Lush Pastel Sugar-Pond Water Bands
		draw_style_box(CandyTheme.make_panel_style(Color("#C9F0F5"), CandyTheme.COCOA, 3, 22, 3, 0, 0), Rect2(Vector2.ZERO, size))
		draw_rect(Rect2(Vector2(3.0, h * 0.25), Vector2(w - 6.0, h * 0.38)), Color("#B2E7F0"))
		draw_rect(Rect2(Vector2(3.0, h * 0.58), Vector2(w - 6.0, h * 0.40)), Color("#9ADCE8"))

		# Animated shimmering pastel water caustics
		for k in range(6):
			var wy: float = h * (0.20 + float(k) * 0.12)
			var wx: float = fposmod(_t * (14.0 + float(k) * 3.0) + float(k) * 110.0, w + 120.0) - 60.0
			draw_line(Vector2(wx, wy), Vector2(wx + 66.0, wy), Color(1.0, 1.0, 1.0, 0.42), 3.0, true)

		# 2) Top Curved Cream-Mint Garden Bank & Sugar Pebbles
		CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.5, -18.0), w * 0.64, 62.0, 0.0, CandyTheme.MINT, CandyTheme.COCOA, 2.8)
		CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.16, 22.0), 34.0, 16.0, -0.1, CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2.0)
		CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.86, 26.0), 42.0, 18.0, 0.15, CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2.0)
		CandyTheme.draw_outlined_circle(self, Vector2(w * 0.34, 24.0), 6.0, CandyTheme.PINK, CandyTheme.COCOA, 1.6)
		CandyTheme.draw_outlined_circle(self, Vector2(w * 0.68, 22.0), 5.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.6)

		# 3) Swimming Shadow Silhouettes beneath water
		for sh_v in _shadows:
			var sh: Dictionary = sh_v as Dictionary
			var sp: Vector2 = Vector2(float(sh["u"]) * w, float(sh["v"]) * h + sin(_t * 2.2 + float(sh["phase"])) * 4.0)
			var flip: bool = float(sh["dir"]) < 0.0
			PondAquariumPanel.draw_candy_fish(self, sp, float(sh["scale"]) * 0.88, {"id": "fish_sugar_minnow"}, _t + float(sh["phase"]), flip, true)

		# 4) Swaying Green Lily Pads & Blooming Pastel Pink Lotus
		var pads: Array = [
			[Vector2(w * 0.24, h * 0.28), 26.0, 0.4],
			[Vector2(w * 0.82, h * 0.32), 30.0, -0.5],
			[Vector2(w * 0.88, h * 0.72), 24.0, 0.9],
		]
		for pad_v in pads:
			var pad: Array = pad_v as Array
			var pc: Vector2 = (pad[0] as Vector2) + Vector2(sin(_t * 1.4 + float(pad[2])) * 3.0, cos(_t * 1.2) * 1.5)
			var pr: float = float(pad[1])
			CandyTheme.draw_ellipse_filled(self, pc, pr, pr * 0.68, 0.0, Color("#96D9B2"), CandyTheme.COCOA, 2.2)
			# Cute lotus blossom on second lily pad
			if pr >= 29.0:
				for petal_i in range(-1, 2):
					CandyTheme.draw_ellipse_filled(self, pc + Vector2(float(petal_i) * 6.5, -5.0), 5.5, 9.0, float(petal_i) * 0.45, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.6)
				CandyTheme.draw_outlined_circle(self, pc + Vector2(0.0, -4.0), 4.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.3)

		# 5) Expanding Concentric Water Ripples
		for rp_v in _ripples:
			var rp: Dictionary = rp_v as Dictionary
			var r: float = float(rp["r"])
			var max_r: float = maxf(1.0, float(rp["max_r"]))
			var alpha: float = clampf(1.0 - r / max_r, 0.0, 1.0)
			var col: Color = rp["col"] as Color
			col.a *= alpha
			draw_arc(rp["pos"] as Vector2, r, 0.0, TAU, 32, col, 2.6, true)

		# 6) Cozy Wooden Pier (Bottom-Left, cleanly inset inside the rounded pond frame!) + AI Bunny Angler
		var pier_rect: Rect2 = Rect2(Vector2(6.0, h * 0.66), Vector2(w * 0.32, h * 0.34 - 6.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 3, 16, 2, 0, 0), pier_rect)
		for plank_i in range(4):
			var py: float = pier_rect.position.y + 18.0 + float(plank_i) * 26.0
			if py < pier_rect.end.y - 6.0:
				draw_line(Vector2(pier_rect.position.x + 6.0, py), Vector2(pier_rect.end.x - 6.0, py), CandyTheme.COCOA, 2.0, true)
		# Wooden mooring posts
		CandyTheme.draw_outlined_circle(self, Vector2(pier_rect.end.x - 14.0, pier_rect.position.y + 10.0), 9.0, CandyTheme.CARAMEL_DEEP, CandyTheme.COCOA, 2.4)
		CandyTheme.draw_outlined_circle(self, Vector2(pier_rect.end.x - 14.0, pier_rect.end.y - 22.0), 9.0, CandyTheme.CARAMEL_DEEP, CandyTheme.COCOA, 2.4)

		# Bunny Angler sitting on the pier using crisp AI PNG!
		var bunny_rect: Rect2 = Rect2(Vector2(pier_rect.position.x + 28.0, pier_rect.position.y - 62.0 + sin(_t * 2.4) * 2.5), Vector2(106.0, 106.0))
		var drew_angler_png: bool = CandyDraw.draw_art_override(self, "bunnies/lop_cinnamoroll.png", bunny_rect, Color.WHITE, true, true)
		if not drew_angler_png:
			CandyTheme.draw_cute_bunny(self, bunny_rect.get_center(), 0.92, Color("#FFFDF9"), CandyTheme.PINK, CandyTheme.PINK_BRIGHT, "happy", CandyTheme.MINT, _t, true, "lop")

		# Bamboo-caramel fishing rod + silky curved fishing line
		var rod_grip: Vector2 = Vector2(bunny_rect.end.x - 22.0, bunny_rect.end.y - 30.0)
		var rod_tip: Vector2 = _get_rod_tip()
		draw_line(rod_grip, rod_tip, CandyTheme.COCOA_DARK, 5.2, true)
		draw_line(rod_grip, rod_tip, CandyTheme.STAR_GOLD, 2.4, true)

		var line_mid: Vector2 = (rod_tip + _bobber_pos) * 0.5 + Vector2(0.0, 18.0 if phase == Phase.WAITING else 4.0)
		var line_pts: PackedVector2Array = PackedVector2Array()
		for seg_i in range(13):
			var u: float = float(seg_i) / 12.0
			var a: Vector2 = rod_tip.lerp(line_mid, u)
			var b: Vector2 = line_mid.lerp(_bobber_pos, u)
			line_pts.append(a.lerp(b, u))
		draw_polyline(line_pts, Color(0.98, 0.97, 0.94, 0.92), 2.0, true)

		# 7) Striped Candy Bobber
		var bob_r: float = 11.5
		CandyTheme.draw_outlined_circle(self, _bobber_pos, bob_r, CandyTheme.WHITE, CandyTheme.COCOA, 2.4)
		var top_arc: PackedVector2Array = PackedVector2Array()
		for i in range(15):
			var a: float = PI + float(i) / 14.0 * PI
			top_arc.append(_bobber_pos + Vector2(cos(a), sin(a)) * (bob_r - 1.0))
		draw_colored_polygon(top_arc, CandyTheme.RED_WARN)
		draw_line(_bobber_pos + Vector2(-bob_r + 1.0, 0.0), _bobber_pos + Vector2(bob_r - 1.0, 0.0), CandyTheme.COCOA, 1.8, true)
		draw_arc(_bobber_pos, bob_r, 0.0, TAU, 24, CandyTheme.COCOA, 2.4, true)
		draw_line(_bobber_pos + Vector2(0.0, -bob_r), _bobber_pos + Vector2(0.0, -bob_r - 7.0), CandyTheme.COCOA_DARK, 2.4, true)
		draw_circle(_bobber_pos + Vector2(-3.8, -3.8), 2.4, Color(1.0, 1.0, 1.0, 0.8))

		# 8) Optional Penguin Auto-Angler Helper on Right Stone Bank
		if _penguin_unlocked:
			var p_c: Vector2 = Vector2(w - 58.0, h - 54.0 + sin(_t * 3.0) * 2.0)
			CandyTheme.draw_ellipse_filled(self, Vector2(w - 56.0, h - 22.0), 42.0, 22.0, 0.0, CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2.4)
			CandyTheme.draw_ellipse_filled(self, p_c, 18.0, 21.0, 0.0, Color("#6B8CA6"), CandyTheme.COCOA, 2.4)
			CandyTheme.draw_ellipse_filled(self, p_c + Vector2(0.0, 3.0), 11.5, 14.5, 0.0, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)
			draw_circle(p_c + Vector2(-6.0, -6.0), 2.4, CandyTheme.COCOA_DARK)
			draw_circle(p_c + Vector2(6.0, -6.0), 2.4, CandyTheme.COCOA_DARK)
			var bk: PackedVector2Array = PackedVector2Array([p_c + Vector2(-4.0, -2.0), p_c + Vector2(4.0, -2.0), p_c + Vector2(0.0, 4.0)])
			draw_colored_polygon(bk, CandyTheme.STAR_GOLD)
			draw_line(p_c + Vector2(-12.0, 5.0), p_c + Vector2(12.0, 5.0), CandyTheme.PINK_DEEP, 4.5, true)
			# Mini fishing rod
			draw_line(p_c + Vector2(-14.0, 2.0), p_c + Vector2(-44.0, -14.0), CandyTheme.COCOA, 3.0, true)

		# 9) Reeling Leaping Candy Fish Celebration!
		if phase == Phase.REELING and not _reel_fish_def.is_empty():
			var pr: float = clampf(_phase_timer / 0.58, 0.0, 1.0)
			var dest: Vector2 = Vector2(w * 0.34, h * 0.44)
			var arc_mid: Vector2 = (_reel_start + dest) * 0.5 + Vector2(0.0, -110.0)
			var fp: Vector2 = _reel_start.lerp(arc_mid, pr).lerp(arc_mid.lerp(dest, pr), pr)
			CandyTheme.draw_star_shape(self, fp, 34.0, 18.0, 8, Color(1.0, 0.94, 0.65, 0.55), Color.TRANSPARENT, 0.0, _t * 3.0)
			PondAquariumPanel.draw_candy_fish(self, fp, 1.45, _reel_fish_def, _t * 2.0, true, false)

		# 10) Golden Bite Alert Ring & Bold `! 咬钩啦！点击提竿！` Callout!
		if phase == Phase.BITE_WINDOW:
			var pulse_r: float = 28.0 + absf(sin(_t * 10.0)) * 16.0
			draw_arc(_bobber_pos, pulse_r, 0.0, TAU, 36, CandyTheme.STAR_YELLOW, 4.8, true)
			draw_arc(_bobber_pos, pulse_r + 6.0, 0.0, TAU, 36, CandyTheme.WHITE, 2.2, true)
			var badge_c: Vector2 = _bobber_pos + Vector2(0.0, -52.0 + sin(_t * 14.0) * 3.5)
			CandyTheme.draw_outlined_circle(self, badge_c, 22.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 3.2)
			draw_string(font, Vector2(badge_c.x - 16.0, badge_c.y + 10.0), "!", HORIZONTAL_ALIGNMENT_CENTER, 32.0, 28, CandyTheme.COCOA_DARK)
			var pill_r: Rect2 = Rect2(Vector2(clampf(badge_c.x - 108.0, 14.0, w - 230.0), badge_c.y - 54.0), Vector2(216.0, 32.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 3, 8, 4), pill_r)
			draw_string(font, Vector2(pill_r.position.x, pill_r.position.y + 22.0), "! 咬钩啦！点击提竿！", HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x, 15, CandyTheme.COCOA_DARK)

		# 11) Splash Droplets
		for sp_v in _splashes:
			var sp: Dictionary = sp_v as Dictionary
			var col: Color = Color(0.95, 0.99, 1.0, clampf(float(sp["life"]) * 1.8, 0.0, 1.0))
			draw_circle(sp["pos"] as Vector2, float(sp["r"]), col)


# ==============================================================================
# Tab 1 Canvas: Gorgeous Animated Crystal Candy Aquarium + 3 Watching Bunnies
# ==============================================================================
class CrystalAquariumCanvas extends Control:
	var _t: float = 0.0
	var _swimmers: Dictionary = {} # uid -> swim state dict
	var _bubbles: Array = []
	var _water_shimmer: ColorRect = null

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(0.0, 390.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for _i in range(16):
			_bubbles.append({
				"u": randf_range(0.08, 0.92),
				"v": randf_range(0.08, 0.72),
				"r": randf_range(2.5, 6.2),
				"spd": randf_range(0.06, 0.14),
				"phase": randf() * TAU,
			})

	func _ready() -> void:
		if _water_shimmer == null:
			_water_shimmer = ColorRect.new()
			_water_shimmer.name = "AquariumWaterShimmer"
			_water_shimmer.anchor_left = 0.0
			_water_shimmer.anchor_top = 0.0
			_water_shimmer.anchor_right = 1.0
			_water_shimmer.anchor_bottom = 1.0
			_water_shimmer.offset_left = 9.0
			_water_shimmer.offset_top = 11.0
			_water_shimmer.offset_right = -9.0
			_water_shimmer.offset_bottom = -99.0
			_water_shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_water_shimmer.color = Color(1.0, 1.0, 1.0, 0.92)
			_water_shimmer.material = StorybookAtmosphere.make_water_material(
				Color(0.84, 0.98, 1.00, 0.24),
				Color(0.54, 0.88, 0.96, 0.22),
				0.56,
				0.48,
				8.5,
				0.0
			)
			add_child(_water_shimmer)

	func sync_aquarium_fish() -> void:
		var gm: Node = CandyDraw.get_singleton("GameManager")
		if gm == null:
			return
		var alive_uids: Dictionary = {}
		var aq_list: Array = gm.get("aquarium_fish") as Array
		for entry_v in aq_list:
			if not (entry_v is Dictionary):
				continue
			var entry: Dictionary = entry_v as Dictionary
			var uid: String = str(entry.get("uid", ""))
			var fid: String = str(entry.get("fish_id", ""))
			if uid.is_empty():
				continue
			alive_uids[uid] = true
			if not _swimmers.has(uid):
				_swimmers[uid] = {
					"uid": uid,
					"fish_id": fid,
					"u": randf_range(0.14, 0.86),
					"v": randf_range(0.16, 0.62),
					"dir": 1.0 if randf() < 0.5 else -1.0,
					"speed": randf_range(0.055, 0.125),
					"bob_amp": randf_range(4.0, 10.0),
					"phase": randf() * TAU,
					"scale": randf_range(1.12, 1.42),
				}
		for old_uid_v in _swimmers.keys():
			var old_uid: String = str(old_uid_v)
			if not alive_uids.has(old_uid):
				_swimmers.erase(old_uid)
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var dt: float = minf(delta, 0.05)
		_t += dt

		# Rise shimmering air bubbles
		for b_v in _bubbles:
			var b: Dictionary = b_v as Dictionary
			var nv: float = float(b["v"]) - float(b["spd"]) * dt
			if nv < 0.07:
				nv = 0.72
				b["u"] = randf_range(0.08, 0.92)
			b["v"] = nv

		# Swim every placed Candy Fish smoothly back and forth
		for uid_v in _swimmers.keys():
			var sw: Dictionary = _swimmers[uid_v] as Dictionary
			var nu: float = float(sw["u"]) + float(sw["dir"]) * float(sw["speed"]) * dt
			if nu < 0.10:
				nu = 0.10
				sw["dir"] = 1.0
			elif nu > 0.90:
				nu = 0.90
				sw["dir"] = -1.0
			sw["u"] = nu

		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var font: Font = CandyTheme.get_font()
		var deck_h: float = 96.0
		var tank_r: Rect2 = Rect2(Vector2(6.0, 8.0), Vector2(w - 12.0, h - deck_h - 8.0))

		# 1) Outer Cozy Cream Gallery Frame
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 3, 22, 4, 0, 0), Rect2(Vector2.ZERO, size))

		# 2) Silky Smooth Pastel Turquoise Crystal Tank Water Gradient (zero harsh horizontal bands!)
		draw_style_box(CandyTheme.make_panel_style(Color("#DEF9FC"), CandyTheme.COCOA, 3, 18, 0, 0, 0), tank_r)
		var inner_r: Rect2 = tank_r.grow(-3.0)
		var top_col := Color("#E4FBFE")
		var mid_col := Color("#BAEBF5")
		var bot_col := Color("#88D9E8")
		var mid_y: float = inner_r.position.y + inner_r.size.y * 0.46
		draw_polygon(
			PackedVector2Array([
				inner_r.position,
				Vector2(inner_r.end.x, inner_r.position.y),
				Vector2(inner_r.end.x, mid_y),
				Vector2(inner_r.position.x, mid_y),
			]),
			PackedColorArray([top_col, top_col, mid_col, mid_col])
		)
		draw_polygon(
			PackedVector2Array([
				Vector2(inner_r.position.x, mid_y),
				Vector2(inner_r.end.x, mid_y),
				inner_r.end,
				Vector2(inner_r.position.x, inner_r.end.y),
			]),
			PackedColorArray([mid_col, mid_col, bot_col, bot_col])
		)

		# Gentle diagonal sunlit water shafts (soft translucent sunbeams)
		for s_i in range(4):
			var sx: float = tank_r.position.x + tank_r.size.x * (0.14 + float(s_i) * 0.24) + sin(_t * 0.7 + float(s_i) * 1.2) * 10.0
			var ray: PackedVector2Array = PackedVector2Array([
				Vector2(sx, tank_r.position.y + 4.0),
				Vector2(sx + 48.0, tank_r.position.y + 4.0),
				Vector2(sx + 8.0, tank_r.end.y - 18.0),
				Vector2(sx - 38.0, tank_r.end.y - 18.0),
			])
			draw_polygon(
				ray,
				PackedColorArray([
					Color(1.0, 1.0, 0.96, 0.30),
					Color(1.0, 1.0, 0.96, 0.22),
					Color(1.0, 1.0, 0.96, 0.02),
					Color(1.0, 1.0, 0.96, 0.04),
				])
			)

		# 3) Sugar-Sand Seabed, Organic Undulating Kelp Ribbons & Bubbly Candy Corals
		var bed_y: float = tank_r.end.y - 26.0
		CandyTheme.draw_ellipse_filled(self, Vector2(tank_r.position.x + tank_r.size.x * 0.26, bed_y + 18.0), tank_r.size.x * 0.38, 28.0, 0.0, Color("#FBEED7"), CandyTheme.COCOA, 2.0)
		CandyTheme.draw_ellipse_filled(self, Vector2(tank_r.position.x + tank_r.size.x * 0.75, bed_y + 18.0), tank_r.size.x * 0.36, 26.0, 0.0, Color("#FFF4E0"), CandyTheme.COCOA, 2.0)
		# Soft pastel sugar pebbles on the sand bed
		for peb in [
			[0.10, 8.0, 10.0, 5.5, Color("#FAD4E2")],
			[0.24, 10.0, 8.0, 4.5, Color("#FFE28A")],
			[0.41, 11.0, 9.0, 5.0, Color("#DCECE5")],
			[0.59, 10.0, 8.5, 4.8, Color("#D8C8F2")],
			[0.78, 9.0, 10.0, 5.2, Color("#FAD4E2")],
			[0.91, 8.0, 7.5, 4.2, Color("#FFE28A")],
		]:
			var pp := Vector2(tank_r.position.x + tank_r.size.x * float(peb[0]), bed_y + float(peb[1]))
			CandyTheme.draw_ellipse_filled(self, pp, float(peb[2]), float(peb[3]), 0.0, peb[4] as Color, CandyTheme.COCOA, 1.5)

		# Lush curved swaying sugar-kelp fronds with organic teardrop leaf buds
		for kdef in [
			[0.09, 82.0, Color("#8DD9B7"), 0.0],
			[0.15, 62.0, Color("#A9E5C9"), 1.3],
			[0.85, 66.0, Color("#A9E5C9"), 2.1],
			[0.91, 84.0, Color("#8DD9B7"), 0.7],
		]:
			var bx: float = tank_r.position.x + tank_r.size.x * float(kdef[0])
			var kh: float = float(kdef[1])
			var kcol: Color = kdef[2] as Color
			var kph: float = float(kdef[3])
			var pts := PackedVector2Array()
			var segs: int = 8
			for si in range(segs + 1):
				var frac: float = float(si) / float(segs)
				var curve_x: float = sin(frac * PI * 1.45 + _t * 2.0 + kph) * (6.0 + 10.0 * frac)
				pts.append(Vector2(bx + curve_x, bed_y + 6.0 - kh * frac))
			draw_polyline(pts, CandyTheme.COCOA, 6.2, true)
			draw_polyline(pts, kcol.darkened(0.08), 3.0, true)
			for li in range(2, segs):
				var p_l: Vector2 = pts[li]
				var side_l: float = -1.0 if li % 2 == 0 else 1.0
				var leaf_c: Vector2 = p_l + Vector2(side_l * 8.5, -2.5)
				CandyTheme.draw_ellipse_filled(self, leaf_c, 9.5, 4.6, side_l * 0.48, kcol, CandyTheme.COCOA, 1.6)
			CandyTheme.draw_ellipse_filled(self, pts[segs] + Vector2(0.0, -3.0), 6.2, 8.2, 0.0, kcol.lightened(0.10), CandyTheme.COCOA, 1.6)

		# Organic rounded bubbly candy coral clusters (storybook hand-drawn clusters!)
		for cdef in [
			[0.29, CandyTheme.PINK_BRIGHT, CandyTheme.PINK],
			[0.71, Color("#FFB899"), Color("#FFDCC8")],
		]:
			var cb: Vector2 = Vector2(tank_r.position.x + tank_r.size.x * float(cdef[0]), bed_y + 4.0)
			var c_main: Color = cdef[1] as Color
			var c_hi: Color = cdef[2] as Color
			for lobe in [
				[Vector2(-18.0, -14.0), 10.5, 16.0, -0.35],
				[Vector2(-7.0, -24.0), 11.5, 19.0, -0.12],
				[Vector2(8.0, -22.0), 11.0, 18.0, 0.16],
				[Vector2(19.0, -12.0), 9.5, 14.0, 0.38],
			]:
				var lp: Vector2 = cb + (lobe[0] as Vector2)
				CandyTheme.draw_ellipse_filled(self, lp, float(lobe[1]), float(lobe[2]), float(lobe[3]), c_main, CandyTheme.COCOA, 2.0)
				draw_circle(lp + Vector2(-2.5, -5.0), 3.2, Color(c_hi.r, c_hi.g, c_hi.b, 0.85))
			CandyTheme.draw_ellipse_filled(self, cb + Vector2(0.0, -3.0), 22.0, 9.5, 0.0, c_main.darkened(0.05), CandyTheme.COCOA, 2.0)

		# Center Pearl Clam Decoration
		var shell_c: Vector2 = Vector2(tank_r.get_center().x, bed_y + 2.0)
		CandyTheme.draw_ellipse_filled(self, shell_c, 20.0, 11.0, 0.0, CandyTheme.LAVENDER, CandyTheme.COCOA, 2.0)
		CandyTheme.draw_outlined_circle(self, shell_c + Vector2(0.0, -5.0), 6.2, CandyTheme.WHITE, CandyTheme.COCOA, 1.6)
		draw_circle(shell_c + Vector2(-2.0, -7.0), 2.0, Color(1.0, 1.0, 1.0, 0.9))

		# 4) Rising Shimmering Air Bubbles
		for b_v in _bubbles:
			var b: Dictionary = b_v as Dictionary
			var bp: Vector2 = Vector2(
				tank_r.position.x + float(b["u"]) * tank_r.size.x + sin(_t * 2.6 + float(b["phase"])) * 4.0,
				tank_r.position.y + float(b["v"]) * tank_r.size.y
			)
			var br_f: float = float(b["r"])
			draw_circle(bp, br_f, Color(1.0, 1.0, 1.0, 0.45))
			draw_arc(bp, br_f, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.85), 1.4, true)

		# 5) ALL Swimming Fish in GameManager.aquarium_fish!
		if _swimmers.is_empty():
			var hint_r: Rect2 = Rect2(Vector2(tank_r.get_center().x - 165.0, tank_r.get_center().y - 24.0), Vector2(330.0, 44.0))
			draw_style_box(CandyTheme.make_pill_style(Color(1.0, 1.0, 1.0, 0.78), CandyTheme.COCOA, 2, 12, 6), hint_r)
			draw_string(font, Vector2(hint_r.position.x, hint_r.position.y + 27.0), "水缸里空空的～从下方放入钓到的糖果鱼吧！", HORIZONTAL_ALIGNMENT_CENTER, hint_r.size.x, 13, CandyTheme.COCOA_DARK)
		else:
			var dr: Node = CandyDraw.get_singleton("DataRegistry")
			for uid_v in _swimmers.keys():
				var sw: Dictionary = _swimmers[uid_v] as Dictionary
				var fid: String = str(sw["fish_id"])
				var fdef: Dictionary = dr.call("get_fish_def", fid) as Dictionary if dr != null else {}
				var fx: float = tank_r.position.x + float(sw["u"]) * tank_r.size.x
				var fy: float = tank_r.position.y + float(sw["v"]) * tank_r.size.y + sin(_t * 2.5 + float(sw["phase"])) * float(sw["bob_amp"])
				var flip: bool = float(sw["dir"]) < 0.0
				PondAquariumPanel.draw_candy_fish(self, Vector2(fx, fy), float(sw["scale"]), fdef, _t + float(sw["phase"]), flip, false)

		# Glossy front tank corner highlights & cocoa border re-stroke
		draw_line(tank_r.position + Vector2(18.0, 22.0), tank_r.position + Vector2(44.0, 56.0), Color(1.0, 1.0, 1.0, 0.48), 6.0, true)
		draw_line(tank_r.position + Vector2(38.0, 20.0), tank_r.position + Vector2(54.0, 42.0), Color(1.0, 1.0, 1.0, 0.36), 3.0, true)

		# 6) Bottom Glass Observation Deck with up to 3 Deployed Watching Bunnies!
		var deck_y: float = tank_r.end.y + 4.0
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 14, 0, 0, 0), Rect2(Vector2(10.0, deck_y), Vector2(w - 20.0, deck_h - 10.0)))
		draw_line(Vector2(18.0, deck_y + 10.0), Vector2(w - 18.0, deck_y + 10.0), CandyTheme.CARAMEL, 3.0, true)

		var gm_b: Node = CandyDraw.get_singleton("GameManager")
		var dr_b: Node = CandyDraw.get_singleton("DataRegistry")
		var watching: Array = gm_b.get("aquarium_bunnies") as Array if gm_b != null else []
		if watching.is_empty():
			draw_string(font, Vector2(16.0, deck_y + 52.0), "观鱼长椅：点击下方挑选最多 3 只兔兔来欣赏水族馆！", HORIZONTAL_ALIGNMENT_CENTER, w - 32.0, 13, CandyTheme.COCOA_SOFT)
		else:
			var count: int = mini(3, watching.size())
			var bunnies_dict: Dictionary = gm_b.get("bunnies") as Dictionary if gm_b != null else {}
			for idx in range(count):
				var buid: String = str(watching[idx])
				var b_v: Variant = bunnies_dict.get(buid, {})
				if not (b_v is Dictionary) or (b_v as Dictionary).is_empty():
					continue
				var b: Dictionary = b_v as Dictionary
				var bx: float = lerpf(w * 0.22, w * 0.78, 0.5 if count == 1 else float(idx) / float(count - 1))
				var bob_y: float = sin(_t * 3.0 + float(idx) * 1.4) * 2.5
				var bid: String = str(b.get("breed_id", ""))
				var bdef: Dictionary = dr_b.call("get_breed_def", bid) as Dictionary if dr_b != null else {}
				var b_rect: Rect2 = Rect2(Vector2(bx - 36.0, deck_y - 10.0 + bob_y), Vector2(72.0, 72.0))
				var drew_png: bool = CandyDraw.draw_art_override(self, "bunnies/%s.png" % bid, b_rect, Color.WHITE, true, true)
				if not drew_png:
					var pal: Dictionary = CandyTheme.get_breed_palette(bdef)
					CandyTheme.draw_cute_bunny(
						self,
						Vector2(bx, deck_y + 32.0 + bob_y),
						0.66,
						pal["fur"] as Color,
						pal["ear"] as Color,
						pal["blush"] as Color,
						"sparkle",
						CandyTheme.MINT,
						_t + float(idx),
						true,
						str(pal["pattern"])
					)
				# Floating little happy heart above watching bunny
				var heart_p: Vector2 = Vector2(bx + 24.0, deck_y + 4.0 + sin(_t * 2.5 + float(idx)) * 4.0)
				CandyTheme.draw_heart_shape(self, heart_p, 6.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.3)
				# Cozy name pill below bunny
				var name_r: Rect2 = Rect2(Vector2(bx - 48.0, deck_y + 62.0), Vector2(96.0, 20.0))
				draw_style_box(CandyTheme.make_pill_style(CandyTheme.PINK.lerp(CandyTheme.WHITE, 0.35), CandyTheme.COCOA, 1, 4, 1), name_r)
				draw_string(font, Vector2(name_r.position.x, name_r.position.y + 14.5), str(b.get("name", "小糖兔")), HORIZONTAL_ALIGNMENT_CENTER, name_r.size.x, 11, CandyTheme.COCOA_DARK)


# ==============================================================================
# Lifecycle & UI Builder
# ==============================================================================
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_build_ui()
	_wire_signals()
	refresh_view()


func _wire_signals() -> void:
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb == null:
		return
	var cb: Callable = Callable(self, "_on_external_state_updated")
	if sb.has_signal("aquarium_updated") and not sb.is_connected("aquarium_updated", cb):
		sb.connect("aquarium_updated", cb)
	if sb.has_signal("currency_changed"):
		sb.connect("currency_changed", func(_c: String) -> void:
			if visible:
				refresh_view()
		)
	if sb.has_signal("bunny_updated"):
		sb.connect("bunny_updated", func(_uid: String) -> void:
			if visible:
				refresh_view()
		)


func _on_external_state_updated() -> void:
	if visible:
		refresh_view()


func open_with_context(subtab: int = 0, _ctx: String = "") -> void:
	set_active_tab(subtab)


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, _tab_roots.size() - 1)
	if active_tab != TAB_POND and _pond_canvas != null:
		_pond_canvas.reset_to_idle()
	for i in range(_tab_roots.size()):
		(_tab_roots[i] as Control).visible = (i == active_tab)
		(_tab_buttons[i] as _PondTabPill).set_active_state(i == active_tab)
	refresh_view()


func _build_ui() -> void:
	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	# Compact Cozy Header
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 3, 18, 2, 12, 7))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title: Label = CandyTheme.make_label("糖果锦鲤池 & 水晶水族馆", 19, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(38.0, 32.0)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 16)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		if _pond_canvas != null:
			_pond_canvas.reset_to_idle()
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Two Sleek Pastel Tab Pills
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 10)
	root_vb.add_child(tab_hb)

	var btn_t0: _PondTabPill = _PondTabPill.new("pond", "糖果锦鲤池", CandyTheme.SKY)
	btn_t0.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(TAB_POND)
	)
	tab_hb.add_child(btn_t0)
	_tab_buttons.append(btn_t0)

	var btn_t1: _PondTabPill = _PondTabPill.new("aquarium", "水晶糖果水族馆", CandyTheme.PINK)
	btn_t1.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(TAB_AQUARIUM)
	)
	tab_hb.add_child(btn_t1)
	_tab_buttons.append(btn_t1)

	# Tab 0 & Tab 1 Containers
	_tab_roots.append(_build_pond_tab(root_vb))
	_tab_roots.append(_build_aquarium_tab(root_vb))
	set_active_tab(TAB_POND)


func _build_pond_tab(parent: VBoxContainer) -> Control:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	# 1) Pond Lv & XP + Baits + Penguin Helper Bar
	var top_card: PanelContainer = PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 16, 1, 10, 8))
	vb.add_child(top_card)

	var tvb: VBoxContainer = VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	top_card.add_child(tvb)

	var lv_hb: HBoxContainer = HBoxContainer.new()
	lv_hb.add_theme_constant_override("separation", 8)
	tvb.add_child(lv_hb)

	_lbl_pond_lv = CandyTheme.make_label("锦鲤池 Lv.1", 14, CandyTheme.COCOA_DARK)
	lv_hb.add_child(_lbl_pond_lv)

	_pb_pond_xp = ProgressBar.new()
	_pb_pond_xp.min_value = 0.0
	_pb_pond_xp.max_value = 30.0
	_pb_pond_xp.value = 0.0
	_pb_pond_xp.show_percentage = false
	_pb_pond_xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pb_pond_xp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pb_pond_xp.custom_minimum_size = Vector2(0.0, 14.0)
	lv_hb.add_child(_pb_pond_xp)

	_lbl_pond_luck = CandyTheme.make_label("XP 0/30 · 稀有+0%", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	lv_hb.add_child(_lbl_pond_luck)

	var bait_hb: HBoxContainer = HBoxContainer.new()
	bait_hb.add_theme_constant_override("separation", 8)
	tvb.add_child(bait_hb)

	_lbl_baits = CandyTheme.make_label("鱼饵：5/10", 14, CandyTheme.COCOA_DARK)
	_lbl_baits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bait_hb.add_child(_lbl_baits)

	_btn_refill_baits = Button.new()
	_btn_refill_baits.text = "免费补充鱼饵 (+5)"
	CandyTheme.style_pill_button(_btn_refill_baits, CandyTheme.MINT, true, 12)
	_btn_refill_baits.pressed.connect(_on_refill_baits_pressed)
	bait_hb.add_child(_btn_refill_baits)

	var pg_wrap: HBoxContainer = HBoxContainer.new()
	pg_wrap.add_theme_constant_override("separation", 4)
	bait_hb.add_child(pg_wrap)
	_penguin_glyph = _PondMiniGlyph.new("penguin", Vector2(24.0, 24.0))
	pg_wrap.add_child(_penguin_glyph)

	_btn_penguin = Button.new()
	_btn_penguin.text = "企鹅自动钓手"
	CandyTheme.style_pill_button(_btn_penguin, CandyTheme.SKY, true, 12)
	_btn_penguin.pressed.connect(_on_unlock_penguin_pressed)
	pg_wrap.add_child(_btn_penguin)

	# 2) Lush Animated Pastel Sugar-Pond Canvas
	_pond_canvas = CandyPondCanvas.new()
	_pond_canvas.pond_clicked_for_action.connect(_on_pond_primary_action)
	_pond_canvas.state_changed.connect(_on_pond_state_changed)
	vb.add_child(_pond_canvas)

	# 3) Big Tactile Cast / Reel Action Button
	_btn_pond_action = Button.new()
	_btn_pond_action.text = "抛竿钓鱼"
	_btn_pond_action.custom_minimum_size = Vector2(0.0, 50.0)
	CandyTheme.style_button(_btn_pond_action, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 18, 3, 17)
	_btn_pond_action.pressed.connect(_on_pond_primary_action)
	vb.add_child(_btn_pond_action)

	# 4) Rich Catch Reveal Banner
	_catch_panel = PanelContainer.new()
	_catch_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 3, 18, 2, 12, 10))
	vb.add_child(_catch_panel)

	var cvb: VBoxContainer = VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)
	_catch_panel.add_child(cvb)

	var ctop: HBoxContainer = HBoxContainer.new()
	ctop.add_theme_constant_override("separation", 10)
	cvb.add_child(ctop)

	_catch_fish_canvas = _FishIconCanvas.new({}, false, Vector2(74.0, 56.0), 1.15)
	ctop.add_child(_catch_fish_canvas)

	var cinfo: VBoxContainer = VBoxContainer.new()
	cinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cinfo.add_theme_constant_override("separation", 3)
	ctop.add_child(cinfo)

	_lbl_catch_title = CandyTheme.make_label("抛竿开始今日垂钓吧！", 15, CandyTheme.COCOA_DARK)
	cinfo.add_child(_lbl_catch_title)

	var desc_hb: HBoxContainer = HBoxContainer.new()
	desc_hb.add_theme_constant_override("separation", 5)
	cinfo.add_child(desc_hb)
	desc_hb.add_child(_PondMiniGlyph.new("heart", Vector2(16.0, 16.0)))
	_lbl_catch_desc = CandyTheme.make_label("等待金色感叹号弹出后点击池塘，收集 24 种糖果鱼！", 12, CandyTheme.COCOA_SOFT)
	_lbl_catch_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_catch_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_hb.add_child(_lbl_catch_desc)

	var cact: HBoxContainer = HBoxContainer.new()
	cact.add_theme_constant_override("separation", 8)
	cvb.add_child(cact)

	_btn_catch_to_aq = Button.new()
	_btn_catch_to_aq.text = "放入水族馆"
	_btn_catch_to_aq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_catch_to_aq.custom_minimum_size = Vector2(0.0, 38.0)
	_btn_catch_to_aq.visible = false
	CandyTheme.style_button(_btn_catch_to_aq, CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 2, 14)
	_btn_catch_to_aq.pressed.connect(_on_catch_place_aquarium_pressed)
	cact.add_child(_btn_catch_to_aq)

	_btn_catch_keep = Button.new()
	_btn_catch_keep.text = "留着喂兔兔"
	_btn_catch_keep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_catch_keep.custom_minimum_size = Vector2(0.0, 38.0)
	_btn_catch_keep.visible = false
	CandyTheme.style_button(_btn_catch_keep, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 14, 2, 14)
	_btn_catch_keep.pressed.connect(_on_catch_keep_or_feed_pressed)
	cact.add_child(_btn_catch_keep)

	_quick_feed_box = HBoxContainer.new()
	_quick_feed_box.visible = false
	_quick_feed_box.add_theme_constant_override("separation", 6)
	cvb.add_child(_quick_feed_box)

	# 5) Collapsible 24-Species Candy Fish Encyclopedia
	_btn_dex_toggle = Button.new()
	_btn_dex_toggle.text = "24 种糖果鱼图鉴（已发现 0/24）  ▾"
	_btn_dex_toggle.custom_minimum_size = Vector2(0.0, 40.0)
	CandyTheme.style_button(_btn_dex_toggle, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 14, 2, 14)
	_btn_dex_toggle.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_dex_expanded = not _dex_expanded
		_refresh_fish_dex()
	)
	vb.add_child(_btn_dex_toggle)

	_dex_grid = GridContainer.new()
	_dex_grid.columns = 3
	_dex_grid.visible = false
	_dex_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dex_grid.add_theme_constant_override("h_separation", 6)
	_dex_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(_dex_grid)

	return scroll


func _build_aquarium_tab(parent: VBoxContainer) -> Control:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.visible = false
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 9)
	scroll.add_child(vb)

	# 1) Live Dual Multiplier Pill (Prominent!)
	var mult_pill: PanelContainer = PanelContainer.new()
	mult_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.30), CandyTheme.COCOA_DARK, 3, 14, 7))
	vb.add_child(mult_pill)

	var mhb: HBoxContainer = HBoxContainer.new()
	mhb.add_theme_constant_override("separation", 8)
	mult_pill.add_child(mhb)

	_lbl_aq_mult = CandyTheme.make_label("糖果售价 +0%  ·  休息甜蜜值 +0%", 15, CandyTheme.COCOA_DARK)
	_lbl_aq_mult.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mhb.add_child(_lbl_aq_mult)

	_lbl_aq_count = CandyTheme.make_label("馆藏 0/80 条", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	mhb.add_child(_lbl_aq_count)

	# 2) Live Animated Glass Tank + Bottom Watching Bunnies Observation Deck
	_aq_canvas = CrystalAquariumCanvas.new()
	vb.add_child(_aq_canvas)

	# 3) Place Inventory Fish into Aquarium Card
	var inv_card: PanelContainer = PanelContainer.new()
	inv_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 18, 2, 12, 10))
	vb.add_child(inv_card)

	var ivb: VBoxContainer = VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 6)
	inv_card.add_child(ivb)

	var ihdr: HBoxContainer = HBoxContainer.new()
	ivb.add_child(ihdr)
	var ititle: Label = CandyTheme.make_label("放置库存糖果鱼入馆（永久叠加双倍加成）", 14, CandyTheme.COCOA_DARK)
	ititle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ihdr.add_child(ititle)

	var btn_place_all: Button = Button.new()
	btn_place_all.text = "一键全放"
	CandyTheme.style_pill_button(btn_place_all, CandyTheme.MINT, true, 12)
	btn_place_all.pressed.connect(_on_place_all_fish_pressed)
	ihdr.add_child(btn_place_all)

	_aq_inv_box = VBoxContainer.new()
	_aq_inv_box.add_theme_constant_override("separation", 5)
	ivb.add_child(_aq_inv_box)

	# Collapsible In-Tank Management (return fish to basket if needed)
	_btn_aq_manage_toggle = Button.new()
	_btn_aq_manage_toggle.text = "管理馆内糖果鱼（收回鱼篓）  ▾"
	_btn_aq_manage_toggle.custom_minimum_size = Vector2(0.0, 34.0)
	CandyTheme.style_button(_btn_aq_manage_toggle, CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 12, 2, 12)
	_btn_aq_manage_toggle.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_aq_tank_manage_expanded = not _aq_tank_manage_expanded
		_refresh_aquarium_tab()
	)
	ivb.add_child(_btn_aq_manage_toggle)

	_aq_tank_manage_box = VBoxContainer.new()
	_aq_tank_manage_box.visible = false
	_aq_tank_manage_box.add_theme_constant_override("separation", 4)
	ivb.add_child(_aq_tank_manage_box)

	# 4) Choose Up to 3 Watching Bunnies Card
	var b_card: PanelContainer = PanelContainer.new()
	b_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 3, 18, 2, 12, 10))
	vb.add_child(b_card)

	var bvb: VBoxContainer = VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	b_card.add_child(bvb)

	_lbl_aq_bunny_hdr = CandyTheme.make_label("挑选观鱼兔兔（已选 0/3 只）", 14, CandyTheme.COCOA_DARK)
	bvb.add_child(_lbl_aq_bunny_hdr)

	_aq_bunny_grid = GridContainer.new()
	_aq_bunny_grid.columns = 3
	_aq_bunny_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aq_bunny_grid.add_theme_constant_override("h_separation", 6)
	_aq_bunny_grid.add_theme_constant_override("v_separation", 6)
	bvb.add_child(_aq_bunny_grid)

	return scroll


# ==============================================================================
# Refresh Logic
# ==============================================================================
func refresh_view() -> void:
	_refresh_pond_tab()
	_refresh_aquarium_tab()


func _refresh_pond_tab() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if gm == null or dr == null:
		return
	var plv: int = int(gm.get("pond_level"))
	var pxp: int = int(gm.get("pond_xp"))
	var xp_need: int = maxi(30, plv * 30)
	var luck_pct: int = maxi(0, plv - 1) * 8
	if _lbl_pond_lv != null:
		_lbl_pond_lv.text = "锦鲤池 Lv.%d" % plv
	if _pb_pond_xp != null:
		_pb_pond_xp.max_value = float(xp_need)
		_pb_pond_xp.value = float(pxp)
	if _lbl_pond_luck != null:
		_lbl_pond_luck.text = "XP %d/%d · 稀有率+%d%%" % [pxp, xp_need, luck_pct]

	var fish_cfg: Dictionary = dr.get("fish_config") as Dictionary
	var max_b: int = int(fish_cfg.get("max_baits", 10))
	var baits: int = int(gm.get("fishing_baits"))
	if _lbl_baits != null:
		_lbl_baits.text = "鱼饵：%d/%d" % [baits, max_b]
	if _btn_refill_baits != null:
		_btn_refill_baits.disabled = (baits >= max_b)
		_btn_refill_baits.text = "鱼饵已满" if baits >= max_b else "补充鱼饵 (+5)"

	var pg_on: bool = bool(gm.get("penguin_angler_unlocked"))
	var pg_cost: int = int(dr.call("get_economy_value", "penguin_angler_unlock_stars", 120))
	if _penguin_glyph != null:
		_penguin_glyph.unlocked = pg_on
		_penguin_glyph.queue_redraw()
	if _btn_penguin != null:
		if pg_on:
			_btn_penguin.text = "企鹅钓手 · 自动钓鱼中"
			_btn_penguin.disabled = true
			CandyTheme.style_pill_button(_btn_penguin, CandyTheme.GREEN_SOFT, true, 12)
		else:
			_btn_penguin.text = "企鹅自动钓手 (%d星糖)" % pg_cost
			_btn_penguin.disabled = false
			CandyTheme.style_pill_button(_btn_penguin, CandyTheme.SKY, true, 12)
	if _pond_canvas != null:
		_pond_canvas.set_penguin_unlocked(pg_on)

	_update_pond_action_button()
	_refresh_catch_banner()
	_refresh_fish_dex()


func _update_pond_action_button() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if _btn_pond_action == null or _pond_canvas == null or gm == null:
		return
	var baits: int = int(gm.get("fishing_baits"))
	if _pond_canvas.is_bite_ready():
		_btn_pond_action.disabled = false
		_btn_pond_action.text = "! 咬钩啦！点击提竿！"
		CandyTheme.style_button(_btn_pond_action, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 18, 3, 18)
	elif _pond_canvas.is_fishing_active():
		_btn_pond_action.disabled = false
		_btn_pond_action.text = "静候糖果鱼咬钩中...（看到金色感叹号再点）"
		CandyTheme.style_button(_btn_pond_action, CandyTheme.SKY, CandyTheme.COCOA_DARK, 18, 3, 15)
	else:
		_btn_pond_action.disabled = false
		_btn_pond_action.text = "抛竿钓鱼（剩余 %d 份鱼饵）" % baits if baits > 0 else "鱼饵不足 · 点击上方补充鱼饵"
		CandyTheme.style_button(_btn_pond_action, CandyTheme.PINK_BRIGHT if baits > 0 else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 18, 3, 17)


func _refresh_catch_banner() -> void:
	if _catch_panel == null or _last_catch.is_empty():
		return
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	var fid: String = str(_last_catch.get("fish_id", ""))
	var fdef: Dictionary = _last_catch.get("fish_def", {}) as Dictionary
	if fdef.is_empty() and dr != null:
		fdef = dr.call("get_fish_def", fid) as Dictionary
	var fname: String = str(fdef.get("name", _last_catch.get("name", "糖果鱼")))
	var rar: String = str(fdef.get("rarity", "common"))
	var rar_cn: String = CandyTheme.get_rarity_label(rar)
	var hxp: int = int(fdef.get("heart_exp", 5))
	var f_pct: int = int(round(float(fdef.get("aquarium_food_bonus", 0.02)) * 100.0))
	var s_pct: int = int(round(float(fdef.get("aquarium_sweet_bonus", 0.02)) * 100.0))
	var is_new: bool = bool(_last_catch.get("is_new", false))
	var fish_inv: Dictionary = gm.get("fish_inventory") as Dictionary if gm != null else {}
	var in_bag: int = int(fish_inv.get(fid, 0))

	var r_col: Color = CandyTheme.get_rarity_color(rar)
	var r_bdr: Color = CandyTheme.get_rarity_border(rar)
	_catch_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(r_col.lerp(CandyTheme.WHITE, 0.52), r_bdr, 3, 18, 2, 12, 10))
	if _catch_fish_canvas != null:
		_catch_fish_canvas.set_fish(fdef, true)
	var new_tag: String = " [新图鉴!]" if is_new else ""
	if _lbl_catch_title != null:
		_lbl_catch_title.text = "钓到【%s】[%s]%s  (鱼篓 ×%d)" % [fname, rar_cn, new_tag, in_bag]
	if _lbl_catch_desc != null:
		_lbl_catch_desc.text = "+%d 好感经验 · 入馆加成：售价 +%d%% / 甜蜜 +%d%%" % [hxp, f_pct, s_pct]

	if _btn_catch_to_aq != null:
		_btn_catch_to_aq.visible = true
		_btn_catch_to_aq.disabled = (in_bag <= 0)
		_btn_catch_to_aq.text = "放入水族馆" if in_bag > 0 else "已放入 / 已喂完"
	if _btn_catch_keep != null:
		_btn_catch_keep.visible = true
		_btn_catch_keep.disabled = (in_bag <= 0)
		_btn_catch_keep.text = "留着喂兔兔（展开直喂）" if (in_bag > 0 and not _show_quick_feed) else ("收起喂食栏" if in_bag > 0 else "已留存鱼篓")

	if _quick_feed_box != null:
		_quick_feed_box.visible = _show_quick_feed and in_bag > 0
		for ch in _quick_feed_box.get_children():
			ch.queue_free()
		if _quick_feed_box.visible and gm != null:
			var bunnies_dict: Dictionary = gm.get("bunnies") as Dictionary
			var shown: int = 0
			for buid_v in bunnies_dict.keys():
				var buid: String = str(buid_v)
				var b: Dictionary = bunnies_dict[buid] as Dictionary
				var fb: Button = Button.new()
				fb.text = "喂给 %s (♥%d)" % [str(b.get("name", "小糖兔")), int(b.get("heart_level", 1))]
				fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				CandyTheme.style_pill_button(fb, CandyTheme.PINK, true, 12)
				var cap_buid: String = buid
				var cap_fid: String = fid
				var cap_bname: String = str(b.get("name", "兔兔"))
				fb.pressed.connect(func() -> void:
					var res: Dictionary = gm.call("feed_fish_to_bunny", cap_buid, cap_fid) as Dictionary
					if bool(res.get("ok", false)) and sb != null and sb.has_signal("toast_message"):
						var up_tag: String = " 好感升级到 ♥%d！" % int(res.get("heart_level", 1)) if bool(res.get("leveled_up", false)) else ""
						sb.emit_signal("toast_message", "喂给 %s 吃了【%s】(+%d好感经验)%s" % [cap_bname, fname, int(res.get("xp_gained", hxp)), up_tag])
					refresh_view()
				)
				_quick_feed_box.add_child(fb)
				shown += 1
				if shown >= 3:
					break


func _refresh_fish_dex() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if _btn_dex_toggle == null or _dex_grid == null or dr == null or gm == null:
		return
	var all_fish: Array = dr.call("get_all_fish_defs") as Array
	var fish_disc: Dictionary = gm.get("fish_discovered") as Dictionary
	var fish_inv: Dictionary = gm.get("fish_inventory") as Dictionary
	var total: int = all_fish.size()
	var disc_count: int = 0
	for f_v in all_fish:
		if f_v is Dictionary and bool(fish_disc.get(str((f_v as Dictionary).get("id", "")), false)):
			disc_count += 1
	_btn_dex_toggle.text = "%d 种糖果鱼图鉴（已发现 %d/%d）  %s" % [total, disc_count, total, "▴" if _dex_expanded else "▾"]
	_dex_grid.visible = _dex_expanded
	if not _dex_expanded:
		return

	for ch in _dex_grid.get_children():
		ch.queue_free()
	for f_v in all_fish:
		if not (f_v is Dictionary):
			continue
		var fd: Dictionary = f_v as Dictionary
		var fid: String = str(fd.get("id", ""))
		var is_disc: bool = bool(fish_disc.get(fid, false))
		var bag_cnt: int = int(fish_inv.get(fid, 0))
		var rar: String = str(fd.get("rarity", "common"))
		var r_col: Color = CandyTheme.get_rarity_color(rar)
		var r_bdr: Color = CandyTheme.get_rarity_border(rar) if is_disc else CandyTheme.COCOA_SOFT

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(r_col.lerp(CandyTheme.WHITE, 0.58) if is_disc else CandyTheme.CREAM_DEEP, r_bdr, 2, 12, 0, 6, 6))
		_dex_grid.add_child(card)

		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 3)
		card.add_child(cvb)

		var icon_wrap: CenterContainer = CenterContainer.new()
		cvb.add_child(icon_wrap)
		icon_wrap.add_child(_FishIconCanvas.new(fd, is_disc, Vector2(64.0, 42.0), 0.85))

		var name_txt: String = str(fd.get("name", fid)) if is_disc else "???"
		cvb.add_child(CandyTheme.make_label(name_txt, 12, CandyTheme.COCOA_DARK if is_disc else CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))
		var sub_txt: String = "♥+%d · 篓×%d" % [int(fd.get("heart_exp", 5)), bag_cnt] if is_disc else CandyTheme.get_rarity_label(rar)
		cvb.add_child(CandyTheme.make_label(sub_txt, 10, r_bdr, HORIZONTAL_ALIGNMENT_CENTER))


func _refresh_aquarium_tab() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var em: Node = CandyDraw.get_singleton("EconomyManager")
	if gm == null or dr == null or em == null:
		return
	var food_pct: int = int(round((float(em.call("get_aquarium_food_mult")) - 1.0) * 100.0))
	var sweet_pct: int = int(round((float(em.call("get_aquarium_sweetness_mult")) - 1.0) * 100.0))
	var fish_cfg: Dictionary = dr.get("fish_config") as Dictionary
	var max_f: int = int(fish_cfg.get("aquarium_max_fish", 80))
	var aq_fish: Array = gm.get("aquarium_fish") as Array
	if _lbl_aq_mult != null:
		_lbl_aq_mult.text = "糖果售价 +%d%%  ·  休息甜蜜值 +%d%%" % [food_pct, sweet_pct]
	if _lbl_aq_count != null:
		_lbl_aq_count.text = "馆藏 %d/%d 条" % [aq_fish.size(), max_f]
	if _aq_canvas != null:
		_aq_canvas.sync_aquarium_fish()

	# Rebuild fish inventory placement rows
	var fish_inv: Dictionary = gm.get("fish_inventory") as Dictionary
	if _aq_inv_box != null:
		for ch in _aq_inv_box.get_children():
			ch.queue_free()
		var inv_keys: Array = fish_inv.keys()
		if inv_keys.is_empty():
			_aq_inv_box.add_child(CandyTheme.make_label("鱼篓暂时空空的～切回「糖果锦鲤池」抛竿钓几条小鱼吧！", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))
		else:
			for fid_v in inv_keys:
				var fid: String = str(fid_v)
				var cnt: int = int(fish_inv.get(fid, 0))
				if cnt <= 0:
					continue
				var fd: Dictionary = dr.call("get_fish_def", fid) as Dictionary
				if fd.is_empty():
					continue
				var row_p: PanelContainer = PanelContainer.new()
				row_p.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 12, 0, 8, 5))
				_aq_inv_box.add_child(row_p)

				var rhb: HBoxContainer = HBoxContainer.new()
				rhb.add_theme_constant_override("separation", 8)
				row_p.add_child(rhb)

				rhb.add_child(_FishIconCanvas.new(fd, true, Vector2(48.0, 34.0), 0.72))
				var f_pct: int = int(round(float(fd.get("aquarium_food_bonus", 0.02)) * 100.0))
				var s_pct: int = int(round(float(fd.get("aquarium_sweet_bonus", 0.02)) * 100.0))
				var info_lbl: Label = CandyTheme.make_label("%s ×%d\n入馆：售价+%d%% · 甜蜜+%d%%" % [str(fd.get("name", fid)), cnt, f_pct, s_pct], 12, CandyTheme.COCOA_DARK)
				info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				rhb.add_child(info_lbl)

				var btn_in: Button = Button.new()
				btn_in.text = "放入水族馆"
				CandyTheme.style_pill_button(btn_in, CandyTheme.MINT, true, 12)
				var cap_fid: String = fid
				btn_in.pressed.connect(func() -> void:
					if bool(gm.call("place_fish_in_aquarium", cap_fid)):
						refresh_view()
				)
				rhb.add_child(btn_in)

	# Collapsible in-tank removal manager
	if _btn_aq_manage_toggle != null and _aq_tank_manage_box != null:
		_btn_aq_manage_toggle.text = "管理馆内糖果鱼（当前 %d 条，可收回鱼篓）  %s" % [aq_fish.size(), "▴" if _aq_tank_manage_expanded else "▾"]
		_aq_tank_manage_box.visible = _aq_tank_manage_expanded
		for ch in _aq_tank_manage_box.get_children():
			ch.queue_free()
		if _aq_tank_manage_expanded:
			if aq_fish.is_empty():
				_aq_tank_manage_box.add_child(CandyTheme.make_label("水族馆里还没有小鱼哦～", 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))
			else:
				for entry_v in aq_fish:
					if not (entry_v is Dictionary):
						continue
					var entry: Dictionary = entry_v as Dictionary
					var uid: String = str(entry.get("uid", ""))
					var fid: String = str(entry.get("fish_id", ""))
					var fd: Dictionary = dr.call("get_fish_def", fid) as Dictionary
					var mhb: HBoxContainer = HBoxContainer.new()
					mhb.add_theme_constant_override("separation", 6)
					_aq_tank_manage_box.add_child(mhb)
					var ml: Label = CandyTheme.make_label("· %s [%s]" % [str(fd.get("name", fid)), CandyTheme.get_rarity_label(str(fd.get("rarity", "common")))], 12, CandyTheme.COCOA_DARK)
					ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					mhb.add_child(ml)
					var btn_rem: Button = Button.new()
					btn_rem.text = "收回鱼篓"
					CandyTheme.style_pill_button(btn_rem, CandyTheme.PEACH, false, 11)
					var cap_uid: String = uid
					btn_rem.pressed.connect(func() -> void:
						CandyTheme.play_sfx("click")
						gm.call("remove_fish_from_aquarium", cap_uid)
						refresh_view()
					)
					mhb.add_child(btn_rem)

	# Watching Bunnies Picker (Up to 3!)
	var max_b: int = int(fish_cfg.get("aquarium_max_bunnies", 3))
	var aq_bunnies: Array = gm.get("aquarium_bunnies") as Array
	var bunnies_dict: Dictionary = gm.get("bunnies") as Dictionary
	if _lbl_aq_bunny_hdr != null:
		_lbl_aq_bunny_hdr.text = "挑选观鱼兔兔（已选 %d/%d 只 · 点击切换）" % [aq_bunnies.size(), max_b]
	if _aq_bunny_grid != null:
		for ch in _aq_bunny_grid.get_children():
			ch.queue_free()
		for buid_v in bunnies_dict.keys():
			var buid: String = str(buid_v)
			var b: Dictionary = bunnies_dict[buid] as Dictionary
			var bdef: Dictionary = dr.call("get_breed_def", str(b.get("breed_id", ""))) as Dictionary
			var selected: bool = aq_bunnies.has(buid)
			var b_btn: Button = Button.new()
			b_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_btn.custom_minimum_size = Vector2(0.0, 48.0)
			var tag: String = " [观鱼中]" if selected else ""
			b_btn.text = "%s%s\n%s" % [str(b.get("name", "小糖兔")), tag, str(bdef.get("name", "奶油兔"))]
			CandyTheme.style_button(b_btn, CandyTheme.MINT if selected else CandyTheme.WHITE, CandyTheme.COCOA_DARK, 14, 3 if selected else 2, 12)
			var cap_buid: String = buid
			b_btn.pressed.connect(func() -> void:
				_toggle_watching_bunny(cap_buid)
			)
			_aq_bunny_grid.add_child(b_btn)


# ==============================================================================
# Interaction Handlers
# ==============================================================================
func _on_pond_primary_action() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if _pond_canvas == null or gm == null:
		return
	if _pond_canvas.is_bite_ready():
		var res: Dictionary = gm.call("cast_and_catch_fish") as Dictionary
		if bool(res.get("ok", false)):
			_last_catch = res
			_show_quick_feed = false
			var fdef: Dictionary = res.get("fish_def", {}) as Dictionary
			_pond_canvas.trigger_reel_celebration(fdef)
			refresh_view()
		else:
			_pond_canvas.reset_to_idle()
			refresh_view()
		return

	if _pond_canvas.is_fishing_active():
		if _pond_canvas.phase != CandyPondCanvas.Phase.REELING:
			CandyTheme.play_sfx("click")
			if sb != null and sb.has_signal("toast_message"):
				sb.emit_signal("toast_message", "小鱼还在试探鱼饵，等金色「!」咬钩环亮起再提竿哦～")
		return

	if int(gm.get("fishing_baits")) <= 0:
		CandyTheme.play_sfx("error")
		if sb != null and sb.has_signal("toast_message"):
			sb.emit_signal("toast_message", "鱼饵用完啦！点击上方「补充鱼饵」立刻免费补满～")
		return
	_pond_canvas.start_cast()
	_update_pond_action_button()


func _on_pond_state_changed(_phase: String, message: String) -> void:
	if _lbl_catch_desc != null and _last_catch.is_empty() and not message.is_empty():
		_lbl_catch_desc.text = message
	_update_pond_action_button()


func _on_refill_baits_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if gm == null:
		return
	var now_b: int = int(gm.call("refill_fishing_baits", true))
	if sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "鱼饵补充好啦！当前拥有 %d 份香甜糖果鱼饵～" % now_b)
	refresh_view()


func _on_unlock_penguin_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null:
		return
	gm.call("unlock_penguin_angler")
	refresh_view()


func _on_catch_place_aquarium_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if gm == null or _last_catch.is_empty():
		return
	var fid: String = str(_last_catch.get("fish_id", ""))
	if bool(gm.call("place_fish_in_aquarium", fid)):
		if sb != null and sb.has_signal("toast_message"):
			sb.emit_signal("toast_message", "已把【%s】放进水晶糖果水族馆！双倍加成立即生效！" % str(_last_catch.get("name", "糖果鱼")))
	refresh_view()


func _on_catch_keep_or_feed_pressed() -> void:
	CandyTheme.play_sfx("click")
	_show_quick_feed = not _show_quick_feed
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if _show_quick_feed and sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "已留存鱼篓！点击下方兔兔即可立即喂食提升好感度～")
	_refresh_catch_banner()


func _on_place_all_fish_pressed() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if gm == null:
		return
	var placed: int = 0
	var fish_inv: Dictionary = gm.get("fish_inventory") as Dictionary
	var keys: Array = fish_inv.keys()
	for fid_v in keys:
		var fid: String = str(fid_v)
		var cnt: int = int(fish_inv.get(fid, 0))
		for _i in range(cnt):
			if not bool(gm.call("place_fish_in_aquarium", fid)):
				break
			placed += 1
	if placed > 0 and sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "已一键放生 %d 条糖果鱼入水晶水族馆！" % placed)
	refresh_view()


func _toggle_watching_bunny(buid: String) -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if gm == null:
		return
	CandyTheme.play_sfx("click")
	var next_list: Array = (gm.get("aquarium_bunnies") as Array).duplicate()
	var fish_cfg: Dictionary = dr.get("fish_config") as Dictionary if dr != null else {}
	var max_b: int = int(fish_cfg.get("aquarium_max_bunnies", 3))
	if next_list.has(buid):
		next_list.erase(buid)
	else:
		if next_list.size() >= max_b:
			if sb != null and sb.has_signal("toast_message"):
				sb.emit_signal("toast_message", "观鱼长椅最多同时坐 %d 只兔兔，先取消一只再换哦～" % max_b)
			return
		next_list.append(buid)
	gm.call("set_aquarium_bunnies", next_list)
	refresh_view()
