class_name ArenaDressing
extends Node3D
## 圓形場地的外觀：沙地、一圈矮牆、牆外的階梯看台。只管看得到的，不擋路、不影響判定（碰撞在 Arena）。
## 入口只有 build()：這個直徑有正式模型（assets/arena/style2/arena_<直徑>.glb，16／20／24／28）就載入它，沒有就用替身。
## 替身全部是不打光的頂點色，烤成一個網格、一個材質（一次繪製）。

## 正式場地要用它載入，不能直接 instantiate glb（原因寫在那支檔案裡）。
const ArenaLoader := preload("res://assets/arena/arena_loader.gd")

const SEGMENTS := 96
## 牆：多高、多厚（公尺）。擋不擋得住由 Arena 的碰撞決定，這裡只是畫面。
const WALL_HEIGHT := 0.8
const WALL_THICKNESS := 0.7
## 看台：16 公尺的場地幾排、直徑每多 4 公尺多一排；一排多深、每排高多少。
const STAND_ROWS := 3
const ROW_PER_DIAMETER := 4.0
const BASE_DIAMETER := 16.0
const ROW_DEPTH := 1.5
const ROW_RISE := 0.55
## 看台最外面再鋪一圈地，鏡頭不管看到哪都不會露出空的背景。
const OUTER_SKIRT := 60.0
const SAND := Color("dcb981")
const SAND_EDGE := Color("c79f66")
const SAND_MARK := Color("cfa972")
const WALL_FACE := Color("8d6f52")
const WALL_TOP := Color("c4a987")
const SEAT_TOPS: Array[Color] = [Color("a08a70"), Color("93795f")]
const SEAT_FACE := Color("6b5442")
const OUTSIDE := Color("4a3a30")
## 沙地上的深色斑點：鏡頭跟著人走時看得出在移動。每多少平方公尺一塊、多大、離牆多遠。
const MARK_AREA := 7.0
const MARK_SIZE_MIN := 0.25
const MARK_SIZE_MAX := 0.7
const MARK_MARGIN := 0.9
const MARK_HEIGHT := 0.004
const MARK_SEGMENTS := 10
const SEED := 20261224

## 直徑 28 用羅馬第二版（橢圓、金沙、柱子會擋人、鏡頭拉遠）。要退回舊的圓形場地，把這個改成 false 就好，其他都照它走。
## 命令列 -- --old-rome 也是退回舊的（比較新舊用）。要在 ArenaBounds.set_diameter() 之前決定。
static var rome_v2 := not "--old-rome" in OS.get_cmdline_user_args()

var _points := PackedVector3Array()
var _colors := PackedColorArray()


## 這個直徑的場地是不是用羅馬第二版。
static func uses_rome_v2(diameter: float) -> bool:
	return rome_v2 and roundi(diameter) == 28


static func build(arena_radius: float) -> Node3D:
	var diameter := roundi(arena_radius * 2.0)
	if uses_rome_v2(diameter):
		var rome := ArenaLoader.load_rome_v2()
		rome.name = "ArenaDressing"
		return rome
	if is_equal_approx(arena_radius * 2.0, diameter) and ResourceLoader.exists(ArenaLoader.PATH % diameter):
		var arena := ArenaLoader.load_arena(diameter)
		arena.name = "ArenaDressing"
		return arena
	var dressing := ArenaDressing.new()
	dressing.name = "ArenaDressing"
	dressing._build_mesh(arena_radius)
	return dressing


func _build_mesh(arena_radius: float) -> void:
	_add_ring(0.0, 0.0, arena_radius * 0.6, 0.0, SAND, SAND)
	_add_ring(arena_radius * 0.6, 0.0, arena_radius, 0.0, SAND, SAND_EDGE)
	_add_marks(arena_radius)
	var edge := arena_radius
	var height := WALL_HEIGHT
	_add_ring(edge, 0.0, edge, height, WALL_FACE.darkened(0.25), WALL_FACE)
	_add_ring(edge, height, edge + WALL_THICKNESS, height, WALL_TOP, WALL_TOP)
	edge += WALL_THICKNESS
	var rows := STAND_ROWS + maxi(roundi((arena_radius * 2.0 - BASE_DIAMETER) / ROW_PER_DIAMETER), 0)
	for i in rows:
		_add_ring(edge, height, edge, height + ROW_RISE, SEAT_FACE.darkened(0.2), SEAT_FACE)
		height += ROW_RISE
		var top := SEAT_TOPS[i % SEAT_TOPS.size()]
		_add_ring(edge, height, edge + ROW_DEPTH, height, top, top.darkened(0.12))
		edge += ROW_DEPTH
	_add_ring(edge, height, edge + OUTER_SKIRT, height, OUTSIDE, OUTSIDE)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var visual := MeshInstance3D.new()
	visual.name = "Ground"
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)


## 繞圓心轉一圈的面：從（離圓心 from_radius、高 from_height）到（to_radius、to_height），兩邊各一個顏色。
func _add_ring(from_radius: float, from_height: float, to_radius: float, to_height: float, from_color: Color, to_color: Color) -> void:
	for i in SEGMENTS:
		var a := Vector2.from_angle(TAU * i / SEGMENTS)
		var b := Vector2.from_angle(TAU * (i + 1) / SEGMENTS)
		var inner_a := Vector3(a.x * from_radius, from_height, a.y * from_radius)
		var inner_b := Vector3(b.x * from_radius, from_height, b.y * from_radius)
		var outer_a := Vector3(a.x * to_radius, to_height, a.y * to_radius)
		var outer_b := Vector3(b.x * to_radius, to_height, b.y * to_radius)
		_points.append_array([inner_a, outer_a, outer_b, inner_a, outer_b, inner_b])
		_colors.append_array([from_color, to_color, to_color, from_color, to_color, from_color])


func _add_marks(arena_radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var reach := arena_radius - MARK_MARGIN
	for i in roundi(PI * reach * reach / MARK_AREA):
		var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * reach
		var half := Vector2(rng.randf_range(MARK_SIZE_MIN, MARK_SIZE_MAX), 0.0)
		half.y = half.x * rng.randf_range(0.35, 0.6)
		var turn := rng.randf() * PI
		var center := Vector3(at.x, MARK_HEIGHT, at.y)
		for k in MARK_SEGMENTS:
			var a := (Vector2.from_angle(TAU * k / MARK_SEGMENTS) * half).rotated(turn)
			var b := (Vector2.from_angle(TAU * (k + 1) / MARK_SEGMENTS) * half).rotated(turn)
			_points.append_array([center, center + Vector3(a.x, 0.0, a.y), center + Vector3(b.x, 0.0, b.y)])
			_colors.append_array([SAND_MARK, SAND_MARK, SAND_MARK])
