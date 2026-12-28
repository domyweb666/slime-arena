extends RefCounted
## 每個角色的頭頂離腳底幾公尺：頭上的名牌（WorldOverlay）與懸賞的金冠（Bounty）都照這個擺，角色換造型不用跟著改數字。
## 從他現在用的模型量：綁在 head 骨頭上的頂點（頭、頭盔、帽尖、牛角）最高到哪。手上的武器、背上的木桶、肩甲、瘋牛噴的氣都不算。
## 模型存的是站直的樣子。一個模型量一次、記在模型節點上：之後頭盔被打飛、做什麼動作都不變；換了模型（穿上聯賽裝備）是新的節點，會重量。
## 在地上一律用站直的高度（height），頭上的東西不會跟著跑步、喘氣晃。跳起來的動作頭抬得比站直高、還會後仰，
## 離地之後（air）頭上的東西改跟著真正的頭（point）走，才不會壓到臉、被頭穿過去。

const HEAD_BONE := &"head"
## 記在模型節點上的兩個數字（模型還沒縮放時的公尺）：頭頂多高、頭頂比 head 骨頭高多少。
const META := &"head_top"
const META_ROOM := &"head_room"
## 離地這麼高（公尺）之後整個跟著真正的頭走；從地面到這個高度之間慢慢換過去，起跳時才不會跳一格。
const AIR_FOLLOW := 1.0
## 一個頂點有這麼多比重綁在 head 上才算頭上的。
const MIN_WEIGHT := 0.5
## 戴在頭上的東西（懸賞的金冠）照個子縮小：頭頂到這麼高（公尺）以上的戴原本的大小，矮的照比例縮，最小縮到 WORN_MIN。
## 頭寬量過，不能用：大塊頭 0.57、矛兵 0.72 的頭跟瘦猴 0.58 差不多寬，照頭寬大隻的也會跟著變小。
const WORN_FULL_HEIGHT := 2.6
const WORN_MIN := 0.6


## 頭頂離腳底幾公尺（體型、「變大」都算進去了）。量不到會報錯，改用一般大劍客的高度（GladiatorVisual.TOP_RATIO）。
static func height(character: SlimeCharacter) -> float:
	var top: float = _measured(character).get_meta(META)
	if top <= 0.0:
		return Cfg.data.body_height * GladiatorVisual.TOP_RATIO * character.visual.grow_scale()
	return top * _scale(character)


## 照他現在的動作，頭頂在世界的哪裡（head 骨頭現在的位置往上加頭頂比它高的那一段）。量不到就是站直的頭頂。
static func point(character: SlimeCharacter) -> Vector3:
	var model := _measured(character)
	if float(model.get_meta(META)) <= 0.0:
		return character.global_position + Vector3.UP * (character.visual_height + height(character))
	var skeleton := model.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(HEAD_BONE)).origin
	return head + Vector3.UP * float(model.get_meta(META_ROOM)) * _scale(character)


## 戴在他頭上的東西要縮成原本的幾成（WORN_MIN 到 1）：金冠（Bounty）照這個縮，名牌（WorldOverlay）讓給金冠的高度也照這個縮。
static func worn_size(character: SlimeCharacter) -> float:
	return clampf(height(character) / WORN_FULL_HEIGHT, WORN_MIN, 1.0)


## 離地多高了，換成 0（在地上，用站直的高度）到 1（整個跟著真正的頭走）。
static func air(character: SlimeCharacter) -> float:
	return clampf(character.visual_height / AIR_FOLLOW, 0.0, 1.0)


## 模型裡的公尺換成場上的公尺：模型自己的縮放（造型定案的大小）再乘上規則的體型。
static func _scale(character: SlimeCharacter) -> float:
	return character.visual._model.scale.y * character.visual.grow_scale()


## 他現在用的模型；還沒量過就先量。
static func _measured(character: SlimeCharacter) -> Node3D:
	assert(character != null and character.visual != null and character.visual._model != null, "量頭頂：角色還沒有模型")
	var model := character.visual._model
	if not model.has_meta(META):
		_measure(model)
	return model


## 量好記在模型節點上；量不到兩個數字都記 0（報一次錯）。
static func _measure(model: Node3D) -> void:
	var skeleton := model.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	var head := skeleton.find_bone(HEAD_BONE)
	var top := 0.0
	var bone_height := 0.0
	if head >= 0:
		var to_model := Transform3D.IDENTITY
		var node: Node3D = skeleton
		while node != model:
			to_model = node.transform * to_model
			node = node.get_parent()
		var head_place := to_model * skeleton.get_bone_global_rest(head)
		bone_height = head_place.origin.y
		for found in skeleton.find_children("*", "MeshInstance3D", true, false):
			top = maxf(top, _part_top(found as MeshInstance3D, head_place, head))
	if top <= 0.0:
		push_error("量頭頂：%s 沒有綁在 %s 骨頭上的網格，名牌與金冠先照一般大劍客的高度擺" % [model.scene_file_path, HEAD_BONE])
	model.set_meta(META, top)
	model.set_meta(META_ROOM, maxf(top - bone_height, 0.0))


## 這個網格綁在 head 上的頂點最高到哪（模型座標）；沒有就是 0。head_place 是 head 骨頭站直時在模型裡的位置。
static func _part_top(part: MeshInstance3D, head_place: Transform3D, head: int) -> float:
	if part.skin == null or part.mesh == null:
		return 0.0
	var bind := -1
	for i in part.skin.get_bind_count():
		var bone := part.skin.get_bind_name(i)
		if bone == HEAD_BONE or (bone == &"" and part.skin.get_bind_bone(i) == head):
			bind = i
	if bind < 0:
		return 0.0
	var place := head_place * part.skin.get_bind_pose(bind)
	var top := 0.0
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / points.size()
		for i in points.size():
			var y := (place * points[i]).y
			if y <= top:
				continue
			var share := 0.0
			for slot in per:
				if bones[i * per + slot] == bind:
					share += weights[i * per + slot]
			if share >= MIN_WEIGHT:
				top = y
	return top
