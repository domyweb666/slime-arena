extends Node
## 菁英測試（正常遊玩不會載入）：每招的警示、範圍內外、破解法、打不打得斷，同時只有一個人出招，無敵、限制保護、死亡清除、加倍殺數。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/EliteTest.tscn -- --autotest-elite
## 加 --autotest-shots（不要 headless）：每招警示、出招、破綻各截一張到 .autotest/elite/。
## 加 --autotest-warn（不要 --fixed-fps）：只量每招的紅色警示，照真實的幀時間跑。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-elite"
const SHOTS_FLAG := "--autotest-shots"
const WARN_FLAG := "--autotest-warn"
const SHOT_DIR := "res://.autotest/elite/"

var _passes := 0
var _failures := 0
var _gm: GameManager
var _elite: SlimeCharacter
var _victim: SlimeCharacter
var _shots := false
## 只量警示（或截圖），其他的不測。
var _brief := false


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("菁英測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in OS.get_cmdline_user_args()
	_brief = _shots or WARN_FLAG in OS.get_cmdline_user_args()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	for elite in EliteData.ELITES:
		await _load_match(elite["id"])
		await _test_move(elite)
		if _brief:
			continue
		# 每項各開一場：命數、縮圈的時間都從頭算。
		for test: Callable in [_test_pause, _test_zone, _test_crate]:
			await _load_match(elite["id"])
			await test.call(elite["id"])
	await _test_shared()
	await _test_score()
	print("[elitetest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


## 預設開測試專用的多條命、6 殺目標（每招要反覆打倒、復活來驗）；lives 給 1 就是正式規則：一條命、沒有殺數目標。
func _load_match(id: String, more: Array[String] = [], lives := 9) -> void:
	MatchRules.next = MatchRules.create(4, 0 if lives == 1 else 6, 28.0, lives)
	MatchRules.next.elites.assign([id] + more if not id.is_empty() else [])
	# 場上不掉書、道具、必殺球：它們隨機掉在哪裡，剛好掉在測試擺人的位置就會被撿走。玩家撿到「致命跳斬」那一下會把鐵牆打死（150 滴），
	# 遊戲排的復活 2 秒後把招式清掉，「有人貼著舉 2 秒就撞」就量到 0.75 或 1.50 秒（鐵牆那一段連跑 262 輪：有人撿到東西 56 次、壞 1 輪）。
	MatchRules.next.classic_pickups = false
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await get_tree().process_frame
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene != _gm, 5.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	_gm.player.set_meta(&"test", true)
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	_victim = _gm.player
	_elite = _gm.characters[1]


## 菁英站中間偏左、目標在右邊 distance 公尺，其他人站遠。
func _place(distance: float) -> void:
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-8.0 + 4.0 * i, 0.0, 11.0))
		character.move_input = Vector2.ZERO
		character.invuln_left = 0.0
	_elite.global_position = Vector3(-3.0, 0.0, 0.0)
	_elite.facing = Vector3.RIGHT
	_victim.global_position = _elite.global_position + Vector3.RIGHT * distance
	_elite.signature.cooldown_left = 0.0
	_victim.health.reset()
	await get_tree().process_frame


func _cast() -> bool:
	return _elite.signature.start(_victim)


