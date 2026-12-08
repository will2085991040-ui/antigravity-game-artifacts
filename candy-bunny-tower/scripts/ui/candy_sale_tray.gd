class_name CandySaleTray
extends Control

## Signature Cats & Soup 8-Slot Bottom Candy Sale Counter Tray.
## - Floats cleanly above the Bottom Dock (to the right of QuickUpgradePill).
## - Syncs live with GameManager.sale_tray via SignalBus.sale_tray_updated.
## - Supports pinpoint 1-tap AND buttery horizontal drag-swipe selling at 100% price.
## - Highlights Critical Golden Candies (5x) with shimmering gold halo + star sparkles.
## - Right-edge Choco Mole Courier badge: shows 100% auto-sell status or opens unlock card (150 Star Candy).

const MAX_SLOTS: int = 8
const MOLE_BADGE_W: float = 58.0
const TRAY_PAD_X: float = 7.0
const TRAY_PAD_Y: float = 6.0
const SLOT_GAP: float = 4.0
const MOLE_ART_PATH: String = "res://assets/art/helpers/helper_choco_mole.png"

var _juice_overlay: Node = null
var _popup_host: Control = null
var _mole_popup: Control = null

var _slot_rects: Array[Rect2] = []
var _mole_rect: Rect2 = Rect2()
var _is_swiping: bool = false
var _last_swipe_slot: int = -1
var _swipe_combo: int = 0
var _swipe_last_x: float = 0.0
var _active_touch_id: int = -1

var _t: float = 0.0
var _hover_slot: int = -1
var _hover_mole: bool = false
var _slot_pop_fx: Array = [] # [{slot_idx, age, max_age, is_crit}]
var _floaters: Array = []    # [{pos, text, color, is_crit, age, max_age}]


func setup(juice_overlay_ref: Node = null, popup_host_ref: Control = null) -> void:
	_juice_overlay = juice_overlay_ref
	_popup_host = popup_host_ref


static func _load_art_texture(res_path: String) -> Texture2D:
	var tex: Texture2D = CandyTheme.load_art_texture(res_path)
	if tex == null:
		tex = CandyDraw.try_load_art(res_path)
	return tex


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "点按或滑动柜台以 100% 价格售出糖果；满 8 格自动以 50% 溢出售出（雇佣巧克力鼹鼠可 100% 自动售卖）"
	_recompute_layout()
	_wire_signals()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_recompute_layout()
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover_slot = -1
		_hover_mole = false
		queue_redraw()


func _wire_signals() -> void:
	var sb: Node = get_node_or_null("/root/SignalBus")
	if sb != null:
		if sb.has_signal("sale_tray_updated") and not sb.is_connected("sale_tray_updated", _on_tray_updated):
			sb.connect("sale_tray_updated", _on_tray_updated)
		if sb.has_signal("candy_sold_from_tray") and not sb.is_connected("candy_sold_from_tray", _on_candy_sold_from_tray):
			sb.connect("candy_sold_from_tray", _on_candy_sold_from_tray)
		if sb.has_signal("game_loaded") and not sb.is_connected("game_loaded", _on_tray_updated):
			sb.connect("game_loaded", _on_tray_updated)


func _on_tray_updated() -> void:
	queue_redraw()


func _on_candy_sold_from_tray(_candy_id: String, gold_earned: BigNumber, is_critical: bool, manual: bool, slot_index: int) -> void:
	if not is_visible_in_tree():
		return
	if not manual:
		# Subtle visual cue for Choco Mole 100% auto-sell or 50% tray overflow
		var gm: Node = get_node_or_null("/root/GameManager")
		var mole_on: bool = (gm != null and bool(gm.get("choco_mole_unlocked")))
		var anchor_pos: Vector2 = _mole_rect.get_center() if mole_on else (_slot_rects[0].get_center() if not _slot_rects.is_empty() else Vector2(40.0, size.y * 0.5))
		var prefix: String = "鼹鼠 +" if mole_on else "溢出50% +"
		var col: Color = Color("#4B9C73") if mole_on else CandyTheme.COCOA_SOFT
		if is_critical:
			prefix = "★5× +"
			col = Color("#C97C12")
		_spawn_floater(anchor_pos + Vector2(0.0, -14.0), "%s%s" % [prefix, CandyTheme.format_big(gold_earned)], col, is_critical)
		if mole_on and _juice_overlay != null and is_instance_valid(_juice_overlay) and _juice_overlay.has_method("spawn_burst"):
			_juice_overlay.call("spawn_burst", "gold", global_position + anchor_pos, 3 if is_critical else 2)
		queue_redraw()
	else:
		# Trigger pop ring on sold slot
		var safe_idx: int = clampi(slot_index, 0, MAX_SLOTS - 1)
		_slot_pop_fx.append({
			"slot_idx": safe_idx,
			"age": 0.0,
			"max_age": 0.32,
			"is_crit": is_critical,
		})
		queue_redraw()


