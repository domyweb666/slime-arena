class_name SlimeCharacter
extends CharacterBody3D
## 角色本體（大劍客；類別名沿用史萊姆時期的，還沒改）：狀態、地面移動、受擊、死亡、復活。
## 玩家與 AI 用同一份，差別只在底下掛哪個控制器（PlayerController / AIController）。
## 角色真正的位置只在 XZ 平面；跳起來的高度是 visual_height，只給畫面用。

enum State { FREE, WINDUP, AIRBORNE, RECOVERY, KNOCKBACK, STUNNED, DEAD, SKILL, PLAYER_SKILL }

const GROUP := &"slimes"
const WALL_LAYER := 1
const SLIME_LAYER := 2
## 面向跟著速度轉的最低速度。
const TURN_MIN_SPEED := 0.5
## 落點離自己超過這個距離才轉向落點。
const AIM_FACE_MIN_DISTANCE := 0.3
## 掉在場內的石頭裡，一格最多往外推幾公尺。
const STONE_PUSH_STEP := 0.25
## 在空中被打死：身體往下掉多快（公尺／秒）。
const CORPSE_FALL_SPEED := 14.0
## 被不推人的招式打倒：身體往後倒的力道（公尺）。
const LIGHT_KILL_PUSH := 1.2

@export var display_name := "劍客"
@export var body_color := Color(0.35, 0.85, 0.45)
@export var is_local_player := false

var state := State.FREE
## 控制器每幀寫入：x = 世界 X（右正），y = 世界 Z（往畫面下方為正），長度 0～1。
var move_input := Vector2.ZERO
var facing := Vector3.BACK
var visual_height := 0.0
var kills := 0
## 親手打倒幾個人（kills 是算進勝負的殺數，打倒菁英一次加好幾殺）。
var takedowns := 0
## 打倒我算幾殺；我是哪個菁英（一般人是空的）。
var kill_worth := 1
var elite_id := ""
## 哪一隊；0 = 沒隊伍，誰都打。加進場景之前設好。
var team := 0
## 哪一種對手（RunData.KINDS 的 id），造型看這個；沒有就是一般大劍客。EnemyKind.apply 填，加進場景之前設好。
var foe_kind: StringName = &""
## 電腦多愛打他：挑目標時當成近這麼多公尺（AIController._target_score）。平常是 0；懸賞戴金冠的人會有。
var target_pull := 0.0
## 電腦以為他站在這裡：瞄他的時候改瞄這一點（AIController._predicted_position）。平常是 INF；留了假人的人會有。
var lure_point := Vector3.INF
## 死過幾次（用掉幾條命）。
var deaths := 0
## 對戰結束後鎖住操作。
var controls_locked := false
## 復活後的無敵還剩幾秒。這段時間打不到他，他也放不出跳斬（圈外照樣扣血，圈不認無敵）。
var invuln_left := 0.0
## 這條命是不是死在安全區外（HUD 與特效用來分辨死因）。復活時清掉。
var zone_death := false

## 這個角色自己的屬性。加進場景之前可以先給；沒給就用 GameConfig 的預設。
var stats: FighterStats
var health: HealthComponent
var inventory: SkillInventory
var items: ItemSlot
var slash: JumpSlash
var knockback: Knockback
var hit_stop: HitStop
var limits: StatusLimits
## 成名技；沒有就是 null。
var signature: SignatureMove
## 玩家的招式（PlayerSkill.equip 裝的）；沒有就是 null。
var skill: PlayerSkill
var visual: GladiatorVisual
## 手上的牌，一定有（沒牌就是空的）；這個對手的行為（EnemyKind.apply 掛的），一般人是 null。
var perks: Perks
var kind: EnemyKind

var _cfg: GameConfig
var _stun_left := 0.0
## 這次擊飛落地後要暈多久（震盪跳斬寫進來，用完歸零）。
var _knockback_stun := 0.0
var _death_direction := Vector3.ZERO
## 打倒我的那一下原本會把我打飛幾公尺（布娃娃照這個決定飛多快）。
var _death_push := 0.0
var _death_shown := true
## 最近一次用跳斬把我打飛的人，與「死在圈外還算他的擊殺」的時窗還剩幾秒（擊飛中不倒數，落地才開始倒數）。
var _ring_out_attacker: SlimeCharacter
var _ring_out_credit_left := 0.0
## 站在圈外累積了幾秒（每滿 zone_damage_interval 扣一次血）。
var _zone_burn := 0.0


