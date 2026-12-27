extends "res://design/體型定案-1228/final_base.gd"
## 複製自 design/裝備系統樣張-1228/gear_puppet.gd，只換了上一層。
## 會換裝的素體：一張零件表、一張角色表、一個 wear()。做新角色＝在 OUTFITS 加一行，不用做新模型。

const BODY := "res://design/裝備系統樣張-1228/素體.glb"
const GEAR := "res://design/裝備系統樣張-1228/裝備.glb"
const SKIN := &"貼身"
const CAPE := &"披風"
const RIGHT := &"右手"
const LEFT := &"左前臂"

## 零件名 → [[網格, 掛哪裡], …]。掛哪裡：骨頭名字、貼身（跟著皮膚彎）、披風、右手、左前臂。
const PARTS := {
	"羅馬盔": [["helm_roman", &"Head"], ["crest", &"Head"]],
	"寬簷鍋盔": [["pot", &"Head"]],
	"平頂桶盔": [["bucket", &"Head"]],
	"高圓錐盔": [["cone", &"Head"]],
	"飛行皮帽": [["cap", &"Head"], ["goggles", &"Head"]],
	"金肩甲": [["pauldron", &"LeftShoulder"], ["strap", SKIN]],
	"皮背帶": [["strap", SKIN]],
	"布領巾": [["neckerchief", SKIN]],
	"斜披布": [["drape", SKIN]],
	"短披風": [["cape", CAPE], ["cape_roll", SKIN]],
	"火藥桶": [["barrel", &"Spine2"], ["sling", SKIN]],
	"大劍": [["sword", RIGHT]],
	"短劍": [["short", RIGHT]],
	"長矛": [["spear", RIGHT]],
	"圓炸彈": [["bomb", RIGHT]],
	"大方盾": [["shield", LEFT]],
}
## 要兩隻手握的武器；其他武器左手不去握柄。
const TWO_HANDED := ["大劍", "長矛"]

## 角色表。每一格填零件名，沒有就不寫。
const OUTFITS := {
	"素體": {"隊伍色": Color(0.18, 0.8, 0.25)},
	"主角": {"頭": "羅馬盔", "身": "金肩甲", "背": "短披風", "右手": "大劍", "隊伍色": Color(0.16, 1.0, 0.22)},
	"新兵": {"頭": "寬簷鍋盔", "身": "布領巾", "右手": "短劍", "隊伍色": Color(1.0, 0.88, 0.05)},
	"盾兵": {"頭": "平頂桶盔", "身": "皮背帶", "右手": "短劍", "左手": "大方盾", "隊伍色": Color(0.12, 0.42, 1.0)},
	"矛兵": {"頭": "高圓錐盔", "身": "斜披布", "右手": "長矛", "隊伍色": Color(1.0, 0.98, 0.92)},
	"炸彈兵": {"頭": "飛行皮帽", "背": "火藥桶", "右手": "圓炸彈", "隊伍色": Color(1.0, 0.16, 0.10)},
	"百夫長": {"頭": "羅馬盔", "背": "短披風", "右手": "短劍", "左手": "大方盾", "隊伍色": Color(0.72, 0.22, 1.0)},
	"城門衛兵": {"頭": "平頂桶盔", "身": "金肩甲", "右手": "長矛", "隊伍色": Color(0.05, 0.80, 0.86)},
	"爆破手": {"頭": "高圓錐盔", "身": "布領巾", "背": "火藥桶", "右手": "大劍", "隊伍色": Color(1.0, 0.42, 0.06)},
}

## 左手不握柄的時候，拳頭放哪裡（素體站姿的位置，遊戲方向：+X 左手邊、+Z 正面）。
const HOLD_SHIELD := Vector3(0.31, 0.57, 0.17)
const HOLD_FREE := Vector3(0.27, 0.45, 0.07)
## 披風往後飄幾度。
const SWING := {&"run": 26.0, &"leap_start": 10.0, &"leap_air": 24.0, &"leap_slam": 0.0}

## 胸口（素體站姿、遊戲方向）；單手拿東西時右臂往外張開幾度。
const CHEST := Vector3(0, 0.645, 0.03)
const OPEN := 42.0
## 圓炸彈太大，手臂要再張開，不然跳起來會擋臉。
const OPEN_BOMB := {&"leap_start": 118.0, &"leap_air": 118.0, &"leap_slam": 70.0, &"victory": 105.0}
## 脖子、頭往上抬幾度；長矛站姿扳直幾度。
const LIFT := Vector2(6, 15)
const STEEP := 24.0

var _meshes := {}
var _soft := {}

var _roll := Basis()
var _roll_known := false
var _left := HOLD_FREE
var _both := true
var _steep := 0.0
var _bomb := false
var _clip := &""
var _cape: MeshInstance3D
var _faces := 0


