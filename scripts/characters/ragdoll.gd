class_name Ragdoll
extends Node
## 大劍客的布娃娃，只動外觀：把骨頭當成十六個質點用固定長度連起來自己算（Verlet／PBD），算完寫回 Skeleton3D。
## 掛在 GladiatorVisual 底下，由它每幀呼叫，所以受擊停頓、慢動作、暫停時會跟著停或變慢。
##
## 沒有用 PhysicalBone3D：場上沒有地板的碰撞體、受擊停頓只凍一隻（物理伺服器只能全部一起停）、
## 擊飛時腰要貼著遊戲算好的位置走。這裡只跟平地、圓牆、木箱碰，碰不到角色與掉落物。
##
## 三級：nudge()（輕推，彈回來）、launch()（打飛，腰跟著角色、其他癱軟）、die()（整個放掉）。
## 另外 fall() 是掉進地洞：腰照固定的時間滑進洞裡，其他亂揮。
## 數值都在 resources/ragdoll_config.tres。

enum Mode { OFF, FLY, RECOVER, DEAD, PIT }
## 名額的順位，大的先。
enum Tier { FLY, PIT, DEAD, FINALE }

const CONFIG_PATH := "res://resources/ragdoll_config.tres"

## 質點編號。L 是模型的左邊（+X）。
enum { HIP_L, HIP_R, MID, SHOULDER_L, SHOULDER_R, HEAD, ELBOW_L, HAND_L, ELBOW_R, HAND_R, KNEE_L, FOOT_L, KNEE_R, FOOT_R, TIP, POMMEL }
const POINT_COUNT := 16
## 身體的質點（不含劍尖、劍柄）。
const BODY_POINTS := 14

## 每個質點取自哪根骨頭、在那根骨頭裡的偏移。
const POINT_BONES: Array[StringName] = [
	&"upperleg.l", &"upperleg.r", &"chest", &"upperarm.l", &"upperarm.r", &"head", &"lowerarm.l", &"hand.l",
	&"lowerarm.r", &"hand.r", &"lowerleg.l", &"foot.l", &"lowerleg.r", &"foot.r", &"handslot.r", &"handslot.r",
]
const HEAD_OFFSET := Vector3(0.0, 0.2, 0.0)
const TIP_OFFSET := Vector3(0.0, 1.5, 0.0)
const POMMEL_OFFSET := Vector3(0.0, -0.43, 0.0)
## 一般大劍客的骨架，髖關節離地多高（公尺）。
const PLAIN_HIP_HEIGHT := 0.95
## 每個質點離地、離牆至少多遠（身體的厚度，公尺）。
const POINT_RADIUS: Array[float] = [0.17, 0.17, 0.19, 0.2, 0.2, 0.21, 0.1, 0.11, 0.1, 0.11, 0.11, 0.15, 0.11, 0.15, 0.05, 0.05]
## 越大越容易被拉動（質量的倒數）。
const POINT_WEIGHT: Array[float] = [0.5, 0.5, 0.5, 0.6, 0.6, 0.9, 1.4, 1.8, 1.4, 1.8, 1.1, 1.5, 1.1, 1.5, 1.2, 1.2]

## 固定長度的連線。
const STICKS: Array[Vector2i] = [
	Vector2i(HIP_L, HIP_R), Vector2i(HIP_L, MID), Vector2i(HIP_R, MID),
	Vector2i(SHOULDER_L, SHOULDER_R), Vector2i(SHOULDER_L, MID), Vector2i(SHOULDER_R, MID),
	Vector2i(SHOULDER_L, ELBOW_L), Vector2i(ELBOW_L, HAND_L), Vector2i(SHOULDER_R, ELBOW_R), Vector2i(ELBOW_R, HAND_R),
	Vector2i(HIP_L, KNEE_L), Vector2i(KNEE_L, FOOT_L), Vector2i(HIP_R, KNEE_R), Vector2i(KNEE_R, FOOT_R),
]
## 長度可以在一個範圍內的連線：[甲, 乙, 最短是原長的幾倍, 最長幾倍]。腰可以折、可以扭一點，頭可以點、可以仰。
const RANGES: Array[Array] = [
	[HIP_L, SHOULDER_L, 0.72, 1.02], [HIP_R, SHOULDER_R, 0.72, 1.02], [HIP_L, SHOULDER_R, 0.76, 1.03], [HIP_R, SHOULDER_L, 0.76, 1.03],
	[HEAD, SHOULDER_L, 0.92, 1.04], [HEAD, SHOULDER_R, 0.92, 1.04], [HEAD, MID, 0.86, 1.02],
]
## 不能靠得比這更近（公尺）：手不穿過肚子、兩條腿不疊在一起。
const KEEP_APART: Array[Array] = [
	[HAND_L, MID, 0.3], [HAND_R, MID, 0.3], [ELBOW_L, MID, 0.3], [ELBOW_R, MID, 0.3], [HAND_L, HEAD, 0.28], [HAND_R, HEAD, 0.28],
	[KNEE_L, KNEE_R, 0.2], [FOOT_L, FOOT_R, 0.2], [HAND_L, HIP_L, 0.2], [HAND_R, HIP_R, 0.2],
]

## 上臂、大腿能轉到哪：在胸口（骨盆）座標裡繞這個方向的圓錐，半角幾度。左邊的；右邊 X 反過來。
const ARM_CONE_AXIS := Vector3(0.75, -0.35, 0.55)
const ARM_CONE_DEGREES := 92.0
const LEG_CONE_AXIS := Vector3(0.28, -0.8, 0.45)
const LEG_CONE_DEGREES := 62.0
## 膝蓋、手肘最多彎到大腿（上臂）反方向的這個餘弦；反折最多這麼一點點；往旁邊歪最多這麼多。
const HINGE_FOLD_COS := -0.7
const HINGE_BACK := 0.04
const KNEE_SIDE := 0.12
const ELBOW_SIDE := 0.6
## 大劍還握在手上時，最多偏離原本握法幾度。
const SWORD_CONE_DEGREES := 40.0

## 一步幾秒、每步解幾輪、一幀最多幾步、速度上限（公尺／秒）。
const STEP := 1.0 / 120.0
const ITERATIONS := 3
const MAX_STEPS := 8
const MAX_SPEED := 16.0
## 往上最快多少：一群人擠在一起時，骨頭互相推開的速度會疊上去，把人彈到天上。
const MAX_RISE := 11.0
const AIR_DRAG := 0.5
## 著地的地方滑得比這慢（公尺／秒）就算黏住，每步去掉幾成速度。
const STICK_SPEED := 0.7
const STICK_GRIP := 0.4
const SETTLE_DRAG := 40.0
## 擊飛時上半身離「該倒的角度」幾度以內不管，超過的每輪拉回幾成。
const FLY_LEAN_SLACK := 20.0
const FLY_LEAN_PULL := 0.12
## 劍一頭著地之後，另一頭多快倒下來（公尺／秒平方）。
const SWORD_TOPPLE := 30.0
## 腳尖的骨頭至少離地多高。
const TOE_CLEARANCE := 0.03
## 剛接手時從原本動作混進來要幾秒，才不會跳一格。
const BLEND_IN := 0.06
## 混回站姿時手腳最多超出圍牆多少（公尺）：原本的動作本來就會超出一點點。
const POSE_WALL_SLACK := 0.05
## 整體比這慢（公尺／秒，方均根）、連續這麼久，就算停了。
const REST_SPEED := 0.45
const REST_TIME := 0.1
## 擊飛的後半段上半身收回到倒幾成、離該倒的角度容許幾度、拉回多用力：落地時頭才不會比腰低，看起來像插進地裡。
const FLY_RISE := 0.25
const FLY_RISE_SLACK := 6.0
const FLY_RISE_PULL := 0.3
## 攤平：軀幹的厚度算進去，離地這麼近（公尺）就算碰到地了；最晚第幾秒開始拉。
const LAY_TOUCH := 0.08
const LAY_LATEST := 0.6
const LAY_DAMP := 5.0
const LAY_DONE := 0.15
## 攤平時離牆多留多少（公尺）：腳掌比腳踝多伸出去這麼長。
const LAY_WALL_ROOM := 0.15
## 攤平時手臂離身體幾度（最小、最大）、前臂再往上折幾度、腿往外張幾度、頭歪幾度。
const LAY_ARM := Vector2(48.0, 128.0)
const LAY_FORE := Vector2(0.0, 48.0)
const LAY_LEG := Vector2(10.0, 34.0)
const LAY_HEAD := 24.0
## 掉洞：亂揮的是哪幾個點、多快（弧度／秒）、往上甩佔幾成；腰往下掉的曲線是時間的幾次方。
const FLAIL_POINTS: Array[int] = [HAND_L, HAND_R, FOOT_L, FOOT_R]
const FLAIL_RATE := 24.0
const FLAIL_LIFT := 0.35
const PIT_DROP_POWER := 1.8
## 往前探木箱的距離（公尺）。
const OBSTACLE_REACH := 0.45

