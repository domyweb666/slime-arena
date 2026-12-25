class_name CameraRig
extends Node3D
## 斜俯視的透視鏡頭（參考荒野亂鬥）：角度固定，跟著目標走，並負責畫面震動。
## 目標一直在畫面中央，往上下左右跳滿射程的落點都在畫面裡；快到牆邊時鏡頭停在上限（_follow_limit），所以靠牆時不會露出大片場外。
## 角色在畫面上多大只看 GameConfig.camera_size，跟場地大小無關。往前跑時往前方多偏一點（camera_lead_*），一樣不超過上限。
## 目標倒地、等復活時鏡頭停在原地，復活後才滑過去。
## 透視讓跳起來的角色靠近鏡頭變大，跳斬看得出高度。
## 玩家不能旋轉鏡頭。畫面往上 = 世界 -Z，畫面往右 = 世界 +X。

const SHAKE_NOISE_SPEED := 38.0
## camera_follow_max_speed 是半徑這麼大（公尺）的場地用的。
const BASE_RADIUS := 8.0

var camera: Camera3D
var target: Node3D

var _cfg: GameConfig
var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _noise_clock := 0.0
## 鏡頭離看著的那一點多遠（不含拉近）。
var _base_distance := 0.0
## 鏡頭看著的那一點比目標往下（+Z）多少：這樣目標往上、往下看得到的地面一樣遠。
var _rest_z := 0.0
## 前方多留的視野現在偏多少（世界座標）。
var _lead := Vector3.ZERO
## 平滑跟隨走到哪（不含決勝特寫的推近，特寫從這裡出發、結束也回到這裡）。
var _follow := Vector3.ZERO
## 擊殺拉近：還剩幾秒、總長、往哪偏（世界座標，已經算好上限）。
var _punch_left := 0.0
var _punch_time := 0.0
var _punch_shift := Vector3.ZERO
var _zoom := 1.0
## 決勝一擊特寫：推近到哪一點、推了幾成（0 = 沒推、1 = 推到底）、推到底是幾倍。
var _finale_point := Vector3.ZERO
var _finale_weight := 0.0
var _finale_zoom := 1.0
## 結算舞台：開著就不跟目標了，從出發時的位置與距離推到舞台的。
var _stage_on := false
var _stage_clock := 0.0
var _stage_time := 0.0
var _stage_from := Vector4.ZERO
var _stage_to := Vector4.ZERO
## 跳斬樣張：畫面往下頓多少公尺（很快彈回來）。平常是 0。
var _kick := 0.0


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
	_base_distance = distance
	_rest_z = _centered_z()
	add_child(camera)
	camera.make_current()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 1.0
	_noise.seed = randi()


func _process(delta: float) -> void:
	# 鏡頭用真實時間，慢動作時一樣順。
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if _stage_on:
		_stage_clock += real_delta
		_place_on_stage()
		_update_shake(real_delta)
		return
	if target != null:
		if not _target_is_down():
			_update_lead(real_delta)
			var step := (_focus_for(target.global_position) - _follow) * (1.0 - exp(-_cfg.camera_follow_speed * real_delta))
			_follow += step.limit_length(max_follow_speed() * real_delta)
		# 決勝特寫：從現在跟到的地方往擊殺點推過去（weight 0 = 沒有特寫）。
		position = _follow.lerp(_finale_point, _finale_weight)
	_update_shake(real_delta)
	_update_punch(real_delta)


## 擊殺拉近：鏡頭拉近 kill_zoom 倍，畫面中心往 at 偏一點，kill_zoom_time 秒內退回（先快後慢）。
func punch_at(at: Vector3) -> void:
	if _cfg.kill_zoom <= 1.0 or _cfg.kill_zoom_time <= 0.0:
		return
	var shift := at - position
	shift.y = 0.0
	_punch_shift = (shift * _cfg.kill_zoom_shift).limit_length(_cfg.kill_zoom_shift_max)
	_punch_time = _cfg.kill_zoom_time
	_punch_left = _punch_time
	_update_punch(0.0)


## 決勝一擊特寫：鏡頭往 at 推近，weight 0～1 是推了幾成（呼叫的人自己做緩動），推到底是 zoom 倍。
## weight 給 0 就回到平常的跟隨。
func set_finale_focus(at: Vector3, weight: float, zoom: float) -> void:
	assert(zoom >= 1.0, "決勝特寫的拉近倍數不能小於 1：%.2f" % zoom)
	_finale_point = Vector3(at.x, 0.0, at.z)
	_finale_weight = clampf(weight, 0.0, 1.0)
	_finale_zoom = zoom
	_update_punch(0.0)


## 結算舞台：time 秒內從現在的位置（決勝特寫推近到一半也算）順順推到「畫面高剛好涵蓋 view_height 公尺，
## 世界上的 point 落在畫布的 screen」。之後就停在那裡，不再跟著目標。
func enter_stage(point: Vector3, view_height: float, screen: Vector2, time: float) -> void:
	var half := tan(deg_to_rad(_cfg.camera_fov_deg) * 0.5)
	var distance := view_height * 0.5 / half
	var canvas := get_viewport().get_visible_rect().size
	var aside := (screen - canvas * 0.5) / (canvas.y * 0.5) * half * distance
	var rig := point - basis * Vector3(aside.x, -aside.y, 0.0)
	var now := position + basis * Vector3(camera.position.x, camera.position.y, 0.0)
	_stage_from = Vector4(now.x, now.y, now.z, camera.position.z)
	_stage_to = Vector4(rig.x, rig.y, rig.z, distance)
	_stage_on = true
	_stage_clock = 0.0
	_stage_time = time
	_place_on_stage()


## 結算舞台：不用等，直接到定位。
func finish_stage_move() -> void:
	_stage_clock = _stage_time


