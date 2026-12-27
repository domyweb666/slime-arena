extends RefCounted
## 機關的模型用程式拼：木樁、木條、石塊，頂點色、一個材質、一次繪製。畫風跟角色一樣（同一套光＋描邊）。
## 用法：var made := HazardMesh.new()；made.stake(…)；add_child(made.instance("名字"))。
## 另外還有兩個給深坑用的：把地面挖一個圓洞（cut_hole）、讓貼地的東西不畫在洞上（with_hole）。

const WOOD_SHADER := preload("res://shaders/hazard_wood.gdshader")
const OUTLINE_SHADER := preload("res://shaders/style2/ink_outline.gdshader")
const FRAGMENT_START := "void fragment() {"

static var _material: ShaderMaterial
static var _hole_shaders: Dictionary[Shader, Shader] = {}

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()


## 削尖的木樁：從 base 往 direction（長度 1）伸出去。bark 是樹皮、cut 是削過的地方、tip 是尖端的顏色。
func stake(base: Vector3, direction: Vector3, length: float, radius: float, bark: Color, cut: Color, tip: Color, sides := 5) -> void:
	var across := direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := direction.cross(across)
	var seam := base.x * 3.1 + base.z * 1.7
	# 三段：樹皮、削過的、沾了顏色的尖端。每段 [從幾成, 到幾成, 起點粗細, 終點粗細, 起點顏色, 終點顏色]。
	for part: Array in [
		[0.0, 0.46, 1.0, 0.92, bark.darkened(0.45), bark],
		[0.46, 0.78, 0.92, 0.50, cut.darkened(0.18), cut],
		[0.78, 1.0, 0.50, 0.0, cut, tip],
	]:
		var slope: float = radius * (part[2] - part[3]) / (length * (part[1] - part[0]))
		for i in sides:
			var corners: Array[Vector3] = []
			var facings: Array[Vector3] = []
			var uvs: Array[Vector2] = []
			for step: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, 1), Vector2(i, 1)]:
				var angle := TAU * step.x / sides
				var out := across * cos(angle) + other * sin(angle)
				var share: float = part[0] if step.y == 0.0 else part[1]
				var thick: float = part[2] if step.y == 0.0 else part[3]
				corners.append(base + direction * (length * share) + out * (radius * thick))
				facings.append((out + direction * slope).normalized())
				uvs.append(Vector2(step.x / sides + seam, length * share + seam))
			_quad(corners, facings, uvs, [part[4], part[4], part[5], part[5]])


## 彎的木條：貼著圓心在原點、內側離圓心 from、外側 to 的圓弧，從角度 start 到 end，上面高 top、內側往下到 bottom。
func curved_beam(from: float, to: float, start: float, end: float, top: float, bottom: float, color: Color, bends := 4) -> void:
	for i in bends:
		var a := lerpf(start, end, float(i) / bends)
		var b := lerpf(start, end, float(i + 1) / bends)
		var spot := func(radius: float, angle: float, height: float) -> Vector3:
			return Vector3(cos(angle) * radius, height, sin(angle) * radius)
		var along := Vector2(a, b) * to
		_flat([spot.call(from, a, top), spot.call(from, b, top), spot.call(to, b, top), spot.call(to, a, top)], Vector3.UP,
			[Vector2(0, along.x), Vector2(0, along.y), Vector2(0.5, along.y), Vector2(0.5, along.x)], color)
		_flat([spot.call(from, a, top), spot.call(from, b, top), spot.call(from, b, bottom), spot.call(from, a, bottom)], -spot.call(1.0, (a + b) * 0.5, 0.0),
			[Vector2(0.6, along.x), Vector2(0.6, along.y), Vector2(1.0, along.y), Vector2(1.0, along.x)], color.darkened(0.25))
	# 兩頭的斷面。
	for tip: Array in [[start, -1.0], [end, 1.0]]:
		var angle: float = tip[0]
		var out := Vector3(cos(angle), 0.0, sin(angle))
		_flat([out * from + Vector3.UP * top, out * to + Vector3.UP * top, out * to + Vector3.UP * bottom, out * from + Vector3.UP * bottom],
			Vector3(-out.z, 0.0, out.x) * float(tip[1]), [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)], color.lightened(0.1))


