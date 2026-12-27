extends "res://design/裝備系統樣張-1228/look.gd"
## 體型樣張的截圖，存到 .autotest/final/shot/，做法/compose.py 再拼成交件圖。
## sh .autotest/onelife-rules/g.sh bodies 90 "res://design/體型定案-1228/FinalShot.tscn" --audio-driver Dummy --resolution 1280x720 -- --autotest-gear --only=near,face,game,move,slam,check,dump,measure,film

const Shape := preload("res://design/體型定案-1228/final_puppet.gd")
const Head := preload("res://design/頭部樣張-1228/head_puppet.gd")
const DIR := "res://.autotest/final/shot/"
var NEW: Array = ["大塊頭", "瘦猴", "瘋牛"]
const OLD := ["主角", "新兵", "盾兵", "矛兵", "炸彈兵"]
## 其他人在遊戲裡的大小（foe_look.gd 的 size）。
const BIG := {"主角": 1.0, "新兵": 1.0, "盾兵": 0.95, "矛兵": 0.97, "炸彈兵": 0.92}
const SPOT := Vector3(3.0, 0, 5.6)
const CHECK := [[&"idle", 0.3], [&"run", 0.0], [&"run", 0.17], [&"run", 0.33], [&"run", 0.5], [&"leap_start", 0.12], [&"leap_air", 0.05], [&"leap_air", 0.3], [&"leap_slam", 0.05], [&"leap_slam", 0.1], [&"leap_slam", 0.25], [&"leap_slam", 0.42], [&"leap_slam", 0.5], [&"attack_1", 0.2], [&"attack_2", 0.25], [&"attack_3", 0.35], [&"hit", 0.12], [&"death", 0.5], [&"death", 1.15], [&"victory", 0.4], [&"victory", 1.2]]
const CHARGE := [[&"bull_ready", 0.6], [&"bull_charge", 0.1], [&"bull_charge", 0.3], [&"bull_crash", 0.3]]
var cast := {}
var notes := {}
var meshes := {}
var soft := {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "film"))
	var only := "check"
	var yaw := 25.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		if arg.begins_with("--cast="):
			NEW = Array(arg.trim_prefix("--cast=").split(","))
		if arg.begins_with("--motion="):
			Shape.motion = arg.trim_prefix("--motion=")
		if arg.begins_with("--yaw="):
			yaw = float(arg.trim_prefix("--yaw="))
	await _open()
	for who: String in NEW:
		var one := Shape.new()
		gm.add_child(one)
		one._meshes = meshes
		one.wear(who)
		cast[who] = one
	if "game" in only or "near" in only or "face" in only:
		var their_meshes := {}
		for who: String in OLD:
			if who != "主角" and not "game" in only:
				continue
			var one := Head.new()
			gm.add_child(one)
			one._meshes = their_meshes
			one._soft = soft
			one.wear(who)
			one.scale = Vector3.ONE * float(BIG[who])
			cast[who] = one
	if "near" in only:
		for part in 2:
			await _group(["主角"] + NEW, 2.95, 180.0 * part, &"idle", 0.3, 7.1, "near_%d" % part, 1.1, -2.1)
	if "face" in only:
		for who: String in ["主角"] + NEW:
			await _face(who, 14.0, "face_%s" % who)
	var tag: String = Shape.motion
	if "measure" in only:
		_measure()
	if "check" in only:
		for clip: Array in CHECK:
			await _group(NEW, 3.3, yaw, clip[0], clip[1], 6.0, "check_%s_%s_%03d" % [tag, clip[0], roundi(clip[1] * 100)])
		for clip: Array in (CHARGE if "瘋牛" in NEW else []):
			await _group(["瘋牛"], 3.3, yaw, clip[0], clip[1], 6.0, "check_%s_%s_%03d" % [tag, clip[0], roundi(clip[1] * 100)])
	if "dump" in only:
		_dump()
	if "move" in only:
		var picks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://design/體型定案-1228/做法/動作挑格.json"))
		for who: String in NEW:
			await _cells(who, picks[who], tag)
	if "slam" in only:
		for who: String in NEW:
			for turned: float in [28.0, 0.0, 90.0, -90.0, 180.0]:
				for at: float in [0.0667, 0.1, 0.1667, 0.25, 0.3333, 0.42]:
					await _group([who], 0.0, turned, &"leap_slam", at, 4.6 if who == "瘦猴" else 7.4, "slam_%s_%d_%03d" % [who, turned, roundi(at * 100)], 0.6)
	if "game" in only:
		await _game()
	if "film" in only:
		await _film()
	FileAccess.open(DIR + "notes_%s.json" % only.replace(",", "_"), FileAccess.WRITE).store_string(JSON.stringify(notes))
	for one: Node3D in cast.values():
		one.queue_free()
	cast.clear()
	await _wait(0.2)
	get_tree().quit()


