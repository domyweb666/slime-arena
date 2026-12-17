class_name PlayerController
extends Node
## 玩家輸入：把鍵盤滑鼠與手機雙搖桿都翻成同一組指令（移動向量＋瞄準點），交給角色。
## 戰鬥邏輯只有一套，在 SlimeCharacter / JumpSlash 裡；這裡不做任何判定。
##
## 電腦：WASD 或方向鍵移動；按住滑鼠右鍵瞄準、放開施放；Q 用道具。
## 手機：左搖桿移動；右搖桿拖曳瞄準、放開施放（拉回中心放開 = 取消）；點道具鈕用道具。

const ACTIONS := {
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"move_up": [KEY_W, KEY_UP],
	&"move_down": [KEY_S, KEY_DOWN],
	&"use_item": [KEY_Q],
}
## 右搖桿拉不到這個比例就放開，視為取消。
const AIM_CANCEL_THRESHOLD := 0.22

var _character: SlimeCharacter
var _cfg: GameConfig
var _camera: Camera3D
var _move_stick: TouchStick
var _aim_stick: TouchStick
var _mouse_position := Vector2.ZERO
var _mouse_held := false


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "PlayerController 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	# 比角色早一步執行，這一幀的輸入這一幀就生效。
	process_priority = -10
	_register_actions()


## 由 GameManager 把鏡頭、兩支搖桿、道具鈕交進來。
func setup(camera: Camera3D, move_stick: TouchStick, aim_stick: TouchStick, item_button: ItemButton) -> void:
	_camera = camera
	_move_stick = move_stick
	_aim_stick = aim_stick
	_aim_stick.released.connect(_on_aim_stick_released)
	item_button.tapped.connect(_use_item)


func _process(_delta: float) -> void:
	if _camera == null:
		return
	_update_move()
	_update_aim()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"use_item") and not event.is_echo():
		_use_item()
		return
	if event is InputEventMouseMotion:
		_mouse_position = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_mouse_position = event.position
		if event.pressed:
			_mouse_held = true
		elif _mouse_held:
			_mouse_held = false
			# 放開前用最後的滑鼠位置再對一次落點。
			_character.slash.update_aim(_mouse_ground_point())
			_character.slash.release()


func _use_item() -> void:
	_character.items.use()


func _update_move() -> void:
	var move := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	# 手機搖桿推過死區就全速，搖桿只管方向（手指在螢幕上很難推滿，推多少走多快會覺得黏）。
	if _move_stick.value != Vector2.ZERO:
		move = _move_stick.value.normalized()
	_character.move_input = move


func _update_aim() -> void:
	var slash := _character.slash
	var holding: bool = _mouse_held or _aim_stick.is_pressed
	if not holding:
		return
	# 按著的期間如果被打斷（受擊、自己剛落地），能動之後自動接回瞄準。
	if not slash.is_aiming:
		slash.begin_aim()
	if _aim_stick.is_pressed:
		var stick: Vector2 = _aim_stick.raw_value
		var offset := Vector3(stick.x, 0.0, stick.y) * _cfg.slash_max_range
		slash.update_aim(_character.global_position + offset)
	else:
		slash.update_aim(_mouse_ground_point())


func _on_aim_stick_released(final_value: Vector2) -> void:
	var slash := _character.slash
	if final_value.length() < AIM_CANCEL_THRESHOLD:
		slash.cancel_aim()
		return
	var offset := Vector3(final_value.x, 0.0, final_value.y) * _cfg.slash_max_range
	slash.update_aim(_character.global_position + offset)
	slash.release()


## 滑鼠指到的地面位置（射線打到 y = 0 的平面）。
func _mouse_ground_point() -> Vector3:
	var origin := _camera.project_ray_origin(_mouse_position)
	var direction := _camera.project_ray_normal(_mouse_position)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	if hit == null:
		return _character.global_position
	return hit as Vector3


func _register_actions() -> void:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: Key in ACTIONS[action]:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = keycode
			InputMap.action_add_event(action, key_event)
