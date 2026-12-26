class_name ArenaBounds
extends RefCounted
## 場地的邊界：現在這一場多大，以及所有「在不在場內、拉回場內、撞牆往哪彈、離牆多遠」的算法都在這裡。
## 場地是橢圓：橫的半徑 half.x、直的半徑 half.y（世界的 X、Z）。圓形就是兩個一樣，算法走最簡單的那一條。
## 中心固定在世界原點，只看 XZ。大小由 GameManager 開場照 MatchRules.arena_diameter 設（set_diameter）。
## 安全區（縮圈）是跟場地同一個比例的橢圓，用 oval_* 那幾個：給中心與「換算成圓的半徑」r（場地自己就是 r = radius），
## margin 一律是離邊緣真正幾公尺。

const DISC_SEGMENTS := 96
## 羅馬大競技場第二版的橫、直半徑（公尺），照 tools/art/style2/rome_shape.py。面積跟直徑 28 的圓一樣。
const ROME_HALF := Vector2(18.0, 10.9)
## 找橢圓上最近的一點，算幾輪（每一輪誤差縮到幾十分之一）。
const RIM_STEPS := 5
## 沿著橢圓量弧長時切幾小段。
const RIM_SAMPLES := 720

## 換算成圓的半徑（公尺）：圓形場地就是牆的內面離中心多遠；橢圓是一樣面積的圓。縮圈每一圈多大照這個乘比例。
## 舊寫法 Cfg.data.arena_half_size 讀到的也是這個值。
static var radius := 8.0
## 橫、直的半徑（公尺）。
static var half := Vector2(8.0, 8.0)


static func set_diameter(diameter: float) -> void:
	assert(diameter > 0.0, "場地直徑要大於 0：%.2f" % diameter)
	var is_rome := ArenaDressing.uses_rome_v2(diameter)
	radius = diameter * 0.5
	half = ROME_HALF if is_rome else Vector2(radius, radius)
	var stones: Array[ArenaObstacles.Block] = []
	if is_rome:
		stones = ArenaObstacles.rome()
	ArenaObstacles.use(stones)


static func is_round() -> bool:
	return half.x == half.y


## 離牆至少 margin 公尺的點，最遠可以離中心多遠。只有圓形場地能問；橢圓每個方向不一樣，用 rim()。
static func reach(margin: float) -> float:
	assert(is_round(), "橢圓場地沒有單一的半徑，改用 rim() 或 reach_axes()")
	return maxf(radius - margin, 0.0)


## 離牆至少 margin 公尺時，橫、直各能走多遠。
static func reach_axes(margin: float) -> Vector2:
	return Vector2(maxf(half.x - margin, 0.0), maxf(half.y - margin, 0.0))


## 從中心往 direction（水平、長度 1）走，離牆還有 margin 公尺的那一點。
static func rim(direction: Vector3, margin := 0.0) -> Vector3:
	if is_round():
		return direction * reach(margin)
	var toward := Vector2(direction.x, direction.z)
	var at := toward / (toward / reach_axes(margin)).length()
	return clamp_point(Vector3(at.x, 0.0, at.y), margin)


## 這一點在場內、而且離牆至少 margin 公尺。
static func contains(point: Vector3, margin := 0.0) -> bool:
	return oval_contains(Vector3.ZERO, radius, point, margin)


## 拉回場內（離牆至少 margin 公尺）：拉到最近的地方，貼著牆走就會順著弧線滑。回傳的高度是 0。
static func clamp_point(point: Vector3, margin := 0.0) -> Vector3:
	return oval_clamp(Vector3.ZERO, radius, point, margin)


## 這一點旁邊的牆的法線（往場內，水平、長度 1）。剛好在中心就沒有法線，回傳零向量。
static func inward(point: Vector3) -> Vector3:
	return oval_inward(Vector3.ZERO, radius, point)


## 離牆幾公尺；在牆外是負的。
static func wall_gap(point: Vector3) -> float:
	var at := Vector2(point.x, point.z)
	if is_round():
		return radius - at.length()
	var distance := _nearest_rim(half, at).distance_to(at)
	return distance if (at / half).length() <= 1.0 else -distance


## 從 from 往 direction 走，幾公尺會走到離牆 margin 公尺的地方。
static func distance_to_wall(from: Vector3, direction: Vector3, margin: float) -> float:
	var at := Vector2(from.x, from.z)
	var toward := Vector2(direction.x, direction.z)
	if is_round():
		var limit := reach(margin)
		var ahead := at.dot(toward)
		return maxf(-ahead + sqrt(maxf(ahead * ahead - at.length_squared() + limit * limit, 0.0)), 0.0)
	# 縮成半徑 1 的圓再算；走的長度沒有被縮放，答案直接就是公尺。
	var axes := reach_axes(margin)
	at /= axes
	toward /= axes
	var a := toward.length_squared()
	var b := at.dot(toward)
	return maxf((-b + sqrt(maxf(b * b - a * (at.length_squared() - 1.0), 0.0))) / a, 0.0)


## 往 direction 飛、撞到 point 旁邊的牆，彈開之後的方向：照那一點的法線反射。本來就往場內飛就不變。
static func bounce(direction: Vector3, point: Vector3) -> Vector3:
	return reflect(direction, inward(point))


## 撞到法線是 normal 的面，彈開之後的方向。本來就是離開那一面就不變。
static func reflect(direction: Vector3, normal: Vector3) -> Vector3:
	var into_wall := direction.dot(normal)
	return direction if into_wall >= 0.0 else direction - 2.0 * into_wall * normal


# ---------- 跟場地同一個比例的橢圓（場地自己、安全區） ----------

