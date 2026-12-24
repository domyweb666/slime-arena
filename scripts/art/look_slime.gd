class_name LookSlime
extends RefCounted
## 史萊姆在三個新整體風格（水燈夜、木版畫、果凍玩具）的外觀資料：圖、身形、影子、自己腳下的標記、護盾。
## 「原本」沒有這份資料：current() 回傳 null，SlimeVisual、DropShadow 走原本的畫法。
## 數值照設計稿 .uiux/風格與結算-2026-12-24/battle.py；圖由 tools/art/looks/slime.py 從同一份稿子截出來，範圍（*_BOX）兩邊要一起改。
## 單位：設計稿的身體寬 100 單位、腳底在 0、往上是正；UNIT_RATIO 是 1 單位等於身體半徑的幾倍。

const BODY_SHADER := preload("res://shaders/slime_dome.gdshader")
const GHOST_SHADER := preload("res://shaders/slime_dome_ghost.gdshader")
const ACCESSORY_SHADER := preload("res://shaders/slime_dome_accessory.gdshader")
const BUBBLE_SHADER := preload("res://shaders/slime_dome_bubble.gdshader")
const SHADOW_SHADER := preload("res://shaders/slime_dome_shadow.gdshader")
const MARK_SHADER := preload("res://shaders/slime_dome_mark.gdshader")

const CHARACTER_DIR := "res://assets/looks/%s/characters/%s.png"
## 身體圖的檔名尾巴，順序跟 FlatPalette.SLIME_TONES 一樣（自己、紅、藍、黃）。
const BODY_NAMES: Array[String] = ["player", "red", "blue", "yellow"]
## 設計稿 0 顆是 0.8 倍、56 像素 1 公尺，半徑 0.6 → 身體寬約 1.43 公尺。
const UNIT_RATIO := 0.8 / 56.0 / 0.6
## 身體中心（翻滾的軸）、頭上配件最高的地方在腳上面幾單位。
const CENTER_HEIGHT := 39.5
const TOP_HEIGHT := 121.0
## 身體輪廓（lib.py 的 BODY）右半邊的兩段貝茲曲線，從頭頂到底。
const PROFILE_TOP: Array[Vector2] = [Vector2(0.0, 86.0), Vector2(29.0, 86.0), Vector2(53.0, 60.0), Vector2(50.0, 16.0)]
const PROFILE_BOTTOM: Array[Vector2] = [Vector2(50.0, 16.0), Vector2(49.0, -3.0), Vector2(35.0, -7.0), Vector2(0.0, -7.0)]
const PROFILE_TOP_STEPS := 9
const PROFILE_BOTTOM_STEPS := 6
const BODY_SEGMENTS := 28
## 配件的圖蓋住的範圍（x、y、寬、高，y 往下是正，跟 slime.py 一樣）。
const SPROUT_BOX := Rect2(-40.0, -122.0, 80.0, 50.0)
## 果凍每吃幾顆肚子裡多一塊、最多幾塊。
const JELLY_PER_PIECE := 5.0
const JELLY_PIECES := 6.0
## 護盾泡泡的半徑（單位）。
const BUBBLE_RADIUS := 68.0
## 小芽、王冠的繪製順序（護盾再加 1）：要比場上的小東西（LookFx.PROP_PRIORITY = 4）晚，身後的果凍才不會透到王冠上面。
const ACCESSORY_PRIORITY := 5
## 自己標記的板子比圈大多少（外面留給光暈）。
const MARK_ROOM := 1.25

var id := LookSkin.NIGHT
## 描邊：比身體寬幾倍、高幾倍、往右、往下歪幾單位。
var outline_scale := Vector2(1.05, 1.045)
var outline_offset := Vector2(0.0, 1.0)
var crown_box := Rect2(-40.0, -128.0, 80.0, 60.0)
var has_belly := true
var jelly_color := Color.WHITE
var jelly_shine := 1.0
var blush := Color(0.0, 0.0, 0.0, 0.0)
## 紅的那隻腮紅另外一個顏色（木版畫的腮紅跟紅身體同色，看不見）。
var blush_on_red := Color(0.0, 0.0, 0.0, 0.0)
var blush_center := Vector2(33.0, 21.0)
var blush_radius := Vector2(7.5, 4.4)
var hurt_color := Color("e8142a")
var flash_color := Color.WHITE
## 四隻的本色（光暈、影子裡透出來的顏色用），順序同 BODY_NAMES。
var hues: Array[Color] = []
## 影子：顏色、中心偏移與橢圓半徑（都是「腳底半徑」的幾倍）。
var shadow_color := Color.BLACK
var shadow_offset := Vector2.ZERO
var shadow_radius := Vector2.ONE
## 刻線幾條（史萊姆、其他東西），0 是實心橢圓。
var shadow_rows := 0.0
var prop_shadow_rows := 0.0
## 地面光暈：濃度、板子半徑（腳底半徑的幾倍）；沒有光暈是 0。
var halo_alpha := 0.0
var halo_radius := Vector2.ZERO
var tint_alpha := 0.0
var mark := {}
var bubble := {}