func _recompute_layout() -> void:
	_slot_rects.clear()
	var w: float = maxf(size.x, 300.0)
	var h: float = maxf(size.y, 58.0)

	var inner_y: float = TRAY_PAD_Y + 3.0
	var inner_h: float = maxf(38.0, h - inner_y - TRAY_PAD_Y)

	var mole_x: float = w - TRAY_PAD_X - MOLE_BADGE_W
	_mole_rect = Rect2(Vector2(mole_x, inner_y), Vector2(MOLE_BADGE_W, inner_h))

	var slots_area_w: float = maxf(120.0, mole_x - TRAY_PAD_X - 6.0)
	var slot_w: float = (slots_area_w - SLOT_GAP * float(MAX_SLOTS - 1)) / float(MAX_SLOTS)
	for i in range(MAX_SLOTS):
		var sx: float = TRAY_PAD_X + float(i) * (slot_w + SLOT_GAP)
		_slot_rects.append(Rect2(Vector2(sx, inner_y), Vector2(slot_w, inner_h)))


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var needs_redraw: bool = false

	# Animate active candies & critical shimmer
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm != null:
		var tray_v: Variant = gm.get("sale_tray")
		if tray_v is Array and not (tray_v as Array).is_empty():
			needs_redraw = true
		elif bool(gm.get("choco_mole_unlocked")):
			needs_redraw = true

	# Update pop effects
	for i in range(_slot_pop_fx.size() - 1, -1, -1):
		var fx: Dictionary = _slot_pop_fx[i] as Dictionary
		fx["age"] = float(fx["age"]) + delta
		needs_redraw = true
		if float(fx["age"]) >= float(fx["max_age"]):
			_slot_pop_fx.remove_at(i)

	# Update floating +gold labels
	for j in range(_floaters.size() - 1, -1, -1):
		var fl: Dictionary = _floaters[j] as Dictionary
		fl["age"] = float(fl["age"]) + delta
		needs_redraw = true
		if float(fl["age"]) >= float(fl["max_age"]):
			_floaters.remove_at(j)

	if needs_redraw:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_handle_pointer_down(mb.position)
				accept_event()
			else:
				_is_swiping = false
				_last_swipe_slot = -1
				_swipe_combo = 0
				accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_update_hover(mm.position)
		if _is_swiping and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_handle_pointer_drag(mm.position)
			accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed and _active_touch_id == -1:
			_active_touch_id = st.index
			_handle_pointer_down(st.position)
			accept_event()
		elif not st.pressed and st.index == _active_touch_id:
			_active_touch_id = -1
			_is_swiping = false
			_last_swipe_slot = -1
			_swipe_combo = 0
			accept_event()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.index == _active_touch_id and _is_swiping:
			_handle_pointer_drag(sd.position)
			accept_event()


func _update_hover(pos: Vector2) -> void:
	var new_mole: bool = _mole_rect.has_point(pos)
	var new_slot: int = -1 if new_mole else _hit_slot_index(pos)
	if new_mole != _hover_mole or new_slot != _hover_slot:
		_hover_mole = new_mole
		_hover_slot = new_slot
		queue_redraw()


func _hit_slot_index(pos: Vector2) -> int:
	for i in range(_slot_rects.size()):
		if _slot_rects[i].grow(2.0).has_point(pos):
			return i
	return -1


func _handle_pointer_down(pos: Vector2) -> void:
	if _mole_rect.grow(2.0).has_point(pos):
		_is_swiping = false
		on_mole_badge_pressed()
		return

	var slot_idx: int = _hit_slot_index(pos)
	_is_swiping = true
	_last_swipe_slot = slot_idx
	_swipe_last_x = pos.x
	_swipe_combo = 0

	if slot_idx >= 0:
		_sell_slot_manual(slot_idx, slot_idx)


