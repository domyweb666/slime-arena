class_name GrassPatch
extends Node3D
## 草叢：地上一塊圓形草皮，上面長著一撮撮草（側面畫的貼圖，左右永遠轉向鏡頭）。站在裡面的人會隱身（規則在 StealthSystem）。
## 被跳斬砸到會壓平一陣子，這段時間藏不了人，之後自己長回來。
## 半徑與長回來的時間在 GameConfig 的「草叢」。
## 卡通、平塗兩種畫風用同一套圖（tools/art/draw_flat_grass.py，草方塊那組配色），插法也一樣。

## 一撮草的側面圖（512x512，草的底部貼著圖片下緣、左右置中）：1 矮寬、2 高瘦、3 中等。
## 圖照畫面比例畫好再直向拉長，BILLBOARD_FIXED_Y 壓扁之後剛好是畫的樣子，不用另外拉高。
const TUFT_TEXTURE_PATHS: Array[String] = [
	"env/grass_tuft_1.png",
	"env/grass_tuft_2.png",
	"env/grass_tuft_3.png",
]
## 從上往下看的圓形草皮（圓的直徑約等於圖寬，圓外透明）。
const BASE_TEXTURE_PATH := "env/grass_base.png"
## 壓平後的草皮：一樣的圓，草葉倒向同一邊、沒有亮色。
const FLAT_TEXTURE_PATH := "env/grass_flat.png"

const TUFT_COUNT := 7
## 每撮草在世界裡的寬度（公尺）。貼圖是正方形，高度一樣。寬度上限要讓半張寬留在草皮半徑（GameConfig.grass_radius）裡。
const TUFT_WIDTH_MIN := 1.7
const TUFT_WIDTH_MAX := 2.3
## 草皮比半徑大一點：圖片外緣是一圈葉尖，放大一點看起來才剛好蓋滿。
const BASE_SIZE_RATIO := 1.08
## 底下那塊圓的高度：比安全區染色、影子、其他地面標記都低。
const BASE_HEIGHT := 0.015
## 草撮整體往前（+Z，靠鏡頭）挪多少公尺：草撮的圖往畫面上方長，會蓋住草皮後半，往前挪草皮前半才不會空著。
## 挪完最前面那撮的底還在圓裡（半徑 − 最窄半張寬 + 這個數 < 半徑）。
const TUFT_FORWARD_SHIFT := 0.5
## 向日葵種子排列用的黃金角（弧度），照這個角度一撮撮往外繞會散得很平均。
const GOLDEN_ANGLE := 2.39996
## 被壓平時草撮的高度縮到幾成（縮完整撮藏起來，只留踩扁的草皮）。
const FLAT_HEIGHT_SCALE := 0.12
const REGROW_TWEEN_TIME := 0.4
## 碎草的顏色：草撮前排的草綠。
const SCRAP_COLOR := FlatPalette.GRASS_BLOCK
## 平塗的 3D 草叢（EEE 葉子包草 1、草 2，見 NatureKit）：中間那叢用哪種、多高（公尺；多米 2026-12-17 深夜：草太高，要小小的，1.05 → 0.6），
## 以及三圈（離中心占半徑幾成、幾叢、用哪幾種、多高；多米 2026-12-17 深夜：只放草之後太稀，補密到 1＋5＋9＋13 叢，外圈貼著範圍邊緣排，看得出能躲的範圍）。高度實際在這個數的九成到十一成之間。
const GRASS_CENTER_MODEL := "Low_Poly_Grass_001"
const GRASS_TALL_HEIGHT := 0.6
const GRASS_RINGS: Array[Dictionary] = [
	{"at": 0.35, "count": 5, "models": ["Low_Poly_Grass_001", "Low_Poly_Grass_002"], "height": 0.58},
	{"at": 0.65, "count": 9, "models": ["Low_Poly_Grass_002", "Low_Poly_Grass_001"], "height": 0.52},
	{"at": 0.92, "count": 13, "models": ["Low_Poly_Grass_001", "Low_Poly_Grass_002"], "height": 0.45},
]

