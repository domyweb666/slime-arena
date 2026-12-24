class_name CombatTrail
extends Node3D
## 一隻角色的拖尾：跳斬滯空、被擊飛時，身後拉一條漸細的光帶，再每隔一小段留一個淡淡的殘影。
## 卡通畫風：光帶越舊越細越透明、殘影慢慢淡掉。
## 平塗畫風（手繪特效風）：光帶是不透明的硬邊色塊——外層琥珀／角色色、裡面一條奶油白芯，寬度一階一階變、
## 邊緣每隔幾格重抽一次參差，尾巴斷成一截一截再變細消失；殘影不透明、一階一階縮小後消失。都不用淡出。
## 新整體風格（LookFx）：光帶是一條平滑漸細的帶子，橫切面的層次由 trail_look.gdshader 畫，用角色自己的顏色；殘影不畫（只留計數）。
## 都不靠貼圖。每隻角色一個，ImpactFeedback 建；光帶點數與殘影數量都固定，不會每幀生新節點。
## 看不到的人（草叢裡）不畫；Hit Stop 中不長新的（定格時拖尾跟著停）。
## 時間跟一般 _process 的 delta 走：擊殺慢動作時拖尾一起變慢。

enum Mode { NONE, SLASH, KNOCKBACK }

## 光帶最多記幾個點（每幀一個，超過就丟最舊的）。
const MAX_POINTS := 24
## 兩個點至少隔這麼遠才記（站著不動不會疊一堆點）。
const MIN_POINT_GAP := 0.06
## 殘影固定幾個，輪流用。
const GHOST_COUNT := 5
## 殘影比身體小多少。
const GHOST_SHRINK := 0.97
## 被打飛的殘影剩幾成濃：玩家自己的、離玩家這麼近（公尺）的別人的。太濃會蓋住玩家自己。
const OWN_KNOCK_GHOST := 0.35
const NEAR_KNOCK_GHOST := 0.45
const NEAR_GHOST_DISTANCE := 3.0
## 殘影是兩個烘好的定格姿勢（跳斬、被打飛），不用每次現算骨架。模型改了要重跑 scenes/debug/GladiatorBake.tscn。
const LEAP_GHOST_PATH := "res://assets/gladiator_baked/ghost_leap.res"
const HIT_GHOST_PATH := "res://assets/gladiator_baked/ghost_hit.res"
## 飛不到這麼遠的（普攻輕輕推一下）不畫拖尾。
const MIN_KNOCK_DISTANCE := 2.0
## 以下只給平塗（手繪特效風）用。
## 光帶的參差每秒重抽幾次（15 = 60fps 的每 4 格一次，on fours；每幀重抽會閃）。
const FLAT_REDRAW_RATE := 15.0
## 寬度分幾階；尾巴（比這個比例舊的那段）會斷成一截一截，每一截有這麼高的機率不畫。
const FLAT_WIDTH_STEPS := 4.0
const FLAT_BREAK_FROM := 0.5
const FLAT_BREAK_CHANCE := 0.4
## 奶油白的芯只畫在比這個比例新的那段，寬度是外層的幾成。
const FLAT_CORE_FROM := 0.45
const FLAT_CORE_WIDTH := 0.42

## 殘影與光帶留多少（1 = 照原本的量）：人多時 ImpactFeedback 會調低。
var amount := 1.0

var _character: SlimeCharacter
var _stealth: StealthSystem
var _cfg: GameConfig
var _core: Node3D
var _leap_mesh: Mesh
var _hit_mesh: Mesh

