extends Node
## 玩家靠近下牆（靠鏡頭那一側）時，前排觀眾的帽子、牆頭的木樁會擋到他：把擋到的那一小塊淡成半透明（多米 2026-12-30 定案）。
## 做法在 shaders/occluder_fade.gdshader：只淡「比玩家靠近鏡頭、畫面上又在玩家附近」的像素，用網點丟像素，不用排序。
## 平常場地用原本的材質，一點都不多花；玩家走進下牆前 occluder_zone 公尺才把靠鏡頭那半邊的場地模型換成會淡的材質，
## occluder_fade_time 秒內淡出，離開後淡回來再換回去。只看鏡頭跟著的那個人，對手被擋到不管。
## 由 CameraRig 建立（用 preload，沒有 class_name）。四個圓形場地與羅馬第二版都是同一套節點（assets/arena/README.md），替身場地沒有看台，不用管。

const SHADER := preload("res://shaders/occluder_fade.gdshader")
const CHEER_SHADER := preload("res://assets/crowd/crowd_cheer.gdshader")
## 這幾種不換：地面、場內的坑、火（本來就透光）、旗。
const SKIP: Array[String] = ["Ground", "Pit", "Fire_", "Flag_"]

## 現在淡幾成（0～1）。
var strength := 0.0

var _rig: CameraRig
var _cfg: GameConfig
var _found := false
## 每一塊：{node, fade（會淡的材質）, original（原本蓋在上面的材質，沒有就是 null）, cheer（CrowdStands 換上的歡呼材質，沒有就是 null）}。
var _parts: Array[Dictionary] = []
var _swapped := false


func setup(rig: CameraRig) -> void:
	_rig = rig
	_cfg = Cfg.data


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	var wanted := 1.0 if _is_near_bottom() else 0.0
	if wanted == 0.0 and strength == 0.0:
		return
	if not _found:
		_find_parts()
	strength = move_toward(strength, wanted, real_delta / maxf(_cfg.occluder_fade_time, 0.001))
	_swap(strength > 0.0)
	if not _swapped:
		return
	var center := _rig.target.global_position + Vector3.UP * _cfg.occluder_center_height
	var character := _rig.target as SlimeCharacter
	if character != null:
		center.y += character.visual_height
	for part in _parts:
		var material: ShaderMaterial = part["fade"]
		material.set_shader_parameter(&"fade_center", center)
		material.set_shader_parameter(&"fade_strength", strength)
		if part["cheer"] != null:
			material.set_shader_parameter(&"cheer", (part["cheer"] as ShaderMaterial).get_shader_parameter(&"cheer"))


## 還有幾塊場地模型會淡（測試用；要先靠近過下牆才找）。
func part_count() -> int:
	return _parts.size()


## 現在是不是換上會淡的材質了（測試用）。
func is_swapped() -> bool:
	return _swapped


## 鏡頭跟著的人活著、離下牆不到 occluder_zone 公尺。結算舞台不算。
func _is_near_bottom() -> bool:
	var target := _rig.target
	if target == null or _rig._stage_on:
		return false
	var character := target as SlimeCharacter
	if character != null and not character.is_alive():
		return false
	return target.global_position.z > ArenaBounds.half.y - _cfg.occluder_zone


## 第一次靠近下牆才找：這時候 CrowdStands 已經把觀眾換成歡呼材質了。只收靠鏡頭那半邊有東西的。
func _find_parts() -> void:
	_found = true
	var dressing := get_tree().current_scene.find_child("ArenaDressing", true, false) if get_tree().current_scene != null else null
	if dressing == null:
		return
	for node: MeshInstance3D in dressing.find_children("*", "MeshInstance3D", true, false):
		if SKIP.any(func(start: String) -> bool: return node.name.begins_with(start)) or node.mesh == null or node.mesh.get_surface_count() != 1:
			continue
		var base := node.mesh.surface_get_material(0) as BaseMaterial3D
		if base == null or base.cull_mode != BaseMaterial3D.CULL_BACK or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if (node.global_transform * node.get_aabb()).end.z < 0.0:
			continue
		var cheer := node.material_override as ShaderMaterial
		if node.material_override != null and (cheer == null or cheer.shader != CHEER_SHADER):
			continue
		var fade := ShaderMaterial.new()
		fade.shader = SHADER
		fade.set_shader_parameter(&"atlas", base.albedo_texture)
		fade.set_shader_parameter(&"fade_radius", _cfg.occluder_radius)
		fade.set_shader_parameter(&"fade_soft", _cfg.occluder_soft)
		fade.set_shader_parameter(&"fade_tall", _cfg.occluder_tall)
		fade.set_shader_parameter(&"fade_keep", _cfg.occluder_keep)
		_parts.append({"node": node, "fade": fade, "original": node.material_override, "cheer": cheer})


func _swap(on: bool) -> void:
	if on == _swapped:
		return
	_swapped = on
	for part in _parts:
		var node: MeshInstance3D = part["node"]
		if is_instance_valid(node):
			node.material_override = part["fade"] if on else part["original"]
