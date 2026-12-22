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
## 身上幾顆果凍（搶果凍玩法的分數與體型，JellySystem 加減）。
var jelly := 0
## 死過幾次（用掉幾條命）。
var deaths := 0
## 對戰結束後鎖住操作。
var controls_locked := false
## 復活後的無敵還剩幾秒。這段時間打不到他，他也放不出跳斬（圈外照樣會死，圈不認無敵）。
var invuln_left := 0.0
## 這條命是不是死在安全區外（HUD 與特效用來分辨死因）。復活時清掉。
var zone_death := false
## 這條命是不是掉進地洞死的（HUD 與特效用來分辨死因）。復活時清掉。
var pit_death := false

var health: HealthComponent
var inventory: SkillInventory
var items: ItemSlot
var slash: JumpSlash
var knockback: Knockback
var hit_stop: HitStop
var visual: SlimeVisual

var _cfg: GameConfig
var _stun_left := 0.0
## 這次擊飛落地後要暈多久（震盪跳斬寫進來，用完歸零）。
var _knockback_stun := 0.0
var _death_direction := Vector3.ZERO
var _death_shown := true
## 最近一次用跳斬把我打飛的人，與「死在圈外還算他的擊殺」的時窗還剩幾秒（擊飛中不倒數，落地才開始倒數）。
var _ring_out_attacker: SlimeCharacter
var _ring_out_credit_left := 0.0
## 掉進去的那一格坑的中心（掉坑的下沉畫面要往這裡滑），與下沉畫面開始了沒。
var _pit_center := Vector3.ZERO
var _pit_sink_started := false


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

	inventory = SkillInventory.new()
	inventory.name = "SkillInventory"
	add_child(inventory)

	items = ItemSlot.new()
	items.name = "ItemSlot"
	add_child(items)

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
	items.tick(delta)
	invuln_left = maxf(invuln_left - delta, 0.0)
	if state != State.KNOCKBACK:
		_ring_out_credit_left = maxf(_ring_out_credit_left - delta, 0.0)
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


## 復活無敵期間可以移動、可以瞄準，但放不出來。
func can_slash() -> bool:
	return can_act() and slash.is_ready() and not is_invulnerable()


func is_invulnerable() -> bool:
	return invuln_left > 0.0


func is_grounded() -> bool:
	return state in [State.FREE, State.WINDUP, State.RECOVERY, State.STUNNED]


func flat_distance_to(point: Vector3) -> float:
	var offset := point - global_position
	offset.y = 0.0
	return offset.length()


## 被跳斬打中。push_direction 是從攻擊落點往外的方向。回傳這一下是否致命。
## knock_distance：擊飛幾公尺（還沒乘受傷倍率），負的就用設定的 knockback_distance。
## crash_from、crash_depth：這一下是被別的飛過來的人撞到的（receive_crash 才會給）。
func receive_hit(
	attacker: SlimeCharacter, damage: int, push_direction: Vector3,
	knock_distance := -1.0, crash_from: SlimeCharacter = null, crash_depth := 0
) -> bool:
	if not is_alive():
		return false
	slash.interrupt()
	var lethal := health.take_damage(damage)
	visual.flash()
	visual.hit_wobble(push_direction, lethal)
	GameEvents.character_hit.emit(self, attacker, damage, lethal)
	if lethal:
		_enter_dead(attacker, push_direction)
	else:
		state = State.KNOCKBACK
		knockback.start(push_direction, visual_height, _cfg.knockback_distance if knock_distance < 0.0 else knock_distance)
		if _cfg.exp_crash:
			knockback.arm_crash(attacker, crash_from, crash_depth)
		_ring_out_attacker = attacker
		_ring_out_credit_left = _cfg.zone_kill_credit_window
	return lethal


## 連鎖碰撞（實驗規則）：被飛過來的 flyer 撞到。扣血、往 push_direction 飛，擊殺算 attacker（最一開始出手的人）。
## depth 是第幾層（直接被打飛的人撞到的是第 1 層），越後面飛越近。回傳這一下是否致命。
func receive_crash(attacker: SlimeCharacter, flyer: SlimeCharacter, push_direction: Vector3, depth: int) -> bool:
	assert(depth >= 1, "連鎖碰撞的層數從 1 起算：%d" % depth)
	var distance := _cfg.exp_crash_knockback * pow(_cfg.exp_crash_chain_falloff, depth - 1)
	var lethal := receive_hit(attacker, _cfg.exp_crash_damage, push_direction, distance, flyer, depth)
	GameEvents.crash_hit.emit(flyer, self, attacker, lethal)
	return lethal


