class_name ArenaObstacles
extends RefCounted
## 場內立著、會擋人的石頭（羅馬大競技場第二版的斷門、斷柱、石像）。每一塊都當成地上一個轉過角度的長方形加一個高度。
## 走路、被打飛由 Arena 蓋的碰撞體擋；落點、出生點、撿取物、矛、電腦繞路、屍體都來問這裡。
## 其他場地這張表是空的，每個函式第一步就回去，行為跟沒有這個檔一樣。
## 位置照 tools/art/style2/rome_build.py「場內」那一段（Blender 的 y 往上 = 遊戲的 -Z，角度一樣）。
## 美術搬動或改了佔地大小就改 rome()；改高度只影響矛飛不飛得過去（HIGH）與屍體。

## 這麼高以上（公尺）擋得住飛過去的矛與網；矮的從上面過。
const HIGH := 1.5
## 往外推幾輪還是卡著（兩塊石頭中間），就一圈一圈找最近的空地：一圈幾個方向、一步多遠、最多幾步。
const PUSH_STEPS := 4
const SEARCH_DIRECTIONS := 24
const SEARCH_STEP := 0.15
const SEARCH_STEPS := 30
## 往外推的時候多推一點點，推完再問才不會因為小數誤差又說卡著。
const PUSH_EXTRA := 0.002


class Block:
	extends RefCounted
	## 地上的中心（世界 X、Z）、長方形兩邊各一半多長、轉幾弧度（跟 Node3D 的 rotation.y 一樣）、多高。
	var center := Vector2.ZERO
	var half := Vector2.ZERO
	var yaw := 0.0
	var height := 0.0
	## 人走得過去、但不能跳下來的地方（門洞：上面有橫梁）。
	var is_doorway := false
	var _along := Vector2.RIGHT
	var _across := Vector2.DOWN

	func _init(at: Vector2, size: Vector2, yaw_deg: float, tall: float, doorway := false) -> void:
		center = at
		half = size * 0.5
		yaw = deg_to_rad(yaw_deg)
		height = tall
		is_doorway = doorway
		_along = Vector2(cos(yaw), -sin(yaw))
		_across = Vector2(sin(yaw), cos(yaw))

	## 從這塊石頭指向 point 的最短向量（世界 X、Z）；point 在裡面就是零向量。
	func offset_to(point: Vector3) -> Vector2:
		var from := Vector2(point.x, point.z) - center
		var local := Vector2(from.dot(_along), from.dot(_across))
		var out := local - local.clamp(-half, half)
		return _along * out.x + _across * out.y

	## 離這塊石頭幾公尺；在裡面是 0。
	func gap(point: Vector3) -> float:
		return offset_to(point).length()

	## 推到離它 margin 公尺的最近一點（本來就夠遠就不動）。
	func push_out(point: Vector3, margin: float) -> Vector3:
		var out := offset_to(point)
		var distance := out.length()
		if distance >= margin:
			return point
		if distance > 0.0001:
			out *= (margin + PUSH_EXTRA) / distance - 1.0
			return point + Vector3(out.x, 0.0, out.y)
		# 在裡面：從最近的那一邊出去。
		var from := Vector2(point.x, point.z) - center
		var local := Vector2(from.dot(_along), from.dot(_across))
		var left := half - local.abs()
		if left.x < left.y:
			out = _along * (left.x + margin + PUSH_EXTRA) * (1.0 if local.x >= 0.0 else -1.0)
		else:
			out = _across * (left.y + margin + PUSH_EXTRA) * (1.0 if local.y >= 0.0 else -1.0)
		return point + Vector3(out.x, 0.0, out.y)

	## 從 from 往 direction（水平、長度 1）走，幾公尺會碰到它（離它 margin 公尺）；走 limit 公尺都碰不到就是 INF。
	## 已經貼著它、正在離開或沿著它走，也算碰不到。
	func travel(from: Vector3, direction: Vector3, margin: float, limit: float) -> float:
		var toward := Vector2(direction.x, direction.z)
		var out := offset_to(from)
		var distance := out.length()
		if distance <= margin:
			if distance < 0.0001:
				out = Vector2(from.x, from.z) - center
			return INF if out.normalized().dot(toward) >= -0.05 else 0.0
		var walked := 0.0
		while walked <= limit:
			distance = gap(from + direction * walked) - margin
			if distance < 0.01:
				return walked
			# 貼著邊擦過去時一步至少走一點，才不會走好幾百步。
			walked += maxf(distance, 0.03)
		return INF


