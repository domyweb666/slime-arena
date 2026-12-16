class_name Arena
extends Node3D
## 正方形競技場：地面、四面牆、五叢草、場外幾個裝飾，以及出生點。
## 全部用內建幾何體，大小跟著 GameConfig.arena_half_size。

const GROUND_SHADER := preload("res://shaders/ground.gdshader")
## 地面的卡通石板地圖磚（512x512，可無縫拼接，2026-12-17 用 Codex 生）。
const GROUND_TEXTURE := preload("res://assets/tiles/floor.png")
const TOON_SHADER := preload("res://shaders/toon.gdshader")

const WALL_THICKNESS := 1.0
const WALL_HEIGHT := 0.9
const OUTER_SIZE := 120.0
const OUTER_COLOR := Color(0.1, 0.12, 0.18)
const WALL_COLOR := Color(0.22, 0.26, 0.4)
const POST_COLOR := Color(0.98, 0.72, 0.25)
const CRYSTAL_COLORS: Array[Color] = [
	Color(0.45, 0.85, 0.95), Color(0.95, 0.5, 0.75), Color(0.6, 0.9, 0.5),
]
## 出生點離中心的距離，占半邊長的比例。
const SPAWN_RATIO := 0.68
## 五叢草的位置（X, Z）。
const GRASS_SPOTS: Array[Vector2] = [
	Vector2(-6.0, -4.0), Vector2(6.0, 4.0), Vector2(-4.0, 6.5), Vector2(4.0, -6.5), Vector2(2.5, -2.5),
]

var _half := 11.0
var _grass_patches: Array[GrassPatch] = []


func _ready() -> void:
	_half = Cfg.data.arena_half_size
	_build_ground()
	_build_walls()
	_build_grass()
	_build_decorations()


## 四個角落＋四邊中點，共八個出生點。
func get_spawn_points() -> Array[Vector3]:
	var reach := _half * SPAWN_RATIO
	var points: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1)]:
		points.append(Vector3(corner.x * reach, 0.0, corner.y * reach))
	for side: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		points.append(Vector3(side.x * reach, 0.0, side.y * reach))
	return points


func get_grass_patches() -> Array[GrassPatch]:
	return _grass_patches


func _build_ground() -> void:
	var outer_material := StandardMaterial3D.new()
	outer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_material.albedo_color = OUTER_COLOR
	var outer_mesh := PlaneMesh.new()
	outer_mesh.size = Vector2(OUTER_SIZE, OUTER_SIZE)
	var outer := MeshInstance3D.new()
	outer.name = "OuterGround"
	outer.mesh = outer_mesh
	outer.material_override = outer_material
	outer.position.y = -0.05
	add_child(outer)

	var ground_material := ShaderMaterial.new()
	ground_material.shader = GROUND_SHADER
	ground_material.set_shader_parameter(&"ground_texture", GROUND_TEXTURE)
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(_half * 2.0, _half * 2.0)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = ground_mesh
	ground.material_override = ground_material
	add_child(ground)


func _build_walls() -> void:
	var length := _half * 2.0 + WALL_THICKNESS * 2.0
	var offset := _half + WALL_THICKNESS * 0.5
	_add_wall(Vector3(0.0, 0.0, -offset), Vector3(length, WALL_HEIGHT, WALL_THICKNESS))
	_add_wall(Vector3(0.0, 0.0, offset), Vector3(length, WALL_HEIGHT, WALL_THICKNESS))
	_add_wall(Vector3(-offset, 0.0, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, length))
	_add_wall(Vector3(offset, 0.0, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, length))


func _add_wall(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Wall"
	body.collision_layer = SlimeCharacter.WALL_LAYER
	body.collision_mask = 0
	body.position = center + Vector3(0.0, size.y * 0.5, 0.0)
	var shape := BoxShape3D.new()
	# 碰撞體加高，確保擋得住。
	shape.size = Vector3(size.x, 4.0, size.z)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _toon_material(WALL_COLOR)
	body.add_child(visual)
	add_child(body)


func _build_grass() -> void:
	for spot in GRASS_SPOTS:
		var patch := GrassPatch.new()
		patch.name = "GrassPatch"
		patch.position = Vector3(spot.x, 0.0, spot.y)
		add_child(patch)
		_grass_patches.append(patch)


## 場外裝飾：四角的柱子與幾顆水晶。都在牆外，不影響走位。
func _build_decorations() -> void:
	var corner := _half + WALL_THICKNESS * 0.5
	for sign_pair: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(1.5, 1.8, 1.5)
		var post := MeshInstance3D.new()
		post.name = "CornerPost"
		post.mesh = post_mesh
		post.material_override = _toon_material(POST_COLOR)
		post.position = Vector3(sign_pair.x * corner, 0.9, sign_pair.y * corner)
		add_child(post)

	var outside := _half + 2.6
	var spots: Array[Vector3] = [
		Vector3(-outside, 0.0, -4.0), Vector3(outside, 0.0, 3.0), Vector3(-4.5, 0.0, -outside),
		Vector3(5.0, 0.0, -outside - 0.6), Vector3(-outside - 0.5, 0.0, 5.5), Vector3(outside, 0.0, -6.0),
	]
	for i in spots.size():
		var crystal_mesh := CylinderMesh.new()
		crystal_mesh.top_radius = 0.0
		crystal_mesh.bottom_radius = 0.7 + 0.15 * (i % 3)
		crystal_mesh.height = 1.6 + 0.4 * (i % 2)
		crystal_mesh.radial_segments = 5
		crystal_mesh.rings = 1
		var crystal := MeshInstance3D.new()
		crystal.name = "Crystal"
		crystal.mesh = crystal_mesh
		crystal.material_override = _toon_material(CRYSTAL_COLORS[i % CRYSTAL_COLORS.size()])
		crystal.position = spots[i] + Vector3(0.0, crystal_mesh.height * 0.5, 0.0)
		crystal.rotation.y = i * 0.9
		add_child(crystal)


func _toon_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TOON_SHADER
	material.set_shader_parameter(&"albedo", color)
	return material
