class_name RespawnManager
extends Node
## 死亡後等一段時間，在安全區內隨機挑一個離其他人夠遠的位置復活。
## 已經預告了下一圈就挑在下一圈（白線）裡：圈外會扣血、圈不認無敵，剛復活的人才不會被縮進來的圈邊掃到。
## 開場的出生點不歸這裡管（GameManager 直接用 Arena.get_spawn_points()）。

## 每次復活隨機試幾個候選位置。
const SAMPLE_COUNT := 24
## 復活點離牆與安全區邊緣至少幾公尺。
const EDGE_MARGIN := 1.5

var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
## 角色 → 還要等幾秒。
var _waiting: Dictionary = {}


func setup(match_manager: MatchManager, safe_zone: SafeZone) -> void:
	_match = match_manager
	_zone = safe_zone


func _ready() -> void:
	assert(_match != null and _zone != null, "RespawnManager 要先呼叫 setup()")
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
	# 命用完了，或已經到了不再復活的那一圈：出局，不排復活。
	if not _match.can_respawn(victim):
		return
	_waiting[victim] = _cfg.respawn_delay


## 在「安全區 ∩ 場地」裡隨機試幾個位置：離最近的活人夠遠就直接用，
## 都不夠遠就用其中離最近的活人最遠的那個。
func _pick_spawn_point(character: SlimeCharacter) -> Vector3:
	var best_point := _zone.random_point_safe(EDGE_MARGIN)
	var best_distance := _nearest_living_distance(character, best_point)
	for i in SAMPLE_COUNT - 1:
		if best_distance >= _cfg.respawn_safe_distance:
			break
		var point := _zone.random_point_safe(EDGE_MARGIN)
		var nearest := _nearest_living_distance(character, point)
		if nearest > best_distance:
			best_distance = nearest
			best_point = point
	return best_point


## point 離最近的其他活人多遠（場上沒有別的活人就是無限遠）。
func _nearest_living_distance(character: SlimeCharacter, point: Vector3) -> float:
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == character or not other.is_alive():
			continue
		nearest = minf(nearest, other.flat_distance_to(point))
	return nearest
