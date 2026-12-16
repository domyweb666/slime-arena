class_name SlimeVisual
extends Node3D
## 史萊姆的外觀與程式動畫：身體、眼睛、嘴巴、地面影子，以及擠壓拉伸。
## 不用骨骼。身體的高矮用一條彈簧在追目標值，所以落地會自己晃幾下。
##
## 節點層級（由外到內）：
##   HeightPivot（跳起高度）→ Yaw（面向）→ Lean（前傾）→ Squash（擠壓拉伸，原點在腳底）
##   → Spin（翻滾，原點在身體中心）→ 身體、眼睛、嘴巴

const SLIME_SHADER := preload("res://shaders/slime.gdshader")
const SLIME_GHOST_SHADER := preload("res://shaders/slime_ghost.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const RING_SHADER := preload("res://shaders/ring.gdshader")

const SHADOW_HEIGHT := 0.03
const SHADOW_SCALE := 1.15
const SHADOW_ALPHA := 0.38
## 跳到這個高度時影子縮到最小。
const SHADOW_FADE_HEIGHT := 4.0
const SPRING_STEP := 0.008
const STRETCH_MIN := 0.3
const STRETCH_MAX := 1.9
## 垂直速度到這個值時拉伸到最長。
const STRETCH_FULL_SPEED := 10.0
const FROZEN_SHAKE := 0.09
## 復活無敵時身體閃爍：每隔這麼久亮滅一輪。
const INVULN_BLINK_PERIOD := 0.14
## 瞬發跳斬在空中的前傾角度（一般跳斬是翻滾，瞬發改成壓低身體衝過去）。
const INSTANT_LEAN := 0.75
const EYE_COLOR := Color(0.05, 0.05, 0.07)
## 「變大」時身體長大／縮回的速度（每秒變化多少倍）。
const GROW_SPEED := 4.0
## 果凍護盾：包住身體的半透明泡泡，半徑是身體的幾倍、顏色、快沒了開始閃的秒數。
const SHIELD_RADIUS_RATIO := 1.45
const SHIELD_COLOR := Color(0.45, 0.85, 1.0, 0.3)
const SHIELD_BLINK_TIME := 1.0

var _character: SlimeCharacter
var _cfg: GameConfig
var _radius := 0.6

var _shadow: MeshInstance3D
var _shadow_material: ShaderMaterial
var _height_pivot: Node3D
var _yaw: Node3D
var _lean: Node3D
var _squash: Node3D
var _spin: Node3D
var _body_material: ShaderMaterial
## 躲草時換上的半透明身體材質；眼睛嘴巴也各有一份半透明版。
var _ghost_material: ShaderMaterial
var _body: MeshInstance3D
var _face_material: StandardMaterial3D
var _shine_material: StandardMaterial3D
var _ghost_face_material: StandardMaterial3D
var _ghost_shine_material: StandardMaterial3D
var _face_blobs: Array[MeshInstance3D] = []
var _shine_blobs: Array[MeshInstance3D] = []
## 半透明程度：0 = 實心，1 = 完全換成躲草的樣子。_ghost_on 是目標。
var _ghost := 0.0
var _ghost_on := false
var _shield: MeshInstance3D

var _stretch := 1.0
var _stretch_velocity := 0.0
var _flash := 0.0
## 被打方向果凍晃：往哪邊歪多少（x、z 是世界方向，長度是弧度）與角速度。
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO
var _clock := 0.0
var _last_height := 0.0
## 復活時從 0 長回 1。
var _appear := 1.0
## 「變大」的目前倍數（1 = 正常）。
var _grow := 1.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "SlimeVisual 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	_radius = _cfg.body_radius
	_clock = randf() * 10.0
	_build_shadow()
	_build_body()
	_build_shield()


## 每幀更新（角色沒被 Hit Stop 凍住時）。
func update_visual(delta: float) -> void:
	_clock += delta
	var height := _character.visual_height
	var stretch_target := 1.0
	var hop := 0.0
	var lean_target := 0.0
	var spin_angle := 0.0

	match _character.state:
		SlimeCharacter.State.FREE:
			var speed_ratio := clampf(_character.velocity.length() / _cfg.move_speed, 0.0, 1.0)
			var idle_bob := sin(_clock * 2.6) * 0.035
			var run_bob := sin(_clock * 13.0) * 0.1
			stretch_target = 1.0 + lerpf(idle_bob, run_bob, speed_ratio)
			hop = absf(sin(_clock * 6.5)) * 0.14 * speed_ratio
			lean_target = 0.22 * speed_ratio
		SlimeCharacter.State.STUNNED:
			stretch_target = 1.0 + sin(_clock * 32.0) * 0.07
		SlimeCharacter.State.WINDUP:
			stretch_target = _cfg.windup_squash
		SlimeCharacter.State.AIRBORNE:
			var vertical_speed := absf(height - _last_height) / maxf(delta, 0.0001)
			var speed_ratio := clampf(vertical_speed / STRETCH_FULL_SPEED, 0.0, 1.0)
			stretch_target = lerpf(1.0, _cfg.air_stretch, speed_ratio)
			# 瞬發跳斬不翻滾，壓低身體衝過去。
			lean_target = INSTANT_LEAN
			if not _character.slash.is_instant_cast():
				spin_angle = TAU * _cfg.slash_flip_turns * smoothstep(0.0, 1.0, _character.slash.air_progress())
				lean_target = 0.2
		SlimeCharacter.State.KNOCKBACK:
			stretch_target = 1.12
			var remaining := 1.0 - _character.knockback.progress()
			spin_angle = -TAU * _cfg.knockback_spin_turns * (1.0 - remaining * remaining)

	_step_spring(stretch_target, delta)
	_appear = move_toward(_appear, 1.0, delta * 4.0)
	var grow_target := _cfg.grow_body_scale if _character.items.is_grown() else 1.0
	_grow = move_toward(_grow, grow_target, delta * GROW_SPEED)
	var wide := 1.0 / sqrt(_stretch)
	_squash.scale = Vector3(wide, _stretch, wide) * maxf(_appear, 0.001) * _grow
	_squash.position = Vector3.ZERO

	_height_pivot.position.y = height + hop
	var facing := _character.facing
	var yaw_target := atan2(facing.x, facing.z)
	_yaw.rotation.y = lerp_angle(_yaw.rotation.y, yaw_target, 1.0 - exp(-16.0 * delta))
	_lean.rotation.x = lerpf(_lean.rotation.x, lean_target, 1.0 - exp(-12.0 * delta))
	_spin.rotation.x = spin_angle
	# 復活無敵：身體快速閃爍；無敵一結束就固定顯示。
	_spin.visible = true
	if _character.is_invulnerable():
		_spin.visible = fmod(_clock, INVULN_BLINK_PERIOD) < INVULN_BLINK_PERIOD * 0.5

	var lifted := clampf(height / SHADOW_FADE_HEIGHT, 0.0, 1.0)
	_shadow.scale = Vector3.ONE * _radius * SHADOW_SCALE * lerpf(1.0, 0.6, lifted) * _grow
	_update_shield()
	_shadow_material.set_shader_parameter(&"opacity", lerpf(1.0, 0.55, lifted))

	_flash = maxf(_flash - delta / _cfg.hit_flash_time, 0.0)
	_set_body_param(&"flash", _flash)
	_set_body_param(&"hurt", hurt_tint())
	_step_ghost(delta)
	_step_wobble(delta)
	_last_height = height


## Hit Stop 期間每幀呼叫：姿勢定格，被打的那一隻原地抖動。
func update_frozen() -> void:
	if _flash <= 0.0:
		return
	_squash.position = Vector3(
		randf_range(-FROZEN_SHAKE, FROZEN_SHAKE), 0.0, randf_range(-FROZEN_SHAKE, FROZEN_SHAKE)
	)


## 離地瞬間：往上彈一下。
func on_takeoff() -> void:
	_stretch_velocity += 7.0


## 落地瞬間：直接壓扁，之後彈簧自己回彈。strength 0～1。
func on_land(strength: float) -> void:
	_stretch = lerpf(1.0, _cfg.land_squash, clampf(strength, 0.0, 1.0))
	_stretch_velocity = 0.0


## 被打：閃白。
func flash() -> void:
	_flash = 1.0
	_set_body_param(&"flash", _flash)


## 被打中：身體往擊飛方向歪一下、壓扁一下，像果凍被打凹再彈回來。
## 停頓期間不動（update_frozen 不推彈簧），停頓結束才晃，所以會比閃白晚一拍。
func hit_wobble(direction: Vector3, lethal: bool) -> void:
	var flat := Vector2(direction.x, direction.z)
	if flat.length() < 0.01:
		return
	var speed := _cfg.hit_wobble_speed * (_cfg.hit_wobble_lethal_scale if lethal else 1.0)
	_wobble_velocity += flat.normalized() * speed
	_stretch_velocity -= 5.0


## 現在往哪邊歪多少（測試用）：x、z 是世界方向，長度是弧度。
func wobble_tilt() -> Vector2:
	return _wobble


## 殘血變紅的程度（0～1）：血量高於門檻是 0；低於門檻從 hurt_tint_min 往 hurt_tint_max 加深，並且慢慢呼吸。
func hurt_tint() -> float:
	var ratio := _character.health.ratio()
	var from := _cfg.hurt_tint_from_ratio
	if not _character.is_alive() or ratio >= from or from <= 0.0:
		return 0.0
	var depth := lerpf(_cfg.hurt_tint_min, _cfg.hurt_tint_max, 1.0 - ratio / from)
	var pulse := 0.75 + 0.25 * sin(_clock * TAU * _cfg.hurt_tint_pulse_speed)
	return clampf(depth * pulse, 0.0, 1.0)


## 躲在草叢裡、本機玩家看不到的時候：整個外觀連影子一起藏起來。
## 切的是這個節點自己的 visible，跟死亡（HeightPivot）、無敵閃爍（Spin）互不干擾。
func set_concealed(concealed: bool) -> void:
	visible = not concealed


## 躲在草裡、但本機玩家看得到（自己、同一叢草裡的人）：身體變半透明，讓人知道現在是隱身的。
## 進出草叢會在 grass_ghost_fade_time 內漸變。
func set_ghost(on: bool) -> void:
	_ghost_on = on


## 現在半透明到什麼程度（0 = 實心，1 = 完全半透明）。
func ghost_amount() -> float:
	return _ghost


func play_death() -> void:
	_height_pivot.visible = false
	_shadow.visible = false


func play_respawn() -> void:
	_height_pivot.visible = true
	_shadow.visible = true
	_flash = 0.0
	_appear = 0.0
	_stretch = 0.5
	_stretch_velocity = 6.0
	_last_height = 0.0
	_spin.rotation.x = 0.0
	_wobble = Vector2.ZERO
	_wobble_velocity = Vector2.ZERO
	_height_pivot.basis = Basis.IDENTITY
	_set_body_param(&"flash", 0.0)
	_ghost_on = false
	_ghost = 0.0
	_apply_ghost()


## 平常與半透明兩份身體材質的參數一起設，切換時才不會跳色。
func _set_body_param(param: StringName, value: Variant) -> void:
	_body_material.set_shader_parameter(param, value)
	_ghost_material.set_shader_parameter(param, value)


func _step_ghost(delta: float) -> void:
	var target := 1.0 if _ghost_on else 0.0
	if _ghost == target:
		return
	_ghost = move_toward(_ghost, target, delta / maxf(_cfg.grass_ghost_fade_time, 0.001))
	_apply_ghost()


## 半透明時換成沒有外框的半透明材質（外框是撐大的背面，身體透明時會從裡面透出來）。
func _apply_ghost() -> void:
	var ghosted := _ghost > 0.0
	_body.material_override = _ghost_material if ghosted else _body_material
	for blob in _face_blobs:
		blob.material_override = _ghost_face_material if ghosted else _face_material
	for blob in _shine_blobs:
		blob.material_override = _ghost_shine_material if ghosted else _shine_material
	if not ghosted:
		return
	var opacity := lerpf(1.0, _cfg.grass_ghost_opacity, _ghost)
	_ghost_material.set_shader_parameter(&"opacity", opacity)
	_ghost_face_material.albedo_color.a = opacity
	_ghost_shine_material.albedo_color.a = opacity


## 「變大」的目前倍數（1 = 正常大小）。
func grow_scale() -> float:
	return _grow


## 果凍護盾泡泡：有護盾才顯示，跟著身體大小，最後一秒閃爍。
func _update_shield() -> void:
	var shield_left := _character.items.shield_left
	_shield.visible = shield_left > 0.0
	if not _shield.visible:
		return
	if shield_left < SHIELD_BLINK_TIME:
		_shield.visible = fmod(_clock, 0.2) < 0.12
	_shield.scale = Vector3.ONE * _grow
	_shield.position.y = _radius * _grow


## 果凍晃的彈簧（跟擠壓一樣拆小步算），算完套在 HeightPivot 上：以腳底為軸往 _wobble 的方向歪。
func _step_wobble(delta: float) -> void:
	if _wobble == Vector2.ZERO and _wobble_velocity == Vector2.ZERO:
		return
	var steps := maxi(ceili(delta / SPRING_STEP), 1)
	var step := delta / steps
	for i in steps:
		_wobble_velocity += -_wobble * _cfg.hit_wobble_stiffness * step
		_wobble_velocity *= exp(-_cfg.hit_wobble_damping * step)
		_wobble += _wobble_velocity * step
	_wobble = _wobble.limit_length(_cfg.hit_wobble_max)
	if _wobble.length() < 0.001 and _wobble_velocity.length() < 0.01:
		_wobble = Vector2.ZERO
		_wobble_velocity = Vector2.ZERO
		_height_pivot.basis = Basis.IDENTITY
		return
	# 繞「上方 × 傾倒方向」這條軸轉正角度，頭頂就會往傾倒方向倒。
	var lean_dir := Vector3(_wobble.x, 0.0, _wobble.y).normalized()
	_height_pivot.basis = Basis(Vector3.UP.cross(lean_dir).normalized(), _wobble.length())


## 彈簧拆成小步算，慢動作或掉幀時才不會爆掉。
func _step_spring(target: float, delta: float) -> void:
	var steps := maxi(ceili(delta / SPRING_STEP), 1)
	var step := delta / steps
	for i in steps:
		_stretch_velocity += (target - _stretch) * _cfg.squash_stiffness * step
		_stretch_velocity *= exp(-_cfg.squash_damping * step)
		_stretch += _stretch_velocity * step
	_stretch = clampf(_stretch, STRETCH_MIN, STRETCH_MAX)


func _build_shadow() -> void:
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = RING_SHADER
	_shadow_material.set_shader_parameter(&"ring_color", Color(0, 0, 0, 0))
	_shadow_material.set_shader_parameter(&"fill_color", Color(0, 0, 0, SHADOW_ALPHA))
	_shadow_material.set_shader_parameter(&"ring_width", 0.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = plane
	_shadow.material_override = _shadow_material
	_shadow.position.y = SHADOW_HEIGHT
	_shadow.scale = Vector3.ONE * _radius * SHADOW_SCALE
	add_child(_shadow)


func _build_body() -> void:
	_height_pivot = _add_pivot(self, "HeightPivot")
	_yaw = _add_pivot(_height_pivot, "Yaw")
	_lean = _add_pivot(_yaw, "Lean")
	_squash = _add_pivot(_lean, "Squash")
	_spin = _add_pivot(_squash, "Spin")
	_spin.position.y = _radius

	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	_body_material = ShaderMaterial.new()
	_body_material.shader = SLIME_SHADER
	_body_material.set_shader_parameter(&"albedo", _character.body_color)
	_body_material.next_pass = outline_material

	# 圓滑球體：果凍感由 slime shader 算出來。
	var sphere := SphereMesh.new()
	sphere.radius = _radius
	sphere.height = _radius * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = sphere
	body.material_override = _body_material
	_spin.add_child(body)
	_body = body

	_ghost_material = ShaderMaterial.new()
	_ghost_material.shader = SLIME_GHOST_SHADER
	_ghost_material.set_shader_parameter(&"albedo", _character.body_color)

	_face_material = StandardMaterial3D.new()
	_face_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_face_material.albedo_color = EYE_COLOR
	_shine_material = StandardMaterial3D.new()
	_shine_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shine_material.albedo_color = Color.WHITE
	_ghost_face_material = _face_material.duplicate()
	_ghost_face_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_shine_material = _shine_material.duplicate()
	_ghost_shine_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	for side: float in [-1.0, 1.0]:
		var eye := _add_blob(_spin, 0.11, _face_material)
		eye.name = "Eye"
		eye.position = Vector3(side * 0.38, 0.32, 0.86).normalized() * _radius * 0.97
		eye.scale = Vector3(1.0, 1.35, 0.6)
		_face_blobs.append(eye)
		var shine := _add_blob(eye, 0.04, _shine_material)
		shine.position = Vector3(0.03, 0.045, 0.08)
		_shine_blobs.append(shine)

	var mouth := _add_blob(_spin, 0.07, _face_material)
	_face_blobs.append(mouth)
	mouth.name = "Mouth"
	mouth.position = Vector3(0.0, 0.04, 1.0).normalized() * _radius * 0.98
	mouth.scale = Vector3(1.5, 0.5, 0.5)


func _build_shield() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = SHIELD_COLOR
	var sphere := SphereMesh.new()
	sphere.radius = _radius * SHIELD_RADIUS_RATIO
	sphere.height = _radius * SHIELD_RADIUS_RATIO * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_shield = MeshInstance3D.new()
	_shield.name = "Shield"
	_shield.mesh = sphere
	_shield.material_override = material
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	_height_pivot.add_child(_shield)


func _add_pivot(parent: Node3D, pivot_name: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	parent.add_child(pivot)
	return pivot


func _add_blob(parent: Node3D, blob_radius: float, material: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = blob_radius
	sphere.height = blob_radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	var blob := MeshInstance3D.new()
	blob.mesh = sphere
	blob.material_override = material
	parent.add_child(blob)
	return blob
