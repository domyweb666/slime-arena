extends Node
## 比賽設定測試（正常遊玩不會載入）：人數、目標殺數、每個角色各自的屬性、出生點、排名板與結算人多時不出錯。
## 用法：godot --headless --path . res://scenes/debug/RulesTest.tscn -- --autotest-rules
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const FLAG := "--autotest-rules"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
## 人數、目標殺數。
const CASES: Array[Vector2i] = [Vector2i(4, 6), Vector2i(7, 9), Vector2i(10, 12)]

var _passes := 0
var _failures: Array[String] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("比賽設定測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	var fallback := MatchRules.for_match()
	_check(fallback.fighter_count == 4 and fallback.kill_target == 6, "沒指定時是 4 人、6 殺")
	for venue in LeagueData.VENUES:
		var with_elites := LeagueData.match_rules(venue)
		var without := LeagueData.match_rules(venue, false)
		_check(with_elites.elites == venue["elites"] and without.elites.is_empty(), "%s：菁英可以關掉，預設有" % venue["name"])
		_check(without.fighter_count == with_elites.fighter_count and without.kill_target == with_elites.kill_target and without.lives == with_elites.lives, "%s：關掉菁英，人數、殺數、命數不變" % venue["name"])
	for case in CASES:
		await _test_case(case.x, case.y)
	print("[rulestest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_case(fighters: int, kills: int) -> void:
	var tag := "%d 人 %d 殺" % [fighters, kills]
	MatchRules.next = MatchRules.create(fighters, kills)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await get_tree().create_timer(0.1).timeout
	await _until(func() -> bool: return get_tree().current_scene is GameManager)
	var gm := get_tree().current_scene as GameManager
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	_check(gm.characters.size() == fighters and gm.match_manager.rules.kill_target == kills, "%s：場上人數與目標對" % tag)
	_test_spawns(gm, tag)
	await get_tree().process_frame
	_test_hud(gm, tag)
	_test_stats(gm, tag)

	var mm := gm.match_manager
	gm.player.kills = kills - 2
	var victims := gm.characters.slice(1, 3)
	for i in 2:
		var victim: SlimeCharacter = victims[i]
		victim.invuln_left = 0.0
		victim.receive_hit(gm.player, victim.health.max_hp, Vector3.RIGHT)
		if i == 0:
			_check(mm.is_running() and gm.player.kills == kills - 1, "%s：差一殺還沒結束" % tag)
	_check(not mm.is_running() and mm.winner == gm.player and gm.player.kills == kills, "%s：達到設定的擊殺數就結束" % tag)
	await _until(func() -> bool: return gm.hud._result.visible)
	var result := gm.hud._result
	_check(result.visible and result.stage.cast.size() == 4 and result.stage.cast[0]["character"] == gm.player, "%s：結算台上 4 個人、自己在前面" % tag)
	_check(result._reason.text.contains(str(kills)), "%s：結算那句話寫的是設定的殺數（%s）" % [tag, result._reason.text])


func _test_spawns(gm: GameManager, tag: String) -> void:
	var points := gm.arena.spawn_points_for(gm.characters.size())
	var nearest := INF
	var clear := true
	for i in points.size():
		clear = clear and not Crate.blocks(get_tree(), points[i], Cfg.data.body_radius)
		for j in i:
			nearest = minf(nearest, points[i].distance_to(points[j]))
	_check(points.size() == gm.characters.size() and nearest > Cfg.data.body_radius * 2.0, "%s：出生點不重疊（最近 %.2f 公尺）" % [tag, nearest])
	_check(clear, "%s：出生點沒有卡在木箱裡" % tag)


func _test_hud(gm: GameManager, tag: String) -> void:
	# 自己墊底：排名板還是要看得到自己。
	for i in range(1, gm.characters.size()):
		gm.characters[i].kills = 1
	gm.hud._update_ranking()
	var shown := 0
	var own := false
	for row in gm.hud._rank_rows:
		if row.visible:
			shown += 1
			own = own or row.name_label.text == gm.player.display_name
	_check(shown == GameHUD.RANK_MAX_ROWS and own, "%s：排名板 %d 行，有自己" % [tag, shown])
	gm.hud._update_player_info()
	_check(gm.hud._kills_label.text.contains(str(gm.match_manager.rules.kill_target)), "%s：右上目標是設定的殺數（%s）" % [tag, gm.hud._kills_label.text])


func _test_stats(gm: GameManager, tag: String) -> void:
	var a := gm.characters[1]
	var b := gm.characters[2]
	a.stats.slash_charges = 3
	a.stats.slash_charge_time = 1.0
	a.stats.slash_range = 3.0
	a.stats.slash_radius = 2.5
	a.stats.move_speed = 9.0
	a.stats.kill_heal = 15
	var normal := FighterStats.from_config(Cfg.data)
	_check(
		b.slash.charges() == normal.slash_charges and b.slash_radius() == normal.slash_radius
		and b.current_move_speed() == normal.move_speed and b.stats.slash_range == normal.slash_range,
		"%s：改一個人的屬性，別人不變" % tag,
	)
	var target := a.slash.clamp_target(a.global_position - a.global_position.normalized() * 6.0)
	_check(
		a.slash.charges() == 3 and a.slash_radius() == 2.5 and a.current_move_speed() == 9.0
		and is_equal_approx(a.flat_distance_to(target), 3.0),
		"%s：改過的人照自己的屬性" % tag,
	)
	a.health.hp = 50
	var last := gm.characters[3]
	last.invuln_left = 0.0
	last.receive_hit(a, last.health.max_hp, Vector3.RIGHT)
	_check(a.health.hp == 65 and b.health.hp == b.health.max_hp, "%s：擊殺回血只回打倒人的那個" % tag)


func _until(condition: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
	else:
		_failures.append(label)
	print("[rulestest] %s: %s" % ["PASS" if condition else "FAIL", label])
