class_name BunnyRig
extends Node2D
## Hybrid articulated storybook BunnyRig with live 4-slot Wardrobe Costume rendering:
## - Crisp breed PNG rendering (TEXTURE_FILTER_LINEAR_WITH_MIPMAPS + warm outline/SSR rim shader)
##   with breathing squash-stretch, wagging back cotton tail, soft blinking/happy eye overlays,
##   and directional walk/hop tilt.
## - Multi-part articulated procedural storybook bunny fallback (separately bobbing ears with
##   velocity-flop spring physics, tilting head, breathing body, swinging paws, starry eyes,
##   and thick #6D4C3D cocoa-brown ink outlines).
## - Visible Wardrobe Costumes across ALL 4 slots (hat, outfit, face, hand) with spring lag,
##   optional PNG overrides (assets/art/bunnies/{hats,outfits,faces,hands}/<id>.png), and
##   automatic live updates from MetaSystemsManager.costumes_updated & SignalBus.bunny_updated.
## - State-driven action cues: working ladle/whisk, delivering glowing woven candy basket,
##   and optional built-in resting Zzz / ♪ / hearts particles.

enum RigState {
	WORKING = 0,
	DELIVERING = 1,
	WALKING_TO_REST = 2,
	RESTING = 3,
	INTERACTING = 4,
}

const PNG_DRAW_SIZE := Vector2(70.0, 70.0)
const COSTUME_SLOTS := ["hat", "outfit", "face", "hand"]
const SLOT_PNG_SUBDIRS := {
	"hat": "bunnies/hats",
	"outfit": "bunnies/outfits",
	"face": "bunnies/faces",
	"hand": "bunnies/hands",
}
const SLOT_DATA_KEYS := {
	"hat": "hat_id",
	"outfit": "outfit_id",
	"face": "face_id",
	"hand": "hand_id",
}

static var _fallback_costume_defs: Dictionary = {}
static var _fallback_costumes_loaded: bool = false

# Identity & Appearance
var bunny_uid: String = ""
var bunny_data: Dictionary = {}
var breed_def: Dictionary = {}
var breed_id: String = "lop_cream"
var rarity: String = "common"
var ear_style: String = "floppy" # "floppy" or "upright"

var fur_color: Color = Color("#FFF9F2")
var ear_inner_color: Color = CandyDraw.PINK_SOFT
var blush_color: Color = CandyDraw.CHEEK_BLUSH
var accent_color: Color = CandyDraw.PINK_DEEP

# Driven State (synced by BunnyActor or controlled standalone)
var rig_state: int = RigState.WORKING
var rest_anim_style: String = "nap"
var is_working: bool = true
var work_speed_mult: float = 1.0
var facing_dir: float = 1.0
var carrying_candy: bool = false
var basket_color: Color = CandyDraw.PINK_SOFT
var enable_built_in_rest_fx: bool = true
var show_ground_shadow: bool = true

# External animation overrides (driven smoothly by BunnyActor for jump/squash/hop/blink)
var external_jump_offset_y: float = 0.0
var external_squash: Vector2 = Vector2.ONE
var external_hop_phase: float = 0.0
var external_happy_timer: float = 0.0
var external_blink_override: int = -1 # -1 = auto blink, 0 = open, 1 = closed

# Equipped Costumes (live slot_name -> {id, color, accent, rarity, set_id, emoji, texture})
var equipped_costumes: Dictionary = {
	"hat": {},
	"outfit": {},
	"face": {},
	"hand": {},
}
var _manual_slot_overrides: Dictionary = {}

# Layer child nodes (sandwiching BreedSprite cleanly between BackVisuals and FrontVisuals)
var _back_layer: Node2D = null
var _breed_sprite: Sprite2D = null
var _front_layer: Node2D = null
var _breed_texture: Texture2D = null
var _sprite_material: ShaderMaterial = null

# Internal Animation, Blinking & Secondary Spring Physics
var _time: float = 0.0
var _phase_offset: float = 0.0
var _blink_timer: float = 3.0
var _blink_duration: float = 0.0
var _last_global_pos: Vector2 = Vector2.ZERO
var _has_last_pos: bool = false
var _vel_x: float = 0.0
var _prev_body_y: float = 0.0

# Spring states (hat bounce/lag, head lag, left/right ear velocity flop, hand prop swing)
var _hat_spring_off: Vector2 = Vector2.ZERO
var _hat_spring_vel: Vector2 = Vector2.ZERO
var _hat_spring_rot: float = 0.0
var _hat_spring_rot_vel: float = 0.0

var _ear_flop_l: float = 0.0
var _ear_vel_l: float = 0.0
var _ear_flop_r: float = 0.0
var _ear_vel_r: float = 0.0
var _ear_twitch_timer: float = 2.6
var _ear_twitch_side: int = 1
var _ear_twitch_amount: float = 0.0

var _head_lag_rot: float = 0.0
var _hand_spring_rot: float = 0.0
var _hand_spring_vel: float = 0.0
var _tail_wag_phase: float = 0.0

# Cached per-frame pose shared between BackVisuals, BreedSprite & FrontVisuals
var _pose_extra_x: float = 0.0
var _pose_body_y: float = 0.0
var _pose_tilt: float = 0.0
var _pose_sx: float = 1.0
var _pose_sy: float = 1.0

# Ambient lighting state for sprite rim/tint shader
var _ambient_tint: Color = Color.WHITE
var _night_warmth: float = 0.0

# Standalone resting FX particles (Zzz, ♪, hearts) when enable_built_in_rest_fx is true
var _rest_fx_timer: float = 0.4
var _rest_heart_timer: float = 1.1
var _standalone_fx: Array = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_phase_offset = randf() * TAU
	_blink_timer = randf_range(2.2, 4.6)
	_ear_twitch_timer = randf_range(1.8, 4.2)
	_ensure_layers()
	_connect_live_signals()
	_sync_ambient_lighting()
	_refresh_breed_texture()
	refresh_costumes()
	_update_pose(0.0)
	_redraw_layers()


func _ensure_layers() -> void:
	_back_layer = get_node_or_null("BackVisuals") as Node2D
	if _back_layer == null:
		_back_layer = Node2D.new()
		_back_layer.name = "BackVisuals"
		add_child(_back_layer)
	_back_layer.z_index = 0
	_back_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not _back_layer.draw.is_connected(_on_draw_back):
		_back_layer.draw.connect(_on_draw_back)

	_breed_sprite = get_node_or_null("BreedSprite") as Sprite2D
	if _breed_sprite == null:
		_breed_sprite = Sprite2D.new()
		_breed_sprite.name = "BreedSprite"
		add_child(_breed_sprite)
	_breed_sprite.z_index = 1
	_breed_sprite.centered = true
	_breed_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	_front_layer = get_node_or_null("FrontVisuals") as Node2D
	if _front_layer == null:
		_front_layer = Node2D.new()
		_front_layer.name = "FrontVisuals"
		add_child(_front_layer)
	_front_layer.z_index = 2
	_front_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not _front_layer.draw.is_connected(_on_draw_front):
		_front_layer.draw.connect(_on_draw_front)


func _connect_live_signals() -> void:
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null:
		if sb.has_signal("bunny_updated") and not sb.is_connected("bunny_updated", _on_bunny_updated):
			sb.connect("bunny_updated", _on_bunny_updated)
		if sb.has_signal("time_weather_changed") and not sb.is_connected("time_weather_changed", _on_time_weather_changed):
			sb.connect("time_weather_changed", _on_time_weather_changed)

	var meta: Node = CandyDraw.get_singleton("MetaSystemsManager")
	if meta != null and meta.has_signal("costumes_updated"):
		if not meta.is_connected("costumes_updated", _on_costumes_updated):
			meta.connect("costumes_updated", _on_costumes_updated)


func setup(p_bunny_uid: String, p_bunny_data: Dictionary = {}) -> void:
	bunny_uid = p_bunny_uid
	if not p_bunny_data.is_empty():
		bunny_data = p_bunny_data.duplicate(true)
	refresh_appearance()
	refresh_costumes()


func refresh_appearance() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not bunny_uid.is_empty():
		var all_bunnies: Variant = gm.get("bunnies")
		if all_bunnies is Dictionary and (all_bunnies as Dictionary).has(bunny_uid):
			bunny_data = ((all_bunnies as Dictionary)[bunny_uid] as Dictionary).duplicate(true)

	breed_id = str(bunny_data.get("breed_id", breed_id if not breed_id.is_empty() else "lop_cream"))
	rarity = str(bunny_data.get("rarity", rarity if not rarity.is_empty() else "common"))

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

	_refresh_breed_texture()
	refresh_costumes()
	_redraw_layers()


func _refresh_breed_texture() -> void:
	_ensure_layers()
	_breed_texture = CandyDraw.try_load_art("bunnies/%s.png" % breed_id)
	if _breed_sprite == null:
		return
	if _breed_texture != null:
		_breed_sprite.texture = _breed_texture
		_breed_sprite.visible = true
		var ts: Vector2 = _breed_texture.get_size()
		_breed_sprite.offset = Vector2(0.0, -ts.y * 0.5)
		_apply_sprite_material()
	else:
		_breed_sprite.texture = null
		_breed_sprite.visible = false


func _apply_sprite_material() -> void:
	if _breed_sprite == null:
		return
	var rim_amt: float = 0.42 if is_high_rarity() else 0.0
	var rim_col: Color = CandyDraw.STAR_YELLOW if rarity.to_lower() in ["legendary", "ssr", "ur"] else Color(1.0, 0.93, 0.76, 1.0)
	if _sprite_material == null:
		_sprite_material = StorybookAtmosphere.make_outline_material(
			CandyDraw.OUTLINE,
			0.75,
			rim_amt,
			rim_col,
			_ambient_tint,
			0.14
		)
	else:
		_sprite_material.set_shader_parameter("rim_strength", maxf(rim_amt, _night_warmth * 0.24))
		_sprite_material.set_shader_parameter("rim_color", rim_col)
		_sprite_material.set_shader_parameter("ambient_tint", _ambient_tint)
		_sprite_material.set_shader_parameter("night_warmth", _night_warmth)
	_breed_sprite.material = _sprite_material


func has_breed_png() -> bool:
	return _breed_texture != null


func is_high_rarity() -> bool:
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


