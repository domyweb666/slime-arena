class_name ItemBox
extends Node3D
## 地上的問號箱：一個浮在半空、一邊轉一邊翻的金色方塊，正中間一個「?」，腳下一圈同色的圈。
## 活著、站在地上、身上還沒有道具的角色走進圈裡就撿到（依擊殺排名抽一個道具），箱子跟著消失。
## 身上已經有道具的人走過去不會撿，箱子留著。

const GROUP := &"item_boxes"
const TOON_SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const LABEL_FONT := preload("res://default_font.tres")

## 金色方塊，跟技能書（扁的書、五種顏色）一眼分得出來。
const BOX_COLOR := Color(1.0, 0.82, 0.12)
const BOX_SIZE := 0.75
const MARK_COLOR := Color(1.0, 1.0, 1.0)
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
	ring.set_colors(Color(BOX_COLOR, 0.95), Color(BOX_COLOR, 0.22))
	add_child(ring)


func _build_box() -> void:
	_float = Node3D.new()
	_float.name = "Float"
	_float.position.y = FLOAT_HEIGHT
	add_child(_float)

	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	outline_material.set_shader_parameter(&"thickness", OUTLINE_THICKNESS)
	var material := ShaderMaterial.new()
	material.shader = TOON_SHADER
	material.set_shader_parameter(&"albedo", BOX_COLOR)
	material.next_pass = outline_material
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * BOX_SIZE
	_cube = MeshInstance3D.new()
	_cube.name = "Cube"
	_cube.mesh = mesh
	_cube.material_override = material
	_float.add_child(_cube)

	# 「?」永遠面向鏡頭、蓋在方塊前面，箱子怎麼轉都看得到。
	var mark := Label3D.new()
	mark.name = "QuestionMark"
	mark.text = "?"
	mark.font = LABEL_FONT
	mark.font_size = 96
	mark.pixel_size = 0.008
	mark.outline_size = 18
	mark.modulate = MARK_COLOR
	mark.outline_modulate = Color(0.35, 0.2, 0.02)
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.render_priority = 1
	_float.add_child(mark)