## 被推開（震地、跳斬撞到別人的果凍護盾被彈回來）：不扣血，走跟擊飛同一套，只是距離自己給。
## 落地後照樣有一般的短暫硬直。
func push_away(direction: Vector3, distance: float) -> void:
	if not is_alive():
		return
	slash.interrupt()
	state = State.KNOCKBACK
	knockback.start(direction, visual_height, distance)
	# 不是被人用跳斬打飛的：這一飛出圈不算任何人的擊殺。
	_clear_ring_out_credit()


## 這一局的分數：搶果凍看果凍，原本的玩法看擊殺。
func score() -> int:
	return jelly if _cfg.jelly_mode else kills


## 身體現在是平常的幾倍大：「變大」道具，加上搶果凍玩法裡吃了多少。
func body_scale() -> float:
	var scale_now := _cfg.grow_body_scale if items.is_grown() else 1.0
	if _cfg.jelly_mode:
		scale_now *= lerpf(1.0, _cfg.jelly_body_scale, _cfg.jelly_bulk(jelly))
	return scale_now


## 走路最快幾公尺／秒：搶果凍玩法裡越大隻越慢。
func current_move_speed() -> float:
	if _cfg.jelly_mode:
		return _cfg.move_speed * lerpf(1.0, _cfg.jelly_speed_scale, _cfg.jelly_bulk(jelly))
	return _cfg.move_speed


## 現在的身體半徑（空中互撞、連鎖碰撞的判定用）。
func current_body_radius() -> float:
	return _cfg.body_radius * body_scale()


## 現在的跳斬攻擊圈半徑：吃了「變大」時放大。
func slash_radius() -> float:
	var radius := _cfg.slash_radius
	if items.is_grown():
		radius *= _cfg.grow_slash_radius_scale
	if _cfg.jelly_mode:
		radius *= lerpf(1.0, _cfg.jelly_slash_scale, _cfg.jelly_bulk(jelly))
	return radius


## 站在安全區外（SafeZone 只在人落地時呼叫）：立刻死一次，圈不認復活無敵。
## 剛被人打飛出來的（擊飛中或落地後 zone_kill_credit_window 秒內）算打飛他的人的擊殺，否則不算任何人的。
func die_in_zone() -> void:
	if not is_alive():
		return
	var killer := _begin_field_death()
	zone_death = true
	GameEvents.zone_killed.emit(self, killer)
	_enter_dead(killer, Vector3.ZERO)


## 掉進地洞（StageEvents 呼叫，pit_center 是掉進去的那一格坑的中心）：立刻死一次，復活無敵也擋不住。
## 擊殺算誰的跟圈外即死同一套。身體不爆開，改成往坑中心滑過去、縮小沉下去（SlimeVisual.play_pit_fall）。
func die_in_pit(pit_center: Vector3) -> void:
	if not is_alive():
		return
	var killer := _begin_field_death()
	pit_death = true
	_pit_center = pit_center
	_pit_sink_started = false
	GameEvents.pit_killed.emit(self, killer)
	_enter_dead(killer, Vector3.ZERO)


## 圈外即死、掉進地洞共用的前半段：打斷跳斬、血歸零，回傳這次算誰的擊殺（時窗內打飛我的人，沒有就是 null）。
func _begin_field_death() -> SlimeCharacter:
	var killer := ring_out_killer()
	slash.interrupt()
	health.take_damage(health.hp)
	return killer


## 現在死在圈外（或掉進地洞）的話算誰的擊殺：時窗內打飛我的人，沒有就是 null。
func ring_out_killer() -> SlimeCharacter:
	if _ring_out_credit_left <= 0.0 or not is_instance_valid(_ring_out_attacker):
		return null
	return _ring_out_attacker


func _clear_ring_out_credit() -> void:
	_ring_out_attacker = null
	_ring_out_credit_left = 0.0


## 這次被擊飛，落地後要多暈幾秒（震盪跳斬用）。跟一般落地眩暈取比較長的那個。
func add_knockback_stun(duration: float) -> void:
	_knockback_stun = maxf(_knockback_stun, duration)


