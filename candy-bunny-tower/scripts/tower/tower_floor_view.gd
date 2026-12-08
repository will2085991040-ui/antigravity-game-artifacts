extends Node2D
class_name TowerFloorView
## Renders one cozy 720x360 hero-proportioned cross-section floor of the Candy Tower:
## - Full-bleed native AI PNG support (floor_1.png) with live Day/Night arched window transitions
## - Pastel striped wallpaper & wooden framing fallback for Floors 2+
## - True GPU additive multi-layered concentric radial lighting (selectable lamp styles,
##   fairy lights, flickering stove/hearth fire glow, exterior amber spill, daytime sunbeams!)
## - Clean zero-overlap 4-slot spacing + cozy upper-loft Rest Facility balconies on Floors 2-6
## - Coordinates living 4-state BunnyActor AI (delivery trips, periodic Rest Facility visits, pets)

signal empty_slot_clicked(floor_index: int, slot_index: int)
signal station_selected(station_uid: String, station_node: StationNode)
signal rest_station_selected(rest_uid: String, rest_node: RestStationNode)
signal bunny_selected(bunny_uid: String, bunny_actor: BunnyActor)
signal bunny_door_clicked(bunny_uid: String)

const FLOOR_WIDTH := 720.0
const FLOOR_HEIGHT := 360.0
const WALL_LEFT := 48.0
const WALL_RIGHT := 672.0
const CEILING_H := 36.0
const FLOOR_DECK_Y := 316.0
const SLOT_COUNT := 4

# Clean non-overlapping 4-slot spacing (148-152px pitch across 624px interior):
# Station centered at SLOT_CENTER_X on deck (y = FLOOR_DECK_Y - 12);
# Bunny offset left-front (-44, +2) so it never covers stove embers or cauldron mouth!
const SLOT_CENTER_X := [136.0, 284.0, 436.0, 584.0]
const STATION_POS_X := [136.0, 284.0, 436.0, 584.0]
const BUNNY_OFFSET_X := -44.0
const BUNNY_POS_X := [92.0, 240.0, 392.0, 540.0]
const DOOR_POS_X := [126.0, 266.0, 454.0, 594.0]
const PENDANT_LAMP_X := [274.0, 456.0]

# Cozy upper-left & upper-right mezzanine loft balconies for Floors 2-6 Rest Facilities
# (100% clear of arched windows at x=164..236 & x=484..556, Floor Badge at y=26..52, and stations below y=198!)
const REST_ALCOVE_POS := [Vector2(106.0, 160.0), Vector2(614.0, 160.0)]
const REST_ALCOVE_SCALE := Vector2(0.76, 0.76)

const STATION_SCENE_PATH := "res://scenes/stations/station_node.tscn"
const BUNNY_SCENE_PATH := "res://scenes/bunnies/bunny_actor.tscn"

var floor_index: int = 1 # 1-based floor index matching GameManager & DataRegistry
var active_slot_count: int = SLOT_COUNT
var floor_def: Dictionary = {}
var floor_name: String = "奶霜熬糖工坊"
var theme_id: String = "mint_cream"

var wall_color: Color = CandyDraw.CREAM_ALT
var stripe_color: Color = CandyDraw.MINT_LIGHT
var wood_color: Color = CandyDraw.WOOD_LIGHT

var sunbeam_intensity: float = 0.75
var lamp_glow_intensity: float = 0.0
var sky_color: Color = Color("#CBEAF8")
var is_night: bool = false
var wind_strength: float = 1.0

var _time: float = 0.0
var _focus_flash: float = 0.0
var _using_bg_png: bool = false
var _rest_dispatch_timer: float = 6.5

var _slot_station_uids: Dictionary = {} # slot_index -> station_uid
var _station_nodes: Dictionary = {} # station_uid -> StationNode
var _rest_nodes: Dictionary = {} # rest_uid -> RestStationNode (Floors 2-6)
var _rest_slot_uids: Dictionary = {} # alcove_slot (0..1) -> rest_uid
var _external_rest_targets: Array = [] # Floor 1 courtyard rest targets [{rest_uid, anim_style, floor_local_pos}]
var _occupied_rest_uids: Dictionary = {} # rest_uid -> bunny_uid
var _bunny_actors: Dictionary = {} # bunny_uid -> BunnyActor
var _slot_bunny_uids: Dictionary = {} # slot_index -> bunny_uid

var _actors_container: Node2D = null
var _twilight_veil: Node2D = null
var _light_overlay: Node2D = null
var _badge_label: Label = null
var _empty_slot_labels: Array = []

var _station_scene: PackedScene = null
var _bunny_scene: PackedScene = null

const DEFAULT_FLOOR_PALETTES := [
	{"wall": "#FBF3E0", "stripe": "#DCECE5", "wood": "#D6A577", "name": "奶霜熬糖工坊"},
	{"wall": "#FFF3F6", "stripe": "#FAD6E2", "wood": "#D49B74", "name": "草莓果冻甜阁"},
	{"wall": "#F6F1FC", "stripe": "#E2D6F5", "wood": "#C99672", "name": "薰衣草可可屋"},
	{"wall": "#FFF7E6", "stripe": "#FCE5BA", "wood": "#D8A670", "name": "焦糖布丁烤坊"},
	{"wall": "#EEF8FC", "stripe": "#D3EAF5", "wood": "#C99B78", "name": "薄荷云朵冰房"},
	{"wall": "#F3F8EE", "stripe": "#DCEBD1", "wood": "#CCA070", "name": "抹茶栗子阁楼"},
]


# ==============================================================================
# Reusable Smooth Concentric Quadratic Radial Light Pool Helpers
# ==============================================================================
static func draw_radial_light_pool(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	tint: Color = Color(1.0, 0.82, 0.42, 1.0),
	peak_alpha: float = 0.42,
	layers: int = 10
) -> void:
	if peak_alpha <= 0.002 or radius <= 1.0 or layers <= 0:
		return
	var prev_b: float = 0.0
	for i in range(layers, 0, -1):
		var r_norm: float = float(i) / float(layers)
		var inner_edge: float = 1.0 - float(i - 1) / float(layers)
		var target_b: float = peak_alpha * inner_edge * inner_edge
		var step_a: float = clampf(target_b - prev_b, 0.0, 0.55)
		prev_b = target_b
		if step_a > 0.001:
			canvas.draw_circle(center, radius * r_norm, Color(tint.r, tint.g, tint.b, step_a))


static func draw_elliptical_light_pool(
	canvas: CanvasItem,
	center: Vector2,
	radii: Vector2,
	tint: Color = Color(1.0, 0.82, 0.42, 1.0),
	peak_alpha: float = 0.34,
	layers: int = 9
) -> void:
	if peak_alpha <= 0.002 or radii.x <= 1.0 or radii.y <= 1.0 or layers <= 0:
		return
	var prev_b: float = 0.0
	for i in range(layers, 0, -1):
		var r_norm: float = float(i) / float(layers)
		var inner_edge: float = 1.0 - float(i - 1) / float(layers)
		var target_b: float = peak_alpha * inner_edge * inner_edge
		var step_a: float = clampf(target_b - prev_b, 0.0, 0.50)
		prev_b = target_b
		if step_a > 0.001:
			var pts: PackedVector2Array = CandyDraw.make_ellipse_points(center, radii * r_norm, 22)
			canvas.draw_colored_polygon(pts, Color(tint.r, tint.g, tint.b, step_a))


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rest_dispatch_timer = randf_range(5.5, 8.5)
	if ResourceLoader.exists(STATION_SCENE_PATH):
		_station_scene = ResourceLoader.load(STATION_SCENE_PATH) as PackedScene
	if ResourceLoader.exists(BUNNY_SCENE_PATH):
		_bunny_scene = ResourceLoader.load(BUNNY_SCENE_PATH) as PackedScene
	_ensure_children()
	_connect_bus_signals()
	queue_redraw()


