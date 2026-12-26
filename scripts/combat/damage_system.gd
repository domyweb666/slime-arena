class_name DamageSystem
extends RefCounted
## 傷害判定：圓形範圍內的敵人扣血並推開（方向偏向場地邊緣，可以把人打出安全區）。
## 所有傷害都從這裡過。攻擊者持有的技能書（致命、震盪）在這裡改傷害、加效果。
## 被打的人開著果凍護盾：這一下整個擋掉（不扣血、不擊飛），護盾破掉，攻擊者被彈開。


## 被打的人離場地中心不到這麼遠，就沒有「往邊緣」的方向可言，直接從落點往外推。
const CENTER_DEAD_ZONE := 0.5


class AttackResult:
	extends RefCounted
	var victims: Array[SlimeCharacter] = []
	var kills := 0


## 以 center 為圓心、radius 為半徑打一圈。攻擊者自己不會被打到，復活無敵中的人也打不到。
## 飛在空中的人照樣會被打到（被打下來，那一跳作廢）。
## knock_distance：擊飛幾公尺（還沒乘受傷倍率），負的就用設定的 knockback_distance（樣張「蓄力」才會給）。
static func circle_attack(
	attacker: SlimeCharacter, center: Vector3, radius: float, damage: int, knock_distance := -1.0
) -> AttackResult:
	var cfg := Cfg.data
	var books := attacker.inventory
	var is_lethal := books.has_book(SkillBook.Type.LETHAL)
	var is_shock := books.has_book(SkillBook.Type.SHOCK)
	var result := AttackResult.new()
	var reach := radius + cfg.slash_hit_leniency
	var blocked_by: SlimeCharacter = null
	for node in attacker.get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var victim := node as SlimeCharacter
		if victim == attacker or not victim.is_alive() or victim.is_invulnerable():
			continue
		if victim.flat_distance_to(center) > reach + victim.extra_radius():
			continue
		if _blocked(attacker, victim, center):
			blocked_by = victim
			continue
		var push_direction := _push_direction(attacker, victim, center, cfg.knockback_edge_bias)
		# 致命跳斬：傷害直接等於對方的血量上限。
		var hit_damage := victim.health.max_hp if is_lethal else damage
		var lethal := victim.receive_hit(attacker, hit_damage, push_direction, knock_distance)
		# 震盪跳斬：沒死的人擊飛落地後多暈一段時間。
		if is_shock and not lethal:
			victim.add_knockback_stun(cfg.shock_stun_time)
		result.victims.append(victim)
		if lethal:
			result.kills += 1
	# 致命跳斬打中過人就用掉（這一下打中的每個人都算）。
	if is_lethal and cfg.lethal_book_single_use and not result.victims.is_empty():
		books.remove(SkillBook.Type.LETHAL)
	_bounce_off_shield(attacker, blocked_by)
	return result


## 成名技打中一個人（打不打得到的範圍由招式自己算）。push_distance 是 0 就只扣血。
## 復活無敵、被護盾或舉著的盾擋下就沒打中，回傳 false；出招的人不會被彈開。
static func move_attack(attacker: SlimeCharacter, victim: SlimeCharacter, damage: int, push_direction: Vector3, push_distance: float) -> bool:
	if not victim.is_alive() or victim.is_invulnerable() or _blocked(attacker, victim, attacker.global_position):
		return false
	if push_distance > 0.0:
		victim.receive_hit(attacker, damage, push_direction, push_distance)
	else:
		victim.receive_light_hit(attacker, damage, push_direction)
	return true


## 這一下被擋掉：正面舉著盾（盾不會破），或身上有護盾（用掉）。from 是從哪裡打過來的。
static func _blocked(attacker: SlimeCharacter, victim: SlimeCharacter, from: Vector3) -> bool:
	if victim.blocks_from(from, attacker):
		GameEvents.shield_blocked.emit(victim, attacker)
		return true
	if not victim.items.absorb_hit():
		return false
	GameEvents.shield_blocked.emit(victim, attacker)
	return true


## 撞到護盾：攻擊者從擋下他的那個人身上彈開（同時擋到好幾個，只彈一次）。沒人擋（null）就不動。
static func _bounce_off_shield(attacker: SlimeCharacter, blocked_by: SlimeCharacter) -> void:
	if blocked_by == null:
		return
	var bounce := attacker.global_position - blocked_by.global_position
	bounce.y = 0.0
	# 正好砸在頭上、稍微過頭：照跳過來的方向彈回去，不能反而彈到他背後。
	var came := attacker.slash.came_from() - blocked_by.global_position
	came.y = 0.0
	if came.dot(bounce) <= 0.0:
		bounce = came
	if bounce.length() < 0.05:
		bounce = -attacker.facing
	attacker.push_away(bounce.normalized(), blocked_by.bounce_distance())


## 被打的人要往哪個方向飛（已正規化）：「從落點往外」與「從場地中心往外」照 edge_bias 加權混合。
static func _push_direction(
	attacker: SlimeCharacter, victim: SlimeCharacter, center: Vector3, edge_bias: float
) -> Vector3:
	var away := victim.global_position - center
	away.y = 0.0
	if away.length() < 0.05:
		# 正好踩在頭上：沿攻擊者面向推出去。
		away = attacker.facing
	away = away.normalized()
	# 場地中心就是世界原點。
	var outward := Vector3(victim.global_position.x, 0.0, victim.global_position.z)
	if outward.length() < CENTER_DEAD_ZONE:
		return away
	var push := away * (1.0 - edge_bias) + outward.normalized() * edge_bias
	# 兩個方向剛好對沖抵銷：退回從落點往外。
	if push.length() < 0.05:
		return away
	return push.normalized()
