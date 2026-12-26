class_name PlayerSkillVfx
extends EliteVfx
## 玩家招式的特效：旋風斬的劍光、盾前面那片光、矛後面的尾光。畫法跟菁英的共用（EliteVfx）。
## 每幀看招式現在的樣子重畫，自己不記時間，所以暫停、定格、被打斷都自動跟著。

const SPIN_STEPS := 32
const SPIN_TAIL := 3.6
## 擋下的那一刻盾面閃多久。
const BLOCK_FLASH := 0.22

var _skill: PlayerSkill
var _shot: SpearShot


static func make(skill: PlayerSkill, character: SlimeCharacter) -> PlayerSkillVfx:
	var vfx := PlayerSkillVfx.new()
	vfx._skill = skill
	vfx._character = character
	return vfx


static func make_trail(shot: SpearShot) -> PlayerSkillVfx:
	var vfx := PlayerSkillVfx.new()
	vfx._shot = shot
	return vfx


func _process(_delta: float) -> void:
	_draw.clear_surfaces()
	var trail := _shot != null and not _shot.is_stuck
	var spinning := _skill != null and _skill.id == "whirl" and _skill.phase in [PlayerSkill.Phase.ACTIVE, PlayerSkill.Phase.REST]
	var guarding := _skill != null and _skill.id == "shield" and _skill.is_casting()
	if not (trail or spinning or guarding):
		return
	_draw.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if trail:
		_draw_trail()
	elif spinning:
		_draw_spin()
	else:
		_draw_guard()
	_draw.surface_end()


func _draw_trail() -> void:
	var head := _shot.tip() + Vector3.UP * SpearShot.HEIGHT
	var long := minf(_shot.front, 3.2)
	for i in 4:
		var from := head - _shot.direction * long * i / 4.0
		_line(from, head - _shot.direction * long * (i + 1) / 4.0, 0.16 - i * 0.035, Color(IRON, 0.8 - i * 0.2))


func _draw_spin() -> void:
	var fade := 1.0
	if _skill.phase == PlayerSkill.Phase.REST:
		fade = 1.0 - clampf(_skill.phase_time / _skill.phase_length, 0.0, 1.0)
	var here := _character.global_position + Vector3.UP * 0.95
	var radius: float = _skill.data["radius"]
	var head := atan2(_character.facing.x, _character.facing.z) + (_skill.spin_angle() if fade >= 1.0 else TAU)
	var tail := minf(SPIN_TAIL, _skill.spin_angle() + PlayerSkill.WIND_BACK if fade >= 1.0 else SPIN_TAIL)
	for i in SPIN_STEPS:
		var strength := (1.0 - float(i) / SPIN_STEPS) * fade
		var a := head - tail * i / SPIN_STEPS
		var b := head - tail * (i + 1) / SPIN_STEPS
		_band(here, a, b, radius * 0.84, radius * 0.24, Color(IRON, 0.9 * strength))
		_band(here, a, b, radius * 0.58, radius * 0.16, Color(_character.body_color, 0.5 * strength))


## 弧形光帶的一小段：相鄰兩段共用同一條邊，接縫才不會露出來。half 是半寬。
func _band(center: Vector3, a: float, b: float, radius: float, half: float, color: Color) -> void:
	_quad(center + _out(a) * (radius - half), center + _out(a) * (radius + half), center + _out(b) * (radius + half), center + _out(b) * (radius - half), color)


func _draw_guard() -> void:
	var here := _character.global_position
	var bright := 1.0 if _skill.phase == PlayerSkill.Phase.WINDUP else 1.0 - clampf(_skill.since_release() / 0.2, 0.0, 1.0)
	var flash := clampf(1.0 - _skill.since_block / BLOCK_FLASH, 0.0, 1.0)
	# 撞出去時整片往前推。
	var far := 1.15 + 0.25 * flash + maxf(_skill.since_release(), 0.0) * 6.0
	var half := deg_to_rad(float(_skill.data["angle"]) * 0.5)
	for i in 10:
		var side := absf(i - 4.5) / 4.5
		var from := _character.facing.rotated(Vector3.UP, lerpf(-half, half, i / 10.0)) * far
		var to := _character.facing.rotated(Vector3.UP, lerpf(-half, half, (i + 1) / 10.0)) * far
		_guard_piece(here + from, here + to, side, bright, flash)


func _guard_piece(from: Vector3, to: Vector3, side: float, bright: float, flash: float) -> void:
	var alpha := (0.32 + flash * 0.6) * (1.0 - side) * bright
	var tint := GOLD.lerp(IRON, flash)
	_quad(from + Vector3.UP * 0.05, from + Vector3.UP * 1.7, to + Vector3.UP * 1.7, to + Vector3.UP * 0.05, Color(tint, alpha))
	_line(from + Vector3.UP * 0.1, to + Vector3.UP * 0.1, 0.05, Color(tint, (0.9 - side * 0.7) * bright))


func _out(angle: float) -> Vector3:
	return Vector3(sin(angle), 0.0, cos(angle))
