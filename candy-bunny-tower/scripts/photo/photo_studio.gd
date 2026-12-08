extends PanelContainer

## Signature Photo Mode (注重拍照!) & Saved Photo Album
## - Dedicated 480x600 SubViewport rendering Hero Bunny + 4 Rich Layered Storybook Backdrops + Live Weather
## - Dramatic centerpiece Polaroid preview (464x580) eliminating vertical dead space
## - 4 Cute Frames (Scalloped Pastel Plaid, Cream Mint Stripe, Starry Night, Sakura Lace)
## - 6 Custom Hand-Drawn Vector Sticker Icon Buttons (draggable on live preview!)
## - Auto-Stamp Watermark (Season · Weather · Time · Bunny Name)

signal close_requested()

const STAGE_SIZE: Vector2i = Vector2i(480, 600)

const FRAMES: Array = [
	{"id": "frame_plaid_pink", "label": "草莓粉格", "art": "res://assets/art/photo_frames/frame_plaid_pink.png", "color": CandyTheme.PINK},
	{"id": "frame_mint_lace", "label": "薄荷蕾丝", "art": "res://assets/art/photo_frames/frame_mint_lace.png", "color": CandyTheme.MINT},
	{"id": "frame_lavender_star", "label": "紫罗星空", "art": "res://assets/art/photo_frames/frame_lavender_star.png", "color": CandyTheme.LAVENDER},
	{"id": "frame_honey_gingham", "label": "蜜糖格纹", "art": "res://assets/art/photo_frames/frame_honey_gingham.png", "color": CandyTheme.STAR_YELLOW},
]

const FRAME_ART_MAP: Dictionary = {
	"frame_plaid_pink": "res://assets/art/photo_frames/frame_plaid_pink.png",
	"frame_mint_lace": "res://assets/art/photo_frames/frame_mint_lace.png",
	"frame_lavender_star": "res://assets/art/photo_frames/frame_lavender_star.png",
	"frame_honey_gingham": "res://assets/art/photo_frames/frame_honey_gingham.png",
	"scalloped_plaid": "res://assets/art/photo_frames/frame_plaid_pink.png",
	"cream_mint": "res://assets/art/photo_frames/frame_mint_lace.png",
	"starry_night": "res://assets/art/photo_frames/frame_lavender_star.png",
	"sakura_lace": "res://assets/art/photo_frames/frame_honey_gingham.png",
}

const POSES: Array = [
	{"id": "happy", "label": "软萌"},
	{"id": "smile", "label": "开心笑"},
	{"id": "wink", "label": "眨眼"},
	{"id": "sparkle", "label": "星星眼"},
	{"id": "candy", "label": "吃糖果"},
]

const BACKDROPS: Array = [
	{"id": "tower_window", "label": "糖果窗景"},
	{"id": "strawberry_cafe", "label": "甜点烘焙架"},
	{"id": "starry_terrace", "label": "星空绒帐篷"},
	{"id": "sakura_garden", "label": "樱花露台"},
]

const STICKER_DEFS: Array = [
	{"id": "bow", "label": "蝴蝶结", "default_pos": Vector2(104.0, 134.0)},
	{"id": "star", "label": "闪亮星", "default_pos": Vector2(376.0, 130.0)},
	{"id": "strawberry", "label": "甜草莓", "default_pos": Vector2(96.0, 434.0)},
	{"id": "candy", "label": "水果糖", "default_pos": Vector2(384.0, 436.0)},
	{"id": "heart", "label": "粉爱心", "default_pos": Vector2(364.0, 236.0)},
	{"id": "cloud", "label": "棉花云", "default_pos": Vector2(118.0, 224.0)},
]

var active_tab: int = 0
var selected_bunny_uid: String = ""
var selected_frame_id: String = "frame_plaid_pink"
var selected_pose_id: String = "happy"
var selected_backdrop_id: String = "tower_window"
var active_stickers: Dictionary = {"bow": Vector2(104.0, 134.0), "star": Vector2(376.0, 130.0)}
var _dragging_sticker_id: String = ""
var _capturing: bool = false

var btn_tab_studio: Button
var btn_tab_album: Button
var tab_studio_root: VBoxContainer
var tab_album_root: VBoxContainer

var sub_viewport: SubViewport
var stage_canvas: PhotoStageCanvas
var preview_rect: TextureRect
var flash_overlay: ColorRect
var lbl_bunny_title: Label
var btn_pose: Button
var btn_bg: Button
var lbl_reward_hint: Label
var btn_shutter: Button
var frame_buttons: Dictionary = {}
var sticker_buttons: Dictionary = {}
var album_grid: GridContainer
var _lightbox: Control = null


