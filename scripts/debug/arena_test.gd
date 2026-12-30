extends Node
## 場地測試（正常遊玩不會載入）：四種直徑各開一場，28 公尺舊的圓形與羅馬第二版（橢圓、有柱子）都開，查邊界、撞牆反彈、出生點、掉落物取點、縮圈比例、鏡頭、畫面外的箭頭。
## 用法（要開視窗，--headless 的畫面是正方形，鏡頭那幾項會量錯）：godot --path . --resolution 1280x720 res://scenes/debug/ArenaTest.tscn -- --autotest-arena
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const FLAG := "--autotest-arena"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
## 直徑、人數。
const CASES: Array[Vector2i] = [Vector2i(16, 4), Vector2i(20, 6), Vector2i(24, 8), Vector2i(28, 10)]
const POINT_SAMPLES := 300
const EPSILON := 0.001
## 羅馬場地插在沙裡的四面盾：凸出毒圈的紅色地面，量顏色時避開。
const SHIELDS: Array[Vector3] = [Vector3(-5.2, 0, -1.3), Vector3(5.2, 0, -1.5), Vector3(8.6, 0, 3.9), Vector3(-13.2, 0, 3.6)]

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
	for is_rome: bool in [false, true]:
		ArenaDressing.rome_v2 = is_rome
		for case in CASES:
			if is_rome and not ArenaDressing.uses_rome_v2(case.x):
				_test_same_as_before(case.x)
				continue
			await _test_case(case.x, case.y)
	await _test_rome()
	print("[arenatest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[arenatest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_case(diameter: int, fighters: int) -> void:
	var tag := "%d 公尺%s" % [diameter, "橢圓" if ArenaDressing.uses_rome_v2(diameter) else ""]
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
	for node: Node in [_gm.match_manager, _gm.book_spawner, _gm.item_spawner, _gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	_check(is_equal_approx(ArenaBounds.radius, diameter * 0.5) and is_equal_approx(_cfg.arena_half_size, diameter * 0.5), "%s：場地半徑照比賽設定" % tag)
	for count in [4, 6, 8, 10]:
		_test_spawns(count, tag)
	_test_points(tag)
	_test_cells(tag)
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
			farthest = maxf(farthest, ArenaBounds.to_round(point).length())
			inside = inside and not ArenaObstacles.blocks_point(point, _cfg.body_radius)
	_check(inside and farthest > ArenaBounds.radius * 0.8, "%s：掉落物與復活點都在場內，也用得到靠邊的地方（最遠 %.1f 公尺）" % [tag, farthest])
	inside = true
	_gm.sudden_death.fighters = _gm.characters.duplicate()
	_gm.player.global_position = ArenaBounds.rim(Vector3.RIGHT, _cfg.body_radius)
	for i in POINT_SAMPLES:
		inside = inside and ArenaBounds.contains(_gm.sudden_death._pick_drop_point(), SuddenDeath.DROP_MARGIN - EPSILON)
	_gm.sudden_death.fighters.clear()
	_check(inside, "%s：瞄著牆邊的人丟的炸彈也落在場內" % tag)


func _test_cells(tag: String) -> void:
	var size := _gm.arena.cell_size()
	_check(absf(size - Arena.CELL_TARGET_SIZE) < 0.1, "%s：一格大小不隨場地變（%.2f 公尺）" % [tag, size])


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
			# 橢圓的圈跟場地同一個比例，壓成圓再比。
			var center := ArenaBounds.to_round(zone.round_center(k))
			nested = nested and center.distance_to(previous_center) + radius <= previous_radius + EPSILON
			nested = nested and center.length() + radius <= ArenaBounds.radius + EPSILON
			previous_center = center
			previous_radius = radius
	_check(ratio_ok, "%s：每一圈的半徑是場地半徑的固定比例" % tag)
	_check(nested, "%s：抽 50 次，每一圈都在上一圈與場地裡" % tag)


## 往 16 個方向一直走，走不出圓牆，也走得到牆邊。
func _test_walls(tag: String) -> void:
	var body := _cfg.body_radius
	var inside := true
	var reached := true
	for i in 16:
		var direction := Vector2.from_angle(TAU * i / 16.0)
		_gm.player.global_position = ArenaBounds.rim(Vector3(direction.x, 0.0, direction.y), body + 0.5)
		_gm.player.move_input = direction.rotated(0.3)
		await get_tree().create_timer(0.25).timeout
		var gap := ArenaBounds.wall_gap(_gm.player.global_position)
		inside = inside and gap >= body - EPSILON
		reached = reached and gap < body + 0.15
	_gm.player.move_input = Vector2.ZERO
	_check(inside and reached, "%s：16 個方向都走到牆邊、走不出去" % tag)
	_gm.player.global_position = ArenaBounds.rim(Vector3(1, 0, 1).normalized(), body + 1.0)
	var target := _gm.player.slash.clamp_target(Vector3(1, 0, 1) * ArenaBounds.radius * 2.0)
	var target_gap := ArenaBounds.wall_gap(target)
	_check(target_gap >= body - EPSILON and target_gap < body + 0.1, "%s：跳斬落點不會在場外" % tag)


## 真的把人往斜的牆打飛：彈一次，彈完的方向是法線反射。
func _test_knockback_bounce(tag: String) -> void:
	var victim := _gm.characters[1]
	var normal_side := Vector3(1, 0, 1).normalized()
	for character in _gm.characters:
		character.global_position = ArenaBounds.rim(-normal_side) * 0.5
	victim.invuln_left = 0.0
	victim.global_position = ArenaBounds.rim(normal_side, _cfg.body_radius + 0.8)
	var bounces: Array[Vector3] = []
	var on_bounce := func(character: SlimeCharacter) -> void: bounces.append(character.knockback._direction)
	GameEvents.wall_bounced.connect(on_bounce)
	victim.state = SlimeCharacter.State.KNOCKBACK
	victim.knockback.start(Vector3.RIGHT, 0.0, 6.0)
	victim.knockback.arm_crash(_gm.player, null, 0)
	await _until(func() -> bool: return victim.state != SlimeCharacter.State.KNOCKBACK)
	GameEvents.wall_bounced.disconnect(on_bounce)
	# 橢圓在這裡的牆比較平，彈完沒有那麼往上；照撞到那一點的法線都算得出來。
	var turned := bounces.size() == 1 and bounces[0].z < -0.6 and (bounces[0].dot(normal_side) < 0.0)
	_check(turned and ArenaBounds.contains(victim.global_position, _cfg.body_radius - EPSILON), "%s：往斜的牆打飛，照法線彈回場內（%s）" % [tag, bounces])


func _test_camera_and_arrows(tag: String) -> void:
	var arrows := _gm.hud.find_child("EdgeArrows", true, false) as EdgeArrows
	var body := _cfg.body_radius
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
		_gm.player.global_position = ArenaBounds.rim(direction, body)
		for k in range(1, _gm.characters.size()):
			_gm.characters[k].global_position = ArenaBounds.rim(-direction.rotated(Vector3.UP, 0.12 * (k - _gm.characters.size() * 0.5)), body + 0.5)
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

	# 靠下牆（靠鏡頭那側）：擋到自己的前排觀眾換成會淡的材質；回場中央就換回原本的。
	var fade := _gm.camera_rig.occluders
	_gm.player.global_position = ArenaBounds.rim(Vector3.BACK, body)
	_gm.camera_rig.snap_to_target()
	await get_tree().create_timer(0.5).timeout
	var faded := fade.is_swapped() and is_equal_approx(fade.strength, 1.0)
	var parts := fade.part_count()
	_gm.player.global_position = Vector3.ZERO
	_gm.camera_rig.snap_to_target()
	await get_tree().create_timer(0.5).timeout
	_check(faded and parts > 0 and not fade.is_swapped() and fade.strength == 0.0, "%s：靠下牆時前排觀眾淡掉（%d 塊），離開就換回來" % [tag, parts])

	await _test_slash_in_view(tag)

	# 下一圈整個在畫面外：自己身邊要有箭頭往那裡指；走進去就收掉。
	var zone := _gm.safe_zone
	_gm.player.global_position = ArenaBounds.rim(Vector3.LEFT, body)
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


## 瞄準時（鏡頭會拉遠）站在場上各處，往八個方向跳滿射程（或跳到牆邊），落點都還在畫面裡；一路跑著也一樣。
func _test_slash_in_view(tag: String) -> void:
	var rig := _gm.camera_rig
	var view := get_viewport().get_visible_rect()
	var body := _cfg.body_radius
	var least := INF
	_gm.player.slash.is_aiming = true
	for i in 8:
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)
		for share: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			_gm.player.global_position = ArenaObstacles.settle(ArenaBounds.rim(side, body) * share, body)
			rig.snap_to_target()
			await get_tree().process_frame
			least = minf(least, _nearest_landing(view))
	_check(least > 0.0, "%s：站著往四面八方跳滿射程，落點都在畫面裡（最近離邊 %.0f 像素）" % [tag, least])
	least = INF
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		# 羅馬第二版的左右兩邊各有一座石碑：從旁邊跑過去。
		var aside := Vector3(0.0, 0.0, 2.5) if direction.x != 0.0 and not ArenaBounds.is_round() else Vector3.ZERO
		_gm.player.global_position = ArenaBounds.clamp_point(ArenaBounds.rim(-direction, body) + aside, body)
		rig.snap_to_target()
		_gm.player.move_input = Vector2(direction.x, direction.z)
		while ArenaBounds.distance_to_wall(_gm.player.global_position, direction, body) > 1.0:
			await get_tree().process_frame
			least = minf(least, _nearest_landing(view))
	_gm.player.move_input = Vector2.ZERO
	_gm.player.slash.is_aiming = false
	_check(least > 0.0, "%s：跑過整個場地的途中，落點也都在畫面裡（最近離邊 %.0f 像素）" % [tag, least])


## 往八個方向跳滿射程的落點，離畫面邊最近的有幾像素（負的就是在畫面外）。
func _nearest_landing(view: Rect2) -> float:
	var least := INF
	for i in 8:
		var far := _gm.player.global_position + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * 50.0
		var at := _gm.camera_rig.camera.unproject_position(_gm.player.slash.clamp_target(far))
		least = minf(least, minf(minf(at.x, view.end.x - at.x), minf(at.y, view.end.y - at.y)))
	return least


## 羅馬第二版打開時，另外三個場地還是一樣大的正圓、沒有石頭。數值是改成橢圓之前的算法。
func _test_same_as_before(diameter: int) -> void:
	ArenaBounds.set_diameter(diameter)
	var limit := diameter * 0.5 - _cfg.body_radius
	var same := ArenaBounds.is_round() and ArenaObstacles.blocks.is_empty() and is_equal_approx(ArenaBounds.reach(_cfg.body_radius), limit)
	for i in 200:
		var at := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * diameter
		var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		same = same and ArenaBounds.contains(at, _cfg.body_radius) == (Vector2(at.x, at.z).length() <= limit)
		same = same and ArenaBounds.clamp_point(at, _cfg.body_radius) == at.limit_length(limit)
		same = same and ArenaBounds.inward(at) == -at.normalized()
		same = same and ArenaObstacles.settle(at, 0.6) == at and ArenaObstacles.distance_along(at, way, 0.6, 20.0) == INF
	_check(same, "%d 公尺：新場地打開時還是原本的圓，邊界算法一字不差" % diameter)


# ---------- 羅馬第二版：橢圓與石頭 ----------

func _test_rome() -> void:
	_test_oval_math()
	_test_stones()
	await _test_oval_zone()
	await _test_walk_around_stones()
	await _test_bounce_off_stone()
	await _test_jump_over_stone()
	await _test_stuck_in_stone()
	await _test_spear_and_stone()
	await _test_body_by_stone()
	_check(is_equal_approx(_gm.camera_rig._view_size, Cfg.data.camera_size_rome), "橢圓：鏡頭涵蓋 %.1f 公尺" % Cfg.data.camera_size_rome)


## 拿牆上密密麻麻的點當標準答案，比「離牆多遠、最近的點、法線」。
func _test_oval_math() -> void:
	var half := ArenaBounds.half
	_check(is_equal_approx(half.x, 18.0) and is_equal_approx(half.y, 10.9), "橢圓：橫 18、直 10.9 公尺")
	var worst_gap := 0.0
	var worst_side := 0.0
	var worst_clamp := 0.0
	for i in 300:
		var at := Vector3(randf_range(-20.0, 20.0), 0.0, randf_range(-13.0, 13.0))
		var nearest := INF
		var rim_at := Vector2.ZERO
		for k in 7200:
			var edge := Vector2.from_angle(TAU * k / 7200.0) * half
			var distance := edge.distance_squared_to(Vector2(at.x, at.z))
			if distance < nearest:
				nearest = distance
				rim_at = edge
		var is_in := Vector2(at.x / half.x, at.z / half.y).length() <= 1.0
		var truth := sqrt(nearest) * (1.0 if is_in else -1.0)
		worst_gap = maxf(worst_gap, absf(ArenaBounds.wall_gap(at) - truth))
		if absf(truth) > 0.6 and absf(truth) < 3.0:
			var normal := (Vector3(rim_at.x, 0.0, rim_at.y) - at).normalized() * (-1.0 if is_in else 1.0)
			worst_side = maxf(worst_side, normal.angle_to(ArenaBounds.inward(at)))
		if ArenaBounds.contains(at, 0.6) != (truth >= 0.6) and absf(truth - 0.6) > 0.005:
			worst_gap = INF
		if truth < 0.6:
			worst_clamp = maxf(worst_clamp, absf(ArenaBounds.wall_gap(ArenaBounds.clamp_point(at, 0.6)) - 0.6))
	_check(worst_gap < 0.005, "橢圓：離牆多遠、牆內牆外都對（最多差 %.4f 公尺）" % worst_gap)
	_check(worst_side < 0.02, "橢圓：牆的法線都對（最多差 %.4f 弧度）" % worst_side)
	_check(worst_clamp < 0.005, "橢圓：夾回場內剛好離牆 0.6 公尺（最多差 %.4f）" % worst_clamp)
	var straight := ArenaBounds.bounce(Vector3.RIGHT, Vector3(18, 0, 0)).is_equal_approx(Vector3.LEFT)
	straight = straight and ArenaBounds.bounce(Vector3.BACK, Vector3(0, 0, 10.9)).is_equal_approx(Vector3.FORWARD)
	_check(straight, "橢圓：正面撞左右、上下的牆都原路彈回")
	var flat := Vector3(12.0, 0.0, 10.9 * sqrt(1.0 - 144.0 / 324.0))
	var normal_there := -Vector3(flat.x / 324.0, 0.0, flat.z / 118.81).normalized()
	_check(ArenaBounds.bounce(Vector3.RIGHT, flat).is_equal_approx(Vector3.RIGHT.bounce(normal_there)), "橢圓：斜的牆照那一點的法線反射")
	var ray := true
	for i in 64:
		var from := ArenaBounds.rim(Vector3.RIGHT.rotated(Vector3.UP, i), 0.7) * randf()
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64.0)
		ray = ray and absf(ArenaBounds.wall_gap(from + way * ArenaBounds.distance_to_wall(from, way, 0.6)) - 0.6) < 0.03
	_check(ray, "橢圓：往 64 個方向走到牆的距離都對")