static var _looks: Dictionary[StringName, LookSlime] = {}
static var _textures: Dictionary[String, Texture2D] = {}
static var _meshes: Dictionary[String, Mesh] = {}


## 現在的風格；「原本」回傳 null。
static func current() -> LookSlime:
	var skin := Art.skin()
	if skin.is_classic():
		return null
	if not _looks.has(skin.id):
		var look := LookSlime.new()
		look.id = skin.id
		match skin.id:
			LookSkin.NIGHT:
				look._setup_night()
			LookSkin.WOOD:
				look._setup_wood()
			LookSkin.GUMMY:
				look._setup_gummy()
		_looks[skin.id] = look
	return _looks[skin.id]


## 對戰中途才會第一次畫到的著色器（EffectWarmup 用）。
static func warmup_shaders() -> Array[Shader]:
	return [GHOST_SHADER, BUBBLE_SHADER, ACCESSORY_SHADER, SHADOW_SHADER]


## 水燈夜：身體自己發光，影子深藍、地上一圈同色的光。
func _setup_night() -> void:
	crown_box = Rect2(-76.0, -144.0, 152.0, 96.0)
	jelly_color = Color("f4fff6", 0.6)
	hues = [Color("7be05a"), Color("ff6b70"), Color("5aaeff"), Color("ffc63e")]
	shadow_color = Color("070c26", 0.76)
	shadow_offset = Vector2(0.17, 0.24)
	shadow_radius = Vector2(1.02, 0.73)
	halo_alpha = 0.6
	halo_radius = Vector2(2.9, 2.4)
	mark = {
		"ring_color": Color("f6ffe0"), "ring_half": 0.065,
		"edge_color": Color("8fe04a"), "edge_half": 0.105,
		"glow_color": Color("d8ff9a", 0.5), "glow_half": 0.25,
		"fill_color": Color("d8ff9a", 0.2),
	}
	bubble = {
		"fill_color": Color("5aa0ff", 0.02), "glow_color": Color("5fc4ff", 0.4), "rim_color": Color("e6f6ff", 0.95),
		"ink_width": 0.0, "rim_width": 0.04, "glow_width": 0.38,
	}


## 木版畫：往右下歪的粗墨邊、一排刻線的影子，肚子裡沒有果凍。
func _setup_wood() -> void:
	var ink := Color("1b2238")
	outline_scale = Vector2(1.075, 1.06)
	outline_offset = Vector2(2.5, 3.0)
	has_belly = false
	blush = Color("db4b32", 0.75)
	blush_on_red = Color("f4a583", 0.75)
	blush_center = Vector2(32.0, 21.0)
	blush_radius = Vector2(7.0, 4.0)
	hurt_color = Color("c22a1c")
	flash_color = Color("fff6df")
	hues = [Color("8db33a"), Color("db4b32"), Color("3f78b0"), Color("efb935")]
	shadow_color = Color(ink, 0.66)
	shadow_offset = Vector2(0.52, 0.36)
	shadow_radius = Vector2(1.0, 0.7)
	shadow_rows = 7.0
	prop_shadow_rows = 5.0
	mark = {
		"ring_color": Color("f9efd8"), "ring_half": 0.08,
		"edge_color": ink, "edge_half": 0.145,
		"glow_color": Color(ink, 0.0), "glow_half": 0.2,
		"fill_color": Color("f2e4c4", 0.3),
	}
	bubble = {
		"fill_color": Color("a9cbdd", 0.05), "glow_color": Color("a9cbdd", 0.0), "rim_color": Color("f2e4c4", 1.0),
		"ink_color": ink, "ink_width": 0.055, "rim_width": 0.05,
	}


