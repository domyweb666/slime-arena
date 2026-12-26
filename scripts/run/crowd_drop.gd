class_name CrowdDrop
extends Node3D
## 觀眾丟下來的一樣東西（RunData.DROPS）。現在只有地上一個圈，15 秒後收掉；撿起來、炸開的效果還沒寫。

const GROUP := &"crowd_drops"
const LIFETIME := 15.0

var id := &""

var _age := 0.0


static func create(drop_id: StringName) -> CrowdDrop:
	assert(not RunData.drop(drop_id).is_empty(), "沒有這樣東西：%s" % drop_id)
	var made := CrowdDrop.new()
	made.id = drop_id
	made.name = "CrowdDrop"
	return made


func _ready() -> void:
	add_to_group(GROUP)
	var ring := GroundRing.new()
	ring.position.y = 0.05
	ring.set_radius(0.6)
	ring.set_ring_width(0.15)
	ring.set_colors(FlatPalette.GOLD, Color(FlatPalette.GOLD, 0.25))
	add_child(ring)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
