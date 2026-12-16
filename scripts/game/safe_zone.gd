class_name SafeZone
extends Node3D
## 安全區（縮圈）：以場地中心為圓心的圓，照對戰已過的時間分兩段縮小。
## 站在圈外的人每隔一段時間扣一次血，越後期扣越多。技能書與復活點都只出在圈內。
## 縮圈時被留在圈外的技能書與問號箱會冒一團煙收掉（沒人撿得到，撿了也要吃圈外傷害）。
## 時間表與傷害都在 GameConfig 的「縮圈」。

## 第一次開始縮小的那一刻發出（HUD 用來跳提示）。
signal shrink_started

const ZONE_SHADER := preload("res://shaders/zone.gdshader")
## 外觀平面的高度：在地面之上、影子與其他地面標記之下。
const PLANE_HEIGHT := 0.025
## 開場的半徑要蓋住正方形場地的角落：半邊長 × 1.42 再多 0.5 公尺。
const FULL_RADIUS_RATIO := 1.42
const FULL_RADIUS_EXTRA := 0.5
## 隨機取點最多試幾次。
const RANDOM_POINT_TRIES := 30
## 收掉圈外撿取物時冒的煙（assets/vfx 底下的資料夾名）與寬度（公尺）。
const CLEAR_VFX := "dust-puff"
const CLEAR_VFX_WIDTH := 2.0

## 目前的安全區半徑（公尺）。
var radius := 0.0

var _cfg: GameConfig
var _match: MatchManager
var _plane: MeshInstance3D
var _material: ShaderMaterial
var _damage_clock := 0.0
var _was_shrinking := false


func setup(match_manager: MatchManager) -> void:
	_match = match_manager


func _ready() -> void:
	assert(_match != null, "SafeZone 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.zone_damage_by_stage.size() == 3, "zone_damage_by_stage 要剛好三段")
	_build_plane()
	radius = radius_at(_elapsed())
	_material.set_shader_parameter(&"zone_radius", radius)


func _process(delta: float) -> void:
	var elapsed := _elapsed()
	radius = radius_at(elapsed)
	_material.set_shader_parameter(&"zone_radius", radius)

	# 開始縮之前整個場地都安全，圈不用畫出來。
	var shrinking := elapsed >= _cfg.zone_start_delay
	_plane.visible = shrinking
	if shrinking and not _was_shrinking:
		shrink_started.emit()
	_was_shrinking = shrinking

	if not _match.is_running():
		return
	if shrinking:
		_clear_pickups_outside()
	_damage_clock += delta
	if _damage_clock < _cfg.zone_damage_interval:
		return
	_damage_clock -= _cfg.zone_damage_interval
	_damage_outsiders()


## 對戰過了 elapsed 秒時，安全區半徑應該是多少。
func radius_at(elapsed: float) -> float:
	var full := _cfg.arena_half_size * FULL_RADIUS_RATIO + FULL_RADIUS_EXTRA
	var shrink := maxf(_cfg.zone_shrink_duration, 0.001)
	var first_start := _cfg.zone_start_delay
	var first_end := first_start + shrink
	var second_start := first_end + _cfg.zone_hold_duration
	if elapsed <= first_start:
		return full
	if elapsed < first_end:
		return lerpf(full, _cfg.zone_mid_radius, (elapsed - first_start) / shrink)
	if elapsed <= second_start:
		return _cfg.zone_mid_radius
	var ratio := clampf((elapsed - second_start) / shrink, 0.0, 1.0)
	return lerpf(_cfg.zone_mid_radius, _cfg.zone_final_radius, ratio)


## 對戰過了 elapsed 秒時，圈外一次扣多少血（越後期越痛）。
func damage_at(elapsed: float) -> int:
	var stages := _cfg.zone_damage_by_stage
	var second_start := _cfg.zone_start_delay + _cfg.zone_shrink_duration + _cfg.zone_hold_duration
	var second_end := second_start + _cfg.zone_shrink_duration
	if elapsed < second_start:
		return stages[0]
	if elapsed < second_end:
		return stages[1]
	return stages[2]


func is_inside(point: Vector3) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	return offset.length() <= radius


## 在「安全區 ∩ 場地」裡隨機挑一點，離圈的邊緣與牆都至少 margin 公尺。
func random_point_inside(margin: float) -> Vector3:
	var limit := maxf(_cfg.arena_half_size - margin, 0.0)
	var reach := maxf(radius - margin, 0.0)
	var point := Vector3.ZERO
	for i in RANDOM_POINT_TRIES:
		var angle := randf() * TAU
		var distance := sqrt(randf()) * reach
		point = Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		if absf(point.x) <= limit and absf(point.z) <= limit:
			return global_position + point
	# 試了這麼多次都落在場地外：把最後一點往中心夾回場地內（夾完一定還在圈內）。
	point = Vector3(clampf(point.x, -limit, limit), 0.0, clampf(point.z, -limit, limit))
	return global_position + point


## 對戰已經過了幾秒。加時賽 time_left 停在 0，所以半徑會停在當時的大小。
func _elapsed() -> float:
	return _cfg.match_duration - _match.time_left


func _clear_pickups_outside() -> void:
	for group: StringName in [BookPickup.GROUP, ItemBox.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var pickup := node as Node3D
			if pickup == null or pickup.is_queued_for_deletion():
				continue
			if is_inside(pickup.global_position):
				continue
			SpriteVfx.spawn(pickup.get_parent(), CLEAR_VFX, pickup.position, CLEAR_VFX_WIDTH)
			pickup.queue_free()


func _damage_outsiders() -> void:
	var damage := damage_at(_elapsed())
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or character.is_invulnerable():
			continue
		if is_inside(character.global_position):
			continue
		character.take_zone_damage(damage)


func _build_plane() -> void:
	_material = ShaderMaterial.new()
	_material.shader = ZONE_SHADER
	# 比影子、瞄準圈、落點圈都先畫，那些標記才會蓋在染色上面。
	_material.render_priority = -1
	# 平面只蓋場地的地板：牆外的場外區域不染色，維持原本的深色。
	var floor_size := _cfg.arena_half_size * 2.0
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(floor_size, floor_size)
	_plane = MeshInstance3D.new()
	_plane.name = "ZonePlane"
	_plane.mesh = mesh
	_plane.material_override = _material
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plane.position.y = PLANE_HEIGHT
	_plane.visible = false
	add_child(_plane)
