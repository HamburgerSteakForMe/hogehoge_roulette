extends Node

## Global game state, upgrades, FEVER management, O(1) score/sec tracker, and JSON autosave.

signal score_changed(new_score: float)
signal combo_changed(new_combo: int)
signal fever_changed(gauge: float, active: bool, tier: int, time_left: float)
signal upgrade_purchased(upgrade_id: String, new_level: int)
signal state_loaded()

const SAVE_PATH: String = "user://dopamine_slot_save.json"

var score: float = 0.0
var total_score: float = 0.0
var total_spins: int = 0
var total_wins: int = 0
var total_jackpots: int = 0
var combo: int = 0
var max_combo: int = 0
var miss_streak: int = 0

var auto_spin_enabled: bool = false
var turbo_enabled: bool = false

# FEVER state
var fever_gauge: float = 0.0 # 0.0 .. 100.0
var fever_active: bool = false
var fever_tier: int = 0 # 0=none, 1=FEVER, 2=SUPER FEVER, 3=HYPER FEVER
var fever_time_left: float = 0.0
var fever_duration_max: float = 15.0

# Star next-spin 2x bonus
var next_spin_boost: bool = false

# Upgrade levels
var levels: Dictionary = {}

# O(1) sliding window for score/sec (10 buckets of 0.5s = 5.0s window)
const BUCKET_COUNT: int = 10
const BUCKET_SEC: float = 0.5
var _buckets: PackedFloat64Array = PackedFloat64Array()
var _bucket_idx: int = 0
var _bucket_timer: float = 0.0
var score_per_sec: float = 0.0

var _autosave_timer: float = 0.0
var _fever_emit_timer: float = 0.0

# Upgrade definitions: tab = "machine" | "reel" | "system"
const UPGRADES: Array[Dictionary] = [
	# --- MACHINE TAB ---
	{
		"id": "auto_spin", "tab": "machine",
		"name": "オートスピン解放",
		"desc": "自動でスロットが回り続ける",
		"base_cost": 25.0, "cost_mult": 1.0, "max_lv": 1,
	},
	{
		"id": "spin_speed", "tab": "machine",
		"name": "スピン高速化",
		"desc": "回転＆停止スピードUP",
		"base_cost": 40.0, "cost_mult": 1.75, "max_lv": 10,
	},
	{
		"id": "paylines", "tab": "machine",
		"name": "有効ライン拡張",
		"desc": "1 → 3(上下) → 5(斜め)ライン",
		"base_cost": 120.0, "cost_mult": 4.5, "max_lv": 2,
	},
	{
		"id": "payout_mult", "tab": "machine",
		"name": "配当ブースト",
		"desc": "全配当 +35% / Lv",
		"base_cost": 60.0, "cost_mult": 1.65, "max_lv": 25,
	},
	{
		"id": "turbo_mode", "tab": "machine",
		"name": "超高速ターボ解放",
		"desc": "爆速2.2倍回転モード解禁",
		"base_cost": 600.0, "cost_mult": 1.0, "max_lv": 1,
	},

	# --- REEL TAB ---
	{
		"id": "cherry_rescue", "tab": "reel",
		"name": "チェリー救済強化",
		"desc": "左チェリー小当たり配当UP",
		"base_cost": 50.0, "cost_mult": 1.7, "max_lv": 10,
	},
	{
		"id": "trim_low", "tab": "reel",
		"name": "低絵柄カット",
		"desc": "🍒🍋を減らし高額当選UP",
		"base_cost": 150.0, "cost_mult": 2.1, "max_lv": 6,
	},
	{
		"id": "high_rate", "tab": "reel",
		"name": "⭐💎確率アップ",
		"desc": "スター＆ダイヤ出現率UP",
		"base_cost": 220.0, "cost_mult": 1.9, "max_lv": 10,
	},
	{
		"id": "seven_rate", "tab": "reel",
		"name": "777確率アップ",
		"desc": "ラッキー7出現率大幅UP",
		"base_cost": 450.0, "cost_mult": 2.2, "max_lv": 8,
	},
	{
		"id": "unlock_wild", "tab": "reel",
		"name": "🌈WILD絵柄追加",
		"desc": "全絵柄代用の虹WILDを追加",
		"base_cost": 800.0, "cost_mult": 2.4, "max_lv": 5,
	},

	# --- SYSTEM TAB ---
	{
		"id": "combo_power", "tab": "system",
		"name": "コンボ倍率強化",
		"desc": "連続当選ごとの倍率+5%/Lv",
		"base_cost": 100.0, "cost_mult": 1.85, "max_lv": 12,
	},
	{
		"id": "fever_power", "tab": "system",
		"name": "FEVER倍率＆延長",
		"desc": "FEVER配当UP＆+2秒/Lv",
		"base_cost": 260.0, "cost_mult": 2.0, "max_lv": 10,
	},
	{
		"id": "puchun_rate", "tab": "system",
		"name": "プチュン復活解放",
		"desc": "ハズレから強制777復活!",
		"base_cost": 500.0, "cost_mult": 2.3, "max_lv": 6,
	},
	{
		"id": "combo_shield", "tab": "system",
		"name": "コンボ維持シールド",
		"desc": "ハズレ時確率でコンボ維持",
		"base_cost": 380.0, "cost_mult": 2.1, "max_lv": 5,
	},
]

