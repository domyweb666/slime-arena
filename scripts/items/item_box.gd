class_name ItemBox
extends Node3D
## 地上的問號箱：一個浮在半空、一邊轉一邊翻的金色方塊，每一面都貼著「?」的圖，腳下一圈同色的圈。
## 活著、站在地上、身上還沒有道具的角色走進圈裡就撿到（依擊殺排名抽一個道具），箱子跟著消失。
## 身上已經有道具的人走過去不會撿，箱子留著。

const GROUP := &"item_boxes"
const TEXTURED_BOX_SHADER := preload("res://shaders/textured_box.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
## 平塗模式的外框：描邊色、螢幕上固定像素粗細，方塊模式撐開轉角不裂（數值寫在 shader 的 uniform 預設值）。
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
## 平塗模式外框幾個螢幕像素（720p）：貼圖最外緣已經畫了 1 像素描邊色，合起來是規格的 3 像素。
const FLAT_OUTLINE_PIXELS := 2.0
## 平塗模式頂面往白色推幾成（六面貼同一張圖，規格要頂面亮一階；色票琥珀本色→亮面約四成）。
const FLAT_TOP_LIGHTEN := 0.4
## 一面的圖（金色箱面加白色「?」），六面都貼同一張。
const BOX_TEXTURE_PATH := "props/itembox.png"

## 金色方塊，跟技能書（扁的書、五種顏色）一眼分得出來；腳下的圈用這個顏色（平塗模式用 FlatPalette.AMBER）。
const BOX_COLOR := Color(1.0, 0.82, 0.12)
const BOX_SIZE := 0.75
const OUTLINE_THICKNESS := 0.045
## 箱子浮在離地多高、上下飄多少、每秒轉幾弧度（Y 軸轉加上 X 軸慢慢翻）。
const FLOAT_HEIGHT := 1.0
const BOB_AMOUNT := 0.12
const BOB_SPEED := 3.0
const TURN_SPEED := 2.2
const TUMBLE_SPEED := 0.9
const RING_HEIGHT := 0.035
const APPEAR_TIME := 0.25

var _cfg: GameConfig
var _float: Node3D
var _cube: MeshInstance3D
var _clock := 0.0
var _taken := false
## 新整體風格的外觀；「原本」是 null。
var _look := LookFx.current()


## 加進場景前呼叫：放在哪裡。
func setup(point: Vector3) -> void:
	position = Vector3(point.x, 0.0, point.z)


func _ready() -> void:
	_cfg = Cfg.data
	add_to_group(GROUP)
	_clock = randf() * 10.0
	_build_ring()
	_build_box()
	# 出現時從小長到大，才不會憑空冒出來。
	_float.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_float, ^"scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_clock += delta
	if _look != null:
		LookFx.float_cube(_float, _clock, BOB_SPEED)
	else:
		_cube.rotation.y += TURN_SPEED * delta
		_cube.rotation.x += TUMBLE_SPEED * delta
		_float.position.y = FLOAT_HEIGHT + sin(_clock * BOB_SPEED) * BOB_AMOUNT
	if _taken:
		return
	var taker := _find_taker()
	if taker == null:
		return
	_taken = true
	taker.items.give(PowerItem.roll(PowerItem.band_for(taker)))
	queue_free()


## 圈裡第一個撿得起來的角色：活著、站在地上、身上沒有道具。
func _find_taker() -> SlimeCharacter:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or not character.is_grounded():
			continue
		if character.items.has_item():
			continue
		if character.flat_distance_to(global_position) < _cfg.item_pickup_radius:
			return character
	return null


func _build_ring() -> void:
	var ring := GroundRing.new()
	ring.name = "Ring"
	ring.position.y = RING_HEIGHT
	ring.set_radius(_cfg.item_pickup_radius)
	ring.set_ring_width(0.1)
	ring.set_dashes(16.0)
	var color := FlatPalette.AMBER if Art.is_flat() else BOX_COLOR
	ring.set_colors(Color(color, 0.95), Color(color, 0.22))
	if _look != null:
		_look.style_marker(ring, _look.box_color, 0.4)
	add_child(ring)


func _build_box() -> void:
	_float = Node3D.new()
	_float.name = "Float"
	_float.position.y = FLOAT_HEIGHT
	add_child(_float)
	if _look != null:
		# 跟書同一種立方體，大一號、兩面都是問號、頂面有緞帶。
		_cube = _look.make_cube(_look.box_material())
		_float.add_child(_cube)
		add_child(_look.make_shadow(LookFx.CUBE_SHADOW_RADIUS * 1.1))
		return

	var outline_material := ShaderMaterial.new()
	if Art.is_flat():
		outline_material.shader = FLAT_OUTLINE_SHADER
		outline_material.set_shader_parameter(&"box_mode", true)
		outline_material.set_shader_parameter(&"pixels_720", FLAT_OUTLINE_PIXELS)
	else:
		outline_material.shader = OUTLINE_SHADER
		outline_material.set_shader_parameter(&"thickness", OUTLINE_THICKNESS)
	# 每一面剛好一張圖（貼圖大小填跟面一樣大），「?」直接畫在圖上，箱子怎麼轉都看得到。
	var material := ShaderMaterial.new()
	material.shader = TEXTURED_BOX_SHADER
	var box_texture := Art.tex(BOX_TEXTURE_PATH)
	material.set_shader_parameter(&"side_texture", box_texture)
	material.set_shader_parameter(&"top_texture", box_texture)
	material.set_shader_parameter(&"box_size", Vector3.ONE * BOX_SIZE)
	material.set_shader_parameter(&"side_tile", Vector2.ONE * BOX_SIZE)
	material.set_shader_parameter(&"top_tile", Vector2.ONE * BOX_SIZE)
	# 平塗：朝畫面右邊的面暗一階、朝上的面亮一階，正面照貼圖原色。
	material.set_shader_parameter(&"flat_style", Art.is_flat())
	material.set_shader_parameter(&"flat_top_lighten", FLAT_TOP_LIGHTEN)
	material.next_pass = outline_material
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * BOX_SIZE
	_cube = MeshInstance3D.new()
	_cube.name = "Cube"
	_cube.mesh = mesh
	_cube.material_override = material
	_float.add_child(_cube)
