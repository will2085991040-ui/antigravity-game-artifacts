extends PanelContainer

## Bunny Personal Room Decorator + 6-Hour Refreshing Furniture Shop + P&S Showroom Try-On Cart
## 5-slot P&S furniture architecture: wp (墙纸), fl (地板), fo (大件 — incl. interactive Arcade Console!),
## wo (墙饰), de (摆件). Includes live TimeWeatherManager window sky, interactive bunny,
## and live Furniture Shop Try-On Preview Cart (试摆预览 + 一键结算购买并装备!).

signal close_requested()
signal open_arcade_requested(tab_idx: int)

const SLOTS: Array = [
	{"id": "wp", "label": "墙纸"},
	{"id": "fl", "label": "地板"},
	{"id": "fo", "label": "大件"},
	{"id": "wo", "label": "墙饰"},
	{"id": "de", "label": "摆件"},
]

var active_tab: int = 0
var selected_bunny_uid: String = ""
var active_slot: String = "fo"

# P&S Furniture Showroom Try-On Cart: slot ("wp"|"fl"|"fo"|"wo"|"de") -> furniture_id (String)
var tryon_cart: Dictionary = {}

var btn_tab_room: Button
var btn_tab_shop: Button
var lbl_decor_pts: Label
var lbl_bunny_name: Label
var tab_room_root: VBoxContainer
var tab_shop_root: VBoxContainer
var room_canvas: RoomDioramaCanvas
var slot_buttons: Dictionary = {}
var inv_grid: GridContainer
var btn_quick_arcade: Button
var lbl_shop_timer: Label
var btn_ad_refresh: Button
var tryon_cart_bar: PanelContainer
var lbl_tryon_summary: Label
var btn_tryon_clear: Button
var btn_tryon_checkout: Button
var shop_grid: GridContainer
var _timer_accum: float = 0.0


class FurnitureMiniIcon extends Control:
	var fdef: Dictionary = {}

	static func _load_tex(path: String) -> Texture2D:
		var tex: Texture2D = CandyTheme.load_art_texture(path)
		if tex == null:
			tex = CandyDraw.try_load_art(path)
		return tex

	static func resolve_furniture_texture(item_id: String, slot: String = "") -> Texture2D:
		if item_id.is_empty():
			return null
		var s: String = slot
		if s.is_empty() and item_id.length() >= 3 and item_id[2] == "_":
			var prefix: String = item_id.substr(0, 2)
			if prefix in ["wp", "fl", "fo", "wo", "de"]:
				s = prefix
		if not s.is_empty():
			var nested: Texture2D = _load_tex("res://assets/art/furniture/%s/%s.png" % [s, item_id])
			if nested != null:
				return nested
		return _load_tex("res://assets/art/furniture/%s.png" % item_id)

	static func draw_tex_fit(ci: CanvasItem, tex: Texture2D, box: Rect2, align_bottom: bool = false, mod: Color = Color.WHITE) -> void:
		var ts: Vector2 = tex.get_size()
		if ts.x <= 0.0 or ts.y <= 0.0:
			return
		var sc: float = minf(box.size.x / ts.x, box.size.y / ts.y)
		var draw_sz: Vector2 = ts * sc
		var px: float = box.position.x + (box.size.x - draw_sz.x) * 0.5
		var py: float = (box.position.y + box.size.y - draw_sz.y) if align_bottom else (box.position.y + (box.size.y - draw_sz.y) * 0.5)
		ci.draw_texture_rect(tex, Rect2(Vector2(px, py), draw_sz), false, mod)

	func _init(def: Dictionary, px: float = 54.0) -> void:
		fdef = def
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var fid: String = str(fdef.get("id", ""))
		var slot: String = str(fdef.get("slot", "fo"))
		var tex: Texture2D = resolve_furniture_texture(fid, slot)
		if tex != null:
			draw_tex_fit(self, tex, Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)))
			return
		var col: Color = CandyTheme.parse_color(fdef.get("color_hex", "#FAD4E2"), CandyTheme.PINK)
		var acc: Color = CandyTheme.parse_color(fdef.get("accent_hex", "#DCECE5"), CandyTheme.MINT)
		var is_arc: bool = bool(fdef.get("is_arcade_console", false))
		var r: Rect2 = Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 12, 0, 0, 0), r)

		if is_arc:
			draw_rect(Rect2(r.position + Vector2(10.0, 5.0), Vector2(r.size.x - 20.0, r.size.y - 10.0)), col)
			draw_rect(Rect2(r.position + Vector2(10.0, 5.0), Vector2(r.size.x - 20.0, r.size.y - 10.0)), CandyTheme.COCOA, false, 2.2)
			draw_rect(Rect2(r.position + Vector2(14.0, 11.0), Vector2(r.size.x - 28.0, 15.0)), Color("#2D3A58"))
			draw_circle(r.position + Vector2(20.0, 32.0), 3.0, CandyTheme.STAR_YELLOW)
			draw_circle(r.position + Vector2(30.0, 32.0), 2.5, CandyTheme.PINK_DEEP)
		elif slot == "wp":
			for i in range(4):
				var sx: float = r.position.x + 5.0 + float(i) * (r.size.x - 10.0) / 4.0
				draw_rect(Rect2(Vector2(sx, r.position.y + 5.0), Vector2((r.size.x - 10.0) / 4.0, r.size.y - 10.0)), col if i % 2 == 0 else acc)
		elif slot == "fl":
			for row in range(3):
				for col_i in range(3):
					var cw: float = (r.size.x - 10.0) / 3.0
					var ch: float = (r.size.y - 10.0) / 3.0
					var p: Vector2 = r.position + Vector2(5.0 + float(col_i) * cw, 5.0 + float(row) * ch)
					draw_rect(Rect2(p, Vector2(cw, ch)), col if (row + col_i) % 2 == 0 else acc)
		elif slot == "wo":
			var c: Vector2 = r.get_center()
			draw_rect(Rect2(c - Vector2(14.0, 10.0), Vector2(28.0, 20.0)), col)
			draw_rect(Rect2(c - Vector2(14.0, 10.0), Vector2(28.0, 20.0)), CandyTheme.COCOA, false, 2.2)
			CandyTheme.draw_heart_shape(self, c, 7.0, acc, CandyTheme.COCOA, 1.5)
		elif slot == "de":
			var c: Vector2 = r.get_center()
			CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, 4.0), 12.0, col, CandyTheme.COCOA, 2.2)
			CandyTheme.draw_star_shape(self, c + Vector2(0.0, -10.0), 8.0, 4.0, 5, acc, CandyTheme.COCOA, 1.6)
		else:
			var c: Vector2 = r.get_center()
			draw_rect(Rect2(c - Vector2(16.0, 6.0), Vector2(32.0, 16.0)), col)
			draw_rect(Rect2(c - Vector2(16.0, 6.0), Vector2(32.0, 16.0)), CandyTheme.COCOA, false, 2.2)
			draw_rect(Rect2(c - Vector2(14.0, 13.0), Vector2(28.0, 9.0)), acc)
			draw_rect(Rect2(c - Vector2(14.0, 13.0), Vector2(28.0, 9.0)), CandyTheme.COCOA, false, 2.0)


