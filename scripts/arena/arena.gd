class_name Arena
extends Node3D
## 正方形競技場：地面與地上的小點綴、四面牆、五叢草（GameConfig.grass_enabled 關掉就不放）、可破壞木箱（CRATE_CELLS，現在是空的、場上沒有）、場外幾個裝飾，以及出生點。
## 全部用內建幾何體，大小跟著 GameConfig.arena_half_size；地面、牆、角落柱子貼卡通貼圖。

const GROUND_SHADER := preload("res://shaders/ground.gdshader")
## 地面的卡通石板地圖磚（512x512，可無縫拼接，2026-12-17 用 Codex 生）。
const GROUND_TEXTURE_PATH := "tiles/floor.png"
## 平塗模式的地板一張圖在世界裡蓋多大（公尺）：第四版素色地板，16 公尺的場地剛好 2x2 張。
const FLAT_GROUND_TEXTURE_WORLD_SIZE := 8.0
## 平塗模式地板往牆外多鋪幾公尺（剛好藏在石頭圍欄底下，最矮的下排石頭也蓋得住）。
const FLAT_GROUND_UNDER_ROCKS := 0.45
## 平塗舊場景的地板磚（多米 2026-12-19：戰鬥地板也要一格一格方塊拼接，環境特效換格子就好）：
## 一塊磚＝一個場地格子（GRID_CELLS，約 1.23 公尺，跟牆塊、木箱、掉洞的格子同一套），整片是一個 MultiMesh。
## 外觀在 shaders/floor_tiles.gdshader；每塊磚可以單獨改外觀（set_tile_look）。
const FLOOR_TILE_SHADER := preload("res://shaders/floor_tiles.gdshader")
## 地板磚的顏色（AAP-64，多米定案）。整片同一個素色，不畫磚縫（多米 2026-12-19：平常要看不出拼接）。
const FLOOR_TILE_COLOR := Color("bb7547")
## 地板的石板紋路（多米 2026-12-20：地板有點太素，想要有點紋路）：整個場地一張圖、剛好蓋滿場地，
## tools/art/draw_flat_floor_cobble.py 畫的（圖照 16 公尺的場地畫，改場地大小要重畫）。只有平塗舊場景用，所以不走 Art.tex。
const FLOOR_PATTERN_TEXTURE := preload("res://assets/flat/tiles/floor_cobble.png")
## 每塊磚比格子多寬這麼多（公尺）：相鄰兩塊稍微疊一點，同色疊在一起看不出來，磚跟磚之間才不會因為小數誤差露出細縫。
const FLOOR_TILE_OVERLAP := 0.004
## 磚掉下去露出來的洞：朝前後的洞壁、朝左右的洞壁（暗一階）、洞底。
const FLOOR_PIT_WALL_COLOR := Color("71413b")
const FLOOR_PIT_WALL_SIDE_COLOR := Color("422433")
const FLOOR_PIT_BOTTOM_COLOR := Color("221c1a")
## 洞多深（公尺）＝一塊磚多厚：隔壁磚的側面剛好從地面一路到洞底，就是洞壁。
const FLOOR_PIT_DEPTH := 0.8
## 磚整塊掉下去要沉多深（公尺）：比洞深，歪著掉的磚角也藏得進洞底下面。
const FLOOR_TILE_DROP_DISTANCE := 1.2
## 場外的地面：從上往下看的深藍水面（512x512，可無縫拼接）。
const OUTER_TEXTURE_PATH := "tiles/floor_outside.png"
## 場外地面一張貼圖在世界裡蓋多大（公尺）。
const OUTER_TEXTURE_WORLD_SIZE := 8.0
## 平塗舊場景的場外是池塘（B 版陶土庭院，2026-12-22）：池水底色加短弧水紋，tools/art/draw_flat_env.py 畫的。
## 一張蓋 16 公尺（畫面上牆外只看得到幾公尺，看不出重複）。只有平塗舊場景用，所以不走 Art.tex。
## 石基、荷葉、鯉魚在 PondScenery。
const POND_WATER_TEXTURE := preload("res://assets/flat/tiles/pond_water.png")
const POND_WATER_WORLD_SIZE := 16.0
## 圍牆與角落柱子共用：側面一張、頂面一張的貼圖方塊。
const BOX_SHADER := preload("res://shaders/textured_box.gdshader")
## 方塊圍牆（平塗舊場景）、角柱加外框（描邊色、螢幕上固定像素粗細、方塊模式）。
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
## 方塊圍牆（第四版，多米 2026-12-17：之前那版一塊塊正方形的；深夜改成舊場景用、新場景用石頭）：
## 牆的外觀是一格一塊的方塊，塊跟塊之間留這麼寬的縫（公尺），每塊各自一圈外框。碰撞照舊是整面牆一個長方體。
const FLAT_WALL_BLOCK_GAP := 0.06
## 方塊圍牆的角柱多高（公尺）。多米 2026-12-20：圍欄四周的角看起來很奇怪（原本 1.4 高、側面一顆琥珀菱形，
## 高出來的那截跟旁邊的牆塊疊在一起、菱形被擋掉一半）→ 改成跟牆塊一樣高、側面跟牆塊同一張圖，四個角就是一塊普通的牆塊。
## 2026-12-22 B 版陶土庭院：角柱改回比牆高一截（照 docs/畫風規格-第三版.md），頂上一塊比柱身大一點的蓋石；
## 琥珀菱形畫在高出牆的那一截（tiles/post.png，中心離地 1.14 公尺），旁邊的牆塊擋不到。改高度要重畫 post.png。
const FLAT_POST_HEIGHT := 1.5
## 角柱頂上的蓋石：比柱身每邊多凸出多少、多厚（公尺）。
const FLAT_POST_CAP_OVERHANG := 0.1
const FLAT_POST_CAP_HEIGHT := 0.2
## 方塊圍牆與角柱的外框（多米 2026-12-20：牆也要像新地板那樣的畫風，不要粗描邊）：牆的暗面色、畫面上這麼多像素（原本是描邊色 3 像素）。
const FLAT_WALL_LINE_COLOR := Color("a08662")
const FLAT_WALL_LINE_PIXELS := 2.0
## 圍牆側面（正面看過去的紫色石磚牆，左右可接）；上緣是牆頂。
const WALL_SIDE_TEXTURE_PATH := "tiles/wall_side.png"
## 圍牆頂面（從上往下看的牆帽，左右可接）。
const WALL_TOP_TEXTURE_PATH := "tiles/wall_top.png"
## 角落柱子的一個側面（磚、金邊、紅色皇冠旗），每面剛好一張。
const POST_TEXTURE_PATH := "tiles/post.png"

