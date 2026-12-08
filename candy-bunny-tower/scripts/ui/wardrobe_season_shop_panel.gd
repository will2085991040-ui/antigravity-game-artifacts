extends PanelContainer

## 兔兔衣橱 · 四季赛季通行证 · 巡回糖果马车 · 丰饶糖罐与福利面板
## Tab 0: 兔兔衣橱 (装扮总倍率 + 6套装进度 + 24件4部位装扮穿戴与碎片升级)
## Tab 1: 四季赛季 & 7日签到 (四季切换 + 7日签到 + 10阶双轨通行证 + 节日代币商店)
## Tab 2: 巡回糖果马车 (实时倒计时 + 刷新 + 6个限购轮换特惠)
## Tab 3: 糖罐 · 跳跃 · 福利 (丰饶糖罐可视化 + 1h/4h/8h时间跳跃 + 6阶连环礼包 + 免广模拟开关)

signal close_requested()

const TAB_DEFS: Array = [
	{"idx": 0, "label": "👗 兔兔衣橱", "color": CandyTheme.PINK},
	{"idx": 1, "label": "🌸 赛季签到", "color": CandyTheme.LAVENDER},
	{"idx": 2, "label": "🎠 糖果马车", "color": CandyTheme.MINT},
	{"idx": 3, "label": "🍯 糖罐福利", "color": CandyTheme.STAR_YELLOW},
]

const SLOT_FILTERS: Array = [
	{"id": "all", "label": "✨ 全部"},
	{"id": "hat", "label": "👒 头饰"},
	{"id": "outfit", "label": "👗 服装"},
	{"id": "hand", "label": "🍭 手持"},
	{"id": "face", "label": "🎀 面部"},
]

const SEASON_PILLS: Array = [
	{"id": "spring_sakura", "label": "🌸 春樱", "color": Color("#F9B8CE")},
	{"id": "summer_ice", "label": "🍧 夏冰", "color": Color("#A8E6CF")},
	{"id": "autumn_halloween", "label": "🎃 万圣", "color": Color("#F8B88B")},
	{"id": "winter_xmas", "label": "🎄 圣诞", "color": Color("#B8D8F8")},
]

var active_tab: int = 0
var _slot_filter: String = "all"
var _selected_bunny_uid: String = ""
var _sets_expanded: bool = false

var _tab_buttons: Array = []
var _lbl_top_wallet: Label
var _content_scroll: ScrollContainer
var _content_vbox: VBoxContainer

var _dirty: bool = false
var _bus_signals_wired: bool = false
var _signals_wired: bool = false
var _tick_accum: float = 0.0

# Live-updated widgets (refreshed smoothly in _process without losing scroll)
var _lbl_caravan_timer: Label = null
var _jar_visual: AbundanceJarVisual = null
var _lbl_jar_stored: Label = null
var _lbl_jar_pct: Label = null


class CostumeIconBadge extends Control:
	var fill_col: Color = CandyTheme.PINK
	var accent_col: Color = CandyTheme.WHITE
	var border_col: Color = CandyTheme.COCOA
	var emoji_s: String = "👗"
	var owned: bool = false
	var piece_id: String = ""
	var slot_id: String = ""
	var art_path: String = ""

	static func _load_tex(path: String) -> Texture2D:
		var tex: Texture2D = CandyTheme.load_art_texture(path)
		if tex == null:
			tex = CandyDraw.try_load_art(path)
		return tex

	static func resolve_costume_texture(p_piece_id: String, p_slot_id: String, p_art_path: String = "") -> Texture2D:
		if not p_art_path.is_empty():
			var full_art: String = p_art_path if p_art_path.begins_with("res://") else ("res://assets/art/" + p_art_path)
			var art_tex: Texture2D = _load_tex(full_art)
			if art_tex != null:
				return art_tex
		if not p_slot_id.is_empty() and not p_piece_id.is_empty():
			var slot_tex: Texture2D = _load_tex("res://assets/art/bunnies/%ss/%s.png" % [p_slot_id, p_piece_id])
			if slot_tex != null:
				return slot_tex
		return null

	func _init(f_col: Color, a_col: Color, b_col: Color, emo: String, is_owned: bool, p_piece_id: String = "", p_slot_id: String = "", p_art_path: String = "") -> void:
		fill_col = f_col
		accent_col = a_col
		border_col = b_col
		emoji_s = emo if not emo.is_empty() else "👗"
		owned = is_owned
		piece_id = p_piece_id
		slot_id = p_slot_id
		art_path = p_art_path
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(54, 54)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var bg: Color = fill_col.lerp(CandyTheme.WHITE, 0.35) if owned else CandyTheme.CREAM_DEEP
		var rim: Color = border_col if owned else CandyTheme.COCOA_SOFT
		draw_style_box(CandyTheme.make_panel_style(bg, rim, 3 if owned else 2, 14, 2 if owned else 0, 0, 0), Rect2(Vector2.ZERO, size))
		var tex: Texture2D = resolve_costume_texture(piece_id, slot_id, art_path)
		if tex != null:
			if owned:
				draw_texture_rect(tex, Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0)), false)
				CandyTheme.draw_outlined_circle(self, Vector2(size.x - 10.0, 10.0), 4.5, accent_col, CandyTheme.COCOA, 1.3)
			else:
				draw_texture_rect(tex, Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0)), false, Color(0.55, 0.46, 0.42, 0.45))
				draw_string(CandyTheme.get_font(), Vector2(0, c.y + 8.0), "🔒", HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, CandyTheme.COCOA_DARK)
			return
		if owned:
			CandyTheme.draw_outlined_circle(self, Vector2(size.x - 10.0, 10.0), 5.0, accent_col, CandyTheme.COCOA, 1.4)
			draw_string(CandyTheme.get_font(), Vector2(0, c.y + 9.0), emoji_s, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, CandyTheme.COCOA_DARK)
		else:
			draw_string(CandyTheme.get_font(), Vector2(0, c.y + 9.0), "🔒", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, CandyTheme.COCOA_SOFT)


class AbundanceJarVisual extends Control:
	var fill_ratio: float = 0.0
	var _t: float = 0.0

	func _init(ratio: float) -> void:
		fill_ratio = clampf(ratio, 0.0, 1.0)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		custom_minimum_size = Vector2(104, 114)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var cx: float = size.x * 0.5
		# Soft warm shadow
		CandyTheme.draw_ellipse_filled(self, Vector2(cx, size.y - 8.0), 38.0, 8.0, 0.0, CandyTheme.SHADOW_WARM, Color.TRANSPARENT, 0.0)
		# Glass jar outer body
		var jar_rect := Rect2(Vector2(cx - 36.0, 26.0), Vector2(72.0, 76.0))
		draw_style_box(CandyTheme.make_panel_style(Color(1.0, 0.99, 0.96, 0.92), CandyTheme.COCOA, 3, 24, 3, 0, 0), jar_rect)

		# Liquid honey/candy gold fill inside jar
		var inner_pad: float = 6.0
		var max_h: float = jar_rect.size.y - inner_pad * 2.0
		var fill_h: float = max_h * clampf(fill_ratio, 0.04, 1.0)
		if fill_ratio > 0.001:
			var top_y: float = jar_rect.end.y - inner_pad - fill_h
			var wave_off: float = sin(_t * 3.2) * 2.0
			var liq_rect := Rect2(Vector2(jar_rect.position.x + inner_pad, top_y + wave_off * 0.4), Vector2(jar_rect.size.x - inner_pad * 2.0, fill_h))
			var liq_col: Color = CandyTheme.STAR_GOLD if fill_ratio < 0.99 else Color("#FFBC42")
			draw_style_box(CandyTheme.make_panel_style(liq_col, Color.TRANSPARENT, 0, 16, 0, 0, 0), liq_rect)
			# Floating sugar sparkle bubbles inside liquid
			if fill_h > 18.0:
				var b1_y: float = top_y + fill_h * 0.45 + sin(_t * 2.6) * 3.0
				var b2_y: float = top_y + fill_h * 0.72 + cos(_t * 2.2) * 2.5
				draw_circle(Vector2(cx - 12.0, b1_y), 4.5, Color(1.0, 1.0, 1.0, 0.65))
				draw_circle(Vector2(cx + 14.0, b2_y), 3.5, Color(1.0, 0.95, 0.7, 0.75))

		# Glossy glass highlight stripe
		draw_line(Vector2(jar_rect.position.x + 11.0, jar_rect.position.y + 14.0), Vector2(jar_rect.position.x + 11.0, jar_rect.end.y - 16.0), Color(1.0, 1.0, 1.0, 0.72), 4.5, true)

		# Jar neck & cute strawberry gingham lid + bow
		var lid_rect := Rect2(Vector2(cx - 28.0, 10.0), Vector2(56.0, 18.0))
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 3, 9, 1, 0, 0), lid_rect)
		CandyTheme.draw_ribbon_bow(self, Vector2(cx, 27.0), 8.5, CandyTheme.PINK_DEEP, CandyTheme.COCOA)

		# Sparkle star when full
		if fill_ratio >= 0.99:
			var sc: float = 1.0 + sin(_t * 6.0) * 0.16
			CandyTheme.draw_star_shape(self, Vector2(cx + 32.0, 22.0), 9.0 * sc, 4.0 * sc, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)


