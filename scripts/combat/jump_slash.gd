class_name JumpSlash
extends Node
## 跳斬：瞄準 → 蓄勢 → 滯空飛行 → 落地攻擊 → 硬直。
## 玩家與 AI 都只呼叫 begin_aim / update_aim / release，後面流程完全一樣。
## 技能書會改變這裡的行為：瞬發（蓄勢與滯空變短）、二段與連鎖（免冷卻的額外出手）。
## 必殺「三連斬」（finisher，打破必殺球拿到）：接下來幾下不進冷卻、攻擊圈放大。

## 落點離自己這麼近就不轉向（原地跳）。
const FACE_MIN_DISTANCE := 0.2
## 起跳曲線的次方，越大起跳越爆發（一開始就衝很快）。
const RISE_POWER := 4.0
## 頂端停頓結束時，高度沉到最高點的幾成（停頓中微微下沉）。
const HANG_SAG := 0.94
## 頂端停頓結束時，水平已經飛完的比例；剩下的在砸下時加速走完，斜斜撲向落點（不是垂直砸）。
const HANG_TRAVEL := 0.62
## 下墜曲線的次方，越大砸得越猛。
const FALL_POWER := 2.2
## 下墜一開始就帶的速度占比（0 = 從靜止開始掉，會覺得慢；越大一離開頂端就往下衝）。
const FALL_KICK := 0.35
## 瞬發跳斬（貼地衝刺）沿用舊曲線：上升占比、下墜次方。
const INSTANT_RISE_RATIO := 0.58
const INSTANT_FALL_POWER := 2.4

## 還沒回來的格子加起來還要幾秒（一格回來要 FighterStats.slash_charge_time 秒，一格一格回）。
## 只有一格時就是原本的冷卻秒數；歸零＝全部回滿。
var cooldown_left := 0.0
var is_aiming := false
## 瞄準中的落點（已經限制在射程與場地內）。
var aim_target := Vector3.ZERO
## 放開後鎖定的落點。
var cast_target := Vector3.ZERO

var _character: SlimeCharacter
var _cfg: GameConfig
var _cast_start := Vector3.ZERO
var _cast_time := 0.0
var _windup_time := 0.0
var _air_time := 0.0
var _jump_height := 0.0
## 這一下的攻擊圈半徑（出手當下決定；「變大」中途結束也不會縮）。
var _cast_radius := 0.0
## 這一下不打圓圈的話打哪塊地（矛兵的長條，出手當下決定）；圓圈是 null。
var _cast_area: MoveArea
## 這一下是不是瞬發跳斬（出手當下有那本書）。
var _cast_instant := false
## 接下來幾下跳斬不用等（戰鼓）：不花格子，也不用掉額外出手。
var free_left := 0
## 有一次免冷卻的額外出手可以用（二段跳斬的第二下、連鎖跳斬擊殺後的下一下）。
var _followup_ready := false
## 跳斬預存：還剩幾秒有效、落點相對於自己的位移。
var _buffer_left := 0.0
var _buffered_offset := Vector3.ZERO
## 這一下用掉的是額外出手（不是冷卻好的那一下）。
var _cast_is_followup := false
## 這一下是三連斬（出手當下身上有三連斬）。落地後到下一次出手前都保留，給落地特效判斷。
var _cast_is_finisher := false
## 這一下花掉了一格（不是額外出手、不是三連斬）。實驗規則「連斬」：這種出手打中人才還一格。
var _cast_used_charge := false
## 這一下的曲線：上升到滯空的幾成、頂端停頓到幾成結束、是不是樣張「重摔」那組曲線（SlashStyle，出手當下決定）。
var _rise_ratio := 0.0
var _hang_end_ratio := 0.0
var _cast_heavy := false
## 這一下落地後硬直幾秒。
var _recovery_time := 0.0
## 樣張「蓄力」：瞄準按住了幾秒（只有本機玩家、放得出來的時候才累計）；這一下出手時蓄了幾成（0～1）。
var _charge_time := 0.0
var _cast_charge := 0.0

