extends Node2D
class_name TimedEventNode
## Renders all 8 adorable timed interactive eggs across the Candy Tower & Garden:
## - sugar_jar_fairy (糖罐仙子)
## - star_sprite (星星精灵)
## - little_magpie (小喜鹊)
## - cloud_balloon_bunny (云朵气球兔 — 6-tap Multi-Tap Shake coin-shower pop!)
## - bunny_gift_box (兔兔神秘礼盒)
## - rain_dew_frog (雨天糖露青蛙 — crisp PNG events/event_rain_dew_frog.png + vector fallback!)
## - season_snail (节气小蜗牛 — gliding gently along the garden path!)
## - sugar_butterfly (糖云小蝴蝶 — fluttering smoothly across the upper tower sky!)

signal claim_dialog_requested(event_uid: String, event_data: Dictionary)
signal instant_claimed(event_uid: String, rewards: Array, world_pos: Vector2)
signal balloon_shaken(event_uid: String, tap_count: int, max_taps: int, world_pos: Vector2)

const BALLOON_MAX_TAPS := 6

var event_uid: String = ""
var event_id: String = "sugar_jar_fairy"
var event_data: Dictionary = {}
var event_def: Dictionary = {}

var display_name: String = "糖罐仙子"
var total_duration: float = 35.0
var remaining_sec: float = 35.0
var allow_ad_double: bool = true
var tap_count: int = 0

var _time: float = 0.0
var _base_pos: Vector2 = Vector2.ZERO
var _pop_scale: float = 0.05
var _shake_timer: float = 0.0
var _claimed: bool = false
var _name_label: Label = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ensure_label()
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_pop_scale", 1.0, 0.36)
	queue_redraw()


func _ensure_label() -> void:
	_name_label = get_node_or_null("TagLabel") as Label
	if _name_label == null:
		_name_label = Label.new()
		_name_label.name = "TagLabel"
		add_child(_name_label)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-58.0, 35.0)
	_name_label.size = Vector2(116.0, 20.0)
	_name_label.z_index = 2
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ls: LabelSettings = LabelSettings.new()
	ls.font_size = 11
	ls.font_color = CandyDraw.OUTLINE_DARK
	ls.outline_color = Color(1.0, 0.99, 0.95, 0.9)
	ls.outline_size = 1
	_name_label.label_settings = ls


func setup(p_event_instance: Dictionary, p_anchor_pos: Vector2) -> void:
	event_data = p_event_instance.duplicate(true)
	event_uid = str(p_event_instance.get("uid", p_event_instance.get("event_uid", "")))
	event_id = str(p_event_instance.get("event_id", p_event_instance.get("id", "sugar_jar_fairy")))
	_base_pos = p_anchor_pos
	position = _base_pos
	tap_count = 0

	event_def = _lookup_event_def(event_id)
	display_name = str(event_def.get("name", p_event_instance.get("name", _default_cn_name(event_id))))
	total_duration = maxf(1.0, float(p_event_instance.get("duration", event_def.get("stay_duration_sec", 35.0))))
	remaining_sec = float(p_event_instance.get("remaining_sec", p_event_instance.get("time_left", total_duration)))
	allow_ad_double = bool(event_def.get("allow_ad_double", event_id != "cloud_balloon_bunny"))

	if _name_label != null:
		_name_label.text = display_name
	queue_redraw()


func _lookup_event_def(id: String) -> Dictionary:
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if dr != null:
		if dr.has_method("get_event_def"):
			var d: Variant = dr.call("get_event_def", id)
			if d is Dictionary and not (d as Dictionary).is_empty():
				return d as Dictionary
		var ev_data: Variant = dr.get("events_data")
		if ev_data is Dictionary:
			var arr: Variant = (ev_data as Dictionary).get("events", [])
			if arr is Array:
				for item_v in arr:
					if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == id:
						return item_v as Dictionary
	return {}


func _default_cn_name(id: String) -> String:
	match id:
		"sugar_jar_fairy":
			return "糖罐仙子"
		"star_sprite":
			return "星星精灵"
		"little_magpie":
			return "小喜鹊"
		"cloud_balloon_bunny":
			return "云朵气球兔"
		"bunny_gift_box":
			return "兔兔神秘礼盒"
		"rain_dew_frog":
			return "雨天糖露青蛙"
		"season_snail":
			return "节气小蜗牛"
		"sugar_butterfly":
			return "糖云小蝴蝶"
		_:
			return "神秘彩蛋"


