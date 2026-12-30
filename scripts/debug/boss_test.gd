extends Node
## 第二大關（鐵牆、獵人）與第三大關（冠軍）頭目的測試（正常遊玩不會載入）：帶誰、血量、頭目版的招式與數字、紅色警示至少 0.6 秒、
## 血剩一半換招、換招後的新招、三個人輪流上（同時打得到玩家的最多兩個、頭目的招式一定排得到）、登場牌，還有聯賽版沒被動到。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/BossTest.tscn -- --autotest-boss
## 加 --autotest-shots（不要 headless）：換招與新招截圖到 .autotest/bosses/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const BossKind := preload("res://scripts/run/kinds/boss_kind.gd")
const Guard := preload("res://scripts/run/kinds/wall_guard.gd")
const Throw := preload("res://scripts/run/kinds/spear_throw.gd")
const Leap := preload("res://scripts/run/kinds/champion_leap.gd")
const FLAG := "--autotest-boss"
const SHOTS_FLAG := "--autotest-shots"
const SHOT_DIR := "res://.autotest/bosses/"
const MATCH := "res://scenes/main/Main.tscn"
const Phase := SignatureMove.Phase
## 紅色出現到打到人最少幾秒（差一幀以內算到）。
const MIN_RED := 0.6
const FRAME := 0.02
## 頭目的招式最晚第幾秒要出第一次：開場冷卻 SignatureMove.FIRST_WAIT，加上等時機的 PATIENCE（玩家站著不動，鐵牆等不到「有人逼近」），
## 再留 2 秒（玩家被小兵打飛到出招距離外，他要再走過去；20 個種子量到最晚 9.2 秒，修好之前是 9～20 秒或整場沒出）。
const FIRST_MOVE_BY := SignatureMove.FIRST_WAIT + SignatureMove.PATIENCE + 2.0
## 每個頭目：帶的小兵、血、自己的跳斬多痛、頭目版的招式、聯賽版的招式。
const BOSSES: Dictionary[StringName, Dictionary] = {
	&"wall": {"helpers": [&"recruit", &"recruit", &"recruit"], "helper_damage": 0.7, "hp": 420, "slash": 35, "move": Guard, "league": "res://scripts/elite/moves/guard_move.gd"},
	&"spear": {"helpers": [&"monkey", &"recruit", &"recruit"], "helper_damage": 1.0, "hp": 420, "slash": 35, "move": Throw, "league": "res://scripts/elite/moves/spear_move.gd"},
	&"champion": {"helpers": [&"recruit", &"recruit"], "helper_damage": 0.8, "hp": 400, "slash": 25, "move": Leap, "league": "res://scripts/elite/moves/champion_move.gd"},
}

