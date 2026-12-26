extends Node
## 尖刺牆與深坑的測試：判定、算誰的、屍體與影子、最後一圈站得下兩個人、全電腦打 40 場自己掉洞幾次。失敗回傳 1。
## godot --headless --fixed-fps 60 --path . res://scenes/debug/HazardTest.tscn -- --autotest-hazard
## 加 --hazard-matches=N 改打幾場。加 --hazard-shots（不要 --headless）改成截圖，存到 .autotest/hazards/。

const Pit := preload("res://scripts/arena/hazards/pit.gd")
const FLAG := "--autotest-hazard"
const SHOTS_FLAG := "--hazard-shots"
const MATCHES_FLAG := "--hazard-matches="
const OUT_DIR := "res://.autotest/hazards/"
const MATCHES := 40
## 每場最多打幾秒（遊戲時間）；自己掉洞平均每場不能超過這麼多次。
const MATCH_LIMIT := 100.0
const OWN_FALLS_LIMIT := 0.05
## 最後一圈裡，兩個人至少要能站開這麼遠；抽幾次圈心。
const LAST_ROOM := 3.0
const PLAN_TRIES := 60

var _passes := 0
var _failures: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	if SHOTS_FLAG in OS.get_cmdline_user_args():
		await _shots()
		get_tree().quit()
		return
	seed(20261226)
	await _test_pit()
	await _test_corpses()
	await _test_spikes()
	await _test_last_circle()
	await _test_matches()
	print("[hazardtest] ===== %d 過、%d 沒過 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[hazardtest] 沒過：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 深坑 ----------

func _test_pit() -> void:
	var gm := await _open([&"pit"], 4)
	var pit := _pit(gm)
	var foe := gm.characters[1]
	var edge: float = pit.radius
	_check(is_equal_approx(edge * 2.0, 4.5) and pit.is_deadly_at(Vector3(edge - 0.01, 0, 0), 0.0) and not pit.is_deadly_at(Vector3(edge + 0.01, 0, 0), 0.0), "洞的直徑 4.5 公尺，洞邊就是判定的線")
	_check(gm.characters.all(func(who: SlimeCharacter) -> bool: return not pit.is_deadly_at(who.global_position, 0.6)), "出生點不在洞上")

	_place(foe, Vector3(edge + 0.05, 0, 0))
	await _frames(20)
	_check(not pit.is_falling(foe) and foe.is_alive(), "站在洞邊外面一點：沒事")
	_place(foe, Vector3(edge - 0.05, 0, 0))
	await _frames(3)
	_check(pit.is_falling(foe) and foe.is_alive() and not foe.is_in_group(SlimeCharacter.GROUP), "過了洞邊：開始掉，還沒出局，別人打不到")
	await _frames(18)
	var visual := foe.visual
	_check(visual.global_position.y < -0.2 and visual.scale.y <= 1.0, "身體往下掉（%.2f 公尺）" % visual.global_position.y)
	await _until(func() -> bool: return not foe.is_alive())
	_check(not foe.visual.visible and gm.player.takedowns == 0 and foe.kills == 0 and foe.is_in_group(SlimeCharacter.GROUP), "掉完才出局，身體不見，自己走進去不算任何人的")
	_check(pit.own_falls == 1 and pit.knocked_falls == 0, "記成自己掉的")

	foe = gm.characters[2]
	_place(foe, Vector3(3.4, 0, 0))
	await _frames(2)
	foe.slash.release_toward(Vector3(-6.8, 0, 0))
	var over := false
	while foe.slash.is_casting():
		over = over or pit.is_deadly_at(foe.global_position, 0.0)
		await get_tree().process_frame
	await _frames(40)
	_check(foe.is_alive() and foe.global_position.x < -edge, "跳斬從洞上飛過去沒事（落在 %.1f）" % foe.global_position.x)
	_check(over, "真的有從洞上經過")
	foe.slash.cooldown_left = 0.0
	foe.slash.release_toward(-foe.global_position)
	await _until(func() -> bool: return not foe.is_alive())
	_check(pit.own_falls == 2, "跳斬落在洞裡：掉下去")

	foe = gm.characters[3]
	_place(gm.player, Vector3(7.0, 0, 0))
	_place(foe, Vector3(5.6, 0, 0))
	await _frames(2)
	foe.receive_hit(gm.player, 1, Vector3.LEFT, 4.8)
	await _until(func() -> bool: return not foe.is_alive())
	_check(pit.knocked_falls == 1 and gm.player.takedowns == 1, "被砸進洞：算砸他的人打倒的")
	await _frames(5)
	_check(gm.match_manager.winner == gm.player, "最後一個掉下去：玩家贏")

	# 玩家自己掉下去；結算把機關收起來，地面要補回去、身體要還給他。
	gm = await _open([&"pit"], 3)
	pit = _pit(gm)
	var ground := gm.arena.find_child("Ground", true, false) as MeshInstance3D
	_check(not _covers(ground, Vector3(0.13, 0, 0.07)) and not _covers(ground, Vector3(edge - 0.1, 0, 0)) and _covers(ground, Vector3(edge + 0.3, 0, 0.1)), "地面真的挖了一個洞")
	_place(gm.player, Vector3(0.5, 0, 0))
	await _until(func() -> bool: return not gm.player.is_alive())
	_check(not gm.match_manager.is_running(), "玩家掉下去：這場結束")
	pit.hide()
	_check(_covers(ground, Vector3(0.13, 0, 0.07)) and gm.player.visual.visible and gm.player.visual.transform == Transform3D.IDENTITY, "結算台收掉機關：地面補回去，身體還給他")

	# 掉到一半被重新站位（突然死亡）就不掉了。
	gm = await _open([&"pit"], 3)
	pit = _pit(gm)
	foe = gm.characters[1]
	_place(foe, Vector3(1.0, 0, 0))
	await _frames(12)
	foe.stand_at(Vector3(5, 0, 0), Vector3.ZERO)
	await _frames(60)
	_check(foe.is_alive() and foe.visual.visible and foe.visual.transform == Transform3D.IDENTITY and foe.is_in_group(SlimeCharacter.GROUP) and foe.process_mode == Node.PROCESS_MODE_INHERIT, "掉到一半被叫去重新站位：回到場上")

	# 大場地（含橢圓）也挖得了洞。
	for diameter: float in [20.0, 24.0, 28.0]:
		gm = await _open([&"pit", &"spikes"], 3, diameter)
		ground = gm.arena.find_child("Ground", true, false) as MeshInstance3D
		_check(not _covers(ground, Vector3(0.13, 0, 0.07)) and _covers(ground, Vector3(4, 0, 0.1)), "直徑 %d 的場地也有洞" % diameter)


func _test_corpses() -> void:
	var gm := await _open([&"pit"], 4)
	var pit := _pit(gm)
	var foe := gm.characters[1]
	_place(foe, Vector3(4.2, 0, 0))
	await _frames(3)
	foe.receive_hit(gm.player, 9999, Vector3.LEFT, 7.0)
	var lowest := 0.0
	var floating := 0
	for i in 170:
		await get_tree().process_frame
		if not foe.visual.is_corpse_shown():
			continue
		var model := foe.visual.core().get_node(^"Yaw/Model") as Node3D
		lowest = minf(lowest, model.position.y)
		var here := foe.visual.body_point()
		if i > 120 and Vector2(here.x, here.z).length() < pit.radius - 0.1 and model.position.y > -1.0:
			floating += 1
	var end := foe.visual.body_point()
	var inside := Vector2(end.x, end.z).length() < pit.radius
	_check(floating == 0 and (lowest < -1.0 or not inside), "屍體沒有浮在洞上（停在離中心 %.1f，最低 %.1f）" % [Vector2(end.x, end.z).length(), lowest])
	_check(gm.player.takedowns == 1 and pit.own_falls + pit.knocked_falls == 0, "已經倒下的人滑進洞不會再算一次")


# ---------- 尖刺牆 ----------

func _test_spikes() -> void:
	var damage: int = RunData.hazard(&"spikes")["damage"]
	var gm := await _open([&"spikes"], 4)
	var foe := gm.characters[1]
	_place(gm.player, Vector3(3, 0, 0))
	_place(foe, Vector3(5.5, 0, 0))
	var hits := [0]
	var on_hit := func(victim: SlimeCharacter, by: SlimeCharacter, dealt: int, _lethal: bool) -> void:
		if victim == foe and by == gm.player and dealt == damage:
			hits[0] += 1
	GameEvents.character_hit.connect(on_hit)
	var full := foe.health.hp
	foe.receive_hit(gm.player, 1, Vector3.RIGHT)
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE)
	_check(foe.knockback.wall_hits >= 1 and full - foe.health.hp == damage + 1 and hits[0] == 1, "被砸去撞牆：扣 %d，一次擊飛只扣一次（撞了 %d 下、扣了 %d）" % [damage, foe.knockback.wall_hits, full - foe.health.hp])
	_place(foe, Vector3(5.5, 0, 0))
	foe.receive_hit(gm.player, 1, Vector3.RIGHT)
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE)
	_check(hits[0] == 2, "下一次擊飛再撞就再扣")
	GameEvents.character_hit.disconnect(on_hit)

	full = foe.health.hp
	_place(foe, Vector3(6.8, 0, 0))
	foe.move_input = Vector2.RIGHT
	await _frames(60)
	foe.move_input = Vector2.ZERO
	_check(foe.health.hp == full, "走路貼著尖刺不扣")

	foe.health.hp = damage
	_place(foe, Vector3(6.0, 0, 0))
	foe.push_away(Vector3.RIGHT, 5.0)
	await _until(func() -> bool: return not foe.is_alive())
	_check(gm.player.takedowns == 0, "沒有人砸他、自己彈上去扎死：不算任何人的")
	foe = gm.characters[2]
	foe.health.hp = damage + 1
	_place(foe, Vector3(6.0, 0, 0))
	foe.receive_hit(gm.player, 1, Vector3.RIGHT)
	await _until(func() -> bool: return not foe.is_alive())
	_check(gm.player.takedowns == 1, "被砸上尖刺扎死：算砸他的人打倒的")

	foe = gm.characters[3]
	_ai_of(foe).process_mode = Node.PROCESS_MODE_INHERIT
	_place(gm.player, Vector3(-3, 0, 0))
	_place(foe, Vector3(7.3, 0, 0))
	foe.health.reset()
	await _until(func() -> bool: return ArenaBounds.wall_gap(foe.global_position) > 1.6, 8.0)
	_check(ArenaBounds.wall_gap(foe.global_position) > 1.6, "電腦被放在牆邊：會自己離開")

	gm = await _open([&"spikes"], 3, 28.0)
	foe = gm.characters[1]
	if not ArenaObstacles.blocks.is_empty():
		full = foe.health.hp
		_place(foe, Vector3(7.0, 0, 0.4))
		foe.receive_hit(gm.player, 1, Vector3.RIGHT)
		await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE)
		_check(foe.knockback.wall_hits >= 1 and full - foe.health.hp == 1, "撞到場內的石頭：沒有尖刺，不扣")