func _ready() -> void:
	_cfg = Cfg.data
	if stats == null:
		stats = FighterStats.from_config(_cfg)
	add_to_group(GROUP)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = SLIME_LAYER
	collision_mask = WALL_LAYER

	var shape := SphereShape3D.new()
	shape.radius = solid_radius()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = solid_radius()
	add_child(collider)

	health = HealthComponent.new()
	health.name = "Health"
	health.setup(stats.max_hp)
	add_child(health)

	limits = StatusLimits.new()
	limits.name = "StatusLimits"
	add_child(limits)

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

	perks = Perks.new()
	perks.name = "Perks"
	add_child(perks)

	slash = JumpSlash.new()
	slash.name = "JumpSlash"
	add_child(slash)

	visual = GladiatorVisual.new()
	visual.name = "Visual"
	add_child(visual)

	if not elite_id.is_empty():
		learn_move(elite_id)
	if kind != null:
		kind.begin()


## 學會一招成名技（EliteData 裡那個菁英的招）。任何角色都可以。
func learn_move(id: String) -> void:
	assert(signature == null, "已經有成名技了：%s" % id)
	signature = SignatureMove.create(id, EliteData.entry(id)["move"])
	add_child(signature)


func _process(delta: float) -> void:
	# Hit Stop 用真實時間算，而且只凍住這一隻，不動到整個世界的時間。
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if hit_stop.tick(real_delta):
		visual.update_frozen()
		return

	slash.tick_cooldown(delta)
	items.tick(delta)
	limits.tick(delta)
	if signature != null:
		signature.tick(delta)
	if skill != null:
		skill.tick(delta)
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
			_update_dead(delta)
		State.SKILL:
			signature.update_cast(delta)
		State.PLAYER_SKILL:
			skill.update_cast(delta)
	visual.update_visual(delta)


## 要打他：不是自己、不是同一隊。沒隊伍的人誰都打、誰都打他。
func is_foe(other: SlimeCharacter) -> bool:
	return other != self and (team == 0 or team != other.team)


func is_alive() -> bool:
	return state != State.DEAD


## 現在可以自由移動、可以開始瞄準。
func can_act() -> bool:
	return state == State.FREE and not controls_locked


## 復活無敵期間可以移動、可以瞄準，但放不出來。
func can_slash() -> bool:
	return can_act() and slash.is_ready() and not is_invulnerable() and not limits.has(StatusLimits.Kind.NETTED) and not limits.has(StatusLimits.Kind.UNARMED)


func is_invulnerable() -> bool:
	return invuln_left > 0.0


func is_grounded() -> bool:
	if state == State.SKILL:
		return not signature.is_airborne()
	return state in [State.FREE, State.WINDUP, State.RECOVERY, State.STUNNED, State.PLAYER_SKILL]


## 正在用成名技或招式、挨打不會被打斷。
func is_armored() -> bool:
	if state == State.PLAYER_SKILL:
		return skill.is_armored()
	return state == State.SKILL and signature.is_armored()


## 正面擋得下 attacker 從 point 打過來的攻擊。
func blocks_from(point: Vector3, attacker: SlimeCharacter = null) -> bool:
	return (kind != null and kind.blocks_from(point, attacker)) or guards_from(point, attacker)


## 只看招式的盾（盾擋、鐵牆），飛過來撞上的人也擋得住；盾兵手上的盾擋不住人撞（EnemyKind.blocks_from）。
func guards_from(point: Vector3, attacker: SlimeCharacter = null) -> bool:
	if state == State.PLAYER_SKILL:
		return skill.blocks_from(point, attacker)
	return state == State.SKILL and signature.blocks_from(point, attacker)


## 砸在我的盾或護盾上的人被彈開幾公尺。
func bounce_distance() -> float:
	if state == State.SKILL and signature.data.has("bounce"):
		return signature.data["bounce"]
	if kind != null:
		return kind.bounce_distance()
	return _cfg.shield_bounce_distance


## 碰撞的身體半徑、比一般人大多少。
func solid_radius() -> float:
	return Cfg.data.body_radius * stats.body_scale