## 果凍玩具：透光的紫紅影子，中間帶身體的顏色。
func _setup_gummy() -> void:
	outline_scale = Vector2(1.045, 1.035)
	jelly_color = Color("d13cc6", 0.5)
	jelly_shine = 0.8
	blush = Color("ff4f7b", 0.42)
	blush_on_red = blush
	hurt_color = Color("e0103c")
	hues = [Color("7ed321"), Color("ff5470"), Color("3fa2ff"), Color("ffc31f")]
	shadow_color = Color("7a3e5c", 0.45)
	shadow_offset = Vector2(0.42, 0.36)
	shadow_radius = Vector2(1.06, 0.8)
	tint_alpha = 0.62
	mark = {
		"ring_color": Color.WHITE, "ring_half": 0.09,
		"edge_color": Color("3f9a1b"), "edge_half": 0.155,
		"glow_color": Color("3f9a1b", 0.0), "glow_half": 0.2,
		"fill_color": Color(1.0, 1.0, 1.0, 0.3),
	}
	bubble = {
		"fill_color": Color("8fe3ff", 0.03), "glow_color": Color("4fb8ff", 0.4), "rim_color": Color.WHITE,
		"ink_width": 0.0, "rim_width": 0.07, "glow_width": 0.35,
	}


## 這個角色色是第幾隻（順序同 FlatPalette.SLIME_TONES）；認不得就報錯、當成自己那隻。
func hue_index(body_color: Color) -> int:
	for i in FlatPalette.SLIME_TONES.size():
		var tone: Color = FlatPalette.SLIME_TONES[i][0]
		if tone.is_equal_approx(body_color):
			return i
	push_error("LookSlime：角色色 %s 找不到對應的身體圖（FlatPalette.SLIME_TONES），先用自己那隻的" % body_color.to_html(false))
	return 0


## characters/ 底下的圖（name 不含副檔名）。
func texture(name: String) -> Texture2D:
	var path := CHARACTER_DIR % [id, name]
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D
		assert(_textures[path] != null, "LookSlime：圖讀不到：%s" % path)
	return _textures[path]