func sync_remaining(p_remaining: float) -> void:
	remaining_sec = clampf(p_remaining, 0.0, total_duration)


func is_hit(global_pos: Vector2) -> bool:
	if _claimed:
		return false
	var lp: Vector2 = to_local(global_pos)
	return lp.length() <= 48.0


func on_tapped() -> void:
	if _claimed:
		return

	# Cloud Balloon Bunny: 6-Tap Multi-Tap Shake (shakes coins on each tap 1..5, big finale pop on tap 6!)
	if event_id == "cloud_balloon_bunny":
		tap_count += 1
		_shake_timer = 0.28
		CandyDraw.play_sfx("coin_clink")
		if tap_count < BALLOON_MAX_TAPS:
			balloon_shaken.emit(event_uid, tap_count, BALLOON_MAX_TAPS, global_position)
			if _name_label != null:
				_name_label.text = "戳气球 %d/%d" % [tap_count, BALLOON_MAX_TAPS]
			var shake_tw: Tween = create_tween()
			shake_tw.tween_property(self, "_pop_scale", 1.24, 0.06).set_trans(Tween.TRANS_QUAD)
			shake_tw.tween_property(self, "_pop_scale", 0.94, 0.07)
			shake_tw.tween_property(self, "_pop_scale", 1.0 + float(tap_count) * 0.03, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			return

		# Tap 6: Final Big Joyful Pop!
		_claimed = true
		CandyDraw.play_sfx("fairy_chime")
		var rewards: Array = []
		var gm: Node = CandyDraw.get_singleton("GameManager")
		if gm != null and gm.has_method("claim_timed_event"):
			var res: Variant = gm.call("claim_timed_event", event_uid, false)
			if res is Array:
				rewards = res as Array
		instant_claimed.emit(event_uid, rewards, global_position)
		var pop_tw: Tween = create_tween()
		pop_tw.tween_property(self, "_pop_scale", 1.46, 0.12).set_trans(Tween.TRANS_BACK)
		pop_tw.tween_property(self, "_pop_scale", 0.0, 0.16)
		pop_tw.tween_callback(queue_free)
		return

	CandyDraw.play_sfx("fairy_chime")

	# Elastic anticipation bounce before opening sticker claim popover
	var bounce_tw: Tween = create_tween()
	bounce_tw.tween_property(self, "_pop_scale", 1.18, 0.08).set_trans(Tween.TRANS_QUAD)
	bounce_tw.tween_property(self, "_pop_scale", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var enriched: Dictionary = event_data.duplicate(true)
	enriched["uid"] = event_uid
	enriched["event_id"] = event_id
	enriched["name"] = display_name
	enriched["description"] = str(event_def.get("description", "一只路过的魔法小精灵送来了甜蜜礼物！"))
	enriched["allow_ad_double"] = allow_ad_double
	enriched["reward_type"] = str(event_def.get("reward_type", "gold_hours"))
	enriched["reward_value"] = event_def.get("reward_value", 1)
	claim_dialog_requested.emit(event_uid, enriched)


func _process(delta: float) -> void:
	_time += delta
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)

	# Sync live timer from GameManager if available, else tick locally
	var synced: bool = false
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not event_uid.is_empty():
		var active: Variant = gm.get("active_events")
		if active is Dictionary and (active as Dictionary).has(event_uid):
			var inst: Dictionary = (active as Dictionary)[event_uid] as Dictionary
			if inst.has("remaining_sec"):
				remaining_sec = float(inst["remaining_sec"])
				synced = true
			elif inst.has("time_left"):
				remaining_sec = float(inst["time_left"])
				synced = true
	if not synced:
		remaining_sec = maxf(0.0, remaining_sec - delta)

	# Tailored gentle motion per event species
	var drift_x: float = 0.0
	var bob_y: float = 0.0
	match event_id:
		"cloud_balloon_bunny":
			drift_x = sin(_time * 0.72) * 86.0
			bob_y = sin(_time * 3.0) * 6.0
		"sugar_butterfly":
			drift_x = sin(_time * 0.85) * 140.0
			bob_y = sin(_time * 1.75) * 18.0
		"season_snail":
			drift_x = sin(_time * 0.28) * 112.0
			bob_y = -absf(sin(_time * 3.2)) * 1.8
		"rain_dew_frog":
			drift_x = sin(_time * 1.4) * 7.0
			bob_y = -absf(sin(_time * 2.6)) * 6.0
		_:
			drift_x = sin(_time * 1.4) * 5.0
			bob_y = sin(_time * 3.0) * 6.0

	var shake_x: float = sin(_time * 58.0) * _shake_timer * 24.0 if _shake_timer > 0.0 else 0.0
	position = _base_pos + Vector2(drift_x + shake_x, bob_y)
	queue_redraw()


func _draw() -> void:
	if _pop_scale <= 0.01:
		return

	# Smooth multi-layered warm radial aura inviting player tap
	var pulse: float = 0.88 + 0.12 * sin(_time * 4.2)
	var max_aura_r: float = 44.0 * _pop_scale * pulse
	var aura_col: Color = Color(0.75, 0.96, 0.86, 1.0) if event_id == "rain_dew_frog" else Color(1.0, 0.90, 0.56, 1.0)
	for ring_i in range(8, 0, -1):
		var t: float = float(ring_i) / 8.0
		var inv: float = 1.0 - t
		var a: float = (inv * inv * 0.14 + 0.025)
		draw_circle(Vector2.ZERO, max_aura_r * t, Color(aura_col.r, aura_col.g, aura_col.b, a))

	# Circular countdown arc ring
	var ratio: float = clampf(remaining_sec / maxf(total_duration, 0.01), 0.0, 1.0)
	var ring_r: float = 35.0 * _pop_scale
	draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.55), 5.0, true)
	var ring_col: Color = CandyDraw.STAR_GOLD if ratio > 0.25 else Color("#F2798F")
	draw_arc(Vector2.ZERO, ring_r, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, ring_col, 3.6, true)

	var shake_rot: float = sin(_time * 48.0) * _shake_timer * 0.45 if _shake_timer > 0.0 else 0.0
	draw_set_transform(Vector2.ZERO, shake_rot, Vector2(_pop_scale, _pop_scale))

	# Crisp AI PNG override (supports events/<event_id>.png, events/event_<event_id>.png & icon_key!)
	var sprite_rect: Rect2 = Rect2(-35.0, -35.0, 70.0, 70.0)
	var used_png: bool = _try_draw_event_png(sprite_rect)
	if not used_png:
		match event_id:
			"sugar_jar_fairy":
				_draw_sugar_jar_fairy()
			"star_sprite":
				_draw_star_sprite()
			"little_magpie":
				_draw_little_magpie()
			"cloud_balloon_bunny":
				_draw_cloud_balloon_bunny()
			"rain_dew_frog":
				_draw_rain_dew_frog()
			"season_snail":
				_draw_season_snail()
			"sugar_butterfly":
				_draw_sugar_butterfly()
			"bunny_gift_box":
				_draw_bunny_gift_box()
			_:
				_draw_sugar_jar_fairy()

	# Multi-tap shake progress pips above cloud_balloon_bunny once tapped!
	if event_id == "cloud_balloon_bunny" and tap_count > 0:
		var dot_y: float = -44.0
		var spacing: float = 9.5
		var start_x: float = -spacing * float(BALLOON_MAX_TAPS - 1) * 0.5
		for d_i in range(BALLOON_MAX_TAPS):
			var filled: bool = d_i < tap_count
			var dcol: Color = CandyDraw.STAR_GOLD if filled else CandyDraw.CREAM
			CandyDraw.draw_circle_outlined(self, Vector2(start_x + float(d_i) * spacing, dot_y), 3.4, dcol, CandyDraw.OUTLINE, 1.4)

	# Orbiting magic sparkles
	var sp_a: float = 0.55 + 0.45 * sin(_time * 5.2)
	CandyDraw.draw_sparkle(self, Vector2(-28.0, -22.0 + sin(_time * 3.0) * 3.0), 5.8, Color(1.0, 0.98, 0.78, sp_a))
	CandyDraw.draw_sparkle(self, Vector2(27.0, -16.0 + cos(_time * 3.3) * 3.0), 4.8, Color(1.0, 0.92, 0.96, 1.0 - sp_a * 0.4))

	# Soft cream pill behind display name so it stays readable day and night
	var shown_text: String = _name_label.text if _name_label != null else display_name
	var pill_w: float = clampf(float(shown_text.length()) * 13.0 + 18.0, 74.0, 116.0)
	CandyDraw.draw_rounded_rect(self, Rect2(-pill_w * 0.5, 35.0, pill_w, 20.0), CandyDraw.CREAM, 9.5, CandyDraw.OUTLINE, 1.8, Vector2(0.0, 1.5))

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _try_draw_event_png(rect: Rect2) -> bool:
	if event_id == "rain_dew_frog":
		if CandyDraw.draw_art_override(self, "events/event_rain_dew_frog.png", rect, Color.WHITE, false, false):
			return true
	if CandyDraw.draw_art_override(self, "events/%s.png" % event_id, rect, Color.WHITE, false, false):
		return true
	var icon_key: String = str(event_def.get("icon_key", ""))
	if not icon_key.is_empty():
		if CandyDraw.draw_art_override(self, "events/%s.png" % icon_key, rect, Color.WHITE, false, false):
			return true
	return CandyDraw.draw_art_override(self, "events/event_%s.png" % event_id, rect, Color.WHITE, false, false)