func _test_move(elite: Dictionary) -> void:
	var id: String = elite["id"]
	var move := _elite.signature
	var hit_from := 2.0 if id == "wall" else 4.0
	_check(_elite.kill_worth == elite["worth"] and _elite.stats.body_scale > 1.05 and _elite.display_name == elite["name"], "%s：名字、體型、算幾殺都對" % id)
	_check(move.cooldown_left > 5.0 and not move.can_start(), "%s：開場不能馬上出招" % id)

	# 站著不動會被打中，但打不死。
	await _place(hit_from)
	var reds: Array[Dictionary] = []
	var watch := _watch_red.bind(move, reds)
	get_tree().process_frame.connect(watch)
	_check(_cast(), "%s：出得了招" % id)
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.WARN and move.area != null and move.progress() > 0.5, 5.0)
	await _shot(id, "1_warn")
	var dizzy_or_rest := false
	await _until(func() -> bool: return move.phase != SignatureMove.Phase.WARN, 5.0)
	await _until(func() -> bool: return move.phase != SignatureMove.Phase.ACTIVE or move.progress() > 0.4, 3.0)
	await _shot(id, "2_active")
	await _until(func() -> bool: return move.phase in [SignatureMove.Phase.REST, SignatureMove.Phase.NONE], 9.0)
	dizzy_or_rest = move.phase == SignatureMove.Phase.REST and _elite.state == SlimeCharacter.State.SKILL
	await _shot(id, "3_rest")
	get_tree().process_frame.disconnect(watch)
	_check(reds.size() == {"triple": 3, "champion": 4}.get(id, 1), "%s：紅區亮了 %d 次" % [id, reds.size()])
	for k in reds.size():
		_check(reds[k]["seconds"] >= 0.499, "%s：第 %d 個紅區亮起到打人至少半秒（遊戲時間 %.3f，真實時間 %.3f，起跳或出招前 %.3f）" % [id, k + 1, reds[k]["seconds"], reds[k]["real"], reds[k]["warn"]])
	_check(dizzy_or_rest, "%s：出完招有破綻" % id)
	_check(_victim.health.hp < _victim.health.max_hp and _victim.is_alive(), "%s：站著不動會挨打，滿血不會死（剩 %d）" % [id, _victim.health.hp])
	if _brief:
		return

	# 破解法：看到紅區就離開（冠軍、三連跳是一直跑）。
	await _place(hit_from)
	_cast()
	await _until(func() -> bool: return move.area != null, 5.0)
	var clock := 0.0
	while move.is_threatening() and clock < 9.0:
		clock += get_process_delta_time()
		var out := Vector3.ZERO
		if id == "champion" and move.wave_reaches_in(_victim.global_position) <= _victim.slash.next_windup_time() + AIController.WAVE_AIR_AHEAD:
			_victim.slash.release_toward(Vector3.RIGHT * 2.0)
		elif move.area != null and move.wave_reaches_in(_victim.global_position) == INF and move.area.contains(_victim.global_position, 0.8):
			out = move.area.way_out(_victim.global_position)
		_victim.move_input = Vector2(out.x, out.z)
		await get_tree().process_frame
	_victim.move_input = Vector2.ZERO
	_check(_victim.health.hp == _victim.health.max_hp, "%s：照破解法躲得掉（剩 %d）" % [id, _victim.health.hp])

	# 警示時從背後被跳斬打中。
	await _place(hit_from)
	_cast()
	await _wait(0.1)
	var hp := _elite.health.hp
	DamageSystem.circle_attack(_gm.characters[2], _elite.global_position + Vector3.LEFT, 1.8, 30)
	var broken := not move.is_casting()
	_check(_elite.health.hp == hp - 30, "%s：出招中照樣扣血" % id)
	_check(broken == (id not in ["bull", "crack"]), "%s：起手%s被打斷" % [id, "會" if broken else "不會"])

	# 復活無敵打不到；打倒之後紅區、狀態都清掉，復活冷卻重算。
	await _place(hit_from)
	_victim.invuln_left = 30.0
	_cast()
	await _until(func() -> bool: return not move.is_threatening(), 9.0)
	_check(_victim.health.hp == _victim.health.max_hp, "%s：復活無敵打不到" % id)
	_victim.invuln_left = 0.0
	await _place(hit_from)
	_cast()
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.ACTIVE, 6.0)
	_elite.receive_hit(_victim, 9999, Vector3.LEFT)
	_check(not _elite.is_alive() and move.phase == SignatureMove.Phase.NONE and move.area == null, "%s：倒下就收乾淨" % id)
	_elite.respawn(Vector3.ZERO)
	_check(move.cooldown_left > 5.0, "%s：復活冷卻重算" % id)
	# 剛才是測試自己先叫他復活的，遊戲排好的那次復活還會再來一次、把招式和身上的限制都清掉：等它過去。
	await _wait(Cfg.data.respawn_delay + 0.3)
	await _test_special(id, move)


