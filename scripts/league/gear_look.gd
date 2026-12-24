class_name GearLook
extends RefCounted
## 聯賽裝備的外觀：把 assets/gladiator/gear/<裝備 id>.glb 穿到大劍客身上，換掉原本那個部件。
## 檔案還沒有就留著原本的部件，不會當掉；缺哪些問 missing()（測試會列出來）。
## 還沒拿到頭盔的新手沒有頭盔。只換外觀，不影響打不打得到。

const DIR := "res://assets/gladiator/gear/"
## 還沒拿到護甲的新手肩甲。
const ROOKIE_PAULDRON := "pauldron_rookie"
## 裝備自己的貼圖與隊伍色遮罩（跟身體不是同一張）。
const BASE_TEXTURE := DIR + "gear_base.png"
const MASK_TEXTURE := DIR + "gear_mask.png"
const ICON_DIR := "res://assets/gladiator/gear/icons/"
## 每一格換掉模型上的哪幾個網格、沒有蒙皮的裝備掛在哪根骨頭。
const PARTS: Dictionary[String, Array] = {
	LeagueData.SLOT_SWORD: ["Sword"],
	LeagueData.SLOT_HELMET: ["Helmet"],
	LeagueData.SLOT_ARMOR: ["Pauldron_L", "Pauldron_R"],
}
const BONES: Dictionary[String, StringName] = {
	LeagueData.SLOT_SWORD: &"handslot.r", LeagueData.SLOT_HELMET: &"head", LeagueData.SLOT_ARMOR: &"chest",
}


static func model_path(id: String) -> String:
	return DIR + id + ".glb"


static func icon_path(id: String) -> String:
	return ICON_DIR + id + ".png"


## 還沒有的素材檔。
static func missing() -> Array[String]:
	var paths: Array[String] = []
	for entry in LeagueData.GEAR:
		for path: String in [model_path(entry["id"]), icon_path(entry["id"])]:
			if not ResourceLoader.exists(path):
				paths.append(path)
	return paths


## 穿上這些裝備（gear_ids 可以是空的，那就是新手外觀）。回傳多出來的網格，材質由呼叫的人換。
static func apply(skeleton: Skeleton3D, gear_ids: Array[String]) -> Array[MeshInstance3D]:
	var added: Array[MeshInstance3D] = []
	_show_parts(skeleton, LeagueData.SLOT_HELMET, false)
	var wearing: Dictionary[String, String] = {}
	for id in gear_ids:
		wearing[id] = LeagueData.gear(id)["slot"]
	if not LeagueData.SLOT_ARMOR in wearing.values():
		wearing[ROOKIE_PAULDRON] = LeagueData.SLOT_ARMOR
	for id in wearing:
		var slot := wearing[id]
		var worn := _load_meshes(skeleton, id, slot)
		_show_parts(skeleton, slot, worn.is_empty())
		added.append_array(worn)
	return added


static func _show_parts(skeleton: Skeleton3D, slot: String, shown: bool) -> void:
	for part: String in PARTS[slot]:
		var mesh := skeleton.find_child(part, true, false) as MeshInstance3D
		if mesh == null:
			push_error("[GearLook] 大劍客模型沒有 %s" % part)
			continue
		mesh.visible = shown


static func _load_meshes(skeleton: Skeleton3D, id: String, slot: String) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if not ResourceLoader.exists(model_path(id)):
		return meshes
	var scene := load(model_path(id)) as PackedScene
	if scene == null:
		push_error("[GearLook] 裝備模型讀不到：%s，先用原本的部件" % model_path(id))
		return meshes
	var model := scene.instantiate()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var at := _transform_in(model, mesh)
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		if mesh.skin != null:
			skeleton.add_child(mesh)
			mesh.skeleton = mesh.get_path_to(skeleton)
		else:
			var hook := BoneAttachment3D.new()
			skeleton.add_child(hook)
			hook.bone_name = BONES[slot]
			hook.add_child(mesh)
			mesh.transform = at
		meshes.append(mesh)
	model.free()
	if meshes.is_empty():
		push_error("[GearLook] 裝備模型裡沒有網格：%s，先用原本的部件" % model_path(id))
	return meshes


static func _transform_in(root: Node, mesh: Node3D) -> Transform3D:
	var at := mesh.transform
	var parent := mesh.get_parent()
	while parent != root and parent is Node3D:
		at = (parent as Node3D).transform * at
		parent = parent.get_parent()
	return at