func _draw_sugar_jar_fairy() -> void:
	var flap: float = sin(_time * 12.0) * 0.28
	CandyDraw.draw_ellipse_outlined(self, Vector2(-23.0, -5.0), Vector2(13.0, 7.5), Color(0.95, 0.99, 1.0, 0.88), CandyDraw.OUTLINE, 2.2, -0.35 + flap, 14)
	CandyDraw.draw_ellipse_outlined(self, Vector2(23.0, -5.0), Vector2(13.0, 7.5), Color(0.95, 0.99, 1.0, 0.88), CandyDraw.OUTLINE, 2.2, 0.35 - flap, 14)
	CandyDraw.draw_ellipse_outlined(self, Vector2(-19.0, 6.0), Vector2(8.5, 5.0), Color(0.98, 0.92, 1.0, 0.82), CandyDraw.OUTLINE, 2.0, 0.25 + flap, 12)
	CandyDraw.draw_ellipse_outlined(self, Vector2(19.0, 6.0), Vector2(8.5, 5.0), Color(0.98, 0.92, 1.0, 0.82), CandyDraw.OUTLINE, 2.0, -0.25 - flap, 12)

	CandyDraw.draw_sticker_rounded_rect(self, Rect2(-16.0, -14.0, 32.0, 34.0), Color("#FFD9E8"), 11.0, 3.5, 2.8)
	CandyDraw.draw_heart(self, Vector2(0.0, 4.0), 13.0, CandyDraw.PINK_DEEP, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_glossy_highlight(self, Vector2(-7.0, -5.0), Vector2(4.0, 2.2), -0.5, 0.82)
	CandyDraw.draw_rounded_rect(self, Rect2(-10.0, -23.0, 20.0, 10.0), CandyDraw.WOOD_LIGHT, 3.5, CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_ribbon_bow(self, Vector2(0.0, -14.0), 0.65, CandyDraw.PINK_DEEP, 2.0)


func _draw_star_sprite() -> void:
	var wave: float = sin(_time * 6.0) * 5.0
	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(-10.0, 10.0), Vector2(-24.0, 22.0 + wave), Vector2(-14.0, 28.0 + wave * 0.6), Vector2(2.0, 14.0)
	])
	draw_colored_polygon(tail, CandyDraw.LAVENDER)
	draw_polyline(PackedVector2Array([tail[0], tail[1], tail[2], tail[3]]), CandyDraw.OUTLINE, 2.2, true)

	CandyDraw.draw_star(self, Vector2.ZERO, 29.0, 15.5, CandyDraw.STICKER_WHITE, Color.TRANSPARENT, 0.0, -PI * 0.5 + sin(_time * 2.5) * 0.08)
	CandyDraw.draw_star(self, Vector2.ZERO, 24.5, 13.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.8, -PI * 0.5 + sin(_time * 2.5) * 0.08)
	draw_circle(Vector2(-5.5, -1.5), 2.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(5.5, -1.5), 2.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(-6.2, -2.2), 0.9, Color.WHITE)
	draw_circle(Vector2(4.8, -2.2), 0.9, Color.WHITE)
	draw_circle(Vector2(-9.5, 2.5), 3.0, CandyDraw.CHEEK_BLUSH)
	draw_circle(Vector2(9.5, 2.5), 3.0, CandyDraw.CHEEK_BLUSH)
	draw_arc(Vector2(0.0, 2.2), 3.2, 0.15, PI - 0.15, 8, CandyDraw.OUTLINE, 2.0, true)


