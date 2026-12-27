class_name EliteVfx
extends MeshInstance3D
## 成名技的警示與特效，全部集中在這裡。發光的畫法在 shaders/style2/elite_glow.gdshader，這支只管形狀。
## 紅色只給「要躲的地方」；鐵白是兵器的殘影，金是菁英自己的護身。
## 每幀看 SignatureMove 現在的樣子重畫，自己不記時間，所以暫停、定格、被打斷都自動跟著。

const HEIGHT := 0.09
const EDGE := 0.1
const RED := Color(1.0, 0.045, 0.02)
## 界線、光帶畫出來比亮線寬幾倍（多的是兩側的光；著色器的 CORE 是它的倒數）。
const HALO := 4.0
## 三角形的畫法（著色器 UV2.x）。
const AREA := 0.0
const GLOW := 1.0
const BORDER := 2.0
const IRON := Color(0.95, 0.97, 1.0)
const GOLD := Color(1.0, 0.82, 0.25)
## 彈開跳斬的那一刻盾面閃多久。
const BLOCK_FLASH := 0.25
const EARTH := Color(1.0, 0.16, 0.03)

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
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/style2/elite_glow.gdshader")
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
		# 插在地上的矛腳下一圈亮光：看得出他要往哪走。
		var ring := MoveArea.circle(_move.get(&"landed_at"), 0.75).outline()
		for i in ring.size():
			_line(_ground(ring[i]), _ground(ring[(i + 1) % ring.size()]), 0.07, GOLD)
	_draw.surface_end()


func _draw_warning() -> void:
	if _move.area == null:
		return
	var points := _move.area.outline()
	_fill(points, Color(RED, 0.3))
	if _move.phase == SignatureMove.Phase.WARN:
		_fill(_move.area.outline(_move.progress()), Color(RED, 0.35))
	for i in points.size():
		_line(_ground(points[i]), _ground(points[(i + 1) % points.size()]), EDGE, Color(RED, 0.95), BORDER)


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
		"spin" when active and not _move.is_airborne():
			# 旋風：越高越寬的三層，一起繞著他轉。
			for level in 3:
				var wide := 1.35 + 0.42 * level
				for k in 2:
					var turn := _move.phase_time * (15.0 - level * 2.0) + PI * k + level * 0.7
					for i in 9:
						var a := here + Vector3(cos(turn - i * 0.2), 0.0, sin(turn - i * 0.2)) * wide + Vector3.UP * (0.35 + 0.65 * level)
						var b := here + Vector3(cos(turn - i * 0.2 - 0.2), 0.0, sin(turn - i * 0.2 - 0.2)) * wide + Vector3.UP * (0.35 + 0.65 * level)
						_line(a, b, 0.34 - i * 0.03, Color(IRON, 0.75 - i * 0.08))
		"wall" when not _move.roaring:
			var half := deg_to_rad(float(_move.data["angle"]) * 0.5)
			var flash := clampf(1.0 - float(_move.get(&"since_block")) / BLOCK_FLASH, 0.0, 1.0)
			for i in 10:
				var from := _character.facing.rotated(Vector3.UP, lerpf(-half, half, i / 10.0)) * (1.1 + 0.25 * flash)
				var to := _character.facing.rotated(Vector3.UP, lerpf(-half, half, (i + 1) / 10.0)) * (1.1 + 0.25 * flash)
				_wall_piece(here + from, here + to, absf(i - 4.5) / 4.5, GOLD.lerp(IRON, flash))
		"champion" when active and _move.get(&"wave") >= 0.0:
			var size: float = _move.get(&"wave")
			var ring := MoveArea.circle(_move.area.origin, size).outline()
			for i in ring.size():
				_line(_ground(ring[i]) + Vector3.UP * 0.15, _ground(ring[(i + 1) % ring.size()]) + Vector3.UP * 0.15, 0.5, RED, BORDER)


func _front_point() -> Vector3:
	return _move.area.origin + _move.area.direction * (_move.get(&"front") as float)


func _ground(point: Vector2) -> Vector3:
	return Vector3(point.x, HEIGHT, point.y)


func _fill(points: PackedVector2Array, color: Color) -> void:
	# 從正中間往外攤開：中間淡、靠邊濃（著色器看 UV.x）。
	var middle := Vector2.ZERO
	for point in points:
		middle += point / points.size()
	var uvs: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT]
	for i in points.size():
		_triangle(_ground(middle), _ground(points[i]), _ground(points[(i + 1) % points.size()]), color, AREA, uvs)


## 盾牆的一片光：上下淡掉、越靠兩端越淡。
func _wall_piece(from: Vector3, to: Vector3, side: float, tint: Color) -> void:
	var low := Vector3.UP * 0.05
	var high := Vector3.UP * 2.05
	_quad(from + low, from + high, to + high, to + low, Color(tint, 0.75 - side * 0.45))
	for level: Vector3 in [Vector3.UP * 0.2, Vector3.UP * 1.9]:
		_line(from + level, to + level, 0.05, Color(tint, 0.95 - side * 0.5))


## 一段線：直的那種面向鏡頭這一側，其他的平躺。width 是亮線多寬，兩側的光另外往外加。
func _line(from: Vector3, to: Vector3, width: float, color: Color, look := GLOW) -> void:
	var along := (to - from).normalized()
	var side := Vector3.RIGHT if absf(along.y) > 0.9 else Vector3(-along.z, 0.0, along.x)
	side *= width * 0.5 * (HALO if width < 0.3 else HALO * 0.6 if look == GLOW else HALO)
	_quad(from - side, from + side, to + side, to - side, color, look)


## a 到 b 橫跨光帶（UV.x 從 -1 到 1），d、c 是另一頭。
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, look := GLOW) -> void:
	var first: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.RIGHT]
	var second: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.LEFT]
	_triangle(a, b, c, color, look, first)
	_triangle(a, c, d, color, look, second)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color, look := AREA, uvs: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	var points: Array[Vector3] = [a, b, c]
	for i in 3:
		_draw.surface_set_color(color)
		_draw.surface_set_uv(uvs[i])
		_draw.surface_set_uv2(Vector2(look, 0.0))
		_draw.surface_add_vertex(points[i])
