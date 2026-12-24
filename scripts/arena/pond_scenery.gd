class_name PondScenery
extends Node3D
## 平塗舊場景牆外的池塘（2026-12-22 對戰畫面 B 版「陶土庭院補完」，目標圖 .uiux/目標畫面-2026-12-22 的 scene_b）：
## 圍牆外緣一圈石基（場地像蓋在池塘中間的庭院）、石基落在水面的影子、荷葉（幾片帶小粉花）、鯉魚。
## 只管外觀，都在牆外、不影響走位。水面本身是 Arena 的 OuterGround（pond_water.png）。
## 圖是 tools/art/draw_flat_env.py 畫的，只有平塗舊場景用，所以不走 Art.tex。
## 手機效能：石基與影子合成一個網格；荷葉兩種、鯉魚各一個 MultiMesh，一共四次繪製，都不會動。

const LILY_TEXTURE := preload("res://assets/flat/env/pond_lily.png")
const LILY_FLOWER_TEXTURE := preload("res://assets/flat/env/pond_lily_flower.png")
const KOI_TEXTURE := preload("res://assets/flat/env/pond_koi.png")

## 石基：從牆外面再往外凸多少、比地板高多少（公尺）；內緣塞進牆裡多少（牆擋著看不到，不會露縫）。
const BASE_REACH := 0.4
const BASE_HEIGHT := 0.2
const BASE_TUCK := 0.1
## 石基的顏色（AAP-64，石牆那一組往下排）：頂面是石牆本色與陰影中間那階，朝鏡頭與朝左的側面是石牆陰影，
## 朝右的側面再暗一階（光從畫面左上來，跟牆塊一樣朝右的面是暗面）。
const BASE_TOP_COLOR := FlatPalette.WALL_MID
const BASE_FRONT_COLOR := Color("a08662")
const BASE_SIDE_COLOR := Color("796755")
## 水面上的影子（AAP-64，色票的水域暗部）：石基與圍牆落在右邊、下面水面的影子帶多寬（公尺）。
const SHADOW_COLOR := Color("122020")
const BASE_SHADOW_REACH := 0.45
## 各層貼在水面上的高度（公尺）。水面在 -0.05（Arena 的 OuterGround），一層一層往上疊才不會閃。
const SHADOW_HEIGHT := -0.04
const UNDERWATER_HEIGHT := -0.03
const LILY_HEIGHT := -0.02
## 比安全區的染色還早畫（跟 Arena 的地上點綴一樣），圈外的荷葉才會跟水面一起被染到。
const RENDER_PRIORITY := -2

## 荷葉的圖：葉子半徑占整張圖邊長的比例（draw_flat_env.py 的 _lily：256 的圖、葉子半徑 92）。
const LILY_RADIUS_IN_TEXTURE := 92.0 / 256.0
## 沒開花的荷葉（X, Z, 半徑；公尺）。位置是手擺的：三三兩兩、大小不一，避開石基。
## 鏡頭會跟著玩家移動（CameraRig），最寬的手機看得到左右 23 公尺、上面 11 公尺、下面 10.5 公尺，所以遠處也要有，不能只擺牆邊。
const LILIES: Array[Vector3] = [
	# 左邊，由近到遠。
	Vector3(-10.6, 0.1, 0.32), Vector3(-12.2, 2.6, 0.36), Vector3(-12.4, -7.6, 0.42), Vector3(-10.5, -8.4, 0.3),
	Vector3(-11.5, -4.1, 0.46), Vector3(-10.7, -4.9, 0.26), Vector3(-10.9, 4.7, 0.28), Vector3(-15.0, -5.7, 0.4),
	Vector3(-14.4, 1.1, 0.42), Vector3(-14.2, 7.0, 0.36), Vector3(-15.1, 6.4, 0.24), Vector3(-17.9, -2.4, 0.38),
	Vector3(-15.4, 1.8, 0.28), Vector3(-18.6, -8.3, 0.46), Vector3(-19.5, -7.7, 0.28), Vector3(-21.6, -4.2, 0.36),
	# 右邊，由近到遠。
	Vector3(11.7, -1.6, 0.46), Vector3(12.3, 0.4, 0.34), Vector3(12.1, 7.8, 0.3), Vector3(11.9, -8.6, 0.36),
	Vector3(10.7, 2.5, 0.26), Vector3(11.0, -5.9, 0.42), Vector3(14.6, -6.8, 0.4), Vector3(15.2, -0.7, 0.44),
	Vector3(14.3, -0.1, 0.24), Vector3(14.1, 5.2, 0.38), Vector3(16.8, 7.1, 0.34), Vector3(15.0, 5.9, 0.26),
	Vector3(19.7, -7.3, 0.28), Vector3(20.7, -8.1, 0.44), Vector3(21.2, -1.9, 0.32),
	# 上面、下面。
	Vector3(0.3, -10.7, 0.34), Vector3(1.5, -11.2, 0.24), Vector3(-4.7, -10.8, 0.38), Vector3(8.6, -10.5, 0.3),
	Vector3(-3.9, 11.2, 0.26), Vector3(3.4, 10.7, 0.34), Vector3(-0.5, 11.7, 0.3), Vector3(-12.8, 9.7, 0.36),
]
## 開小粉花的荷葉（X, Z, 半徑；公尺）。
const FLOWER_LILIES: Array[Vector3] = [
	Vector3(-11.6, -1.2, 0.5), Vector3(-10.6, 7.7, 0.4), Vector3(10.7, -3.0, 0.3), Vector3(10.7, 6.5, 0.44),
	Vector3(-8.3, -10.6, 0.3), Vector3(-5.2, 10.5, 0.4), Vector3(7.0, 11.2, 0.42), Vector3(11.7, 3.3, 0.46),
	Vector3(-12.0, 5.5, 0.44), Vector3(4.9, -10.7, 0.34), Vector3(-15.9, -1.0, 0.34), Vector3(15.9, -9.4, 0.36),
	Vector3(13.3, 9.4, 0.38), Vector3(-15.6, -10.1, 0.32),
]
## 鯉魚（X, Z, 朝向；公尺、度）。圖的魚頭朝 -X，朝向是繞直立軸轉幾度。
const KOI: Array[Vector3] = [Vector3(-11.4, 1.4, 30.0), Vector3(12.0, -3.9, -140.0), Vector3(1.2, 10.9, 200.0)]
## 鯉魚整張圖在世界裡多長（公尺；圖是 2:1，魚身約占八成長）。
const KOI_LENGTH := 1.15

