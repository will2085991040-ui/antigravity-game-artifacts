extends PanelContainer

## 糖果农场 · 双工艺工坊 · 特别糖果 · 糖云岛旅行社面板
## Top Resource Strip: 砂糖 / 可可 / 水果 / 薄荷花瓣 + 糖晶 + 实时天气生长倍率指示器
## Tab 0: 糖果园农场 (2x3 地块含星光糖晶矿, 播种/收获/加速/一键收获)
## Tab 1: 裁缝 & 木工双工艺 (技能等级/经验条 + 蓝图制作)
## Tab 2: 特别糖果工坊 (15款主糖+配料研发, 永久全局糖价加成)
## Tab 3: 糖云岛旅行社 (进行中旅行 + 选兔出发 + 6目的地 + 明信片墙)

signal close_requested()

const TAB_DEFS: Array = [
	{"idx": 0, "label": "糖果农场", "color": CandyTheme.MINT},
	{"idx": 1, "label": "裁缝木工", "color": CandyTheme.PEACH},
	{"idx": 2, "label": "特别糖果", "color": CandyTheme.PINK},
	{"idx": 3, "label": "糖云旅行", "color": CandyTheme.SKY},
]

const ING_META: Array = [
	{"id": "sugar", "icon": "◇", "name": "砂糖"},
	{"id": "cocoa", "icon": "◆", "name": "可可"},
	{"id": "fruit", "icon": "✿", "name": "水果"},
	{"id": "mint_petal", "icon": "❀", "name": "薄荷花瓣"},
]

var active_tab: int = 0
var _selected_crop_id: String = "crop_sugar"
var _craft_filter: String = "all" # "all" | "tailoring" | "woodworking"
var _selected_bunny_uid: String = ""

var _tab_buttons: Array = []
var _lbl_resources: Label
var _weather_pill: PanelContainer
var _lbl_weather: Label
var _content_scroll: ScrollContainer
var _content_vbox: VBoxContainer

var _dirty: bool = false
var _bus_signals_wired: bool = false
var _signals_wired: bool = false
var _tick_accum: float = 0.0
var _plot_countdown_entries: Array = []
var _trip_countdown_entries: Array = []


class FarmPlotArt extends Control:
	var plot_state: String = "empty"
	var is_mine: bool = false
	var crop_color: Color = CandyTheme.MINT
	var crop_emoji: String = "🌱"
	var progress_ratio: float = 0.0
	var _t: float = 0.0

	func _init(state_s: String, mine_flag: bool, col: Color, emoji: String, prog: float) -> void:
		plot_state = state_s
		is_mine = mine_flag
		crop_color = col
		crop_emoji = emoji
		progress_ratio = clampf(prog, 0.0, 1.0)
		custom_minimum_size = Vector2(58, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * TAU

	func _process(delta: float) -> void:
		if plot_state == "ready" or plot_state == "seeded":
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var bg_col: Color = CandyTheme.CREAM_DEEP if plot_state == "locked" else (CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.3) if plot_state == "unlockable" else crop_color.lerp(CandyTheme.CREAM, 0.52))
		var border_col: Color = CandyTheme.COCOA_SOFT if plot_state == "locked" else (CandyTheme.GREEN_MATCH if plot_state == "ready" else CandyTheme.COCOA)
		draw_style_box(CandyTheme.make_panel_style(bg_col, border_col, 2, 14, 1, 0, 0), Rect2(Vector2.ZERO, size))

		if plot_state == "locked" or plot_state == "unlockable":
			# Hand-drawn cozy cocoa-ink padlock (eliminates giant clashing OS orange padlock emojis!)
			var is_open: bool = (plot_state == "unlockable")
			var shackle_c: Vector2 = c + Vector2(3.5 if is_open else 0.0, -7.0)
			draw_arc(shackle_c, 8.5, PI, TAU, 16, CandyTheme.COCOA, 3.0, true)
			draw_line(shackle_c + Vector2(-8.5, 0.0), shackle_c + Vector2(-8.5, 5.0), CandyTheme.COCOA, 3.0, true)
			if not is_open:
				draw_line(shackle_c + Vector2(8.5, 0.0), shackle_c + Vector2(8.5, 5.0), CandyTheme.COCOA, 3.0, true)
			var body_col: Color = CandyTheme.STAR_YELLOW if is_open else Color("#DCC6B0")
			draw_style_box(CandyTheme.make_panel_style(body_col, CandyTheme.COCOA, 2, 6, 1, 0, 0), Rect2(c + Vector2(-12.0, -2.0), Vector2(24.0, 19.0)))
			draw_circle(c + Vector2(0.0, 5.5), 2.8, CandyTheme.COCOA_DARK)
			draw_line(c + Vector2(0.0, 7.5), c + Vector2(0.0, 12.0), CandyTheme.COCOA_DARK, 2.2, true)
			if is_open:
				CandyTheme.draw_star_shape(self, c + Vector2(15.0, -14.0), 5.5, 2.5, 4, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.3)
			return

		# Cozy wooden garden planter rim + warm soil mound or pastel crystal bed
		var mound_col: Color = Color("#9B86B8") if is_mine else Color("#C89B72")
		draw_style_box(CandyTheme.make_panel_style(Color("#E8C8A2"), CandyTheme.COCOA, 2, 7, 0, 0, 0), Rect2(c + Vector2(-22.0, 10.0), Vector2(44.0, 12.0)))
		CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 11.0), 19.0, 6.5, 0.0, mound_col, CandyTheme.COCOA, 1.8)

		if plot_state == "empty":
			if is_mine:
				CandyTheme.draw_star_shape(self, c + Vector2(0.0, -3.0), 11.0, 5.2, 4, CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.3), CandyTheme.COCOA, 1.8)
			else:
				# Cute tiny twin sprout invitation bud instead of bare brown soil dots!
				draw_line(c + Vector2(0.0, 9.0), c + Vector2(0.0, 0.0), Color("#5D9E68"), 2.2, true)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-5.5, -1.0), 5.8, 3.4, -0.45, Color("#99DAA2"), CandyTheme.COCOA, 1.5)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(5.5, -2.0), 5.8, 3.4, 0.42, Color("#7BC888"), CandyTheme.COCOA, 1.5)
		elif plot_state == "seeded":
			var sway: float = sin(_t * 3.0) * 1.5
			var h_scale: float = 0.55 + progress_ratio * 0.45
			if is_mine:
				CandyTheme.draw_star_shape(self, c + Vector2(sway, 4.0 - 8.0 * h_scale), 11.0 * h_scale, 5.0 * h_scale, 4, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.8)
			else:
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-6.0 + sway, 4.0 - 5.0 * h_scale), 8.0 * h_scale, 4.8 * h_scale, -0.45, Color("#78C77D"), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(6.0 + sway, 4.0 - 5.0 * h_scale), 8.0 * h_scale, 4.8 * h_scale, 0.45, Color("#78C77D"), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_outlined_circle(self, c + Vector2(sway, -4.0 * h_scale), 6.5 * h_scale, crop_color, CandyTheme.COCOA, 1.8)
		elif plot_state == "ready":
			var bob: float = sin(_t * 5.0) * 2.2
			draw_circle(c + Vector2(0.0, -2.0 + bob), 18.0, Color(1.0, 0.93, 0.62, 0.45))
			if is_mine:
				CandyTheme.draw_star_shape(self, c + Vector2(0.0, -3.0 + bob), 14.0, 6.5, 4, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 2.0)
				CandyTheme.draw_star_shape(self, c + Vector2(14.0, -14.0), 5.0, 2.2, 4, CandyTheme.WHITE, CandyTheme.COCOA, 1.2)
			else:
				CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, -3.0 + bob), 13.0, crop_color, CandyTheme.COCOA, 2.2)
				CandyTheme.draw_star_shape(self, c + Vector2(14.0, -14.0 + bob * 0.5), 5.5, 2.4, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.3)
				draw_string(CandyTheme.get_font(), Vector2(0, c.y + 4.0 + bob), crop_emoji, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, CandyTheme.COCOA_DARK)


