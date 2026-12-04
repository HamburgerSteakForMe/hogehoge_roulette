class_name SlotLogic
extends RefCounted

## Handles slot symbol definitions, weighted reel rolls, payline evaluation, and reach detection.

enum SymbolId {
	CHERRY = 0,
	LEMON = 1,
	BELL = 2,
	WATERMELON = 3,
	STAR = 4,
	DIAMOND = 5,
	SEVEN = 6,
	WILD = 7,
}

const SYMBOL_COUNT: int = 8

const SYMBOL_INFO: Array[Dictionary] = [
	{"id": SymbolId.CHERRY, "name": "チェリー", "tex": "res://assets/sprites/symbols/cherry.png", "payout": 6.0, "fever": 5.0, "color": Color(1.0, 0.25, 0.45)},
	{"id": SymbolId.LEMON, "name": "レモン", "tex": "res://assets/sprites/symbols/lemon.png", "payout": 12.0, "fever": 6.0, "color": Color(1.0, 0.9, 0.2)},
	{"id": SymbolId.BELL, "name": "ベル", "tex": "res://assets/sprites/symbols/bell.png", "payout": 25.0, "fever": 9.0, "color": Color(1.0, 0.78, 0.15)},
	{"id": SymbolId.WATERMELON, "name": "スイカ", "tex": "res://assets/sprites/symbols/watermelon.png", "payout": 50.0, "fever": 15.0, "color": Color(0.25, 0.95, 0.48)},
	{"id": SymbolId.STAR, "name": "スター", "tex": "res://assets/sprites/symbols/star.png", "payout": 110.0, "fever": 20.0, "color": Color(1.0, 0.94, 0.35)},
	{"id": SymbolId.DIAMOND, "name": "ダイヤ", "tex": "res://assets/sprites/symbols/diamond.png", "payout": 280.0, "fever": 28.0, "color": Color(0.15, 0.92, 1.0)},
	{"id": SymbolId.SEVEN, "name": "ラッキー7", "tex": "res://assets/sprites/symbols/seven.png", "payout": 900.0, "fever": 100.0, "color": Color(1.0, 0.22, 0.78)},
	{"id": SymbolId.WILD, "name": "WILD", "tex": "res://assets/sprites/symbols/wild.png", "payout": 550.0, "fever": 45.0, "color": Color(0.78, 0.45, 1.0)},
]

# 5 paylines: each entry holds row indices [col0_row, col1_row, col2_row] (0=top, 1=mid, 2=bot)
const PAYLINES: Array[Array] = [
	[1, 1, 1], # Line 0: Center horizontal (always unlocked)
	[0, 0, 0], # Line 1: Top horizontal (unlocked at lines >= 3)
	[2, 2, 2], # Line 2: Bottom horizontal (unlocked at lines >= 3)
	[0, 1, 2], # Line 3: Diagonal TL -> BR (unlocked at lines >= 5)
	[2, 1, 0], # Line 4: Diagonal BL -> TR (unlocked at lines >= 5)
]

const PAYLINE_COLORS: Array[Color] = [
	Color(1.0, 0.25, 0.78, 0.95),
	Color(0.0, 0.92, 1.0, 0.95),
	Color(0.0, 0.92, 1.0, 0.95),
	Color(1.0, 0.88, 0.2, 0.95),
	Color(0.45, 1.0, 0.55, 0.95),
]

static func build_weights(gs: Node) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(SYMBOL_COUNT)
	var trim_lv: int = gs.get_level("trim_low")
	var high_lv: int = gs.get_level("high_rate")
	var seven_lv: int = gs.get_level("seven_rate")
	var wild_lv: int = gs.get_level("unlock_wild")
	var fever_boost: float = 1.65 if gs.is_fever() else 1.0

	w[SymbolId.CHERRY] = maxf(8.0, 28.0 - float(trim_lv) * 3.0)
	w[SymbolId.LEMON] = maxf(8.0, 25.0 - float(trim_lv) * 2.8)
	w[SymbolId.BELL] = 20.0
	w[SymbolId.WATERMELON] = 15.0 + float(high_lv) * 1.4
	w[SymbolId.STAR] = (10.0 + float(high_lv) * 2.2) * fever_boost
	w[SymbolId.DIAMOND] = (5.5 + float(high_lv) * 1.8) * fever_boost
	w[SymbolId.SEVEN] = (2.8 + float(seven_lv) * 1.5) * (fever_boost * 1.25 if gs.is_fever() else 1.0)
	w[SymbolId.WILD] = (float(wild_lv) * 2.6) * fever_boost
	return w