func _handle_pointer_drag(pos: Vector2) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null:
		return
	var tray: Array = gm.get("sale_tray") as Array
	if tray.is_empty():
		return

	var slot_idx: int = _hit_slot_index(pos)
	if slot_idx < 0:
		return

	# Trigger a smooth swipe sale whenever entering a new slot or sweeping >= 32px across the shelf
	if slot_idx != _last_swipe_slot or absf(pos.x - _swipe_last_x) >= 34.0:
		_last_swipe_slot = slot_idx
		_swipe_last_x = pos.x
		# Because selling removes an item and shifts left, clamp to available tray length so sweeping clears all!
		var target_idx: int = mini(slot_idx, tray.size() - 1)
		_sell_slot_manual(target_idx, slot_idx)


func _sell_slot_manual(tray_idx: int, visual_slot_idx: int) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null:
		return
	var tray: Array = gm.get("sale_tray") as Array
	if tray_idx < 0 or tray_idx >= tray.size():
		return

	var res: Dictionary = gm.call("sell_tray_candy", tray_idx, true) as Dictionary
	if not bool(res.get("ok", false)):
		return

	_swipe_combo += 1
	var is_crit: bool = bool(res.get("is_critical", false))
	var earned_bn: Variant = res.get("gold_earned", BigNumber.zero())

	# Play ascending chime on swipe combos or crisp tray_sell / coin SFX
	var am: Node = get_node_or_null("/root/AudioManager")
	if am != null:
		if _swipe_combo >= 2 and am.has_method("play_chime_pitch"):
			am.call("play_chime_pitch", _swipe_combo)
		elif am.has_method("play_sfx"):
			am.call("play_sfx", "tray_sell" if not is_crit else "sparkle", true)

	var v_idx: int = clampi(visual_slot_idx, 0, _slot_rects.size() - 1)
	var center_local: Vector2 = _slot_rects[v_idx].get_center() if not _slot_rects.is_empty() else (size * 0.5)
	var price_txt: String = CandyTheme.format_big(earned_bn)
	var pop_txt: String = ("★5× +%s" % price_txt) if is_crit else ("+%s" % price_txt)
	var pop_col: Color = Color("#C97C12") if is_crit else Color("#5C3D2E")
	_spawn_floater(center_local + Vector2(0.0, -10.0), pop_txt, pop_col, is_crit)

	if _juice_overlay != null and is_instance_valid(_juice_overlay) and _juice_overlay.has_method("spawn_burst"):
		_juice_overlay.call("spawn_burst", "gold", global_position + center_local, 6 if is_crit else 3)

	queue_redraw()


func _spawn_floater(local_pos: Vector2, text_str: String, col: Color, is_crit: bool) -> void:
	if _floaters.size() >= 14:
		_floaters.remove_at(0)
	_floaters.append({
		"pos": local_pos,
		"text": text_str,
		"color": col,
		"is_crit": is_crit,
		"age": 0.0,
		"max_age": 0.92 if is_crit else 0.72,
	})


func on_mole_badge_pressed() -> void:
	CandyTheme.play_sfx("click")
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm == null:
		return
	if bool(gm.get("choco_mole_unlocked")):
		var sb: Node = get_node_or_null("/root/SignalBus")
		if sb != null:
			sb.emit_signal("toast_message", "★ 巧克力鼹鼠助手值班中：所有出锅糖果均自动以 100% 满价售出！")
		return
	_show_mole_helper_popup()


