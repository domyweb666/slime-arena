extends "res://design/體型定案-1228/final_gear.gd"
## 三個體型的擺拍角色：自己的素體、自己的零件，動作一樣跟著 hero.glb 走，再照體型修三件事：
## 手臂繞開肚子、左手放在自己身體旁邊、腳底貼地。數字都在 角色表.json。

const HERE := "res://design/體型定案-1228/"
const BULL := "res://assets/foes/bull.glb"
static var table := {}
## 武器砸在地上的動作：[開始轉正, 砸到, 開始收, 收完]（秒）。中間這段手和武器照角色面向擺，不跟著上半身扭。
const PLANT := {&"leap_slam": [0.0, 0.1, 0.42, 0.6], &"attack_3": [0.2, 0.333, 0.467, 0.667]}

var look := {}
var _gap := Vector3.ZERO
var _seat := 0.0
var _phase := 0.0
var _snort: Node3D
var _weapon := {}
var _hull := {}
var _at := 0.0
## 手臂離肚子多遠（1＝剛好貼著），檢查用。
var margin := 9.0


func wear(who: String) -> void:
	if table.is_empty():
		table = JSON.parse_string(FileAccess.get_file_as_string(HERE + "角色表.json"))
	look = table[who]
	set_up(HERE + String(look["素體"]))
	(hero.find_child("Sword", true, false) as MeshInstance3D).visible = false
	if _meshes.is_empty():
		_load_gear()
	var c: Array = look["隊伍色"]
	var paint := GladiatorVisual.team_material(Color(c[0], c[1], c[2]))
	var spot: Array = look["左手放"]
	_left = Vector3(spot[0], spot[1], spot[2])
	_both = false
	_borrow_bull_clips()
	var keys: Dictionary = look["手勢"]
	look["手勢"] = {}
	pose(&"idle", 0.3)
	look["手勢"] = keys
	for piece: String in look["零件"]:
		var one := piece.replace("@", "_")
		_hang(one, StringName(String(look["零件"][piece]["骨"])), paint)
		if one == "bull_snort":
			_snort = body.find_child(one, true, false)
	if not String(look["右手"]).is_empty():
		_hang(look["右手"], RIGHT, paint)
		_weapon["Right"] = body.get_child(body.get_child_count() - 1).get_child(0)
	if not String(look["左手"]).is_empty():
		_hang_left(look["左手"], paint)
		_weapon["Left"] = body.get_child(body.get_child_count() - 1).get_child(0)
	scale = Vector3.ONE * float(look["大小"])
	print("[shape] %s 身體 %d 面 零件 %d 面" % [who, _count(_flesh().mesh), _faces])


func _count(mesh: Mesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _flesh() -> MeshInstance3D:
	return body.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.skin != null and not m.name in _meshes)[0]


## 左手的刀＝右手那把照身體中線鏡射過去。
func _hang_left(mesh: String, paint: Material) -> void:
	_hang(mesh, RIGHT, paint)
	var piece := body.get_child(body.get_child_count() - 1).get_child(0) as MeshInstance3D
	var flip := Basis.from_scale(Vector3(1, 1, -1))
	var held := _rest("RightHand") * piece.transform
	var other := Transform3D(flip * held.basis * flip, flip * held.origin)
	var holder := piece.get_parent() as BoneAttachment3D
	holder.bone_idx = _names["LeftHand"]
	piece.transform = _rest("LeftHand").affine_inverse() * other


## 瘋牛在遊戲裡不跳斬、只衝撞：把舊模型的衝撞三段借過來。
func _borrow_bull_clips() -> void:
	var from := (load(BULL) as PackedScene).instantiate() as Node3D
	var rig := from.get_node(RIG) as Skeleton3D
	var shrink := _old_rest("hips").origin.y / rig.get_bone_global_rest(rig.find_bone("hips")).origin.y
	var library := AnimationLibrary.new()
	for clip: StringName in [&"bull_ready", &"bull_charge", &"bull_crash"]:
		var one := (from.get_node(^"AnimationPlayer") as AnimationPlayer).get_animation(clip).duplicate(true) as Animation
		for t in range(one.get_track_count() - 1, -1, -1):
			if one.track_get_type(t) == Animation.TYPE_POSITION_3D:
				if String(one.track_get_path(t)).ends_with(":hips"):
					for k in one.track_get_key_count(t):
						one.track_set_key_value(t, k, one.track_get_key_value(t, k) * shrink)
				else:
					one.remove_track(t)
			elif one.track_get_type(t) == Animation.TYPE_SCALE_3D:
				one.remove_track(t)
		library.add_animation(clip, one)
	player.add_animation_library(&"bull", library)
	from.free()


