class_name NatureScenery
extends Node3D
## 平塗畫風的場景外觀（2026-12-17 多米：場景大改造）：四周圍欄改成石頭自然擺放，圍欄外點綴幾棵樹、灌木與草。
## 只管外觀：碰撞照舊是 Arena 的四面看不見的牆，石頭全部貼著牆內面往外長，不會凸進場內擋到人。
## 模型見 NatureKit：圍欄是石頭包 Rocks 的石牆（rockform）與岩壁（rockwall），樹、灌木、草是 EEE 葉子包。固定亂數種子：每場擺得一樣。
##
## 鏡頭從畫面下方斜看過去（俯角 55 度），所以：
## - 上面那排（離鏡頭遠）放高的石牆，後面再疊一排更高的石牆跟樹；
## - 左右兩排中等高度，越靠下面（鏡頭這側）越矮，接到下面的矮岩壁；
## - 下面那排（離鏡頭近）只放矮岩壁，不然會擋住靠下牆的人。
## 四個角用轉角件接起來（上面兩角石牆轉角、下面兩角岩壁轉角），先擺角、再用直段把中間補滿。

## 每一排石頭多高（公尺）：上、左右（最上面那端）、下。實際高度在這個數的九成到十成之間。
const TOP_ROW_MAX_HEIGHT := 1.9
const SIDE_ROW_MAX_HEIGHT := 1.2
const BOTTOM_ROW_MAX_HEIGHT := 0.7
## 左右兩排靠近下面那端會漸漸變矮，最矮到這麼高（公尺），跟下面那排的矮岩壁接得順。
const SIDE_ROW_LOW_END_HEIGHT := 0.8
## 石頭貼著牆內面，最多往場內凸多少（公尺，比身體半徑小很多，看起來貼牆、人也不會像穿進石頭裡）。
const INNER_BULGE := 0.2
## 直段的外緣至少要到牆內面往外這麼遠（公尺）：Arena 地板往牆外多鋪 0.45，石頭邊緣凹凸不平，外緣要再多一點才蓋得住地板邊。
## 薄的石頭（下面那排矮岩壁、左右兩排變矮的那段）不夠厚時整塊往外挪，內面就不會貼到凸 INNER_BULGE 那麼多。
const MIN_OUTER_REACH := 0.7
## 沿著牆排石頭：每塊跟下一塊重疊的比例（石牆兩端是斜坡，重疊多一點才看不到縫）。
const ROCK_OVERLAP := 0.3
## 直段從轉角件的手臂末端再往角落多疊進去多少公尺（手臂末端是斜坡，疊進去才不會露出地面）。
const CORNER_TUCK := 0.5
## 下面兩個角的岩壁轉角是弧形、最外角是空的，會露出地板的角；所以接到下面兩角的直段直接排過角落，
## 至少排到離中心這麼遠（公尺，比 Arena 地板多鋪到石頭底下的 0.45 再多一點），把地板角蓋住。
const BOTTOM_CORNER_OVERRUN := 0.6
## 上、左右兩排用的石牆（石頭包 rockform：長、短1、短2，沿著模型的 X 方向長）。
const WALL_ROCKS: Array[String] = ["rockform_wall_long", "rockform_wall_short1", "rockform_wall_short2"]
## 下面那排用的矮岩壁（石頭包 rockwall 直段）。
const LOW_WALL_ROCK := "rockwall_straight"
## 上面兩個角：石牆轉角（硬、軟），多高（公尺）。
const TOP_CORNER_ROCKS: Array[String] = ["rockform_corner_hard", "rockform_corner_soft"]
const TOP_CORNER_HEIGHT := 1.7
## 下面兩個角：岩壁轉角，多高（公尺）。
const BOTTOM_CORNER_ROCK := "rockwall_corner"
const BOTTOM_CORNER_HEIGHT := 0.65
## 轉角件的形狀（模型本來的方向）：L 形外角朝哪個方向（X, Z），以及兩條手臂多厚（占模型長寬的比例；
## x 是沿 Z 長的那條手臂在 X 方向的厚度，y 是沿 X 長的那條手臂在 Z 方向的厚度）。量模型頂點得來的。
const CORNER_SHAPES: Dictionary[String, Dictionary] = {
	"rockform_corner_hard": {"outer": Vector2(1, 1), "arm": Vector2(0.436, 0.367)},
	"rockform_corner_soft": {"outer": Vector2(1, 1), "arm": Vector2(0.504, 0.545)},
	"rockwall_corner": {"outer": Vector2(-1, -1), "arm": Vector2(0.29, 0.291)},
}
## 石頭的深淺（三種都能用，多米說都可以）：中間色最多，偶爾淺色、深色。
const SHADES: Array[String] = ["_medium", "_medium", "_medium", "_light", "_dark"]
## 上面那排後面疊的一排高石牆（只用深、中兩色，遠處暗一點，前面那排才跳得出來），多高（公尺）。
const BACK_SHADES: Array[String] = ["_medium", "_dark"]
const BACK_ROW_MIN_HEIGHT := 2.4
const BACK_ROW_MAX_HEIGHT := 2.9
## 牆外的樹只是點綴（多米：樹不要太多，前一版六棵的量剛好）：照舊版六個位置各一棵，旁邊配一點灌木與草。
## 位置是（X, Z）占「半邊長＋這麼多公尺」的比例，見 tree_spots。
## 2026-12-22 B 版陶土庭院：牆外是池塘，每棵樹腳下一塊小島（PondScenery 畫），灌木與草都長在樹旁邊的小島上，不會長在水裡。
const TREE_SPOTS: Array[Vector2] = [
	Vector2(-1.0, -0.36), Vector2(1.0, 0.27), Vector2(-0.41, -1.0),
	Vector2(0.45, -1.05), Vector2(-1.05, 0.5), Vector2(1.0, -0.55),
]
## 樹（EEE 樹 4 細長、樹 5 更細更高、樹 6 松樹）與各自多高（公尺；原檔 8.8～13.6 太高，縮到 4～6 公尺）。
const TREES: Array[String] = ["Low_Poly_Tree_004", "Low_Poly_Tree_005", "Low_Poly_Tree_006"]
const TREE_HEIGHTS: Array[float] = [5.0, 5.8, 4.4]
const FOREST_BUSHES: Array[String] = ["Low_Poly_Bush_001", "Low_Poly_Bush_002"]
const FOREST_GRASS: Array[String] = ["Low_Poly_Grass_001", "Low_Poly_Grass_002"]
## 牆外灌木、草多高（公尺）。
const BUSH_MIN_HEIGHT := 0.7
const BUSH_MAX_HEIGHT := 1.1
const OUTER_GRASS_MIN_HEIGHT := 0.6
const OUTER_GRASS_MAX_HEIGHT := 0.9
## 樹離場地邊多遠（公尺，TREE_SPOTS 的比例乘上「半邊長＋這個數」）。下面（鏡頭這側）不種樹。
## 原本 2.6；改成池塘後往外挪一點，小島跟牆外的石基之間才留得出一道水。
const FOREST_START := 3.0
## 灌木、草離樹幹多遠（公尺）：都在樹腳下的小島上（PondScenery.ISLET_SIZE 的小島半徑約 1.2 公尺）。
const BESIDE_TREE_MIN := 0.55
const BESIDE_TREE_MAX := 0.9
const BUSH_COUNT := 6
const GRASS_COUNT := 8
const SEED := 20261217

