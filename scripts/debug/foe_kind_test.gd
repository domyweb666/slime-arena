extends Node
## 大塊頭、瘦猴、矛兵的測試（正常遊玩不會載入）：數值、快慢、圈與長條打得到誰、警示跟判定一不一樣、被打飛多遠、連跳兩下。
## 測試：godot --headless --path . --fixed-fps 60 res://scenes/debug/FoeKindTest.tscn -- --autotest-foe-kind
## 截圖：godot --path . --resolution 1280x720 res://scenes/debug/FoeKindTest.tscn -- --autotest-foe-kind --shots（存到 .autotest/foe_kind/）
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const Lancer := preload("res://scripts/run/kinds/lancer_kind.gd")
const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FrameClock := preload("res://scripts/debug/frame_clock.gd")
const FLAG := "--autotest-foe-kind"
const SHOTS_FLAG := "--shots"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/foe_kind/"
const FREE := SlimeCharacter.State.FREE
const FRAME := 1.0 / 60.0
## 規格表（docs/五種對手-跳法規格.md）：血、跑速倍率、跳多遠、圈半徑、傷害、存幾次、一次等幾秒、快慢、落地硬直、被打飛。
const SPEC := {
	&"big": [200, 0.75, 4.5, 2.8, 60, 1, 3.0, 1.35, 1.35, 0.4],
	&"monkey": [85, 1.2, 5.0, 1.2, 32, 2, 1.6, 0.92, 0.92, 1.5],
	&"lancer": [100, 0.95, 9.5, 0.01, 50, 1, 1.9, 1.05, 2.0, 1.0],
}


## 記下有沒有問過牌：打中人扣幾滴、落地打到誰。
class SpyPerks:
	extends Perks
	var landed: Array = []

	func modify_hit(_victim: SlimeCharacter, _damage: int, knock: float) -> Dictionary:
		return {"damage": 7, "knock": knock}

	func on_landed(_center: Vector3, victims: Array[SlimeCharacter]) -> void:
		landed.append(victims.duplicate())