func extra_radius() -> float:
	return solid_radius() - _cfg.body_radius


func _interrupt() -> void:
	slash.interrupt()
	if signature != null:
		signature.interrupt()
	if skill != null:
		skill.interrupt()


## 被網住：不能跳斬、跑得慢。
func catch_in_net(seconds: float, slow: float) -> void:
	if limits.add(StatusLimits.Kind.NETTED, seconds):
		limits.slow = slow
		slash.interrupt()


## 被招式震暈。
func daze(seconds: float) -> void:
	if not is_armored() and limits.add(StatusLimits.Kind.DAZED, seconds):
		visual_height = 0.0
		apply_stun(seconds)


## 被拉到 point（走跟擊飛同一套）。出圈算 by 打倒的。
func pull_to(point: Vector3, seconds: float, by: SlimeCharacter) -> void:
	if is_armored() or not limits.add(StatusLimits.Kind.PULLED, seconds):
		return
	_interrupt()
	var offset := point - global_position
	offset.y = 0.0
	state = State.KNOCKBACK
	knockback.start(offset, visual_height, offset.length() / Knockback.hurt_multiplier(health.ratio()), seconds, 0.3)
	_ring_out_attacker = by
	_ring_out_credit_left = _cfg.zone_kill_credit_window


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
	if not is_alive() or _cheats_death(attacker, damage):
		return false
	var armored := is_armored()
	if not armored:
		_interrupt()
	var lethal := health.take_damage(damage)
	visual.flash()
	visual.hit_wobble(push_direction, lethal)
	GameEvents.character_hit.emit(self, attacker, damage, lethal)
	if lethal:
		_enter_dead(attacker, push_direction, _cfg.knockback_distance if knock_distance < 0.0 else knock_distance)
	elif not armored:
		state = State.KNOCKBACK
		knockback.start(push_direction, visual_height, _cfg.knockback_distance if knock_distance < 0.0 else knock_distance)
		if _cfg.exp_crash:
			knockback.arm_crash(attacker, crash_from, crash_depth)
		_ring_out_attacker = attacker
		_ring_out_credit_left = _cfg.zone_kill_credit_window
	return lethal


## 這一下會把血扣光，而且手上的牌說不算（Perks.blocks_death，例如「擋下致命一擊」）。沒牌一律是 false。
func _cheats_death(attacker: SlimeCharacter, damage: int) -> bool:
	return damage >= health.hp and perks.blocks_death(attacker, damage)


## 被只扣血、不推人的招式打中（撒網、裂縫、旋風）：不打斷他正在做的事。回傳這一下是否致命。
func receive_light_hit(attacker: SlimeCharacter, damage: int, push_direction: Vector3) -> bool:
	if not is_alive() or _cheats_death(attacker, damage):
		return false
	var lethal := health.take_damage(damage)
	visual.flash()
	visual.hit_wobble(push_direction, lethal)
	GameEvents.character_hit.emit(self, attacker, damage, lethal)
	if lethal:
		_enter_dead(attacker, push_direction, LIGHT_KILL_PUSH)
	else:
		visual.flinch(push_direction)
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
## 落地後照樣有一般的短暫硬直。by 是誰推的：給了，這一飛出圈、掉進機關就算他打倒的；不給就不算任何人的。
func push_away(direction: Vector3, distance: float, by: SlimeCharacter = null) -> void:
	if not is_alive() or is_armored():
		return
	_interrupt()
	state = State.KNOCKBACK
	knockback.start(direction, visual_height, distance)
	_clear_ring_out_credit()
	if by != null:
		_ring_out_attacker = by
		_ring_out_credit_left = _cfg.zone_kill_credit_window


## 身體現在是平常的幾倍大（「變大」道具）。
func body_scale() -> float:
	return stats.body_scale * (_cfg.grow_body_scale if items.is_grown() else 1.0)


## 走路最快幾公尺／秒。
func current_move_speed() -> float:
	return stats.move_speed * limits.speed_scale() * slash.charge_move_scale()


## 胸口離腳底多高（打擊特效噴在這裡）。
func chest_height() -> float:
	return _cfg.body_height * 0.55 * body_scale()


