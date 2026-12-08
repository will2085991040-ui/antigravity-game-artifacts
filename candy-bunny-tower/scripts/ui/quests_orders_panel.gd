extends PanelContainer

## 糖果屋手账 · 任务与订单面板 (Quests, Special Orders, Daily Goals & Achievements)
## Tab 0: 章节主线 (CH01-CH10)
## Tab 1: 兔客订单 (Special Orders with live countdown)
## Tab 2: 每日目标 (0..100 Activity Milestones + 5 Daily Goals)
## Tab 3: 成就里程碑 (15 Achievements)

signal close_requested()
signal navigate_requested(panel_key: String)

const TAB_DEFS: Array = [
	{"idx": 0, "label": "章节主线", "color": CandyTheme.PINK},
	{"idx": 1, "label": "兔客订单", "color": CandyTheme.MINT},
	{"idx": 2, "label": "每日目标", "color": CandyTheme.STAR_YELLOW},
	{"idx": 3, "label": "成就碑", "color": CandyTheme.LAVENDER},
]

const CHAPTER_QUOTES: Array = [
	"「第一颗草莓硬糖出炉啦，空气里都是暖烘烘的焦糖甜香～」",
	"「软乎乎的果冻布丁晃呀晃，小兔们把围裙系得漂漂亮亮！」",
	"「可可香气飘出窗外，塔里的每盏暖灯都在欢迎新朋友～」",
	"「阳光洒在糖果园的小苗上，细雨一来就会冒出甜甜的新芽！」",
	"「给兔兔换上蝴蝶结新衣，今天也是元气满满的开业日！」",
	"「糖云岛寄来一张带薄荷香的明信片，远方的云朵也是棉花糖味～」",
	"「叮当叮当！巡回马车摇着铃铛停在了糖果塔门口！」",
	"「在阁楼的奶油小房间里，摆满亲手做的胡桃木小家具吧～」",
	"「星光落进塔罗占卜水晶球，二十二张祝福守护着整座糖果塔！」",
	"「四季流转、糖香满屋，这就是全世界最治愈的兔兔糖果塔！」",
]

var active_tab: int = 0
var _tab_buttons: Array = []
var _content_scroll: ScrollContainer
var _content_vbox: VBoxContainer
var _lbl_sub_banner: Label
var _dirty: bool = false
var _signals_wired: bool = false
var _countdown_accum: float = 0.0
var _order_countdown_entries: Array = []


class ChestBadgeDraw extends Control:
	var is_ready: bool = false
	var is_claimed: bool = false
	var _t: float = 0.0

	func _init(ready_state: bool, claimed_state: bool) -> void:
		is_ready = ready_state
		is_claimed = claimed_state
		custom_minimum_size = Vector2(64, 64)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * TAU

	func _process(delta: float) -> void:
		if is_ready and not is_claimed:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var bob: float = sin(_t * 5.0) * 2.5 if (is_ready and not is_claimed) else 0.0
		var base_c: Vector2 = c + Vector2(0.0, bob)
		# Soft glow halo when ready
		if is_ready and not is_claimed:
			draw_circle(base_c, 28.0, Color(1.0, 0.89, 0.54, 0.45))
		var box_col: Color = CandyTheme.MINT if is_claimed else (CandyTheme.STAR_GOLD if is_ready else CandyTheme.CARAMEL)
		var lid_col: Color = CandyTheme.PINK_BRIGHT if (is_ready and not is_claimed) else box_col.lightened(0.12)
		var body_rect := Rect2(base_c + Vector2(-22.0, -4.0), Vector2(44.0, 26.0))
		var lid_rect := Rect2(base_c + Vector2(-24.0, -18.0), Vector2(48.0, 16.0))
		draw_style_box(CandyTheme.make_panel_style(box_col, CandyTheme.COCOA, 3, 8, 2, 0, 0), body_rect)
		draw_style_box(CandyTheme.make_panel_style(lid_col, CandyTheme.COCOA, 3, 8, 0, 0, 0), lid_rect)
		# Ribbon stripe & bow
		draw_rect(Rect2(base_c + Vector2(-4.0, -16.0), Vector2(8.0, 36.0)), CandyTheme.PINK_DEEP)
		CandyTheme.draw_ribbon_bow(self, base_c + Vector2(0.0, -17.0), 8.0, CandyTheme.PINK_DEEP, CandyTheme.COCOA)
		if is_ready and not is_claimed:
			CandyTheme.draw_star_shape(self, base_c + Vector2(21.0, -19.0), 6.0, 2.5, 4, CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 1.4)


