class_name LeagueScreen
extends Node3D
## 聯賽的主場景：照進度決定現在要看故事、選卡、選裝備還是場地圖（LeagueProgress.next_step），做完一件接下一件。
## 背景是現在這個場地的真場地，上面壓暗一層。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"

var progress: LeagueProgress
## 現在顯示的那一頁（LeagueStory、LeaguePick、LeagueMap）。
var page: Control

var _canvas: CanvasLayer


func _ready() -> void:
	progress = LeagueProgress.current()
	ArenaBounds.set_diameter(progress.venue_data()["diameter"])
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
	show_step()


func show_step() -> void:
	if page != null:
		page.queue_free()
	match progress.next_step():
		LeagueProgress.Step.CARD:
			page = _make_pick("", progress.pick_card)
		LeagueProgress.Step.GEAR:
			page = _make_pick(progress.gear_slot(), progress.pick_gear)
		LeagueProgress.Step.STORY:
			page = _make_story()
		LeagueProgress.Step.MAP:
			page = _make_map()
	_canvas.add_child(page)


func _make_pick(slot: String, pick: Callable) -> LeaguePick:
	var made := LeaguePick.new(progress, slot)
	made.picked.connect(func(id: String) -> void:
		pick.call(id)
		# 選完裝備就換場地了：整個重載，背景才會跟著換。
		if slot.is_empty():
			show_step()
		else:
			_change(get_tree().reload_current_scene)
	)
	return made


func _make_story() -> LeagueStory:
	var made := LeagueStory.new(progress.pending_story())
	made.done.connect(func() -> void:
		progress.mark_story_seen(made.story)
		show_step()
	)
	return made


func _make_map() -> LeagueMap:
	var made := LeagueMap.new(progress)
	made.home_requested.connect(func() -> void: _change(get_tree().change_scene_to_file.bind(START_SCENE_PATH)))
	made.fight_requested.connect(func() -> void:
		LeagueProgress.playing = true
		CareerProgress.playing = false
		RunProgress.playing = false
		MatchRules.next = progress.match_rules()
		_change(get_tree().change_scene_to_file.bind(MATCH_SCENE_PATH))
	)
	made.restart_requested.connect(func() -> void:
		progress.restart()
		_change(get_tree().reload_current_scene)
	)
	return made


func _change(change_scene: Callable) -> void:
	var error: Error = change_scene.call()
	if error != OK:
		push_error("[LeagueScreen] 換場景失敗：%s" % error_string(error))
