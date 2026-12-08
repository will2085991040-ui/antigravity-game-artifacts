extends Node
## Cozy Healing ASMR, Procedural Music-Box BGM, Layered Foley SFX, and Gemini TTS Voice Engine.
## Maintains 100% backwards compatibility with all existing AudioManager calls while adding a
## 4-layer dynamic audio architecture with seamless external asset hot-reloading.

const SFX_DIR: String = "res://assets/audio/sfx/"
const BGM_DIR: String = "res://assets/audio/bgm/"
const AMBIENT_DIR: String = "res://assets/audio/ambient/"
const VOICE_DIR: String = "res://assets/audio/voice/"

const SAMPLE_RATE: int = 22050
const LOOP_SAMPLE_RATE: int = 16000
const SFX_POOL_SIZE: int = 10
const PITCH_VARIATIONS: Array[float] = [0.97, 1.0, 1.035]
const AUDIO_EXTS: Array[String] = [".ogg", ".wav", ".mp3"]

const BGM_CROSSFADE_SPEED: float = 0.55
const AMBIENT_FADE_SPEED: float = 0.50
const VOICE_DUCK_DB: float = -4.0
const VOICE_DUCK_DOWN_SPEED: float = 8.0
const VOICE_DUCK_UP_SPEED: float = 1.8
const SILENT_DB: float = -80.0

const CHIME_PENTATONIC_FREQS: Array[float] = [
	523.25, # C5
	587.33, # D5
	659.25, # E5
	783.99, # G5
	880.00, # A5
	1046.50, # C6
	1174.66, # D6
	1318.51, # E6
]

const JUKEBOX_TRACKS: Array = [
	{
		"id": "morning_sugar",
		"name": "晨光砂糖屋",
		"subtitle": "清甜八音盒与早安毛毡钢琴",
		"accent_hex": "#FFE28A",
		"mood": "spring_day",
	},
	{
		"id": "sunny_meadow",
		"name": "晴空薄荷草坪",
		"subtitle": "轻快马林巴与尼龙吉他暖阳和弦",
		"accent_hex": "#DCECE5",
		"mood": "summer_day",
	},
	{
		"id": "sunset_caramel",
		"name": "落日焦糖拿铁",
		"subtitle": "慵懒黄昏毛毡钢琴爵士圆舞曲",
		"accent_hex": "#FFE1C6",
		"mood": "autumn_dusk",
	},
	{
		"id": "starry_lullaby",
		"name": "星夜摇篮曲",
		"subtitle": "星尘钢片琴与晚安竖琴催眠调",
		"accent_hex": "#D8C8F2",
		"mood": "night",
	},
	{
		"id": "rainy_bakery",
		"name": "雨窗烘焙小馆",
		"subtitle": "微雨暖窗毛毡钢琴治愈慢板",
		"accent_hex": "#D6ECFA",
		"mood": "rainy",
	},
	{
		"id": "winter_hearth",
		"name": "冬夜炉火铃音",
		"subtitle": "晶莹钢片琴与冬日暖炉华尔兹",
		"accent_hex": "#FAD4E2",
		"mood": "winter",
	},
	{
		"id": "spring_sakura_waltz",
		"name": "樱花圆舞曲",
		"subtitle": "春风八音盒与温暖毛毡钢琴华尔兹",
		"accent_hex": "#FFD6E5",
		"mood": "spring_sakura",
	},
	{
		"id": "summer_soda_bossa",
		"name": "盛夏汽水波萨",
		"subtitle": "清凉尼龙吉他与午后气泡波萨诺瓦",
		"accent_hex": "#BFEFE3",
		"mood": "summer_bossa",
	},
	{
		"id": "autumn_cinnamon_cafe",
		"name": "秋日肉桂咖啡馆",
		"subtitle": "烘焙暖光毛毡钢琴与焦糖爵士慢板",
		"accent_hex": "#F5D0A9",
		"mood": "autumn_cafe",
	},
	{
		"id": "aquarium_crystal_drift",
		"name": "水晶水族漫游",
		"subtitle": "梦幻竖琴拨弦与水波钢片琴漂浮调",
		"accent_hex": "#C2E6FA",
		"mood": "aquarium",
	},
	{
		"id": "observatory_starlight",
		"name": "观星台微光",
		"subtitle": "深空钢片琴与轻柔毛毡钢琴夜曲",
		"accent_hex": "#D4C6F5",
		"mood": "observatory",
	},
	{
		"id": "arcade_pastel_swing",
		"name": "粉彩游乐摇摆",
		"subtitle": "元气糖果摇摆拍与轻快木琴合奏",
		"accent_hex": "#FFE5B4",
		"mood": "arcade",
	},
]

signal audio_settings_changed()

var sfx_enabled: bool = true
var bgm_enabled: bool = true
var ambient_enabled: bool = true
var voice_enabled: bool = true
var muted: bool = false

var sfx_volume_db: float = -4.0
var bgm_volume_db: float = -12.0
var ambient_volume_db: float = -18.0
var voice_volume_db: float = -2.0

# v3.0 5-Channel Independent ASMR Mixer (0.0..1.0) & Candy Jukebox
var channel_volumes: Dictionary = {
	"bgm": 0.85,
	"cook_asmr": 0.80,
	"rest_foley": 0.80,
	"voice": 0.90,
	"weather": 0.75,
}
var active_bgm_track_id: String = "morning_sugar"
var jukebox_auto_sync: bool = true

# Layer 1: Dual BGM decks for smooth A/B crossfading
var _bgm_player_a: AudioStreamPlayer = null
var _bgm_player_b: AudioStreamPlayer = null
var _bgm_player: AudioStreamPlayer = null # Alias to currently active BGM deck
var _bgm_active_is_a: bool = true
var _bgm_gain_a: float = 0.0
var _bgm_gain_b: float = 0.0
var _bgm_target_a: float = 0.0
var _bgm_target_b: float = 0.0
var _bgm_current_track: String = ""
var _bgm_override_track: String = ""

# Layer 2: Live ASMR Ambient Soundscape beds (5 live decks covering all 8 ASMR beds)
var _amb_pot_player: AudioStreamPlayer = null
var _amb_rain_player: AudioStreamPlayer = null
var _amb_hearth_player: AudioStreamPlayer = null
var _amb_nature_player: AudioStreamPlayer = null
var _amb_craft_player: AudioStreamPlayer = null
var _amb_pot_gain: float = 0.0
var _amb_rain_gain: float = 0.0
var _amb_hearth_gain: float = 0.0
var _amb_nature_gain: float = 0.0
var _amb_craft_gain: float = 0.0
var _amb_pot_target: float = 0.0
var _amb_rain_target: float = 0.0
var _amb_hearth_target: float = 0.0
var _amb_nature_target: float = 0.0
var _amb_craft_target: float = 0.0
var _amb_nature_bed: String = "wind_chimes"
var _amb_craft_bed: String = "chopping_board"
var _amb_craft_override: String = ""

# Layer 3: P&S-style 3-variant round-robin SFX pool
var _sfx_players: Array[AudioStreamPlayer] = []
var _last_variant_by_key: Dictionary = {}

# Layer 4: Dedicated Cute Bunny Voice player + smooth BGM ducking
var _voice_player: AudioStreamPlayer = null
var _voice_duck_db: float = 0.0
var _voice_duck_target_db: float = 0.0

# State tracking, auto-discovered disk manifests & caches
var _stream_cache: Dictionary = {}
var _bgm_cache: Dictionary = {}
var _ambient_cache: Dictionary = {}
var _voice_cache: Dictionary = {}
var _discovered_bgm: Dictionary = {}
var _discovered_ambient: Dictionary = {}
var _discovered_sfx: Dictionary = {}
var _discovered_voice: Dictionary = {}
var _assets_discovered: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _last_season: String = "spring"
var _last_is_night: bool = false
var _last_weather: String = "sunny"
var _bootstrapped: bool = false


func _ready() -> void:
	_rng.randomize()

	# Layer 1: BGM A/B crossfade players
	_bgm_player_a = AudioStreamPlayer.new()
	_bgm_player_a.name = "BgmDeckA"
	_bgm_player_a.volume_db = SILENT_DB
	_bgm_player_a.finished.connect(_on_loop_player_finished.bind(_bgm_player_a))
	add_child(_bgm_player_a)

	_bgm_player_b = AudioStreamPlayer.new()
	_bgm_player_b.name = "BgmDeckB"
	_bgm_player_b.volume_db = SILENT_DB
	_bgm_player_b.finished.connect(_on_loop_player_finished.bind(_bgm_player_b))
	add_child(_bgm_player_b)
	_bgm_player = _bgm_player_a

	# Layer 2: Ambient ASMR players
	_amb_pot_player = AudioStreamPlayer.new()
	_amb_pot_player.name = "AmbientSugarPot"
	_amb_pot_player.volume_db = SILENT_DB
	_amb_pot_player.finished.connect(_on_loop_player_finished.bind(_amb_pot_player))
	add_child(_amb_pot_player)

	_amb_rain_player = AudioStreamPlayer.new()
	_amb_rain_player.name = "AmbientWindowRain"
	_amb_rain_player.volume_db = SILENT_DB
	_amb_rain_player.finished.connect(_on_loop_player_finished.bind(_amb_rain_player))
	add_child(_amb_rain_player)

	_amb_hearth_player = AudioStreamPlayer.new()
	_amb_hearth_player.name = "AmbientWoodHearth"
	_amb_hearth_player.volume_db = SILENT_DB
	_amb_hearth_player.finished.connect(_on_loop_player_finished.bind(_amb_hearth_player))
	add_child(_amb_hearth_player)

	_amb_nature_player = AudioStreamPlayer.new()
	_amb_nature_player.name = "AmbientNature"
	_amb_nature_player.volume_db = SILENT_DB
	_amb_nature_player.finished.connect(_on_loop_player_finished.bind(_amb_nature_player))
	add_child(_amb_nature_player)

	_amb_craft_player = AudioStreamPlayer.new()
	_amb_craft_player.name = "AmbientCraftASMR"
	_amb_craft_player.volume_db = SILENT_DB
	_amb_craft_player.finished.connect(_on_loop_player_finished.bind(_amb_craft_player))
	add_child(_amb_craft_player)

	# Layer 3: Layered Foley SFX pool
	for i in range(SFX_POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer_%02d" % i
		add_child(p)
		_sfx_players.append(p)

	# Layer 4: Voice player with gentle BGM ducking
	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "VoicePlayer"
	_voice_player.finished.connect(_on_voice_finished)
	add_child(_voice_player)

	_discover_all_audio_assets()
	call_deferred("_bootstrap_soundscape")


func _bootstrap_soundscape() -> void:
	if _bootstrapped:
		return
	_bootstrapped = true

	var sig_bus: Node = get_node_or_null("/root/SignalBus") if is_inside_tree() else null
	if sig_bus != null and sig_bus.has_signal("time_weather_changed"):
		var cb: Callable = Callable(self, "_on_time_weather_changed")
		if not sig_bus.is_connected("time_weather_changed", cb):
			sig_bus.connect("time_weather_changed", cb)

	var twm: Node = get_node_or_null("/root/TimeWeatherManager") if is_inside_tree() else null
	if twm != null:
		if twm.has_method("get_season_id"):
			_last_season = str(twm.call("get_season_id"))
		if twm.has_method("is_night"):
			_last_is_night = bool(twm.call("is_night"))
		var w_val: Variant = twm.get("weather")
		if w_val != null:
			_last_weather = str(w_val)

	_sync_mood_soundscape(true)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.1)

	# Smooth voice ducking envelope for BGM
	if _voice_player != null and not _voice_player.playing and _voice_duck_target_db < 0.0:
		_voice_duck_target_db = 0.0
	var duck_speed: float = VOICE_DUCK_DOWN_SPEED if _voice_duck_target_db < _voice_duck_db else VOICE_DUCK_UP_SPEED
	_voice_duck_db = move_toward(_voice_duck_db, _voice_duck_target_db, dt * duck_speed * 4.0)

	# Layer 1: BGM A/B crossfade
	var bgm_ch: float = get_channel_volume("bgm")
	var bgm_mult: float = 0.0 if (muted or not bgm_enabled or bgm_ch <= 0.001) else bgm_ch
	_bgm_gain_a = move_toward(_bgm_gain_a, _bgm_target_a * bgm_mult, dt * BGM_CROSSFADE_SPEED)
	_bgm_gain_b = move_toward(_bgm_gain_b, _bgm_target_b * bgm_mult, dt * BGM_CROSSFADE_SPEED)
	_apply_deck_gain(_bgm_player_a, _bgm_gain_a, bgm_volume_db + _voice_duck_db)
	_apply_deck_gain(_bgm_player_b, _bgm_gain_b, bgm_volume_db + _voice_duck_db)

	# Layer 2: Ambient ASMR crossfades (independent cook_asmr & weather buses)
	var amb_base: float = 0.0 if (muted or not ambient_enabled) else 1.0
	var cook_mult: float = amb_base * get_channel_volume("cook_asmr")
	var weather_mult: float = amb_base * get_channel_volume("weather")
	_amb_pot_gain = move_toward(_amb_pot_gain, _amb_pot_target * cook_mult, dt * AMBIENT_FADE_SPEED)
	_amb_craft_gain = move_toward(_amb_craft_gain, _amb_craft_target * cook_mult, dt * AMBIENT_FADE_SPEED)
	_amb_rain_gain = move_toward(_amb_rain_gain, _amb_rain_target * weather_mult, dt * AMBIENT_FADE_SPEED)
	_amb_hearth_gain = move_toward(_amb_hearth_gain, _amb_hearth_target * weather_mult, dt * AMBIENT_FADE_SPEED)
	_amb_nature_gain = move_toward(_amb_nature_gain, _amb_nature_target * weather_mult, dt * AMBIENT_FADE_SPEED)

	_apply_deck_gain(_amb_pot_player, _amb_pot_gain, ambient_volume_db + 1.0)
	_apply_deck_gain(_amb_craft_player, _amb_craft_gain, ambient_volume_db - 1.5)
	_apply_deck_gain(_amb_rain_player, _amb_rain_gain, ambient_volume_db + 2.5)
	_apply_deck_gain(_amb_hearth_player, _amb_hearth_gain, ambient_volume_db + 1.5)
	_apply_deck_gain(_amb_nature_player, _amb_nature_gain, ambient_volume_db - 0.5)


