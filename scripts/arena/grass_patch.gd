class_name GrassPatch
extends Node3D
## 草叢（第四版草方塊，多米 2026-12-17 點頭的樣板 素材原圖/第四版樣板_草方塊箱子.png）：
## 幾格拼成的不規則形狀（L 形、長條、Z 形），每格是一個矮的草方塊，站在任何一格裡就算在草裡（規則在 StealthSystem）。
## 每格：一個矮的 BoxMesh（頂面、側面貼草的圖，外框 outline_flat 3 螢幕像素，格跟格之間是貼圖畫的細線），
## 頂面上插兩排直立的草葉片（前後層次），整叢最後面那一排格子的後緣插一排高的草冠（外輪廓是鋸齒的）。
## 方塊不透明，站在裡面的人下半身被擋住。卡通、平塗兩種畫風用同一套圖（tools/art/draw_flat_blocks.py）。
## 被跳斬砸到會壓平一陣子（方塊壓扁、草葉藏起來、頂面換踩扁的圖），這段時間藏不了人，之後自己長回來。
## 格子位置由 Arena 給（setup），長回來的時間在 GameConfig 的「草叢」。

const TOP_TEXTURE_PATH := "env/grass_block_top.png"
## 壓平後的頂面：草葉全倒向同一邊、沒有亮色。
const FLAT_TEXTURE_PATH := "env/grass_block_flat.png"
const SIDE_TEXTURE_PATH := "env/grass_block_side.png"
const TUFT_TEXTURE_PATH := "env/grass_block_tuft.png"
const CROWN_TEXTURE_PATH := "env/grass_block_crown.png"
const BOX_SHADER := preload("res://shaders/textured_box.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")

## 草方塊多高、草葉片多高、草冠多高（公尺）。改了要一起改 tools/art/draw_flat_blocks.py 的 GRASS_H_M 等（貼圖照這個比例畫）。
const BLOCK_HEIGHT := 0.5
const TUFT_HEIGHT := 0.55
const CROWN_HEIGHT := 1.0
## 每格頂面上兩排草葉片的位置：離格子中心往前（正）／往後（負）幾成格寬。
const TUFT_ROWS: Array[float] = [-0.12, 0.28]
## 草冠往格子裡縮一點點，不跟方塊的面疊在同一個位置閃爍。
const CROWN_INSET := 0.02
## 被壓平時方塊的高度縮到幾成。
const FLAT_HEIGHT_SCALE := 0.12
const REGROW_TWEEN_TIME := 0.4
## 壓平時每格噴幾片碎草。
const SCRAPS_PER_CELL := 3

var _cfg: GameConfig
## 每格中心（相對這個節點，XZ）。
var _cells: Array[Vector2] = []
var _cell_size := 0.0
var _box_material: ShaderMaterial
var _blades: Node3D
var _cards: Array[MeshInstance3D] = []
var _flattened := false
var _regrow_left := 0.0
var _regrow_tween: Tween


## 加進場景前呼叫：每格中心（相對這個節點的 XZ）與格寬。
func setup(cells: Array[Vector2], cell_size: float) -> void:
	assert(not cells.is_empty(), "草叢至少要一格")
	assert(cell_size > 0.0, "格寬要大於 0：%.2f" % cell_size)
	_cells = cells
	_cell_size = cell_size


func _ready() -> void:
	assert(not _cells.is_empty(), "GrassPatch 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	_build_blades()


func _process(delta: float) -> void:
	if not _flattened:
		return
	_regrow_left -= delta
	if _regrow_left <= 0.0:
		_regrow()


## 這個點（只看 XZ）在不在這叢草的任何一格裡。
func contains(point: Vector3) -> bool:
	var offset := point - global_position
	var half := _cell_size * 0.5
	for cell in _cells:
		if absf(offset.x - cell.x) <= half and absf(offset.z - cell.y) <= half:
			return true
	return false


## 離這個點（只看 XZ）最近的一格，格子中心有多遠。
func nearest_cell_distance(point: Vector3) -> float:
	var offset := Vector2(point.x - global_position.x, point.z - global_position.z)
	var nearest := INF
	for cell in _cells:
		nearest = minf(nearest, offset.distance_to(cell))
	return nearest


## 每格中心的世界座標（地面高度）。
func cell_centers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for cell in _cells:
		out.append(global_position + Vector3(cell.x, 0.0, cell.y))
	return out


func cell_size() -> float:
	return _cell_size


## 現在藏不藏得了人（被壓平的期間藏不了）。
func conceals() -> bool:
	return not _flattened


## 被跳斬砸到：整叢瞬間壓扁、草葉藏起來、頂面換踩扁的圖、每格噴幾片碎草，過一陣子自己長回來。已經壓平時再砸會重新計時。
func flatten() -> void:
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


## 壓平時頂面換踩扁的圖、草葉片與草冠藏起來（壓扁的片只剩一條條亂線），一眼看得出這叢現在藏不了人；長回來再換回去。
func _apply_look(flat: bool) -> void:
	_box_material.set_shader_parameter(&"top_texture", Art.tex(FLAT_TEXTURE_PATH if flat else TOP_TEXTURE_PATH))
	for card in _cards:
		card.visible = not flat


func _spawn_scraps() -> void:
	var scraps := ParticleBurst.Spec.new()
	scraps.color = FlatPalette.GRASS_BLOCK
	scraps.amount = SCRAPS_PER_CELL
	scraps.lifetime = 0.5
	scraps.speed_min = 3.0
	scraps.speed_max = 6.5
	scraps.direction = Vector3.UP
	scraps.spread = 65.0
	scraps.size = 0.18
	for cell in _cells:
		ParticleBurst.spawn(self, Vector3(cell.x, 0.2, cell.y), scraps)


func _build_blades() -> void:
	_blades = Node3D.new()
	_blades.name = "Blades"
	add_child(_blades)

	var block_size := Vector3(_cell_size, BLOCK_HEIGHT, _cell_size)
	_box_material = ShaderMaterial.new()
	_box_material.shader = BOX_SHADER
	_box_material.set_shader_parameter(&"side_texture", Art.tex(SIDE_TEXTURE_PATH))
	_box_material.set_shader_parameter(&"top_texture", Art.tex(TOP_TEXTURE_PATH))
	_box_material.set_shader_parameter(&"box_size", block_size)
	_box_material.set_shader_parameter(&"side_tile", Vector2(_cell_size, BLOCK_HEIGHT))
	_box_material.set_shader_parameter(&"top_tile", Vector2(_cell_size, _cell_size))
	# 兩種畫風都照平塗算：面照貼圖原色，側面不壓暗（樣板的草方塊正面、側面同一個深青綠）。
	_box_material.set_shader_parameter(&"flat_style", true)
	_box_material.set_shader_parameter(&"flat_side_shade", 1.0)
	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	outline_material.set_shader_parameter(&"box_mode", true)
	_box_material.next_pass = outline_material
	var mesh := BoxMesh.new()
	mesh.size = block_size
	for cell in _cells:
		var block := MeshInstance3D.new()
		block.name = "Block"
		block.mesh = mesh
		block.material_override = _box_material
		block.position = Vector3(cell.x, BLOCK_HEIGHT * 0.5, cell.y)
		_blades.add_child(block)

	_cards.append(_build_cards("Tufts", TUFT_TEXTURE_PATH, _tuft_quads()))
	var crowns := _crown_quads()
	if not crowns.is_empty():
		_cards.append(_build_cards("Crowns", CROWN_TEXTURE_PATH, crowns))


## 草葉片：每格兩排，一片一格寬，朝鏡頭（+Z）直立在頂面上。相鄰格子左右翻面，同一張圖排在一起才不會一模一樣。
## 每片是 [左下角, 寬, 高, 左右翻面]。
func _tuft_quads() -> Array[Array]:
	var quads: Array[Array] = []
	var half := _cell_size * 0.5
	for i in _cells.size():
		var cell := _cells[i]
		for r in TUFT_ROWS.size():
			var corner := Vector3(cell.x - half, BLOCK_HEIGHT, cell.y + TUFT_ROWS[r] * _cell_size)
			quads.append([corner, _cell_size, TUFT_HEIGHT, (i + r) % 2 == 1])
	return quads


## 草冠：後面沒有同一叢的格子（整叢最後面那一排）才插，貼著格子的後緣。
func _crown_quads() -> Array[Array]:
	var quads: Array[Array] = []
	var half := _cell_size * 0.5
	for i in _cells.size():
		var cell := _cells[i]
		if _has_cell(cell + Vector2(0.0, -_cell_size)):
			continue
		var corner := Vector3(cell.x - half, BLOCK_HEIGHT - CROWN_INSET, cell.y - half + CROWN_INSET)
		quads.append([corner, _cell_size, CROWN_HEIGHT, i % 2 == 1])
	return quads


func _has_cell(point: Vector2) -> bool:
	for cell in _cells:
		if cell.distance_to(point) < _cell_size * 0.1:
			return true
	return false


## 一組直立的片合成一個網格（一叢一個，不用每片一個節點）。片是不透明＋切掉透明邊（alpha scissor），不用排前後順序。
func _build_cards(card_name: String, texture_path: String, quads: Array[Array]) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.BACK)
	for quad in quads:
		var corner: Vector3 = quad[0]
		var width: float = quad[1]
		var height: float = quad[2]
		var flip: bool = quad[3]
		var u0 := 1.0 if flip else 0.0
		var u1 := 0.0 if flip else 1.0
		var bl := corner
		var br := corner + Vector3(width, 0.0, 0.0)
		var tl := corner + Vector3(0.0, height, 0.0)
		var tr := corner + Vector3(width, height, 0.0)
		for vertex: Array in [[bl, Vector2(u0, 1.0)], [tr, Vector2(u1, 0.0)], [tl, Vector2(u0, 0.0)],
				[bl, Vector2(u0, 1.0)], [br, Vector2(u1, 1.0)], [tr, Vector2(u1, 0.0)]]:
			tool.set_uv(vertex[1])
			tool.add_vertex(vertex[0])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 不重複取樣：不然圖最下面一排（草葉的根，不透明）會被濾鏡捲到圖的上緣，片的頂上多一條細線。
	material.texture_repeat = false
	material.albedo_texture = Art.tex(texture_path)
	var cards := MeshInstance3D.new()
	cards.name = card_name
	cards.mesh = tool.commit()
	cards.material_override = material
	cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blades.add_child(cards)
	return cards