## 一根圓木（也拿來拼鐵盆、鐵腳、門柱）：從 from 到 to，兩頭粗細可以不一樣，兩頭封起來。
## side 是側面、cut 是斷面的顏色；顏色的 a 是木紋多重（鐵與石頭給 0）。
func trunk(from: Vector3, to: Vector3, from_radius: float, to_radius: float, side: Color, cut: Color, sides := 10) -> void:
	var length := from.distance_to(to)
	assert(length > 0.001, "圓木兩頭不能在同一點")
	var direction := (to - from) / length
	var across := direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := direction.cross(across)
	var slope := (from_radius - to_radius) / length
	var no_uv: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
	for i in sides:
		var corners: Array[Vector3] = []
		var facings: Array[Vector3] = []
		var uvs: Array[Vector2] = []
		for step: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, 1), Vector2(i, 1)]:
			var angle := TAU * step.x / sides
			var out := across * cos(angle) + other * sin(angle)
			corners.append((from if step.y == 0.0 else to) + out * (from_radius if step.y == 0.0 else to_radius))
			facings.append((out + direction * slope).normalized())
			uvs.append(Vector2(step.x / sides, length * step.y))
		_quad(corners, facings, uvs, [side, side, side, side])
		var first := across * cos(TAU * i / sides) + other * sin(TAU * i / sides)
		var second := across * cos(TAU * (i + 1) / sides) + other * sin(TAU * (i + 1) / sides)
		_flat([from, from + first * from_radius, from + second * from_radius, from], -direction, no_uv, cut)
		_flat([to, to + first * to_radius, to + second * to_radius, to], direction, no_uv, cut)


## 貼地的一圈（圓心在原點）。
func ring(from: float, to: float, height: float, color: Color, sides := 48) -> void:
	for i in sides:
		var a := Vector3(cos(TAU * i / sides), 0.0, sin(TAU * i / sides))
		var b := Vector3(cos(TAU * (i + 1) / sides), 0.0, sin(TAU * (i + 1) / sides))
		var lift := Vector3.UP * height
		_flat([a * from + lift, b * from + lift, b * to + lift, a * to + lift], Vector3.UP, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], color)


## 一塊碎石：壓扁的不規則多面體，半埋在地裡。
func rock(at: Vector3, size: Vector3, color: Color, rng: RandomNumberGenerator) -> void:
	const SIDES := 6
	var turn := rng.randf() * TAU
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for i in SIDES:
		var out := Vector3(cos(TAU * i / SIDES + turn), 0.0, sin(TAU * i / SIDES + turn)) * rng.randf_range(0.8, 1.1)
		low.append(at + out * size + Vector3.DOWN * 0.03)
		high.append(at + out * size * 0.62 + Vector3.UP * size.y * rng.randf_range(0.75, 1.05))
	var paint := Color(color, 0.0)
	var top := at + Vector3.UP * size.y
	for i in SIDES:
		var j := (i + 1) % SIDES
		var side := (low[i] + low[j]) * 0.5 - at
		_flat([low[i], low[j], high[j], high[i]], (side.normalized() + Vector3.UP * 0.5).normalized(), [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], paint)
		_flat([high[i], high[j], top, top], Vector3.UP, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], paint.lightened(0.08))


func instance(node_name: String) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var visual := MeshInstance3D.new()
	visual.name = node_name
	visual.mesh = mesh
	visual.material_override = material()
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual


## 全部機關共用的材質（含描邊）。
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = WOOD_SHADER
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		_material.next_pass = outline
	return _material


func _flat(corners: Array[Vector3], facing: Vector3, uvs: Array[Vector2], color: Color) -> void:
	_quad(corners, [facing, facing, facing, facing], uvs, [color, color, color, color])


## 四個角照順序繞一圈；正面朝 facings 那邊。縮成三角形的一邊會自己略過。
func _quad(corners: Array[Vector3], facings: Array[Vector3], uvs: Array[Vector2], colors: Array[Color]) -> void:
	for corner: Vector3i in [Vector3i(0, 1, 2), Vector3i(0, 2, 3)]:
		var normal := (corners[corner.y] - corners[corner.x]).cross(corners[corner.z] - corners[corner.x])
		if normal.length_squared() < 1e-12:
			continue
		# Godot 的正面是順時針。
		var order := [corner.x, corner.y, corner.z] if normal.dot(facings[corner.x]) < 0.0 else [corner.x, corner.z, corner.y]
		for i: int in order:
			_points.append(corners[i])
			_normals.append(facings[i])
			_uvs.append(uvs[i])
			_colors.append(colors[i].srgb_to_linear())


