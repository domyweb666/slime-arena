class_name CareerScreen
extends Node3D
## 試玩版「打上去」的主場景：後面是真的沙坑，前面是商店（CareerShop）。這裡只接線、換場景。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"

var progress: CareerProgress
var shop: CareerShop


func _ready() -> void:
	progress = CareerProgress.current()
	ArenaBounds.set_diameter(CareerData.ARENA_DIAMETER)
	add_child(ARENA_SCENE.instantiate())
	var camera_rig := CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var dim := ColorRect.new()
	dim.color = LeagueStyle.DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shop = CareerShop.new(progress)
	shop.home_requested.connect(_change.bind(START_SCENE_PATH))
	shop.fight_requested.connect(func() -> void:
		progress.start_match()
		_change(MATCH_SCENE_PATH)
	)
	canvas.add_child(shop)


func _change(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("[CareerScreen] 換不了場景 %s：%s" % [path, error_string(error)])