class SpecialCandySwatch extends Control:
	var candy_color: Color = CandyTheme.PINK
	var line_key: String = "hard_candy"
	var unlocked: bool = false

	func _init(col: Color, line: String, is_unlocked: bool) -> void:
		candy_color = col
		line_key = line
		unlocked = is_unlocked
		custom_minimum_size = Vector2(54, 54)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var col: Color = candy_color if unlocked else candy_color.lerp(CandyTheme.CREAM_DEEP, 0.35)
		CandyTheme.draw_candy_icon(self, c, 20.0, line_key, col, true)
		if unlocked:
			CandyTheme.draw_star_shape(self, Vector2(size.x - 10.0, 10.0), 6.5, 2.8, 4, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.3)


class PostcardSceneDraw extends Control:
	var bg_tint: Color = CandyTheme.SKY
	var season_id: String = "spring"
	var weather_id: String = "sunny"

	func _init(tint: Color, s_id: String, w_id: String) -> void:
		bg_tint = tint
		season_id = s_id
		weather_id = w_id
		custom_minimum_size = Vector2(0, 86)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(CandyTheme.make_panel_style(bg_tint.lerp(CandyTheme.WHITE, 0.25), CandyTheme.COCOA, 2, 12, 0, 0, 0), r)
		# Soft hill & clouds
		CandyTheme.draw_ellipse_filled(self, Vector2(size.x * 0.28, size.y + 10.0), size.x * 0.48, 36.0, 0.0, CandyTheme.MINT.lerp(bg_tint, 0.3), CandyTheme.COCOA, 1.8)
		CandyTheme.draw_ellipse_filled(self, Vector2(size.x * 0.78, size.y + 12.0), size.x * 0.42, 32.0, 0.0, CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 1.8)
		CandyTheme.draw_cloud_icon(self, Vector2(size.x * 0.24, 24.0), 16.0, CandyTheme.WHITE)
		CandyTheme.draw_cloud_icon(self, Vector2(size.x * 0.76, 20.0), 13.0, CandyTheme.WHITE)
		# Weather motif
		if weather_id == "rainy":
			for rx in [0.18, 0.35, 0.55, 0.72, 0.85]:
				var px: float = size.x * float(rx)
				draw_line(Vector2(px, 16.0), Vector2(px - 4.0, 28.0), Color("#6BA8DC"), 2.0, true)
		elif weather_id == "snowy":
			for sp in [Vector2(0.2, 0.3), Vector2(0.45, 0.22), Vector2(0.68, 0.35), Vector2(0.84, 0.25)]:
				draw_circle(Vector2(size.x * sp.x, size.y * sp.y), 3.0, CandyTheme.WHITE)
		else:
			CandyTheme.draw_outlined_circle(self, Vector2(size.x - 26.0, 22.0), 10.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.8)
		# Little traveling bunny
		CandyTheme.draw_cute_bunny(self, Vector2(size.x * 0.5, size.y * 0.66), 0.46, Color("#FFF7EE"), CandyTheme.PINK_BRIGHT, CandyTheme.PINK_BRIGHT, "sparkle", bg_tint, 0.0, true, "upright")


func _ready() -> void:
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
		_update_top_resource_and_weather()
		if active_tab == 0 and not _plot_countdown_entries.is_empty():
			_tick_farm_countdowns()
		elif active_tab == 3 and not _trip_countdown_entries.is_empty():
			_tick_trip_countdowns()


func _meta() -> Node:
	return get_node_or_null("/root/MetaSystemsManager")


func _wire_signals() -> void:
	if SignalBus != null and not _bus_signals_wired:
		_bus_signals_wired = true
		if SignalBus.has_signal("currency_changed"):
			SignalBus.currency_changed.connect(func(_cid: String) -> void:
				if visible:
					_update_top_resource_and_weather()
			)
		if SignalBus.has_signal("time_weather_changed"):
			SignalBus.time_weather_changed.connect(func(_h: float, _n: bool, _s: String, _w: String) -> void:
				if visible:
					_update_top_resource_and_weather()
			)
	var meta: Node = _meta()
	if meta != null and not _signals_wired:
		_signals_wired = true
		for sig_name in ["farm_updated", "crafting_updated", "special_candies_updated", "travel_updated"]:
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
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb := HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title := CandyTheme.make_label("糖果农场 · 工艺与糖云旅行社", 19, CandyTheme.COCOA_DARK)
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

	# Top Resource Strip: 4 Ingredients + Sugar Crystal
	var res_pill := PanelContainer.new()
	res_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 10, 5))
	root_vb.add_child(res_pill)
	_lbl_resources = CandyTheme.make_label("砂糖 0  ·  可可 0  ·  水果 0  ·  薄荷 0  ·  糖晶 0", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	res_pill.add_child(_lbl_resources)

	# Live Weather Growth Indicator Pill
	_weather_pill = PanelContainer.new()
	_weather_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 2, 10, 4))
	root_vb.add_child(_weather_pill)
	_lbl_weather = CandyTheme.make_label("晴朗 · 农田生长速度 1.00x", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_lbl_weather.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weather_pill.add_child(_lbl_weather)

	# 4 Cozy Tabs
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

	# Content Scroll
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
	_update_top_resource_and_weather()

	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i] as Button
		var tdef: Dictionary = TAB_DEFS[i] as Dictionary
		var col: Color = tdef.get("color", CandyTheme.MINT)
		CandyTheme.style_pill_button(btn, col, active_tab == i, 14)

	_plot_countdown_entries.clear()
	_trip_countdown_entries.clear()
	for child in _content_vbox.get_children():
		child.queue_free()

	var meta: Node = _meta()
	if meta == null:
		_add_notice("⏳ 农场与旅行社系统加载中，请稍候片刻～")
		return

	match active_tab:
		0:
			_build_farm_tab(meta)
		1:
			_build_crafting_tab(meta)
		2:
			_build_special_candies_tab(meta)
		3:
			_build_travel_tab(meta)


func _update_top_resource_and_weather() -> void:
	if _lbl_resources == null or _lbl_weather == null:
		return
	var sugar_n: int = EconomyManager.get_ingredient("sugar") if EconomyManager != null else 0
	var cocoa_n: int = EconomyManager.get_ingredient("cocoa") if EconomyManager != null else 0
	var fruit_n: int = EconomyManager.get_ingredient("fruit") if EconomyManager != null else 0
	var mint_n: int = EconomyManager.get_ingredient("mint_petal") if EconomyManager != null else 0
	var crystal_n: int = EconomyManager.get_currency("sugar_crystal") if EconomyManager != null else 0
	_lbl_resources.text = "砂糖 %d  ·  可可 %d  ·  水果 %d  ·  薄荷花瓣 %d  ·  糖晶 %d" % [sugar_n, cocoa_n, fruit_n, mint_n, crystal_n]

	var meta: Node = _meta()
	var w_mult: float = 1.0
	if meta != null and meta.has_method("get_weather_growth_multiplier"):
		w_mult = float(meta.call("get_weather_growth_multiplier"))
	var season_id: String = TimeWeatherManager.get_season_id() if TimeWeatherManager != null else "spring"
	var season_cn: String = TimeWeatherManager.get_season_cn() if TimeWeatherManager != null else "春樱"
	var weather_id: String = str(TimeWeatherManager.weather) if TimeWeatherManager != null else "sunny"
	var weather_cn: String = TimeWeatherManager.get_weather_cn() if TimeWeatherManager != null else "晴朗"

	var pill_col: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.45)
	if weather_id == "rainy":
		pill_col = CandyTheme.SKY.lerp(CandyTheme.MINT, 0.35)
		_lbl_weather.text = "🌧️ %s·雨天滋润加速 %.2fx！作物喝饱雨水长超快～" % [season_cn, w_mult]
	elif season_id == "winter" or weather_id == "snowy":
		pill_col = CandyTheme.LAVENDER.lerp(CandyTheme.SKY, 0.45)
		_lbl_weather.text = "❄️ 冬季提示（%s·%s %.2fx）：可可与草莓冬眠，甜蔗/薄荷/糖晶矿照常生长！" % [season_cn, weather_cn, w_mult]
	elif weather_id == "windy":
		pill_col = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.3)
		_lbl_weather.text = "🍃 %s·微风轻拂 · 农田生长加速 %.2fx" % [season_cn, w_mult]
	else:
		_lbl_weather.text = "☀️ %s·%s · 农田生长倍率 %.2fx" % [season_cn, weather_cn, w_mult]
	_weather_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(pill_col, CandyTheme.COCOA, 2, 10, 4))


