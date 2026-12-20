class_name AIController
extends Node
## 簡單 AI：找最近的敵人 → 靠近 → 進射程就瞄準出手 → 冷卻時保持距離繞圈 → 偶爾閃落點圈。
## 另外會：快出安全區就往圓心走（圈外即死：縮圈中照幾秒後的圈算、快開始縮就先進白線、跳斬不跳到圈外）、
## 冷卻中順路撿附近的技能書與問號箱、不打復活無敵中的人、
## 前面有木箱就繞過去（卡住就往側邊走一下脫困）、沒人可打時去打附近的木箱拿問號箱、
## 看不到躲在草叢裡的人（跟玩家一樣，同一叢草裡才看得到）、身上有道具就照簡單規則用掉。
## 只透過 move_input 與 JumpSlash 的 begin_aim / update_aim / release 操作角色，
## 所以血量、傷害、冷卻跟玩家完全同一套規則。

## 冷卻中想跟目標保持的距離，占最遠射程的比例。
const KEEP_DISTANCE_RATIO := 1.05
## 閃避時多跑出圈外幾公尺。
const DODGE_MARGIN := 0.8
const WANDER_REACH_DISTANCE := 1.0
## 離安全區邊緣不到這麼遠（或已經在圈外）就往圓心走。圈外即死，留寬一點；圈很小時最多留半徑的 ZONE_RETURN_MAX_RATIO。
const ZONE_RETURN_MARGIN := 2.0
const ZONE_RETURN_MAX_RATIO := 0.3
## 離圈邊不到這麼遠就是危險：回圈內比閃落點圈還優先（被砍一下也比掉出圈死掉好）。
const ZONE_URGENT_MARGIN := 0.9
## 縮圈中照幾秒後的圈算（圈邊在移動，照現在的圈算會被掃到）。
const ZONE_LOOKAHEAD := 1.5
## 下一圈（白線）再幾秒就開始縮（或正在縮），就改成待在白線裡。
const ZONE_PREMOVE_TIME := 6.0
## 跳斬的落點離要待的圈邊至少留多遠（落地還在圈外就死）。
const ZONE_LANDING_MARGIN := 1.0
## 這個距離內有自己沒有的技能書（或身上沒道具時的問號箱），冷卻中就走過去撿。
const BOOK_SEEK_DISTANCE := 8.0
## 用道具的規則（都只看看得到、打得到的敵人）：
## 果凍護盾：有人的落點圈罩到我、有人正瞄著我，或敵人近到這個距離以內。
const SHIELD_NEAR_DISTANCE := 3.0
## 有人瞄準的落點離我這麼近（加上他的攻擊圈半徑）就算瞄著我。
const AIMED_AT_MARGIN := 1.0
## 彈簧：跳斬冷卻還剩超過這個比例，而且目標在「最遠射程 × 這個比例」內才用（用完馬上能再砍）。
const SPRING_COOLDOWN_RATIO := 0.5
const SPRING_RANGE_RATIO := 1.3
## 黏液地雷：有敵人在這個距離內、正朝我跑過來（朝我的速度超過移動速度的這個比例）＝被追。
const MINE_CHASE_DISTANCE := 4.5
const MINE_CHASE_SPEED_RATIO := 0.4
## 震地：震地半徑 × 這個比例以內有敵人才用（太邊緣的推不太動）。
const QUAKE_RANGE_RATIO := 0.8
## 繞木箱：要走的方向前面這麼遠（從身體邊緣算，公尺）有立著的木箱擋著，就往側邊繞。
const CRATE_LOOKAHEAD := 1.0
## 繞的時候還保留幾成原本的方向（其餘往側邊）。
const CRATE_STEER_FORWARD := 0.35
## 卡住偵測：想走（輸入超過一半）卻每 STUCK_CHECK_TIME 秒移動不到 STUCK_MIN_MOVE 公尺，就往隨機側邊走 UNSTICK_TIME 秒。
const STUCK_CHECK_TIME := 0.5
const STUCK_MIN_MOVE := 0.15
const UNSTICK_TIME := 0.5