var _passes := 0
var _failures: Array[String] = []
var _gm: GameManager
var _me: SlimeCharacter
var _big: SlimeCharacter
var _monkey: SlimeCharacter
var _lancer: SlimeCharacter
var _recruit: SlimeCharacter
## 每一次落地：[誰, 第幾秒]。
var _landings: Array = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("對手測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	seed(3)
	if SHOTS_FLAG in OS.get_cmdline_user_args():
		await _take_shots()
		get_tree().quit()
		return
	if not await FrameClock.is_fixed(get_tree()):
		push_error("對手測試要加 --fixed-fps 60，照真實時間跑結果會跟著機器忙不忙變")
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	await _open_match()
	GameEvents.slash_landed.connect(func(attacker: SlimeCharacter, _at: Vector3, _victims: Array, _kills: int) -> void: _landings.append([attacker, _now()]))
	_test_table()
	await _test_pace()
	_test_knock()
	await _test_big_ring()
	await _test_lane_hits()
	await _test_lane_rules()
	await _test_lane_warning()
	await _test_lane_dodge()
	await _test_lancer_aim()
	await _test_lancer_turns()
	await _test_monkey_pairs()
	await _test_monkey_interrupted()
	await _test_brawl()
	await _test_blades()
	print("[foekind] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_table() -> void:
	var plain := LeagueData.base_stats()
	for foe: SlimeCharacter in [_big, _monkey, _lancer]:
		var want: Array = SPEC[foe.kind.id]
		var stats := foe.stats
		var got := [foe.health.max_hp, snappedf(stats.move_speed / plain.move_speed, 0.001), stats.slash_range, stats.slash_radius, stats.slash_damage, stats.slash_charges, stats.slash_charge_time, foe.kind.cast_pace(), foe.kind.recovery_scale(), foe.kind.knock_taken()]
		_check(str(got) == str(want), "%s：數值照規格 %s" % [foe.display_name, got])
		_check(RunData.kind(foe.kind.id)["name"] == FoeLook.display_name(foe.kind.id) and foe.display_name == RunData.kind(foe.kind.id)["name"], "%s：資料表跟造型的名字一樣" % foe.display_name)
	_check(_recruit.stats.slash_range == plain.slash_range and _me.stats.move_speed == Cfg.data.move_speed, "新兵、玩家的數值沒被改到")


## 實際跳一次量幾秒：起跳到落地、落地到能動，都跟新兵比；電腦預判用的秒數也要一樣。
func _test_pace() -> void:
	var plain := await _time_jump(_recruit, 4.0)
	_check(absf(plain.x - _recruit.slash.lead_time_for(4.0)) <= FRAME * 2.0, "新兵：預判的秒數跟實際一樣（%.3f）" % plain.x)
	for foe: SlimeCharacter in [_big, _monkey, _lancer]:
		var want: Array = SPEC[foe.kind.id]
		var took := await _time_jump(foe, 4.0)
		_check(absf(took.x - plain.x * want[7]) <= FRAME * 2.5, "%s：起跳到落地 %.3f 秒，新兵 %.3f 的 %.2f 倍" % [foe.display_name, took.x, plain.x, want[7]])
		_check(absf(took.y - plain.y * want[8]) <= FRAME * 2.5, "%s：落地硬直 %.3f 秒，新兵 %.3f 的 %.2f 倍" % [foe.display_name, took.y, plain.y, want[8]])
		_check(is_equal_approx(foe.slash.lead_time_for(4.0), _recruit.slash.lead_time_for(4.0) * float(want[7])), "%s：電腦預判的秒數有算進快慢" % foe.display_name)


func _test_knock() -> void:
	_reset()
	for foe: SlimeCharacter in [_me, _recruit, _big, _monkey, _lancer]:
		var want: float = SPEC[foe.kind.id][9] if foe.kind != null and SPEC.has(foe.kind.id) else 1.0
		foe.push_away(Vector3.RIGHT, 5.0)
		_check(is_equal_approx(foe.knockback.distance(), 5.0 * want), "%s：被打飛 %.1f 公尺（平常 5）" % [foe.display_name, foe.knockback.distance()])
	_reset()
	_monkey.pull_to(_monkey.global_position + Vector3(2.0, 0.0, 0.0), 0.3, _me)
	_check(is_equal_approx(_monkey.knockback.distance(), 2.0), "瘦猴：被拉過去的距離不變")


func _test_big_ring() -> void:
	var reach: float = _big.stats.slash_radius + Cfg.data.slash_hit_leniency
	for step: Array in [[reach - 0.1, 60], [reach + 0.1, 0]]:
		_reset()
		_place(_big, Vector3(-4.0, 0.0, 0.0))
		_place(_me, Vector3(step[0], 0.0, 0.0))
		_big.slash.release_toward(Vector3(4.0, 0.0, 0.0))
		await _frames(3)
		var ring := _marker_ring()
		_check(ring != null and is_equal_approx(ring.scale.x, _big.slash.cast_radius()) and is_equal_approx(ring.scale.x, 2.8), "大塊頭：畫的紅圈半徑等於判定的圈")
		await _until_landed(_big)
		_check(_lost(_me) == step[1], "大塊頭：離落點 %.2f 公尺扣 %d 血" % [step[0], _lost(_me)])


## 矛兵從 (-4, 0) 跳到原點，往 +X 刺：線是 X 0～4、Z ±0.5。
func _test_lane_hits() -> void:
	for step: Array in [
		[Vector3(1.0, 0.0, 0.0), 50, "線的前段"], [Vector3(3.9, 0.0, 0.0), 50, "線的尾端"], [Vector3(2.0, 0.0, 1.05), 50, "擦到邊"],
		[Vector3(2.0, 0.0, 1.3), 0, "站在旁邊"], [Vector3(4.6, 0.0, 0.0), 0, "比線遠"], [Vector3(-0.8, 0.0, 0.0), 0, "落點後面"], [Vector3(0.0, 0.0, 1.45), 0, "落點旁邊（圓圈才打得到）"],
	]:
		_reset()
		_place(_me, step[0])
		_thrust()
		await _until_landed(_lancer)
		_check(_lost(_me) == step[1], "矛兵：%s扣 %d 血" % [step[2], _lost(_me)])
		if step[1] > 0:
			_check(_me.state == SlimeCharacter.State.KNOCKBACK and _me.knockback._direction.dot(Vector3.RIGHT) > 0.99, "矛兵：往刺的方向打飛")
	_reset()
	_place(_me, Vector3(1.5, 0.0, 0.0))
	_place(_recruit, Vector3(3.0, 0.0, 0.0))
	_thrust()
	await _until_landed(_lancer)
	_check(_lost(_me) == 50 and _lost(_recruit) == 50, "矛兵：線上的人全部打到")
	# 飛在空中的人照樣打得到，跟圓圈一樣。
	_reset()
	_place(_me, Vector3(2.0, 0.0, 0.0))
	_me.process_mode = Node.PROCESS_MODE_DISABLED
	_me.visual_height = 2.5
	_thrust()
	await _until_landed(_lancer)
	_me.process_mode = Node.PROCESS_MODE_INHERIT
	_check(_lost(_me) == 50, "矛兵：空中的人也打得到")
	# 朝牆刺：線只到牆邊，貼牆的人還是打得到。
	_reset()
	_place(_lancer, Vector3(2.0, 0.0, 0.0))
	_place(_me, Vector3(ArenaBounds.half.x - _me.solid_radius(), 0.0, 0.0))
	_lancer.slash.release_toward(Vector3(4.0, 0.0, 0.0))
	await _frames(2)
	var area := _lancer.slash.cast_area()
	_check(area.length < 2.5 and ArenaBounds.contains(area.origin + area.direction * area.length, -0.05), "矛兵：線碰到牆就停（%.2f 公尺）" % area.length)
	await _until_landed(_lancer)
	_check(_lost(_me) == 50, "矛兵：貼著牆的人打得到")


## 無敵、同隊、護盾、舉盾、手上的牌，都跟圓圈同一套規矩。
func _test_lane_rules() -> void:
	_reset()
	_place(_me, Vector3(2.0, 0.0, 0.0))
	_me.invuln_left = 5.0
	_thrust()
	await _until_landed(_lancer)
	_check(_lost(_me) == 0, "矛兵：無敵的人打不到")
	_reset()
	_place(_recruit, Vector3(2.0, 0.0, 0.0))
	_lancer.team = 1
	_recruit.team = 1
	_thrust()
	await _until_landed(_lancer)
	_check(_lost(_recruit) == 0, "矛兵：同隊的打不到")
	_reset()
	_place(_me, Vector3(2.0, 0.0, 0.0))
	_me.items.give(PowerItem.Type.SHIELD)
	_me.items.use()
	_check(_me.items.has_shield(), "矛兵：玩家開著護盾")
	_thrust()
	await _until_landed(_lancer)
	_check(_lost(_me) == 0 and not _me.items.has_shield() and _lancer.state == SlimeCharacter.State.KNOCKBACK, "矛兵：護盾擋掉、破掉，矛兵被彈開")
	_reset()
	_place(_me, Vector3(2.0, 0.0, 0.0))
	PlayerSkill.equip(_me, "shield")
	_thrust()
	await _until(func() -> bool: return _lancer.slash.is_casting() and _lancer.slash.cast_progress() > 0.6, 3.0)
	_me.facing = Vector3.LEFT
	_me.skill.request()
	_me.facing = Vector3.LEFT
	await _until_landed(_lancer)
	_check(_lost(_me) == 0 and _lancer.state == SlimeCharacter.State.KNOCKBACK, "矛兵：正面舉盾擋得下，矛兵被彈開")
	PlayerSkill.equip(_me, "")
	_reset()
	var own := _lancer.perks
	var spy := SpyPerks.new()
	_lancer.add_child(spy)
	_lancer.perks = spy
	_place(_me, Vector3(2.0, 0.0, 0.0))
	_thrust()
	await _until_landed(_lancer)
	_check(_lost(_me) == 7 and spy.landed == [[_me]], "矛兵：牌改得了傷害，落地也有通知牌")
	_lancer.perks = own
	spy.queue_free()


## 警示從起跳就有、一定有 0.6 秒，畫的那塊就是打的那塊，沒有圓圈。
func _test_lane_warning() -> void:
	for distance: float in [0.0, 0.4, 9.0]:
		_reset()
		_place(_lancer, Vector3(-4.5, 0.0, 0.0))
		_lancer.facing = Vector3.RIGHT
		_place(_me, Vector3(0.0, 0.0, 6.0))
		_lancer.slash.release_toward(Vector3(distance, 0.0, 0.0))
		await get_tree().process_frame
		var mark := _lancer.kind.get_node(^"LaneMark") as MeshInstance3D
		var shown := 0.0
		var ring := _marker_ring()
		var whole := true
		while _lancer.slash.is_casting():
			shown += FRAME
			var box := mark.mesh.get_aabb()
			var area := _lancer.slash.cast_area()
			var near := area.origin + area.direction * area.length
			whole = whole and mark.mesh.get_surface_count() == 1 and absf(box.end.x - near.x) < 0.4 and absf(box.position.x - area.origin.x) < 0.4 and absf(box.size.z - area.half_width * 2.0) < 0.6
			await get_tree().process_frame
		_check(whole, "矛兵跳 %.1f 公尺：整段都有長條警示，大小跟判定一樣" % distance)
		_check(shown >= 0.6 - 0.001, "矛兵跳 %.1f 公尺：警示 %.3f 秒才打中" % [distance, shown])
		_check(ring == null or ring.scale.x < 0.05, "矛兵跳 %.1f 公尺：沒有圓圈" % distance)
		await _until(func() -> bool: return _lancer.state == FREE, 3.0)
		_check(mark.mesh.get_surface_count() == 0, "矛兵跳 %.1f 公尺：收招後地上乾淨" % distance)


func _test_lane_dodge() -> void:
	var ai := _controller_of(_recruit)
	for step: Array in [[Vector3(2.0, 0.0, 0.3), true], [Vector3(2.0, 0.0, 2.5), false], [Vector3(-1.6, 0.0, 0.0), false]]:
		_reset()
		_place(_recruit, step[0])
		_thrust()
		await _frames(2)
		_check((ai._find_threat() == _lancer) == step[1], "電腦站在 %s：%s長條威脅" % [step[0], "看得到" if step[1] else "不理"])
		if step[1]:
			ai._threat = _lancer
			ai._will_dodge = true
			ai._dodge_delay = 0.0
			var way := ai._dodge_direction(FRAME)
			_check(way.dot(Vector3.BACK) > 0.99, "電腦：往長條旁邊閃（%s）" % way)
		await _until_landed(_lancer)


## 打開矛兵的腦袋，玩家站著不動：要刺得到，而且不是砸在頭上。
func _test_lancer_aim() -> void:
	for distance: float in [1.2, 4.0, 7.0]:
		_reset()
		_place(_lancer, Vector3(-distance * 0.5, 0.0, 0.0))
		_place(_me, Vector3(distance * 0.5, 0.0, 0.0))
		_ally_foes()
		var ai := _controller_of(_lancer)
		ai._profile.aim_error = 0.0
		ai._profile.daze_time = 0.0
		ai._plan_daze()
		ai._daze_left = 0.0
		ai.process_mode = Node.PROCESS_MODE_INHERIT
		_landings.clear()
		await _until(func() -> bool: return not _landings.is_empty(), 8.0)
		ai.process_mode = Node.PROCESS_MODE_DISABLED
		_check(_lost(_me) == 50, "電腦矛兵：玩家在 %.1f 公尺外站著，刺得到" % distance)


## 矛兵兩種跳法輪著用：刺完要等，中間是一般的跳斬（圓圈、比較輕、硬直跟一般人一樣），等夠了又是刺。
func _test_lancer_turns() -> void:
	var kind := _lancer.kind as Lancer
	var base := LeagueData.base_stats()
	kind.stab_wait = Lancer.STAB_WAIT
	_reset()
	_place(_me, Vector3(2.0, 0.0, 0.0))
	_thrust()
	_check(kind.is_stabbing() and _lancer.slash.cast_area() != null, "矛兵輪著用：第一下是刺")
	await _until_landed(_lancer)
	await _until(func() -> bool: return _lancer.state == SlimeCharacter.State.FREE, 3.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not kind.is_stabbing() and is_equal_approx(_lancer.stats.slash_radius, base.slash_radius) and is_equal_approx(_lancer.stats.slash_range, base.slash_range), "矛兵輪著用：刺完換成一般跳斬（圈 %.1f、距離 %.1f）" % [_lancer.stats.slash_radius, _lancer.stats.slash_range])
	# 一般跳斬：站在落點旁邊（線打不到、圓圈才打得到的地方）會中，扣 6 折。
	_reset()
	_place(_lancer, Vector3(-3.0, 0.0, 0.0))
	_place(_me, Vector3(0.0, 0.0, 1.45))
	_lancer.slash.release_toward(Vector3(3.0, 0.0, 0.0))
	_check(_lancer.slash.cast_area() == null and is_equal_approx(_lancer.slash.cast_radius(), base.slash_radius), "矛兵輪著用：這一下是圓圈，沒有長條")
	await _until_landed(_lancer)
	var soft := roundi(Lancer.DAMAGE * Lancer.SLASH_SCALE)
	_check(_lost(_me) == soft and soft == 30, "矛兵輪著用：一般跳斬砸到圈裡的人，扣 %d（刺的 6 折）" % _lost(_me))
	kind._stab_left = 30.0
	var mine := await _time_jump(_lancer, 4.0)
	var normal := await _time_jump(_recruit, 4.0)
	# 起跳到落地各種造型自己差一點（矛兵 0.72、新兵 0.67），看的是硬直不再是兩倍。
	_check(absf(mine.x - normal.x) < 0.1 and absf(mine.y - normal.y) < 0.03, "矛兵輪著用：一般跳斬的硬直跟新兵一樣、快慢差不多（%.2f、%.2f 秒對 %.2f、%.2f 秒）" % [mine.x, mine.y, normal.x, normal.y])
	_check(not kind.is_stabbing(), "矛兵輪著用：還沒等夠，下一下還是一般跳斬")
	kind._stab_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(kind.is_stabbing() and is_equal_approx(_lancer.stats.slash_radius, Lancer.NO_RING) and is_equal_approx(_lancer.stats.slash_range, Lancer.RANGE), "矛兵輪著用：等夠了又換回刺")
	kind.stab_wait = 0.0


func _test_monkey_pairs() -> void:
	_reset()
	_place(_monkey, Vector3(-3.0, 0.0, 0.0))
	_place(_me, Vector3.ZERO)
	_ally_foes()
	_me.health.max_hp = 10000
	_me.health.hp = 10000
	var ai := _controller_of(_monkey)
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	_landings.clear()
	# 玩家關著不會自己走，被打飛到圈外就回不來，瘦猴不出圈也就打不到他：站定了就放回場中央。
	await _until(func() -> bool:
		if _me.state == SlimeCharacter.State.FREE:
			_place(_me, Vector3.ZERO)
		return _landings.size() >= 6
	, 30.0)
	ai.process_mode = Node.PROCESS_MODE_DISABLED
	var gaps: Array[float] = []
	for i in range(1, _landings.size()):
		gaps.append(snappedf(_landings[i][1] - _landings[i - 1][1], 0.01))
	_check(_landings.size() >= 6 and gaps[0] < 1.1 and gaps[2] < 1.1 and gaps[4] < 1.1, "瘦猴：第一下落地後馬上接第二下（每兩下隔 %s 秒）" % [gaps])
	_check(gaps.size() >= 5 and gaps[1] > 1.3 and gaps[3] > 1.3, "瘦猴：兩下跳完才繞圈等")
	_me.health.max_hp = Cfg.data.max_hp


func _test_monkey_interrupted() -> void:
	_reset()
	_place(_monkey, Vector3(-3.0, 0.0, 0.0))
	_ally_foes()
	_monkey.slash.release_toward(Vector3(1.0, 0.0, 0.0))
	await _until_landed(_monkey)
	_monkey.receive_hit(_me, 5, Vector3.LEFT)
	var ai := _controller_of(_monkey)
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	_landings.clear()
	await _until(func() -> bool: return _monkey.state == FREE, 3.0)
	await _wait(0.9)
	ai.process_mode = Node.PROCESS_MODE_DISABLED
	_check(_landings.is_empty() and not _monkey.slash.is_casting(), "瘦猴：第一下之後被打飛，就不接第二下")


## 全部打開打一陣子：沒有人跑出場、沒有報錯（報錯看紀錄檔）。
func _test_brawl() -> void:
	_reset()
	for i in _gm.characters.size():
		_place(_gm.characters[i], Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 4.0)
		var ai := _controller_of(_gm.characters[i])
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_INHERIT
	_landings.clear()
	await _wait(10.0)
	_check(_gm.characters.all(func(character: SlimeCharacter) -> bool: return ArenaBounds.contains(character.global_position, character.solid_radius() - 0.05)), "一起打 10 秒，都還在場內（跳了 %d 下）" % _landings.size())


# ---------- 截圖 ----------

func _take_shots() -> void:
	await _open_match()
	_reset()
	await _wait(2.5)
	_reset()
	_place(_big, Vector3(-3.2, 0.0, -1.0))
	_place(_me, Vector3(2.0, 0.0, 0.5))
	_big.slash.release_toward(Vector3(4.0, 0.0, 0.8))
	await _until(func() -> bool: return _big.slash.cast_progress() > 0.55, 3.0)
	await _shot("1_大塊頭_紅圈")
	_reset()
	_place(_lancer, Vector3(-5.0, 0.0, 0.0))
	_place(_me, Vector3(2.0, 0.0, 0.4))
	_lancer.slash.release_toward(Vector3(5.0, 0.0, 0.0))
	await _until(func() -> bool: return _lancer.slash.cast_progress() > 0.6, 3.0)
	await _shot("2_矛兵_長條")
	await _until(func() -> bool: return _lancer.state == SlimeCharacter.State.RECOVERY, 3.0)
	await _frames(2)
	await _shot("3_矛兵_刺")


func _shot(shot_name: String) -> void:
	# 先停住再拍，不然存檔的時候已經落地了。
	get_tree().paused = true
	await DrawnFrame.wait(get_tree())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var error := get_viewport().get_texture().get_image().save_png("%s%s.png" % [SHOT_DIR, shot_name])
	get_tree().paused = false
	if error != OK:
		push_error("[foekind] 截圖存不了 %s：%s" % [shot_name, error_string(error)])


# ---------- 共用 ----------

## 開一場，關掉電腦的腦袋與縮圈，只留規則。
func _open_match() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rules := MatchRules.create(5, 99, RunData.ARENA_DIAMETER)
	rules.enemy_kinds.assign([&"big", &"monkey", &"lancer", &"recruit"])
	rules.classic_pickups = false
	await _load_match(rules)
	_me = _gm.player
	_big = _gm.characters[1]
	_monkey = _gm.characters[2]
	_lancer = _gm.characters[3]
	# 下面那幾段都在測「刺」：先讓他每一下都刺；輪著用的規矩在 _test_lancer_turns 測。
	(_lancer.kind as Lancer).stab_wait = 0.0
	_recruit = _gm.characters[4]


func _load_match(rules: MatchRules) -> void:
	var old := _gm.get_instance_id() if _gm != null else 0
	MatchRules.next = rules
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(0.1)
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.get_instance_id() != old, 10.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	_gm.respawn_manager.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.process_mode = Node.PROCESS_MODE_DISABLED
		crate.global_position.y = -50.0


## 大家滿血、沒有狀態、沒分隊、腦袋關掉，站在最上面一排。
func _reset() -> void:
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-3.0 + 1.5 * i, 0.0, -6.5))
		character.invuln_left = 0.0
		character.items.clear()
		character.hit_stop.time_left = 0.0
		character.team = 0
		var ai := _controller_of(character)
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_DISABLED
			# 關著的電腦還盯著誰也算一個名額，會害別人挑不到目標。
			ai._target = null
	# 前一項跳過的那一下不算在這一組裡。
	_monkey.kind._end_pair()
	_monkey.kind._rest_left = 0.0


