class_name SkillLook
extends RefCounted
## 玩家招式的動作與手上的東西，跟菁英借：擲矛用獵人的動作與飛行長矛，盾擋用鐵牆的動作與盾。旋風斬用自己的揮劍。
## 菁英的骨架是整副等比放大的，搬過來要縮回一般大小。

const LIBRARY := &"skill"
const SOURCES: Dictionary[String, Dictionary] = {
	"spear": {"model": "spear", "clips": [&"spear_ready", &"spear_throw"]},
	"shield": {"model": "wall", "clips": [&"wall_hold", &"wall_bash"]},
}
const LOOPING: Array[StringName] = [&"wall_hold"]


## 把這一招的動作加進 player，回傳手上那樣東西（先藏著）；不用借的招式回傳 null。
static func borrow(id: String, player: AnimationPlayer, skeleton: Skeleton3D, color: Color) -> Node3D:
	if not SOURCES.has(id):
		return null
	var source := EliteData.model(SOURCES[id]["model"]).instantiate()
	var their_player := source.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	var their_skeleton := source.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	var shrink := _hips_height(skeleton) / _hips_height(their_skeleton)
	var library := AnimationLibrary.new()
	for clip: StringName in SOURCES[id]["clips"]:
		library.add_animation(clip, _shrunk(their_player.get_animation(clip), shrink))
		_keep_left_hand(library.get_animation(clip), their_skeleton, shrink)
		if clip in LOOPING:
			library.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.add_animation_library(LIBRARY, library)
	var held := _hold_spear(skeleton) if id == "spear" else _hold_shield(their_skeleton, skeleton)
	source.free()
	var look := GladiatorVisual.elite_material(color)
	for mesh: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false) + ([held] if held is MeshInstance3D else []):
		mesh.material_override = look
		mesh.layers = FighterLight.LAYER
	held.visible = false
	return held


static func _hips_height(skeleton: Skeleton3D) -> float:
	return skeleton.get_bone_global_rest(skeleton.find_bone(&"hips")).origin.y


static func _shrunk(clip: Animation, ratio: float) -> Animation:
	var made := clip.duplicate() as Animation
	for track in made.get_track_count():
		if made.track_get_type(track) != Animation.TYPE_POSITION_3D:
			continue
		assert(not made.track_is_compressed(track), "壓縮過的動作改不了大小")
		for key in made.track_get_key_count(track):
			made.track_set_key_value(track, key, (made.track_get_key_value(track, key) as Vector3) * ratio)
	return made


## 左手的掛點，鐵牆的擺法跟大劍客不一樣（要拿盾），動作裡又沒寫：補上他的擺法，盾才會立起來。平常左手沒拿東西，留著沒關係。
static func _keep_left_hand(clip: Animation, theirs: Skeleton3D, ratio: float) -> void:
	var bone := theirs.find_bone(&"handslot.l")
	if bone < 0:
		bone = theirs.find_bone(&"handslot_l")
	assert(bone >= 0, "菁英的骨架沒有左手掛點")
	var path := NodePath("%s:%s" % [GladiatorVisual.SKELETON_PATH, theirs.get_bone_name(bone)])
	var rest := theirs.get_bone_rest(bone)
	if clip.find_track(path, Animation.TYPE_ROTATION_3D) < 0:
		clip.rotation_track_insert_key(_add_track(clip, Animation.TYPE_ROTATION_3D, path), 0.0, rest.basis.get_rotation_quaternion())
	if clip.find_track(path, Animation.TYPE_POSITION_3D) < 0:
		clip.position_track_insert_key(_add_track(clip, Animation.TYPE_POSITION_3D, path), 0.0, rest.origin * ratio)


static func _add_track(clip: Animation, type: Animation.TrackType, path: NodePath) -> int:
	var track := clip.add_track(type)
	clip.track_set_path(track, path)
	return track


## 右手握著矛：掛點的 +Y 指向尖端，模型的尖端是 +Z。
static func _hold_spear(skeleton: Skeleton3D) -> Node3D:
	var hook := BoneAttachment3D.new()
	skeleton.add_child(hook)
	hook.bone_name = &"handslot.r" if skeleton.find_bone(&"handslot.r") >= 0 else &"handslot_r"
	var spear := SpearShot.MODEL.instantiate() as Node3D
	spear.rotation.x = -PI * 0.5
	hook.add_child(spear)
	return hook


## 鐵牆的盾是蒙皮的，骨頭照名字對，換到自己的骨架底下就好。
static func _hold_shield(theirs: Skeleton3D, mine: Skeleton3D) -> Node3D:
	var shield := theirs.find_child("Shield", true, false) as MeshInstance3D
	assert(shield != null and shield.skin != null, "鐵牆的模型沒有 Shield")
	shield.get_parent().remove_child(shield)
	shield.owner = null
	shield.name = "HeldShield"
	mine.add_child(shield)
	shield.skeleton = shield.get_path_to(mine)
	return shield