## 必殺「三連斬」的狀態（剩幾斬、剩幾秒），在 _ready 建。
var finisher: Finisher


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "JumpSlash 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	assert(
		_cfg.slash_rise_ratio < _cfg.slash_hang_end_ratio,
		"slash_rise_ratio 必須小於 slash_hang_end_ratio（起跳要在停頓結束前完成）"
	)
	_rise_ratio = _cfg.slash_rise_ratio
	_hang_end_ratio = _cfg.slash_hang_end_ratio
	_recovery_time = _cfg.slash_recovery_time
	finisher = Finisher.new()
	finisher.name = "Finisher"
	add_child(finisher)


## 接下來 count 下跳斬不用等；已經有的話重新算，不疊加。
func grant_free(count: int) -> void:
	free_left = maxi(free_left, count)


## 現在放得出來：冷卻好了、手上有一次免冷卻的額外出手，或是身上有三連斬。
func is_ready() -> bool:
	return ready_in() <= 0.0 or _followup_ready or finisher.is_active() or free_left > 0


## 再過幾秒手上才有一格可以跳（0 = 現在就有）。只有一格時等於 cooldown_left。
func ready_in() -> float:
	return maxf(cooldown_left - float(_character.stats.slash_charges - 1) * _character.stats.slash_charge_time, 0.0)


## 手上現在有幾格（HUD 用）。
func charges() -> int:
	return maxi(_character.stats.slash_charges - ceili(cooldown_left / _character.stats.slash_charge_time), 0)


## 正在回的那一格回了幾成（0～1；全部回滿時是 1。HUD 用）。
func charge_progress() -> float:
	if cooldown_left <= 0.0:
		return 1.0
	var charge_time := _character.stats.slash_charge_time
	var left := fmod(cooldown_left, charge_time)
	return 1.0 - (left if left > 0.0 else charge_time) / charge_time


## 手上有一次免冷卻的額外出手（HUD 用）。
func has_followup() -> bool:
	return _followup_ready


## 目前這一下的攻擊圈半徑（落點圈、落地震波、AI 閃避用）。
func cast_radius() -> float:
	return _cast_radius


## 目前這一下落地會打到的那塊地；null 就是照 cast_radius 的圓圈。
func cast_area() -> MoveArea:
	return _cast_area


## 下一下出手時的攻擊圈半徑：「變大」放大、三連斬再放大（瞄準圈、出手時都用這個）。
func next_cast_radius() -> float:
	var radius := _character.slash_radius()
	if finisher.is_active():
		radius *= _cfg.finisher_radius_scale
	return radius * (1.0 + SlashStyle.CHARGE_RADIUS * charge_ratio())


## 樣張「蓄力」：現在蓄了幾成（0～1；沒在蓄就是 0）。
func charge_ratio() -> float:
	return clampf((_charge_time - SlashStyle.CHARGE_DELAY) / SlashStyle.CHARGE_FULL, 0.0, 1.0)


## 最近一次出手蓄了幾成（落地特效用；下一次出手才會變）。
func cast_charge() -> float:
	return _cast_charge


## 現在最遠能跳多遠：蓄力會變遠。
func aim_range() -> float:
	return _character.stats.slash_range * (1.0 + SlashStyle.CHARGE_RANGE * charge_ratio())


## 蓄力中跑速剩幾成（沒在蓄就是 1）。
func charge_move_scale() -> float:
	return lerpf(1.0, SlashStyle.CHARGE_MOVE, clampf(charge_ratio() * 3.0, 0.0, 1.0))


## 最近一次出手用的是樣張「重摔」那組節奏（外觀配動作用）。
func is_heavy_cast() -> bool:
	return _cast_heavy


## 滯空中現在是哪一段：0 上升、1 頂端停頓、2 往下砸。
func air_phase() -> int:
	var ratio := air_progress()
	if ratio < _rise_ratio:
		return 0
	return 1 if ratio < _hang_end_ratio else 2


## 他是從哪裡打過來的：這一跳的起跳點；沒在跳就是現在站的地方。
func came_from() -> Vector3:
	return _cast_start if _in_own_jump() else _character.global_position


## 落地後過了幾秒（不在落地硬直裡就是 0）。
func recovery_elapsed() -> float:
	return _cast_time if _character.state == SlimeCharacter.State.RECOVERY else 0.0


func recovery_time() -> float:
	return _recovery_time