var _passes := 0
var _failures := 0
var _shots := false
var _gm: GameManager
var _me: SlimeCharacter
var _boss: SlimeCharacter
var _helpers: Array[SlimeCharacter] = []
var _real_files: Dictionary[String, PackedByteArray] = {}


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in OS.get_cmdline_user_args()
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	for path: String in [RunProgress.SAVE_PATH, AchievementProgress.SAVE_PATH]:
		_real_files[path] = _bytes(path)
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	seed(23)
	for id in BOSSES:
		await _test_station(id)
		await _test_change(id)
		await _test_team(id)
		await _test_league(id)
	await _test_wall()
	await _test_wall_late()
	await _test_spear()
	await _test_spear_late()
	await _test_champion()
	await _test_champion_late()
	await _test_intro()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[bosstest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 三個頭目都一樣的 ----------

func _test_station(id: StringName) -> void:
	await _open(id)
	var want: Dictionary = BOSSES[id]
	var entry := _station(id)
	var who: String = RunData.kind(id)["name"]
	_check(entry["venue"] == (&"rome" if id == &"champion" else &"stone") and entry["kind"] == RunData.StationKind.BOSS and entry["step"] == RunData.STEPS_PER_ACT and entry["act"] == (2 if id == &"champion" else 1) and entry["fighters"] == (want["helpers"] as Array).size() + 2 and entry["allied"] and entry["elites"] == [String(id)], "%s：大關的最後一步（鐵牆、獵人在第二大關石造場，冠軍在第三大關羅馬場）、玩家加頭目加小兵、對手同一隊" % who)
	_check(_helpers.map(func(helper: SlimeCharacter) -> StringName: return helper.kind.id) == want["helpers"], "%s：帶的小兵是 %s" % [who, want["helpers"]])
	_check(_boss.health.max_hp == want["hp"] and _boss.health.hp == want["hp"], "%s：血 %d" % [who, want["hp"]])
	var kind := _boss.kind as BossKind
	_check(kind != null and _boss.signature == kind.move and kind.move.get_script() == want["move"] and kind.move.id == String(id), "%s：招式是頭目版那一支" % who)
	# 這一站對手的跳斬照大關打折（RunData.foe_damage_of），頭目自己與小兵都算；招式不打折。
	# 順序：開場先打這一站的折（RunMatch.soften_foes），頭目登場時再打他小兵的折，兩次各自四捨五入。
	var station_scale := RunData.foe_damage_of(entry)
	_check(_boss.stats.slash_damage == roundi(want["slash"] * station_scale), "%s：自己的跳斬 %d 傷，這一站再打 %.2f 折" % [who, want["slash"], station_scale])
	_check(entry["zone_pace"] <= 0.3, "%s：羅馬場人少，圈比聯賽早縮" % who)
	_check(_boss.elite_id == String(id) and _boss.kill_worth >= 2, "%s：算頭目（金冠血條、登場牌看這個）" % who)
	await _frames(3)
	var tamed := true
	for helper in _helpers:
		var usual := 32 if helper.kind.id == &"monkey" else Cfg.data.slash_damage
		tamed = tamed and helper.stats.slash_damage == roundi(roundi(usual * station_scale) * float(want["helper_damage"]))
	_check(tamed, "%s：小兵的跳斬是平常的 %.1f 倍（%s）" % [who, want["helper_damage"], _helpers.map(func(helper: SlimeCharacter) -> int: return helper.stats.slash_damage)])
	_check(RunData.loot_for(_boss) == RunData.LOOT_BOSS, "%s：打倒拿 %d 個頭盔" % [who, RunData.LOOT_BOSS])
	_check(float(kind.move.data["warn"]) >= MIN_RED or float(kind.move.data.get("red", 0.0)) >= MIN_RED, "%s：第一個紅色警示至少 %.1f 秒" % [who, MIN_RED])


## 血剩一半：原地停一下、打不斷、變色，停完地上震一下，之後算換招了。
func _test_change(id: StringName) -> void:
	await _open(id)
	var who: String = RunData.kind(id)["name"]
	var kind := _boss.kind as BossKind
	var move := kind.move
	_stand(_boss, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(4, 0, 0), Vector3.LEFT)
	_park_helpers()
	_boss.health.hp = roundi(_boss.health.max_hp * 0.55)
	await _frames(3)
	_check(not kind.changed and not move.roaring, "%s：血還有一半以上不換招" % who)
	_boss.receive_hit(_me, 30, Vector3.LEFT)
	await _until(func() -> bool: return move.roaring, 4.0)
	_check(kind.changed and move.get(&"mad") == true and _boss.is_armored() and move.area == null and move.phase == Phase.WARN, "%s：剩一半就停下來，打不斷、地上沒有紅區" % who)
	_check(not _boss.blocks_from(_me.global_position, _me), "%s：停著的那一下正面也砸得到" % who)
	await _seconds(0.4)
	await _shot("%s_1_change" % id)
	_check(_boss.visual._meshes[0].material_overlay == kind._glow, "%s：變色" % who)
	var hp := _boss.health.hp
	_boss.receive_hit(_me, 20, Vector3.LEFT)
	_check(_boss.health.hp == hp - 20 and move.roaring, "%s：停著的時候挨打照樣扣血，不會被打斷" % who)
	var clock := [0.4]
	await _until(func() -> bool: clock[0] += get_process_delta_time(); return not move.roaring, 3.0)
	_check(absf(clock[0] - BossKind.ROAR_TIME) < 0.1 and _boss.can_act(), "%s：停 %.1f 秒就繼續打（量到 %.2f）" % [who, BossKind.ROAR_TIME, clock[0]])
	await _frames(2)
	_check(not kind._slam_due and move.cooldown_left <= BossKind.NEXT_WAIT, "%s：停完地上震一下，很快就出新招" % who)
	await _shot("%s_2_slam" % id)
	_boss.receive_hit(_me, 30, Vector3.LEFT)
	await _seconds(1.5)
	_check(not move.roaring and kind.changed, "%s：只換一次招" % who)


## 三個人都盯玩家，同時打得到玩家的最多兩個；頭目的招式不會被小兵擋到排不到。
func _test_team(id: StringName) -> void:
	await _open(id)
	var who: String = RunData.kind(id)["name"]
	_me.health.max_hp = 99999
	_me.health.hp = 99999
	_stand(_boss, Vector3(-4, 0, 0), Vector3.RIGHT)
	_stand(_helpers[0], Vector3(0, 0, 5), Vector3.BACK)
	_stand(_helpers[1], Vector3(0, 0, -5), Vector3.FORWARD)
	_stand(_me, Vector3(3, 0, 0), Vector3.LEFT)
	var foes: Array[SlimeCharacter] = [_boss]
	foes.append_array(_helpers)
	for foe in foes:
		_ai(foe, true)
	var most := 0
	var fought: Dictionary[SlimeCharacter, bool] = {}
	var clock := 0.0
	var first_move := -1.0
	for i in 60 * 30:
		var busy := foes.filter(_threatens_me)
		most = maxi(most, busy.size())
		for foe: SlimeCharacter in busy:
			fought[foe] = true
		if first_move < 0.0 and _boss.signature.is_threatening():
			first_move = clock
		await get_tree().process_frame
		clock += get_process_delta_time()
	_check(most <= TeamTurns.ATTACKERS, "%s：30 秒裡同時打得到玩家的最多 %d 個（量到 %d）" % [who, TeamTurns.ATTACKERS, most])
	_check(fought.has(_boss), "%s：頭目有出招" % who)
	_check(first_move >= 0.0 and first_move <= FIRST_MOVE_BY, "%s：頭目的招式排得到，第一次在第 %.1f 秒（最晚第 %.1f 秒）" % [who, first_move, FIRST_MOVE_BY])


## 這個人現在的出手打不打得到玩家（TeamTurns.threatens，kind_test 也用同一個算法）。原本是數 TeamTurns.is_attacking 的人數，
## 可是獵人的矛連自己人也射得中，小兵會往旁邊跳開躲矛：那一跳照樣佔名額，落點卻在四公尺外、傷不到玩家，量測裡超過兩個的每一次都是這種跳開。
func _threatens_me(foe: SlimeCharacter) -> bool:
	return TeamTurns.threatens(foe, _me)


## 聯賽的同一個人還是原本那一支招式、原本的數字。
func _test_league(id: StringName) -> void:
	var rules := MatchRules.create(4, 0, 28.0, 1)
	rules.elites.assign([String(id)])
	await _load(rules)
	var move := _boss.signature
	var entry := EliteData.entry(String(id))
	_check(move.get_script() == load(BOSSES[id]["league"]) and move.data == entry["move"] and _boss.kind == null, "聯賽的%s沒動到：招式與數字照舊" % entry["name"])
	_check(_boss.health.max_hp == roundi(Cfg.data.one_life_max_hp * float(entry["hp"])) and _boss.stats.slash_damage == Cfg.data.slash_damage, "聯賽的%s沒動到：血量與跳斬照舊" % entry["name"])


# ---------- 鐵牆 ----------

func _test_wall() -> void:
	await _open(&"wall")
	var move := _boss.signature as Guard
	_park_helpers()
	# 正面砸會被彈開、不扣血。
	_face_off(5.0)
	_freeze_guard(move)
	_check(move.start(_me), "鐵牆：出得了招")
	await _seconds(0.1)
	_me.slash.release_toward(Vector3.LEFT * 3.8)
	await _until(func() -> bool: return _me.state not in [SlimeCharacter.State.WINDUP, SlimeCharacter.State.AIRBORNE], 2.0)
	await _frames(2)
	_check(_boss.health.hp == _boss.health.max_hp and _me.state == SlimeCharacter.State.KNOCKBACK and _me.health.hp == _me.health.max_hp, "鐵牆：正面砸被彈開，兩邊都不扣血")
	move.interrupt()
	_boss.state = SlimeCharacter.State.FREE
	# 盾擊：紅色扇形亮滿 0.6 秒，30 傷。
	_face_off(2.0)
	_freeze_guard(move)
	move.start(_me)
	var red := await _red_time(move)
	await _until(func() -> bool: return move.phase != Phase.WARN, 4.0)
	await _frames(2)
	_check(red >= MIN_RED - FRAME, "鐵牆：盾擊的紅色扇形亮 %.2f 秒" % red)
	_check(_me.health.max_hp - _me.health.hp == 30, "鐵牆：盾擊 30 傷（扣了 %d）" % (_me.health.max_hp - _me.health.hp))
	# 站在背後不會被扇形撞到。
	await _until(func() -> bool: return not move.is_casting(), 3.0)
	_face_off(2.0)
	_stand(_me, _boss.global_position + Vector3.LEFT * 2.0, Vector3.RIGHT)
	_freeze_guard(move)
	move.start(_me)
	await _until(func() -> bool: return move.phase == Phase.REST or not move.is_casting(), 5.0)
	_check(_me.health.hp == _me.health.max_hp, "鐵牆：換招前站在他背後撞不到")


func _test_wall_late() -> void:
	await _open(&"wall")
	var move := _boss.signature as Guard
	_park_helpers()
	await _make_mad()
	_check(is_equal_approx(float(move.data["warn"]), 2.0) and float(move.data["red"]) >= MIN_RED, "鐵牆：換招後盾最多舉 2 秒")
	# 一整圈：站在背後也會被撞到。
	_face_off(9.0)
	_stand(_me, _boss.global_position + Vector3.LEFT * 2.5, Vector3.RIGHT)
	_freeze_guard(move)
	move.start(_me)
	var clock := [0.0]
	var red := await _red_time(move, clock)
	_check(move.area != null and move.area.kind == MoveArea.Kind.CIRCLE and is_equal_approx(move.area.radius, 3.4), "鐵牆：換招後盾擊是一整圈，半徑 3.4 公尺")
	await _shot("wall_3_ring")
	await _until(func() -> bool: clock[0] += get_process_delta_time(); return move.phase != Phase.WARN, 4.0)
	await _frames(2)
	_check(red >= MIN_RED - FRAME and clock[0] <= 2.1, "鐵牆：紅圈亮 %.2f 秒，從舉盾到撞一共 %.2f 秒" % [red, clock[0]])
	_check(_me.health.max_hp - _me.health.hp == 30, "鐵牆：站在背後照樣被撞到（扣了 %d）" % (_me.health.max_hp - _me.health.hp))
	# 跳起來就躲得過。
	await _until(func() -> bool: return not move.is_casting() and _me.can_act(), 4.0)
	_face_off(9.0)
	_stand(_me, _boss.global_position + Vector3.LEFT * 2.5, Vector3.RIGHT)
	_freeze_guard(move)
	move.start(_me)
	await _until(func() -> bool: return move.area != null and move.time_left() <= 0.3, 4.0)
	_me.slash.release_toward(Vector3.LEFT * 0.5)
	await _until(func() -> bool: return move.phase != Phase.WARN, 2.0)
	_check(_me.visual_height > Cfg.data.low_hit_height, "鐵牆：紅圈快滿時起跳，撞的那一刻人在空中（%.1f 公尺高）" % _me.visual_height)
	await _frames(2)
	_check(_me.health.hp == _me.health.max_hp, "鐵牆：跳起來就躲得過")
	# 跑出圈也躲得過：0.6 秒走得出 3.4 公尺的圈。
	_check(_me.stats.move_speed * MIN_RED > 3.4 - 2.5, "鐵牆：看到紅圈再跑也跑得出去")


# ---------- 獵人 ----------

func _test_spear() -> void:
	await _open(&"spear")
	var move := _boss.signature as Throw
	_park_helpers()
	_face_off(6.0)
	_check(move.start(_me), "獵人：出得了招")
	var red := await _red_time(move)
	await _until(func() -> bool: return _me.limits.has(StatusLimits.Kind.PULLED), 3.0)
	_check(red >= MIN_RED - FRAME, "獵人：紅條亮 %.2f 秒" % red)
	_check(_me.health.max_hp - _me.health.hp == 35, "獵人：矛 35 傷（扣了 %d）" % (_me.health.max_hp - _me.health.hp))
	await _seconds(0.6)
	_check(_boss.flat_distance_to(_me.global_position) < 2.6, "獵人：拉到面前（%.1f 公尺）" % _boss.flat_distance_to(_me.global_position))
	_check(move.is_unarmed() and move.stuck.size() == 1 and not _boss.can_slash() and not move.can_start() and move.errand() != Vector3.INF, "獵人：矛插在地上，拔回來之前不能跳斬、不能再丟")
	# 被拉過去再被小兵打一輪，滿血的人不會倒（瘦猴連跳兩下）。同隊同時出手最多 TeamTurns.ATTACKERS 個，算最痛的那幾個。
	var rounds: Array = _helpers.map(func(helper: SlimeCharacter) -> int: return helper.stats.slash_damage * (2 if helper.kind.id == &"monkey" else 1))
	rounds.sort()
	rounds.reverse()
	var worst := 35
	for hit: int in rounds.slice(0, TeamTurns.ATTACKERS):
		worst += hit
	_check(worst < _me.health.max_hp, "獵人：被拉過去加上同時能出手的 %d 個小兵各打一輪，滿血的人不會倒（最多扣 %d）" % [TeamTurns.ATTACKERS, worst])
	# 4 秒還沒拔到就拿備用的。
	await _until(func() -> bool: return _boss.can_act(), 3.0)
	var clock := [0.0]
	await _until(func() -> bool: clock[0] += get_process_delta_time(); return not move.is_unarmed(), 8.0)
	_check(clock[0] > 2.0 and move.stuck.is_empty() and not _boss.limits.has(StatusLimits.Kind.UNARMED), "獵人：一直沒去拔，過幾秒拿備用的（又等了 %.1f 秒）" % clock[0])
	# 小兵擋在中間：矛射中小兵、把小兵拉走，後面的玩家沒事。
	_face_off(7.0)
	var helper := _helpers[1]
	_stand(helper, _boss.global_position + Vector3.RIGHT * 4.0, Vector3.LEFT)
	move.cooldown_left = 0.0
	move.start(_me)
	await _until(func() -> bool: return move.phase == Phase.REST or not move.is_casting(), 4.0)
	await _seconds(0.6)
	_check(helper.health.hp == helper.health.max_hp - 35 and _boss.flat_distance_to(helper.global_position) < 2.6, "獵人：小兵擋在中間，矛射中小兵、把他拉走")
	_check(_me.health.hp == _me.health.max_hp, "獵人：躲在小兵後面的人沒事")


func _test_spear_late() -> void:
	await _open(&"spear")
	var move := _boss.signature as Throw
	_park_helpers()
	await _make_mad()
	_check(move.in_hand() == 2, "獵人：換招後手上有兩支矛")
	_face_off(6.0)
	_me.invuln_left = 0.0
	move.cooldown_left = 0.0
	move.start(_me)
	var first_red := await _red_time(move)
	var first_way := move.direction
	await _until(func() -> bool: return move.phase == Phase.ACTIVE, 2.0)
	# 第一支丟出去之後玩家換位置：第二支要重新瞄準。
	_stand(_me, _boss.global_position + Vector3(0, 0, 6.0), Vector3.FORWARD)
	await _until(func() -> bool: return move.throw == 1 and move.phase == Phase.WARN, 3.0)
	_check(move.stuck.size() == 1 and move.in_hand() == 1 and not move.is_unarmed(), "獵人：第一支插在地上，手上還有一支")
	await _shot("spear_3_second")
	var second_red := await _red_time(move)
	_check(first_red >= MIN_RED - FRAME and second_red >= MIN_RED - FRAME, "獵人：兩支的紅條都亮滿 0.6 秒（%.2f、%.2f）" % [first_red, second_red])
	_check(first_way.angle_to(move.direction) > 1.0, "獵人：第二支重新瞄準（轉了 %.0f 度）" % rad_to_deg(first_way.angle_to(move.direction)))
	await _until(func() -> bool: return move.phase == Phase.REST or not move.is_casting(), 3.0)
	_check(move.stuck.size() == 2 and move.is_unarmed() and not _boss.can_slash(), "獵人：兩支都丟完，兩支都插在地上，手上是空的")
	_check(_me.health.max_hp - _me.health.hp == 35, "獵人：第二支射中換了位置的人（扣了 %d）" % (_me.health.max_hp - _me.health.hp))
	# 自己走過去拔：拔回一支就能再丟，這次只丟一支。
	await _until(func() -> bool: return _boss.can_act(), 3.0)
	_stand(_me, Vector3(9, 0, 9), Vector3.LEFT)
	_me.invuln_left = 30.0
	_ai(_boss, true)
	var clock := [0.0]
	await _until(func() -> bool: clock[0] += get_process_delta_time(); return not move.is_unarmed(), 5.0)
	_ai(_boss, false)
	_boss.move_input = Vector2.ZERO
	_check(clock[0] < 4.0 and move.in_hand() >= 1, "獵人：自己走過去拔回一支（花 %.1f 秒）" % clock[0])
	if move.in_hand() == 1:
		_me.invuln_left = 0.0
		_stand(_me, _boss.global_position + _boss.facing * 5.0, -_boss.facing)
		move.cooldown_left = 0.0
		_check(move.start(_me), "獵人：拔回一支就能再丟")
		await _until(func() -> bool: return move.phase == Phase.REST or not move.is_casting(), 3.0)
		_check(move.throw == 0 and move.is_unarmed(), "獵人：手上只有一支就只丟一支")
	# 倒下：地上的矛收乾淨。
	_boss.receive_hit(_me, 9999, Vector3.LEFT)
	await _frames(3)
	_check(not _boss.is_alive() and move.stuck.is_empty(), "獵人：倒下後地上的矛收掉")


# ---------- 冠軍 ----------

func _test_champion() -> void:
	await _open(&"champion")
	var move := _boss.signature as Leap
	_park_helpers()
	_face_off(4.0)
	_check(move.start(_me), "冠軍：出得了招")
	# 每個紅區從亮到打到人多久：三個落點（預告加飛過來）、一圈震波。玩家站著不動，全部吃到。
	_me.health.max_hp = 600
	_me.health.hp = 600
	# reds 一個紅區一格（第幾跳，3 是震波）：亮著、還打不到人的秒數。
	var reds: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var hits: Array[int] = []
	var seen := [_me.health.hp]
	await _until(func() -> bool:
		if move.area != null and (move.phase == Phase.WARN or move.is_airborne()):
			reds[move.jump] += get_process_delta_time()
			# 一直站在紅區正中間。
			if _me.flat_distance_to(move.area.origin) > 0.1:
				_me.stand_at(move.area.origin, Vector3.LEFT)
		if _me.health.hp != seen[0]:
			hits.append(int(seen[0]) - _me.health.hp)
			seen[0] = _me.health.hp
		return move.phase == Phase.REST or not move.is_casting()
	, 12.0)
	_check(reds.all(func(seconds: float) -> bool: return seconds >= MIN_RED - FRAME), "冠軍：三個落點、一圈震波，紅色都亮滿 0.6 秒（%s）" % [reds])
	_check(hits == [28, 28, 28, 22], "冠軍：三連跳各 28、震波 22（%s）" % [hits])
	_check(move.waves_done == 0, "冠軍：換招前震波只有一圈")


func _test_champion_late() -> void:
	await _open(&"champion")
	var move := _boss.signature as Leap
	_park_helpers()
	await _make_mad()
	_face_off(4.0)
	_me.health.max_hp = 600
	_me.health.hp = 600
	move.cooldown_left = 0.0
	move.start(_me)
	# 三跳先躲開，只看震波。
	await _skip_jumps(move)
	var waves: Array[float] = []
	var hits: Array[int] = []
	var seen := [0.0, _me.health.hp]
	await _until(func() -> bool:
		if move.phase == Phase.WARN:
			seen[0] += get_process_delta_time()
		elif seen[0] > 0.0:
			waves.append(seen[0])
			seen[0] = 0.0
		if _me.health.hp != seen[1]:
			hits.append(int(seen[1]) - _me.health.hp)
			seen[1] = _me.health.hp
			_me.stand_at(move.area.origin + Vector3.LEFT * 3.0, Vector3.RIGHT)
		return move.phase == Phase.REST or not move.is_casting()
	, 8.0)
	_check(waves.size() == 2 and move.waves_done == 1, "冠軍：換招後震波連放兩圈")
	_check(waves.size() == 2 and waves[0] >= MIN_RED - FRAME and absf(waves[1] - 0.7) < FRAME * 2.0, "冠軍：兩圈各預告 %s 秒" % [waves])
	_check(hits == [22, 22], "冠軍：站著不動兩圈都吃到，各 22（%s）" % [hits])
	_check(move.phase == Phase.REST and is_equal_approx(move.phase_length, 1.5), "冠軍：放完停 1.5 秒")
	# 第二輪：兩圈各跳一次就都躲得過。
	await _until(func() -> bool: return not move.is_casting() and _boss.can_act(), 4.0)
	_face_off(4.0)
	_me.health.max_hp = 600
	_me.health.hp = 600
	move.cooldown_left = 0.0
	move.start(_me)
	await _skip_jumps(move)
	var jumps := [0, -1]
	await _until(func() -> bool:
		var wave_in := move.wave_reaches_in(_me.global_position)
		if _me.can_slash() and wave_in <= _me.slash.next_windup_time() + AIController.WAVE_AIR_AHEAD and _me.slash.release_toward(Vector3.LEFT * 0.5):
			jumps[0] += 1
			jumps[1] = _me.slash.charges()
		return move.phase == Phase.REST or not move.is_casting()
	, 8.0)
	_check(jumps[0] == 2 and _me.health.hp == 600, "冠軍：存的兩跳各躲一圈，兩圈都躲得過（跳了 %d 次，扣了 %d）" % [jumps[0], 600 - _me.health.hp])
	_check(jumps[1] == 0, "冠軍：第二圈跳起來的時候，手上沒有跳可以反擊")


## 三跳的時候玩家先打不到（他就原地往前跳），等震波開始預告，玩家站到離圓心 3 公尺、滿兩跳。
func _skip_jumps(move: Leap) -> void:
	await _until(func() -> bool:
		_me.invuln_left = 1.0
		return move.jump == 3 and move.phase == Phase.WARN
	, 8.0)
	_stand(_me, move.area.origin + Vector3.LEFT * 3.0, Vector3.RIGHT)
	_me.invuln_left = 0.0
	_me.health.max_hp = 600
	_me.health.hp = 600


# ---------- 登場牌 ----------

func _test_intro() -> void:
	for id in BOSSES:
		await _open(id)
		var entry := EliteData.entry(String(id))
		var intro := EliteIntro.new()
		intro.setup(_gm.characters, _gm.camera_rig.camera, "測試 %s" % id)
		_gm.add_child(intro)
		await _frames(3)
		_check(intro.elites == ([_boss] as Array[SlimeCharacter]) and get_tree().paused, "%s：登場牌只帶過頭目，放的時候整場停住" % entry["name"])
		_check(intro._name_label.text == entry["name"] and intro._line_label.text == entry["line"] and intro._icon.texture != null, "%s：登場牌有頭像、名字與那一句破解法" % entry["name"])
		await _shot("%s_0_intro" % id)
		intro._skip = true
		await _frames(3)
		_check(not get_tree().paused and not is_instance_valid(intro), "%s：登場牌放完就開打" % entry["name"])


# ---------- 工具 ----------

func _station(id: StringName) -> Dictionary:
	return RunData.station(StringName("boss_%s" % id))


## 直接開這個頭目那一站（不照路線走）。只在記憶體裡，不存檔。
func _open(id: StringName) -> void:
	var entry := _station(id)
	RunProgress.forget()
	var run := RunProgress.current()
	run.station = entry["id"]
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	await _load(RunData.match_rules(entry))


func _load(rules: MatchRules) -> void:
	if rules.run_station == &"":
		RunProgress.playing = false
	CareerProgress.playing = false
	LeagueProgress.playing = false
	var old_id := _gm.get_instance_id() if is_instance_valid(_gm) else 0
	MatchRules.next = rules
	get_tree().change_scene_to_file(MATCH)
	await get_tree().process_frame
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.get_instance_id() != old_id and scene.is_node_ready()
	, 10.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	if _gm.crowd != null:
		_gm.crowd.process_mode = Node.PROCESS_MODE_DISABLED
	_me = _gm.player
	_boss = _gm.characters[1]
	_helpers.assign(_gm.characters.slice(2))
	for character in _gm.characters:
		character.invuln_left = 0.0
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)