# ==============================================================================
# Tab 0: 糖果园农场 (Farm & Sugar Crystal Mine — 2x3 Grid)
# ==============================================================================

func _build_farm_tab(meta: Node) -> void:
	var plots_v: Variant = meta.get("farm_plots")
	var plots: Array = plots_v as Array if (plots_v is Array) else []
	var crops_map: Dictionary = _get_crops_map(meta)
	var crops_list: Array = _get_crops_list(meta)
	var plot_defs_map: Dictionary = _get_plot_defs_map(meta)

	var ready_cnt: int = 0
	for pv in plots:
		if pv is Dictionary and str((pv as Dictionary).get("state", "")) == "ready":
			ready_cnt += 1

	# Harvest All + Crop Selector Panel
	var ctrl_panel := PanelContainer.new()
	ctrl_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 18, 2, 10, 8))
	_content_vbox.add_child(ctrl_panel)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 7)
	ctrl_panel.add_child(cvb)

	# Big Harvest All Button Row
	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	cvb.add_child(top_hb)

	var lbl_seed := CandyTheme.make_label("🌱 选择空地播种种子（点击下方种子切换）：", 13, CandyTheme.COCOA_DARK)
	lbl_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(lbl_seed)

	var btn_harvest_all := Button.new()
	btn_harvest_all.text = "🌾 一键收获全部 (%d)" % ready_cnt if ready_cnt > 0 else "🌾 一键收获全部"
	btn_harvest_all.custom_minimum_size = Vector2(182, 40)
	btn_harvest_all.disabled = (ready_cnt <= 0)
	CandyTheme.style_button(btn_harvest_all, CandyTheme.STAR_GOLD if ready_cnt > 0 else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 14)
	btn_harvest_all.pressed.connect(func() -> void:
		var m: Node = _meta()
		if m != null and m.has_method("harvest_all_ready_plots"):
			var count_h: int = int(m.call("harvest_all_ready_plots"))
			if count_h > 0:
				CandyTheme.play_sfx("reward")
				refresh_view()
	)
	top_hb.add_child(btn_harvest_all)

	# Crop Selector Pill Row (exclude crystal mine crop from manual seed selection)
	var crop_hb := HBoxContainer.new()
	crop_hb.add_theme_constant_override("separation", 5)
	cvb.add_child(crop_hb)

	var valid_seed_ids: Array = []
	for cd_v in crops_list:
		if not (cd_v is Dictionary):
			continue
		var cd: Dictionary = cd_v as Dictionary
		var cid: String = str(cd.get("crop_id", cd.get("id", "")))
		if cid == "crop_sugar_crystal":
			continue
		valid_seed_ids.append(cid)
	if not valid_seed_ids.is_empty() and not valid_seed_ids.has(_selected_crop_id):
		_selected_crop_id = str(valid_seed_ids[0])

	for cd_v in crops_list:
		if not (cd_v is Dictionary):
			continue
		var cd: Dictionary = cd_v as Dictionary
		var cid: String = str(cd.get("crop_id", cd.get("id", "")))
		if cid == "crop_sugar_crystal":
			continue
		var cname: String = str(cd.get("name", cid))
		var emoji: String = str(cd.get("icon_emoji", "🌱"))
		var dormant: bool = false
		if meta.has_method("is_crop_dormant_in_winter"):
			dormant = bool(meta.call("is_crop_dormant_in_winter", cid))
		var short_name: String = cname.substr(0, 4) if cname.length() > 4 else cname
		var cbtn := Button.new()
		cbtn.text = "%s%s%s" % [emoji, short_name, "❄️" if dormant else ""]
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.custom_minimum_size = Vector2(0, 32)
		var col: Color = CandyTheme.parse_color(cd.get("color_hex", "#DCECE5"), CandyTheme.MINT)
		CandyTheme.style_pill_button(cbtn, col, _selected_crop_id == cid, 12)
		CandyTheme.attach_press_bounce(cbtn)
		cbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_selected_crop_id = cid
			refresh_view()
		)
		crop_hb.add_child(cbtn)

	# 2x3 Pastel Garden Plot Grid
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_vbox.add_child(grid)

	if plots.is_empty():
		_add_notice("🌱 糖果园地块准备中～")
		return

	for pv in plots:
		if pv is Dictionary:
			_add_farm_plot_card(grid, meta, pv as Dictionary, plot_defs_map, crops_map)