func _group(names: Array, gap: float, yaw: float, clip: StringName, at: float, high: float, file: String, up := 1.1, aside := 0.0) -> void:
	for one: Node3D in cast.values():
		one.visible = false
	var spot := SPOT + Vector3(aside, 0, 0)
	for i in names.size():
		var one: Node3D = cast[names[i]]
		one.visible = true
		one.position = spot + Vector3((i - (names.size() - 1) * 0.5) * gap, 0, 0)
		one.call(&"pose", clip, at)
		one.rotation_degrees.y = yaw
	_look(spot + Vector3(-0.36 * aside, up, 0), high)
	await _snap(file)
	_note(file, names)


## 動作圖的格子：人加武器放正中間，同一隻每格一樣大，最寬的那格也裝得下。
func _cells(who: String, rows: Array, tag: String) -> void:
	for one: Node3D in cast.values():
		one.visible = false
	var me: Node3D = cast[who]
	me.visible = true
	me.position = SPOT
	var high := 0.0
	for step in 2:
		for row: Array in rows:
			me.rotation_degrees.y = row[2]
			me.call(&"pose", StringName(row[0]), row[1])
			var box := _box(me)
			if step == 0:
				high = maxf(high, maxf(box.y - box.x, box.w - box.z) * 1.12)
				continue
			var turn: Basis = gm.camera_rig.global_basis
			_look(turn.x * (box.x + box.y) * 0.5 + turn.y * (box.z + box.w) * 0.5 + turn.z * turn.z.dot(SPOT), high)
			await _snap("move_%s_%s_%s_%d" % [tag, who, row[0], row[2]])


## 每段動作抽 12 格：腳底離地（公尺）、手臂離肚子的倍數。
func _measure() -> void:
	for who: String in NEW:
		var me: Node3D = cast[who]
		var clips := ["idle", "run", "leap_start", "leap_air", "leap_slam", "hit", "death", "victory"] + (["bull_ready", "bull_charge", "bull_crash"] if who == "瘋牛" else [])
		for clip: String in clips:
			var full := StringName("bull/" + clip) if clip.begins_with("bull_") else StringName(clip)
			var long: float = me.player.get_animation(full).length
			var low := 9.0
			var high := -9.0
			var other := -9.0
			var close := 9.0
			var sink := 9.0
			for k in 12:
				me.pose(StringName(clip), long * k / 11.99)
				var feet: Vector2 = me.soles()
				low = minf(low, minf(feet.x, feet.y))
				high = maxf(high, minf(feet.x, feet.y))
				other = maxf(other, maxf(feet.x, feet.y))
				close = minf(close, me.margin)
				for side: String in me._weapon:
					sink = minf(sink, me.weapon_low(side))
			if clip == "leap_slam":
				_measure_slam(who)
			print("[measure] %s %s 支撐腳 %.2f～%.2f 另一腳最高 %.2f 手臂離肚子 %.2f 武器最低 %.2f" % [who, clip, low, high, other, close, sink])


