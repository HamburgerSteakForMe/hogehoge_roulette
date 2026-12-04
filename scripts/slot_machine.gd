class_name SlotMachine
extends Node2D

## Rich neon-cyber 3x3 slot machine cabinet:
## - Zero-allocation scrolling reel cells (4 pre-allocated cells per reel)
## - Smooth stop bounce, reach slow-mo tension, puchun blackout 777 revival
## - Animated side chase lamps & glowing neon payline lasers

signal spin_started()
signal reach_triggered()
signal puchun_triggered()
signal spin_finished(result: Dictionary, final_gain: float)

const REEL_COUNT: int = 3
const VISIBLE_ROWS: int = 3
const CELL_H: float = 38.0
const REEL_X: Array[float] = [26.0, 80.0, 132.0]
const REEL_W: float = 50.0
const WINDOW_Y: float = 48.0
const WINDOW_H: float = 114.0

var _sym_textures: Array[Texture2D] = []
var _reel_cells: Array[Array] = [] # [reel][4 TextureRects]
var _reel_offsets: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])
var _reel_spinning: PackedByteArray = PackedByteArray([0, 0, 0])
var _reel_stop_timers: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])
var _reel_bounce: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0])

var _target_grid: Array[Array] = [[0, 6, 1], [2, 6, 3], [4, 6, 5]]
var _is_spinning: bool = false
var _is_reach_spin: bool = false
var _puchun_pending: bool = false
var _puchun_timer: float = 0.0
var _auto_cooldown: float = 0.0

# Cabinet visual nodes
var _marquee_label: Label
var _status_label: Label
var _lamp_left: Array[ColorRect] = []
var _lamp_right: Array[ColorRect] = []
var _lamp_timer: float = 0.0
var _lamp_step: int = 0
var _payline_nodes: Array[Line2D] = []
var _payline_flash_timer: float = 0.0
var _active_win_lines: Array[int] = []
var _glow_sprites: Array[Sprite2D] = []

var _juice: JuiceFX

