extends PanelContainer

## Bunny Roster Panel — view all bunnies, inline rename, primary ★ & secondary skills,
## Tactile Candy Fish & Treat Feeding Strip (+❤ floating hearts), Heart Milestone Badges
## (♡5 Pet Slot 2 & ♡7 Accessory Slot 2), 2 Mini-Pet Friend Slots with Picker Popup,
## Room / Photo / Starlight Observatory (星光洗练) / Interactive Bunny Play (互动逗兔)!

signal close_requested()
signal open_divination_requested(bunny_uid: String)
signal open_play_requested(bunny_uid: String)
signal navigate_requested(nav_key: String)

var lbl_header_count: Label
var lbl_resources: Label
var list_vbox: VBoxContainer
var _editing_uid: String = ""
var _dirty: bool = false
var _heart_fx_layer: _FloatingHeartFxLayer = null
var _pet_picker_overlay: Control = null


# ==============================================================================
# Custom Hand-Drawn Vector Art Controls (Zero ugly OS emojis!)
# ==============================================================================
class BunnyMiniPortrait extends Control:
	var fur_col: Color = Color("#FFF7EE")
	var ear_col: Color = CandyTheme.PINK_BRIGHT
	var blush_col: Color = Color("#F9A6C0")
	var ear_style: String = "upright"
	var breed_id: String = ""
	var rarity: String = "common"
	var _t: float = 0.0

	func _init(b_id: String, pal: Dictionary, rar: String) -> void:
		breed_id = b_id
		fur_col = pal.get("fur", Color("#FFF7EE")) as Color
		ear_col = pal.get("ear", CandyTheme.PINK_BRIGHT) as Color
		blush_col = pal.get("blush", Color("#F9A6C0")) as Color
		ear_style = str(pal.get("pattern", "upright"))
		rarity = rar
		custom_minimum_size = Vector2(92.0, 98.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * TAU

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var r_col: Color = CandyTheme.get_rarity_color(rarity)
		var r_border: Color = CandyTheme.get_rarity_border(rarity)
		var bg: StyleBoxFlat = CandyTheme.make_panel_style(r_col.lerp(CandyTheme.CREAM, 0.45), r_border, 3, 18, 0, 0, 0)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))

		var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/bunnies/%s.png" % breed_id)
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(6.0, 6.0), size - Vector2(12.0, 22.0)), false)
		else:
			CandyTheme.draw_cute_bunny(self, Vector2(size.x * 0.5, size.y * 0.54), 0.72, fur_col, ear_col, blush_col, "happy", Color.TRANSPARENT, _t, true, ear_style)

		var tag_rect: Rect2 = Rect2(Vector2(10.0, size.y - 22.0), Vector2(size.x - 20.0, 19.0))
		draw_style_box(CandyTheme.make_pill_style(r_col, r_border, 2, 0, 0), tag_rect)
		draw_string(CandyTheme.get_font(), Vector2(tag_rect.position.x, tag_rect.position.y + 14.0), _short_rarity(rarity), HORIZONTAL_ALIGNMENT_CENTER, tag_rect.size.x, 11, CandyTheme.COCOA_DARK)

	func _short_rarity(r: String) -> String:
		match r.to_lower():
			"legendary", "ur": return "UR 传说"
			"epic", "ssr": return "SSR"
			"rare", "sr": return "SR"
			"uncommon", "r": return "R"
			_: return "N"


class _CandyFishIcon extends Control:
	var body_col: Color = Color("#BFE8F5")
	var accent_col: Color = Color("#FFF9F0")

	func _init(p_body: Color, p_accent: Color, px: float = 24.0) -> void:
		body_col = p_body
		accent_col = p_accent
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = minf(size.x, size.y) * 0.42
		var tail: PackedVector2Array = PackedVector2Array([
			c + Vector2(s * 0.55, 0.0),
			c + Vector2(s * 1.15, -s * 0.55),
			c + Vector2(s * 1.05, s * 0.55),
		])
		draw_colored_polygon(tail, accent_col)
		var tc: PackedVector2Array = PackedVector2Array(tail)
		tc.append(tail[0])
		draw_polyline(tc, CandyTheme.COCOA, 1.5, true)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(-s * 0.15, 0.0), s * 0.82, s * 0.55, 0.0, body_col, CandyTheme.COCOA, 1.6)
		draw_circle(c + Vector2(-s * 0.55, -s * 0.10), maxf(1.2, s * 0.15), CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(-s * 0.20, -s * 0.22), maxf(1.0, s * 0.12), Color(1.0, 1.0, 1.0, 0.75))