const WALL_THICKNESS := 1.0
## 場地切成幾格（每邊）：一格 = 場地邊長 / 這個數（16 公尺 → 約 1.23 公尺，跟縮小前 22 公尺 18 格一樣大）。平塗模式的牆塊一塊一格寬。
const GRID_CELLS := 13
const WALL_HEIGHT := 0.9
const OUTER_SIZE := 120.0
const POST_SIZE := Vector3(1.5, 1.8, 1.5)
## 柱子頂面的金色（頂面不貼圖）。
const POST_TOP_COLOR := Color(0.95, 0.71, 0.23)
## 場外的大型裝飾（側面畫的 512x512，物體底部貼著圖片下緣、左右置中）：水晶、大石頭、樹。
const PROP_TEXTURE_PATHS: Array[String] = [
	"env/prop_crystal.png",
	"env/prop_boulder.png",
	"env/prop_tree.png",
]
## 場外裝飾在世界裡的寬度（公尺）。貼圖是正方形，高度一樣。
const PROP_WIDTH_MIN := 2.2
const PROP_WIDTH_MAX := 3.0
## 場內地上的小點綴（從上往下看的 256x256，置中）：1 紫石子、2 裂縫、3 粉花、4 黃葉、5 淺色碎石、6 乾草。
const FLOOR_DECO_TEXTURE_PATHS: Array[String] = [
	"env/floor_deco_1.png",
	"env/floor_deco_2.png",
	"env/floor_deco_3.png",
	"env/floor_deco_4.png",
	"env/floor_deco_5.png",
	"env/floor_deco_6.png",
]
## 抽圖的籤筒：裂縫（索引 1）放兩支，出現得稍微多一點。
const FLOOR_DECO_PICKS: Array[int] = [0, 1, 1, 2, 3, 4, 5]
const FLOOR_DECO_COUNT := 22
## 每片點綴的邊長（公尺）。
const FLOOR_DECO_SIZE_MIN := 0.5
const FLOOR_DECO_SIZE_MAX := 0.9
## 貼在地板上的高度（比安全區染色低）。
const FLOOR_DECO_HEIGHT := 0.008
## 稍微透一點，看起來像長在地板裡，不會搶走地板的可讀性。
const FLOOR_DECO_ALPHA := 0.85
## 離牆至少多遠、離草叢邊緣至少多遠、彼此至少隔多遠（公尺）。
const FLOOR_DECO_WALL_MARGIN := 0.6
const FLOOR_DECO_GRASS_MARGIN := 0.4
const FLOOR_DECO_SPACING := 1.2
## 固定亂數種子：每場地上的點綴都擺在同樣的位置。
const FLOOR_DECO_SEED := 20261217
## 出生點離中心的距離，占半邊長的比例。
const SPAWN_RATIO := 0.68
## 五叢草的位置（X, Z），每叢是半徑 GameConfig.grass_radius 的圓。
## 2026-12-17 場地縮到 16 公尺：位置照 8/11 等比例往內收。
const GRASS_SPOTS: Array[Vector2] = [
	Vector2(-4.4, -2.9), Vector2(4.4, 2.9), Vector2(-2.9, 4.7), Vector2(2.9, -4.7), Vector2(1.8, -1.8),
]