func _test_stones() -> void:
	var body := _cfg.body_radius
	var free := true
	for count in range(4, 11):
		for point in _gm.arena.spawn_points_for(count):
			free = free and ArenaBounds.contains(point, body) and not ArenaObstacles.blocks_point(point, body + 0.5)
	_check(free, "石頭：4 到 10 人的出生點都在場內、旁邊沒有石頭")
	var clear := true
	var moved_most := 0.0
	for i in 4000:
		var at := Vector3(randf_range(-18.0, 18.0), 0.0, randf_range(-11.0, 11.0))
		at = ArenaBounds.clamp_point(at, body)
		var settled := ArenaObstacles.settle(at, body)
		clear = clear and ArenaBounds.contains(settled, body - EPSILON) and not ArenaObstacles.blocks_point(settled, body - EPSILON)
		clear = clear and (settled == at or ArenaObstacles.blocks_point(at, body))
		moved_most = maxf(moved_most, settled.distance_to(at))
	_check(clear and moved_most < 2.2, "石頭：落點都推到旁邊的空地，本來就空的不動（最多推 %.2f 公尺）" % moved_most)


## 畫出來的圈（霧暫時換成不透明的純藍，截圖看哪裡是藍的）跟判定要一樣：在圈邊裡外各取點。
func _test_oval_zone() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var zone := _gm.safe_zone
	zone.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.hud.visible = false
	# 兩張圖逐點比，像素濾鏡會把一點點晃動放大成一整階，先收掉。
	for filter in _gm.find_children("*", "PixelFilter", true, false):
		(filter as PixelFilter).visible = false
	# 牆墩上的火會擋到後面的地板。
	var fires := _gm.arena.find_children("Fire_*", "MeshInstance3D", true, false)
	for fire: MeshInstance3D in fires:
		fire.visible = false
	for character in _gm.characters:
		character.visible = false
	zone._material.set_shader_parameter(&"outside_color", Color.BLUE)
	zone._material.set_shader_parameter(&"thickness", 1.0)
	var checked := 0
	var matched := 0
	for elapsed: float in [70.0, 82.0, 100.0]:
		_gm.match_manager.time_left = _cfg.match_duration - elapsed
		zone._update_circle(elapsed)
		# 下一圈的白線位置隨機，會剛好畫過要看的點：這裡只比毒霧。
		zone._lines_material.set_shader_parameter(&"next_radius", -1.0)
		var axes := ArenaBounds.axes_of(zone.radius)
		for i in 32:
			var edge := zone.center + Vector3(cos(TAU * i / 32.0) * axes.x, 0.0, sin(TAU * i / 32.0) * axes.y)
			_gm.player.global_position = ArenaObstacles.settle(ArenaBounds.clamp_point(edge, 1.0), 1.0)
			_gm.camera_rig.snap_to_target()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			for step: float in [-0.7, 0.7]:
				var at := edge - ArenaBounds.oval_inward(zone.center, zone.radius, edge) * step
				# 靠鏡頭那邊的牆墩、柱子、橫梁會擋住後面的地板：往鏡頭這邊 5 公尺內有石頭就不看這一點。
				if not ArenaBounds.contains(at, 0.3) or not ArenaBounds.contains(at + Vector3.BACK * 2.0) or range(11).any(func(k: int) -> bool: return ArenaObstacles.blocks_point(at + Vector3.BACK * 0.5 * k, 1.2)):
					continue
				if SHIELDS.any(func(shield: Vector3) -> bool: return shield.distance_to(at) < 1.2):
					continue
				var pixel := _gm.camera_rig.camera.unproject_position(at + Vector3.UP * SafeZone.PLANE_HEIGHT)
				if not get_viewport().get_visible_rect().grow(-4.0).has_point(pixel):
					continue
				var scale_up := Vector2(image.get_size()) / get_viewport().get_visible_rect().size
				var color := image.get_pixelv(Vector2i(pixel * scale_up))
				var is_fog := color.b > 0.3 and color.r < 0.1 and color.g < 0.1
				checked += 1
				if is_fog != zone.is_inside(at):
					matched += 1
				else:
					print("[arenatest] 圈不一致：%s 差 %.1f 霧=%s 顏色 %s" % [at, step, is_fog, color])
	zone._material.set_shader_parameter(&"outside_color", SafeZone.OUTSIDE_COLOR)
	zone._material.set_shader_parameter(&"thickness", null)
	_gm.hud.visible = true
	for filter in _gm.find_children("*", "PixelFilter", true, false):
		(filter as PixelFilter).visible = true
	for fire: MeshInstance3D in fires:
		fire.visible = true
	for character in _gm.characters:
		character.visible = true
	_check(checked > 30 and matched == checked, "橢圓：縮圈畫的跟判定一樣（圈邊裡外 0.7 公尺，%d／%d 點）" % [matched, checked])