func setup(font: Font, juice: JuiceFX) -> void:
	_juice = juice
	for info in SlotLogic.SYMBOL_INFO:
		_sym_textures.append(load(info["tex"]))

	# Dark reel backing behind transparent cabinet window
	var reel_bg := ColorRect.new()
	reel_bg.position = Vector2(25, 47)
	reel_bg.size = Vector2(158, 116)
	reel_bg.color = Color(0.055, 0.045, 0.125, 1.0)
	add_child(reel_bg)

	# 3 clipped reel viewports with 4 pre-allocated symbol cells each
	for r in range(REEL_COUNT):
		var clip := Control.new()
		clip.clip_contents = true
		clip.position = Vector2(REEL_X[r], WINDOW_Y)
		clip.size = Vector2(REEL_W, WINDOW_H)
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(clip)

		var cells: Array[TextureRect] = []
		for c in range(4):
			var tr := TextureRect.new()
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.size = Vector2(32, 32)
			tr.position = Vector2(9.0, float(c) * CELL_H + 3.0)
			tr.texture = _sym_textures[_target_grid[r][mini(c, 2)]]
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			clip.add_child(tr)
			cells.append(tr)
		_reel_cells.append(cells)

	# Curved glass shading overlay over reels
	var glass := Sprite2D.new()
	glass.texture = load("res://assets/sprites/ui/reel_glass_overlay.png")
	glass.centered = false
	glass.position = Vector2(26, 48)
	glass.z_index = 5
	add_child(glass)

	# Neon payline lasers (pre-allocated 5 lines)
	for i in range(SlotLogic.PAYLINES.size()):
		var ln := Line2D.new()
		ln.width = 3.0
		ln.default_color = SlotLogic.PAYLINE_COLORS[i]
		ln.visible = false
		ln.z_index = 7
		var line_rows: Array = SlotLogic.PAYLINES[i]
		for col in range(3):
			var px: float = REEL_X[col] + REEL_W * 0.5
			var py: float = WINDOW_Y + float(line_rows[col]) * CELL_H + CELL_H * 0.5
			ln.add_point(Vector2(px, py))
		add_child(ln)
		_payline_nodes.append(ln)

	# Cabinet metallic neon frame on top
	var frame := Sprite2D.new()
	frame.texture = load("res://assets/sprites/ui/cabinet_frame.png")
	frame.centered = false
	frame.z_index = 10
	add_child(frame)

	# Pre-baked additive neon glow accents (zero shader cost)
	var glow_tex: Texture2D = load("res://assets/sprites/fx/glow.png")
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for gpos in [Vector2(104, 25), Vector2(16, 105), Vector2(192, 105)]:
		var gs := Sprite2D.new()
		gs.texture = glow_tex
		gs.material = add_mat
		gs.position = gpos
		gs.scale = Vector2(2.6, 1.1) if gpos.y < 40 else Vector2(0.8, 3.2)
		gs.modulate = Color(1.0, 0.25, 0.85, 0.28)
		gs.z_index = 11
		add_child(gs)
		_glow_sprites.append(gs)

	# Animated side chase lamps (8 per side matching cabinet sockets)
	for idx in range(8):
		var ly: float = 53.0 + float(idx) * 14.0
		var ll := ColorRect.new()
		ll.position = Vector2(14, ly)
		ll.size = Vector2(4, 5)
		ll.color = Color(1.0, 0.2, 0.8, 0.3)
		ll.z_index = 12
		add_child(ll)
		_lamp_left.append(ll)

		var lr := ColorRect.new()
		lr.position = Vector2(190, ly)
		lr.size = Vector2(4, 5)
		lr.color = Color(0.0, 0.95, 1.0, 0.3)
		lr.z_index = 12
		add_child(lr)
		_lamp_right.append(lr)

	# Top marquee title label
	_marquee_label = Label.new()
	_marquee_label.position = Vector2(32, 16)
	_marquee_label.size = Vector2(144, 20)
	_marquee_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_marquee_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_marquee_label.text = "★ DOPAMINE 777 ★"
	_marquee_label.add_theme_font_override("font", font)
	_marquee_label.add_theme_font_size_override("font_size", 12)
	_marquee_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	_marquee_label.modulate = Color(1.0, 0.92, 0.35)
	_marquee_label.z_index = 12
	add_child(_marquee_label)

	# Bottom LED status bar
	_status_label = Label.new()
	_status_label.position = Vector2(24, 171)
	_status_label.size = Vector2(160, 14)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.text = "READY - PRESS SPIN!"
	_status_label.add_theme_font_override("font", font)
	_status_label.add_theme_font_size_override("font_size", 10)
	_status_label.add_theme_color_override("font_color", Color(0.25, 0.96, 1.0))
	_status_label.z_index = 12
	add_child(_status_label)

func is_spinning() -> bool:
	return _is_spinning or _puchun_pending

func start_spin() -> bool:
	if is_spinning():
		return false

	_is_spinning = true
	_active_win_lines.clear()
	for ln in _payline_nodes:
		ln.visible = false

	_target_grid = SlotLogic.roll_grid(GameState)
	var active_lines: int = GameState.get_active_lines()
	_is_reach_spin = SlotLogic.is_reach(_target_grid, active_lines) and not GameState.turbo_enabled

	var spd: float = GameState.get_spin_speed_mult()
	var base_dur: float = maxf(0.11, 0.38 / spd)
	var step_dur: float = maxf(0.06, 0.22 / spd)

	for r in range(REEL_COUNT):
		_reel_spinning[r] = 1
		_reel_bounce[r] = 0.0
		var extra: float = 0.42 if (r == 2 and _is_reach_spin) else 0.0
		_reel_stop_timers[r] = base_dur + float(r) * step_dur + extra

	_status_label.text = "FEVER SPIN!!" if GameState.fever_active else "SPINNING..."
	AudioManager.play_sfx("spin_start", 1.12 if GameState.fever_active else 1.0)
	spin_started.emit()
	return true

