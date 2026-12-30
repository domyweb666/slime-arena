class_name CameraRig
extends Node3D
## 從斜前方 42 度往下看的透視鏡頭（多米 2026-12-26 看過比較圖選的），會跟著戰況拉近拉遠：角度固定，跟著目標走，並負責畫面震動。
## 角色在畫面上多大只看一開始的 camera_size（羅馬第二版拉遠一點，camera_size_rome）。
## 目標在畫面中央附近，往上下左右跳滿射程的落點都在畫面裡；快到牆邊時鏡頭停在上限（_follow_limit），所以靠牆時不會露出大片場外。
## 跟法（多米 2026-12-30 嫌跟得不好）：目標在中央一小塊緩衝區裡走動鏡頭不跟（camera_dead_zone_*）；
## 往前跑時往前方多偏一點（camera_lead_*）、再往最近的對手那邊偏一點（camera_foe_*），兩個加起來有上限（camera_offset_max_*）；
## 跳起來、被打飛時跟得慢（camera_follow_speed_air），畫面不甩；跟得再慢，目標也不會離開安全框（_keep_in_frame）。
## 目標倒地、等復活時鏡頭停在原地，復活後才滑過去。
## 透視讓跳起來的角色靠近鏡頭變大，跳斬看得出高度。
## 玩家不能旋轉鏡頭。畫面往上 = 世界 -Z，畫面往右 = 世界 +X。

const OccluderFade := preload("res://scripts/effects/occluder_fade.gd")
const SHAKE_NOISE_SPEED := 38.0
## camera_follow_max_speed 是半徑這麼大（公尺）的場地用的。
const BASE_RADIUS := 8.0

var camera: Camera3D
var target: Node3D
## 玩家靠近下牆時，把擋到他的前排觀眾淡掉。
var occluders: OccluderFade

var _cfg: GameConfig
## 看著的那一點，畫面高度涵蓋幾公尺（不含拉遠拉近）。
var _view_size := 0.0
var _trauma := 0.0
var _noise := FastNoiseLite.new()
var _noise_clock := 0.0
## 鏡頭離看著的那一點多遠（不含拉近）。
var _base_distance := 0.0
## 鏡頭看著的那一點比目標往下（+Z）多少（camera_look_ahead_z）。
var _rest_z := 0.0
## 前方多留的視野現在偏多少（世界座標）。
var _lead := Vector3.ZERO
## 緩衝區的中心（世界座標）：目標離它超過 camera_dead_zone_* 才拖著它走，鏡頭跟的是它。
var _anchor := Vector3.ZERO
## 往最近的對手那邊現在偏多少（世界座標）。
var _foe_bias := Vector3.ZERO
## 現在跟上去的速度（每秒）：跳起來、被打飛時放慢，落地後慢慢變回來。
var _follow_speed := 0.0
## 平滑跟隨走到哪（不含決勝特寫的推近，特寫從這裡出發、結束也回到這裡）。
var _follow := Vector3.ZERO
## 玩家跳起來時鏡頭現在往上抬幾公尺。
var _lift := 0.0
## 擊殺拉近：還剩幾秒、總長、往哪偏（世界座標，已經算好上限）。
var _punch_left := 0.0
var _punch_time := 0.0
var _punch_shift := Vector3.ZERO
var _punch_strength := 1.0
## 跟著戰況的遠近（倍數，見 GameConfig.camera_aim_zoom 那幾個）。
var _framing := 1.0
## 開場推近：剩幾秒。
var _opening_left := 0.0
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
	_view_size = _cfg.camera_size_rome if ArenaDressing.uses_rome_v2(ArenaBounds.radius * 2.0) else _cfg.camera_size
	rotation_degrees.x = -_cfg.camera_pitch_deg
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.fov = _cfg.camera_fov_deg
	# 距離算成「看著的那一點，畫面高度剛好涵蓋 _view_size 公尺」。
	var distance := _view_size * 0.5 / tan(deg_to_rad(_cfg.camera_fov_deg) * 0.5)
	camera.near = 0.1
	# 開場要從看得到整座競技場的地方推近，遠處也要畫得到。
	camera.far = distance * 6.0
	camera.position = Vector3(0.0, 0.0, distance)
	_base_distance = distance
	_rest_z = _cfg.camera_look_ahead_z
	_follow_speed = _cfg.camera_follow_speed
	add_child(camera)
	camera.make_current()
	occluders = OccluderFade.new()
	occluders.name = "OccluderFade"
	occluders.setup(self)
	add_child(occluders)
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
			_update_anchor()
			_update_lead(real_delta)
			_update_foe_bias(real_delta)
			var wanted_speed := _cfg.camera_follow_speed if _target_is_steady() else _cfg.camera_follow_speed_air
			_follow_speed = lerpf(_follow_speed, wanted_speed, 1.0 - exp(-_cfg.camera_follow_speed_blend * real_delta))
			var step := (_focus_for(target.global_position) - _follow) * (1.0 - exp(-_follow_speed * real_delta))
			_follow += _keep_in_frame(step).limit_length(max_follow_speed() * real_delta)
		_update_lift(real_delta)
		# 決勝特寫：從現在跟到的地方往擊殺點推過去（weight 0 = 沒有特寫）。
		position = (_follow + Vector3.UP * _lift).lerp(_finale_point, _finale_weight)
	_update_framing(real_delta)
	if _opening_left > 0.0:
		_opening_left = maxf(_opening_left - real_delta, 0.0)
		position = position.lerp(Vector3.ZERO, _opening_weight())
	_update_shake(real_delta)
	_update_punch(real_delta)


