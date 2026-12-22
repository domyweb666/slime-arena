class_name MatchManager
extends Node
## 一場對戰的規則：倒數計時、記擊殺、記命數與出局、判定勝負。
## 每人 lives 條命，死滿就出局；第 no_respawn_from_round 圈開始縮之後，死了也直接出局。
## 搶果凍玩法（GameConfig.jelly_mode）另外算：沒有命數、不會出局；戴王冠撐滿時間的人贏（JellySystem 呼叫
## win_by_crown），時間到就是果凍最多的人贏，沒有突然死亡。
## 兩種贏法：先拿到 kill_target 殺的人直接獲勝；都沒人拿到，就是活到最後的人獲勝。
## 時間到還有好幾個人活著，就比活著的人誰擊殺多；最多的有好幾個人同分，這幾個人進「突然死亡」，
## 其他活著的人出局。突然死亡（SuddenDeath 管預告、血變 1、掉炸彈）裡先打死人的人獲勝；
## 被炸死、被圈扣死不算擊殺，只是出局，打到只剩一個人就是他贏。

enum State { PLAYING, SUDDEN_DEATH, ENDED }

signal match_ended(winner: SlimeCharacter)
## 時間到、同分的人進突然死亡的那一刻發出（其他活著的人這時已經出局）。fighters 是留下來的人。
signal sudden_death_started(fighters: Array[SlimeCharacter])
## 有人死了而且規則都算完（擊殺數、出局）之後發出。HUD 用這個跳提示，才拿得到算好的人數。
signal death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, eliminated: bool)
## 到了不再復活的那一圈的那一刻發出。
signal respawn_closed
## 決勝那一殺（拿到目標殺數、打到只剩一人、突然死亡裡先打死人）：勝負已定（state 已是 ENDED），
## 特寫開始播的那一刻發出；特寫播完才發 match_ended。沒接特寫（模擬模式）就不發，直接 match_ended。
signal decisive_kill(victim: SlimeCharacter, killer: SlimeCharacter, winner: SlimeCharacter)

var state := State.PLAYING
var time_left := 0.0
var winner: SlimeCharacter
## 決勝一擊特寫（GameManager 接上；模擬模式不接）。
var finale: DecisiveFinale
## 這場是不是以決勝特寫收尾（HUD 用來決定結算要不要再等一下）。
var ended_by_finale := false

var _cfg: GameConfig
var _characters: Array[SlimeCharacter] = []
## 出局的人，照出局先後排。
var _eliminated: Array[SlimeCharacter] = []
var _respawn_was_open := true


func setup(characters: Array[SlimeCharacter]) -> void:
	_characters = characters


func _ready() -> void:
	assert(not _characters.is_empty(), "MatchManager 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.lives >= 1, "lives 至少要 1")
	assert(_cfg.kill_target >= 1, "kill_target 至少要 1")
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
	if _cfg.jelly_mode:
		return true
	return elapsed() < _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]


## 這個人（剛死的話，用他現在的死亡次數算）還能不能復活。突然死亡裡死了一律出局。
func can_respawn(character: SlimeCharacter) -> bool:
	if _cfg.jelly_mode:
		return is_running()
	return character.deaths < _cfg.lives and respawn_open() and state != State.SUDDEN_DEATH


## 現在是不是突然死亡（不出技能書、問號箱的那段）。
func is_sudden_death() -> bool:
	return state == State.SUDDEN_DEATH


## 還剩幾條命（含現在這條）。
func lives_left(character: SlimeCharacter) -> int:
	return maxi(_cfg.lives - character.deaths, 0)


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


func _ranks_higher(left: SlimeCharacter, right: SlimeCharacter) -> bool:
	if left.score() != right.score():
		return left.score() > right.score()
	if left.kills != right.kills:
		return left.kills > right.kills
	return _characters.find(left) < _characters.find(right)


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if state == State.ENDED:
		return
	if killer != null:
		killer.kills += 1
	var eliminated := not can_respawn(victim)
	if eliminated:
		_eliminated.append(victim)
	death_resolved.emit(victim, killer, eliminated)

	if _cfg.jelly_mode:
		return
	if killer != null and killer.kills >= _cfg.kill_target:
		_finish(killer, victim, killer)
		return
	# 突然死亡裡先打死人的人直接贏（同分的人裡他多了這一殺，排名也是第一）。
	if state == State.SUDDEN_DEATH and killer != null and not is_eliminated(killer):
		_finish(killer, victim, killer)
		return
	var alive := survivors()
	if alive.size() <= 1:
		# 只剩一個人就是他贏；同一刻全部出局（例如最後兩個一起被圈扣死）就是最後出局、排第一的那個。
		_finish(alive[0] if alive.size() == 1 else get_ranking()[0], victim, killer)


## 搶果凍：戴著王冠撐滿時間，直接獲勝。
func win_by_crown(character: SlimeCharacter) -> void:
	assert(_cfg.jelly_mode, "只有搶果凍玩法可以靠王冠獲勝")
	if state == State.PLAYING:
		_finish(character)


func _on_time_up() -> void:
	if _cfg.jelly_mode:
		# 同分就看擊殺，再同就照原本的順序。
		_finish(get_ranking()[0])
		return
	var leader := _unique_leader()
	if leader != null:
		_finish(leader)
		return
	_start_sudden_death()


## 時間到、擊殺最多的有好幾個人同分：這幾個人留下來進突然死亡，其他活著的人出局（身體爆開退場，
## 不算死亡次數、不算誰的擊殺）。出局的人排在突然死亡的人後面，他們之間照擊殺數排。
func _start_sudden_death() -> void:
	state = State.SUDDEN_DEATH
	var alive := survivors()
	alive.sort_custom(_ranks_higher)
	var top_kills := alive[0].kills
	var fighters: Array[SlimeCharacter] = []
	for character in alive:
		if character.kills == top_kills:
			fighters.append(character)
	# _eliminated 越後面排名越前面：從擊殺最少的開始放。
	for i in range(alive.size() - 1, -1, -1):
		var character := alive[i]
		if fighters.has(character):
			continue
		_eliminated.append(character)
		character.retire()
	sudden_death_started.emit(fighters)


## 還沒出局的人裡，擊殺數唯一最高的人；有人同分就回傳 null。
func _unique_leader() -> SlimeCharacter:
	var alive := survivors()
	alive.sort_custom(_ranks_higher)
	if alive.size() > 1 and alive[0].kills == alive[1].kills:
		return null
	return alive[0]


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