class GuestPortraitBadge extends Control:
	var emoji_text: String = "🐰"
	var accent_color: Color = CandyTheme.PINK

	func _init(emoji: String, col: Color) -> void:
		emoji_text = emoji if not emoji.is_empty() else "🐰"
		accent_color = col
		custom_minimum_size = Vector2(58, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		draw_circle(c + Vector2(0.0, 2.0), 26.0, CandyTheme.SHADOW_WARM)
		draw_circle(c, 26.0, CandyTheme.WHITE)
		CandyTheme.draw_outlined_circle(self, c, 22.0, accent_color.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2.5)
		CandyTheme.draw_cute_bunny(self, c + Vector2(0.0, 4.0), 0.44, Color("#FFF7EE"), accent_color, CandyTheme.PINK_BRIGHT, "smile", accent_color, 0.0, false, "lop")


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
	_countdown_accum += delta
	if _countdown_accum >= 0.5:
		_countdown_accum = 0.0
		if active_tab == 1 and not _order_countdown_entries.is_empty():
			_tick_order_countdowns()


func _meta() -> Node:
	return get_node_or_null("/root/MetaSystemsManager")


func _wire_signals() -> void:
	var meta: Node = _meta()
	if meta != null and not _signals_wired:
		_signals_wired = true
		if meta.has_signal("quests_updated"):
			meta.connect("quests_updated", _schedule_refresh)
		if meta.has_signal("orders_updated"):
			meta.connect("orders_updated", _schedule_refresh)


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
	root_vb.add_theme_constant_override("separation", 8)
	add_child(root_vb)

	# Header
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 18, 2, 12, 8))
	root_vb.add_child(header)

	var hhb := HBoxContainer.new()
	hhb.add_theme_constant_override("separation", 8)
	header.add_child(hhb)

	var title := CandyTheme.make_label("糖果屋手账 · 任务与订单", 20, CandyTheme.COCOA_DARK)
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

	# Subtitle / Live Status Pill
	var sub_pill := PanelContainer.new()
	sub_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 12, 5))
	root_vb.add_child(sub_pill)
	_lbl_sub_banner = CandyTheme.make_label("✦ 完成手账目标，解锁更多兔兔与惊喜糖果奖励！", 13, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	sub_pill.add_child(_lbl_sub_banner)

	# 4 Pastel Pill Tabs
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

	# Main Scroll Area
	_content_scroll = ScrollContainer.new()
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(_content_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 10)
	_content_scroll.add_child(_content_vbox)


func open_with_context(ctx: Variant = {}, _extra_ctx: String = "") -> void:
	if ctx is Dictionary:
		var d: Dictionary = ctx as Dictionary
		if d.has("tab"):
			active_tab = clampi(int(d.get("tab", 0)), 0, 3)
		elif d.has("subtab"):
			active_tab = clampi(int(d.get("subtab", 0)), 0, 3)
		elif d.has("tab_index"):
			active_tab = clampi(int(d.get("tab_index", 0)), 0, 3)
	elif ctx is int:
		active_tab = clampi(int(ctx), 0, 3)
	refresh_view()


func set_active_tab(idx: int) -> void:
	active_tab = clampi(idx, 0, 3)
	refresh_view()


func refresh_view() -> void:
	if _content_vbox == null:
		return
	_wire_signals()

	# Update tab pill styles
	for i in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i] as Button
		var tdef: Dictionary = TAB_DEFS[i] as Dictionary
		var col: Color = tdef.get("color", CandyTheme.PINK)
		CandyTheme.style_pill_button(btn, col, active_tab == i, 14)

	# Clear previous content & countdown refs
	_order_countdown_entries.clear()
	for child in _content_vbox.get_children():
		child.queue_free()

	var meta: Node = _meta()
	if meta == null:
		_add_empty_notice("⏳ 糖果手账系统加载中，请稍候片刻～")
		return

	match active_tab:
		0:
			_build_chapter_tab(meta)
		1:
			_build_orders_tab(meta)
		2:
			_build_daily_tab(meta)
		3:
			_build_achievements_tab(meta)


# ==============================================================================
# Tab 0: 章节主线 (Chapters CH01-CH10)
# ==============================================================================