# ==============================================================================
# Custom Hand-Drawn Vector Sticker Toggle Button (Zero OS Emojis!)
# ==============================================================================
class StickerIconButton extends Button:
	var sticker_id: String = "bow"
	var is_active_sticker: bool = false

	func _init(p_id: String, p_tip: String) -> void:
		sticker_id = p_id
		tooltip_text = p_tip
		text = ""
		custom_minimum_size = Vector2(54.0, 46.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		CandyTheme.attach_press_bounce(self)
		_refresh_style()

	func set_active_sticker(active: bool) -> void:
		is_active_sticker = active
		_refresh_style()
		queue_redraw()

	func _refresh_style() -> void:
		var bg: Color = CandyTheme.STAR_YELLOW if is_active_sticker else CandyTheme.CREAM_ALT
		var border: Color = CandyTheme.COCOA_DARK if is_active_sticker else CandyTheme.COCOA
		var bw: int = 3 if is_active_sticker else 2
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(bg, border, bw, 14, 2.0 if is_active_sticker else 1.0, 4, 4))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(bg.lightened(0.06), border, bw, 14, 2.0, 4, 4))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(bg.darkened(0.06), CandyTheme.COCOA_DARK, bw, 14, 0.5, 4, 4))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		# Soft white die-cut sticker halo behind vector emblem
		draw_circle(c + Vector2(0.0, 1.5), 16.5, CandyTheme.SHADOW_WARM)
		draw_circle(c, 15.8, CandyTheme.WHITE)
		match sticker_id:
			"bow":
				CandyTheme.draw_ribbon_bow(self, c, 10.5, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
			"star":
				CandyTheme.draw_star_shape(self, c, 12.2, 5.6, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.9)
			"strawberry":
				CandyTheme.draw_strawberry(self, c + Vector2(0.0, 1.0), 11.2)
			"candy":
				CandyTheme.draw_candy_icon(self, c, 10.2, "hard_candy", CandyTheme.PINK_BRIGHT, false)
			"heart":
				CandyTheme.draw_heart_shape(self, c + Vector2(0.0, 1.0), 11.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.9)
			"cloud":
				CandyTheme.draw_cloud_icon(self, c, 11.2, CandyTheme.SKY)

		# Small active checkmark dot
		if is_active_sticker:
			var dot: Vector2 = Vector2(size.x - 10.0, 10.0)
			CandyTheme.draw_outlined_circle(self, dot, 6.0, CandyTheme.GREEN_MATCH, CandyTheme.WHITE, 1.6)
			draw_line(dot + Vector2(-2.5, 0.2), dot + Vector2(-0.5, 2.2), CandyTheme.WHITE, 1.8, true)
			draw_line(dot + Vector2(-0.5, 2.2), dot + Vector2(2.8, -2.2), CandyTheme.WHITE, 1.8, true)


# ==============================================================================
# Live 480x600 Polaroid Stage Canvas (Rich Layered Storybook Scenes!)
# ==============================================================================
class PhotoStageCanvas extends Control:
	var bunny_name: String = "奶霜糖糖"
	var breed_id: String = ""
	var breed_pal: Dictionary = {}
	var frame_id: String = "frame_plaid_pink"
	var pose_id: String = "happy"
	var backdrop_id: String = "tower_window"
	var stickers: Dictionary = {} # id -> Vector2 in 480x600
	var _t: float = 0.0

	static func _load_tex(path: String) -> Texture2D:
		var tex: Texture2D = CandyTheme.load_art_texture(path)
		if tex == null:
			tex = CandyDraw.try_load_art(path)
		return tex

	static func resolve_frame_texture(fid: String) -> Texture2D:
		if fid.is_empty():
			return null
		var path: String = str(FRAME_ART_MAP.get(fid, "res://assets/art/photo_frames/%s.png" % fid))
		return _load_tex(path)

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(480.0, 600.0)
		size = Vector2(480.0, 600.0)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w: float = 480.0
		var h: float = 600.0
		var is_night: bool = TimeWeatherManager.is_night() if TimeWeatherManager != null else false
		var season: String = str(TimeWeatherManager.get_season_id()) if TimeWeatherManager != null else "spring"
		var weather: String = str(TimeWeatherManager.weather) if TimeWeatherManager != null else "sunny"

		# 1. Rich Layered Storybook Backdrop
		_draw_backdrop(w, h, is_night)

		# 2. Live Time/Weather Ambient Tint & Particles
		if TimeWeatherManager != null and TimeWeatherManager.has_method("get_ambient_tint"):
			var tint: Color = TimeWeatherManager.get_ambient_tint()
			draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(tint.r, tint.g, tint.b, 0.13 if is_night else 0.05))
		_draw_weather_particles(w, h, season, weather)

		# 3. Cozy Studio Pedestal Rug & Hero Bunny
		CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.5, 456.0), 156.0, 34.0, 0.0, CandyTheme.CREAM.lerp(CandyTheme.PINK, 0.30), CandyTheme.COCOA, 2.8)
		CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.5, 452.0), 132.0, 24.0, 0.0, CandyTheme.CREAM, CandyTheme.PINK_DEEP, 2.0)

		var tex: Texture2D = _load_tex("res://assets/art/bunnies/%s.png" % breed_id) if not breed_id.is_empty() else null
		if tex != null:
			var ts: Vector2 = tex.get_size()
			var box: Rect2 = Rect2(Vector2(118.0, 158.0), Vector2(244.0, 294.0))
			if ts.x > 0.0 and ts.y > 0.0:
				var sc: float = minf(box.size.x / ts.x, box.size.y / ts.y)
				var dsz: Vector2 = ts * sc
				var dp: Vector2 = Vector2(box.position.x + (box.size.x - dsz.x) * 0.5, box.position.y + box.size.y - dsz.y)
				draw_texture_rect(tex, Rect2(dp, dsz), false)
			else:
				draw_texture_rect(tex, box, false)
		else:
			var fur_c: Color = breed_pal.get("fur", Color("#FFF7EE")) as Color
			var ear_c: Color = breed_pal.get("ear", CandyTheme.PINK_BRIGHT) as Color
			var blush_c: Color = breed_pal.get("blush", Color("#F9A6C0")) as Color
			var ear_st: String = str(breed_pal.get("pattern", "upright"))
			CandyTheme.draw_cute_bunny(self, Vector2(w * 0.5, 348.0), 2.58, fur_c, ear_c, blush_c, pose_id, CandyTheme.MINT, _t, true, ear_st)

		# 4. Kawaii Stickers (white die-cut halo + crisp vector art)
		for sid in stickers.keys():
			var spos: Vector2 = stickers[sid] as Vector2
			_draw_sticker(str(sid), spos)

		# 5. Selected Photo Frame (480x600)
		_draw_photo_frame(w, h)

		# 6. Auto-Stamp Watermark Ribbon
		_draw_watermark_stamp(w, h)

	func _draw_backdrop(w: float, h: float, is_night: bool) -> void:
		match backdrop_id:
			"strawberry_cafe":
				_draw_bakery_shelf_scene(w, h)
			"starry_terrace":
				_draw_starry_tent_scene(w, h, is_night)
			"sakura_garden":
				_draw_sakura_balcony_scene(w, h, is_night)
			_:
				_draw_arched_window_scene(w, h, is_night)

	func _draw_arched_window_scene(w: float, h: float, is_night: bool) -> void:
		# Warm pastel striped wallpaper
		draw_rect(Rect2(0.0, 0.0, w, h), CandyTheme.CREAM)
		for i in range(14):
			if i % 2 == 0:
				draw_rect(Rect2(float(i) * 36.0, 0.0, 36.0, 410.0), CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.42))

		# Wainscoting wood paneling & warm floorboards
		draw_rect(Rect2(0.0, 376.0, w, 62.0), Color("#F4E3CC"))
		draw_line(Vector2(0.0, 376.0), Vector2(w, 376.0), CandyTheme.COCOA, 3.0)
		for px in range(28, int(w), 56):
			draw_rect(Rect2(float(px), 386.0, 42.0, 42.0), Color("#EED7B9"), false, 2.0)
		draw_rect(Rect2(0.0, 438.0, w, h - 438.0), Color("#E3BA92"))
		draw_line(Vector2(0.0, 438.0), Vector2(w, 438.0), CandyTheme.COCOA, 3.2)
		for fy in [468.0, 502.0, 536.0]:
			draw_line(Vector2(0.0, fy), Vector2(w, fy), Color("#C89B70", 0.65), 2.0)

		# Tall Arched Storybook Window (sky gradient + sun/moon + clouds!)
		var win_cx: float = w * 0.5
		var arch_r: float = 114.0
		var arch_cy: float = 166.0
		var sill_y: float = 318.0
		var sky_top: Color = Color("#2B3563") if is_night else Color("#9BD6F6")
		var sky_bot: Color = Color("#545B92") if is_night else Color("#FFF1D6")

		# Window arch polygon
		var win_pts: PackedVector2Array = PackedVector2Array()
		win_pts.append(Vector2(win_cx - arch_r, sill_y))
		for s_i in range(25):
			var ang: float = PI + float(s_i) / 24.0 * PI
			win_pts.append(Vector2(win_cx + cos(ang) * arch_r, arch_cy + sin(ang) * arch_r))
		win_pts.append(Vector2(win_cx + arch_r, sill_y))
		draw_colored_polygon(win_pts, sky_top)

		# Lower sky horizon band inside window
		draw_rect(Rect2(win_cx - arch_r + 4.0, arch_cy + 40.0, (arch_r - 4.0) * 2.0, sill_y - (arch_cy + 40.0)), sky_bot.lerp(sky_top, 0.35))
		draw_rect(Rect2(win_cx - arch_r + 4.0, arch_cy + 90.0, (arch_r - 4.0) * 2.0, sill_y - (arch_cy + 90.0)), sky_bot)

		if is_night:
			for st_p in [Vector2(184.0, 128.0), Vector2(226.0, 94.0), Vector2(276.0, 114.0), Vector2(314.0, 174.0), Vector2(174.0, 198.0)]:
				CandyTheme.draw_star_shape(self, st_p, 6.0, 2.6, 4, CandyTheme.STAR_YELLOW, Color.TRANSPARENT, 0.0)
			draw_circle(Vector2(294.0, 126.0), 22.0, CandyTheme.STAR_YELLOW)
			draw_circle(Vector2(303.0, 120.0), 18.0, sky_top)
		else:
			# Soft warm sunbeams & fluffy clouds
			draw_circle(Vector2(298.0, 124.0), 34.0, Color(1.0, 0.96, 0.72, 0.35))
			CandyTheme.draw_outlined_circle(self, Vector2(298.0, 124.0), 19.0, CandyTheme.STAR_YELLOW, CandyTheme.STAR_GOLD, 2.0)
			CandyTheme.draw_cloud_icon(self, Vector2(194.0, 166.0), 26.0, CandyTheme.WHITE)
			CandyTheme.draw_cloud_icon(self, Vector2(284.0, 224.0), 22.0, CandyTheme.WHITE)

		# Window muntins (white wooden grid panes)
		draw_line(Vector2(win_cx, arch_cy - arch_r), Vector2(win_cx, sill_y), CandyTheme.WHITE, 7.0)
		draw_line(Vector2(win_cx - arch_r, arch_cy + 26.0), Vector2(win_cx + arch_r, arch_cy + 26.0), CandyTheme.WHITE, 7.0)
		draw_line(Vector2(win_cx - arch_r, arch_cy + 96.0), Vector2(win_cx + arch_r, arch_cy + 96.0), CandyTheme.WHITE, 6.0)
		var win_closed: PackedVector2Array = PackedVector2Array(win_pts)
		win_closed.append(win_pts[0])
		draw_polyline(win_closed, CandyTheme.WHITE, 12.0, true)
		draw_polyline(win_closed, CandyTheme.COCOA, 3.2, true)

		# Draped pastel pink curtains on left & right of arched window
		var curtain_l: PackedVector2Array = PackedVector2Array([
			Vector2(106.0, 62.0),
			Vector2(174.0, 62.0),
			Vector2(154.0, 178.0),
			Vector2(128.0, 242.0),
			Vector2(148.0, 336.0),
			Vector2(98.0, 336.0),
		])
		var curtain_r: PackedVector2Array = PackedVector2Array([
			Vector2(w - 106.0, 62.0),
			Vector2(w - 174.0, 62.0),
			Vector2(w - 154.0, 178.0),
			Vector2(w - 128.0, 242.0),
			Vector2(w - 148.0, 336.0),
			Vector2(w - 98.0, 336.0),
		])
		draw_colored_polygon(curtain_l, CandyTheme.PINK)
		draw_colored_polygon(curtain_r, CandyTheme.PINK)
		var cl_c: PackedVector2Array = PackedVector2Array(curtain_l); cl_c.append(curtain_l[0])
		var cr_c: PackedVector2Array = PackedVector2Array(curtain_r); cr_c.append(curtain_r[0])
		draw_polyline(cl_c, CandyTheme.COCOA, 2.6, true)
		draw_polyline(cr_c, CandyTheme.COCOA, 2.6, true)
		# Curtain rod + golden tieback bows
		draw_line(Vector2(88.0, 60.0), Vector2(w - 88.0, 60.0), CandyTheme.CARAMEL_DEEP, 6.0, true)
		CandyTheme.draw_outlined_circle(self, Vector2(88.0, 60.0), 7.5, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 2.0)
		CandyTheme.draw_outlined_circle(self, Vector2(w - 88.0, 60.0), 7.5, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 2.0)
		CandyTheme.draw_ribbon_bow(self, Vector2(124.0, 238.0), 11.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA)
		CandyTheme.draw_ribbon_bow(self, Vector2(w - 124.0, 238.0), 11.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA)

		# Wooden windowsill + cute potted flower + mini teacup
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 3, 8, 2, 0, 0), Rect2(Vector2(106.0, sill_y - 4.0), Vector2(w - 212.0, 18.0)))
		# Potted pink blossom on left windowsill
		var pot_pts: PackedVector2Array = PackedVector2Array([
			Vector2(138.0, sill_y - 24.0),
			Vector2(168.0, sill_y - 24.0),
			Vector2(163.0, sill_y - 4.0),
			Vector2(143.0, sill_y - 4.0),
		])
		draw_colored_polygon(pot_pts, Color("#E3926D"))
		var pp_c: PackedVector2Array = PackedVector2Array(pot_pts); pp_c.append(pot_pts[0])
		draw_polyline(pp_c, CandyTheme.COCOA, 2.0, true)
		draw_line(Vector2(153.0, sill_y - 24.0), Vector2(153.0, sill_y - 42.0), Color("#5DA86D"), 2.6, true)
		CandyTheme.draw_ellipse_filled(self, Vector2(144.0, sill_y - 32.0), 8.0, 4.0, -0.4, Color("#8BD89B"), CandyTheme.COCOA, 1.5)
		CandyTheme.draw_ellipse_filled(self, Vector2(162.0, sill_y - 32.0), 8.0, 4.0, 0.4, Color("#8BD89B"), CandyTheme.COCOA, 1.5)
		for pet_i in range(5):
			var pa: float = float(pet_i) / 5.0 * TAU
			CandyTheme.draw_outlined_circle(self, Vector2(153.0, sill_y - 46.0) + Vector2(cos(pa) * 7.0, sin(pa) * 7.0), 5.5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.4)
		draw_circle(Vector2(153.0, sill_y - 46.0), 4.2, CandyTheme.STAR_YELLOW)
		# Cute pastel teacup on right windowsill
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 7, 0, 0, 0), Rect2(Vector2(312.0, sill_y - 22.0), Vector2(24.0, 18.0)))
		draw_arc(Vector2(337.0, sill_y - 13.0), 5.5, -PI * 0.5, PI * 0.5, 10, CandyTheme.COCOA, 2.2, true)

		# Draped pastel pennant bunting across upper wall
		_draw_bunting_garland(w, 42.0)

	func _draw_bakery_shelf_scene(w: float, h: float) -> void:
		# Pastel strawberry-cream bakery wallpaper
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#FFF1F5"))
		for i in range(14):
			if i % 2 == 0:
				draw_rect(Rect2(float(i) * 36.0, 0.0, 36.0, 438.0), Color("#FDE1EC"))

		# Scalloped bakery awning across top
		for i in range(8):
			var col: Color = CandyTheme.PINK_DEEP if (i % 2 == 0) else CandyTheme.CREAM
			draw_rect(Rect2(float(i) * 60.0, 22.0, 60.0, 46.0), col)
			CandyTheme.draw_outlined_circle(self, Vector2(30.0 + float(i) * 60.0, 68.0), 31.0, col, CandyTheme.COCOA, 2.4)
		draw_line(Vector2(0.0, 24.0), Vector2(w, 24.0), CandyTheme.COCOA, 3.0)

		# Two Pastel Wooden Bakery Shelves loaded with cakes, macarons & candy jars!
		for shelf_y in [188.0, 298.0]:
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL, CandyTheme.COCOA, 3, 8, 2, 0, 0), Rect2(Vector2(54.0, shelf_y), Vector2(w - 108.0, 16.0)))
			# Shelf brackets
			draw_rect(Rect2(72.0, shelf_y + 15.0, 12.0, 18.0), CandyTheme.CARAMEL_DEEP)
			draw_rect(Rect2(w - 84.0, shelf_y + 15.0, 12.0, 18.0), CandyTheme.CARAMEL_DEEP)

		# Upper shelf treats: Glass Cloche Cake Dome, Candy Jar, Macaron Stack
		# Left: Candy Jar
		draw_style_box(CandyTheme.make_panel_style(Color(1.0, 0.99, 0.97, 0.85), CandyTheme.COCOA, 2, 12, 0, 0, 0), Rect2(Vector2(82.0, 134.0), Vector2(44.0, 54.0)))
		CandyTheme.draw_outlined_circle(self, Vector2(96.0, 174.0), 7.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.4)
		CandyTheme.draw_outlined_circle(self, Vector2(111.0, 174.0), 7.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)
		CandyTheme.draw_outlined_circle(self, Vector2(104.0, 162.0), 7.0, CandyTheme.MINT_DARK, CandyTheme.COCOA, 1.4)
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK_DEEP, CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(Vector2(86.0, 125.0), Vector2(36.0, 11.0)))
		# Center: Glass Cloche Strawberry Shortcake
		draw_arc(Vector2(240.0, 186.0), 42.0, PI, TAU, 24, CandyTheme.COCOA, 2.4, true)
		CandyTheme.draw_ellipse_filled(self, Vector2(240.0, 166.0), 38.0, 22.0, 0.0, Color(1.0, 1.0, 1.0, 0.35), Color.TRANSPARENT, 0.0)
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 8, 0, 0, 0), Rect2(Vector2(214.0, 158.0), Vector2(52.0, 28.0)))
		draw_rect(Rect2(216.0, 170.0, 48.0, 6.0), CandyTheme.PINK_BRIGHT)
		CandyTheme.draw_strawberry(self, Vector2(240.0, 151.0), 9.0)
		# Right: Stacked Pastel Macarons
		for m_i in range(3):
			var my: float = 178.0 - float(m_i) * 14.0
			var mcol: Color = [CandyTheme.PINK_BRIGHT, CandyTheme.MINT, CandyTheme.LAVENDER][m_i] as Color
			CandyTheme.draw_ellipse_filled(self, Vector2(366.0, my), 20.0, 7.0, 0.0, mcol, CandyTheme.COCOA, 1.8)
			draw_line(Vector2(348.0, my), Vector2(384.0, my), CandyTheme.CREAM, 2.5, true)

		# Lower shelf treats: Cupcakes on left & right (framed cleanly beside bunny ears!)
		for cx in [104.0, 376.0]:
			var cup: PackedVector2Array = PackedVector2Array([
				Vector2(cx - 16.0, 276.0),
				Vector2(cx + 16.0, 276.0),
				Vector2(cx + 12.0, 298.0),
				Vector2(cx - 12.0, 298.0),
			])
			draw_colored_polygon(cup, CandyTheme.STAR_YELLOW)
			var cp_c: PackedVector2Array = PackedVector2Array(cup); cp_c.append(cup[0])
			draw_polyline(cp_c, CandyTheme.COCOA, 2.0, true)
			CandyTheme.draw_outlined_circle(self, Vector2(cx, 268.0), 17.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2.0)
			CandyTheme.draw_outlined_circle(self, Vector2(cx, 252.0), 5.5, CandyTheme.RED_WARN, CandyTheme.COCOA, 1.6)

		# Warm checkered bakery counter floor
		draw_rect(Rect2(0.0, 438.0, w, h - 438.0), CandyTheme.CREAM_ALT)
		for row_i in range(4):
			for col_i in range(12):
				if (row_i + col_i) % 2 == 0:
					draw_rect(Rect2(float(col_i) * 40.0, 438.0 + float(row_i) * 40.0, 40.0, 40.0), Color("#FADDE8"))
		draw_line(Vector2(0.0, 438.0), Vector2(w, 438.0), CandyTheme.COCOA, 3.2)

	func _draw_starry_tent_scene(w: float, h: float, is_night: bool) -> void:
		# Starry velvet twilight sky gradient
		var bands: int = 8
		var top_c: Color = Color("#242952") if is_night else Color("#3D4276")
		var bot_c: Color = Color("#584D88") if is_night else Color("#7B68A8")
		for b_i in range(bands):
			var frac: float = float(b_i) / float(bands - 1)
			draw_rect(Rect2(0.0, float(b_i) * (442.0 / float(bands)), w, 442.0 / float(bands) + 2.0), top_c.lerp(bot_c, frac))

		# Twinkling stars & crescent moon with dreamy halo
		for i in range(20):
			var sx: float = fmod(float(i * 97 + 41), w - 90.0) + 45.0
			var sy: float = fmod(float(i * 67 + 53), 300.0) + 64.0
			var tw: float = 3.5 + sin(_t * 3.0 + float(i)) * 2.0
			CandyTheme.draw_star_shape(self, Vector2(sx, sy), tw + 3.0, tw * 0.45, 4, CandyTheme.STAR_YELLOW, Color.TRANSPARENT, 0.0)
		draw_circle(Vector2(316.0, 144.0), 44.0, Color(1.0, 0.95, 0.72, 0.16))
		CandyTheme.draw_outlined_circle(self, Vector2(316.0, 144.0), 27.0, CandyTheme.STAR_YELLOW, CandyTheme.STAR_GOLD, 2.0)
		draw_circle(Vector2(328.0, 136.0), 22.0, top_c.lerp(bot_c, 0.25))

		# Draped cozy velvet tent canopy curtains on both sides
		var tent_l: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(170.0, 0.0),
			Vector2(118.0, 155.0),
			Vector2(88.0, 290.0),
			Vector2(126.0, 444.0),
			Vector2(0.0, 444.0),
		])
		var tent_r: PackedVector2Array = PackedVector2Array([
			Vector2(w, 0.0),
			Vector2(w - 170.0, 0.0),
			Vector2(w - 118.0, 155.0),
			Vector2(w - 88.0, 290.0),
			Vector2(w - 126.0, 444.0),
			Vector2(w, 444.0),
		])
		draw_colored_polygon(tent_l, Color("#6C5B9C"))
		draw_colored_polygon(tent_r, Color("#6C5B9C"))
		draw_polyline(tent_l, CandyTheme.STAR_GOLD, 3.0, true)
		draw_polyline(tent_r, CandyTheme.STAR_GOLD, 3.0, true)

		# Glowing fairy string lights curving across the velvet tent opening!
		var wire: PackedVector2Array = PackedVector2Array()
		for s_i in range(19):
			var u: float = float(s_i) / 18.0
			var lx: float = lerpf(48.0, w - 48.0, u)
			var ly: float = 72.0 + sin(u * PI) * 46.0
			wire.append(Vector2(lx, ly))
		draw_polyline(wire, CandyTheme.STAR_GOLD, 2.2, true)
		for b_i in range(1, wire.size() - 1, 2):
			var bp: Vector2 = wire[b_i] + Vector2(0.0, 6.0)
			var glow: float = 0.26 + 0.14 * sin(_t * 3.8 + float(b_i))
			draw_circle(bp, 14.0, Color(1.0, 0.94, 0.62, glow))
			CandyTheme.draw_outlined_circle(self, bp, 5.5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)

		# Cozy velvet floor + fluffy starry pillows
		draw_rect(Rect2(0.0, 440.0, w, h - 440.0), Color("#5D5084"))
		draw_line(Vector2(0.0, 440.0), Vector2(w, 440.0), CandyTheme.STAR_GOLD, 3.0)
		CandyTheme.draw_ellipse_filled(self, Vector2(92.0, 434.0), 42.0, 24.0, -0.15, CandyTheme.LAVENDER, CandyTheme.COCOA, 2.4)
		CandyTheme.draw_ellipse_filled(self, Vector2(388.0, 434.0), 42.0, 24.0, 0.15, CandyTheme.PINK, CandyTheme.COCOA, 2.4)

	func _draw_sakura_balcony_scene(w: float, h: float, is_night: bool) -> void:
		# Dreamy peach-blossom sky gradient
		var top_c: Color = Color("#464272") if is_night else Color("#FFDDE9")
		var bot_c: Color = Color("#8D6D9E") if is_night else Color("#FFF8EE")
		for b_i in range(8):
			var frac: float = float(b_i) / 7.0
			draw_rect(Rect2(0.0, float(b_i) * 52.0, w, 54.0), top_c.lerp(bot_c, frac))

		# Distant pastel rolling hills
		CandyTheme.draw_ellipse_filled(self, Vector2(140.0, 396.0), 220.0, 96.0, 0.0, Color("#D6EEDB"), CandyTheme.COCOA, 2.0)
		CandyTheme.draw_ellipse_filled(self, Vector2(360.0, 404.0), 210.0, 90.0, 0.0, Color("#C6E6CE"), CandyTheme.COCOA, 2.0)

		# Ornate Cream-White Balcony Balustrade Railing
		var rail_top: float = 342.0
		var rail_bot: float = 434.0
		draw_rect(Rect2(0.0, rail_bot, w, h - rail_bot), Color("#F6EAD8"))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(Vector2(18.0, rail_top), Vector2(w - 36.0, 14.0)))
		for sx in range(44, int(w) - 36, 42):
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 8, 0, 0, 0), Rect2(Vector2(float(sx), rail_top + 14.0), Vector2(18.0, rail_bot - rail_top - 14.0)))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(Vector2(18.0, rail_bot - 6.0), Vector2(w - 36.0, 14.0)))

		# Sweeping overhanging cherry blossom branches from top-left and top-right
		draw_line(Vector2(18.0, 78.0), Vector2(174.0, 126.0), CandyTheme.COCOA, 7.0, true)
		draw_line(Vector2(w - 18.0, 74.0), Vector2(w - 178.0, 122.0), CandyTheme.COCOA, 7.0, true)
		var clusters: Array = [
			Vector2(66.0, 86.0), Vector2(114.0, 108.0), Vector2(162.0, 126.0), Vector2(88.0, 134.0),
			Vector2(w - 66.0, 84.0), Vector2(w - 116.0, 106.0), Vector2(w - 166.0, 124.0), Vector2(w - 86.0, 132.0),
		]
		for cl_v in clusters:
			var cl: Vector2 = cl_v as Vector2
			CandyTheme.draw_outlined_circle(self, cl, 34.0, Color("#FCCAD9"), CandyTheme.COCOA, 2.0)
			CandyTheme.draw_outlined_circle(self, cl + Vector2(10.0, 8.0), 22.0, Color("#FFE6EF"), Color.TRANSPARENT, 0.0)
			CandyTheme.draw_outlined_circle(self, cl + Vector2(-8.0, -6.0), 12.0, Color("#F9A6C0"), Color.TRANSPARENT, 0.0)

	func _draw_bunting_garland(w: float, top_y: float) -> void:
		var flags: int = 9
		var cols: Array[Color] = [CandyTheme.PINK, CandyTheme.STAR_YELLOW, CandyTheme.MINT, CandyTheme.LAVENDER]
		var prev_p: Vector2 = Vector2(28.0, top_y)
		for i in range(flags):
			var u0: float = float(i) / float(flags)
			var u1: float = float(i + 1) / float(flags)
			var p0: Vector2 = Vector2(lerpf(28.0, w - 28.0, u0), top_y + sin(u0 * PI) * 20.0)
			var p1: Vector2 = Vector2(lerpf(28.0, w - 28.0, u1), top_y + sin(u1 * PI) * 20.0)
			var mid: Vector2 = (p0 + p1) * 0.5 + Vector2(0.0, 22.0)
			var tri: PackedVector2Array = PackedVector2Array([p0, p1, mid])
			draw_colored_polygon(tri, cols[i % cols.size()])
			var tc: PackedVector2Array = PackedVector2Array([p0, p1, mid, p0])
			draw_polyline(tc, CandyTheme.COCOA, 1.8, true)
			prev_p = p1
		var _unused: Vector2 = prev_p

	func _draw_weather_particles(w: float, h: float, season: String, weather: String) -> void:
		if weather == "rainy":
			for i in range(16):
				var rx: float = fmod(float(i * 47 + 20), w)
				var ry: float = fmod(_t * 140.0 + float(i * 53), h)
				draw_line(Vector2(rx, ry), Vector2(rx - 6.0, ry + 18.0), Color(0.85, 0.95, 1.0, 0.65), 2.2)
		elif weather == "snowy" or season == "winter":
			for i in range(16):
				var sx: float = fmod(float(i * 59 + 30) + sin(_t * 1.8 + float(i)) * 18.0, w)
				var sy: float = fmod(_t * 42.0 + float(i * 47), h)
				draw_circle(Vector2(sx, sy), 4.5, Color(1.0, 1.0, 1.0, 0.85))
		elif season == "spring":
			for i in range(12):
				var px: float = fmod(float(i * 63 + 25) + sin(_t * 1.5 + float(i)) * 22.0, w)
				var py: float = fmod(_t * 36.0 + float(i * 57), h)
				CandyTheme.draw_ellipse_filled(self, Vector2(px, py), 6.5, 3.8, _t + float(i), Color("#F9B8CE", 0.85), Color.TRANSPARENT, 0.0)
		elif season == "autumn":
			for i in range(10):
				var ax: float = fmod(float(i * 71 + 20) + sin(_t * 1.4 + float(i)) * 20.0, w)
				var ay: float = fmod(_t * 38.0 + float(i * 61), h)
				CandyTheme.draw_ellipse_filled(self, Vector2(ax, ay), 7.5, 4.5, _t * 0.8 + float(i), Color("#E88C54", 0.85), Color.TRANSPARENT, 0.0)

	func _draw_sticker(sid: String, pos: Vector2) -> void:
		draw_circle(pos + Vector2(0.0, 3.0), 29.0, CandyTheme.SHADOW_WARM)
		draw_circle(pos, 28.0, CandyTheme.WHITE)
		match sid:
			"bow": CandyTheme.draw_ribbon_bow(self, pos, 18.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
			"star": CandyTheme.draw_star_shape(self, pos, 20.0, 9.5, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.4)
			"strawberry": CandyTheme.draw_strawberry(self, pos, 19.0)
			"candy": CandyTheme.draw_candy_icon(self, pos, 17.0, "hard_candy", CandyTheme.PINK_BRIGHT, false)
			"heart": CandyTheme.draw_heart_shape(self, pos, 18.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 2.4)
			"cloud": CandyTheme.draw_cloud_icon(self, pos, 19.0, CandyTheme.SKY)

	func _draw_photo_frame(w: float, h: float) -> void:
		var frame_tex: Texture2D = resolve_frame_texture(frame_id)
		if frame_tex != null:
			draw_texture_rect(frame_tex, Rect2(Vector2.ZERO, Vector2(w, h)), false)
			return
		var bw: float = 24.0
		var bh: float = 24.0
		var bot_h: float = 64.0
		var vec_id: String = frame_id
		match frame_id:
			"frame_plaid_pink":
				vec_id = "scalloped_plaid"
			"frame_mint_lace":
				vec_id = "cream_mint"
			"frame_lavender_star":
				vec_id = "starry_night"
			"frame_honey_gingham":
				vec_id = "sakura_lace"
		match vec_id:
			"scalloped_plaid":
				var p1: Color = CandyTheme.PINK
				var p2: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.WHITE, 0.35)
				var p3: Color = CandyTheme.MINT
				_draw_border_bars(w, h, bw, bh, bot_h, p1)
				for x in range(0, int(w), 24):
					draw_rect(Rect2(float(x), 0.0, 12.0, bh), p2)
					draw_rect(Rect2(float(x), h - bot_h, 12.0, bot_h), p2)
				for y in range(0, int(h), 24):
					draw_rect(Rect2(0.0, float(y), bw, 12.0), p3.lerp(p1, 0.4))
					draw_rect(Rect2(w - bw, float(y), bw, 12.0), p3.lerp(p1, 0.4))
				var ix: float = bw
				var iy: float = bh
				var iw: float = w - bw * 2.0
				var ih: float = h - bh - bot_h
				for sx in range(int(ix), int(ix + iw) + 1, 20):
					draw_circle(Vector2(float(sx), iy), 8.5, CandyTheme.CREAM)
					draw_circle(Vector2(float(sx), iy + ih), 8.5, CandyTheme.CREAM)
				for sy in range(int(iy), int(iy + ih) + 1, 20):
					draw_circle(Vector2(ix, float(sy)), 8.5, CandyTheme.CREAM)
					draw_circle(Vector2(ix + iw, float(sy)), 8.5, CandyTheme.CREAM)
				draw_rect(Rect2(ix, iy, iw, ih), CandyTheme.COCOA, false, 3.0)
				CandyTheme.draw_ribbon_bow(self, Vector2(44.0, 36.0), 14.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
				CandyTheme.draw_ribbon_bow(self, Vector2(w - 44.0, 36.0), 14.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
			"cream_mint":
				_draw_border_bars(w, h, bw, bh, bot_h, CandyTheme.MINT)
				for x in range(0, int(w), 26):
					draw_rect(Rect2(float(x), 0.0, 13.0, bh), CandyTheme.CREAM)
					draw_rect(Rect2(float(x), h - bot_h, 13.0, bot_h), CandyTheme.CREAM)
				draw_rect(Rect2(bw, bh, w - bw * 2.0, h - bh - bot_h), CandyTheme.COCOA, false, 3.5)
				CandyTheme.draw_candy_icon(self, Vector2(38.0, 34.0), 12.0, "hard_candy", CandyTheme.PINK_BRIGHT, true)
				CandyTheme.draw_candy_icon(self, Vector2(w - 38.0, 34.0), 12.0, "gummy", CandyTheme.STAR_YELLOW, true)
			"starry_night":
				_draw_border_bars(w, h, bw, bh, bot_h, Color("#4E5384"))
				draw_rect(Rect2(bw, bh, w - bw * 2.0, h - bh - bot_h), CandyTheme.STAR_GOLD, false, 3.5)
				for pt in [Vector2(42.0, 36.0), Vector2(w - 42.0, 36.0), Vector2(42.0, h - 40.0), Vector2(w - 42.0, h - 40.0)]:
					CandyTheme.draw_star_shape(self, pt, 11.5, 5.2, 5, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)
			_:
				_draw_border_bars(w, h, bw, bh, bot_h, Color("#FAD4E2"))
				for sx in range(int(bw), int(w - bw) + 1, 18):
					draw_circle(Vector2(float(sx), bh + 2.0), 7.5, CandyTheme.WHITE)
					draw_circle(Vector2(float(sx), h - bot_h - 2.0), 7.5, CandyTheme.WHITE)
				draw_rect(Rect2(bw, bh, w - bw * 2.0, h - bh - bot_h), CandyTheme.PINK_DEEP, false, 3.0)
				CandyTheme.draw_heart_shape(self, Vector2(40.0, 34.0), 10.5, CandyTheme.WHITE, CandyTheme.PINK_DEEP, 2.0)
				CandyTheme.draw_heart_shape(self, Vector2(w - 40.0, 34.0), 10.5, CandyTheme.WHITE, CandyTheme.PINK_DEEP, 2.0)

		draw_rect(Rect2(2.0, 2.0, w - 4.0, h - 4.0), CandyTheme.COCOA, false, 4.0)

	func _draw_border_bars(w: float, h: float, bw: float, bh: float, bot_h: float, col: Color) -> void:
		draw_rect(Rect2(0.0, 0.0, w, bh), col)
		draw_rect(Rect2(0.0, h - bot_h, w, bot_h), col)
		draw_rect(Rect2(0.0, bh, bw, h - bh - bot_h), col)
		draw_rect(Rect2(w - bw, bh, bw, h - bh - bot_h), col)

	func _draw_watermark_stamp(w: float, h: float) -> void:
		var season_cn: String = "春樱"
		var weather_cn: String = "晴朗"
		var time_str: String = "09:30"
		if TimeWeatherManager != null:
			var sid: String = str(TimeWeatherManager.get_season_id())
			match sid:
				"summer": season_cn = "夏阳"
				"autumn": season_cn = "秋枫"
				"winter": season_cn = "冬雪"
				_: season_cn = "春樱"
			match str(TimeWeatherManager.weather):
				"windy": weather_cn = "微风"
				"rainy": weather_cn = "细雨"
				"snowy": weather_cn = "飘雪"
				_: weather_cn = "晴朗"
			var hv: float = float(TimeWeatherManager.game_hour)
			time_str = "%02d:%02d" % [int(floor(hv)) % 24, int(floor((hv - floor(hv)) * 60.0)) % 60]

		var stamp: String = "✦ %s · %s · %s · %s ✦" % [season_cn, weather_cn, time_str, bunny_name]
		var pill_rect: Rect2 = Rect2(Vector2(82.0, h - 46.0), Vector2(w - 164.0, 34.0))
		draw_style_box(CandyTheme.make_pill_style(Color(1.0, 0.98, 0.94, 0.94), CandyTheme.COCOA, 2, 0, 0), pill_rect)
		draw_string(CandyTheme.get_font(), Vector2(pill_rect.position.x, pill_rect.position.y + 22.5), stamp, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 14, CandyTheme.COCOA_DARK)


# ==============================================================================
# Photo Studio Modal Panel UI (Tightened Margins + Centerpiece Polaroid!)
# ==============================================================================
static func resolve_frame_texture(fid: String) -> Texture2D:
	return PhotoStageCanvas.resolve_frame_texture(fid)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 12, 10))
	_build_ui()
	SignalBus.photo_taken.connect(func(_m: Dictionary) -> void:
		if visible:
			_refresh_shutter_hint()
			if active_tab == 1:
				_rebuild_album_grid()
	)
	refresh_view()


