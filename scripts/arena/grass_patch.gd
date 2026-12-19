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

## 平塗舊場景的方塊草叢：Arena 給 floor_cells 時，草叢佔的是那幾塊完整的地板磚，能躲的範圍、壓平的範圍也照那幾塊磚算
## （contains／distance_to_point）；沒給才是圓（圓範圍切成 TILE_SIZE 的小方格，格子中心在圓裡、往內縮 TILE_EDGE_MARGIN 的才算）。
## 外觀（多米 2026-12-20：「目前的草叢我看起來還是很怪，格格不入」——原本一列列沒描邊的尖葉子，跟場上圓潤方正、有深色描邊的牆塊與史萊姆不像同一款遊戲，
## 所以改成一團團胖胖的圓頭葉子、整叢外圍一圈深色邊；做法仍照荒野亂鬥那種草叢，自己畫）：
## - 一塊磚排 2x2 叢（叢距 TILE_TUFT_SPACING），每列靠磚的前緣排、葉子往後長蓋住整塊磚；前後列錯開半格。一叢是一片圓頭的大葉（在最前面）加兩片往兩旁撇的暗色葉子（墊在後面），
##   全部面向鏡頭（+Z）、葉尖微微往後仰。相鄰的叢疊在一起，一列看起來是一排圓頭的起伏。
## - 描邊：每片葉子後面墊一片大一圈的深色葉子（TILE_OUTLINE_COLOR），沿視線往後推到同一列所有葉面的後面，所以同一列裡的葉子彼此不描，
##   只有整列的外輪廓有一圈邊；前一列的邊壓在後一列的葉面上，一列列分得開。
## - 顏色只有三個綠、平塗：大葉是葉面色 TILE_FACE_COLOR（根部一小段漸到根部色）、旁邊兩片是根部色 TILE_ROOT_COLOR、大葉上偶爾一小塊亮部 TILE_TIP_COLOR；不照法線分明暗。
## - 底下不鋪綠色（多米 2026-12-20：草地下不要放綠地板），葉子直接長在地板上；每列根部貼地一條深色的邊，草才像長在地上而不是浮著。
## - 左右兩側收齊：葉面最多超出磚邊 TILE_SIDE_OVERHANG，會超出的葉子收直。
## - 被壓平時（多米 2026-12-20）：大葉藏起來，地上每叢留一片貼地的圓頭小葉子（殘株，一樣有描邊），一排排錯開、隔一排換邊撇，底下一樣是地板。
## 整叢的葉子合成一個網格、殘株一個網格，共用一個材質（shaders/grass_tile.gdshader）。
const TILE_SHADER := preload("res://shaders/grass_tile.gdshader")
const TILE_SIZE := 0.6
const TILE_EDGE_MARGIN := 0.1
const TILE_ROOT_COLOR := Color("328464")
const TILE_FACE_COLOR := Color("5daf8d")
const TILE_TIP_COLOR := Color("92dcba")
## 描邊色與粗細（公尺；畫面上跟牆塊的描邊差不多粗）。
## 多米 2026-12-20 看了描邊色 221c1a 的版本：草也要像新地板那樣的畫風，不要粗描邊 → 改成深一階的綠、線變細。
const TILE_OUTLINE_COLOR := Color("23674e")
const TILE_OUTLINE_WIDTH := 0.03
## 相鄰兩叢中心隔多遠（公尺；一塊 1.23 公尺的磚剛好 2 叢，前後也是這個距離一列）。下面的葉子尺寸都是這個叢距時的大小，叢距不同就照比例縮放。
const TILE_TUFT_SPACING := 0.6
## 一叢的葉子（從後排到前）：x = 往旁邊撇幾度、y = 長度是大葉的幾成、z = 寬度是大葉的幾成。最後一片是正中間的大葉。
const TILE_LEAVES: Array[Vector3] = [
	Vector3(-40.0, 0.74, 0.78),
	Vector3(40.0, 0.74, 0.78),
	Vector3(0.0, 1.0, 1.0),
]
## 大葉多長、最寬處多寬（公尺）。
const TILE_LEAF_LENGTH := 0.8
const TILE_LEAF_WIDTH := 0.54
## 打散用：每叢左右、前後最多亂挪多少公尺（x 左右、y 前後）；大葉長度、寬度的亂數範圍（倍率）；葉子撇的角度最多亂幾度。
const TILE_SCATTER := Vector2(0.13, 0.2)
const TILE_LENGTH_RANGE := Vector2(0.68, 1.12)
const TILE_WIDTH_RANGE := Vector2(0.82, 1.1)
const TILE_ANGLE_JITTER_DEG := 14.0
## 葉子的輪廓（從根到頂）：x = 在葉子上多高（占長度幾成）、y = 那裡的半寬（占葉寬幾成）。上面收成圓頭，不收成尖。
const TILE_LEAF_PROFILE: Array[Vector2] = [
	Vector2(0.0, 0.3),
	Vector2(0.14, 0.43),
	Vector2(0.36, 0.5),
	Vector2(0.6, 0.48),
	Vector2(0.79, 0.39),
	Vector2(0.92, 0.26),
	Vector2(1.0, 0.1),
]
## 大葉從根部色漸到葉面色的那一段占葉長幾成（上面整片平塗葉面色）。
const TILE_ROOT_BAND := 0.3
## 大葉上的亮部：一片縮小的葉子，長寬是大葉的幾成（x 寬、y 長）、中心在大葉上的位置（x 占葉寬幾成，負的在左；y 占葉長幾成）、幾成的叢有。
const TILE_SHINE_SIZE := Vector2(0.3, 0.3)
const TILE_SHINE_AT := Vector2(-0.16, 0.52)
const TILE_SHINE_CHANCE := 0.6
## 葉尖往後（-Z，離鏡頭）仰幾度：俯視鏡頭看到的葉面比較大。
const TILE_LEAF_TILT_DEG := 25.0
## 每一列的根離這一列後緣多遠是 1/per_cell 塊磚再往回收這麼多（公尺）：最前面那列連根部的深色邊都留在磚的前緣裡、不超出去。
const TILE_ROW_FRONT_INSET := 0.07
## 同一列的葉子都在同一個斜面上，疊在一起的每片沿視線往後推開這麼多（公尺，shader 推），不然會閃爍；描邊推到最後面（TILE_OUTLINE_PUSH）。
## 沿視線推不會改變畫面上的位置，描邊才不會跟葉子錯開。
const TILE_LEAF_LAYER := 0.01
const TILE_OUTLINE_PUSH := 0.07
const TILE_SIDE_OVERHANG := 0.04
## 每列根部貼地的深色邊：從根往前（+Z）、往後各伸多少公尺、離地多高。
const TILE_FOOT_FRONT := 0.045
const TILE_FOOT_BACK := 0.03
const TILE_FOOT_HEIGHT := 0.012
## 壓平後的殘株：一片貼地的圓頭小葉子最寬處多寬、多長（公尺，叢距 TILE_TUFT_SPACING 時）、往旁邊撇幾度（同一列同一邊、隔一列換邊，再亂一點）、離地多高。
const TILE_STUB_WIDTH := 0.24
const TILE_STUB_LENGTH := 0.3
const TILE_STUB_ANGLE_DEG := 35.0
const TILE_STUB_HEIGHT := 0.02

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
## 方塊草叢的葉子（壓平時藏起來）與殘株（壓平時才出現）。
var _leaves: Node3D
var _stubs: Node3D
static var _tile_material: ShaderMaterial
var _blades: Node3D
var _flattened := false
var _regrow_left := 0.0
var _regrow_tween: Tween
## 場地事件「草叢起火」（GrassFire 設）：燒的時候、燒光的時候藏不了人。
var _fire_blocks_hiding := false