## 身體的材質，每隻自己一份（ghost 是躲草的半透明版）。
func body_material(radius: float, hue: int, ghost: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER if ghost else BODY_SHADER
	material.set_shader_parameter(&"body_art", texture("body_" + BODY_NAMES[hue]))
	material.set_shader_parameter(&"face_art", texture("face_normal"))
	if has_belly:
		material.set_shader_parameter(&"belly_art", texture("belly"))
	material.set_shader_parameter(&"unit", radius * UNIT_RATIO)
	material.set_shader_parameter(&"center_height", CENTER_HEIGHT)
	material.set_shader_parameter(&"outline_shift", outline_offset.x)
	material.set_shader_parameter(&"jelly_color", jelly_color)
	material.set_shader_parameter(&"jelly_shine", jelly_shine)
	material.set_shader_parameter(&"blush_color", blush_on_red if hue == 1 else blush)
	material.set_shader_parameter(&"blush_center", blush_center)
	material.set_shader_parameter(&"blush_radius", blush_radius)
	material.set_shader_parameter(&"hurt_color", _as_vector(hurt_color))
	material.set_shader_parameter(&"flash_color", _as_vector(flash_color))
	return material


## 肚子裡露出幾塊果凍（可以是小數，一塊一塊淡進來）。
func jelly_pieces(jelly: int) -> float:
	return minf(floorf(jelly / JELLY_PER_PIECE), JELLY_PIECES) if has_belly else 0.0


## 著色器在 sRGB 裡混色，顏色直接當三個數字給，不要讓引擎轉成線性。
func _as_vector(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


## 身體連描邊的半寬（腳底半徑的幾倍），離牆要這麼遠才不會插進去。
func half_width_ratio() -> float:
	return (50.0 * outline_scale.x + outline_offset.x) * UNIT_RATIO


## 身體的網格：BODY 輪廓（含描邊外擴）繞直立軸轉一圈，原點在身體中心。
func body_mesh(radius: float) -> Mesh:
	var key := "body_%s_%.3f" % [id, radius]
	if _meshes.has(key):
		return _meshes[key]
	var unit := radius * UNIT_RATIO
	var rings: Array[Vector2] = []
	for i in PROFILE_TOP_STEPS + 1:
		rings.append(_bezier(PROFILE_TOP, float(i) / PROFILE_TOP_STEPS))
	for i in range(1, PROFILE_BOTTOM_STEPS + 1):
		rings.append(_bezier(PROFILE_BOTTOM, float(i) / PROFILE_BOTTOM_STEPS))
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for ring in rings:
		var wide := ring.x * outline_scale.x * unit
		var high := (ring.y * outline_scale.y - outline_offset.y - CENTER_HEIGHT) * unit
		for i in BODY_SEGMENTS:
			var angle := TAU * i / BODY_SEGMENTS
			var point := Vector3(sin(angle) * wide, high, cos(angle) * wide)
			points.append(point)
			normals.append(point.normalized())
	for row in rings.size() - 1:
		for i in BODY_SEGMENTS:
			var next := (i + 1) % BODY_SEGMENTS
			var a := row * BODY_SEGMENTS + i
			var b := row * BODY_SEGMENTS + next
			var c := a + BODY_SEGMENTS
			var d := b + BODY_SEGMENTS
			# 頭頂與底部中心那一圈縮成一點，少畫一半的三角形。Godot 的正面從外面看是順時針。
			if row > 0:
				indices.append_array([a, b, c])
			if row < rings.size() - 2:
				indices.append_array([b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


func _bezier(points: Array[Vector2], at: float) -> Vector2:
	return points[0].bezier_interpolate(points[1], points[2], points[3], at)


## 小芽、王冠的板子：位置照圖在設計稿的範圍，原點在身體中心。
func accessory_mesh(radius: float, crowned: bool) -> Mesh:
	var key := "acc_%s_%s_%.3f" % [id, crowned, radius]
	if not _meshes.has(key):
		var unit := radius * UNIT_RATIO
		var box := crown_box if crowned else SPROUT_BOX
		var middle := box.get_center()
		var quad := QuadMesh.new()
		quad.size = box.size * unit
		quad.center_offset = Vector3(middle.x, -middle.y - CENTER_HEIGHT, 0.0) * unit
		_meshes[key] = quad
	return _meshes[key]


func accessory_material(crowned: bool, opacity: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ACCESSORY_SHADER
	material.set_shader_parameter(&"picture", texture("acc_crown" if crowned else "acc_sprout"))
	material.set_shader_parameter(&"opacity", opacity)
	material.render_priority = ACCESSORY_PRIORITY
	return material


## 護盾泡泡：一片正對鏡頭的板子。
func bubble_mesh(radius: float) -> Mesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * BUBBLE_RADIUS * 2.0 * radius * UNIT_RATIO
	return quad


func bubble_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BUBBLE_SHADER
	for param: String in bubble:
		material.set_shader_parameter(param, bubble[param])
	material.render_priority = ACCESSORY_PRIORITY + 1
	return material


## 影子材質：body 是角色的第幾色（光暈、透光用），-1 是果凍、書這些東西的素影子。
func shadow_material(hue := -1) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADOW_SHADER
	material.set_shader_parameter(&"shadow_color", shadow_color)
	material.set_shader_parameter(&"hatch_rows", prop_shadow_rows if hue < 0 else shadow_rows)
	var plate := _shadow_plate(hue >= 0)
	material.set_shader_parameter(&"shadow_center", (shadow_offset - _plate_center(hue >= 0)) / plate)
	material.set_shader_parameter(&"shadow_radius", shadow_radius / plate)
	if hue >= 0:
		material.set_shader_parameter(&"halo_color", Color(hues[hue], halo_alpha))
		material.set_shader_parameter(&"tint_color", Color(hues[hue], tint_alpha))
		material.set_shader_parameter(&"tint_center", (shadow_offset * 1.12 - _plate_center(true)) / plate)
		material.set_shader_parameter(&"tint_radius", Vector2(0.7, 0.5) / plate)
	return material


## 影子的板子半徑（腳底半徑的幾倍）：有光暈就照光暈，沒有就比影子大一點（刻線的圓頭要有地方放）。
func _shadow_plate(on_slime: bool) -> Vector2:
	return halo_radius if on_slime and halo_alpha > 0.0 else shadow_radius * 1.12


func _plate_center(on_slime: bool) -> Vector2:
	return Vector2.ZERO if on_slime and halo_alpha > 0.0 else shadow_offset


## 把影子擺到腳底（shadow 的父節點原點在地面）。radius 是腳底半徑。
func place_shadow(shadow: Node3D, radius: float, height: float, on_slime: bool) -> void:
	var center := _plate_center(on_slime) * radius
	var plate := _shadow_plate(on_slime) * radius
	shadow.position = Vector3(center.x, height, center.y)
	shadow.rotation = Vector3.ZERO
	shadow.scale = Vector3(plate.x, 1.0, plate.y)


## 自己腳下的標記：把 GroundRing 的著色器換成這個風格的（一片畫完圓盤、外環、描邊、光）。
func dress_mark(ring: GroundRing) -> void:
	ring.material.shader = MARK_SHADER
	for param: String in mark:
		ring.material.set_shader_parameter(param, mark[param])
	ring.material.set_shader_parameter(&"ring_at", 1.0 / MARK_ROOM)
