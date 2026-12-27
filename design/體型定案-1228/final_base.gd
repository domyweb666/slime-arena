extends Node3D
## 複製自 design/裝備系統樣張-1228/puppet_look.gd，多了 motion。
## 一隻擺拍用的角色。plain：現在的主角（hero.glb）。tripo：Tripo 的模型，跟著隱形的 hero.glb 骨架做同一套動作，手上拿原本那把劍。

const RIG := ^"GladiatorRig/Skeleton3D"
## 頭盔頂（不含羽冠）對齊現在主角的 2.04 公尺；模型總高 1.0、羽冠以下約 0.91。
const SIZE := 2.04
## Tripo 的模型面向 +X，轉成跟遊戲一樣面向 +Z。
const TURN := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
## 新骨頭 → [現在的骨頭, 第二根, 混多少]
const MAP := {
	"Hips": ["hips"], "Spine": ["spine"], "Spine1": ["spine", "chest", 0.5], "Spine2": ["chest"],
	"Neck": ["chest", "head", 0.5], "Head": ["head"],
	"LeftShoulder": ["shoulder.l"], "LeftArm": ["upperarm.l"], "LeftForeArm": ["lowerarm.l"], "LeftHand": ["hand.l"],
	"RightShoulder": ["shoulder.r"], "RightArm": ["upperarm.r"], "RightForeArm": ["lowerarm.r"], "RightHand": ["hand.r"],
	"LeftUpLeg": ["upperleg.l"], "LeftLeg": ["lowerleg.l"], "LeftFoot": ["foot.l"], "LeftToeBase": ["toes.l"],
	"RightUpLeg": ["upperleg.r"], "RightLeg": ["lowerleg.r"], "RightFoot": ["foot.r"], "RightToeBase": ["toes.r"],
}
## 站姿本來就不一樣的四肢：先轉到現在主角的方向。[新骨頭, 新的下一節, 舊骨頭, 舊的下一節]
const LIMBS := [
	["LeftArm", "LeftForeArm", "upperarm.l", "lowerarm.l"], ["LeftForeArm", "LeftHand", "lowerarm.l", "wrist.l"],
	["RightArm", "RightForeArm", "upperarm.r", "lowerarm.r"], ["RightForeArm", "RightHand", "lowerarm.r", "wrist.r"],
	["LeftUpLeg", "LeftLeg", "upperleg.l", "lowerleg.l"], ["LeftLeg", "LeftFoot", "lowerleg.l", "foot.l"],
	["RightUpLeg", "RightLeg", "upperleg.r", "lowerleg.r"], ["RightLeg", "RightFoot", "lowerleg.r", "foot.r"],
]

var hero: Node3D
var bones: Skeleton3D
var player: AnimationPlayer
var body: Skeleton3D
var _fix := {}
var _blade := Vector3.ZERO
var _names := {}


## 動作從哪個檔來。「定案」＝很誇張，只有落地斬從滿強度收到 0.55，跟主角同一份 assets/foes/hero_v2.glb；
## 「原本」＝hero.glb；「大一點」「很誇張」＝design/動作誇張-1228 那兩份，比對用。
static var motion := "定案"


func set_up(glb: String) -> void:
	hero = _source()
	add_child(hero)
	bones = hero.get_node(RIG)
	player = hero.get_node(^"AnimationPlayer")
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var paint := GladiatorVisual.team_material(Color(0.18, 0.8, 0.25))
	for mesh: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = paint
		mesh.layers = FighterLight.LAYER
		mesh.visible = glb.is_empty() or mesh.name == "Sword"
	add_child(DropShadow.create(0.6, 0.66))
	if not glb.is_empty():
		_load_body(glb)


static func _source() -> Node3D:
	if motion == "原本":
		return (load("res://assets/foes/hero.glb") as PackedScene).instantiate() as Node3D
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var path := "res://assets/foes/hero_v2.glb" if motion == "定案" else "res://design/動作誇張-1228/hero_v2_%s.glb" % motion
	var error := document.append_from_file(ProjectSettings.globalize_path(path), state)
	assert(error == OK, "讀不到 " + path)
	return document.generate_scene(state, 30.0) as Node3D


