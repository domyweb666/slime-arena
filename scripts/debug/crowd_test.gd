extends Node
## 觀眾丟東西的測試（正常遊玩不會載入）：每種加歡呼的時機、只有玩家算、滿了歸零、落點、三樣東西、算誰的、電腦怎麼搶與繞。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/CrowdTest.tscn -- --autotest-crowd
## 截圖：不加 --headless，改成 -- --autotest-crowd --crowd-shots=16x9，存到 .autotest/crowd/<名字>_*.png。
## 量一場丟幾樣：-- --crowd-measure --sim --sim-run=sand --sim-matches=100（其他 --sim 參數照 sim.gd）。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-crowd"
const MEASURE_FLAG := "--crowd-measure"
const SHOTS_FLAG := "--crowd-shots="
const MATCH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/crowd/"


## 場中間一塊不能踩的圓。
class SpyHazard:
	extends Hazard

	func is_deadly_at(point: Vector3, margin: float) -> bool:
		return Vector2(point.x, point.z).length() < 2.25 + margin

	func push_away_from(point: Vector3) -> Vector3:
		var away := Vector3(point.x, 0.0, point.z)
		return away.normalized() if away.length() > 0.01 else Vector3.RIGHT


var _passes := 0
var _failures := 0
var _gm: GameManager
var _me: SlimeCharacter
var _foes: Array[SlimeCharacter] = []
# 量測
var _matches := 0
var _drops: Dictionary[int, int] = {}
var _fills := 0
var _taken := {}
var _bursts := {}


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not FLAG in arguments and not MEASURE_FLAG in arguments:
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	if MEASURE_FLAG in arguments:
		_measure.call_deferred()
		return
	for argument in arguments:
		if argument.begins_with(SHOTS_FLAG):
			_shoot.call_deferred(argument.trim_prefix(SHOTS_FLAG))
			return
	_run.call_deferred()