func _process(_delta: float) -> void:
	if visible and active_tab == 0:
		_refresh_shutter_hint()


func _build_ui() -> void:
	sub_viewport = SubViewport.new()
	sub_viewport.size = STAGE_SIZE
	sub_viewport.transparent_bg = false
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub_viewport)

	stage_canvas = PhotoStageCanvas.new()
	sub_viewport.add_child(stage_canvas)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 6)
	add_child(root_vb)

	# Compact Cozy Header
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK, CandyTheme.COCOA, 3, 16, 2, 12, 6))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title: Label = CandyTheme.make_label("兔兔糖果影棚与相册", 19, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(38.0, 32.0)
	CandyTheme.style_button(btn_close, CandyTheme.CREAM, CandyTheme.COCOA_DARK, 12, 3, 16)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Tabs
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_hb)

	btn_tab_studio = Button.new()
	btn_tab_studio.text = "拍立得影棚"
	btn_tab_studio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_studio.custom_minimum_size = Vector2(0.0, 34.0)
	btn_tab_studio.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(0)
	)
	tab_hb.add_child(btn_tab_studio)

	btn_tab_album = Button.new()
	btn_tab_album.text = "糖果相册 (0)"
	btn_tab_album.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_album.custom_minimum_size = Vector2(0.0, 34.0)
	btn_tab_album.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(1)
	)
	tab_hb.add_child(btn_tab_album)

	# === TAB 0: STUDIO ===
	tab_studio_root = VBoxContainer.new()
	tab_studio_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_studio_root.add_theme_constant_override("separation", 6)
	root_vb.add_child(tab_studio_root)

	# Bunny + Pose + Backdrop selectors
	var top_ctrl: HBoxContainer = HBoxContainer.new()
	top_ctrl.add_theme_constant_override("separation", 6)
	tab_studio_root.add_child(top_ctrl)

	var btn_prev_b: Button = Button.new()
	btn_prev_b.text = "◀"
	btn_prev_b.custom_minimum_size = Vector2(40.0, 34.0)
	CandyTheme.style_button(btn_prev_b, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 10, 2, 15)
	btn_prev_b.pressed.connect(_cycle_bunny.bind(-1))
	top_ctrl.add_child(btn_prev_b)

	lbl_bunny_title = CandyTheme.make_label("奶霜糖糖", 16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_bunny_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_ctrl.add_child(lbl_bunny_title)

	var btn_next_b: Button = Button.new()
	btn_next_b.text = "▶"
	btn_next_b.custom_minimum_size = Vector2(40.0, 34.0)
	CandyTheme.style_button(btn_next_b, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 10, 2, 15)
	btn_next_b.pressed.connect(_cycle_bunny.bind(1))
	top_ctrl.add_child(btn_next_b)

	btn_pose = Button.new()
	btn_pose.text = "表情: 软萌"
	btn_pose.custom_minimum_size = Vector2(0.0, 34.0)
	CandyTheme.style_pill_button(btn_pose, CandyTheme.STAR_YELLOW, true, 13)
	btn_pose.pressed.connect(_cycle_pose)
	top_ctrl.add_child(btn_pose)

	btn_bg = Button.new()
	btn_bg.text = "景: 糖果窗景"
	btn_bg.custom_minimum_size = Vector2(0.0, 34.0)
	CandyTheme.style_pill_button(btn_bg, CandyTheme.MINT, true, 13)
	btn_bg.pressed.connect(_cycle_backdrop)
	top_ctrl.add_child(btn_bg)

	# Enlarged Dramatic Polaroid Centerpiece (464x580 = exact 4:5 Polaroid ratio, >= 460x500!)
	var preview_center: CenterContainer = CenterContainer.new()
	preview_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_studio_root.add_child(preview_center)

	var preview_holder: PanelContainer = PanelContainer.new()
	preview_holder.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 16, 7, 5, 5))
	preview_center.add_child(preview_holder)

	preview_rect = TextureRect.new()
	preview_rect.texture = sub_viewport.get_texture()
	preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.custom_minimum_size = Vector2(464.0, 580.0)
	preview_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_rect.gui_input.connect(_on_preview_gui_input)
	preview_holder.add_child(preview_rect)

	flash_overlay = ColorRect.new()
	flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
	flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_rect.add_child(flash_overlay)

	# 4 Frame selector pills
	var frame_hb: HBoxContainer = HBoxContainer.new()
	frame_hb.add_theme_constant_override("separation", 6)
	tab_studio_root.add_child(frame_hb)
	for f_v in FRAMES:
		var f: Dictionary = f_v as Dictionary
		var fid: String = str(f["id"])
		var fb: Button = Button.new()
		fb.text = str(f["label"])
		fb.custom_minimum_size = Vector2(0.0, 34.0)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			selected_frame_id = fid
			_sync_stage_state()
			_update_frame_buttons()
		)
		frame_hb.add_child(fb)
		frame_buttons[fid] = fb

	# 6 Hand-Drawn Vector Sticker Toggle Buttons (replaces tiny OS emojis!)
	var stk_hb: HBoxContainer = HBoxContainer.new()
	stk_hb.add_theme_constant_override("separation", 6)
	tab_studio_root.add_child(stk_hb)
	var stk_lbl: Label = CandyTheme.make_label("贴纸(可拖):", 13, CandyTheme.COCOA_SOFT)
	stk_hb.add_child(stk_lbl)
	for sd_v in STICKER_DEFS:
		var sd: Dictionary = sd_v as Dictionary
		var sid: String = str(sd["id"])
		var def_pos: Vector2 = sd["default_pos"] as Vector2
		var sb: StickerIconButton = StickerIconButton.new(sid, str(sd["label"]))
		sb.pressed.connect(func() -> void:
			CandyTheme.play_sfx("pop")
			if active_stickers.has(sid):
				active_stickers.erase(sid)
			else:
				active_stickers[sid] = def_pos
			_sync_stage_state()
			_update_sticker_buttons()
		)
		stk_hb.add_child(sb)
		sticker_buttons[sid] = sb

	# Shutter row
	var shut_hb: HBoxContainer = HBoxContainer.new()
	shut_hb.add_theme_constant_override("separation", 10)
	tab_studio_root.add_child(shut_hb)

	lbl_reward_hint = CandyTheme.make_label("✨ 今日首拍双倍奖励！", 14, CandyTheme.COCOA_DARK)
	lbl_reward_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shut_hb.add_child(lbl_reward_hint)

	btn_shutter = Button.new()
	btn_shutter.text = "咔嚓拍照！"
	btn_shutter.custom_minimum_size = Vector2(210.0, 48.0)
	CandyTheme.style_button(btn_shutter, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 22, 3, 18)
	btn_shutter.pressed.connect(_on_shutter_pressed)
	shut_hb.add_child(btn_shutter)

	# === TAB 1: PHOTO ALBUM ===
	tab_album_root = VBoxContainer.new()
	tab_album_root.visible = false
	tab_album_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_album_root.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_album_root)

	var album_scroll: ScrollContainer = ScrollContainer.new()
	album_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	album_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_album_root.add_child(album_scroll)

	album_grid = GridContainer.new()
	album_grid.columns = 2
	album_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	album_grid.add_theme_constant_override("h_separation", 10)
	album_grid.add_theme_constant_override("v_separation", 10)
	album_scroll.add_child(album_grid)


