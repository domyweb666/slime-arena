class_name CameraRig
extends Node3D
## 固定斜俯視的透視鏡頭（參考荒野亂鬥）：平滑跟著目標、限制在場地範圍內，並負責畫面震動。
## 透視讓跳起來的角色靠近鏡頭變大，跳斬看得出高度。
## 玩家不能旋轉鏡頭。畫面往上 = 世界 -Z，畫面往右 = 世界 +X。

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
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = _cfg.camera_fov_deg
	# 距離算成「看著的那一點，畫面高度剛好涵蓋 camera_size 公尺」。
	var distance := _cfg.camera_size * 0.5 / tan(deg_to_rad(_cfg.camera_fov_deg) * 0.5)
	camera.near = 0.1
	camera.far = distance * 3.0
	camera.position = Vector3(0.0, 0.0, distance)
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
## 透視鏡頭的畫面在地上是梯形：下緣近、窄，上緣遠、寬。所以用畫面上下緣的視線
## 實際打到地面的位置來算前後範圍，左右範圍用最窄的下緣算（角落的人才不會被切掉）。
func _clamp_focus(point: Vector3) -> Vector3:
	var view := get_viewport().get_visible_rect().size
	var aspect := view.x / maxf(view.y, 1.0)
	var pitch := deg_to_rad(_cfg.camera_pitch_deg)
	var half_fov := deg_to_rad(_cfg.camera_fov_deg) * 0.5
	if pitch - half_fov <= 0.0:
		push_error("鏡頭俯角 %.1f 度小於半個視角 %.1f 度，畫面上緣看不到地面" % [_cfg.camera_pitch_deg, _cfg.camera_fov_deg * 0.5])
		return point
	var distance := camera.position.z
	var height := distance * sin(pitch)
	# 鏡頭在看著那一點的 +Z 方向（畫面下方）多遠。
	var behind := distance * cos(pitch)
	# 畫面下緣打到地面的點在看著那一點的 +Z 方向多遠；上緣在 -Z 方向多遠。
	var near_reach := behind - height / tan(pitch + half_fov)
	var far_reach := height / tan(pitch - half_fov) - behind
	# 畫面下緣那一排在地上的半寬。
	var near_depth := height / sin(pitch + half_fov) * cos(half_fov)
	var half_width := near_depth * tan(half_fov) * aspect
	var reach := _cfg.arena_half_size + _cfg.camera_margin
	var limit_x := maxf(reach - half_width, 0.0)
	var z_min := far_reach - reach
	var z_max := reach - near_reach
	var z := (z_min + z_max) * 0.5 if z_min > z_max else clampf(point.z, z_min, z_max)
	return Vector3(clampf(point.x, -limit_x, limit_x), 0.0, z)


func _update_shake(real_delta: float) -> void:
	_trauma = maxf(_trauma - _cfg.shake_decay * real_delta, 0.0)
	_noise_clock += real_delta * SHAKE_NOISE_SPEED
	var strength := _trauma * _trauma * _cfg.shake_max_offset
	camera.h_offset = _noise.get_noise_2d(_noise_clock, 0.0) * strength
	camera.v_offset = _noise.get_noise_2d(0.0, _noise_clock) * strength
	var roll := _trauma * _trauma * deg_to_rad(_cfg.shake_max_roll_deg)
	camera.rotation.z = _noise.get_noise_2d(_noise_clock, _noise_clock) * roll