## strength 是力道的幾成；正在推更重的那一下時，輕的不會蓋掉它。
## 擊殺拉近：鏡頭拉近 kill_zoom 倍，畫面中心往 at 偏一點，kill_zoom_time 秒內退回（先快後慢）。
func punch_at(at: Vector3, strength := 1.0) -> void:
	if _cfg.kill_zoom <= 1.0 or _cfg.kill_zoom_time <= 0.0:
		return
	if _punch_left > 0.0 and strength < _punch_strength:
		return
	_punch_strength = strength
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
		_anchor = Vector3(target.global_position.x, 0.0, target.global_position.z)
		_foe_bias = _wanted_foe_bias()
		_follow_speed = _cfg.camera_follow_speed
		_lift = 0.0
		_opening_left = 0.0
		_framing = _wanted_framing()
		_follow = _focus_for(target.global_position)
		position = _follow


## 鏡頭每秒最多移幾公尺：場地越大越快。
func max_follow_speed() -> float:
	return _cfg.camera_follow_max_speed * maxf(maxf(ArenaBounds.half.x, ArenaBounds.half.y) / BASE_RADIUS, 1.0)


## 目標倒地、還沒復活。
func _target_is_down() -> bool:
	var character := target as SlimeCharacter
	return character != null and not character.is_alive()


## 目標在地上自己走（不是跳起來、被打飛、暈眩、放招）。
func _target_is_steady() -> bool:
	var character := target as SlimeCharacter
	return character == null or character.state == SlimeCharacter.State.FREE


## 緩衝區：目標在中心左右 camera_dead_zone_side、前後 camera_dead_zone_depth 公尺內走動，中心不動；走出去才拖著中心走。
func _update_anchor() -> void:
	var away := target.global_position - _anchor
	away = Vector3(clampf(away.x, -_cfg.camera_dead_zone_side, _cfg.camera_dead_zone_side), 0.0, clampf(away.z, -_cfg.camera_dead_zone_depth, _cfg.camera_dead_zone_depth))
	_anchor = Vector3(target.global_position.x, 0.0, target.global_position.z) - away


## 慢慢往最近的對手那邊偏，看得到要打的人。跳斬、被打飛時維持原本偏的（跟 _update_lead 一樣），畫面才不會甩。
func _update_foe_bias(real_delta: float) -> void:
	if _target_is_steady():
		_foe_bias = _foe_bias.lerp(_wanted_foe_bias(), 1.0 - exp(-_cfg.camera_foe_speed * real_delta))