func _build_chapter_tab(meta: Node) -> void:
	var status: Dictionary = {}
	if meta.has_method("get_current_chapter_status"):
		var res_v: Variant = meta.call("get_current_chapter_status")
		if res_v is Dictionary:
			status = res_v as Dictionary

	var ch_num: int = maxi(1, int(status.get("chapter", meta.get("current_chapter") if meta.get("current_chapter") != null else 1)))
	var ch_title: String = str(status.get("title", "第 %d 章 · 甜蜜糖果屋" % ch_num))
	var ch_quote: String = str(status.get("quote", status.get("story", status.get("desc", ""))))
	if ch_quote.is_empty():
		ch_quote = _lookup_chapter_quote(meta, ch_num)

	var tasks: Array = []
	var tasks_v: Variant = status.get("tasks", [])
	if tasks_v is Array:
		tasks = tasks_v as Array

	var done_count: int = 0
	var claimed_count: int = 0
	for tv in tasks:
		if tv is Dictionary:
			var td: Dictionary = tv as Dictionary
			if bool(td.get("done", false)) or bool(td.get("claimed", false)):
				done_count += 1
			if bool(td.get("claimed", false)):
				claimed_count += 1

	var total_tasks: int = maxi(1, tasks.size())
	_lbl_sub_banner.text = "📖 当前章节 CH%02d / CH10  ·  本章进度 %d / %d" % [ch_num, done_count, total_tasks]

	# Chapter Storybook Banner
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.PEACH.lerp(CandyTheme.CREAM, 0.25), CandyTheme.COCOA, 3, 20, 4, 14, 12))
	_content_vbox.add_child(banner)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	banner.add_child(bvb)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	bvb.add_child(top_hb)

	var ch_pill := PanelContainer.new()
	ch_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.PINK_BRIGHT, CandyTheme.COCOA, 2, 10, 3))
	top_hb.add_child(ch_pill)
	ch_pill.add_child(CandyTheme.make_label("CH%02d / 10" % ch_num, 13, CandyTheme.COCOA_DARK))

	var lbl_ch_title := CandyTheme.make_label(ch_title, 18, CandyTheme.COCOA_DARK)
	lbl_ch_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(lbl_ch_title)

	var lbl_quote := CandyTheme.make_label(ch_quote, 13, CandyTheme.COCOA_SOFT)
	lbl_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bvb.add_child(lbl_quote)

	var ch_pb_hb := HBoxContainer.new()
	ch_pb_hb.add_theme_constant_override("separation", 8)
	bvb.add_child(ch_pb_hb)

	var ch_pb := _make_styled_progress_bar(float(done_count), float(total_tasks), CandyTheme.PINK_DEEP)
	ch_pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_pb_hb.add_child(ch_pb)
	ch_pb_hb.add_child(CandyTheme.make_label("%d / %d" % [done_count, total_tasks], 13, CandyTheme.COCOA_DARK))

	# 3 Sub-tasks
	if tasks.is_empty():
		_add_empty_notice("🌸 本章暂无子目标，快去开启章节大宝箱吧！")
	else:
		for i in range(tasks.size()):
			var tv: Variant = tasks[i]
			if tv is Dictionary:
				_add_chapter_task_card(meta, tv as Dictionary, i + 1)

	# Grand Chapter Completion Chest Card
	var ch_claimed: bool = bool(status.get("chapter_claimed", false))
	var all_done: bool = (not tasks.is_empty()) and (done_count >= tasks.size())
	var chest_ready: bool = all_done and not ch_claimed
	var ch_reward_v: Variant = status.get("chapter_reward", status.get("reward", []))

	var chest_card := PanelContainer.new()
	var chest_bg: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.25) if chest_ready else CandyTheme.CREAM_ALT
	var chest_border: Color = Color("#C98924") if chest_ready else CandyTheme.COCOA
	chest_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(chest_bg, chest_border, 3, 20, 4, 14, 12))
	_content_vbox.add_child(chest_card)

	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 12)
	chest_card.add_child(chb)

	chb.add_child(ChestBadgeDraw.new(chest_ready, ch_claimed))

	var info_vb := VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 4)
	chb.add_child(info_vb)

	info_vb.add_child(CandyTheme.make_label("🎀 第 %d 章 · 章节完成大宝箱" % ch_num, 17, CandyTheme.COCOA_DARK))
	var rew_lbl := CandyTheme.make_label("宝箱内容：%s" % _format_rewards(ch_reward_v), 13, CandyTheme.COCOA_SOFT)
	rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vb.add_child(rew_lbl)

	var btn_chest := Button.new()
	btn_chest.custom_minimum_size = Vector2(138, 46)
	if ch_claimed:
		btn_chest.text = "✨ 已通关"
		btn_chest.disabled = true
		CandyTheme.style_button(btn_chest, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 14)
	elif chest_ready:
		btn_chest.text = "🎉 领取宝箱"
		CandyTheme.style_button(btn_chest, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn_chest.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_chapter_completion"):
				var ok: bool = bool(m.call("claim_chapter_completion"))
				if ok:
					CandyTheme.play_sfx("reward")
					refresh_view()
		)
	else:
		btn_chest.text = "进度 %d/%d" % [done_count, total_tasks]
		btn_chest.disabled = true
		CandyTheme.style_button(btn_chest, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 14)
	chb.add_child(btn_chest)


func _add_chapter_task_card(meta: Node, td: Dictionary, order_num: int) -> void:
	var task_id: String = str(td.get("id", ""))
	var desc_s: String = str(td.get("desc", td.get("title", "完成糖果屋小目标")))
	var stat_key: String = str(td.get("stat_key", ""))
	var target_v: float = maxf(1.0, float(td.get("target", 1.0)))
	var current_v: float = float(td.get("current", 0.0))
	if not stat_key.is_empty() and meta.has_method("get_dynamic_number"):
		var dyn_v: float = float(meta.call("get_dynamic_number", stat_key))
		if dyn_v > current_v:
			current_v = dyn_v
	var is_claimed: bool = bool(td.get("claimed", false))
	var is_done: bool = bool(td.get("done", false)) or (current_v >= target_v)
	var nav_panel: String = str(td.get("nav_panel", "build"))
	var rewards_v: Variant = td.get("rewards", td.get("reward", []))

	var card := PanelContainer.new()
	var bg: Color = CandyTheme.GREEN_SOFT.lerp(CandyTheme.CREAM, 0.35) if (is_done and not is_claimed) else (CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.5) if is_claimed else CandyTheme.WHITE)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", 5)
	hb.add_child(left_vb)

	var lbl_desc := CandyTheme.make_label("%d. %s" % [order_num, desc_s], 16, CandyTheme.COCOA_DARK)
	lbl_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(lbl_desc)

	var pb_hb := HBoxContainer.new()
	pb_hb.add_theme_constant_override("separation", 8)
	left_vb.add_child(pb_hb)

	var pb := _make_styled_progress_bar(minf(current_v, target_v), target_v, CandyTheme.GREEN_MATCH if is_done else CandyTheme.PINK_DEEP)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb_hb.add_child(pb)

	var prog_txt := "%s / %s" % [_fmt_num(minf(current_v, target_v)), _fmt_num(target_v)]
	pb_hb.add_child(CandyTheme.make_label(prog_txt, 13, CandyTheme.GREEN_MATCH if is_done else CandyTheme.COCOA_SOFT))

	var rew_lbl := CandyTheme.make_label("🎁 奖励：%s" % _format_rewards(rewards_v), 12, CandyTheme.COCOA_SOFT)
	rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(rew_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(106, 44)
	if is_claimed:
		btn.text = "✅ 已领取"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 14)
	elif is_done:
		btn.text = "🎁 领取"
		CandyTheme.style_button(btn, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_chapter_task"):
				var ok: bool = bool(m.call("claim_chapter_task", task_id))
				if ok:
					CandyTheme.play_sfx("reward")
					refresh_view()
		)
	else:
		btn.text = "前往 ➜"
		CandyTheme.style_button(btn, CandyTheme.SKY, CandyTheme.COCOA_DARK, 14, 3, 15)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			navigate_requested.emit(nav_panel if not nav_panel.is_empty() else "build")
		)
	hb.add_child(btn)


