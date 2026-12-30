extends Node
## 偏好與聲音的測試（正常遊玩不會載入）：Prefs 的讀寫與範圍驗證、音軌有沒有接好、每個 Sfx.play 用到的聲音都有檔、
## 同一聲短時間只播一次、沒有音樂檔時 Music 不出錯、震動開關。
## 用法：godot --headless --path . res://scenes/debug/PrefsTest.tscn -- --autotest-prefs
## 跑完會印一張「哪個聲音在哪幾個地方用到」的清單，缺檔的標出來。

const FLAG := "--autotest-prefs"
const SCRIPT_DIR := "res://scripts/"
## 這個檔自己不算（下面的測試會直接叫 Sfx.play）。
const SELF_PATH := "res://scripts/debug/prefs_test.gd"

var _passes := 0
var _failures: Array[String] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("偏好測試要加 %s，不然會寫到真的設定" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_run.call_deferred()


func _run() -> void:
	_test_defaults()
	_test_round_trip()
	_test_bad_values()
	_test_buses()
	_test_sound_files()
	_test_repeat_guard()
	_test_music()
	await _test_haptics()
	_remove_save()
	print("[prefstest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[prefstest] FAIL: %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_defaults() -> void:
	_check(Prefs.path == Prefs.TEST_PATH, "測試用另一個存檔（%s）" % Prefs.path)
	_remove_save()
	Prefs.load_saved()
	_check(_is_default(), "沒有存檔：音樂 0.8、音效 1.0、震動開")


func _test_round_trip() -> void:
	Prefs.set_music_volume(0.35)
	Prefs.set_sfx_volume(0.6)
	Prefs.set_haptics(false)
	_check(Prefs.save(), "存得進去")
	Prefs.set_music_volume(1.0)
	Prefs.set_sfx_volume(1.0)
	Prefs.set_haptics(true)
	Prefs.load_saved()
	_check(
		is_equal_approx(Prefs.music_volume, 0.35) and is_equal_approx(Prefs.sfx_volume, 0.6) and not Prefs.haptics,
		"存了再讀回來一樣（音樂 %.2f、音效 %.2f、震動 %s）" % [Prefs.music_volume, Prefs.sfx_volume, Prefs.haptics],
	)
	Prefs.set_music_volume(7.0)
	Prefs.set_sfx_volume(-3.0)
	_check(Prefs.music_volume == 1.0 and Prefs.sfx_volume == 0.0, "從程式設超出範圍的音量會被夾在 0～1")
	# 整數的 0、1 也算數（手改檔案的人會這樣寫）。
	_write("[prefs]\nmusic_volume=1\nsfx_volume=0\nhaptics=true\n")
	Prefs.load_saved()
	_check(Prefs.music_volume == 1.0 and Prefs.sfx_volume == 0.0 and Prefs.haptics, "存檔裡寫整數 1、0 也讀得進來")


## 下面每一種壞掉的存檔都會印一行 [Prefs] 的警告，是預期中的。
func _test_bad_values() -> void:
	_write("[prefs]\nmusic_volume=1.5\nsfx_volume=-0.2\nhaptics=true\n")
	Prefs.load_saved()
	_check(_is_default(), "音量超出 0～1：用預設值")
	_write("[prefs]\nmusic_volume=\"大聲\"\nsfx_volume=nan\nhaptics=\"yes\"\n")
	Prefs.load_saved()
	_check(_is_default(), "音量不是數字、震動不是真假：用預設值")
	_write("[prefs]\nmusic_volume=0.2\nsfx_volume=3.0\nhaptics=false\n")
	Prefs.load_saved()
	_check(
		is_equal_approx(Prefs.music_volume, 0.2) and Prefs.sfx_volume == Prefs.DEFAULT_SFX and not Prefs.haptics,
		"只有一欄壞掉：那一欄用預設值，其他照存檔",
	)
	_write("[prefs]\nhaptics=false\n")
	Prefs.load_saved()
	_check(Prefs.music_volume == Prefs.DEFAULT_MUSIC and Prefs.sfx_volume == Prefs.DEFAULT_SFX and not Prefs.haptics, "少了幾欄：少的用預設值")
	print("[prefstest] （下一行引擎印的 ConfigFile parse error 是預期中的：故意餵壞檔）")
	_write("這不是設定檔 [[[ = = \n\u0001\u0002")
	Prefs.load_saved()
	_check(_is_default(), "整個檔壞掉：全部用預設值，不會當掉")
	_remove_save()
	Prefs.load_saved()


func _test_buses() -> void:
	var music := AudioServer.get_bus_index(Prefs.MUSIC_BUS)
	var sfx := AudioServer.get_bus_index(Prefs.SFX_BUS)
	_check(music > 0 and sfx > 0, "有 Music、SFX 兩條音軌（%d、%d）" % [music, sfx])
	if music < 0 or sfx < 0:
		return
	_check(AudioServer.get_bus_send(music) == &"Master" and AudioServer.get_bus_send(sfx) == &"Master", "兩條都接到 Master")
	Prefs.set_music_volume(0.5)
	_check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music)), 0.25), "音樂調一半：音軌音量是 0.25（平方）")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(sfx), 0.0), "音效沒動：音軌還是 0 dB")
	Prefs.set_sfx_volume(0.0)
	_check(AudioServer.is_bus_mute(sfx) and not AudioServer.is_bus_mute(music), "音效調到 0：那條音軌靜音，音樂不受影響")
	Prefs.set_sfx_volume(1.0)
	_check(not AudioServer.is_bus_mute(sfx), "音效調回來：不再靜音")
	Prefs.set_music_volume(Prefs.DEFAULT_MUSIC)
	var off_bus := 0
	for voice: AudioStreamPlayer in Sfx._voices:
		if voice.bus != Prefs.SFX_BUS:
			off_bus += 1
	_check(off_bus == 0 and Sfx._voices.size() == Sfx.VOICE_COUNT, "%d 個音效播放器都走 SFX 音軌" % Sfx._voices.size())
	_check(AudioServer.is_bus_mute(0), "自動測試時整個靜音（正常玩不會）")