func _alone(at: Vector3) -> SlimeCharacter:
	var who := _gm.characters[1]
	for character in _gm.characters:
		character.global_position = ArenaBounds.rim(Vector3.BACK, 1.0)
		character.move_input = Vector2.ZERO
		character.velocity = Vector3.ZERO
	who.state = SlimeCharacter.State.FREE
	who.invuln_left = 0.0
	who.global_position = at
	return who


## 直直走會被每一塊石頭擋住；電腦走會繞過去。
func _test_walk_around_stones() -> void:
	var blocked := true
	var arrived := true
	var slowest := 0.0
	for block in ArenaObstacles.blocks:
		var middle := Vector3(block.center.x, 0.0, block.center.y)
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var from := ArenaObstacles.settle(ArenaBounds.clamp_point(middle - way * 3.2, 0.7), 0.7)
			var to := ArenaObstacles.settle(ArenaBounds.clamp_point(middle + way * 3.2, 0.7), 0.7)
			var who := _alone(from)
			var walk := (middle - from).normalized()
			who.move_input = Vector2(walk.x, walk.z)
			await get_tree().create_timer(0.7).timeout
			blocked = blocked and not ArenaObstacles.push_out(who.global_position, _cfg.body_radius - 0.02).distance_to(who.global_position) > 0.0
			who = _alone(from)
			var brain: AIController = who.find_children("*", "AIController", false, false)[0]
			brain._steer_commit = 0.0
			var clock := 0.0
			while who.flat_distance_to(to) > 0.6 and clock < 5.0:
				var toward := to - who.global_position
				toward.y = 0.0
				brain._set_move(toward.normalized())
				await get_tree().process_frame
				clock += get_process_delta_time()
			slowest = maxf(slowest, clock)
			if clock >= 5.0:
				print("[arenatest] 沒繞過去：從 %s 到 %s，停在 %s" % [from, to, who.global_position])
			arrived = arrived and clock < 5.0
	_alone(Vector3.ZERO)
	_check(blocked, "石頭：從四面走過去都被擋住")
	_check(arrived, "石頭：電腦從四面都繞得過去（最慢 %.1f 秒）" % slowest)


