class_name Arena
extends Node3D
## 競技場：牆與場內石頭（ArenaObstacles）的碰撞、場地格子（木箱用）、可破壞木箱（CRATE_CELLS，現在是空的），以及出生點。
## 大小與形狀照 ArenaBounds（這一場的 MatchRules.arena_diameter），所以要在 ArenaBounds.set_diameter() 之後才加進場景。
## 看得到的沙地、矮牆、看台全部在 ArenaDressing，換美術只動那個檔。

## 牆的碰撞：用一圈長方體圍起來，內面剛好切在半徑上。比看得到的牆高，確保擋得住。
const WALL_SEGMENTS := 48
const WALL_THICKNESS := 1.0
const WALL_COLLIDER_HEIGHT := 4.0
## 場地格子大約多寬（公尺）：實際寬度是直徑除以整數格，不管場地多大，一格都差不多這麼大。
const CELL_TARGET_SIZE := 1.23
## 出生點離圓心的距離，占半徑的比例。
const SPAWN_RATIO := 0.8
## 給「避開出生點」用的一圈有幾個點。
const SPAWN_RING_COUNT := 8
## 剛好在木箱上的出生點往圓心挪，最多挪到半徑的這個比例。
const SPAWN_MIN_RATIO := 0.4
## 橢圓場地的出生點離石頭至少多遠；太近就沿著那一圈往旁邊挪，一次挪多少（公尺）。
const SPAWN_STONE_GAP := 1.0
const SPAWN_SLIDE_STEP := 0.25
## 可破壞木箱擺在哪些場地格子。現在是空的，場上沒有木箱（多米 2026-12-20：箱子想移除；要放回來把格子填回去即可）。
const CRATE_CELLS: Array[Vector2i] = []

var _radius := 0.0
var _crates: Array[Crate] = []


func _ready() -> void:
	_radius = ArenaBounds.radius
	add_child(ArenaDressing.build(_radius))
	_build_walls()
	_build_obstacles()
	_build_crates()


## 開場站位那一圈上平均分布的幾個點。
func get_spawn_points() -> Array[Vector3]:
	return spawn_points_for(SPAWN_RING_COUNT)


## count 個人的開場出生點：平均站成一圈（第一個是玩家，在左下）。
## 剛好在木箱上就往場中央挪，挪到放得下為止。
func spawn_points_for(count: int) -> Array[Vector3]:
	if not ArenaBounds.is_round():
		return _oval_spawn_points(count)
	var points: Array[Vector3] = []
	for i in count:
		var direction := Vector3(-1.0, 0.0, 1.0).normalized().rotated(Vector3.UP, TAU * i / count)
		var distance := _radius * SPAWN_RATIO
		while distance > _radius * SPAWN_MIN_RATIO and Crate.blocks(get_tree(), direction * distance, Cfg.data.body_radius):
			distance -= 0.25
		points.append(direction * distance)
	return points


## 橢圓場地的出生點：站在縮小 SPAWN_RATIO 的橢圓上，沿著那一圈走每個人隔一樣遠，第一個一樣在左下。
func _oval_spawn_points(count: int) -> Array[Vector3]:
	var axes := ArenaBounds.half * SPAWN_RATIO
	var ring := ArenaBounds.walk_rim(axes, Vector3(-1.0, 0.0, 1.0).normalized())
	var length: float = ring["length"]
	var points: Array[Vector3] = []
	for i in count:
		var at := length * i / count
		var point := ArenaBounds.point_on_rim(ring, at)
		# 旁邊有石頭就往左、往右輪流多挪一點，最多挪到跟隔壁的中間。
		var step := 1
		while Crate.blocks(get_tree(), point, Cfg.data.body_radius + SPAWN_STONE_GAP) and step * SPAWN_SLIDE_STEP < length / count:
			var aside := ceilf(step * 0.5) * SPAWN_SLIDE_STEP * (1.0 if step % 2 == 1 else -1.0)
			point = ArenaBounds.point_on_rim(ring, at + aside)
			step += 1
		points.append(point)
	return points


## 場地切成幾格（每邊；橢圓照長的那一邊切，出了牆的格子 has_cell 會擋掉）。
func grid_cells() -> int:
	return maxi(roundi(_grid_half() * 2.0 / CELL_TARGET_SIZE), 1)


