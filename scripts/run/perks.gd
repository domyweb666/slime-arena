class_name Perks
extends Node
## 一個角色手上的牌（RunData.PERKS）。每個角色底下都掛一個（character.perks），沒牌就是空的，所有鉤子都等於沒改。
## 出手的人是誰就呼叫誰的這一份，所以效果只算在他頭上。不准在這裡改 GameConfig，那會變成全場都有。
## 牌的連鎖有上限：一次出手（Cast）最多炸 BLASTS_PER_CAST 次、全場震飛一次；多飛的距離每撞到一個人才加一次，一趟不會重複撞同一個人。

const PerkVfx := preload("res://scripts/run/perk_vfx.gd")
const WALL_HURT_DAMAGE := 30
const WALL_DAZE_TIME := 1.0
const WALL_BLAST_DAMAGE := 30
const WALL_BLAST_RADIUS := 3.5
## 被炸開的人彈多遠（公尺，還沒乘受傷倍率）。
const WALL_BLAST_KNOCK := 4.0
const WALL_TRIPLE_BOUNCES := 3
## 前兩次彈開再多飛幾公尺，不然場地 16 公尺寬、飛不到下一面牆。
const WALL_TRIPLE_METERS := 14.0
const CRASH_HURT_DAMAGE := 30
const CRASH_FAR_METERS := 3.0
## 闖關平常撞幾層、拿了「撞倒一串」撞幾層。
const RUN_CRASH_LAYERS := 1
const CRASH_CHAIN_LAYERS := 3
## 「撞倒一串」：被撞飛的人多飛幾公尺，才碰得到下一個。
const CRASH_CHAIN_METERS := 4.0
const QUAKE_VICTIMS := 1
const QUAKE_KNOCK := 3.0
const QUAKE_DAZE_TIME := 0.8
const BLASTS_PER_CAST := 4
## 往最近的對手轉向，最多偏幾度；從牆上彈開至少要離牆這麼斜（法線方向的分量）。
const STEER_DEG := 60.0
const STEER_WALL_CLEAR := 0.25


## 一次出手，還有它一路帶出來的：被砸飛的、被撞飛的、被炸飛的人都算同一次。
class Cast:
	extends RefCounted
	var crashed: Array[SlimeCharacter] = []
	var blasts := 0
	var quaked := false
	## 上一次撞到人的地方；INF 是還沒撞到過。
	var last_crash := Vector3.INF


var owned: Array[StringName] = []
## 每張牌這一場真的起了幾次作用（量平衡、測試用）。wall_blast 是炸了幾次，wall_blast_hit 是波及幾個人；wall_triple 只算第二下起。
var triggers: Dictionary[StringName, int] = {}

var _character: SlimeCharacter
## 誰現在這一飛是哪一次出手帶出來的，與那是他的第幾次擊飛（對不上就是後來又被別的東西打飛）。
var _casts: Dictionary[SlimeCharacter, Cast] = {}
var _flights: Dictionary[SlimeCharacter, int] = {}
## 剛撞到人的那個人接下來往哪飛（畫箭頭用）。
var _heading := Vector3.ZERO


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Perks 必須掛在 SlimeCharacter 底下")


func has(id: StringName) -> bool:
	return id in owned


func add(id: StringName) -> void:
	assert(not RunData.perk(id).is_empty(), "沒有這張牌：%s" % id)
	assert(not has(id), "同一張牌只能拿一次：%s" % id)
	owned.append(id)


# ---------- 鉤子（_character 是出手的人） ----------

## 跳斬或招式打中 victim、還沒扣血之前。回傳要扣幾滴、打飛幾公尺（還沒乘受傷倍率；0 是只扣血的招式）。
func modify_hit(_victim: SlimeCharacter, damage: int, knock: float) -> Dictionary:
	return {"damage": damage, "knock": knock}


## 被我打飛（或被我打飛的人撞飛）的 victim 撞上牆、而且這一次算數（wall_bounce_limit）。at 是牆上那一點，normal 往場內。
## 這裡可以扣血、打暈、甚至打倒他：Knockback 呼叫完會重新看他還有沒有在飛。
func on_wall_bounce(victim: SlimeCharacter, at: Vector3, normal: Vector3) -> void:
	if owned.is_empty():
		return
	var cast := _cast_of(victim)
	var stage := _character.get_parent() as Node3D
	if has(&"wall_triple"):
		if victim.knockback.wall_hits > 1:
			_count(&"wall_triple")
		if victim.knockback.wall_hits < WALL_TRIPLE_BOUNCES:
			victim.knockback.fly_further(WALL_TRIPLE_METERS)
		PerkVfx.wall_triple(stage, at, normal, victim.knockback.wall_hits)
	if has(&"wall_hurt"):
		_count(&"wall_hurt")
		PerkVfx.wall_hurt(stage, at, normal)
		victim.receive_light_hit(_character, WALL_HURT_DAMAGE, normal)
	# 撞牆多扣的血把他打倒了，照樣炸。
	if has(&"wall_blast") and cast.blasts < BLASTS_PER_CAST:
		cast.blasts += 1
		_count(&"wall_blast")
		_blast(victim, cast)
	if has(&"wall_daze"):
		_daze(victim, WALL_DAZE_TIME)