## 落地斬砸到地上那段（0.10～0.42 秒），每 1/60 秒量一次：武器頭在身體前面、旁邊幾公尺，最低點離地幾公尺。
func _measure_slam(who: String) -> void:
	var me: Node3D = cast[who]
	for side: String in me._weapon:
		var low := Vector2(9, -9)
		var front := Vector2(9, -9)
		var beside := Vector2(9, -9)
		for k in 21:
			me.pose(&"leap_slam", lerpf(0.1, 0.42, k / 20.0))
			var points: PackedVector3Array = me.weapon_points(side)
			var piece := (me._weapon[side] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var middle := Vector3.ZERO
			var count := 0
			for i in points.size():
				if piece[i].y > 0.22:
					middle += points[i]
					count += 1
			middle = middle / count - me.TURN * (me._pose_of("Hips") as Transform3D).origin * me.SIZE * me.scale.x
			var sink: float = me.weapon_low(side)
			low = Vector2(minf(low.x, sink), maxf(low.y, sink))
			front = Vector2(minf(front.x, middle.z), maxf(front.y, middle.z))
			beside = Vector2(minf(beside.x, middle.x), maxf(beside.y, middle.x))
		print("[measure] %s 落地斬 0.10～0.42 秒 %s 武器頭在前面 %.2f～%.2f 偏左 %.2f～%.2f 最低點離地 %.3f～%.3f" % [who, "右手" if side == "Right" else "左手", front.x, front.y, beside.x, beside.y, low.x, low.y])


## 每段動作的骨頭位置倒出來，做法/look.py 不開 Godot 就能看權重好不好。
func _dump() -> void:
	var all := {}
	for who: String in NEW:
		var me: Node3D = cast[who]
		for clip: Array in CHECK + (CHARGE if who == "瘋牛" else []):
			me.pose(clip[0], clip[1])
			var row := {}
			for bone: String in me._names:
				var i: int = me._names[bone]
				var t := Transform3D(me.TURN, Vector3.ZERO)
				var m: Transform3D = t * me.body.get_bone_global_pose(i) * me.body.get_bone_global_rest(i).affine_inverse() * t.affine_inverse()
				row[bone] = [m.basis.x.x, m.basis.y.x, m.basis.z.x, m.origin.x, m.basis.x.y, m.basis.y.y, m.basis.z.y, m.origin.y + me._seat, m.basis.x.z, m.basis.y.z, m.basis.z.z, m.origin.z]
			all["%s %s %.2f" % [who, clip[0], clip[1]]] = row
	FileAccess.open(DIR + "poses_%s.json" % Shape.motion, FileAccess.WRITE).store_string(JSON.stringify(all))


func _face(who: String, yaw: float, file: String) -> void:
	for one: Node3D in cast.values():
		one.visible = false
	var me: Node3D = cast[who]
	me.visible = true
	me.position = SPOT
	me.call(&"pose", &"idle", 0.0)      # 0.3 秒時頭仰得比較高，近看會變成看鼻孔
	var face: Vector3 = (me.TURN as Basis) * (me.body.get_bone_global_pose(me._names["Head"]).basis * (me._rest("Head") as Transform3D).basis.inverse()) * Vector3.RIGHT
	me.rotation_degrees.y = yaw - rad_to_deg(atan2(face.x, face.z))
	var head: Vector3 = me.body.global_transform * me.body.get_bone_global_pose(me._names["Head"]).origin
	var high := 1.5 * me.scale.x
	_look(head, high)
	eye.rotation_degrees.x = -14.0
	eye.position = head + Vector3(0, 0.12, 0) + eye.basis.z * (high * 0.5 / tan(deg_to_rad(4.5)))
	await _snap(file)


func _snap(n: String) -> void:
	await DrawnFrame.wait(get_tree())
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + n + ".png"))


func _note(file: String, names: Array) -> void:
	var camera := get_viewport().get_camera_3d()
	var size := get_viewport().get_visible_rect().size
	var spots := {}
	for who: String in names:
		var foot := camera.unproject_position((cast[who] as Node3D).global_position)
		spots[who] = [foot.x / size.x, foot.y / size.y]
	notes[file] = spots


func _game() -> void:
	var spots := {"大塊頭": Vector3(-4.3, 0, 1.2), "瘋牛": Vector3(0.0, 0, 0.9), "瘦猴": Vector3(4.0, 0, 1.4), "主角": Vector3(-5.4, 0, 4.6), "新兵": Vector3(-2.7, 0, 4.6), "盾兵": Vector3(0.0, 0, 4.6), "矛兵": Vector3(2.7, 0, 4.6), "炸彈兵": Vector3(5.4, 0, 4.6)}
	for one: Node3D in cast.values():
		one.visible = false
	for who: String in spots:
		var one: Node3D = cast[who]
		one.visible = true
		one.position = spots[who]
		one.call(&"pose", &"idle", 0.3)
		one.rotation_degrees.y = 0.0
	if eye != null:
		eye.current = false
	gm.camera_rig.snap_to_target()
	for camera: Camera3D in gm.camera_rig.find_children("*", "Camera3D", true, false):
		camera.current = true
	await _wait(0.2)
	await _snap("game_%d" % get_window().size.x)
	_note("game", spots.keys())


## 影片：一隻一段，只有定案動作。每行 [動作, 演幾秒（動作自己的時間）, 速度]；落地斬第二次用 0.3 倍慢動作。
const FILM := {
	"大塊頭": [["idle", 0.3, 1.0], ["run", 0.667, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 0.3], ["hit", 0.333, 1.0], ["death", 1.1, 1.0], ["victory", 0.8, 1.0]],
	"瘦猴": [["idle", 0.3, 1.0], ["run", 0.667, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 0.3], ["hit", 0.333, 1.0], ["death", 1.1, 1.0], ["victory", 0.8, 1.0]],
	"瘋牛": [["idle", 0.3, 1.0], ["bull_ready", 0.7, 1.0], ["bull_charge", 0.8, 1.0], ["bull_crash", 0.6, 1.0], ["run", 0.667, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 1.0], ["leap_start", 0.2, 1.0], ["leap_air", 0.367, 1.0], ["leap_slam", 0.6, 0.3], ["hit", 0.333, 1.0], ["death", 1.1, 1.0], ["victory", 0.8, 1.0]],
}
const FILM_YAW := 28.0


