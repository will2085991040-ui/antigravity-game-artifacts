class_name CandyTheme
extends RefCounted

## Shared pastel picture-book UI Theme & procedural kawaii vector art helpers
## Inspired by warm storybook palettes: creamy panels (#FFF7EA), pastel mint/pink
## headers (#DCECE5 / #FAD4E2), thick cocoa-brown rounded borders (#6D4C3D),
## white sticker die-cut highlights, and crisp Chinese SystemFont rendering.

const COCOA := Color("#6D4C3D")
const COCOA_DARK := Color("#5C3D2E")
const COCOA_SOFT := Color("#8F6D5C")
const CREAM := Color("#FFF7EA")
const CREAM_ALT := Color("#FBF3E0")
const CREAM_DEEP := Color("#F2E4CC")
const MINT := Color("#DCECE5")
const MINT_DARK := Color("#B8D9CB")
const PINK := Color("#FAD4E2")
const PINK_BRIGHT := Color("#F9B8CE")
const PINK_DEEP := Color("#F28FB0")
const CARAMEL := Color("#D6A577")
const CARAMEL_DEEP := Color("#B88456")
const STAR_YELLOW := Color("#FFE28A")
const STAR_GOLD := Color("#F8C95A")
const LAVENDER := Color("#D8C8F2")
const LAVENDER_DEEP := Color("#A78BD9")
const SKY := Color("#D6ECFA")
const PEACH := Color("#FFE1C6")
const WHITE := Color("#FFFFFF")
const GREEN_MATCH := Color("#5CB874")
const GREEN_SOFT := Color("#D7F2DD")
const RED_WARN := Color("#E86F74")
const RED_SOFT := Color("#FCE0E1")
const SHADOW_WARM := Color(0.36, 0.23, 0.17, 0.22)

static var _cached_theme: Theme = null
static var _cached_font: SystemFont = null
static var _texture_cache: Dictionary = {}


static func get_font() -> Font:
	if _cached_font == null:
		_cached_font = SystemFont.new()
		_cached_font.font_names = PackedStringArray([
			"Microsoft YaHei UI",
			"PingFang SC",
			"Noto Sans CJK SC",
			"Source Han Sans CN",
			"Segoe UI",
			"Segoe UI Emoji",
			"Arial"
		])
		_cached_font.font_weight = 600
		_cached_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_cached_font.hinting = TextServer.HINTING_LIGHT
		_cached_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_cached_font.oversampling = 2.0
	return _cached_font


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()
	var font := get_font()
	t.default_font = font
	t.default_font_size = 18

	# Panel & PanelContainer
	t.set_stylebox("panel", "PanelContainer", make_panel_style(CREAM, COCOA, 3, 20, 4, 12, 10))
	t.set_stylebox("panel", "Panel", make_panel_style(CREAM, COCOA, 3, 20, 4, 0, 0))

	# Label
	t.set_color("font_color", "Label", COCOA_DARK)
	t.set_color("font_shadow_color", "Label", Color(1, 1, 1, 0.55))

	# Button
	t.set_stylebox("normal", "Button", make_button_style(PINK, COCOA, 3, 16, 3.0))
	t.set_stylebox("hover", "Button", make_button_style(PINK.lightened(0.06), COCOA, 3, 16, 3.0))
	t.set_stylebox("pressed", "Button", make_button_style(PINK_BRIGHT, COCOA_DARK, 3, 16, 1.0))
	t.set_stylebox("disabled", "Button", make_button_style(CREAM_DEEP, COCOA_SOFT, 2, 16, 0.0))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", COCOA_DARK)
	t.set_color("font_hover_color", "Button", COCOA_DARK)
	t.set_color("font_pressed_color", "Button", COCOA_DARK)
	t.set_color("font_disabled_color", "Button", COCOA_SOFT)
	t.set_font_size("font_size", "Button", 17)

	# LineEdit
	var le_normal := make_panel_style(WHITE, COCOA, 2, 12, 0, 10, 6)
	var le_focus := make_panel_style(WHITE, PINK_DEEP, 3, 12, 0, 10, 6)
	t.set_stylebox("normal", "LineEdit", le_normal)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", COCOA_DARK)
	t.set_color("font_placeholder_color", "LineEdit", COCOA_SOFT)
	t.set_color("caret_color", "LineEdit", PINK_DEEP)
	t.set_color("selection_color", "LineEdit", PINK)

	# ProgressBar
	var pb_bg := make_panel_style(CREAM_DEEP, COCOA, 2, 10, 0, 2, 2)
	var pb_fill := make_panel_style(PINK_DEEP, COCOA, 0, 8, 0, 0, 0)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", COCOA_DARK)

	# ScrollBars (cozy slim cocoa-caramel pill)
	var sb_scroll := make_panel_style(Color(0.84, 0.74, 0.65, 0.35), Color.TRANSPARENT, 0, 6, 0, 2, 2)
	var sb_grabber := make_panel_style(CARAMEL, COCOA, 2, 6, 0, 2, 2)
	var sb_grabber_hi := make_panel_style(PINK_BRIGHT, COCOA, 2, 6, 0, 2, 2)
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, sb_scroll)
		t.set_stylebox("grabber", sb_type, sb_grabber)
		t.set_stylebox("grabber_highlight", sb_type, sb_grabber_hi)
		t.set_stylebox("grabber_pressed", sb_type, sb_grabber_hi)

	_cached_theme = t
	return _cached_theme