## 平塗舊場景的方塊草叢（多米 2026-12-17 深夜：參考 arcade_grass，變成正方形組塊）：草叢的圓範圍切成小方格，
## 一格一叢 GrassClump（粗草葉、根深尖亮），格子中心在圓裡（往內縮 TILE_EDGE_MARGIN）的才放，外輪廓是一階一階的方塊。
## 一叢比一格寬一點，相鄰的疊在一起變成實心的方塊；草要小小的，所以整片一樣矮。
## 2026-12-19（多米：草叢也放在拼接的格子內）：Arena 有給 floor_cells 時，草叢佔的是那幾塊完整的地板磚
## （一塊磚上 2x2 小格），能躲的範圍、壓平的範圍也照那幾塊磚算（contains／distance_to_point）；沒給才是圓。
const TILE_SIZE := 0.6
const TILE_CLUMP_WIDTH := 1.15
const TILE_HEIGHT := 0.62
const TILE_EDGE_MARGIN := 0.1
## 方塊草叢的實心底座（參考荒野亂鬥：草格子本身是一塊深綠方塊，葉子長在上面，看不到地板）：多高、什麼顏色。
## 只有外圍沒鄰格的那一邊才有側面，整叢是一整塊。葉子顏色往中間色收（TILE_LEAF_CONTRAST），整片接近同一個綠。
const TILE_BODY_HEIGHT := 0.3
## 外圍描邊多寬（公尺，貼地那圈深色比格子多出來的寬度）。
const TILE_BORDER := 0.07
const TILE_BODY_COLOR := Color("23674e")
const TILE_LEAF_MID := Color("328464")
const TILE_LEAF_CONTRAST := 0.45

## 新場景的堆疊草叢（GrassClump）：一叢多寬（公尺）、相鄰兩叢中心隔多遠（六角形排列，小於寬度才會疊在一起）、
## 高度（中間高、外圈矮，實際再乘 0.92～1.08）、整叢離草皮圓邊至少留多少。
const CLUMP_WIDTH := 1.12
const CLUMP_SPACING := 0.62
const CLUMP_CENTER_HEIGHT := 1.1
const CLUMP_EDGE_HEIGHT := 0.8
const CLUMP_EDGE_MARGIN := 0.36
## 新場景草叢沒被壓平時，底下那塊圓草皮縮到幾成（藏在草叢根部當深色底，不露出一圈尖尖的外緣）；壓平時照原大小。
const CLUMP_BASE_SCALE := 0.82

## 方塊草叢的小格對齊地板棋盤格（Arena 建草叢時設）：一格多寬、格子原點（世界 XZ）。沒設就用 TILE_SIZE、以草叢中心對齊。
var tile_size := 0.0
var tile_origin := Vector2.ZERO
## 這叢草佔哪幾塊地板磚（場地格子，Arena 建草叢時設；空的 = 圓形草叢，範圍是半徑 grass_radius 的圓）、
## 一塊磚多寬（公尺）、格子原點（世界 XZ）。
var floor_cells: Array[Vector2i] = []
var floor_cell_size := 0.0
var floor_origin := Vector2.ZERO
var _cfg: GameConfig
var _base_material: StandardMaterial3D
var _base: MeshInstance3D
## 方塊草叢的葉子（壓平時藏起來；底座留著壓扁）。
var _leaves: Node3D
static var _tile_leaf_material: ShaderMaterial
static var _tile_body_material: ShaderMaterial
var _blades: Node3D
var _flattened := false
var _regrow_left := 0.0
var _regrow_tween: Tween
## 場地事件「草叢起火」（GrassFire 設）：燒的時候、燒光的時候藏不了人。
var _fire_blocks_hiding := false


func _ready() -> void:
	_cfg = Cfg.data
	# 平塗舊場景（定案）只放草（多米 2026-12-17 深夜：不要外面那圈、也不要綠色地板）：不鋪底下的圓草皮，
	# 壓平時葉子藏起來、底座壓扁成一塊扁草墊（scale.y = FLAT_HEIGHT_SCALE），看得出這叢被踩過。
	if not (Art.is_flat() and not Art.is_new_scene()):
		_build_base()
	_build_blades()
	_apply_look(false)


func _process(delta: float) -> void:
	if not _flattened:
		return
	_regrow_left -= delta
	if _regrow_left <= 0.0:
		_regrow()


