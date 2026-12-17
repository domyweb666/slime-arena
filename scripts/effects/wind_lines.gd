class_name WindLines
extends Node3D
## 場地事件「強風」的風線：一堆細長的奶油白線貼著地面上方、順著風向飛過全場（場外也有一點，畫面邊緣看得到），
## 開始時淡入、結束時淡出再自己消失。外觀是 shaders/wind_streak.gdshader（兩種畫風同一套）。
## 方向箭頭在 HUD（StageEventHud）。

const SHADER := preload("res://shaders/wind_streak.gdshader")
## 幾條線、飛多快（公尺／秒）、多長多寬（公尺）、離地多高。
const COUNT := 48
const SPEED_MIN := 13.0
const SPEED_MAX := 20.0
const LENGTH_MIN := 1.4
const LENGTH_MAX := 3.2
const WIDTH_MIN := 0.07
const WIDTH_MAX := 0.12
const HEIGHT_MIN := 0.2
const HEIGHT_MAX := 2.6
## 線飛出場地這麼遠（公尺）就從另一頭再進來。
const WRAP_MARGIN := 3.0
const FADE_TIME := 0.4
const STREAK_COLOR := Color(FlatPalette.CREAM, 0.85)

var _direction := Vector3.RIGHT
var _reach := 11.0
var _material: ShaderMaterial
var _streaks: Array[MeshInstance3D] = []
var _speeds: Array[float] = []
var _fade_tween: Tween


## 加進場景前呼叫：風往哪吹（水平、會正規化）、場地半邊長。
func setup(direction: Vector3, arena_half_size: float) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	assert(flat.length() > 0.001, "風向不能是零向量")
	_direction = flat.normalized()
	_reach = arena_half_size + WRAP_MARGIN


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"streak_color", STREAK_COLOR)
	_material.set_shader_parameter(&"fade", 0.0)
	# PlaneMesh 的長邊沿著自己的 X；繞直立軸轉到風向。
	var yaw := atan2(-_direction.z, _direction.x)
	for i in COUNT:
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(randf_range(LENGTH_MIN, LENGTH_MAX), randf_range(WIDTH_MIN, WIDTH_MAX))
		var streak := MeshInstance3D.new()
		streak.name = "WindStreak"
		streak.mesh = mesh
		streak.material_override = _material
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streak.rotation.y = yaw
		streak.position = Vector3(randf_range(-_reach, _reach), randf_range(HEIGHT_MIN, HEIGHT_MAX), randf_range(-_reach, _reach))
		add_child(streak)
		_streaks.append(streak)
		_speeds.append(randf_range(SPEED_MIN, SPEED_MAX))
	_fade_tween = create_tween()
	_fade_tween.tween_method(_set_fade, 0.0, 1.0, FADE_TIME)


func _process(delta: float) -> void:
	var side := Vector3(-_direction.z, 0.0, _direction.x)
	for i in _streaks.size():
		var streak := _streaks[i]
		streak.position += _direction * _speeds[i] * delta
		var along := streak.position.dot(_direction)
		if along > _reach:
			# 從上風處再進來，側向位置與高度重抽，才不會一直是同一排。
			streak.position = _direction * -_reach + side * randf_range(-_reach, _reach)
			streak.position.y = randf_range(HEIGHT_MIN, HEIGHT_MAX)


func direction() -> Vector3:
	return _direction


## 淡出後自己消失。
func fade_out() -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_method(_set_fade, _material.get_shader_parameter(&"fade"), 0.0, FADE_TIME)
	_fade_tween.tween_callback(queue_free)


func _set_fade(value: float) -> void:
	_material.set_shader_parameter(&"fade", value)
