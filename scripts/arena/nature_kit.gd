class_name NatureKit
extends RefCounted
## 平塗畫風場景用的 3D 低多邊形自然物件（2026-12-17 多米：場景大改造；看過 KayKit 版後換成他挑的兩包）：
## - EEE 葉子包（作者 Emerald Eel Entertainment，可商用、要標作者，結算畫面底部有致謝；授權原檔 assets/nature/eee/PLEASE READ!.txt）：
##   草 Low_Poly_Grass_001/002、樹 Low_Poly_Tree_004/005/006、灌木 Low_Poly_Bush_001/002。原檔只有白灰沒顏色，這裡照材質槽上色。
## - 石頭包 Rocks（一個 rocks.fbx 裡很多子物件，照節點名取用；來源不明，正式上架前要查，見 assets/nature/rocks/來源與授權說明.txt）：
##   rockform_*（石牆、石牆轉角）、rockwall_*（岩壁），深淺三色 _dark／_medium／_light，顏色照它的色票圖。
## - 花草蘑菇包（CraftPix 免費可商用，不必標作者；assets/nature/craftpix/，新場景用）：模型名就是檔名（底線開頭，例如 _bush_1、_flower_3、
##   _mashroom_2、_stones_1），顏色照它的色票圖 Ekfs_bush_map.png。
## 只在平塗畫風用；卡通畫風照舊（F2 對照）。模型一律換成 nature_toon（三階明暗）＋ nature_outline（外框）。
##
## 用法：NatureKit.spawn(parent, "rockform_wall_long_medium", position, yaw, scale, NatureKit.Look.STONE)
## 模型名：EEE 是檔名（不含 .fbx），石頭是 rocks.fbx 裡的節點名（rock 開頭的都當石頭包）。
## 每個模型載入時先擺正：底部貼地（y = 0）、XZ 置中，所以 position 就是底部中心那一點。

enum Look {
	## 石頭：照色票圖的灰，帶一點暖色。
	STONE,
	## 場內草叢：整叢草綠（跟玩家的亮綠史萊姆分得開）。
	GRASS,
	## 場外的樹與灌木：葉子綠、樹幹棕，整體壓暗一點，讓場內跳出來。
	FOREST,
	## 花草蘑菇包：照它自己的色票圖上色（新場景牆外的灌木、花、蘑菇、石頭）。
	PAINTED,
}

const EEE_DIR := "res://assets/nature/eee/"
const ROCKS_PATH := "res://assets/nature/rocks/rocks.fbx"
const ROCKS_ATLAS_PATH := "res://assets/nature/rocks/Textures/color_atlas.png"
const CRAFTPIX_DIR := "res://assets/nature/craftpix/"
const CRAFTPIX_ATLAS_PATH := "res://assets/nature/craftpix/Ekfs_bush_map.png"
## 新場景（花草蘑菇包 PAINTED、石頭 STONE）的乾淨上色（多米 2026-12-17 深夜：新場景看起來髒髒的）：
## 花草蘑菇包不拉向草綠（拉了反而變暗變灰）、提飽和與亮度；明暗改兩階（亮面大、背光面暗一階）；這兩種都不加外框
## （灌木葉團是凹的，從中心往外推的外框背面會從凹處穿出來變黑三角；小花小石頭外框遠看只剩黑點）。
const PAINTED_SATURATION := 1.4
const PAINTED_BRIGHTNESS := 1.1
const STONE_BRIGHTNESS := 1.08
const CLEAN_SHADOW_BAND := 0.8
const CLEAN_MID_THRESHOLD := -0.3
## 會加外框的樣子：只剩場外的樹與灌木（FOREST，舊場景也在用，照舊）。
const OUTLINED_LOOKS: Array[Look] = [Look.FOREST]
## 石頭包裡只留這幾種開頭的子物件（小石子、洞穴石等用不到，載完就丟，省記憶體）。
const ROCK_PREFIXES: Array[String] = ["rockform_", "rockwall_"]
## 不加外框的模型（名字開頭）：EEE 的草葉是單面薄片，從中心往外推的外框在薄片背面會整片蓋成深色，所以草不加外框。
const NO_OUTLINE_PREFIXES: Array[String] = ["Low_Poly_Grass_", "_grass_", "_flower_"]
const TOON_SHADER := preload("res://shaders/nature_toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/nature_outline.gdshader")

