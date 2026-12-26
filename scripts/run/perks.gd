class_name Perks
extends Node
## 一個角色手上的牌（RunData.PERKS）。每個角色底下都掛一個（character.perks），沒牌就是空的，所有鉤子都等於沒改。
## 出手的人是誰就呼叫誰的這一份，所以效果只算在他頭上。不准在這裡改 GameConfig，那會變成全場都有。
## 目前只有名單，效果還沒寫。

var owned: Array[StringName] = []

var _character: SlimeCharacter


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Perks 必須掛在 SlimeCharacter 底下")


func has(id: StringName) -> bool:
	return id in owned


func add(id: StringName) -> void:
	assert(not RunData.perk(id).is_empty(), "沒有這張牌：%s" % id)
	assert(not has(id), "同一張牌只能拿一次：%s" % id)
	owned.append(id)


# ---------- 鉤子（_character 是出手的人） ----------

## 跳斬或招式打中 victim、還沒扣血之前。回傳要扣幾滴、打飛幾公尺（還沒乘受傷倍率；0 是只扣血的招式）。
func modify_hit(_victim: SlimeCharacter, damage: int, knock: float) -> Dictionary:
	return {"damage": damage, "knock": knock}


## 被我打飛（或被我打飛的人撞飛）的 victim 撞上牆、而且這一次算數（wall_bounce_limit）。at 是牆上那一點，normal 往場內。
## 這裡可以扣血、打暈、甚至打倒他：Knockback 呼叫完會重新看他還有沒有在飛。
func on_wall_bounce(_victim: SlimeCharacter, _at: Vector3, _normal: Vector3) -> void:
	pass


## 被我打飛的 flyer 撞到 victim，已經扣完血、撞飛了。depth 是第幾層（直接撞到的是 1）。
func on_crash(_flyer: SlimeCharacter, _victim: SlimeCharacter, _depth: int) -> void:
	pass


## 我打倒了 victim（跳斬、撞人、打出圈、砸進洞都算），勝負已經算完。
func on_kill(_victim: SlimeCharacter) -> void:
	pass


## 我的跳斬落地、打完人了（沒打中 victims 是空的）。被打中的人從這一刻開始飛。
func on_landed(_center: Vector3, _victims: Array[SlimeCharacter]) -> void:
	pass


## 撞人可以多撞幾層。
func crash_depth_bonus() -> int:
	return 0


## 一次擊飛最多算幾次撞牆（on_wall_bounce、尖刺看 Hazard 自己）。超過的照樣彈，只是不算。
func wall_bounce_limit() -> int:
	return 1


## 撞牆彈開、撞到人之後，剩下的距離剩幾成。keep 是平常的數字；回傳 1 就是不減速。
func wall_bounce_keep(keep: float) -> float:
	return keep


func crash_keep(keep: float) -> float:
	return keep