func open_with_context(subtab: int = 0, bunny_uid: String = "") -> void:
	if not bunny_uid.is_empty():
		selected_bunny_uid = bunny_uid
	set_active_tab(subtab)


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, 1)
	tab_studio_root.visible = (active_tab == 0)
	tab_album_root.visible = (active_tab == 1)
	CandyTheme.style_pill_button(btn_tab_studio, CandyTheme.PINK, active_tab == 0, 15)
	CandyTheme.style_pill_button(btn_tab_album, CandyTheme.SKY, active_tab == 1, 15)
	refresh_view()


func refresh_view() -> void:
	_ensure_selected_bunny()
	var cnt: int = GameManager.photo_album.size() if GameManager != null else 0
	btn_tab_album.text = "糖果相册 (%d)" % cnt
	CandyTheme.style_pill_button(btn_tab_studio, CandyTheme.PINK, active_tab == 0, 15)
	CandyTheme.style_pill_button(btn_tab_album, CandyTheme.SKY, active_tab == 1, 15)
	_sync_stage_state()
	_update_frame_buttons()
	_update_sticker_buttons()
	_refresh_shutter_hint()
	if active_tab == 1:
		_rebuild_album_grid()


func _ensure_selected_bunny() -> void:
	if GameManager == null or GameManager.bunnies.is_empty():
		selected_bunny_uid = ""
		return
	if selected_bunny_uid.is_empty() or not GameManager.bunnies.has(selected_bunny_uid):
		selected_bunny_uid = str(GameManager.bunnies.keys()[0])


