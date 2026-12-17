class_name SafeZone
extends Node3D
## 安全區（縮圈，像 Apex）：照 GameConfig 的縮圈時刻表一圈一圈縮。每一圈先預告（地上畫出下一圈的白線），
## 時間到了，圈就從現在的位置與大小一路移動並縮成下一圈。下一圈的圓心每場隨機，
## 整圈落在上一圈裡、也整圈落在場地地板上。
## 站在圈外的人每隔一段時間扣一次血，越後期扣越多。技能書、問號箱與復活點都只出在圈內。
## 縮圈時被留在圈外的技能書與問號箱會冒一團煙收掉（沒人撿得到，撿了也要吃圈外傷害）。

## 每一圈開始縮的那一刻發出（HUD 用來跳提示）。
signal shrink_started
## 預告下一圈的那一刻發出；seconds 是還有幾秒開始縮。
signal next_zone_announced(seconds: float)

const ZONE_SHADER := preload("res://shaders/zone.gdshader")
## 外觀平面的高度：在地面之上、影子與其他地面標記之下。
const PLANE_HEIGHT := 0.025
## 開場的半徑要蓋住正方形場地的角落：半邊長 × 1.42 再多 0.5 公尺。
const FULL_RADIUS_RATIO := 1.42
const FULL_RADIUS_EXTRA := 0.5
## 隨機取點最多試幾次。
const RANDOM_POINT_TRIES := 30
## 隨機挑點要離立著的木箱至少多遠（公尺）：史萊姆半徑 0.6 再多留一點，AI 閒晃、復活、出書、出問號箱才不會落在木箱上。
const CRATE_CLEARANCE := 1.0
## 收掉圈外撿取物時冒的煙（assets/vfx 底下的資料夾名）與寬度（公尺）。
const CLEAR_VFX := "dust-puff"
const CLEAR_VFX_WIDTH := 2.0

## 目前的安全區半徑（公尺）與圓心（世界座標）。
var radius := 0.0
var center := Vector3.ZERO
## 已經預告、還沒縮完的那一圈（地上的白線）。沒有的時候 has_next 是 false。
var has_next := false
var next_radius := 0.0
var next_center := Vector3.ZERO

var _cfg: GameConfig
var _match: MatchManager
var _plane: MeshInstance3D
var _material: ShaderMaterial
var _damage_clock := 0.0
## 每一圈縮完的圓心（相對於本節點，y = 0）。第 k 圈從第 k-1 圈縮過來；第 -1 圈是開場蓋住全場的圈。
var _round_centers: Array[Vector3] = []
## 已經預告過、已經開始縮的圈數（只在跨過那一刻發訊號用）。
var _announced_rounds := 0
var _started_rounds := 0


func setup(match_manager: MatchManager) -> void:
	_match = match_manager


