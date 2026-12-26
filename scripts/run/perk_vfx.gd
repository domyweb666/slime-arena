extends MeshInstance3D
## 牌的特效，一張牌一個樣子（Perks 呼叫）：
## 撞牆更痛＝牆上一塊放射狀的裂痕、石塊往場內噴｜撞牆會暈＝頭上轉星星（perk_stars.gd）｜撞牆爆炸＝火球加一圈炸到哪裡
## 連彈三次＝牆上一個箭靶，彈第幾次就幾環｜撞人更痛＝一顆尖刺爆開｜撞了還飛＝地上三個往前的箭頭
## 撞倒一串＝地上一條線把撞到的地方串起來｜全場震飛＝三圈往外推到牆邊、大裂痕
## 形狀都是程式畫的平面色塊加深色描邊，不發光。全部畫在對手的紅色警示（LandingMarker，2 起跳）下面。
## 沒有 class_name：Perks 用 preload 拿。

const PerkStars := preload("res://scripts/run/perk_stars.gd")
## 半透明的東西照這個先後畫，後畫的蓋上面；紅色警示是 2。
const PRIORITY := 0
## 貼地的色塊離地多高（紅色警示是 0.07）。
const GROUND_HEIGHT := 0.05
## 跟地上的圈同一組色調（shaders/ground_paint.gdshaderinc 的 paint_tone）。
const TONE := Color(0.86, 0.82, 0.74)
const INK_WIDTH := 0.07
const ROCK_COLOR := Color("8a7a63")
const ROCK_LIGHT := Color("c7b08b")

## 播幾秒、從幾倍大長到幾倍大、播到幾成開始淡。
var _life := 0.4
var _from := 0.5
var _to := 1.0
var _fade_from := 0.6
var _age := 0.0
var _material: StandardMaterial3D


# ---------- 每張牌 ----------

static func wall_hurt(parent: Node3D, at: Vector3, normal: Vector3) -> void:
	var crack := _make([[_spikes(7, 1.25, 0.34), FlatPalette.INK], [_spikes(7, 0.62, 0.2), ROCK_COLOR]], 0.6, 0.4, 1.0)
	crack.position = at + normal * 0.1 + Vector3.UP * 1.0
	parent.add_child(crack)
	crack._face_camera(0.0)
	GroundCrack.spawn(parent, at + normal * 0.5, 1.5, 1.0, 0.4)
	_rocks(parent, at + Vector3.UP * 0.9, normal, 9)


static func daze(victim: SlimeCharacter) -> void:
	var stars := PerkStars.new()
	stars.victim = victim
	victim.get_parent().add_child(stars)


static func wall_blast(parent: Node3D, center: Vector3, radius: float) -> void:
	SpriteVfx.spawn(parent, "bomb-blast", center + Vector3.UP * 0.7, radius * 2.0)
	_ring(parent, center, radius, 0.4, FlatPalette.AMBER, 0.5)
	_rocks(parent, center + Vector3.UP * 0.5, Vector3.UP, 7)


## count 是這次擊飛第幾次撞牆。靶子面向鏡頭：貼著左右兩邊的牆會只剩一條線。
static func wall_triple(parent: Node3D, at: Vector3, normal: Vector3, count: int) -> void:
	var shapes: Array = []
	for i in range(count, 0, -1):
		shapes.append([_circle(0.3 + 0.32 * i), FlatPalette.INK])
		shapes.append([_circle(0.23 + 0.32 * i), FlatPalette.GOLD if i % 2 == 1 else FlatPalette.CREAM])
	shapes.append([_circle(0.16), FlatPalette.INK])
	var mark := _make(shapes, 0.7, 0.3, 1.0)
	mark.position = at + normal * 0.12 + Vector3.UP * 1.1
	parent.add_child(mark)
	mark._face_camera(0.0)


static func crash_hurt(parent: Node3D, at: Vector3) -> void:
	var burst := _make([
		[_spikes(9, 1.12, 0.62), FlatPalette.INK], [_spikes(9, 1.0, 0.52), FlatPalette.AMBER], [_spikes(9, 0.58, 0.3), FlatPalette.CREAM],
	], 0.32, 0.4, 0.85)
	burst.position = at
	parent.add_child(burst)
	burst._face_camera(1.2)


