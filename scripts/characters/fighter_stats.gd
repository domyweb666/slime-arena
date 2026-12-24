class_name FighterStats
extends Resource
## 一個角色自己的屬性。每個角色各有一份，改這個人的不會動到別人。
## 預設值由 GameConfig 帶入（from_config）；要給不同的數值，在角色加進場景之前換掉 SlimeCharacter.stats。

@export var max_hp := 100
@export var move_speed := 7.5
## 打倒一個人回多少血（0 = 不回）。
@export var kill_heal := 0
## 體型是一般人的幾倍（模型、碰撞、被打到的範圍一起變）。
@export var body_scale := 1.0
@export_group("跳斬")
@export var slash_damage := 50
## 最遠能跳幾公尺、落地攻擊圈半徑幾公尺。
@export var slash_range := 7.0
@export var slash_radius := 1.8
## 最多存幾次、一次要等幾秒。
@export var slash_charges := 2
@export var slash_charge_time := 2.5
@export_group("普攻")
@export var attack_damage := 20
## 打得到多遠（公尺）、身前扇形幾度。
@export var attack_range := 2.2
@export var attack_angle_deg := 120.0
## 一下幾秒。
@export var attack_interval := 0.5
## 揮劍時跑速剩幾成。
@export var attack_move_scale := 0.55
## 每次揮砍有打中人，跳斬少等幾秒。
@export var attack_slash_refund := 0.5
## 第三下把人推開幾公尺。
@export var attack_push_distance := 1.2


static func from_config(cfg: GameConfig) -> FighterStats:
	var stats := FighterStats.new()
	stats.max_hp = cfg.max_hp
	stats.move_speed = cfg.move_speed
	stats.kill_heal = cfg.kill_heal
	stats.slash_damage = cfg.slash_damage
	stats.slash_range = cfg.slash_max_range
	stats.slash_radius = cfg.slash_radius
	stats.slash_charges = cfg.exp_slash_charges
	stats.slash_charge_time = cfg.slash_charge_time()
	stats.attack_damage = cfg.attack_damage
	stats.attack_range = cfg.attack_range
	stats.attack_angle_deg = cfg.attack_angle_deg
	stats.attack_interval = cfg.attack_interval
	stats.attack_move_scale = cfg.attack_move_scale
	stats.attack_slash_refund = cfg.attack_slash_refund
	stats.attack_push_distance = cfg.attack_push_distance
	return stats


## 這份屬性有哪些欄位（聯賽的卡片、裝備照名字加上去）。
func stat_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for property in get_script().get_script_property_list():
		if property["usage"] & PROPERTY_USAGE_STORAGE:
			names.append(property["name"])
	return names
