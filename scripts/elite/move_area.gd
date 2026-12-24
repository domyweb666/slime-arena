class_name MoveArea
extends RefCounted
## 招式會打到的那一塊地：長條、圓、扇形。判定、紅色警示、電腦閃避都看同一份，畫的跟打的才會一樣。只看 XZ。

enum Kind { LANE, CIRCLE, FAN }

const CIRCLE_POINTS := 40

var kind := Kind.CIRCLE
var origin := Vector3.ZERO
## 長條、扇形朝哪邊（水平、長度 1）。
var direction := Vector3.BACK
var length := 0.0
var half_width := 0.0
var radius := 0.0
var half_angle := PI


static func lane(from: Vector3, toward: Vector3, long: float, width: float) -> MoveArea:
	var area := MoveArea.new()
	area.kind = Kind.LANE
	area.origin = from
	area.direction = toward
	area.length = long
	area.half_width = width * 0.5
	return area


static func circle(center: Vector3, size: float) -> MoveArea:
	var area := MoveArea.new()
	area.origin = center
	area.radius = size
	return area


static func fan(center: Vector3, toward: Vector3, size: float, angle_deg: float) -> MoveArea:
	var area := circle(center, size)
	area.kind = Kind.FAN
	area.direction = toward
	area.half_angle = deg_to_rad(angle_deg * 0.5)
	return area


## point 在不在裡面；margin 是邊緣往外多算幾公尺。
func contains(point: Vector3, margin := 0.0) -> bool:
	var offset := point - origin
	offset.y = 0.0
	if kind == Kind.LANE:
		var along := offset.dot(direction)
		return along >= -margin and along <= length + margin and absf(offset.dot(_side())) <= half_width + margin
	var distance := offset.length()
	if distance > radius + margin:
		return false
	if kind == Kind.CIRCLE or distance < 0.05:
		return true
	var excess := offset.angle_to(direction) - half_angle
	return excess <= 0.0 or (excess < PI * 0.5 and distance * sin(excess) <= margin)


## 從 point 出去最快往哪走（長度 1）。
func way_out(point: Vector3) -> Vector3:
	var offset := point - origin
	offset.y = 0.0
	if kind == Kind.LANE:
		return _side() * (1.0 if offset.dot(_side()) >= 0.0 else -1.0)
	return offset.normalized() if offset.length() > 0.05 else _side()


## 邊緣繞一圈的點（世界座標的 X、Z）；ratio 是從起點長到幾成。
func outline(ratio := 1.0) -> PackedVector2Array:
	var points := PackedVector2Array()
	var at := Vector2(origin.x, origin.z)
	if kind == Kind.LANE:
		var ahead := Vector2(direction.x, direction.z) * length * ratio
		var aside := Vector2(_side().x, _side().z) * half_width
		return PackedVector2Array([at - aside, at + aside, at + ahead + aside, at + ahead - aside])
	var middle := atan2(direction.z, direction.x)
	if kind == Kind.FAN:
		points.append(at)
	for i in CIRCLE_POINTS + (1 if kind == Kind.FAN else 0):
		points.append(at + Vector2.from_angle(middle - half_angle + 2.0 * half_angle * i / CIRCLE_POINTS) * radius * ratio)
	return points


func _side() -> Vector3:
	return Vector3(-direction.z, 0.0, direction.x)
