extends "res://tools/art/hero_v2/play.gd"
## 檢查新造型用：真的開一站，一個人一個人擺好，每個動作拍遊戲鏡頭與近看各一張，含名牌。用測試存檔。
## sh .autotest/onelife-rules/g.sh leaders 300 "res://tools/art/leaders_v2/Shots.tscn" --audio-driver Dummy --resolution 1280x720 --fixed-fps 30 -- --autotest-run --staged --station=<站> --who=wall,spin,net [--only=站,跑] [--at=x,z 站在哪，避開坑]
## 圖存在 .autotest/leaders_v2/shot/，再用 shots.py 拼成一張。

const OUT := "res://.autotest/leaders_v2/shot/"
var _near: Camera3D
var _only: PackedStringArray
var _spot := Vector3(0, 0, 0.5)


func _stage() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var who := PackedStringArray(["wall", "spin", "net"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--who="):
			who = arg.trim_prefix("--who=").split(",")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--at="):
			var at := arg.trim_prefix("--at=").split_floats(",")
			_spot = Vector3(at[0], 0, at[1])
	gm.safe_zone.lethal = false
	gm.safe_zone.process_mode = Node.PROCESS_MODE_DISABLED
	for node in gm.find_children("*", "", true, false):
		if node.get_script() != null and "hazards/" in String((node.get_script() as Script).resource_path):
			node.process_mode = Node.PROCESS_MODE_DISABLED
	for foe in foes:
		for child in foe.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(3.0)
	_near = Camera3D.new()
	gm.add_child(_near)
	_near.fov = 20.0
	var spare := 0
	for foe in foes:
		if foe.kind == null or not String(foe.kind.id) in who:
			_put(foe, Vector3(-8.0 + spare * 5.0, 0, -6), Vector3.BACK)
			spare += 1
	await _take("全_一站")
	for foe in foes:
		if foe.kind != null and String(foe.kind.id) in who:
			print("[shots] %s 新造型=%s 自己的招式動作=%s 模型 %.2f 倍" % [foe.display_name, foe.visual._new_look, foe.visual._has_move_clips, foe.visual._model.scale.x * foe.body_scale()])
			await _act(foe, String(foe.kind.id))
			foe.visual.visible = false


func _home(foe: SlimeCharacter) -> void:
	foe.move_input = Vector2.ZERO
	foe.invuln_left = 0.0
	foe.health.reset()
	me.health.reset()
	_put(foe, _spot, Vector3(0.35, 0, 1))
	_put(me, Vector3(6.5, 0, -3), Vector3.LEFT)
	await _wait(1.0)


func _act(foe: SlimeCharacter, id: String) -> void:
	await _home(foe)
	await _both(foe, id, "站")
	foe.move_input = Vector2(0.35, 1).normalized()
	await _wait(0.45)
	await _both(foe, id, "跑")
	await _home(foe)
	foe.slash.reset()
	foe.slash.release_toward(foe.global_position + Vector3(0.7, 0, 2.6))
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.WINDUP)
	await _wait(0.1)
	await _both(foe, id, "起跳")
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.AIRBORNE)
	await _wait(0.12)
	await _both(foe, id, "最高點")
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.RECOVERY)
	await _wait(0.07)
	await _both(foe, id, "砸地")
	await _wait(1.0)
	await _home(foe)
	foe.receive_hit(me, 5, Vector3(0.3, 0, 1).normalized())
	await _until(func() -> bool: return foe.visual_height > 0.4)
	await _wait(0.14)
	await _both(foe, id, "被打飛")
	await _wait(1.5)
	await _home(foe)
	await _cast(foe, id)
	await _wait(1.0)
	for face: Array in [["仰倒", Vector3(0.35, 0, 1), Vector3(-0.35, 0, -1)], ["趴倒", Vector3(0.35, 0, 1), Vector3(0.35, 0, 1)]]:
		if foe.is_alive():
			await _home(foe)
		else:
			foe.visual.play_respawn()
			foe.health.reset()
			_put(foe, _spot, Vector3(0.35, 0, 1))
			foe.visual.update_visual(0.5)
			await _wait(0.5)
		foe.visual.play_death((face[2] as Vector3).normalized(), 2.0)
		for i in 45:
			foe.visual.update_visual(1.0 / 30.0) if foe.is_alive() == false else null
			await get_tree().process_frame
		await _both(foe, id, face[0])


## 專屬招式：警示、出招、收招各一張。
func _cast(foe: SlimeCharacter, id: String) -> void:
	var move := foe.signature
	_put(me, foe.global_position + Vector3(0.35, 0, 1).normalized() * (1.7 if id == "wall" else 6.0 if id == "crack" else 3.2), Vector3.FORWARD)
	me.invuln_left = 99.0
	move.cooldown_left = 0.0
	print("[shots] %s 出招 %s" % [id, move.start(me)])
	if id == "wall":
		await _until(func() -> bool: return move.phase_time > 0.6)
		await _both(foe, id, "招1")
		await _until(func() -> bool: return move.area != null)
		await _wait(0.3)
	else:
		await _until(func() -> bool: return move.progress() > 0.75)
	await _both(foe, id, "招1" if id != "wall" else "招2")
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.ACTIVE)
	if id == "champion":
		# 三連跳跳完才放震波。人站鏡頭這邊，他才會臉朝鏡頭；拍之前讓開。
		_put(me, Vector3(1.5, 0, 8), Vector3.FORWARD)
		await _until(func() -> bool: return float(move.get("wave")) >= 0.0)
		_put(me, Vector3(-8, 0, -3), Vector3.RIGHT)
		await _wait(0.12)
		await _both(foe, id, "招2")
	elif id in ["net", "spear"]:
		# 讓網飛過去，不要打到人。
		_put(me, Vector3(6.5, 0, -3), Vector3.LEFT)
		await _wait(0.1)
		await _both(foe, id, "招2")
	elif id == "spin":
		await _until(func() -> bool: return not move.is_airborne() and move.phase == SignatureMove.Phase.ACTIVE)
		await _wait(0.6)
		await _both(foe, id, "招2")
	elif id in ["crack", "triple"]:
		await _wait(0.2)
		await _both(foe, id, "招2")
	else:
		await _wait(0.04)
		await _both(foe, id, "招3")
		return
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.REST)
	await _wait(0.5)
	await _both(foe, id, "招3")


func _until(done: Callable) -> void:
	for i in 240:
		if done.call():
			return
		await get_tree().process_frame
	push_error("等不到")


func _both(foe: SlimeCharacter, id: String, what: String) -> void:
	if not _only.is_empty() and not what in _only:
		return
	await _take("遠_%s_%s" % [id, what])
	var usual := get_viewport().get_camera_3d()
	_near.rotation_degrees = Vector3(-42, 0, 0)
	_near.position = foe.visual.body_point() + Vector3.UP * (foe.visual_height + 1.3) + _near.basis.z * 15.0
	_near.make_current()
	await _take("近_%s_%s" % [id, what])
	usual.make_current()


func _take(what: String) -> void:
	get_tree().paused = true
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + what + ".png"))
	get_tree().paused = false
