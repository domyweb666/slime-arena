extends EnemyKind
## 瘋牛（頭目）：血剩一半就發狂，吼一聲、變色、地上震一下，之後每次都連衝三次（bull_charge.gd）。
## 衝撞之外也會跳斬（多米 2026-12-30：每個角色都要有原本的跳斬）：衝撞快好了就留給衝撞，其餘時間跟小兵輪流跳（TeamTurns）。

const Charge := preload("res://scripts/run/kinds/bull_charge.gd")
const MAD_RATIO := 0.5
## 頭目版衝撞改的參數，其他照 EliteData 的瘋牛。他有兩個幫手，所以每一下比較不痛、撞牆暈比較久。
## 代打照整趟量到的進場狀態（血 118、三張牌）：衝撞 25、小兵 6 折是 48%，整趟有三分之一的人倒在這一站；
## 衝撞 20、小兵 4 折是 70%（80 場，一場 47 秒）。只降小兵是 52%，只把血 420 降到 340 是 52%，進場血多 22 滴沒差。
## 衝撞 20、小兵 4 折放進整趟是 85% 的人過，比第 2、3 站還好打，所以衝撞改回 25、小兵留 4 折：單站 62%（80 場），整趟連打 300 趟裡 70%（175 場贏 123 場）。
const CHANGES := {"wait": Vector2(9.0, 12.0), "damage": 25, "wall_rest": 2.0}
## 他自己的跳斬：平常 50 的 4 折。衝撞一下 25，跳斬不能比招牌還痛。
const SLASH_DAMAGE := 20
## 衝撞的冷卻剩不到這麼多秒（或正在衝）就不起跳，留給衝撞。
const SLASH_BEFORE_CHARGE := 1.5
## 他的小兵跳斬只有平常的幾成痛：三個打一個，照平常的三下就倒。
const HELPER_DAMAGE := 0.4
const MAD_COLOR := Color(1.0, 0.16, 0.02)
## 吼的時候震幾下、每下隔幾秒。
const QUAKES := 3
const QUAKE_GAP := 0.28
const QUAKE_RADIUS := 4.0

var charge: Charge

var _glow := StandardMaterial3D.new()
var _heat := 0.0
var _clock := 0.0
var _quakes_left := 0
var _quake_wait := 0.0
var _helpers_ready := false


func begin() -> void:
	# 換成頭目版的衝撞，聯賽的瘋牛還是用原本那一支。
	var old := character.signature
	if old != null:
		character.remove_child(old)
		old.free()
	var data: Dictionary = EliteData.entry("bull")["move"].duplicate()
	data.merge(CHANGES, true)
	data["script"] = Charge
	slash_scale = float(SLASH_DAMAGE) / character.stats.slash_damage
	character.stats.slash_damage = SLASH_DAMAGE
	charge = SignatureMove.create("bull", data) as Charge
	character.signature = charge
	character.add_child(charge)
	charge.roared.connect(_on_roared)
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _process(delta: float) -> void:
	_clock += delta
	if not character.is_alive():
		return
	if not charge.mad and character.health.ratio() <= MAD_RATIO:
		charge.go_mad()
	_tame_helpers()
	_shake_ground(delta)
	_update_look(delta)


func ready_to_attack() -> bool:
	return not charge.is_casting() and charge.cooldown_left > SLASH_BEFORE_CHARGE


## 開打第一幀做一次（begin 的時候小兵還沒進場）。
func _tame_helpers() -> void:
	if _helpers_ready:
		return
	_helpers_ready = true
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other != character and character.team != 0 and other.team == character.team:
			other.stats.slash_damage = roundi(other.stats.slash_damage * HELPER_DAMAGE)


# ---------- 發狂 ----------

func _on_roared() -> void:
	_quakes_left = QUAKES
	_quake_wait = 0.0
	character.visual._material.set_shader_parameter(&"team_color", MAD_COLOR)
	Sfx.play(&"heavy_hit", 0.0, 0.5)
	var gm := character.get_parent() as GameManager
	if gm != null and gm.player.is_local_player:
		gm.feedback.freeze_frame(0.12)


func _shake_ground(delta: float) -> void:
	if _quakes_left <= 0:
		return
	_quake_wait -= delta
	if _quake_wait > 0.0:
		return
	_quakes_left -= 1
	_quake_wait = QUAKE_GAP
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
	if _quakes_left == QUAKES - 1:
		GroundCrack.spawn(gm, at, 2.2, 6.0, 1.0)


## 發狂之後全身一直泛著紅光，吼的時候最亮。
func _update_look(delta: float) -> void:
	if not charge.mad:
		return
	_heat = move_toward(_heat, 0.75 if charge.is_roaring() else 0.3, delta * 3.0)
	_glow.albedo_color = Color(MAD_COLOR, _heat * (0.8 + 0.2 * sin(_clock * 9.0)))
	# 挨打那一下的閃白還是要看得到。
	if character.visual.flash_amount() > 0.0:
		return
	for mesh in character.visual._meshes:
		mesh.material_overlay = _glow
