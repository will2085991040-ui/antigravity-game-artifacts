extends Node2D
class_name CandyTowerWorld
## Vertical scrollable 9:16 Candy Tower World (720px wide, grows upward floor-by-floor):
## - Hero-proportioned 360px floors + seamless edge-to-edge Ground Garden melting into mossy/snowy hills
## - Smooth touch/mouse drag + mouse wheel + inertia + Tween floor focusing
## - Deep twilight indigo / pastel day sky with ZERO Venn-diagram cloud artifacts
## - True GPU additive courtyard lanterns & window snow spill + 4-season weather particles
## - Juicy ProductParticle candy arcs to Top HUD + PotOfGoldCoinShowerVFX radial bursts!

signal station_popover_opened(station_uid: String)
signal rest_popover_opened(rest_uid: String)
signal empty_slot_selected(floor_index: int, slot_index: int)
signal piggy_bank_clicked()

const TOWER_WIDTH := 720.0
const FLOOR_HEIGHT := TowerFloorView.FLOOR_HEIGHT # 360.0
const GARDEN_HEIGHT := 280.0
const GARDEN_MEADOW_EXTEND := 260.0 # Extends lush mossy/snowy hills smoothly past bottom dock!
const CAP_HEIGHT := 240.0
const TOP_HUD_SAFE := 155.0
const BOTTOM_HUD_SAFE := 155.0
const DRAG_THRESHOLD_PX := 14.0

const FLOOR_SCENE_PATH := "res://scenes/tower/tower_floor_view.tscn"
const EVENT_SCENE_PATH := "res://scenes/events/timed_event_node.tscn"
const PIGGY_CENTER := Vector2(548.0, 152.0)
const CHOCO_MOLE_POS := Vector2(452.0, 212.0)
const RAIN_FROG_STEPSTONE_POS := Vector2(246.0, 220.0)
const GARDEN_REST_POS := {
	"rest_cotton_tree": Vector2(158.0, 146.0),
	"rest_trampoline": Vector2(342.0, 172.0),
}
const GARDEN_REST_FALLBACK_SLOTS := [
	Vector2(158.0, 146.0),
	Vector2(342.0, 172.0),
	Vector2(248.0, 206.0),
]

# World scroll & camera state (camera_world_y = world Y centered on screen)
var camera_world_y: float = -160.0
var _scroll_velocity: float = 0.0
var _is_dragging: bool = false
var _pointer_down: bool = false
var _pointer_start_pos: Vector2 = Vector2.ZERO
var _last_pointer_pos: Vector2 = Vector2.ZERO
var _active_touch_idx: int = -1
var _focus_tween: Tween = null

# Day/Night + Season + Weather state
var game_hour: float = 10.5
var is_night: bool = false
var season_id: String = "spring"
var weather_id: String = "sunny"
var sunbeam_intensity: float = 0.8
var lamp_glow_intensity: float = 0.0
var _sky_top_col: Color = Color("#A8DDF5")
var _sky_bot_col: Color = Color("#FFF4DF")

var _time: float = 0.0
var _piggy_wiggle: float = 0.0
var _cap_bounce: float = 0.0
var _mole_pop_anim: float = 0.0
var _rain_frog_hop: float = 0.0
var _rain_frog_spawn_cd: float = 0.0
var _photo_bubble_timer: float = 2.5
var _photo_bubble_bunny_uid: String = ""
var _photo_rotate_timer: float = 0.0
var _action_bubble_timer: float = 24.0
var _using_garden_png: bool = false
var _event_burst_spawned: bool = false
var _last_synced_tower_pos: Vector2 = Vector2(99999.0, 99999.0)

# Scene layers
var _sky_layer: Node2D = null
var _tower_content: Node2D = null
var _garden_layer: Node2D = null
var _garden_light_overlay: Node2D = null
var _floors_container: Node2D = null
var _penthouse_layer: Node2D = null
var _events_layer: Node2D = null
var _effects_layer: Node2D = null
var _weather_layer: Node2D = null
var _popover_layer: CanvasLayer = null

# Labels inside Penthouse & Garden
var _cap_title_label: Label = null
var _cap_cost_label: Label = null
var _piggy_label: Label = null
var _mole_label: Label = null

# Dynamic entities & visual particles
var _floor_views: Dictionary = {} # floor_index -> TowerFloorView
var _garden_rest_nodes: Dictionary = {} # rest_uid -> RestStationNode (Floor 1 courtyard)
var _event_nodes: Dictionary = {} # event_uid -> TimedEventNode
var _floating_candies: Array = [] # ProductParticle entries arching toward Top HUD
var _floating_sweetness: Array = [] # Pink Sweetness (♡) orbs arching toward Top HUD
var _sale_popups: Array = [] # [{label, pos, vel, age, max_age}]
var _confetti_sparks: Array = [] # PotOfGoldCoinShowerVFX tumbling coins, stars & glints
var _weather_particles: Array = [] # [{pos, vel, phase, size, rot, rot_vel, tint}]
var _bg_stars: Array = [] # [{nx, ny, r, phase}]
var _bg_clouds: Array = [] # [{x, y, w, h, speed}]

var _floor_scene: PackedScene = null
var _event_scene: PackedScene = null

# Active lightweight die-cut sticker popover
var _popover_backdrop: ColorRect = null
var _popover_panel: PanelContainer = null
var _popover_vbox: VBoxContainer = null
var _active_popover_kind: String = ""
var _active_popover_target: String = ""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ResourceLoader.exists(FLOOR_SCENE_PATH):
		_floor_scene = ResourceLoader.load(FLOOR_SCENE_PATH) as PackedScene
	if ResourceLoader.exists(EVENT_SCENE_PATH):
		_event_scene = ResourceLoader.load(EVENT_SCENE_PATH) as PackedScene

	_init_sky_decor()
	_build_scene_layers()
	_build_popover_ui()
	_connect_signals()
	_sync_time_weather_state()
	_init_weather_particles()
	rebuild_tower()
	sync_active_events()
	_reset_initial_camera()


func _init_sky_decor() -> void:
	_bg_stars.clear()
	for _i in range(48):
		_bg_stars.append({
			"nx": randf_range(0.03, 0.97),
			"ny": randf_range(0.03, 0.62),
			"r": randf_range(1.6, 3.6),
			"phase": randf() * TAU,
		})
	_bg_clouds.clear()
	for i in range(5):
		_bg_clouds.append({
			"x": -40.0 + float(i) * 165.0 + randf_range(-25.0, 25.0),
			"y": 132.0 + float(i % 3) * 92.0 + randf_range(-16.0, 16.0),
			"w": randf_range(112.0, 172.0),
			"h": randf_range(38.0, 56.0),
			"speed": randf_range(5.5, 13.0),
		})


func _build_scene_layers() -> void:
	_sky_layer = _get_or_create_node2d(self, "SkyBackdrop", -20)
	_sky_layer.draw.connect(_draw_sky_backdrop)

	_tower_content = _get_or_create_node2d(self, "TowerContent", 0)
	_garden_layer = _get_or_create_node2d(_tower_content, "GroundGarden", 1)
	_garden_layer.draw.connect(_draw_ground_garden)

	# Additive courtyard lantern & window-spill glow layer on top of GroundGarden
	_garden_light_overlay = _get_or_create_node2d(_garden_layer, "GardenLightOverlay", 4)
	var g_add_mat: CanvasItemMaterial = CanvasItemMaterial.new()
	g_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_garden_light_overlay.material = g_add_mat
	_garden_light_overlay.draw.connect(_draw_garden_light_overlay)

	_floors_container = _get_or_create_node2d(_tower_content, "FloorsContainer", 2)

	_penthouse_layer = _get_or_create_node2d(_tower_content, "PenthouseCap", 3)
	_penthouse_layer.draw.connect(_draw_penthouse_cap)

	_events_layer = _get_or_create_node2d(_tower_content, "EventsLayer", 7)

	_effects_layer = _get_or_create_node2d(_tower_content, "EffectsLayer", 10)
	_effects_layer.draw.connect(_draw_effects_layer)

	_weather_layer = _get_or_create_node2d(self, "WeatherParticlesLayer", 20)
	_weather_layer.draw.connect(_draw_weather_particles)

	# Labels for Penthouse Cap & Ground Piggy Bank
	_cap_title_label = Label.new()
	_cap_title_label.name = "CapTitleLabel"
	_cap_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap_title_label.position = Vector2(180.0, 76.0)
	_cap_title_label.size = Vector2(360.0, 30.0)
	_cap_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap_title_label.label_settings = CandyDraw.make_label_settings(18, CandyDraw.CREAM, CandyDraw.OUTLINE, 5)
	_cap_title_label.text = "✦ 待解锁云朵施工层 ✦"
	_penthouse_layer.add_child(_cap_title_label)

	_cap_cost_label = Label.new()
	_cap_cost_label.name = "CapCostLabel"
	_cap_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cap_cost_label.position = Vector2(210.0, 134.0)
	_cap_cost_label.size = Vector2(300.0, 34.0)
	_cap_cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap_cost_label.label_settings = CandyDraw.make_label_settings(17, Color.WHITE, CandyDraw.OUTLINE, 5)
	_cap_cost_label.text = "解锁下一层"
	_penthouse_layer.add_child(_cap_cost_label)

	_piggy_label = Label.new()
	_piggy_label.name = "PiggyBankLabel"
	_piggy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_piggy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_piggy_label.position = Vector2(PIGGY_CENTER.x - 56.0, PIGGY_CENTER.y + 42.0)
	_piggy_label.size = Vector2(112.0, 22.0)
	_piggy_label.z_index = 5
	_piggy_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p_ls: LabelSettings = LabelSettings.new()
	p_ls.font_size = 12
	p_ls.font_color = CandyDraw.OUTLINE_DARK
	p_ls.outline_color = Color(1.0, 0.99, 0.95, 0.9)
	p_ls.outline_size = 1
	_piggy_label.label_settings = p_ls
	_piggy_label.text = "糖果储蓄罐"
	_garden_layer.add_child(_piggy_label)

	_mole_label = Label.new()
	_mole_label.name = "ChocoMoleLabel"
	_mole_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mole_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mole_label.position = Vector2(CHOCO_MOLE_POS.x - 42.0, CHOCO_MOLE_POS.y + 18.0)
	_mole_label.size = Vector2(84.0, 20.0)
	_mole_label.z_index = 5
	_mole_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mole_label.label_settings = p_ls
	_mole_label.text = "可可鼹鼠"
	_mole_label.visible = false
	_garden_layer.add_child(_mole_label)


func _get_or_create_node2d(parent: Node, node_name: String, z_idx: int) -> Node2D:
	var n: Node2D = parent.get_node_or_null(node_name) as Node2D
	if n == null:
		n = Node2D.new()
		n.name = node_name
		parent.add_child(n)
	n.z_index = z_idx
	n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return n


