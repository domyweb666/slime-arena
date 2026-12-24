extends Node
## 突然死亡與介面的測試（正常遊玩不會載入）：預告時誰都不會受傷、兩條橫幅不疊、十個隊伍色分得開、名牌不跟提示疊在一起。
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
	await _test_outside()
	await _test_banners()
	_test_colors()
	await _test_match_colors()
	await _test_plate()
	print("[suddentest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 預告時誰都不會受傷 ----------

## 開一場、關掉電腦、所有人站進最後一圈，血只剩 1（隨便一下就死），時間剩 30 秒。
func _open(fighters: int, elites: Array[String], keep_ai := false) -> void:
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(fighters, 99, 28.0, 9)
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
		_gm.characters[i].respawn(_spot(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * 4.2))
		_gm.characters[i].invuln_left = 0.0
	await _frames(2)
	_gm.safe_zone.lethal = true
	_gm.camera_rig.snap_to_target()


func _spot(offset: Vector3) -> Vector3:
	return _gm.safe_zone.center + offset


func _put(index: int, offset: Vector3) -> void:
	_gm.characters[index].global_position = _spot(offset)


func _time_up() -> void:
	for character in _gm.characters:
		if character.is_alive():
			character.kills = 3
	_gm.match_manager.time_left = 0.0001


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


## 時間到那一刻站在圈外：預告時沒事，預告結束才出局。本來就有的復活無敵照樣走完。
func _test_outside() -> void:
	await _open(4, [])
	await _gather(30.0)
	var outside := _gm.characters[1]
	_gm.characters[2].invuln_left = 3.0
	_time_up()
	outside.global_position = _outside_spot()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
	await _wait(1.7)
	_check(_gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE and not _gm.safe_zone.is_inside(outside.global_position) and outside.is_alive(), "站在圈外的人，預告時沒事")
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 1.0)
	_check(_gm.characters[2].invuln_left > 0.5 and _gm.characters[2].invuln_left < 1.5, "本來的復活無敵照樣走（剩 %.2f 秒）" % _gm.characters[2].invuln_left)
	await _frames(3)
	_check(not outside.is_alive() and _alive() == 3, "預告結束還在圈外才出局")


## 圈外、場地裡的一點：從圈的中心往場地中心那邊走。
func _outside_spot() -> Vector3:
	var inward := -_gm.safe_zone.center
	inward.y = 0.0
	if inward.length() < 0.1:
		inward = Vector3.RIGHT
	return _spot(inward.normalized() * (_gm.safe_zone.radius + 1.5))


# ---------- 兩條橫幅 ----------

## 「突然死亡！」還在畫面上的時候分出勝負：馬上收掉，「決勝！」出來時只有一條。
func _test_banners() -> void:
	await _open(4, [])
	await _gather(30.0)
	_time_up()
	await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.BOMBS, 4.0)
	var banner := _gm.hud.find_child("SuddenDeathHud", true, false) as SuddenDeathHud
	_check(not banner.is_showing(), "解鎖時「突然死亡！」已經收掉")
	banner._on_announced(_gm.sudden_death.fighters)
	await _wait(0.4)
	_check(banner.is_showing(), "（把「突然死亡！」叫回畫面上）")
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

## 開場的提示還在時往畫面上緣跳：名牌碰到提示那一行時，提示已經淡掉；跳回來再淡回來。
func _test_plate() -> void:
	await _open(4, [])
	_gm.safe_zone.lethal = false
	for i in range(1, 4):
		_gm.characters[i].global_position = Vector3(-6.0 + 3.0 * i, 0.0, 9.0)
	var player := _gm.player
	var notice := _gm.hud._notice
	_gm.hud._show_notice(GameHUD.GOAL_TEXT % 12, UiStyle.chip_text(), 30.0)
	player.global_position = Vector3(0.0, 0.0, -ArenaBounds.reach(5.0))
	player.invuln_left = 0.0
	_gm.camera_rig.snap_to_target()
	await _wait(0.5)
	_check(notice.is_visible_in_tree() and _gm.hud._notice_line.modulate.a > 0.99, "平常站在畫面中間：提示照樣看得到（名牌離它 %.0f 像素）" % (_gm.hud._overlay.tag_rect(player).position.y - notice.get_global_rect().end.y))
	await _shot("5_提示")
	player.slash.release_toward(Vector3.FORWARD * 4.0)
	var touched := 0.0
	var stacked := 0.0
	var shot := false
	var clock := 0.0
	while clock < 1.5:
		await get_tree().process_frame
		clock += get_process_delta_time()
		if notice.get_global_rect().intersects(_gm.hud._overlay.tag_rect(player)):
			touched += get_process_delta_time()
			if _gm.hud._notice_line.modulate.a > 0.35:
				stacked += get_process_delta_time()
			if touched > 0.15 and not shot:
				shot = true
				await _shot("6_名牌在上緣")
	_check(touched > 0.2 and stacked <= 0.07, "跳到上緣：名牌碰到提示 %.2f 秒，其中字疊字 %.2f 秒（最多 0.07）" % [touched, stacked])
	player.global_position = Vector3(0.0, 0.0, 3.0)
	_gm.camera_rig.snap_to_target()
	await _wait(0.4)
	_check(_gm.hud._notice_line.modulate.a > 0.99, "離開之後提示淡回來")


# ---------- 量數字 ----------

## 電腦在最後一圈打 4 秒，時間到時活著的隨機 2～4 個人同分。印預告時死幾個人、解鎖後幾秒分出勝負。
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
		for j in alive.size():
			alive[j].kills = 50 if j < 2 + i % 3 else 1
		await _until(func() -> bool: return _gm.sudden_death.phase == SuddenDeath.Phase.ANNOUNCE, 1.0)
		var start := _alive()
		await _until(func() -> bool: return _gm.sudden_death.phase != SuddenDeath.Phase.ANNOUNCE, 4.0)
		died += start - _alive()
		var clock := 0.0
		while mm.is_running() and clock < 60.0:
			clock += get_process_delta_time()
			await get_tree().process_frame
		times.append(clock)
		print("[suddentest] 第 %d 場：%d 人，解鎖後 %.2f 秒，%s" % [i + 1, start, clock, "打死人" if mm.ended_by_finale else "剩一個人"])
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
