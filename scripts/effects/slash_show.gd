class_name SlashShow
extends Node3D
## 跳斬手感樣張的演出（SlashStyle 1 以上才動；樣式 0 這裡什麼都不做）。ImpactFeedback 建一個，聽同樣的戰鬥事件，
## 在它原本的落地特效之後再加：
## 1 重摔：鏡頭往下頓一下、整個畫面頓一小格（玩家有參與才頓）、被打的人閃白更濃多歪一下。
## 2 裂地：再加地上的裂痕、塵土衝擊波（擴到攻擊半徑為止）、碎石、劍的殘影。
## 3 蓄力：再加腳下的蓄力圈；蓄越久落地的東西越大，蓄滿多一圈、多一輪碎石。
## 只管畫面，不碰任何規則。

## 沙地的顏色：塵土、碎石（深淺兩種）。
const DUST_COLOR := Color(0.78, 0.62, 0.4)
const ROCK_LIGHT := Color(0.62, 0.5, 0.36)
const ROCK_DARK := Color(0.36, 0.27, 0.19)
## 塵土一團多大（公尺）、離地多高。
const PUFF_SIZE := 0.75
const PUFF_HEIGHT := 0.3
## 蓄力圈：蓄滿時的半徑（公尺）、離地多高。
const CHARGE_RING_RADIUS := 1.3
const CHARGE_RING_HEIGHT := 0.05

var _feedback: ImpactFeedback
var _camera_rig: CameraRig
var _cracks: Array[GroundCrack] = []
var _sword_trails: Dictionary = {}
var _puff_texture: GradientTexture2D
var _charge_ring: GroundRing
var _charge_rim: GroundRing
var _clock := 0.0
## 上一幀蓄了幾成（剛蓄滿的那一刻腳下噴一圈塵土）。
var _last_charge := 0.0


func setup(feedback: ImpactFeedback, camera_rig: CameraRig) -> void:
	_feedback = feedback
	_camera_rig = camera_rig


func _ready() -> void:
	assert(_feedback != null and _camera_rig != null, "SlashShow 要先呼叫 setup() 再加進場景")
	name = "SlashShow"
	GameEvents.slash_landed.connect(_on_slash_landed)


func _process(delta: float) -> void:
	if not SlashStyle.heavy():
		if _charge_ring != null:
			_charge_ring.visible = false
			_charge_rim.visible = false
		return
	_clock += delta
	if SlashStyle.heavy():
		_ensure_sword_trails()
	if SlashStyle.cracking():
		GroundCrack.warm_up()
	_update_charge_ring()


## 現在地上有幾塊裂痕（測試用）。
func crack_count() -> int:
	_drop_gone_cracks()
	return _cracks.size()


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, kills: int) -> void:
	if not SlashStyle.heavy() or not attacker.slash.is_heavy_cast():
		return
	var involved := attacker.is_local_player
	for victim: SlimeCharacter in victims:
		involved = involved or victim.is_local_player
	var charge := attacker.slash.cast_charge()
	var full := charge >= SlashStyle.CHARGE_FULL_FROM
	var reach := 1.0 if involved else Cfg.data.bystander_shake_scale
	var has_hit := not victims.is_empty()

	# 鏡頭往下頓：打空小、打中大、打倒最大；蓄力再加。
	var kick := SlashStyle.KICK_MISS
	if kills > 0:
		kick = SlashStyle.KICK_KILL
	elif has_hit:
		kick = SlashStyle.KICK_HIT
	_camera_rig.kick(kick * reach * (1.0 + charge))

	if has_hit:
		_shove(center, victims)
		# 整個畫面頓一小格：只有玩家有參與的那一下。
		if involved:
			var freeze := SlashStyle.FREEZE_HIT
			if kills > 0:
				freeze = SlashStyle.CRACK_FREEZE_KILL if SlashStyle.cracking() else SlashStyle.FREEZE_KILL
			if full:
				freeze = maxf(freeze, SlashStyle.CHARGE_FREEZE_FULL)
			_feedback.freeze_frame(freeze)

	if not SlashStyle.cracking():
		return
	var radius := attacker.slash.cast_radius()
	var amount := _feedback.effect_amount(attacker.is_local_player)
	_add_crack(center, radius, amount, 1.0 + charge)
	_spawn_wave(center, radius, amount, 1.0)
	_spawn_rocks(center, radius, amount, 1.0 + charge)
	Sfx.play(&"land", (0.0 if involved else ImpactFeedback.BYSTANDER_VOLUME_DB) - 2.0, 0.55)
	if full:
		_full_charge_landing(center, radius, amount)


## 被打的人閃白更濃、多歪一下。
func _shove(center: Vector3, victims: Array) -> void:
	for victim: SlimeCharacter in victims:
		victim.visual.flash_harder(SlashStyle.FLASH_ALPHA)
		var away := victim.global_position - center
		away.y = 0.0
		victim.visual.hit_wobble(away, false)