static func make_panel_style(
	bg: Color = CREAM,
	border: Color = COCOA,
	border_w: int = 3,
	radius: int = 20,
	shadow_size: int = 4,
	pad_h: int = 12,
	pad_v: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	if shadow_size > 0:
		sb.shadow_color = SHADOW_WARM
		sb.shadow_size = shadow_size
		sb.shadow_offset = Vector2(0, 3)
	return sb


static func make_button_style(
	bg: Color,
	border: Color = COCOA,
	border_w: int = 3,
	radius: int = 16,
	shadow_offset_y: float = 3.0,
	pad_h: int = 12,
	pad_v: int = 7
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w + (1 if shadow_offset_y >= 2.0 else 0)
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	if shadow_offset_y > 0.0:
		sb.shadow_color = SHADOW_WARM
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, shadow_offset_y)
	return sb


static func make_pill_style(
	bg: Color,
	border: Color = COCOA,
	border_w: int = 2,
	pad_h: int = 10,
	pad_v: int = 4
) -> StyleBoxFlat:
	return make_panel_style(bg, border, border_w, 999, 1, pad_h, pad_v)


static func make_sticker_style(bg: Color, radius: int = 18, pad_h: int = 10, pad_v: int = 8) -> StyleBoxFlat:
	# White sticker outer frame feel using soft inner border & warm shadow
	var sb := make_panel_style(bg, WHITE, 4, radius, 5, pad_h, pad_v)
	sb.shadow_color = Color(0.43, 0.30, 0.24, 0.35)
	return sb


static func style_button(
	btn: Button,
	bg: Color,
	text_color: Color = COCOA_DARK,
	radius: int = 16,
	border_w: int = 3,
	font_size: int = 16
) -> void:
	btn.add_theme_stylebox_override("normal", make_button_style(bg, COCOA, border_w, radius, 3.0))
	btn.add_theme_stylebox_override("hover", make_button_style(bg.lightened(0.08), COCOA, border_w, radius, 3.0))
	btn.add_theme_stylebox_override("pressed", make_button_style(bg.darkened(0.07), COCOA_DARK, border_w, radius, 1.0))
	btn.add_theme_stylebox_override("disabled", make_button_style(CREAM_DEEP, COCOA_SOFT, 2, radius, 0.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", text_color)
	btn.add_theme_color_override("font_pressed_color", text_color)
	btn.add_theme_color_override("font_disabled_color", COCOA_SOFT)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	attach_press_bounce(btn)


static func style_pill_button(
	btn: Button,
	bg: Color,
	active: bool = false,
	font_size: int = 15
) -> void:
	var border_col := COCOA_DARK if active else COCOA
	var bw := 3 if active else 2
	var fill := bg if active else bg.lerp(CREAM, 0.45)
	btn.add_theme_stylebox_override("normal", make_button_style(fill, border_col, bw, 999, 2.0 if active else 1.0, 12, 5))
	btn.add_theme_stylebox_override("hover", make_button_style(fill.lightened(0.06), border_col, bw, 999, 2.0, 12, 5))
	btn.add_theme_stylebox_override("pressed", make_button_style(fill.darkened(0.06), COCOA_DARK, bw, 999, 0.5, 12, 5))
	btn.add_theme_stylebox_override("disabled", make_button_style(CREAM_DEEP, COCOA_SOFT, 2, 999, 0.0, 12, 5))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", COCOA_DARK)
	btn.add_theme_color_override("font_hover_color", COCOA_DARK)
	btn.add_theme_color_override("font_pressed_color", COCOA_DARK)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func attach_press_bounce(btn: BaseButton) -> void:
	if btn.has_meta("_candy_bounce_wired"):
		return
	btn.set_meta("_candy_bounce_wired", true)
	btn.button_down.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.93, 0.93), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	btn.button_up.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.03, 1.03), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.07)
	)