## 現在的身體半徑（空中互撞、連鎖碰撞的判定用）。
func current_body_radius() -> float:
	return _cfg.body_radius * body_scale()


## 現在的跳斬攻擊圈半徑：吃了「變大」時放大。
func slash_radius() -> float:
	var radius := stats.slash_radius
	if items.is_grown():
		radius *= _cfg.grow_slash_radius_scale
	return radius


## 站在安全區外（SafeZone 每幀呼叫，只在人落地時）：時間到就扣一次血，不打斷他正在做的事，圈不認復活無敵。
func burn_in_zone(delta: float) -> void:
	if not is_alive():
		return
	# 被打飛出來、還沒走回去：一直記得是誰打的，倒下時算他的。
	if ring_out_killer() != null:
		_ring_out_credit_left = _cfg.zone_kill_credit_window
	_zone_burn += delta
	if _zone_burn < _cfg.zone_damage_interval:
		return
	_zone_burn -= _cfg.zone_damage_interval
	var damage := maxi(roundi(health.max_hp * _cfg.zone_damage_ratio), 1)
	if damage >= health.hp:
		die_in_zone()
		return
	health.take_damage(damage)
	visual.flash()
	GameEvents.zone_burned.emit(self, damage)


## 回到安全區裡：重新算。
func leave_zone_burn() -> void:
	_zone_burn = 0.0


## 在安全區外倒下。
## 剛被人打飛出來的（擊飛中或落地後 zone_kill_credit_window 秒內）算打飛他的人的擊殺，否則不算任何人的。
func die_in_zone() -> void:
	if not is_alive():
		return
	var killer := _begin_field_death()
	zone_death = true
	GameEvents.zone_killed.emit(self, killer)
	_enter_dead(killer, Vector3.ZERO)


## 在機關裡出局（深坑）。剛被人打飛進來的算打飛他的人的擊殺，跟死在圈外一樣算。
func die_in_hazard() -> void:
	if not is_alive():
		return
	_enter_dead(_begin_field_death(), Vector3.ZERO)


## 死在圈外、機關裡的前半段：打斷跳斬、血歸零，回傳這次算誰的擊殺（時窗內打飛我的人，沒有就是 null）。
func _begin_field_death() -> SlimeCharacter:
	var killer := ring_out_killer()
	slash.interrupt()
	health.take_damage(health.hp)
	return killer


## 現在死在圈外的話算誰的擊殺：時窗內打飛我的人，沒有就是 null。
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
	if state == State.SKILL and signature.dizzy:
		return signature.time_left()
	return _stun_left if state == State.STUNNED else 0.0


## 眩暈：不能移動、不能放技能。普通跳斬只在擊飛落地後短暫觸發，之後留給技能書用。
func apply_stun(duration: float) -> void:
	if not is_alive() or duration <= 0.0 or is_armored():
		return
	_interrupt()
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
	_zone_burn = 0.0
	_clear_ring_out_credit()
	health.reset()
	slash.reset()
	limits.clear()
	if signature != null:
		signature.reset()
	if skill != null:
		skill.reset()
	state = State.FREE
	visual.play_respawn()
	GameEvents.character_respawned.emit(self)


func keep_in_arena() -> void:
	global_position = ArenaBounds.clamp_point(global_position, solid_radius())
	# 在空中被打下來，剛好掉在石頭裡：一格一格往外推，不要一瞬間跳出去。
	var stone_push := ArenaObstacles.push_out(global_position, solid_radius()) - global_position
	if stone_push != Vector3.ZERO:
		global_position += stone_push.limit_length(STONE_PUSH_STEP)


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
			_turn_to(aim_offset.normalized())
			return
	if velocity.length() > TURN_MIN_SPEED:
		_turn_to(velocity.normalized())


## 轉過去。有轉身速度上限的對手（盾兵）一幀只轉一點。
func _turn_to(wanted: Vector3) -> void:
	var speed := kind.turn_speed_deg() if kind != null else 0.0
	if speed <= 0.0:
		facing = wanted
		return
	var step := deg_to_rad(speed) * get_process_delta_time()
	facing = facing.rotated(Vector3.UP, clampf(facing.signed_angle_to(wanted, Vector3.UP), -step, step)).normalized()


