extends Node

## Commercial-Grade Audio Engine for NEON ABYSS:
## - Dedicated AudioServer buses: Master -> BGM (with dynamic LowPass Ducking), Ambience, SFX, UI, Combat
## - Dynamic combat mixing: hero cues (parry / execution / boss / overdrive) duck BGM, ambience and
##   ordinary hits+pickups with a short attack, hold and smooth release, then the mix breathes back
## - Dual-deck true Crossfade BGM (Title / Battle / Boss)
## - Seamless stereo looping Rain-Night Ambience + dynamic Low-SAN Eldritch Whisper/Heartbeat layer
## - Interruptible Railgun Charge Pitch-Ramp channel + Pitch-Escalating XP Pickup Streak
## - Mastered zero-latency WAV bank across all weapons, enemies, action combat, UI & flow stingers

const SAMPLE_RATE: float = 22050.0

const BUS_BGM := "BGM"
const BUS_AMBIENCE := "Ambience"
const BUS_SFX := "SFX"
const BUS_UI := "UI"
## 战斗高优先级总线：弹反/处决/BOSS/超载走这里，普通命中与拾取留在 SFX 上，
## 于是"压低普通层"不会连英雄级 cue 一起压低。总线由 default_bus_layout.tres 静态声明
## （Web 单线程运行时 AudioServer.add_bus() 会打断 Master→destination，不能动态加）。
const BUS_COMBAT := "Combat"
const SETTINGS_PATH := "user://audio_settings.cfg"

## 三条独立发声池，互不抢占 voice。
const POOL_SFX := "sfx"
const POOL_UI := "ui"
const POOL_COMBAT := "combat"
const POOL_VOICES: Dictionary = {"sfx": 24, "ui": 6, "combat": 8}

## BGM 曲目表：加载与测试共用同一份路径。
const BGM_PATHS: Dictionary = {
	"title": "res://assets/audio/bgm_title.mp3",
	"battle": "res://assets/audio/bgm_battle.mp3",
	"boss": "res://assets/audio/bgm_boss.mp3",
}

signal settings_changed()

var muted: bool = false
var master_volume: float = 1.0
var bgm_volume: float = 0.90
var sfx_volume: float = 0.80
var ambience_volume: float = 0.72
## 菜单/升级压低（原有）与战斗优先级压低（新增）分开累计，互不覆盖。
var _bgm_duck_db: float = 0.0
var _combat_duck: float = 0.0
var _combat_duck_tween: Tween = null
var _combat_bus: String = BUS_SFX
var _combat_bus_dedicated: bool = false

var _pools: Dictionary = {}
var _pool_keys: Dictionary = {}
var _pool_cursor: Dictionary = {}

# 轻斩三连段计数：由 call site 每次挥击调一次（不是每个被命中敌人一次）
var _slash_step: int = 0
var _last_slash_ms: int = -9999

## 每首曲一条常驻 deck：切曲只改音量，不在输入/切场路径上新建 playback。
## Web 单线程里 AudioStreamMP3 首次 play() 会同步解码整曲（实测 1.3-1.6s），
## 所以曲目在启动序列里用 `warmup_streams()` 预解码，之后 play() 只花 ~70ms。
const BGM_TRACK_DB: Dictionary = {"title": -3.2, "battle": -3.8, "boss": -2.4}
const BGM_SILENT_DB: float = -80.0
const BGM_IDLE_DB: float = -40.0
## 开局切曲最贵的一次是 battle 首次 play()（即使已预解码仍要 ~70-110ms）。
## 让 battle deck 预解码后保持静音循环，切场就只剩音量渐变，开局不再付这笔钱。
const BGM_WARM_TRACK: String = "battle"

var _bgm_decks: Dictionary = {}
var _bgm_streams: Dictionary = {}
var _current_bgm_key: String = ""
var _bgm_tween: Tween = null

