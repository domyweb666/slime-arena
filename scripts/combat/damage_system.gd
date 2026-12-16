class_name DamageSystem
extends RefCounted
## 傷害判定：圓形範圍內的敵人扣血並往外推。
## 所有傷害都從這裡過。攻擊者持有的技能書（致命、震盪）在這裡改傷害、加效果。


class AttackResult:
	extends RefCounted
	var victims: Array[SlimeCharacter] = []
	var kills := 0


## 以 center 為圓心、radius 為半徑打一圈。攻擊者自己不會被打到，復活無敵中的人也打不到。
static func circle_attack(
	attacker: SlimeCharacter, center: Vector3, radius: float, damage: int
) -> AttackResult:
	var cfg := Cfg.data
	var books := attacker.inventory
	var is_lethal := books.has_book(SkillBook.Type.LETHAL)
	var is_shock := books.has_book(SkillBook.Type.SHOCK)
	var result := AttackResult.new()
	var reach := radius + cfg.slash_hit_leniency
	for node in attacker.get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var victim := node as SlimeCharacter
		if victim == attacker or not victim.is_alive() or victim.is_invulnerable():
			continue
		if victim.flat_distance_to(center) > reach:
			continue
		var push_direction := victim.global_position - center
		push_direction.y = 0.0
		if push_direction.length() < 0.05:
			# 正好踩在頭上：沿攻擊者面向推出去。
			push_direction = attacker.facing
		# 致命跳斬：傷害直接等於對方的血量上限。
		var hit_damage := victim.health.max_hp if is_lethal else damage
		var lethal := victim.receive_hit(attacker, hit_damage, push_direction.normalized())
		# 震盪跳斬：沒死的人擊飛落地後多暈一段時間。
		if is_shock and not lethal:
			victim.add_knockback_stun(cfg.shock_stun_time)
		result.victims.append(victim)
		if lethal:
			result.kills += 1
	# 致命跳斬打中過人就用掉（這一下打中的每個人都算）。
	if is_lethal and cfg.lethal_book_single_use and not result.victims.is_empty():
		books.remove(SkillBook.Type.LETHAL)
	return result
