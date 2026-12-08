extends PanelContainer

## Build & Upgrade Stations + 129-Candy Sweetness Recipe Book + 12 Rest Facilities Panel
## Tab 0 (糖果工坊): Unlock Next Floor, Buy Multiplier (x1/x10/x100/MAX), Build New Stations,
##                    Upgrade Built Stations, and Store / Restore Stations (收纳 / 取出).
## Tab 1 (糖果食谱): Sweetness (♡) balance, Recommended Quick Recipe Hold-to-Upgrade button,
##                    and 129-Candy Recipe Book upgraded with Sweetness (♡).
## Tab 2 (休息设施): All 12 Rest Facilities from DataRegistry with Build / Upgrade (Gold),
##                    Sweetness/cycle output, Night 1.5x badge, and current level.

signal close_requested()
signal focus_floor_and_close(floor_index: int)

const LINE_LABELS: Dictionary = {
	"all": "全部糖果",
	"hard_candy": "✦ 熬糖",
	"gummy": "♡ 果冻",
	"chocolate": "★ 巧克力",
}

const HOLD_START_DELAY: float = 0.24
const HOLD_INTERVAL_SLOW: float = 0.14
const HOLD_INTERVAL_MID: float = 0.09
const HOLD_INTERVAL_FAST: float = 0.055

var active_tab: int = 0
var recipe_filter: String = "all"

var btn_tab_build: Button
var btn_tab_recipe: Button
var btn_tab_rest: Button
var tab_build_root: VBoxContainer
var tab_recipe_root: VBoxContainer
var tab_rest_root: VBoxContainer

var mult_buttons: Dictionary = {}
var build_list_vbox: VBoxContainer

var recipe_filter_buttons: Dictionary = {}
var lbl_recipe_summary: Label
var lbl_sweet_balance: Label
var _rec_recipe_card: PanelContainer
var _lbl_rec_recipe_title: Label
var _lbl_rec_recipe_sub: Label
var _btn_rec_recipe_hold: Button
var _rec_recipe_data: Dictionary = {}
var recipe_list_vbox: VBoxContainer

var rest_mult_buttons: Dictionary = {}
var lbl_rest_summary: Label
var lbl_rest_night_badge: Label
var pill_rest_night: PanelContainer
var rest_list_vbox: VBoxContainer

var _dirty: bool = false
var _recipe_hold_active: bool = false
var _recipe_hold_elapsed: float = 0.0
var _recipe_hold_accum: float = 0.0
var _recipe_hold_step: int = 0


# ==============================================================================
# Custom Vector Art Swatches & Badges (Zero ugly OS emojis!)
# ==============================================================================
class CandySwatch extends Control:
	var candy_id: String = ""
	var master_line: String = "hard_candy"
	var candy_color: Color = CandyTheme.PINK
	var locked: bool = false

	func _init(cid: String, line: String, col: Color, is_locked: bool = false, px: float = 48.0) -> void:
		candy_id = cid
		master_line = line
		candy_color = col
		locked = is_locked
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/candies/%s.png" % candy_id)
		if tex != null:
			var r: Rect2 = Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
			draw_texture_rect(tex, r, false, Color(0.55, 0.50, 0.48, 0.65) if locked else Color.WHITE)
			return
		var col: Color = candy_color.lerp(CandyTheme.CREAM_DEEP, 0.55) if locked else candy_color
		CandyTheme.draw_candy_icon(self, center, minf(size.x, size.y) * 0.36, master_line, col, not locked)


class _StationKindBadge extends Control:
	var station_id: String = ""
	var category: String = "ingredient"
	var bg_col: Color = CandyTheme.PINK

	func _init(sid: String, cat: String, col: Color, px: float = 54.0) -> void:
		station_id = sid
		category = cat
		bg_col = col
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(CandyTheme.make_panel_style(bg_col, CandyTheme.COCOA, 3, 14, 0, 0, 0), Rect2(Vector2.ZERO, size))
		var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/stations/%s.png" % station_id)
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0)), false)
			return
		var c: Vector2 = size * 0.5
		if category == "master":
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 5.0), 14.0, 10.5, 0.0, CandyTheme.CARAMEL, CandyTheme.COCOA_DARK, 2.0)
			draw_line(c + Vector2(-14.0, -1.0), c + Vector2(14.0, -1.0), CandyTheme.COCOA_DARK, 2.4, true)
			CandyTheme.draw_outlined_circle(self, c + Vector2(-4.0, -8.5), 4.0, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.5)
			CandyTheme.draw_outlined_circle(self, c + Vector2(4.5, -10.5), 3.2, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)
		else:
			CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 6.0), 14.0, 9.0, 0.0, CandyTheme.CREAM, CandyTheme.COCOA, 2.0)
			CandyTheme.draw_outlined_circle(self, c + Vector2(-4.5, -3.5), 5.5, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.6)
			CandyTheme.draw_outlined_circle(self, c + Vector2(4.5, -4.5), 5.2, CandyTheme.MINT_DARK, CandyTheme.COCOA, 1.6)


