class_name GrassClump
extends RefCounted
## 新場景草叢的「一叢草」（2026-12-17 多米：草要堆疊，參考他給的 arcade_grass 那叢）：
## 一叢十幾片粗短的草葉，中間高、外圈矮、往外撇，葉子是折一道的 V 形（有亮暗面），根部深、葉尖亮。
## 程式直接長出網格（不用外部模型），三種變化共用；草叢把很多叢密密排在圓裡，彼此疊在一起，看起來是一整團草。
## 大小：寬約 1、高 1（公尺，縮放 1 時），底部中心在原點。上色與微風搖擺在 shaders/grass_clump.gdshader。

const SHADER := preload("res://shaders/grass_clump.gdshader")
## 根部、中段、葉尖的顏色（偏青的草綠，跟玩家亮黃綠的史萊姆分得開）。
const ROOT_COLOR := Color("24523b")
const MID_COLOR := Color("328464")
const TIP_COLOR := Color("5daf8d")
const VARIANTS := 3
## 內圈幾片、外圈幾片。
const INNER_BLADES := 4
const OUTER_BLADES := 8
## 一片葉子從根到尖分幾段（最後一段收成尖）。
const ROWS: Array[float] = [0.0, 0.4, 0.75, 0.9]

static var _meshes: Array[ArrayMesh] = []
static var _material: ShaderMaterial


## 第 variant 種草叢的網格（0 到 VARIANTS - 1）。
static func mesh(variant: int) -> ArrayMesh:
	if _meshes.is_empty():
		for i in VARIANTS:
			_meshes.append(_build(20261217 + i * 101))
	return _meshes[variant % VARIANTS]


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


static func _build(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := INNER_BLADES + OUTER_BLADES
	var start := rng.randf() * TAU
	for i in count:
		var inner := i < INNER_BLADES
		var ring_count := INNER_BLADES if inner else OUTER_BLADES
		var index := i if inner else i - INNER_BLADES
		var angle := start + TAU * index / ring_count + rng.randf_range(-0.25, 0.25) + (0.0 if inner else 0.3)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var root := out * (rng.randf_range(0.03, 0.12) if inner else rng.randf_range(0.16, 0.26))
		var height := rng.randf_range(0.85, 1.0) if inner else rng.randf_range(0.6, 0.82)
		var lean := rng.randf_range(0.05, 0.15) if inner else rng.randf_range(0.18, 0.3)
		var width := rng.randf_range(0.27, 0.33) if inner else rng.randf_range(0.23, 0.29)
		# 葉子正面朝外，稍微轉一點，不會每片都正對外面。
		var facing := out.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5))
		var shade := rng.randf_range(0.9, 1.08)
		_add_blade(tool, root, facing, height, lean, width, shade)
	tool.generate_normals()
	return tool.commit()


## 一片 V 形葉子：每一段三個點（左緣、中間折線往外凸、右緣），最上面收成一個尖。
static func _add_blade(
	tool: SurfaceTool, root: Vector3, facing: Vector3, height: float, lean: float, width: float, shade: float
) -> void:
	var side := Vector3.UP.cross(facing).normalized()
	var rows: Array[PackedVector3Array] = []
	var colors: Array[Color] = []
	for t in ROWS:
		# 越往上越往外撇（彎的），寬度往上慢慢收。
		var center := root + facing * lean * height * pow(t, 1.6) + Vector3.UP * height * t
		var half := width * 0.5 * (1.0 - 0.25 * t)
		var ridge := facing * width * 0.22
		rows.append(PackedVector3Array([center - side * half, center + ridge, center + side * half]))
		colors.append(_color_at(t, shade))
	var tip := root + facing * lean * height + Vector3.UP * height
	var tip_color := _color_at(1.0, shade)
	for r in rows.size() - 1:
		var a := rows[r]
		var b := rows[r + 1]
		for k in 2:
			_tri(tool, a[k], colors[r], b[k], colors[r + 1], b[k + 1], colors[r + 1])
			_tri(tool, a[k], colors[r], b[k + 1], colors[r + 1], a[k + 1], colors[r])
	var last := rows[rows.size() - 1]
	var last_color := colors[colors.size() - 1]
	for k in 2:
		_tri(tool, last[k], last_color, tip, tip_color, last[k + 1], last_color)


static func _tri(tool: SurfaceTool, a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
	tool.set_color(ca)
	tool.add_vertex(a)
	tool.set_color(cb)
	tool.add_vertex(b)
	tool.set_color(cc)
	tool.add_vertex(c)


## 從根（t = 0）到尖（t = 1）的顏色：下半段根部深色漸到中段，上半段漸到葉尖亮色。
static func _color_at(t: float, shade: float) -> Color:
	var color := ROOT_COLOR.lerp(MID_COLOR, t / 0.5) if t < 0.5 else MID_COLOR.lerp(TIP_COLOR, (t - 0.5) / 0.5)
	return Color(color.r * shade, color.g * shade, color.b * shade)
