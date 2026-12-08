extends PanelContainer

## 萌物收集册（电子立牌 Standees & 电子吧唧 Badges）
## Unlocked items render with glossy acrylic/holo sheen & interactive mouse/pointer
## hover tilt highlight, ownership count, level, shards, and total CollectionMult!

signal close_requested()

var active_kind: String = "standee"
var btn_tab_standee: Button
var btn_tab_badge: Button
var lbl_summary: Label
var grid: GridContainer
var _inspector_overlay: Control = null


class CollectibleArtCard extends Control:
	signal inspect_clicked(cdef: Dictionary, owned: Dictionary)

	var cdef: Dictionary = {}
	var owned_data: Dictionary = {}
	var is_unlocked: bool = false
	var is_large_preview: bool = false
	var hover_uv: Vector2 = Vector2(0.5, 0.5)
	var hovering: bool = false
	var _t: float = 0.0

	static func _load_tex(path: String) -> Texture2D:
		var tex: Texture2D = CandyTheme.load_art_texture(path)
		if tex == null:
			tex = CandyDraw.try_load_art(path)
		return tex

	static func resolve_collectible_texture(cid: String, kind: String) -> Texture2D:
		if cid.is_empty():
			return null
		var sub: String = "standees" if kind == "standee" else "badges"
		var nested: Texture2D = _load_tex("res://assets/art/collectibles/%s/%s.png" % [sub, cid])
		if nested != null:
			return nested
		return _load_tex("res://assets/art/collectibles/%s.png" % cid)

	func _init(def: Dictionary, owned: Dictionary, unlocked: bool, large: bool = false) -> void:
		cdef = def
		owned_data = owned
		is_unlocked = unlocked
		is_large_preview = large
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var kind: String = str(def.get("kind", "standee"))
		if large:
			custom_minimum_size = Vector2(360, 420)
		else:
			custom_minimum_size = Vector2(0, 215 if kind == "standee" else 178)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
		_t = randf() * TAU

	func _process(delta: float) -> void:
		_t += delta
		if is_unlocked:
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if not is_unlocked:
			return
		if event is InputEventMouseMotion:
			hovering = true
			if size.x > 1.0 and size.y > 1.0:
				hover_uv = Vector2(clampf(event.position.x / size.x, 0.0, 1.0), clampf(event.position.y / size.y, 0.0, 1.0))
			queue_redraw()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if not is_large_preview:
				CandyTheme.play_sfx("pop")
				inspect_clicked.emit(cdef, owned_data)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			hovering = false

	func _draw() -> void:
		var kind: String = str(cdef.get("kind", "standee"))
		var cid: String = str(cdef.get("id", ""))
		var rarity: String = str(cdef.get("rarity", "R"))
		var col := CandyTheme.parse_color(cdef.get("color_hex", "#F9B8CE"), CandyTheme.PINK_BRIGHT)
		var acc := CandyTheme.parse_color(cdef.get("accent_hex", "#DCECE5"), CandyTheme.MINT)
		var r_col := CandyTheme.get_rarity_color(rarity)
		var r_border := CandyTheme.get_rarity_border(rarity)

		# Tilt offset driven by hover or gentle idle shimmer
		var tilt_x := ((hover_uv.x - 0.5) * 14.0) if hovering else (sin(_t * 1.6) * 3.5)
		var tilt_y := ((hover_uv.y - 0.5) * 10.0) if hovering else (cos(_t * 1.3) * 2.5)
		var sheen_pos := hover_uv.x if hovering else (0.5 + sin(_t * 1.4) * 0.45)

		# Card background
		var card_bg := r_col.lerp(CandyTheme.WHITE, 0.65) if is_unlocked else CandyTheme.CREAM_ALT
		draw_style_box(CandyTheme.make_panel_style(card_bg, r_border if is_unlocked else CandyTheme.COCOA_SOFT, 3 if is_unlocked else 2, 20, 4 if is_unlocked else 0, 0, 0), Rect2(Vector2.ZERO, size))

		var cx := size.x * 0.5 + tilt_x * (1.2 if is_large_preview else 0.5)
		var art_cy := size.y * (0.43 if is_large_preview else 0.39) + tilt_y * 0.45
		var art_scale := 1.85 if is_large_preview else 0.92

		if kind == "standee":
			_draw_acrylic_standee(Vector2(cx, art_cy), art_scale, cid, col, acc, r_border, sheen_pos)
		else:
			_draw_holo_badge(Vector2(cx, art_cy), art_scale, cid, col, acc, r_border, sheen_pos)

		# Text footer inside card (for grid cards)
		if not is_large_preview:
			var font := CandyTheme.get_font()
			var title_s := str(cdef.get("name", "???")) if is_unlocked else "？？？"
			draw_string(font, Vector2(6, size.y - 42), title_s, HORIZONTAL_ALIGNMENT_CENTER, size.x - 12, 14, CandyTheme.COCOA_DARK if is_unlocked else CandyTheme.COCOA_SOFT)
			if is_unlocked:
				var cnt: int = int(owned_data.get("count", 1))
				var lvl: int = int(owned_data.get("level", 1))
				var shards: int = int(owned_data.get("shards", 0))
				var bonus_pct: int = int(round(float(cdef.get("bonus_mult", 0.05)) * float(lvl) * 100.0))
				draw_string(font, Vector2(6, size.y - 24), "Lv.%d · x%d · 碎片%d" % [lvl, cnt, shards], HORIZONTAL_ALIGNMENT_CENTER, size.x - 12, 11, CandyTheme.COCOA_SOFT)
				draw_string(font, Vector2(6, size.y - 9), "[%s] 产糖 +%d%%" % [rarity.to_upper(), bonus_pct], HORIZONTAL_ALIGNMENT_CENTER, size.x - 12, 11, r_border)
			else:
				draw_string(font, Vector2(6, size.y - 20), "🎲 扭蛋机获取", HORIZONTAL_ALIGNMENT_CENTER, size.x - 12, 12, CandyTheme.COCOA_SOFT)

	func _draw_acrylic_standee(center: Vector2, sc: float, cid: String, col: Color, acc: Color, border_col: Color, sheen: float) -> void:
		var base_c := center + Vector2(0, 56.0 * sc)
		var slab := Rect2(center - Vector2(44.0 * sc, 54.0 * sc), Vector2(88.0 * sc, 108.0 * sc))
		if is_unlocked:
			var tex := resolve_collectible_texture(cid, "standee")
			if tex != null:
				CandyTheme.draw_ellipse_filled(self, base_c + Vector2(0, 4.0 * sc), 44.0 * sc, 11.0 * sc, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
				var st_sz := 118.0 * sc
				var st_rect := Rect2(center - Vector2(st_sz * 0.5, st_sz * 0.48), Vector2(st_sz, st_sz))
				draw_texture_rect(tex, st_rect, false)
				_draw_holo_sheen_rect(st_rect.grow(-14.0 * sc), sheen)
				return
			# Pastel scalloped acrylic stand base + die-cut translucent acrylic slab fallback
			CandyTheme.draw_ellipse_filled(self, base_c + Vector2(0, 5.0 * sc), 44.0 * sc, 12.0 * sc, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_ellipse_filled(self, base_c, 42.0 * sc, 11.0 * sc, 0.0, col.lerp(CandyTheme.WHITE, 0.3), CandyTheme.COCOA, 2.2)
			draw_style_box(CandyTheme.make_panel_style(Color(0.95, 0.99, 1.0, 0.85), border_col, 3, int(24 * sc), 4, 0, 0), slab.grow(4.0))
			draw_style_box(CandyTheme.make_panel_style(col.lerp(CandyTheme.WHITE, 0.55), CandyTheme.WHITE, 4, int(20 * sc), 0, 0, 0), slab)
			CandyTheme.draw_cute_bunny(self, center + Vector2(0, 8.0 * sc), 0.96 * sc, Color("#FFF7EE"), col, acc, "sparkle", acc, _t, true, "upright")
			CandyTheme.draw_star_shape(self, center + Vector2(26.0 * sc, -30.0 * sc), 9.0 * sc, 4.0 * sc, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)
			# Moving diagonal holographic acrylic sheen band!
			_draw_holo_sheen_rect(slab, sheen)
		else:
			CandyTheme.draw_ellipse_filled(self, base_c + Vector2(0, 5.0 * sc), 44.0 * sc, 12.0 * sc, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
			CandyTheme.draw_ellipse_filled(self, base_c, 42.0 * sc, 11.0 * sc, 0.0, CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2.2)
			draw_style_box(CandyTheme.make_panel_style(Color(0.66, 0.56, 0.50, 0.35), CandyTheme.COCOA_SOFT, 2, int(20 * sc), 0, 0, 0), slab)
			CandyTheme.draw_cute_bunny(self, center + Vector2(0, 8.0 * sc), 0.92 * sc, Color("#A8958A"), Color("#948075"), Color("#948075"), "happy", Color.TRANSPARENT, 0.0, false, "upright")

	func _draw_holo_badge(center: Vector2, sc: float, cid: String, col: Color, acc: Color, border_col: Color, sheen: float) -> void:
		var r := 44.0 * sc
		draw_circle(center + Vector2(0, 4.0 * sc), r + 3.0, CandyTheme.SHADOW_WARM)
		if is_unlocked:
			var tex := resolve_collectible_texture(cid, "badge")
			if tex != null:
				var b_sz := r * 2.26
				draw_texture_rect(tex, Rect2(center - Vector2(b_sz * 0.5, b_sz * 0.5), Vector2(b_sz, b_sz)), false)
				var sx_p := center.x - r * 0.65 + sheen * r * 1.30
				draw_line(Vector2(sx_p - 8.0 * sc, center.y - r * 0.55), Vector2(sx_p + 10.0 * sc, center.y + r * 0.55), Color(1.0, 0.97, 1.0, 0.30), 10.0 * sc, true)
				return
			# Metallic white-gold outer tin rim fallback
			CandyTheme.draw_outlined_circle(self, center, r + 3.0, CandyTheme.WHITE, border_col, 3.0)
			CandyTheme.draw_outlined_circle(self, center, r - 2.0, col.lerp(CandyTheme.WHITE, 0.25), CandyTheme.COCOA, 2.2)
			# Decorative inner dotted ring
			draw_arc(center, r - 8.0, 0.0, TAU, 28, acc, 3.0, true)
			CandyTheme.draw_cute_bunny(self, center + Vector2(0, 8.0 * sc), 0.78 * sc, Color("#FFF7EE"), acc, col, "wink", col, _t, false, "lop")
			# Glossy dome highlight + moving holo shimmer stripe
			draw_arc(center, r - 7.0, -2.55, -1.35, 16, Color(1, 1, 1, 0.75), 5.0 * sc, true)
			var sx := center.x - r + sheen * r * 2.0
			draw_line(Vector2(sx - 12.0 * sc, center.y - r * 0.7), Vector2(sx + 16.0 * sc, center.y + r * 0.7), Color(1.0, 0.96, 1.0, 0.42), 14.0 * sc, true)
			draw_line(Vector2(sx - 4.0 * sc, center.y - r * 0.7), Vector2(sx + 24.0 * sc, center.y + r * 0.7), Color(0.82, 0.96, 1.0, 0.30), 8.0 * sc, true)
		else:
			CandyTheme.draw_outlined_circle(self, center, r, Color("#C9B9AD"), CandyTheme.COCOA_SOFT, 2.5)
			draw_string(CandyTheme.get_font(), Vector2(center.x - 24, center.y + 10), "?", HORIZONTAL_ALIGNMENT_CENTER, 48, int(30 * sc), CandyTheme.COCOA_SOFT)

	func _draw_holo_sheen_rect(rect: Rect2, sheen: float) -> void:
		var sx := rect.position.x + sheen * rect.size.x
		var p1 := Vector2(clampf(sx - 22.0, rect.position.x, rect.end.x), rect.position.y + 6.0)
		var p2 := Vector2(clampf(sx + 26.0, rect.position.x, rect.end.x), rect.end.y - 6.0)
		draw_line(p1, p2, Color(1.0, 1.0, 1.0, 0.46), 18.0, true)
		draw_line(p1 + Vector2(10, 0), p2 + Vector2(10, 0), Color(0.95, 0.78, 1.0, 0.28), 10.0, true)


static func resolve_collectible_texture(cid: String, kind: String) -> Texture2D:
	return CollectibleArtCard.resolve_collectible_texture(cid, kind)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_build_ui()
	SignalBus.collectible_unlocked.connect(func(_id: String, _dup: bool) -> void:
		if visible:
			refresh_view()
	)
	refresh_view()


func _build_ui() -> void:
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	# Header
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.LAVENDER, CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb := HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title := CandyTheme.make_label("✨ 萌物收集册（电子立牌 & 吧唧）", 19, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	var btn_close := Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(40, 34)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 17)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Collection Multiplier Banner
	var sum_panel := PanelContainer.new()
	sum_panel.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 12, 6))
	root_vb.add_child(sum_panel)
	lbl_summary = CandyTheme.make_label("已点亮 0 / 0 件  ·  🌟 总收藏产糖倍率：x1.00", 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	sum_panel.add_child(lbl_summary)

	# Two tabs: Standees vs Badges
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_hb)

	btn_tab_standee = Button.new()
	btn_tab_standee.text = "🪞 电子立牌 (Standees)"
	btn_tab_standee.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_standee.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		active_kind = "standee"
		refresh_view()
	)
	tab_hb.add_child(btn_tab_standee)

	btn_tab_badge = Button.new()
	btn_tab_badge.text = "📛 电子吧唧 (Badges)"
	btn_tab_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_badge.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		active_kind = "badge"
		refresh_view()
	)
	tab_hb.add_child(btn_tab_badge)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)