## 掃過所有程式裡的 Sfx.play(&"名字"…)：每個名字都要在 Sfx.SOUND_NAMES 裡、都要有檔。
func _test_sound_files() -> void:
	var used: Dictionary[String, PackedStringArray] = {}
	var pattern := RegEx.create_from_string("Sfx\\.play\\(\\s*&\"(\\w+)\"")
	# 「打中還是打死」這種二選一的寫法：兩個名字都算。
	var either := RegEx.create_from_string("Sfx\\.play\\(\\s*&\"\\w+\" if .+? else &\"(\\w+)\"")
	for path in _script_paths(SCRIPT_DIR):
		if path == SELF_PATH:
			continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for found in pattern.search_all(lines[i]) + either.search_all(lines[i]):
				var sound := found.get_string(1)
				if not used.has(sound):
					used[sound] = PackedStringArray()
				used[sound].append("%s:%d" % [path.trim_prefix(SCRIPT_DIR), i + 1])
	var missing := PackedStringArray()
	var names := used.keys()
	names.sort()
	print("[prefstest] ---- 聲音事件清單（名字、有沒有檔、用到幾處）----")
	for sound: String in names:
		var has_file := ResourceLoader.exists("%s%s.wav" % [Sfx.AUDIO_DIR, sound]) and Sfx._streams.has(StringName(sound))
		if not has_file:
			missing.append(sound)
		print("[prefstest]   %-10s %s %2d 處：%s" % [sound, "有檔" if has_file else "缺檔", used[sound].size(), "、".join(used[sound])])
	_check(used.size() >= 10, "掃到 %d 個聲音名字" % used.size())
	_check(missing.is_empty(), "程式用到的聲音都有檔 %s" % "、".join(missing))
	var unloaded := PackedStringArray()
	for sound: StringName in Sfx.SOUND_NAMES:
		if not Sfx._streams.has(sound):
			unloaded.append(sound)
	_check(unloaded.is_empty(), "Sfx.SOUND_NAMES 列的 %d 個都載得進來 %s" % [Sfx.SOUND_NAMES.size(), "、".join(unloaded)])
	_check(Sfx._streams.has(TouchButton.CLICK_SOUND), "按鈕的點擊聲（%s）有檔" % TouchButton.CLICK_SOUND)
	var streaks := 0
	for stream in KillAnnouncer.STREAMS:
		if stream != null:
			streaks += 1
	_check(streaks == 5, "連殺的五個音檔都在")