var _character: SlimeCharacter
var _cfg: GameConfig
var _profile: AIProfile
var _zone: SafeZone
var _stealth: StealthSystem
var _target: SlimeCharacter
var _retarget_left := 0.0
var _aim_left := 0.0
var _aim_error := Vector3.ZERO
var _strafe_sign := 1.0
var _strafe_left := 0.0
var _wander_point := Vector3.ZERO
## 目前正在應對的威脅（別人的跳斬），以及決定要不要閃。
var _threat: SlimeCharacter
var _will_dodge := false
var _dodge_delay := 0.0
## 卡住偵測：上次記下的位置、過了多久；脫困中往哪走、還剩幾秒。
var _stuck_from := Vector3.ZERO
var _stuck_timer := 0.0
var _unstick_direction := Vector3.ZERO
var _unstick_left := 0.0
## 上一幀 AI 想走的方向（繞木箱、脫困之前），卡住偵測用。
var _last_move := Vector3.ZERO
## 這一幀要待在哪個圈裡（_update_safe_circle 算），以及是不是已經貼到圈邊（回圈內最優先）。
var _safe_center := Vector3.ZERO
var _safe_radius := INF
var _zone_urgent := false


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "AIController 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	process_priority = -10
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_pick_wander_point()


## 由 GameManager 把安全區與草叢隱身的規則交進來。
func setup(safe_zone: SafeZone, stealth: StealthSystem, profile: AIProfile) -> void:
	_zone = safe_zone
	_stealth = stealth
	_profile = profile
	_retarget_left = randf() * _profile.retarget_interval


func _process(delta: float) -> void:
	assert(_zone != null and _stealth != null and _profile != null, "AIController 要先呼叫 setup()")
	_character.move_input = Vector2.ZERO
	if not _character.can_act():
		_stuck_timer = 0.0
		_unstick_left = 0.0
		return

	_update_stuck(delta)
	_update_target(delta)
	_update_strafe(delta)
	_use_item_if_useful()

	_update_safe_circle()
	var dodge_move := _dodge_direction(delta)
	var zone_move := _zone_return_direction()
	# 必殺球出現時，離球最近的幾隻去搶（其他照常打人）。
	if _chase_orb(delta, zone_move, dodge_move):
		return
	if _target == null:
		var idle_move := _pickup_direction()
		# 沒人可打、附近也沒東西可撿：射程內有木箱、身上沒道具，就打木箱拿問號箱。
		var crate := _crate_to_smash() if idle_move == Vector3.ZERO else null
		if crate != null:
			_aim_at_crate(delta, crate)
			_set_move(_by_priority(Vector3.ZERO, zone_move, dodge_move))
			return
		_character.slash.cancel_aim()
		if idle_move == Vector3.ZERO:
			idle_move = _wander_direction()
		_set_move(_by_priority(idle_move, zone_move, dodge_move))
		return

	var to_target := _target.global_position - _character.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / maxf(distance, 0.001)
	var sideways := Vector3(-toward.z, 0.0, toward.x) * _strafe_sign
	var move := Vector3.ZERO

	if _character.can_slash():
		move = _update_attack(delta, distance, toward, sideways)
	else:
		_character.slash.cancel_aim()
		# 冷卻中（或復活無敵還放不出來）：太近就退開，其餘時間繞著目標走。
		var keep_distance := _cfg.slash_max_range * KEEP_DISTANCE_RATIO
		move = sideways
		if distance < keep_distance:
			move = (sideways * 0.6 - toward).normalized()
		# 附近有還沒拿過的技能書（或身上沒道具時的問號箱）就先去撿。
		var pickup_move := _pickup_direction()
		if pickup_move != Vector3.ZERO:
			move = pickup_move

	_set_move(_by_priority(move, zone_move, dodge_move))


