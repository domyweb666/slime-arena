extends Node
## 布娃娃的測試、連續截圖與短片（正常遊玩不會載入）。
## 測試：godot --headless --path . --fixed-fps 60 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll
## 截圖：godot --path . --fixed-fps 60 --resolution 400x360 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --shots（存到 .autotest/ragdoll2/；--only=名字 只拍一段；名字帶「實機」的用遊戲自己的鏡頭，視窗開 1280x720）
## 短片：godot --path . --fixed-fps 60 --resolution 1280x720 --write-movie 檔名.avi res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --movie
## 效能：godot --path . --resolution 1280x720 --disable-vsync res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --perf（十人混戰，開與關各量一段）
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const FLAG := "--autotest-ragdoll"
const SHOTS_FLAG := "--shots"
const MOVIE_FLAG := "--movie"
const PERF_FLAG := "--perf"
const PERF_TIME := 15.0
const ONLY_FLAG := "--only="
const TEST_FLAG := "--test="
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/ragdoll2/"
## 連續截圖：幾幀一張（60 幀制，3 幀是 0.05 秒）、一列幾張。
const SHOT_EVERY := 3
const SHEET_COLUMNS := 5
const LIVE_CROP := Vector2i(480, 300)
const BRAWL_TIME := 60.0
## 倒地攤平：[起點, 受力方向]，每種打幾輪。
const LYING_CASES: Array[Array] = [
	[Vector3.ZERO, Vector3.RIGHT], [Vector3.ZERO, Vector3.LEFT], [Vector3.ZERO, Vector3.FORWARD], [Vector3.ZERO, Vector3.BACK],
	[Vector3(5.5, 0.0, 0.0), Vector3.RIGHT], [Vector3.ZERO, Vector3.ZERO],
]
const LYING_ROUNDS := 12
## 骨頭離腰最遠、離地最低、離牆最多超出多少公尺才算正常。
const MAX_REACH := 1.45
const MAX_SINK := 0.12
const MAX_OUT := 0.25
## 混戰每次打法都不一樣，一分鐘裡最極端的那一幀放寬到幾倍。
const BRAWL_SLACK := 1.4
## 掉洞時低於地面的骨頭最多超出洞壁多少公尺。
const MAX_PIT_OUT := 0.05


## 掛在每幀最前面與最後面，量所有 _process 加起來花多久。
class Mark extends Node:
	var stamp := 0

	func _process(_delta: float) -> void:
		stamp = Time.get_ticks_usec()