func _run() -> void:
	await _test_cheer()
	await _test_places()
	await _test_pickups()
	await _test_barrel()
	await _test_ai()
	await _test_off()
	print("===== CrowdTest：過 %d、沒過 %d =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 測試 ----------

func _test_cheer() -> void:
	await _open(4)
	var crowd := _gm.crowd
	var fills := [0]
	crowd.filled.connect(func() -> void: fills[0] += 1)

	_place(_foes[0], Vector3(6.6, 0, 0))
	_foes[0].receive_hit(_me, 1, Vector3.RIGHT)
	await _free(_foes[0])
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_WALL), "砸人上牆加一次，一次擊飛只算一下（%.2f）" % crowd.cheer)
	crowd.cheer = 0.0
	_place(_foes[0], Vector3(6.6, 0, 0))
	_foes[0].receive_hit(_foes[1], 1, Vector3.RIGHT)
	await _free(_foes[0])
	_check(crowd.cheer == 0.0, "別人砸上牆不算")

	_settle()
	GameEvents.slash_landed.emit(_me, _me.global_position, [_foes[0]], 0)
	_check(crowd.cheer == 0.0, "只砸中一個不加")
	GameEvents.slash_landed.emit(_me, _me.global_position, [_foes[0], _foes[1]], 0)
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_EXTRA_VICTIM), "一次砸中兩個加一份")
	crowd.cheer = -1.0
	GameEvents.slash_landed.emit(_me, _me.global_position, [_foes[0], _foes[1], _foes[2]], 0)
	_check(is_equal_approx(crowd.cheer + 1.0, CrowdDirector.CHEER_EXTRA_VICTIM * 2.0), "砸中三個加兩份")
	crowd.cheer = 0.0
	GameEvents.slash_landed.emit(_foes[0], Vector3.ZERO, [_me, _foes[1]], 0)
	_check(crowd.cheer == 0.0, "別人砸中兩個不算")

	_foes[0].receive_crash(_me, _foes[1], Vector3.FORWARD, 1)
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_CRASH), "砸飛的人撞到人會加")
	crowd.cheer = 0.0
	_settle()
	_foes[0].receive_crash(_foes[1], _foes[2], Vector3.FORWARD, 1)
	_check(crowd.cheer == 0.0, "別人的撞人不算")

	_settle()
	_place(_me, Vector3(5, 0, 0))
	_gm.safe_zone.process_mode = Node.PROCESS_MODE_DISABLED
	var whole := _gm.safe_zone.radius
	_gm.safe_zone.radius = 3.0
	await _frames(3)
	GameEvents.slash_landed.emit(_me, Vector3(5, 0, 0), [_foes[0]], 0)
	_check(crowd.cheer == 0.0, "人還在圈外砸中不算回來")
	_place(_me, Vector3.ZERO)
	await _frames(30)
	GameEvents.slash_landed.emit(_me, Vector3.ZERO, [_foes[0]], 0)
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_COMEBACK), "圈外回來 3 秒內砸中會加")
	GameEvents.slash_landed.emit(_me, Vector3.ZERO, [_foes[0]], 0)
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_COMEBACK), "回來一次只算一次")
	crowd.cheer = 0.0
	_place(_me, Vector3(5, 0, 0))
	await _frames(3)
	_place(_me, Vector3.ZERO)
	await _frames(190)
	GameEvents.slash_landed.emit(_me, Vector3.ZERO, [_foes[0]], 0)
	_check(crowd.cheer == 0.0, "回來超過 3 秒就不算")
	_gm.safe_zone.radius = whole

	_kill(_foes[0], _foes[1])
	_check(crowd.cheer == 0.0, "別人打倒人不算")
	_kill(_foes[1], _me)
	_check(is_equal_approx(crowd.cheer, CrowdDirector.CHEER_KILL), "打倒人會加")
	crowd.cheer = 0.8
	crowd.add_cheer(0.2)
	_check(crowd.cheer == 0.0 and fills[0] == 1, "滿 1 就歸零、通知一次")
	await _frames(2)
	_check(crowd.stands.strength() > 0.0 and (_gm.hud.find_child("CrowdMeter", true, false) as CrowdMeter).is_flashing(), "滿了：看台跳起來、歡呼條閃")
	await _frames(100)
	_check(_items().is_empty(), "還沒到 2 秒，東西還沒丟")
	await _frames(25)
	_check(_items().size() == 1 and not _items()[0].is_ready_to_use(), "2 秒後從看台丟一樣，先在空中")
	var item := _items()[0]
	_check(item._shadow.visible and Vector2(item._shadow.global_position.x - item.global_position.x, item._shadow.global_position.z - item.global_position.z).length() < 0.05 and not ArenaBounds.contains(item._body.global_position, 0.0) and item._body.global_position.y > 2.0, "落點先有影子，東西從牆外的看台飛來")
	await _frames(60)
	_check(item.is_ready_to_use() and item._body.global_position.distance_to(item.global_position) < 0.3, "落在影子上")


func _test_places() -> void:
	await _open(4)
	var spy := SpyHazard.new()
	spy.add_to_group(Hazard.GROUP)
	_gm.add_child(spy)
	_gm.safe_zone.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.radius = 6.5
	_place(_me, Vector3(3.5, 0, 0))
	_place(_foes[0], Vector3(4, 0, 3.5))
	var good := true
	var near := 0
	for i in 400:
		var at := _gm.crowd.pick_point()
		good = good and ArenaBounds.oval_contains(_gm.safe_zone.center, 6.5, at, 0.95) and not spy.is_deadly_at(at, 0.95)
		var gap := _me.flat_distance_to(at)
		near += int(gap >= 2.99 and gap <= 6.01 and _foes[0].flat_distance_to(at) >= 1.29)
	_check(good, "落點都在圈內、避開洞")
	_check(near >= 396, "落點離玩家 3～6 公尺、不壓在人身上（%d／400）" % near)
	for diameter: int in [16, 20, 24, 28]:
		await _open(4, diameter)
		var from := _gm.crowd._stand_behind(Vector3(1, 0, 2))
		_check(_gm.crowd.stands.block_count() >= 4 and _gm.crowd.stands._blocks.is_empty() and not ArenaBounds.contains(from), "直徑 %d：觀眾 %d 塊，每個人各跳各的；從牆外丟" % [diameter, _gm.crowd.stands.block_count()])