## 光帶的點：位置與年紀（秒）。
var _points: Array[Vector3] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
## 每個點的流水號（平塗用：參差照流水號算，點往後排的時候形狀不會跟著跳）。
var _serials: PackedInt32Array = PackedInt32Array()
var _next_serial := 0
var _clock := 0.0
var _mode := Mode.NONE
## 最近一次在跑的模式（拖尾在角色落地後還會收尾一下，顏色照這個）。
var _last_mode := Mode.NONE
var _ribbon: MeshInstance3D
var _ribbon_mesh: ImmediateMesh
var _ribbon_material: StandardMaterial3D
## 新整體風格的外觀；「原本」是 null。
var _look := LookFx.current()
## 每個點離起點走了多遠（新整體風格的斷續色帶用）。
var _walked := PackedFloat32Array()

var _ghosts: Array[MeshInstance3D] = []
var _ghost_materials: Array[StandardMaterial3D] = []
var _ghost_ages: PackedFloat32Array = PackedFloat32Array()
var _ghost_strengths: PackedFloat32Array = PackedFloat32Array()
var _next_ghost := 0
var _ghost_clock := 0.0
## 這一段滯空／擊飛一共留了幾個殘影（測試用，模式結束不歸零，下一段開始才歸零）。
var ghosts_spawned := 0


func setup(character: SlimeCharacter, stealth: StealthSystem) -> void:
	_character = character
	_stealth = stealth


func _ready() -> void:
	assert(_character != null and _stealth != null, "CombatTrail 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	name = "Trail_" + _character.name
	_core = _character.visual.core()
	_leap_mesh = load(LEAP_GHOST_PATH) as Mesh
	_hit_mesh = load(HIT_GHOST_PATH) as Mesh
	assert(_leap_mesh != null and _hit_mesh != null, "CombatTrail：殘影的網格載不到")
	# 拖尾點都是世界座標；這個節點自己不跟著任何東西動。
	top_level = true
	global_transform = Transform3D.IDENTITY

	_ribbon_mesh = ImmediateMesh.new()
	_ribbon_material = StandardMaterial3D.new()
	_ribbon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ribbon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ribbon_material.vertex_color_use_as_albedo = true
	_ribbon_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if Art.is_flat():
		# 手繪特效風：不透明的硬邊色塊；色票是 sRGB 的顏色，照實畫出來。
		_ribbon_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		_ribbon_material.vertex_color_is_srgb = true
	_ribbon = MeshInstance3D.new()
	_ribbon.name = "Ribbon"
	_ribbon.mesh = _ribbon_mesh
	_ribbon.material_override = _ribbon_material if _look == null else _look.make_trail_material(_character.body_color)
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 拖尾會拉得比原本的 AABB 長，放寬免得被提早剔除。
	_ribbon.extra_cull_margin = 16.0
	add_child(_ribbon)

	for i in GHOST_COUNT:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_BACK
		# 自己擋自己，手腳交疊的地方才不會變深一塊。
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		var ghost := MeshInstance3D.new()
		ghost.name = "Ghost%d" % i
		ghost.material_override = material
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.visible = false
		add_child(ghost)
		_ghosts.append(ghost)
		_ghost_materials.append(material)
		_ghost_ages.append(INF)
		_ghost_strengths.append(1.0)


func _process(delta: float) -> void:
	if not is_instance_valid(_character):
		queue_free()
		return
	var seen := _stealth.visible_to_local(_character) and _character.visual.is_visible_in_tree()
	if not seen:
		# 看不到的人：拖尾與殘影立刻全部收掉，不留一截在草叢外面露餡。
		_clear()
		return
	var mode := _current_mode()
	if mode != Mode.NONE and _mode == Mode.NONE:
		ghosts_spawned = 0
		_ghost_clock = 0.0
	if _look != null and mode == Mode.NONE and _mode != Mode.NONE and not _points.is_empty():
		# 落地那一幀移動得很快：最後一段接到身體，光帶才不會停在半空、切成一個平頭。
		_add_point(_core.global_position)
	_mode = mode
	if mode != Mode.NONE:
		_last_mode = mode
	var frozen := _character.hit_stop.is_active()
	if not frozen:
		_clock += delta
	if mode != Mode.NONE and not frozen:
		_add_point(_core.global_position)
		_ghost_clock -= delta
		if _ghost_clock <= 0.0:
			_ghost_clock += _cfg.trail_ghost_interval / amount
			_spawn_ghost()
	if not frozen:
		_age_points(delta)
	_age_ghosts(delta)
	_rebuild_ribbon()


## 現在有沒有在拉拖尾（滯空或被擊飛中、而且看得到）。
func is_active() -> bool:
	return _mode != Mode.NONE


## 光帶現在有幾個點（測試用）。
func point_count() -> int:
	return _points.size()


## 現在看得到的殘影有幾個（測試用）。
func visible_ghosts() -> int:
	var count := 0
	for ghost in _ghosts:
		if ghost.visible:
			count += 1
	return count


func _current_mode() -> Mode:
	match _character.state:
		SlimeCharacter.State.AIRBORNE:
			return Mode.SLASH
		SlimeCharacter.State.KNOCKBACK:
			var speed := Vector2(_character.velocity.x, _character.velocity.z).length()
			if _character.knockback.distance() < MIN_KNOCK_DISTANCE:
				return Mode.NONE
			if speed >= _cfg.knockback_trail_min_speed or _character.hit_stop.is_active():
				return Mode.KNOCKBACK
	return Mode.NONE


func _add_point(at: Vector3) -> void:
	if not _points.is_empty() and _points[_points.size() - 1].distance_to(at) < MIN_POINT_GAP:
		_ages[_ages.size() - 1] = 0.0
		return
	_points.append(at)
	_ages.append(0.0)
	_walked.append(0.0 if _points.size() < 2 else _walked[_walked.size() - 1] + _points[_points.size() - 2].distance_to(at))
	_serials.append(_next_serial)
	_next_serial += 1
	if _points.size() > MAX_POINTS:
		_points.remove_at(0)
		_ages.remove_at(0)
		_serials.remove_at(0)
		_walked.remove_at(0)


func _age_points(delta: float) -> void:
	var life := _trail_life()
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] >= life:
		_points.remove_at(0)
		_ages.remove_at(0)
		_serials.remove_at(0)
		_walked.remove_at(0)