var _passes := 0
var _failures: Array[String] = []
var _gm: GameManager
var _me: SlimeCharacter
var _foe: SlimeCharacter
var _config: RagdollConfig
var _capturing := false
var _finale_frames := 0


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("布娃娃測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_config = load(Ragdoll.CONFIG_PATH) as RagdollConfig
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	_capturing = SHOTS_FLAG in arguments or MOVIE_FLAG in arguments
	if SHOTS_FLAG in arguments:
		await _take_shots()
		get_tree().quit()
		return
	if PERF_FLAG in arguments:
		await _measure()
		get_tree().quit()
		return
	if MOVIE_FLAG in arguments:
		await _film()
		get_tree().quit()
		return
	await _open_match(4)
	for argument in arguments:
		# 只跑一項：--test=lying
		if argument.begins_with(TEST_FLAG):
			await call("_test_" + argument.trim_prefix(TEST_FLAG))
			_finish()
			return
	await _test_flinch()
	await _test_same_rules()
	await _test_launch()
	await _test_wall()
	await _test_death()
	await _test_lying()
	await _test_corpse()
	await _test_armor()
	await _test_pit()
	await _test_finale()
	await _test_limit()
	await _test_tiers()
	await _test_repeated_hits()
	await _test_pauses()
	await _test_off()
	await _test_gear()
	await _test_result_stage()
	await _test_elite()
	await _test_brawl()
	_finish()


func _finish() -> void:
	print("[ragdoll] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[ragdoll] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 測試 ----------

func _test_flinch() -> void:
	for step in 2:
		await _reset()
		await _frames(20)
		var before := _head_lean(_foe)
		_foe.receive_melee(_me, 1, Vector3.RIGHT, 0.0)
		var most := 0.0
		var acted := true
		for i in 18:
			await _frames(1)
			most = maxf(most, _head_lean(_foe) - before)
			acted = acted and _foe.can_act()
		_check(most > 0.12, "第一級：頭往受力方向甩出去（%.2f 公尺）" % most)
		_check(acted and not _foe.visual.ragdoll().is_active(), "第一級：全程可以操作，沒有倒")
		await _frames(12)
		_check(absf(_head_lean(_foe) - before) < 0.06, "第一級：彈回來了（剩 %.3f）" % (_head_lean(_foe) - before))
	await _reset()
	_foe.receive_melee(_me, 1, Vector3.RIGHT, Cfg.data.attack_push_distance)
	await _frames(4)
	_check(not _foe.visual.ragdoll().is_active(), "普攻第三下只踉蹌，不癱軟")


## 開跟關各打一次：落點、每個狀態各幾幀要一模一樣。
func _test_same_rules() -> void:
	for case: Array in [["跳斬", 0], ["第三下", 1], ["炸彈", 2], ["推開", 3]]:
		var results: Array[Dictionary] = []
		for on: bool in [true, false]:
			_config.enabled = on
			await _reset()
			await _frames(5)
			match case[1]:
				0: _foe.receive_hit(_me, 10, Vector3(1.0, 0.0, 0.3))
				1: _foe.receive_melee(_me, 10, Vector3(1.0, 0.0, 0.3), Cfg.data.attack_push_distance)
				2: _foe.take_bomb_hit(10, Vector3(1.0, 0.0, 0.3).normalized())
				3: _foe.push_away(Vector3(1.0, 0.0, 0.3), 5.0)
			var frames := 0
			while not _foe.can_act() and frames < 200:
				await _frames(1)
				frames += 1
			results.append({"frames": frames, "at": _foe.global_position})
		_config.enabled = true
		var gap: float = results[0]["at"].distance_to(results[1]["at"])
		_check(results[0]["frames"] == results[1]["frames"], "%s：能操作的時間一樣（%d／%d 幀）" % [case[0], results[0]["frames"], results[1]["frames"]])
		_check(gap < 0.001, "%s：落點一樣（差 %.4f 公尺）" % [case[0], gap])


func _test_launch() -> void:
	for direction: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		await _reset()
		await _frames(5)
		_foe.receive_hit(_me, 10, direction)
		var worst := _new_worst()
		var off := 0.0
		var limp := false
		while _foe.state == SlimeCharacter.State.KNOCKBACK:
			await _frames(1)
			_note_worst(worst, _foe)
			limp = limp or _foe.visual.ragdoll().mode() == Ragdoll.Mode.FLY
			var hips := _bone_at(_foe, &"hips")
			off = maxf(off, Vector2(hips.x - _foe.global_position.x, hips.z - _foe.global_position.z).length())
		_check(limp, "第二級：飛的時候全身癱軟")
		_check(off < 0.25, "第二級：腰一直在角色的位置上（最多差 %.2f 公尺）" % off)
		var landed := 0
		while _foe.visual.ragdoll().is_active() and landed < 60:
			await _frames(1)
			landed += 1
			_note_worst(worst, _foe)
		_check(landed <= ceili(_config.recover_time * 60.0) + 2, "第二級：落地 %d 幀後混回原本動作" % landed)
		_check_worst(worst, "第二級")
		await _frames(5)
		_check(Ragdoll.running_count() == 0, "第二級：結束後物理關掉")
	# 死過一次再被打飛：上一次攤平的進度不能留著，不然手腳會被往地上拉。
	await _reset()
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(60)
	await _reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(5)
	_check(_foe.visual.ragdoll().mode() == Ragdoll.Mode.FLY and _foe.visual.ragdoll()._lay_time < 0.0, "第二級：死過一次再被打飛，不會被往地上拉")


func _test_wall() -> void:
	for lethal: bool in [false, true]:
		await _reset()
		_foe.global_position = Vector3(ArenaBounds.radius - 2.0, 0.0, 0.0)
		await _frames(3)
		_foe.receive_hit(_me, 999 if lethal else 10, Vector3.RIGHT)
		var worst := _new_worst()
		for i in 90:
			await _frames(1)
			if _foe.visual.ragdoll().is_active():
				_note_worst(worst, _foe)
		_check_worst(worst, "撞牆（%s）" % ("打倒" if lethal else "打飛"))


func _test_death() -> void:
	for direction: Vector3 in [Vector3.RIGHT, Vector3(-0.6, 0.0, 0.8), Vector3.ZERO]:
		await _reset()
		await _frames(5)
		var from := _foe.global_position
		_foe.receive_hit(_me, 999, direction)
		var worst := _new_worst()
		var last := Vector3.ZERO
		var sword := 0.0
		var shown := 0
		var stopped_at := -1
		for i in 130:
			await _frames(1)
			if _foe.visual.is_corpse_shown():
				shown += 1
				last = _bone_at(_foe, &"hips")
				sword = _bone_at(_foe, &"handslot.r").distance_to(_bone_at(_foe, &"hand.r"))
				_note_worst(worst, _foe)
				if stopped_at < 0 and _foe.visual.ragdoll().rested_for() >= 0.0:
					stopped_at = shown
		var moved := last - from
		moved.y = 0.0
		if direction != Vector3.ZERO:
			_check(moved.length() > 1.5 and moved.normalized().dot(direction.normalized()) > 0.8, "第三級：往受力方向飛出去（%.1f 公尺）" % moved.length())
			_check(sword > 0.3, "第三級：大劍脫手（離手 %.1f 公尺）" % sword)
		else:
			_check(moved.length() < 1.2, "沒有方向就原地癱下去（%.1f 公尺）" % moved.length())
		_check(last.y < 0.55, "第三級：最後躺在地上（腰離地 %.2f）" % last.y)
		_check(stopped_at > 0 and stopped_at < 90, "第三級：第 %d 幀停下來" % stopped_at)
		_check(shown > 95 and shown <= 130, "第三級：躺到差不多復活才開始退場（%d 幀）" % shown)
		_check_worst(worst, "第三級")
		_foe.respawn(Vector3(1.5, 0.0, 0.0))
		await _frames(25)
		_check_standing(_foe, "復活")
	# 飛到一半再被打死。
	await _reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(18)
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(20)
	_check(_foe.visual.ragdoll().is_loose(), "飛到一半被打死：接著變成倒地的布娃娃")
	await _frames(70)
	_check(_bone_at(_foe, &"hips").y < 0.55, "飛到一半被打死：最後也躺在地上")


## 倒地停下來之後要攤平：軀幹貼地、頭和手腳都伸在外面，四個方向加撞牆各打幾次，每次的姿勢不能一樣。
func _test_lying() -> void:
	var tilt := 0.0
	var head := 9.0
	var hand := 9.0
	var foot := 9.0
	var shapes := {}
	var bad := 0
	for round_index in LYING_ROUNDS:
		for case: Array in LYING_CASES:
			await _reset()
			_foe.global_position = case[0]
			_foe.facing = Vector3.RIGHT.rotated(Vector3.UP, round_index * 2.1)
			await _frames(3)
			_foe.receive_hit(_me, 999, case[1])
			await _frames(96)
			var hips := (_bone_at(_foe, &"upperleg.l") + _bone_at(_foe, &"upperleg.r")) * 0.5
			var chest := (_bone_at(_foe, &"upperarm.l") + _bone_at(_foe, &"upperarm.r")) * 0.5
			var heading := Vector3(chest.x - hips.x, 0.0, chest.z - hips.z).normalized()
			var rise := absf(chest.y - hips.y)
			var out := (_bone_at(_foe, &"head") - hips).dot(heading)
			var reach := 9.0
			var stretch := 9.0
			for side: String in [".l", ".r"]:
				var from_spine := _bone_at(_foe, &"hand" + side) - (hips + chest) * 0.5
				reach = minf(reach, (from_spine - heading * from_spine.dot(heading)).length())
				stretch = minf(stretch, -(_bone_at(_foe, &"foot" + side) - hips).dot(heading))
			if rise > 0.2 or out < 0.45 or reach < 0.2 or stretch < 0.45:
				bad += 1
				print("[ragdoll] 沒攤平：%s 第 %d 輪，胸腰高低差 %.2f、頭伸出 %.2f、手離中線 %.2f、腳伸出 %.2f" % [case, round_index, rise, out, reach, stretch])
			tilt = maxf(tilt, rise)
			head = minf(head, out)
			hand = minf(hand, reach)
			foot = minf(foot, stretch)
			shapes["%.1f %.1f" % [reach, stretch]] = true
	var total := LYING_ROUNDS * LYING_CASES.size()
	_check(bad == 0, "倒地 %d 次都攤平（胸腰高低差最多 %.2f、頭最少伸出 %.2f、手最少離中線 %.2f、腳最少伸出 %.2f）" % [total, tilt, head, hand, foot])
	_check(shapes.size() >= 4, "倒地的姿勢每次略有不同（%d 種）" % shapes.size())


func _test_limit() -> void:
	await _open_match(10)
	await _reset()
	for character in _gm.characters:
		if character != _me:
			character.receive_hit(_me, 1, Vector3.RIGHT)
	await _frames(12)
	_check(Ragdoll.running_count() == _config.max_active, "九個人同時被打飛：只有 %d 具在算" % Ragdoll.running_count())
	await _reset()
	for i in range(1, 6):
		_gm.characters[i].receive_hit(_me, 1, Vector3.RIGHT)
	await _frames(10)
	_gm.characters[7].receive_hit(_gm.characters[1], 999, Vector3.RIGHT)
	await _frames(16)
	_check(_gm.characters[7].visual.ragdoll().is_loose(), "名額滿了，被打倒的把打飛的擠掉")
	_check(Ragdoll.running_count() <= _config.max_active, "擠掉之後還是不超過上限（%d）" % Ragdoll.running_count())
	await _reset()
	for i in range(1, 6):
		_gm.characters[i].receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(20)
	var clips := 0
	for i in range(1, 6):
		clips += int(not _gm.characters[i].visual.ragdoll().is_active() and _gm.characters[i].visual.current_clip() == &"death")
	_check(clips == 1, "五個同時被打倒：多的那個用原本的倒地動作（%d 個）" % clips)
	await _open_match(4)


func _test_repeated_hits() -> void:
	await _reset()
	var worst := _new_worst()
	var standing_limp := 0
	for i in 240:
		if i % 7 == 0:
			_foe.health.reset()
			var direction := Vector3.RIGHT.rotated(Vector3.UP, i * 1.3)
			if i % 3 == 0:
				_foe.receive_melee(_me, 1, direction, 0.0)
			else:
				_foe.receive_hit(_me, 1, direction)
		await _frames(1)
		_note_worst(worst, _foe)
		standing_limp += int(_foe.can_act() and _foe.visual.ragdoll().mode() == Ragdoll.Mode.FLY)
	_check_worst(worst, "連續被打")
	_check(standing_limp <= 1, "能操作時不會還癱著")
	await _until_free(_foe)
	await _frames(40)
	_check_standing(_foe, "連續被打之後")


## 受擊停頓、暫停時不動，慢動作時跟著慢。
func _test_pauses() -> void:
	await _reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(14)
	var still := _bone_at(_foe, &"head")
	_foe.hit_stop.apply(0.1)
	await _frames(4)
	_check(_bone_at(_foe, &"head").distance_to(still) < 0.15, "受擊停頓：姿勢停住")
	get_tree().paused = true
	still = _bone_at(_foe, &"head")
	for i in 10:
		await get_tree().process_frame
	_check(_bone_at(_foe, &"head").distance_to(still) < 0.001, "暫停：姿勢停住")
	get_tree().paused = false
	# 慢動作：每幀移動要平順，不能一格動一格不動。
	await _reset()
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(16)
	_gm.feedback.base_time_scale = 0.2
	var hops: Array[float] = []
	var last := _bone_at(_foe, &"head")
	for i in 20:
		await _frames(1)
		hops.append(_bone_at(_foe, &"head").distance_to(last))
		last = _bone_at(_foe, &"head")
	_gm.feedback.base_time_scale = 1.0
	hops.remove_at(0)
	var average := 0.0
	for hop in hops:
		average += hop / hops.size()
	_check(hops.min() > average * 0.35 and hops.max() < average * 2.2, "慢動作：每幀移動平順（平均 %.4f、最小 %.4f、最大 %.4f）" % [average, hops.min(), hops.max()])


func _test_off() -> void:
	_config.enabled = false
	await _reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(14)
	_check(not _foe.visual.ragdoll().is_active() and _foe.visual.current_clip() == &"hit", "開關關掉：打飛用原本的動作")
	await _reset()
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(20)
	_check(not _foe.visual.ragdoll().is_active() and _foe.visual.current_clip() == &"death", "開關關掉：倒地用原本的動作")
	_config.enabled = true


func _test_gear() -> void:
	for gear: Array[String] in _gear_sets():
		await _open_match(4)
		_foe.visual.wear(gear)
		await _reset()
		await _frames(3)
		_foe.receive_hit(_me, 999, Vector3.RIGHT)
		var worst := _new_worst()
		for i in 60:
			await _frames(1)
			if _foe.visual.ragdoll().is_active():
				_note_worst(worst, _foe)
		_check_worst(worst, "裝備 %s" % [gear])
		_foe.respawn(Vector3.ZERO)
		await _frames(25)
		_check_standing(_foe, "裝備 %s 復活" % [gear])
	await _open_match(4)


func _test_result_stage() -> void:
	await _reset()
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	_gm.characters[2].receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(20)
	_gm.match_manager.time_left = 0.0
	for i in 60 * 14:
		await _frames(1)
	var stood := true
	var seen := 0
	for character in _gm.characters:
		if character.visual.stage_scale <= 0.0:
			continue
		seen += 1
		stood = stood and not character.visual.ragdoll().is_active() and _bone_at(character, &"head").y > 1.3 * character.visual.stage_scale
	_check(seen >= 2 and stood, "結算台上 %d 個人都站好了" % seen)
	await _open_match(4)
	_check(Ragdoll.running_count() == 0, "換場景之後名額清空")


## 十個電腦對打一分鐘，每一幀檢查每根骨頭。
## 體型大的菁英：在場中間、牆邊被打飛與打倒。身體比較厚，躺下時腰也要高一點，不然肉會埋進沙裡。
func _test_elite() -> void:
	for id: String in ["bull", "champion"]:
		await _open_match(4, [id])
		var size := _foe.body_scale()
		_check(_foe.visual.is_elite_model() and size > 1.15, "菁英 %s：用自己的模型（%.2f 倍）" % [id, size])
		var worst := _new_worst()
		var lowest := 9.0
		for i in 8:
			await _reset()
			await _frames(20)
			_foe.global_position = Vector3(ArenaBounds.radius - 2.5, 0.0, 0.0) if i % 2 == 1 else Vector3.ZERO
			await _frames(3)
			var lethal := i % 4 < 2
			_foe.receive_hit(_me, 9999 if lethal else 1, Vector3.RIGHT)
			for frame in 90:
				await _frames(1)
				if _foe.visual.ragdoll().is_active():
					_note_worst(worst, _foe)
			if lethal:
				lowest = minf(lowest, _bone_at(_foe, &"hips").y)
		_check_worst(worst, "菁英 %s" % id)
		_check(lowest > 0.165 * size, "菁英 %s：躺著時身體沒有埋進沙裡（腰離地 %.2f）" % [id, lowest])


func _test_brawl() -> void:
	await _open_match(10)
	_start_brawl()
	var worst := _new_worst()
	var armor := {"count": 0, "most": 0, "sink": 0.0, "out": 0.0, "high": 0.0}
	_open_pit()
	var pit: StagePit = _gm.stage_events.get_pits()[0]
	var ticks := roundi(BRAWL_TIME * 60.0)
	var busiest := 0
	var counts := {Ragdoll.Mode.FLY: 0, Ragdoll.Mode.DEAD: 0, Ragdoll.Mode.PIT: 0}
	for i in ticks:
		await _frames(1)
		# 洞一直開著；復活點、縮圈那些都沒開，只留掉洞。
		pit._time = Cfg.data.pit_crack_time + 0.1
		_note_armor(armor)
		busiest = maxi(busiest, Ragdoll.running_count())
		_gm.match_manager.time_left = Cfg.data.match_duration - 5.0
		for character in _gm.characters:
			var mode := character.visual.ragdoll().mode()
			if mode == Ragdoll.Mode.PIT:
				_note_pit(worst, character)
			elif mode != Ragdoll.Mode.OFF and not character.pit_death:
				_note_worst(worst, character)
			if counts.has(mode):
				counts[mode] += 1
	print("[ragdoll] 混戰 %.0f 秒：打飛 %d 幀、打倒 %d 幀、掉洞 %d 幀" % [BRAWL_TIME, counts[Ragdoll.Mode.FLY], counts[Ragdoll.Mode.DEAD], counts[Ragdoll.Mode.PIT]])
	_check(armor["count"] > 0 and armor["most"] <= _config.armor_max, "十人混戰：盔甲最多同時 %d 件在外面" % armor["most"])
	_check_armor(armor, "十人混戰")
	_check(worst.get("pit", 0.0) < MAX_PIT_OUT, "十人混戰：掉洞的沒有穿過洞壁（%.2f）" % worst.get("pit", 0.0))
	_check(counts[Ragdoll.Mode.FLY] > 100 and counts[Ragdoll.Mode.DEAD] > 100, "十人混戰真的有打起來")
	_check(busiest <= _config.max_active, "十人混戰：最多同時 %d 具" % busiest)
	_check_worst(worst, "十人混戰", BRAWL_SLACK)


# ---------- 屍體、盔甲、掉洞、決勝 ----------

## 屍體一直躺到復活那一刻；復活時人在出生點、屍體還在原地，淡完自己消失。
func _test_corpse() -> void:
	await _reset()
	await _frames(3)
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(114)
	_check(_foe.visual.is_corpse_shown(), "復活前一刻屍體還在")
	var hips := _bone_at(_foe, &"hips")
	var knee := _bone_at(_foe, &"lowerleg.l")
	var spawn := Vector3(-3.0, 0.0, 3.0)
	var started := Time.get_ticks_usec()
	_foe.respawn(spawn)
	print("[ragdoll] 復活那一刻留下屍體花 %.2f 毫秒" % ((Time.get_ticks_usec() - started) / 1000.0))
	await _frames(4)
	var left := _corpse_of(_foe)
	_check(left != null, "復活後屍體還留在原地")
	if left != null:
		var skeleton := left.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var at := skeleton.global_transform
		var moved := (at * skeleton.get_bone_global_pose(skeleton.find_bone(&"hips")).origin).distance_to(hips)
		var bent := (at * skeleton.get_bone_global_pose(skeleton.find_bone(&"lowerleg.l")).origin).distance_to(knee)
		_check(moved < 0.03 and bent < 0.03, "留下的屍體位置、姿勢都沒動（差 %.3f、%.3f）" % [moved, bent])
	await _frames(20)
	_check(_corpse_of(_foe) == null, "屍體淡完就收掉")
	_check_standing(_foe, "屍體還在時復活的人")
	_check_whole(_foe, "屍體還在時復活的人")


func _corpse_of(character: SlimeCharacter) -> LeftCorpse:
	for child in character.visual.get_children():
		if child is LeftCorpse and not child.is_queued_for_deletion():
			return child
	return null


## [裝備（null = 沒穿聯賽裝備的完整外觀）, 該噴幾件]
func _test_armor() -> void:
	for case: Array in [[null, 3], [[], 1], [["helmet_wall"], 2], [["sword_heavy", "helmet_wall", "armor_plate"], 2], [["sword_swift", "helmet_wing", "armor_light"], 2]]:
		await _open_match(4)
		if case[0] != null:
			var gear: Array[String] = []
			gear.assign(case[0])
			_foe.visual.wear(gear)
		await _reset()
		await _frames(3)
		var worn := _shown_parts(_foe)
		_foe.receive_hit(_me, 999, Vector3.RIGHT)
		var most := 0
		var armor := {"count": 0, "most": 0, "sink": 0.0, "out": 0.0, "high": 0.0}
		var far := 0.0
		for i in 110:
			await _frames(1)
			_note_armor(armor)
			most = maxi(most, _foe.visual.loose_armor().size())
			for piece in _foe.visual.loose_armor():
				far = maxf(far, piece.global_position.x)
		_check(most == case[1], "裝備 %s：噴出 %d 件（該有 %d 件）" % [case[0], most, case[1]])
		_check(far > 1.5, "裝備 %s：沿受力方向噴（最遠 %.1f 公尺）" % [case[0], far])
		_check_armor(armor, "裝備 %s" % [case[0]])
		_foe.respawn(Vector3.ZERO)
		await _frames(30)
		_check(_shown_parts(_foe) == worn and LooseArmor.loose_count() == 0, "裝備 %s：復活後部件齊全" % [case[0]])
	await _open_match(4)
	_config.armor_enabled = false
	await _reset()
	_foe.receive_hit(_me, 999, Vector3.RIGHT)
	await _frames(20)
	_check(_foe.visual.loose_armor().is_empty() and _foe.visual.ragdoll().is_loose(), "盔甲開關關掉：不噴，布娃娃照樣")
	_config.armor_enabled = true
	# 輕推、打飛都不掉盔甲。
	await _reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _frames(20)
	_check(_foe.visual.loose_armor().is_empty(), "只是被打飛不會掉盔甲")


func _test_pit() -> void:
	var times := {}
	var places := {}
	for on: bool in [true, false]:
		_config.pit_enabled = on
		for case: Array in [["被推進去", Vector3(-1.6, 0.0, 0.0), 1.9], ["腳下塌掉", Vector3(0.25, 0.0, -0.2), 0.0]]:
			await _open_match(4)
			_open_pit()
			var pit: StagePit = _gm.stage_events.get_pits()[0]
			_gm.stage_events.process_mode = Node.PROCESS_MODE_DISABLED
			await _reset()
			_foe.global_position = case[1]
			await _frames(5)
			_gm.stage_events.process_mode = Node.PROCESS_MODE_INHERIT
			pit._time = Cfg.data.pit_crack_time + 0.1
			if case[2] > 0.0:
				_foe.push_away(Vector3.RIGHT, case[2])
			var worst := _new_worst()
			var limp := 0
			var waited := 0
			while _foe.is_alive() and waited < 60:
				await _frames(1)
				waited += 1
			var falling := 0
			while _foe.visual._height_pivot.visible and falling < 90:
				await _frames(1)
				falling += 1
				if _foe.visual.ragdoll().mode() == Ragdoll.Mode.PIT:
					limp += 1
					_note_pit(worst, _foe)
			var label := "掉洞（%s）" % case[0]
			_check(_foe.pit_death and _foe.deaths == 1, "%s：照樣死一次" % label)
			if on:
				_check(limp > 20, "%s：布娃娃接手 %d 幀" % [label, limp])
				_check(worst["reach"] < MAX_REACH and worst.get("pit", 0.0) < MAX_PIT_OUT, "%s：沒有飛走、沒有穿洞壁（離腰 %.2f、超出 %.2f）" % [label, worst["reach"], worst.get("pit", 0.0)])
				_check(worst.get("last", 9.0) < -0.4, "%s：收掉時整個人都在地面下（最高 %.2f）" % [label, worst.get("last", 9.0)])
				times[case[0]] = [waited, falling]
				places[case[0]] = _foe.global_position
				_check(Ragdoll.running_count() == 0, "%s：掉完名額還回去" % label)
				_foe.respawn(Vector3(3.0, 0.0, 0.0))
				await _frames(25)
				_check_standing(_foe, label + "復活")
				_check_whole(_foe, label + "復活")
			else:
				_check(limp == 0, "%s：開關關掉用原本的下沉" % label)
				_check(times[case[0]] == [waited, falling] and places[case[0]].distance_to(_foe.global_position) < 0.001,
					"%s：開關前後掉落時間、位置一樣（%s 幀）" % [label, times[case[0]]])
	_config.pit_enabled = true
	await _open_match(4)


## 決勝那一下：名額全被佔滿也一定用完整布娃娃；特寫的長度不變、落地在特寫結束之前。
func _test_finale() -> void:
	var lengths: Array[float] = []
	_capturing = true
	for on: bool in [true, false]:
		_config.finale_enabled = on
		await _open_match(10)
		await _reset()
		for i in range(2, 2 + _config.max_active):
			_gm.characters[i].receive_hit(_me, 999, Vector3.LEFT)
		await _frames(16)
		_foe.receive_melee(_me, 999, Vector3.RIGHT, 0.0)
		_gm.finale.play(_foe, _me, _me)
		var seconds := 0
		var landed := -1
		while _gm.finale.is_playing() and seconds < 400:
			await _frames(1)
			seconds += 1
			if landed < 0 and _foe.visual.ragdoll().is_loose() and _bone_at(_foe, &"hips").y < 0.4:
				landed = seconds
		lengths.append(seconds)
		if on:
			var body := _foe.visual.body_point()
			var focus := _gm.finale._focus_point
			_check(_foe.visual.ragdoll().is_loose(), "決勝：名額滿了也用完整布娃娃")
			_check(landed > 0 and landed < seconds - 6, "決勝：第 %d 幀落地，特寫第 %d 幀結束" % [landed, seconds])
			_check(Vector2(body.x - focus.x, body.z - focus.z).length() < 2.0, "決勝：鏡頭跟到他落地的地方")
			_check(_bone_at(_foe, &"handslot.r").distance_to(_bone_at(_foe, &"hand.r")) > 0.3, "決勝：大劍脫手")
			_check(Ragdoll.running_count() <= _config.max_active + 1, "決勝：只多這一具")
		else:
			_check(not _foe.visual._is_finale, "決勝開關關掉：跟一般打倒一樣")
	_check(absf(lengths[0] - lengths[1]) <= 1.0, "決勝：特寫長度不變（%d／%d 幀）" % [lengths[0], lengths[1]])
	_capturing = false
	_config.finale_enabled = true
	await _open_match(4)


## 掉洞的把打飛的擠掉，擠不掉被打倒的；同順位玩家優先。
func _test_tiers() -> void:
	await _open_match(10)
	await _reset()
	for i in range(1, 1 + _config.max_active):
		_gm.characters[i].receive_hit(_gm.characters[9], 1, Vector3.RIGHT)
	await _frames(12)
	_gm.characters[8].die_in_pit(_gm.characters[8].global_position)
	await _frames(4)
	_check(_gm.characters[8].visual.ragdoll().mode() == Ragdoll.Mode.PIT and Ragdoll.running_count() == _config.max_active, "名額滿了：掉洞的把打飛的擠掉")
	await _reset()
	for i in range(1, 1 + _config.max_active):
		_gm.characters[i].receive_hit(_gm.characters[9], 999, Vector3.RIGHT)
	await _frames(16)
	_gm.characters[8].die_in_pit(_gm.characters[8].global_position)
	await _frames(4)
	_check(_gm.characters[8].visual.ragdoll().mode() == Ragdoll.Mode.OFF, "名額滿了：掉洞的擠不掉被打倒的，用原本的下沉")
	_me.receive_hit(_gm.characters[9], 999, Vector3.BACK)
	await _frames(16)
	_check(_me.visual.ragdoll().is_loose(), "名額滿了：玩家自己被打倒，擠掉別人")
	await _open_match(4)


## 飛出來的盔甲：最低、最外、最高。
func _note_armor(armor: Dictionary) -> void:
	armor["most"] = maxi(armor["most"], LooseArmor.loose_count())
	for piece in LooseArmor._loose:
		var at := piece.global_position
		assert(at.is_finite(), "盔甲飛走了")
		armor["count"] += 1
		armor["sink"] = maxf(armor["sink"], piece._tallness(piece.global_basis.orthonormalized()) - at.y)
		armor["out"] = maxf(armor["out"], Vector2(at.x, at.z).length() - ArenaBounds.radius)
		armor["high"] = maxf(armor["high"], at.y)


func _check_armor(armor: Dictionary, label: String) -> void:
	_check(armor["sink"] < 0.12 and armor["out"] < 0.01 and armor["high"] < 7.0,
		"%s：盔甲沒有沉下去、沒有出場、沒有飛上天（-%.2f、%.2f、%.1f）" % [label, armor["sink"], armor["out"], armor["high"]])


## 掉洞途中：低於地面的骨頭超出洞壁多少；最後一幀最高的骨頭在哪。
func _note_pit(worst: Dictionary, character: SlimeCharacter) -> void:
	var ragdoll := character.visual.ragdoll()
	var highest := -9.0
	for i in Ragdoll.BODY_POINTS:
		var point := ragdoll._shown[i]
		assert(point.is_finite(), "%s 掉洞時骨頭飛走了" % character.display_name)
		worst["reach"] = maxf(worst["reach"], point.distance_to(ragdoll.pelvis()) / ragdoll._scale)
		highest = maxf(highest, point.y)
		if point.y < -0.02:
			var aside := point - ragdoll._pit_center
			worst["pit"] = maxf(worst.get("pit", 0.0), maxf(absf(aside.x), absf(aside.z)) - ragdoll._pit_half)
	worst["last"] = highest


func _shown_parts(character: SlimeCharacter) -> Array[String]:
	var parts: Array[String] = []
	for mesh in character.visual._meshes:
		if mesh.visible:
			parts.append("%s/%s" % [mesh.name, mesh.mesh.resource_path.get_file()])
	return parts


## 身上每一件都看得到、材質換回平常的。
func _check_whole(character: SlimeCharacter, label: String) -> void:
	var visual := character.visual
	var normal := true
	for mesh in visual._meshes:
		normal = normal and mesh.material_override in [visual._material, visual._gear_material] and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_check(_shown_parts(character).size() == 5 and normal and visual.loose_armor().is_empty(), "%s：頭盔、肩甲、大劍都在，材質正常" % label)


# ---------- 量骨頭 ----------

func _new_worst() -> Dictionary:
	return {"reach": 0.0, "sink": 0.0, "out": 0.0, "high": 0.0, "bone": &"", "knee": 0.0}


func _note_worst(worst: Dictionary, character: SlimeCharacter) -> void:
	var skeleton := _skeleton_of(character)
	var at := skeleton.global_transform
	# 菁英的骨架本身就比較大，也要算進去。
	var size := at.basis.get_scale().x * character.visual.ragdoll()._build
	var hips := at * skeleton.get_bone_global_pose(skeleton.find_bone(&"hips")).origin
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		# root 不動；大劍脫手後本來就不在身上；布片、肩甲是跟著走的。
		if bone_name in ["root", "handslot.r", "handslot.l"]:
			continue
		var point := at * skeleton.get_bone_global_pose(bone).origin
		assert(point.is_finite(), "%s 的 %s 飛走了" % [character.display_name, bone_name])
		worst["reach"] = maxf(worst["reach"], point.distance_to(hips) / size)
		if -point.y > worst["sink"]:
			worst["sink"] = -point.y
			worst["bone"] = bone_name
		worst["high"] = maxf(worst["high"], point.y)
		worst["out"] = maxf(worst["out"], Vector2(point.x, point.z).length() - ArenaBounds.radius)
	for side: String in ["l", "r"]:
		# 膝蓋反折：小腿相對大腿往前彎了幾度（骨頭自己的座標：X 軸轉正的是往後彎）。
		var bend := skeleton.get_bone_pose_rotation(skeleton.find_bone("lowerleg." + side))
		var shin := skeleton.get_bone_global_pose(skeleton.find_bone("lowerleg." + side)).basis
		var thigh := skeleton.get_bone_global_pose(skeleton.find_bone("upperleg." + side)).basis
		if bend.is_finite():
			worst["knee"] = maxf(worst["knee"], rad_to_deg(asin(clampf(shin.y.dot(thigh.z), -1.0, 1.0))))


func _check_worst(worst: Dictionary, label: String, slack := 1.0) -> void:
	_check(worst["reach"] < MAX_REACH * slack, "%s：骨頭沒有飛走（離腰最遠 %.2f）" % [label, worst["reach"]])
	_check(worst["sink"] < MAX_SINK * slack, "%s：沒有穿進地面（最低 -%.2f，%s）" % [label, worst["sink"], worst["bone"]])
	_check(worst["out"] < MAX_OUT * slack, "%s：沒有穿牆（%.2f）" % [label, worst["out"]])
	_check(worst["high"] < 7.0, "%s：沒有彈到天上（最高 %.1f）" % [label, worst["high"]])
	_check(worst["knee"] < 20.0 * slack, "%s：膝蓋沒有反折（%.0f 度）" % [label, worst["knee"]])


func _check_standing(character: SlimeCharacter, label: String) -> void:
	var head := _bone_at(character, &"head")
	var aside := Vector2(head.x - character.global_position.x, head.z - character.global_position.z).length()
	var hand := _bone_at(character, &"handslot.r").distance_to(_bone_at(character, &"hand.r"))
	_check(not character.visual.ragdoll().is_active() and head.y > 1.35 and aside < 0.4 and hand < 0.12,
		"%s：站得好好的（頭高 %.2f、偏 %.2f、劍離手 %.2f）" % [label, head.y, aside, hand])


func _head_lean(character: SlimeCharacter) -> float:
	return _bone_at(character, &"head").x - character.global_position.x


func _bone_at(character: SlimeCharacter, bone: StringName) -> Vector3:
	var skeleton := _skeleton_of(character)
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func _skeleton_of(character: SlimeCharacter) -> Skeleton3D:
	return character.visual.ragdoll()._skeleton


# ---------- 截圖 ----------

## [名字, 起點, 方向, 哪一級, 幾張, 裝備]
func _shot_list() -> Array[Array]:
	return [
		["1輕推_往右", Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, &"flinch", 10, []],
		["1輕推_往鏡頭", Vector3(0.0, 0.0, 0.0), Vector3.BACK, &"flinch", 10, []],
		["1踉蹌_往右", Vector3(-0.5, 0.0, 0.0), Vector3.RIGHT, &"push", 10, []],
		["2打飛_往右", Vector3(-3.5, 0.0, 0.0), Vector3.RIGHT, &"launch", 25, []],
		["2打飛_往鏡頭", Vector3(0.0, 0.0, -4.5), Vector3.BACK, &"launch", 25, []],
		["2打飛_撞牆", Vector3(5.0, 0.0, 0.0), Vector3.RIGHT, &"launch", 25, []],
		["3打倒_往右", Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT, &"kill", 35, []],
		["3打倒_往遠處", Vector3(0.0, 0.0, 1.0), Vector3(0.4, 0.0, -1.0), &"kill", 35, ["sword_heavy", "helmet_wall", "armor_plate"]],
		["3打倒_普攻往左", Vector3(1.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.3), &"kill_melee", 35, ["sword_swift", "helmet_wing", "armor_light"]],
		["3打倒_撞牆", Vector3(5.5, 0.0, 0.0), Vector3.RIGHT, &"kill", 35, []],
		["3打倒_往左", Vector3(2.0, 0.0, 0.0), Vector3.LEFT, &"kill", 35, []],
		["3打倒_往鏡頭", Vector3(0.0, 0.0, -3.0), Vector3.BACK, &"kill", 35, []],
		["4掉洞_被推進去", Vector3(-1.6, 0.0, 0.0), Vector3.RIGHT, &"pit", 20, []],
		["4掉洞_腳下塌掉", Vector3(0.2, 0.0, 0.2), Vector3.ZERO, &"pit_under", 15, ["sword_heavy", "helmet_wall", "armor_plate"]],
		["實機_1輕推", Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, &"flinch", 10, []],
		["實機_1踉蹌", Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, &"push", 10, []],
		["實機_7擠在一起", Vector3(1.4, 0.0, 0.0), Vector3.RIGHT, &"crowd", 15, []],
		["實機_3打倒", Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, &"kill", 35, ["sword_heavy", "helmet_wall", "armor_plate"]],
		["實機_4掉洞", Vector3(-1.6, 0.0, 0.0), Vector3.RIGHT, &"pit", 20, []],
		["實機_5決勝", Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, &"finale", 45, []],
	]


func _gear_sets() -> Array[Array]:
	var sets: Array[Array] = []
	for gear: Array in [[], ["sword_heavy", "helmet_wall", "armor_plate"], ["sword_swift", "helmet_wing", "armor_light"]]:
		var typed: Array[String] = []
		typed.assign(gear)
		sets.append(typed)
	return sets


func _take_shots() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(ONLY_FLAG):
			only = argument.trim_prefix(ONLY_FLAG)
	for shot in _shot_list():
		if only != "" and not only in shot[0]:
			continue
		await _open_match(10 if shot[3] == &"crowd" else 4)
		if not (shot[5] as Array).is_empty():
			var gear: Array[String] = []
			gear.assign(shot[5])
			_foe.visual.wear(gear)
		await _reset()
		_hide_screen_layers()
		await _strip(shot)


func _strip(shot: Array) -> void:
	var live := String(shot[0]).begins_with("實機")
	_me.global_position = shot[1] - Vector3(shot[2]) * 1.6 if live else Vector3(0.0, 0.0, -7.0)
	_me.facing = Vector3.RIGHT
	_foe.global_position = shot[1]
	_foe.facing = Vector3(0.5, 0.0, 0.85).normalized()
	if shot[3] == &"crowd":
		_me.global_position = Vector3.ZERO
		for i in range(2, 10):
			_gm.characters[i].global_position = Vector3.RIGHT.rotated(Vector3.UP, TAU * (i - 1) / 9.0) * 1.7
	var lens := Camera3D.new()
	lens.fov = 38.0
	_gm.add_child(lens)
	if live:
		_gm.camera_rig.snap_to_target()
	else:
		lens.look_at_from_position(_foe.global_position + Vector3(0.0, 4.9, 5.6), _foe.global_position + Vector3.UP * 0.9)
		lens.make_current()
	if shot[3] == &"pit":
		_open_pit()
	await _frames(25)
	if shot[3] == &"pit_under":
		_open_pit()
	_hit(_foe, shot[3], shot[2])
	var cells: Array[Image] = []
	for i in shot[4]:
		var focus := _bone_at(_me if shot[3] == &"crowd" else _foe, &"hips")
		focus.y = 0.9
		if String(shot[3]).begins_with("pit"):
			focus = Vector3.ZERO
		lens.look_at_from_position(focus + Vector3(0.0, 4.0, 5.6), focus)
		await RenderingServer.frame_post_draw
		_pace_finale()
		var picture := get_viewport().get_texture().get_image()
		if live:
			# 實際大小，只裁出那個人附近。
			var at := Vector2i(_gm.camera_rig.camera.unproject_position(focus)) - LIVE_CROP / 2
			picture = picture.get_region(Rect2i(at.clamp(Vector2i.ZERO, picture.get_size() - LIVE_CROP), LIVE_CROP))
		cells.append(picture)
		await _frames(SHOT_EVERY)
	var cell := cells[0].get_size()
	var rows := ceili(cells.size() / float(SHEET_COLUMNS))
	var sheet := Image.create_empty(cell.x * SHEET_COLUMNS, cell.y * rows, false, cells[0].get_format())
	for i in cells.size():
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i % SHEET_COLUMNS, i / SHEET_COLUMNS) * cell)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var path := "%s%s.png" % [SHOT_DIR, shot[0]]
	var error := sheet.save_png(path)
	if error != OK:
		push_error("[ragdoll] 截圖存不了 %s：%s" % [path, error_string(error)])
	lens.queue_free()