class _PetMiniIcon extends Control:
	var art_rel: String = ""
	var body_col: Color = CandyTheme.STAR_YELLOW
	var accent_col: Color = CandyTheme.PINK
	var motion_kind: String = "ground"
	var locked_mode: bool = false
	var empty_mode: bool = false

	func _init(p_def: Dictionary, p_locked: bool = false, p_empty: bool = false, px: float = 42.0) -> void:
		locked_mode = p_locked
		empty_mode = p_empty
		if not p_def.is_empty():
			art_rel = str(p_def.get("art_path", ""))
			body_col = CandyTheme.parse_color(p_def.get("color_hex", "#FFF4CC"), CandyTheme.STAR_YELLOW)
			accent_col = CandyTheme.parse_color(p_def.get("accent_hex", "#F9B8CE"), CandyTheme.PINK)
			motion_kind = str(p_def.get("motion", "ground"))
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		var bg: Color = CandyTheme.CREAM_DEEP if locked_mode else (CandyTheme.CREAM_ALT if empty_mode else body_col.lerp(CandyTheme.CREAM, 0.35))
		draw_style_box(CandyTheme.make_panel_style(bg, CandyTheme.COCOA_SOFT if (locked_mode or empty_mode) else CandyTheme.COCOA, 2, 12, 0, 0, 0), r)

		var c: Vector2 = size * 0.5
		if locked_mode:
			# Hand-drawn cute mini padlock (zero OS emojis!)
			draw_arc(c + Vector2(0.0, -4.0), 6.0, PI, TAU, 10, CandyTheme.COCOA_SOFT, 2.2, true)
			draw_style_box(CandyTheme.make_panel_style(CandyTheme.CARAMEL.lerp(CandyTheme.CREAM, 0.3), CandyTheme.COCOA, 2, 4, 0, 0, 0), Rect2(c + Vector2(-8.0, -3.0), Vector2(16.0, 13.0)))
			draw_circle(c + Vector2(0.0, 3.0), 2.0, CandyTheme.COCOA_DARK)
			return
		if empty_mode:
			draw_line(c + Vector2(-7.0, 0.0), c + Vector2(7.0, 0.0), CandyTheme.COCOA_SOFT, 2.4, true)
			draw_line(c + Vector2(0.0, -7.0), c + Vector2(0.0, 7.0), CandyTheme.COCOA_SOFT, 2.4, true)
			return

		if not art_rel.is_empty():
			var tex: Texture2D = CandyTheme.load_art_texture("res://assets/art/" + art_rel)
			if tex != null:
				draw_texture_rect(tex, Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0)), false)
				return

		# Charming procedural mini-pet companion illustration
		if motion_kind == "air":
			CandyTheme.draw_ellipse_filled(self, c + Vector2(-10.0, -2.0), 6.0, 4.0, -0.35, accent_col, CandyTheme.COCOA, 1.4)
			CandyTheme.draw_ellipse_filled(self, c + Vector2(10.0, -2.0), 6.0, 4.0, 0.35, accent_col, CandyTheme.COCOA, 1.4)
		else:
			CandyTheme.draw_outlined_circle(self, c + Vector2(-7.5, -8.5), 4.2, body_col, CandyTheme.COCOA, 1.5)
			CandyTheme.draw_outlined_circle(self, c + Vector2(7.5, -8.5), 4.2, body_col, CandyTheme.COCOA, 1.5)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 2.0), 11.5, 9.5, 0.0, body_col, CandyTheme.COCOA, 1.8)
		draw_circle(c + Vector2(-4.0, 0.5), 1.6, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(4.0, 0.5), 1.6, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(0.0, 3.0), 1.5, accent_col)


class _FloatingHeartFxLayer extends Control:
	var _fx: Array = [] # [{pos, text, col, age, max_age, is_heart}]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		z_index = 20

	func spawn_heart_burst(global_origin: Vector2, label_txt: String, is_heart: bool = true) -> void:
		var local_p: Vector2 = global_origin - global_position
		for i in range(4):
			_fx.append({
				"pos": local_p + Vector2(randf_range(-20.0, 20.0), randf_range(-8.0, 8.0)),
				"text": label_txt if i == 0 else "",
				"col": CandyTheme.PINK_DEEP if is_heart else CandyTheme.STAR_GOLD,
				"age": 0.0,
				"max_age": 0.85 + float(i) * 0.06,
				"is_heart": is_heart,
			})
		queue_redraw()

	func _process(delta: float) -> void:
		if _fx.is_empty():
			return
		for i in range(_fx.size() - 1, -1, -1):
			var f: Dictionary = _fx[i] as Dictionary
			f["age"] = float(f["age"]) + delta
			if float(f["age"]) >= float(f["max_age"]):
				_fx.remove_at(i)
		queue_redraw()

	func _draw() -> void:
		if _fx.is_empty():
			return
		var font: Font = CandyTheme.get_font()
		for f_v in _fx:
			var f: Dictionary = f_v as Dictionary
			var p: float = clampf(float(f["age"]) / maxf(0.01, float(f["max_age"])), 0.0, 1.0)
			var a: float = 1.0 if p < 0.6 else clampf(1.0 - (p - 0.6) / 0.4, 0.0, 1.0)
			var pos: Vector2 = (f["pos"] as Vector2) + Vector2(sin(p * 6.0) * 6.0, -56.0 * pow(p, 0.72))
			var col: Color = f["col"] as Color
			col.a = a
			var stroke: Color = Color(CandyTheme.COCOA.r, CandyTheme.COCOA.g, CandyTheme.COCOA.b, a)
			if bool(f["is_heart"]):
				CandyTheme.draw_heart_shape(self, pos, 9.0, col, stroke, 1.4)
			else:
				CandyTheme.draw_star_shape(self, pos, 9.0, 4.2, 5, col, stroke, 1.4)
			var txt: String = str(f["text"])
			if not txt.is_empty():
				var pr: Rect2 = Rect2(Vector2(pos.x - 42.0, pos.y - 26.0), Vector2(84.0, 20.0))
				draw_style_box(CandyTheme.make_pill_style(Color(1.0, 0.97, 0.92, a * 0.95), stroke, 1, 0, 0), pr)
				draw_string(font, Vector2(pr.position.x, pr.position.y + 14.5), txt, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 12, Color(CandyTheme.COCOA_DARK.r, CandyTheme.COCOA_DARK.g, CandyTheme.COCOA_DARK.b, a))