## 最近的對手在 camera_foe_range 公尺內：往他那邊偏距離的 camera_foe_share 成，最多 camera_foe_side、camera_foe_depth 公尺；
## 快到範圍邊緣時慢慢收回 0，換人或有人走遠時不會跳一下。
func _wanted_foe_bias() -> Vector3:
	var me := target as SlimeCharacter
	if me == null or not me.is_alive():
		return Vector3.ZERO
	var nearest := Vector3.ZERO
	var closest := _cfg.camera_foe_range
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if character == null or not character.is_alive() or not me.is_foe(character):
			continue
		var gap := character.global_position - me.global_position
		gap.y = 0.0
		if gap.length() < closest:
			closest = gap.length()
			nearest = gap
	if nearest == Vector3.ZERO:
		return Vector3.ZERO
	var fade := clampf((_cfg.camera_foe_range - closest) / (_cfg.camera_foe_range * 0.3), 0.0, 1.0)
	var pull := nearest * _cfg.camera_foe_share * fade
	return Vector3(clampf(pull.x, -_cfg.camera_foe_side, _cfg.camera_foe_side), 0.0, clampf(pull.z, -_cfg.camera_foe_depth, _cfg.camera_foe_depth))


## 安全框：這一步走完，目標離鏡頭看著的那一點如果超過牆邊上限的 camera_safe_scale 倍（_follow_limit 那幾個數），就多走到剛好在框內。
## 跳起來、被打飛時鏡頭跟得慢，靠這個保證人不會跑出畫面。
func _keep_in_frame(step: Vector3) -> Vector3:
	var view := get_viewport().get_visible_rect().size
	var side := _view_size * 0.5 * view.x / view.y * _cfg.camera_wall_side_ratio * _cfg.camera_safe_scale
	var gap := target.global_position - (_follow + step)
	var kept := Vector3(
		clampf(gap.x, -side, side),
		0.0,
		clampf(gap.z, -_cfg.camera_wall_up * _cfg.camera_safe_scale, _cfg.camera_wall_down * _cfg.camera_safe_scale),
	)
	return step + Vector3(gap.x - kept.x, 0.0, gap.z - kept.z)


## 往前跑就慢慢往前方偏；停下來慢慢收回。跳斬、被打飛、暈眩時維持原本偏的，畫面才不會跟著甩。
func _update_lead(real_delta: float) -> void:
	var character := target as SlimeCharacter
	if character == null or character.state != SlimeCharacter.State.FREE:
		return
	var heading := (character.velocity / maxf(character.current_move_speed(), 0.001)).limit_length(1.0)
	var wanted := Vector3(heading.x * _cfg.camera_lead_side, 0.0, heading.z * _cfg.camera_lead_depth)
	_lead = _lead.lerp(wanted, 1.0 - exp(-_cfg.camera_lead_speed * real_delta))


## 開場：從看得到整座競技場的地方推近到自己身上。
func start_opening() -> void:
	_opening_left = _cfg.camera_opening_time


func _opening_weight() -> float:
	return smoothstep(0.0, 1.0, _opening_left / _cfg.camera_opening_time) if _cfg.camera_opening_time > 0.0 else 0.0


## 鏡頭現在該離多遠：平常的距離除以跟著戰況的倍數，開場時從整座競技場的距離推過來。
func _framed_distance() -> float:
	var distance := _base_distance / _framing
	var whole := _base_distance * ArenaBounds.radius * 2.0 / _view_size
	return lerpf(distance, maxf(whole, distance), _opening_weight())


func _update_framing(real_delta: float) -> void:
	var wanted := _wanted_framing()
	var speed := _cfg.camera_zoom_out_speed if wanted < _framing else _cfg.camera_zoom_in_speed
	_framing = lerpf(_framing, wanted, 1.0 - exp(-speed * real_delta))


