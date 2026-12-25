class_name GroundCrack
extends MeshInstance3D
## 跳斬樣張「裂地」：落點地上的一圈裂痕。最長的幾條剛好裂到攻擊半徑，留一下再淡掉。
## 裂痕圖是程式畫的（三張，開場畫一次），不用外面的圖檔。平貼地面、不打光。

const TEXTURE_SIZE := 256
const VARIANTS := 3
## 比地板高一點點；落點圈（0.06～0.08）蓋在它上面。
const HEIGHT := 0.045
## 裂縫的深色與旁邊一條亮邊（看起來有凹下去）。
const DARK := Color(0.2, 0.13, 0.08, 0.9)
const LIGHT := Color(1.0, 0.9, 0.68, 0.4)

static var _textures: Array[ImageTexture] = []

var _material: StandardMaterial3D
var _age := 0.0
var _life := 1.0
var _fade := 0.5
var _strength := 1.0


## 先把三張裂痕圖畫好（切到「裂地」的那一刻做，不要等第一下砸地才卡）。
static func warm_up() -> void:
	if not _textures.is_empty():
		return
	var random := RandomNumberGenerator.new()
	for variant in VARIANTS:
		random.seed = 9151 + variant * 77
		_textures.append(ImageTexture.create_from_image(_draw(random)))


## 在 at 放一塊半徑 radius 公尺的裂痕，留 life 秒（最後 fade 秒淡掉）。strength 是多濃（人多時調淡）。
static func spawn(parent: Node, at: Vector3, radius: float, life: float, fade: float, strength := 1.0) -> GroundCrack:
	warm_up()
	var crack := GroundCrack.new()
	crack.name = "GroundCrack"
	crack._life = life
	crack._fade = minf(fade, life)
	crack._strength = strength
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	crack.mesh = plane
	crack._material = StandardMaterial3D.new()
	crack._material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack._material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crack._material.albedo_texture = _textures[randi() % VARIANTS]
	crack._material.albedo_color = Color(1.0, 1.0, 1.0, strength)
	crack._material.disable_receive_shadows = true
	crack.material_override = crack._material
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crack.position = Vector3(at.x, HEIGHT, at.z)
	crack.rotation.y = randf() * TAU
	crack.scale = Vector3(radius, 1.0, radius)
	parent.add_child(crack)
	return crack


func _process(delta: float) -> void:
	_age += delta
	if _age >= _life:
		queue_free()
		return
	var left := _life - _age
	_material.albedo_color.a = _strength * clampf(left / maxf(_fade, 0.001), 0.0, 1.0)


## 畫一張裂痕：從中心往外幾條主裂縫（越外面越細，幾條裂到邊），半路分岔，中心一小塊壓暗。
static func _draw(random: RandomNumberGenerator) -> Image:
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var half := TEXTURE_SIZE * 0.5
	var center := Vector2(half, half)
	var reach := half - 3.0
	# 中心砸下去的那一塊。
	for y in range(int(half - 40.0), int(half + 40.0)):
		for x in range(int(half - 40.0), int(half + 40.0)):
			var d := Vector2(x, y).distance_to(center) / 38.0
			if d < 1.0:
				image.set_pixel(x, y, Color(DARK.r, DARK.g, DARK.b, 0.42 * (1.0 - d * d)))
	var count := random.randi_range(8, 10)
	var paths: Array = []
	for i in count:
		var angle := TAU * (i + random.randf_range(-0.28, 0.28)) / count
		# 每三條有兩條裂到邊，其他的短一點。
		var length := reach * (1.0 if i % 3 != 2 else random.randf_range(0.55, 0.8))
		paths.append(_crack_path(random, center, angle, length, 11.0))
		if random.randf() < 0.75:
			var from: Vector2 = paths[-1][0][random.randi_range(2, 4)]
			var side := angle + random.randf_range(0.45, 0.85) * (1.0 if random.randf() < 0.5 else -1.0)
			var branch := minf(length * random.randf_range(0.3, 0.5), reach - from.distance_to(center))
			if branch > 6.0:
				paths.append(_crack_path(random, from, side, branch, 6.0))
	# 亮邊先畫（往右下偏一點），深色蓋上去。
	for path: Array in paths:
		_stroke(image, path[0], path[1], LIGHT, Vector2(1.6, 1.6))
	for path: Array in paths:
		_stroke(image, path[0], path[1], DARK, Vector2.ZERO)
	return image


## 一條歪歪扭扭的裂縫：回傳 [經過的點, 起點的粗細]。
static func _crack_path(random: RandomNumberGenerator, from: Vector2, angle: float, length: float, width: float) -> Array:
	var points: Array[Vector2] = [from]
	var steps := 6
	var at := from
	var heading := angle
	for i in steps:
		heading = angle + random.randf_range(-0.42, 0.42)
		at += Vector2.from_angle(heading) * (length / steps)
		points.append(at)
	# 最後一點拉回正確的長度（歪來歪去會短一點），裂到邊的才真的到邊。
	points[steps] = from + (points[steps] - from).normalized() * length
	return [points, width]


static func _stroke(image: Image, points: Array[Vector2], width: float, color: Color, shift: Vector2) -> void:
	var total := float(points.size() - 1)
	for i in points.size() - 1:
		var a := points[i] + shift
		var b := points[i + 1] + shift
		var length := a.distance_to(b)
		var samples := maxi(ceili(length / 0.6), 1)
		for s in samples + 1:
			var t := float(s) / samples
			var radius := maxf(width * (1.0 - 0.85 * (i + t) / total) * 0.5, 0.8)
			_dot(image, a.lerp(b, t), radius, color)


static func _dot(image: Image, at: Vector2, radius: float, color: Color) -> void:
	var reach := ceili(radius)
	for y in range(int(at.y) - reach, int(at.y) + reach + 1):
		for x in range(int(at.x) - reach, int(at.x) + reach + 1):
			if x < 0 or y < 0 or x >= TEXTURE_SIZE or y >= TEXTURE_SIZE:
				continue
			var cover := clampf(radius + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(at), 0.0, 1.0)
			if cover <= 0.0:
				continue
			var old := image.get_pixel(x, y)
			var alpha := maxf(old.a, color.a * cover)
			# 深色蓋過亮邊；亮邊不蓋深色。
			image.set_pixel(x, y, Color(color.r, color.g, color.b, alpha) if color.a * cover >= old.a or old.a <= 0.0 else old)