static func resolve_costume_texture(piece: Dictionary) -> Texture2D:
	return CostumeIconBadge.resolve_costume_texture(
		str(piece.get("id", "")),
		str(piece.get("slot", "")),
		str(piece.get("art_path", ""))
	)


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
	if not _signals_wired:
		_wire_signals()
	_tick_accum += delta
	if _tick_accum >= 0.5:
		_tick_accum = 0.0
		_update_wallet_strip()
		if active_tab == 2:
			_tick_caravan_timer()
		elif active_tab == 3:
			_tick_abundance_jar()


func _meta() -> Node:
	return get_node_or_null("/root/MetaSystemsManager")


func _wire_signals() -> void:
	if SignalBus != null and not _bus_signals_wired:
		_bus_signals_wired = true
		if SignalBus.has_signal("currency_changed"):
			SignalBus.currency_changed.connect(func(_cid: String) -> void:
				if visible:
					_update_wallet_strip()
			)
	var meta: Node = _meta()
	if meta != null and not _signals_wired:
		_signals_wired = true
		for sig_name in ["costumes_updated", "season_updated", "caravan_updated", "offers_updated", "abundance_jar_updated"]:
			if meta.has_signal(sig_name):
				meta.connect(sig_name, _schedule_refresh)


func _schedule_refresh() -> void:
	if not visible or _dirty:
		return
	_dirty = true
	call_deferred("_do_deferred_refresh")


func _do_deferred_refresh() -> void:
	_dirty = false
	if visible:
		refresh_view()


func _build_ui() -> void:
	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 7)
	add_child(root_vb)

	# Header
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK, CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb := HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title := CandyTheme.make_label("👗 兔兔衣橱 · 赛季通行证 · 糖果集市", 19, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(title)

	var btn_close := Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(40, 34)
	CandyTheme.style_button(btn_close, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 12, 3, 17)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Compact Wallet Strip
	var w_pill := PanelContainer.new()
	w_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 10, 4))
	root_vb.add_child(w_pill)
	_lbl_top_wallet = CandyTheme.make_label("⭐星星糖 0   🎀装饰点 0   💗甜蜜值 0   🎫节日代币 0", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	w_pill.add_child(_lbl_top_wallet)

	# 4 Rich Tabs
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	root_vb.add_child(tab_hb)

	_tab_buttons.clear()
	for tdef_v in TAB_DEFS:
		var tdef: Dictionary = tdef_v as Dictionary
		var t_idx: int = int(tdef.get("idx", 0))
		var btn := Button.new()
		btn.text = str(tdef.get("label", ""))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		CandyTheme.attach_press_bounce(btn)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			set_active_tab(t_idx)
		)
		tab_hb.add_child(btn)
		_tab_buttons.append(btn)

	# Scroll Container
	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(_content_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 10)
	_content_scroll.add_child(_content_vbox)


func open_with_context(ctx: Variant = {}, extra_ctx: String = "") -> void:
	if ctx is Dictionary:
		var d: Dictionary = ctx as Dictionary
		if d.has("tab"):
			active_tab = clampi(int(d.get("tab", 0)), 0, 3)
		elif d.has("subtab"):
			active_tab = clampi(int(d.get("subtab", 0)), 0, 3)
		elif d.has("tab_index"):
			active_tab = clampi(int(d.get("tab_index", 0)), 0, 3)
		var b_uid: String = str(d.get("bunny_uid", ""))
		if not b_uid.is_empty():
			_selected_bunny_uid = b_uid
	elif ctx is int:
		active_tab = clampi(int(ctx), 0, 3)
	if not extra_ctx.is_empty():
		_selected_bunny_uid = extra_ctx
	refresh_view()


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, 3)
	refresh_view()


func refresh_view() -> void:
	if _content_vbox == null:
		return
	_wire_signals()
	_update_wallet_strip()

	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i] as Button
		var tdef: Dictionary = TAB_DEFS[i] as Dictionary
		var col: Color = tdef.get("color", CandyTheme.PINK)
		CandyTheme.style_pill_button(btn, col, active_tab == i, 14)

	_lbl_caravan_timer = null
	_jar_visual = null
	_lbl_jar_stored = null
	_lbl_jar_pct = null
	for child in _content_vbox.get_children():
		child.queue_free()

	var meta: Node = _meta()
	if meta == null:
		_add_notice("⏳ 衣橱与糖果集市系统加载中，请稍候片刻～")
		return

	match active_tab:
		0:
			_build_wardrobe_tab(meta)
		1:
			_build_season_tab(meta)
		2:
			_build_caravan_tab(meta)
		3:
			_build_monetization_tab(meta)


func _update_wallet_strip() -> void:
	if _lbl_top_wallet == null:
		return
	var star_n: int = EconomyManager.get_currency("star_candy") if EconomyManager != null else 0
	var decor_n: int = EconomyManager.get_currency("decor_points") if EconomyManager != null else 0
	var sweet_n: int = EconomyManager.get_currency("sweetness") if EconomyManager != null else 0
	var meta: Node = _meta()
	var fest_n: int = int(meta.get("festival_tokens")) if (meta != null and meta.get("festival_tokens") != null) else 0
	_lbl_top_wallet.text = "⭐星星糖 %d   🎀装饰点 %d   💗甜蜜值 %d   🎫节日代币 %d" % [star_n, decor_n, sweet_n, fest_n]


# ==============================================================================
# Tab 0: 兔兔衣橱 (Costumes & Sets — 6 Sets + 24 Pieces)
# ==============================================================================