func _build_popover_ui() -> void:
	_popover_layer = get_node_or_null("WorldPopoverLayer") as CanvasLayer
	if _popover_layer == null:
		_popover_layer = CanvasLayer.new()
		_popover_layer.name = "WorldPopoverLayer"
		_popover_layer.layer = 12
		add_child(_popover_layer)

	_popover_backdrop = ColorRect.new()
	_popover_backdrop.name = "PopoverBackdrop"
	_popover_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popover_backdrop.color = Color(0.24, 0.16, 0.12, 0.34)
	_popover_backdrop.visible = false
	_popover_backdrop.gui_input.connect(_on_popover_backdrop_input)
	_popover_layer.add_child(_popover_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popover_backdrop.add_child(center)

	_popover_panel = PanelContainer.new()
	_popover_panel.custom_minimum_size = Vector2(360.0, 0.0)
	_popover_panel.add_theme_stylebox_override("panel", CandyDraw.make_sticker_stylebox(CandyDraw.CREAM, 22, 4, CandyDraw.OUTLINE))
	center.add_child(_popover_panel)

	_popover_vbox = VBoxContainer.new()
	_popover_vbox.add_theme_constant_override("separation", 10)
	_popover_panel.add_child(_popover_vbox)


func _connect_signals() -> void:
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb == null:
		return
	var pairs: Array = [
		["station_built", _on_station_built],
		["station_upgraded", _on_station_upgraded],
		["candy_produced", _on_candy_produced],
		["bunny_spawned", _on_bunny_spawned],
		["floor_unlocked", _on_floor_unlocked],
		["event_spawned", _on_event_spawned],
		["event_claimed", _on_event_claimed],
		["event_expired", _on_event_expired],
		["time_weather_changed", _on_time_weather_changed],
		["focus_floor_requested", focus_floor],
		["photo_taken", _on_photo_taken],
		["game_loaded", _on_game_loaded],
		["rest_station_built", _on_rest_station_built],
		["rest_station_upgraded", _on_rest_station_upgraded],
		["sweetness_produced", _on_sweetness_produced],
		["candy_sold_from_tray", _on_candy_sold_from_tray],
		["quick_upgrade_performed", _on_quick_upgrade_performed],
	]
	for pair_v in pairs:
		var pair: Array = pair_v as Array
		var sig_name: String = str(pair[0])
		var cb: Callable = pair[1] as Callable
		if sb.has_signal(sig_name) and not sb.is_connected(sig_name, cb):
			sb.connect(sig_name, cb)


# ==============================================================================
# Tower Building & Synchronization
# ==============================================================================
func _get_unlocked_floors() -> int:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null:
		var uf: Variant = gm.get("unlocked_floors")
		if uf is int and int(uf) >= 1:
			return int(uf)
	return 1


func rebuild_tower() -> void:
	var unlocked: int = _get_unlocked_floors()
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var all_stations: Dictionary = {}
	if gm != null and gm.get("stations") is Dictionary:
		all_stations = gm.get("stations") as Dictionary

	# Group stations by 1-based floor_index
	var by_floor: Dictionary = {}
	for st_val in all_stations.values():
		if st_val is Dictionary:
			var st_dict: Dictionary = st_val as Dictionary
			var f_num: int = clampi(int(st_dict.get("floor_index", 1)), 1, maxi(unlocked, 1))
			if not by_floor.has(f_num):
				by_floor[f_num] = []
			(by_floor[f_num] as Array).append(st_dict)

	# Ensure FloorViews 1 .. unlocked exist and stack UPWARD!
	for f_num in range(1, unlocked + 1):
		var fv: TowerFloorView = _floor_views.get(f_num, null) as TowerFloorView
		if fv == null or not is_instance_valid(fv):
			fv = _instantiate_floor_view()
			_floors_container.add_child(fv)
			_floor_views[f_num] = fv
			fv.empty_slot_clicked.connect(_on_empty_slot_clicked)
			fv.station_selected.connect(_on_station_selected)
			fv.rest_station_selected.connect(_on_rest_station_selected)
			fv.bunny_selected.connect(_on_bunny_selected)

		var f_def: Dictionary = {}
		if dr != null and dr.has_method("get_floor_def"):
			var fetched: Variant = dr.call("get_floor_def", f_num)
			if fetched is Dictionary:
				f_def = fetched as Dictionary
		fv.position = Vector2(0.0, -float(f_num) * FLOOR_HEIGHT)
		fv.setup(f_num, f_def)
		var floor_arr: Array = by_floor.get(f_num, []) as Array
		fv.sync_slots(floor_arr)
		fv.set_lighting(sunbeam_intensity, lamp_glow_intensity, _sky_top_col.lerp(_sky_bot_col, 0.55), is_night, _get_wind_strength())

	# Remove extra floors if save reset
	for f_key in _floor_views.keys():
		if int(f_key) < 1 or int(f_key) > unlocked:
			var old_fv: Node = _floor_views[f_key] as Node
			if is_instance_valid(old_fv):
				old_fv.queue_free()
			_floor_views.erase(f_key)

	# Position Penthouse Unlock Cap directly above highest unlocked floor!
	_penthouse_layer.position = Vector2(0.0, -float(unlocked) * FLOOR_HEIGHT - CAP_HEIGHT)
	sync_garden_rest_stations()
	_update_penthouse_labels()
	_clamp_camera(true)


func sync_garden_rest_stations() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null or not gm.has_method("get_rest_stations_on_floor"):
		return
	var floor1_rests_v: Variant = gm.call("get_rest_stations_on_floor", 1)
	if not (floor1_rests_v is Array):
		return

	var seen: Dictionary = {}
	var idx: int = 0
	var floor1_targets: Array = []

	for r_v in (floor1_rests_v as Array):
		if not (r_v is Dictionary):
			continue
		var rdict: Dictionary = r_v as Dictionary
		var ruid: String = str(rdict.get("uid", ""))
		var rid: String = str(rdict.get("rest_id", ""))
		if ruid.is_empty():
			continue
		seen[ruid] = true

		var target_pos: Vector2 = GARDEN_REST_FALLBACK_SLOTS[idx % GARDEN_REST_FALLBACK_SLOTS.size()] as Vector2
		if GARDEN_REST_POS.has(rid):
			target_pos = GARDEN_REST_POS[rid] as Vector2
		idx += 1

		var rn: RestStationNode = _garden_rest_nodes.get(ruid, null) as RestStationNode
		if rn == null or not is_instance_valid(rn):
			rn = RestStationNode.new()
			_garden_layer.add_child(rn)
			_garden_rest_nodes[ruid] = rn
		rn.position = target_pos
		rn.z_index = 2
		rn.setup(ruid, rdict)
		rn.set_night_state(is_night)

		if gm.has_method("register_rest_position"):
			gm.call("register_rest_position", ruid, rn.get_sweetness_spawn_global_pos())

		# Expose courtyard visit spot in Floor 1's local space so Floor 1 bunnies hop down to rest!
		floor1_targets.append({
			"rest_uid": ruid,
			"anim_style": rn.anim_style,
			"floor_local_pos": Vector2(clampf(target_pos.x + 28.0, 74.0, 646.0), FLOOR_HEIGHT + target_pos.y + 4.0),
		})

	for ruid_v in _garden_rest_nodes.keys():
		var ruid: String = str(ruid_v)
		if not seen.has(ruid):
			var old_n: Node = _garden_rest_nodes[ruid] as Node
			if is_instance_valid(old_n):
				old_n.queue_free()
			_garden_rest_nodes.erase(ruid)

	var fv1: TowerFloorView = _floor_views.get(1, null) as TowerFloorView
	if fv1 != null and is_instance_valid(fv1):
		fv1.set_external_rest_targets(floor1_targets)


func _instantiate_floor_view() -> TowerFloorView:
	if _floor_scene != null:
		return _floor_scene.instantiate() as TowerFloorView
	return TowerFloorView.new()


func _update_penthouse_labels() -> void:
	var unlocked: int = _get_unlocked_floors()
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var max_floors: int = 12
	if gm != null and gm.has_method("get_max_floors"):
		max_floors = int(gm.call("get_max_floors"))
	if unlocked >= max_floors:
		_cap_title_label.text = "✦ 糖果塔已达最高星空顶阁 ✦"
		_cap_cost_label.text = "全 %d 层已圆满建成" % max_floors
		return

	var next_floor_num: int = unlocked + 1
	_cap_title_label.text = "第 %d 层 · 云朵施工中" % next_floor_num
	var cost_str: String = "免费解锁"
	if gm != null and gm.has_method("get_next_floor_cost"):
		var cost_val: Variant = gm.call("get_next_floor_cost")
		cost_str = "解锁 %dF · %s 金币" % [next_floor_num, CandyDraw.format_amount(cost_val)]
	else:
		cost_str = "解锁 %dF 糖果新楼层" % next_floor_num
	_cap_cost_label.text = cost_str


func sync_active_events() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null or not (gm.get("active_events") is Dictionary):
		return
	var active: Dictionary = gm.get("active_events") as Dictionary
	for uid_v in active.keys():
		var uid: String = str(uid_v)
		if not _event_nodes.has(uid):
			_spawn_event_visual(active[uid_v] as Dictionary)
	for uid_v in _event_nodes.keys():
		var uid: String = str(uid_v)
		if not active.has(uid):
			var n: Node = _event_nodes[uid] as Node
			if is_instance_valid(n):
				n.queue_free()
			_event_nodes.erase(uid)


func _spawn_event_visual(event_instance: Dictionary) -> void:
	if event_instance.is_empty():
		return
	var uid: String = str(event_instance.get("uid", event_instance.get("event_uid", "")))
	if uid.is_empty():
		uid = "ev_%d" % Time.get_ticks_msec()
		event_instance["uid"] = uid
	if _event_nodes.has(uid) and is_instance_valid(_event_nodes[uid]):
		return

	var unlocked: int = _get_unlocked_floors()
	var f_num: int = 1
	if event_instance.has("floor_index"):
		var raw_f: int = int(event_instance.get("floor_index", 1))
		f_num = clampi(raw_f if raw_f >= 1 else 1, 1, maxi(unlocked, 1))
	else:
		f_num = randi_range(1, maxi(unlocked, 1))
		var gm: Node = CandyDraw.get_singleton("GameManager")
		if gm != null and gm.get("active_events") is Dictionary:
			var act: Dictionary = gm.get("active_events") as Dictionary
			if act.has(uid) and act[uid] is Dictionary:
				(act[uid] as Dictionary)["floor_index"] = f_num - 1

	# Place timed events cleanly without colliding with bunnies or stations!
	var eid: String = str(event_instance.get("event_id", event_instance.get("id", "")))
	var slot_idx: int = clampi(int(event_instance.get("slot_index", randi() % TowerFloorView.SLOT_COUNT)), 0, TowerFloorView.SLOT_COUNT - 1)
	var anchor_x: float = float(TowerFloorView.SLOT_CENTER_X[slot_idx])
	var anchor_y: float = -float(f_num) * FLOOR_HEIGHT + 78.0
	if eid == "cloud_balloon_bunny":
		anchor_x = TOWER_WIDTH * 0.5
		anchor_y = -float(f_num) * FLOOR_HEIGHT + 76.0
	elif eid == "rain_dew_frog":
		anchor_x = RAIN_FROG_STEPSTONE_POS.x
		anchor_y = RAIN_FROG_STEPSTONE_POS.y
	elif eid == "season_snail":
		anchor_x = TOWER_WIDTH * 0.5
		anchor_y = 224.0
	elif eid == "sugar_butterfly":
		anchor_x = TOWER_WIDTH * 0.5
		anchor_y = -float(unlocked) * FLOOR_HEIGHT - 30.0
	var anchor: Vector2 = Vector2(anchor_x, anchor_y)

	var node: TimedEventNode = _event_scene.instantiate() as TimedEventNode if _event_scene != null else TimedEventNode.new()
	_events_layer.add_child(node)
	node.setup(event_instance, anchor)
	node.claim_dialog_requested.connect(_open_event_claim_popover)
	node.instant_claimed.connect(_on_event_instant_claimed)
	node.balloon_shaken.connect(_on_event_balloon_shaken)
	_event_nodes[uid] = node


# ==============================================================================
# Scrolling, Camera Bounds & Input Handling
# ==============================================================================
func _reset_initial_camera() -> void:
	var unlocked: int = _get_unlocked_floors()
	# Frame Floor 1 + lush ground garden hero-centered between Top HUD & Bottom Dock!
	if unlocked <= 1:
		camera_world_y = -155.0
	else:
		camera_world_y = -float(unlocked) * FLOOR_HEIGHT * 0.36
	_clamp_camera(true)
	_apply_tower_transform()


func _get_camera_bounds() -> Vector2:
	var vp: Vector2 = get_viewport_rect().size
	var unlocked: int = _get_unlocked_floors()
	var world_top: float = -float(unlocked) * FLOOR_HEIGHT - CAP_HEIGHT - TOP_HUD_SAFE
	var world_bottom: float = GARDEN_HEIGHT + BOTTOM_HUD_SAFE
	var total_h: float = world_bottom - world_top
	if total_h <= vp.y:
		var mid: float = (world_top + world_bottom) * 0.5
		return Vector2(mid, mid)
	var min_cam: float = world_top + vp.y * 0.5
	var max_cam: float = world_bottom - vp.y * 0.5
	return Vector2(min_cam, max_cam)


func _clamp_camera(hard: bool = false) -> void:
	var b: Vector2 = _get_camera_bounds()
	if hard:
		camera_world_y = clampf(camera_world_y, b.x, b.y)
		_scroll_velocity = 0.0
	else:
		if camera_world_y < b.x:
			camera_world_y = lerpf(camera_world_y, b.x, 0.22)
			_scroll_velocity *= 0.65
		elif camera_world_y > b.y:
			camera_world_y = lerpf(camera_world_y, b.y, 0.22)
			_scroll_velocity *= 0.65


func _apply_tower_transform() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var offset_x: float = (vp.x - TOWER_WIDTH) * 0.5
	var next_pos: Vector2 = Vector2(offset_x, vp.y * 0.5 - camera_world_y)
	_tower_content.position = next_pos
	if next_pos.distance_squared_to(_last_synced_tower_pos) > 1.0:
		_last_synced_tower_pos = next_pos
		_sync_station_positions_to_gm()


func _sync_station_positions_to_gm() -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm == null:
		return
	var can_st: bool = gm.has_method("register_station_position")
	var can_rest: bool = gm.has_method("register_rest_position")
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if not is_instance_valid(fv):
			continue
		if can_st:
			for uid_v in fv._station_nodes.keys():
				var sn: StationNode = fv._station_nodes[uid_v] as StationNode
				if is_instance_valid(sn):
					gm.call("register_station_position", str(uid_v), sn.get_candy_spawn_global_pos())
		if can_rest:
			for ruid_v in fv._rest_nodes.keys():
				var rn: RestStationNode = fv._rest_nodes[ruid_v] as RestStationNode
				if is_instance_valid(rn):
					gm.call("register_rest_position", str(ruid_v), rn.get_sweetness_spawn_global_pos())
	if can_rest:
		for ruid_v in _garden_rest_nodes.keys():
			var grn: RestStationNode = _garden_rest_nodes[ruid_v] as RestStationNode
			if is_instance_valid(grn):
				gm.call("register_rest_position", str(ruid_v), grn.get_sweetness_spawn_global_pos())


func focus_floor(floor_index: int) -> void:
	var unlocked: int = _get_unlocked_floors()
	var f_num: int = clampi(floor_index if floor_index >= 1 else 1, 1, maxi(unlocked, 1))
	var target_y: float = -float(f_num) * FLOOR_HEIGHT + FLOOR_HEIGHT * 0.5
	var b: Vector2 = _get_camera_bounds()
	target_y = clampf(target_y, b.x, b.y)

	_scroll_velocity = 0.0
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(self, "camera_world_y", target_y, 0.55)

	if _floor_views.has(f_num) and is_instance_valid(_floor_views[f_num]):
		(_floor_views[f_num] as TowerFloorView).play_focus_highlight()


func _unhandled_input(event: InputEvent) -> void:
	if _popover_backdrop != null and _popover_backdrop.visible:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cancel_focus_tween()
			_scroll_velocity -= 720.0
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cancel_focus_tween()
			_scroll_velocity += 720.0
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_pointer(mb.position)
			else:
				_end_pointer(mb.position)
	elif event is InputEventMouseMotion and _pointer_down and _active_touch_idx == -1:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_move_pointer(mm.position)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed and _active_touch_idx == -1:
			_active_touch_idx = st.index
			_begin_pointer(st.position)
		elif not st.pressed and st.index == _active_touch_idx:
			_active_touch_idx = -1
			_end_pointer(st.position)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if sd.index == _active_touch_idx:
			_move_pointer(sd.position)


func _cancel_focus_tween() -> void:
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()


func _begin_pointer(pos: Vector2) -> void:
	_cancel_focus_tween()
	_pointer_down = true
	_is_dragging = false
	_pointer_start_pos = pos
	_last_pointer_pos = pos
	_scroll_velocity = 0.0


func _move_pointer(pos: Vector2) -> void:
	var dy: float = pos.y - _last_pointer_pos.y
	if not _is_dragging and pos.distance_to(_pointer_start_pos) >= DRAG_THRESHOLD_PX:
		_is_dragging = true
	if _is_dragging:
		var b: Vector2 = _get_camera_bounds()
		var factor: float = 0.35 if (camera_world_y < b.x or camera_world_y > b.y) else 1.0
		camera_world_y -= dy * factor
		var dt: float = maxf(get_process_delta_time(), 0.008)
		_scroll_velocity = lerpf(_scroll_velocity, -dy / dt, 0.45)
	_last_pointer_pos = pos


func _end_pointer(pos: Vector2) -> void:
	var was_drag: bool = _is_dragging
	_pointer_down = false
	_is_dragging = false
	if not was_drag and pos.distance_to(_pointer_start_pos) < DRAG_THRESHOLD_PX:
		_dispatch_world_tap(pos)


func _dispatch_world_tap(screen_pos: Vector2) -> void:
	var global_p: Vector2 = get_canvas_transform().affine_inverse() * screen_pos

	# Priority 1: Active Timed Event Eggs!
	for ev_v in _event_nodes.values():
		var ev: TimedEventNode = ev_v as TimedEventNode
		if is_instance_valid(ev) and ev.is_hit(global_p):
			ev.on_tapped()
			return

	# Priority 2: Floor Views (Camera Bubble -> Bunny -> Station -> Mini Door -> Empty Slot)
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if is_instance_valid(fv):
			var res: Dictionary = fv.handle_tap(global_p)
			if bool(res.get("handled", false)):
				return

	# Priority 3: Penthouse Unlock Next Floor Button!
	var cap_local: Vector2 = _penthouse_layer.to_local(global_p)
	if Rect2(180.0, 96.0, 360.0, 102.0).has_point(cap_local):
		_try_unlock_next_floor()
		return

	# Priority 4: Ground Garden Rest Facilities (Cotton Candy Tree, Trampoline!)
	for r_v in _garden_rest_nodes.values():
		var rn: RestStationNode = r_v as RestStationNode
		if is_instance_valid(rn) and rn.is_hit(global_p):
			rn.on_tapped()
			_on_rest_station_selected(rn.rest_uid, rn)
			return

	# Priority 5: Ground Garden Choco Mole Courier Helper (when unlocked) & Ambient Rain Dew Frog
	var garden_local: Vector2 = _garden_layer.to_local(global_p)
	if _is_choco_mole_unlocked() and Rect2(CHOCO_MOLE_POS.x - 42.0, CHOCO_MOLE_POS.y - 54.0, 84.0, 74.0).has_point(garden_local):
		_on_choco_mole_tapped()
		return

	if weather_id == "rainy" and not _has_active_event_id("rain_dew_frog"):
		if Rect2(RAIN_FROG_STEPSTONE_POS.x - 40.0, RAIN_FROG_STEPSTONE_POS.y - 44.0, 80.0, 72.0).has_point(garden_local):
			_on_ambient_rain_frog_tapped()
			return

	# Priority 6: Ground Garden Candy Piggy Bank (实体离线宝箱!)
	if Rect2(PIGGY_CENTER.x - 68.0, PIGGY_CENTER.y - 68.0, 136.0, 136.0).has_point(garden_local):
		_on_piggy_bank_tapped()
		return


# ==============================================================================
# Process Loop: Scroll Inertia, Lighting, Weather, Popups & Camera Bubble
# ==============================================================================
func _process(delta: float) -> void:
	_time += delta
	if _piggy_wiggle > 0.0:
		_piggy_wiggle = maxf(0.0, _piggy_wiggle - delta * 2.5)
	if _cap_bounce > 0.0:
		_cap_bounce = maxf(0.0, _cap_bounce - delta * 3.0)
	if _mole_pop_anim > 0.0:
		_mole_pop_anim = maxf(0.0, _mole_pop_anim - delta * 1.9)
	if _rain_frog_hop > 0.0:
		_rain_frog_hop = maxf(0.0, _rain_frog_hop - delta * 2.6)
	if _rain_frog_spawn_cd > 0.0:
		_rain_frog_spawn_cd = maxf(0.0, _rain_frog_spawn_cd - delta)

	if _mole_label != null:
		_mole_label.visible = _is_choco_mole_unlocked()

	# Scroll inertia & smooth rubber-band clamping
	if not _pointer_down:
		if absf(_scroll_velocity) > 4.0:
			camera_world_y += _scroll_velocity * delta
			_scroll_velocity *= exp(-7.2 * delta)
		else:
			_scroll_velocity = 0.0
		if _focus_tween == null or not _focus_tween.is_valid():
			_clamp_camera(false)
	_apply_tower_transform()

	# Smoothly drift background clouds
	var vp: Vector2 = get_viewport_rect().size
	for cl_v in _bg_clouds:
		var cl: Dictionary = cl_v as Dictionary
		cl["x"] = float(cl["x"]) + float(cl["speed"]) * _get_wind_strength() * delta
		if float(cl["x"]) > vp.x + 140.0:
			cl["x"] = -140.0

	_sync_time_weather_state()
	_update_weather_particles(delta, vp)
	_update_effects(delta)
	_update_camera_bubble_scheduler(delta)
	_update_bunny_action_bubbles(delta)
	_update_penthouse_labels()

	_sky_layer.queue_redraw()
	_garden_layer.queue_redraw()
	if _garden_light_overlay != null:
		_garden_light_overlay.queue_redraw()
	_penthouse_layer.queue_redraw()
	_effects_layer.queue_redraw()
	_weather_layer.queue_redraw()


func _sync_time_weather_state() -> void:
	var twm: Node = CandyDraw.get_singleton("TimeWeatherManager")
	if twm != null:
		var gh: Variant = twm.get("game_hour")
		if gh is float or gh is int:
			game_hour = fposmod(float(gh), 24.0)
		if twm.has_method("is_night"):
			is_night = bool(twm.call("is_night"))
		else:
			is_night = (game_hour < 6.0 or game_hour >= 19.0)
		if twm.has_method("get_season_id"):
			season_id = str(twm.call("get_season_id"))
		var wv: Variant = twm.get("weather")
		if wv is String and not (wv as String).is_empty():
			weather_id = wv as String
		if twm.has_method("get_sunbeam_intensity"):
			sunbeam_intensity = clampf(float(twm.call("get_sunbeam_intensity")), 0.0, 1.0)
		else:
			sunbeam_intensity = _fallback_sunbeam(game_hour)
		if twm.has_method("get_window_light_intensity"):
			lamp_glow_intensity = clampf(float(twm.call("get_window_light_intensity")), 0.0, 1.0)
		else:
			lamp_glow_intensity = _fallback_lamp_glow(game_hour)
	else:
		sunbeam_intensity = _fallback_sunbeam(game_hour)
		lamp_glow_intensity = _fallback_lamp_glow(game_hour)

	_compute_sky_colors(game_hour)
	var win_sky: Color = _sky_top_col.lerp(_sky_bot_col, 0.55)
	var wind: float = _get_wind_strength()
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if is_instance_valid(fv):
			fv.set_lighting(sunbeam_intensity, lamp_glow_intensity, win_sky, is_night, wind)
	for grn_v in _garden_rest_nodes.values():
		var grn: RestStationNode = grn_v as RestStationNode
		if is_instance_valid(grn):
			grn.set_night_state(is_night)


func _fallback_sunbeam(h: float) -> float:
	if h < 6.0 or h > 18.5:
		return 0.0
	return sin(clampf((h - 6.0) / 12.5, 0.0, 1.0) * PI)


func _fallback_lamp_glow(h: float) -> float:
	if h >= 17.5 or h <= 6.2:
		if h >= 17.5 and h < 19.5:
			return (h - 17.5) / 2.0
		if h > 4.5 and h <= 6.2:
			return 1.0 - (h - 4.5) / 1.7
		return 1.0
	return 0.0


func _get_wind_strength() -> float:
	return 2.4 if weather_id == "windy" else (1.45 if weather_id == "rainy" else 1.0)


func _compute_sky_colors(h: float) -> void:
	# Rich cozy twilight indigo (#222D4F -> #344572) at Dusk/Night, dreamy pastel sky by Day!
	var night_top: Color = Color("#222D4F")
	var night_bot: Color = Color("#344572")
	var dawn_top: Color = Color("#99A6DB")
	var dawn_bot: Color = Color("#FFD4C4")
	var day_top: Color = Color("#9FD8F4")
	var day_bot: Color = Color("#FFF3DC")
	var sunset_top: Color = Color("#586299")
	var sunset_bot: Color = Color("#F8B498")

	if h < 5.0:
		_sky_top_col = night_top
		_sky_bot_col = night_bot
	elif h < 7.5:
		var t: float = (h - 5.0) / 2.5
		_sky_top_col = night_top.lerp(dawn_top, t)
		_sky_bot_col = night_bot.lerp(dawn_bot, t)
	elif h < 10.0:
		var t: float = (h - 7.5) / 2.5
		_sky_top_col = dawn_top.lerp(day_top, t)
		_sky_bot_col = dawn_bot.lerp(day_bot, t)
	elif h < 16.0:
		_sky_top_col = day_top
		_sky_bot_col = day_bot
	elif h < 18.6:
		var t: float = (h - 16.0) / 2.6
		_sky_top_col = day_top.lerp(sunset_top, t)
		_sky_bot_col = day_bot.lerp(sunset_bot, t)
	elif h < 20.2:
		var t: float = (h - 18.6) / 1.6
		_sky_top_col = sunset_top.lerp(night_top, t)
		_sky_bot_col = sunset_bot.lerp(night_bot, t)
	else:
		_sky_top_col = night_top
		_sky_bot_col = night_bot

	if weather_id == "rainy":
		_sky_top_col = _sky_top_col.lerp(Color("#6F839E"), 0.32)
		_sky_bot_col = _sky_bot_col.lerp(Color("#BDCCD8"), 0.28)


func _update_camera_bubble_scheduler(delta: float) -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var cooldown_left: float = 0.0
	if gm != null:
		var cd: Variant = gm.get("photo_cooldown_left")
		if cd is float or cd is int:
			cooldown_left = float(cd)

	if cooldown_left > 0.0:
		if not _photo_bubble_bunny_uid.is_empty():
			_clear_all_camera_bubbles()
		_photo_bubble_timer = 1.5
		return

	var all_bunnies: Array = _collect_all_bunnies()
	if all_bunnies.is_empty():
		return

	if _photo_bubble_bunny_uid.is_empty():
		_photo_bubble_timer -= delta
		if _photo_bubble_timer <= 0.0:
			var chosen: BunnyActor = all_bunnies[randi() % all_bunnies.size()] as BunnyActor
			_photo_bubble_bunny_uid = chosen.bunny_uid
			chosen.set_camera_bubble_visible(true)
			_photo_rotate_timer = 18.0
	else:
		_photo_rotate_timer -= delta
		if _photo_rotate_timer <= 0.0 and all_bunnies.size() > 1:
			_clear_all_camera_bubbles()
			_photo_bubble_timer = 1.8


func _clear_all_camera_bubbles() -> void:
	_photo_bubble_bunny_uid = ""
	for b_v in _collect_all_bunnies():
		(b_v as BunnyActor).set_camera_bubble_visible(false)


func _update_bunny_action_bubbles(delta: float) -> void:
	var all_bunnies: Array = _collect_all_bunnies()
	if all_bunnies.is_empty():
		return
	for b_v in all_bunnies:
		var ba: BunnyActor = b_v as BunnyActor
		if ba.show_gift_bubble or ba.show_play_bubble:
			return
	_action_bubble_timer -= delta
	if _action_bubble_timer <= 0.0:
		_action_bubble_timer = randf_range(38.0, 56.0)
		var picked: BunnyActor = all_bunnies[randi() % all_bunnies.size()] as BunnyActor
		if randi() % 2 == 0:
			picked.set_gift_bubble_visible(true)
		else:
			picked.set_play_bubble_visible(true)


func _is_choco_mole_unlocked() -> bool:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null:
		return bool(gm.get("choco_mole_unlocked"))
	return false


func _has_active_event_id(target_eid: String) -> bool:
	for ev_v in _event_nodes.values():
		var ev: TimedEventNode = ev_v as TimedEventNode
		if is_instance_valid(ev) and ev.event_id == target_eid:
			return true
	return false


func _collect_all_bunnies() -> Array:
	var out: Array = []
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if is_instance_valid(fv):
			out.append_array(fv.get_all_bunny_actors())
	return out


# ==============================================================================
# Clean Solid-Opaque Storybook Cloud Helper (ZERO Venn-Diagram Double-Darkening!)
# ==============================================================================
func _draw_clean_cloud(
	canvas: CanvasItem,
	center: Vector2,
	width: float,
	height: float,
	fill_opaque: Color,
	outline_col: Color,
	outline_w: float
) -> void:
	# Strictly enforce alpha = 1.0 on fill & outline so overlapping lobes NEVER double-darken!
	var solid_fill: Color = Color(fill_opaque.r, fill_opaque.g, fill_opaque.b, 1.0)
	var solid_outline: Color = Color(outline_col.r, outline_col.g, outline_col.b, 1.0)
	var lobes: Array = [
		[Vector2(-width * 0.30, height * 0.08), height * 0.40],
		[Vector2(-width * 0.13, -height * 0.12), height * 0.50],
		[Vector2(width * 0.13, -height * 0.09), height * 0.48],
		[Vector2(width * 0.30, height * 0.09), height * 0.38],
	]
	var base_rect: Rect2 = Rect2(center.x - width * 0.34, center.y - height * 0.02, width * 0.68, height * 0.48)

	# Pass 1: Unified outer silhouette outline behind every lobe + base pill
	if outline_w > 0.1:
		var out_base: PackedVector2Array = CandyDraw.make_rounded_rect_points(base_rect.grow(outline_w), height * 0.24 + outline_w)
		canvas.draw_colored_polygon(out_base, solid_outline)
		for lobe_v in lobes:
			var lobe: Array = lobe_v as Array
			canvas.draw_circle(center + (lobe[0] as Vector2), float(lobe[1]) + outline_w, solid_outline)

	# Pass 2: Unified solid opaque cloud body (zero internal seams or Venn darkening!)
	var in_base: PackedVector2Array = CandyDraw.make_rounded_rect_points(base_rect, height * 0.24)
	canvas.draw_colored_polygon(in_base, solid_fill)
	for lobe_v in lobes:
		var lobe: Array = lobe_v as Array
		canvas.draw_circle(center + (lobe[0] as Vector2), float(lobe[1]), solid_fill)


# ==============================================================================
# Custom Layer Drawers: Sky, Seamless Ground Garden, Penthouse Cap, VFX & Weather
# ==============================================================================
func _draw_sky_backdrop() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var bands: int = 18
	var band_h: float = vp.y / float(bands)
	for i in range(bands):
		var t: float = float(i) / float(bands - 1)
		var col: Color = _sky_top_col.lerp(_sky_bot_col, t)
		_sky_layer.draw_rect(Rect2(0.0, float(i) * band_h, vp.x, band_h + 2.0), col, true)

	# Starry twilight sky + glowing pastel crescent moon (smooth concentric quadratic halo!)
	var night_alpha: float = _fallback_lamp_glow(game_hour)
	if night_alpha > 0.05:
		for st_v in _bg_stars:
			var st: Dictionary = st_v as Dictionary
			var tw: float = 0.45 + 0.55 * sin(_time * 2.8 + float(st["phase"]))
			var sp: Vector2 = Vector2(float(st["nx"]) * vp.x, float(st["ny"]) * vp.y)
			CandyDraw.draw_sparkle(_sky_layer, sp, float(st["r"]) * 1.55, Color(1.0, 0.97, 0.78, night_alpha * tw))
		var moon_c: Vector2 = Vector2(vp.x * 0.60, 178.0)
		TowerFloorView.draw_radial_light_pool(_sky_layer, moon_c, 74.0, Color(1.0, 0.94, 0.72, 1.0), 0.24 * night_alpha, 10)
		_sky_layer.draw_circle(moon_c, 26.0, Color(1.0, 0.96, 0.78, night_alpha))
		var sky_at_moon: Color = _sky_top_col.lerp(_sky_bot_col, clampf(moon_c.y / maxf(vp.y, 1.0), 0.0, 1.0))
		_sky_layer.draw_circle(moon_c + Vector2(10.5, -6.5), 22.0, sky_at_moon)

	# Daytime warm sun with smooth multi-layer halo
	if sunbeam_intensity > 0.08:
		var sun_t: float = clampf((game_hour - 6.0) / 12.5, 0.0, 1.0)
		var sun_p: Vector2 = Vector2(lerpf(95.0, vp.x - 95.0, sun_t), 240.0 - sin(sun_t * PI) * 90.0)
		TowerFloorView.draw_radial_light_pool(_sky_layer, sun_p, 92.0, Color(1.0, 0.93, 0.64, 1.0), 0.36 * sunbeam_intensity, 10)
		CandyDraw.draw_circle_outlined(_sky_layer, sun_p, 23.0, Color("#FFE895"), Color(0.95, 0.76, 0.36, 0.55 * sunbeam_intensity), 2.2)

	# Drifting dreamy storybook clouds — SOLID OPAQUE puffs with clean crisp outline (ZERO Venn darkening!)
	for cl_v in _bg_clouds:
		var cl: Dictionary = cl_v as Dictionary
		var cp: Vector2 = Vector2(float(cl["x"]), float(cl["y"]))
		var ny: float = clampf(cp.y / maxf(vp.y, 1.0), 0.0, 1.0)
		var local_sky: Color = _sky_top_col.lerp(_sky_bot_col, ny)
		# Daytime: crisp warm marshmallow cream; Night: soft luminous twilight-lavender puff (opaque a=1.0!)
		var day_fill: Color = Color("#FFFDF7").lerp(local_sky, 0.06)
		var night_fill: Color = Color("#465886").lerp(local_sky, 0.25)
		var cloud_fill: Color = day_fill.lerp(night_fill, night_alpha)
		var day_outline: Color = Color("#DFD2C5")
		var night_outline: Color = Color("#2C3B63")
		var cloud_outline: Color = day_outline.lerp(night_outline, night_alpha)
		_draw_clean_cloud(
			_sky_layer,
			cp,
			float(cl["w"]),
			float(cl["h"]),
			cloud_fill,
			cloud_outline,
			2.2
		)

	# Soft distant storybook forest / snow hills along lower backdrop horizon
	var hill_base: Color = Color("#A8C99A")
	match season_id:
		"autumn":
			hill_base = Color("#D2A874")
		"winter":
			hill_base = Color("#D7E7F0")
		"summer":
			hill_base = Color("#8FC48C")
	if weather_id == "snowy":
		hill_base = Color("#DAEAF2")
	var hill_night: Color = Color("#2B3B61") if (season_id == "winter" or weather_id == "snowy") else Color("#1E2B48")
	var hill_col: Color = hill_base.lerp(hill_night, night_alpha * 0.78)
	_sky_layer.draw_circle(Vector2(vp.x * 0.16, vp.y - 60.0), 300.0, hill_col)
	_sky_layer.draw_circle(Vector2(vp.x * 0.84, vp.y - 40.0), 320.0, hill_col.darkened(0.06))
	_sky_layer.draw_rect(Rect2(0.0, vp.y - 120.0, vp.x, 160.0), hill_col.darkened(0.08), true)


func _get_meadow_colors() -> Array:
	# Color-matched directly to ground_garden.png's rich mossy foreground grass + seasonal/night harmony!
	var top_col: Color = Color("#63804E")
	var bot_col: Color = Color("#4E6B3D")
	match season_id:
		"autumn":
			top_col = Color("#A88452")
			bot_col = Color("#89673B")
		"winter":
			top_col = Color("#9EB4C2")
			bot_col = Color("#7E97AA")
		"summer":
			top_col = Color("#5C8649")
			bot_col = Color("#476E38")
	if weather_id == "snowy":
		top_col = Color("#A6BCCB")
		bot_col = Color("#849DB0")
	var night_f: float = _fallback_lamp_glow(game_hour)
	var night_top: Color = Color("#243354") if (season_id == "winter" or weather_id == "snowy") else Color("#202D4B")
	var night_bot: Color = Color("#19233D") if (season_id == "winter" or weather_id == "snowy") else Color("#152038")
	return [
		top_col.lerp(night_top, night_f * 0.80),
		bot_col.lerp(night_bot, night_f * 0.84),
	]


func _draw_ground_garden() -> void:
	var meadow_cols: Array = _get_meadow_colors()
	var meadow_top: Color = meadow_cols[0] as Color
	var meadow_bot: Color = meadow_cols[1] as Color
	var night_f: float = _fallback_lamp_glow(game_hour)
	var extend_bottom: float = GARDEN_HEIGHT + GARDEN_MEADOW_EXTEND # Extends cleanly past bottom dock!

	# 1) Seamless full-width mossy meadow / snowy hill base extending smoothly past the bottom dock
	#    (ZERO floating brown box corners or abruptly clipped rectangle edges!)
	_garden_layer.draw_rect(Rect2(-120.0, 210.0, TOWER_WIDTH + 240.0, extend_bottom - 200.0), meadow_top, true)
	# Organic rolling mossy hill contours gently layered below the courtyard
	_garden_layer.draw_circle(Vector2(150.0, 470.0), 270.0, meadow_bot.lightened(0.04))
	_garden_layer.draw_circle(Vector2(575.0, 495.0), 295.0, meadow_bot)
	_garden_layer.draw_rect(Rect2(-120.0, 390.0, TOWER_WIDTH + 240.0, extend_bottom - 380.0), meadow_bot, true)

	# 2) Edge-to-edge full-width tower/ground_garden.png (720x300 native 1:1!)
	var garden_tex: Texture2D = CandyDraw.try_load_art("tower/ground_garden.png")
	_using_garden_png = (garden_tex != null)

	if _using_garden_png:
		var tint: Color = Color.WHITE
		match season_id:
			"autumn":
				tint = Color(1.0, 0.93, 0.82, 1.0)
			"winter":
				tint = Color(0.88, 0.94, 1.0, 1.0)
			"summer":
				tint = Color(0.98, 1.0, 0.95, 1.0)
		if weather_id == "snowy":
			tint = tint.lerp(Color(0.86, 0.93, 1.0, 1.0), 0.5)
		tint = tint.lerp(Color(0.46, 0.54, 0.78, 1.0), night_f * 0.72)

		var img_h: float = 340.0
		_garden_layer.draw_texture_rect(garden_tex, Rect2(0.0, 0.0, TOWER_WIDTH, img_h), false, tint)

		# Smooth 24-band cubic alpha-fade reaching 100% opaque BEFORE the bottom edge (y=340) -> ZERO straight seam!
		var fade_start_y: float = 212.0
		var fade_end_y: float = 338.0
		var steps: int = 24
		var strip_h: float = (fade_end_y - fade_start_y) / float(steps)
		for i in range(steps):
			var frac: float = float(i + 1) / float(steps)
			var blend_a: float = frac * frac * (3.0 - 2.0 * frac)
			var strip_col: Color = meadow_top.lerp(meadow_bot, frac * 0.35)
			strip_col.a = blend_a
			_garden_layer.draw_rect(
				Rect2(-40.0, fade_start_y + float(i) * strip_h, TOWER_WIDTH + 80.0, strip_h + 2.0),
				strip_col,
				true
			)
		# Solid continuation seal covering any subpixel gap right at y = 338..395
		_garden_layer.draw_rect(Rect2(-40.0, 336.0, TOWER_WIDTH + 80.0, 65.0), meadow_top.lerp(meadow_bot, 0.35), true)
	else:
		# Seamless organic procedural garden fallback (ZERO hard brown box border!)
		_garden_layer.draw_rect(Rect2(-120.0, 0.0, TOWER_WIDTH + 240.0, 260.0), meadow_top, true)
		_garden_layer.draw_circle(Vector2(180.0, 62.0), 210.0, meadow_top.lightened(0.06))
		_garden_layer.draw_circle(Vector2(540.0, 74.0), 220.0, meadow_top.lightened(0.03))

		# Cozy cream picket fence on left & right of garden
		for fx_v in [48.0, 80.0, 112.0, 144.0, 176.0, 620.0, 652.0]:
			var fx: float = float(fx_v)
			CandyDraw.draw_rounded_rect(_garden_layer, Rect2(fx, 18.0, 18.0, 48.0), CandyDraw.CREAM, 6.0, CandyDraw.OUTLINE, 2.4)
		CandyDraw.draw_rounded_rect(_garden_layer, Rect2(42.0, 34.0, 160.0, 9.0), CandyDraw.CREAM_ALT, 3.0, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_rounded_rect(_garden_layer, Rect2(612.0, 34.0, 66.0, 9.0), CandyDraw.CREAM_ALT, 3.0, CandyDraw.OUTLINE, 2.2)

		# Cute pastel stepping-stone path leading out from tower center
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(360.0, 42.0), Vector2(44.0, 15.0), CandyDraw.CREAM_ALT, CandyDraw.OUTLINE, 2.5, 0.0, 18)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(342.0, 88.0), Vector2(36.0, 13.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.4, -0.1, 16)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(372.0, 132.0), Vector2(38.0, 14.0), CandyDraw.CREAM_ALT, CandyDraw.OUTLINE, 2.4, 0.08, 16)

		# Swirl candy lollipop flowers & cozy bushes on left lawn
		CandyDraw.draw_cloud_puff(_garden_layer, Vector2(118.0, 112.0), 92.0, 42.0, Color("#8EC789"), CandyDraw.OUTLINE, 2.8)
		for lpos_v in [Vector2(88.0, 78.0), Vector2(142.0, 72.0), Vector2(215.0, 100.0)]:
			var lpos: Vector2 = lpos_v as Vector2
			_garden_layer.draw_line(lpos, lpos + Vector2(0.0, 32.0), CandyDraw.OUTLINE, 3.0)
			CandyDraw.draw_circle_outlined(_garden_layer, lpos, 13.5, CandyDraw.PINK_SOFT if lpos.x < 120.0 else CandyDraw.LAVENDER, CandyDraw.OUTLINE, 2.5)
			_garden_layer.draw_arc(lpos, 7.2, 0.0, PI * 1.7, 14, Color.WHITE, 2.6, true)

		# Procedural courtyard lantern post (warm glow drawn additively in _garden_light_overlay!)
		var lan_p: Vector2 = Vector2(252.0, 62.0)
		_garden_layer.draw_line(Vector2(252.0, 68.0), Vector2(252.0, 126.0), CandyDraw.OUTLINE, 4.0)
		CandyDraw.draw_rounded_rect(
			_garden_layer,
			Rect2(lan_p.x - 10.0, lan_p.y - 12.0, 20.0, 22.0),
			CandyDraw.STAR_YELLOW if lamp_glow_intensity > 0.15 else CandyDraw.CREAM,
			6.0,
			CandyDraw.OUTLINE,
			2.4
		)

	# 3) Rainy-Day Dew Frog visiting the wet courtyard stepping stones (ambient visit when rainy!)
	if weather_id == "rainy" and not _has_active_event_id("rain_dew_frog"):
		_draw_ambient_rain_dew_frog(RAIN_FROG_STEPSTONE_POS)

	# 4) Choco Mole Courier Helper peeking out of pastel sugar mound when unlocked!
	if _is_choco_mole_unlocked():
		_draw_choco_mole_helper(CHOCO_MOLE_POS)
		var m_pill: Rect2 = Rect2(CHOCO_MOLE_POS.x - 36.0, CHOCO_MOLE_POS.y + 18.0, 72.0, 20.0)
		CandyDraw.draw_rounded_rect(_garden_layer, m_pill, CandyDraw.CREAM, 9.0, CandyDraw.OUTLINE, 1.8, Vector2(0.0, 1.5))

	# 5) Clickable 实体糖果储蓄罐 (Offline Candy Piggy Bank) + clean cream pill under it
	_draw_candy_piggy_bank(PIGGY_CENTER)
	var p_pill: Rect2 = Rect2(PIGGY_CENTER.x - 46.0, PIGGY_CENTER.y + 42.0, 92.0, 22.0)
	CandyDraw.draw_rounded_rect(_garden_layer, p_pill, CandyDraw.CREAM, 10.0, CandyDraw.OUTLINE, 2.0, Vector2(0.0, 1.5))


