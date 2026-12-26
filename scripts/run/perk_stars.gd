extends Node3D
## 被牌打暈的人頭上轉的三顆星星。跟著他，醒來或倒下就不見。沒有 class_name：perk_vfx.gd 用 preload 拿。

const COUNT := 3
const RADIUS := 0.6
const SIZE := 0.24
## 一秒轉幾弧度。
const SPIN := 5.0
## 頭頂再高多少（公尺）。
const LIFT := 0.25

var victim: SlimeCharacter

var _age := 0.0


func _ready() -> void:
	name = "PerkStars"
	var perk_vfx := load("res://scripts/run/perk_vfx.gd") as GDScript
	var mesh: ArrayMesh = perk_vfx.flat_mesh([[perk_vfx.star(SIZE * 1.45), FlatPalette.INK], [perk_vfx.star(SIZE), FlatPalette.GOLD]])
	var material: StandardMaterial3D = perk_vfx.flat_material()
	for i in COUNT:
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = material
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(star)
	_follow()


func _process(delta: float) -> void:
	_age += delta
	if not is_instance_valid(victim) or not victim.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]:
		queue_free()
		return
	_follow()


func _follow() -> void:
	global_position = victim.global_position + Vector3.UP * (victim.visual_height + Cfg.data.body_height * victim.body_scale() + LIFT)
	var camera := get_viewport().get_camera_3d()
	for i in get_child_count():
		var star := get_child(i) as Node3D
		var angle := _age * SPIN + TAU * i / COUNT
		star.position = Vector3(cos(angle), 0.0, sin(angle)) * RADIUS
		if camera != null:
			star.global_basis = camera.global_basis