func _lookup_chapter_quote(meta: Node, ch_num: int) -> String:
	var qd_v: Variant = meta.get("quests_data")
	if qd_v is Dictionary:
		var qd: Dictionary = qd_v as Dictionary
		var chs_v: Variant = qd.get("chapters", [])
		if chs_v is Array:
			for cv in chs_v as Array:
				if cv is Dictionary:
					var cd: Dictionary = cv as Dictionary
					if int(cd.get("chapter", cd.get("id", 0))) == ch_num:
						var q: String = str(cd.get("story_line", cd.get("quote", cd.get("story", cd.get("subtitle", "")))))
						if not q.is_empty():
							return q
	var idx: int = clampi(ch_num - 1, 0, CHAPTER_QUOTES.size() - 1)
	return str(CHAPTER_QUOTES[idx])


# ==============================================================================
# Tab 1: 兔客订单 (Special Orders)
# ==============================================================================

func _build_orders_tab(meta: Node) -> void:
	var orders_v: Variant = meta.get("active_orders")
	var orders: Array = orders_v as Array if (orders_v is Array) else []
	_lbl_sub_banner.text = "💌 兔客订单栏  ·  当前共有 %d 位小兔客人正在等待甜点！" % orders.size()

	# Action bar with refresh button
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.35), CandyTheme.COCOA, 2, 16, 2, 12, 8))
	_content_vbox.add_child(top_bar)

	var tbhb := HBoxContainer.new()
	tbhb.add_theme_constant_override("separation", 8)
	top_bar.add_child(tbhb)

	var tip := CandyTheme.make_label("🐰 限时交付兔客点单，赢取按当前产速结算的丰厚金币与装饰点！", 13, CandyTheme.COCOA_DARK)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tbhb.add_child(tip)

	var btn_refresh := Button.new()
	btn_refresh.text = "🔄 刷新订单"
	btn_refresh.custom_minimum_size = Vector2(118, 38)
	CandyTheme.style_button(btn_refresh, CandyTheme.PEACH, CandyTheme.COCOA_DARK, 14, 3, 14)
	btn_refresh.pressed.connect(func() -> void:
		CandyTheme.play_sfx("click")
		var m: Node = _meta()
		if m != null and m.has_method("refresh_orders"):
			m.call("refresh_orders")
			refresh_view()
	)
	tbhb.add_child(btn_refresh)

	if orders.is_empty():
		_add_empty_notice("🍮 柜台暂时清空啦，点击上方「刷新订单」迎接新一批可爱兔客！")
		return

	var pastel_accents: Array = [CandyTheme.PINK_BRIGHT, CandyTheme.SKY, CandyTheme.LAVENDER, CandyTheme.STAR_YELLOW]
	for i in range(orders.size()):
		var ov: Variant = orders[i]
		if not (ov is Dictionary):
			continue
		var od: Dictionary = ov as Dictionary
		var accent: Color = pastel_accents[i % pastel_accents.size()]
		_add_order_card(od, accent)


func _add_order_card(od: Dictionary, accent: Color) -> void:
	var uid: String = str(od.get("uid", ""))
	var guest_name: String = str(od.get("guest_name", "软萌兔客"))
	var guest_emoji: String = str(od.get("guest_emoji", "🐰"))
	var candy_id: String = str(od.get("candy_id", ""))
	var candy_name: String = str(od.get("candy_name", "招牌糖果"))
	var count_needed: int = maxi(1, int(od.get("count_needed", 1)))
	var time_left: float = maxf(0.0, float(od.get("time_left", 180.0)))
	var max_time: float = maxf(time_left, float(od.get("duration_sec", 300.0)))
	var cash_mins: float = maxf(1.0, float(od.get("reward_cash_minutes", 5.0)))
	var rew_decor: int = int(od.get("reward_decor", 15))
	var is_completed: bool = bool(od.get("completed", false))

	var gold_preview: BigNumber = _compute_order_gold_preview(od, cash_mins)

	var card := PanelContainer.new()
	var bg: Color = CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.5) if is_completed else CandyTheme.WHITE
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, CandyTheme.COCOA, 3, 20, 4, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	hb.add_child(GuestPortraitBadge.new(guest_emoji, accent))

	var mid_vb := VBoxContainer.new()
	mid_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_vb.add_theme_constant_override("separation", 5)
	hb.add_child(mid_vb)

	var name_hb := HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 6)
	mid_vb.add_child(name_hb)

	var lbl_guest := CandyTheme.make_label("%s %s" % [guest_emoji, guest_name], 16, CandyTheme.COCOA_DARK)
	lbl_guest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_hb.add_child(lbl_guest)

	var lbl_timer := CandyTheme.make_label(
		"✅ 已完成" if is_completed else ("⏱ %s" % CandyTheme.format_duration(time_left)),
		13,
		CandyTheme.GREEN_MATCH if is_completed else (CandyTheme.RED_WARN if time_left < 60.0 else CandyTheme.COCOA_SOFT)
	)
	name_hb.add_child(lbl_timer)

	# Requested candy line
	var unlocked_tag: String = ""
	if GameManager != null and not candy_id.is_empty():
		if GameManager.unlocked_candies.has(candy_id):
			unlocked_tag = " · ✅ 已掌握配方"
		else:
			unlocked_tag = " · 🍬 特供现做"
	var req_lbl := CandyTheme.make_label("想品尝：%s ×%d%s" % [candy_name, count_needed, unlocked_tag], 14, CandyTheme.COCOA_DARK)
	req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid_vb.add_child(req_lbl)

	# Countdown bar
	var pb := _make_styled_progress_bar(0.0 if is_completed else time_left, max_time, CandyTheme.RED_WARN if time_left < 60.0 else CandyTheme.MINT_DARK)
	pb.custom_minimum_size = Vector2(0, 10)
	mid_vb.add_child(pb)

	# Dynamic reward pills
	var rew_txt: String = "💰 %s 金币（%.0f分钟产值）  ·  🎀 装饰点 +%d" % [CandyTheme.format_big(gold_preview), cash_mins, rew_decor]
	var rew_lbl := CandyTheme.make_label(rew_txt, 13, Color("#B87320"))
	rew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid_vb.add_child(rew_lbl)

	# Deliver button
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(108, 48)
	if is_completed:
		btn.text = "✅ 已交付"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 14)
	else:
		btn.text = "🎁 交付完成"
		CandyTheme.style_button(btn, CandyTheme.PINK_BRIGHT, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("complete_order"):
				var ok: bool = bool(m.call("complete_order", uid))
				if ok:
					CandyTheme.play_sfx("reward")
					refresh_view()
				else:
					CandyTheme.play_sfx("click")
		)
	hb.add_child(btn)

	if not is_completed:
		_order_countdown_entries.append({
			"uid": uid,
			"label": lbl_timer,
			"bar": pb,
			"max_time": max_time,
		})


