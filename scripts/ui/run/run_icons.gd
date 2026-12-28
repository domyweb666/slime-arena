extends RefCounted
## 「打進羅馬」用程式畫的色塊圖示（新介面 Kit 的畫法：色塊加深色粗描邊），沒有貼圖。
## 沒有 class_name，要用的檔自己 preload：const Icons := preload("res://scripts/ui/run/run_icons.gd")
## 用法：在 _draw 裡 Icons.paint(self, &"heart", 圓心, 半徑)。圖示畫在這個圓裡面，大約占滿。
## 有哪些：
##   規則   spikes 尖刺牆、pit 深坑、spikepit 刺牆加深坑、brazier 火盆、log 滾木、ring 小擂台、pen 牛欄、bounty 懸賞、siege 圍攻
##   站     rest 營火、shop 商人的攤子、event 怪事的問號、swords 交叉的劍（硬仗、還不知道是哪一場）
##   其他   heart 愛心、medal 星星徽章、bolt 閃電（跳斬的強化）
##   商人賣的 chicken 雞腿、drum 戰鼓
## 沒有的名字會報錯。

const T := KitColors.Tone
## 色塊的顏色：牆與劍身、木頭、木頭切面、火、火心、沙、鐵。
const WALL := Color("e4def0")
const LOG := Color("b0703a")
const LOG_END := Color("e2b476")
const FLAME := Color("ff7a1a")
const FLAME_CORE := Color("ffe24a")
const SAND := Color("e6d9b8")
const IRON := Color("7d7896")
## 雞腿的肉、肉上亮的那一塊。
const MEAT := Color("d9792b")
const MEAT_SHINE := Color("f2a65a")
const GOLD := KitColors.TITLE_FACE
const GOLD_SHADE := KitColors.TITLE_SHADE
## 描邊是半徑的幾分之幾。
const EDGE := 0.07
const FLAME_SHAPE: Array[Vector2] = [
	Vector2(0.04, -0.86), Vector2(0.3, -0.4), Vector2(0.48, 0.02), Vector2(0.34, 0.36),
	Vector2(0.0, 0.48), Vector2(-0.34, 0.36), Vector2(-0.48, 0.02), Vector2(-0.24, -0.34),
]

const NAMES: Array[StringName] = [
	&"spikes", &"pit", &"spikepit", &"brazier", &"log", &"ring", &"pen", &"bounty", &"siege",
	&"rest", &"shop", &"event", &"swords", &"heart", &"medal", &"bolt", &"chicken", &"drum",
]


static func has(icon: StringName) -> bool:
	return icon in NAMES


## 在 canvas 上以 at 為圓心、r 為半徑畫一個圖示。
static func paint(canvas: CanvasItem, icon: StringName, at: Vector2, r: float) -> void:
	match icon:
		&"spikes":
			_spikes(canvas, at, r)
		&"pit":
			_pit(canvas, at, r)
		&"spikepit":
			_spikes(canvas, at + Vector2(0.0, -0.36) * r, r * 0.62)
			_hole(canvas, at + Vector2(0.0, 0.42) * r, r * 0.86)
		&"brazier":
			_brazier(canvas, at, r)
		&"log":
			_log(canvas, at, r)
		&"ring":
			_ring(canvas, at, r)
		&"pen":
			_pen(canvas, at, r)
		&"bounty":
			_crown(canvas, at, r)
		&"siege":
			_siege(canvas, at, r)
		&"rest":
			_campfire(canvas, at, r)
		&"shop":
			_stall(canvas, at, r)
		&"event":
			_question(canvas, at, r)
		&"swords":
			_swords(canvas, at, r)
		&"heart":
			_heart(canvas, at, r)
		&"medal":
			_medal(canvas, at, r)
		&"bolt":
			_bolt(canvas, at, r)
		&"chicken":
			_chicken(canvas, at, r)
		&"drum":
			_drum(canvas, at, r)
		_:
			push_error("[RunIcons] 沒有這個圖示：%s" % icon)