func _show_mole_helper_popup() -> void:
	if _mole_popup != null and is_instance_valid(_mole_popup):
		_mole_popup.queue_free()

	var host: Control = _popup_host if (_popup_host != null and is_instance_valid(_popup_host)) else get_parent() as Control
	if host == null:
		# Direct unlock fallback if no popup host available
		var gm_fb: Node = get_node_or_null("/root/GameManager")
		if gm_fb != null and gm_fb.has_method("unlock_choco_mole_helper"):
			gm_fb.call("unlock_choco_mole_helper")
		return

	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0.20, 0.14, 0.11, 0.54)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(overlay)
	_mole_popup = overlay

	overlay.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			CandyTheme.play_sfx("pop_close")
			overlay.queue_free()
	)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(520.0, 0.0)
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM, CandyTheme.COCOA, 4, 24, 8, 22, 18))
	overlay.add_child(card)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr: PanelContainer = PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CARAMEL.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 14, 7))
	vb.add_child(hdr)
	hdr.add_child(CandyTheme.make_label("★ 巧克力鼹鼠外卖助手", 20, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var info_hb: HBoxContainer = HBoxContainer.new()
	info_hb.add_theme_constant_override("separation", 14)
	info_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(info_hb)

	var portrait: Control = _MolePortraitCanvas.new(Vector2(78.0, 78.0))
	info_hb.add_child(portrait)

	var desc_lbl: Label = CandyTheme.make_label(
		"平时糖果柜台摆满 8 格后，新糖果会将最旧的糖果以 50% 价格溢出卖出。\n雇佣巧克力鼹鼠后，每颗出锅糖果都会自动 100% 满价售出，再也不用担心半价溢出啦！",
		14, CandyTheme.COCOA_DARK
	)
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_hb.add_child(desc_lbl)

	var cost_stars: int = 150
	var dr: Node = get_node_or_null("/root/DataRegistry")
	if dr != null and dr.has_method("get_economy_value"):
		cost_stars = int(dr.call("get_economy_value", "choco_mole_unlock_stars", 150))

	var em: Node = get_node_or_null("/root/EconomyManager")
	var can_buy: bool = (em != null and em.has_method("can_afford_currency") and bool(em.call("can_afford_currency", "star_candy", cost_stars)))

	var btn_hb: HBoxContainer = HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", 10)
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(btn_hb)

	var btn_later: Button = Button.new()
	btn_later.text = "手动点滑售卖"
	btn_later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_later, CandyTheme.CREAM_ALT, CandyTheme.COCOA_DARK, 15, 3, 15)
	btn_later.pressed.connect(func() -> void:
		CandyTheme.play_sfx("pop_close")
		overlay.queue_free()
	)
	btn_hb.add_child(btn_later)

	var btn_hire: Button = Button.new()
	btn_hire.text = "★ %d 星星糖雇佣" % cost_stars
	btn_hire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CandyTheme.style_button(btn_hire, CandyTheme.STAR_YELLOW if can_buy else CandyTheme.CREAM_DEEP, CandyTheme.COCOA_DARK, 15, 3, 15)
	btn_hire.pressed.connect(func() -> void:
		var gm_h: Node = get_node_or_null("/root/GameManager")
		if gm_h != null and gm_h.has_method("unlock_choco_mole_helper"):
			if bool(gm_h.call("unlock_choco_mole_helper")):
				overlay.queue_free()
				queue_redraw()
	)
	btn_hb.add_child(btn_hire)


class _MolePortraitCanvas extends Control:
	func _init(sz: Vector2) -> void:
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var r: Rect2 = Rect2(Vector2.ZERO, size)
		draw_style_box(CandyTheme.make_panel_style(CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 3, 16, 2, 0, 0), r)
		var tex: Texture2D = CandySaleTray._load_art_texture(MOLE_ART_PATH)
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0)), false)
			return
		var c: Vector2 = size * 0.5 + Vector2(0.0, 4.0)
		CandyTheme.draw_ellipse_filled(self, c, 22.0, 19.0, 0.0, Color("#8B5E45"), CandyTheme.COCOA_DARK, 2.2)
		CandyTheme.draw_ellipse_filled(self, c + Vector2(0.0, 4.0), 10.0, 7.5, 0.0, CandyTheme.CREAM, CandyTheme.COCOA, 1.5)
		draw_circle(c + Vector2(0.0, 1.5), 3.2, CandyTheme.PINK_DEEP)
		draw_circle(c + Vector2(-7.5, -4.5), 2.3, CandyTheme.COCOA_DARK)
		draw_circle(c + Vector2(7.5, -4.5), 2.3, CandyTheme.COCOA_DARK)
		CandyTheme.draw_cloud_icon(self, c + Vector2(0.0, -21.0), 11.0, CandyTheme.WHITE)


