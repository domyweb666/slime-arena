extends "res://design/裝備系統樣張-1228/look.gd"
## 五顆頭的截圖，存到 .autotest/heads/shot/，做法/compose.py 再拼成交件圖。
## sh .autotest/onelife-rules/g.sh heads 200 "res://design/頭部樣張-1228/HeadShot.tscn" --resolution 1920x1080 -- --autotest-gear [--only=near,helm,check,game]

const Head := preload("res://design/頭部樣張-1228/head_puppet.gd")
const DIR := "res://.autotest/heads/shot/"
const ROW := ["主角", "新兵", "盾兵", "矛兵", "炸彈兵"]
const SPOT := Vector3(3.0, 0, 5.6)
var cast := {}
var meshes := {}
var soft := {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var only := "near,helm,check,game"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	await _open()
	for who: String in ROW:
		var one := Head.new()
		gm.add_child(one)
		one._meshes = meshes
		one._soft = soft
		one.wear(who)
		cast[who] = one
	for who: String in ROW:
		if "near" in only:
			await _one(who, 0, 0.0, 1.62, 1.5, "near_%s_f" % who)
			await _one(who, 0, 38.0, 1.62, 1.5, "near_%s_q" % who)
		if "helm" in only:
			await _one(who, 1, 0.0, 2.08, 2.25, "helm_%s_f" % who)
			await _one(who, 1, 38.0, 2.08, 2.25, "helm_%s_q" % who)
		if "check" in only:
			await _one(who, 0, 90.0, 1.62, 1.5, "check_%s_s" % who)
			await _one(who, 0, 180.0, 1.62, 1.5, "check_%s_b" % who)
			await _one(who, 1, 100.0, 2.08, 2.25, "check_%s_hs" % who)
			await _one(who, 1, 180.0, 2.08, 2.25, "check_%s_hb" % who)
	if "game" in only:
		await _game()
	for one: Node3D in cast.values():
		one.queue_free()
	cast.clear()
	await _wait(0.2)
	get_tree().quit()


func _one(who: String, level: int, yaw: float, up: float, high: float, file: String) -> void:
	for one: Node3D in cast.values():
		one.visible = false
	var me: Node3D = cast[who]
	me.visible = true
	me.call(&"undress", level)
	me.position = SPOT
	me.call(&"pose", &"idle", 0.3)
	# 站姿的頭本來就歪一邊，轉到臉正對鏡頭再加要看的角度。
	var face: Vector3 = (me.TURN as Basis) * (me.body.get_bone_global_pose(me._names["Head"]).basis * (me._rest("Head") as Transform3D).basis.inverse()) * Vector3.RIGHT
	me.rotation_degrees.y = yaw - rad_to_deg(atan2(face.x, face.z))
	var head: Vector3 = me.to_global((me.TURN as Basis) * me.body.get_bone_global_pose(me._names["Head"]).origin * me.SIZE)
	_look(Vector3(head.x, up, head.z), high)
	eye.rotation_degrees.x = -14.0
	eye.position = Vector3(head.x, up, head.z) + eye.basis.z * (high * 0.5 / tan(deg_to_rad(4.5)))
	await _shot("../heads/shot/" + file)


func _game() -> void:
	for i in ROW.size():
		var one: Node3D = cast[ROW[i]]
		one.visible = true
		one.call(&"undress", 2)
		one.position = Vector3((i - 2) * 2.6, 0, 3.4)
		one.call(&"pose", &"idle", 0.3)
		one.rotation_degrees.y = 0.0
	if eye != null:
		eye.current = false
	gm.camera_rig.snap_to_target()
	var camera: Camera3D
	for each: Camera3D in gm.camera_rig.find_children("*", "Camera3D", true, false):
		each.current = true
		camera = each
	var wide := int(get_viewport().get_visible_rect().size.x)
	var real := get_window().size.x
	await _shot("../heads/shot/game_%d" % real)
	var spots := {}
	for who: String in ROW:
		var foot := camera.unproject_position((cast[who] as Node3D).global_position) / float(wide)
		spots[who] = [foot.x, foot.y]
	FileAccess.open(DIR + "notes.json", FileAccess.WRITE).store_string(JSON.stringify(spots))
