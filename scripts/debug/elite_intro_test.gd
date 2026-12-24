extends Node
## 出場與限制顯示的測試（正常遊玩不會載入）：菁英出場（單人、三人、跳過、重打縮短、時間與冷卻不動）、按鈕變灰與恢復、頭上的金冠。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/EliteIntroTest.tscn -- --autotest-eliteintro --elite-intro
## 加 --autotest-shots（不要 headless）：截圖到 .autotest/elite_intro/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-eliteintro"
const SHOTS_FLAG := "--autotest-shots"
const SHOT_DIR := "res://.autotest/elite_intro/"
const ROME: Array[String] = ["crack", "spear", "champion"]

var _passes := 0
var _failures := 0
var _shots := false
var _gm: GameManager


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not FLAG in arguments or not EliteIntro.FORCE_FLAG in arguments:
		push_error("要加 %s %s" % [FLAG, EliteIntro.FORCE_FLAG])
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in arguments
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	await _test_intro(["bull"], 4, 16.0, false)
	await _test_intro(["bull"], 4, 16.0, true)
	await _test_intro(["net", "spin"], 6, 20.0, false)
	await _test_intro(["wall", "triple"], 8, 24.0, false)
	await _test_intro(ROME, 10, 28.0, false)
	await _test_intro(ROME, 10, 28.0, true)
	await _test_skip()
	await _test_none()
	await _test_blocked()
	await _test_marks()
	print("[eliteintro] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _load_match(elites: Array[String], fighters: int, diameter: float) -> void:
	MatchRules.next = MatchRules.create(fighters, 99, diameter, 9)
	MatchRules.next.elites.assign(elites)
	var old := _gm.get_instance_id() if _gm != null else 0
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.get_instance_id() != old and scene.is_node_ready()
	, 5.0)
	_gm = get_tree().current_scene as GameManager


func _test_intro(elites: Array[String], fighters: int, diameter: float, again: bool) -> void:
	var tag := "%s%s" % ["、".join(elites), "（重打）" if again else ""]
	await _load_match(elites, fighters, diameter)
	var intro := _gm.elite_intro
	_check(intro != null and get_tree().paused and not _gm.hud.visible, "%s：開場先放出場，整棵樹停住，HUD 收起來" % tag)
	if intro == null:
		return
	_check(intro.is_short == again, "%s：%s" % [tag, "短的" if again else "完整的"])
	var places := _gm.characters.map(func(character: SlimeCharacter) -> Vector3: return character.global_position)
	var cooldowns := intro.elites.map(func(elite: SlimeCharacter) -> float: return elite.signature.cooldown_left)
	var clock := 0.0
	var shown: Array[String] = []
	var clips: Array[String] = []
	var words_ok := true
	var frozen := true
	var in_view := true
	var shot_turn := -1
	while _gm.elite_intro != null and clock < 6.0:
		if intro.current < intro.elites.size():
			var elite := intro.elites[intro.current]
			var entry := EliteData.entry(elite.elite_id)
			if not elite.elite_id in shown:
				shown.append(elite.elite_id)
			var clip := String(elite.visual.current_clip())
			if clip.begins_with("intro_") and not clip in clips:
				clips.append(clip)
			words_ok = words_ok and intro._name_label.text == entry["name"] and intro._line_label.text == entry["line"]
			var share: float = intro._clock / intro._times["each"] - intro.current
			if share > 0.6:
				var plate := intro._plate.get_global_rect()
				var middle := intro._camera.unproject_position(elite.visual.middle_point())
				in_view = in_view and get_viewport().get_visible_rect().has_point(middle) and not plate.has_point(middle)
				if shot_turn != intro.current and share < 0.95:
					shot_turn = intro.current
					await _shot("intro_%s%s" % [elite.elite_id, "_short" if again else ""])
		frozen = frozen and _gm.match_manager.elapsed() == 0.0 and get_tree().paused
		await get_tree().process_frame
		clock += get_process_delta_time()
	_check(shown == elites, "%s：依序出場 %s" % [tag, shown])
	_check(clips.size() == elites.size() and range(elites.size()).all(func(i: int) -> bool: return clips[i] == "intro_" + elites[i]), "%s：播自己的出場動作 %s" % [tag, clips])
	_check(words_ok, "%s：名字與那句話跟資料表一樣" % tag)
	_check(in_view, "%s：人在畫面裡，沒被名牌蓋住" % tag)
	_check(clock <= 4.0 and absf(clock - (elites.size() * (0.55 if again else 1.15) + (0.25 if again else 0.4))) < 0.15, "%s：一共 %.2f 秒" % [tag, clock])
	_check(frozen, "%s：放的時候比賽時間一直是 0" % tag)
	var same := range(elites.size()).all(func(i: int) -> bool: return absf(_cooldown_of(i) - cooldowns[i]) < 0.05)
	_check(same, "%s：成名技的冷卻沒有走掉" % tag)
	var moved := 0.0
	for i in _gm.characters.size():
		moved = maxf(moved, _gm.characters[i].global_position.distance_to(places[i]))
	_check(moved < 0.35, "%s：大家都沒有動（%.2f 公尺）" % [tag, moved])
	_check(not get_tree().paused and _gm.hud.visible and get_viewport().get_camera_3d() == _gm.camera_rig.camera, "%s：放完開打，鏡頭與 HUD 都還回來" % tag)
	for elite in _elites():
		_check(elite.facing.dot(-elite.global_position.normalized()) > 0.9 or not elite.velocity.is_zero_approx(), "%s：%s 轉回場地中間" % [tag, elite.elite_id])
	await _wait(0.5)
	_check(_gm.match_manager.elapsed() > 0.3 and _gm.match_manager.elapsed() < 0.7, "%s：比賽從 0 開始走（%.2f）" % [tag, _gm.match_manager.elapsed()])