func _draw_little_magpie() -> void:
	var flap: float = sin(_time * 10.5) * 0.35
	var tail: PackedVector2Array = PackedVector2Array([Vector2(14.0, 4.0), Vector2(31.0, -4.0), Vector2(28.0, 8.0)])
	draw_colored_polygon(tail, Color("#73A6D9"))
	draw_polyline(PackedVector2Array([tail[0], tail[1], tail[2], tail[0]]), CandyDraw.OUTLINE, 2.4, true)
	draw_circle(Vector2(0.0, 0.0), 23.5, CandyDraw.STICKER_WHITE)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, 1.0), Vector2(20.0, 18.0), Color("#8ABCE8"), CandyDraw.OUTLINE, 2.8)
	var belly: PackedVector2Array = CandyDraw.make_ellipse_points(Vector2(-3.0, 6.0), Vector2(12.5, 11.0), 16)
	draw_colored_polygon(belly, Color.WHITE)
	CandyDraw.draw_ellipse_outlined(self, Vector2(8.0, 0.0), Vector2(11.0, 6.5), Color("#6B9ED4"), CandyDraw.OUTLINE, 2.4, -0.3 + flap, 14)
	draw_circle(Vector2(-8.0, -4.0), 2.8, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(-8.8, -4.8), 1.0, Color.WHITE)
	draw_circle(Vector2(-4.0, 1.5), 3.4, CandyDraw.CHEEK_BLUSH)
	var beak: PackedVector2Array = PackedVector2Array([Vector2(-17.0, -3.0), Vector2(-26.0, 0.0), Vector2(-17.0, 3.0)])
	draw_colored_polygon(beak, CandyDraw.STAR_GOLD)
	draw_polyline(PackedVector2Array([beak[0], beak[1], beak[2], beak[0]]), CandyDraw.OUTLINE, 2.0, true)
	draw_line(Vector2(-24.0, 1.0), Vector2(-24.0, 16.0), CandyDraw.OUTLINE, 1.8, true)
	CandyDraw.draw_star(self, Vector2(-24.0, 21.0), 8.0, 3.8, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.8)


