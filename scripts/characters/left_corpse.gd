class_name LeftCorpse
extends Node3D
## 人已經在出生點復活了，留在原地的那具屍體：從復活前一刻的姿勢複製一份，不再算物理，淡掉就自己消失。
## 復活的身體是原本那一個，兩邊的骨架、材質都分開，誰也不影響誰。

var _fade_time := 0.3
var _age := 0.0
var _materials: Array[ShaderMaterial] = []
var _armor: Array[LooseArmor] = []
var _shadow: MeshInstance3D


## 把 model（大劍客的模型，姿勢就是倒地的樣子）留一份在世界的 at，放在 holder 底下。
## armor 是正飛在外面的盔甲，一起交過來。shadow 是腳下的落影。
static func leave(holder: Node3D, model: Node3D, at: Transform3D, armor: Array[LooseArmor], shadow: MeshInstance3D, fade_time: float) -> LeftCorpse:
	var corpse := LeftCorpse.new()
	corpse.name = "LeftCorpse"
	corpse.top_level = true
	corpse._fade_time = maxf(fade_time, 0.01)
	holder.add_child(corpse)
	var body := model.duplicate() as Node3D
	body.visible = true
	corpse.add_child(body)
	body.global_transform = at
	for player in body.find_children("*", "AnimationPlayer", true, false):
		player.free()
	var own := {}
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.visible:
			mesh.material_override = corpse._own_material(mesh.material_override, own)
			mesh.material_overlay = null
	for piece in armor:
		piece.leave_to(corpse)
		piece.set_material(corpse._own_material(piece.material(), own))
		corpse._armor.append(piece)
	corpse._shadow = shadow.duplicate() as MeshInstance3D
	corpse._shadow.material_override = shadow.material_override.duplicate()
	corpse._shadow.top_level = true
	corpse.add_child(corpse._shadow)
	corpse._shadow.global_transform = shadow.global_transform
	corpse._show(1.0)
	return corpse


## 同一種材質只複製一份。
func _own_material(source: Material, own: Dictionary) -> ShaderMaterial:
	if not own.has(source):
		var copy := source.duplicate() as ShaderMaterial
		copy.shader = GladiatorVisual.GHOST_SHADER
		own[source] = copy
		_materials.append(copy)
	return own[source]


func _process(delta: float) -> void:
	_age += delta
	if _age >= _fade_time:
		queue_free()
		return
	for piece in _armor:
		piece.step(delta)
	_show(1.0 - _age / _fade_time)


func _show(opacity: float) -> void:
	for material in _materials:
		material.set_shader_parameter(&"opacity", opacity)
	(_shadow.material_override as ShaderMaterial).set_shader_parameter(&"opacity", opacity)
