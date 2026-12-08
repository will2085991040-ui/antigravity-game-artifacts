class_name AudioJukeboxPopup
extends Control

## Cozy Pastel 5-Channel ASMR Audio Mixer & 6-Track Candy Jukebox Modal Popup.
## Zero OS emojis — all icons are crisp hand-drawn cocoa-outlined storybook vectors.

signal close_requested()

const CHANNEL_ROWS: Array = [
	{"id": "bgm", "label": "背景音乐 (BGM)", "color": CandyTheme.PINK_DEEP, "icon": "bgm"},
	{"id": "cook_asmr", "label": "熬糖冒泡 (烹饪ASMR)", "color": CandyTheme.CARAMEL, "icon": "cook_asmr"},
	{"id": "rest_foley", "label": "休息拟音 (交互音效)", "color": CandyTheme.MINT_DARK, "icon": "rest_foley"},
	{"id": "weather", "label": "窗外雨雪 (环境白噪音)", "color": Color("#7BB8E0"), "icon": "weather"},
	{"id": "voice", "label": "兔兔语音 (对话)", "color": CandyTheme.LAVENDER_DEEP, "icon": "voice"},
]

var _syncing_ui: bool = false
var _sliders_by_channel: Dictionary = {}
var _pct_labels_by_channel: Dictionary = {}
var _track_cards_by_id: Dictionary = {}
var _chk_auto_sync: CheckBox = null
var _btn_mute: Button = null
var _mute_glyph: _AudioGlyph = null
var _lbl_now_playing: Label = null
var _preview_step: int = 0


