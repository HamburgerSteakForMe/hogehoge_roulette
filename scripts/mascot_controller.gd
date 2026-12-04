class_name MascotController
extends Node2D

## Manages Blanc (left: polite yet cheeky) & Noir (right: mesugaki cheeky)
## pixel-art mascots with 5 expression sprites, breathing/bounce motion, and cyber speech bubbles.

const MOODS: Array[String] = ["neutral", "smug", "hype", "happy", "fever"]

# Blanc: polite (敬語) yet cheeky (生意気)
const BLANC_LINES: Dictionary = {
	"idle": [
		"さっさと回して\nいただけますか？",
		"手が止まって\nおりますわよ？",
		"次の当たりに\n期待しております♡",
	],
	"miss": [
		"あらあら、運が\nありませんね〜♡",
		"まあ、こんな\nものですよね？",
		"おや？ハズレ\nばかりですね♡",
		"もう少し頑張って\nいただけます？",
	],
	"reach": [
		"おや…これは期待\nしてよろしいのです？",
		"外したら笑わせて\nいただきますわ♡",
	],
	"win": [
		"まあ、これくらいは\n当然ですよね？",
		"悪くない引き\nですわね♪",
		"少しは見直し\nましたわ♡",
	],
	"big": [
		"おおっ！中々\nやりますわね！！",
		"素晴らしい配当\nですこと！！",
	],
	"jackpot": [
		"……っ！777！？\nお見事ですわ！！",
		"脳汁が止まり\nませんねっ！！",
	],
	"fever": [
		"FEVER突入です！\n稼ぎまくりますわよ！",
		"最高潮ですねっ！\nもっと回しなさい♡",
	],
	"puchun": [
		"プチュン復活！？\n運命を捻じ曲げましたわ！",
	],
	"upgrade": [
		"良い投資ですね。\n期待しております♡",
		"どんどん強く\nなっていきますわね♪",
	],
}

# Noir: mesugaki (メスガキ口調) & cheeky (生意気)
const NOIR_LINES: Dictionary = {
	"idle": [
		"ほらほら〜、早く\n回しなよぉ！",
		"ぼーっとしてんの？\nざーこ♡",
		"もっと派手に\n稼いで見せなよ♪",
	],
	"miss": [
		"ざーこ♡ ぜんっぜん\n当たんないじゃん！",
		"ぷっ♪ 引き弱すぎ\nじゃない〜？",
		"あーあ、またハズレ♡\nかわいそー！",
		"そんなんで本当に\n当てられんの〜？",
	],
	"reach": [
		"っ！来るよ来るよ！\n外したら笑うからね！",
		"うそ、リーチじゃん！\n当ててみなよっ！",
	],
	"win": [
		"へぇ〜、ちょっとは\nやるじゃん♪",
		"まぐれでしょ〜？\nもう一回当ててよ♡",
		"おっ、ナイス〜♪\nもっと稼いでよ！",
	],
	"big": [
		"うわっ、マジで\n当てたの！？すっご！",
		"やばっ！コイン\n止まんないじゃん！！",
	],
	"jackpot": [
		"うそ、777じゃん！！\n脳汁ドバドバだねっ！！",
		"神引きすぎぃ！！\n見直しちゃったよっ！！",
	],
	"fever": [
		"FEVERきたぁーっ！！\n脳汁ぶち上げよっ！！",
		"止まんない止まんない！\n最高じゃんっ！！",
	],
	"puchun": [
		"うわっ復活777！？\nズルすぎじゃんっ！！",
	],
	"upgrade": [
		"おっ、強化じゃん！\nもっとインフレしよ♡",
		"いいじゃんいいじゃん！\nこれで爆伸びだね♪",
	],
}

var _blanc_tex: Dictionary = {}
var _noir_tex: Dictionary = {}

var _blanc_sprite: Sprite2D
var _noir_sprite: Sprite2D
var _blanc_base_pos: Vector2
var _noir_base_pos: Vector2

var _blanc_bubble: NinePatchRect
var _noir_bubble: NinePatchRect
var _blanc_label: Label
var _noir_label: Label

var _blanc_bounce: float = 0.0
var _noir_bounce: float = 0.0
var _blanc_bubble_timer: float = 0.0
var _noir_bubble_timer: float = 0.0
var _last_react_time: float = -10.0
var _breath_time: float = 0.0