## 平塗舊場景的草叢（多米 2026-12-19：草叢放進拼接的格子內）：每叢佔幾塊完整的地板磚（欄, 列, 幾欄, 幾列），
## 邊界剛好落在磚的邊上，站在這些磚上就算在草裡（GrassPatch.floor_cells）。位置照 GRASS_SPOTS 就近對齊到格子，
## 順序也一樣（左上、右下、左下、右上、中間偏右上）；一共 26 塊磚（約 39 平方公尺，跟原本五個圓差不多）。
## 草叢彼此、草叢跟木箱之間至少空一格（GRASS_CRATE_GAP_CELLS）。其他畫風／新場景照舊用 GRASS_SPOTS 的圓。
const GRASS_CELL_RECTS: Array[Rect2i] = [
	Rect2i(1, 4, 3, 2),  # 左上：橫的 3x2
	Rect2i(9, 8, 3, 2),  # 右下：橫的 3x2
	Rect2i(3, 9, 2, 3),  # 左下：直的 2x3
	Rect2i(8, 1, 2, 2),  # 右上：2x2
	Rect2i(7, 4, 2, 2),  # 中間偏右上：2x2
]
## 木箱格跟草叢格至少隔幾格（Chebyshev 距離，2 = 中間空一格），木箱才不會貼著草叢。
const GRASS_CRATE_GAP_CELLS := 2

## 可破壞木箱（第四版，多米 2026-12-17 點頭的樣板）擺在哪些場地格子（13x13 格）。
## 現在是空的，場上沒有木箱（多米 2026-12-20：箱子想移除；要放回來把格子填回去即可，Crate、AI 繞箱、挑點避箱、
## 自動試玩的木箱那組都還留著，有木箱就會作用）。問號箱照舊由 ItemBoxSpawner 定時出。
## 原本的擺法：貼在圓草叢旁邊當掩體（不壓到草皮），單個、兩個並排，一共 7 個（場地縮到 16 公尺後從 9 個減到 7 個，
## 不然太擠）。不擋出生點、不放在場地中間（縮圈的圓心常在中間附近，中間要留空地打架）。
## 第一個（左邊中段那個單獨的）右邊要留空地，自動試玩拿它測擋路。
##	Vector2i(3, 7),                   # 左邊中段、左下草叢上面一個（右邊是空地）
##	Vector2i(4, 1), Vector2i(4, 2),   # 左上草叢上面、靠上牆兩個直排
##	Vector2i(10, 4), Vector2i(11, 4), # 右側中段、右邊草叢上面兩個並排
##	Vector2i(8, 11), Vector2i(9, 11), # 右下、下牆前面兩個並排
const CRATE_CELLS: Array[Vector2i] = []
## 木箱離草叢圓心至少多遠（公尺）：草皮半徑（含外緣葉尖）＋木箱半個對角線，箱子才不會壓到草皮。
const CRATE_GRASS_CLEARANCE := 2.45

var _half := 11.0
var _grass_patches: Array[GrassPatch] = []
var _crates: Array[Crate] = []
## 地板磚（平塗舊場景才有）：一格一個實例，第 cell.y * GRID_CELLS + cell.x 個；每塊磚自己的亂數（0～1）。
var _floor_tiles: MultiMesh
var _floor_tile_seeds := PackedFloat32Array()


func _ready() -> void:
	_half = Cfg.data.arena_half_size
	_build_ground()
	_build_walls()
	_build_grass()
	_build_crates()
	_build_floor_decos()
	_build_decorations()


## 四個角落＋四邊中點，共八個出生點。
func get_spawn_points() -> Array[Vector3]:
	var reach := _half * SPAWN_RATIO
	var points: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1)]:
		points.append(Vector3(corner.x * reach, 0.0, corner.y * reach))
	for side: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		points.append(Vector3(side.x * reach, 0.0, side.y * reach))
	return points


## count 個人的開場出生點：四個人站四個角，更多人就平均站成一圈（第一個是玩家，在左下）。
## 剛好在木箱上就往場中央挪，挪到放得下為止。
func spawn_points_for(count: int) -> Array[Vector3]:
	if count <= 4:
		return get_spawn_points().slice(0, count)
	var points: Array[Vector3] = []
	for i in count:
		var direction := Vector3(-1.0, 0.0, 1.0).normalized().rotated(Vector3.UP, TAU * i / count)
		var distance := _half * SPAWN_RATIO
		while distance > _half * 0.4 and Crate.blocks(get_tree(), direction * distance, Cfg.data.body_radius):
			distance -= 0.25
		points.append(direction * distance)
	return points


## 一格多寬（公尺）。
func cell_size() -> float:
	return _half * 2.0 / GRID_CELLS


## 方塊草叢的小格多寬（公尺）：場地格子（一塊地板磚）的一半，一塊磚上剛好 2x2 小格。
func floor_tile_size() -> float:
	return cell_size() * 0.5


## 地板小格的原點（場地左上角，世界座標 XZ）。草叢的小格照這個對齊。
func floor_tile_origin() -> Vector2:
	return Vector2(-_half, -_half)


## 場地格子 (欄, 列) 的中心（地面高度）。
func cell_center(cell: Vector2i) -> Vector3:
	var size := cell_size()
	return Vector3(-_half + (cell.x + 0.5) * size, 0.0, -_half + (cell.y + 0.5) * size)


