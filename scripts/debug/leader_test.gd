extends Node
## 硬仗帶隊的人（陀螺、裂地、三連跳）與小兵網手的測試（正常遊玩不會載入）：排在哪一站、血量、招式與數字、
## 紅色警示至少 0.6 秒、躲不躲得掉、致命跳斬不會一下打倒帶隊的人、網手是小兵、網加招式不會連到不能動，還有聯賽版沒被動到。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/LeaderTest.tscn -- --autotest-leader

const LeaderKind := preload("res://scripts/run/kinds/leader_kind.gd")
const NetKind := preload("res://scripts/run/kinds/net_kind.gd")
const Throw := preload("res://scripts/run/kinds/net_throw.gd")
const Leap := preload("res://scripts/run/kinds/champion_leap.gd")
const FLAG := "--autotest-leader"
const MATCH := "res://scenes/main/Main.tscn"
const Phase := SignatureMove.Phase
const Limit := StatusLimits.Kind
## 紅色出現到打到人最少幾秒（差一幀以內算到）。
const MIN_RED := 0.6
const FRAME := 0.02
## 每個帶隊的人：在哪一站、第幾站、血、聯賽版的招式。
const LEADERS: Dictionary[StringName, Dictionary] = {
	&"spin": {"stations": [&"pen"], "act": 1, "hp": 156, "league": "res://scripts/elite/moves/spin_move.gd"},
	&"crack": {"stations": [&"bounty"], "act": 1, "hp": 180, "league": "res://scripts/elite/moves/crack_move.gd"},
	&"triple": {"stations": [&"spikepit"], "act": 1, "hp": 180, "league": "res://scripts/elite/moves/triple_move.gd"},
}
## 有網手的站。
const NET_STATIONS: Array[StringName] = [&"brazier", &"ring", &"pen", &"siege"]
## 玩家連著被打飛、暈著、被網住（跳不起來）最長可以幾秒。
const HELD_LIMIT := 2.5

var _passes := 0
var _failures := 0
var _gm: GameManager
var _me: SlimeCharacter
var _foes: Array[SlimeCharacter] = []
var _real_files: Dictionary[String, PackedByteArray] = {}


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for path: String in [RunProgress.SAVE_PATH, AchievementProgress.SAVE_PATH]:
		_real_files[path] = _bytes(path)
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	seed(29)
	for id in LEADERS:
		await _test_station(id)
		await _test_lethal(id)
		await _test_league(id)
	await _test_spin()
	await _test_crack()
	await _test_triple()
	await _test_siege()
	await _test_net_table()
	await _test_net()
	await _test_net_first_touched()
	await _test_net_lethal()
	await _test_net_with_leader()
	await _test_intro()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	if FileAccess.file_exists(RunProgress.TEST_PATH):
		DirAccess.remove_absolute(RunProgress.TEST_PATH)
	print("[leadertest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 三個帶隊的人都一樣的 ----------

func _test_station(id: StringName) -> void:
	var want: Dictionary = LEADERS[id]
	var who: String = RunData.kind(id)["name"]
	for station_id: StringName in want["stations"]:
		var listed := RunData.station(station_id)
		_check(listed["act"] == want["act"] and listed["hard"] and listed["rare"] and listed["elites"] == [String(id)] and listed["kinds"][0] == id, "%s：排在%s的硬仗「%s」，帶頭" % [who, RunData.ACT_NAMES[want["act"]], listed["name"]])
	await _open(want["stations"][0])
	var lead := _foes[0]
	var entry := RunData.station(want["stations"][0])
	_check(lead.health.max_hp == want["hp"] and lead.health.max_hp == roundi(int(entry["opponent_hp"]) * float(EliteData.entry(String(id))["hp"])), "%s：血 %d（同場新兵的 %.1f 倍）" % [who, want["hp"], EliteData.entry(String(id))["hp"]])
	var kind := lead.kind as LeaderKind
	_check(kind != null and lead.signature == kind.move and kind.move.id == String(id) and kind.move.get_script() == load(want["league"]), "%s：招式是舊聯賽那一招" % who)
	_check(kind != null and not is_same(kind.move.data, EliteData.entry(String(id))["move"]), "%s：參數是自己的一份，改了不會動到聯賽" % who)
	_check(float(kind.move.data["warn"]) >= MIN_RED, "%s：第一個紅色警示至少 %.1f 秒（%.2f）" % [who, MIN_RED, kind.move.data["warn"]])
	_check(lead.elite_id == String(id) and lead.display_name == who, "%s：名牌寫「%s」，登場牌、金色腳圈看得出他帶隊" % [who, who])
	_check(Boons.is_big_foe(lead) and not RunData.is_boss_kind(id) and RunData.loot_for(lead) == RunData.LOOT_NORMAL, "%s：不是頭目（打倒拿 %d 個頭盔），但致命跳斬認得他" % [who, RunData.LOOT_NORMAL])
	# 帶隊的人自己不打折，只照這一站（沒寫就是那一大關，RunData.foe_damage_of）的折扣；同場的小兵也一樣。
	var station_slash := roundi(Cfg.data.slash_damage * RunData.foe_damage_of(entry))
	_check(lead.stats.slash_damage == station_slash, "%s：自己的跳斬只照這一站打 %.2f 折（%d）" % [who, RunData.foe_damage_of(entry), lead.stats.slash_damage])
	await _frames(3)
	var recruits := _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.kind.id == &"recruit")
	_check(recruits.all(func(foe: SlimeCharacter) -> bool: return foe.stats.slash_damage == station_slash and foe.health.max_hp == entry["opponent_hp"]), "%s：各打各的，小兵的跳斬跟他一樣只照這一站的折扣（他不另外幫小兵打折）" % who)