## 對手算同一隊，只打玩家。
func _ally_foes() -> void:
	for foe in _gm.characters.slice(1):
		foe.team = 1


## 刀光：主角與每一種對手，刀光的長度跟手上的武器一樣，往下砸的時候真的有畫出來。
func _test_blades() -> void:
	var rules := MatchRules.create(8, 99, RunData.ARENA_DIAMETER)
	rules.enemy_kinds.assign([&"bull", &"recruit", &"shield", &"lancer", &"bomber", &"big", &"monkey"])
	rules.elites.assign(["bull"])
	rules.classic_pickups = false
	await _load_match(rules)
	for character in _gm.characters:
		var ai := _controller_of(character)
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_DISABLED
	for i in _gm.characters.size():
		_place(_gm.characters[i], Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 6.0)
	await _wait(0.5)
	for character in _gm.characters:
		var line := character.visual.sword_line()
		var length := line[0].distance_to(line[1]) / character.visual.grow_scale()
		var real := character.visual.weapon_length()
		_check(real > 0.0 and absf(length - real) < 0.06, "%s：刀光跟武器一樣長（%.2f，武器 %.2f）" % [character.display_name, length, real])
		# 其他人站到外圈，才不會被這一下砸飛、輪到自己時跳不起來。
		for i in _gm.characters.size():
			_place(_gm.characters[i], Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 7.0)
		_place(character, Vector3(-1.0, 0.0, 0.0))
		await _until(character.can_act, 5.0)
		character.slash.reset()
		_check(character.slash.release_toward(Vector3(1.0, 0.0, 0.0)), "%s：跳得起來" % character.display_name)
		var most := 0
		for frame in 120:
			await get_tree().process_frame
			most = maxi(most, _gm.feedback.slash_show._sword_trails[character].point_count())
			if character.state == SlimeCharacter.State.RECOVERY:
				break
		if character.kind != null and character.kind.id == &"bomber":
			_check(most == 0, "%s：手上是炸彈，沒有刀光（%d 點）" % [character.display_name, most])
		else:
			_check(most >= 3, "%s：往下砸有刀光（%d 點）" % [character.display_name, most])


