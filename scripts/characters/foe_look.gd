class_name FoeLook
extends RefCounted
## 主角、四個頭目、五種對手的造型（2026-12-26 重做，多米說角色之間太像）。模型由 tools/art/foes/ 產生，只換外觀。
## 對手是哪一種看 SlimeCharacter.foe_kind（加進場景前設好）；空的、或沒有造型檔，就是一般大劍客。

const DIR := "res://assets/foes/"
const GHOST_DIR := DIR + "ghosts/"
const HERO := "hero"
## 主角的新造型（大頭卡通，tools/art/hero_v2/）。NEW_HERO 改成 false 就換回上面那個舊的，別的都不用動。
const NEW_HERO := true
const HERO_V2 := "hero_v2"
## 對手的新造型（大頭卡通，跟主角同一套）。NEW_FOES 改成 false 就全部換回舊的；模型檔 <名字>_v2.glb 還沒來的那幾個自動用舊的。
const NEW_FOES := true
## size、reach 的意思跟下面 KINDS 一樣，用新造型時以這裡為準。recruit 是「打進羅馬」的新兵，bull 是頭目瘋牛。
## lean_hang、lean_slam：跳到最高點、砸地時整個人再倒幾弧度（動作自己就會後仰、前折，疊起來才不會過頭）。
## thick：倒地時軀幹的厚度是一般大劍客的幾倍（布娃娃用腿長推厚度，這些人腿短身體厚）。太小身體陷進沙裡，太大浮在半空中。
## head：頭的厚度，頭放大了要比身體厚。太小臉埋進沙裡，太大趴著時頭會翹起來。
const NEW_LOOKS: Dictionary[StringName, Dictionary] = {
	&"hero_v2": {"lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"recruit": {"size": 1.0, "reach": 0.95, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"shield": {"size": 1.05, "reach": 1.0, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"lancer": {"size": 1.0, "reach": 2.63, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"bomber": {"size": 0.95, "reach": 1.1, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"big": {"size": 1.18, "reach": 1.48, "lean_hang": -0.25, "lean_slam": 0.0, "thick": 2.6, "head": 3.4},
	&"monkey": {"size": 0.78, "reach": 0.77, "lean_hang": -0.25, "lean_slam": 0.0, "thick": 1.3, "head": 2.0},
	&"bull": {"size": 1.2, "reach": 1.71, "lean_hang": -0.25, "lean_slam": 0.0, "thick": 1.9, "head": 2.9},
	# 第二段的頭目鐵牆、帶隊的陀螺、小兵網手（tools/art/leaders_v2/）。
	&"spear": {"size": 1.27, "reach": 1.9, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 2.4, "head": 2.5},
	&"champion": {"size": 1.36, "reach": 1.95, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 2.2, "head": 3.0},
	&"wall": {"size": 1.34, "reach": 1.03, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.9, "head": 2.4},
	&"spin": {"size": 1.1, "reach": 0.48, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"net": {"size": 1.0, "reach": 0.8, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.0},
	&"crack": {"size": 1.16, "reach": 2.1, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 2.3, "head": 2.4},
	&"triple": {"size": 1.08, "reach": 0.98, "lean_hang": -0.25, "lean_slam": 0.15, "thick": 1.3, "head": 2.2},
}
## size：模型要再縮放幾倍才是定案的大小（不受 body_scale 影響，規則的體型另外算）。body：規則的體型，碰撞與被打到的範圍。
## color：TeamPalette 的第幾個，看顏色就知道是哪一種。reach：握把到武器尖端幾公尺（刀光、墜落的武器用）。
const KINDS: Dictionary[StringName, Dictionary] = {
	&"big": {"name": "大塊頭", "size": 1.12, "body": 1.35, "color": 4, "reach": 1.6},
	&"monkey": {"name": "瘦猴", "size": 0.80, "body": 0.85, "color": 3, "reach": 1.1},
	&"shield": {"name": "盾兵", "size": 0.95, "body": 1.05, "color": 2, "reach": 1.2},
	&"lancer": {"name": "矛兵", "size": 0.97, "body": 1.0, "color": 5, "reach": 2.7},
	&"bomber": {"name": "炸彈兵", "size": 0.92, "body": 0.95, "color": 1, "reach": 1.0},
}
## 主角自己那把大劍的長度。
const HERO_REACH := 1.9


## 對戰裡的主角現在用哪一個模型。
static func hero_id() -> String:
	return HERO_V2 if NEW_HERO else HERO


## 新素體有自己的貼圖（裝備是頂點色，不吃貼圖）；舊模型用 GladiatorVisual.team_material 原本的就對。skin 是貼圖檔名的開頭，主角是 body。
static func paint_new_body(material: ShaderMaterial, skin := "body") -> void:
	material.set_shader_parameter(&"base_tex", load(DIR + skin + "_base.png"))
	material.set_shader_parameter(&"mask_tex", load(DIR + skin + "_mask.png"))


## 這個對手（或頭目）有新造型可以用：開關開著、模型檔也在。
static func has_new(id: StringName) -> bool:
	return NEW_FOES and NEW_LOOKS.has(id) and ResourceLoader.exists(DIR + id + "_v2.glb")


## 對手現在用的模型：有新的用新的，沒有就是舊的。
static func current_model(id: StringName) -> PackedScene:
	return model(id + "_v2" if has_new(id) else String(id))


## 對手現在用的模型該上的材質。一般大劍客那組貼圖配 recruit 舊的，菁英那組配其他舊的。
static func current_material(id: StringName, team: Color) -> ShaderMaterial:
	if not has_new(id):
		return GladiatorVisual.elite_material(team)
	var material := GladiatorVisual.team_material(team)
	paint_new_body(material, id)
	return material


## 倒地時軀幹有多厚；舊模型（look 是空的）是 1。
static func thickness(look: StringName) -> float:
	return NEW_LOOKS[look]["thick"] if look != &"" else 1.0


## 倒地時頭有多厚；舊模型是 1。
static func head_thickness(look: StringName) -> float:
	return NEW_LOOKS[look]["head"] if look != &"" else 1.0


## 新造型自己的殘影剪影（scripts/debug/gladiator_bake.gd 烘的）：跳斬、被打飛各一個。
static func ghost_path(look: StringName, knocked: bool) -> String:
	return GHOST_DIR + "%s_%s.res" % [look, "hit" if knocked else "leap"]


## 這個網格不描黑邊（臉上的眼睛、眉毛、鼻子）：模型檔裡寫了 no_outline。
static func is_smooth(mesh: MeshInstance3D) -> bool:
	return bool((mesh.get_meta(&"extras", {}) as Dictionary).get("no_outline", false))


## 同一個材質，少描邊那一層。
static func smooth(material: ShaderMaterial) -> ShaderMaterial:
	var plain := material.duplicate() as ShaderMaterial
	plain.next_pass = null
	return plain


static func is_kind(kind: StringName) -> bool:
	return KINDS.has(kind)


static func color(kind: StringName) -> Color:
	assert(is_kind(kind), "不認得的對手：%s" % kind)
	return TeamPalette.COLORS[KINDS[kind]["color"]]


static func display_name(kind: StringName) -> String:
	return KINDS[kind]["name"]


static func body_scale(kind: StringName) -> float:
	return KINDS[kind]["body"]


## 頭像；沒有就是 null。
static func icon(kind: StringName) -> Texture2D:
	var path := DIR + "icons/%s.png" % kind
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## 主角、頭目（bull、wall、spear、champion）、對手的模型；沒有重做過的回傳 null。
static func model(id: String) -> PackedScene:
	var path := DIR + id + ".glb"
	return load(path) as PackedScene if not id.is_empty() and ResourceLoader.exists(path) else null