func _draw_choco_mole_helper(center: Vector2) -> void:
	# Adorable Choco Mole Courier Helper peeking cheerily out of a pastel cocoa-sugar mound!
	var pop_y: float = -sin(_mole_pop_anim * PI) * 18.0 if _mole_pop_anim > 0.01 else sin(_time * 2.8) * 1.8
	var stretch: float = 1.0 + sin(_mole_pop_anim * PI) * 0.14 if _mole_pop_anim > 0.01 else 1.0
	CandyDraw.draw_soft_shadow(_garden_layer, center + Vector2(0.0, 11.0), Vector2(36.0, 10.0), 0.34)

	# Back rim of sugar-cocoa burrow mound
	CandyDraw.draw_ellipse_outlined(_garden_layer, center + Vector2(0.0, 6.0), Vector2(32.0, 12.0), Color("#A67554"), CandyDraw.OUTLINE, 2.6)
	CandyDraw.draw_ellipse_outlined(_garden_layer, center + Vector2(0.0, 4.0), Vector2(21.0, 6.5), Color("#593A28"), Color.TRANSPARENT, 0.0)

	# Mole body (tries helpers/helper_choco_mole.png first, then cozy procedural baker mole!)
	var mole_pos: Vector2 = center + Vector2(0.0, pop_y)
	_garden_layer.draw_set_transform(mole_pos, 0.0, Vector2(1.0 / sqrt(stretch), stretch))
	var used_png: bool = CandyDraw.draw_art_override(_garden_layer, "helpers/helper_choco_mole.png", Rect2(-32.0, -56.0, 64.0, 64.0), Color.WHITE, false, true)
	if not used_png:
		CandyDraw.draw_arch_outlined(_garden_layer, Rect2(-18.0, -34.0, 36.0, 36.0), Color("#8B5C42"), CandyDraw.OUTLINE, 2.8)
		# Cute cream snout + rosy nose + paws on mound rim
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(0.0, -14.0), Vector2(10.0, 7.0), CandyDraw.CREAM, CandyDraw.OUTLINE, 2.0)
		_garden_layer.draw_circle(Vector2(0.0, -16.5), 2.8, CandyDraw.PINK_DEEP)
		if _mole_pop_anim > 0.12:
			_garden_layer.draw_arc(Vector2(-7.5, -22.0), 3.4, PI * 1.15, PI * 1.85, 8, CandyDraw.OUTLINE_DARK, 2.4, true)
			_garden_layer.draw_arc(Vector2(7.5, -22.0), 3.4, PI * 1.15, PI * 1.85, 8, CandyDraw.OUTLINE_DARK, 2.4, true)
		else:
			_garden_layer.draw_circle(Vector2(-7.5, -23.0), 2.4, CandyDraw.OUTLINE_DARK)
			_garden_layer.draw_circle(Vector2(7.5, -23.0), 2.4, CandyDraw.OUTLINE_DARK)
			_garden_layer.draw_circle(Vector2(-8.2, -23.7), 0.9, Color.WHITE)
			_garden_layer.draw_circle(Vector2(6.8, -23.7), 0.9, Color.WHITE)
		_garden_layer.draw_circle(Vector2(-11.5, -18.0), 3.2, CandyDraw.CHEEK_BLUSH)
		_garden_layer.draw_circle(Vector2(11.5, -18.0), 3.2, CandyDraw.CHEEK_BLUSH)
		# Tiny white baker hat on top of head!
		CandyDraw.draw_cloud_puff(_garden_layer, Vector2(0.0, -40.0), 24.0, 12.0, Color.WHITE, CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_rounded_rect(_garden_layer, Rect2(-10.0, -36.5, 20.0, 5.5), CandyDraw.CREAM_ALT, 2.5, CandyDraw.OUTLINE, 2.0)
		# Little paws resting on front mound rim
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(-13.0, -1.0), Vector2(5.5, 3.8), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.0)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(13.0, -1.0), Vector2(5.5, 3.8), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.0)
	_garden_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Front pastel sugar-dusted mound lip & celebratory golden sparkle on sale
	CandyDraw.draw_ellipse_outlined(_garden_layer, center + Vector2(-11.0, 9.0), Vector2(14.0, 6.5), Color("#C29068"), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_ellipse_outlined(_garden_layer, center + Vector2(12.0, 9.0), Vector2(13.0, 6.0), Color("#C29068"), CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_ellipse_outlined(_garden_layer, center + Vector2(0.0, 10.5), Vector2(12.0, 5.5), Color("#D2A47C"), CandyDraw.OUTLINE, 2.2)
	if _mole_pop_anim > 0.05:
		CandyDraw.draw_sparkle(_garden_layer, center + Vector2(22.0, -46.0 + pop_y), 7.5 * _mole_pop_anim, CandyDraw.STAR_GOLD)


func _draw_ambient_rain_dew_frog(center: Vector2) -> void:
	# Wet rain puddle ripples on courtyard stepping stones + Rain Dew Frog PNG/procedural sprite!
	var ripple_t: float = fmod(_time * 0.9, 1.0)
	var rip_a: float = (1.0 - ripple_t) * 0.48
	_garden_layer.draw_arc(center + Vector2(0.0, 14.0), 12.0 + ripple_t * 24.0, 0.0, TAU, 22, Color(0.84, 0.95, 1.0, rip_a), 1.8, true)
	CandyDraw.draw_soft_shadow(_garden_layer, center + Vector2(0.0, 13.0), Vector2(24.0, 7.0), 0.28)
	var hop_y: float = -sin(_rain_frog_hop * PI) * 16.0 if _rain_frog_hop > 0.01 else -absf(sin(_time * 2.4)) * 3.5
	var pos: Vector2 = center + Vector2(0.0, hop_y)
	_garden_layer.draw_set_transform(pos, 0.0, Vector2.ONE)
	var used_png: bool = CandyDraw.draw_art_override(_garden_layer, "events/event_rain_dew_frog.png", Rect2(-32.0, -46.0, 64.0, 64.0), Color.WHITE, false, true)
	if not used_png:
		# Cozy procedural mint frog holding leaf umbrella
		_garden_layer.draw_line(Vector2(8.0, 2.0), Vector2(10.0, -26.0), CandyDraw.OUTLINE, 2.4, true)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(6.0, -26.0), Vector2(18.0, 8.5), Color("#7DCB92"), CandyDraw.OUTLINE, 2.4, -0.15, 16)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(0.0, -2.0), Vector2(15.5, 12.0), Color("#9CE0B2"), CandyDraw.OUTLINE, 2.5)
		CandyDraw.draw_circle_outlined(_garden_layer, Vector2(-7.0, -11.5), 5.0, Color("#9CE0B2"), CandyDraw.OUTLINE, 2.2)
		CandyDraw.draw_circle_outlined(_garden_layer, Vector2(7.0, -11.5), 5.0, Color("#9CE0B2"), CandyDraw.OUTLINE, 2.2)
		_garden_layer.draw_circle(Vector2(-7.0, -11.5), 2.1, CandyDraw.OUTLINE_DARK)
		_garden_layer.draw_circle(Vector2(7.0, -11.5), 2.1, CandyDraw.OUTLINE_DARK)
		_garden_layer.draw_circle(Vector2(-9.5, -4.5), 2.6, CandyDraw.CHEEK_BLUSH)
		_garden_layer.draw_circle(Vector2(9.5, -4.5), 2.6, CandyDraw.CHEEK_BLUSH)
		CandyDraw.draw_heart(_garden_layer, Vector2(0.0, 2.0), 7.5, CandyDraw.PINK_DEEP, CandyDraw.OUTLINE, 1.3)
	_garden_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_garden_light_overlay() -> void:
	# Runs on _garden_light_overlay with GPU BLEND_MODE_ADD!
	if lamp_glow_intensity <= 0.05:
		return
	var g: float = lamp_glow_intensity
	var warm_gold: Color = Color(1.0, 0.82, 0.42, 1.0)
	var warm_core: Color = Color(1.0, 0.94, 0.68, 1.0)

	# Warm golden window spill cascading from Floor 1 onto the courtyard grass/snow below!
	TowerFloorView.draw_elliptical_light_pool(_garden_light_overlay, Vector2(360.0, 26.0), Vector2(210.0, 66.0), warm_gold, 0.24 * g, 10)

	if _using_garden_png:
		# Glowing courtyard lanterns matched to ground_garden.png's illustrated lanterns!
		var flicker_a: float = 0.92 + 0.08 * sin(_time * 4.2)
		var flicker_b: float = 0.92 + 0.08 * cos(_time * 3.7 + 1.1)
		# Center standing pathway lantern
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(352.0, 84.0), 112.0, warm_gold, 0.44 * g * flicker_a, 12)
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(352.0, 84.0), 34.0, warm_core, 0.50 * g * flicker_a, 8)
		TowerFloorView.draw_elliptical_light_pool(_garden_light_overlay, Vector2(352.0, 118.0), Vector2(88.0, 28.0), warm_gold, 0.26 * g * flicker_a, 8)
		# Upper hanging tree branch lantern
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(438.0, 24.0), 68.0, warm_gold, 0.36 * g * flicker_b, 9)
		# Tree-trunk hanging lantern
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(588.0, 62.0), 84.0, warm_gold, 0.40 * g * flicker_a, 10)
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(588.0, 62.0), 26.0, warm_core, 0.42 * g * flicker_a, 7)
		# Right overhanging lantern
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(697.0, 52.0), 68.0, warm_gold, 0.34 * g * flicker_b, 9)
	else:
		var flicker: float = 0.92 + 0.08 * sin(_time * 4.0)
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(252.0, 62.0), 106.0, warm_gold, 0.44 * g * flicker, 11)
		TowerFloorView.draw_radial_light_pool(_garden_light_overlay, Vector2(252.0, 62.0), 32.0, warm_core, 0.48 * g * flicker, 8)


