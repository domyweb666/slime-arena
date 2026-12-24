class_name LeagueStory
extends Control
## 故事：一張圖配一兩句話，按「繼續」才走。圖還沒有就只出字。

signal done

const DIR := "res://assets/gladiator/story/"
## 故事 → 圖檔名與字。升級的三則共用同一張圖。
const STORIES: Dictionary[String, Dictionary] = {
	LeagueProgress.STORY_START: {"picture": "start", "text": "你被賣進鬥場，每天都要跟人拼命。\n一場一場贏下去，就能贏回自由。"},
	"wood": {"picture": "upgrade", "text": "鄉下已經沒有人打得過你了。\n你被送到城裡的木造鬥場，這裡的對手更強。"},
	"stone": {"picture": "upgrade", "text": "大家開始記得你的名字。\n石造競技場坐滿了人，都是來看你的。"},
	"rome": {"picture": "upgrade", "text": "這裡是羅馬大競技場，皇帝正在看。\n贏下這一場，你就自由了。"},
	LeagueProgress.STORY_END: {"picture": "end", "text": "皇帝把一把木劍交到你手上。\n從今天起，你自由了。"},
}
const TEXT_SIZE := 32
const BAND_HEIGHT := 196.0

var story := ""
var next_button: TouchButton
var has_picture := false

var _row: HBoxContainer
var _band: ColorRect


static func picture_path(id: String) -> String:
	return DIR + (STORIES[id]["picture"] as String) + ".png"


static func missing() -> Array[String]:
	var paths: Array[String] = []
	for id in STORIES:
		var path := picture_path(id)
		if not ResourceLoader.exists(path) and not path in paths:
			paths.append(path)
	return paths


func _init(id: String) -> void:
	assert(STORIES.has(id), "沒有這則故事：%s" % id)
	story = id


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	has_picture = ResourceLoader.exists(picture_path(story))
	if has_picture:
		var picture := LeagueStyle.picture(load(picture_path(story)) as Texture2D, Vector2.ZERO)
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.clip_contents = true
		add_child(picture)
		picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_band = ColorRect.new()
	_band.color = Color("1d1009", 0.86)
	_band.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_band)
	_row = HBoxContainer.new()
	_row.mouse_filter = MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	add_child(_row)
	var words := LeagueStyle.label(STORIES[story]["text"], TEXT_SIZE, LeagueStyle.CREAM, true)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.size_flags_vertical = SIZE_EXPAND_FILL
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.add_theme_constant_override(&"line_spacing", 10)
	_row.add_child(words)
	next_button = LeagueStyle.button("繼續", true, Vector2(220.0, 80.0), 34)
	next_button.name = "NextButton"
	next_button.size_flags_vertical = SIZE_SHRINK_CENTER
	next_button.pressed.connect(func() -> void: done.emit())
	_row.add_child(next_button)
	SafeArea.changed.connect(_place)
	_place()


## 有圖：字在下面一條。沒有圖：同一條放在畫面中間。
func _place() -> void:
	var canvas := SafeArea.canvas_size
	var height := BAND_HEIGHT + SafeArea.bottom
	var top := canvas.y - height if has_picture else (canvas.y - height) * 0.5
	_band.position = Vector2(0.0, top)
	_band.size = Vector2(canvas.x, height)
	var left := SafeArea.margin_left(60.0)
	_row.position = Vector2(left, top)
	_row.size = Vector2(canvas.x - left - SafeArea.margin_right(60.0), BAND_HEIGHT)