static func make_label(text_str: String, font_size: int = 18, color: Color = COCOA_DARK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func play_sfx(sfx_name: String) -> void:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return
	var root := (loop as SceneTree).root
	var audio := root.get_node_or_null("AudioManager")
	if audio == null:
		return
	if audio.has_method("play_sfx"):
		audio.call("play_sfx", sfx_name)
	elif audio.has_method("play"):
		audio.call("play", sfx_name)
	elif audio.has_method("play_ui_click"):
		audio.call("play_ui_click")


static func load_art_texture(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _texture_cache.has(res_path):
		return _texture_cache[res_path]
	if ResourceLoader.exists(res_path):
		var res := load(res_path)
		if res is Texture2D:
			_texture_cache[res_path] = res
			return res
	_texture_cache[res_path] = null
	return null


static func parse_color(hex_val: Variant, fallback: Color = PINK) -> Color:
	if hex_val is Color:
		return hex_val
	var s: String = str(hex_val).strip_edges()
	if s.is_empty():
		return fallback
	if Color.html_is_valid(s):
		return Color.html(s)
	return fallback


static func format_big(val: Variant) -> String:
	if val == null:
		return "0"
	if val is Object and val.has_method("to_short_string"):
		return str(val.call("to_short_string"))
	if val is Dictionary:
		var m: float = float(val.get("mantissa", 0.0))
		var e: int = int(val.get("exponent", 0))
		if m <= 0.0:
			return "0"
		if e < 3:
			return str(int(round(m * pow(10.0, e))))
		var suffixes := ["", "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m"]
		var tier: int = e / 3
		var rem: int = e % 3
		var scaled: float = m * pow(10.0, rem)
		var suf: String = suffixes[tier] if tier < suffixes.size() else ("e" + str(e))
		return ("%.2f%s" if scaled < 10.0 else ("%.1f%s" if scaled < 100.0 else "%.0f%s")) % [scaled, suf]
	if val is float or val is int:
		var n: float = float(val)
		if n < 1000.0:
			return str(int(round(n)))
		return "%.1fk" % (n / 1000.0)
	return str(val)


static func format_duration(seconds: float) -> String:
	var total: int = maxi(0, int(ceil(seconds)))
	var h: int = total / 3600
	var m: int = (total % 3600) / 60
	var s: int = total % 60
	if h > 0:
		return "%02d:%02d:%02d" % [h, m, s]
	if m > 0:
		return "%02d:%02d" % [m, s]
	return "%ds" % s


static func get_rarity_color(rarity: String) -> Color:
	match rarity.to_upper():
		"UR", "LEGENDARY":
			return Color("#FFB7D5")
		"SSR", "EPIC":
			return STAR_GOLD
		"SR", "RARE":
			return LAVENDER
		"R", "UNCOMMON":
			return SKY
		_:
			return MINT


static func get_rarity_border(rarity: String) -> Color:
	match rarity.to_upper():
		"UR", "LEGENDARY":
			return Color("#D94C8F")
		"SSR", "EPIC":
			return Color("#C98924")
		"SR", "RARE":
			return Color("#7E5CC2")
		"R", "UNCOMMON":
			return Color("#508BB8")
		_:
			return COCOA


static func get_rarity_label(rarity: String) -> String:
	match rarity.to_upper():
		"UR", "LEGENDARY":
			return "UR 传说"
		"SSR", "EPIC":
			return "SSR 典藏"
		"SR", "RARE":
			return "SR 稀有"
		"R", "UNCOMMON":
			return "R 精致"
		_:
			return "N 软萌"


static func get_breed_palette(breed_def: Dictionary) -> Dictionary:
	var fur := parse_color(breed_def.get("fur_color_hex", breed_def.get("color_hex", "#FFF6EC")), Color("#FFF6EC"))
	var ear := parse_color(breed_def.get("ear_inner_hex", breed_def.get("ear_color_hex", breed_def.get("accent_hex", "#F9B8CE"))), PINK_BRIGHT)
	var blush := parse_color(breed_def.get("blush_hex", "#F7A6BE"), Color("#F7A6BE"))
	var raw_ear: String = str(breed_def.get("ear_style", breed_def.get("pattern", "upright"))).to_lower()
	var pattern := "lop" if raw_ear.contains("lop") else "upright"
	return {"fur": fur, "ear": ear, "blush": blush, "pattern": pattern}


# ==============================================================================
# Procedural Hand-Drawn Picture-Book Vector Art Helpers
# ==============================================================================

static func draw_outlined_circle(ci: CanvasItem, pos: Vector2, r: float, fill: Color, stroke: Color = COCOA, stroke_w: float = 2.6) -> void:
	ci.draw_circle(pos, r, fill)
	if stroke_w > 0.0:
		ci.draw_arc(pos, r, 0.0, TAU, 32, stroke, stroke_w, true)


static func draw_ellipse_filled(ci: CanvasItem, center: Vector2, rx: float, ry: float, rot: float, fill: Color, stroke: Color = COCOA, stroke_w: float = 2.4) -> void:
	var segs := 28
	var pts := PackedVector2Array()
	pts.resize(segs)
	var c := cos(rot)
	var s := sin(rot)
	for i in range(segs):
		var a := float(i) / float(segs) * TAU
		var lx := cos(a) * rx
		var ly := sin(a) * ry
		pts[i] = center + Vector2(lx * c - ly * s, lx * s + ly * c)
	ci.draw_colored_polygon(pts, fill)
	if stroke_w > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, stroke, stroke_w, true)


static func draw_star_shape(ci: CanvasItem, center: Vector2, outer_r: float, inner_r: float, points: int, fill: Color, stroke: Color = COCOA, stroke_w: float = 2.2, rot_offset: float = -PI * 0.5) -> void:
	if outer_r < 0.35 or inner_r < 0.15:
		return
	var total := maxi(3, points) * 2
	var pts := PackedVector2Array()
	pts.resize(total)
	for i in range(total):
		var r := outer_r if (i % 2 == 0) else inner_r
		var a := rot_offset + float(i) / float(total) * TAU
		pts[i] = center + Vector2(cos(a) * r, sin(a) * r)
	ci.draw_colored_polygon(pts, fill)
	if stroke_w > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, stroke, stroke_w, true)