func _process(delta: float) -> void:
	_update_lamps(delta)
	_update_payline_flash(delta)

	# Puchun blackout revival sequence
	if _puchun_pending:
		_puchun_timer -= delta
		if _puchun_timer <= 0.0:
			_puchun_pending = false
			_juice.set_blackout(0.0)
			_complete_puchun_revival()
		return

	# Auto-spin trigger
	if not _is_spinning and GameState.auto_spin_enabled:
		_auto_cooldown -= delta
		if _auto_cooldown <= 0.0:
			start_spin()
		return

	if not _is_spinning:
		return

	var spd: float = GameState.get_spin_speed_mult()
	var scroll_px_per_sec: float = 420.0 * clampf(spd, 1.0, 3.5)
	var any_spinning: bool = false

	for r in range(REEL_COUNT):
		if _reel_spinning[r] == 1:
			any_spinning = true
			_reel_stop_timers[r] -= delta
			# Slow down dramatically on reel 2 during reach
			var r_spd: float = scroll_px_per_sec
			if r == 2 and _is_reach_spin and _reel_spinning[1] == 0:
				r_spd *= 0.55
			_reel_offsets[r] += r_spd * delta
			if _reel_offsets[r] >= CELL_H:
				_reel_offsets[r] = fmod(_reel_offsets[r], CELL_H)
				_shift_reel_random(r)
			_apply_reel_positions(r, _reel_offsets[r])

			if _reel_stop_timers[r] <= 0.0:
				_stop_reel(r)
		elif _reel_bounce[r] > 0.0:
			_reel_bounce[r] = maxf(0.0, _reel_bounce[r] - delta * 6.5)
			var b_off: float = sin(_reel_bounce[r] * PI) * 5.0
			_apply_reel_positions(r, b_off)

	if not any_spinning:
		_finish_spin()

func _shift_reel_random(r: int) -> void:
	var cells: Array = _reel_cells[r]
	for i in range(3, 0, -1):
		cells[i].texture = cells[i - 1].texture
	cells[0].texture = _sym_textures[randi() % _sym_textures.size()]

func _apply_reel_positions(r: int, offset_y: float) -> void:
	var cells: Array = _reel_cells[r]
	# Cell 0 sits above top edge (-CELL_H + offset_y), cells 1..3 are rows 0..2
	for c in range(4):
		cells[c].position.y = float(c - 1) * CELL_H + offset_y + 3.0

func _stop_reel(r: int) -> void:
	_reel_spinning[r] = 0
	_reel_offsets[r] = 0.0
	_reel_bounce[r] = 1.0

	var cells: Array = _reel_cells[r]
	cells[0].texture = _sym_textures[randi() % _sym_textures.size()]
	for row in range(VISIBLE_ROWS):
		cells[row + 1].texture = _sym_textures[_target_grid[r][row]]
	_apply_reel_positions(r, 0.0)

	AudioManager.play_sfx("reel_stop", 0.95 + float(r) * 0.08)

	# Trigger reach hype right when reel 1 stops and reel 2 is still spinning
	if r == 1 and _is_reach_spin:
		_status_label.text = "⚡ REACH!! CHANCE!! ⚡"
		AudioManager.set_reach_boost(true)
		AudioManager.play_sfx("reach")
		reach_triggered.emit()

func _finish_spin() -> void:
	_is_spinning = false
	AudioManager.set_reach_boost(false)

	var result: Dictionary = SlotLogic.evaluate(_target_grid, GameState)

	# Puchun blackout revival check on miss!
	if not result["is_win"] and GameState.get_puchun_chance() > 0.0 and randf() < GameState.get_puchun_chance():
		_puchun_pending = true
		_puchun_timer = 0.55
		_status_label.text = "..."
		_juice.set_blackout(0.92)
		AudioManager.play_sfx("puchun")
		puchun_triggered.emit()
		return

	_finalize_result(result)

