class_name CrowdBarrelSpot
extends Hazard
## 立在場上的木桶佔的那塊地。踩到不會出局，只是借 Hazard 那套讓電腦繞過去、落點與別的東西不會取在桶子上。

var radius := 0.45


func is_deadly_at(point: Vector3, margin: float) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() < radius + margin


func push_away_from(point: Vector3) -> Vector3:
	var away := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	return away.normalized() if away.length() > 0.01 else Vector3.RIGHT
