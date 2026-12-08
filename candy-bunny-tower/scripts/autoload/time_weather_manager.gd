extends Node
## Drives the 24-hour day/night cycle, 4 seasons, weather transitions, and warm cozy lighting.

const HOURS_PER_REAL_SECOND: float = 1.0 / 60.0 # 1 real minute = 1 game hour
const DAYS_PER_SEASON: int = 3
const SIGNAL_EMIT_INTERVAL: float = 0.25

const SEASON_IDS: Array = ["spring", "summer", "autumn", "winter"]
const SEASON_CNS: Array = ["春樱", "夏冰", "秋枫", "冬雪"]
const WEATHER_LIST: Array = ["sunny", "windy", "rainy", "snowy"]
const WEATHER_CN_MAP: Dictionary = {
	"sunny": "晴朗",
	"windy": "微风",
	"rainy": "细雨",
	"snowy": "初雪",
}
const DEMO_HOURS: Array = [9.5, 14.0, 18.0, 21.5, 6.0]

var game_hour: float = 9.5
var day_count: int = 1
var season_index: int = 0
var weather: String = "sunny"
var time_speed_multiplier: float = 1.0

var _weather_timer_hours: float = 3.5
var _emit_accum: float = 0.0
var _last_is_night: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_last_is_night = is_night()


func _process(delta: float) -> void:
	var delta_hours: float = delta * HOURS_PER_REAL_SECOND * maxf(0.0, time_speed_multiplier)
	if delta_hours <= 0.0:
		return

	game_hour += delta_hours
	var state_jumped: bool = false

	if game_hour >= 24.0:
		game_hour = fmod(game_hour, 24.0)
		day_count += 1
		if day_count > 1 and ((day_count - 1) % DAYS_PER_SEASON) == 0:
			season_index = (season_index + 1) % SEASON_IDS.size()
			_roll_weather_for_season()
		state_jumped = true

	_weather_timer_hours -= delta_hours
	if _weather_timer_hours <= 0.0:
		_weather_timer_hours = _rng.randf_range(3.0, 5.5)
		_roll_weather_for_season()
		state_jumped = true

	var cur_night: bool = is_night()
	if cur_night != _last_is_night:
		_last_is_night = cur_night
		state_jumped = true

	_emit_accum += delta
	if state_jumped or _emit_accum >= SIGNAL_EMIT_INTERVAL:
		_emit_accum = 0.0
		_emit_state()


func _emit_state() -> void:
	SignalBus.time_weather_changed.emit(game_hour, is_night(), get_season_id(), weather)


func _roll_weather_for_season() -> void:
	var r: float = _rng.randf()
	var s_idx: int = season_index % SEASON_IDS.size()
	match s_idx:
		0: # spring
			if r < 0.50:
				weather = "sunny"
			elif r < 0.80:
				weather = "windy"
			else:
				weather = "rainy"
		1: # summer
			if r < 0.60:
				weather = "sunny"
			elif r < 0.85:
				weather = "rainy"
			else:
				weather = "windy"
		2: # autumn
			if r < 0.40:
				weather = "sunny"
			elif r < 0.80:
				weather = "windy"
			else:
				weather = "rainy"
		_: # winter
			if r < 0.55:
				weather = "snowy"
			elif r < 0.80:
				weather = "sunny"
			else:
				weather = "windy"


func is_night() -> bool:
	return game_hour >= 18.5 or game_hour < 6.0


func get_season_id() -> String:
	return str(SEASON_IDS[season_index % SEASON_IDS.size()])


func get_season_cn() -> String:
	return str(SEASON_CNS[season_index % SEASON_CNS.size()])


func get_weather_cn() -> String:
	return str(WEATHER_CN_MAP.get(weather, "晴朗"))


func get_time_period_cn() -> String:
	if game_hour >= 5.0 and game_hour < 8.0:
		return "清晨"
	if game_hour >= 8.0 and game_hour < 11.5:
		return "上午"
	if game_hour >= 11.5 and game_hour < 14.0:
		return "午后"
	if game_hour >= 14.0 and game_hour < 17.5:
		return "下午茶"
	if game_hour >= 17.5 and game_hour < 19.5:
		return "黄昏"
	return "星夜"


func get_formatted_time() -> String:
	var h: int = int(floor(game_hour)) % 24
	var m: int = int(floor((game_hour - floor(game_hour)) * 60.0)) % 60
	return "%02d:%02d" % [h, m]