func _test_bounce_off_stone() -> void:
	# 從左邊往右飛，撞右邊石碑的底座。
	var who := _alone(Vector3(7.5, 0.0, 0.4))
	var bounces: Array[Vector3] = []
	var on_bounce := func(character: SlimeCharacter) -> void: bounces.append(character.knockback._direction)
	GameEvents.wall_bounced.connect(on_bounce)
	who.state = SlimeCharacter.State.KNOCKBACK
	who.knockback.start(Vector3.RIGHT, 0.0, 6.0)
	who.knockback.arm_crash(_gm.player, null, 0)
	await _until(func() -> bool: return who.state != SlimeCharacter.State.KNOCKBACK)
	GameEvents.wall_bounced.disconnect(on_bounce)
	_check(bounces.size() == 1 and bounces[0].x < -0.9 and who.global_position.x < 8.0, "石頭：被打飛撞到石碑會彈回來（%s，停在 %s）" % [bounces, who.global_position])


func _test_jump_over_stone() -> void:
	var who := _alone(Vector3(6.7, 0.0, -2.6))
	who.slash.reset()
	who.slash.release_toward(Vector3(0.0, 0.0, -4.3))
	await _until(func() -> bool: return who.state == SlimeCharacter.State.FREE)
	_check(who.flat_distance_to(Vector3(6.7, 0.0, -6.9)) < 0.3, "石頭：跳斬跳得過斷柱（落在 %s）" % who.global_position)
	who = _alone(Vector3(6.7, 0.0, -1.6))
	who.slash.reset()
	who.slash.release_toward(Vector3(0.0, 0.0, -3.1))
	await _until(func() -> bool: return who.state == SlimeCharacter.State.FREE)
	_check(not ArenaObstacles.blocks_point(who.global_position, _cfg.body_radius - 0.01) and who.global_position.z < -3.0, "石頭：瞄著柱子跳會落在旁邊（%s）" % who.global_position)