func _draw_cloud_balloon_bunny() -> void:
	CandyDraw.draw_cloud_puff(self, Vector2(0.0, -16.0), 54.0, 28.0, Color.WHITE, CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_ribbon_bow(self, Vector2(0.0, -2.0), 0.72, CandyDraw.PINK_SOFT, 2.0)
	draw_line(Vector2(-10.0, -2.0), Vector2(-8.0, 12.0), CandyDraw.OUTLINE, 2.0, true)
	draw_line(Vector2(10.0, -2.0), Vector2(8.0, 12.0), CandyDraw.OUTLINE, 2.0, true)
	CandyDraw.draw_ellipse_outlined(self, Vector2(-4.5, 4.0), Vector2(3.0, 7.0), Color.WHITE, CandyDraw.OUTLINE, 2.0, -0.18, 10)
	CandyDraw.draw_ellipse_outlined(self, Vector2(4.5, 4.0), Vector2(3.0, 7.0), Color.WHITE, CandyDraw.OUTLINE, 2.0, 0.18, 10)
	CandyDraw.draw_circle_outlined(self, Vector2(0.0, 11.0), 8.0, Color.WHITE, CandyDraw.OUTLINE, 2.2)
	draw_circle(Vector2(-3.0, 10.0), 1.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(3.0, 10.0), 1.4, CandyDraw.OUTLINE_DARK)
	CandyDraw.draw_rounded_rect(self, Rect2(-12.0, 13.0, 24.0, 14.0), CandyDraw.WOOD_LIGHT, 5.0, CandyDraw.OUTLINE, 2.4)
	draw_line(Vector2(-10.0, 20.0), Vector2(10.0, 20.0), CandyDraw.OUTLINE, 1.6, true)


func _draw_rain_dew_frog() -> void:
	# Chubby mint-pastel Rain Dew Frog holding a curved leaf umbrella with sparkling dewdrop
	draw_line(Vector2(10.0, 12.0), Vector2(12.0, -20.0), CandyDraw.OUTLINE, 2.8, true)
	CandyDraw.draw_ellipse_outlined(self, Vector2(8.0, -20.0), Vector2(21.0, 10.0), Color("#7DCB92"), CandyDraw.OUTLINE, 2.6, -0.15, 18)
	draw_line(Vector2(-9.0, -18.0), Vector2(24.0, -22.0), Color("#58A66E"), 1.8, true)
	# Glistening sugar dewdrop dangling from leaf tip
	CandyDraw.draw_circle_outlined(self, Vector2(-11.0, -10.0 + sin(_time * 4.0) * 1.5), 3.5, Color("#BEEFFF"), CandyDraw.OUTLINE, 1.6)
	# Plump mint frog body & big round eye bumps
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, 8.0), Vector2(18.5, 14.5), Color("#9CE0B2"), CandyDraw.OUTLINE, 2.8)
	var belly: PackedVector2Array = CandyDraw.make_ellipse_points(Vector2(0.0, 12.0), Vector2(12.0, 8.0), 14)
	draw_colored_polygon(belly, CandyDraw.CREAM)
	CandyDraw.draw_circle_outlined(self, Vector2(-8.5, -4.0), 6.2, Color("#9CE0B2"), CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_circle_outlined(self, Vector2(8.5, -4.0), 6.2, Color("#9CE0B2"), CandyDraw.OUTLINE, 2.4)
	draw_circle(Vector2(-8.5, -4.0), 2.5, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(8.5, -4.0), 2.5, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(-9.3, -4.8), 1.0, Color.WHITE)
	draw_circle(Vector2(7.7, -4.8), 1.0, Color.WHITE)
	draw_circle(Vector2(-11.5, 4.5), 3.0, CandyDraw.CHEEK_BLUSH)
	draw_circle(Vector2(11.5, 4.5), 3.0, CandyDraw.CHEEK_BLUSH)
	draw_arc(Vector2(0.0, 4.0), 4.0, 0.15, PI - 0.15, 8, CandyDraw.OUTLINE, 2.0, true)
	# Tiny golden crown / sweetness heart charm
	CandyDraw.draw_heart(self, Vector2(0.0, 12.5), 8.5, CandyDraw.PINK_DEEP, CandyDraw.OUTLINE, 1.4)


func _draw_season_snail() -> void:
	# Cozy cream snail with adorable bobbing eyestalks & spiral golden-pink candy shell
	var face_x: float = 1.0 if cos(_time * 0.28) >= 0.0 else -1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(face_x, 1.0))
	# Soft cream snail body
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, 14.0), Vector2(24.0, 9.5), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.6)
	CandyDraw.draw_circle_outlined(self, Vector2(18.0, 6.0), 9.0, CandyDraw.CREAM, CandyDraw.OUTLINE, 2.6)
	# Cute eyestalks
	draw_line(Vector2(16.0, -2.0), Vector2(15.0, -12.0), CandyDraw.OUTLINE, 2.2, true)
	draw_line(Vector2(22.0, -2.0), Vector2(24.0, -11.0), CandyDraw.OUTLINE, 2.2, true)
	CandyDraw.draw_circle_outlined(self, Vector2(15.0, -13.0), 3.4, CandyDraw.CREAM, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_circle_outlined(self, Vector2(24.0, -12.0), 3.4, CandyDraw.CREAM, CandyDraw.OUTLINE, 1.8)
	draw_circle(Vector2(15.5, -13.0), 1.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(24.5, -12.0), 1.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(21.0, 8.0), 2.6, CandyDraw.CHEEK_BLUSH)
	# Spiral candy-petal shell
	CandyDraw.draw_circle_outlined(self, Vector2(-5.0, -2.0), 17.0, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.8)
	CandyDraw.draw_circle_outlined(self, Vector2(-5.0, -2.0), 11.5, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.0)
	draw_arc(Vector2(-5.0, -2.0), 6.2, 0.0, PI * 1.65, 14, CandyDraw.OUTLINE, 2.2, true)
	CandyDraw.draw_glossy_highlight(self, Vector2(-11.0, -9.0), Vector2(4.2, 2.2), -0.45, 0.72)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sugar_butterfly() -> void:
	# Shimmering pastel lavender-pink sugar-frosted butterfly flapping across the sky!
	var flap_scale: float = 0.45 + 0.55 * absf(sin(_time * 10.5))
	# Upper & lower frosted wings
	CandyDraw.draw_ellipse_outlined(self, Vector2(-16.0 * flap_scale, -7.0), Vector2(16.0 * flap_scale, 13.0), CandyDraw.LAVENDER, CandyDraw.OUTLINE, 2.6, -0.35, 16)
	CandyDraw.draw_ellipse_outlined(self, Vector2(16.0 * flap_scale, -7.0), Vector2(16.0 * flap_scale, 13.0), CandyDraw.LAVENDER, CandyDraw.OUTLINE, 2.6, 0.35, 16)
	CandyDraw.draw_ellipse_outlined(self, Vector2(-12.0 * flap_scale, 9.0), Vector2(11.5 * flap_scale, 9.5), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.4, 0.28, 14)
	CandyDraw.draw_ellipse_outlined(self, Vector2(12.0 * flap_scale, 9.0), Vector2(11.5 * flap_scale, 9.5), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.4, -0.28, 14)
	# Pearl sugar spots on wings
	draw_circle(Vector2(-17.0 * flap_scale, -9.0), 3.6 * flap_scale, Color("#FFF9EE"))
	draw_circle(Vector2(17.0 * flap_scale, -9.0), 3.6 * flap_scale, Color("#FFF9EE"))
	# Cute plump body & curled antennae
	draw_line(Vector2(-2.0, -12.0), Vector2(-7.0, -21.0), CandyDraw.OUTLINE, 2.0, true)
	draw_line(Vector2(2.0, -12.0), Vector2(7.0, -21.0), CandyDraw.OUTLINE, 2.0, true)
	CandyDraw.draw_circle_outlined(self, Vector2(-7.0, -21.0), 2.4, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.4)
	CandyDraw.draw_circle_outlined(self, Vector2(7.0, -21.0), 2.4, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.4)
	CandyDraw.draw_ellipse_outlined(self, Vector2(0.0, 2.0), Vector2(5.5, 13.5), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.4)
	draw_circle(Vector2(-2.0, -4.0), 1.4, CandyDraw.OUTLINE_DARK)
	draw_circle(Vector2(2.0, -4.0), 1.4, CandyDraw.OUTLINE_DARK)


func _draw_bunny_gift_box() -> void:
	# Adorable pastel pink gift box with cream bunny ears peeking above golden bow!
	var wiggle: float = sin(_time * 4.2) * 0.06
	draw_set_transform(Vector2.ZERO, wiggle, Vector2.ONE)
	CandyDraw.draw_ellipse_outlined(self, Vector2(-8.0, -22.0), Vector2(5.0, 11.5), Color.WHITE, CandyDraw.OUTLINE, 2.4, -0.22, 12)
	CandyDraw.draw_ellipse_outlined(self, Vector2(8.0, -22.0), Vector2(5.0, 11.5), Color.WHITE, CandyDraw.OUTLINE, 2.4, 0.22, 12)
	var in_l: PackedVector2Array = CandyDraw.make_ellipse_points(Vector2(-8.0, -21.0), Vector2(2.4, 6.5), 10, -0.22)
	var in_r: PackedVector2Array = CandyDraw.make_ellipse_points(Vector2(8.0, -21.0), Vector2(2.4, 6.5), 10, 0.22)
	draw_colored_polygon(in_l, CandyDraw.PINK_SOFT)
	draw_colored_polygon(in_r, CandyDraw.PINK_SOFT)
	# Gift box body + lid + golden cross ribbon
	CandyDraw.draw_sticker_rounded_rect(self, Rect2(-20.0, -6.0, 40.0, 28.0), CandyDraw.PINK_SOFT, 8.0, 3.0, 2.6)
	CandyDraw.draw_rounded_rect(self, Rect2(-23.0, -14.0, 46.0, 11.0), CandyDraw.PINK_DEEP, 5.5, CandyDraw.OUTLINE, 2.6)
	draw_rect(Rect2(-4.5, -13.0, 9.0, 34.0), CandyDraw.STAR_YELLOW, true)
	draw_line(Vector2(-4.5, -13.0), Vector2(-4.5, 21.0), CandyDraw.OUTLINE, 1.8)
	draw_line(Vector2(4.5, -13.0), Vector2(4.5, 21.0), CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_ribbon_bow(self, Vector2(0.0, -14.0), 0.85, CandyDraw.STAR_GOLD, 2.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