func _apply_deck_gain(player: AudioStreamPlayer, gain: float, base_db: float) -> void:
	if player == null:
		return
	if gain <= 0.001:
		player.volume_db = SILENT_DB
		if player.playing:
			var is_bgm_deck: bool = (player == _bgm_player_a or player == _bgm_player_b)
			var deck_inactive: bool = (
				muted
				or (is_bgm_deck and (not bgm_enabled or get_channel_volume("bgm") <= 0.001))
				or (not is_bgm_deck and not ambient_enabled)
				or (player == _bgm_player_a and _bgm_target_a <= 0.001)
				or (player == _bgm_player_b and _bgm_target_b <= 0.001)
				or (player == _amb_pot_player and (_amb_pot_target <= 0.001 or get_channel_volume("cook_asmr") <= 0.001))
				or (player == _amb_craft_player and (_amb_craft_target <= 0.001 or get_channel_volume("cook_asmr") <= 0.001))
				or (player == _amb_rain_player and (_amb_rain_target <= 0.001 or get_channel_volume("weather") <= 0.001))
				or (player == _amb_hearth_player and (_amb_hearth_target <= 0.001 or get_channel_volume("weather") <= 0.001))
				or (player == _amb_nature_player and (_amb_nature_target <= 0.001 or get_channel_volume("weather") <= 0.001))
			)
			if deck_inactive:
				player.stop()
		return
	player.volume_db = base_db + linear_to_db(gain)


func _on_loop_player_finished(player: AudioStreamPlayer) -> void:
	if player == null or player.stream == null or muted:
		return
	var should_loop: bool = false
	if player == _bgm_player_a and bgm_enabled and _bgm_target_a > 0.01:
		should_loop = true
	elif player == _bgm_player_b and bgm_enabled and _bgm_target_b > 0.01:
		should_loop = true
	elif player == _amb_pot_player and ambient_enabled and _amb_pot_target > 0.01:
		should_loop = true
	elif player == _amb_craft_player and ambient_enabled and _amb_craft_target > 0.01:
		should_loop = true
	elif player == _amb_rain_player and ambient_enabled and _amb_rain_target > 0.01:
		should_loop = true
	elif player == _amb_hearth_player and ambient_enabled and _amb_hearth_target > 0.01:
		should_loop = true
	elif player == _amb_nature_player and ambient_enabled and _amb_nature_target > 0.01:
		should_loop = true
	if should_loop:
		player.play()


func _on_voice_finished() -> void:
	_voice_duck_target_db = 0.0


func _on_time_weather_changed(_hour: float, is_night_flag: bool, season: String, weather: String) -> void:
	var changed: bool = (season != _last_season) or (is_night_flag != _last_is_night) or (weather != _last_weather)
	_last_season = season
	_last_is_night = is_night_flag
	_last_weather = weather
	if changed:
		_sync_mood_soundscape(false)


func _sync_mood_soundscape(force_bgm: bool) -> void:
	if jukebox_auto_sync and _bgm_override_track.is_empty():
		var desired_bgm: String = _pick_mood_bgm_key(_last_season, _last_is_night, _last_weather)
		if force_bgm or desired_bgm != _bgm_current_track:
			play_bgm(desired_bgm)
	elif force_bgm and not active_bgm_track_id.is_empty():
		play_bgm(active_bgm_track_id)
	_update_ambient_layers(_last_season, _last_is_night, _last_weather)


func _pick_mood_bgm_key(season: String, is_night_flag: bool, weather: String) -> String:
	if weather == "rainy":
		return "rainy_bakery"
	if is_night_flag:
		return "starry_lullaby"
	if season == "winter" or weather == "snowy":
		return "winter_hearth"
	if season == "autumn":
		return "sunset_caramel"
	if season == "summer":
		return "sunny_meadow"
	return "morning_sugar"


func _canonical_jukebox_track_id(track_key: String) -> String:
	match track_key:
		"morning_sugar", "bgm_spring_day", "cozy_main", "":
			return "morning_sugar"
		"sunny_meadow":
			return "sunny_meadow"
		"sunset_caramel":
			return "sunset_caramel"
		"starry_lullaby", "bgm_night_lullaby":
			return "starry_lullaby"
		"rainy_bakery", "bgm_rainy_cozy":
			return "rainy_bakery"
		"winter_hearth", "bgm_winter_bell":
			return "winter_hearth"
		"spring_sakura_waltz", "sakura_waltz":
			return "spring_sakura_waltz"
		"summer_soda_bossa", "soda_bossa":
			return "summer_soda_bossa"
		"autumn_cinnamon_cafe", "cinnamon_cafe":
			return "autumn_cinnamon_cafe"
		"aquarium_crystal_drift", "aquarium":
			return "aquarium_crystal_drift"
		"observatory_starlight", "observatory":
			return "observatory_starlight"
		"arcade_pastel_swing", "bgm_arcade_cute", "bgm_arcade_minigame", "arcade":
			return "arcade_pastel_swing"
		_:
			return track_key


# ==============================================================================
# PUBLIC API — 5-Channel ASMR Mixer, Candy Jukebox & 4-Layer Audio
# ==============================================================================

func get_channel_volume(channel: String) -> float:
	if channel_volumes.has(channel):
		return clampf(float(channel_volumes[channel]), 0.0, 1.0)
	return 0.80


func set_channel_volume(channel: String, vol: float) -> void:
	var clamped: float = clampf(vol, 0.0, 1.0)
	channel_volumes[channel] = clamped
	_apply_live_channel_gains()
	audio_settings_changed.emit()


func _apply_live_channel_gains() -> void:
	# Immediately reflect mixer slider updates without waiting for slow crossfades
	var bgm_ch: float = get_channel_volume("bgm")
	var bgm_active: bool = (not muted) and bgm_enabled and bgm_ch > 0.001
	if not bgm_active:
		_bgm_gain_a = 0.0
		_bgm_gain_b = 0.0
	else:
		if _bgm_target_a > 0.01:
			if _bgm_player_a != null and not _bgm_player_a.playing and _bgm_player_a.stream != null:
				_bgm_player_a.play()
			_bgm_gain_a = _bgm_target_a * bgm_ch
		if _bgm_target_b > 0.01:
			if _bgm_player_b != null and not _bgm_player_b.playing and _bgm_player_b.stream != null:
				_bgm_player_b.play()
			_bgm_gain_b = _bgm_target_b * bgm_ch
	_apply_deck_gain(_bgm_player_a, _bgm_gain_a, bgm_volume_db + _voice_duck_db)
	_apply_deck_gain(_bgm_player_b, _bgm_gain_b, bgm_volume_db + _voice_duck_db)

	var amb_base: float = 0.0 if (muted or not ambient_enabled) else 1.0
	var cook_ch: float = amb_base * get_channel_volume("cook_asmr")
	var weather_ch: float = amb_base * get_channel_volume("weather")
	_amb_pot_gain = _amb_pot_target * cook_ch
	_amb_craft_gain = _amb_craft_target * cook_ch
	_amb_rain_gain = _amb_rain_target * weather_ch
	_amb_hearth_gain = _amb_hearth_target * weather_ch
	_amb_nature_gain = _amb_nature_target * weather_ch
	if cook_ch > 0.001:
		if _amb_pot_target > 0.01:
			_ensure_ambient_playing(_amb_pot_player, "sugar_pot")
		if _amb_craft_target > 0.01 and not _amb_craft_bed.is_empty():
			_ensure_ambient_playing(_amb_craft_player, _amb_craft_bed)
	if weather_ch > 0.001:
		if _amb_rain_target > 0.01:
			_ensure_ambient_playing(_amb_rain_player, "rain_window")
		if _amb_hearth_target > 0.01:
			_ensure_ambient_playing(_amb_hearth_player, "wood_hearth")
		if _amb_nature_target > 0.01 and not _amb_nature_bed.is_empty():
			_ensure_ambient_playing(_amb_nature_player, _amb_nature_bed)
	_apply_deck_gain(_amb_pot_player, _amb_pot_gain, ambient_volume_db + 1.0)
	_apply_deck_gain(_amb_craft_player, _amb_craft_gain, ambient_volume_db - 1.5)
	_apply_deck_gain(_amb_rain_player, _amb_rain_gain, ambient_volume_db + 2.5)
	_apply_deck_gain(_amb_hearth_player, _amb_hearth_gain, ambient_volume_db + 1.5)
	_apply_deck_gain(_amb_nature_player, _amb_nature_gain, ambient_volume_db - 0.5)

	var foley_ch: float = get_channel_volume("rest_foley")
	var foley_db: float = SILENT_DB if (muted or not sfx_enabled or foley_ch <= 0.001) else (sfx_volume_db + linear_to_db(foley_ch))
	for p in _sfx_players:
		if p != null and p.playing:
			p.volume_db = foley_db

	var voice_ch: float = get_channel_volume("voice")
	if _voice_player != null and _voice_player.playing:
		_voice_player.volume_db = SILENT_DB if (muted or not voice_enabled or voice_ch <= 0.001) else (voice_volume_db + linear_to_db(voice_ch))


func get_jukebox_tracks() -> Array:
	return JUKEBOX_TRACKS


func select_bgm_track(track_id: String) -> void:
	var canonical: String = _canonical_jukebox_track_id(track_id)
	if canonical.is_empty():
		canonical = "morning_sugar"
	active_bgm_track_id = canonical
	jukebox_auto_sync = false
	_bgm_override_track = canonical
	play_bgm(canonical)
	audio_settings_changed.emit()


func set_jukebox_auto_sync(enabled: bool) -> void:
	jukebox_auto_sync = enabled
	if jukebox_auto_sync:
		_bgm_override_track = ""
		_sync_mood_soundscape(true)
	else:
		if active_bgm_track_id.is_empty():
			active_bgm_track_id = _canonical_jukebox_track_id(_bgm_current_track)
		_bgm_override_track = active_bgm_track_id
	audio_settings_changed.emit()