## 這一場的石頭（ArenaBounds.set_diameter 換）。
static var blocks: Array[Block] = []


static func use(next: Array[Block]) -> void:
	blocks = next


static func rome() -> Array[Block]:
	return [
		# 左上斷門：兩根柱子，中間的門洞走得過去，頂上有橫梁所以不能跳進去。
		Block.new(Vector2(-8.15, -4.85), Vector2(1.08, 1.08), 6.0, 3.9),
		Block.new(Vector2(-5.35, -4.60), Vector2(1.08, 1.08), 6.0, 3.9),
		Block.new(Vector2(-6.75, -4.72), Vector2(2.0, 1.0), 5.0, 3.9, true),
		# 右上斷柱，旁邊倒著兩截柱身。
		Block.new(Vector2(6.7, -4.7), Vector2(1.38, 1.38), -8.0, 2.7),
		Block.new(Vector2(8.45, -4.15), Vector2(1.35, 0.86), 24.0, 0.86),
		Block.new(Vector2(5.15, -5.45), Vector2(0.85, 0.84), -50.0, 0.84),
		# 左右石像。
		Block.new(Vector2(-10.2, 0.4), Vector2(1.81, 1.81), 5.6, 3.5),
		Block.new(Vector2(10.2, 0.4), Vector2(1.81, 1.81), -5.6, 3.5),
		# 下面兩截矮柱，左邊那截旁邊倒著一段。
		Block.new(Vector2(-6.9, 5.4), Vector2(1.26, 1.26), 12.0, 1.05),
		Block.new(Vector2(-8.2, 5.05), Vector2(1.1, 0.8), 66.0, 0.8),
		Block.new(Vector2(6.9, 5.4), Vector2(1.26, 1.26), -5.0, 1.3),
	]


## 這一點離石頭（或門洞）不到 margin 公尺。
static func blocks_point(point: Vector3, margin: float) -> bool:
	for block in blocks:
		if block.gap(point) < margin:
			return true
	return false


## 落點用：卡在石頭（或門洞）裡就推到最近的空地，離石頭與牆都至少 margin 公尺。本來就沒卡著就原封不動。
static func settle(point: Vector3, margin: float) -> Vector3:
	if blocks.is_empty() or not blocks_point(point, margin):
		return point
	var at := point
	for i in PUSH_STEPS:
		for block in blocks:
			at = block.push_out(at, margin)
		at = ArenaBounds.clamp_point(at, margin)
		if not blocks_point(at, margin):
			return at
	for step in range(1, SEARCH_STEPS + 1):
		for k in SEARCH_DIRECTIONS:
			at = point + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / SEARCH_DIRECTIONS) * SEARCH_STEP * step
			if ArenaBounds.contains(at, margin) and not blocks_point(at, margin):
				return at
	push_error("石頭旁邊找不到空地：%s" % point)
	return point


## 站著的人用：陷進石頭裡（在空中被打下來）就往外推，門洞不算。沒陷進去就原封不動。
static func push_out(point: Vector3, margin: float) -> Vector3:
	var at := point
	for block in blocks:
		if not block.is_doorway:
			at = block.push_out(at, margin)
	return at


## 離 point 不到 margin 公尺的那塊石頭，朝著 point 的那一面的法線（水平、長度 1）；旁邊沒有石頭就是零向量。
static func normal_at(point: Vector3, margin: float) -> Vector3:
	var normal := Vector3.ZERO
	var nearest := margin
	for block in blocks:
		if block.is_doorway:
			continue
		var out := block.offset_to(point)
		var distance := out.length()
		if distance < nearest and distance > 0.0001:
			nearest = distance
			normal = Vector3(out.x, 0.0, out.y) / distance
	return normal


## 從 from 往 direction 走，幾公尺會碰到高度至少 min_height 的石頭（離它 margin 公尺）；limit 公尺內碰不到就是 INF。
static func distance_along(from: Vector3, direction: Vector3, margin: float, limit: float, min_height := 0.0) -> float:
	var nearest := INF
	for block in blocks:
		if not block.is_doorway and block.height >= min_height:
			nearest = minf(nearest, block.travel(from, direction, margin, limit))
	return nearest


## 離 point 不到 distance 公尺、會擋路的石頭。
static func near(point: Vector3, distance: float) -> Array[Block]:
	var found: Array[Block] = []
	for block in blocks:
		if not block.is_doorway and block.gap(point) < distance:
			found.append(block)
	return found
