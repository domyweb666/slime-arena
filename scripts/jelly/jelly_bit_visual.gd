class_name JellyBitVisual
extends Node3D
## 一塊果凍的樣子：矮胖的圓角方塊，會微微晃，腳下有落影。amount 越多越大塊。
## 畫法跟史萊姆身體同一套（slime.gdshader 的平塗三階＋描邊），所以顏色、光向、描邊粗細都一致。
## 效能：形狀全場一份；材質一種顏色一份（自然長的一種、四隻史萊姆各一種）；晃動只改節點縮放，不動材質。

const SLIME_SHADER := preload("res://shaders/slime.gdshader")
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")

## 一顆的那種多寬（公尺）；顆數多就照體積放大（三次方根），最多放大到幾倍。高是寬的幾成。
const WIDTH := 0.6
const MAX_SIZE_SCALE := 1.9
const HEIGHT_RATIO := 0.62
## 外框幾個螢幕像素（720p）：東西小，比史萊姆的 3 像素細一點。卡通畫風用公尺算。
const OUTLINE_PIXELS := 2.5
const CARTOON_OUTLINE := 0.035
## 圓角方塊：數字越小越方（1 = 球）。底比頂寬多少。
const SQUARENESS := 0.62
const TAPER := 0.14
const RINGS := 8
const SEGMENTS := 16
## 右邊那一面暗一階、朝鏡頭的正面留本色（見 slime_body 的 flat_dark_below）。
const DARK_BELOW := -0.36
## 自然長的果凍三階（AAP-64：青綠本色、249fde、a6fcdb）。
const JELLY_TONES: Array[Color] = [FlatPalette.JELLY, Color("249fde"), Color("a6fcdb")]
const COLOR_TOLERANCE := 0.01

## 冒出來長到原大的時間；平常晃的幅度與快慢；飛在空中拉長多少。
const APPEAR_TIME := 0.18
const IDLE_WOBBLE := 0.045
const IDLE_SPEED := 4.2
const FLY_STRETCH := 1.18
## 落地壓到多扁，與回彈的彈簧（硬度、阻尼）。
const LAND_SQUASH := 0.45
const SPRING_STIFFNESS := 420.0
const SPRING_DAMPING := 11.0
const SPRING_STEP := 1.0 / 120.0
## 落影：半徑是寬的幾成、朝右下多伸出去寬的幾成。
const SHADOW_RADIUS_RATIO := 0.56
const SHADOW_REACH_RATIO := 0.45
## 新整體風格的板子在畫面上最多歪幾弧度。
const LOOK_TILT := 0.24

static var _mesh: ArrayMesh
## 顏色 → 材質；畫風切換（F2 重載場景）時整批重建。
static var _materials: Dictionary[Color, ShaderMaterial] = {}
static var _materials_flat := false

var _body: MeshInstance3D
var _shadow: MeshInstance3D
var _width := WIDTH
var _clock := 0.0
var _appear := 0.0
var _stretch := 1.0
var _stretch_velocity := 0.0


func setup(amount: int, tint: Color) -> void:
	_width = WIDTH * minf(pow(float(amount), 1.0 / 3.0), MAX_SIZE_SCALE)
	_clock = randf() * TAU
	var look := LookFx.current()
	if look != null:
		_setup_look(look)
		return
	_shadow = DropShadow.create(_width * SHADOW_RADIUS_RATIO, _width * SHADOW_REACH_RATIO)
	add_child(_shadow)
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _shared_mesh()
	_body.material_override = _material_for(tint)
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 每塊轉一點點不同的角度，一地果凍才不會像排隊。
	_body.rotation.y = randf_range(-0.35, 0.35)
	add_child(_body)
	_apply()


## 新整體風格：一張正對鏡頭的板子（設計稿的果凍），冒出來、晃、拉長、落地壓扁照舊改縮放。噴出來的也是同一種果凍色。
func _setup_look(look: LookFx) -> void:
	_shadow = look.make_gem_shadow(_width)
	add_child(_shadow)
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = look.gem_mesh()
	_body.material_override = look.gem_material()
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.rotation.y = randf_range(-LOOK_TILT, LOOK_TILT)
	add_child(_body)
	_apply()


## 被吃掉、往人身上吸的那一塊用（JellyGulp）：直接是原大，沒有落影。
func show_in_air() -> void:
	_appear = 1.0
	_shadow.hide()
	_apply()


func on_land() -> void:
	_appear = 1.0
	_stretch = LAND_SQUASH
	_stretch_velocity = 0.0