func _test_pickups() -> void:
	await _open(4)
	var most := _me.health.max_hp
	var item := _put_item(&"chicken", _me.global_position)
	await _frames(5)
	_check(not is_instance_valid(item) and _items().is_empty() and _me.health.hp == most, "滿血碰到雞腿也吃掉：雞腿消失，血不超過上限（%d／%d）" % [_me.health.hp, most])
	_me.health.hp = 20
	_place(_me, Vector3(-4, 0, 3))
	item = _put_item(&"chicken", Vector3(-4, 0, -3))
	await _frames(3)
	_check(is_instance_valid(item) and item._ring != null and item._ring.material.get_shader_parameter(&"ring_color") == FlatPalette.GOLD, "沒碰到的雞腿留著，腳下是金圈")
	_place(_me, item.global_position)
	await _frames(3)
	_check(not is_instance_valid(item) and _me.health.hp == 20 + roundi(most * 0.25), "雞腿：回血量上限的 25%%（%d）" % _me.health.hp)
	_foes[0].health.hp = _foes[0].health.max_hp - 5
	_put_item(&"chicken", _foes[0].global_position)
	await _frames(3)
	_check(_foes[0].health.hp == _foes[0].health.max_hp, "電腦也撿得到，不會補超過上限")

	_put_item(&"drum", _me.global_position)
	await _frames(3)
	var stick := _gm.hud.aim_stick
	_check(_me.slash.free_left == 3 and _items().is_empty(), "戰鼓：三次不用等")
	var jumps := 0
	var shown := true
	for i in 4:
		_me.slash.cooldown_left = 99.0
		await _frames(2)
		if i < 3:
			shown = shown and stick.cooldown_ratio == 0.0 and stick.charge_slots == 3 and stick.charges == 3 - i
		if not _me.slash.release_toward(Vector3(0.3, 0, 0)):
			break
		jumps += 1
		await _free(_me)
	await _frames(2)
	_check(jumps == 3, "剛好連跳三次（%d）" % jumps)
	_check(shown and stick.cooldown_ratio > 0.0 and stick.charge_slots == _me.stats.slash_charges, "跳斬鈕看得出還剩幾下，用完變回冷卻")

	item = _put_item(&"drum", Vector3(0, 0, -5))
	item._age = 14.8
	await _frames(20)
	_check(not is_instance_valid(item), "15 秒沒人撿就收掉")


func _test_barrel() -> void:
	await _open(4)
	var barrel := _put_item(&"barrel", Vector3.ZERO)
	_place(_me, Vector3(-3, 0, 0))
	await _frames(3)
	_check(barrel._ring == null, "木桶沒有金圈")
	var hands := _gm._find_player_controller(_me)
	hands.process_mode = Node.PROCESS_MODE_DISABLED
	_me.move_input = Vector2.RIGHT
	await _frames(90)
	_me.move_input = Vector2.ZERO
	hands.process_mode = Node.PROCESS_MODE_INHERIT
	_check(absf(_me.global_position.x + 1.05) < 0.1 and is_instance_valid(barrel), "木桶擋路，走路碰到不會炸（停在 %.2f）" % _me.global_position.x)

	_place(_me, Vector3(-4, 0, 0))
	_place(_foes[0], Vector3(2.4, 0, 0))
	_place(_foes[1], Vector3(0, 0, 6))
	await _frames(2)
	var got: Array = []
	var note := func(by: SlimeCharacter, victims: Array[SlimeCharacter]) -> void: got.assign([by, victims.duplicate()])
	barrel.burst.connect(note)
	var hp := _foes[0].health.hp
	_me.slash.reset()
	_me.slash.release_toward(Vector3(2.8, 0, 0))
	await _until(func() -> bool: return not got.is_empty())
	_check(got == [_me, [_foes[0]] as Array[SlimeCharacter]] and _foes[0].health.hp <= hp - 45 and _me.health.hp == _me.health.max_hp, "砸木桶：炸到旁邊的人扣 45，算砸的人，自己沒事")
	await _frames(3)
	_check(get_tree().get_nodes_in_group(Hazard.GROUP).is_empty(), "炸完不佔地")

	_settle()
	got.clear()
	# 從很低開始，才不會加滿歸零看不出來。
	_gm.crowd.cheer = -50.0
	barrel = _put_item(&"barrel", Vector3.ZERO)
	barrel.burst.connect(note)
	_place(_me, Vector3(-6, 0, 0))
	_place(_foes[0], Vector3(-2, 0, 0))
	_place(_foes[1], Vector3(1.6, 0, 1.2))
	await _frames(3)
	_foes[1].health.hp = 30
	hp = _foes[0].health.hp
	var kills := _me.takedowns
	_foes[0].receive_hit(_me, 1, Vector3.RIGHT)
	await _until(func() -> bool: return not got.is_empty())
	_check(got[0] == _me and _foes[0] in got[1] and _foes[0].health.hp == hp - 46, "把人砸飛去撞木桶：炸了，算玩家的，撞的人也扣 45")
	_check(not _foes[1].is_alive() and _me.takedowns == kills + 1 and _gm.crowd.cheer >= CrowdDirector.CHEER_KILL - 50.0, "木桶炸倒的人算玩家打倒的")

	_settle()
	got.clear()
	barrel = _put_item(&"barrel", Vector3.ZERO)
	barrel.burst.connect(note)
	_place(_me, Vector3(-2, 0, 0))
	_place(_foes[0], Vector3(-6, 0, 0))
	await _frames(3)
	_me.receive_hit(_foes[0], 1, Vector3.RIGHT)
	await _until(func() -> bool: return not got.is_empty())
	_check(got[0] == _foes[0] and _me.health.hp == _me.health.max_hp - 46, "玩家被砸去撞木桶：算砸他的人，玩家扣 45")

	_settle()
	got.clear()
	barrel = _put_item(&"barrel", Vector3.ZERO)
	barrel.burst.connect(note)
	_place(_me, Vector3(-2, 0, 0))
	_place(_foes[0], Vector3(6, 0, 3))
	await _frames(3)
	_me.push_away(Vector3.RIGHT, 4.0)
	await _until(func() -> bool: return not got.is_empty())
	_check(got[0] == null and _me.health.hp == _me.health.max_hp - 45, "不是被人打飛去撞的：不算任何人的")

	_settle()
	got.clear()
	_place(_me, Vector3(0.2, 0, 0))
	barrel = _put_item(&"barrel", Vector3.ZERO)
	await _frames(40)
	_check(is_instance_valid(barrel) and not barrel._collider.disabled and _me.flat_distance_to(Vector3.ZERO) >= 0.99, "剛好掉在人身上：把人推到旁邊，不會卡在一起")
	_place(_me, Vector3(0.0, 0, 1.1))
	await _frames(10)
	_me.receive_hit(_foes[0], 1, Vector3.BACK)
	await _free(_me)
	_check(is_instance_valid(barrel), "貼著木桶被往外打飛，不會誤炸")