## 每幀記紅區亮了多久：從亮起來算到可能打到人（跳的那幾招是落地）。reds 一個紅區一筆，real 是牆上時鐘的秒數。
func _watch_red(move: SignatureMove, reds: Array[Dictionary]) -> void:
	var landing := move.get(&"jump") as int if move is TripleMove else 0
	var harmless := move.area != null and (move.phase == SignatureMove.Phase.WARN or move.is_airborne())
	var now := Time.get_ticks_usec()
	if not reds.is_empty() and reds[-1]["on"]:
		reds[-1]["real"] = (now - int(reds[-1]["from"])) / 1000000.0
		if harmless and reds[-1]["landing"] == landing:
			reds[-1]["seconds"] += get_process_delta_time()
			reds[-1]["warn"] += get_process_delta_time() if move.phase == SignatureMove.Phase.WARN else 0.0
			return
		reds[-1]["on"] = false
	if harmless:
		# 這一筆是上一幀畫出來的，已經亮了這一幀的 delta。
		reds.append({"on": true, "landing": landing, "from": now, "real": 0.0, "seconds": get_process_delta_time(), "warn": get_process_delta_time()})


# ---------- 暫停、縮圈、木箱 ----------

const CAST_PHASES := {SignatureMove.Phase.WARN: "警示中", SignatureMove.Phase.ACTIVE: "出招中", SignatureMove.Phase.REST: "破綻中"}


## 出招，等到 wanted 那個階段走到一半。
func _cast_until(wanted: SignatureMove.Phase, distance: float) -> void:
	var move := _elite.signature
	await _place(distance)
	_cast()
	await _until(func() -> bool: return move.phase == wanted and move.progress() >= 0.4, 9.0)
	_check(move.phase == wanted, "%s：走到%s" % [move.id, CAST_PHASES[wanted]])


func _range_of(id: String) -> float:
	return {"wall": 2.0, "net": 6.0, "spear": 6.0}.get(id, 4.0)


## 暫停時會停住的東西全部拿來比。
func _frozen_state() -> Array:
	var move := _elite.signature
	return [
		move.phase, move.phase_time, move.cooldown_left, move.casts, move.direction, move.get(&"front"), move.get(&"jump"), move.get(&"wave"),
		_elite.state, _elite.global_position, _elite.visual_height, _elite.health.hp, _elite.limits.time_left(StatusLimits.Kind.UNARMED),
		_victim.state, _victim.global_position, _victim.visual_height, _victim.health.hp, _victim.limits.time_left(StatusLimits.Kind.NETTED),
	]


func _test_pause(id: String) -> void:
	var move := _elite.signature
	for phase: SignatureMove.Phase in CAST_PHASES:
		await _cast_until(phase, _range_of(id))
		var tag := "%s：%s暫停" % [id, CAST_PHASES[phase]]
		var before := _frozen_state()
		_gm.pause_match()
		var paused := get_tree().paused
		await _wait(1.0)
		_check(paused and _frozen_state() == before, tag + "，招式跟著停住")
		_gm.resume_match()
		var left := move.time_left()
		var clock := [0.0]
		await _until(func() -> bool: clock[0] += get_process_delta_time(); return move.phase != phase or move.phase_time < before[1], 9.0)
		# 直線的那幾招打到人、撞到牆會提早收；鐵牆有人貼到面前會提早撞。
		var early := id in ["bull", "net", "spear"] if phase == SignatureMove.Phase.ACTIVE else id == "wall" and phase == SignatureMove.Phase.WARN
		_check(clock[0] < left + 0.05 and (early or clock[0] > left - 0.05), tag + "再繼續，從停住的地方接著走（剩 %.2f，走了 %.2f）" % [left, clock[0]])
		await _until(func() -> bool: return not move.is_casting(), 12.0)
		_check(_elite.state == SlimeCharacter.State.FREE and _elite.visual_height == 0.0 and move.area == null and move.cooldown_left > 0.0, tag + "再繼續，正常收招")