func _draw_candy_piggy_bank(center: Vector2) -> void:
	var wig: float = sin(_time * 24.0) * _piggy_wiggle * 0.14
	var bob: float = sin(_time * 2.6) * 2.0
	var c: Vector2 = center + Vector2(0.0, bob)

	# Grounded rich warm oval contact shadow right beneath piggy bank base
	CandyDraw.draw_soft_shadow(_garden_layer, center + Vector2(0.0, 32.0), Vector2(50.0, 14.0), 0.44)
	CandyDraw.draw_soft_shadow(_garden_layer, center + Vector2(0.0, 33.0), Vector2(36.0, 8.5), 0.32)
	_garden_layer.draw_set_transform(c, wig, Vector2.ONE)

	# Crisp AI PNG with_sticker_halo = false (prevents blurry double white border!)
	var used_png: bool = CandyDraw.draw_art_override(_garden_layer, "tower/piggy_bank.png", Rect2(-46.0, -56.0, 92.0, 92.0), Color.WHITE, false, true)
	if not used_png:
		_garden_layer.draw_circle(Vector2(0.0, -4.0), 40.0, CandyDraw.STICKER_WHITE)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(-14.0, -44.0), Vector2(7.0, 15.0), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.8, -0.22, 14)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(14.0, -44.0), Vector2(7.0, 15.0), CandyDraw.PINK_SOFT, CandyDraw.OUTLINE, 2.8, 0.22, 14)
		CandyDraw.draw_ellipse_outlined(_garden_layer, Vector2(0.0, -2.0), Vector2(36.0, 30.0), Color("#FFD9E8"), CandyDraw.OUTLINE, 3.2)
		for gx_v in [-14.0, 0.0, 14.0, -7.0, 8.0]:
			var gx: float = float(gx_v)
			var gy: float = 8.0 if absf(gx) > 10.0 else 2.0
			CandyDraw.draw_circle_outlined(_garden_layer, Vector2(gx, gy), 7.5, CandyDraw.STAR_GOLD, CandyDraw.OUTLINE, 1.8)
		CandyDraw.draw_rounded_rect(_garden_layer, Rect2(-22.0, -34.0, 44.0, 11.0), CandyDraw.STAR_YELLOW, 5.0, CandyDraw.OUTLINE, 2.6)
		_garden_layer.draw_line(Vector2(-8.0, -29.0), Vector2(8.0, -29.0), CandyDraw.OUTLINE_DARK, 3.2, true)
		CandyDraw.draw_ribbon_bow(_garden_layer, Vector2(0.0, -22.0), 0.85, CandyDraw.PINK_DEEP, 2.2)
		CandyDraw.draw_glossy_highlight(_garden_layer, Vector2(-16.0, -10.0), Vector2(6.5, 3.2), -0.5, 0.72)

	var sa: float = 0.55 + 0.45 * sin(_time * 4.0)
	CandyDraw.draw_sparkle(_garden_layer, Vector2(34.0, -34.0), 7.2, Color(1.0, 0.94, 0.60, sa))
	_garden_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_penthouse_cap() -> void:
	var bob: float = sin(_time * 1.8) * 3.0
	var bounce_s: float = 1.0 + sin(_cap_bounce * PI) * 0.06
	var night_f: float = _fallback_lamp_glow(game_hour)

	# Cozy hand-drawn scalloped bakery awning (striped slanted canopy + seamless scalloped valance, ZERO raw circle seams!)
	var roof_y: float = CAP_HEIGHT - 26.0
	var count: int = 12
	var awning_left: float = 22.0
	var awning_w: float = TOWER_WIDTH - 44.0
	var seg_w: float = awning_w / float(count)
	var scallop_r: float = seg_w * 0.5
	var val_y: float = roof_y + 20.0
	var night_tint: Color = Color(0.55, 0.62, 0.84, 1.0)
	var pink_a: Color = CandyDraw.PINK_SOFT.lerp(night_tint, night_f * 0.52)
	var cream_a: Color = CandyDraw.CREAM.lerp(night_tint, night_f * 0.48)
	var beam_a: Color = CandyDraw.WOOD_DARK.lerp(Color("#3C2F4C"), night_f * 0.45)

	# Soft warm shadow cast under awning onto top of room
	_penthouse_layer.draw_rect(Rect2(awning_left + 8.0, val_y + 4.0, awning_w - 16.0, 10.0), Color(0.24, 0.14, 0.10, 0.16), true)
	# Upper wooden roof beam
	CandyDraw.draw_rounded_rect(_penthouse_layer, Rect2(awning_left - 4.0, roof_y - 6.0, awning_w + 8.0, 12.0), beam_a, 6.0, CandyDraw.OUTLINE, 2.8)
	# Striped awning segments with smooth rounded bottom scallops (single clean polygon per stripe, no overlapping rings!)
	for i in range(count):
		var x0: float = awning_left + float(i) * seg_w
		var x1: float = x0 + seg_w
		var cx: float = (x0 + x1) * 0.5
		var col: Color = pink_a if (i % 2 == 0) else cream_a
		var poly: PackedVector2Array = PackedVector2Array()
		poly.append(Vector2(x0, roof_y + 2.0))
		poly.append(Vector2(x1, roof_y + 2.0))
		poly.append(Vector2(x1, val_y))
		for s_i in range(1, 9):
			var ang: float = float(s_i) / 9.0 * PI
			poly.append(Vector2(cx + cos(ang) * scallop_r, val_y + sin(ang) * (scallop_r * 0.54)))
		poly.append(Vector2(x0, val_y))
		_penthouse_layer.draw_colored_polygon(poly, col)
		# Crisp cocoa vertical seam + smooth bottom scallop arc
		var arc_pts: PackedVector2Array = PackedVector2Array()
		for s_i in range(10):
			var ang: float = float(s_i) / 9.0 * PI
			arc_pts.append(Vector2(cx + cos(ang) * scallop_r, val_y + sin(ang) * (scallop_r * 0.54)))
		_penthouse_layer.draw_polyline(arc_pts, CandyDraw.OUTLINE, 2.4, true)
		if i > 0:
			_penthouse_layer.draw_line(Vector2(x0, roof_y + 2.0), Vector2(x0, val_y), Color(CandyDraw.OUTLINE.r, CandyDraw.OUTLINE.g, CandyDraw.OUTLINE.b, 0.45), 1.6, true)
	_penthouse_layer.draw_line(Vector2(awning_left, roof_y + 2.0), Vector2(awning_left, val_y), CandyDraw.OUTLINE, 2.4, true)
	_penthouse_layer.draw_line(Vector2(awning_left + awning_w, roof_y + 2.0), Vector2(awning_left + awning_w, val_y), CandyDraw.OUTLINE, 2.4, true)
	_penthouse_layer.draw_line(Vector2(awning_left, roof_y + 2.0), Vector2(awning_left + awning_w, roof_y + 2.0), CandyDraw.OUTLINE, 2.4, true)

	# Dreamy fluffy solid-opaque construction cloud nest (zero Venn darkening even at night!)
	var side_cloud_col: Color = Color("#FFFDF9").lerp(Color("#D5DCF0"), night_f * 0.55)
	var mid_cloud_col: Color = Color.WHITE.lerp(Color("#E3E8F7"), night_f * 0.48)
	_draw_clean_cloud(_penthouse_layer, Vector2(180.0, 128.0 + bob), 170.0, 74.0, side_cloud_col, CandyDraw.OUTLINE, 3.0)
	_draw_clean_cloud(_penthouse_layer, Vector2(540.0, 130.0 - bob * 0.8), 170.0, 74.0, side_cloud_col, CandyDraw.OUTLINE, 3.0)
	_draw_clean_cloud(_penthouse_layer, Vector2(360.0, 114.0 + bob * 0.6), 272.0, 108.0, mid_cloud_col, CandyDraw.OUTLINE, 3.2)

	# Tiny cute wooden signpost/flag on cloud
	_penthouse_layer.draw_line(Vector2(150.0, 92.0 + bob), Vector2(150.0, 48.0 + bob), CandyDraw.OUTLINE, 3.4)
	var flag: PackedVector2Array = PackedVector2Array([
		Vector2(150.0, 49.0 + bob),
		Vector2(184.0, 58.0 + bob),
		Vector2(150.0, 68.0 + bob),
	])
	_penthouse_layer.draw_colored_polygon(flag, CandyDraw.STAR_YELLOW)
	_penthouse_layer.draw_polyline(PackedVector2Array([flag[0], flag[1], flag[2], flag[0]]), CandyDraw.OUTLINE, 2.4, true)

	# Interactive die-cut sticker Unlock Next Floor Button!
	var btn_rect: Rect2 = Rect2(220.0, 124.0, 280.0, 52.0)
	var c: Vector2 = btn_rect.get_center()
	var s_rect: Rect2 = Rect2(c - btn_rect.size * 0.5 * bounce_s, btn_rect.size * bounce_s)
	CandyDraw.draw_sticker_rounded_rect(_penthouse_layer, s_rect, CandyDraw.PINK_SOFT, 20.0, 4.5, 3.2)
	CandyDraw.draw_glossy_highlight(_penthouse_layer, Vector2(s_rect.position.x + 34.0, s_rect.position.y + 12.0), Vector2(18.0, 4.5), 0.0, 0.52)

	CandyDraw.draw_star(_penthouse_layer, Vector2(546.0, 66.0 - bob), 12.0, 5.8, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 2.2)
	CandyDraw.draw_sparkle(_penthouse_layer, Vector2(204.0, 68.0 + bob), 7.0, CandyDraw.STAR_GOLD)