## 這個點（只看 XZ）在不在這叢草的範圍內：佔地板磚的草叢看站在哪塊磚上，圓形草叢看離中心多遠。
func contains(point: Vector3) -> bool:
	if not floor_cells.is_empty():
		var cell := Vector2i(((Vector2(point.x, point.z) - floor_origin) / floor_cell_size).floor())
		return floor_cells.has(cell)
	var offset := point - global_position
	offset.y = 0.0
	return offset.length() <= _cfg.grass_radius


## 這個點（只看 XZ）離這叢草的邊多遠；在草裡是 0。
func distance_to_point(point: Vector3) -> float:
	if floor_cells.is_empty():
		var offset := point - global_position
		offset.y = 0.0
		return maxf(offset.length() - _cfg.grass_radius, 0.0)
	var flat := Vector2(point.x, point.z)
	var nearest := INF
	for cell in floor_cells:
		var low := floor_origin + Vector2(cell) * floor_cell_size
		var high := low + Vector2.ONE * floor_cell_size
		nearest = minf(nearest, flat.distance_to(flat.clamp(low, high)))
	return nearest


## 這叢草最遠伸到離中心多遠（公尺）：圓形是半徑，佔地板磚的是最遠那個磚角。
func reach() -> float:
	if floor_cells.is_empty():
		return _cfg.grass_radius
	var center := Vector2(global_position.x, global_position.z)
	var farthest := 0.0
	for cell in floor_cells:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			farthest = maxf(farthest, center.distance_to(floor_origin + (Vector2(cell) + corner) * floor_cell_size))
	return farthest


## 現在藏不藏得了人（被壓平的期間藏不了）。
func conceals() -> bool:
	return not _flattened and not _fire_blocks_hiding


## 場地事件「草叢起火」：燒起來、燒光時設 true（藏不了人，裡面的人被逼現形），長回來設 false。外觀由 GrassFire 管。
func set_fire_blocks_hiding(on: bool) -> void:
	_fire_blocks_hiding = on


## 被跳斬砸到：草瞬間壓扁、草皮換成踩扁的那張、噴幾片碎草，過一陣子自己長回來。已經壓平時再砸會重新計時。
## 場地事件燒著或燒光的時候沒草可壓，什麼都不做（不然燒完長回來後還會被壓平計時卡住）。
func flatten() -> void:
	if _fire_blocks_hiding:
		return
	_flattened = true
	_regrow_left = _cfg.grass_regrow_time
	if _regrow_tween != null:
		_regrow_tween.kill()
	_blades.scale = Vector3(1.0, FLAT_HEIGHT_SCALE, 1.0)
	_apply_look(true)
	_spawn_scraps()