## 在柱子正上方被打下來：很快推出來，不會卡在裡面。
func _test_stuck_in_stone() -> void:
	var who := _alone(Vector3(6.7, 0.0, -4.7))
	who.push_away(Vector3.RIGHT, 1.0)
	await _until(func() -> bool: return who.state == SlimeCharacter.State.FREE)
	await get_tree().create_timer(0.3).timeout
	_check(not ArenaObstacles.blocks_point(who.global_position, _cfg.body_radius - 0.02), "石頭：在柱子上面被打下來會推到外面（%s）" % who.global_position)


func _test_spear_and_stone() -> void:
	var data := PlayerSkill.entry("spear")
	# 高的（右邊雄鷹碑）擋得住，矮的（右上倒著的柱身）飛得過去。
	var stopped: Array[float] = []
	for throw: Array in [[Vector3(6.0, 0.0, 0.4), Vector3.RIGHT], [Vector3(8.6, 0.0, -2.0), Vector3.FORWARD]]:
		var who := _alone(throw[0])
		var shot := SpearShot.create(who, data, throw[1])
		who.get_parent().add_child(shot)
		await _until(func() -> bool: return shot.is_stuck)
		stopped.append(shot.front)
		shot.queue_free()
	_check(stopped[0] > 2.5 and stopped[0] < 3.5, "石頭：矛插在石碑上（飛 %.1f 公尺）" % stopped[0])
	_check(stopped[1] > 6.0, "石頭：矛從倒著的柱身上面飛過去（飛 %.1f 公尺）" % stopped[1])


