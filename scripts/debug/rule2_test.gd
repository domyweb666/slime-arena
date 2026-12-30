extends Node
## 第二段新規則的測試：火（FirePatch）、火盆、滾木、小擂台、懸賞、牛欄、圍攻。失敗回傳 1。
## godot --headless --fixed-fps 60 --path . res://scenes/debug/Rule2Test.tscn -- --autotest-rule2

const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")
const WOOD := 20.0
const STONE := 24.0
const SHOT_DIR := "res://.uiux/介面重做-2026-12-27/實機/"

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
		await _shots()
		get_tree().quit()
		return
	await _test_fire()
	await _test_brazier()
	await _test_log()
	await _test_ring()
	await _test_bounty()
	await _test_pen()
	await _test_siege()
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


# ---------- 圍攻 ----------

func _test_siege() -> void:
	var data := RunData.hazard(&"siege")
	var entry := RunData.station(&"siege")
	var wave_time: float = data["wave_time"]
	var scale: float = data["damage_scale"]
	var gm := await _open_station(&"siege")
	var siege := gm.hazards[0]
	var foes := gm.characters.slice(1)
	var waves: Array = siege.waves
	var kinds_by_wave: Array = waves.map(func(wave: Array) -> Array: return wave.map(func(foe: SlimeCharacter) -> StringName: return foe.kind.id))
	var listed: Array = entry["waves"].map(func(indexes: Array) -> Array: return indexes.map(func(index: int) -> StringName: return entry["kinds"][index]))
	_check(waves.size() == 3 and kinds_by_wave == listed, "分三波，每一波是誰照資料表（%s）" % [kinds_by_wave])
	await _frames(2)
	var later: Array = waves[1] + waves[2]
	_check(siege.waiting_count() == 4 and later.all(func(foe: SlimeCharacter) -> bool:
		return siege.is_waiting(foe) and not foe.is_in_group(SlimeCharacter.GROUP) and not foe.visual.visible and not ArenaBounds.contains(foe.global_position) and not foe.can_process()
	), "後兩波開場收在場外：看不到、打不到、不會動（帶隊的人也是）")
	_check(waves[0].all(func(foe: SlimeCharacter) -> bool:
		return not siege.is_waiting(foe) and foe.is_in_group(SlimeCharacter.GROUP) and foe.visual.visible and ArenaBounds.contains(foe.global_position)
	), "第一波開場就在場上")
	# 開打前的介紹：帶隊的人還沒進場，不拍他，直接開打。
	var intro := EliteIntro.new()
	intro.setup(gm.characters, gm.camera_rig.camera, "rule2test 圍攻")
	gm.add_child(intro)
	_check(intro.elites.is_empty() and intro.is_queued_for_deletion() and not get_tree().paused and get_viewport().get_camera_3d() == gm.camera_rig.camera, "開打前的介紹不拍還沒進場的帶隊者：不放，直接開打")
	await _frames(2)
	_check(gm.match_manager.survivors().size() == entry["fighters"], "「還剩幾人」把還沒進場的算進去（%d 人）" % gm.match_manager.survivors().size())
	var plain := LeagueData.opponent_stats(entry).slash_damage
	var leader: SlimeCharacter = foes[0]
	var recruit: SlimeCharacter = foes[entry["kinds"].find(&"recruit")]
	var move_damage: int = EliteData.entry(leader.elite_id)["move"]["damage"]
	# 跳斬先照這一站打折（沒寫就是那一大關的，RunMatch.soften_foes），圍攻再乘一次；招式只打圍攻這一折。
	# 自己本來就打折的網手：自己的與站上的取低的那一個（不相乘），圍攻那一折照乘。
	var station_scale := RunData.foe_damage_of(entry)
	var net: SlimeCharacter = foes[entry["kinds"].find(&"net")]
	var net_plain := roundi(plain * minf(net.kind.slash_scale, station_scale))
	_check(recruit.stats.slash_damage == roundi(roundi(plain * station_scale) * scale) and net.stats.slash_damage == roundi(net_plain * scale) and leader.signature.data["damage"] == roundi(move_damage * scale),
		"對手的跳斬照這一站打 %.1f 折、圍攻再打 %.1f 折，招式只打圍攻那一折（新兵 %d、網手 %d、帶隊的人的招式 %d）" % [station_scale * 10.0, scale * 10.0, recruit.stats.slash_damage, net.stats.slash_damage, leader.signature.data["damage"]])
	print("[rule2test] 圍攻站每個對手的跳斬：%s" % [foes.map(func(foe: SlimeCharacter) -> String: return "%s %d" % [foe.kind.id, foe.stats.slash_damage])])
	var overlay := gm.hud.find_child("WorldOverlay", true, false) as WorldOverlay
	var arrows := gm.hud.find_child("EdgeArrows", true, false) as EdgeArrows
	_check(overlay._shown_others().all(func(who: SlimeCharacter) -> bool: return not siege.is_waiting(who)) and arrows.arrows.all(func(arrow: Dictionary) -> bool: return not siege.is_waiting(arrow["character"])), "還沒進場的人沒有名牌、畫面邊也沒有箭頭指他")

	# 時間到：先預告，再從預告的那一邊進來。
	_place(gm.player, Vector3.ZERO)
	siege._clock = wave_time - siege.WARN - 0.05
	await _until(func() -> bool: return siege.phase == 1, 1.0)
	_check(siege.phase == 1 and siege.waiting_count() == 4 and absf(siege._warn_left - siege.WARN) < 0.1, "上一波進場後第 %.0f 秒開始預告（%.0f 秒後進場），這時人還沒進來" % [wave_time - siege.WARN, siege.WARN])
	var door: Vector3 = ArenaBounds.rim(siege.GATES[siege.gate])
	await _until(func() -> bool: return siege.entered == 2, siege.WARN + 0.5)
	var second: Array = waves[1]
	_check(siege.entered == 2 and siege.waiting_count() == 2 and second.all(func(foe: SlimeCharacter) -> bool:
		return foe.is_in_group(SlimeCharacter.GROUP) and foe.visual.visible and foe.can_process() and ArenaBounds.contains(foe.global_position) and foe.flat_distance_to(door) < 3.0
	), "預告完第二波站在預告的那一邊牆腳，看得到、會動")
	_check(second.all(func(foe: SlimeCharacter) -> bool: return foe.is_invulnerable()) and second[0].flat_distance_to(second[1].global_position) > 1.2, "剛進場打不到，兩個人不疊在一起")
	await _wait(float(data["enter_safe"]) + 0.1)
	_check(second.all(func(foe: SlimeCharacter) -> bool: return not foe.is_invulnerable()), "過了 %.0f 秒就打得到" % data["enter_safe"])
	_check(siege.phase == 0 and siege._clock < 2.0, "進場後重新算下一波的時間")

	# 場上的都倒了：不用等時間，下一波馬上預告。打光場上的人還沒贏。
	for foe: SlimeCharacter in waves[0] + waves[1]:
		foe.receive_hit(gm.player, 9999, Vector3.RIGHT)
	await _frames(3)
	_check(siege.phase == 1 and gm.match_manager.is_running() and gm.match_manager.survivors().size() == 3, "場上的對手都倒了：馬上預告下一波，比賽還沒結束（還剩 %d 人）" % gm.match_manager.survivors().size())
	await _until(func() -> bool: return siege.entered == 3, siege.WARN + 0.5)
	_check(siege.entered == 3 and siege.waiting_count() == 0 and siege.phase == 2 and leader.visual.visible and leader.can_process(), "第三波（帶隊的人）進場，後面沒有人了")
	await _wait(float(data["enter_safe"]) + 0.1)
	for foe: SlimeCharacter in waves[2]:
		foe.receive_hit(gm.player, 9999, Vector3.RIGHT)
	await _frames(3)
	_check(not gm.match_manager.is_running() and gm.match_manager.winner == gm.player, "三波都打完才算贏")

	# 進場的地方已經在圈外：剛進場的人走進圈裡之前不扣血，一直站在外面就照扣。
	gm = await _open_station(&"siege")
	siege = gm.hazards[0]
	waves = siege.waves
	var zone := gm.safe_zone
	zone.hold_at(0.4)
	_place(gm.player, zone.center)
	siege._clock = wave_time - 0.05
	await _until(func() -> bool: return siege.entered == 2, siege.WARN + 1.0)
	second = waves[1]
	var outsider: SlimeCharacter = waves[0][0]
	_place(outsider, second[0].global_position + ArenaBounds.inward(second[0].global_position) * 1.5)
	_check(second.all(func(foe: SlimeCharacter) -> bool: return not zone.is_inside(foe.global_position)) and not zone.is_inside(outsider.global_position), "（圈縮小了，進場的地方在圈外）")
	zone.lethal = true
	await _wait(1.5)
	_check(second.all(func(foe: SlimeCharacter) -> bool: return foe.health.hp == foe.health.max_hp) and outsider.health.hp < outsider.health.max_hp, "剛進場的人在圈外不扣血，原本就在場上的人照扣")
	await _wait(siege.WALK_IN_TIME)
	zone.lethal = false
	_check(second.all(func(foe: SlimeCharacter) -> bool: return foe.health.hp < foe.health.max_hp), "進場 %.0f 秒還站在圈外就照扣" % siege.WALK_IN_TIME)

	# 進場的電腦會自己走進來打人；同時出手最多兩個。
	gm = await _open_station(&"siege")
	siege = gm.hazards[0]
	waves = siege.waves
	for foe: SlimeCharacter in waves[0]:
		foe.receive_hit(gm.player, 9999, Vector3.RIGHT)
	_place(gm.player, Vector3.ZERO)
	gm.player.health.max_hp = 9999
	gm.player.health.hp = 9999
	for foe in gm.characters.slice(1):
		_ai_of(foe).process_mode = Node.PROCESS_MODE_INHERIT
	var attackers: Dictionary[SlimeCharacter, bool] = {}
	var most_busy := [0]
	var on_slash := func(who: SlimeCharacter, _at: Vector3) -> void: attackers[who] = true
	GameEvents.slash_started.connect(on_slash)
	await _until(func() -> bool: return siege.entered == 2, siege.WARN + 1.0)
	second = waves[1]
	var from: Array = second.map(func(foe: SlimeCharacter) -> Vector3: return foe.global_position)
	var left := 12.0
	while left > 0.0 and not second.any(func(foe: SlimeCharacter) -> bool: return attackers.has(foe)):
		await get_tree().process_frame
		left -= get_process_delta_time()
		most_busy[0] = maxi(most_busy[0], gm.characters.slice(1).filter(func(foe: SlimeCharacter) -> bool: return foe.is_alive() and (foe.slash.is_aiming or foe.slash.is_casting())).size())
	GameEvents.slash_started.disconnect(on_slash)
	# 盾兵平常舉著盾、同隊又要輪流，12 秒內不一定兩個都輪得到：有一個出手就算。
	_check(second.any(func(foe: SlimeCharacter) -> bool: return attackers.has(foe)), "進場的電腦會自己過來出手")
	_check(second[0].flat_distance_to(from[0]) > 2.0 or second[1].flat_distance_to(from[1]) > 2.0, "進場的電腦會從牆邊走進來")
	_check(most_busy[0] <= TeamTurns.ATTACKERS, "同時出手最多 %d 個人（最多看到 %d 個）" % [TeamTurns.ATTACKERS, most_busy[0]])
	RunProgress.playing = false
	RunProgress.forget()


