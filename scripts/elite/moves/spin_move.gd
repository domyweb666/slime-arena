extends SignatureMove
## 陀螺：舉劍一直轉，碰到的人每隔一下挨一次，會慢慢往人那邊移。轉完自己頭暈。

var _next_hit := 0.0


func is_armored() -> bool:
	return is_threatening()


func _begin() -> void:
	area = MoveArea.circle(_character.global_position, data["radius"])


func _on_active() -> void:
	_next_hit = 0.0
	_enter(Phase.ACTIVE, data["time"])


func _update_active(_delta: float) -> void:
	_character.velocity = _wanted_move() * float(data["speed"])
	_character.move_and_slide()
	_character.keep_in_arena()
	area.origin = _character.global_position
	if phase_time < _next_hit:
		return
	_next_hit += data["every"]
	for victim in others():
		if victim.visual_height > _cfg.attack_reach_height or not area.contains(victim.global_position, reach_of(victim)):
			continue
		var away := victim.global_position - _character.global_position
		away.y = 0.0
		_strike(victim, data["damage"], away.normalized())
		if phase != Phase.ACTIVE:
			return


func _next_phase() -> void:
	if phase == Phase.ACTIVE:
		rest(data["rest"], true)
		return
	super()


## 自己操作的人照搖桿走，電腦往最近的人靠。
func _wanted_move() -> Vector3:
	if _character.is_local_player:
		return Vector3(_character.move_input.x, 0.0, _character.move_input.y).limit_length(1.0)
	var nearest: SlimeCharacter = null
	for other in others():
		if nearest == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(nearest.global_position):
			nearest = other
	if nearest == null:
		return Vector3.ZERO
	var there := nearest.global_position
	if keep_safe.is_valid():
		there = keep_safe.call(there)
	var offset := there - _character.global_position
	offset.y = 0.0
	return offset.limit_length(1.0)