func _connect_bus_signals() -> void:
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb == null:
		return
	var pairs: Array = [
		["rest_station_built", _on_rest_station_built],
		["rest_station_upgraded", _on_rest_station_upgraded],
		["sweetness_produced", _on_sweetness_produced],
		["pet_updated", _on_pet_updated],
		["quick_upgrade_performed", _on_quick_upgrade_performed],
	]
	for pair_v in pairs:
		var pair: Array = pair_v as Array
		var sig_name: String = str(pair[0])
		var cb: Callable = pair[1] as Callable
		if sb.has_signal(sig_name) and not sb.is_connected(sig_name, cb):
			sb.connect(sig_name, cb)


func _ensure_children() -> void:
	_actors_container = get_node_or_null("ActorsContainer") as Node2D
	if _actors_container == null:
		_actors_container = Node2D.new()
		_actors_container.name = "ActorsContainer"
		add_child(_actors_container)
	_actors_container.z_index = 2
	_actors_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# Subtle cool dusk ambiance veil above actors so golden additive lights pop warmly
	_twilight_veil = get_node_or_null("TwilightVeil") as Node2D
	if _twilight_veil == null:
		_twilight_veil = Node2D.new()
		_twilight_veil.name = "TwilightVeil"
		add_child(_twilight_veil)
		_twilight_veil.draw.connect(_draw_twilight_veil)
	_twilight_veil.z_index = 4

	# True GPU Additive radial lighting layer (lantern pools, hearth firelight, daytime sunbeams!)
	_light_overlay = get_node_or_null("LightOverlay") as Node2D
	if _light_overlay == null:
		_light_overlay = Node2D.new()
		_light_overlay.name = "LightOverlay"
		var add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_light_overlay.material = add_mat
		add_child(_light_overlay)
		_light_overlay.draw.connect(_draw_light_overlay)
	_light_overlay.z_index = 5

	# Tucked neatly inside top-left room below the pink awning (100% clear of left meta rail!)
	_badge_label = get_node_or_null("FloorBadgeLabel") as Label
	if _badge_label == null:
		_badge_label = Label.new()
		_badge_label.name = "FloorBadgeLabel"
		add_child(_badge_label)
	_badge_label.position = Vector2(WALL_LEFT + 20.0, 27.0)
	_badge_label.size = Vector2(204.0, 24.0)
	_badge_label.z_index = 6
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.label_settings = CandyDraw.make_label_settings(13, CandyDraw.OUTLINE_DARK, Color(1.0, 0.99, 0.96, 0.9), 2)

	if _empty_slot_labels.is_empty():
		for s in range(SLOT_COUNT):
			var lbl: Label = Label.new()
			lbl.name = "EmptySlotLabel_%d" % s
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.position = Vector2(float(SLOT_CENTER_X[s]) - 54.0, FLOOR_DECK_Y - 38.0)
			lbl.size = Vector2(108.0, 24.0)
			lbl.z_index = 3
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.label_settings = CandyDraw.make_label_settings(12, CandyDraw.CREAM, CandyDraw.OUTLINE, 4)
			lbl.text = "＋ 建造糖果站"
			add_child(lbl)
			_empty_slot_labels.append(lbl)


func setup(p_floor_index: int, p_floor_def: Dictionary = {}) -> void:
	floor_index = maxi(1, p_floor_index)
	floor_def = p_floor_def
	active_slot_count = clampi(int(floor_def.get("slots_count", SLOT_COUNT)), 1, SLOT_COUNT)
	var pal: Dictionary = DEFAULT_FLOOR_PALETTES[(floor_index - 1) % DEFAULT_FLOOR_PALETTES.size()] as Dictionary
	floor_name = str(floor_def.get("name", pal["name"]))
	theme_id = str(floor_def.get("theme_id", "floor_%d" % floor_index))
	wall_color = CandyDraw.parse_hex(floor_def.get("wall_color_hex", ""), Color.html(str(pal["wall"])))
	stripe_color = CandyDraw.parse_hex(floor_def.get("stripe_color_hex", ""), Color.html(str(pal["stripe"])))
	wood_color = CandyDraw.parse_hex(floor_def.get("wood_color_hex", ""), Color.html(str(pal["wood"])))
	_ensure_children()
	_badge_label.text = "%dF %s" % [floor_index, floor_name]
	sync_rest_stations()
	queue_redraw()


func set_lighting(p_sunbeam: float, p_lamp_glow: float, p_sky: Color, p_is_night: bool, p_wind: float = 1.0) -> void:
	sunbeam_intensity = clampf(p_sunbeam, 0.0, 1.0)
	lamp_glow_intensity = clampf(p_lamp_glow, 0.0, 1.0)
	sky_color = p_sky
	is_night = p_is_night
	wind_strength = p_wind
	for rn_v in _rest_nodes.values():
		var rn: RestStationNode = rn_v as RestStationNode
		if is_instance_valid(rn):
			rn.set_night_state(is_night)


func set_external_rest_targets(targets: Array) -> void:
	_external_rest_targets = targets.duplicate(true)


func play_focus_highlight() -> void:
	_focus_flash = 1.0


func sync_slots(floor_stations: Array) -> void:
	_ensure_children()
	var seen_station_uids: Dictionary = {}
	var seen_bunny_uids: Dictionary = {}
	_slot_station_uids.clear()
	_slot_bunny_uids.clear()

	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	# Determine Master Station X on this floor for Bunny delivery trips (fallback: central staircase x=360)
	var master_x: float = 360.0
	var found_master: bool = false
	for st_var in floor_stations:
		if not (st_var is Dictionary):
			continue
		var st_check: Dictionary = st_var as Dictionary
		var sid_check: String = str(st_check.get("station_id", ""))
		var sdef_check: Dictionary = {}
		if dr != null and dr.has_method("get_station_def"):
			var fetched_d: Variant = dr.call("get_station_def", sid_check)
			if fetched_d is Dictionary:
				sdef_check = fetched_d as Dictionary
		if str(sdef_check.get("category", "")) == "master":
			var m_slot: int = clampi(int(st_check.get("slot_index", 0)), 0, SLOT_COUNT - 1)
			master_x = float(STATION_POS_X[m_slot])
			found_master = true
			break
	if not found_master and not floor_stations.is_empty() and floor_stations[0] is Dictionary:
		master_x = 360.0

	for st_var in floor_stations:
		if not (st_var is Dictionary):
			continue
		var st: Dictionary = st_var as Dictionary
		var uid: String = str(st.get("uid", ""))
		if uid.is_empty():
			continue
		var slot_idx: int = clampi(int(st.get("slot_index", 0)), 0, SLOT_COUNT - 1)
		while _slot_station_uids.has(slot_idx) and _slot_station_uids.size() < SLOT_COUNT:
			slot_idx = (slot_idx + 1) % SLOT_COUNT

		_slot_station_uids[slot_idx] = uid
		seen_station_uids[uid] = true

		# Station sits centered at slot X on the deck (y = FLOOR_DECK_Y - 12)
		var snode: StationNode = _station_nodes.get(uid, null) as StationNode
		if snode == null or not is_instance_valid(snode):
			snode = _instantiate_station_node()
			_actors_container.add_child(snode)
			_station_nodes[uid] = snode
		var station_pos: Vector2 = Vector2(float(STATION_POS_X[slot_idx]), FLOOR_DECK_Y - 12.0)
		snode.position = station_pos
		snode.z_index = 2
		snode.setup(uid, st)

		# Paired Bunny stands offset slightly to the left-front beside the station (-44, +2)
		var bunny_uid: String = str(st.get("bunny_uid", ""))
		if not bunny_uid.is_empty():
			_slot_bunny_uids[slot_idx] = bunny_uid
			seen_bunny_uids[bunny_uid] = true
			var bactor: BunnyActor = _bunny_actors.get(bunny_uid, null) as BunnyActor
			if bactor == null or not is_instance_valid(bactor):
				bactor = _instantiate_bunny_actor()
				_actors_container.add_child(bactor)
				_bunny_actors[bunny_uid] = bactor
				if not bactor.rest_visit_finished.is_connected(_on_bunny_rest_finished):
					bactor.rest_visit_finished.connect(_on_bunny_rest_finished)
			var home_pos: Vector2 = Vector2(float(BUNNY_POS_X[slot_idx]), FLOOR_DECK_Y - 10.0)
			bactor.z_index = 3
			bactor.setup(bunny_uid)

			var sid: String = str(st.get("station_id", ""))
			var is_ing: bool = false
			var basket_col: Color = CandyDraw.PINK_SOFT
			if dr != null and dr.has_method("get_station_def"):
				var sd_v: Variant = dr.call("get_station_def", sid)
				if sd_v is Dictionary:
					var sd: Dictionary = sd_v as Dictionary
					is_ing = (str(sd.get("category", "")) == "ingredient")
					basket_col = CandyDraw.parse_hex(sd.get("color_hex", ""), basket_col)
			bactor.configure_floor_ai(home_pos, master_x, is_ing, basket_col)

	# Cleanup removed stations/bunnies
	for uid_v in _station_nodes.keys():
		var uid: String = str(uid_v)
		if not seen_station_uids.has(uid):
			var node: Node = _station_nodes[uid] as Node
			if is_instance_valid(node):
				node.queue_free()
			_station_nodes.erase(uid)

	for buid_v in _bunny_actors.keys():
		var buid: String = str(buid_v)
		if not seen_bunny_uids.has(buid):
			var bnode: Node = _bunny_actors[buid] as Node
			if is_instance_valid(bnode):
				bnode.queue_free()
			_bunny_actors.erase(buid)

	# Toggle empty slot labels
	for s in range(SLOT_COUNT):
		if s < _empty_slot_labels.size():
			var lbl: Label = _empty_slot_labels[s] as Label
			lbl.visible = (s < active_slot_count) and (not _slot_station_uids.has(s))

	# Report station world positions to GameManager
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and gm.has_method("register_station_position"):
		for uid_v in _station_nodes.keys():
			var sn: StationNode = _station_nodes[uid_v] as StationNode
			if is_instance_valid(sn):
				gm.call("register_station_position", str(uid_v), sn.get_candy_spawn_global_pos())

	sync_rest_stations()
	queue_redraw()