func _compute_order_gold_preview(od: Dictionary, cash_mins: float) -> BigNumber:
	var meta: Node = _meta()
	if meta != null and meta.has_method("get_order_gold_reward"):
		var got_v: Variant = meta.call("get_order_gold_reward", od)
		if got_v is BigNumber:
			return got_v as BigNumber
	var explicit_gold: Variant = od.get("reward_gold", null)
	if explicit_gold is BigNumber:
		return explicit_gold as BigNumber
	if explicit_gold is Dictionary:
		return BigNumber.from_dict(explicit_gold as Dictionary)
	var cps: BigNumber = BigNumber.from_float(10.0)
	if EconomyManager != null and EconomyManager.has_method("get_total_cps"):
		var got_cps: BigNumber = EconomyManager.get_total_cps()
		if got_cps != null and not got_cps.is_zero():
			cps = got_cps
	var calc: BigNumber = cps.mul_float(cash_mins * 60.0)
	var floor_bn: BigNumber = BigNumber.from_float(50.0 * cash_mins)
	return calc if calc.gte(floor_bn) else floor_bn


func _tick_order_countdowns() -> void:
	var meta: Node = _meta()
	if meta == null:
		return
	var orders_v: Variant = meta.get("active_orders")
	if not (orders_v is Array):
		return
	var lookup: Dictionary = {}
	for ov in orders_v as Array:
		if ov is Dictionary:
			var od: Dictionary = ov as Dictionary
			lookup[str(od.get("uid", ""))] = od

	var needs_rebuild: bool = false
	for entry_v in _order_countdown_entries:
		var entry: Dictionary = entry_v as Dictionary
		var uid: String = str(entry.get("uid", ""))
		var lbl: Label = entry.get("label") as Label
		var bar: ProgressBar = entry.get("bar") as ProgressBar
		if not is_instance_valid(lbl) or not is_instance_valid(bar):
			continue
		if not lookup.has(uid):
			needs_rebuild = true
			continue
		var od: Dictionary = lookup[uid] as Dictionary
		if bool(od.get("completed", false)):
			needs_rebuild = true
			continue
		var t_left: float = maxf(0.0, float(od.get("time_left", 0.0)))
		var max_t: float = maxf(1.0, float(entry.get("max_time", 300.0)))
		lbl.text = "⏱ %s" % CandyTheme.format_duration(t_left)
		lbl.add_theme_color_override("font_color", CandyTheme.RED_WARN if t_left < 60.0 else CandyTheme.COCOA_SOFT)
		bar.max_value = max_t
		bar.value = clampf(t_left, 0.0, max_t)
		if t_left <= 0.0:
			needs_rebuild = true
	if needs_rebuild:
		_schedule_refresh()


# ==============================================================================
# Tab 2: 每日目标 (Daily 5 Goals + 0..100 Activity Milestones)
# ==============================================================================

