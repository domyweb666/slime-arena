extends Node
## 布娃娃的測試、連續截圖與短片（正常遊玩不會載入）。
## 測試：godot --headless --path . --fixed-fps 60 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll
## 截圖：godot --path . --fixed-fps 60 --resolution 400x360 res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --shots（存到 .autotest/ragdoll/；--only=名字 只拍一段）
## 短片：godot --path . --fixed-fps 60 --resolution 1280x720 --write-movie 檔名.avi res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --movie
## 效能：godot --path . --resolution 1280x720 --disable-vsync res://scenes/debug/RagdollTest.tscn -- --autotest-ragdoll --perf（十人混戰，開與關各量一段）
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const FLAG := "--autotest-ragdoll"
const SHOTS_FLAG := "--shots"
const MOVIE_FLAG := "--movie"
const PERF_FLAG := "--perf"
const PERF_TIME := 15.0
const ONLY_FLAG := "--only="
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/ragdoll/"
## 連續截圖：幾幀一張（60 幀制，3 幀是 0.05 秒）、一列幾張。
const SHOT_EVERY := 3
const SHEET_COLUMNS := 5
const BRAWL_TIME := 60.0
## 骨頭離腰最遠、離地最低、離牆最多超出多少公尺才算正常。
const MAX_REACH := 1.45
const MAX_SINK := 0.12
const MAX_OUT := 0.25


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
	await _test_flinch()
	await _test_same_rules()
	await _test_launch()
	await _test_wall()
	await _test_death()
	await _test_limit()
	await _test_repeated_hits()
	await _test_pauses()
	await _test_off()
	await _test_gear()
	await _test_result_stage()
	await _test_brawl()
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
		_check(stopped_at > 0 and stopped_at < 84, "第三級：第 %d 幀停下來" % stopped_at)
		_check(shown > 70 and shown < 115, "第三級：%d 幀後退場" % shown)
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
func _test_brawl() -> void:
	await _open_match(10)
	_start_brawl()
	var worst := _new_worst()
	var ticks := roundi(BRAWL_TIME * 60.0)
	var busiest := 0
	var counts := {Ragdoll.Mode.FLY: 0, Ragdoll.Mode.DEAD: 0}
	for i in ticks:
		await _frames(1)
		busiest = maxi(busiest, Ragdoll.running_count())
		_gm.match_manager.time_left = Cfg.data.match_duration - 5.0
		for character in _gm.characters:
			var mode := character.visual.ragdoll().mode()
			if mode != Ragdoll.Mode.OFF:
				_note_worst(worst, character)
			if counts.has(mode):
				counts[mode] += 1
	print("[ragdoll] 混戰 %.0f 秒：打飛 %d 幀、打倒 %d 幀" % [BRAWL_TIME, counts[Ragdoll.Mode.FLY], counts[Ragdoll.Mode.DEAD]])
	_check(counts[Ragdoll.Mode.FLY] > 100 and counts[Ragdoll.Mode.DEAD] > 100, "十人混戰真的有打起來")
	_check(busiest <= _config.max_active, "十人混戰：最多同時 %d 具" % busiest)
	_check_worst(worst, "十人混戰")


# ---------- 量骨頭 ----------

func _new_worst() -> Dictionary:
	return {"reach": 0.0, "sink": 0.0, "out": 0.0, "high": 0.0, "bone": &"", "knee": 0.0}


func _note_worst(worst: Dictionary, character: SlimeCharacter) -> void:
	var skeleton := _skeleton_of(character)
	var at := skeleton.global_transform
	var size := at.basis.get_scale().x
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


func _check_worst(worst: Dictionary, label: String) -> void:
	_check(worst["reach"] < MAX_REACH, "%s：骨頭沒有飛走（離腰最遠 %.2f）" % [label, worst["reach"]])
	_check(worst["sink"] < MAX_SINK, "%s：沒有穿進地面（最低 -%.2f，%s）" % [label, worst["sink"], worst["bone"]])
	_check(worst["out"] < MAX_OUT, "%s：沒有穿牆（%.2f）" % [label, worst["out"]])
	_check(worst["high"] < 7.0, "%s：沒有彈到天上（最高 %.1f）" % [label, worst["high"]])
	_check(worst["knee"] < 20.0, "%s：膝蓋沒有反折（%.0f 度）" % [label, worst["knee"]])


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
		await _open_match(4)
		if not (shot[5] as Array).is_empty():
			var gear: Array[String] = []
			gear.assign(shot[5])
			_foe.visual.wear(gear)
		await _reset()
		_hide_screen_layers()
		await _strip(shot)


func _strip(shot: Array) -> void:
	_me.global_position = Vector3(0.0, 0.0, -7.0)
	_foe.global_position = shot[1]
	_foe.facing = Vector3(0.5, 0.0, 0.85).normalized()
	var lens := Camera3D.new()
	lens.fov = 38.0
	_gm.add_child(lens)
	lens.make_current()
	await _frames(25)
	_hit(_foe, shot[3], shot[2])
	var cells: Array[Image] = []
	for i in shot[4]:
		var focus := _bone_at(_foe, &"hips")
		focus.y = 0.9
		lens.look_at_from_position(focus + Vector3(0.0, 4.0, 5.6), focus)
		await RenderingServer.frame_post_draw
		cells.append(get_viewport().get_texture().get_image())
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
		&"kill_melee": victim.receive_melee(_me, 999, direction.normalized(), 0.0)


# ---------- 短片 ----------

func _film() -> void:
	await _open_match(4)
	await _reset()
	_me.global_position = Vector3(-1.5, 0.0, 0.0)
	_foe.global_position = Vector3(0.3, 0.0, 0.0)
	await _frames(40)
	# 三段普攻：前兩下輕推，第三下踉蹌。
	for i in 3:
		_me.melee.request_attack()
		await _frames(4)
		while _me.melee.is_attacking():
			await _frames(1)
	await _frames(30)
	# 跳斬打飛，再補一刀打倒。
	for i in 2:
		_foe.global_position = Vector3(1.0, 0.0, 0.0)
		_me.global_position = Vector3(-3.5, 0.0, 0.0)
		_me.slash.reset()
		_foe.health.hp = 100 if i == 0 else 10
		await _frames(12)
		_me.slash.release_toward(Vector3(0.2, 0.0, 0.0))
		await _frames(100 if i == 0 else 130)
	await _open_match(10)
	_start_brawl()
	await _frames(60 * 6)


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
func _open_match(fighters: int) -> void:
	MatchRules.next = MatchRules.create(fighters, 99)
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