func sync_rest_stations() -> void:
	_ensure_children()
	# Floor 1's Rest Facilities live in the Ground Courtyard Garden inside CandyTowerWorld
	# so Floor 1's 4 hero stations stay 100% spacious!
	if floor_index < 2:
		for ruid_v in _rest_nodes.keys():
			var old_rn: Node = _rest_nodes[ruid_v] as Node
			if is_instance_valid(old_rn):
				old_rn.queue_free()
		_rest_nodes.clear()
		_rest_slot_uids.clear()
		return

	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null or not gm.has_method("get_rest_stations_on_floor"):
		return
	var floor_rests_v: Variant = gm.call("get_rest_stations_on_floor", floor_index)
	if not (floor_rests_v is Array):
		return

	var seen: Dictionary = {}
	_rest_slot_uids.clear()
	var idx: int = 0
	for r_v in (floor_rests_v as Array):
		if not (r_v is Dictionary):
			continue
		var rdict: Dictionary = r_v as Dictionary
		var ruid: String = str(rdict.get("uid", ""))
		if ruid.is_empty():
			continue
		var alcove_idx: int = idx % REST_ALCOVE_POS.size()
		idx += 1
		seen[ruid] = true
		_rest_slot_uids[alcove_idx] = ruid

		var rn: RestStationNode = _rest_nodes.get(ruid, null) as RestStationNode
		if rn == null or not is_instance_valid(rn):
			rn = RestStationNode.new()
			_actors_container.add_child(rn)
			_rest_nodes[ruid] = rn
		rn.position = REST_ALCOVE_POS[alcove_idx] as Vector2
		rn.scale = REST_ALCOVE_SCALE
		rn.z_index = 1
		rn.setup(ruid, rdict)
		rn.set_night_state(is_night)

	for ruid_v in _rest_nodes.keys():
		var ruid: String = str(ruid_v)
		if not seen.has(ruid):
			var old_n: Node = _rest_nodes[ruid] as Node
			if is_instance_valid(old_n):
				old_n.queue_free()
			_rest_nodes.erase(ruid)

	if gm.has_method("register_rest_position"):
		for ruid_v in _rest_nodes.keys():
			var rn: RestStationNode = _rest_nodes[ruid_v] as RestStationNode
			if is_instance_valid(rn):
				gm.call("register_rest_position", str(ruid_v), rn.get_sweetness_spawn_global_pos())
	queue_redraw()


func _instantiate_station_node() -> StationNode:
	if _station_scene != null:
		return _station_scene.instantiate() as StationNode
	return StationNode.new()


func _instantiate_bunny_actor() -> BunnyActor:
	if _bunny_scene != null:
		return _bunny_scene.instantiate() as BunnyActor
	return BunnyActor.new()


func get_slot_local_position(slot_index: int) -> Vector2:
	var idx: int = clampi(slot_index, 0, SLOT_COUNT - 1)
	return Vector2(float(SLOT_CENTER_X[idx]), FLOOR_DECK_Y - 94.0)


func get_station_node(station_uid: String) -> StationNode:
	return _station_nodes.get(station_uid, null) as StationNode


func get_rest_node(rest_uid: String) -> RestStationNode:
	return _rest_nodes.get(rest_uid, null) as RestStationNode


func get_all_rest_nodes() -> Array:
	var out: Array = []
	for rn_v in _rest_nodes.values():
		if is_instance_valid(rn_v):
			out.append(rn_v)
	return out


func get_bunny_actor(bunny_uid: String) -> BunnyActor:
	return _bunny_actors.get(bunny_uid, null) as BunnyActor


func get_all_bunny_actors() -> Array:
	var out: Array = []
	for b_v in _bunny_actors.values():
		if is_instance_valid(b_v):
			out.append(b_v)
	return out


func _get_door_rect(slot_idx: int) -> Rect2:
	var cx: float = float(DOOR_POS_X[slot_idx])
	return Rect2(cx - 16.0, 148.0, 32.0, 44.0)


func _get_empty_pad_rect(slot_idx: int) -> Rect2:
	var cx: float = float(SLOT_CENTER_X[slot_idx])
	return Rect2(cx - 50.0, FLOOR_DECK_Y - 62.0, 100.0, 56.0)


func handle_tap(global_pos: Vector2) -> Dictionary:
	# Priority 1: Bunny Interactive Bubbles (checked BEFORE floor vertical clip so
	# Floor 1 bunnies visiting the courtyard garden remain 100% clickable!)
	for b_v in _bunny_actors.values():
		var ba: BunnyActor = b_v as BunnyActor
		if not is_instance_valid(ba):
			continue
		if ba.is_camera_bubble_hit(global_pos):
			ba.trigger_camera_bubble_tap()
			return {"handled": true, "kind": "camera_bubble", "bunny_uid": ba.bunny_uid}
		if ba.is_gift_bubble_hit(global_pos):
			ba.trigger_gift_bubble_tap()
			return {"handled": true, "kind": "gift_bubble", "bunny_uid": ba.bunny_uid}
		if ba.is_play_bubble_hit(global_pos):
			ba.trigger_play_bubble_tap()
			return {"handled": true, "kind": "play_bubble", "bunny_uid": ba.bunny_uid}

	# Priority 2: Bunny Actors (even while resting in courtyard)
	for b_v in _bunny_actors.values():
		var ba: BunnyActor = b_v as BunnyActor
		if is_instance_valid(ba) and ba.is_body_hit(global_pos):
			ba.trigger_body_tap()
			bunny_selected.emit(ba.bunny_uid, ba)
			return {"handled": true, "kind": "bunny", "bunny_uid": ba.bunny_uid, "node": ba}

	var local_p: Vector2 = to_local(global_pos)
	if local_p.y < -40.0 or local_p.y > FLOOR_HEIGHT + 16.0 or local_p.x < 0.0 or local_p.x > FLOOR_WIDTH:
		return {"handled": false}

	# Priority 3: Built Floor 2-6 Rest Facilities on cozy upper loft balconies
	for r_v in _rest_nodes.values():
		var rn: RestStationNode = r_v as RestStationNode
		if is_instance_valid(rn) and rn.is_hit(global_pos):
			rn.on_tapped()
			rest_station_selected.emit(rn.rest_uid, rn)
			return {"handled": true, "kind": "rest_station", "rest_uid": rn.rest_uid, "node": rn}

	# Priority 4: Built Station Nodes
	for s_v in _station_nodes.values():
		var sn: StationNode = s_v as StationNode
		if is_instance_valid(sn) and sn.is_hit(global_pos):
			sn.on_tapped()
			station_selected.emit(sn.station_uid, sn)
			return {"handled": true, "kind": "station", "station_uid": sn.station_uid, "node": sn}

	# Priority 5: Arched Mini Bunny Doors -> Open Bunny Room (procedural floors only)
	if not _using_bg_png:
		for slot_idx_v in _slot_bunny_uids.keys():
			var slot_idx: int = int(slot_idx_v)
			if _get_door_rect(slot_idx).grow(8.0).has_point(local_p):
				var buid: String = str(_slot_bunny_uids[slot_idx_v])
				CandyDraw.play_sfx("door_open")
				bunny_door_clicked.emit(buid)
				var sb: Node = CandyDraw.get_singleton("SignalBus")
				if sb != null and sb.has_signal("open_room_requested"):
					sb.emit_signal("open_room_requested", buid)
				return {"handled": true, "kind": "bunny_door", "bunny_uid": buid}

	# Priority 6: Empty Slot Blueprint Pads
	for slot_idx in range(active_slot_count):
		if not _slot_station_uids.has(slot_idx):
			if _get_empty_pad_rect(slot_idx).grow(8.0).has_point(local_p):
				CandyDraw.play_sfx("ui_pop")
				empty_slot_clicked.emit(floor_index, slot_idx)
				return {"handled": true, "kind": "empty_slot", "floor_index": floor_index, "slot_index": slot_idx}

	return {"handled": false}