class RoomDioramaCanvas extends Control:
	signal arcade_clicked()
	signal preview_arcade_tapped()
	signal bunny_tapped()

	var bunny_data: Dictionary = {}
	var breed_pal: Dictionary = {}
	var equipped_defs: Dictionary = {} # slot -> Dictionary
	var preview_slots: Dictionary = {} # slot -> true when showing unowned showroom preview
	var _t: float = 0.0
	var _bunny_x_ratio: float = 0.44
	var _bunny_dir: float = 1.0
	var _speech_text: String = ""
	var _speech_timer: float = 0.0
	var _hearts: Array = []
	var _arcade_rect: Rect2 = Rect2()
	var _bunny_rect: Rect2 = Rect2()

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(0, 330)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		clip_contents = true

	func set_room_state(b_data: Dictionary, pal: Dictionary, eq_defs: Dictionary, prev_slots: Dictionary = {}) -> void:
		bunny_data = b_data
		breed_pal = pal
		equipped_defs = eq_defs
		preview_slots = prev_slots
		queue_redraw()

	func trigger_happy_reaction(msg: String) -> void:
		_speech_text = msg
		_speech_timer = 2.6
		var bx: float = size.x * _bunny_x_ratio
		var by: float = size.y * 0.68
		for _i in range(5):
			_hearts.append({
				"pos": Vector2(bx + randf_range(-28.0, 28.0), by - 36.0 + randf_range(-10.0, 10.0)),
				"vel": Vector2(randf_range(-18.0, 18.0), randf_range(-52.0, -32.0)),
				"alpha": 1.0,
			})
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		_bunny_x_ratio += _bunny_dir * delta * 0.045
		if _bunny_x_ratio > 0.62:
			_bunny_x_ratio = 0.62
			_bunny_dir = -1.0
		elif _bunny_x_ratio < 0.28:
			_bunny_x_ratio = 0.28
			_bunny_dir = 1.0
		if _speech_timer > 0.0:
			_speech_timer -= delta
		for i in range(_hearts.size() - 1, -1, -1):
			var h: Dictionary = _hearts[i] as Dictionary
			h["pos"] = (h["pos"] as Vector2) + (h["vel"] as Vector2) * delta
			h["alpha"] = float(h["alpha"]) - delta * 0.65
			if float(h["alpha"]) <= 0.0:
				_hearts.remove_at(i)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var p: Vector2 = mb.position
				if _arcade_rect.size.x > 1.0 and _arcade_rect.has_point(p):
					if bool(preview_slots.get("fo", false)):
						CandyTheme.play_sfx("click")
						trigger_happy_reaction("👀 试摆预览中！结算买下就能玩街机啦～")
						preview_arcade_tapped.emit()
					else:
						CandyTheme.play_sfx("pop")
						arcade_clicked.emit()
					accept_event()
					return
				if _bunny_rect.has_point(p):
					CandyTheme.play_sfx("pop")
					var lines: Array[String] = ["好喜欢软软的兔房呀！", "一起玩糖果游戏机吧～", "今天也是甜蜜的一天！", "摆件好可爱，贴贴～"]
					trigger_happy_reaction(lines[randi() % lines.size()])
					bunny_tapped.emit()
					accept_event()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		var wall_h: float = h * 0.66
		var floor_y: float = wall_h

		# 1. Wallpaper (wp)
		var wp: Dictionary = equipped_defs.get("wp", {}) as Dictionary
		var wp_col: Color = CandyTheme.parse_color(wp.get("color_hex", "#DCECE5"), CandyTheme.MINT)
		var wp_acc: Color = CandyTheme.parse_color(wp.get("accent_hex", "#FFF7EA"), CandyTheme.CREAM)
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, wall_h)), wp_col)
		var wp_tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(str(wp.get("id", "")), "wp")
		if wp_tex != null:
			# Crop the pure watercolor pattern interior from the 256x256 wallpaper swatch & tile seamlessly across the wall
			var wts: Vector2 = wp_tex.get_size()
			var src_rect: Rect2 = Rect2(wts.x * 0.24, wts.y * 0.30, wts.x * 0.52, wts.y * 0.46)
			var tile_w: float = 112.0
			var tile_h: float = 100.0
			var usable_h: float = maxf(10.0, wall_h - 30.0)
			var ty: float = 0.0
			while ty < usable_h:
				var th: float = minf(tile_h, usable_h - ty)
				var tx: float = 0.0
				while tx < w:
					var tw: float = minf(tile_w, w - tx)
					var sub_src: Rect2 = Rect2(src_rect.position, Vector2(src_rect.size.x * (tw / tile_w), src_rect.size.y * (th / tile_h)))
					draw_texture_rect_region(wp_tex, Rect2(Vector2(tx, ty), Vector2(tw, th)), sub_src, Color(1.0, 1.0, 1.0, 0.92))
					tx += tile_w
				ty += tile_h
		else:
			var stripe_w: float = 34.0
			var num_s: int = int(ceil(w / stripe_w))
			for i in range(num_s):
				if i % 2 == 0:
					draw_rect(Rect2(Vector2(float(i) * stripe_w, 0.0), Vector2(stripe_w, wall_h)), wp_acc.lerp(wp_col, 0.55))

		# Cozy wainscoting & trim
		draw_rect(Rect2(Vector2(0.0, wall_h - 30.0), Vector2(w, 30.0)), CandyTheme.CREAM_ALT)
		draw_line(Vector2(0.0, wall_h - 30.0), Vector2(w, wall_h - 30.0), CandyTheme.COCOA, 3.0)

		# 2. Live TimeWeatherManager Arched Window
		var win_h: float = clampf(wall_h * 0.60, 88.0, 122.0)
		_draw_cozy_window(Rect2(Vector2(w * 0.13, 24.0), Vector2(118.0, win_h)))

		# 3. Floor (fl)
		var fl: Dictionary = equipped_defs.get("fl", {}) as Dictionary
		var fl_col: Color = CandyTheme.parse_color(fl.get("color_hex", "#E5C39C"), Color("#E5C39C"))
		var fl_acc: Color = CandyTheme.parse_color(fl.get("accent_hex", "#D6A577"), CandyTheme.CARAMEL)
		draw_rect(Rect2(Vector2(0.0, floor_y), Vector2(w, h - floor_y)), fl_col)
		for py_i in range(4):
			var ly: float = floor_y + float(py_i) * ((h - floor_y) / 4.0)
			draw_line(Vector2(0.0, ly), Vector2(w, ly), fl_acc, 2.0)
		draw_line(Vector2(0.0, floor_y), Vector2(w, floor_y), CandyTheme.COCOA, 3.5)
		var fl_tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(str(fl.get("id", "")), "fl")
		if fl_tex != null:
			# Render the isometric flooring tile / woven rug PNG cleanly on the room floor beneath the bunny
			var fl_h: float = maxf(54.0, (h - floor_y) - 10.0)
			var fl_w: float = minf(w * 0.58, fl_h * 2.35)
			var fl_rect: Rect2 = Rect2(Vector2(w * 0.45 - fl_w * 0.5, floor_y + 5.0), Vector2(fl_w, fl_h))
			draw_texture_rect(fl_tex, fl_rect, false)
		else:
			CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.45, floor_y + (h - floor_y) * 0.54), w * 0.25, 30.0, 0.0, CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 2.5)
			CandyTheme.draw_ellipse_filled(self, Vector2(w * 0.45, floor_y + (h - floor_y) * 0.54), w * 0.20, 21.0, 0.0, CandyTheme.CREAM, CandyTheme.PINK_DEEP, 1.8)

		# 4. Wall Decor (wo)
		var wo: Dictionary = equipped_defs.get("wo", {}) as Dictionary
		if not wo.is_empty():
			var wo_pos: Vector2 = Vector2(w * 0.60, clampf(wall_h * 0.42, 62.0, 86.0))
			_draw_wall_decor(wo, wo_pos)
			if bool(preview_slots.get("wo", false)):
				_draw_preview_sparkle(wo_pos + Vector2(42.0, -30.0))

		# 5. Floor Furniture (fo) — grounded well below baseboard onto floor shadow
		_arcade_rect = Rect2()
		var fo: Dictionary = equipped_defs.get("fo", {}) as Dictionary
		if not fo.is_empty():
			var fo_pos: Vector2 = Vector2(w * 0.77, floor_y + 44.0)
			_draw_floor_furniture(fo, fo_pos, bool(preview_slots.get("fo", false)))
			if bool(preview_slots.get("fo", false)):
				_draw_preview_sparkle(fo_pos + Vector2(54.0, -96.0))

		# 6. Small Decor (de) — grounded cleanly on floor shadow with natural bunny-scale proportions
		var de: Dictionary = equipped_defs.get("de", {}) as Dictionary
		if not de.is_empty():
			var de_pos: Vector2 = Vector2(w * 0.17, floor_y + 48.0)
			_draw_small_decor(de, de_pos)
			if bool(preview_slots.get("de", false)):
				_draw_preview_sparkle(de_pos + Vector2(30.0, -68.0))

		# 7. Hero Bunny inside room
		var b_pos: Vector2 = Vector2(w * _bunny_x_ratio, floor_y + 24.0)
		_bunny_rect = Rect2(b_pos - Vector2(44.0, 68.0), Vector2(88.0, 106.0))
		var fur_c: Color = breed_pal.get("fur", Color("#FFF7EE")) as Color
		var ear_c: Color = breed_pal.get("ear", CandyTheme.PINK_BRIGHT) as Color
		var blush_c: Color = breed_pal.get("blush", Color("#F9A6C0")) as Color
		var ear_st: String = str(breed_pal.get("pattern", "upright"))
		var expr: String = "smile" if _speech_timer > 0.0 else "happy"
		CandyTheme.draw_cute_bunny(self, b_pos, 1.12, fur_c, ear_c, blush_c, expr, CandyTheme.PINK, _t, true, ear_st)

		# Speech bubble when tapped / trying on furniture
		if _speech_timer > 0.0 and not _speech_text.is_empty():
			var bubble_w: float = clampf(float(_speech_text.length()) * 15.0 + 30.0, 130.0, 290.0)
			var br: Rect2 = Rect2(Vector2(clampf(b_pos.x - bubble_w * 0.5, 12.0, w - bubble_w - 12.0), maxf(10.0, b_pos.y - 102.0)), Vector2(bubble_w, 32.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 0, 0), br)
			draw_string(CandyTheme.get_font(), Vector2(br.position.x, br.position.y + 21.0), _speech_text, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 13, CandyTheme.COCOA_DARK)

		# Floating hearts
		for h_v in _hearts:
			var h_item: Dictionary = h_v as Dictionary
			var hp: Vector2 = h_item["pos"] as Vector2
			var ha: float = float(h_item["alpha"])
			CandyTheme.draw_heart_shape(self, hp, 9.0, Color(CandyTheme.PINK_DEEP.r, CandyTheme.PINK_DEEP.g, CandyTheme.PINK_DEEP.b, ha), Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, ha), 1.6)

		# Live Showroom Try-On Badge when previewing unowned furniture!
		if not preview_slots.is_empty():
			var badge_w: float = 176.0
			var badge_r: Rect2 = Rect2(Vector2(w - badge_w - 12.0, 10.0), Vector2(badge_w, 28.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 2, 0, 0), badge_r)
			draw_string(CandyTheme.get_font(), Vector2(badge_r.position.x, badge_r.position.y + 19.0), "👀 试摆预览中 (%d件)" % preview_slots.size(), HORIZONTAL_ALIGNMENT_CENTER, badge_r.size.x, 13, CandyTheme.COCOA_DARK)

		# Outer cocoa frame border (golden tint when showroom try-on is active)
		var frame_col: Color = CandyTheme.STAR_GOLD if not preview_slots.is_empty() else CandyTheme.COCOA
		draw_rect(Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)), frame_col, false, 4.0)

	func _draw_preview_sparkle(pos: Vector2) -> void:
		var sc: float = 9.0 + sin(_t * 6.0) * 2.5
		CandyTheme.draw_star_shape(self, pos, sc, sc * 0.45, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.6, _t * 2.0)

	func _draw_cozy_window(rect: Rect2) -> void:
		var is_night: bool = TimeWeatherManager.is_night() if TimeWeatherManager != null else false
		var weather: String = str(TimeWeatherManager.weather) if TimeWeatherManager != null else "sunny"
		var sky_top: Color = Color("#343E6B") if is_night else (Color("#9BB8CE") if weather == "rainy" else Color("#BBE3FA"))
		var sky_bot: Color = Color("#5A6496") if is_night else (Color("#C7D9E6") if weather == "rainy" else Color("#E9F7FF"))
		var sky_pts := PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		])
		draw_polygon(sky_pts, PackedColorArray([sky_top, sky_top, sky_bot, sky_bot]))
		if is_night:
			CandyTheme.draw_outlined_circle(self, rect.position + Vector2(84.0, 30.0), 13.0, CandyTheme.STAR_YELLOW, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_star_shape(self, rect.position + Vector2(30.0, 28.0), 5.5, 2.4, 4, CandyTheme.WHITE, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_star_shape(self, rect.position + Vector2(52.0, 46.0), 4.5, 1.8, 4, CandyTheme.STAR_YELLOW, Color.TRANSPARENT, 0.0)
		else:
			CandyTheme.draw_outlined_circle(self, rect.position + Vector2(84.0, 30.0), 14.0, CandyTheme.STAR_YELLOW, CandyTheme.STAR_GOLD, 2.0)
			CandyTheme.draw_cloud_icon(self, rect.position + Vector2(42.0, 48.0), 16.0, CandyTheme.WHITE)
		if weather == "rainy":
			for i in range(6):
				var rx: float = rect.position.x + 16.0 + float(i) * 17.0
				var ry: float = rect.position.y + fmod(_t * 70.0 + float(i) * 23.0, maxf(10.0, rect.size.y - 14.0))
				draw_line(Vector2(rx, ry), Vector2(rx - 4.0, ry + 11.0), Color("#E3F4FF"), 2.0)
		elif weather == "snowy":
			for i in range(8):
				var sx: float = rect.position.x + 12.0 + float(i) * 13.0 + sin(_t * 2.0 + float(i)) * 5.0
				var sy: float = rect.position.y + fmod(_t * 28.0 + float(i) * 19.0, maxf(10.0, rect.size.y - 10.0))
				draw_circle(Vector2(sx, sy), 2.8, CandyTheme.WHITE)
		# Soft cream cross mullions
		draw_line(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y), Vector2(rect.position.x + rect.size.x * 0.5, rect.end.y), CandyTheme.CREAM, 5.0)
		draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.54), Vector2(rect.end.x, rect.position.y + rect.size.y * 0.54), CandyTheme.CREAM, 5.0)
		# Draped pastel curtains on left & right inside frame
		var curt_l := PackedVector2Array([
			rect.position + Vector2(2.0, 2.0),
			rect.position + Vector2(28.0, 2.0),
			rect.position + Vector2(18.0, rect.size.y * 0.48),
			rect.position + Vector2(26.0, rect.size.y - 2.0),
			rect.position + Vector2(2.0, rect.size.y - 2.0),
		])
		var curt_r := PackedVector2Array([
			Vector2(rect.end.x - 2.0, rect.position.y + 2.0),
			Vector2(rect.end.x - 28.0, rect.position.y + 2.0),
			Vector2(rect.end.x - 18.0, rect.position.y + rect.size.y * 0.48),
			Vector2(rect.end.x - 26.0, rect.end.y - 2.0),
			Vector2(rect.end.x - 2.0, rect.end.y - 2.0),
		])
		draw_colored_polygon(curt_l, Color("#FFF7EE", 0.92))
		draw_polyline(curt_l, CandyTheme.COCOA, 2.0, true)
		draw_colored_polygon(curt_r, Color("#FFF7EE", 0.92))
		draw_polyline(curt_r, CandyTheme.COCOA, 2.0, true)
		CandyTheme.draw_ribbon_bow(self, rect.position + Vector2(15.0, rect.size.y * 0.50), 5.5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA)
		CandyTheme.draw_ribbon_bow(self, Vector2(rect.end.x - 15.0, rect.position.y + rect.size.y * 0.50), 5.5, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA)
		# Rounded storybook wooden frame + curved sill
		draw_style_box(CandyTheme.make_panel_style(Color.TRANSPARENT, CandyTheme.CREAM, 6, 12, 0, 0, 0), rect.grow(2.0))
		draw_style_box(CandyTheme.make_panel_style(Color.TRANSPARENT, CandyTheme.COCOA, 3, 12, 0, 0, 0), rect.grow(3.0))
		var sill := Rect2(Vector2(rect.position.x - 10.0, rect.end.y), Vector2(rect.size.x + 20.0, 11.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 6, 2, 0, 0), sill)

	func _draw_wall_decor(wo: Dictionary, pos: Vector2) -> void:
		var fid: String = str(wo.get("id", ""))
		var tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(fid, "wo")
		if tex != null:
			FurnitureMiniIcon.draw_tex_fit(self, tex, Rect2(pos - Vector2(52.0, 46.0), Vector2(104.0, 92.0)))
			return
		var col: Color = CandyTheme.parse_color(wo.get("color_hex", "#FAD4E2"), CandyTheme.PINK)
		var acc: Color = CandyTheme.parse_color(wo.get("accent_hex", "#FFE28A"), CandyTheme.STAR_YELLOW)
		draw_line(pos + Vector2(-70.0, -30.0), pos + Vector2(70.0, -30.0), CandyTheme.COCOA, 2.4)
		for i in range(5):
			var fx: float = pos.x - 54.0 + float(i) * 27.0
			var tri: PackedVector2Array = PackedVector2Array([Vector2(fx - 10.0, pos.y - 30.0), Vector2(fx + 10.0, pos.y - 30.0), Vector2(fx, pos.y - 12.0)])
			draw_colored_polygon(tri, col if i % 2 == 0 else acc)
			var cl: PackedVector2Array = PackedVector2Array(tri)
			cl.append(tri[0])
			draw_polyline(cl, CandyTheme.COCOA, 1.8)
		var frame: Rect2 = Rect2(pos + Vector2(-34.0, -4.0), Vector2(68.0, 48.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 3, 10, 2, 0, 0), frame)
		CandyTheme.draw_heart_shape(self, frame.get_center(), 13.0, col, CandyTheme.COCOA, 2.0)

	func _draw_floor_furniture(fo: Dictionary, anchor: Vector2, is_preview: bool = false) -> void:
		var fid: String = str(fo.get("id", ""))
		var col: Color = CandyTheme.parse_color(fo.get("color_hex", "#F9B8CE"), CandyTheme.PINK_BRIGHT)
		var acc: Color = CandyTheme.parse_color(fo.get("accent_hex", "#DCECE5"), CandyTheme.MINT)
		var is_arc: bool = bool(fo.get("is_arcade_console", false))

		if is_arc:
			var cab: Rect2 = Rect2(anchor + Vector2(-44.0, -118.0), Vector2(88.0, 128.0))
			_arcade_rect = cab.grow(10.0)
			CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 12.0), 46.0, 10.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
			var arc_tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(fid, "fo")
			if arc_tex != null:
				FurnitureMiniIcon.draw_tex_fit(self, arc_tex, Rect2(anchor + Vector2(-60.0, -120.0), Vector2(120.0, 130.0)), true)
			else:
				draw_style_box(CandyTheme.make_panel_style(col, CandyTheme.COCOA, 3, 16, 0, 0, 0), cab)
				var marq: Rect2 = Rect2(cab.position + Vector2(8.0, 8.0), Vector2(cab.size.x - 16.0, 20.0))
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2, 8, 0, 0, 0), marq)
				draw_string(CandyTheme.get_font(), Vector2(marq.position.x, marq.position.y + 15.0), "CANDY", HORIZONTAL_ALIGNMENT_CENTER, marq.size.x, 11, CandyTheme.COCOA_DARK)
				var scr: Rect2 = Rect2(cab.position + Vector2(10.0, 34.0), Vector2(cab.size.x - 20.0, 44.0))
				draw_style_box(CandyTheme.make_panel_style(Color("#2D3B5E"), CandyTheme.COCOA, 2, 8, 0, 0, 0), scr)
				var cy: float = scr.get_center().y + sin(_t * 5.0) * 5.0
				CandyTheme.draw_star_shape(self, Vector2(scr.get_center().x - 14.0, cy), 8.0, 3.5, 5, CandyTheme.STAR_YELLOW, Color.TRANSPARENT, 0.0)
				draw_circle(Vector2(scr.get_center().x + 14.0, scr.get_center().y - sin(_t * 5.0) * 5.0), 6.0, CandyTheme.PINK_BRIGHT)
				draw_rect(Rect2(cab.position + Vector2(6.0, 82.0), Vector2(cab.size.x - 12.0, 14.0)), acc)
				draw_rect(Rect2(cab.position + Vector2(6.0, 82.0), Vector2(cab.size.x - 12.0, 14.0)), CandyTheme.COCOA, false, 2.0)
				draw_circle(cab.position + Vector2(22.0, 88.0), 5.0, CandyTheme.PINK_DEEP)
				draw_circle(cab.position + Vector2(52.0, 89.0), 4.0, CandyTheme.STAR_GOLD)
				draw_circle(cab.position + Vector2(65.0, 89.0), 4.0, CandyTheme.MINT_DARK)
			var bob: float = sin(_t * 4.0) * 3.5
			var pr: Rect2 = Rect2(Vector2(cab.get_center().x - 56.0, cab.position.y - 30.0 + bob), Vector2(112.0, 24.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.SKY if is_preview else CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2, 0, 0), pr)
			draw_string(CandyTheme.get_font(), Vector2(pr.position.x, pr.position.y + 17.0), "👀 试摆预览" if is_preview else "🎮 点我游玩!", HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 12, CandyTheme.COCOA_DARK)
			return

		var tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(fid, "fo")
		if tex != null:
			# Oversize box & sink bottom by ~24px to compensate for 256px sticker transparent margin so base sits flush ON shadow!
			CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 8.0), 66.0, 12.5, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
			FurnitureMiniIcon.draw_tex_fit(self, tex, Rect2(anchor + Vector2(-84.0, -124.0), Vector2(168.0, 158.0)), true)
			return

		CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 14.0), 54.0, 11.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
		draw_style_box(CandyTheme.make_panel_style(col, CandyTheme.COCOA, 3, 18, 0, 0, 0), Rect2(anchor + Vector2(-50.0, -58.0), Vector2(100.0, 44.0)))
		draw_style_box(CandyTheme.make_panel_style(acc, CandyTheme.COCOA, 3, 14, 0, 0, 0), Rect2(anchor + Vector2(-54.0, -26.0), Vector2(108.0, 32.0)))
		draw_rect(Rect2(anchor + Vector2(-44.0, 4.0), Vector2(10.0, 12.0)), CandyTheme.CARAMEL_DEEP)
		draw_rect(Rect2(anchor + Vector2(34.0, 4.0), Vector2(10.0, 12.0)), CandyTheme.CARAMEL_DEEP)
		CandyTheme.draw_ribbon_bow(self, anchor + Vector2(0.0, -45.0), 9.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA)

	func _draw_small_decor(de: Dictionary, anchor: Vector2) -> void:
		var fid: String = str(de.get("id", ""))
		var tex: Texture2D = FurnitureMiniIcon.resolve_furniture_texture(fid, "de")
		if tex != null:
			# Generous bunny-proportion scale + cute pastel wood mat grounded directly on floor shadow (zero hover gap!)
			CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 10.0), 40.0, 10.5, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 6.0), 34.0, 8.5, 0.0, Color("#F6DFC2"), CandyTheme.COCOA, 2.0)
			FurnitureMiniIcon.draw_tex_fit(self, tex, Rect2(anchor + Vector2(-56.0, -86.0), Vector2(112.0, 108.0)), true)
			return
		var col: Color = CandyTheme.parse_color(de.get("color_hex", "#DCECE5"), CandyTheme.MINT)
		var acc: Color = CandyTheme.parse_color(de.get("accent_hex", "#F9B8CE"), CandyTheme.PINK_BRIGHT)
		CandyTheme.draw_ellipse_filled(self, anchor + Vector2(0.0, 8.0), 25.0, 8.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
		draw_style_box(CandyTheme.make_panel_style(col, CandyTheme.COCOA, 3, 12, 0, 0, 0), Rect2(anchor + Vector2(-20.0, -24.0), Vector2(40.0, 30.0)))
		CandyTheme.draw_outlined_circle(self, anchor + Vector2(-8.0, -32.0), 11.0, acc, CandyTheme.COCOA, 2.2)
		CandyTheme.draw_outlined_circle(self, anchor + Vector2(9.0, -30.0), 10.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.2)
		CandyTheme.draw_outlined_circle(self, anchor + Vector2(0.0, -42.0), 11.0, CandyTheme.MINT_DARK, CandyTheme.COCOA, 2.2)


static func resolve_furniture_texture(item_id: String, slot: String = "") -> Texture2D:
	return FurnitureMiniIcon.resolve_furniture_texture(item_id, slot)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_build_ui()
	_wire_signals()
	refresh_view()


func _process(delta: float) -> void:
	if not visible:
		return
	_timer_accum += delta
	if _timer_accum >= 1.0:
		_timer_accum = 0.0
		_update_shop_timer_label()


func _build_ui() -> void:
	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 7)
	add_child(root_vb)

	# Header
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PEACH, CandyTheme.COCOA, 3, 18, 2, 12, 7))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title: Label = CandyTheme.make_label("🏡 兔兔专属小窝与试装家具店", 19, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	lbl_decor_pts = CandyTheme.make_label("🎀 0", 15, CandyTheme.COCOA_DARK)
	hhb.add_child(lbl_decor_pts)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(38, 32)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 16)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		tryon_cart.clear()
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Sub-tabs: Room Decorator vs Showroom Furniture Shop
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_hb)

	btn_tab_room = Button.new()
	btn_tab_room.text = "🏡 布置兔房 (5槽位)"
	btn_tab_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_room.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(0)
	)
	tab_hb.add_child(btn_tab_room)

	btn_tab_shop = Button.new()
	btn_tab_shop.text = "🛋️ 家具试装商店 (6h刷新)"
	btn_tab_shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_shop.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(1)
	)
	tab_hb.add_child(btn_tab_shop)

	# Shared Bunny Selector Bar (visible in BOTH Room & Showroom Shop so player can preview on any bunny!)
	var bsel_hb: HBoxContainer = HBoxContainer.new()
	bsel_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(bsel_hb)

	var btn_prev: Button = Button.new()
	btn_prev.text = "◀"
	btn_prev.custom_minimum_size = Vector2(42, 32)
	CandyTheme.style_button(btn_prev, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 12, 2, 15)
	btn_prev.pressed.connect(_cycle_bunny.bind(-1))
	bsel_hb.add_child(btn_prev)

	lbl_bunny_name = CandyTheme.make_label("🐰 兔兔的小窝", 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_bunny_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bsel_hb.add_child(lbl_bunny_name)

	var btn_next: Button = Button.new()
	btn_next.text = "▶"
	btn_next.custom_minimum_size = Vector2(42, 32)
	CandyTheme.style_button(btn_next, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 12, 2, 15)
	btn_next.pressed.connect(_cycle_bunny.bind(1))
	bsel_hb.add_child(btn_next)

	btn_quick_arcade = Button.new()
	btn_quick_arcade.text = "🕹️ 玩游戏机"
	CandyTheme.style_pill_button(btn_quick_arcade, CandyTheme.SKY, true, 12)
	btn_quick_arcade.pressed.connect(func() -> void:
		CandyTheme.play_sfx("pop")
		open_arcade_requested.emit(0)
	)
	bsel_hb.add_child(btn_quick_arcade)

	# Shared Live Room Diorama ABOVE both Room Inventory & Showroom Furniture Shop!
	room_canvas = RoomDioramaCanvas.new()
	room_canvas.arcade_clicked.connect(func() -> void:
		SignalBus.toast_message.emit("🕹️ 启动糖果复古游戏机！")
		open_arcade_requested.emit(0)
	)
	room_canvas.preview_arcade_tapped.connect(func() -> void:
		SignalBus.toast_message.emit("👀 这是试摆中的复古游戏机，点击下方「一键结算购买」后就能畅玩啦！")
	)
	root_vb.add_child(room_canvas)

	# === TAB 0: ROOM DECORATOR (5 Slots + Owned Inventory Tray) ===
	tab_room_root = VBoxContainer.new()
	tab_room_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_room_root.add_theme_constant_override("separation", 7)
	root_vb.add_child(tab_room_root)

	var slot_hb: HBoxContainer = HBoxContainer.new()
	slot_hb.add_theme_constant_override("separation", 6)
	tab_room_root.add_child(slot_hb)

	for s_v in SLOTS:
		var s: Dictionary = s_v as Dictionary
		var sid: String = str(s["id"])
		var sb: Button = Button.new()
		sb.text = str(s["label"])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			active_slot = sid
			_update_slot_styles()
			_rebuild_inventory_tray()
		)
		slot_hb.add_child(sb)
		slot_buttons[sid] = sb

	var inv_scroll: ScrollContainer = ScrollContainer.new()
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_room_root.add_child(inv_scroll)

	inv_grid = GridContainer.new()
	inv_grid.columns = 2
	inv_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_grid.add_theme_constant_override("h_separation", 8)
	inv_grid.add_theme_constant_override("v_separation", 8)
	inv_scroll.add_child(inv_grid)

	# === TAB 1: SHOWROOM FURNITURE SHOP + TRY-ON CART ===
	tab_shop_root = VBoxContainer.new()
	tab_shop_root.visible = false
	tab_shop_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_shop_root.add_theme_constant_override("separation", 7)
	root_vb.add_child(tab_shop_root)

	var shop_bar: PanelContainer = PanelContainer.new()
	shop_bar.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.3), CandyTheme.COCOA, 2, 14, 0, 10, 6))
	tab_shop_root.add_child(shop_bar)

	var sb_hb: HBoxContainer = HBoxContainer.new()
	sb_hb.add_theme_constant_override("separation", 8)
	shop_bar.add_child(sb_hb)

	lbl_shop_timer = CandyTheme.make_label("⏰ 下次刷新：06:00:00", 14, CandyTheme.COCOA_DARK)
	lbl_shop_timer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb_hb.add_child(lbl_shop_timer)

	btn_ad_refresh = Button.new()
	btn_ad_refresh.text = "🎬 看广告免费刷新"
	CandyTheme.style_pill_button(btn_ad_refresh, CandyTheme.STAR_YELLOW, true, 12)
	btn_ad_refresh.pressed.connect(_on_ad_refresh_pressed)
	sb_hb.add_child(btn_ad_refresh)

	# P&S Showroom Try-On Cart Strip (试装购物车条)
	tryon_cart_bar = PanelContainer.new()
	tryon_cart_bar.visible = false
	tryon_cart_bar.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.38), CandyTheme.STAR_GOLD, 3, 14, 2, 10, 6))
	tab_shop_root.add_child(tryon_cart_bar)

	var cart_hb: HBoxContainer = HBoxContainer.new()
	cart_hb.add_theme_constant_override("separation", 6)
	tryon_cart_bar.add_child(cart_hb)

	lbl_tryon_summary = CandyTheme.make_label("🛒 已试摆 0 件 · 合计 0 装饰点", 13, CandyTheme.COCOA_DARK)
	lbl_tryon_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_tryon_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cart_hb.add_child(lbl_tryon_summary)

	btn_tryon_clear = Button.new()
	btn_tryon_clear.text = "清空"
	CandyTheme.style_pill_button(btn_tryon_clear, CandyTheme.CREAM_ALT, true, 12)
	btn_tryon_clear.pressed.connect(_on_clear_tryon_cart)
	cart_hb.add_child(btn_tryon_clear)

	btn_tryon_checkout = Button.new()
	btn_tryon_checkout.text = "✨ 一键结算购买"
	CandyTheme.style_pill_button(btn_tryon_checkout, CandyTheme.PINK_BRIGHT, true, 13)
	btn_tryon_checkout.pressed.connect(_on_checkout_tryon_cart)
	cart_hb.add_child(btn_tryon_checkout)

	var shop_scroll: ScrollContainer = ScrollContainer.new()
	shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_shop_root.add_child(shop_scroll)

	shop_grid = GridContainer.new()
	shop_grid.columns = 2
	shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_grid.add_theme_constant_override("h_separation", 8)
	shop_grid.add_theme_constant_override("v_separation", 8)
	shop_scroll.add_child(shop_grid)