class _AudioGlyph extends Control:
	var kind: String = "bgm"
	var tint: Color = CandyTheme.PINK_DEEP
	var muted_state: bool = false

	func _init(p_kind: String, p_tint: Color, p_size: Vector2 = Vector2(28.0, 28.0)) -> void:
		kind = p_kind
		tint = p_tint
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_muted_state(is_m: bool) -> void:
		muted_state = is_m
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		match kind:
			"header_disc":
				CandyTheme.draw_outlined_circle(self, c, r, CandyTheme.CREAM, CandyTheme.COCOA, 2.2)
				CandyTheme.draw_outlined_circle(self, c, r * 0.72, tint, CandyTheme.COCOA, 1.8)
				CandyTheme.draw_outlined_circle(self, c, r * 0.24, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.5)
				draw_arc(c, r * 0.48, -2.3, -1.2, 10, Color(1.0, 1.0, 1.0, 0.75), 1.8, true)
			"bgm":
				CandyTheme.draw_outlined_circle(self, c, r, tint.lerp(CandyTheme.WHITE, 0.55), CandyTheme.COCOA, 1.8)
				draw_line(c + Vector2(-3.0, 5.0), c + Vector2(-3.0, -5.0), CandyTheme.COCOA_DARK, 2.0, true)
				draw_line(c + Vector2(5.0, 3.0), c + Vector2(5.0, -6.5), CandyTheme.COCOA_DARK, 2.0, true)
				draw_line(c + Vector2(-3.0, -5.0), c + Vector2(5.0, -6.5), CandyTheme.COCOA_DARK, 2.4, true)
				CandyTheme.draw_outlined_circle(self, c + Vector2(-5.2, 5.2), 2.8, tint, CandyTheme.COCOA_DARK, 1.4)
				CandyTheme.draw_outlined_circle(self, c + Vector2(2.8, 3.4), 2.8, tint, CandyTheme.COCOA_DARK, 1.4)
			"cook_asmr":
				CandyTheme.draw_outlined_circle(self, c, r, tint.lerp(CandyTheme.WHITE, 0.58), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 3.5), 7.5, 5.0, 0.0, tint, CandyTheme.COCOA, 1.7)
				draw_line(c + Vector2(-8.0, 0.5), c + Vector2(8.0, 0.5), CandyTheme.COCOA, 2.0, true)
				CandyTheme.draw_outlined_circle(self, c + Vector2(-3.0, -4.5), 2.2, CandyTheme.WHITE, CandyTheme.COCOA, 1.2)
				CandyTheme.draw_outlined_circle(self, c + Vector2(3.2, -6.2), 2.6, CandyTheme.WHITE, CandyTheme.COCOA, 1.2)
			"rest_foley":
				CandyTheme.draw_outlined_circle(self, c, r, tint.lerp(CandyTheme.WHITE, 0.55), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_star_shape(self, c, 7.6, 3.5, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.6)
				draw_circle(c + Vector2(-2.0, -2.0), 1.4, CandyTheme.WHITE)
			"weather":
				CandyTheme.draw_outlined_circle(self, c, r, tint.lerp(CandyTheme.WHITE, 0.55), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_cloud_icon(self, c + Vector2(0.0, -2.5), 8.2, CandyTheme.WHITE)
				draw_line(c + Vector2(-3.5, 4.0), c + Vector2(-4.8, 7.5), tint.darkened(0.15), 1.9, true)
				draw_line(c + Vector2(0.5, 4.5), c + Vector2(-0.8, 8.0), tint.darkened(0.15), 1.9, true)
				draw_line(c + Vector2(4.5, 4.0), c + Vector2(3.2, 7.5), tint.darkened(0.15), 1.9, true)
			"voice":
				CandyTheme.draw_outlined_circle(self, c, r, tint.lerp(CandyTheme.WHITE, 0.58), CandyTheme.COCOA, 1.8)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(-3.5, -5.5), 2.3, 4.6, -0.15, CandyTheme.WHITE, CandyTheme.COCOA, 1.3)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(3.5, -5.5), 2.3, 4.6, 0.15, CandyTheme.WHITE, CandyTheme.COCOA, 1.3)
				CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 1.8), 6.8, 5.2, 0.0, CandyTheme.WHITE, CandyTheme.COCOA, 1.6)
				draw_circle(c + Vector2(-2.2, 1.5), 1.1, CandyTheme.COCOA_DARK)
				draw_circle(c + Vector2(2.2, 1.5), 1.1, CandyTheme.COCOA_DARK)
			"speaker":
				var cone: PackedVector2Array = PackedVector2Array([
					c + Vector2(-8.5, -3.5),
					c + Vector2(-3.5, -3.5),
					c + Vector2(2.0, -7.5),
					c + Vector2(2.0, 7.5),
					c + Vector2(-3.5, 3.5),
					c + Vector2(-8.5, 3.5),
				])
				draw_colored_polygon(cone, CandyTheme.CREAM if muted_state else CandyTheme.STAR_YELLOW)
				var closed: PackedVector2Array = PackedVector2Array(cone)
				closed.append(cone[0])
				draw_polyline(closed, CandyTheme.COCOA_DARK, 1.9, true)
				if muted_state:
					draw_line(c + Vector2(4.5, -4.5), c + Vector2(10.5, 4.5), CandyTheme.RED_WARN, 2.4, true)
					draw_line(c + Vector2(10.5, -4.5), c + Vector2(4.5, 4.5), CandyTheme.RED_WARN, 2.4, true)
				else:
					draw_arc(c + Vector2(2.5, 0.0), 4.5, -0.75, 0.75, 10, CandyTheme.COCOA_DARK, 1.8, true)
					draw_arc(c + Vector2(2.5, 0.0), 7.8, -0.75, 0.75, 12, CandyTheme.COCOA_DARK, 1.8, true)