# ==============================================================================
# Signal Handlers & Autonomous Rest Visit Scheduler
# ==============================================================================
func _on_rest_station_built(_rest_uid: String, _rest_id: String, f_idx: int) -> void:
	if f_idx == floor_index and floor_index >= 2:
		sync_rest_stations()


func _on_rest_station_upgraded(rest_uid: String, _new_level: int) -> void:
	if _rest_nodes.has(rest_uid) and is_instance_valid(_rest_nodes[rest_uid]):
		(_rest_nodes[rest_uid] as RestStationNode).refresh_from_state()


func _on_sweetness_produced(_rest_uid: String, _amount: Variant, _world_pos: Vector2) -> void:
	pass


func _on_pet_updated(bunny_uid: String) -> void:
	if bunny_uid.is_empty():
		for b_v in _bunny_actors.values():
			if is_instance_valid(b_v):
				(b_v as BunnyActor).refresh_pets()
	elif _bunny_actors.has(bunny_uid) and is_instance_valid(_bunny_actors[bunny_uid]):
		(_bunny_actors[bunny_uid] as BunnyActor).refresh_pets()


func _on_quick_upgrade_performed(kind: String, uid: String, _new_level: int) -> void:
	if kind == "station" and _station_nodes.has(uid) and is_instance_valid(_station_nodes[uid]):
		(_station_nodes[uid] as StationNode).play_produce_pop(CandyDraw.STAR_GOLD)
	elif kind == "rest" and _rest_nodes.has(uid) and is_instance_valid(_rest_nodes[uid]):
		(_rest_nodes[uid] as RestStationNode).play_upgrade_celebration(false)


func _on_bunny_rest_finished(_bunny_uid: String, rest_uid: String) -> void:
	if not rest_uid.is_empty():
		_occupied_rest_uids.erase(rest_uid)


func _tick_rest_visit_dispatcher(delta: float) -> void:
	_rest_dispatch_timer -= delta
	if _rest_dispatch_timer > 0.0:
		return
	_rest_dispatch_timer = randf_range(11.0, 17.5)

	# Gather available Rest Facility targets on this floor (or courtyard for Floor 1)
	var available_targets: Array = []
	if floor_index == 1:
		for t_v in _external_rest_targets:
			if t_v is Dictionary:
				var td: Dictionary = t_v as Dictionary
				var ruid: String = str(td.get("rest_uid", ""))
				if not ruid.is_empty() and not _occupied_rest_uids.has(ruid):
					available_targets.append(td)
	else:
		for ruid_v in _rest_nodes.keys():
			var ruid: String = str(ruid_v)
			if _occupied_rest_uids.has(ruid):
				continue
			var rn: RestStationNode = _rest_nodes[ruid_v] as RestStationNode
			if is_instance_valid(rn):
				available_targets.append({
					"rest_uid": ruid,
					"anim_style": rn.anim_style,
					"floor_local_pos": rn.position + Vector2(0.0, 4.0),
				})

	if available_targets.is_empty():
		return

	# Pick a random available working bunny
	var candidates: Array = []
	for b_v in _bunny_actors.values():
		var ba: BunnyActor = b_v as BunnyActor
		if is_instance_valid(ba) and ba.is_available_for_rest():
			candidates.append(ba)
	if candidates.is_empty():
		return

	var chosen_bunny: BunnyActor = candidates[randi() % candidates.size()] as BunnyActor
	var chosen_target: Dictionary = available_targets[randi() % available_targets.size()] as Dictionary
	var target_uid: String = str(chosen_target.get("rest_uid", ""))
	var target_pos: Vector2 = chosen_target.get("floor_local_pos", Vector2.ZERO) as Vector2
	var target_style: String = str(chosen_target.get("anim_style", "nap"))

	if chosen_bunny.assign_rest_visit(target_pos, target_style, target_uid):
		_occupied_rest_uids[target_uid] = chosen_bunny.bunny_uid


func _process(delta: float) -> void:
	_time += delta
	if _focus_flash > 0.0:
		_focus_flash = maxf(0.0, _focus_flash - delta * 1.4)

	# Keep bunny work bounce speed synced with Cooking Fever!
	var eco: Node = CandyDraw.get_singleton("EconomyManager")
	var speed_mult: float = 1.0
	if eco != null and eco.has_method("get_cooking_speed_mult"):
		speed_mult = float(eco.call("get_cooking_speed_mult"))
	for b_v in _bunny_actors.values():
		if is_instance_valid(b_v):
			(b_v as BunnyActor).set_work_speed(speed_mult)

	_tick_rest_visit_dispatcher(delta)

	queue_redraw()
	if _twilight_veil != null:
		_twilight_veil.queue_redraw()
	if _light_overlay != null:
		_light_overlay.queue_redraw()


func _load_floor_bg_texture() -> Texture2D:
	var tex: Texture2D = CandyDraw.try_load_art("floors/floor_%d.png" % floor_index)
	if tex == null:
		tex = CandyDraw.try_load_art("floors/%s.png" % theme_id)
	return tex


func _get_active_lamp_id() -> String:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null:
		var lid: Variant = gm.get("active_lamp_id")
		if lid is String and not (lid as String).is_empty():
			return lid as String
	return "lamp_honey_tulip"


func _get_lamp_light_colors(lamp_id: String) -> Array:
	match lamp_id:
		"lamp_sakura_bell":
			return [Color(1.0, 0.78, 0.72, 1.0), Color(1.0, 0.90, 0.88, 1.0)]
		"lamp_star_lantern":
			return [Color(1.0, 0.88, 0.50, 1.0), Color(1.0, 0.96, 0.74, 1.0)]
		"lamp_mint_cloud":
			return [Color(0.86, 0.98, 0.84, 1.0), Color(0.95, 1.0, 0.92, 1.0)]
		_:
			return [Color(1.0, 0.82, 0.42, 1.0), Color(1.0, 0.93, 0.68, 1.0)]