static func draw_heart_shape(ci: CanvasItem, center: Vector2, size_f: float, fill: Color, stroke: Color = COCOA, stroke_w: float = 2.2) -> void:
	if size_f < 0.35:
		return
	var segs := 28
	var pts := PackedVector2Array()
	pts.resize(segs)
	var s := size_f / 16.0
	for i in range(segs):
		var t := float(i) / float(segs) * TAU
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts[i] = center + Vector2(x * s, y * s)
	ci.draw_colored_polygon(pts, fill)
	if stroke_w > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, stroke, stroke_w, true)


static func draw_ribbon_bow(ci: CanvasItem, center: Vector2, size_f: float, fill: Color = PINK_DEEP, stroke: Color = COCOA) -> void:
	draw_ellipse_filled(ci, center + Vector2(-size_f * 0.65, 0.0), size_f * 0.68, size_f * 0.44, -0.22, fill, stroke, 2.2)
	draw_ellipse_filled(ci, center + Vector2(size_f * 0.65, 0.0), size_f * 0.68, size_f * 0.44, 0.22, fill, stroke, 2.2)
	draw_outlined_circle(ci, center, size_f * 0.28, fill.lightened(0.12), stroke, 2.2)
	ci.draw_circle(center + Vector2(-size_f * 0.08, -size_f * 0.08), size_f * 0.08, WHITE)