## 致命跳斬砸到帶隊的人：扣 150，不會一下就倒。
func _test_lethal(id: StringName) -> void:
	await _open(LEADERS[id]["stations"][0], false)
	var who: String = RunData.kind(id)["name"]
	var lead := _foes[0]
	var big_hit := int(RunData.boon(&"boon_lethal")["big_hit"])
	_park(_foes.slice(1))
	_stand(_me, Vector3(-4, 0, 3), Vector3.RIGHT)
	Boons.apply(_me, &"boon_lethal")
	await _frames(2)
	_stand_foe(lead, Vector3(-1, 0, 3), Vector3.LEFT)
	_check(_me.slash.release_toward(Vector3(3, 0, 0)), "%s：玩家跳得出去" % who)
	await _until(func() -> bool: return lead.health.hp != lead.health.max_hp, 5.0)
	_check(lead.is_alive() and lead.health.max_hp - lead.health.hp == big_hit, "%s：被致命跳斬砸中扣 %d、不會一下就倒（扣了 %d，剩 %d）" % [who, big_hit, lead.health.max_hp - lead.health.hp, lead.health.hp])
	_check(not Boons.of(_me).lethal_left(), "%s：那一下算用掉致命" % who)


## 聯賽的同一個人還是原本的數字。
func _test_league(id: StringName) -> void:
	var rules := MatchRules.create(4, 0, 24.0, 1)
	rules.elites.assign([String(id)])
	await _load(rules)
	var lead := _foes[0]
	var entry := EliteData.entry(String(id))
	_check(lead.signature.get_script() == load(LEADERS[id]["league"]) and lead.signature.data == entry["move"] and lead.kind == null, "聯賽的%s沒動到：招式與數字照舊" % entry["name"])
	_check(lead.health.max_hp == roundi(Cfg.data.one_life_max_hp * float(entry["hp"])), "聯賽的%s沒動到：血量照舊" % entry["name"])


# ---------- 陀螺 ----------