func _regrow() -> void:
	_flattened = false
	_apply_look(false)
	_regrow_tween = create_tween()
	_regrow_tween.tween_property(_blades, ^"scale", Vector3.ONE, REGROW_TWEEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 壓平時草皮換成踩扁的那張、草撮藏起來（壓扁的草撮只剩一條條亂線），一眼看得出這叢現在藏不了人；長回來再換回去。
## 草撮不調亮暗，顏色照圖（色票色）。
func _apply_look(flat: bool) -> void:
	if _base == null:
		_blades.visible = true
		if _leaves != null:
			_leaves.visible = not flat
		return
	_base_material.albedo_texture = Art.tex(FLAT_TEXTURE_PATH if flat else BASE_TEXTURE_PATH)
	_blades.visible = not flat
	if Art.is_new_scene():
		_base.scale = Vector3.ONE * (1.0 if flat else CLUMP_BASE_SCALE)


func _spawn_scraps() -> void:
	var scraps := ParticleBurst.Spec.new()
	scraps.color = SCRAP_COLOR
	scraps.amount = 10
	scraps.lifetime = 0.5
	scraps.speed_min = 3.0
	scraps.speed_max = 6.5
	scraps.direction = Vector3.UP
	scraps.spread = 65.0
	scraps.size = 0.18
	ParticleBurst.spawn(self, Vector3.UP * 0.2, scraps)


func _build_base() -> void:
	_base_material = StandardMaterial3D.new()
	_base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 比安全區的染色還早畫，圈外的草叢才會跟地板一起被染到。
	_base_material.render_priority = -2
	var side := _cfg.grass_radius * 2.0 * BASE_SIZE_RATIO
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(side, side)
	_base = MeshInstance3D.new()
	_base.name = "Base"
	_base.mesh = mesh
	_base.material_override = _base_material
	_base.position.y = BASE_HEIGHT
	add_child(_base)


func _build_blades() -> void:
	_blades = Node3D.new()
	_blades.name = "Blades"
	add_child(_blades)

	# 用自己的位置當亂數種子：每次開場草都長得一樣，五叢彼此又不一樣。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	if Art.is_new_scene():
		_build_clumps(rng)
		return
	if Art.is_flat():
		_build_tiles(rng)
		return
	assert(TUFT_FORWARD_SHIFT < TUFT_WIDTH_MIN * 0.5, "草撮往前挪太多，最前面那撮會跑出草皮")
	assert(TUFT_WIDTH_MAX * 0.5 < _cfg.grass_radius, "草撮半張寬 %.2f 超出草皮半徑 %.2f" % [TUFT_WIDTH_MAX * 0.5, _cfg.grass_radius])
	for i in TUFT_COUNT:
		var texture := Art.tex(TUFT_TEXTURE_PATHS[rng.randi() % TUFT_TEXTURE_PATHS.size()])
		var width := rng.randf_range(TUFT_WIDTH_MIN, TUFT_WIDTH_MAX)
		# 圖片左右各一半寬要留在圓裡面，所以越寬的那撮能離中心越近。
		var reach := maxf(_cfg.grass_radius - width * 0.5, 0.0)
		var from_center := sqrt((i + 0.5) / TUFT_COUNT) * reach
		var angle := i * GOLDEN_ANGLE + rng.randf_range(-0.35, 0.35)
		var tuft := Sprite3D.new()
		tuft.name = "Tuft"
		tuft.texture = texture
		tuft.pixel_size = width / texture.get_width()
		# 只繞直立軸轉向鏡頭，草不會往後倒。
		tuft.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		# 半透明的邊直接切掉，不用排前後順序，疊在一起也不會亂。
		tuft.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		tuft.shaded = false
		tuft.flip_h = rng.randf() < 0.5
		# 圖片往上挪半張高：節點放在地面上，草的底部剛好貼地。
		tuft.centered = true
		tuft.offset = Vector2(0.0, texture.get_height() * 0.5)
		tuft.position = Vector3(cos(angle) * from_center, 0.0, sin(angle) * from_center + TUFT_FORWARD_SHIFT)
		_blades.add_child(tuft)


## 平塗（2026-12-17 場景大改造）：草叢是一叢叢 3D 低多邊形草（EEE 葉子包草 1、草 2，上色成草綠，見 NatureKit）。
## 多米看了灌木版說「很不像草」改成長葉草，後來換成他挑的 EEE 草：中間一叢、內圈三叢、外圈五叢矮的（多米：草要稀疏）。
## 全部放在 _blades 底下，壓平、長回來的動畫照舊。每叢都縮到整叢留在草皮圓裡（半徑 grass_radius）。
func _build_bushes(rng: RandomNumberGenerator) -> void:
	var radius := _cfg.grass_radius
	_spawn_grass(rng, GRASS_CENTER_MODEL, Vector3.ZERO, GRASS_TALL_HEIGHT)
	for ring in GRASS_RINGS:
		var count: int = ring["count"]
		var start := rng.randf() * TAU
		for i in count:
			var model: String = ring["models"][i % ring["models"].size()]
			var height: float = ring["height"] * rng.randf_range(0.9, 1.1)
			var size := NatureKit.size_of(model)
			# 草葉往外撇，隨機轉向時最寬是底面的對角線，用對角線的一半算才保證整叢留在圓裡。
			var half_width := Vector2(size.x, size.z).length() * height / size.y * 0.5
			var reach := minf(radius * ring["at"], radius - half_width)
			var angle := start + TAU * i / count + rng.randf_range(-0.2, 0.2)
			_spawn_grass(rng, model, Vector3(cos(angle), 0.0, sin(angle)) * maxf(reach, 0.0), height)


func _spawn_grass(rng: RandomNumberGenerator, model: String, at: Vector3, height: float) -> void:
	var scale := height / NatureKit.size_of(model).y
	NatureKit.spawn(_blades, model, at, rng.randf() * TAU, scale, NatureKit.Look.GRASS)


## 新場景（多米 2026-12-17 晚：草要像 arcade_grass 那樣堆疊）：草皮圓裡用六角形排滿一叢叢 GrassClump，
## 叢跟叢的間距比一叢的寬度小，疊成一整團；中間高、外圈矮，外輪廓是不規則的圓。整團放在 _blades 底下，壓平動畫照舊。
func _build_clumps(rng: RandomNumberGenerator) -> void:
	var reach := _cfg.grass_radius - CLUMP_EDGE_MARGIN
	var row_step := CLUMP_SPACING * sqrt(3.0) * 0.5
	var rows := int(ceil(reach / row_step))
	var spots: Array[Vector2] = []
	for row in range(-rows, rows + 1):
		var shift := CLUMP_SPACING * 0.5 if posmod(row, 2) == 1 else 0.0
		var columns := int(ceil(reach / CLUMP_SPACING)) + 1
		for column in range(-columns, columns + 1):
			var spot := Vector2(column * CLUMP_SPACING + shift, row * row_step)
			spot += Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.08, 0.08))
			if spot.length() <= reach:
				spots.append(spot)
	# 從後面（-Z）排到前面，前面的草蓋在後面的上面（不透明，排序只是讓節點順序好讀）。
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	var material := GrassClump.material()
	for spot in spots:
		var t := clampf(spot.length() / maxf(reach, 0.01), 0.0, 1.0)
		var height := lerpf(CLUMP_CENTER_HEIGHT, CLUMP_EDGE_HEIGHT, t * t) * rng.randf_range(0.92, 1.08)
		var clump := MeshInstance3D.new()
		clump.name = "Clump"
		clump.mesh = GrassClump.mesh(rng.randi() % GrassClump.VARIANTS)
		clump.material_override = material
		clump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clump.position = Vector3(spot.x, 0.0, spot.y)
		clump.rotation.y = rng.randf() * TAU
		clump.scale = Vector3(CLUMP_WIDTH, height, CLUMP_WIDTH)
		_blades.add_child(clump)


