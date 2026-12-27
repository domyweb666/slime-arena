class_name EliteIntro
extends CanvasLayer
## 開打前的出場：鏡頭依序帶過這場的菁英，播他的出場動作，秀名字與那句話，點一下跳過。
## 整棵樹停住（比賽時間、冷卻、電腦都不動），只有這個節點在跑。用自己的鏡頭，放完把畫面還給原本的鏡頭。
## 同一場再打一次時放短的。測試與模擬不放，除非命令列加 FORCE_FLAG。

signal finished

const FORCE_FLAG := "--elite-intro"
## 蓋在 HUD（1）上面。
const LAYER := 2
## 每個人幾秒（含鏡頭移過去）、鏡頭移過去幾秒、最後回到玩家幾秒。三個人加起來不可以超過 4 秒。
const FULL := { "each": 1.15, "travel": 0.3, "back": 0.4 }
const SHORT := { "each": 0.55, "travel": 0.18, "back": 0.25 }
## 剛載完場景的第一幀很長，不能一次吃掉整段。
const MAX_STEP := 0.1
const CLIP_BLEND := 0.1
## 近看：鏡頭俯角、畫面高涵蓋幾公尺、看著身高的幾成（看低一點，人才會在名牌上面）。這兩個都跟著體型放大。
const PITCH_DEG := 32.0
const VIEW_HEIGHT := 4.6
const LOOK_AT_RATIO := 0.2

const SKIP_TEXT := "點一下跳過"
const NAME_FONT_SIZE := 44
const LINE_FONT_SIZE := 28
const SKIP_FONT_SIZE := 22
const ICON_SIZE := 96.0
const PLATE_WIDTH := 640.0
const PLATE_PAD := Vector2(28.0, 22.0)
const GAP_SMALL := 8
const GAP := 12
const BOTTOM_MARGIN := 20.0

## 上一次放的是哪一場（換場景、重新開始都還記得）。
static var _last_match := ""

var is_short := false
## 現在輪到第幾個（elites 的索引）；鏡頭往回走時等於人數。
var current := -1
var elites: Array[SlimeCharacter] = []

var _characters: Array[SlimeCharacter] = []
var _back_camera: Camera3D
var _camera: Camera3D
var _times: Dictionary = FULL
var _clock := 0.0
var _skip := false
var _facings: Array[Vector3] = []
## 鏡頭這一段從哪裡出發。
var _from := Transform3D.IDENTITY
var _safe: Control
var _plate: PanelContainer
var _icon: TextureRect
var _name_label: Label
var _line_label: Label


## 這一次執行要不要放。
static func allowed() -> bool:
	return AchievementProgress.path_for_run() == AchievementProgress.SAVE_PATH or FORCE_FLAG in OS.get_cmdline_user_args()


## match_key 認得出是不是同一場。菁英照 characters 的順序出場。
func setup(characters: Array[SlimeCharacter], back_camera: Camera3D, match_key: String) -> void:
	_characters = characters
	_back_camera = back_camera
	for character in characters:
		# 身體藏著的人（圍攻還沒進場的那幾波）不拍。
		if not character.elite_id.is_empty() and character.visual.visible:
			elites.append(character)
	assert(characters.any(func(character: SlimeCharacter) -> bool: return not character.elite_id.is_empty()), "這場沒有菁英，不用放出場")
	is_short = match_key == _last_match
	_last_match = match_key
	_times = SHORT if is_short else FULL


func total_time() -> float:
	return _times["each"] * elites.size() + _times["back"]


func _ready() -> void:
	name = "EliteIntro"
	# 菁英都還沒進場（圍攻）：沒有人可以拍，不放，直接開打。
	if elites.is_empty():
		_finish()
		return
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_plate()
	for elite in elites:
		_facings.append(elite.facing)
		_turn(elite, Vector3.BACK)
	_camera = Camera3D.new()
	_camera.fov = _back_camera.fov
	_camera.near = _back_camera.near
	_camera.far = _back_camera.far
	add_child(_camera)
	_camera.global_transform = _back_camera.global_transform
	_camera.make_current()
	get_tree().paused = true
	_show_elite(0)