func setup(font: Font, blanc_pos: Vector2, noir_pos: Vector2) -> void:
	for m in MOODS:
		_blanc_tex[m] = load("res://assets/sprites/mascots/blanc_%s.png" % m)
		_noir_tex[m] = load("res://assets/sprites/mascots/noir_%s.png" % m)

	_blanc_base_pos = blanc_pos
	_noir_base_pos = noir_pos

	_blanc_sprite = Sprite2D.new()
	_blanc_sprite.texture = _blanc_tex["neutral"]
	_blanc_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_blanc_sprite.scale = Vector2(0.26, 0.26)
	_blanc_sprite.centered = true
	_blanc_sprite.position = blanc_pos
	_blanc_sprite.z_index = 15
	add_child(_blanc_sprite)

	_noir_sprite = Sprite2D.new()
	_noir_sprite.texture = _noir_tex["neutral"]
	_noir_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_noir_sprite.scale = Vector2(0.26, 0.26)
	_noir_sprite.centered = true
	_noir_sprite.position = noir_pos
	_noir_sprite.z_index = 15
	add_child(_noir_sprite)

	# Cyber speech bubbles above each mascot
	var b_panel := _create_bubble("res://assets/sprites/ui/speech_blanc.png", font, Color(0.75, 0.96, 1.0))
	_blanc_bubble = b_panel[0]
	_blanc_label = b_panel[1]
	_blanc_bubble.position = Vector2(blanc_pos.x - 60.0, blanc_pos.y - 134.0)
	add_child(_blanc_bubble)

	var n_panel := _create_bubble("res://assets/sprites/ui/speech_noir.png", font, Color(1.0, 0.78, 0.94))
	_noir_bubble = n_panel[0]
	_noir_label = n_panel[1]
	_noir_bubble.position = Vector2(noir_pos.x - 62.0, noir_pos.y - 134.0)
	add_child(_noir_bubble)

	# Opening greeting
	react("idle", true)

func _create_bubble(tex_path: String, font: Font, text_col: Color) -> Array:
	var np := NinePatchRect.new()
	np.texture = load(tex_path)
	np.patch_margin_left = 5
	np.patch_margin_right = 5
	np.patch_margin_top = 5
	np.patch_margin_bottom = 5
	np.size = Vector2(124, 46)
	np.z_index = 25
	np.visible = false

	var lbl := Label.new()
	lbl.position = Vector2(5, 4)
	lbl.size = Vector2(114, 38)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", text_col)
	np.add_child(lbl)
	return [np, lbl]

func _process(delta: float) -> void:
	_breath_time += delta * (4.2 if GameState.fever_active else 2.2)
	var breath_b: float = sin(_breath_time) * 1.6
	var breath_n: float = sin(_breath_time + 1.4) * 1.6

	if _blanc_bounce > 0.0:
		_blanc_bounce = maxf(0.0, _blanc_bounce - delta * 4.5)
	if _noir_bounce > 0.0:
		_noir_bounce = maxf(0.0, _noir_bounce - delta * 4.5)

	var jb: float = sin(_blanc_bounce * PI) * 8.0
	var jn: float = sin(_noir_bounce * PI) * 8.0

	_blanc_sprite.position = _blanc_base_pos + Vector2(0.0, breath_b - jb)
	_noir_sprite.position = _noir_base_pos + Vector2(0.0, breath_n - jn)

	if _blanc_bubble_timer > 0.0:
		_blanc_bubble_timer -= delta
		if _blanc_bubble_timer <= 0.0:
			_blanc_bubble.visible = false
	if _noir_bubble_timer > 0.0:
		_noir_bubble_timer -= delta
		if _noir_bubble_timer <= 0.0:
			_noir_bubble.visible = false

func react(event_type: String, priority: bool = false) -> void:
	var now: float = Time.get_ticks_msec() * 0.001
	if not priority and (now - _last_react_time) < 1.35:
		return
	_last_react_time = now

	var mood: String = "neutral"
	var show_both: bool = false
	match event_type:
		"idle":
			mood = "neutral"
			show_both = true
		"miss":
			mood = "smug"
		"reach":
			mood = "hype"
			show_both = true
		"win":
			mood = "happy"
		"big":
			mood = "happy"
			show_both = true
		"jackpot", "fever", "puchun":
			mood = "fever"
			show_both = true
		"upgrade":
			mood = "happy"

	if GameState.fever_active and mood != "hype":
		mood = "fever"

	_blanc_sprite.texture = _blanc_tex[mood]
	_noir_sprite.texture = _noir_tex[mood]

	var dur: float = 3.2 if priority else 2.2
	if show_both:
		_speak_blanc(event_type, dur)
		_speak_noir(event_type, dur)
	else:
		# Alternate or pick one speaker for snappy pacing
		if randf() < 0.5:
			_speak_blanc(event_type, dur)
		else:
			_speak_noir(event_type, dur)

func _speak_blanc(event_type: String, dur: float) -> void:
	var pool: Array = BLANC_LINES.get(event_type, BLANC_LINES["idle"])
	_blanc_label.text = str(pool[randi() % pool.size()])
	_blanc_bubble.visible = true
	_blanc_bubble_timer = dur
	_blanc_bounce = 1.0

func _speak_noir(event_type: String, dur: float) -> void:
	var pool: Array = NOIR_LINES.get(event_type, NOIR_LINES["idle"])
	_noir_label.text = str(pool[randi() % pool.size()])
	_noir_bubble.visible = true
	_noir_bubble_timer = dur
	_noir_bounce = 1.0