func _wire_signals() -> void:
	SignalBus.room_furniture_changed.connect(func(_u: String) -> void:
		if visible:
			refresh_view()
	)
	SignalBus.furniture_shop_refreshed.connect(func() -> void:
		if visible:
			refresh_view()
	)
	SignalBus.currency_changed.connect(func(_c: String) -> void:
		if visible:
			_update_decor_label()
			_update_tryon_cart_bar()
	)


func open_with_context(subtab: int = 0, bunny_uid: String = "") -> void:
	if not bunny_uid.is_empty():
		selected_bunny_uid = bunny_uid
	set_active_tab(subtab)


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, 1)
	tab_room_root.visible = (active_tab == 0)
	tab_shop_root.visible = (active_tab == 1)
	room_canvas.custom_minimum_size = Vector2(0, 330 if active_tab == 0 else 270)
	CandyTheme.style_pill_button(btn_tab_room, CandyTheme.PEACH, active_tab == 0, 14)
	CandyTheme.style_pill_button(btn_tab_shop, CandyTheme.MINT, active_tab == 1, 14)
	refresh_view()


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
	refresh_view()


func _update_decor_label() -> void:
	if EconomyManager != null and lbl_decor_pts != null:
		lbl_decor_pts.text = "🎀 %d 装饰点" % int(EconomyManager.currencies.get("decor_points", 0))