# ---------- 截圖（--rule2-shot，要開視窗跑：--resolution 1280x720） ----------

func _shots() -> void:
	await _shot_pen()
	await _shot_log()
	await _shot_brazier()
	await _shot_ring()
	await _shot_bounty()
	await _shot_siege()
	RunProgress.playing = false
	RunProgress.forget()


func _shot_pen() -> void:
	var data := RunData.hazard(&"pen")
	var gm := await _open([&"pen"], 4, WOOD)
	var pen := gm.hazards[0]
	pen._clock = float(data["every"]) - float(data["warn"]) - 0.02
	await _until(func() -> bool: return pen.phase == 1, 2.0)
	var lane: MoveArea = pen._lane
	var side := lane.direction.rotated(Vector3.UP, PI * 0.5)
	# 影子往畫面右下伸：自己站在另一邊，牛的影子才不會被自己擋住。
	if side.dot(DropShadow.DIRECTION) > 0.0:
		side = -side
	# 自己站在門前面的紅條旁邊：門、紅條、牛跟人一起入鏡，比得出大小。
	_place(gm.player, lane.origin + lane.direction * 5.0 + side * 2.2)
	_place(gm.characters[1], lane.origin + lane.direction * 8.0 - side * 2.4)
	gm.camera_rig.snap_to_target()
	await _wait(float(data["warn"]) * 0.6)
	await _snap("牛欄-預告")
	# 牛剛出門就拍：離自己還有幾公尺，不會疊在一起。
	await _until(func() -> bool: return pen.phase == 2 and pen._along > 2.0, 4.0)
	await _snap("牛欄")