## 場地的地板是不是一塊塊可以單獨控制的磚（平塗舊場景才是；其他畫風／場景是一整張地板）。
func has_floor_tiles() -> bool:
	return _floor_tiles != null


## 改一塊地板磚的外觀（只管畫面，碰撞與判定不在這裡）。環境特效用「換格子」做的入口。
## drop：掉下去幾成（0 在原位、1 整塊沉進洞裡看不到，露出洞壁與洞底）；shake：原地搖晃幾成；
## crack：裂縫長到幾成；tint：磚面要染的顏色，alpha 是染幾成（0 = 不染）。
func set_tile_look(cell: Vector2i, drop: float, shake: float, crack: float, tint: Color) -> void:
	assert(has_floor_tiles(), "這個場地沒有地板磚，先問 has_floor_tiles()")
	assert(cell.x >= 0 and cell.x < GRID_CELLS and cell.y >= 0 and cell.y < GRID_CELLS, "地板磚格子超出場地：%s" % cell)
	var index := cell.y * GRID_CELLS + cell.x
	_floor_tiles.set_instance_custom_data(
		index, Color(clampf(drop, 0.0, 1.0), clampf(shake, 0.0, 1.0), clampf(crack, 0.0, 1.0), _floor_tile_seeds[index])
	)
	_floor_tiles.set_instance_color(index, tint)


## 一塊地板磚變回原樣。
func reset_tile_look(cell: Vector2i) -> void:
	set_tile_look(cell, 0.0, 0.0, 0.0, Color(0.0, 0.0, 0.0, 0.0))


func get_grass_patches() -> Array[GrassPatch]:
	return _grass_patches


func get_crates() -> Array[Crate]:
	return _crates


func _build_crates() -> void:
	for cell in CRATE_CELLS:
		assert(cell.x >= 0 and cell.x < GRID_CELLS and cell.y >= 0 and cell.y < GRID_CELLS, "木箱格子超出場地：%s" % cell)
		if _block_fence():
			for rect in GRASS_CELL_RECTS:
				var gap := maxi(
					maxi(rect.position.x - cell.x, cell.x - (rect.end.x - 1)), maxi(rect.position.y - cell.y, cell.y - (rect.end.y - 1))
				)
				assert(gap >= GRASS_CRATE_GAP_CELLS, "木箱 %s 貼到草叢格 %s" % [cell, rect])
		else:
			for spot in GRASS_SPOTS:
				var at := cell_center(cell)
				assert(Vector2(at.x, at.z).distance_to(spot) >= CRATE_GRASS_CLEARANCE, "木箱 %s 壓到草叢 %s" % [cell, spot])
		var crate := Crate.new()
		crate.name = "Crate"
		crate.position = cell_center(cell)
		add_child(crate)
		_crates.append(crate)


## 換了整體風格（水燈夜、木版畫、果凍玩具）：水面、圍牆、角柱、牆外的東西由 LookScenery 蓋。「原本」與其他畫風照舊。
func _has_own_look() -> bool:
	return not Art.skin().is_classic()


func _build_ground() -> void:
	# 場外跟場內用同一支地面 shader，但亮度、對比、飽和都不動，照原圖畫出來。
	_build_outer_ground()
	_build_inner_ground()


## 牆外地面：兩種畫風都用各自的 floor_outside 圖（多米看了 3D 場景版，比較喜歡舊的外圍地面）；平塗舊場景改成池塘水面。
func _build_outer_ground() -> void:
	if _has_own_look():
		return
	var outer_material := ShaderMaterial.new()
	outer_material.shader = GROUND_SHADER
	# 平塗舊場景的場外是池塘水面；其他畫風／新場景照舊。
	outer_material.set_shader_parameter(&"ground_texture", POND_WATER_TEXTURE if _block_fence() else Art.tex(OUTER_TEXTURE_PATH))
	outer_material.set_shader_parameter(&"texture_world_size", POND_WATER_WORLD_SIZE if _block_fence() else OUTER_TEXTURE_WORLD_SIZE)
	outer_material.set_shader_parameter(&"brightness", 1.0)
	outer_material.set_shader_parameter(&"contrast", 1.0)
	outer_material.set_shader_parameter(&"desaturate", 0.0)
	if _block_fence():
		# 場內是地板磚：場外地面中間挖掉，磚掉下去才看得到洞底（不然這張地面會墊在洞裡）。
		outer_material.set_shader_parameter(&"cutout_half", _half)
	var outer_mesh := PlaneMesh.new()
	outer_mesh.size = Vector2(OUTER_SIZE, OUTER_SIZE)
	var outer := MeshInstance3D.new()
	outer.name = "OuterGround"
	outer.mesh = outer_mesh
	outer.material_override = outer_material
	outer.position.y = -0.05
	add_child(outer)


