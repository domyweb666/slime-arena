extends Node
## 背景音樂（autoload 名稱：Music）。三首：menu（開始畫面、打進羅馬的路線圖與選牌等各頁）、battle（一般對戰）、boss（頭目站）。
## 檔案放 assets/audio/music/<名字>.ogg，循環播；換歌時舊的淡出、新的淡入。音量走 Music 音軌，玩家在設定頁調。
## 哪個畫面播哪一首這裡自己看：每次換場景看新場景是什麼（_track_for），別的程式不用叫。要手動換就叫 Music.play(&"boss")。
## 音樂檔還沒放進來的那一首就不出聲，開遊戲時提示一次，不報錯。

const MUSIC_DIR := "res://assets/audio/music/"
const TRACKS: Array[StringName] = [&"menu", &"battle", &"boss"]
const MUSIC_BUS := &"Music"
## 換歌時淡出、淡入各幾秒。
const FADE_TIME := 0.8
const SILENT_DB := -50.0
## 正式的畫面都在這個資料夾；測試用的場景不在裡面，不換歌。
const MAIN_SCENE_DIR := "res://scenes/main/"

## 現在該播哪一首（沒有檔也照記）；沒在播是 &""。
var current: StringName = &""

## 兩個播放器輪流用：一個淡出時另一個淡入。
var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _fades: Array[Tween] = [null, null]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = MUSIC_BUS
		player.finished.connect(_on_finished.bind(i))
		add_child(player)
		_players.append(player)
	var missing := PackedStringArray()
	for track in TRACKS:
		if not ResourceLoader.exists(_path(track)):
			missing.append("%s.ogg" % track)
	if not missing.is_empty():
		print("[Music] 還沒有音樂檔：%s（放進 %s 就會播）" % ["、".join(missing), MUSIC_DIR])
	get_tree().scene_changed.connect(_follow_scene)
	# 一打開的第一個場景不會發 scene_changed。
	_follow_scene.call_deferred()


## 換成這一首（已經在播同一首就不動）。
func play(track: StringName, fade_time := FADE_TIME) -> void:
	if not track in TRACKS:
		push_error("[Music] 沒有這首：%s" % track)
		return
	if track == current:
		return
	current = track
	_fade_out(_active, fade_time)
	if not ResourceLoader.exists(_path(track)):
		return
	var stream := load(_path(track)) as AudioStream
	if stream == null:
		push_warning("[Music] 音樂檔讀不進來：%s" % _path(track))
		return
	if &"loop" in stream:
		stream.set(&"loop", true)
	_active = 1 - _active
	var player := _players[_active]
	_kill_fade(_active)
	player.stream = stream
	player.volume_db = SILENT_DB if fade_time > 0.0 else 0.0
	player.play()
	if fade_time > 0.0:
		_fades[_active] = create_tween()
		_fades[_active].tween_property(player, ^"volume_db", 0.0, fade_time)


## 淡出停掉。
func stop(fade_time := FADE_TIME) -> void:
	current = &""
	_fade_out(_active, fade_time)


## 現在是不是真的有聲音在播（沒有音樂檔時是 false）。
func is_playing() -> bool:
	return _players[_active].playing


## 這個場景該播哪一首；回傳 &"" 是不換。
func _track_for(scene: Node) -> StringName:
	var match_scene := scene as GameManager
	if match_scene != null:
		var is_boss: bool = match_scene.station.get("kind", -1) == RunData.StationKind.BOSS
		return &"boss" if is_boss else &"battle"
	if scene != null and scene.scene_file_path.begins_with(MAIN_SCENE_DIR):
		return &"menu"
	return &""


func _path(track: StringName) -> String:
	return "%s%s.ogg" % [MUSIC_DIR, track]


func _follow_scene() -> void:
	var track := _track_for(get_tree().current_scene)
	if track != &"":
		play(track)


func _fade_out(index: int, fade_time: float) -> void:
	var player := _players[index]
	_kill_fade(index)
	if not player.playing:
		return
	if fade_time <= 0.0:
		player.stop()
		return
	_fades[index] = create_tween()
	_fades[index].tween_property(player, ^"volume_db", SILENT_DB, fade_time)
	_fades[index].tween_callback(player.stop)


func _kill_fade(index: int) -> void:
	if _fades[index] != null:
		_fades[index].kill()
		_fades[index] = null


## 檔案本身沒設循環時，播完自己再接一次。換掉的那一首、已經叫停的不接。
func _on_finished(index: int) -> void:
	if index == _active and current != &"":
		_players[index].play()
