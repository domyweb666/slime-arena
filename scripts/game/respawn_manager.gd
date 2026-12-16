class_name RespawnManager
extends Node
## 死亡後等一段時間，挑一個離其他人最遠的出生點復活。
## 第一版用固定出生點（規格 10.2 允許），之後要改成隨機安全位置只改 _pick_spawn_point()。

var _cfg: GameConfig
var _match: MatchManager
var _spawn_points: Array[Vector3] = []
## 角色 → 還要等幾秒。
var _waiting: Dictionary = {}


func setup(match_manager: MatchManager, spawn_points: Array[Vector3]) -> void:
	_match = match_manager
	_spawn_points = spawn_points


func _ready() -> void:
	assert(_match != null and not _spawn_points.is_empty(), "RespawnManager 要先呼叫 setup()")
	_cfg = Cfg.data
	GameEvents.character_died.connect(_on_character_died)


func _process(delta: float) -> void:
	if not _match.is_running():
		return
	for character: SlimeCharacter in _waiting.keys():
		_waiting[character] -= delta
		if _waiting[character] <= 0.0:
			_waiting.erase(character)
			character.respawn(_pick_spawn_point(character))


## 這個角色還要等幾秒才復活（沒在等就回傳 0）。
func time_until_respawn(character: SlimeCharacter) -> float:
	return maxf(_waiting.get(character, 0.0), 0.0)


func _on_character_died(victim: SlimeCharacter, _killer: SlimeCharacter) -> void:
	_waiting[victim] = _cfg.respawn_delay


## 挑「離最近的活人最遠」的那個出生點。
func _pick_spawn_point(character: SlimeCharacter) -> Vector3:
	var best_point := _spawn_points[0]
	var best_distance := -1.0
	for point in _spawn_points:
		var nearest := INF
		for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
			var other := node as SlimeCharacter
			if other == character or not other.is_alive():
				continue
			nearest = minf(nearest, other.flat_distance_to(point))
		if nearest > best_distance:
			best_distance = nearest
			best_point = point
	return best_point
