class_name JuiceFX
extends Node2D

## Zero-allocation pooled visual juice manager:
## - Pooled coin & star particles (max 72 active, zero runtime instantiate/queue_free)
## - Pooled floating win popups (max 18 active)
## - Screen shake, flash overlay, and puchun blackout overlay.

const MAX_PARTICLES: int = 72
const MAX_POPUPS: int = 18

var _coin_tex: Texture2D
var _star_tex: Texture2D
var _font: Font

# Particle pool (Structure-of-Arrays for minimal overhead)
var _p_nodes: Array[Sprite2D] = []
var _p_active: PackedByteArray = PackedByteArray()
var _p_pos: PackedVector2Array = PackedVector2Array()
var _p_vel: PackedVector2Array = PackedVector2Array()
var _p_life: PackedFloat32Array = PackedFloat32Array()
var _p_max_life: PackedFloat32Array = PackedFloat32Array()
var _p_rot_spd: PackedFloat32Array = PackedFloat32Array()
var _p_cursor: int = 0
var _active_particle_count: int = 0

# Popup pool
var _pop_nodes: Array[Label] = []
var _pop_active: PackedByteArray = PackedByteArray()
var _pop_vel_y: PackedFloat32Array = PackedFloat32Array()
var _pop_life: PackedFloat32Array = PackedFloat32Array()
var _pop_max_life: PackedFloat32Array = PackedFloat32Array()
var _pop_cursor: int = 0
var _active_popup_count: int = 0

# Screen shake
var shake_target: Node2D = null
var _shake_amp: float = 0.0
var _shake_decay: float = 18.0

# Flash & blackout overlays (CanvasLayer-independent fullscreen ColorRects)
var _flash_rect: ColorRect
var _blackout_rect: ColorRect
var _flash_alpha: float = 0.0
var _flash_color: Color = Color(1, 1, 1, 1)

# Throttling for ultra-fast turbo spins
var _last_burst_time: float = -10.0

func setup(font: Font, target_to_shake: Node2D) -> void:
	_font = font
	shake_target = target_to_shake
	_coin_tex = load("res://assets/sprites/fx/coin.png")
	_star_tex = load("res://assets/sprites/fx/star.png")

	_p_active.resize(MAX_PARTICLES)
	_p_active.fill(0)
	_p_pos.resize(MAX_PARTICLES)
	_p_vel.resize(MAX_PARTICLES)
	_p_life.resize(MAX_PARTICLES)
	_p_max_life.resize(MAX_PARTICLES)
	_p_rot_spd.resize(MAX_PARTICLES)

	for _i in range(MAX_PARTICLES):
		var sp := Sprite2D.new()
		sp.texture = _coin_tex
		sp.visible = false
		sp.z_index = 40
		add_child(sp)
		_p_nodes.append(sp)

	_pop_active.resize(MAX_POPUPS)
	_pop_active.fill(0)
	_pop_vel_y.resize(MAX_POPUPS)
	_pop_life.resize(MAX_POPUPS)
	_pop_max_life.resize(MAX_POPUPS)

	for _i in range(MAX_POPUPS):
		var lbl := Label.new()
		lbl.visible = false
		lbl.z_index = 50
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.pivot_offset = Vector2(90.0, 14.0)
		lbl.add_theme_font_override("font", _font)
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.02, 0.14, 1.0))
		lbl.add_theme_constant_override("outline_size", 3)
		add_child(lbl)
		_pop_nodes.append(lbl)

	_blackout_rect = ColorRect.new()
	_blackout_rect.position = Vector2.ZERO
	_blackout_rect.size = Vector2(640, 360)
	_blackout_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_blackout_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout_rect.z_index = 80
	add_child(_blackout_rect)

	_flash_rect = ColorRect.new()
	_flash_rect.position = Vector2.ZERO
	_flash_rect.size = Vector2(640, 360)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.z_index = 90
	add_child(_flash_rect)

