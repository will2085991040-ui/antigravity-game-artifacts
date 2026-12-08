extends Node2D
class_name BunnyActor
## Ultra-kawaii hand-drawn living bunny actor:
## - Crisp AI PNG sprite support + procedural blinking/ears fallback
## - 4-state autonomous AI: WORKING, DELIVERING (carrying glowing candy basket),
##   WALKING_TO_REST -> RESTING (nap Zzz / bounce / sway / music ♪ / soak steam),
##   and INTERACTING (tap mood bubble / Camera Bubble / Gift Box & Play Toy bubbles)
## - Up to 2 trailing Mini-Pet Companions (ground hopping & air floating!) with
##   crisp AI PNGs (pet_mochi_duckling, pet_sugar_hedgehog) + 14 cute procedural sprites!

signal bunny_clicked(bunny_uid: String)
signal camera_bubble_clicked(bunny_uid: String)
signal gift_bubble_clicked(bunny_uid: String)
signal play_bubble_clicked(bunny_uid: String)
signal rest_visit_finished(bunny_uid: String, rest_uid: String)

enum AIState {
	WORKING,
	DELIVERING,
	WALKING_TO_REST,
	RESTING,
	INTERACTING,
}

const BUNNY_RIG_SCENE_PATH := "res://scenes/bunnies/bunny_rig.tscn"
const PNG_DRAW_SIZE := Vector2(70.0, 70.0)
const PET_PNG_SIZE := Vector2(36.0, 36.0)
const MOOD_LINES: Array = [
	"好甜呀~",
	"加油熬糖!",
	"香喷喷哒♪",
	"糖果做好啦!",
	"贴贴兔兔♡",
]
const REST_MOOD_LINES: Array = [
	"呼呼大睡中~",
	"软绵绵好舒服♡",
	"甜蜜能量满满✦",
	"哼哼小曲儿♪",
]

var bunny_uid: String = ""
var bunny_data: Dictionary = {}
var breed_def: Dictionary = {}

var fur_color: Color = Color("#FFF9F2")
var ear_inner_color: Color = CandyDraw.PINK_SOFT
var blush_color: Color = CandyDraw.CHEEK_BLUSH
var accent_color: Color = CandyDraw.PINK_DEEP
var ear_style: String = "upright" # "upright" or "floppy"
var rarity: String = "common"
var bunny_name: String = "奶糖兔"
var breed_id: String = "cream_lop"

var is_working: bool = true
var work_speed_mult: float = 1.0
var show_camera_bubble: bool = false
var show_gift_bubble: bool = false
var show_play_bubble: bool = false

# 4-State Autonomous AI properties
var ai_state: int = AIState.WORKING
var home_pos: Vector2 = Vector2.ZERO
var delivery_target_x: float = 136.0
var is_ingredient_station: bool = false

var _ai_initialized: bool = false
var _facing_dir: float = 1.0 # 1.0 = right, -1.0 = left
var _hop_phase: float = 0.0
var _carrying_candy: bool = false
var _basket_color: Color = CandyDraw.PINK_SOFT
var _delivery_cooldown: float = 14.0
var _delivery_leg: int = 0 # 0 = to master, 1 = returning home
var _delivery_pause: float = 0.0
var _delivery_dest_x: float = 136.0

var _rest_uid: String = ""
var _rest_target_pos: Vector2 = Vector2.ZERO
var _rest_anim_style: String = "nap"
var _rest_timer: float = 0.0
var _rest_fx_timer: float = 0.0
var _rest_heart_timer: float = 0.0
var _returning_from_rest: bool = false

var _interact_timer: float = 0.0
var _prev_state_before_interact: int = AIState.WORKING
var _emitting_action_signal: bool = false

# Trailing Mini-Pet Companions (up to 2)
var _equipped_pets: Array = [] # [{id, motion, color, accent, art_path, rarity}]
var _pet_parent_positions: Array = [] # [Vector2, ...] in parent coordinate space
var _pet_velocities: Array = [] # [float, ...] speed magnitude for hop animation

# Visual & Juice state
var _time: float = 0.0
var _phase_offset: float = 0.0
var _blink_timer: float = 2.8
var _blink_duration: float = 0.0
var _happy_timer: float = 0.0
var _mood_timer: float = 0.0
var _mood_bubble_scale: float = 0.0
var _mood_text: String = ""
var _mood_index: int = 0
var _jump_offset_y: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _jump_tween: Tween = null
var _mood_tween: Tween = null
var _bubble_scale: float = 0.0
var _gift_bubble_scale: float = 0.0
var _play_bubble_scale: float = 0.0
var _hearts: Array = [] # [{pos, vel, age, max_age, size, color, phase}]
var _rest_fx: Array = [] # [{pos, vel, age, max_age, kind, size, color, phase}]
var _name_label: Label = null
var _bunny_rig: BunnyRig = null
var _fx_overlay: Node2D = null
var _rig_scene: PackedScene = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_phase_offset = randf() * TAU
	_blink_timer = randf_range(2.2, 4.6)
	_mood_index = randi() % MOOD_LINES.size()
	_delivery_cooldown = randf_range(12.0, 20.0)
	_ensure_bunny_rig()
	_ensure_fx_overlay()
	_ensure_name_label()

	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null:
		if sb.has_signal("bunny_updated") and not sb.is_connected("bunny_updated", _on_bunny_updated):
			sb.connect("bunny_updated", _on_bunny_updated)
		if sb.has_signal("pet_updated") and not sb.is_connected("pet_updated", _on_pet_updated):
			sb.connect("pet_updated", _on_pet_updated)

	var meta: Node = CandyDraw.get_singleton("MetaSystemsManager")
	if meta != null and meta.has_signal("costumes_updated"):
		if not meta.is_connected("costumes_updated", _on_costumes_updated):
			meta.connect("costumes_updated", _on_costumes_updated)

	_sync_bunny_rig()
	_queue_all_redraws()


func _ensure_bunny_rig() -> void:
	if _bunny_rig != null and is_instance_valid(_bunny_rig):
		return
	_bunny_rig = get_node_or_null("BunnyRig") as BunnyRig
	if _bunny_rig == null:
		if _rig_scene == null and ResourceLoader.exists(BUNNY_RIG_SCENE_PATH):
			var loaded: Resource = ResourceLoader.load(BUNNY_RIG_SCENE_PATH)
			if loaded is PackedScene:
				_rig_scene = loaded as PackedScene
		if _rig_scene != null:
			_bunny_rig = _rig_scene.instantiate() as BunnyRig
		if _bunny_rig == null:
			_bunny_rig = BunnyRig.new()
		_bunny_rig.name = "BunnyRig"
		add_child(_bunny_rig)
	_bunny_rig.z_index = 1
	_bunny_rig.enable_built_in_rest_fx = false
	_bunny_rig.show_ground_shadow = true
	if not bunny_uid.is_empty() or not bunny_data.is_empty():
		_bunny_rig.setup(bunny_uid, bunny_data)