func _build_wardrobe_tab(meta: Node) -> void:
	var cdata_v: Variant = meta.get("costumes_data")
	var cdata: Dictionary = cdata_v as Dictionary if (cdata_v is Dictionary) else {}
	var sets_list: Array = cdata.get("sets", []) as Array if (cdata.get("sets", []) is Array) else []
	var pieces_list: Array = cdata.get("pieces", []) as Array if (cdata.get("pieces", []) is Array) else []
	var owned_v: Variant = meta.get("owned_costumes")
	var owned_map: Dictionary = owned_v as Dictionary if (owned_v is Dictionary) else {}

	var total_mult: float = 1.0
	if meta.has_method("get_total_costume_multiplier"):
		total_mult = float(meta.call("get_total_costume_multiplier"))
	var completed_sets: Array = []
	if meta.has_method("get_completed_costume_sets"):
		var cs_v: Variant = meta.call("get_completed_costume_sets")
		if cs_v is Array:
			completed_sets = cs_v as Array

	# Live Global Costume Multiplier Banner
	var mult_card := PanelContainer.new()
	mult_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(mult_card)

	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 3)
	mult_card.add_child(mvb)
	mvb.add_child(CandyTheme.make_label("✨ 装扮总产糖倍率：x%.2f  ·  已收集 %d / %d 件  ·  套装 %d / %d" % [total_mult, owned_map.size(), pieces_list.size(), completed_sets.size(), sets_list.size()], 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	mvb.add_child(CandyTheme.make_label("💡 拥有即生效，重复获得自动转碎片升级！选择下方兔兔即可自由换装～", 12, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))

	# Bunny Selector Bar
	var b_panel := PanelContainer.new()
	b_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 16, 2, 10, 8))
	_content_vbox.add_child(b_panel)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	b_panel.add_child(bvb)
	bvb.add_child(CandyTheme.make_label("🐰 选择试衣兔兔：", 13, CandyTheme.COCOA_DARK))

	var b_scroll := ScrollContainer.new()
	b_scroll.custom_minimum_size = Vector2(0, 42)
	b_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bvb.add_child(b_scroll)

	var b_hb := HBoxContainer.new()
	b_hb.add_theme_constant_override("separation", 6)
	b_scroll.add_child(b_hb)

	var bunny_uids: Array = GameManager.bunnies.keys() if GameManager != null else []
	if (_selected_bunny_uid.is_empty() or not bunny_uids.has(_selected_bunny_uid)) and not bunny_uids.is_empty():
		_selected_bunny_uid = str(bunny_uids[0])

	var selected_bunny: Dictionary = {}
	if GameManager != null and GameManager.bunnies.has(_selected_bunny_uid):
		selected_bunny = GameManager.bunnies[_selected_bunny_uid] as Dictionary

	for bu_v in bunny_uids:
		var bu: String = str(bu_v)
		var bd: Dictionary = GameManager.bunnies.get(bu, {}) as Dictionary
		var bbtn := Button.new()
		bbtn.text = "🐰 %s" % str(bd.get("name", "小兔"))
		bbtn.custom_minimum_size = Vector2(106, 34)
		CandyTheme.style_pill_button(bbtn, CandyTheme.PINK, _selected_bunny_uid == bu, 13)
		CandyTheme.attach_press_bounce(bbtn)
		bbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_selected_bunny_uid = bu
			refresh_view()
		)
		b_hb.add_child(bbtn)

	# 12 Costume Set Progress Accordion (collapsed by default so 3 rows of costume cards are immediately visible!)
	var set_name_by_id: Dictionary = {}
	for sv_n in sets_list:
		if sv_n is Dictionary:
			var sdn: Dictionary = sv_n as Dictionary
			set_name_by_id[str(sdn.get("id", ""))] = str(sdn.get("name", "主题套装"))

	var btn_sets_toggle := Button.new()
	btn_sets_toggle.text = "🎀 主题套装图鉴（已集齐 %d/%d 套 · %s）" % [completed_sets.size(), sets_list.size(), "点击收起 ▲" if _sets_expanded else "点击展开全部 ▼"]
	btn_sets_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_sets_toggle.custom_minimum_size = Vector2(0, 36)
	CandyTheme.style_pill_button(btn_sets_toggle, CandyTheme.PEACH, _sets_expanded, 13)
	CandyTheme.attach_press_bounce(btn_sets_toggle)
	btn_sets_toggle.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		_sets_expanded = not _sets_expanded
		refresh_view()
	)
	_content_vbox.add_child(btn_sets_toggle)

	if _sets_expanded:
		var set_grid := GridContainer.new()
		set_grid.columns = 2
		set_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		set_grid.add_theme_constant_override("h_separation", 8)
		set_grid.add_theme_constant_override("v_separation", 8)
		_content_vbox.add_child(set_grid)

		for sv in sets_list:
			if not (sv is Dictionary):
				continue
			var sd: Dictionary = sv as Dictionary
			var sid: String = str(sd.get("id", ""))
			var sname: String = str(sd.get("name", "主题套装"))
			var pids: Array = sd.get("piece_ids", []) as Array if (sd.get("piece_ids", []) is Array) else []
			var bonus_pct: int = int(round(float(sd.get("set_bonus_mult", 0.2)) * 100.0))
			var scol: Color = CandyTheme.parse_color(sd.get("color_hex", "#F9B8CE"), CandyTheme.PINK)
			var have_cnt: int = 0
			for pid_v in pids:
				if owned_map.has(str(pid_v)):
					have_cnt += 1
			var tot_cnt: int = maxi(1, pids.size())
			var is_full: bool = have_cnt >= tot_cnt

			var scard := PanelContainer.new()
			scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scard.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(scol.lerp(CandyTheme.WHITE, 0.52), CandyTheme.GREEN_MATCH if is_full else CandyTheme.COCOA, 2, 14, 2, 10, 7))
			set_grid.add_child(scard)

			var svb := VBoxContainer.new()
			svb.add_theme_constant_override("separation", 4)
			scard.add_child(svb)

			var shb := HBoxContainer.new()
			svb.add_child(shb)
			var lbl_sn := CandyTheme.make_label(sname, 13, CandyTheme.COCOA_DARK)
			lbl_sn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			shb.add_child(lbl_sn)
			shb.add_child(CandyTheme.make_label("%d/%d" % [have_cnt, tot_cnt], 12, CandyTheme.GREEN_MATCH if is_full else CandyTheme.COCOA_SOFT))

			svb.add_child(_make_progress_bar(float(have_cnt), float(tot_cnt), CandyTheme.GREEN_MATCH if is_full else CandyTheme.PINK_DEEP))
			svb.add_child(CandyTheme.make_label(("✅ 已集齐！全局产糖 +%d%%" if is_full else "集齐 %d/%d 额外 +%d%%") % ([bonus_pct] if is_full else [have_cnt, tot_cnt, bonus_pct]), 11, CandyTheme.GREEN_MATCH if is_full else CandyTheme.COCOA_SOFT))

	# 4 Slot Filter Pills (全部 / 头饰 / 服装 / 手持 / 面部)
	var filter_hb := HBoxContainer.new()
	filter_hb.add_theme_constant_override("separation", 5)
	_content_vbox.add_child(filter_hb)

	for sf_v in SLOT_FILTERS:
		var sf: Dictionary = sf_v as Dictionary
		var fid: String = str(sf.get("id", "all"))
		var fbtn := Button.new()
		fbtn.text = str(sf.get("label", ""))
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fbtn.custom_minimum_size = Vector2(0, 34)
		CandyTheme.style_pill_button(fbtn, CandyTheme.LAVENDER, _slot_filter == fid, 13)
		CandyTheme.attach_press_bounce(fbtn)
		fbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_slot_filter = fid
			refresh_view()
		)
		filter_hb.add_child(fbtn)

	# 24 Costume Pieces Grid (2 columns)
	var piece_grid := GridContainer.new()
	piece_grid.columns = 2
	piece_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piece_grid.add_theme_constant_override("h_separation", 8)
	piece_grid.add_theme_constant_override("v_separation", 8)
	_content_vbox.add_child(piece_grid)

	for pv in pieces_list:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var slot_s: String = str(pd.get("slot", "outfit"))
		if _slot_filter != "all" and slot_s != _slot_filter:
			continue
		_add_costume_piece_card(piece_grid, pd, owned_map, set_name_by_id, selected_bunny)


