extends Node
## 突然死亡與介面的測試（正常遊玩不會載入）：時間到活著的人全部進突然死亡、打到剩最後一個人才結束、預告時誰都不會受傷、
## 兩條橫幅不疊、十個隊伍色分得開、名牌不跟提示疊在一起。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/SuddenTest.tscn -- --autotest-sudden
## 加 --autotest-shots（不要 headless）：截圖到 .autotest/sudden/。
## 加 --rounds=20：改成讓電腦真的打到突然死亡 20 次，印出解鎖後幾秒分出勝負。

const FLAG := "--autotest-sudden"
const SHOTS_FLAG := "--autotest-shots"
const ROUNDS_FLAG := "--rounds="
const SHOT_DIR := "res://.autotest/sudden/"
## 預告前就出手的攻擊，每一種都先在平常時確認真的會打死人。
const THREATS: Array[String] = ["跳斬", "普攻", "菁英招式", "炸彈", "撞擊"]
## 電腦的隊伍色不准落在這段色相（綠）。
const GREEN_HUE := Vector2(0.19, 0.46)
const MIN_COLOR_GAP := 0.1

var _passes := 0
var _failures := 0
var _shots := false
var _taken: Array[String] = []
var _gm: GameManager


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("突然死亡測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(ROUNDS_FLAG):
			await _measure(argument.trim_prefix(ROUNDS_FLAG).to_int())
			get_tree().quit()
			return
	for threat in THREATS:
		await _test_threat(threat, false)
		await _test_threat(threat, true)
	for count: int in [2, 4, 10]:
		await _test_line_up(count)
	await _test_last_one()
	await _test_player_down()
	await _test_outside()
	await _test_banners()
	_test_colors()
	await _test_match_colors()
	await _test_plate()
	print("[suddentest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 預告時誰都不會受傷 ----------

## 開一場、關掉電腦、所有人站進最後一圈，血只剩 1（隨便一下就死），時間剩 30 秒。
## lives 是 1 就照正式規則（一條命、沒有殺數目標）；預設是測試用的多命（_gather 會把人叫回來重擺）。
func _open(fighters: int, elites: Array[String], keep_ai := false, lives := 9) -> void:
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(fighters, 0 if lives == 1 else 99, 28.0, lives)
	MatchRules.next.elites.assign(elites)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await get_tree().process_frame
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene != _gm, 5.0)
	_gm = get_tree().current_scene as GameManager
	for system: Node in [_gm.finisher_director, _gm.book_spawner, _gm.item_spawner]:
		system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.global_position.y = -50.0
	for character in _gm.characters:
		for child in character.get_children():
			if child is PlayerController or (child is AIController and not keep_ai):
				child.process_mode = Node.PROCESS_MODE_DISABLED


func _gather(seconds_left: float) -> void:
	_gm.safe_zone.lethal = false
	_gm.match_manager.time_left = seconds_left
	await _frames(2)
	for i in _gm.characters.size():
		_gm.characters[i].respawn(_spot(ArenaBounds.from_round(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 4.2)))
		_gm.characters[i].invuln_left = 0.0
	await _frames(2)
	_gm.safe_zone.lethal = true
	_gm.camera_rig.snap_to_target()


func _spot(offset: Vector3) -> Vector3:
	return _gm.safe_zone.center + offset


func _put(index: int, offset: Vector3) -> void:
	_gm.characters[index].global_position = _spot(offset)


## 時間到。每個人的擊殺數故意都不一樣：進不進突然死亡跟擊殺數無關。
func _time_up() -> void:
	for i in _gm.characters.size():
		_gm.characters[i].kills = i
	_gm.match_manager.time_left = 0.0001


func _left_text() -> String:
	return (_gm.hud.find_child("LeftLabel", true, false) as Label).text


func _alive() -> int:
	return _gm.characters.filter(func(c: SlimeCharacter) -> bool: return c.is_alive()).size()


## 出手，下一刻時間到。truce 是 false 就不讓時間到：確認這一下平常真的會打死人。
func _test_threat(threat: String, truce: bool) -> void:
	await _open(6, ["bull"])
	await _gather(30.0)
	var bull := _gm.characters[1]
	var attacker := _gm.characters[2]
	var victim := _gm.characters[3]
	for character in _gm.characters:
		character.health.hp = 1
	_put(2, Vector3(-1.5, 0.0, 0.0))
	_put(3, Vector3(1.0, 0.0, 0.0))
	match threat:
		"跳斬":
			attacker.slash.release_toward(victim.global_position - attacker.global_position)
			await _until(func() -> bool: return attacker.state == SlimeCharacter.State.AIRBORNE, 2.0)
		"普攻":
			_put(2, Vector3(-0.4, 0.0, 0.0))
			attacker.facing = Vector3.RIGHT
			attacker.melee.request_attack()
		"菁英招式":
			_put(1, Vector3(-3.0, 0.0, 0.0))
			_put(2, Vector3(0.0, 0.0, 3.0))
			bull.signature.cooldown_left = 0.0
			bull.signature.start(victim)
			await _until(func() -> bool: return bull.signature.phase == SignatureMove.Phase.ACTIVE, 3.0)
		"炸彈":
			_gm.sudden_death.drop_bomb_at(victim.global_position)
		"撞擊":
			attacker.health.hp = 100
			_put(4, Vector3(-2.6, 0.0, 0.0))
			attacker.receive_hit(_gm.characters[4], 1, Vector3.RIGHT)
			attacker.health.hp = 1
	var before := _alive()
	if not truce:
		await _wait(1.9)
		_check(_alive() < before, "%s：平常這一下打得死人（%d → %d 人）" % [threat, before, _alive()])
		return
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
	var safe := _alive() == before
	var blinked := false
	var clock := 0.0
	while _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE and clock < 4.0:
		safe = safe and _alive() == before and _gm.characters.all(func(c: SlimeCharacter) -> bool: return c.health.hp == 1)
		blinked = blinked or _gm.characters.any(func(c: SlimeCharacter) -> bool: return not c.visual._model.visible)
		if clock > 0.5 and threat == "跳斬":
			await _shot("1_預告中")
		clock += get_process_delta_time()
		await get_tree().process_frame
	_check(safe and clock > 1.5, "%s：預告前出的手，預告的 %.1f 秒裡沒有人受傷" % [threat, clock])
	_check(not blinked, "%s：預告時身體不閃" % threat)
	_check(_gm.characters.all(func(c: SlimeCharacter) -> bool: return c.invuln_left == 0.0 and c.health.one_hit and not c.controls_locked), "%s：預告一結束就打得到、動得了" % threat)
	await _shot("2_解鎖")


## 時間到時還活著 tied 個人（正式規則：一條命；兩個人那場是四人場先倒下兩個）：全部進突然死亡，跟擊殺數無關。
## 預告一開始就在圈內平均站成一圈、面向圈中央。時間到那一刻有人在跳、有人被打飛、有人在圈外、
## 有人被網住、有人暈眩（人夠才排得出來）；兩個人那場在玩家本來會站的位置擺一個木箱。
func _test_line_up(tied: int) -> void:
	var elites: Array[String] = ["bull"]
	await _open(maxi(tied, 4), elites if tied == 10 else ([] as Array[String]), false, 1)
	await _gather(30.0)
	var cast := _gm.characters
	var zone := _gm.safe_zone
	var player := _gm.player
	var mm := _gm.match_manager
	if tied == 2:
		for i: int in [2, 3]:
			cast[i].receive_hit(cast[1], cast[i].health.max_hp, Vector3.RIGHT)
		_check(mm.survivors().size() == 2 and mm.is_running(), "2 人：四人場先倒下兩個，剩兩個人還沒分出勝負")
		_put(0, Vector3.RIGHT * 2.0)
	else:
		cast[2].receive_hit(cast[3], 1, Vector3.RIGHT)
	if tied == 10:
		cast[4].catch_in_net(5.0, 0.5)
		cast[5].daze(5.0)
		cast[1].signature.cooldown_left = 0.0
		cast[1].signature.start(cast[6])
	player.slash.release_toward(Vector3.BACK * 3.0)
	await _until(func() -> bool: return player.state == SlimeCharacter.State.AIRBORNE and player.visual_height > 0.3, 2.0)
	var flying := tied == 2 or cast[2].state == SlimeCharacter.State.KNOCKBACK
	var bound := tied < 10 or (cast[4].limits.has(StatusLimits.Kind.NETTED) and cast[5].state == SlimeCharacter.State.STUNNED and cast[1].state == SlimeCharacter.State.SKILL)
	_check(player.state == SlimeCharacter.State.AIRBORNE and flying and bound, "%d 人：時間到前有人在空中、被打飛、出招、被網住、暈眩（照人數排）" % tied)
	if tied == 2:
		var crate := Crate.new()
		_gm.arena.add_child(crate)
		var start := _gm.sudden_death._bearing(player)
		var axes := ArenaBounds.axes_of(zone.radius) - Vector2.ONE * (player.solid_radius() + SuddenDeath.STAND_EDGE_GAP)
		crate.global_position = _spot(Vector3(cos(start) * axes.x, 0.0, sin(start) * axes.y))
	_time_up()
	var outside := cast[1] if tied == 2 else cast[3]
	outside.global_position = _outside_spot()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
	var fighters := _gm.sudden_death.fighters
	var all_in := fighters.size() == tied and mm.is_sudden_death() and mm.survivors().size() == tied
	var kill_counts: Array[int] = []
	for character in mm.survivors():
		all_in = all_in and fighters.has(character)
		if not character.kills in kill_counts:
			kill_counts.append(character.kills)
	_check(all_in and kill_counts.size() == tied, "%d 人：時間到，還活著的全部進突然死亡，不比擊殺數（%d 種擊殺數）" % [tied, kill_counts.size()])
	var clean := fighters.size() == tied
	var edge := INF
	var gap := INF
	var facing := 1.0
	for a in fighters:
		clean = clean and a.is_alive() and a.state == SlimeCharacter.State.FREE and a.visual_height == 0.0 and not a.melee.is_attacking()
		clean = clean and not a.limits.has(StatusLimits.Kind.NETTED) and not a.limits.has(StatusLimits.Kind.DAZED)
		clean = clean and ArenaBounds.contains(a.global_position, a.solid_radius()) and not Crate.blocks(get_tree(), a.global_position, a.solid_radius())
		var to_center := zone.center - a.global_position
		to_center.y = 0.0
		var rim_gap := zone.radius - to_center.length()
		if not ArenaBounds.is_round():
			var axes := ArenaBounds.axes_of(zone.radius)
			var at := Vector2(-to_center.x, -to_center.z)
			rim_gap = ArenaBounds._nearest_rim(axes, at).distance_to(at) * (1.0 if zone.is_inside(a.global_position) else -1.0)
		edge = minf(edge, rim_gap - a.solid_radius())
		facing = minf(facing, a.facing.dot(to_center.normalized()))
		for b in fighters:
			if a != b:
				gap = minf(gap, a.flat_distance_to(b.global_position))
	_check(clean, "%d 人：預告一開始大家都收乾淨、站在地上，沒卡進牆或木箱" % tied)
	var body: float = fighters.map(func(c: SlimeCharacter) -> float: return c.solid_radius()).max()
	var even := 2.0 * (zone.radius - body - SuddenDeath.STAND_EDGE_GAP) * sin(PI / tied)
	if not ArenaBounds.is_round():
		# 橢圓：人少時最近的是隔著短邊的兩個人；人多時沿著那一圈平分，直線距離比弧長短一點。
		var ring := ArenaBounds.axes_of(zone.radius) - Vector2.ONE * (body + SuddenDeath.STAND_EDGE_GAP)
		even = 2.0 * ring.y * sin(PI / tied) if tied < 6 else float(ArenaBounds.walk_rim(ring, Vector3.RIGHT)["length"]) / tied * 0.92
		# 圈裡有石頭時，被擋到的人會往圈中央挪，跟隔壁近一點，但不能疊在一起。
		if not ArenaObstacles.near(zone.center, ring.x + body).is_empty():
			even = minf(even, body * 2.0 + 0.3)
	_check(edge > SuddenDeath.STAND_EDGE_GAP - 0.05 and gap > even - 0.05, "%d 人：平均站一圈（最近的兩人隔 %.2f 公尺，平均分是 %.2f；離圈邊 %.2f）" % [tied, gap, even, edge])
	_check(facing > 0.99, "%d 人：都面向圈中央" % tied)
	var spots := fighters.map(func(c: SlimeCharacter) -> Vector3: return c.global_position)
	var fastest := 0.0
	var turned := false
	var last := _gm.camera_rig.position
	var heading := Vector3.ZERO
	var clock := 0.0
	var stacked := PackedStringArray()
	while _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE and clock < 4.0:
		if clock > 0.4:
			for name_shown in _stacked_names():
				if not name_shown in stacked:
					stacked.append(name_shown)
		var step := _gm.camera_rig.position - last
		last = _gm.camera_rig.position
		fastest = maxf(fastest, step.length() / get_process_delta_time())
		if step.length() > 0.01:
			turned = turned or (heading != Vector3.ZERO and step.normalized().dot(heading) < 0.0)
			heading = step.normalized()
		if clock > 0.1:
			await _shot("7_站位_%d人_剛開始" % tied)
		if clock > 0.8:
			await _shot("8_站位_%d人" % tied)
		clock += get_process_delta_time()
		await get_tree().process_frame
	_check(fastest <= _gm.camera_rig.max_follow_speed() + 0.5 and not turned, "%d 人：鏡頭順順滑過去，沒有甩（最快每秒 %.1f 公尺）" % [tied, fastest])
	_check(stacked.is_empty(), "%d 人：預告時敵人的名字不跟提示、大橫幅疊在一起（疊到的：%s）" % [tied, "、".join(stacked)])
	var kept := true
	for i in fighters.size():
		kept = kept and fighters[i].flat_distance_to(spots[i]) < 0.05
	await _frames(3)
	_check(kept and _alive() == tied and not outside.controls_locked, "%d 人：預告時站著不動，解鎖後一個都沒少（圈外那個也在）" % tied)


## 正式規則（一條命）的突然死亡：打倒人不會直接贏，被炸死、被打死都只是少一個人，剩最後一個人才結束。
## 右上角「還剩 N 人」跟著變。
func _test_last_one() -> void:
	await _open(4, [], false, 1)
	await _gather(30.0)
	var cast := _gm.characters
	var mm := _gm.match_manager
	var ended := [0]
	mm.match_ended.connect(func(_winner: SlimeCharacter) -> void: ended[0] += 1)
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 4.0)
	await _frames(2)
	# 炸彈先停掉：這段要自己決定誰倒下。
	_gm.sudden_death.process_mode = Node.PROCESS_MODE_DISABLED
	_check(_gm.sudden_death.fighters.size() == 4 and _left_text() == GameHUD.LEFT_TEXT % 4, "剩最後一人才結束：四個人都進突然死亡，右上角寫「%s」" % _left_text())
	cast[2].receive_hit(cast[1], 9999, Vector3.RIGHT)
	await _frames(2)
	_check(not cast[2].is_alive() and mm.is_sudden_death() and ended[0] == 0, "剩最後一人才結束：突然死亡裡有人被打死，打死他的人不會直接贏")
	_check(_left_text() == GameHUD.LEFT_TEXT % 3, "剩最後一人才結束：右上角變成「%s」" % _left_text())
	cast[3].die_in_zone()
	await _frames(2)
	_check(mm.is_sudden_death() and ended[0] == 0 and mm.survivors().size() == 2 and _left_text() == GameHUD.LEFT_TEXT % 2, "剩最後一人才結束：還剩兩個人，繼續打（%s）" % _left_text())
	cast[1].receive_hit(_gm.player, 9999, Vector3.RIGHT)
	_check(not mm.is_running() and mm.winner == _gm.player and mm.ended_by_finale and not mm.ended_by_player_down, "剩最後一人才結束：只剩玩家，他贏，放決勝特寫")
	# 決勝特寫照真實時間播，固定幀率下一幀不到六十分之一秒：用真的時鐘等。
	var give_up := Time.get_ticks_msec() + 15000
	while not _gm.hud._result.visible and Time.get_ticks_msec() < give_up:
		await get_tree().process_frame
	_check(ended[0] == 1 and _gm.hud._result._title.text == "你贏了！", "剩最後一人才結束：整場只結束一次，結算寫「%s」" % _gm.hud._result._title.text)


