class_name RunScreen
extends Node3D
## 「打進羅馬」的主場景：後面是真的沙坑，前面照進度（RunProgress.state）換頁：路線圖、選牌、結算。這裡只管流程與換場景。
## 對戰打完、開始畫面按「打進羅馬」都回到這裡。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"

var progress: RunProgress
## 現在這一頁：RunMap、RunPick 或 RunResult。
var page: Control

var _canvas: CanvasLayer


func _ready() -> void:
	progress = RunProgress.current()
	ArenaBounds.set_diameter(RunData.ARENA_DIAMETER)
	add_child(ARENA_SCENE.instantiate())
	var camera_rig := CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	_canvas = CanvasLayer.new()
	add_child(_canvas)
	var dim := ColorRect.new()
	dim.color = LeagueStyle.DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_page()


## 照現在的進度換一頁。
func show_page() -> void:
	if page != null:
		_canvas.remove_child(page)
		page.queue_free()
	match progress.state:
		RunProgress.State.PICK:
			var pick := RunPick.new(progress)
			pick.card_picked.connect(_on_card_picked)
			page = pick
		RunProgress.State.RESULT:
			var result := RunResult.new(progress)
			result.again_requested.connect(func() -> void:
				progress.start_again()
				show_page()
			)
			result.home_requested.connect(_change.bind(START_SCENE_PATH))
			page = result
		_:
			var map := RunMap.new(progress)
			map.station_chosen.connect(_on_station_chosen)
			map.home_requested.connect(_change.bind(START_SCENE_PATH))
			page = map
	_canvas.add_child(page)


func _on_station_chosen(id: StringName) -> void:
	if not progress.enter(id):
		push_error("[RunScreen] 現在不能去這一站：%s" % id)
		return
	if progress.state == RunProgress.State.FIGHT:
		_change(MATCH_SCENE_PATH)
	else:
		show_page()


func _on_card_picked(id: StringName) -> void:
	if not progress.pick(id):
		push_error("[RunScreen] 這張牌不能拿：%s" % id)
		return
	show_page()


func _change(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("[RunScreen] 換不了場景 %s：%s" % [path, error_string(error)])


## 三頁共用：避開瀏海、置中的一欄。
static func make_column(parent: Control) -> VBoxContainer:
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := CenterContainer.new()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(safe)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	safe.add_child(column)
	var inset := func() -> void: SafeArea.inset(safe, LeagueStyle.MARGIN)
	SafeArea.changed.connect(inset)
	parent.tree_exiting.connect(func() -> void: SafeArea.changed.disconnect(inset))
	inset.call()
	return column


static func add_line(column: Control, text: String, font_size := 26, color := LeagueStyle.CREAM) -> Label:
	var line := LeagueStyle.label(text, font_size, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(line)
	return line