func _build_inner_ground() -> void:
	if _block_fence():
		_build_floor_tiles()
		return
	var ground_material := ShaderMaterial.new()
	ground_material.shader = GROUND_SHADER
	ground_material.set_shader_parameter(&"ground_texture", Art.tex(GROUND_TEXTURE_PATH))
	if Art.is_flat():
		# 平塗的地板圖畫的時候就是定稿顏色，不再壓暗、降對比、降飽和（卡通照 shader 預設值）。
		# 平塗地板一張圖畫的是 FLAT_GROUND_TEXTURE_WORLD_SIZE 公尺見方（卡通版是 shader 預設的 4 公尺）。
		ground_material.set_shader_parameter(&"texture_world_size", FLAT_GROUND_TEXTURE_WORLD_SIZE)
		ground_material.set_shader_parameter(&"brightness", 1.0)
		ground_material.set_shader_parameter(&"contrast", 1.0)
		ground_material.set_shader_parameter(&"desaturate", 0.0)
	var ground_mesh := PlaneMesh.new()
	# 平塗：地板一路鋪到牆外緣，石頭圍欄底下也是地板，石頭跟地板之間才不會露出外面的草地（多米：中間有接縫）。
	# 方塊圍牆（舊場景）地板鋪到牆內面就好；石頭圍欄（新場景）地板鋪到石頭底下。
	var ground_half := _half + FLAT_GROUND_UNDER_ROCKS if _rock_fence() else _half
	ground_mesh.size = Vector2(ground_half * 2.0, ground_half * 2.0)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = ground_mesh
	ground.material_override = ground_material
	add_child(ground)


## 平塗舊場景的地板：GRID_CELLS x GRID_CELLS 塊方磚拼成，一個 MultiMesh 一次畫完（手機上也只多一次繪製）。
## 每塊磚是一個方塊，頂面在地面高度、往下 FLOOR_PIT_DEPTH；最底下墊一張洞底色的平面，磚掉下去才看得到。
func _build_floor_tiles() -> void:
	var size := cell_size()
	var material := ShaderMaterial.new()
	material.shader = FLOOR_TILE_SHADER
	material.set_shader_parameter(&"top_color", FLOOR_TILE_COLOR)
	material.set_shader_parameter(&"use_floor_pattern", true)
	# 整體風格各有一張整個場地的地板圖，掉洞的顏色也跟著換（原本的風格拿到的就是上面那幾個常數）。
	var look := LookArena.current()
	material.set_shader_parameter(&"floor_pattern", look.texture("tiles/floor.png") if _has_own_look() else FLOOR_PATTERN_TEXTURE)
	material.set_shader_parameter(&"arena_half", _half)
	material.set_shader_parameter(&"wall_color", look.pit_wall)
	material.set_shader_parameter(&"wall_side_color", look.pit_wall_side)
	material.set_shader_parameter(&"crack_color", look.crack)
	material.set_shader_parameter(&"tile_size", size)
	material.set_shader_parameter(&"tile_depth", FLOOR_PIT_DEPTH)
	material.set_shader_parameter(&"drop_distance", FLOOR_TILE_DROP_DISTANCE)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size + FLOOR_TILE_OVERLAP, FLOOR_PIT_DEPTH, size + FLOOR_TILE_OVERLAP)
	_floor_tiles = MultiMesh.new()
	_floor_tiles.transform_format = MultiMesh.TRANSFORM_3D
	_floor_tiles.use_colors = true
	_floor_tiles.use_custom_data = true
	_floor_tiles.mesh = mesh
	_floor_tiles.instance_count = GRID_CELLS * GRID_CELLS
	# 固定種子：每場每塊磚的裂縫方向、搖晃節奏都一樣。
	var rng := RandomNumberGenerator.new()
	rng.seed = FLOOR_DECO_SEED + 2
	_floor_tile_seeds.resize(_floor_tiles.instance_count)
	for y in GRID_CELLS:
		for x in GRID_CELLS:
			var cell := Vector2i(x, y)
			var index := y * GRID_CELLS + x
			_floor_tile_seeds[index] = rng.randf()
			_floor_tiles.set_instance_transform(index, Transform3D(Basis.IDENTITY, cell_center(cell) - Vector3(0.0, FLOOR_PIT_DEPTH * 0.5, 0.0)))
			reset_tile_look(cell)
	var tiles := MultiMeshInstance3D.new()
	tiles.name = "FloorTiles"
	tiles.multimesh = _floor_tiles
	tiles.material_override = material
	tiles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 磚會往下沉、原地搖：可見範圍多留一點，不會被誤判成在畫面外。
	tiles.custom_aabb = AABB(
		Vector3(-_half - 1.0, -FLOOR_PIT_DEPTH - FLOOR_TILE_DROP_DISTANCE - 1.0, -_half - 1.0),
		Vector3(_half * 2.0 + 2.0, FLOOR_PIT_DEPTH + FLOOR_TILE_DROP_DISTANCE + 2.0, _half * 2.0 + 2.0),
	)
	add_child(tiles)

	var bottom_material := StandardMaterial3D.new()
	bottom_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bottom_material.albedo_color = look.pit_bottom
	var bottom_mesh := PlaneMesh.new()
	bottom_mesh.size = Vector2(_half * 2.0, _half * 2.0)
	var bottom := MeshInstance3D.new()
	bottom.name = "PitBottom"
	bottom.mesh = bottom_mesh
	bottom.material_override = bottom_material
	bottom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bottom.position.y = -FLOOR_PIT_DEPTH
	add_child(bottom)


