class_name RunStory
extends Control
## 故事（每段只在第一次放）。現在是替身（一段字加「繼續」），而且關著：READY 是 false，RunScreen 就不會放、也不會記成看過。
## 做故事頁的人把畫面做好（圖與字照 LeagueStory.STORIES，RunData.STORIES 的 league 欄是哪一則）再把 READY 改成 true。
## 放完發 done，RunScreen 會呼叫 progress.mark_story(id)。

signal done

const READY := false
const T := KitColors.Tone
const NEXT_SIZE := Vector2(300.0, 92.0)

var story := &""
var next_button: TouchButton


func _init(id: StringName) -> void:
	story = id


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var text: String = LeagueStory.STORIES[RunData.story(story)["league"]]["text"]
	column.add_child(Kit.label(text, 30))
	next_button = Kit.button("繼續", T.GREEN, NEXT_SIZE, 40)
	next_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	next_button.pressed.connect(func() -> void: done.emit())
	column.add_child(next_button)
