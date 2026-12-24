class_name FinisherOrb
extends Node3D
## 必殺球：一顆浮在半空（約跳斬頂點高度）、一邊轉一邊發光的彩色球，後面一圈彩色光環，
## 旁邊繞著幾顆小光球（幾顆＝還要再打幾下），正下方地上一圈實線圈（打中的範圍）加一塊影子。
## 金色方塊的問號箱、扁扁的技能書都長得不一樣，一眼分得開。
## 平常在安全區裡慢慢飄；被縮圈留在圈外（或太靠近圈邊）就往圈內飄。
## 跳斬落點在地上那一圈裡就算打中一下（判定由 FinisherOrbDirector 叫 can_be_hit_at／strike）：
## 閃白、晃一下、被打偏一點；打滿 finisher_orb_hits 下就破掉。數值在 GameConfig 的「必殺球」。

const GROUP := &"finisher_orbs"
const ORB_SHADER := preload("res://shaders/finisher_orb.gdshader")
const HALO_SHADER := preload("res://shaders/finisher_halo.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")

## 球的半徑（公尺，史萊姆半徑 0.6）、光環邊長。
const BALL_RADIUS := 0.55
const HALO_SIZE := 2.6
## 平塗（手繪特效風）的光環序列圖（assets/flat/vfx 底下的資料夾名）。
const FLAT_HALO_VFX := "orb-halo"
## 卡通模式外框粗細（公尺）。平塗模式外框照規格 3 像素（outline_flat 的預設）。
const OUTLINE_THICKNESS := 0.05
## 上下飄多少、多快；球自己轉多快（弧度／秒，繞直立軸加一點斜軸）。
const BOB_AMOUNT := 0.15
const BOB_SPEED := 2.2
const TURN_SPEED := 1.6
const TILT := 0.45
## 繞球轉的小光球：多大、離球心多遠、每秒轉幾弧度。
const SATELLITE_RADIUS := 0.14
const SATELLITE_ORBIT := 0.95
const SATELLITE_TURN_SPEED := 2.4
## 地上的圈（打中範圍）離地多高、線寬；影子多大、多深。
const RING_HEIGHT := 0.04
const RING_WIDTH := 0.1
const SHADOW_HEIGHT := 0.03
const SHADOW_RADIUS := 0.6
const SHADOW_ALPHA := 0.35
## 隨機飄的目的地離圈邊、牆至少幾公尺；離圈邊不到這麼遠就算太靠邊、往圈內飄。
const DRIFT_MARGIN := 2.0
## 走到離目的地這麼近就換下一個目的地。
const DRIFT_REACH := 0.5
## 被打偏：一開始的速度是「偏多遠 × 這個值」，之後照這個值指數減速（走完剛好是偏多遠）。
const PUSH_DECAY := 7.0
## 被打中：閃白多久、放大到幾倍再彈回來、晃多大多久。
const FLASH_TIME := 0.18
## 平塗（手繪特效風）的閃白不做中間值：整顆白一格、原色一格，跳這麼多下；每格幾秒。
const FLAT_FLASH_FRAME := 0.06
const FLAT_FLASH_BLINKS := 2
const HIT_PUNCH_SCALE := 1.35
const HIT_PUNCH_TIME := 0.3
const SHAKE_AMOUNT := 0.18
const SHAKE_TIME := 0.25
const APPEAR_TIME := 0.35
## 卡通模式的顏色（金、粉、紫、青）；平塗模式用色票。地上圈卡通用粉紅、平塗用 PINK。
const CARTOON_COLORS: Array[Color] = [
	Color(1.0, 0.82, 0.25), Color(1.0, 0.45, 0.75), Color(0.65, 0.5, 1.0), Color(0.35, 0.85, 1.0),
]
const CARTOON_RING_COLOR := Color(1.0, 0.5, 0.85)
const CARTOON_SATELLITE_COLOR := Color(1.0, 0.95, 0.7)

## 還要再打幾下才破。
var hits_left := 0

