extends Node

## Dynamic 4-layer synced seamless-loop BGM & pooled/throttled SFX manager.
## Prevents audio overload during ultra-fast turbo spins.

const BGM_PATHS: Array[String] = [
	"res://assets/audio/bgm/bgm_layer1_base.wav",
	"res://assets/audio/bgm/bgm_layer2_arp.wav",
	"res://assets/audio/bgm/bgm_layer3_lead.wav",
	"res://assets/audio/bgm/bgm_layer4_fever.wav",
]

const SFX_PATHS: Dictionary = {
	"spin_start": "res://assets/audio/sfx/spin_start.wav",
	"reel_stop": "res://assets/audio/sfx/reel_stop.wav",
	"coin": "res://assets/audio/sfx/coin.wav",
	"win_small": "res://assets/audio/sfx/win_small.wav",
	"win_big": "res://assets/audio/sfx/win_big.wav",
	"win_jackpot": "res://assets/audio/sfx/win_jackpot.wav",
	"reach": "res://assets/audio/sfx/reach.wav",
	"puchun": "res://assets/audio/sfx/puchun.wav",
	"upgrade": "res://assets/audio/sfx/upgrade.wav",
	"click": "res://assets/audio/sfx/click.wav",
}

const SFX_MIN_INTERVAL: Dictionary = {
	"spin_start": 0.08,
	"reel_stop": 0.045,
	"coin": 0.055,
	"win_small": 0.08,
	"win_big": 0.15,
	"win_jackpot": 0.5,
	"reach": 0.3,
	"puchun": 0.5,
	"upgrade": 0.06,
	"click": 0.04,
}

const SFX_POOL_SIZE: int = 10
const MUTE_DB: float = -60.0

var muted: bool = false
var _bgm_players: Array[AudioStreamPlayer] = []
var _target_db: PackedFloat32Array = PackedFloat32Array([-6.0, MUTE_DB, MUTE_DB, MUTE_DB])
var _current_db: PackedFloat32Array = PackedFloat32Array([-6.0, MUTE_DB, MUTE_DB, MUTE_DB])
var _target_pitch: float = 1.0
var _current_pitch: float = 1.0
var _reach_boost: bool = false

var _sfx_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _sfx_last_time: Dictionary = {}

func _ready() -> void:
	# Initialize 4 synchronized BGM stem players with seamless WAV loop
	for i in range(BGM_PATHS.size()):
		var p := AudioStreamPlayer.new()
		var stream: AudioStream = load(BGM_PATHS[i])
		if stream is AudioStreamWAV:
			var wav: AudioStreamWAV = stream.duplicate()
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			# 16-bit mono -> 2 bytes per sample
			wav.loop_end = wav.data.size() / 2
			p.stream = wav
		else:
			p.stream = stream
		p.volume_db = _current_db[i]
		add_child(p)
		_bgm_players.append(p)

	# Start all 4 layers on the exact same frame so they stay phase-locked
	for p in _bgm_players:
		p.play()

	# Preload SFX streams & build fixed-size player pool (zero runtime allocation)
	for key in SFX_PATHS.keys():
		_sfx_streams[key] = load(SFX_PATHS[key])
		_sfx_last_time[key] = -10.0

	for _i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.volume_db = -5.0
		add_child(sp)
		_sfx_pool.append(sp)

func _input(event: InputEvent) -> void:
	# Ensure BGM starts cleanly on first user interaction in web browsers (WebAudio autoplay policy)
	if event is InputEventMouseButton or event is InputEventKey:
		if event.is_pressed() and _bgm_players.size() > 0 and not _bgm_players[0].playing:
			for p in _bgm_players:
				p.play()

func _process(delta: float) -> void:
	_update_bgm_targets()
	var smooth: float = clampf(delta * 4.5, 0.0, 1.0)
	var pitch_changed: bool = absf(_current_pitch - _target_pitch) > 0.001
	if pitch_changed:
		_current_pitch = lerpf(_current_pitch, _target_pitch, clampf(delta * 2.5, 0.0, 1.0))

	for i in range(_bgm_players.size()):
		var dest_db: float = MUTE_DB if muted else _target_db[i]
		var p: AudioStreamPlayer = _bgm_players[i]
		if absf(_current_db[i] - dest_db) > 0.02:
			_current_db[i] = lerpf(_current_db[i], dest_db, smooth)
			p.volume_db = _current_db[i]
		if pitch_changed:
			p.pitch_scale = _current_pitch

func _update_bgm_targets() -> void:
	var fever: bool = GameState.fever_active
	var tier: int = GameState.fever_tier
	var combo: int = GameState.combo
	var auto_on: bool = GameState.auto_spin_enabled

	# Layer 1 (Base): always active
	_target_db[0] = -6.0

	# Layer 2 (16th Arpeggio): fades in when auto-spin is active, combo >= 2, reach, or FEVER
	if fever or _reach_boost or combo >= 2 or auto_on:
		_target_db[1] = -7.5
	else:
		_target_db[1] = MUTE_DB

	# Layer 3 (Lead Melody): fades in at combo >= 6, reach, or FEVER
	if fever or _reach_boost or combo >= 6:
		_target_db[2] = -7.0
	else:
		_target_db[2] = MUTE_DB

	# Layer 4 (Hyper Fever Stabs & 16th Hats): active in FEVER or high combo (>= 15)
	if fever:
		_target_db[3] = -6.5
	elif combo >= 15:
		_target_db[3] = -11.0
	else:
		_target_db[3] = MUTE_DB

	# Dynamic tempo/pitch scaling for escalating dopamine
	if fever:
		if tier >= 3:
			_target_pitch = 1.20
		elif tier == 2:
			_target_pitch = 1.15
		else:
			_target_pitch = 1.10
	elif _reach_boost:
		_target_pitch = 1.07
	elif combo >= 10:
		_target_pitch = 1.06
	elif combo >= 4 or auto_on:
		_target_pitch = 1.03
	else:
		_target_pitch = 1.00

func set_reach_boost(active: bool) -> void:
	_reach_boost = active

func set_muted(is_muted: bool) -> void:
	muted = is_muted

func play_sfx(sfx_name: String, pitch: float = 1.0, vol_db: float = -5.0) -> void:
	if muted:
		return
	if not _sfx_streams.has(sfx_name):
		return
	var now: float = Time.get_ticks_msec() * 0.001
	var min_iv: float = float(SFX_MIN_INTERVAL.get(sfx_name, 0.05))
	if now - float(_sfx_last_time[sfx_name]) < min_iv:
		return
	_sfx_last_time[sfx_name] = now

	var player: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % SFX_POOL_SIZE
	player.stream = _sfx_streams[sfx_name]
	player.pitch_scale = clampf(pitch, 0.5, 2.2)
	player.volume_db = vol_db
	player.play()