func _update_slot_styles() -> void:
	for s_v in SLOTS:
		var s: Dictionary = s_v as Dictionary
		var sid: String = str(s["id"])
		var btn: Button = slot_buttons[sid] as Button
		CandyTheme.style_pill_button(btn, CandyTheme.PINK, sid == active_slot, 14)


func refresh_view() -> void:
	_ensure_selected_bunny()
	_update_decor_label()
	_update_slot_styles()
	CandyTheme.style_pill_button(btn_tab_room, CandyTheme.PEACH, active_tab == 0, 14)
	CandyTheme.style_pill_button(btn_tab_shop, CandyTheme.MINT, active_tab == 1, 14)
	_refresh_room_diorama()
	if active_tab == 0:
		_rebuild_inventory_tray()
	else:
		_update_shop_timer_label()
		_update_tryon_cart_bar()
		_rebuild_shop_grid()


func _refresh_room_diorama() -> void:
	if GameManager == null or DataRegistry == null or selected_bunny_uid.is_empty():
		lbl_bunny_name.text = "暂无兔兔入住"
		return
	var b: Dictionary = GameManager.bunnies.get(selected_bunny_uid, {}) as Dictionary
	var bname: String = str(b.get("name", "小糖兔"))
	lbl_bunny_name.text = "🐰 %s 的甜蜜小窝" % bname
	var breed_def: Dictionary = DataRegistry.get_breed_def(str(b.get("breed_id", "")))
	var pal: Dictionary = CandyTheme.get_breed_palette(breed_def)

	var room_map_v: Variant = b.get("room_furniture", {})
	var eq_defs: Dictionary = {}
	var has_owned_arcade: bool = false
	if room_map_v is Dictionary:
		var room_map: Dictionary = room_map_v as Dictionary
		for slot_key in room_map.keys():
			var fid: String = str(room_map[slot_key])
			if not fid.is_empty():
				var fdef: Dictionary = DataRegistry.get_furniture_def(fid)
				if not fdef.is_empty():
					eq_defs[str(slot_key)] = fdef
					if bool(fdef.get("is_arcade_console", false)):
						has_owned_arcade = true

	# Live Showroom Overlay: apply unowned try-on cart preview items when in Furniture Shop!
	var preview_flags: Dictionary = {}
	if active_tab == 1 and not tryon_cart.is_empty():
		for p_slot in tryon_cart.keys():
			var p_fid: String = str(tryon_cart[p_slot])
			if p_fid.is_empty():
				continue
			var p_def: Dictionary = DataRegistry.get_furniture_def(p_fid)
			if not p_def.is_empty():
				eq_defs[str(p_slot)] = p_def
				preview_flags[str(p_slot)] = true

	btn_quick_arcade.visible = has_owned_arcade
	room_canvas.set_room_state(b, pal, eq_defs, preview_flags)