func _add_farm_plot_card(grid: GridContainer, meta: Node, pd: Dictionary, plot_defs_map: Dictionary, crops_map: Dictionary) -> void:
	var plot_id: String = str(pd.get("plot_id", ""))
	var pdef: Dictionary = plot_defs_map.get(plot_id, {}) as Dictionary
	var p_name: String = str(pd.get("name", pdef.get("name", "糖果花圃")))
	var state_s: String = str(pd.get("state", "empty"))
	var crop_id: String = str(pd.get("crop_id", pdef.get("default_crop_id", "")))
	var is_mine: bool = bool(pd.get("is_crystal_mine", pdef.get("is_crystal_mine", false)))
	var elapsed: float = float(pd.get("elapsed", 0.0))
	var duration: float = maxf(1.0, float(pd.get("duration", 60.0)))
	var unlock_floor: int = int(pdef.get("unlock_floor", 1))
	var unlock_decor: int = int(pdef.get("unlock_cost_decor", 60))

	var cdef: Dictionary = crops_map.get(crop_id, {}) as Dictionary
	var crop_name: String = str(cdef.get("name", "星光冰糖晶簇" if is_mine else "甜蜜作物"))
	var crop_emoji: String = str(cdef.get("icon_emoji", "💎" if is_mine else "🌱"))
	var crop_col: Color = CandyTheme.parse_color(cdef.get("color_hex", pdef.get("color_hex", "#DCECE5")), CandyTheme.MINT)
	var yield_amt: int = int(cdef.get("yield_amount", 4))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = CandyTheme.CREAM_ALT if state_s == "locked" else (CandyTheme.GREEN_SOFT.lerp(CandyTheme.CREAM, 0.3) if state_s == "ready" else CandyTheme.WHITE)
	var border_col: Color = CandyTheme.GREEN_MATCH if state_s == "ready" else (CandyTheme.COCOA_SOFT if state_s == "locked" else CandyTheme.COCOA)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg_col, border_col, 3, 18, 3, 10, 10))
	grid.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	# Top row: Art + Title + State tag
	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 8)
	vb.add_child(head_hb)

	var prog_ratio: float = clampf(elapsed / duration, 0.0, 1.0)
	head_hb.add_child(FarmPlotArt.new(state_s, is_mine, crop_col, crop_emoji, prog_ratio))

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 2)
	head_hb.add_child(title_vb)

	var lbl_name := CandyTheme.make_label(p_name, 14, CandyTheme.COCOA_DARK)
	lbl_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(lbl_name)

	var state_badge_txt: String = ""
	var state_col: Color = CandyTheme.COCOA_SOFT
	match state_s:
		"locked":
			state_badge_txt = "🔒 需解锁第%d层" % unlock_floor
		"unlockable":
			state_badge_txt = "🔓 可开垦 (🎀%d)" % unlock_decor
			state_col = Color("#B87320")
		"empty":
			state_badge_txt = "💎 晶矿空闲" if is_mine else "🟫 空地可播种"
		"seeded":
			var dormant_now: bool = false
			if meta.has_method("is_crop_dormant_in_winter"):
				dormant_now = bool(meta.call("is_crop_dormant_in_winter", crop_id))
			state_badge_txt = "❄️ 冬眠暂停中" if dormant_now else ("%s %s 生长中" % [crop_emoji, crop_name])
			state_col = CandyTheme.COCOA_DARK
		"ready":
			state_badge_txt = "✨ 可收获 %s×%d!" % [crop_emoji, yield_amt]
			state_col = CandyTheme.GREEN_MATCH
	var lbl_state := CandyTheme.make_label(state_badge_txt, 12, state_col)
	lbl_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vb.add_child(lbl_state)

	# State-specific progress & buttons
	match state_s:
		"locked":
			var btn_lock := Button.new()
			btn_lock.text = "🔒 第 %d 层后可开垦" % unlock_floor
			btn_lock.disabled = true
			btn_lock.custom_minimum_size = Vector2(0, 34)
			CandyTheme.style_button(btn_lock, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 12, 2, 12)
			vb.add_child(btn_lock)
		"unlockable":
			var can_pay: bool = EconomyManager == null or EconomyManager.can_afford_currency("decor_points", unlock_decor)
			var btn_unlock := Button.new()
			btn_unlock.text = "🔓 🎀%d 开垦地块" % unlock_decor
			btn_unlock.custom_minimum_size = Vector2(0, 36)
			CandyTheme.style_button(btn_unlock, CandyTheme.PEACH if can_pay else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 3, 13)
			btn_unlock.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("unlock_farm_plot"):
					var ok: bool = bool(m.call("unlock_farm_plot", plot_id))
					CandyTheme.play_sfx("reward" if ok else "click")
					refresh_view()
			)
			vb.add_child(btn_unlock)
		"empty":
			var plant_crop_id: String = "crop_sugar_crystal" if is_mine else _selected_crop_id
			var sel_def: Dictionary = crops_map.get(plant_crop_id, {}) as Dictionary
			var sel_name: String = str(sel_def.get("name", "糖晶" if is_mine else "作物"))
			var sel_emoji: String = str(sel_def.get("icon_emoji", "💎" if is_mine else "🌱"))
			var btn_plant := Button.new()
			btn_plant.text = ("⛏️ 开采 %s%s" if is_mine else "🌱 种植 %s%s") % [sel_emoji, sel_name]
			btn_plant.custom_minimum_size = Vector2(0, 36)
			CandyTheme.style_button(btn_plant, CandyTheme.MINT, CandyTheme.COCOA_DARK, 12, 3, 13)
			btn_plant.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("plant_farm_plot"):
					var ok: bool = bool(m.call("plant_farm_plot", plot_id, "" if is_mine else plant_crop_id))
					CandyTheme.play_sfx("pop" if ok else "click")
					refresh_view()
			)
			vb.add_child(btn_plant)
		"seeded":
			var rem_sec: float = maxf(0.0, duration - elapsed)
			var pb := _make_progress_bar(elapsed, duration, CandyTheme.STAR_GOLD if is_mine else CandyTheme.GREEN_MATCH)
			vb.add_child(pb)

			var act_hb := HBoxContainer.new()
			act_hb.add_theme_constant_override("separation", 6)
			vb.add_child(act_hb)

			var lbl_cd := CandyTheme.make_label("⏱ %s" % CandyTheme.format_duration(rem_sec), 13, CandyTheme.COCOA_DARK)
			lbl_cd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			act_hb.add_child(lbl_cd)

			var ad_free_p: bool = bool(meta.get("ad_remover_owned")) if meta.get("ad_remover_owned") != null else false
			var btn_spd := Button.new()
			btn_spd.text = "👑 免广催熟" if ad_free_p else "⚡ 催熟"
			btn_spd.custom_minimum_size = Vector2(96, 32)
			CandyTheme.style_button(btn_spd, CandyTheme.STAR_GOLD if ad_free_p else CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 12, 2, 12)
			btn_spd.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("speedup_farm_plot"):
					var ok: bool = bool(m.call("speedup_farm_plot", plot_id))
					CandyTheme.play_sfx("reward" if ok else "click")
					refresh_view()
			)
			act_hb.add_child(btn_spd)

			_plot_countdown_entries.append({
				"plot_id": plot_id,
				"label": lbl_cd,
				"bar": pb,
			})
		"ready":
			var btn_harv := Button.new()
			btn_harv.text = "✨ 立即收获 %s" % crop_emoji
			btn_harv.custom_minimum_size = Vector2(0, 38)
			CandyTheme.style_button(btn_harv, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 12, 3, 14)
			btn_harv.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("harvest_farm_plot"):
					m.call("harvest_farm_plot", plot_id)
					CandyTheme.play_sfx("reward")
					refresh_view()
			)
			vb.add_child(btn_harv)


func _tick_farm_countdowns() -> void:
	var meta: Node = _meta()
	if meta == null:
		return
	var plots_v: Variant = meta.get("farm_plots")
	if not (plots_v is Array):
		return
	var by_id: Dictionary = {}
	for pv in plots_v as Array:
		if pv is Dictionary:
			var pd: Dictionary = pv as Dictionary
			by_id[str(pd.get("plot_id", ""))] = pd

	var needs_rebuild: bool = false
	for entry_v in _plot_countdown_entries:
		var entry: Dictionary = entry_v as Dictionary
		var pid: String = str(entry.get("plot_id", ""))
		var lbl: Label = entry.get("label") as Label
		var bar: ProgressBar = entry.get("bar") as ProgressBar
		if not is_instance_valid(lbl) or not is_instance_valid(bar):
			continue
		if not by_id.has(pid):
			continue
		var pd: Dictionary = by_id[pid] as Dictionary
		var st: String = str(pd.get("state", ""))
		if st != "seeded":
			needs_rebuild = true
			continue
		var el: float = float(pd.get("elapsed", 0.0))
		var dur: float = maxf(1.0, float(pd.get("duration", 60.0)))
		var rem: float = maxf(0.0, dur - el)
		bar.max_value = dur
		bar.value = clampf(el, 0.0, dur)
		lbl.text = "⏱ %s" % CandyTheme.format_duration(rem)
	if needs_rebuild:
		_schedule_refresh()


# ==============================================================================
# Tab 1: 裁缝 & 木工双工艺 (Dual Crafting Skills)
# ==============================================================================

