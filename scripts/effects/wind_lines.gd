class_name WindLines
extends Node3D
## 場地事件「強風」的風線：一堆細長的奶油白線貼著地面上方、順著風向飛過全場（場外也有一點，畫面邊緣看得到），
## 開始時淡入、結束時淡出再自己消失。
## 卡通畫風：外觀是 shaders/wind_streak.gdshader（兩頭淡掉的細線）。
## 平塗畫風（手繪特效風）：每條是一張手繪的風線序列圖（assets/flat/vfx/wind-streak-a／b／c，三種輪流用，
## 每張三格循環、每格重畫）；沒有淡入淡出，開始時一條一條冒出來、結束時一條一條收掉。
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
## 下面的條數是半徑這麼大（公尺）的場地用的，場地越大照比例多放。
const BASE_RADIUS := 8.0
const STREAK_COLOR := Color(FlatPalette.CREAM, 0.85)
## 平塗：手繪風線三種、幾條（一條比卡通的粗，少放一點）、多長（公尺；寬是長的四分之一，圖裡的線只佔中間一小條）。
const FLAT_STREAKS: Array[String] = ["wind-streak-a", "wind-streak-b", "wind-streak-c"]
const FLAT_COUNT := 30
const FLAT_LENGTH_MIN := 1.8
const FLAT_LENGTH_MAX := 3.4

var _direction := Vector3.RIGHT
var _reach := 11.0
var _count_scale := 1.0
var _material: ShaderMaterial
var _streaks: Array[Node3D] = []
var _fade := 0.0
var _speeds: Array[float] = []
var _fade_tween: Tween


## 加進場景前呼叫：風往哪吹（水平、會正規化）、場地半徑。
func setup(direction: Vector3, arena_radius: float) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	assert(flat.length() > 0.001, "風向不能是零向量")
	_direction = flat.normalized()
	_reach = arena_radius + WRAP_MARGIN
	_count_scale = maxf(arena_radius / BASE_RADIUS, 1.0)


func _ready() -> void:
	# PlaneMesh／手繪圖的長邊都沿著自己的 X；繞直立軸轉到風向。
	var flat_yaw := atan2(-_direction.z, _direction.x)
	if Art.is_flat():
		for i in roundi(FLAT_COUNT * _count_scale):
			var sprite := SpriteVfx.make(
				FLAT_STREAKS[i % FLAT_STREAKS.size()], randf_range(FLAT_LENGTH_MIN, FLAT_LENGTH_MAX), SpriteVfx.Facing.GROUND
			)
			if sprite == null:
				# 圖讀不到（SpriteVfx 已經大聲報錯）：這條不畫。
				continue
			sprite.loops = true
			sprite.start_at(i)
			var holder := Node3D.new()
			holder.name = "WindStreak"
			holder.rotation.y = flat_yaw
			holder.position = Vector3(randf_range(-_reach, _reach), randf_range(HEIGHT_MIN, HEIGHT_MAX), randf_range(-_reach, _reach))
			holder.visible = false
			holder.add_child(sprite)
			add_child(holder)
			_streaks.append(holder)
			_speeds.append(randf_range(SPEED_MIN, SPEED_MAX))
		_fade_tween = create_tween()
		_fade_tween.tween_method(_set_fade, 0.0, 1.0, FADE_TIME)
		return
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"streak_color", STREAK_COLOR)
	_material.set_shader_parameter(&"fade", 0.0)
	# PlaneMesh 的長邊沿著自己的 X；繞直立軸轉到風向。
	var yaw := atan2(-_direction.z, _direction.x)
	for i in roundi(COUNT * _count_scale):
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
	_fade_tween.tween_method(_set_fade, _fade, 0.0, FADE_TIME)
	_fade_tween.tween_callback(queue_free)


func _set_fade(value: float) -> void:
	_fade = value
	if _material == null:
		# 平塗：不淡，照比例一條一條出現／收掉。
		var shown := roundi(_streaks.size() * value)
		for i in _streaks.size():
			_streaks[i].visible = i < shown
		return
	_material.set_shader_parameter(&"fade", value)
