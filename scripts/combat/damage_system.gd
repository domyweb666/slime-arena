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
static func circle_attack(
	attacker: SlimeCharacter, center: Vector3, radius: float, damage: int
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
		# 搶果凍：大隻的身體大，也比較容易被打中。
		var bulge := victim.current_body_radius() - cfg.body_radius if cfg.jelly_mode else 0.0
		if victim.flat_distance_to(center) > reach + bulge:
			continue
		# 果凍護盾：這一下對他無效，護盾用掉。
		if victim.items.absorb_hit():
			blocked_by = victim
			GameEvents.shield_blocked.emit(victim, attacker)
			continue
		var push_direction := _push_direction(attacker, victim, center, cfg.knockback_edge_bias)
		# 致命跳斬：傷害直接等於對方的血量上限。
		var hit_damage := victim.health.max_hp if is_lethal else damage
		var lethal := victim.receive_hit(attacker, hit_damage, push_direction)
		# 震盪跳斬：沒死的人擊飛落地後多暈一段時間。
		if is_shock and not lethal:
			victim.add_knockback_stun(cfg.shock_stun_time)
		result.victims.append(victim)
		if lethal:
			result.kills += 1
	# 致命跳斬打中過人就用掉（這一下打中的每個人都算）。
	if is_lethal and cfg.lethal_book_single_use and not result.victims.is_empty():
		books.remove(SkillBook.Type.LETHAL)
	# 撞到護盾：攻擊者從擋下他的那個人身上彈開（同時擋到好幾個，只彈一次）。
	if blocked_by != null:
		var bounce := attacker.global_position - blocked_by.global_position
		bounce.y = 0.0
		if bounce.length() < 0.05:
			bounce = -attacker.facing
		attacker.push_away(bounce.normalized(), cfg.shield_bounce_distance)
	return result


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
