extends Control

## Main scene controller for DOPAMINE SLOT IDLE (640x360, 16:9).
## Integrates neon-cyber background, Blanc & Noir mascots, SlotMachine, JuiceFX, and throttled Upgrade Shop UI.

var _pixel_font: FontFile
var _stage_root: Node2D
var _bg_sprite: Sprite2D
var _bg_shader_mat: ShaderMaterial
var _slot: SlotMachine
var _mascots: MascotController
var _juice: JuiceFX

# Header UI nodes
var _score_label: Label
var _sps_label: Label
var _combo_label: Label
var _fever_bar_fill: ColorRect
var _fever_label: Label
var _mute_btn: Button

# Control bar UI nodes
var _spin_btn: TextureButton
var _auto_btn: Button
var _turbo_btn: Button
var _info_label: Label

# Shop UI nodes
var _current_tab: String = "machine"
var _tab_buttons: Dictionary = {}
var _shop_list_box: VBoxContainer
var _shop_cards: Array[Dictionary] = [] # [{id, btn, lv_lbl, cost_lbl, panel}]

# Throttled UI refresh state (avoids per-frame string/layout overhead)
var _ui_dirty: bool = true
var _ui_refresh_timer: float = 0.0
var _fever_shader_val: float = 0.0
var _was_fever: bool = false
var _reset_confirm_timer: float = 0.0
var _reset_btn: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_pixel_font()
	_build_stage()
	_build_header_ui()
	_build_controls_ui()
	_build_shop_ui()
	_connect_signals()
	_rebuild_shop_tab("machine")
	_refresh_ui_now()

func _load_pixel_font() -> void:
	var loaded: FontFile = load("res://assets/fonts/unifont_jp.otf")
	_pixel_font = loaded.duplicate()
	_pixel_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_pixel_font.hinting = TextServer.HINTING_NONE
	_pixel_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

func _build_stage() -> void:
	_stage_root = Node2D.new()
	add_child(_stage_root)

	# Synthwave / Neon Cyber City background with lightweight single-pass FEVER shader
	_bg_sprite = Sprite2D.new()
	_bg_sprite.texture = load("res://assets/sprites/ui/bg_cyber.png")
	_bg_sprite.centered = false
	_bg_shader_mat = ShaderMaterial.new()
	_bg_shader_mat.shader = load("res://assets/shaders/fever_bg.gdshader")
	_bg_sprite.material = _bg_shader_mat
	_stage_root.add_child(_bg_sprite)

	# Pooled FX layer
	_juice = JuiceFX.new()
	_juice.setup(_pixel_font, _stage_root)
	add_child(_juice)

	# Slot machine cabinet in center-left stage (x=128..336, y=44..240)
	_slot = SlotMachine.new()
	_slot.position = Vector2(128, 44)
	_slot.setup(_pixel_font, _juice)
	_stage_root.add_child(_slot)

	# Blanc (left, x=64) & Noir (right, x=400) flanking the cabinet
	_mascots = MascotController.new()
	_mascots.setup(_pixel_font, Vector2(64, 266), Vector2(400, 266))
	_stage_root.add_child(_mascots)

func _make_cyber_panel(pos: Vector2, sz: Vector2) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.texture = load("res://assets/sprites/ui/panel_cyber.png")
	np.patch_margin_left = 5
	np.patch_margin_right = 5
	np.patch_margin_top = 5
	np.patch_margin_bottom = 5
	np.position = pos
	np.size = sz
	return np

func _make_cyber_button(text: String, pos: Vector2, sz: Vector2, accent: Color, font_size: int = 10) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.position = pos
	btn.size = sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", _pixel_font)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.58))

	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.09, 0.08, 0.22, 0.95)
	sb_norm.border_color = accent
	sb_norm.set_border_width_all(1)
	sb_norm.set_corner_radius_all(2)

	var sb_hov := sb_norm.duplicate()
	sb_hov.bg_color = Color(0.16, 0.14, 0.36, 0.98)
	sb_hov.border_color = Color(1.0, 0.95, 0.45)

	var sb_prs := sb_norm.duplicate()
	sb_prs.bg_color = accent * 0.45
	sb_prs.border_color = Color(1.0, 1.0, 1.0)

	var sb_dis := sb_norm.duplicate()
	sb_dis.bg_color = Color(0.06, 0.06, 0.12, 0.85)
	sb_dis.border_color = Color(0.25, 0.24, 0.36)

	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hov)
	btn.add_theme_stylebox_override("pressed", sb_prs)
	btn.add_theme_stylebox_override("disabled", sb_dis)
	return btn