## 場內草叢的草綠（色票 GRASS_BLOCK #3E9A5E，偏深；玩家史萊姆是亮綠，兩個分得開）。
const GRASS_COLOR := FlatPalette.GRASS_BLOCK
## 場外樹葉、灌木的綠（比場內草偏黃一點，再整體壓暗）。
const LEAF_COLOR := Color("5A9A52")
## 樹幹的棕。
const TRUNK_COLOR := Color("7A5236")
## EEE 原檔的材質：白的是葉子、灰的是樹幹；亮度比這個暗就當樹幹。
const TRUNK_LUMA_BELOW := 0.6
## 石頭帶的暖色與帶多少（見 nature_toon.gdshader，跟地板、木箱同一個色系）。
const STONE_TINT := Color("C9B597")
const STONE_TINT_MIX := 0.45
## 場外的樹、灌木整體亮度（壓暗一點，場內才跳得出來）。
const FOREST_BRIGHTNESS := 0.92


## 一個模型擺正後的樣子。
class Template:
	var mesh: Mesh
	## 從檔案根節點到網格的變換，再加上擺正（底部貼地、XZ 置中）的位移。
	var transform: Transform3D
	## 擺正後的長寬高（公尺，縮放 1 時）。
	var size: Vector3
	## 每個材質槽是不是樹幹（EEE 的樹兩個槽：葉子、樹幹，順序每棵不一定）。
	var trunk_slots: Array[bool] = []
	## 要不要外框（見 NO_OUTLINE_PREFIXES）。
	var outline := true


static var _templates: Dictionary[String, Template] = {}
static var _atlas: Texture2D
static var _craftpix_atlas: Texture2D
## 每個（網格, 材質槽, 樣子）一組材質：外框要知道網格的中心，所以按網格分。
static var _materials: Dictionary[String, ShaderMaterial] = {}


## 放一個模型：position 是底部中心貼地的那一點，yaw 是繞直立軸轉幾弧度，scale 是等比縮放。
static func spawn(parent: Node, model: String, position: Vector3, yaw: float, scale: float, look: Look) -> Node3D:
	var template := _template(model)
	var node := Node3D.new()
	node.name = model
	node.position = position
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = template.mesh
	mesh_instance.transform = template.transform
	# 不投影子（平塗畫風沒有即時陰影，省效能）。
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for slot in template.mesh.get_surface_count():
		mesh_instance.set_surface_override_material(slot, _material(template, slot, look))
	node.add_child(mesh_instance)
	parent.add_child(node)
	return node


## 模型擺正後的長寬高（公尺，縮放 1 時）。
static func size_of(model: String) -> Vector3:
	return _template(model).size


static func _template(model: String) -> Template:
	if not _templates.has(model):
		if model.begins_with("_"):
			_load_file(CRAFTPIX_DIR + model + ".fbx", model)
		else:
			_load_file(ROCKS_PATH if model.begins_with("rock") else EEE_DIR + model + ".fbx")
	var template: Template = _templates.get(model)
	if template == null:
		push_error("[NatureKit] 找不到模型：%s" % model)
	assert(template != null, "NatureKit 找不到模型：%s" % model)
	return template


## 載入一個檔案，把裡面的網格都做成擺正好的樣子存起來（石頭包只留 ROCK_PREFIXES 開頭的）。
## as_name 有給的話（花草蘑菇包一個檔一個網格，網格名少了開頭的底線），第一個網格用這個名字存。
static func _load_file(path: String, as_name := "") -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("[NatureKit] 模型檔載入失敗：%s" % path)
	assert(scene != null, "NatureKit 模型檔載入失敗：%s" % path)
	var root := scene.instantiate()
	for found in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := found as MeshInstance3D
		var name := String(mesh_instance.name)
		if path == ROCKS_PATH and not ROCK_PREFIXES.any(func(prefix: String) -> bool: return name.begins_with(prefix)):
			continue
		if not as_name.is_empty():
			_templates[as_name] = _make_template(root, mesh_instance, as_name)
			break
		_templates[name] = _make_template(root, mesh_instance)
	root.free()