## 布娃娃寫的骨頭，照父子順序。
const BONES: Array[StringName] = [
	&"hips", &"spine", &"chest", &"head", &"upperarm.l", &"lowerarm.l", &"upperarm.r", &"lowerarm.r",
	&"upperleg.l", &"lowerleg.l", &"upperleg.r", &"lowerleg.r", &"cloth_f", &"cloth_b",
	&"shoulder.l", &"shoulder.r", &"foot.l", &"foot.r",
]
enum {
	B_HIPS, B_SPINE, B_CHEST, B_HEAD, B_ARM_L, B_FORE_L, B_ARM_R, B_FORE_R,
	B_LEG_L, B_SHIN_L, B_LEG_R, B_SHIN_R, B_CLOTH_F, B_CLOTH_B,
	B_COLLAR_L, B_COLLAR_R, B_ANKLE_L, B_ANKLE_R, B_SWORD,
}

## 正在算物理的（全場共用的名額）。
static var _running: Array[Ragdoll] = []

var config: RagdollConfig

var _skeleton: Skeleton3D
var _character: SlimeCharacter
var _mode := Mode.OFF
var _tier := Tier.FLY
var _time := 0.0
var _left_over := 0.0
var _resting := false
var _rest_clock := 0.0
var _rested_at := -1.0
var _weight := 0.0

var _points := PackedVector3Array()
var _before := PackedVector3Array()
var _velocities := PackedVector3Array()
var _shown := PackedVector3Array()
## 身體現在是一般大劍客的幾倍。
var _scale := 1.0
## 骨架本身是一般大劍客的幾倍：菁英的模型檔已經放大過。下面每段長度都換算成一般大小，寫死的公尺數才能一起乘 _scale。
var _build := 1.0
## 腰該在的地方（擊飛時由角色的位置決定）。
var _anchor := Vector3.ZERO
var _anchor_before := Vector3.ZERO
## 接手那一刻，腰離「該在的地方」差多少（原本的動作腰會高高低低），飛的途中慢慢補回去。
var _anchor_slip := Vector3.ZERO
## 這次往哪飛、飛到幾成了。
var _fly_direction := Vector3.RIGHT
var _fly_progress := 0.0
## 掉洞：坑中心、坑半寬、踩空那一刻腰在哪、掉到幾成了。
var _pit_center := Vector3.ZERO
var _pit_half := 0.6
var _pit_from := Vector3.ZERO
var _pit_progress := 0.0
## 攤平：開始幾秒了（負的 = 還沒碰到地）、仰躺是 1 趴著是 -1、頭朝哪、每個身體質點在身體平面上的位置（x 往左、y 往頭）。
var _lay_time := -1.0
var _lay_side := 1.0
var _lay_heading := Vector3.RIGHT
var _lay_spots := PackedVector2Array()
## 現在離攤平最遠的那個質點還差多遠（公尺）。
var _lay_gap := 0.0
var _sword_loose := false
## 脫手的大劍，劍身的面朝哪。
var _blade := Vector3.UP
var _blade_spin := 0.0
## 前面有木箱：這一幀不能越過的平面。
var _obstacle_normal := Vector3.ZERO
var _obstacle_at := 0.0

## 骨架的靜止姿勢算出來的常數。
var _rest_points := PackedVector3Array()
var _stick_lengths := PackedFloat32Array()
var _range_lengths := PackedFloat32Array()
var _rest_leg: Array[Vector3] = []
var _rest_arm: Array[Vector3] = []
## 腳踝到腳尖（小腿座標）。
var _rest_toe: Array[Vector3] = []
var _corrections: Array[Basis] = []
var _sword_in_hand := Basis.IDENTITY
var _bones := PackedInt32Array()
var _point_bones := PackedInt32Array()
var _touched := PackedInt32Array()
var _hip_height := 1.0
## 兩個髖關節的中點到腰骨頭（骨盆座標）。
var _hips_above_joints := Vector3.ZERO
## 髖關節中點 → 脊椎骨頭（骨盆座標）→ 胸口骨頭（脊椎座標）→ 兩邊上臂骨頭（胸口座標）。
var _joints_to_spine := Vector3.ZERO
var _spine_to_chest := Vector3.ZERO
var _chest_to_shoulder: Array[Vector3] = []
var _root_inverse := Transform3D.IDENTITY
var _handslot := -1
var _hand := -1
var _toes := PackedInt32Array()

## 動作播完、布娃娃還沒蓋上去時的姿勢，下一幀推進動作前要還回去。
var _animated: Array[Quaternion] = []
var _animated_hips := Vector3.ZERO
var _animated_slot := Transform3D.IDENTITY
var _dirty := false
## 接手那一刻（或開始混回站姿那一刻）的姿勢。
var _held: Array[Quaternion] = []
var _held_hips := Vector3.ZERO
## 上一次寫出去的姿勢（混回站姿從這裡接）。
var _shown_rotations: Array[Quaternion] = []
var _shown_hips := Vector3.ZERO

## 輕推：胸口、頭與手臂各一組臨界阻尼彈簧（x、z 是世界方向，長度是弧度）。
var _torso := Vector2.ZERO
var _torso_velocity := Vector2.ZERO
var _whip := Vector2.ZERO
var _whip_velocity := Vector2.ZERO
var _spring_rate := 20.0

## 同一具每次翻得有點不一樣。自己一份亂數，不動到遊戲規則用的那份。
var _random := RandomNumberGenerator.new()


func setup(skeleton: Skeleton3D, character: SlimeCharacter) -> void:
	config = load(CONFIG_PATH) as RagdollConfig
	assert(config != null, "讀不到布娃娃設定 %s" % CONFIG_PATH)
	_skeleton = skeleton
	_character = character
	_random.randomize()
	for bone in BONES:
		_bones.append(_find(bone))
	for bone in POINT_BONES:
		_point_bones.append(_find(bone))
	_hand = _find(&"hand.r")
	_handslot = _find(&"handslot.r")
	_toes = [_find(&"toes.l"), _find(&"toes.r")]
	_touched = _bones.duplicate()
	_touched.append(_handslot)
	_animated.resize(_touched.size())
	_held.resize(_touched.size())
	_measure_rest_pose()


func _exit_tree() -> void:
	_running.erase(self)


## 正在算物理的有幾具（測試用）。
static func running_count() -> int:
	return _running.size()


func mode() -> Mode:
	return _mode


## 身體現在由布娃娃接手（含正在混回站姿）。
func is_active() -> bool:
	return _mode != Mode.OFF


## 整個人已經放掉（倒地），身體不在角色的位置上。
func is_loose() -> bool:
	return _mode == Mode.DEAD


## 停下來多久了（還沒停是負的）。
func rested_for() -> float:
	return -1.0 if _rested_at < 0.0 else _time - _rested_at


## 腰在哪（世界座標）。
func pelvis() -> Vector3:
	return (_shown[HIP_L] + _shown[HIP_R]) * 0.5


# ---------- 三級 ----------

## 往受力方向推一下上半身再彈回來，疊在原本動作上。
func nudge(direction: Vector3, stagger: bool) -> void:
	if not config.enabled or _mode in [Mode.FLY, Mode.DEAD, Mode.PIT]:
		return
	var push := Vector2(direction.x, direction.z)
	if push.length() < 0.05:
		return
	# 臨界阻尼彈簧：給初速 v，最多歪到 v／(e × rate)；歪回來剩一成大約要 4／rate 秒。
	_spring_rate = 4.0 / maxf(config.stagger_time if stagger else config.flinch_time, 0.02)
	var angle := deg_to_rad(config.stagger_degrees if stagger else config.flinch_degrees)
	var kick := push.normalized() * angle * exp(1.0) * _spring_rate
	_torso_velocity = (_torso_velocity + kick).limit_length(kick.length() * 1.3)
	_whip_velocity = (_whip_velocity + kick * config.whip_scale).limit_length(kick.length() * config.whip_scale * 1.3)