# ==============================================================================
# P&S-Grade Micro-Interaction VFX: ProductParticle + PotOfGoldCoinShowerVFX
# ==============================================================================
func _get_top_hud_gold_local_pos() -> Vector2:
	# Target Top HUD Gold counter pill (top-left ~x=140, y=42 in screen space)
	var hud_screen_target: Vector2 = Vector2(140.0, 44.0)
	var global_target: Vector2 = get_canvas_transform().affine_inverse() * hud_screen_target
	return _effects_layer.to_local(global_target)


func _get_top_hud_sweetness_local_pos() -> Vector2:
	# Target Top HUD Sweetness pill (upper-right ~x=495, y=44 in screen space)
	var hud_screen_target: Vector2 = Vector2(495.0, 44.0)
	var global_target: Vector2 = get_canvas_transform().affine_inverse() * hud_screen_target
	return _effects_layer.to_local(global_target)


func spawn_sweetness_arc_effect(world_pos: Vector2, amount_text: String) -> void:
	var lp: Vector2 = _effects_layer.to_local(world_pos)
	var target_p: Vector2 = _get_top_hud_sweetness_local_pos()
	var orb_count: int = 3
	for idx in range(orb_count):
		var start_p: Vector2 = lp + Vector2(randf_range(-16.0, 16.0), randf_range(-8.0, 8.0))
		var pop_p: Vector2 = start_p + Vector2(randf_range(-30.0, 30.0), randf_range(-56.0, -34.0))
		var ctrl_p: Vector2 = pop_p.lerp(target_p, 0.45) + Vector2(randf_range(-110.0, 110.0), -60.0)
		_floating_sweetness.append({
			"start_pos": start_p,
			"pop_pos": pop_p,
			"ctrl_pos": ctrl_p,
			"target_pos": target_p,
			"pos": start_p,
			"age": -float(idx) * 0.08,
			"pop_dur": 0.28,
			"max_age": 1.12,
			"size": randf_range(11.5, 14.5),
			"glint_phase": randf() * TAU,
		})

	var lbl: Label = Label.new()
	lbl.text = amount_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(132.0, 28.0)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.label_settings = CandyDraw.make_label_settings(17, Color("#FFD0E4"), CandyDraw.OUTLINE, 4)
	lbl.position = lp + Vector2(-66.0, -34.0)
	_effects_layer.add_child(lbl)
	_sale_popups.append({
		"label": lbl,
		"pos": lbl.position,
		"vel": Vector2(randf_range(-8.0, 8.0), -52.0),
		"age": 0.0,
		"max_age": 1.08,
	})


