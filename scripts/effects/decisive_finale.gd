class_name DecisiveFinale
extends CanvasLayer
## 決勝一擊特寫：決定勝負的那一殺放完這段才進結算。MatchManager 在 _finish 裡 await play()。
## 順序（都用真實時間）：整個畫面停住 → 慢動作，鏡頭推近擊殺點、背景壓暗（攻擊者與被打的人身邊留亮）
## → 蓋出「決勝！」→ 慢動作結束、再停一下 → play() 回來（MatchManager 這時才發 match_ended）→ 壓暗與大字淡掉。
## 時間倍率交給 ImpactFeedback.finale_time_scale（它是唯一動 Engine.time_scale 的地方），鏡頭交給 CameraRig.set_finale_focus。
## 一般擊殺的停頓、慢動作、鏡頭拉近照舊，這裡只是疊在上面。秒數與倍率在 GameConfig 的「決勝一擊」。

signal finished

## 蓋在 HUD（layer 1）上面，連搖桿、排名一起壓暗；結算畫面跳出來時這層會淡掉讓開。
const LAYER := 2
const SPOTLIGHT_SHADER := preload("res://shaders/finale_spotlight.gdshader")
const TITLE_TEXT := "決勝！"
const TITLE_FONT_SIZE := 150
const TITLE_OUTLINE := 26
## 字底下往右下錯開一層深色影子，看起來有厚度。
const TITLE_SHADOW_OFFSET := Vector2(6.0, 10.0)
## 大字蓋出來：從幾倍大縮回原大、花幾秒（回彈緩動）。
const TITLE_POP_SCALE := 2.4
const TITLE_POP_TIME := 0.22
## 大字底下的紅色斜帶：高度、比畫面寬多少、斜幾度、上下兩條奶油白細邊多粗、從中間往兩邊展開花幾秒。
const BAND_HEIGHT := 190.0
const BAND_WIDTH_RATIO := 1.3
const BAND_TILT_DEG := -4.0
const BAND_EDGE := 8.0
const BAND_OPEN_TIME := 0.14
## 字和斜帶的中心放在畫面高度的哪裡（0 上、1 下）：偏上，鏡頭推近後擊殺點在畫面正中，不要被字蓋住。
const TITLE_CENTER_Y := 0.2
## 鏡頭推近的點：從被打的人往攻擊者挪幾成（最多挪幾公尺），兩個人靠得近時都框得進來；
## 離很遠（例如被打飛出圈才死）就以被打的人為主，不會兩邊都沒框到。
const FRAME_KILLER_SHARE := 0.3
const FRAME_KILLER_MAX_SHIFT := 1.2
## 鏡頭看的點再往畫面上方（世界 -Z）挪幾公尺，擊殺點落在畫面中間偏下，跟上面的大字錯開。
const FRAME_DROP := 1.0
## 結算跳出來之後，壓暗與大字淡掉花幾秒。
const FADE_OUT_TIME := 0.25
## 平塗（手繪特效風）：壓暗不是平滑變深、變淡，是分幾階跳；亮圈邊的尖角一秒重抽幾次（用真實時間算）。
const FLAT_DIM_STEPS := 4.0
const FLAT_REDRAW_RATE := 10.0

var _camera_rig: CameraRig
var _feedback: ImpactFeedback
var _cfg: GameConfig
var _root: Control
var _dim: ColorRect
var _dim_material: ShaderMaterial
var _band: Control
var _title: Label

var _victim: SlimeCharacter
var _killer: SlimeCharacter
var _focus_point := Vector3.ZERO
var _start_usec := 0
var _playing := false
var _title_shown := false
var _fade_start_usec := -1


func setup(camera_rig: CameraRig, feedback: ImpactFeedback) -> void:
	_camera_rig = camera_rig
	_feedback = feedback