func _ready() -> void:
	_cfg = Cfg.data
	# 平塗舊場景（定案）只放草（多米 2026-12-17 深夜：不要外面那圈、也不要綠色地板）：不鋪底下的圓草皮，
	# 壓平時葉子藏起來、換成貼地的小葉子殘株，看得出這叢被踩過。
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
			_stubs.visible = flat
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


## 平塗舊場景的方塊草叢（外觀說明見 TILE_SHADER 那段）：草叢佔的地板磚（floor_cells）一塊一格；
## 沒給 floor_cells 就在圓範圍裡排滿 tile_size 的小格。一列列葉子直接長在地板上，另有一份壓平時才出現的殘株。
func _build_tiles(rng: RandomNumberGenerator) -> void:
	var unit := floor_cell_size
	var origin := floor_origin
	var cells: Dictionary[Vector2i, bool] = {}
	if not floor_cells.is_empty():
		assert(floor_cell_size > 0.0, "佔地板磚的草叢要給一塊磚多寬（floor_cell_size）")
		for floor_cell in floor_cells:
			cells[floor_cell] = true
	else:
		if tile_size <= 0.0:
			tile_size = TILE_SIZE
			tile_origin = Vector2(position.x, position.z)
		unit = tile_size
		origin = tile_origin
		var tile_reach := _cfg.grass_radius - TILE_EDGE_MARGIN
		# 草叢中心落在哪一格，往四周找格子中心在圓裡的格。
		var center_cell := Vector2i(((Vector2(position.x, position.z) - origin) / unit).floor())
		var span := int(ceil(tile_reach / unit)) + 1
		for row in range(-span, span + 1):
			for column in range(-span, span + 1):
				var cell := center_cell + Vector2i(column, row)
				var center := origin + (Vector2(cell) + Vector2(0.5, 0.5)) * unit - Vector2(position.x, position.z)
				if center.length() <= tile_reach:
					cells[cell] = true
	# 第 (0, 0) 格的左上角（相對草叢中心，XZ）。
	var corner := origin - Vector2(position.x, position.z)
	var leaf_tool := SurfaceTool.new()
	leaf_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stub_tool := SurfaceTool.new()
	stub_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tile_rows(leaf_tool, stub_tool, cells, corner, unit, rng)
	_leaves = _tile_mesh("Leaves", leaf_tool)
	_stubs = _tile_mesh("Stubs", stub_tool)
	_blades.add_child(_leaves)
	_blades.add_child(_stubs)


