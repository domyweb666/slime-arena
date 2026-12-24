class_name LookFx
extends RefCounted
## 場上的東西與特效在三個新整體風格（水燈夜、木版畫、果凍玩具）的外觀資料：果凍、書、問號箱、圓圈、拖尾、特效的顏色。
## 「原本」沒有這份資料：current() 回傳 null，各檔走原本的畫法；tint() 原樣回傳。
## 數值照設計稿 .uiux/風格與結算-2026-12-24/battle.py（56 像素 = 1 公尺）；圖由 tools/art/looks/draw_look_fx.py 從同一份稿子截出來。

const BILLBOARD_SHADER := preload("res://shaders/look_billboard.gdshader")
const RING_SHADER := preload("res://shaders/ring_look.gdshader")
const TRAIL_SHADER := preload("res://shaders/trail_look.gdshader")

const PICTURE_PATH := "res://assets/looks/%s/%s.png"
const UNIT := 1.0 / 56.0
## 誰畫在誰上面：地上的圈 1～3、拖尾、果凍與書、面向鏡頭的特效（命中、煙）。
const TRAIL_PRIORITY := 3
const PROP_PRIORITY := 4
const VFX_PRIORITY := 5
## 果凍在稿子上再放大一點點。
const GEM_SCALE := 1.05
## 命中的火花往鏡頭挪多少（公尺），整顆星才不會有一半埋在被打的人身體裡。
const HIT_LIFT := 0.9
## 技能書依種類的圖。
const BOOK_NAMES := {
	SkillBook.Type.INSTANT: "instant",
	SkillBook.Type.DOUBLE: "double",
	SkillBook.Type.SHOCK: "shock",
	SkillBook.Type.LETHAL: "lethal",
	SkillBook.Type.CHAIN: "chain",
}
## 書、問號箱浮在離地多高、上下飄多少、左右歪多少（弧度）。
const CUBE_HEIGHT := 0.62
const CUBE_BOB := 0.07
const CUBE_SWAY := 0.07
const CUBE_SHADOW_RADIUS := 0.5

var id := LookSkin.NIGHT
## 四隻的本色、暗面、亮面，順序同 FlatPalette.SLIME_TONES（自己、紅、藍、黃）。
var hues: Array[Array] = []
var ink := Color.BLACK
var cream := Color.WHITE
## FlatPalette 的顏色 → 這個風格的顏色（碎片、圈、閃光……全部在這裡換）。
var tones: Dictionary[Color, Color] = {}
var book_colors := {}
var item_colors := {}
var box_color := Color.WHITE

## 果凍的圖一張多大（單位）、底部中心對到圖上哪裡。影子的顏色。
var gem_canvas := 48.0
var gem_pivot := Vector2(24.0, 33.0)
var gem_shadow := Color(0.0, 0.0, 0.0, 0.0)
## 書、問號箱的圖一張多大（單位）。
var cube_canvas := 76.0

## 圓圈的樣子（ring_look.gdshader 的參數）。
var aim := {}
var aim_blocked := {}
var danger := {}
var shadow := {}
## 東西的影子往哪偏（公尺）。
var shadow_offset := Vector2.ZERO
## 腳下小圈（書、問號箱、地雷）的線寬與填色深淺；底下墊的那圈多寬（0 = 不墊）。
var marker_line := 0.05
var marker_fill := 0.1
var marker_edge := 0.0
var marker_glow := 0.0

## 拖尾：畫法編號（trail_look.gdshader 的 kind）、多寬（公尺）、尾巴剩幾成寬、尾巴會不會變淡。
var trail_kind := 0
var trail_width := 1.0
var trail_tail := 0.3
var trail_fades := true
## 拖尾留得比原本久幾倍（設計稿的弧線拉得很長；只有畫面，跳斬本身不變）。
var trail_life_scale := 1.6
## 擊殺閃一下用不用撕開的硬邊。
var flash_hard_edge := false
## 命中落地時裡面那圈奶油色要不要畫（木版畫已經有墨線、煙團、紅線，再一圈就糊成一團）。
var hit_inner_ring := true

var _jelly_icon: Texture2D