func _test_spin() -> void:
	await _open(&"pen", false)
	var lead := _foes[0]
	var move := lead.signature
	_park(_foes.slice(1))
	# 站著不動：落地那一下 30，接著被旋風刮到每下 16。
	_face_off(lead, 5.0)
	_big_hp(_me)
	move.start(_me)
	var red := await _red_until_hit(move)
	_check(red >= MIN_RED - FRAME, "陀螺：紅圈亮到落地 %.2f 秒（至少 %.1f）" % [red, MIN_RED])
	_check(is_equal_approx(move.area.radius, 2.4), "陀螺：紅圈跟旋風一樣大（半徑 2.4 公尺）")
	await _until(func() -> bool: return move.get(&"jump") == 1 or not move.is_casting(), 3.0)
	_check(_lost(_me) == 30, "陀螺：落地那一下 30 傷（扣了 %d）" % _lost(_me))
	var ticks: Array[int] = []
	var seen := [_me.health.hp, 0.0]
	await _until(func() -> bool:
		if move.call(&"is_spinning"):
			seen[1] += get_process_delta_time()
			# 一直貼著他站（被打也不退開、不離地）。
			_me.stand_at(lead.global_position + Vector3(1.0, 0, 0), lead.global_position)
		if _me.health.hp != seen[0]:
			ticks.append(int(seen[0]) - _me.health.hp)
			seen[0] = _me.health.hp
		return move.phase == Phase.REST or not move.is_casting()
	, 6.0)
	_check(seen[1] >= 1.8 - FRAME and seen[1] < 2.0, "陀螺：轉 1.8 秒（每打到一下會頓一下，量到 %.2f）" % seen[1])
	_check(ticks.size() == 3 and ticks.all(func(hit: int) -> bool: return hit == 16), "陀螺：貼著他站每 0.5 秒挨一下 16（%s）" % [ticks])
	_check(move.phase == Phase.REST and move.dizzy and is_equal_approx(move.phase_length, 1.5) and move.is_exposed(), "陀螺：轉完頭暈 1.5 秒，這時候砸他")
	await _until(func() -> bool: return not move.is_casting() and lead.can_act(), 4.0)
	# 看到紅圈就用跑的跑開：落地、旋風都碰不到。
	_face_off(lead, 5.0, Vector3(-6, 0, 0))
	_big_hp(_me)
	move.cooldown_left = 0.0
	move.start(_me)
	await _until(func() -> bool:
		_run_from(move.area.origin if move.area != null else lead.global_position)
		return move.phase == Phase.REST or not move.is_casting()
	, 8.0)
	_check(_lost(_me) == 0, "陀螺：看到紅圈用跑的跑開，整招都碰不到（扣了 %d）" % _lost(_me))


# ---------- 裂地 ----------

func _test_crack() -> void:
	await _open(&"bounty", false)
	var lead := _foes[0]
	var move := lead.signature
	_park(_foes.slice(1))
	_face_off(lead, 6.0)
	_big_hp(_me)
	move.start(_me)
	_check(move.area != null and is_equal_approx(move.area.length, 10.0) and is_equal_approx(move.area.half_width, 0.8), "裂地：紅色長條 10 公尺長、1.6 公尺寬")
	var red := await _red_until_hit(move)
	_check(red >= 0.8 - FRAME and red < 1.2, "裂地：紅條亮到裂縫衝到 %.2f 秒（紅條本身 0.8 秒）" % red)
	await _until(func() -> bool: return _lost(_me) > 0 or not move.is_threatening(), 3.0)
	_check(_lost(_me) == 45 and _me.limits.has(Limit.DAZED) and _me.limits.time_left(Limit.DAZED) <= 0.4, "裂地：站在紅條裡 45 傷、暈 0.4 秒（扣了 %d）" % _lost(_me))
	await _until(func() -> bool: return move.phase == Phase.REST or not move.is_casting(), 3.0)
	_check(move.phase == Phase.REST and is_equal_approx(move.phase_length, 1.2) and move.is_exposed(), "裂地：劍卡在地上 1.2 秒，這時候砸他")
	await _until(func() -> bool: return not move.is_casting() and lead.can_act(), 4.0)
	# 看到紅條往旁邊跑。
	_face_off(lead, 6.0)
	_big_hp(_me)
	move.cooldown_left = 0.0
	move.start(_me)
	await _until(func() -> bool:
		_me.move_input = Vector2(0, 1)
		return move.phase == Phase.REST or not move.is_casting()
	, 6.0)
	_check(_lost(_me) == 0 and not _me.limits.has(Limit.DAZED), "裂地：看到紅條往旁邊跑就躲得掉（扣了 %d）" % _lost(_me))


# ---------- 三連跳 ----------