func _update_stunned(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, _cfg.move_accel * delta)
	move_and_slide()
	keep_in_arena()
	_stun_left -= delta
	if _stun_left <= 0.0:
		_stun_left = 0.0
		state = State.FREE


func _update_dead(delta: float) -> void:
	visual_height = maxf(visual_height - CORPSE_FALL_SPEED * delta, 0.0)
	if _death_shown:
		return
	# 走到這裡代表擊殺停頓已經結束：開始倒地。
	_death_shown = true
	visual.play_death(_death_direction, _death_push)
	GameEvents.death_burst.emit(self, _death_direction)


func _end_knockback() -> void:
	velocity = Vector3.ZERO
	visual_height = 0.0
	state = State.STUNNED
	_stun_left = maxf(_cfg.hit_stun_time, _knockback_stun)
	_knockback_stun = 0.0


func _enter_dead(killer: SlimeCharacter, push_direction: Vector3, push_distance := 0.0) -> void:
	_interrupt()
	limits.clear()
	state = State.DEAD
	velocity = Vector3.ZERO
	_death_direction = push_direction
	_death_push = push_distance
	# 倒地是往後倒：先轉成面向打他的人，才會順著被打的方向倒。
	if push_direction.length() > 0.05:
		facing = -Vector3(push_direction.x, 0.0, push_direction.z).normalized()
	_death_shown = false
	_knockback_stun = 0.0
	_clear_ring_out_credit()
	inventory.clear()
	items.clear()
	deaths += 1
	if killer != null and killer.is_alive():
		killer.health.heal(killer.stats.kill_heal)
	GameEvents.character_died.emit(self, killer)
	if killer != null:
		killer.perks.on_kill(self)
	if kind != null:
		kind.on_died(killer)


## 站在地上的人互相推開，不會疊在一起。
func _separate_from_others() -> void:
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as SlimeCharacter
		if other == self or not other.is_grounded():
			continue
		var min_distance := solid_radius() + other.solid_radius()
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


## 突然死亡開始時，沒進突然死亡的人直接退場（MatchManager 呼叫）：倒地消失，
## 不算死亡次數、不發 character_died（不是被誰打死的，也不會排復活）。
func retire() -> void:
	if not is_alive():
		return
	_interrupt()
	limits.clear()
	inventory.clear()
	items.clear()
	state = State.DEAD
	velocity = Vector3.ZERO
	_knockback_stun = 0.0
	_death_direction = Vector3.ZERO
	_death_push = 0.0
	# 下一幀 _update_dead 播爆開、發 death_burst。
	_death_shown = false


## 突然死亡預告時重新站位（SuddenDeath 呼叫）：正在跳、被打飛、出招、被網住、暈眩都先收掉，再站到 point、面向 look_at。
## 血、冷卻、無敵都不動。身體從小長回來（跟復活同一段），看不到瞬間移動。
func stand_at(point: Vector3, look_at: Vector3) -> void:
	_interrupt()
	limits.clear()
	hit_stop.time_left = 0.0
	_stun_left = 0.0
	_knockback_stun = 0.0
	_clear_ring_out_credit()
	state = State.FREE
	velocity = Vector3.ZERO
	visual_height = 0.0
	move_input = Vector2.ZERO
	global_position = Vector3(point.x, 0.0, point.z)
	var toward := Vector3(look_at.x - point.x, 0.0, look_at.z - point.z)
	if toward.length() > 0.05:
		facing = toward.normalized()
	visual.play_respawn()


## 被突然死亡的炸彈炸到（SuddenDeath 呼叫）。沒有攻擊者：往外炸飛＋扣血，扣到死也不算任何人的擊殺。
## 無敵中不扣。push_direction 是從爆炸中心往外的方向。
func take_bomb_hit(damage: int, push_direction: Vector3) -> void:
	if not is_alive() or is_invulnerable() or _cheats_death(null, damage):
		return
	var armored := is_armored()
	if not armored:
		_interrupt()
	var lethal := health.take_damage(damage)
	visual.flash()
	visual.hit_wobble(push_direction, lethal)
	GameEvents.bomb_damaged.emit(self, damage)
	if lethal:
		_enter_dead(null, push_direction, _cfg.bomb_knockback_distance)
	elif not armored:
		state = State.KNOCKBACK
		knockback.start(push_direction, visual_height, _cfg.bomb_knockback_distance)