## 玩家的招式打中人：跟重摔同一套（鏡頭往下頓、整個畫面頓一小格、被打的人閃白）。
func punch(center: Vector3, victims: Array, kills: int) -> void:
	_camera_rig.kick(SlashStyle.KICK_KILL if kills > 0 else SlashStyle.KICK_HIT)
	_shove(center, victims)
	_feedback.freeze_frame(SlashStyle.FREEZE_KILL if kills > 0 else SlashStyle.FREEZE_HIT)


## 蓄滿的落地：晚一拍再一圈塵土、多一輪大碎石、一圈琥珀色往外擴到攻擊半徑、鏡頭多震一下。
func _full_charge_landing(center: Vector3, radius: float, amount: float) -> void:
	var ring := ImpactRing.Spec.new()
	ring.radius_from = radius * 0.2
	ring.radius_to = radius
	ring.width_from = 0.9
	ring.width_to = 0.12
	ring.life = 0.4
	ring.color = FlatPalette.AMBER
	ring.fill_alpha = 0.3
	ring.fill_color = FlatPalette.CREAM
	ImpactRing.spawn(self, center, ring)
	_spawn_rocks(center, radius, amount, 2.0)
	_spawn_column(center, amount)
	_camera_rig.add_shake(Cfg.data.shake_hit)
	await get_tree().create_timer(0.12, false).timeout
	_spawn_wave(center, radius, amount, 1.25)


## 地上的裂痕：最長的幾條剛好裂到攻擊半徑。場上太多塊就先收最舊的。
func _add_crack(center: Vector3, radius: float, amount: float, power: float) -> void:
	_drop_gone_cracks()
	while _cracks.size() >= SlashStyle.CRACK_MAX:
		_cracks.pop_front().queue_free()
	var life := SlashStyle.CRACK_LIFE * (0.6 + 0.4 * amount) * minf(power, 1.5)
	_cracks.append(GroundCrack.spawn(self, center, radius, life, SlashStyle.CRACK_FADE, lerpf(0.75, 1.0, amount)))


func _drop_gone_cracks() -> void:
	var kept: Array[GroundCrack] = []
	for i in _cracks.size():
		# 已經淡完收掉的那幾塊不能直接拿出來當 GroundCrack 用，先看還在不在。
		if is_instance_valid(_cracks[i]) and not _cracks[i].is_queued_for_deletion():
			kept.append(_cracks[i])
	_cracks = kept


## 塵土衝擊波：一圈塵土從落點貼地往外推，推到攻擊半徑剛好停下來，再慢慢散掉。
func _spawn_wave(center: Vector3, radius: float, amount: float, strength: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.albedo_texture = _puff()
	material.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * PUFF_SIZE * strength
	quad.material = material

	var particles := CPUParticles3D.new()
	particles.mesh = quad
	particles.amount = maxi(roundi(SlashStyle.WAVE_PUFFS * amount * strength), 6)
	particles.lifetime = SlashStyle.WAVE_TIME * 2.2
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = Vector3.RIGHT
	particles.spread = 180.0
	particles.flatness = 1.0
	particles.gravity = Vector3(0.0, 0.9, 0.0)
	# 等減速：剛好在 WAVE_TIME 秒後停在「塵土外緣 = 攻擊半徑」的地方。
	var travel := maxf(radius - PUFF_SIZE * strength * 0.45, 0.3)
	var speed := 2.0 * travel / SlashStyle.WAVE_TIME
	particles.initial_velocity_min = speed
	particles.initial_velocity_max = speed
	particles.damping_min = speed / SlashStyle.WAVE_TIME
	particles.damping_max = speed / SlashStyle.WAVE_TIME
	particles.scale_amount_min = 0.8
	particles.scale_amount_max = 1.15
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(0.45, 1.0))
	grow.add_point(Vector2(1.0, 1.2))
	particles.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(DUST_COLOR, 0.7))
	fade.set_color(1, Color(DUST_COLOR, 0.0))
	fade.add_point(0.45, Color(DUST_COLOR, 0.55))
	particles.color_ramp = fade
	particles.position = Vector3(center.x, PUFF_HEIGHT, center.z)
	add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


