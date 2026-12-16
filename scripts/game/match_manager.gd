class_name MatchManager
extends Node
## 一場對戰的規則：倒數計時、記擊殺、記命數與出局、判定勝負。
## 每人 lives 條命，死滿就出局；第 no_respawn_from_round 圈開始縮之後，死了也直接出局。
## 兩種贏法：先拿到 kill_target 殺的人直接獲勝；都沒人拿到，就是活到最後的人獲勝。
## 時間到還有好幾個人活著，就比活著的人誰擊殺多；一樣多進加時（加時已經不能復活），
## 先分出唯一領先者、或只剩一個人就結束。

enum State { PLAYING, OVERTIME, ENDED }

signal match_ended(winner: SlimeCharacter)
signal overtime_started
## 有人死了而且規則都算完（擊殺數、出局）之後發出。HUD 用這個跳提示，才拿得到算好的人數。
signal death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, eliminated: bool)
## 到了不再復活的那一圈的那一刻發出。
signal respawn_closed

var state := State.PLAYING
var time_left := 0.0
var winner: SlimeCharacter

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


## 對戰已經過了幾秒。加時賽 time_left 停在 0，這裡就停在整場的秒數。
func elapsed() -> float:
	return _cfg.match_duration - time_left


## 現在死掉還能不能復活（跟命數無關，只看時間到了不再復活的那一圈沒）。
func respawn_open() -> bool:
	return elapsed() < _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]


## 這個人（剛死的話，用他現在的死亡次數算）還能不能復活。
func can_respawn(character: SlimeCharacter) -> bool:
	return character.deaths < _cfg.lives and respawn_open()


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

	if killer != null and killer.kills >= _cfg.kill_target:
		_finish(killer)
		return
	var alive := survivors()
	if alive.size() <= 1:
		# 只剩一個人就是他贏；同一刻全部出局（例如最後兩個一起被圈扣死）就是最後出局、排第一的那個。
		_finish(alive[0] if alive.size() == 1 else get_ranking()[0])
	elif state == State.OVERTIME:
		var leader := _unique_leader()
		if leader != null:
			_finish(leader)


func _on_time_up() -> void:
	var leader := _unique_leader()
	if leader != null:
		_finish(leader)
		return
	state = State.OVERTIME
	overtime_started.emit()


## 還沒出局的人裡，擊殺數唯一最高的人；有人同分就回傳 null。
func _unique_leader() -> SlimeCharacter:
	var alive := survivors()
	alive.sort_custom(_ranks_higher)
	if alive.size() > 1 and alive[0].kills == alive[1].kills:
		return null
	return alive[0]


func _finish(winning_character: SlimeCharacter) -> void:
	state = State.ENDED
	winner = winning_character
	for character in _characters:
		character.controls_locked = true
		character.slash.cancel_aim()
	match_ended.emit(winner)