func _add_costume_piece_card(grid: GridContainer, pd: Dictionary, owned_map: Dictionary, set_names: Dictionary, sel_bunny: Dictionary) -> void:
	var pid: String = str(pd.get("id", ""))
	var pname: String = str(pd.get("name", "装扮单品"))
	var slot_s: String = str(pd.get("slot", "outfit"))
	var set_id: String = str(pd.get("set_id", ""))
	var rarity: String = str(pd.get("rarity", "common"))
	var base_b: float = float(pd.get("base_bonus_mult", 0.05))
	var lv_step: float = float(pd.get("level_bonus_step", 0.02))
	var shards_need: int = maxi(1, int(pd.get("shards_per_level", 3)))
	var fcol: Color = CandyTheme.parse_color(pd.get("color_hex", "#FAD4E2"), CandyTheme.PINK)
	var acol: Color = CandyTheme.parse_color(pd.get("accent_hex", "#FFFFFF"), CandyTheme.WHITE)
	var emo: String = str(pd.get("emoji", "👗"))

	var is_owned: bool = owned_map.has(pid)
	var own_d: Dictionary = owned_map.get(pid, {}) as Dictionary if is_owned else {}
	var lv: int = maxi(1, int(own_d.get("level", 1)))
	var shards: int = maxi(0, int(own_d.get("shards", 0)))
	var cur_bonus: float = base_b + float(lv - 1) * lv_step
	var r_border: Color = CandyTheme.get_rarity_border(rarity)

	var eq_key: String = _slot_to_bunny_equip_key(slot_s)
	var is_equipped: bool = (not sel_bunny.is_empty()) and (str(sel_bunny.get(eq_key, "")) == pid)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = CandyTheme.WHITE if is_owned else CandyTheme.CREAM_ALT
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg_col, r_border if is_owned else CandyTheme.COCOA_SOFT, 3 if is_owned else 2, 16, 3 if is_owned else 0, 9, 9))
	grid.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	vb.add_child(top_hb)

	top_hb.add_child(CostumeIconBadge.new(fcol, acol, r_border, emo, is_owned, pid, slot_s, str(pd.get("art_path", ""))))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	top_hb.add_child(info_vb)

	var lbl_n := CandyTheme.make_label(pname, 13, CandyTheme.COCOA_DARK if is_owned else CandyTheme.COCOA_SOFT)
	lbl_n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(lbl_n)

	var slot_cn: String = _slot_cn(slot_s)
	var rar_tag: String = CandyTheme.get_rarity_label(rarity).strip_edges().split(" ")[0]
	info_vb.add_child(CandyTheme.make_label("[%s] %s · +%.0f%%" % [rar_tag, slot_cn, cur_bonus * 100.0], 11, r_border if is_owned else CandyTheme.COCOA_SOFT))
	info_vb.add_child(CandyTheme.make_label(str(set_names.get(set_id, "")), 10, CandyTheme.COCOA_SOFT))

	if is_owned:
		var sh_hb := HBoxContainer.new()
		sh_hb.add_theme_constant_override("separation", 6)
		vb.add_child(sh_hb)
		sh_hb.add_child(CandyTheme.make_label("Lv.%d" % lv, 12, Color("#B87320")))
		var spb := _make_progress_bar(float(shards % shards_need), float(shards_need), CandyTheme.LAVENDER_DEEP)
		spb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sh_hb.add_child(spb)
		sh_hb.add_child(CandyTheme.make_label("碎片 %d/%d" % [shards % shards_need, shards_need], 11, CandyTheme.COCOA_SOFT))

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 34)
		if is_equipped:
			btn.text = "✅ 已穿戴"
			btn.disabled = true
			CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 12, 2, 13)
		else:
			btn.text = "👗 为所选兔穿戴"
			CandyTheme.style_button(btn, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 12, 3, 13)
			btn.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("equip_costume_piece") and not _selected_bunny_uid.is_empty():
					var ok: bool = bool(m.call("equip_costume_piece", _selected_bunny_uid, pid))
					CandyTheme.play_sfx("pop" if ok else "click")
					refresh_view()
			)
		vb.add_child(btn)
	else:
		var btn_l := Button.new()
		btn_l.text = "🔒 裁缝 / 赛季 / 扭蛋获取"
		btn_l.disabled = true
		btn_l.custom_minimum_size = Vector2(0, 32)
		CandyTheme.style_button(btn_l, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 12, 2, 11)
		vb.add_child(btn_l)


# ==============================================================================
# Tab 1: 四季赛季 & 7日签到 & 节日代币商店
# ==============================================================================

func _build_season_tab(meta: Node) -> void:
	var sdata_v: Variant = meta.get("seasons_data")
	var sdata: Dictionary = sdata_v as Dictionary if (sdata_v is Dictionary) else {}
	var active_sid: String = str(meta.get("active_season_id")) if meta.get("active_season_id") != null else "spring_sakura"
	var s_xp: int = int(meta.get("season_xp")) if meta.get("season_xp") != null else 0
	var s_lv: int = maxi(1, int(meta.get("season_level")) if meta.get("season_level") != null else 1)
	var prem_on: bool = bool(meta.get("season_premium_unlocked")) if meta.get("season_premium_unlocked") != null else false
	var claimed_free: Dictionary = meta.get("season_claimed_free") as Dictionary if (meta.get("season_claimed_free") is Dictionary) else {}
	var claimed_prem: Dictionary = meta.get("season_claimed_premium") as Dictionary if (meta.get("season_claimed_premium") is Dictionary) else {}
	var fest_tokens: int = int(meta.get("festival_tokens")) if meta.get("festival_tokens") != null else 0
	var login_day: int = maxi(1, int(meta.get("login_day_count")) if meta.get("login_day_count") != null else 1)
	var login_claimed: Dictionary = meta.get("login_claimed_days") as Dictionary if (meta.get("login_claimed_days") is Dictionary) else {}

	# 1. Season Switcher Pill Bar
	var sw_hb := HBoxContainer.new()
	sw_hb.add_theme_constant_override("separation", 6)
	_content_vbox.add_child(sw_hb)

	for sp_v in SEASON_PILLS:
		var sp: Dictionary = sp_v as Dictionary
		var sid: String = str(sp.get("id", ""))
		var btn := Button.new()
		btn.text = str(sp.get("label", ""))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		CandyTheme.style_pill_button(btn, sp.get("color", CandyTheme.PINK), active_sid == sid, 13)
		CandyTheme.attach_press_bounce(btn)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			var m: Node = _meta()
			if m != null and m.has_method("switch_demo_season_pass"):
				m.call("switch_demo_season_pass", sid)
				refresh_view()
		)
		sw_hb.add_child(btn)

	# 2. 7-Day Login Calendar
	var login_card := PanelContainer.new()
	login_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 18, 3, 10, 10))
	_content_vbox.add_child(login_card)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 6)
	login_card.add_child(lvb)
	lvb.add_child(CandyTheme.make_label("📅 7 日暖心签到日历（当前累计登录第 %d 天）" % login_day, 15, CandyTheme.COCOA_DARK))

	var login_grid := GridContainer.new()
	login_grid.columns = 4
	login_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	login_grid.add_theme_constant_override("h_separation", 6)
	login_grid.add_theme_constant_override("v_separation", 6)
	lvb.add_child(login_grid)

	var login_defs: Array = sdata.get("login_rewards", []) as Array if (sdata.get("login_rewards", []) is Array) else []
	for ld_v in login_defs:
		if not (ld_v is Dictionary):
			continue
		var ld: Dictionary = ld_v as Dictionary
		var day_n: int = int(ld.get("day", 1))
		var is_cl: bool = bool(login_claimed.get(str(day_n), login_claimed.get(day_n, false)))
		var can_cl: bool = (day_n <= login_day) and (not is_cl)
		var rew_short: String = _format_rewards_short(ld.get("rewards", []))

		var dbtn := Button.new()
		dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dbtn.custom_minimum_size = Vector2(0, 64)
		if is_cl:
			dbtn.text = "第%d天 ✅\n已签到" % day_n
			dbtn.disabled = true
			CandyTheme.style_button(dbtn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 12, 2, 11)
		elif can_cl:
			dbtn.text = "第%d天 🎁\n%s" % [day_n, rew_short]
			CandyTheme.style_button(dbtn, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 12, 3, 11)
			dbtn.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("claim_login_day"):
					var ok: bool = bool(m.call("claim_login_day", day_n))
					CandyTheme.play_sfx("reward" if ok else "click")
					refresh_view()
			)
		else:
			dbtn.text = "第%d天 🔒\n%s" % [day_n, rew_short]
			dbtn.disabled = true
			CandyTheme.style_button(dbtn, CandyTheme.CREAM, CandyTheme.COCOA_SOFT, 12, 2, 11)
		login_grid.add_child(dbtn)

	# Find active season def
	var cur_season: Dictionary = {}
	var seasons_arr: Array = sdata.get("seasons", []) as Array if (sdata.get("seasons", []) is Array) else []
	for sv in seasons_arr:
		if sv is Dictionary and str((sv as Dictionary).get("id", "")) == active_sid:
			cur_season = sv as Dictionary
			break
	if cur_season.is_empty() and not seasons_arr.is_empty():
		cur_season = seasons_arr[0] as Dictionary

	var s_name: String = str(cur_season.get("name", "春樱糖果祭"))
	var s_sub: String = str(cur_season.get("banner_subtitle", "完成糖果屋日常即可累计赛季经验，解锁双轨好礼！"))
	var s_col: Color = CandyTheme.parse_color(cur_season.get("theme_color_hex", "#F9B8CE"), CandyTheme.PINK)
	var prem_cost: int = int(sdata.get("premium_cost_star_candy", sdata.get("premium_star_candy_cost", 100)))
	var xp_per_tier: int = maxi(1, int(sdata.get("xp_per_level", cur_season.get("xp_per_tier", 100))))
	var aura_pct: int = int(round(float(cur_season.get("aura_bonus_mult", 0.1)) * 100.0))

	# 3. Season Pass Banner + Unlock Premium Button
	var pass_banner := PanelContainer.new()
	pass_banner.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(s_col.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 20, 4, 12, 10))
	_content_vbox.add_child(pass_banner)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 6)
	pass_banner.add_child(pvb)

	var phb := HBoxContainer.new()
	phb.add_theme_constant_override("separation", 8)
	pvb.add_child(phb)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	phb.add_child(title_vb)
	title_vb.add_child(CandyTheme.make_label("✨ %s · Lv.%d / 10" % [s_name, mini(s_lv, 10)], 17, CandyTheme.COCOA_DARK))
	var sub_l := CandyTheme.make_label(s_sub, 12, CandyTheme.COCOA_SOFT)
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(sub_l)

	var btn_prem := Button.new()
	btn_prem.custom_minimum_size = Vector2(154, 44)
	if prem_on:
		btn_prem.text = "👑 高级通行证已启"
		btn_prem.disabled = true
		CandyTheme.style_button(btn_prem, CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 2, 13)
	else:
		btn_prem.text = "👑 解锁高级 ⭐%d" % prem_cost
		CandyTheme.style_button(btn_prem, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 13)
		btn_prem.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("unlock_season_premium"):
				var ok: bool = bool(m.call("unlock_season_premium"))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	phb.add_child(btn_prem)

	var xp_hb := HBoxContainer.new()
	xp_hb.add_theme_constant_override("separation", 8)
	pvb.add_child(xp_hb)
	var xp_bar := _make_progress_bar(float(s_xp % xp_per_tier), float(xp_per_tier), CandyTheme.LAVENDER_DEEP)
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_hb.add_child(xp_bar)
	xp_hb.add_child(CandyTheme.make_label("XP %d/%d · 赛季光环+%d%%" % [s_xp % xp_per_tier, xp_per_tier, aura_pct], 12, CandyTheme.COCOA_DARK))

	# Dual-track 10-tier rows
	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 8)
	_content_vbox.add_child(col_hdr)
	var h0 := CandyTheme.make_label("阶数", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	h0.custom_minimum_size = Vector2(54, 0)
	col_hdr.add_child(h0)
	var h1 := CandyTheme.make_label("🎁 免费路线 (Free)", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	h1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hdr.add_child(h1)
	var h2 := CandyTheme.make_label("👑 高级路线 (Premium)", 13, Color("#B87320"), HORIZONTAL_ALIGNMENT_CENTER)
	h2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hdr.add_child(h2)

	var tiers: Array = cur_season.get("tiers", []) as Array if (cur_season.get("tiers", []) is Array) else []
	for tv in tiers:
		if tv is Dictionary:
			_add_season_tier_row(tv as Dictionary, s_lv, prem_on, claimed_free, claimed_prem)

	# 4. Festival Token Shop (节日代币商店)
	_content_vbox.add_child(CandyTheme.make_label("🎪 节日代币商店（当前持有 🎫 %d）" % fest_tokens, 16, CandyTheme.COCOA_DARK))
	var fshop: Array = cur_season.get("festival_shop", []) as Array if (cur_season.get("festival_shop", []) is Array) else []
	if fshop.is_empty():
		var top_fshop_v: Variant = sdata.get("festival_shop", sdata.get("event_shop", []))
		if top_fshop_v is Array:
			fshop = top_fshop_v as Array
	var fshop_bought: Dictionary = meta.get("festival_shop_bought") as Dictionary if (meta.get("festival_shop_bought") is Dictionary) else {}
	var fgrid := GridContainer.new()
	fgrid.columns = 2
	fgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fgrid.add_theme_constant_override("h_separation", 8)
	fgrid.add_theme_constant_override("v_separation", 8)
	_content_vbox.add_child(fgrid)

	for fv in fshop:
		if not (fv is Dictionary):
			continue
		var fd: Dictionary = fv as Dictionary
		var item_id: String = str(fd.get("id", ""))
		var iname: String = str(fd.get("name", "节日限定"))
		var cost_t: int = int(fd.get("cost_tokens", fd.get("cost", 50)))
		var max_p: int = int(fd.get("max_purchases", fd.get("limit", 99)))
		var bought_n: int = int(fshop_bought.get(item_id, 0))
		var sold_out_f: bool = (max_p > 0 and bought_n >= max_p)
		var rew_v: Variant = fd.get("reward", fd.get("rewards", {}))

		var fcard := PanelContainer.new()
		fcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fcard.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT if sold_out_f else CandyTheme.WHITE, CandyTheme.COCOA, 2, 16, 2, 10, 8))
		fgrid.add_child(fcard)

		var fvb := VBoxContainer.new()
		fvb.add_theme_constant_override("separation", 4)
		fcard.add_child(fvb)
		var l_fn := CandyTheme.make_label(iname, 13, CandyTheme.COCOA_DARK)
		l_fn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fvb.add_child(l_fn)
		fvb.add_child(CandyTheme.make_label("内容：%s · 限购 %d/%d" % [_format_rewards_short(rew_v), maxi(0, max_p - bought_n), max_p], 11, CandyTheme.COCOA_SOFT))

		var b_buy := Button.new()
		b_buy.text = "✅ 已兑完" if sold_out_f else ("🎫 %d 兑换" % cost_t)
		b_buy.custom_minimum_size = Vector2(0, 34)
		b_buy.disabled = sold_out_f or (fest_tokens < cost_t)
		CandyTheme.style_button(b_buy, CandyTheme.PINK_BRIGHT if (not sold_out_f and fest_tokens >= cost_t) else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 2, 12)
		b_buy.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("buy_festival_item"):
				var ok: bool = bool(m.call("buy_festival_item", item_id))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
		fvb.add_child(b_buy)