func _build_crafting_tab(meta: Node) -> void:
	var skills_state_v: Variant = meta.get("crafting_skills")
	var skills_state: Dictionary = skills_state_v as Dictionary if (skills_state_v is Dictionary) else {}
	var skill_defs: Array = _get_crafting_skill_defs(meta)

	# Dual Skill Progress Strip (裁缝 + 木工)
	var skill_hb := HBoxContainer.new()
	skill_hb.add_theme_constant_override("separation", 8)
	_content_vbox.add_child(skill_hb)

	for sdef_v in skill_defs:
		if not (sdef_v is Dictionary):
			continue
		var sdef: Dictionary = sdef_v as Dictionary
		var sid: String = str(sdef.get("id", "tailoring"))
		var sname: String = str(sdef.get("name", "裁缝工坊" if sid == "tailoring" else "木工工坊"))
		var xp_need: int = maxi(1, int(sdef.get("xp_per_level", 100)))
		var bonus_step: float = float(sdef.get("bonus_per_level", 0.05))
		var st_v: Variant = skills_state.get(sid, {"level": 1, "xp": 0})
		var st: Dictionary = st_v as Dictionary if (st_v is Dictionary) else {"level": 1, "xp": 0}
		var lv: int = maxi(1, int(st.get("level", 1)))
		var xp: int = maxi(0, int(st.get("xp", 0)))
		var icon_s: String = "🧵" if sid == "tailoring" else "🪵"
		var sub_s: String = "缝制萌萌服装" if sid == "tailoring" else "手作稀有家具"
		var tint: Color = CandyTheme.PINK if sid == "tailoring" else CandyTheme.CARAMEL.lerp(CandyTheme.CREAM, 0.35)

		var scard := PanelContainer.new()
		scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scard.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(tint.lerp(CandyTheme.CREAM, 0.45), CandyTheme.COCOA, 3, 18, 3, 10, 8))
		skill_hb.add_child(scard)

		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 4)
		scard.add_child(svb)

		var shb := HBoxContainer.new()
		svb.add_child(shb)
		var slbl := CandyTheme.make_label("%s %s" % [icon_s, sname], 15, CandyTheme.COCOA_DARK)
		slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shb.add_child(slbl)
		shb.add_child(CandyTheme.make_label("Lv.%d" % lv, 15, Color("#B87320")))

		svb.add_child(CandyTheme.make_label("%s · 产糖 +%d%%" % [sub_s, int(round(float(lv - 1) * bonus_step * 100.0))], 12, CandyTheme.COCOA_SOFT))
		var pb := _make_progress_bar(float(xp % xp_need), float(xp_need), CandyTheme.PINK_DEEP if sid == "tailoring" else CandyTheme.CARAMEL_DEEP)
		svb.add_child(pb)
		svb.add_child(CandyTheme.make_label("熟练度 XP：%d / %d" % [xp % xp_need, xp_need], 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT))

	# Filter Pill Bar
	var f_hb := HBoxContainer.new()
	f_hb.add_theme_constant_override("separation", 6)
	_content_vbox.add_child(f_hb)
	for fitem in [
		{"id": "all", "label": "✨ 全部工坊蓝图", "col": CandyTheme.STAR_YELLOW},
		{"id": "tailoring", "label": "🧵 裁缝(做服装)", "col": CandyTheme.PINK},
		{"id": "woodworking", "label": "🪵 木工(做家具)", "col": CandyTheme.PEACH},
	]:
		var fid: String = str(fitem["id"])
		var fbtn := Button.new()
		fbtn.text = str(fitem["label"])
		fbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fbtn.custom_minimum_size = Vector2(0, 34)
		CandyTheme.style_pill_button(fbtn, fitem["col"], _craft_filter == fid, 13)
		CandyTheme.attach_press_bounce(fbtn)
		fbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_craft_filter = fid
			refresh_view()
		)
		f_hb.add_child(fbtn)

	# Blueprint Cards
	var any_shown: bool = false
	for sdef_v in skill_defs:
		if not (sdef_v is Dictionary):
			continue
		var sdef: Dictionary = sdef_v as Dictionary
		var sid: String = str(sdef.get("id", "tailoring"))
		if _craft_filter != "all" and _craft_filter != sid:
			continue
		var st_v: Variant = skills_state.get(sid, {"level": 1, "xp": 0})
		var st: Dictionary = st_v as Dictionary if (st_v is Dictionary) else {"level": 1, "xp": 0}
		var cur_lv: int = maxi(1, int(st.get("level", 1)))
		var bps_v: Variant = sdef.get("blueprints", [])
		if not (bps_v is Array):
			continue
		for bp_v in bps_v as Array:
			if bp_v is Dictionary:
				any_shown = true
				_add_blueprint_card(sid, cur_lv, bp_v as Dictionary)

	if not any_shown:
		_add_notice("🪡 暂无可用工艺蓝图～")