func play_chime_pitch(step: int) -> void:
	var foley_ch: float = get_channel_volume("rest_foley")
	if muted or not sfx_enabled or foley_ch <= 0.001:
		return
	var idx: int = posmod(step, CHIME_PENTATONIC_FREQS.size())
	var cache_key: String = "proc_chime_step:%d" % idx
	var stream: AudioStream = null
	if _stream_cache.has(cache_key):
		stream = _stream_cache[cache_key] as AudioStream
	else:
		var freq: float = CHIME_PENTATONIC_FREQS[idx]
		var wav: AudioStreamWAV = _render_pentatonic_chime(freq, idx)
		_stream_cache[cache_key] = wav
		stream = wav
	if stream == null:
		return
	var player: AudioStreamPlayer = _acquire_sfx_player()
	if player == null:
		return
	player.stream = stream
	player.volume_db = sfx_volume_db + linear_to_db(foley_ch)
	player.pitch_scale = 1.0
	player.play()


func play_sfx(sfx_name: String, pitch_variation: bool = true) -> void:
	var foley_ch: float = get_channel_volume("rest_foley")
	if muted or not sfx_enabled or sfx_name.is_empty() or foley_ch <= 0.001:
		return
	var variant_idx: int = _pick_non_repeating_variant(sfx_name, pitch_variation)
	var stream: AudioStream = _resolve_sfx_stream(sfx_name, variant_idx)
	if stream == null:
		return

	var player: AudioStreamPlayer = _acquire_sfx_player()
	if player == null:
		return
	player.stream = stream
	player.volume_db = sfx_volume_db + linear_to_db(foley_ch)
	player.pitch_scale = _rng.randf_range(0.985, 1.02) if pitch_variation else 1.0
	player.play()


func play_bgm(bgm_name: String = "cozy_main") -> void:
	if _bgm_player_a == null or _bgm_player_b == null:
		return
	var track_key: String = bgm_name
	if track_key.is_empty() or track_key == "cozy_main":
		if _find_external_audio(BGM_DIR, ["cozy_main"]).is_empty():
			track_key = _pick_mood_bgm_key(_last_season, _last_is_night, _last_weather)

	_bgm_current_track = track_key
	var canonical: String = _canonical_jukebox_track_id(track_key)
	for tr_v in JUKEBOX_TRACKS:
		if tr_v is Dictionary and str((tr_v as Dictionary).get("id", "")) == canonical:
			active_bgm_track_id = canonical
			break

	if muted or not bgm_enabled or get_channel_volume("bgm") <= 0.001:
		_bgm_target_a = 0.0
		_bgm_target_b = 0.0
		return

	var stream: AudioStream = _resolve_bgm_stream(track_key)
	if stream == null:
		return

	var active_player: AudioStreamPlayer = _bgm_player_a if _bgm_active_is_a else _bgm_player_b
	if active_player.stream == stream and active_player.playing:
		if _bgm_active_is_a:
			_bgm_target_a = 1.0
			_bgm_target_b = 0.0
		else:
			_bgm_target_a = 0.0
			_bgm_target_b = 1.0
		return

	# Crossfade into the inactive BGM deck
	_bgm_active_is_a = not _bgm_active_is_a
	var next_player: AudioStreamPlayer = _bgm_player_a if _bgm_active_is_a else _bgm_player_b
	_bgm_player = next_player
	next_player.stream = stream
	next_player.pitch_scale = 1.0
	next_player.volume_db = SILENT_DB
	next_player.play()

	if _bgm_active_is_a:
		_bgm_gain_a = 0.0
		_bgm_target_a = 1.0
		_bgm_target_b = 0.0
	else:
		_bgm_gain_b = 0.0
		_bgm_target_a = 0.0
		_bgm_target_b = 1.0


func play_bgm_for_mood(season: String, is_night_flag: bool, weather: String) -> void:
	_last_season = season
	_last_is_night = is_night_flag
	_last_weather = weather
	_bgm_override_track = ""
	_sync_mood_soundscape(true)


func set_bgm_override(track_name: String) -> void:
	_bgm_override_track = track_name
	if not track_name.is_empty():
		play_bgm(track_name)


func clear_bgm_override() -> void:
	_bgm_override_track = ""
	_sync_mood_soundscape(true)


func stop_bgm() -> void:
	_bgm_target_a = 0.0
	_bgm_target_b = 0.0
	_bgm_gain_a = 0.0
	_bgm_gain_b = 0.0
	if _bgm_player_a != null:
		_bgm_player_a.stop()
	if _bgm_player_b != null:
		_bgm_player_b.stop()


func play_voice(voice_key: String) -> void:
	var voice_ch: float = get_channel_volume("voice")
	if muted or not voice_enabled or voice_key.is_empty() or _voice_player == null or voice_ch <= 0.001:
		return
	var variant_idx: int = _pick_non_repeating_variant("voice:" + voice_key, true)
	var stream: AudioStream = _resolve_voice_stream(voice_key, variant_idx)
	if stream == null:
		return
	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.volume_db = voice_volume_db + linear_to_db(voice_ch)
	_voice_player.pitch_scale = 1.0
	_voice_duck_target_db = VOICE_DUCK_DB
	_voice_player.play()


func stop_voice() -> void:
	if _voice_player != null:
		_voice_player.stop()
	_voice_duck_target_db = 0.0


func has_voice(voice_key: String) -> bool:
	if voice_key.is_empty():
		return false
	return _resolve_voice_stream(voice_key, 0) != null


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	audio_settings_changed.emit()


func set_bgm_enabled(enabled: bool) -> void:
	bgm_enabled = enabled
	if not bgm_enabled:
		stop_bgm()
	elif not muted:
		_sync_mood_soundscape(true)
	audio_settings_changed.emit()


func set_ambient_enabled(enabled: bool) -> void:
	ambient_enabled = enabled
	if not ambient_enabled:
		_stop_all_ambient()
	elif not muted:
		_update_ambient_layers(_last_season, _last_is_night, _last_weather)
	audio_settings_changed.emit()


func set_asmr_enabled(enabled: bool) -> void:
	set_ambient_enabled(enabled)


func set_voice_enabled(enabled: bool) -> void:
	voice_enabled = enabled
	if not voice_enabled:
		stop_voice()
	audio_settings_changed.emit()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func is_muted() -> bool:
	return muted


func set_muted(is_muted_val: bool) -> void:
	muted = is_muted_val
	if muted:
		stop_bgm()
		_stop_all_ambient()
		stop_voice()
		for p in _sfx_players:
			if p != null and p.playing:
				p.stop()
	else:
		if bgm_enabled:
			_sync_mood_soundscape(true)
		elif ambient_enabled:
			_update_ambient_layers(_last_season, _last_is_night, _last_weather)
	audio_settings_changed.emit()


func _stop_all_ambient() -> void:
	_amb_pot_target = 0.0
	_amb_craft_target = 0.0
	_amb_rain_target = 0.0
	_amb_hearth_target = 0.0
	_amb_nature_target = 0.0
	_amb_pot_gain = 0.0
	_amb_craft_gain = 0.0
	_amb_rain_gain = 0.0
	_amb_hearth_gain = 0.0
	_amb_nature_gain = 0.0
	if _amb_pot_player != null:
		_amb_pot_player.stop()
	if _amb_craft_player != null:
		_amb_craft_player.stop()
	if _amb_rain_player != null:
		_amb_rain_player.stop()
	if _amb_hearth_player != null:
		_amb_hearth_player.stop()
	if _amb_nature_player != null:
		_amb_nature_player.stop()


func _update_ambient_layers(season: String, is_night_flag: bool, weather: String) -> void:
	if muted or not ambient_enabled:
		_amb_pot_target = 0.0
		_amb_craft_target = 0.0
		_amb_rain_target = 0.0
		_amb_hearth_target = 0.0
		_amb_nature_target = 0.0
		return

	# Base simmering sugar-pot ASMR bed is always gently present
	_amb_pot_target = 0.62 if weather != "rainy" else 0.42
	_ensure_ambient_playing(_amb_pot_player, "sugar_pot")

	# Complementary kitchen craft ASMR bed (maple chopping board or sparkling soda fizz)
	var desired_craft: String = _amb_craft_override
	if desired_craft.is_empty():
		desired_craft = "soda_fizz" if (season == "summer" and not is_night_flag) else "chopping_board"
	_amb_craft_bed = desired_craft
	_amb_craft_target = 0.28 if not is_night_flag else 0.14
	_ensure_ambient_playing(_amb_craft_player, _amb_craft_bed)

	# Cozy window raindrop ASMR when raining
	if weather == "rainy":
		_amb_rain_target = 0.90
		_ensure_ambient_playing(_amb_rain_player, "rain_window")
	else:
		_amb_rain_target = 0.0

	# Warm wood-hearth crackle ASMR at night (and lightly on snowy winter days)
	if is_night_flag:
		_amb_hearth_target = 0.85 if season == "winter" else 0.70
		_ensure_ambient_playing(_amb_hearth_player, "wood_hearth")
	elif weather == "snowy":
		_amb_hearth_target = 0.55
		_ensure_ambient_playing(_amb_hearth_player, "wood_hearth")
	else:
		_amb_hearth_target = 0.0

	# Seasonal nature ASMR layer (night crickets, koi pond ripples, or bakery wind chimes)
	if weather == "rainy":
		_amb_nature_target = 0.0
	elif is_night_flag and season != "winter":
		_amb_nature_bed = "night_crickets"
		_amb_nature_target = 0.52
		_ensure_ambient_playing(_amb_nature_player, _amb_nature_bed)
	elif not is_night_flag and season == "summer":
		_amb_nature_bed = "pond_ripples"
		_amb_nature_target = 0.48
		_ensure_ambient_playing(_amb_nature_player, _amb_nature_bed)
	elif not is_night_flag and (season == "spring" or season == "autumn"):
		_amb_nature_bed = "wind_chimes"
		_amb_nature_target = 0.44
		_ensure_ambient_playing(_amb_nature_player, _amb_nature_bed)
	else:
		_amb_nature_target = 0.0


func set_craft_ambient_bed(bed_key: String, target_level: float = 0.36) -> void:
	_amb_craft_override = bed_key.strip_edges()
	if _amb_craft_override.is_empty():
		_update_ambient_layers(_last_season, _last_is_night, _last_weather)
		return
	_amb_craft_bed = _amb_craft_override
	_amb_craft_target = clampf(target_level, 0.0, 1.0)
	if not muted and ambient_enabled and _amb_craft_target > 0.01:
		_ensure_ambient_playing(_amb_craft_player, _amb_craft_bed)


func play_random_bunny_voice(mood: String = "") -> void:
	var pool: Array[String] = []
	match mood.to_lower():
		"happy", "joy", "excited":
			pool = ["bunny_happy", "bunny_yay", "bunny_giggle"]
		"eat", "food", "candy":
			pool = ["bunny_eat", "bunny_happy", "bunny_cozy"]
		"sleep", "sleepy", "night", "rest":
			pool = ["bunny_sleepy", "bunny_cozy"]
		"photo", "camera", "cheese":
			pool = ["bunny_cheese", "bunny_giggle", "bunny_happy"]
		"hello", "greet", "welcome":
			pool = ["bunny_hello", "bunny_happy"]
		_:
			pool = get_discovered_voice_ids()
			if pool.is_empty():
				pool = ["bunny_hello", "bunny_happy", "bunny_eat", "bunny_cozy", "bunny_giggle"]
	if pool.is_empty():
		return
	play_voice(pool[_rng.randi_range(0, pool.size() - 1)])


func get_discovered_bgm_ids() -> Array[String]:
	_ensure_assets_discovered()
	var keys: Array[String] = []
	for k in _discovered_bgm.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func get_discovered_ambient_ids() -> Array[String]:
	_ensure_assets_discovered()
	var keys: Array[String] = []
	for k in _discovered_ambient.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func get_discovered_sfx_ids() -> Array[String]:
	_ensure_assets_discovered()
	var keys: Array[String] = []
	for k in _discovered_sfx.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func get_discovered_voice_ids() -> Array[String]:
	_ensure_assets_discovered()
	var keys: Array[String] = []
	for k in _discovered_voice.keys():
		keys.append(str(k))
	keys.sort()
	return keys


func get_audio_asset_manifest() -> Dictionary:
	_ensure_assets_discovered()
	return {
		"bgm": get_discovered_bgm_ids(),
		"ambient": get_discovered_ambient_ids(),
		"sfx": get_discovered_sfx_ids(),
		"voice": get_discovered_voice_ids(),
	}


