class_name Finisher
extends Node
## 必殺「三連斬」（掛在 JumpSlash 底下，從 character.slash.finisher 拿）：打破必殺球的人拿到。
## 拿到後接下來 finisher_strikes 次跳斬沒有冷卻、攻擊圈放大 finisher_radius_scale 倍（JumpSlash 處理），
## 落地多一圈震波（FinisherOrbDirector 畫）；finisher_duration 秒內沒用完就消失，死掉也會失去。
## 拿著必殺時撿問號箱、技能書的規則照舊（這裡不管）。數值在 GameConfig 的「必殺球」。
## 身上的光環也在這裡畫：地上一圈、身體後面一圈彩色光、繞身體轉的小光球（幾顆＝還剩幾斬）。
## 光環掛在角色外觀（GladiatorVisual）底下，躲進草叢被藏起來時一起藏，不會洩漏位置。

## 結束的原因。
enum EndReason { USED, TIMEOUT, DEATH }

## 拿到三連斬。
signal gained
## 用掉一斬（出手那一刻）。strikes_left 是用掉之後還剩幾斬。
signal strike_used(strikes_left: int)
## 三連斬沒了：用完、時間到或死掉。
signal ended(reason: EndReason)

const HALO_SHADER := preload("res://shaders/finisher_halo.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
## 身體後面那圈光的邊長（公尺，身體直徑約 1.2）。
const HALO_SIZE := 2.7
## 地上那一圈的半徑、離地多高（比腳下圈 0.035 高一點、比腳下圈大一圈）。
const GROUND_RING_RADIUS := 1.2
const GROUND_RING_HEIGHT := 0.045
const GROUND_RING_WIDTH := 0.14
## 繞身體轉的小光球：多大、離身體中心多遠、每秒轉幾弧度。
const SPARK_RADIUS := 0.13
const SPARK_ORBIT := 0.95
const SPARK_TURN_SPEED := 3.2
## 光環一亮一暗的速度（每秒幾下）、最暗到幾成。
const PULSE_SPEED := 2.5
const PULSE_MIN := 0.7
## 最後幾秒開始閃，提醒快沒了。
const EXPIRE_WARNING_TIME := 2.0
## 卡通模式的光環顏色（金、粉、紫、青）；平塗模式用色票。
const CARTOON_COLORS: Array[Color] = [
	Color(1.0, 0.82, 0.25), Color(1.0, 0.45, 0.75), Color(0.65, 0.5, 1.0), Color(0.35, 0.85, 1.0),
]
const CARTOON_SPARK_COLOR := Color(1.0, 0.9, 0.45)

## 還剩幾斬（0 = 沒有三連斬）。
var strikes_left := 0
## 還剩幾秒。
var time_left := 0.0

var _character: SlimeCharacter
var _cfg: GameConfig
var _aura: Node3D
var _ground_ring: GroundRing
var _halo: MeshInstance3D
## 光環是不是平塗的手繪序列圖（是的話不調 shader 的不透明度，快沒了改成硬的一亮一滅）。
var _flat_halo := false
var _halo_material: ShaderMaterial
var _spark_pivot: Node3D
var _sparks: Array[MeshInstance3D] = []
var _clock := 0.0


func _ready() -> void:
	_character = get_parent().get_parent() as SlimeCharacter
	assert(_character != null, "Finisher 必須掛在 SlimeCharacter 的 JumpSlash 底下")
	_cfg = Cfg.data
	assert(_cfg.finisher_strikes >= 1, "finisher_strikes 至少要 1")
	assert(_cfg.finisher_duration > 0.0, "finisher_duration 要大於 0")
	assert(_cfg.finisher_radius_scale > 0.0, "finisher_radius_scale 要大於 0")
	GameEvents.character_died.connect(_on_character_died)


func _process(delta: float) -> void:
	if _aura == null or not _aura.visible:
		return
	_clock += delta
	_update_aura()


func is_active() -> bool:
	return strikes_left > 0


## 拿到三連斬（已經有的話重新算：斬數補滿、時間重算）。死掉的人拿不到。
func grant() -> void:
	if not _character.is_alive():
		push_error("Finisher：%s 已經死了，不能拿三連斬" % _character.display_name)
		return
	strikes_left = _cfg.finisher_strikes
	time_left = _cfg.finisher_duration
	_show_aura()
	gained.emit()


## 出手時用掉一斬（JumpSlash 呼叫）。用完就結束。
func consume() -> void:
	if not is_active():
		push_error("Finisher：沒有三連斬卻要用掉一斬（%s）" % _character.display_name)
		return
	strikes_left -= 1
	strike_used.emit(strikes_left)
	if strikes_left <= 0:
		_end(EndReason.USED)
		return
	_update_sparks()


## 每幀由 JumpSlash（跟冷卻一起）呼叫：倒數，時間到就消失。
func tick(delta: float) -> void:
	if not is_active():
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_end(EndReason.TIMEOUT)


## 沒了（死掉、復活重置）。本來就沒有就什麼都不做。
func clear(reason: EndReason) -> void:
	if is_active():
		_end(reason)


func _end(reason: EndReason) -> void:
	strikes_left = 0
	time_left = 0.0
	if _aura != null:
		_aura.visible = false
	ended.emit(reason)


func _on_character_died(victim: SlimeCharacter, _killer: SlimeCharacter) -> void:
	if victim == _character:
		clear(EndReason.DEATH)


# ---------- 光環 ----------

func _show_aura() -> void:
	if _aura == null:
		_build_aura()
	_clock = 0.0
	_aura.visible = true
	_update_sparks()
	_update_aura()


func _update_aura() -> void:
	var pulse := lerpf(PULSE_MIN, 1.0, 0.5 + 0.5 * sin(_clock * TAU * PULSE_SPEED))
	# 快沒了：一閃一閃。
	if time_left < EXPIRE_WARNING_TIME and fmod(_clock, 0.25) > 0.16:
		pulse *= 0.25
	var grow := _character.visual.grow_scale()
	var body_center := _cfg.body_height * GladiatorVisual.CORE_RATIO * grow + _character.visual_height
	_halo.position.y = body_center
	_halo.scale = Vector3.ONE * grow
	if _flat_halo:
		_halo.visible = pulse >= PULSE_MIN * 0.5
	else:
		_halo_material.set_shader_parameter(&"intensity", pulse)
	_spark_pivot.position.y = body_center
	_spark_pivot.scale = Vector3.ONE * grow
	_spark_pivot.rotation.y = _clock * SPARK_TURN_SPEED
	_ground_ring.set_radius(GROUND_RING_RADIUS * grow)
	_ground_ring.set_opacity(pulse)
	# 地上那一圈跟著跳起來的高度變淡（人在空中時地上的圈只是影子）。
	_ground_ring.visible = _character.visual_height < _cfg.slash_jump_height_base * 0.5


## 小光球顯示幾顆＝還剩幾斬，平均排一圈。
func _update_sparks() -> void:
	for i in _sparks.size():
		var spark := _sparks[i]
		spark.visible = i < strikes_left
		var angle := TAU * i / maxf(strikes_left, 1.0)
		spark.position = Vector3(cos(angle), 0.0, sin(angle)) * SPARK_ORBIT


func _build_aura() -> void:
	var flat := Art.is_flat()
	var colors := _aura_colors()
	_aura = Node3D.new()
	_aura.name = "FinisherAura"
	_character.visual.add_child(_aura)

	_ground_ring = GroundRing.new()
	_ground_ring.name = "GroundRing"
	_ground_ring.position.y = GROUND_RING_HEIGHT
	_ground_ring.set_ring_width(GROUND_RING_WIDTH)
	_ground_ring.set_dashes(10.0)
	var ring_color: Color = FlatPalette.AMBER if flat else CARTOON_COLORS[0]
	_ground_ring.set_colors(Color(ring_color, 0.95), Color(ring_color, 0.18))
	_aura.add_child(_ground_ring)

	_halo_material = ShaderMaterial.new()
	_halo_material.shader = HALO_SHADER
	_halo_material.set_shader_parameter(&"flat_style", flat)
	for i in colors.size():
		_halo_material.set_shader_parameter(StringName("color_%d" % i), colors[i])
	if flat:
		_halo_material.set_shader_parameter(&"ink_color", LookFx.tint(FlatPalette.INK))
		_halo_material.set_shader_parameter(&"core_color", LookFx.tint(FlatPalette.CREAM))
	var quad := QuadMesh.new()
	quad.size = Vector2(HALO_SIZE, HALO_SIZE)
	_halo = MeshInstance3D.new()
	_halo.mesh = quad
	_halo.material_override = _halo_material
	if flat:
		# 平塗（手繪特效風）：光環改播手繪序列圖（跟必殺球同一張，循環、每格重畫）；圖讀不到就先用 shader 那一圈頂著。
		var flat_halo := SpriteVfx.make(FinisherOrb.FLAT_HALO_VFX, HALO_SIZE)
		if flat_halo != null:
			flat_halo.loops = true
			flat_halo.lift_above_ground = false
			_halo = flat_halo
			_flat_halo = true
	_halo.name = "Halo"
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura.add_child(_halo)

	_spark_pivot = Node3D.new()
	_spark_pivot.name = "Sparks"
	_aura.add_child(_spark_pivot)
	var spark_color: Color = LookFx.tint(FlatPalette.CREAM) if flat else CARTOON_SPARK_COLOR
	for i in _cfg.finisher_strikes:
		var spark := _make_spark(spark_color, flat)
		_spark_pivot.add_child(spark)
		_sparks.append(spark)


func _aura_colors() -> Array[Color]:
	if Art.is_flat():
		return [
			LookFx.tint(FlatPalette.AMBER), LookFx.tint(FlatPalette.PINK),
			LookFx.tint(FlatPalette.PURPLE), LookFx.tint(FlatPalette.TEAL),
		]
	return CARTOON_COLORS


## 一顆小光球（不受光、單色、加外框）。
func _make_spark(color: Color, flat: bool) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	ShaderKeeper.keep("unlit_plain", material)
	var outline := ShaderMaterial.new()
	if flat:
		outline.shader = FLAT_OUTLINE_SHADER
		outline.set_shader_parameter(&"pixels_720", 2.0)
	else:
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter(&"thickness", 0.03)
	material.next_pass = outline
	var sphere := SphereMesh.new()
	sphere.radius = SPARK_RADIUS
	sphere.height = SPARK_RADIUS * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var spark := MeshInstance3D.new()
	spark.name = "Spark"
	spark.mesh = sphere
	spark.material_override = material
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return spark