func _build_header_ui() -> void:
	var bar := _make_cyber_panel(Vector2(4, 3), Vector2(632, 32))
	add_child(bar)

	_score_label = Label.new()
	_score_label.position = Vector2(10, 5)
	_score_label.size = Vector2(165, 22)
	_score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_score_label.add_theme_font_override("font", _pixel_font)
	_score_label.add_theme_font_size_override("font_size", 14)
	_score_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.3))
	bar.add_child(_score_label)

	_sps_label = Label.new()
	_sps_label.position = Vector2(176, 7)
	_sps_label.size = Vector2(88, 18)
	_sps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sps_label.add_theme_font_override("font", _pixel_font)
	_sps_label.add_theme_font_size_override("font_size", 10)
	_sps_label.add_theme_color_override("font_color", Color(0.2, 0.96, 1.0))
	bar.add_child(_sps_label)

	_combo_label = Label.new()
	_combo_label.position = Vector2(266, 7)
	_combo_label.size = Vector2(96, 18)
	_combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_combo_label.add_theme_font_override("font", _pixel_font)
	_combo_label.add_theme_font_size_override("font_size", 11)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.85))
	bar.add_child(_combo_label)

	# Custom lightweight FEVER gauge bar
	var fbg := ColorRect.new()
	fbg.position = Vector2(366, 8)
	fbg.size = Vector2(168, 16)
	fbg.color = Color(0.06, 0.04, 0.14, 1.0)
	bar.add_child(fbg)

	_fever_bar_fill = ColorRect.new()
	_fever_bar_fill.position = Vector2(1, 1)
	_fever_bar_fill.size = Vector2(0, 14)
	_fever_bar_fill.color = Color(1.0, 0.25, 0.78, 1.0)
	fbg.add_child(_fever_bar_fill)

	_fever_label = Label.new()
	_fever_label.position = Vector2(0, 0)
	_fever_label.size = Vector2(168, 16)
	_fever_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fever_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fever_label.add_theme_font_override("font", _pixel_font)
	_fever_label.add_theme_font_size_override("font_size", 10)
	_fever_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	fbg.add_child(_fever_label)

	_mute_btn = _make_cyber_button("音ON", Vector2(542, 6), Vector2(42, 20), Color(0.0, 0.9, 1.0), 10)
	_mute_btn.pressed.connect(_on_mute_pressed)
	bar.add_child(_mute_btn)

	_reset_btn = _make_cyber_button("初期化", Vector2(588, 6), Vector2(38, 20), Color(1.0, 0.3, 0.45), 9)
	_reset_btn.pressed.connect(_on_reset_pressed)
	bar.add_child(_reset_btn)

func _build_controls_ui() -> void:
	var ctrl_panel := _make_cyber_panel(Vector2(128, 246), Vector2(208, 108))
	add_child(ctrl_panel)

	# Large pixel-art SPIN TextureButton
	_spin_btn = TextureButton.new()
	_spin_btn.texture_normal = load("res://assets/sprites/ui/btn_spin_normal.png")
	_spin_btn.texture_hover = load("res://assets/sprites/ui/btn_spin_hover.png")
	_spin_btn.texture_pressed = load("res://assets/sprites/ui/btn_spin_pressed.png")
	_spin_btn.position = Vector2(56, 10)
	_spin_btn.focus_mode = Control.FOCUS_NONE
	_spin_btn.pressed.connect(_on_spin_pressed)
	ctrl_panel.add_child(_spin_btn)

	var spin_lbl := Label.new()
	spin_lbl.position = Vector2(0, 0)
	spin_lbl.size = Vector2(96, 26)
	spin_lbl.text = "SPIN!!"
	spin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spin_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spin_lbl.add_theme_font_override("font", _pixel_font)
	spin_lbl.add_theme_font_size_override("font_size", 14)
	spin_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 0.95))
	spin_lbl.add_theme_color_override("font_outline_color", Color(0.25, 0.02, 0.18))
	spin_lbl.add_theme_constant_override("outline_size", 2)
	_spin_btn.add_child(spin_lbl)

	# AUTO & TURBO toggle buttons
	_auto_btn = _make_cyber_button("AUTO: 未解放", Vector2(10, 44), Vector2(90, 22), Color(0.0, 0.9, 1.0), 10)
	_auto_btn.pressed.connect(_on_auto_pressed)
	ctrl_panel.add_child(_auto_btn)

	_turbo_btn = _make_cyber_button("TURBO: 未解放", Vector2(108, 44), Vector2(90, 22), Color(1.0, 0.82, 0.2), 10)
	_turbo_btn.pressed.connect(_on_turbo_pressed)
	ctrl_panel.add_child(_turbo_btn)

	# Multiplier & active lines summary
	_info_label = Label.new()
	_info_label.position = Vector2(8, 70)
	_info_label.size = Vector2(192, 32)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_info_label.add_theme_font_override("font", _pixel_font)
	_info_label.add_theme_font_size_override("font_size", 10)
	_info_label.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	ctrl_panel.add_child(_info_label)

