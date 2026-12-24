class_name FighterLight
extends Node3D
## 只照角色的兩盞燈（場地是自己畫好明暗的，不吃燈光）：一盞暖的主燈從畫面左上前方打下來，一盞冷的補光。
## 用圖層分開，角色的網格放在 LAYER，別的東西不會被照到。沒有投影，影子是 DropShadow 畫的。

const LAYER := 1 << 9


func _ready() -> void:
	name = "FighterLight"
	top_level = true
	# 風格二：角色的光在 shaders/style2/hero_light.gdshaderinc 裡算，不放即時燈。要退回舊材質時把三盞燈加回來。


func _add_light(degrees: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = degrees
	light.light_color = color
	light.light_energy = energy
	light.light_cull_mask = LAYER
	light.shadow_enabled = false
	light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(light)
