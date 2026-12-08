class_name CandyDraw
extends RefCounted
## Shared hand-drawn picture-book vector helpers, palette constants,
## die-cut sticker styling, and Google Flow PNG hot-swap loader.

# --- Signature Pastel Picture-Book Palette ---
const OUTLINE := Color("#6D4C3D")
const OUTLINE_DARK := Color("#5C3D2E")
const CREAM := Color("#FFF5E4")
const CREAM_ALT := Color("#FBF3E0")
const MINT_LIGHT := Color("#DCECE5")
const MINT_STRIPE := Color("#CFE3DA")
const PINK_SOFT := Color("#F9B8CE")
const PINK_DEEP := Color("#F28FB0")
const WOOD_LIGHT := Color("#D6A577")
const WOOD_DARK := Color("#B88456")
const STAR_YELLOW := Color("#FFE28A")
const STAR_GOLD := Color("#F8C95A")
const LAVENDER := Color("#D8C8F2")
const LAVENDER_DEEP := Color("#A78BD9")
const STICKER_WHITE := Color("#FFFFFF")
const SHADOW_WARM := Color(0.36, 0.23, 0.17, 0.22)
const CHEEK_BLUSH := Color(0.98, 0.60, 0.68, 0.68)

static var _texture_cache: Dictionary = {}
static var _missing_paths: Dictionary = {}