func _test_triple() -> void:
	await _open(&"spikepit", false)
	var lead := _foes[0]
	var move := lead.signature as TripleMove
	_park(_foes.slice(1))
	_check(not move is Leap and move.get_script() == load(LEADERS[&"triple"]["league"]) and move.wave_reaches_in(lead.global_position) == INF, "三連跳：不是冠軍那一支，跳完沒有震波")
	var champion: Dictionary = EliteData.entry("champion")["move"]
	_check(float(move.data["next_warn"]) > float(champion["next_warn"]) and int(move.data["jumps"]) == 3, "三連跳：後兩跳的紅圈亮得比冠軍久（%.2f 比 %.2f），跳得比他慢" % [move.data["next_warn"], champion["next_warn"]])
	_check(int(move.data["damage"]) * 3 < Cfg.data.one_life_max_hp, "三連跳：滿血的人三下全中還活著（%d×3 比 %d）" % [move.data["damage"], Cfg.data.one_life_max_hp])
	# 站著不動：三下都吃到。
	_face_off(lead, 5.0)
	_big_hp(_me)
	move.start(_me)
	var reds: Array[float] = []
	var warns: Array[float] = []
	var hits: Array[int] = []
	var seen := [0.0, 0.0, _me.health.hp, 0]
	var spot := _me.global_position
	await _until(func() -> bool:
		var delta := get_process_delta_time()
		# 釘在原地（被打飛也拉回來）：每一跳都落在他頭上，也是紅圈最短的情況。
		_me.stand_at(spot, lead.global_position)
		if move.phase == Phase.WARN:
			seen[0] += delta
			seen[1] += delta
		elif move.phase == Phase.ACTIVE:
			seen[1] += delta
		if move.jump != seen[3] or move.phase == Phase.REST:
			# 落地了：這一跳的紅圈一共亮多久、起跳前亮多久。
			if seen[1] > 0.0:
				reds.append(seen[1])
				warns.append(seen[0])
			seen[0] = 0.0
			seen[1] = 0.0
			seen[3] = move.jump
		if _me.health.hp != seen[2]:
			hits.append(int(seen[2]) - _me.health.hp)
			seen[2] = _me.health.hp
		return move.phase == Phase.REST or not move.is_casting()
	, 10.0)
	_check(reds.size() == 3 and reds.all(func(red: float) -> bool: return red >= MIN_RED - FRAME), "三連跳：三個紅圈從亮到落地都至少 %.1f 秒（%s）" % [MIN_RED, reds])
	_check(warns.size() == 3 and absf(warns[0] - 0.7) < FRAME * 2.0 and warns.slice(1).all(func(warn: float) -> bool: return warn >= 0.5 - FRAME and warn < 0.7), "三連跳：起跳前紅圈先亮 0.7、0.5、0.5 秒（打到人會多頓一下，量到 %s）" % [warns])
	_check(hits == [34, 34, 34], "三連跳：站著不動三下都吃到，各 34（%s）" % [hits])
	_check(move.phase == Phase.REST and is_equal_approx(move.phase_length, 1.2) and move.is_exposed(), "三連跳：第三次落地停 1.2 秒，這時候砸他")
	await _until(func() -> bool: return not move.is_casting() and lead.can_act(), 4.0)
	# 繞著場地一直跑：三下都躲得掉。
	_face_off(lead, 5.0, Vector3(1, 0, 0))
	_big_hp(_me)
	move.cooldown_left = 0.0
	move.start(_me)
	await _until(func() -> bool:
		var here := _me.global_position
		_me.move_input = Vector2(-here.z, here.x).normalized()
		return move.phase == Phase.REST or not move.is_casting()
	, 10.0)
	_check(_lost(_me) == 0, "三連跳：繞著場地一直跑，三下都躲得掉（扣了 %d）" % _lost(_me))


