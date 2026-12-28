class_name Perks
extends Node
## 一個角色手上的牌（RunData.PERKS）。每個角色底下都掛一個（character.perks），沒牌就是空的，所有鉤子都等於沒改。
## 出手的人是誰就呼叫誰的這一份，所以效果只算在他頭上。不准在這裡改 GameConfig，那會變成全場都有。
## 牌的連鎖有上限：一次出手（Cast）最多炸 BLASTS_PER_CAST 次、全場震飛一次；多飛的距離每撞到一個人才加一次，一趟不會重複撞同一個人。
## 連跳、陷阱、玩命三派（2026-12-28）：
##   改跳斬本身的四張（回得更快、多存一跳、存四跳、超大一跳）改的是這個角色自己的 stats，拿到那一刻改、clear() 改回來。
##   過一下才發動的（再震一次、吸過來）與站一陣子的假人在 _process 裡數秒；拿牌的人倒下就全部作廢。
##   自己放出來的東西（再震一次的圈、假人、火）一律金色，紅色只給要躲的。

const PerkVfx := preload("res://scripts/run/perk_vfx.gd")
const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")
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
## 回得更快：一格回來的秒數剩幾成。
const QUICK_TIME_SCALE := 0.65
## 多存一跳：多幾格。存四跳：變成幾格、打空站著喘幾秒。兩張都拿就是四格再多一格。
## 代打從來不會把格子用光，所以「回得更快」「多存一跳」單帶跟沒帶每一場都一模一樣（多 0），「存四跳」只吃得到打空要喘的壞處：
## 一場打空 4 次，喘 1 秒單帶少 8 個百分點、贏的場剩血 78 掉到 46；喘 0.5 秒少 4（80 場 54%，沒帶 58%）。多的格子真人才用得到。
const STORE_EXTRA := 1
const FOUR_CHARGES := 4
const FOUR_PANT_TIME := 0.5
## 越砸越痛：連續砸中，每一下多扣幾滴、最多疊幾層；打空歸零。
const STREAK_STEP := 15
const STREAK_MOST := 3
## 再震一次：砸中人的那一跳才震；落地幾秒後、扣幾滴、打飛的距離是平常的幾成、圈是那一跳的幾成。
## 代打在滾木站單帶，原本每一跳都震：圈一樣大時扣 25 是 75%、扣 15 是 82%（那時不帶 58%），扣幾滴沒差，強在打空之後把靠過來的人震開；
## 圈縮成七成還是 66%（不帶 50%，多 16），而且跟「吸過來」接得剛好（吸到腳邊 0.98 秒、震 1 秒），陷阱派四張一起帶 95%。
## 改成砸中人才震（打空歸「吸過來」管）：單帶 49%（少 1）、四張一起 75%（多 25）。各 80 場。
## 砸中才震之後把圈放回一樣大也量過：單帶 51%、四張一起 79%，沒有比較好，圈留七成。
const ECHO_DELAY := 1.0
const ECHO_DAMAGE := 25
const ECHO_KNOCK_RATIO := 0.5
const ECHO_RADIUS_RATIO := 0.7
## 留個假人：站幾秒；起跳點離落點不到這麼遠就不留（原地跳留了也沒用）。
## 假人在的時候電腦一律瞄假人。代打在滾木站單帶：1.5 秒 75%（那時不帶 58%，多 15）；1 秒 54%（80 場，不帶 50%，多 4）。
const DECOY_TIME := 1.0
const DECOY_MIN_JUMP := 1.0
## 吸過來：打空幾秒後、拉幾公尺內的人、拉到離落點多遠、拉的過程幾秒。
const PULL_DELAY := 0.5
const PULL_RADIUS := 4.0
const PULL_GAP := 1.2
const PULL_TIME := 0.3
## 一路放火：燒幾秒、每幾秒扣幾滴、一片多大、隔多遠一片；跳不到這麼遠就不燒（不能原地跳替自己圍一圈火）。
const FIRE_TIME := 3.0
const FIRE_TICK := 0.5
const FIRE_DAMAGE := 8
const FIRE_RADIUS := 0.9
const FIRE_SPACING := 1.5
const FIRE_MIN_JUMP := 1.0
## 圈外回血、打倒回血：一次回幾滴。
const OUTSIDE_HEAL := 15
const FEAST_HEAL := 15
## 擋下致命一擊：把幾公尺內的對手震開幾公尺。
const LAST_PUSH_RADIUS := 3.5
const LAST_PUSH := 4.0
## 超大一跳：圈是幾倍、只能存幾格；砸中人不還格子（refunds_hit）。
## 代打在滾木站單帶（各 80 場）：1.5 倍、砸中照還 88%（那時不帶 58%，多 30）；1.5 倍、不還 80%（多 22）；
## 1.35 倍、不還 68%（滾木站的電腦改成困難之後量的，不帶 50%，多 18）。比上限 15 高一點，調了三輪先停。
## 電腦只有一格時不會拿跳斬去閃，反而比較少挨打（圈不放大、只存一格就有 68%，多 10），真人拿到會比這裡量的弱。
## 玩命派四張一起帶 85%（80 場，多 35），超過上限 22，主要是這一張加「擋下致命一擊」（單帶 72%）。
## 圈再降到 1.25 倍（滾木站的電腦改回普通之後量的，不帶 58%）：單帶 68%（多 10），進了範圍；四張一起帶還是 85%（多 28）。
## 那 80 場有 60 場沒走到會倒下的那一下（贏 58 場），「打倒回血」一場補 30 滴上下，圈再縮也壓不下來，要動的是另外幾張。
const GIANT_RADIUS_SCALE := 1.25
const GIANT_CHARGES := 1
## 會改 stats 的牌。
const STAT_CARDS: Array[StringName] = [&"combo_quick", &"combo_store", &"combo_four", &"risk_giant"]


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
## 改 stats 之前原本的數字（charges、time、radius）；沒改過是空的。
var _base: Dictionary = {}
## 越砸越痛：已經連續砸中幾跳。
var _streak := 0
## 等著發動的：再震一次（at、radius、left）、吸過來（at、left）。
var _echoes: Array[Dictionary] = []
var _pulls: Array[Dictionary] = []
## 留個假人：場上那一個（沒有是 null）、還站幾秒。
var _decoy: Node3D
var _decoy_left := 0.0
## 一路放火：這一跳從哪裡起跳（INF 是這一跳不燒）。
var _fire_from := Vector3.INF
## 擋下致命一擊：這一場用掉了沒。
var _last_used := false


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Perks 必須掛在 SlimeCharacter 底下")
	GameEvents.slash_landed.connect(_on_any_slash_landed)