func _build_daily_tab(meta: Node) -> void:
	var status: Dictionary = {}
	if meta.has_method("get_daily_goals_status"):
		var res_v: Variant = meta.call("get_daily_goals_status")
		if res_v is Dictionary:
			status = res_v as Dictionary

	var points: int = clampi(int(status.get("points", 0)), 0, 100)
	var goals: Array = status.get("goals", []) as Array if (status.get("goals", []) is Array) else []
	var milestones: Array = status.get("milestones", []) as Array if (status.get("milestones", []) is Array) else []
	_lbl_sub_banner.text = "☀️ 今日活跃度：%d / 100  ·  点亮宝箱领取星星糖与券！" % points

	# Activity Milestone Card (0..100 + 4 clickable chests 20/50/80/100)
	var mile_card := PanelContainer.new()
	mile_card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.4), CandyTheme.COCOA, 3, 20, 4, 14, 12))
	_content_vbox.add_child(mile_card)

	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 8)
	mile_card.add_child(mvb)

	var m_head := HBoxContainer.new()
	mvb.add_child(m_head)
	var m_title := CandyTheme.make_label("🌟 每日活跃度宝箱（0 ~ 100）", 17, CandyTheme.COCOA_DARK)
	m_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_head.add_child(m_title)
	m_head.add_child(CandyTheme.make_label("%d / 100 活跃" % points, 15, Color("#B87320")))

	var act_bar := _make_styled_progress_bar(float(points), 100.0, CandyTheme.STAR_GOLD)
	act_bar.custom_minimum_size = Vector2(0, 18)
	mvb.add_child(act_bar)

	# 4 Milestone Chest Buttons
	var chest_hb := HBoxContainer.new()
	chest_hb.add_theme_constant_override("separation", 8)
	mvb.add_child(chest_hb)

	var default_thresholds: Array = [20, 50, 80, 100]
	var ms_list: Array = milestones
	if ms_list.is_empty():
		for th_v in default_thresholds:
			var th: int = int(th_v)
			ms_list.append({"id": "ms_%d" % th, "threshold": th, "claimed": false, "rewards": []})

	for idx in range(ms_list.size()):
		var mv: Variant = ms_list[idx]
		if not (mv is Dictionary):
			continue
		var md: Dictionary = mv as Dictionary
		var ms_id: String = str(md.get("id", "ms_%d" % idx))
		var threshold: int = int(md.get("points_required", md.get("target_points", md.get("threshold", md.get("points", default_thresholds[mini(idx, 3)])))))
		var is_claimed: bool = bool(md.get("claimed", false))
		var is_reached: bool = bool(md.get("reached", points >= threshold))
		var can_claim: bool = is_reached and (not is_claimed)
		var ms_rew_s: String = _format_rewards_compact(md.get("rewards", md.get("reward", [])))

		var btn_ms := Button.new()
		btn_ms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn_ms.custom_minimum_size = Vector2(0, 68)
		if is_claimed:
			btn_ms.text = "✅ %d分\n已领取" % threshold
			btn_ms.disabled = true
			CandyTheme.style_button(btn_ms, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 13)
		elif can_claim:
			btn_ms.text = "🎁 %d分\n%s" % [threshold, ms_rew_s if not ms_rew_s.is_empty() else "点我领取!"]
			CandyTheme.style_button(btn_ms, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 13)
			btn_ms.pressed.connect(func() -> void:
				var m: Node = _meta()
				if m != null and m.has_method("claim_daily_milestone"):
					var ok: bool = bool(m.call("claim_daily_milestone", ms_id))
					if ok:
						CandyTheme.play_sfx("reward")
						refresh_view()
			)
		else:
			btn_ms.text = "🔒 %d分\n%s" % [threshold, ms_rew_s if not ms_rew_s.is_empty() else "活跃宝箱"]
			btn_ms.disabled = true
			CandyTheme.style_button(btn_ms, CandyTheme.CREAM, CandyTheme.COCOA_SOFT, 14, 2, 12)
		chest_hb.add_child(btn_ms)

	# 5 Daily Goal Rows
	if goals.is_empty():
		_add_empty_notice("☀️ 今日暂无每日目标，明天再来看看吧～")
		return

	for gv in goals:
		if not (gv is Dictionary):
			continue
		var gd: Dictionary = gv as Dictionary
		_add_daily_goal_row(gd)


func _add_daily_goal_row(gd: Dictionary) -> void:
	var goal_id: String = str(gd.get("id", ""))
	var desc_s: String = str(gd.get("desc", gd.get("title", "今日小目标")))
	var target_v: float = maxf(1.0, float(gd.get("target", 1.0)))
	var current_v: float = float(gd.get("current", 0.0))
	var pts_add: int = int(gd.get("points", gd.get("activity_points", 20)))
	var is_claimed: bool = bool(gd.get("claimed", false))
	var is_done: bool = bool(gd.get("done", false)) or (current_v >= target_v)
	var nav_panel: String = str(gd.get("nav_panel", ""))
	var rewards_v: Variant = gd.get("rewards", gd.get("reward", []))

	var card := PanelContainer.new()
	var bg: Color = CandyTheme.GREEN_SOFT.lerp(CandyTheme.CREAM, 0.35) if (is_done and not is_claimed) else (CandyTheme.MINT.lerp(CandyTheme.CREAM, 0.5) if is_claimed else CandyTheme.WHITE)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	hb.add_child(vb)

	var head_hb := HBoxContainer.new()
	head_hb.add_theme_constant_override("separation", 6)
	vb.add_child(head_hb)

	var lbl_d := CandyTheme.make_label(desc_s, 15, CandyTheme.COCOA_DARK)
	lbl_d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_hb.add_child(lbl_d)

	var pt_pill := PanelContainer.new()
	pt_pill.add_theme_stylebox_override("panel", CandyTheme.make_pill_style(CandyTheme.STAR_YELLOW, CandyTheme.COCOA, 2, 8, 2))
	head_hb.add_child(pt_pill)
	pt_pill.add_child(CandyTheme.make_label("+%d活跃" % pts_add, 12, CandyTheme.COCOA_DARK))

	var pb_hb := HBoxContainer.new()
	pb_hb.add_theme_constant_override("separation", 8)
	vb.add_child(pb_hb)

	var pb := _make_styled_progress_bar(minf(current_v, target_v), target_v, CandyTheme.GREEN_MATCH if is_done else CandyTheme.PINK_DEEP)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb_hb.add_child(pb)
	pb_hb.add_child(CandyTheme.make_label("%s / %s" % [_fmt_num(minf(current_v, target_v)), _fmt_num(target_v)], 12, CandyTheme.COCOA_SOFT))

	var rew_s: String = _format_rewards(rewards_v)
	if not rew_s.is_empty():
		var lbl_r := CandyTheme.make_label("🎁 %s" % rew_s, 12, CandyTheme.COCOA_SOFT)
		lbl_r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lbl_r)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(100, 42)
	if is_claimed:
		btn.text = "✅ 已领"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 14)
	elif is_done:
		btn.text = "🎁 领取"
		CandyTheme.style_button(btn, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_daily_goal"):
				var ok: bool = bool(m.call("claim_daily_goal", goal_id))
				if ok:
					CandyTheme.play_sfx("reward")
					refresh_view()
		)
	elif not nav_panel.is_empty():
		btn.text = "前往 ➜"
		CandyTheme.style_button(btn, CandyTheme.SKY, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			CandyTheme.play_sfx("click")
			navigate_requested.emit(nav_panel)
		)
	else:
		btn.text = "进行中"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 13)
	hb.add_child(btn)


