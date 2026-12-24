class_name EliteVfx
extends MeshInstance3D
## 成名技的警示與特效，全部集中在這裡（簡單版，之後畫風包換成發光版只改這支）。
## 每幀看 SignatureMove 現在的樣子重畫，自己不記時間，所以暫停、定格、被打斷都自動跟著。

const HEIGHT := 0.09
const EDGE := 0.1
const RED := Color(0.93, 0.1, 0.08)
const IRON := Color(0.95, 0.97, 1.0)
const GOLD := Color(1.0, 0.82, 0.25)
const EARTH := Color(0.16, 0.09, 0.07)

var _move: SignatureMove
var _character: SlimeCharacter
var _draw := ImmediateMesh.new()


static func create(move: SignatureMove, character: SlimeCharacter) -> EliteVfx:
	var vfx := EliteVfx.new()
	vfx._move = move
	vfx._character = character
	return vfx


func _ready() -> void:
	mesh = _draw
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.render_priority = 4
	material_override = look


func _process(_delta: float) -> void:
	_draw.clear_surfaces()
	var unarmed := _character.is_alive() and _character.limits.has(StatusLimits.Kind.UNARMED) and _move is LaneMove
	if not _move.is_casting() and not unarmed:
		return
	_draw.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# 至少要有一個三角形，不然引擎會報錯。
	_triangle(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Color.TRANSPARENT)
	if _move.is_threatening():
		_draw_warning()
		_draw_action()
	if unarmed:
		_draw_spear(_move.get(&"landed_at"), Vector3.UP * 1.6)
	_draw.surface_end()


func _draw_warning() -> void:
	if _move.area == null:
		return
	var points := _move.area.outline()
	_fill(points, Color(RED, 0.3))
	if _move.phase == SignatureMove.Phase.WARN:
		_fill(_move.area.outline(_move.progress()), Color(RED, 0.35))
	for i in points.size():
		_line(_ground(points[i]), _ground(points[(i + 1) % points.size()]), EDGE, Color(RED, 0.95))


func _draw_action() -> void:
	var active := _move.phase == SignatureMove.Phase.ACTIVE
	var here := _character.global_position
	match _move.id:
		"net" when active:
			var center := _front_point() + Vector3.UP * 0.9
			for i in 8:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * 0.8
				_line(center, center + out, 0.05, IRON)
				_line(center + out, center + out.rotated(Vector3.UP, TAU / 8.0), 0.05, IRON)
				_line(center + out * 0.5, center + out.rotated(Vector3.UP, TAU / 8.0) * 0.5, 0.05, IRON)
		"spear" when active:
			_draw_spear(_front_point() + Vector3.UP * 1.0, _move.area.direction * -1.8)
			_line(here + Vector3.UP, _front_point() + Vector3.UP, 0.05, GOLD)
		"crack" when active:
			var area := _move.area
			var aside := Vector3(-area.direction.z, 0.0, area.direction.x)
			var long: float = _move.get(&"front")
			var last := area.origin
			for i in range(1, 13):
				var next := area.origin + area.direction * long * i / 12.0 + aside * (0.3 if i % 2 == 0 else -0.3)
				_line(last + Vector3.UP * 0.12, next + Vector3.UP * 0.12, 0.5, EARTH)
				last = next
		"spin" when active:
			for k in 2:
				var turn := _move.phase_time * 16.0 + PI * k
				for i in 7:
					var a := here + Vector3(cos(turn - i * 0.2), 0.0, sin(turn - i * 0.2)) * 2.1 + Vector3.UP
					var b := here + Vector3(cos(turn - i * 0.2 - 0.2), 0.0, sin(turn - i * 0.2 - 0.2)) * 2.1 + Vector3.UP
					_line(a, b, 0.4 - i * 0.05, Color(IRON, 0.85 - i * 0.1))
		"wall":
			for i in 10:
				var from := _character.facing.rotated(Vector3.UP, deg_to_rad(-70.0 + 14.0 * i)) * 1.1
				var to := _character.facing.rotated(Vector3.UP, deg_to_rad(-56.0 + 14.0 * i)) * 1.1
				_quad(here + from + Vector3.UP * 0.2, here + to + Vector3.UP * 0.2, here + to + Vector3.UP * 1.9, here + from + Vector3.UP * 1.9, Color(GOLD, 0.55))
		"champion" when active and _move.get(&"wave") >= 0.0:
			var size: float = _move.get(&"wave")
			var ring := MoveArea.circle(_move.area.origin, size).outline()
			for i in ring.size():
				_line(_ground(ring[i]) + Vector3.UP * 0.15, _ground(ring[(i + 1) % ring.size()]) + Vector3.UP * 0.15, 0.5, GOLD)


func _front_point() -> Vector3:
	return _move.area.origin + _move.area.direction * (_move.get(&"front") as float)


func _draw_spear(tip: Vector3, back: Vector3) -> void:
	_line(tip, tip + back, 0.12, IRON)


func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, HEIGHT, point.y)


func _fill(points: PackedVector2Array, color: Color) -> void:
	for i in range(1, points.size() - 1):
		_triangle(_ground(points[0]), _ground(points[i]), _ground(points[i + 1]), color)


## 一段線：直的那種面向鏡頭這一側，其他的平躺。
func _line(from: Vector3, to: Vector3, width: float, color: Color) -> void:
	var along := (to - from).normalized()
	var side := Vector3.RIGHT if absf(along.y) > 0.9 else Vector3(-along.z, 0.0, along.x)
	side *= width * 0.5
	_quad(from - side, from + side, to + side, to - side, color)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(a, b, c, color)
	_triangle(a, c, d, color)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c]:
		_draw.surface_set_color(color)
		_draw.surface_add_vertex(point)