func has(id: StringName) -> bool:
	return id in owned


func add(id: StringName) -> void:
	assert(not RunData.perk(id).is_empty(), "沒有這張牌：%s" % id)
	assert(not has(id), "同一張牌只能拿一次：%s" % id)
	owned.append(id)
	_apply_stats()


## 牌全部拿掉，改過的 stats 改回來，等著發動的、假人都收掉（測試、拍牌面圖換牌用；直接清 owned 的話存幾跳、圈多大會留著）。
func clear() -> void:
	owned.clear()
	_apply_stats()
	_streak = 0
	_echoes.clear()
	_pulls.clear()
	_drop_decoy(false)
	_fire_from = Vector3.INF
	_last_used = false


func _process(delta: float) -> void:
	if _echoes.is_empty() and _pulls.is_empty() and _decoy == null:
		return
	# 拿牌的人倒下、勝負已分：還沒發動的都不算了。
	if not _character.is_alive() or not _match_running():
		_echoes.clear()
		_pulls.clear()
		_drop_decoy(false)
		return
	for echo in _echoes.duplicate():
		echo["left"] -= delta
		if echo["left"] <= 0.0:
			_echoes.erase(echo)
			_echo(echo["at"], echo["radius"])
	for pull in _pulls.duplicate():
		pull["left"] -= delta
		if pull["left"] <= 0.0:
			_pulls.erase(pull)
			_pull(pull["at"])
	if _decoy != null:
		_decoy_left -= delta
		if _decoy_left <= 0.0:
			_drop_decoy(false)


# ---------- 鉤子（_character 是出手的人） ----------

## 跳斬或招式打中 victim、還沒扣血之前。回傳要扣幾滴、打飛幾公尺（還沒乘受傷倍率；0 是只扣血的招式）。
func modify_hit(victim: SlimeCharacter, damage: int, knock: float) -> Dictionary:
	if has(&"combo_streak") and _streak > 0:
		var level := mini(_streak, STREAK_MOST)
		_count(&"combo_streak")
		PerkVfx.streak(_character.get_parent(), victim.global_position + Vector3.UP * (victim.visual_height + Cfg.data.body_height * victim.body_scale()), level)
		return {"damage": damage + STREAK_STEP * level, "knock": knock}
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
	if has(&"risk_feast") and _character.is_alive():
		_heal(&"risk_feast", FEAST_HEAL)