func _trail_life() -> float:
	var life := _cfg.trail_knockback_life if _last_mode == Mode.KNOCKBACK else _cfg.trail_slash_life
	return life * amount if _look == null else life * _look.trail_life_scale


## 光帶：每個點往「跟移動方向、視線都垂直」的方向撐開，所以從鏡頭看永遠是一條帶子；
## 越舊的點越細、越透明，頭（最新）是奶油白，尾巴漸變成琥珀（跳斬）或角色色（被擊飛）。
func _rebuild_ribbon() -> void:
	_ribbon_mesh.clear_surfaces()
	if _points.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _look != null:
		_rebuild_look_ribbon(camera)
		return
	if Art.is_flat():
		_rebuild_flat_ribbon(camera)
		return
	var to_camera := camera.global_basis.z
	var knock := _last_mode == Mode.KNOCKBACK
	var head_width := _cfg.trail_knockback_width if knock else _cfg.trail_slash_width
	var head_color := _head_color()
	var tail_color := _tail_color(knock)
	var life := _trail_life()
	var count := _points.size()
	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in count:
		var prev := _points[maxi(i - 1, 0)]
		var next := _points[mini(i + 1, count - 1)]
		var along := next - prev
		var side := along.cross(to_camera)
		if side.length() < 0.0001:
			side = camera.global_basis.x
		side = side.normalized()
		# 0 = 最舊（尾巴）、1 = 最新（頭）。
		var head := float(i) / float(count - 1)
		var fresh := 1.0 - clampf(_ages[i] / life, 0.0, 1.0)
		# 尾巴不要細到看不見：從頭的 3 成寬、3 成不透明開始往頭加。
		var width := head_width * (0.3 + 0.7 * head) * fresh
		var color := tail_color.lerp(head_color, head)
		color.a = _cfg.trail_alpha * (0.3 + 0.7 * head) * fresh
		_ribbon_mesh.surface_set_color(color)
		_ribbon_mesh.surface_add_vertex(_points[i] + side * width * 0.5)
		_ribbon_mesh.surface_set_color(color)
		_ribbon_mesh.surface_add_vertex(_points[i] - side * width * 0.5)
	_ribbon_mesh.surface_end()


