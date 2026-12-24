class_name ArenaBounds
extends RefCounted
## 圓形場地的邊界：現在這一場的半徑，以及所有「在不在場內、拉回場內、撞牆往哪彈、場內隨機一點」的算法都在這裡。
## 圓心固定在世界原點，只看 XZ。半徑由 GameManager 開場照 MatchRules.arena_diameter 設（set_diameter），
## 舊寫法 Cfg.data.arena_half_size 讀到的也是這個值。

const DISC_SEGMENTS := 96

## 場地半徑（公尺），也就是牆的內面離圓心多遠。
static var radius := 8.0


static func set_diameter(diameter: float) -> void:
	assert(diameter > 0.0, "場地直徑要大於 0：%.2f" % diameter)
	radius = diameter * 0.5


## 離牆至少 margin 公尺的點，最遠可以離圓心多遠。
static func reach(margin: float) -> float:
	return maxf(radius - margin, 0.0)


## 這一點在場內、而且離牆至少 margin 公尺。
static func contains(point: Vector3, margin := 0.0) -> bool:
	return Vector2(point.x, point.z).length() <= reach(margin)


## 拉回場內（離牆至少 margin 公尺）：沿著圓心的方向往內拉，貼著牆走就會順著弧線滑。回傳的高度是 0。
static func clamp_point(point: Vector3, margin := 0.0) -> Vector3:
	return Vector3(point.x, 0.0, point.z).limit_length(reach(margin))


## 這一點旁邊的牆的法線（往場內，水平、長度 1）。剛好在圓心就沒有法線，回傳零向量。
static func inward(point: Vector3) -> Vector3:
	return -Vector3(point.x, 0.0, point.z).normalized()


## 往 direction 飛、撞到 point 旁邊的牆，彈開之後的方向：照那一點的法線反射。本來就往場內飛就不變。
static func bounce(direction: Vector3, point: Vector3) -> Vector3:
	var normal := inward(point)
	var into_wall := direction.dot(normal)
	return direction if into_wall >= 0.0 else direction - 2.0 * into_wall * normal


## 平貼地面的圓盤網格（半徑 disc_radius，圓心在原點、朝上）。頂點座標就是公尺，shader 可以直接拿 VERTEX.xz 算。
static func disc_mesh(disc_radius: float) -> ArrayMesh:
	var points := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.UP])
	var indices := PackedInt32Array()
	for i in DISC_SEGMENTS:
		var angle := TAU * i / DISC_SEGMENTS
		points.append(Vector3(cos(angle), 0.0, sin(angle)) * disc_radius)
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