## 我起跳了（JumpSlash 開始這一下的那一刻，還在地上）。from 是起跳點，target 是落點。
func on_takeoff(from: Vector3, target: Vector3) -> void:
	if owned.is_empty():
		return
	var jump := Vector3(target.x - from.x, 0.0, target.z - from.z).length()
	_fire_from = from if has(&"trap_fire") and jump >= FIRE_MIN_JUMP else Vector3.INF
	if has(&"trap_decoy") and jump >= DECOY_MIN_JUMP:
		_drop_decoy(false)
		_count(&"trap_decoy")
		_decoy = PerkVfx.decoy(_character.get_parent(), from, DECOY_TIME)
		_decoy_left = DECOY_TIME
		_character.lure_point = Vector3(from.x, 0.0, from.z)


## 我（拿牌的人）快被 attacker 這一下打倒了（damage 會把血扣光；attacker 可以是 null）。回傳 true 就是這一下不算：不扣血、不擊飛。
## 跳斬、招式、撞人、炸彈都會問；毒圈、掉進洞不問。要一場只擋一次自己記。
func blocks_death(_attacker: SlimeCharacter, _damage: int) -> bool:
	if not has(&"risk_last") or _last_used:
		return false
	_last_used = true
	_count(&"risk_last")
	var center := _character.global_position
	PerkVfx.last_stand(_character.get_parent(), center, LAST_PUSH_RADIUS, _character.chest_height())
	for foe in _foes():
		if foe.flat_distance_to(center) <= LAST_PUSH_RADIUS + foe.current_body_radius():
			foe.push_away(_away(center, foe), LAST_PUSH, _character)
	return true


## 我的跳斬落地、打完人了（沒打中 victims 是空的）。被打中的人從這一刻開始飛。
func on_landed(center: Vector3, victims: Array[SlimeCharacter]) -> void:
	if owned.is_empty():
		return
	_land_cards(center, victims)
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


## 花了一格的跳斬砸中人，那一格要不要還回來（JumpSlash 問）。拿了「超大一跳」的不還。
func refunds_hit() -> bool:
	return not has(&"risk_giant")


## 一次擊飛最多算幾次撞牆（on_wall_bounce、尖刺看 Hazard 自己）。超過的照樣彈，只是不算。
func wall_bounce_limit() -> int:
	return WALL_TRIPLE_BOUNCES if has(&"wall_triple") else 1


## 撞牆彈開、撞到人之後，剩下的距離剩幾成。keep 是平常的數字；回傳 1 就是不減速。
func wall_bounce_keep(keep: float) -> float:
	return 1.0 if has(&"wall_triple") else keep


func crash_keep(keep: float) -> float:
	return 1.0 if has(&"crash_far") else keep


# ---------- 效果 ----------

## 連跳、陷阱、玩命三派在落地那一刻的事。
func _land_cards(center: Vector3, victims: Array[SlimeCharacter]) -> void:
	var missed := victims.is_empty()
	_streak = 0 if missed else _streak + 1
	if has(&"trap_fire") and _fire_from.is_finite():
		_light_path(_fire_from, center)
	_fire_from = Vector3.INF
	if has(&"trap_echo") and not missed:
		var radius := _character.slash.cast_radius() * ECHO_RADIUS_RATIO
		_echoes.append({"at": center, "radius": radius, "left": ECHO_DELAY})
		PerkVfx.echo_mark(_character.get_parent(), center, radius, ECHO_DELAY)
	if has(&"trap_pull") and missed:
		_pulls.append({"at": center, "left": PULL_DELAY})
		PerkVfx.pull(_character.get_parent(), center, PULL_RADIUS, PULL_DELAY)
	if has(&"risk_outside") and not missed and _is_outside(center):
		_heal(&"risk_outside", OUTSIDE_HEAL)
	if has(&"combo_four") and missed:
		_count(&"combo_four")
		_character.apply_stun(FOUR_PANT_TIME)
		PerkVfx.pant(_character)


