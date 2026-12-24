extends Node
## 切換整體風格的測試（正常遊玩不會載入）：用真的觸控按開始畫面的「風格」鈕，照順序換一輪。
## 用法：godot --path . -- --looktest（可以加 --headless）
## 每按一下檢查：風格照順序換、按鈕上的字對、場地／標題的史萊姆／按鈕顏色／字型真的換了、存檔重新讀出來是同一個；
## 再按「開始」進對戰，檢查對戰是同一個風格、場地與角色跟著換，回開始畫面還是同一個。
## 四個風格彼此也要都不一樣。選的風格的存檔測完還原成原本的樣子。掛在整棵樹最上層，換場景不會跟著不見。

const TAP_FINGER := 1

var _passes := 0
var _failures: Array[String] = []
## 每個風格看到的樣子：名稱（場地、角色…）→ 每個風格的指紋。
var _seen: Dictionary[String, Dictionary] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var had_save := FileAccess.file_exists(Art.SAVE_PATH)
	var saved := FileAccess.get_file_as_bytes(Art.SAVE_PATH) if had_save else PackedByteArray()
	var start := await _wait_start()
	_check(Art.look == LookSkin.CLASSIC, "自動測試沒指定風格時用「原本」（現在是 %s）" % Art.look)
	for i in LookSkin.ORDER.size():
		start = await _test_one(start, LookSkin.ORDER[i])
	_check(Art.look == LookSkin.CLASSIC, "按 %d 下剛好換一輪、回到「原本」" % LookSkin.ORDER.size())
	for what in _seen:
		var different := {}
		for look: StringName in _seen[what]:
			different[_seen[what][look]] = true
		# 水燈夜與果凍玩具共用一份圓體。
		var wanted := 3 if what == "字型" else LookSkin.ORDER.size()
		_check(different.size() == wanted, "四個風格的%s有 %d 種（應該 %d 種）" % [what, different.size(), wanted])
	_restore(had_save, saved)
	_check(
		FileAccess.file_exists(Art.SAVE_PATH) == had_save and (not had_save or FileAccess.get_file_as_bytes(Art.SAVE_PATH) == saved),
		"存檔還原成測試前的樣子",
	)
	for failure in _failures:
		print("[looktest] 沒過：%s" % failure)
	print("[looktest] 通過 %d 項，失敗 %d 項" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


## 按一下風格鈕，應該換成 look；進對戰再回來。回傳新的開始畫面。
func _test_one(start: StartScreen, look: StringName) -> StartScreen:
	var label := LookSkin.LABELS[look]
	var old_id := start.get_instance_id()
	await _tap(start.look_button)
	await _until(func() -> bool: return get_tree().current_scene is StartScreen and get_tree().current_scene.get_instance_id() != old_id)
	start = await _wait_start()
	_check(Art.look == look and Art.skin().id == look, "按風格鈕換成%s（現在是 %s）" % [label, Art.look])
	_check(start.look_button.text.contains(label), "風格鈕寫著%s（寫的是「%s」）" % [label, start.look_button.text])
	_check(Art.saved_look() == look, "存檔重新讀出來是%s（讀到 %s）" % [label, Art.saved_look()])
	var arena := _arena_print(start)
	_note("場地", look, arena)
	_note("標題的史萊姆", look, _title_print(start))
	var box := start.start_button.get_theme_stylebox(&"normal") as StyleBoxFlat
	_note("開始鈕顏色", look, "%s %s" % [box.bg_color.to_html(), box.border_color.to_html()])
	_note("字型", look, (load(Art.FONT_VARIATION_PATH) as FontVariation).base_font.resource_path)

	await _tap(start.start_button)
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready())
	var manager := get_tree().current_scene as GameManager
	_check(manager != null, "%s：按「開始」進得了對戰" % label)
	if manager == null:
		return start
	await _wait(0.5)
	_check(Art.skin().id == look, "%s：對戰是同一個風格（%s）" % [label, Art.skin().id])
	_check(_arena_print(manager) == arena, "%s：對戰的場地跟開始畫面是同一套" % label)
	_note("角色", look, _print_of(manager.player))
	var ranking := manager.hud.find_child("Ranking", true, false) as PanelContainer
	_note("排名板顏色", look, (ranking.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color.to_html())
	manager.hud.home_requested.emit()
	return await _wait_start()


func _note(what: String, look: StringName, value: String) -> void:
	_check(not value.is_empty(), "%s：看得到%s用了什麼" % [LookSkin.LABELS[look], what])
	_seen.get_or_add(what, {})[look] = value


func _arena_print(root: Node) -> String:
	for child in root.get_children():
		if child is Arena:
			return _print_of(child)
	return ""


func _title_print(start: StartScreen) -> String:
	var paths := PackedStringArray()
	for node in start.find_child("Title", true, false).find_children("*", "TextureRect", true, false):
		paths.append((node as TextureRect).texture.resource_path)
	return "|".join(paths)


## 這棵子樹畫出來用到的圖、材質顏色與著色器，排好串起來。兩個風格用的東西不一樣，串出來就不一樣。
func _print_of(root: Node) -> String:
	var parts := {}
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var materials: Array[Material] = [node.material_override]
		if node is MeshInstance3D and node.mesh != null:
			for i in node.mesh.get_surface_count():
				materials.append(node.get_active_material(i))
		if node is Sprite3D and node.texture != null:
			parts[node.texture.resource_path] = true
		for material in materials:
			if material is BaseMaterial3D:
				parts["%s %s" % [material.albedo_color.to_html(), material.albedo_texture.resource_path if material.albedo_texture != null else ""]] = true
			elif material is ShaderMaterial:
				parts[material.shader.resource_path] = true
				for uniform in material.shader.get_shader_uniform_list():
					var value: Variant = material.get_shader_parameter(uniform["name"])
					if value is Texture2D:
						parts[value.resource_path] = true
					elif value is Color:
						parts[value.to_html()] = true
	var list := parts.keys()
	list.sort()
	return "|".join(PackedStringArray(list))


func _restore(had_save: bool, saved: PackedByteArray) -> void:
	if not had_save:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Art.SAVE_PATH))
		return
	var file := FileAccess.open(Art.SAVE_PATH, FileAccess.WRITE)
	file.store_buffer(saved)
	file.close()


# ---------- 共用 ----------

func _check(passed: bool, what: String) -> void:
	if passed:
		_passes += 1
		print("[looktest] 過：%s" % what)
	else:
		_failures.append(what)
		push_error("[looktest] 沒過：%s" % what)


func _wait_start() -> StartScreen:
	await _until(func() -> bool: return get_tree().current_scene is StartScreen and get_tree().current_scene.is_node_ready())
	await _wait(0.3)
	return get_tree().current_scene as StartScreen


func _tap(button: TouchButton) -> void:
	var point := get_viewport().get_final_transform() * button.touch_rect().get_center()
	for is_down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = TAP_FINGER
		event.position = point
		event.pressed = is_down
		Input.parse_input_event(event)
		for i in 3:
			await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(condition: Callable, timeout := 20.0) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
