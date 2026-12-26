class_name CrowdDirector
extends Node3D
## 觀眾：玩家打得漂亮就加歡呼，滿了往他附近丟一樣東西。
## 現在有歡呼值、滿了丟東西、挑落點；什麼時候加多少（砸上牆、撞到人……）還沒寫。

signal cheer_changed(value: float)
signal dropped(item: CrowdDrop)

## 歡呼滿了之後幾秒才丟；丟在離玩家多近到多遠的地方；離牆、圈邊、洞至少多遠。
const DROP_DELAY := 2.0
const DROP_NEAR := 3.0
const DROP_FAR := 6.0
const DROP_MARGIN := 1.0
const PLACE_TRIES := 30

## 0～1。
var cheer := 0.0

var _gm: GameManager
var _pending: Array[float] = []


func setup(gm: GameManager) -> void:
	_gm = gm


func _process(delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i] -= delta
		if _pending[i] > 0.0:
			continue
		_pending.remove_at(i)
		if _gm.match_manager.is_running():
			drop(RunData.DROPS.pick_random()["id"], pick_point())


## 加歡呼（只有玩家的表現才算，由呼叫的人判斷）。滿了就歸零，DROP_DELAY 秒後丟東西。
func add_cheer(amount: float) -> void:
	if not _gm.match_manager.is_running():
		return
	cheer += amount
	if cheer >= 1.0:
		cheer = 0.0
		_pending.append(DROP_DELAY)
	cheer_changed.emit(cheer)


## 在 at 放一樣東西。
func drop(id: StringName, at: Vector3) -> CrowdDrop:
	var item := CrowdDrop.create(id)
	item.position = Vector3(at.x, 0.0, at.z)
	_gm.add_child(item)
	dropped.emit(item)
	return item


## 玩家附近、圈內、牆內、不在石頭或洞裡的一點。都找不到就在安全區裡隨便挑。
func pick_point() -> Vector3:
	for i in PLACE_TRIES:
		var offset := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(DROP_NEAR, DROP_FAR)
		var point := _gm.player.global_position + offset
		point.y = 0.0
		if (
			ArenaBounds.contains(point, DROP_MARGIN) and _gm.safe_zone.is_inside(point)
			and not Crate.blocks(get_tree(), point, DROP_MARGIN) and Hazard.deadly_at(get_tree(), point, DROP_MARGIN) == null
		):
			return point
	return _gm.safe_zone.random_point_inside(DROP_MARGIN)