func _cycle_bunny(step: int) -> void:
	CandyTheme.play_sfx("click")
	if GameManager == null or GameManager.bunnies.is_empty():
		return
	var keys: Array = GameManager.bunnies.keys()
	var idx: int = keys.find(selected_bunny_uid)
	if idx < 0:
		idx = 0
	idx = (idx + step + keys.size()) % keys.size()
	selected_bunny_uid = str(keys[idx])
	_sync_stage_state()


func _cycle_pose() -> void:
	CandyTheme.play_sfx("click")
	var idx: int = 0
	for i in range(POSES.size()):
		if str((POSES[i] as Dictionary)["id"]) == selected_pose_id:
			idx = i
			break
	selected_pose_id = str((POSES[(idx + 1) % POSES.size()] as Dictionary)["id"])
	_sync_stage_state()


func _cycle_backdrop() -> void:
	CandyTheme.play_sfx("click")
	var idx: int = 0
	for i in range(BACKDROPS.size()):
		if str((BACKDROPS[i] as Dictionary)["id"]) == selected_backdrop_id:
			idx = i
			break
	selected_backdrop_id = str((BACKDROPS[(idx + 1) % BACKDROPS.size()] as Dictionary)["id"])
	_sync_stage_state()


func _get_pose_label(pid: String) -> String:
	for p_v in POSES:
		var pd: Dictionary = p_v as Dictionary
		if str(pd["id"]) == pid:
			return str(pd["label"])
	return "软萌"