## 圍攻那一組：全部同一隊，招式跟跳斬一樣打 6 折。
func _test_siege() -> void:
	await _open(&"siege")
	var scale := float(RunData.hazard(&"siege")["damage_scale"])
	var lead := _foes[0]
	var net := _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.kind.id == &"net")[0] as SlimeCharacter
	_check(lead.kind is LeaderKind and lead.team != 0 and lead.team == net.team and lead.team != _me.team, "圍攻：三連跳、網手跟其他人同一隊")
	_check(int(lead.signature.data["damage"]) == roundi(34 * scale) and int(net.signature.data["damage"]) == roundi(10 * scale), "圍攻：三連跳每下 %d、網 %d（打 %.1f 折）" % [lead.signature.data["damage"], net.signature.data["damage"], scale * 10.0])
	_check(int(EliteData.entry("triple")["move"]["damage"]) == 34 and int(EliteData.entry("net")["move"]["damage"]) == 20, "圍攻：打折沒動到聯賽的數字")


# ---------- 網手 ----------

func _test_net_table() -> void:
	for station_id in NET_STATIONS:
		var entry := RunData.station(station_id)
		_check(&"net" in entry["kinds"] and not "net" in entry["elites"] and RunData.order_of(entry) >= 4, "網手：「%s」有他，是小兵不是帶隊的" % entry["name"])
	for entry in RunData.STATIONS:
		if RunData.is_fight(entry) and &"net" in entry["kinds"]:
			_check(not &"log" in entry["hazards"] and not &"champion" in entry["kinds"], "網手：不跟滾木、冠軍排在一起（%s）" % entry["name"])
	await get_tree().process_frame