func _rebuild_inventory_tray() -> void:
	for c in inv_grid.get_children():
		c.queue_free()
	if GameManager == null or DataRegistry == null or selected_bunny_uid.is_empty():
		return

	var b: Dictionary = GameManager.bunnies.get(selected_bunny_uid, {}) as Dictionary
	var room_map_v: Variant = b.get("room_furniture", {})
	var room_map: Dictionary = room_map_v as Dictionary if room_map_v is Dictionary else {}
	var equipped_id: String = str(room_map.get(active_slot, ""))

	if not equipped_id.is_empty():
		var clear_btn: Button = Button.new()
		clear_btn.text = "🧹 撤下当前%s" % _slot_cn(active_slot)
		clear_btn.custom_minimum_size = Vector2(0, 68)
		CandyTheme.style_button(clear_btn, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 14, 2, 14)
		clear_btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			GameManager.place_room_furniture(selected_bunny_uid, active_slot, "")
			refresh_view()
		)
		inv_grid.add_child(clear_btn)

	var owned_list: Array = []
	for fid_v in GameManager.owned_furniture.keys():
		var fid_s: String = str(fid_v)
		var cnt: int = int(GameManager.owned_furniture[fid_v])
		if cnt <= 0:
			continue
		var fdef: Dictionary = DataRegistry.get_furniture_def(fid_s)
		if fdef.is_empty():
			continue
		if str(fdef.get("slot", "")) == active_slot:
			owned_list.append({"def": fdef, "count": cnt})

	if owned_list.is_empty():
		var hint: Label = CandyTheme.make_label("背包里还没有「%s」家具呢，快去【家具试装商店】试摆挑选吧～" % _slot_cn(active_slot), 14, CandyTheme.COCOA_SOFT)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inv_grid.add_child(hint)
		return

	for entry_v in owned_list:
		var entry: Dictionary = entry_v as Dictionary
		var fdef: Dictionary = entry["def"] as Dictionary
		var fid: String = str(fdef.get("id", ""))
		var fname: String = str(fdef.get("name", fid))
		var is_eq: bool = (fid == equipped_id)
		var is_arc: bool = bool(fdef.get("is_arcade_console", false))

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.GREEN_SOFT if is_eq else CandyTheme.WHITE, CandyTheme.GREEN_MATCH if is_eq else CandyTheme.COCOA, 3 if is_eq else 2, 16, 2, 8, 8))
		inv_grid.add_child(card)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		hb.add_child(FurnitureMiniIcon.new(fdef, 52.0))

		var vb: VBoxContainer = VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 3)
		hb.add_child(vb)

		vb.add_child(CandyTheme.make_label(fname, 14, CandyTheme.COCOA_DARK))
		var sub: String = "🎮 可互动小游戏" if is_arc else ("拥有 x%d" % int(entry["count"]))
		vb.add_child(CandyTheme.make_label(sub, 11, CandyTheme.COCOA_SOFT))

		var btn: Button = Button.new()
		btn.text = "✓ 已摆放" if is_eq else "摆放"
		btn.disabled = is_eq
		CandyTheme.style_pill_button(btn, CandyTheme.MINT if not is_eq else CandyTheme.GREEN_SOFT, not is_eq, 12)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("pop")
			GameManager.place_room_furniture(selected_bunny_uid, active_slot, fid)
			room_canvas.trigger_happy_reaction("哇！换上「%s」啦！" % fname)
			refresh_view()
		)
		vb.add_child(btn)