## 移動的優先順序：貼到圈邊時回安全區 > 閃落點圈 > 回安全區 > 其他（追擊、繞圈、撿書、閒晃）。
func _by_priority(normal_move: Vector3, zone_move: Vector3, dodge_move: Vector3) -> Vector3:
	if _zone_urgent and zone_move != Vector3.ZERO:
		return zone_move
	if dodge_move != Vector3.ZERO:
		return dodge_move
	if zone_move != Vector3.ZERO:
		return zone_move
	return normal_move


## 冷卻好了：不在射程就衝過去；在射程內就瞄準一小段時間後出手。回傳這一幀要往哪走。
func _update_attack(delta: float, distance: float, toward: Vector3, sideways: Vector3) -> Vector3:
	var slash := _character.slash
	var attack_range := _cfg.slash_max_range * _attack_range_ratio()
	if not slash.is_aiming:
		if distance > attack_range:
			return toward
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max) * _aim_time_scale()
		_aim_error = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * _profile.aim_error

	slash.update_aim(_landing_inside_zone(_predicted_position(distance) + _aim_error))
	_aim_left -= delta
	if _aim_left <= 0.0:
		slash.release()
	return (toward * 0.5 + sideways * 0.5).normalized()


## 預判：目標現在的位置＋他的速度 × 我跳過去要花的時間 × 預判程度。
func _predicted_position(distance: float) -> Vector3:
	var lead_time := _character.slash.lead_time_for(distance)
	var target_velocity := _target.velocity if _target.state == SlimeCharacter.State.FREE else Vector3.ZERO
	return _target.global_position + target_velocity * lead_time * _profile.lead_factor


func _update_target(delta: float) -> void:
	_retarget_left -= delta
	# 目標死了、進了無敵（打不到），或躲進草叢看不到了，就放掉重挑。
	var target_lost := (
		_target == null or not _target.is_alive() or _target.is_invulnerable()
		or not _stealth.can_see(_character, _target)
	)
	if not target_lost and _retarget_left > 0.0:
		return
	_retarget_left = _profile.retarget_interval
	_target = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		# 復活無敵中的人打不到，不當目標。
		if other == _character or not other.is_alive() or other.is_invulnerable():
			continue
		# 躲在草叢裡看不到的人也不當目標。
		if not _stealth.can_see(_character, other):
			continue
		var distance := _character.flat_distance_to(other.global_position)
		if distance < nearest:
			nearest = distance
			_target = other


func _update_strafe(delta: float) -> void:
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_left = randf_range(1.2, 3.0)
		_strafe_sign = -_strafe_sign


## 有人的落點圈罩到我：擲一次骰子決定閃不閃，反應時間過後往圈外跑。不閃就回傳零向量。
func _dodge_direction(delta: float) -> Vector3:
	var threat := _find_threat()
	if threat == null:
		_threat = null
		return Vector3.ZERO
	if threat != _threat:
		_threat = threat
		_will_dodge = randf() < _profile.dodge_chance
		_dodge_delay = _profile.dodge_reaction
	if not _will_dodge:
		return Vector3.ZERO
	_dodge_delay -= delta
	if _dodge_delay > 0.0:
		return Vector3.ZERO
	var away := _character.global_position - threat.slash.cast_target
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	return away.normalized()


func _find_threat() -> SlimeCharacter:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.slash.is_casting():
			continue
		# 對方吃了「變大」，這一下的攻擊圈比較大，要閃遠一點。
		var danger_radius := other.slash.cast_radius() + _cfg.slash_hit_leniency + DODGE_MARGIN
		if _character.flat_distance_to(other.slash.cast_target) < danger_radius:
			return other
	return null