func _hit(victim: SlimeCharacter, kind: StringName, direction: Vector3) -> void:
	match kind:
		&"flinch": victim.receive_melee(_me, 1, direction.normalized(), 0.0)
		&"push": victim.receive_melee(_me, 1, direction.normalized(), Cfg.data.attack_push_distance)
		&"launch": victim.receive_hit(_me, 1, direction.normalized())
		&"kill": victim.receive_hit(_me, 999, direction.normalized())
		&"crowd":
			# 玩家被圍著，三個人挨跳斬、兩個人挨普攻，玩家自己也挨一下。
			_me.receive_hit(_gm.characters[5], 1, Vector3.BACK)
			for i: int in [1, 3, 7]:
				_gm.characters[i].receive_hit(_gm.characters[i + 1], 1, _gm.characters[i].global_position.normalized())
			for i: int in [2, 6]:
				_gm.characters[i].receive_melee(_me, 1, _gm.characters[i].global_position.normalized(), 0.0)
		&"pit": victim.push_away(direction, 1.9)
		&"pit_under": victim.die_in_pit(_gm.stage_events.get_pits()[0].global_position)
		&"finale":
			victim.receive_hit(_me, 999, direction.normalized())
			_gm.finale.play(victim, _me, _me)
		&"kill_melee": victim.receive_melee(_me, 999, direction.normalized(), 0.0)