# ==============================================================================
# Furniture Shop & P&S Showroom Try-On Cart Logic
# ==============================================================================
func _update_shop_timer_label() -> void:
	if GameManager == null or DataRegistry == null or lbl_shop_timer == null:
		return
	var now_s: int = int(Time.get_unix_time_from_system())
	var ref_at: int = int(GameManager.furniture_shop_refresh_at)
	var rem: float = maxf(0.0, float(ref_at - now_s))
	lbl_shop_timer.text = "⏰ 6小时自动进货：%s" % CandyTheme.format_duration(rem)

	var limit: int = int(DataRegistry.economy.get("furniture_shop_daily_ad_limit", 5))
	var used: int = int(GameManager.furniture_shop_ad_refreshes_today)
	var left: int = maxi(0, limit - used)
	btn_ad_refresh.text = "🎬 看广告刷新 (%d/%d)" % [left, limit]
	btn_ad_refresh.disabled = (left <= 0)


func _on_ad_refresh_pressed() -> void:
	if GameManager == null:
		return
	if GameManager.refresh_furniture_shop(true):
		CandyTheme.play_sfx("reward")
		SignalBus.toast_message.emit("✨ 家具商店已免费进货一批新家具！")
		refresh_view()
	else:
		CandyTheme.play_sfx("error")
		SignalBus.toast_message.emit("今天看广告免费刷新次数已用完啦，明天再来哦～")


