class_name RunArt
extends RefCounted
## 「打進羅馬」用程式畫的圖：六種站、八張牌、派別記號。都畫在 100 × 100 的格子裡（中心是原點），照要的大小縮放。
## 用法：在 _draw 裡 RunArt.new(self, 中心, 邊長).station(entry)；牌是 perk(id)。

const INK := Color("2e1a10")
const STEEL := Color("b9c2cc")
const STEEL_DARK := Color("77828f")
const GOLD := Color("e9ae3e")
const CREAM := Color("fbeccb")
const RED := Color("b3281c")
const WOOD := Color("8a5530")
const BRICK := Color("a99c8c")
const FIRE := Color("f27a1d")
const FIRE_LIGHT := Color("ffd45a")
## 被砸飛的那個人、旁邊的人。
const FLYER := Color("d2472f")
const OTHER := Color("4a78a8")
const OUTLINE := 2.6

enum Pose { STAND, FLY, SIT, SPREAD }

var _canvas: CanvasItem
var _base: Transform2D


func _init(canvas: CanvasItem, center: Vector2, side: float) -> void:
	_canvas = canvas
	_base = Transform2D(0.0, Vector2.ONE * side / 100.0, 0.0, center)
	_canvas.draw_set_transform_matrix(_base)


## 畫完要把畫布的位移還原，後面才能接著畫別的。
func done() -> void:
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# ---------- 站 ----------

## 看資料決定畫哪一種：休息、頭目、硬仗（保證稀有）、深坑、尖刺，其他是一般。
static func station_look(entry: Dictionary) -> StringName:
	if entry["kind"] == RunData.StationKind.REST:
		return &"rest"
	if entry["kind"] == RunData.StationKind.BOSS:
		return &"boss"
	if entry["rare"]:
		return &"hard"
	for hazard: StringName in [&"pit", &"spikes"]:
		if hazard in entry["hazards"]:
			return hazard
	return &"fight"


func station(entry: Dictionary) -> void:
	match station_look(entry):
		&"rest":
			_campfire()
		&"boss":
			_bull()
		&"hard":
			_hard()
		&"pit":
			_pit()
		&"spikes":
			_spikes()
		_:
			_fight()
	done()


## 一般：圓盾，後面斜插一把劍。
func _fight() -> void:
	_sword(Vector2(2.0, -2.0), 0.78, 1.32)
	_disc(Vector2.ZERO, 34.0, Color("a5672f"))
	_canvas.draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 48, GOLD, 4.0, true)
	for i in 8:
		var at := Vector2.from_angle(TAU * i / 8.0) * 27.0
		_canvas.draw_circle(at, 2.6, CREAM, true, -1.0, true)
	_disc(Vector2.ZERO, 11.0, STEEL)
	_canvas.draw_circle(Vector2(-3.0, -3.0), 3.4, Color.WHITE, true, -1.0, true)


## 尖刺牆：左邊一道石牆，尖刺往右戳。
func _spikes() -> void:
	for y: float in [-31.0, -10.5, 10.0, 30.5]:
		_shape([Vector2(-10.0, y - 10.0), Vector2(44.0, y), Vector2(-10.0, y + 10.0)], STEEL)
		_canvas.draw_colored_polygon(PackedVector2Array([Vector2(-8.0, y + 1.0), Vector2(40.0, y), Vector2(-8.0, y + 8.0)]), STEEL_DARK)
		_canvas.draw_colored_polygon(PackedVector2Array([Vector2(27.0, y - 3.2), Vector2(44.0, y), Vector2(27.0, y + 3.2)]), RED)
	_bricks(Rect2(-42.0, -44.0, 32.0, 88.0), 4)


## 深坑：地上一個大洞，有人正往下掉。
func _pit() -> void:
	_ellipse(Vector2(0.0, 22.0), Vector2(47.0, 25.0), BRICK)
	_ellipse(Vector2(0.0, 23.0), Vector2(37.0, 18.0), Color("160c0a"))
	man(Vector2(0.0, -8.0), PI + 0.25, 1.3, FLYER, Pose.SPREAD)
	# 兩邊往下的箭頭。
	for x: float in [-27.0, 27.0]:
		_arrow(Vector2(x, -38.0), Vector2(x, -5.0), RED)