## 突然死亡裡玩家自己倒下：這場當下結束，沒有贏家，名次是還活著的人數加一。
func _test_player_down() -> void:
	await _open(4, [], false, 1)
	await _gather(30.0)
	var cast := _gm.characters
	var mm := _gm.match_manager
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 4.0)
	await _frames(2)
	# 炸彈先停掉：這段要自己決定誰倒下。
	_gm.sudden_death.process_mode = Node.PROCESS_MODE_DISABLED
	cast[3].die_in_zone()
	_gm.player.receive_hit(cast[1], 9999, Vector3.RIGHT)
	_check(not mm.is_running() and mm.winner == null and mm.ended_by_player_down and not mm.ended_by_finale, "突然死亡裡玩家倒下：當下結束，沒有贏家，不放特寫")
	_check(mm.survivors().size() == 2 and mm.get_ranking().find(_gm.player) == 2, "突然死亡裡玩家倒下：還剩 2 人，玩家是第 3 名")
	await _until(func() -> bool: return _gm.hud._result.visible, 4.0)
	_check(_gm.hud._result.visible and _gm.hud._result._title.text == "第 3 名", "突然死亡裡玩家倒下：結算寫「%s」" % _gm.hud._result._title.text)


## 名字還看得到、卻跟時間下面的提示或中間的大橫幅疊在一起的敵人。
func _stacked_names() -> PackedStringArray:
	var overlay := _gm.hud._overlay
	var found := PackedStringArray()
	for character in overlay._shown_others():
		if overlay._name_alphas.get(character, 1.0) < 0.35:
			continue
		var words := overlay.name_rect(character)
		if words.intersects(overlay.notice_area) or words.intersects(overlay.banner_area):
			found.append(character.display_name)
	return found