func _load_body(path: String) -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(path), state)
	assert(error == OK, "讀不到 %s（%d）" % [path, error])
	var model := document.generate_scene(state) as Node3D
	add_child(model)
	model.transform = Transform3D(TURN.scaled(Vector3.ONE * SIZE), Vector3.ZERO)
	body = model.find_children("*", "Skeleton3D", true, false)[0]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var paint := GladiatorVisual.team_material(Color.WHITE)
		var mask := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
		paint.set_shader_parameter(&"base_tex", (mesh.get_active_material(0) as BaseMaterial3D).albedo_texture)
		paint.set_shader_parameter(&"mask_tex", ImageTexture.create_from_image(mask))
		mesh.material_override = paint
		mesh.layers = FighterLight.LAYER
		print("[tripo] 貼圖 ", (mesh.get_active_material(0) as Material), " 骨頭 ", body.get_bone_count(), " 骨架位置 ", body.transform)
	for i in body.get_bone_count():
		_names[body.get_bone_name(i).get_slice(":", 1).trim_prefix("mixamorig_")] = i
	# 劍尖方向（掛劍的骨頭自己的座標）：劍上離握把最遠的點。
	var slot := bones.get_bone_global_rest(bones.find_bone("handslot.r"))
	var far := 0.0
	for v: Vector3 in (hero.find_child("Sword", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if v.distance_to(slot.origin) > far:
			far = v.distance_to(slot.origin)
			_blade = slot.basis.orthonormalized().inverse() * (v - slot.origin).normalized()
	for limb: Array in LIMBS:
		var mine := TURN * (_rest(limb[1]).origin - _rest(limb[0]).origin).normalized()
		var theirs := (_old_rest(limb[3]).origin - _old_rest(limb[2]).origin).normalized()
		_fix[limb[0]] = Basis(Quaternion(mine, theirs))
	for side: String in ["Left", "Right"]:
		var s := side[0].to_lower()
		var mine := _frame(TURN * (_rest(side + "Hand").origin - _rest(side + "ForeArm").origin), TURN * (_rest(side + "HandIndex1").origin - _rest(side + "HandPinky1").origin))
		var theirs := _frame(_old_rest("wrist." + s).origin - _old_rest("lowerarm." + s).origin, _old_rest("handslot." + s).basis.orthonormalized() * _blade)
		_fix[side + "Hand"] = theirs * mine.inverse()


func _rest(bone: String) -> Transform3D:
	return body.get_bone_global_rest(_names[bone])


func _old_rest(bone: String) -> Transform3D:
	return bones.get_bone_global_rest(bones.find_bone(bone))


func _frame(along: Vector3, up: Vector3) -> Basis:
	var y := along.normalized()
	var x := y.cross(up).normalized()
	return Basis(x, y, x.cross(y))


func pose(clip: StringName, at: float) -> void:
	player.play(clip)
	player.seek(at, true)
	player.advance(0.0)
	if body != null:
		_follow()


func _moved(bone: String) -> Quaternion:
	var i := bones.find_bone(bone)
	return (bones.get_bone_global_pose(i).basis.orthonormalized() * bones.get_bone_global_rest(i).basis.orthonormalized().inverse()).get_rotation_quaternion()


func _follow() -> void:
	body.reset_bone_poses()
	var ratio := _rest("LeftUpLeg").origin.y * SIZE / _old_rest("upperleg.l").origin.y
	# 上層的骨頭先擺。
	for bone: String in MAP:
		var from: Array = MAP[bone]
		var turn := _moved(from[0])
		if from.size() > 1:
			turn = turn.slerp(_moved(from[1]), from[2])
		var i: int = _names[bone]
		var fix: Basis = _fix.get(bone, Basis())
		var target := body.get_bone_global_pose(i)
		target.basis = TURN.inverse() * Basis(turn) * fix * TURN * _rest(bone).basis.orthonormalized()
		if bone == "Hips":
			var step := bones.get_bone_global_pose(bones.find_bone("hips")).origin - _old_rest("hips").origin
			target.origin = _rest(bone).origin + TURN.inverse() * step * ratio / SIZE
		body.set_bone_global_pose(i, target)
	# 劍跟著右手走，左手再去握劍柄。
	var held := bones.get_bone_global_pose(bones.find_bone("handslot.r")).origin
	var other := bones.get_bone_global_pose(bones.find_bone("handslot.l")).origin
	var shift := TURN * _grip("Right") * SIZE - held
	hero.position = shift
	_reach_left(TURN.inverse() * (other + shift) / SIZE)


## 握拳的中心（新骨架座標）。
func _grip(side: String) -> Vector3:
	var a := body.get_bone_global_pose(_names[side + "HandMiddle2"]).origin
	var b := body.get_bone_global_pose(_names[side + "HandMiddle4"]).origin
	var c := body.get_bone_global_pose(_names[side + "HandThumb2"]).origin
	return (a + b + c) / 3.0


## 兩節手臂彎到握拳中心碰到 target，手掌方向不變。
func _reach_left(target: Vector3) -> void:
	var arm: int = _names["LeftArm"]
	var fore: int = _names["LeftForeArm"]
	var hand: int = _names["LeftHand"]
	var palm := body.get_bone_global_pose(hand)
	var goal := target - (_grip("Left") - palm.origin)
	var s := body.get_bone_global_pose(arm).origin
	var e := body.get_bone_global_pose(fore).origin
	var upper := s.distance_to(e)
	var lower := e.distance_to(palm.origin)
	var way := goal - s
	var reach := clampf(way.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	way = way.normalized()
	var pole := (e - s) - way * (e - s).dot(way)
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var elbow := s + way * along + pole.normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
	var end := s + way * reach
	_swing(arm, e - s, elbow - s)
	_swing(fore, body.get_bone_global_pose(hand).origin - body.get_bone_global_pose(fore).origin, end - elbow)
	palm.origin = body.get_bone_global_pose(hand).origin
	body.set_bone_global_pose(hand, palm)


func _swing(bone: int, from: Vector3, to: Vector3) -> void:
	var at := body.get_bone_global_pose(bone)
	at.basis = Basis(Quaternion(from.normalized(), to.normalized())) * at.basis
	body.set_bone_global_pose(bone, at)
