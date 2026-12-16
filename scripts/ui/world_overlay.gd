class_name WorldOverlay
extends Control
## 跟著 3D 角色走的 2D 資訊：頭頂血條、名字、跳出來的傷害數字。
## 用鏡頭把世界座標投影到畫面上再畫，字才清楚。

const BAR_SIZE := Vector2(70.0, 10.0)
const BAR_BORDER := 2.0
## 血條在頭頂上方幾公尺。
const BAR_LIFT := 0.6
const NAME_FONT_SIZE := 18
const DAMAGE_FONT_SIZE := 40
const DAMAGE_LIFETIME := 0.8
const DAMAGE_RISE := 70.0
const PLAYER_BAR_COLOR := Color(0.35, 0.95, 0.45)
const ENEMY_BAR_COLOR := Color(1.0, 0.35, 0.3)
const DAMAGE_COLOR := Color(1.0, 0.92, 0.3)

var _camera: Camera3D
var _characters: Array[SlimeCharacter] = []
var _cfg: GameConfig
## 每筆：{ "position": Vector3, "text": String, "age": float }
var _damage_texts: Array[Dictionary] = []


func setup(camera: Camera3D, characters: Array[SlimeCharacter]) -> void:
	_camera = camera
	_characters = characters


func _ready() -> void:
	_cfg = Cfg.data
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameEvents.character_hit.connect(_on_character_hit)


func _process(delta: float) -> void:
	var remaining: Array[Dictionary] = []
	for entry in _damage_texts:
		entry["age"] += delta
		if entry["age"] < DAMAGE_LIFETIME:
			remaining.append(entry)
	_damage_texts = remaining
	queue_redraw()


func _draw() -> void:
	if _camera == null:
		return
	var font := get_theme_default_font()
	for character in _characters:
		if character.is_alive():
			_draw_health_bar(font, character)
	for entry in _damage_texts:
		_draw_damage_text(font, entry)


func _draw_health_bar(font: Font, character: SlimeCharacter) -> void:
	var head := character.global_position
	head.y = character.visual_height + _cfg.body_radius * 2.0 + BAR_LIFT
	var anchor := _camera.unproject_position(head)
	var top_left := anchor - Vector2(BAR_SIZE.x * 0.5, BAR_SIZE.y)
	var border := Vector2.ONE * BAR_BORDER
	draw_rect(Rect2(top_left - border, BAR_SIZE + border * 2.0), Color(0.05, 0.05, 0.08, 0.9))
	var fill_color := PLAYER_BAR_COLOR if character.is_local_player else ENEMY_BAR_COLOR
	var fill_size := Vector2(BAR_SIZE.x * character.health.ratio(), BAR_SIZE.y)
	draw_rect(Rect2(top_left, fill_size), fill_color)
	_draw_outlined_text(
		font, top_left + Vector2(BAR_SIZE.x * 0.5, -6.0), character.display_name,
		NAME_FONT_SIZE, Color.WHITE
	)


func _draw_damage_text(font: Font, entry: Dictionary) -> void:
	var ratio: float = entry["age"] / DAMAGE_LIFETIME
	var anchor := _camera.unproject_position(entry["position"])
	# 先彈大再縮回，同時往上飄、最後淡出。
	var pop := 1.0 + 0.6 * maxf(1.0 - ratio * 5.0, 0.0)
	var font_size := int(DAMAGE_FONT_SIZE * pop)
	var color := Color(DAMAGE_COLOR, clampf((1.0 - ratio) * 2.5, 0.0, 1.0))
	var rise := DAMAGE_RISE * (1.0 - pow(1.0 - ratio, 2.0))
	_draw_outlined_text(font, anchor - Vector2(0.0, rise), entry["text"], font_size, color)


## 以 center_bottom 為底部中心畫一行有黑邊的字。
func _draw_outlined_text(
	font: Font, center_bottom: Vector2, text: String, font_size: int, color: Color
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center_bottom - Vector2(text_size.x * 0.5, 0.0)
	var outline := Color(0.0, 0.0, 0.0, color.a)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 6, outline)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _on_character_hit(
	victim: SlimeCharacter, _attacker: SlimeCharacter, damage: int, _lethal: bool
) -> void:
	var head := victim.global_position
	head.y = victim.visual_height + _cfg.body_radius * 2.0
	_damage_texts.append({"position": head, "text": "-%d" % damage, "age": 0.0})
