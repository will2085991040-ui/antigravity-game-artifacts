class_name StorybookAtmosphere
extends CanvasLayer
## Full-screen picture-book atmosphere CanvasLayer (layer 15, between World and HUD):
## - Cold-press watercolor paper grain + warm cocoa vignette + smooth dusk/night/season/weather grading
## - Completely non-blocking (mouse_filter = IGNORE)
## - Static shader material factory helpers for sprites, foliage sway, water caustics, lanterns, and UI cards.

const SHADER_PAPER_OVERLAY := "res://assets/shaders/storybook_paper_overlay.gdshader"
const SHADER_OUTLINE_GLOW := "res://assets/shaders/kawaii_sprite_outline_glow.gdshader"
const SHADER_BREEZE_SWAY := "res://assets/shaders/breeze_sway.gdshader"
const SHADER_WATER_CAUSTICS := "res://assets/shaders/water_caustics.gdshader"
const SHADER_LANTERN_BLOOM := "res://assets/shaders/warm_lantern_bloom.gdshader"
const SHADER_UI_CARD := "res://assets/shaders/ui_watercolor_card.gdshader"

const SEASON_TINTS := {
	"spring": Color(1.02, 0.985, 0.995, 1.0), # Subtle sakura petal warmth
	"summer": Color(0.985, 1.015, 0.995, 1.0), # Crisp minty sunlight
	"autumn": Color(1.03, 0.97, 0.915, 1.0), # Golden caramel maple glow
	"winter": Color(0.96, 0.985, 1.03, 1.0), # Soft powdered-sugar frost
}

static var _shader_cache: Dictionary = {}

@export var transition_speed: float = 3.2
@export_range(0.0, 0.25) var base_grain_strength: float = 0.048
@export_range(0.0, 0.6) var base_vignette_strength: float = 0.16

var _overlay_rect: ColorRect = null
var _overlay_mat: ShaderMaterial = null

var _cur_dusk: float = 0.0
var _cur_night: float = 0.0
var _cur_warm_glow: float = 0.0
var _cur_mist: float = 0.0
var _cur_season_tint: Color = Color.WHITE

var _target_dusk: float = 0.0
var _target_night: float = 0.0
var _target_warm_glow: float = 0.0
var _target_mist: float = 0.0
var _target_season_tint: Color = Color.WHITE


func _ready() -> void:
	layer = 15
	_ensure_overlay()
	_sync_initial_time_weather()

	var sb: Node = CandyDraw.get_singleton("SignalBus")
	if sb != null and sb.has_signal("time_weather_changed"):
		if not sb.is_connected("time_weather_changed", _on_time_weather_changed):
			sb.connect("time_weather_changed", _on_time_weather_changed)


func _ensure_overlay() -> void:
	_overlay_rect = get_node_or_null("PaperOverlay") as ColorRect
	if _overlay_rect == null:
		_overlay_rect = ColorRect.new()
		_overlay_rect.name = "PaperOverlay"
		add_child(_overlay_rect)

	_overlay_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_rect.offset_left = 0.0
	_overlay_rect.offset_top = 0.0
	_overlay_rect.offset_right = 0.0
	_overlay_rect.offset_bottom = 0.0
	_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_rect.color = Color.WHITE

	if _overlay_rect.material is ShaderMaterial:
		_overlay_mat = _overlay_rect.material as ShaderMaterial
		if _overlay_mat.shader == null:
			_overlay_mat.shader = _load_shader(SHADER_PAPER_OVERLAY)
	else:
		_overlay_mat = ShaderMaterial.new()
		_overlay_mat.shader = _load_shader(SHADER_PAPER_OVERLAY)
		_overlay_rect.material = _overlay_mat

	_overlay_mat.set_shader_parameter("grain_strength", base_grain_strength)
	_overlay_mat.set_shader_parameter("vignette_strength", base_vignette_strength)
	_push_uniforms()


func _sync_initial_time_weather() -> void:
	var twm: Node = CandyDraw.get_singleton("TimeWeatherManager")
	if twm != null:
		var h: float = float(twm.get("game_hour")) if twm.get("game_hour") != null else 9.5
		var night_flag: bool = bool(twm.call("is_night")) if twm.has_method("is_night") else (h >= 18.5 or h < 6.0)
		var season_id: String = str(twm.call("get_season_id")) if twm.has_method("get_season_id") else "spring"
		var weather_id: String = str(twm.get("weather")) if twm.get("weather") != null else "sunny"
		apply_time_weather(h, night_flag, season_id, weather_id, true)
	else:
		apply_time_weather(9.5, false, "spring", "sunny", true)


