class_name MatchManager
extends Node
## 一場對戰的規則：倒數計時、記擊殺、判定勝負。
## 勝利條件：先到 kill_target 殺；時間到則最高擊殺者勝；平手進加時，先分出唯一領先者就結束。

enum State { PLAYING, OVERTIME, ENDED }

signal match_ended(winner: SlimeCharacter)
signal overtime_started

var state := State.PLAYING
var time_left := 0.0
var winner: SlimeCharacter

var _cfg: GameConfig
var _characters: Array[SlimeCharacter] = []


func setup(characters: Array[SlimeCharacter]) -> void:
	_characters = characters


func _ready() -> void:
	assert(not _characters.is_empty(), "MatchManager 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	time_left = _cfg.match_duration
	GameEvents.character_died.connect(_on_character_died)


func _process(delta: float) -> void:
	if state != State.PLAYING:
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_on_time_up()


func is_running() -> bool:
	return state != State.ENDED


## 依擊殺數由高到低排序（同分維持原本順序）。
func get_ranking() -> Array[SlimeCharacter]:
	var ranking: Array[SlimeCharacter] = []
	ranking.assign(_characters)
	ranking.sort_custom(_ranks_higher)
	return ranking


func _ranks_higher(left: SlimeCharacter, right: SlimeCharacter) -> bool:
	if left.kills != right.kills:
		return left.kills > right.kills
	return _characters.find(left) < _characters.find(right)


func _on_character_died(_victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if state == State.ENDED or killer == null:
		return
	killer.kills += 1
	if state == State.PLAYING and killer.kills >= _cfg.kill_target:
		_finish(killer)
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


## 擊殺數唯一最高的人；有人同分就回傳 null。
func _unique_leader() -> SlimeCharacter:
	var ranking := get_ranking()
	if ranking.size() > 1 and ranking[0].kills == ranking[1].kills:
		return null
	return ranking[0]


func _finish(winning_character: SlimeCharacter) -> void:
	state = State.ENDED
	winner = winning_character
	for character in _characters:
		character.controls_locked = true
		character.slash.cancel_aim()
	match_ended.emit(winner)