class _RestFacilityBadge extends Control:
	var art_rel_path: String = ""
	var anim_style: String = "nap"
	var accent_col: Color = CandyTheme.PINK
	var is_locked: bool = false

	func _init(p_art: String, p_style: String, p_col: Color, locked_flag: bool = false, px: float = 58.0) -> void:
		art_rel_path = p_art
		anim_style = p_style
		accent_col = p_col
		is_locked = locked_flag
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var fill: Color = accent_col.lerp(CandyTheme.CREAM_DEEP, 0.45) if is_locked else accent_col.lerp(CandyTheme.CREAM, 0.15)
		draw_style_box(CandyTheme.make_panel_style(fill, CandyTheme.COCOA if not is_locked else CandyTheme.COCOA_SOFT, 3, 15, 0, 0, 0), Rect2(Vector2.ZERO, size))
		if not art_rel_path.is_empty():
			var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/" + art_rel_path)
			if tex != null:
				var tint: Color = Color(0.70, 0.66, 0.63, 0.78) if is_locked else Color.WHITE
				draw_texture_rect(tex, Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0)), false, tint)
				return
		var c: Vector2 = size * 0.5
		match anim_style:
			"nap":
				draw_line(c + Vector2(0.0, 3.0), c + Vector2(0.0, 17.0), CandyTheme.CARAMEL_DEEP, 4.0, true)
				CandyTheme.draw_outlined_circle(self, c + Vector2(-8.0, -3.0), 9.0, CandyTheme.PINK, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_outlined_circle(self, c + Vector2(8.0, -3.0), 9.0, CandyTheme.MINT, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_outlined_circle(self, c + Vector2(0.0, -9.0), 10.0, CandyTheme.CREAM, CandyTheme.COCOA, 1.8)
			"bounce", "play":
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 7.0), 17.0, 8.0, 0.0, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2.0)
				CandyTheme.draw_outlined_circle(self, c + Vector2(-6.0, -8.0), 5.5, CandyTheme.SKY, CandyTheme.COCOA, 1.6)
				CandyTheme.draw_outlined_circle(self, c + Vector2(7.0, -10.0), 4.2, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 1.5)
			"soak":
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 7.0), 18.0, 10.0, 0.0, Color("#F8C894"), CandyTheme.COCOA, 2.0)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 6.0), 13.0, 6.5, 0.0, Color("#FFE7C7"), Color.TRANSPARENT, 0.0)
				draw_arc(c + Vector2(-5.0, -9.0), 4.0, PI * 0.6, PI * 1.6, 8, CandyTheme.WHITE, 2.2, true)
				draw_arc(c + Vector2(5.0, -11.0), 4.0, PI * 0.6, PI * 1.6, 8, CandyTheme.WHITE, 2.2, true)
			"music":
				draw_style_box(CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 2, 6, 0, 0, 0), Rect2(c + Vector2(-15.0, -10.0), Vector2(30.0, 22.0)))
				draw_rect(Rect2(c + Vector2(-10.0, -4.0), Vector2(4.0, 10.0)), CandyTheme.COCOA_DARK)
				draw_rect(Rect2(c + Vector2(-2.0, -4.0), Vector2(4.0, 10.0)), CandyTheme.COCOA_DARK)
				draw_rect(Rect2(c + Vector2(6.0, -4.0), Vector2(4.0, 10.0)), CandyTheme.COCOA_DARK)
			"warm":
				CandyTheme.draw_star_shape(self, c + Vector2(0.0, -2.0), 13.0, 6.5, 5, CandyTheme.STAR_GOLD, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_star_shape(self, c + Vector2(0.0, 1.0), 7.0, 3.5, 5, CandyTheme.PINK_BRIGHT, Color.TRANSPARENT, 0.0)
			_:
				CandyTheme.draw_heart_shape(self, c + Vector2(0.0, 1.0), 13.5, CandyTheme.PINK_DEEP, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_star_shape(self, c + Vector2(10.0, -11.0), 5.5, 2.5, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.2)


class _MiniEyeButton extends Button:
	func _init() -> void:
		custom_minimum_size = Vector2(40.0, 48.0)
		tooltip_text = "定位到该楼层"
		CandyTheme.style_button(self, CandyTheme.SKY, CandyTheme.COCOA_DARK, 12, 2, 14)

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		CandyTheme.draw_ellipse_filled(self, c, 10.5, 6.5, 0.0, CandyTheme.WHITE, CandyTheme.COCOA_DARK, 1.8)
		CandyTheme.draw_outlined_circle(self, c, 3.8, Color("#6AA6C9"), CandyTheme.COCOA_DARK, 1.4)
		draw_circle(c, 1.8, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(-1.2, -1.2), 1.1, CandyTheme.WHITE)


# ==============================================================================
# Lifecycle
# ==============================================================================
func _ready() -> void:
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_build_ui()
	_wire_signals()
	refresh_view()


func _process(delta: float) -> void:
	if not visible:
		if _recipe_hold_active:
			_stop_recipe_hold()
		return

	if _recipe_hold_active:
		if _btn_rec_recipe_hold == null or not _btn_rec_recipe_hold.is_pressed():
			_stop_recipe_hold()
			return
		_recipe_hold_elapsed += delta
		if _recipe_hold_elapsed > HOLD_START_DELAY:
			var interval: float = HOLD_INTERVAL_SLOW
			if _recipe_hold_step >= 12:
				interval = HOLD_INTERVAL_FAST
			elif _recipe_hold_step >= 5:
				interval = HOLD_INTERVAL_MID
			_recipe_hold_accum += delta
			if _recipe_hold_accum >= interval:
				_recipe_hold_accum -= interval
				if not _perform_recommended_recipe_upgrade(true):
					_stop_recipe_hold()


func _build_ui() -> void:
	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	add_child(root_vb)

	# Header
	var header_panel: PanelContainer = PanelContainer.new()
	header_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header_panel)

	var header_hb: HBoxContainer = HBoxContainer.new()
	header_hb.add_theme_constant_override("separation", 8)
	header_panel.add_child(header_hb)

	var title: Label = CandyTheme.make_label("✦ 糖果工坊 · 食谱 · 休息设施", 20, CandyTheme.COCOA_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hb.add_child(title)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(42.0, 36.0)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 18)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		close_requested.emit()
	)
	header_hb.add_child(btn_close)

	# 3-Tab Main Navigation Bar
	var tab_hb: HBoxContainer = HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	root_vb.add_child(tab_hb)

	btn_tab_build = Button.new()
	btn_tab_build.text = "✦ 糖果工坊"
	btn_tab_build.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_build.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(0)
	)
	tab_hb.add_child(btn_tab_build)

	btn_tab_recipe = Button.new()
	btn_tab_recipe.text = "♡ 糖果食谱"
	btn_tab_recipe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_recipe.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(1)
	)
	tab_hb.add_child(btn_tab_recipe)

	btn_tab_rest = Button.new()
	btn_tab_rest.text = "✿ 休息设施"
	btn_tab_rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_tab_rest.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		set_active_tab(2)
	)
	tab_hb.add_child(btn_tab_rest)

	# ==========================================================================
	# TAB 0: 糖果工坊 (Build, Upgrade & Store/Restore)
	# ==========================================================================
	tab_build_root = VBoxContainer.new()
	tab_build_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_build_root.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_build_root)

	var mult_panel: PanelContainer = _create_multiplier_bar(mult_buttons)
	tab_build_root.add_child(mult_panel)

	var build_scroll: ScrollContainer = ScrollContainer.new()
	build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_build_root.add_child(build_scroll)

	build_list_vbox = VBoxContainer.new()
	build_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_list_vbox.add_theme_constant_override("separation", 10)
	build_scroll.add_child(build_list_vbox)

	# ==========================================================================
	# TAB 1: 糖果食谱 (Sweetness ♡ Balance + Quick Hold-to-Upgrade + 129 Recipes)
	# ==========================================================================
	tab_recipe_root = VBoxContainer.new()
	tab_recipe_root.visible = false
	tab_recipe_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_recipe_root.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_recipe_root)

	# Prominent Sweetness Balance + Unlocked Summary Strip
	var sw_strip: PanelContainer = PanelContainer.new()
	sw_strip.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 16, 1, 12, 7))
	tab_recipe_root.add_child(sw_strip)

	var sw_hb: HBoxContainer = HBoxContainer.new()
	sw_hb.add_theme_constant_override("separation", 8)
	sw_strip.add_child(sw_hb)

	lbl_sweet_balance = CandyTheme.make_label("♡ 当前甜蜜值：0", 16, CandyTheme.COCOA_DARK)
	lbl_sweet_balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sw_hb.add_child(lbl_sweet_balance)

	lbl_recipe_summary = CandyTheme.make_label("已解锁食谱：0 / 129", 14, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	sw_hb.add_child(lbl_recipe_summary)

	# Recommended Quick Recipe Hold-to-Upgrade Card
	_rec_recipe_card = PanelContainer.new()
	_rec_recipe_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.40), CandyTheme.COCOA, 3, 18, 2, 12, 8))
	tab_recipe_root.add_child(_rec_recipe_card)

	var rec_hb: HBoxContainer = HBoxContainer.new()
	rec_hb.add_theme_constant_override("separation", 10)
	_rec_recipe_card.add_child(rec_hb)

	var rec_info: VBoxContainer = VBoxContainer.new()
	rec_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_info.add_theme_constant_override("separation", 2)
	rec_hb.add_child(rec_info)

	_lbl_rec_recipe_title = CandyTheme.make_label("★ 推荐快速升级食谱", 16, CandyTheme.COCOA_DARK)
	rec_info.add_child(_lbl_rec_recipe_title)
	_lbl_rec_recipe_sub = CandyTheme.make_label("点按或长按右侧按钮，消耗甜蜜值连续升级！", 12, CandyTheme.COCOA_SOFT)
	rec_info.add_child(_lbl_rec_recipe_sub)

	_btn_rec_recipe_hold = Button.new()
	_btn_rec_recipe_hold.custom_minimum_size = Vector2(168.0, 50.0)
	_btn_rec_recipe_hold.text = "长按快升\n♡ 0"
	_btn_rec_recipe_hold.tooltip_text = "点按升 1 级，长按加速连续升级推荐食谱！"
	_btn_rec_recipe_hold.button_down.connect(_on_rec_recipe_hold_down)
	_btn_rec_recipe_hold.button_up.connect(_on_rec_recipe_hold_up)
	_btn_rec_recipe_hold.mouse_exited.connect(_on_rec_recipe_mouse_exited)
	CandyTheme.style_button(_btn_rec_recipe_hold, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 15, 3, 13)
	rec_hb.add_child(_btn_rec_recipe_hold)

	# Recipe line filters
	var filter_hb: HBoxContainer = HBoxContainer.new()
	filter_hb.add_theme_constant_override("separation", 6)
	tab_recipe_root.add_child(filter_hb)

	for key in ["all", "hard_candy", "gummy", "chocolate"]:
		var fb: Button = Button.new()
		fb.text = str(LINE_LABELS[key])
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fkey: String = str(key)
		fb.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			recipe_filter = fkey
			_update_filter_styles()
			_rebuild_recipe_list()
		)
		filter_hb.add_child(fb)
		recipe_filter_buttons[fkey] = fb

	var rec_scroll: ScrollContainer = ScrollContainer.new()
	rec_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rec_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_recipe_root.add_child(rec_scroll)

	recipe_list_vbox = VBoxContainer.new()
	recipe_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipe_list_vbox.add_theme_constant_override("separation", 8)
	rec_scroll.add_child(recipe_list_vbox)

	# ==========================================================================
	# TAB 2: 休息设施 (All 12 Rest Facilities)
	# ==========================================================================
	tab_rest_root = VBoxContainer.new()
	tab_rest_root.visible = false
	tab_rest_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_rest_root.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_rest_root)

	var rest_hdr: PanelContainer = PanelContainer.new()
	rest_hdr.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 16, 1, 12, 8))
	tab_rest_root.add_child(rest_hdr)

	var rest_hdr_hb: HBoxContainer = HBoxContainer.new()
	rest_hdr_hb.add_theme_constant_override("separation", 8)
	rest_hdr.add_child(rest_hdr_hb)

	lbl_rest_summary = CandyTheme.make_label("✿ 已建休息设施：0 / 12 · 甜蜜产出 0/s", 14, CandyTheme.COCOA_DARK)
	lbl_rest_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest_hdr_hb.add_child(lbl_rest_summary)

	pill_rest_night = PanelContainer.new()
	pill_rest_night.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2, 10, 3))
	rest_hdr_hb.add_child(pill_rest_night)
	lbl_rest_night_badge = CandyTheme.make_label("★ 夜晚 1.5×", 12, CandyTheme.COCOA_DARK)
	pill_rest_night.add_child(lbl_rest_night_badge)

	var rest_mult_panel: PanelContainer = _create_multiplier_bar(rest_mult_buttons)
	tab_rest_root.add_child(rest_mult_panel)

	var rest_scroll: ScrollContainer = ScrollContainer.new()
	rest_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rest_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_rest_root.add_child(rest_scroll)

	rest_list_vbox = VBoxContainer.new()
	rest_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest_list_vbox.add_theme_constant_override("separation", 10)
	rest_scroll.add_child(rest_list_vbox)


