class_name CareerHero
extends Control
## 商店左邊站著的大劍客：開始畫面那一個（StartTitle.make_hero），穿著現在的裝備，換了馬上看得到。

const CHEER_TIME := 1.6

var _picture: TextureRect
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _material: ShaderMaterial
## 這次穿上去的東西（網格，或掛在骨頭上的掛點），換裝時拿掉。
var _worn: Array[Node] = []


func _init(gear: Array[String]) -> void:
	name = "Hero"
	mouse_filter = MOUSE_FILTER_IGNORE
	_picture = StartTitle.make_hero()
	add_child(_picture)
	var stage := _picture.get_node(^"Stage")
	var found := stage.find_children("*", "Skeleton3D", true, false)
	assert(found.size() == 1, "大劍客模型要剛好一副骨架")
	_skeleton = found[0]
	_player = stage.get_child(0).get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	_player.get_animation(&"victory").loop_mode = Animation.LOOP_LINEAR
	_material = GladiatorVisual.team_material(TeamPalette.player_color())
	_material.set_shader_parameter(&"base_tex", load(GearLook.BASE_TEXTURE))
	_material.set_shader_parameter(&"mask_tex", load(GearLook.MASK_TEXTURE))
	wear(gear)


func _ready() -> void:
	resized.connect(_fit)
	_fit()


## 照高度縮放，左右置中。
func _fit() -> void:
	var ratio := minf(size.y / StartTitle.HERO_SIZE.y, 1.0)
	_picture.size = StartTitle.HERO_SIZE
	_picture.scale = Vector2.ONE * ratio
	_picture.position = Vector2((size.x - StartTitle.HERO_SIZE.x * ratio) * 0.5, size.y - StartTitle.HERO_SIZE.y * ratio)


func wear(gear: Array[String]) -> void:
	for node in _worn:
		node.get_parent().remove_child(node)
		node.queue_free()
	_worn.clear()
	for mesh in GearLook.apply(_skeleton, gear):
		mesh.material_override = _material
		mesh.layers = FighterLight.LAYER
		_worn.append(mesh if mesh.get_parent() == _skeleton else mesh.get_parent())


## 買到東西：舉劍高興一下再站好。
func cheer() -> void:
	_player.play(&"victory", 0.15)
	var tween := create_tween()
	tween.tween_interval(CHEER_TIME)
	tween.tween_callback(_player.play.bind(&"idle", 0.25))
