class_name CareerHud
extends Control
## 試玩版對戰中左上角：第幾關、這場拿到幾個頭盔。打倒人時頭盔從他身上飛過來，到了數字才跳一下。

const ICON_SIDE := 42.0
const FONT_SIZE := 34
const STAGE_FONT_SIZE := 24
const PAD := 14.0
const FLY_SIDE := 64.0
const FLY_TIME := 0.45
const POP_SCALE := 1.35
const POP_TIME := 0.3
## 從倒下的人頭上多高（公尺）飛出來。
const HEAD_HEIGHT := 1.6

var count_label: Label
var stage_label: Label

var _game: GameManager
var _chip: PanelContainer
var _icon: TextureRect
var _shown := 0


func _init(game: GameManager) -> void:
	_game = game
	name = "CareerHudLayer"
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_chip = PanelContainer.new()
	_chip.name = "CareerHud"
	_chip.mouse_filter = MOUSE_FILTER_IGNORE
	var style := UiStyle.slab()
	style.content_margin_left = PAD
	style.content_margin_right = PAD
	_chip.add_theme_stylebox_override(&"panel", style)
	add_child(_chip)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	_chip.add_child(row)
	stage_label = LeagueStyle.label("第 %d 關／共 %d 關" % [_game.career_match.stage + 1, CareerData.STAGES.size()], STAGE_FONT_SIZE, UiStyle.text())
	row.add_child(stage_label)
	var gap := Control.new()
	gap.custom_minimum_size.x = LeagueStyle.GAP_SMALL
	row.add_child(gap)
	_icon = LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * ICON_SIDE)
	row.add_child(_icon)
	count_label = LeagueStyle.label("0", FONT_SIZE, UiStyle.text())
	row.add_child(count_label)
	SafeArea.changed.connect(_place)
	_place()
	_game.career_match.loot_gained.connect(_on_loot_gained)


func _place() -> void:
	_chip.position = Vector2(SafeArea.margin_left(GameHUD.SIDE_MARGIN), SafeArea.margin_top(GameHUD.TOP_MARGIN))


## 菁英一次給好幾個，就一個接一個飛。贏了的獎勵沒有人可以飛，直接加上去。
func _on_loot_gained(gained: int, from: SlimeCharacter) -> void:
	if from == null:
		_land(gained)
		return
	var camera := _game.camera_rig.camera
	var head := from.global_position + Vector3.UP * HEAD_HEIGHT
	var start := size * 0.5 if camera.is_position_behind(head) else camera.unproject_position(head)
	for i in gained:
		var flying := LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * FLY_SIDE)
		add_child(flying)
		flying.size = Vector2.ONE * FLY_SIDE
		flying.pivot_offset = flying.size * 0.5
		flying.position = start - flying.size * 0.5
		flying.scale = Vector2.ZERO
		# 決勝特寫會放慢時間，飛的速度不跟著慢。
		var tween := flying.create_tween().set_ignore_time_scale(true)
		tween.tween_interval(i * 0.12)
		tween.tween_property(flying, ^"scale", Vector2.ONE * 1.2, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(flying, ^"position", _icon.get_global_rect().get_center() - flying.size * 0.5, FLY_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(flying, ^"scale", Vector2.ONE * 0.65, FLY_TIME)
		tween.tween_callback(_land.bind(1))
		tween.tween_callback(flying.queue_free)


func _land(gained: int) -> void:
	_shown += gained
	count_label.text = str(_shown)
	Sfx.play(&"pickup", -3.0)
	for part: Control in [_icon, count_label]:
		part.pivot_offset = part.size * 0.5
		part.scale = Vector2.ONE * POP_SCALE
		var tween := part.create_tween().set_ignore_time_scale(true)
		tween.tween_property(part, ^"scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