## 死在圈外之後該有的樣子。
func _check_zone_death(tag: String) -> void:
	var move := _elite.signature
	_check(not _elite.is_alive() and _elite.zone_death, tag + "，死了")
	_check(move.phase == SignatureMove.Phase.NONE and move.area == null and not move.dizzy and _elite.limits.time_left(StatusLimits.Kind.UNARMED) == 0.0, tag + "，招式收乾淨")


func _test_zone(id: String) -> void:
	var move := _elite.signature
	var zone := _gm.safe_zone
	var full := _gm.match_manager.time_left
	# 第一圈縮完的樣子：圈心往反方向走到圈外 1.5 公尺（橢圓場地先壓成圓來算）。
	var center := ArenaBounds.to_round(zone.round_center(0))
	var away := -center.normalized() if center.length() > 0.1 else Vector3.RIGHT
	var outside := ArenaBounds.from_round(center + away * (zone.radius_of_round(0) + 1.5))
	for phase: SignatureMove.Phase in CAST_PHASES:
		await _place(_range_of(id))
		_elite.global_position = outside
		_victim.global_position = outside - away * _range_of(id)
		_cast()
		await _until(func() -> bool: return move.phase == phase and move.progress() >= 0.1, 9.0)
		var tag := "%s：%s被縮圈掃到" % [id, CAST_PHASES[phase]]
		var flying := move.is_airborne()
		_elite.global_position = outside
		if flying:
			move.area.origin = outside
		zone.lethal = true
		# 圈外是慢慢扣血：這裡只看被扣光那一刻招式收不收得乾淨，血先調到剩 1、下一幀就扣。
		_elite.health.hp = 1
		_elite._zone_burn = Cfg.data.zone_damage_interval
		_gm.match_manager.time_left = Cfg.data.match_duration - Cfg.data.zone_round_shrink_end_at[0] - 0.5
		await get_tree().process_frame
		await get_tree().process_frame
		if flying:
			_check(_elite.is_alive(), tag + "：在空中不算")
			await _until(func() -> bool: return not _elite.is_alive(), 2.0)
		_check_zone_death(tag)
		zone.lethal = false
		_gm.match_manager.time_left = full
		await _until(_elite.is_alive, 5.0)
		_check(_elite.state == SlimeCharacter.State.FREE and _elite.visual_height == 0.0 and move.cooldown_left > 3.0, tag + "，會復活、冷卻重算")
	zone.lethal = false


## 場上現在沒擺木箱（Arena.CRATE_CELLS 是空的），自己放一個在中間。
func _test_crate(id: String) -> void:
	var move := _elite.signature
	var jumps := move is TripleMove
	var walks := id == "wall"
	await _place(3.4 if walks else 6.0)
	var crate := Crate.new()
	crate.position = _elite.global_position + Vector3.RIGHT * (1.7 if walks else 3.0)
	_gm.arena.add_child(crate)
	if jumps:
		_victim.global_position = crate.global_position + Vector3.RIGHT * 1.2
	await get_tree().physics_frame
	await get_tree().physics_frame
	_cast()
	var closest := [INF]
	var watch := func() -> void:
		if crate.is_standing() and not move.is_airborne():
			closest[0] = minf(closest[0], crate.distance_to_point(_elite.global_position))
	get_tree().process_frame.connect(watch)
	await _until(func() -> bool: return not move.is_threatening(), 9.0)
	get_tree().process_frame.disconnect(watch)
	_check(closest[0] > _elite.solid_radius() - 0.1, "%s：身體不會卡進木箱（最近 %.2f）" % [id, closest[0]])
	if id == "bull":
		_check(move.dizzy and crate.is_standing() and _victim.health.hp == _victim.health.max_hp, "bull：撞到木箱就停、頭暈，箱子後面的人沒事")
	elif jumps:
		_check(not crate.is_standing(), "%s：落地圈碰到木箱就碎" % id)
	elif not walks:
		_check(crate.is_standing() and _victim.health.hp < _victim.health.max_hp, "%s：從木箱上面過去，後面的人照樣打到" % id)
	await _until(func() -> bool: return not move.is_casting() and _elite.can_act() and _victim.can_act(), 5.0)
	_check(_elite.can_act() and _victim.can_act() and (not crate.is_standing() or crate.distance_to_point(_victim.global_position) > 0.4), "%s：打完兩邊都能動，沒有卡在木箱裡" % id)
	crate.queue_free()
	for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
		node.queue_free()
	await get_tree().process_frame