var _amb_rain_player: AudioStreamPlayer = null
var _amb_madness_player: AudioStreamPlayer = null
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
	"pickup": 38,
	"pickup_xp": 38,
	"pickup_hp": 60,
	"pickup_san": 60,
	"footstep": 150,
	"ui_hover": 55,
	"ui_click": 40,
	"tentacle": 80,
	# 英雄级 cue：只防同帧/同链重复叠放，不拖慢响应
	"parry": 40,
	"execute": 90,
	"boss_alarm": 320,
	"overdrive": 240,
	"iai_slash": 60,
	"guard_block": 70,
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
	"hurt": {"pitch": 1.0, "db": -1.0},
	"player_death": {"pitch": 1.0, "db": 0.5},
	# Action Combat System (Parry / Guard / Stagger / Execute / Iai / Slowmo / Overdrive)
	"parry": {"pitch": 1.0, "db": 1.0},
	"guard_block": {"pitch": 1.0, "db": -2.5},
	"execute": {"pitch": 1.0, "db": 1.5},
	"iai_slash": {"pitch": 1.02, "db": 0.5},
	"stagger_break": {"pitch": 1.0, "db": 0.5},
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

# --- 动态战斗混音：优先级 / 限声 / 闪避式压低 ---

const PRIORITY_ACCENT: int = 1
const PRIORITY_HERO: int = 2

## 0 = 普通层（可被压低），1 = 战斗重音，2 = 英雄级（弹反/处决/BOSS/超载）。
## 只按音效名分级，调用点无需改签名即可获得新的混音层级与发声池。
const _CUE_PRIORITY: Dictionary = {
	"parry": PRIORITY_HERO,
	"execute": PRIORITY_HERO,
	"boss_alarm": PRIORITY_HERO,
	"overdrive": PRIORITY_HERO,
	"stagger_break": PRIORITY_ACCENT,
	"iai_slash": PRIORITY_ACCENT,
	"heavy_kill": PRIORITY_ACCENT,
	"guard_block": PRIORITY_ACCENT,
	# 注意：crit_hit 刻意留在普通层——暴击率高的 build 会每秒触发多次，
	# 每一下都压低 BGM 会变成持续泵动；暴击本身已比普通命中高 ~6 dB。
}

const VOICE_LIMIT_DEFAULT: int = 3
## 同类音效同时发声上限：英雄级更严格，避免同帧三四个弹反叠成糊墙。
const _VOICE_LIMIT: Dictionary = {
	"parry": 2,
	"execute": 2,
	"boss_alarm": 1,
	"overdrive": 1,
	"stagger_break": 2,
	"iai_slash": 2,
	"crit_hit": 2,
	"guard_block": 2,
	"katana_deflect": 2,
	"hit": 3,
}

## 压低深度（dB，以优先级满额时为准）与曲线时间。
const COMBAT_BGM_DUCK_DB: float = -5.0
const COMBAT_SFX_DUCK_DB: float = -2.8
const COMBAT_AMB_DUCK_DB: float = -3.2
const DUCK_ATTACK_SEC: float = 0.045
const DUCK_RELEASE_SEC: float = 0.55
const DUCK_HOLD_HERO: float = 0.34
const DUCK_HOLD_ACCENT: float = 0.10
const DUCK_AMOUNT_ACCENT: float = 0.42