func _ensure_ambient_playing(player: AudioStreamPlayer, bed_key: String) -> void:
	if player == null:
		return
	var stream: AudioStream = _resolve_ambient_stream(bed_key)
	if stream == null:
		return
	if player.stream != stream:
		player.stream = stream
		player.volume_db = SILENT_DB
		player.play()
		return
	if not player.playing:
		player.volume_db = SILENT_DB
		player.play()


# ==============================================================================
# EXTERNAL ASSET AUTO-DISCOVERY, HOT-LOADING & LOOP CONFIGURATION
# ==============================================================================

func _ensure_assets_discovered() -> void:
	if not _assets_discovered:
		_discover_all_audio_assets()


func _discover_all_audio_assets() -> void:
	_assets_discovered = true
	_discovered_bgm = _scan_audio_dir(BGM_DIR)
	_discovered_ambient = _scan_audio_dir(AMBIENT_DIR)
	_discovered_sfx = _scan_audio_dir(SFX_DIR)
	_discovered_voice = _scan_audio_dir(VOICE_DIR)


func _scan_audio_dir(dir_path: String) -> Dictionary:
	var found: Dictionary = {}
	var names: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path.trim_suffix("/"))
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and not fname.begins_with("."):
				names.append(fname)
			fname = dir.get_next()
		dir.list_dir_end()
	if ResourceLoader.has_method("list_directory"):
		var listed: PackedStringArray = ResourceLoader.list_directory(dir_path)
		for entry in listed:
			if not entry.ends_with("/") and not entry.begins_with("."):
				names.append(entry)
	for raw_name in names:
		var clean_name: String = raw_name
		if clean_name.ends_with(".import"):
			clean_name = clean_name.substr(0, clean_name.length() - 7)
		for ext in AUDIO_EXTS:
			if clean_name.to_lower().ends_with(ext):
				var stem: String = clean_name.substr(0, clean_name.length() - ext.length())
				var full_path: String = dir_path + clean_name
				if not found.has(stem):
					found[stem] = full_path
				break
	return found


func _get_discovered_map(dir_path: String) -> Dictionary:
	match dir_path:
		BGM_DIR:
			return _discovered_bgm
		AMBIENT_DIR:
			return _discovered_ambient
		SFX_DIR:
			return _discovered_sfx
		VOICE_DIR:
			return _discovered_voice
		_:
			return {}


func _find_external_audio(dir_path: String, stems: Array[String]) -> String:
	_ensure_assets_discovered()
	var disc: Dictionary = _get_discovered_map(dir_path)
	for stem in stems:
		if disc.has(stem):
			return str(disc[stem])
	for stem in stems:
		for ext in AUDIO_EXTS:
			var full_path: String = dir_path + stem + ext
			if ResourceLoader.exists(full_path) or FileAccess.file_exists(full_path):
				disc[stem] = full_path
				return full_path
	return ""


func _load_external_stream(path: String, enable_loop: bool) -> AudioStream:
	if path.is_empty():
		return null
	var cache_key: String = "%s|%s" % [path, "loop" if enable_loop else "once"]
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStream
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is AudioStream:
			stream = res as AudioStream
	if stream == null and path.to_lower().ends_with(".wav") and FileAccess.file_exists(path):
		stream = AudioStreamWAV.load_from_file(path)
	if stream != null:
		if enable_loop:
			_enable_stream_loop(stream)
		_stream_cache[cache_key] = stream
		return stream
	return null


func _enable_stream_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		var frame_count: int = 0
		if wav.format == AudioStreamWAV.FORMAT_8_BITS or wav.format == AudioStreamWAV.FORMAT_16_BITS:
			var bytes_per_frame: int = 1 if wav.format == AudioStreamWAV.FORMAT_8_BITS else 2
			if wav.stereo:
				bytes_per_frame *= 2
			frame_count = int(floor(float(wav.data.size()) / float(maxi(1, bytes_per_frame))))
		else:
			frame_count = int(round(wav.get_length() * float(maxi(1, wav.mix_rate))))
		if frame_count > 64:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = frame_count


func _resolve_bgm_stream(track_key: String) -> AudioStream:
	var canonical_key: String = _canonical_jukebox_track_id(track_key)
	if _bgm_cache.has(canonical_key):
		return _bgm_cache[canonical_key] as AudioStream
	if _bgm_cache.has(track_key):
		return _bgm_cache[track_key] as AudioStream

	var candidate_stems: Array[String] = [canonical_key]
	if track_key != canonical_key and not track_key.is_empty():
		candidate_stems.append(track_key)
	var extra_stems: Array[String] = []
	match canonical_key:
		"morning_sugar":
			extra_stems = ["bgm_morning_sugar", "bgm_day_" + _last_season, "bgm_day_spring", "bgm_spring_day", "cozy_main"]
		"sunny_meadow":
			extra_stems = ["bgm_sunny_meadow", "bgm_day_summer", "bgm_spring_day"]
		"sunset_caramel":
			extra_stems = ["bgm_sunset_caramel", "bgm_day_autumn"]
		"starry_lullaby":
			extra_stems = ["bgm_starry_lullaby", "bgm_night_lullaby"]
		"winter_hearth":
			extra_stems = ["bgm_winter_hearth", "bgm_winter_bell", "bgm_day_winter"]
		"rainy_bakery":
			extra_stems = ["bgm_rainy_bakery", "bgm_rainy_cozy", "bgm_day_autumn"]
		"spring_sakura_waltz":
			extra_stems = ["bgm_spring_sakura_waltz", "morning_sugar"]
		"summer_soda_bossa":
			extra_stems = ["bgm_summer_soda_bossa", "sunny_meadow"]
		"autumn_cinnamon_cafe":
			extra_stems = ["bgm_autumn_cinnamon_cafe", "sunset_caramel"]
		"aquarium_crystal_drift":
			extra_stems = ["bgm_aquarium_crystal_drift", "starry_lullaby"]
		"observatory_starlight":
			extra_stems = ["bgm_observatory_starlight", "starry_lullaby"]
		"arcade_pastel_swing":
			extra_stems = ["bgm_arcade_cute", "bgm_arcade_minigame", "sunny_meadow"]
	candidate_stems.append_array(extra_stems)

	var ext_path: String = _find_external_audio(BGM_DIR, candidate_stems)
	if not ext_path.is_empty():
		var loaded: AudioStream = _load_external_stream(ext_path, true)
		if loaded != null:
			_bgm_cache[canonical_key] = loaded
			_bgm_cache[track_key] = loaded
			return loaded

	# Warm procedural music-box & soft electric-piano pentatonic lullaby fallback
	var synth: AudioStreamWAV = _synthesize_cozy_bgm(canonical_key)
	_bgm_cache[canonical_key] = synth
	_bgm_cache[track_key] = synth
	return synth


func _resolve_ambient_stream(bed_key: String) -> AudioStream:
	if _ambient_cache.has(bed_key):
		return _ambient_cache[bed_key] as AudioStream

	var stems: Array[String] = []
	match bed_key:
		"sugar_pot", "simmer_pot", "asmr_simmer_pot":
			stems = ["asmr_simmer_pot", "ambient_candy_kitchen_asmr", "ambient_sugar_pot", "asmr_sugar_boil"]
		"rain_window", "asmr_rain_window":
			stems = ["asmr_rain_window", "ambient_rain_window", "ambient_rainy_cozy", "ambient_rain"]
		"wood_hearth", "hearth_crackle", "asmr_hearth_crackle":
			stems = ["asmr_hearth_crackle", "ambient_winter_fire", "ambient_hearth_crackle", "ambient_fireplace"]
		"night_crickets", "crickets", "asmr_night_crickets":
			stems = ["asmr_night_crickets", "ambient_night_crickets"]
		"chopping_board", "chop", "asmr_chopping_board":
			stems = ["asmr_chopping_board", "ambient_chopping_board"]
		"soda_fizz", "fizz", "asmr_soda_fizz":
			stems = ["asmr_soda_fizz", "ambient_soda_fizz"]
		"wind_chimes", "chimes", "asmr_wind_chimes":
			stems = ["asmr_wind_chimes", "ambient_wind_chimes"]
		"pond_ripples", "pond", "asmr_pond_ripples":
			stems = ["asmr_pond_ripples", "ambient_pond_ripples"]
		_:
			stems = [bed_key, "asmr_" + bed_key]

	var ext_path: String = _find_external_audio(AMBIENT_DIR, stems)
	if not ext_path.is_empty():
		var loaded: AudioStream = _load_external_stream(ext_path, true)
		if loaded != null:
			_ambient_cache[bed_key] = loaded
			return loaded

	var synth: AudioStreamWAV = _synthesize_ambient_bed(bed_key)
	_ambient_cache[bed_key] = synth
	return synth


func _resolve_voice_stream(voice_key: String, variant_idx: int) -> AudioStream:
	var var_num: String = "%02d" % (clampi(variant_idx, 0, 2) + 1)
	var clean_key: String = voice_key.strip_edges()
	var prefixed_key: String = clean_key if clean_key.begins_with("voice_") else "voice_" + clean_key
	var bunny_key: String = clean_key if clean_key.begins_with("bunny_") else "bunny_" + clean_key

	var stems: Array[String] = [
		clean_key + "_" + var_num,
		bunny_key + "_" + var_num,
		prefixed_key + "_" + var_num,
		clean_key,
		bunny_key,
		prefixed_key,
	]
	var ext_path: String = _find_external_audio(VOICE_DIR, stems)
	if ext_path.is_empty():
		return null
	if _voice_cache.has(ext_path):
		return _voice_cache[ext_path] as AudioStream
	var loaded: AudioStream = _load_external_stream(ext_path, false)
	if loaded != null:
		_voice_cache[ext_path] = loaded
	return loaded


func _pick_non_repeating_variant(key: String, allow_random: bool) -> int:
	if not allow_random:
		return 1
	var prev: int = int(_last_variant_by_key.get(key, -1))
	var chosen: int = _rng.randi_range(0, 2)
	if chosen == prev:
		chosen = (chosen + 1 + _rng.randi_range(0, 1)) % 3
	_last_variant_by_key[key] = chosen
	return chosen


func _acquire_sfx_player() -> AudioStreamPlayer:
	if _sfx_players.is_empty():
		return null
	for p in _sfx_players:
		if not p.playing:
			return p
	return _sfx_players[0]


func _resolve_sfx_stream(sfx_name: String, variant_idx: int) -> AudioStream:
	var var_num: String = "%02d" % (clampi(variant_idx, 0, 2) + 1)
	var preset: String = _map_preset(sfx_name)
	var stems: Array[String] = [sfx_name + "_" + var_num, sfx_name]
	if preset != sfx_name:
		stems.append(preset + "_" + var_num)
		stems.append(preset)
	var ext_path: String = _find_external_audio(SFX_DIR, stems)
	if not ext_path.is_empty():
		var loaded: AudioStream = _load_external_stream(ext_path, false)
		if loaded != null:
			return loaded

	# Cute bunny squeak SFX falls back gracefully to studio bunny voice chirps before procedural synth
	if preset == "bunny_squeak":
		var voice_stems: Array[String] = ["bunny_happy", "bunny_giggle", "bunny_hello"]
		var v_candidates: Array[String] = [voice_stems[clampi(variant_idx, 0, voice_stems.size() - 1)], "bunny_happy"]
		var v_path: String = _find_external_audio(VOICE_DIR, v_candidates)
		if not v_path.is_empty():
			var v_loaded: AudioStream = _load_external_stream(v_path, false)
			if v_loaded != null:
				return v_loaded

	var cache_key: String = "proc_sfx:%s:%d" % [preset, variant_idx]
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStream

	var pitch_mult: float = PITCH_VARIATIONS[clampi(variant_idx, 0, PITCH_VARIATIONS.size() - 1)]
	var synth: AudioStreamWAV = _synthesize_preset(preset, pitch_mult)
	_stream_cache[cache_key] = synth
	return synth