func _add_blueprint_card(skill_id: String, cur_lv: int, bp: Dictionary) -> void:
	var bp_id: String = str(bp.get("id", ""))
	var bp_name: String = str(bp.get("name", "工坊蓝图"))
	var req_lv: int = maxi(1, int(bp.get("req_skill_level", 1)))
	var res_type: String = str(bp.get("result_type", "costume" if skill_id == "tailoring" else "furniture"))
	var xp_rew: int = int(bp.get("xp_reward", 40))
	var cost_ing_v: Variant = bp.get("cost_ingredients", {})
	var cost_ing: Dictionary = cost_ing_v as Dictionary if (cost_ing_v is Dictionary) else {}
	var cost_cry: int = int(bp.get("cost_sugar_crystal", 0))

	var lv_ok: bool = cur_lv >= req_lv
	var res_ok: bool = _can_afford_materials(cost_ing, cost_cry)
	var can_craft: bool = lv_ok and res_ok

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE if can_craft else CandyTheme.CREAM_ALT, CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var icon_box := PanelContainer.new()
	icon_box.custom_minimum_size = Vector2(52, 52)
	var icon_bg: Color = CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.3) if res_type == "costume" else CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.25)
	icon_box.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(icon_bg, CandyTheme.COCOA, 2, 14, 1, 0, 0))
	hb.add_child(icon_box)
	icon_box.add_child(CandyTheme.make_label("👗" if res_type == "costume" else "🪑", 24, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)

	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	vb.add_child(head_hb)

	var lbl_n := CandyTheme.make_label(bp_name, 15, CandyTheme.COCOA_DARK)
	lbl_n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_hb.add_child(lbl_n)

	var tag_lbl := CandyTheme.make_label("需Lv.%d · +%dXP" % [req_lv, xp_rew], 12, CandyTheme.GREEN_MATCH if lv_ok else CandyTheme.RED_WARN)
	head_hb.add_child(tag_lbl)

	var mat_txt: String = _format_materials_status(cost_ing, cost_cry)
	var lbl_mat := CandyTheme.make_label("材料：%s" % mat_txt, 12, CandyTheme.COCOA_DARK if res_ok else CandyTheme.RED_WARN)
	lbl_mat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_mat)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(102, 42)
	if not lv_ok:
		btn.text = "🔒 需Lv.%d" % req_lv
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 13)
	elif not res_ok:
		btn.text = "材料不足"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 13)
	else:
		btn.text = "🔨 制作合成"
		CandyTheme.style_button(btn, CandyTheme.PINK_BRIGHT if res_type == "costume" else CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("craft_blueprint"):
				var res_v: Variant = m.call("craft_blueprint", skill_id, bp_id)
				var ok: bool = true
				if res_v is Dictionary:
					ok = bool((res_v as Dictionary).get("ok", true))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	hb.add_child(btn)


# ==============================================================================
# Tab 2: 特别糖果工坊 (15 Special Candies)
# ==============================================================================

func _build_special_candies_tab(meta: Node) -> void:
	var sc_list: Array = _get_special_candies_list(meta)
	var unlocked_v: Variant = meta.get("unlocked_special_candies")
	var unlocked_map: Dictionary = unlocked_v as Dictionary if (unlocked_v is Dictionary) else {}

	var unlocked_cnt: int = 0
	var total_bonus: float = 0.0
	for sc_v in sc_list:
		if sc_v is Dictionary:
			var sc: Dictionary = sc_v as Dictionary
			var sc_id: String = str(sc.get("id", ""))
			if unlocked_map.has(sc_id):
				unlocked_cnt += 1
				total_bonus += float(sc.get("price_mult_bonus", 0.1))

	var sum_card := PanelContainer.new()
	sum_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(sum_card)
	var sum_lbl := CandyTheme.make_label("🍬 特别糖果研发：%d / %d 款  ·  🌟 永久全局糖价加成：+%.0f%%" % [unlocked_cnt, sc_list.size(), total_bonus * 100.0], 15, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_card.add_child(sum_lbl)

	if sc_list.is_empty():
		_add_notice("🍬 特别糖果食谱整理中～")
		return

	for sc_v in sc_list:
		if sc_v is Dictionary:
			_add_special_candy_card(meta, sc_v as Dictionary, unlocked_map)


func _add_special_candy_card(meta: Node, sc: Dictionary, unlocked_map: Dictionary) -> void:
	var sc_id: String = str(sc.get("id", ""))
	var sc_name: String = str(sc.get("name", "特别糖果"))
	var base_cid: String = str(sc.get("base_candy_id", ""))
	var desc_s: String = str(sc.get("desc", ""))
	var bonus_f: float = float(sc.get("price_mult_bonus", 0.1))
	var col: Color = CandyTheme.parse_color(sc.get("color_hex", "#F9B8CE"), CandyTheme.PINK_BRIGHT)
	var cost_ing_v: Variant = sc.get("cost_ingredients", {})
	var cost_ing: Dictionary = cost_ing_v as Dictionary if (cost_ing_v is Dictionary) else {}
	var cost_cry: int = int(sc.get("cost_sugar_crystal", 0))
	var is_unlocked: bool = unlocked_map.has(sc_id)

	var line_key: String = "hard_candy"
	if base_cid.contains("gummy"):
		line_key = "gummy"
	elif base_cid.contains("chocolate"):
		line_key = "chocolate"

	var base_candy_name: String = base_cid
	if DataRegistry != null and DataRegistry.has_method("get_candy_def") and not base_cid.is_empty():
		var cdef: Dictionary = DataRegistry.get_candy_def(base_cid)
		if not cdef.is_empty():
			base_candy_name = str(cdef.get("name", base_cid))
	var base_owned: bool = (GameManager != null and GameManager.unlocked_candies.has(base_cid))

	var can_craft: bool = false
	var block_reason: String = "原料不足"
	if not is_unlocked and meta.has_method("can_craft_special_candy"):
		var chk_v: Variant = meta.call("can_craft_special_candy", sc_id)
		if chk_v is Dictionary:
			var chk: Dictionary = chk_v as Dictionary
			can_craft = bool(chk.get("ok", false))
			block_reason = str(chk.get("reason", block_reason))

	var card := PanelContainer.new()
	var bg: Color = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.48) if is_unlocked else (CandyTheme.WHITE if can_craft else CandyTheme.CREAM_ALT)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, CandyTheme.GREEN_MATCH if is_unlocked else CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	hb.add_child(SpecialCandySwatch.new(col, line_key, is_unlocked))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)

	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	vb.add_child(head_hb)

	var lbl_n := CandyTheme.make_label(sc_name, 15, CandyTheme.COCOA_DARK)
	lbl_n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_hb.add_child(lbl_n)

	var boost_pill := PanelContainer.new()
	boost_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2, 8, 2))
	head_hb.add_child(boost_pill)
	boost_pill.add_child(CandyTheme.make_label("🌟 全糖价 +%.0f%%" % (bonus_f * 100.0), 11, CandyTheme.COCOA_DARK))

	if not desc_s.is_empty():
		var lbl_d := CandyTheme.make_label(desc_s, 12, CandyTheme.COCOA_SOFT)
		lbl_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lbl_d)

	var base_tag: String = "✅" if base_owned else "🔒"
	var req_lbl := CandyTheme.make_label("主糖：%s %s  ·  配料：%s" % [base_tag, base_candy_name, _format_materials_status(cost_ing, cost_cry)], 12, CandyTheme.COCOA_DARK if (base_owned and _can_afford_materials(cost_ing, cost_cry)) else CandyTheme.COCOA_SOFT)
	req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(req_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(106, 44)
	if is_unlocked:
		btn.text = "✅ 已生效"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 13)
	elif can_craft:
		btn.text = "✨ 研发合成"
		CandyTheme.style_button(btn, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("craft_special_candy"):
				var ok: bool = bool(m.call("craft_special_candy", sc_id))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
	else:
		btn.text = block_reason if block_reason.length() <= 6 else "暂不可研发"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 12)
	hb.add_child(btn)


# ==============================================================================
# Tab 3: 糖云岛旅行社 (Active Trips + Bunny Selector + 6 Islands + Postcards)
# ==============================================================================

func _build_travel_tab(meta: Node) -> void:
	var trips_v: Variant = meta.get("active_trips")
	var trips: Array = trips_v as Array if (trips_v is Array) else []
	var dests: Array = _get_destinations_list(meta)
	var dest_by_id: Dictionary = {}
	for dv in dests:
		if dv is Dictionary:
			var dd: Dictionary = dv as Dictionary
			dest_by_id[str(dd.get("id", ""))] = dd

	# Busy bunnies lookup
	var busy_bunnies: Dictionary = {}
	for tv in trips:
		if tv is Dictionary:
			busy_bunnies[str((tv as Dictionary).get("bunny_uid", ""))] = true

	# Section A: Active Trips Strip
	var trip_sec := PanelContainer.new()
	trip_sec.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.SKY.lerp(CandyTheme.CREAM, 0.42), CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(trip_sec)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	trip_sec.add_child(tvb)
	tvb.add_child(CandyTheme.make_label("✈️ 正在旅途中的小兔 (%d)" % trips.size(), 15, CandyTheme.COCOA_DARK))

	if trips.is_empty():
		tvb.add_child(CandyTheme.make_label("☁️ 还没有出发中的小兔，挑一只小兔去糖云岛探险寄明信片吧！", 13, CandyTheme.COCOA_SOFT))
	else:
		for tv in trips:
			if tv is Dictionary:
				_add_active_trip_row(tvb, tv as Dictionary, dest_by_id)

	# Section B: Bunny Selector Strip
	var sel_panel := PanelContainer.new()
	sel_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 16, 2, 10, 8))
	_content_vbox.add_child(sel_panel)

	var sel_vb := VBoxContainer.new()
	sel_vb.add_theme_constant_override("separation", 6)
	sel_panel.add_child(sel_vb)
	sel_vb.add_child(CandyTheme.make_label("🐰 选择出发的旅行兔兔：", 14, CandyTheme.COCOA_DARK))

	var b_scroll := ScrollContainer.new()
	b_scroll.custom_minimum_size = Vector2(0, 44)
	b_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sel_vb.add_child(b_scroll)

	var b_hb := HBoxContainer.new()
	b_hb.add_theme_constant_override("separation", 6)
	b_scroll.add_child(b_hb)

	var bunny_uids: Array = []
	if GameManager != null:
		bunny_uids = GameManager.bunnies.keys()
	if _selected_bunny_uid.is_empty() or not bunny_uids.has(_selected_bunny_uid):
		for bu_v in bunny_uids:
			var bu: String = str(bu_v)
			if not busy_bunnies.has(bu):
				_selected_bunny_uid = bu
				break
		if _selected_bunny_uid.is_empty() and not bunny_uids.is_empty():
			_selected_bunny_uid = str(bunny_uids[0])

	for bu_v in bunny_uids:
		var bu: String = str(bu_v)
		var b_dict: Dictionary = GameManager.bunnies.get(bu, {}) as Dictionary
		var bname: String = str(b_dict.get("name", "小兔"))
		var is_busy: bool = busy_bunnies.has(bu)
		var bbtn := Button.new()
		bbtn.text = ("✈️ %s(旅途中)" if is_busy else "🐰 %s") % bname
		bbtn.custom_minimum_size = Vector2(116, 36)
		CandyTheme.style_pill_button(bbtn, CandyTheme.CREAM_DEEP if is_busy else CandyTheme.PINK, _selected_bunny_uid == bu, 13)
		CandyTheme.attach_press_bounce(bbtn)
		bbtn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_selected_bunny_uid = bu
			refresh_view()
		)
		b_hb.add_child(bbtn)

	# Section C: 6 Sugar-Cloud Island Destinations
	_content_vbox.add_child(CandyTheme.make_label("🏝️ 糖云岛 6 大梦幻目的地", 16, CandyTheme.COCOA_DARK))
	var dest_grid := GridContainer.new()
	dest_grid.columns = 2
	dest_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dest_grid.add_theme_constant_override("h_separation", 10)
	dest_grid.add_theme_constant_override("v_separation", 10)
	_content_vbox.add_child(dest_grid)

	var sel_busy: bool = _selected_bunny_uid.is_empty() or busy_bunnies.has(_selected_bunny_uid)
	for dv in dests:
		if dv is Dictionary:
			_add_destination_card(dest_grid, dv as Dictionary, sel_busy)

	# Section D: Postcards Gallery (明信片墙)
	var postcards_v: Variant = meta.get("postcards")
	var postcards: Array = postcards_v as Array if (postcards_v is Array) else []
	_content_vbox.add_child(CandyTheme.make_label("📮 糖云岛明信片墙（已收藏 %d 张）" % postcards.size(), 16, CandyTheme.COCOA_DARK))

	if postcards.is_empty():
		_add_notice("📮 明信片墙还是空的～派小兔去糖云岛旅行，就会带回带季节与天气邮戳的手绘明信片！")
		return

	var pc_grid := GridContainer.new()
	pc_grid.columns = 2
	pc_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc_grid.add_theme_constant_override("h_separation", 10)
	pc_grid.add_theme_constant_override("v_separation", 10)
	_content_vbox.add_child(pc_grid)

	# Show newest postcards first
	for idx in range(postcards.size() - 1, -1, -1):
		var pcv: Variant = postcards[idx]
		if pcv is Dictionary:
			_add_postcard_tile(pc_grid, pcv as Dictionary, dest_by_id)


