class_name LookWalls
extends RefCounted
## 整體風格的石基、圍牆、角柱：四面牆全部的石頭、四根角柱、石基合成一個網格，顏色寫在頂點上，一次畫完。
## 只有外觀，碰撞照舊是 Arena 的四個長方體。石頭的長短高矮、顏色、要不要墨線與青苔都在 LookArena。
## 每顆石頭是一根圓角柱：頂面、朝鏡頭的面、朝左右的面三種顏色（照設計稿 battle.py 的 stone）；
## 木版畫的墨線＝外面套一層只看得到內側的殼（輪廓線）＋頂面邊緣與直角那幾條深色的面（內線）。

## 石基：外緣離牆外面多遠、比地板高多少、往下到水面；朝洞的那一面往下到洞底。
const PLINTH_REACH := 0.55
const PLINTH_TOP := 0.1
const PLINTH_BOTTOM := -0.06
const PIT_DEPTH := 0.8
## 石頭之間的縫、朝場外那一邊隨機進出多少（公尺）。
const STONE_GAP := 0.06
const STONE_JITTER := 0.06
const CORNER_STEPS := 5
## 頂面上的亮邊、青苔、刻痕離頂面多高（公尺），一層一層疊。
const MOSS_LIFT := 0.006
const SHINE_LIFT := 0.01
## 角柱的燈照得到多遠（公尺）。
const LAMP_REACH := 3.6
const SEED := 20261224

## 果凍角柱的三顆石頭：半徑、半高、中心多高（公尺）、顏色。
const PEBBLES: Array[Vector3] = [Vector3(0.8, 0.4, 0.42), Vector3(0.6, 0.31, 1.0), Vector3(0.42, 0.24, 1.46)]
const PEBBLE_COLORS: Array[Color] = [Color("e8e2f7"), Color("ffe9d0"), Color("ffd3df")]
const PEBBLE_RINGS := 14
const PEBBLE_SIDES := 28
## 角柱頂上的小芽：設計稿 lib.py 的 SPROUT（莖、左葉、右葉），56 像素 1 公尺，(0,-84) 是根部。
const SPROUT_UNIT := 1.0 / 56.0
const SPROUT_ROOT := Vector2(0.0, -84.0)
const SPROUT_STEM: Array[Vector2] = [Vector2(0, -82), Vector2(-1, -92), Vector2(0, -97), Vector2(2, -103)]
const SPROUT_LEFT: Array[Vector2] = [
	Vector2(2, -101), Vector2(-6, -117), Vector2(-24, -118), Vector2(-33, -108), Vector2(-24, -98), Vector2(-9, -95), Vector2(2, -101),
]
const SPROUT_RIGHT: Array[Vector2] = [
	Vector2(2, -101), Vector2(9, -114), Vector2(25, -114), Vector2(32, -104), Vector2(24, -95), Vector2(11, -94), Vector2(2, -101),
]

static var _meshes: Dictionary[StringName, ArrayMesh] = {}

var _look: LookArena
var _half := 8.0
var _thickness := 1.0
var _points := PackedVector3Array()
var _colors := PackedColorArray()


## 做好的節點，直接加進場景。網格每個風格只算一次，重開一局直接用。
static func create(look: LookArena, half: float, thickness: float) -> MeshInstance3D:
	if not _meshes.has(look.id):
		var builder := LookWalls.new()
		_meshes[look.id] = builder._build(look, half, thickness)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var walls := MeshInstance3D.new()
	walls.name = "Walls"
	walls.mesh = _meshes[look.id]
	walls.material_override = material
	walls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return walls