func _map_preset(sfx_name: String) -> String:
	var lower: String = sfx_name.to_lower()
	if lower in ["click", "tap", "ui", "button", "select", "btn"]:
		return "click"
	if lower in ["door_open", "door", "shop_bell"]:
		return "door_open"
	if lower in ["pop_open", "drawer_open", "open", "ui_pop"]:
		return "pop_open"
	if lower in ["pop_close", "drawer_close", "close"]:
		return "pop_close"
	if lower in ["balloon_pop", "balloon"]:
		return "balloon_pop"
	if lower in ["eat_crunch", "eat", "crunch", "nom", "candy_eat"]:
		return "eat_crunch"
	if lower in ["candy_pop", "pop", "feed", "place", "heart", "bubble"]:
		return "pop"
	if lower in ["candy_slice", "slice", "cut", "chop"]:
		return "candy_slice"
	if lower in ["water_pour", "pour", "syrup", "glug"]:
		return "water_pour"
	if lower in ["bake_scrub", "whisk", "scrub", "mix", "stir"]:
		return "bake_scrub"
	if lower in ["bunny_squeak", "squeak", "chirp", "bunny_purr", "pet"]:
		return "bunny_squeak"
	if lower in ["gacha_roll", "gacha", "reroll", "capsule"]:
		return "gacha_roll"
	if lower in ["star_gliss", "gliss", "star", "magic", "reward", "reward_sparkle"]:
		return "reward"
	if lower in ["coin_drop", "coin_clink"]:
		return "coin_drop"
	if lower in ["coin", "gold", "candy", "buy"]:
		return "coin"
	if lower in ["build", "build_success", "construct"]:
		return "build"
	if lower in ["upgrade", "level_up"]:
		return "upgrade"
	if lower in ["unlock", "floor", "floor_unlock", "fanfare", "complete"]:
		return "unlock"
	if lower in ["sparkle", "fairy_chime", "upgrade_chime"]:
		return "sparkle"
	if lower in ["shutter", "camera_shutter", "photo", "camera"]:
		return "camera_shutter"
	if lower in ["event", "bell", "chime", "notify"]:
		return "event"
	if lower in ["tray_sell", "sell", "cash", "serve"]:
		return "tray_sell"
	if lower in ["fish_splash", "splash", "pond_splash", "fish_catch"]:
		return "fish_splash"
	if lower in ["claw_grab", "claw", "crane", "grab"]:
		return "claw_grab"
	if lower in ["gift_open", "gift", "present", "unbox"]:
		return "gift_open"
	if lower in ["fever_on", "fever", "boost_on", "cooking_fever"]:
		return "fever_on"
	if lower in ["error", "ui_error", "cancel", "fail", "locked"]:
		return "error"
	return "click"


# ==============================================================================
# LAYER 1 PROCEDURAL BGM: WARM MUSIC-BOX & FELT ELECTRIC-PIANO LULLABY LOOPS
# ==============================================================================