# ---------- 縮圈 ----------

func _test_last_circle() -> void:
	for diameter: float in [16.0, 20.0, 24.0, 28.0]:
		var gm := await _open([&"pit"], 3, diameter)
		var worst := INF
		var worst_area := INF
		for i in PLAN_TRIES:
			gm.safe_zone.plan_rounds()
			var last := gm.safe_zone.round_count() - 1
			var room := _room_in(gm.safe_zone.round_center(last), gm.safe_zone.radius_of_round(last))
			worst = minf(worst, room.x)
			worst_area = minf(worst_area, room.y)
		_check(worst >= LAST_ROOM, "直徑 %d：最後一圈最擠時，兩個人站得開 %.1f 公尺、能站的地方 %.0f 平方公尺" % [diameter, worst, worst_area])


## 圈裡站得了人的地方：x 是最遠兩點離多遠、y 是幾平方公尺。
func _room_in(center: Vector3, radius: float) -> Vector2:
	const STEP := 0.4
	var spots: Array[Vector3] = []
	var axes := ArenaBounds.axes_of(radius)
	for x in range(-ceili(axes.x / STEP), ceili(axes.x / STEP) + 1):
		for z in range(-ceili(axes.y / STEP), ceili(axes.y / STEP) + 1):
			var spot := center + Vector3(x, 0, z) * STEP
			if ArenaBounds.oval_contains(center, radius, spot) and ArenaBounds.contains(spot, 0.6) and Hazard.deadly_at(get_tree(), spot, 0.6) == null and not ArenaObstacles.blocks_point(spot, 0.6):
				spots.append(spot)
	var widest := 0.0
	for i in range(0, spots.size(), 3):
		for spot in spots:
			widest = maxf(widest, spots[i].distance_to(spot))
	return Vector2(widest, spots.size() * STEP * STEP)