func _test_special(id: String, move: SignatureMove) -> void:
	match id:
		"bull":
			await _place(3.0)
			_elite.global_position = Vector3(8.0, 0.0, 0.0)
			_victim.global_position = Vector3(12.0, 0.0, 0.0)
			_victim.invuln_left = 9.0
			_cast()
			await _until(func() -> bool: return move.phase == SignatureMove.Phase.REST, 4.0)
			_check(move.dizzy and move.phase_length == 1.5, "bull：撞牆暈 1.5 秒")
		"net":
			await _place(4.0)
			_cast()
			await _until(func() -> bool: return _victim.limits.has(StatusLimits.Kind.NETTED), 3.0)
			_check(not _victim.can_slash() and _victim.can_act() and is_equal_approx(_victim.current_move_speed(), _victim.stats.move_speed * 0.75), "net：被網住不能跳斬，還跑得動")
			var caught := [0.0]
			await _until(func() -> bool: caught[0] += 0.0 if _victim.hit_stop.time_left > 0.0 else get_process_delta_time(); return not _victim.limits.has(StatusLimits.Kind.NETTED), 3.0)
			_check(caught[0] < 1.1, "net：打擊停頓不算的話，只網住 1 秒左右（%.2f）" % caught[0])
			_check(not _victim.limits.accepts(StatusLimits.Kind.NETTED), "net：剛解開不會馬上又被網住")
			await _wait(1.1)
			_check(_victim.limits.accepts(StatusLimits.Kind.NETTED), "net：過 1 秒才會再吃到")
		"wall":
			# [從哪裡跳（相對於他，他面向右）, 落在哪, 打不打得到, 說明]
			for case: Array in [
				[Vector3(5.0, 0.0, 0.0), Vector3(1.2, 0.0, 0.0), false, "正面砸在他面前"],
				[Vector3(5.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), false, "正面剛好砸在他頭上"],
				[Vector3(4.5, 0.0, 0.0), Vector3(-1.2, 0.0, 0.0), true, "跳過他頭上、落在背後"],
				[Vector3(0.0, 0.0, 4.5), Vector3(0.0, 0.0, 1.2), true, "從側面砸"],
				[Vector3(-4.5, 0.0, 0.0), Vector3(-1.2, 0.0, 0.0), true, "從背後砸"],
			]:
				await _place(9.0)
				_victim.global_position = _elite.global_position + case[0]
				# 他會慢慢轉向最近的人：砸到那一刻的面向才算數，這裡固定住。
				move.data = move.data.duplicate()
				move.data["turn_deg"] = 0.0
				move.data["speed"] = 0.0
				_cast()
				await _wait(0.1)
				var hp := _elite.health.hp
				var wobbly := [0.0]
				_victim.slash.release_toward(case[1] - case[0])
				await _until(func() -> bool: return _victim.state not in [SlimeCharacter.State.WINDUP, SlimeCharacter.State.AIRBORNE], 2.0)
				await get_tree().process_frame
				await get_tree().process_frame
				_check((_elite.health.hp < hp) == case[2], "wall：%s，%s" % [case[3], "打得到" if case[2] else "打不到"])
				if not case[2]:
					_check(_victim.state == SlimeCharacter.State.KNOCKBACK and _victim.health.hp == _victim.health.max_hp and move.is_casting(), "wall：%s，人被彈飛、不扣血、盾還舉著" % case[3])
					await _until(func() -> bool: wobbly[0] = maxf(wobbly[0], _victim.stun_left()); return wobbly[0] > 0.0, 2.0)
					_check(_victim.global_position.x > _elite.global_position.x + 4.0, "wall：%s，彈回正面那邊、不會跑到他背後" % case[3])
					_check(wobbly[0] > 0.6 and _elite.flat_distance_to(_victim.global_position) > 4.5, "wall：%s，彈開 %.1f 公尺再站不穩 %.2f 秒" % [case[3], _elite.flat_distance_to(_victim.global_position), wobbly[0]])
				await _until(func() -> bool: return not move.is_casting(), 6.0)
			move.data = EliteData.entry("wall")["move"]
			# 最後一下從背後砸中他就收招了：打擊停頓過了再量秒數。
			await _wait(0.5)
			var waits: Array[float] = []
			for distance: float in [2.0, 9.0]:
				await _place(distance)
				_elite.facing = Vector3.LEFT if distance > 5.0 else Vector3.RIGHT
				_cast()
				var clock := [0.0]
				await _until(func() -> bool: clock[0] += get_process_delta_time(); return move.phase != SignatureMove.Phase.WARN, 5.0)
				waits.append(clock[0])
			_check(absf(waits[0] - 2.0) < 0.1 and absf(waits[1] - 3.0) < 0.1, "wall：有人貼著舉 2 秒就撞，沒人來舉滿 3 秒（%.2f、%.2f）" % waits)
		"spear":
			await _place(6.0)
			_cast()
			await _until(func() -> bool: return _victim.limits.has(StatusLimits.Kind.PULLED), 3.0)
			await _wait(0.6)
			_check(_elite.flat_distance_to(_victim.global_position) < 2.6, "spear：拉到面前（%.1f 公尺）" % _elite.flat_distance_to(_victim.global_position))
			_check(move.call(&"is_unarmed") and not _elite.can_slash() and not move.can_start() and move.is_exposed(), "spear：矛還插在地上，不能跳斬、不能再丟，是破綻")
			await _until(func() -> bool: return _elite.can_act(), 3.0)
			_check(not _elite.slash.release_toward(Vector3.RIGHT * 3.0) and _elite.state == SlimeCharacter.State.FREE, "spear：撿矛前真的跳不起來")
			await _wait(1.0)
			_check(move.call(&"is_unarmed"), "spear：不走過去就一直沒有矛")
			# 自己的腦袋會走過去拔。
			_victim.global_position = Vector3(-9.0, 0.0, 9.0)
			_victim.invuln_left = 30.0
			for child in _elite.get_children():
				if child is AIController:
					child.process_mode = Node.PROCESS_MODE_INHERIT
			var clock := [0.0]
			await _until(func() -> bool: clock[0] += get_process_delta_time(); return not move.call(&"is_unarmed"), 5.0)
			_check(clock[0] < 3.0 and _elite.flat_distance_to((move.get(&"landed_at") as Vector3)) <= 1.1, "spear：走過去把矛拔回來（花 %.2f 秒，離矛 %.1f 公尺）" % [clock[0], _elite.flat_distance_to((move.get(&"landed_at") as Vector3))])
			for child in _elite.get_children():
				if child is AIController:
					child.process_mode = Node.PROCESS_MODE_DISABLED
			_check(_elite.can_slash() or not _elite.slash.is_ready() or not _elite.can_act(), "spear：拔回來就能跳了")
		"spin":
			# 落地之後會轉、慢慢追，碰到就挨打；跳得夠高就過得去；轉完頭暈 1.5 秒。
			await _place(5.0)
			_cast()
			await _until(func() -> bool: return move.area != null, 1.0)
			_victim.global_position += Vector3.RIGHT * 4.5
			await _until(func() -> bool: return move.is_threatening() and not move.is_airborne() and move.phase == SignatureMove.Phase.ACTIVE, 4.0)
			_check(_victim.health.hp == _victim.health.max_hp, "spin：先跑開，落地那一下打不到")
			var from := _elite.global_position
			await _wait(0.4)
			var walked := _elite.flat_distance_to(from)
			_check(walked > 0.5 and walked < 1.5, "spin：帶著旋風慢慢往人走（0.4 秒走 %.1f 公尺）" % walked)
			_victim.global_position = _elite.global_position + Vector3.RIGHT * 1.5
			await _wait(0.6)
			_check(_victim.health.hp < _victim.health.max_hp and _victim.is_alive(), "spin：碰到旋風會挨打（剩 %d）" % _victim.health.hp)
			await _until(func() -> bool: return move.phase == SignatureMove.Phase.REST, 4.0)
			_check(move.dizzy and move.phase_length == 1.5 and _elite.stun_left() > 1.3, "spin：轉完頭暈 1.5 秒")