func _create_multiplier_bar(target_dict: Dictionary) -> PanelContainer:
	var mult_panel: PanelContainer = PanelContainer.new()
	mult_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 14, 0, 10, 6))

	var mult_hb: HBoxContainer = HBoxContainer.new()
	mult_hb.add_theme_constant_override("separation", 6)
	mult_panel.add_child(mult_hb)

	mult_hb.add_child(CandyTheme.make_label("升级倍率：", 14, CandyTheme.COCOA_DARK))
	for pair in [[1, "x1"], [10, "x10"], [100, "x100"], [-1, "MAX"]]:
		var m_val: int = int(pair[0])
		var m_txt: String = str(pair[1])
		var b: Button = Button.new()
		b.text = m_txt
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_multiplier_selected.bind(m_val))
		mult_hb.add_child(b)
		target_dict[m_val] = b
	return mult_panel


func _wire_signals() -> void:
	SignalBus.station_built.connect(func(_u: String, _s: String, _f: int) -> void: _schedule_refresh())
	SignalBus.station_upgraded.connect(func(_u: String, _l: int) -> void: _schedule_refresh())
	SignalBus.rest_station_built.connect(func(_u: String, _r: String, _f: int) -> void: _schedule_refresh())
	SignalBus.rest_station_upgraded.connect(func(_u: String, _l: int) -> void: _schedule_refresh())
	SignalBus.recipe_upgraded.connect(func(_c: String, _l: int) -> void:
		if _recipe_hold_active:
			_sync_recipe_header_and_quick_card()
		else:
			_schedule_refresh()
	)
	SignalBus.floor_unlocked.connect(func(_f: int) -> void: _schedule_refresh())
	SignalBus.game_loaded.connect(func() -> void: _schedule_refresh())
	SignalBus.time_weather_changed.connect(func(_h: float, _n: bool, _s: String, _w: String) -> void:
		if visible and active_tab == 2:
			_schedule_refresh()
	)
	SignalBus.currency_changed.connect(func(cid: String) -> void:
		if not visible:
			return
		if _recipe_hold_active and cid == "sweetness":
			_sync_recipe_header_and_quick_card()
			return
		if (cid == "gold" and (active_tab == 0 or active_tab == 2)) or (cid == "sweetness" and active_tab == 1):
			_schedule_refresh()
	)


func _schedule_refresh() -> void:
	if not visible or _dirty:
		return
	_dirty = true
	call_deferred("_flush_refresh")


func _flush_refresh() -> void:
	_dirty = false
	if visible:
		refresh_view()


func open_with_context(subtab: int, _ctx: String = "") -> void:
	set_active_tab(subtab)


