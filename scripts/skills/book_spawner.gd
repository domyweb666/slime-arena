class_name BookSpawner
extends Node
## 技能書出書機：對戰進行中定時在安全區內隨機放一本書，場上同時不超過上限。
## 間隔與上限在 GameConfig 的「技能書」。撿取模式是「只有道具」時完全不出。

const PICKUP_SCENE := preload("res://scenes/skills/BookPickup.tscn")
## 書離牆與安全區邊緣至少幾公尺。
const EDGE_MARGIN := 1.5
## 書離任何史萊姆至少幾公尺（不會直接出在人腳下）。
const MIN_SLIME_DISTANCE := 2.5
## 找位置最多試幾次。
const PLACE_TRIES := 24

var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
var _spawn_left := 0.0


func setup(match_manager: MatchManager, safe_zone: SafeZone) -> void:
	_match = match_manager
	_zone = safe_zone


func _ready() -> void:
	assert(_match != null and _zone != null, "BookSpawner 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	_spawn_left = _cfg.book_first_spawn_delay


func _process(delta: float) -> void:
	# 突然死亡期間不出書。
	if not _cfg.books_enabled() or not _match.is_running() or _match.is_sudden_death():
		return
	_spawn_left -= delta
	if _spawn_left > 0.0:
		return
	_spawn_left = _cfg.book_spawn_interval
	# 場上已經滿了：這一輪不出，等下一輪。
	if get_tree().get_nodes_in_group(BookPickup.GROUP).size() >= _cfg.book_max_on_field:
		return
	var type: SkillBook.Type = _spawnable_types().pick_random()
	spawn_at(type, _pick_point())


## 這一場會出的書。實驗規則（連斬、存兩格）開著時，二段與連鎖兩本先不出（效果跟實驗規則重疊）。
func _spawnable_types() -> Array[SkillBook.Type]:
	var types := SkillBook.all_types()
	if _cfg.slash_experiment_on():
		types.erase(SkillBook.Type.DOUBLE)
		types.erase(SkillBook.Type.CHAIN)
	return types


## 在指定位置放一本指定的書，回傳那本書。
func spawn_at(type: SkillBook.Type, point: Vector3) -> BookPickup:
	var pickup := PICKUP_SCENE.instantiate() as BookPickup
	pickup.setup(type, point)
	get_parent().add_child(pickup)
	return pickup


## 安全區 ∩ 場地內隨機找一點，離所有活著的史萊姆夠遠就用；
## 都不夠遠（圈很小、人很擠）就用其中離人最遠的那個。
func _pick_point() -> Vector3:
	var best_point := _zone.random_point_inside(EDGE_MARGIN)
	var best_distance := _nearest_slime_distance(best_point)
	for i in PLACE_TRIES - 1:
		if best_distance >= MIN_SLIME_DISTANCE:
			break
		var point := _zone.random_point_inside(EDGE_MARGIN)
		var nearest := _nearest_slime_distance(point)
		if nearest > best_distance:
			best_distance = nearest
			best_point = point
	return best_point


func _nearest_slime_distance(point: Vector3) -> float:
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive():
			continue
		nearest = minf(nearest, character.flat_distance_to(point))
	return nearest