## 場內地上的小點綴（石子、裂縫、花、葉子、乾草）：平貼在地板上的貼圖，不擋路、不影響玩法。
## 避開草叢、離牆留一段距離，彼此也不擠在一起。
## 平塗模式不放（第四版素色地板，多米要地上乾淨）。
func _build_floor_decos() -> void:
	if Art.is_flat():
		return
	var holder := Node3D.new()
	holder.name = "FloorDecos"
	add_child(holder)

	var rng := RandomNumberGenerator.new()
	rng.seed = FLOOR_DECO_SEED
	var grass_keep_out := Cfg.data.grass_radius + FLOOR_DECO_GRASS_MARGIN
	var placed: Array[Vector2] = []
	var count := FLOOR_DECO_COUNT
	var picks := FLOOR_DECO_PICKS
	# 抽到位置不合格就重抽；給足次數，抽不滿也不會卡住。
	var attempts := 0
	while placed.size() < count and attempts < count * 40:
		attempts += 1
		var side := rng.randf_range(FLOOR_DECO_SIZE_MIN, FLOOR_DECO_SIZE_MAX)
		var reach := _half - FLOOR_DECO_WALL_MARGIN - side * 0.5
		var spot := Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		if not _floor_deco_spot_ok(spot, grass_keep_out, placed):
			continue
		placed.append(spot)
		var texture := Art.tex(FLOOR_DECO_TEXTURE_PATHS[picks[rng.randi() % picks.size()]])
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_texture = texture
		material.albedo_color = Color(1.0, 1.0, 1.0, FLOOR_DECO_ALPHA)
		# 比安全區的染色還早畫，圈外的點綴才會跟地板一起被染到。
		material.render_priority = -2
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(side, side)
		var deco := MeshInstance3D.new()
		deco.name = "FloorDeco"
		deco.mesh = mesh
		deco.material_override = material
		# 平貼的東西不投影子。
		deco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deco.position = Vector3(spot.x, FLOOR_DECO_HEIGHT, spot.y)
		deco.rotation.y = rng.randf_range(0.0, TAU)
		holder.add_child(deco)


## 這個位置能不能放點綴：不在任何草叢附近，也不跟已經放的太近。
func _floor_deco_spot_ok(spot: Vector2, grass_keep_out: float, placed: Array[Vector2]) -> bool:
	for grass in GRASS_SPOTS:
		if spot.distance_to(grass) < grass_keep_out:
			return false
	for other in placed:
		if spot.distance_to(other) < FLOOR_DECO_SPACING:
			return false
	return true


func _build_walls() -> void:
	var length := _half * 2.0 + WALL_THICKNESS * 2.0
	var offset := _half + WALL_THICKNESS * 0.5
	_add_wall(Vector3(0.0, 0.0, -offset), Vector3(length, WALL_HEIGHT, WALL_THICKNESS))
	_add_wall(Vector3(0.0, 0.0, offset), Vector3(length, WALL_HEIGHT, WALL_THICKNESS))
	_add_wall(Vector3(-offset, 0.0, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, length))
	_add_wall(Vector3(offset, 0.0, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, length))