func _draw() -> void:
	var room_rect: Rect2 = Rect2(WALL_LEFT, CEILING_H, WALL_RIGHT - WALL_LEFT, FLOOR_DECK_Y - CEILING_H)
	var bg_tex: Texture2D = _load_floor_bg_texture()
	_using_bg_png = (bg_tex != null)

	if _using_bg_png:
		# 1) Full-bleed native 720x360 hand-drawn illustration (zero margin gap, zero duplicate vector clutter!)
		draw_texture_rect(bg_tex, Rect2(0.0, 0.0, FLOOR_WIDTH, FLOOR_HEIGHT), false, Color.WHITE)
		# Live Dusk/Night starry sky transition inside floor_1.png's central arched window!
		if lamp_glow_intensity > 0.04:
			_draw_png_central_window_night_overlay()
	else:
		# Procedural storybook room fallback for Floors 2+
		CandyDraw.draw_pastel_stripes(self, room_rect, wall_color, stripe_color, 38.0)
		# Cozy wooden wainscoting along lower wall
		var wainscot_h: float = 82.0
		var wainscot_rect: Rect2 = Rect2(WALL_LEFT, FLOOR_DECK_Y - wainscot_h, WALL_RIGHT - WALL_LEFT, wainscot_h)
		draw_rect(wainscot_rect, wood_color.lightened(0.32), true)
		var wx: float = WALL_LEFT + 28.0
		while wx < WALL_RIGHT - 8.0:
			draw_line(Vector2(wx, FLOOR_DECK_Y - wainscot_h + 2.0), Vector2(wx, FLOOR_DECK_Y), Color(0.43, 0.30, 0.24, 0.18), 1.8)
			wx += 28.0
		draw_rect(Rect2(WALL_LEFT, FLOOR_DECK_Y - wainscot_h - 4.0, WALL_RIGHT - WALL_LEFT, 7.0), CandyDraw.CREAM, true)
		draw_line(Vector2(WALL_LEFT, FLOOR_DECK_Y - wainscot_h - 4.0), Vector2(WALL_RIGHT, FLOOR_DECK_Y - wainscot_h - 4.0), CandyDraw.OUTLINE, 2.4)
		draw_line(Vector2(WALL_LEFT, FLOOR_DECK_Y - wainscot_h + 3.0), Vector2(WALL_RIGHT, FLOOR_DECK_Y - wainscot_h + 3.0), CandyDraw.OUTLINE, 2.0)

		# Two Arched Exterior Windows (Left & Right) showing live sky + Day/Night glow
		_draw_arched_window(Rect2(164.0, 68.0, 72.0, 102.0))
		_draw_arched_window(Rect2(484.0, 68.0, 72.0, 102.0))

		# Cozy Central Spiral-Staircase Alcove (connects floors visually)
		_draw_spiral_staircase_alcove(Vector2(360.0, CEILING_H + 16.0))

		# Hanging Cute Candy Ornaments swaying gently from ceiling
		var ornaments: Array = [
			[116.0, 38.0, "bell"],
			[236.0, 30.0, "candy_cane"],
			[484.0, 32.0, "star"],
			[604.0, 38.0, "bauble"],
		]
		for i in range(ornaments.size()):
			var orn: Array = ornaments[i] as Array
			var ox: float = float(orn[0])
			var olen: float = float(orn[1])
			var okind: String = str(orn[2])
			var sway: float = sin(_time * (1.7 + float(i) * 0.22) + float(floor_index) + float(i)) * 0.075 * wind_strength
			CandyDraw.draw_hanging_ornament(self, Vector2(ox, CEILING_H), olen, okind, sway)

	# 2) Cozy Wooden Mezzanine Loft Balcony Shelves for Floors 2-6 built Rest Facilities
	if floor_index >= 2 and not _rest_slot_uids.is_empty():
		for alcove_idx_v in _rest_slot_uids.keys():
			var alcove_idx: int = int(alcove_idx_v)
			if alcove_idx >= 0 and alcove_idx < REST_ALCOVE_POS.size():
				_draw_rest_loft_balcony(REST_ALCOVE_POS[alcove_idx] as Vector2, alcove_idx == 0)

	# 3) Miniature Arched Bunny Doors for procedural floors only (never clutter illustrated AI walls!)
	if not _using_bg_png:
		for slot_idx_v in _slot_bunny_uids.keys():
			var slot_idx: int = int(slot_idx_v)
			_draw_bunny_room_door(_get_door_rect(slot_idx), slot_idx)

	# 4) Empty Slot Clickable Blueprint Pads
	for slot_idx in range(active_slot_count):
		if not _slot_station_uids.has(slot_idx):
			_draw_empty_slot_pad(slot_idx)

	# 5) Hanging Fairy String Wire + Selectable Pendant Lamp Fixtures (glow handled additively in _light_overlay!)
	_draw_fairy_wire_and_lamp_fixtures()

	# 6) Wooden frame & exterior charms for procedural floors (PNG floors already include crisp hand-drawn wood!)
	if not _using_bg_png:
		_draw_wooden_frame()
		_draw_exterior_charms()
	else:
		# Subtle crisp seam line between stacked floors so tower silhouettes read cleanly
		draw_line(Vector2(0.0, FLOOR_HEIGHT - 1.0), Vector2(FLOOR_WIDTH, FLOOR_HEIGHT - 1.0), Color(0.36, 0.22, 0.14, 0.55), 2.5)

	# 7) Crisp Warm-Cream Floor Plaque Pill tucked cleanly below the awning (clear of left HUD rail!)
	CandyDraw.draw_rounded_rect(self, Rect2(WALL_LEFT + 16.0, 26.0, 212.0, 26.0), CandyDraw.CREAM, 12.0, CandyDraw.OUTLINE, 2.4, Vector2(0.0, 2.0))

	# 8) Smooth focus flash when user jumps to this floor
	if _focus_flash > 0.01:
		CandyDraw.draw_rounded_rect(
			self,
			Rect2(WALL_LEFT - 4.0, 4.0, WALL_RIGHT - WALL_LEFT + 8.0, FLOOR_HEIGHT - 8.0),
			Color(1.0, 0.94, 0.65, _focus_flash * 0.24),
			14.0,
			CandyDraw.STAR_GOLD,
			4.5 * _focus_flash
		)


func _draw_rest_loft_balcony(center: Vector2, is_left: bool) -> void:
	# Cozy caramel-wood mezzanine balcony deck with scalloped cream apron & support bracket
	var shelf_w: float = 104.0
	var x0: float = WALL_LEFT if is_left else (WALL_RIGHT - shelf_w)
	var shelf_rect: Rect2 = Rect2(x0, center.y - 2.0, shelf_w, 12.0)
	# Support wooden diagonal brace
	var brace_a: Vector2 = Vector2(WALL_LEFT + 4.0, center.y + 30.0) if is_left else Vector2(WALL_RIGHT - 4.0, center.y + 30.0)
	var brace_b: Vector2 = Vector2(x0 + shelf_w - 18.0, center.y + 10.0) if is_left else Vector2(x0 + 18.0, center.y + 10.0)
	draw_line(brace_a, brace_b, CandyDraw.OUTLINE, 6.2, true)
	draw_line(brace_a, brace_b, CandyDraw.WOOD_DARK, 3.0, true)
	# Deck plank
	CandyDraw.draw_rounded_rect(self, shelf_rect, CandyDraw.WOOD_LIGHT, 4.5, CandyDraw.OUTLINE, 2.4, Vector2(0.0, 2.0))
	draw_line(Vector2(x0 + 4.0, center.y + 2.0), Vector2(x0 + shelf_w - 4.0, center.y + 2.0), CandyDraw.CREAM, 2.2, true)


func _draw_png_central_window_night_overlay() -> void:
	# Softly transitions floor_1.png's illustrated central arched window into starry twilight indigo!
	var glass_rect: Rect2 = Rect2(309.0, 91.0, 102.0, 132.0)
	var arch_pts: PackedVector2Array = CandyDraw.make_arch_points(glass_rect, 16)
	var night_glass: Color = Color(0.11, 0.16, 0.34, 0.74 * lamp_glow_intensity)
	draw_colored_polygon(arch_pts, night_glass)

	# Twinkling tiny golden stars visible through the night window panes
	var sa: float = lamp_glow_intensity
	var tw1: float = 0.6 + 0.4 * sin(_time * 3.1 + float(floor_index))
	var tw2: float = 0.6 + 0.4 * cos(_time * 2.7 + float(floor_index))
	CandyDraw.draw_sparkle(self, Vector2(335.0, 126.0), 4.8, Color(1.0, 0.96, 0.74, sa * tw1))
	CandyDraw.draw_sparkle(self, Vector2(384.0, 134.0), 4.0, Color(1.0, 0.96, 0.76, sa * tw2))
	CandyDraw.draw_sparkle(self, Vector2(338.0, 178.0), 3.4, Color(1.0, 0.94, 0.72, sa * tw2 * 0.85))
	draw_circle(Vector2(386.0, 186.0), 2.0, Color(1.0, 0.98, 0.85, sa * tw1))

	# Re-emphasize wooden mullions softly over the night glass veil so they never look washed out
	var mullion_col: Color = Color(0.47, 0.30, 0.19, 0.85 * lamp_glow_intensity)
	draw_line(Vector2(360.0, 92.0), Vector2(360.0, 223.0), mullion_col, 7.0)
	draw_line(Vector2(310.0, 152.0), Vector2(410.0, 152.0), mullion_col, 6.5)