var _half := 8.0
var _wall_thickness := 1.0
## 蓋不蓋石頭圍欄（四角轉角件、四排直段、上排後面那排高石牆）、蓋不蓋牆外的樹林。
## 多米 2026-12-17 深夜舊、新場景圍欄互換：舊場景只要樹林（圍欄改方塊），新場景只要石頭圍欄（牆外是 LushScenery）。
var _with_fence := true
var _with_forest := true
var _rng := RandomNumberGenerator.new()
## 四個角的轉角件沿牆蓋到哪裡（離中心多遠，公尺）：鍵是角的方向（X, Z 各 ±1），值的 x 是沿 X 牆、y 是沿 Z 牆。
var _corner_reach: Dictionary[Vector2, Vector2] = {}


func setup(half: float, wall_thickness: float, with_fence: bool, with_forest: bool) -> void:
	_half = half
	_wall_thickness = wall_thickness
	_with_fence = with_fence
	_with_forest = with_forest


func _ready() -> void:
	_rng.seed = SEED
	if _with_fence:
		# 先擺四個角，直段才知道要從哪裡排到哪裡。
		_build_corners()
		_build_fence()
		_build_back_rocks()
	if _with_forest:
		_build_forest()


## 四個角各一塊轉角件：L 形兩條手臂的內面分別貼著兩面牆的內面（最多凸 INNER_BULGE），兩排直段在這裡接起來。
func _build_corners() -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var top := corner.y < 0.0
		var shape_name: String = TOP_CORNER_ROCKS[_rng.randi() % TOP_CORNER_ROCKS.size()] if top else BOTTOM_CORNER_ROCK
		var model := shape_name + _shade(SHADES)
		var size := NatureKit.size_of(model)
		var scale := (TOP_CORNER_HEIGHT if top else BOTTOM_CORNER_HEIGHT) / size.y
		var shape: Dictionary = CORNER_SHAPES[shape_name]
		var outer: Vector2 = shape["outer"]
		var arm: Vector2 = shape["arm"]
		# 轉幾個 90 度，模型的外角才會朝這個角。
		var yaw := _corner_yaw(outer, corner)
		var turn := Basis(Vector3.UP, yaw)
		# 兩條手臂內面相交的那一點（模型自己的座標，模型已置中），對到場地這個角往內 INNER_BULGE 的那一點。
		var inner_point := Vector3(outer.x * (0.5 - arm.x) * size.x, 0.0, outer.y * (0.5 - arm.y) * size.z)
		var target := Vector3(corner.x, 0.0, corner.y) * (_half - INNER_BULGE)
		NatureKit.spawn(self, model, target - turn * inner_point * scale, yaw, scale, NatureKit.Look.STONE)
		# 手臂從內角點往場內伸多長（沿 X 的手臂伸 X、沿 Z 的伸 Z），轉 90 度時 X、Z 會對調，所以也一起轉。
		var reach_local := Vector3((1.0 - arm.x) * size.x, 0.0, (1.0 - arm.y) * size.z) * scale
		var reach := (turn * reach_local).abs()
		_corner_reach[corner] = Vector2(_half - INNER_BULGE - reach.x, _half - INNER_BULGE - reach.z)


