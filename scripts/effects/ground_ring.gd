class_name GroundRing
extends MeshInstance3D
## 貼在地上的圓形標記（外圈線＋內部填色）。瞄準圈、落點圈、震波共用。

const RING_SHADER := preload("res://shaders/ring.gdshader")

## 新整體風格的圈（LookFx、shaders/ring_look.gdshader）的板子比圈大幾倍：圈外的光暈要有地方畫。
const LOOK_REACH := 1.3

var material: ShaderMaterial
## 現在套的是哪一種新風格的樣子（空的就是原本那種圈），與設過的參數。
var _look_key := &""
var _look_params: Array = []

static var _look_mesh: PlaneMesh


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
	# 新整體風格不用平塗那種手繪斷線。
	if not Art.is_flat() or not Art.skin().is_classic():
		return
	var texture: Texture2D = null
	if ResourceLoader.exists(SKETCH_TEXTURE_PATH):
		texture = load(SKETCH_TEXTURE_PATH) as Texture2D
	if texture == null:
		push_error("GroundRing：手繪圈線的圖讀不到：%s，先用正圓頂著" % SKETCH_TEXTURE_PATH)
		return
	material.set_shader_parameter(&"sketch_texture", texture)
	material.set_shader_parameter(&"sketch", true)


## 換成新整體風格的圈：params 是 ring_look.gdshader 的參數。同一個 key 重複叫不做事（每幀都可以叫）。
## 換了以後 set_radius、set_opacity 照用，set_colors、set_ring_width、set_dashes 沒有作用。
func use_look(key: StringName, params: Dictionary) -> void:
	if _look_key == key:
		return
	if _look_key == &"":
		if _look_mesh == null:
			_look_mesh = PlaneMesh.new()
			_look_mesh.size = Vector2.ONE * 2.0 * LOOK_REACH
		mesh = _look_mesh
		material.shader = LookFx.RING_SHADER
		material.set_shader_parameter(&"reach", LOOK_REACH)
	_look_key = key
	for param: StringName in _look_params:
		material.set_shader_parameter(param, null)
	_look_params = params.keys()
	for param: StringName in params:
		material.set_shader_parameter(param, params[param])


func set_radius(radius: float) -> void:
	scale = Vector3(radius, 1.0, radius)


func set_colors(ring: Color, fill: Color) -> void:
	if _look_key != &"":
		return
	material.set_shader_parameter(&"ring_color", LookFx.tint(ring))
	material.set_shader_parameter(&"fill_color", LookFx.tint(fill))


## ring_width：線寬占半徑的比例。
func set_ring_width(ring_width: float) -> void:
	material.set_shader_parameter(&"ring_width", ring_width)


func set_fill_ratio(fill_ratio: float) -> void:
	material.set_shader_parameter(&"fill_ratio", fill_ratio)


func set_dashes(dash_count: float) -> void:
	material.set_shader_parameter(&"dash_count", dash_count)


func set_opacity(opacity: float) -> void:
	material.set_shader_parameter(&"opacity", opacity)