# --- Safe Autoload Access & Audio ---
static func get_singleton(autoload_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(autoload_name)


static func play_sfx(sfx_name: String) -> void:
	var audio := get_singleton("AudioManager")
	if audio == null:
		return
	var mapped := sfx_name
	match sfx_name:
		"bunny_squeak", "candy_pop":
			mapped = "pop"
		"camera_shutter":
			mapped = "shutter"
		"upgrade_chime", "build_success":
			mapped = "upgrade"
		"fairy_chime":
			mapped = "event"
		"door_open", "ui_pop":
			mapped = "click"
		"floor_unlock":
			mapped = "unlock"
		"coin_clink":
			mapped = "coin"
		"reward_sparkle":
			mapped = "sparkle"
		"ui_error":
			mapped = "error"
	if audio.has_method("play_sfx"):
		audio.call("play_sfx", mapped)
	elif audio.has_method("play"):
		audio.call("play", mapped)
	elif audio.has_method("play_sound"):
		audio.call("play_sound", mapped)


static func parse_hex(hex_str: Variant, fallback: Color) -> Color:
	if hex_str is Color:
		return hex_str
	if hex_str is String and not hex_str.is_empty():
		var cleaned := (hex_str as String).strip_edges()
		if Color.html_is_valid(cleaned):
			return Color.html(cleaned)
	return fallback


static func format_amount(val: Variant) -> String:
	if val == null:
		return "0"
	if val is Object and val.has_method("to_short_string"):
		return str(val.call("to_short_string"))
	if val is float or val is int:
		var n := float(val)
		if n >= 1000000.0:
			return "%.2fM" % (n / 1000000.0)
		if n >= 1000.0:
			return "%.1fK" % (n / 1000.0)
		return str(int(round(n)))
	return str(val)


# --- Optional Google Flow PNG Override Loader ---
static func try_load_art(rel_path: String) -> Texture2D:
	if rel_path.is_empty():
		return null
	var full_path := rel_path if rel_path.begins_with("res://") else "res://assets/art/" + rel_path
	if _texture_cache.has(full_path):
		return _texture_cache[full_path]
	if _missing_paths.has(full_path):
		return null

	var tex: Texture2D = null
	if ResourceLoader.exists(full_path):
		var loaded: Resource = ResourceLoader.load(full_path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	elif FileAccess.file_exists(full_path):
		var img := Image.new()
		var abs_path := ProjectSettings.globalize_path(full_path)
		if img.load(abs_path) == OK:
			tex = ImageTexture.create_from_image(img)

	if tex != null:
		_texture_cache[full_path] = tex
		return tex
	_missing_paths[full_path] = true
	return null


static func clear_art_cache() -> void:
	_texture_cache.clear()
	_missing_paths.clear()


static func draw_art_override(
	canvas: CanvasItem,
	rel_path: String,
	dest_rect: Rect2,
	modulate: Color = Color.WHITE,
	with_sticker_halo: bool = false,
	align_bottom: bool = true
) -> bool:
	var tex := try_load_art(rel_path)
	if tex == null:
		return false

	var tex_size := tex.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return false

	var fit_scale := minf(dest_rect.size.x / tex_size.x, dest_rect.size.y / tex_size.y)
	var draw_size := tex_size * fit_scale
	var pos_x := dest_rect.position.x + (dest_rect.size.x - draw_size.x) * 0.5
	var pos_y := (
		dest_rect.position.y + dest_rect.size.y - draw_size.y
		if align_bottom
		else dest_rect.position.y + (dest_rect.size.y - draw_size.y) * 0.5
	)
	var draw_rect := Rect2(Vector2(pos_x, pos_y), draw_size)

	if with_sticker_halo:
		var shadow_center := Vector2(draw_rect.get_center().x, draw_rect.end.y - 2.0)
		draw_soft_shadow(canvas, shadow_center, Vector2(draw_size.x * 0.36, 7.5), 0.24)
		var offsets := [
			Vector2(-3.0, 0.0), Vector2(3.0, 0.0), Vector2(0.0, -3.0), Vector2(0.0, 3.0),
			Vector2(-2.2, -2.2), Vector2(2.2, -2.2), Vector2(-2.2, 2.2), Vector2(2.2, 2.2)
		]
		for off in offsets:
			canvas.draw_texture_rect(tex, Rect2(draw_rect.position + off, draw_rect.size), false, Color(1, 1, 1, 0.92))

	canvas.draw_texture_rect(tex, draw_rect, false, modulate)
	return true


# --- Convex Shape Builders ---
static func make_rounded_rect_points(rect: Rect2, radius: float, corner_segs: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var w := maxf(rect.size.x, 1.0)
	var h := maxf(rect.size.y, 1.0)
	var r := clampf(radius, 0.0, minf(w, h) * 0.48)
	if r < 1.0:
		pts.append(rect.position)
		pts.append(Vector2(rect.end.x, rect.position.y))
		pts.append(rect.end)
		pts.append(Vector2(rect.position.x, rect.end.y))
		return pts

	var corners := [
		[Vector2(rect.end.x - r, rect.position.y + r), -PI * 0.5, 0.0],
		[Vector2(rect.end.x - r, rect.end.y - r), 0.0, PI * 0.5],
		[Vector2(rect.position.x + r, rect.end.y - r), PI * 0.5, PI],
		[Vector2(rect.position.x + r, rect.position.y + r), PI, PI * 1.5],
	]
	for corner in corners:
		var c: Vector2 = corner[0]
		var a0: float = corner[1]
		var a1: float = corner[2]
		for i in range(corner_segs + 1):
			var t := float(i) / float(corner_segs)
			var ang := lerpf(a0, a1, t)
			var p := c + Vector2(cos(ang), sin(ang)) * r
			if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(p) > 0.25:
				pts.append(p)
	if pts.size() > 2 and pts[0].distance_squared_to(pts[pts.size() - 1]) <= 0.25:
		pts.remove_at(pts.size() - 1)
	return pts


static func make_ellipse_points(
	center: Vector2,
	radii: Vector2,
	segments: int = 22,
	angle_offset: float = 0.0
) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := cos(angle_offset)
	var sn := sin(angle_offset)
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		var lx := cos(a) * radii.x
		var ly := sin(a) * radii.y
		pts.append(center + Vector2(lx * cs - ly * sn, lx * sn + ly * cs))
	return pts


static func make_arch_points(rect: Rect2, arch_segs: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var arch_r := minf(rect.size.x * 0.5, rect.size.y * 0.55)
	var center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + arch_r)
	pts.append(Vector2(rect.position.x, rect.end.y))
	for i in range(arch_segs + 1):
		var t := float(i) / float(arch_segs)
		var ang := lerpf(PI, 0.0, t)
		var p := Vector2(center.x + cos(ang) * (rect.size.x * 0.5), center.y - sin(ang) * arch_r)
		if pts[pts.size() - 1].distance_squared_to(p) > 0.25:
			pts.append(p)
	var br := Vector2(rect.end.x, rect.end.y)
	if pts[pts.size() - 1].distance_squared_to(br) > 0.25:
		pts.append(br)
	return pts


static func _close_loop(pts: PackedVector2Array) -> PackedVector2Array:
	var closed := PackedVector2Array(pts)
	if closed.size() >= 2:
		closed.append(closed[0])
	return closed


# --- Hand-Drawn Vector Primitives ---
static func draw_soft_shadow(canvas: CanvasItem, center: Vector2, radii: Vector2, alpha: float = 0.22) -> void:
	var pts := make_ellipse_points(center, radii, 18)
	canvas.draw_colored_polygon(pts, Color(0.35, 0.22, 0.16, alpha))


static func draw_rounded_rect(
	canvas: CanvasItem,
	rect: Rect2,
	fill: Color,
	radius: float = 12.0,
	outline_color: Color = OUTLINE,
	outline_width: float = 3.2,
	shadow_offset: Vector2 = Vector2.ZERO
) -> void:
	if shadow_offset != Vector2.ZERO:
		var s_pts := make_rounded_rect_points(Rect2(rect.position + shadow_offset, rect.size), radius)
		canvas.draw_colored_polygon(s_pts, SHADOW_WARM)
	var pts := make_rounded_rect_points(rect, radius)
	if pts.size() >= 3:
		canvas.draw_colored_polygon(pts, fill)
		if outline_width > 0.0 and outline_color.a > 0.001:
			canvas.draw_polyline(_close_loop(pts), outline_color, outline_width, true)


static func draw_sticker_rounded_rect(
	canvas: CanvasItem,
	rect: Rect2,
	fill: Color,
	radius: float = 14.0,
	sticker_pad: float = 4.0,
	outline_width: float = 3.0
) -> void:
	var outer := rect.grow(sticker_pad)
	var sh_pts := make_rounded_rect_points(Rect2(outer.position + Vector2(0.0, 3.0), outer.size), radius + sticker_pad * 0.7)
	canvas.draw_colored_polygon(sh_pts, SHADOW_WARM)
	var w_pts := make_rounded_rect_points(outer, radius + sticker_pad * 0.7)
	canvas.draw_colored_polygon(w_pts, STICKER_WHITE)
	draw_rounded_rect(canvas, rect, fill, radius, OUTLINE, outline_width)


static func draw_ellipse_outlined(
	canvas: CanvasItem,
	center: Vector2,
	radii: Vector2,
	fill: Color,
	outline_color: Color = OUTLINE,
	outline_width: float = 3.0,
	angle: float = 0.0,
	segments: int = 22
) -> void:
	var pts := make_ellipse_points(center, radii, segments, angle)
	canvas.draw_colored_polygon(pts, fill)
	if outline_width > 0.0 and outline_color.a > 0.001:
		canvas.draw_polyline(_close_loop(pts), outline_color, outline_width, true)


static func draw_circle_outlined(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	fill: Color,
	outline_color: Color = OUTLINE,
	outline_width: float = 3.0
) -> void:
	canvas.draw_circle(center, radius, fill)
	if outline_width > 0.0 and outline_color.a > 0.001:
		canvas.draw_arc(center, radius, 0.0, TAU, 28, outline_color, outline_width, true)


static func draw_arch_outlined(
	canvas: CanvasItem,
	rect: Rect2,
	fill: Color,
	outline_color: Color = OUTLINE,
	outline_width: float = 3.2
) -> void:
	var pts := make_arch_points(rect)
	canvas.draw_colored_polygon(pts, fill)
	if outline_width > 0.0 and outline_color.a > 0.001:
		canvas.draw_polyline(_close_loop(pts), outline_color, outline_width, true)


static func draw_pastel_stripes(
	canvas: CanvasItem,
	rect: Rect2,
	base_color: Color,
	stripe_color: Color,
	stripe_width: float = 36.0
) -> void:
	canvas.draw_rect(rect, base_color, true)
	var x := rect.position.x
	var idx := 0
	while x < rect.end.x:
		var w := minf(stripe_width, rect.end.x - x)
		if idx % 2 == 1:
			canvas.draw_rect(Rect2(x, rect.position.y, w, rect.size.y), stripe_color, true)
		x += stripe_width
		idx += 1


static func draw_glossy_highlight(
	canvas: CanvasItem,
	center: Vector2,
	size: Vector2,
	angle: float = -0.45,
	alpha: float = 0.68
) -> void:
	var pts := make_ellipse_points(center, size, 14, angle)
	canvas.draw_colored_polygon(pts, Color(1.0, 1.0, 1.0, alpha))
	var dot_offset := Vector2(size.x * 1.15, size.y * 0.9).rotated(angle)
	canvas.draw_circle(center + dot_offset, maxf(1.8, minf(size.x, size.y) * 0.42), Color(1.0, 1.0, 1.0, alpha * 0.9))


static func draw_star(
	canvas: CanvasItem,
	center: Vector2,
	outer_r: float,
	inner_r: float,
	fill: Color,
	outline_color: Color = OUTLINE,
	outline_width: float = 2.4,
	rotation: float = -PI * 0.5
) -> void:
	var verts := PackedVector2Array()
	for i in range(10):
		var r := outer_r if (i % 2 == 0) else inner_r
		var a := rotation + TAU * float(i) / 10.0
		verts.append(center + Vector2(cos(a), sin(a)) * r)
	# Triangle fan from center avoids any concave triangulation warnings
	for i in range(10):
		var next_i := (i + 1) % 10
		var tri := PackedVector2Array([center, verts[i], verts[next_i]])
		canvas.draw_colored_polygon(tri, fill)
	if outline_width > 0.0 and outline_color.a > 0.001:
		canvas.draw_polyline(_close_loop(verts), outline_color, outline_width, true)


static func draw_sparkle(canvas: CanvasItem, center: Vector2, radius: float, color: Color = Color(1.0, 0.97, 0.80, 0.95)) -> void:
	var thin := radius * 0.26
	var h_poly := PackedVector2Array([
		center + Vector2(-radius, 0.0),
		center + Vector2(0.0, -thin),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, thin),
	])
	var v_poly := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(thin, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-thin, 0.0),
	])
	canvas.draw_colored_polygon(h_poly, color)
	canvas.draw_colored_polygon(v_poly, color)