func _draw_twilight_veil() -> void:
	# Gentle cool twilight blue-indigo ambient veil across the room at dusk/night,
	# starting neatly below the rooftop awning overhang so zero dark seam cuts across the awning!
	if lamp_glow_intensity <= 0.02:
		return
	var veil_rect: Rect2 = Rect2(0.0, 20.0, FLOOR_WIDTH, FLOOR_HEIGHT - 20.0) if _using_bg_png else Rect2(WALL_LEFT, CEILING_H, WALL_RIGHT - WALL_LEFT, FLOOR_DECK_Y - CEILING_H)
	_twilight_veil.draw_rect(veil_rect, Color(0.11, 0.16, 0.34, 0.28 * lamp_glow_intensity), true)


func _draw_light_overlay() -> void:
	# Runs on _light_overlay with GPU CanvasItemMaterial.BLEND_MODE_ADD!
	# 1) Daytime diagonal warm golden sunbeams slanting through arched window(s) + dust motes
	if sunbeam_intensity > 0.05:
		if _using_bg_png:
			_draw_additive_sunbeam(360.0, 98.0, 44.0, sunbeam_intensity)
		else:
			_draw_additive_sunbeam(200.0, 96.0, 30.0, sunbeam_intensity * 0.88)
			_draw_additive_sunbeam(520.0, 96.0, 30.0, sunbeam_intensity * 0.88)

	# 2) Dusk/Night warm lantern glow (tinted subtly by active_lamp_id!), fairy lights, hearth & window spill!
	if lamp_glow_intensity > 0.05:
		var glow_str: float = lamp_glow_intensity
		var lamp_cols: Array = _get_lamp_light_colors(_get_active_lamp_id())
		var warm_gold: Color = lamp_cols[0] as Color
		var warm_core: Color = lamp_cols[1] as Color

		# Hanging ceiling pendant lamps: 12-layer smooth quadratic radial pools + feathered downward wash
		for lx_v in PENDANT_LAMP_X:
			var lx: float = float(lx_v)
			var bulb_p: Vector2 = Vector2(lx, CEILING_H + 34.0)
			var flicker: float = 0.95 + 0.05 * sin(_time * 2.8 + lx * 0.03)
			# Feathered 5-step soft downward lantern light wash (zero sharp trapezoid edges!)
			for step_i in range(5, 0, -1):
				var spread: float = 1.0 + float(step_i) * 0.18
				var cone_a: float = 0.022 * glow_str * flicker * (1.2 - float(step_i) * 0.15)
				var cone: PackedVector2Array = PackedVector2Array([
					Vector2(lx - 14.0 * spread, CEILING_H + 30.0),
					Vector2(lx + 14.0 * spread, CEILING_H + 30.0),
					Vector2(lx + 108.0 * spread, FLOOR_DECK_Y + 18.0),
					Vector2(lx - 108.0 * spread, FLOOR_DECK_Y + 18.0),
				])
				_light_overlay.draw_colored_polygon(cone, Color(warm_gold.r, warm_gold.g, warm_gold.b, cone_a))
			# Primary wide warm ambient radial light pool (12 concentric quadratic rings!)
			draw_radial_light_pool(_light_overlay, bulb_p + Vector2(0.0, 38.0), 172.0, warm_gold, 0.36 * glow_str * flicker, 12)
			# Soft bright lantern core right around the lamp shade
			draw_radial_light_pool(_light_overlay, bulb_p, 44.0, warm_core, 0.44 * glow_str * flicker, 8)
			# Warm bounced light pool kissing the wooden floorboards directly beneath lamp
			draw_elliptical_light_pool(_light_overlay, Vector2(lx, FLOOR_DECK_Y + 4.0), Vector2(110.0, 26.0), warm_gold, 0.24 * glow_str * flicker, 8)

		# Draped ceiling fairy string bulbs: delicate twinkling 8-layer additive halos
		var anchors: Array = [WALL_LEFT + 10.0, 200.0, 360.0, 520.0, WALL_RIGHT - 10.0]
		for seg in range(anchors.size() - 1):
			var x0: float = float(anchors[seg])
			var x1: float = float(anchors[seg + 1])
			for b_idx in [2, 4, 6]:
				var t: float = float(b_idx) / 8.0
				var bp: Vector2 = Vector2(lerpf(x0, x1, t), CEILING_H + 5.5 + sin(t * PI) * 16.0)
				var tw: float = 0.72 + 0.28 * sin(_time * 4.0 + float(seg * 3 + b_idx) + float(floor_index))
				draw_radial_light_pool(_light_overlay, bp, 24.0, warm_gold, 0.26 * glow_str * tw, 8)

		# Warm hearth firelight glow radiating around master_hard_candy (pot) & master_chocolate (hearth)!
		for sn_v in _station_nodes.values():
			var sn: StationNode = sn_v as StationNode
			if not is_instance_valid(sn):
				continue
			if sn.station_style == "pot" or sn.station_style == "hearth":
				var fire_flicker: float = 0.88 + 0.12 * sin(_time * 7.8 + sn.position.x * 0.05)
				var hearth_c: Vector2 = sn.position + Vector2(0.0, -24.0)
				draw_radial_light_pool(_light_overlay, hearth_c, 118.0, Color(1.0, 0.62, 0.24, 1.0), 0.34 * glow_str * fire_flicker, 10)
				draw_radial_light_pool(_light_overlay, hearth_c + Vector2(0.0, 6.0), 54.0, Color(1.0, 0.86, 0.48, 1.0), 0.32 * glow_str * fire_flicker, 8)
				draw_elliptical_light_pool(_light_overlay, sn.position + Vector2(0.0, 4.0), Vector2(72.0, 18.0), Color(1.0, 0.72, 0.34, 1.0), 0.24 * glow_str * fire_flicker, 8)

		# Warm golden exterior window spill casting soft amber glow onto twilight outer air / snow!
		draw_elliptical_light_pool(_light_overlay, Vector2(12.0, 215.0), Vector2(46.0, 90.0), warm_gold, 0.18 * glow_str, 8)
		draw_elliptical_light_pool(_light_overlay, Vector2(FLOOR_WIDTH - 12.0, 215.0), Vector2(46.0, 90.0), warm_gold, 0.18 * glow_str, 8)
		if _using_bg_png:
			# Cozy amber glow rim along the central arched window sill
			draw_elliptical_light_pool(_light_overlay, Vector2(360.0, 224.0), Vector2(76.0, 26.0), warm_gold, 0.18 * glow_str, 8)