# ==============================================================================
# Live 4-Slot Wardrobe Costume Sync (hat / outfit / face / hand)
# ==============================================================================
func refresh_costumes() -> void:
	var prev_ids: Dictionary = {}
	for slot_name in COSTUME_SLOTS:
		var prev_slot: Dictionary = equipped_costumes.get(slot_name, {}) as Dictionary
		prev_ids[slot_name] = str(prev_slot.get("id", ""))

	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and not bunny_uid.is_empty():
		var all_bunnies: Variant = gm.get("bunnies")
		if all_bunnies is Dictionary and (all_bunnies as Dictionary).has(bunny_uid):
			var live_b: Dictionary = (all_bunnies as Dictionary)[bunny_uid] as Dictionary
			for slot_name in COSTUME_SLOTS:
				var dk: String = str(SLOT_DATA_KEYS[slot_name])
				if live_b.has(dk):
					bunny_data[dk] = live_b[dk]

	var changed_any: bool = false
	for slot_name in COSTUME_SLOTS:
		var dk: String = str(SLOT_DATA_KEYS[slot_name])
		var piece_id: String = ""
		var override_def: Dictionary = {}
		if _manual_slot_overrides.has(slot_name):
			var ov: Dictionary = _manual_slot_overrides[slot_name] as Dictionary
			piece_id = str(ov.get("id", "")).strip_edges()
			override_def = ov.get("def", {}) as Dictionary
		else:
			piece_id = str(bunny_data.get(dk, "")).strip_edges()

		if piece_id != str(prev_ids.get(slot_name, "")):
			changed_any = true

		if piece_id.is_empty():
			equipped_costumes[slot_name] = {}
		else:
			equipped_costumes[slot_name] = _build_costume_slot_info(slot_name, piece_id, override_def)

	if changed_any:
		# Delightful bouncy spring kick whenever a costume is equipped or swapped!
		_hat_spring_vel.y -= 85.0
		_hat_spring_rot_vel += 2.2 * facing_dir
		_hand_spring_vel += 4.5
		_redraw_layers()


func set_costume_slot(slot_name: String, piece_id: String, piece_def: Dictionary = {}) -> void:
	var key: String = slot_name.to_lower().strip_edges()
	if not COSTUME_SLOTS.has(key):
		return
	var clean_id: String = piece_id.strip_edges()
	if clean_id.is_empty():
		_manual_slot_overrides.erase(key)
		bunny_data[str(SLOT_DATA_KEYS[key])] = ""
	else:
		_manual_slot_overrides[key] = {"id": clean_id, "def": piece_def}
		bunny_data[str(SLOT_DATA_KEYS[key])] = clean_id
	refresh_costumes()


func set_equipped_costumes(slots_map: Dictionary) -> void:
	for slot_name in COSTUME_SLOTS:
		if slots_map.has(slot_name):
			set_costume_slot(slot_name, str(slots_map[slot_name]))
		elif slots_map.has(str(SLOT_DATA_KEYS[slot_name])):
			set_costume_slot(slot_name, str(slots_map[str(SLOT_DATA_KEYS[slot_name])]))


func get_equipped_costume_id(slot_name: String) -> String:
	var info: Dictionary = equipped_costumes.get(slot_name, {}) as Dictionary
	return str(info.get("id", ""))


func get_equipped_costume_count() -> int:
	var cnt: int = 0
	for slot_name in COSTUME_SLOTS:
		if not get_equipped_costume_id(slot_name).is_empty():
			cnt += 1
	return cnt


func _build_costume_slot_info(slot_name: String, piece_id: String, override_def: Dictionary = {}) -> Dictionary:
	var pdef: Dictionary = override_def.duplicate(true) if not override_def.is_empty() else _resolve_costume_piece_def(piece_id)
	var default_main: Color = _default_costume_color(piece_id, false)
	var default_acc: Color = _default_costume_color(piece_id, true)
	var col: Color = CandyDraw.parse_hex(pdef.get("color_hex", ""), default_main)
	var acc: Color = CandyDraw.parse_hex(pdef.get("accent_hex", ""), default_acc)
	var subdir: String = str(SLOT_PNG_SUBDIRS.get(slot_name, "bunnies/hats"))
	var tex: Texture2D = CandyDraw.try_load_art("%s/%s.png" % [subdir, piece_id])
	return {
		"id": piece_id,
		"slot": slot_name,
		"set_id": str(pdef.get("set_id", "")),
		"rarity": str(pdef.get("rarity", "common")),
		"color": col,
		"accent": acc,
		"emoji": str(pdef.get("emoji", "")),
		"texture": tex,
	}


func _resolve_costume_piece_def(piece_id: String) -> Dictionary:
	var meta: Node = CandyDraw.get_singleton("MetaSystemsManager")
	if meta != null and meta.has_method("get_costume_piece_def"):
		var fetched: Variant = meta.call("get_costume_piece_def", piece_id)
		if fetched is Dictionary and not (fetched as Dictionary).is_empty():
			return fetched as Dictionary
	_ensure_fallback_costumes_loaded()
	if _fallback_costume_defs.has(piece_id):
		return _fallback_costume_defs[piece_id] as Dictionary
	return {}


static func _ensure_fallback_costumes_loaded() -> void:
	if _fallback_costumes_loaded:
		return
	_fallback_costumes_loaded = true
	var path := "res://data/costumes.json"
	if not FileAccess.file_exists(path):
		return
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		var pieces_v: Variant = (parsed as Dictionary).get("pieces", [])
		if pieces_v is Array:
			for pv in (pieces_v as Array):
				if pv is Dictionary:
					var pd: Dictionary = pv as Dictionary
					var pid: String = str(pd.get("id", ""))
					if not pid.is_empty():
						_fallback_costume_defs[pid] = pd


func _default_costume_color(piece_id: String, is_accent: bool) -> Color:
	var low: String = piece_id.to_lower()
	if low.contains("star") or low.contains("witch") or low.contains("oracle"):
		return CandyDraw.STAR_YELLOW if is_accent else CandyDraw.LAVENDER_DEEP
	if low.contains("berry") or low.contains("strawberry") or low.contains("sakura"):
		return CandyDraw.CREAM if is_accent else CandyDraw.PINK_SOFT
	if low.contains("baker") or low.contains("chef") or low.contains("caramel"):
		return CandyDraw.WOOD_LIGHT if is_accent else CandyDraw.CREAM
	if low.contains("winter") or low.contains("snow") or low.contains("sailor"):
		return Color.WHITE if is_accent else Color("#B8D8F8")
	if low.contains("crown") or low.contains("gold"):
		return CandyDraw.PINK_DEEP if is_accent else CandyDraw.STAR_GOLD
	return CandyDraw.MINT_LIGHT if is_accent else CandyDraw.CREAM


func _on_costumes_updated() -> void:
	refresh_costumes()


func _on_bunny_updated(updated_uid: String) -> void:
	if updated_uid.is_empty() or updated_uid == bunny_uid:
		refresh_appearance()
		refresh_costumes()


func _on_time_weather_changed(_hour: float, _is_night: bool, _season: String, _weather: String) -> void:
	_sync_ambient_lighting()


func _sync_ambient_lighting() -> void:
	var twm: Node = CandyDraw.get_singleton("TimeWeatherManager")
	if twm != null:
		if twm.has_method("get_ambient_tint"):
			var t: Variant = twm.call("get_ambient_tint")
			if t is Color:
				_ambient_tint = (t as Color).lerp(Color.WHITE, 0.42)
		if twm.has_method("get_window_light_intensity"):
			_night_warmth = float(twm.call("get_window_light_intensity"))
	else:
		_ambient_tint = Color.WHITE
		_night_warmth = 0.0
	_apply_sprite_material()


# ==============================================================================
# External State Sync & Tick Loop
# ==============================================================================
func sync_from_actor_state(
	p_state: int,
	p_rest_style: String,
	p_is_working: bool,
	p_work_speed: float,
	p_facing: float,
	p_carrying: bool,
	p_basket_col: Color,
	p_jump_y: float,
	p_squash: Vector2,
	p_hop_phase: float,
	p_happy_timer: float,
	p_is_blinking: bool
) -> void:
	rig_state = p_state
	rest_anim_style = p_rest_style
	is_working = p_is_working
	work_speed_mult = p_work_speed
	facing_dir = 1.0 if p_facing >= 0.0 else -1.0
	carrying_candy = p_carrying
	basket_color = p_basket_col
	external_jump_offset_y = p_jump_y
	external_squash = p_squash
	external_hop_phase = p_hop_phase
	external_happy_timer = p_happy_timer
	external_blink_override = 1 if p_is_blinking else 0


func trigger_bounce_impulse(strength: float = 1.0) -> void:
	_hat_spring_vel.y -= 105.0 * strength
	_hat_spring_rot_vel += randf_range(-3.0, 3.0) * strength
	_ear_vel_l += 4.2 * strength
	_ear_vel_r -= 4.2 * strength
	_hand_spring_vel += 5.0 * strength


func _process(delta: float) -> void:
	_time += delta
	_update_blinking(delta)
	_update_pose(delta)
	_update_springs(delta)
	_update_standalone_rest_fx(delta)
	_redraw_layers()


func _update_blinking(delta: float) -> void:
	if external_blink_override >= 0:
		return
	if _blink_duration > 0.0:
		_blink_duration = maxf(0.0, _blink_duration - delta)
	else:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_duration = 0.14
			_blink_timer = randf_range(2.4, 4.8)


func _is_blinking() -> bool:
	if external_blink_override >= 0:
		return external_blink_override == 1
	return _blink_duration > 0.0


func _is_happy_eyes() -> bool:
	return external_happy_timer > 0.0 or (rig_state == RigState.RESTING and (rest_anim_style == "soak" or rest_anim_style == "music"))


func _is_sleeping_eyes() -> bool:
	return rig_state == RigState.RESTING and rest_anim_style == "nap"