## 被我打飛的 flyer 撞到 victim，已經扣完血、撞飛了。depth 是第幾層（直接撞到的是 1）。
func on_crash(flyer: SlimeCharacter, victim: SlimeCharacter, depth: int) -> void:
	if owned.is_empty():
		return
	var cast := _cast_of(flyer)
	_join(victim, cast)
	if not victim in cast.crashed:
		cast.crashed.append(victim)
	var stage := _character.get_parent() as Node3D
	var at := victim.global_position
	if has(&"crash_far"):
		_count(&"crash_far")
		flyer.knockback.fly_further(CRASH_FAR_METERS)
		PerkVfx.crash_far(stage, flyer.global_position, _heading)
	if has(&"crash_chain") and victim.state == SlimeCharacter.State.KNOCKBACK:
		victim.knockback.fly_further(CRASH_CHAIN_METERS)
	if has(&"crash_chain") and depth > 1:
		_count(&"crash_chain")
		PerkVfx.crash_chain(stage, cast.last_crash if cast.last_crash.is_finite() else flyer.global_position, at)
	cast.last_crash = at
	if has(&"crash_hurt"):
		_count(&"crash_hurt")
		PerkVfx.crash_hurt(stage, at + Vector3.UP * victim.chest_height())
		victim.receive_light_hit(_character, CRASH_HURT_DAMAGE, flyer.velocity.normalized())
	if has(&"crash_quake") and not cast.quaked and cast.crashed.size() >= QUAKE_VICTIMS:
		cast.quaked = true
		_count(&"crash_quake")
		_quake(at)


## 我打倒了 victim（跳斬、撞人、打出圈、砸進洞都算），勝負已經算完。
func on_kill(_victim: SlimeCharacter) -> void:
	pass


## 我起跳了（JumpSlash 開始這一下的那一刻，還在地上）。from 是起跳點，target 是落點。
func on_takeoff(_from: Vector3, _target: Vector3) -> void:
	pass


## 我（拿牌的人）快被 attacker 這一下打倒了（damage 會把血扣光；attacker 可以是 null）。回傳 true 就是這一下不算：不扣血、不擊飛。
## 跳斬、招式、撞人、炸彈都會問；毒圈、掉進洞不問。要一場只擋一次自己記。
func blocks_death(_attacker: SlimeCharacter, _damage: int) -> bool:
	return false


## 我的跳斬落地、打完人了（沒打中 victims 是空的）。被打中的人從這一刻開始飛。
func on_landed(_center: Vector3, victims: Array[SlimeCharacter]) -> void:
	if owned.is_empty():
		return
	var cast := Cast.new()
	# 撞人派的四張都一樣：砸中的人往最近的另一個對手偏，才常常撞得到人。
	var aims := owned.any(func(id: StringName) -> bool: return RunData.perk(id)["school"] == &"crash")
	for victim in victims:
		_join(victim, cast)
		if aims and victim.state == SlimeCharacter.State.KNOCKBACK:
			victim.knockback.steer(_toward_foe(victim, victim.knockback.heading(), []))


## 撞人的層數比設定多幾層（負的是比較少）。闖關時大家平常都只撞 RUN_CRASH_LAYERS 層；其他玩法照設定。
func crash_depth_bonus() -> int:
	if has(&"crash_chain"):
		return CRASH_CHAIN_LAYERS - Cfg.data.exp_crash_max_depth
	var gm := _character.get_parent() as GameManager
	return 0 if gm == null or gm.station.is_empty() else RUN_CRASH_LAYERS - Cfg.data.exp_crash_max_depth


## 以下三個可以改方向：從牆上彈開的方向、撞到人之後自己往哪飛（hit 是這一飛不能再撞的人）、被撞的人往哪飛。沒牌就原樣回傳。
func wall_bounce_direction(flyer: SlimeCharacter, direction: Vector3, normal: Vector3) -> Vector3:
	if not has(&"wall_triple"):
		return direction
	var turned := _toward_foe(flyer, direction, [flyer])
	return turned if turned.dot(normal) >= STEER_WALL_CLEAR else direction


func crash_direction(flyer: SlimeCharacter, direction: Vector3, hit: Array[SlimeCharacter]) -> Vector3:
	_heading = _toward_foe(flyer, direction, hit) if has(&"crash_far") else direction
	return _heading