func _add_season_tier_row(td: Dictionary, cur_lv: int, prem_on: bool, claimed_free: Dictionary, claimed_prem: Dictionary) -> void:
	var tier_n: int = int(td.get("tier", 1))
	var unlocked: bool = cur_lv >= tier_n
	var free_cl: bool = bool(claimed_free.get(str(tier_n), claimed_free.get(tier_n, false)))
	var prem_cl: bool = bool(claimed_prem.get(str(tier_n), claimed_prem.get(tier_n, false)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_content_vbox.add_child(row)

	# Tier Badge
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(54, 52)
	badge.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_GOLD if unlocked else CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2, 14, 1, 0, 0))
	row.add_child(badge)
	badge.add_child(CandyTheme.make_label("Lv.%d" % tier_n, 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	# Free Track Button
	var f_txt: String = _format_rewards_short(td.get("free_reward", {}))
	var btn_f := Button.new()
	btn_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_f.custom_minimum_size = Vector2(0, 52)
	if free_cl:
		btn_f.text = "✅ %s" % f_txt
		btn_f.disabled = true
		CandyTheme.style_button(btn_f, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 12)
	elif unlocked:
		btn_f.text = "🎁 领取 %s" % f_txt
		CandyTheme.style_button(btn_f, CandyTheme.GREEN_SOFT, CandyTheme.COCOA_DARK, 14, 3, 12)
		btn_f.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_season_tier"):
				var ok: bool = bool(m.call("claim_season_tier", tier_n, false))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	else:
		btn_f.text = "🔒 %s" % f_txt
		btn_f.disabled = true
		CandyTheme.style_button(btn_f, CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 14, 2, 12)
	row.add_child(btn_f)

	# Premium Track Button
	var p_txt: String = _format_rewards_short(td.get("premium_reward", {}))
	var btn_p := Button.new()
	btn_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_p.custom_minimum_size = Vector2(0, 52)
	if prem_cl:
		btn_p.text = "✅ %s" % p_txt
		btn_p.disabled = true
		CandyTheme.style_button(btn_p, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 12)
	elif unlocked and prem_on:
		btn_p.text = "👑 领取 %s" % p_txt
		CandyTheme.style_button(btn_p, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 12)
		btn_p.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_season_tier"):
				var ok: bool = bool(m.call("claim_season_tier", tier_n, true))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	else:
		btn_p.text = ("👑 %s" if not prem_on else "🔒 %s") % p_txt
		btn_p.disabled = true
		CandyTheme.style_button(btn_p, CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.55), CandyTheme.COCOA_SOFT, 14, 2, 12)
	row.add_child(btn_p)


# ==============================================================================
# Tab 2: 巡回糖果马车 (Caravan Shop)
# ==============================================================================

func _build_caravan_tab(meta: Node) -> void:
	var refresh_left: float = float(meta.get("caravan_refresh_left")) if meta.get("caravan_refresh_left") != null else 0.0
	var ad_free: bool = bool(meta.get("ad_remover_owned")) if meta.get("ad_remover_owned") != null else false
	var items_v: Variant = meta.get("caravan_items")
	var items: Array = items_v as Array if (items_v is Array) else []

	# Banner with live countdown + Refresh buttons
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 20, 4, 12, 10))
	_content_vbox.add_child(top_card)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	top_card.add_child(tvb)

	tvb.add_child(CandyTheme.make_label("🎠 巡回糖果马车 · 限时轮换珍品货架", 17, CandyTheme.COCOA_DARK))
	_lbl_caravan_timer = CandyTheme.make_label("⏱ 距离下次马车补货：%s" % CandyTheme.format_duration(refresh_left), 14, CandyTheme.COCOA_SOFT)
	tvb.add_child(_lbl_caravan_timer)

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 8)
	tvb.add_child(btn_hb)

	var offers_v_c: Variant = meta.get("offers_data")
	var offers_c: Dictionary = offers_v_c as Dictionary if (offers_v_c is Dictionary) else {}
	var ref_cost: int = maxi(0, int(offers_c.get("caravan_refresh_cost", 20)))

	var btn_ref_paid := Button.new()
	btn_ref_paid.text = "👑 免广免费刷新" if ad_free else ("🔄 立即换一批 (⭐%d)" % ref_cost)
	btn_ref_paid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ref_paid.custom_minimum_size = Vector2(0, 38)
	CandyTheme.style_button(btn_ref_paid, CandyTheme.PEACH, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn_ref_paid.pressed.connect(func() -> void:
		var m: Node = _meta()
		if m != null and m.has_method("refresh_caravan_shop"):
			var ok: bool = bool(m.call("refresh_caravan_shop", false))
			CandyTheme.play_sfx("pop" if ok else "click")
			refresh_view()
	)
	btn_hb.add_child(btn_ref_paid)

	var btn_ref_free := Button.new()
	btn_ref_free.text = "👑 免广免费刷新" if ad_free else "🎬 免费刷新(模拟)"
	btn_ref_free.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ref_free.custom_minimum_size = Vector2(0, 38)
	CandyTheme.style_button(btn_ref_free, CandyTheme.STAR_GOLD if ad_free else CandyTheme.SKY, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn_ref_free.pressed.connect(func() -> void:
		var m: Node = _meta()
		if m != null and m.has_method("refresh_caravan_shop"):
			var ok: bool = bool(m.call("refresh_caravan_shop", true))
			CandyTheme.play_sfx("reward" if ok else "click")
			refresh_view()
	)
	btn_hb.add_child(btn_ref_free)

	if items.is_empty():
		_add_notice("🎠 马车正在装货中，点一下「免费刷新」召唤商品吧！")
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_vbox.add_child(grid)

	for i in range(items.size()):
		var iv: Variant = items[i]
		if iv is Dictionary:
			_add_caravan_offer_card(grid, i, iv as Dictionary)


func _add_caravan_offer_card(grid: GridContainer, idx: int, od: Dictionary) -> void:
	var oname: String = str(od.get("name", "马车好物"))
	var tag_s: String = str(od.get("tag", "热卖"))
	var stock_left: int = maxi(0, int(od.get("stock_left", 1)))
	var max_stock: int = maxi(1, int(od.get("max_stock", od.get("sales_cap", 1))))
	var cost_type: String = str(od.get("cost_type", "decor_points"))
	var cost_amt: int = int(od.get("cost_amount", 30))
	var rew_v: Variant = od.get("reward", {})

	var sold_out: bool = stock_left <= 0
	var can_afford: bool = (EconomyManager == null) or EconomyManager.can_afford_currency(cost_type, cost_amt)

	var tag_col: Color = CandyTheme.PINK_BRIGHT
	if tag_s == "稀有" or tag_s == "限量":
		tag_col = CandyTheme.LAVENDER
	elif tag_s == "折扣" or tag_s == "超值" or tag_s == "必买":
		tag_col = CandyTheme.STAR_GOLD
	elif tag_s == "新鲜" or tag_s == "好玩":
		tag_col = CandyTheme.MINT

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT if sold_out else CandyTheme.WHITE, CandyTheme.COCOA_SOFT if sold_out else CandyTheme.COCOA, 3, 18, 3 if not sold_out else 0, 10, 10))
	grid.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 6)
	vb.add_child(top_hb)

	var tag_p := PanelContainer.new()
	tag_p.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(tag_col, CandyTheme.COCOA, 1, 7, 1))
	top_hb.add_child(tag_p)
	tag_p.add_child(CandyTheme.make_label("🏷️ %s" % tag_s, 11, CandyTheme.COCOA_DARK))

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(sp)
	top_hb.add_child(CandyTheme.make_label("限购 %d/%d" % [stock_left, max_stock], 11, CandyTheme.RED_WARN if sold_out else CandyTheme.COCOA_SOFT))

	var lbl_n := CandyTheme.make_label(oname, 14, CandyTheme.COCOA_DARK if not sold_out else CandyTheme.COCOA_SOFT)
	lbl_n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_n)

	var lbl_r := CandyTheme.make_label("🎁 %s" % _format_rewards_short(rew_v), 12, CandyTheme.COCOA_SOFT)
	lbl_r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_r)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	if sold_out:
		btn.text = "✅ 已售罄"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 12, 2, 13)
	else:
		btn.text = "%s 购买" % _format_cost(cost_type, cost_amt)
		btn.disabled = not can_afford
		CandyTheme.style_button(btn, CandyTheme.STAR_YELLOW if can_afford else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 3, 13)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("buy_caravan_item"):
				var ok: bool = bool(m.call("buy_caravan_item", idx))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	vb.add_child(btn)