# ==============================================================================
# Lifecycle
# ==============================================================================
func _ready() -> void:
	theme = CandyTheme.get_theme()
	add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 26, 8, 12, 12))
	_build_ui()
	_wire_signals()
	refresh_view()


func _build_ui() -> void:
	var root_vb: VBoxContainer = VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	add_child(root_vb)

	# Header
	var header: PanelContainer = PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb: HBoxContainer = HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	lbl_header_count = CandyTheme.make_label("★ 糖果兔兔名册", 20, CandyTheme.COCOA_DARK)
	lbl_header_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hhb.add_child(lbl_header_count)

	var btn_close: Button = Button.new()
	btn_close.text = "✕"
	btn_close.custom_minimum_size = Vector2(42.0, 36.0)
	CandyTheme.style_button(btn_close, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 3, 18)
	btn_close.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		close_requested.emit()
	)
	hhb.add_child(btn_close)

	# Resource strip
	var res_panel: PanelContainer = PanelContainer.new()
	res_panel.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 12, 6))
	root_vb.add_child(res_panel)
	lbl_resources = CandyTheme.make_label("♡ 甜蜜值: 0   ★ 星星糖: 0   ✦ 占卜券: 0   ✿ 糖果鱼: 0", 13, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	res_panel.add_child(lbl_resources)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	list_vbox = VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(list_vbox)

	# Floating +❤ hearts overlay
	_heart_fx_layer = _FloatingHeartFxLayer.new()
	add_child(_heart_fx_layer)


func _wire_signals() -> void:
	SignalBus.bunny_spawned.connect(func(_u: String) -> void: _schedule_refresh())
	SignalBus.bunny_updated.connect(func(_u: String) -> void: _schedule_refresh())
	SignalBus.pet_updated.connect(func(_u: String) -> void: _schedule_refresh())
	SignalBus.aquarium_updated.connect(func() -> void: _schedule_refresh())
	SignalBus.game_loaded.connect(func() -> void: _schedule_refresh())
	SignalBus.currency_changed.connect(func(_c: String) -> void:
		if visible:
			_update_resource_strip()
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


func open_with_context(_subtab: int = 0, _ctx: String = "") -> void:
	_editing_uid = ""
	if _pet_picker_overlay != null and is_instance_valid(_pet_picker_overlay):
		_pet_picker_overlay.queue_free()
	refresh_view()


func _get_total_fish_count() -> int:
	if GameManager == null or not (GameManager.fish_inventory is Dictionary):
		return 0
	var total: int = 0
	for k in GameManager.fish_inventory.keys():
		total += maxi(0, int(GameManager.fish_inventory[k]))
	return total


func _update_resource_strip() -> void:
	if EconomyManager == null:
		return
	var sweet_str: String = CandyTheme.format_big(EconomyManager.sweetness_bn) if EconomyManager.get("sweetness_bn") != null else CandyTheme.format_big(int(EconomyManager.currencies.get("sweetness", 0)))
	var star: int = int(EconomyManager.currencies.get("star_candy", 0))
	var div_t: int = int(EconomyManager.currencies.get("divination_ticket", 0))
	var fish_cnt: int = _get_total_fish_count()
	lbl_resources.text = "♡ 甜蜜值: %s   ★ 星星糖: %d   ✦ 占卜券: %d   ✿ 糖果鱼: %d" % [sweet_str, star, div_t, fish_cnt]


func refresh_view() -> void:
	_update_resource_strip()
	for c in list_vbox.get_children():
		c.queue_free()
	if GameManager == null or DataRegistry == null:
		return

	var uids: Array = GameManager.bunnies.keys()
	lbl_header_count.text = "★ 糖果兔兔名册（%d 只）" % uids.size()

	if uids.is_empty():
		var empty_lbl: Label = CandyTheme.make_label("还没有小兔兔呢！去建造一座糖果站点迎接第一只小兔吧～", 16, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list_vbox.add_child(empty_lbl)
		return

	for uid in uids:
		var b: Dictionary = GameManager.bunnies[uid] as Dictionary
		_add_bunny_card(str(uid), b)


func _add_bunny_card(uid: String, b: Dictionary) -> void:
	var bname: String = str(b.get("name", "小糖兔"))
	var breed_id: String = str(b.get("breed_id", ""))
	var rarity: String = str(b.get("rarity", "common"))
	var breed_def: Dictionary = DataRegistry.get_breed_def(breed_id)
	var breed_cn: String = str(breed_def.get("name", breed_id if not breed_id.is_empty() else "垂耳奶油兔"))
	var pal: Dictionary = CandyTheme.get_breed_palette(breed_def)

	var assigned_st_uid: String = str(b.get("assigned_station_uid", ""))
	var assigned_st_id: String = ""
	var assigned_st_name: String = "自由漫步中"
	if not assigned_st_uid.is_empty() and GameManager.stations.has(assigned_st_uid):
		var st: Dictionary = GameManager.stations[assigned_st_uid] as Dictionary
		assigned_st_id = str(st.get("station_id", ""))
		var sdef: Dictionary = DataRegistry.get_station_def(assigned_st_id)
		assigned_st_name = "%s (%dF)" % [str(sdef.get("name", assigned_st_id)), int(st.get("floor_index", 1))]

	var skill_st_id: String = str(b.get("primary_skill_station_id", ""))
	var skill_st_def: Dictionary = DataRegistry.get_station_def(skill_st_id)
	var skill_st_name: String = str(skill_st_def.get("name", skill_st_id if not skill_st_id.is_empty() else "通用熬糖"))
	var stars: int = clampi(int(b.get("primary_stars", 1)), 1, 5)
	var is_matched: bool = (not skill_st_id.is_empty()) and (skill_st_id == assigned_st_id)

	# Accurate heart progress display against heart_points_array ([0, 20, 50, 100, ...])
	var heart_lvl: int = int(b.get("heart_level", 1))
	var heart_xp: float = float(b.get("heart_xp", 0.0))
	var heart_arr: Variant = DataRegistry.bunnies_data.get("heart_points_array", [0, 20, 50, 100, 200, 500, 1000, 2000, 4000, 8000])
	var cur_floor_xp: float = 0.0
	var next_xp: float = 20.0
	var is_max_heart: bool = false
	if heart_arr is Array and not (heart_arr as Array).is_empty():
		var arr: Array = heart_arr as Array
		cur_floor_xp = float(arr[clampi(heart_lvl - 1, 0, arr.size() - 1)])
		if heart_lvl >= arr.size():
			is_max_heart = true
			next_xp = maxf(1.0, float(arr[arr.size() - 1]))
		else:
			next_xp = maxf(1.0, float(arr[heart_lvl]))

	var pet_slot2_req: int = int(DataRegistry.pets_config.get("heart_unlock_pet_slot_2", 5))
	var acc_slot2_req: int = int(DataRegistry.pets_config.get("heart_unlock_acc_slot_2", 7))

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.WHITE, CandyTheme.COCOA, 3, 20, 3, 12, 10))
	list_vbox.add_child(card)

	var main_vb: VBoxContainer = VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 8)
	card.add_child(main_vb)

	# ==========================================================================
	# Row 1: Portrait + Name/Rename + Primary & Secondary Skills
	# ==========================================================================
	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	main_vb.add_child(top_hb)

	top_hb.add_child(BunnyMiniPortrait.new(breed_id, pal, rarity))

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 5)
	top_hb.add_child(info_vb)

	var name_hb: HBoxContainer = HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 6)
	info_vb.add_child(name_hb)

	if _editing_uid == uid:
		var le: LineEdit = LineEdit.new()
		le.text = bname
		le.max_length = 12
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_hb.add_child(le)

		var btn_ok: Button = Button.new()
		btn_ok.text = "✓ 保存"
		CandyTheme.style_pill_button(btn_ok, CandyTheme.MINT, true, 13)
		btn_ok.pressed.connect(func() -> void:
			var clean: String = le.text.strip_edges()
			if not clean.is_empty():
				GameManager.rename_bunny(uid, clean)
				CandyTheme.play_sfx("pop")
			_editing_uid = ""
			refresh_view()
		)
		name_hb.add_child(btn_ok)
		le.call_deferred("grab_focus")
	else:
		name_hb.add_child(CandyTheme.make_label(bname, 19, CandyTheme.COCOA_DARK))
		var btn_edit: Button = Button.new()
		btn_edit.text = "改名"
		CandyTheme.style_pill_button(btn_edit, CandyTheme.CREAM_ALT, false, 12)
		btn_edit.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			_editing_uid = uid
			refresh_view()
		)
		name_hb.add_child(btn_edit)

	info_vb.add_child(CandyTheme.make_label("品种：%s  ·  工位：%s" % [breed_cn, assigned_st_name], 13, CandyTheme.COCOA_SOFT))

	var star_str: String = "★".repeat(stars) + "☆".repeat(5 - stars)
	var skill_pill: PanelContainer = PanelContainer.new()
	var skill_bg: Color = CandyTheme.GREEN_SOFT if is_matched else CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.4)
	var skill_border: Color = CandyTheme.GREEN_MATCH if is_matched else CandyTheme.COCOA
	skill_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(skill_bg, skill_border, 2, 10, 4))
	info_vb.add_child(skill_pill)

	var match_tag: String = "  ✓ 契合生效!" if is_matched else ""
	skill_pill.add_child(CandyTheme.make_label("主技能：%s %s%s" % [skill_st_name, star_str, match_tag], 13, CandyTheme.COCOA_DARK))

	var sec_skills: Variant = b.get("secondary_skills", [])
	if sec_skills is Array and not (sec_skills as Array).is_empty():
		var sec_hb: HBoxContainer = HBoxContainer.new()
		sec_hb.add_theme_constant_override("separation", 5)
		info_vb.add_child(sec_hb)
		for sk in (sec_skills as Array):
			var sk_txt: String = str((sk as Dictionary).get("name", (sk as Dictionary).get("id", "副技能"))) if sk is Dictionary else str(sk)
			var sp: PanelContainer = PanelContainer.new()
			sp.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.35), CandyTheme.LAVENDER_DEEP, 2, 8, 2))
			sp.add_child(CandyTheme.make_label("✦ %s" % sk_txt, 11, CandyTheme.COCOA_DARK))
			sec_hb.add_child(sp)

	# ==========================================================================
	# Row 2: Heart Progress + Milestone Badges (❤5 第2宠物位 & ❤7 第2配饰位)
	# ==========================================================================
	var heart_panel: PanelContainer = PanelContainer.new()
	heart_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PINK.lerp(CandyTheme.CREAM, 0.65), CandyTheme.COCOA, 2, 14, 0, 10, 7))
	main_vb.add_child(heart_panel)

	var heart_vb: VBoxContainer = VBoxContainer.new()
	heart_vb.add_theme_constant_override("separation", 5)
	heart_panel.add_child(heart_vb)

	var heart_top: HBoxContainer = HBoxContainer.new()
	heart_top.add_theme_constant_override("separation", 8)
	heart_vb.add_child(heart_top)

	var prog_txt: String = ("❤ 亲密度 Lv.%d  (已满级 MAX)" % heart_lvl) if is_max_heart else ("❤ 亲密度 Lv.%d  (%d / %d)" % [heart_lvl, int(heart_xp), int(next_xp)])
	var lbl_heart: Label = CandyTheme.make_label(prog_txt, 13, CandyTheme.COCOA_DARK)
	lbl_heart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heart_top.add_child(lbl_heart)

	var pb: ProgressBar = ProgressBar.new()
	pb.min_value = cur_floor_xp if not is_max_heart else 0.0
	pb.max_value = next_xp
	pb.value = next_xp if is_max_heart else clampf(heart_xp, cur_floor_xp, next_xp)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0.0, 13.0)
	heart_vb.add_child(pb)

	# Heart Milestone Badges Row
	var ms_hb: HBoxContainer = HBoxContainer.new()
	ms_hb.add_theme_constant_override("separation", 6)
	heart_vb.add_child(ms_hb)

	var pet_slot2_open: bool = heart_lvl >= pet_slot2_req
	var acc_slot2_open: bool = heart_lvl >= acc_slot2_req
	ms_hb.add_child(_make_milestone_badge("❤%d 解锁第2宠物位" % pet_slot2_req, pet_slot2_open, CandyTheme.MINT))
	ms_hb.add_child(_make_milestone_badge("❤%d 解锁第2配饰位" % acc_slot2_req, acc_slot2_open, CandyTheme.PEACH))

	# ==========================================================================
	# Row 3: Tactile Candy Fish & Treat Feeding Strip
	# ==========================================================================
	var feed_panel: PanelContainer = PanelContainer.new()
	feed_panel.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 14, 0, 8, 7))
	main_vb.add_child(feed_panel)

	var feed_vb: VBoxContainer = VBoxContainer.new()
	feed_vb.add_theme_constant_override("separation", 6)
	feed_panel.add_child(feed_vb)

	var treat_hb: HBoxContainer = HBoxContainer.new()
	treat_hb.add_theme_constant_override("separation", 6)
	feed_vb.add_child(treat_hb)

	var lbl_feed_hdr: Label = CandyTheme.make_label("♡ 投喂亲密度（点鱼即喂）", 12, CandyTheme.COCOA_SOFT)
	lbl_feed_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treat_hb.add_child(lbl_feed_hdr)

	var btn_candy: Button = Button.new()
	btn_candy.text = "喂糖果 (+❤)"
	CandyTheme.style_button(btn_candy, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 2, 12)
	btn_candy.pressed.connect(func() -> void:
		if GameManager.feed_bunny_candy(uid):
			CandyTheme.play_sfx("pop")
			if _heart_fx_layer != null:
				_heart_fx_layer.spawn_heart_burst(btn_candy.get_global_rect().get_center(), "+20 ❤", true)
			SignalBus.toast_message.emit("♡ %s 开心地吃下糖果，亲密度上升啦！" % bname)
			refresh_view()
		else:
			CandyTheme.play_sfx("error")
			SignalBus.toast_message.emit("♡ 甜蜜值不足，多多建造休息区收获甜蜜值吧～")
	)
	treat_hb.add_child(btn_candy)

	var btn_macaron: Button = Button.new()
	btn_macaron.text = "星空马卡龙 (+★)" if stars < 5 else "★ 已满五星"
	btn_macaron.disabled = (stars >= 5)
	CandyTheme.style_button(btn_macaron, CandyTheme.STAR_YELLOW if stars < 5 else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 12, 2, 12)
	btn_macaron.pressed.connect(func() -> void:
		if GameManager.feed_bunny_macaron(uid):
			CandyTheme.play_sfx("reward")
			if _heart_fx_layer != null:
				_heart_fx_layer.spawn_heart_burst(btn_macaron.get_global_rect().get_center(), "+1 ★", false)
			refresh_view()
		else:
			CandyTheme.play_sfx("error")
			SignalBus.toast_message.emit("★ 星星糖或糖晶不足以制作马卡龙～")
	)
	treat_hb.add_child(btn_macaron)

	# Caught Candy Fish Horizontal Strip
	var fish_entries: Array = _get_sorted_fish_inventory()
	if fish_entries.is_empty():
		var btn_go_pond: Button = Button.new()
		btn_go_pond.text = "✿ 鱼篓空空 · 前往锦鲤池钓糖果小鱼喂兔兔 (+大量❤) →"
		CandyTheme.style_pill_button(btn_go_pond, CandyTheme.SKY, false, 12)
		btn_go_pond.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			navigate_requested.emit("pond")
		)
		feed_vb.add_child(btn_go_pond)
	else:
		var fish_scroll: ScrollContainer = ScrollContainer.new()
		fish_scroll.custom_minimum_size = Vector2(0.0, 44.0)
		fish_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		feed_vb.add_child(fish_scroll)

		var fish_hb: HBoxContainer = HBoxContainer.new()
		fish_hb.add_theme_constant_override("separation", 6)
		fish_scroll.add_child(fish_hb)

		for fe_v in fish_entries:
			var fe: Dictionary = fe_v as Dictionary
			var fid: String = str(fe["id"])
			var fdef: Dictionary = fe["def"] as Dictionary
			var fcnt: int = int(fe["count"])
			var fname: String = str(fdef.get("name", fid))
			var fexp: int = int(fdef.get("heart_exp", 5))
			var fcol: Color = CandyTheme.parse_color(fdef.get("color_hex", "#BFE8F5"), CandyTheme.SKY)
			var facc: Color = CandyTheme.parse_color(fdef.get("accent_hex", "#FFF9F0"), CandyTheme.CREAM)

			var fbtn: Button = Button.new()
			fbtn.custom_minimum_size = Vector2(166.0, 38.0)
			fbtn.text = ""
			CandyTheme.style_button(fbtn, fcol.lerp(CandyTheme.CREAM, 0.52), CandyTheme.COCOA_DARK, 12, 2, 11)
			fbtn.tooltip_text = "点按喂给 %s：%s（+%d 亲密经验）" % [bname, fname, fexp]

			var f_inner: HBoxContainer = HBoxContainer.new()
			f_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			f_inner.add_theme_constant_override("separation", 5)
			f_inner.alignment = BoxContainer.ALIGNMENT_CENTER
			f_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fbtn.add_child(f_inner)

			f_inner.add_child(_CandyFishIcon.new(fcol, facc, 22.0))
			var flbl: Label = CandyTheme.make_label("%s ×%d (+%d♡)" % [fname, fcnt, fexp], 11, CandyTheme.COCOA_DARK)
			flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			f_inner.add_child(flbl)

			var cap_fid: String = fid
			var cap_fname: String = fname
			fbtn.pressed.connect(func() -> void:
				var res: Dictionary = GameManager.feed_fish_to_bunny(uid, cap_fid)
				if bool(res.get("ok", false)):
					var gained: int = int(res.get("xp_gained", fexp))
					if _heart_fx_layer != null:
						_heart_fx_layer.spawn_heart_burst(fbtn.get_global_rect().get_center(), "+%d ❤" % gained, true)
					var lvl_msg: String = " 亲密度升至 Lv.%d！" % int(res.get("heart_level", heart_lvl)) if bool(res.get("leveled_up", false)) else ""
					SignalBus.toast_message.emit("♡ %s 吃掉「%s」(+%d❤)！%s" % [bname, cap_fname, gained, lvl_msg])
					refresh_view()
			)
			fish_hb.add_child(fbtn)

	# ==========================================================================
	# Row 4: 2 Mini-Pet Friend Slots (Slot 0 open, Slot 1 unlocks at ❤5!)
	# ==========================================================================
	var pets_arr: Array = GameManager.get_bunny_pets(uid) if GameManager.has_method("get_bunny_pets") else ["", ""]
	var pets_hb: HBoxContainer = HBoxContainer.new()
	pets_hb.add_theme_constant_override("separation", 8)
	main_vb.add_child(pets_hb)

	for slot_idx in range(2):
		var slot_locked: bool = (slot_idx == 1) and (heart_lvl < pet_slot2_req)
		var equipped_pid: String = str(pets_arr[slot_idx]) if slot_idx < pets_arr.size() else ""
		var pdef: Dictionary = DataRegistry.get_pet_def(equipped_pid) if not equipped_pid.is_empty() else {}
		pets_hb.add_child(_make_pet_slot_button(uid, slot_idx, pdef, slot_locked, pet_slot2_req))

	# ==========================================================================
	# Row 5: Quick Action Buttons (兔房 · 拍照 · 星光洗练 · 互动逗兔)
	# ==========================================================================
	var act_hb: HBoxContainer = HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	main_vb.add_child(act_hb)

	var btn_room: Button = Button.new()
	btn_room.text = "进入兔房"
	btn_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_room, CandyTheme.PEACH, CandyTheme.COCOA_DARK, 14, 2, 13)
	btn_room.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		SignalBus.open_room_requested.emit(uid)
	)
	act_hb.add_child(btn_room)

	var btn_photo: Button = Button.new()
	btn_photo.text = "拍立得"
	btn_photo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_photo, CandyTheme.SKY, CandyTheme.COCOA_DARK, 14, 2, 13)
	btn_photo.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		SignalBus.open_photo_studio_requested.emit(uid)
	)
	act_hb.add_child(btn_photo)

	var btn_div: Button = Button.new()
	btn_div.text = "★ 星光洗练"
	btn_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_div, CandyTheme.LAVENDER, CandyTheme.COCOA_DARK, 14, 2, 13)
	btn_div.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		open_divination_requested.emit(uid)
	)
	act_hb.add_child(btn_div)

	var btn_play: Button = Button.new()
	btn_play.text = "♡ 互动逗兔"
	btn_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_play, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 14, 2, 13)
	btn_play.pressed.connect(func() -> void:
		CandyTheme.play_sfx("pop")
		if open_play_requested.get_connections().is_empty():
			SignalBus.bunny_play_ready.emit(uid)
		else:
			open_play_requested.emit(uid)
	)
	act_hb.add_child(btn_play)