func _build_shop_ui() -> void:
	var shop_panel := _make_cyber_panel(Vector2(464, 38), Vector2(172, 316))
	add_child(shop_panel)

	var title := Label.new()
	title.position = Vector2(6, 5)
	title.size = Vector2(160, 16)
	title.text = "⚡ UPGRADE SHOP ⚡"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _pixel_font)
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(0.25, 0.95, 1.0))
	shop_panel.add_child(title)

	var tabs: Array[Array] = [
		["machine", "マシン", Color(0.0, 0.9, 1.0)],
		["reel", "リール", Color(1.0, 0.35, 0.85)],
		["system", "システム", Color(1.0, 0.85, 0.2)],
	]
	for i in range(tabs.size()):
		var tid: String = tabs[i][0]
		var tname: String = tabs[i][1]
		var tcol: Color = tabs[i][2]
		var tb := _make_cyber_button(tname, Vector2(6 + i * 54, 24), Vector2(52, 20), tcol, 9)
		tb.pressed.connect(func():
			AudioManager.play_sfx("click")
			_rebuild_shop_tab(tid)
		)
		shop_panel.add_child(tb)
		_tab_buttons[tid] = tb

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(6, 48)
	scroll.size = Vector2(160, 262)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_panel.add_child(scroll)

	_shop_list_box = VBoxContainer.new()
	_shop_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_shop_list_box)

func _rebuild_shop_tab(tab_id: String) -> void:
	_current_tab = tab_id
	for child in _shop_list_box.get_children():
		child.queue_free()
	_shop_cards.clear()

	for u in GameState.UPGRADES:
		if u["tab"] != tab_id:
			continue
		var uid: String = u["id"]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(154, 48)
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.07, 0.06, 0.18, 0.95)
		csb.border_color = Color(0.25, 0.32, 0.58)
		csb.set_border_width_all(1)
		csb.set_content_margin_all(4)
		card.add_theme_stylebox_override("panel", csb)
		_shop_list_box.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 2)
		card.add_child(vbox)

		var top_row := HBoxContainer.new()
		vbox.add_child(top_row)

		var name_lbl := Label.new()
		name_lbl.text = u["name"]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_override("font", _pixel_font)
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
		top_row.add_child(name_lbl)

		var lv_lbl := Label.new()
		lv_lbl.add_theme_font_override("font", _pixel_font)
		lv_lbl.add_theme_font_size_override("font_size", 10)
		lv_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 1.0))
		top_row.add_child(lv_lbl)

		var bot_row := HBoxContainer.new()
		vbox.add_child(bot_row)

		var desc_lbl := Label.new()
		desc_lbl.text = u["desc"]
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_override("font", _pixel_font)
		desc_lbl.add_theme_font_size_override("font_size", 9)
		desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.92))
		bot_row.add_child(desc_lbl)

		var buy_btn := _make_cyber_button("0", Vector2.ZERO, Vector2(46, 18), Color(1.0, 0.85, 0.25), 10)
		buy_btn.custom_minimum_size = Vector2(46, 18)
		buy_btn.pressed.connect(func(): _on_buy_upgrade(uid))
		bot_row.add_child(buy_btn)

		_shop_cards.append({
			"id": uid,
			"max_lv": int(u["max_lv"]),
			"lv_lbl": lv_lbl,
			"btn": buy_btn,
			"style": csb,
		})

	_ui_dirty = true