func _build(look: LookArena, half: float, thickness: float) -> ArrayMesh:
	_look = look
	_half = half
	_thickness = thickness
	_add_plinth()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var far := half + thickness
	for stone in LookArena.WALL_BACK:
		_add_stone(Rect2(stone.x, -far + rng.randf_range(-STONE_JITTER, STONE_JITTER), stone.y - stone.x, thickness), stone.z, true, rng, -half)
	for stone in LookArena.WALL_FRONT:
		_add_stone(Rect2(stone.x, half, stone.y - stone.x, thickness + rng.randf_range(-STONE_JITTER, STONE_JITTER)), stone.z, true, rng, INF)
	for stone in LookArena.WALL_LEFT:
		var jitter := rng.randf_range(-STONE_JITTER, STONE_JITTER)
		_add_stone(Rect2(-far + jitter, stone.x, thickness - jitter, stone.y - stone.x), stone.z, false, rng, INF)
	for stone in LookArena.WALL_RIGHT:
		_add_stone(Rect2(half, stone.x, thickness + rng.randf_range(-STONE_JITTER, STONE_JITTER), stone.y - stone.x), stone.z, false, rng, INF)
	var corner := half + thickness * 0.5
	for sign_pair: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_add_post(sign_pair * corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ---- 石基 ----

func _add_plinth() -> void:
	var outer := _half + _thickness + PLINTH_REACH
	var outline := _rounded(Rect2(-outer, -outer, outer * 2.0, outer * 2.0), maxf(_look.plinth_corner, 0.001))
	var inner := PackedVector2Array()
	for point in outline:
		inner.append(point.clamp(Vector2(-_half, -_half), Vector2(_half, _half)))
	_ring(outline, PLINTH_TOP, inner, PLINTH_TOP, _look.plinth)
	_wall(outline, PLINTH_TOP, PLINTH_BOTTOM, _look.plinth_front, _look.plinth_front)
	if _look.has_ink():
		var line := _look.ink_width * 2.0
		_ring(outline, PLINTH_TOP + 0.002, _rounded(Rect2(-outer, -outer, outer * 2.0, outer * 2.0).grow(-line), 0.001), PLINTH_TOP + 0.002, _look.ink)
		_wall(outline, PLINTH_BOTTOM + line, PLINTH_BOTTOM - 0.02, _look.ink, _look.ink, 0.002)
	# 朝場內的那一面（後面、左右看得到）：地板以上是石基，以下平常被磚擋著、貼牆的磚掉下去時就是洞壁。
	var h := _half
	_quad(Vector3(-h, PLINTH_TOP, -h), Vector3(h, PLINTH_TOP, -h), Vector3(h, 0.0, -h), Vector3(-h, 0.0, -h), _look.plinth)
	_quad(Vector3(-h, PLINTH_TOP, h), Vector3(-h, PLINTH_TOP, -h), Vector3(-h, 0.0, -h), Vector3(-h, 0.0, h), _look.plinth)
	_quad(Vector3(h, PLINTH_TOP, -h), Vector3(h, PLINTH_TOP, h), Vector3(h, 0.0, h), Vector3(h, 0.0, -h), _look.plinth)
	_quad(Vector3(-h, 0.0, -h), Vector3(h, 0.0, -h), Vector3(h, -PIT_DEPTH, -h), Vector3(-h, -PIT_DEPTH, -h), _look.pit_wall)
	_quad(Vector3(-h, 0.0, h), Vector3(-h, 0.0, -h), Vector3(-h, -PIT_DEPTH, -h), Vector3(-h, -PIT_DEPTH, h), _look.pit_wall_side)
	_quad(Vector3(h, 0.0, -h), Vector3(h, 0.0, h), Vector3(h, -PIT_DEPTH, h), Vector3(h, -PIT_DEPTH, -h), _look.pit_wall_side)


# ---- 圍牆的石頭 ----

## 一顆石頭：footprint 是地上的範圍（X, Z），along_x 是橫的牆還是直的牆（決定縫留在哪一邊）。
## floor_edge：後牆的石頭正面要貼齊的 Z（INF = 不管）。
func _add_stone(footprint: Rect2, height: float, along_x: bool, rng: RandomNumberGenerator, floor_edge: float) -> void:
	var gap := STONE_GAP * 0.5
	var box := footprint.grow_individual(-gap, 0.0, -gap, 0.0) if along_x else footprint.grow_individual(0.0, -gap, 0.0, -gap)
	if floor_edge != INF:
		box.size.y = floor_edge - box.position.y
	var top := _look.stone_tops[rng.randi() % _look.stone_tops.size()]
	var front := top.lerp(_look.stone_shade, _look.stone_front_mix)
	var side := top.lerp(_look.stone_shade, _look.stone_side_mix)
	_add_block(box, PLINTH_TOP, height, _look.stone_corner, _look.stone_bevel, top, front, side)
	if rng.randf() < _look.moss_chance:
		_add_moss(box, height, rng)
	if rng.randf() < _look.notch_chance:
		_add_notches(box, height, rng)
	if _look.shine.a > 0.0:
		var inset := _look.shine_inset
		var from := box.position.x + _look.stone_corner * 0.7 + inset * 0.5
		var room := box.size.x - (_look.stone_corner * 0.7 + inset * 0.5) * 2.0
		var z := box.position.y + inset
		_strip(Vector2(from, z), Vector2(from + room * _look.shine_length, z), _look.shine_width, height + SHINE_LIFT, top.lerp(Color(_look.shine, 1.0), _look.shine.a))


## 一塊圓角柱，頂在 top_y、底在 bottom_y。有墨線的風格順便加輪廓殼與內線。
func _add_block(
	box: Rect2, bottom_y: float, top_y: float, corner: float, bevel: float, top: Color, front: Color, side: Color
) -> void:
	var outline := _rounded(box, corner)
	var ink := _look.has_ink()
	var edge := _look.ink_width if ink else bevel
	var cap := outline
	if edge > 0.0:
		cap = _rounded(box.grow(-edge), maxf(corner - edge * 0.5, 0.001))
	if ink:
		_wall(outline, top_y - edge, bottom_y + edge, front, side)
		_wall(outline, top_y, top_y - edge, _look.ink, _look.ink)
		_wall(outline, bottom_y + edge, bottom_y, _look.ink, _look.ink)
		_ring(outline, top_y, cap, top_y, _look.ink)
		_add_corner_lines(box, corner, top_y, bottom_y)
		_add_hull(_rounded(box.grow(edge), corner + edge), bottom_y, top_y + edge)
	elif edge > 0.0:
		_wall(outline, top_y - edge, bottom_y, front, side)
		_ring(outline, top_y - edge, cap, top_y, top.lerp(front, 0.22))
	else:
		_wall(outline, top_y, bottom_y, front, side)
	_fan(cap, top_y, top)


## 正面與側面交界那條直的墨線（畫在圓角的正中間，正面的左右兩個角）。
func _add_corner_lines(box: Rect2, corner: float, top_y: float, bottom_y: float) -> void:
	var r := minf(corner, minf(box.size.x, box.size.y) * 0.45)
	var half_width := _look.ink_width * 0.75
	for x_sign: float in [-1.0, 1.0]:
		var center := Vector2(box.position.x + r if x_sign < 0.0 else box.end.x - r, box.end.y - r)
		var out := Vector2(x_sign, 1.0).normalized()
		var at := center + out * (r + 0.003)
		var along := Vector2(out.y, -out.x) * half_width * (1.0 if x_sign > 0.0 else -1.0)
		var a := at - along * x_sign
		var b := at + along * x_sign
		if x_sign < 0.0:
			var swap := a
			a = b
			b = swap
		_quad(Vector3(a.x, top_y, a.y), Vector3(b.x, top_y, b.y), Vector3(b.x, bottom_y, b.y), Vector3(a.x, bottom_y, a.y), _look.ink)


## 輪廓線：比石頭大一圈、只看得到內側的殼，露在石頭外面的那一圈就是線。
func _add_hull(outline: PackedVector2Array, bottom_y: float, top_y: float) -> void:
	var count := outline.size()
	for i in count:
		var a := outline[i]
		var b := outline[(i + 1) % count]
		_quad(Vector3(a.x, top_y, a.y), Vector3(b.x, top_y, b.y), Vector3(b.x, bottom_y, b.y), Vector3(a.x, bottom_y, a.y), _look.ink)


## 青苔：從頂面最裡面那條邊垂下來的一片。
func _add_moss(box: Rect2, height: float, rng: RandomNumberGenerator) -> void:
	var length := minf(box.size.x * rng.randf_range(0.5, 0.65), 1.5)
	var depth := 0.36
	var from := box.position + Vector2(_look.stone_corner * 0.6, 0.02)
	var points := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		# 左深右淺的一片，兩頭收圓。
		var drop := depth * pow(sin(PI * pow(t, 0.6)), 0.7) * (1.0 - 0.35 * t)
		points.append(from + Vector2(length * t, maxf(drop, 0.0)))
	for i in points.size() - 1:
		var a := Vector2(points[i].x, from.y)
		var b := Vector2(points[i + 1].x, from.y)
		var y := height + MOSS_LIFT
		_quad(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(points[i + 1].x, y, points[i + 1].y), Vector3(points[i].x, y, points[i].y), _look.moss)


## 刻痕：頂面中間兩短線。
func _add_notches(box: Rect2, height: float, rng: RandomNumberGenerator) -> void:
	var center := box.get_center() + Vector2(-0.3, -0.05)
	var first := rng.randf_range(0.3, 0.55)
	var second := rng.randf_range(0.17, 0.35)
	var y := height + SHINE_LIFT
	_strip(center, center + Vector2(first, 0.05), 0.05, y, _look.notch)
	var start := center + Vector2(rng.randf_range(0.05, 0.2), 0.16)
	_strip(start, start + Vector2(second, 0.03), 0.05, y, _look.notch)


# ---- 角柱 ----

func _add_post(at: Vector2) -> void:
	match _look.post:
		LookArena.Post.LANTERN:
			# 石座、亮著的燈箱、兩層屋頂。
			_add_cube(at, 0.62, PLINTH_TOP, 0.95, Color("7c83b8"), Color("333a70"), Color("3f467f"))
			_add_cube(at, 0.46, 0.95, 1.65, Color("ffd27a"), Color("ffe6a8"), Color("ffbe5c"), false)
			var warm := Color("ff9a4a")
			var dark := Color("0b1330")
			for roof: Array in [[0.86, 1.65, 1.85, Color("5a3a66")], [0.5, 1.85, 2.1, Color("6e4778")]]:
				var color: Color = roof[3]
				_add_cube(at, roof[0], roof[1], roof[2], color, color.lerp(warm, 0.35), color.lerp(dark, 0.3), false)
		LookArena.Post.INK_LANTERN:
			for part: Array in [
				[0.62, PLINTH_TOP, 1.0, Color("7f8b98"), 0.28, 0.42], [0.48, 1.0, 1.65, Color("f3c65a"), 0.0, 0.12],
				[0.82, 1.65, 1.95, Color("c6503a"), 0.28, 0.42], [0.5, 1.95, 2.2, Color("c6503a"), 0.28, 0.42],
			]:
				var color: Color = part[3]
				_add_cube(at, part[0], part[1], part[2], color, color.lerp(_look.ink, part[4]), color.lerp(_look.ink, part[5]))
		LookArena.Post.PEBBLES:
			for i in PEBBLES.size():
				_add_pebble(at, PEBBLES[i], PEBBLE_COLORS[i])
			_add_sprout(at)


## 角柱的一層方塊。lit = false：自己會發光或照著光，不再吃燈的染色。
func _add_cube(at: Vector2, half_width: float, bottom_y: float, top_y: float, top: Color, front: Color, side: Color, lit := true) -> void:
	var light := _look.lamp_light
	if not lit:
		_look.lamp_light = Color(0.0, 0.0, 0.0, 0.0)
	var box := Rect2(at - Vector2.ONE * half_width, Vector2.ONE * half_width * 2.0)
	_add_block(box, bottom_y, top_y, 0.05, 0.0, top, front, side)
	_look.lamp_light = light


## 一顆壓扁的圓石頭：上面本色、下緣暗一階，左上一道白亮邊。shape 是半徑、半高、中心高度。
func _add_pebble(at: Vector2, shape: Vector3, color: Color) -> void:
	var dark := color.lerp(_look.stone_shade, 0.42)
	var pitch := deg_to_rad(Cfg.data.camera_pitch_deg)
	var toward_camera := Vector3(0.0, sin(pitch), cos(pitch))
	var screen_up := Vector3(0.0, cos(pitch), -sin(pitch))
	for ring in PEBBLE_RINGS:
		for i in PEBBLE_SIDES:
			var corners: Array[Vector3] = []
			var shades: Array[Color] = []
			for step: Vector2i in [Vector2i(i, ring), Vector2i(i + 1, ring), Vector2i(i + 1, ring + 1), Vector2i(i, ring + 1)]:
				var normal := _sphere(TAU * step.x / PEBBLE_SIDES, PI * 0.5 - PI * 0.75 * step.y / PEBBLE_RINGS)
				corners.append(Vector3(at.x, shape.z, at.y) + normal * Vector3(shape.x, shape.y, shape.x))
				# 畫面上靠下緣、快要轉過去的那一圈才暗，看起來有厚度。
				var facing := (normal / Vector3(shape.x, shape.y, shape.x)).normalized()
				var rim := facing.dot(toward_camera) + maxf(facing.dot(screen_up), 0.0)
				shades.append(dark.lerp(color, smoothstep(0.52, 0.6, rim)))
			_triangle(corners[0], corners[2], corners[1], shades[0], shades[2], shades[1])
			_triangle(corners[0], corners[3], corners[2], shades[0], shades[3], shades[2])
	# 亮邊：左上方一段弧，兩頭收細。
	var steps := 10
	for i in steps:
		var strip: Array[Vector3] = []
		for t: float in [float(i) / steps, float(i + 1) / steps]:
			var turn := deg_to_rad(lerpf(170.0, 235.0, t))
			var width := 0.11 * sqrt(sin(PI * clampf(t, 0.02, 0.98)))
			for tilt: float in [0.78 + width, 0.78 - width]:
				strip.append(Vector3(at.x, shape.z, at.y) + _sphere(turn, tilt) * Vector3(shape.x, shape.y, shape.x) * 1.012)
		_quad(strip[1], strip[3], strip[2], strip[0], Color.WHITE)


## 單位球上的點：turn 是繞直立軸的角度（0 = +X、90 度 = +Z），tilt 是仰角。
func _sphere(turn: float, tilt: float) -> Vector3:
	return Vector3(cos(turn) * cos(tilt), sin(tilt), sin(turn) * cos(tilt))


## 最上面那顆石頭頂上的小芽：正對鏡頭的平面圖形。
func _add_sprout(at: Vector2) -> void:
	var last := PEBBLES[PEBBLES.size() - 1]
	var root := Vector3(at.x, last.z + last.y * 0.9, at.y)
	var pitch := deg_to_rad(Cfg.data.camera_pitch_deg)
	var up := Vector3(0.0, cos(pitch), -sin(pitch))
	var place := func(point: Vector2, lift: float) -> Vector3:
		var offset := (point - SPROUT_ROOT) * SPROUT_UNIT * 1.15
		return root + Vector3.RIGHT * offset.x - up * offset.y + Vector3(0.0, sin(pitch), cos(pitch)) * lift
	var stem := _bezier(SPROUT_STEM)
	for i in stem.size() - 1:
		var side := (stem[i + 1] - stem[i]).orthogonal().normalized() * 3.0
		_quad_both(place.call(stem[i] - side, 0.0), place.call(stem[i + 1] - side, 0.0), place.call(stem[i + 1] + side, 0.0), place.call(stem[i] + side, 0.0), Color("2f8f35"))
	for leaf: Array in [[SPROUT_LEFT, Color("4cbb47"), 0.01], [SPROUT_RIGHT, Color("8be05c"), 0.02]]:
		var outline := _bezier(leaf[0])
		var middle := Vector2.ZERO
		for point in outline:
			middle += point / outline.size()
		for i in outline.size() - 1:
			var a: Vector3 = place.call(outline[i], leaf[2])
			var b: Vector3 = place.call(outline[i + 1], leaf[2])
			var c: Vector3 = place.call(middle, leaf[2])
			_triangle(a, b, c, leaf[1], leaf[1], leaf[1])
			_triangle(b, a, c, leaf[1], leaf[1], leaf[1])


## 一串三次貝茲曲線（起點，之後每三點一段）攤成折線。
func _bezier(control: Array) -> PackedVector2Array:
	var line := PackedVector2Array([control[0]])
	for k in range(0, control.size() - 1, 3):
		for i in range(1, 9):
			line.append((control[k] as Vector2).bezier_interpolate(control[k + 1], control[k + 2], control[k + 3], i / 8.0))
	return line


# ---- 基本形狀。輪廓的順序：從上往下看順時針（X 往右、Z 往下）。 ----

func _rounded(box: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(box.size.x, box.size.y) * 0.45)
	var outline := PackedVector2Array()
	var centers: Array[Vector2] = [
		Vector2(box.position.x + r, box.position.y + r), Vector2(box.end.x - r, box.position.y + r),
		Vector2(box.end.x - r, box.end.y - r), Vector2(box.position.x + r, box.end.y - r),
	]
	for i in 4:
		for step in CORNER_STEPS + 1:
			outline.append(centers[i] + Vector2.from_angle(PI + PI * 0.5 * (i + float(step) / CORNER_STEPS)) * r)
	return outline


## 沿著輪廓往下的一圈側面。朝鏡頭（+Z）的用 front，朝左右的用 side；背對鏡頭的看不到、不畫。grow 是往外推多少。
func _wall(outline: PackedVector2Array, top_y: float, bottom_y: float, front: Color, side: Color, grow := 0.0) -> void:
	var count := outline.size()
	for i in count:
		var a := outline[i]
		var b := outline[(i + 1) % count]
		var normal := (b - a).orthogonal().normalized()
		if normal.y < -0.7 or a.is_equal_approx(b):
			continue
		var push := normal * grow
		a += push
		b += push
		_quad(Vector3(b.x, top_y, b.y), Vector3(a.x, top_y, a.y), Vector3(a.x, bottom_y, a.y), Vector3(b.x, bottom_y, b.y), front if normal.y > 0.7 else side)


## 兩圈輪廓（點數一樣）之間的環：外圈在 outer_y、內圈在 inner_y。
func _ring(outer: PackedVector2Array, outer_y: float, inner: PackedVector2Array, inner_y: float, color: Color) -> void:
	var count := outer.size()
	for i in count:
		var j := (i + 1) % count
		_quad(
			Vector3(outer[i].x, outer_y, outer[i].y), Vector3(outer[j].x, outer_y, outer[j].y),
			Vector3(inner[j].x, inner_y, inner[j].y), Vector3(inner[i].x, inner_y, inner[i].y), color,
		)


func _fan(outline: PackedVector2Array, y: float, color: Color) -> void:
	for i in range(1, outline.size() - 1):
		_triangle(
			Vector3(outline[0].x, y, outline[0].y), Vector3(outline[i].x, y, outline[i].y), Vector3(outline[i + 1].x, y, outline[i + 1].y),
			color, color, color,
		)


## 平躺在 y 高度、兩頭圓的一條線。
func _strip(from: Vector2, to: Vector2, width: float, y: float, color: Color) -> void:
	var angle := (to - from).angle()
	var outline := PackedVector2Array()
	for i in 7:
		outline.append(from + Vector2.from_angle(angle + PI * 0.5 + PI * i / 6.0) * width * 0.5)
	for i in 7:
		outline.append(to + Vector2.from_angle(angle - PI * 0.5 + PI * i / 6.0) * width * 0.5)
	_fan(outline, y, color)


## 四個角從看得到的那一側順時針繞一圈。
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(a, b, c, color, color, color)
	_triangle(a, c, d, color, color, color)


func _quad_both(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_quad(a, b, c, d, color)
	_quad(d, c, b, a, color)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color_a: Color, color_b: Color, color_c: Color) -> void:
	_points.append(a)
	_points.append(b)
	_points.append(c)
	_colors.append(_lit(color_a, a))
	_colors.append(_lit(color_b, b))
	_colors.append(_lit(color_c, c))


## 靠近角柱的燈就染一點暖色（只有夜有）。
func _lit(color: Color, at: Vector3) -> Color:
	var light := _look.lamp_light
	if light.a <= 0.0:
		return color
	var corner := _half + _thickness * 0.5
	var away := Vector2(absf(at.x) - corner, absf(at.z) - corner).length()
	var near := clampf(1.0 - away / LAMP_REACH, 0.0, 1.0)
	# 本來就暗的面（石基、背光面）少染一點，不然會變成髒髒的棕色。
	var shine := clampf(color.get_luminance() * 2.2, 0.0, 1.0)
	return color.lerp(Color(light, 1.0), light.a * near * near * shine)
