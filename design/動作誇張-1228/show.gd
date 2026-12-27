extends "res://design/裝備系統樣張-1228/look.gd"
## 錄動作誇張的對照。--near：三個版本並排、鏡頭拉近、一段一段播。--game：真的主角、真的鏡頭，三個版本輪流做一樣的事。
## 用法看 做法/run.sh（錄影 → 做法/compose.py 拼成交件的影片與圖）。每一段從第幾格開始寫在 .autotest/motion/<near|game>.json。

const HOME := "res://design/動作誇張-1228/"
const SAVE := "res://.autotest/motion/"
const VERSIONS := ["現在", "大一點", "很誇張"]
## 每一段：標題、[[動作, 播到第幾秒（0 = 播完）], …]、正常速度播幾次、慢速幾倍（0 = 不播慢的）
const PLAN := [
	["待機", [["idle", 2.0]], 1.3, 0.0], ["跑步", [["run", 0.0]], 2.0, 0.4], ["起跳準備|空中|砸地", [["leap_start", 0.0], ["leap_air", 0.36], ["leap_slam", 0.0]], 2.0, 0.36],
	["橫斬", [["attack_1", 0.0]], 2.0, 0.4], ["反手斬", [["attack_2", 0.0]], 2.0, 0.4], ["直劈", [["attack_3", 0.0]], 2.0, 0.42],
	["被打", [["hit", 0.0]], 2.0, 0.33], ["倒下", [["death", 0.0]], 1.0, 0.6], ["勝利", [["victory", 0.0]], 1.4, 0.0],
]
const GAP := 4.3
const HIGH := 4.84
const YAW := 25.0
## 跑步動作 1 倍速時地面每秒跑幾公尺（跟遊戲裡一樣，腳滑不滑看得出來）。
const RUN_SPEED := 5.12

var cast: Array[Node3D] = []
var players: Array[AnimationPlayer] = []
var shades: Array[MeshInstance3D] = []
var notes: Array[Dictionary] = []
var shot := 0


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE + "near"))
	await _open()
	if "--near" in OS.get_cmdline_user_args():
		await _near()
		_write("near")
	else:
		await _game()
		_write("game")
	get_tree().quit()


## 換上某個版本的動作。「現在」就是正式模型自己的。
func _library(version: String, like: AnimationPlayer) -> AnimationLibrary:
	var made := AnimationLibrary.new()
	var from := like
	var scene: Node
	if version != "現在":
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var error := document.append_from_file(ProjectSettings.globalize_path(HOME + "hero_v2_%s.glb" % version), state)
		assert(error == OK, "讀不到 " + version)
		scene = document.generate_scene(state, 30.0)
		from = scene.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in like.get_animation_list():
		var one := from.get_animation(clip).duplicate() as Animation
		if made.get_animation_list().is_empty():
			print("[show] %s 軌：%s（正式的是 %s）" % [version, one.track_get_path(0), like.get_animation(clip).track_get_path(0)])
		if absf(one.length - like.get_animation(clip).length) > 0.001:
			push_error("%s 的 %s 長度不一樣" % [version, clip])
		one.loop_mode = Animation.LOOP_LINEAR if clip in ["idle", "run", "leap_air", "victory"] else Animation.LOOP_NONE
		made.add_animation(clip, one)
	if scene != null:
		scene.free()
	return made


