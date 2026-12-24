class_name LaneMove
extends SignatureMove
## 直線招式的共同部分：長條紅區對準人、最後半秒鎖住、碰到牆就只到牆邊；東西從自己往前飛，掃過去的人挨打。
## 跳得夠高的人從上面過去。

## 往前飛到哪了（公尺）。
var front := 0.0


func _begin() -> void:
	front = 0.0
	_aim()


func _update_warn(_delta: float) -> void:
	_aim()


func _aim() -> void:
	_track_target()
	var from := _character.global_position
	area = MoveArea.lane(from, direction, minf(data["length"], _distance_to_wall(from)), data["width"])


func _on_active() -> void:
	_enter(Phase.ACTIVE, area.length / float(data["speed"]))


func _update_active(delta: float) -> void:
	var from := front
	front = minf(front + float(data["speed"]) * delta, area.length)
	var hits := others().filter(func(other: SlimeCharacter) -> bool: return _swept(other, from))
	hits.sort_custom(func(a: SlimeCharacter, b: SlimeCharacter) -> bool: return _along(a) < _along(b))
	for victim: SlimeCharacter in hits:
		_touched.append(victim)
		if _hit(victim):
			return


## 打到一個人。回傳 true 就到他為止，不再往前。
func _hit(_victim: SlimeCharacter) -> bool:
	return false


func _swept(other: SlimeCharacter, from: float) -> bool:
	if other in _touched or other.visual_height > _cfg.attack_reach_height or not area.contains(other.global_position, reach_of(other)):
		return false
	var along := _along(other)
	return along >= from - reach_of(other) - _cfg.body_radius and along <= front + reach_of(other)


func _along(other: SlimeCharacter) -> float:
	return (other.global_position - area.origin).dot(area.direction)


func _good_time(enemy: SlimeCharacter) -> bool:
	return enemy.is_grounded() and _sideways_speed(enemy) < 3.0


## 從 from 往 direction 走，幾公尺會碰到牆（身體貼到牆）。
func _distance_to_wall(from: Vector3) -> float:
	var at := Vector2(from.x, from.z)
	var toward := Vector2(direction.x, direction.z)
	var reach := ArenaBounds.reach(_character.solid_radius())
	var ahead := at.dot(toward)
	return maxf(-ahead + sqrt(maxf(ahead * ahead - at.length_squared() + reach * reach, 0.0)), 0.0)