## 在場地正中間那一格開一個坑，馬上就是洞。回傳坑中心。
func _open_pit() -> Vector3:
	var events := _gm.stage_events
	events.process_mode = Node.PROCESS_MODE_INHERIT
	var cell := _gm.arena.grid_cells() / 2
	events.start_pits([Vector2i(cell, cell)] as Array[Vector2i])
	var pit: StagePit = events.get_pits()[0]
	pit._time = Cfg.data.pit_crack_time
	return pit.global_position


# ---------- 短片 ----------

## 全程用遊戲自己的鏡頭：盔甲噴飛 → 打進地洞 → 決勝慢動作。
func _film() -> void:
	await _film_kill(["sword_heavy", "helmet_wall", "armor_plate"], 125)
	# 用跳斬把人打進洞裡。
	await _film_scene([])
	_foe.global_position = Vector3(-3.6, 0.0, 0.0)
	_me.global_position = Vector3(-7.0, 0.0, 0.0)
	_gm.camera_rig.snap_to_target()
	_open_pit()
	await _frames(20)
	_me.slash.release_toward(_foe.global_position + Vector3(-1.0, 0.0, 0.0) - _me.global_position)
	for i in 120:
		if _foe.state == SlimeCharacter.State.KNOCKBACK:
			break
		await _frames(1)
	# 剛好落在洞裡。
	_foe.knockback._distance = 3.5
	await _frames(110)
	await _film_kill([], 170)