func _test_net() -> void:
	await _open(&"brazier", false)
	var net := _foes[0]
	var kind := net.kind as NetKind
	var move := net.signature
	_park(_foes.slice(1))
	_check(kind != null and net.health.max_hp == 90 and is_equal_approx(net.stats.body_scale, 1.0), "網手：血 90、體型跟一般人一樣")
	_check(net.display_name == "網手" and net.body_color == TeamPalette.COLORS[NetKind.COLOR_INDEX], "網手：名牌寫「網手」，青色")
	_check(net.elite_id.is_empty() and not Boons.is_big_foe(net) and net.kill_worth == 1 and RunData.loot_for(net) == RunData.LOOT_NORMAL, "網手：是小兵（沒有登場牌、金色腳圈）")
	_check(move != null and move == kind.move and move.get_script() == Throw and move.id == "net", "網手：招式是小兵版的網")
	var wait: Vector2 = move.data["wait"]
	_check(int(move.data["damage"]) == 10 and wait == Vector2(5.0, 7.0) and float(move.data["warn"]) >= MIN_RED, "網手：網 10 傷、5 到 7 秒丟一次、紅條至少 %.1f 秒" % MIN_RED)
	# 2026-12-30 多米：每個角色都要有原本的跳斬。網手也會跳，只是比較輕；網快好了就不起跳，留給網。
	move.cooldown_left = 5.0
	var can_slash := kind.ready_to_attack()
	move.cooldown_left = 0.5
	_check(can_slash and not kind.ready_to_attack(), "網手：平常會跳斬，網快好了（剩 0.5 秒）就留給網")
	move.cooldown_left = SignatureMove.FIRST_WAIT
	# 自己的 6 折跟這一站的折扣取比較低的那一個，不相乘（RunMatch.soften_foes）：第一大關也是 6 折，所以是 30，不是 18。
	var net_scale := minf(NetKind.SLASH_SCALE, RunData.foe_damage_of(RunData.station(&"brazier")))
	_check(net.stats.slash_damage == roundi(LeagueData.base_stats().slash_damage * net_scale) and net.stats.slash_damage == 30, "網手：跳斬只有平常的 6 折，跟這一站的折扣不相乘（%d）" % net.stats.slash_damage)
	for act in RunData.ACTS:
		var softened := _softened_slash(net, {"act": act})
		_check(softened == roundi(LeagueData.base_stats().slash_damage * minf(NetKind.SLASH_SCALE, RunData.ACT_TUNING[act]["foe_damage"])), "網手：%s的跳斬 %d，兩個折扣取低的那一個" % [RunData.ACT_NAMES[act], softened])
	_check(int(EliteData.entry("net")["move"]["damage"]) == 20 and (EliteData.entry("net")["move"]["wait"] as Vector2) == Vector2(8.0, 12.0), "網手：聯賽的漁夫沒動到")
	# 站著不動：被網住。
	_face_off(net, 5.0)
	move.start(_me)
	_check(move.area != null and is_equal_approx(move.area.length, 7.0) and is_equal_approx(move.area.half_width, 1.0), "網手：紅條 7 公尺長、2 公尺寬")
	var red := await _red_until_hit(move)
	_check(red >= MIN_RED - FRAME, "網手：紅條亮到網飛到 %.2f 秒（至少 %.1f）" % [red, MIN_RED])
	await _until(func() -> bool: return _me.limits.has(Limit.NETTED) or not move.is_threatening(), 3.0)
	_check(_lost(_me) == 10 and _me.limits.has(Limit.NETTED) and absf(_me.limits.time_left(Limit.NETTED) - 1.0) < FRAME * 2.0, "網手：被網住 1 秒、扣 10（扣了 %d）" % _lost(_me))
	_check(_me.can_act() and not _me.can_slash() and is_equal_approx(_me.current_move_speed(), _me.stats.move_speed * 0.75), "網手：被網住不能跳斬，還是可以跑（跑速 75%）")
	_check(move.phase == Phase.REST and is_equal_approx(move.phase_length, 1.0) and not net.can_act(), "網手：丟完站著收網 1 秒")
	var from := _me.global_position
	var clock := [0.0]
	await _until(func() -> bool:
		clock[0] += get_process_delta_time()
		_me.move_input = Vector2(0, 1)
		return not _me.limits.has(Limit.NETTED)
	, 3.0)
	_check(clock[0] >= 1.0 - FRAME and clock[0] < 1.25 and _me.flat_distance_to(from) > 2.5, "網手：%.2f 秒後網就掉了（1 秒加挨打那一下的定格），這段時間跑了 %.1f 公尺" % [clock[0], _me.flat_distance_to(from)])
	_check(_me.can_slash(), "網手：網掉了又可以跳斬（狀態 %d，還要等 %.2f 秒）" % [_me.state, _me.slash.ready_in()])
	await _until(func() -> bool: return not move.is_casting() and net.can_act(), 4.0)
	# 看到紅條往旁邊跑。
	_face_off(net, 5.0)
	move.cooldown_left = 0.0
	move.start(_me)
	await _until(func() -> bool:
		_me.move_input = Vector2(0, 1)
		return not move.is_threatening()
	, 6.0)
	_check(_lost(_me) == 0 and not _me.limits.has(Limit.NETTED), "網手：看到紅條往旁邊跑就躲得掉")
	await _until(func() -> bool: return not move.is_casting() and net.can_act(), 4.0)
	# 交給電腦 20 秒：網與跳斬輪著用（2026-12-30 起網手也會跳斬）。
	_stand(_me, Vector3(4, 0, 0), Vector3.LEFT)
	_stand_foe(net, Vector3(-1, 0, 0), Vector3.RIGHT)
	_big_hp(_me)
	move.cooldown_left = 0.0
	_ai(net, true)
	var thrown := [move.casts, 0]
	var count_slash := func(attacker: SlimeCharacter, _center: Vector3, victims: Array, _kills: int) -> void:
		if attacker == net and not victims.is_empty():
			thrown[1] += 1
	GameEvents.slash_landed.connect(count_slash)
	for i in 60 * 20:
		_me.global_position = Vector3(4, 0, 0)
		await get_tree().process_frame
	GameEvents.slash_landed.disconnect(count_slash)
	_ai(net, false)
	_check(move.casts - int(thrown[0]) >= 1 and thrown[1] >= 1, "網手：交給電腦 20 秒丟了 %d 次網、跳斬砸中 %d 下，兩種輪著用" % [move.casts - int(thrown[0]), thrown[1]])


## 這個對手放到別的站（entry 只要有 act 或 foe_damage）跳斬會是多少：先還原成進這一站之前的數字，照那一站再打一次，量完放回去。
func _softened_slash(foe: SlimeCharacter, entry: Dictionary) -> int:
	var before: Array = _foes.map(func(other: SlimeCharacter) -> Array: return [other.stats.slash_damage, other.kind.station_scale])
	foe.stats.slash_damage = roundi(LeagueData.base_stats().slash_damage * foe.kind.slash_scale)
	RunMatch.soften_foes(entry, _me)
	var softened := foe.stats.slash_damage
	for i in _foes.size():
		_foes[i].stats.slash_damage = before[i][0]
		_foes[i].kind.station_scale = before[i][1]
	return softened