func _make_milestone_badge(label_txt: String, unlocked: bool, accent: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg: Color = accent if unlocked else CandyTheme.CREAM_ALT
	var bd: Color = CandyTheme.GREEN_MATCH if unlocked else CandyTheme.COCOA_SOFT
	pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(bg, bd, 2 if unlocked else 1, 8, 2))
	var status_txt: String = ("%s ✓" % label_txt) if unlocked else ("%s (待解锁)" % label_txt)
	pill.add_child(CandyTheme.make_label(status_txt, 11, CandyTheme.COCOA_DARK if unlocked else CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER))
	return pill


func _get_sorted_fish_inventory() -> Array:
	var entries: Array = []
	if GameManager == null or DataRegistry == null or not (GameManager.fish_inventory is Dictionary):
		return entries
	for fid_v in GameManager.fish_inventory.keys():
		var fid: String = str(fid_v)
		var cnt: int = int(GameManager.fish_inventory[fid_v])
		if cnt <= 0:
			continue
		var fdef: Dictionary = DataRegistry.get_fish_def(fid)
		if fdef.is_empty():
			continue
		entries.append({"id": fid, "count": cnt, "def": fdef, "exp": int(fdef.get("heart_exp", 5))})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["exp"]) > int(b["exp"])
	)
	return entries