class _JukeboxTrackPill extends Button:
	var track_id: String = ""
	var track_name: String = ""
	var track_subtitle: String = ""
	var accent_color: Color = CandyTheme.PINK
	var is_playing_track: bool = false
	var _t: float = 0.0

	func _init(def: Dictionary) -> void:
		track_id = str(def.get("id", "morning_sugar"))
		track_name = str(def.get("name", "糖果圆舞曲"))
		track_subtitle = str(def.get("subtitle", "温暖治愈曲目"))
		accent_color = CandyTheme.parse_color(def.get("accent_hex", "#FFE28A"), CandyTheme.STAR_YELLOW)
		text = ""
		custom_minimum_size = Vector2(0.0, 72.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		CandyTheme.attach_press_bounce(self)
		set_playing_state(false)

	func set_playing_state(playing: bool) -> void:
		is_playing_track = playing
		var fill: Color = accent_color.lerp(CandyTheme.WHITE, 0.16) if playing else accent_color.lerp(CandyTheme.CREAM, 0.62)
		var border: Color = CandyTheme.COCOA_DARK if playing else CandyTheme.COCOA
		var bw: int = 3 if playing else 2
		add_theme_stylebox_override("normal", CandyTheme.make_button_style(fill, border, bw, 16, 2.5 if playing else 1.5, 10, 8))
		add_theme_stylebox_override("hover", CandyTheme.make_button_style(fill.lightened(0.05), border, bw, 16, 2.5, 10, 8))
		add_theme_stylebox_override("pressed", CandyTheme.make_button_style(fill.darkened(0.05), CandyTheme.COCOA_DARK, bw, 16, 0.5, 10, 8))
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if is_playing_track:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var disc_c: Vector2 = Vector2(30.0, h * 0.5)

		# Hand-drawn pastel vinyl disc
		CandyTheme.draw_outlined_circle(self, disc_c, 18.0, CandyTheme.COCOA_DARK, CandyTheme.COCOA, 2.2)
		draw_arc(disc_c, 13.5, _t * 2.2, _t * 2.2 + 1.4, 12, Color(1.0, 1.0, 1.0, 0.35), 1.6, true)
		draw_arc(disc_c, 13.5, _t * 2.2 + PI, _t * 2.2 + PI + 1.4, 12, Color(1.0, 1.0, 1.0, 0.35), 1.6, true)
		CandyTheme.draw_outlined_circle(self, disc_c, 7.2, accent_color, CandyTheme.COCOA, 1.6)
		draw_circle(disc_c, 2.2, CandyTheme.CREAM)

		# Text block
		var tx: float = 56.0
		var badge_w: float = 78.0 if is_playing_track else 54.0
		var title_w: float = maxf(60.0, w - tx - badge_w - 10.0)
		var font: Font = CandyTheme.get_font()
		draw_string(font, Vector2(tx, 29.0), track_name, HORIZONTAL_ALIGNMENT_LEFT, title_w, 15, CandyTheme.COCOA_DARK)
		draw_string(font, Vector2(tx, 50.0), track_subtitle, HORIZONTAL_ALIGNMENT_LEFT, maxf(60.0, w - tx - 14.0), 11, CandyTheme.COCOA_SOFT)

		# Live playing indicator pill or mini animated equalizer
		if is_playing_track:
			var pill_r: Rect2 = Rect2(Vector2(w - badge_w - 8.0, 10.0), Vector2(badge_w, 22.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.WHITE, CandyTheme.COCOA, 2, 4, 2), pill_r)
			draw_string(font, Vector2(pill_r.position.x, pill_r.position.y + 15.0), "♪ 播放中", HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x, 11, CandyTheme.PINK_DEEP)
			# Tiny dancing equalizer bars at bottom right
			for i in range(3):
				var bx: float = w - 28.0 + float(i) * 6.0
				var bh: float = 5.0 + absf(sin(_t * 6.5 + float(i) * 1.4)) * 9.0
				draw_rect(Rect2(Vector2(bx, h - 10.0 - bh), Vector2(4.0, bh)), CandyTheme.COCOA_DARK)
		else:
			var idle_r: Rect2 = Rect2(Vector2(w - badge_w - 8.0, 11.0), Vector2(badge_w, 20.0))
			draw_style_box(CandyTheme.make_pill_style(Color(1.0, 1.0, 1.0, 0.65), CandyTheme.COCOA_SOFT, 1, 4, 1), idle_r)
			draw_string(font, Vector2(idle_r.position.x, idle_r.position.y + 14.0), "点播", HORIZONTAL_ALIGNMENT_CENTER, idle_r.size.x, 11, CandyTheme.COCOA_SOFT)


func _get_audio() -> Node:
	return CandyDraw.get_singleton("AudioManager")


func _ready() -> void:
	theme = CandyTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	var am: Node = _get_audio()
	if am != null and am.has_signal("audio_settings_changed"):
		var cb: Callable = Callable(self, "refresh_view")
		if not am.is_connected("audio_settings_changed", cb):
			am.connect("audio_settings_changed", cb)
	refresh_view()


func _build_ui() -> void:
	# Soft cozy clickable dim scrim
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.24, 0.16, 0.12, 0.48)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb: InputEventMouseButton = ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_emit_close()
	)
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var modal: PanelContainer = PanelContainer.new()
	modal.custom_minimum_size = Vector2(632.0, 0.0)
	modal.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 16, 14))
	center.add_child(modal)

	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	modal.add_child(root_vb)

	# --- Cozy Mint Header ---
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT, CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 10)
	header.add_child(hhb)

	hhb.add_child(_AudioGlyph.new("header_disc", CandyTheme.PINK_BRIGHT, Vector2(36.0, 36.0)))

	var title_vb: VBoxContainer = VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 1)
	hhb.add_child(title_vb)
	title_vb.add_child(CandyTheme.make_label("治愈音效台 · 糖果点唱机", 19, CandyTheme.COCOA_DARK))
	_lbl_now_playing = CandyTheme.make_label("正在播放：♪ 晨光砂糖屋", 12, CandyTheme.COCOA_SOFT)
	title_vb.add_child(_lbl_now_playing)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(38.0, 34.0)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 16)
	btn_close.pressed.connect(_emit_close)
	hhb.add_child(btn_close)

	# --- Section 1: 5-Channel ASMR Mixer ---
	var mixer_card: PanelContainer = PanelContainer.new()
	mixer_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 18, 2, 14, 12))
	root_vb.add_child(mixer_card)

	var mvb: VBoxContainer = VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 8)
	mixer_card.add_child(mvb)

	var m_hdr: HBoxContainer = HBoxContainer.new()
	mvb.add_child(m_hdr)
	var m_title: Label = CandyTheme.make_label("5 通道独立 ASMR 调音台", 15, CandyTheme.COCOA_DARK)
	m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_hdr.add_child(m_title)
	m_hdr.add_child(CandyTheme.make_label("拖动实时调节每层音景", 11, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_RIGHT))

	for row_v in CHANNEL_ROWS:
		var row: Dictionary = row_v as Dictionary
		var ch_id: String = str(row["id"])
		var ch_label: String = str(row["label"])
		var ch_col: Color = row["color"] as Color

		var rhb: HBoxContainer = HBoxContainer.new()
		rhb.add_theme_constant_override("separation", 8)
		mvb.add_child(rhb)

		rhb.add_child(_AudioGlyph.new(str(row["icon"]), ch_col, Vector2(28.0, 28.0)))

		var lbl: Label = CandyTheme.make_label(ch_label, 13, CandyTheme.COCOA_DARK)
		lbl.custom_minimum_size = Vector2(168.0, 0.0)
		rhb.add_child(lbl)

		var slider: HSlider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = 0.80
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(180.0, 26.0)
		slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_pastel_slider(slider, ch_col)
		var captured_id: String = ch_id
		slider.value_changed.connect(func(v: float) -> void:
			_on_slider_changed(captured_id, v)
		)
		rhb.add_child(slider)
		_sliders_by_channel[ch_id] = slider

		var pct_lbl: Label = CandyTheme.make_label("80%", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
		pct_lbl.custom_minimum_size = Vector2(44.0, 0.0)
		rhb.add_child(pct_lbl)
		_pct_labels_by_channel[ch_id] = pct_lbl

	# Quick Mute & Chime Preview Bar
	var action_hb: HBoxContainer = HBoxContainer.new()
	action_hb.add_theme_constant_override("separation", 10)
	mvb.add_child(action_hb)

	var mute_wrap: HBoxContainer = HBoxContainer.new()
	mute_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mute_wrap.add_theme_constant_override("separation", 8)
	action_hb.add_child(mute_wrap)

	_mute_glyph = _AudioGlyph.new("speaker", CandyTheme.STAR_YELLOW, Vector2(30.0, 30.0))
	mute_wrap.add_child(_mute_glyph)

	_btn_mute = Button.new()
	_btn_mute.text = "一键静音"
	_btn_mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_mute.custom_minimum_size = Vector2(0.0, 40.0)
	CandyTheme.style_button(_btn_mute, CandyTheme.STAR_YELLOW, CandyTheme.COCOA_DARK, 14, 3, 14)
	_btn_mute.pressed.connect(_on_toggle_mute_pressed)
	mute_wrap.add_child(_btn_mute)

	var btn_chime: Button = Button.new()
	btn_chime.text = "试听风铃音"
	btn_chime.custom_minimum_size = Vector2(138.0, 40.0)
	CandyTheme.style_button(btn_chime, CandyTheme.SKY, CandyTheme.COCOA_DARK, 14, 3, 14)
	btn_chime.pressed.connect(func() -> void:
		var am: Node = _get_audio()
		if am != null and am.has_method("play_chime_pitch"):
			am.call("play_chime_pitch", _preview_step)
			_preview_step = (_preview_step + 1) % 8
	)
	action_hb.add_child(btn_chime)

	# --- Section 2: Candy Jukebox Track Picker ---
	var jb_card: PanelContainer = PanelContainer.new()
	jb_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 3, 18, 2, 14, 12))
	root_vb.add_child(jb_card)

	var jvb: VBoxContainer = VBoxContainer.new()
	jvb.add_theme_constant_override("separation", 8)
	jb_card.add_child(jvb)

	var j_hdr: HBoxContainer = HBoxContainer.new()
	j_hdr.add_theme_constant_override("separation", 8)
	jvb.add_child(j_hdr)

	var j_title: Label = CandyTheme.make_label("糖果点唱机 · 氛围曲库", 15, CandyTheme.COCOA_DARK)
	j_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	j_hdr.add_child(j_title)

	_chk_auto_sync = CheckBox.new()
	_chk_auto_sync.text = "随昼夜四季自动换曲"
	_chk_auto_sync.button_pressed = true
	_chk_auto_sync.add_theme_font_size_override("font_size", 13)
	_chk_auto_sync.add_theme_color_override("font_color", CandyTheme.COCOA_DARK)
	_chk_auto_sync.add_theme_color_override("font_hover_color", CandyTheme.COCOA_DARK)
	_chk_auto_sync.add_theme_color_override("font_pressed_color", CandyTheme.COCOA_DARK)
	_chk_auto_sync.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_chk_auto_sync.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chk_auto_sync.toggled.connect(_on_auto_sync_toggled)
	j_hdr.add_child(_chk_auto_sync)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	jvb.add_child(grid)

	var am_tracks: Node = _get_audio()
	var tracks: Array = []
	if am_tracks != null and am_tracks.has_method("get_jukebox_tracks"):
		tracks = am_tracks.call("get_jukebox_tracks") as Array
	for tr_v in tracks:
		if not (tr_v is Dictionary):
			continue
		var tr_d: Dictionary = tr_v as Dictionary
		var tid: String = str(tr_d.get("id", ""))
		var pill: _JukeboxTrackPill = _JukeboxTrackPill.new(tr_d)
		var captured_tid: String = tid
		pill.pressed.connect(func() -> void:
			_on_track_selected(captured_tid)
		)
		grid.add_child(pill)
		_track_cards_by_id[tid] = pill


