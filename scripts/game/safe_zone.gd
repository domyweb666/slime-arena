class_name SafeZone
extends Node3D
## 安全區（縮圈，像 Apex）：照 GameConfig 的縮圈時刻表一圈一圈縮。圈外是一層半透明的毒霧，從圈邊往外漸漸變濃。每一圈先預告（地上畫出下一圈的白線），
## 時間到了，圈就從現在的位置與大小一路移動並縮成下一圈。下一圈的圓心每場隨機，
## 整圈落在上一圈裡、也整圈落在場地地板上。
## 圈外持續扣血：落地的人在圈外（包含被縮進來的圈邊掃到）每隔一段時間扣一次血，圈不認復活無敵；人在空中不扣。
## 每一圈多大是場地半徑的比例（GameConfig.zone_round_ratio），場地越大圈越大；場地是橢圓，圈就是同一個比例的橢圓，
## 這裡的半徑都是「換算成圓的半徑」，判定與畫圈走 ArenaBounds.oval_*。時間照這一場的 MatchRules.zone_time_scale 乘（聯賽的小場地圈比較早來）。
## 開場的圈蓋住整個場地，第一圈開始縮之前場上不可能有人在圈外。
## 技能書、問號箱與復活點都只出在圈內。
## 縮圈時被留在圈外的技能書與問號箱會冒一團煙收掉（去撿會一直扣血）。

## 每一圈開始縮的那一刻發出（HUD 用來跳提示）。
signal shrink_started
## 預告下一圈的那一刻發出；seconds 是還有幾秒開始縮。
signal next_zone_announced(seconds: float)

const ZONE_SHADER := preload("res://shaders/zone.gdshader")
const LINES_SHADER := preload("res://shaders/zone_lines.gdshader")
## 毒霧平面的高度。畫的順序排在影子與地面標記前面，圈外的落點圈、招式警示都看得到。
const PLANE_HEIGHT := 0.1
## 下一圈白線的平面，比毒霧再高一點點。
const LINES_LIFT := 0.005
## 毒霧的顏色，要換到 FlatPalette 改。
const OUTSIDE_COLOR := FlatPalette.ZONE_OUTSIDE
## 全域 shader 參數（project.godot 的 shader_globals）：立著的木箱照它裁掉圈外的部分（shaders/zone_clip.gdshaderinc）。
const CLIP_GLOBAL := &"zone_clip"
## 圈的橫、直半徑是換算半徑的幾倍（圓形場地是 1、1）。
const CLIP_STRETCH_GLOBAL := &"zone_clip_stretch"
## 開場的圈比場地大一截（場地半徑 × 1.42 再多 0.5 公尺）：第一圈開始縮之後要過一會兒，圈邊才會進到場內。
const FULL_RADIUS_RATIO := 1.42
const FULL_RADIUS_EXTRA := 0.5
## 隨機取點最多試幾次。
const RANDOM_POINT_TRIES := 30
## 圈心離洞（Hazard）至少多遠，縮到最後圈裡才有地方站。
const HAZARD_CLEARANCE := 1.5
## 隨機挑點要離立著的木箱至少多遠（公尺）：史萊姆半徑 0.6 再多留一點，AI 閒晃、復活、出書、出問號箱才不會落在木箱上。
const CRATE_CLEARANCE := 1.0
## 收掉圈外撿取物時冒的煙（assets/vfx 底下的資料夾名）與寬度（公尺）。
const CLEAR_VFX := "dust-puff"
const CLEAR_VFX_WIDTH := 2.0

## 目前的安全區半徑（公尺，換算成圓的）與圓心（世界座標）。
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
var _lines_material: ShaderMaterial
## 測試用：false 時圈外不扣血。自動試玩的單項測試會把時間往後調、把人隨手擺在圈外，那段關掉；正式遊戲一直是 true。
var lethal := true
## 每一圈縮完的圓心（相對於本節點，y = 0）。第 k 圈從第 k-1 圈縮過來；第 -1 圈是開場蓋住全場的圈。
var _round_centers: Array[Vector3] = []
## 已經預告過、已經開始縮的圈數（只在跨過那一刻發訊號用）。
var _announced_rounds := 0
var _started_rounds := 0
## 這一場的縮圈時刻表（秒）：GameConfig 的三欄乘上這一場的 MatchRules.zone_time_scale。
var _announce_at: Array[float] = []
var _shrink_at: Array[float] = []
var _shrink_end_at: Array[float] = []
## 小擂台（hold_at）：圈固定是場地的幾倍；0 是照時刻表縮。
var _held_ratio := 0.0


func setup(match_manager: MatchManager) -> void:
	_match = match_manager