## 轻斩三连段：窗口与 PlayerActor 的 `_combo_reset_timer`（0.62s）对齐。
## 一次挥击算一段，与命中几个敌人无关，因此第 2/3 段的声音是可预测的。
const SLASH_STEPS: int = 3
const SLASH_WINDOW_MS: int = 620


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_setup_audio_buses()
	_load_audio_settings()
	_apply_bus_volumes()
	_setup_players()
	_load_canvas_audio_assets()
	_build_fallback_sfx_bank()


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
	# 战斗压低只作用于可被淹没的层：BGM / 环境 / 普通 SFX。Combat 与 UI 保持原样。
	var duck: float = _combat_duck
	var b_idx: int = AudioServer.get_bus_index(BUS_BGM)
	if b_idx >= 0:
		AudioServer.set_bus_volume_db(b_idx, _lin_to_bus_db(bgm_volume) + _bgm_duck_db + COMBAT_BGM_DUCK_DB * duck)
		AudioServer.set_bus_mute(b_idx, bgm_volume <= 0.001)
	var s_idx: int = AudioServer.get_bus_index(BUS_SFX)
	if s_idx >= 0:
		var sfx_duck_db: float = COMBAT_SFX_DUCK_DB * duck if _combat_bus_dedicated else 0.0
		AudioServer.set_bus_volume_db(s_idx, _lin_to_bus_db(sfx_volume) + sfx_duck_db)
		AudioServer.set_bus_mute(s_idx, sfx_volume <= 0.001)
	var u_idx: int = AudioServer.get_bus_index(BUS_UI)
	if u_idx >= 0:
		AudioServer.set_bus_volume_db(u_idx, _lin_to_bus_db(sfx_volume))
		AudioServer.set_bus_mute(u_idx, sfx_volume <= 0.001)
	var a_idx: int = AudioServer.get_bus_index(BUS_AMBIENCE)
	if a_idx >= 0:
		AudioServer.set_bus_volume_db(a_idx, _lin_to_bus_db(ambience_volume) + COMBAT_AMB_DUCK_DB * duck)
		AudioServer.set_bus_mute(a_idx, ambience_volume <= 0.001)
	var c_idx: int = AudioServer.get_bus_index(BUS_COMBAT)
	if c_idx >= 0:
		AudioServer.set_bus_volume_db(c_idx, _lin_to_bus_db(sfx_volume))
		AudioServer.set_bus_mute(c_idx, sfx_volume <= 0.001)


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
	_reset_combat_duck()
	_stop_all_voices()
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()


## 总线由 `default_bus_layout.tres` 声明。Web 单线程下运行时 `AudioServer.add_bus()` 会打乱
## JS 侧总线数组并切断 Master→destination（godot#119026），所以这里只取布局里已有的低通。
func _setup_audio_buses() -> void:
	_combat_bus_dedicated = AudioServer.get_bus_index(BUS_COMBAT) >= 0
	_combat_bus = BUS_COMBAT if _combat_bus_dedicated else BUS_SFX
	if not _combat_bus_dedicated:
		push_warning("AudioSfx: default_bus_layout.tres 缺少 Combat 总线，英雄级 cue 回退到 SFX（不做普通层压低）")
	var bgm_idx: int = AudioServer.get_bus_index(BUS_BGM)
	if bgm_idx < 0 or AudioServer.get_bus_effect_count(bgm_idx) <= 0:
		push_error("AudioSfx: default_bus_layout.tres 缺少 BGM 总线或低通效果")
		return
	_bgm_lpf = AudioServer.get_bus_effect(bgm_idx, 0) as AudioEffectLowPassFilter


func _setup_players() -> void:
	for pool_name in POOL_VOICES.keys():
		var count: int = int(POOL_VOICES[pool_name])
		_pools[pool_name] = _make_voice_pool(_pool_bus(str(pool_name)), count)
		var keys: Array[String] = []
		keys.resize(count)
		keys.fill("")
		_pool_keys[pool_name] = keys
		_pool_cursor[pool_name] = 0

	for track_key in BGM_PATHS.keys():
		var deck := AudioStreamPlayer.new()
		deck.bus = BUS_BGM
		deck.volume_db = BGM_IDLE_DB
		add_child(deck)
		_bgm_decks[track_key] = deck

	_amb_rain_player = AudioStreamPlayer.new()
	_amb_rain_player.bus = BUS_AMBIENCE
	_amb_rain_player.volume_db = -40.0
	add_child(_amb_rain_player)

	_amb_madness_player = AudioStreamPlayer.new()
	_amb_madness_player.bus = BUS_AMBIENCE
	_amb_madness_player.volume_db = -50.0
	add_child(_amb_madness_player)

	_charge_player = AudioStreamPlayer.new()
	_charge_player.bus = BUS_SFX
	_charge_player.volume_db = -6.5
	add_child(_charge_player)


func _pool_bus(pool_name: String) -> String:
	match pool_name:
		"ui":
			return BUS_UI
		"combat":
			return _combat_bus
		_:
			return BUS_SFX