func _get_backdrop_label(bid: String) -> String:
	for b_v in BACKDROPS:
		var bd: Dictionary = b_v as Dictionary
		if str(bd["id"]) == bid:
			return str(bd["label"])
	return "糖果窗景"


func _sync_stage_state() -> void:
	var bname: String = "奶霜糖糖"
	var breed_id: String = ""
	var pal: Dictionary = {"fur": Color("#FFF7EE"), "ear": CandyTheme.PINK_BRIGHT, "blush": Color("#F9A6C0"), "pattern": "upright"}
	if GameManager != null and not selected_bunny_uid.is_empty() and GameManager.bunnies.has(selected_bunny_uid):
		var b: Dictionary = GameManager.bunnies[selected_bunny_uid] as Dictionary
		bname = str(b.get("name", "奶霜糖糖"))
		breed_id = str(b.get("breed_id", ""))
		if DataRegistry != null:
			pal = CandyTheme.get_breed_palette(DataRegistry.get_breed_def(breed_id))
	lbl_bunny_title.text = bname
	if btn_pose != null:
		btn_pose.text = "表情·%s" % _get_pose_label(selected_pose_id)
	if btn_bg != null:
		btn_bg.text = "景·%s" % _get_backdrop_label(selected_backdrop_id)

	stage_canvas.bunny_name = bname
	stage_canvas.breed_id = breed_id
	stage_canvas.breed_pal = pal
	stage_canvas.frame_id = selected_frame_id
	stage_canvas.pose_id = selected_pose_id
	stage_canvas.backdrop_id = selected_backdrop_id
	stage_canvas.stickers = active_stickers.duplicate()
	stage_canvas.queue_redraw()


