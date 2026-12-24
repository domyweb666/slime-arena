class_name DropShadow
extends RefCounted
## 站在地上的東西的落影：一片貼地的橢圓，平的半透明深色、硬邊，朝畫面右下拉長。
## 光固定從畫面左上來（shaders/flat_common.gdshaderinc 的 FLAT_LIGHT_DIR），影子的方向就是 DIRECTION，全場同一個。
## 角色（GladiatorVisual）用 create() 加自己的材質（跳起來要個別變淡）；不會動的東西（草叢、木箱）直接 create()，共用一個材質。
##
## 用法：
##   var shadow := DropShadow.create(腳底半徑, 往右下多伸出去幾公尺)
##   add_child(shadow)   # 掛在那個東西的節點底下，那個節點的原點要在地面、不能有旋轉與縮放
## 新的三個整體風格（水燈夜、木版畫、果凍玩具）影子的顏色、形狀、偏移照 LookSlime，伸出去多遠（reach）不用。
## 之後大小要變（變大、跳起來）再呼叫 DropShadow.place(shadow, 半徑, 伸出去多遠)。東西不見時自己把 shadow.visible 關掉。

const RING_SHADER := preload("res://shaders/ring.gdshader")
## 影子在地上的方向（世界座標、單位長）：畫面往右是世界 +X、往下是世界 +Z（鏡頭不會轉，見 CameraRig），比例 1 : 0.6。
const DIRECTION := Vector3(0.8575, 0.0, 0.5145)
## 影子的不透明度（平塗：描邊色；卡通：黑色，照原本腳下圓影的 0.38）。
const ALPHA := 0.26
const CARTOON_ALPHA := 0.38
## 離地多高（公尺），避免跟地板搶深度。腳下的圈在 0.035，蓋在影子上面。
const HEIGHT := 0.03

static var _mesh: PlaneMesh
static var _material: ShaderMaterial
## 共用材質是照哪個畫風建的（F2 切畫風會重載場景，顏色要跟著換）。
static var _material_flat := false
## 共用材質是照哪個整體風格建的。
static var _material_look: StringName


## 建一片落影（還沒加進場景）。radius 是腳底的半徑，reach 是影子尖端比腳底多伸出去幾公尺（大約是東西的高度乘 0.7）。
## 用全場共用的材質；要個別調不透明度的（角色）自己換上 new_material()。
static func create(radius: float, reach: float) -> MeshInstance3D:
	var shadow := MeshInstance3D.new()
	shadow.name = "DropShadow"
	shadow.mesh = _shared_mesh()
	shadow.material_override = material()
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	place(shadow, radius, reach)
	return shadow


## 擺位置與大小：橢圓的一頭包住腳底的圓，另一頭朝 DIRECTION 伸出 reach 公尺。
static func place(shadow: MeshInstance3D, radius: float, reach: float) -> void:
	assert(radius > 0.0 and reach >= 0.0, "DropShadow：半徑要大於 0、伸出去的長度不能是負的（%.2f、%.2f）" % [radius, reach])
	var look := LookSlime.current()
	if look != null:
		look.place_shadow(shadow, radius, HEIGHT, false)
		return
	var half_reach := reach * 0.5
	shadow.position = Vector3(DIRECTION.x * half_reach, HEIGHT, DIRECTION.z * half_reach)
	# 平面的 X 軸轉到影子的方向。
	shadow.rotation.y = atan2(-DIRECTION.z, DIRECTION.x)
	shadow.scale = Vector3(radius + half_reach, 1.0, radius)


## 全場共用的影子材質（不會動的東西用）。
static func material() -> ShaderMaterial:
	if _material == null or _material_flat != Art.is_flat() or _material_look != Art.skin().id:
		_material = new_material()
		_material_look = Art.skin().id
		_material_flat = Art.is_flat()
	return _material


## 一份自己的影子材質：設定跟共用的一樣，之後可以個別調 opacity（shader 參數，1 = 原本的深淺）。
static func new_material() -> ShaderMaterial:
	var look := LookSlime.current()
	if look != null:
		return look.shadow_material()
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader = RING_SHADER
	var fill := Color(FlatPalette.INK, ALPHA) if Art.is_flat() else Color(0.0, 0.0, 0.0, CARTOON_ALPHA)
	shadow_material.set_shader_parameter(&"ring_color", Color(fill, 0.0))
	shadow_material.set_shader_parameter(&"fill_color", fill)
	shadow_material.set_shader_parameter(&"ring_width", 0.0)
	return shadow_material


static func _shared_mesh() -> PlaneMesh:
	if _mesh == null:
		_mesh = PlaneMesh.new()
		_mesh.size = Vector2(2.0, 2.0)
	return _mesh
