extends "res://design/裝備系統樣張-1228/look.gd"
## 換裝樣張的截圖：近看正面背面、遊戲鏡頭、動作、混搭。圖先存到 .autotest/gear/shot/，做法/compose.py 再拼成交件的圖。
## sh .autotest/onelife-rules/g.sh gear 280 "res://design/裝備系統樣張-1228/GearShot.tscn" --resolution 1280x720 -- --autotest-gear [--only=near,game,move,mix,check,film]

const Gear := preload("res://design/裝備系統樣張-1228/gear_puppet.gd")
const DIR := "res://.autotest/gear/shot/"
const ROW := ["素體", "主角", "新兵", "盾兵", "矛兵", "炸彈兵"]
const MIX := ["百夫長", "城門衛兵", "爆破手"]
const SPOT := Vector3(3.0, 0, 5.6)
const FILM := [[&"idle", 1.4], [&"run", 1.8], [&"leap_start", 0.2], [&"leap_air", 0.4], [&"leap_slam", 0.7], [&"idle", 0.3], [&"attack_1", 0.55], [&"attack_2", 0.55], [&"attack_3", 0.8], [&"victory", 2.0]]
var cast := {}
var notes := {}
var meshes := {}
var soft := {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var only := "near,move,mix"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	await _open()
	for who: String in ROW + MIX:
		var one := Gear.new()
		gm.add_child(one)
		# 大家共用同一份讀好的網格。
		one._meshes = meshes
		one._soft = soft
		one.wear(who)
		cast[who] = one
	var old := Puppet.new()
	gm.add_child(old)
	old.set_up("")
	cast["現在的主角"] = old
	if "near" in only:
		for part in 2:
			for back in 2:
				await _group(ROW.slice(part * 3, part * 3 + 3), 2.1, 180.0 * back, &"idle", 0.3, 4.0, "near_%d%d" % [part, back])
	if "mix" in only:
		await _group(MIX, 2.1, 0.0, &"idle", 0.3, 4.0, "mix")
		await _group(MIX, 2.1, 180.0, &"idle", 0.3, 4.0, "mix_back")
	if "move" in only:
		for who: String in ROW.slice(1):
			for clip: Array in [[&"run", 0.15], [&"leap_air", 0.2], [&"leap_slam", 0.25]]:
				await _group([who], 0.0, 28.0, clip[0], clip[1], 5.6, "move_%s_%s" % [who, clip[0]])
	if "game" in only:
		await _game()
	if "check" in only:
		for clip: Array in [[&"attack_1", 0.12], [&"attack_1", 0.3], [&"attack_2", 0.12], [&"attack_2", 0.3], [&"attack_3", 0.2], [&"attack_3", 0.45], [&"victory", 0.4], [&"victory", 1.2]]:
			await _group(ROW.slice(1), 2.5, 20.0, clip[0], clip[1], 7.2, "check_%s_%d" % [clip[0], int(clip[1] * 100)])
	if "film" in only:
		await _film()
	# 分兩次拍（原尺寸、放大），標字的位置要留著上一次的。
	if FileAccess.file_exists(DIR + "notes.json"):
		notes.merge(JSON.parse_string(FileAccess.get_file_as_string(DIR + "notes.json")))
	FileAccess.open(DIR + "notes.json", FileAccess.WRITE).store_string(JSON.stringify(notes))
	for one: Node3D in cast.values():
		one.queue_free()
	cast.clear()
	await _wait(0.2)
	get_tree().quit()


func _group(names: Array, gap: float, yaw: float, clip: StringName, at: float, high: float, file: String) -> void:
	for one: Node3D in cast.values():
		one.visible = false
	for i in names.size():
		var one: Node3D = cast[names[i]]
		one.visible = true
		one.position = SPOT + Vector3((i - (names.size() - 1) * 0.5) * gap, 0, 0)
		one.call(&"pose", clip, at)
		one.rotation_degrees.y = yaw
	_look(SPOT + Vector3(0, 1.32, 0), high)
	await _shot("../gear/shot/" + file)
	_note(file, names)


func _note(file: String, names: Array) -> void:
	var camera := get_viewport().get_camera_3d()
	var spots := {}
	for who: String in names:
		var foot := camera.unproject_position((cast[who] as Node3D).global_position)
		spots[who] = [foot.x, foot.y]
	notes[file] = {"spots": spots, "size": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]}


func _game() -> void:
	var names := ["現在的主角"] + ROW
	for one: Node3D in cast.values():
		one.visible = false
	for i in names.size():
		var one: Node3D = cast[names[i]]
		one.visible = true
		one.position = Vector3((i - 3) * 2.3, 0, 3.4)
		one.call(&"pose", &"idle", 0.3)
		one.rotation_degrees.y = 0.0
	if eye != null:
		eye.current = false
	gm.camera_rig.snap_to_target()
	for camera: Camera3D in gm.camera_rig.find_children("*", "Camera3D", true, false):
		camera.current = true
	await _shot("../gear/shot/game")
	_note("game", names)


## 動作影片：現在的主角跟五套排一排，一格一格存，做法/run.sh 用 ffmpeg 接起來。
func _film() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "film"))
	var names := ["現在的主角"] + ROW.slice(1)
	var player: AnimationPlayer = cast[names[0]].player
	var frame := 0
	for one: Node3D in cast.values():
		one.visible = false
	_look(Vector3(0, 1.5, 4.6), 8.0)
	for part: Array in FILM:
		var long := player.get_animation(part[0]).length
		for k in roundi(part[1] * 30.0):
			var at := fmod(k / 30.0, long) if part[0] in [&"run", &"idle"] else minf(k / 30.0, long)
			for i in names.size():
				var one: Node3D = cast[names[i]]
				one.visible = true
				one.position = Vector3((i - 2.5) * 2.3, 0, 4.6)
				one.call(&"pose", part[0], at)
				one.rotation_degrees.y = 15.0
			await DrawnFrame.wait(get_tree())
			get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + "film/%04d.png" % frame))
			frame += 1