func _tick_caravan_timer() -> void:
	if _lbl_caravan_timer == null or not is_instance_valid(_lbl_caravan_timer):
		return
	var meta: Node = _meta()
	if meta == null:
		return
	var left: float = float(meta.get("caravan_refresh_left")) if meta.get("caravan_refresh_left") != null else 0.0
	_lbl_caravan_timer.text = "⏱ 距离下次马车补货：%s" % CandyTheme.format_duration(left)


# ==============================================================================
# Tab 3: 糖罐 · 跳跃 · 福利 (Monetization Simulation Loop)
# ==============================================================================

func _build_monetization_tab(meta: Node) -> void:
	var offers_v: Variant = meta.get("offers_data")
	var offers: Dictionary = offers_v as Dictionary if (offers_v is Dictionary) else {}

	# --- 1. 丰饶糖罐 (Abundance Jar) ---
	var fill_ratio: float = clampf(float(meta.get("abundance_jar_fill_ratio")) if meta.get("abundance_jar_fill_ratio") != null else 0.0, 0.0, 1.0)
	var stored_gold: Variant = meta.get("abundance_jar_stored_gold")
	var jar_claims: int = int(meta.get("abundance_jar_claims")) if meta.get("abundance_jar_claims") != null else 0
	var jar_cap: Variant = meta.call("get_abundance_jar_cap") if meta.has_method("get_abundance_jar_cap") else BigNumber.from_float(1000.0)

	var jar_card := PanelContainer.new()
	jar_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.35), Color("#C98924"), 3, 20, 4, 14, 12))
	_content_vbox.add_child(jar_card)

	var jhb := HBoxContainer.new()
	jhb.add_theme_constant_override("separation", 12)
	jar_card.add_child(jhb)

	_jar_visual = AbundanceJarVisual.new(fill_ratio)
	jhb.add_child(_jar_visual)

	var jvb := VBoxContainer.new()
	jvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jvb.add_theme_constant_override("separation", 5)
	jhb.add_child(jvb)

	jvb.add_child(CandyTheme.make_label("🍯 丰饶糖罐 (Abundance Jar)", 17, CandyTheme.COCOA_DARK))
	_lbl_jar_pct = CandyTheme.make_label("充能进度：%d%%  ·  已砸开 %d 次" % [int(round(fill_ratio * 100.0)), jar_claims], 13, CandyTheme.COCOA_SOFT)
	jvb.add_child(_lbl_jar_pct)
	_lbl_jar_stored = CandyTheme.make_label("🪙 已存金币：%s / 上限 %s" % [CandyTheme.format_big(stored_gold), CandyTheme.format_big(jar_cap)], 14, Color("#B87320"))
	jvb.add_child(_lbl_jar_stored)
	jvb.add_child(CandyTheme.make_label("每次生产糖果都会自动往糖罐里蓄入额外金币！", 11, CandyTheme.COCOA_SOFT))

	var jar_btn_hb := HBoxContainer.new()
	jar_btn_hb.add_theme_constant_override("separation", 8)
	jvb.add_child(jar_btn_hb)

	var ad_on_jar: bool = bool(meta.get("ad_remover_owned")) if meta.get("ad_remover_owned") != null else false
	var btn_jar := Button.new()
	btn_jar.text = "👑 免广双倍砸开！" if ad_on_jar else "🔨 砸开领取糖罐"
	btn_jar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_jar.custom_minimum_size = Vector2(0, 40)
	btn_jar.disabled = (fill_ratio <= 0.005)
	CandyTheme.style_button(btn_jar, CandyTheme.STAR_GOLD if fill_ratio > 0.005 else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn_jar.pressed.connect(func() -> void:
		var m: Node = _meta()
		if m != null and m.has_method("claim_abundance_jar"):
			m.call("claim_abundance_jar", false)
			CandyTheme.play_sfx("reward")
			refresh_view()
	)
	jar_btn_hb.add_child(btn_jar)

	if not ad_on_jar:
		var btn_jar_2x := Button.new()
		btn_jar_2x.text = "✨ 双倍领取 (模拟)"
		btn_jar_2x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_jar_2x.custom_minimum_size = Vector2(0, 40)
		btn_jar_2x.disabled = (fill_ratio <= 0.005)
		CandyTheme.style_button(btn_jar_2x, CandyTheme.PINK_BRIGHT if fill_ratio > 0.005 else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 13)
		btn_jar_2x.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_abundance_jar"):
				m.call("claim_abundance_jar", true)
				CandyTheme.play_sfx("reward")
				refresh_view()
		)
		jar_btn_hb.add_child(btn_jar_2x)

	# --- 2. 时间跳跃 (Time Warp: 1h / 4h / 8h) ---
	_content_vbox.add_child(CandyTheme.make_label("⏳ 时间跳跃沙漏（瞬间结算全塔产值！）", 16, CandyTheme.COCOA_DARK))
	var warps: Array = offers.get("time_warps", []) as Array if (offers.get("time_warps", []) is Array) else []
	if warps.is_empty():
		warps = [
			{"id": "warp_1h", "name": "1小时跳跃", "hours": 1.0, "cost_star_candy": 30, "tag": "轻量"},
			{"id": "warp_4h", "name": "4小时跳跃", "hours": 4.0, "cost_star_candy": 95, "tag": "超值"},
			{"id": "warp_8h", "name": "8小时跳跃", "hours": 8.0, "cost_star_candy": 165, "tag": "精选"},
		]

	var warp_hb := HBoxContainer.new()
	warp_hb.add_theme_constant_override("separation", 8)
	_content_vbox.add_child(warp_hb)

	var cps: BigNumber = BigNumber.from_float(10.0)
	if EconomyManager != null and EconomyManager.has_method("get_total_cps"):
		var c: BigNumber = EconomyManager.get_total_cps()
		if c != null and not c.is_zero():
			cps = c

	var warp_cols: Array = [CandyTheme.SKY, CandyTheme.LAVENDER, CandyTheme.PINK]
	for wi in range(warps.size()):
		var wv: Variant = warps[wi]
		if not (wv is Dictionary):
			continue
		var wd: Dictionary = wv as Dictionary
		var pack_id: String = str(wd.get("id", "warp_1h"))
		var hours: float = float(wd.get("hours", 1.0))
		var cost_star: int = int(wd.get("cost_star_candy", 30))
		var tag_s: String = str(wd.get("tag", ""))
		var gold_est: BigNumber = cps.mul_float(hours * 3600.0)
		var wcol: Color = warp_cols[wi % warp_cols.size()]

		var wcard := PanelContainer.new()
		wcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wcard.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(wcol.lerp(CandyTheme.WHITE, 0.55), CandyTheme.COCOA, 3, 18, 3, 9, 9))
		warp_hb.add_child(wcard)

		var wvb := VBoxContainer.new()
		wvb.add_theme_constant_override("separation", 4)
		wcard.add_child(wvb)

		var tpill := PanelContainer.new()
		tpill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(wcol, CandyTheme.COCOA, 1, 6, 1))
		wvb.add_child(tpill)
		tpill.add_child(CandyTheme.make_label(tag_s if not tag_s.is_empty() else "时光沙漏", 11, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

		wvb.add_child(CandyTheme.make_label("⚡ %.0f 小时" % hours, 17, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))
		wvb.add_child(CandyTheme.make_label("立得 🪙 %s" % CandyTheme.format_big(gold_est), 12, Color("#B87320"), HORIZONTAL_ALIGNMENT_CENTER))

		var can_star: bool = (EconomyManager == null) or EconomyManager.can_afford_currency("star_candy", cost_star)
		var btn_w := Button.new()
		btn_w.text = "⭐ %d 跳跃" % cost_star
		btn_w.custom_minimum_size = Vector2(0, 36)
		btn_w.disabled = not can_star
		CandyTheme.style_button(btn_w, CandyTheme.STAR_GOLD if can_star else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 3, 13)
		btn_w.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("buy_time_warp"):
				var res_v: Variant = m.call("buy_time_warp", pack_id)
				var ok: bool = (res_v is Dictionary) and bool((res_v as Dictionary).get("ok", false))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
		wvb.add_child(btn_w)

	# --- 3. 连环阶梯福利 (Chained Offers — 6 Steps) ---
	var cur_step: int = int(meta.get("chained_offer_step")) if meta.get("chained_offer_step") != null else 0
	var chain_arr: Array = offers.get("chained_offers", []) as Array if (offers.get("chained_offers", []) is Array) else []
	_content_vbox.add_child(CandyTheme.make_label("🎁 连环阶梯福利（免费 → 特惠 → 免费 → 终极礼 · 当前第 %d/%d 阶）" % [mini(cur_step + 1, maxi(1, chain_arr.size())), maxi(1, chain_arr.size())], 15, CandyTheme.COCOA_DARK))

	for ci in range(chain_arr.size()):
		var cv: Variant = chain_arr[ci]
		if not (cv is Dictionary):
			continue
		var cd: Dictionary = cv as Dictionary
		var step_idx: int = int(cd.get("step", ci))
		var stitle: String = str(cd.get("title", "第 %d 阶惊喜" % (step_idx + 1)))
		var ssub: String = str(cd.get("subtitle", ""))
		var ctype: String = str(cd.get("cost_type", "free"))
		var camt: int = int(cd.get("cost_amount", 0))
		var is_free: bool = (ctype == "free" or camt <= 0)
		var is_claimed: bool = step_idx < cur_step
		var is_current: bool = step_idx == cur_step

		var ccard := PanelContainer.new()
		var cbg: Color = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.52) if is_claimed else (CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.35) if is_current else CandyTheme.CREAM_ALT)
		ccard.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(cbg, Color("#C98924") if is_current else CandyTheme.COCOA, 3 if is_current else 2, 16, 3 if is_current else 1, 12, 9))
		_content_vbox.add_child(ccard)

		var chb := HBoxContainer.new()
		chb.add_theme_constant_override("separation", 10)
		ccard.add_child(chb)

		var step_badge := PanelContainer.new()
		step_badge.custom_minimum_size = Vector2(46, 46)
		step_badge.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.GREEN_SOFT if is_free else CandyTheme.PINK, CandyTheme.COCOA, 2, 14, 0, 0, 0))
		chb.add_child(step_badge)
		step_badge.add_child(CandyTheme.make_label("免费" if is_free else "阶%d" % (step_idx + 1), 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

		var cvb := VBoxContainer.new()
		cvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cvb.add_theme_constant_override("separation", 3)
		chb.add_child(cvb)
		cvb.add_child(CandyTheme.make_label("%d. %s" % [step_idx + 1, stitle], 14, CandyTheme.COCOA_DARK))
		if not ssub.is_empty():
			var l_sub := CandyTheme.make_label(ssub, 11, CandyTheme.COCOA_SOFT)
			l_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cvb.add_child(l_sub)
		var l_rew := CandyTheme.make_label("🎁 %s" % _format_rewards_list(cd.get("rewards", [])), 12, Color("#7E5CC2"))
		l_rew.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(l_rew)

		var btn_c := Button.new()
		btn_c.custom_minimum_size = Vector2(108, 42)
		if is_claimed:
			btn_c.text = "✅ 已领取"
			btn_c.disabled = true
			CandyTheme.style_button(btn_c, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 13, 2, 13)
		elif is_current:
			var afford_ok: bool = is_free or (EconomyManager == null) or EconomyManager.can_afford_currency(ctype, camt)
			btn_c.text = "🎁 免费领" if is_free else ("%s 领取" % _format_cost(ctype, camt))
			btn_c.disabled = not afford_ok
			CandyTheme.style_button(btn_c, CandyTheme.STAR_GOLD if afford_ok else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 13, 3, 13)
			btn_c.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("claim_chained_offer_step"):
					var ok: bool = bool(m.call("claim_chained_offer_step", step_idx))
					CandyTheme.play_sfx("reward" if ok else "click")
					refresh_view()
			)
		else:
			btn_c.text = "🔒 待解锁"
			btn_c.disabled = true
			CandyTheme.style_button(btn_c, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 13, 2, 12)
		chb.add_child(btn_c)

	# --- 4. 免广告特权模拟开关 (AdRemover Mock) ---
	var ad_owned: bool = bool(meta.get("ad_remover_owned")) if meta.get("ad_remover_owned") != null else false
	var ad_card := PanelContainer.new()
	ad_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.35), CandyTheme.LAVENDER_DEEP if ad_owned else CandyTheme.COCOA, 3, 20, 4, 14, 12))
	_content_vbox.add_child(ad_card)

	var ahb := HBoxContainer.new()
	ahb.add_theme_constant_override("separation", 10)
	ad_card.add_child(ahb)

	var avb := VBoxContainer.new()
	avb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avb.add_theme_constant_override("separation", 3)
	ahb.add_child(avb)
	avb.add_child(CandyTheme.make_label("👑 免广告特权卡（AdRemover 零广告体验模拟）", 15, CandyTheme.COCOA_DARK))
	var ad_desc := CandyTheme.make_label(
		"✨ 已激活！全场马车免费刷新、限时事件双倍、家具店刷新均享零广告直领！" if ad_owned else "📺 当前未激活，点击右侧开关即可一键切换体验永久免广告尊享模式～",
		12,
		CandyTheme.GREEN_MATCH if ad_owned else CandyTheme.COCOA_SOFT
	)
	ad_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	avb.add_child(ad_desc)

	var btn_ad := Button.new()
	btn_ad.text = "✅ 已开启\n点击关闭" if ad_owned else "👑 开启免广\n体验特权"
	btn_ad.custom_minimum_size = Vector2(118, 48)
	CandyTheme.style_button(btn_ad, CandyTheme.MINT if ad_owned else CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn_ad.pressed.connect(func() -> void:
		var m: Node = _meta()
		if m != null and m.has_method("toggle_ad_remover_demo"):
			var now_on: bool = bool(m.call("toggle_ad_remover_demo"))
			CandyTheme.play_sfx("reward" if now_on else "click")
			if SignalBus != null and SignalBus.has_signal("toast_message"):
				SignalBus.toast_message.emit("👑 免广告特权模拟已%s！" % ("开启" if now_on else "关闭"))
			refresh_view()
	)
	ahb.add_child(btn_ad)


func _tick_abundance_jar() -> void:
	var meta: Node = _meta()
	if meta == null:
		return
	var fill_ratio: float = clampf(float(meta.get("abundance_jar_fill_ratio")) if meta.get("abundance_jar_fill_ratio") != null else 0.0, 0.0, 1.0)
	var stored_gold: Variant = meta.get("abundance_jar_stored_gold")
	var jar_claims: int = int(meta.get("abundance_jar_claims")) if meta.get("abundance_jar_claims") != null else 0
	var jar_cap: Variant = meta.call("get_abundance_jar_cap") if meta.has_method("get_abundance_jar_cap") else BigNumber.from_float(1000.0)

	if _jar_visual != null and is_instance_valid(_jar_visual):
		_jar_visual.fill_ratio = fill_ratio
	if _lbl_jar_pct != null and is_instance_valid(_lbl_jar_pct):
		_lbl_jar_pct.text = "充能进度：%d%%  ·  已砸开 %d 次" % [int(round(fill_ratio * 100.0)), jar_claims]
	if _lbl_jar_stored != null and is_instance_valid(_lbl_jar_stored):
		_lbl_jar_stored.text = "🪙 已存金币：%s / 上限 %s" % [CandyTheme.format_big(stored_gold), CandyTheme.format_big(jar_cap)]


# ==============================================================================
# Helpers
# ==============================================================================

func _slot_cn(s: String) -> String:
	match s:
		"hat":
			return "头饰"
		"outfit":
			return "服装"
		"hand":
			return "手持"
		"face":
			return "面部"
		_:
			return "饰品"


func _slot_to_bunny_equip_key(s: String) -> String:
	match s:
		"hat":
			return "hat_id"
		"outfit":
			return "outfit_id"
		"hand":
			return "hand_id"
		"face":
			return "face_id"
		_:
			return "outfit_id"


func _format_cost(cost_type: String, amt: int) -> String:
	match cost_type:
		"star_candy":
			return "⭐%d" % amt
		"decor_points":
			return "🎀%d" % amt
		"sweetness":
			return "💗%d" % amt
		"sugar_crystal":
			return "💎%d" % amt
		"festival_tokens":
			return "🎫%d" % amt
		"free":
			return "免费"
		_:
			return "%s %d" % [cost_type, amt]


func _format_rewards_short(rew_v: Variant) -> String:
	if rew_v is Array:
		var arr: Array = rew_v as Array
		if arr.is_empty():
			return "礼盒"
		var parts: Array = []
		for i in range(mini(2, arr.size())):
			if arr[i] is Dictionary:
				parts.append(_fmt_one_rew(arr[i] as Dictionary))
		return " ".join(parts)
	if rew_v is Dictionary:
		return _fmt_one_rew(rew_v as Dictionary)
	return "礼盒"


func _format_rewards_list(rew_v: Variant) -> String:
	var arr: Array = rew_v as Array if (rew_v is Array) else ([rew_v] if (rew_v is Dictionary) else [])
	var parts: Array = []
	for rv in arr:
		if rv is Dictionary:
			parts.append(_fmt_one_rew(rv as Dictionary))
	return " · ".join(parts) if not parts.is_empty() else "惊喜礼盒"


func _fmt_one_rew(r: Dictionary) -> String:
	var t: String = str(r.get("type", ""))
	var amt: Variant = r.get("amount", r.get("value", 1))
	var rid: String = str(r.get("id", ""))
	match t:
		"star_candy":
			return "⭐×%d" % int(amt)
		"decor_points":
			return "🎀×%d" % int(amt)
		"sweetness":
			return "💗×%d" % int(amt)
		"sugar_crystal":
			return "💎×%d" % int(amt)
		"gacha_ticket":
			return "🎲扭蛋券×%d" % int(amt)
		"divination_ticket":
			return "🔮占卜券×%d" % int(amt)
		"arcade_ticket":
			return "🎟️游乐券×%d" % int(amt)
		"festival_tokens":
			return "🎫代币×%d" % int(amt)
		"gold_hours":
			return "🪙%.1fh金币" % float(amt)
		"macaron":
			return "🧁马卡龙×%d" % int(amt)
		"sweetness_buff":
			return "✨甜蜜加速Buff"
		"ingredient":
			var iname: String = "砂糖" if rid == "sugar" else ("可可" if rid == "cocoa" else ("水果" if rid == "fruit" else "薄荷"))
			return "🌱%s×%d" % [iname, int(amt)]
		"costume":
			return "👗限定装扮"
		"furniture":
			return "🪑稀有家具"
		"collectible":
			return "✨典藏周边"
		_:
			return "🎁×%s" % str(amt)


func _make_progress_bar(val: float, max_val: float, fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = maxf(0.001, max_val)
	pb.value = clampf(val, 0.0, pb.max_value)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 11)
	pb.add_theme_stylebox_override("background", CandyTheme.make_panel_style(CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2, 6, 0, 2, 2))
	pb.add_theme_stylebox_override("fill", CandyTheme.make_panel_style(fill_col, Color.TRANSPARENT, 0, 4, 0, 0, 0))
	return pb


func _add_notice(msg: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 18, 0, 14, 16))
	_content_vbox.add_child(p)
	var lbl := CandyTheme.make_label(msg, 14, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(lbl)
