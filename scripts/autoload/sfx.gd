extends Node
## 音效（autoload 名稱：Sfx）。
## 啟動時把 assets/audio/ 裡的正式音檔載進來（取自 Helton Yan's Pixel Combat，已修短、轉單聲道 16-bit 44.1k、音量對齊）。
## 跳斬用的六個（jump、whoosh、land、hit、heavy_hit、kill）2026-12-26 換成「厚重」那套，用 tools/audio/make_slash_sfx.py 做的。
## 檔名就是音效名稱，例如 &"hit" 對應 hit.wav。要換某個音效，換掉同名檔即可。

## 聲音預設是開的（2026-12-30 多米實機玩完說要有聲音）。音效都走 SFX 音軌，音量由玩家在設定頁調（Prefs）。
## 自動測試與模擬（Prefs.is_test_run()）整個靜音，免得開著視窗跑測試時電腦一直響。
const SFX_BUS := &"SFX"
const VOICE_COUNT := 12
## 同一個聲音、差不多的音高，這麼短的時間內（毫秒）只播一次：一刀砍中好幾個人、同一幀好幾個機關一起響，疊起來會爆音。
## 被擋掉的那一次如果比較大聲，已經在播的那一聲會調成它的音量。
const REPEAT_GUARD_MSEC := 40
## 音高差多少以內算同一個（刻意疊不同音高的，例如命中的本體加低頻，不會被擋）。
const REPEAT_PITCH_STEP := 0.05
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
	&"ui_click",  # 按按鈕：短短一下木頭敲擊（tools/audio/make_ui_click.py 合成的）
	# 下面九個是 2026-12-30 用 AI 生的（tools/audio/import_ai_audio.py 轉檔），來源見 assets/audio/來源與授權說明.txt。
	&"crowd_cheer",  # 觀眾歡呼：歡呼條滿了那一下
	&"shield_block",  # 跳斬砸在盾上被擋開（果凍護盾、盾兵、鐵牆）
	&"fire_ignite",  # 火盆被打翻、地上燒起來
	&"bull_charge",  # 牛衝出來（牛欄放牛、瘋牛開衝）
	&"log_roll",  # 滾木開始滾
	&"card_pick",  # 選牌頁點一張牌
	&"coin",  # 商人那裡買到東西
	&"win",  # 打贏一站、整趟通關
	&"lose",  # 倒下
]

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
## 「聲音 音高那一格」→ 上次播是幾毫秒、用哪個播放器。
var _last_played_msec: Dictionary[String, int] = {}
var _last_voice: Dictionary[String, AudioStreamPlayer] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), Prefs.is_test_run())
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		voice.bus = SFX_BUS
		add_child(voice)
		_voices.append(voice)
	_build_all()


## 播一個音效。pitch_jitter 讓每次音高略有不同，連續播才不會死板。
func play(sound: StringName, volume_db := 0.0, pitch := 1.0, pitch_jitter := 0.06) -> void:
	if not _streams.has(sound):
		push_error("沒有這個音效：%s" % sound)
		return
	var key := "%s %d" % [sound, roundi(pitch / REPEAT_PITCH_STEP)]
	var now := Time.get_ticks_msec()
	if now - _last_played_msec.get(key, -REPEAT_GUARD_MSEC) < REPEAT_GUARD_MSEC:
		var playing := _last_voice[key]
		if playing.stream == _streams[sound]:
			playing.volume_db = maxf(playing.volume_db, volume_db)
		return
	var voice := _voices[_next_voice]
	_last_played_msec[key] = now
	_last_voice[key] = voice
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