## 時間到那一刻站在圈外：預告一開始就移回圈內（_test_line_up）。預告中才跑出圈的，預告時沒事，預告結束才出局。
## 本來就有的復活無敵照樣走完。
func _test_outside() -> void:
	await _open(4, [])
	await _gather(30.0)
	var outside := _gm.characters[1]
	_gm.characters[2].invuln_left = 3.0
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
	outside.global_position = _outside_spot()
	await _wait(1.7)
	_check(_gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE and not _gm.safe_zone.is_inside(outside.global_position) and outside.is_alive(), "預告中在圈外的人，預告時沒事")
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 1.0)
	_check(_gm.characters[2].invuln_left > 0.5 and _gm.characters[2].invuln_left < 1.5, "本來的復活無敵照樣走（剩 %.2f 秒）" % _gm.characters[2].invuln_left)
	await _frames(3)
	_check(not outside.is_alive() and _alive() == 3, "預告結束還在圈外才出局")


## 圈外、場地裡的一點：從圈的中心往場地中心那邊走。
func _outside_spot() -> Vector3:
	var inward := -ArenaBounds.to_round(_gm.safe_zone.center)
	inward.y = 0.0
	if inward.length() < 0.1:
		inward = Vector3.RIGHT
	return _spot(ArenaBounds.from_round(inward.normalized() * (_gm.safe_zone.radius + 1.5)))