func _draw() -> void:
	if _slot_rects.size() != MAX_SLOTS:
		_recompute_layout()

	var full_rect: Rect2 = Rect2(Vector2.ZERO, size)
	# Warm wooden pastry counter shelf body
	draw_style_box(CandyTheme.make_panel_style(Color("#DCAC7E"), CandyTheme.COCOA, 3, 18, 4, 0, 0), full_rect)

	# Upper cream wood grain highlight & bottom shelf lip
	draw_style_box(CandyTheme.make_panel_style(Color("#EBC7A0"), Color.TRANSPARENT, 0, 14, 0, 0, 0), Rect2(Vector2(4.0, 3.0), Vector2(size.x - 8.0, 12.0)))
	draw_style_box(CandyTheme.make_panel_style(Color("#B88456"), Color.TRANSPARENT, 0, 12, 0, 0, 0), Rect2(Vector2(4.0, size.y - 9.0), Vector2(size.x - 8.0, 6.0)))

	# Cute scalloped pastel awning trim along top rim
	var scallop_count: int = 18
	var sc_step: float = (size.x - 24.0) / float(scallop_count)
	for s_i in range(scallop_count):
		var sc_x: float = 12.0 + (float(s_i) + 0.5) * sc_step
		var sc_col: Color = CandyTheme.PINK if (s_i % 2 == 0) else CandyTheme.CREAM
		draw_circle(Vector2(sc_x, 5.5), 5.2, sc_col)
		draw_arc(Vector2(sc_x, 5.5), 5.2, 0.0, PI, 8, CandyTheme.COCOA, 1.4, true)

	var gm: Node = get_node_or_null("/root/GameManager")
	var tray: Array = gm.get("sale_tray") as Array if (gm != null and gm.get("sale_tray") is Array) else []
	var mole_unlocked: bool = (gm != null and bool(gm.get("choco_mole_unlocked")))
	var font: Font = CandyTheme.get_font()

	# Draw 8 scalloped pastel candy slots
	for i in range(MAX_SLOTS):
		var sr: Rect2 = _slot_rects[i]
		var has_item: bool = i < tray.size() and (tray[i] is Dictionary)
		var is_hovered: bool = (_hover_slot == i)
		var is_crit: bool = false
		var item: Dictionary = {}
		if has_item:
			item = tray[i] as Dictionary
			is_crit = bool(item.get("is_critical", false))

		# Slot saucer background
		var slot_bg: Color = Color("#FFF9F0") if has_item else Color("#F5E2CB")
		var slot_border: Color = CandyTheme.COCOA if has_item else Color("#B38661")
		if is_crit:
			var glow: float = 0.5 + 0.5 * sin(_t * 7.0 + float(i))
			slot_bg = CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.28 + 0.16 * glow)
			slot_border = Color("#D48A18")
		elif is_hovered and has_item:
			slot_bg = CandyTheme.CREAM.lightened(0.04)

		draw_style_box(CandyTheme.make_panel_style(slot_bg, slot_border, 2, 11, 1 if has_item else 0, 0, 0), sr)

		if not has_item:
			# Soft empty doily dot ring
			var c_empty: Vector2 = sr.get_center()
			draw_arc(c_empty, minf(sr.size.x, sr.size.y) * 0.26, 0.0, TAU, 16, Color(0.62, 0.46, 0.34, 0.30), 1.4, true)
			continue

		# Critical Golden Candy shimmering halo + corner sparkles + 5x tag
		var icon_c: Vector2 = Vector2(sr.get_center().x, sr.position.y + sr.size.y * 0.42 + sin(_t * 3.4 + float(i) * 0.75) * 1.4)
		if is_crit:
			var pulse_r: float = 17.0 + sin(_t * 8.0 + float(i)) * 2.2
			draw_circle(icon_c, pulse_r, Color(1.0, 0.87, 0.34, 0.42))
			CandyTheme.draw_star_shape(self, sr.position + Vector2(9.0, 9.0), 5.0, 2.2, 4, CandyTheme.STAR_YELLOW, Color("#C47A12"), 1.1, _t * 2.0)

		# Candy artwork (loaded sprite or hand-drawn vector CandyTheme icon)
		var cid: String = str(item.get("candy_id", ""))
		var line: String = str(item.get("line", "hard_candy"))
		var col: Color = CandyTheme.parse_color(item.get("color_hex", "#F9B8CE"), CandyTheme.PINK)
		var tex: Texture2D = CandySaleTray._load_art_texture("res://assets/art/candies/%s.png" % cid)
		if tex != null:
			var tr: Rect2 = Rect2(icon_c - Vector2(14.0, 14.0), Vector2(28.0, 28.0))
			draw_texture_rect(tex, tr, false)
		else:
			CandyTheme.draw_candy_icon(self, icon_c, 12.0, line, col, true)

		# 5x critical star pill top-right
		if is_crit:
			var tag_r: Rect2 = Rect2(Vector2(sr.end.x - 24.0, sr.position.y - 2.0), Vector2(25.0, 13.0))
			draw_style_box(CandyTheme.make_pill_style(CandyTheme.STAR_GOLD, Color("#A45D0E"), 1, 0, 0), tag_r)
			draw_string(font, Vector2(tag_r.position.x, tag_r.position.y + 10.5), "5×", HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, 9, CandyTheme.COCOA_DARK)

		# Compact gold price pill along slot bottom
		var price_txt: String = CandyTheme.format_big(item.get("price", BigNumber.zero()))
		var p_rect: Rect2 = Rect2(Vector2(sr.position.x + 2.0, sr.end.y - 15.0), Vector2(sr.size.x - 4.0, 13.5))
		var p_bg: Color = CandyTheme.STAR_YELLOW if is_crit else Color("#FFF1CC")
		draw_style_box(CandyTheme.make_pill_style(p_bg, slot_border, 1, 0, 0), p_rect)
		draw_string(font, Vector2(p_rect.position.x, p_rect.position.y + 10.5), price_txt, HORIZONTAL_ALIGNMENT_CENTER, p_rect.size.x, 9, CandyTheme.COCOA_DARK)

	# Empty-state whisper hint (subtle, never clutters occupied slots)
	if tray.is_empty():
		var area_left: float = _slot_rects[0].position.x
		var area_w: float = _slot_rects[MAX_SLOTS - 1].end.x - area_left
		var hint_txt: String = "★ 巧克力鼹鼠值班中 · 糖果自动 100% 满价售出 ♪" if mole_unlocked else "糖果出锅后摆上柜台 · 点按或横滑 100% 售卖"
		var pill_w: float = minf(area_w - 16.0, 326.0)
		var pill_r: Rect2 = Rect2(Vector2(area_left + (area_w - pill_w) * 0.5, size.y * 0.5 - 11.0), Vector2(pill_w, 24.0))
		var pill_bg: Color = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.25) if mole_unlocked else Color(1.0, 0.97, 0.91, 0.84)
		draw_style_box(CandyTheme.make_pill_style(pill_bg, CandyTheme.COCOA_SOFT, 1, 0, 0), pill_r)
		draw_string(font, Vector2(pill_r.position.x, pill_r.position.y + 16.5), hint_txt, HORIZONTAL_ALIGNMENT_CENTER, pill_r.size.x, 11, CandyTheme.COCOA_DARK)

	# Draw slot sell pop rings
	for fx_v in _slot_pop_fx:
		var fx: Dictionary = fx_v as Dictionary
		var s_idx: int = clampi(int(fx["slot_idx"]), 0, _slot_rects.size() - 1)
		var p: float = clampf(float(fx["age"]) / maxf(0.01, float(fx["max_age"])), 0.0, 1.0)
		var c_fx: Vector2 = _slot_rects[s_idx].get_center()
		var r_fx: float = lerpf(8.0, 28.0, p)
		var col_fx: Color = CandyTheme.STAR_GOLD if bool(fx["is_crit"]) else CandyTheme.PINK_DEEP
		col_fx.a = (1.0 - p) * 0.85
		draw_arc(c_fx, r_fx, 0.0, TAU, 20, col_fx, 2.4 * (1.0 - p * 0.5), true)

	# Draw Right-edge Choco Mole Courier Badge
	_draw_mole_badge(mole_unlocked, font)

	# Draw floating +gold popups above counter
	for fl_v in _floaters:
		var fl: Dictionary = fl_v as Dictionary
		var progress: float = clampf(float(fl["age"]) / maxf(0.01, float(fl["max_age"])), 0.0, 1.0)
		var base_pos: Vector2 = fl["pos"] as Vector2
		var draw_pos: Vector2 = base_pos + Vector2(0.0, -44.0 * pow(progress, 0.72))
		var alpha: float = 1.0 if progress < 0.65 else clampf(1.0 - (progress - 0.65) / 0.35, 0.0, 1.0)
		var txt: String = str(fl["text"])
		var is_c: bool = bool(fl["is_crit"])
		var fsize: int = 14 if is_c else 12
		var box_w: float = maxf(58.0, float(txt.length()) * (8.4 if is_c else 7.4))
		var clamped_x: float = clampf(draw_pos.x, box_w * 0.5 + 4.0, size.x - box_w * 0.5 - 4.0)
		var pill_f: Rect2 = Rect2(Vector2(clamped_x - box_w * 0.5, draw_pos.y - 12.0), Vector2(box_w, 21.0))
		var bg_f: Color = CandyTheme.STAR_YELLOW if is_c else Color("#FFF8EC")
		bg_f.a = alpha
		var bd_f: Color = Color("#B86E10") if is_c else CandyTheme.COCOA_DARK
		bd_f.a = alpha
		draw_style_box(CandyTheme.make_pill_style(bg_f, bd_f, 2, 0, 0), pill_f)
		var tcol: Color = Color("#4A2B18", alpha)
		draw_string(font, Vector2(pill_f.position.x, pill_f.position.y + 15.0), txt, HORIZONTAL_ALIGNMENT_CENTER, pill_f.size.x, fsize, tcol)