static func draw_heart(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill: Color,
	outline_color: Color = OUTLINE,
	outline_width: float = 2.0
) -> void:
	var r := size * 0.34
	var left_c := center + Vector2(-r * 0.82, -r * 0.35)
	var right_c := center + Vector2(r * 0.82, -r * 0.35)
	var tip := center + Vector2(0.0, size * 0.56)
	if outline_width > 0.0 and outline_color.a > 0.001:
		var ow := outline_width
		canvas.draw_circle(left_c, r + ow, outline_color)
		canvas.draw_circle(right_c, r + ow, outline_color)
		var out_tri := PackedVector2Array([
			left_c + Vector2(-r * 0.95 - ow * 0.7, r * 0.35),
			right_c + Vector2(r * 0.95 + ow * 0.7, r * 0.35),
			tip + Vector2(0.0, ow * 1.2),
		])
		canvas.draw_colored_polygon(out_tri, outline_color)
	canvas.draw_circle(left_c, r, fill)
	canvas.draw_circle(right_c, r, fill)
	var tri := PackedVector2Array([
		left_c + Vector2(-r * 0.92, r * 0.32),
		right_c + Vector2(r * 0.92, r * 0.32),
		tip,
	])
	canvas.draw_colored_polygon(tri, fill)
	canvas.draw_circle(left_c + Vector2(-r * 0.25, -r * 0.25), r * 0.24, Color(1, 1, 1, 0.55))