# ---------- 兩條橫幅 ----------

## 「突然死亡！」還在畫面上的時候分出勝負（打倒最後一個對手）：馬上收掉，「決勝！」出來時只有一條。
func _test_banners() -> void:
	await _open(4, [], false, 1)
	await _gather(30.0)
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 4.0)
	var banner := _gm.hud.find_child("SuddenDeathHud", true, false) as SuddenDeathHud
	_check(not banner.is_showing(), "解鎖時「突然死亡！」已經收掉")
	banner._on_announced(_gm.sudden_death.fighters)
	await _wait(0.4)
	_check(banner.is_showing(), "（把「突然死亡！」叫回畫面上）")
	for i: int in [2, 3]:
		_gm.characters[i].die_in_zone()
	_check(_gm.match_manager.is_running() and banner.visible, "還剩兩個人：還沒分出勝負，「突然死亡！」還在")
	_gm.characters[1].receive_hit(_gm.player, 9999, Vector3.RIGHT)
	_check(_gm.finale.is_playing() and not banner.visible, "分出勝負的那一刻「突然死亡！」就收掉")
	var alone := true
	var give_up := Time.get_ticks_msec() + 8000
	var title_at := -1
	while Time.get_ticks_msec() < give_up and (title_at < 0 or Time.get_ticks_msec() < title_at + 500):
		alone = alone and not banner.visible
		if _gm.finale.title_shown() and title_at < 0:
			title_at = Time.get_ticks_msec()
		await get_tree().process_frame
	_check(title_at > 0 and alone, "「決勝！」出來時只有這一條橫幅")
	await _shot("3_決勝")