func _process(delta: float) -> void:
	if _skip:
		_finish()
		return
	var step := minf(delta, MAX_STEP)
	_clock += step
	# 角色停住了，動作由這裡推。
	for character in _characters:
		_animation(character).advance(step)
	var turn := mini(int(_clock / _times["each"]), elites.size())
	if turn != current:
		_show_elite(turn)
	var going_back := current == elites.size()
	var ratio: float = (_clock - _times["each"] * current) / _times["back" if going_back else "travel"]
	if going_back and ratio >= 1.0:
		_finish()
		return
	var to := _back_camera.global_transform if going_back else _close_up(elites[current])
	_camera.global_transform = _from.interpolate_with(to, smoothstep(0.0, 1.0, ratio))
	_safe.modulate.a = 1.0 - clampf(ratio, 0.0, 1.0) if going_back else 1.0


## 這段的點擊全部收下來，不會傳到搖桿與按鈕。下一幀才真的結束：手指按一下會先送滑鼠再送觸控，兩個都要收。
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed() or key != null and key.pressed and not key.echo:
		_skip = true
	get_viewport().set_input_as_handled()


func _show_elite(index: int) -> void:
	_from = _camera.global_transform
	if current >= 0:
		_animation(elites[current]).play(&"idle", CLIP_BLEND)
	current = index
	if index == elites.size():
		return
	var elite := elites[index]
	var clip := StringName("intro_" + elite.elite_id)
	var animation := _animation(elite)
	# 還沒有自己造型的（一般大劍客頂著）沒有出場動作，就站著。
	if animation.has_animation(clip):
		animation.speed_scale = 1.0
		animation.play(clip, CLIP_BLEND, maxf(animation.get_animation(clip).length / _times["each"], 1.0))
	var entry := EliteData.entry(elite.elite_id)
	_icon.texture = EliteData.icon(elite.elite_id)
	_icon.visible = _icon.texture != null
	_name_label.text = entry["name"]
	_line_label.text = entry["line"]


func _finish() -> void:
	set_process(false)
	set_process_input(false)
	for i in elites.size():
		_turn(elites[i], _facings[i])
	_back_camera.make_current()
	get_tree().paused = false
	finished.emit()
	queue_free()


## 立刻轉到這個方向站好。
func _turn(elite: SlimeCharacter, facing: Vector3) -> void:
	elite.facing = facing
	elite.visual.update_visual(1.0)


func _animation(character: SlimeCharacter) -> AnimationPlayer:
	return character.visual.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _close_up(elite: SlimeCharacter) -> Transform3D:
	var scale := elite.stats.body_scale
	var distance := VIEW_HEIGHT * scale * 0.5 / tan(deg_to_rad(_camera.fov) * 0.5)
	var look := Basis(Vector3.RIGHT, -deg_to_rad(PITCH_DEG))
	return Transform3D(look, elite.global_position + Vector3.UP * Cfg.data.body_height * LOOK_AT_RATIO * scale + look.z * distance)


func _build_plate() -> void:
	_safe = Control.new()
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.add_theme_constant_override(&"separation", GAP)
	_safe.add_child(column)

	_plate = PanelContainer.new()
	_plate.name = "Plate"
	_plate.custom_minimum_size.x = PLATE_WIDTH
	_plate.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.DARK, Kit.BIG_RADIUS, Kit.BIG_DEPTH, Kit.BIG_LIP, Kit.BIG_BORDER, PLATE_PAD))
	column.add_child(_plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", GAP)
	_plate.add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2.ONE * ICON_SIZE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_icon)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", GAP_SMALL)
	row.add_child(words)
	_name_label = _add_label(words, NAME_FONT_SIZE, KitColors.BOSS_NAME)
	_name_label.name = "Name"
	_line_label = _add_label(words, LINE_FONT_SIZE, KitColors.WHITE)
	_line_label.name = "Line"

	var hint := Kit.plate(SKIP_TEXT, KitColors.Tone.DARK, SKIP_FONT_SIZE)
	hint.name = "SkipHint"
	hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(hint)
	SafeArea.changed.connect(_apply_safe_area)
	_apply_safe_area()


func _add_label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	Kit.style_text(label, font_size, color)
	parent.add_child(label)
	return label


func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2(0.0, BOTTOM_MARGIN))