func _update_frame_buttons() -> void:
	for f_v in FRAMES:
		var f: Dictionary = f_v as Dictionary
		var fid: String = str(f["id"])
		var btn_col: Color = f.get("color", CandyTheme.LAVENDER) as Color
		CandyTheme.style_pill_button(frame_buttons[fid] as Button, btn_col, fid == selected_frame_id, 13)


func _update_sticker_buttons() -> void:
	for sd_v in STICKER_DEFS:
		var sd: Dictionary = sd_v as Dictionary
		var sid: String = str(sd["id"])
		var sb: StickerIconButton = sticker_buttons[sid] as StickerIconButton
		sb.set_active_sticker(active_stickers.has(sid))


func _refresh_shutter_hint() -> void:
	if GameManager == null:
		return
	if not bool(GameManager.daily_first_photo_claimed):
		lbl_reward_hint.text = "✨ 今日首拍双倍装饰点 (2x)！"
	elif float(GameManager.photo_cooldown_left) > 0.5:
		lbl_reward_hint.text = "可随时留念（奖励冷却：%s）" % CandyTheme.format_duration(float(GameManager.photo_cooldown_left))
	else:
		lbl_reward_hint.text = "✨ 拍照可获得装饰点奖励！"


func _on_preview_gui_input(event: InputEvent) -> void:
	var rsize: Vector2 = preview_rect.size
	if rsize.x <= 1.0 or rsize.y <= 1.0:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var sp: Vector2 = Vector2(mb.position.x / rsize.x * float(STAGE_SIZE.x), mb.position.y / rsize.y * float(STAGE_SIZE.y))
				var best_id: String = ""
				var best_d: float = 48.0
				for sid in active_stickers.keys():
					var d: float = (active_stickers[sid] as Vector2).distance_to(sp)
					if d < best_d:
						best_d = d
						best_id = str(sid)
				_dragging_sticker_id = best_id
			else:
				_dragging_sticker_id = ""
	elif event is InputEventMouseMotion and not _dragging_sticker_id.is_empty():
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var sp: Vector2 = Vector2(
			clampf(mm.position.x / rsize.x * float(STAGE_SIZE.x), 48.0, float(STAGE_SIZE.x) - 48.0),
			clampf(mm.position.y / rsize.y * float(STAGE_SIZE.y), 48.0, float(STAGE_SIZE.y) - 86.0)
		)
		active_stickers[_dragging_sticker_id] = sp
		_sync_stage_state()