# ---------- 隊伍色 ----------

func _oklab(color: Color) -> Vector3:
	var c := color.srgb_to_linear()
	var l := pow(0.4122 * c.r + 0.5363 * c.g + 0.0815 * c.b, 1.0 / 3.0)
	var m := pow(0.2119 * c.r + 0.6807 * c.g + 0.1074 * c.b, 1.0 / 3.0)
	var s := pow(0.0883 * c.r + 0.2817 * c.g + 0.63 * c.b, 1.0 / 3.0)
	return Vector3(0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s)


func _test_colors() -> void:
	var colors := TeamPalette.COLORS
	var closest := INF
	var pair := ""
	var greens := PackedStringArray()
	var stale := PackedStringArray()
	for i in colors.size():
		for j in i:
			var gap := _oklab(colors[i]).distance_to(_oklab(colors[j]))
			if gap < closest:
				closest = gap
				pair = "%d、%d" % [j, i]
		if i > 0 and colors[i].s > 0.2 and colors[i].h > GREEN_HUE.x and colors[i].h < GREEN_HUE.y:
			greens.append(str(i))
		# 頭像左邊那一塊是隊伍色的圓底：顏色改了沒重烘就會對不上。
		var baked := TeamPalette.avatar(colors[i]).get_image().get_pixel(14, 80)
		var wanted := colors[i].lerp(FlatPalette.WALL, 0.55 if colors[i].get_luminance() > 0.12 else 0.7)
		if _oklab(baked).distance_to(_oklab(wanted)) > 0.03:
			stale.append(str(i))
	_check(colors.size() == MatchRules.MAX_FIGHTERS and closest > MIN_COLOR_GAP, "十個隊伍色兩兩分得開（最近的是 %s，差 %.3f）" % [pair, closest])
	_check(greens.is_empty(), "綠色只有玩家用（撞到的：%s）" % ", ".join(greens))
	_check(stale.is_empty(), "頭像跟隊伍色一致（要重烘的：%s）" % ", ".join(stale))


