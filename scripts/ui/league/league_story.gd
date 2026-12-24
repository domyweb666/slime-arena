class_name LeagueStory
extends Control
## 故事：一張滿版的圖，左邊壓暗放一兩句話，按「繼續」才走。圖不見了就報錯、只出字。

signal done

const DIR := "res://assets/gladiator/story/"
## 故事 → 圖檔名與字。升級的三則共用同一張圖。
const STORIES: Dictionary[String, Dictionary] = {
	LeagueProgress.STORY_START: {"picture": "story_start", "text": "你被賣進鬥場，每天都要跟人拼命。\n一場一場贏下去，就能贏回自由。"},
	"wood": {"picture": "story_promote", "text": "鄉下已經沒有人打得過你了。\n你被送到城裡的木造鬥場，這裡的對手更強。"},
	"stone": {"picture": "story_promote", "text": "大家開始記得你的名字。\n石造競技場坐滿了人，都是來看你的。"},
	"rome": {"picture": "story_promote", "text": "這裡是羅馬大競技場，皇帝正在看。\n贏下這一場，你就自由了。"},
	LeagueProgress.STORY_END: {"picture": "story_free", "text": "皇帝把一把木劍交到你手上。\n從今天起，你自由了。"},
}
const SHADE_COLOR := Color("1d1009")
const TEXT_SIZE := 38
const TEXT_OUTLINE := 10
const LINE_SPACING := 10
## 左邊壓暗：從畫面左緣到畫面寬的幾成淡掉、最暗多濃。圖的左半邊是特地留給字的。
const SHADE_WIDTH_RATIO := 0.62
const SHADE_ALPHA := 0.9
const SHADE_HOLD := 0.45
## 字離安全區左緣多遠。
const TEXT_MARGIN := 64.0
const NEXT_SIZE := Vector2(240.0, 84.0)

var story := ""
var next_button: TouchButton
var has_picture := false

var _column: VBoxContainer
var _shade: TextureRect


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
		add_child(picture)
		picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_shade = _make_shade()
		add_child(_shade)
	else:
		push_error("[LeagueStory] 少了故事圖：%s，這一則只出字" % picture_path(story))
	_column = VBoxContainer.new()
	_column.mouse_filter = MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE * 2)
	add_child(_column)
	# 逗號就換行、兩句之間空一行：一行最多十二個字，不會伸到圖上的人。
	var words := LeagueStyle.label((STORIES[story]["text"] as String).replace("\n", "\n\n").replace("，", "，\n"), TEXT_SIZE, LeagueStyle.CREAM, true)
	words.add_theme_constant_override(&"line_spacing", LINE_SPACING)
	words.add_theme_constant_override(&"outline_size", TEXT_OUTLINE)
	words.add_theme_color_override(&"font_outline_color", SHADE_COLOR)
	_column.add_child(words)
	next_button = LeagueStyle.button("繼續", true, NEXT_SIZE, 36)
	next_button.name = "NextButton"
	next_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	next_button.pressed.connect(func() -> void: done.emit())
	_column.add_child(next_button)
	SafeArea.changed.connect(_place)
	_place()


func _place() -> void:
	var canvas := SafeArea.canvas_size
	_column.reset_size()
	_column.position = Vector2(SafeArea.margin_left(TEXT_MARGIN), (canvas.y - _column.size.y) * 0.5)
	if _shade != null:
		_shade.size = Vector2(canvas.x * SHADE_WIDTH_RATIO, canvas.y)


func _make_shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, SHADE_HOLD, 1.0])
	gradient.colors = PackedColorArray([Color(SHADE_COLOR, SHADE_ALPHA), Color(SHADE_COLOR, SHADE_ALPHA * 0.8), Color(SHADE_COLOR, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var made := TextureRect.new()
	made.texture = texture
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.mouse_filter = MOUSE_FILTER_IGNORE
	return made