# ---------- 給深坑用的 ----------

## 把 node 的地面挖掉一個圓洞（世界的 center、半徑 radius，用 sides 邊形），回傳新的網格，原本的不動。
static func cut_hole(node: MeshInstance3D, center: Vector3, radius: float, sides := 48) -> ArrayMesh:
	var cut := ArrayMesh.new()
	var walls: Array[Vector2] = []
	for i in sides:
		walls.append(Vector2.from_angle(TAU * (i + 0.5) / sides))
	var reach := radius * cos(PI / sides)
	var place := node.global_transform
	for surface in node.mesh.get_surface_count():
		var source := node.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var order := PackedInt32Array(range(points.size()))
		if source[Mesh.ARRAY_INDEX] != null:
			order = source[Mesh.ARRAY_INDEX]
		var kept: Array[Array] = []
		for t in range(0, order.size(), 3):
			var corners: Array[Array] = []
			for k in 3:
				var i := order[t + k]
				var world := place * points[i] - center
				corners.append([
					Vector2(world.x, world.z), points[i],
					source[Mesh.ARRAY_NORMAL][i] if source[Mesh.ARRAY_NORMAL] != null else Vector3.UP,
					source[Mesh.ARRAY_TEX_UV][i] if source[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO,
					source[Mesh.ARRAY_COLOR][i] if source[Mesh.ARRAY_COLOR] != null else Color.WHITE,
				])
			_cut_triangle(corners, walls, reach, kept)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var out_points := PackedVector3Array()
		var out_normals := PackedVector3Array()
		var out_uvs := PackedVector2Array()
		var out_colors := PackedColorArray()
		for corner in kept:
			out_points.append(corner[1])
			out_normals.append(corner[2])
			out_uvs.append(corner[3])
			out_colors.append(corner[4])
		arrays[Mesh.ARRAY_VERTEX] = out_points
		arrays[Mesh.ARRAY_NORMAL] = out_normals
		arrays[Mesh.ARRAY_TEX_UV] = out_uvs
		arrays[Mesh.ARRAY_COLOR] = out_colors
		cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		cut.surface_set_material(surface, node.mesh.surface_get_material(surface))
	return cut


## 一片三角形減掉洞：洞的每一邊把外面那塊切下來留著，剩在裡面的再切下一邊，最後剩下的就是洞，丟掉。
static func _cut_triangle(corners: Array[Array], walls: Array[Vector2], reach: float, kept: Array[Array]) -> void:
	# 整片在某一邊的外面：不用切。
	for wall in walls:
		if corners.all(func(corner: Array) -> bool: return wall.dot(corner[0]) >= reach):
			kept.append_array(corners)
			return
	var rest := corners
	for wall in walls:
		var outside := _clip(rest, wall, reach, 1.0)
		for i in range(1, outside.size() - 1):
			kept.append_array([outside[0], outside[i], outside[i + 1]])
		rest = _clip(rest, wall, reach, -1.0)
		if rest.size() < 3:
			return


static func _clip(shape: Array[Array], wall: Vector2, reach: float, side: float) -> Array[Array]:
	var left: Array[Array] = []
	for i in shape.size():
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		var from := (wall.dot(a[0]) - reach) * side
		var to := (wall.dot(b[0]) - reach) * side
		if from >= 0.0:
			left.append(a)
		if (from > 0.0 and to < 0.0) or (from < 0.0 and to > 0.0):
			var share := from / (from - to)
			left.append(range(a.size()).map(func(k: int) -> Variant: return lerp(a[k], b[k], share)))
	return left


## 同一支 shader，只多一條：hole（x、z、半徑）裡面不畫。貼地的影子用，才不會浮在洞上。
## 直接從原本那支改出來，原本的改了這裡會跟著改。
static func with_hole(source: Shader) -> Shader:
	if not _hole_shaders.has(source):
		var made := Shader.new()
		made.code = source.code.replace(FRAGMENT_START, "uniform vec3 hole = vec3(0.0);\n%s\n\tvec3 hole_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\tif (distance(hole_at.xz, hole.xy) < hole.z) {\n\t\tdiscard;\n\t}" % FRAGMENT_START)
		assert(made.code != source.code, "這支 shader 沒有「%s」，挖不了洞" % FRAGMENT_START)
		_hole_shaders[source] = made
	return _hole_shaders[source]