func _cooldown_of(index: int) -> float:
	return _elites()[index].signature.cooldown_left


func _elites() -> Array[SlimeCharacter]:
	return _gm.characters.filter(func(character: SlimeCharacter) -> bool: return not character.elite_id.is_empty())


## 手指點在普攻鈕的位置：整段跳過，而且這一下不算按到普攻、搖桿。
func _test_skip() -> void:
	await _load_match(ROME, 10, 28.0)
	await _wait(0.2)
	_check(_gm.elite_intro != null, "跳過：正在放")
	var buttons: Array[Control] = [_gm.hud.attack_button, _gm.hud.aim_stick]
	var at := buttons[0].get_global_rect().get_center()
	_tap(at, true)
	await _wait(0.05)
	_check(_gm.elite_intro == null and not get_tree().paused and _gm.hud.visible, "跳過：點一下就開打")
	_check(not _gm.hud.attack_button.is_pressed and not _gm.hud.aim_stick.is_pressed and not _gm.player.melee.is_attacking(), "跳過：那一下不會變成普攻或瞄準")
	_tap(at, false)
	await _wait(0.1)
	_check(not _gm.player.melee.is_attacking() and _gm.player.state == SlimeCharacter.State.FREE, "跳過：手指放開也沒事")
	_check(_gm.elite_intro == null and get_viewport().get_camera_3d() == _gm.camera_rig.camera, "跳過：鏡頭回到玩家")