## 頭目站中間偏左、面向右，玩家在他正前方 distance 公尺；招式馬上可以出。
func _face_off(distance: float) -> void:
	_stand(_boss, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(-3 + distance, 0, 0), Vector3.LEFT)
	_boss.signature.cooldown_left = 0.0


## 小兵站到遠遠的角落，不干擾。
func _park_helpers() -> void:
	# 前兩個站兩邊，第三個站中間靠後（頭目帶三個小兵的那幾站）。
	var spots: Array[Vector3] = [Vector3(-6.0, 0, 9.5), Vector3(6.0, 0, 9.5), Vector3(0.0, 0, 11.0)]
	for i in _helpers.size():
		_stand(_helpers[i], spots[i], Vector3.FORWARD)


## 鐵牆舉盾時不轉身、不走，砸到那一刻的面向才算數。
func _freeze_guard(move: SignatureMove) -> void:
	move.data["turn_deg"] = 0.0
	move.data["speed"] = 0.0


## 把頭目打到換招，等他停完。
func _make_mad() -> void:
	var kind := _boss.kind as BossKind
	_stand(_boss, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(6, 0, 0), Vector3.LEFT)
	_boss.health.hp = roundi(_boss.health.max_hp * 0.5)
	await _until(func() -> bool: return kind.changed, 3.0)
	await _until(func() -> bool: return not kind.move.roaring and _boss.can_act(), 3.0)
	await _frames(2)