func _near() -> void:
	for c in gm.characters:
		c.visible = false
	var paint := GladiatorVisual.team_material(TeamPalette.player_color())
	FoeLook.paint_new_body(paint)
	for version: String in VERSIONS:
		var one := FoeLook.model(FoeLook.HERO_V2).instantiate() as Node3D
		gm.add_child(one)
		for mesh: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = paint
			mesh.layers = FighterLight.LAYER
		var player := one.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var library := _library(version, player)
		player.remove_animation_library(&"")
		player.add_animation_library(&"", library)
		var shade := DropShadow.create(0.6, 0.66)
		gm.add_child(shade)
		cast.append(one)
		players.append(player)
		shades.append(shade)
	# 第一格骨架還沒擺好，先空轉幾格再開始存。
	for player in players:
		player.play(&"idle")
		player.seek(0.0, true)
	_look(Vector3(0, 1.45, 1.0), HIGH)
	for i in 5:
		await DrawnFrame.wait(get_tree())
	for part: Array in PLAN:
		var names: PackedStringArray = part[0].split("|")
		var slow: float = part[3]
		var takes: Array[float] = []
		for i in ceili(part[2]):
			takes.append(1.0)
		if slow > 0.0:
			takes.append(slow)
		var walked := 0.0
		for take in takes.size():
			var speed := takes[take]
			var share := 1.0
			if speed == 1.0 and part[2] != floorf(part[2]) and take == ceili(part[2]) - 1:
				share = part[2] - floorf(part[2])
			for i in part[1].size():
				var clip: String = part[1][i][0]
				var long: float = part[1][i][1] if part[1][i][1] > 0.0 else players[0].get_animation(clip).length
				var title := names[i] if names.size() > 1 else names[0]
				notes.append({"frame": shot, "clip": clip, "title": title, "speed": speed, "long": long})
				# 一格一格擺，起點固定，三個版本永遠在同一刻。
				for k in roundi(long * share / speed * 30.0):
					var at := k / 30.0 * speed
					var up := 0.0
					if clip == "leap_air":
						up = 0.95 * sin(PI * 0.5 * minf(at / 0.2, 1.0))
					elif clip == "leap_slam":
						up = 0.95 * (1.0 - pow(minf(at / GladiatorVisual.SLAM_CONTACT, 1.0), 2.0))
					var forward := Vector3(sin(deg_to_rad(YAW)), 0, cos(deg_to_rad(YAW)))
					var spot := Vector3(0, 0, 1.0)
					if clip == "run":
						spot = Vector3(-3, 0, -6.5) + forward * (walked + at * RUN_SPEED)
					for v in 3:
						if k == 0:
							players[v].play(clip, 0.0 if clip in ["idle", "run", "leap_start", "death", "victory"] else 0.05)
							players[v].seek(0.0, true)
						else:
							players[v].advance(speed / 30.0)
						cast[v].position = spot + Vector3((v - 1) * GAP, up, 0)
						cast[v].rotation_degrees.y = YAW
						shades[v].position = Vector3(cast[v].position.x, 0.0, spot.z)
						DropShadow.place(shades[v], 0.6 - up * 0.15, 0.66 - up * 0.15)
					_look(spot + Vector3(0, 1.45, 0), HIGH)
					await DrawnFrame.wait(get_tree())
					get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(SAVE + "near/%04d.jpg" % shot), 0.95)
					shot += 1
				if clip == "run":
					walked += long * share * RUN_SPEED


func _game() -> void:
	var me := gm.player
	me.visible = true
	me.set_process(true)
	# 別人都收起來，不然會被砍到、擋到，三個版本就不一樣了。
	for c in gm.characters.slice(1):
		c.visible = false
		c.process_mode = Node.PROCESS_MODE_DISABLED
		c.global_position = Vector3(0, -30, 0)
	var look := me.find_children("*", "GladiatorVisual", true, false)[0] as GladiatorVisual
	var real := look._player.get_animation_library(&"")
	for version: String in VERSIONS:
		look._player.remove_animation_library(&"")
		look._player.add_animation_library(&"", real)
		var library := _library(version, look._player)
		look._player.remove_animation_library(&"")
		look._player.add_animation_library(&"", library)
		look._run_clip = look._player.get_animation(&"run")
		look._leg_bones.clear()
		look._leg_tracks.clear()
		for bone in GladiatorVisual.LEG_BONES:
			var track := look._run_clip.find_track(NodePath("%s:%s" % [GladiatorVisual.SKELETON_PATH, bone]), Animation.TYPE_ROTATION_3D)
			if track >= 0:
				look._leg_bones.append(look._skeleton.find_bone(bone))
				look._leg_tracks.append(track)
		look.stage_scale = 0.0
		me.velocity = Vector3.ZERO
		me.stand_at(Vector3(-3.0, 0, -2.6), Vector3(4, 0, 0))
		look._player.play(&"idle")
		gm.camera_rig.snap_to_target()
		await _frames(30)
		_note(version, "跑步")
		for way: Vector2 in [Vector2(0.96, 0.28), Vector2(-0.8, 0.6), Vector2(0.3, -0.95)]:
			me.move_input = way
			await _frames(20)
		me.move_input = Vector2.ZERO
		await _frames(8)
		_note(version, "跳斬")
		me.slash.release_toward(me.global_position + Vector3(-1.6, 0, 2.4))
		await _frames(42)
		me.slash.release_toward(me.global_position + Vector3(3.6, 0, 1.8))
		await _frames(44)
		print("[show] 被打前 ", me.global_position)
		_note(version, "被打")
		me.invuln_left = 0.0
		me.receive_hit(gm.characters[1], 5, Vector3(-0.75, 0, -0.65))
		await _frames(50)
		print("[show] 勝利前 ", me.global_position, " 狀態 ", me.state)
		_note(version, "勝利")
		me.facing = Vector3(0.35, 0, 0.94)
		look.stage_face = &"happy"
		look.stage_scale = 1.0
		await _frames(75)
		_note(version, "")


func _note(version: String, title: String) -> void:
	notes.append({"frame": Engine.get_process_frames(), "version": version, "title": title})


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _write(name_: String) -> void:
	notes.append({"frame": shot if name_ == "near" else Engine.get_process_frames(), "title": "完"})
	FileAccess.open(SAVE + name_ + ".json", FileAccess.WRITE).store_string(JSON.stringify(notes))