func _film_scene(gear: Array) -> void:
	await _open_match(4)
	var typed: Array[String] = []
	typed.assign(gear)
	if not typed.is_empty():
		_foe.visual.wear(typed)
	_hide_screen_layers()
	await _reset()


## 跳斬打倒一個人。裝備空的那一場就是決勝。
func _film_kill(gear: Array, length: int) -> void:
	await _film_scene(gear)
	_foe.global_position = Vector3(0.0, 0.0, 0.0)
	_me.global_position = Vector3(-4.2, 0.0, 0.6)
	_foe.health.hp = 5
	_gm.camera_rig.snap_to_target()
	await _frames(20)
	_me.slash.release_toward(Vector3(-1.0, 0.0, 0.1) - _me.global_position)
	for i in 120:
		if not _foe.is_alive():
			break
		await _frames(1)
	assert(not _foe.is_alive(), "短片的跳斬沒打中")
	if gear.is_empty():
		_gm.finale.play(_foe, _me, _me)
	await _frames(length)


# ---------- 效能 ----------

## 開、關輪流各量兩段，免得先後順序影響。
func _measure() -> void:
	var first := Mark.new()
	var last := Mark.new()
	first.process_priority = -10000
	last.process_priority = 10000
	add_child(first)
	add_child(last)
	for on: bool in [true, false, true, false]:
		_config.enabled = on
		await _open_match(10)
		seed(7)
		_start_brawl()
		await get_tree().create_timer(3.0).timeout
		var scripts: Array[float] = []
		var frames: Array[float] = []
		var running := 0.0
		var previous := Time.get_ticks_usec()
		var started := previous
		while Time.get_ticks_usec() - started < PERF_TIME * 1000000.0:
			_gm.match_manager.time_left = Cfg.data.match_duration - 5.0
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			frames.append((now - previous) / 1000.0)
			previous = now
			scripts.append((last.stamp - first.stamp) / 1000.0)
			running += Ragdoll.running_count()
		print("[ragdoll] 布娃娃%s：整幀 %s、腳本 %s（毫秒，平均／第 95 百分位），平均同時 %.1f 具，%d 幀" % [
			"開" if on else "關", _summary(frames), _summary(scripts), running / frames.size(), frames.size()])
	_config.enabled = true


