class_name BookPickup
extends Node3D
## 地上的技能書：一本浮在半空慢慢轉的方塊書（前後貼封面圖），腳下一圈同色的圈，上面寫名稱。
## 活著、站在地上、還沒有這一本的角色走進圈裡就撿到，書跟著消失。

const GROUP := &"book_pickups"
const TOON_SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
## 平塗模式的外框：描邊色、螢幕上固定像素粗細，方塊模式撐開轉角不裂（數值寫在 shader 的 uniform 預設值）。
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
## 平塗模式外框幾個螢幕像素（720p）：封面貼圖最外緣已經畫了 1 像素描邊色，合起來是規格的 3 像素。
const FLAT_OUTLINE_PIXELS := 2.0
const LABEL_FONT := preload("res://default_font.tres")

## 寬高照封面圖 2:3，封面圖才不會被拉扁。
const BOOK_SIZE := Vector3(0.72, 1.08, 0.26)
## 每一本的封面圖（整張就是平的封面），前後兩面都貼。
const COVER_TEXTURE_PATHS := {
	SkillBook.Type.INSTANT: "props/book_instant.png",
	SkillBook.Type.DOUBLE: "props/book_double.png",
	SkillBook.Type.SHOCK: "props/book_shock.png",
	SkillBook.Type.LETHAL: "props/book_lethal.png",
	SkillBook.Type.CHAIN: "props/book_chain.png",
}
## 封面圖離書皮多遠，貼太近會跟書皮搶著畫、一閃一閃。
const COVER_ART_GAP := 0.003
## 書頁顏色（平塗模式用 FlatPalette.CREAM）。
const PAGE_COLOR := Color(0.98, 0.95, 0.85)
const OUTLINE_THICKNESS := 0.045
## 書浮在離地多高、上下飄多少、每秒轉幾弧度。
const FLOAT_HEIGHT := 1.05
const BOB_AMOUNT := 0.12
const BOB_SPEED := 2.4
const TURN_SPEED := 1.6
## 書往後仰一點，俯視鏡頭才看得到封面。
const BOOK_TILT := -0.45
const RING_HEIGHT := 0.035
const LABEL_HEIGHT := 2.75
const APPEAR_TIME := 0.25
## 新整體風格的立方體比書矮，名稱也放低一點。
const LOOK_LABEL_HEIGHT := 1.75

var book_type := SkillBook.Type.INSTANT

var _cfg: GameConfig
var _turn: Node3D
var _clock := 0.0
var _taken := false
## 新整體風格的外觀；「原本」是 null。
var _look := LookFx.current()


## 加進場景前呼叫：指定是哪一本、放在哪裡。
func setup(type: SkillBook.Type, point: Vector3) -> void:
	book_type = type
	position = Vector3(point.x, 0.0, point.z)


func _ready() -> void:
	_cfg = Cfg.data
	add_to_group(GROUP)
	_clock = randf() * 10.0
	var color := SkillBook.color(book_type)
	_build_ring(color)
	_build_book(color)
	_build_label(color)
	# 出現時從小長到大，才不會憑空冒出來。
	_turn.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_turn, ^"scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_clock += delta
	if _look != null:
		LookFx.float_cube(_turn, _clock, BOB_SPEED)
	else:
		_turn.rotation.y += TURN_SPEED * delta
		_turn.position.y = FLOAT_HEIGHT + sin(_clock * BOB_SPEED) * BOB_AMOUNT
	if _taken:
		return
	var taker := _find_taker()
	if taker == null:
		return
	_taken = true
	taker.inventory.add(book_type)
	queue_free()


## 圈裡第一個撿得起來的角色：活著、站在地上、身上還沒有這一本。
func _find_taker() -> SlimeCharacter:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or not character.is_grounded():
			continue
		if character.inventory.has_book(book_type):
			continue
		if character.flat_distance_to(global_position) < _cfg.book_pickup_radius:
			return character
	return null


func _build_ring(color: Color) -> void:
	var ring := GroundRing.new()
	ring.name = "Ring"
	ring.position.y = RING_HEIGHT
	ring.set_radius(_cfg.book_pickup_radius)
	ring.set_ring_width(0.1)
	ring.set_colors(Color(color, 0.95), Color(color, 0.22))
	if _look != null:
		_look.style_marker(ring, color, 0.0)
	add_child(ring)


func _build_book(color: Color) -> void:
	_turn = Node3D.new()
	_turn.name = "Turn"
	_turn.position.y = FLOAT_HEIGHT
	add_child(_turn)
	if _look != null:
		# 設計稿的立方體：側面的圖案與顏色分得出是哪一本。
		_turn.add_child(_look.make_cube(_look.book_material(book_type)))
		add_child(_look.make_shadow(LookFx.CUBE_SHADOW_RADIUS))
		return
	var tilt := Node3D.new()
	tilt.name = "Tilt"
	tilt.rotation.x = BOOK_TILT
	_turn.add_child(tilt)

	var outline_material := ShaderMaterial.new()
	if Art.is_flat():
		outline_material.shader = FLAT_OUTLINE_SHADER
		outline_material.set_shader_parameter(&"box_mode", true)
		outline_material.set_shader_parameter(&"pixels_720", FLAT_OUTLINE_PIXELS)
	else:
		outline_material.shader = OUTLINE_SHADER
		outline_material.set_shader_parameter(&"thickness", OUTLINE_THICKNESS)
	var cover_material := ShaderMaterial.new()
	cover_material.shader = TOON_SHADER
	cover_material.set_shader_parameter(&"albedo", color)
	cover_material.next_pass = outline_material
	var cover_mesh := BoxMesh.new()
	cover_mesh.size = BOOK_SIZE
	var cover := MeshInstance3D.new()
	cover.name = "Cover"
	cover.mesh = cover_mesh
	cover.material_override = cover_material
	tilt.add_child(cover)

	# 書頁：比封面薄一點、上下與翻頁那一側凸出來一點，看起來才像書不像磚塊。
	var page_material := ShaderMaterial.new()
	page_material.shader = TOON_SHADER
	page_material.set_shader_parameter(&"albedo", FlatPalette.CREAM if Art.is_flat() else PAGE_COLOR)
	var page_mesh := BoxMesh.new()
	page_mesh.size = Vector3(BOOK_SIZE.x, BOOK_SIZE.y + 0.05, BOOK_SIZE.z * 0.55)
	var pages := MeshInstance3D.new()
	pages.name = "Pages"
	pages.mesh = page_mesh
	pages.material_override = page_material
	pages.position.x = 0.04
	tilt.add_child(pages)

	# 封面圖貼在兩個大面（±Z）上：書脊在 -X（書頁往 +X 凸），
	# 從 +Z 看書脊在左邊，就是正面；+Z 那面被往後仰成朝上，俯視鏡頭最常看到。
	# 背面轉 180 度朝 -Z，從後面看圖也是正的。
	assert(COVER_TEXTURE_PATHS.has(book_type), "這本技能書沒有封面圖：%d" % book_type)
	var art_material := StandardMaterial3D.new()
	art_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	art_material.albedo_texture = Art.tex(COVER_TEXTURE_PATHS[book_type])
	art_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ShaderKeeper.keep("book_cover", art_material)
	var art_mesh := QuadMesh.new()
	art_mesh.size = Vector2(BOOK_SIZE.x, BOOK_SIZE.y)
	var art_z := BOOK_SIZE.z * 0.5 + COVER_ART_GAP
	for side: float in [1.0, -1.0]:
		var art := MeshInstance3D.new()
		art.name = "CoverArtFront" if side > 0.0 else "CoverArtBack"
		art.mesh = art_mesh
		art.material_override = art_material
		art.position.z = art_z * side
		if side < 0.0:
			art.rotation.y = PI
		tilt.add_child(art)


func _build_label(color: Color) -> void:
	var label := Label3D.new()
	label.name = "NameLabel"
	label.text = SkillBook.display_name(book_type)
	label.font = LABEL_FONT
	label.font_size = 56
	label.pixel_size = 0.008
	label.outline_size = 14
	label.modulate = color.lerp(Color.WHITE, 0.45)
	label.outline_modulate = Color(0.05, 0.05, 0.08)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = LABEL_HEIGHT
	if _look != null:
		label.outline_modulate = _look.ink
		label.position.y = LOOK_LABEL_HEIGHT
	add_child(label)