static func crash_far(parent: Node3D, at: Vector3, direction: Vector3) -> void:
	if direction.length() < 0.01:
		return
	var shapes: Array = []
	for i in 3:
		var arrow := PackedVector2Array()
		for point: Vector2 in [Vector2(-0.6, -0.45), Vector2(0.0, 0.1), Vector2(0.6, -0.45), Vector2(0.6, 0.0), Vector2(0.0, 0.55), Vector2(-0.6, 0.0)]:
			arrow.append(point + Vector2(0.0, 0.9 + i * 0.85))
		shapes.append([_grown(arrow), FlatPalette.INK])
		shapes.append([arrow, FlatPalette.CREAM])
	var arrows := _make(shapes, 0.5, 0.7, 1.0)
	arrows._lie_down(at, direction)
	parent.add_child(arrows)


## 從上一次撞到人的地方連到這一次。
static func crash_chain(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var way := to - from
	way.y = 0.0
	var length := way.length()
	var shapes: Array = []
	if length > 0.05:
		shapes.append([_bar(length, 0.17), FlatPalette.INK])
		shapes.append([_bar(length, 0.1), FlatPalette.GOLD])
	for y: float in [0.0, length]:
		shapes.append([_circle(0.5, Vector2(0.0, y)), FlatPalette.INK])
		shapes.append([_circle(0.42, Vector2(0.0, y)), FlatPalette.GOLD])
		shapes.append([_circle(0.24, Vector2(0.0, y)), FlatPalette.INK])
	var chain := _make(shapes, 0.9, 1.0, 1.0)
	chain._lie_down(from, way if length > 0.05 else Vector3.BACK)
	parent.add_child(chain)


static func crash_quake(parent: Node3D, center: Vector3) -> void:
	GroundCrack.spawn(parent, center, 3.6, 1.6, 0.6)
	for i in 3:
		_ring(parent, center, ArenaBounds.radius * (1.0 - 0.27 * i), 0.55, FlatPalette.CREAM if i % 2 == 0 else FlatPalette.GOLD, 0.7)
	_rocks(parent, center + Vector3.UP * 0.2, Vector3.UP, 12)
	var gm := parent as GameManager
	if gm != null and gm.camera_rig != null:
		gm.camera_rig.add_shake(Cfg.data.shake_kill)
		gm.camera_rig.kick(SlashStyle.KICK_KILL)
	Sfx.play(&"heavy_hit", 0.0, 0.6)


# ---------- 共用 ----------

func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	_show(_age / _life)


func _show(ratio: float) -> void:
	scale = Vector3.ONE * lerpf(_from, _to, 1.0 - pow(1.0 - ratio, 4.0))
	_material.albedo_color.a = 1.0 - clampf((ratio - _fade_from) / (1.0 - _fade_from), 0.0, 1.0)


## 用一張一張疊起來的平面色塊（[多邊形, 顏色]，後面的蓋前面的）做一個，朝 +Z。
static func _make(shapes: Array, life: float, from: float, to: float) -> Node3D:
	var made: MeshInstance3D = (load("res://scripts/run/perk_vfx.gd") as GDScript).new()
	made.mesh = flat_mesh(shapes)
	made._material = flat_material()
	made.material_override = made._material
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made._life = life
	made._from = from
	made._to = to
	made.scale = Vector3.ONE * from
	return made


static func flat_mesh(shapes: Array) -> ArrayMesh:
	var tool_ := SurfaceTool.new()
	tool_.begin(Mesh.PRIMITIVE_TRIANGLES)
	for shape: Array in shapes:
		var points: PackedVector2Array = shape[0]
		tool_.set_color((shape[1] as Color) * TONE)
		for index in Geometry2D.triangulate_polygon(points):
			tool_.add_vertex(Vector3(points[index].x, points[index].y, 0.0))
	return tool_.commit()


static func flat_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	material.render_priority = PRIORITY
	ShaderKeeper.keep("perk/flat", material)
	return material


## 平貼在地上，圖的上方（+Y）朝 direction。
func _lie_down(at: Vector3, direction: Vector3) -> void:
	var ahead := Vector3(direction.x, 0.0, direction.z).normalized()
	basis = Basis(Vector3.UP.cross(ahead) * -1.0, ahead, Vector3.UP).scaled(Vector3.ONE * _from)
	position = Vector3(at.x, GROUND_HEIGHT, at.z)


## 面向鏡頭，往鏡頭挪 nearer 公尺（才不會插在人身體裡）。
func _face_camera(nearer: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	global_position += (camera.global_position - global_position).normalized() * nearer
	global_basis = camera.global_basis.scaled(Vector3.ONE * _from)


## 往外推、剛好停在 radius 的一圈，畫法跟地上的警示圈一樣（刷在地上、不發光）。ImpactRing 的手繪圖會發亮，所以不用。
static func _ring(parent: Node3D, center: Vector3, radius: float, width: float, color: Color, life: float) -> void:
	var ring := GroundRing.new()
	ring.material.render_priority = PRIORITY
	ring.set_colors(color, Color(color, 0.0))
	ring.set_fill_ratio(0.0)
	ring.position = Vector3(center.x, GROUND_HEIGHT, center.z)
	var grow := func(ratio: float) -> void:
		var reach := maxf(radius * (1.0 - pow(1.0 - ratio, 2.6)), 0.1)
		ring.set_radius(reach)
		ring.set_ring_width(minf(width * (1.0 - 0.6 * ratio) / reach, 1.0))
		ring.set_opacity(1.0 - clampf((ratio - 0.6) / 0.4, 0.0, 1.0))
	parent.add_child(ring)
	grow.call(0.0)
	var tween := ring.create_tween()
	tween.tween_method(grow, 0.0, 1.0, life)
	tween.tween_callback(ring.queue_free)


## 噴幾塊有描邊的石頭。
static func _rocks(parent: Node3D, at: Vector3, direction: Vector3, amount: int) -> void:
	var material := flat_material()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	ShaderKeeper.keep("perk/rock", material)
	var chunk := PackedVector2Array([Vector2(-0.17, -0.1), Vector2(0.06, -0.16), Vector2(0.19, -0.02), Vector2(0.09, 0.14), Vector2(-0.12, 0.12)])
	var light := PackedVector2Array([Vector2(-0.12, 0.12), Vector2(-0.14, 0.02), Vector2(0.03, -0.02), Vector2(0.09, 0.14)])
	var rocks := CPUParticles3D.new()
	rocks.mesh = flat_mesh([[_grown(chunk, 0.05), FlatPalette.INK], [chunk, ROCK_COLOR], [light, ROCK_LIGHT]])
	rocks.material_override = material
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.amount = amount
	rocks.lifetime = 0.6
	rocks.one_shot = true
	rocks.explosiveness = 1.0
	rocks.direction = (direction + Vector3.UP * 0.6).normalized()
	rocks.spread = 45.0
	rocks.gravity = Vector3(0.0, -18.0, 0.0)
	rocks.initial_velocity_min = 3.5
	rocks.initial_velocity_max = 7.5
	rocks.scale_amount_min = 0.7
	rocks.scale_amount_max = 1.4
	rocks.angle_max = 360.0
	rocks.angular_velocity_min = -400.0
	rocks.angular_velocity_max = 400.0
	rocks.position = at
	parent.add_child(rocks)
	rocks.emitting = true
	rocks.finished.connect(rocks.queue_free)


# ---------- 形狀 ----------

static func _circle(radius: float, center := Vector2.ZERO) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 28:
		points.append(center + Vector2.from_angle(TAU * i / 28.0) * radius)
	return points


static func _bar(length: float, half_width: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half_width, 0.0), Vector2(half_width, 0.0), Vector2(half_width, length), Vector2(-half_width, length)])


## 尖刺一長一短，看起來像手畫的。
static func _spikes(count: int, outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in count * 2:
		var reach := inner if i % 2 == 1 else outer * (1.0 if i % 4 == 0 else 0.8)
		points.append(Vector2.from_angle(PI * i / count + PI * 0.5) * reach)
	return points


static func star(outer: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 10:
		points.append(Vector2.from_angle(PI * i / 5.0 + PI * 0.5) * (outer if i % 2 == 0 else outer * 0.48))
	return points


## 往外長一圈當描邊。
static func _grown(points: PackedVector2Array, width := INK_WIDTH) -> PackedVector2Array:
	return Geometry2D.offset_polygon(points, width, Geometry2D.JOIN_MITER)[0]