# ---------- 全電腦對打 ----------

func _test_matches() -> void:
	var count := MATCHES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(MATCHES_FLAG):
			count = int(argument.trim_prefix(MATCHES_FLAG))
	for id: StringName in [&"pit", &"spikes"]:
		await _simulate(id, count if id == &"pit" else mini(count, 10))


func _simulate(id: StringName, count: int) -> void:
	var own := 0
	var knocked := 0
	var died := 0
	var stabs := [0]
	var walls := [0]
	var stuck := 0.0
	var time := 0.0
	var on_wall := func(_who: SlimeCharacter) -> void: walls[0] += 1
	var on_hit := func(_victim: SlimeCharacter, _by: SlimeCharacter, dealt: int, _lethal: bool) -> void:
		stabs[0] += int(dealt == RunData.hazard(&"spikes")["damage"])
	GameEvents.wall_bounced.connect(on_wall)
	GameEvents.character_hit.connect(on_hit)
	for i in count:
		seed(1000 + i)
		var gm := await _open([id], 4)
		# 玩家那一格也換成電腦打。
		for child in gm.player.get_children():
			if child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		var proxy := AIController.new()
		gm.player.add_child(proxy)
		proxy.setup(gm.safe_zone, AIProfile.pick_for_match(4, MatchSetup.Difficulty.EASY)[0])
		gm.safe_zone.lethal = true
		for character in gm.characters:
			_ai_of(character).process_mode = Node.PROCESS_MODE_INHERIT
		var still: Dictionary[SlimeCharacter, float] = {}
		var played := 0.0
		while gm.match_manager.is_running() and played < MATCH_LIMIT:
			await get_tree().process_frame
			var delta := get_process_delta_time()
			played += delta
			for character in gm.characters:
				# 想走卻走不動。
				var blocked := character.state == SlimeCharacter.State.FREE and character.move_input.length() > 0.5 and character.velocity.length() < 0.3
				still[character] = still.get(character, 0.0) + delta if blocked else 0.0
				stuck = maxf(stuck, still[character])
		time += played
		died += gm.characters.filter(func(who: SlimeCharacter) -> bool: return not who.is_alive()).size()
		if id == &"pit":
			own += _pit(gm).own_falls
			knocked += _pit(gm).knocked_falls
	GameEvents.wall_bounced.disconnect(on_wall)
	GameEvents.character_hit.disconnect(on_hit)
	print("[hazardtest] %s：%d 場、平均 %.0f 秒、倒下 %d 人、自己掉洞 %d、被砸進洞 %d、撞牆 %d、扎到 %d、走不動最長 %.1f 秒" % [id, count, time / count, died, own, knocked, walls[0], stabs[0] if id == &"spikes" else 0, stuck])
	if id == &"pit":
		_check(own <= ceili(count * OWN_FALLS_LIMIT), "%d 場裡電腦自己掉洞 %d 次" % [count, own])
	else:
		_check(stabs[0] > 0, "電腦打架會把人砸上尖刺（%d 場 %d 次）" % [count, stabs[0]])
	_check(stuck < 2.0, "%s：電腦沒有卡住（最長 %.1f 秒）" % [id, stuck])


# ---------- 截圖 ----------

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	seed(7)
	var gm := await _open([&"pit"], 4)
	await _wait(1.2)
	_place(gm.player, Vector3(-3.4, 0, 1.0))
	_place(gm.characters[1], Vector3(2.75, 0, -0.6))
	_place(gm.characters[2], Vector3(0.6, 0, -2.9))
	_place(gm.characters[3], Vector3(1.2, 0, 3.0))
	gm.camera_rig.snap_to_target()
	await _shot("pit_edge")
	_place(gm.characters[1], Vector3(1.9, 0, -0.6))
	for k in 4:
		await _wait(0.13)
		await _shot("pit_fall_%d" % (k + 1), 0.0)
	await _wait(0.5)
	gm.characters[2].slash.release_toward(Vector3(-0.6, 0, 6.0))
	await _wait(0.32)
	await _shot("pit_jump_over", 0.0)
	await _wait(1.2)
	_place(gm.characters[3], Vector3(4.2, 0, 0.3))
	gm.characters[3].receive_hit(gm.player, 9999, Vector3.LEFT, 6.0)
	for k in 3:
		await _wait(0.35)
		await _shot("pit_corpse_%d" % (k + 1), 0.0)

	gm = await _open([&"pit"], 4)
	await _wait(1.0)
	_place(gm.player, Vector3(4.6, 0, 1.0))
	gm.match_manager.time_left = Cfg.data.match_duration - Cfg.data.zone_round_shrink_end_at[2]
	await _wait(0.3)
	_place(gm.player, gm.safe_zone.center)
	gm.camera_rig.snap_to_target()
	await _shot("pit_zone_last")

	gm = await _open([&"spikes"], 4)
	await _wait(1.2)
	_place(gm.player, Vector3(1.0, 0, -5.8))
	_place(gm.characters[1], Vector3(-3.0, 0, -5.0))
	_place(gm.characters[2], Vector3(4.6, 0, -4.4))
	_place(gm.characters[3], Vector3(-1.2, 0, -7.3))
	gm.camera_rig.snap_to_target()
	await _shot("spikes_top")
	_place(gm.characters[2], Vector3(3.4, 0, -4.6))
	gm.characters[2].receive_hit(gm.player, 5, Vector3(0.6, 0, -0.8).normalized())
	for k in 3:
		await _wait(0.1)
		await _shot("spikes_hit_%d" % (k + 1), 0.0)
	_place(gm.player, Vector3(3.0, 0, 5.6))
	gm.camera_rig.snap_to_target()
	await _shot("spikes_bottom")
	_place(gm.player, Vector3(-6.0, 0, 0.0))
	gm.camera_rig.snap_to_target()
	await _shot("spikes_left")
	gm.match_manager.time_left = Cfg.data.match_duration - Cfg.data.zone_round_shrink_end_at[1]
	await _shot("spikes_zone")

	for diameter: float in [20.0, 24.0, 28.0]:
		gm = await _open([&"pit", &"spikes"], 4, diameter)
		await _wait(1.0)
		_place(gm.player, Vector3(0, 0, -4.4))
		gm.camera_rig.snap_to_target()
		await _shot("arena_%d_pit" % diameter)
		_place(gm.player, Vector3(1.0, 0, -ArenaBounds.half.y + 2.2))
		gm.camera_rig.snap_to_target()
		await _shot("arena_%d_wall" % diameter)


func _shot(shot_name: String, settle := 0.35) -> void:
	if settle > 0.0:
		await _wait(settle)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + shot_name + ".png"))


# ---------- 工具 ----------

func _open(hazards: Array[StringName], fighters: int, diameter := 16.0) -> GameManager:
	var rules := MatchRules.create(fighters, 0, diameter, 1, MatchRules.MIN_FIGHTERS)
	rules.hazards = hazards
	rules.zone_time_scale = 0.3
	rules.classic_pickups = false
	MatchRules.next = rules
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.get_instance_id() != old_id and scene.is_node_ready()
	)
	var gm := get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	for character in gm.characters:
		var ai := _ai_of(character)
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_DISABLED
			character.move_input = Vector2.ZERO
	await get_tree().process_frame
	return gm


func _pit(gm: GameManager) -> Pit:
	for hazard in gm.hazards:
		if hazard is Pit:
			return hazard
	return null


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _place(character: SlimeCharacter, at: Vector3) -> void:
	character.stand_at(at, Vector3.ZERO)
	character.invuln_left = 0.0


## 地面在 at 這一點有沒有鋪到。
func _covers(ground: MeshInstance3D, at: Vector3) -> bool:
	var faces := ground.mesh.get_faces()
	var point := Vector2(at.x, at.z)
	for i in range(0, faces.size(), 3):
		var a := ground.global_transform * faces[i]
		var b := ground.global_transform * faces[i + 1]
		var c := ground.global_transform * faces[i + 2]
		if Geometry2D.point_is_inside_triangle(point, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
			return true
	return false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## 最多等 limit 秒遊戲時間。
func _until(ready: Callable, limit := 12.0) -> void:
	var waited := 0.0
	while not ready.call():
		waited += get_process_delta_time()
		if waited > limit:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[hazardtest] PASS %s" % what)
	else:
		_failures.append(what)
		print("[hazardtest] FAIL: %s" % what)