func _add_active_trip_row(parent: VBoxContainer, trip: Dictionary, dest_by_id: Dictionary) -> void:
	var uid: String = str(trip.get("uid", ""))
	var dest_id: String = str(trip.get("dest_id", ""))
	var bname: String = str(trip.get("bunny_name", "小兔"))
	var dur: float = maxf(1.0, float(trip.get("duration_sec", 60.0)))
	var t_left: float = maxf(0.0, float(trip.get("time_left", 0.0)))
	var is_fin: bool = bool(trip.get("finished", false)) or (t_left <= 0.0)
	var ddef: Dictionary = dest_by_id.get(dest_id, {}) as Dictionary
	var dname: String = str(ddef.get("name", dest_id))
	var demoji: String = str(ddef.get("emoji", "🏝️"))

	var row_p := PanelContainer.new()
	row_p.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.GREEN_SOFT.lerp(CandyTheme.CREAM, 0.35) if is_fin else CandyTheme.WHITE, CandyTheme.GREEN_MATCH if is_fin else CandyTheme.COCOA, 2, 14, 2, 10, 8))
	parent.add_child(row_p)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row_p.add_child(hb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)

	vb.add_child(CandyTheme.make_label("%s %s 正在游览【%s】" % [demoji, bname, dname], 14, CandyTheme.COCOA_DARK))
	var pb := _make_progress_bar(dur - t_left, dur, CandyTheme.GREEN_MATCH if is_fin else CandyTheme.SKY.darkened(0.2))
	vb.add_child(pb)

	var lbl_cd := CandyTheme.make_label("✨ 已满载手信归来！" if is_fin else ("⏱ 预计返程：%s" % CandyTheme.format_duration(t_left)), 12, CandyTheme.GREEN_MATCH if is_fin else CandyTheme.COCOA_SOFT)
	vb.add_child(lbl_cd)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(116, 40)
	if is_fin:
		btn.text = "🎁 迎接归来"
		CandyTheme.style_button(btn, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_travel"):
				var res_v: Variant = m.call("claim_travel", uid)
				CandyTheme.play_sfx("reward")
				if res_v is Dictionary and SignalBus != null and SignalBus.has_signal("toast_message"):
					var rd: Dictionary = res_v as Dictionary
					var new_b: String = str(rd.get("new_bunny_name", ""))
					var pc_v: Variant = rd.get("postcard", {})
					var pc_title: String = str((pc_v as Dictionary).get("title", "")) if (pc_v is Dictionary) else ""
					var msg: String = "🎁 %s 旅行归来！收到明信片《%s》" % [bname, pc_title]
					if not new_b.is_empty():
						msg += " · 🐰 还结识了新兔兔【%s】!" % new_b
					SignalBus.toast_message.emit(msg)
				refresh_view()
		)
	else:
		var m_now: Node = _meta()
		var ad_free_t: bool = (m_now != null and bool(m_now.get("ad_remover_owned"))) if (m_now != null and m_now.get("ad_remover_owned") != null) else false
		btn.text = "👑 免广速归" if ad_free_t else "⚡ 快速返航"
		CandyTheme.style_button(btn, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 14, 2, 13)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("speedup_travel"):
				var ok: bool = bool(m.call("speedup_travel", uid))
				CandyTheme.play_sfx("reward" if ok else "click")
				refresh_view()
		)
		_trip_countdown_entries.append({
			"uid": uid,
			"label": lbl_cd,
			"bar": pb,
			"duration": dur,
		})
	hb.add_child(btn)


func _add_destination_card(grid: GridContainer, dd: Dictionary, sel_busy: bool) -> void:
	var dest_id: String = str(dd.get("id", ""))
	var dname: String = str(dd.get("name", "糖云岛"))
	var emoji: String = str(dd.get("emoji", "🏝️"))
	var dur: float = float(dd.get("duration_sec", 60.0))
	var cost_sweet: int = int(dd.get("cost_sweetness", 10))
	var star_rew: int = int(dd.get("star_candy_reward", 12))
	var rare_pct: int = int(round(float(dd.get("rare_bunny_chance", 0.15)) * 100.0))
	var guar_v: Variant = dd.get("guaranteed_ingredients", {})
	var guar: Dictionary = guar_v as Dictionary if (guar_v is Dictionary) else {}
	var col: Color = CandyTheme.parse_color(dd.get("color_hex", "#D6ECFA"), CandyTheme.SKY)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(col.lerp(CandyTheme.WHITE, 0.58), CandyTheme.COCOA, 3, 18, 3, 10, 10))
	grid.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var title_lbl := CandyTheme.make_label("%s %s" % [emoji, dname], 15, CandyTheme.COCOA_DARK)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(title_lbl)

	var meta_lbl := CandyTheme.make_label("⏱ %s  ·  💗消耗 %d  ·  🐰新兔%d%%" % [CandyTheme.format_duration(dur), cost_sweet, rare_pct], 11, CandyTheme.COCOA_SOFT)
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(meta_lbl)

	var loot_parts: Array = ["⭐×%d" % star_rew]
	for k in guar.keys():
		loot_parts.append("%s×%d" % [_ingredient_icon_name(str(k)), int(guar[k])])
	var loot_lbl := CandyTheme.make_label("🎁 必得：%s" % " · ".join(loot_parts), 12, CandyTheme.COCOA_DARK)
	loot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(loot_lbl)

	var can_sweet: bool = (EconomyManager == null) or EconomyManager.can_afford_currency("sweetness", cost_sweet)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	if sel_busy:
		btn.text = "所选兔兔旅途中"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 12, 2, 12)
	elif not can_sweet:
		btn.text = "💗甜蜜值不足(%d)" % cost_sweet
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 12, 2, 12)
	else:
		btn.text = "✈️ 出发旅行"
		CandyTheme.style_button(btn, CandyTheme.SKY, CandyTheme.COCOA_DARK, 12, 3, 13)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("start_travel"):
				m.call("start_travel", dest_id, _selected_bunny_uid)
				CandyTheme.play_sfx("pop")
				refresh_view()
		)
	vb.add_child(btn)


