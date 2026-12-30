extends EnemyKind
## 盾兵：正面 140 度砸不動，會彈開；轉身很慢，跳到他背後砸。他自己跳斬時盾放下，落地要喘一下才舉回來。
## 被飛過來的人撞到照樣受傷（SlimeCharacter.guards_from 不看這裡）。

const GUARD_ANGLE := 140.0
const TURN_DEG := 100.0
## 自己跳斬落地後幾秒才舉回盾：這段時間正面也砸得到。
const TIRED_TIME := 0.8
## 落點離他這麼近就算砸在頭上：看是從哪邊跳過來的。
const OVERHEAD := 0.6
## 擋下的那一刻：盾離身體多遠、火花幾顆、身體往後仰。
const SHIELD_REACH := 0.75
const SPARKS := 14

var _facing := Vector3.BACK
var _target: SlimeCharacter


func begin() -> void:
	_facing = character.facing
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	GameEvents.slash_started.connect(_on_slash_started)


func think(ai: AIController, _delta: float) -> bool:
	_target = ai.current_target()
	return false


func turn_speed_deg() -> float:
	return TURN_DEG


## 舉著盾：站著、走路、瞄準的時候。跳起來到喘完、被打飛、暈著都沒有盾。
func is_guarding() -> bool:
	return character.state == SlimeCharacter.State.FREE


func blocks_from(point: Vector3, attacker: SlimeCharacter) -> bool:
	if not is_guarding():
		return false
	var from := point
	if attacker != null and character.flat_distance_to(point) < OVERHEAD:
		from = attacker.slash.came_from()
	var offset := from - character.global_position
	offset.y = 0.0
	return offset.length() > 0.1 and offset.angle_to(character.facing) <= deg_to_rad(GUARD_ANGLE * 0.5)


## 盾永遠對著他盯的人，不跟著腳走的方向轉（角色那邊剛照走的方向轉過，這裡蓋掉）。
func _process(delta: float) -> void:
	if not is_guarding():
		_facing = character.facing
		return
	if character.hit_stop.time_left > 0.0:
		return
	var watched := _watched()
	if watched != null:
		var toward := watched.global_position - character.global_position
		toward.y = 0.0
		if toward.length() > 0.05:
			var step := deg_to_rad(TURN_DEG) * delta
			_facing = _facing.rotated(Vector3.UP, clampf(_facing.signed_angle_to(toward, Vector3.UP), -step, step)).normalized()
	character.facing = _facing


## 電腦盯著的人；還沒有就看最近的對手。
func _watched() -> SlimeCharacter:
	if _target != null and _target.is_alive():
		return _target
	var best: SlimeCharacter = null
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if character.is_foe(other) and other.is_alive() and (best == null or character.flat_distance_to(other.global_position) < character.flat_distance_to(best.global_position)):
			best = other
	return best


func _on_slash_started(who: SlimeCharacter, _at: Vector3) -> void:
	if who == character:
		character.slash._recovery_time = TIRED_TIME


## 擋下來：兩個人都頓一下（skill_blocked），盾面往外噴火花，人往後仰。
func _on_shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter) -> void:
	if defender != character or not is_guarding():
		return
	GameEvents.skill_blocked.emit(character, attacker)
	character.visual.hit_wobble(-character.facing, false)
	var at := character.global_position + character.facing * SHIELD_REACH + Vector3.UP * character.chest_height()
	for color: Color in [FlatPalette.AMBER_LIGHT, FlatPalette.CREAM]:
		var sparks := ParticleBurst.Spec.new()
		sparks.color = color
		sparks.amount = SPARKS
		sparks.lifetime = 0.4
		sparks.speed_min = 5.0
		sparks.speed_max = 10.0
		sparks.direction = (character.facing + Vector3.UP * 0.6).normalized()
		sparks.spread = 55.0
		sparks.size = 0.14
		ParticleBurst.spawn(character.get_parent() as Node3D, at, sparks)
	# ImpactFeedback 那邊同一幀也會播同一聲，Sfx 只會出一聲。
	Sfx.play(&"shield_block", 0.0 if attacker.is_local_player else -8.0)