func _ensure_fx_overlay() -> void:
	if _fx_overlay != null and is_instance_valid(_fx_overlay):
		return
	_fx_overlay = get_node_or_null("FxOverlay") as Node2D
	if _fx_overlay == null:
		_fx_overlay = Node2D.new()
		_fx_overlay.name = "FxOverlay"
		add_child(_fx_overlay)
	_fx_overlay.z_index = 6
	_fx_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not _fx_overlay.draw.is_connected(_on_draw_fx_overlay):
		_fx_overlay.draw.connect(_on_draw_fx_overlay)


func _queue_all_redraws() -> void:
	queue_redraw()
	if _fx_overlay != null and is_instance_valid(_fx_overlay):
		_fx_overlay.queue_redraw()


func get_bunny_rig() -> BunnyRig:
	_ensure_bunny_rig()
	return _bunny_rig


func refresh_costumes() -> void:
	_ensure_bunny_rig()
	if _bunny_rig != null:
		_bunny_rig.refresh_costumes()


func _sync_bunny_rig() -> void:
	if _bunny_rig == null or not is_instance_valid(_bunny_rig):
		return
	_bunny_rig.sync_from_actor_state(
		ai_state,
		_rest_anim_style,
		is_working,
		work_speed_mult,
		_facing_dir,
		_carrying_candy,
		_basket_color,
		_jump_offset_y,
		_squash,
		_hop_phase,
		_happy_timer,
		_blink_duration > 0.0
	)


func _ensure_name_label() -> void:
	_name_label = get_node_or_null("NameTag") as Label
	if _name_label == null:
		_name_label = Label.new()
		_name_label.name = "NameTag"
		add_child(_name_label)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-74.0, -116.0)
	_name_label.size = Vector2(148.0, 24.0)
	_name_label.z_index = 8
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ls: LabelSettings = LabelSettings.new()
	ls.font_size = 11
	ls.font_color = CandyDraw.OUTLINE_DARK
	ls.outline_color = Color(1.0, 0.99, 0.95, 0.9)
	ls.outline_size = 1
	_name_label.label_settings = ls
	_name_label.text = bunny_name
	_name_label.visible = false


func setup(p_bunny_uid: String, p_bunny_data: Dictionary = {}) -> void:
	bunny_uid = p_bunny_uid
	if not p_bunny_data.is_empty():
		bunny_data = p_bunny_data
	refresh_appearance()
	refresh_pets()


func configure_floor_ai(
	p_home_pos: Vector2,
	p_delivery_target_x: float,
	p_is_ingredient: bool = false,
	p_basket_color: Color = CandyDraw.PINK_SOFT
) -> void:
	var home_changed: bool = (not _ai_initialized) or (home_pos.distance_to(p_home_pos) > 20.0)
	home_pos = p_home_pos
	delivery_target_x = p_delivery_target_x
	is_ingredient_station = p_is_ingredient
	_basket_color = p_basket_color

	if home_changed:
		_ai_initialized = true
		position = home_pos
		ai_state = AIState.WORKING
		_carrying_candy = false
		_returning_from_rest = false
		_delivery_cooldown = randf_range(9.0, 16.0) if is_ingredient_station else randf_range(15.0, 22.0)
		_snap_pets_to_bunny()


func refresh_appearance() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not bunny_uid.is_empty():
		var all_bunnies: Variant = gm.get("bunnies")
		if all_bunnies is Dictionary and (all_bunnies as Dictionary).has(bunny_uid):
			bunny_data = (all_bunnies as Dictionary)[bunny_uid] as Dictionary

	breed_id = str(bunny_data.get("breed_id", "cream_lop"))
	bunny_name = str(bunny_data.get("name", "奶糖兔"))
	rarity = str(bunny_data.get("rarity", "R"))

	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if dr != null and dr.has_method("get_breed_def"):
		var fetched: Variant = dr.call("get_breed_def", breed_id)
		if fetched is Dictionary:
			breed_def = fetched as Dictionary

	var fallback_furs: Array = [
		Color("#FFFDF8"), Color("#FFEFE2"), Color("#F5E2CF"),
		Color("#FCE7F0"), Color("#EDE6FA"), Color("#E6F4EC")
	]
	var h_idx: int = absi(breed_id.hash()) % fallback_furs.size()
	fur_color = CandyDraw.parse_hex(breed_def.get("fur_color_hex", ""), fallback_furs[h_idx] as Color)
	ear_inner_color = CandyDraw.parse_hex(breed_def.get("ear_inner_hex", breed_def.get("ear_color_hex", "")), CandyDraw.PINK_SOFT)
	blush_color = CandyDraw.parse_hex(breed_def.get("blush_hex", ""), CandyDraw.CHEEK_BLUSH)
	blush_color.a = minf(blush_color.a, 0.72)
	accent_color = CandyDraw.parse_hex(breed_def.get("accent_hex", breed_def.get("accent_color_hex", "")), _rarity_accent(rarity))

	var style_str: String = str(breed_def.get("ear_style", "")).to_lower()
	if style_str.contains("lop") or style_str == "floppy":
		ear_style = "floppy"
	elif style_str == "upright":
		ear_style = "upright"
	else:
		var low: String = breed_id.to_lower()
		if low.contains("lop") or low.contains("cinnamon") or low.contains("holland") or low.contains("垂"):
			ear_style = "floppy"
		else:
			ear_style = "floppy" if (absi(breed_id.hash()) % 3 == 0) else "upright"

	if _name_label != null and _mood_timer <= 0.0:
		_name_label.text = bunny_name

	_ensure_bunny_rig()
	if _bunny_rig != null:
		_bunny_rig.setup(bunny_uid, bunny_data)
		_sync_bunny_rig()
	_queue_all_redraws()


func refresh_pets() -> void:
	var old_count: int = _equipped_pets.size()
	_equipped_pets.clear()
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if gm == null or bunny_uid.is_empty():
		_pet_parent_positions.clear()
		_pet_velocities.clear()
		return

	var pet_ids: Array = []
	if gm.has_method("get_bunny_pets"):
		var fetched: Variant = gm.call("get_bunny_pets", bunny_uid)
		if fetched is Array:
			pet_ids = fetched as Array
	elif bunny_data.get("pets") is Array:
		pet_ids = bunny_data["pets"] as Array

	for pid_v in pet_ids:
		var pid: String = str(pid_v).strip_edges()
		if pid.is_empty():
			continue
		var pdef: Dictionary = {}
		if dr != null and dr.has_method("get_pet_def"):
			var d: Variant = dr.call("get_pet_def", pid)
			if d is Dictionary:
				pdef = d as Dictionary
		var pcol: Color = CandyDraw.parse_hex(pdef.get("color_hex", ""), CandyDraw.CREAM)
		var pacc: Color = CandyDraw.parse_hex(pdef.get("accent_hex", ""), CandyDraw.PINK_SOFT)
		var apath: String = str(pdef.get("art_path", "pets/%s.png" % pid))
		_equipped_pets.append({
			"id": pid,
			"motion": str(pdef.get("motion", "ground")),
			"color": pcol,
			"accent": pacc,
			"art_path": apath,
			"rarity": str(pdef.get("rarity", "common")),
		})
		if _equipped_pets.size() >= 2:
			break

	while _pet_parent_positions.size() > _equipped_pets.size():
		_pet_parent_positions.pop_back()
		_pet_velocities.pop_back()
	while _pet_parent_positions.size() < _equipped_pets.size():
		var idx: int = _pet_parent_positions.size()
		_pet_parent_positions.append(_compute_pet_target_parent_pos(idx))
		_pet_velocities.append(0.0)
	if old_count == 0 and not _equipped_pets.is_empty():
		_snap_pets_to_bunny()
	queue_redraw()


