class_name LushScenery
extends Node3D
## 新場景（多米 2026-12-17 晚：用 3D-low花草 的低多邊形物件，搭成像他給的 showdown 場景那樣）：
## - 牆外：一片素色草地（meadow.gdshader，牆腳一圈深色），沿著四面牆一簇一簇的花草：每簇一個主角（灌木、大蘑菇、石頭、高花）
##   配幾朵小花、草、小石頭，底下一塊深色草皮；簇跟簇之間留空，不是均勻撒滿。
##   上排（離鏡頭最遠）後面再一排樹當背景；左右兩排偶爾一棵樹；下排（鏡頭這側）只放矮的，不擋視線。四個角各一大簇。
## - 場內：牆邊一圈扁平碎石片（貼在地上、不擋路），中間零星幾小撮；避開草叢與木箱。
## 只是外觀，不影響玩法；圈外染色照樣蓋得到碎石（render_priority 比染色早）。
## 素材：花草蘑菇包（CraftPix，_開頭的模型名）、EEE 葉子包的樹與草（見 NatureKit）。

const MEADOW_SHADER := preload("res://shaders/meadow.gdshader")
const MEADOW_BASE := Color("8FBF62")
const MEADOW_LIGHT := Color("A2CC72")
const MEADOW_DARK := Color("6E9F4E")
## 草地從牆外面往外鋪多遠（公尺）。
const MEADOW_REACH := 40.0
const MEADOW_HEIGHT := -0.02

## 主角候選（模型、高度範圍公尺）。
const HEROES_TALL: Array[Dictionary] = [
	{"model": "_bush_1", "h": [1.3, 1.6]},
	{"model": "_bush_2", "h": [1.3, 1.6]},
	{"model": "_bush_3", "h": [1.3, 1.55]},
	{"model": "_bush_4", "h": [1.5, 1.8]},
	{"model": "_bush_5", "h": [1.1, 1.35]},
	{"model": "_mashroom_2", "h": [1.0, 1.2]},
	{"model": "_stone_2", "h": [0.95, 1.15]},
	{"model": "_flower_6", "h": [0.9, 1.05]},
]
## 下排（鏡頭這側）的主角：都矮，以綠色為主（深色蘑菇、灰石頭遠看像髒點，只偶爾一個）。
const HEROES_LOW: Array[Dictionary] = [
	{"model": "_bush_5", "h": [0.5, 0.6]},
	{"model": "_bush_1", "h": [0.5, 0.6]},
	{"model": "_grass_2", "h": [0.55, 0.65]},
	{"model": "_flower_6", "h": [0.5, 0.6]},
	{"model": "_mashroom_3", "h": [0.4, 0.5]},
]
## 草地上零星單株：只有草跟花（不放蘑菇、石頭）。
const LOOSE: Array[Dictionary] = [
	{"model": "_grass_1", "h": [0.4, 0.5]},
	{"model": "_grass_2", "h": [0.45, 0.6]},
	{"model": "_flower_1", "h": [0.35, 0.45]},
	{"model": "_flower_2", "h": [0.45, 0.55]},
	{"model": "_flower_4", "h": [0.45, 0.55]},
	{"model": "Low_Poly_Grass_001", "h": [0.45, 0.6]},
]
## 配角：小花、草、小蘑菇、小石頭。
const SMALLS: Array[Dictionary] = [
	{"model": "_flower_1", "h": [0.35, 0.45]},
	{"model": "_flower_2", "h": [0.45, 0.55]},
	{"model": "_flower_3", "h": [0.16, 0.2]},
	{"model": "_flower_4", "h": [0.45, 0.55]},
	{"model": "_flower_5", "h": [0.18, 0.22]},
	{"model": "_grass_1", "h": [0.4, 0.5]},
	{"model": "_grass_2", "h": [0.45, 0.6]},
	{"model": "_mashroom_4", "h": [0.35, 0.45]},
	{"model": "_stone_3", "h": [0.15, 0.2]},
]
const TREES: Array[String] = ["Low_Poly_Tree_004", "Low_Poly_Tree_005", "Low_Poly_Tree_006"]
const TREE_HEIGHT := [3.4, 4.6]
## 一簇跟下一簇沿牆隔多遠（公尺，範圍）；主角離牆外面多遠。
const CLUSTER_GAP := [2.0, 2.9]
const HERO_OUT := [0.55, 1.2]
## 上排後面的樹離牆外面多遠、每棵隔多遠。
const BACK_TREE_OUT := [2.6, 4.2]
const BACK_TREE_GAP := [2.6, 3.6]
## 草地上零星的單株小草、小花幾株，撒在牆外多遠的範圍。
const LOOSE_COUNT := 46
const LOOSE_OUT := [0.3, 5.0]
## 主角底下那塊深色草皮的顏色、透明度。
const BLOB_COLOR := Color("4F7F3C")
const BLOB_ALPHA := 0.55