func _update_pose(delta: float) -> void:
	var work_rate: float = 5.0 * clampf(work_speed_mult, 0.4, 3.0)
	var extra_x: float = 0.0
	var motion_y: float = 0.0
	var tilt_rad: float = 0.0
	var sx: float = external_squash.x
	var sy: float = external_squash.y

	# Organic slow breathing rhythm always layered beneath state animations
	var breath: float = sin(_time * 2.7 + _phase_offset)
	sx *= (1.0 + breath * 0.022)
	sy *= (1.0 - breath * 0.022)

	var hop_p: float = external_hop_phase if external_hop_phase > 0.001 else (_time * 11.2 + _phase_offset)
	match rig_state:
		RigState.DELIVERING, RigState.WALKING_TO_REST:
			var hop: float = absf(sin(hop_p))
			motion_y = -hop * 10.5
			sx *= (1.0 - hop * 0.055)
			sy *= (1.0 + hop * 0.065)
			tilt_rad = sin(hop_p) * 0.065 * facing_dir + 0.04 * facing_dir
		RigState.RESTING:
			match rest_anim_style:
				"bounce":
					var b: float = absf(sin(_time * 5.8 + _phase_offset))
					motion_y = -b * 18.0
					sx *= (1.0 - b * 0.08 + 0.04)
					sy *= (1.0 + b * 0.10 - 0.04)
				"sway", "swing":
					extra_x = sin(_time * 2.5 + _phase_offset) * 7.0
					motion_y = -absf(cos(_time * 2.5 + _phase_offset)) * 3.0
					tilt_rad = sin(_time * 2.5 + _phase_offset) * 0.11
				"nap":
					motion_y = sin(_time * 1.9 + _phase_offset) * 1.5
					sx *= (1.0 + sin(_time * 1.9 + _phase_offset) * 0.035)
					sy *= (1.0 - sin(_time * 1.9 + _phase_offset) * 0.035)
					tilt_rad = 0.04 * sin(_time * 1.1 + _phase_offset)
				"music":
					var beat: float = absf(sin(_time * 4.8 + _phase_offset))
					motion_y = -beat * 6.5
					tilt_rad = sin(_time * 2.4 + _phase_offset) * 0.09
				"soak", "warm":
					motion_y = sin(_time * 2.4 + _phase_offset) * 2.2
				_:
					motion_y = -absf(sin(_time * 4.2 + _phase_offset)) * 5.0
		RigState.INTERACTING:
			var cheer: float = absf(sin(_time * 7.0 + _phase_offset))
			motion_y = -cheer * 5.0
			tilt_rad = sin(_time * 7.0 + _phase_offset) * 0.06
		_:
			var work_hop: float = absf(sin(_time * work_rate + _phase_offset)) * (-4.2 if is_working else -1.2)
			motion_y = work_hop
			var pulse_w: float = sin(_time * work_rate * 2.0 + _phase_offset) * (0.028 if is_working else 0.012)
			sx *= (1.0 + pulse_w)
			sy *= (1.0 - pulse_w)
			tilt_rad = sin(_time * work_rate + _phase_offset) * (0.032 if is_working else 0.014)

	_pose_extra_x = extra_x
	_pose_body_y = external_jump_offset_y + motion_y
	_pose_tilt = tilt_rad
	_pose_sx = sx
	_pose_sy = sy

	# Tail wag speed speeds up when happy, working, or walking!
	var wag_rate: float = 11.0 if (external_happy_timer > 0.0 or rig_state == RigState.DELIVERING) else (7.2 if is_working else 4.2)
	_tail_wag_phase += delta * wag_rate

	# Sync BreedSprite transform to exact bottom-center pivot
	if _breed_sprite != null and _breed_texture != null:
		var ts: Vector2 = _breed_texture.get_size()
		var fit_scale: float = minf(PNG_DRAW_SIZE.x / maxf(ts.x, 1.0), PNG_DRAW_SIZE.y / maxf(ts.y, 1.0))
		_breed_sprite.position = Vector2(_pose_extra_x, 3.0 + _pose_body_y)
		_breed_sprite.rotation = _pose_tilt
		_breed_sprite.scale = Vector2(fit_scale * _pose_sx * facing_dir, fit_scale * _pose_sy)


func _update_springs(delta: float) -> void:
	if delta <= 0.0:
		return
	var dt: float = minf(delta, 0.05)

	# Estimate horizontal motion velocity for inertia-driven ear flop & hat sway
	if _has_last_pos:
		var dx: float = global_position.x - _last_global_pos.x
		_vel_x = lerpf(_vel_x, clampf(dx / maxf(dt, 0.008), -220.0, 220.0), clampf(dt * 12.0, 0.0, 1.0))
	else:
		_has_last_pos = true
	_last_global_pos = global_position

	var dy_vel: float = clampf((_pose_body_y - _prev_body_y) / maxf(dt, 0.008), -320.0, 320.0)
	_prev_body_y = _pose_body_y

	# 1) Hat spring lag (bounces slightly behind bunny jump/hop & tilts into motion)
	var target_hat_off: Vector2 = Vector2(clampf(-_vel_x * facing_dir * 0.015, -3.5, 3.5), clampf(-dy_vel * 0.018, -5.0, 4.5))
	var hat_force: Vector2 = (target_hat_off - _hat_spring_off) * 185.0 - _hat_spring_vel * 14.5
	_hat_spring_vel += hat_force * dt
	_hat_spring_off += _hat_spring_vel * dt
	_hat_spring_off.x = clampf(_hat_spring_off.x, -5.5, 5.5)
	_hat_spring_off.y = clampf(_hat_spring_off.y, -7.5, 6.5)

	var target_hat_rot: float = clampf(-_vel_x * facing_dir * 0.0014 - _pose_tilt * 0.45, -0.28, 0.28)
	var rot_force: float = (target_hat_rot - _hat_spring_rot) * 165.0 - _hat_spring_rot_vel * 13.5
	_hat_spring_rot_vel += rot_force * dt
	_hat_spring_rot += _hat_spring_rot_vel * dt
	_hat_spring_rot = clampf(_hat_spring_rot, -0.35, 0.35)

	# 2) Occasional cute asymmetric ear twitch + velocity flop springs (for articulated bunnies)
	_ear_twitch_timer -= dt
	if _ear_twitch_timer <= 0.0:
		_ear_twitch_timer = randf_range(2.2, 5.2)
		_ear_twitch_side = -1 if randi() % 2 == 0 else 1
		_ear_twitch_amount = 0.24
	_ear_twitch_amount = lerpf(_ear_twitch_amount, 0.0, clampf(dt * 9.0, 0.0, 1.0))

	var flop_drive: float = clampf(dy_vel * 0.0016, -0.35, 0.35) + clampf(-_vel_x * facing_dir * 0.0011, -0.22, 0.22)
	var target_l: float = flop_drive + (sin(_time * 3.1 + _phase_offset) * 0.06) + (_ear_twitch_amount if _ear_twitch_side < 0 else 0.0)
	var target_r: float = -flop_drive - (sin(_time * 3.1 + _phase_offset + 0.4) * 0.06) - (_ear_twitch_amount if _ear_twitch_side > 0 else 0.0)

	var force_l: float = (target_l - _ear_flop_l) * 150.0 - _ear_vel_l * 11.5
	_ear_vel_l += force_l * dt
	_ear_flop_l = clampf(_ear_flop_l + _ear_vel_l * dt, -0.45, 0.45)

	var force_r: float = (target_r - _ear_flop_r) * 150.0 - _ear_vel_r * 11.5
	_ear_vel_r += force_r * dt
	_ear_flop_r = clampf(_ear_flop_r + _ear_vel_r * dt, -0.45, 0.45)

	# 3) Head tilt lag & hand item spring swing
	_head_lag_rot = lerpf(_head_lag_rot, _pose_tilt * 0.55 + clampf(_vel_x * facing_dir * 0.0005, -0.08, 0.08), clampf(dt * 10.0, 0.0, 1.0))

	var work_stir: float = sin(_time * 6.8 * work_speed_mult + _phase_offset) * (0.28 if (rig_state == RigState.WORKING and is_working) else 0.07)
	var hand_target: float = work_stir + clampf(-dy_vel * 0.0015, -0.25, 0.25)
	var hand_force: float = (hand_target - _hand_spring_rot) * 160.0 - _hand_spring_vel * 12.0
	_hand_spring_vel += hand_force * dt
	_hand_spring_rot = clampf(_hand_spring_rot + _hand_spring_vel * dt, -0.55, 0.55)


func _update_standalone_rest_fx(delta: float) -> void:
	if not enable_built_in_rest_fx:
		if not _standalone_fx.is_empty():
			_standalone_fx.clear()
		return

	if rig_state == RigState.RESTING:
		_rest_fx_timer -= delta
		_rest_heart_timer -= delta
		if _rest_fx_timer <= 0.0:
			_rest_fx_timer = 0.95
			var kind: String = "zzz" if rest_anim_style == "nap" else ("note" if rest_anim_style == "music" else "heart")
			_standalone_fx.append({
				"pos": Vector2(randf_range(-10.0, 14.0), -64.0),
				"vel": Vector2(randf_range(-8.0, 12.0), -25.0),
				"age": 0.0,
				"max_age": 1.35,
				"kind": kind,
				"size": randf_range(7.0, 9.5),
				"color": CandyDraw.LAVENDER_DEEP if kind == "zzz" else CandyDraw.PINK_DEEP,
				"phase": randf() * TAU,
			})
		if _rest_heart_timer <= 0.0:
			_rest_heart_timer = 1.65
			_standalone_fx.append({
				"pos": Vector2(randf_range(-14.0, 14.0), -58.0),
				"vel": Vector2(randf_range(-12.0, 12.0), -32.0),
				"age": 0.0,
				"max_age": 1.15,
				"kind": "heart",
				"size": randf_range(8.5, 11.5),
				"color": CandyDraw.PINK_SOFT,
				"phase": randf() * TAU,
			})

	var idx: int = _standalone_fx.size() - 1
	while idx >= 0:
		var fx: Dictionary = _standalone_fx[idx] as Dictionary
		fx["age"] = float(fx["age"]) + delta
		var p: Vector2 = fx["pos"] as Vector2
		var v: Vector2 = fx["vel"] as Vector2
		p += (v + Vector2(sin(_time * 3.6 + float(fx["phase"])) * 10.0, 0.0)) * delta
		fx["pos"] = p
		if float(fx["age"]) >= float(fx["max_age"]):
			_standalone_fx.remove_at(idx)
		idx -= 1


func _redraw_layers() -> void:
	if _back_layer != null:
		_back_layer.queue_redraw()
	if _front_layer != null:
		_front_layer.queue_redraw()


# ==============================================================================
# Anchor Computation (Tailor-fitted for Lop PNG, Upright PNG & Procedural Rig)
# ==============================================================================
func _get_local_anchors() -> Dictionary:
	# Coordinates in bottom-centered bunny rig space: (0, 0) is feet line (y = +3 in parent),
	# negative Y goes upward toward head crown.
	var sx: float = _pose_sx
	var sy: float = _pose_sy
	if has_breed_png():
		if ear_style == "floppy":
			return {
				"tail": Vector2(-21.5 * sx, -18.5 * sy),
				"body": Vector2(0.5 * sx, -24.0 * sy),
				"head": Vector2(1.5 * sx, -47.0 * sy),
				"hat": Vector2(0.5 * sx, -62.0 * sy),
				"outfit": Vector2(1.0 * sx, -25.5 * sy),
				"face": Vector2(2.5 * sx, -45.5 * sy),
				"hand": Vector2(18.0 * sx, -26.5 * sy),
				"eye_l": Vector2(-4.5 * sx, -48.0 * sy),
				"eye_r": Vector2(11.5 * sx, -48.5 * sy),
				"eye_rx": 4.8 * sx,
				"eye_ry": 4.4 * sy,
			}
		return {
			"tail": Vector2(-19.5 * sx, -17.5 * sy),
			"body": Vector2(0.0, -21.0 * sy),
			"head": Vector2(0.0, -40.5 * sy),
			"hat": Vector2(0.0, -53.0 * sy),
			"outfit": Vector2(0.0, -22.5 * sy),
			"face": Vector2(0.0, -40.5 * sy),
			"hand": Vector2(18.5 * sx, -24.5 * sy),
			"eye_l": Vector2(-8.0 * sx, -41.5 * sy),
			"eye_r": Vector2(7.0 * sx, -41.0 * sy),
			"eye_rx": 4.6 * sx,
			"eye_ry": 4.2 * sy,
		}

	# Multi-part articulated procedural storybook bunny
	var p_sx: float = sx * 0.94
	var p_sy: float = sy * 0.94
	return {
		"tail": Vector2(-18.0 * p_sx, -18.0 * p_sy),
		"body": Vector2(0.0, -23.0 * p_sy),
		"head": Vector2(0.0, -49.0 * p_sy),
		"hat": Vector2(0.0, -65.5 * p_sy),
		"outfit": Vector2(0.0, -23.5 * p_sy),
		"face": Vector2(0.0, -48.0 * p_sy),
		"hand": Vector2(16.0 * p_sx, -24.0 * p_sy),
		"eye_l": Vector2(-8.2 * p_sx, -50.0 * p_sy),
		"eye_r": Vector2(8.2 * p_sx, -50.0 * p_sy),
		"eye_rx": 4.4 * p_sx,
		"eye_ry": 4.2 * p_sy,
	}