func _draw_additive_sunbeam(window_cx: float, top_y: float, half_w: float, intensity: float) -> void:
	# Multi-layered feathered diagonal warm golden sunbeam slanting through the arched window!
	var beam_tint: Color = Color(1.0, 0.93, 0.66, 1.0)
	for layer_i in range(5, 0, -1):
		var spread: float = 1.0 + float(layer_i - 1) * 0.22
		var hw_top: float = half_w * spread
		var hw_bot: float = (half_w * 1.95) * spread
		var slant_x: float = 82.0
		var layer_a: float = 0.036 * intensity * (1.25 - float(layer_i) * 0.16)
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(window_cx - hw_top, top_y),
			Vector2(window_cx + hw_top, top_y),
			Vector2(window_cx + slant_x + hw_bot, FLOOR_DECK_Y + 12.0),
			Vector2(window_cx + slant_x - hw_bot * 0.45, FLOOR_DECK_Y + 12.0),
		])
		_light_overlay.draw_colored_polygon(poly, Color(beam_tint.r, beam_tint.g, beam_tint.b, layer_a))

	# Warm sunlit glow puddle where sunbeam lands on the honey wooden floorboards
	draw_elliptical_light_pool(
		_light_overlay,
		Vector2(window_cx + 88.0, FLOOR_DECK_Y + 2.0),
		Vector2(half_w * 2.6, 28.0),
		Color(1.0, 0.95, 0.72, 1.0),
		0.22 * intensity,
		8
	)

	# Gently drifting sunlit dust motes floating inside the sunbeam!
	for m in range(6):
		var ph: float = fmod(_time * 0.16 + float(m) * 0.19 + float(floor_index) * 0.23, 1.0)
		var mx: float = lerpf(window_cx - half_w * 0.3, window_cx + 92.0, ph) + sin(_time * 1.4 + float(m) * 1.7) * 12.0
		var my: float = lerpf(top_y + 18.0, FLOOR_DECK_Y - 12.0, ph) + cos(_time * 1.1 + float(m)) * 6.0
		var ma: float = sin(ph * PI) * intensity
		var mr: float = 2.0 + float(m % 3) * 0.9
		draw_radial_light_pool(_light_overlay, Vector2(mx, my), mr * 4.2, Color(1.0, 0.98, 0.82, 1.0), 0.45 * ma, 5)