func get_ambient_tint() -> Color:
	# Soft cozy storybook palette across 24h (never muddy or pitch black)
	var night_col: Color = Color(0.64, 0.69, 0.89, 1.0)
	var dawn_col: Color = Color(1.0, 0.90, 0.86, 1.0)
	var morning_col: Color = Color(1.0, 0.99, 0.96, 1.0)
	var afternoon_col: Color = Color(1.0, 0.97, 0.91, 1.0)
	var dusk_col: Color = Color(1.0, 0.83, 0.72, 1.0)
	var twilight_col: Color = Color(0.76, 0.72, 0.90, 1.0)

	var base_tint: Color = morning_col
	var h: float = fmod(game_hour + 24.0, 24.0)
	if h < 5.0:
		base_tint = night_col
	elif h < 6.5:
		base_tint = night_col.lerp(dawn_col, (h - 5.0) / 1.5)
	elif h < 8.5:
		base_tint = dawn_col.lerp(morning_col, (h - 6.5) / 2.0)
	elif h < 13.5:
		base_tint = morning_col.lerp(afternoon_col, (h - 8.5) / 5.0)
	elif h < 16.5:
		base_tint = afternoon_col
	elif h < 18.2:
		base_tint = afternoon_col.lerp(dusk_col, (h - 16.5) / 1.7)
	elif h < 19.8:
		base_tint = dusk_col.lerp(twilight_col, (h - 18.2) / 1.6)
	elif h < 21.5:
		base_tint = twilight_col.lerp(night_col, (h - 19.8) / 1.7)
	else:
		base_tint = night_col

	# Gentle weather atmosphere tint
	if weather == "rainy":
		base_tint = base_tint.lerp(Color(0.80, 0.86, 0.94, 1.0), 0.22)
	elif weather == "snowy":
		base_tint = base_tint.lerp(Color(0.90, 0.95, 1.0, 1.0), 0.18)
	elif weather == "windy" and season_index == 2:
		base_tint = base_tint.lerp(Color(1.0, 0.92, 0.82, 1.0), 0.12)

	return base_tint


func get_window_light_intensity() -> float:
	# Interior warm lamps glow warmly from dusk through night (18:00-06:00)
	var h: float = fmod(game_hour + 24.0, 24.0)
	var night_glow: float = 0.0
	if h >= 18.5 or h <= 5.5:
		night_glow = 1.0
	elif h > 17.5 and h < 18.5:
		night_glow = h - 17.5
	elif h > 5.5 and h < 6.5:
		night_glow = 1.0 - (h - 5.5)

	var weather_glow: float = 0.0
	if weather == "rainy" or weather == "snowy":
		weather_glow = 0.25

	return clampf(maxf(night_glow, weather_glow), 0.0, 1.0)


func get_sunbeam_intensity() -> float:
	# Golden daytime sunbeams through bakery windows (07:00-16:30)
	var h: float = fmod(game_hour + 24.0, 24.0)
	var sun: float = 0.0
	if h >= 8.0 and h <= 15.0:
		sun = 1.0
	elif h >= 6.5 and h < 8.0:
		sun = (h - 6.5) / 1.5
	elif h > 15.0 and h <= 17.0:
		sun = 1.0 - (h - 15.0) / 2.0

	var weather_mult: float = 1.0
	match weather:
		"rainy":
			weather_mult = 0.15
		"snowy":
			weather_mult = 0.25
		"windy":
			weather_mult = 0.85
		_:
			weather_mult = 1.0

	return clampf(sun * weather_mult, 0.0, 1.0)


func cycle_demo_time() -> void:
	# Jump to next iconic lighting mood for effortless photo shoots & testing
	var best_next_idx: int = 0
	for i in range(DEMO_HOURS.size()):
		var target_h: float = float(DEMO_HOURS[i])
		if absf(game_hour - target_h) < 0.6:
			best_next_idx = (i + 1) % DEMO_HOURS.size()
			break
		if i == DEMO_HOURS.size() - 1:
			# Snap to nearest next milestone clockwise
			for j in range(DEMO_HOURS.size()):
				if float(DEMO_HOURS[j]) > game_hour + 0.3:
					best_next_idx = j
					break
	game_hour = float(DEMO_HOURS[best_next_idx])
	_last_is_night = is_night()
	_emit_state()


func cycle_demo_season() -> void:
	season_index = (season_index + 1) % SEASON_IDS.size()
	if season_index == 3 and weather == "rainy":
		weather = "snowy"
	elif season_index != 3 and weather == "snowy":
		weather = "sunny"
	_emit_state()


func cycle_demo_weather() -> void:
	var idx: int = WEATHER_LIST.find(weather)
	idx = (idx + 1) % WEATHER_LIST.size()
	weather = str(WEATHER_LIST[idx])
	_emit_state()


func serialize() -> Dictionary:
	return {
		"game_hour": game_hour,
		"day_count": day_count,
		"season_index": season_index,
		"weather": weather,
		"time_speed_multiplier": time_speed_multiplier,
	}


func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		return
	game_hour = clampf(float(d.get("game_hour", 9.5)), 0.0, 23.999)
	day_count = maxi(1, int(d.get("day_count", 1)))
	season_index = int(d.get("season_index", 0)) % SEASON_IDS.size()
	var w: String = str(d.get("weather", "sunny"))
	weather = w if WEATHER_LIST.has(w) else "sunny"
	time_speed_multiplier = maxf(0.0, float(d.get("time_speed_multiplier", 1.0)))
	_last_is_night = is_night()
	_emit_state()