# ==============================================================================
# Layer 0: BackVisuals (Warm Ground Shadow + Wagging Puff Tail Behind Bunny)
# ==============================================================================
func _on_draw_back() -> void:
	var c: CanvasItem = _back_layer
	if c == null:
		return

	# 1) Grounded warm oval contact shadow
	if show_ground_shadow:
		var shadow_scale: float = clampf(1.0 + _pose_body_y * 0.012, 0.56, 1.06)
		CandyDraw.draw_soft_shadow(c, Vector2(_pose_extra_x, 2.0), Vector2(22.0 * shadow_scale, 6.5 * shadow_scale), 0.25)

	# 2) Wagging fluffy cotton puff tail behind body (both PNG and procedural!)
	var anchors: Dictionary = _get_local_anchors()
	var tail_base: Vector2 = anchors["tail"] as Vector2
	var wag_y: float = sin(_tail_wag_phase) * 2.2
	var wag_x: float = cos(_tail_wag_phase * 0.5) * 1.1
	var tail_r: float = 6.8 if has_breed_png() else 7.2

	c.draw_set_transform(Vector2(_pose_extra_x, 3.0 + _pose_body_y), _pose_tilt, Vector2(facing_dir, 1.0))
	CandyDraw.draw_circle_outlined(
		c,
		tail_base + Vector2(wag_x, wag_y),
		tail_r,
		fur_color.lightened(0.05),
		CandyDraw.OUTLINE,
		2.6
	)
	c.draw_circle(tail_base + Vector2(wag_x - 1.6, wag_y - 1.8), tail_r * 0.36, Color(1.0, 1.0, 1.0, 0.55))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ==============================================================================
# Layer 2: FrontVisuals (Procedural Bunny / PNG Blink Overlay / 4 Costumes / Cues)
# ==============================================================================
func _on_draw_front() -> void:
	var c: CanvasItem = _front_layer
	if c == null:
		return

	var anchors: Dictionary = _get_local_anchors()
	c.draw_set_transform(Vector2(_pose_extra_x, 3.0 + _pose_body_y), _pose_tilt, Vector2(facing_dir, 1.0))

	if has_breed_png():
		_draw_png_expression_overlay(c, anchors)
	else:
		_draw_articulated_procedural_bunny(c, anchors)

	# Render ALL 4 equipped Wardrobe Costume slots visibly with spring lag!
	# Order: outfit (torso) -> face (cheeks/glasses) -> hat (head crown w/ spring) -> hand (paw prop)
	_draw_costume_outfit(c, anchors)
	_draw_costume_face(c, anchors)
	_draw_costume_hat(c, anchors)
	_draw_costume_hand_and_action_cues(c, anchors)

	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Glowing woven candy basket while DELIVERING (unflipped world orientation for crisp sparkles)
	if carrying_candy:
		var basket_pos: Vector2 = Vector2(_pose_extra_x + facing_dir * 20.5, -23.0 + _pose_body_y + sin(_hand_spring_rot) * 2.5)
		_draw_carried_candy_basket(c, basket_pos)

	# High-rarity golden sparkle aura
	if is_high_rarity():
		var sp_a: float = 0.55 + 0.45 * sin(_time * 4.5 + _phase_offset)
		CandyDraw.draw_sparkle(c, Vector2(_pose_extra_x - 24.0, -56.0 + _pose_body_y + sin(_time * 2.5) * 3.0), 5.8, Color(1.0, 0.94, 0.65, sp_a))
		CandyDraw.draw_sparkle(c, Vector2(_pose_extra_x + 25.0, -46.0 + _pose_body_y + cos(_time * 2.9) * 3.0), 5.0, Color(1.0, 0.94, 0.65, 1.0 - sp_a * 0.5))

	# Standalone resting Z / ♪ / hearts particles (when not delegated to BunnyActor)
	if enable_built_in_rest_fx and not _standalone_fx.is_empty():
		_draw_standalone_fx(c)


# ==============================================================================
# PNG Soft Blinking & Expression Eye Overlay
# ==============================================================================
func _draw_png_expression_overlay(c: CanvasItem, anchors: Dictionary) -> void:
	var eye_l: Vector2 = anchors["eye_l"] as Vector2
	var eye_r: Vector2 = anchors["eye_r"] as Vector2
	var rx: float = float(anchors["eye_rx"])
	var ry: float = float(anchors["eye_ry"])

	var eyelid_col: Color = Color(fur_color.r, fur_color.g, fur_color.b, 0.94)
	if _is_happy_eyes():
		# Soft fur cover + joyful upward smiling '^ ^' eye arcs
		CandyDraw.draw_ellipse_outlined(c, eye_l, Vector2(rx * 1.06, ry * 1.06), eyelid_col, Color.TRANSPARENT, 0.0, 0.0, 14)
		CandyDraw.draw_ellipse_outlined(c, eye_r, Vector2(rx * 1.06, ry * 1.06), eyelid_col, Color.TRANSPARENT, 0.0, 0.0, 14)
		c.draw_arc(eye_l + Vector2(0.0, 1.5), rx * 0.82, PI * 1.12, PI * 1.88, 10, CandyDraw.OUTLINE_DARK, 2.3, true)
		c.draw_arc(eye_r + Vector2(0.0, 1.5), rx * 0.82, PI * 1.12, PI * 1.88, 10, CandyDraw.OUTLINE_DARK, 2.3, true)
	elif _is_blinking() or _is_sleeping_eyes():
		# Soft fur-matched blinking / napping closed eyelids with gentle curved lash line
		CandyDraw.draw_ellipse_outlined(c, eye_l, Vector2(rx * 1.08, ry * 1.08), eyelid_col, Color.TRANSPARENT, 0.0, 0.0, 14)
		CandyDraw.draw_ellipse_outlined(c, eye_r, Vector2(rx * 1.08, ry * 1.08), eyelid_col, Color.TRANSPARENT, 0.0, 0.0, 14)
		c.draw_arc(eye_l + Vector2(0.0, -0.4), rx * 0.82, 0.16, PI - 0.16, 10, CandyDraw.OUTLINE_DARK, 2.2, true)
		c.draw_arc(eye_r + Vector2(0.0, -0.4), rx * 0.82, 0.16, PI - 0.16, 10, CandyDraw.OUTLINE_DARK, 2.2, true)