var _cfg: GameConfig
var _zone: SafeZone
var _float: Node3D
var _ball: MeshInstance3D
var _ball_material: ShaderMaterial
var _satellite_pivot: Node3D
var _satellites: Array[MeshInstance3D] = []
var _clock := 0.0
var _broken := false
var _wander_point := Vector3.ZERO
## 這一幀自己飄的速度（AI 預判用），以及被打偏還剩的速度。
var _drift_velocity := Vector3.ZERO
var _push_velocity := Vector3.ZERO
var _flash_left := 0.0
var _shake_left := 0.0
var _punch_tween: Tween


## 加進場景前呼叫：出在哪裡、跟著哪個安全區飄。
func setup(point: Vector3, safe_zone: SafeZone) -> void:
	position = Vector3(point.x, 0.0, point.z)
	_zone = safe_zone


func _ready() -> void:
	assert(_zone != null, "FinisherOrb 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.finisher_orb_hits >= 1, "finisher_orb_hits 至少要 1")
	assert(_cfg.finisher_orb_hit_radius > 0.0, "finisher_orb_hit_radius 要大於 0")
	add_to_group(GROUP)
	hits_left = _cfg.finisher_orb_hits
	_clock = randf() * 10.0
	_wander_point = global_position
	_build()
	_float.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_float, ^"scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_clock += delta
	_drift(delta)
	_animate(delta)


func is_broken() -> bool:
	return _broken


## 球的正下方（地面上，y = 0）。
func ground_position() -> Vector3:
	return Vector3(global_position.x, 0.0, global_position.z)


## 球心的位置（特效用）。
func ball_position() -> Vector3:
	return _float.global_position


## 球現在自己飄的速度（不含被打偏），AI 預判落點用。
func drift_velocity() -> Vector3:
	return _drift_velocity


## 跳斬落在 point 算不算打中：還沒破、落點離球的正下方不超過打中範圍。
func can_be_hit_at(point: Vector3) -> bool:
	if _broken:
		return false
	var offset := point - global_position
	offset.y = 0.0
	return offset.length() <= _cfg.finisher_orb_hit_radius


## 被落在 from 的跳斬打中一下：閃白、晃、往外偏（從落點往球的方向推；正好落在正下方就沿 fallback 推）。
## 回傳這一下是不是打破了。已經破了就什麼都不做、回傳 false。
func strike(from: Vector3, fallback: Vector3) -> bool:
	if _broken:
		return false
	hits_left -= 1
	var away := global_position - from
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(fallback.x, 0.0, fallback.z)
	if away.length() > 0.001:
		_push_velocity = away.normalized() * _cfg.finisher_orb_hit_push * PUSH_DECAY
	_flash_left = _flash_total()
	_shake_left = SHAKE_TIME
	_update_satellites()
	if _punch_tween != null:
		_punch_tween.kill()
	_ball.scale = Vector3.ONE * HIT_PUNCH_SCALE
	_punch_tween = create_tween()
	_punch_tween.tween_property(_ball, ^"scale", Vector3.ONE, HIT_PUNCH_TIME).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if hits_left <= 0:
		_broken = true
	return _broken


## 破掉：從場上收掉（爆開的特效由 FinisherOrbDirector 播）。
func shatter() -> void:
	_broken = true
	remove_from_group(GROUP)
	queue_free()


## 慢慢飄：在安全區裡挑一點飄過去，到了再挑下一點；太靠近圈邊或在圈外就往圈心飄（快一點）。
## 被打偏的速度另外疊上去、慢慢減掉。最後限制在場地地板上。
func _drift(delta: float) -> void:
	var here := ground_position()
	var from_center := here - _zone.center
	from_center.y = 0.0
	var direction := Vector3.ZERO
	var speed := _cfg.finisher_orb_drift_speed
	if from_center.length() > maxf(_zone.radius - DRIFT_MARGIN, 0.0):
		direction = -from_center
		speed = _cfg.finisher_orb_return_speed
		_wander_point = here
	else:
		var to_wander := _wander_point - here
		to_wander.y = 0.0
		if to_wander.length() < DRIFT_REACH or not _zone.is_inside(_wander_point):
			_wander_point = _zone.random_point_inside(DRIFT_MARGIN)
			to_wander = _wander_point - here
			to_wander.y = 0.0
		direction = to_wander
	_drift_velocity = Vector3.ZERO
	if direction.length() > 0.001:
		_drift_velocity = direction.normalized() * speed
	global_position += (_drift_velocity + _push_velocity) * delta
	_push_velocity *= exp(-PUSH_DECAY * delta)
	var limit := _cfg.arena_half_size - 1.0
	global_position = Vector3(
		clampf(global_position.x, -limit, limit), 0.0, clampf(global_position.z, -limit, limit)
	)


func _animate(delta: float) -> void:
	_ball.rotation.y += TURN_SPEED * delta
	_satellite_pivot.rotation.y -= SATELLITE_TURN_SPEED * delta
	var shake := Vector3.ZERO
	if _shake_left > 0.0:
		_shake_left = maxf(_shake_left - delta, 0.0)
		var amount := SHAKE_AMOUNT * _shake_left / SHAKE_TIME
		shake = Vector3(randf_range(-amount, amount), randf_range(-amount, amount), randf_range(-amount, amount))
	_float.position = Vector3(0.0, _cfg.finisher_orb_float_height + sin(_clock * BOB_SPEED) * BOB_AMOUNT, 0.0) + shake
	_flash_left = maxf(_flash_left - delta, 0.0)
	_ball_material.set_shader_parameter(&"flash", _flash_amount())


## 閃白從頭到尾幾秒。平塗：白、原色輪流，最後一格白完就結束（跳 2 下 = 白、原色、白 三格）。
func _flash_total() -> float:
	if Art.is_flat():
		return FLAT_FLASH_FRAME * (FLAT_FLASH_BLINKS * 2 - 1)
	return FLASH_TIME


## 現在要多白（0～1）。卡通：從全白平滑退回原色。平塗：只有全白或原色，照格子跳。
func _flash_amount() -> float:
	if not Art.is_flat():
		return _flash_left / FLASH_TIME
	if _flash_left <= 0.0:
		return 0.0
	var frame := int((_flash_total() - _flash_left) / FLAT_FLASH_FRAME)
	return 1.0 if frame % 2 == 0 else 0.0


## 小光球顯示幾顆＝還要打幾下，平均排一圈。
func _update_satellites() -> void:
	for i in _satellites.size():
		var satellite := _satellites[i]
		satellite.visible = i < hits_left
		var angle := TAU * i / maxf(hits_left, 1.0)
		satellite.position = Vector3(cos(angle), 0.0, sin(angle)) * SATELLITE_ORBIT


func _build() -> void:
	var flat := Art.is_flat()
	var colors := _colors()

	var shadow := GroundRing.new()
	shadow.name = "Shadow"
	shadow.position.y = SHADOW_HEIGHT
	shadow.set_radius(SHADOW_RADIUS)
	shadow.set_ring_width(0.0)
	var shadow_color: Color = FlatPalette.INK if flat else Color(0.04, 0.04, 0.06)
	shadow.set_colors(Color(shadow_color, 0.0), Color(shadow_color, SHADOW_ALPHA))
	add_child(shadow)

	var ring := GroundRing.new()
	ring.name = "HitRing"
	ring.position.y = RING_HEIGHT
	ring.set_radius(_cfg.finisher_orb_hit_radius)
	ring.set_ring_width(RING_WIDTH)
	var ring_color: Color = FlatPalette.PINK if flat else CARTOON_RING_COLOR
	ring.set_colors(Color(ring_color, 0.95), Color(ring_color, 0.16))
	# 平塗：手繪圈線。
	ring.use_sketch()
	add_child(ring)

	_float = Node3D.new()
	_float.name = "Float"
	_float.position.y = _cfg.finisher_orb_float_height
	add_child(_float)

	_ball_material = ShaderMaterial.new()
	_ball_material.shader = ORB_SHADER
	_ball_material.set_shader_parameter(&"flat_style", flat)
	for i in colors.size():
		_ball_material.set_shader_parameter(StringName("color_%d" % i), colors[i])
	if flat:
		_ball_material.set_shader_parameter(&"ink_color", LookFx.tint(FlatPalette.INK))
		_ball_material.set_shader_parameter(&"highlight_color", LookFx.tint(FlatPalette.CREAM))
	_ball_material.next_pass = _outline_material(flat, OUTLINE_THICKNESS, 3.0)
	var sphere := SphereMesh.new()
	sphere.radius = BALL_RADIUS
	sphere.height = BALL_RADIUS * 2.0
	var tilt := Node3D.new()
	tilt.name = "Tilt"
	tilt.rotation.z = TILT
	_float.add_child(tilt)
	_ball = MeshInstance3D.new()
	_ball.name = "Ball"
	_ball.mesh = sphere
	_ball.material_override = _ball_material
	tilt.add_child(_ball)

	var halo_material := ShaderMaterial.new()
	halo_material.shader = HALO_SHADER
	halo_material.set_shader_parameter(&"flat_style", flat)
	for i in colors.size():
		halo_material.set_shader_parameter(StringName("color_%d" % i), colors[i])
	if flat:
		halo_material.set_shader_parameter(&"ink_color", LookFx.tint(FlatPalette.INK))
		halo_material.set_shader_parameter(&"core_color", LookFx.tint(FlatPalette.CREAM))
	var quad := QuadMesh.new()
	quad.size = Vector2(HALO_SIZE, HALO_SIZE)
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.material_override = halo_material
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if flat:
		# 平塗（手繪特效風）：光環改播手繪序列圖（一圈長短不一的四色火焰尖刺，循環、每格重畫），不用 shader 畫的正圓環。
		# 圖讀不到（SpriteVfx 已經大聲報錯）就先用 shader 那一圈頂著。
		var flat_halo := SpriteVfx.make(FLAT_HALO_VFX, HALO_SIZE)
		if flat_halo != null:
			flat_halo.loops = true
			flat_halo.lift_above_ground = false
			halo = flat_halo
	halo.name = "Halo"
	_float.add_child(halo)

	_satellite_pivot = Node3D.new()
	_satellite_pivot.name = "Satellites"
	_float.add_child(_satellite_pivot)
	var satellite_color: Color = LookFx.tint(FlatPalette.CREAM) if flat else CARTOON_SATELLITE_COLOR
	var satellite_mesh := SphereMesh.new()
	satellite_mesh.radius = SATELLITE_RADIUS
	satellite_mesh.height = SATELLITE_RADIUS * 2.0
	satellite_mesh.radial_segments = 12
	satellite_mesh.rings = 6
	for i in _cfg.finisher_orb_hits:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = satellite_color
		ShaderKeeper.keep("unlit_plain", material)
		material.next_pass = _outline_material(flat, 0.03, 2.0)
		var satellite := MeshInstance3D.new()
		satellite.name = "Satellite"
		satellite.mesh = satellite_mesh
		satellite.material_override = material
		satellite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_satellite_pivot.add_child(satellite)
		_satellites.append(satellite)
	_update_satellites()


func _colors() -> Array[Color]:
	if Art.is_flat():
		return [
			LookFx.tint(FlatPalette.AMBER), LookFx.tint(FlatPalette.PINK),
			LookFx.tint(FlatPalette.PURPLE), LookFx.tint(FlatPalette.TEAL),
		]
	return CARTOON_COLORS


## 外框：平塗用螢幕像素粗細（pixels_720），卡通用世界單位粗細（thickness）。
func _outline_material(flat: bool, thickness: float, pixels_720: float) -> ShaderMaterial:
	var outline := ShaderMaterial.new()
	if flat:
		outline.shader = FLAT_OUTLINE_SHADER
		outline.set_shader_parameter(&"pixels_720", pixels_720)
	else:
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter(&"thickness", thickness)
	return outline