func _make_voice_pool(bus: String, count: int) -> Array[AudioStreamPlayer]:
	var players: Array[AudioStreamPlayer] = []
	for i in range(count):
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.volume_db = -6.0
		add_child(p)
		players.append(p)
	return players


func _configure_wav_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
		return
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
				var deck: AudioStreamPlayer = _bgm_decks.get(k, null) as AudioStreamPlayer
				if deck != null:
					deck.stream = s

	if ResourceLoader.exists("res://assets/audio/amb_rain_cyber.ogg"):
		var rain_s := load("res://assets/audio/amb_rain_cyber.ogg") as AudioStream
		if rain_s != null:
			_configure_wav_loop(rain_s)
			_amb_rain_player.stream = rain_s

	if ResourceLoader.exists("res://assets/audio/amb_madness_whisper.ogg"):
		var mad_s := load("res://assets/audio/amb_madness_whisper.ogg") as AudioStream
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
		"hurt": "res://assets/audio/sfx_hurt.wav",
		"player_death": "res://assets/audio/sfx_player_death.wav",
		"parry": "res://assets/audio/sfx_parry.wav",
		"guard_block": "res://assets/audio/sfx_guard_block.wav",
		"execute": "res://assets/audio/sfx_execute.wav",
		"iai_slash": "res://assets/audio/sfx_iai_slash.wav",
		"stagger_break": "res://assets/audio/sfx_stagger_break.wav",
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
	for key in wav_map.keys():
		var path: String = str(wav_map[key])
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_sfx_cache[key] = stream


# --- Per-Track BGM Decks (Crossfade + Warmup) ---

## 启动序列专用：把每首曲的 playback 建一次再丢掉，让引擎完成整曲解码；
## 之后真正的切曲只付 ~70ms 的 playback 创建成本，而不是 1.3-1.6s 解码。
func warmup_streams() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for track_key in _bgm_decks.keys():
		var deck: AudioStreamPlayer = _bgm_decks[track_key] as AudioStreamPlayer
		if deck.stream == null:
			continue
		deck.volume_db = BGM_SILENT_DB
		deck.play()
		if str(track_key) == BGM_WARM_TRACK:
			continue
		deck.stop()
		deck.volume_db = BGM_IDLE_DB
	for amb in [_amb_rain_player, _amb_madness_player]:
		var player: AudioStreamPlayer = amb as AudioStreamPlayer
		if player == null or player.stream == null:
			continue
		var previous_db: float = player.volume_db
		player.volume_db = BGM_SILENT_DB
		player.play()
		player.stop()
		player.volume_db = previous_db


func _deck_for_track(track: String) -> AudioStreamPlayer:
	var deck: AudioStreamPlayer = _bgm_decks.get(track, null) as AudioStreamPlayer
	if deck != null and deck.stream != null:
		return deck
	for fallback in ["battle", "title"]:
		var alt: AudioStreamPlayer = _bgm_decks.get(fallback, null) as AudioStreamPlayer
		if alt != null and alt.stream != null:
			return alt
	return null


func _active_deck() -> AudioStreamPlayer:
	return _bgm_decks.get(_current_bgm_key, null) as AudioStreamPlayer