func set_active_tab(idx: int) -> void:
	_stop_recipe_hold()
	active_tab = clampi(idx, 0, 2)
	tab_build_root.visible = (active_tab == 0)
	tab_recipe_root.visible = (active_tab == 1)
	tab_rest_root.visible = (active_tab == 2)
	_style_tabs()
	refresh_view()


func _style_tabs() -> void:
	CandyTheme.style_pill_button(btn_tab_build, CandyTheme.MINT, active_tab == 0, 15)
	CandyTheme.style_pill_button(btn_tab_recipe, CandyTheme.PINK, active_tab == 1, 15)
	CandyTheme.style_pill_button(btn_tab_rest, CandyTheme.LAVENDER, active_tab == 2, 15)


func refresh_view() -> void:
	_style_tabs()
	_update_multiplier_styles()
	_update_filter_styles()
	match active_tab:
		0:
			_rebuild_build_list()
		1:
			_rebuild_recipe_list()
		2:
			_rebuild_rest_list()


func _on_multiplier_selected(mult: int) -> void:
	CandyTheme.play_sfx("click")
	if EconomyManager != null:
		EconomyManager.buy_multiplier = mult
	_update_multiplier_styles()
	if active_tab == 0:
		_rebuild_build_list()
	elif active_tab == 2:
		_rebuild_rest_list()


func _update_multiplier_styles() -> void:
	var cur: int = EconomyManager.buy_multiplier if EconomyManager != null else 1
	for d in [mult_buttons, rest_mult_buttons]:
		for m_val in (d as Dictionary).keys():
			var btn: Button = (d as Dictionary)[m_val] as Button
			CandyTheme.style_pill_button(btn, CandyTheme.STAR_YELLOW, int(m_val) == cur, 14)


func _update_filter_styles() -> void:
	for key in recipe_filter_buttons.keys():
		var btn: Button = recipe_filter_buttons[key] as Button
		var col: Color = CandyTheme.PINK if key == "hard_candy" else (CandyTheme.MINT if key == "gummy" else (CandyTheme.CARAMEL if key == "chocolate" else CandyTheme.STAR_YELLOW))
		CandyTheme.style_pill_button(btn, col, key == recipe_filter, 14)


# ==============================================================================
# TAB 0: 糖果工坊 (Floors, Buildable, Built + Storage)
# ==============================================================================
func _rebuild_build_list() -> void:
	for c in build_list_vbox.get_children():
		c.queue_free()
	if GameManager == null or DataRegistry == null or EconomyManager == null:
		return

	# 1. Unlock Next Floor Banner
	_add_next_floor_banner()

	# Count active + stored stations per station_id so storing never bypasses limits
	var built_counts: Dictionary = {}
	for uid in GameManager.stations.keys():
		var st: Dictionary = GameManager.stations[uid] as Dictionary
		var sid: String = str(st.get("station_id", ""))
		built_counts[sid] = int(built_counts.get(sid, 0)) + 1
	for s_uid in GameManager.stored_stations.keys():
		var sst: Dictionary = GameManager.stored_stations[s_uid] as Dictionary
		var ssid: String = str(sst.get("station_id", ""))
		built_counts[ssid] = int(built_counts.get(ssid, 0)) + 1

	# 2. Next Unlockable Stations
	var all_defs: Array = DataRegistry.get_all_station_defs()
	var unlockable: Array = []
	for sdef_v in all_defs:
		if not (sdef_v is Dictionary):
			continue
		var sdef: Dictionary = sdef_v as Dictionary
		var sid: String = str(sdef.get("id", ""))
		var cat: String = str(sdef.get("category", "ingredient"))
		var cur_count: int = int(built_counts.get(sid, 0))
		var max_allowed: int = 1 if cat == "master" else 3
		if cur_count < max_allowed:
			unlockable.append({"def": sdef, "built_count": cur_count, "max_allowed": max_allowed})

	if not unlockable.is_empty():
		build_list_vbox.add_child(_make_section_header("✦ 可建造新站点（一建三筑 · 自带新兔兔！）", CandyTheme.PINK))
		var shown: int = 0
		for entry in unlockable:
			if shown >= 6:
				break
			var ed: Dictionary = entry as Dictionary
			_add_buildable_station_card(ed["def"] as Dictionary, int(ed["built_count"]), int(ed["max_allowed"]))
			shown += 1

	# 3. Built Active Stations Upgrade List (with 收纳 button!)
	var built_list: Array = []
	for uid in GameManager.stations.keys():
		built_list.append(GameManager.stations[uid])
	built_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: int = int(a.get("floor_index", 1))
		var fb: int = int(b.get("floor_index", 1))
		if fa != fb:
			return fa < fb
		return int(a.get("slot_index", 0)) < int(b.get("slot_index", 0))
	)

	build_list_vbox.add_child(_make_section_header("✦ 营业中糖果工坊（共 %d 座）" % built_list.size(), CandyTheme.MINT))
	var can_store_any: bool = built_list.size() > 1
	for st in built_list:
		_add_built_station_card(st as Dictionary, can_store_any)

	# 4. Stored Stations Section (with 取出 button!)
	if not GameManager.stored_stations.is_empty():
		build_list_vbox.add_child(_make_section_header("★ 已收纳工坊（共 %d 座 · 食谱与等级完整保留）" % GameManager.stored_stations.size(), CandyTheme.PEACH))
		for s_uid in GameManager.stored_stations.keys():
			var sst_v: Variant = GameManager.stored_stations[s_uid]
			if sst_v is Dictionary:
				_add_stored_station_card(str(s_uid), sst_v as Dictionary)


func _make_section_header(text_str: String, bg: Color) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(bg, CandyTheme.COCOA, 2, 12, 5))
	p.add_child(CandyTheme.make_label(text_str, 14, CandyTheme.COCOA_DARK))
	return p