## 這一幀要待在哪個圈裡：平常是 ZONE_LOOKAHEAD 秒後的圈（縮圈中圈邊在移動）；
## 下一圈（白線）快開始縮或正在縮，就是白線（縮圈途中圈一直蓋住白線，待在裡面就不會被掃到）。
func _update_safe_circle() -> void:
	if _zone.has_next and _zone.seconds_until_shrink() <= ZONE_PREMOVE_TIME:
		_safe_center = _zone.next_center
		_safe_radius = _zone.next_radius
	else:
		var later := _zone.match_elapsed() + ZONE_LOOKAHEAD
		_safe_center = _zone.center_at(later)
		_safe_radius = _zone.radius_at(later)
	# 已經貼到圈邊（照現在的圈或幾秒後的圈算都一樣）：回圈內最優先。
	var later_radius := minf(_zone.radius_at(_zone.match_elapsed() + ZONE_LOOKAHEAD), _zone.radius)
	var later_center := _zone.center_at(_zone.match_elapsed() + ZONE_LOOKAHEAD)
	_zone_urgent = not _covers_floor(_zone.center, _zone.radius) and (
		_character.flat_distance_to(later_center) > later_radius - ZONE_URGENT_MARGIN
		or _character.flat_distance_to(_zone.center) > _zone.radius - ZONE_URGENT_MARGIN
	)


## 快出要待的圈（或已經在圈外）：回傳往圓心的方向。還在安全範圍內就回傳零向量。
func _zone_return_direction() -> Vector3:
	# 圈還蓋住整個地板（第一次縮之前）：站哪裡都安全，不用往圓心走。
	if _covers_floor(_safe_center, _safe_radius):
		return Vector3.ZERO
	var from_center := _character.global_position - _safe_center
	from_center.y = 0.0
	var distance := from_center.length()
	var margin := minf(ZONE_RETURN_MARGIN, _safe_radius * ZONE_RETURN_MAX_RATIO)
	if distance < 0.001 or distance <= _safe_radius - margin:
		return Vector3.ZERO
	return -from_center / distance


## 這個圈是不是把整個地板（角色走得到的範圍）都蓋住了。
func _covers_floor(circle_center: Vector3, circle_radius: float) -> bool:
	var limit := _cfg.arena_half_size - _cfg.body_radius
	var far := Vector2(absf(circle_center.x) + limit, absf(circle_center.z) + limit)
	return far.length() <= circle_radius


## 跳斬的落點拉回要待的圈裡（離圈邊至少 ZONE_LANDING_MARGIN）：落地還在圈外就死。
## 只改落點不改目標，靠圈邊的人照樣打（攻擊圈夠大，落點往內拉一點還是砍得到）。
func _landing_inside_zone(point: Vector3) -> Vector3:
	var offset := point - _safe_center
	offset.y = 0.0
	var limit := maxf(_safe_radius - ZONE_LANDING_MARGIN, 0.0)
	if offset.length() <= limit:
		return point
	return _safe_center + offset.limit_length(limit)


## 最近一個「在附近、在安全區內、撿得起來」的東西的方向：自己還沒有的技能書，
## 或身上沒道具時的問號箱。沒有就回傳零向量。
func _pickup_direction() -> Vector3:
	var candidates: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		var pickup := node as BookPickup
		if not _character.inventory.has_book(pickup.book_type):
			candidates.append(pickup)
	if not _character.items.has_item():
		for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
			candidates.append(node as ItemBox)
	var nearest := BOOK_SEEK_DISTANCE
	var direction := Vector3.ZERO
	for pickup in candidates:
		if not _zone.is_inside(pickup.global_position):
			continue
		var offset := pickup.global_position - _character.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > 0.001 and distance < nearest:
			nearest = distance
			direction = offset / distance
	return direction


## 身上有道具就看情況用掉。跟玩家一樣只呼叫 items.use()。
func _use_item_if_useful() -> void:
	var items := _character.items
	if not items.has_item():
		return
	var should_use := false
	match items.held as PowerItem.Type:
		PowerItem.Type.SHIELD:
			should_use = (
				_find_threat() != null or _enemy_aiming_at_me()
				or _nearest_enemy_distance() < SHIELD_NEAR_DISTANCE
			)
		PowerItem.Type.SPRING:
			should_use = (
				_target != null
				and _character.slash.cooldown_left > _cfg.slash_cooldown * SPRING_COOLDOWN_RATIO
				and _character.flat_distance_to(_target.global_position) < _cfg.slash_max_range * SPRING_RANGE_RATIO
			)
		PowerItem.Type.MINE:
			should_use = _being_chased()
		PowerItem.Type.QUAKE:
			should_use = _nearest_enemy_distance(true) < _cfg.quake_radius * QUAKE_RANGE_RATIO
		PowerItem.Type.GROW:
			# 要出手前變大：冷卻好了、目標在出手距離內。
			should_use = (
				_target != null and _character.can_slash()
				and _character.flat_distance_to(_target.global_position) <= _cfg.slash_max_range * _profile.attack_range_ratio
			)
	if should_use:
		items.use()


