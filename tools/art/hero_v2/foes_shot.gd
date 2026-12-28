extends "res://tools/art/hero_v2/play.gd"
## 檢查對手用：真的開一站「打進羅馬」，把對手擺好，一個動作拍一張（遊戲鏡頭與近看），再放他們自己打、打死幾個拍倒下。用測試存檔。
## sh .autotest/onelife-rules/g.sh shot 300 "res://tools/art/hero_v2/FoesShot.tscn" --resolution 1280x720 --fixed-fps 30 -- --autotest-run --staged --station=hard [--only=pose,die,fight]
## 圖存在 .autotest/hero_v2/shot/

const OUT := "res://.autotest/hero_v2/shot/"
var _tag := ""
var _near: Camera3D


func _stage() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var only := "pose,die,fight"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg.begins_with("--station="):
			_tag = arg.trim_prefix("--station=")
	gm.safe_zone.lethal = false
	for foe in foes:
		_ai_of(foe).process_mode = Node.PROCESS_MODE_DISABLED
		print("[shot] %s 新造型=%s 模型 %.2f 倍" % [foe.display_name, foe.visual._new_look, foe.visual._model.scale.x * foe.body_scale()])
	await _wait(2.0)
	_near = Camera3D.new()
	gm.add_child(_near)
	_near.fov = 20.0
	if "pose" in only:
		await _poses()
	if "die" in only:
		await _deaths()
	if "fight" in only:
		await _fight()


func _line_up() -> void:
	for i in foes.size():
		_put(foes[i], Vector3((i - (foes.size() - 1) * 0.5) * 2.7, 0, 0.5), Vector3(0.35, 0, 1))
	_put(me, Vector3(0, 0, 5.0), Vector3.FORWARD)


func _poses() -> void:
	_line_up()
	await _wait(0.8)
	await _both("1_站")
	for foe in foes:
		foe.move_input = Vector2(0.35, 1).normalized()
	await _wait(0.4)
	await _both("2_跑")
	for foe in foes:
		foe.move_input = Vector2.ZERO
	_line_up()
	await _wait(0.6)
	for foe in foes:
		foe.slash.reset()
		foe.slash.release_toward(foe.global_position + Vector3(0.7, 0, 2.6))
	for step: Array in [["3_起跳", func(f: SlimeCharacter) -> bool: return f.state == SlimeCharacter.State.WINDUP and f.slash.windup_time() > 0.0], ["4_最高點", func(f: SlimeCharacter) -> bool: return f.state == SlimeCharacter.State.AIRBORNE and f.slash.air_phase() == 1], ["5_砸地", func(f: SlimeCharacter) -> bool: return f.state == SlimeCharacter.State.RECOVERY]]:
		for frame in 60:
			if (step[1] as Callable).call(foes[0]):
				break
			await _wait(1.0 / 30.0)
		await _wait(0.1)
		await _both(step[0])
	await _wait(1.5)


func _deaths() -> void:
	_line_up()
	me.stand_at(Vector3(0, 0, -4), Vector3.ZERO)
	await _wait(0.8)
	for foe in foes:
		foe.invuln_left = 0.0
		foe.receive_hit(me, 9999, Vector3(0.3, 0, 1).normalized(), 3.0)
	for frame in 90:
		if foes[0].visual.is_corpse_shown():
			break
		await _wait(1.0 / 30.0)
	for i in 3:
		await _wait([0.25, 0.35, 0.9][i])
		await _both("6_倒下%d" % (i + 1))
	for foe in foes:
		print("[shot] %s 噴飛 %d 件，還看得到：%s" % [foe.display_name, foe.visual.loose_armor().size(), foe.visual._meshes.filter(func(m: MeshInstance3D) -> bool: return m.visible).map(func(m: MeshInstance3D) -> String: return m.name)])


func _fight() -> void:
	var ai := AIController.new()
	me.add_child(ai)
	ai.setup(gm.safe_zone, AIProfile.pick_for_match(1, MatchSetup.Difficulty.HARD)[0])
	for foe in foes:
		_ai_of(foe).process_mode = Node.PROCESS_MODE_INHERIT
	for i in 8:
		await _wait(0.9)
		await _take("7_對戰%d" % (i + 1))


func _ai_of(foe: SlimeCharacter) -> Node:
	return foe.get_children().filter(func(child: Node) -> bool: return child is AIController)[0]


func _both(what: String) -> void:
	await _take(what)
	var usual := get_viewport().get_camera_3d()
	var middle := Vector3.ZERO
	for foe in foes:
		middle += (foe.visual.body_point() + Vector3.UP * foe.visual_height) / foes.size()
	_near.rotation_degrees = Vector3(-42, 0, 0)
	_near.position = middle + Vector3.UP * 1.0 + _near.basis.z * 18.5
	_near.make_current()
	await _take(what + "_近")
	usual.make_current()


func _take(what: String) -> void:
	get_tree().paused = true
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%s_%s.png" % [_tag, what]))
	get_tree().paused = false
