class_name GroundRing
extends MeshInstance3D
## 貼在地上的圓形標記（外圈線＋內部填色）。瞄準圈、落點圈、震波共用。

const RING_SHADER := preload("res://shaders/ring.gdshader")

var material: ShaderMaterial


func _init() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	mesh = plane
	material = ShaderMaterial.new()
	material.shader = RING_SHADER
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 平塗畫風的手繪圈線（序列圖，shaders/ring.gdshader 的 sketch）。
const SKETCH_TEXTURE_PATH := "res://assets/flat/vfx/ground-sketch/sprite-sheet.png"


## 換成手繪風的圈線（只在平塗畫風有用，卡通畫風呼叫了也不變）：線的粗細、斷口照手繪圖，顏色、半徑、填色、
## 不透明度照舊用下面那幾個函式設。沒呼叫的圈（腳下圈、影子……）完全不變。圖讀不到就大聲報錯、維持原本的正圓。
func use_sketch() -> void:
	if not Art.is_flat():
		return
	var texture: Texture2D = null
	if ResourceLoader.exists(SKETCH_TEXTURE_PATH):
		texture = load(SKETCH_TEXTURE_PATH) as Texture2D
	if texture == null:
		push_error("GroundRing：手繪圈線的圖讀不到：%s，先用正圓頂著" % SKETCH_TEXTURE_PATH)
		return
	material.set_shader_parameter(&"sketch_texture", texture)
	material.set_shader_parameter(&"sketch", true)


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
