class_name CrowdStands
extends Node
## 看台上的觀眾歡呼：場地模型裡名字 Crowd 開頭的每一塊，每個人各跳各的。
## 換上自己的著色器（顏色跟原本一樣）才能一個人一個人分開跳；那一塊已經有別的材質就整塊輕輕上下。

const SHADER := preload("res://assets/crowd/crowd_cheer.gdshader")
## 跳幾秒，最後幾秒慢慢坐下。
const CHEER_TIME := 3.4
const SETTLE_TIME := 0.8
const RISE_TIME := 0.2
const BLOCK_BOB := 0.12
const BLOCK_SPEED := 8.0

var _materials: Array[ShaderMaterial] = []
var _blocks: Array[MeshInstance3D] = []
var _heights: Array[float] = []
var _left := 0.0


func setup(arena: Node) -> void:
	for node: MeshInstance3D in arena.find_children("Crowd*", "MeshInstance3D", true, false):
		var original := node.mesh.surface_get_material(0) as BaseMaterial3D
		if node.material_override != null or node.mesh.get_surface_count() != 1 or original == null:
			_blocks.append(node)
			_heights.append(node.position.y)
			continue
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"atlas", original.albedo_texture)
		material.set_shader_parameter(&"cheer", 0.0)
		node.material_override = material
		_materials.append(material)


## 看得到幾塊觀眾（測試用）。
func block_count() -> int:
	return _materials.size() + _blocks.size()


func cheer() -> void:
	_left = CHEER_TIME


## 現在跳得多起勁（0～1）。
func strength() -> float:
	return minf(clampf((CHEER_TIME - _left) / RISE_TIME, 0.0, 1.0), clampf(_left / SETTLE_TIME, 0.0, 1.0))


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(_left - delta, 0.0)
	var amount := strength()
	for material in _materials:
		material.set_shader_parameter(&"cheer", amount)
	for i in _blocks.size():
		if is_instance_valid(_blocks[i]):
			_blocks[i].position.y = _heights[i] + BLOCK_BOB * amount * absf(sin(_left * BLOCK_SPEED + i))
