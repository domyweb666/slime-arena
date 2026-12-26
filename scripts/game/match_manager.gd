class_name MatchManager
extends Node
## 一場對戰的規則：倒數計時、記擊殺、記命數與出局、判定勝負。
## 每人 lives 條命，死滿就出局；第 no_respawn_from_round 圈開始縮之後，死了也直接出局。
## 贏法：活到最後的人獲勝；有分隊（SlimeCharacter.team）時是場上只剩一隊就獲勝。聯賽與單場練習每人一條命、沒有殺數目標（kill_target 是 0）；
## kill_target 大於 0 時（測試、命令列 --kills），先拿到這麼多殺的人也直接獲勝。
## 玩家（player）一出局這場就結束，不等其他人打完：他的名次是當時還沒出局的人數加一。
## 時間到還有好幾個人活著，全部進「突然死亡」（SuddenDeath 管預告、血變 1、掉炸彈），一樣打到只剩一個人。

enum State { PLAYING, SUDDEN_DEATH, ENDED }

signal match_ended(winner: SlimeCharacter)
## 時間到、還活著的人進突然死亡的那一刻發出。fighters 是這些人。
signal sudden_death_started(fighters: Array[SlimeCharacter])
## 有人死了而且規則都算完（擊殺數、出局）之後發出。HUD 用這個跳提示，才拿得到算好的人數。
signal death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, eliminated: bool)
## 到了不再復活的那一圈的那一刻發出。
signal respawn_closed
## 決勝那一殺（拿到目標殺數、打到只剩一人）：勝負已定（state 已是 ENDED），
## 特寫開始播的那一刻發出；特寫播完才發 match_ended。沒接特寫（模擬模式）就不發，直接 match_ended。
signal decisive_kill(victim: SlimeCharacter, killer: SlimeCharacter, winner: SlimeCharacter)

## 這一場的設定（目標殺數在這裡）。
var rules: MatchRules
var state := State.PLAYING
var time_left := 0.0
## 贏家。玩家倒下而結束、場上還有好幾個人時沒有贏家，是 null。
var winner: SlimeCharacter
## 玩家那一隻（GameManager 在加進場景前設好）：他一出局這場就結束。沒設（單獨測規則）就照一般規則打完。
var player: SlimeCharacter
## 這場是不是因為玩家倒下而結束（不放決勝特寫，HUD 等他倒地再跳結算）。
var ended_by_player_down := false
## 決勝一擊特寫（GameManager 接上；模擬模式不接）。
var finale: DecisiveFinale
## 這場是不是以決勝特寫收尾（HUD 用來決定結算要不要再等一下）。
var ended_by_finale := false

var _cfg: GameConfig
var _characters: Array[SlimeCharacter] = []
## 出局的人，照出局先後排。
var _eliminated: Array[SlimeCharacter] = []
var _respawn_was_open := true


func setup(characters: Array[SlimeCharacter], match_rules: MatchRules) -> void:
	rules = match_rules
	_characters = characters


func _ready() -> void:
	assert(not _characters.is_empty(), "MatchManager 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(max_lives() >= 1, "lives 至少要 1")
	assert(rules.kill_target >= 0, "kill_target 不可以是負的（0 = 沒有殺數目標）")
	assert(player == null or _characters.has(player), "player 要是場上的人")
	assert(
		_cfg.no_respawn_from_round >= 1 and _cfg.no_respawn_from_round <= _cfg.zone_round_shrink_at.size(),
		"no_respawn_from_round 要是縮圈時刻表裡的其中一圈（1～%d）" % _cfg.zone_round_shrink_at.size(),
	)
	time_left = _cfg.match_duration
	_respawn_was_open = respawn_open()
	GameEvents.character_died.connect(_on_character_died)


func _process(delta: float) -> void:
	var open := respawn_open()
	if _respawn_was_open and not open and is_running():
		respawn_closed.emit()
	_respawn_was_open = open
	if state != State.PLAYING:
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_on_time_up()


func is_running() -> bool:
	return state != State.ENDED


## 對戰已經過了幾秒。突然死亡時 time_left 停在 0，這裡就停在整場的秒數。
func elapsed() -> float:
	return _cfg.match_duration - time_left


## 現在死掉還能不能復活（跟命數無關，只看時間到了不再復活的那一圈沒）。
func respawn_open() -> bool:
	return elapsed() < _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]


## 這個人（剛死的話，用他現在的死亡次數算）還能不能復活。突然死亡裡死了一律出局。
func can_respawn(character: SlimeCharacter) -> bool:
	return character.deaths < max_lives() and respawn_open() and state != State.SUDDEN_DEATH