func _ready() -> void:
	assert(_match != null, "SafeZone 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	_validate_schedule()
	plan_rounds()
	_build_plane()
	var elapsed := _elapsed()
	_announced_rounds = _rounds_reached(_cfg.zone_round_announce_at, elapsed)
	_started_rounds = _rounds_reached(_cfg.zone_round_shrink_at, elapsed)
	_update_circle(elapsed)


func _process(delta: float) -> void:
	var elapsed := _elapsed()
	_update_circle(elapsed)
	_emit_round_signals(elapsed)

	if not _match.is_running():
		return
	if _started_rounds > 0:
		_clear_pickups_outside()
	_damage_clock += delta
	if _damage_clock < _cfg.zone_damage_interval:
		return
	_damage_clock -= _cfg.zone_damage_interval
	_damage_outsiders()


## 重新抽每一圈的圓心。開場呼叫一次；測試也會呼叫，多抽幾次檢查每次都合規矩。
func plan_rounds() -> void:
	_round_centers.clear()
	var previous_center := Vector3.ZERO
	var previous_radius := _full_radius()
	for k in _cfg.zone_round_radius.size():
		var round_radius := _cfg.zone_round_radius[k]
		var chosen := _pick_round_center(previous_center, previous_radius - round_radius, round_radius)
		_round_centers.append(chosen)
		previous_center = chosen
		previous_radius = round_radius


## 縮圈時刻表有幾圈。
func round_count() -> int:
	return _cfg.zone_round_radius.size()


## 第 k 圈縮完的圓心（世界座標）。
func round_center(k: int) -> Vector3:
	return global_position + _round_centers[k]


## 對戰過了 elapsed 秒時，安全區半徑應該是多少。
func radius_at(elapsed: float) -> float:
	var started := _rounds_reached(_cfg.zone_round_shrink_at, elapsed)
	if started == 0:
		return _full_radius()
	var k := started - 1
	return lerpf(_round_radius(k - 1), _cfg.zone_round_radius[k], _shrink_progress(k, elapsed))


## 對戰過了 elapsed 秒時，安全區圓心在哪（世界座標）。
func center_at(elapsed: float) -> Vector3:
	var started := _rounds_reached(_cfg.zone_round_shrink_at, elapsed)
	if started == 0:
		return global_position
	var k := started - 1
	return global_position + _round_local_center(k - 1).lerp(_round_centers[k], _shrink_progress(k, elapsed))


## 對戰過了 elapsed 秒時，圈外一次扣多少血：照最近一次開始縮的那一圈（越後期越痛）。
func damage_at(elapsed: float) -> int:
	var started := _rounds_reached(_cfg.zone_round_shrink_at, elapsed)
	return _cfg.zone_round_damage[maxi(started - 1, 0)]


func is_inside(point: Vector3) -> bool:
	var offset := point - center
	offset.y = 0.0
	return offset.length() <= radius


## 在「安全區 ∩ 場地」裡隨機挑一點，離圈的邊緣與牆都至少 margin 公尺，也不落在木箱上（CRATE_CLEARANCE）。
func random_point_inside(margin: float) -> Vector3:
	var limit := maxf(_cfg.arena_half_size - margin, 0.0)
	var reach := maxf(radius - margin, 0.0)
	var local_center := center - global_position
	var point := local_center
	for i in RANDOM_POINT_TRIES:
		var angle := randf() * TAU
		var distance := sqrt(randf()) * reach
		point = local_center + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		if absf(point.x) <= limit and absf(point.z) <= limit and not Crate.blocks(get_tree(), global_position + point, CRATE_CLEARANCE):
			return global_position + point
	# 試了這麼多次都落在場地外：退回圓心（圓心一定在地板上，也一定在圈內）。
	return center


## 對戰已經過了幾秒。加時賽 time_left 停在 0，所以圈會停在當時的位置與大小。
func _elapsed() -> float:
	return _cfg.match_duration - _match.time_left


func _full_radius() -> float:
	return _cfg.arena_half_size * FULL_RADIUS_RATIO + FULL_RADIUS_EXTRA


## 第 k 圈縮完的半徑；k = -1 是開場的全場圈。
func _round_radius(k: int) -> float:
	return _full_radius() if k < 0 else _cfg.zone_round_radius[k]


## 第 k 圈縮完的圓心（相對於本節點）；k = -1 是場地中心。
func _round_local_center(k: int) -> Vector3:
	return Vector3.ZERO if k < 0 else _round_centers[k]


## 第 k 圈縮了幾成（0 到 1）。
func _shrink_progress(k: int, elapsed: float) -> float:
	var start := _cfg.zone_round_shrink_at[k]
	var duration := _cfg.zone_round_shrink_end_at[k] - start
	return clampf((elapsed - start) / duration, 0.0, 1.0)


## 時刻表 times 裡有幾個時間點已經到了（times 由小到大）。
func _rounds_reached(times: Array[float], elapsed: float) -> int:
	var count := 0
	for time in times:
		if elapsed >= time:
			count += 1
	return count


## 下一圈的圓心：離上一圈圓心不超過 reach（整圈落在上一圈裡），
## 而且離場地中心每個軸不超過「半邊長 − 半徑」（整圈落在地板上）。在兩者交集裡均勻亂抽。
func _pick_round_center(previous_center: Vector3, reach: float, round_radius: float) -> Vector3:
	var floor_limit := _cfg.arena_half_size - round_radius
	var min_x := maxf(previous_center.x - reach, -floor_limit)
	var max_x := minf(previous_center.x + reach, floor_limit)
	var min_z := maxf(previous_center.z - reach, -floor_limit)
	var max_z := minf(previous_center.z + reach, floor_limit)
	for i in RANDOM_POINT_TRIES:
		var candidate := Vector3(randf_range(min_x, max_x), 0.0, randf_range(min_z, max_z))
		if candidate.distance_to(previous_center) <= reach:
			return candidate
	# 抽不到（交集很窄）就沿用上一圈的圓心：它本來就在地板範圍內，也一定在上一圈裡。
	return previous_center


func _update_circle(elapsed: float) -> void:
	radius = radius_at(elapsed)
	center = center_at(elapsed)
	var pending := _pending_round(elapsed)
	has_next = pending >= 0
	if has_next:
		next_radius = _cfg.zone_round_radius[pending]
		next_center = round_center(pending)
	# 第一次預告之前整個場地都安全，圈不用畫出來。
	_plane.visible = _rounds_reached(_cfg.zone_round_announce_at, elapsed) > 0
	var local_center := center - global_position
	var local_next := next_center - global_position
	_material.set_shader_parameter(&"zone_center", Vector2(local_center.x, local_center.z))
	_material.set_shader_parameter(&"zone_radius", radius)
	_material.set_shader_parameter(&"next_center", Vector2(local_next.x, local_next.z))
	_material.set_shader_parameter(&"next_radius", next_radius if has_next else -1.0)


## 已經預告、還沒縮完的那一圈；沒有就回傳 -1。
func _pending_round(elapsed: float) -> int:
	for k in round_count():
		if elapsed >= _cfg.zone_round_announce_at[k] and elapsed < _cfg.zone_round_shrink_end_at[k]:
			return k
	return -1


func _emit_round_signals(elapsed: float) -> void:
	var announced := _rounds_reached(_cfg.zone_round_announce_at, elapsed)
	var started := _rounds_reached(_cfg.zone_round_shrink_at, elapsed)
	# 時間往回調（只有測試會這樣做）就直接對齊，不發訊號。
	if announced > _announced_rounds:
		next_zone_announced.emit(_cfg.zone_round_shrink_at[announced - 1] - elapsed)
	if started > _started_rounds:
		shrink_started.emit()
	_announced_rounds = announced
	_started_rounds = started


## 時刻表填錯就直接停下來報錯：時間要照順序、一圈比一圈小、每圈都放得進地板。
func _validate_schedule() -> void:
	var count := round_count()
	assert(count > 0, "縮圈時刻表至少要有一圈")
	assert(
		_cfg.zone_round_announce_at.size() == count
		and _cfg.zone_round_shrink_at.size() == count
		and _cfg.zone_round_shrink_end_at.size() == count
		and _cfg.zone_round_damage.size() == count,
		"縮圈時刻表每一欄的圈數要一樣",
	)
	assert(_cfg.zone_damage_interval > 0.0, "zone_damage_interval 要大於 0")
	var previous_end := 0.0
	var previous_radius := _full_radius()
	for k in count:
		var announce := _cfg.zone_round_announce_at[k]
		var shrink_at := _cfg.zone_round_shrink_at[k]
		var shrink_end := _cfg.zone_round_shrink_end_at[k]
		assert(
			announce >= previous_end and announce <= shrink_at and shrink_at < shrink_end,
			"縮圈時刻表第 %d 圈：要照「預告 ≤ 開始縮 < 縮完 ≤ 下一圈預告」排" % (k + 1),
		)
		var round_radius := _cfg.zone_round_radius[k]
		assert(
			round_radius > 0.0 and round_radius < previous_radius and round_radius <= _cfg.arena_half_size,
			"縮圈時刻表第 %d 圈：半徑要大於 0、比上一圈小、不超過場地半邊長" % (k + 1),
		)
		previous_end = shrink_end
		previous_radius = round_radius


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
		# 人在空中（跳斬、被擊飛）飛過圈外不扣，落地還在圈外才扣。
		if not character.is_grounded():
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