## 打得到的敵人：活著、不在復活無敵、看得到（草叢）。
func _is_valid_enemy(other: SlimeCharacter) -> bool:
	if other == _character or not other.is_alive() or other.is_invulnerable():
		return false
	return _stealth.can_see(_character, other)


## 最近一個打得到的敵人有多遠（沒有就是 INF）。grounded_only：只算站在地上的（震地推得到的）。
func _nearest_enemy_distance(grounded_only := false) -> float:
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other):
			continue
		if grounded_only and not other.is_grounded():
			continue
		nearest = minf(nearest, _character.flat_distance_to(other.global_position))
	return nearest


## 有敵人正在瞄準我（他放得出來，落點離我夠近）。
func _enemy_aiming_at_me() -> bool:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other) or not other.slash.is_aiming or not other.can_slash():
			continue
		var reach := other.slash_radius() + AIMED_AT_MARGIN
		if _character.flat_distance_to(other.slash.aim_target) < reach:
			return true
	return false


## 被追：附近有敵人正朝我跑過來。
func _being_chased() -> bool:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other) or other.state != SlimeCharacter.State.FREE:
			continue
		var offset := _character.global_position - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < 0.001 or distance > MINE_CHASE_DISTANCE:
			continue
		var closing_speed := other.velocity.dot(offset / distance)
		if closing_speed > _cfg.move_speed * MINE_CHASE_SPEED_RATIO:
			return true
	return false


func _wander_direction() -> Vector3:
	var reached := _character.flat_distance_to(_wander_point) < WANDER_REACH_DISTANCE
	# 閒晃的目的地被縮圈吃掉了也要重挑。
	if reached or not _zone.is_inside(_wander_point):
		_pick_wander_point()
	var offset := _wander_point - _character.global_position
	offset.y = 0.0
	return offset.normalized()


func _pick_wander_point() -> void:
	# 拿到安全區之後，閒晃的目的地只挑圈內的（已經預告了下一圈就挑白線裡的）。
	if _zone != null:
		_wander_point = _zone.random_point_safe(ZONE_RETURN_MARGIN + 1.0)
		return
	var reach := _cfg.arena_half_size * 0.7
	_wander_point = Vector3(randf_range(-reach, reach), 0.0, randf_range(-reach, reach))


## 沒人可打時要去打的木箱：有出問號箱的模式、身上沒道具、放得出跳斬，射程內最近一個立著、在安全區裡的木箱。
func _crate_to_smash() -> Crate:
	if not _cfg.items_enabled() or _character.items.has_item() or not _character.can_slash():
		return null
	var reach := _cfg.slash_max_range * _profile.attack_range_ratio
	var best: Crate = null
	for node in get_tree().get_nodes_in_group(Crate.GROUP):
		var crate := node as Crate
		if not crate.is_standing() or not _zone.is_inside(crate.global_position):
			continue
		var distance := _character.flat_distance_to(crate.global_position)
		if distance < reach:
			reach = distance
			best = crate
	return best


## 瞄木箱的正中間，瞄一小段時間後出手（跟打人一樣的瞄準時間）。
func _aim_at_crate(delta: float, crate: Crate) -> void:
	var slash := _character.slash
	if not slash.is_aiming:
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max)
	slash.update_aim(_landing_inside_zone(crate.global_position))
	_aim_left -= delta
	if _aim_left <= 0.0:
		slash.release()