func _get_tryon_cart_total_cost() -> int:
	if DataRegistry == null:
		return 0
	var total: int = 0
	for p_slot in tryon_cart.keys():
		var fid: String = str(tryon_cart[p_slot])
		if fid.is_empty():
			continue
		var fdef: Dictionary = DataRegistry.get_furniture_def(fid)
		if not fdef.is_empty():
			total += maxi(0, int(fdef.get("cost_decor", 30)))
	return total


func _update_tryon_cart_bar() -> void:
	if tryon_cart_bar == null:
		return
	# Prune any item that became owned meanwhile
	if GameManager != null:
		var owned_slots: Array = []
		for s_k in tryon_cart.keys():
			var fid: String = str(tryon_cart[s_k])
			if int(GameManager.owned_furniture.get(fid, 0)) > 0:
				owned_slots.append(s_k)
		for s_k in owned_slots:
			tryon_cart.erase(s_k)

	var count: int = tryon_cart.size()
	tryon_cart_bar.visible = (count > 0)
	if count <= 0:
		return

	var total_cost: int = _get_tryon_cart_total_cost()
	var cur_decor: int = int(EconomyManager.currencies.get("decor_points", 0)) if EconomyManager != null else 0
	var can_afford: bool = (cur_decor >= total_cost)
	if can_afford:
		lbl_tryon_summary.text = "🛒 已试摆 %d 件 · 合计 %d 装饰点" % [count, total_cost]
		lbl_tryon_summary.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	else:
		lbl_tryon_summary.text = "🛒 已试摆 %d 件 · 合计 %d 装饰点（差 %d）" % [count, total_cost, total_cost - cur_decor]
		lbl_tryon_summary.add_theme_color_override("font_color", CandyTheme.RED_WARN)

	btn_tryon_checkout.disabled = not can_afford
	CandyTheme.style_pill_button(btn_tryon_checkout, CandyTheme.PINK_BRIGHT if can_afford else CandyTheme.CREAM_DEEP, can_afford, 13)