## 場內碎石片：牆邊那圈（離牆內面多遠）、一撮幾片、一片多大、顏色（地板色的深、淺兩種）。
const PEBBLE_EDGE_BAND := [0.15, 1.0]
const PEBBLE_EDGE_GAP := [0.9, 1.6]
const PEBBLE_OPEN_CLUSTERS := 7
const PEBBLE_SIZE := [0.16, 0.34]
const PEBBLE_DARK := Color("9B5E44")
const PEBBLE_LIGHT := Color("C28567")
const PEBBLE_HEIGHT := 0.006
const PEBBLE_GRASS_MARGIN := 0.25
const PEBBLE_CRATE_MARGIN := 0.85
const SEED := 20261218
## 圍欄是石頭（NatureScenery）的時候，石頭往牆外長，牆外的東西整體再往外挪這麼多（公尺），不會插進石頭裡。
const ROCK_FENCE_CLEARANCE := 0.9

var _half := 8.0
var _wall_thickness := 1.0
var _grass_spots: Array[Vector2] = []
var _crate_points: Array = []
var _clearance := 0.0
var _rng := RandomNumberGenerator.new()
var _blob_material: ShaderMaterial


func setup(half: float, wall_thickness: float, grass_spots: Array[Vector2], crate_points: Array, clearance := 0.0) -> void:
	_half = half
	_wall_thickness = wall_thickness
	_grass_spots = grass_spots
	_crate_points = crate_points
	_clearance = clearance


func _ready() -> void:
	_rng.seed = SEED
	_build_meadow()
	_build_back_trees()
	for side: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		_build_side(side)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_build_corner(corner)
	_build_loose()
	_build_pebbles()


## 牆外的東西從離中心多遠開始放（牆外面，石頭圍欄再加 _clearance）。
func _outer() -> float:
	return _half + _wall_thickness + _clearance


func _build_meadow() -> void:
	var material := ShaderMaterial.new()
	material.shader = MEADOW_SHADER
	material.set_shader_parameter(&"base_color", MEADOW_BASE)
	material.set_shader_parameter(&"light_color", MEADOW_LIGHT)
	material.set_shader_parameter(&"dark_color", MEADOW_DARK)
	material.set_shader_parameter(&"inner_half", _half + _wall_thickness)
	var mesh := PlaneMesh.new()
	var side := (_half + _wall_thickness + MEADOW_REACH) * 2.0
	mesh.size = Vector2(side, side)
	var meadow := MeshInstance3D.new()
	meadow.name = "Meadow"
	meadow.mesh = mesh
	meadow.material_override = material
	meadow.position.y = MEADOW_HEIGHT
	add_child(meadow)


## 上排後面一排樹（離鏡頭最遠，當背景）。
func _build_back_trees() -> void:
	var at := -_outer() - 1.5
	while at < _outer() + 1.5:
		var out := _rand(BACK_TREE_OUT)
		_put(TREES[_rng.randi() % TREES.size()], Vector3(at, 0.0, -(_outer() + out)), _rand(TREE_HEIGHT), NatureKit.Look.FOREST)
		at += _rand(BACK_TREE_GAP)


## 一面牆外沿牆排一簇一簇；簇跟簇之間留空。角落另外放（_build_corner），這裡不排到角上。
func _build_side(side: Vector2) -> void:
	var outward := Vector3(side.x, 0.0, side.y)
	var along := Vector3(absf(side.y), 0.0, absf(side.x))
	var bottom := side.y > 0.0
	var top := side.y < 0.0
	var limit := _outer() - 1.6
	var at := -limit + _rng.randf_range(0.0, 1.0)
	var index := 0
	while at < limit:
		var hero_out := _rand(HERO_OUT)
		var center := outward * (_outer() + hero_out) + along * at
		_cluster(center, outward, along, bottom)
		# 左右兩排隔一簇在後面種一棵樹（上排已經有一整排樹）。
		if not top and not bottom and index % 2 == 1:
			var tree_at := outward * (_outer() + _rand(BACK_TREE_OUT)) + along * (at + _rng.randf_range(-0.8, 0.8))
			_put(TREES[_rng.randi() % TREES.size()], tree_at, _rand(TREE_HEIGHT) * 0.9, NatureKit.Look.FOREST)
		at += _rand(CLUSTER_GAP)
		index += 1


