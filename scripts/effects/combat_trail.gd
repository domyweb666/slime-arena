class_name CombatTrail
extends Node3D
## 一隻角色的拖尾：跳斬滯空、被擊飛時，身後拉一條漸細的光帶，再每隔一小段留一個淡淡的殘影。
## 兩種畫風共用（不靠貼圖）。每隻角色一個，ImpactFeedback 建；光帶點數與殘影數量都固定，不會每幀生新節點。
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
const GHOST_SHRINK := 0.92
## 身體在 SlimeVisual 底下的路徑（殘影照它的位置、擠壓、翻滾擺）。
const BODY_PATH := ^"HeightPivot/Yaw/Lean/Squash/Spin/Body"

var _character: SlimeCharacter
var _stealth: StealthSystem
var _cfg: GameConfig
var _body: MeshInstance3D

## 光帶的點：位置與年紀（秒）。
var _points: Array[Vector3] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
var _mode := Mode.NONE
## 最近一次在跑的模式（拖尾在角色落地後還會收尾一下，顏色照這個）。
var _last_mode := Mode.NONE
var _ribbon: MeshInstance3D
var _ribbon_mesh: ImmediateMesh
var _ribbon_material: StandardMaterial3D

var _ghosts: Array[MeshInstance3D] = []
var _ghost_materials: Array[StandardMaterial3D] = []
var _ghost_ages: PackedFloat32Array = PackedFloat32Array()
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
	_body = _character.visual.get_node_or_null(BODY_PATH) as MeshInstance3D
	assert(_body != null, "CombatTrail：找不到史萊姆身體 %s" % BODY_PATH)
	# 拖尾點都是世界座標；這個節點自己不跟著任何東西動。
	top_level = true
	global_transform = Transform3D.IDENTITY

	_ribbon_mesh = ImmediateMesh.new()
	_ribbon_material = StandardMaterial3D.new()
	_ribbon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ribbon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ribbon_material.vertex_color_use_as_albedo = true
	_ribbon_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ribbon = MeshInstance3D.new()
	_ribbon.name = "Ribbon"
	_ribbon.mesh = _ribbon_mesh
	_ribbon.material_override = _ribbon_material
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 拖尾會拉得比原本的 AABB 長，放寬免得被提早剔除。
	_ribbon.extra_cull_margin = 16.0
	add_child(_ribbon)

	for i in GHOST_COUNT:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_BACK
		var ghost := MeshInstance3D.new()
		ghost.name = "Ghost%d" % i
		ghost.mesh = _body.mesh
		ghost.material_override = material
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.visible = false
		add_child(ghost)
		_ghosts.append(ghost)
		_ghost_materials.append(material)
		_ghost_ages.append(INF)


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
	_mode = mode
	if mode != Mode.NONE:
		_last_mode = mode
	var frozen := _character.hit_stop.is_active()
	if mode != Mode.NONE and not frozen:
		_add_point(_body.global_position)
		_ghost_clock -= delta
		if _ghost_clock <= 0.0:
			_ghost_clock += _cfg.trail_ghost_interval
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
			if speed >= _cfg.knockback_trail_min_speed or _character.hit_stop.is_active():
				return Mode.KNOCKBACK
	return Mode.NONE


func _add_point(at: Vector3) -> void:
	if not _points.is_empty() and _points[_points.size() - 1].distance_to(at) < MIN_POINT_GAP:
		_ages[_ages.size() - 1] = 0.0
		return
	_points.append(at)
	_ages.append(0.0)
	if _points.size() > MAX_POINTS:
		_points.remove_at(0)
		_ages.remove_at(0)


func _age_points(delta: float) -> void:
	var life := _trail_life()
	for i in _ages.size():
		_ages[i] += delta
	while not _ages.is_empty() and _ages[0] >= life:
		_points.remove_at(0)
		_ages.remove_at(0)


func _trail_life() -> float:
	return _cfg.trail_knockback_life if _last_mode == Mode.KNOCKBACK else _cfg.trail_slash_life


## 光帶：每個點往「跟移動方向、視線都垂直」的方向撐開，所以從鏡頭看永遠是一條帶子；
## 越舊的點越細、越透明，頭（最新）是奶油白，尾巴漸變成琥珀（跳斬）或角色色（被擊飛）。
func _rebuild_ribbon() -> void:
	_ribbon_mesh.clear_surfaces()
	if _points.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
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


func _spawn_ghost() -> void:
	var index := _next_ghost
	_next_ghost = (_next_ghost + 1) % GHOST_COUNT
	var ghost := _ghosts[index]
	# 比身體小一點點：剛留下時還跟身體疊在一起，一樣大會跟身體表面搶深度、閃一下。
	ghost.global_transform = _body.global_transform.scaled_local(Vector3.ONE * GHOST_SHRINK)
	ghost.visible = true
	_ghost_ages[index] = 0.0
	ghosts_spawned += 1
	_ghost_materials[index].albedo_color = _ghost_color()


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
		color.a = _cfg.trail_ghost_alpha * (1.0 - t)
		_ghost_materials[i].albedo_color = color


func _clear() -> void:
	_mode = Mode.NONE
	_points.clear()
	_ages.clear()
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