func _ready() -> void:
	assert(_camera_rig != null and _feedback != null, "DecisiveFinale 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	layer = LAYER
	# 停住時 time_scale 很小，這裡用真實時間自己算，不靠 delta。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


## 正在放特寫（還沒放完，play() 還沒回來）。
func is_playing() -> bool:
	return _playing


## 「決勝！」已經蓋出來了。
func title_shown() -> bool:
	return _title_shown


## 放一次特寫，放完才回來。victim：決勝那一殺被打死的人；killer：打死他的人。
func play(victim: SlimeCharacter, killer: SlimeCharacter, _winner: SlimeCharacter) -> void:
	assert(victim != null and killer != null, "決勝特寫要有被打的人與攻擊者")
	assert(not _playing, "決勝特寫已經在放了，一場只會放一次")
	_victim = victim
	_killer = killer
	victim.visual.mark_finale(killer.global_position.direction_to(victim.global_position))
	_focus_point = _aim_focus()
	_start_usec = Time.get_ticks_usec()
	_playing = true
	_title_shown = false
	_fade_start_usec = -1
	# 停住：兩個人一起定格到停住結束（一般擊殺的停頓比較短，取長的），世界其他東西幾乎不動。
	victim.hit_stop.apply(_cfg.finale_freeze_time)
	killer.hit_stop.apply(_cfg.finale_freeze_time)
	_feedback.finale_time_scale = _cfg.finale_freeze_scale
	_layout()
	_dim_material.set_shader_parameter(&"dim", 0.0)
	_band.hide()
	_title.hide()
	_root.modulate.a = 1.0
	visible = true
	await finished


## 鏡頭該看哪：被打的人的身體（飛出去就跟著），往攻擊者挪一點。
func _aim_focus() -> Vector3:
	var body := _victim.visual.body_point()
	var toward_killer := _killer.global_position - body
	toward_killer.y = 0.0
	return body + (toward_killer * FRAME_KILLER_SHARE).limit_length(FRAME_KILLER_MAX_SHIFT) + Vector3(0.0, 0.0, -FRAME_DROP)


func _process(_delta: float) -> void:
	if _playing:
		_update_playing(_seconds_since(_start_usec))
	elif _fade_start_usec >= 0:
		_update_fade(_seconds_since(_fade_start_usec))


func _update_playing(t: float) -> void:
	var slow_start := _cfg.finale_freeze_time
	var slow_end := slow_start + _cfg.finale_slowmo_time
	if t < slow_start:
		_feedback.finale_time_scale = _cfg.finale_freeze_scale
	elif t < slow_end:
		_feedback.finale_time_scale = _cfg.finale_slowmo_scale
	else:
		_feedback.finale_time_scale = 1.0

	# 慢動作一開始推鏡頭、壓暗（先快後慢）。
	var push := clampf((t - slow_start) / maxf(_cfg.finale_push_time, 0.001), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - push, 3.0)
	_focus_point = _aim_focus()
	_camera_rig.set_finale_focus(_focus_point, eased, _cfg.finale_zoom)
	# 平塗：壓暗照推近的進度分階跳上去（鏡頭照舊平滑推）。
	var dim_amount := ceilf(push * FLAT_DIM_STEPS) / FLAT_DIM_STEPS if Art.is_flat() else eased
	_dim_material.set_shader_parameter(&"dim", _cfg.finale_dim * dim_amount)
	_update_spots()

	var title_at := slow_start + _cfg.finale_title_delay
	if t >= title_at:
		_update_title(t - title_at)

	if t >= slow_end + _cfg.finale_hold_time:
		_playing = false
		_feedback.finale_time_scale = 1.0
		_fade_start_usec = Time.get_ticks_usec()
		finished.emit()


## 結算跳出來之後：鏡頭留在推近的位置當結算的背景，壓暗與大字淡掉。
func _update_fade(t: float) -> void:
	_update_spots()
	var left := 1.0 - clampf(t / FADE_OUT_TIME, 0.0, 1.0)
	# 平塗：分階跳著淡掉（壓暗與大字在同一層，一起跳）。
	if Art.is_flat():
		left = ceilf(left * FLAT_DIM_STEPS) / FLAT_DIM_STEPS
	_root.modulate.a = left
	if t >= FADE_OUT_TIME:
		_fade_start_usec = -1
		visible = false


## 大字與紅帶：紅帶從中間往兩邊展開，字從大縮回原大（回彈）。
func _update_title(t: float) -> void:
	if not _title_shown:
		_title_shown = true
		_band.show()
		_title.show()
		Sfx.play(&"heavy_hit", 2.0, 0.62, 0.0)
		Sfx.play(&"land", 0.0, 0.5, 0.0)
		_camera_rig.add_shake(_cfg.shake_hit)
	var open := clampf(t / BAND_OPEN_TIME, 0.0, 1.0)
	_band.scale = Vector2(1.0 - pow(1.0 - open, 3.0), 1.0)
	var pop := clampf(t / TITLE_POP_TIME, 0.0, 1.0)
	_title.scale = Vector2.ONE * lerpf(TITLE_POP_SCALE, 1.0, _ease_out_back(pop))
	_title.modulate.a = clampf(pop * 3.0, 0.0, 1.0)


## 攻擊者與被打的人身邊的亮圈跟著鏡頭換到畫面座標。
func _update_spots() -> void:
	if _victim == null or _killer == null:
		return
	var a := _screen_spot(_victim)
	var b := _screen_spot(_killer)
	_dim_material.set_shader_parameter(&"rect_size", _dim.size)
	_dim_material.set_shader_parameter(&"spot_a", Vector2(a.x, a.y))
	_dim_material.set_shader_parameter(&"radius_a", a.z)
	_dim_material.set_shader_parameter(&"spot_b", Vector2(b.x, b.y))
	_dim_material.set_shader_parameter(&"radius_b", b.z)
	if Art.is_flat():
		_dim_material.set_shader_parameter(&"redraw", floorf(_seconds_since(_start_usec) * FLAT_REDRAW_RATE))


## 角色身體中心在畫面上的位置（x、y）與亮圈半徑換成像素（z）。
func _screen_spot(character: SlimeCharacter) -> Vector3:
	var camera := _camera_rig.camera
	var center := character.visual.body_point() + Vector3.UP * (character.chest_height() + character.visual_height)
	var at := camera.unproject_position(center)
	var edge := camera.unproject_position(center + camera.global_transform.basis.x * _cfg.finale_spot_radius)
	return Vector3(at.x, at.y, at.distance_to(edge))


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim_material = ShaderMaterial.new()
	_dim_material.shader = SPOTLIGHT_SHADER
	_dim_material.set_shader_parameter(&"tint", LookFx.tint(FlatPalette.INK))
	_dim_material.set_shader_parameter(&"hard_edge", Art.is_flat())
	_dim.material = _dim_material
	_root.add_child(_dim)

	# 紅帶：上下各一條奶油白細邊，中間是紅。
	_band = Control.new()
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_band)
	var edge := ColorRect.new()
	edge.color = LookFx.tint(FlatPalette.CREAM)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band.add_child(edge)
	var fill := ColorRect.new()
	fill.color = LookFx.tint(FlatPalette.CRIMSON)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.offset_top = BAND_EDGE
	fill.offset_bottom = -BAND_EDGE
	_band.add_child(fill)

	_title = Label.new()
	_title.name = "Title"
	_title.text = TITLE_TEXT
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	_title.add_theme_color_override(&"font_color", LookFx.tint(FlatPalette.AMBER))
	_title.add_theme_constant_override(&"outline_size", TITLE_OUTLINE)
	_title.add_theme_color_override(&"font_outline_color", LookFx.tint(FlatPalette.INK))
	_title.add_theme_color_override(&"font_shadow_color", LookFx.tint(FlatPalette.INK))
	_title.add_theme_constant_override(&"shadow_offset_x", int(TITLE_SHADOW_OFFSET.x))
	_title.add_theme_constant_override(&"shadow_offset_y", int(TITLE_SHADOW_OFFSET.y))
	_title.add_theme_constant_override(&"shadow_outline_size", TITLE_OUTLINE)
	_root.add_child(_title)


## 照現在的畫面大小擺紅帶與大字（置中，縮放、旋轉都以中心為準）。
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var center := Vector2(view.x * 0.5, view.y * TITLE_CENTER_Y)
	var band_size := Vector2(view.x * BAND_WIDTH_RATIO, BAND_HEIGHT)
	_band.size = band_size
	_band.position = center - band_size * 0.5
	_band.pivot_offset = band_size * 0.5
	_band.rotation = deg_to_rad(BAND_TILT_DEG)
	var title_size := _title.get_combined_minimum_size()
	_title.size = title_size
	_title.position = center - title_size * 0.5
	_title.pivot_offset = title_size * 0.5
	_title.rotation = deg_to_rad(BAND_TILT_DEG)


func _seconds_since(start_usec: int) -> float:
	return float(Time.get_ticks_usec() - start_usec) / 1000000.0


## 回彈緩動：衝過頭一點再回來。
func _ease_out_back(x: float) -> float:
	const OVERSHOOT := 1.70158
	var u := x - 1.0
	return 1.0 + (OVERSHOOT + 1.0) * u * u * u + OVERSHOOT * u * u