static func roll_symbol(weights: PackedFloat32Array) -> int:
	var total: float = 0.0
	for v in weights:
		total += v
	var r: float = randf() * total
	var acc: float = 0.0
	for i in range(weights.size()):
		acc += weights[i]
		if r <= acc:
			return i
	return SymbolId.CHERRY

## Generates a 3-column x 3-row grid: grid[col][row]
static func roll_grid(gs: Node) -> Array[Array]:
	var weights: PackedFloat32Array = build_weights(gs)
	var grid: Array[Array] = []
	for col in range(3):
		var column: Array[int] = [
			roll_symbol(weights),
			roll_symbol(weights),
			roll_symbol(weights),
		]
		grid.append(column)

	# During FEVER, gently nudge center line to match more frequently for high dopamine
	if gs.is_fever() and randf() < 0.28:
		var sym: int = grid[0][1]
		grid[1][1] = sym
		if randf() < 0.65:
			grid[2][1] = sym

	return grid

## Checks if reel 0 and reel 1 form a high-value reach on any active payline.
static func is_reach(grid: Array[Array], active_lines: int) -> bool:
	var count: int = mini(active_lines, PAYLINES.size())
	for i in range(count):
		var line: Array = PAYLINES[i]
		var a: int = grid[0][line[0]]
		var b: int = grid[1][line[1]]
		if a == b or a == SymbolId.WILD or b == SymbolId.WILD:
			var effective: int = b if a == SymbolId.WILD else a
			if effective >= SymbolId.STAR:
				return true
	return false

## Evaluates all active paylines and returns a detailed result dictionary.
static func evaluate(grid: Array[Array], gs: Node) -> Dictionary:
	var active_lines: int = gs.get_active_lines()
	var count: int = mini(active_lines, PAYLINES.size())
	var total_base: float = 0.0
	var total_fever: float = 0.0
	var winning_lines: Array[int] = []
	var hit_seven: bool = false
	var hit_diamond: bool = false
	var hit_star: bool = false
	var best_symbol: int = -1

	for i in range(count):
		var line: Array = PAYLINES[i]
		var s0: int = grid[0][line[0]]
		var s1: int = grid[1][line[1]]
		var s2: int = grid[2][line[2]]

		var matched: int = _match_three(s0, s1, s2)
		if matched != -1:
			winning_lines.append(i)
			var info: Dictionary = SYMBOL_INFO[matched]
			total_base += float(info["payout"])
			total_fever += float(info["fever"])
			if matched == SymbolId.SEVEN:
				hit_seven = true
			elif matched == SymbolId.DIAMOND:
				hit_diamond = true
			elif matched == SymbolId.STAR:
				hit_star = true
			if matched > best_symbol:
				best_symbol = matched

	# Cherry rescue: if no 3-of-a-kind, check left-reel cherry on center line
	var cherry_rescue: bool = false
	if winning_lines.is_empty() and grid[0][1] == SymbolId.CHERRY:
		cherry_rescue = true
		var rescue_lv: int = gs.get_level("cherry_rescue")
		total_base += 2.5 + float(rescue_lv) * 2.5
		total_fever += 3.5

	var is_win: bool = (not winning_lines.is_empty()) or cherry_rescue
	return {
		"is_win": is_win,
		"is_big": hit_diamond or hit_star or winning_lines.size() >= 2,
		"is_jackpot": hit_seven,
		"cherry_rescue": cherry_rescue,
		"base_payout": total_base,
		"fever_gain": total_fever if is_win else 2.2,
		"winning_lines": winning_lines,
		"best_symbol": best_symbol,
	}

static func _match_three(a: int, b: int, c: int) -> int:
	if a == SymbolId.WILD and b == SymbolId.WILD and c == SymbolId.WILD:
		return SymbolId.WILD
	var target: int = -1
	for s in [a, b, c]:
		if s != SymbolId.WILD:
			target = s
			break
	if target == -1:
		return SymbolId.WILD
	if (a == target or a == SymbolId.WILD) and (b == target or b == SymbolId.WILD) and (c == target or c == SymbolId.WILD):
		return target
	return -1
