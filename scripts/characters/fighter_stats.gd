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
@export var slash_charge_time := 2.0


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
	return stats


## 這份屬性有哪些欄位（聯賽的卡片、裝備照名字加上去）。
func stat_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for property in get_script().get_script_property_list():
		if property["usage"] & PROPERTY_USAGE_STORAGE:
			names.append(property["name"])
	return names