func spawn_candy_sale_effect(world_pos: Vector2, amount_text: String, candy_color: Color) -> void:
	var lp: Vector2 = _effects_layer.to_local(world_pos)
	var start_p: Vector2 = lp + Vector2(randf_range(-10.0, 10.0), 0.0)
	var pop_p: Vector2 = start_p + Vector2(randf_range(-24.0, 24.0), -48.0)
	var target_p: Vector2 = _get_top_hud_gold_local_pos()
	var mid_ctrl: Vector2 = pop_p.lerp(target_p, 0.45) + Vector2(randf_range(-90.0, 90.0), -70.0)

	# Juicy bouncy ProductParticle: pops upward with TRANS_BACK squash-stretch,
	# glints with a 4-point star sparkle, then smoothly arcs upward toward Top HUD!
	_floating_candies.append({
		"start_pos": start_p,
		"pop_pos": pop_p,
		"ctrl_pos": mid_ctrl,
		"target_pos": target_p,
		"pos": start_p,
		"age": 0.0,
		"pop_dur": 0.28,
		"max_age": 1.08,
		"color": candy_color,
		"rot": randf_range(-0.5, 0.5),
		"glint_phase": randf() * TAU,
	})

	# Floating bold "+12.3a" sale popup with elastic pop-in
	var lbl: Label = Label.new()
	lbl.text = amount_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(132.0, 30.0)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.label_settings = CandyDraw.make_label_settings(19, CandyDraw.STAR_YELLOW, CandyDraw.OUTLINE, 5)
	lbl.position = lp + Vector2(-66.0, -30.0)
	_effects_layer.add_child(lbl)
	_sale_popups.append({
		"label": lbl,
		"pos": lbl.position,
		"vel": Vector2(randf_range(-10.0, 10.0), -58.0),
		"age": 0.0,
		"max_age": 1.12,
	})