func _on_shutter_pressed() -> void:
	if _capturing:
		return
	_capturing = true
	CandyTheme.play_sfx("shutter")

	flash_overlay.color = Color(1.0, 1.0, 1.0, 0.92)
	var tw: Tween = create_tween()
	tw.tween_property(flash_overlay, "color:a", 0.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	stage_canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw

	DirAccess.make_dir_recursive_absolute("user://photos")
	var ts: int = int(Time.get_unix_time_from_system())
	var save_path: String = "user://photos/photo_%d_%d.png" % [ts, randi() % 900 + 100]
	var img: Image = sub_viewport.get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(save_path)

	if GameManager != null:
		GameManager.record_photo(save_path, selected_bunny_uid, selected_frame_id)
	SignalBus.toast_message.emit("✨ 咔嚓！照片已保存到糖果相册～")
	_capturing = false
	refresh_view()


func _rebuild_album_grid() -> void:
	for c in album_grid.get_children():
		c.queue_free()
	if GameManager == null:
		return
	var album: Array = GameManager.photo_album
	if album.is_empty():
		var empty: Label = CandyTheme.make_label("相册还是空空的呢！\n快去拍一张可爱的拍立得留念吧～", 16, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		album_grid.add_child(empty)
		return

	for i in range(album.size() - 1, -1, -1):
		var meta: Dictionary = album[i] as Dictionary
		_add_album_card(meta)


func _add_album_card(meta: Dictionary) -> void:
	var path: String = str(meta.get("path", ""))
	var bname: String = str(meta.get("bunny_name", "糖果兔"))
	var season: String = str(meta.get("season_cn", meta.get("season", "")))
	var weather: String = str(meta.get("weather_cn", meta.get("weather", "")))
	var time_s: String = str(meta.get("time_str", ""))

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 16, 4, 8, 8))
	album_grid.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var tex_rect: TextureRect = TextureRect.new()
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tex_rect.custom_minimum_size = Vector2(0.0, 220.0)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var loaded_tex: Texture2D = _load_user_png(path)
	if loaded_tex != null:
		tex_rect.texture = loaded_tex
	vb.add_child(tex_rect)

	vb.add_child(CandyTheme.make_label(bname, 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(CandyTheme.make_label("%s · %s · %s" % [season, weather, time_s], 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))

	var btn_view: Button = Button.new()
	btn_view.text = "查看大图"
	CandyTheme.style_pill_button(btn_view, CandyTheme.MINT, true, 12)
	btn_view.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_open_lightbox(loaded_tex, bname, "%s · %s · %s" % [season, weather, time_s])
	)
	vb.add_child(btn_view)


func _load_user_png(path: String) -> Texture2D:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.new()
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	return null


func _open_lightbox(tex: Texture2D, title_s: String, sub_s: String) -> void:
	if _lightbox != null and is_instance_valid(_lightbox):
		_lightbox.queue_free()
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.20, 0.13, 0.09, 0.72)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	_lightbox = overlay

	var cc: CenterContainer = CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)

	var frame: PanelContainer = PanelContainer.new()
	frame.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 4, 22, 8, 16, 16))
	cc.add_child(frame)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	frame.add_child(vb)

	var tr: TextureRect = TextureRect.new()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.texture = tex
	tr.custom_minimum_size = Vector2(420.0, 525.0)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vb.add_child(tr)

	vb.add_child(CandyTheme.make_label("%s  (%s)" % [title_s, sub_s], 16, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var btn_c: Button = Button.new()
	btn_c.text = "收起照片"
	CandyTheme.style_button(btn_c, CandyTheme.PINK, CandyTheme.COCOA_DARK, 14, 3, 16)
	btn_c.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		overlay.queue_free()
	)
	vb.add_child(btn_c)