func _snap_pets_to_bunny() -> void:
	for idx in range(_equipped_pets.size()):
		if idx < _pet_parent_positions.size():
			_pet_parent_positions[idx] = _compute_pet_target_parent_pos(idx)


func _compute_pet_target_parent_pos(idx: int) -> Vector2:
	if idx < 0 or idx >= _equipped_pets.size():
		return position
	var info: Dictionary = _equipped_pets[idx] as Dictionary
	var motion: String = str(info.get("motion", "ground"))
	var behind: float = -_facing_dir * (30.0 + float(idx) * 24.0)
	var y_off: float = 3.0 if motion == "ground" else (-36.0 - float(idx) * 9.0)
	return position + Vector2(behind, y_off)


func get_equipped_pet_count() -> int:
	return _equipped_pets.size()


func _is_high_rarity() -> bool:
	var low: String = rarity.to_lower()
	return low in ["epic", "legendary", "ssr", "ur"]


func _rarity_accent(r: String) -> Color:
	match r.to_lower():
		"legendary", "ssr", "ur":
			return CandyDraw.STAR_GOLD
		"epic", "rare", "sr":
			return CandyDraw.LAVENDER_DEEP
		_:
			return CandyDraw.PINK_DEEP


func _on_bunny_updated(updated_uid: String) -> void:
	if updated_uid == bunny_uid:
		refresh_appearance()
		refresh_pets()
		play_happy_jump()


func _on_pet_updated(updated_uid: String) -> void:
	if updated_uid.is_empty() or updated_uid == bunny_uid:
		refresh_pets()


func _on_costumes_updated() -> void:
	refresh_costumes()


# ==============================================================================
# Autonomous Rest Visit & Interactive Bubble Public APIs
# ==============================================================================
func is_available_for_rest() -> bool:
	return ai_state == AIState.WORKING and not _carrying_candy and not show_gift_bubble and not show_play_bubble


func assign_rest_visit(rest_target_pos: Vector2, rest_anim_style: String = "nap", rest_uid: String = "") -> bool:
	if ai_state == AIState.WALKING_TO_REST or ai_state == AIState.RESTING:
		return false
	if not _ai_initialized:
		home_pos = position
		_ai_initialized = true
	_rest_target_pos = rest_target_pos
	_rest_anim_style = rest_anim_style if not rest_anim_style.is_empty() else "nap"
	_rest_uid = rest_uid
	_returning_from_rest = false
	_carrying_candy = false
	ai_state = AIState.WALKING_TO_REST
	return true


func set_camera_bubble_visible(is_vis: bool) -> void:
	if show_camera_bubble == is_vis:
		return
	show_camera_bubble = is_vis
	if is_vis:
		_bubble_scale = 0.05
		var tw: Tween = create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "_bubble_scale", 1.0, 0.34)
	else:
		_bubble_scale = 0.0
	_queue_all_redraws()


func set_gift_bubble_visible(is_vis: bool) -> void:
	if show_gift_bubble == is_vis:
		return
	show_gift_bubble = is_vis
	if is_vis:
		show_play_bubble = false
		_play_bubble_scale = 0.0
		_gift_bubble_scale = 0.05
		var tw: Tween = create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "_gift_bubble_scale", 1.0, 0.34)
	else:
		_gift_bubble_scale = 0.0
	_queue_all_redraws()


func set_play_bubble_visible(is_vis: bool) -> void:
	if show_play_bubble == is_vis:
		return
	show_play_bubble = is_vis
	if is_vis:
		show_gift_bubble = false
		_gift_bubble_scale = 0.0
		_play_bubble_scale = 0.05
		var tw: Tween = create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "_play_bubble_scale", 1.0, 0.34)
	else:
		_play_bubble_scale = 0.0
	_queue_all_redraws()


func set_work_speed(speed_mult: float) -> void:
	work_speed_mult = clampf(speed_mult, 0.4, 3.0)


