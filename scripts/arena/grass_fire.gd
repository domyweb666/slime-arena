class_name GrassFire
extends Node3D
## 場地事件「草叢起火」的一叢火（StageEvents 擺在 GrassPatch 底下、給時間，自己照時間走完再消失）：
## 冒煙警告（灰煙往上冒、草叢範圍的地上琥珀色一閃一閃）→ 燒（一團團火球：奶油白→琥珀→紅往上竄，地上紅琥珀色）
## → 燒光（草整叢不見、地上留焦痕）→ 長回來（草從扁的長回原樣）→ 自己消失。
## 平塗畫風（手繪特效風）：煙與火改播手繪序列圖（fire-smoke 一團一團往上冒、fire-flame 火舌循環），
## 地上的警告色是硬邊色塊一亮一滅（不漸變），焦痕不透明、最後靠破洞一階一階變大消失（不淡出）。卡通畫風照舊用粒子。
## 草叢的範圍只靠 GrassPatch.contains() 取樣（在草叢四周每隔 SPOT_SPACING 公尺試一點），不管草叢是圓的還是一格一格的。
## 燒的時候、燒光的時候告訴草叢藏不了人（GrassPatch.set_fire_blocks_hiding）；誰在裡面扣血由 StageEvents 算。

enum Phase { SMOKE, BURN, BURNT }

## 在草叢四周取樣的間距、最遠找多遠（公尺）。每個在草叢裡的取樣點冒一團煙、燒一團火。
const SPOT_SPACING := 0.9
const SEARCH_REACH := 4.5
## 地上那層警告色與焦痕的遮罩圖多細（像素）。
const MASK_RESOLUTION := 64
## 警告色離地多高（蓋在草皮 0.015 之上）、焦痕多高。
const GLOW_HEIGHT := 0.03
const SCORCH_HEIGHT := 0.028
## 煙與火從多高冒出來（草叢中段）。
const EMIT_HEIGHT := 0.4
## 冒煙時警告色一閃一閃：每秒幾下、最淡與最濃的不透明度。燒的時候固定多濃。
const SMOKE_FLASH_RATE := 3.0
const SMOKE_GLOW_ALPHA_MIN := 0.15
const SMOKE_GLOW_ALPHA_MAX := 0.5
const BURN_GLOW_ALPHA := 0.6
## 焦痕多深、最後幾秒淡掉。
const SCORCH_ALPHA := 0.7
const SCORCH_FADE_TIME := 1.5
## 煙與火的顆粒（每個取樣點各一組）。
const SMOKE_AMOUNT := 5
const SMOKE_LIFETIME := 1.4
const SMOKE_SIZE := 0.26
const FLAME_AMOUNT := 12
const FLAME_LIFETIME := 0.6
const FLAME_SIZE := 0.2
## 燒的時候煙少一點（火才是主角）。
const BURN_SMOKE_AMOUNT := 2
## 長回來時草從扁的長回原樣花多久、從幾成高開始。
const REGROW_TIME := 0.4
const REGROW_FROM_SCALE := 0.12
## 以下只給平塗（手繪特效風）用。
## 火舌、黑煙的手繪序列圖與一格畫布的寬（公尺）；火舌腳離地多高。
const FLAT_FLAME := "fire-flame"
const FLAT_SMOKE := "fire-smoke"
const FLAT_FLAME_WIDTH := 1.15
const FLAT_SMOKE_WIDTH := 1.0
const FLAT_FLAME_HEIGHT := 0.15
## 每個取樣點隔幾秒冒一團黑煙：冒煙警告時、燒的時候（火才是主角，少一點）。
const FLAT_SMOKE_INTERVAL := 0.8
const FLAT_BURN_SMOKE_INTERVAL := 1.7
## 警告色一亮一滅時多濃（亮的那半拍）。
const FLAT_GLOW_ALPHA := 0.55
## 焦痕遮罩的雜訊一塊幾個像素；焦痕消失分幾階；雜訊值最低多少（比這個低的門檻整片都在）。
const FLAT_SCORCH_NOISE_CELL := 5
const FLAT_SCORCH_STEPS := 5.0
const FLAT_SCORCH_NOISE_MIN := 0.3

var phase := Phase.SMOKE
var patch: GrassPatch

var _smoke_time := 2.0
var _burn_time := 6.0
var _regrow_time := 15.0
var _time := 0.0
var _glow_material: StandardMaterial3D
var _scorch_material: StandardMaterial3D
var _glow: MeshInstance3D
var _scorch: MeshInstance3D
var _smokes: Array[CPUParticles3D] = []
var _flames: Array[CPUParticles3D] = []
## 在草叢裡的取樣點（相對這個節點，也就是相對草叢）。
var _spots: Array[Vector3] = []
## 燒光時藏起來的草叢外觀（草叢底下除了這叢火以外的直屬節點）。
var _hidden_grass: Array[Node3D] = []
## 平塗：每個取樣點的火舌，與離下一團黑煙還有幾秒。
var _flat := false
var _flat_flames: Array[SpriteVfx] = []
var _flat_smoke_left: PackedFloat32Array = PackedFloat32Array()