## 一塊有深色描邊的色塊。points 是畫布上的點；outline 是描邊多粗。
static func shape(canvas: CanvasItem, points: Array, fill: Color, outline: float) -> void:
	var packed := PackedVector2Array(points)
	# 往外長一圈當描邊：點的順序要是逆時針，不然會被當成洞、往裡縮。
	if Geometry2D.is_polygon_clockwise(packed):
		packed.reverse()
	if outline > 0.0:
		for grown in Geometry2D.offset_polygon(packed, outline, Geometry2D.JOIN_ROUND):
			canvas.draw_colored_polygon(grown, KitColors.OUTLINE)
	canvas.draw_colored_polygon(packed, fill)


static func ellipse(at: Vector2, radius: Vector2, steps := 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps:
		points.append(at + Vector2.from_angle(TAU * i / steps) * radius)
	return points


## 以圓心為原點、半徑當 1 寫的點，換成畫布上的點。
static func _at(at: Vector2, r: float, points: Array) -> Array:
	return points.map(func(point: Vector2) -> Vector2: return at + point * r)


## 一顆有描邊的圓點。
static func _dot(canvas: CanvasItem, at: Vector2, radius: float, fill: Color, outline: float) -> void:
	if outline > 0.0:
		canvas.draw_circle(at, radius + outline, KitColors.OUTLINE, true, -1.0, true)
	canvas.draw_circle(at, radius, fill, true, -1.0, true)


# ---------- 規則 ----------

## 尖刺牆：一截牆，上面三根尖刺。
static func _spikes(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for x: float in [-0.46, 0.0, 0.46]:
		shape(canvas, _at(at, r, [Vector2(x - 0.22, 0.2), Vector2(x, -0.66), Vector2(x + 0.22, 0.2)]), KitColors.WHITE, r * EDGE)
	shape(canvas, _at(at, r, [Vector2(-0.74, 0.16), Vector2(0.74, 0.16), Vector2(0.74, 0.56), Vector2(-0.74, 0.56)]), WALL, r * EDGE)


## 深坑：地上一個洞，上面一個往下的箭頭。
static func _pit(canvas: CanvasItem, at: Vector2, r: float) -> void:
	_hole(canvas, at + Vector2(0.0, 0.24) * r, r)
	shape(canvas, _at(at, r, [
		Vector2(-0.11, -0.78), Vector2(0.11, -0.78), Vector2(0.11, -0.4), Vector2(0.3, -0.4),
		Vector2(0.0, -0.02), Vector2(-0.3, -0.4), Vector2(-0.11, -0.4),
	]), KitColors.face(T.RED), r * EDGE)


## 地上的洞：沙色的邊，裡面是黑的。
static func _hole(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, Array(ellipse(at, Vector2(0.8, 0.44) * r)), SAND, r * EDGE)
	canvas.draw_colored_polygon(ellipse(at + Vector2(0.0, 0.04) * r, Vector2(0.58, 0.28) * r), KitColors.OUTLINE)


## 火盆：三腳架上一個鐵盆，盆裡一團火。
static func _brazier(canvas: CanvasItem, at: Vector2, r: float) -> void:
	_flame(canvas, at + Vector2(0.0, -0.3) * r, r * 0.72)
	shape(canvas, _at(at, r, [Vector2(-0.14, 0.34), Vector2(0.14, 0.34), Vector2(0.4, 0.8), Vector2(-0.4, 0.8)]), IRON.darkened(0.25), r * EDGE)
	shape(canvas, _at(at, r, [Vector2(-0.7, -0.04), Vector2(0.7, -0.04), Vector2(0.44, 0.4), Vector2(-0.44, 0.4)]), IRON, r * EDGE)


## 一團火：外面橘的，裡面黃的。
static func _flame(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, _at(at, r, FLAME_SHAPE), FLAME, r * EDGE)
	var core := PackedVector2Array()
	for point in FLAME_SHAPE:
		core.append(at + (Vector2(0.0, 0.22) + (point - Vector2(0.0, 0.22)) * 0.5) * r)
	canvas.draw_colored_polygon(core, FLAME_CORE)


## 滾木：一根橫的大木頭，看得到切面的年輪，旁邊兩道滾過來的風。
static func _log(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for line: Array in [[-0.74, -0.22, -0.62], [-0.5, 0.2, 0.66]]:
		shape(canvas, _at(at, r, [
			Vector2(line[0], line[2] - 0.055), Vector2(line[1], line[2] - 0.055), Vector2(line[1], line[2] + 0.055), Vector2(line[0], line[2] + 0.055),
		]), KitColors.WHITE, r * EDGE)
	shape(canvas, _at(at, r, [Vector2(-0.8, -0.36), Vector2(0.44, -0.36), Vector2(0.44, 0.36), Vector2(-0.8, 0.36)]), LOG, r * EDGE)
	shape(canvas, Array(ellipse(at + Vector2(0.44, 0.0) * r, Vector2(0.24, 0.36) * r)), LOG_END, r * EDGE)
	canvas.draw_colored_polygon(ellipse(at + Vector2(0.44, 0.0) * r, Vector2(0.1, 0.16) * r), LOG)


## 小擂台：外面一大圈毒，中間只剩一小塊沙地。
static func _ring(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, Array(ellipse(at, Vector2(0.86, 0.7) * r)), KitColors.face(T.PURPLE), r * EDGE)
	canvas.draw_colored_polygon(ellipse(at, Vector2(0.7, 0.56) * r), KitColors.shade(T.PURPLE))
	shape(canvas, Array(ellipse(at, Vector2(0.4, 0.3) * r)), SAND, r * EDGE)


## 牛欄：一顆正面的牛頭。兩隻往上往內彎的白角（不往兩邊張開：圓牌左上角會放硬仗的小紅牌，張太開會被蓋住一隻）、兩片耳朵、咖啡色的臉、淺色的鼻子上兩個鼻孔、一對紅眼睛。
static func _pen(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for side: float in [-1.0, 1.0]:
		shape(canvas, _at(at, r, [
			Vector2(0.14 * side, -0.42), Vector2(0.4 * side, -0.32), Vector2(0.58 * side, -0.48), Vector2(0.5 * side, -0.72),
			Vector2(0.3 * side, -0.9), Vector2(0.36 * side, -0.68), Vector2(0.32 * side, -0.54),
		]), KitColors.WHITE, r * EDGE)
		shape(canvas, _at(at, r, [Vector2(0.44 * side, -0.14), Vector2(0.8 * side, -0.02), Vector2(0.46 * side, 0.12)]), LOG.darkened(0.25), r * EDGE)
	shape(canvas, _at(at, r, [
		Vector2(-0.44, -0.42), Vector2(0.44, -0.42), Vector2(0.52, -0.06), Vector2(0.34, 0.46), Vector2(-0.34, 0.46), Vector2(-0.52, -0.06),
	]), LOG, r * EDGE)
	shape(canvas, Array(ellipse(at + Vector2(0.0, 0.46) * r, Vector2(0.4, 0.26) * r)), LOG_END, r * EDGE)
	for side: float in [-1.0, 1.0]:
		canvas.draw_circle(at + Vector2(0.15 * side, 0.46) * r, r * 0.07, KitColors.OUTLINE, true, -1.0, true)
		_dot(canvas, at + Vector2(0.24 * side, -0.06) * r, r * 0.09, KitColors.face(T.RED), r * EDGE * 0.7)


## 懸賞：一頂金冠。
static func _crown(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, _at(at, r, [
		Vector2(-0.64, 0.3), Vector2(-0.76, -0.4), Vector2(-0.36, -0.04), Vector2(0.0, -0.62),
		Vector2(0.36, -0.04), Vector2(0.76, -0.4), Vector2(0.64, 0.3),
	]), GOLD, r * EDGE)
	shape(canvas, _at(at, r, [Vector2(-0.66, 0.28), Vector2(0.66, 0.28), Vector2(0.66, 0.6), Vector2(-0.66, 0.6)]), GOLD_SHADE, r * EDGE)
	for x: float in [-0.4, 0.0, 0.4]:
		canvas.draw_circle(at + Vector2(x, 0.44) * r, r * 0.08, KitColors.face(T.RED) if x == 0.0 else KitColors.WHITE, true, -1.0, true)


## 圍攻：三面都有人朝中間的你壓過來。
static func _siege(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for turn: float in [-90.0, 30.0, 150.0]:
		var way := Vector2.from_angle(deg_to_rad(turn))
		var across := way.orthogonal()
		shape(canvas, [
			at + (way * 0.3) * r, at + (way * 0.84 + across * 0.34) * r, at + (way * 0.7) * r, at + (way * 0.84 - across * 0.34) * r,
		], KitColors.face(T.RED), r * EDGE)
	_dot(canvas, at, r * 0.17, KitColors.WHITE, r * EDGE)


# ---------- 站 ----------

## 營火：兩根交叉的木頭，上面一團火。
static func _campfire(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for turn: float in [-0.26, 0.26]:
		var along := Vector2.from_angle(turn) * r * 0.7
		var across := along.orthogonal().normalized() * r * 0.13
		var middle := at + Vector2(0.0, 0.52) * r
		shape(canvas, [middle - along - across, middle + along - across, middle + along + across, middle - along + across], LOG, r * EDGE)
	_flame(canvas, at, r)


## 商人：紅白條紋棚子的攤子，檯面上一枚金幣。
static func _stall(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, _at(at, r, [Vector2(-0.6, -0.2), Vector2(0.6, -0.2), Vector2(0.6, 0.66), Vector2(-0.6, 0.66)]), KitColors.shade(T.CREAM), r * EDGE)
	shape(canvas, _at(at, r, [Vector2(-0.66, 0.2), Vector2(0.66, 0.2), Vector2(0.66, 0.42), Vector2(-0.66, 0.42)]), LOG, r * EDGE)
	_dot(canvas, at + Vector2(0.0, -0.0) * r, r * 0.13, GOLD, r * EDGE * 0.8)
	var top: Array[float] = [-0.62, -0.31, 0.0, 0.31, 0.62]
	var bottom: Array[float] = [-0.84, -0.42, 0.0, 0.42, 0.84]
	shape(canvas, _at(at, r, [Vector2(top[0], -0.7), Vector2(top[4], -0.7), Vector2(bottom[4], -0.2), Vector2(bottom[0], -0.2)]), KitColors.WHITE, r * EDGE)
	for i: int in [0, 2]:
		canvas.draw_colored_polygon(PackedVector2Array(_at(at, r, [
			Vector2(top[i], -0.7), Vector2(top[i + 1], -0.7), Vector2(bottom[i + 1], -0.2), Vector2(bottom[i], -0.2),
		])), KitColors.face(T.RED))


## 怪事：一個大問號。
static func _question(canvas: CanvasItem, at: Vector2, r: float) -> void:
	text(canvas, at + Vector2(0.0, 0.02) * r, "?", r * 1.7, KitColors.face(T.PURPLE))


## 兩把交叉的劍。
static func _swords(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for side: float in [-1.0, 1.0]:
		var along := Vector2(side, -1.0).normalized()
		var across := along.orthogonal()
		var from := at - along * 0.1 * r
		var quad := func(start: float, stop: float, half: float) -> Array:
			return [
				from + (along * start - across * half) * r, from + (along * stop - across * half) * r,
				from + (along * stop + across * half) * r, from + (along * start + across * half) * r,
			]
		shape(canvas, quad.call(-0.74, -0.4, 0.08), LOG, r * EDGE)
		shape(canvas, [
			from + (along * -0.4 - across * 0.11) * r, from + (along * 0.72 - across * 0.11) * r, from + along * 0.96 * r,
			from + (along * 0.72 + across * 0.11) * r, from + (along * -0.4 + across * 0.11) * r,
		], WALL, r * EDGE)
		shape(canvas, quad.call(-0.48, -0.34, 0.3), GOLD, r * EDGE)


# ---------- 其他 ----------

## 愛心：紅色，左上一點亮。
static func _heart(canvas: CanvasItem, at: Vector2, r: float) -> void:
	var points: Array[Vector2] = []
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		points.append(at + (Vector2(x, y) / 18.5 + Vector2(0.0, -0.1)) * r)
	shape(canvas, points, KitColors.face(T.RED), r * 0.1)
	canvas.draw_set_transform(at + Vector2(-0.4, -0.42) * r, deg_to_rad(-30.0), Vector2(0.2, 0.11) * r)
	canvas.draw_circle(Vector2.ZERO, 1.0, KitColors.BALL_SHINE, true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


## 星星徽章：紅色的圓牌上一顆金色的星。
static func _medal(canvas: CanvasItem, at: Vector2, r: float) -> void:
	var depth := r * 0.12
	var face := Kit.draw_ball(canvas, at - Vector2(0.0, depth * 0.5), r * 0.92 - depth * 0.5, T.RED, 0.0, depth, r * 0.14, r * 0.1)
	var star: Array[Vector2] = []
	for i in 10:
		star.append(face + Vector2.from_angle(-PI * 0.5 + TAU * i / 10.0) * r * (0.52 if i % 2 == 0 else 0.23))
	shape(canvas, star, GOLD, r * EDGE)


## 閃電：跳斬的強化。
static func _bolt(canvas: CanvasItem, at: Vector2, r: float) -> void:
	shape(canvas, _at(at, r, [
		Vector2(0.16, -0.86), Vector2(-0.5, 0.12), Vector2(-0.06, 0.12), Vector2(-0.2, 0.86), Vector2(0.5, -0.16), Vector2(0.06, -0.16),
	]), GOLD, r * 0.09)


# ---------- 商人賣的 ----------

## 雞腿：右上一大塊肉，左下一根骨頭。
static func _chicken(canvas: CanvasItem, at: Vector2, r: float) -> void:
	var along := Vector2(-1.0, 1.0).normalized()
	var across := along.orthogonal()
	var from := at + Vector2(-0.04, 0.04) * r
	var tip := from + along * 0.74 * r
	var bone := [from - across * 0.1 * r, tip - across * 0.1 * r, tip + across * 0.1 * r, from + across * 0.1 * r]
	var knobs: Array[Vector2] = [tip + (along * 0.06 + across * 0.13) * r, tip + (along * 0.06 - across * 0.13) * r]
	# 骨頭與兩顆骨節先連描邊畫一次，再把裡面補白，接起來才是一整塊。
	for knob in knobs:
		_dot(canvas, knob, r * 0.14, KitColors.WHITE, r * EDGE)
	shape(canvas, bone, KitColors.WHITE, r * EDGE)
	for knob in knobs:
		_dot(canvas, knob, r * 0.14, KitColors.WHITE, 0.0)
	var meat: Array[Vector2] = []
	var shine := PackedVector2Array()
	for i in 28:
		var around := Vector2.from_angle(TAU * i / 28.0)
		meat.append(at + (Vector2(0.2, -0.2) + (around * Vector2(0.66, 0.5)).rotated(-PI * 0.25)) * r)
		shine.append(at + (Vector2(0.3, -0.38) + (around * Vector2(0.3, 0.13)).rotated(-PI * 0.25)) * r)
	shape(canvas, meat, MEAT, r * EDGE)
	canvas.draw_colored_polygon(shine, MEAT_SHINE)


## 戰鼓：紅色的鼓身、米色的鼓面，上面兩根交叉的鼓棒。
static func _drum(canvas: CanvasItem, at: Vector2, r: float) -> void:
	var body: Array[Vector2] = [at + Vector2(0.66, -0.06) * r]
	for i in 13:
		body.append(at + (Vector2(0.0, 0.42) + Vector2.from_angle(PI * i / 12.0) * Vector2(0.66, 0.3)) * r)
	body.append(at + Vector2(-0.66, -0.06) * r)
	shape(canvas, body, KitColors.face(T.RED), r * EDGE)
	for x: float in [-0.33, 0.0, 0.33]:
		canvas.draw_line(at + Vector2(x, 0.2 + 0.06 * (1.0 - absf(x) * 2.0)) * r, at + Vector2(x, 0.52 + 0.1 * (1.0 - absf(x) * 2.0)) * r, GOLD, r * 0.07, true)
	shape(canvas, Array(ellipse(at + Vector2(0.0, -0.06) * r, Vector2(0.66, 0.3) * r)), SAND, r * EDGE)
	for side: float in [-1.0, 1.0]:
		var head := at + Vector2(0.16 * side, -0.2) * r
		var tail := at + Vector2(0.62 * side, -0.82) * r
		var across := (tail - head).orthogonal().normalized() * r * 0.06
		shape(canvas, [head - across, tail - across, tail + across, head + across], LOG, r * EDGE)
		_dot(canvas, head, r * 0.12, LOG_END, r * EDGE)


## 以 at 為中心寫一個粗描邊的字（問號、勾不了的記號）。
static func text(canvas: CanvasItem, at: Vector2, words: String, font_size: float, color: Color) -> void:
	var font := (canvas as Control).get_theme_default_font() if canvas is Control else ThemeDB.fallback_font
	Kit.draw_text(canvas, font, at, words, roundi(font_size), color, roundi(maxf(font_size * 0.2, 6.0)))
