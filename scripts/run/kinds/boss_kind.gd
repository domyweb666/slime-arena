extends EnemyKind
## 第 8 站三個頭目（鐵牆、獵人、冠軍）共同的部分，照瘋牛頭目版（bull_kind.gd）的做法：
## 招式換成頭目版那一支（聯賽的還是原本那支）、自己的跳斬與小兵的跳斬比較不痛；
## 血剩一半換招：原地停一下、變色，停完地上震一下，之後照換招後的參數打。
## 每個頭目自己寫：_move_script、_changes、_late_changes、_on_changed。

const HALF := 0.5
const SLASH_DAMAGE := 25
## 他的小兵跳斬是平常的幾成痛。原本打 6 折（三個打一個，照平常的三下就倒）；整趟連打量到走到第 8 站的人幾乎滿血（平均 147 滴），
## 6 折時三個頭目是 65～85%，所以收回折扣（各站量到的數字寫在 RunData 那一站）。鐵牆、冠軍後來各自再打折（_helper_damage）。
const HELPER_DAMAGE := 1.0
## 換招那一下停幾秒；停完最慢幾秒後出新招。
const ROAR_TIME := 1.0
const NEXT_WAIT := 1.5
const MAD_COLOR := Color(1.0, 0.16, 0.02)
const QUAKE_RADIUS := 4.0

var move: SignatureMove
## 換招了沒。
var changed := false

var _glow := StandardMaterial3D.new()
var _heat := 0.0
var _clock := 0.0
var _helpers_ready := false
## 換招那一下停完要震地。
var _slam_due := false


func begin() -> void:
	# 換成頭目版的招式，聯賽的還是用原本那一支。
	var old := character.signature
	assert(old != null, "頭目要排在這一站的 elites 裡：%s" % id)
	var move_id := old.id
	var data: Dictionary = EliteData.entry(move_id)["move"].duplicate()
	data.merge(_changes(), true)
	data["script"] = _move_script()
	character.remove_child(old)
	old.free()
	character.stats.slash_damage = _slash_damage()
	move = SignatureMove.create(move_id, data)
	# 招式快好了就走進出招距離、同隊留一個名額給他：不然三個小兵輪流佔著，他整場排不到。
	move.eager = true
	character.signature = move
	character.add_child(move)
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _process(delta: float) -> void:
	_clock += delta
	if not character.is_alive():
		return
	_tame_helpers()
	if not changed and character.health.ratio() <= HALF and move.roar(ROAR_TIME, NEXT_WAIT):
		_change()
	if _slam_due and not move.roaring:
		_slam_due = false
		_slam()
	_update_look(delta)


# ---------- 每個頭目自己寫 ----------

## 頭目版的招式是哪一支。
func _move_script() -> GDScript:
	assert(false, "頭目要寫 _move_script：%s" % id)
	return null


## 頭目版一開始就改的參數（其他照 EliteData）。
func _changes() -> Dictionary:
	return {}


## 血剩一半再改的參數。
func _late_changes() -> Dictionary:
	return {}


## 換招那一刻（參數已經改好）。
func _on_changed() -> void:
	pass


## 他自己的普通跳斬多痛。
func _slash_damage() -> int:
	return SLASH_DAMAGE


## 他的小兵跳斬是平常的幾成痛。
func _helper_damage() -> float:
	return HELPER_DAMAGE


# ---------- 共用 ----------

## 開打第一幀做一次（begin 的時候小兵還沒進場）。
func _tame_helpers() -> void:
	if _helpers_ready:
		return
	_helpers_ready = true
	for other in helpers():
		other.stats.slash_damage = roundi(other.stats.slash_damage * _helper_damage())


## 跟他同一隊的小兵（倒下的也算）。
func helpers() -> Array[SlimeCharacter]:
	var list: Array[SlimeCharacter] = []
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other != character and character.team != 0 and other.team == character.team:
			list.append(other)
	return list


func _change() -> void:
	changed = true
	_slam_due = true
	move.data.merge(_late_changes(), true)
	_on_changed()
	character.visual._material.set_shader_parameter(&"team_color", MAD_COLOR)
	Sfx.play(&"heavy_hit", 0.0, 0.5)
	var gm := character.get_parent() as GameManager
	if gm != null and gm.player.is_local_player:
		gm.feedback.freeze_frame(0.12)


## 停完那一下：地上震一圈。只是看的，不扣血。
func _slam() -> void:
	var gm := character.get_parent() as GameManager
	if gm == null:
		return
	var at := character.global_position
	gm.camera_rig.add_shake(0.55)
	Sfx.play(&"land", 0.0, 0.6)
	var ring := ImpactRing.Spec.new()
	ring.radius_from = 0.6
	ring.radius_to = QUAKE_RADIUS
	ring.width_from = 0.5
	ring.life = 0.45
	ring.color = FlatPalette.CREAM
	ImpactRing.spawn(gm, at, ring)
	SpriteVfx.spawn(gm, "dust-puff", at + Vector3.UP * 0.3, 3.0)
	GroundCrack.spawn(gm, at, 2.2, 6.0, 1.0)


## 換招之後全身一直泛著紅光，停著的那一下最亮。
func _update_look(delta: float) -> void:
	if not changed:
		return
	_heat = move_toward(_heat, 0.75 if move.roaring else 0.3, delta * 3.0)
	_glow.albedo_color = Color(MAD_COLOR, _heat * (0.8 + 0.2 * sin(_clock * 9.0)))
	# 挨打那一下的閃白還是要看得到。
	if character.visual.flash_amount() > 0.0:
		return
	for mesh in character.visual._meshes:
		mesh.material_overlay = _glow