func _synthesize_cozy_bgm(mood_key: String) -> AudioStreamWAV:
	# 4-bar seamless cozy waltz/lullaby loop at 16 kHz, cyclic wrap-around
	var bar_dur: float = 2.4
	if mood_key == "sunny_meadow":
		bar_dur = 2.1
	elif mood_key == "sunset_caramel":
		bar_dur = 2.6
	elif mood_key == "starry_lullaby" or mood_key == "bgm_night_lullaby":
		bar_dur = 2.7
	var total_dur: float = bar_dur * 4.0
	var total_samples: int = int(total_dur * float(LOOP_SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)

	var chords: Array = []
	var melody: Array = []
	var lp_cutoff: float = 2200.0
	var melody_timbre: String = "musicbox"
	var t_scale: float = bar_dur / 2.4

	match mood_key:
		"starry_lullaby", "bgm_night_lullaby":
			# Ultra-soft Fmaj9 -> Dm9 -> Bbmaj9 -> C6 lullaby
			lp_cutoff = 1520.0
			melody_timbre = "lullaby"
			chords = [
				[174.61, 220.00, 261.63, 329.63, 392.00], # Fmaj9
				[146.83, 220.00, 261.63, 329.63, 349.23], # Dm9
				[233.08, 293.66, 349.23, 440.00, 523.25], # Bbmaj9
				[196.00, 261.63, 329.63, 440.00],         # C6/G
			]
			melody = [
				[0.0, 523.25], [0.8, 440.00], [1.6, 392.00],
				[2.4, 440.00], [3.6, 349.23], [4.2, 392.00],
				[4.8, 523.25], [5.6, 587.33], [6.4, 440.00],
				[7.2, 392.00], [8.0, 349.23], [8.8, 440.00],
			]
		"rainy_bakery", "bgm_rainy_cozy":
			# Warm dreamy Ebmaj9 -> Cm9 -> Abmaj9 -> Bb6 lo-fi Rhodes mood
			lp_cutoff = 1720.0
			melody_timbre = "rhodes"
			chords = [
				[155.56, 233.08, 293.66, 349.23, 392.00], # Ebmaj9
				[130.81, 196.00, 233.08, 293.66, 311.13], # Cm9
				[207.65, 261.63, 311.13, 392.00, 466.16], # Abmaj9
				[174.61, 233.08, 293.66, 392.00],         # Bb6/F
			]
			melody = [
				[0.0, 466.16], [0.6, 587.33], [1.2, 523.25], [1.8, 466.16],
				[2.4, 392.00], [3.2, 466.16], [4.0, 523.25],
				[4.8, 622.25], [5.4, 587.33], [6.0, 466.16], [6.6, 392.00],
				[7.2, 466.16], [8.0, 392.00], [8.8, 349.23],
			]
		"winter_hearth", "bgm_winter_bell":
			# Sparkling Dmaj9 -> Bm9 -> Gmaj9 -> A6 celesta bell waltz
			lp_cutoff = 2550.0
			melody_timbre = "celesta"
			chords = [
				[146.83, 220.00, 277.18, 329.63, 369.99], # Dmaj9
				[123.47, 185.00, 220.00, 277.18, 293.66], # Bm9
				[196.00, 246.94, 293.66, 369.99, 440.00], # Gmaj9
				[164.81, 220.00, 277.18, 369.99],         # A6/E
			]
			melody = [
				[0.0, 587.33], [0.4, 659.25], [0.8, 739.99], [1.6, 587.33],
				[2.4, 554.37], [3.2, 493.88], [4.0, 440.00],
				[4.8, 587.33], [5.6, 739.99], [6.4, 659.25],
				[7.2, 554.37], [8.0, 493.88], [8.8, 554.37],
			]
		"sunny_meadow":
			# Bright bouncy Gmaj9 -> Em9 -> Cmaj9 -> D6/9 marimba meadow walk
			lp_cutoff = 2480.0
			melody_timbre = "marimba"
			chords = [
				[196.00, 246.94, 293.66, 369.99, 440.00], # Gmaj9
				[164.81, 246.94, 293.66, 329.63, 392.00], # Em9
				[130.81, 196.00, 246.94, 293.66, 329.63], # Cmaj9
				[146.83, 220.00, 293.66, 369.99, 440.00], # D6/9
			]
			melody = [
				[0.0, 587.33], [0.4, 659.25], [0.8, 783.99], [1.2, 659.25], [1.8, 587.33],
				[2.4, 493.88], [3.0, 587.33], [3.6, 659.25], [4.2, 587.33],
				[4.8, 523.25], [5.4, 587.33], [6.0, 659.25], [6.6, 783.99],
				[7.2, 739.99], [7.8, 659.25], [8.4, 587.33], [9.0, 659.25],
			]
		"sunset_caramel":
			# Warm golden Amaj9 -> F#m9 -> Dmaj9 -> E13 caramel dusk cafe
			lp_cutoff = 1920.0
			melody_timbre = "rhodes"
			chords = [
				[110.00, 164.81, 207.65, 246.94, 277.18], # Amaj9
				[185.00, 220.00, 277.18, 329.63, 415.30], # F#m9
				[146.83, 220.00, 277.18, 329.63, 369.99], # Dmaj9
				[164.81, 207.65, 246.94, 293.66, 369.99], # E13
			]
			melody = [
				[0.0, 554.37], [0.8, 659.25], [1.4, 622.25], [2.0, 554.37],
				[2.4, 493.88], [3.2, 440.00], [4.0, 493.88],
				[4.8, 554.37], [5.6, 659.25], [6.4, 739.99],
				[7.2, 659.25], [8.0, 554.37], [8.8, 493.88],
			]
		"bgm_arcade_cute":
			# Playful pastel toy-piano & marimba Cmaj9 loop
			lp_cutoff = 2600.0
			melody_timbre = "marimba"
			chords = [
				[130.81, 196.00, 246.94, 293.66, 329.63], # Cmaj9
				[174.61, 220.00, 261.63, 329.63, 392.00], # Fmaj9
				[146.83, 220.00, 261.63, 329.63],         # Dm9
				[196.00, 246.94, 329.63, 392.00],         # G6
			]
			melody = [
				[0.0, 523.25], [0.4, 659.25], [0.8, 783.99], [1.2, 659.25], [1.6, 587.33], [2.0, 659.25],
				[2.4, 698.46], [2.8, 659.25], [3.2, 587.33], [3.6, 523.25], [4.0, 440.00],
				[4.8, 587.33], [5.2, 659.25], [5.6, 783.99], [6.0, 659.25], [6.4, 587.33],
				[7.2, 659.25], [7.6, 587.33], [8.0, 523.25], [8.8, 587.33],
			]
		_:
			# morning_sugar / spring daytime: Cmaj9 -> Am9 -> Fmaj9 -> G6/9 music-box & felt Rhodes
			lp_cutoff = 2250.0
			melody_timbre = "musicbox"
			chords = [
				[130.81, 196.00, 246.94, 293.66, 329.63], # Cmaj9
				[110.00, 196.00, 246.94, 261.63, 329.63], # Am9
				[174.61, 220.00, 261.63, 329.63, 392.00], # Fmaj9
				[196.00, 246.94, 293.66, 329.63, 440.00], # G6/9
			]
			melody = [
				[0.0, 523.25], [0.4, 587.33], [0.8, 659.25], [1.6, 783.99],
				[2.4, 659.25], [3.2, 587.33], [3.6, 523.25], [4.0, 440.00],
				[4.8, 523.25], [5.6, 659.25], [6.4, 587.33],
				[7.2, 493.88], [7.6, 587.33], [8.0, 659.25], [8.8, 587.33],
			]

	# 1) Soft felt electric-piano Major-9th arpeggiated chord bed (cyclic wrap)
	for bar_idx in range(chords.size()):
		var chord_notes: Array = chords[bar_idx]
		var bar_start: float = float(bar_idx) * bar_dur
		for n_idx in range(chord_notes.size()):
			var freq: float = float(chord_notes[n_idx])
			var onset: float = bar_start + float(n_idx) * 0.085 * t_scale
			var amp: float = 0.095 if n_idx == 0 else 0.062
			_mix_cyclic_rhodes_note(buf, total_samples, onset, bar_dur * 0.98, freq, amp, LOOP_SAMPLE_RATE)

	# 2) Delicate melody notes colored by track timbre (cyclic wrap)
	for m_item in melody:
		var onset: float = float(m_item[0]) * t_scale
		var freq: float = float(m_item[1])
		match melody_timbre:
			"rhodes":
				_mix_cyclic_rhodes_note(buf, total_samples, onset, 1.55 * t_scale, freq, 0.092, LOOP_SAMPLE_RATE)
			"marimba":
				_mix_cyclic_musicbox_note(buf, total_samples, onset, 0.95 * t_scale, freq * 0.5, 0.115, LOOP_SAMPLE_RATE)
				_mix_cyclic_musicbox_note(buf, total_samples, onset, 0.70 * t_scale, freq, 0.055, LOOP_SAMPLE_RATE)
			"celesta":
				_mix_cyclic_musicbox_note(buf, total_samples, onset, 1.75 * t_scale, freq, 0.095, LOOP_SAMPLE_RATE)
				_mix_cyclic_musicbox_note(buf, total_samples, onset + 0.015, 1.15 * t_scale, freq * 2.0, 0.032, LOOP_SAMPLE_RATE)
			"lullaby":
				_mix_cyclic_rhodes_note(buf, total_samples, onset, 1.95 * t_scale, freq, 0.080, LOOP_SAMPLE_RATE)
			_:
				_mix_cyclic_musicbox_note(buf, total_samples, onset, 1.45 * t_scale, freq, 0.095, LOOP_SAMPLE_RATE)

	# 3) Gentle double-pass warm low-pass filter + velvety soft saturation
	_apply_cyclic_lowpass(buf, lp_cutoff, LOOP_SAMPLE_RATE, 2)
	return _float_buf_to_wav(buf, LOOP_SAMPLE_RATE, true)


func _mix_cyclic_rhodes_note(buf: PackedFloat32Array, total_samples: int, start_sec: float, dur_sec: float, freq: float, amp: float, sr: int) -> void:
	var start_idx: int = int(start_sec * float(sr))
	var note_samples: int = mini(total_samples, int(dur_sec * float(sr)))
	var sr_f: float = float(sr)
	var ph_step: float = TAU * freq / sr_f
	var ph: float = 0.0
	var attack_s: float = 0.028

	for i in range(note_samples):
		var lt: float = float(i) / sr_f
		var env: float = (lt / attack_s) if lt < attack_s else exp(-(lt - attack_s) * 1.15)
		if i > note_samples - 320:
			env *= float(note_samples - i) / 320.0
		var tine_decay: float = exp(-lt * 4.0)
		var sample: float = amp * env * (0.80 * sin(ph) + 0.15 * tine_decay * sin(ph * 2.0) + 0.05 * tine_decay * sin(ph * 3.0))
		var idx: int = (start_idx + i) % total_samples
		buf[idx] += sample
		ph += ph_step


func _mix_cyclic_musicbox_note(buf: PackedFloat32Array, total_samples: int, start_sec: float, dur_sec: float, freq: float, amp: float, sr: int) -> void:
	var start_idx: int = int(start_sec * float(sr))
	var note_samples: int = mini(total_samples, int(dur_sec * float(sr)))
	var sr_f: float = float(sr)
	var ph_step: float = TAU * freq / sr_f
	var ph: float = 0.0
	var attack_s: float = 0.008

	for i in range(note_samples):
		var lt: float = float(i) / sr_f
		var env: float = (lt / attack_s) if lt < attack_s else exp(-(lt - attack_s) * 2.4)
		if i > note_samples - 240:
			env *= float(note_samples - i) / 240.0
		var bell_shimmer: float = exp(-lt * 7.5)
		var sample: float = amp * env * (0.76 * sin(ph) + 0.18 * bell_shimmer * sin(ph * 2.0) + 0.06 * bell_shimmer * sin(ph * 4.0))
		var idx: int = (start_idx + i) % total_samples
		buf[idx] += sample
		ph += ph_step


# ==============================================================================
# LAYER 2 PROCEDURAL ASMR AMBIENT SOUNDSCAPES
# ==============================================================================

func _synthesize_ambient_bed(bed_key: String) -> AudioStreamWAV:
	match bed_key:
		"rain_window":
			return _synthesize_rain_window_asmr()
		"wood_hearth":
			return _synthesize_wood_hearth_asmr()
		_:
			return _synthesize_sugar_pot_asmr()


func _synthesize_sugar_pot_asmr() -> AudioStreamWAV:
	# Soft warm caramel simmering murmur + gentle low-frequency bubble pops (4.0s cyclic)
	var dur: float = 4.0
	var total_samples: int = int(dur * float(LOOP_SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 44101

	# Soft simmering broth bed (heavily smoothed pink/brown noise)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(total_samples):
		var wn: float = local_rng.randf_range(-1.0, 1.0)
		lp1 += 0.045 * (wn - lp1)
		lp2 += 0.032 * (lp1 - lp2)
		var breath: float = 0.82 + 0.18 * sin(TAU * 0.5 * float(i) / float(LOOP_SAMPLE_RATE))
		buf[i] = lp2 * 0.42 * breath

	# 16 gentle organic low-frequency caramel bubble pops
	var sr_f: float = float(LOOP_SAMPLE_RATE)
	for _b in range(16):
		var start_idx: int = local_rng.randi_range(0, total_samples - 1)
		var pop_dur: float = local_rng.randf_range(0.038, 0.072)
		var pop_samples: int = int(pop_dur * sr_f)
		var f0: float = local_rng.randf_range(115.0, 185.0)
		var f1: float = f0 * local_rng.randf_range(1.75, 2.35)
		var pop_amp: float = local_rng.randf_range(0.07, 0.14)
		var ph: float = 0.0
		for j in range(pop_samples):
			var r: float = float(j) / maxf(1.0, float(pop_samples))
			var env: float = sin(PI * r) * exp(-r * 1.4)
			var freq: float = lerpf(f0, f1, r * r)
			ph += TAU * freq / sr_f
			var idx: int = (start_idx + j) % total_samples
			buf[idx] += sin(ph) * pop_amp * env

	_apply_cyclic_lowpass(buf, 820.0, LOOP_SAMPLE_RATE, 2)
	return _float_buf_to_wav(buf, LOOP_SAMPLE_RATE, true)


func _synthesize_rain_window_asmr() -> AudioStreamWAV:
	# Cozy gentle raindrop patter on a warm wooden window pane (4.0s cyclic)
	var dur: float = 4.0
	var total_samples: int = int(dur * float(LOOP_SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 44202

	# 3-pole pink noise rain hush
	var b0: float = 0.0
	var b1: float = 0.0
	var b2: float = 0.0
	for i in range(total_samples):
		var white: float = local_rng.randf_range(-1.0, 1.0)
		b0 = 0.99765 * b0 + white * 0.0990460
		b1 = 0.96300 * b1 + white * 0.2965164
		b2 = 0.57000 * b2 + white * 1.0526913
		var pink: float = (b0 + b1 + b2 + white * 0.1848) * 0.045
		var swell: float = 0.90 + 0.10 * sin(TAU * 0.25 * float(i) / float(LOOP_SAMPLE_RATE))
		buf[i] = pink * swell

	# 26 soft cozy window raindrop droplets
	var sr_f: float = float(LOOP_SAMPLE_RATE)
	for _d in range(26):
		var start_idx: int = local_rng.randi_range(0, total_samples - 1)
		var drop_dur: float = local_rng.randf_range(0.016, 0.032)
		var drop_samples: int = int(drop_dur * sr_f)
		var f0: float = local_rng.randf_range(480.0, 1080.0)
		var f1: float = f0 * local_rng.randf_range(1.18, 1.45)
		var amp: float = local_rng.randf_range(0.04, 0.095)
		var ph: float = 0.0
		for j in range(drop_samples):
			var r: float = float(j) / maxf(1.0, float(drop_samples))
			var env: float = sin(PI * minf(1.0, r * 3.0)) * exp(-r * 5.2)
			ph += TAU * lerpf(f0, f1, r) / sr_f
			var idx: int = (start_idx + j) % total_samples
			buf[idx] += sin(ph) * amp * env

	_apply_cyclic_lowpass(buf, 1450.0, LOOP_SAMPLE_RATE, 2)
	return _float_buf_to_wav(buf, LOOP_SAMPLE_RATE, true)


func _synthesize_wood_hearth_asmr() -> AudioStreamWAV:
	# Cozy warm night fireplace ember glow + subtle pinewood crackle pops (4.0s cyclic)
	var dur: float = 4.0
	var total_samples: int = int(dur * float(LOOP_SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 44303

	# Deep warm hearth rumble
	var r1: float = 0.0
	var r2: float = 0.0
	for i in range(total_samples):
		var wn: float = local_rng.randf_range(-1.0, 1.0)
		r1 += 0.025 * (wn - r1)
		r2 += 0.018 * (r1 - r2)
		var flicker: float = 0.85 + 0.15 * sin(TAU * 0.75 * float(i) / float(LOOP_SAMPLE_RATE))
		buf[i] = r2 * 0.58 * flicker

	# 18 delicate soft wood crackle snaps
	var sr_f: float = float(LOOP_SAMPLE_RATE)
	for _c in range(18):
		var start_idx: int = local_rng.randi_range(0, total_samples - 1)
		var snap_samples: int = local_rng.randi_range(60, 165)
		var amp: float = local_rng.randf_range(0.06, 0.14)
		var tone_f: float = local_rng.randf_range(900.0, 1950.0)
		var ph: float = 0.0
		for j in range(snap_samples):
			var r: float = float(j) / maxf(1.0, float(snap_samples))
			var env: float = exp(-r * 7.5)
			ph += TAU * tone_f / sr_f
			var crack: float = (0.55 * local_rng.randf_range(-1.0, 1.0) + 0.45 * sin(ph)) * amp * env
			var idx: int = (start_idx + j) % total_samples
			buf[idx] += crack

	_apply_cyclic_lowpass(buf, 1900.0, LOOP_SAMPLE_RATE, 1)
	return _float_buf_to_wav(buf, LOOP_SAMPLE_RATE, true)


# ==============================================================================
# LAYER 3 PROCEDURAL FOLEY SFX PRESETS
# ==============================================================================

func _synthesize_preset(preset: String, pitch_mult: float) -> AudioStreamWAV:
	match preset:
		"click":
			return _render_wooden_click(pitch_mult)
		"pop_open":
			return _render_bubble_pair(true, pitch_mult)
		"pop_close":
			return _render_bubble_pair(false, pitch_mult)
		"pop":
			return _render_chirp(360.0 * pitch_mult, 640.0 * pitch_mult, 0.095, 0.34)
		"coin", "coin_drop":
			return _render_notes([
				{"f": 659.25 * pitch_mult, "start": 0.0, "dur": 0.11, "amp": 0.28, "wave": "bell"},
				{"f": 987.77 * pitch_mult, "start": 0.055, "dur": 0.17, "amp": 0.30, "wave": "bell"},
				{"f": 1318.51 * pitch_mult, "start": 0.105, "dur": 0.16, "amp": 0.18, "wave": "bell"},
			], 0.27)
		"star_gliss", "reward", "gacha_roll":
			return _render_notes([
				{"f": 523.25 * pitch_mult, "start": 0.00, "dur": 0.18, "amp": 0.20, "wave": "bell"},
				{"f": 659.25 * pitch_mult, "start": 0.04, "dur": 0.18, "amp": 0.21, "wave": "bell"},
				{"f": 783.99 * pitch_mult, "start": 0.08, "dur": 0.20, "amp": 0.22, "wave": "bell"},
				{"f": 987.77 * pitch_mult, "start": 0.12, "dur": 0.22, "amp": 0.23, "wave": "bell"},
				{"f": 1174.66 * pitch_mult, "start": 0.16, "dur": 0.24, "amp": 0.24, "wave": "bell"},
				{"f": 1567.98 * pitch_mult, "start": 0.20, "dur": 0.28, "amp": 0.20, "wave": "bell"},
			], 0.50)
		"candy_pop":
			return _render_candy_pop(pitch_mult)
		"candy_slice":
			return _render_candy_slice(pitch_mult)
		"water_pour":
			return _render_water_pour(pitch_mult)
		"bake_scrub":
			return _render_bake_scrub(pitch_mult)
		"shutter", "camera_shutter":
			return _render_shutter(pitch_mult)
		"bunny_squeak":
			return _render_bunny_squeak(pitch_mult)
		"build":
			return _render_build(pitch_mult)
		"upgrade":
			return _render_notes([
				{"f": 523.25 * pitch_mult, "start": 0.0, "dur": 0.11, "amp": 0.26, "wave": "marimba"},
				{"f": 659.25 * pitch_mult, "start": 0.06, "dur": 0.12, "amp": 0.28, "wave": "marimba"},
				{"f": 783.99 * pitch_mult, "start": 0.12, "dur": 0.18, "amp": 0.30, "wave": "bell"},
			], 0.31)
		"unlock":
			return _render_notes([
				{"f": 523.25 * pitch_mult, "start": 0.0, "dur": 0.14, "amp": 0.26, "wave": "bell"},
				{"f": 659.25 * pitch_mult, "start": 0.075, "dur": 0.14, "amp": 0.27, "wave": "bell"},
				{"f": 783.99 * pitch_mult, "start": 0.15, "dur": 0.16, "amp": 0.28, "wave": "bell"},
				{"f": 987.77 * pitch_mult, "start": 0.225, "dur": 0.18, "amp": 0.26, "wave": "bell"},
				{"f": 1046.50 * pitch_mult, "start": 0.30, "dur": 0.26, "amp": 0.30, "wave": "bell"},
			], 0.58)
		"sparkle":
			return _render_notes([
				{"f": 880.00 * pitch_mult, "start": 0.0, "dur": 0.13, "amp": 0.22, "wave": "bell"},
				{"f": 1108.73 * pitch_mult, "start": 0.05, "dur": 0.14, "amp": 0.23, "wave": "bell"},
				{"f": 1318.51 * pitch_mult, "start": 0.10, "dur": 0.16, "amp": 0.24, "wave": "bell"},
				{"f": 1760.00 * pitch_mult, "start": 0.15, "dur": 0.22, "amp": 0.20, "wave": "bell"},
			], 0.39)
		"event":
			return _render_notes([
				{"f": 783.99 * pitch_mult, "start": 0.0, "dur": 0.15, "amp": 0.26, "wave": "bell"},
				{"f": 659.25 * pitch_mult, "start": 0.10, "dur": 0.19, "amp": 0.24, "wave": "bell"},
			], 0.30)
		"tray_sell":
			return _render_tray_sell(pitch_mult)
		"fish_splash":
			return _render_fish_splash(pitch_mult)
		"claw_grab":
			return _render_claw_grab(pitch_mult)
		"gift_open":
			return _render_gift_open(pitch_mult)
		"fever_on":
			return _render_fever_on(pitch_mult)
		"error":
			return _render_notes([
				{"f": 277.18 * pitch_mult, "start": 0.0, "dur": 0.07, "amp": 0.24, "wave": "marimba"},
				{"f": 220.00 * pitch_mult, "start": 0.065, "dur": 0.10, "amp": 0.22, "wave": "marimba"},
			], 0.17)
		_:
			return _render_wooden_click(pitch_mult)


func _render_pentatonic_chime(freq: float, step_idx: int) -> AudioStreamWAV:
	# Crisp ascending marimba + bell sparkle for Hold-to-Upgrade rapid leveling
	var total_dur: float = 0.19
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var shimmer_amt: float = lerpf(0.14, 0.28, float(step_idx) / 7.0)
	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var env: float = _pluck_env(t, total_dur)
		var ph: float = TAU * freq * t
		var tri: float = (2.0 / PI) * asin(sin(ph))
		var body: float = 0.64 * sin(ph) + 0.22 * tri
		var bell: float = shimmer_amt * exp(-t * 14.0) * (0.7 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0))
		buf[i] = 0.34 * env * (body + bell)
	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_tray_sell(pitch_mult: float) -> AudioStreamWAV:
	# Warm ceramic saucer tap + bright cheerful twin coin-bell chime
	var total_dur: float = 0.26
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		if t < 0.032:
			var ce: float = exp(-t * 110.0)
			mix += 0.22 * ce * (sin(TAU * 1820.0 * pitch_mult * t) + 0.45 * sin(TAU * 2740.0 * pitch_mult * t))
		if t >= 0.02 and t < 0.14:
			var lt1: float = t - 0.02
			var p1: float = TAU * 880.0 * pitch_mult * lt1
			mix += 0.24 * _pluck_env(lt1, 0.12) * (0.76 * sin(p1) + 0.24 * sin(p1 * 2.0))
		if t >= 0.075:
			var lt2: float = t - 0.075
			var p2: float = TAU * 1318.51 * pitch_mult * lt2
			mix += 0.28 * _pluck_env(lt2, 0.185) * (0.72 * sin(p2) + 0.20 * sin(p2 * 2.0) + 0.08 * sin(p2 * 3.0))
		buf[i] = mix
	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_fish_splash(pitch_mult: float) -> AudioStreamWAV:
	# Lively water plop + effervescent splash droplets + cheerful crystal ripple
	var total_dur: float = 0.36
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 88109
	var lp: float = 0.0
	var hp: float = 0.0
	var plop_ph: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		# Rising water plop (0..110ms)
		if t < 0.11:
			var r: float = t / 0.11
			var freq: float = lerpf(240.0 * pitch_mult, 690.0 * pitch_mult, r * r)
			plop_ph += TAU * freq / sr_f
			mix += 0.30 * sin(PI * r) * sin(plop_ph)
		# Soft sparkling splash spray (30..290ms)
		if t >= 0.03 and t < 0.29:
			var r2: float = (t - 0.03) / 0.26
			var wn: float = local_rng.randf_range(-1.0, 1.0)
			lp += 0.28 * (wn - lp)
			var bp: float = lp - hp
			hp += 0.06 * (lp - hp)
			mix += bp * 0.42 * sin(PI * r2) * exp(-r2 * 1.4)
		buf[i] = mix

	# 4 tiny bubbly droplets dancing out of the pond
	var drops: Array = [
		[0.09, 0.055, 580.0, 960.0, 0.16],
		[0.145, 0.060, 720.0, 1180.0, 0.15],
		[0.20, 0.065, 840.0, 1320.0, 0.13],
		[0.255, 0.075, 980.0, 1480.0, 0.11],
	]
	for d_item in drops:
		var start_idx: int = int(float(d_item[0]) * sr_f)
		var d_samples: int = int(float(d_item[1]) * sr_f)
		var f0: float = float(d_item[2]) * pitch_mult
		var f1: float = float(d_item[3]) * pitch_mult
		var amp: float = float(d_item[4])
		var ph: float = 0.0
		for j in range(d_samples):
			if start_idx + j >= total_samples:
				break
			var r: float = float(j) / maxf(1.0, float(d_samples))
			ph += TAU * lerpf(f0, f1, r) / sr_f
			buf[start_idx + j] += sin(ph) * amp * sin(PI * r)

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_claw_grab(pitch_mult: float) -> AudioStreamWAV:
	# Cute pastel arcade crane mechanical click-whirr + rubbery capsule grip pop
	var total_dur: float = 0.24
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var whirr_ph: float = 0.0
	var pop_ph: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		# Soft servo motor step whirr (0..130ms)
		if t < 0.13:
			var r: float = t / 0.13
			whirr_ph += TAU * lerpf(260.0 * pitch_mult, 390.0 * pitch_mult, r) / sr_f
			var env: float = sin(PI * r)
			var step_mod: float = 0.72 + 0.28 * sin(TAU * 42.0 * t)
			mix += 0.16 * env * step_mod * (0.7 * sin(whirr_ph) + 0.3 * sin(whirr_ph * 2.0))
		# Crisp pincer snap click (105..140ms)
		if t >= 0.105 and t < 0.145:
			var lt: float = t - 0.105
			mix += 0.24 * exp(-lt * 85.0) * sin(TAU * 1120.0 * pitch_mult * lt)
		# Rubbery plush grip confirmation pop (125..235ms)
		if t >= 0.125:
			var r2: float = (t - 0.125) / 0.115
			pop_ph += TAU * lerpf(320.0 * pitch_mult, 620.0 * pitch_mult, r2) / sr_f
			mix += 0.26 * sin(PI * clampf(r2, 0.0, 1.0)) * sin(pop_ph)
		buf[i] = mix

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_gift_open(pitch_mult: float) -> AudioStreamWAV:
	# Ribbon unwrap breath + joyful 4-note celesta gift sparkle fanfare
	var total_dur: float = 0.44
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 88404
	var lp: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		if t < 0.09:
			var r: float = t / 0.09
			lp += 0.25 * (local_rng.randf_range(-1.0, 1.0) - lp)
			buf[i] += lp * 0.24 * sin(PI * r)

	var notes: Array = [
		[0.04, 0.16, 587.33, 0.22],
		[0.10, 0.17, 739.99, 0.24],
		[0.16, 0.19, 880.00, 0.26],
		[0.22, 0.22, 1174.66, 0.28],
	]
	for n_item in notes:
		var start_idx: int = int(float(n_item[0]) * sr_f)
		var dur: float = float(n_item[1])
		var end_idx: int = mini(total_samples, int((float(n_item[0]) + dur) * sr_f))
		var freq: float = float(n_item[2]) * pitch_mult
		var amp: float = float(n_item[3])
		for j in range(start_idx, end_idx):
			var lt: float = float(j - start_idx) / sr_f
			var ph: float = TAU * freq * lt
			buf[j] += amp * _pluck_env(lt, dur) * (0.72 * sin(ph) + 0.20 * sin(ph * 2.0) + 0.08 * sin(ph * 3.0))

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_fever_on(pitch_mult: float) -> AudioStreamWAV:
	# Radiant uplifting Cmaj9 cooking-fever burst with sparkling bell shimmer
	return _render_notes([
		{"f": 523.25 * pitch_mult, "start": 0.00, "dur": 0.16, "amp": 0.24, "wave": "marimba"},
		{"f": 659.25 * pitch_mult, "start": 0.055, "dur": 0.17, "amp": 0.25, "wave": "bell"},
		{"f": 783.99 * pitch_mult, "start": 0.11, "dur": 0.19, "amp": 0.26, "wave": "bell"},
		{"f": 987.77 * pitch_mult, "start": 0.165, "dur": 0.22, "amp": 0.25, "wave": "bell"},
		{"f": 1046.50 * pitch_mult, "start": 0.22, "dur": 0.28, "amp": 0.28, "wave": "bell"},
		{"f": 1318.51 * pitch_mult, "start": 0.25, "dur": 0.26, "amp": 0.22, "wave": "bell"},
	], 0.54)


func _render_wooden_click(pitch_mult: float) -> AudioStreamWAV:
	# Warm wooden marimba tap with tiny soft woody transient
	var total_dur: float = 0.085
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var f_base: float = 523.25 * pitch_mult
	var sr_f: float = float(SAMPLE_RATE)

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var env: float = _pluck_env(t, total_dur)
		var ph: float = TAU * f_base * t
		var tri: float = (2.0 / PI) * asin(sin(ph))
		var knock: float = sin(TAU * f_base * 2.75 * t) * exp(-t * 95.0) * 0.22
		buf[i] = env * (0.24 * sin(ph) + 0.11 * tri) + knock

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_bubble_pair(is_open: bool, pitch_mult: float) -> AudioStreamWAV:
	# Paired ascending (pop_open) and reverse descending (pop_close) soap bubble pops
	var total_dur: float = 0.14 if is_open else 0.115
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var f0: float = (310.0 if is_open else 560.0) * pitch_mult
	var f1: float = (690.0 if is_open else 260.0) * pitch_mult
	var ph: float = 0.0
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 9001 if is_open else 9002
	var lp: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var r: float = clampf(t / total_dur, 0.0, 1.0)
		var curve: float = r * r if is_open else (1.0 - (1.0 - r) * (1.0 - r))
		var freq: float = lerpf(f0, f1, curve)
		ph += TAU * freq / sr_f
		var env: float = sin(PI * minf(1.0, r * 1.15)) * exp(-r * 2.2)
		# Delicate storybook page breath on open
		var rustle: float = 0.0
		if is_open and t < 0.045:
			lp += 0.22 * (local_rng.randf_range(-1.0, 1.0) - lp)
			rustle = lp * 0.12 * (1.0 - t / 0.045)
		buf[i] = 0.30 * env * (0.85 * sin(ph) + 0.15 * sin(ph * 2.0)) + rustle

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_candy_pop(pitch_mult: float) -> AudioStreamWAV:
	# Soft chewy sugar pop + tiny crystal candy sparkle tail
	var total_dur: float = 0.17
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var ph: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		if t < 0.105:
			var r: float = t / 0.105
			var freq: float = lerpf(290.0 * pitch_mult, 740.0 * pitch_mult, pow(r, 1.4))
			ph += TAU * freq / sr_f
			var env: float = sin(PI * r) * exp(-r * 1.8)
			mix += 0.32 * env * sin(ph)
		if t >= 0.055:
			var lt: float = t - 0.055
			var sp_env: float = _pluck_env(lt, 0.115)
			mix += 0.14 * sp_env * sin(TAU * 1318.51 * pitch_mult * lt)
		buf[i] = mix

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_candy_slice(pitch_mult: float) -> AudioStreamWAV:
	# Crisp soft swoosh + bright sugar crystal sparkle
	var total_dur: float = 0.20
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 77101
	var lp: float = 0.0
	var hp_prev: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		# Soft band-passed airy swoosh (0..110ms)
		if t < 0.11:
			var r: float = t / 0.11
			var wn: float = local_rng.randf_range(-1.0, 1.0)
			var alpha: float = lerpf(0.18, 0.52, r)
			lp += alpha * (wn - lp)
			var bp: float = lp - hp_prev
			hp_prev = lp * 0.72
			mix += bp * 0.42 * sin(PI * r)
		# Crisp bright sparkle chime (65..200ms)
		if t >= 0.065:
			var lt: float = t - 0.065
			var env: float = _pluck_env(lt, 0.135)
			mix += 0.22 * env * (0.75 * sin(TAU * 1396.91 * pitch_mult * lt) + 0.25 * sin(TAU * 2093.0 * pitch_mult * lt))
		buf[i] = mix

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_water_pour(pitch_mult: float) -> AudioStreamWAV:
	# Soft glass liquid glug-glug-glug pour
	var total_dur: float = 0.34
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 77202
	var lp: float = 0.0

	var glugs: Array = [
		[0.01, 0.085, 340.0, 620.0, 0.22],
		[0.10, 0.090, 410.0, 740.0, 0.24],
		[0.20, 0.105, 480.0, 860.0, 0.21],
	]
	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var wn: float = local_rng.randf_range(-1.0, 1.0)
		lp += 0.14 * (wn - lp)
		buf[i] = lp * 0.14 * sin(PI * clampf(t / total_dur, 0.0, 1.0))

	for g_item in glugs:
		var onset: float = float(g_item[0])
		var g_dur: float = float(g_item[1])
		var f0: float = float(g_item[2]) * pitch_mult
		var f1: float = float(g_item[3]) * pitch_mult
		var g_amp: float = float(g_item[4])
		var start_idx: int = int(onset * sr_f)
		var g_samples: int = int(g_dur * sr_f)
		var ph: float = 0.0
		for j in range(g_samples):
			if start_idx + j >= total_samples:
				break
			var r: float = float(j) / maxf(1.0, float(g_samples))
			ph += TAU * lerpf(f0, f1, r * r) / sr_f
			buf[start_idx + j] += sin(ph) * g_amp * sin(PI * r)

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_bake_scrub(pitch_mult: float) -> AudioStreamWAV:
	# Soft cozy whisk brush swishes in ceramic bowl
	var total_dur: float = 0.28
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 77303
	var lp: float = 0.0
	var lp_slow: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var wn: float = local_rng.randf_range(-1.0, 1.0)
		lp += 0.30 * (wn - lp)
		lp_slow += 0.08 * (lp - lp_slow)
		var brush_band: float = lp - lp_slow
		# Two gentle whisk strokes
		var stroke_env: float = absf(sin(TAU * 3.6 * t)) * sin(PI * clampf(t / total_dur, 0.0, 1.0))
		var ceramic_hum: float = 0.07 * sin(TAU * 420.0 * pitch_mult * t) * stroke_env
		buf[i] = brush_band * 0.48 * stroke_env + ceramic_hum

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_bunny_squeak(pitch_mult: float) -> AudioStreamWAV:
	# Ultra-cute warm soft plush bunny double-chirp (silky & rounded, never shrill)
	var total_dur: float = 0.21
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)

	var chirps: Array = [
		[0.00, 0.085, 640.0, 910.0, 740.0, 0.25],
		[0.105, 0.095, 720.0, 1020.0, 820.0, 0.22],
	]
	for c_item in chirps:
		var onset: float = float(c_item[0])
		var c_dur: float = float(c_item[1])
		var f_start: float = float(c_item[2]) * pitch_mult
		var f_peak: float = float(c_item[3]) * pitch_mult
		var f_end: float = float(c_item[4]) * pitch_mult
		var c_amp: float = float(c_item[5])
		var start_idx: int = int(onset * sr_f)
		var c_samples: int = int(c_dur * sr_f)
		var ph: float = 0.0
		for j in range(c_samples):
			if start_idx + j >= total_samples:
				break
			var r: float = float(j) / maxf(1.0, float(c_samples))
			var freq: float = lerpf(f_start, f_peak, r / 0.55) if r < 0.55 else lerpf(f_peak, f_end, (r - 0.55) / 0.45)
			ph += TAU * freq / sr_f
			var env: float = sin(PI * r) * (0.85 + 0.15 * sin(PI * r))
			buf[start_idx + j] += c_amp * env * (0.84 * sin(ph) + 0.16 * sin(ph * 2.0))

	_apply_cyclic_lowpass(buf, 2400.0, SAMPLE_RATE, 1)
	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_build(pitch_mult: float) -> AudioStreamWAV:
	# Cozy warm wooden thump + cheerful 2-note marimba confirm
	var total_dur: float = 0.24
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var thump_ph: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		if t < 0.075:
			var r: float = t / 0.075
			thump_ph += TAU * lerpf(190.0 * pitch_mult, 95.0 * pitch_mult, r) / sr_f
			mix += 0.30 * exp(-r * 5.0) * sin(thump_ph)
		if t >= 0.045 and t < 0.165:
			var lt: float = t - 0.045
			mix += 0.24 * _pluck_env(lt, 0.12) * sin(TAU * 523.25 * pitch_mult * lt)
		if t >= 0.105:
			var lt2: float = t - 0.105
			mix += 0.28 * _pluck_env(lt2, 0.135) * (0.78 * sin(TAU * 783.99 * pitch_mult * lt2) + 0.22 * sin(TAU * 1567.98 * pitch_mult * lt2))
		buf[i] = mix

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_shutter(pitch_mult: float) -> AudioStreamWAV:
	# Crisp vintage Polaroid shutter click + gentle film-eject motor whirr + cute sparkle ding
	var total_dur: float = 0.30
	var total_samples: int = int(total_dur * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var local_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	local_rng.seed = 202607
	var lp: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var mix: float = 0.0
		# Crisp mechanical leaf-shutter click (0..28ms)
		if t < 0.028:
			var n_env: float = 1.0 - t / 0.028
			mix += local_rng.randf_range(-1.0, 1.0) * 0.24 * n_env * n_env
			mix += 0.18 * n_env * sin(TAU * 1850.0 * t)
		# Gentle Polaroid film wind / paper slide whirr (35..220ms)
		if t >= 0.035 and t < 0.22:
			var r: float = (t - 0.035) / 0.185
			var wn: float = local_rng.randf_range(-1.0, 1.0)
			lp += 0.25 * (wn - lp)
			var whirr_env: float = sin(PI * r)
			var motor: float = 0.06 * sin(TAU * lerpf(210.0, 265.0, r) * t)
			mix += (lp * 0.15 + motor) * whirr_env
		# Cute warm bright Polaroid chime (110..300ms)
		if t >= 0.11:
			var lt: float = t - 0.11
			var env: float = _pluck_env(lt, 0.19)
			mix += 0.22 * env * (0.75 * sin(TAU * 1174.66 * pitch_mult * lt) + 0.25 * sin(TAU * 1760.0 * pitch_mult * lt))
		buf[i] = mix

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_notes(notes: Array, total_dur: float) -> AudioStreamWAV:
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)

	for n_v in notes:
		var n: Dictionary = n_v as Dictionary
		var start_t: float = float(n["start"])
		var dur: float = float(n["dur"])
		var freq: float = float(n["f"])
		var amp: float = float(n["amp"])
		var wave_type: String = str(n["wave"])
		var start_idx: int = maxi(0, int(start_t * sr_f))
		var end_idx: int = mini(total_samples, int((start_t + dur) * sr_f))
		for i in range(start_idx, end_idx):
			var lt: float = float(i - start_idx) / sr_f
			var env: float = _pluck_env(lt, dur)
			var ph: float = TAU * freq * lt
			if wave_type == "bell":
				buf[i] += amp * env * (0.72 * sin(ph) + 0.20 * sin(ph * 2.0) + 0.08 * sin(ph * 3.0))
			else:
				var tri: float = (2.0 / PI) * asin(sin(ph))
				buf[i] += amp * env * (0.68 * sin(ph) + 0.32 * tri)

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _render_chirp(f0: float, f1: float, total_dur: float, amp: float) -> AudioStreamWAV:
	var total_samples: int = maxi(64, int(total_dur * float(SAMPLE_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(total_samples)
	var sr_f: float = float(SAMPLE_RATE)
	var phase: float = 0.0

	for i in range(total_samples):
		var t: float = float(i) / sr_f
		var ratio: float = clampf(t / total_dur, 0.0, 1.0)
		var freq: float = lerpf(f0, f1, ratio)
		phase += TAU * freq / sr_f
		buf[i] = sin(phase) * amp * _pluck_env(t, total_dur)

	return _float_buf_to_wav(buf, SAMPLE_RATE, false)


func _pluck_env(t: float, dur: float) -> float:
	if t < 0.0 or t > dur:
		return 0.0
	var attack: float = minf(0.006, dur * 0.15)
	if t < attack and attack > 0.0:
		return t / attack
	var decay_ratio: float = (t - attack) / maxf(0.001, dur - attack)
	return exp(-decay_ratio * 4.5) * (1.0 - decay_ratio * 0.15)


func _apply_cyclic_lowpass(buf: PackedFloat32Array, cutoff_hz: float, sr: int, passes: int) -> void:
	var n: int = buf.size()
	if n < 8:
		return
	var omega: float = TAU * cutoff_hz
	var alpha: float = clampf(omega / (omega + float(sr)), 0.02, 0.95)
	for _p in range(passes):
		# Pre-warm filter from tail so cyclic loop boundary stays continuous
		var y: float = buf[n - 1]
		var prewarm: int = mini(64, n)
		for k in range(n - prewarm, n):
			y += alpha * (buf[k] - y)
		for i in range(n):
			y += alpha * (buf[i] - y)
			buf[i] = y


func _float_buf_to_wav(buf: PackedFloat32Array, sr: int, loop_forward: bool) -> AudioStreamWAV:
	var n: int = buf.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(n * 2)
	for i in range(n):
		# Soft warm analog limiter curve prevents any digital clipping
		var x: float = clampf(buf[i], -1.2, 1.2)
		var warm: float = clampf(x - 0.12 * x * x * x, -0.94, 0.94)
		var s16: int = clampi(int(round(warm * 32767.0)), -32768, 32767)
		pcm[i * 2] = s16 & 0xFF
		pcm[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = pcm
	if loop_forward and n > 64:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


# ==============================================================================
# SAVE / LOAD SERIALIZATION (100% Backwards Compatible)
# ==============================================================================

func serialize() -> Dictionary:
	return {
		"sfx_enabled": sfx_enabled,
		"bgm_enabled": bgm_enabled,
		"ambient_enabled": ambient_enabled,
		"voice_enabled": voice_enabled,
		"muted": muted,
		"sfx_volume_db": sfx_volume_db,
		"bgm_volume_db": bgm_volume_db,
		"ambient_volume_db": ambient_volume_db,
		"voice_volume_db": voice_volume_db,
		"channel_volumes": channel_volumes.duplicate(true),
		"active_bgm_track_id": active_bgm_track_id,
		"jukebox_auto_sync": jukebox_auto_sync,
	}


func deserialize(d: Dictionary) -> void:
	if d.is_empty():
		return
	sfx_enabled = bool(d.get("sfx_enabled", true))
	bgm_enabled = bool(d.get("bgm_enabled", true))
	ambient_enabled = bool(d.get("ambient_enabled", true))
	voice_enabled = bool(d.get("voice_enabled", true))
	muted = bool(d.get("muted", false))
	sfx_volume_db = float(d.get("sfx_volume_db", -4.0))
	bgm_volume_db = float(d.get("bgm_volume_db", -12.0))
	ambient_volume_db = float(d.get("ambient_volume_db", -18.0))
	voice_volume_db = float(d.get("voice_volume_db", -2.0))
	var ch_v: Variant = d.get("channel_volumes", {})
	if ch_v is Dictionary:
		var ch_d: Dictionary = ch_v as Dictionary
		for k in ["bgm", "cook_asmr", "rest_foley", "voice", "weather"]:
			if ch_d.has(k):
				channel_volumes[k] = clampf(float(ch_d[k]), 0.0, 1.0)
	active_bgm_track_id = _canonical_jukebox_track_id(str(d.get("active_bgm_track_id", "morning_sugar")))
	jukebox_auto_sync = bool(d.get("jukebox_auto_sync", true))
	_bgm_override_track = "" if jukebox_auto_sync else active_bgm_track_id

	if _bootstrapped:
		if muted:
			set_muted(true)
		else:
			if not bgm_enabled:
				stop_bgm()
			else:
				_sync_mood_soundscape(true)
			if not ambient_enabled:
				_stop_all_ambient()
			else:
				_update_ambient_layers(_last_season, _last_is_night, _last_weather)
			_apply_live_channel_gains()
	audio_settings_changed.emit()