func _process(delta: float) -> void:
	_clock += delta
	_appear = minf(_appear + delta / APPEAR_TIME, 1.0)
	# 離地就是還在飛（JellyBit 每幀寫 position.y）。
	var target := FLY_STRETCH if position.y > 0.01 else 1.0 + sin(_clock * IDLE_SPEED) * IDLE_WOBBLE
	var steps := clampi(ceili(delta / SPRING_STEP), 1, 12)
	var step := minf(delta / steps, SPRING_STEP)
	for i in steps:
		_stretch_velocity += (target - _stretch) * SPRING_STIFFNESS * step
		_stretch_velocity *= exp(-SPRING_DAMPING * step)
		_stretch += _stretch_velocity * step
	_apply()


func _apply() -> void:
	var size := _width * maxf(_appear, 0.05)
	var tall := clampf(_stretch, 0.3, 1.6)
	var wide := size / sqrt(tall)
	_body.scale = Vector3(wide, size * tall, wide)
	# 影子留在地上，不跟著飛起來。
	_shadow.position.y = DropShadow.HEIGHT - position.y


static func _material_for(tint: Color) -> ShaderMaterial:
	var flat := Art.is_flat()
	if _materials_flat != flat:
		_materials.clear()
		_materials_flat = flat
	if _materials.has(tint):
		return _materials[tint]
	var outline := ShaderMaterial.new()
	if flat:
		outline.shader = FLAT_OUTLINE_SHADER
		outline.set_shader_parameter(&"pixels_720", OUTLINE_PIXELS)
	else:
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter(&"thickness", CARTOON_OUTLINE / WIDTH)
	var material := ShaderMaterial.new()
	material.shader = SLIME_SHADER
	material.set_shader_parameter(&"albedo", tint)
	material.next_pass = outline
	if flat:
		var tones := _tones_of(tint)
		material.set_shader_parameter(&"flat_style", true)
		material.set_shader_parameter(&"flat_base", tones[0])
		material.set_shader_parameter(&"flat_dark", tones[1])
		material.set_shader_parameter(&"flat_light", tones[2])
		material.set_shader_parameter(&"flat_dark_below", DARK_BELOW)
	_materials[tint] = material
	ShaderKeeper.keep("jelly_bit/%s" % ("flat" if flat else "cartoon"), material)
	return material


## 三階顏色：自然長的用 JELLY_TONES，噴出來的用那隻史萊姆的三階。
static func _tones_of(tint: Color) -> Array:
	var sets: Array[Array] = [JELLY_TONES]
	sets.append_array(FlatPalette.SLIME_TONES)
	for tones in sets:
		var base: Color = tones[0]
		if maxf(maxf(absf(base.r - tint.r), absf(base.g - tint.g)), absf(base.b - tint.b)) <= COLOR_TOLERANCE:
			return tones
	push_error("JellyBitVisual：顏色 %s 在色票裡找不到，先用推算的三階頂著" % tint.to_html(false))
	return [tint, tint.darkened(0.38), tint.lerp(Color.WHITE, 0.45)]


## 圓角方塊：寬 1、高 HEIGHT_RATIO、底在原點，底比頂寬一點。
static func _shared_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for ring in RINGS + 1:
		var up := lerpf(-PI * 0.5, PI * 0.5, float(ring) / RINGS)
		for segment in SEGMENTS + 1:
			var around := TAU * float(segment) / SEGMENTS
			var level := _bend(sin(up), SQUARENESS)
			var girth := _bend(cos(up), SQUARENESS) * (1.0 - TAPER * level)
			vertices.append(Vector3(
				_bend(cos(around), SQUARENESS) * girth * 0.5,
				(level + 1.0) * 0.5 * HEIGHT_RATIO,
				_bend(sin(around), SQUARENESS) * girth * 0.5,
			))
			var side := _bend(cos(up), 2.0 - SQUARENESS)
			normals.append(Vector3(
				_bend(cos(around), 2.0 - SQUARENESS) * side,
				_bend(sin(up), 2.0 - SQUARENESS) / HEIGHT_RATIO,
				_bend(sin(around), 2.0 - SQUARENESS) * side,
			).normalized())
	# Godot 的正面是從外面看順時針。
	for ring in RINGS:
		for segment in SEGMENTS:
			var low := ring * (SEGMENTS + 1) + segment
			var high := low + SEGMENTS + 1
			indices.append_array([low, low + 1, high, low + 1, high + 1, high])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh


## 保留正負號的次方：把圓往方的推。
static func _bend(value: float, power: float) -> float:
	return signf(value) * pow(absf(value), power)
