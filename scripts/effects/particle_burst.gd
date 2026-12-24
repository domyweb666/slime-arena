class_name ParticleBurst
extends RefCounted
## 一次性噴發的碎片（灰塵、火花、史萊姆碎塊）。用 CPU 粒子，手機也跑得動。
## 卡通畫風是小方塊、慢慢縮小；平塗畫風（手繪特效風）是面向鏡頭的硬邊尖片、一階一階變小。


class Spec:
	extends RefCounted
	var color := Color.WHITE
	var amount := 12
	var lifetime := 0.45
	var speed_min := 3.0
	var speed_max := 6.0
	var direction := Vector3.UP
	## 噴發角度（度）。180 = 四面八方。
	var spread := 180.0
	## 0 = 球狀，1 = 壓成貼地的圓盤。
	var flatness := 0.0
	var gravity := Vector3(0.0, -14.0, 0.0)
	var size := 0.16


## 平塗（手繪特效風）的碎片圖：2×2 四種白色不規則尖片，乘上 spec.color（tools/art/draw_flat_vfx.py 的 build_chips 畫的）。
const FLAT_CHIPS_PATH := "res://assets/flat/vfx/chips/chips.png"
## 平塗的尖片一片多大：spec.size（原本方塊的邊長）× 這個倍數（尖片沒填滿整格，放大一點看起來才跟方塊差不多）。
const FLAT_CHIP_SCALE := 2.0
## 平塗的尖片不是慢慢縮小，是一階一階變小（硬的）：活到幾成時剩多大。
const FLAT_SHRINK_STEPS: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(0.5, 1.0), Vector2(0.51, 0.65), Vector2(0.78, 0.65), Vector2(0.79, 0.35), Vector2(1.0, 0.35)]


static func spawn(parent: Node3D, origin: Vector3, spec: Spec) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = LookFx.tint(spec.color)
	var chunk: Mesh
	var shrink := Curve.new()
	var flat_chips: Texture2D = null
	if Art.is_flat():
		# 新整體風格有自己的碎片（夜：光點、木：帶墨線的木屑、果凍：小果凍）。
		var own_path := Art.look_path("vfx/chips/chips.png")
		if not own_path.is_empty():
			flat_chips = load(own_path) as Texture2D
		elif ResourceLoader.exists(FLAT_CHIPS_PATH):
			flat_chips = load(FLAT_CHIPS_PATH) as Texture2D
		if flat_chips == null:
			push_error("ParticleBurst：平塗的碎片圖讀不到：%s，先用方塊頂著" % FLAT_CHIPS_PATH)
	if flat_chips != null:
		# 手繪特效風：面向鏡頭的硬邊尖片，四種形狀隨機挑、隨機轉一個角度，一階一階變小。
		material.albedo_texture = flat_chips
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.billboard_keep_scale = true
		material.particles_anim_h_frames = 2
		material.particles_anim_v_frames = 2
		material.particles_anim_loop = false
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * spec.size * FLAT_CHIP_SCALE
		quad.material = material
		chunk = quad
		for step in FLAT_SHRINK_STEPS:
			shrink.add_point(step, 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	else:
		var box := BoxMesh.new()
		box.size = Vector3.ONE * spec.size
		box.material = material
		chunk = box
		shrink.add_point(Vector2(0.0, 1.0))
		shrink.add_point(Vector2(1.0, 0.0))
	# 留著材質也就留著碎片圖，不會每噴一次就從檔案重讀。
	ShaderKeeper.keep("burst/%s" % (String(Art.skin().id) if flat_chips != null else "cartoon"), material)

	var particles := CPUParticles3D.new()
	if flat_chips != null:
		particles.angle_min = 0.0
		particles.angle_max = 360.0
		particles.anim_offset_min = 0.0
		particles.anim_offset_max = 1.0
	particles.mesh = chunk
	particles.amount = spec.amount
	particles.lifetime = spec.lifetime
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.direction = spec.direction
	particles.spread = spec.spread
	particles.flatness = spec.flatness
	particles.gravity = spec.gravity
	particles.initial_velocity_min = spec.speed_min
	particles.initial_velocity_max = spec.speed_max
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.4
	particles.scale_amount_curve = shrink
	particles.damping_min = 2.0
	particles.damping_max = 4.0
	particles.position = origin
	parent.add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