## 被打飛。height 是會彈多高；太矮的只踉蹌。要在角色離開地面之前呼叫（姿勢從現在這一刻接手）。
func launch(direction: Vector3, height: float) -> void:
	if not config.enabled or _mode in [Mode.DEAD, Mode.PIT]:
		return
	if height < config.limp_min_height:
		if _mode != Mode.FLY:
			nudge(direction, true)
		return
	if _mode != Mode.FLY:
		if not _claim(Tier.FLY):
			return
		_capture()
		_mode = Mode.FLY
	_time = 0.0
	_anchor_slip = (_points[HIP_L] + _points[HIP_R]) * 0.5 - _anchor_target(0.0)
	_anchor = _anchor_target(0.0) + _anchor_slip
	_anchor_before = _anchor
	_fly_progress = 0.0
	_fly_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_spin(direction, config.fly_spin, 0.25)


## 被打倒：整個放掉。direction 是受力方向（可以是零，就原地癱下去），distance 是這一下原本會打飛幾公尺。
## finale 是決勝那一下：不受名額限制。回傳有沒有接手；沒有就照原本的動作倒。
func die(direction: Vector3, distance: float, finale := false) -> bool:
	if not config.enabled or not _claim(Tier.FINALE if finale else Tier.DEAD):
		return false
	# 飛到一半被打死就接著現在的姿勢往下算。
	if _mode != Mode.FLY:
		_capture()
	_mode = Mode.DEAD
	_time = 0.0
	_rested_at = -1.0
	_lay_time = -1.0
	_blade = _bases_from(_points)[B_SWORD].z
	_sword_loose = config.drop_sword
	_blade_spin = _random.randf_range(-14.0, 14.0)
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length() < 0.05:
		_spin(Vector3.RIGHT.rotated(Vector3.UP, _random.randf() * TAU), 1.2, 0.0)
		return true
	flat = flat.normalized()
	var speed := launch_speed(distance)
	var push := flat * speed + Vector3.UP * (config.death_lift + speed * config.death_lift_share)
	for i in POINT_COUNT:
		_velocities[i] = _velocities[i] * 0.3 + push
	_spin(flat, speed * config.death_spin_per_speed, 0.35)
	if _sword_loose:
		var toss := flat * speed * 0.25 + Vector3.UP * 1.5 + Vector3.UP.cross(flat) * _random.randf_range(-1.5, 1.5)
		_velocities[TIP] += toss * 1.6
		_velocities[POMMEL] += toss * 0.6
	return true


## 這一下原本會打飛 distance 公尺：屍體飛出去多快（公尺／秒）。
func launch_speed(distance: float) -> float:
	return clampf(distance * config.death_speed_per_meter, config.death_min_speed, config.death_max_speed)


## 踩空掉進地洞：center 是坑中心、half 是坑半寬。掉到幾成由 set_pit_progress 每幀給，跟原本的下沉畫面同一個時間。
## 回傳有沒有接手；沒有就是原本那樣縮小沉下去。
func fall(center: Vector3, half: float, finale := false) -> bool:
	if not config.enabled or not config.pit_enabled or _mode == Mode.DEAD or not _claim(Tier.FINALE if finale else Tier.PIT):
		return false
	if _mode != Mode.FLY:
		_capture()
	_mode = Mode.PIT
	_time = 0.0
	_pit_center = center
	_pit_half = half
	_pit_progress = 0.0
	_pit_from = (_points[HIP_L] + _points[HIP_R]) * 0.5
	_anchor = _pit_from
	_anchor_before = _anchor
	# 往坑裡栽過去；剛好在正中間就隨便挑一邊。
	var toward := center - _pit_from
	toward.y = 0.0
	if toward.length() < 0.15:
		toward = Vector3.RIGHT.rotated(Vector3.UP, _random.randf() * TAU)
	_spin(toward, config.pit_spin * _random.randf_range(0.8, 1.2), 0.45)
	return true


func set_pit_progress(progress: float) -> void:
	_pit_progress = progress


## 馬上變回原本的動作，什麼都不留（復活、上結算台）。
func reset() -> void:
	restore_animation()
	_running.erase(self)
	_mode = Mode.OFF
	_time = 0.0
	_resting = false
	_rested_at = -1.0
	_sword_loose = false
	_weight = 0.0
	_torso = Vector2.ZERO
	_torso_velocity = Vector2.ZERO
	_whip = Vector2.ZERO
	_whip_velocity = Vector2.ZERO


# ---------- 每幀 ----------

## 推進動作之前呼叫：把上一幀蓋上去的姿勢拿掉，動作的混合才不會吃到布娃娃的姿勢。
func restore_animation() -> void:
	if not _dirty:
		return
	_dirty = false
	for i in _touched.size():
		_skeleton.set_bone_pose_rotation(_touched[i], _animated[i])
	_skeleton.set_bone_pose_position(_bones[B_HIPS], _animated_hips)
	_skeleton.set_bone_pose_position(_handslot, _animated_slot.origin)


## 動作推進之後呼叫：算一步、蓋到骨架上。
func apply(delta: float) -> void:
	_step_springs(delta)
	if _mode == Mode.OFF:
		_apply_springs()
		return
	_time += delta
	match _mode:
		Mode.FLY:
			if _character.state != SlimeCharacter.State.KNOCKBACK:
				_begin_recover()
				_apply_recover()
				return
			_simulate(delta)
			_weight = clampf(maxf(_weight, _time / BLEND_IN), 0.0, 1.0)
			_write_pose()
		Mode.DEAD:
			if not _resting:
				_simulate(delta)
				_check_rest(delta)
			_weight = clampf(maxf(_weight, _time / BLEND_IN), 0.0, 1.0)
			_write_pose()
		Mode.PIT:
			_simulate(delta)
			_weight = clampf(maxf(_weight, _time / BLEND_IN), 0.0, 1.0)
			_write_pose()
		Mode.RECOVER:
			_apply_recover()


## 腰釘在指定的位置上（打飛、掉洞）。
func _is_led() -> bool:
	return _mode == Mode.FLY or _mode == Mode.PIT


## 要一個名額。滿了就把順位比我低的趕走；都不比我低就回傳 false。決勝的那一個不佔名額，一定要得到。
func _claim(tier: Tier) -> bool:
	if self in _running:
		_tier = tier
		return true
	var others := _running.filter(func(other: Ragdoll) -> bool: return other._tier != Tier.FINALE)
	if tier != Tier.FINALE and others.size() >= config.max_active:
		var lowest: Ragdoll = null
		for other: Ragdoll in others:
			if lowest == null or other._rank(other._tier) < lowest._rank(lowest._tier):
				lowest = other
		if lowest == null or lowest._rank(lowest._tier) >= _rank(tier):
			return false
		lowest._yield_place()
	_tier = tier
	_running.append(self)
	return true


func _rank(tier: Tier) -> int:
	return int(tier) * 2 + int(_character.is_local_player)


## 名額被搶走：混回底下一直在播的原本動作。
func _yield_place() -> void:
	_begin_recover()


## 物理停掉，從現在的姿勢混回動作。
func _begin_recover() -> void:
	_running.erase(self)
	for i in _touched.size():
		_held[i] = _shown_rotations[i]
	_held_hips = _shown_hips
	_mode = Mode.RECOVER
	_time = 0.0


func _apply_recover() -> void:
	var at := clampf(_time / maxf(config.recover_time, 0.01), 0.0, 1.0)
	if at >= 1.0:
		_mode = Mode.OFF
		_weight = 0.0
		return
	_remember_animation()
	var keep := 1.0 - smoothstep(0.0, 1.0, at)
	for i in _touched.size():
		_put_rotation(i, _animated[i].slerp(_held[i], keep))
	_put_hips(_animated_hips.lerp(_held_hips, keep))
	_skeleton.set_bone_pose_position(_handslot, _animated_slot.origin)
	_keep_pose_clear()


# ---------- 物理 ----------