static func draw_ribbon_bow(
	canvas: CanvasItem,
	center: Vector2,
	scale_f: float,
	color: Color,
	outline_width: float = 2.4
) -> void:
	var s := scale_f
	# Little tails
	var tail_l := PackedVector2Array([
		center + Vector2(-2.0 * s, 2.0 * s),
		center + Vector2(-10.0 * s, 12.0 * s),
		center + Vector2(-4.0 * s, 11.0 * s),
	])
	var tail_r := PackedVector2Array([
		center + Vector2(2.0 * s, 2.0 * s),
		center + Vector2(4.0 * s, 11.0 * s),
		center + Vector2(10.0 * s, 12.0 * s),
	])
	canvas.draw_colored_polygon(tail_l, color.darkened(0.08))
	canvas.draw_colored_polygon(tail_r, color.darkened(0.08))
	canvas.draw_polyline(_close_loop(tail_l), OUTLINE, outline_width * 0.85, true)
	canvas.draw_polyline(_close_loop(tail_r), OUTLINE, outline_width * 0.85, true)
	# Puffy left & right loops
	draw_ellipse_outlined(canvas, center + Vector2(-9.5 * s, -1.0 * s), Vector2(8.5 * s, 6.2 * s), color, OUTLINE, outline_width, -0.22, 16)
	draw_ellipse_outlined(canvas, center + Vector2(9.5 * s, -1.0 * s), Vector2(8.5 * s, 6.2 * s), color, OUTLINE, outline_width, 0.22, 16)
	# Center knot
	draw_circle_outlined(canvas, center, 4.4 * s, color.lightened(0.1), OUTLINE, outline_width)