func _style_pastel_slider(slider: HSlider, fill_col: Color) -> void:
	var track_bg: StyleBoxFlat = CandyTheme.make_panel_style(CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2, 8, 0, 4, 5)
	var fill_sb: StyleBoxFlat = CandyTheme.make_panel_style(fill_col, CandyTheme.COCOA, 2, 8, 0, 4, 5)
	var fill_hi: StyleBoxFlat = CandyTheme.make_panel_style(fill_col.lightened(0.08), CandyTheme.COCOA_DARK, 2, 8, 0, 4, 5)
	slider.add_theme_stylebox_override("slider", track_bg)
	slider.add_theme_stylebox_override("grabber_area", fill_sb)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


func refresh_view() -> void:
	var am: Node = _get_audio()
	if am == null:
		return
	_syncing_ui = true

	for ch_id_v in _sliders_by_channel.keys():
		var ch_id: String = str(ch_id_v)
		var vol: float = float(am.call("get_channel_volume", ch_id)) if am.has_method("get_channel_volume") else 0.80
		var sl: HSlider = _sliders_by_channel[ch_id] as HSlider
		if sl != null:
			sl.value = vol
		var pl: Label = _pct_labels_by_channel.get(ch_id, null) as Label
		if pl != null:
			pl.text = "%d%%" % int(round(vol * 100.0))

	var is_m: bool = bool(am.call("is_muted")) if am.has_method("is_muted") else false
	if _mute_glyph != null:
		_mute_glyph.set_muted_state(is_m)
	if _btn_mute != null:
		_btn_mute.text = "恢复全部声音" if is_m else "一键静音"
		CandyTheme.style_button(_btn_mute, CandyTheme.MINT if is_m else CandyTheme.PINK, CandyTheme.COCOA_DARK, 14, 3, 14)

	var auto_sync: bool = bool(am.get("jukebox_auto_sync"))
	if _chk_auto_sync != null:
		_chk_auto_sync.button_pressed = auto_sync

	var cur_track: String = str(am.get("active_bgm_track_id"))
	var cur_name: String = cur_track
	for tid_v in _track_cards_by_id.keys():
		var tid: String = str(tid_v)
		var card: _JukeboxTrackPill = _track_cards_by_id[tid] as _JukeboxTrackPill
		if card != null:
			var active: bool = (tid == cur_track)
			card.set_playing_state(active)
			if active:
				cur_name = card.track_name

	if _lbl_now_playing != null:
		if is_m:
			_lbl_now_playing.text = "当前已静音 · 点击下方按钮即可恢复"
		else:
			var mode_str: String = "自动跟随昼夜四季" if auto_sync else "手动单曲循环"
			_lbl_now_playing.text = "正在播放：♪ %s  ·  %s" % [cur_name, mode_str]

	_syncing_ui = false