func _draw_mole_badge(unlocked: bool, font: Font) -> void:
	var mr: Rect2 = _mole_rect
	var bg: Color = CandyTheme.MINT if unlocked else CandyTheme.PEACH.lerp(CandyTheme.PINK, 0.30)
	if _hover_mole:
		bg = bg.lightened(0.06)
	var border: Color = Color("#3F9972") if unlocked else CandyTheme.COCOA
	draw_style_box(CandyTheme.make_panel_style(bg, border, 2, 12, 2, 0, 0), mr)

	# Mole avatar icon in top 32px
	var icon_c: Vector2 = Vector2(mr.get_center().x, mr.position.y + 18.0)
	var tex: Texture2D = CandySaleTray._load_art_texture(MOLE_ART_PATH)
	if tex != null:
		draw_texture_rect(tex, Rect2(icon_c - Vector2(14.0, 14.0), Vector2(28.0, 28.0)), false)
	else:
		CandyTheme.draw_ellipse_filled(self, icon_c + Vector2(0.0, 2.0), 11.5, 9.5, 0.0, Color("#8B5E45"), CandyTheme.COCOA_DARK, 1.8)
		CandyTheme.draw_ellipse_filled(self, icon_c + Vector2(0.0, 4.0), 5.5, 3.8, 0.0, CandyTheme.CREAM, CandyTheme.COCOA, 1.1)
		draw_circle(icon_c + Vector2(0.0, 2.5), 1.8, CandyTheme.PINK_DEEP)
		draw_circle(icon_c + Vector2(-4.0, -1.0), 1.4, CandyTheme.COCOA_DARK)
		draw_circle(icon_c + Vector2(4.0, -1.0), 1.4, CandyTheme.COCOA_DARK)

	if unlocked:
		var pulse_a: float = 0.55 + 0.45 * sin(_t * 4.5)
		CandyTheme.draw_star_shape(self, Vector2(mr.end.x - 8.0, mr.position.y + 8.0), 5.0, 2.2, 4, Color(1.0, 0.92, 0.45, pulse_a), Color("#4D8F6D"), 1.0)

	# Bottom pill label: 鼹鼠100% vs 鼹鼠助手
	var lbl_r: Rect2 = Rect2(Vector2(mr.position.x + 2.0, mr.end.y - 16.0), Vector2(mr.size.x - 4.0, 14.5))
	var lbl_bg: Color = CandyTheme.CREAM if unlocked else CandyTheme.STAR_YELLOW
	draw_style_box(CandyTheme.make_pill_style(lbl_bg, border, 1, 0, 0), lbl_r)
	var lbl_txt: String = "鼹鼠100%" if unlocked else "鼹鼠助手"
	draw_string(font, Vector2(lbl_r.position.x, lbl_r.position.y + 11.0), lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, lbl_r.size.x, 9, CandyTheme.COCOA_DARK)