static func draw_strawberry(ci: CanvasItem, center: Vector2, size_f: float) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0.0, size_f * 1.0),
		center + Vector2(-size_f * 0.78, -size_f * 0.15),
		center + Vector2(-size_f * 0.55, -size_f * 0.72),
		center + Vector2(0.0, -size_f * 0.8),
		center + Vector2(size_f * 0.55, -size_f * 0.72),
		center + Vector2(size_f * 0.78, -size_f * 0.15),
	])
	ci.draw_colored_polygon(pts, Color("#F26D85"))
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	ci.draw_polyline(closed, COCOA, 2.4, true)
	# Leaves
	var leaf_col := Color("#78C77D")
	draw_ellipse_filled(ci, center + Vector2(-size_f * 0.32, -size_f * 0.72), size_f * 0.35, size_f * 0.18, -0.35, leaf_col, COCOA, 1.8)
	draw_ellipse_filled(ci, center + Vector2(size_f * 0.32, -size_f * 0.72), size_f * 0.35, size_f * 0.18, 0.35, leaf_col, COCOA, 1.8)
	# Seeds
	for p in [Vector2(-0.28, -0.15), Vector2(0.28, -0.15), Vector2(0.0, 0.25), Vector2(-0.18, 0.52), Vector2(0.2, 0.52)]:
		ci.draw_circle(center + p * size_f, maxf(1.5, size_f * 0.07), STAR_YELLOW)


static func draw_cloud_icon(ci: CanvasItem, center: Vector2, size_f: float, fill: Color = WHITE) -> void:
	var s := size_f
	ci.draw_circle(center + Vector2(-s * 0.55, s * 0.15), s * 0.44, fill)
	ci.draw_circle(center + Vector2(0.0, -s * 0.12), s * 0.55, fill)
	ci.draw_circle(center + Vector2(s * 0.58, s * 0.14), s * 0.42, fill)
	ci.draw_rect(Rect2(center + Vector2(-s * 0.55, 0.0), Vector2(s * 1.13, s * 0.56)), fill)
	ci.draw_arc(center + Vector2(-s * 0.55, s * 0.15), s * 0.44, PI * 0.5, PI * 1.65, 16, COCOA, 2.2, true)
	ci.draw_arc(center + Vector2(0.0, -s * 0.12), s * 0.55, PI * 1.05, PI * 1.95, 16, COCOA, 2.2, true)
	ci.draw_arc(center + Vector2(s * 0.58, s * 0.14), s * 0.42, -PI * 0.4, PI * 0.5, 16, COCOA, 2.2, true)
	ci.draw_line(center + Vector2(-s * 0.55, s * 0.58), center + Vector2(s * 0.58, s * 0.58), COCOA, 2.2, true)


static func draw_candy_icon(ci: CanvasItem, center: Vector2, radius: float, master_line: String, color: Color, with_sticker: bool = true) -> void:
	var r := radius
	if with_sticker:
		ci.draw_circle(center + Vector2(0, 2.0), r * 1.24, SHADOW_WARM)
		ci.draw_circle(center, r * 1.22, WHITE)

	match master_line:
		"gummy":
			# Cute pastel jelly bear/pudding gummy
			var base := color
			draw_outlined_circle(ci, center + Vector2(-r * 0.52, -r * 0.52), r * 0.32, base, COCOA, 2.2)
			draw_outlined_circle(ci, center + Vector2(r * 0.52, -r * 0.52), r * 0.32, base, COCOA, 2.2)
			draw_ellipse_filled(ci, center + Vector2(0, r * 0.08), r * 0.78, r * 0.72, 0.0, base, COCOA, 2.4)
			ci.draw_circle(center + Vector2(-r * 0.25, -r * 0.18), r * 0.18, Color(1, 1, 1, 0.65))
			ci.draw_circle(center + Vector2(-r * 0.22, r * 0.06), r * 0.08, COCOA_DARK)
			ci.draw_circle(center + Vector2(r * 0.22, r * 0.06), r * 0.08, COCOA_DARK)
			ci.draw_arc(center + Vector2(0, r * 0.18), r * 0.14, 0.15, PI - 0.15, 10, COCOA_DARK, 1.8, true)
		"chocolate":
			# Handcrafted heart-truffle bonbon with cream drizzle
			var choco := color.lerp(Color("#6E4332"), 0.25)
			draw_heart_shape(ci, center + Vector2(0, r * 0.08), r * 0.92, choco, COCOA_DARK, 2.4)
			ci.draw_line(center + Vector2(-r * 0.42, -r * 0.2), center + Vector2(r * 0.36, -r * 0.05), CREAM, 2.5, true)
			ci.draw_line(center + Vector2(-r * 0.34, r * 0.15), center + Vector2(r * 0.28, r * 0.28), PINK, 2.2, true)
			ci.draw_circle(center + Vector2(-r * 0.26, -r * 0.32), r * 0.12, Color(1, 1, 1, 0.5))
		_:
			# Wrapped swirl hard candy bonbon
			var left_w := PackedVector2Array([
				center + Vector2(-r * 0.62, 0),
				center + Vector2(-r * 1.08, -r * 0.44),
				center + Vector2(-r * 0.98, r * 0.44),
			])
			var right_w := PackedVector2Array([
				center + Vector2(r * 0.62, 0),
				center + Vector2(r * 1.08, -r * 0.44),
				center + Vector2(r * 0.98, r * 0.44),
			])
			ci.draw_colored_polygon(left_w, color.lightened(0.18))
			ci.draw_colored_polygon(right_w, color.lightened(0.18))
			var lw_c := PackedVector2Array(left_w); lw_c.append(left_w[0])
			var rw_c := PackedVector2Array(right_w); rw_c.append(right_w[0])
			ci.draw_polyline(lw_c, COCOA, 2.1, true)
			ci.draw_polyline(rw_c, COCOA, 2.1, true)
			draw_outlined_circle(ci, center, r * 0.68, color, COCOA, 2.5)
			ci.draw_arc(center, r * 0.38, -0.8, 2.1, 16, WHITE, 2.6, true)
			ci.draw_circle(center + Vector2(-r * 0.22, -r * 0.24), r * 0.13, Color(1, 1, 1, 0.85))