func open_with_context(subtab: int = 0, _ctx: String = "") -> void:
	active_kind = "badge" if subtab == 1 else "standee"
	refresh_view()


func refresh_view() -> void:
	CandyTheme.style_pill_button(btn_tab_standee, CandyTheme.PINK, active_kind == "standee", 15)
	CandyTheme.style_pill_button(btn_tab_badge, CandyTheme.SKY, active_kind == "badge", 15)

	for c in grid.get_children():
		c.queue_free()
	if DataRegistry == null or GameManager == null:
		return

	var all_defs: Array = DataRegistry.get_all_collectible_defs()
	var total_unlocked := 0
	var total_mult: float = GameManager.get_collection_multiplier() if GameManager.has_method("get_collection_multiplier") else 1.0
	for def_v in all_defs:
		if not (def_v is Dictionary):
			continue
		var d: Dictionary = def_v
		var cid: String = str(d.get("id", ""))
		if GameManager.owned_collectibles.has(cid):
			total_unlocked += 1

	lbl_summary.text = "已点亮 %d / %d 件  ·  🌟 总收藏产糖倍率：x%.2f" % [total_unlocked, all_defs.size(), total_mult]
	grid.columns = 2 if active_kind == "standee" else 3

	for def_v in all_defs:
		if not (def_v is Dictionary):
			continue
		var d: Dictionary = def_v
		if str(d.get("kind", "standee")) != active_kind:
			continue
		var cid: String = str(d.get("id", ""))
		var unlocked: bool = GameManager.owned_collectibles.has(cid)
		var own: Dictionary = GameManager.owned_collectibles.get(cid, {}) if unlocked else {}
		var card := CollectibleArtCard.new(d, own, unlocked, false)
		card.inspect_clicked.connect(_open_inspector)
		grid.add_child(card)


