class_name AimIndicator
extends Node3D
## 玩家瞄準時地上的提示：最遠射程圈、預計落點的攻擊圈、連過去的一條線。
## 只讀角色的 JumpSlash 狀態來畫，不參與任何判定。

const RANGE_HEIGHT := 0.04
const LINE_HEIGHT := 0.05
const TARGET_HEIGHT := 0.06
const LINE_WIDTH := 0.14
const READY_COLOR := Color(1.0, 1.0, 1.0)
const COOLDOWN_COLOR := Color(0.55, 0.58, 0.65)

var _character: SlimeCharacter
var _cfg: GameConfig
var _range_ring: GroundRing
var _target_ring: GroundRing
var _line: MeshInstance3D
var _line_material: StandardMaterial3D


func setup(character: SlimeCharacter) -> void:
	_character = character


func _ready() -> void:
	assert(_character != null, "AimIndicator 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data

	_range_ring = GroundRing.new()
	_range_ring.name = "RangeRing"
	_range_ring.set_radius(_cfg.slash_max_range)
	_range_ring.set_ring_width(0.016)
	_range_ring.set_dashes(48.0)
	add_child(_range_ring)

	_target_ring = GroundRing.new()
	_target_ring.name = "TargetRing"
	_target_ring.set_radius(_cfg.slash_radius)
	_target_ring.set_ring_width(0.08)
	_target_ring.material.render_priority = 1
	add_child(_target_ring)

	_line_material = StandardMaterial3D.new()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var line_mesh := PlaneMesh.new()
	line_mesh.size = Vector2(LINE_WIDTH, 1.0)
	_line = MeshInstance3D.new()
	_line.name = "AimLine"
	_line.mesh = line_mesh
	_line.material_override = _line_material
	add_child(_line)
	visible = false


func _process(_delta: float) -> void:
	var slash := _character.slash
	visible = slash.is_aiming and _character.is_alive()
	if not visible:
		return

	# 放不出來（冷卻中、復活無敵中）就畫成灰色。
	var color := READY_COLOR if _character.can_slash() else COOLDOWN_COLOR
	var origin := _character.global_position
	var target := slash.aim_target

	_range_ring.global_position = Vector3(origin.x, RANGE_HEIGHT, origin.z)
	_range_ring.set_colors(Color(color, 0.55), Color(color, 0.0))

	_target_ring.global_position = Vector3(target.x, TARGET_HEIGHT, target.z)
	# 吃了「變大」攻擊圈會跟著變大。
	_target_ring.set_radius(_character.slash_radius())
	_target_ring.set_colors(Color(color, 0.95), Color(color, 0.22))

	var offset := target - origin
	offset.y = 0.0
	var length := offset.length()
	_line.visible = length > 0.1
	if _line.visible:
		var middle := origin + offset * 0.5
		_line.global_position = Vector3(middle.x, LINE_HEIGHT, middle.z)
		_line.rotation.y = atan2(offset.x, offset.z)
		_line.scale = Vector3(1.0, 1.0, length)
		_line_material.albedo_color = Color(color, 0.4)