func _toggle_tryon_item(slot: String, fid: String, fname: String) -> void:
	if str(tryon_cart.get(slot, "")) == fid:
		tryon_cart.erase(slot)
		CandyTheme.play_sfx("click")
		room_canvas.trigger_happy_reaction("收回了「%s」的试摆预览～" % fname)
	else:
		tryon_cart[slot] = fid
		CandyTheme.play_sfx("pop")
		room_canvas.trigger_happy_reaction("👀 试摆「%s」好好看呀！" % fname)
	_refresh_room_diorama()
	_update_tryon_cart_bar()
	_rebuild_shop_grid()


func _on_clear_tryon_cart() -> void:
	CandyTheme.play_sfx("click")
	tryon_cart.clear()
	room_canvas.trigger_happy_reaction("恢复原本的小窝布置啦～")
	SignalBus.toast_message.emit("🧹 已清空试摆购物车预览！")
	refresh_view()


func _on_checkout_tryon_cart() -> void:
	if GameManager == null or EconomyManager == null or DataRegistry == null or tryon_cart.is_empty():
		return
	_ensure_selected_bunny()
	var total_cost: int = _get_tryon_cart_total_cost()
	var cur_decor: int = int(EconomyManager.currencies.get("decor_points", 0))
	if cur_decor < total_cost:
		CandyTheme.play_sfx("error")
		SignalBus.toast_message.emit("🎀 装饰点不足！试摆结算需要 %d，当前仅有 %d" % [total_cost, cur_decor])
		return

	var snapshot: Dictionary = tryon_cart.duplicate(true)
	var bought_count: int = 0
	for slot_v in snapshot.keys():
		var slot: String = str(slot_v)
		var fid: String = str(snapshot[slot_v])
		if fid.is_empty():
			continue
		if GameManager.buy_furniture(fid):
			bought_count += 1
			if not selected_bunny_uid.is_empty():
				GameManager.place_room_furniture(selected_bunny_uid, slot, fid)

	tryon_cart.clear()
	if bought_count > 0:
		CandyTheme.play_sfx("sparkle")
		room_canvas.trigger_happy_reaction("✨ 哇！%d 件新家具全搬进兔房啦！" % bought_count)
		SignalBus.toast_message.emit("🛍️ 一键结算成功！购入并摆好 %d 件新家具（共 %d 装饰点）！" % [bought_count, total_cost])
	refresh_view()


func _rebuild_shop_grid() -> void:
	for c in shop_grid.get_children():
		c.queue_free()
	if GameManager == null or DataRegistry == null or EconomyManager == null:
		return

	var items: Array = GameManager.furniture_shop_items.duplicate()
	if items.is_empty():
		var all_f: Array = DataRegistry.get_all_furniture_defs()
		for i in range(mini(6, all_f.size())):
			items.append(str((all_f[i] as Dictionary).get("id", "")))

	var cur_decor: int = int(EconomyManager.currencies.get("decor_points", 0))
	for item_v in items:
		var fid: String = str((item_v as Dictionary).get("id", "")) if item_v is Dictionary else str(item_v)
		var fdef: Dictionary = DataRegistry.get_furniture_def(fid)
		if fdef.is_empty():
			continue
		var fname: String = str(fdef.get("name", fid))
		var slot: String = str(fdef.get("slot", "fo"))
		var cost: int = int(fdef.get("cost_decor", 30))
		var is_arc: bool = bool(fdef.get("is_arcade_console", false))
		var owned: int = int(GameManager.owned_furniture.get(fid, 0))
		var can_buy: bool = (cur_decor >= cost)
		var is_previewed: bool = (owned <= 0 and str(tryon_cart.get(slot, "")) == fid)

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_bg: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.WHITE, 0.55) if is_previewed else (CandyTheme.STAR_YELLOW.lerp(CandyTheme.WHITE, 0.72) if is_arc else CandyTheme.WHITE)
		var card_bdr: Color = CandyTheme.STAR_GOLD if is_previewed else CandyTheme.COCOA
		card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(card_bg, card_bdr, 3 if (is_arc or is_previewed) else 2, 16, 2, 9, 8))
		shop_grid.add_child(card)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)

		var top_hb: HBoxContainer = HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 8)
		vb.add_child(top_hb)

		top_hb.add_child(FurnitureMiniIcon.new(fdef, 52.0))

		var meta: VBoxContainer = VBoxContainer.new()
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta.add_theme_constant_override("separation", 2)
		top_hb.add_child(meta)
		meta.add_child(CandyTheme.make_label(fname, 14, CandyTheme.COCOA_DARK))
		var own_lbl: String = ("[%s] 尚未拥有" % _slot_cn(slot)) if owned <= 0 else ("[%s] 已拥有: %d" % [_slot_cn(slot), owned])
		meta.add_child(CandyTheme.make_label(own_lbl, 11, CandyTheme.PINK_DEEP if is_previewed else CandyTheme.COCOA_SOFT))
		if is_arc:
			meta.add_child(CandyTheme.make_label("🕹️ 放进兔房可玩小游戏!", 11, CandyTheme.PINK_DEEP))

		var act_hb: HBoxContainer = HBoxContainer.new()
		act_hb.add_theme_constant_override("separation", 5)
		vb.add_child(act_hb)

		# Every unowned furniture item gets a "👀 试摆" toggle button!
		if owned <= 0:
			var btn_try: Button = Button.new()
			btn_try.text = "✓ 试摆中" if is_previewed else "👀 试摆"
			btn_try.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			CandyTheme.style_button(btn_try, CandyTheme.STAR_YELLOW if is_previewed else CandyTheme.SKY, CandyTheme.COCOA_DARK, 12, 2, 12)
			btn_try.pressed.connect(_toggle_tryon_item.bind(slot, fid, fname))
			act_hb.add_child(btn_try)

		var btn_buy: Button = Button.new()
		btn_buy.text = ("🎀 %d 买" % cost) if owned <= 0 else ("🎀 %d 装饰点购买" % cost)
		btn_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_buy.disabled = not can_buy
		CandyTheme.style_button(btn_buy, CandyTheme.PINK if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 2, 12)
		btn_buy.pressed.connect(func() -> void:
			if GameManager.buy_furniture(fid):
				if str(tryon_cart.get(slot, "")) == fid:
					tryon_cart.erase(slot)
				CandyTheme.play_sfx("reward")
				SignalBus.toast_message.emit("🛋️ 成功购买「%s」，快去布置兔房吧！" % fname)
				refresh_view()
		)
		act_hb.add_child(btn_buy)


func _slot_cn(slot_id: String) -> String:
	for s_v in SLOTS:
		var s: Dictionary = s_v as Dictionary
		if str(s["id"]) == slot_id:
			return str(s["label"])
	return "家具"