func _add_postcard_tile(grid: GridContainer, pc: Dictionary, dest_by_id: Dictionary) -> void:
	var dest_id: String = str(pc.get("dest_id", ""))
	var p_title: String = str(pc.get("title", "糖云岛纪念明信片"))
	var bname: String = str(pc.get("bunny_name", "旅行小兔"))
	var season_s: String = str(pc.get("season", "spring"))
	var weather_s: String = str(pc.get("weather", "sunny"))
	var ddef: Dictionary = dest_by_id.get(dest_id, {}) as Dictionary
	var tint: Color = CandyTheme.parse_color(ddef.get("color_hex", "#D6ECFA"), CandyTheme.SKY)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", CandyTheme.make_sticker_style(CandyTheme.CREAM, 16, 8, 8))
	grid.add_child(frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	frame.add_child(vb)

	vb.add_child(PostcardSceneDraw.new(tint, season_s, weather_s))

	var lbl_t := CandyTheme.make_label("「%s」" % p_title, 13, CandyTheme.COCOA_DARK)
	lbl_t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_t)

	var stamp_hb := HBoxContainer.new()
	vb.add_child(stamp_hb)
	var lbl_by := CandyTheme.make_label("🐰 %s" % bname, 11, CandyTheme.COCOA_SOFT)
	lbl_by.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stamp_hb.add_child(lbl_by)

	var stamp := PanelContainer.new()
	stamp.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PEACH, CandyTheme.COCOA, 1, 6, 1))
	stamp_hb.add_child(stamp)
	stamp.add_child(CandyTheme.make_label("%s·%s" % [_season_stamp_cn(season_s), _weather_stamp_cn(weather_s)], 10, CandyTheme.COCOA_DARK))


func _tick_trip_countdowns() -> void:
	var meta: Node = _meta()
	if meta == null:
		return
	var trips_v: Variant = meta.get("active_trips")
	if not (trips_v is Array):
		return
	var by_uid: Dictionary = {}
	for tv in trips_v as Array:
		if tv is Dictionary:
			var td: Dictionary = tv as Dictionary
			by_uid[str(td.get("uid", ""))] = td

	var needs_rebuild: bool = false
	for entry_v in _trip_countdown_entries:
		var entry: Dictionary = entry_v as Dictionary
		var uid: String = str(entry.get("uid", ""))
		var lbl: Label = entry.get("label") as Label
		var bar: ProgressBar = entry.get("bar") as ProgressBar
		if not is_instance_valid(lbl) or not is_instance_valid(bar):
			continue
		if not by_uid.has(uid):
			needs_rebuild = true
			continue
		var td: Dictionary = by_uid[uid] as Dictionary
		var t_left: float = maxf(0.0, float(td.get("time_left", 0.0)))
		var fin: bool = bool(td.get("finished", false)) or (t_left <= 0.0)
		if fin:
			needs_rebuild = true
			continue
		var dur: float = maxf(1.0, float(entry.get("duration", 60.0)))
		bar.max_value = dur
		bar.value = clampf(dur - t_left, 0.0, dur)
		lbl.text = "⏱ 预计返程：%s" % CandyTheme.format_duration(t_left)
	if needs_rebuild:
		_schedule_refresh()


# ==============================================================================
# Data Lookup & Formatting Helpers
# ==============================================================================

func _get_crops_list(meta: Node) -> Array:
	var fd_v: Variant = meta.get("farm_data")
	if fd_v is Dictionary:
		var arr_v: Variant = (fd_v as Dictionary).get("crops", [])
		if arr_v is Array:
			return arr_v as Array
	return []


func _get_crops_map(meta: Node) -> Dictionary:
	var m: Dictionary = {}
	for cv in _get_crops_list(meta):
		if cv is Dictionary:
			var cd: Dictionary = cv as Dictionary
			var cid: String = str(cd.get("crop_id", cd.get("id", "")))
			m[cid] = cd
	return m


func _get_plot_defs_map(meta: Node) -> Dictionary:
	var m: Dictionary = {}
	var fd_v: Variant = meta.get("farm_data")
	if fd_v is Dictionary:
		var arr_v: Variant = (fd_v as Dictionary).get("plots", [])
		if arr_v is Array:
			for pv in arr_v as Array:
				if pv is Dictionary:
					var pd: Dictionary = pv as Dictionary
					m[str(pd.get("plot_id", pd.get("id", "")))] = pd
	return m


func _get_crafting_skill_defs(meta: Node) -> Array:
	var fd_v: Variant = meta.get("farm_data")
	if fd_v is Dictionary:
		var arr_v: Variant = (fd_v as Dictionary).get("crafting_skills", [])
		if arr_v is Array:
			return arr_v as Array
	return []


func _get_special_candies_list(meta: Node) -> Array:
	var td_v: Variant = meta.get("travel_data")
	if td_v is Dictionary:
		var arr_v: Variant = (td_v as Dictionary).get("special_candies", [])
		if arr_v is Array:
			return arr_v as Array
	return []


func _get_destinations_list(meta: Node) -> Array:
	var td_v: Variant = meta.get("travel_data")
	if td_v is Dictionary:
		var arr_v: Variant = (td_v as Dictionary).get("destinations", [])
		if arr_v is Array:
			return arr_v as Array
	return []


func _can_afford_materials(cost_ing: Dictionary, cost_cry: int) -> bool:
	if EconomyManager == null:
		return true
	for k in cost_ing.keys():
		if EconomyManager.get_ingredient(str(k)) < int(cost_ing[k]):
			return false
	if cost_cry > 0 and EconomyManager.get_currency("sugar_crystal") < cost_cry:
		return false
	return true


func _format_materials_status(cost_ing: Dictionary, cost_cry: int) -> String:
	var parts: Array = []
	for k in cost_ing.keys():
		var need: int = int(cost_ing[k])
		var have: int = EconomyManager.get_ingredient(str(k)) if EconomyManager != null else need
		parts.append("%s %d/%d" % [_ingredient_icon_name(str(k)), have, need])
	if cost_cry > 0:
		var have_c: int = EconomyManager.get_currency("sugar_crystal") if EconomyManager != null else cost_cry
		parts.append("💎糖晶 %d/%d" % [have_c, cost_cry])
	return " · ".join(parts) if not parts.is_empty() else "无消耗"


func _ingredient_icon_name(id: String) -> String:
	match id:
		"sugar":
			return "🧂砂糖"
		"cocoa":
			return "🍫可可"
		"fruit":
			return "🍓水果"
		"mint_petal":
			return "🌿薄荷"
		_:
			return id


func _season_stamp_cn(s: String) -> String:
	match s:
		"spring":
			return "🌸春樱"
		"summer":
			return "🍧夏冰"
		"autumn":
			return "🍁秋枫"
		"winter":
			return "❄️冬雪"
		_:
			return s


func _weather_stamp_cn(w: String) -> String:
	match w:
		"sunny":
			return "☀️晴"
		"windy":
			return "🍃风"
		"rainy":
			return "🌧️雨"
		"snowy":
			return "❄️雪"
		_:
			return w


func _make_progress_bar(val: float, max_val: float, fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = maxf(0.001, max_val)
	pb.value = clampf(val, 0.0, pb.max_value)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 12)
	pb.add_theme_stylebox_override("background", CandyTheme.make_panel_style(CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2, 7, 0, 2, 2))
	pb.add_theme_stylebox_override("fill", CandyTheme.make_panel_style(fill_col, Color.TRANSPARENT, 0, 5, 0, 0, 0))
	return pb


func _add_notice(msg: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 18, 0, 14, 16))
	_content_vbox.add_child(p)
	var lbl := CandyTheme.make_label(msg, 14, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(lbl)
