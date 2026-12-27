extends Node
## 錄影用：真的開一場「打進羅馬」，主角交給電腦打（一樣是本機玩家，鏡頭與畫面都跟玩的時候一樣）。用測試存檔，不會動到真的進度。
## sh .autotest/onelife-rules/g.sh play 300 "res://tools/art/hero_v2/Play.tscn" --resolution 1280x720 --fixed-fps 30 --write-movie .autotest/hero_v2/play.avi -- --autotest-run --station=spikes [--seed=1] [--staged]
## --staged：照順序擺好給人檢查：站、跑、跳斬、被打飛撞牆、無敵閃爍、死掉、（深坑那一站）掉下去、贏了。

var gm: GameManager
var me: SlimeCharacter
var foes: Array[SlimeCharacter] = []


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
	var station := &"spikes"
	var staged := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--station="):
			station = StringName(arg.trim_prefix("--station="))
		elif arg.begins_with("--seed="):
			seed(int(arg.trim_prefix("--seed=")))
		elif arg == "--staged":
			staged = true
	RunProgress.forget()
	# 後面幾站平常要一路打過去才進得了，這裡直接指定。
	var run := RunProgress.current()
	run.station = station
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(RunData.station(station))
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	while not (get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready()):
		await get_tree().process_frame
	gm = get_tree().current_scene as GameManager
	me = gm.player
	foes.assign(gm.characters.slice(1))
	for child in me.get_children():
		if child is PlayerController:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	if staged:
		await _stage()
	else:
		var ai := AIController.new()
		me.add_child(ai)
		ai.setup(gm.safe_zone, AIProfile.pick_for_match(1, MatchSetup.Difficulty.HARD)[0])
		while gm.match_manager.is_running() and Engine.get_process_frames() < 1500:
			await get_tree().process_frame
		_note("打完，主角%s" % ("贏了" if me.is_alive() else "倒了"))
		await _wait(4.0)
	get_tree().quit()


func _stage() -> void:
	gm.safe_zone.lethal = false
	for foe in foes:
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(3.0)
	_put(me, Vector3(-4, 0, 1), Vector3.BACK)
	_put(foes[0], Vector3(4.5, 0, 4), Vector3.LEFT)
	_note("站")
	await _wait(1.5)
	_note("跑")
	for way: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		me.move_input = way
		await _wait(0.8)
	me.move_input = Vector2.ZERO
	await _wait(0.5)
	_note("跳斬")
	for to: Vector3 in [Vector3(1, 0, 4), Vector3(-3, 0, 2)]:
		me.slash.release_toward(to)
		await _wait(2.0)
	_note("被打飛撞牆")
	me.receive_hit(foes[0], 10, Vector3(-0.8, 0, 0.6))
	await _wait(2.0)
	me.receive_hit(foes[0], 5, Vector3(1, 0, 0.2))
	await _wait(2.0)
	_note("無敵")
	me.invuln_left = 1.0
	await _wait(1.2)
	if "--station=pit" in OS.get_cmdline_user_args():
		_note("掉進深坑")
		me.stand_at(Vector3(-5, 0, 0), Vector3.ZERO)
		await _wait(0.4)
		me.receive_hit(foes[0], 5, Vector3.RIGHT)
		await _wait(5.0)
		return
	if "--win" in OS.get_cmdline_user_args():
		_note("贏了")
		for foe in foes:
			foe.process_mode = Node.PROCESS_MODE_INHERIT
			foe.receive_hit(me, 999, Vector3.RIGHT)
		await _wait(5.0)
		return
	_note("死掉")
	me.receive_hit(foes[0], 999, Vector3(1, 0, 0.5))
	await _wait(5.0)


func _put(who: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	who.stand_at(at, at + toward)


func _note(what: String) -> void:
	print("[play] 第 %.2f 秒：%s" % [Engine.get_process_frames() / 30.0, what])


func _wait(seconds: float) -> void:
	for i in roundi(seconds * 30.0):
		await get_tree().process_frame