func _grid_half() -> float:
	return maxf(ArenaBounds.half.x, ArenaBounds.half.y)


## 一格多寬（公尺）。
func cell_size() -> float:
	return _grid_half() * 2.0 / grid_cells()


## 場地格子 (欄, 列) 的中心（地面高度）。
func cell_center(cell: Vector2i) -> Vector3:
	var size := cell_size()
	var corner := -_grid_half()
	return Vector3(corner + (cell.x + 0.5) * size, 0.0, corner + (cell.y + 0.5) * size)


## 這一格是不是整格都在場地裡，而且離牆至少 margin 公尺。
func has_cell(cell: Vector2i, margin := 0.0) -> bool:
	var center := cell_center(cell)
	var half := cell_size() * 0.5
	var far_corner := Vector3(absf(center.x) + half, 0.0, absf(center.z) + half)
	return ArenaBounds.contains(far_corner, margin)


func get_crates() -> Array[Crate]:
	return _crates


func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Wall"
	body.collision_layer = SlimeCharacter.WALL_LAYER
	body.collision_mask = 0
	if not ArenaBounds.is_round():
		_build_oval_wall(body)
		add_child(body)
		return
	var offset := _radius + WALL_THICKNESS * 0.5
	var shape := BoxShape3D.new()
	# 外緣一段的長度，相鄰兩塊才不會露出縫。
	shape.size = Vector3(2.0 * (_radius + WALL_THICKNESS) * tan(PI / WALL_SEGMENTS), WALL_COLLIDER_HEIGHT, WALL_THICKNESS)
	for i in WALL_SEGMENTS:
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.rotation.y = TAU * i / WALL_SEGMENTS
		collider.position = collider.basis.z * offset + Vector3.UP * WALL_COLLIDER_HEIGHT * 0.5
		body.add_child(collider)
	add_child(body)


## 橢圓的牆：沿著牆面每隔一樣遠放一塊，內面切在牆上。
func _build_oval_wall(body: StaticBody3D) -> void:
	var ring := ArenaBounds.walk_rim(ArenaBounds.half, Vector3.RIGHT)
	var length: float = ring["length"]
	var bend := minf(ArenaBounds.half.x, ArenaBounds.half.y)
	bend = bend * bend / maxf(ArenaBounds.half.x, ArenaBounds.half.y)
	var shape := BoxShape3D.new()
	# 轉彎最急的地方（曲率半徑 bend），外緣的縫也要蓋住。
	shape.size = Vector3(length / WALL_SEGMENTS * (bend + WALL_THICKNESS) / bend * 1.05, WALL_COLLIDER_HEIGHT, WALL_THICKNESS)
	for i in WALL_SEGMENTS:
		var at := ArenaBounds.point_on_rim(ring, length * i / WALL_SEGMENTS)
		var outward := -ArenaBounds.inward(at)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.rotation.y = atan2(outward.x, outward.z)
		collider.position = at + outward * WALL_THICKNESS * 0.5 + Vector3.UP * WALL_COLLIDER_HEIGHT * 0.5
		body.add_child(collider)


## 場內的石頭：碰撞體跟牆一樣高，走路、被打飛都過不去；跳斬是直接飛過去，不受影響。
func _build_obstacles() -> void:
	if ArenaObstacles.blocks.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "Obstacles"
	body.collision_layer = SlimeCharacter.WALL_LAYER
	body.collision_mask = 0
	for block in ArenaObstacles.blocks:
		if block.is_doorway:
			continue
		var shape := BoxShape3D.new()
		shape.size = Vector3(block.half.x * 2.0, WALL_COLLIDER_HEIGHT, block.half.y * 2.0)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.rotation.y = block.yaw
		collider.position = Vector3(block.center.x, WALL_COLLIDER_HEIGHT * 0.5, block.center.y)
		body.add_child(collider)
	add_child(body)


func _build_crates() -> void:
	for cell in CRATE_CELLS:
		assert(has_cell(cell), "木箱格子超出場地：%s" % cell)
		var crate := Crate.new()
		crate.name = "Crate"
		crate.position = cell_center(cell)
		add_child(crate)
		_crates.append(crate)
