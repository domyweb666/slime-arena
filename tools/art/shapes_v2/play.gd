extends Node
## 真的開一場「打進羅馬」，擺大塊頭、瘦猴（尖刺牆那站）或瘋牛（瘋牛那站）做跳斬、連跳、衝撞、被打死，連拍存在 .autotest/shapes_v2/play/。用測試存檔，不會動到真的進度。
## sh .autotest/onelife-rules/g.sh play 120 "res://tools/art/shapes_v2/Play.tscn" --audio-driver Dummy --resolution 1280x720 --fixed-fps 30 -- --autotest-run --station=spikes（或瘋牛那站的 id）

const DIR := "res://.autotest/shapes_v2/play/"
const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
var gm: GameManager
var me: SlimeCharacter


func _ready() -> void:
	if not "--autotest-run" in OS.get_cmdline_user_args():
		push_error("要加 --autotest-run，不然會寫到真的存檔")
		get_tree().quit(2)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var station := &"spikes"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--station="):
			station = StringName(arg.trim_prefix("--station="))
	RunProgress.forget()
	var run := RunProgress.current()
	run.station = station
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(RunData.station(station))
	seed(3)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	while not (get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready()):
		await get_tree().process_frame
	gm = get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	me = gm.player
	for one in gm.characters:
		for child in one.get_children():
			if child is PlayerController or child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(4.0)
	me.stand_at(Vector3(0, 0, -2.5), Vector3(0, 0, 4))
	var spare := 0
	for one in gm.characters.slice(1):
		var id: StringName = one.kind.id if one.kind != null else &""
		if not id in [&"big", &"monkey", &"bull"]:
			one.stand_at(Vector3(-9 + spare * 18, 0, -5), Vector3.ZERO)
			spare += 1
	for one in gm.characters.slice(1):
		var id: StringName = one.kind.id if one.kind != null else &""
		if id in [&"big", &"monkey", &"bull"]:
			await _act(one, id)
	get_tree().quit()


func _act(one: SlimeCharacter, id: StringName) -> void:
	var size := one.visual._model.global_transform.basis.y.length()
	print("[play] %s 模型放大 %.3f 一般體型 %.2f" % [id, size, one.body_scale()])
	one.stand_at(Vector3(3, 0, 0), Vector3(3, 0, 5))
	await _wait(0.5)
	await _film(one, "%s_1站" % id, 1, 1)
	var skeleton := one.visual._skeleton as Skeleton3D
	var top := -9.0
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if not mesh.name in [&"Sword", &"Sword_L", &"Snort"]:
			for v in mesh.bake_mesh_from_current_skeleton_pose().get_faces():
				top = maxf(top, (skeleton.global_transform * v).y)
	print("[play] %s 站著頭頂 %.2f 公尺（含盔與角）" % [id, top])
	var cfg := Cfg.data
	var grow: float = one.visual.grow_scale()
	print("[play] %s 血條底邊 %.2f 公尺 懸賞金冠 %.2f 公尺" % [id, (cfg.body_radius * 2.0 + 0.7) * grow + 0.6, cfg.body_height * one.body_scale() * 1.12 + 0.12])
	# 後面只看人：介面全部藏起來。
	for layer: CanvasLayer in gm.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	me.stand_at(Vector3(0, 0, -2.5), Vector3(0, 0, 4))
	one.stand_at(Vector3(3, 0, 1), Vector3(0, 0, 1))
	one.move_input = Vector2(-1, 0.1)
	await _film(one, "%s_2跑" % id, 4, 5)
	one.move_input = Vector2.ZERO
	await _wait(0.4)
	if id == &"bull":
		one.stand_at(Vector3(5, 0, 0), Vector3(12, 0, 0))
		await _wait(0.4)
		me.stand_at(Vector3(8, 0, 0), Vector3(0, 0, 0))
		one.signature.cooldown_left = 0.0
		print("[play] 衝撞 ", one.signature.start(me))
		me.stand_at(Vector3(6, 0, 5), Vector3(5, 0, 0))
		await _film(one, "%s_3衝撞" % id, 28, 4)
	else:
		one.stand_at(Vector3(4, 0, -1), Vector3(0, 0, 4))
		await _wait(0.3)
		one.slash.release_toward(Vector3(0, 0, 3))
		await _film(one, "%s_3跳斬" % id, 18 if id == &"big" else 11, 3)
		if id == &"monkey":
			while one.state != SlimeCharacter.State.FREE:
				await get_tree().process_frame
			print("[play] 連跳 ", one.slash.release_toward(Vector3(-4, 0, 1)))
			await _film(one, "%s_4連跳" % id, 13, 3)
	await _wait(1.5)
	me.stand_at(Vector3(0, 0, -2.5), Vector3(0, 0, 4))
	one.stand_at(Vector3(3, 0, 1), Vector3(3, 0, 5))
	one.invuln_left = 0.0
	await _wait(0.3)
	one.receive_hit(me, 5, Vector3(-1, 0, 0))
	await _film(one, "%s_5挨打" % id, 7, 4)
	await _wait(1.0)
	one.stand_at(Vector3(4, 0, 1), Vector3(4, 0, 5))
	one.invuln_left = 0.0
	await _wait(0.3)
	one.receive_hit(me, 9999, Vector3(-1, 0, 0))
	await _film(one, "%s_6打死" % id, 14, 4)
	one.visual.visible = false


## 連拍 count 張，每 step 幀一張，跟著這一隻裁一塊。
func _film(one: SlimeCharacter, what: String, count: int, step: int) -> void:
	for i in count:
		await DrawnFrame.wait(get_tree())
		var image := get_viewport().get_texture().get_image()
		if i == 0:
			image.save_jpg(ProjectSettings.globalize_path(DIR + "全_%s.jpg" % what), 0.92)
		var at := get_viewport().get_camera_3d().unproject_position(one.visual.body_point() if not one.is_alive() else one.visual.middle_point())
		at *= Vector2(image.get_size()) / get_viewport().get_visible_rect().size
		var part := image.get_region(Rect2i(Vector2i(at) - Vector2i(200, 200), Vector2i(400, 400)))
		part.save_jpg(ProjectSettings.globalize_path(DIR + "%s_%02d.jpg" % [what, i]), 0.92)
		for k in step - 1:
			await get_tree().process_frame


func _wait(seconds: float) -> void:
	for i in roundi(seconds * 30.0):
		await get_tree().process_frame
