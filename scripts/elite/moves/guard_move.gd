extends SignatureMove
## 鐵牆：舉盾慢慢轉向人、慢慢往前走。從正面砸他的跳斬會被盾彈飛，還會站不穩一下；兩側和背後砸得到，
## 所以要跳過他頭上、落在他背後。最後往前一撞，把面前的人推開。WARN 整段都舉著盾，最後 red 秒才亮紅色扇形。
## 舉滿 hold_min 秒後，有人貼到正前方就提早撞（紅色扇形一樣亮滿 red 秒）；沒人來就舉到 warn 秒。

const BASH_TIME := 0.15
## 離我不到這麼遠、偏正前方不到幾度，就是貼到面前。
const CLOSE_DISTANCE := 2.4
const CLOSE_ANGLE := 50.0
## 落點離他這麼近就算砸在他頭上：看是從哪邊跳過來的。
const OVERHEAD := 0.6

## 離上次彈開人過了幾秒（盾面閃一下用）。
var since_block := INF


func _ready() -> void:
	super()
	GameEvents.shield_blocked.connect(_on_shield_blocked)


func tick(delta: float) -> void:
	super(delta)
	since_block += delta


func blocks_from(point: Vector3, attacker: SlimeCharacter = null) -> bool:
	if phase != Phase.WARN:
		return false
	var from := point
	if attacker != null and _character.flat_distance_to(point) < OVERHEAD:
		from = attacker.slash.came_from()
	var offset := from - _character.global_position
	offset.y = 0.0
	return offset.length() > 0.1 and offset.angle_to(_character.facing) <= deg_to_rad(float(data["angle"]) * 0.5)


func _update_warn(delta: float) -> void:
	var move := Vector3.ZERO
	if area == null:
		move = _face_someone(delta)
		if phase_time >= data["hold_min"] and time_left() > data["red"] and _someone_in_front():
			phase_length = phase_time + float(data["red"])
		# 早一幀亮：等剩不到 red 秒才亮的話，亮的時間會短一幀。
		if time_left() - delta <= data["red"]:
			direction = _character.facing
			area = MoveArea.fan(_character.global_position, direction, data["radius"], data["angle"])
	_character.velocity = move * float(data["speed"])
	_character.move_and_slide()
	_character.keep_in_arena()


## 跳斬砸在盾上：他被彈飛（DamageSystem），落地再站不穩一下，趁機反打。
func _on_shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter) -> void:
	if defender != _character or phase != Phase.WARN or attacker.state != SlimeCharacter.State.RECOVERY:
		return
	since_block = 0.0
	attacker.add_knockback_stun(data["stagger"])
	GameEvents.skill_blocked.emit(_character, attacker)


func _someone_in_front() -> bool:
	return others().any(func(other: SlimeCharacter) -> bool:
		var offset := other.global_position - _character.global_position
		offset.y = 0.0
		return other.is_grounded() and offset.length() < CLOSE_DISTANCE + other.extra_radius() and offset.angle_to(_character.facing) < deg_to_rad(CLOSE_ANGLE)
	)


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
		if victim.visual_height > _cfg.low_hit_height or not area.contains(victim.global_position, reach_of(victim)):
			continue
		var away := victim.global_position - _character.global_position
		away.y = 0.0
		_strike(victim, data["damage"], away.normalized() if away.length() > 0.05 else direction, data["push"])


## 有人逼近才舉盾。
func _good_time(enemy: SlimeCharacter) -> bool:
	var toward := _character.global_position - enemy.global_position
	toward.y = 0.0
	return toward.length() < 2.4 or enemy.velocity.dot(toward.normalized()) > 1.5 or enemy.slash.is_casting()