# ==============================================================================
# Tab 3: 成就里程碑 (15 Achievements)
# ==============================================================================

func _build_achievements_tab(meta: Node) -> void:
	var achs: Array = []
	if meta.has_method("get_achievements_status"):
		var res_v: Variant = meta.call("get_achievements_status")
		if res_v is Array:
			achs = res_v as Array

	var claimed_cnt: int = 0
	var claimable_cnt: int = 0
	var ordered_claimable: Array = []
	var ordered_progress: Array = []
	var ordered_claimed: Array = []

	for av in achs:
		if not (av is Dictionary):
			continue
		var ad: Dictionary = av as Dictionary
		var is_claimed: bool = bool(ad.get("claimed", false))
		var target_v: float = maxf(1.0, float(ad.get("target", 1.0)))
		var current_v: float = float(ad.get("current", 0.0))
		var is_done: bool = bool(ad.get("done", false)) or (current_v >= target_v)
		if is_claimed:
			claimed_cnt += 1
			ordered_claimed.append(ad)
		elif is_done:
			claimable_cnt += 1
			ordered_claimable.append(ad)
		else:
			ordered_progress.append(ad)

	_lbl_sub_banner.text = "🏆 成就里程碑：已达成 %d / %d  ·  待领取 %d 项" % [claimed_cnt + claimable_cnt, achs.size(), claimable_cnt]

	var sorted_list: Array = []
	sorted_list.append_array(ordered_claimable)
	sorted_list.append_array(ordered_progress)
	sorted_list.append_array(ordered_claimed)

	if sorted_list.is_empty():
		_add_empty_notice("🏆 成就里程碑正在筹备中，敬请期待！")
		return

	for ad_v in sorted_list:
		var ad: Dictionary = ad_v as Dictionary
		_add_achievement_row(ad)


func _add_achievement_row(ad: Dictionary) -> void:
	var ach_id: String = str(ad.get("id", ""))
	var title_s: String = str(ad.get("name", ad.get("title", "糖果里程碑")))
	var desc_s: String = str(ad.get("desc", ad.get("description", "")))
	var target_v: float = maxf(1.0, float(ad.get("target", 1.0)))
	var current_v: float = float(ad.get("current", 0.0))
	var is_claimed: bool = bool(ad.get("claimed", false))
	var is_done: bool = bool(ad.get("done", false)) or (current_v >= target_v)
	var rewards_v: Variant = ad.get("rewards", ad.get("reward", []))

	var card := PanelContainer.new()
	var bg: Color = CandyTheme.STAR_YELLOW.lerp(CandyTheme.CREAM, 0.35) if (is_done and not is_claimed) else (CandyTheme.LAVENDER.lerp(CandyTheme.CREAM, 0.65) if is_claimed else CandyTheme.WHITE)
	card.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(bg, Color("#C98924") if (is_done and not is_claimed) else CandyTheme.COCOA, 3, 18, 3, 12, 10))
	_content_vbox.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var icon_pill := PanelContainer.new()
	icon_pill.custom_minimum_size = Vector2(46, 46)
	icon_pill.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.STAR_GOLD if is_done else CandyTheme.CREAM_ALT, CandyTheme.COCOA, 2, 14, 1, 0, 0))
	hb.add_child(icon_pill)
	icon_pill.add_child(CandyTheme.make_label("🏆" if is_done else "🎖️", 22, CandyTheme.COCOA_DARK, HORIZONTAL_ALIGNMENT_CENTER))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 4)
	hb.add_child(vb)

	var lbl_t := CandyTheme.make_label(title_s, 15, CandyTheme.COCOA_DARK)
	lbl_t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_t)

	if not desc_s.is_empty():
		var lbl_d := CandyTheme.make_label(desc_s, 12, CandyTheme.COCOA_SOFT)
		lbl_d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(lbl_d)

	var pb_hb := HBoxContainer.new()
	pb_hb.add_theme_constant_override("separation", 8)
	vb.add_child(pb_hb)

	var pb := _make_styled_progress_bar(minf(current_v, target_v), target_v, CandyTheme.LAVENDER_DEEP if is_claimed else (CandyTheme.GREEN_MATCH if is_done else CandyTheme.PINK_DEEP))
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb_hb.add_child(pb)
	pb_hb.add_child(CandyTheme.make_label("%s / %s" % [_fmt_num(minf(current_v, target_v)), _fmt_num(target_v)], 12, CandyTheme.COCOA_SOFT))

	var lbl_r := CandyTheme.make_label("奖励：%s" % _format_rewards(rewards_v), 12, Color("#7E5CC2"))
	lbl_r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lbl_r)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 42)
	if is_claimed:
		btn.text = "已达成"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.MINT, CandyTheme.COCOA_SOFT, 14, 2, 13)
	elif is_done:
		btn.text = "领取奖励"
		CandyTheme.style_button(btn, CandyTheme.STAR_GOLD, CandyTheme.COCOA_DARK, 14, 3, 14)
		btn.pressed.connect(func() -> void:
			var m: Node = _meta()
			if m != null and m.has_method("claim_achievement"):
				var ok: bool = bool(m.call("claim_achievement", ach_id))
				if ok:
					CandyTheme.play_sfx("reward")
					refresh_view()
		)
	else:
		btn.text = "未达成"
		btn.disabled = true
		CandyTheme.style_button(btn, CandyTheme.CREAM_DEEP, CandyTheme.COCOA_SOFT, 14, 2, 13)
	hb.add_child(btn)


