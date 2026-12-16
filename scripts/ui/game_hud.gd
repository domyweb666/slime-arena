class_name GameHUD
extends CanvasLayer
## 對戰中的畫面資訊。
## 上方：剩餘時間、11 殺目標、自己的擊殺與血量、所有人的排名。
## 下方：左移動搖桿、右跳斬搖桿（上面顯示 CD）。
## 中間：擊殺／被擊殺提示、復活倒數。對戰結束後換成結算畫面。

signal restart_requested

const JOYSTICK_SCENE := preload("res://scenes/ui/VirtualJoystick.tscn")
const RESULT_SCENE := preload("res://scenes/ui/GameResult.tscn")

## 搖桿離畫面邊緣的距離。
const STICK_MARGIN := Vector2(70.0, 56.0)
const TOP_MARGIN := 18.0
const SIDE_MARGIN := 28.0
const BANNER_TIME := 1.4
const RESULT_DELAY := 1.2
const KILL_COLOR := Color(1.0, 0.86, 0.3)
const DEATH_COLOR := Color(1.0, 0.4, 0.35)
const HP_BAR_SIZE := Vector2(220.0, 16.0)

var move_stick: TouchStick
var aim_stick: TouchStick

var _cfg: GameConfig
var _match: MatchManager
var _respawn: RespawnManager
var _player: SlimeCharacter
var _root: Control
var _overlay: WorldOverlay
var _timer_label: Label
var _kills_label: Label
var _hp_fill: ColorRect
var _rank_labels: Array[Label] = []
var _banner: Label
var _respawn_label: Label
var _result: GameResult
var _banner_tween: Tween


func _ready() -> void:
	_cfg = Cfg.data
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_overlay = WorldOverlay.new()
	_overlay.name = "WorldOverlay"
	_root.add_child(_overlay)

	_build_top_center()
	_build_top_left()
	_build_top_right()
	_build_center()
	_build_sticks()

	_result = RESULT_SCENE.instantiate() as GameResult
	_result.restart_requested.connect(func() -> void: restart_requested.emit())
	_root.add_child(_result)


## 由 GameManager 在所有東西建好之後呼叫。
func setup(
	match_manager: MatchManager,
	respawn_manager: RespawnManager,
	player: SlimeCharacter,
	characters: Array[SlimeCharacter],
	camera: Camera3D,
) -> void:
	_match = match_manager
	_respawn = respawn_manager
	_player = player
	_overlay.setup(camera, characters)
	_match.match_ended.connect(_on_match_ended)
	_match.overtime_started.connect(_on_overtime_started)
	GameEvents.character_died.connect(_on_character_died)


func _process(_delta: float) -> void:
	if _match == null:
		return
	_update_timer()
	_update_player_info()
	_update_ranking()
	_update_cooldown()
	_update_respawn()


func _update_timer() -> void:
	if _match.state == MatchManager.State.OVERTIME:
		_timer_label.text = "加時"
		return
	var seconds := ceili(_match.time_left)
	@warning_ignore("integer_division")
	_timer_label.text = "%d:%02d" % [seconds / 60, seconds % 60]


func _update_player_info() -> void:
	_kills_label.text = "擊殺 %d / %d" % [_player.kills, _cfg.kill_target]
	_hp_fill.size.x = HP_BAR_SIZE.x * _player.health.ratio()


func _update_ranking() -> void:
	var ranking := _match.get_ranking()
	for i in _rank_labels.size():
		var label := _rank_labels[i]
		label.visible = i < ranking.size()
		if not label.visible:
			continue
		var character := ranking[i]
		label.text = "%d. %s　%d" % [i + 1, character.display_name, character.kills]
		label.add_theme_color_override(&"font_color", character.body_color.lerp(Color.WHITE, 0.35))


func _update_cooldown() -> void:
	var slash := _player.slash
	aim_stick.cooldown_seconds = slash.cooldown_left
	aim_stick.cooldown_ratio = slash.cooldown_left / _cfg.slash_cooldown