func _ready() -> void:
	_buckets.resize(BUCKET_COUNT)
	_buckets.fill(0.0)
	for u in UPGRADES:
		levels[u["id"]] = 0
	load_game()

func _process(delta: float) -> void:
	# Update sliding window for score/sec in O(1)
	_bucket_timer += delta
	if _bucket_timer >= BUCKET_SEC:
		_bucket_timer -= BUCKET_SEC
		_bucket_idx = (_bucket_idx + 1) % BUCKET_COUNT
		_buckets[_bucket_idx] = 0.0
		var sum: float = 0.0
		for v in _buckets:
			sum += v
		var new_sps: float = sum / (float(BUCKET_COUNT) * BUCKET_SEC)
		if absf(new_sps - score_per_sec) > 0.05:
			score_per_sec = new_sps
			score_changed.emit(score)

	# Update FEVER timer (throttled signal emission to ~16Hz)
	if fever_active:
		fever_time_left -= delta
		if fever_time_left <= 0.0:
			fever_active = false
			fever_tier = 0
			fever_time_left = 0.0
			fever_gauge = 0.0
			_fever_emit_timer = 0.0
			fever_changed.emit(fever_gauge, fever_active, fever_tier, fever_time_left)
		else:
			_fever_emit_timer += delta
			if _fever_emit_timer >= 0.06:
				_fever_emit_timer = 0.0
				fever_changed.emit(fever_gauge, fever_active, fever_tier, fever_time_left)

	# Periodic autosave every 10s
	_autosave_timer += delta
	if _autosave_timer >= 10.0:
		_autosave_timer = 0.0
		save_game()

func get_level(id: String) -> int:
	return int(levels.get(id, 0))

func get_upgrade_def(id: String) -> Dictionary:
	for u in UPGRADES:
		if u["id"] == id:
			return u
	return {}

func get_upgrade_cost(id: String) -> float:
	var u: Dictionary = get_upgrade_def(id)
	if u.is_empty():
		return 0.0
	var lv: int = get_level(id)
	return floor(float(u["base_cost"]) * pow(float(u["cost_mult"]), float(lv)))

func is_upgrade_maxed(id: String) -> bool:
	var u: Dictionary = get_upgrade_def(id)
	if u.is_empty():
		return true
	return get_level(id) >= int(u["max_lv"])

func can_buy(id: String) -> bool:
	if is_upgrade_maxed(id):
		return false
	return score >= get_upgrade_cost(id)

func buy_upgrade(id: String) -> bool:
	if not can_buy(id):
		return false
	var cost: float = get_upgrade_cost(id)
	score -= cost
	var new_lv: int = get_level(id) + 1
	levels[id] = new_lv
	if id == "auto_spin":
		auto_spin_enabled = true
	elif id == "turbo_mode":
		turbo_enabled = true
	score_changed.emit(score)
	upgrade_purchased.emit(id, new_lv)
	save_game()
	return true

func is_fever() -> bool:
	return fever_active

func get_active_lines() -> int:
	var lv: int = get_level("paylines")
	if lv >= 2:
		return 5
	elif lv == 1:
		return 3
	return 1

func get_spin_speed_mult() -> float:
	var base: float = 1.0 + float(get_level("spin_speed")) * 0.22
	if is_fever():
		base *= 1.25
	if turbo_enabled and get_level("turbo_mode") > 0:
		base *= 2.1
	return base

func get_puchun_chance() -> float:
	var lv: int = get_level("puchun_rate")
	if lv <= 0:
		return 0.0
	return minf(0.18, 0.025 + float(lv - 1) * 0.025)

func get_combo_multiplier() -> float:
	var per_combo: float = 0.10 + float(get_level("combo_power")) * 0.05
	return 1.0 + float(combo) * per_combo

