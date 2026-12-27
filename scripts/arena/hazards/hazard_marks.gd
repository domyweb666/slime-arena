extends MeshInstance3D
## 機關畫在地上的警示（滾木與牛欄的紅帶、箭頭）。跟菁英招式的紅區用同一支 shader、同一個紅，玩家只要認一種「要躲」。
## 每幀重畫：begin() → area()、border()、arrow()… → end()。座標都是世界座標（這個節點要放在原點）。

const GLOW_SHADER := preload("res://shaders/style2/elite_glow.gdshader")
const RED := EliteVfx.RED
const HEIGHT := 0.09
const EDGE := 0.1
## 三角形的畫法（著色器 UV2.x）：填色、發光的帶子、實體的邊線。
const AREA := 0.0
const GLOW := 1.0
const BORDER := 2.0

var _draw := ImmediateMesh.new()


func _ready() -> void:
	mesh = _draw
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = GLOW_SHADER
	look.render_priority = 4
	material_override = look


func begin() -> void:
	_draw.clear_surfaces()
	_draw.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# 至少要有一個三角形，不然引擎會報錯。
	_triangle(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Color.TRANSPARENT, AREA, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func end() -> void:
	_draw.surface_end()


## 一塊地塗滿（points 是繞一圈的 X、Z）：中間淡、靠邊濃。
func area(points: PackedVector2Array, color: Color) -> void:
	var middle := Vector2.ZERO
	for point in points:
		middle += point / points.size()
	for i in points.size():
		_triangle(_ground(middle), _ground(points[i]), _ground(points[(i + 1) % points.size()]), color, AREA, [Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT])


## 那塊地的邊線。
func border(points: PackedVector2Array, color: Color) -> void:
	for i in points.size():
		line(_ground(points[i]), _ground(points[(i + 1) % points.size()]), EDGE, color, BORDER)


## 貼地的箭頭：尖端在 tip，往 direction（水平、長度 1）指，size 是從尾到尖幾公尺。
func arrow(tip: Vector3, direction: Vector3, size: float, color: Color) -> void:
	var side := Vector3(-direction.z, 0.0, direction.x) * size * 0.55
	var back := tip - direction * size
	var notch := tip - direction * size * 0.62
	var lift := Vector3.UP * (HEIGHT + 0.01 - tip.y)
	var solid: Array[Vector2] = [Vector2.RIGHT, Vector2.RIGHT, Vector2.RIGHT]
	_triangle(tip + lift, back + side + lift, notch + lift, color, AREA, solid)
	_triangle(tip + lift, notch + lift, back - side + lift, color, AREA, solid)


## 一段貼地的線。width 是亮線多寬。
func line(from: Vector3, to: Vector3, width: float, color: Color, look := GLOW) -> void:
	var along := (to - from).normalized()
	var side := Vector3(-along.z, 0.0, along.x) * width * 0.5 * EliteVfx.HALO
	var first: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.RIGHT]
	var second: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.LEFT]
	_triangle(from - side, from + side, to + side, color, look, first)
	_triangle(from - side, to + side, to - side, color, look, second)


func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, HEIGHT, point.y)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color, look: float, uvs: Array[Vector2]) -> void:
	var points: Array[Vector3] = [a, b, c]
	for i in 3:
		_draw.surface_set_color(color)
		_draw.surface_set_uv(uvs[i])
		_draw.surface_set_uv2(Vector2(look, 0.0))
		_draw.surface_add_vertex(points[i])