func wear(who: String) -> void:
	set_up(BODY)
	(hero.find_child("Sword", true, false) as MeshInstance3D).visible = false
	if _meshes.is_empty():
		_load_gear()
	var outfit: Dictionary = OUTFITS[who]
	var paint := GladiatorVisual.team_material(outfit["隊伍色"])
	_both = outfit.get("右手", "") in TWO_HANDED and not outfit.has("左手")
	_bomb = outfit.get("右手", "") == "圓炸彈"
	_left = HOLD_SHIELD if outfit.has("左手") else HOLD_FREE
	pose(&"idle", 0.3)
	_steep = STEEP if outfit.get("右手", "") == "長矛" else 0.0
	for slot: String in ["頭", "身", "背", "右手", "左手"]:
		if outfit.has(slot):
			for piece: Array in PARTS[outfit[slot]]:
				_hang(piece[0], piece[1], paint)
	print("[gear] %s 裝備 %d 面" % [who, _faces])


func pose(clip: StringName, at: float) -> void:
	_clip = clip
	super(clip, at)
	if _cape != null:
		var chest := body.get_bone_global_pose(_names["Spine2"]) * _rest("Spine2").affine_inverse()
		var pin := Vector3(0, 0.765, -0.15)
		var swing := Basis(Vector3.RIGHT, deg_to_rad(SWING.get(clip, 0.0)))
		_cape.transform = chest * Transform3D(TURN.inverse() * swing, TURN.inverse() * (pin - swing * pin))


func _hang(mesh: String, where: StringName, paint: Material) -> void:
	var piece := MeshInstance3D.new()
	piece.name = mesh
	piece.mesh = _meshes[mesh]
	piece.material_override = paint
	piece.layers = FighterLight.LAYER
	_faces += (piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var upright := Transform3D(TURN.inverse(), Vector3.ZERO)
	match where:
		SKIN:
			if not _soft.has(mesh):
				_soft[mesh] = _bend(piece.mesh)
			piece.mesh = _soft[mesh]
			body.add_child(piece)
			var skin := Skin.new()
			for i in body.get_bone_count():
				skin.add_bind(i, body.get_bone_global_rest(i).affine_inverse())
			piece.skin = skin
			piece.skeleton = ^".."
		CAPE:
			body.add_child(piece)
			_cape = piece
		RIGHT:
			var slot := bones.get_bone_global_pose(bones.find_bone("handslot.r")).basis.orthonormalized()
			_pin(piece, "RightHand", _pose_of("RightHand").affine_inverse() * Transform3D(TURN.inverse() * slot, _grip("Right")))
		LEFT:
			# 站著的時候盾是直的、朝前偏左一點；之後跟著前臂走。
			var arm := _pose_of("LeftForeArm")
			var hold := arm.origin.lerp(_pose_of("LeftHand").origin, 0.72) + TURN.inverse() * Vector3(0.10, 0.00, 0.125)
			_pin(piece, "LeftForeArm", arm.affine_inverse() * Transform3D(TURN.inverse() * Basis(Vector3.UP, deg_to_rad(14.0)), hold))
		_:
			_pin(piece, where, _rest(where).affine_inverse() * upright)


func _pose_of(bone: String) -> Transform3D:
	return body.get_bone_global_pose(_names[bone])


func _pin(piece: MeshInstance3D, bone: String, at: Transform3D) -> void:
	var holder := BoneAttachment3D.new()
	body.add_child(holder)
	holder.bone_idx = _names[bone]
	holder.add_child(piece)
	piece.transform = at


## 單手武器：右手臂往外張開，左手擺自己的位置（舉盾或握拳），不去握柄。
func _reach_left(target: Vector3) -> void:
	var lift := LIFT * (0.3 if _clip == &"victory" else 1.0)
	_lift("Neck", lift.x)
	_lift("Head", lift.y)
	if _both:
		if _steep > 0.0 and _clip == &"idle":
			target = _raise_shaft(target)
		super(target)
		return
	var arm := _pose_of("RightArm")
	arm.basis = TURN.inverse() * Basis(Vector3.UP, deg_to_rad(-(OPEN_BOMB.get(_clip, 70.0) if _bomb else OPEN))) * TURN * arm.basis
	body.set_bone_global_pose(_names["RightArm"], arm)
	var stand := _upright()
	super(stand * (_left - CHEST))
	body.reset_bone_pose(_names["LeftHand"])
	# 前臂不要自己打轉：照站姿記下來的方向擺，再對準手的位置，盾才不會翻平。
	var fore := _pose_of("LeftForeArm")
	var way := _pose_of("LeftHand").origin - fore.origin
	if not _roll_known:
		_roll = stand.basis.inverse() * fore.basis
		_roll_known = true
	fore.basis = stand.basis * _roll
	body.set_bone_global_pose(_names["LeftForeArm"], fore)
	_swing(_names["LeftForeArm"], _pose_of("LeftHand").origin - fore.origin, way)


## 頭往上抬，俯角 42 度才看得到眼睛。勝利動作本來就抬頭，只加一點。
func _lift(bone: String, angle: float) -> void:
	var at := _pose_of(bone)
	var side := (at.basis * _rest(bone).basis.inverse() * (TURN.inverse() * Vector3.RIGHT)).normalized()
	at.basis = Basis(side, deg_to_rad(-angle)) * at.basis
	body.set_bone_global_pose(_names[bone], at)


## 站著的時候把長矛扳得更直：右手腕帶著矛往上轉，左手照著新的矛桿去握。
func _raise_shaft(target: Vector3) -> Vector3:
	var shaft := TURN.inverse() * bones.get_bone_global_pose(bones.find_bone("handslot.r")).basis.orthonormalized() * Vector3.UP
	var turn := Basis(shaft.cross(Vector3.UP).normalized(), deg_to_rad(_steep))
	var grip := _grip("Right")
	var hand := _pose_of("RightHand")
	hand = Transform3D(turn * hand.basis, grip + turn * (hand.origin - grip))
	hand.origin = _pose_of("RightHand").origin
	body.set_bone_global_pose(_names["RightHand"], hand)
	return _grip("Right") + turn * (target - grip)


## 胸口的位置，方向只留左右轉、前傾只跟三成。
func _upright() -> Transform3D:
	var chest := _pose_of("Spine2") * _rest("Spine2").affine_inverse()
	var lean := (TURN * chest.basis * TURN.inverse()).orthonormalized()
	var front := lean * Vector3.BACK
	var turn := Basis(Vector3.UP, atan2(front.x, front.z)).slerp(lean, 0.3)
	return Transform3D(TURN.inverse() * turn, chest * (TURN.inverse() * CHEST))


func _load_gear() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(GEAR), state)
	assert(error == OK, "讀不到 %s" % GEAR)
	var scene := document.generate_scene(state)
	for one: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(one.name)] = one.mesh
	scene.free()


