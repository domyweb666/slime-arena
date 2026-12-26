extends EnemyKind
## 大塊頭：跳得慢又近，砸下來的圈很大、很痛，推不太動。等他砸下來再反擊。

const SPEED := 0.75
const RANGE := 4.5
const RADIUS := 2.8
const DAMAGE := 60
const CHARGES := 1
const CHARGE_TIME := 3.0
## 起跳準備、滯空、落地硬直都是一般人的幾倍。
const PACE := 1.35
const KNOCK_TAKEN := 0.4


func begin() -> void:
	var stats := character.stats
	stats.move_speed *= SPEED
	stats.slash_range = RANGE
	stats.slash_radius = RADIUS
	stats.slash_damage = DAMAGE
	stats.slash_charges = CHARGES
	stats.slash_charge_time = CHARGE_TIME


func cast_pace() -> float:
	return PACE


func knock_taken() -> float:
	return KNOCK_TAKEN
