class_name AimIndicator
extends Node3D
## 玩家瞄準跳斬時的提示（荒野亂鬥式）：
##   弧線：從角色身上拱起來、落到落點。形狀用 JumpSlash.preview_point 算，跟真的跳出去飛的路線一樣
##         （吃了「瞬發」就是貼地的低弧線）。起點在腳底，被自己的身體擋住，所以看起來是從頭頂冒出來。
##   落點圈：半透明填色圓＋邊，半徑就是這一下的攻擊圈（吃了「變大」跟著變大）。
##   射程圈：最遠跳得到多遠。平常很淡，落點被拉到最遠時才變明顯。
## 放不出來（冷卻中、復活無敵中）整組換成冷卻色。只讀角色的 JumpSlash 狀態來畫，不參與任何判定。

const ARC_SHADER := preload("res://shaders/aim_arc.gdshader")

const RANGE_HEIGHT := 0.04
const TARGET_HEIGHT := 0.06
## 弧線整條往上抬一點，落地那一端才不會跟地板搶深度。
const ARC_LIFT := 0.08
## 弧線取樣幾段。起跳那一下很陡，段數少會看得出折角。
const ARC_SEGMENTS := 64
## 真的軌跡在頂端停頓結束那一刻有個折角（水平突然加速、開始往下砸），畫的時候用 1-2-1 平均磨圓幾次。
## 起點、終點不動，最高點那段本來就平，幾乎不變（自動試玩會比對最高點）。
const ARC_SMOOTH_PASSES := 3
## 落點離自己這麼近就不畫弧線（原地跳，弧線會變成一根直直往上的線，只留落點圈）。
const ARC_MIN_LENGTH := 0.3
## 卡通模式的顏色（平塗模式用 FlatPalette：CREAM、WALL_LIGHT、INK）。
## 奶油白：在卡通的土色地板、平塗的陶土地板上都最亮最清楚，也不會跟角色色、書、問號箱的圈撞色。
const READY_COLOR := Color(1.0, 0.96, 0.86)
const COOLDOWN_COLOR := Color(0.55, 0.58, 0.65)
## 弧線兩側的深色描邊（卡通）：讓弧線經過草叢、亮色東西上面時也分得出來。
const CARTOON_EDGE_COLOR := Color(0.22, 0.13, 0.1)
const ARC_EDGE_ALPHA := 0.85
## 落點圈：邊、填色的透明度，邊的寬度（占半徑的比例）。
const TARGET_EDGE_ALPHA := 0.85
const TARGET_FILL_ALPHA := 0.28
const TARGET_RING_WIDTH := 0.05
## 射程圈：平常、落點被拉到最遠時的透明度，線寬（占半徑的比例）。
const RANGE_FAINT_ALPHA := 0.14
const RANGE_AT_LIMIT_ALPHA := 0.5
const RANGE_RING_WIDTH := 0.012
## 落點離射程上限不到這麼多，就算拉到最遠。
const RANGE_LIMIT_SLACK := 0.05

var _character: SlimeCharacter
var _cfg: GameConfig
var _range_ring: GroundRing
var _target_ring: GroundRing
var _arc: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _arc_material: ShaderMaterial


## 放得出來時弧線與落點圈的顏色（LandingMarker 自己的落點圈也用這個，放開前後才接得上）。
static func ready_color() -> Color:
	return FlatPalette.CREAM if Art.is_flat() else READY_COLOR


## 放不出來（冷卻中、復活無敵中）的顏色。
static func cooldown_color() -> Color:
	return FlatPalette.WALL_LIGHT if Art.is_flat() else COOLDOWN_COLOR


static func edge_color() -> Color:
	return FlatPalette.INK if Art.is_flat() else CARTOON_EDGE_COLOR


func setup(character: SlimeCharacter) -> void:
	_character = character