## 網住第一個碰到的人：躲在別的對手後面有用；同一隊的也照網。
func _test_net_first_touched() -> void:
	await _open(&"brazier", false)
	var net := _foes[0]
	var other := _foes[3]
	_park(_foes.slice(1, 3))
	_face_off(net, 6.0)
	_stand_foe(other, Vector3(0, 0, 0), Vector3.LEFT)
	net.signature.start(_me)
	await _until(func() -> bool: return not net.signature.is_threatening(), 4.0)
	_check(other.limits.has(Limit.NETTED) and not _me.limits.has(Limit.NETTED) and _lost(_me) == 0, "網手：躲在別的對手後面，網到的是他")
	await _open(&"siege", false)
	net = _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.kind.id == &"net")[0]
	other = _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.kind.id == &"recruit")[0]
	_park(_foes.filter(func(foe: SlimeCharacter) -> bool: return foe != net and foe != other))
	_face_off(net, 6.0)
	_stand_foe(other, Vector3(0, 0, 0), Vector3.LEFT)
	_check(net.team != 0 and net.team == other.team, "網手：圍攻那一組他跟新兵同一隊")
	net.signature.start(_me)
	await _until(func() -> bool: return not net.signature.is_threatening(), 4.0)
	_check(other.limits.has(Limit.NETTED) and not _me.limits.has(Limit.NETTED) and _lost(_me) == 0, "網手：同一隊的人擋在前面，照樣網到他")


## 致命跳斬砸到網手：小兵直接倒下。
func _test_net_lethal() -> void:
	await _open(&"brazier", false)
	var net := _foes[0]
	_park(_foes.slice(1))
	_stand(_me, Vector3(-4, 0, 3), Vector3.RIGHT)
	Boons.apply(_me, &"boon_lethal")
	await _frames(2)
	_stand_foe(net, Vector3(-1, 0, 3), Vector3.LEFT)
	net.health.setup(1000)
	_me.slash.release_toward(Vector3(3, 0, 0))
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.FREE, 5.0)
	await _frames(2)
	_check(not net.is_alive(), "網手：被致命跳斬砸中直接倒下（血 1000 也一樣）")


## 牛欄那一組：網手的網加陀螺的招疊起來，玩家連著被打飛、暈著、被網住最長幾秒。
## 最壞的排法：玩家站著不動被網住，網一離手陀螺馬上對他出招，玩家全程不動。
func _test_net_with_leader() -> void:
	await _open(&"pen", false)
	var lead := _foes[0]
	var net := _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.kind.id == &"net")[0] as SlimeCharacter
	_park(_foes.filter(func(foe: SlimeCharacter) -> bool: return foe != lead and foe != net))
	_stand(_me, Vector3(2, 0, 0), Vector3.LEFT)
	_stand_foe(lead, Vector3(-2, 0, 3), Vector3.RIGHT)
	_stand_foe(net, Vector3(-3, 0, 0), Vector3.RIGHT)
	net.signature.cooldown_left = 0.0
	lead.signature.cooldown_left = 0.0
	net.signature.start(_me)
	_check(not lead.signature.can_start(), "網加招：網手的紅條亮著的時候，陀螺不能出招（全場一次一個人出招）")
	await _until(func() -> bool: return _me.limits.has(Limit.NETTED), 3.0)
	var longest := [0.0, 0.0]
	var started := [false]
	for i in 60 * 8:
		if not started[0] and lead.signature.opening([_me] as Array[SlimeCharacter]) != null:
			started[0] = lead.signature.start(_me)
		var held := _me.limits.has(Limit.NETTED) or _me.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]
		longest[1] = longest[1] + get_process_delta_time() if held else 0.0
		longest[0] = maxf(longest[0], longest[1])
		await get_tree().process_frame
	_check(started[0], "網加招：網掉了之後陀螺有對他出招")
	_check(longest[0] <= HELD_LIMIT, "網加招：玩家站著不動全吃，連著不能自由動最長 %.2f 秒（上限 %.1f）" % [longest[0], HELD_LIMIT])
	_check(_me.is_alive() and _lost(_me) < Cfg.data.one_life_max_hp, "網加招：滿血的人全吃還活著（扣了 %d）" % _lost(_me))