func start_bgm(track: String = "battle", fade_sec: float = 0.85) -> void:
	if DisplayServer.get_name() == "headless" or _bgm_decks.is_empty():
		return
	var deck: AudioStreamPlayer = _deck_for_track(track)
	if deck == null:
		return
	var resolved_key: String = track
	if deck != _bgm_decks.get(track, null):
		for k in _bgm_decks.keys():
			if _bgm_decks[k] == deck:
				resolved_key = str(k)
				break
	if _current_bgm_key == resolved_key and deck.playing:
		return

	_current_bgm_key = resolved_key
	var target_db: float = float(BGM_TRACK_DB.get(resolved_key, -3.6))
	deck.pitch_scale = 1.0 if resolved_key == "title" else lerpf(1.0, 0.965, _madness_level)
	if not deck.playing:
		deck.volume_db = -36.0
		deck.play()

	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween()
	_bgm_tween.set_parallel(true)
	_bgm_tween.tween_property(deck, "volume_db", target_db, maxf(fade_sec, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for other_key in _bgm_decks.keys():
		var other: AudioStreamPlayer = _bgm_decks[other_key] as AudioStreamPlayer
		if str(other_key) == BGM_WARM_TRACK:
			if str(other_key) != resolved_key and other.playing:
				_bgm_tween.tween_property(other, "volume_db", BGM_SILENT_DB, maxf(fade_sec, 0.05))
			continue
		if str(other_key) == resolved_key:
			continue
		if other.playing:
			_bgm_tween.tween_property(other, "volume_db", -42.0, maxf(fade_sec, 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_bgm_tween.chain().tween_callback(_stop_inactive_decks)


func _stop_inactive_decks() -> void:
	for other_key in _bgm_decks.keys():
		if str(other_key) == _current_bgm_key:
			continue
		var other: AudioStreamPlayer = _bgm_decks[other_key] as AudioStreamPlayer
		if str(other_key) == BGM_WARM_TRACK:
			other.volume_db = BGM_SILENT_DB
			continue
		other.stop()
		other.volume_db = BGM_IDLE_DB


func start_title_bgm() -> void:
	set_menu_duck(false)
	set_madness(0.0)
	if OS.has_feature("web"):
		# Web 单线程：AudioWorklet driver 在首帧 process 后才就绪，推迟一帧避免静音
		_start_title_bgm_deferred.call_deferred()
		return
	start_bgm("title", 0.9)
	start_ambience(true)


func _start_title_bgm_deferred() -> void:
	start_bgm("title", 0.9)
	start_ambience(true)


func switch_to_boss_bgm(track: String = "boss") -> void:
	start_bgm(track, 1.1)


func stop_bgm(fade_sec: float = 0.65) -> void:
	_current_bgm_key = ""
	stop_charge_loop()
	if _bgm_decks.is_empty():
		return
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if fade_sec <= 0.02:
		for k in _bgm_decks.keys():
			if str(k) == BGM_WARM_TRACK:
				(_bgm_decks[k] as AudioStreamPlayer).volume_db = BGM_SILENT_DB
				continue
			(_bgm_decks[k] as AudioStreamPlayer).stop()
		return
	_bgm_tween = create_tween()
	_bgm_tween.set_parallel(true)
	for k in _bgm_decks.keys():
		var deck: AudioStreamPlayer = _bgm_decks[k] as AudioStreamPlayer
		if not deck.playing:
			continue
		if str(k) == BGM_WARM_TRACK:
			_bgm_tween.tween_property(deck, "volume_db", BGM_SILENT_DB, fade_sec)
			continue
		_bgm_tween.tween_property(deck, "volume_db", -44.0, fade_sec)
	_bgm_tween.chain().tween_callback(func() -> void:
		if _current_bgm_key != "":
			return
		for k in _bgm_decks.keys():
			if str(k) == BGM_WARM_TRACK:
				(_bgm_decks[k] as AudioStreamPlayer).volume_db = BGM_SILENT_DB
				continue
			(_bgm_decks[k] as AudioStreamPlayer).stop()
	)


# --- Rain Ambience & Dynamic Low-SAN Eldritch Layer ---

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
	var active_bgm: AudioStreamPlayer = _active_deck()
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


# --- 战斗优先级压低（闪避式：快压入 → 保持 → 平滑回弹） ---

## 每条英雄级 cue 都把压低量推到 amount 并刷新保持时间；连续触发只会延长保持，
## 不会让音量锯齿抖动（起点取当前值，恒为连续函数）。
func _kick_priority_duck(amount: float, hold_sec: float) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	var start_amount: float = _combat_duck
	if _combat_duck_tween != null and _combat_duck_tween.is_valid():
		_combat_duck_tween.kill()
	_combat_duck_tween = create_tween()
	var attack_sec: float = maxf(DUCK_ATTACK_SEC, DUCK_ATTACK_SEC * 2.0 * absf(amount - start_amount))
	_combat_duck_tween.tween_method(_set_combat_duck, start_amount, amount, attack_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_combat_duck_tween.tween_interval(maxf(hold_sec, 0.0))
	_combat_duck_tween.tween_method(_set_combat_duck, amount, 0.0, DUCK_RELEASE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_combat_duck(amount: float) -> void:
	_combat_duck = clampf(amount, 0.0, 1.0)
	_apply_bus_volumes()


## 立即归零压低量（静音/重置用），不做渐变。
func _reset_combat_duck() -> void:
	if _combat_duck_tween != null and _combat_duck_tween.is_valid():
		_combat_duck_tween.kill()
	_combat_duck_tween = null
	_combat_duck = 0.0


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
	if muted:
		# 静音时清掉压低状态，取消静音后混音不会停留在被压过的电平上
		_reset_combat_duck()
	_apply_bus_volumes()
	_save_audio_settings()
	settings_changed.emit()
	return muted


func play(sfx_name: String, pitch_jitter: float = 0.08, vol_offset_db: float = 0.0) -> void:
	if muted or DisplayServer.get_name() == "headless":
		return
	if not _sfx_cache.has(sfx_name):
		return
	var tier: int = int(_CUE_PRIORITY.get(sfx_name, 0))
	# 暂停中不再起新的战斗 cue；流程/菜单音（tier 0）照常。
	if tier > 0 and _tree_paused():
		return

	var now_ms: int = Time.get_ticks_msec()
	if not _cooldown_ready(sfx_name, now_ms):
		return
	_last_play_ms[sfx_name] = now_ms

	var pool_name: String = POOL_SFX
	if _UI_BUS_KEYS.has(sfx_name):
		pool_name = POOL_UI
	elif tier > 0:
		pool_name = POOL_COMBAT
	if not _emit_voice(pool_name, sfx_name, 1.0, pitch_jitter, vol_offset_db):
		return
	if tier > 0:
		var hero: bool = tier >= PRIORITY_HERO
		_kick_priority_duck(1.0 if hero else DUCK_AMOUNT_ACCENT, DUCK_HOLD_HERO if hero else DUCK_HOLD_ACCENT)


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
	var now_ms: int = Time.get_ticks_msec()
	if not _cooldown_ready(sfx_name, now_ms):
		return
	_last_play_ms[sfx_name] = now_ms
	_emit_voice(POOL_SFX, sfx_name, base_pitch, pitch_jitter, vol_offset_db)


# --- 发声池 / 限声 / 优先级调度 ---

func _tree_paused() -> bool:
	var tree := get_tree()
	return tree != null and tree.paused


func _cooldown_ready(sfx_name: String, now_ms: int) -> bool:
	var cd_ms: int = int(_SFX_COOLDOWN_MS.get(sfx_name, 0))
	if cd_ms <= 0:
		return true
	return now_ms - int(_last_play_ms.get(sfx_name, -9999)) >= cd_ms


func _next_slash_step(now_ms: int) -> int:
	if now_ms - _last_slash_ms > SLASH_WINDOW_MS:
		_slash_step = 1
	else:
		_slash_step = (_slash_step % SLASH_STEPS) + 1
	_last_slash_ms = now_ms
	return _slash_step


## 轻斩/重斩共用的命中收招音：**每次挥击调用一次**（`arena.perform_melee_slash` 里
## `hits_count > 0` 那一处），不要放进逐目标的伤害循环，也不要再额外 play("hit")。
## `slash_kind` 与 `perform_melee_slash()` 的参数同名同值："slash" / "heavy" / "iai" / "riposte"。
## 轻斩第 1/2 段递进升调，第三段自动换成金属泛音 + 压低重音，听感与 1/2 段区分。
## 返回本次落在第几段（0 = 未发声；重斩类固定返回 SLASH_STEPS）。
func play_melee_hit(slash_kind: String = "slash", vol_offset_db: float = 0.0) -> int:
	if muted or DisplayServer.get_name() == "headless":
		return 0
	if _tree_paused():
		return 0
	var now_ms: int = Time.get_ticks_msec()
	match slash_kind:
		"heavy", "iai", "riposte":
			# 重斩/居合/金光反击斩是独立收招，不参与轻斩连段计数。
			_slash_step = 0
			_last_slash_ms = now_ms
			var heavy_pitch: float = 0.94 if slash_kind == "heavy" else (1.10 if slash_kind == "iai" else 1.04)
			if not _emit_voice(POOL_COMBAT, "katana_deflect", heavy_pitch, 0.02, vol_offset_db + 1.0):
				return 0
			if slash_kind == "heavy":
				_emit_voice(POOL_COMBAT, "heavy_kill", 0.70, 0.02, vol_offset_db - 13.0)
			_kick_priority_duck(DUCK_AMOUNT_ACCENT, DUCK_HOLD_ACCENT)
			return SLASH_STEPS
		_:
			var step: int = _next_slash_step(now_ms)
			if step >= SLASH_STEPS:
				if not _emit_voice(POOL_COMBAT, "katana_deflect", 1.02, 0.02, vol_offset_db + 1.2):
					return 0
				_emit_voice(POOL_COMBAT, "hit", 1.16, 0.02, vol_offset_db - 2.0)
				_kick_priority_duck(DUCK_AMOUNT_ACCENT, DUCK_HOLD_ACCENT)
			elif not _emit_voice(POOL_SFX, "hit", 1.0 + 0.055 * float(step - 1), 0.02, vol_offset_db + 0.6 * float(step - 1)):
				return 0
			return step


## 在指定池里选一条 voice 并播放。返回 false 表示池/样本不可用。
func _emit_voice(pool_name: String, sfx_name: String, base_pitch: float, jitter: float, vol_offset_db: float) -> bool:
	if not _sfx_cache.has(sfx_name):
		return false
	if not _pools.has(pool_name):
		pool_name = POOL_SFX
	var players: Array = _pools.get(pool_name, [])
	if players.is_empty():
		return false
	var keys: Array = _pool_keys[pool_name]
	var idx: int = _claim_voice(players, keys, int(_pool_cursor.get(pool_name, 0)), sfx_name, int(_VOICE_LIMIT.get(sfx_name, VOICE_LIMIT_DEFAULT)))
	_pool_cursor[pool_name] = (idx + 1) % players.size()
	keys[idx] = sfx_name
	var tune: Dictionary = _SFX_TUNING.get(sfx_name, {"pitch": 1.0, "db": -6.0})
	var player: AudioStreamPlayer = players[idx]
	player.stream = _sfx_cache[sfx_name]
	player.pitch_scale = maxf(0.45, base_pitch * float(tune["pitch"]) + randf_range(-jitter, jitter))
	player.volume_db = float(tune["db"]) + vol_offset_db
	player.play()
	return true


## 同种音效限声：优先用空闲 voice，达上限时抢占本池最旧的同类 voice，
## 保证最新的关键 cue 一定被听到，同时不让同类声音叠成糊墙。
func _claim_voice(players: Array, keys: Array, start: int, key: String, limit: int) -> int:
	var count: int = players.size()
	if limit > 0 and _count_live(players, keys, key) >= limit:
		for i in range(count):
			if str(keys[i]) == key:
				return i
	for probe in range(count):
		var i: int = (start + probe) % count
		if not (players[i] as AudioStreamPlayer).playing:
			return i
	return start % count


func _count_live(players: Array, keys: Array, key: String) -> int:
	var live: int = 0
	for i in range(players.size()):
		if str(keys[i]) == key and (players[i] as AudioStreamPlayer).playing:
			live += 1
	return live


func _stop_all_voices() -> void:
	for pool_name in _pools.keys():
		var players: Array = _pools[pool_name]
		for player in players:
			(player as AudioStreamPlayer).stop()
		var keys: Array = _pool_keys[pool_name]
		for i in range(keys.size()):
			keys[i] = ""
		_pool_cursor[pool_name] = 0
	_last_play_ms.clear()
	_xp_streak = 0
	_last_xp_ms = -9999
	_slash_step = 0
	_last_slash_ms = -9999


# --- Minimal Fallback Synthesis (only used if WAV files are missing) ---

## 程序化兜底音效表：只在对应 WAV 缺失时才合成，避免启动时白算 43 条波形。
const FALLBACK_WAVES: Dictionary = {
	"shoot": [0.08, 760.0, 240.0, "saw", 0.34],
	"shotgun": [0.24, 240.0, 52.0, "noise_mix", 0.5],
	"laser": [0.28, 1240.0, 140.0, "square", 0.44],
	"rail_charge": [0.65, 220.0, 1420.0, "sine", 0.36],
	"katana_slash": [0.16, 1380.0, 280.0, "saw", 0.4],
	"drone_shot": [0.06, 1460.0, 820.0, "sine", 0.22],
	"tentacle": [0.22, 260.0, 82.0, "noise_mix", 0.44],
	"hit": [0.065, 360.0, 105.0, "square", 0.32],
	"crit_hit": [0.11, 1420.0, 320.0, "square", 0.42],
	"kill": [0.18, 520.0, 78.0, "noise_mix", 0.44],
	"heavy_kill": [0.32, 310.0, 44.0, "noise_mix", 0.56],
	"explosion": [0.3, 220.0, 42.0, "noise_mix", 0.5],
	"enemy_shoot": [0.1, 460.0, 190.0, "sine", 0.24],
	"hazard_warn": [0.18, 920.0, 1380.0, "square", 0.3],
	"dash": [0.14, 300.0, 1040.0, "sine", 0.36],
	"footstep": [0.05, 190.0, 90.0, "noise_mix", 0.18],
	"weapon_switch": [0.09, 640.0, 1180.0, "square", 0.28],
	"hurt": [0.26, 200.0, 52.0, "saw", 0.54],
	"player_death": [0.65, 340.0, 48.0, "saw", 0.5],
	"pickup": [0.1, 620.0, 1180.0, "sine", 0.24],
	"pickup_xp": [0.1, 620.0, 1180.0, "sine", 0.24],
	"boss_alarm": [0.65, 165.0, 120.0, "saw", 0.54],
	"ui_click": [0.05, 880.0, 660.0, "sine", 0.24],
	"ui_hover": [0.03, 1280.0, 1480.0, "sine", 0.16],
	"guard_block": [0.14, 520.0, 180.0, "square", 0.42],
	"iai_slash": [0.22, 1680.0, 260.0, "saw", 0.48],
	"warn_parry": [0.11, 1480.0, 1980.0, "sine", 0.24],
	"warn_unblock": [0.16, 420.0, 220.0, "saw", 0.3],
}

const FALLBACK_CHORDS: Dictionary = {
	"katana_deflect": [0.18, [1480.0, 2217.0], 0.4],
	"pickup_hp": [0.18, [523.25, 783.99], 0.3],
	"pickup_san": [0.2, [440.0, 659.25, 987.77], 0.3],
	"level_up": [0.45, [293.66, 440.0, 587.33, 880.0], 0.38],
	"pick_cyber": [0.24, [587.33, 880.0], 0.34],
	"pick_eldritch": [0.32, [146.83, 220.0, 311.13], 0.38],
	"wave_banner": [0.28, [440.0, 659.25], 0.32],
	"victory": [0.85, [261.63, 329.63, 392.0, 523.25], 0.44],
	"defeat": [0.85, [196.0, 233.08, 293.66], 0.44],
	"parry": [0.32, [1046.5, 1567.98, 2349.32, 3135.96], 0.52],
	"execute": [0.38, [196.0, 587.33, 1174.66, 1760.0], 0.56],
	"overdrive": [0.55, [110.0, 220.0, 329.63, 659.25], 0.56],
	"stagger_break": [0.26, [440.0, 659.25, 1318.5], 0.44],
}


func _build_fallback_sfx_bank() -> void:
	for key in FALLBACK_WAVES:
		if _sfx_cache.has(key):
			continue
		var p: Array = FALLBACK_WAVES[key]
		_sfx_cache[key] = _make_wave(p[0], p[1], p[2], p[3], p[4])
	for key in FALLBACK_CHORDS:
		if _sfx_cache.has(key):
			continue
		var p: Array = FALLBACK_CHORDS[key]
		_sfx_cache[key] = _make_chord(p[0], p[1], p[2])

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