func _connect_signals() -> void:
	GameState.score_changed.connect(func(_s): _ui_dirty = true)
	GameState.combo_changed.connect(func(_c): _ui_dirty = true)
	GameState.fever_changed.connect(_on_fever_changed)
	GameState.upgrade_purchased.connect(_on_upgrade_purchased)
	GameState.state_loaded.connect(func(): _ui_dirty = true)

	_slot.reach_triggered.connect(func(): _mascots.react("reach", true))
	_slot.puchun_triggered.connect(func(): _mascots.react("puchun", true))
	_slot.spin_finished.connect(_on_spin_finished)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_spin_pressed()

func _process(delta: float) -> void:
	# Smooth FEVER shader transition
	var target_fv: float = 1.0 if GameState.fever_active else 0.0
	if absf(_fever_shader_val - target_fv) > 0.002:
		_fever_shader_val = lerpf(_fever_shader_val, target_fv, clampf(delta * 4.0, 0.0, 1.0))
		_bg_shader_mat.set_shader_parameter("fever_intensity", _fever_shader_val)

	if _reset_confirm_timer > 0.0:
		_reset_confirm_timer -= delta
		if _reset_confirm_timer <= 0.0:
			_reset_btn.text = "初期化"

	# Throttled UI updates (max ~16Hz) to keep CPU usage ultra-low during turbo spins
	_ui_refresh_timer += delta
	if _ui_dirty and _ui_refresh_timer >= 0.06:
		_ui_refresh_timer = 0.0
		_ui_dirty = false
		_refresh_ui_now()

func _refresh_ui_now() -> void:
	_score_label.text = "SCORE: %s" % NumberFmt.fmt(GameState.score)
	_sps_label.text = "+%s/s" % NumberFmt.fmt(GameState.score_per_sec)
	_combo_label.text = "COMBO x%d" % GameState.combo if GameState.combo > 0 else "COMBO --"

	# FEVER gauge visuals
	var pct: float = 0.0
	if GameState.fever_active:
		pct = clampf(GameState.fever_time_left / maxf(1.0, GameState.fever_duration_max), 0.0, 1.0)
		var tier_tag: String = "FEVER" if GameState.fever_tier == 1 else ("SUPER" if GameState.fever_tier == 2 else "HYPER")
		_fever_label.text = "%s x%.1f (%.1fs)" % [tier_tag, GameState.get_fever_multiplier(), GameState.fever_time_left]
		_fever_bar_fill.color = Color.from_hsv(fmod(Time.get_ticks_msec() * 0.0015, 1.0), 0.85, 1.0)
	else:
		pct = clampf(GameState.fever_gauge / 100.0, 0.0, 1.0)
		_fever_label.text = "FEVER %d%%" % int(GameState.fever_gauge)
		_fever_bar_fill.color = Color(1.0, 0.25, 0.78)
	_fever_bar_fill.size.x = 166.0 * pct

	# Control toggles
	var has_auto: bool = GameState.get_level("auto_spin") > 0
	_auto_btn.disabled = not has_auto
	_auto_btn.text = ("AUTO: ON" if GameState.auto_spin_enabled else "AUTO: OFF") if has_auto else "AUTO: 未解放"

	var has_turbo: bool = GameState.get_level("turbo_mode") > 0
	_turbo_btn.disabled = not has_turbo
	_turbo_btn.text = ("TURBO: ON" if GameState.turbo_enabled else "TURBO: OFF") if has_turbo else "TURBO: 未解放"

	var boost_txt: String = " ★次2倍!" if GameState.next_spin_boost else ""
	_info_label.text = "有効ライン: %d本  総倍率: x%.2f%s\n総スピン: %d  777回数: %d" % [
		GameState.get_active_lines(),
		GameState.get_total_multiplier(),
		boost_txt,
		GameState.total_spins,
		GameState.total_jackpots,
	]

	# Update tab badges (!) if any upgrade in that tab is affordable
	var tab_labels: Dictionary = {"machine": "マシン", "reel": "リール", "system": "システム"}
	for tid in tab_labels.keys():
		var any_buyable: bool = false
		for u in GameState.UPGRADES:
			if u["tab"] == tid and GameState.can_buy(u["id"]):
				any_buyable = true
				break
		var tb: Button = _tab_buttons[tid]
		var prefix: String = "!" if any_buyable else ""
		tb.text = "%s%s" % [prefix, tab_labels[tid]]
		tb.modulate = Color(1.15, 1.15, 1.25) if tid == _current_tab else Color(0.82, 0.82, 0.92)

	# Update visible shop cards in place (zero node reallocation)
	for card in _shop_cards:
		var uid: String = card["id"]
		var lv: int = GameState.get_level(uid)
		var max_lv: int = card["max_lv"]
		var maxed: bool = lv >= max_lv
		var can: bool = GameState.can_buy(uid)
		card["lv_lbl"].text = "MAX" if maxed else ("Lv.%d/%d" % [lv, max_lv])
		var btn: Button = card["btn"]
		btn.disabled = maxed or not can
		btn.text = "済" if maxed else NumberFmt.fmt(GameState.get_upgrade_cost(uid))
		var sb: StyleBoxFlat = card["style"]
		sb.border_color = Color(0.2, 0.95, 1.0) if can else Color(0.22, 0.26, 0.44)