## 現在是不是突然死亡（不出技能書、問號箱的那段）。
func is_sudden_death() -> bool:
	return state == State.SUDDEN_DEATH


## 這一場每人幾條命：這一場有指定就照指定的，沒有就照 GameConfig。
func max_lives() -> int:
	return rules.lives if rules.lives != MatchRules.DEFAULT_LIVES else _cfg.lives


## 還剩幾條命（含現在這條）。
func lives_left(character: SlimeCharacter) -> int:
	return maxi(max_lives() - character.deaths, 0)


func is_eliminated(character: SlimeCharacter) -> bool:
	return _eliminated.has(character)


## 還沒出局的人（死了在等復活的也算）。
func survivors() -> Array[SlimeCharacter]:
	var list: Array[SlimeCharacter] = []
	for character in _characters:
		if not is_eliminated(character):
			list.append(character)
	return list


## 排名：還沒出局的在前面，照擊殺數由高到低（同分維持原本順序）；
## 出局的排後面，越晚出局排越前面。
func get_ranking() -> Array[SlimeCharacter]:
	var ranking := survivors()
	ranking.sort_custom(_ranks_higher)
	for i in range(_eliminated.size() - 1, -1, -1):
		ranking.append(_eliminated[i])
	return ranking


## 給玩家看的「打倒」數（排行、結算）。沒有殺數目標（聯賽與單場練習的一條命）時是親手打倒幾個人；
## 有殺數目標時勝負看殺數（打倒菁英一次算好幾殺），就照殺數顯示，才跟目標對得上。
func shown_kills(character: SlimeCharacter) -> int:
	return character.kills if rules.kill_target > 0 else character.takedowns


func _ranks_higher(left: SlimeCharacter, right: SlimeCharacter) -> bool:
	if left.kills != right.kills:
		return left.kills > right.kills
	return _characters.find(left) < _characters.find(right)


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if state == State.ENDED:
		return
	if killer != null:
		killer.kills += victim.kill_worth
		killer.takedowns += 1
	var eliminated := not can_respawn(victim)
	if eliminated:
		_eliminated.append(victim)
	death_resolved.emit(victim, killer, eliminated)

	if rules.kill_target > 0 and killer != null and killer.kills >= rules.kill_target:
		_finish(killer, victim, killer)
		return
	var alive := survivors()
	# 玩家倒下：這場當下結束，不放特寫。只剩一個人就是他贏，還有好幾個人就沒有贏家。
	if eliminated and victim == player and not alive.is_empty():
		ended_by_player_down = true
		_finish(_lead_of(alive) if _one_side_left(alive) else null)
		return
	if _one_side_left(alive):
		# 只剩一個人就是他贏；同一刻全部出局（例如最後兩個一起被圈扣死）就是最後出局、排第一的那個。
		_finish(_lead_of(alive) if not alive.is_empty() else get_ranking()[0], victim, killer)


## 還沒出局的人裡沒有誰要打誰了：只剩一個、都沒了，或剩下的都同一隊。
func _one_side_left(alive: Array[SlimeCharacter]) -> bool:
	return alive.all(func(other: SlimeCharacter) -> bool: return not alive[0].is_foe(other))


## 贏的這一隊由誰代表：有玩家就是玩家，不然是排名最前面的。
func _lead_of(alive: Array[SlimeCharacter]) -> SlimeCharacter:
	return player if alive.has(player) else get_ranking()[0]


func _on_time_up() -> void:
	_start_sudden_death()


## 時間到：還活著的人全部進突然死亡，不比擊殺數。
func _start_sudden_death() -> void:
	state = State.SUDDEN_DEATH
	sudden_death_started.emit(survivors())


## 分出勝負。是被人打死分出來的（有 killer）而且接了特寫：先放決勝特寫，放完才發 match_ended。
## state 一進來就是 ENDED，特寫期間再有人死、縮圈、時間到都不會再結束一次。
func _finish(
	winning_character: SlimeCharacter, victim: SlimeCharacter = null, killer: SlimeCharacter = null
) -> void:
	state = State.ENDED
	winner = winning_character
	for character in _characters:
		character.controls_locked = true
		character.slash.cancel_aim()
	if killer != null and victim != null and finale != null:
		ended_by_finale = true
		decisive_kill.emit(victim, killer, winner)
		await finale.play(victim, killer, winner)
	match_ended.emit(winner)