## 硬仗：骷髏，後面兩把交叉的劍。
func _hard() -> void:
	_sword(Vector2.ZERO, 0.78, 1.18)
	_sword(Vector2.ZERO, -0.78, 1.18)
	_shape([
		Vector2(-23, -16), Vector2(-15, -27), Vector2(0, -31), Vector2(15, -27), Vector2(23, -16), Vector2(24, 0), Vector2(16, 11),
		Vector2(14, 25), Vector2(-14, 25), Vector2(-16, 11), Vector2(-24, 0),
	], CREAM)
	for x: float in [-10.0, 10.0]:
		_canvas.draw_circle(Vector2(x, -4.0), 6.6, INK, true, -1.0, true)
		_canvas.draw_circle(Vector2(x, -4.0), 2.6, RED, true, -1.0, true)
	_canvas.draw_colored_polygon(PackedVector2Array([Vector2(0, 4), Vector2(4, 11), Vector2(-4, 11)]), INK)
	for x: float in [-6.0, 0.0, 6.0]:
		_line(Vector2(x, 16.0), Vector2(x, 24.0), INK, 2.2)


## 休息：營火。
func _campfire() -> void:
	_stick(Vector2(-36.0, 38.0), Vector2(34.0, 24.0), WOOD, 11.0)
	_stick(Vector2(36.0, 38.0), Vector2(-34.0, 24.0), WOOD.lightened(0.12), 11.0)
	_flame(1.0, FIRE, true)
	_flame(0.62, FIRE_LIGHT, false)
	_flame(0.3, CREAM, false)


func _flame(size: float, color: Color, outlined: bool) -> void:
	var points: Array[Vector2] = []
	for point: Vector2 in [
		Vector2(0, 0), Vector2(-19, -5), Vector2(-27, -21), Vector2(-22, -37), Vector2(-14, -29), Vector2(-9, -51), Vector2(3, -74),
		Vector2(8, -51), Vector2(15, -40), Vector2(20, -49), Vector2(27, -25), Vector2(20, -6),
	]:
		points.append(point * size + Vector2(0.0, 28.0))
	if outlined:
		_shape(points, color)
	else:
		_canvas.draw_colored_polygon(PackedVector2Array(points), color)
		# 多邊形的邊沒有抗鋸齒，補一圈同色的細線。
		_canvas.draw_polyline(PackedVector2Array(points + [points[0]] as Array[Vector2]), color, 1.2, true)


## 頭目：牛頭，兩支大角。
func _bull() -> void:
	for side: float in [-1.0, 1.0]:
		_shape([
			Vector2(14 * side, -20), Vector2(30 * side, -19), Vector2(38 * side, -29), Vector2(37 * side, -48),
			Vector2(48 * side, -31), Vector2(46 * side, -13), Vector2(34 * side, -4), Vector2(16 * side, -5),
		], CREAM)
		_shape([Vector2(20 * side, -5), Vector2(41 * side, 0), Vector2(35 * side, 9), Vector2(20 * side, 7)], Color("5b2f1e"))
	_shape([
		Vector2(-22, -22), Vector2(-8, -29), Vector2(8, -29), Vector2(22, -22), Vector2(25, 0), Vector2(17, 20), Vector2(18, 35),
		Vector2(9, 44), Vector2(-9, 44), Vector2(-18, 35), Vector2(-17, 20), Vector2(-25, 0),
	], Color("7c3f26"))
	_shape([Vector2(-16, 22), Vector2(16, 22), Vector2(17, 34), Vector2(9, 42), Vector2(-9, 42), Vector2(-17, 34)], Color("d09a78"))
	_canvas.draw_colored_polygon(PackedVector2Array([Vector2(-9, -28), Vector2(9, -28), Vector2(3, -8), Vector2(-3, -8)]), INK)
	for side: float in [-1.0, 1.0]:
		_canvas.draw_colored_polygon(PackedVector2Array([Vector2(6 * side, 4), Vector2(20 * side, -6), Vector2(18 * side, 6)]), FIRE_LIGHT)
		_canvas.draw_circle(Vector2(12 * side, 2), 2.6, RED, true, -1.0, true)
		_line(Vector2(5 * side, 1), Vector2(21 * side, -9), INK, 3.4)
		_canvas.draw_circle(Vector2(8 * side, 29), 3.0, INK, true, -1.0, true)
	_canvas.draw_arc(Vector2(0, 35), 7.5, 0.0, PI, 16, INK, 6.0, true)
	_canvas.draw_arc(Vector2(0, 35), 7.5, 0.0, PI, 16, GOLD, 3.2, true)


