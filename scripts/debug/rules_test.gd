extends Node
## 比賽設定測試（正常遊玩不會載入）：人數、目標殺數、每個角色各自的屬性、出生點、排名板與結算人多時不出錯。
## 正式規則（一條命、沒有殺數目標）：只剩自己才贏、自己倒下這場就結束、右上角「還剩 N 人」、結算怎麼寫。
## 有殺數目標、多條命是測試專用的設定（CASES 與 _test_many_lives），規則還留著所以照樣驗。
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
	await _test_one_life_win()
	await _test_one_life_down(6, 1)
	await _test_one_life_down(4, 2)
	await _test_many_lives()
	print("[rulestest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


## 照 rules 開一場，電腦關掉、圈外不判死。
func _open(rules: MatchRules) -> GameManager:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	MatchRules.next = rules
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await get_tree().create_timer(0.1).timeout
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.get_instance_id() != old_id)
	var gm := get_tree().current_scene as GameManager
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	return gm


func _test_case(fighters: int, kills: int) -> void:
	var tag := "%d 人 %d 殺" % [fighters, kills]
	var gm := await _open(MatchRules.create(fighters, kills))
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


# ---------- 正式規則：一條命、活到最後一個贏 ----------

func _left_text(gm: GameManager) -> String:
	return (gm.hud.find_child("LeftLabel", true, false) as Label).text


func _knock_out(victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)


## 結算名次表第一行（欄位名稱）的字。
func _place_heads(gm: GameManager) -> PackedStringArray:
	var heads := PackedStringArray()
	for cell in gm.hud._result._column.find_child("Places", true, false).get_child(0).get_children():
		if cell is Label:
			heads.append((cell as Label).text)
	return heads


## 贏：四個人（含瘋牛），打倒菁英、殺數再高都不會贏，別人都倒下只剩自己才贏。
func _test_one_life_win() -> void:
	var rules := MatchRules.create(4, 0, 16.0, 1)
	rules.elites.assign(["bull"])
	var gm := await _open(rules)
	var mm := gm.match_manager
	var bull := gm.characters[1]
	await get_tree().process_frame
	_check(mm.max_lives() == 1 and mm.rules.kill_target == 0, "一條命：每人一條命、沒有殺數目標")
	_check(
		gm.player.health.max_hp == Cfg.data.one_life_max_hp and gm.characters[2].health.max_hp == Cfg.data.one_life_max_hp and gm.characters[3].health.hp == Cfg.data.one_life_max_hp,
		"一條命：不是聯賽時，玩家與一般對手的血量都照 GameConfig.one_life_max_hp（%d）" % gm.player.health.max_hp,
	)
	_check(gm.hud._notice.text == GameHUD.GOAL_TEXT and not GameHUD.GOAL_TEXT.contains("%"), "一條命：開場提示是「%s」" % gm.hud._notice.text)
	var left := gm.hud.find_child("LeftLabel", true, false) as Label
	var old_hidden := true
	for old: String in ["KillsLabel", "LivesLabel", "Ranking"]:
		old_hidden = old_hidden and not (gm.hud.find_child(old, true, false) as Control).is_visible_in_tree()
	_check(left.is_visible_in_tree() and left.text == GameHUD.LEFT_TEXT % 4 and SafeArea.rect().grow(0.5).encloses(left.get_global_rect()), "一條命：右上角寫「%s」，在安全區裡" % left.text)
	_check(old_hidden, "一條命：擊殺、命數、排名板都不顯示")

	_knock_out(bull, gm.player)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(mm.is_eliminated(bull) and mm.is_running(), "一條命：打倒菁英，他直接出局，比賽還沒結束")
	_check(gm.player.kills == bull.kill_worth and bull.kill_worth > 1 and gm.player.takedowns == 1 and mm.shown_kills(gm.player) == 1, "一條命：打倒菁英，給玩家看的打倒數只算 1（殺數算 %d）" % gm.player.kills)
	var own_row := ""
	for row in gm.hud._rank_rows:
		if row.name_label.text == gm.player.display_name:
			own_row = row.kills_label.text
	_check(own_row == "1", "一條命：排名板自己那一行（沒顯示、照常更新）的打倒數也是 1（%s）" % own_row)
	_check(_left_text(gm) == GameHUD.LEFT_TEXT % 3, "一條命：有人倒下，右上角馬上變「%s」" % _left_text(gm))
	gm.player.kills = 50
	gm.characters[2].invuln_left = 0.0
	gm.characters[2].die_in_zone()
	await get_tree().create_timer(Cfg.data.respawn_delay + 0.6).timeout
	_check(mm.is_running() and mm.winner == null, "一條命：殺數再高也不會贏，還有兩個人就繼續打")
	_check(not bull.is_alive() and not gm.characters[2].is_alive() and mm.survivors().size() == 2, "一條命：倒下的人不會復活")
	_check(_left_text(gm) == GameHUD.LEFT_TEXT % 2, "一條命：被圈扣死的也算少一個人（%s）" % _left_text(gm))
	_knock_out(gm.characters[3], gm.player)
	_check(not mm.is_running() and mm.winner == gm.player and mm.ended_by_finale and not mm.ended_by_player_down, "一條命：只剩玩家一個人，他贏，放決勝特寫")
	await _until(func() -> bool: return gm.hud._result.visible)
	var result := gm.hud._result
	_check(result._title.text == "你贏了！" and result._reason.text == "最後只剩你還站著", "一條命：贏的結算寫「%s」「%s」" % [result._title.text, result._reason.text])
	_check(_place_heads(gm) == PackedStringArray(["這場名次", "打倒"]), "一條命：結算名次表沒有「倒下」欄 %s" % _place_heads(gm))