## 新整體風格的光帶：一整條平滑的帶子，越舊越細，尾巴最後一段收成尖的。
func _rebuild_look_ribbon(camera: Camera3D) -> void:
	var to_camera := camera.global_basis.z
	var knock := _last_mode == Mode.KNOCKBACK
	var full := _look.trail_width * (_cfg.trail_knockback_width / _cfg.trail_slash_width if knock else 1.0)
	var life := _trail_life()
	var count := _points.size()
	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in count:
		var along := _points[mini(i + 1, count - 1)] - _points[maxi(i - 1, 0)]
		var side := along.cross(to_camera)
		if side.length() < 0.0001:
			side = camera.global_basis.x
		var head := float(i) / float(count - 1)
		var fresh := 1.0 - clampf(_ages[i] / life, 0.0, 1.0)
		var width := full * lerpf(_look.trail_tail, 1.0, head) * smoothstep(0.0, 0.22, fresh)
		var alpha := smoothstep(0.0, 0.7, fresh) if _look.trail_fades else 1.0
		var reach := side.normalized() * width * 0.5
		for edge: float in [0.0, 1.0]:
			_ribbon_mesh.surface_set_color(Color(1.0, 1.0, 1.0, alpha))
			_ribbon_mesh.surface_set_uv(Vector2(_walked[i], edge))
			_ribbon_mesh.surface_add_vertex(_points[i] + reach * (edge * 2.0 - 1.0))
	_ribbon_mesh.surface_end()


## 平塗（手繪特效風）的光帶：一截一截不透明的四邊形。外層先畫、奶油白的芯後畫（往鏡頭挪一點點蓋在上面）。
func _rebuild_flat_ribbon(camera: Camera3D) -> void:
	var to_camera := camera.global_basis.z
	var knock := _last_mode == Mode.KNOCKBACK
	var head_width := _cfg.trail_knockback_width if knock else _cfg.trail_slash_width
	var life := _trail_life()
	var count := _points.size()
	var tick := int(_clock * FLAT_REDRAW_RATE)
	# 每個點的兩側位置：寬度分階、再照流水號與這一拍抖一點。
	var sides: Array[Vector3] = []
	var widths := PackedFloat32Array()
	for i in count:
		var along := _points[mini(i + 1, count - 1)] - _points[maxi(i - 1, 0)]
		var side := along.cross(to_camera)
		if side.length() < 0.0001:
			side = camera.global_basis.x
		sides.append(side.normalized())
		var head := float(i) / float(count - 1)
		var fresh := 1.0 - clampf(_ages[i] / life, 0.0, 1.0)
		var stepped := ceilf(head * fresh * FLAT_WIDTH_STEPS) / FLAT_WIDTH_STEPS
		widths.append(head_width * stepped * lerpf(0.7, 1.1, _hash01(_serials[i], tick)))
	# 最舊的那一點收成尖的。
	widths[0] = 0.0
	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer_color := _tail_color(knock)
	for i in count - 1:
		var head := float(i) / float(count - 1)
		# 最新的那一截一定畫（整條都被斷掉的話 ImmediateMesh 不能收空的面）。
		@warning_ignore("integer_division")
		if i < count - 2 and head < FLAT_BREAK_FROM and _hash01(_serials[i] / 2, tick + 7) < FLAT_BREAK_CHANCE:
			continue
		_add_flat_piece(i, sides, widths, 1.0, outer_color, Vector3.ZERO)
	var lift := to_camera * 0.02
	for i in count - 1:
		if float(i) / float(count - 1) < FLAT_CORE_FROM:
			continue
		_add_flat_piece(i, sides, widths, FLAT_CORE_WIDTH, _head_color(), lift)
	_ribbon_mesh.surface_end()


