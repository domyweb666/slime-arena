extends Node
## 菁英測試（正常遊玩不會載入）：每招的警示、範圍內外、破解法、打不打得斷，同時只有一個人出招，無敵、限制保護、死亡清除、加倍殺數。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/EliteTest.tscn -- --autotest-elite
## 加 --autotest-shots（不要 headless）：每招警示、出招、破綻各截一張到 .autotest/elite/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-elite"
const SHOTS_FLAG := "--autotest-shots"
const SHOT_DIR := "res://.autotest/elite/"

var _passes := 0
var _failures := 0
var _gm: GameManager
var _elite: SlimeCharacter
var _victim: SlimeCharacter
var _shots := false


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("菁英測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in OS.get_cmdline_user_args()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	for elite in EliteData.ELITES:
		await _load_match(elite["id"])
		await _test_move(elite)
	await _test_shared()
	await _test_score()
	print("[elitetest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _load_match(id: String, more: Array[String] = []) -> void:
	MatchRules.next = MatchRules.create(4, 6, 28.0, 9)
	MatchRules.next.elites.assign([id] + more if not id.is_empty() else [])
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
	var hit_from := 2.0 if id in ["spin", "wall"] else 4.0
	_check(_elite.kill_worth == elite["worth"] and _elite.stats.body_scale > 1.05 and _elite.display_name == elite["name"], "%s：名字、體型、算幾殺都對" % id)
	_check(move.cooldown_left > 5.0 and not move.can_start(), "%s：開場不能馬上出招" % id)

	# 站著不動會被打中，但打不死。
	await _place(hit_from)
	var red := [0.0]
	var seen := [false]
	var watch := func() -> void:
		if move.area != null and move.phase == SignatureMove.Phase.WARN and not seen[0]:
			red[0] += get_process_delta_time()
	get_tree().process_frame.connect(watch)
	_check(_cast(), "%s：出得了招" % id)
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.WARN and move.area != null and move.progress() > 0.5, 5.0)
	await _shot(id, "1_warn")
	var dizzy_or_rest := false
	await _until(func() -> bool: return move.phase != SignatureMove.Phase.WARN, 5.0)
	seen[0] = true
	get_tree().process_frame.disconnect(watch)
	_check(red[0] >= 0.48, "%s：紅色警示至少半秒（%.2f）" % [id, red[0]])
	await _until(func() -> bool: return move.phase != SignatureMove.Phase.ACTIVE or move.progress() > 0.4, 3.0)
	await _shot(id, "2_active")
	await _until(func() -> bool: return move.phase in [SignatureMove.Phase.REST, SignatureMove.Phase.NONE], 9.0)
	dizzy_or_rest = move.phase == SignatureMove.Phase.REST and _elite.state == SlimeCharacter.State.SKILL
	await _shot(id, "3_rest")
	_check(dizzy_or_rest, "%s：出完招有破綻" % id)
	_check(_victim.health.hp < _victim.health.max_hp and _victim.is_alive(), "%s：站著不動會挨打，滿血不會死（剩 %d）" % [id, _victim.health.hp])
	if _shots:
		return

	# 破解法：看到紅區就離開（冠軍、三連跳是一直跑）。
	await _place(hit_from)
	_cast()
	await _until(func() -> bool: return move.area != null, 5.0)
	var clock := 0.0
	while move.is_threatening() and clock < 9.0:
		clock += get_process_delta_time()
		var out := Vector3.ZERO
		if id == "champion" and move.wave_reaches_in(_victim.global_position) < 0.28:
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
	_check(broken == (id not in ["bull", "spin", "crack"]), "%s：起手%s被打斷" % [id, "會" if broken else "不會"])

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
	await _test_special(id, move)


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
			_check(not _victim.can_slash() and _victim.can_act() and is_equal_approx(_victim.current_move_speed(), _victim.stats.move_speed * 0.5), "net：被網住不能跳斬、跑一半快")
			await _until(func() -> bool: return not _victim.limits.has(StatusLimits.Kind.NETTED), 3.0)
			_check(not _victim.limits.accepts(StatusLimits.Kind.NETTED), "net：剛解開不會馬上又被網住")
			await _wait(1.1)
			_check(_victim.limits.accepts(StatusLimits.Kind.NETTED), "net：過 1 秒才會再吃到")
		"wall":
			await _place(2.0)
			_cast()
			await _wait(0.2)
			var hp := _elite.health.hp
			DamageSystem.circle_attack(_victim, _elite.global_position + Vector3.RIGHT, 1.8, 30)
			DamageSystem.cone_attack(_victim, Vector3.LEFT, 0.0)
			_check(_elite.health.hp == hp and move.is_casting(), "wall：正面的跳斬與普攻都擋下")
		"spear":
			await _place(6.0)
			_cast()
			await _until(func() -> bool: return _victim.limits.has(StatusLimits.Kind.PULLED), 3.0)
			await _wait(0.6)
			_check(_elite.flat_distance_to(_victim.global_position) < 2.6, "spear：拉到面前（%.1f 公尺）" % _elite.flat_distance_to(_victim.global_position))
			_check(not _elite.melee.can_attack(), "spear：撿回長矛前不能普攻")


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
	_check(_victim.kills == 8 and _gm.match_manager.winner == _victim, "冠軍算 3 殺，超過目標也算贏")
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