func _add_next_floor_banner() -> void:
	var unlocked: int = int(GameManager.unlocked_floors)
	var all_floors: Array = DataRegistry.get_all_floor_defs()
	var next_floor_idx: int = unlocked + 1
	var next_def: Dictionary = DataRegistry.get_floor_def(next_floor_idx)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 18, 3, 12, 10))
	build_list_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	hb.add_child(info_vb)

	if next_def.is_empty():
		info_vb.add_child(CandyTheme.make_label("★ 糖果塔已全部解锁！（共 %d 层）" % unlocked, 16, CandyTheme.COCOA_DARK))
		info_vb.add_child(CandyTheme.make_label("所有甜蜜主题楼层已向兔兔们敞开大门～", 13, CandyTheme.COCOA_SOFT))
		return

	var fname: String = str(next_def.get("name", "第 %d 层糖果塔" % next_floor_idx))
	var cost: BigNumber = GameManager.get_next_floor_cost()
	var can_buy: bool = EconomyManager.can_afford_gold(cost)
	info_vb.add_child(CandyTheme.make_label("★ 解锁下一层：第 %d 层 · %s" % [next_floor_idx, fname], 16, CandyTheme.COCOA_DARK))
	info_vb.add_child(CandyTheme.make_label("当前已开放 %d / %d 层 · 扩建更多糖果与休息工位！" % [unlocked, maxi(unlocked, all_floors.size())], 13, CandyTheme.COCOA_SOFT))

	var btn: Button = Button.new()
	btn.text = "解锁楼层\n%s 金币" % CandyTheme.format_big(cost)
	btn.custom_minimum_size = Vector2(142.0, 52.0)
	btn.disabled = not can_buy
	CandyTheme.style_button(btn, CandyTheme.STAR_YELLOW if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn.pressed.connect(func() -> void:
		CandyTheme.play_sfx("reward")
		if GameManager.unlock_next_floor():
			SignalBus.toast_message.emit("✦ 成功解锁第 %d 层「%s」！" % [next_floor_idx, fname])
			refresh_view()
	)
	hb.add_child(btn)


func _add_buildable_station_card(sdef: Dictionary, built_count: int, max_allowed: int) -> void:
	var sid: String = str(sdef.get("id", ""))
	var sname: String = str(sdef.get("name", sid))
	var origin: String = str(sdef.get("cats_and_soup_origin", ""))
	var req_floor: int = int(sdef.get("floor_index", 1))
	var col: Color = CandyTheme.parse_color(sdef.get("color_hex", "#F9B8CE"), CandyTheme.PINK)
	var cost: BigNumber = GameManager.get_station_build_cost(sid) if GameManager.has_method("get_station_build_cost") else BigNumber.from_parts(float(sdef.get("unlock_cost_mantissa", 1.0)), int(sdef.get("unlock_cost_exp", 2)))
	var floor_locked: bool = req_floor > int(GameManager.unlocked_floors)
	var can_buy: bool = (not floor_locked) and (GameManager.can_build_station(sid) if GameManager.has_method("can_build_station") else EconomyManager.can_afford_gold(cost))

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 18, 3, 12, 10))
	build_list_vbox.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 10)
	vb.add_child(top_hb)

	top_hb.add_child(_StationKindBadge.new(sid, str(sdef.get("category", "ingredient")), col, 54.0))

	var mid_vb: VBoxContainer = VBoxContainer.new()
	mid_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_vb.add_theme_constant_override("separation", 2)
	top_hb.add_child(mid_vb)

	var copy_tag: String = (" (%d/%d)" % [built_count, max_allowed]) if max_allowed > 1 else ""
	mid_vb.add_child(CandyTheme.make_label("%s%s · %dF" % [sname, copy_tag, req_floor], 17, CandyTheme.COCOA_DARK))
	var sub_txt: String = ("经典原型：%s" % origin) if not origin.is_empty() else "糖果工坊生产站"
	if built_count > 0:
		sub_txt += " · 建同类继承等级!"
	mid_vb.add_child(CandyTheme.make_label(sub_txt, 12, CandyTheme.COCOA_SOFT))

	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(142.0, 54.0)
	if floor_locked:
		btn.text = "需解锁 %dF" % req_floor
		btn.disabled = true
	else:
		btn.text = "建造 + 新兔\n%s 金币" % CandyTheme.format_big(cost)
		btn.disabled = not can_buy
	CandyTheme.style_button(btn, CandyTheme.PINK_BRIGHT if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn.pressed.connect(func() -> void:
		CandyTheme.play_sfx("build")
		var res: Dictionary = GameManager.build_station(sid)
		if not res.is_empty():
			SignalBus.toast_message.emit("✦ 成功建造「%s」，一只新兔兔入驻啦！" % sname)
			refresh_view()
	)
	top_hb.add_child(btn)

	# 1-Build-3-Candies Preview Strip
	var candies: Variant = sdef.get("candies", [])
	if candies is Array and not (candies as Array).is_empty():
		var preview_hb: HBoxContainer = HBoxContainer.new()
		preview_hb.add_theme_constant_override("separation", 6)
		vb.add_child(preview_hb)
		preview_hb.add_child(CandyTheme.make_label("解锁糖果：", 12, CandyTheme.COCOA_SOFT))
		for c_v in (candies as Array):
			if not (c_v is Dictionary):
				continue
			var cd: Dictionary = c_v as Dictionary
			var pill: PanelContainer = PanelContainer.new()
			pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 7, 2))
			preview_hb.add_child(pill)
			var phb: HBoxContainer = HBoxContainer.new()
			phb.add_theme_constant_override("separation", 4)
			pill.add_child(phb)
			var c_col: Color = CandyTheme.parse_color(cd.get("color_hex", "#F9B8CE"), CandyTheme.PINK)
			phb.add_child(CandySwatch.new(str(cd.get("id", "")), str(cd.get("master_line", "hard_candy")), c_col, false, 22.0))
			phb.add_child(CandyTheme.make_label(str(cd.get("name", "糖果")), 12, CandyTheme.COCOA_DARK))