## 加進場景前呼叫：哪一叢、冒煙幾秒、燒幾秒、燒光多久長回來。這個節點要加在那叢草底下。
func setup(target: GrassPatch, smoke_time: float, burn_time: float, regrow_time: float) -> void:
	assert(target != null, "GrassFire 要給一叢草")
	assert(smoke_time >= 0.0 and burn_time > 0.0 and regrow_time >= 0.0, "草叢起火的時間不合法")
	patch = target
	_smoke_time = smoke_time
	_burn_time = burn_time
	_regrow_time = regrow_time


func _ready() -> void:
	assert(patch != null and get_parent() == patch, "GrassFire 要先 setup()，而且要加在那叢草底下")
	_find_spots()
	assert(not _spots.is_empty(), "草叢起火：在草叢四周找不到任何一點在草叢裡（%s）" % patch.global_position)
	_build()
	_apply_phase()


func _process(delta: float) -> void:
	_time += delta
	if _flat and phase != Phase.BURNT:
		_puff_flat_smoke(delta)
	match phase:
		Phase.SMOKE:
			if _flat:
				# 手繪特效風：硬的一亮一滅，不漸變。
				_glow.visible = fmod(_time * SMOKE_FLASH_RATE, 1.0) < 0.5
			else:
				_glow_material.albedo_color.a = lerpf(
					SMOKE_GLOW_ALPHA_MIN, SMOKE_GLOW_ALPHA_MAX, 0.5 + 0.5 * sin(_time * SMOKE_FLASH_RATE * TAU)
				)
			if _time >= _smoke_time:
				phase = Phase.BURN
				_apply_phase()
		Phase.BURN:
			if _time >= _smoke_time + _burn_time:
				phase = Phase.BURNT
				_apply_phase()
		Phase.BURNT:
			# 草叢自己的壓平／長回來會把草打開，燒光的期間每幀再藏一次。
			for node in _hidden_grass:
				node.visible = false
			var left := _smoke_time + _burn_time + _regrow_time - _time
			if _flat:
				# 手繪特效風：不淡出，剪裁門檻一階一階往上調，焦痕的破洞跟著變大。
				var gone := 1.0 - clampf(left / SCORCH_FADE_TIME, 0.0, 1.0)
				var stepped := floorf(gone * FLAT_SCORCH_STEPS) / FLAT_SCORCH_STEPS
				_scorch_material.alpha_scissor_threshold = lerpf(FLAT_SCORCH_NOISE_MIN * 0.5, 1.0, stepped)
			else:
				_scorch_material.albedo_color.a = SCORCH_ALPHA * clampf(left / SCORCH_FADE_TIME, 0.0, 1.0)
			if left <= 0.0:
				_regrow_grass()
				queue_free()


## 正在燒（扣血、藏不了人）。
func is_burning() -> bool:
	return phase == Phase.BURN


## 燒光了（草不見、藏不了人）。
func is_burnt() -> bool:
	return phase == Phase.BURNT


## 算不算危險區：冒煙、燒的時候算（AI 要離開），燒光就不算了。
func is_hazard() -> bool:
	return phase != Phase.BURNT and not is_queued_for_deletion()


## 這個點（只看 XZ）離這叢草多遠；在草叢裡是 0（取樣算的，誤差在半個取樣間距內）。
func distance_to_point(point: Vector3) -> float:
	if patch.contains(point):
		return 0.0
	var nearest := INF
	for spot in _spots:
		var world := patch.global_position + spot
		nearest = minf(nearest, Vector2(point.x - world.x, point.z - world.z).length())
	return maxf(nearest - SPOT_SPACING * 0.5, 0.0)


## 馬上收掉、草長回原樣（測試清場用）。
func remove_now() -> void:
	if phase == Phase.BURNT:
		_regrow_grass()
	patch.set_fire_blocks_hiding(false)
	queue_free()


