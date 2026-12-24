class_name GroundRing
extends MeshInstance3D
## 貼在地上的圓形標記（外圈線＋內部填色）。瞄準圈、落點圈、震波共用。

const RING_SHADER := preload("res://shaders/style2/glow_mark.gdshader")

var material: ShaderMaterial

func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	mesh = plane
	material = ShaderMaterial.new()
	material.shader = RING_SHADER
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_radius(radius: float) -> void:
	scale = Vector3(radius, 1.0, radius)


func set_colors(ring: Color, fill: Color) -> void:
	material.set_shader_parameter(&"ring_color", ring)
	material.set_shader_parameter(&"fill_color", fill)


## ring_width：線寬占半徑的比例。
func set_ring_width(ring_width: float) -> void:
	material.set_shader_parameter(&"ring_width", ring_width)


func set_fill_ratio(fill_ratio: float) -> void:
	material.set_shader_parameter(&"fill_ratio", fill_ratio)


func set_dashes(dash_count: float) -> void:
	material.set_shader_parameter(&"dash_count", dash_count)


func set_opacity(opacity: float) -> void:
	material.set_shader_parameter(&"opacity", opacity)