static func _make_template(root: Node, mesh_instance: MeshInstance3D, as_name := "") -> Template:
	# EEE 的檔案裡網格外面包著轉 -90 度、放大 100 倍的節點，一路乘上去。
	var to_root := Transform3D.IDENTITY
	var node: Node = mesh_instance
	while node != root:
		to_root = (node as Node3D).transform * to_root
		node = node.get_parent()
	var box := to_root * mesh_instance.mesh.get_aabb()
	var center := box.get_center()
	var template := Template.new()
	template.mesh = mesh_instance.mesh
	template.transform = Transform3D(Basis.IDENTITY, Vector3(-center.x, -box.position.y, -center.z)) * to_root
	template.size = box.size
	var name := as_name if not as_name.is_empty() else String(mesh_instance.name)
	template.outline = not NO_OUTLINE_PREFIXES.any(func(prefix: String) -> bool: return name.begins_with(prefix))
	for slot in mesh_instance.mesh.get_surface_count():
		var original := mesh_instance.mesh.surface_get_material(slot) as BaseMaterial3D
		template.trunk_slots.append(original != null and original.albedo_color.get_luminance() < TRUNK_LUMA_BELOW)
	return template


static func _material(template: Template, slot: int, look: Look) -> ShaderMaterial:
	var key := "%d_%d_%d" % [template.mesh.get_rid().get_id(), slot, look]
	if _materials.has(key):
		return _materials[key]
	var material := ShaderMaterial.new()
	material.shader = TOON_SHADER
	match look:
		Look.STONE:
			if _atlas == null:
				_atlas = load(ROCKS_ATLAS_PATH) as Texture2D
				assert(_atlas != null, "NatureKit 色票圖載入失敗：%s" % ROCKS_ATLAS_PATH)
			material.set_shader_parameter(&"use_atlas", true)
			material.set_shader_parameter(&"atlas", _atlas)
			material.set_shader_parameter(&"stone_color", STONE_TINT)
			material.set_shader_parameter(&"stone_mix", STONE_TINT_MIX)
			material.set_shader_parameter(&"brightness", STONE_BRIGHTNESS)
			_set_clean_bands(material)
		Look.GRASS:
			material.set_shader_parameter(&"use_atlas", false)
			material.set_shader_parameter(&"base_color", GRASS_COLOR)
		Look.PAINTED:
			if _craftpix_atlas == null:
				_craftpix_atlas = load(CRAFTPIX_ATLAS_PATH) as Texture2D
				assert(_craftpix_atlas != null, "NatureKit 色票圖載入失敗：%s" % CRAFTPIX_ATLAS_PATH)
			material.set_shader_parameter(&"use_atlas", true)
			material.set_shader_parameter(&"atlas", _craftpix_atlas)
			material.set_shader_parameter(&"saturation", PAINTED_SATURATION)
			material.set_shader_parameter(&"brightness", PAINTED_BRIGHTNESS)
			_set_clean_bands(material)
		Look.FOREST:
			material.set_shader_parameter(&"use_atlas", false)
			material.set_shader_parameter(&"base_color", TRUNK_COLOR if template.trunk_slots[slot] else LEAF_COLOR)
			material.set_shader_parameter(&"brightness", FOREST_BRIGHTNESS)
	if template.outline and OUTLINED_LOOKS.has(look):
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter(&"center", template.mesh.get_aabb().get_center())
		material.next_pass = outline
	_materials[key] = material
	return material


## 兩階明暗：中間面跟亮面一樣亮，只有背光面暗一階（見 nature_toon.gdshader 的 lit_threshold／mid_threshold）。
static func _set_clean_bands(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"mid_band", 1.0)
	material.set_shader_parameter(&"mid_threshold", CLEAN_MID_THRESHOLD)
	material.set_shader_parameter(&"shadow_band", CLEAN_SHADOW_BAND)