func _test_ai() -> void:
	# 只能走路：每次站在木桶正對面，看走不走得過去。每次重開，才不會碰到縮圈；打法用沒特色的（穩健的會守在場中間不過去）。
	var ai: AIController
	var arrived := 0
	for i in 8:
		await _open(3)
		ai = _ai_of(_foes[0])
		ai._profile = AIProfile.new()
		_foes[1].process_mode = Node.PROCESS_MODE_DISABLED
		_place(_foes[1], Vector3(0, 0, 7.0) if i % 4 != 2 else Vector3(7.0, 0, 0))
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)
		var barrel := _put_item(&"barrel", Vector3.ZERO)
		_place(_foes[0], side * 2.5)
		_place(_me, side * -7.0)
		_foes[0].slash.cooldown_left = 99.0
		ai.process_mode = Node.PROCESS_MODE_INHERIT
		var crossed := false
		for frame in 360:
			await get_tree().process_frame
			_foes[0].slash.cooldown_left = 99.0
			if _foes[0].global_position.dot(side) < -0.8:
				crossed = true
				break
		arrived += int(crossed)
		if not crossed:
			print("[crowdtest] 沒繞過去：方向 %d，停在 %s" % [i, _foes[0].global_position])
		_ai_off(_foes[0])
		if is_instance_valid(barrel):
			barrel.free()
		await _frames(1)
	_check(arrived == 8, "電腦繞得過木桶，沒卡住（%d／8）" % arrived)

	# 遠的一定去撿，玩家旁邊的只有一部分會搶。
	_place(_me, Vector3(-7, 0, 0))
	_place(_foes[0], Vector3(6, 0, 3))
	_foes[0].health.hp = 30
	var chicken := _put_item(&"chicken", Vector3(3, 0, 0))
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	for frame in 400:
		await get_tree().process_frame
		_foes[0].slash.cooldown_left = 99.0
		if not is_instance_valid(chicken):
			break
	_check(_foes[0].health.hp > 30, "電腦受傷會去撿雞腿")
	_ai_off(_foes[0])
	var brave := 0
	for i in 400:
		var drum := CrowdDrop.create(&"drum", _gm)
		brave += int(_gm.crowd._dares(ai, drum))
		_gm.crowd._bold.clear()
		drum.free()
	_check(brave > 100 and brave < 180, "玩家在旁邊時只有一部分會搶（%d／400）" % brave)

	# 玩家站在木桶旁邊：電腦偶爾會去砸桶子，不是每次。
	var used := 0
	for i in 40:
		var barrel := _put_item(&"barrel", Vector3.ZERO)
		_settle()
		_place(_me, Vector3(-1.8, 0, 0))
		_place(_foes[0], Vector3(4, 0, 0))
		_foes[0].slash.reset()
		await _frames(1)
		_gm.crowd._barrel_wait[ai] = 0.0
		var near: Array[CrowdDrop] = [barrel]
		if _gm.crowd._use_barrel(ai, _foes[0], near, 0.0):
			used += 1
			if used == 1:
				await _until(func() -> bool: return _items().is_empty())
				_check(_me.health.hp <= _me.health.max_hp - 45, "電腦砸木桶炸到玩家")
		if is_instance_valid(barrel):
			barrel.free()
		_foes[0].slash.reset()
	_check(used >= 2 and used <= 22, "電腦偶爾會利用木桶（%d／40）" % used)

	# 真的打一陣子：三樣東西一直補，電腦不會卡死，也沒有腳本錯誤。
	await _open(5)
	for foe in _foes:
		foe.health.max_hp = 100000
		foe.health.reset()
		_ai_of(foe).process_mode = Node.PROCESS_MODE_INHERIT
	_me.health.max_hp = 100000
	_me.health.reset()
	var stuck: Dictionary[SlimeCharacter, int] = {}
	var worst := 0
	var jumps := [0]
	var count_jump := func(_who: SlimeCharacter, _at: Vector3) -> void: jumps[0] += 1
	GameEvents.slash_started.connect(count_jump)
	for frame in 60 * 40:
		if frame % 180 == 0:
			_put_item(RunData.DROPS[(frame / 180) % 3]["id"], _gm.crowd.pick_point())
		await get_tree().process_frame
		for foe in _foes:
			var blocked: bool = foe.state == SlimeCharacter.State.FREE and foe.move_input.length() > 0.5 and foe.velocity.length() < 0.3
			stuck[foe] = stuck.get(foe, 0) + 1 if blocked else 0
			worst = maxi(worst, stuck[foe])
	GameEvents.slash_started.disconnect(count_jump)
	_check(worst < 60 and jumps[0] > 20, "四個電腦打 40 秒（跳了 %d 次），想走卻走不動最長 %.2f 秒" % [jumps[0], worst / 60.0])