func play_happy_jump(show_mood: bool = true) -> void:
	_happy_timer = 1.35
	CandyDraw.play_sfx("bunny_squeak")
	_spawn_hearts(5)
	if _bunny_rig != null and is_instance_valid(_bunny_rig):
		_bunny_rig.trigger_bounce_impulse(1.0)
	if show_mood:
		var custom: String = ""
		if ai_state == AIState.RESTING:
			custom = str(REST_MOOD_LINES[randi() % REST_MOOD_LINES.size()])
		show_mood_bubble(custom)
	if _jump_tween != null and _jump_tween.is_valid():
		_jump_tween.kill()
	_jump_tween = create_tween()
	_jump_tween.tween_property(self, "_squash", Vector2(1.18, 0.82), 0.075).set_trans(Tween.TRANS_SINE)
	_jump_tween.parallel().tween_property(self, "_jump_offset_y", -28.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_jump_tween.tween_property(self, "_squash", Vector2(0.88, 1.16), 0.09)
	_jump_tween.tween_property(self, "_jump_offset_y", 0.0, 0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_jump_tween.parallel().tween_property(self, "_squash", Vector2(1.08, 0.92), 0.10)
	_jump_tween.tween_property(self, "_squash", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_mood_bubble(custom_phrase: String = "") -> void:
	var phrase: String = custom_phrase
	if phrase.is_empty():
		phrase = str(MOOD_LINES[_mood_index % MOOD_LINES.size()])
		_mood_index = (_mood_index + 1) % MOOD_LINES.size()
	_mood_text = "%s · %s" % [bunny_name, phrase]
	_mood_timer = 2.5
	if _name_label != null:
		_name_label.text = _mood_text
	if _mood_tween != null and _mood_tween.is_valid():
		_mood_tween.kill()
	_mood_bubble_scale = 0.08
	_mood_tween = create_tween()
	_mood_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mood_tween.tween_property(self, "_mood_bubble_scale", 1.0, 0.28)


func play_work_burst() -> void:
	_spawn_hearts(2)
	if _bunny_rig != null and is_instance_valid(_bunny_rig):
		_bunny_rig.trigger_bounce_impulse(0.65)
	var tw: Tween = create_tween()
	tw.tween_property(self, "_squash", Vector2(1.12, 0.88), 0.07)
	tw.tween_property(self, "_squash", Vector2(0.94, 1.08), 0.09)
	tw.tween_property(self, "_squash", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_hearts(count: int) -> void:
	var colors: Array = [CandyDraw.PINK_DEEP, CandyDraw.PINK_SOFT, Color("#FF94B6"), CandyDraw.STAR_GOLD]
	for i in range(count):
		_hearts.append({
			"pos": Vector2(randf_range(-16.0, 16.0), randf_range(-62.0, -44.0)),
			"vel": Vector2(randf_range(-20.0, 20.0), randf_range(-52.0, -30.0)),
			"age": 0.0,
			"max_age": randf_range(0.85, 1.25),
			"size": randf_range(9.0, 13.5),
			"color": colors[i % colors.size()],
			"phase": randf() * TAU,
		})


func _spawn_delivery_toss_sparks() -> void:
	var cols: Array = [CandyDraw.STAR_GOLD, _basket_color, Color("#FFF7D4")]
	for i in range(6):
		var ang: float = randf_range(-PI * 0.85, -PI * 0.15)
		var spd: float = randf_range(40.0, 82.0)
		_rest_fx.append({
			"pos": Vector2(_facing_dir * 16.0, -36.0),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"age": 0.0,
			"max_age": randf_range(0.42, 0.70),
			"kind": "sparkle",
			"size": randf_range(5.5, 8.0),
			"color": cols[i % cols.size()],
			"phase": randf() * TAU,
		})


func get_camera_bubble_local_rect() -> Rect2:
	var bob: float = sin(_time * 4.2 + _phase_offset) * 4.0
	var x_off: float = -26.0 if not (show_gift_bubble or show_play_bubble) else -44.0
	return Rect2(x_off, -128.0 + bob, 52.0, 44.0)


func get_action_bubble_local_rect() -> Rect2:
	var bob: float = sin(_time * 4.5 + _phase_offset + 0.9) * 4.0
	var x_off: float = -26.0 if not show_camera_bubble else 6.0
	return Rect2(x_off, -128.0 + bob, 52.0, 44.0)


func is_camera_bubble_hit(global_pos: Vector2) -> bool:
	if not show_camera_bubble or _bubble_scale < 0.25:
		return false
	var local_p: Vector2 = to_local(global_pos)
	return get_camera_bubble_local_rect().grow(8.0).has_point(local_p)


func is_gift_bubble_hit(global_pos: Vector2) -> bool:
	if not show_gift_bubble or _gift_bubble_scale < 0.25:
		return false
	var local_p: Vector2 = to_local(global_pos)
	return get_action_bubble_local_rect().grow(8.0).has_point(local_p)


func is_play_bubble_hit(global_pos: Vector2) -> bool:
	if not show_play_bubble or _play_bubble_scale < 0.25:
		return false
	var local_p: Vector2 = to_local(global_pos)
	return get_action_bubble_local_rect().grow(8.0).has_point(local_p)


func is_body_hit(global_pos: Vector2) -> bool:
	var local_p: Vector2 = to_local(global_pos)
	return Rect2(-34.0, -80.0, 68.0, 84.0).has_point(local_p)


func trigger_camera_bubble_tap() -> void:
	CandyDraw.play_sfx("camera_shutter")
	set_camera_bubble_visible(false)
	camera_bubble_clicked.emit(bunny_uid)
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null and sb.has_signal("open_photo_studio_requested"):
		sb.emit_signal("open_photo_studio_requested", bunny_uid)


func trigger_gift_bubble_tap() -> void:
	CandyDraw.play_sfx("fairy_chime")
	set_gift_bubble_visible(false)
	_enter_interacting_state()
	play_happy_jump(true)
	gift_bubble_clicked.emit(bunny_uid)
	if not _emitting_action_signal:
		_emitting_action_signal = true
		var sb: Node = CandyDraw.get_singleton("SignalBus")
		if sb != null and sb.has_signal("bunny_gift_ready"):
			sb.emit_signal("bunny_gift_ready", bunny_uid)
		_emitting_action_signal = false


func trigger_play_bubble_tap() -> void:
	CandyDraw.play_sfx("bunny_squeak")
	set_play_bubble_visible(false)
	_enter_interacting_state()
	play_happy_jump(true)
	play_bubble_clicked.emit(bunny_uid)
	if not _emitting_action_signal:
		_emitting_action_signal = true
		var sb: Node = CandyDraw.get_singleton("SignalBus")
		if sb != null and sb.has_signal("bunny_play_ready"):
			sb.emit_signal("bunny_play_ready", bunny_uid)
		_emitting_action_signal = false


func trigger_body_tap() -> void:
	_enter_interacting_state()
	play_happy_jump(true)
	bunny_clicked.emit(bunny_uid)


func _enter_interacting_state() -> void:
	if ai_state != AIState.INTERACTING:
		_prev_state_before_interact = ai_state
	ai_state = AIState.INTERACTING
	_interact_timer = 1.05


# ==============================================================================
# Process Loop: 4-State Autonomous AI, Trailing Mini-Pets & Ambient FX
# ==============================================================================
func _process(delta: float) -> void:
	_time += delta
	if _happy_timer > 0.0:
		_happy_timer = maxf(0.0, _happy_timer - delta)

	if _mood_timer > 0.0:
		_mood_timer = maxf(0.0, _mood_timer - delta)
		if _mood_timer <= 0.0:
			_mood_bubble_scale = 0.0

	_tick_ai_state(delta)
	_tick_trailing_pets(delta)

	# Sync temporary mood bubble label cleanly above head (never when action/camera bubble is open)
	var has_icon_bubble: bool = show_camera_bubble or show_gift_bubble or show_play_bubble
	if _name_label != null:
		var show_lbl: bool = (_mood_timer > 0.0 and _mood_bubble_scale > 0.15 and not has_icon_bubble)
		_name_label.visible = show_lbl
		if show_lbl:
			var fade_a: float = clampf(_mood_timer / 0.45, 0.0, 1.0)
			var float_y: float = -108.0 + _jump_offset_y * 0.35 + sin(_time * 4.0) * 2.0
			_name_label.position = Vector2(-74.0, float_y - 12.0)
			_name_label.modulate = Color(1.0, 1.0, 1.0, fade_a)

	# Procedural blinking every 2.5 - 5.0 seconds
	if _blink_duration > 0.0:
		_blink_duration -= delta
	else:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_duration = 0.14
			_blink_timer = randf_range(2.5, 5.0)

	# Update floating hearts with gentle horizontal sway
	var i: int = _hearts.size() - 1
	while i >= 0:
		var h: Dictionary = _hearts[i] as Dictionary
		h["age"] = float(h["age"]) + delta
		var sway: float = sin(_time * 6.0 + float(h.get("phase", 0.0))) * 14.0
		var pos: Vector2 = h["pos"] as Vector2
		var vel: Vector2 = h["vel"] as Vector2
		pos += (vel + Vector2(sway, 0.0)) * delta
		vel = vel * (1.0 - delta * 1.25)
		h["pos"] = pos
		h["vel"] = vel
		if float(h["age"]) >= float(h["max_age"]):
			_hearts.remove_at(i)
		i -= 1

	# Update rest/delivery FX particles (Zzz, music notes, steam, toss sparkles)
	var j: int = _rest_fx.size() - 1
	while j >= 0:
		var fx: Dictionary = _rest_fx[j] as Dictionary
		fx["age"] = float(fx["age"]) + delta
		var pos: Vector2 = fx["pos"] as Vector2
		var vel: Vector2 = fx["vel"] as Vector2
		var kind: String = str(fx["kind"])
		if kind == "zzz" or kind == "note":
			pos += (vel + Vector2(sin(_time * 3.5 + float(fx["phase"])) * 10.0, 0.0)) * delta
		elif kind == "sparkle":
			pos += vel * delta
			vel *= exp(-3.5 * delta)
			vel.y += 42.0 * delta
		else:
			pos += vel * delta
		fx["pos"] = pos
		fx["vel"] = vel
		if float(fx["age"]) >= float(fx["max_age"]):
			_rest_fx.remove_at(j)
		j -= 1

	_sync_bunny_rig()
	_queue_all_redraws()


func _tick_ai_state(delta: float) -> void:
	if not _ai_initialized:
		return

	match ai_state:
		AIState.WORKING:
			# Settle cleanly at home station
			if position.distance_to(home_pos) > 1.5:
				position = position.move_toward(home_pos, 110.0 * delta)
			else:
				position = home_pos
			_facing_dir = 1.0
			if is_working:
				_delivery_cooldown -= delta
				if _delivery_cooldown <= 0.0:
					_start_delivery_trip()

		AIState.DELIVERING:
			if _delivery_pause > 0.0:
				_delivery_pause -= delta
				return
			var target_x: float = _delivery_dest_x if _delivery_leg == 0 else home_pos.x
			var target_p: Vector2 = Vector2(target_x, home_pos.y)
			var dx: float = target_p.x - position.x
			if absf(dx) > 2.0:
				_facing_dir = 1.0 if dx > 0.0 else -1.0
			var speed: float = 96.0 * clampf(work_speed_mult, 0.8, 1.8)
			position = position.move_toward(target_p, speed * delta)
			_hop_phase += delta * 11.5
			if position.distance_to(target_p) <= 3.0:
				position = target_p
				if _delivery_leg == 0:
					# Pop a cute sparkle toss at the Master Pot and head home!
					_spawn_delivery_toss_sparks()
					_carrying_candy = false
					_delivery_leg = 1
					_delivery_pause = 0.34
				else:
					ai_state = AIState.WORKING
					_carrying_candy = false
					_facing_dir = 1.0
					_delivery_cooldown = randf_range(14.0, 22.0)

		AIState.WALKING_TO_REST:
			var dest: Vector2 = home_pos if _returning_from_rest else _rest_target_pos
			var dx: float = dest.x - position.x
			if absf(dx) > 2.0:
				_facing_dir = 1.0 if dx > 0.0 else -1.0
			var speed: float = 114.0
			position = position.move_toward(dest, speed * delta)
			_hop_phase += delta * 12.0
			if position.distance_to(dest) <= 4.0:
				position = dest
				if _returning_from_rest:
					_returning_from_rest = false
					ai_state = AIState.WORKING
					_facing_dir = 1.0
					_delivery_cooldown = randf_range(13.0, 20.0)
					var finished_uid: String = _rest_uid
					_rest_uid = ""
					rest_visit_finished.emit(bunny_uid, finished_uid)
				else:
					ai_state = AIState.RESTING
					_rest_timer = randf_range(5.0, 7.0)
					_rest_fx_timer = 0.35
					_rest_heart_timer = 0.9
					_spawn_hearts(2)

		AIState.RESTING:
			_rest_timer -= delta
			_rest_fx_timer -= delta
			_rest_heart_timer -= delta
			if _rest_heart_timer <= 0.0:
				_rest_heart_timer = 1.65
				_spawn_hearts(1)
			if _rest_fx_timer <= 0.0:
				_emit_rest_style_fx()
				_rest_fx_timer = 0.95
			if _rest_timer <= 0.0:
				_returning_from_rest = true
				ai_state = AIState.WALKING_TO_REST

		AIState.INTERACTING:
			_interact_timer -= delta
			if _interact_timer <= 0.0:
				if _prev_state_before_interact == AIState.RESTING and _rest_timer > 0.5:
					ai_state = AIState.RESTING
				elif _prev_state_before_interact == AIState.WALKING_TO_REST:
					ai_state = AIState.WALKING_TO_REST
				else:
					ai_state = AIState.WORKING


func _start_delivery_trip() -> void:
	var dest_x: float = delivery_target_x
	if absf(dest_x - home_pos.x) < 34.0:
		# Cozy mini-stroll right beside the master pot & back so even solo Floor 1 feels alive!
		dest_x = clampf(home_pos.x + (54.0 if home_pos.x < 360.0 else -54.0), 76.0, 644.0)
	_delivery_dest_x = dest_x
	_delivery_leg = 0
	_delivery_pause = 0.0
	_carrying_candy = true
	ai_state = AIState.DELIVERING


func _emit_rest_style_fx() -> void:
	match _rest_anim_style:
		"nap":
			_rest_fx.append({
				"pos": Vector2(12.0, -64.0),
				"vel": Vector2(10.0, -24.0),
				"age": 0.0,
				"max_age": 1.35,
				"kind": "zzz",
				"size": randf_range(7.0, 9.5),
				"color": CandyDraw.LAVENDER_DEEP,
				"phase": randf() * TAU,
			})
		"music":
			_rest_fx.append({
				"pos": Vector2(randf_range(-16.0, 16.0), -64.0),
				"vel": Vector2(randf_range(-12.0, 14.0), -28.0),
				"age": 0.0,
				"max_age": 1.35,
				"kind": "note",
				"size": randf_range(7.0, 9.0),
				"color": CandyDraw.PINK_DEEP if randi() % 2 == 0 else CandyDraw.STAR_GOLD,
				"phase": randf() * TAU,
			})
		"soak", "warm":
			_rest_fx.append({
				"pos": Vector2(randf_range(-16.0, 16.0), -34.0),
				"vel": Vector2(randf_range(-6.0, 6.0), -24.0),
				"age": 0.0,
				"max_age": 1.15,
				"kind": "steam",
				"size": randf_range(5.0, 8.0),
				"color": Color(1.0, 0.96, 0.94, 0.62),
				"phase": randf() * TAU,
			})
		_:
			_rest_fx.append({
				"pos": Vector2(randf_range(-18.0, 18.0), -58.0),
				"vel": Vector2(randf_range(-14.0, 14.0), -26.0),
				"age": 0.0,
				"max_age": 0.95,
				"kind": "sparkle",
				"size": randf_range(5.0, 7.5),
				"color": CandyDraw.STAR_YELLOW,
				"phase": randf() * TAU,
			})


func _tick_trailing_pets(delta: float) -> void:
	for idx in range(_equipped_pets.size()):
		if idx >= _pet_parent_positions.size():
			break
		var cur_p: Vector2 = _pet_parent_positions[idx] as Vector2
		var target_p: Vector2 = _compute_pet_target_parent_pos(idx)
		var follow_rate: float = 4.5 - float(idx) * 0.7
		var next_p: Vector2 = cur_p.lerp(target_p, clampf(delta * follow_rate, 0.02, 0.30))
		var spd: float = cur_p.distance_to(next_p) / maxf(delta, 0.008)
		_pet_parent_positions[idx] = next_p
		_pet_velocities[idx] = spd


# ==============================================================================
# Drawing: Trailing Mini-Pets (Behind Rig) & FX / Interactive Bubbles (Above Rig)
# ==============================================================================
func _draw() -> void:
	# 1) Draw trailing Mini-Pet Companions cleanly behind BunnyRig
	for idx in range(_equipped_pets.size() - 1, -1, -1):
		_draw_mini_pet_companion(idx)


func _on_draw_fx_overlay() -> void:
	var c: CanvasItem = _fx_overlay
	if c == null:
		return

	# 2) Rest / Delivery FX (Zzz, musical notes ♪, warm soak steam, toss sparkles)
	_draw_rest_fx_particles(c)

	# 3) Floating pink heart puffs
	for h_v in _hearts:
		var h_dict: Dictionary = h_v as Dictionary
		var t: float = float(h_dict["age"]) / float(h_dict["max_age"])
		var alpha: float = clampf(1.0 - maxf(0.0, (t - 0.35) / 0.65), 0.0, 1.0)
		var col: Color = h_dict["color"] as Color
		col.a = alpha
		var oc: Color = CandyDraw.OUTLINE
		oc.a = alpha * 0.85
		CandyDraw.draw_heart(c, h_dict["pos"] as Vector2, float(h_dict["size"]) * (0.85 + t * 0.32), col, oc, 1.5)

	# 4) Temporary happy name & mood bubble above bunny's head
	var has_icon_bubble: bool = show_camera_bubble or show_gift_bubble or show_play_bubble
	if _mood_timer > 0.0 and _mood_bubble_scale > 0.05 and not has_icon_bubble:
		_draw_mood_bubble(c)

	# 5) Interactive Camera Bubble (拍照冒泡!)
	if show_camera_bubble and _bubble_scale > 0.02:
		_draw_camera_bubble(c)

	# 6) Interactive Gift Box / Play Toy Bubble!
	if show_gift_bubble and _gift_bubble_scale > 0.02:
		_draw_gift_or_play_bubble(c, true, _gift_bubble_scale)
	elif show_play_bubble and _play_bubble_scale > 0.02:
		_draw_gift_or_play_bubble(c, false, _play_bubble_scale)


func _draw_rest_fx_particles(c: CanvasItem) -> void:
	for fx_v in _rest_fx:
		var fx: Dictionary = fx_v as Dictionary
		var t: float = float(fx["age"]) / float(fx["max_age"])
		var alpha: float = clampf(1.0 - maxf(0.0, (t - 0.45) / 0.55), 0.0, 1.0)
		var pos: Vector2 = fx["pos"] as Vector2
		var sz: float = float(fx["size"]) * (0.75 + t * 0.45)
		var col: Color = fx["color"] as Color
		col.a = alpha
		var oc: Color = Color(CandyDraw.OUTLINE.r, CandyDraw.OUTLINE.g, CandyDraw.OUTLINE.b, alpha * 0.9)
		var kind: String = str(fx["kind"])
		match kind:
			"zzz":
				# Hand-drawn storybook 'Z' polyline with cream glow
				c.draw_circle(pos, sz * 0.95, Color(1.0, 0.98, 0.94, alpha * 0.55))
				var hs: float = sz * 0.55
				var z_pts: PackedVector2Array = PackedVector2Array([
					pos + Vector2(-hs, -hs),
					pos + Vector2(hs, -hs),
					pos + Vector2(-hs, hs),
					pos + Vector2(hs, hs),
				])
				c.draw_polyline(z_pts, oc, 3.8, true)
				c.draw_polyline(z_pts, col, 2.0, true)
			"note":
				# Cute vector eighth-note ♪
				CandyDraw.draw_ellipse_outlined(c, pos, Vector2(sz * 0.48, sz * 0.36), col, oc, 1.5, -0.35, 10)
				var stem_top: Vector2 = pos + Vector2(sz * 0.40, -sz * 1.15)
				c.draw_line(pos + Vector2(sz * 0.40, 0.0), stem_top, oc, 2.4, true)
				c.draw_line(stem_top, stem_top + Vector2(sz * 0.55, sz * 0.35), oc, 2.4, true)
			"steam":
				c.draw_circle(pos, sz * (0.7 + t * 0.6), col)
			_:
				CandyDraw.draw_sparkle(c, pos, sz * (1.0 - t * 0.3), col)


func _draw_mini_pet_companion(idx: int) -> void:
	if idx < 0 or idx >= _equipped_pets.size() or idx >= _pet_parent_positions.size():
		return
	var info: Dictionary = _equipped_pets[idx] as Dictionary
	var pet_id: String = str(info["id"])
	var motion: String = str(info["motion"])
	var pcol: Color = info["color"] as Color
	var pacc: Color = info["accent"] as Color
	var apath: String = str(info["art_path"])
	var prar: String = str(info["rarity"])

	var rel_pos: Vector2 = (_pet_parent_positions[idx] as Vector2) - position
	var spd: float = float(_pet_velocities[idx])
	var pet_bob: float = 0.0
	var pet_sway_x: float = 0.0
	if motion == "air":
		pet_bob = sin(_time * 3.8 + _phase_offset + float(idx) * 1.7) * 5.5
		pet_sway_x = cos(_time * 2.1 + float(idx) * 2.0) * 3.5
		# Soft small shadow on floor below floating air pet
		CandyDraw.draw_soft_shadow(self, Vector2(rel_pos.x + pet_sway_x, 3.0), Vector2(10.0, 3.2), 0.15)
	else:
		if spd > 8.0:
			pet_bob = -absf(sin(_time * 13.0 + float(idx) * 1.5)) * 7.5
		else:
			pet_bob = -absf(sin(_time * 3.8 + _phase_offset + float(idx) * 1.3)) * 2.4
		CandyDraw.draw_soft_shadow(self, Vector2(rel_pos.x, rel_pos.y + 1.5), Vector2(12.5, 4.0), 0.22)

	var draw_c: Vector2 = rel_pos + Vector2(pet_sway_x, pet_bob)
	var pet_face: float = _facing_dir
	draw_set_transform(draw_c, 0.0, Vector2(pet_face, 1.0))

	# Try crisp AI PNG first (pet_mochi_duckling.png, pet_sugar_hedgehog.png)
	var dest: Rect2 = Rect2(-PET_PNG_SIZE.x * 0.5, -PET_PNG_SIZE.y + 2.0, PET_PNG_SIZE.x, PET_PNG_SIZE.y)
	var used_png: bool = CandyDraw.draw_art_override(self, apath, dest, Color.WHITE, false, true)
	if not used_png:
		_draw_procedural_mini_pet(pet_id, motion, pcol, pacc)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if prar == "epic" or prar == "legendary":
		var sp_a: float = 0.5 + 0.5 * sin(_time * 5.0 + float(idx) * 2.2)
		CandyDraw.draw_sparkle(self, draw_c + Vector2(11.0, -24.0), 4.0, Color(1.0, 0.96, 0.70, sp_a))


func _draw_procedural_mini_pet(pet_id: String, motion: String, body_col: Color, acc_col: Color) -> void:
	# Adorable thick-cocoa-outlined miniature storybook sprites for all 16 mini-pet species!
	var wing_flap: float = sin(_time * 13.0) * 0.38
	var c: Vector2 = Vector2(0.0, -12.0)

	if motion == "air":
		# Wings behind body for air pets (bee, butterfly, bluebird, owl, sugar dragon)
		var wing_col: Color = acc_col.lightened(0.24) if pet_id.contains("butterfly") else Color(0.96, 0.99, 1.0, 0.90)
		if pet_id.contains("butterfly"):
			CandyDraw.draw_ellipse_outlined(self, c + Vector2(-9.5, -3.0), Vector2(8.5, 6.0), body_col, CandyDraw.OUTLINE, 1.8, -0.35 + wing_flap, 12)
			CandyDraw.draw_ellipse_outlined(self, c + Vector2(9.5, -3.0), Vector2(8.5, 6.0), body_col, CandyDraw.OUTLINE, 1.8, 0.35 - wing_flap, 12)
			CandyDraw.draw_ellipse_outlined(self, c + Vector2(-7.0, 3.0), Vector2(5.5, 4.2), acc_col, CandyDraw.OUTLINE, 1.6, 0.25 + wing_flap, 10)
			CandyDraw.draw_ellipse_outlined(self, c + Vector2(7.0, 3.0), Vector2(5.5, 4.2), acc_col, CandyDraw.OUTLINE, 1.6, -0.25 - wing_flap, 10)
			CandyDraw.draw_ellipse_outlined(self, c, Vector2(4.2, 8.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 1.8)
			draw_circle(c + Vector2(-1.6, -3.0), 1.2, CandyDraw.OUTLINE_DARK)
			draw_circle(c + Vector2(1.6, -3.0), 1.2, CandyDraw.OUTLINE_DARK)
			return
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(-9.5, -3.5), Vector2(7.2, 4.2), wing_col, CandyDraw.OUTLINE, 1.8, -0.3 + wing_flap, 10)
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(9.5, -3.5), Vector2(7.2, 4.2), wing_col, CandyDraw.OUTLINE, 1.8, 0.3 - wing_flap, 10)

	# Tail / special back features
	if pet_id.contains("fox") or pet_id.contains("squirrel") or pet_id.contains("redpanda"):
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(-11.0, 0.0), Vector2(8.0, 5.5), body_col.darkened(0.06), CandyDraw.OUTLINE, 2.0, -0.45, 12)
		draw_circle(c + Vector2(-15.0, -2.5), 3.0, acc_col)
	elif pet_id.contains("dragon"):
		var dtail: PackedVector2Array = PackedVector2Array([c + Vector2(-8.0, 2.0), c + Vector2(-17.0, -3.0), c + Vector2(-12.0, 6.0)])
		draw_colored_polygon(dtail, acc_col)
		dtail.append(dtail[0])
		draw_polyline(dtail, CandyDraw.OUTLINE, 1.8, true)

	# Plump round body
	if pet_id.contains("sheep"):
		CandyDraw.draw_cloud_puff(self, c, 24.0, 16.0, body_col, CandyDraw.OUTLINE, 2.0)
	else:
		CandyDraw.draw_ellipse_outlined(self, c, Vector2(11.5, 9.8), body_col, CandyDraw.OUTLINE, 2.2, 0.0, 16)

	# Species stripes / markings
	if pet_id.contains("bee"):
		draw_line(c + Vector2(-8.0, 0.0), c + Vector2(8.0, 0.0), CandyDraw.OUTLINE_DARK, 2.6, true)
		draw_line(c + Vector2(-6.5, 4.5), c + Vector2(6.5, 4.5), CandyDraw.OUTLINE_DARK, 2.2, true)
	elif pet_id.contains("hedgehog"):
		for sp_i in range(4):
			var sa: float = lerpf(-2.4, -0.7, float(sp_i) / 3.0)
			CandyDraw.draw_circle_outlined(self, c + Vector2(cos(sa), sin(sa)) * 10.0, 2.6, acc_col if sp_i % 2 == 0 else CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.3)

	# Ears / horns / leaf / crest
	if pet_id.contains("puppy"):
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(-8.5, -2.5), Vector2(3.8, 6.2), acc_col, CandyDraw.OUTLINE, 1.8, 0.25, 10)
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(8.5, -2.5), Vector2(3.8, 6.2), acc_col, CandyDraw.OUTLINE, 1.8, -0.25, 10)
	elif pet_id.contains("fawn"):
		draw_line(c + Vector2(-4.0, -9.0), c + Vector2(-7.0, -15.5), CandyDraw.OUTLINE, 2.0, true)
		draw_line(c + Vector2(4.0, -9.0), c + Vector2(7.0, -15.5), CandyDraw.OUTLINE, 2.0, true)
		CandyDraw.draw_circle_outlined(self, c + Vector2(-7.0, -15.5), 2.5, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_circle_outlined(self, c + Vector2(7.0, -15.5), 2.5, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.2)
	elif pet_id.contains("frog"):
		CandyDraw.draw_circle_outlined(self, c + Vector2(-5.5, -8.5), 4.0, body_col, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_circle_outlined(self, c + Vector2(5.5, -8.5), 4.0, body_col, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_ellipse_outlined(self, c + Vector2(0.0, -11.5), Vector2(5.5, 2.8), Color("#6EC484"), CandyDraw.OUTLINE, 1.5, -0.2, 10)
	elif pet_id.contains("owl") or pet_id.contains("fox") or pet_id.contains("hamster") or pet_id.contains("redpanda") or pet_id.contains("squirrel") or pet_id.contains("dragon"):
		var ear_l: PackedVector2Array = PackedVector2Array([c + Vector2(-7.5, -6.5), c + Vector2(-5.0, -13.5), c + Vector2(-1.5, -8.0)])
		var ear_r: PackedVector2Array = PackedVector2Array([c + Vector2(7.5, -6.5), c + Vector2(5.0, -13.5), c + Vector2(1.5, -8.0)])
		draw_colored_polygon(ear_l, acc_col)
		draw_colored_polygon(ear_r, acc_col)
		ear_l.append(ear_l[0])
		ear_r.append(ear_r[0])
		draw_polyline(ear_l, CandyDraw.OUTLINE, 1.8, true)
		draw_polyline(ear_r, CandyDraw.OUTLINE, 1.8, true)

	# Cute eyes, blush & beak/nose
	draw_circle(c + Vector2(-3.8, -1.5), 1.8, CandyDraw.OUTLINE_DARK)
	draw_circle(c + Vector2(3.8, -1.5), 1.8, CandyDraw.OUTLINE_DARK)
	draw_circle(c + Vector2(-4.4, -2.1), 0.7, Color.WHITE)
	draw_circle(c + Vector2(3.2, -2.1), 0.7, Color.WHITE)
	draw_circle(c + Vector2(-6.5, 1.5), 2.1, CandyDraw.CHEEK_BLUSH)
	draw_circle(c + Vector2(6.5, 1.5), 2.1, CandyDraw.CHEEK_BLUSH)
	if pet_id.contains("duck") or pet_id.contains("chick") or pet_id.contains("bird") or pet_id.contains("owl"):
		var beak: PackedVector2Array = PackedVector2Array([c + Vector2(1.5, 0.0), c + Vector2(8.0, 1.2), c + Vector2(1.5, 3.0)])
		draw_colored_polygon(beak, Color("#FFA85C"))
		beak.append(beak[0])
		draw_polyline(beak, CandyDraw.OUTLINE, 1.4, true)
	else:
		draw_circle(c + Vector2(0.0, 0.8), 1.3, CandyDraw.PINK_DEEP)


func _draw_mood_bubble(c: CanvasItem) -> void:
	var fade_a: float = clampf(_mood_timer / 0.45, 0.0, 1.0)
	var s: float = _mood_bubble_scale
	var float_y: float = -108.0 + _jump_offset_y * 0.35 + sin(_time * 4.0) * 2.0
	var text_len: int = _mood_text.length()
	var pill_w: float = clampf(float(text_len) * 11.5 + 20.0, 86.0, 148.0) * s
	var pill_h: float = 24.0 * s
	var pill_rect: Rect2 = Rect2(-pill_w * 0.5, float_y - pill_h * 0.5, pill_w, pill_h)

	var fill_col: Color = Color(CandyDraw.CREAM.r, CandyDraw.CREAM.g, CandyDraw.CREAM.b, 0.96 * fade_a)
	var out_col: Color = Color(CandyDraw.OUTLINE.r, CandyDraw.OUTLINE.g, CandyDraw.OUTLINE.b, 0.92 * fade_a)
	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(-5.0 * s, pill_rect.end.y - 1.5),
		Vector2(5.0 * s, pill_rect.end.y - 1.5),
		Vector2(0.0, pill_rect.end.y + 6.5 * s),
	])
	CandyDraw.draw_rounded_rect(c, pill_rect, fill_col, 11.0 * s, out_col, 2.0)
	c.draw_colored_polygon(tail, fill_col)
	c.draw_line(tail[0], tail[2], out_col, 2.0, true)
	c.draw_line(tail[1], tail[2], out_col, 2.0, true)


func _draw_bubble_frame(canvas: CanvasItem, rect: Rect2, pulse: float, fill_col: Color) -> Rect2:
	var c: Vector2 = rect.get_center()
	var scaled_size: Vector2 = rect.size * pulse
	var s_rect: Rect2 = Rect2(c - scaled_size * 0.5, scaled_size)

	var tail: PackedVector2Array = PackedVector2Array([
		Vector2(c.x - 6.0 * pulse, s_rect.end.y - 2.0),
		Vector2(c.x + 6.0 * pulse, s_rect.end.y - 2.0),
		Vector2(c.x, s_rect.end.y + 9.0 * pulse),
	])
	var tail_white: PackedVector2Array = PackedVector2Array([
		Vector2(c.x - 9.0 * pulse, s_rect.end.y - 2.0),
		Vector2(c.x + 9.0 * pulse, s_rect.end.y - 2.0),
		Vector2(c.x, s_rect.end.y + 13.0 * pulse),
	])
	canvas.draw_colored_polygon(tail_white, CandyDraw.STICKER_WHITE)
	CandyDraw.draw_sticker_rounded_rect(canvas, s_rect, fill_col, 14.0 * pulse, 4.0 * pulse, 2.8)
	canvas.draw_colored_polygon(tail, fill_col)
	canvas.draw_line(tail[0], tail[2], CandyDraw.OUTLINE, 2.6, true)
	canvas.draw_line(tail[1], tail[2], CandyDraw.OUTLINE, 2.6, true)
	return s_rect


func _draw_camera_bubble(canvas: CanvasItem) -> void:
	var rect: Rect2 = get_camera_bubble_local_rect()
	var pulse: float = (1.0 + sin(_time * 5.2) * 0.055) * _bubble_scale
	var s_rect: Rect2 = _draw_bubble_frame(canvas, rect, pulse, CandyDraw.CREAM)
	var c: Vector2 = s_rect.get_center()

	var cam_w: float = 26.0 * pulse
	var cam_h: float = 18.0 * pulse
	var cam_rect: Rect2 = Rect2(c.x - cam_w * 0.5, c.y - cam_h * 0.5 + 1.5 * pulse, cam_w, cam_h)
	CandyDraw.draw_rounded_rect(
		canvas,
		Rect2(c.x - 6.5 * pulse, cam_rect.position.y - 4.5 * pulse, 13.0 * pulse, 6.0 * pulse),
		CandyDraw.PINK_SOFT,
		3.0 * pulse,
		CandyDraw.OUTLINE,
		2.0
	)
	CandyDraw.draw_rounded_rect(canvas, cam_rect, CandyDraw.PINK_SOFT, 5.0 * pulse, CandyDraw.OUTLINE, 2.4)
	var lens_c: Vector2 = cam_rect.get_center()
	CandyDraw.draw_circle_outlined(canvas, lens_c, 6.0 * pulse, CandyDraw.CREAM, CandyDraw.OUTLINE, 2.0)
	canvas.draw_circle(lens_c, 3.6 * pulse, Color("#6C8CB8"))
	canvas.draw_circle(lens_c + Vector2(-1.3, -1.3) * pulse, 1.3 * pulse, Color.WHITE)
	CandyDraw.draw_sparkle(canvas, Vector2(s_rect.end.x - 2.0, s_rect.position.y + 2.0), 6.0 * pulse, CandyDraw.STAR_GOLD)


func _draw_gift_or_play_bubble(canvas: CanvasItem, is_gift: bool, raw_scale: float) -> void:
	var rect: Rect2 = get_action_bubble_local_rect()
	var pulse: float = (1.0 + sin(_time * 5.6 + 0.8) * 0.06) * raw_scale
	var bg: Color = Color("#FFF2F6") if is_gift else Color("#EEF9F3")
	var s_rect: Rect2 = _draw_bubble_frame(canvas, rect, pulse, bg)
	var c: Vector2 = s_rect.get_center()

	if is_gift:
		# Cute hand-drawn pastel gift box with golden ribbon & bow
		var bx: float = 22.0 * pulse
		var bh: float = 17.0 * pulse
		var box_r: Rect2 = Rect2(c.x - bx * 0.5, c.y - bh * 0.5 + 3.0 * pulse, bx, bh)
		CandyDraw.draw_rounded_rect(canvas, box_r, CandyDraw.PINK_SOFT, 4.0 * pulse, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_rounded_rect(
			canvas,
			Rect2(box_r.position.x - 2.0 * pulse, box_r.position.y - 4.0 * pulse, bx + 4.0 * pulse, 6.5 * pulse),
			CandyDraw.PINK_DEEP,
			3.0 * pulse,
			CandyDraw.OUTLINE,
			2.0
		)
		canvas.draw_rect(Rect2(c.x - 2.4 * pulse, box_r.position.y - 3.0 * pulse, 4.8 * pulse, bh + 3.0 * pulse), CandyDraw.STAR_YELLOW, true)
		CandyDraw.draw_ribbon_bow(canvas, Vector2(c.x, box_r.position.y - 4.5 * pulse), 0.55 * pulse, CandyDraw.STAR_GOLD, 1.6)
	else:
		# Cute pastel star toy rattle / candy ball inviting bunny play!
		CandyDraw.draw_circle_outlined(canvas, c + Vector2(0.0, 1.0 * pulse), 11.5 * pulse, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_star(canvas, c + Vector2(0.0, 1.0 * pulse), 7.5 * pulse, 3.6 * pulse, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.6)
		CandyDraw.draw_glossy_highlight(canvas, c + Vector2(-4.0, -3.5) * pulse, Vector2(3.0, 1.6) * pulse, -0.4, 0.72)

	CandyDraw.draw_sparkle(canvas, Vector2(s_rect.end.x - 2.0, s_rect.position.y + 2.0), 6.0 * pulse, CandyDraw.STAR_GOLD)