func spawn_coin_shower(world_pos: Vector2, count: int = 18) -> void:
	# PotOfGoldCoinShowerVFX: rich radial fountain of 14-20 tumbling gold coins,
	# spinning stars & glittering sparkles with realistic gravity!
	var lp: Vector2 = _effects_layer.to_local(world_pos)
	var total: int = maxi(count, 14)
	var star_cols: Array = [CandyDraw.STAR_YELLOW, CandyDraw.PINK_SOFT, CandyDraw.LAVENDER, Color("#A8E6CF")]
	for i in range(total):
		var spread_t: float = float(i) / float(maxi(total - 1, 1))
		# Full lively radial fountain biased upward (-170 deg .. -10 deg) with jitter
		var ang: float = lerpf(-PI * 0.94, -PI * 0.06, spread_t) + randf_range(-0.18, 0.18)
		var spd: float = randf_range(140.0, 290.0)
		var kind: String = "coin" if (i % 3 != 2) else ("star" if (i % 2 == 0) else "sparkle")
		var col: Color = CandyDraw.STAR_GOLD if kind == "coin" else (star_cols[i % star_cols.size()] as Color)
		_confetti_sparks.append({
			"pos": lp + Vector2(randf_range(-10.0, 10.0), randf_range(-6.0, 6.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"age": 0.0,
			"max_age": randf_range(0.95, 1.48),
			"size": randf_range(7.5, 11.5),
			"color": col,
			"kind": kind,
			"spin": randf() * TAU,
			"spin_vel": randf_range(7.0, 14.0) * (-1.0 if (i % 2 == 0) else 1.0),
		})


func _ease_out_back(t: float) -> float:
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	var x: float = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + c3 * x * x * x + c1 * x * x


func _update_effects(delta: float) -> void:
	var i: int = _floating_candies.size() - 1
	while i >= 0:
		var fc: Dictionary = _floating_candies[i] as Dictionary
		fc["age"] = float(fc["age"]) + delta
		var age: float = float(fc["age"])
		var pop_dur: float = float(fc["pop_dur"])
		var max_age: float = float(fc["max_age"])
		var start_p: Vector2 = fc["start_pos"] as Vector2
		var pop_p: Vector2 = fc["pop_pos"] as Vector2
		var ctrl_p: Vector2 = fc["ctrl_pos"] as Vector2
		var target_p: Vector2 = fc["target_pos"] as Vector2

		if age < pop_dur:
			var pt: float = clampf(age / pop_dur, 0.0, 1.0)
			fc["pos"] = start_p.lerp(pop_p, _ease_out_back(pt))
		else:
			var ft: float = clampf((age - pop_dur) / maxf(max_age - pop_dur, 0.01), 0.0, 1.0)
			# Smooth ease-in-out cubic along quadratic Bezier arc to Top HUD!
			var ease_ft: float = ft * ft * (3.0 - 2.0 * ft)
			var u: float = 1.0 - ease_ft
			fc["pos"] = u * u * pop_p + 2.0 * u * ease_ft * ctrl_p + ease_ft * ease_ft * target_p

		fc["rot"] = float(fc["rot"]) + delta * 2.8
		if age >= max_age:
			_floating_candies.remove_at(i)
		i -= 1

	var s_i: int = _floating_sweetness.size() - 1
	while s_i >= 0:
		var sw: Dictionary = _floating_sweetness[s_i] as Dictionary
		sw["age"] = float(sw["age"]) + delta
		var age: float = float(sw["age"])
		if age >= 0.0:
			var pop_dur: float = float(sw["pop_dur"])
			var max_age: float = float(sw["max_age"])
			var start_p: Vector2 = sw["start_pos"] as Vector2
			var pop_p: Vector2 = sw["pop_pos"] as Vector2
			var ctrl_p: Vector2 = sw["ctrl_pos"] as Vector2
			var target_p: Vector2 = sw["target_pos"] as Vector2
			if age < pop_dur:
				var pt: float = clampf(age / pop_dur, 0.0, 1.0)
				sw["pos"] = start_p.lerp(pop_p, _ease_out_back(pt))
			else:
				var ft: float = clampf((age - pop_dur) / maxf(max_age - pop_dur, 0.01), 0.0, 1.0)
				var ease_ft: float = ft * ft * (3.0 - 2.0 * ft)
				var u: float = 1.0 - ease_ft
				sw["pos"] = u * u * pop_p + 2.0 * u * ease_ft * ctrl_p + ease_ft * ease_ft * target_p
			if age >= max_age:
				_floating_sweetness.remove_at(s_i)
		s_i -= 1

	var j: int = _sale_popups.size() - 1
	while j >= 0:
		var sp: Dictionary = _sale_popups[j] as Dictionary
		sp["age"] = float(sp["age"]) + delta
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * delta
		sp["vel"] = (sp["vel"] as Vector2) * (1.0 - delta * 1.8)
		var t: float = float(sp["age"]) / float(sp["max_age"])
		var lbl: Label = sp["label"] as Label
		if is_instance_valid(lbl):
			lbl.position = sp["pos"] as Vector2
			lbl.modulate.a = clampf(1.0 - maxf(0.0, (t - 0.55) / 0.45), 0.0, 1.0)
			var pop_s: float = 1.0 + sin(minf(t * 4.5, 1.0) * PI) * 0.22
			lbl.scale = Vector2(pop_s, pop_s)
		if t >= 1.0:
			if is_instance_valid(lbl):
				lbl.queue_free()
			_sale_popups.remove_at(j)
		j -= 1

	var k: int = _confetti_sparks.size() - 1
	while k >= 0:
		var cs: Dictionary = _confetti_sparks[k] as Dictionary
		cs["age"] = float(cs["age"]) + delta
		cs["pos"] = (cs["pos"] as Vector2) + (cs["vel"] as Vector2) * delta
		var cv: Vector2 = cs["vel"] as Vector2
		cv.x *= exp(-0.85 * delta)
		cv.y += 460.0 * delta
		cs["vel"] = cv
		cs["spin"] = float(cs["spin"]) + float(cs["spin_vel"]) * delta
		if float(cs["age"]) >= float(cs["max_age"]):
			_confetti_sparks.remove_at(k)
		k -= 1


func _draw_effects_layer() -> void:
	# 1) Bouncy ProductParticle candies with TRANS_BACK squash-stretch & 4-point star glint!
	for fc_v in _floating_candies:
		var fc: Dictionary = fc_v as Dictionary
		var age: float = float(fc["age"])
		var pop_dur: float = float(fc["pop_dur"])
		var max_age: float = float(fc["max_age"])
		var pos: Vector2 = fc["pos"] as Vector2
		var col: Color = fc["color"] as Color
		var a: float = 1.0
		var sx: float = 1.0
		var sy: float = 1.0

		if age < pop_dur:
			var pt: float = clampf(age / pop_dur, 0.0, 1.0)
			var back_s: float = _ease_out_back(pt)
			# Squash-and-stretch impulse as it pops out of the station
			var wave: float = sin(pt * PI * 2.0) * (1.0 - pt) * 0.24
			sx = maxf(0.15, back_s * (1.0 + wave))
			sy = maxf(0.15, back_s * (1.0 - wave))
		else:
			var ft: float = clampf((age - pop_dur) / maxf(max_age - pop_dur, 0.01), 0.0, 1.0)
			a = clampf(1.0 - maxf(0.0, (ft - 0.72) / 0.28), 0.0, 1.0)
			var shrink: float = lerpf(1.04, 0.68, ft)
			sx = shrink
			sy = shrink

		col.a = a
		_effects_layer.draw_set_transform(pos, 0.0, Vector2(sx, sy))
		CandyDraw.draw_wrapped_candy(_effects_layer, Vector2.ZERO, 11.5, col, Color(1.0, 1.0, 1.0, a), float(fc["rot"]), true)
		# Tiny 4-point star sparkle glint dancing on upper-right corner!
		var glint_s: float = (5.0 + 3.2 * sin(_time * 14.0 + float(fc["glint_phase"]))) * a
		CandyDraw.draw_sparkle(_effects_layer, Vector2(11.0, -11.0), glint_s, Color(1.0, 0.98, 0.78, a))
		_effects_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 1b) Floating Pink Sweetness (♡) Orbs arcing smoothly toward Top HUD!
	for sw_v in _floating_sweetness:
		var sw: Dictionary = sw_v as Dictionary
		var age: float = float(sw["age"])
		if age < 0.0:
			continue
		var pop_dur: float = float(sw["pop_dur"])
		var max_age: float = float(sw["max_age"])
		var pos: Vector2 = sw["pos"] as Vector2
		var sz: float = float(sw["size"])
		var a: float = 1.0
		var sc: float = 1.0
		if age < pop_dur:
			sc = maxf(0.15, _ease_out_back(clampf(age / pop_dur, 0.0, 1.0)))
		else:
			var ft: float = clampf((age - pop_dur) / maxf(max_age - pop_dur, 0.01), 0.0, 1.0)
			a = clampf(1.0 - maxf(0.0, (ft - 0.74) / 0.26), 0.0, 1.0)
			sc = lerpf(1.05, 0.72, ft)
		_effects_layer.draw_circle(pos, sz * 0.95 * sc, Color(1.0, 0.76, 0.88, a * 0.36))
		var hcol: Color = Color(CandyDraw.PINK_DEEP.r, CandyDraw.PINK_DEEP.g, CandyDraw.PINK_DEEP.b, a)
		var ocol: Color = Color(CandyDraw.OUTLINE.r, CandyDraw.OUTLINE.g, CandyDraw.OUTLINE.b, a * 0.9)
		CandyDraw.draw_heart(_effects_layer, pos, sz * sc, hcol, ocol, 1.8)
		var gs: float = (4.5 + 2.5 * sin(_time * 13.0 + float(sw["glint_phase"]))) * a
		CandyDraw.draw_sparkle(_effects_layer, pos + Vector2(8.0, -8.0), gs, Color(1.0, 0.96, 0.86, a))

	# 2) PotOfGoldCoinShowerVFX tumbling coins, spinning stars & glints!
	for cs_v in _confetti_sparks:
		var cs: Dictionary = cs_v as Dictionary
		var t: float = float(cs["age"]) / float(cs["max_age"])
		var a: float = clampf(1.0 - maxf(0.0, (t - 0.58) / 0.42), 0.0, 1.0)
		var pos: Vector2 = cs["pos"] as Vector2
		var sz: float = float(cs["size"])
		var spin: float = float(cs["spin"])
		var col: Color = cs["color"] as Color
		col.a = a
		var oc: Color = CandyDraw.OUTLINE
		oc.a = a * 0.85
		var kind: String = str(cs["kind"])

		if kind == "star":
			CandyDraw.draw_star(_effects_layer, pos, sz, sz * 0.48, col, oc, 1.6, spin * 0.5)
		elif kind == "sparkle":
			CandyDraw.draw_sparkle(_effects_layer, pos, sz * 0.95, Color(1.0, 0.97, 0.76, a))
		else:
			# 3D-like tumbling gold coin (squashes horizontally with cos(spin) + inner shine!)
			var flip_w: float = maxf(0.22, absf(cos(spin)))
			var coin_r: float = sz * 0.78
			CandyDraw.draw_ellipse_outlined(_effects_layer, pos, Vector2(coin_r * flip_w, coin_r), col, oc, 1.8, 0.0, 16)
			if flip_w > 0.35:
				var rim_col: Color = Color(1.0, 0.96, 0.74, a * 0.85)
				var inner_pts: PackedVector2Array = CandyDraw.make_ellipse_points(pos, Vector2(coin_r * flip_w * 0.58, coin_r * 0.58), 12)
				_effects_layer.draw_colored_polygon(inner_pts, rim_col)


# ==============================================================================
# 4-Season & Weather Procedural Particle Layer
# ==============================================================================
func _init_weather_particles() -> void:
	_weather_particles.clear()
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 10.0:
		vp = Vector2(720.0, 1280.0)
	for _i in range(34):
		_weather_particles.append({
			"pos": Vector2(randf_range(0.0, vp.x), randf_range(0.0, vp.y)),
			"vel": Vector2(randf_range(-18.0, 24.0), randf_range(22.0, 58.0)),
			"phase": randf() * TAU,
			"size": randf_range(5.5, 10.5),
			"rot": randf() * TAU,
			"rot_vel": randf_range(-1.8, 1.8),
			"tint": randf(),
		})


func _update_weather_particles(delta: float, vp: Vector2) -> void:
	var wind_x: float = 110.0 if weather_id == "windy" else (48.0 if weather_id == "rainy" else 14.0)
	for p_v in _weather_particles:
		var p: Dictionary = p_v as Dictionary
		var pos: Vector2 = p["pos"] as Vector2
		var phase: float = float(p["phase"])
		if weather_id == "rainy":
			pos.x += (-65.0) * delta
			pos.y += (390.0 + float(p["size"]) * 18.0) * delta
		elif season_id == "summer" and weather_id != "snowy":
			pos.x += (sin(_time * 1.3 + phase) * 32.0 + (wind_x - 14.0) * 0.5) * delta
			pos.y += cos(_time * 1.1 + phase * 1.3) * 22.0 * delta
		else:
			var fall_spd: float = 42.0 if (season_id == "winter" or weather_id == "snowy") else 34.0
			pos.x += (sin(_time * 1.6 + phase) * 28.0 + wind_x) * delta
			pos.y += (fall_spd + float(p["size"]) * 2.5) * delta
		p["rot"] = float(p["rot"]) + float(p["rot_vel"]) * delta

		if pos.y > vp.y + 24.0:
			pos.y = -20.0
			pos.x = randf_range(0.0, vp.x)
		elif pos.y < -30.0:
			pos.y = vp.y + 18.0
		if pos.x > vp.x + 30.0:
			pos.x = -24.0
		elif pos.x < -30.0:
			pos.x = vp.x + 24.0
		p["pos"] = pos


func _draw_weather_particles() -> void:
	var vp: Vector2 = get_viewport_rect().size
	if weather_id == "rainy":
		for p_v in _weather_particles:
			var p: Dictionary = p_v as Dictionary
			var pos: Vector2 = p["pos"] as Vector2
			_weather_layer.draw_line(pos, pos + Vector2(-7.0, 22.0), Color(0.84, 0.93, 1.0, 0.58), 2.2, true)
		return

	if weather_id == "windy":
		for w_i in range(4):
			var wy: float = 160.0 + float(w_i) * 260.0
			var wx: float = fmod(_time * 210.0 + float(w_i) * 230.0, vp.x + 220.0) - 110.0
			var pts: PackedVector2Array = PackedVector2Array()
			for s in range(10):
				var t: float = float(s) / 9.0
				pts.append(Vector2(wx + t * 115.0, wy + sin(t * TAU + float(w_i)) * 12.0))
			_weather_layer.draw_polyline(pts, Color(1.0, 0.99, 0.94, 0.45), 2.6, true)

	var draw_snow: bool = (season_id == "winter" or weather_id == "snowy")
	for p_v in _weather_particles:
		var p: Dictionary = p_v as Dictionary
		var pos: Vector2 = p["pos"] as Vector2
		var sz: float = float(p["size"])
		var rot: float = float(p["rot"])
		var tint_f: float = float(p["tint"])

		if draw_snow:
			var col: Color = Color(1.0, 1.0, 1.0, 0.85)
			_weather_layer.draw_circle(pos, sz * 0.42, col)
			if sz > 7.5:
				for sp in range(3):
					var a: float = rot + float(sp) * (PI / 3.0)
					var d: Vector2 = Vector2(cos(a), sin(a)) * (sz * 0.72)
					_weather_layer.draw_line(pos - d, pos + d, Color(1.0, 1.0, 1.0, 0.75), 1.6, true)
		elif season_id == "spring":
			var col: Color = CandyDraw.PINK_SOFT.lerp(Color("#FFE7F0"), tint_f)
			col.a = 0.88
			var pts: PackedVector2Array = CandyDraw.make_ellipse_points(pos, Vector2(sz * 0.68, sz * 0.42), 10, rot)
			_weather_layer.draw_colored_polygon(pts, col)
		elif season_id == "summer":
			if is_night or lamp_glow_intensity > 0.35:
				var glow: float = 0.45 + 0.55 * sin(_time * 4.5 + float(p["phase"]))
				TowerFloorView.draw_radial_light_pool(_weather_layer, pos, sz * 1.8, Color(0.98, 1.0, 0.58, 1.0), 0.32 * glow, 5)
				_weather_layer.draw_circle(pos, sz * 0.36, Color(1.0, 0.98, 0.76, 0.95 * glow))
			else:
				var flap: float = 0.45 + 0.55 * absf(sin(_time * 9.0 + float(p["phase"])))
				var bcol: Color = CandyDraw.STAR_YELLOW if tint_f < 0.5 else CandyDraw.LAVENDER
				bcol.a = 0.86
				var wl: PackedVector2Array = CandyDraw.make_ellipse_points(pos + Vector2(-sz * 0.42 * flap, 0.0), Vector2(sz * 0.46 * flap, sz * 0.36), 8, -0.3)
				var wr: PackedVector2Array = CandyDraw.make_ellipse_points(pos + Vector2(sz * 0.42 * flap, 0.0), Vector2(sz * 0.46 * flap, sz * 0.36), 8, 0.3)
				_weather_layer.draw_colored_polygon(wl, bcol)
				_weather_layer.draw_colored_polygon(wr, bcol)
		else:
			var col: Color = Color("#EB8B52").lerp(Color("#D85B4E"), tint_f)
			col.a = 0.88
			var pts: PackedVector2Array = CandyDraw.make_ellipse_points(pos, Vector2(sz * 0.72, sz * 0.46), 8, rot)
			_weather_layer.draw_colored_polygon(pts, col)
			_weather_layer.draw_line(pos, pos + Vector2(cos(rot), sin(rot)) * (sz * 0.9), CandyDraw.OUTLINE, 1.3, true)


# ==============================================================================
# Signal Handlers & Interactive Actions
# ==============================================================================
func _on_station_built(_uid: String, _station_id: String, floor_idx: int) -> void:
	rebuild_tower()
	focus_floor(floor_idx)
	var fv: TowerFloorView = _floor_views.get(floor_idx, null) as TowerFloorView
	if fv != null and is_instance_valid(fv):
		spawn_coin_shower(fv.to_global(Vector2(TOWER_WIDTH * 0.5, 195.0)), 14)


func _on_station_upgraded(station_uid: String, _new_level: int) -> void:
	if _active_popover_kind == "station" and _active_popover_target == station_uid and _popover_backdrop.visible:
		_open_station_popover(station_uid)


func _on_bunny_spawned(_bunny_uid: String) -> void:
	rebuild_tower()


func _on_floor_unlocked(floor_idx: int) -> void:
	CandyDraw.play_sfx("floor_unlock")
	rebuild_tower()
	focus_floor(floor_idx)
	var fv: TowerFloorView = _floor_views.get(floor_idx, null) as TowerFloorView
	if fv != null and is_instance_valid(fv):
		spawn_coin_shower(fv.to_global(Vector2(TOWER_WIDTH * 0.5, 180.0)), 20)


func _on_candy_produced(station_uid: String, candy_id: String, amount: Variant, world_pos: Vector2) -> void:
	var spawn_pos: Vector2 = world_pos
	var candy_col: Color = CandyDraw.PINK_SOFT
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	if dr != null and dr.has_method("get_candy_def") and not candy_id.is_empty():
		var cdef: Variant = dr.call("get_candy_def", candy_id)
		if cdef is Dictionary:
			candy_col = CandyDraw.parse_hex((cdef as Dictionary).get("color_hex", ""), candy_col)

	var found_station: StationNode = null
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if is_instance_valid(fv):
			var sn: StationNode = fv.get_station_node(station_uid)
			if sn != null:
				found_station = sn
				spawn_pos = sn.get_candy_spawn_global_pos()
				sn.play_produce_pop(candy_col)
				var buid: String = str(sn.station_data.get("bunny_uid", ""))
				if not buid.is_empty():
					var ba: BunnyActor = fv.get_bunny_actor(buid)
					if ba != null:
						ba.play_work_burst()
				break

	if found_station == null and spawn_pos == Vector2.ZERO:
		spawn_pos = _tower_content.to_global(Vector2(TOWER_WIDTH * 0.5, -180.0))

	spawn_candy_sale_effect(spawn_pos, "+%s" % CandyDraw.format_amount(amount), candy_col)


func _on_event_spawned(event_instance: Dictionary) -> void:
	_spawn_event_visual(event_instance)


func _on_event_claimed(event_id: String, _rewards: Array) -> void:
	for uid_v in _event_nodes.keys():
		var uid: String = str(uid_v)
		var ev: TimedEventNode = _event_nodes[uid_v] as TimedEventNode
		if is_instance_valid(ev) and (ev.event_id == event_id or ev.event_uid == event_id):
			if ev.event_id != "cloud_balloon_bunny":
				spawn_coin_shower(ev.global_position, 18)
				_event_burst_spawned = true
				ev.queue_free()
			_event_nodes.erase(uid)
			break
	sync_active_events()


func _on_event_expired(event_uid: String) -> void:
	if _event_nodes.has(event_uid):
		var ev: Node = _event_nodes[event_uid] as Node
		if is_instance_valid(ev):
			ev.queue_free()
		_event_nodes.erase(event_uid)
	if _active_popover_kind == "event" and _active_popover_target == event_uid:
		close_popover()


func _on_event_instant_claimed(_event_uid: String, rewards: Array, world_pos: Vector2) -> void:
	spawn_coin_shower(world_pos, 22)
	var txt: String = "云朵礼物!"
	if not rewards.is_empty() and rewards[0] is Dictionary:
		txt = "+%s" % CandyDraw.format_amount((rewards[0] as Dictionary).get("amount", ""))
	spawn_candy_sale_effect(world_pos, txt, CandyDraw.STAR_GOLD)


func _on_event_balloon_shaken(_event_uid: String, tap_num: int, max_taps: int, world_pos: Vector2) -> void:
	spawn_coin_shower(world_pos, 10 + tap_num * 2)
	spawn_candy_sale_effect(world_pos, "叮当! %d/%d" % [tap_num, max_taps], CandyDraw.STAR_YELLOW)


func _on_rest_station_built(_rest_uid: String, _rest_id: String, floor_idx: int) -> void:
	if floor_idx <= 1:
		sync_garden_rest_stations()
		spawn_coin_shower(_garden_layer.to_global(Vector2(240.0, 140.0)), 16)
	else:
		var fv: TowerFloorView = _floor_views.get(floor_idx, null) as TowerFloorView
		if fv != null and is_instance_valid(fv):
			fv.sync_rest_stations()
			spawn_coin_shower(fv.to_global(Vector2(TOWER_WIDTH * 0.5, 160.0)), 16)
		focus_floor(floor_idx)


func _on_rest_station_upgraded(rest_uid: String, _new_level: int) -> void:
	if _active_popover_kind == "rest" and _active_popover_target == rest_uid and _popover_backdrop.visible:
		_open_rest_popover(rest_uid)


func _on_sweetness_produced(rest_uid: String, amount: Variant, world_pos: Vector2) -> void:
	var spawn_pos: Vector2 = world_pos
	var found: RestStationNode = _find_rest_node(rest_uid)
	if found != null:
		spawn_pos = found.get_sweetness_spawn_global_pos()
	elif spawn_pos == Vector2.ZERO:
		spawn_pos = _garden_layer.to_global(Vector2(158.0, 96.0))
	spawn_sweetness_arc_effect(spawn_pos, "+%s ♡" % CandyDraw.format_amount(amount))


func _on_candy_sold_from_tray(_candy_id: String, _gold_earned: Variant, _is_critical: bool, _manual: bool, _slot_index: int) -> void:
	if _is_choco_mole_unlocked():
		_mole_pop_anim = 1.0


func _on_quick_upgrade_performed(kind: String, uid: String, _new_level: int) -> void:
	if kind == "station":
		for fv_v in _floor_views.values():
			var fv: TowerFloorView = fv_v as TowerFloorView
			if is_instance_valid(fv):
				var sn: StationNode = fv.get_station_node(uid)
				if sn != null:
					spawn_coin_shower(sn.get_candy_spawn_global_pos(), 16)
					break
	elif kind == "rest":
		var rn: RestStationNode = _find_rest_node(uid)
		if rn != null:
			if _garden_rest_nodes.has(uid):
				rn.play_upgrade_celebration(false)
			spawn_coin_shower(rn.get_sweetness_spawn_global_pos(), 16)


func _find_rest_node(rest_uid: String) -> RestStationNode:
	if _garden_rest_nodes.has(rest_uid) and is_instance_valid(_garden_rest_nodes[rest_uid]):
		return _garden_rest_nodes[rest_uid] as RestStationNode
	for fv_v in _floor_views.values():
		var fv: TowerFloorView = fv_v as TowerFloorView
		if is_instance_valid(fv):
			var rn: RestStationNode = fv.get_rest_node(rest_uid)
			if rn != null:
				return rn
	return null


func _on_rest_station_selected(rest_uid: String, _rest_node: RestStationNode) -> void:
	rest_popover_opened.emit(rest_uid)
	_open_rest_popover(rest_uid)


func _on_choco_mole_tapped() -> void:
	_mole_pop_anim = 1.0
	CandyDraw.play_sfx("bunny_squeak")
	spawn_coin_shower(_garden_layer.to_global(CHOCO_MOLE_POS + Vector2(0.0, -28.0)), 14)
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "可可鼹鼠正在把糖果 100% 自动售出中 ♡")


func _on_ambient_rain_frog_tapped() -> void:
	_rain_frog_hop = 1.0
	CandyDraw.play_sfx("fairy_chime")
	spawn_sweetness_arc_effect(_garden_layer.to_global(RAIN_FROG_STEPSTONE_POS + Vector2(0.0, -24.0)), "雨露甜心 ♡")
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if _rain_frog_spawn_cd <= 0.0 and gm != null and gm.has_method("spawn_event_now"):
		_rain_frog_spawn_cd = 45.0
		gm.call("spawn_event_now", "rain_dew_frog")
	else:
		var sb: Node = CandyDraw.get_singleton("SignalBus")
		if sb != null and sb.has_signal("toast_message"):
			sb.emit_signal("toast_message", "雨天糖露青蛙在青石板上快乐地打伞唱歌 ♪")