## 平塗舊場景：草叢佔的地板磚（floor_cells）每塊鋪 2x2 小格；沒給 floor_cells 就在圓範圍裡排滿小格（見 TILE_SIZE 那段）。
## 底下一整塊實心深綠底座（外圍才有側面），上面一格一叢低對比的 GrassClump。
func _build_tiles(rng: RandomNumberGenerator) -> void:
	if tile_size <= 0.0:
		tile_size = TILE_SIZE
		tile_origin = Vector2(position.x, position.z)
	var cells: Dictionary[Vector2i, bool] = {}
	if not floor_cells.is_empty():
		assert(
			is_equal_approx(tile_size * 2.0, floor_cell_size) and tile_origin.is_equal_approx(floor_origin),
			"方塊草叢的小格要是地板磚的一半、同一個原點",
		)
		for floor_cell in floor_cells:
			for sub: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				cells[floor_cell * 2 + sub] = true
	else:
		var tile_reach := _cfg.grass_radius - TILE_EDGE_MARGIN
		# 草叢中心落在哪一格，往四周找格子中心在圓裡的格。
		var center_cell := Vector2i(((Vector2(position.x, position.z) - tile_origin) / tile_size).floor())
		var span := int(ceil(tile_reach / tile_size)) + 1
		for row in range(-span, span + 1):
			for column in range(-span, span + 1):
				var cell := center_cell + Vector2i(column, row)
				if _tile_center(cell).length() <= tile_reach:
					cells[cell] = true
	_blades.add_child(_tile_body(cells))
	_leaves = Node3D.new()
	_leaves.name = "Leaves"
	_blades.add_child(_leaves)
	var spots: Array[Vector2] = []
	for cell in cells:
		spots.append(_tile_center(cell))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for spot in spots:
		var clump := MeshInstance3D.new()
		clump.name = "Tile"
		clump.mesh = GrassClump.mesh(rng.randi() % GrassClump.VARIANTS)
		clump.material_override = _tile_leaves_material()
		clump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clump.position = Vector3(spot.x, TILE_BODY_HEIGHT * 0.5, spot.y)
		# 只轉 90 度的倍數，方格的邊才整齊。
		clump.rotation.y = (rng.randi() % 4) * PI * 0.5
		clump.scale = Vector3(TILE_CLUMP_WIDTH, TILE_HEIGHT * rng.randf_range(0.95, 1.05), TILE_CLUMP_WIDTH)
		_leaves.add_child(clump)