static func draw_cute_bunny(
	ci: CanvasItem,
	center: Vector2,
	scale_f: float,
	fur_color: Color = Color("#FFF7EE"),
	ear_inner: Color = PINK_BRIGHT,
	blush_color: Color = Color("#F9A6C0"),
	expression: String = "happy",
	outfit_color: Color = Color.TRANSPARENT,
	bounce_t: float = 0.0,
	with_sticker_outline: bool = false,
	ear_style: String = "upright"
) -> void:
	var s := scale_f
	var bob_y := sin(bounce_t * 3.5) * 3.0 * s
	var base := center + Vector2(0, bob_y)
	var stroke_w := maxf(1.8, 2.8 * s)

	# Ground shadow
	draw_ellipse_filled(ci, center + Vector2(0, 34.0 * s), 26.0 * s, 8.0 * s, 0.0, SHADOW_WARM, Color.TRANSPARENT, 0.0)

	# Optional white sticker die-cut halo
	if with_sticker_outline:
		var halo := WHITE
		draw_ellipse_filled(ci, base + Vector2(0, 12.0 * s), 29.0 * s, 26.0 * s, 0.0, halo, Color.TRANSPARENT, 0.0)
		draw_ellipse_filled(ci, base + Vector2(0, -10.0 * s), 31.0 * s, 27.0 * s, 0.0, halo, Color.TRANSPARENT, 0.0)
		if ear_style == "lop":
			draw_ellipse_filled(ci, base + Vector2(-28.0 * s, -4.0 * s), 13.0 * s, 23.0 * s, 0.25, halo, Color.TRANSPARENT, 0.0)
			draw_ellipse_filled(ci, base + Vector2(28.0 * s, -4.0 * s), 13.0 * s, 23.0 * s, -0.25, halo, Color.TRANSPARENT, 0.0)
		else:
			draw_ellipse_filled(ci, base + Vector2(-13.0 * s, -39.0 * s), 12.0 * s, 24.0 * s, -0.14, halo, Color.TRANSPARENT, 0.0)
			draw_ellipse_filled(ci, base + Vector2(13.0 * s, -39.0 * s), 12.0 * s, 24.0 * s, 0.14, halo, Color.TRANSPARENT, 0.0)

	# Fluffy round tail peeking on side
	draw_outlined_circle(ci, base + Vector2(21.0 * s, 18.0 * s), 8.5 * s, fur_color.lightened(0.06), COCOA, stroke_w)

	# Upright ears behind head
	var ear_wiggle := sin(bounce_t * 2.5) * 0.06
	if ear_style != "lop":
		draw_ellipse_filled(ci, base + Vector2(-12.0 * s, -38.0 * s), 9.0 * s, 20.0 * s, -0.14 + ear_wiggle, fur_color, COCOA, stroke_w)
		draw_ellipse_filled(ci, base + Vector2(-12.0 * s, -36.0 * s), 4.6 * s, 13.0 * s, -0.14 + ear_wiggle, ear_inner, Color.TRANSPARENT, 0.0)
		draw_ellipse_filled(ci, base + Vector2(12.0 * s, -38.0 * s), 9.0 * s, 20.0 * s, 0.14 - ear_wiggle, fur_color, COCOA, stroke_w)
		draw_ellipse_filled(ci, base + Vector2(12.0 * s, -36.0 * s), 4.6 * s, 13.0 * s, 0.14 - ear_wiggle, ear_inner, Color.TRANSPARENT, 0.0)

	# Chubby body
	draw_ellipse_filled(ci, base + Vector2(0, 14.0 * s), 23.0 * s, 20.0 * s, 0.0, fur_color, COCOA, stroke_w)
	# Optional cute pastel apron / dress
	if outfit_color.a > 0.05:
		draw_ellipse_filled(ci, base + Vector2(0, 17.0 * s), 19.0 * s, 14.0 * s, 0.0, outfit_color, COCOA, stroke_w * 0.85)
		draw_ribbon_bow(ci, base + Vector2(0, 7.0 * s), 6.5 * s, PINK_DEEP, COCOA)
	else:
		# Cozy cream belly patch
		draw_ellipse_filled(ci, base + Vector2(0, 16.0 * s), 13.0 * s, 11.0 * s, 0.0, fur_color.lightened(0.12), Color.TRANSPARENT, 0.0)

	# Little paws
	draw_ellipse_filled(ci, base + Vector2(-14.0 * s, 13.0 * s), 6.5 * s, 5.2 * s, 0.3, fur_color, COCOA, stroke_w * 0.85)
	draw_ellipse_filled(ci, base + Vector2(14.0 * s, 13.0 * s), 6.5 * s, 5.2 * s, -0.3, fur_color, COCOA, stroke_w * 0.85)
	# Little feet
	draw_ellipse_filled(ci, base + Vector2(-10.0 * s, 31.0 * s), 8.0 * s, 5.0 * s, 0.0, fur_color, COCOA, stroke_w * 0.85)
	draw_ellipse_filled(ci, base + Vector2(10.0 * s, 31.0 * s), 8.0 * s, 5.0 * s, 0.0, fur_color, COCOA, stroke_w * 0.85)

	# Round chubby head
	draw_ellipse_filled(ci, base + Vector2(0, -10.0 * s), 26.0 * s, 22.0 * s, 0.0, fur_color, COCOA, stroke_w)

	# Lop ears on sides of head
	if ear_style == "lop":
		draw_ellipse_filled(ci, base + Vector2(-24.0 * s, -4.0 * s), 9.0 * s, 19.0 * s, 0.24 + ear_wiggle, fur_color, COCOA, stroke_w)
		draw_ellipse_filled(ci, base + Vector2(-24.0 * s, -2.0 * s), 4.5 * s, 11.0 * s, 0.24 + ear_wiggle, ear_inner, Color.TRANSPARENT, 0.0)
		draw_ellipse_filled(ci, base + Vector2(24.0 * s, -4.0 * s), 9.0 * s, 19.0 * s, -0.24 - ear_wiggle, fur_color, COCOA, stroke_w)
		draw_ellipse_filled(ci, base + Vector2(24.0 * s, -2.0 * s), 4.5 * s, 11.0 * s, -0.24 - ear_wiggle, ear_inner, Color.TRANSPARENT, 0.0)

	# Rosy cheeks
	draw_ellipse_filled(ci, base + Vector2(-15.0 * s, -5.0 * s), 5.6 * s, 3.6 * s, 0.0, Color(blush_color.r, blush_color.g, blush_color.b, 0.65), Color.TRANSPARENT, 0.0)
	draw_ellipse_filled(ci, base + Vector2(15.0 * s, -5.0 * s), 5.6 * s, 3.6 * s, 0.0, Color(blush_color.r, blush_color.g, blush_color.b, 0.65), Color.TRANSPARENT, 0.0)

	# Eyes based on expression
	var eye_l := base + Vector2(-9.5 * s, -11.0 * s)
	var eye_r := base + Vector2(9.5 * s, -11.0 * s)
	match expression:
		"wink":
			ci.draw_circle(eye_l, 3.6 * s, COCOA_DARK)
			ci.draw_circle(eye_l + Vector2(-1.2 * s, -1.2 * s), 1.3 * s, WHITE)
			ci.draw_arc(eye_r + Vector2(0, 1.0 * s), 4.2 * s, PI + 0.35, TAU - 0.35, 10, COCOA_DARK, maxf(1.8, 2.4 * s), true)
		"sparkle":
			ci.draw_circle(eye_l, 4.2 * s, COCOA_DARK)
			ci.draw_circle(eye_r, 4.2 * s, COCOA_DARK)
			draw_star_shape(ci, eye_l + Vector2(-0.8 * s, -1.0 * s), 2.5 * s, 1.0 * s, 4, STAR_YELLOW, Color.TRANSPARENT, 0.0)
			draw_star_shape(ci, eye_r + Vector2(-0.8 * s, -1.0 * s), 2.5 * s, 1.0 * s, 4, STAR_YELLOW, Color.TRANSPARENT, 0.0)
		"smile":
			ci.draw_arc(eye_l + Vector2(0, 1.5 * s), 4.2 * s, PI + 0.3, TAU - 0.3, 10, COCOA_DARK, maxf(1.8, 2.4 * s), true)
			ci.draw_arc(eye_r + Vector2(0, 1.5 * s), 4.2 * s, PI + 0.3, TAU - 0.3, 10, COCOA_DARK, maxf(1.8, 2.4 * s), true)
		"dizzy":
			var d := 3.5 * s
			ci.draw_line(eye_l + Vector2(-d, -d), eye_l + Vector2(d, d), COCOA_DARK, maxf(1.8, 2.2 * s), true)
			ci.draw_line(eye_l + Vector2(d, -d), eye_l + Vector2(-d, d), COCOA_DARK, maxf(1.8, 2.2 * s), true)
			ci.draw_line(eye_r + Vector2(-d, -d), eye_r + Vector2(d, d), COCOA_DARK, maxf(1.8, 2.2 * s), true)
			ci.draw_line(eye_r + Vector2(d, -d), eye_r + Vector2(-d, d), COCOA_DARK, maxf(1.8, 2.2 * s), true)
		"candy":
			ci.draw_circle(eye_l, 3.8 * s, COCOA_DARK)
			ci.draw_circle(eye_r, 3.8 * s, COCOA_DARK)
			ci.draw_circle(eye_l + Vector2(-1.2 * s, -1.2 * s), 1.4 * s, WHITE)
			ci.draw_circle(eye_r + Vector2(-1.2 * s, -1.2 * s), 1.4 * s, WHITE)
			draw_candy_icon(ci, base + Vector2(12.0 * s, 12.0 * s), 8.5 * s, "hard_candy", PINK_DEEP, false)
		_:
			ci.draw_circle(eye_l, 3.7 * s, COCOA_DARK)
			ci.draw_circle(eye_r, 3.7 * s, COCOA_DARK)
			ci.draw_circle(eye_l + Vector2(-1.2 * s, -1.2 * s), 1.4 * s, WHITE)
			ci.draw_circle(eye_r + Vector2(-1.2 * s, -1.2 * s), 1.4 * s, WHITE)

	# Cute nose & w-mouth
	var nose := base + Vector2(0, -6.5 * s)
	ci.draw_circle(nose, 2.2 * s, PINK_DEEP)
	if expression == "dizzy":
		ci.draw_arc(nose + Vector2(0, 4.5 * s), 3.4 * s, PI + 0.3, TAU - 0.3, 10, COCOA_DARK, maxf(1.6, 2.0 * s), true)
	else:
		ci.draw_arc(nose + Vector2(-2.8 * s, 2.4 * s), 2.8 * s, 0.15, PI - 0.1, 8, COCOA_DARK, maxf(1.5, 2.0 * s), true)
		ci.draw_arc(nose + Vector2(2.8 * s, 2.4 * s), 2.8 * s, 0.1, PI - 0.15, 8, COCOA_DARK, maxf(1.5, 2.0 * s), true)

	# Cute ear ribbon accessory for extra charm
	draw_ribbon_bow(ci, base + Vector2(-15.0 * s, -24.0 * s), 5.0 * s, PINK_DEEP, COCOA)