func _place(character: SlimeCharacter, at: Vector3) -> void:
	character.global_position = at
	character.velocity = Vector3.ZERO


func _thrust() -> void:
	_place(_lancer, Vector3(-4.0, 0.0, 0.0))
	_lancer.slash.release_toward(Vector3(4.0, 0.0, 0.0))


## 跳 distance 公尺：x 是起跳到落地幾秒，y 是落地到能動幾秒。
func _time_jump(foe: SlimeCharacter, distance: float) -> Vector2:
	_reset()
	_place(foe, Vector3(-2.0, 0.0, 0.0))
	foe.slash.release_toward(Vector3(distance, 0.0, 0.0))
	var start := _now()
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.RECOVERY, 5.0)
	var landed := _now()
	await _until(func() -> bool: return foe.state == FREE, 5.0)
	return Vector2(landed - start, _now() - landed)


## 等到這一下落地、打完人。
func _until_landed(foe: SlimeCharacter) -> void:
	await _until(func() -> bool: return not foe.slash.is_casting(), 5.0)
	await get_tree().process_frame


## 場上最新的落點圈；沒有就是 null。
func _marker_ring() -> GroundRing:
	var ring: GroundRing = null
	for node in _gm.find_children("*", "LandingMarker", true, false):
		if not node.is_queued_for_deletion():
			ring = node.get_node(^"Area") as GroundRing
	return ring


func _lost(character: SlimeCharacter) -> int:
	return character.health.max_hp - character.health.hp


func _now() -> float:
	return FrameClock.usec() / 1000000.0


func _controller_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[foekind] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[foekind] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, timeout: float) -> void:
	var deadline := FrameClock.usec() + int(timeout * 1000000.0)
	while not condition.call() and FrameClock.usec() < deadline:
		await get_tree().process_frame