func _shot_log() -> void:
	var data := RunData.hazard(&"log")
	var gm := await _open([&"log"], 4, WOOD)
	var roller := gm.hazards[0]
	roller._clock = float(data["every"]) - float(data["warn"]) - 0.02
	await _until(func() -> bool: return roller.phase == 1, 2.0)
	var way: Vector3 = roller._direction
	_place(gm.player, -way * 4.0)
	_place(gm.characters[1], -way * 2.0 + way.rotated(Vector3.UP, PI * 0.5) * 3.0)
	gm.camera_rig.snap_to_target()
	await _wait(float(data["warn"]) * 0.6)
	await _snap("滾木-預告")
	await _until(func() -> bool: return roller.phase == 2 and roller._along > -7.0, 4.0)
	await _snap("滾木")


func _shot_brazier() -> void:
	var gm := await _open([&"brazier"], 5, WOOD)
	var brazier := gm.hazards[0]
	var bowls: Array = brazier.bowls
	var inward: Vector3 = ArenaBounds.inward(bowls[0].at)
	# 自己站在火盆旁邊（畫面左邊），不擋住火盆與火。
	var beside := inward.rotated(Vector3.UP, PI * 0.5)
	_place(gm.player, bowls[0].at + inward * 2.0 + beside * 4.0)
	gm.camera_rig.snap_to_target()
	await _frames(3)
	await _snap("火盆")
	gm.player.slash.release_toward(bowls[0].at + inward * 1.2 - gm.player.global_position)
	await _until(func() -> bool: return not bowls[0].standing, 2.0)
	await _until(func() -> bool: return gm.player.state == SlimeCharacter.State.FREE, 2.0)
	_place(gm.player, bowls[0].at + inward * 2.0 + beside * 4.5)
	await _wait(0.6)
	await _snap("火盆-倒了")