func _ready() -> void:
	assert(_match != null, "SafeZone 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_match.rules.zone_time_scale > 0.0, "zone_time_scale 要大於 0")
	for time in _cfg.zone_round_announce_at:
		_announce_at.append(time * _match.rules.zone_time_scale)
	for time in _cfg.zone_round_shrink_at:
		_shrink_at.append(time * _match.rules.zone_time_scale)
	for time in _cfg.zone_round_shrink_end_at:
		_shrink_end_at.append(time * _match.rules.zone_time_scale)
	_validate_schedule()
	plan_rounds()
	_build_plane()
	var elapsed := _elapsed()
	_announced_rounds = _rounds_reached(_announce_at, elapsed)
	_started_rounds = _rounds_reached(_shrink_at, elapsed)
	_update_circle(elapsed)


func _process(delta: float) -> void:
	var elapsed := _elapsed()
	_update_circle(elapsed)
	_emit_round_signals(elapsed)

	if not _match.is_running():
		return
	if _started_rounds > 0:
		_clear_pickups_outside()
	# 突然死亡預告時大家停手，走不回圈裡：預告結束才開始算。
	if lethal and not SuddenDeath.is_truce(get_tree()):
		burn_outsiders(delta)


## 小擂台：圈從現在起固定是場地的 ratio 倍、圓心在場地中心，馬上畫出來，之後不預告也不再縮。圈外照平常扣血。
func hold_at(ratio: float) -> void:
	assert(ratio > 0.0 and ratio <= 1.0, "固定的圈要比場地小：%.2f" % ratio)
	_held_ratio = ratio
	_update_circle(_elapsed())


## 重新抽每一圈的圓心。開場呼叫一次；測試也會呼叫，多抽幾次檢查每次都合規矩。
func plan_rounds() -> void:
	_round_centers.clear()
	var previous_center := Vector3.ZERO
	var previous_radius := _full_radius()
	for k in round_count():
		var round_radius := radius_of_round(k)
		var chosen := _pick_round_center(previous_center, previous_radius - round_radius, round_radius)
		_round_centers.append(chosen)
		previous_center = chosen
		previous_radius = round_radius


## 縮圈時刻表有幾圈。
func round_count() -> int:
	return _cfg.zone_round_ratio.size()


## 第 k 圈縮完的圓心（世界座標）。
func round_center(k: int) -> Vector3:
	return global_position + _round_centers[k]


## 對戰過了 elapsed 秒時，安全區半徑應該是多少。
func radius_at(elapsed: float) -> float:
	if _held_ratio > 0.0:
		return ArenaBounds.radius * _held_ratio
	var started := _rounds_reached(_shrink_at, elapsed)
	if started == 0:
		return _full_radius()
	var k := started - 1
	return lerpf(radius_of_round(k - 1), radius_of_round(k), _shrink_progress(k, elapsed))


## 對戰過了 elapsed 秒時，安全區圓心在哪（世界座標）。
func center_at(elapsed: float) -> Vector3:
	if _held_ratio > 0.0:
		return global_position
	var started := _rounds_reached(_shrink_at, elapsed)
	if started == 0:
		return global_position
	var k := started - 1
	return global_position + _round_local_center(k - 1).lerp(_round_centers[k], _shrink_progress(k, elapsed))


## 對戰已經過了幾秒（AI 用來看幾秒後的圈在哪）。
func match_elapsed() -> float:
	return _elapsed()


## 已經預告的下一圈（白線）還有幾秒開始縮：正在縮就是 0 以下；沒有預告中的圈就是 INF。
func seconds_until_shrink() -> float:
	var now := _elapsed()
	var pending := _pending_round(now)
	if pending < 0:
		return INF
	return _shrink_at[pending] - now


func is_inside(point: Vector3) -> bool:
	return ArenaBounds.oval_contains(center, radius, point)


## 在「安全區 ∩ 場地」裡隨機挑一點，離圈的邊緣與牆都至少 margin 公尺，也不落在木箱上（CRATE_CLEARANCE）。
func random_point_inside(margin: float) -> Vector3:
	return _random_point_in(center, radius, margin)


## 跟 random_point_inside 一樣，但已經預告了下一圈（白線）就挑在下一圈裡：
## 縮圈途中的每一刻，圈都整個蓋住下一圈，所以挑在這裡的點在縮完之前都不會被圈邊掃到（復活點用）。
func random_point_safe(margin: float) -> Vector3:
	if has_next:
		return _random_point_in(next_center, next_radius, margin)
	return random_point_inside(margin)


func _random_point_in(circle_center: Vector3, circle_radius: float, margin: float) -> Vector3:
	var stretch := ArenaBounds.axes_of(1.0)
	var reach_x := maxf(circle_radius * stretch.x - margin, 0.0)
	var reach_z := maxf(circle_radius * stretch.y - margin, 0.0)
	var local_center := circle_center - global_position
	var point := local_center
	for i in RANDOM_POINT_TRIES:
		var angle := randf() * TAU
		var share := sqrt(randf())
		point = local_center + Vector3(cos(angle) * (share * reach_x), 0.0, sin(angle) * (share * reach_z))
		if ArenaBounds.contains(point, margin) and not Crate.blocks(get_tree(), global_position + point, CRATE_CLEARANCE) and Hazard.deadly_at(get_tree(), global_position + point, CRATE_CLEARANCE) == null:
			return global_position + point
	# 試了這麼多次都落在場地外：退回圓心（圓心一定在地板上，也一定在圈內；剛好是石頭就挪到旁邊）。
	return Hazard.safe_point(get_tree(), ArenaObstacles.settle(circle_center, CRATE_CLEARANCE), CRATE_CLEARANCE)


## 對戰已經過了幾秒。加時賽 time_left 停在 0，所以圈會停在當時的位置與大小。
func _elapsed() -> float:
	return _cfg.match_duration - _match.time_left


func _full_radius() -> float:
	return ArenaBounds.radius * FULL_RADIUS_RATIO + FULL_RADIUS_EXTRA


## 第 k 圈縮完的半徑（公尺）；k = -1 是開場的全場圈。
func radius_of_round(k: int) -> float:
	return _full_radius() if k < 0 else ArenaBounds.radius * _cfg.zone_round_ratio[k]


## 第 k 圈縮完的圓心（相對於本節點）；k = -1 是場地中心。
func _round_local_center(k: int) -> Vector3:
	return Vector3.ZERO if k < 0 else _round_centers[k]


## 第 k 圈縮了幾成（0 到 1）。
func _shrink_progress(k: int, elapsed: float) -> float:
	var start := _shrink_at[k]
	var duration := _shrink_end_at[k] - start
	return clampf((elapsed - start) / duration, 0.0, 1.0)


## 時刻表 times 裡有幾個時間點已經到了（times 由小到大）。
func _rounds_reached(times: Array[float], elapsed: float) -> int:
	var count := 0
	for time in times:
		if elapsed >= time:
			count += 1
	return count


## 下一圈的圓心：離上一圈圓心不超過 reach（整圈落在上一圈裡），
## 而且離場地中心不超過「場地半徑 − 這一圈的半徑」（整圈落在地板上）。在兩者交集裡均勻亂抽。
func _pick_round_center(previous_center: Vector3, reach: float, round_radius: float) -> Vector3:
	# 壓成圓的比例來抽，抽完再拉回橢圓：大圈小圈同一個比例，在圓裡放得下，在橢圓裡就放得下。
	var room := maxf(ArenaBounds.radius - round_radius, 0.0)
	var from := ArenaBounds.to_round(previous_center)
	# 比這更遠的點一定出場地，不用抽。
	var spread := minf(reach, from.length() + room)
	# 場上有洞：挑離洞夠遠的；前幾圈還挪不開，就挑最不靠近洞的那個。
	var has_hazard := not get_tree().get_nodes_in_group(Hazard.GROUP).is_empty()
	var best := previous_center
	var best_off := INF
	for i in RANDOM_POINT_TRIES:
		var angle := randf() * TAU
		var candidate := from + Vector3(cos(angle), 0.0, sin(angle)) * sqrt(randf()) * spread
		if Vector2(candidate.x, candidate.z).length() <= room:
			var picked := ArenaBounds.from_round(candidate)
			if not has_hazard:
				return picked
			var off := picked.distance_to(Hazard.safe_point(get_tree(), picked, HAZARD_CLEARANCE))
			if off <= 0.0:
				return picked
			if off < best_off:
				best_off = off
				best = picked
	# 抽不到（交集很窄）就沿用上一圈的圓心：它本來就在地板範圍內，也一定在上一圈裡。
	return best


func _update_circle(elapsed: float) -> void:
	radius = radius_at(elapsed)
	center = center_at(elapsed)
	Knockback.zone_shrinking = _held_ratio > 0.0 or _rounds_reached(_shrink_at, elapsed) > 0
	var pending := _pending_round(elapsed)
	has_next = pending >= 0
	if has_next:
		next_radius = radius_of_round(pending)
		next_center = round_center(pending)
	# 第一次預告之前整個場地都安全，圈不用畫出來。
	_plane.visible = _held_ratio > 0.0 or _rounds_reached(_announce_at, elapsed) > 0
	var local_center := center - global_position
	var local_next := next_center - global_position
	_material.set_shader_parameter(&"zone_center", Vector2(local_center.x, local_center.z))
	_material.set_shader_parameter(&"zone_radius", radius)
	_lines_material.set_shader_parameter(&"next_center", Vector2(local_next.x, local_next.z))
	_lines_material.set_shader_parameter(&"next_radius", next_radius if has_next else -1.0)
	# 立著的木箱：有在畫毒圈時，圈外的部分不畫。
	RenderingServer.global_shader_parameter_set(CLIP_STRETCH_GLOBAL, ArenaBounds.axes_of(1.0))
	RenderingServer.global_shader_parameter_set(CLIP_GLOBAL, Vector4(center.x, center.z, radius, 1.0 if _plane.visible else 0.0))


## 已經預告、還沒縮完的那一圈；沒有就回傳 -1。
func _pending_round(elapsed: float) -> int:
	if _held_ratio > 0.0:
		return -1
	for k in round_count():
		if elapsed >= _announce_at[k] and elapsed < _shrink_end_at[k]:
			return k
	return -1


func _emit_round_signals(elapsed: float) -> void:
	if _held_ratio > 0.0:
		return
	var announced := _rounds_reached(_announce_at, elapsed)
	var started := _rounds_reached(_shrink_at, elapsed)
	# 時間往回調（只有測試會這樣做）就直接對齊，不發訊號。
	if announced > _announced_rounds:
		next_zone_announced.emit(_shrink_at[announced - 1] - elapsed)
	if started > _started_rounds:
		shrink_started.emit()
	_announced_rounds = announced
	_started_rounds = started


## 時刻表填錯就直接停下來報錯：時間要照順序、一圈比一圈小、每圈都放得進地板。
func _validate_schedule() -> void:
	var count := round_count()
	assert(count > 0, "縮圈時刻表至少要有一圈")
	assert(
		_announce_at.size() == count
		and _shrink_at.size() == count
		and _shrink_end_at.size() == count,
		"縮圈時刻表每一欄的圈數要一樣",
	)
	assert(_cfg.zone_kill_credit_window >= 0.0, "zone_kill_credit_window 不能是負的")
	# 開場的圈要蓋住整個場地，第一圈開始縮之前才不會有人一開場就在圈外。
	assert(_full_radius() > ArenaBounds.radius, "開場的圈要蓋住整個場地")
	var previous_end := 0.0
	var previous_radius := _full_radius()
	for k in count:
		var announce := _announce_at[k]
		var shrink_at := _shrink_at[k]
		var shrink_end := _shrink_end_at[k]
		assert(
			announce >= previous_end and announce <= shrink_at and shrink_at < shrink_end,
			"縮圈時刻表第 %d 圈：要照「預告 ≤ 開始縮 < 縮完 ≤ 下一圈預告」排" % (k + 1),
		)
		var round_radius := radius_of_round(k)
		assert(
			round_radius > 0.0 and round_radius < previous_radius and round_radius <= ArenaBounds.radius,
			"縮圈時刻表第 %d 圈：半徑要大於 0、比上一圈小、不超過場地半徑" % (k + 1),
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


## 每幀檢查：落地的人在圈外就累積時間扣血（圈不認復活無敵）。
## 人在空中（跳斬、被擊飛）飛過圈外不扣，也不重算。
func burn_outsiders(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or not character.is_grounded():
			continue
		if is_inside(character.global_position):
			character.leave_zone_burn()
			continue
		character.burn_in_zone(delta)


## 離開場景（重開一局、換場景）：把裁切與「縮圈中」關掉，不留到下一個場景。
func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(CLIP_GLOBAL, Vector4.ZERO)
	Knockback.zone_shrinking = false


func _build_plane() -> void:
	_material = ShaderMaterial.new()
	_material.shader = ZONE_SHADER
	_material.set_shader_parameter(&"outside_color", OUTSIDE_COLOR)
	_material.set_shader_parameter(&"stretch", ArenaBounds.axes_of(1.0))
	# 圓盤只蓋場地的地板：牆外的場外區域不蓋，維持原本的樣子。
	var mesh := ArenaBounds.disc_mesh(ArenaBounds.half)
	_plane = MeshInstance3D.new()
	_plane.name = "ZonePlane"
	_plane.mesh = mesh
	_plane.material_override = _material
	# 先畫霧、再畫下一圈的白線（-1），影子與地上的標記最後畫。
	_material.render_priority = -2
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plane.position.y = PLANE_HEIGHT
	_plane.visible = false
	add_child(_plane)
	# 下一圈白線：掛在毒圈平面底下（一起顯示、一起藏），半透明。
	_lines_material = ShaderMaterial.new()
	_lines_material.shader = LINES_SHADER
	_lines_material.set_shader_parameter(&"stretch", ArenaBounds.axes_of(1.0))
	# 比影子、瞄準圈、落點圈都先畫，圈內的那些標記才會蓋在線上面。
	_lines_material.render_priority = -1
	var lines := MeshInstance3D.new()
	lines.name = "ZoneLines"
	lines.mesh = mesh
	lines.material_override = _lines_material
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.position.y = LINES_LIFT
	_plane.add_child(lines)