func _film() -> void:
	for one: Node3D in cast.values():
		one.visible = false
	for who: String in NEW:
		var me: Node3D = cast[who]
		me.visible = true
		var steps := []
		for part: Array in FILM[who]:
			var clip := StringName(part[0])
			var full := StringName("bull/" + part[0]) if String(part[0]).begins_with("bull_") else clip
			var long: float = me.player.get_animation(full).length
			for k in roundi(part[1] / part[2] * 30.0):
				var t: float = k / 30.0 * part[2]
				var up := 0.0
				if clip == &"leap_air":
					up = 0.75 * sin(PI * 0.5 * minf(t / 0.2, 1.0))
				elif clip == &"leap_slam":
					up = 0.75 * maxf(1.0 - pow(t / GladiatorVisual.SLAM_CONTACT, 2.0), 0.0)
				steps.append([clip, fmod(t, long) if clip in [&"run", &"idle", &"bull_charge", &"victory"] else minf(t, long), up, part[2]])
		var boxes := []
		for step: Array in steps:
			_act(me, step)
			boxes.append(_box(me))
		var least := 3.0 if who == "瘦猴" else 4.9
		var first := ["大塊頭", "瘦猴", "瘋牛"].find(who) * 1000
		var rows := []
		for i in steps.size():
			_act(me, steps[i])
			var view := _frame_around(boxes, i, least)
			var turn: Basis = gm.camera_rig.global_basis
			_look(turn.x * view.x + turn.y * view.y + turn.z * turn.z.dot(SPOT), view.z)
			for wait in 3 if i == 0 else 1:
				await DrawnFrame.wait(get_tree())
			get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(DIR + "film/%04d.jpg" % (first + i)), 0.95)
			rows.append([String(steps[i][0]), steps[i][3]])
		FileAccess.open(DIR + "film_%s.json" % who, FileAccess.WRITE).store_string(JSON.stringify(rows))
		me.visible = false


func _act(me: Node3D, step: Array) -> void:
	me.position = SPOT + Vector3(0, step[2], 0)
	me.rotation_degrees.y = FILM_YAW
	me.call(&"pose", step[0], step[1])


## 人加武器在鏡頭平面上佔的框（公尺）：左、右、下、上。
func _box(me: Node3D) -> Vector4:
	var turn: Basis = gm.camera_rig.global_basis
	var points := PackedVector3Array()
	for side: String in me._weapon:
		var piece := me._weapon[side] as MeshInstance3D
		var hold: Transform3D = me.body.global_transform * me._pose_of(side + "Hand") * piece.transform
		points.append_array(hold * (piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	var box := Vector4(99, -99, 99, -99)
	for v in points:
		box = Vector4(minf(box.x, v.dot(turn.x)), maxf(box.y, v.dot(turn.x)), minf(box.z, v.dot(turn.y)), maxf(box.w, v.dot(turn.y)))
	# 骨頭外面還有肉、頭盔、牛角，多留一點。
	var fat := 0.42 * float(me.scale.x)
	for bone: String in ["Head", "HeadTop_End", "LeftHand", "RightHand", "LeftToeBase", "RightToeBase", "Hips"]:
		var v: Vector3 = me.body.global_transform * me.body.get_bone_global_pose(me._names[bone]).origin
		box = Vector4(minf(box.x, v.dot(turn.x) - fat), maxf(box.y, v.dot(turn.x) + fat), minf(box.z, v.dot(turn.y) - fat), maxf(box.w, v.dot(turn.y) + fat))
	return box


## 鏡頭跟著框慢慢移：前後三分之一秒的框都要裝得下，再抹平。回傳中心 x、y 與畫面高。
func _frame_around(boxes: Array, i: int, least: float) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for j in range(i - 9, i + 10):
		var all := Vector4(99, -99, 99, -99)
		for k in range(j - 9, j + 10):
			var b: Vector4 = boxes[clampi(k, 0, boxes.size() - 1)]
			all = Vector4(minf(all.x, b.x), maxf(all.y, b.y), minf(all.z, b.z), maxf(all.w, b.w))
		sum += Vector3((all.x + all.y) * 0.5, (all.z + all.w) * 0.5, maxf(maxf(all.w - all.z, (all.y - all.x) / 1.2) * 1.1, least))
		count += 1
	return sum / count
