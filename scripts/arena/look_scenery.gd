class_name LookScenery
extends Node3D
## 整體風格（水燈夜、木版畫、果凍玩具）的場地外觀：水面、石基圍牆角柱（LookWalls）、水面上的東西、光點、畫面最上面的氣氛層。
## 只管外觀，不擋路、不影響判定；碰撞照舊在 Arena。顏色、圖、東西擺哪都在 LookArena。「原本」的風格不用這支（照舊走 PondScenery）。
## 手機效能：水面、圍牆、水面小東西、光點各一次繪製，外加一張蓋滿畫面的氣氛圖；沒有即時光、沒有後製。

const WATER_SHADER := preload("res://shaders/look_water.gdshader")
const DECAL_SHADER := preload("res://shaders/look_decal.gdshader")
const GLOW_SHADER := preload("res://shaders/look_glow.gdshader")
## 水面多高（跟 Arena 的 OuterGround 一樣）、鋪到多遠；水面上的東西再高一點點。
const WATER_HEIGHT := -0.05
const WATER_REACH := 60.0
const DECOR_HEIGHT := -0.03
## 俯角 55 度的鏡頭把地上的前後方向壓成這麼多；水面上的東西照「畫面上該長的樣子」畫，鋪到地上要拉長回來。
const PITCH_SQUASH := 0.819
const DECOR_PRIORITY := -2
## 石燈光暈的中心高度、半徑，與往鏡頭方向挪多少（公尺；負的是往後，屋頂才不會被光蓋掉）。
const LAMP_GLOW_HEIGHT := 1.35
const LAMP_GLOW_RADIUS := 2.1
const LAMP_GLOW_TOWARD_CAMERA := -0.25
## 螢火蟲：範圍（X、Z 半邊）、高度、光暈半徑、亮點占幾成、飄多遠。
const FIREFLY_SPAN := Vector2(15.0, 10.5)
const FIREFLY_HEIGHT := Vector2(0.4, 2.2)
const FIREFLY_RADIUS := Vector2(0.13, 0.26)
const FIREFLY_CORE := 0.25
const FIREFLY_DRIFT := 0.7
const FIREFLY_SEED := 12
## 氣氛層在 3D 上面、擊殺閃光（0）與 HUD（1）下面。
const OVERLAY_LAYER := -1

var _half := 8.0
var _wall_thickness := 1.0
var _look: LookArena


func setup(half: float, wall_thickness: float) -> void:
	_half = half
	_wall_thickness = wall_thickness


func _ready() -> void:
	_look = LookArena.current()
	_build_water()
	add_child(LookWalls.create(_look, _half, _wall_thickness))
	_build_decors()
	if _look.glows:
		_build_glows()
	_build_overlay()


