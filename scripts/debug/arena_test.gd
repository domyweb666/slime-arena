extends Node
## 圓形場地測試（正常遊玩不會載入）：四種直徑各開一場，查邊界、撞牆反彈、出生點、掉落物取點、縮圈比例、鏡頭、畫面外的箭頭。
## 用法（要開視窗，--headless 的畫面是正方形，鏡頭那幾項會量錯）：godot --path . --resolution 1280x720 res://scenes/debug/ArenaTest.tscn -- --autotest-arena
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const FLAG := "--autotest-arena"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
## 直徑、人數。
const CASES: Array[Vector2i] = [Vector2i(16, 4), Vector2i(20, 6), Vector2i(24, 8), Vector2i(28, 10)]
const POINT_SAMPLES := 300
const EPSILON := 0.001

var _passes := 0
var _failures: Array[String] = []
var _gm: GameManager
var _cfg: GameConfig


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("場地測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_cfg = Cfg.data
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	var view := get_viewport().get_visible_rect().size
	_check(view.x / view.y > 1.7, "畫面是橫的（%.0f x %.0f），鏡頭與箭頭才量得準" % [view.x, view.y])
	_check(is_equal_approx(MatchRules.for_match().arena_diameter, 16.0), "沒指定時直徑 16 公尺")
	_test_bounce_math()
	_test_free_edge_point()
	for case in CASES:
		await _test_case(case.x, case.y)
	print("[arenatest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[arenatest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_case(diameter: int, fighters: int) -> void:
	var tag := "%d 公尺" % diameter
	MatchRules.next = MatchRules.create(fighters, 6, diameter)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await get_tree().create_timer(0.2).timeout
	await _until(func() -> bool: return get_tree().current_scene is GameManager)
	_gm = get_tree().current_scene as GameManager
	for character in _gm.characters:
		character.move_input = Vector2.ZERO
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [_gm.match_manager, _gm.book_spawner, _gm.item_spawner, _gm.stage_events, _gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	_check(is_equal_approx(ArenaBounds.radius, diameter * 0.5) and is_equal_approx(_cfg.arena_half_size, diameter * 0.5), "%s：場地半徑照比賽設定" % tag)
	for count in [4, 6, 8, 10]:
		_test_spawns(count, tag)
	_test_points(tag)
	_test_pits(tag)
	_test_zone(tag)
	await _test_walls(tag)
	await _test_knockback_bounce(tag)
	await _test_camera_and_arrows(tag)


func _test_bounce_math() -> void:
	var head_on := ArenaBounds.bounce(Vector3.RIGHT, Vector3(8, 0, 0))
	_check(head_on.is_equal_approx(Vector3.LEFT), "反彈：正面撞牆原路彈回")
	# 牆在右上 45 度的地方，往右飛：照那一點的法線彈向正上（-Z 是畫面上方，牆在 +X+Z 就彈向 -Z）。
	var slanted := ArenaBounds.bounce(Vector3.RIGHT, Vector3(5, 0, 5))
	_check(slanted.is_equal_approx(Vector3(0, 0, -1)), "反彈：斜的牆照法線反射（%s）" % slanted)
	var ok := true
	for i in 64:
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64.0) * 8.0
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i * 0.37)
		var out := ArenaBounds.bounce(direction, at)
		var into := direction.dot(ArenaBounds.inward(at))
		ok = ok and is_equal_approx(out.length(), 1.0) and is_equal_approx(out.dot(ArenaBounds.inward(at)), absf(into))
	_check(ok, "反彈：64 個方向彈完都往場內、速度不變")


func _test_free_edge_point() -> void:
	var frame := Rect2(0, 0, 1000, 500)
	var straight := EdgeArrows.free_edge_point(frame, Vector2(3000, 250), [] as Array[Rect2])
	_check(straight.distance_to(Vector2(1000, 250)) < 1.0, "箭頭位置：沒擋到就在邊緣正對著的地方")
	var blocker := Rect2(900, 150, 200, 200)
	var moved := EdgeArrows.free_edge_point(frame, Vector2(3000, 250), [blocker] as Array[Rect2])
	_check(moved != Vector2.INF and not EdgeArrows._box_at(moved).intersects(blocker), "箭頭位置：被按鈕擋到就沿邊緣滑開（%s）" % moved)


func _test_spawns(count: int, tag: String) -> void:
	var points := _gm.arena.spawn_points_for(count)
	var nearest := INF
	var inside := true
	for i in points.size():
		inside = inside and ArenaBounds.contains(points[i], _cfg.body_radius)
		for j in i:
			nearest = minf(nearest, points[i].distance_to(points[j]))
	_check(points.size() == count and inside and nearest > _cfg.body_radius * 4.0, "%s：%d 個出生點都在圈內、不重疊（最近 %.1f 公尺）" % [tag, count, nearest])


## 技能書、問號箱、必殺球、炸彈、復活點都從 SafeZone 這兩個函式取點。
func _test_points(tag: String) -> void:
	var inside := true
	var farthest := 0.0
	for i in POINT_SAMPLES:
		for point: Vector3 in [_gm.safe_zone.random_point_inside(1.0), _gm.safe_zone.random_point_safe(1.0)]:
			inside = inside and ArenaBounds.contains(point, 1.0 - EPSILON)
			farthest = maxf(farthest, point.length())
	_check(inside and farthest > ArenaBounds.radius * 0.8, "%s：掉落物與復活點都在場內，也用得到靠邊的地方（最遠 %.1f 公尺）" % [tag, farthest])
	inside = true
	_gm.sudden_death.fighters = _gm.characters.duplicate()
	_gm.player.global_position = Vector3.RIGHT * ArenaBounds.reach(_cfg.body_radius)
	for i in POINT_SAMPLES:
		inside = inside and ArenaBounds.contains(_gm.sudden_death._pick_drop_point(), SuddenDeath.DROP_MARGIN - EPSILON)
	_gm.sudden_death.fighters.clear()
	_check(inside, "%s：瞄著牆邊的人丟的炸彈也落在場內" % tag)


func _test_pits(tag: String) -> void:
	var inside := true
	var found := 0
	for i in 20:
		for cell in _gm.stage_events._pick_pit_cells():
			inside = inside and _gm.arena.has_cell(cell, _cfg.body_radius)
			found += 1
	var size := _gm.arena.cell_size()
	_check(inside and found > 0 and absf(size - Arena.CELL_TARGET_SIZE) < 0.1, "%s：地洞整格在場內，一格大小不隨場地變（%.2f 公尺）" % [tag, size])


func _test_zone(tag: String) -> void:
	var zone := _gm.safe_zone
	var ratio_ok := true
	var nested := true
	for plan in 50:
		zone.plan_rounds()
		var previous_center := Vector3.ZERO
		var previous_radius := zone.radius_of_round(-1)
		for k in zone.round_count():
			var radius := zone.radius_of_round(k)
			ratio_ok = ratio_ok and is_equal_approx(radius / ArenaBounds.radius, _cfg.zone_round_ratio[k])
			var center := zone.round_center(k)
			nested = nested and center.distance_to(previous_center) + radius <= previous_radius + EPSILON
			nested = nested and center.length() + radius <= ArenaBounds.radius + EPSILON
			previous_center = center
			previous_radius = radius
	_check(ratio_ok, "%s：每一圈的半徑是場地半徑的固定比例" % tag)
	_check(nested, "%s：抽 50 次，每一圈都在上一圈與場地裡" % tag)


## 往 16 個方向一直走，走不出圓牆，也走得到牆邊。
func _test_walls(tag: String) -> void:
	var limit := ArenaBounds.reach(_cfg.body_radius)
	var inside := true
	var reached := true
	for i in 16:
		var direction := Vector2.from_angle(TAU * i / 16.0)
		_gm.player.global_position = Vector3(direction.x, 0.0, direction.y) * (limit - 0.5)
		_gm.player.move_input = direction.rotated(0.3)
		await get_tree().create_timer(0.25).timeout
		var far := _gm.player.global_position.length()
		inside = inside and far <= limit + EPSILON
		reached = reached and far > limit - 0.15
	_gm.player.move_input = Vector2.ZERO
	_check(inside and reached, "%s：16 個方向都走到牆邊、走不出去" % tag)
	_gm.player.global_position = Vector3(1, 0, 1).normalized() * (limit - 1.0)
	var target := _gm.player.slash.clamp_target(Vector3(1, 0, 1) * ArenaBounds.radius * 2.0)
	_check(target.length() <= limit + EPSILON and target.length() > limit - 0.1, "%s：跳斬落點不會在場外" % tag)


## 真的把人往斜的牆打飛：彈一次，彈完的方向是法線反射。
func _test_knockback_bounce(tag: String) -> void:
	var victim := _gm.characters[1]
	var normal_side := Vector3(1, 0, 1).normalized()
	for character in _gm.characters:
		character.global_position = -normal_side * ArenaBounds.radius * 0.5
	victim.invuln_left = 0.0
	victim.global_position = normal_side * ArenaBounds.reach(_cfg.body_radius + 0.8)
	var bounces: Array[Vector3] = []
	var on_bounce := func(character: SlimeCharacter) -> void: bounces.append(character.knockback._direction)
	GameEvents.wall_bounced.connect(on_bounce)
	victim.state = SlimeCharacter.State.KNOCKBACK
	victim.knockback.start(Vector3.RIGHT, 0.0, 6.0)
	victim.knockback.arm_crash(_gm.player, null, 0)
	await _until(func() -> bool: return victim.state != SlimeCharacter.State.KNOCKBACK)
	GameEvents.wall_bounced.disconnect(on_bounce)
	var turned := bounces.size() == 1 and bounces[0].z < -0.6 and bounces[0].dot(normal_side) < 0.0
	_check(turned and ArenaBounds.contains(victim.global_position, _cfg.body_radius - EPSILON), "%s：往斜的牆打飛，照法線彈回場內（%s）" % [tag, bounces])


func _test_camera_and_arrows(tag: String) -> void:
	var arrows := _gm.hud.find_child("EdgeArrows", true, false) as EdgeArrows
	var limit := ArenaBounds.reach(_cfg.body_radius)
	var view := get_viewport().get_visible_rect()
	var plate := _gm.hud._timer_label.get_global_rect()
	var overlay := arrows._overlay
	var clear := true
	var in_view := true
	var few := true
	var only_hidden := true
	var most := 0
	for i in 16:
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		# 自己在邊上，其他人全部在對面。
		_gm.player.global_position = direction * limit
		for k in range(1, _gm.characters.size()):
			_gm.characters[k].global_position = -direction.rotated(Vector3.UP, 0.12 * (k - _gm.characters.size() * 0.5)) * (limit - 0.5)
		_gm.camera_rig.snap_to_target()
		await get_tree().process_frame
		await get_tree().process_frame
		in_view = in_view and view.has_point(_gm.camera_rig.camera.unproject_position(_gm.player.visual.middle_point()))
		clear = clear and not overlay.tag_rect(_gm.player).intersects(plate)
		few = few and arrows.arrows.size() <= EdgeArrows.MAX_ARROWS
		most = maxi(most, arrows.arrows.size())
		for arrow in arrows.arrows:
			var box := EdgeArrows._box_at(arrow["at"])
			only_hidden = only_hidden and not overlay.is_on_screen(arrow["character"])
			for character in _gm.characters:
				clear = clear and not (overlay.is_on_screen(character) and overlay.tag_rect(character).intersects(box))
			for control in arrows._blockers:
				clear = clear and not (control.is_visible_in_tree() and control.get_global_rect().intersects(box))
	_check(in_view, "%s：站在牆邊 16 個位置，自己都在畫面裡" % tag)
	_check(clear, "%s：名字沒被時間牌蓋住，箭頭沒蓋到搖桿、按鈕、時間牌、別人的血條" % tag)
	_check(few and only_hidden and (most == EdgeArrows.MAX_ARROWS or ArenaBounds.radius < 14.0), "%s：箭頭只指畫面外的人，最多 %d 個（實際最多 %d）" % [tag, EdgeArrows.MAX_ARROWS, most])

	await _test_slash_in_view(tag)

	# 下一圈整個在畫面外：自己身邊要有箭頭往那裡指；走進去就收掉。
	var zone := _gm.safe_zone
	_gm.player.global_position = Vector3.LEFT * limit
	_gm.camera_rig.snap_to_target()
	zone.process_mode = Node.PROCESS_MODE_DISABLED
	zone.has_next = true
	zone.next_radius = 1.0
	zone.next_center = Vector3.RIGHT * 200.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(arrows.zone_direction.x > 0.9, "%s：安全區在畫面外時指得出方向（%s）" % [tag, arrows.zone_direction])
	zone.next_center = _gm.player.global_position
	await get_tree().process_frame
	await get_tree().process_frame
	_check(arrows.zone_direction == Vector2.ZERO, "%s：已經在安全區裡就不指" % tag)


## 站在場上各處，往八個方向跳滿射程（或跳到牆邊），落點都還在畫面裡；一路跑著也一樣。
func _test_slash_in_view(tag: String) -> void:
	var rig := _gm.camera_rig
	var view := get_viewport().get_visible_rect()
	var limit := ArenaBounds.reach(_cfg.body_radius)
	var least := INF
	for i in 8:
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)
		for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			_gm.player.global_position = side * limit * share
			rig.snap_to_target()
			await get_tree().process_frame
			least = minf(least, _nearest_landing(view))
	_check(least > 0.0, "%s：站著往四面八方跳滿射程，落點都在畫面裡（最近離邊 %.0f 像素）" % [tag, least])
	least = INF
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		_gm.player.global_position = -direction * limit
		rig.snap_to_target()
		_gm.player.move_input = Vector2(direction.x, direction.z)
		while _gm.player.global_position.dot(direction) < limit - 1.0:
			await get_tree().process_frame
			least = minf(least, _nearest_landing(view))
	_gm.player.move_input = Vector2.ZERO
	_check(least > 0.0, "%s：跑過整個場地的途中，落點也都在畫面裡（最近離邊 %.0f 像素）" % [tag, least])


## 往八個方向跳滿射程的落點，離畫面邊最近的有幾像素（負的就是在畫面外）。
func _nearest_landing(view: Rect2) -> float:
	var least := INF
	for i in 8:
		var far := _gm.player.global_position + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * 50.0
		var at := _gm.camera_rig.camera.unproject_position(_gm.player.slash.clamp_target(far))
		least = minf(least, minf(minf(at.x, view.end.x - at.x), minf(at.y, view.end.y - at.y)))
	return least


func _until(condition: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
	else:
		_failures.append(label)
	print("[arenatest] %s: %s" % ["PASS" if condition else "FAIL", label])