func _make_pet_slot_button(bunny_uid: String, slot_idx: int, pdef: Dictionary, locked: bool, req_heart: int) -> Button:
	var btn: Button = Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 56.0)
	btn.text = ""

	var has_pet: bool = (not locked) and (not pdef.is_empty())
	var bg: Color = CandyTheme.CREAM_DEEP if locked else (CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.35) if has_pet else CandyTheme.CREAM_ALT)
	CandyTheme.style_button(btn, bg, CandyTheme.COCOA_DARK, 14, 2, 12)

	var inner: HBoxContainer = HBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("separation", 8)
	inner.alignment = BoxContainer.ALIGNMENT_BEGIN
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(inner)

	var margin_l: Control = Control.new()
	margin_l.custom_minimum_size = Vector2(4.0, 0.0)
	margin_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(margin_l)

	var icon_cc: CenterContainer = CenterContainer.new()
	icon_cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(icon_cc)
	icon_cc.add_child(_PetMiniIcon.new(pdef, locked, not has_pet, 40.0))

	var txt_vb: VBoxContainer = VBoxContainer.new()
	txt_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	txt_vb.add_theme_constant_override("separation", 1)
	txt_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(txt_vb)

	if locked:
		var l1: Label = CandyTheme.make_label("宠物位 %d · 未解锁" % (slot_idx + 1), 12, CandyTheme.COCOA_SOFT)
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l1)
		var l2: Label = CandyTheme.make_label("亲密度达 ❤%d 解锁" % req_heart, 11, CandyTheme.COCOA_SOFT)
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l2)
	elif has_pet:
		var pname: String = str(pdef.get("name", "小伙伴"))
		var btype: String = str(pdef.get("passive_bonus_type", "candy_price"))
		var bval: int = int(round(float(pdef.get("passive_bonus_value", 0.04)) * 100.0))
		var bdesc: String = ("糖价 +%d%%" % bval) if btype != "sweetness_output" else ("甜蜜 +%d%%" % bval)
		var l1: Label = CandyTheme.make_label("✿ %s" % pname, 13, CandyTheme.COCOA_DARK)
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l1)
		var l2: Label = CandyTheme.make_label("宠物位%d · %s · 更换" % [slot_idx + 1, bdesc], 10, CandyTheme.COCOA_SOFT)
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l2)
	else:
		var l1: Label = CandyTheme.make_label("宠物位 %d · 空闲" % (slot_idx + 1), 12, CandyTheme.COCOA_DARK)
		l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l1)
		var l2: Label = CandyTheme.make_label("点此挑选迷你小伙伴 +", 11, CandyTheme.COCOA_SOFT)
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_vb.add_child(l2)

	btn.pressed.connect(func() -> void:
		if locked:
			CandyTheme.play_sfx("error")
			SignalBus.toast_message.emit("亲密度达到 ❤%d 即可解锁第 2 个小伙伴槽位（多喂糖果小鱼升级超快！）" % req_heart)
			return
		CandyTheme.play_sfx("click")
		_open_pet_picker_popup(bunny_uid, slot_idx)
	)
	return btn