## 卡住偵測：想走卻幾乎沒動（被木箱、牆、別人卡住），就往隨機側邊走一小段。
func _update_stuck(delta: float) -> void:
	_unstick_left = maxf(_unstick_left - delta, 0.0)
	_stuck_timer += delta
	if _stuck_timer < STUCK_CHECK_TIME:
		return
	var moved := _character.flat_distance_to(_stuck_from)
	if _unstick_left <= 0.0 and _last_move.length() > 0.5 and moved < STUCK_MIN_MOVE:
		var side := Vector3(-_last_move.z, 0.0, _last_move.x) * (1.0 if randf() < 0.5 else -1.0)
		_unstick_direction = (side - _last_move * 0.3).normalized()
		_unstick_left = UNSTICK_TIME
	_stuck_from = _character.global_position
	_stuck_timer = 0.0


## 前面有立著的木箱擋著就往側邊繞（往離箱子中心遠的那一側）；沒擋著就照原方向。
func _steer_around_crates(direction: Vector3) -> Vector3:
	var length := direction.length()
	if length < 0.001:
		return direction
	var forward := direction / length
	var nearest: Crate = null
	var nearest_ahead := INF
	for node in get_tree().get_nodes_in_group(Crate.GROUP):
		var crate := node as Crate
		if not crate.is_standing():
			continue
		var to_crate := crate.global_position - _character.global_position
		to_crate.y = 0.0
		var ahead := to_crate.dot(forward)
		if ahead <= 0.0 or ahead > crate.half_extent() + _cfg.body_radius + CRATE_LOOKAHEAD:
			continue
		# 箱子的對角半徑＋身體半徑：側向距離比這個遠就擦身而過，不用繞。
		var lateral := (to_crate - forward * ahead).length()
		if lateral > crate.half_extent() * sqrt(2.0) + _cfg.body_radius:
			continue
		if ahead < nearest_ahead:
			nearest_ahead = ahead
			nearest = crate
	if nearest == null:
		return direction
	var to_nearest := nearest.global_position - _character.global_position
	var side := Vector3(-forward.z, 0.0, forward.x)
	var side_dot := side.dot(to_nearest)
	# 正對著箱子中心時兩邊一樣，照現在繞圈的方向挑一邊，才不會每幀左右換。
	if absf(side_dot) < 0.05:
		side *= _strafe_sign
	elif side_dot > 0.0:
		side = -side
	return (side + forward * CRATE_STEER_FORWARD).normalized() * length


func _set_move(direction: Vector3) -> void:
	_last_move = direction
	if _unstick_left > 0.0:
		direction = _unstick_direction
	else:
		direction = _steer_around_crates(direction)
	# 場地事件：離開著火的草叢、繞開坑。
	direction = _avoid_stage_hazards(direction)
	# 突然死亡：躲炸彈預告圈。
	direction = _avoid_bombs(direction)
	_character.move_input = Vector2(direction.x, direction.z).limit_length(1.0)


# ---------- 必殺球與三連斬 ----------

## 必殺球出現時，活著的人裡離球最近的這幾個（玩家也算一個）如果是 AI 就去搶；
## 其他 AI 照常打人，不會全部只顧打球。
const ORB_CHASERS := 2
## 離球的正下方不到「最遠射程 × 這個比例」而且放得出跳斬，就瞄球出手。
const ORB_ATTACK_RANGE_RATIO := 0.9
## 冷卻中走到離球的正下方這麼近就停下來等。
const ORB_WAIT_DISTANCE := 1.0
## 身上有三連斬時：出手距離放寬到「最遠射程 × 這個比例」、瞄準時間縮成幾成（積極出手）。
const FINISHER_ATTACK_RANGE_RATIO := 1.0
const FINISHER_AIM_TIME_SCALE := 0.5


## 要不要去搶必殺球：要的話這一幀的移動與出手都在這裡處理完，回傳 true。
func _chase_orb(delta: float, zone_move: Vector3, dodge_move: Vector3) -> bool:
	var orb := _orb_to_chase()
	if orb == null:
		return false
	var to_orb := orb.ground_position() - _character.global_position
	to_orb.y = 0.0
	var distance := to_orb.length()
	var move := Vector3.ZERO
	if _character.can_slash() and distance <= _cfg.slash_max_range * ORB_ATTACK_RANGE_RATIO:
		_aim_at_orb(delta, orb, distance)
	else:
		_character.slash.cancel_aim()
		if distance > ORB_WAIT_DISTANCE:
			move = to_orb / distance
	_set_move(_by_priority(move, zone_move, dodge_move))
	return true


