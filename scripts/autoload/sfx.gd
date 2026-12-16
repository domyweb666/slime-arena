extends Node
## 音效（autoload 名稱：Sfx）。
## 第一版不放外部音檔：啟動時用程式合成每個音效，之後要換成正式音檔只要改 _build_all()。

enum Wave { SINE, SQUARE, SAW, TRIANGLE, NOISE }
enum Envelope { DECAY, SWELL }

const MIX_RATE := 22050
const VOICE_COUNT := 12
const ATTACK_SECONDS := 0.004

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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


func _build_all() -> void:
	# 起跳：往上滑的「啵」
	_streams[&"jump"] = _mix([
		_layer(0.18, 240.0, 760.0, Wave.SINE, 0.6, 1.5),
		_layer(0.16, 480.0, 1500.0, Wave.TRIANGLE, 0.16, 2.0),
	])
	# 空中飛行：風聲
	_streams[&"whoosh"] = _mix([
		_layer(0.42, 500.0, 2600.0, Wave.NOISE, 0.5, 1.0, 0.0, Envelope.SWELL),
	])
	# 落地：低頻重擊＋一點砂石聲
	_streams[&"land"] = _mix([
		_layer(0.3, 150.0, 38.0, Wave.SINE, 0.95, 2.0),
		_layer(0.14, 3200.0, 400.0, Wave.NOISE, 0.5, 3.0),
	])
	# 普通命中
	_streams[&"hit"] = _mix([
		_layer(0.11, 6500.0, 1400.0, Wave.NOISE, 0.75, 2.5),
		_layer(0.15, 330.0, 110.0, Wave.SQUARE, 0.42, 2.0),
		_layer(0.2, 120.0, 45.0, Wave.SINE, 0.7, 2.0),
	])
	# 強力命中（擊殺的那一下）
	_streams[&"heavy_hit"] = _mix([
		_layer(0.24, 5200.0, 500.0, Wave.NOISE, 0.85, 2.0),
		_layer(0.32, 210.0, 48.0, Wave.SQUARE, 0.55, 1.8),
		_layer(0.4, 95.0, 30.0, Wave.SINE, 0.95, 1.5),
	])
	# 擊殺：往上的四個音
	_streams[&"kill"] = _mix([
		_layer(0.22, 523.0, 523.0, Wave.TRIANGLE, 0.5, 1.5, 0.0),
		_layer(0.22, 659.0, 659.0, Wave.TRIANGLE, 0.5, 1.5, 0.07),
		_layer(0.22, 784.0, 784.0, Wave.TRIANGLE, 0.5, 1.5, 0.14),
		_layer(0.4, 1047.0, 1047.0, Wave.TRIANGLE, 0.55, 1.5, 0.21),
	])
	# 自己受擊
	_streams[&"hurt"] = _mix([
		_layer(0.24, 430.0, 130.0, Wave.SAW, 0.5, 1.5),
		_layer(0.09, 4000.0, 900.0, Wave.NOISE, 0.35, 2.0),
	])
	# 死亡爆開
	_streams[&"death"] = _mix([
		_layer(0.5, 320.0, 55.0, Wave.SAW, 0.45, 1.2),
		_layer(0.45, 2600.0, 200.0, Wave.NOISE, 0.5, 1.5),
	])
	# 復活
	_streams[&"respawn"] = _mix([
		_layer(0.32, 300.0, 920.0, Wave.SINE, 0.4, 1.2),
	])
	# 還在冷卻、放不出來
	_streams[&"deny"] = _mix([
		_layer(0.09, 170.0, 140.0, Wave.SQUARE, 0.3, 1.0),
	])
	# 撿到技能書：兩個往上的短音
	_streams[&"pickup"] = _mix([
		_layer(0.12, 660.0, 700.0, Wave.TRIANGLE, 0.45, 1.5, 0.0),
		_layer(0.22, 990.0, 1050.0, Wave.TRIANGLE, 0.5, 1.5, 0.09),
	])


## 產生一層聲音：頻率從 freq_start 滑到 freq_end。NOISE 的頻率是低通濾波的截止點。
func _layer(
	duration: float,
	freq_start: float,
	freq_end: float,
	wave: Wave,
	gain: float,
	decay_power: float,
	delay := 0.0,
	envelope := Envelope.DECAY,
) -> PackedFloat32Array:
	var delay_samples := int(delay * MIX_RATE)
	var sample_count := int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(delay_samples + sample_count)
	var phase := 0.0
	var filtered := 0.0
	var freq_ratio := freq_end / freq_start
	for i in sample_count:
		var progress := float(i) / float(sample_count)
		var freq := freq_start * pow(freq_ratio, progress)
		var value := 0.0
		if wave == Wave.NOISE:
			var cutoff := clampf(TAU * freq / MIX_RATE, 0.0, 1.0)
			filtered += (randf_range(-1.0, 1.0) - filtered) * cutoff
			value = filtered
		else:
			phase = fmod(phase + freq / MIX_RATE, 1.0)
			value = _wave_value(wave, phase)
		var seconds := float(i) / MIX_RATE
		var attack := minf(seconds / ATTACK_SECONDS, 1.0)
		var shape := pow(1.0 - progress, decay_power)
		if envelope == Envelope.SWELL:
			shape = sin(PI * progress)
		samples[delay_samples + i] = value * gain * attack * shape
	return samples


func _wave_value(wave: Wave, phase: float) -> float:
	match wave:
		Wave.SINE:
			return sin(TAU * phase)
		Wave.SQUARE:
			return 1.0 if phase < 0.5 else -1.0
		Wave.SAW:
			return phase * 2.0 - 1.0
		Wave.TRIANGLE:
			return 1.0 - 4.0 * absf(phase - 0.5)
	return 0.0


func _mix(layers: Array) -> AudioStreamWAV:
	var length := 0
	for layer: PackedFloat32Array in layers:
		length = maxi(length, layer.size())
	var bytes := PackedByteArray()
	bytes.resize(length * 2)
	for i in length:
		var total := 0.0
		for layer: PackedFloat32Array in layers:
			if i < layer.size():
				total += layer[i]
		bytes.encode_s16(i * 2, int(clampf(total, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	return stream
