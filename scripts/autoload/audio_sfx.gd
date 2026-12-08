extends Node

## Commercial-Grade Audio Engine for NEON ABYSS:
## - Dedicated AudioServer buses: Master -> BGM (with dynamic LowPass Ducking), Ambience, SFX, UI
## - Dual-deck true Crossfade BGM (Title / Battle / Boss)
## - Seamless stereo looping Rain-Night Ambience + dynamic Low-SAN Eldritch Whisper/Heartbeat layer
## - Interruptible Railgun Charge Pitch-Ramp channel + Pitch-Escalating XP Pickup Streak
## - Mastered zero-latency WAV bank across all weapons, enemies, action combat, UI & flow stingers

const SAMPLE_RATE: float = 22050.0

const BUS_BGM := "BGM"
const BUS_AMBIENCE := "Ambience"
const BUS_SFX := "SFX"
const BUS_UI := "UI"
const SETTINGS_PATH := "user://audio_settings.cfg"

## BGM 曲目表：新增章节曲目只动这里，加载与测试共用同一份路径。
const BGM_PATHS: Dictionary = {
	"title": "res://assets/audio/bgm_title.mp3",
	"battle": "res://assets/audio/bgm_battle.mp3",
	"boss": "res://assets/audio/bgm_boss.mp3",
	"carcosa": "res://assets/audio/bgm_carcosa_theater.mp3",
	"boss_hastur": "res://assets/audio/bgm_hastur_act2.mp3",
}

## 章节专属音效键（缺文件时静音，不影响其他键）。
const CHAPTER_SFX_PATHS: Dictionary = {
	"hastur_slash": "res://assets/audio/sfx_hastur_slash.wav",
	"hastur_leap": "res://assets/audio/sfx_hastur_leap.wav",
	"puppeteer_thread": "res://assets/audio/sfx_puppeteer_thread.wav",
	"byakhee_dive": "res://assets/audio/sfx_byakhee_dive.wav",
	"spotlight_hum": "res://assets/audio/sfx_spotlight_hum.wav",
}

signal settings_changed()

var muted: bool = false
var master_volume: float = 1.0
var bgm_volume: float = 0.90
var sfx_volume: float = 0.80
var ambience_volume: float = 0.72
var _bgm_duck_db: float = 0.0

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_cursor: int = 0

var _bgm_a: AudioStreamPlayer = null
var _bgm_b: AudioStreamPlayer = null
var _bgm_active_is_a: bool = true
var _bgm_streams: Dictionary = {}
var _current_bgm_key: String = ""
var _bgm_tween: Tween = null
var _bgm_base_db: float = -3.6

var _amb_rain_player: AudioStreamPlayer = null
var _amb_madness_player: AudioStreamPlayer = null
var _amb_carcosa_player: AudioStreamPlayer = null
var _amb_rain_target_db: float = -13.0

var _charge_player: AudioStreamPlayer = null
var _charge_active: bool = false

var _bgm_lpf: AudioEffectLowPassFilter = null
var _duck_tween: Tween = null
var _is_ducked: bool = false

var _madness_level: float = 0.0
var _sfx_cache: Dictionary = {}
var _last_play_ms: Dictionary = {}

# XP pickup pitch escalation streak
var _xp_streak: int = 0
var _last_xp_ms: int = -9999

# Keys that route to the clean UI bus (unaffected by pause/upgrade ducking)
const _UI_BUS_KEYS: Dictionary = {
	"ui_click": true,
	"ui_hover": true,
	"level_up": true,
	"pick_cyber": true,
	"pick_eldritch": true,
	"wave_banner": true,
	"victory": true,
	"defeat": true,
}

# Per-SFX cooldown throttle (ms) to keep dense bullet-hell audio punchy & never clipping
const _SFX_COOLDOWN_MS: Dictionary = {
	"shoot": 48,
	"shotgun": 95,
	"drone_shot": 85,
	"katana_slash": 65,
	"katana_deflect": 55,
	"hit": 38,
	"crit_hit": 48,
	"kill": 55,
	"heavy_kill": 90,
	"explosion": 80,
	"enemy_shoot": 115,
	"hazard_warn": 140,
	"graze": 70,
	"pickup": 38,
	"pickup_xp": 38,
	"pickup_hp": 60,
	"pickup_san": 60,
	"footstep": 150,
	"ui_hover": 55,
	"ui_click": 40,
	"tentacle": 80,
}

