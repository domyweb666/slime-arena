extends SignatureMove
## 鐵牆：舉盾擋下正面的普攻與跳斬，慢慢轉向人、慢慢往前走；最後往前一撞，把面前的人推開。
## 背後打得到，跳斬從背後打中會把盾打掉。WARN 整段都舉著盾，最後 red 秒才亮紅色扇形。

const BASH_TIME := 0.15


func blocks_from(point: Vector3) -> bool:
	if phase != Phase.WARN:
		return false
	var offset := point - _character.global_position
	offset.y = 0.0
	return offset.length() > 0.1 and offset.angle_to(_character.facing) <= deg_to_rad(float(data["angle"]) * 0.5)


func _update_warn(delta: float) -> void:
	var move := Vector3.ZERO
	if area == null:
		move = _face_someone(delta)
		if time_left() <= data["red"]:
			direction = _character.facing
			area = MoveArea.fan(_character.global_position, direction, data["radius"], data["angle"])
	_character.velocity = move * float(data["speed"])
	_character.move_and_slide()
	_character.keep_in_arena()


## 慢慢轉向最近的人（自己操作的人照搖桿），回傳要往哪走。
func _face_someone(delta: float) -> Vector3:
	var wanted := Vector3(_character.move_input.x, 0.0, _character.move_input.y)
	if not _character.is_local_player:
		var nearest := INF
		for other in others():
			var distance := _character.flat_distance_to(other.global_position)
			if distance < nearest:
				nearest = distance
				wanted = other.global_position - _character.global_position
				wanted.y = 0.0
	if wanted.length() < 0.1:
		return Vector3.ZERO
	var turn := _character.facing.signed_angle_to(wanted, Vector3.UP)
	var step := deg_to_rad(float(data["turn_deg"])) * delta
	_character.facing = _character.facing.rotated(Vector3.UP, clampf(turn, -step, step)).normalized()
	return _character.facing if wanted.length() > 1.4 else Vector3.ZERO


func _on_active() -> void:
	_enter(Phase.ACTIVE, BASH_TIME)
	for victim in others():
		if victim.visual_height > _cfg.attack_reach_height or not area.contains(victim.global_position, reach_of(victim)):
			continue
		var away := victim.global_position - _character.global_position
		away.y = 0.0
		_strike(victim, data["damage"], away.normalized() if away.length() > 0.05 else direction, data["push"])


## 有人逼近才舉盾。
func _good_time(enemy: SlimeCharacter) -> bool:
	var toward := _character.global_position - enemy.global_position
	toward.y = 0.0
	return toward.length() < 2.4 or enemy.velocity.dot(toward.normalized()) > 1.5 or enemy.slash.is_casting()
