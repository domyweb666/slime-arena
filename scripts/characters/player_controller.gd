class_name PlayerController
extends Node
## 玩家輸入：把鍵盤滑鼠與手機雙搖桿都翻成同一組指令（移動向量＋瞄準點），交給角色。
## 戰鬥邏輯只有一套，在 SlimeCharacter / JumpSlash 裡；這裡不做任何判定。
##
## 電腦：WASD 或方向鍵移動；按住滑鼠右鍵瞄準、放開施放；按住滑鼠左鍵或 J 普攻；Q 用道具。
## 手機：左搖桿移動；右搖桿拖曳瞄準、放開施放（拉出去再拉回中心放開 = 取消）；按住普攻鈕揮劍；點道具鈕用道具。
##       右搖桿點一下不拉 = 直接跳向射程內最近的敵人，附近沒人就往面前跳一小段（2026-12-22 多米：出招很彆扭）。

const ACTIONS := {
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"move_up": [KEY_W, KEY_UP],
	&"move_down": [KEY_S, KEY_DOWN],
	&"use_item": [KEY_Q],
	&"attack": [KEY_J],
}
## 右搖桿拉不到這個比例就放開，視為取消。
const AIM_CANCEL_THRESHOLD := 0.16
## 點一下、附近沒有敵人時，往面前跳射程的幾成。
const TAP_FORWARD_RATIO := 0.4

var _character: SlimeCharacter
var _cfg: GameConfig
var _camera: Camera3D
var _move_stick: TouchStick
var _aim_stick: TouchStick
var _attack_button: AttackButton
var _zone: SafeZone
var _stealth: StealthSystem
var _stage_events: StageEvents
var _mouse_position := Vector2.ZERO
var _mouse_held := false
## 滑鼠左鍵按著；_attack_clicked 是點得比一幀還快的那一下。
var _attack_held := false
var _attack_clicked := false


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "PlayerController 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	# 比角色早一步執行，這一幀的輸入這一幀就生效。
	process_priority = -10
	_register_actions()


## 由 GameManager 把鏡頭、兩支搖桿、道具鈕、普攻鈕交進來。
func setup(
	camera: Camera3D, move_stick: TouchStick, aim_stick: TouchStick, item_button: ItemButton, attack_button: AttackButton,
) -> void:
	_camera = camera
	_move_stick = move_stick
	_aim_stick = aim_stick
	_attack_button = attack_button
	_aim_stick.released.connect(_on_aim_stick_released)
	item_button.tapped.connect(_use_item)


## 點一下自動挑落點要知道的事：安全區、看不看得到對方、地上有沒有坑。
func setup_tap(safe_zone: SafeZone, stealth: StealthSystem, stage_events: StageEvents) -> void:
	_zone = safe_zone
	_stealth = stealth
	_character.melee.can_see = func(other: SlimeCharacter) -> bool: return _stealth.can_see(_character, other)
	_stage_events = stage_events


func _process(_delta: float) -> void:
	if _camera == null:
		return
	_update_move()
	_update_aim()
	_update_attack()


func _notification(what: int) -> void:
	# 暫停時收不到放開：先當作放開了，恢復後才不會一直揮。
	if what == NOTIFICATION_PAUSED:
		_attack_held = false
		_attack_clicked = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"use_item") and not event.is_echo():
		_use_item()
		return
	if event is InputEventMouseMotion:
		_mouse_position = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# 手機的手指會模擬成滑鼠左鍵：那不是普攻。
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_attack_held = event.pressed
			_attack_clicked = _attack_clicked or event.pressed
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


## 按住就每幀要求出手，節奏由 MeleeAttack 管。
func _update_attack() -> void:
	var wanted := _attack_button.take_press() or _attack_held or _attack_clicked or Input.is_action_pressed(&"attack")
	_attack_clicked = false
	if wanted:
		_character.melee.request_attack()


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
		var offset := Vector3(stick.x, 0.0, stick.y) * _character.stats.slash_range
		slash.update_aim(_character.global_position + offset)
	else:
		slash.update_aim(_mouse_ground_point())


func _on_aim_stick_released(final_value: Vector2) -> void:
	var slash := _character.slash
	if final_value.length() >= AIM_CANCEL_THRESHOLD:
		slash.release_toward(Vector3(final_value.x, 0.0, final_value.y) * _character.stats.slash_range)
	elif _aim_stick.peak < AIM_CANCEL_THRESHOLD:
		slash.release_toward(_tap_offset())
	else:
		slash.cancel_aim()


## 點一下要跳去哪（相對於自己的位移）：射程內看得到、落點安全的最近敵人；沒有就往面前跳一小段，面前不安全就原地跳。
func _tap_offset() -> Vector3:
	var best := Vector3.ZERO
	var best_distance := _character.stats.slash_range
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.is_alive() or other.is_invulnerable():
			continue
		var distance := _character.flat_distance_to(other.global_position)
		if distance > best_distance or not _stealth.can_see(_character, other) or not _is_safe_landing(other.global_position):
			continue
		best_distance = distance
		best = other.global_position - _character.global_position
	if best != Vector3.ZERO:
		return best
	var forward := _character.facing * _character.stats.slash_range * TAP_FORWARD_RATIO
	return forward if _is_safe_landing(_character.global_position + forward) else Vector3.ZERO


func _is_safe_landing(point: Vector3) -> bool:
	return _zone.is_inside(point) and _stage_events.open_pit_at(point) == null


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
