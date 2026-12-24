class_name Arena
extends Node3D
## 圓形競技場：牆的碰撞、場地格子（塌陷用）、五叢草（GameConfig.grass_enabled 關掉就不放）、可破壞木箱（CRATE_CELLS，現在是空的），以及出生點。
## 大小照 ArenaBounds.radius（這一場的 MatchRules.arena_diameter），所以要在 ArenaBounds.set_diameter() 之後才加進場景。
## 看得到的沙地、矮牆、看台全部在 ArenaDressing，換美術只動那個檔。

## 掉洞的顏色（各整體風格的 LookArena 以它當預設）。
const FLOOR_PIT_WALL_COLOR := Color("71413b")
const FLOOR_PIT_WALL_SIDE_COLOR := Color("422433")
const FLOOR_PIT_BOTTOM_COLOR := Color("221c1a")

## 牆的碰撞：用一圈長方體圍起來，內面剛好切在半徑上。比看得到的牆高，確保擋得住。
const WALL_SEGMENTS := 48
const WALL_THICKNESS := 1.0
const WALL_COLLIDER_HEIGHT := 4.0
## 場地格子大約多寬（公尺）：實際寬度是直徑除以整數格，不管場地多大，一格（一個坑）都差不多這麼大。
const CELL_TARGET_SIZE := 1.23
## 出生點離圓心的距離，占半徑的比例。
const SPAWN_RATIO := 0.8
## 給「避開出生點」用的一圈有幾個點。
const SPAWN_RING_COUNT := 8
## 剛好在木箱上的出生點往圓心挪，最多挪到半徑的這個比例。
const SPAWN_MIN_RATIO := 0.4
## 五叢草的位置（X, Z），寫成半徑的比例；每叢是半徑 GameConfig.grass_radius 的圓。
const GRASS_SPOTS: Array[Vector2] = [
	Vector2(-0.55, -0.3625), Vector2(0.55, 0.3625), Vector2(-0.3625, 0.5875), Vector2(0.3625, -0.5875), Vector2(0.225, -0.225),
]
## 可破壞木箱擺在哪些場地格子。現在是空的，場上沒有木箱（多米 2026-12-20：箱子想移除；要放回來把格子填回去即可）。
const CRATE_CELLS: Array[Vector2i] = []

var _radius := 0.0
var _grass_patches: Array[GrassPatch] = []
var _crates: Array[Crate] = []


func _ready() -> void:
	_radius = ArenaBounds.radius
	add_child(ArenaDressing.build(_radius))
	_build_walls()
	_build_grass()
	_build_crates()


## 開場站位那一圈上平均分布的幾個點（場地事件挑坑時避開）。
func get_spawn_points() -> Array[Vector3]:
	return spawn_points_for(SPAWN_RING_COUNT)


## count 個人的開場出生點：平均站成一圈（第一個是玩家，在左下）。
## 剛好在木箱上就往場中央挪，挪到放得下為止。
func spawn_points_for(count: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in count:
		var direction := Vector3(-1.0, 0.0, 1.0).normalized().rotated(Vector3.UP, TAU * i / count)
		var distance := _radius * SPAWN_RATIO
		while distance > _radius * SPAWN_MIN_RATIO and Crate.blocks(get_tree(), direction * distance, Cfg.data.body_radius):
			distance -= 0.25
		points.append(direction * distance)
	return points


## 場地切成幾格（每邊）。
func grid_cells() -> int:
	return maxi(roundi(_radius * 2.0 / CELL_TARGET_SIZE), 1)


## 一格多寬（公尺）。
func cell_size() -> float:
	return _radius * 2.0 / grid_cells()


## 場地格子 (欄, 列) 的中心（地面高度）。
func cell_center(cell: Vector2i) -> Vector3:
	var size := cell_size()
	return Vector3(-_radius + (cell.x + 0.5) * size, 0.0, -_radius + (cell.y + 0.5) * size)


## 這一格是不是整格都在圓形場地裡，而且離牆至少 margin 公尺。
func has_cell(cell: Vector2i, margin := 0.0) -> bool:
	var center := cell_center(cell)
	var half := cell_size() * 0.5
	var far_corner := Vector3(absf(center.x) + half, 0.0, absf(center.z) + half)
	return ArenaBounds.contains(far_corner, margin)


func get_grass_patches() -> Array[GrassPatch]:
	return _grass_patches


func get_crates() -> Array[Crate]:
	return _crates


func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Wall"
	body.collision_layer = SlimeCharacter.WALL_LAYER
	body.collision_mask = 0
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


func _build_grass() -> void:
	if not Cfg.data.grass_enabled:
		# 草叢關掉（預設；-- --grass 才放）：場上沒有草，get_grass_patches() 是空的。
		return
	for spot in GRASS_SPOTS:
		var patch := GrassPatch.new()
		patch.name = "GrassPatch"
		patch.tile_size = cell_size() * 0.5
		patch.tile_origin = Vector2(-_radius, -_radius)
		patch.position = Vector3(spot.x, 0.0, spot.y) * _radius
		add_child(patch)
		_grass_patches.append(patch)


func _build_crates() -> void:
	for cell in CRATE_CELLS:
		assert(has_cell(cell), "木箱格子超出場地：%s" % cell)
		var crate := Crate.new()
		crate.name = "Crate"
		crate.position = cell_center(cell)
		add_child(crate)
		_crates.append(crate)