func _on_time_weather_changed(hour: float, is_night: bool, season: String, weather: String) -> void:
	apply_time_weather(hour, is_night, season, weather, false)


func apply_time_weather(
	hour: float,
	is_night: bool,
	season: String,
	weather: String,
	immediate: bool = false
) -> void:
	var h: float = fposmod(hour, 24.0)

	# Compute smooth golden-hour dusk/dawn warmth curve
	var dusk: float = 0.0
	if h >= 16.4 and h < 18.2:
		dusk = (h - 16.4) / 1.8
	elif h >= 18.2 and h < 20.0:
		dusk = 1.0 - (h - 18.2) / 1.8
	elif h >= 5.2 and h < 6.6:
		dusk = ((h - 5.2) / 1.4) * 0.65
	elif h >= 6.6 and h < 8.0:
		dusk = (1.0 - (h - 6.6) / 1.4) * 0.65
	_target_dusk = clampf(dusk, 0.0, 1.0)

	# Compute smooth twilight -> cozy starry night curve
	var night: float = 0.0
	if h >= 20.5 or h <= 4.8:
		night = 1.0
	elif h > 18.0 and h < 20.5:
		night = (h - 18.0) / 2.5
	elif h > 4.8 and h < 6.8:
		night = 1.0 - (h - 4.8) / 2.0
	elif is_night:
		night = maxf(night, 0.72)
	_target_night = clampf(night, 0.0, 1.0)

	# Subtle warm center candlelight lift during dusk, night, or cozy rainy/snowy weather
	var weather_l: String = weather.to_lower()
	_target_warm_glow = clampf(maxf(_target_night * 0.85, _target_dusk * 0.55), 0.0, 1.0)
	if weather_l == "rainy":
		_target_mist = 0.20
		_target_warm_glow = maxf(_target_warm_glow, 0.25)
	elif weather_l == "snowy":
		_target_mist = 0.16
		_target_warm_glow = maxf(_target_warm_glow, 0.22)
	else:
		_target_mist = 0.0

	var season_key: String = season.to_lower()
	_target_season_tint = SEASON_TINTS.get(season_key, Color.WHITE) as Color

	if immediate:
		_cur_dusk = _target_dusk
		_cur_night = _target_night
		_cur_warm_glow = _target_warm_glow
		_cur_mist = _target_mist
		_cur_season_tint = _target_season_tint
		_push_uniforms()


func _process(delta: float) -> void:
	if _overlay_mat == null:
		return
	var step: float = clampf(delta * transition_speed, 0.0, 1.0)
	var changed: bool = false

	if absf(_cur_dusk - _target_dusk) > 0.0005:
		_cur_dusk = lerpf(_cur_dusk, _target_dusk, step)
		changed = true
	if absf(_cur_night - _target_night) > 0.0005:
		_cur_night = lerpf(_cur_night, _target_night, step)
		changed = true
	if absf(_cur_warm_glow - _target_warm_glow) > 0.0005:
		_cur_warm_glow = lerpf(_cur_warm_glow, _target_warm_glow, step)
		changed = true
	if absf(_cur_mist - _target_mist) > 0.0005:
		_cur_mist = lerpf(_cur_mist, _target_mist, step)
		changed = true
	if not _cur_season_tint.is_equal_approx(_target_season_tint):
		_cur_season_tint = _cur_season_tint.lerp(_target_season_tint, step)
		changed = true

	if changed:
		_push_uniforms()


func _push_uniforms() -> void:
	if _overlay_mat == null:
		return
	_overlay_mat.set_shader_parameter("dusk_amount", _cur_dusk)
	_overlay_mat.set_shader_parameter("night_amount", _cur_night)
	_overlay_mat.set_shader_parameter("warm_glow_amount", _cur_warm_glow)
	_overlay_mat.set_shader_parameter("weather_mist", _cur_mist)
	_overlay_mat.set_shader_parameter("season_tint", _cur_season_tint)


func set_grain_strength(strength: float) -> void:
	base_grain_strength = clampf(strength, 0.0, 0.25)
	if _overlay_mat != null:
		_overlay_mat.set_shader_parameter("grain_strength", base_grain_strength)


func set_vignette_strength(strength: float) -> void:
	base_vignette_strength = clampf(strength, 0.0, 0.6)
	if _overlay_mat != null:
		_overlay_mat.set_shader_parameter("vignette_strength", base_vignette_strength)