## 模型的外角方向 outer 要轉幾弧度（90 度的倍數）才會朝向 corner。
func _corner_yaw(outer: Vector2, corner: Vector2) -> float:
	for quarter in 4:
		var yaw := quarter * PI * 0.5
		var turned := Basis(Vector3.UP, yaw) * Vector3(outer.x, 0.0, outer.y)
		if is_equal_approx(turned.x, corner.x) and is_equal_approx(turned.z, corner.y):
			return yaw
	push_error("[NatureScenery] 轉角件轉不到 %s" % corner)
	return 0.0


## 四排直段，各自從一頭轉角件的手臂末端排到另一頭。
func _build_fence() -> void:
	# 上（-Z）、下（+Z）沿 X 排；左（-X）、右（+X）沿 Z 排。
	_fence_row(Vector2(0, -1))
	_fence_row(Vector2(0, 1))
	_fence_row(Vector2(-1, 0))
	_fence_row(Vector2(1, 0))


## side 是這排在場地的哪一邊（外側方向）。石牆、岩壁都沿模型的 X 方向長，厚度在 Z 方向。
func _fence_row(side: Vector2) -> void:
	var along_x := side.x == 0.0
	var outward := Vector3(side.x, 0.0, side.y)
	var along := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	# 這排兩頭的角：沿 X 的排看兩個角在 X 方向蓋到哪，沿 Z 的排看 Z 方向（排到哪見 _row_end）。
	var low_corner := Vector2(-1, side.y) if along_x else Vector2(side.x, -1)
	var high_corner := Vector2(1, side.y) if along_x else Vector2(side.x, 1)
	var start := -_row_end(low_corner, along_x)
	var end := _row_end(high_corner, along_x)
	var bottom := side.y > 0.0
	var at := start
	while at < end:
		var model := _row_model(bottom, end - at)
		var size := NatureKit.size_of(model)
		var height := _row_height(side, (at - start) / (end - start)) * _rng.randf_range(0.9, 1.0)
		var scale := height / size.y
		var length := size.x * scale
		var depth := size.z * scale
		at += length * 0.5 * (1.0 - ROCK_OVERLAP)
		# 內緣貼著牆內面、最多凸 INNER_BULGE，再隨機往外挪一點點，看起來不會太整齊；太薄的往外挪到外緣蓋得住地板邊。
		var inner := maxf(_half - INNER_BULGE + _rng.randf_range(0.0, 0.08), _half + MIN_OUTER_REACH - depth)
		var from_center := inner + depth * 0.5
		# 沿 Z 的排轉 90 度；再隨機轉半圈，同一種石牆不會每塊都長一樣。
		var yaw := (0.0 if along_x else PI * 0.5) + (PI if _rng.randf() < 0.5 else 0.0)
		NatureKit.spawn(self, model, outward * from_center + along * at, yaw, scale, NatureKit.Look.STONE)
		at += length * 0.5 * (1.0 - ROCK_OVERLAP)


## 這排下一塊用哪個模型：下面那排都是矮岩壁；其他排隨機挑石牆，剩下的空間不夠長石牆時改用最短的，免得最後一塊凸出角外。
func _row_model(bottom: bool, remaining: float) -> String:
	if bottom:
		return LOW_WALL_ROCK + _shade(SHADES)
	var shape: String = WALL_ROCKS[_rng.randi() % WALL_ROCKS.size()]
	var shortest: String = WALL_ROCKS[WALL_ROCKS.size() - 1]
	var size := NatureKit.size_of(shape + "_medium")
	var length := size.x * TOP_ROW_MAX_HEIGHT / size.y
	if length * (1.0 - ROCK_OVERLAP) > remaining + CORNER_TUCK:
		shape = shortest
	return shape + _shade(SHADES)