func _add_built_station_card(st: Dictionary, can_store: bool) -> void:
	var uid: String = str(st.get("uid", ""))
	var sid: String = str(st.get("station_id", ""))
	var lvl: int = int(st.get("level", 1))
	var fidx: int = int(st.get("floor_index", 1))
	var sdef: Dictionary = DataRegistry.get_station_def(sid)
	var sname: String = str(sdef.get("name", sid))
	var col: Color = CandyTheme.parse_color(sdef.get("color_hex", "#DCECE5"), CandyTheme.MINT)

	var out_bn: BigNumber = EconomyManager.get_station_output(st)
	var cycle_s: float = EconomyManager.get_station_cycle_seconds(st) if EconomyManager.has_method("get_station_cycle_seconds") else maxf(0.5, float(sdef.get("cycle_seconds", 3.0)))
	var cps_bn: BigNumber = out_bn.div_float(maxf(0.5, cycle_s))

	var mult: int = int(EconomyManager.buy_multiplier)
	var buy_count: int = mult
	if mult <= 0:
		buy_count = maxi(1, EconomyManager.get_max_affordable_upgrades(st))
	var upg_cost: BigNumber = EconomyManager.get_station_upgrade_cost(st, buy_count)
	var can_afford: bool = EconomyManager.can_afford_gold(upg_cost)

	var b_uid: String = str(st.get("bunny_uid", ""))
	var bunny_info: String = "待入驻"
	var skill_matched: bool = false
	if not b_uid.is_empty() and GameManager.bunnies.has(b_uid):
		var b: Dictionary = GameManager.bunnies[b_uid] as Dictionary
		bunny_info = str(b.get("name", "小兔"))
		skill_matched = (str(b.get("primary_skill_station_id", "")) == sid)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 18, 2, 10, 8))
	build_list_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	card.add_child(hb)

	# Level badge
	var lvl_badge: PanelContainer = PanelContainer.new()
	lvl_badge.custom_minimum_size = Vector2(56.0, 54.0)
	lvl_badge.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(col, CandyTheme.COCOA, 3, 14, 0, 4, 4))
	hb.add_child(lvl_badge)
	var lvb: VBoxContainer = VBoxContainer.new()
	lvb.alignment = BoxContainer.ALIGNMENT_CENTER
	lvb.add_theme_constant_override("separation", 0)
	lvl_badge.add_child(lvb)
	lvb.add_child(CandyTheme.make_label("%dF" % fidx, 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))
	lvb.add_child(CandyTheme.make_label("Lv.%d" % lvl, 14, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	hb.add_child(info_vb)

	var name_hb: HBoxContainer = HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 6)
	info_vb.add_child(name_hb)
	name_hb.add_child(CandyTheme.make_label(sname, 16, CandyTheme.COCOA_DARK))
	if skill_matched:
		var match_pill: PanelContainer = PanelContainer.new()
		match_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.GREEN_SOFT, CandyTheme.GREEN_MATCH, 2, 6, 1))
		match_pill.add_child(CandyTheme.make_label("★ 契合", 11, CandyTheme.COCOA_DARK))
		name_hb.add_child(match_pill)

	info_vb.add_child(CandyTheme.make_label("✦ %s/s · 值班：%s" % [CandyTheme.format_big(cps_bn), bunny_info], 12, CandyTheme.COCOA_SOFT))

	# Compact 收纳 (Store Station) button
	var btn_store: Button = Button.new()
	btn_store.text = "收纳"
	btn_store.custom_minimum_size = Vector2(52.0, 48.0)
	btn_store.disabled = not can_store
	btn_store.tooltip_text = "将工坊收纳进仓库整理楼层（等级与食谱被动不丢失）" if can_store else "至少需保留 1 座营业中的糖果工坊"
	CandyTheme.style_button(btn_store, CandyTheme.PEACH if can_store else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 2, 12)
	btn_store.pressed.connect(func() -> void:
		if GameManager.store_station(uid):
			SignalBus.toast_message.emit("✦ 已收纳「%s」，可随时在工坊列表下方取出！" % sname)
			refresh_view()
	)
	hb.add_child(btn_store)

	# Focus floor custom vector eye button
	var btn_eye: _MiniEyeButton = _MiniEyeButton.new()
	btn_eye.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		focus_floor_and_close.emit(maxi(0, fidx - 1))
	)
	hb.add_child(btn_eye)

	# Upgrade button
	var btn_upg: Button = Button.new()
	btn_upg.custom_minimum_size = Vector2(132.0, 52.0)
	btn_upg.text = "升级 +%d级\n%s 金币" % [buy_count, CandyTheme.format_big(upg_cost)]
	btn_upg.disabled = not can_afford
	CandyTheme.style_button(btn_upg, CandyTheme.MINT if can_afford else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 12)
	btn_upg.pressed.connect(func() -> void:
		CandyTheme.play_sfx("upgrade")
		if GameManager.upgrade_station(uid):
			refresh_view()
	)
	hb.add_child(btn_upg)


func _add_stored_station_card(uid: String, st: Dictionary) -> void:
	var sid: String = str(st.get("station_id", ""))
	var lvl: int = int(st.get("level", 1))
	var sdef: Dictionary = DataRegistry.get_station_def(sid)
	var sname: String = str(sdef.get("name", sid))
	var col: Color = CandyTheme.parse_color(sdef.get("color_hex", "#DCECE5"), CandyTheme.MINT)

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 16, 1, 10, 8))
	build_list_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	hb.add_child(_StationKindBadge.new(sid, str(sdef.get("category", "ingredient")), col.lerp(CandyTheme.CREAM_DEEP, 0.35), 48.0))

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 2)
	hb.add_child(info_vb)
	info_vb.add_child(CandyTheme.make_label("%s  Lv.%d [收纳中]" % [sname, lvl], 15, CandyTheme.COCOA_DARK))
	info_vb.add_child(CandyTheme.make_label("等级与已解锁糖果食谱已安全保存，点击取出即可恢复营业", 12, CandyTheme.COCOA_SOFT))

	var btn_restore: Button = Button.new()
	btn_restore.text = "取出营业"
	btn_restore.custom_minimum_size = Vector2(106.0, 44.0)
	CandyTheme.style_button(btn_restore, CandyTheme.MINT, CandyTheme.COCOA_DARK, 14, 3, 13)
	btn_restore.pressed.connect(func() -> void:
		if GameManager.restore_station(uid):
			SignalBus.toast_message.emit("✦ 已将「%s」放回糖果塔继续营业！" % sname)
			refresh_view()
	)
	hb.add_child(btn_restore)


# ==============================================================================
# TAB 1: 糖果食谱 (Sweetness ♡ Upgrade + Quick Hold-to-Upgrade)
# ==============================================================================
func _sync_recipe_header_and_quick_card() -> void:
	if EconomyManager == null or GameManager == null:
		return
	var sw_str: String = CandyTheme.format_big(EconomyManager.sweetness_bn)
	lbl_sweet_balance.text = "♡ 当前甜蜜值：%s" % sw_str

	_rec_recipe_data = GameManager.get_recommended_recipe_upgrade() if GameManager.has_method("get_recommended_recipe_upgrade") else {"valid": false}
	var valid: bool = bool(_rec_recipe_data.get("valid", false))
	var can_buy: bool = valid and bool(_rec_recipe_data.get("can_afford", false))
	if not valid:
		_lbl_rec_recipe_title.text = "★ 暂无可升级食谱"
		_lbl_rec_recipe_sub.text = "建造新糖果工坊即可解锁更多食谱！"
		_btn_rec_recipe_hold.text = "待解锁"
		_btn_rec_recipe_hold.disabled = true
		CandyTheme.style_button(_btn_rec_recipe_hold, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 15, 2, 13)
		return

	var rname: String = str(_rec_recipe_data.get("name", "糖果"))
	var rlv: int = int(_rec_recipe_data.get("level", 1))
	var rcost: BigNumber = _rec_recipe_data.get("cost", BigNumber.zero()) as BigNumber
	_lbl_rec_recipe_title.text = "★ 推荐快升：%s  Lv.%d → %d" % [rname, rlv, rlv + 1]
	_lbl_rec_recipe_sub.text = "按住右侧按钮可加速连升 · 升级提升对应甜品线售价！"
	_btn_rec_recipe_hold.text = "长按快升 +1\n♡ %s" % CandyTheme.format_big(rcost)
	_btn_rec_recipe_hold.disabled = not can_buy
	CandyTheme.style_button(_btn_rec_recipe_hold, CandyTheme.PINK_BRIGHT if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 15, 3, 13)


func _on_rec_recipe_hold_down() -> void:
	_recipe_hold_elapsed = 0.0
	_recipe_hold_accum = 0.0
	_recipe_hold_step = 0
	if _perform_recommended_recipe_upgrade(false):
		_recipe_hold_active = true
	else:
		_recipe_hold_active = false
		CandyTheme.play_sfx("error")
		SignalBus.toast_message.emit("♡ 甜蜜值不足，升级休息设施可收获更多甜蜜值！")


func _on_rec_recipe_hold_up() -> void:
	var was_holding: bool = _recipe_hold_active
	_stop_recipe_hold()
	if was_holding and visible and active_tab == 1:
		_rebuild_recipe_list()


func _on_rec_recipe_mouse_exited() -> void:
	if _recipe_hold_active and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_stop_recipe_hold()
		if visible and active_tab == 1:
			_rebuild_recipe_list()