## 輸：玩家倒下時場上還有 left 個人。當下結束，約 1.5 秒後結算，名次是 left 加一；只剩一個人的話那個人就是贏家。
func _test_one_life_down(fighters: int, left: int) -> void:
	var tag := "%d 人、倒下時還剩 %d 人" % [fighters, left]
	var gm := await _open(MatchRules.create(fighters, 0, 16.0, 1))
	var mm := gm.match_manager
	var ended := [0]
	mm.match_ended.connect(func(_winner: SlimeCharacter) -> void: ended[0] += 1)
	var hitter := gm.characters[1]
	for i in range(left + 1, fighters):
		_knock_out(gm.characters[i], hitter)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(mm.is_running() and mm.survivors().size() == left + 1 and _left_text(gm) == GameHUD.LEFT_TEXT % (left + 1), "%s：倒下之前還在打（%s）" % [tag, _left_text(gm)])
	var plays := gm.achievements.progress.plays
	var down_at := Time.get_ticks_msec()
	_knock_out(gm.player, hitter)
	_check(not mm.is_running() and mm.ended_by_player_down and not mm.ended_by_finale and ended[0] == 1, "%s：玩家一倒下這場當下結束，不放決勝特寫" % tag)
	_check(mm.winner == (hitter if left == 1 else null), "%s：%s" % [tag, "只剩一個人，他是贏家" if left == 1 else "還有好幾個人，沒有贏家"])
	_check(mm.get_ranking().find(gm.player) == left and mm.survivors().size() == left, "%s：玩家的名次是還活著的人數加一（第 %d 名）" % [tag, left + 1])
	_check(gm.achievements.progress.plays == plays + 1 and gm.achievements.progress.win_streak == 0, "%s：成就算打完一場、沒贏" % tag)
	await get_tree().process_frame
	_check(not gm.hud._result.visible and gm.camera_rig.target == gm.player, "%s：先看自己倒地，鏡頭不換人，結算還沒出來" % tag)
	if left > 1:
		_knock_out(gm.characters[2], hitter)
	await _until(func() -> bool: return gm.hud._result.visible)
	var waited := (Time.get_ticks_msec() - down_at) / 1000.0
	_check(waited > GameHUD.PLAYER_DOWN_RESULT_DELAY - 0.2 and waited < GameHUD.PLAYER_DOWN_RESULT_DELAY + 2.0, "%s：倒下約 %.1f 秒後跳結算（等了 %.2f 秒）" % [tag, GameHUD.PLAYER_DOWN_RESULT_DELAY, waited])
	var result := gm.hud._result
	_check(ended[0] == 1 and mm.survivors().size() == left, "%s：結束之後再有人倒下不算，也不會再結束一次" % tag)
	_check(result._title.text == "第 %d 名" % (left + 1) and result._reason.text == "你倒下時，場上還剩 %d 人" % left, "%s：結算寫「%s」「%s」" % [tag, result._title.text, result._reason.text])
	_check(result.stage != null and not result.stage.cast.is_empty() and _place_heads(gm) == PackedStringArray(["這場名次", "打倒"]), "%s：結算台有人、名次表沒有「倒下」欄" % tag)


## 多條命（測試專用）：玩家還有命時倒下會復活、比賽繼續；命用完那一次才結束。名次表多一欄「倒下」。
func _test_many_lives() -> void:
	var gm := await _open(MatchRules.create(4, 99, 16.0, 2))
	var mm := gm.match_manager
	var hitter := gm.characters[1]
	_check(mm.max_lives() == 2 and gm.player.health.max_hp == Cfg.data.max_hp, "多條命（測試用）：兩條命，血量照 GameConfig.max_hp")
	_knock_out(gm.player, hitter)
	_check(mm.is_running() and not mm.is_eliminated(gm.player) and mm.lives_left(gm.player) == 1, "多條命（測試用）：倒下一次還有命，比賽繼續")
	await _until(func() -> bool: return gm.player.is_alive())
	_check(gm.player.is_alive() and mm.is_running(), "多條命（測試用）：還有命就會復活")
	_knock_out(gm.player, hitter)
	_check(not mm.is_running() and mm.ended_by_player_down and mm.winner == null and mm.is_eliminated(gm.player), "多條命（測試用）：命用完倒下，這場一樣當下結束")
	await _until(func() -> bool: return gm.hud._result.visible)
	_check(gm.hud._result._title.text == "第 4 名" and _place_heads(gm) == PackedStringArray(["這場名次", "打倒", "倒下"]), "多條命（測試用）：結算寫「%s」，名次表有「倒下」欄 %s" % [gm.hud._result._title.text, _place_heads(gm)])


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