## 這排在這個位置多高：上面那排高、下面那排矮；左右兩排從上往下（t 0→1）後半段漸漸變矮，接到下面的矮岩壁。
func _row_height(side: Vector2, t: float) -> float:
	if side.y < 0.0:
		return TOP_ROW_MAX_HEIGHT
	if side.y > 0.0:
		return BOTTOM_ROW_MAX_HEIGHT
	return lerpf(SIDE_ROW_MAX_HEIGHT, SIDE_ROW_LOW_END_HEIGHT, smoothstep(0.4, 1.0, t))


## 直段排到離中心多遠為止：上面兩角排到轉角件手臂末端再疊進去 CORNER_TUCK；下面兩角直接排過角落（見 BOTTOM_CORNER_OVERRUN）。
func _row_end(corner: Vector2, along_x: bool) -> float:
	if corner.y > 0.0:
		return _half + BOTTOM_CORNER_OVERRUN
	var reach: Vector2 = _corner_reach[corner]
	return (reach.x if along_x else reach.y) + CORNER_TUCK


## 隨機挑一個深淺（模型名的字尾）。
func _shade(shades: Array[String]) -> String:
	return shades[_rng.randi() % shades.size()]


## 上面那排後面再疊一排更高的石牆，讓遠處看起來是一道厚實的石牆。
func _build_back_rocks() -> void:
	var at := -_half - 3.0
	while at < _half + 3.0:
		var model: String = WALL_ROCKS[_rng.randi() % WALL_ROCKS.size()] + _shade(BACK_SHADES)
		var size := NatureKit.size_of(model)
		var scale := _rng.randf_range(BACK_ROW_MIN_HEIGHT, BACK_ROW_MAX_HEIGHT) / size.y
		var length := size.x * scale
		var depth := size.z * scale
		at += length * 0.5 * (1.0 - ROCK_OVERLAP)
		var position := Vector3(at, 0.0, -(_half + _wall_thickness + depth * 0.5 + _rng.randf_range(0.0, 0.3)))
		NatureKit.spawn(self, model, position, PI if _rng.randf() < 0.5 else 0.0, scale, NatureKit.Look.STONE)
		at += length * 0.5 * (1.0 - ROCK_OVERLAP)


## 六棵樹的位置（X, Z，公尺）。PondScenery 也照這個在每棵樹腳下放小島。
static func tree_spots(half: float) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for spot in TREE_SPOTS:
		spots.append(spot * (half + FOREST_START))
	return spots


## 牆外的點綴：六棵樹（照舊版六個位置），每棵旁邊配一點灌木與草（都在樹腳下的小島上）。
func _build_forest() -> void:
	var spots := tree_spots(_half)
	for i in spots.size():
		var kind := i % TREES.size()
		var height := TREE_HEIGHTS[kind] * _rng.randf_range(0.9, 1.1)
		_spawn_by_height(TREES[kind], Vector3(spots[i].x, 0.0, spots[i].y), height)
	for i in BUSH_COUNT:
		var spot := _beside_tree(spots[i % spots.size()])
		var height := _rng.randf_range(BUSH_MIN_HEIGHT, BUSH_MAX_HEIGHT)
		_spawn_by_height(FOREST_BUSHES[_rng.randi() % FOREST_BUSHES.size()], Vector3(spot.x, 0.0, spot.y), height)
	for i in GRASS_COUNT:
		var spot := _beside_tree(spots[i % spots.size()])
		var height := _rng.randf_range(OUTER_GRASS_MIN_HEIGHT, OUTER_GRASS_MAX_HEIGHT)
		_spawn_by_height(FOREST_GRASS[_rng.randi() % FOREST_GRASS.size()], Vector3(spot.x, 0.0, spot.y), height)


## 放一個牆外的樹、灌木或草，縮到指定高度（公尺）。
func _spawn_by_height(model: String, position: Vector3, height: float) -> void:
	var scale := height / NatureKit.size_of(model).y
	NatureKit.spawn(self, model, position, _rng.randf() * TAU, scale, NatureKit.Look.FOREST)


## 樹旁邊隨機一點（X, Z）：離樹幹 BESIDE_TREE_MIN 到 BESIDE_TREE_MAX 公尺，還在小島上。
func _beside_tree(tree: Vector2) -> Vector2:
	return tree + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(BESIDE_TREE_MIN, BESIDE_TREE_MAX)