# ---------- 登場牌 ----------

func _test_intro() -> void:
	for id in LEADERS:
		await _open(LEADERS[id]["stations"][0], false)
		var entry := EliteData.entry(String(id))
		var intro := EliteIntro.new()
		intro.setup(_gm.characters, _gm.camera_rig.camera, "測試 %s" % id)
		_gm.add_child(intro)
		await _frames(3)
		_check(intro.elites == ([_foes[0]] as Array[SlimeCharacter]) and get_tree().paused, "%s：登場牌只帶過帶隊的人（網手不會上），放的時候整場停住" % entry["name"])
		_check(intro._name_label.text == entry["name"] and intro._line_label.text == entry["line"] and intro._icon.texture != null, "%s：登場牌有頭像、名字與那一句破解法「%s」" % [entry["name"], entry["line"]])
		intro._skip = true
		await _frames(3)
		_check(not get_tree().paused and not is_instance_valid(intro), "%s：登場牌放完就開打" % entry["name"])


# ---------- 工具 ----------

## 直接開這一站（不照路線走）。只在記憶體裡，不存檔。with_rules 是 false 就不放這一站的規則（牛、洞、火盆），只看人。
func _open(station_id: StringName, with_rules := true) -> void:
	var entry := RunData.station(station_id)
	assert(not entry.is_empty(), "沒有這一站：%s" % station_id)
	RunProgress.forget()
	var run := RunProgress.current()
	run.station = entry["id"]
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	var rules := RunData.match_rules(entry)
	if not with_rules:
		rules.hazards.clear()
	await _load(rules)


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
	_foes.assign(_gm.characters.slice(1))
	for character in _gm.characters:
		character.invuln_left = 0.0
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)


## who 站在 from、面向右，玩家在他正前方 distance 公尺；招式馬上可以出。
func _face_off(who: SlimeCharacter, distance: float, from := Vector3(-3, 0, 0)) -> void:
	_stand_foe(who, from, Vector3.RIGHT)
	_stand(_me, from + Vector3(distance, 0, 0), Vector3.LEFT)
	who.signature.cooldown_left = 0.0


## 站到遠遠的角落，不干擾。
func _park(list: Array) -> void:
	for i in list.size():
		_stand_foe(list[i], Vector3(-6.0 + 3.0 * i, 0, 7.5), Vector3.FORWARD)


## 玩家往離 point 遠的方向跑。
func _run_from(point: Vector3) -> void:
	var away := _me.global_position - point
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT
	_me.move_input = Vector2(away.x, away.z)


func _big_hp(character: SlimeCharacter) -> void:
	character.health.max_hp = 600
	character.health.hp = 600


func _lost(who: SlimeCharacter) -> int:
	return who.health.max_hp - who.health.hp


## 從出招到紅區裡第一次打到人（WARN 結束、東西飛到或人落地）一共幾秒；紅區這段時間都亮著。
func _red_until_hit(move: SignatureMove) -> float:
	var red := [0.0]
	var cast := move.casts
	var hp := _me.health.hp
	await _until(func() -> bool:
		if move.casts != cast or not move.is_threatening() or _me.health.hp != hp or _me.limits.has(Limit.NETTED):
			return true
		if move.phase == Phase.ACTIVE and move is TripleMove and (move as TripleMove).jump > 0:
			return true
		red[0] += get_process_delta_time()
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


## 對手站定：血不補（測試可能改過）。
func _stand_foe(character: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	character.stand_at(at, at + toward)
	character.slash.reset()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## limit 是遊戲時間。
func _until(ready: Callable, limit: float) -> void:
	var clock := 0.0
	while not ready.call():
		clock += get_process_delta_time()
		if clock > limit:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[leadertest] PASS %s" % what)
	else:
		_failures += 1
		print("[leadertest] FAIL: %s" % what)