static func draw_wrapped_candy(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	candy_color: Color,
	stripe_color: Color = Color.WHITE,
	angle: float = -0.32,
	with_sticker: bool = false
) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var perp := Vector2(-dir.y, dir.x)
	var wing_len := radius * 1.45
	var wing_half := radius * 0.68

	var left_wing := PackedVector2Array([
		center - dir * (radius * 0.65),
		center - dir * wing_len - perp * wing_half,
		center - dir * wing_len + perp * wing_half,
	])
	var right_wing := PackedVector2Array([
		center + dir * (radius * 0.65),
		center + dir * wing_len - perp * wing_half,
		center + dir * wing_len + perp * wing_half,
	])

	if with_sticker:
		var sw := 4.5
		canvas.draw_circle(center, radius + sw, STICKER_WHITE)
		canvas.draw_circle(center - dir * (wing_len * 0.85), wing_half + 2.0, STICKER_WHITE)
		canvas.draw_circle(center + dir * (wing_len * 0.85), wing_half + 2.0, STICKER_WHITE)

	canvas.draw_colored_polygon(left_wing, candy_color.lightened(0.22))
	canvas.draw_polyline(_close_loop(left_wing), OUTLINE, 2.4, true)
	canvas.draw_colored_polygon(right_wing, candy_color.lightened(0.22))
	canvas.draw_polyline(_close_loop(right_wing), OUTLINE, 2.4, true)

	draw_circle_outlined(canvas, center, radius, candy_color, OUTLINE, 2.8)
	# Cute diagonal cream stripe across candy body
	canvas.draw_line(
		center - perp * (radius * 0.65) - dir * (radius * 0.2),
		center + perp * (radius * 0.65) + dir * (radius * 0.2),
		stripe_color,
		radius * 0.34,
		true
	)
	draw_glossy_highlight(canvas, center + Vector2(-radius * 0.28, -radius * 0.3), Vector2(radius * 0.28, radius * 0.16), -0.5, 0.78)


static func draw_cloud_puff(
	canvas: CanvasItem,
	center: Vector2,
	width: float,
	height: float,
	fill: Color = Color.WHITE,
	outline_color: Color = OUTLINE,
	outline_width: float = 3.0
) -> void:
	var lobes := [
		[Vector2(-width * 0.30, height * 0.08), height * 0.42],
		[Vector2(-width * 0.12, -height * 0.10), height * 0.50],
		[Vector2(width * 0.12, -height * 0.08), height * 0.48],
		[Vector2(width * 0.30, height * 0.09), height * 0.40],
		[Vector2(0.0, height * 0.14), height * 0.40],
	]
	if outline_width > 0.0 and outline_color.a > 0.001:
		for lobe in lobes:
			canvas.draw_circle(center + lobe[0], lobe[1] + outline_width, outline_color)
	for lobe in lobes:
		canvas.draw_circle(center + lobe[0], lobe[1], fill)