func _tap(at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = get_viewport().get_screen_transform() * at
	touch.pressed = pressed
	Input.parse_input_event(touch)


func _test_none() -> void:
	await _load_match([], 4, 16.0)
	_check(_gm.elite_intro == null and not get_tree().paused and _gm.hud.visible, "沒有菁英的場次不放，直接開打")


## 測按鈕與標記用的：放完出場、電腦不動、菁英在玩家右上方。
func _quiet_match(elite: String) -> void:
	await _load_match([elite], 4, 28.0)
	_tap(Vector2(600, 300), true)
	_tap(Vector2(600, 300), false)
	await _wait(0.1)
	_gm.safe_zone.lethal = false
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.slash.interrupt()
		character.move_input = Vector2.ZERO
		character.global_position = Vector3(-3.0 * i, 0.0, 1.5)
	_gm.player.global_position = Vector3.ZERO
	_gm.characters[1].global_position = Vector3(3.0, 0.0, 0.5)
	await _wait(1.0)


func _test_blocked() -> void:
	await _quiet_match("net")
	var hud := _gm.hud
	var player := _gm.player
	var aim := func() -> BlockedMark.Reason: return hud.aim_blocked.reason
	var attack := func() -> BlockedMark.Reason: return hud.attack_blocked.reason
	var clean := func() -> bool: return aim.call() == BlockedMark.Reason.NONE and attack.call() == BlockedMark.Reason.NONE and hud.aim_stick.material == null and hud.attack_button.material == null and not hud.aim_blocked.visible and not hud.attack_blocked.visible
	_check(clean.call(), "按鈕：平常是原本的顏色")
	await _shot("button_0_normal")
	player.catch_in_net(1.0, 0.5)
	await _wait(0.1)
	_check(aim.call() == BlockedMark.Reason.NET and hud.aim_stick.material != null and hud.aim_blocked.visible, "按鈕：被網住，跳斬變灰加網子圖示")
	_check(attack.call() == BlockedMark.Reason.NONE and hud.attack_button.material == null and player.melee.can_attack(), "按鈕：被網住還能普攻，普攻鈕不變")
	await _shot("button_1_net")
	await _until(func() -> bool: return not player.limits.has(StatusLimits.Kind.NETTED), 2.0)
	await _wait(0.05)
	_check(clean.call(), "按鈕：網子解除就恢復")
	player.daze(0.8)
	await _wait(0.1)
	_check(aim.call() == BlockedMark.Reason.STUN and attack.call() == BlockedMark.Reason.STUN and hud.attack_button.material != null, "按鈕：暈眩時兩顆都變灰")
	await _shot("button_2_stun")
	await _wait(0.55)
	_check(player.stun_left() > 0.0 and attack.call() == BlockedMark.Reason.STUN, "按鈕：快暈完時還是灰的（剩 %.2f 秒）" % player.stun_left())
	await _until(func() -> bool: return player.stun_left() <= 0.0, 2.0)
	await _wait(0.05)
	_check(clean.call(), "按鈕：暈完就恢復")
	player.apply_stun(0.2)
	await _wait(0.05)
	_check(player.stun_left() > 0.0 and clean.call(), "按鈕：一般被打落地那一下很短，不變灰")
	await _wait(1.2)
	player.catch_in_net(1.0, 0.5)
	await _wait(0.1)
	_check(aim.call() == BlockedMark.Reason.NET, "按鈕：又被網住")
	player.receive_hit(_gm.characters[1], 9999, Vector3.LEFT, 1.0)
	await _wait(0.2)
	_check(not player.is_alive() and clean.call(), "按鈕：被打倒就恢復")


func _test_marks() -> void:
	await _quiet_match("champion")
	var overlay := _gm.hud._overlay
	var elite := _gm.characters[1]
	var plain := _gm.characters[2]
	_check(overlay._mark_room(elite) > 0.0 and is_zero_approx(overlay._mark_room(plain)), "金冠：只有菁英有，一般對手沒有")
	_check(overlay.tag_rect(elite).size.y - overlay.tag_rect(plain).size.y >= WorldOverlay.ELITE_MARK_SIZE.y, "金冠：在名牌裡占一塊自己的位置")
	# 金冠的底在名字上緣之上，名字在血條之上。
	var font := overlay.get_theme_default_font()
	var baseline := -WorldOverlay.BAR_SIZE.y - 6.0
	var name_top := baseline - WorldOverlay.NAME_FONT_SIZE
	var mark_bottom := name_top - WorldOverlay.ELITE_MARK_GAP + WorldOverlay.ELITE_MARK_OUTLINE
	_check(mark_bottom < name_top and font.get_string_size(elite.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, WorldOverlay.NAME_FONT_SIZE).x > 0.0, "金冠：不壓到名字與血條")
	var mark := WorldOverlay.ELITE_MARK_SIZE
	_check(mark.x * mark.y < WorldOverlay.OWN_ARROW_HALF_WIDTH * 2.0 * WorldOverlay.OWN_ARROW_HEIGHT * 0.7, "金冠：比玩家自己的箭頭小")
	_check(overlay._mark_room(_gm.player) == WorldOverlay.OWN_ARROW_ROOM, "金冠：玩家還是原本的箭頭")
	_check(overlay.is_on_screen(elite) and overlay._name_alphas[elite] == 1.0, "金冠：菁英站在旁邊，名字與金冠都看得到")
	await _shot("mark_0_side")
	elite.global_position = Vector3(1.0, 0.0, 1.0)
	await _wait(0.6)
	_check(overlay.is_on_screen(elite), "金冠：菁英貼在玩家旁邊")
	_check(not overlay.tag_rect(_gm.player).intersects(overlay._bar_rect(overlay.bar_anchor(elite) + Vector2(0.0, overlay._tag_lifts[elite]))), "金冠：擠在一起時菁英的血條讓開玩家的名牌")
	await _shot("mark_1_crowd")
	elite.global_position = Vector3(0.0, 0.0, -12.0)
	_gm.player.global_position = Vector3(1.5, 0.0, -11.0)
	await _wait(1.5)
	_check(overlay.tag_rect(elite).position.y >= 0.0, "金冠：站在場地最上緣也不會被切掉")
	await _shot("mark_2_top")


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%s.png" % [SHOT_DIR, shot_name]))


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while clock < limit and not done.call():
		clock += get_process_delta_time()
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	_passes += int(ok)
	_failures += int(not ok)
	print("[eliteintro] %s %s" % ["PASS" if ok else "FAIL:", what])