func _shot_ring() -> void:
	var gm := await _open([&"ring"], 5, WOOD)
	gm.camera_rig.snap_to_target()
	await _wait(0.5)
	await _snap("小擂台")


func _shot_bounty() -> void:
	var gm := await _open([&"bounty"], 5, WOOD)
	var bounty := gm.hazards[0]
	var wearer: SlimeCharacter = bounty.wearer
	var inward := ArenaBounds.inward(wearer.global_position)
	_place(gm.player, wearer.global_position + inward * 1.5 + inward.rotated(Vector3.UP, PI * 0.5) * 3.5)
	gm.camera_rig.snap_to_target()
	await _wait(0.5)
	await _snap("懸賞")


func _shot_siege() -> void:
	var data := RunData.hazard(&"siege")
	var gm := await _open_station(&"siege")
	var siege := gm.hazards[0]
	siege._clock = float(data["wave_time"]) - siege.WARN - 0.02
	await _until(func() -> bool: return siege.phase == 1, 2.0)
	var way: Vector3 = siege.GATES[siege.gate]
	var side := way.rotated(Vector3.UP, PI * 0.5)
	# 自己站在那一邊前面幾公尺：牆腳的紅色、進來的人一起入鏡。
	_place(gm.player, ArenaBounds.rim(way, 6.0) + side * 2.5)
	_place(gm.characters[3], ArenaBounds.rim(way, 8.5) - side * 3.0)
	gm.camera_rig.snap_to_target()
	await _wait(siege.WARN * 0.6)
	await _snap("圍攻-預告")
	await _until(func() -> bool: return siege.entered == 2, siege.WARN)
	# 剛進場打不到的那 1 秒身體會閃，等閃完再拍。
	await _wait(float(data["enter_safe"]) + 0.2)
	await _snap("圍攻-進場")
	# 自己在場中間，下一波的預告：看得到哪一邊有人要來嗎。
	_place(gm.player, Vector3.ZERO)
	gm.camera_rig.snap_to_target()
	siege._clock = float(data["wave_time"]) - siege.WARN - 0.02
	await _until(func() -> bool: return siege.phase == 1, 2.0)
	await _wait(siege.WARN * 0.6)
	await _snap("圍攻-預告-場中間")


## 這一刻的畫面存成 .uiux/…/實機/規則-<名字>-窄.png（19.5:9 是「寬」）。先把時間放到幾乎停住，畫出來的才是這一刻。
func _snap(shot: String) -> void:
	Engine.time_scale = 0.02
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var ratio := "寬" if SafeArea.canvas_size.x > 1400.0 else "窄"
	var path := ProjectSettings.globalize_path("%s規則-%s-%s.png" % [SHOT_DIR, shot, ratio])
	var error := get_viewport().get_texture().get_image().save_png(path)
	assert(error == OK, "[rule2test] 存不了截圖：%s（%d）" % [path, error])
	print("[rule2test] 截圖 %s" % path)
	Engine.time_scale = 1.0


# ---------- 工具 ----------

func _open(hazards: Array[StringName], fighters: int, diameter := 16.0) -> GameManager:
	var rules := MatchRules.create(fighters, 0, diameter, 1, MatchRules.MIN_FIGHTERS)
	rules.hazards = hazards
	rules.zone_time_scale = 0.3
	rules.classic_pickups = false
	return await _open_rules(rules)


## 直接開「打進羅馬」的某一站（從頭的一趟，只在記憶體裡指定正在打這一站，不照路線走）。
func _open_station(id: StringName) -> GameManager:
	# 上一場打完存的那份是硬指定的站，照路線對不上：先刪掉，才不會被當成壞檔。
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	run.station = id
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	return await _open_rules(RunData.match_rules(RunData.station(id)))


func _open_rules(rules: MatchRules) -> GameManager:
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
