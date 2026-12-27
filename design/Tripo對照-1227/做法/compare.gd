extends Node
## 現在的主角（左）跟 Tripo 生的角色（右）放在羅馬競技場比。
## sh .autotest/onelife-rules/g.sh tripo 300 "res://design/Tripo對照-1227/做法/Compare.tscn" --resolution 1280x720 -- --autotest-compare [--clip]
## 圖存到 .autotest/tripo/；加 --clip 再存一段動作的每一格。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const Puppet := preload("res://design/Tripo對照-1227/做法/puppet.gd")
const GLB := "res://design/Tripo對照-1227/做法/tripo_hero.glb"
const OUT := "res://.autotest/tripo/"
const CLIP := [[&"idle", 1.6], [&"run", 1.9], [&"idle", 0.4], [&"leap_start", 0.2], [&"leap_air", 0.4], [&"leap_slam", 0.6], [&"idle", 0.4], [&"attack_1", 0.5], [&"attack_2", 0.5], [&"attack_3", 0.66], [&"victory", 1.6]]
var gm: GameManager
var eye: Camera3D
var pair: Array[Node3D] = []


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT + "clip"))
	await _open()
	for i in 2:
		var one := Puppet.new()
		gm.add_child(one)
		one.set_up(GLB if i else "")
		pair.append(one)
	_stand(Vector3(-1.4, 0, 0.6), Vector3(1.4, 0, 0.6), 0.0, &"idle", 0.3)
	_measure()
	await _shot("game")
	_look(Vector3(0.15, 1.2, 0.6), 3.3)
	await _shot("near_front")
	_stand(Vector3(-1.4, 0, 0.6), Vector3(1.4, 0, 0.6), 35.0, &"idle", 0.3)
	await _shot("near_side")
	_stand(Vector3(-1.4, 0, 0.6), Vector3(1.4, 0, 0.6), 180.0, &"idle", 0.3)
	await _shot("near_back")
	_stand(Vector3(-1.5, 0, 0.6), Vector3(1.5, 0, 0.6), 60.0, &"run", 0.15)
	await _shot("near_run")
	_stand(Vector3(-1.5, 0, 0.6), Vector3(1.5, 0, 0.6), 30.0, &"leap_air", 0.2)
	await _shot("near_leap")
	if "--clip" in OS.get_cmdline_user_args():
		await _clip()
	get_tree().quit()


## 印兩隻的肩線、髖線朝向（度）與頭的朝向，站姿該一樣。
func _measure() -> void:
	var one: Node3D = pair[1]
	var old: Skeleton3D = one.bones
	var new: Skeleton3D = one.body
	var a := func(n: String) -> Vector3: return old.get_bone_global_pose(old.find_bone(n)).origin
	var b := func(n: String) -> Vector3: return one.TURN * new.get_bone_global_pose(one._names[n]).origin
	var r := func(n: String) -> Vector3: return one.TURN * new.get_bone_global_rest(one._names[n]).origin
	var yaw := func(v: Vector3) -> float: return rad_to_deg(atan2(-v.z, v.x))
	print("[tripo] 肩線 現在 %.1f 新 %.1f 新的原始 %.1f" % [yaw.call(a.call("upperarm.l") - a.call("upperarm.r")), yaw.call(b.call("LeftArm") - b.call("RightArm")), yaw.call(r.call("LeftArm") - r.call("RightArm"))])
	print("[tripo] 髖線 現在 %.1f 新 %.1f 新的原始 %.1f" % [yaw.call(a.call("upperleg.l") - a.call("upperleg.r")), yaw.call(b.call("LeftUpLeg") - b.call("RightUpLeg")), yaw.call(r.call("LeftUpLeg") - r.call("RightUpLeg"))])


func _clip() -> void:
	_look(Vector3(0, 1.45, 0.6), 4.6)
	var frame := 0
	for part: Array in CLIP:
		var long := pair[0].player.get_animation(part[0]).length as float
		var steps := roundi(part[1] * 30.0)
		for k in steps:
			_stand(Vector3(-1.7, 0, 0.6), Vector3(1.7, 0, 0.6), 25.0, part[0], minf(k / 30.0, long) if long < part[1] - 0.05 and part[0] != &"run" else fmod(k / 30.0, long))
			await DrawnFrame.wait(get_tree())
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "clip/%04d.png" % frame))
			frame += 1


func _open() -> void:
	seed(7)
	ArenaDressing.rome_v2 = true
	MatchRules.next = MatchRules.create(10, 12, 28)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.3)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	gm = get_tree().current_scene
	for c in gm.characters:
		for child in c.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [gm.match_manager, gm.book_spawner, gm.item_spawner, gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	await _wait(1.0)
	# 旁邊留三個真的對手當大小參考，其他藏起來。
	var spots := {1: Vector3(-5.2, 0, -2.6), 2: Vector3(5.2, 0, -2.6), 3: Vector3(0, 0, -4.4)}
	for i in gm.characters.size():
		var c := gm.characters[i]
		c.global_position = spots.get(i, Vector3(0, 0, 1.0) if i == 0 else Vector3(0, -30, 0))
		c.velocity = Vector3.ZERO
		c.facing = Vector3.BACK
		if not spots.has(i):
			c.visible = false
			c.set_process(false)
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	gm.camera_rig.snap_to_target()


func _stand(a: Vector3, b: Vector3, yaw: float, clip: StringName, at: float) -> void:
	for i in 2:
		pair[i].position = b if i else a
		pair[i].call(&"pose", clip, at)
		pair[i].rotation_degrees.y = yaw


func _look(at: Vector3, high: float) -> void:
	if eye == null:
		eye = Camera3D.new()
		gm.add_child(eye)
	# 望遠鏡頭：兩隻左右站開也不會因為透視看起來轉了不同角度。
	eye.fov = 9.0
	eye.rotation = gm.camera_rig.rotation
	eye.position = at + eye.basis.z * (high * 0.5 / tan(deg_to_rad(4.5)))
	eye.far = 400.0
	eye.current = true


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(n: String) -> void:
	await _wait(0.3)
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + n + ".png"))