func _test_shared() -> void:
	await _load_match("net", ["spin"])
	await _place(4.0)
	var second := _gm.characters[2]
	second.signature.cooldown_left = 0.0
	_check(_cast() and not second.signature.can_start(), "同時只有一個人出招")
	_elite.receive_hit(_victim, 10, Vector3.LEFT)
	_check(second.signature.can_start(), "前一個被打斷，下一個就能出招")


func _test_score() -> void:
	await _load_match("champion", ["bull"])
	for character in _gm.characters:
		character.invuln_left = 0.0
	_gm.characters[2].receive_hit(_victim, 9999, Vector3.LEFT)
	_check(_victim.kills == 2 and _victim.takedowns == 1, "菁英算 2 殺、打倒 1 個人")
	_check(_gm.kill_announcer.streak_of(_victim) == 1, "連殺照人數算")
	_victim.kills = 5
	_elite.receive_hit(_victim, 9999, Vector3.LEFT)
	_check(_victim.kills == 8 and _gm.match_manager.winner == _victim, "有殺數目標時（測試用，6 殺）：冠軍算 3 殺，超過目標也算贏")
	_check(_gm.match_manager.shown_kills(_victim) == 8, "有殺數目標時（測試用）：給玩家看的打倒數照殺數，跟目標對得上")
	# 正式規則（一條命、沒有殺數目標）：打倒菁英只是場上少一個人，不會因此贏；給玩家看的打倒數是人數。
	await _load_match("champion", ["bull"], 1)
	var mm := _gm.match_manager
	var bull := _gm.characters[2]
	_check(
		_elite.health.max_hp == roundi(Cfg.data.one_life_max_hp * float(EliteData.entry("champion")["hp"])) and bull.health.max_hp == roundi(Cfg.data.one_life_max_hp * float(EliteData.entry("bull")["hp"])),
		"一條命：菁英的血是一條命的基本血量乘上自己的倍數（冠軍 %d、瘋牛 %d）" % [_elite.health.max_hp, bull.health.max_hp],
	)
	for character in _gm.characters:
		character.invuln_left = 0.0
	_elite.receive_hit(_victim, 9999, Vector3.LEFT)
	_check(_victim.kills == _elite.kill_worth and _victim.takedowns == 1 and mm.shown_kills(_victim) == 1, "一條命：打倒冠軍，給玩家看的打倒數是 1（殺數算 %d）" % _victim.kills)
	_check(mm.is_running() and mm.winner == null and mm.is_eliminated(_elite), "一條命：打倒冠軍不會直接贏，他出局，比賽繼續")
	bull.receive_hit(_victim, 9999, Vector3.LEFT)
	_check(mm.shown_kills(_victim) == 2 and mm.is_running() and mm.survivors().size() == 2, "一條命：再打倒瘋牛，打倒數是 2，還剩兩個人繼續打")
	_gm.characters[3].receive_hit(_victim, 9999, Vector3.LEFT)
	_check(not mm.is_running() and mm.winner == _victim and mm.shown_kills(_victim) == 3, "一條命：別人都倒下才贏，打倒 3 個人")
	await _load_match("")
	_check(_gm.characters.all(func(c: SlimeCharacter) -> bool: return c.signature == null and c.kill_worth == 1 and c.stats.body_scale == 1.0), "沒選菁英就沒有菁英")


func _shot(id: String, moment: String) -> void:
	if not _shots:
		return
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(SHOT_DIR + "%s_%s.png" % [id, moment])


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while clock < limit and not done.call():
		clock += get_process_delta_time()
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	_passes += int(ok)
	_failures += int(not ok)
	print("[elitetest] %s %s" % ["PASS" if ok else "FAIL:", what])