# Per-SFX balanced gain & pitch tuning over BGM + Ambience
const _SFX_TUNING: Dictionary = {
	# Primary & Support Weapons
	"shoot": {"pitch": 1.04, "db": -5.5},
	"shotgun": {"pitch": 1.0, "db": -2.0},
	"laser": {"pitch": 1.0, "db": -1.5},
	"rail_charge": {"pitch": 1.0, "db": -6.5},
	"katana_slash": {"pitch": 1.04, "db": -2.5},
	"katana_deflect": {"pitch": 1.02, "db": -2.0},
	"drone_shot": {"pitch": 1.05, "db": -13.5},
	"tentacle": {"pitch": 1.0, "db": -3.5},
	# Hits, Kills & Explosions
	"hit": {"pitch": 1.04, "db": -8.5},
	"crit_hit": {"pitch": 1.02, "db": -2.5},
	"kill": {"pitch": 1.0, "db": -2.5},
	"heavy_kill": {"pitch": 1.0, "db": 0.5},
	"explosion": {"pitch": 1.0, "db": -2.5},
	# Enemy Attacks & Telegraphs
	"enemy_shoot": {"pitch": 1.0, "db": -12.5},
	"hazard_warn": {"pitch": 1.0, "db": -4.5},
	"boss_alarm": {"pitch": 0.98, "db": 1.0},
	# Protagonist Movement, Damage & States
	"dash": {"pitch": 1.05, "db": -4.0},
	"footstep": {"pitch": 1.0, "db": -17.5},
	"weapon_switch": {"pitch": 1.0, "db": -5.0},
	"graze": {"pitch": 1.02, "db": -5.5},
	"hurt": {"pitch": 1.0, "db": -1.0},
	"player_death": {"pitch": 1.0, "db": 0.5},
	# Action Combat System (Parry / Guard / Stagger / Execute / Iai / Slowmo / Overdrive)
	"parry": {"pitch": 1.0, "db": 1.0},
	"guard_block": {"pitch": 1.0, "db": -2.5},
	"execute": {"pitch": 1.0, "db": 1.5},
	"iai_slash": {"pitch": 1.02, "db": 0.5},
	"stagger_break": {"pitch": 1.0, "db": 0.5},
	"slowmo": {"pitch": 1.0, "db": -2.0},
	"overdrive": {"pitch": 1.0, "db": 0.5},
	"warn_parry": {"pitch": 1.0, "db": -4.5},
	"warn_unblock": {"pitch": 1.0, "db": -3.5},
	# Pickups
	"pickup": {"pitch": 1.0, "db": -8.0},
	"pickup_xp": {"pitch": 1.0, "db": -8.5},
	"pickup_hp": {"pitch": 1.0, "db": -4.5},
	"pickup_san": {"pitch": 1.0, "db": -4.5},
	# UI & Game Flow
	"ui_click": {"pitch": 1.0, "db": -6.5},
	"ui_hover": {"pitch": 1.0, "db": -14.5},
	"level_up": {"pitch": 1.0, "db": -1.5},
	"pick_cyber": {"pitch": 1.0, "db": -2.5},
	"pick_eldritch": {"pitch": 1.0, "db": -2.0},
	"wave_banner": {"pitch": 1.0, "db": -4.0},
	"victory": {"pitch": 1.0, "db": -0.5},
	"defeat": {"pitch": 1.0, "db": -0.5},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_setup_audio_buses()
	_load_audio_settings()
	_apply_bus_volumes()
	_setup_players()
	_build_fallback_sfx_bank()
	_load_canvas_audio_assets()


func _load_audio_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		master_volume = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
		bgm_volume = clampf(float(cfg.get_value("audio", "bgm", 0.90)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx", 0.80)), 0.0, 1.0)
		ambience_volume = clampf(float(cfg.get_value("audio", "ambience", 0.72)), 0.0, 1.0)
		muted = bool(cfg.get_value("audio", "muted", false))


func _save_audio_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "bgm", bgm_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "ambience", ambience_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_PATH)


func _lin_to_bus_db(v: float) -> float:
	if v <= 0.001:
		return -80.0
	return linear_to_db(clampf(v, 0.001, 1.25))


func _apply_bus_volumes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var m_idx: int = AudioServer.get_bus_index("Master")
	if m_idx >= 0:
		AudioServer.set_bus_volume_db(m_idx, _lin_to_bus_db(master_volume))
		AudioServer.set_bus_mute(m_idx, muted)
	var b_idx: int = AudioServer.get_bus_index(BUS_BGM)
	if b_idx >= 0:
		AudioServer.set_bus_volume_db(b_idx, _lin_to_bus_db(bgm_volume) + _bgm_duck_db)
		AudioServer.set_bus_mute(b_idx, bgm_volume <= 0.001)
	var s_idx: int = AudioServer.get_bus_index(BUS_SFX)
	if s_idx >= 0:
		AudioServer.set_bus_volume_db(s_idx, _lin_to_bus_db(sfx_volume))
		AudioServer.set_bus_mute(s_idx, sfx_volume <= 0.001)
	var u_idx: int = AudioServer.get_bus_index(BUS_UI)
	if u_idx >= 0:
		AudioServer.set_bus_volume_db(u_idx, _lin_to_bus_db(sfx_volume))
		AudioServer.set_bus_mute(u_idx, sfx_volume <= 0.001)
	var a_idx: int = AudioServer.get_bus_index(BUS_AMBIENCE)
	if a_idx >= 0:
		AudioServer.set_bus_volume_db(a_idx, _lin_to_bus_db(ambience_volume))
		AudioServer.set_bus_mute(a_idx, ambience_volume <= 0.001)


func set_master_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


func set_ambience_volume(v: float) -> void:
	ambience_volume = clampf(v, 0.0, 1.0)
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


func reset_audio_defaults() -> void:
	master_volume = 1.0
	bgm_volume = 0.90
	sfx_volume = 0.80
	ambience_volume = 0.72
	muted = false
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


func _setup_audio_buses() -> void:
	for bus_name in [BUS_BGM, BUS_AMBIENCE, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")

	var bgm_idx: int = AudioServer.get_bus_index(BUS_BGM)
	if bgm_idx >= 0:
		_bgm_lpf = AudioEffectLowPassFilter.new()
		_bgm_lpf.cutoff_hz = 20000.0
		_bgm_lpf.resonance = 0.5
		AudioServer.add_bus_effect(bgm_idx, _bgm_lpf)


func _setup_players() -> void:
	for i in range(24):
		var p := AudioStreamPlayer.new()
		p.bus = BUS_SFX
		p.volume_db = -6.0
		add_child(p)
		_sfx_players.append(p)

	for i in range(6):
		var u := AudioStreamPlayer.new()
		u.bus = BUS_UI
		u.volume_db = -6.0
		add_child(u)
		_ui_players.append(u)

	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.bus = BUS_BGM
	_bgm_a.volume_db = -40.0
	add_child(_bgm_a)

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.bus = BUS_BGM
	_bgm_b.volume_db = -40.0
	add_child(_bgm_b)

	_amb_rain_player = AudioStreamPlayer.new()
	_amb_rain_player.bus = BUS_AMBIENCE
	_amb_rain_player.volume_db = -40.0
	add_child(_amb_rain_player)

	_amb_madness_player = AudioStreamPlayer.new()
	_amb_madness_player.bus = BUS_AMBIENCE
	_amb_madness_player.volume_db = -50.0
	add_child(_amb_madness_player)

	_amb_carcosa_player = AudioStreamPlayer.new()
	_amb_carcosa_player.bus = BUS_AMBIENCE
	_amb_carcosa_player.volume_db = -60.0
	add_child(_amb_carcosa_player)

	_charge_player = AudioStreamPlayer.new()
	_charge_player.bus = BUS_SFX
	_charge_player.volume_db = -6.5
	add_child(_charge_player)


func _configure_wav_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch: int = 2 if wav.stereo else 1
		var total_frames: int = wav.data.size() / maxi(bytes_per_sample * ch, 1)
		wav.loop_end = total_frames


func _load_canvas_audio_assets() -> void:
	for k in BGM_PATHS.keys():
		var p: String = str(BGM_PATHS[k])
		if ResourceLoader.exists(p):
			var s := load(p) as AudioStreamMP3
			if s != null:
				s.loop = true
				_bgm_streams[k] = s

	if ResourceLoader.exists("res://assets/audio/amb_rain_cyber.wav"):
		var rain_s := load("res://assets/audio/amb_rain_cyber.wav") as AudioStream
		if rain_s != null:
			_configure_wav_loop(rain_s)
			_amb_rain_player.stream = rain_s

	if ResourceLoader.exists("res://assets/audio/amb_carcosa_dust.wav"):
		var dust_s := load("res://assets/audio/amb_carcosa_dust.wav") as AudioStream
		if dust_s != null:
			_configure_wav_loop(dust_s)
			_amb_carcosa_player.stream = dust_s

	if ResourceLoader.exists("res://assets/audio/amb_madness_whisper.wav"):
		var mad_s := load("res://assets/audio/amb_madness_whisper.wav") as AudioStream
		if mad_s != null:
			_configure_wav_loop(mad_s)
			_amb_madness_player.stream = mad_s

	var wav_map: Dictionary = {
		"shoot": "res://assets/audio/sfx_shoot.wav",
		"shotgun": "res://assets/audio/sfx_shotgun.wav",
		"laser": "res://assets/audio/sfx_laser.wav",
		"rail_charge": "res://assets/audio/sfx_rail_charge.wav",
		"katana_slash": "res://assets/audio/sfx_katana_slash.wav",
		"katana_deflect": "res://assets/audio/sfx_katana_deflect.wav",
		"drone_shot": "res://assets/audio/sfx_drone_shot.wav",
		"tentacle": "res://assets/audio/sfx_tentacle.wav",
		"hit": "res://assets/audio/sfx_hit.wav",
		"crit_hit": "res://assets/audio/sfx_crit.wav",
		"kill": "res://assets/audio/sfx_kill.wav",
		"heavy_kill": "res://assets/audio/sfx_heavy_kill.wav",
		"explosion": "res://assets/audio/sfx_explosion.wav",
		"enemy_shoot": "res://assets/audio/sfx_enemy_shoot.wav",
		"hazard_warn": "res://assets/audio/sfx_hazard_warn.wav",
		"boss_alarm": "res://assets/audio/sfx_boss_alarm.wav",
		"dash": "res://assets/audio/sfx_dash.wav",
		"footstep": "res://assets/audio/sfx_footstep.wav",
		"weapon_switch": "res://assets/audio/sfx_weapon_switch.wav",
		"graze": "res://assets/audio/sfx_graze.wav",
		"hurt": "res://assets/audio/sfx_hurt.wav",
		"player_death": "res://assets/audio/sfx_player_death.wav",
		"parry": "res://assets/audio/sfx_parry.wav",
		"guard_block": "res://assets/audio/sfx_guard_block.wav",
		"execute": "res://assets/audio/sfx_execute.wav",
		"iai_slash": "res://assets/audio/sfx_iai_slash.wav",
		"stagger_break": "res://assets/audio/sfx_stagger_break.wav",
		"slowmo": "res://assets/audio/sfx_slowmo.wav",
		"overdrive": "res://assets/audio/sfx_overdrive.wav",
		"warn_parry": "res://assets/audio/sfx_warn_parry.wav",
		"warn_unblock": "res://assets/audio/sfx_warn_unblock.wav",
		"pickup": "res://assets/audio/sfx_pickup_xp.wav",
		"pickup_xp": "res://assets/audio/sfx_pickup_xp.wav",
		"pickup_hp": "res://assets/audio/sfx_pickup_hp.wav",
		"pickup_san": "res://assets/audio/sfx_pickup_san.wav",
		"ui_click": "res://assets/audio/sfx_ui_click.wav",
		"ui_hover": "res://assets/audio/sfx_ui_hover.wav",
		"level_up": "res://assets/audio/sfx_level_up.wav",
		"pick_cyber": "res://assets/audio/sfx_pick_cyber.wav",
		"pick_eldritch": "res://assets/audio/sfx_pick_eldritch.wav",
		"wave_banner": "res://assets/audio/sfx_wave_banner.wav",
		"victory": "res://assets/audio/sfx_victory.wav",
		"defeat": "res://assets/audio/sfx_defeat.wav",
	}
	wav_map.merge(CHAPTER_SFX_PATHS)
	for key in wav_map.keys():
		var path: String = str(wav_map[key])
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_sfx_cache[key] = stream


# --- Dual-Deck Crossfade BGM ---

func _get_active_bgm_player() -> AudioStreamPlayer:
	return _bgm_a if _bgm_active_is_a else _bgm_b


func _get_inactive_bgm_player() -> AudioStreamPlayer:
	return _bgm_b if _bgm_active_is_a else _bgm_a


func start_bgm(track: String = "battle", fade_sec: float = 0.85) -> void:
	if DisplayServer.get_name() == "headless" or _bgm_a == null:
		return
	var target_stream: AudioStream = _bgm_streams.get(track, null)
	if target_stream == null:
		target_stream = _bgm_streams.get("battle", _bgm_streams.get("title", null))
	if target_stream == null:
		return

	var cur_player: AudioStreamPlayer = _get_active_bgm_player()
	if _current_bgm_key == track and cur_player.playing:
		return

	_current_bgm_key = track
	var target_db: float = -3.6
	match track:
		"title":
			target_db = -3.2
		"battle", "carcosa":
			target_db = -3.8
		"boss", "boss_hastur":
			target_db = -2.4
	_bgm_base_db = target_db

	var next_player: AudioStreamPlayer = _get_inactive_bgm_player()
	var old_player: AudioStreamPlayer = cur_player
	_bgm_active_is_a = not _bgm_active_is_a

	next_player.stream = target_stream
	next_player.volume_db = -36.0
	next_player.pitch_scale = lerpf(1.0, 0.965, _madness_level) if track != "title" else 1.0
	next_player.play()

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween()
	_bgm_tween.set_parallel(true)
	_bgm_tween.tween_property(next_player, "volume_db", target_db, maxf(fade_sec, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old_player.playing:
		_bgm_tween.tween_property(old_player, "volume_db", -42.0, maxf(fade_sec, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_bgm_tween.chain().tween_callback(func() -> void:
			if old_player != _get_active_bgm_player():
				old_player.stop()
		)


func start_title_bgm() -> void:
	set_menu_duck(false)
	set_madness(0.0)
	start_bgm("title", 0.9)
	start_ambience(true)


func switch_to_boss_bgm(track: String = "boss") -> void:
	start_bgm(track, 1.1)


func stop_bgm(fade_sec: float = 0.65) -> void:
	_current_bgm_key = ""
	stop_charge_loop()
	if _bgm_a == null:
		return
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if fade_sec <= 0.02:
		_bgm_a.stop()
		_bgm_b.stop()
		return
	_bgm_tween = create_tween()
	_bgm_tween.set_parallel(true)
	if _bgm_a.playing:
		_bgm_tween.tween_property(_bgm_a, "volume_db", -44.0, fade_sec)
	if _bgm_b.playing:
		_bgm_tween.tween_property(_bgm_b, "volume_db", -44.0, fade_sec)
	_bgm_tween.chain().tween_callback(func() -> void:
		if _current_bgm_key == "":
			_bgm_a.stop()
			_bgm_b.stop()
	)


# --- Rain Ambience & Dynamic Low-SAN Eldritch Layer ---

## 章节专属环境层（`ART-AUD-003`）：缺文件时静音，绝不回落成雨声。
func start_theme_ambience(theme_key: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var themed: AudioStreamPlayer = null
	if theme_key == "carcosa" and _amb_carcosa_player != null:
		themed = _amb_carcosa_player
	if _amb_rain_player != null and _amb_rain_player.playing:
		var tw := create_tween()
		tw.tween_property(_amb_rain_player, "volume_db", -60.0, 0.7)
		tw.tween_callback(_amb_rain_player.stop)
	if themed == null or themed.stream == null:
		return
	if not themed.playing:
		themed.volume_db = -36.0
		themed.play()
	var fade := create_tween()
	fade.tween_property(themed, "volume_db", -16.0, 1.1)


func start_ambience(is_title: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_amb_rain_target_db = -12.5 if is_title else -17.0
	if _amb_rain_player != null and _amb_rain_player.stream != null:
		if not _amb_rain_player.playing:
			_amb_rain_player.volume_db = -36.0
			_amb_rain_player.play()
		var tw := create_tween()
		tw.tween_property(_amb_rain_player, "volume_db", _amb_rain_target_db, 0.9)
	if _amb_madness_player != null and _amb_madness_player.stream != null:
		if not _amb_madness_player.playing:
			_amb_madness_player.volume_db = -54.0
			_amb_madness_player.play()


func set_madness(level: float) -> void:
	_madness_level = clampf(level, 0.0, 1.0)
	if DisplayServer.get_name() == "headless":
		return
	var active_bgm: AudioStreamPlayer = _get_active_bgm_player()
	if active_bgm != null and active_bgm.playing and _current_bgm_key != "title":
		active_bgm.pitch_scale = lerpf(1.0, 0.962, _madness_level)

	if _amb_madness_player != null and _amb_madness_player.stream != null:
		if _madness_level <= 0.08:
			_amb_madness_player.volume_db = -56.0
		else:
			if not _amb_madness_player.playing:
				_amb_madness_player.play()
			var t: float = clampf((_madness_level - 0.08) / 0.92, 0.0, 1.0)
			# Smooth curve: subtle whisper in FRACTURED, visceral heartbeat+drone in OVERDRIVE
			_amb_madness_player.volume_db = lerpf(-34.0, -11.5, pow(t, 1.25))
			_amb_madness_player.pitch_scale = lerpf(0.96, 1.08, t)


# --- Pause / Level-Up Ducking & LowPass Filter ---

func set_menu_duck(active: bool) -> void:
	if DisplayServer.get_name() == "headless" or _is_ducked == active:
		return
	_is_ducked = active
	var bgm_idx: int = AudioServer.get_bus_index(BUS_BGM)
	if bgm_idx < 0:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.set_parallel(true)
	var target_duck_db: float = -4.2 if active else 0.0
	var start_duck_db: float = _bgm_duck_db
	_duck_tween.tween_method(
		func(v: float) -> void:
			_bgm_duck_db = v
			_apply_bus_volumes(),
		start_duck_db,
		target_duck_db,
		0.28
	)
	if _bgm_lpf != null:
		var target_hz: float = 1400.0 if active else 20000.0
		_duck_tween.tween_property(_bgm_lpf, "cutoff_hz", target_hz, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# --- Interruptible Railgun Charge Channel ---

func start_charge_loop() -> void:
	if muted or DisplayServer.get_name() == "headless" or _charge_player == null:
		return
	if _charge_active and _charge_player.playing:
		return
	if not _sfx_cache.has("rail_charge"):
		return
	_charge_active = true
	_charge_player.stream = _sfx_cache["rail_charge"]
	_charge_player.pitch_scale = 0.90
	_charge_player.volume_db = -8.5
	_charge_player.play()


func update_charge_pitch(charge_ratio: float) -> void:
	if not _charge_active or _charge_player == null:
		return
	var r: float = clampf(charge_ratio, 0.0, 1.0)
	_charge_player.pitch_scale = lerpf(0.90, 1.46, r)
	_charge_player.volume_db = lerpf(-9.0, -3.5, r)


func stop_charge_loop() -> void:
	_charge_active = false
	if _charge_player != null and _charge_player.playing:
		_charge_player.stop()


# --- Core Playback API ---

func toggle_mute() -> bool:
	muted = not muted
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()
	return muted


func play(sfx_name: String, pitch_jitter: float = 0.08, vol_offset_db: float = 0.0) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	if not _sfx_cache.has(sfx_name):
		return

	var now_ms: int = Time.get_ticks_msec()
	var cd_ms: int = int(_SFX_COOLDOWN_MS.get(sfx_name, 0))
	if cd_ms > 0:
		var last_ms: int = int(_last_play_ms.get(sfx_name, -9999))
		if now_ms - last_ms < cd_ms:
			return
	_last_play_ms[sfx_name] = now_ms

	var tune: Dictionary = _SFX_TUNING.get(sfx_name, {"pitch": 1.0, "db": -6.0})
	var use_ui: bool = _UI_BUS_KEYS.has(sfx_name)
	var player: AudioStreamPlayer = null
	if use_ui and not _ui_players.is_empty():
		player = _ui_players[_ui_cursor]
		_ui_cursor = (_ui_cursor + 1) % _ui_players.size()
	elif not _sfx_players.is_empty():
		player = _sfx_players[_sfx_cursor]
		_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	if player == null:
		return

	player.stream = _sfx_cache[sfx_name]
	player.pitch_scale = maxf(0.45, float(tune["pitch"]) + randf_range(-pitch_jitter, pitch_jitter))
	player.volume_db = float(tune["db"]) + vol_offset_db
	player.play()


func play_ui(sfx_name: String, pitch_jitter: float = 0.03, vol_offset_db: float = 0.0) -> void:
	play(sfx_name, pitch_jitter, vol_offset_db)


func play_pickup(kind: String) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	match kind:
		"hp":
			play("pickup_hp", 0.04, 0.0)
		"san":
			play("pickup_san", 0.04, 0.0)
		_:
			var now_ms: int = Time.get_ticks_msec()
			if now_ms - _last_xp_ms <= 460:
				_xp_streak = mini(_xp_streak + 1, 9)
			else:
				_xp_streak = 0
			_last_xp_ms = now_ms
			var pitch_step: float = pow(1.059463, float(_xp_streak)) # Clean semitone escalation
			_play_pitched("pickup_xp", pitch_step, 0.02, 0.0)


func _play_pitched(sfx_name: String, base_pitch: float, pitch_jitter: float, vol_offset_db: float) -> void:
	if not _sfx_cache.has(sfx_name) or _sfx_players.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	var cd_ms: int = int(_SFX_COOLDOWN_MS.get(sfx_name, 0))
	if cd_ms > 0:
		var last_ms: int = int(_last_play_ms.get(sfx_name, -9999))
		if now_ms - last_ms < cd_ms:
			return
	_last_play_ms[sfx_name] = now_ms

	var tune: Dictionary = _SFX_TUNING.get(sfx_name, {"pitch": 1.0, "db": -6.0})
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = _sfx_cache[sfx_name]
	player.pitch_scale = maxf(0.45, base_pitch + randf_range(-pitch_jitter, pitch_jitter))
	player.volume_db = float(tune["db"]) + vol_offset_db
	player.play()


# --- Minimal Fallback Synthesis (only used if WAV files are missing) ---

func _build_fallback_sfx_bank() -> void:
	_sfx_cache["shoot"] = _make_wave(0.08, 760.0, 240.0, "saw", 0.34)
	_sfx_cache["shotgun"] = _make_wave(0.24, 240.0, 52.0, "noise_mix", 0.50)
	_sfx_cache["laser"] = _make_wave(0.28, 1240.0, 140.0, "square", 0.44)
	_sfx_cache["rail_charge"] = _make_wave(0.65, 220.0, 1420.0, "sine", 0.36)
	_sfx_cache["katana_slash"] = _make_wave(0.16, 1380.0, 280.0, "saw", 0.40)
	_sfx_cache["katana_deflect"] = _make_chord(0.18, [1480.0, 2217.0], 0.40)
	_sfx_cache["drone_shot"] = _make_wave(0.06, 1460.0, 820.0, "sine", 0.22)
	_sfx_cache["tentacle"] = _make_wave(0.22, 260.0, 82.0, "noise_mix", 0.44)
	_sfx_cache["hit"] = _make_wave(0.065, 360.0, 105.0, "square", 0.32)
	_sfx_cache["crit_hit"] = _make_wave(0.11, 1420.0, 320.0, "square", 0.42)
	_sfx_cache["kill"] = _make_wave(0.18, 520.0, 78.0, "noise_mix", 0.44)
	_sfx_cache["heavy_kill"] = _make_wave(0.32, 310.0, 44.0, "noise_mix", 0.56)
	_sfx_cache["explosion"] = _make_wave(0.30, 220.0, 42.0, "noise_mix", 0.50)
	_sfx_cache["enemy_shoot"] = _make_wave(0.10, 460.0, 190.0, "sine", 0.24)
	_sfx_cache["hazard_warn"] = _make_wave(0.18, 920.0, 1380.0, "square", 0.30)
	_sfx_cache["dash"] = _make_wave(0.14, 300.0, 1040.0, "sine", 0.36)
	_sfx_cache["footstep"] = _make_wave(0.05, 190.0, 90.0, "noise_mix", 0.18)
	_sfx_cache["weapon_switch"] = _make_wave(0.09, 640.0, 1180.0, "square", 0.28)
	_sfx_cache["hurt"] = _make_wave(0.26, 200.0, 52.0, "saw", 0.54)
	_sfx_cache["player_death"] = _make_wave(0.65, 340.0, 48.0, "saw", 0.50)
	_sfx_cache["graze"] = _make_wave(0.09, 1340.0, 1880.0, "sine", 0.28)
	_sfx_cache["pickup"] = _make_wave(0.10, 620.0, 1180.0, "sine", 0.24)
	_sfx_cache["pickup_xp"] = _make_wave(0.10, 620.0, 1180.0, "sine", 0.24)
	_sfx_cache["pickup_hp"] = _make_chord(0.18, [523.25, 783.99], 0.30)
	_sfx_cache["pickup_san"] = _make_chord(0.20, [440.0, 659.25, 987.77], 0.30)
	_sfx_cache["level_up"] = _make_chord(0.45, [293.66, 440.0, 587.33, 880.0], 0.38)
	_sfx_cache["pick_cyber"] = _make_chord(0.24, [587.33, 880.0], 0.34)
	_sfx_cache["pick_eldritch"] = _make_chord(0.32, [146.83, 220.0, 311.13], 0.38)
	_sfx_cache["wave_banner"] = _make_chord(0.28, [440.0, 659.25], 0.32)
	_sfx_cache["victory"] = _make_chord(0.85, [261.63, 329.63, 392.0, 523.25], 0.44)
	_sfx_cache["defeat"] = _make_chord(0.85, [196.0, 233.08, 293.66], 0.44)
	_sfx_cache["boss_alarm"] = _make_wave(0.65, 165.0, 120.0, "saw", 0.54)
	_sfx_cache["ui_click"] = _make_wave(0.05, 880.0, 660.0, "sine", 0.24)
	_sfx_cache["ui_hover"] = _make_wave(0.03, 1280.0, 1480.0, "sine", 0.16)
	_sfx_cache["parry"] = _make_chord(0.32, [1046.5, 1567.98, 2349.32, 3135.96], 0.52)
	_sfx_cache["guard_block"] = _make_wave(0.14, 520.0, 180.0, "square", 0.42)
	_sfx_cache["execute"] = _make_chord(0.38, [196.0, 587.33, 1174.66, 1760.0], 0.56)
	_sfx_cache["slowmo"] = _make_wave(0.34, 480.0, 95.0, "sine", 0.46)
	_sfx_cache["overdrive"] = _make_chord(0.55, [110.0, 220.0, 329.63, 659.25], 0.56)
	_sfx_cache["iai_slash"] = _make_wave(0.22, 1680.0, 260.0, "saw", 0.48)
	_sfx_cache["stagger_break"] = _make_chord(0.26, [440.0, 659.25, 1318.5], 0.44)
	_sfx_cache["warn_parry"] = _make_wave(0.11, 1480.0, 1980.0, "sine", 0.24)
	_sfx_cache["warn_unblock"] = _make_wave(0.16, 420.0, 220.0, "saw", 0.30)


func _make_wave(duration: float, f_start: float, f_end: float, wave_type: String, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(max(count - 1, 1))
		var freq: float = lerpf(f_start, f_end, t)
		phase += freq / SAMPLE_RATE
		var env: float = pow(1.0 - t, 1.8)
		var v: float = 0.0
		match wave_type:
			"sine":
				v = sin(phase * TAU)
			"square":
				v = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			"saw":
				v = fmod(phase, 1.0) * 2.0 - 1.0
			"noise_mix":
				v = sin(phase * TAU) * 0.55 + randf_range(-1.0, 1.0) * 0.45
		var sample_i16: int = clampi(int(v * env * gain * 32767.0), -32768, 32767)
		data[i * 2] = sample_i16 & 0xFF
		data[i * 2 + 1] = (sample_i16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.stereo = false
	wav.data = data
	return wav


func _make_chord(duration: float, freqs: Array, gain: float) -> AudioStreamWAV:
	var count: int = int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t: float = float(i) / float(max(count - 1, 1))
		var time_s: float = float(i) / SAMPLE_RATE
		var env: float = sin(minf(t * 8.0, 1.0) * PI * 0.5) * pow(1.0 - t, 1.3)
		var v: float = 0.0
		for f in freqs:
			v += sin(time_s * TAU * float(f))
		v /= float(max(freqs.size(), 1))
		var sample_i16: int = clampi(int(v * env * gain * 32767.0), -32768, 32767)
		data[i * 2] = sample_i16 & 0xFF
		data[i * 2 + 1] = (sample_i16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.stereo = false
	wav.data = data
	return wav
