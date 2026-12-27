class_name FoeLook
extends RefCounted
## 主角、四個頭目、五種對手的造型（2026-12-26 重做，多米說角色之間太像）。模型由 tools/art/foes/ 產生，只換外觀。
## 對手是哪一種看 SlimeCharacter.foe_kind（加進場景前設好）；空的、或沒有造型檔，就是一般大劍客。

const DIR := "res://assets/foes/"
const HERO := "hero"
## 主角的新造型（大頭卡通，tools/art/hero_v2/）。NEW_HERO 改成 false 就換回上面那個舊的，別的都不用動。
const NEW_HERO := true
const HERO_V2 := "hero_v2"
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


## 新素體有自己的貼圖（裝備是頂點色，不吃貼圖）；舊模型用 GladiatorVisual.team_material 原本的就對。
static func paint_new_body(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"base_tex", load(DIR + "body_base.png"))
	material.set_shader_parameter(&"mask_tex", load(DIR + "body_mask.png"))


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