## 場上的必殺球，而且我是離它最近的 ORB_CHASERS 個人之一；不然（或我已經有三連斬）回傳 null。
func _orb_to_chase() -> FinisherOrb:
	if not _character.is_alive() or _character.slash.finisher.is_active():
		return null
	var orb := get_tree().get_first_node_in_group(FinisherOrb.GROUP) as FinisherOrb
	if orb == null or orb.is_broken():
		return null
	var point := orb.ground_position()
	var mine := _character.flat_distance_to(point)
	var closer := 0
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.is_alive():
			continue
		# 一樣近的時候照節點編號排先後，才不會大家一樣近就全部都去搶。
		var theirs := other.flat_distance_to(point)
		if theirs < mine or (is_equal_approx(theirs, mine) and other.get_instance_id() < _character.get_instance_id()):
			closer += 1
	return orb if closer < ORB_CHASERS else null


## 瞄球的正下方（照球飄的速度預判），瞄一小段時間後出手（跟打人一樣的瞄準時間）。
func _aim_at_orb(delta: float, orb: FinisherOrb, distance: float) -> void:
	var slash := _character.slash
	if not slash.is_aiming:
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max)
	slash.update_aim(orb.ground_position() + orb.drift_velocity() * slash.lead_time_for(distance))
	_aim_left -= delta
	if _aim_left <= 0.0:
		slash.release()


## 出手距離的比例：有三連斬時放寬。
func _attack_range_ratio() -> float:
	if _character.slash.finisher.is_active():
		return FINISHER_ATTACK_RANGE_RATIO
	return _profile.attack_range_ratio


## 瞄準時間的倍數：有三連斬時縮短。
func _aim_time_scale() -> float:
	return FINISHER_AIM_TIME_SCALE if _character.slash.finisher.is_active() else 1.0


# ---------- 場地事件（地板塌陷、草叢起火） ----------

## 往前看多遠（公尺，從身體中心算）有危險區（坑、冒煙或燒著的草叢）就轉向。
const HAZARD_LOOKAHEAD := 1.1
## 人在危險區裡時，往外找出口：試幾個方向、每個方向最遠看幾公尺（一步多遠）。
const HAZARD_EXIT_DIRECTIONS := 16
const HAZARD_EXIT_STEP := 0.6
const HAZARD_EXIT_STEPS := 5


## 人站在危險區（冒煙或燒著的草叢）裡：不管原本想去哪，往最近的出口走。
## 要走的方向前面是危險區：往側邊轉（先照現在繞圈的那一邊，每次多轉 45 度），都轉不開就照原方向（坑本身會擋住）。
func _avoid_stage_hazards(direction: Vector3) -> Vector3:
	var here := _character.global_position
	if StageEvents.hazard_at(get_tree(), here, 0.0):
		return _hazard_exit_direction(here)
	var length := direction.length()
	if length < 0.001:
		return direction
	var forward := direction / length
	if not StageEvents.hazard_at(get_tree(), here + forward * HAZARD_LOOKAHEAD, _cfg.body_radius):
		return direction
	for step in [1, -1, 2, -2, 3, -3]:
		var turned := forward.rotated(Vector3.UP, PI * 0.25 * step * _strafe_sign)
		if not StageEvents.hazard_at(get_tree(), here + turned * HAZARD_LOOKAHEAD, _cfg.body_radius):
			return turned * length
	return direction