func _on_time_weather_changed(hour: float, night: bool, season: String, weather: String) -> void:
	game_hour = fposmod(hour, 24.0)
	is_night = night
	season_id = season
	weather_id = weather
	_sync_time_weather_state()


func _on_photo_taken(_photo_meta: Dictionary) -> void:
	_clear_all_camera_bubbles()


func _on_game_loaded() -> void:
	rebuild_tower()
	sync_active_events()
	_reset_initial_camera()


func _on_empty_slot_clicked(floor_idx: int, slot_idx: int) -> void:
	empty_slot_selected.emit(floor_idx, slot_idx)
	_open_build_slot_popover(floor_idx, slot_idx)


func _on_station_selected(station_uid: String, _station_node: StationNode) -> void:
	station_popover_opened.emit(station_uid)
	_open_station_popover(station_uid)


func _on_bunny_selected(bunny_uid: String, _bunny_actor: BunnyActor) -> void:
	var sb: Node = CandyDraw.get_singleton("SignalBus")
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var bname: String = "小兔兔"
	if gm != null and gm.get("bunnies") is Dictionary:
		var bmap: Dictionary = gm.get("bunnies") as Dictionary
		if bmap.has(bunny_uid) and bmap[bunny_uid] is Dictionary:
			bname = str((bmap[bunny_uid] as Dictionary).get("name", bname))
	if sb != null and sb.has_signal("toast_message"):
		sb.emit_signal("toast_message", "✦ %s 正在开心地制作糖果～ 点点它还有惊喜互动哦 ♡" % bname)


func _try_unlock_next_floor() -> void:
	_cap_bounce = 1.0
	CandyDraw.play_sfx("ui_pop")
	var gm: Node = CandyDraw.get_singleton("GameManager")
	if gm != null and gm.has_method("unlock_next_floor"):
		var ok: bool = bool(gm.call("unlock_next_floor"))
		if not ok:
			var sb: Node = CandyDraw.get_singleton("SignalBus")
			if sb != null and sb.has_signal("toast_message"):
				sb.emit_signal("toast_message", "金币还不够解锁新楼层哦，继续熬糖积攒吧！")


func _on_piggy_bank_tapped() -> void:
	_piggy_wiggle = 1.0
	CandyDraw.play_sfx("coin_clink")
	spawn_coin_shower(_garden_layer.to_global(PIGGY_CENTER + Vector2(0.0, -24.0)), 16)
	piggy_bank_clicked.emit()
	_open_piggy_bank_popover()


# ==============================================================================
# Die-Cut Sticker Quick Popovers (Station Upgrade, Empty Build, Event Claim, Piggy)
# ==============================================================================
func close_popover() -> void:
	if _popover_backdrop != null:
		_popover_backdrop.visible = false
	_active_popover_kind = ""
	_active_popover_target = ""


func _on_popover_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if not _popover_panel.get_global_rect().has_point((event as InputEventMouseButton).global_position):
			close_popover()


func _reset_popover(title_text: String) -> void:
	for child in _popover_vbox.get_children():
		child.queue_free()

	var header: HBoxContainer = HBoxContainer.new()
	var title: Label = Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.label_settings = CandyDraw.make_label_settings(20, CandyDraw.CREAM, CandyDraw.OUTLINE, 5)
	header.add_child(title)

	var close_btn: Button = _make_sticker_button("✕", CandyDraw.PINK_SOFT, Vector2(40.0, 36.0))
	close_btn.pressed.connect(close_popover)
	header.add_child(close_btn)
	_popover_vbox.add_child(header)
	_popover_backdrop.visible = true


func _make_sticker_button(text: String, fill: Color, min_sz: Vector2 = Vector2(120.0, 44.0)) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = min_sz
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", CandyDraw.OUTLINE_DARK)
	btn.add_theme_color_override("font_hover_color", CandyDraw.OUTLINE_DARK)
	btn.add_theme_color_override("font_pressed_color", CandyDraw.OUTLINE_DARK)
	var sb_norm: StyleBoxFlat = CandyDraw.make_sticker_stylebox(fill, 14, 3, CandyDraw.OUTLINE)
	var sb_hov: StyleBoxFlat = CandyDraw.make_sticker_stylebox(fill.lightened(0.08), 14, 3, CandyDraw.OUTLINE)
	var sb_prs: StyleBoxFlat = CandyDraw.make_sticker_stylebox(fill.darkened(0.08), 14, 3, CandyDraw.OUTLINE)
	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_prs)
	btn.add_theme_stylebox_override("focus", sb_norm)
	return btn


func _add_popover_body_label(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", CandyDraw.OUTLINE_DARK)
	lbl.add_theme_font_size_override("font_size", 15)
	_popover_vbox.add_child(lbl)


func _open_station_popover(station_uid: String) -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var eco: Node = CandyDraw.get_singleton("EconomyManager")
	if gm == null or not (gm.get("stations") is Dictionary):
		return
	var st_map: Dictionary = gm.get("stations") as Dictionary
	if not st_map.has(station_uid):
		return
	var st: Dictionary = st_map[station_uid] as Dictionary
	var sid: String = str(st.get("station_id", ""))
	var lv: int = int(st.get("level", 1))
	var buid: String = str(st.get("bunny_uid", ""))
	var sdef: Dictionary = {}
	if dr != null and dr.has_method("get_station_def"):
		var fetched: Variant = dr.call("get_station_def", sid)
		if fetched is Dictionary:
			sdef = fetched as Dictionary
	var sname: String = str(sdef.get("name", sid))
	var tier: int = 3 if lv >= 100 else (2 if lv >= 25 else 1)

	_active_popover_kind = "station"
	_active_popover_target = station_uid
	_reset_popover("★ %s · Lv.%d" % [sname, lv])

	var out_str: String = "--"
	var cost_str: String = "--"
	if eco != null:
		if eco.has_method("get_station_output"):
			out_str = CandyDraw.format_amount(eco.call("get_station_output", st))
		if eco.has_method("get_station_upgrade_cost"):
			var mult_v: Variant = eco.get("buy_multiplier")
			var mult: int = int(mult_v) if mult_v != null else 1
			var count: int = maxi(1, mult)
			if mult <= 0 and eco.has_method("get_max_affordable_upgrades"):
				count = maxi(1, int(eco.call("get_max_affordable_upgrades", st)))
			cost_str = CandyDraw.format_amount(eco.call("get_station_upgrade_cost", st, count))

	_add_popover_body_label("当前外观阶数：第 %d 阶（25级蝴蝶结灯串 / 100级皇冠光环）\n单次产出：%s 金币" % [tier, out_str])

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var up_btn: Button = _make_sticker_button("↑ 升级 (%s)" % cost_str, CandyDraw.STAR_YELLOW, Vector2(180.0, 46.0))
	up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up_btn.pressed.connect(func() -> void:
		if gm.has_method("upgrade_station"):
			var ok: bool = bool(gm.call("upgrade_station", station_uid))
			if ok:
				_open_station_popover(station_uid)
			else:
				CandyDraw.play_sfx("ui_error")
	)
	row.add_child(up_btn)

	if not buid.is_empty():
		var room_btn: Button = _make_sticker_button("♡ 兔兔小屋", CandyDraw.MINT_LIGHT, Vector2(124.0, 46.0))
		room_btn.pressed.connect(func() -> void:
			close_popover()
			var sb: Node = CandyDraw.get_singleton("SignalBus")
			if sb != null and sb.has_signal("open_room_requested"):
				sb.emit_signal("open_room_requested", buid)
		)
		row.add_child(room_btn)
	_popover_vbox.add_child(row)


func _open_rest_popover(rest_uid: String) -> void:
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var eco: Node = CandyDraw.get_singleton("EconomyManager")
	if gm == null or not (gm.get("rest_stations") is Dictionary):
		return
	var rmap: Dictionary = gm.get("rest_stations") as Dictionary
	if not rmap.has(rest_uid):
		return
	var rest: Dictionary = rmap[rest_uid] as Dictionary
	var rid: String = str(rest.get("rest_id", ""))
	var lv: int = maxi(1, int(rest.get("level", 1)))
	var rdef: Dictionary = {}
	if dr != null and dr.has_method("get_rest_station_def"):
		var fetched: Variant = dr.call("get_rest_station_def", rid)
		if fetched is Dictionary:
			rdef = fetched as Dictionary
	var rname: String = str(rdef.get("name", rid))
	var rdesc: String = str(rdef.get("desc", "兔兔们来这里小憩就能收获满满甜蜜值！"))

	_active_popover_kind = "rest"
	_active_popover_target = rest_uid
	_reset_popover("♡ %s · Lv.%d" % [rname, lv])

	var out_str: String = "--"
	var cost_str: String = "--"
	if eco != null:
		if eco.has_method("get_rest_sweetness_output"):
			out_str = CandyDraw.format_amount(eco.call("get_rest_sweetness_output", rest))
		if eco.has_method("get_rest_upgrade_cost"):
			cost_str = CandyDraw.format_amount(eco.call("get_rest_upgrade_cost", rest, 1))

	var night_tip: String = "（夜1.5× 加成生效中 ✦）" if is_night else "（夜晚将享受 1.5× 甜蜜加成）"
	_add_popover_body_label("%s\n单次甜蜜产出：%s ♡ %s" % [rdesc, out_str, night_tip])

	var up_btn: Button = _make_sticker_button("↑ 升级休息区 (%s 金币)" % cost_str, CandyDraw.PINK_SOFT, Vector2(240.0, 46.0))
	up_btn.pressed.connect(func() -> void:
		if gm.has_method("upgrade_rest_station"):
			var ok: bool = bool(gm.call("upgrade_rest_station", rest_uid, 1))
			if ok:
				_open_rest_popover(rest_uid)
			else:
				CandyDraw.play_sfx("ui_error")
	)
	_popover_vbox.add_child(up_btn)


func _open_build_slot_popover(floor_idx: int, slot_idx: int) -> void:
	_active_popover_kind = "build"
	_active_popover_target = "%d_%d" % [floor_idx, slot_idx]
	_reset_popover("✦ 在 %dF 建造新糖果站" % maxi(1, floor_idx))

	var dr: Node = CandyDraw.get_singleton("DataRegistry")
	var gm: Node = CandyDraw.get_singleton("GameManager")
	var defs: Array = []
	if dr != null and dr.has_method("get_all_station_defs"):
		var fetched: Variant = dr.call("get_all_station_defs")
		if fetched is Array:
			defs = fetched as Array

	if defs.is_empty():
		_add_popover_body_label("暂无可建造的糖果站配方，请先检查数据表或打开底部建造栏。")
		return

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(332.0, 240.0)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	_popover_vbox.add_child(scroll)

	var shown: int = 0
	for item_v in defs:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		var sid: String = str(item.get("id", ""))
		var sname: String = str(item.get("name", sid))
		var cost_lbl: String = "免费"
		if gm != null and gm.has_method("get_station_build_cost"):
			cost_lbl = CandyDraw.format_amount(gm.call("get_station_build_cost", sid))
		else:
			var m: float = float(item.get("unlock_cost_mantissa", 1.0))
			var e: int = int(item.get("unlock_cost_exp", 1))
			cost_lbl = "%.1fe%d" % [m, e] if e >= 3 else str(int(round(m * pow(10.0, float(e)))))
		var btn: Button = _make_sticker_button("★ %s  ·  %s 金币" % [sname, cost_lbl], CandyDraw.CREAM_ALT, Vector2(310.0, 44.0))
		btn.pressed.connect(func() -> void:
			if gm != null and gm.has_method("build_station"):
				var built: Variant = gm.call("build_station", sid, floor_idx, slot_idx)
				if built is Dictionary and not (built as Dictionary).is_empty():
					CandyDraw.play_sfx("build_success")
					close_popover()
				else:
					CandyDraw.play_sfx("ui_error")
		)
		list.add_child(btn)
		shown += 1
		if shown >= 14:
			break


func _open_event_claim_popover(event_uid: String, data: Dictionary) -> void:
	_active_popover_kind = "event"
	_active_popover_target = event_uid
	var title: String = str(data.get("name", "糖果奇遇"))
	var desc: String = str(data.get("description", "一只可爱的魔法小精灵带来了甜蜜惊喜！"))
	var allow_ad: bool = bool(data.get("allow_ad_double", true))

	# Capture exact event position so our radial coin/star shower burst explodes right on the fairy!
	var burst_pos: Vector2 = _tower_content.to_global(Vector2(TOWER_WIDTH * 0.5, -FLOOR_HEIGHT + 80.0))
	if _event_nodes.has(event_uid) and is_instance_valid(_event_nodes[event_uid]):
		burst_pos = (_event_nodes[event_uid] as TimedEventNode).global_position

	_reset_popover("✦ %s 来访！" % title)
	_add_popover_body_label(desc)

	var gm: Node = CandyDraw.get_singleton("GameManager")
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var claim_btn: Button = _make_sticker_button("♡ 直接领取", CandyDraw.MINT_LIGHT, Vector2(130.0, 46.0))
	claim_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	claim_btn.pressed.connect(func() -> void:
		_event_burst_spawned = false
		if gm != null and gm.has_method("claim_timed_event"):
			gm.call("claim_timed_event", event_uid, false)
		if not _event_burst_spawned:
			spawn_coin_shower(burst_pos, 18)
		CandyDraw.play_sfx("reward_sparkle")
		close_popover()
	)
	row.add_child(claim_btn)

	if allow_ad:
		var ad_btn: Button = _make_sticker_button("★ 看广告翻倍 x2 (模拟)", CandyDraw.STAR_YELLOW, Vector2(180.0, 46.0))
		ad_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ad_btn.pressed.connect(func() -> void:
			_event_burst_spawned = false
			if gm != null and gm.has_method("claim_timed_event"):
				gm.call("claim_timed_event", event_uid, true)
			if not _event_burst_spawned:
				spawn_coin_shower(burst_pos, 20)
			CandyDraw.play_sfx("reward_sparkle")
			close_popover()
		)
		row.add_child(ad_btn)
	_popover_vbox.add_child(row)


func _open_piggy_bank_popover() -> void:
	_active_popover_kind = "piggy"
	_active_popover_target = "piggy_bank"
	_reset_popover("♡ 糖果储蓄罐（离线宝箱）")

	var cps_str: String = "0"
	var eco: Node = CandyDraw.get_singleton("EconomyManager")
	if eco != null and eco.has_method("get_total_cps"):
		cps_str = CandyDraw.format_amount(eco.call("get_total_cps"))

	_add_popover_body_label(
		"兔兔们会在你离线休息时把卖糖果赚到的金币自动存进这只粉色兔耳储蓄罐里！\n当前全塔产出速度：%s / 秒" % cps_str
	)

	var ok_btn: Button = _make_sticker_button("✦ 收下兔兔的心意", CandyDraw.PINK_SOFT, Vector2(220.0, 46.0))
	ok_btn.pressed.connect(func() -> void:
		CandyDraw.play_sfx("coin_clink")
		close_popover()
	)
	_popover_vbox.add_child(ok_btn)