## 場外一整片水；場內那塊不鋪（磚掉下去要看得到洞底），所以是四塊長方形圍一圈。
func _build_water() -> void:
	var rects: Array[Rect2] = [
		Rect2(-WATER_REACH, -WATER_REACH, WATER_REACH * 2.0, WATER_REACH - _half),
		Rect2(-WATER_REACH, _half, WATER_REACH * 2.0, WATER_REACH - _half),
		Rect2(-WATER_REACH, -_half, WATER_REACH - _half, _half * 2.0),
		Rect2(_half, -_half, WATER_REACH - _half, _half * 2.0),
	]
	var points := PackedVector3Array()
	for rect in rects:
		var a := Vector3(rect.position.x, 0.0, rect.position.y)
		var b := Vector3(rect.end.x, 0.0, rect.position.y)
		var c := Vector3(rect.end.x, 0.0, rect.end.y)
		var d := Vector3(rect.position.x, 0.0, rect.end.y)
		points.append_array([a, b, c, a, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	for i in 4:
		# 這支 shader 在 sRGB 混色，顏色直接給原值。
		material.set_shader_parameter("color_%d" % i, _rgb(_look.water_colors[i]))
	material.set_shader_parameter(&"stops", _look.water_stops)
	material.set_shader_parameter(&"lines_mask", _look.texture("tiles/water_lines.png"))
	material.set_shader_parameter(&"lines_color", _rgb(_look.water_lines))
	material.set_shader_parameter(&"sway", _look.water_sway)
	material.set_shader_parameter(&"drift", _look.water_drift)
	material.set_shader_parameter(&"calm", _look.water_calm)
	material.set_shader_parameter(&"shore_mask", _look.texture("tiles/water_shore.png"))
	material.set_shader_parameter(&"shore_color", _rgb(_look.water_shore))
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = mesh
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position.y = WATER_HEIGHT
	add_child(water)


func _rgb(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


## 水燈、荷葉、魚、浪花捲、照在水面上的光：全部一個 MultiMesh，照清單的順序疊。
func _build_decors() -> void:
	var material := ShaderMaterial.new()
	material.shader = DECAL_SHADER
	material.set_shader_parameter(&"atlas", _look.texture("env/decor.png"))
	material.render_priority = DECOR_PRIORITY
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	for i in _look.decors.size():
		var decor := _look.decors[i]
		var side := _look.cell_meters[decor.cell] * decor.size
		# 先在畫面上轉，再拉長回地上的比例。
		var basis_on_water := Basis.from_scale(Vector3(1.0, 1.0, 1.0 / PITCH_SQUASH)) * Basis(Vector3.UP, -deg_to_rad(decor.turn))
		transforms.append(Transform3D(basis_on_water * Basis.from_scale(Vector3(side, 1.0, side)), Vector3(decor.at.x, DECOR_HEIGHT, decor.at.y)))
		# 節奏照位置算：同一盞燈跟它的光暈（同一個 X）才會一起漂。
		customs.append(Color(decor.cell, decor.drift, decor.at.x * 2.7, decor.opacity))
	add_child(_multimesh("Decors", mesh, transforms, customs))


## 四盞石燈的光暈、螢火蟲。
func _build_glows() -> void:
	var material := ShaderMaterial.new()
	material.shader = GLOW_SHADER
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []
	var corner := _half + _wall_thickness * 0.5
	var pitch := deg_to_rad(Cfg.data.camera_pitch_deg)
	var toward_camera := Vector3(0.0, sin(pitch), cos(pitch)) * LAMP_GLOW_TOWARD_CAMERA
	for sign_pair: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := Vector3(sign_pair.x * corner, LAMP_GLOW_HEIGHT, sign_pair.y * corner)
		transforms.append(Transform3D(Basis.IDENTITY, at + toward_camera))
		customs.append(Color(LAMP_GLOW_RADIUS, 0.0, 0.0, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = FIREFLY_SEED
	for i in _look.fireflies:
		transforms.append(Transform3D(Basis.IDENTITY, Vector3(
			rng.randf_range(-FIREFLY_SPAN.x, FIREFLY_SPAN.x),
			rng.randf_range(FIREFLY_HEIGHT.x, FIREFLY_HEIGHT.y),
			rng.randf_range(-FIREFLY_SPAN.y, FIREFLY_SPAN.y),
		)))
		customs.append(Color(rng.randf_range(FIREFLY_RADIUS.x, FIREFLY_RADIUS.y), FIREFLY_CORE, rng.randf_range(0.0, TAU), FIREFLY_DRIFT))
	add_child(_multimesh("Glows", mesh, transforms, customs))


## 同一個網格的一組合成一個 MultiMesh（一次畫完），每個帶一份自訂資料給 shader。
func _multimesh(group_name: String, mesh: Mesh, transforms: Array[Transform3D], customs: Array[Color]) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_custom_data(i, customs[i])
	var group := MultiMeshInstance3D.new()
	group.name = group_name
	group.multimesh = multimesh
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# shader 會挪位置，範圍直接給大一點，不會被誤判成在畫面外。
	group.custom_aabb = AABB(Vector3(-30.0, -1.0, -20.0), Vector3(60.0, 6.0, 40.0))
	return group


## 蓋在 3D 上面的一張圖：夜的暗角、木版畫的紙紋（平鋪）、果凍的左上陽光。
func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Atmosphere"
	layer.layer = OVERLAY_LAYER
	var rect := TextureRect.new()
	rect.name = "Overlay"
	rect.texture = _look.texture("env/overlay.png")
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_TILE if _look.overlay_tiled else TextureRect.STRETCH_SCALE
	rect.modulate.a = _look.overlay_opacity
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	add_child(layer)
