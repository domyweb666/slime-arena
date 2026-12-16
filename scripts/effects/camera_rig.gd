class_name CameraRig
extends Node3D
## 固定俯視的正交鏡頭：平滑跟著目標、限制在場地範圍內，並負責畫面震動。
## 玩家不能旋轉鏡頭。畫面往上 = 世界 -Z，畫面往右 = 世界 +X。

const CAMERA_DISTANCE := 40.0
const SHAKE_NOISE_SPEED := 38.0

var camera: Camera3D
var target: Node3D

var _cfg: GameConfig
var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _noise_clock := 0.0


func _ready() -> void:
	_cfg = Cfg.data
	rotation_degrees.x = -_cfg.camera_pitch_deg
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = _cfg.camera_size
	camera.near = 0.1
	camera.far = CAMERA_DISTANCE * 3.0
	camera.position = Vector3(0.0, 0.0, CAMERA_DISTANCE)
	add_child(camera)
	camera.make_current()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	_noise.seed = randi()


func _process(delta: float) -> void:
	# 鏡頭用真實時間，慢動作時一樣順。
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if target != null:
		var focus := _clamp_focus(target.global_position)
		position = position.lerp(focus, 1.0 - exp(-_cfg.camera_follow_speed * real_delta))
	_update_shake(real_delta)


## 加一點震動。amount 0～1，會累加但不超過 1。
func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## 直接把鏡頭擺到目標位置（開場用）。
func snap_to_target() -> void:
	if target != null:
		position = _clamp_focus(target.global_position)


## 鏡頭中心能移動的範圍：畫面邊緣最多超出場地 camera_margin 公尺。
func _clamp_focus(point: Vector3) -> Vector3:
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var half_width := camera.size * aspect * 0.5
	var half_depth := camera.size * 0.5 / sin(deg_to_rad(_cfg.camera_pitch_deg))
	var reach := _cfg.arena_half_size + _cfg.camera_margin
	var limit_x := maxf(reach - half_width, 0.0)
	var limit_z := maxf(reach - half_depth, 0.0)
	return Vector3(clampf(point.x, -limit_x, limit_x), 0.0, clampf(point.z, -limit_z, limit_z))


func _update_shake(real_delta: float) -> void:
	_trauma = maxf(_trauma - _cfg.shake_decay * real_delta, 0.0)
	_noise_clock += real_delta * SHAKE_NOISE_SPEED
	var strength := _trauma * _trauma * _cfg.shake_max_offset
	camera.h_offset = _noise.get_noise_2d(_noise_clock, 0.0) * strength
	camera.v_offset = _noise.get_noise_2d(0.0, _noise_clock) * strength
