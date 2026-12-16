class_name SlimeCharacter
extends CharacterBody3D
## 史萊姆角色本體：狀態、地面移動、受擊、死亡、復活。
## 玩家與 AI 用同一份，差別只在底下掛哪個控制器（PlayerController / AIController）。
## 角色真正的位置只在 XZ 平面；跳起來的高度是 visual_height，只給畫面用。

enum State { FREE, WINDUP, AIRBORNE, RECOVERY, KNOCKBACK, STUNNED, DEAD }

const GROUP := &"slimes"
const WALL_LAYER := 1
const SLIME_LAYER := 2
## 面向跟著速度轉的最低速度。
const TURN_MIN_SPEED := 0.5
## 落點離自己超過這個距離才轉向落點。
const AIM_FACE_MIN_DISTANCE := 0.3

@export var display_name := "史萊姆"
@export var body_color := Color(0.35, 0.85, 0.45)
@export var is_local_player := false

var state := State.FREE
## 控制器每幀寫入：x = 世界 X（右正），y = 世界 Z（往畫面下方為正），長度 0～1。
var move_input := Vector2.ZERO
var facing := Vector3.BACK
var visual_height := 0.0
var kills := 0
## 對戰結束後鎖住操作。
var controls_locked := false

var health: HealthComponent
var slash: JumpSlash
var knockback: Knockback
var hit_stop: HitStop
var visual: SlimeVisual

var _cfg: GameConfig
var _stun_left := 0.0
var _death_direction := Vector3.ZERO
var _death_shown := true


func _ready() -> void:
	_cfg = Cfg.data
	add_to_group(GROUP)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = SLIME_LAYER
	collision_mask = WALL_LAYER

	var shape := SphereShape3D.new()
	shape.radius = _cfg.body_radius
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = _cfg.body_radius
	add_child(collider)

	health = HealthComponent.new()
	health.name = "Health"
	health.setup(_cfg.max_hp)
	add_child(health)

	hit_stop = HitStop.new()
	hit_stop.name = "HitStop"
	add_child(hit_stop)

	knockback = Knockback.new()
	knockback.name = "Knockback"
	add_child(knockback)

	slash = JumpSlash.new()
	slash.name = "JumpSlash"
	add_child(slash)

	visual = SlimeVisual.new()
	visual.name = "Visual"
	add_child(visual)


func _process(delta: float) -> void:
	# Hit Stop 用真實時間算，而且只凍住這一隻，不動到整個世界的時間。
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if hit_stop.tick(real_delta):
		visual.update_frozen()
		return

	slash.tick_cooldown(delta)
	match state:
		State.FREE:
			_update_free(delta)
		State.WINDUP, State.AIRBORNE, State.RECOVERY:
			slash.update_cast(delta)
		State.KNOCKBACK:
			if knockback.update(delta):
				_end_knockback()
		State.STUNNED:
			_update_stunned(delta)
		State.DEAD:
			_update_dead()
	visual.update_visual(delta)


func is_alive() -> bool:
	return state != State.DEAD


## 現在可以自由移動、可以開始瞄準。
func can_act() -> bool:
	return state == State.FREE and not controls_locked


func can_slash() -> bool:
	return can_act() and slash.is_ready()


func is_grounded() -> bool:
	return state in [State.FREE, State.WINDUP, State.RECOVERY, State.STUNNED]


func flat_distance_to(point: Vector3) -> float:
	var offset := point - global_position
	offset.y = 0.0
	return offset.length()


## 被跳斬打中。push_direction 是從攻擊落點往外的方向。回傳這一下是否致命。
func receive_hit(attacker: SlimeCharacter, damage: int, push_direction: Vector3) -> bool:
	if not is_alive():
		return false
	slash.interrupt()
	var lethal := health.take_damage(damage)
	visual.flash()
	GameEvents.character_hit.emit(self, attacker, damage, lethal)
	if lethal:
		_enter_dead(attacker, push_direction)
	else:
		state = State.KNOCKBACK
		knockback.start(push_direction, visual_height)
	return lethal


## 眩暈：不能移動、不能放技能。普通跳斬只在擊飛落地後短暫觸發，之後留給技能書用。
func apply_stun(duration: float) -> void:
	if not is_alive() or duration <= 0.0:
		return
	slash.interrupt()
	state = State.STUNNED
	_stun_left = maxf(_stun_left, duration)


func respawn(spawn_position: Vector3) -> void:
	global_position = Vector3(spawn_position.x, 0.0, spawn_position.z)
	velocity = Vector3.ZERO
	visual_height = 0.0
	move_input = Vector2.ZERO
	_stun_left = 0.0
	health.reset()
	slash.reset()
	state = State.FREE
	visual.play_respawn()
	GameEvents.character_respawned.emit(self)


func keep_in_arena() -> void:
	var limit := _cfg.arena_half_size - _cfg.body_radius
	global_position = Vector3(
		clampf(global_position.x, -limit, limit),
		0.0,
		clampf(global_position.z, -limit, limit),
	)


func _update_free(delta: float) -> void:
	var input := Vector2.ZERO
	if not controls_locked:
		input = move_input.limit_length(1.0)
	var desired := Vector3(input.x, 0.0, input.y) * _cfg.move_speed
	velocity = velocity.move_toward(desired, _cfg.move_accel * delta)
	move_and_slide()
	keep_in_arena()
	_separate_from_others()
	_update_facing()


## 瞄準時面向落點，否則面向移動方向。
func _update_facing() -> void:
	if slash.is_aiming:
		var aim_offset := slash.aim_target - global_position
		aim_offset.y = 0.0
		if aim_offset.length() > AIM_FACE_MIN_DISTANCE:
			facing = aim_offset.normalized()
			return
	if velocity.length() > TURN_MIN_SPEED:
		facing = velocity.normalized()


func _update_stunned(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, _cfg.move_accel * delta)
	move_and_slide()
	keep_in_arena()
	_stun_left -= delta
	if _stun_left <= 0.0:
		_stun_left = 0.0
		state = State.FREE


func _update_dead() -> void:
	if _death_shown:
		return
	# 走到這裡代表擊殺停頓已經結束：身體爆開。
	_death_shown = true
	visual_height = 0.0
	visual.play_death()
	GameEvents.death_burst.emit(self, _death_direction)


func _end_knockback() -> void:
	velocity = Vector3.ZERO
	visual_height = 0.0
	visual.on_land(0.6)
	state = State.STUNNED
	_stun_left = _cfg.hit_stun_time


func _enter_dead(killer: SlimeCharacter, push_direction: Vector3) -> void:
	state = State.DEAD
	velocity = Vector3.ZERO
	_death_direction = push_direction
	_death_shown = false
	GameEvents.character_died.emit(self, killer)


## 站在地上的史萊姆互相推開，不會疊在一起。
func _separate_from_others() -> void:
	var min_distance := _cfg.body_radius * 2.0
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as SlimeCharacter
		if other == self or not other.is_grounded():
			continue
		var offset := global_position - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance >= min_distance:
			continue
		var push_direction := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		if distance > 0.001:
			push_direction = offset / distance
		global_position += push_direction * (min_distance - distance) * 0.5
	keep_in_arena()