## 從現在看得到的姿勢接手。
func _capture() -> void:
	var at := _skeleton.global_transform
	_scale = at.basis.get_scale().x * _build
	if not _dirty:
		_remember_animation()
	# 揮劍的動作腳尖本來就會踩進沙裡，先擺到地面上再接手。
	_shown_hips = _skeleton.get_bone_pose_position(_bones[B_HIPS])
	_keep_pose_clear()
	for i in _touched.size():
		_held[i] = _skeleton.get_bone_pose_rotation(_touched[i])
	_held_hips = _skeleton.get_bone_pose_position(_bones[B_HIPS])
	_shown_rotations = _held.duplicate()
	_shown_hips = _held_hips
	_points = PackedVector3Array()
	for i in POINT_COUNT:
		_points.append(at * (_skeleton.get_bone_global_pose(_point_bones[i]) * (_point_offset(i) * _build)))
	_velocities = PackedVector3Array()
	_velocities.resize(POINT_COUNT)
	_left_over = 0.0
	_resting = false
	_rest_clock = 0.0
	_weight = 0.0
	_sword_loose = false
	# 上一次死掉時攤平的進度要清掉，不然飛在半空中會一直被往地上拉。
	_lay_time = -1.0
	_obstacle_normal = Vector3.ZERO
	# 原本的動作可能超出關節的限制，先擺正，不然第一步就會彈開。
	for i in 6:
		_solve()
	_before = _points.duplicate()
	_shown = _points.duplicate()


## 全身繞著腰往 direction 倒的轉動，加一點每次不同的側翻（wild 是佔幾成）。
func _spin(direction: Vector3, speed: float, wild: float) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	var axis := Vector3.UP.cross(flat) * speed
	axis += (Vector3.UP * _random.randf_range(-1.0, 1.0) + flat * _random.randf_range(-1.0, 1.0)) * speed * wild
	var center := (_points[HIP_L] + _points[HIP_R]) * 0.5
	for i in POINT_COUNT:
		_velocities[i] += axis.cross((_points[i] - center).limit_length(1.0))


## 擊飛時腰該在哪：角色的位置加上離地高度，越接近落地腰越低。
func _anchor_target(progress: float) -> Vector3:
	var hip := _hip_height * _scale * lerpf(1.0, config.fly_landing_hip, smoothstep(0.0, 0.8, progress))
	return _character.global_position + Vector3.UP * (_character.visual_height + hip)


func _simulate(delta: float) -> void:
	# 身體可能正在變大、縮回（道具、剛復活），每段長度跟著變。
	_scale = _skeleton.global_transform.basis.get_scale().x * _build
	if _mode == Mode.FLY:
		_fly_progress = _character.knockback.progress()
		_anchor = _anchor_target(_fly_progress) + _anchor_slip * (1.0 - smoothstep(0.0, 0.6, _fly_progress))
	elif _mode == Mode.PIT:
		_anchor = _pit_hips()
	else:
		_find_obstacle(delta)
		_start_laying(delta)
	_left_over = minf(_left_over + delta, STEP * MAX_STEPS)
	var steps := int(_left_over / STEP)
	_left_over -= steps * STEP
	var hop := (_anchor - _anchor_before) / maxf(steps, 1.0)
	for i in steps:
		_step(hop)
	if steps > 0:
		_anchor_before = _anchor
	# 畫面停在兩步之間：照剩下的零頭內插，慢動作才不會一格一格跳。
	var between := _left_over / STEP
	for i in POINT_COUNT:
		_shown[i] = _before[i].lerp(_points[i], between)
	if _is_led():
		# 腰一定剛好在指定的位置上。
		var fix := _anchor - pelvis()
		for i in POINT_COUNT:
			_shown[i] = _keep_clear(i, _shown[i] + fix)
	if _sword_loose:
		_turn_blade(delta)
	assert(_shown[MID].is_finite() and _shown[TIP].is_finite(), "布娃娃的位置算壞了")


## 脫手的劍在空中繞著劍身轉，落地就平躺。
func _turn_blade(delta: float) -> void:
	var along := (_points[TIP] - _points[POMMEL]).normalized()
	if minf(_points[TIP].y, _points[POMMEL].y) > 0.15 * _scale:
		_blade = _blade.rotated(along, _blade_spin * delta)
		return
	# 一頭插在地上會慢慢才倒，把高的那頭往外推一把。
	var high := TIP if along.y > 0.0 else POMMEL
	var away := along if high == TIP else -along
	away.y = 0.0
	if _points[high].y > 0.25 * _scale and away.length() > 0.01:
		_velocities[high] += (away.normalized() * 0.4 + Vector3.DOWN) * SWORD_TOPPLE * delta
	var flat := Vector3.UP if _blade.y >= 0.0 else Vector3.DOWN
	_blade = _blade.lerp(flat, 1.0 - exp(-18.0 * delta)).normalized()


func _step(hop: Vector3) -> void:
	var pull := Vector3.DOWN * (config.fly_gravity if _is_led() else config.gravity) * STEP
	var laying := _lay_shifts() if _lay_time >= 0.0 else PackedVector3Array()
	var keep := exp(-(AIR_DRAG + (LAY_DAMP if _lay_time >= 0.0 else 0.0)) * STEP)
	var carried := hop * config.fly_carry if _is_led() else Vector3.ZERO
	if _mode == Mode.PIT:
		_flail()
	for i in POINT_COUNT:
		var velocity := ((_velocities[i] + pull) * keep).limit_length(MAX_SPEED)
		velocity.y = minf(velocity.y, MAX_RISE)
		# 跟著腰走的、往攤平的姿勢挪的，都不算進速度裡，才不會越甩越快。
		_before[i] = _points[i] + carried
		if i < laying.size():
			_before[i] += laying[i]
		_points[i] = _before[i] + velocity * STEP
	for i in ITERATIONS:
		if _mode == Mode.FLY:
			_guide_torso()
		if _is_led():
			_pin_hips(_anchor_before + hop)
		_solve()
		if _lay_time >= 0.0:
			# 往攤平拉的力道大，膝蓋、手肘多擺正一次才不會被拉到反折。
			_limit_joints()
		_collide()
	if _is_led():
		_anchor_before += hop
		_pin_hips(_anchor_before)
	var slide := 1.0 - exp(-config.ground_friction * STEP)
	# 倒地久了越來越懶得動，一定會在限定的時間內停下來。
	var tire := 1.0
	if _mode == Mode.DEAD:
		tire = exp(-SETTLE_DRAG * maxf(_time - config.settle_after, 0.0) * STEP)
	for i in POINT_COUNT:
		var velocity := (_points[i] - _before[i]) / STEP
		velocity.x *= tire
		velocity.z *= tire
		if _mode != Mode.PIT and _points[i].y <= POINT_RADIUS[i] * _scale + 0.01:
			var grip := slide if Vector2(velocity.x, velocity.z).length() > STICK_SPEED else STICK_GRIP
			velocity.x -= velocity.x * grip
			velocity.z -= velocity.z * grip
			velocity.y = minf(velocity.y, 1.0)
		_velocities[i] = velocity
		# _before 留著給畫面內插用，要是上一步真正的位置。
		_before[i] -= carried
		if i < laying.size():
			_before[i] -= laying[i]


func _pin_hips(at: Vector3) -> void:
	var fix := at - (_points[HIP_L] + _points[HIP_R]) * 0.5
	_points[HIP_L] += fix
	_points[HIP_R] += fix


func _solve() -> void:
	for i in STICKS.size():
		var pair := STICKS[i]
		_pull(pair.x, pair.y, _stick_lengths[i] * _scale)
	for i in RANGES.size():
		var a: int = RANGES[i][0]
		var b: int = RANGES[i][1]
		var full := _range_lengths[i] * _scale
		var now := _points[a].distance_to(_points[b])
		var want := clampf(now, full * float(RANGES[i][2]), full * float(RANGES[i][3]))
		if want != now:
			_pull(a, b, want)
	# 攤平時的位置本來就分得開；手壓在肚子另一邊的要讓它穿回來，不然會卡在身體下面。
	for limit: Array in ([] if _lay_time >= 0.0 else KEEP_APART):
		var closest: float = limit[2] * _scale
		if _points[limit[0]].distance_squared_to(_points[limit[1]]) < closest * closest:
			_pull(limit[0], limit[1], closest)
	_pull(TIP, POMMEL, (TIP_OFFSET.y - POMMEL_OFFSET.y) * _scale)
	_limit_joints()


## 擊飛時上半身順著飛的方向往後倒，但不會整個翻過去頭下腳上：這麼短的時間裡翻過去，落地就來不及站好。
func _guide_torso() -> void:
	var rise := smoothstep(0.4, 0.85, _fly_progress)
	var lean := deg_to_rad(config.fly_lean_degrees) * smoothstep(0.0, 0.35, _fly_progress) * lerpf(1.0, FLY_RISE, rise)
	var axis := Vector3.UP * cos(lean) + _fly_direction * sin(lean)
	var waist := _points[MID]
	var chest := (_points[SHOULDER_L] + _points[SHOULDER_R]) * 0.5 - waist
	var angle := chest.angle_to(axis)
	var spare := angle - deg_to_rad(lerpf(FLY_LEAN_SLACK, FLY_RISE_SLACK, rise))
	if spare <= 0.0 or angle > PI - 0.01:
		return
	var turn := Quaternion(chest.cross(axis).normalized(), spare * lerpf(FLY_LEAN_PULL, FLY_RISE_PULL, rise))
	for i: int in [SHOULDER_L, SHOULDER_R, HEAD]:
		_points[i] = waist + turn * (_points[i] - waist)


