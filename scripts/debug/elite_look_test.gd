extends Node
## 菁英外觀測試（正常遊玩不會載入）：造型接上了沒、大小跟規則一樣、出招播對動作、倒下時部件噴飛、復活後裝回來。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/EliteLookTest.tscn -- --autotest-elitelook
## 加 --autotest-shots（不要 headless）：每人警示、出招、破綻、倒下各拍一張到 .autotest/elite_ui/。--only=net,spear 只跑那幾個。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-elitelook"
const SHOT_DIR := "res://.autotest/elite_ui/"

var _passes := 0
var _failures := 0
var _shots := false
var _gm: GameManager
var _elite: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = "--autotest-shots" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for elite in EliteData.ELITES:
		var only := ""
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--only="):
				only = argument.trim_prefix("--only=")
		if only.is_empty() or elite["id"] in only.split(","):
			await _test(elite["id"])
	print("[elitelook] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test(id: String) -> void:
	MatchRules.next = MatchRules.create(4, 99, 28.0, 9)
	MatchRules.next.elites.assign([id])
	var old := _gm.get_instance_id() if _gm != null else 0
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.get_instance_id() != old, 5.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	_elite = _gm.characters[1]
	var visual := _elite.visual
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.global_position = Vector3(-9.0 + 6.0 * i, 0.0, 11.0)
	_elite.global_position = Vector3(-1.5, 0.0, 0.0)
	_gm.player.global_position = Vector3(1.5, 0.0, 0.0)
	_elite.signature.cooldown_left = 0.0
	await _wait(0.6)
	_check(visual.is_elite_model() == (EliteData.model(id) != null), "%s：有造型檔就用（%s）" % [id, visual.is_elite_model()])
	var head := (visual._skeleton.global_transform * visual._skeleton.get_bone_global_rest(visual._skeleton.find_bone(&"head"))).origin.y
	var plain := (_gm.player.visual._skeleton.global_transform * _gm.player.visual._skeleton.get_bone_global_rest(_gm.player.visual._skeleton.find_bone(&"head"))).origin.y
	_check(absf(head / plain - _elite.stats.body_scale) < 0.02, "%s：看起來的體型跟規則一樣（%.2f，規則 %.2f）" % [id, head / plain, _elite.stats.body_scale])

	if _shots:
		await _shoot_basics(id)

	var move := _elite.signature
	var seen: Array[StringName] = []
	var note := func() -> void:
		if visual.current_clip() != &"" and not visual.current_clip() in seen:
			seen.append(visual.current_clip())
	get_tree().process_frame.connect(note)
	_check(move.start(_gm.player), "%s：出得了招" % id)
	await _until(func() -> bool: return move.progress() > 0.7, 4.0)
	await _shot(id, "1_warn")
	await _until(func() -> bool: return move.phase != SignatureMove.Phase.WARN and (move.phase != SignatureMove.Phase.ACTIVE or move.progress() > 0.4), 4.0)
	await _shot(id, "2_active")
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.REST and move.progress() > 0.3, 9.0)
	await _shot(id, "3_rest")
	await _until(func() -> bool: return not move.is_casting(), 4.0)
	if id == "spear":
		_elite.move_input = Vector2.LEFT
		await _wait(0.4)
		_elite.move_input = Vector2.ZERO
	get_tree().process_frame.disconnect(note)
	if visual.is_elite_model():
		for part: String in ["warn", "strike", "active", "rest"]:
			var clip: StringName = GladiatorVisual.MOVE_CLIPS[id].get(part, &"")
			# 沒撞牆的瘋牛不演頭暈。
			if clip != &"" and clip != &"bull_crash":
				_check(clip in seen, "%s：播了 %s" % [id, clip])

	var wanted := visual._meshes.filter(func(mesh: MeshInstance3D) -> bool: return visual._armor_bone(mesh) != &"").size()
	_elite.invuln_left = 0.0
	_elite.receive_hit(_gm.player, 9999, Vector3.LEFT, 3.0)
	await _until(func() -> bool: return not visual.loose_armor().is_empty(), 1.5)
	var thrown := visual.loose_armor().size()
	_check(wanted >= 2 and thrown == wanted, "%s：倒下時 %d 件部件都噴飛（%d）" % [id, wanted, thrown])
	await _wait(0.35)
	await _shot(id, "4_down")
	await _until(func() -> bool: return _elite.is_alive(), 8.0)
	_check(_elite.is_alive() and visual._meshes.all(func(mesh: MeshInstance3D) -> bool: return mesh.visible), "%s：復活後部件都裝回身上" % id)


## 站、跑、三下普攻、跳斬的空中與落地。
func _shoot_basics(id: String) -> void:
	_gm.player.global_position = Vector3(4.0, 0.0, 0.0)
	_elite.facing = Vector3(0.6, 0.0, 0.8)
	await _wait(0.6)
	await _shot(id, "a_idle")
	_elite.move_input = Vector2.RIGHT
	await _wait(0.45)
	await _shot(id, "b_run")
	_elite.move_input = Vector2.ZERO
	_elite.global_position = Vector3(-1.5, 0.0, 0.0)
	_elite.facing = Vector3.RIGHT
	for i in 3:
		await _wait(0.1)
		_elite.melee.request_attack()
		await _until(func() -> bool: return _elite.melee.is_attacking() and _elite.melee.swing_time() >= MeleeAttack.HIT_TIMES[_elite.melee.step] / _elite.melee.speed_scale(), 1.0)
		await _shot(id, "c_attack_%d" % (_elite.melee.step + 1))
		await _until(func() -> bool: return not _elite.melee.is_attacking(), 1.5)
	await _wait(0.4)
	_elite.slash.reset()
	_elite.slash.release_toward(Vector3(2.5, 0.0, 0.0))
	await _until(func() -> bool: return _elite.state == SlimeCharacter.State.AIRBORNE and _elite.visual_height > 1.0, 1.5)
	await _shot(id, "d_leap")
	await _until(func() -> bool: return _elite.state == SlimeCharacter.State.RECOVERY, 1.5)
	await _shot(id, "e_slam")
	await _wait(0.8)
	_elite.global_position = Vector3(-1.5, 0.0, 0.0)
	_elite.facing = Vector3.RIGHT
	_gm.player.health.reset()
	_gm.player.global_position = Vector3(1.5, 0.0, 0.0)
	await _wait(0.3)


func _shot(id: String, moment: String) -> void:
	if not _shots:
		return
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s%s_%s.png" % [SHOT_DIR, id, moment]))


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
	print("[elitelook] %s %s" % ["PASS" if ok else "FAIL:", what])
