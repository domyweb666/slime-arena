extends Node
## 音效（autoload 名稱：Sfx）。
## 啟動時把 assets/audio/ 裡的正式音檔載進來（取自 Helton Yan's Pixel Combat，已修短、轉單聲道 16-bit 44.1k、音量對齊）。
## 跳斬用的六個（jump、whoosh、land、hit、heavy_hit、kill）2026-12-26 換成「厚重」那套，用 tools/audio/make_slash_sfx.py 做的。
## 檔名就是音效名稱，例如 &"hit" 對應 hit.wav。要換某個音效，換掉同名檔即可。

## 全部聲音的總開關（音效與連殺播報）。多米 2026-12-24 說先關掉，要開回來改成 false。
const MUTE_ALL := true
const VOICE_COUNT := 12
const AUDIO_DIR := "res://assets/audio/"
## 遊戲用到的所有音效名稱；每個名稱在 AUDIO_DIR 都要有一個同名 .wav。
const SOUND_NAMES := [
	&"jump",  # 起跳：皮靴蹬地
	&"whoosh",  # 揮劍、空中飛行：低沉的風切
	&"land",  # 落地重擊：重物砸進沙地，帶碎石
	&"hit",  # 普通命中：悶而重的一擊
	&"heavy_hit",  # 擊殺那一下：更厚更長的重擊
	&"kill",  # 擊殺：低沉的一震
	&"hurt",  # 自己受擊、圈外扣血：Synth Hit（音高往下掉的受擊音）
	&"death",  # 死亡爆開：Wet Splash（史萊姆爆開的水花聲）
	&"respawn",  # 復活：Sphere Up（往上衝的能量音）
	&"pickup",  # 撿到技能書：Magic Item（往上揚的魔法道具音）
	&"deny",  # 冷卻中被拒：Denied（介面拒絕音）
]

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), MUTE_ALL)
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	_build_all()


## 播一個音效。pitch_jitter 讓每次音高略有不同，連續播才不會死板。
func play(sound: StringName, volume_db := 0.0, pitch := 1.0, pitch_jitter := 0.06) -> void:
	if not _streams.has(sound):
		push_error("沒有這個音效：%s" % sound)
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICE_COUNT
	voice.stream = _streams[sound]
	voice.volume_db = volume_db
	voice.pitch_scale = pitch * randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	voice.play()


## 載入每個音效檔。載不到就大聲報錯，那個音效之後播放時也會再報一次「沒有這個音效」。
func _build_all() -> void:
	for sound: StringName in SOUND_NAMES:
		var path := "%s%s.wav" % [AUDIO_DIR, sound]
		var stream := load(path) as AudioStream
		if stream == null:
			push_error("音效檔載入失敗：%s（%s）" % [sound, path])
			continue
		_streams[sound] = stream