func _on_spin_pressed() -> void:
	_slot.start_spin()

func _on_auto_pressed() -> void:
	if GameState.get_level("auto_spin") <= 0:
		return
	GameState.auto_spin_enabled = not GameState.auto_spin_enabled
	AudioManager.play_sfx("click")
	_ui_dirty = true

func _on_turbo_pressed() -> void:
	if GameState.get_level("turbo_mode") <= 0:
		return
	GameState.turbo_enabled = not GameState.turbo_enabled
	AudioManager.play_sfx("click")
	_ui_dirty = true

func _on_mute_pressed() -> void:
	AudioManager.set_muted(not AudioManager.muted)
	_mute_btn.text = "音OFF" if AudioManager.muted else "音ON"

func _on_reset_pressed() -> void:
	if _reset_confirm_timer <= 0.0:
		_reset_confirm_timer = 3.0
		_reset_btn.text = "本当に?"
		AudioManager.play_sfx("click")
	else:
		_reset_confirm_timer = 0.0
		_reset_btn.text = "初期化"
		GameState.reset_save()
		_mascots.react("idle", true)
		_ui_dirty = true

func _on_buy_upgrade(uid: String) -> void:
	if GameState.buy_upgrade(uid):
		AudioManager.play_sfx("upgrade", 1.05)
		_juice.spawn_burst(Vector2(232, 145), 10, true)
		_mascots.react("upgrade", false)
		_ui_dirty = true

func _on_upgrade_purchased(_id: String, _lv: int) -> void:
	_ui_dirty = true

func _on_fever_changed(_gauge: float, active: bool, _tier: int, _tleft: float) -> void:
	if active and not _was_fever:
		_juice.flash(Color(1.0, 0.4, 0.95), 0.65)
		_juice.shake(7.0)
		_juice.spawn_burst(Vector2(232, 130), 26, true, true)
		_mascots.react("fever", true)
	_was_fever = active
	_ui_dirty = true

func _on_spin_finished(result: Dictionary, final_gain: float) -> void:
	var center := Vector2(232, 145)
	if result["is_jackpot"]:
		AudioManager.play_sfx("win_jackpot")
		_juice.flash(Color(1.0, 0.92, 0.4), 0.72)
		_juice.shake(9.0)
		_juice.spawn_burst(center, 28, true, true)
		_juice.spawn_popup(center, "777 JACKPOT!! +%s" % NumberFmt.fmt(final_gain), Color(1.0, 0.3, 0.88), 18)
		_mascots.react("jackpot", true)
	elif result["is_big"]:
		AudioManager.play_sfx("win_big")
		AudioManager.play_sfx("coin", 1.15)
		_juice.flash(Color(0.2, 0.95, 1.0), 0.35)
		_juice.shake(5.0)
		_juice.spawn_burst(center, 18, true)
		_juice.spawn_popup(center, "MEGA WIN! +%s" % NumberFmt.fmt(final_gain), Color(0.25, 0.96, 1.0), 16)
		_mascots.react("big", true)
	elif result["is_win"]:
		var combo_pitch: float = minf(1.6, 1.0 + float(GameState.combo) * 0.04)
		AudioManager.play_sfx("win_small", combo_pitch)
		AudioManager.play_sfx("coin", combo_pitch)
		_juice.spawn_burst(center, 8, false)
		_juice.spawn_popup(center, "+%s" % NumberFmt.fmt(final_gain), Color(1.0, 0.94, 0.35), 14)
		_mascots.react("win", false)
	else:
		# Subtle chip feedback on miss + cheeky mascot taunt every few misses
		if GameState.miss_streak == 1 or GameState.miss_streak % 3 == 0:
			_mascots.react("miss", false)
	_ui_dirty = true
