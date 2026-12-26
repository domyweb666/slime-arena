class_name LooseArmor
extends Node3D
## 被打飛的一件盔甲（頭盔、肩甲、護甲）：自己算拋物線、在沙地上彈跳滾動，只有外觀，碰不到任何角色。
## 由主人每幀呼叫 step()，所以慢動作、暫停、受擊停頓都跟著主人：先是 GladiatorVisual，復活後交給留在原地的屍體（LeftCorpse）。
## 數值在 resources/ragdoll_config.tres 的「盔甲被打飛」。

## 彈起來的速度低於這個（公尺／秒）就不再彈，改成在地上滑、慢慢躺平。
const MIN_BOUNCE := 0.9
## 碰一次地水平速度剩幾成。
const BOUNCE_KEEP := 0.8
## 躺平的速度、滾動時的轉速上限（弧度／秒）；滑得比這慢（公尺／秒）才躺平。
const FLATTEN_SPEED := 7.0
const MAX_SPIN := 18.0
const FLATTEN_BELOW := 0.8

## 現在飛在外面的（全場共用的上限）。
static var _loose: Array[LooseArmor] = []

var _config: RagdollConfig
var _source: MeshInstance3D
var _mesh: MeshInstance3D
var _velocity := Vector3.ZERO
var _spin := Vector3.ZERO
var _half := Vector3.ONE
var _on_ground := false


static func loose_count() -> int:
	return _loose.size()


## 把 source 這件從身上拆下來丟出去。at 把網格自己的座標換到現在的世界位置。forced 不管上限（決勝用）。
## 滿了就回傳 null，那件留在身上。
static func throw(
	source: MeshInstance3D, holder: Node3D, at: Transform3D, velocity: Vector3, spin: Vector3, config: RagdollConfig, forced: bool
) -> LooseArmor:
	if _loose.size() >= config.armor_max and not forced:
		return null
	var piece := LooseArmor.new()
	piece.name = "LooseArmor"
	piece.top_level = true
	piece._config = config
	piece._source = source
	piece._velocity = velocity
	piece._spin = spin
	var box := source.mesh.get_aabb()
	var center := box.get_center()
	piece._mesh = MeshInstance3D.new()
	piece._mesh.mesh = source.mesh
	piece._mesh.layers = source.layers
	piece._mesh.position = -center
	piece.add_child(piece._mesh)
	holder.add_child(piece)
	piece.global_transform = Transform3D(at.basis, at * center)
	piece._half = box.size * 0.5 * at.basis.get_scale()
	piece._copy_look()
	source.visible = false
	_loose.append(piece)
	return piece


func _exit_tree() -> void:
	_loose.erase(self)


## 收掉，原本那件回到身上。
func put_back() -> void:
	_source.visible = true
	_loose.erase(self)
	queue_free()


## 主人復活了：身上那件還回去，飛出來的這件交給留在原地的屍體，自己繼續滾。
func leave_to(corpse: Node3D) -> void:
	var at := global_transform
	_source.visible = true
	_source = null
	get_parent().remove_child(self)
	corpse.add_child(self)
	global_transform = at
	_loose.append(self)


func set_material(material: Material) -> void:
	_mesh.material_override = material
	_mesh.material_overlay = null


func material() -> Material:
	return _mesh.material_override


func step(delta: float) -> void:
	if _source != null:
		_copy_look()
	_velocity.y -= _config.gravity * delta
	var at := global_position + _velocity * delta
	var turn := _spin.length()
	var size := global_basis.get_scale()
	var facing := global_basis.orthonormalized()
	if turn > 0.001:
		facing = Basis(_spin / turn, turn * delta) * facing
	# 轉過去的盒子最低的角離中心多遠，就是現在的「半徑」。
	var tall := _tallness(facing)
	if at.y <= tall:
		_touch_ground(delta, tall)
		if _on_ground:
			facing = _flatten(facing, delta)
			tall = _tallness(facing)
		at.y = tall if _on_ground else maxf(at.y, tall)
	var thin := minf(_half.x, minf(_half.y, _half.z))
	if not ArenaBounds.contains(at, thin):
		_velocity = ArenaBounds.bounce(_velocity, at) * 0.5
		var inside := ArenaBounds.clamp_point(at, thin)
		at = Vector3(inside.x, at.y, inside.z)
	for stone in ArenaObstacles.near(at, thin):
		if at.y > stone.height:
			continue
		var out := stone.push_out(at, thin)
		_velocity = ArenaBounds.reflect(_velocity, (out - at).normalized()) * 0.5
		at = out
	global_transform = Transform3D(facing.scaled_local(size), at)


func _tallness(facing: Basis) -> float:
	return absf(facing.x.y) * _half.x + absf(facing.y.y) * _half.y + absf(facing.z.y) * _half.z


func _touch_ground(delta: float, radius: float) -> void:
	var falling := -_velocity.y
	var rolling := Vector3.UP.cross(Vector3(_velocity.x, 0.0, _velocity.z)) / maxf(radius, 0.1)
	if falling > MIN_BOUNCE and not _on_ground:
		_velocity = Vector3(_velocity.x * BOUNCE_KEEP, falling * _config.armor_bounce, _velocity.z * BOUNCE_KEEP)
		_spin = _spin.lerp(rolling, 0.5).limit_length(MAX_SPIN)
		return
	_on_ground = true
	_velocity.y = 0.0
	_velocity *= exp(-_config.armor_friction * delta)
	# 沿著地面滾：轉的方向跟前進的方向對得上。
	_spin = _spin.lerp(rolling, 1.0 - exp(-10.0 * delta)).limit_length(MAX_SPIN)


## 滾不動了就倒向最近的那一面，不會用一個角站著。
func _flatten(facing: Basis, delta: float) -> Basis:
	if Vector2(_velocity.x, _velocity.z).length() > FLATTEN_BELOW:
		return facing
	_velocity *= exp(-8.0 * delta)
	_spin *= exp(-12.0 * delta)
	var best := facing.x
	for axis: Vector3 in [facing.y, facing.z]:
		if absf(axis.y) > absf(best.y):
			best = axis
	var goal := Vector3.UP if best.y >= 0.0 else Vector3.DOWN
	var angle := best.angle_to(goal)
	if angle < 0.01:
		return facing
	return Basis(best.cross(goal).normalized(), minf(angle, FLATTEN_SPEED * delta)) * facing


## 隊伍色、閃白、半透明都跟身上那件一樣。
func _copy_look() -> void:
	_mesh.material_override = _source.material_override
	_mesh.material_overlay = _source.material_overlay
