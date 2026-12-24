extends RefCounted
## 載入圓形場地的模型。用法：preload("res://assets/arena/arena_loader.gd").load_arena(16)
## glb 直接 instantiate 會少兩件事，這裡補上：
## 1. Godot 4.7 匯入不打光材質時，不會自己打開頂點色。明暗和衣服顏色都在頂點色裡，沒開整個場地會是白的。
## 2. Godot 匯入時會自動做遠看用的簡化網格，地面的貼圖座標會被它拉歪，所以固定用原本的網格。
## 風格二（assets/arena/style2/）：地面換成地磚著色器，火換成會動的光。

const PATH := "res://assets/arena/style2/arena_%d.glb"
const GROUND_LIGHT := "res://assets/arena/style2/ground_%d.png"
## 第二張地磚：這個直徑以上是石板（石造、羅馬），以下是草。石板鋪得比草大塊，旁邊的沙不用壓暗。
const PAVED_FROM := 24
const PAVE_SCALE := 0.17
const PAVE_SOIL_SHADE := 0.4
const FULL_DETAIL := 128.0


static func load_arena(diameter: int) -> Node3D:
	var arena := (load(PATH % diameter) as PackedScene).instantiate() as Node3D
	for node: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		node.lod_bias = FULL_DETAIL
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(surface) as BaseMaterial3D
			material.vertex_color_use_as_albedo = true
		if node.name == &"Ground":
			node.material_override = _ground(diameter)
		elif node.name.begins_with("Fire_"):
			_light_fire(node)
	return arena


static func _ground(diameter: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/style2/ground.gdshader")
	material.set_shader_parameter(&"dirt_tex", load("res://assets/arena/style2/dirt.png"))
	var paved := diameter >= PAVED_FROM
	material.set_shader_parameter(&"grass_tex", load("res://assets/arena/style2/%s.png" % ("pave" if paved else "grass")))
	if paved:
		material.set_shader_parameter(&"grass_scale", PAVE_SCALE)
		material.set_shader_parameter(&"soil_shade", PAVE_SOIL_SHADE)
		material.set_shader_parameter(&"second_warp", 0.0)
	material.set_shader_parameter(&"light_tex", load(GROUND_LIGHT % diameter))
	return material


## 把火的網格換成一片面向鏡頭的光，大小照原本的火。
static func _light_fire(node: MeshInstance3D) -> void:
	var tall := node.mesh.get_aabb().size.y * 1.75
	var quad := QuadMesh.new()
	quad.size = Vector2(tall, tall)
	quad.center_offset = Vector3(0.0, tall * 0.22, 0.0)
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/style2/fire.gdshader")
	material.set_shader_parameter(&"noise_tex", load("res://assets/arena/style2/dirt.png"))
	material.set_shader_parameter(&"seed", fposmod(node.position.x * 3.7 + node.position.z * 1.3, 7.0))
	node.mesh = quad
	node.material_override = material
	node.extra_cull_margin = tall