## 眩暈還剩幾秒（沒在暈就是 0）。
func stun_left() -> float:
	return _stun_left if state == State.STUNNED else 0.0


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
	_knockback_stun = 0.0
	invuln_left = _cfg.respawn_invuln_time
	zone_death = false
	pit_death = false
	_clear_ring_out_credit()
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
	var desired := Vector3(input.x, 0.0, input.y) * current_move_speed()
	# 急轉（要走的方向跟現在速度夾角超過 90 度）或放開煞車：加減速加倍，閃人更跟手。
	var accel := _cfg.move_accel
	if velocity.length_squared() > 0.01 and velocity.dot(desired) <= 0.0:
		accel *= _cfg.move_turn_accel_scale
	velocity = velocity.move_toward(desired, accel * delta)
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
	# 掉進地洞：先播滑進坑裡沉下去的畫面，沉完才收掉身體、發 death_burst（坑口那團煙聽這個）。
	if pit_death:
		if not _pit_sink_started:
			_pit_sink_started = true
			visual.play_pit_fall(_pit_center)
			return
		if visual.is_pit_falling():
			return
	# 走到這裡代表擊殺停頓（或掉坑的下沉）已經結束：身體爆開（掉坑、圈外的不爆，ImpactFeedback 會跳過）。
	_death_shown = true
	visual_height = 0.0
	visual.play_death()
	GameEvents.death_burst.emit(self, _death_direction)


func _end_knockback() -> void:
	velocity = Vector3.ZERO
	visual_height = 0.0
	visual.on_land(0.6)
	state = State.STUNNED
	_stun_left = maxf(_cfg.hit_stun_time, _knockback_stun)
	_knockback_stun = 0.0


func _enter_dead(killer: SlimeCharacter, push_direction: Vector3) -> void:
	state = State.DEAD
	velocity = Vector3.ZERO
	_death_direction = push_direction
	_death_shown = false
	_knockback_stun = 0.0
	_clear_ring_out_credit()
	inventory.clear()
	items.clear()
	deaths += 1
	GameEvents.character_died.emit(self, killer)


## 站在地上的史萊姆互相推開，不會疊在一起。
func _separate_from_others() -> void:
	var min_distance := _cfg.body_radius * 2.0
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as SlimeCharacter
		if other == self or not other.is_grounded():
			continue
		# 搶果凍：大隻的佔的位置也大。
		if _cfg.jelly_mode:
			min_distance = current_body_radius() + other.current_body_radius()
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


## 被場地事件傷到（站在燒著的草裡，StageEvents 呼叫）。沒有攻擊者：不擊飛，扣到死也不算任何人的擊殺。
## 復活無敵中不扣。
func take_stage_damage(amount: int) -> void:
	if not is_alive() or is_invulnerable():
		return
	var lethal := health.take_damage(amount)
	visual.flash()
	GameEvents.stage_damaged.emit(self, amount)
	if lethal:
		slash.interrupt()
		_enter_dead(null, Vector3.ZERO)


## 突然死亡開始時，沒進突然死亡的人直接退場（MatchManager 呼叫）：身體爆開消失，
## 不算死亡次數、不發 character_died（不是被誰打死的，也不會排復活）。
func retire() -> void:
	if not is_alive():
		return
	slash.interrupt()
	inventory.clear()
	items.clear()
	state = State.DEAD
	velocity = Vector3.ZERO
	_knockback_stun = 0.0
	_death_direction = Vector3.ZERO
	# 下一幀 _update_dead 播爆開、發 death_burst。
	_death_shown = false


## 被突然死亡的炸彈炸到（SuddenDeath 呼叫）。沒有攻擊者：往外炸飛＋扣血，扣到死也不算任何人的擊殺。
## 無敵中不扣。push_direction 是從爆炸中心往外的方向。
func take_bomb_hit(damage: int, push_direction: Vector3) -> void:
	if not is_alive() or is_invulnerable():
		return
	slash.interrupt()
	var lethal := health.take_damage(damage)
	visual.flash()
	visual.hit_wobble(push_direction, lethal)
	GameEvents.bomb_damaged.emit(self, damage)
	if lethal:
		_enter_dead(null, push_direction)
	else:
		state = State.KNOCKBACK
		knockback.start(push_direction, visual_height, _cfg.bomb_knockback_distance)