func get_fever_multiplier() -> float:
	if not fever_active:
		return 1.0
	var base: float = 3.0 + float(get_level("fever_power")) * 0.8
	if fever_tier == 2:
		return base * 1.8
	elif fever_tier >= 3:
		return base * 3.2
	return base

func get_total_multiplier() -> float:
	var m: float = 1.0 + float(get_level("payout_mult")) * 0.35
	m *= get_combo_multiplier()
	m *= get_fever_multiplier()
	if next_spin_boost:
		m *= 2.0
	return m

func add_score(amount: float) -> void:
	if amount <= 0.0:
		return
	score += amount
	total_score += amount
	_buckets[_bucket_idx] += amount
	score_changed.emit(score)

func register_spin_result(result: Dictionary) -> float:
	total_spins += 1
	var final_gain: float = 0.0
	var had_boost: bool = next_spin_boost
	next_spin_boost = false

	if result["is_win"]:
		total_wins += 1
		miss_streak = 0
		combo += 1
		if combo > max_combo:
			max_combo = combo
		var mult: float = get_total_multiplier()
		if had_boost:
			mult *= 2.0
		final_gain = round(float(result["base_payout"]) * mult)
		if result["is_jackpot"]:
			total_jackpots += 1
		if result["best_symbol"] == SlotLogic.SymbolId.STAR:
			next_spin_boost = true
		add_score(final_gain)
	else:
		miss_streak += 1
		# Small miss consolation chip so every spin feels rewarding
		var chip: float = round(1.0 + float(get_level("payout_mult")) * 0.5)
		final_gain = chip
		add_score(chip)
		# Combo shield check
		var shield_chance: float = float(get_level("combo_shield")) * 0.14
		if combo > 0 and randf() >= shield_chance:
			combo = 0

	combo_changed.emit(combo)

	# FEVER gauge update
	if result["is_jackpot"]:
		trigger_fever(true)
	elif not fever_active:
		fever_gauge = minf(100.0, fever_gauge + float(result["fever_gain"]))
		if fever_gauge >= 100.0:
			trigger_fever(false)
		else:
			fever_changed.emit(fever_gauge, fever_active, fever_tier, fever_time_left)
	else:
		# Winning during FEVER slightly extends duration
		if result["is_win"]:
			fever_time_left = minf(fever_duration_max, fever_time_left + 0.35)
		fever_changed.emit(fever_gauge, fever_active, fever_tier, fever_time_left)

	return final_gain

func trigger_fever(from_jackpot: bool) -> void:
	fever_duration_max = 15.0 + float(get_level("fever_power")) * 2.0
	if not fever_active:
		fever_active = true
		fever_tier = 1
		fever_time_left = fever_duration_max
		fever_gauge = 100.0
	else:
		if from_jackpot:
			fever_tier = mini(3, fever_tier + 1)
		fever_time_left = fever_duration_max
	fever_changed.emit(fever_gauge, fever_active, fever_tier, fever_time_left)

func save_game() -> void:
	var data: Dictionary = {
		"score": score,
		"total_score": total_score,
		"total_spins": total_spins,
		"total_wins": total_wins,
		"total_jackpots": total_jackpots,
		"max_combo": max_combo,
		"auto_spin_enabled": auto_spin_enabled,
		"turbo_enabled": turbo_enabled,
		"levels": levels,
	}
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return
	var text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	score = float(d.get("score", 0.0))
	total_score = float(d.get("total_score", 0.0))
	total_spins = int(d.get("total_spins", 0))
	total_wins = int(d.get("total_wins", 0))
	total_jackpots = int(d.get("total_jackpots", 0))
	max_combo = int(d.get("max_combo", 0))
	auto_spin_enabled = bool(d.get("auto_spin_enabled", false))
	turbo_enabled = bool(d.get("turbo_enabled", false))
	var saved_lvs: Dictionary = d.get("levels", {})
	for k in levels.keys():
		if saved_lvs.has(k):
			levels[k] = int(saved_lvs[k])
	state_loaded.emit()

func reset_save() -> void:
	score = 0.0
	total_score = 0.0
	total_spins = 0
	total_wins = 0
	total_jackpots = 0
	combo = 0
	max_combo = 0
	miss_streak = 0
	auto_spin_enabled = false
	turbo_enabled = false
	fever_active = false
	fever_tier = 0
	fever_gauge = 0.0
	fever_time_left = 0.0
	next_spin_boost = false
	_buckets.fill(0.0)
	score_per_sec = 0.0
	for k in levels.keys():
		levels[k] = 0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	score_changed.emit(score)
	combo_changed.emit(combo)
	fever_changed.emit(0.0, false, 0, 0.0)
	state_loaded.emit()