# ==============================================================================
# Multi-Part Articulated Procedural Storybook Bunny (Fallback when PNG absent)
# ==============================================================================
func _draw_articulated_procedural_bunny(c: CanvasItem, anchors: Dictionary) -> void:
	var sx: float = _pose_sx * 0.94
	var sy: float = _pose_sy * 0.94
	var body_c: Vector2 = anchors["body"] as Vector2
	var head_c: Vector2 = anchors["head"] as Vector2
	var has_outfit: bool = not get_equipped_costume_id("outfit").is_empty()

	# Walking foot alternation
	var walk_step: float = 0.0
	if rig_state == RigState.DELIVERING or rig_state == RigState.WALKING_TO_REST:
		walk_step = sin(external_hop_phase if external_hop_phase > 0.001 else _time * 11.2) * 3.5

	# 1) Cute little feet
	CandyDraw.draw_ellipse_outlined(c, Vector2(-8.5 * sx, -4.5 + maxf(0.0, walk_step)), Vector2(6.5 * sx, 4.4), fur_color, CandyDraw.OUTLINE, 2.8, 0.0, 14)
	CandyDraw.draw_ellipse_outlined(c, Vector2(8.5 * sx, -4.5 + maxf(0.0, -walk_step)), Vector2(6.5 * sx, 4.4), fur_color, CandyDraw.OUTLINE, 2.8, 0.0, 14)

	# 2) Plump breathing mochi body
	CandyDraw.draw_ellipse_outlined(c, body_c, Vector2(19.5 * sx, 18.5 * sy), fur_color, CandyDraw.OUTLINE, 3.2, 0.0, 22)
	# Warm soft belly cream highlight
	CandyDraw.draw_ellipse_outlined(c, body_c + Vector2(1.0 * sx, 2.5 * sy), Vector2(11.5 * sx, 10.8 * sy), fur_color.lightened(0.06), Color.TRANSPARENT, 0.0, 0.0, 16)

	# 3) Default cozy bakery apron only if no custom Wardrobe outfit is equipped
	if not has_outfit:
		var apron_rect: Rect2 = Rect2(body_c.x - 13.0 * sx, body_c.y - 5.5 * sy, 26.0 * sx, 19.0 * sy)
		CandyDraw.draw_rounded_rect(c, apron_rect, accent_color.lightened(0.24), 8.0, CandyDraw.OUTLINE, 2.4)
		CandyDraw.draw_rounded_rect(
			c,
			Rect2(body_c.x - 6.2 * sx, body_c.y + 3.0 * sy, 12.4 * sx, 7.2 * sy),
			CandyDraw.CREAM,
			4.0,
			CandyDraw.OUTLINE,
			1.8
		)

	# 4) Articulated swinging paws
	var paw_swing: float = sin(_time * 6.5 * work_speed_mult + _phase_offset) * (4.2 if (rig_state == RigState.WORKING and is_working) else 1.2)
	var paw_l: Vector2 = body_c + Vector2(-13.2 * sx, -2.0 * sy + paw_swing)
	var paw_r: Vector2 = body_c + Vector2(13.2 * sx, -2.0 * sy - paw_swing)
	CandyDraw.draw_circle_outlined(c, paw_l, 5.1, fur_color, CandyDraw.OUTLINE, 2.6)
	CandyDraw.draw_circle_outlined(c, paw_r, 5.1, fur_color, CandyDraw.OUTLINE, 2.6)

	# 5) Articulated Head + Independently Flopping Velocity-Spring Ears
	var head_rot: float = _head_lag_rot
	var rot_l: float = (0.42 if ear_style == "floppy" else -0.14) + _ear_flop_l
	var rot_r: float = (-0.42 if ear_style == "floppy" else 0.14) + _ear_flop_r

	if ear_style == "floppy":
		var ear_l_c: Vector2 = head_c + Vector2(-21.0 * sx, 3.0 * sy).rotated(head_rot)
		var ear_r_c: Vector2 = head_c + Vector2(21.0 * sx, 3.0 * sy).rotated(head_rot)
		CandyDraw.draw_ellipse_outlined(c, ear_l_c, Vector2(9.2 * sx, 17.8 * sy), fur_color, CandyDraw.OUTLINE, 3.2, rot_l + head_rot, 18)
		CandyDraw.draw_ellipse_outlined(c, ear_r_c, Vector2(9.2 * sx, 17.8 * sy), fur_color, CandyDraw.OUTLINE, 3.2, rot_r + head_rot, 18)
		var in_l: PackedVector2Array = CandyDraw.make_ellipse_points(ear_l_c + Vector2(1.0, 2.0), Vector2(4.4 * sx, 10.0 * sy), 12, rot_l + head_rot)
		var in_r: PackedVector2Array = CandyDraw.make_ellipse_points(ear_r_c + Vector2(-1.0, 2.0), Vector2(4.4 * sx, 10.0 * sy), 12, rot_r + head_rot)
		c.draw_colored_polygon(in_l, ear_inner_color)
		c.draw_colored_polygon(in_r, ear_inner_color)
	else:
		var ear_l_c: Vector2 = head_c + Vector2(-10.5 * sx, -24.0 * sy).rotated(head_rot)
		var ear_r_c: Vector2 = head_c + Vector2(10.5 * sx, -24.0 * sy).rotated(head_rot)
		CandyDraw.draw_ellipse_outlined(c, ear_l_c, Vector2(7.6 * sx, 17.8 * sy), fur_color, CandyDraw.OUTLINE, 3.2, rot_l + head_rot, 18)
		CandyDraw.draw_ellipse_outlined(c, ear_r_c, Vector2(7.6 * sx, 17.8 * sy), fur_color, CandyDraw.OUTLINE, 3.2, rot_r + head_rot, 18)
		var in_l: PackedVector2Array = CandyDraw.make_ellipse_points(ear_l_c + Vector2(0.5, 2.0), Vector2(3.8 * sx, 10.5 * sy), 12, rot_l + head_rot)
		var in_r: PackedVector2Array = CandyDraw.make_ellipse_points(ear_r_c + Vector2(-0.5, 2.0), Vector2(3.8 * sx, 10.5 * sy), 12, rot_r + head_rot)
		c.draw_colored_polygon(in_l, ear_inner_color)
		c.draw_colored_polygon(in_r, ear_inner_color)

	# 6) Big round chubby-cheeked mochi head
	CandyDraw.draw_ellipse_outlined(c, head_c, Vector2(22.5 * sx, 19.5 * sy), fur_color, CandyDraw.OUTLINE, 3.4, head_rot, 26)
	CandyDraw.draw_glossy_highlight(c, head_c + Vector2(-6.5 * sx, -11.0 * sy).rotated(head_rot), Vector2(6.2 * sx, 3.0 * sy), -0.3 + head_rot, 0.42)

	# 7) Rosy pink cheeks
	var cheek_l: PackedVector2Array = CandyDraw.make_ellipse_points(head_c + Vector2(-12.5 * sx, 4.2 * sy).rotated(head_rot), Vector2(5.4 * sx, 3.2 * sy), 14, head_rot)
	var cheek_r: PackedVector2Array = CandyDraw.make_ellipse_points(head_c + Vector2(12.5 * sx, 4.2 * sy).rotated(head_rot), Vector2(5.4 * sx, 3.2 * sy), 14, head_rot)
	c.draw_colored_polygon(cheek_l, blush_color)
	c.draw_colored_polygon(cheek_r, blush_color)

	# 8) Expressive starry big eyes
	var eye_l: Vector2 = head_c + Vector2(-8.2 * sx, -1.0 * sy).rotated(head_rot)
	var eye_r: Vector2 = head_c + Vector2(8.2 * sx, -1.0 * sy).rotated(head_rot)
	if _is_happy_eyes():
		c.draw_arc(eye_l + Vector2(0.0, 2.0), 4.4, PI * 1.12, PI * 1.88, 10, CandyDraw.OUTLINE_DARK, 2.8, true)
		c.draw_arc(eye_r + Vector2(0.0, 2.0), 4.4, PI * 1.12, PI * 1.88, 10, CandyDraw.OUTLINE_DARK, 2.8, true)
	elif _is_blinking() or _is_sleeping_eyes():
		c.draw_arc(eye_l + Vector2(0.0, -0.5), 4.2, 0.15, PI - 0.15, 10, CandyDraw.OUTLINE_DARK, 2.6, true)
		c.draw_arc(eye_r + Vector2(0.0, -0.5), 4.2, 0.15, PI - 0.15, 10, CandyDraw.OUTLINE_DARK, 2.6, true)
	else:
		c.draw_circle(eye_l, 4.2, CandyDraw.OUTLINE_DARK)
		c.draw_circle(eye_r, 4.2, CandyDraw.OUTLINE_DARK)
		c.draw_circle(eye_l + Vector2(-1.4, -1.5), 1.65, Color.WHITE)
		c.draw_circle(eye_r + Vector2(-1.4, -1.5), 1.65, Color.WHITE)
		c.draw_circle(eye_l + Vector2(1.4, 1.3), 0.9, Color(1.0, 0.96, 0.88, 0.9))
		c.draw_circle(eye_r + Vector2(1.4, 1.3), 0.9, Color(1.0, 0.96, 0.88, 0.9))

	# 9) Cute tiny pink nose + 'w' mouth
	var nose_c: Vector2 = head_c + Vector2(0.0, 2.4 * sy).rotated(head_rot)
	c.draw_circle(nose_c, 2.1, CandyDraw.PINK_DEEP)
	c.draw_arc(nose_c + Vector2(-2.6, 2.2), 2.7, 0.05, PI * 0.92, 8, CandyDraw.OUTLINE, 2.0, true)
	c.draw_arc(nose_c + Vector2(2.6, 2.2), 2.7, 0.08, PI * 0.95, 8, CandyDraw.OUTLINE, 2.0, true)

	# 10) Subtle default ear ribbon if no Wardrobe hat is equipped
	if get_equipped_costume_id("hat").is_empty():
		if is_high_rarity():
			CandyDraw.draw_ribbon_bow(c, head_c + Vector2(9.5 * sx, -15.5 * sy), 0.68, accent_color, 2.0)
			CandyDraw.draw_star(c, head_c + Vector2(0.0, -21.0 * sy), 6.8, 3.2, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.7)
		else:
			CandyDraw.draw_ribbon_bow(c, head_c + Vector2(9.5 * sx, -14.5 * sy), 0.65, accent_color, 1.9)