func crash_push(flyer: SlimeCharacter, victim: SlimeCharacter, push: Vector3) -> Vector3:
	return _toward_foe(victim, push, [flyer]) if has(&"crash_chain") else push


## 一次擊飛最多算幾次撞牆（on_wall_bounce、尖刺看 Hazard 自己）。超過的照樣彈，只是不算。
func wall_bounce_limit() -> int:
	return WALL_TRIPLE_BOUNCES if has(&"wall_triple") else 1


## 撞牆彈開、撞到人之後，剩下的距離剩幾成。keep 是平常的數字；回傳 1 就是不減速。
func wall_bounce_keep(keep: float) -> float:
	return 1.0 if has(&"wall_triple") else keep


func crash_keep(keep: float) -> float:
	return 1.0 if has(&"crash_far") else keep


# ---------- 效果 ----------

## victim 這一飛算哪一次出手。招式、木桶那些不經過 on_landed 的，第一次問到就自己算一次。
func _cast_of(victim: SlimeCharacter) -> Cast:
	if _casts.has(victim) and _flights[victim] == victim.knockback.flight:
		return _casts[victim]
	var cast := Cast.new()
	_join(victim, cast)
	return cast


func _join(victim: SlimeCharacter, cast: Cast) -> void:
	_casts[victim] = cast
	_flights[victim] = victim.knockback.flight


func _count(what: StringName) -> void:
	triggers[what] = triggers.get(what, 0) + 1


## 從 flyer 站的地方，把 direction 轉向最近的對手，最多轉 STEER_DEG 度。先挑轉得到的裡面最近的，都轉不到才往最近的那個偏。
## 已經在飛的撞不到，不算；沒有人可以挑就不轉。
func _toward_foe(flyer: SlimeCharacter, direction: Vector3, skip: Array[SlimeCharacter]) -> Vector3:
	var limit := deg_to_rad(STEER_DEG)
	var best := INF
	var turn := 0.0
	for foe in _foes():
		if foe == flyer or foe in skip or foe.state == SlimeCharacter.State.KNOCKBACK:
			continue
		var angle := direction.signed_angle_to(_away(flyer.global_position, foe), Vector3.UP)
		var cost := foe.flat_distance_to(flyer.global_position) + (0.0 if absf(angle) <= limit else 1000.0)
		if cost < best:
			best = cost
			turn = clampf(angle, -limit, limit)
	return direction.rotated(Vector3.UP, turn)


## 打得到的對手。
func _foes() -> Array[SlimeCharacter]:
	var foes: Array[SlimeCharacter] = []
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if _character.is_foe(other) and other.is_alive() and not other.is_invulnerable():
			foes.append(other)
	return foes


## center 往 foe 的方向（水平、長度 1）；疊在一起就隨便挑一個。
func _away(center: Vector3, foe: SlimeCharacter) -> Vector3:
	var away := foe.global_position - center
	away.y = 0.0
	return away.normalized() if away.length() > 0.05 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)


## 撞牆的人炸開，他自己不扣。打得到誰跟 DamageSystem.blast 一樣（跳得高的炸不到、舉盾擋不住）。
func _blast(source: SlimeCharacter, cast: Cast) -> void:
	var center := source.global_position
	PerkVfx.wall_blast(_character.get_parent(), center, WALL_BLAST_RADIUS)
	for foe in _foes():
		if foe == source or foe.visual_height > Cfg.data.low_hit_height or foe.flat_distance_to(center) > WALL_BLAST_RADIUS + foe.current_body_radius():
			continue
		_count(&"wall_blast_hit")
		foe.receive_hit(_character, WALL_BLAST_DAMAGE, _away(center, foe), WALL_BLAST_KNOCK)
		_join(foe, cast)


## 全場對手震飛、暈。已經在飛的照原本的飛完（不然連撞會被自己打斷），只加暈。
func _quake(center: Vector3) -> void:
	PerkVfx.crash_quake(_character.get_parent(), center)
	for foe in _foes():
		if foe.state != SlimeCharacter.State.KNOCKBACK:
			if foe.is_armored():
				continue
			foe.push_away(_away(center, foe), QUAKE_KNOCK, _character)
		_daze(foe, QUAKE_DAZE_TIME)


## 飛完落地後暈 seconds 秒，中途不會停下來。跟招式的震暈用同一個限制：醒來 1 秒內不會再暈，不能把人一直暈到倒。
func _daze(victim: SlimeCharacter, seconds: float) -> void:
	if not victim.is_alive() or not victim.limits.add(StatusLimits.Kind.DAZED, Cfg.data.knockback_time + seconds):
		return
	victim.add_knockback_stun(seconds)
	if has(&"wall_daze"):
		_count(&"wall_daze")
	PerkVfx.daze(victim)