func _test_off() -> void:
	await _open(4, 16, false)
	_check(_gm.crowd == null and _gm.hud.find_child("CrowdMeter", true, false) == null, "其他玩法沒有觀眾丟東西，也沒有歡呼條")
	await _open(3)
	_gm.match_manager.state = MatchManager.State.SUDDEN_DEATH
	_gm.crowd.add_cheer(0.9)
	_check(_gm.crowd.cheer == 0.0, "突然死亡時不加歡呼")


# ---------- 截圖 ----------

func _shoot(tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	for diameter: int in [16, 20, 24, 28]:
		await _open(4, diameter)
		_place(_me, Vector3(0, 0, -ArenaBounds.half.y * 0.45))
		await _wait(2.0)
		await _save("%s_看台%d_平常" % [tag, diameter])
		_gm.crowd.add_cheer(1.0)
		await _wait(0.45)
		await _save("%s_看台%d_歡呼" % [tag, diameter])
		if diameter == 16:
			await _wait(1.55 + 0.45)
			await _save(tag + "_丟進來")
	await _open(4)
	_place(_me, Vector3(0, 0, 2.5))
	for i in 3:
		_place(_foes[i], Vector3(-3.0 + 3.0 * i, 0, -4))
	_put_item(&"chicken", Vector3(-3.0, 0, -1))
	_put_item(&"barrel", Vector3(0.9, 0, -1.6))
	_put_item(&"drum", Vector3(3.0, 0, -1))
	_gm.crowd.add_cheer(0.6)
	await _wait(1.6)
	await _save(tag + "_三樣東西")
	_place(_me, Vector3(3.0, 0, -1))
	await _wait(0.3)
	_me.slash.cooldown_left = 99.0
	_me.slash.release_toward(Vector3(-1.2, 0, 0.6))
	await _wait(0.95)
	await _save(tag + "_戰鼓用掉一下")
	await _wait(0.6)
	await _save(tag + "_木桶炸完")
	# 人站到畫面上緣，看歡呼條會不會擋名字。
	await _open(4)
	_gm.crowd.add_cheer(0.6)
	for i in 3:
		_place(_foes[i], Vector3(0.6 + 1.7 * i, 0, -7.0))
	_place(_me, Vector3(0, 0, 1))
	await _wait(1.6)
	await _save(tag + "_人在上緣")
	get_tree().quit()


func _save(shot: String) -> void:
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOT_DIR + shot + ".png"))