func pose(clip: StringName, at: float) -> void:
	var full := StringName("bull/" + clip) if String(clip).begins_with("bull_") else clip
	_at = at
	_phase = sin(TAU * at / player.get_animation(full).length)
	super(full, at)
	_clip = clip
	_ground()
	for side: String in _weapon:
		_off_floor(side)
	_wag()
	if _snort != null:
		_snort.visible = clip in [&"bull_ready", &"bull_charge"]


## 武器最低點離地幾公尺，檢查用。
func weapon_low(side: String) -> float:
	var low := 9.0
	for v in weapon_points(side):
		low = minf(low, v.y)
	return low


## 武器每個點現在在哪（角色自己的方向，公尺），檢查與取景用。
func weapon_points(side: String) -> PackedVector3Array:
	var piece := _weapon[side] as MeshInstance3D
	var hold := Transform3D(TURN.scaled(Vector3.ONE * SIZE * scale.x), Vector3(0, _seat * SIZE * scale.x, 0)) * _pose_of(side + "Hand") * piece.transform
	return hold * (piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)


## 武器砸在地上的程度，0～1。角色表沒寫這段手勢就不管。
func _planted() -> float:
	if not PLANT.has(_clip) or not (look["手勢"] as Dictionary).has(String(_clip)):
		return 0.0
	var t: Array = PLANT[_clip]
	return clampf(inverse_lerp(t[0], t[1], _at), 0.0, 1.0) - clampf(inverse_lerp(t[2], t[3], _at), 0.0, 1.0)


## 砸地時上半身扭得很多，跟著它轉武器會掃到旁邊去：改照角色面向。
func _upright() -> Transform3D:
	var stand := super()
	var free := 1.0 - _planted()
	if free >= 1.0:
		return stand
	var chest := _pose_of("Spine2") * _rest("Spine2").affine_inverse()
	var lean := (TURN * chest.basis * TURN.inverse()).orthonormalized()
	var front := lean * Vector3.BACK
	stand.basis = TURN.inverse() * Basis(Vector3.UP, atan2(front.x, front.z) * free).slerp(lean, 0.3 * free)
	return stand


## 砸地時武器繞著柄轉到固定的面：0＝槌面、斧刃正對地上，角度越大越往外躺，俯角下看得到越寬的刃。
func _turn_edge(side: String) -> void:
	var tilt := deg_to_rad(float(look.get("砸地翻", 0.0)))
	var hand := _pose_of(side + "Hand")
	var hold := (hand.basis * (_weapon[side] as Node3D).transform.basis).orthonormalized()
	var want := TURN.inverse() * Vector3(sin(tilt) * (1.0 if side == "Left" else -1.0), -cos(tilt), 0)
	want = (want - hold.y * want.dot(hold.y)).normalized()
	# 兩面都一樣，挑近的那面轉。
	var turn := wrapf(hold.x.signed_angle_to(want, hold.y), -PI * 0.5, PI * 0.5)
	hand.basis = Basis(hold.y, turn * _planted()) * hand.basis
	body.set_bone_global_pose(_names[side + "Hand"], hand)


## 尾巴自己甩：待機慢慢擺，跑步甩得快，空中往上翹、落地往上彈。照動作的時間算，循環的動作頭尾接得起來。
func _wag() -> void:
	if not _names.has("Tail1"):
		return
	var side: float = {&"idle": 10.0, &"run": 22.0, &"victory": 20.0}.get(_clip, 5.0)
	var up: float = {&"run": 14.0, &"leap_start": -8.0, &"leap_air": 30.0, &"leap_slam": 34.0, &"hit": 24.0, &"victory": 22.0, &"death": 10.0}.get(_clip, 0.0)
	var turn := TAU * _at / player.get_animation(_clip).length * (2.0 if _clip == &"victory" else 1.0)
	for i in 3:
		var bone := "Tail%d" % (i + 1)
		var at := _pose_of(bone)
		var swing := deg_to_rad(side) * sin(turn - 0.9 * i)
		var lift := deg_to_rad(up * (0.55 if i == 0 else 0.35) + 5.0 * sin(turn + 1.2 - 0.9 * i))
		at.basis = Basis(Vector3.UP, swing) * Basis(Vector3.BACK, -lift) * at.basis
		body.set_bone_global_pose(_names[bone], at)