func _complete_puchun_revival() -> void:
	# Rewrite center line to 7-7-7!
	for r in range(REEL_COUNT):
		_target_grid[r][1] = SlotLogic.SymbolId.SEVEN
		_reel_cells[r][2].texture = _sym_textures[SlotLogic.SymbolId.SEVEN]
	var result: Dictionary = SlotLogic.evaluate(_target_grid, GameState)
	result["from_puchun"] = true
	_finalize_result(result)

func _finalize_result(result: Dictionary) -> void:
	var gain: float = GameState.register_spin_result(result)
	_active_win_lines = result["winning_lines"]
	_payline_flash_timer = 1.2 if not _active_win_lines.is_empty() else 0.0

	if result["is_jackpot"]:
		_status_label.text = "★ 777 JACKPOT!! +%s ★" % NumberFmt.fmt(gain)
	elif result["is_big"]:
		_status_label.text = "⚡ MEGA WIN! +%s ⚡" % NumberFmt.fmt(gain)
	elif result["is_win"]:
		_status_label.text = "WIN! +%s" % NumberFmt.fmt(gain)
	else:
		_status_label.text = "CHIP +%s (FEVER +%.0f%%)" % [NumberFmt.fmt(gain), float(result["fever_gain"])]

	# Cooldown before next auto-spin (snappy in turbo / fever)
	var spd: float = GameState.get_spin_speed_mult()
	if result["is_jackpot"]:
		_auto_cooldown = 0.65 if not GameState.turbo_enabled else 0.25
	else:
		_auto_cooldown = maxf(0.06, 0.32 / spd)

	spin_finished.emit(result, gain)

func _update_lamps(delta: float) -> void:
	var rate: float = 0.055 if GameState.fever_active else (0.11 if _is_spinning else 0.24)
	_lamp_timer += delta
	if _lamp_timer < rate:
		return
	_lamp_timer = 0.0
	_lamp_step = (_lamp_step + 1) % 8

	var fever: bool = GameState.fever_active
	for i in range(8):
		var lit: bool = (i == _lamp_step) or (i == (_lamp_step + 4) % 8)
		if fever:
			var hue: float = fmod(float(i + _lamp_step) * 0.14, 1.0)
			var c := Color.from_hsv(hue, 0.9, 1.0 if lit else 0.45, 1.0)
			_lamp_left[i].color = c
			_lamp_right[i].color = c
		else:
			_lamp_left[i].color = Color(1.0, 0.25, 0.85, 1.0 if lit else 0.22)
			_lamp_right[i].color = Color(0.0, 0.95, 1.0, 1.0 if lit else 0.22)

	if fever:
		var tier_names: PackedStringArray = ["", "★ FEVER TIME!! ★", "⚡ SUPER FEVER!! ⚡", "🔥 HYPER GOD FEVER!! 🔥"]
		var target_txt: String = tier_names[mini(GameState.fever_tier, 3)]
		if _marquee_label.text != target_txt:
			_marquee_label.text = target_txt
		var t_sec: float = Time.get_ticks_msec() * 0.001
		_marquee_label.modulate = Color.from_hsv(fmod(t_sec * 1.2, 1.0), 0.75, 1.0)
		var g_col := Color.from_hsv(fmod(t_sec, 1.0), 0.85, 1.0, 0.42)
		for gs in _glow_sprites:
			gs.modulate = g_col
	else:
		if _marquee_label.text != "★ DOPAMINE 777 ★":
			_marquee_label.text = "★ DOPAMINE 777 ★"
			_marquee_label.modulate = Color(1.0, 0.92, 0.35)
			for gs in _glow_sprites:
				gs.modulate = Color(1.0, 0.25, 0.85, 0.25)

func _update_payline_flash(delta: float) -> void:
	if _payline_flash_timer <= 0.0:
		return
	_payline_flash_timer -= delta
	var blink: bool = int(_payline_flash_timer * 14.0) % 2 == 0
	for idx in _active_win_lines:
		_payline_nodes[idx].visible = blink and (_payline_flash_timer > 0.0)