func _test_match_colors() -> void:
	await _open(10, ["crack", "spear", "champion"])
	var seen: Array[Color] = []
	var worn := true
	for character in _gm.characters:
		if not character.body_color in seen:
			seen.append(character.body_color)
		var shown: Variant = character.visual._material.get_shader_parameter(&"team_color")
		worn = worn and shown is Color and (shown as Color).is_equal_approx(character.body_color)
	_check(seen.size() == 10 and _gm.player.body_color == TeamPalette.player_color(), "十人場含三個菁英：十個人十種顏色，玩家是綠色")
	_check(worn and _gm.characters.slice(1, 4).all(func(c: SlimeCharacter) -> bool: return not c.elite_id.is_empty()), "菁英身上的隊伍色也是同一套")
	if not _shots:
		return
	_gm.safe_zone.lethal = false
	_gm.hud._show_notice("", Color.WHITE, 0.0)
	for i in 10:
		_gm.characters[i].global_position = Vector3([0.0, -4.4, -2.2, 2.2, 4.4][i % 5], 0.0, -1.2 if i < 5 else 1.8)
		_gm.characters[i].facing = Vector3.BACK
		_gm.characters[i].invuln_left = 0.0
	await _wait(1.4)
	await _shot("4_十個人")


# ---------- 名牌與提示 ----------

