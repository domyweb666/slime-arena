class_name JellyGulp
extends Node3D
## 吃到果凍的那一下：一塊果凍從地上往吃的人身上吸過去、越來越小，吸進去時史萊姆鼓一下。
## 只管畫面（顆數在 JellySystem 吃到的當下就加了）。ImpactFeedback 在 jelly_eaten 時建。

const TIME := 0.16
const ARC_HEIGHT := 0.35
const END_SCALE := 0.35

var _eater: SlimeCharacter
var _from := Vector3.ZERO
var _progress := 0.0


## 加進場景前呼叫。
func setup(eater: SlimeCharacter, amount: int, tint: Color, from: Vector3) -> void:
	_eater = eater
	_from = from
	position = from
	var visual := JellyBitVisual.new()
	visual.setup(amount, tint)
	visual.show_in_air()
	add_child(visual)


func _process(delta: float) -> void:
	_progress += delta / TIME
	if _progress >= 1.0 or not _eater.is_alive():
		if _eater.is_alive():
			_eater.visual.gulp()
		queue_free()
		return
	var mouth := _eater.global_position + Vector3.UP * (_eater.visual_height + _eater.current_body_radius())
	# 先慢後快，像被吸進去。
	var pull := _progress * _progress
	position = _from.lerp(mouth, pull) + Vector3.UP * ARC_HEIGHT * sin(PI * _progress)
	scale = Vector3.ONE * lerpf(1.0, END_SCALE, pull)
