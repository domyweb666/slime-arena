extends EnemyKind
## 瘦猴：跳得比較快、圈小、不太痛，跳完一下馬上再跳一下；兩下都跳完才繞圈等。很輕，一砸飛很遠。

const SPEED := 1.2
const RANGE := 5.0
const RADIUS := 1.2
const DAMAGE := 32
const CHARGES := 2
const CHARGE_TIME := 1.6
const PACE := 0.92
const KNOCK_TAKEN := 1.5
## 跳完兩下至少繞圈等幾秒：打中人會還一次，不另外等的話會一直跳個不停。
const REST_TIME := 1.3

## 剛跳完第一下，等著接第二下。
var _next_leap := false
## 現在這一跳就是第二下。
var _is_second := false
var _rest_left := 0.0


func begin() -> void:
	var stats := character.stats
	stats.move_speed *= SPEED
	stats.slash_range = RANGE
	stats.slash_radius = RADIUS
	stats.slash_damage = DAMAGE
	stats.slash_charges = CHARGES
	stats.slash_charge_time = CHARGE_TIME
	GameEvents.slash_landed.connect(_on_slash_landed)


func _process(delta: float) -> void:
	_rest_left = maxf(_rest_left - delta, 0.0)
	# 被打飛、打暈、打倒：這一組就算跳完了。
	if character.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED, SlimeCharacter.State.DEAD] and (_next_leap or _is_second):
		_end_pair()


func think(ai: AIController, _delta: float) -> bool:
	if not _next_leap:
		return false
	_next_leap = false
	var at := _second_target(ai)
	# 先當作是第二下再跳：跳不出去（落點是洞、突然死亡剛解鎖）這一組就算跳完了。
	_is_second = true
	if at != null and character.can_slash() and not SuddenDeath.is_opening(get_tree()) and ai.leap_at(at):
		return true
	_end_pair()
	return false


## 兩次都存滿、也等夠了，才開始下一組。
func ready_to_attack() -> bool:
	return _rest_left <= 0.0 and character.slash.charges() >= character.stats.slash_charges


func cast_pace() -> float:
	return PACE


func knock_taken() -> float:
	return KNOCK_TAKEN


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, _victims: Array, _kills: int) -> void:
	if attacker != character:
		return
	if _is_second:
		_end_pair()
	else:
		_next_leap = true


func _end_pair() -> void:
	_next_leap = false
	_is_second = false
	_rest_left = REST_TIME


## 第二下跳誰：原本盯的人還跳得到就是他，不然挑最近的對手；沒人可打是 null。
func _second_target(ai: AIController) -> SlimeCharacter:
	var same := ai.current_target()
	if same != null and same.is_alive() and not same.is_invulnerable() and character.flat_distance_to(same.global_position) <= RANGE + RADIUS:
		return same
	var nearest: SlimeCharacter = null
	var best := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not character.is_foe(other) or not other.is_alive() or other.is_invulnerable():
			continue
		var distance := character.flat_distance_to(other.global_position)
		if distance < best:
			best = distance
			nearest = other
	return nearest