## 從危險區裡往外最近的出口方向：由近到遠、繞一圈找第一個不在危險區、還在場地裡的點。都找不到就往場地中心走。
func _hazard_exit_direction(here: Vector3) -> Vector3:
	var limit := _cfg.arena_half_size - _cfg.body_radius
	for i in range(1, HAZARD_EXIT_STEPS + 1):
		for k in HAZARD_EXIT_DIRECTIONS:
			var angle := TAU * k / HAZARD_EXIT_DIRECTIONS
			var direction := Vector3(cos(angle), 0.0, sin(angle))
			var point := here + direction * HAZARD_EXIT_STEP * i
			if absf(point.x) > limit or absf(point.z) > limit:
				continue
			if not StageEvents.hazard_at(get_tree(), point, _cfg.body_radius * 0.5):
				return direction
	var to_center := -here
	to_center.y = 0.0
	return to_center.normalized() if to_center.length() > 0.001 else Vector3.RIGHT


# ---------- 突然死亡：躲炸彈 ----------

## 離預告圈邊緣（再加上身體半徑）至少多遠才算安全（公尺）。
const BOMB_DODGE_MARGIN := 0.5
## 要走的方向前面這麼遠是預告圈，就往側邊繞。
const BOMB_LOOKAHEAD := 1.2
## 人在預告圈裡時往外找出口：試幾個方向、一步多遠、最多幾步。
const BOMB_EXIT_DIRECTIONS := 16
const BOMB_EXIT_STEP := 0.6
const BOMB_EXIT_STEPS := 10

## 正在躲的那顆炸彈、反應時間還剩幾秒。
var _bomb_threat: SuddenDeathBomb
var _bomb_react_left := 0.0


## 預告圈罩到自己：反應時間（ai_bomb_dodge_reaction）過後，不管原本想去哪，往最近的安全出口跑（一定躲，不擲骰子）。
## 沒罩到：要走的方向前面是預告圈就往側邊繞。
func _avoid_bombs(direction: Vector3) -> Vector3:
	var here := _character.global_position
	var margin := _cfg.body_radius + BOMB_DODGE_MARGIN
	var bomb := SuddenDeathBomb.danger_at(get_tree(), here, margin)
	if bomb == null:
		_bomb_threat = null
		return _steer_around_bombs(here, direction, margin)
	if bomb != _bomb_threat:
		_bomb_threat = bomb
		_bomb_react_left = _profile.bomb_dodge_reaction
	_bomb_react_left -= get_process_delta_time()
	if _bomb_react_left > 0.0:
		return direction
	return _bomb_exit_direction(here, bomb, margin)


func _steer_around_bombs(here: Vector3, direction: Vector3, margin: float) -> Vector3:
	var length := direction.length()
	if length < 0.001:
		return direction
	var forward := direction / length
	if SuddenDeathBomb.danger_at(get_tree(), here + forward * BOMB_LOOKAHEAD, margin) == null:
		return direction
	for step in [1, -1, 2, -2, 3, -3]:
		var turned := forward.rotated(Vector3.UP, PI * 0.25 * step * _strafe_sign)
		if SuddenDeathBomb.danger_at(get_tree(), here + turned * BOMB_LOOKAHEAD, margin) == null:
			return turned * length
	return Vector3.ZERO


## 由近到遠、繞一圈找第一個不在任何預告圈裡、還在安全區與場地裡的點，往那裡走。都找不到就直直離開這顆炸彈。
func _bomb_exit_direction(here: Vector3, bomb: SuddenDeathBomb, margin: float) -> Vector3:
	var limit := _cfg.arena_half_size - _cfg.body_radius
	for i in range(1, BOMB_EXIT_STEPS + 1):
		for k in BOMB_EXIT_DIRECTIONS:
			var angle := TAU * k / BOMB_EXIT_DIRECTIONS
			var exit_direction := Vector3(cos(angle), 0.0, sin(angle))
			var point := here + exit_direction * BOMB_EXIT_STEP * i
			if absf(point.x) > limit or absf(point.z) > limit or not _zone.is_inside(point):
				continue
			if SuddenDeathBomb.danger_at(get_tree(), point, margin) != null:
				continue
			return exit_direction
	var away := here - bomb.global_position
	away.y = 0.0
	return away.normalized() if away.length() > 0.001 else Vector3.RIGHT