## 在石頭旁邊被打倒：屍體停得下來，手腳沒有插在石頭裡。
func _test_body_by_stone() -> void:
	var deepest := 0.0
	var rested := true
	# 倒很多次也不要分出勝負。
	_gm.match_manager.rules.kill_target = 999
	_gm.respawn_manager.process_mode = Node.PROCESS_MODE_DISABLED
	for block in ArenaObstacles.blocks:
		var middle := Vector3(block.center.x, 0.0, block.center.y)
		for way: Vector3 in [Vector3.LEFT, Vector3.BACK]:
			var who := _alone(ArenaObstacles.settle(middle + way * 1.8, _cfg.body_radius))
			who.respawn(who.global_position)
			who.invuln_left = 0.0
			await get_tree().create_timer(0.2).timeout
			who.receive_hit(_gm.player, 9999, -way)
			var doll := who.visual.ragdoll()
			var clock := 0.0
			while not doll._resting and clock < 6.0:
				await get_tree().process_frame
				clock += get_process_delta_time()
			if clock >= 6.0:
				print("[arenatest] 屍體停不下來：石頭 %s 方向 %s，腰在 %s，活著 %s" % [block.center, way, doll.pelvis(), who.is_alive()])
			rested = rested and clock < 6.0
			for i in doll._points.size():
				var point := doll._points[i]
				if point.y < block.height:
					var out := ArenaObstacles.push_out(point, 0.0).distance_to(point)
					deepest = maxf(deepest, out)
	_check(rested and deepest < 0.12, "石頭：旁邊倒下的人停得下來、手腳不插在石頭裡（最深 %.2f 公尺）" % deepest)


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