# ==============================================================================
# Shared UI & Formatting Helpers
# ==============================================================================

func _make_styled_progress_bar(val: float, max_val: float, fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = maxf(0.001, max_val)
	pb.value = clampf(val, 0.0, pb.max_value)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 14)
	pb.add_theme_stylebox_override("background", CandyTheme.make_panel_style(CandyTheme.CREAM_DEEP, CandyTheme.COCOA, 2, 8, 0, 2, 2))
	pb.add_theme_stylebox_override("fill", CandyTheme.make_panel_style(fill_col, Color.TRANSPARENT, 0, 6, 0, 0, 0))
	return pb


func _add_empty_notice(msg: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", CandyTheme.make_panel_style(CandyTheme.CREAM_ALT, CandyTheme.COCOA_SOFT, 2, 18, 0, 16, 20))
	_content_vbox.add_child(p)
	var lbl := CandyTheme.make_label(msg, 15, CandyTheme.COCOA_SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(lbl)


func _fmt_num(v: float) -> String:
	if v >= 1000000.0:
		return "%.1fM" % (v / 1000000.0)
	if v >= 10000.0:
		return "%.1fk" % (v / 1000.0)
	return str(int(round(v)))


func _format_rewards(rewards_v: Variant) -> String:
	var list: Array = []
	if rewards_v is Array:
		list = rewards_v as Array
	elif rewards_v is Dictionary:
		list = [rewards_v]
	if list.is_empty():
		return "惊喜糖果礼盒"
	var parts: Array = []
	for rv in list:
		if rv is Dictionary:
			parts.append(_format_single_reward(rv as Dictionary))
	return " · ".join(parts)


func _format_rewards_compact(rewards_v: Variant) -> String:
	var list: Array = []
	if rewards_v is Array:
		list = rewards_v as Array
	elif rewards_v is Dictionary:
		list = [rewards_v]
	if list.is_empty():
		return ""
	var first_v: Variant = list[0]
	if first_v is Dictionary:
		return _format_single_reward(first_v as Dictionary)
	return ""


func _format_single_reward(r: Dictionary) -> String:
	var rtype: String = str(r.get("type", ""))
	var amt_v: Variant = r.get("amount", r.get("value", 1))
	var rid: String = str(r.get("id", ""))
	match rtype:
		"star_candy":
			return "★星星糖×%d" % int(amt_v)
		"sweetness":
			return "♡甜蜜值×%d" % int(amt_v)
		"decor_points":
			return "✿装饰点×%d" % int(amt_v)
		"sugar_crystal":
			return "◈糖晶×%d" % int(amt_v)
		"gacha_ticket":
			return "◆扭蛋券×%d" % int(amt_v)
		"divination_ticket":
			return "✦占卜券×%d" % int(amt_v)
		"arcade_ticket":
			return "♪游乐券×%d" % int(amt_v)
		"season_xp":
			return "✿赛季经验×%d" % int(amt_v)
		"festival_tokens":
			return "◈节日代币×%d" % int(amt_v)
		"gold":
			return "金币 %s" % CandyTheme.format_big(amt_v)
		"gold_hours":
			var hrs: float = maxf(0.05, float(amt_v))
			if hrs < 1.0:
				return "%d分钟金币" % maxi(1, int(round(hrs * 60.0)))
			if absf(hrs - round(hrs)) < 0.05:
				return "%d小时金币" % int(round(hrs))
			return "%.1f小时金币" % hrs
		"gold_minutes":
			return "%d分钟金币" % maxi(1, int(round(float(amt_v))))
		"ingredient":
			return "%s×%d" % [_ingredient_cn(rid), int(amt_v)]
		"costume":
			return "限定装扮"
		"furniture":
			return "稀有家具"
		"collectible":
			return "典藏周边"
		"sweetness_buff":
			return "✦甜蜜加速Buff"
		_:
			return "%s×%s" % [rtype if not rtype.is_empty() else "礼盒", str(amt_v)]


func _ingredient_cn(id: String) -> String:
	match id:
		"sugar":
			return "砂糖"
		"cocoa":
			return "可可"
		"fruit":
			return "水果"
		"mint_petal":
			return "薄荷花瓣"
		_:
			return id