## 最近一次出手是三連斬（落地特效、測試用；下一次出手才會變）。
func last_cast_was_finisher() -> bool:
	return _cast_is_finisher


## 目前這一下是瞬發跳斬（外觀用：不翻滾、身體前傾）。
func is_instant_cast() -> bool:
	return _cast_instant


func tick_cooldown(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	_tick_charge(delta)
	_tick_buffer(delta)
	# 三連斬的倒數跟冷卻一起走（被定格時一起停）。
	finisher.tick(delta)


## 已經放開、還沒落地（蓄勢或滯空中）。
func is_casting() -> bool:
	return _character.state in [SlimeCharacter.State.WINDUP, SlimeCharacter.State.AIRBORNE]


## 從放開到落地的進度 0～1（落點圈用）。
func cast_progress() -> float:
	var total := _windup_time + _air_time
	if total <= 0.0:
		return 1.0
	var elapsed := _cast_time
	if _character.state == SlimeCharacter.State.AIRBORNE:
		elapsed += _windup_time
	return clampf(elapsed / total, 0.0, 1.0)


## 這一下的蓄勢總共幾秒、還有幾秒落地（外觀配動作用）。
func windup_time() -> float:
	return _windup_time


func air_time_left() -> float:
	return maxf(_air_time - _cast_time, 0.0)


## 滯空進度 0～1。
func air_progress() -> float:
	if _air_time <= 0.0:
		return 1.0
	return clampf(_cast_time / _air_time, 0.0, 1.0)


## 滯空中、還在上升或頂端停頓（還沒開始往下砸）。只有這段會跟別人空中互撞；
## 往下砸的那段照落地圈的規則（落地圈打中空中的人、同一刻落地互相打到），原地晚一拍跳才躲不掉。
func is_rising() -> bool:
	if _character.state != SlimeCharacter.State.AIRBORNE:
		return false
	var fall_start := INSTANT_RISE_RATIO if _cast_instant else _hang_end_ratio
	return air_progress() < fall_start


## 空中互撞一樣大：不扣血、彈回這一下的起跳點。冷卻在出手時已經扣了，不退。
func bounce_home() -> void:
	var offset := _cast_start - _character.global_position
	offset.y = 0.0
	_character.push_away(offset, offset.length())


## 從 origin 跳到 distance 公尺外，蓄勢加滯空總共幾秒（AI 預判用）。
func lead_time_for(distance: float) -> float:
	var instant := _has_instant_book()
	return _windup_time_for(instant) + _air_time_for(distance, instant)


func begin_aim() -> void:
	if not _character.can_act():
		return
	is_aiming = true
	aim_target = _character.global_position


func update_aim(world_point: Vector3) -> void:
	if not is_aiming:
		return
	aim_target = clamp_target(world_point)


func cancel_aim() -> void:
	is_aiming = false
	_charge_time = 0.0


## 成名技的跳躍落地也用跳斬的落地特效：告訴特效這一圈多大。
func show_landing(radius: float) -> void:
	_cast_radius = radius
	_cast_is_finisher = false


## 放開：冷卻好了就施放，回傳是否真的跳出去。
## 本機玩家放開時差一點點才能跳（冷卻快好、剛落地、無敵快結束）就先記住，slash_input_buffer 秒內一能跳就自動跳（tick_cooldown 裡）。
func release() -> bool:
	if not is_aiming:
		return false
	return release_toward(aim_target - _character.global_position)


## 往 offset（相對於自己的位移）跳，不用先進瞄準：按下去到放開不到一幀、或還在上一跳與落地硬直裡就放開，
## 這一下照樣算數（2026-12-22：以前這兩種情況會直接被吃掉，多米說出招不靈敏）。回傳有沒有當場跳出去。
func release_toward(offset: Vector3) -> bool:
	is_aiming = false
	_buffer_left = 0.0
	if _character.can_slash():
		_start_cast(_character.global_position + offset)
		return true
	_charge_time = 0.0
	if _can_buffer():
		_buffer_left = _cfg.slash_input_buffer
		_buffered_offset = offset
	elif _character.can_act() or _in_own_jump():
		GameEvents.slash_denied.emit(_character)
	return false


## 有沒有預存的跳斬在等。
func has_buffered_cast() -> bool:
	return _buffer_left > 0.0


func _can_buffer() -> bool:
	var window := _cfg.slash_input_buffer
	if not _character.is_local_player or window <= 0.0 or _character.controls_locked:
		return false
	if not _character.state in [SlimeCharacter.State.FREE, SlimeCharacter.State.STUNNED, SlimeCharacter.State.PLAYER_SKILL] and not _in_own_jump():
		return false
	if _character.state != SlimeCharacter.State.RECOVERY and _in_own_jump() and _double_after_landing():
		return true
	# 連斬：這一跳還沒落地就先按下一跳，先記著。打中了落地就接著跳；打空的話落地後等不到，照常作廢。
	if _cfg.exp_chain_on_hit and is_casting():
		return true
	return (is_ready() or ready_in() <= window) and _character.invuln_left <= window


## 自己這一跳還沒結束（蓄勢、滯空、落地硬直）。
func _in_own_jump() -> bool:
	return is_casting() or _character.state == SlimeCharacter.State.RECOVERY


## 這一跳落地後會送一次免冷卻的第二跳（二段跳斬的書）。
func _double_after_landing() -> bool:
	return _character.inventory.has_book(SkillBook.Type.DOUBLE) and not _cast_is_followup and not _cast_is_finisher


## 預存的跳斬：一能跳就跳（落點照放開時相對於自己的方向與距離），時間到還不能跳才算作廢。
func _tick_buffer(delta: float) -> void:
	if _buffer_left <= 0.0:
		return
	if _character.can_slash():
		_buffer_left = 0.0
		_start_cast(_character.global_position + _buffered_offset)
		return
	# 自己這一跳還沒結束就先按了下一跳：等到能動才開始倒數。
	if _in_own_jump():
		return
	_buffer_left -= delta
	if _buffer_left <= 0.0:
		_buffer_left = 0.0
		GameEvents.slash_denied.emit(_character)


## 被打斷（受擊、眩暈）。
func interrupt() -> void:
	is_aiming = false
	_buffer_left = 0.0
	_charge_time = 0.0


## 樣張「蓄力」：本機玩家瞄準按著、而且現在放得出來，才累計。
func _tick_charge(delta: float) -> void:
	if not SlashStyle.charging() or not _character.is_local_player or not is_aiming or not _character.can_slash():
		_charge_time = 0.0
		return
	_charge_time += delta


## 復活時恢復基礎跳斬（三連斬死掉時已經沒了，這裡再確認一次）。
func reset() -> void:
	is_aiming = false
	_buffer_left = 0.0
	_charge_time = 0.0
	cooldown_left = 0.0
	free_left = 0
	_followup_ready = false
	_cast_is_finisher = false
	finisher.clear(Finisher.EndReason.DEATH)


## 把落點限制在最遠射程與場地範圍內；落在石頭裡就推到旁邊（飛過去可以，不能停在裡面）。
func clamp_target(world_point: Vector3) -> Vector3:
	var origin := _character.global_position
	var offset := world_point - origin
	offset.y = 0.0
	offset = offset.limit_length(aim_range())
	return ArenaObstacles.settle(ArenaBounds.clamp_point(origin + offset, _character.solid_radius()), _character.solid_radius())


## 蓄勢、飛行、硬直三段的推進，由角色每幀呼叫。
func update_cast(delta: float) -> void:
	_cast_time += delta
	match _character.state:
		SlimeCharacter.State.WINDUP:
			if _cast_time >= _windup_time:
				_cast_time -= _windup_time
				_character.state = SlimeCharacter.State.AIRBORNE
				GameEvents.slash_jumped.emit(_character)
		SlimeCharacter.State.AIRBORNE:
			var ratio := air_progress()
			var shape := Vector3(_rise_ratio, _hang_end_ratio, float(_cast_heavy))
			_character.global_position = _cast_start.lerp(cast_target, _travel_curve(ratio, _cast_instant, shape))
			_character.visual_height = _jump_height * _height_curve(ratio, _cast_instant, shape)
			if ratio >= 1.0:
				_land()
			else:
				_check_air_clash()
		SlimeCharacter.State.RECOVERY:
			if _cast_time >= _recovery_time:
				_character.state = SlimeCharacter.State.FREE


func _start_cast(target: Vector3) -> void:
	# 蓄力的遠近、圈的大小都照放開這一刻蓄了幾成算，算完才歸零。
	_cast_charge = charge_ratio()
	cast_target = clamp_target(target)
	_cast_start = _character.global_position
	var offset := cast_target - _cast_start
	var distance := offset.length()
	_cast_instant = _has_instant_book()
	_cast_radius = next_cast_radius()
	_charge_time = 0.0
	_windup_time = _windup_time_for(_cast_instant)
	if _cast_charge > 0.0 and not _cast_instant:
		_windup_time = lerpf(_windup_time, SlashStyle.CHARGE_WINDUP, _cast_charge)
	_air_time = _air_time_for(distance, _cast_instant)
	_jump_height = _jump_height_for(distance, _cast_instant) * (1.0 + SlashStyle.CHARGE_HEIGHT * _cast_charge)
	var shape := _shape_for(distance, _cast_instant)
	_rise_ratio = shape.x
	_hang_end_ratio = shape.y
	_cast_heavy = shape.z > 0.5
	_recovery_time = SlashStyle.RECOVERY if _cast_heavy else _cfg.slash_recovery_time
	if _character.kind != null:
		_recovery_time *= _character.kind.recovery_scale()
	_cast_time = 0.0
	# 三連斬：先記下冷卻與額外出手，下面照常算完再還原（這一下不進冷卻、不用掉額外出手），用掉一斬。
	_cast_is_finisher = finisher.is_active()
	var is_free := not _cast_is_finisher and free_left > 0
	var kept_cooldown := cooldown_left
	var kept_followup := _followup_ready
	# 手上有格子就花一格（那一格開始回）；沒有格子代表用掉的是額外那一次，冷卻不動。
	# 存兩格時先用額外那一次：打中會還格子，手上幾乎都有格子，先花格子的話額外那一次永遠用不到（「連鎖」整張卡就沒有作用）。
	_cast_is_followup = ready_in() > 0.0 or (_followup_ready and _character.stats.slash_charges > 1)
	_followup_ready = false
	if not _cast_is_followup:
		cooldown_left += _character.stats.slash_charge_time
	if _cast_is_finisher or is_free:
		cooldown_left = kept_cooldown
		_followup_ready = kept_followup
		_cast_is_followup = false
	if _cast_is_finisher:
		finisher.consume()
	elif is_free:
		free_left -= 1
	_cast_used_charge = not _cast_is_followup and not _cast_is_finisher and not is_free
	_character.velocity = Vector3.ZERO
	if distance > FACE_MIN_DISTANCE:
		_character.facing = offset / distance
	_cast_area = _character.kind.landing_area(cast_target) if _character.kind != null else null
	_character.state = SlimeCharacter.State.WINDUP
	GameEvents.slash_started.emit(_character, cast_target)
	_character.perks.on_takeoff(_cast_start, cast_target)


func _land() -> void:
	_character.global_position = cast_target
	_character.visual_height = 0.0
	_character.state = SlimeCharacter.State.RECOVERY
	_cast_time = 0.0
	# 同一刻落地的人要互相都打得到：這一幀所有落地的人先全部落地，這一幀最後才一起結算。
	# （直接結算的話，先算到的人會把同一幀還沒算到的人當成空中的人打下來，變成看排列順序決定誰贏。）
	_resolve_landing.call_deferred()


func _resolve_landing() -> void:
	# 蓄力：打飛比較遠（傷害不加）；沒蓄力就照原本的距離（-1）。
	var knock := _cfg.knockback_distance * (1.0 + SlashStyle.CHARGE_KNOCK * _cast_charge) if _cast_charge > 0.0 else -1.0
	var result: DamageSystem.AttackResult = null
	if _character.kind != null:
		result = _character.kind.land_attack(cast_target, _cast_radius, _character.stats.slash_damage, knock)
	if result == null:
		result = DamageSystem.circle_attack(
			_character, cast_target, _cast_radius, _character.stats.slash_damage, knock
		)
	var books := _character.inventory
	# 二段跳斬：冷卻好的那一下落地後，送一次額外出手（額外那一下、三連斬那幾下都不再送）。
	if books.has_book(SkillBook.Type.DOUBLE) and not _cast_is_followup and not _cast_is_finisher:
		_followup_ready = true
	# 實驗規則「連斬」：花了一格的這一下有打中人，那一格還回來（拿了牌「超大一跳」的不還）。
	if _cfg.exp_chain_on_hit and _cast_used_charge and not result.victims.is_empty() and _character.perks.refunds_hit():
		cooldown_left = maxf(cooldown_left - _character.stats.slash_charge_time, 0.0)
	# 連鎖：這一下有打倒人，跳斬次數全部補滿（上面打中只還一次）。
	if books.has_book(SkillBook.Type.CHAIN) and result.kills > 0:
		cooldown_left = 0.0
	GameEvents.slash_landed.emit(_character, cast_target, result.victims, result.kills)
	_character.perks.on_landed(cast_target, result.victims)


## 跟另一隻還在上升的跳斬撞到就處理互撞。一對只會處理一次：處理完一樣大的兩隻都離開滯空，
## 一大一小時小的離開滯空，之後都不會再被當成互撞對象。
func _check_air_clash() -> void:
	if not is_rising():
		return
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _character.is_foe(other) or not other.slash.is_rising():
			continue
		if not _touches_in_air(other):
			continue
		_clash_with(other)
		return


func _touches_in_air(other: SlimeCharacter) -> bool:
	var reach := _character.current_body_radius() + other.current_body_radius()
	if _character.flat_distance_to(other.global_position) >= reach:
		return false
	return absf(_character.visual_height - other.visual_height) < _cfg.air_clash_height_gap


func _clash_with(other: SlimeCharacter) -> void:
	var at := (_character.global_position + other.global_position) * 0.5
	at.y = (_character.visual_height + other.visual_height) * 0.5
	GameEvents.air_clashed.emit(_character, other, at)
	var mine_big := _character.items.is_grown()
	var other_big := other.items.is_grown()
	if mine_big == other_big:
		bounce_home()
		other.slash.bounce_home()
		return
	var big := _character if mine_big else other
	var small := other if mine_big else _character
	var away := small.global_position - big.global_position
	away.y = 0.0
	if away.length() < 0.001:
		away = -small.facing
	small.push_away(away, _cfg.air_clash_fling_distance)


func _has_instant_book() -> bool:
	return _character.inventory.has_book(SkillBook.Type.INSTANT)


## 現在按下去，要蹲幾秒才離地（震波要提早這麼多秒起跳）。
func next_windup_time() -> float:
	return _windup_time_for(_has_instant_book())


## 有的對手跳得比較慢或比較快（EnemyKind.cast_pace）；一般人是 1。
func _pace() -> float:
	return _character.kind.cast_pace() if _character.kind != null else 1.0


func _windup_time_for(instant: bool) -> float:
	if instant:
		return _cfg.instant_windup_time * _pace()
	return (SlashStyle.WINDUP if SlashStyle.heavy() else _cfg.slash_windup_time) * _pace()


func _air_time_for(distance: float, instant: bool) -> float:
	if instant:
		return (_cfg.instant_air_time_base + distance * _cfg.instant_air_time_per_unit) * _pace()
	if SlashStyle.heavy():
		return SlashStyle.air_time(distance) * _pace()
	return (_cfg.slash_air_time_base + distance * _cfg.slash_air_time_per_unit) * _pace()


## 跳 distance 公尺這一下的曲線：x 上升到滯空的幾成、y 頂端停頓到幾成結束、z 是 1 就用樣張「重摔」那組曲線。
func _shape_for(distance: float, instant: bool) -> Vector3:
	if instant or not SlashStyle.heavy():
		return Vector3(_cfg.slash_rise_ratio, _cfg.slash_hang_end_ratio, 0.0)
	var total := SlashStyle.air_time(distance)
	var rise := SlashStyle.rise_time(distance)
	return Vector3(rise / total, (rise + SlashStyle.HANG) / total, 1.0)


## 瞄準預覽用：照身上現在的書，從 start 跳到 target，滯空進度 ratio（0～1）時人在哪。
## y 是身體底部離地的高度（跟 visual_height 一樣），算法跟真的跳出去完全相同。
func preview_point(start: Vector3, target: Vector3, ratio: float) -> Vector3:
	var instant := _has_instant_book()
	var offset := target - start
	offset.y = 0.0
	var shape := _shape_for(offset.length(), instant)
	var point := start.lerp(target, _travel_curve(ratio, instant, shape))
	point.y = _jump_height_for(offset.length(), instant) * _height_curve(ratio, instant, shape)
	return point


func _jump_height_for(distance: float, instant: bool) -> float:
	if instant:
		return _cfg.instant_jump_height
	return _cfg.slash_jump_height_base + distance * _cfg.slash_jump_height_per_unit


## 高度曲線 0→1→0：爆發起跳 → 頂端停頓（微微下沉） → 越掉越快砸下。
## 刻意不照真實物理（真實是左右對稱的拋物線），要的是蓄力砸地的力量感。
func _height_curve(ratio: float, instant: bool, shape: Vector3) -> float:
	if instant:
		return _instant_height_curve(ratio)
	var rise := shape.x
	var hang_end := shape.y
	if shape.z > 0.5:
		return _heavy_height_curve(ratio, rise, hang_end)
	if ratio < rise:
		return 1.0 - pow(1.0 - ratio / rise, RISE_POWER)
	if ratio < hang_end:
		var t := (ratio - rise) / (hang_end - rise)
		return 1.0 - (1.0 - HANG_SAG) * smoothstep(0.0, 1.0, t)
	var down := (ratio - hang_end) / (1.0 - hang_end)
	var fallen := FALL_KICK * down + (1.0 - FALL_KICK) * pow(down, FALL_POWER)
	return HANG_SAG * (1.0 - fallen)


## 水平進度 0→1：起跳到停頓一路等速往前飛，砸下時水平也加速，整段是直接撲過去。
func _travel_curve(ratio: float, instant: bool, shape: Vector3) -> float:
	if instant:
		return ratio
	var hang_end := shape.y
	if shape.z > 0.5:
		return _heavy_travel_curve(ratio, shape.x, hang_end)
	if ratio < hang_end:
		return HANG_TRAVEL * ratio / hang_end
	return lerpf(HANG_TRAVEL, 1.0, (ratio - hang_end) / (1.0 - hang_end))


## 瞬發跳斬的舊曲線：前段減速上升，後段加速落下。
func _instant_height_curve(ratio: float) -> float:
	if ratio < INSTANT_RISE_RATIO:
		var up := ratio / INSTANT_RISE_RATIO
		return 1.0 - (1.0 - up) * (1.0 - up)
	var down := (ratio - INSTANT_RISE_RATIO) / (1.0 - INSTANT_RISE_RATIO)
	return 1.0 - pow(down, INSTANT_FALL_POWER)


## 樣張「重摔」的高度曲線 0→1→0：上升看得到（不是一瞬間彈上去）→ 頂端停一下 → 一開始慢、越掉越快砸下。
func _heavy_height_curve(ratio: float, rise: float, hang_end: float) -> float:
	if ratio < rise:
		return 1.0 - pow(1.0 - ratio / rise, SlashStyle.RISE_POWER)
	if ratio < hang_end:
		var t := (ratio - rise) / (hang_end - rise)
		return 1.0 - (1.0 - SlashStyle.HANG_SAG) * smoothstep(0.0, 1.0, t)
	var down := (ratio - hang_end) / (1.0 - hang_end)
	var fallen := SlashStyle.FALL_KICK * down + (1.0 - SlashStyle.FALL_KICK) * pow(down, SlashStyle.FALL_POWER)
	return SlashStyle.HANG_SAG * (1.0 - fallen)


## 樣張「重摔」的水平進度 0→1：上升時往前飛、頂端幾乎停住、砸下時斜斜撲向落點。
func _heavy_travel_curve(ratio: float, rise: float, hang_end: float) -> float:
	if ratio < rise:
		return SlashStyle.RISE_TRAVEL * ratio / rise
	if ratio < hang_end:
		return lerpf(SlashStyle.RISE_TRAVEL, SlashStyle.HANG_TRAVEL, (ratio - rise) / (hang_end - rise))
	var down := (ratio - hang_end) / (1.0 - hang_end)
	return lerpf(SlashStyle.HANG_TRAVEL, 1.0, pow(down, 1.5))