func _on_slider_changed(channel_id: String, val: float) -> void:
	var pl: Label = _pct_labels_by_channel.get(channel_id, null) as Label
	if pl != null:
		pl.text = "%d%%" % int(round(val * 100.0))
	var am: Node = _get_audio()
	if _syncing_ui or am == null:
		return
	if am.has_method("set_channel_volume"):
		am.call("set_channel_volume", channel_id, val)


func _on_toggle_mute_pressed() -> void:
	var am: Node = _get_audio()
	if am == null:
		return
	if am.has_method("toggle_mute"):
		am.call("toggle_mute")
	if not bool(am.call("is_muted")):
		am.call("play_sfx", "click")
	refresh_view()


func _on_auto_sync_toggled(enabled: bool) -> void:
	var am: Node = _get_audio()
	if _syncing_ui or am == null:
		return
	am.call("play_sfx", "click")
	if am.has_method("set_jukebox_auto_sync"):
		am.call("set_jukebox_auto_sync", enabled)
	refresh_view()


func _on_track_selected(track_id: String) -> void:
	var am: Node = _get_audio()
	if am == null:
		return
	am.call("play_sfx", "click")
	if am.has_method("select_bgm_track"):
		am.call("select_bgm_track", track_id)
	refresh_view()


func _emit_close() -> void:
	var am: Node = _get_audio()
	if am != null and am.has_method("play_sfx"):
		am.call("play_sfx", "pop_close")
	close_requested.emit()