## 瞄準時拉遠；剩兩三個人、而且都在附近時拉近。
func _wanted_framing() -> float:
	var me := target as SlimeCharacter
	if me == null or not me.is_alive():
		return 1.0
	if me.slash.is_aiming:
		return _cfg.camera_aim_zoom
	var others := 0
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if character == null or character == me or not character.is_alive():
			continue
		others += 1
		if others > 2 or me.flat_distance_to(character.global_position) > _cfg.camera_close_range:
			return 1.0
	return [1.0, _cfg.camera_last_two_zoom, _cfg.camera_last_three_zoom][others]


## 跳起來就跟著抬、落下就跟著放。倒地時收回 0。
func _update_lift(real_delta: float) -> void:
	var character := target as SlimeCharacter
	var wanted := 0.0 if character == null or _target_is_down() else character.visual_height * _cfg.camera_jump_lift
	_lift = lerpf(_lift, wanted, 1.0 - exp(-_cfg.camera_jump_lift_speed * real_delta))


## 目標站在 point 時，鏡頭該看著哪一點：緩衝區的中心，加上往前方、往對手偏的（兩個加起來不超過 camera_offset_max_*）。
func _focus_for(point: Vector3) -> Vector3:
	var limit := _follow_limit(point)
	var shift := _lead + _foe_bias
	return Vector3(
		clampf(_anchor.x + clampf(shift.x, -_cfg.camera_offset_max_side, _cfg.camera_offset_max_side), limit.position.x, limit.end.x),
		0.0,
		clampf(_anchor.z + _rest_z + clampf(shift.z, -_cfg.camera_offset_max_depth, _cfg.camera_offset_max_depth), limit.position.y, limit.end.y),
	)


## 目標站在 point 時，鏡頭看著的那一點可以走的範圍（XZ）：目標貼在牆邊時，離畫面中心不超過 camera_wall_* 那幾個數。
func _follow_limit(point := Vector3.ZERO) -> Rect2:
	var wall := ArenaBounds.reach_axes(_cfg.body_radius)
	if not ArenaBounds.is_round():
		# 橢圓的角落離牆近：照目標那一橫排、那一直排的牆算，畫面才不會有一半都是場外。
		var share := (Vector2(point.x, point.z) / wall).clamp(-Vector2.ONE, Vector2.ONE)
		wall *= Vector2(sqrt(1.0 - share.y * share.y), sqrt(1.0 - share.x * share.x))
	var view := get_viewport().get_visible_rect().size
	var half_width := _view_size * 0.5 * view.x / view.y
	var side := maxf(wall.x - half_width * _cfg.camera_wall_side_ratio, 0.0)
	var top := minf(_cfg.camera_wall_up - wall.y, _rest_z)
	var bottom := maxf(wall.y - _cfg.camera_wall_down, _rest_z)
	return Rect2(-side, top, side * 2.0, bottom - top)


func _update_punch(real_delta: float) -> void:
	_punch_left = maxf(_punch_left - real_delta, 0.0)
	var k := 0.0
	if _punch_time > 0.0:
		var remaining := _punch_left / _punch_time
		k = remaining * remaining * _punch_strength
	_zoom = maxf(lerpf(1.0, _cfg.kill_zoom, k), lerpf(1.0, _finale_zoom, _finale_weight))
	# 偏移是世界方向，要換到鏡頭架自己的座標（鏡頭架有俯角）。
	var local_shift := basis.inverse() * (_punch_shift * k)
	camera.position = Vector3(0.0, 0.0, _framed_distance() / _zoom) + local_shift


func _update_shake(real_delta: float) -> void:
	_trauma = maxf(_trauma - _cfg.shake_decay * real_delta, 0.0)
	_noise_clock += real_delta * SHAKE_NOISE_SPEED
	var strength := _trauma * _trauma * _cfg.shake_max_offset
	camera.h_offset = _noise.get_noise_2d(_noise_clock, 0.0) * strength
	camera.v_offset = _noise.get_noise_2d(0.0, _noise_clock) * strength + _kick
	_kick = 0.0 if _kick < 0.002 else _kick * exp(-16.0 * real_delta)
	var roll := _trauma * _trauma * deg_to_rad(_cfg.shake_max_roll_deg)
	camera.rotation.z = _noise.get_noise_2d(_noise_clock, _noise_clock) * roll
