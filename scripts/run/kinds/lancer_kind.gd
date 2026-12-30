extends EnemyKind
## 矛兵：兩種跳法輪著用。招牌是「刺」：跳得遠，落地往前刺一條線，不打圓圈；刺完硬直是一般人的兩倍，從旁邊繞過去打他。
## 刺完要等 stab_wait 秒才能再刺，中間用一般的跳斬（圓圈、平常的距離與硬直，比別人輕）。多米 2026-12-30：每個角色都要有原本的跳斬。
## 刺的判定、紅色警示、電腦閃避都看 JumpSlash.cast_area() 那一塊地（這裡的 landing_area 算的）；一般跳斬那一下 cast_area 是 null，全部照圓圈。
## 換跳法只在站著、沒在瞄準的時候換（改 stats 的距離與圈），所以一下跳斬從瞄準到收招都是同一種。

const SPEED := 0.95
const RANGE := 9.5
const DAMAGE := 50
const CHARGES := 1
const CHARGE_TIME := 1.9
## 刺出去的線：從落點往跳的方向，多長、多寬。
const LENGTH := 4.0
const WIDTH := 1.5
## 他沒有圓圈：半徑給到看不見，落點圈、落地震波、打木箱都跟著縮成一點（0 的話圈的縮放會壞）。
const NO_RING := 0.01
## 一般人原地跳從起跳到落地是 0.59 秒，慢這一點點，警示才一定有 0.6 秒。
const PACE := 1.05
const RECOVERY := 2.0
## 電腦瞄準：落在目標前面幾公尺，讓他在線的中間；最少往前跳幾公尺（才有方向）。
const AIM_SHORT := 2.0
const AIM_LEAST := 0.3
## 刺完隔幾秒才能再刺；中間的一般跳斬只有刺的幾成痛。這一站本來就打折（EnemyKind.station_scale）的話，
## 兩個折扣取比較低的那一個、不相乘：站上打 6 折以下，一般跳斬就跟刺一樣痛。
const STAB_WAIT := 8.0
const SLASH_SCALE := 0.6

## 測試把它設成 0 就每一下都是刺。
var stab_wait := STAB_WAIT

var _stab_left := 0.0
## 現在這一下（或下一下）是不是刺。
var _stabbing := true
var _slash_range := 0.0
var _slash_radius := 0.0


func begin() -> void:
	var stats := character.stats
	_slash_range = stats.slash_range
	_slash_radius = stats.slash_radius
	stats.move_speed *= SPEED
	stats.slash_range = RANGE
	stats.slash_radius = NO_RING
	stats.slash_damage = DAMAGE
	stats.slash_charges = CHARGES
	stats.slash_charge_time = CHARGE_TIME
	add_child(LaneMark.new(character))
	GameEvents.slash_landed.connect(_on_slash_landed)


func is_stabbing() -> bool:
	return _stabbing


func _process(delta: float) -> void:
	_stab_left = maxf(_stab_left - delta, 0.0)
	if character.state != SlimeCharacter.State.FREE or character.slash.is_aiming:
		return
	var stab := _stab_left <= 0.0
	if stab == _stabbing:
		return
	_stabbing = stab
	character.stats.slash_range = RANGE if stab else _slash_range
	character.stats.slash_radius = NO_RING if stab else _slash_radius


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, _victims: Array, _kills: int) -> void:
	if attacker == character and _stabbing:
		_stab_left = stab_wait


func cast_pace() -> float:
	return PACE if _stabbing else 1.0


func recovery_scale() -> float:
	return RECOVERY if _stabbing else 1.0


func aim_point(point: Vector3) -> Vector3:
	if not _stabbing:
		return point
	var offset := point - character.global_position
	offset.y = 0.0
	return character.global_position + offset.normalized() * maxf(offset.length() - AIM_SHORT, AIM_LEAST)


## 碰到圍牆就只到牆邊。
func landing_area(target: Vector3) -> MoveArea:
	if not _stabbing:
		return null
	var at := Vector3(target.x, 0.0, target.z)
	var toward := character.facing
	return MoveArea.lane(at, toward, minf(LENGTH, ArenaBounds.distance_to_wall(at, toward, 0.0)), WIDTH)


## 打線上的每一個人，往刺的方向打飛。規矩跟圓圈一樣（DamageSystem.circle_attack）：同隊、無敵的打不到，
## 飛在空中的打得到，被盾擋下就彈開，手上的牌照算（move_attack 裡）。
func land_attack(center: Vector3, radius: float, damage: int, knock: float) -> DamageSystem.AttackResult:
	var cfg := Cfg.data
	var area := character.slash.cast_area()
	if area == null:
		return DamageSystem.circle_attack(character, center, radius, roundi(damage * minf(SLASH_SCALE / station_scale, 1.0)), knock)
	var result := DamageSystem.AttackResult.new()
	var blocked_by: SlimeCharacter = null
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var victim := node as SlimeCharacter
		if not character.is_foe(victim) or not victim.is_alive() or victim.is_invulnerable():
			continue
		if not area.contains(victim.global_position, cfg.slash_hit_leniency + victim.extra_radius()):
			continue
		if not DamageSystem.move_attack(character, victim, damage, area.direction, cfg.knockback_distance if knock < 0.0 else knock):
			blocked_by = victim
			continue
		result.victims.append(victim)
		if not victim.is_alive():
			result.kills += 1
	DamageSystem._bounce_off_shield(character, blocked_by)
	return result


## 地上的長條：跳的時候是紅色警示（跟菁英的長條同一種畫法），落地那一下一道鐵白的刺。
class LaneMark:
	extends EliteVfx

	## 刺出去的那一道光留幾秒。
	const STAB_TIME := 0.16
	const STAB_HEIGHT := 0.9

	func _init(owner_character: SlimeCharacter) -> void:
		name = "LaneMark"
		_character = owner_character

	func _process(_delta: float) -> void:
		_draw.clear_surfaces()
		var slash := _character.slash
		var area := slash.cast_area()
		if area == null:
			return
		var stabbing := _character.state == SlimeCharacter.State.RECOVERY and slash.recovery_elapsed() < STAB_TIME
		if not stabbing and not (slash.is_casting() and Cfg.data.show_enemy_landing_marker):
			return
		_draw.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		if stabbing:
			var tip := area.origin + area.direction * area.length
			var fade := 1.0 - slash.recovery_elapsed() / STAB_TIME
			_line(area.origin + Vector3.UP * STAB_HEIGHT, tip + Vector3.UP * STAB_HEIGHT, 0.28 * fade + 0.02, Color(IRON, fade))
		else:
			var points := area.outline()
			_fill(points, Color(RED, 0.3))
			_fill(area.outline(slash.cast_progress()), Color(RED, 0.35))
			for i in points.size():
				_line(_ground(points[i]), _ground(points[(i + 1) % points.size()]), EDGE, Color(RED, 0.95), BORDER)
		_draw.surface_end()