func _process(delta: float) -> void:
	# 1. Update active particles (skip loop entirely when idle)
	if _active_particle_count > 0:
		var gravity: float = 340.0
		for i in range(MAX_PARTICLES):
			if _p_active[i] == 0:
				continue
			var life: float = _p_life[i] - delta
			if life <= 0.0:
				_p_active[i] = 0
				_p_nodes[i].visible = false
				_active_particle_count -= 1
				continue
			_p_life[i] = life
			var vel: Vector2 = _p_vel[i]
			vel.y += gravity * delta
			_p_vel[i] = vel
			var pos: Vector2 = _p_pos[i] + vel * delta
			_p_pos[i] = pos
			var sp: Sprite2D = _p_nodes[i]
			sp.position = pos
			sp.rotation += _p_rot_spd[i] * delta
			var ratio: float = life / _p_max_life[i]
			sp.modulate.a = clampf(ratio * 2.2, 0.0, 1.0)

	# 2. Update active floating popups
	if _active_popup_count > 0:
		for i in range(MAX_POPUPS):
			if _pop_active[i] == 0:
				continue
			var life: float = _pop_life[i] - delta
			if life <= 0.0:
				_pop_active[i] = 0
				_pop_nodes[i].visible = false
				_active_popup_count -= 1
				continue
			_pop_life[i] = life
			var lbl: Label = _pop_nodes[i]
			lbl.position.y += _pop_vel_y[i] * delta
			_pop_vel_y[i] *= maxf(0.0, 1.0 - delta * 2.5)
			var ratio: float = life / _pop_max_life[i]
			lbl.modulate.a = clampf(ratio * 2.5, 0.0, 1.0)

	# 3. Screen shake decay
	if _shake_amp > 0.05 and shake_target != null:
		shake_target.position = Vector2(
			randf_range(-_shake_amp, _shake_amp),
			randf_range(-_shake_amp, _shake_amp)
		)
		_shake_amp = maxf(0.0, _shake_amp - _shake_decay * delta)
		if _shake_amp <= 0.05:
			shake_target.position = Vector2.ZERO

	# 4. Flash fade
	if _flash_alpha > 0.005:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 3.4)
		_flash_rect.color = Color(_flash_color.r, _flash_color.g, _flash_color.b, _flash_alpha)

func spawn_burst(origin: Vector2, count: int, use_stars: bool = false, force: bool = false) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	if not force and (now - _last_burst_time) < 0.055:
		return
	_last_burst_time = now

	var capped: int = mini(count, 28)
	for _k in range(capped):
		var idx: int = _p_cursor
		_p_cursor = (_p_cursor + 1) % MAX_PARTICLES
		if _p_active[idx] == 0:
			_active_particle_count += 1
		_p_active[idx] = 1
		_p_pos[idx] = origin + Vector2(randf_range(-36.0, 36.0), randf_range(-16.0, 16.0))
		_p_vel[idx] = Vector2(randf_range(-145.0, 145.0), randf_range(-210.0, -75.0))
		var max_l: float = randf_range(0.65, 1.15)
		_p_life[idx] = max_l
		_p_max_life[idx] = max_l
		_p_rot_spd[idx] = randf_range(-7.0, 7.0)

		var sp: Sprite2D = _p_nodes[idx]
		sp.texture = _star_tex if (use_stars and randf() < 0.55) else _coin_tex
		sp.position = _p_pos[idx]
		sp.rotation = 0.0
		sp.scale = Vector2.ONE * randf_range(0.85, 1.25)
		sp.modulate = Color(1, 1, 1, 1)
		sp.visible = true

func spawn_popup(pos: Vector2, text: String, color: Color = Color(1.0, 0.95, 0.35), font_size: int = 16) -> void:
	var idx: int = _pop_cursor
	_pop_cursor = (_pop_cursor + 1) % MAX_POPUPS
	if _pop_active[idx] == 0:
		_active_popup_count += 1
	_pop_active[idx] = 1
	_pop_vel_y[idx] = -52.0
	var max_l: float = 0.95
	_pop_life[idx] = max_l
	_pop_max_life[idx] = max_l

	var lbl: Label = _pop_nodes[idx]
	lbl.text = text
	var sc: float = clampf(float(font_size) / 14.0, 0.85, 1.45)
	lbl.scale = Vector2(sc, sc)
	lbl.size = Vector2(180, 28)
	lbl.position = pos - Vector2(90.0, 14.0) + Vector2(randf_range(-14.0, 14.0), randf_range(-8.0, 8.0))
	lbl.modulate = Color(color.r, color.g, color.b, 1.0)
	lbl.visible = true

func shake(amplitude: float) -> void:
	_shake_amp = maxf(_shake_amp, amplitude)

func flash(color: Color = Color(1, 1, 1), alpha: float = 0.55) -> void:
	_flash_color = color
	_flash_alpha = maxf(_flash_alpha, alpha)
	_flash_rect.color = Color(color.r, color.g, color.b, _flash_alpha)

func set_blackout(alpha: float) -> void:
	_blackout_rect.color = Color(0.0, 0.0, 0.0, clampf(alpha, 0.0, 0.94))
