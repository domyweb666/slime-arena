class_name ParticleBurst
extends RefCounted
## 一次性噴發的方塊碎片（灰塵、火花、史萊姆碎塊）。用 CPU 粒子，手機也跑得動。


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


static func spawn(parent: Node3D, origin: Vector3, spec: Spec) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = spec.color
	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE * spec.size
	chunk.material = material

	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))

	var particles := CPUParticles3D.new()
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