func _add_wall(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Wall"
	body.collision_layer = SlimeCharacter.WALL_LAYER
	body.collision_mask = 0
	body.position = center + Vector3(0.0, size.y * 0.5, 0.0)
	var shape := BoxShape3D.new()
	# 碰撞體加高，確保擋得住。
	shape.size = Vector3(size.x, 4.0, size.z)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	if _has_own_look():
		# 換了整體風格：四面牆的石頭在 LookWalls（一個網格）。
		return
	if _block_fence():
		_add_wall_blocks(body, size)
		return
	if _rock_fence():
		# 新場景：牆本身看不見，外觀是 NatureScenery 沿牆擺的石頭。
		return
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	# 側面高度剛好一張、寬度照貼圖比例沿長邊重複；頂面寬度剛好一張（牆厚）。
	# 比例從貼圖本身算，之後重生一張不同大小的圖也貼得剛好。
	var side_texture := Art.tex(WALL_SIDE_TEXTURE_PATH)
	var top_texture := Art.tex(WALL_TOP_TEXTURE_PATH)
	var side_aspect := float(side_texture.get_width()) / side_texture.get_height()
	var top_aspect := float(top_texture.get_width()) / top_texture.get_height()
	visual.material_override = _box_material(
		size,
		side_texture,
		top_texture,
		Vector2(WALL_HEIGHT * side_aspect, WALL_HEIGHT),
		Vector2(WALL_THICKNESS * top_aspect, WALL_THICKNESS),
	)
	body.add_child(visual)


## 平塗舊場景用方塊圍牆（多米 2026-12-17 深夜：舊、新場景的圍欄互換）。
func _block_fence() -> bool:
	return Art.is_flat() and not Art.is_new_scene()


## 平塗新場景用石頭圍欄（NatureScenery 的石牆、岩壁）。
func _rock_fence() -> bool:
	return Art.is_new_scene()


## 方塊圍牆：沿著牆的長邊一格一塊方塊（只鋪場地那一段，四個角是角柱），每面剛好貼一張圖。
func _add_wall_blocks(body: StaticBody3D, wall_size: Vector3) -> void:
	var along_x := wall_size.x > wall_size.z
	var cell := cell_size()
	var length := cell - FLAT_WALL_BLOCK_GAP
	var block_size := Vector3(length, WALL_HEIGHT, WALL_THICKNESS) if along_x else Vector3(WALL_THICKNESS, WALL_HEIGHT, length)
	var material := _box_material(
		block_size,
		Art.tex(WALL_SIDE_TEXTURE_PATH),
		Art.tex(WALL_TOP_TEXTURE_PATH),
		Vector2(length, WALL_HEIGHT),
		Vector2(length, WALL_THICKNESS),
	)
	var mesh := BoxMesh.new()
	mesh.size = block_size
	for i in GRID_CELLS:
		var offset := -_half + (i + 0.5) * cell
		var block := MeshInstance3D.new()
		block.name = "WallBlock"
		block.mesh = mesh
		block.material_override = material
		block.position = Vector3(offset, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, offset)
		body.add_child(block)


## 方塊圍牆的角柱：跟牆塊一樣厚、比牆高一截的方塊，每個側面一張角柱圖（高出牆的那截嵌一顆琥珀菱形）；
## 頂上一塊比柱身大一點的蓋石（側面、頂面跟牆塊同一張圖）。
func _add_flat_post(ground_point: Vector3) -> void:
	var size := Vector3(WALL_THICKNESS, FLAT_POST_HEIGHT, WALL_THICKNESS)
	var mesh := BoxMesh.new()
	mesh.size = size
	var post := MeshInstance3D.new()
	post.name = "CornerPost"
	post.mesh = mesh
	post.material_override = _box_material(
		size,
		Art.tex(POST_TEXTURE_PATH),
		Art.tex(WALL_TOP_TEXTURE_PATH),
		Vector2(size.x, size.y),
		Vector2(size.x, size.z),
	)
	post.position = ground_point + Vector3(0.0, size.y * 0.5, 0.0)
	add_child(post)
	var cap_width := WALL_THICKNESS + FLAT_POST_CAP_OVERHANG * 2.0
	var cap_size := Vector3(cap_width, FLAT_POST_CAP_HEIGHT, cap_width)
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = cap_size
	var cap := MeshInstance3D.new()
	cap.name = "CornerPostCap"
	cap.mesh = cap_mesh
	cap.material_override = _box_material(
		cap_size,
		Art.tex(WALL_SIDE_TEXTURE_PATH),
		Art.tex(WALL_TOP_TEXTURE_PATH),
		Vector2(cap_size.x, cap_size.y),
		Vector2(cap_size.x, cap_size.z),
	)
	cap.position = ground_point + Vector3(0.0, FLAT_POST_HEIGHT + FLAT_POST_CAP_HEIGHT * 0.5, 0.0)
	add_child(cap)


func _build_grass() -> void:
	if not Cfg.data.grass_enabled:
		# 草叢關掉（預設；-- --grass 才放）：場上沒有草，get_grass_patches() 是空的。
		return
	if _block_fence():
		# 平塗舊場景：每叢佔幾塊完整的地板磚，草叢中心是那幾塊磚的正中間。
		var size := cell_size()
		for rect in GRASS_CELL_RECTS:
			assert(
				rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= GRID_CELLS and rect.end.y <= GRID_CELLS,
				"草叢格子超出場地：%s" % rect,
			)
			var patch := GrassPatch.new()
			patch.name = "GrassPatch"
			patch.tile_size = floor_tile_size()
			patch.tile_origin = floor_tile_origin()
			patch.floor_cell_size = size
			patch.floor_origin = floor_tile_origin()
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					patch.floor_cells.append(Vector2i(x, y))
			var middle := Vector2(rect.position) + Vector2(rect.size) * 0.5
			patch.position = Vector3(-_half + middle.x * size, 0.0, -_half + middle.y * size)
			add_child(patch)
			_grass_patches.append(patch)
		return
	for spot in GRASS_SPOTS:
		var patch := GrassPatch.new()
		patch.name = "GrassPatch"
		patch.tile_size = floor_tile_size()
		patch.tile_origin = floor_tile_origin()
		patch.position = Vector3(spot.x, 0.0, spot.y)
		add_child(patch)
		_grass_patches.append(patch)


## 場外裝飾：四角的柱子，加上幾個水晶、大石頭、樹。都在牆外，不影響走位。
func _build_decorations() -> void:
	if Art.is_new_scene():
		# 新場景：石頭圍欄（NatureScenery）＋牆外花草樹叢、場內牆邊碎石（LushScenery）。
		var fence := NatureScenery.new()
		fence.name = "NatureScenery"
		fence.setup(_half, WALL_THICKNESS)
		add_child(fence)
		var lush := LushScenery.new()
		lush.name = "LushScenery"
		lush.setup(
			_half,
			WALL_THICKNESS,
			GRASS_SPOTS,
			CRATE_CELLS.map(func(cell: Vector2i) -> Vector3: return cell_center(cell)),
			LushScenery.ROCK_FENCE_CLEARANCE,
		)
		add_child(lush)
		return
	if _has_own_look():
		var scenery := LookScenery.new()
		scenery.name = "LookScenery"
		scenery.setup(_half, WALL_THICKNESS)
		add_child(scenery)
		return
	if Art.is_flat():
		# 平塗舊場景：四角方塊角柱（圍牆是 _add_wall_blocks）＋牆外池塘（石基、荷葉、鯉魚）。
		var corner_at := _half + WALL_THICKNESS * 0.5
		for sign_pair: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_add_flat_post(Vector3(sign_pair.x * corner_at, 0.0, sign_pair.y * corner_at))
		var pond := PondScenery.new()
		pond.name = "PondScenery"
		pond.setup(_half, WALL_THICKNESS)
		add_child(pond)
		return
	var corner := _half + WALL_THICKNESS * 0.5
	for sign_pair: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var post_mesh := BoxMesh.new()
		post_mesh.size = POST_SIZE
		var post := MeshInstance3D.new()
		post.name = "CornerPost"
		post.mesh = post_mesh
		# 每個側面剛好一張柱子圖；頂面不貼圖，塗金色。
		var post_texture := Art.tex(POST_TEXTURE_PATH)
		var post_material := _box_material(
			POST_SIZE, post_texture, post_texture, Vector2(POST_SIZE.x, POST_SIZE.y), Vector2(POST_SIZE.x, POST_SIZE.z)
		)
		post_material.set_shader_parameter(&"top_use_color", true)
		post_material.set_shader_parameter(&"top_color", POST_TOP_COLOR)
		post.material_override = post_material
		post.position = Vector3(sign_pair.x * corner, POST_SIZE.y * 0.5, sign_pair.y * corner)
		add_child(post)

	var outside := _half + 2.6
	var spots: Array[Vector3] = [
		Vector3(-outside, 0.0, -4.0), Vector3(outside, 0.0, 3.0), Vector3(-4.5, 0.0, -outside),
		Vector3(5.0, 0.0, -outside - 0.6), Vector3(-outside - 0.5, 0.0, 5.5), Vector3(outside, 0.0, -6.0),
	]
	# 固定種子：每場大小、左右翻面都一樣。
	var rng := RandomNumberGenerator.new()
	rng.seed = FLOOR_DECO_SEED + 1
	for i in spots.size():
		# 水晶、石頭、樹輪流放，相鄰兩個不會一樣。
		var texture := Art.tex(PROP_TEXTURE_PATHS[i % PROP_TEXTURE_PATHS.size()])
		var width := rng.randf_range(PROP_WIDTH_MIN, PROP_WIDTH_MAX)
		var prop := Sprite3D.new()
		prop.name = "OutsideProp"
		prop.texture = texture
		prop.pixel_size = width / texture.get_width()
		# 只繞直立軸轉向鏡頭，東西不會往後倒。
		prop.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		# 半透明的邊直接切掉，不用排前後順序。
		prop.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		prop.shaded = false
		prop.flip_h = rng.randf() < 0.5
		# 圖片往上挪半張高：節點放在地面上，物體的底部剛好貼地。
		prop.centered = true
		prop.offset = Vector2(0.0, texture.get_height() * 0.5)
		prop.position = spots[i]
		add_child(prop)


## 貼圖方塊的材質（textured_box.gdshader）。tile 是一張貼圖在面上蓋多大（公尺），細節見 shader 開頭。
func _box_material(
	box_size: Vector3, side_texture: Texture2D, top_texture: Texture2D, side_tile: Vector2, top_tile: Vector2
) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BOX_SHADER
	material.set_shader_parameter(&"box_size", box_size)
	material.set_shader_parameter(&"side_texture", side_texture)
	material.set_shader_parameter(&"top_texture", top_texture)
	material.set_shader_parameter(&"side_tile", side_tile)
	material.set_shader_parameter(&"top_tile", top_tile)
	if Art.is_flat():
		# 平塗（第四版方塊圍牆與角柱）：只有朝畫面右邊的面暗一階，其他面照貼圖原色；加一圈描邊色外框。
		material.set_shader_parameter(&"flat_style", true)
		material.set_shader_parameter(&"flat_side_texture", side_texture)
		material.set_shader_parameter(&"use_flat_side_texture", true)
		var outline_material := ShaderMaterial.new()
		outline_material.shader = FLAT_OUTLINE_SHADER
		outline_material.set_shader_parameter(&"box_mode", true)
		outline_material.set_shader_parameter(&"use_line_color", true)
		outline_material.set_shader_parameter(&"line_color", FLAT_WALL_LINE_COLOR)
		outline_material.set_shader_parameter(&"pixels_720", FLAT_WALL_LINE_PIXELS)
		material.next_pass = outline_material
	return material