## 腳底最低的一點，跟原本主角同一格的高度一樣（照腿長比例）。
func _ground() -> void:
	var model := body.get_parent() as Node3D
	while model.get_parent() != self:
		model = model.get_parent() as Node3D
	var low := 9.0
	var want := 9.0
	for side: String in ["Left", "Right"]:
		var s := side[0].to_lower()
		for pair: Array in [["Foot", "Foot", "foot.", "foot."], ["ToeBase", "ToeBase", "toes.", "toes."], ["Foot", "ToeBase", "foot.", "toes."], ["ToeBase", "Toe_End", "toes.", "toes."]]:
			var at := _rest(side + pair[1]).origin
			at.y = 0.0
			low = minf(low, (_pose_of(side + pair[0]) * _rest(side + pair[0]).affine_inverse() * at).y)
			var old := _old_rest(pair[3] + s).origin
			old.y = 0.0
			var i := bones.find_bone(pair[2] + s)
			want = minf(want, (bones.get_bone_global_pose(i) * bones.get_bone_global_rest(i).affine_inverse() * old).y / SIZE)
	var ratio := _rest("LeftUpLeg").origin.y * SIZE / _old_rest("upperleg.l").origin.y
	_seat = maxf(want, 0.0) * ratio - low
	model.position.y = _seat * SIZE


## 兩隻腳各自最低的一點離地幾公尺，檢查用。
func soles() -> Vector2:
	var out := []
	for side: String in ["Left", "Right"]:
		var low := 9.0
		for pair: Array in [["Foot", "Foot"], ["ToeBase", "ToeBase"], ["ToeBase", "Toe_End"]]:
			var at := _rest(side + pair[1]).origin
			at.y = 0.0
			low = minf(low, (_pose_of(side + pair[0]) * _rest(side + pair[0]).affine_inverse() * at).y)
		out.append((low + _seat) * SIZE * scale.x)
	return Vector2(out[0], out[1])


func _reach_left(target: Vector3) -> void:
	var up: Array = look["抬頭"]
	var lift := 0.3 if _clip == &"victory" else 1.0
	if _clip == &"hit":
		# 被打本來就仰頭，再抬就看不到臉。
		lift = 0.2 if motion == "原本" else -1.0
	_lift("Neck", up[0] * lift)
	_lift("Head", up[1] * lift)
	var keys: Dictionary = look["手勢"]
	var stand := _upright()
	if _clip == &"death":
		stand.basis = TURN.inverse() * (TURN * _pose_of("Spine2").basis * _rest("Spine2").basis.inverse() * TURN.inverse()).orthonormalized()
	var swing := Vector3(0, 0, float(look["甩手"]) * _phase) if _clip == &"run" else Vector3.ZERO
	var chest := TURN * _rest("Spine2").origin
	if keys.has(String(_clip)):
		var now := _key(keys[String(_clip)])
		_two_bones("Right", stand * (now[0] - swing + chest - CHEST))
		_point("Right", stand.basis * now[1])
		if not String(look["左手"]).is_empty():
			var flip := Vector3(-1, 1, 1)
			_two_bones("Left", stand * (now[0] * flip + swing + chest - CHEST))
			_point("Left", stand.basis * (now[1] * flip))
	else:
		var open: float = look["右臂張開"]
		var arm := _pose_of("RightArm")
		arm.basis = TURN.inverse() * Basis(Vector3.UP, deg_to_rad(-open)) * TURN * arm.basis
		body.set_bone_global_pose(_names["RightArm"], arm)
	if String(look["左手"]).is_empty() or not keys.has(String(_clip)):
		var spot := _left - chest
		if keys.has(String(_clip) + "_左"):
			spot = _key(keys[String(_clip) + "_左"])[0]
		_two_bones("Left", stand * (spot + swing + chest - CHEST))
	if look.has("肚子"):
		_clear("Right", -1.0)
		_clear("Left", 1.0)
		# 手臂抬開之後，武器再轉回原本要指的方向。
		if keys.has(String(_clip)):
			_point("Right", stand.basis * _key(keys[String(_clip)])[1])