# ---------- 牌 ----------

## 每張牌畫出它做的事。沒畫過的牌用派別記號。
func perk(id: StringName) -> void:
	match id:
		&"wall_hurt":
			_wall_right()
			_cracks(Vector2(26.0, -4.0))
			_burst(Vector2(22.0, -4.0), 25.0, FIRE_LIGHT, 9)
			man(Vector2(2.0, -4.0), PI * 0.5, 1.6, FLYER, Pose.FLY)
			_speed(Vector2(-26.0, -4.0), 0.0, 3)
		&"wall_daze":
			_wall_right()
			man(Vector2(12.0, 18.0), -0.12, 1.65, FLYER, Pose.SIT)
			for i in 3:
				_star(Vector2(9.0, -31.0) + Vector2.from_angle(TAU * i / 3.0 + PI / 6.0) * Vector2(24.0, 11.0), 9.0)
		&"wall_blast":
			_wall_right()
			_burst(Vector2(20.0, 0.0), 42.0, FIRE, 11)
			_burst(Vector2(20.0, 0.0), 27.0, FIRE_LIGHT, 9)
			man(Vector2(19.0, 0.0), PI * 0.5, 1.15, FLYER, Pose.SPREAD)
			man(Vector2(-31.0, -25.0), -0.9, 1.05, OTHER, Pose.SPREAD)
			man(Vector2(-31.0, 28.0), -2.1, 1.05, OTHER, Pose.SPREAD)
		&"wall_triple":
			_wall_right()
			_bricks(Rect2(-50.0, -50.0, 16.0, 100.0), 5)
			var bounces: Array[Vector2] = [Vector2(-22.0, 42.0), Vector2(32.0, 22.0), Vector2(-32.0, -2.0), Vector2(32.0, -25.0)]
			for i in 3:
				_dashes(bounces[i], bounces[i + 1], INK, 4.0)
				_burst(bounces[i + 1], 12.0, FIRE_LIGHT, 8)
			man(Vector2(3.0, -33.0), -PI * 0.5 + 0.35, 1.15, FLYER, Pose.FLY)
		&"crash_hurt":
			man(Vector2(30.0, 3.0), 0.3, 1.75, OTHER, Pose.SPREAD)
			_burst(Vector2(12.0, -5.0), 19.0, FIRE_LIGHT, 9)
			man(Vector2(-19.0, -4.0), PI * 0.5, 1.6, FLYER, Pose.FLY)
			_speed(Vector2(-43.0, -4.0), 0.0, 3)
		&"crash_far":
			man(Vector2(-20.0, 27.0), -1.25, 1.2, OTHER, Pose.SPREAD)
			_burst(Vector2(-23.0, 8.0), 13.0, FIRE_LIGHT, 8)
			_dashes(Vector2(-44.0, 12.0), Vector2(0.0, -10.0), INK, 4.0)
			man(Vector2(10.0, -15.0), PI * 0.5 - 0.35, 1.4, FLYER, Pose.FLY)
			_arrow(Vector2(27.0, -24.0), Vector2(46.0, -33.0), RED)
		&"crash_chain":
			man(Vector2(-31.0, -20.0), PI * 0.5 + 0.35, 1.2, FLYER, Pose.FLY)
			_burst(Vector2(-14.0, -11.0), 12.0, FIRE_LIGHT, 8)
			man(Vector2(1.0, -1.0), PI * 0.5 + 0.35, 1.2, OTHER, Pose.FLY)
			_burst(Vector2(18.0, 9.0), 12.0, FIRE_LIGHT, 8)
			man(Vector2(32.0, 20.0), 0.7, 1.2, Color("6b9a4c"), Pose.SPREAD)
		&"crash_quake":
			for i in 3:
				_canvas.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(1.0, 0.55), 0.0, Vector2(0.0, 12.0)))
				_canvas.draw_arc(Vector2.ZERO, 17.0 + i * 13.0, 0.0, TAU, 48, Color(RED, 0.95 - i * 0.22), 5.0 - i, true)
			_canvas.draw_set_transform_matrix(_base)
			_cracks(Vector2(0.0, 12.0))
			_burst(Vector2(0.0, 10.0), 15.0, FIRE_LIGHT, 9)
			for spot: Array in [[Vector2(-34, -16), -0.8], [Vector2(0, -31), 0.0], [Vector2(34, -16), 0.8], [Vector2(-34, 31), -2.2], [Vector2(34, 31), 2.2]]:
				man(spot[0], spot[1], 0.95, OTHER, Pose.SPREAD)
		_:
			school(RunData.perk(id).get("school", &""))
	done()