## 光帶的一截（第 i 點到第 i+1 點）。
func _add_flat_piece(
	i: int, sides: Array[Vector3], widths: PackedFloat32Array, width_scale: float, color: Color, lift: Vector3
) -> void:
	var a_left := _points[i] + sides[i] * widths[i] * width_scale * 0.5 + lift
	var a_right := _points[i] - sides[i] * widths[i] * width_scale * 0.5 + lift
	var b_left := _points[i + 1] + sides[i + 1] * widths[i + 1] * width_scale * 0.5 + lift
	var b_right := _points[i + 1] - sides[i + 1] * widths[i + 1] * width_scale * 0.5 + lift
	for vertex: Vector3 in [a_left, a_right, b_left, a_right, b_right, b_left]:
		_ribbon_mesh.surface_set_color(color)
		_ribbon_mesh.surface_add_vertex(vertex)


## 0～1 的固定亂數（同一個 a、b 每次都一樣）。
func _hash01(a: int, b: int) -> float:
	return float(hash(Vector2i(a, b)) % 1000) / 1000.0


func _spawn_ghost() -> void:
	var index := _next_ghost
	_next_ghost = (_next_ghost + 1) % GHOST_COUNT
	var ghost := _ghosts[index]
	# 比身體小一點點：剛留下時還跟身體疊在一起，一樣大會跟身體表面搶深度、閃一下。
	ghost.mesh = _leap_mesh if _last_mode == Mode.SLASH else _hit_mesh
	ghost.global_transform = _character.visual.model_transform().scaled_local(Vector3.ONE * GHOST_SHRINK)
	ghost.visible = true
	_ghost_ages[index] = 0.0
	_ghost_strengths[index] = _ghost_strength()
	ghosts_spawned += 1
	var color := _ghost_color()
	color.a *= _ghost_strengths[index]
	_ghost_materials[index].albedo_color = color


func _ghost_strength() -> float:
	if _last_mode == Mode.SLASH:
		return 1.0
	if _character.is_local_player:
		return OWN_KNOCK_GHOST
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other.is_local_player and other.is_alive() and other.flat_distance_to(_character.global_position) < NEAR_GHOST_DISTANCE:
			return NEAR_KNOCK_GHOST
	return 1.0


func _age_ghosts(delta: float) -> void:
	for i in GHOST_COUNT:
		if not _ghosts[i].visible:
			continue
		_ghost_ages[i] += delta
		var t := _ghost_ages[i] / _cfg.trail_ghost_life
		if t >= 1.0:
			_ghosts[i].visible = false
			continue
		var color := _ghost_materials[i].albedo_color
		color.a = _cfg.trail_ghost_alpha * (1.0 - t) * _ghost_strengths[i]
		_ghost_materials[i].albedo_color = color


func _clear() -> void:
	_mode = Mode.NONE
	_points.clear()
	_ages.clear()
	_serials.clear()
	_walked.clear()
	_ribbon_mesh.clear_surfaces()
	for ghost in _ghosts:
		ghost.visible = false


func _head_color() -> Color:
	return FlatPalette.CREAM


func _tail_color(knock: bool) -> Color:
	return _character.body_color if knock else FlatPalette.AMBER


## 殘影：跳斬用角色色調亮（看得出是誰在跳），被擊飛用角色色。
func _ghost_color() -> Color:
	var base := _character.body_color
	if _last_mode == Mode.SLASH:
		base = base.lerp(FlatPalette.CREAM, 0.45)
	return Color(base, _cfg.trail_ghost_alpha)
