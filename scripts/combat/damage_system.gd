class_name DamageSystem
extends RefCounted
## 傷害判定：圓形範圍內的敵人扣血並往外推。
## 所有傷害都從這裡過，之後技能書要改傷害或加效果，改這裡的參數就好。


class AttackResult:
	extends RefCounted
	var victims: Array[SlimeCharacter] = []
	var kills := 0


## 以 center 為圓心、radius 為半徑打一圈。攻擊者自己不會被打到。
static func circle_attack(
	attacker: SlimeCharacter, center: Vector3, radius: float, damage: int
) -> AttackResult:
	var result := AttackResult.new()
	var reach := radius + Cfg.data.slash_hit_leniency
	for node in attacker.get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var victim := node as SlimeCharacter
		if victim == attacker or not victim.is_alive():
			continue
		if victim.flat_distance_to(center) > reach:
			continue
		var push_direction := victim.global_position - center
		push_direction.y = 0.0
		if push_direction.length() < 0.05:
			# 正好踩在頭上：沿攻擊者面向推出去。
			push_direction = attacker.facing
		var lethal := victim.receive_hit(attacker, damage, push_direction.normalized())
		result.victims.append(victim)
		if lethal:
			result.kills += 1
	return result