func _ready() -> void:
	assert(_character != null, "AimIndicator 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data

	_range_ring = GroundRing.new()
	_range_ring.name = "RangeRing"
	_range_ring.set_radius(_cfg.slash_max_range)
	_range_ring.set_ring_width(RANGE_RING_WIDTH)
	add_child(_range_ring)

	_target_ring = GroundRing.new()
	_target_ring.name = "TargetRing"
	_target_ring.set_radius(_cfg.slash_radius)
	_target_ring.set_ring_width(TARGET_RING_WIDTH)
	_target_ring.material.render_priority = 1
	add_child(_target_ring)

	_arc_material = ShaderMaterial.new()
	_arc_material.shader = ARC_SHADER
	# 畫在落點圈上面。
	_arc_material.render_priority = 3
	_arc_mesh = ImmediateMesh.new()
	_arc = MeshInstance3D.new()
	_arc.name = "AimArc"
	_arc.mesh = _arc_mesh
	_arc.material_override = _arc_material
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 頂點直接是世界座標；撐開的寬度是在 shader 裡加的，範圍外多留一點才不會被提早裁掉。
	_arc.top_level = true
	_arc.extra_cull_margin = 1.0
	add_child(_arc)
	_arc.global_transform = Transform3D.IDENTITY
	visible = false


func _process(_delta: float) -> void:
	var slash := _character.slash
	visible = slash.is_aiming and _character.is_alive()
	if not visible:
		return

	var color := ready_color() if _character.can_slash() else cooldown_color()
	var origin := _character.global_position
	var target := slash.aim_target

	_range_ring.global_position = Vector3(origin.x, RANGE_HEIGHT, origin.z)
	var at_limit := Vector2(target.x - origin.x, target.z - origin.z).length() >= _cfg.slash_max_range - RANGE_LIMIT_SLACK
	_range_ring.set_colors(Color(color, RANGE_AT_LIMIT_ALPHA if at_limit else RANGE_FAINT_ALPHA), Color(color, 0.0))

	_target_ring.global_position = Vector3(target.x, TARGET_HEIGHT, target.z)
	# 下一下的攻擊圈（「變大」、三連斬都會放大）。
	_target_ring.set_radius(slash.next_cast_radius())
	_target_ring.set_colors(Color(color, TARGET_EDGE_ALPHA), Color(color, TARGET_FILL_ALPHA))

	_arc_material.set_shader_parameter(&"core_color", color)
	_arc_material.set_shader_parameter(&"edge_color", Color(edge_color(), ARC_EDGE_ALPHA))
	_rebuild_arc(origin, target)


## 射程圈現在的透明度：平常 RANGE_FAINT_ALPHA，拉到最遠是 RANGE_AT_LIMIT_ALPHA（自動試玩用）。
func range_ring_alpha() -> float:
	var ring: Color = _range_ring.material.get_shader_parameter(&"ring_color")
	return ring.a


## 弧線現在有沒有畫出來，與它的最高點離地多高（自動試玩用）。
func arc_peak_height() -> float:
	if not _arc.visible:
		return 0.0
	return _arc_mesh.get_aabb().end.y - ARC_LIFT


func _rebuild_arc(origin: Vector3, target: Vector3) -> void:
	_arc_mesh.clear_surfaces()
	var flat_length := Vector2(target.x - origin.x, target.z - origin.z).length()
	_arc.visible = flat_length > ARC_MIN_LENGTH
	if not _arc.visible:
		return
	var start := Vector3(origin.x, 0.0, origin.z)
	var end := Vector3(target.x, 0.0, target.z)
	var points: Array[Vector3] = []
	for i in ARC_SEGMENTS + 1:
		var point := _character.slash.preview_point(start, end, float(i) / ARC_SEGMENTS)
		points.append(point + Vector3.UP * ARC_LIFT)
	var last := points.size() - 1
	for _pass in ARC_SMOOTH_PASSES:
		var smoothed := points.duplicate()
		for i in range(1, last):
			smoothed[i] = points[i - 1] * 0.25 + points[i] * 0.5 + points[i + 1] * 0.25
		points = smoothed
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var along := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
		for side: float in [-1.0, 1.0]:
			_arc_mesh.surface_set_normal(along)
			_arc_mesh.surface_set_uv(Vector2(side, float(i) / last))
			_arc_mesh.surface_add_vertex(points[i])
	_arc_mesh.surface_end()
