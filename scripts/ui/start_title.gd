class_name StartTitle
extends Control
## 開始畫面的門面：大大的「跳斬大戰」四個字（自己，用 make_title() 建），與站在旁邊的大劍客（make_hero）。
## 字是新介面的樣子（2026-12-27 B 粗描邊卡通）：亮黃的面、下緣一條橘、一圈深色粗描邊、底下露出一截厚度，整塊斜一點。
## 大劍客是真的模型即時擺姿勢，模型、隊伍色改了這裡會跟著變。

const TEXT := "跳斬大戰"
const FONT_SIZE := 150
## 字跟字中心隔多遠、整塊多高、字的中心在哪、整塊斜幾度。
const SPACING := 162.0
const HEIGHT := 208.0
const CENTER_Y := 98.0
const TILT := -3.0
## 描邊多粗（引擎的 outline_size）、底下的厚度、面下緣那條多高。
const OUTLINE := 36
const DEPTH := 13.0
const LIP := 7.0
## 由底到面一層一層疊：[往下錯開多少, 描邊多粗, 顏色]。
const LAYERS: Array[Array] = [
	[DEPTH, OUTLINE, KitColors.OUTLINE],
	[0.0, OUTLINE, KitColors.OUTLINE],
	[0.0, 0, KitColors.TITLE_SHADE],
	[-LIP, 0, KitColors.TITLE_FACE],
]
## 大劍客那一塊多大；畫的時候多畫幾倍，手機上才不會糊。
const HERO_SIZE := Vector2(430.0, 560.0)
const HERO_OVERSAMPLE := 2
const HERO_YAW_DEG := 25.0


## 排版用的那一格（放進容器的是它），遊戲名在裡面斜著放：容器會把直接放進去的東西轉回正的。
static func make_title() -> Control:
	var slot := Control.new()
	slot.name = "TitleSlot"
	slot.mouse_filter = MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(SPACING * TEXT.length(), HEIGHT)
	slot.size_flags_horizontal = SIZE_SHRINK_CENTER
	var title := StartTitle.new()
	title.name = "Title"
	title.size = slot.custom_minimum_size
	title.pivot_offset = title.size * 0.5
	title.rotation_degrees = TILT
	slot.add_child(title)
	return slot


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for layer in LAYERS:
		for i in TEXT.length():
			_add_letter(i, layer)


func _add_letter(index: int, layer: Array) -> void:
	var letter := Kit.label(TEXT[index], FONT_SIZE, layer[2], layer[1])
	add_child(letter)
	letter.size = Vector2(SPACING, FONT_SIZE * 1.6)
	letter.position = Vector2(SPACING * (index + 0.5), CENTER_Y + layer[0]) - letter.size * 0.5


## 站著的大劍客（有呼吸的動作），畫在自己的小世界裡，背景是透明的。
static func make_hero() -> TextureRect:
	var viewport := SubViewport.new()
	viewport.name = "Stage"
	viewport.size = Vector2i(HERO_SIZE) * HERO_OVERSAMPLE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	var model := FoeLook.model(FoeLook.hero_id()).instantiate() as Node3D
	model.rotation_degrees.y = HERO_YAW_DEG
	viewport.add_child(model)
	var material := GladiatorVisual.team_material(TeamPalette.player_color())
	if FoeLook.hero_id() == FoeLook.HERO_V2:
		FoeLook.paint_new_body(material)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = material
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
	# 新主角有羽冠與大劍，比舊的高也比舊的寬：整段待機動作（劍會晃）從羽冠頂到劍尖都要在這一塊裡面，左右各留十幾像素。披風 2026-12-30 拿掉後取景沒動，看過還在框裡。
	camera.fov = 28.5
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.4, 1.33, 7.4)).looking_at(Vector3(0.4, 1.45, 0.0))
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
	gradient.colors = PackedColorArray([Color(KitColors.OUTLINE, 0.75), Color(KitColors.OUTLINE, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var shadow := LeagueStyle.picture(texture, Vector2.ZERO)
	shadow.name = "HeroShadow"
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	shadow.show_behind_parent = true
	shadow.size = Vector2(220.0, 48.0)
	shadow.position = Vector2(HERO_SIZE.x * 0.39 - 110.0, HERO_SIZE.y * 0.85 - 24.0)
	return shadow
