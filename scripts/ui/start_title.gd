class_name StartTitle
extends Control
## 開始畫面的門面：青銅鑄的「跳斬大戰」四個字（自己），與站在旁邊的大劍客（make_hero）。
## 大劍客是真的模型即時擺姿勢，模型、隊伍色改了這裡會跟著變。

const TEXT := "跳斬大戰"
const SHADER := preload("res://shaders/title_bronze.gdshader")
const FONT_SIZE := 160
## 字跟字中心隔多遠、整塊多高、字的中心在哪。
const SPACING := 174.0
const HEIGHT := 208.0
const CENTER_Y := 98.0
## 由底到面一層一層疊：[往右下錯開多少, 描邊多粗, 字的顏色, 描邊的顏色, 是不是青銅面]。
const LAYERS: Array[Array] = [
	[Vector2(5.0, 14.0), 26, Color("150b06"), Color("150b06"), false],
	[Vector2(0.0, 0.0), 26, Color("2a180e"), Color("2a180e"), false],
	[Vector2(0.0, 7.0), 8, Color("6b3a18"), Color("6b3a18"), false],
	[Vector2(0.0, 3.0), 8, Color("8a5223"), Color("8a5223"), false],
	[Vector2(-1.0, -2.0), 6, Color("ffe7a6"), Color("ffe7a6"), false],
	[Vector2.ZERO, 0, Color.WHITE, Color.WHITE, true],
]
## 大劍客那一塊多大；畫的時候多畫幾倍，手機上才不會糊。
const HERO_SIZE := Vector2(430.0, 560.0)
const HERO_OVERSAMPLE := 2
const HERO_YAW_DEG := 25.0

var _metal: ShaderMaterial


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SPACING * TEXT.length(), HEIGHT)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	_metal = ShaderMaterial.new()
	_metal.shader = SHADER
	for layer in LAYERS:
		for i in TEXT.length():
			_add_letter(i, layer)
	set_notify_transform(true)
	_fit_metal.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_fit_metal()


## 青銅的明暗是照字在畫面上的高度畫的。
func _fit_metal() -> void:
	var middle := global_position.y + CENTER_Y
	_metal.set_shader_parameter(&"top", middle - FONT_SIZE * 0.47)
	_metal.set_shader_parameter(&"bottom", middle + FONT_SIZE * 0.47)


func _add_letter(index: int, layer: Array) -> void:
	var letter := LeagueStyle.label(TEXT[index], FONT_SIZE, layer[2], true)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.add_theme_constant_override(&"outline_size", layer[1])
	letter.add_theme_color_override(&"font_outline_color", layer[3])
	if layer[4]:
		letter.material = _metal
	add_child(letter)
	letter.size = Vector2(SPACING, FONT_SIZE * 1.6)
	letter.position = Vector2(SPACING * (index + 0.5), CENTER_Y) + layer[0] - letter.size * 0.5


## 站著的大劍客（有呼吸的動作），畫在自己的小世界裡，背景是透明的。
static func make_hero() -> TextureRect:
	var viewport := SubViewport.new()
	viewport.name = "Stage"
	viewport.size = Vector2i(HERO_SIZE) * HERO_OVERSAMPLE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	var model := FoeLook.model(FoeLook.HERO).instantiate() as Node3D
	model.rotation_degrees.y = HERO_YAW_DEG
	viewport.add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = GladiatorVisual.team_material(TeamPalette.player_color())
		(node as MeshInstance3D).layers = FighterLight.LAYER
	var player := model.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	player.get_animation(&"idle").loop_mode = Animation.LOOP_LINEAR
	player.autoplay = &"idle"
	viewport.add_child(FighterLight.new())
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.12
	viewport.add_child(world)
	var camera := Camera3D.new()
	camera.fov = 19.8
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.33, 1.0, 7.4)).looking_at(Vector3(0.33, 1.12, 0.0))
	viewport.add_child(camera)

	var picture := LeagueStyle.picture(viewport.get_texture(), HERO_SIZE)
	picture.name = "Hero"
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	picture.add_child(viewport)
	picture.add_child(_make_hero_shadow())
	return picture


## 腳下一塊淡影子，人才不會像飄著。
static func _make_hero_shadow() -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(LeagueStyle.INK, 0.75), Color(LeagueStyle.INK, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var shadow := LeagueStyle.picture(texture, Vector2.ZERO)
	shadow.name = "HeroShadow"
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	shadow.show_behind_parent = true
	shadow.size = Vector2(320.0, 70.0)
	shadow.position = Vector2(HERO_SIZE.x * 0.38 - 160.0, HERO_SIZE.y * 0.87 - 35.0)
	return shadow