## 開場的提示還在時往畫面上緣跳：提示在最下面，名牌全程碰不到它，提示一直看得到。
func _test_plate() -> void:
	await _open(4, [])
	_gm.safe_zone.lethal = false
	for i in range(1, 4):
		_gm.characters[i].global_position = Vector3(-6.0 + 3.0 * i, 0.0, 9.0)
	var player := _gm.player
	var notice := _gm.hud._notice
	_gm.hud._show_notice(GameHUD.GOAL_TEXT, UiStyle.chip_text(), 30.0)
	player.global_position = ArenaBounds.rim(Vector3.FORWARD, 5.0)
	player.invuln_left = 0.0
	_gm.camera_rig.snap_to_target()
	await _wait(0.5)
	_check(notice.is_visible_in_tree() and _gm.hud._notice_line.modulate.a > 0.99, "平常站在畫面中間：提示照樣看得到（名牌離它 %.0f 像素）" % (notice.get_global_rect().position.y - _gm.hud._overlay.tag_rect(player).end.y))
	await _shot("5_提示")
	player.slash.release_toward(Vector3.FORWARD * 4.0)
	var touched := 0.0
	var dimmest := 1.0
	var clock := 0.0
	while clock < 1.5:
		await get_tree().process_frame
		clock += get_process_delta_time()
		dimmest = minf(dimmest, _gm.hud._notice_line.modulate.a)
		if notice.get_global_rect().intersects(_gm.hud._overlay.tag_rect(player)):
			touched += get_process_delta_time()
	await _shot("6_名牌在上緣")
	_check(touched == 0.0 and dimmest > 0.99, "跳到上緣：名牌沒碰到提示（%.2f 秒），提示一直看得到（最淡 %.2f）" % [touched, dimmest])


# ---------- 量數字 ----------

## 電腦在最後一圈打 4 秒，時間到時活著的全部進突然死亡。印預告時死幾個人、解鎖後幾秒分出勝負。
func _measure(rounds: int) -> void:
	var times: Array[float] = []
	var died := 0
	for i in rounds:
		await _open(10, [], true)
		await _gather(4.0)
		var mm := _gm.match_manager
		await _until(func() -> bool: return mm.time_left < 0.03 or not mm.is_running(), 6.0)
		var alive := _gm.characters.filter(func(c: SlimeCharacter) -> bool: return c.is_alive() and c != _gm.player)
		if alive.size() < 2 or not mm.is_running():
			print("[suddentest] 第 %d 場時間到前就剩不到兩個人，不算" % (i + 1))
			continue
		await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
		var start := _alive()
		await _until(func() -> bool: return _gm.sudden_death.phase != SuddenDeath.Phase.ANNOUNCE, 4.0)
		died += start - _alive()
		var clock := 0.0
		var blow := [""]
		var note := func(_victim: SlimeCharacter, killer: SlimeCharacter) -> void:
			blow[0] = "炸彈" if killer == null else ("普攻" if killer.melee.is_attacking() else "跳斬")
		GameEvents.character_died.connect(note)
		while mm.is_running() and clock < 60.0:
			clock += get_process_delta_time()
			await get_tree().process_frame
		GameEvents.character_died.disconnect(note)
		times.append(clock)
		print("[suddentest] 第 %d 場：%d 人，解鎖後 %.2f 秒，%s（%s）" % [i + 1, start, clock, "打死人" if mm.ended_by_finale else "剩一個人", blow[0]])
	times.sort()
	if times.is_empty():
		return
	print("[suddentest] ===== %d 場：預告時死 %d 人；解鎖後分出勝負 最短 %.2f、中位 %.2f、最長 %.2f 秒，0.3 秒內 %d 場 =====" % [
		times.size(), died, times[0], times[times.size() / 2], times[-1], times.filter(func(t: float) -> bool: return t < 0.3).size(),
	])


# ---------- 小工具 ----------

func _shot(shot: String) -> void:
	if not _shots or _taken.has(shot):
		return
	_taken.append(shot)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%s.png" % [SHOT_DIR, shot]))


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while clock < limit and not done.call():
		clock += get_process_delta_time()
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	_passes += int(ok)
	_failures += int(not ok)
	print("[suddentest] %s %s" % ["PASS" if ok else "FAIL:", what])