static func draw_hanging_ornament(
	canvas: CanvasItem,
	anchor: Vector2,
	string_len: float,
	kind: String,
	sway_rad: float
) -> void:
	var tip := anchor + Vector2(sin(sway_rad), cos(sway_rad)) * string_len
	canvas.draw_line(anchor, tip, OUTLINE, 2.2, true)
	match kind:
		"bell":
			# Golden hand-drawn bell with red ribbon bow (ref_01 style!)
			var bell_rect := Rect2(tip.x - 13.0, tip.y + 2.0, 26.0, 24.0)
			draw_arch_outlined(canvas, bell_rect, STAR_YELLOW, OUTLINE, 2.8)
			draw_ellipse_outlined(canvas, Vector2(tip.x, tip.y + 26.0), Vector2(14.0, 4.5), STAR_GOLD, OUTLINE, 2.5, 0.0, 14)
			draw_circle_outlined(canvas, Vector2(tip.x, tip.y + 29.0), 3.6, Color("#E6A845"), OUTLINE, 2.0)
			draw_ribbon_bow(canvas, tip + Vector2(0.0, 2.0), 0.72, Color("#D9626B"), 2.2)
		"star":
			draw_star(canvas, tip + Vector2(0.0, 12.0), 15.0, 7.2, STAR_YELLOW, OUTLINE, 2.6, sway_rad - PI * 0.5)
			draw_glossy_highlight(canvas, tip + Vector2(-3.0, 8.0), Vector2(3.5, 2.0), -0.4, 0.7)
		"candy_cane":
			var hook_c := tip + Vector2(0.0, 11.0)
			canvas.draw_arc(hook_c, 7.0, PI, TAU, 12, OUTLINE, 9.5, true)
			canvas.draw_line(hook_c + Vector2(7.0, 0.0), hook_c + Vector2(7.0, 19.0), OUTLINE, 9.5, true)
			canvas.draw_arc(hook_c, 7.0, PI, TAU, 12, STICKER_WHITE, 5.2, true)
			canvas.draw_line(hook_c + Vector2(7.0, 0.0), hook_c + Vector2(7.0, 19.0), STICKER_WHITE, 5.2, true)
			for i in range(3):
				var sy := hook_c.y + 2.5 + float(i) * 5.8
				canvas.draw_line(Vector2(hook_c.x + 4.8, sy), Vector2(hook_c.x + 9.2, sy + 2.4), Color("#D85B68"), 2.8, true)
			draw_ribbon_bow(canvas, tip + Vector2(2.0, 3.0), 0.55, Color("#D85B68"), 1.8)
		_:
			# Pastel striped bauble
			var c := tip + Vector2(0.0, 13.0)
			draw_circle_outlined(canvas, c, 12.0, Color("#7BC3BE"), OUTLINE, 2.6)
			canvas.draw_line(c + Vector2(-9.5, -2.0), c + Vector2(9.5, 2.0), Color("#E3767D"), 4.2, true)
			draw_glossy_highlight(canvas, c + Vector2(-4.0, -4.5), Vector2(3.2, 2.0), -0.5, 0.72)


# --- Label & Sticker Panel Style Helpers ---
static func make_label_settings(
	font_size: int = 18,
	font_color: Color = Color.WHITE,
	outline_color: Color = OUTLINE,
	outline_size: int = 5
) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font_size = font_size
	ls.font_color = font_color
	ls.outline_color = outline_color
	ls.outline_size = outline_size
	ls.shadow_color = Color(0.35, 0.22, 0.16, 0.28)
	ls.shadow_offset = Vector2(0, 2)
	return ls


static func make_sticker_stylebox(
	fill_color: Color = CREAM,
	radius: int = 18,
	border_width: int = 3,
	border_color: Color = OUTLINE
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.36, 0.23, 0.17, 0.25)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb
