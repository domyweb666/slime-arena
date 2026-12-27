extends Node
## 第二段新規則的測試：火（FirePatch）、火盆、滾木、小擂台、懸賞。失敗回傳 1。
## godot --headless --fixed-fps 60 --path . res://scenes/debug/Rule2Test.tscn -- --autotest-rule2

const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")
const WOOD := 20.0
const STONE := 24.0

var _passes := 0
var _failures: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "用的是測試專用的存檔")
	seed(20261228)
	if "--rule2-shot" in OS.get_cmdline_user_args():
		await _shot_pen()
		get_tree().quit()
		return
	await _test_fire()
	await _test_brazier()
	await _test_log()
	await _test_ring()
	await _test_bounty()
	await _test_pen()
	print("[rule2test] ===== %d 過、%d 沒過 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[rule2test] 沒過：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 火 ----------

func _test_fire() -> void:
	var data := RunData.hazard(&"brazier")
	var damage: int = data["damage"]
	var gm := await _open([], 4)
	var foe := gm.characters[1]
	var full := foe.health.hp
	_place(gm.player, Vector3(-6, 0, 0))
	_place(foe, Vector3(3, 0, 0))
	var fire = FirePatch.light(gm, Vector3(3, 0, 0), data["fire_radius"], data["fire_time"], gm.player)
	_check(Hazard.deadly_at(get_tree(), Vector3(3, 0, 0), 0.0) != null and FirePatch.burning_at(get_tree(), Vector3(3, 0, 1)), "火點起來：電腦當成不能踩的地方")
	await _wait(float(data["grace"]) - 0.1)
	_check(foe.health.hp == full, "剛踩進火裡的前 %.1f 秒不扣血" % data["grace"])
	await _wait(0.2)
	_check(foe.health.hp == full - damage, "之後扣 %d 血" % damage)
	await _wait(float(data["tick"]))
	_check(foe.health.hp == full - damage * 2, "每 %.1f 秒再扣一次" % data["tick"])
	# 疊兩片火不會加倍。
	FirePatch.light(gm, Vector3(3.5, 0, 0), data["fire_radius"], data["fire_time"], gm.player)
	var before := foe.health.hp
	await _wait(float(data["tick"]) * 2.0)
	_check(before - foe.health.hp == damage * 2, "兩片火疊在一起只算一片（扣了 %d）" % (before - foe.health.hp))
	# 跳起來的時候不扣；被燒倒算放火的人的。
	foe.health.hp = damage
	await _until(func() -> bool: return not foe.is_alive(), 2.0)
	_check(not foe.is_alive() and gm.player.takedowns == 1, "被燒倒算放火的人打倒的")
	# 放火的人自己踩進去也會燒（火盆的火誰都燒），不算任何人的。
	var own := gm.player.health.hp
	_place(gm.player, Vector3(3, 0, 0.5))
	await _wait(1.0)
	_check(gm.player.health.hp < own and gm.player.is_alive(), "放火的人自己踩進去也扣血")
	fire.time_left = 0.05
	await _wait(1.6)
	_check(not is_instance_valid(fire), "燒完自己收掉")

	# 燒不到自己人的火（牌用）：自己踩沒事，對手照燒。
	gm = await _open([], 3)
	foe = gm.characters[1]
	_place(gm.player, Vector3(2, 0, 0))
	_place(foe, Vector3(2, 0, 1))
	full = foe.health.hp
	own = gm.player.health.hp
	FirePatch.light(gm, Vector3(2, 0, 0.5), 2.0, 3.0, gm.player, true)
	await _wait(1.2)
	_check(gm.player.health.hp == own and foe.health.hp < full, "不燒自己人的火：自己沒事、對手扣血")


# ---------- 火盆 ----------

func _test_brazier() -> void:
	var data := RunData.hazard(&"brazier")
	for diameter: float in [WOOD, STONE]:
		var gm := await _open([&"brazier"], 5, diameter)
		var brazier := gm.hazards[0]
		var bowls: Array = brazier.bowls
		_check(bowls.size() == data["count"] and bowls.all(func(bowl: RefCounted) -> bool: return absf(ArenaBounds.wall_gap(bowl.at) - float(data["wall_gap"])) < 0.05), "直徑 %d：%d 個火盆，離牆 %.1f 公尺" % [diameter, bowls.size(), data["wall_gap"]])
		_check(gm.characters.all(func(who: SlimeCharacter) -> bool: return Hazard.deadly_at(get_tree(), who.global_position, 0.5) == null), "直徑 %d：出生點不在火盆上" % diameter)
		var foe := gm.characters[1]
		var inward: Vector3 = ArenaBounds.inward(bowls[0].at)
		# 走路貼著不會倒。
		_place(foe, bowls[0].at + inward * 1.3)
		foe.move_input = Vector2(-inward.x, -inward.z)
		await _frames(40)
		foe.move_input = Vector2.ZERO
		_check(bowls[0].standing and foe.flat_distance_to(bowls[0].at) > 0.9, "直徑 %d：走路撞不倒，火盆會擋路" % diameter)
		# 跳斬的圈碰到就倒，往外推的方向燒。
		_place(foe, bowls[0].at + inward * 4.0)
		await _frames(2)
		foe.slash.release_toward(-inward * 2.6)
		await _until(func() -> bool: return not bowls[0].standing, 2.0)
		var fires: Array = brazier.fires
		_check(not bowls[0].standing and fires.size() == 1 and fires[0].by == foe, "直徑 %d：跳斬的圈碰到火盆就倒，火算他的" % diameter)
		if fires.size() == 1:
			var offset: Vector3 = fires[0].global_position - bowls[0].at
			_check(offset.dot(-inward) > 0.0 and ArenaBounds.contains(fires[0].global_position, 0.5) and is_equal_approx(fires[0].radius, data["fire_radius"]), "直徑 %d：火往倒的方向燒，還在場內，半徑 %.1f" % [diameter, data["fire_radius"]])
		# 被打飛的人撞到也倒，算打飛他的人。
		var flyer := gm.characters[2]
		inward = ArenaBounds.inward(bowls[1].at)
		_place(gm.player, bowls[1].at + inward * 5.0)
		_place(flyer, bowls[1].at + inward * 2.5)
		await _frames(2)
		flyer.receive_hit(gm.player, 1, -inward)
		await _until(func() -> bool: return not bowls[1].standing, 2.0)
		_check(not bowls[1].standing and fires.size() == 2 and fires[1].by == gm.player, "直徑 %d：被打飛的人撞倒火盆，火算打飛他的人" % diameter)
		_check(bowls[2].standing, "直徑 %d：沒碰到的火盆還立著" % diameter)


# ---------- 滾木 ----------

func _test_log() -> void:
	var data := RunData.hazard(&"log")
	for diameter: float in [WOOD, STONE]:
		var gm := await _open([&"log"], 4, diameter)
		var roller := gm.hazards[0]
		var foe := gm.characters[1]
		_check(roller.phase == 0 and roller.sweep_reaches_in(Vector3.ZERO) == INF, "直徑 %d：開場沒有木頭" % diameter)
		roller._clock = float(data["every"]) - float(data["warn"]) - 0.05
		await _until(func() -> bool: return roller.phase == 1, 1.0)
		var way: Vector3 = roller._direction
		var reach: float = roller.sweep_reaches_in(Vector3.ZERO)
		var expected := float(data["warn"]) + (diameter * 0.5 + 0.05) / float(data["speed"])
		_check(roller.rolls == 1 and absf(reach - expected) < 0.15, "直徑 %d：先警示 %.0f 秒，算得出幾秒後掃到場中間（%.2f，應該 %.2f）" % [diameter, data["warn"], reach, expected])
		# 站在地上的被掃到；算好時間跳起來的沒事。
		_place(foe, Vector3.ZERO)
		_place(gm.player, way.rotated(Vector3.UP, PI * 0.5) * 3.0)
		_place(gm.characters[2], -way * 3.0 + way.rotated(Vector3.UP, PI * 0.5) * -3.0)
		var full := foe.health.hp
		var own := gm.player.health.hp
		var jumped := false
		while roller.phase != 0:
			if not jumped and roller.sweep_reaches_in(gm.player.global_position) < 0.25:
				jumped = gm.player.slash.release_toward(way * 0.6)
			await get_tree().process_frame
		await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE, 2.0)
		_check(full - foe.health.hp == data["damage"] and way.dot(foe.global_position) > 2.0, "直徑 %d：站在地上被掃到扣 %d、往前推（推了 %.1f 公尺）" % [diameter, data["damage"], way.dot(foe.global_position)])
		_check(jumped and gm.player.health.hp == own, "直徑 %d：跳起來就過得去" % diameter)
		_check(roller.strikes == 3 and gm.characters.slice(2).all(func(who: SlimeCharacter) -> bool: return who.health.hp < who.health.max_hp), "直徑 %d：整個場地寬都掃得到（站在別處的兩個人也被掃到）" % diameter)
		_check(roller.sweep_reaches_in(Vector3.ZERO) == INF, "直徑 %d：滾過去就沒事了" % diameter)

	# 電腦會跳：三個電腦、滾四根，至少躲掉一半。
	var gm := await _open([&"log"], 4, WOOD)
	var roller := gm.hazards[0]
	for character in gm.characters.slice(1):
		var ai := _ai_of(character)
		ai.process_mode = Node.PROCESS_MODE_INHERIT
		ai._profile.dodge_chance = 1.0
	gm.player.invuln_left = 999.0
	var chances := 0
	for i in 4:
		for character in gm.characters.slice(1):
			character.health.reset()
		roller._clock = float(data["every"]) - float(data["warn"]) - 0.05
		await _until(func() -> bool: return roller.phase == 2, 3.0)
		chances += gm.characters.slice(1).filter(func(who: SlimeCharacter) -> bool: return who.is_alive()).size()
		await _until(func() -> bool: return roller.phase == 0, 6.0)
	_check(roller.strikes * 2 <= chances, "電腦會跳過滾木（%d 人次被掃到 %d 次）" % [chances, roller.strikes])


# ---------- 小擂台 ----------

func _test_ring() -> void:
	var scale: float = RunData.hazard(&"ring")["zone_scale"]
	for diameter: float in [WOOD, STONE]:
		var gm := await _open([&"ring"], 5, diameter)
		var zone := gm.safe_zone
		_check(is_equal_approx(zone.radius, diameter * 0.5 * scale) and zone.center.length() < 0.01 and not zone.has_next, "直徑 %d：開場圈就是場地的 %.1f 倍，在正中間" % [diameter, scale])
		_check(gm.characters.all(func(who: SlimeCharacter) -> bool: return ArenaBounds.oval_contains(zone.center, zone.radius, who.global_position, 1.0)), "直徑 %d：開場每個人都在圈裡" % diameter)
		_check((zone.get_node(^"ZonePlane") as Node3D).visible, "直徑 %d：圈一開場就畫出來" % diameter)
		gm.match_manager.time_left = 20.0
		await _frames(5)
		_check(is_equal_approx(zone.radius, diameter * 0.5 * scale) and zone.seconds_until_shrink() == INF, "直徑 %d：時間過再久也不再縮" % diameter)
		var foe := gm.characters[1]
		var full := foe.health.hp
		_place(foe, Vector3(diameter * 0.5 * scale + 1.5, 0, 0))
		zone.lethal = true
		await _wait(1.2)
		zone.lethal = false
		_check(foe.health.hp < full, "直徑 %d：站在圈外照樣扣血" % diameter)


# ---------- 懸賞 ----------

func _test_bounty() -> void:
	var data := RunData.hazard(&"bounty")
	var gm := await _open([&"bounty"], 5, WOOD)
	var bounty := gm.hazards[0]
	var first: SlimeCharacter = bounty.wearer
	_check(first != null and first != gm.player and is_equal_approx(first.target_pull, data["pull"]), "開場一個對手戴金冠，電腦比較愛打他")
	await _frames(3)
	_check((bounty.get_node(^"Crown") as Node3D).visible and (bounty.get_node(^"Crown") as Node3D).global_position.distance_to(first.global_position) < 4.0, "金冠畫在他頭上")
	var other: SlimeCharacter = gm.characters.filter(func(who: SlimeCharacter) -> bool: return who != gm.player and who != first)[0]
	first.receive_hit(other, 9999, Vector3.RIGHT)
	await _frames(3)
	_check(bounty.wearer == other and first.target_pull == 0.0 and is_equal_approx(other.target_pull, data["pull"]) and bounty.paid == 0, "別的對手打倒他：金冠換到那個人頭上")
	other.receive_hit(gm.player, 9999, Vector3.RIGHT)
	await _frames(3)
	_check(bounty.paid == data["helmets"] and bounty.wearer == null and not (bounty.get_node(^"Crown") as Node3D).visible, "玩家打倒戴金冠的：多拿 %d 個頭盔，懸賞領走了" % data["helmets"])

	gm = await _open([&"bounty"], 5, WOOD)
	bounty = gm.hazards[0]
	first = bounty.wearer
	first.die_in_zone()
	await _frames(3)
	_check(bounty.wearer != null and bounty.wearer != first and bounty.wearer != gm.player and bounty.wearer.is_alive() and bounty.paid == 0, "沒有人打倒他（死在圈外）：金冠換給另一個對手")


# ---------- 牛欄 ----------

func _test_pen() -> void:
	var data := RunData.hazard(&"pen")
	for diameter: float in [WOOD, STONE]:
		var gm := await _open([&"pen"], 4, diameter)
		var pen := gm.hazards[0]
		_check(pen.phase == 0 and pen.sweep_reaches_in(Vector3.ZERO) == INF and not (pen.get_node(^"Bull") as Node3D).visible, "直徑 %d：開場沒有牛" % diameter)
		pen._clock = float(data["every"]) - float(data["warn"]) - 0.05
		await _until(func() -> bool: return pen.phase == 1, 1.0)
		var lane: MoveArea = pen._lane
		var way := lane.direction
		var side := way.rotated(Vector3.UP, PI * 0.5)
		var reach: float = pen.sweep_reaches_in(Vector3.ZERO)
		var expected := float(data["warn"]) + (diameter * 0.5 - 0.8) / float(data["speed"])
		_check(pen.runs == 1 and is_equal_approx(lane.length, diameter) and is_equal_approx(lane.half_width * 2.0, data["width"]) and absf(reach - expected) < 0.15, "直徑 %d：先亮一條貫穿全場、寬 %.0f 公尺的紅條 %.0f 秒（%.2f 秒後到場中間，應該 %.2f）" % [diameter, data["width"], data["warn"], reach, expected])
		_check(pen.sweep_reaches_in(side * 3.0) == INF, "直徑 %d：站在紅條外面不會被撞" % diameter)
		var foe := gm.characters[1]
		_place(foe, side * 0.4)
		_place(gm.characters[2], side * 3.0)
		_place(gm.characters[3], side * -4.0)
		_place(gm.player, lane.origin + way * 4.0)
		var full := foe.health.hp
		var own := gm.player.health.hp
		var jumped := false
		while pen.phase != 0:
			if not jumped and pen.sweep_reaches_in(gm.player.global_position) < 0.25:
				jumped = gm.player.slash.release_toward(way * 0.6)
			await get_tree().process_frame
		await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE, 2.0)
		_check(full - foe.health.hp == data["damage"] and absf(side.dot(foe.global_position)) > 1.5, "直徑 %d：站在紅條裡被牛撞到扣 %d、往旁邊撞飛" % [diameter, data["damage"]])
		_check(jumped and gm.player.health.hp == own, "直徑 %d：跳起來就過得去" % diameter)
		_check(pen.strikes == 1 and gm.characters[2].health.hp == gm.characters[2].health.max_hp, "直徑 %d：紅條外面的人沒事" % diameter)

	# 電腦會躲：三個電腦每趟都被擺在紅條上，放四趟，至少躲掉一半。
	var gm := await _open([&"pen"], 4, WOOD)
	var pen := gm.hazards[0]
	for character in gm.characters.slice(1):
		var ai := _ai_of(character)
		ai.process_mode = Node.PROCESS_MODE_INHERIT
		ai._profile.dodge_chance = 1.0
	gm.player.invuln_left = 999.0
	for i in 4:
		pen._clock = float(data["every"]) - float(data["warn"]) - 0.05
		await _until(func() -> bool: return pen.phase == 1, 3.0)
		for k in 3:
			gm.characters[k + 1].health.reset()
			_place(gm.characters[k + 1], pen._lane.origin + pen._lane.direction * (5.0 + 4.0 * k))
		await _until(func() -> bool: return pen.phase == 0, 6.0)
	_check(pen.strikes <= 6, "電腦會躲牛（12 人次被撞到 %d 次）" % pen.strikes)


func _shot_pen() -> void:
	var gm := await _open([&"pen"], 4, WOOD)
	var pen := gm.hazards[0]
	_place(gm.player, Vector3(2.5, 0, 2.0))
	gm.camera_rig.snap_to_target()
	pen._clock = float(RunData.hazard(&"pen")["every"]) - 0.02
	await _until(func() -> bool: return pen.phase == 2 and pen._along > pen._lane.length * 0.42, 4.0)
	Engine.time_scale = 0.02
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.autotest/onelife-rules/pen_shot.png"))
	Engine.time_scale = 1.0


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


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _place(character: SlimeCharacter, at: Vector3) -> void:
	character.global_position = Vector3(at.x, 0.0, at.z)
	character.velocity = Vector3.ZERO


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()


func _until(done: Callable, limit := 10.0) -> void:
	var left := limit
	while left > 0.0 and not done.call():
		await get_tree().process_frame
		left -= get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[rule2test] PASS %s" % what)
	else:
		_failures.append(what)
		print("[rule2test] FAIL: %s" % what)