func _stop_recipe_hold() -> void:
	_recipe_hold_active = false
	_recipe_hold_elapsed = 0.0
	_recipe_hold_accum = 0.0
	_recipe_hold_step = 0


func _perform_recommended_recipe_upgrade(from_hold: bool) -> bool:
	if GameManager == null or not GameManager.has_method("get_recommended_recipe_upgrade"):
		return false
	var rec: Dictionary = GameManager.get_recommended_recipe_upgrade()
	if not bool(rec.get("valid", false)) or not bool(rec.get("can_afford", false)):
		_sync_recipe_header_and_quick_card()
		return false
	var cid: String = str(rec.get("candy_id", ""))
	if cid.is_empty() or not GameManager.upgrade_recipe(cid, 1):
		_sync_recipe_header_and_quick_card()
		return false

	_recipe_hold_step += 1
	if AudioManager != null:
		if AudioManager.has_method("play_chime_pitch"):
			AudioManager.call("play_chime_pitch", _recipe_hold_step if from_hold else 1)
		else:
			CandyTheme.play_sfx("sparkle")
	_sync_recipe_header_and_quick_card()
	if not from_hold:
		_schedule_refresh()
	return true


func _rebuild_recipe_list() -> void:
	for c in recipe_list_vbox.get_children():
		c.queue_free()
	if DataRegistry == null or GameManager == null or EconomyManager == null:
		return

	_sync_recipe_header_and_quick_card()

	var all_candies: Array = []
	var seen: Dictionary = {}
	for sdef_v in DataRegistry.get_all_station_defs():
		if not (sdef_v is Dictionary):
			continue
		var sdef: Dictionary = sdef_v as Dictionary
		var sname: String = str(sdef.get("name", ""))
		var origin: String = str(sdef.get("cats_and_soup_origin", ""))
		var candies: Variant = sdef.get("candies", [])
		if candies is Array:
			for cd_v in (candies as Array):
				if not (cd_v is Dictionary):
					continue
				var cd: Dictionary = cd_v as Dictionary
				var cid: String = str(cd.get("id", ""))
				if cid.is_empty() or seen.has(cid):
					continue
				seen[cid] = true
				var entry: Dictionary = cd.duplicate(true)
				entry["_station_name"] = sname
				entry["_origin"] = str(cd.get("cats_and_soup_origin", origin))
				all_candies.append(entry)

	var total_unlocked: int = 0
	for c_entry_v in all_candies:
		var c_entry: Dictionary = c_entry_v as Dictionary
		if GameManager.unlocked_candies.has(str(c_entry.get("id", ""))):
			total_unlocked += 1
	lbl_recipe_summary.text = "已解锁食谱：%d / %d 种" % [total_unlocked, all_candies.size()]

	var filtered: Array = []
	for c_entry_v in all_candies:
		var c_entry: Dictionary = c_entry_v as Dictionary
		var line: String = str(c_entry.get("master_line", "hard_candy"))
		if recipe_filter != "all" and line != recipe_filter:
			continue
		filtered.append(c_entry)

	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ua: bool = GameManager.unlocked_candies.has(str(a.get("id", "")))
		var ub: bool = GameManager.unlocked_candies.has(str(b.get("id", "")))
		if ua != ub:
			return ua
		return false
	)

	for c_entry_v in filtered:
		_add_recipe_card(c_entry_v as Dictionary)


func _add_recipe_card(cd: Dictionary) -> void:
	var cid: String = str(cd.get("id", ""))
	var cname: String = str(cd.get("name", cid))
	var line: String = str(cd.get("master_line", "hard_candy"))
	var st_name: String = str(cd.get("_station_name", ""))
	var origin: String = str(cd.get("_origin", ""))
	var col: Color = CandyTheme.parse_color(cd.get("color_hex", "#F9B8CE"), CandyTheme.PINK)
	var is_unlocked: bool = GameManager.unlocked_candies.has(cid)
	var lvl: int = int((GameManager.unlocked_candies.get(cid, {}) as Dictionary).get("level", 1)) if is_unlocked else 0

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE if is_unlocked else CandyTheme.CREAM_ALT, CandyTheme.COCOA if is_unlocked else CandyTheme.COCOA_SOFT, 2, 16, 2 if is_unlocked else 0, 10, 7))
	recipe_list_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	hb.add_child(CandySwatch.new(cid, line, col, not is_unlocked, 50.0))

	var mid: VBoxContainer = VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	hb.add_child(mid)

	var line_cn: String = "熬糖" if line == "hard_candy" else ("果冻" if line == "gummy" else "巧克力")
	var title_txt: String = "%s  [%s]" % [cname, line_cn]
	if is_unlocked:
		title_txt += "  Lv.%d" % lvl
	mid.add_child(CandyTheme.make_label(title_txt, 16, CandyTheme.COCOA_DARK if is_unlocked else CandyTheme.COCOA_SOFT))

	var meta_txt: String = "来源站点：%s" % st_name
	if not origin.is_empty():
		meta_txt += " · 原型:%s" % origin
	mid.add_child(CandyTheme.make_label(meta_txt, 12, CandyTheme.COCOA_SOFT))

	if is_unlocked:
		var cost: BigNumber = EconomyManager.get_recipe_upgrade_cost(cid)
		var can_buy: bool = EconomyManager.can_afford_sweetness(cost)
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(138.0, 46.0)
		btn.text = "♡ 升级食谱\n♡ %s" % CandyTheme.format_big(cost)
		btn.disabled = not can_buy
		CandyTheme.style_button(btn, CandyTheme.PINK if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 2, 13)
		btn.pressed.connect(func() -> void:
			if GameManager.upgrade_recipe(cid, 1):
				CandyTheme.play_sfx("sparkle")
				refresh_view()
		)
		hb.add_child(btn)
	else:
		var lock_pill: PanelContainer = PanelContainer.new()
		lock_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 2, 10, 6))
		lock_pill.add_child(CandyTheme.make_label("建「%s」解锁" % st_name, 12, CandyTheme.COCOA_SOFT))
		hb.add_child(lock_pill)


# ==============================================================================
# TAB 2: 休息设施 (All 12 Rest Facilities)
# ==============================================================================
func _rebuild_rest_list() -> void:
	for c in rest_list_vbox.get_children():
		c.queue_free()
	if DataRegistry == null or GameManager == null or EconomyManager == null:
		return

	var all_rest_defs: Array = DataRegistry.get_all_rest_station_defs()
	var built_by_id: Dictionary = {}
	for r_uid in GameManager.rest_stations.keys():
		var r_v: Variant = GameManager.rest_stations[r_uid]
		if r_v is Dictionary:
			built_by_id[str((r_v as Dictionary).get("rest_id", ""))] = r_v

	var sweet_ps: BigNumber = EconomyManager.get_total_sweetness_per_sec()
	lbl_rest_summary.text = "✿ 已建休息设施：%d / %d · 甜蜜产出 ♡ %s/s" % [built_by_id.size(), all_rest_defs.size(), CandyTheme.format_big(sweet_ps)]

	var is_night_now: bool = (TimeWeatherManager != null and TimeWeatherManager.is_night())
	if is_night_now:
		pill_rest_night.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, Color("#B46312"), 2, 10, 3))
		lbl_rest_night_badge.text = "★ 夜晚 1.5× 生效中"
	else:
		pill_rest_night.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 10, 3))
		lbl_rest_night_badge.text = "✦ 夜晚 1.5× 甜蜜"

	for rdef_v in all_rest_defs:
		if not (rdef_v is Dictionary):
			continue
		var rdef: Dictionary = rdef_v as Dictionary
		var rid: String = str(rdef.get("id", ""))
		var built_inst: Dictionary = built_by_id.get(rid, {}) as Dictionary
		_add_rest_facility_card(rdef, built_inst, is_night_now)