## 派別記號：撞牆是一堵磚牆，撞人是兩個人撞在一起。
func school(id: StringName) -> void:
	if id == &"wall":
		_bricks(Rect2(-40.0, -34.0, 80.0, 68.0), 3)
	else:
		_burst(Vector2.ZERO, 30.0, FIRE_LIGHT, 9)
		man(Vector2(-24.0, 0.0), 0.35, 1.7, FLYER, Pose.STAND)
		man(Vector2(24.0, 0.0), -0.35, 1.7, OTHER, Pose.STAND)
	done()


## 一疊三張牌（「選一張牌」的小圖）。
func cards() -> void:
	for i in 3:
		_canvas.draw_set_transform_matrix(_base * Transform2D((i - 1) * 0.3, Vector2((i - 1) * 20.0, absf(i - 1) * 6.0)))
		_shape([Vector2(-16, -30), Vector2(16, -30), Vector2(16, 30), Vector2(-16, 30)], [CREAM, Color("8fc0ea"), GOLD][i])
	done()


# ---------- 零件 ----------

## 一個人：at 是身體中心，turn 是往右轉幾弧度（0 站著），size 1 大約 34 高。
func man(at: Vector2, turn: float, size: float, color: Color, pose: Pose) -> void:
	_canvas.draw_set_transform_matrix(_base * Transform2D(turn, Vector2.ONE * size, 0.0, at))
	var limbs: Array[Vector2] = []
	match pose:
		Pose.STAND:
			limbs = [Vector2(-10, 2), Vector2(10, 2), Vector2(-5, 17), Vector2(5, 17)]
		Pose.FLY:
			limbs = [Vector2(-9, 6), Vector2(9, 6), Vector2(-4, 19), Vector2(4, 18)]
		Pose.SIT:
			limbs = [Vector2(-9, 4), Vector2(9, 5), Vector2(-17, 7), Vector2(-15, 13)]
		Pose.SPREAD:
			limbs = [Vector2(-12, -10), Vector2(12, -10), Vector2(-9, 16), Vector2(9, 16)]
	var roots: Array[Vector2] = [Vector2(-3, -4), Vector2(3, -4), Vector2(-2, 6), Vector2(2, 6)]
	for pass_ in 2:
		var tint := INK if pass_ == 0 else color
		var extra := 3.2 if pass_ == 0 else 0.0
		for i in 4:
			_line(roots[i], limbs[i], Color("e6b489") if pass_ == 1 else tint, 4.2 + extra)
		_line(Vector2(0, -3), Vector2(0, 5), tint, 9.0 + extra)
		_canvas.draw_circle(Vector2(0, -12), 5.4 + extra * 0.5, Color("e6b489") if pass_ == 1 else tint, true, -1.0, true)
	# 頭盔與一撮紅毛。
	_canvas.draw_arc(Vector2(0, -12), 3.6, PI, TAU, 12, STEEL, 3.6, true)
	_line(Vector2(0, -18), Vector2(0, -16), RED, 3.0)
	_canvas.draw_set_transform_matrix(_base)


func _sword(at: Vector2, turn: float, size: float) -> void:
	_canvas.draw_set_transform_matrix(_base * Transform2D(turn, Vector2.ONE * size, 0.0, at))
	_shape([Vector2(-5, 18), Vector2(-5, -36), Vector2(0, -46), Vector2(5, -36), Vector2(5, 18)], STEEL)
	_canvas.draw_colored_polygon(PackedVector2Array([Vector2(0, 17), Vector2(0, -42), Vector2(4, -35), Vector2(4, 17)]), STEEL_DARK)
	_shape([Vector2(-13, 18), Vector2(13, 18), Vector2(13, 24), Vector2(-13, 24)], GOLD)
	_shape([Vector2(-4, 24), Vector2(4, 24), Vector2(4, 38), Vector2(-4, 38)], WOOD)
	_canvas.draw_set_transform_matrix(_base)