static var _looks: Dictionary[StringName, LookFx] = {}
## 風格／圖名 → 材質（同一種東西全場共用）。
static var _materials: Dictionary[String, ShaderMaterial] = {}
static var _gem_meshes: Dictionary[StringName, QuadMesh] = {}
static var _gem_shadow_materials: Dictionary[StringName, ShaderMaterial] = {}


## 現在的風格；「原本」回傳 null。
static func current() -> LookFx:
	var which := Art.skin().id
	if which == LookSkin.CLASSIC:
		return null
	if not _looks.has(which):
		var look := LookFx.new()
		look.id = which
		match which:
			LookSkin.NIGHT:
				look._setup_night()
			LookSkin.WOOD:
				look._setup_wood()
			LookSkin.GUMMY:
				look._setup_gummy()
		look._setup_tones()
		_looks[which] = look
	return _looks[which]


## FlatPalette 的顏色換成現在風格的（透明度照原本）；「原本」、或表裡沒有的顏色原樣回傳。
static func tint(color: Color) -> Color:
	var look := current()
	if look == null:
		return color
	var solid := Color(color, 1.0)
	return Color(look.tones[solid], color.a) if look.tones.has(solid) else color


## 對戰中途才會出現的著色器（EffectWarmup 開場先編好）。
static func warmup_shaders() -> Array[Shader]:
	return [BILLBOARD_SHADER, RING_SHADER, TRAIL_SHADER]


## 對戰中途才會出現的圖（果凍開場就在，書與問號箱先讀好）。
func warmup_props() -> void:
	for type: SkillBook.Type in SkillBook.all_types():
		book_material(type)
	box_material()


# ---------- 東西 ----------

## 這隻史萊姆的三階（本色、暗面、亮面）。找不到就用自己的綠。
func hue(body_color: Color) -> Array:
	for i in FlatPalette.SLIME_TONES.size():
		var base: Color = FlatPalette.SLIME_TONES[i][0]
		if base.is_equal_approx(body_color):
			return hues[i]
	return hues[0]


## 白色的序列圖要乘上誰的顏色（manifest 的 tint）：light 亮面、glow 亮面往本色靠、body 本色。沒給是誰就用奶油色。
func owner_tint(kind: String, owner: Color) -> Color:
	if owner.a <= 0.0:
		return cream
	var tone := hue(owner)
	match kind:
		"light":
			return (tone[2] as Color).lerp(Color.WHITE, 0.25)
		"glow":
			return (tone[2] as Color).lerp(tone[0], 0.55)
		"body":
			return tone[0]
	push_error("LookFx：不認得的染色方式：%s" % kind)
	return Color.WHITE


func gem_material() -> ShaderMaterial:
	return _picture_material("props/jelly", 0.0)


## 果凍的板子：寬 1 對到 JellyBitVisual.WIDTH 那麼寬的果凍，原點在底部中心。
func gem_mesh() -> QuadMesh:
	if not _gem_meshes.has(id):
		_gem_meshes[id] = _picture_quad(gem_canvas * UNIT * GEM_SCALE / JellyBitVisual.WIDTH, gem_pivot / gem_canvas)
	return _gem_meshes[id]


## 果凍腳下那片小影子（全場共用材質）。
func make_gem_shadow(width: float) -> MeshInstance3D:
	if not _gem_shadow_materials.has(id):
		var material := ShaderMaterial.new()
		material.shader = GroundRing.RING_SHADER
		material.set_shader_parameter(&"ring_width", 0.0)
		material.set_shader_parameter(&"ring_color", Color(gem_shadow, 0.0))
		material.set_shader_parameter(&"fill_color", gem_shadow)
		_gem_shadow_materials[id] = material
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0
	var node := MeshInstance3D.new()
	node.name = "GemShadow"
	node.mesh = plane
	node.material_override = _gem_shadow_materials[id]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(width * 0.56, 1.0, width * 0.3)
	node.position = Vector3(width * 0.2, DropShadow.HEIGHT, width * 0.16)
	return node