# ==============================================================================
# Wearable Costume Slot 1: OUTFIT (Apron, Lace Dress, Baker Vest, Starry Cape, Kimono, Coat)
# ==============================================================================
func _draw_costume_outfit(c: CanvasItem, anchors: Dictionary) -> void:
	var info: Dictionary = equipped_costumes.get("outfit", {}) as Dictionary
	if info.is_empty():
		return
	var pid: String = str(info.get("id", ""))
	var col: Color = info.get("color", CandyDraw.PINK_SOFT) as Color
	var acc: Color = info.get("accent", CandyDraw.CREAM) as Color
	var pos: Vector2 = anchors["outfit"] as Vector2
	var lag: Vector2 = _hat_spring_off * 0.22
	var center: Vector2 = pos + lag

	# Optional PNG override: assets/art/bunnies/outfits/<id>.png
	var tex: Variant = info.get("texture", null)
	if tex is Texture2D:
		var dest := Rect2(center.x - 22.0, center.y - 16.0, 44.0, 32.0)
		c.draw_texture_rect(tex as Texture2D, dest, false, Color.WHITE)
		return

	var low: String = pid.to_lower()
	var sx: float = _pose_sx
	var sy: float = _pose_sy

	if low.contains("star") or low.contains("cape") or low.contains("cloak") or low.contains("oracle"):
		# Starry lace wizard cape with scalloped golden trim & star clasp
		var cape_pts := PackedVector2Array([
			center + Vector2(-12.0 * sx, -8.5 * sy),
			center + Vector2(12.0 * sx, -8.5 * sy),
			center + Vector2(18.5 * sx, 11.5 * sy),
			center + Vector2(0.0, 14.5 * sy),
			center + Vector2(-18.5 * sx, 11.5 * sy),
		])
		c.draw_colored_polygon(cape_pts, col)
		var cape_loop := PackedVector2Array(cape_pts)
		cape_loop.append(cape_pts[0])
		c.draw_polyline(cape_loop, CandyDraw.OUTLINE, 2.2, true)
		c.draw_line(center + Vector2(-16.5 * sx, 9.0 * sy), center + Vector2(0.0, 11.8 * sy), acc, 2.2, true)
		c.draw_line(center + Vector2(0.0, 11.8 * sy), center + Vector2(16.5 * sx, 9.0 * sy), acc, 2.2, true)
		CandyDraw.draw_star(c, center + Vector2(0.0, -7.2 * sy), 5.2, 2.5, acc, CandyDraw.OUTLINE, 1.4)
		CandyDraw.draw_sparkle(c, center + Vector2(-8.0 * sx, 4.0 * sy), 3.0, acc)
		CandyDraw.draw_sparkle(c, center + Vector2(9.0 * sx, 3.0 * sy), 2.8, acc)
	elif low.contains("berry") or low.contains("dress") or low.contains("lace"):
		# Layered strawberry lace cupcake dress collar & ruffled skirt
		var skirt := PackedVector2Array([
			center + Vector2(-11.5 * sx, -7.0 * sy),
			center + Vector2(11.5 * sx, -7.0 * sy),
			center + Vector2(17.5 * sx, 11.0 * sy),
			center + Vector2(-17.5 * sx, 11.0 * sy),
		])
		c.draw_colored_polygon(skirt, col)
		var sk_loop := PackedVector2Array(skirt)
		sk_loop.append(skirt[0])
		c.draw_polyline(sk_loop, CandyDraw.OUTLINE, 2.1, true)
		# Scalloped lace frills along bottom
		for i in range(5):
			var fx: float = lerpf(-13.5, 13.5, float(i) / 4.0) * sx
			CandyDraw.draw_circle_outlined(c, center + Vector2(fx, 10.5 * sy), 3.6, Color.WHITE, CandyDraw.OUTLINE, 1.4)
		# Cute waist sash & bow
		c.draw_line(center + Vector2(-11.5 * sx, -3.5 * sy), center + Vector2(11.5 * sx, -3.5 * sy), acc, 3.2, true)
		CandyDraw.draw_ribbon_bow(c, center + Vector2(0.0, -5.5 * sy), 0.56, acc, 1.6)
	elif low.contains("sakura") or low.contains("kimono"):
		# Crossover kimono robe with wide obi sash & cherry blossom knot
		var robe := Rect2(center.x - 14.0 * sx, center.y - 7.5 * sy, 28.0 * sx, 20.0 * sy)
		CandyDraw.draw_rounded_rect(c, robe, col, 6.5, CandyDraw.OUTLINE, 2.1)
		c.draw_line(center + Vector2(-9.0 * sx, -7.5 * sy), center + Vector2(5.0 * sx, 1.5 * sy), acc, 3.0, true)
		c.draw_line(center + Vector2(9.0 * sx, -7.5 * sy), center + Vector2(-5.0 * sx, 1.5 * sy), acc.darkened(0.08), 2.6, true)
		CandyDraw.draw_rounded_rect(c, Rect2(center.x - 13.5 * sx, center.y + 0.5 * sy, 27.0 * sx, 6.5 * sy), acc, 3.0, CandyDraw.OUTLINE, 1.7)
		CandyDraw.draw_ribbon_bow(c, center + Vector2(0.0, 3.5 * sy), 0.48, CandyDraw.PINK_DEEP, 1.5)
	elif low.contains("winter") or low.contains("coat") or low.contains("velvet"):
		# Red velvet winter coat with fluffy white cloud-puff fur collar & pearl buttons
		var coat := Rect2(center.x - 14.5 * sx, center.y - 7.0 * sy, 29.0 * sx, 20.5 * sy)
		CandyDraw.draw_rounded_rect(c, coat, col, 7.5, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_cloud_puff(c, center + Vector2(0.0, -7.0 * sy), 27.0 * sx, 9.0 * sy, acc, CandyDraw.OUTLINE, 1.7)
		CandyDraw.draw_circle_outlined(c, center + Vector2(0.0, 1.0 * sy), 2.3, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_circle_outlined(c, center + Vector2(0.0, 7.5 * sy), 2.3, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.2)
	elif low.contains("baker") or low.contains("vest") or low.contains("plaid"):
		# Caramel gingham baking waistcoat with cream collar & gold buttons
		var vest := Rect2(center.x - 13.8 * sx, center.y - 7.0 * sy, 27.6 * sx, 19.5 * sy)
		CandyDraw.draw_rounded_rect(c, vest, col, 6.5, CandyDraw.OUTLINE, 2.1)
		c.draw_line(center + Vector2(-6.0 * sx, -6.5 * sy), center + Vector2(-6.0 * sx, 11.5 * sy), acc, 1.6, true)
		c.draw_line(center + Vector2(6.0 * sx, -6.5 * sy), center + Vector2(6.0 * sx, 11.5 * sy), acc, 1.6, true)
		c.draw_line(center + Vector2(-12.5 * sx, 2.5 * sy), center + Vector2(12.5 * sx, 2.5 * sy), acc, 1.6, true)
		# Crisp collar & tiny bow tie
		CandyDraw.draw_ellipse_outlined(c, center + Vector2(-5.5 * sx, -7.2 * sy), Vector2(5.2 * sx, 3.0 * sy), acc, CandyDraw.OUTLINE, 1.5, 0.25, 10)
		CandyDraw.draw_ellipse_outlined(c, center + Vector2(5.5 * sx, -7.2 * sy), Vector2(5.2 * sx, 3.0 * sy), acc, CandyDraw.OUTLINE, 1.5, -0.25, 10)
		CandyDraw.draw_ribbon_bow(c, center + Vector2(0.0, -6.2 * sy), 0.45, CandyDraw.WOOD_DARK, 1.4)
	else:
		# Signature Cinna / Cafe striped pastry apron with front pocket & ribbon tie
		var apron := Rect2(center.x - 13.5 * sx, center.y - 6.8 * sy, 27.0 * sx, 19.5 * sy)
		CandyDraw.draw_rounded_rect(c, apron, col, 7.0, CandyDraw.OUTLINE, 2.1)
		for si in range(-1, 2):
			var line_x: float = center.x + float(si) * 6.5 * sx
			c.draw_line(Vector2(line_x, apron.position.y + 2.5), Vector2(line_x, apron.end.y - 2.5), Color(1.0, 1.0, 1.0, 0.55), 2.0, true)
		CandyDraw.draw_rounded_rect(c, Rect2(center.x - 6.5 * sx, center.y + 2.5 * sy, 13.0 * sx, 7.2 * sy), CandyDraw.CREAM, 3.5, CandyDraw.OUTLINE, 1.6)
		CandyDraw.draw_ribbon_bow(c, center + Vector2(0.0, -7.2 * sy), 0.50, acc.lightened(0.25), 1.5)


# ==============================================================================
# Wearable Costume Slot 2: FACE (Cocoa Glasses, Star Blush, Strawberry Stickers, Monocle)
# ==============================================================================
func _draw_costume_face(c: CanvasItem, anchors: Dictionary) -> void:
	var info: Dictionary = equipped_costumes.get("face", {}) as Dictionary
	if info.is_empty():
		return
	var pid: String = str(info.get("id", ""))
	var col: Color = info.get("color", CandyDraw.PINK_SOFT) as Color
	var acc: Color = info.get("accent", CandyDraw.STAR_YELLOW) as Color
	var face_c: Vector2 = (anchors["face"] as Vector2) + _hat_spring_off * 0.35
	var eye_l: Vector2 = (anchors["eye_l"] as Vector2) + _hat_spring_off * 0.35
	var eye_r: Vector2 = (anchors["eye_r"] as Vector2) + _hat_spring_off * 0.35

	# Optional PNG override: assets/art/bunnies/faces/<id>.png
	var tex: Variant = info.get("texture", null)
	if tex is Texture2D:
		var dest := Rect2(face_c.x - 18.0, face_c.y - 12.0, 36.0, 24.0)
		c.draw_texture_rect(tex as Texture2D, dest, false, Color.WHITE)
		return

	var low: String = pid.to_lower()
	var cheek_l: Vector2 = eye_l + Vector2(-3.5, 5.2)
	var cheek_r: Vector2 = eye_r + Vector2(3.5, 5.2)

	if low.contains("glass") or low.contains("baker") or low.contains("spec"):
		# Adorable round cocoa-rimmed reading glasses + tiny glossy lens glint!
		var lens_r: float = 6.2
		c.draw_circle(eye_l, lens_r, Color(1.0, 0.99, 0.94, 0.24))
		c.draw_circle(eye_r, lens_r, Color(1.0, 0.99, 0.94, 0.24))
		c.draw_arc(eye_l, lens_r, 0.0, TAU, 20, CandyDraw.OUTLINE_DARK, 2.0, true)
		c.draw_arc(eye_r, lens_r, 0.0, TAU, 20, CandyDraw.OUTLINE_DARK, 2.0, true)
		c.draw_line(eye_l + Vector2(lens_r, -0.5), eye_r + Vector2(-lens_r, -0.5), CandyDraw.OUTLINE_DARK, 1.9, true)
		c.draw_circle(eye_l + Vector2(-2.2, -2.4), 1.4, Color(1.0, 1.0, 1.0, 0.72))
		c.draw_circle(eye_r + Vector2(-2.2, -2.4), 1.4, Color(1.0, 1.0, 1.0, 0.72))
		if low.contains("baker"):
			# Cute tiny flour dusting blush on cheek
			c.draw_circle(cheek_r + Vector2(1.0, 0.5), 2.8, Color(1.0, 0.98, 0.94, 0.85))
	elif low.contains("monocle"):
		# Dapper golden monocle with slender beaded chain
		c.draw_circle(eye_r, 6.4, Color(1.0, 0.98, 0.88, 0.25))
		c.draw_arc(eye_r, 6.4, 0.0, TAU, 20, CandyDraw.STAR_GOLD, 2.1, true)
		c.draw_arc(eye_r, 7.2, 0.0, TAU, 20, CandyDraw.OUTLINE, 1.1, true)
		c.draw_line(eye_r + Vector2(6.0, 2.0), eye_r + Vector2(8.5, 11.5), CandyDraw.STAR_GOLD, 1.4, true)
	elif low.contains("star") or low.contains("oracle"):
		# Shimmering golden star blush stickers & tiny starlight teardrops under eyes
		CandyDraw.draw_star(c, cheek_l, 4.4, 2.0, acc, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_star(c, cheek_r, 4.4, 2.0, acc, CandyDraw.OUTLINE, 1.2)
		c.draw_circle(eye_l + Vector2(0.0, 4.8), 1.5, col.lightened(0.15))
		c.draw_circle(eye_r + Vector2(0.0, 4.8), 1.5, col.lightened(0.15))
	elif low.contains("berry") or low.contains("heart"):
		# Rosy pink cheek glow + tiny heart/strawberry sticker
		c.draw_circle(cheek_l, 4.2, Color(col.r, col.g, col.b, 0.75))
		c.draw_circle(cheek_r, 4.2, Color(col.r, col.g, col.b, 0.75))
		CandyDraw.draw_heart(c, cheek_r + Vector2(1.5, -0.5), 6.5, acc, CandyDraw.OUTLINE, 1.1)
	elif low.contains("sakura") or low.contains("petal") or low.contains("flower"):
		# Soft blossom blush + pink sakura petal on cheek
		c.draw_circle(cheek_l, 4.0, Color(col.r, col.g, col.b, 0.72))
		c.draw_circle(cheek_r, 4.0, Color(col.r, col.g, col.b, 0.72))
		CandyDraw.draw_ellipse_outlined(c, cheek_l + Vector2(-1.0, 0.0), Vector2(3.6, 2.2), acc, CandyDraw.OUTLINE, 1.1, -0.4, 10)
		CandyDraw.draw_ellipse_outlined(c, cheek_r + Vector2(1.0, 0.0), Vector2(3.6, 2.2), acc, CandyDraw.OUTLINE, 1.1, 0.4, 10)
	elif low.contains("winter") or low.contains("apple") or low.contains("scarf"):
		# Warm winter apple-red cheek flush + frost crystal twinkle
		c.draw_circle(cheek_l, 4.4, Color(col.r, col.g, col.b, 0.78))
		c.draw_circle(cheek_r, 4.4, Color(col.r, col.g, col.b, 0.78))
		CandyDraw.draw_sparkle(c, cheek_l + Vector2(-1.5, -1.5), 2.6, acc)
		CandyDraw.draw_sparkle(c, cheek_r + Vector2(1.5, -1.5), 2.6, acc)
	elif low.contains("ribbon"):
		# Cute rosy cheek ribbon decal
		c.draw_circle(cheek_l, 3.8, Color(col.r, col.g, col.b, 0.65))
		c.draw_circle(cheek_r, 3.8, Color(col.r, col.g, col.b, 0.65))
		CandyDraw.draw_ribbon_bow(c, cheek_r + Vector2(2.0, -1.0), 0.36, acc, 1.2)
	else:
		# Fluffy cream-cinnamon cloud cheek stickers
		CandyDraw.draw_cloud_puff(c, cheek_l, 8.8, 5.2, col, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_cloud_puff(c, cheek_r, 8.8, 5.2, col, CandyDraw.OUTLINE, 1.2)
		c.draw_circle(cheek_l + Vector2(-1.2, -0.8), 1.1, acc)
		c.draw_circle(cheek_r + Vector2(1.2, -0.8), 1.1, acc)


# ==============================================================================
# Wearable Costume Slot 3: HAT (Spring-lagged Chef Toque, Beret, Crown, Witch, Sailor, Wreath, Winter)
# ==============================================================================
func _draw_costume_hat(c: CanvasItem, anchors: Dictionary) -> void:
	var info: Dictionary = equipped_costumes.get("hat", {}) as Dictionary
	if info.is_empty():
		return
	var pid: String = str(info.get("id", ""))
	var col: Color = info.get("color", CandyDraw.CREAM) as Color
	var acc: Color = info.get("accent", CandyDraw.PINK_SOFT) as Color
	var hat_anchor: Vector2 = (anchors["hat"] as Vector2) + _hat_spring_off

	# Apply extra bouncy spring rotation right around the hat anchor!
	var prev_origin := Vector2(_pose_extra_x, 3.0 + _pose_body_y)
	var world_hat_off := Vector2(hat_anchor.x * facing_dir, hat_anchor.y).rotated(_pose_tilt)
	c.draw_set_transform(prev_origin + world_hat_off, _pose_tilt + _hat_spring_rot * facing_dir, Vector2(facing_dir, 1.0))

	# Optional PNG override: assets/art/bunnies/hats/<id>.png
	var tex: Variant = info.get("texture", null)
	if tex is Texture2D:
		var dest := Rect2(-22.0, -24.0, 44.0, 30.0)
		c.draw_texture_rect(tex as Texture2D, dest, false, Color.WHITE)
		c.draw_set_transform(prev_origin, _pose_tilt, Vector2(facing_dir, 1.0))
		return

	var low: String = pid.to_lower()

	if low.contains("baker") or low.contains("chef") or low.contains("toque"):
		# Plump pleated pastry chef toque with caramel headband
		CandyDraw.draw_cloud_puff(c, Vector2(0.0, -11.5), 27.0, 15.0, col, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_rounded_rect(c, Rect2(-10.5, -6.0, 21.0, 7.2), acc, 3.2, CandyDraw.OUTLINE, 2.0)
		c.draw_line(Vector2(-4.5, -15.5), Vector2(-3.5, -6.5), CandyDraw.OUTLINE.lightened(0.28), 1.4, true)
		c.draw_line(Vector2(4.5, -15.5), Vector2(3.5, -6.5), CandyDraw.OUTLINE.lightened(0.28), 1.4, true)
	elif low.contains("star") or low.contains("witch") or low.contains("oracle"):
		# Whimsical pointed sugar-witch astrologer hat with crescent moon & gold star
		CandyDraw.draw_ellipse_outlined(c, Vector2(0.0, -1.0), Vector2(18.5, 5.2), col.darkened(0.08), CandyDraw.OUTLINE, 2.2, -0.05, 18)
		var cone := PackedVector2Array([
			Vector2(-11.5, -2.0),
			Vector2(11.0, -2.0),
			Vector2(5.5, -17.0),
			Vector2(12.5, -22.0),
			Vector2(-2.5, -20.5),
		])
		c.draw_colored_polygon(cone, col)
		var cone_loop := PackedVector2Array(cone)
		cone_loop.append(cone[0])
		c.draw_polyline(cone_loop, CandyDraw.OUTLINE, 2.2, true)
		# Golden ribbon band & glowing star tip
		c.draw_line(Vector2(-10.0, -4.0), Vector2(10.0, -4.0), acc, 3.2, true)
		CandyDraw.draw_star(c, Vector2(12.5, -22.0), 4.8, 2.2, acc, CandyDraw.OUTLINE, 1.3)
		CandyDraw.draw_circle_outlined(c, Vector2(-1.5, -10.5), 3.2, acc, CandyDraw.OUTLINE, 1.2)
		c.draw_circle(Vector2(0.0, -11.0), 2.5, col) # crescent cutout!
	elif low.contains("crown") or low.contains("royal") or low.contains("king"):
		# Golden princess/royal crown with pink sugar gems
		var crown := PackedVector2Array([
			Vector2(-11.0, 0.0),
			Vector2(-13.0, -12.5),
			Vector2(-5.5, -6.5),
			Vector2(0.0, -15.5),
			Vector2(5.5, -6.5),
			Vector2(13.0, -12.5),
			Vector2(11.0, 0.0),
		])
		c.draw_colored_polygon(crown, col)
		var cr_loop := PackedVector2Array(crown)
		cr_loop.append(crown[0])
		c.draw_polyline(cr_loop, CandyDraw.OUTLINE, 2.1, true)
		CandyDraw.draw_circle_outlined(c, Vector2(0.0, -4.8), 2.6, acc, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_circle_outlined(c, Vector2(-7.0, -3.8), 2.0, CandyDraw.MINT_LIGHT, CandyDraw.OUTLINE, 1.1)
		CandyDraw.draw_circle_outlined(c, Vector2(7.0, -3.8), 2.0, CandyDraw.MINT_LIGHT, CandyDraw.OUTLINE, 1.1)
	elif low.contains("berry") or low.contains("beret"):
		# Plump strawberry-cream beret with ribbon bow & cute berry stem
		CandyDraw.draw_ellipse_outlined(c, Vector2(-1.0, -6.5), Vector2(16.0, 8.8), col, CandyDraw.OUTLINE, 2.2, -0.14, 18)
		CandyDraw.draw_rounded_rect(c, Rect2(-11.0, -2.8, 21.5, 4.6), acc, 2.2, CandyDraw.OUTLINE, 1.8)
		c.draw_line(Vector2(-2.5, -14.5), Vector2(-4.5, -18.0), CandyDraw.OUTLINE, 2.2, true)
		CandyDraw.draw_ribbon_bow(c, Vector2(9.5, -7.5), 0.56, CandyDraw.PINK_DEEP, 1.6)
		CandyDraw.draw_glossy_highlight(c, Vector2(-6.5, -9.5), Vector2(4.2, 2.0), -0.35, 0.58)
	elif low.contains("sakura") or low.contains("wreath") or low.contains("flower"):
		# Cherry-blossom floral wreath & silk ribbon hairpin
		var blossoms := [Vector2(-11.0, -2.0), Vector2(-4.0, -5.5), Vector2(4.5, -5.5), Vector2(11.5, -2.0)]
		for bi in range(blossoms.size()):
			var bp: Vector2 = blossoms[bi] as Vector2
			var bcol: Color = col if bi % 2 == 0 else acc
			CandyDraw.draw_circle_outlined(c, bp, 4.6, bcol, CandyDraw.OUTLINE, 1.6)
			c.draw_circle(bp, 1.6, CandyDraw.STAR_YELLOW)
		CandyDraw.draw_ribbon_bow(c, Vector2(10.0, -8.5), 0.52, acc, 1.5)
	elif low.contains("winter") or low.contains("snow") or low.contains("fluff"):
		# Cozy winter knitted snow-pompom beanie with plush fur cuff
		CandyDraw.draw_arch_outlined(c, Rect2(-13.5, -15.5, 27.0, 14.5), col, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_cloud_puff(c, Vector2(0.0, -1.5), 29.0, 8.2, acc, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_circle_outlined(c, Vector2(0.0, -17.5), 4.6, acc, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_sparkle(c, Vector2(0.0, -9.0), 3.6, Color.WHITE)
	elif low.contains("sailor") or low.contains("navy"):
		# Crisp pastel sailor cap with upturned brim & twin ribbon tails
		CandyDraw.draw_ellipse_outlined(c, Vector2(0.0, -6.0), Vector2(14.0, 6.8), col, CandyDraw.OUTLINE, 2.1, 0.0, 16)
		CandyDraw.draw_rounded_rect(c, Rect2(-12.0, -4.5, 24.0, 5.5), acc, 2.6, CandyDraw.OUTLINE, 1.9)
		CandyDraw.draw_ribbon_bow(c, Vector2(-10.5, -2.0), 0.45, Color("#5D8BC4"), 1.5)
	elif low.contains("cinna") or low.contains("cafe") or low.contains("coffee"):
		# Signature Cinnamoroll mint-ribbon barista cap!
		CandyDraw.draw_ellipse_outlined(c, Vector2(0.0, -7.2), Vector2(15.2, 8.2), col, CandyDraw.OUTLINE, 2.2, -0.08, 18)
		CandyDraw.draw_rounded_rect(c, Rect2(-12.0, -3.5, 24.0, 5.2), acc, 2.5, CandyDraw.OUTLINE, 1.9)
		CandyDraw.draw_ribbon_bow(c, Vector2(8.5, -3.8), 0.52, acc.darkened(0.08), 1.6)
		CandyDraw.draw_glossy_highlight(c, Vector2(-5.5, -10.0), Vector2(4.0, 1.8), -0.3, 0.6)
	else:
		# Classic oversized pastel bunny ribbon bow
		CandyDraw.draw_ribbon_bow(c, Vector2(2.0, -5.5), 0.92, col, 2.1)
		CandyDraw.draw_circle_outlined(c, Vector2(2.0, -5.5), 3.4, acc, CandyDraw.OUTLINE, 1.5)

	# Restore regular FrontVisuals transform
	c.draw_set_transform(prev_origin, _pose_tilt, Vector2(facing_dir, 1.0))


# ==============================================================================
# Wearable Costume Slot 4: HAND + State-Driven Working Ladle/Whisk Action Cue
# ==============================================================================
func _draw_costume_hand_and_action_cues(c: CanvasItem, anchors: Dictionary) -> void:
	# When actively carrying the glowing candy basket during DELIVERING, paws hold the basket
	if carrying_candy:
		return

	var info: Dictionary = equipped_costumes.get("hand", {}) as Dictionary
	var hand_anchor: Vector2 = anchors["hand"] as Vector2
	var prev_origin := Vector2(_pose_extra_x, 3.0 + _pose_body_y)
	var world_hand_off := Vector2(hand_anchor.x * facing_dir, hand_anchor.y).rotated(_pose_tilt)
	var swing_rot: float = _hand_spring_rot
	c.draw_set_transform(prev_origin + world_hand_off, _pose_tilt + swing_rot * facing_dir, Vector2(facing_dir, 1.0))

	if not info.is_empty():
		_draw_equipped_hand_item(c, info)
	elif rig_state == RigState.WORKING and is_working:
		# State-driven WORKING cue: cute wooden stirring ladle / whisk bobbing beside paw!
		_draw_working_stirring_ladle(c)

	c.draw_set_transform(prev_origin, _pose_tilt, Vector2(facing_dir, 1.0))


func _draw_equipped_hand_item(c: CanvasItem, info: Dictionary) -> void:
	var pid: String = str(info.get("id", ""))
	var col: Color = info.get("color", CandyDraw.STAR_YELLOW) as Color
	var acc: Color = info.get("accent", CandyDraw.PINK_SOFT) as Color

	# Optional PNG override: assets/art/bunnies/hands/<id>.png
	var tex: Variant = info.get("texture", null)
	if tex is Texture2D:
		var dest := Rect2(-13.0, -22.0, 26.0, 28.0)
		c.draw_texture_rect(tex as Texture2D, dest, false, Color.WHITE)
		return

	var low: String = pid.to_lower()

	if low.contains("star") or low.contains("wand") or low.contains("magic"):
		# Glowing golden star sugar-wand with dreamy aura & sparkle
		c.draw_line(Vector2(0.0, 8.0), Vector2(3.5, -12.0), CandyDraw.OUTLINE, 4.4, true)
		c.draw_line(Vector2(0.0, 8.0), Vector2(3.5, -12.0), acc.lightened(0.2), 2.2, true)
		var glow_a: float = 0.28 + 0.16 * sin(_time * 5.2 + _phase_offset)
		c.draw_circle(Vector2(4.0, -14.0), 10.5, Color(col.r, col.g, col.b, glow_a))
		CandyDraw.draw_star(c, Vector2(4.0, -14.0), 7.2, 3.4, col, CandyDraw.OUTLINE, 1.6, _time * 0.6)
		CandyDraw.draw_sparkle(c, Vector2(10.5, -20.0), 3.6, Color(1.0, 0.99, 0.80, 0.95))
	elif low.contains("baker") or low.contains("whisk") or low.contains("ladle"):
		# Honey waffle pastry whisk with wood handle
		c.draw_line(Vector2(0.0, 7.5), Vector2(1.5, -5.0), CandyDraw.OUTLINE, 4.8, true)
		c.draw_line(Vector2(0.0, 7.5), Vector2(1.5, -5.0), acc, 2.6, true)
		CandyDraw.draw_ellipse_outlined(c, Vector2(2.2, -12.0), Vector2(5.2, 7.6), Color(col.r, col.g, col.b, 0.48), CandyDraw.OUTLINE, 1.7, 0.12, 14)
		c.draw_line(Vector2(1.5, -5.0), Vector2(2.8, -19.2), CandyDraw.OUTLINE, 1.4, true)
		CandyDraw.draw_sparkle(c, Vector2(7.5, -16.0), 3.0, CandyDraw.STAR_YELLOW)
	elif low.contains("berry") or low.contains("cupcake") or low.contains("macaron"):
		# Adorable mini frosted cupcake / macaron stack
		CandyDraw.draw_rounded_rect(c, Rect2(-6.5, -5.0, 13.0, 9.5), acc, 3.2, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_cloud_puff(c, Vector2(0.0, -7.5), 16.5, 9.5, col, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_circle_outlined(c, Vector2(0.0, -13.0), 2.6, CandyDraw.PINK_DEEP, CandyDraw.OUTLINE, 1.2)
	elif low.contains("sakura") or low.contains("dango") or low.contains("flower"):
		# Tri-color sakura hanami dango skewer (pink, cream, matcha)!
		c.draw_line(Vector2(0.0, 8.0), Vector2(2.5, -15.5), CandyDraw.OUTLINE, 2.4, true)
		CandyDraw.draw_circle_outlined(c, Vector2(0.7, -2.0), 4.0, acc, CandyDraw.OUTLINE, 1.6)
		CandyDraw.draw_circle_outlined(c, Vector2(1.5, -8.5), 4.0, Color("#FFFDF8"), CandyDraw.OUTLINE, 1.6)
		CandyDraw.draw_circle_outlined(c, Vector2(2.3, -15.0), 4.0, col, CandyDraw.OUTLINE, 1.6)
	elif low.contains("cinna") or low.contains("coffee") or low.contains("winter") or low.contains("mug") or low.contains("cocoa"):
		# Cozy café pour-over kettle / steaming hot cocoa mug with marshmallow!
		CandyDraw.draw_rounded_rect(c, Rect2(-6.5, -8.0, 13.0, 12.0), col, 4.0, CandyDraw.OUTLINE, 1.9)
		c.draw_arc(Vector2(6.5, -2.0), 3.6, -PI * 0.5, PI * 0.5, 10, CandyDraw.OUTLINE, 2.2, true)
		CandyDraw.draw_circle_outlined(c, Vector2(-2.0, -8.8), 2.5, acc, CandyDraw.OUTLINE, 1.2)
		CandyDraw.draw_circle_outlined(c, Vector2(2.2, -9.0), 2.3, acc, CandyDraw.OUTLINE, 1.2)
		var st_y: float = -13.5 - fmod(_time * 6.0 + _phase_offset, 5.0)
		c.draw_circle(Vector2(sin(_time * 3.0) * 1.8, st_y), 2.2, Color(1.0, 0.99, 0.96, 0.62))
	elif low.contains("lollipop") or low.contains("candy"):
		# Swirled pastel sugar lollipop
		c.draw_line(Vector2(0.0, 8.5), Vector2(1.5, -7.5), CandyDraw.OUTLINE, 2.6, true)
		CandyDraw.draw_circle_outlined(c, Vector2(2.0, -13.0), 6.8, col, CandyDraw.OUTLINE, 2.0)
		c.draw_arc(Vector2(2.0, -13.0), 3.8, 0.2, PI * 1.6, 12, acc, 2.0, true)
	else:
		# Sweet pastel candy flower charm
		c.draw_line(Vector2(0.0, 8.0), Vector2(1.5, -9.0), CandyDraw.OUTLINE, 2.5, true)
		for fi in range(5):
			var fa: float = TAU * float(fi) / 5.0
			CandyDraw.draw_circle_outlined(c, Vector2(1.5, -11.5) + Vector2(cos(fa), sin(fa)) * 4.2, 3.0, col, CandyDraw.OUTLINE, 1.3)
		CandyDraw.draw_circle_outlined(c, Vector2(1.5, -11.5), 2.6, acc, CandyDraw.OUTLINE, 1.2)


func _draw_working_stirring_ladle(c: CanvasItem) -> void:
	# Cute wooden candy-stirring ladle with gentle warm caramel sheen while WORKING
	c.draw_line(Vector2(-1.5, 6.0), Vector2(3.5, -11.5), CandyDraw.OUTLINE, 5.0, true)
	c.draw_line(Vector2(-1.5, 6.0), Vector2(3.5, -11.5), CandyDraw.WOOD_LIGHT, 2.7, true)
	CandyDraw.draw_ellipse_outlined(c, Vector2(4.2, -14.0), Vector2(5.2, 6.2), CandyDraw.WOOD_LIGHT, CandyDraw.OUTLINE, 2.0, 0.22, 14)
	CandyDraw.draw_ellipse_outlined(c, Vector2(4.5, -14.2), Vector2(2.8, 3.6), CandyDraw.WOOD_DARK, Color.TRANSPARENT, 0.0, 0.22, 10)
	var sp_a: float = 0.45 + 0.45 * sin(_time * 6.0 + _phase_offset)
	CandyDraw.draw_sparkle(c, Vector2(9.0, -19.0), 3.0, Color(1.0, 0.96, 0.72, sp_a))


func _draw_carried_candy_basket(c: CanvasItem, center: Vector2) -> void:
	# Soft warm golden glow around the carried candy basket while DELIVERING
	c.draw_circle(center, 15.5, Color(1.0, 0.93, 0.72, 0.32))
	c.draw_arc(center + Vector2(0.0, -4.0), 8.5, PI, TAU, 12, CandyDraw.OUTLINE, 2.4, true)
	CandyDraw.draw_circle_outlined(c, center + Vector2(-4.0, -4.0), 4.6, basket_color, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_circle_outlined(c, center + Vector2(4.0, -4.0), 4.6, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_circle_outlined(c, center + Vector2(0.0, -7.0), 4.4, CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_rounded_rect(c, Rect2(center.x - 10.0, center.y - 2.0, 20.0, 11.0), CandyDraw.WOOD_LIGHT, 4.5, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_sparkle(c, center + Vector2(9.0, -10.0), 4.4, Color(1.0, 0.98, 0.76, 0.95))


func _draw_standalone_fx(c: CanvasItem) -> void:
	for fx_v in _standalone_fx:
		var fx: Dictionary = fx_v as Dictionary
		var t: float = float(fx["age"]) / maxf(0.01, float(fx["max_age"]))
		var alpha: float = clampf(1.0 - maxf(0.0, (t - 0.45) / 0.55), 0.0, 1.0)
		var pos: Vector2 = fx["pos"] as Vector2
		var sz: float = float(fx["size"]) * (0.75 + t * 0.42)
		var col: Color = fx["color"] as Color
		col.a = alpha
		var oc := Color(CandyDraw.OUTLINE.r, CandyDraw.OUTLINE.g, CandyDraw.OUTLINE.b, alpha * 0.9)
		match str(fx["kind"]):
			"zzz":
				c.draw_circle(pos, sz * 0.92, Color(1.0, 0.98, 0.94, alpha * 0.55))
				var hs: float = sz * 0.52
				var z_pts := PackedVector2Array([
					pos + Vector2(-hs, -hs),
					pos + Vector2(hs, -hs),
					pos + Vector2(-hs, hs),
					pos + Vector2(hs, hs),
				])
				c.draw_polyline(z_pts, oc, 3.6, true)
				c.draw_polyline(z_pts, col, 1.9, true)
			"note":
				CandyDraw.draw_ellipse_outlined(c, pos, Vector2(sz * 0.48, sz * 0.36), col, oc, 1.5, -0.35, 10)
				var stem_top: Vector2 = pos + Vector2(sz * 0.40, -sz * 1.15)
				c.draw_line(pos + Vector2(sz * 0.40, 0.0), stem_top, oc, 2.3, true)
				c.draw_line(stem_top, stem_top + Vector2(sz * 0.55, sz * 0.35), oc, 2.3, true)
			_:
				CandyDraw.draw_heart(c, pos, sz, col, oc, 1.4)