var _half := 8.0
var _wall_thickness := 1.0


func setup(half: float, wall_thickness: float) -> void:
	_half = half
	_wall_thickness = wall_thickness


func _ready() -> void:
	_build_base()
	var koi: Array[Transform3D] = []
	for fish in KOI:
		koi.append(_flat_transform(Vector2(KOI_LENGTH, KOI_LENGTH * 0.5), deg_to_rad(fish.z), Vector3(fish.x, UNDERWATER_HEIGHT, fish.y)))
	_add_flat_group("Koi", KOI_TEXTURE, koi)
	_add_flat_group("Lilies", LILY_TEXTURE, _lily_transforms(LILIES))
	_add_flat_group("FlowerLilies", LILY_FLOWER_TEXTURE, _lily_transforms(FLOWER_LILIES))


## 荷葉清單（X, Z, 半徑）換成每片的位置與大小。影子畫在圖裡（朝畫面右下），所以不轉。
func _lily_transforms(lilies: Array[Vector3]) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for lily in lilies:
		var side := lily.z / LILY_RADIUS_IN_TEXTURE
		transforms.append(_flat_transform(Vector2(side, side), 0.0, Vector3(lily.x, LILY_HEIGHT, lily.y)))
	return transforms


## 一張平貼在水面上的圖：邊長 1 公尺的平面拉成 size（X, Z 公尺）、繞直立軸轉 yaw 弧度、放到 at。
func _flat_transform(size: Vector2, yaw: float, at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(size.x, 1.0, size.y)), at)


## 同一張圖的一組平面合成一個 MultiMesh（一次畫完）。
func _add_flat_group(group_name: String, texture: Texture2D, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.render_priority = RENDER_PRIORITY
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var group := MultiMeshInstance3D.new()
	group.name = group_name
	group.multimesh = multimesh
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)


## 圍牆外緣一圈石基，加上它落在右邊、下面水面的影子（光從畫面左上來）。整圈一個網格，顏色寫在頂點上。
func _build_base() -> void:
	var inner := _half + _wall_thickness - BASE_TUCK
	var outer := _half + _wall_thickness + BASE_REACH
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 上、下兩條橫跨整個寬度（含四個角），左、右兩條補中間。
	_add_base_block(surface, -outer, outer, -outer, -inner)
	_add_base_block(surface, -outer, outer, inner, outer)
	_add_base_block(surface, -outer, -inner, -inner, inner)
	_add_base_block(surface, inner, outer, -inner, inner)
	# 影子：右邊一條、下面一條，接成一個 L；左上那端縮進一個影子寬，像是斜斜投過去的。
	var far := outer + BASE_SHADOW_REACH
	var start := -outer + BASE_SHADOW_REACH
	_add_quad(
		surface, Vector3(outer, SHADOW_HEIGHT, start), Vector3(far, SHADOW_HEIGHT, start),
		Vector3(far, SHADOW_HEIGHT, far), Vector3(outer, SHADOW_HEIGHT, far), SHADOW_COLOR,
	)
	_add_quad(
		surface, Vector3(start, SHADOW_HEIGHT, outer), Vector3(outer, SHADOW_HEIGHT, outer),
		Vector3(outer, SHADOW_HEIGHT, far), Vector3(start, SHADOW_HEIGHT, far), SHADOW_COLOR,
	)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	# 每個面只從外面看得到，正反都畫就不用管頂點順序。
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var base := MeshInstance3D.new()
	base.name = "StoneBase"
	base.mesh = surface.commit()
	base.material_override = material
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)


## 石基的一塊：X 從 x0 到 x1、Z 從 z0 到 z1，頂面在 BASE_HEIGHT，側面往下到影子那層。
## 只畫看得到的面：頂面、朝鏡頭（+Z）、朝左（-X）、朝右（+X）。
func _add_base_block(surface: SurfaceTool, x0: float, x1: float, z0: float, z1: float) -> void:
	var top := BASE_HEIGHT
	var bottom := SHADOW_HEIGHT
	_add_quad(surface, Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), BASE_TOP_COLOR)
	_add_quad(surface, Vector3(x0, top, z1), Vector3(x1, top, z1), Vector3(x1, bottom, z1), Vector3(x0, bottom, z1), BASE_FRONT_COLOR)
	_add_quad(surface, Vector3(x0, top, z0), Vector3(x0, top, z1), Vector3(x0, bottom, z1), Vector3(x0, bottom, z0), BASE_FRONT_COLOR)
	_add_quad(surface, Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x1, bottom, z1), Vector3(x1, bottom, z0), BASE_SIDE_COLOR)


## 一個單色的四邊形（四個角照順序繞一圈）。
func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for point: Vector3 in [a, b, c, a, c, d]:
		surface.set_color(color)
		surface.add_vertex(point)