## 手勢表：[秒, 手的位置（對胸口）, 武器朝向]，中間的時間內插。
func _key(rows: Array) -> Array:
	var before: Array = rows[0]
	var after: Array = rows[0]
	for row: Array in rows:
		after = row
		if float(row[0]) >= _at:
			break
		before = row
	var k := 0.0 if after == before else clampf(inverse_lerp(float(before[0]), float(after[0]), _at), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var out := []
	for i in [1, 4]:
		var a := Vector3(before[i], before[i + 1], before[i + 2]) if before.size() > i else Vector3.UP
		var b := Vector3(after[i], after[i + 1], after[i + 2]) if after.size() > i else Vector3.UP
		out.append(a.lerp(b, k))
	return [out[0], (out[1] as Vector3).normalized()]


## 手腕把武器轉到指定方向。
func _point(side: String, way: Vector3) -> void:
	var piece := _weapon.get(side) as Node3D
	if piece == null:
		return
	var hand := _pose_of(side + "Hand")
	var now := (hand.basis * piece.transform.basis * Vector3.UP).normalized()
	hand.basis = Basis(Quaternion(now, way.normalized())) * hand.basis
	body.set_bone_global_pose(_names[side + "Hand"], hand)


## 武器不准插進地裡：最低點低於地面，就把武器繞著拳頭往上抬，抬到貼地為止。拳頭太低時先把手抬高。
func _off_floor(side: String) -> void:
	var piece := _weapon[side] as MeshInstance3D
	if not _hull.has(side):
		var points := piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var few := {}
		for v in points:
			few[v.snapped(Vector3.ONE * 0.03)] = true
		_hull[side] = few.keys()
	var floor_y := -_seat
	var fist := _grip(side)
	var least := floor_y + float(look.get("拳頭離地", 0.1))
	if fist.y < least and _clip != &"death":
		var way := (_pose_of(side + "Hand").basis * piece.transform.basis * Vector3.UP).normalized()
		_two_bones(side, Vector3(fist.x, least, fist.z))
		_point(side, way)
	# 砸地時身體壓太低，武器會指向自己背後：改成往正前方砸。
	var front := _upright().basis * Vector3.BACK
	front.y = 0.0
	front = front.normalized()
	var aim := (_pose_of(side + "Hand").basis * piece.transform.basis * Vector3.UP).normalized()
	if _planted() > 0.0:
		if aim.y < 0.2 and aim.dot(front) < 0.6:
			_point(side, (front + Vector3.DOWN * 0.45).normalized())
		_turn_edge(side)
	for step in 90:
		var hand := _pose_of(side + "Hand")
		var hold := hand * piece.transform
		var low := 9.0
		for v: Vector3 in _hull[side]:
			low = minf(low, (hold * v).y)
		if low >= floor_y - 0.008:
			return
		var axis := (hold.basis * Vector3.UP).cross(Vector3.UP)
		if axis.length() < 0.01:
			return
		hand.basis = Basis(axis.normalized(), deg_to_rad(2.0)) * hand.basis
		body.set_bone_global_pose(_names[side + "Hand"], hand)


## 手伸到定點，前臂不打轉。
func _two_bones(side: String, target: Vector3) -> void:
	var arm: int = _names[side + "Arm"]
	var fore: int = _names[side + "ForeArm"]
	var hand: int = _names[side + "Hand"]
	# 從站姿的手臂開始轉，每一格都一樣，前臂不會自己打轉。
	for bone: int in [arm, fore, hand]:
		body.reset_bone_pose(bone)
	var s := _pose_of(side + "Arm").origin
	var e := _pose_of(side + "ForeArm").origin
	var h := _pose_of(side + "Hand").origin
	var upper := s.distance_to(e)
	var lower := e.distance_to(h)
	var fist := (_grip(side) - h).length()
	var way := target - s
	var reach := clampf(way.length() - fist * 0.8, absf(upper - lower) + 0.001, (upper + lower) * 0.985)
	way = way.normalized()
	# 手肘朝外、朝後、朝下。
	var out := _upright().basis * Vector3(0.75 if side == "Left" else -0.75, -0.25, -0.6)
	var pole := (out - way * out.dot(way)).normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var elbow := s + way * along + pole * sqrt(maxf(upper * upper - along * along, 0.0))
	_swing(arm, e - s, elbow - s)
	_swing(fore, _pose_of(side + "Hand").origin - _pose_of(side + "ForeArm").origin, s + way * reach - elbow)


## 手臂碰到肚子就往外抬，抬到離開為止。
func _clear(side: String, way: float) -> void:
	var b: Array = look["肚子"]
	var fat: float = look["臂粗"]
	var spine := _rest("Spine").origin
	var middle := spine + TURN.inverse() * Vector3(b[0], b[2], -b[1])
	var move := _pose_of("Spine") * _rest("Spine").affine_inverse()
	var inv := move.affine_inverse()
	var r := Vector3(b[4] + fat, b[5] + fat, b[3] + fat)
	var forward := (move.basis * Vector3.RIGHT).normalized()
	margin = 9.0
	for step in 40:
		var e := _pose_of(side + "ForeArm").origin
		var h := _grip(side)
		var worst := 9.0
		for k in 5:
			var p := inv * e.lerp(h, k * 0.25 + 0.0) - middle
			worst = minf(worst, (p / r).length())
		margin = worst
		if worst >= 1.0:
			return
		var arm := _pose_of(side + "Arm")
		# 模型面向 +X、左手邊是 -Z：左手往外抬＝繞前方軸轉。
		arm.basis = Basis(forward, deg_to_rad(3.0 * way)) * arm.basis
		body.set_bone_global_pose(_names[side + "Arm"], arm)


func _load_gear() -> void:
	super()
	var path := ProjectSettings.globalize_path(HERE + "零件.glb")
	if not FileAccess.file_exists(path):
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(path, state)
	assert(error == OK, "讀不到零件.glb")
	var scene := document.generate_scene(state)
	for one: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(one.name)] = one.mesh
	scene.free()