## 碎石：幾塊小石頭從落點附近彈起來再掉下去。
func _spawn_rocks(center: Vector3, radius: float, amount: float, power: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.15, 0.17) * minf(power, 1.25)
	box.material = material
	var particles := CPUParticles3D.new()
	particles.mesh = box
	particles.amount = maxi(roundi(SlashStyle.ROCKS * amount * power), 3)
	particles.lifetime = 0.75
	particles.one_shot = true
	particles.explosiveness = 1.0
	# 從落點外圈那一環彈起來，不要蓋住砸下來的人。
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_axis = Vector3.UP
	particles.emission_ring_height = 0.0
	particles.emission_ring_radius = radius * 0.85
	particles.emission_ring_inner_radius = radius * 0.5
	particles.direction = Vector3.UP
	particles.spread = 38.0
	particles.gravity = Vector3(0.0, -22.0, 0.0)
	particles.initial_velocity_min = SlashStyle.ROCK_SPEED * 0.6 * sqrt(power)
	particles.initial_velocity_max = SlashStyle.ROCK_SPEED * sqrt(power)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.3
	particles.particle_flag_rotate_y = true
	particles.angle_min = 0.0
	particles.angle_max = 360.0
	particles.angular_velocity_min = -540.0
	particles.angular_velocity_max = 540.0
	var tones := Gradient.new()
	tones.set_color(0, ROCK_DARK)
	tones.set_color(1, ROCK_LIGHT)
	particles.color_initial_ramp = tones
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.8, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	particles.position = Vector3(center.x, 0.12, center.z)
	add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


## 蓄滿的落地：落點正中間一道塵土往上衝。
func _spawn_column(center: Vector3, amount: float) -> void:
	var dust := ParticleBurst.Spec.new()
	dust.color = DUST_COLOR
	dust.amount = maxi(roundi(18 * amount), 8)
	dust.lifetime = 0.6
	dust.speed_min = 6.0
	dust.speed_max = 13.0
	dust.direction = Vector3.UP
	dust.spread = 16.0
	dust.gravity = Vector3(0.0, -16.0, 0.0)
	dust.size = 0.22
	ParticleBurst.spawn(self, center + Vector3.UP * 0.2, dust)


## 塵土的圖：中間濃、邊緣散掉的一團（程式做的，不用圖檔）。
func _puff() -> GradientTexture2D:
	if _puff_texture != null:
		return _puff_texture
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gradient.add_point(0.55, Color(1.0, 1.0, 1.0, 0.75))
	_puff_texture = GradientTexture2D.new()
	_puff_texture.gradient = gradient
	_puff_texture.fill = GradientTexture2D.FILL_RADIAL
	_puff_texture.fill_from = Vector2(0.5, 0.5)
	_puff_texture.fill_to = Vector2(1.0, 0.5)
	_puff_texture.width = 64
	_puff_texture.height = 64
	return _puff_texture


## 每隻角色一道劍的殘影，第一次看到就建。
func _ensure_sword_trails() -> void:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if _sword_trails.has(character):
			continue
		var trail := SwordTrail.new()
		trail.setup(character)
		add_child(trail)
		_sword_trails[character] = trail


## 蓄力圈：本機玩家腳下一圈細線（蓄滿的大小），裡面的琥珀色從中心填到蓄了幾成；蓄滿整圈變亮、一閃一閃。
func _update_charge_ring() -> void:
	var player: SlimeCharacter = null
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		if (node as SlimeCharacter).is_local_player:
			player = node
	var charge := player.slash.charge_ratio() if player != null and SlashStyle.charging() else 0.0
	if charge <= 0.0:
		_last_charge = 0.0
		if _charge_ring != null:
			_charge_ring.visible = false
			_charge_rim.visible = false
		return
	if _charge_ring == null:
		_charge_rim = _make_charge_ring("ChargeRim", 2)
		_charge_ring = _make_charge_ring("ChargeFill", 3)
	var full := charge >= SlashStyle.CHARGE_FULL_FROM
	var at := Vector3(player.global_position.x, CHARGE_RING_HEIGHT, player.global_position.z)
	_charge_rim.visible = true
	_charge_rim.global_position = at
	_charge_rim.set_radius(CHARGE_RING_RADIUS)
	_charge_rim.set_ring_width(0.07)
	_charge_rim.set_colors(Color(FlatPalette.CREAM, 0.9), Color(FlatPalette.CREAM, 0.0))
	_charge_rim.set_fill_ratio(0.0)
	_charge_ring.visible = true
	_charge_ring.global_position = at
	_charge_ring.set_radius(CHARGE_RING_RADIUS)
	_charge_ring.set_ring_width(0.0)
	var pulse := 0.75 + 0.25 * sin(_clock * 22.0) if full else 1.0
	_charge_ring.set_colors(Color(FlatPalette.AMBER, 0.0), Color(FlatPalette.GOLD if full else FlatPalette.AMBER, (0.75 if full else 0.5) * pulse))
	_charge_ring.set_fill_ratio(charge)
	if full and _last_charge < SlashStyle.CHARGE_FULL_FROM:
		_spawn_wave(player.global_position, CHARGE_RING_RADIUS, 0.6, 0.7)
	_last_charge = charge


func _make_charge_ring(ring_name: String, priority: int) -> GroundRing:
	var ring := GroundRing.new()
	ring.name = ring_name
	ring.top_level = true
	ring.material.render_priority = priority
	add_child(ring)
	return ring