# ==============================================================================
# Mini-Pet Companion Picker Popup (All 16 Collectible Mini-Pet Friends)
# ==============================================================================
func _open_pet_picker_popup(bunny_uid: String, slot_idx: int) -> void:
	if _pet_picker_overlay != null and is_instance_valid(_pet_picker_overlay):
		_pet_picker_overlay.queue_free()

	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.20, 0.14, 0.11, 0.56)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 15
	add_child(overlay)
	_pet_picker_overlay = overlay

	var card: PanelContainer = PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 18.0
	card.offset_right = -18.0
	card.offset_top = 34.0
	card.offset_bottom = -34.0
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 14, 14))
	overlay.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr_hb: HBoxContainer = HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 8)
	vb.add_child(hdr_hb)

	var bname: String = str((GameManager.bunnies.get(bunny_uid, {}) as Dictionary).get("name", "小兔"))
	var title_lbl: Label = CandyTheme.make_label("✿ 为 %s 挑选小伙伴（槽位 %d）" % [bname, slot_idx + 1], 17, CandyTheme.COCOA_DARK)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hb.add_child(title_lbl)

	var btn_x: Button = Button.new()
	btn_x.text = "✕"
	btn_x.custom_minimum_size = Vector2(38.0, 34.0)
	CandyTheme.style_button(btn_x, CandyTheme.PINK, CandyTheme.COCOA_DARK, 12, 2, 16)
	btn_x.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		overlay.queue_free()
	)
	hdr_hb.add_child(btn_x)

	var tip_lbl: Label = CandyTheme.make_label(
		"所有已拥有的迷你小伙伴都会永久叠加全塔被动加成，陪伴兔兔一起在楼层中蹦跳散步！",
		12, CandyTheme.COCOA_SOFT
	)
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(tip_lbl)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var pet_list_vb: VBoxContainer = VBoxContainer.new()
	pet_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pet_list_vb.add_theme_constant_override("separation", 8)
	scroll.add_child(pet_list_vb)

	var current_pets: Array = GameManager.get_bunny_pets(bunny_uid)
	var current_pid: String = str(current_pets[slot_idx]) if slot_idx < current_pets.size() else ""

	# Map which bunny currently holds each pet
	var holder_map: Dictionary = {}
	for buid in GameManager.bunnies.keys():
		var bp: Array = GameManager.get_bunny_pets(str(buid))
		for pid_s in bp:
			if not str(pid_s).is_empty():
				holder_map[str(pid_s)] = str((GameManager.bunnies[buid] as Dictionary).get("name", "小兔"))

	# Sort owned pets first
	var all_pets: Array = DataRegistry.get_all_pet_defs().duplicate()
	all_pets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var oa: bool = bool(GameManager.owned_pets.get(str(a.get("id", "")), false))
		var ob: bool = bool(GameManager.owned_pets.get(str(b.get("id", "")), false))
		if oa != ob:
			return oa
		return int(a.get("unlock_cost_stars", 80)) < int(b.get("unlock_cost_stars", 80))
	)

	for p_v in all_pets:
		if not (p_v is Dictionary):
			continue
		var pdef: Dictionary = p_v as Dictionary
		var pid: String = str(pdef.get("id", ""))
		var pname: String = str(pdef.get("name", pid))
		var rar: String = str(pdef.get("rarity", "common"))
		var motion_cn: String = "空中飞舞" if str(pdef.get("motion", "ground")) == "air" else "地面相伴"
		var btype: String = str(pdef.get("passive_bonus_type", "candy_price"))
		var bval: int = int(round(float(pdef.get("passive_bonus_value", 0.04)) * 100.0))
		var bonus_txt: String = ("全糖果价格 +%d%%" % bval) if btype != "sweetness_output" else ("休息甜蜜值 +%d%%" % bval)
		var is_owned: bool = bool(GameManager.owned_pets.get(pid, false))
		var is_equipped_here: bool = (pid == current_pid)
		var cost_stars: int = int(pdef.get("unlock_cost_stars", 80))

		var row_card: PanelContainer = PanelContainer.new()
		var rbg: Color = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.45) if is_equipped_here else (CandyTheme.WHITE if is_owned else CandyTheme.CREAM_ALT)
		row_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(rbg, CandyTheme.COCOA if is_owned else CandyTheme.COCOA_SOFT, 2, 16, 1, 10, 8))
		pet_list_vb.add_child(row_card)

		var rhb: HBoxContainer = HBoxContainer.new()
		rhb.add_theme_constant_override("separation", 10)
		row_card.add_child(rhb)

		rhb.add_child(_PetMiniIcon.new(pdef, false, false, 48.0))

		var mid: VBoxContainer = VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_theme_constant_override("separation", 2)
		rhb.add_child(mid)

		var holder_txt: String = (" · 陪伴:%s" % str(holder_map[pid])) if (holder_map.has(pid) and not is_equipped_here) else ""
		mid.add_child(CandyTheme.make_label("%s  [%s]" % [pname, CandyTheme.get_rarity_label(rar)], 14, CandyTheme.COCOA_DARK))
		mid.add_child(CandyTheme.make_label("%s · %s%s" % [bonus_txt, motion_cn, holder_txt], 11, CandyTheme.COCOA_SOFT))

		var act_btn: Button = Button.new()
		act_btn.custom_minimum_size = Vector2(114.0, 42.0)
		var cap_pid: String = pid
		if is_equipped_here:
			act_btn.text = "卸下"
			CandyTheme.style_button(act_btn, CandyTheme.PEACH, CandyTheme.COCOA_DARK, 13, 2, 13)
			act_btn.pressed.connect(func() -> void:
				GameManager.equip_pet(bunny_uid, slot_idx, "")
				overlay.queue_free()
				refresh_view()
			)
		elif is_owned:
			act_btn.text = "调来陪伴" if holder_map.has(pid) else "出战陪伴"
			CandyTheme.style_button(act_btn, CandyTheme.MINT, CandyTheme.COCOA_DARK, 13, 2, 13)
			act_btn.pressed.connect(func() -> void:
				if GameManager.equip_pet(bunny_uid, slot_idx, cap_pid):
					overlay.queue_free()
					refresh_view()
			)
		else:
			var can_unlock: bool = EconomyManager.can_afford_currency("star_candy", cost_stars)
			act_btn.text = "★ %d 解锁" % cost_stars
			CandyTheme.style_button(act_btn, CandyTheme.STAR_YELLOW if can_unlock else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 13, 2, 12)
			act_btn.pressed.connect(func() -> void:
				if GameManager.unlock_pet(cap_pid, false):
					SignalBus.toast_message.emit("✦ 成功领养小伙伴「%s」，快安排它陪伴兔兔吧！" % pname)
					_open_pet_picker_popup(bunny_uid, slot_idx)
			)
		rhb.add_child(act_btn)