func _place_on_stage() -> void:
	var ratio := clampf(_stage_clock / _stage_time, 0.0, 1.0) if _stage_time > 0.0 else 1.0
	var at := _stage_from.lerp(_stage_to, smoothstep(0.0, 1.0, ratio))
	position = Vector3(at.x, at.y, at.z)
	camera.position = Vector3(0.0, 0.0, at.w)


## 現在拉近了幾倍（1 = 沒拉近）。
func zoom_factor() -> float:
	return _zoom


## 加一點震動。amount 0～1，會累加但不超過 1。
func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## 跳斬樣張：畫面往下頓一下（公尺），很快彈回來。同時好幾下取最大的，不累加。
func kick(amount: float) -> void:
	_kick = maxf(_kick, amount)


## 直接把鏡頭擺到目標位置（開場用）。
func snap_to_target() -> void:
	if target != null:
		_lead = Vector3.ZERO
		_follow = _focus_for(target.global_position)
		position = _follow


## 鏡頭每秒最多移幾公尺：場地越大越快。
func max_follow_speed() -> float:
	return _cfg.camera_follow_max_speed * maxf(ArenaBounds.radius / BASE_RADIUS, 1.0)


## 目標倒地、還沒復活。
func _target_is_down() -> bool:
	var character := target as SlimeCharacter
	return character != null and not character.is_alive()


## 往前跑就慢慢往前方偏；停下來慢慢收回。跳斬、被打飛、暈眩時維持原本偏的，畫面才不會跟著甩。
func _update_lead(real_delta: float) -> void:
	var character := target as SlimeCharacter
	if character == null or character.state != SlimeCharacter.State.FREE:
		return
	var heading := (character.velocity / maxf(character.current_move_speed(), 0.001)).limit_length(1.0)
	var wanted := Vector3(heading.x * _cfg.camera_lead_side, 0.0, heading.z * _cfg.camera_lead_depth)
	_lead = _lead.lerp(wanted, 1.0 - exp(-_cfg.camera_lead_speed * real_delta))


## 目標站在 point 時，鏡頭該看著哪一點（含往前方偏的那一點）。
func _focus_for(point: Vector3) -> Vector3:
	var limit := _follow_limit()
	return Vector3(
		clampf(point.x + _lead.x, limit.position.x, limit.end.x),
		0.0,
		clampf(point.z + _rest_z + _lead.z, limit.position.y, limit.end.y),
	)


## 鏡頭看著的那一點可以走的範圍（XZ）：目標貼在牆邊時，離畫面中心不超過 camera_wall_* 那幾個數。
func _follow_limit() -> Rect2:
	var wall := ArenaBounds.reach(_cfg.body_radius)
	var view := get_viewport().get_visible_rect().size
	var half_width := _cfg.camera_size * 0.5 * view.x / view.y
	var side := maxf(wall - half_width * _cfg.camera_wall_side_ratio, 0.0)
	var top := minf(_cfg.camera_wall_up - wall, _rest_z)
	var bottom := maxf(wall - _cfg.camera_wall_down, _rest_z)
	return Rect2(-side, top, side * 2.0, bottom - top)


## 透視鏡頭的畫面在地上是梯形，上緣看得比較遠：看著的點要往下（+Z）挪這麼多，場地上下兩邊才會離畫面邊緣一樣遠。
func _centered_z() -> float:
	var pitch := deg_to_rad(_cfg.camera_pitch_deg)
	var half_fov := deg_to_rad(_cfg.camera_fov_deg) * 0.5
	if pitch - half_fov <= 0.0:
		push_error("鏡頭俯角 %.1f 度小於半個視角 %.1f 度，畫面上緣看不到地面" % [_cfg.camera_pitch_deg, _cfg.camera_fov_deg * 0.5])
		return 0.0
	var height := _base_distance * sin(pitch)
	# 鏡頭在看著那一點的 +Z 方向（畫面下方）多遠。
	var behind := _base_distance * cos(pitch)
	# 畫面下緣打到地面的點在看著那一點的 +Z 方向多遠；上緣在 -Z 方向多遠。
	var near_reach := behind - height / tan(pitch + half_fov)
	var far_reach := height / tan(pitch - half_fov) - behind
	return (far_reach - near_reach) * 0.5


func _update_punch(real_delta: float) -> void:
	_punch_left = maxf(_punch_left - real_delta, 0.0)
	var k := 0.0
	if _punch_time > 0.0:
		var remaining := _punch_left / _punch_time
		k = remaining * remaining
	_zoom = maxf(lerpf(1.0, _cfg.kill_zoom, k), lerpf(1.0, _finale_zoom, _finale_weight))
	# 偏移是世界方向，要換到鏡頭架自己的座標（鏡頭架有俯角）。
	var local_shift := basis.inverse() * (_punch_shift * k)
	camera.position = Vector3(0.0, 0.0, _base_distance / _zoom) + local_shift


func _update_shake(real_delta: float) -> void:
	_trauma = maxf(_trauma - _cfg.shake_decay * real_delta, 0.0)
	_noise_clock += real_delta * SHAKE_NOISE_SPEED
	var strength := _trauma * _trauma * _cfg.shake_max_offset
	camera.h_offset = _noise.get_noise_2d(_noise_clock, 0.0) * strength
	camera.v_offset = _noise.get_noise_2d(0.0, _noise_clock) * strength + _kick
	_kick = 0.0 if _kick < 0.002 else _kick * exp(-16.0 * real_delta)
	var roll := _trauma * _trauma * deg_to_rad(_cfg.shake_max_roll_deg)
	camera.rotation.z = _noise.get_noise_2d(_noise_clock, _noise_clock) * roll