## 整叢的葉子與殘株：每一橫排格子裡，連在一起的格子當一段，一段裡從左排到右、一格 per_cell 列，每列靠前緣排。
func _tile_rows(
	leaf_tool: SurfaceTool,
	stub_tool: SurfaceTool,
	cells: Dictionary[Vector2i, bool],
	corner: Vector2,
	unit: float,
	rng: RandomNumberGenerator,
) -> void:
	var per_cell := maxi(1, roundi(unit / TILE_TUFT_SPACING))
	var spacing := unit / per_cell
	var rows: Dictionary[int, Array] = {}
	for cell in cells:
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	var row_keys := rows.keys()
	row_keys.sort()
	for y: int in row_keys:
		var columns: Array = rows[y]
		columns.sort()
		for run in _runs(columns):
			var x_low := corner.x + run.x * unit
			var x_high := corner.x + (run.y + 1) * unit
			for j in per_cell:
				var z := corner.y + (y + (j + 1.0) / per_cell) * unit - TILE_ROW_FRONT_INSET
				_tuft_row(leaf_tool, stub_tool, rng, x_low, x_high, z, y * per_cell + j, spacing)


func _tile_mesh(node_name: String, tool: SurfaceTool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	# 一片葉子是一圈三角形共用中心與邊上的點，合併重複的點，網格小一半以上。
	tool.index()
	node.mesh = tool.commit()
	node.material_override = _tile_shared_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## 排好序的整數切成一段段連號：每段回傳 (第一個, 最後一個)。
func _runs(sorted_values: Array) -> Array[Vector2i]:
	var runs: Array[Vector2i] = []
	for value: int in sorted_values:
		if not runs.is_empty() and runs[-1].y == value - 1:
			runs[-1].y = value
		else:
			runs.append(Vector2i(value, value))
	return runs


## 一列草：從 x_low 排到 x_high，每隔 spacing 一叢；單數列錯開半格（兩端那兩叢往裡收，貼著邊長）。根在地上，z = 這一列的 Z。
## 每叢同時在 stub_tool 留一片殘株。
func _tuft_row(
	tool: SurfaceTool,
	stub_tool: SurfaceTool,
	rng: RandomNumberGenerator,
	x_low: float,
	x_high: float,
	z: float,
	row_index: int,
	spacing: float,
) -> void:
	var count := roundi((x_high - x_low) / spacing)
	var shifted := posmod(row_index, 2) == 1 and count > 1
	var size := spacing / TILE_TUFT_SPACING
	var x_range := Vector2(x_low - TILE_SIDE_OVERHANG, x_high + TILE_SIDE_OVERHANG)
	# 大葉整片要留在左右範圍裡。
	var inset := TILE_LEAF_WIDTH * size * 0.5 - TILE_SIDE_OVERHANG
	# 根部貼地那條深色邊不鋪了（多米 2026-12-20：草的地板不需要填上顏色）；_foot 留著沒呼叫。
	var tilt := deg_to_rad(TILE_LEAF_TILT_DEG)
	for i in count + 1 if shifted else count:
		# 多米 2026-12-20：草叢內部還是有點一排排，再自然一點 → 每叢左右、前後都亂挪，高矮胖瘦也差多一點，不再排成整齊的一列。
		# 前後只往後多挪、往前少挪：最前面那列不能長出磚的前緣。
		var x := x_low + (i + (0.0 if shifted else 0.5)) * spacing + rng.randf_range(-TILE_SCATTER.x, TILE_SCATTER.x) * size
		x = clampf(x, x_low + inset, x_high - inset)
		var root := Vector3(x, 0.0, z + rng.randf_range(-TILE_SCATTER.y, TILE_SCATTER.y * 0.2) * size)
		_stub(stub_tool, rng, root, size, row_index % 2 == 0)
		var length := TILE_LEAF_LENGTH * size * rng.randf_range(TILE_LENGTH_RANGE.x, TILE_LENGTH_RANGE.y)
		var fat := rng.randf_range(TILE_WIDTH_RANGE.x, TILE_WIDTH_RANGE.y)
		var sway := Vector2(rng.randf() * TAU, length)
		# 相鄰兩叢的葉子會疊到，隔一叢多推半層。
		var push := (i % 2) * TILE_LEAF_LAYER * 0.5
		for k in TILE_LEAVES.size():
			var leaf := TILE_LEAVES[k]
			var is_main := k == TILE_LEAVES.size() - 1
			_leaf(
				tool,
				root,
				deg_to_rad(leaf.x + rng.randf_range(-TILE_ANGLE_JITTER_DEG, TILE_ANGLE_JITTER_DEG)),
				Vector2(TILE_LEAF_WIDTH * size * leaf.z * (fat if is_main else 1.0), length * leaf.y * (1.0 if is_main else rng.randf_range(0.8, 1.15))),
				sway,
				x_range,
				TILE_FACE_COLOR if is_main else TILE_ROOT_COLOR,
				push + (TILE_LEAVES.size() - 1 - k) * TILE_LEAF_LAYER,
			)
		if rng.randf() < TILE_SHINE_CHANCE:
			var shine := _leaf_outline(0.0, Vector2(TILE_LEAF_WIDTH * size, length) * TILE_SHINE_SIZE, 0.0)
			var at := Vector2(TILE_LEAF_WIDTH * size, length) * TILE_SHINE_AT - Vector2(0.0, length * TILE_SHINE_SIZE.y * 0.5)
			for j in shine.size():
				shine[j] += at
			_leaf_triangles(tool, root, shine, TILE_TIP_COLOR, TILE_TIP_COLOR, 1.0, sway, push - TILE_LEAF_LAYER * 0.4, tilt)


## 一列根部貼地的深色邊：一條平躺在地上的長條，從這一列的左邊排到右邊。不搖。
func _foot(tool: SurfaceTool, x_range: Vector2, z: float) -> void:
	var low := Vector3(x_range.x, TILE_FOOT_HEIGHT, z - TILE_FOOT_BACK)
	var high := Vector3(x_range.y, TILE_FOOT_HEIGHT, z + TILE_FOOT_FRONT)
	var corners: Array[Vector3] = [low, Vector3(high.x, low.y, low.z), high, Vector3(low.x, low.y, high.z)]
	for index: int in [0, 1, 2, 0, 2, 3]:
		tool.set_color(TILE_OUTLINE_COLOR)
		tool.set_uv(Vector2.ZERO)
		tool.set_uv2(Vector2.ZERO)
		tool.add_vertex(corners[index])


## 一片葉子：平的、面向鏡頭、圓頭，後面墊一片大一圈的描邊。angle = 往旁邊撇多少（弧度，正的往右）；
## leaf_size = (最寬處多寬, 多長)；sway = (搖擺相位, 這一叢最高的葉子多長)；x_range = 葉面左右不能超出的範圍（超出就收直）；
## color = 葉面的顏色（根部一小段從根部色漸上來）；push = 沿視線往後推多少（公尺，疊在一起的葉子靠這個分前後）。
func _leaf(
	tool: SurfaceTool,
	root: Vector3,
	angle: float,
	leaf_size: Vector2,
	sway: Vector2,
	x_range: Vector2,
	color: Color,
	push: float,
) -> void:
	var outline := _leaf_outline(angle, leaf_size, 0.0)
	for attempt in 8:
		var fits := true
		for point in outline:
			if root.x + point.x < x_range.x or root.x + point.x > x_range.y:
				fits = false
		if fits:
			break
		angle *= 0.7
		outline = _leaf_outline(angle, leaf_size, 0.0)
	var tilt := deg_to_rad(TILE_LEAF_TILT_DEG)
	var rim := _leaf_outline(angle, leaf_size, TILE_OUTLINE_WIDTH)
	_leaf_triangles(tool, root, rim, TILE_OUTLINE_COLOR, TILE_OUTLINE_COLOR, 1.0, sway, TILE_OUTLINE_PUSH, tilt)
	_leaf_triangles(tool, root, outline, TILE_ROOT_COLOR, color, leaf_size.y * TILE_ROOT_BAND, sway, push, tilt)


## 壓平後的殘株：一片貼地的圓頭小葉子（底下墊一片描邊），根在 at、葉尖往後（-Z）再往左或右撇。不搖。
## 殘株掛在 _blades 底下，壓平時 _blades 的高度縮成 FLAT_HEIGHT_SCALE，所以這裡的高度先除回去，壓完剛好離地 TILE_STUB_HEIGHT（描邊在一半高）。
func _stub(tool: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, size: float, to_right: bool) -> void:
	var angle := deg_to_rad(TILE_STUB_ANGLE_DEG * (1.0 if to_right else -1.0) + rng.randf_range(-12.0, 12.0))
	var stub_size := Vector2(TILE_STUB_WIDTH, TILE_STUB_LENGTH) * size * rng.randf_range(0.85, 1.1)
	var height := TILE_STUB_HEIGHT / FLAT_HEIGHT_SCALE
	var rim := _leaf_outline(angle, stub_size, TILE_OUTLINE_WIDTH)
	_leaf_triangles(tool, Vector3(at.x, height * 0.5, at.z), rim, TILE_OUTLINE_COLOR, TILE_OUTLINE_COLOR, 1.0, Vector2.ZERO, 0.0, PI * 0.5)
	var outline := _leaf_outline(angle, stub_size, 0.0)
	_leaf_triangles(tool, Vector3(at.x, height, at.z), outline, TILE_ROOT_COLOR, TILE_FACE_COLOR, stub_size.y * 0.5, Vector2.ZERO, 0.0, PI * 0.5)


## 把一圈輪廓（_leaf_outline 的點）接成一片面：從輪廓的中心往每一段邊拉一個三角形。
## root = 輪廓原點在哪；tilt = 這片面從直立往後（-Z）倒幾度（弧度；PI/2 = 平躺在地上）；
## 顏色照點在面上多高：從 low 漸到 high，band 公尺以上都是 high（low、high 一樣就是平塗）；
## sway = (搖擺相位, 多高算搖最大；0 = 不搖)；push = 沿視線往後推多少（公尺，交給 shader）。
func _leaf_triangles(
	tool: SurfaceTool,
	root: Vector3,
	outline: PackedVector2Array,
	low: Color,
	high: Color,
	band: float,
	sway: Vector2,
	push: float,
	tilt: float,
) -> void:
	var middle := Vector2.ZERO
	for point in outline:
		middle += point
	middle /= outline.size()
	for i in outline.size():
		for point: Vector2 in [middle, outline[i], outline[(i + 1) % outline.size()]]:
			tool.set_color(low.lerp(high, clampf(point.y / band, 0.0, 1.0)))
			tool.set_uv(Vector2(sway.x, clampf(point.y / sway.y, 0.0, 1.0) if sway.y > 0.0 else 0.0))
			tool.set_uv2(Vector2(push, 0.0))
			tool.add_vertex(root + Vector3(point.x, point.y * cos(tilt), -point.y * sin(tilt)))


## 葉子輪廓上的一圈點（葉子所在的平面上，x 往右、y 沿平面往上，根在原點）：照 TILE_LEAF_PROFILE 左邊從根排到頂、右邊再從頂排回根。
## grow = 整圈往外長多少公尺（描邊用）。
func _leaf_outline(angle: float, leaf_size: Vector2, grow: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for step in TILE_LEAF_PROFILE:
		outline.append(Vector2(-step.y * leaf_size.x, step.x * leaf_size.y))
	for i in range(TILE_LEAF_PROFILE.size() - 1, -1, -1):
		outline.append(Vector2(TILE_LEAF_PROFILE[i].y * leaf_size.x, TILE_LEAF_PROFILE[i].x * leaf_size.y))
	if grow > 0.0:
		var grown := PackedVector2Array()
		var count := outline.size()
		for i in count:
			var before := (outline[i] - outline[(i + count - 1) % count]).normalized()
			var after := (outline[(i + 1) % count] - outline[i]).normalized()
			# 這一圈是順時針排的，邊往左轉 90 度就是朝外；轉角沿兩邊朝外方向的中間推，推到兩邊都剛好離 grow（太尖的角不推超過兩倍）。
			var out_after := Vector2(-after.y, after.x)
			var out := (Vector2(-before.y, before.x) + out_after).normalized()
			grown.append(outline[i] + out * grow / maxf(out.dot(out_after), 0.5))
		outline = grown
	for i in outline.size():
		outline[i] = outline[i].rotated(-angle)
	return outline


static func _tile_shared_material() -> ShaderMaterial:
	if _tile_material == null:
		_tile_material = ShaderMaterial.new()
		_tile_material.shader = TILE_SHADER
		# 毒圈外的部分不畫（圈外要一片純深紅，草叢不能凸出來）。
		_tile_material.set_shader_parameter(&"zone_clip_on", true)
	return _tile_material
