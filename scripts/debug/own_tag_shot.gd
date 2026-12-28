extends Node
## 自己頭上的名牌會不會壓到臉（開發用，正常遊玩不會載入）：站著、跳斬跳到最高點、站在場地最上緣跳到最高點各一張。
## 存到 .uiux/介面重做-2026-12-27/實機/名牌-<站著|跳到最高點|上緣跳到最高點>[-<註記>]-<窄|寬>.png，並印出名牌底邊離頭頂幾像素。
## 用法：godot --path . --resolution 1280x720 res://scenes/debug/OwnTagShot.tscn -- --autotest-owntagshot
##       後面加 --note=改前 檔名就多一段註記。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-owntagshot"
const NOTE_FLAG := "--note="
const DIR := "res://.uiux/介面重做-2026-12-27/實機/"
## 寬度到這個數字算窄的那一張。
const NARROW_WIDTH := 1280

var _gm: GameManager
var _me: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	seed(7)
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(4, 0, 28.0, 1)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await get_tree().process_frame
	await _until(func() -> bool: return get_tree().current_scene is GameManager, 10.0)
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_gm.safe_zone.lethal = false
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.global_position = Vector3(6.0 + 3.0 * i, 0.0, 11.0)
	_me.global_position = Vector3(2.0, 0.0, 0.0)
	_me.facing = Vector3.BACK
	await _until(func() -> bool: return not _me.controls_locked, 8.0)
	await _wait(1.2)
	_gm.hud._notice_left = 0.0
	await _wait(0.3)
	await _save("站著")
	# 真的跳一次滿射程的跳斬，停在最高點那一格。
	var jumped := _me.slash.release_toward(Vector3.LEFT * Cfg.data.slash_max_range)
	if not jumped:
		push_error("跳不出去，拍不到最高點")
		get_tree().quit(1)
		return
	var highest := -1.0
	while _me.visual_height >= highest:
		highest = _me.visual_height
		await get_tree().process_frame
	await _save("跳到最高點")
	# 站在場地最上緣再跳一次：頭離畫面上緣最近的情況。
	await _until(func() -> bool: return _me.can_slash(), 6.0)
	_me.global_position = ArenaBounds.rim(Vector3.FORWARD, Cfg.data.body_radius)
	_gm.camera_rig.snap_to_target()
	await _wait(0.5)
	if not _me.slash.release_toward(Vector3.LEFT * Cfg.data.slash_max_range):
		push_error("在上緣跳不出去")
		get_tree().quit(1)
		return
	highest = -1.0
	while _me.visual_height >= highest:
		highest = _me.visual_height
		await get_tree().process_frame
	await _save("上緣跳到最高點")
	get_tree().quit()


## 停住畫面拍一張，順便量名牌最下緣離模型最高的那根骨頭幾像素（正的才沒有壓到）。
func _save(shot: String) -> void:
	get_tree().paused = true
	await DrawnFrame.wait(get_tree())
	var picture := get_viewport().get_texture().get_image()
	var note := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(NOTE_FLAG):
			note = "-" + argument.trim_prefix(NOTE_FLAG)
	picture.save_png("%s名牌-%s%s-%s.png" % [DIR, shot, note, "窄" if picture.get_width() <= NARROW_WIDTH else "寬"])
	var skeleton := _me.visual._skeleton
	var top := INF
	for bone in skeleton.get_bone_count():
		top = minf(top, _gm.camera_rig.camera.unproject_position(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)).y)
	var tag := (_gm.hud.find_child("WorldOverlay", true, false) as WorldOverlay).tag_rect(_me)
	print("[owntagshot] %s：跳高 %.2f 公尺，名牌底 %.0f，最高的骨頭 %.0f，中間空 %.0f 像素" % [shot, _me.visual_height, tag.end.y, top, top - tag.end.y])
	get_tree().paused = false


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while clock < limit and not done.call():
		clock += get_process_delta_time()
		await get_tree().process_frame