## 照手上的牌把這個角色自己的 stats 算一次（存幾跳、一格回多久、圈多大）。沒拿過會改 stats 的牌就完全不碰。
func _apply_stats() -> void:
	var stats := _character.stats
	if _base.is_empty():
		if not owned.any(func(id: StringName) -> bool: return id in STAT_CARDS):
			return
		_base = {"charges": stats.slash_charges, "time": stats.slash_charge_time, "radius": stats.slash_radius}
	var charges: int = _base["charges"]
	if has(&"combo_four"):
		charges = FOUR_CHARGES
	if has(&"combo_store"):
		charges += STORE_EXTRA
	if has(&"risk_giant"):
		charges = GIANT_CHARGES
	stats.slash_charges = charges
	stats.slash_charge_time = float(_base["time"]) * (QUICK_TIME_SCALE if has(&"combo_quick") else 1.0)
	stats.slash_radius = float(_base["radius"]) * (GIANT_RADIUS_SCALE if has(&"risk_giant") else 1.0)


## 對戰還在打（不在對戰場景裡，例如測試直接擺角色，也算）。
func _match_running() -> bool:
	var gm := _character.get_parent() as GameManager
	return gm == null or gm.match_manager == null or gm.match_manager.is_running()


## point 在毒圈外面。沒有圈就不算。
func _is_outside(point: Vector3) -> bool:
	var gm := _character.get_parent() as GameManager
	return gm != null and gm.safe_zone != null and not gm.safe_zone.is_inside(point)


func _heal(card: StringName, amount: int) -> void:
	_count(card)
	_character.health.heal(amount)
	PerkVfx.heal(_character)


## 再震一次：同一個地方再震一下。打得到誰跟撞牆爆炸一樣（跳得高的震不到、舉盾擋不住），算我打的。
func _echo(center: Vector3, radius: float) -> void:
	_count(&"trap_echo")
	PerkVfx.echo(_character.get_parent(), center, radius)
	for foe in _foes():
		if foe.visual_height > Cfg.data.low_hit_height or foe.flat_distance_to(center) > radius + foe.current_body_radius():
			continue
		_count(&"trap_echo_hit")
		foe.receive_hit(_character, ECHO_DAMAGE, _away(center, foe), Cfg.data.knockback_distance * ECHO_KNOCK_RATIO)


## 吸過來：center 附近站在地上的對手被拉到離 center PULL_GAP 的地方。已經比那更近的不動；正在出招不會被打斷的、剛被拉過的拉不動（SlimeCharacter.pull_to）。
func _pull(center: Vector3) -> void:
	for foe in _foes():
		var distance := foe.flat_distance_to(center)
		if foe.visual_height > Cfg.data.low_hit_height or distance > PULL_RADIUS + foe.current_body_radius() or distance <= PULL_GAP:
			continue
		_count(&"trap_pull")
		foe.pull_to(Vector3(center.x, 0.0, center.z) + _away(center, foe) * PULL_GAP, PULL_TIME, _character)


## 一路放火：從起跳點往落點，每隔 FIRE_SPACING 放一片（落點那一下本來就有跳斬，不另外放）。火是現成的 FirePatch，我這一邊踩了不扣。
func _light_path(from: Vector3, to: Vector3) -> void:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := way.length()
	if length < FIRE_MIN_JUMP:
		return
	_count(&"trap_fire")
	for i in floori(length / FIRE_SPACING) + 1:
		var patch = FirePatch.light(_character.get_parent(), from + way / length * (i * FIRE_SPACING), FIRE_RADIUS, FIRE_TIME, _character, true)
		patch.damage = FIRE_DAMAGE
		patch.tick = FIRE_TICK


## 假人收掉。smashed 是被對手砸碎的（噴一下），不是的話就是時間到、換新的、我倒下了。
func _drop_decoy(smashed: bool) -> void:
	if _decoy == null:
		return
	if is_instance_valid(_decoy):
		if smashed:
			PerkVfx.decoy_break(_character.get_parent(), _decoy.global_position)
		_decoy.queue_free()
	_decoy = null
	_decoy_left = 0.0
	_character.lure_point = Vector3.INF


## 有人的跳斬落地：對手砸在我的假人上，假人就碎。
func _on_any_slash_landed(attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int) -> void:
	if _decoy == null or not is_instance_valid(_decoy) or attacker == _character or not _character.is_foe(attacker):
		return
	var offset := _decoy.global_position - center
	offset.y = 0.0
	if offset.length() <= attacker.slash.cast_radius() + Cfg.data.body_radius:
		_count(&"trap_decoy_hit")
		_drop_decoy(true)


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
