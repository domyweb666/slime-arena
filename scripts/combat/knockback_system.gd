class_name Knockback
extends Node
## 擊飛：沿著指定方向滑出去（先快後慢），同時彈起一個拋物線高度。
## 距離、時間、高度都在 GameConfig 的「擊飛與眩暈」。

var _character: SlimeCharacter
var _cfg: GameConfig
var _direction := Vector3.ZERO
var _time := 0.0
var _start_height := 0.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Knockback 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


## start_height：被打當下如果人在空中，從那個高度開始掉。
func start(direction: Vector3, start_height: float) -> void:
	_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_time = 0.0
	_start_height = start_height


func progress() -> float:
	return clampf(_time / _cfg.knockback_time, 0.0, 1.0)


## 每幀呼叫。回傳 true 代表擊飛結束。
func update(delta: float) -> bool:
	_time += delta
	var ratio := progress()
	# 位移曲線是 1-(1-u)²，所以速度是它的微分：一開始最快，線性降到 0。
	var speed := _cfg.knockback_distance * 2.0 * (1.0 - ratio) / _cfg.knockback_time
	_character.velocity = _direction * speed
	_character.move_and_slide()
	_character.keep_in_arena()
	var arc := 4.0 * ratio * (1.0 - ratio)
	_character.visual_height = _cfg.knockback_height * arc + _start_height * (1.0 - ratio)
	return ratio >= 1.0