func jelly_icon() -> Texture2D:
	# 要留著不放：_draw 只記得圖的編號，圖一被收掉就變白方塊。
	if _jelly_icon == null:
		_jelly_icon = load(PICTURE_PATH % [id, "ui/jelly_icon"]) as Texture2D
	return _jelly_icon


func book_material(type: SkillBook.Type) -> ShaderMaterial:
	return _picture_material("props/book_cube_" + String(BOOK_NAMES[type]), CUBE_HEIGHT / 0.57)


func box_material() -> ShaderMaterial:
	return _picture_material("props/item_cube", CUBE_HEIGHT / 0.57)


## 書、問號箱：正對鏡頭的一張立方體。
func make_cube(material: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Cube"
	node.mesh = _picture_quad(cube_canvas * UNIT, Vector2.ONE * 0.5)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## 書、問號箱飄在半空的樣子（每幀呼叫）：holder 是裝板子的節點，它繞直立軸轉幾度，板子就在畫面上歪幾度。
static func float_cube(holder: Node3D, clock: float, speed: float) -> void:
	holder.position.y = CUBE_HEIGHT + sin(clock * speed) * CUBE_BOB
	holder.rotation.y = sin(clock * speed * 0.6) * CUBE_SWAY


## 東西腳下的影子（跟敵人落點中間那塊同一種畫法）。
func make_shadow(radius: float) -> GroundRing:
	var ring := GroundRing.new()
	ring.name = "Shadow"
	ring.use_look(&"shadow", shadow)
	ring.set_radius(radius)
	ring.position = Vector3(shadow_offset.x, DropShadow.HEIGHT, shadow_offset.y)
	return ring


func _picture_material(picture: String, clearance: float) -> ShaderMaterial:
	var key := "%s/%s" % [id, picture]
	if not _materials.has(key):
		var texture := load(PICTURE_PATH % [id, picture]) as Texture2D
		assert(texture != null, "LookFx：圖讀不到：%s" % key)
		var material := ShaderMaterial.new()
		material.shader = BILLBOARD_SHADER
		material.set_shader_parameter(&"picture", texture)
		material.set_shader_parameter(&"clearance", clearance)
		material.render_priority = PROP_PRIORITY
		_materials[key] = material
	return _materials[key]


## 一張正方形的板子，pivot（0～1，從左上算）對到節點原點。
func _picture_quad(side: float, pivot: Vector2) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * side
	quad.center_offset = Vector3((0.5 - pivot.x) * side, (pivot.y - 0.5) * side, 0.0)
	# 著色器會把板子轉正，原本的範圍不準，放寬一點免得在畫面邊緣被提早剔除。
	quad.custom_aabb = AABB(Vector3.ONE * -side, Vector3.ONE * side * 2.0)
	return quad


# ---------- 地上的圓圈 ----------

## 自己的瞄準圈與落點圈。
func style_aim(ring: GroundRing, ready: bool) -> void:
	ring.use_look(&"aim" if ready else &"aim_blocked", aim if ready else aim_blocked)


## 敵人會砸到的範圍，與中間越來越大的影子。
func style_danger(ring: GroundRing) -> void:
	ring.use_look(&"danger", danger)


func style_danger_shadow(ring: GroundRing) -> void:
	ring.use_look(&"shadow", shadow)


## 書、問號箱、地雷腳下的小圈：淡淡一條同色的線，不搶東西本身。dash 是虛線一段加一個空格多長（0 = 實線）。
func style_marker(ring: GroundRing, color: Color, dash: float, strength := 1.0) -> void:
	ring.use_look(&"marker", {
		&"line_color": Color(color, 0.6 * strength),
		&"line_width": marker_line,
		&"edge_color": Color(ink, 0.45 * strength if marker_edge > 0.0 else 0.0),
		&"edge_width": marker_edge,
		&"glow_color": Color(color, marker_glow * strength),
		&"glow_width": 0.14,
		&"fill_color": Color(color, marker_fill * strength),
		&"dash": dash,
	})


# ---------- 拖尾 ----------

func make_trail_material(body_color: Color) -> ShaderMaterial:
	var tone := hue(body_color)
	var material := ShaderMaterial.new()
	material.shader = TRAIL_SHADER
	material.set_shader_parameter(&"kind", trail_kind)
	material.set_shader_parameter(&"body_color", tone[0])
	material.set_shader_parameter(&"light_color", tone[2])
	material.set_shader_parameter(&"line_color", ink if id == LookSkin.WOOD else Color.WHITE)
	material.render_priority = TRAIL_PRIORITY
	return material


# ---------- 三個風格的數值 ----------

func _setup_night() -> void:
	hues = [
		[Color("7be05a"), Color("1f8a4c"), Color("e9ffb0")], [Color("ff6b70"), Color("a8204a"), Color("ffd0b8")],
		[Color("5aaeff"), Color("2450b8"), Color("cdebff")], [Color("ffc63e"), Color("c96a14"), Color("fff3b0")],
	]
	ink = Color("0b1330")
	cream = Color("fff3c4")
	_set_accents("ffb24d", "ff3558", "f0365e", "ff7bc8", "8f7bf5", "2fe3d0", "8a6aa6", "2e7f74")
	_set_books("ff8a3c", "3fa7f5", "f2c230", "f0365e", "ff7bc8")
	_set_items("8f7bf5", "4a9cf0", "a45bff", "ff6b84", "ff7bd6")
	box_color = Color("a796ff")
	gem_canvas = 96.0
	gem_pivot = Vector2(48.0, 54.0)
	gem_shadow = Color("070c26", 0.35)
	cube_canvas = 168.0
	aim = {
		&"line_color": Color("f6ffe0"), &"line_width": 0.09,
		&"glow_color": Color("d8ff9a", 0.62), &"glow_width": 0.24, &"fill_color": Color("d8ff9a", 0.07),
	}
	aim_blocked = {
		&"line_color": Color("aebcf2", 0.8), &"line_width": 0.055, &"dash": 0.5,
		&"glow_color": Color("8ea2ec", 0.2), &"glow_width": 0.16, &"fill_color": Color("8ea2ec", 0.0),
	}
	danger = {
		&"fill_color": Color("ff2f52", 0.43), &"line_color": Color("ff8a95"), &"line_width": 0.1,
		&"glow_color": Color("ff3558", 0.5), &"glow_width": 0.24,
	}
	shadow = {&"fill_color": Color("070c26", 0.55), &"line_color": Color(0.0, 0.0, 0.0, 0.0)}
	shadow_offset = Vector2(0.12, 0.16)
	marker_line = 0.04
	marker_fill = 0.06
	marker_glow = 0.18
	trail_kind = 0
	trail_width = 1.5
	trail_tail = 0.4


func _setup_wood() -> void:
	hues = [
		[Color("8db33a"), Color("54752a"), Color("d3de8c")], [Color("db4b32"), Color("93261f"), Color("f4a583")],
		[Color("3f78b0"), Color("1f4478"), Color("a9cbdd")], [Color("efb935"), Color("b9781c"), Color("fbe59b")],
	]
	ink = Color("1b2238")
	cream = Color("f2e4c4")
	_set_accents("efb935", "db4b32", "b3301f", "b5566a", "7d5590", "35a79b", "c99b5a", "6c9440")
	_set_books("c6503a", "3f78b0", "7d5590", "4a5270", "6c9440")
	_set_items("24508b", "c98a1c", "7d5590", "c6503a", "7d5590")
	box_color = Color("efb935")
	gem_shadow = Color(ink, 0.4)
	aim = {
		&"edge_color": ink, &"edge_width": 0.196, &"line_color": cream, &"line_width": 0.107,
	}
	aim_blocked = {
		&"edge_color": Color(ink, 0.75), &"edge_width": 0.13, &"line_color": Color("b9a986"), &"line_width": 0.055, &"dash": 0.55,
	}
	danger = {
		&"fill_color": Color("db4b32", 0.45), &"line_color": Color("b3301f"), &"line_width": 0.11,
		# 紅圈壓在場中央的紅色圖樣上也要看得到：底下墊一圈奶油色。
		&"edge_color": Color(cream, 0.85), &"edge_width": 0.22,
		&"spokes": 18.0, &"spoke_color": Color("b3301f"), &"spoke_width": 0.075,
	}
	shadow = {&"fill_color": Color(ink, 0.55), &"hatch": 0.125, &"line_color": Color(0.0, 0.0, 0.0, 0.0)}
	shadow_offset = Vector2(0.36, 0.26)
	marker_line = 0.045
	marker_fill = 0.1
	marker_edge = 0.09
	trail_kind = 1
	trail_width = 0.72
	trail_tail = 0.62
	trail_fades = false
	flash_hard_edge = true
	hit_inner_ring = false


func _setup_gummy() -> void:
	hues = [
		[Color("7ed321"), Color("3f9a1b"), Color("e6ff9e")], [Color("ff5470"), Color("c41e4e"), Color("ffc2c0")],
		[Color("3fa2ff"), Color("1c5fcc"), Color("c3ebff")], [Color("ffc31f"), Color("e07f0a"), Color("fff2a0")],
	]
	ink = Color("3a2a5c")
	cream = Color("ffffff")
	_set_accents("ff9d1e", "f0193f", "de2f52", "ff6fc0", "8e55f0", "e05bd8", "ffd9a0", "4cbb47")
	_set_books("8e55f0", "ff9d1e", "3fa2ff", "ff5470", "2dc58e")
	_set_items("7d45e0", "ff9d1e", "8e55f0", "ff5470", "ff6fc0")
	box_color = Color("ffb01f")
	gem_shadow = Color("a02b8c", 0.32)
	aim = {
		&"edge_color": Color("3f9a1b"), &"edge_width": 0.232, &"line_color": Color.WHITE, &"line_width": 0.125,
	}
	aim_blocked = {
		&"edge_color": Color("8a78ae", 0.8), &"edge_width": 0.14, &"line_color": Color("efe8ff"), &"line_width": 0.065, &"dash": 0.5,
	}
	danger = {
		&"fill_color": Color("ff2b4e", 0.4), &"line_color": Color("f0193f"), &"line_width": 0.14,
		&"inner_color": Color(1.0, 1.0, 1.0, 0.8), &"inner_width": 0.06,
	}
	shadow = {&"fill_color": Color("7a3e5c", 0.42), &"line_color": Color(0.0, 0.0, 0.0, 0.0)}
	shadow_offset = Vector2(0.3, 0.26)
	marker_line = 0.06
	marker_fill = 0.12
	trail_kind = 2
	trail_width = 0.82
	trail_tail = 0.5
	trail_fades = false


func _set_accents(
	amber: String, red: String, crimson: String, pink: String, purple: String, jelly: String, board: String, leaf: String
) -> void:
	tones = {
		FlatPalette.INK: ink,
		FlatPalette.CREAM: cream,
		FlatPalette.AMBER: Color(amber),
		FlatPalette.FX_RED: Color(red),
		FlatPalette.CRIMSON: Color(crimson),
		FlatPalette.PINK: Color(pink),
		FlatPalette.PURPLE: Color(purple),
		FlatPalette.JELLY: Color(jelly),
		FlatPalette.WALL: Color(board),
		FlatPalette.GRASS_BLOCK: Color(leaf),
	}


## 四隻的本色也換成這個風格的（身體爆開、噴出來的碎片）。
func _setup_tones() -> void:
	for i in FlatPalette.SLIME_TONES.size():
		tones[FlatPalette.SLIME_TONES[i][0]] = hues[i][0]


func _set_books(instant: String, double: String, shock: String, lethal: String, chain: String) -> void:
	book_colors = {
		SkillBook.Type.INSTANT: Color(instant), SkillBook.Type.DOUBLE: Color(double), SkillBook.Type.SHOCK: Color(shock),
		SkillBook.Type.LETHAL: Color(lethal), SkillBook.Type.CHAIN: Color(chain),
	}


func _set_items(shield: String, spring: String, mine: String, quake: String, grow: String) -> void:
	item_colors = {
		PowerItem.Type.SHIELD: Color(shield), PowerItem.Type.SPRING: Color(spring), PowerItem.Type.MINE: Color(mine),
		PowerItem.Type.QUAKE: Color(quake), PowerItem.Type.GROW: Color(grow),
	}