func _summary(values: Array[float]) -> String:
	values.sort()
	var total := 0.0
	for value in values:
		total += value
	return "%.2f／%.2f" % [total / values.size(), values[int(values.size() * 0.95)]]


# ---------- 共用 ----------

## 開一場，關掉電腦的腦袋、縮圈與場地事件，只留規則。
func _open_match(fighters: int, elites: Array[String] = []) -> void:
	MatchRules.next = MatchRules.create(fighters, 99)
	MatchRules.next.elites.assign(elites)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _frames(6)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_foe = _gm.characters[1]
	for character in _gm.characters:
		_set_brain(character, false)
	_gm.safe_zone.lethal = false
	for system: Node in [_gm.stage_events, _gm.finisher_director, _gm.book_spawner, _gm.item_spawner, _gm.respawn_manager]:
		system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.process_mode = Node.PROCESS_MODE_DISABLED
		crate.global_position.y = -50.0


## 電腦開始打，死了照樣復活。
func _start_brawl() -> void:
	_gm.respawn_manager.process_mode = Node.PROCESS_MODE_INHERIT
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3.BACK.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 4.5)
		character.invuln_left = 0.0
		_set_brain(character, true)


func _set_brain(character: SlimeCharacter, on: bool) -> void:
	for child in character.get_children():
		if child is AIController:
			child.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _reset() -> void:
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-4.0 + i, 0.0, -5.0))
		character.invuln_left = 0.0
		character.items.shield_left = 0.0
		character.hit_stop.time_left = 0.0
		character.facing = Vector3.BACK
	_me.global_position = Vector3(-1.5, 0.0, 0.0)
	_foe.global_position = Vector3.ZERO
	# 復活時身體會從小長到大，等長完。
	await _frames(20)


func _hide_screen_layers() -> void:
	for node in _gm.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


func _until_free(character: SlimeCharacter) -> void:
	for i in 200:
		if character.can_act():
			return
		await _frames(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[ragdoll] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[ragdoll] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
		_pace_finale()


## 決勝特寫照真實時間走；截圖、錄影時一幀不是真的六十分之一秒，改成照幀數走，拍出來才跟玩的時候一樣。
func _pace_finale() -> void:
	if not _capturing or not is_instance_valid(_gm) or _gm.finale == null or not _gm.finale.is_playing():
		_finale_frames = 0
		return
	_finale_frames += 1
	_gm.finale._start_usec = Time.get_ticks_usec() - roundi(_finale_frames * 1000000.0 / 60.0)