func _wall_right() -> void:
	_bricks(Rect2(34.0, -50.0, 16.0, 100.0), 5)


func _bricks(rect: Rect2, rows: int) -> void:
	_canvas.draw_rect(rect, BRICK)
	var height := rect.size.y / rows
	for i in rows:
		var y := rect.position.y + height * i
		_canvas.draw_rect(Rect2(rect.position.x, y, rect.size.x, height * 0.28), BRICK.lightened(0.22))
		if i > 0:
			_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), INK, 2.0, false)
		var columns := maxi(roundi(rect.size.x / 28.0), 1)
		for j in columns:
			var x := rect.position.x + rect.size.x * (j + (0.5 if i % 2 == 0 else 1.0)) / columns
			if x < rect.end.x - 1.0:
				_line(Vector2(x, y), Vector2(x, y + height), INK, 2.0, false)
	_canvas.draw_rect(rect, INK, false, OUTLINE)


func _cracks(at: Vector2) -> void:
	for i in 6:
		var way := Vector2.from_angle(TAU * i / 6.0 + 0.4)
		_canvas.draw_polyline(PackedVector2Array([at, at + way * 14.0 + way.orthogonal() * 4.0, at + way * 24.0, at + way * 33.0 + way.orthogonal() * 5.0]), INK, 2.4, true)


## 撞到、炸開的星芒。
func _burst(at: Vector2, radius: float, color: Color, spikes: int) -> void:
	var points: Array[Vector2] = []
	for i in spikes * 2:
		points.append(at + Vector2.from_angle(PI * i / spikes + 0.2) * (radius if i % 2 == 0 else radius * 0.58))
	_shape(points, color)


func _star(at: Vector2, radius: float) -> void:
	var points: Array[Vector2] = []
	for i in 10:
		points.append(at + Vector2.from_angle(PI * i / 5.0 - PI * 0.5) * (radius if i % 2 == 0 else radius * 0.45))
	_shape(points, FIRE_LIGHT, 2.0)


## 飛過來的速度線，往左拖。
func _speed(at: Vector2, turn: float, count: int) -> void:
	for i in count:
		var from := at + Vector2(0.0, (i - (count - 1) * 0.5) * 11.0).rotated(turn)
		_line(from, from + Vector2(-13.0 - 6.0 * (i % 2), 0.0).rotated(turn), INK, 3.4)


func _arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var way := (to - from).normalized()
	var side := way.orthogonal()
	var neck := to - way * 11.0
	_shape([from + side * 3.5, neck + side * 3.5, neck + side * 9.0, to, neck - side * 9.0, neck - side * 3.5, from - side * 3.5], color, 2.0)


func _dashes(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var count := maxi(int(from.distance_to(to) / 10.0), 1)
	for i in count:
		_line(from.lerp(to, (i + 0.15) / count), from.lerp(to, (i + 0.65) / count), color, width)


func _stick(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	_line(from, to, INK, width + OUTLINE * 2.0)
	_line(from, to, color, width)


func _disc(at: Vector2, radius: float, color: Color) -> void:
	_canvas.draw_circle(at, radius + OUTLINE, INK, true, -1.0, true)
	_canvas.draw_circle(at, radius, color, true, -1.0, true)


func _ellipse(at: Vector2, radius: Vector2, color: Color) -> void:
	var points: Array[Vector2] = []
	for i in 40:
		points.append(at + Vector2.from_angle(TAU * i / 40.0) * radius)
	_shape(points, color)


func _shape(points: Array[Vector2], color: Color, outline := OUTLINE) -> void:
	var packed := PackedVector2Array(points)
	_canvas.draw_colored_polygon(packed, color)
	packed.append(points[0])
	packed.append(points[1])
	_canvas.draw_polyline(packed, INK, outline, true)


## 兩頭圓的線。
func _line(from: Vector2, to: Vector2, color: Color, width: float, round_ends := true) -> void:
	_canvas.draw_line(from, to, color, width, true)
	if round_ends:
		_canvas.draw_circle(from, width * 0.5, color, true, -1.0, true)
		_canvas.draw_circle(to, width * 0.5, color, true, -1.0, true)