func _apply_phase() -> void:
	match phase:
		Phase.SMOKE:
			_glow_material.albedo_color = Color(FlatPalette.AMBER, FLAT_GLOW_ALPHA if _flat else SMOKE_GLOW_ALPHA_MIN)
			_set_emitting(_smokes, true)
		Phase.BURN:
			patch.set_fire_blocks_hiding(true)
			_glow_material.albedo_color = Color(FlatPalette.AMBER.lerp(FlatPalette.CRIMSON, 0.45), BURN_GLOW_ALPHA)
			for smoke in _smokes:
				smoke.amount = BURN_SMOKE_AMOUNT
			_set_emitting(_flames, true)
			_glow.visible = true
			for flame in _flat_flames:
				flame.visible = true
		Phase.BURNT:
			_set_emitting(_flames, false)
			_set_emitting(_smokes, false)
			for flame in _flat_flames:
				flame.visible = false
			_glow.visible = false
			_scorch.visible = true
			_hide_grass()
			_puff_out()


func _set_emitting(list: Array[CPUParticles3D], on: bool) -> void:
	for particles in list:
		particles.emitting = on


## 草叢的外觀全部藏起來（除了這叢火自己）。
func _hide_grass() -> void:
	_hidden_grass.clear()
	for child in patch.get_children():
		var node := child as Node3D
		if node == null or node == self:
			continue
		node.visible = false
		_hidden_grass.append(node)


## 草長回來：又藏得了人，藏起來的外觀打開、從扁的彈回原樣。
func _regrow_grass() -> void:
	patch.set_fire_blocks_hiding(false)
	for node in _hidden_grass:
		if not is_instance_valid(node):
			continue
		node.visible = true
		node.scale = Vector3(1.0, REGROW_FROM_SCALE, 1.0)
		var tween := node.create_tween()
		tween.tween_property(node, ^"scale", Vector3.ONE, REGROW_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hidden_grass.clear()


## 在草叢四周每隔 SPOT_SPACING 試一點，留下在草叢裡的。
func _find_spots() -> void:
	var steps := ceili(SEARCH_REACH / SPOT_SPACING)
	for i in range(-steps, steps + 1):
		for j in range(-steps, steps + 1):
			var offset := Vector3(i * SPOT_SPACING, 0.0, j * SPOT_SPACING)
			if patch.contains(patch.global_position + offset):
				_spots.append(offset)


## 平塗：每個取樣點時間到就冒一團手繪黑煙（播完自己消失）。
func _puff_flat_smoke(delta: float) -> void:
	var interval := FLAT_SMOKE_INTERVAL if phase == Phase.SMOKE else FLAT_BURN_SMOKE_INTERVAL
	for i in _spots.size():
		_flat_smoke_left[i] -= delta
		if _flat_smoke_left[i] > 0.0:
			continue
		_flat_smoke_left[i] += interval * randf_range(0.8, 1.2)
		var jitter := Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
		SpriteVfx.spawn(self, FLAT_SMOKE, _spots[i] + jitter + Vector3.UP * EMIT_HEIGHT, FLAT_SMOKE_WIDTH)


func _build() -> void:
	_flat = Art.is_flat()
	# 地上的警告色與焦痕：一張蓋住取樣範圍的平面，透明度照草叢範圍畫的遮罩圖。
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for spot in _spots:
		low = Vector2(minf(low.x, spot.x), minf(low.y, spot.z))
		high = Vector2(maxf(high.x, spot.x), maxf(high.y, spot.z))
	low -= Vector2.ONE * SPOT_SPACING
	high += Vector2.ONE * SPOT_SPACING
	var mask := _make_mask(low, high)
	var plane := PlaneMesh.new()
	plane.size = high - low
	var middle := Vector3((low.x + high.x) * 0.5, 0.0, (low.y + high.y) * 0.5)
	_glow_material = _mask_material(mask, Color(FlatPalette.AMBER, SMOKE_GLOW_ALPHA_MIN))
	_scorch_material = _mask_material(mask, Color(FlatPalette.INK, SCORCH_ALPHA))
	if _flat:
		# 焦痕：不透明的硬邊色塊，遮罩帶雜訊，之後靠剪裁門檻讓破洞變大。警告色的邊也要硬。
		_scorch_material = _mask_material(_make_mask(low, high, true), FlatPalette.INK)
		_scorch_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_scorch_material.alpha_scissor_threshold = FLAT_SCORCH_NOISE_MIN * 0.5
		_glow_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_glow = _plane_node("FireGlow", plane, _glow_material, middle + Vector3.UP * GLOW_HEIGHT)
	_scorch = _plane_node("Scorch", plane, _scorch_material, middle + Vector3.UP * SCORCH_HEIGHT)
	_scorch.visible = false

	if _flat:
		for i in _spots.size():
			# 煙錯開冒，不要整叢同一拍。
			_flat_smoke_left.append(randf() * FLAT_SMOKE_INTERVAL)
			var flame := SpriteVfx.make(FLAT_FLAME, FLAT_FLAME_WIDTH * randf_range(0.85, 1.15))
			if flame == null:
				# 圖讀不到（SpriteVfx 已經大聲報錯）：這一點不畫火。
				continue
			flame.loops = true
			flame.start_at(randi())
			flame.position = _spots[i] + Vector3.UP * FLAT_FLAME_HEIGHT
			flame.visible = false
			add_child(flame)
			_flat_flames.append(flame)
		return
	for spot in _spots:
		var smoke := _particles(SMOKE_AMOUNT, SMOKE_LIFETIME, SMOKE_SIZE, _smoke_ramp(), 0.5, 1.1, 1.2)
		smoke.name = "Smoke"
		smoke.position = spot + Vector3.UP * EMIT_HEIGHT
		add_child(smoke)
		_smokes.append(smoke)
		var flame := _particles(FLAME_AMOUNT, FLAME_LIFETIME, FLAME_SIZE, _flame_ramp(), 1.4, 2.6, 3.0)
		flame.name = "Flame"
		flame.position = spot + Vector3.UP * EMIT_HEIGHT
		add_child(flame)
		_flames.append(flame)


## 草叢範圍的遮罩：在草叢裡是白、外面透明（線性濾鏡讓邊緣柔一點）。low／high 是相對草叢的 XZ 範圍。
## noisy（平塗的焦痕用）：草叢裡的不透明度改成一塊一塊 FLAT_SCORCH_NOISE_MIN～1 的亂數，
## 配剪裁門檻往上調，焦痕就會從亂數低的地方開始破洞。
func _make_mask(low: Vector2, high: Vector2, noisy := false) -> ImageTexture:
	var image := Image.create(MASK_RESOLUTION, MASK_RESOLUTION, false, Image.FORMAT_RGBA8)
	for x in MASK_RESOLUTION:
		for y in MASK_RESOLUTION:
			var u := (x + 0.5) / MASK_RESOLUTION
			var v := (y + 0.5) / MASK_RESOLUTION
			var point := patch.global_position + Vector3(lerpf(low.x, high.x, u), 0.0, lerpf(low.y, high.y, v))
			var inside_alpha := 1.0
			if noisy:
				@warning_ignore("integer_division")
				var cell := Vector2i(x / FLAT_SCORCH_NOISE_CELL, y / FLAT_SCORCH_NOISE_CELL)
				inside_alpha = lerpf(FLAT_SCORCH_NOISE_MIN, 1.0, float(hash(cell) % 1000) / 1000.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, inside_alpha if patch.contains(point) else 0.0))
	return ImageTexture.create_from_image(image)