## 把兩點拉到（推到）指定的距離，輕的動得多。
func _pull(a: int, b: int, length: float) -> void:
	var offset := _points[b] - _points[a]
	var now := offset.length()
	if now < 0.0001:
		offset = Vector3.UP
		now = 1.0
	var total := POINT_WEIGHT[a] + POINT_WEIGHT[b]
	var fix := offset * ((now - length) / now / total)
	_points[a] += fix * POINT_WEIGHT[a]
	_points[b] -= fix * POINT_WEIGHT[b]


func _limit_joints() -> void:
	var pelvis_basis := _pelvis_basis(_points)
	var chest_basis := _chest_basis(_points)
	for side in 2:
		var flip := Vector3(1.0 if side == 0 else -1.0, 1.0, 1.0)
		var hip := HIP_L + side
		var knee := KNEE_L + side * 2
		_limit_cone(hip, knee, pelvis_basis * (LEG_CONE_AXIS * flip).normalized(), deg_to_rad(LEG_CONE_DEGREES))
		var thigh := (_points[knee] - _points[hip]).normalized()
		_limit_hinge(knee, knee + 1, thigh, _carried_front(pelvis_basis, _rest_leg[side], thigh), -1.0, KNEE_SIDE)
		var shoulder := SHOULDER_L + side
		var elbow := ELBOW_L + side * 2
		_limit_cone(shoulder, elbow, chest_basis * (ARM_CONE_AXIS * flip).normalized(), deg_to_rad(ARM_CONE_DEGREES))
		var arm := (_points[elbow] - _points[shoulder]).normalized()
		_limit_hinge(elbow, elbow + 1, arm, _carried_front(chest_basis, _rest_arm[side], arm), 1.0, ELBOW_SIDE)
	if _sword_loose:
		return
	# 握在手上的劍：劍柄跟著手，劍尖不能離開原本握法太遠。
	var held := _limb_basis(_points, ELBOW_R, HAND_R, _arm_pole(_points, chest_basis, 1)) * _sword_in_hand
	_points[POMMEL] = _points[HAND_R] + (_points[POMMEL] - _points[TIP]).normalized() * -POMMEL_OFFSET.y * _scale
	_limit_cone(HAND_R, TIP, held.y, deg_to_rad(SWORD_CONE_DEGREES))
	_pull(HAND_R, TIP, TIP_OFFSET.y * _scale)


## 從 joint 到 tip 的方向不能離 axis 超過 angle。
func _limit_cone(joint: int, tip: int, axis: Vector3, angle: float) -> void:
	var offset := _points[tip] - _points[joint]
	var length := offset.length()
	if length < 0.0001:
		return
	var along := offset.dot(axis) / length
	if along >= cos(angle):
		return
	var aside := offset / length - axis * along
	if aside.length() < 0.0001:
		aside = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP)
	_move_tip(joint, tip, (axis * cos(angle) + aside.normalized() * sin(angle)) * length - offset)


## 膝蓋、手肘：只能往 front × sign 那一側彎，不反折、不彎過頭、不往旁邊歪。
func _limit_hinge(joint: int, tip: int, upper: Vector3, front: Vector3, bend_sign: float, side_limit: float) -> void:
	var offset := _points[tip] - _points[joint]
	var length := offset.length()
	if length < 0.0001:
		return
	var direction := offset / length
	var side := upper.cross(front)
	var along := direction.dot(upper)
	var bend := direction.dot(front) * bend_sign
	var aside := direction.dot(side)
	var folded := along < HINGE_FOLD_COS
	if bend >= -HINGE_BACK and absf(aside) <= side_limit and not folded:
		return
	if along < 0.0 and bend < 0.0:
		# 整個反折過去：從彎的那一側拉回來。
		bend = -bend
	bend = maxf(bend, -HINGE_BACK)
	aside = clampf(aside, -side_limit, side_limit)
	if folded:
		along = HINGE_FOLD_COS
		bend = maxf(bend, sqrt(1.0 - along * along - aside * aside))
	var allowed := (upper * along + front * bend * bend_sign + side * aside).normalized()
	_move_tip(joint, tip, allowed * length - offset)


## 關節限制的修正：大部分動末端，一小部分反推關節，身體才不會憑空得到力。
func _move_tip(joint: int, tip: int, fix: Vector3) -> void:
	_points[tip] += fix * 0.75
	_points[joint] -= fix * 0.25


## 地面、圓牆、木箱。
func _collide() -> void:
	for i in POINT_COUNT:
		var radius := POINT_RADIUS[i] * _scale
		var point := _keep_clear(i, _points[i])
		if _obstacle_normal != Vector3.ZERO:
			var inside := _obstacle_at + radius - point.dot(_obstacle_normal)
			if inside > 0.0:
				point += _obstacle_normal * minf(inside, 0.1)
		_points[i] = point


func _keep_clear(index: int, point: Vector3) -> Vector3:
	var radius := POINT_RADIUS[index] * _scale
	return _keep_in_pit(index, point, radius) if _mode == Mode.PIT else _keep_inside(point, radius)


## 掉洞：洞口上面隨便動；洞口外面的撐在地上，低於地面的不能超出洞壁。往比較近的那一邊推，沉到後面一律往洞裡推。
## 握著的劍在地面上不擋，低於地面就收進洞裡（1.9 公尺長，會直直插進去）；掃過洞緣的那一截材質不會畫。
func _keep_in_pit(index: int, point: Vector3, radius: float) -> Vector3:
	if point.y >= (0.0 if index >= BODY_POINTS else radius):
		return point
	var room := maxf(_pit_half - radius, 0.05)
	var offset := point - _pit_center
	var over := maxf(absf(offset.x), absf(offset.z)) - room
	if over <= 0.0:
		return point
	if radius - point.y < over and _pit_progress < 0.6 and index < BODY_POINTS:
		return Vector3(point.x, radius, point.z)
	return Vector3(_pit_center.x + clampf(offset.x, -room, room), point.y, _pit_center.z + clampf(offset.z, -room, room))


## 掉洞時腰在哪：水平先快後慢滑到坑中心，往下越掉越快。
func _pit_hips() -> Vector3:
	var slide := 1.0 - (1.0 - _pit_progress) * (1.0 - _pit_progress)
	var at := _pit_from.lerp(_pit_center, slide)
	at.y = lerpf(_pit_from.y, -config.pit_depth, pow(_pit_progress, PIT_DROP_POWER))
	return at


## 掉洞時手腳亂揮：四肢末端各照自己的節奏被甩來甩去，整體往上飄（身體掉得比手腳快）。
func _flail() -> void:
	for i in FLAIL_POINTS.size():
		var beat := _time * FLAIL_RATE + i * 1.9
		var swing := Vector3(sin(beat), cos(beat * 0.8) * 0.7 + FLAIL_LIFT, sin(beat * 1.3 + 1.0))
		_velocities[FLAIL_POINTS[i]] += swing * config.pit_flail * STEP


# ---------- 攤平 ----------

## 軀幹碰到地（或太久還沒碰到）就開始往攤平的姿勢拉；仰躺還是趴著看那一刻胸口朝哪。
func _start_laying(delta: float) -> void:
	if _lay_time >= 0.0:
		_lay_time += delta
		return
	if config.lay_rate <= 0.0:
		return
	var touched := _time > LAY_LATEST
	for i: int in [HIP_L, HIP_R, MID, SHOULDER_L, SHOULDER_R, HEAD]:
		touched = touched or (_time > 0.15 and _points[i].y < POINT_RADIUS[i] * _scale + LAY_TOUCH)
	if not touched:
		return
	_lay_time = 0.0
	var facing_up := _chest_basis(_points).z.y + _pelvis_basis(_points).z.y
	_lay_side = 1.0 if facing_up + _random.randf_range(-0.3, 0.3) >= 0.0 else -1.0
	_lay_heading = _fly_heading()
	_pick_lay_spots()


## 頭現在朝哪（水平）；上半身直直立著看不出來，就用上一次的。
func _fly_heading() -> Vector3:
	var along := (_points[SHOULDER_L] + _points[SHOULDER_R] - _points[HIP_L] - _points[HIP_R]) * 0.5
	along.y = 0.0
	return along.normalized() if along.length() > 0.12 * _scale else _lay_heading