## 一簇：一個主角（底下一塊深色草皮）＋ 2 到 4 個配角圍在旁邊，靠牆那側多放一點。
func _cluster(center: Vector3, outward: Vector3, along: Vector3, low_only: bool) -> void:
	var pick: Dictionary = (HEROES_LOW if low_only else HEROES_TALL)[_rng.randi() % (HEROES_LOW if low_only else HEROES_TALL).size()]
	var height := _rand(pick["h"])
	var hero := _put(pick["model"], center, height, NatureKit.Look.PAINTED)
	var footprint := NatureKit.size_of(pick["model"]) * hero.scale.x
	_blob(center, maxf(footprint.x, footprint.z) * 0.75 + 0.25)
	var count := _rng.randi_range(2, 4)
	for i in count:
		var small: Dictionary = SMALLS[_rng.randi() % SMALLS.size()]
		var side_offset := _rng.randf_range(0.55, 1.1) * (1.0 if i % 2 == 0 else -1.0)
		# 配角往牆那側（-outward）或往外一點，不會一直排在一條線上。
		var depth := _rng.randf_range(-0.55, 0.4)
		var spot := center + along * side_offset + outward * depth
		# 別塞到牆裡：至少離牆外面 0.15。
		var out_now := spot.dot(outward) - _outer()
		if out_now < 0.15:
			spot += outward * (0.15 - out_now)
		_put(small["model"], spot, _rand(small["h"]), NatureKit.Look.PAINTED)


## 角落一大簇：上面兩角一棵樹＋兩叢灌木＋大石頭＋花；下面兩角（鏡頭這側）只放矮的。
func _build_corner(corner: Vector2) -> void:
	var diagonal := Vector3(corner.x, 0.0, corner.y)
	var base := diagonal * (_outer() + 0.7)
	var along_x := Vector3(corner.x, 0.0, 0.0)
	var along_z := Vector3(0.0, 0.0, corner.y)
	if corner.y < 0.0:
		_put(TREES[_rng.randi() % TREES.size()], diagonal * (_outer() + 2.2), _rand(TREE_HEIGHT) * 1.05, NatureKit.Look.FOREST)
		_put("_bush_" + str(_rng.randi_range(1, 3)), base + along_x * 0.6, _rng.randf_range(1.1, 1.35), NatureKit.Look.PAINTED)
		_put("_bush_4", base + along_z * 0.8, _rng.randf_range(1.3, 1.5), NatureKit.Look.PAINTED)
		_put("_stone_2", base - along_x * 0.2 + along_z * 0.1, 0.9, NatureKit.Look.PAINTED)
		_blob(base, 1.6)
	else:
		_put("_stones_1", base, 0.3, NatureKit.Look.PAINTED)
		_put("_mashroom_" + str([1, 3][_rng.randi() % 2]), base + along_x * 0.7, 0.45, NatureKit.Look.PAINTED)
		_blob(base, 1.1)
	for i in 3:
		var small: Dictionary = SMALLS[_rng.randi() % SMALLS.size()]
		var spot := base + along_x * _rng.randf_range(-0.6, 1.4) + along_z * _rng.randf_range(-0.6, 1.4)
		_put(small["model"], spot, _rand(small["h"]), NatureKit.Look.PAINTED)


## 草地上零星的單株小草、小花（下排鏡頭這側也可以，都很矮）。
func _build_loose() -> void:
	var placed := 0
	var attempts := 0
	while placed < LOOSE_COUNT and attempts < LOOSE_COUNT * 20:
		attempts += 1
		var reach := _outer() + LOOSE_OUT[1]
		var spot := Vector2(_rng.randf_range(-reach, reach), _rng.randf_range(-reach, reach))
		var out_dist := maxf(absf(spot.x), absf(spot.y)) - _outer()
		if out_dist < LOOSE_OUT[0] or out_dist > LOOSE_OUT[1]:
			continue
		var small: Dictionary = LOOSE[_rng.randi() % LOOSE.size()]
		var model: String = small["model"]
		var look := NatureKit.Look.PAINTED if model.begins_with("_") else NatureKit.Look.GRASS
		_put(model, Vector3(spot.x, 0.0, spot.y), _rand(small["h"]) * 0.85, look)
		placed += 1


## 放一個模型，縮到指定高度（公尺），隨機轉向。
func _put(model: String, at: Vector3, height: float, look: NatureKit.Look) -> Node3D:
	var scale := height / NatureKit.size_of(model).y
	return NatureKit.spawn(self, model, at, _rng.randf() * TAU, scale, look)


## 主角底下一塊深色的圓草皮（邊緣漸淡），讓東西看起來是長在地上。
func _blob(at: Vector3, radius: float) -> void:
	if _blob_material == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (1.0 - smoothstep(0.55, 1.0, d));
}
"""
		_blob_material = ShaderMaterial.new()
		_blob_material.shader = shader
		_blob_material.set_shader_parameter(&"tint", Color(BLOB_COLOR, BLOB_ALPHA))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(radius * 2.0, radius * 2.0 * _rng.randf_range(0.8, 1.0))
	var blob := MeshInstance3D.new()
	blob.name = "Blob"
	blob.mesh = mesh
	blob.material_override = _blob_material
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.position = Vector3(at.x, MEADOW_HEIGHT + 0.01, at.z)
	blob.rotation.y = _rng.randf() * TAU
	add_child(blob)


## 場內碎石片：牆邊一圈一撮一撮（每撮 2 到 4 片），中間零星幾撮。全部併成一個網格。
func _build_pebbles() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		var inward := Vector2(-side.x, -side.y)
		var along := Vector2(absf(side.y), absf(side.x))
		var at := -_half + _rng.randf_range(0.3, 1.0)
		while at < _half - 0.3:
			var depth := _rand(PEBBLE_EDGE_BAND)
			var center := Vector2(side.x, side.y) * _half + inward * depth + along * at
			_pebble_cluster(tool, center)
			at += _rand(PEBBLE_EDGE_GAP)
	var made := 0
	var attempts := 0
	while made < PEBBLE_OPEN_CLUSTERS and attempts < 200:
		attempts += 1
		var reach := _half - 1.5
		var center := Vector2(_rng.randf_range(-reach, reach), _rng.randf_range(-reach, reach))
		if _pebble_cluster(tool, center):
			made += 1
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 比安全區的染色還早畫，圈外的碎石才會跟地板一起被染到。
	material.render_priority = -2
	var pebbles := MeshInstance3D.new()
	pebbles.name = "Pebbles"
	pebbles.mesh = tool.commit()
	pebbles.material_override = material
	pebbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pebbles)


## 一撮碎石（2 到 4 片不規則五、六邊形）。位置壓到草叢或木箱就整撮不放，回傳有沒有放。
func _pebble_cluster(tool: SurfaceTool, center: Vector2) -> bool:
	for spot in _grass_spots:
		if center.distance_to(spot) < Cfg.data.grass_radius + PEBBLE_GRASS_MARGIN:
			return false
	for point: Vector3 in _crate_points:
		if center.distance_to(Vector2(point.x, point.z)) < PEBBLE_CRATE_MARGIN:
			return false
	var count := _rng.randi_range(2, 4)
	for i in count:
		var spot := center + Vector2(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.35, 0.35))
		var size := _rand(PEBBLE_SIZE) * (1.0 if i == 0 else 0.7)
		var color := PEBBLE_DARK if _rng.randf() < 0.7 else PEBBLE_LIGHT
		var corners := _rng.randi_range(5, 6)
		var start := _rng.randf() * TAU
		var ring: Array[Vector3] = []
		for k in corners:
			var angle := start + TAU * k / corners + _rng.randf_range(-0.25, 0.25)
			var radius := size * _rng.randf_range(0.75, 1.1)
			ring.append(Vector3(spot.x + cos(angle) * radius, PEBBLE_HEIGHT, spot.y + sin(angle) * radius))
		var middle := Vector3(spot.x, PEBBLE_HEIGHT, spot.y)
		for k in corners:
			tool.set_color(color)
			tool.add_vertex(middle)
			tool.add_vertex(ring[k])
			tool.add_vertex(ring[(k + 1) % corners])
	return true


## 範圍 [最小, 最大] 裡隨機一個數。
func _rand(span: Array) -> float:
	return _rng.randf_range(span[0], span[1])