func _update_respawn() -> void:
	var waiting := _respawn.time_until_respawn(_player)
	_respawn_label.visible = waiting > 0.0 and _match.is_running()
	if _respawn_label.visible:
		_respawn_label.text = "%.1f 秒後復活" % waiting


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if killer == _player:
		_show_banner("擊殺 %s！" % victim.display_name, KILL_COLOR)
	elif victim == _player and killer != null:
		_show_banner("被 %s 擊殺" % killer.display_name, DEATH_COLOR)


func _on_overtime_started() -> void:
	_show_banner("加時賽！先領先的人獲勝", Color.WHITE)


func _on_match_ended(winner: SlimeCharacter) -> void:
	move_stick.release_touch()
	aim_stick.release_touch()
	move_stick.hide()
	aim_stick.hide()
	# 用真實時間等一下再跳結算，讓最後一擊的演出播完。
	await get_tree().create_timer(RESULT_DELAY, true, false, true).timeout
	_result.show_result(winner, _match.get_ranking())


## 畫面中上方跳一行大字：先放大彈一下，停一會再淡出。
func _show_banner(text: String, color: Color) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override(&"font_color", color)
	_banner.pivot_offset = _banner.size * 0.5
	_banner.scale = Vector2.ONE * 1.6
	_banner.modulate.a = 1.0
	_banner.show()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, ^"scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(BANNER_TIME)
	_banner_tween.tween_property(_banner, ^"modulate:a", 0.0, 0.3)
	_banner_tween.tween_callback(_banner.hide)


func _build_top_center() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.position.y = TOP_MARGIN
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", -4)
	_root.add_child(column)
	_timer_label = _make_label(52, Color.WHITE)
	_timer_label.text = "3:00"
	column.add_child(_timer_label)
	var goal := _make_label(20, Color(0.9, 0.92, 1.0))
	goal.text = "先拿 %d 殺獲勝" % _cfg.kill_target
	column.add_child(goal)


func _build_top_left() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	column.position = Vector2(SIDE_MARGIN, TOP_MARGIN)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 6)
	_root.add_child(column)
	_kills_label = _make_label(34, KILL_COLOR)
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_kills_label)

	var hp_back := ColorRect.new()
	hp_back.color = Color(0.05, 0.05, 0.08, 0.85)
	hp_back.custom_minimum_size = HP_BAR_SIZE
	column.add_child(hp_back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = WorldOverlay.PLAYER_BAR_COLOR
	_hp_fill.size = HP_BAR_SIZE
	hp_back.add_child(_hp_fill)


func _build_top_right() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.position = Vector2(-SIDE_MARGIN, TOP_MARGIN)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	_root.add_child(column)
	for i in _cfg.ai_count + 1:
		var label := _make_label(24, Color.WHITE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		column.add_child(label)
		_rank_labels.append(label)


func _build_center() -> void:
	_banner = _make_label(56, Color.WHITE)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.position.y = 130.0
	_banner.hide()
	_root.add_child(_banner)

	_respawn_label = _make_label(32, Color.WHITE)
	_respawn_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_respawn_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_respawn_label.hide()
	_root.add_child(_respawn_label)


func _build_sticks() -> void:
	move_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	move_stick.name = "MoveStick"
	_root.add_child(move_stick)
	var stick_size := move_stick.custom_minimum_size
	move_stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	move_stick.offset_left = STICK_MARGIN.x
	move_stick.offset_right = STICK_MARGIN.x + stick_size.x
	move_stick.offset_top = -STICK_MARGIN.y - stick_size.y
	move_stick.offset_bottom = -STICK_MARGIN.y

	aim_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	aim_stick.name = "AimStick"
	aim_stick.accent = Color(1.0, 0.8, 0.3)
	aim_stick.caption = "跳斬"
	_root.add_child(aim_stick)
	aim_stick.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	aim_stick.offset_left = -STICK_MARGIN.x - stick_size.x
	aim_stick.offset_right = -STICK_MARGIN.x
	aim_stick.offset_top = -STICK_MARGIN.y - stick_size.y
	aim_stick.offset_bottom = -STICK_MARGIN.y


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 8)
	label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.08))
	return label