func _get_max_affordable_rest_upgrades(rest_inst: Dictionary) -> int:
	if EconomyManager == null:
		return 1
	var steps: int = 0
	for candidate in [100, 50, 25, 10, 5, 1]:
		if EconomyManager.can_afford_gold(EconomyManager.get_rest_upgrade_cost(rest_inst, candidate)):
			steps = candidate
			break
	if steps <= 0:
		return 1
	while steps < 200 and EconomyManager.can_afford_gold(EconomyManager.get_rest_upgrade_cost(rest_inst, steps + 1)):
		steps += 1
	return steps


func _add_rest_facility_card(rdef: Dictionary, built_inst: Dictionary, is_night_now: bool) -> void:
	var rid: String = str(rdef.get("id", ""))
	var rname: String = str(rdef.get("name", rid))
	var rdesc: String = str(rdef.get("desc", "兔兔休息放松即可产生大量甜蜜值！"))
	var req_floor: int = int(rdef.get("floor_index", 1))
	var cycle_s: float = maxf(1.0, float(rdef.get("cycle_seconds", 8.0)))
	var anim_style: String = str(rdef.get("anim_style", "nap"))
	var art_path: String = str(rdef.get("art_path", ""))
	var col: Color = CandyTheme.parse_color(rdef.get("accent_hex", "#FAD4E2"), CandyTheme.PINK)

	var is_built: bool = not built_inst.is_empty()
	var floor_locked: bool = (not is_built) and (req_floor > int(GameManager.unlocked_floors))

	var card: PanelContainer = PanelContainer.new()
	var card_bg: Color = CandyTheme.WHITE if is_built else (CandyTheme.CREAM_ALT if floor_locked else CandyTheme.CREAM)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(card_bg, CandyTheme.COCOA if not floor_locked else CandyTheme.COCOA_SOFT, 3 if is_built else 2, 18, 2 if not floor_locked else 0, 10, 8))
	rest_list_vbox.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	hb.add_child(_RestFacilityBadge.new(art_path, anim_style, col, floor_locked, 58.0))

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 3)
	hb.add_child(info_vb)

	# Title Row: Name + Floor + Level + Night 1.5x Badge
	var title_hb: HBoxContainer = HBoxContainer.new()
	title_hb.add_theme_constant_override("separation", 6)
	info_vb.add_child(title_hb)

	var lvl: int = int(built_inst.get("level", 0)) if is_built else 0
	var title_str: String = "%s · %dF" % [rname, req_floor]
	if is_built:
		title_str += "  Lv.%d" % lvl
	title_hb.add_child(CandyTheme.make_label(title_str, 16, CandyTheme.COCOA_DARK if not floor_locked else CandyTheme.COCOA_SOFT))

	var night_pill: PanelContainer = PanelContainer.new()
	night_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW if is_night_now else CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 1, 6, 1))
	night_pill.add_child(CandyTheme.make_label("夜 1.5×", 10, CandyTheme.COCOA_DARK))
	title_hb.add_child(night_pill)

	# Sweetness Output line
	var out_bn: BigNumber = EconomyManager.get_rest_sweetness_output(built_inst) if is_built else BigNumber.from_float(float(rdef.get("base_sweetness", 12.0)))
	var out_txt: String = "♡ +%s 甜蜜 / %.1fs" % [CandyTheme.format_big(out_bn), cycle_s]
	if is_night_now and is_built:
		out_txt += "  (含夜晚 1.5×!)"
	info_vb.add_child(CandyTheme.make_label(out_txt, 13, Color("#C44A7A") if is_built else CandyTheme.COCOA_SOFT))

	var desc_lbl: Label = CandyTheme.make_label(rdesc, 11, CandyTheme.COCOA_SOFT)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(desc_lbl)

	if is_built:
		var rest_uid: String = str(built_inst.get("uid", ""))
		var fidx: int = int(built_inst.get("floor_index", req_floor))
		var mult: int = int(EconomyManager.buy_multiplier)
		var buy_steps: int = mult if mult > 0 else _get_max_affordable_rest_upgrades(built_inst)
		var upg_cost: BigNumber = EconomyManager.get_rest_upgrade_cost(built_inst, buy_steps)
		var can_buy: bool = EconomyManager.can_afford_gold(upg_cost)

		var btn_eye: _MiniEyeButton = _MiniEyeButton.new()
		btn_eye.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			focus_floor_and_close.emit(maxi(0, fidx - 1))
		)
		hb.add_child(btn_eye)

		var btn_upg: Button = Button.new()
		btn_upg.custom_minimum_size = Vector2(134.0, 52.0)
		btn_upg.text = "升级 +%d级\n%s 金币" % [buy_steps, CandyTheme.format_big(upg_cost)]
		btn_upg.disabled = not can_buy
		CandyTheme.style_button(btn_upg, CandyTheme.LAVENDER if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 12)
		btn_upg.pressed.connect(func() -> void:
			if GameManager.upgrade_rest_station(rest_uid, buy_steps):
				refresh_view()
		)
		hb.add_child(btn_upg)
	elif floor_locked:
		var btn_lock: Button = Button.new()
		btn_lock.custom_minimum_size = Vector2(134.0, 50.0)
		btn_lock.text = "需解锁 %dF" % req_floor
		btn_lock.disabled = true
		CandyTheme.style_button(btn_lock, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 13)
		hb.add_child(btn_lock)
	else:
		var bcost: BigNumber = GameManager.get_rest_build_cost(rid)
		var can_build: bool = GameManager.can_build_rest_station(rid)
		var btn_build: Button = Button.new()
		btn_build.custom_minimum_size = Vector2(134.0, 52.0)
		btn_build.text = "✿ 建造休息区\n%s 金币" % CandyTheme.format_big(bcost)
		btn_build.disabled = not can_build
		CandyTheme.style_button(btn_build, CandyTheme.PINK_BRIGHT if can_build else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 14, 3, 12)
		btn_build.pressed.connect(func() -> void:
			var res: Dictionary = GameManager.build_rest_station(rid)
			if not res.is_empty():
				SignalBus.toast_message.emit("✦ 成功建造休息设施「%s」，兔兔们可以来收获甜蜜值啦！" % rname)
				refresh_view()
		)
		hb.add_child(btn_build)