## 換算半徑 r 的橢圓，橫、直的半徑各幾公尺。圓形場地兩個都是 r。
static func axes_of(r: float) -> Vector2:
	return Vector2(r, r) if is_round() else half / radius * r


## 把相對於中心的位移壓成圓的比例：壓完的長度跟換算半徑 r 比，就知道在不在橢圓裡。圓形場地不變。
static func to_round(offset: Vector3) -> Vector3:
	return offset if is_round() else Vector3(offset.x * radius / half.x, offset.y, offset.z * radius / half.y)


## to_round 反過來。
static func from_round(offset: Vector3) -> Vector3:
	return offset if is_round() else Vector3(offset.x * half.x / radius, offset.y, offset.z * half.y / radius)


## point 在橢圓裡，而且離邊緣至少 margin 公尺。
static func oval_contains(center: Vector3, r: float, point: Vector3, margin := 0.0) -> bool:
	var at := Vector2(point.x - center.x, point.z - center.z)
	if is_round():
		return at.length() <= maxf(r - margin, 0.0)
	var axes := axes_of(r)
	var share := (at / axes).length()
	if share > 1.0:
		return false
	# 等比例縮小 margin ÷ 短的半徑，縮完還在裡面的一定夠遠，不用細算。
	if share <= 1.0 - margin / minf(axes.x, axes.y):
		return true
	return _nearest_rim(axes, at).distance_to(at) >= margin


## 拉進橢圓裡（離邊緣至少 margin 公尺），本來就在裡面就不動。回傳的高度跟 center 一樣。
static func oval_clamp(center: Vector3, r: float, point: Vector3, margin := 0.0) -> Vector3:
	var offset := Vector3(point.x - center.x, 0.0, point.z - center.z)
	if is_round():
		return center + offset.limit_length(maxf(r - margin, 0.0))
	if oval_contains(center, r, point, margin):
		return center + offset
	var axes := axes_of(r)
	var edge := _nearest_rim(axes, Vector2(offset.x, offset.z))
	var at := edge - (edge / (axes * axes)).normalized() * minf(margin, minf(axes.x, axes.y) * 0.9)
	return center + Vector3(at.x, 0.0, at.y)


## point 旁邊的橢圓邊緣往裡面的方向（水平、長度 1）。剛好在中心回傳零向量。
static func oval_inward(center: Vector3, r: float, point: Vector3) -> Vector3:
	var offset := Vector3(point.x - center.x, 0.0, point.z - center.z)
	if is_round() or offset.is_zero_approx():
		return -offset.normalized()
	var axes := axes_of(r)
	var outward := (_nearest_rim(axes, Vector2(offset.x, offset.z)) / (axes * axes)).normalized()
	return Vector3(-outward.x, 0.0, -outward.y)


## 橢圓（橫、直半徑 axes，中心在原點）上離 at 最近的一點：拿那一段弧的曲率圓去逼近，幾輪就到。
static func _nearest_rim(axes: Vector2, at: Vector2) -> Vector2:
	var goal := at.abs()
	# 曲率中心的軌跡（漸屈線）的大小。
	var pull := Vector2((axes.x * axes.x - axes.y * axes.y) / axes.x, (axes.y * axes.y - axes.x * axes.x) / axes.y)
	var turn := Vector2(0.7071, 0.7071)
	for i in RIM_STEPS:
		var center := pull * turn * turn * turn
		var arm := axes * turn - center
		var wanted := goal - center
		var length := wanted.length()
		if length < 0.000001:
			break
		turn = ((wanted * (arm.length() / length) + center) / axes).clamp(Vector2.ZERO, Vector2.ONE).normalized()
	var rim_point := axes * turn
	return Vector2(rim_point.x if at.x >= 0.0 else -rim_point.x, rim_point.y if at.y >= 0.0 else -rim_point.y)


## 沿著橢圓（橫、直半徑 axes，中心在原點）從 start 的方向走一圈（從上面看是逆時針）：points 是切成 RIM_SAMPLES 段的點，
## along 是走到那裡幾公尺，length 是一圈多長。
static func walk_rim(axes: Vector2, start: Vector3) -> Dictionary:
	var points := PackedVector3Array()
	var along := PackedFloat32Array()
	var length := 0.0
	for i in RIM_SAMPLES + 1:
		var on_circle := start.rotated(Vector3.UP, TAU * i / RIM_SAMPLES)
		var point := Vector3(on_circle.x * axes.x, 0.0, on_circle.z * axes.y)
		if i > 0:
			length += point.distance_to(points[i - 1])
		points.append(point)
		along.append(length)
	return {"points": points, "along": along, "length": length}


## walk_rim 那一圈上，從起點走 at 公尺（可以是負的）的那一點。
static func point_on_rim(ring: Dictionary, at: float) -> Vector3:
	var along: PackedFloat32Array = ring["along"]
	return ring["points"][clampi(along.bsearch(fposmod(at, ring["length"])), 0, RIM_SAMPLES)]


## 平貼地面的橢圓盤網格（橫、直半徑 axes，中心在原點、朝上）。頂點座標就是公尺，shader 可以直接拿 VERTEX.xz 算。
static func disc_mesh(axes: Vector2) -> ArrayMesh:
	var points := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.UP])
	var indices := PackedInt32Array()
	for i in DISC_SEGMENTS:
		var angle := TAU * i / DISC_SEGMENTS
		points.append(Vector3(cos(angle) * axes.x, 0.0, sin(angle) * axes.y))
		normals.append(Vector3.UP)
		indices.append_array([0, 1 + i, 1 + (i + 1) % DISC_SEGMENTS])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