## 每次躺的樣子不一樣：手臂、前臂、腿、頭各自挑角度。長度都是原本的長度。
func _pick_lay_spots() -> void:
	var hip := _stick_lengths[0] * 0.5
	var shoulder := _stick_lengths[3] * 0.5
	var waist := sqrt(maxf(_stick_lengths[1] * _stick_lengths[1] - hip * hip, 0.0))
	var chest := waist + sqrt(maxf(_stick_lengths[4] * _stick_lengths[4] - shoulder * shoulder, 0.0))
	var neck := _rest_points[HEAD].distance_to((_rest_points[SHOULDER_L] + _rest_points[SHOULDER_R]) * 0.5) / _build
	_lay_spots.resize(BODY_POINTS)
	_lay_spots[MID] = Vector2(0.0, waist)
	_lay_spots[HEAD] = Vector2(0.0, chest) + Vector2.UP.rotated(deg_to_rad(_random.randf_range(-LAY_HEAD, LAY_HEAD))) * -neck
	for side in 2:
		var flip := 1.0 if side == 0 else -1.0
		_lay_spots[HIP_L + side] = Vector2(hip * flip, 0.0)
		_lay_spots[SHOULDER_L + side] = Vector2(shoulder * flip, chest)
		var arm := deg_to_rad(_random.randf_range(LAY_ARM.x, LAY_ARM.y))
		var fore := arm + deg_to_rad(_random.randf_range(LAY_FORE.x, LAY_FORE.y))
		_lay_spots[ELBOW_L + side * 2] = _lay_spots[SHOULDER_L + side] + Vector2(sin(arm) * flip, -cos(arm)) * _stick_lengths[6 + side * 2]
		_lay_spots[HAND_L + side * 2] = _lay_spots[ELBOW_L + side * 2] + Vector2(sin(fore) * flip, -cos(fore)) * _stick_lengths[7 + side * 2]
		var leg := deg_to_rad(_random.randf_range(LAY_LEG.x, LAY_LEG.y))
		_lay_spots[KNEE_L + side * 2] = _lay_spots[HIP_L + side] + Vector2(sin(leg) * flip, -cos(leg)) * _stick_lengths[10 + side * 2]
		_lay_spots[FOOT_L + side * 2] = _lay_spots[KNEE_L + side * 2] + Vector2(sin(leg) * flip, -cos(leg)) * _stick_lengths[11 + side * 2]


## 這一步每個身體質點往攤平的位置挪多少：身體現在在哪、朝哪就在那裡攤開，慢慢用力，不會跳過去。
func _lay_shifts() -> PackedVector3Array:
	_lay_heading = _lay_heading.slerp(_fly_heading(), 0.05) if _lay_heading.dot(_fly_heading()) > -0.9 else _lay_heading
	var left := _lay_heading.cross(Vector3.UP * _lay_side)
	var middle := (_points[HIP_L] + _points[HIP_R] + _points[SHOULDER_L] + _points[SHOULDER_R]) * 0.25
	var half := (_lay_spots[HIP_L].y + _lay_spots[SHOULDER_L].y) * 0.5
	var goals := PackedVector3Array()
	goals.resize(BODY_POINTS)
	var push := Vector3.ZERO
	for i in BODY_POINTS:
		var spot := _lay_spots[i] - Vector2(0.0, half)
		var goal := Vector3(middle.x, POINT_RADIUS[i] * _scale, middle.z) + (left * spot.x + _lay_heading * spot.y) * _scale
		goals[i] = goal
		# 靠著牆躺：整個人往場內挪，手腳才不會抵著牆折起來。
		var out := _keep_inside(goal, (POINT_RADIUS[i] + LAY_WALL_ROOM) * _scale) - goal
		out.y = 0.0
		if out.length_squared() > push.length_squared():
			push = out
	var strength := 1.0 - exp(-config.lay_rate * smoothstep(0.0, maxf(config.lay_ramp, 0.01), _lay_time) * STEP)
	_lay_gap = 0.0
	for i in BODY_POINTS:
		var left_over := goals[i] + push - _points[i]
		_lay_gap = maxf(_lay_gap, left_over.length())
		goals[i] = left_over * strength
	return goals


## 離地面、圓牆至少 radius 公尺。
static func _keep_inside(point: Vector3, radius: float) -> Vector3:
	var reach := ArenaBounds.radius - radius
	var out := Vector2(point.x, point.z)
	if out.length_squared() > reach * reach:
		out = out.normalized() * reach
	return Vector3(out.x, maxf(point.y, radius), out.y)


## 腰往前進的方向探一下有沒有木箱、方塊牆。
func _find_obstacle(delta: float) -> void:
	_obstacle_normal = Vector3.ZERO
	var center := (_points[HIP_L] + _points[HIP_R]) * 0.5
	var speed := (_velocities[HIP_L] + _velocities[HIP_R]) * 0.5
	speed.y = 0.0
	if speed.length() < 0.3:
		return
	var to := center + speed * delta + speed.normalized() * OBSTACLE_REACH * _scale
	var query := PhysicsRayQueryParameters3D.create(center, to, SlimeCharacter.WALL_LAYER)
	var hit := _skeleton.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	normal.y = 0.0
	if normal.length() > 0.1:
		_obstacle_normal = normal.normalized()
		_obstacle_at = (hit["position"] as Vector3).dot(_obstacle_normal)


func _check_rest(delta: float) -> void:
	var energy := 0.0
	for velocity in _velocities:
		energy += velocity.length_squared() / POINT_COUNT
	# 還在往攤平的姿勢挪也不算停。
	var still := energy < REST_SPEED * REST_SPEED and (_lay_time < 0.0 or _lay_gap < LAY_DONE * _scale)
	_rest_clock = _rest_clock + delta if still else 0.0
	if _rest_clock < REST_TIME and _time < config.max_simulate_time:
		return
	_resting = true
	_rested_at = _time
	_running.erase(self)


# ---------- 質點 → 骨頭 ----------

func _write_pose() -> void:
	_remember_animation()
	var into := _skeleton.global_transform.affine_inverse()
	var local := PackedVector3Array()
	local.resize(POINT_COUNT)
	for i in POINT_COUNT:
		local[i] = into * _shown[i]
	_fit_limbs(local)
	var bases := _bases_from(local)
	for side in (0 if _mode == Mode.PIT else 2):
		bases[B_ANKLE_L + side] = _toe_above_ground(side, bases[B_ANKLE_L + side])
	for i in bases.size():
		bases[i] = bases[i] * _corrections[i]

	var root := _root_inverse.basis
	var turns: Array[Quaternion] = []
	turns.resize(_touched.size())
	turns[B_HIPS] = (root * bases[B_HIPS]).get_rotation_quaternion()
	turns[B_SPINE] = _between(bases[B_HIPS], bases[B_SPINE])
	turns[B_CHEST] = _between(bases[B_SPINE], bases[B_CHEST])
	turns[B_HEAD] = _between(bases[B_CHEST], bases[B_HEAD])
	for side in 2:
		var arm := B_ARM_L + side * 2
		turns[B_COLLAR_L + side] = _between(bases[B_CHEST], bases[B_COLLAR_L + side])
		turns[arm] = _between(bases[B_COLLAR_L + side], bases[arm])
		turns[arm + 1] = _between(bases[arm], bases[arm + 1])
		var leg := B_LEG_L + side * 2
		turns[leg] = _between(bases[B_HIPS], bases[leg])
		turns[leg + 1] = _between(bases[leg], bases[leg + 1])
		turns[B_ANKLE_L + side] = _between(bases[leg + 1], bases[B_ANKLE_L + side])
		turns[B_CLOTH_F + side] = _between(bases[B_HIPS], bases[B_CLOTH_F + side])
	# 腰的骨頭在兩個髖關節連線的上面一點。
	var hips := (local[HIP_L] + local[HIP_R]) * 0.5 + _pelvis_basis(local) * _hips_above_joints
	for i in B_SWORD:
		_put_rotation(i, _held[i].slerp(turns[i], _weight))
	_put_hips(_held_hips.lerp(_root_inverse * hips, _weight))
	if _weight < 1.0:
		# 還在從原本的動作混過來：兩邊的腳都在地面上，混出來的不一定。
		_keep_pose_clear()
	_write_sword(local, bases[B_SWORD])