func _mask_material(mask: Texture2D, color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = mask
	material.albedo_color = color
	ShaderKeeper.keep("unlit_alpha_two_sided", material)
	return material


func _plane_node(node_name: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	add_child(node)
	return node


## 一團煙或火：圓球顆粒從取樣點附近往上冒，顏色照 ramp 變。
func _particles(
	amount: int, lifetime: float, radius: float, ramp: Gradient, speed_min: float, speed_max: float, rise: float
) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	# 色票是 sRGB 的顏色，不加這個會被當成線性色、整個變淡變粉。
	material.vertex_color_is_srgb = true
	ShaderKeeper.keep("fire_ball", material)
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = material
	var particles := CPUParticles3D.new()
	particles.mesh = ball
	particles.amount = amount
	particles.lifetime = lifetime
	particles.emitting = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(SPOT_SPACING * 0.4, 0.05, SPOT_SPACING * 0.4)
	particles.direction = Vector3.UP
	particles.spread = 12.0
	particles.gravity = Vector3(0.0, rise, 0.0)
	particles.initial_velocity_min = speed_min
	particles.initial_velocity_max = speed_max
	particles.damping_min = 1.0
	particles.damping_max = 2.0
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.3
	particles.color_ramp = ramp
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


## 火：奶油白芯 → 琥珀 → 紅 → 描邊色淡掉。
func _flame_ramp() -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	ramp.colors = PackedColorArray([
		FlatPalette.CREAM, FlatPalette.AMBER, FlatPalette.CRIMSON, Color(FlatPalette.INK, 0.0),
	])
	return ramp


## 煙：灰紫半透明，越往上越淡。
func _smoke_ramp() -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([
		Color(FlatPalette.INK.lightened(0.35), 0.7), Color(FlatPalette.INK.lightened(0.5), 0.0),
	])
	return ramp


## 燒光那一下：每個取樣點噴一點深色灰燼。
func _puff_out() -> void:
	var ash := ParticleBurst.Spec.new()
	ash.color = FlatPalette.INK
	ash.amount = 3
	ash.lifetime = 0.6
	ash.speed_min = 1.5
	ash.speed_max = 3.5
	ash.direction = Vector3.UP
	ash.spread = 50.0
	ash.size = 0.16
	for spot in _spots:
		ParticleBurst.spawn(self, spot + Vector3.UP * 0.3, ash)