## 這一格的中心（相對草叢中心，XZ）。
func _tile_center(cell: Vector2i) -> Vector2:
	return tile_origin + (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size - Vector2(position.x, position.z)


## 底座：每格一個頂面，外圍沒鄰格的邊才補側面，整叢是一整塊（格跟格之間沒有縫、沒有內牆）。
func _tile_body(cells: Dictionary[Vector2i, bool]) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := TILE_BODY_HEIGHT
	var half := tile_size * 0.5
	for cell in cells:
		var c := _tile_center(cell)
		var x0 := c.x - half
		var x1 := c.x + half
		var z0 := c.y - half
		var z1 := c.y + half
		_quad(tool, Vector3(x0, h, z0), Vector3(x1, h, z0), Vector3(x1, h, z1), Vector3(x0, h, z1))
		if not cells.has(cell + Vector2i(0, 1)):
			_quad(tool, Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3(x1, 0, z1), Vector3(x0, 0, z1))
		if not cells.has(cell + Vector2i(0, -1)):
			_quad(tool, Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3(x0, 0, z0), Vector3(x1, 0, z0))
		if not cells.has(cell + Vector2i(1, 0)):
			_quad(tool, Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1))
		if not cells.has(cell + Vector2i(-1, 0)):
			_quad(tool, Vector3(x0, h, z0), Vector3(x0, h, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0))
	# 外圍一圈描邊（多米：參考荒野亂鬥草叢外圍那圈深色）：貼地一層描邊色，每格往外多 TILE_BORDER，
	# 葉子蓋不住，看起來是整叢方塊外面一圈深色。描在底座模型上會被葉子蓋掉，所以畫在地上。
	var border := SurfaceTool.new()
	border.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell in cells:
		var c := _tile_center(cell)
		var e := half + TILE_BORDER
		var y := BASE_HEIGHT
		_quad(border, Vector3(c.x - e, y, c.y - e), Vector3(c.x + e, y, c.y - e), Vector3(c.x + e, y, c.y + e), Vector3(c.x - e, y, c.y + e))
	var border_material := StandardMaterial3D.new()
	border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border_material.albedo_color = FlatPalette.INK
	border_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var border_mesh := MeshInstance3D.new()
	border_mesh.name = "Border"
	border_mesh.mesh = border.commit()
	border_mesh.material_override = border_material
	border_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blades.add_child(border_mesh)
	tool.generate_normals()
	if _tile_body_material == null:
		_tile_body_material = ShaderMaterial.new()
		_tile_body_material.shader = NatureKit.TOON_SHADER
		_tile_body_material.set_shader_parameter(&"use_atlas", false)
		_tile_body_material.set_shader_parameter(&"base_color", TILE_BODY_COLOR)
		# 毒圈外的部分不畫（圈外要一片純深紅，草叢不能凸出來）。
		_tile_body_material.set_shader_parameter(&"zone_clip_on", true)
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = tool.commit()
	body.material_override = _tile_body_material
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return body


## 四個角照順時針（從外面看）排的四邊形。
func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		tool.add_vertex(v)


static func _tile_leaves_material() -> ShaderMaterial:
	if _tile_leaf_material == null:
		_tile_leaf_material = GrassClump.material().duplicate() as ShaderMaterial
		_tile_leaf_material.set_shader_parameter(&"tone_contrast", TILE_LEAF_CONTRAST)
		_tile_leaf_material.set_shader_parameter(&"tone_mid", TILE_LEAF_MID)
		_tile_leaf_material.set_shader_parameter(&"zone_clip_on", true)
	return _tile_leaf_material