## 落地、擠在牆邊那幾步，關節兩頭的質點會被壓得比手腳短（或拉得比手腳長），骨頭卻不會變長變短，
## 照質點的方向擺，手腳就伸到地下、牆外，膝蓋也會被壓成反折。這裡手掌、腳踝留在原位，照骨頭真正的長度重新擺膝蓋、手肘。
func _fit_limbs(points: PackedVector3Array) -> void:
	var pelvis_basis := _pelvis_basis(points)
	var chest_basis := _chest_basis(points)
	var middle := (points[HIP_L] + points[HIP_R]) * 0.5
	var chest := middle + pelvis_basis * _joints_to_spine + pelvis_basis.slerp(chest_basis, 0.5) * _spine_to_chest
	for side in 2:
		points[HIP_L + side] = middle + pelvis_basis.x * _stick_lengths[0] * _build * (0.5 if side == 0 else -0.5)
		_fit_limb(points, HIP_L + side, KNEE_L + side * 2, 10 + side * 2, _limb_front(points, HIP_L + side, KNEE_L + side * 2, pelvis_basis, _rest_leg[side]))
		# 骨頭的肩膀跟質點的肩膀差一點點。胸口的方向要看肩膀的質點，所以不動肩膀，改把整隻手（含握著的劍）挪過去。
		var shift := points[SHOULDER_L + side] - (chest + chest_basis * _chest_to_shoulder[side])
		var elbow := ELBOW_L + side * 2
		points[elbow] += shift
		points[elbow + 1] += shift
		if side == 1 and not _sword_loose:
			points[TIP] += shift
		_fit_limb(points, SHOULDER_L + side, elbow, 6 + side * 2, -_limb_front(points, SHOULDER_L + side, elbow, chest_basis, _rest_arm[side]))


## 整隻手（腳）從靜止方向轉到現在的方向，身體的正面跟著轉到哪。
func _limb_front(points: PackedVector3Array, root: int, joint: int, body: Basis, rest: Vector3) -> Vector3:
	return _carried_front(body, rest, (points[joint + 1] - points[root]).normalized())


## 一隻手（腳）：root 與末端不動，中間的關節照原本彎的方向擺。stick 是上半截在 STICKS 的編號，bent 是正常往哪邊彎。
func _fit_limb(points: PackedVector3Array, root: int, joint: int, stick: int, bent: Vector3) -> void:
	var upper := _stick_lengths[stick] * _build
	var lower := _stick_lengths[stick + 1] * _build
	var offset := points[joint + 1] - points[root]
	var reach := clampf(offset.length(), absf(upper - lower) + 0.01, upper + lower - 0.001)
	var along := offset.normalized()
	var is_arm := root == SHOULDER_L or root == SHOULDER_R
	var pole := points[joint] - points[root]
	pole -= along * pole.dot(along)
	if not is_arm:
		# 膝蓋只能在前面；手肘可以繞著轉，照原本的就好。
		pole += bent * maxf(-pole.dot(bent), 0.0)
	if pole.length_squared() < 0.000001:
		pole = bent
	var ahead := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var aside := sqrt(maxf(upper * upper - ahead * ahead, 0.0))
	var middle := points[root] + along * ahead
	points[joint] = middle + pole.normalized() * aside
	points[joint + 1] = points[root] + along * reach
	if not is_arm:
		return
	# 手肘頂到地下、牆外就繞著肩膀到手掌的連線轉到旁邊去。
	var at := _skeleton.global_transform
	var seen := at * points[joint]
	var clear := _keep_clear(joint, seen)
	if clear.is_equal_approx(seen):
		return
	pole = at.affine_inverse() * clear - points[root]
	pole -= along * pole.dot(along)
	if pole.length_squared() > 0.000001:
		points[joint] = middle + pole.normalized() * aside


## 腳尖會戳進沙裡的話，把腳踝往上扳到剛好貼地。
func _toe_above_ground(side: int, foot: Basis) -> Basis:
	var up := (_skeleton.global_transform.basis.inverse() * Vector3.UP).normalized()
	var toe := foot * _rest_toe[side]
	var room := (TOE_CLEARANCE - _shown[FOOT_L + side * 2].y / _scale) * _build
	var rise := toe.dot(up)
	if rise >= room:
		return foot
	var length := toe.length()
	var axis := toe.cross(up)
	if axis.length() < 0.0001:
		axis = foot.x
	var angle := asin(clampf(room / length, -1.0, 1.0)) - asin(clampf(rise / length, -1.0, 1.0))
	return Basis(axis.normalized(), angle) * foot


func _write_sword(local: PackedVector3Array, blade: Basis) -> void:
	var hand := _skeleton.get_bone_global_pose(_hand)
	var turn := (hand.basis.inverse() * blade).get_rotation_quaternion()
	_put_rotation(B_SWORD, _held[B_SWORD].slerp(turn, _weight))
	if not _sword_loose:
		_skeleton.set_bone_pose_position(_handslot, _animated_slot.origin)
		return
	var grip := local[POMMEL].lerp(local[TIP], -POMMEL_OFFSET.y / (TIP_OFFSET.y - POMMEL_OFFSET.y))
	_skeleton.set_bone_pose_position(_handslot, _animated_slot.origin.lerp(hand.affine_inverse() * grip, _weight))


## 照質點擺出每根骨頭的方向（還沒乘上各骨頭自己的軸）。跟 BONES 同樣順序，最後一個是大劍。
func _bases_from(points: PackedVector3Array) -> Array[Basis]:
	var pelvis_basis := _pelvis_basis(points)
	var chest_basis := _chest_basis(points)
	var bases: Array[Basis] = []
	bases.resize(BONES.size() + 1)
	bases[B_HIPS] = pelvis_basis
	bases[B_CHEST] = chest_basis
	bases[B_SPINE] = pelvis_basis.slerp(chest_basis, 0.5)
	bases[B_HEAD] = _frame(points[HEAD] - (points[SHOULDER_L] + points[SHOULDER_R]) * 0.5, chest_basis.z)
	for side in 2:
		var elbow := ELBOW_L + side * 2
		var arm_pole := _arm_pole(points, chest_basis, side)
		bases[B_ARM_L + side * 2] = _frame(points[elbow] - points[SHOULDER_L + side], arm_pole)
		bases[B_FORE_L + side * 2] = _limb_basis(points, elbow, elbow + 1, arm_pole)
		var knee := KNEE_L + side * 2
		var thigh := (points[knee] - points[HIP_L + side]).normalized()
		var shin := points[knee + 1] - points[knee]
		var leg_pole := _carried_front(pelvis_basis, _rest_leg[side], thigh) * 0.3 - (shin - thigh * shin.dot(thigh))
		bases[B_LEG_L + side * 2] = _frame(thigh, leg_pole)
		bases[B_SHIN_L + side * 2] = _limb_basis(points, knee, knee + 1, leg_pole, thigh)
		bases[B_ANKLE_L + side] = bases[B_SHIN_L + side * 2]
	# 前後腰布不算物理，順著兩條大腿的方向垂。
	var legs := bases[B_LEG_L].y + bases[B_LEG_R].y
	bases[B_CLOTH_F] = _frame(legs, bases[B_LEG_L].z + bases[B_LEG_R].z)
	bases[B_CLOTH_B] = bases[B_CLOTH_F]
	# 鎖骨不會動，跟著胸口。
	bases[B_COLLAR_L] = chest_basis
	bases[B_COLLAR_R] = chest_basis
	if _sword_loose:
		bases[B_SWORD] = _frame(points[TIP] - points[POMMEL], _skeleton.global_transform.basis.inverse() * _blade)
	else:
		var held := bases[B_FORE_R] * _sword_in_hand
		bases[B_SWORD] = _frame(points[TIP] - points[HAND_R], held.z)
	return bases


## 手肘往哪邊彎：照現在實際彎的方向，幾乎打直時就照胸口的前面。
func _arm_pole(points: PackedVector3Array, chest_basis: Basis, side: int) -> Vector3:
	var elbow := ELBOW_L + side * 2
	var arm := (points[elbow] - points[SHOULDER_L + side]).normalized()
	var fore := points[elbow + 1] - points[elbow]
	return _carried_front(chest_basis, _rest_arm[side], arm) * 0.3 + (fore - arm * fore.dot(arm))