func _open_inspector(cdef: Dictionary, owned: Dictionary) -> void:
	if _inspector_overlay != null and is_instance_valid(_inspector_overlay):
		_inspector_overlay.queue_free()

	var overlay := ColorRect.new()
	overlay.color = Color(0.18, 0.12, 0.10, 0.72)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	_inspector_overlay = overlay

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 18, 16))
	cc.add_child(frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	frame.add_child(vb)

	var rarity: String = str(cdef.get("rarity", "R"))
	var title_s := "✨ %s（%s）" % [str(cdef.get("name", "")), CandyTheme.get_rarity_label(rarity)]
	vb.add_child(CandyTheme.make_label(title_s, 19, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(CandyTheme.make_label("移动鼠标或手指感受亚克力 / 镭射反光～", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))

	var big_card := CollectibleArtCard.new(cdef, owned, true, true)
	vb.add_child(big_card)

	var desc_lbl := CandyTheme.make_label(str(cdef.get("desc", "可爱的糖果屋典藏周边，摆在展示柜里闪闪发光！")), 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc_lbl)

	var btn_close := Button.new()
	btn_close.text = "放回展示柜 ✨"
	CandyTheme.style_button(btn_close, CandyTheme.LAVENDER, CandyTheme.COCOA_DARK, 16, 3, 16)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		overlay.queue_free()
	)
	vb.add_child(btn_close)
