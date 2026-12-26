class_name RunScreen
extends Node3D
## 「打進羅馬」的主場景：後面是真的沙坑，前面照進度（RunProgress.state）換頁：路線圖、選牌、休息、結算。這裡只管流程與換場景。
## 對戰打完、開始畫面按「打進羅馬」都回到這裡。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"

var progress: RunProgress
## 現在這一頁：RunMap、RunPick、RunRest 或 RunResult。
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
	match progress.state:
		RunProgress.State.PICK:
			var pick := RunPick.new(progress)
			pick.card_picked.connect(_on_card_picked)
			_swap(pick)
		RunProgress.State.RESULT:
			var result := RunResult.new(progress)
			result.again_requested.connect(func() -> void:
				progress.start_again()
				show_page()
			)
			result.home_requested.connect(_change.bind(START_SCENE_PATH))
			_swap(result)
		_:
			var map := RunMap.new(progress)
			map.station_chosen.connect(_on_station_chosen)
			map.home_requested.connect(_change.bind(START_SCENE_PATH))
			_swap(map)


func _swap(next: Control) -> void:
	if page != null:
		_canvas.remove_child(page)
		page.queue_free()
	page = next
	_canvas.add_child(page)


func _on_station_chosen(id: StringName) -> void:
	if not progress.enter(id):
		push_error("[RunScreen] 現在不能去這一站：%s" % id)
		return
	if progress.state == RunProgress.State.FIGHT:
		_change(MATCH_SCENE_PATH)
	else:
		# 不用打的站只有休息：血已經補好，先給他看補了多少再回路線圖。
		var rest := RunRest.new(progress)
		rest.closed.connect(show_page)
		_swap(rest)


func _on_card_picked(id: StringName) -> void:
	if not progress.pick(id):
		push_error("[RunScreen] 這張牌不能拿：%s" % id)
		return
	show_page()


func _change(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("[RunScreen] 換不了場景 %s：%s" % [path, error_string(error)])


## 休息、結算共用：避開瀏海、置中的一欄。
static func make_column(parent: Control) -> VBoxContainer:
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := CenterContainer.new()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(safe)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	safe.add_child(column)
	keep_safe(parent, safe)
	return column


## inside 鋪滿這一頁、避開瀏海，轉向時重擺一次。
static func keep_safe(owner_page: Control, inside: Control) -> void:
	var inset := func() -> void: SafeArea.inset(inside, LeagueStyle.MARGIN)
	SafeArea.changed.connect(inset)
	owner_page.tree_exiting.connect(func() -> void: SafeArea.changed.disconnect(inset))
	inset.call()


## 還不能按的按鈕：樣子留著、整顆變暗。引擎預設會換成另一種底，這裡蓋掉。
static func set_ready_look(button: TouchButton, can_press: bool) -> void:
	button.disabled = not can_press
	button.add_theme_stylebox_override(&"disabled", button.get_theme_stylebox(&"normal"))
	button.add_theme_color_override(&"font_disabled_color", LeagueStyle.CREAM)
	button.modulate = Color.WHITE if can_press else Color(0.5, 0.47, 0.46)


## 頭盔圖加數字。
static func helmet_count(count: int, side: float, font_size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	row.add_child(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * side))
	var words := LeagueStyle.label(str(count), font_size, LeagueStyle.GOLD, true)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	return row


static func add_line(column: Control, text: String, font_size := 26, color := LeagueStyle.CREAM) -> Label:
	var line := LeagueStyle.label(text, font_size, color)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(line)
	return line