## 前臂、小腿：順著上一節的彎曲面轉過去，不會自己扭。
func _limb_basis(points: PackedVector3Array, joint: int, tip: int, pole: Vector3, upper := Vector3.ZERO) -> Basis:
	var direction := (points[tip] - points[joint]).normalized()
	if upper == Vector3.ZERO:
		upper = (points[joint] - points[SHOULDER_L if joint == ELBOW_L else SHOULDER_R]).normalized()
	var flat := (pole - upper * pole.dot(upper)).normalized()
	return _frame(direction, Quaternion(upper, direction) * flat)


## 大腿（上臂）從靜止方向轉到 now 時，身體的正面跟著轉到哪。
func _carried_front(body: Basis, rest: Vector3, now: Vector3) -> Vector3:
	var front := Quaternion((body * rest).normalized(), now) * body.z
	return (front - now * front.dot(now)).normalized()


## 兩個髖關節、腰中間 → 骨盆的方向（X 左、Y 上、Z 前）。
func _pelvis_basis(points: PackedVector3Array) -> Basis:
	return _body_basis(points[HIP_L] - points[HIP_R], points[MID] - (points[HIP_L] + points[HIP_R]) * 0.5)


func _chest_basis(points: PackedVector3Array) -> Basis:
	return _body_basis(points[SHOULDER_L] - points[SHOULDER_R], (points[SHOULDER_L] + points[SHOULDER_R]) * 0.5 - points[MID])


static func _body_basis(left: Vector3, up: Vector3) -> Basis:
	var x := left.normalized()
	var y := (up - x * up.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## Y 對準 direction、Z 盡量朝 pole。
static func _frame(direction: Vector3, pole: Vector3) -> Basis:
	var y := direction.normalized()
	var z := pole - y * pole.dot(y)
	if z.length_squared() < 0.000001:
		z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP)
	z = z.normalized()
	return Basis(y.cross(z), y, z)


static func _between(parent: Basis, child: Basis) -> Quaternion:
	return (parent.inverse() * child).get_rotation_quaternion()


## 混進布娃娃、混回站姿的途中腳或手低於地面、伸到牆外：整個人抬高一點、往場內挪一點。
func _keep_pose_clear() -> void:
	if _character.pit_death:
		return
	var at := _skeleton.global_transform
	var sunk := 0.0
	var fix := Vector3.ZERO
	for i in BODY_POINTS + _toes.size():
		var is_toe := i >= BODY_POINTS
		var point := at * _skeleton.get_bone_global_pose(_toes[i - BODY_POINTS] if is_toe else _point_bones[i]).origin
		sunk = minf(sunk, point.y + (0.04 if is_toe else -0.06) * _scale)
		var out := Vector3(point.x, 0.0, point.z)
		var over := out.length() - ArenaBounds.radius - POSE_WALL_SLACK
		if over > fix.length():
			fix = out.normalized() * -over
	fix.y = -sunk
	if fix != Vector3.ZERO:
		_put_hips(_shown_hips + _root_inverse.basis * (at.basis.inverse() * fix))


# ---------- 輕推 ----------

func _step_springs(delta: float) -> void:
	if _torso == Vector2.ZERO and _torso_velocity == Vector2.ZERO:
		return
	var fade := exp(-_spring_rate * delta)
	var pull := _torso_velocity + _torso * _spring_rate
	_torso = (_torso + pull * delta) * fade
	_torso_velocity = (_torso_velocity - pull * _spring_rate * delta) * fade
	# 頭與手臂慢半拍，像被甩出去。
	var slow := _spring_rate * 0.8
	fade = exp(-slow * delta)
	pull = _whip_velocity + _whip * slow
	_whip = (_whip + pull * delta) * fade
	_whip_velocity = (_whip_velocity - pull * slow * delta) * fade
	if _torso.length() + _whip.length() < 0.002 and _torso_velocity.length() < 0.05:
		_torso = Vector2.ZERO
		_torso_velocity = Vector2.ZERO
		_whip = Vector2.ZERO
		_whip_velocity = Vector2.ZERO


func _apply_springs() -> void:
	if _torso == Vector2.ZERO and _whip == Vector2.ZERO:
		return
	_remember_animation()
	_lean(B_SPINE, _torso * 0.45)
	_lean(B_CHEST, _torso * 0.55)
	_lean(B_HEAD, _whip * 0.6)
	_lean(B_ARM_L, _whip * 0.5)
	_lean(B_ARM_R, _whip * 0.35)


## 把一根骨頭往世界方向 tilt（x、z，長度是弧度）歪過去。
func _lean(index: int, tilt: Vector2) -> void:
	if tilt.length() < 0.0005:
		return
	var parent := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_bones[index]))).basis
	var axis := (parent.inverse() * Vector3.UP.cross(Vector3(tilt.x, 0.0, tilt.y))).normalized()
	_put_rotation(index, Quaternion(axis, tilt.length()) * _animated[index])


# ---------- 骨架 ----------

func _remember_animation() -> void:
	_dirty = true
	for i in _touched.size():
		_animated[i] = _skeleton.get_bone_pose_rotation(_touched[i])
	_animated_hips = _skeleton.get_bone_pose_position(_bones[B_HIPS])
	_animated_slot = _skeleton.get_bone_pose(_handslot)


func _put_rotation(index: int, turn: Quaternion) -> void:
	_shown_rotations[index] = turn
	_skeleton.set_bone_pose_rotation(_touched[index], turn)


func _put_hips(at: Vector3) -> void:
	_shown_hips = at
	_skeleton.set_bone_pose_position(_bones[B_HIPS], at)


func _find(bone: StringName) -> int:
	var index := _skeleton.find_bone(bone)
	assert(index >= 0, "大劍客模型少了骨頭 %s" % bone)
	return index


static func _point_offset(point: int) -> Vector3:
	match point:
		HEAD:
			return HEAD_OFFSET
		TIP:
			return TIP_OFFSET
		POMMEL:
			return POMMEL_OFFSET
	return Vector3.ZERO


## 從靜止姿勢量出每段多長、每根骨頭自己的軸跟質點方向差多少。
func _measure_rest_pose() -> void:
	_build = _skeleton.get_bone_global_rest(_point_bones[HIP_L]).origin.y / PLAIN_HIP_HEIGHT
	for i in POINT_COUNT:
		_rest_points.append(_skeleton.get_bone_global_rest(_point_bones[i]) * (_point_offset(i) * _build))
	for pair in STICKS:
		_stick_lengths.append(_rest_points[pair.x].distance_to(_rest_points[pair.y]) / _build)
	for limit in RANGES:
		_range_lengths.append(_rest_points[limit[0]].distance_to(_rest_points[limit[1]]) / _build)
	var pelvis_basis := _pelvis_basis(_rest_points)
	var chest_basis := _chest_basis(_rest_points)
	for side in 2:
		_rest_leg.append(pelvis_basis.inverse() * (_rest_points[KNEE_L + side * 2] - _rest_points[HIP_L + side]).normalized())
		_rest_arm.append(chest_basis.inverse() * (_rest_points[ELBOW_L + side * 2] - _rest_points[SHOULDER_L + side]).normalized())
	var fore := _limb_basis(_rest_points, ELBOW_R, HAND_R, _arm_pole(_rest_points, chest_basis, 1))
	_sword_in_hand = fore.inverse() * _skeleton.get_bone_global_rest(_handslot).basis.orthonormalized()
	var bases := _bases_from(_rest_points)
	for side in 2:
		var toe := _skeleton.get_bone_global_rest(_find([&"toes.l", &"toes.r"][side])).origin
		_rest_toe.append(bases[B_SHIN_L + side * 2].inverse() * (toe - _rest_points[FOOT_L + side * 2]))
	for i in _touched.size():
		_corrections.append(bases[i].inverse() * _skeleton.get_bone_global_rest(_touched[i]).basis.orthonormalized())
	var joints := (_rest_points[HIP_L] + _rest_points[HIP_R]) * 0.5
	_hip_height = joints.y / _build
	_hips_above_joints = pelvis_basis.inverse() * (_skeleton.get_bone_global_rest(_bones[B_HIPS]).origin - joints)
	var spine := _skeleton.get_bone_global_rest(_bones[B_SPINE]).origin
	var chest := _skeleton.get_bone_global_rest(_bones[B_CHEST]).origin
	_joints_to_spine = pelvis_basis.inverse() * (spine - joints)
	_spine_to_chest = pelvis_basis.slerp(chest_basis, 0.5).inverse() * (chest - spine)
	for side in 2:
		_chest_to_shoulder.append(chest_basis.inverse() * (_rest_points[SHOULDER_L + side] - chest))
	_root_inverse = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(_bones[B_HIPS])).affine_inverse()
	_shown_rotations.resize(_touched.size())