# ---------- 量測 ----------

func _measure() -> void:
	get_tree().node_added.connect(func(node: Node) -> void:
		if not node is CrowdDirector:
			return
		var crowd := node as CrowdDirector
		var count := [0]
		crowd.filled.connect(func() -> void: _fills += 1)
		crowd.dropped.connect(func(item: CrowdDrop) -> void:
			count[0] += 1
			item.taken.connect(func(by: SlimeCharacter) -> void: _note(_taken, "%s_%s" % [item.id, "玩家" if by == crowd._gm.player else "電腦"]))
			item.burst.connect(func(by: SlimeCharacter, _victims: Array[SlimeCharacter]) -> void: _note(_bursts, "沒人" if by == null else ("玩家" if by == crowd._gm.player else "電腦")))
		)
		crowd.tree_exiting.connect(func() -> void:
			_matches += 1
			_drops[count[0]] = _drops.get(count[0], 0) + 1
			var total := 0
			for n in _drops:
				total += n * _drops[n]
			print("[crowd] %d 場，平均丟 %.2f 樣、滿 %.2f 次，分布 %s，撿走 %s，木桶 %s" % [_matches, float(total) / _matches, float(_fills) / _matches, _drops, _taken, _bursts])
		)
	)
	get_tree().change_scene_to_file(MATCH)


func _note(where: Dictionary, what: String) -> void:
	where[what] = where.get(what, 0) + 1


# ---------- 工具 ----------

func _open(fighters: int, diameter := 16, with_crowd := true) -> void:
	RunProgress.playing = false
	CareerProgress.playing = false
	LeagueProgress.playing = false
	var rules := MatchRules.create(fighters, 0, diameter, 1, MatchRules.MIN_FIGHTERS)
	rules.crowd_drops = with_crowd
	rules.classic_pickups = false
	MatchRules.next = rules
	var old := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file(MATCH)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.get_instance_id() != old and scene.is_node_ready()
	)
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_foes.assign(_gm.characters.slice(1))
	for foe in _foes:
		_ai_off(foe)
	_gm.safe_zone.lethal = false
	# 有些測試直接發「落地」事件，特效要有半徑可以畫。
	for character in _gm.characters:
		character.slash._cast_radius = character.stats.slash_radius
	await get_tree().process_frame


func _put_item(id: StringName, at: Vector3) -> CrowdDrop:
	var item := CrowdDrop.create(id, _gm)
	item.position = Vector3(at.x, 0.0, at.z)
	_gm.add_child(item)
	return item


func _items() -> Array[CrowdDrop]:
	var found: Array[CrowdDrop] = []
	for node in get_tree().get_nodes_in_group(CrowdDrop.GROUP):
		if not node.is_queued_for_deletion():
			found.append(node)
	return found


func _place(character: SlimeCharacter, at: Vector3) -> void:
	character.global_position = at
	character.velocity = Vector3.ZERO


func _settle() -> void:
	for character in _gm.characters:
		if character.is_alive():
			character.stand_at(character.global_position, Vector3.ZERO)
			character.health.reset()


func _kill(victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _ai_off(character: SlimeCharacter) -> void:
	_ai_of(character).process_mode = Node.PROCESS_MODE_DISABLED
	character.move_input = Vector2.ZERO


func _free(character: SlimeCharacter) -> void:
	await _until(func() -> bool: return character.state == SlimeCharacter.State.FREE)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## 最多等 1200 格。
func _until(done: Callable) -> void:
	for i in 1200:
		if done.call():
			return
		await get_tree().process_frame
	_check(false, "等太久了")


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[crowdtest] PASS %s" % what)
	else:
		_failures += 1
		print("[crowdtest] FAIL: %s" % what)