func _test_repeat_guard() -> void:
	var before := Sfx._next_voice
	Sfx.play(&"hit", -8.0, 1.0, 0.0)
	Sfx.play(&"hit", 0.0, 1.0, 0.0)
	Sfx.play(&"hit", -3.0, 1.0, 0.0)
	var first := Sfx._voices[before]
	_check((Sfx._next_voice - before + Sfx.VOICE_COUNT) % Sfx.VOICE_COUNT == 1, "同一瞬間同一聲播三次：只用掉一個播放器")
	_check(is_equal_approx(first.volume_db, 0.0), "被擋掉的那幾次裡最大聲的算數（%.1f dB）" % first.volume_db)
	var middle := Sfx._next_voice
	Sfx.play(&"hit", 0.0, 0.5, 0.0)
	Sfx.play(&"land", 0.0, 1.0, 0.0)
	_check((Sfx._next_voice - middle + Sfx.VOICE_COUNT) % Sfx.VOICE_COUNT == 2, "音高差很多、或不同的聲音，不會被擋")


## 音樂檔可能還沒放進來：不管有沒有，換歌都不能出錯。
func _test_music() -> void:
	for track in Music.TRACKS:
		Music.play(track, 0.0)
		var has_file := ResourceLoader.exists("%s%s.ogg" % [Music.MUSIC_DIR, track])
		_check(Music.current == track and Music.is_playing() == has_file, "換成 %s：%s" % [track, "有檔，在播" if has_file else "還沒有檔，安靜略過"])
	Music.stop(0.0)
	_check(Music.current == &"" and not Music.is_playing(), "停掉音樂")
	var player := Music._players[0]
	_check(player.bus == Prefs.MUSIC_BUS and Music._players[1].bus == Prefs.MUSIC_BUS, "音樂播放器走 Music 音軌")
	_check(Music._track_for(self) == &"", "測試場景不換歌")


func _test_haptics() -> void:
	var haptics := Haptics.new()
	add_child(haptics)
	await get_tree().process_frame
	Prefs.set_haptics(true)
	haptics._buzz(20, 0.5)
	_check(haptics.count == 1, "震動開著：會震")
	Prefs.set_haptics(false)
	haptics._buzz(20, 0.5)
	_check(haptics.count == 1, "設定裡關掉震動：不震")
	Prefs.set_haptics(true)
	haptics.queue_free()


func _is_default() -> bool:
	return Prefs.music_volume == Prefs.DEFAULT_MUSIC and Prefs.sfx_volume == Prefs.DEFAULT_SFX and Prefs.haptics == Prefs.DEFAULT_HAPTICS


func _write(text: String) -> void:
	var file := FileAccess.open(Prefs.path, FileAccess.WRITE)
	if file == null:
		_check(false, "寫不進測試用的設定檔：%s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(text)
	file.close()


func _remove_save() -> void:
	if FileAccess.file_exists(Prefs.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.path))


func _script_paths(folder: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder + file)
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_script_paths("%s%s/" % [folder, sub]))
	return found


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
	else:
		_failures.append(label)
	print("[prefstest] %s: %s" % ["PASS" if condition else "FAIL", label])