func get_overlay_material() -> ShaderMaterial:
	return _overlay_mat


# ==============================================================================
# Static Shader Material Factory Helpers (Cached Shader Loads)
# ==============================================================================
static func _load_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		var cached: Variant = _shader_cache[path]
		if cached is Shader:
			return cached as Shader
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Shader:
		_shader_cache[path] = loaded
		return loaded as Shader
	return null


static func make_outline_material(
	outline_color: Color = Color("#6D4C3D"),
	outline_width: float = 1.8,
	rim_strength: float = 0.0,
	rim_color: Color = Color(1.0, 0.90, 0.58, 1.0),
	ambient_tint: Color = Color.WHITE,
	ink_wobble: float = 0.18
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _load_shader(SHADER_OUTLINE_GLOW)
	mat.set_shader_parameter("outline_color", outline_color)
	mat.set_shader_parameter("outline_width", clampf(outline_width, 0.0, 8.0))
	mat.set_shader_parameter("rim_strength", clampf(rim_strength, 0.0, 1.5))
	mat.set_shader_parameter("rim_color", rim_color)
	mat.set_shader_parameter("ambient_tint", ambient_tint)
	mat.set_shader_parameter("ink_wobble", clampf(ink_wobble, 0.0, 1.5))
	return mat


static func make_sway_material(
	sway_amplitude: float = 5.5,
	sway_speed: float = 1.85,
	gust_strength: float = 0.35,
	phase_offset: float = 0.0,
	bend_power: float = 1.85,
	anchor_bottom: float = 1.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _load_shader(SHADER_BREEZE_SWAY)
	mat.set_shader_parameter("sway_amplitude", clampf(sway_amplitude, 0.0, 32.0))
	mat.set_shader_parameter("sway_speed", clampf(sway_speed, 0.1, 8.0))
	mat.set_shader_parameter("gust_strength", clampf(gust_strength, 0.0, 1.5))
	mat.set_shader_parameter("phase_offset", fposmod(phase_offset, TAU))
	mat.set_shader_parameter("bend_power", clampf(bend_power, 1.0, 4.0))
	mat.set_shader_parameter("anchor_bottom", clampf(anchor_bottom, 0.0, 1.0))
	return mat


static func make_water_material(
	shallow_color: Color = Color(0.68, 0.90, 0.95, 0.90),
	deep_color: Color = Color(0.45, 0.75, 0.87, 0.95),
	flow_speed: float = 0.55,
	caustic_intensity: float = 0.34,
	caustic_scale: float = 8.5,
	texture_blend: float = 0.35
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _load_shader(SHADER_WATER_CAUSTICS)
	mat.set_shader_parameter("shallow_color", shallow_color)
	mat.set_shader_parameter("deep_color", deep_color)
	mat.set_shader_parameter("flow_speed", clampf(flow_speed, 0.05, 3.0))
	mat.set_shader_parameter("caustic_intensity", clampf(caustic_intensity, 0.0, 1.0))
	mat.set_shader_parameter("caustic_scale", clampf(caustic_scale, 2.0, 24.0))
	mat.set_shader_parameter("texture_blend", clampf(texture_blend, 0.0, 1.0))
	return mat


static func make_lantern_material(
	intensity: float = 1.0,
	core_color: Color = Color(1.0, 0.96, 0.80, 1.0),
	halo_color: Color = Color(1.0, 0.74, 0.38, 1.0),
	flicker_speed: float = 3.8,
	phase_offset: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _load_shader(SHADER_LANTERN_BLOOM)
	mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 2.5))
	mat.set_shader_parameter("core_color", core_color)
	mat.set_shader_parameter("halo_color", halo_color)
	mat.set_shader_parameter("flicker_speed", clampf(flicker_speed, 0.0, 12.0))
	mat.set_shader_parameter("phase_offset", fposmod(phase_offset, TAU))
	return mat


static func make_card_material(
	grain_strength: float = 0.036,
	wash_color: Color = Color(1.0, 0.975, 0.935, 1.0),
	border_tint_color: Color = Color(0.88, 0.74, 0.64, 1.0),
	border_tint_strength: float = 0.14
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _load_shader(SHADER_UI_CARD)
	mat.set_shader_parameter("grain_strength", clampf(grain_strength, 0.0, 0.18))
	mat.set_shader_parameter("wash_color", wash_color)
	mat.set_shader_parameter("border_tint_color", border_tint_color)
	mat.set_shader_parameter("border_tint_strength", clampf(border_tint_strength, 0.0, 0.35))
	return mat