## 從現在等到紅區亮起來，再量它亮到出招（WARN 結束）一共幾秒。clock 有給就把等的時間也加進去。
func _red_time(move: SignatureMove, clock: Array = [0.0]) -> float:
	await _until(func() -> bool: clock[0] += get_process_delta_time(); return move.area != null or not move.is_casting(), 5.0)
	var red := [0.0]
	var cast := move.casts
	await _until(func() -> bool:
		if move.phase != Phase.WARN or move.casts != cast:
			return true
		red[0] += get_process_delta_time()
		clock[0] += get_process_delta_time()
		return false
	, 5.0)
	return red[0]


func _ai(character: SlimeCharacter, on: bool) -> void:
	for child in character.get_children():
		if child is AIController:
			child.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _stand(character: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	character.stand_at(at, at + toward)
	character.health.reset()
	character.slash.reset()
	# 站定時會從小長大，截圖要看得到人。
	character.visual._appear = 1.0


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## 遊戲時間。
func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## limit 是遊戲時間。
func _until(ready: Callable, limit: float) -> void:
	var clock := 0.0
	while not ready.call():
		clock += get_process_delta_time()
		if clock > limit:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOT_DIR + shot_name + ".png"))


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[bosstest] PASS %s" % what)
	else:
		_failures += 1
		print("[bosstest] FAIL: %s" % what)