## 貼身的布跟皮帶：每個點抄離它最近的幾個軀幹頂點的骨頭權重，身體怎麼彎它就怎麼彎。
func _bend(mesh: Mesh) -> ArrayMesh:
	var skinned: MeshInstance3D = body.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.skin != null and not m.name in _meshes)[0]
	var flesh := skinned.mesh.surface_get_arrays(0)
	var at: PackedVector3Array = flesh[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = flesh[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = flesh[Mesh.ARRAY_WEIGHTS]
	var bind := PackedInt32Array()
	for i in skinned.skin.get_bind_count():
		var bone := skinned.skin.get_bind_bone(i)
		bind.append(bone if bone >= 0 else body.find_bone(skinned.skin.get_bind_name(i)))
	var good := {}
	for bone: String in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder"]:
		good[_names[bone]] = true
	var near := PackedInt32Array()
	for v in at.size():
		var top := 0
		for k in 4:
			if weights[v * 4 + k] > weights[v * 4 + top]:
				top = k
		if good.has(bind[joints[v * 4 + top]]):
			near.append(v)
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var out_joints := PackedInt32Array()
	var out_weights := PackedFloat32Array()
	var known := {}
	for p in points.size():
		var here := TURN.inverse() * points[p]
		points[p] = here
		normals[p] = TURN.inverse() * normals[p]
		if not known.has(here):
			var sum := {}
			for v in near:
				var d := here.distance_squared_to(at[v])
				if d < 0.0064:
					var w := 1.0 / pow(d + 0.0002, 2.0)
					for k in 4:
						var bone := bind[joints[v * 4 + k]]
						sum[bone] = sum.get(bone, 0.0) + w * weights[v * 4 + k]
			if sum.is_empty():
				sum[_names["Spine2"]] = 1.0
			var order := sum.keys()
			order.sort_custom(func(a: int, b: int) -> bool: return sum[a] > sum[b])
			order.resize(mini(order.size(), 4))
			var total := 0.0
			for bone: int in order:
				total += sum[bone]
			known[here] = [order, order.map(func(bone: int) -> float: return sum[bone] / total)]
		var entry: Array = known[here]
		for k in 4:
			out_joints.append(entry[0][k] if k < entry[0].size() else 0)
			out_weights.append(entry[1][k] if k < entry[1].size() else 0.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = out_joints
	arrays[Mesh.ARRAY_WEIGHTS] = out_weights
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