func _draw_arched_window(rect: Rect2) -> void:
	CandyDraw.draw_arch_outlined(self, rect.grow(5.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 3.0)
	var pane_col: Color = sky_color.lerp(Color("#FFF7DA"), 0.16 * sunbeam_intensity)
	CandyDraw.draw_arch_outlined(self, rect, pane_col, CandyDraw.OUTLINE, 2.2)

	var center: Vector2 = rect.get_center()
	if is_night or lamp_glow_intensity > 0.4:
		var sa: float = clampf(lamp_glow_intensity, 0.3, 1.0)
		CandyDraw.draw_sparkle(self, Vector2(center.x - 12.0, rect.position.y + 28.0), 4.5, Color(1.0, 0.96, 0.72, sa))
		CandyDraw.draw_sparkle(self, Vector2(center.x + 14.0, rect.position.y + 42.0), 3.6, Color(1.0, 0.96, 0.72, sa * 0.85))
		draw_circle(Vector2(center.x + 4.0, rect.position.y + 18.0), 2.0, Color(1.0, 0.98, 0.85, sa))
	else:
		CandyDraw.draw_cloud_puff(self, Vector2(center.x + 4.0, rect.position.y + 42.0), 34.0, 14.0, Color("#FFFDF9"), Color.TRANSPARENT, 0.0)

	draw_line(Vector2(center.x, rect.position.y + 2.0), Vector2(center.x, rect.end.y), CandyDraw.OUTLINE, 2.4)
	draw_line(Vector2(rect.position.x + 2.0, center.y + 6.0), Vector2(rect.end.x - 2.0, center.y + 6.0), CandyDraw.OUTLINE, 2.4)
	CandyDraw.draw_rounded_rect(
		self,
		Rect2(rect.position.x - 9.0, rect.end.y - 2.0, rect.size.x + 18.0, 9.0),
		CandyDraw.WOOD_LIGHT,
		4.0,
		CandyDraw.OUTLINE,
		2.4
	)


func _draw_fairy_wire_and_lamp_fixtures() -> void:
	# Scalloped fairy wire draped cleanly beneath ceiling beam
	var anchors: Array = [WALL_LEFT + 10.0, 200.0, 360.0, 520.0, WALL_RIGHT - 10.0]
	for seg in range(anchors.size() - 1):
		var x0: float = float(anchors[seg])
		var x1: float = float(anchors[seg + 1])
		var pts: PackedVector2Array = PackedVector2Array()
		for k in range(9):
			var t: float = float(k) / 8.0
			var sag: float = sin(t * PI) * 16.0
			pts.append(Vector2(lerpf(x0, x1, t), CEILING_H + 3.0 + sag))
		draw_polyline(pts, CandyDraw.OUTLINE, 1.8, true)

		for b_idx in [2, 4, 6]:
			var bp: Vector2 = pts[b_idx] + Vector2(0.0, 2.5)
			var bulb_col: Color = Color("#FFF4B8") if lamp_glow_intensity > 0.08 else Color("#EFE8D8")
			CandyDraw.draw_circle_outlined(self, bp, 3.2, bulb_col, CandyDraw.OUTLINE, 1.3)

	# Selectable Pendant Lamp Fixtures (lamp_honey_tulip, lamp_sakura_bell, lamp_star_lantern, lamp_mint_cloud)
	var lamp_id: String = _get_active_lamp_id()
	var lit: bool = lamp_glow_intensity > 0.12
	for lx_v in PENDANT_LAMP_X:
		var lx: float = float(lx_v)
		draw_line(Vector2(lx, CEILING_H), Vector2(lx, CEILING_H + 20.0), CandyDraw.OUTLINE, 2.4)
		var bulb_col: Color = Color("#FFF3AE") if lit else Color("#EFE5D2")
		match lamp_id:
			"lamp_sakura_bell":
				draw_circle(Vector2(lx, CEILING_H + 34.0), 5.0, Color("#FFE4EC") if lit else Color("#EFE5D2"))
				var bell_col: Color = CandyDraw.PINK_SOFT if lit else Color("#FCE3EC")
				CandyDraw.draw_arch_outlined(self, Rect2(lx - 15.0, CEILING_H + 17.0, 30.0, 17.0), bell_col, CandyDraw.OUTLINE, 2.4)
				CandyDraw.draw_circle_outlined(self, Vector2(lx - 9.0, CEILING_H + 33.0), 4.0, bell_col, CandyDraw.OUTLINE, 1.8)
				CandyDraw.draw_circle_outlined(self, Vector2(lx, CEILING_H + 34.0), 4.0, bell_col, CandyDraw.OUTLINE, 1.8)
				CandyDraw.draw_circle_outlined(self, Vector2(lx + 9.0, CEILING_H + 33.0), 4.0, bell_col, CandyDraw.OUTLINE, 1.8)
			"lamp_star_lantern":
				var star_col: Color = CandyDraw.STAR_YELLOW if lit else CandyDraw.CREAM_ALT
				CandyDraw.draw_star(self, Vector2(lx, CEILING_H + 29.0), 15.0, 7.5, star_col, CandyDraw.OUTLINE, 2.3)
				draw_circle(Vector2(lx, CEILING_H + 29.0), 4.2, bulb_col)
			"lamp_mint_cloud":
				draw_circle(Vector2(lx, CEILING_H + 34.0), 4.8, Color("#EBFCEB") if lit else Color("#E6EFEA"))
				var cl_col: Color = Color("#D7F5EA") if lit else CandyDraw.MINT_LIGHT
				CandyDraw.draw_cloud_puff(self, Vector2(lx, CEILING_H + 25.0), 34.0, 16.0, cl_col, CandyDraw.OUTLINE, 2.3)
			_:
				# Default: lamp_honey_tulip
				draw_circle(Vector2(lx, CEILING_H + 33.0), 5.2, bulb_col)
				CandyDraw.draw_arch_outlined(
					self,
					Rect2(lx - 14.0, CEILING_H + 18.0, 28.0, 16.0),
					CandyDraw.STAR_YELLOW if lit else CandyDraw.CREAM,
					CandyDraw.OUTLINE,
					2.4
				)


func _draw_spiral_staircase_alcove(top_center: Vector2) -> void:
	var alcove: Rect2 = Rect2(top_center.x - 32.0, top_center.y + 8.0, 64.0, FLOOR_DECK_Y - top_center.y - 8.0)
	CandyDraw.draw_arch_outlined(self, alcove, wood_color.darkened(0.24), CandyDraw.OUTLINE, 3.0)
	CandyDraw.draw_arch_outlined(self, alcove.grow(-5.0), Color("#7F5A42"), Color.TRANSPARENT, 0.0)
	draw_rect(Rect2(top_center.x - 4.0, alcove.position.y + 12.0, 8.0, alcove.size.y - 12.0), CandyDraw.CREAM, true)
	draw_line(Vector2(top_center.x - 4.0, alcove.position.y + 12.0), Vector2(top_center.x - 4.0, FLOOR_DECK_Y), CandyDraw.OUTLINE, 2.0)
	draw_line(Vector2(top_center.x + 4.0, alcove.position.y + 12.0), Vector2(top_center.x + 4.0, FLOOR_DECK_Y), CandyDraw.OUTLINE, 2.0)
	for step_i in range(8):
		var sy: float = FLOOR_DECK_Y - 14.0 - float(step_i) * 30.0
		var on_right: bool = (step_i % 2 == 0)
		var sx: float = top_center.x - 2.0 if on_right else top_center.x - 26.0
		CandyDraw.draw_rounded_rect(self, Rect2(sx, sy, 28.0, 8.5), CandyDraw.WOOD_LIGHT, 3.5, CandyDraw.OUTLINE, 2.0)


func _draw_bunny_room_door(rect: Rect2, slot_idx: int) -> void:
	var glow_col: Color = CandyDraw.STAR_YELLOW if lamp_glow_intensity > 0.25 else CandyDraw.CREAM
	CandyDraw.draw_arch_outlined(self, rect.grow(2.5), CandyDraw.STICKER_WHITE, Color.TRANSPARENT, 0.0)
	CandyDraw.draw_arch_outlined(self, rect, Color("#E3B482"), CandyDraw.OUTLINE, 2.4)
	var win_c: Vector2 = Vector2(rect.get_center().x, rect.position.y + 15.0)
	CandyDraw.draw_circle_outlined(self, win_c, 6.5, glow_col, CandyDraw.OUTLINE, 1.8)
	CandyDraw.draw_ellipse_outlined(self, Vector2(rect.get_center().x - 4.2, rect.position.y - 3.0), Vector2(2.6, 5.5), CandyDraw.CREAM, CandyDraw.OUTLINE, 1.6, -0.15, 10)
	CandyDraw.draw_ellipse_outlined(self, Vector2(rect.get_center().x + 4.2, rect.position.y - 3.0), Vector2(2.6, 5.5), CandyDraw.CREAM, CandyDraw.OUTLINE, 1.6, 0.15, 10)
	var knob_x: float = rect.end.x - 6.0 if slot_idx < 2 else rect.position.x + 6.0
	CandyDraw.draw_circle_outlined(self, Vector2(knob_x, rect.position.y + 28.0), 2.5, CandyDraw.STAR_GOLD, CandyDraw.OUTLINE, 1.4)


func _draw_empty_slot_pad(slot_idx: int) -> void:
	var pad: Rect2 = _get_empty_pad_rect(slot_idx)
	var pulse: float = 0.84 + 0.16 * sin(_time * 3.0 + float(slot_idx))
	CandyDraw.draw_rounded_rect(
		self,
		pad,
		Color(1.0, 0.97, 0.90, 0.72 * pulse),
		14.0,
		CandyDraw.WOOD_DARK,
		2.4
	)
	var c: Vector2 = Vector2(pad.get_center().x, pad.position.y + 17.0)
	CandyDraw.draw_circle_outlined(self, c, 12.0 * (0.94 + 0.06 * pulse), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.2)
	draw_line(c + Vector2(-5.2, 0.0), c + Vector2(5.2, 0.0), Color.WHITE, 2.8, true)
	draw_line(c + Vector2(0.0, -5.2), c + Vector2(0.0, 5.2), Color.WHITE, 2.8, true)


func _draw_wooden_frame() -> void:
	var left_pillar: Rect2 = Rect2(WALL_LEFT - 20.0, 0.0, 22.0, FLOOR_HEIGHT)
	var right_pillar: Rect2 = Rect2(WALL_RIGHT - 2.0, 0.0, 22.0, FLOOR_HEIGHT)
	draw_rect(left_pillar, CandyDraw.WOOD_DARK, true)
	draw_rect(right_pillar, CandyDraw.WOOD_DARK, true)
	draw_rect(Rect2(WALL_LEFT - 14.0, 0.0, 8.0, FLOOR_HEIGHT), CandyDraw.WOOD_LIGHT, true)
	draw_rect(Rect2(WALL_RIGHT + 4.0, 0.0, 8.0, FLOOR_HEIGHT), CandyDraw.WOOD_LIGHT, true)
	draw_rect(left_pillar, CandyDraw.OUTLINE, false, 3.4)
	draw_rect(right_pillar, CandyDraw.OUTLINE, false, 3.4)

	var ceil_rect: Rect2 = Rect2(WALL_LEFT - 24.0, 0.0, (WALL_RIGHT - WALL_LEFT) + 48.0, CEILING_H)
	CandyDraw.draw_rounded_rect(self, ceil_rect, CandyDraw.WOOD_DARK, 4.0, CandyDraw.OUTLINE, 3.4)
	draw_rect(Rect2(WALL_LEFT - 18.0, 5.0, (WALL_RIGHT - WALL_LEFT) + 36.0, 8.0), CandyDraw.WOOD_LIGHT, true)

	var floor_rect: Rect2 = Rect2(WALL_LEFT - 24.0, FLOOR_DECK_Y, (WALL_RIGHT - WALL_LEFT) + 48.0, FLOOR_HEIGHT - FLOOR_DECK_Y)
	CandyDraw.draw_rounded_rect(self, floor_rect, CandyDraw.WOOD_LIGHT, 4.0, CandyDraw.OUTLINE, 3.4)
	draw_rect(Rect2(WALL_LEFT - 18.0, FLOOR_DECK_Y + 3.0, (WALL_RIGHT - WALL_LEFT) + 36.0, 12.0), Color("#E5BC8E"), true)
	draw_rect(Rect2(WALL_LEFT - 18.0, FLOOR_HEIGHT - 12.0, (WALL_RIGHT - WALL_LEFT) + 36.0, 9.0), CandyDraw.WOOD_DARK, true)
	for px_v in [120.0, 240.0, 360.0, 480.0, 600.0]:
		var px: float = float(px_v)
		draw_line(Vector2(px, FLOOR_DECK_Y + 2.0), Vector2(px, FLOOR_HEIGHT - 12.0), Color(0.43, 0.30, 0.24, 0.35), 2.0)


func _draw_exterior_charms() -> void:
	var leaf_col: Color = Color("#83B88C")
	var flower_col: Color = CandyDraw.PINK_SOFT if (floor_index % 2 == 0) else CandyDraw.STAR_YELLOW
	var ly: float = 192.0
	CandyDraw.draw_ellipse_outlined(self, Vector2(WALL_LEFT - 24.0, ly), Vector2(10.0, 6.5), leaf_col, CandyDraw.OUTLINE, 2.2, -0.4, 12)
	CandyDraw.draw_ellipse_outlined(self, Vector2(WALL_LEFT - 20.0, ly + 11.0), Vector2(9.0, 6.0), leaf_col.lightened(0.08), CandyDraw.OUTLINE, 2.2, 0.3, 12)
	CandyDraw.draw_circle_outlined(self, Vector2(WALL_LEFT - 24.0, ly + 6.0), 4.5, flower_col, CandyDraw.OUTLINE, 1.8)
	var ry: float = 138.0
	CandyDraw.draw_ellipse_outlined(self, Vector2(WALL_RIGHT + 24.0, ry), Vector2(10.0, 6.5), leaf_col, CandyDraw.OUTLINE, 2.2, 0.4, 12)
	CandyDraw.draw_ellipse_outlined(self, Vector2(WALL_RIGHT + 20.0, ry + 11.0), Vector2(9.0, 6.0), leaf_col.lightened(0.08), CandyDraw.OUTLINE, 2.2, -0.3, 12)
	CandyDraw.draw_circle_outlined(self, Vector2(WALL_RIGHT + 24.0, ry + 6.0), 4.5, flower_col, CandyDraw.OUTLINE, 1.8)
