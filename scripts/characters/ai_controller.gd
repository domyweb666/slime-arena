class_name AIController
extends Node
## 電腦對手：挑目標 → 靠近 → 進射程就瞄準出手 → 冷卻時保持距離繞圈 → 看到落點圈會閃。
## 四種打法（AIProfile.style）在這個底上各有各的：
## 獵人專追殘血（挑目標時血越少越優先）；埋伏沒有專屬動作，跟一般電腦一樣挑近的打，差在練出來的參數；搶寶先去拿技能書和問號箱，拿完再打；
## 穩健守在圈心附近，等對手跳斬完、冷卻中才反擊。參數都在 AIProfile。
## 只用玩家也看得到的東西：落點圈、血條、人在哪、對手還有沒有跳斬可以放。
## 別人正在瞄哪裡不看。
## 另外會：快出安全區就往圓心走（圈外會扣血：縮圈中照幾秒後的圈算、快開始縮就先進白線、跳斬不跳到圈外）、
## 冷卻中順路撿附近的技能書與問號箱、不打復活無敵中的人、
## 前面有木箱或場內的石頭就繞過去（卡住就往側邊走一下脫困）、沒人可打時去打附近的木箱拿問號箱、
## 身上有道具就照簡單規則用掉。
## 只會跳斬。冷卻中不呆站：太遠就靠近、太近就退開，繞到「自己在內側、對手在外側」（舉盾的人就繞到背後）的角度；
## 有人跳斬打空，看機率（punish_chance）趁他落地收招跳過去罰他。
## 人多時：同一個人最多被 max_on_target 隻同時盯上，其他的去找別人打；被圍住會先跳開。
## 只透過 move_input 與 JumpSlash 的 begin_aim / update_aim / release 操作角色，
## 所以血量、傷害、冷卻跟玩家完全同一套規則。
## 打進羅馬的對手另外照這一站的強度階調（AIProfile.for_tier，setup 裡套）：更常躲、愣得短、抓落地硬直出手、
## 挑會把人往尖刺牆／洞／火／木桶／圈外砸的落點、搶雞腿。代打玩家與其他模式不套。

const GROUP := &"ai_controllers"
## 全場的人每隔這麼多秒才掃一次（_scan），中間都用掃到的名單；人越多越省。
const SCAN_INTERVAL := 0.1

## 閃避時多跑出圈外幾公尺。
const DODGE_MARGIN := 0.8
## 存兩格（實驗規則）：有格子時跳走閃避，往圈外跳幾公尺。
const ESCAPE_JUMP_DISTANCE := 4.0
const WANDER_REACH_DISTANCE := 1.0
## 離安全區邊緣不到這麼遠（或已經在圈外）就往圓心走。圈外會扣血，留寬一點；圈很小時最多留半徑的 ZONE_RETURN_MAX_RATIO。
const ZONE_RETURN_MARGIN := 2.0
const ZONE_RETURN_MAX_RATIO := 0.3
## 快到圈邊時，移動方向往圓心帶多少（原本想走的方向是 1）。
const ZONE_INWARD_SHARE := 0.6
## 離圈邊不到這麼遠就是危險：回圈內比閃落點圈還優先（在圈外會一直扣血）。
const ZONE_URGENT_MARGIN := 0.9
## 縮圈中照幾秒後的圈算（圈邊在移動，照現在的圈算會被掃到）。
const ZONE_LOOKAHEAD := 1.5
## 下一圈（白線）再幾秒就開始縮（或正在縮），就改成待在白線裡。
const ZONE_PREMOVE_TIME := 6.0
## 跳斬的落點離要待的圈邊至少留多遠（落地還在圈外會扣血）。
const ZONE_LANDING_MARGIN := 1.0
## 分散目標（每種打法、每個難度都一樣，不拿去訓練）：最近 FOCUS_WINDOW 秒內每有一個別人朝他出手，
## 挑目標時他就當作遠了這麼多公尺；自己連續追同一個人超過 FOCUS_SAME_TIME 秒也一樣。玩家才不會一直被三隻圍著打。
const FOCUS_WINDOW := 4.0
const FOCUS_PENALTY := 5.0
const FOCUS_SAME_TIME := 8.0
## 別人的落點離他這麼近（加上攻擊圈半徑）就算是朝他出手。
const FOCUS_AIM_MARGIN := 1.0
## 挑目標時，開著果凍護盾（看得到泡泡）的人當作遠了幾公尺；已經盯上的人近幾公尺（才不會兩個人之間來回換）。
const SHIELDED_PENALTY := 4.0
const STICKY_BONUS := 1.5
## 血剩這個比例以下就算殘血（再挨一下就倒）。
const LOW_HP_RATIO := 0.5
## 用道具的規則（都只看打得到的敵人）：
## 果凍護盾：有人的落點圈罩到我（反應時間過後），或放得出跳斬的敵人近到這個距離以內。
const SHIELD_NEAR_DISTANCE := 3.0
## 彈簧：跳斬冷卻還剩超過這個比例，而且目標在「最遠射程 × 這個比例」內才用（用完馬上能再砍）。
const SPRING_COOLDOWN_RATIO := 0.5
const SPRING_RANGE_RATIO := 1.3
## 黏液地雷：有敵人在這個距離內、正朝我跑過來（朝我的速度超過移動速度的這個比例）＝被追。
const MINE_CHASE_DISTANCE := 4.5
const MINE_CHASE_SPEED_RATIO := 0.4
## 震地：震地半徑 × 這個比例以內有敵人才用（太邊緣的推不太動）。
const QUAKE_RANGE_RATIO := 0.8
## 繞木箱與石頭：要走的方向前面這麼遠（從身體邊緣算，公尺）有東西擋著，就轉一個小角度再看，轉到走得過去為止。
const STEER_LOOKAHEAD := 1.0
## 身體跟石頭之間多留多少（公尺）。
const STEER_GAP := 0.08
## 一次多轉幾度、最多轉幾次（左右兩邊都試）。
const STEER_TURN_DEG := 15.0
const STEER_TURNS := 9
## 挑了一邊就繞這一邊，至少這麼久才會換邊，不會在柱子前面左右抖。
const STEER_COMMIT_TIME := 0.7
## 卡住偵測：想往同一邊走（加總超過一半）卻每 STUCK_CHECK_TIME 秒移動不到 STUCK_MIN_MOVE 公尺，就往隨機側邊走 UNSTICK_TIME 秒。
const STUCK_CHECK_TIME := 0.5
const STUCK_MIN_MOVE := 0.15
const UNSTICK_TIME := 0.5

## 冷卻中跟目標的距離超過「想保持的距離 × 這個比例」就靠過去，不在遠處空繞。
const FAR_RATIO := 1.25
## 換邊繞的時候，有這麼多機率挑好角度那一邊（其餘隨便，才不會每次都一樣）。
const GOOD_SIDE_CHANCE := 0.65
## 看到有人打空之後這麼多秒內都算在罰他；瞄準時間縮成幾成。
const PUNISH_WINDOW := 1.2
const PUNISH_AIM_TIME_SCALE := 0.5
## 被圍：這麼近之內有 2 個以上打得到的人（血還多就要 3 個），跳到離大家最遠的地方；試幾個方向、跳射程的幾成。
const CROWD_DISTANCE := 3.2
const CROWD_HURT_RATIO := 0.6
const CROWD_JUMP_DIRECTIONS := 12
const CROWD_JUMP_RATIO := 0.85
const CROWD_WAIT := 3.0
## 挑目標時，他身邊這麼近每多一個別人就當作遠了幾公尺（不要全部擠成一團）。
const CROWD_PENALTY := 1.0
## 洞（Hazard）旁邊：走路時身體邊緣再多留幾公尺、往前看幾公尺；跳斬落點離洞邊至少幾公尺。
const HAZARD_MARGIN := 0.35
const HAZARD_LOOKAHEAD := 1.0
const HAZARD_LANDING_MARGIN := 0.7
## 發呆多久一次：照 daze_interval 乘上這個範圍裡隨機的倍數。
const DAZE_SPREAD := Vector2(0.6, 1.4)
## 把人往危險的地方砸（AIProfile.slam_chance）：繞著目標看幾個方向、沿著擊飛的路每隔幾公尺看一點。
const SLAM_DIRECTIONS := 12
const SLAM_STEP := 1.4
## 各種下場值幾分：撞上尖刺牆、飛進洞／火／木桶、落在毒圈外。
const SLAM_SPIKES := 3.0
const SLAM_HAZARD := 3.0
const SLAM_OUTSIDE := 2.0
## 落點往反方向挪多少：攻擊圈半徑的幾成，最多幾公尺（挪太多會砸不到）。
const SLAM_OFFSET_RATIO := 0.55
const SLAM_OFFSET_MAX := 1.1
## 瞄準中每隔幾秒重算一次要往哪邊砸。
const SLAM_REFRESH := 0.3
## 尖刺牆那支機關的檔名（撞牆會扣血的場地才值得往牆上砸）。
const SPIKES_SCRIPT := "spikes.gd"
## 有人砸空之後這麼多秒內都算「剛砸空」（AIProfile.open_wait_scale）。
const WHIFF_WINDOW := 1.0
## 躲落點圈：往外跑的方向前面這麼遠是洞、火、圈外，就改走偏一點的方向（依序試這幾個角度，左右都試）。
const DODGE_LOOKAHEAD := 1.6
const DODGE_TURNS_DEG: Array[float] = [40.0, 75.0, 110.0]
## 雞腿：血不滿就去撿；滿血的看 AIProfile.snatch_chance 擲一次骰子（對手有人缺血就多加這麼多，雞腿離那個人比離我近再加一次）。
## 血剩 LOW_HP_RATIO 以下、雞腿在這麼近以內：放下手邊的事先去吃。其他時候只在冷卻中順路撿，不會丟下戰鬥整場追。
const SNATCH_HURT_BONUS := 0.2
const CHICKEN_RUSH_DISTANCE := 6.0

var _character: SlimeCharacter
var _cfg: GameConfig
var _profile: AIProfile
var _zone: SafeZone
var _target: SlimeCharacter
var _retarget_left := 0.0
var _aim_left := 0.0
var _aim_error := Vector3.ZERO
var _strafe_sign := 1.0
var _strafe_left := 0.0
var _wander_point := Vector3.ZERO
## 目前正在應對的威脅（別人的跳斬），以及決定要不要閃。
var _threat: SlimeCharacter
var _will_dodge := false
var _dodge_delay := 0.0
## 卡住偵測：上次記下的位置、過了多久；脫困中往哪走、還剩幾秒。
var _stuck_from := Vector3.ZERO
var _stuck_timer := 0.0
## 這段時間想走的方向加總（公尺方向 × 秒）：在邊界上來回抖會互相抵銷，不算卡住。
var _stuck_intent := Vector3.ZERO
var _unstick_direction := Vector3.ZERO
var _unstick_left := 0.0
## 繞東西時走哪一邊（1 或 -1）、還要守著這一邊幾秒。
var _steer_side := 1.0
var _steer_commit := 0.0
## 上一幀 AI 想走的方向（繞木箱、脫困之前），卡住偵測用。
var _last_move := Vector3.ZERO
## 對戰時鐘（這隻電腦自己數的秒數）與觀察到的事：誰最後一次出手在第幾秒、
## 誰（被打的人 → {出手的人: 第幾秒}）最近被別人朝著出手。
var _clock := 0.0
var _last_slash_at := {}
var _attacked_by := {}
## 現在這個目標連續追了幾秒。
var _same_target_time := 0.0
## 放得出跳斬之後過了幾秒（還沒出手）。
var _ready_time := 0.0
## 這一幀要待在哪個圈裡（_update_safe_circle 算），以及是不是已經貼到圈邊（回圈內最優先）。
var _safe_center := Vector3.ZERO
var _safe_radius := INF
var _zone_urgent := false
## 上次掃到的、打得到的敵人，幾秒後再掃；正在跳斬的別人（出手時記下來，落地就拿掉）。
var _enemies: Array[SlimeCharacter] = []
var _scan_left := 0.0
var _casters: Array[SlimeCharacter] = []
## 找不到目標時，過幾秒再找。
var _search_wait := 0.0
## 還要罰他（_target）幾秒。
var _punish_left := 0.0
## 被圍之後幾秒內不再判斷要不要跳開。
var _crowd_wait := 0.0
## 幾秒後開始發呆、還要發呆幾秒。
var _daze_in := INF
var _daze_left := 0.0
## 同隊輪流（TeamTurns）還沒輪到我：這段時間不抓落地硬直搶著出手。
var _turn_hold := 0.0
## 誰最後一次砸空是第幾秒。
var _whiffed_at := {}
## 這一下要把目標往哪邊砸（零向量是照平常瞄）、幾秒後重算、這一次瞄準擲到要不要挑落點。
var _slam_direction := Vector3.ZERO
var _slam_refresh := 0.0
var _slam_on := false
## 每一隻雞腿（instance id）滿血時要不要去搶，一隻擲一次。
var _snatch := {}


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "AIController 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	process_priority = -10
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_pick_wander_point()
	add_to_group(GROUP)
	_scan_left = randf() * SCAN_INTERVAL
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.character_hit.connect(_on_character_hit)


## 由 GameManager 把安全區與打法交進來。
func setup(safe_zone: SafeZone, profile: AIProfile) -> void:
	_zone = safe_zone
	_profile = profile
	# 打進羅馬的對手照這一站的強度階再調一次；代打玩家不調。
	var gm := _character.get_parent() as GameManager
	if gm != null and not gm.station.is_empty() and _character != gm.player:
		_profile = profile.for_tier(AIProfile.station_tier(gm.station))
	_retarget_left = randf() * _profile.retarget_interval
	if _character.signature != null:
		_character.signature.keep_safe = _landing_inside_zone
	_plan_daze()


func _process(delta: float) -> void:
	assert(_zone != null and _profile != null, "AIController 要先呼叫 setup()")
	_character.move_input = Vector2.ZERO
	_update_memory(delta)
	if not _character.can_act():
		# 倒下就放掉目標，把位子讓給別人盯；復活後重挑。
		if not _character.is_alive():
			_target = null
		_stuck_timer = 0.0
		_stuck_intent = Vector3.ZERO
		_unstick_left = 0.0
		return

	_update_stuck(delta)
	_update_target(delta)
	_update_strafe(delta)

	_update_safe_circle()
	# 有自己一套走法的對手（炸彈兵）：這一幀他自己處理完了。
	if _character.kind != null and _character.kind.think(self, delta):
		return
	# 突然死亡剛解鎖：先走位（繞著目標、太近就退開），不出手。
	if _target != null and SuddenDeath.is_opening(get_tree()):
		var gap := _target.global_position - _character.global_position
		var ahead := Vector3(gap.x, 0.0, gap.z).normalized()
		var around := _cooldown_move(Vector2(gap.x, gap.z).length(), ahead, Vector3(-ahead.z, 0.0, ahead.x) * _strafe_sign)
		_set_move(_by_priority(around, _zone_return_direction(), _dodge_direction(delta)))
		return
	if _is_dazed(delta):
		_character.slash.cancel_aim()
		_set_move(_by_priority(Vector3.ZERO, _zone_return_direction(), Vector3.ZERO))
		return
	if _jump_over_sweep(delta):
		return
	var dodge_move := _dodge_direction(delta)
	if _jump_out_of_danger(dodge_move) or _jump_out_of_crowd():
		return
	_use_item_if_useful()
	if _character.skill != null and _character.skill.should_auto_use() and _character.skill.request():
		return
	if dodge_move == Vector3.ZERO and _use_signature():
		return
	var zone_move := _zone_return_direction()
	# 矛還插在地上：先走過去拔。
	if _character.signature != null and _character.signature.errand() != Vector3.INF:
		_character.slash.cancel_aim()
		_set_move(_by_priority(_walk_to(_character.signature.errand()), zone_move, dodge_move))
		return
	# 必殺球出現時，離球最近的幾隻去搶（其他照常打人）。
	if _chase_orb(delta, zone_move, dodge_move):
		return
	if _seek_loot(zone_move, dodge_move) or _rush_chicken(zone_move, dodge_move):
		return
	if _target == null:
		var idle_move := _pickup_direction()
		# 沒人可打、附近也沒東西可撿：射程內有木箱、身上沒道具，就打木箱拿問號箱。
		var crate := _crate_to_smash() if idle_move == Vector3.ZERO else null
		if crate != null:
			_aim_at_crate(delta, crate)
			_set_move(_by_priority(Vector3.ZERO, zone_move, dodge_move))
			return
		_character.slash.cancel_aim()
		if idle_move == Vector3.ZERO:
			idle_move = _wander_direction()
		_set_move(_by_priority(_stay_home(idle_move), zone_move, dodge_move))
		return

	var to_target := _target.global_position - _character.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / maxf(distance, 0.001)
	var sideways := Vector3(-toward.z, 0.0, toward.x) * _strafe_sign
	var move := Vector3.ZERO

	if _character.can_slash() and _should_engage():
		move = _update_attack(delta, distance, toward, sideways)
	else:
		_character.slash.cancel_aim()
		move = _cooldown_move(distance, toward, sideways)

	_set_move(_by_priority(move, zone_move, dodge_move))


## 給 EnemyKind.think 用：往 direction（長度 0～1）走，照樣會回圈內、繞開石頭、躲炸彈與洞。
func go(direction: Vector3) -> void:
	_character.slash.cancel_aim()
	_set_move(_by_priority(direction, _zone_return_direction(), Vector3.ZERO))


## 給 EnemyKind.think 用：不瞄了，現在就往 at 跳（照樣有準頭、會預判，不跳到圈外與洞裡）。回傳有沒有跳出去。
func leap_at(at: SlimeCharacter) -> bool:
	_character.slash.cancel_aim()
	_target = at
	_aim_error = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * _profile.aim_error
	_plan_slam()
	var landing := _character.slash.clamp_target(_attack_point(_character.flat_distance_to(at.global_position)))
	return not _landing_is_deadly(landing) and _character.slash.release_toward(landing - _character.global_position)


## 給 EnemyKind.think 用：照一般電腦的判斷，現在是不是該出手了（有目標、愣夠了、同隊也輪到他）。
func wants_to_slash() -> bool:
	return _target != null and (_character.slash.is_aiming or _should_engage())


## 現在盯著誰；沒有就是 null。
func current_target() -> SlimeCharacter:
	return _target


## 冷卻中（或復活無敵還放不出來、還在等對手露出破綻）：太近就退開，太遠就靠過去，其餘時間繞著目標走。
## 附近有還沒拿過的技能書（或身上沒道具時的問號箱）就先去撿。
func _cooldown_move(distance: float, toward: Vector3, sideways: Vector3) -> Vector3:
	var pickup_move := _pickup_direction()
	if pickup_move != Vector3.ZERO:
		return pickup_move
	var keep_distance := _character.stats.slash_range * _profile.keep_distance_ratio
	if distance < keep_distance:
		return _stay_home((sideways * 0.6 - toward).normalized())
	if distance > keep_distance * FAR_RATIO:
		return _stay_home((sideways * 0.6 + toward).normalized())
	return _stay_home(sideways)


## 走到 point，到了就停。
func _walk_to(point: Vector3) -> Vector3:
	var offset := point - _character.global_position
	offset.y = 0.0
	return offset.normalized() if offset.length() > 0.4 else Vector3.ZERO


# ---------- 成名技 ----------

## 躲紅區時多跑出幾公尺；躲紅區比躲落點圈容易看懂，機率加這麼多；震波到之前幾秒要離地（再加上蹲下的時間就是起跳的時機）。
const MOVE_DODGE_MARGIN := 0.6
const MOVE_DODGE_BONUS := 0.35
const WAVE_AIR_AHEAD := 0.144
## 挑目標：算兩殺、三殺的人每多一殺近幾公尺；露出破綻近幾公尺；正面舉著盾遠幾公尺。
const WORTH_PULL := 1.0
const EXPOSED_PULL := 3.0
const BLOCKING_PENALTY := 3.0
## 盾牌後面多遠是好落點。
const BEHIND_SHIELD := 1.2

var _dodging_move: SignatureMove
var _dodging_cast := 0
var _will_dodge_move := false
var _move_dodge_delay := 0.0


## 自己有成名技、時機又對，就出招。
func _use_signature() -> bool:
	var move := _character.signature
	if move == null or not move.can_start():
		return false
	var at := move.opening(_enemies.filter(_can_be_hit))
	return at != null and move.start(at)


## 紅區罩到我：每一招擲一次骰子，反應時間過後往外跑；震波要等快掃到才跳起來。
func _dodge_move_direction(delta: float) -> Vector3:
	var here := _character.global_position
	for node in get_tree().get_nodes_in_group(SignatureMove.GROUP):
		var move := node as SignatureMove
		if move == _character.signature or not (move.hits_allies() or move._character.is_foe(_character)) or not move.is_threatening() or move.area == null or not move.area.contains(here, MOVE_DODGE_MARGIN):
			continue
		if move != _dodging_move or move.casts != _dodging_cast:
			_dodging_move = move
			_dodging_cast = move.casts
			_will_dodge_move = randf() < _profile.dodge_chance + MOVE_DODGE_BONUS
			_move_dodge_delay = _profile.dodge_reaction
		_move_dodge_delay -= delta
		if not _will_dodge_move or _move_dodge_delay > 0.0:
			return Vector3.ZERO
		var wave_in := move.wave_reaches_in(here)
		if wave_in < INF and _character.can_slash():
			if wave_in <= _character.slash.next_windup_time() + WAVE_AIR_AHEAD:
				_character.slash.release_toward(_landing_inside_zone(here + move.area.way_out(here) * 2.0) - here)
			return Vector3.ZERO
		return move.area.way_out(here)
	return Vector3.ZERO


var _sweep_hazard: Hazard
var _sweep_id := 0
var _will_jump_sweep := false
var _sweep_delay := 0.0


## 機關有東西貼著地掃過來（Hazard.sweep_reaches_in，滾木、衝出來的牛）：每掃一次擲一次骰子，反應時間過後，等快掃到才原地跳起來。
## 跟躲冠軍震波是同一套算法。沒有這種機關就什麼都不做。
func _jump_over_sweep(delta: float) -> bool:
	var here := _character.global_position
	for node in get_tree().get_nodes_in_group(Hazard.GROUP):
		var hazard := node as Hazard
		var sweep_in := hazard.sweep_reaches_in(here)
		if sweep_in == INF:
			continue
		if hazard != _sweep_hazard or hazard.sweep_id() != _sweep_id:
			_sweep_hazard = hazard
			_sweep_id = hazard.sweep_id()
			_will_jump_sweep = randf() < _profile.dodge_chance + MOVE_DODGE_BONUS
			_sweep_delay = _profile.dodge_reaction
		_sweep_delay -= delta
		if not _will_jump_sweep or _sweep_delay > 0.0 or not _character.can_slash():
			return false
		if sweep_in > _character.slash.next_windup_time() + WAVE_AIR_AHEAD:
			return false
		return _character.slash.release_toward(_landing_inside_zone(here + _character.facing) - here)
	return false


# ---------- 趁人落地收招 ----------

## 附近有人跳斬打空：現在跳得過去，就看機率決定要不要馬上罰他。已經夠多隻盯著他就算了。
func _on_slash_landed(attacker: SlimeCharacter, _at: Vector3, victims: Array, _kills: int) -> void:
	if victims.is_empty():
		_whiffed_at[attacker] = _clock
	if attacker == _character or not victims.is_empty() or _punish_left > 0.0 or not _character.can_slash() or not _is_valid_enemy(attacker):
		return
	if _character.flat_distance_to(attacker.global_position) > _character.stats.slash_range * _profile.attack_range_ratio:
		return
	if randf() >= _profile.punish_chance or _watchers_of(attacker) >= roundi(_profile.max_on_target):
		return
	if _target != attacker:
		_character.slash.cancel_aim()
		_same_target_time = 0.0
	_target = attacker
	_retarget_left = maxf(_retarget_left, PUNISH_WINDOW)
	_punish_left = PUNISH_WINDOW


# ---------- 人多時 ----------

## 被圍住（近處好幾個人）而且放得出跳斬：看機率決定，跳到離大家最遠、在圈內、沒有炸彈的地方。
func _jump_out_of_crowd() -> bool:
	if _crowd_wait > 0.0 or not _character.can_slash() or _character.slash.finisher.is_active():
		return false
	var near := 0
	for other in _enemies:
		if _can_be_hit(other) and _character.flat_distance_to(other.global_position) < CROWD_DISTANCE:
			near += 1
	if near < (2 if _character.health.ratio() <= CROWD_HURT_RATIO else 3):
		return false
	_crowd_wait = CROWD_WAIT
	if randf() >= _profile.escape_chance:
		return false
	var here := _character.global_position
	var best := here
	var best_gap := CROWD_DISTANCE
	for k in CROWD_JUMP_DIRECTIONS:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / CROWD_JUMP_DIRECTIONS)
		var wanted := here + direction * _character.stats.slash_range * CROWD_JUMP_RATIO
		var landing := _character.slash.clamp_target(_landing_inside_zone(wanted))
		if _landing_is_deadly(landing):
			continue
		var gap := INF
		for other in _enemies:
			gap = minf(gap, other.flat_distance_to(landing))
		if gap > best_gap:
			best_gap = gap
			best = landing
	if best == here:
		return false
	_character.slash.cancel_aim()
	return _character.slash.release_toward(best - here)


## 除了我，還有幾隻電腦正盯著他。
func _watchers_of(other: SlimeCharacter) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(GROUP):
		var controller := node as AIController
		if controller != self and controller._target == other and controller._character.is_alive():
			count += 1
	return count


## 他身邊（CROWD_DISTANCE 內）除了我還有幾個人。
func _neighbors_of(other: SlimeCharacter) -> int:
	var count := 0
	for third in _enemies:
		if third != other and other.flat_distance_to(third.global_position) < CROWD_DISTANCE:
			count += 1
	return count


# ---------- 發呆（低難度） ----------

func _plan_daze() -> void:
	_daze_in = _profile.daze_interval * randf_range(DAZE_SPREAD.x, DAZE_SPREAD.y) if _profile.daze_time > 0.0 else INF


## 每隔一陣子站著不動一下；被打到就醒（_on_character_hit）。
func _is_dazed(delta: float) -> bool:
	if _daze_left > 0.0:
		_daze_left -= delta
		return true
	_daze_in -= delta
	if _daze_in > 0.0:
		return false
	_plan_daze()
	_daze_left = _profile.daze_time * randf_range(DAZE_SPREAD.x, DAZE_SPREAD.y)
	return true


func _on_character_hit(victim: SlimeCharacter, _attacker: SlimeCharacter, _damage: int, _lethal: bool) -> void:
	if victim == _character:
		_daze_left = 0.0


## 移動的優先順序：貼到圈邊時回安全區 > 閃落點圈 > 其他（追擊、繞圈、撿書、閒晃）。
## 快到圈邊（zone_move 不是零）時，閃避與其他移動都去掉往外的那一份、沿著圈邊滑，其他移動再往內帶一點。
func _by_priority(normal_move: Vector3, zone_move: Vector3, dodge_move: Vector3) -> Vector3:
	if _zone_urgent and zone_move != Vector3.ZERO:
		return zone_move
	if zone_move == Vector3.ZERO:
		return dodge_move if dodge_move != Vector3.ZERO else normal_move
	if dodge_move != Vector3.ZERO:
		var slide := _without_outward(dodge_move, zone_move)
		return slide.normalized() if slide.length() > 0.2 else zone_move
	return (_without_outward(normal_move, zone_move) + zone_move * ZONE_INWARD_SHARE).normalized()


## 去掉 move 裡往圈外的那一份（inward 是往圓心的方向，長度 1）。
func _without_outward(move: Vector3, inward: Vector3) -> Vector3:
	return move - inward * minf(move.dot(inward), 0.0)


## 冷卻好了要不要現在就打：先愣一下（hesitation，難度用）；目標有破綻（剛跳完還在冷卻、暈著、殘血）馬上打，
## 不然等到 engage_patience 秒過了才主動出手。身上有三連斬、正要罰打空的人就不等。
func _should_engage() -> bool:
	if _character.kind != null and not _character.kind.ready_to_attack():
		return false
	if _character.slash.is_aiming or _character.slash.finisher.is_active() or _punish_left > 0.0:
		return true
	var wait := _profile.hesitation
	# 目標落地硬直、暈著、剛砸空：不愣那麼久，抓這個空檔出手（同隊還沒輪到就照常等）。
	if _turn_hold <= 0.0 and _is_vulnerable(_target):
		wait *= _profile.open_wait_scale
	if _ready_time < wait:
		return false
	if _ready_time >= _profile.engage_patience:
		return true
	return _is_open(_target)


## 現在打他幾乎躲不掉：落地收招中、暈著、或剛砸空。
func _is_vulnerable(other: SlimeCharacter) -> bool:
	if other.state == SlimeCharacter.State.RECOVERY or other.state == SlimeCharacter.State.STUNNED:
		return true
	return _clock - float(_whiffed_at.get(other, -INF)) < WHIFF_WINDOW


## 有破綻：跳斬用光了還在冷卻、暈著、或血剩一擊。
func _is_open(other: SlimeCharacter) -> bool:
	return (
		_is_cooling_down(other) or other.state == SlimeCharacter.State.STUNNED or _is_exposed(other)
		or other.health.ratio() <= LOW_HP_RATIO
	)


func _is_exposed(other: SlimeCharacter) -> bool:
	return other.signature != null and other.signature.is_exposed()


## 他現在一格跳斬都沒有，放不出來（照他自己的存幾格、幾秒回一格算）。
func _is_cooling_down(other: SlimeCharacter) -> bool:
	return not other.slash.is_ready()


## 穩健：離圈心太遠就往圈心靠；其他打法照原本的方向。
func _stay_home(move: Vector3) -> Vector3:
	if _profile.style != AIProfile.Style.STEADY:
		return move
	var to_center := _home_center() - _character.global_position
	to_center.y = 0.0
	var distance := to_center.length()
	if distance <= minf(_profile.home_radius, _safe_radius):
		return move
	return (to_center / distance + move * 0.4).normalized()


## 穩健守的地方：平常是圈心；人多時每隻偏一點（home_offset），才不會全部擠在正中間。
func _home_center() -> Vector3:
	var circle := minf(_safe_radius, ArenaBounds.radius)
	var stretch := ArenaBounds.axes_of(1.0)
	var room_x := maxf(circle * stretch.x - ZONE_RETURN_MARGIN - _profile.home_radius, 0.0)
	var room_z := maxf(circle * stretch.y - ZONE_RETURN_MARGIN - _profile.home_radius, 0.0)
	return _safe_center + Vector3(_profile.home_offset.x, 0.0, _profile.home_offset.y) * Vector3(room_x, 0.0, room_z)


## 冷卻好了：不在射程就衝過去；在射程內就瞄準一小段時間後出手。回傳這一幀要往哪走。
func _update_attack(delta: float, distance: float, toward: Vector3, sideways: Vector3) -> Vector3:
	var slash := _character.slash
	var attack_range := _character.stats.slash_range * _attack_range_ratio()
	if not slash.is_aiming:
		if distance > attack_range:
			return toward
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max) * _aim_time_scale()
		_aim_error = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * _profile.aim_error
		_plan_slam()

	_slam_refresh -= delta
	if _slam_on and _slam_refresh <= 0.0:
		_slam_refresh = SLAM_REFRESH
		_slam_direction = _slam_direction_for(_target)
	slash.update_aim(_attack_point(distance))
	_aim_left -= delta
	# 落點是炸彈預告圈：先不放，繼續瞄到目標離開那裡。
	if _aim_left <= 0.0 and not _landing_is_deadly(slash.aim_target):
		slash.release()
	return (toward * 0.5 + sideways * 0.5).normalized()


## 要打目標該跳到哪：預判的位置加上準頭，矛兵那種再自己挪一下，最後拉回圈內。
func _attack_point(distance: float) -> Vector3:
	var point := _predicted_position(distance) + _aim_error
	# 要把他往 _slam_direction 砸：落在他的另一側（打飛的方向是從落點往他身上）。
	if _slam_direction != Vector3.ZERO:
		point -= _slam_direction * minf(_character.slash.next_cast_radius() * SLAM_OFFSET_RATIO, SLAM_OFFSET_MAX)
	return _landing_inside_zone(_character.kind.aim_point(point) if _character.kind != null else point)


## 開始瞄準（或直接起跳）時擲一次骰子：這一下要不要挑「把人往危險的地方砸」的落點。沒有圓圈的跳法（矛兵的刺）不挑。
func _plan_slam() -> void:
	_slam_on = _target != null and randf() < _profile.slam_chance and _character.slash.next_cast_radius() > 0.5
	_slam_refresh = SLAM_REFRESH
	_slam_direction = _slam_direction_for(_target) if _slam_on else Vector3.ZERO


## 把 other 往哪個方向打飛最划算（長度 1）；每個方向都沒有危險的東西就是零向量。
## 沿著擊飛的路看：先撞到圍牆而且這一場有尖刺牆、飛過洞／火／木桶、停下來的地方在毒圈外（圈還蓋住整個地板就不算）。
func _slam_direction_for(other: SlimeCharacter) -> Vector3:
	if other == null or not is_instance_valid(other):
		return Vector3.ZERO
	var tree := get_tree()
	var from := other.global_position
	from.y = 0.0
	var knock := _cfg.knockback_distance * (other.kind.knock_taken() if other.kind != null else 1.0)
	var spiked := false
	for node in tree.get_nodes_in_group(Hazard.GROUP):
		var script := node.get_script() as Script
		spiked = spiked or (script != null and script.resource_path.ends_with(SPIKES_SCRIPT))
	var zone_matters := not _covers_floor(_safe_center, _safe_radius)
	var best := Vector3.ZERO
	var best_score := 0.0
	for k in SLAM_DIRECTIONS:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / SLAM_DIRECTIONS)
		var score := 0.0
		var wall := ArenaBounds.distance_to_wall(from, direction, _cfg.body_radius)
		var reach := minf(knock, wall)
		var travelled := SLAM_STEP
		while travelled <= reach and score == 0.0:
			if Hazard.deadly_at(tree, from + direction * travelled, 0.0) != null:
				# 越近越穩（準頭有偏差，遠的容易擦過去）。
				score = SLAM_HAZARD * (1.0 - 0.4 * travelled / knock)
			travelled += SLAM_STEP
		if score == 0.0 and spiked and wall < knock:
			score = SLAM_SPIKES * (1.0 - 0.4 * wall / knock)
		if score == 0.0 and zone_matters and not ArenaBounds.oval_contains(_safe_center, _safe_radius, from + direction * reach):
			score = SLAM_OUTSIDE
		# 我得落在他的另一側：那裡是洞、炸彈圈或圈外就不行。
		var landing := from - direction * SLAM_OFFSET_MAX
		if score > best_score and not _landing_is_deadly(landing) and ArenaBounds.oval_contains(_safe_center, _safe_radius, landing, ZONE_LANDING_MARGIN):
			best_score = score
			best = direction
	return best


func _landing_is_deadly(point: Vector3) -> bool:
	# 落點被石頭推到旁邊時，可能剛好推出圈：那一下不跳。
	if not ArenaObstacles.blocks.is_empty() and not _zone.is_inside(point):
		return true
	return _is_hole(point) or SuddenDeathBomb.danger_at(get_tree(), point, _cfg.body_radius) != null


## 跳到這裡會掉進洞。
func _is_hole(point: Vector3) -> bool:
	return Hazard.deadly_at(get_tree(), point, _character.solid_radius()) != null


## 預判：目標現在的位置＋他的速度 × 我跳過去要花的時間 × 預判程度。
## 目標正在跳斬：地上看得到他的落點圈，看到（反應時間）之後就瞄他會落下來的地方。
func _predicted_position(distance: float) -> Vector3:
	# 他留了假人：以為他還站在那裡。
	if _target.lure_point != Vector3.INF:
		return _target.lure_point
	if _target.blocks_from(_character.global_position):
		return _target.global_position - _target.facing * BEHIND_SHIELD
	var lead_time := _character.slash.lead_time_for(distance)
	if _target.slash.is_casting() and _clock - float(_last_slash_at.get(_target, _clock)) >= _profile.dodge_reaction:
		return _target.global_position.lerp(_target.slash.cast_target, _profile.lead_factor)
	var target_velocity := _target.velocity if _target.state == SlimeCharacter.State.FREE else Vector3.ZERO
	return _target.global_position + target_velocity * lead_time * _profile.lead_factor


func _update_target(delta: float) -> void:
	_retarget_left -= delta
	# 目標死了或進了無敵（打不到），就放掉重挑。
	var target_lost := _target == null or not _target.is_alive() or _target.is_invulnerable()
	if not target_lost and _retarget_left > 0.0:
		return
	_search_wait -= delta
	if _search_wait > 0.0:
		return
	_scan()
	_retarget_left = _profile.retarget_interval
	var previous := _target
	_target = null
	var best := INF
	# 復活無敵中的人打不到，不在名單裡；已經有夠多隻盯著的人留給他們。
	for other in _enemies:
		if _watchers_of(other) >= roundi(_profile.max_on_target):
			continue
		var score := _target_score(other, previous)
		if score < best:
			best = score
			_target = other
	_search_wait = SCAN_INTERVAL if _target == null else 0.0
	if _target != previous:
		_same_target_time = 0.0


## 這個人多適合當目標，換算成「離我幾公尺」，越小越好。
func _target_score(other: SlimeCharacter, previous: SlimeCharacter) -> float:
	var score := _character.flat_distance_to(other.global_position) - other.target_pull
	score -= _profile.low_hp_weight * (1.0 - other.health.ratio())
	if _is_cooling_down(other):
		score -= _profile.punish_weight
	if other.items.has_shield():
		score += SHIELDED_PENALTY
	if other == previous:
		score += FOCUS_PENALTY if _same_target_time > FOCUS_SAME_TIME else -STICKY_BONUS
	score += CROWD_PENALTY * _neighbors_of(other)
	if _is_exposed(other):
		score -= EXPOSED_PULL
	if other.blocks_from(_character.global_position):
		score += BLOCKING_PENALTY
	var attackers: Dictionary = _attacked_by.get(other, {})
	for attacker: SlimeCharacter in attackers:
		if attacker != _character and _clock - float(attackers[attacker]) < FOCUS_WINDOW:
			score += FOCUS_PENALTY
	return score


## 有人出手：記下時間，以及他這一下朝著誰。
func _on_slash_started(attacker: SlimeCharacter, at: Vector3) -> void:
	_last_slash_at[attacker] = _clock
	if attacker != _character and not _casters.has(attacker):
		_casters.append(attacker)
	var reach := attacker.slash.cast_radius() + FOCUS_AIM_MARGIN
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == attacker or not other.is_alive():
			continue
		var area := attacker.slash.cast_area()
		if other.flat_distance_to(at) > reach if area == null else not area.contains(other.global_position, FOCUS_AIM_MARGIN):
			continue
		if not _attacked_by.has(other):
			_attacked_by[other] = {}
		_attacked_by[other][attacker] = _clock


## 每幀更新觀察：時鐘、追同一個人多久、能出手多久了。
func _update_memory(delta: float) -> void:
	_clock += delta
	_same_target_time += delta
	_ready_time = _ready_time + delta if _character.can_slash() else 0.0
	_punish_left = maxf(_punish_left - delta, 0.0)
	_crowd_wait = maxf(_crowd_wait - delta, 0.0)
	_turn_hold = maxf(_turn_hold - delta, 0.0)
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan()


## 掃一次全場：留下打得到的敵人（活著、不在復活無敵）。
func _scan() -> void:
	_scan_left = SCAN_INTERVAL
	_enemies.clear()
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if _is_valid_enemy(other):
			_enemies.append(other)


func _update_strafe(delta: float) -> void:
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_left = _profile.strafe_time * randf_range(0.55, 1.45)
		_strafe_sign = _good_side() if randf() < GOOD_SIDE_CHANCE else -_strafe_sign


## 往哪邊繞才會站到好角度：對手舉著盾就是他背後；不然是他的內側（打中會把他往圈外推）。
func _good_side() -> float:
	if _target == null:
		return -_strafe_sign
	var there := _target.global_position
	var wanted := there - _target.facing if _target.blocks_from(_character.global_position) else there + (_safe_center - there).normalized()
	var toward := there - _character.global_position
	return 1.0 if Vector3(-toward.z, 0.0, toward.x).dot(wanted - there) >= 0.0 else -1.0


## 有人的落點圈罩到我：擲一次骰子決定閃不閃，反應時間過後往圈外跑。不閃就回傳零向量。
func _dodge_direction(delta: float) -> Vector3:
	var move_away := _dodge_move_direction(delta)
	if move_away != Vector3.ZERO:
		return move_away
	var threat := _find_threat()
	if threat == null:
		_threat = null
		return Vector3.ZERO
	if threat != _threat:
		_threat = threat
		var chance := _profile.dodge_chance
		_will_dodge = randf() < chance
		_dodge_delay = _profile.dodge_reaction
	_dodge_delay -= delta
	if not _will_dodge or _dodge_delay > 0.0:
		return Vector3.ZERO
	if threat.slash.cast_area() != null:
		return _safe_dodge(threat.slash.cast_area().way_out(_character.global_position))
	var away := _character.global_position - threat.slash.cast_target
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	return _safe_dodge(away.normalized())


## 往 direction 躲會不會跑進洞、火、木桶、圈外或撞牆：會就改走偏一點、沒問題的方向（偏最少的先）。都不行就照原本的。
func _safe_dodge(direction: Vector3) -> Vector3:
	if _dodge_way_is_safe(direction):
		return direction
	for degrees in DODGE_TURNS_DEG:
		for side: float in [_strafe_sign, -_strafe_sign]:
			var turned := direction.rotated(Vector3.UP, deg_to_rad(degrees) * side)
			if _dodge_way_is_safe(turned):
				return turned
	return direction


func _dodge_way_is_safe(direction: Vector3) -> bool:
	var point := _character.global_position + direction * DODGE_LOOKAHEAD
	if not ArenaBounds.contains(point, _cfg.body_radius) or Hazard.deadly_at(get_tree(), point, _character.solid_radius()) != null:
		return false
	return _covers_floor(_safe_center, _safe_radius) or ArenaBounds.oval_contains(_safe_center, _safe_radius, point)


## 存兩格（實驗規則）：決定要閃、手上又有格子，就直接往圈外跳走（比用走的快），跟人留一格逃命一樣。
## 落點有炸彈就不跳，照舊用走的。回傳這一幀有沒有跳出去。
func _jump_out_of_danger(dodge_move: Vector3) -> bool:
	if _character.stats.slash_charges <= 1 or dodge_move == Vector3.ZERO or not _character.can_slash():
		return false
	var landing := _landing_inside_zone(_character.global_position + dodge_move * ESCAPE_JUMP_DISTANCE)
	if _landing_is_deadly(landing):
		return false
	_character.slash.cancel_aim()
	return _character.slash.release_toward(landing - _character.global_position)


func _find_threat() -> SlimeCharacter:
	for i in range(_casters.size() - 1, -1, -1):
		var other := _casters[i]
		if not other.slash.is_casting():
			_casters.remove_at(i)
			continue
		if not other.is_foe(_character):
			continue
		if other.slash.cast_area() != null:
			if other.slash.cast_area().contains(_character.global_position, _cfg.slash_hit_leniency + DODGE_MARGIN):
				return other
			continue
		# 對方吃了「變大」，這一下的攻擊圈比較大，要閃遠一點。
		var danger_radius := other.slash.cast_radius() + _cfg.slash_hit_leniency + DODGE_MARGIN
		if _character.flat_distance_to(other.slash.cast_target) < danger_radius:
			return other
	return null


## 這一幀要待在哪個圈裡：平常是 ZONE_LOOKAHEAD 秒後的圈（縮圈中圈邊在移動）；
## 下一圈（白線）快開始縮或正在縮，就是白線（縮圈途中圈一直蓋住白線，待在裡面就不會被掃到）。
func _update_safe_circle() -> void:
	if _zone.has_next and _zone.seconds_until_shrink() <= ZONE_PREMOVE_TIME:
		_safe_center = _zone.next_center
		_safe_radius = _zone.next_radius
	else:
		var later := _zone.match_elapsed() + ZONE_LOOKAHEAD
		_safe_center = _zone.center_at(later)
		_safe_radius = _zone.radius_at(later)
	# 已經貼到圈邊（照現在的圈或幾秒後的圈算都一樣）：回圈內最優先。
	var later_radius := minf(_zone.radius_at(_zone.match_elapsed() + ZONE_LOOKAHEAD), _zone.radius)
	var later_center := _zone.center_at(_zone.match_elapsed() + ZONE_LOOKAHEAD)
	_zone_urgent = not _covers_floor(_zone.center, _zone.radius) and (
		not ArenaBounds.oval_contains(later_center, later_radius, _character.global_position, ZONE_URGENT_MARGIN)
		or not ArenaBounds.oval_contains(_zone.center, _zone.radius, _character.global_position, ZONE_URGENT_MARGIN)
	)


## 快出要待的圈（或已經在圈外）：回傳離開圈邊的方向（圓的就是往圓心）。還在安全範圍內就回傳零向量。
func _zone_return_direction() -> Vector3:
	# 圈還蓋住整個地板（第一次縮之前）：站哪裡都安全，不用往圓心走。
	if _covers_floor(_safe_center, _safe_radius):
		return Vector3.ZERO
	var here := _character.global_position
	var stretch := ArenaBounds.axes_of(1.0)
	var margin := minf(ZONE_RETURN_MARGIN, _safe_radius * minf(stretch.x, stretch.y) * ZONE_RETURN_MAX_RATIO)
	if ArenaBounds.oval_contains(_safe_center, _safe_radius, here, margin):
		return Vector3.ZERO
	return ArenaBounds.oval_inward(_safe_center, _safe_radius, here)


## 這個圈是不是把整個地板（角色走得到的範圍）都蓋住了。
func _covers_floor(circle_center: Vector3, circle_radius: float) -> bool:
	# 橢圓壓成圓的比例來比；走得到的範圍在長的那一邊佔的比例最大，照那一邊算才不會漏。
	var center := ArenaBounds.to_round(circle_center)
	var long := maxf(ArenaBounds.half.x, ArenaBounds.half.y)
	var floor_radius := ArenaBounds.radius - _cfg.body_radius * (ArenaBounds.radius / long)
	return Vector2(center.x, center.z).length() + floor_radius <= circle_radius


## 跳斬的落點拉回要待的圈裡（離圈邊至少 ZONE_LANDING_MARGIN）：落地還在圈外會扣血。落點是洞就挪到洞邊。
## 只改落點不改目標，靠圈邊的人照樣打（攻擊圈夠大，落點往內拉一點還是砍得到）。
func _landing_inside_zone(point: Vector3) -> Vector3:
	if not ArenaBounds.oval_contains(_safe_center, _safe_radius, point, ZONE_LANDING_MARGIN):
		point = ArenaBounds.oval_clamp(_safe_center, _safe_radius, point, ZONE_LANDING_MARGIN)
	return Hazard.safe_point(get_tree(), point, HAZARD_LANDING_MARGIN)


## 搶寶：場上有想要的東西就先去拿，敵人近到 loot_fight_range 以內而且放得出跳斬才停下來打。
## 這一幀在這裡處理完就回傳 true。
func _seek_loot(zone_move: Vector3, dodge_move: Vector3) -> bool:
	if _profile.style != AIProfile.Style.COLLECTOR or _character.slash.finisher.is_active():
		return false
	if _target != null and _character.can_slash():
		if _character.slash.is_aiming or _character.flat_distance_to(_target.global_position) <= _profile.loot_fight_range:
			return false
	var move := _pickup_direction()
	if move == Vector3.ZERO:
		return false
	_character.slash.cancel_aim()
	_set_move(_by_priority(move, zone_move, dodge_move))
	return true


## 這隻雞腿要不要去拿：血不滿就要；滿血的擲一次骰子（強度階越高越會搶；對手有人缺血更想截走，雞腿離他比離我近再多一點）。
## snatch_chance 是負的（沒分級的電腦、代打玩家）完全不理雞腿。
func _wants_chicken(drop: CrowdDrop) -> bool:
	if _profile.snatch_chance < 0.0 or drop.id != &"chicken" or not drop.is_ready_to_use():
		return false
	if _character.health.ratio() < 1.0:
		return true
	var key := drop.get_instance_id()
	if not _snatch.has(key):
		var chance := _profile.snatch_chance
		var mine := _character.flat_distance_to(drop.global_position)
		for other in _enemies:
			if other.health.ratio() < 1.0:
				chance += SNATCH_HURT_BONUS * (2.0 if other.flat_distance_to(drop.global_position) < mine else 1.0)
				break
		_snatch[key] = randf() < chance
	return _snatch[key]


## 血剩一半以下、附近有雞腿：先去吃，吃到再打（已經在瞄準就把這一下打完）。這一幀在這裡處理完就回傳 true。
func _rush_chicken(zone_move: Vector3, dodge_move: Vector3) -> bool:
	if _profile.snatch_chance < 0.0 or _character.health.ratio() > LOW_HP_RATIO or _character.slash.is_aiming:
		return false
	var nearest := CHICKEN_RUSH_DISTANCE
	var move := Vector3.ZERO
	for node in get_tree().get_nodes_in_group(CrowdDrop.GROUP):
		var drop := node as CrowdDrop
		if drop.id != &"chicken" or not drop.is_ready_to_use() or not _zone.is_inside(drop.global_position):
			continue
		var distance := _character.flat_distance_to(drop.global_position)
		if distance < nearest:
			nearest = distance
			move = _walk_to(drop.global_position)
	if move == Vector3.ZERO:
		return false
	_set_move(_by_priority(move, zone_move, dodge_move))
	return true


## 最近一個「在附近、在安全區內、撿得起來」的東西的方向：自己還沒有的技能書，
## 或身上沒道具時的問號箱。沒有就回傳零向量。
func _pickup_direction() -> Vector3:
	var candidates: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		var pickup := node as BookPickup
		if not _character.inventory.has_book(pickup.book_type):
			candidates.append(pickup)
	if not _character.items.has_item():
		for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
			candidates.append(node as ItemBox)
	for node in get_tree().get_nodes_in_group(CrowdDrop.GROUP):
		if _wants_chicken(node as CrowdDrop):
			candidates.append(node as CrowdDrop)
	var nearest := _profile.pickup_seek
	var direction := Vector3.ZERO
	for pickup in candidates:
		if not _zone.is_inside(pickup.global_position):
			continue
		var offset := pickup.global_position - _character.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > 0.001 and distance < nearest:
			nearest = distance
			direction = offset / distance
	return direction


## 身上有道具就看情況用掉。跟玩家一樣只呼叫 items.use()。
func _use_item_if_useful() -> void:
	var items := _character.items
	if not items.has_item():
		return
	var should_use := false
	match items.held as PowerItem.Type:
		PowerItem.Type.SHIELD:
			should_use = (_threat != null and _dodge_delay <= 0.0) or _ready_enemy_near(SHIELD_NEAR_DISTANCE)
		PowerItem.Type.SPRING:
			should_use = (
				_target != null
				and _character.slash.ready_in() > _character.stats.slash_charge_time * SPRING_COOLDOWN_RATIO
				and _character.flat_distance_to(_target.global_position) < _character.stats.slash_range * SPRING_RANGE_RATIO
			)
		PowerItem.Type.MINE:
			should_use = _being_chased()
		PowerItem.Type.QUAKE:
			should_use = _nearest_enemy_distance(true) < _cfg.quake_radius * QUAKE_RANGE_RATIO
		PowerItem.Type.GROW:
			# 要出手前變大：冷卻好了、目標在出手距離內。
			should_use = (
				_target != null and _character.can_slash()
				and _character.flat_distance_to(_target.global_position) <= _character.stats.slash_range * _profile.attack_range_ratio
			)
	if should_use:
		items.use()


## 打得到的敵人：不同隊、活著、不在復活無敵。
func _is_valid_enemy(other: SlimeCharacter) -> bool:
	return _character.is_foe(other) and _can_be_hit(other)


## 名單（_enemies）是上一次掃到的，用之前再看一眼：他還活著、不在復活無敵。
func _can_be_hit(other: SlimeCharacter) -> bool:
	return other.is_alive() and not other.is_invulnerable()


## 最近一個打得到的敵人有多遠（沒有就是 INF）。grounded_only：只算站在地上的（震地推得到的）。
func _nearest_enemy_distance(grounded_only := false) -> float:
	var nearest := INF
	for other in _enemies:
		if not _can_be_hit(other):
			continue
		if grounded_only and not other.is_grounded():
			continue
		nearest = minf(nearest, _character.flat_distance_to(other.global_position))
	return nearest


## 這個距離內有沒有（算起來）冷卻好了、能出手的敵人。
func _ready_enemy_near(reach: float) -> bool:
	for other in _enemies:
		if not _can_be_hit(other) or _is_cooling_down(other):
			continue
		if _character.flat_distance_to(other.global_position) < reach:
			return true
	return false


## 被追：附近有敵人正朝我跑過來。
func _being_chased() -> bool:
	for other in _enemies:
		if not _can_be_hit(other) or other.state != SlimeCharacter.State.FREE:
			continue
		var offset := _character.global_position - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < 0.001 or distance > MINE_CHASE_DISTANCE:
			continue
		var closing_speed := other.velocity.dot(offset / distance)
		if closing_speed > other.current_move_speed() * MINE_CHASE_SPEED_RATIO:
			return true
	return false


func _wander_direction() -> Vector3:
	var reached := _character.flat_distance_to(_wander_point) < WANDER_REACH_DISTANCE
	# 閒晃的目的地被縮圈吃掉了也要重挑。
	if reached or not _zone.is_inside(_wander_point):
		_pick_wander_point()
	var offset := _wander_point - _character.global_position
	offset.y = 0.0
	return offset.normalized()


func _pick_wander_point() -> void:
	# 拿到安全區之後，閒晃的目的地只挑圈內的（已經預告了下一圈就挑白線裡的）。
	if _zone != null:
		_wander_point = _zone.random_point_safe(ZONE_RETURN_MARGIN + 1.0)
		return
	_wander_point = ArenaBounds.from_round(Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * ArenaBounds.radius * 0.7 * sqrt(randf()))


## 沒人可打時要去打的木箱：有出問號箱的模式、身上沒道具、放得出跳斬，射程內最近一個立著、在安全區裡的木箱。
func _crate_to_smash() -> Crate:
	if not _character.can_slash():
		return null
	if not _cfg.items_enabled() or _character.items.has_item():
		return null
	var reach := _character.stats.slash_range * _profile.attack_range_ratio
	var best: Crate = null
	for node in get_tree().get_nodes_in_group(Crate.GROUP):
		var crate := node as Crate
		if not crate.is_standing() or not _zone.is_inside(crate.global_position):
			continue
		var distance := _character.flat_distance_to(crate.global_position)
		if distance < reach:
			reach = distance
			best = crate
	return best


## 瞄木箱的正中間，瞄一小段時間後出手（跟打人一樣的瞄準時間）。
func _aim_at_crate(delta: float, crate: Crate) -> void:
	var slash := _character.slash
	if not slash.is_aiming:
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max)
	slash.update_aim(_landing_inside_zone(crate.global_position))
	_aim_left -= delta
	if _aim_left <= 0.0 and not _is_hole(slash.aim_target):
		slash.release()


## 卡住偵測：想走卻幾乎沒動（被木箱、牆、別人卡住），就往隨機側邊走一小段。
func _update_stuck(delta: float) -> void:
	_unstick_left = maxf(_unstick_left - delta, 0.0)
	_stuck_timer += delta
	_stuck_intent += _last_move * delta
	if _stuck_timer < STUCK_CHECK_TIME:
		return
	var moved := _character.flat_distance_to(_stuck_from)
	if _unstick_left <= 0.0 and _stuck_intent.length() > STUCK_CHECK_TIME * 0.5 and moved < STUCK_MIN_MOVE:
		var side := Vector3(-_last_move.z, 0.0, _last_move.x) * (1.0 if randf() < 0.5 else -1.0)
		_unstick_direction = (side - _last_move * 0.3).normalized()
		_unstick_left = UNSTICK_TIME
	_stuck_from = _character.global_position
	_stuck_timer = 0.0
	_stuck_intent = Vector3.ZERO


## 前面有立著的木箱或場內的石頭擋著，就找離原方向最近、走得過去的方向；沒擋著就照原方向。
## 幾塊石頭靠在一起（柱子旁邊倒著一截）也一起看，不會鑽進中間的死角。
func _steer_around_blocks(direction: Vector3) -> Vector3:
	_steer_commit = maxf(_steer_commit - get_process_delta_time(), 0.0)
	var length := direction.length()
	if length < 0.001:
		return direction
	var margin := _character.solid_radius() + STEER_GAP
	var here := _character.global_position
	var near := ArenaObstacles.near(here, margin + STEER_LOOKAHEAD)
	for node in get_tree().get_nodes_in_group(Crate.GROUP):
		var crate := node as Crate
		if crate.is_standing() and crate.distance_to_point(here) < margin + STEER_LOOKAHEAD:
			near.append(crate.as_block())
	if near.is_empty():
		return direction
	var forward := direction / length
	if _way_is_clear(near, forward, margin):
		return direction
	if _steer_commit <= 0.0:
		_steer_side = _strafe_sign
	# 還守著原本那一邊：那一邊全部試完才換邊；不然哪一邊轉得少走哪一邊。
	var sides := [_steer_side, -_steer_side]
	if _steer_commit > 0.0:
		for side: float in sides:
			for turn in range(1, STEER_TURNS + 1):
				var way := forward.rotated(Vector3.UP, deg_to_rad(STEER_TURN_DEG * turn) * side)
				if _way_is_clear(near, way, margin):
					return _take_side(side, way) * length
	else:
		for turn in range(1, STEER_TURNS + 1):
			for side: float in sides:
				var way := forward.rotated(Vector3.UP, deg_to_rad(STEER_TURN_DEG * turn) * side)
				if _way_is_clear(near, way, margin):
					return _take_side(side, way) * length
	return direction


func _way_is_clear(near: Array[ArenaObstacles.Block], way: Vector3, margin: float) -> bool:
	for block in near:
		if block.travel(_character.global_position, way, margin, STEER_LOOKAHEAD) < INF:
			return false
	return true


func _take_side(side: float, way: Vector3) -> Vector3:
	_steer_side = side
	_steer_commit = STEER_COMMIT_TIME
	return way


func _set_move(direction: Vector3) -> void:
	_last_move = direction
	# 貼著圈邊來回抖也會被當成卡住：這時脫困的方向可能把人帶出圈，不理它。
	if _unstick_left > 0.0 and not _zone_urgent:
		direction = _unstick_direction
	else:
		direction = _steer_around_blocks(direction)
	# 突然死亡：躲炸彈預告圈。
	direction = _avoid_bombs(direction)
	# 洞最優先：掉下去就出局。
	direction = Hazard.steer(get_tree(), _character.global_position, direction, _character.solid_radius() + HAZARD_MARGIN, HAZARD_LOOKAHEAD, _strafe_sign)
	_character.move_input = Vector2(direction.x, direction.z).limit_length(1.0)


# ---------- 必殺球與三連斬 ----------

## 必殺球出現時，活著的人裡離球最近的這幾個（玩家也算一個）如果是 AI 就去搶；
## 其他 AI 照常打人，不會全部只顧打球。
const ORB_CHASERS := 2
## 離球的正下方不到「最遠射程 × 這個比例」而且放得出跳斬，就瞄球出手。
const ORB_ATTACK_RANGE_RATIO := 0.9
## 冷卻中走到離球的正下方這麼近就停下來等。
const ORB_WAIT_DISTANCE := 1.0
## 身上有三連斬時：出手距離放寬到「最遠射程 × 這個比例」、瞄準時間縮成幾成（積極出手）。
const FINISHER_ATTACK_RANGE_RATIO := 1.0
const FINISHER_AIM_TIME_SCALE := 0.5


## 要不要去搶必殺球：要的話這一幀的移動與出手都在這裡處理完，回傳 true。
func _chase_orb(delta: float, zone_move: Vector3, dodge_move: Vector3) -> bool:
	var orb := _orb_to_chase()
	if orb == null:
		return false
	var to_orb := orb.ground_position() - _character.global_position
	to_orb.y = 0.0
	var distance := to_orb.length()
	var move := Vector3.ZERO
	if _character.can_slash() and distance <= _character.stats.slash_range * ORB_ATTACK_RANGE_RATIO:
		_aim_at_orb(delta, orb, distance)
	else:
		_character.slash.cancel_aim()
		if distance > ORB_WAIT_DISTANCE:
			move = to_orb / distance
	_set_move(_by_priority(move, zone_move, dodge_move))
	return true


## 場上的必殺球，而且我是離它最近的 ORB_CHASERS 個人之一；不然（或我已經有三連斬）回傳 null。
func _orb_to_chase() -> FinisherOrb:
	if not _character.is_alive() or _character.slash.finisher.is_active():
		return null
	var orb := get_tree().get_first_node_in_group(FinisherOrb.GROUP) as FinisherOrb
	if orb == null or orb.is_broken():
		return null
	var point := orb.ground_position()
	var mine := _character.flat_distance_to(point)
	var closer := 0
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.is_alive():
			continue
		# 一樣近的時候照節點編號排先後，才不會大家一樣近就全部都去搶。
		var theirs := other.flat_distance_to(point)
		if theirs < mine or (is_equal_approx(theirs, mine) and other.get_instance_id() < _character.get_instance_id()):
			closer += 1
	return orb if closer < ORB_CHASERS else null


## 瞄球的正下方（照球飄的速度預判），瞄一小段時間後出手（跟打人一樣的瞄準時間）。
func _aim_at_orb(delta: float, orb: FinisherOrb, distance: float) -> void:
	var slash := _character.slash
	if not slash.is_aiming:
		slash.begin_aim()
		_aim_left = randf_range(_profile.aim_time_min, _profile.aim_time_max)
	slash.update_aim(orb.ground_position() + orb.drift_velocity() * slash.lead_time_for(distance))
	_aim_left -= delta
	if _aim_left <= 0.0 and not _is_hole(slash.aim_target):
		slash.release()


## 出手距離的比例：有三連斬時放寬。
func _attack_range_ratio() -> float:
	if _character.slash.finisher.is_active():
		return FINISHER_ATTACK_RANGE_RATIO
	return _profile.attack_range_ratio


## 瞄準時間的倍數：有三連斬、罰打空的人時縮短。
func _aim_time_scale() -> float:
	if _punish_left > 0.0:
		return PUNISH_AIM_TIME_SCALE
	return FINISHER_AIM_TIME_SCALE if _character.slash.finisher.is_active() else 1.0


# ---------- 突然死亡：躲炸彈 ----------

## 離預告圈邊緣（再加上身體半徑）至少多遠才算安全（公尺）。
const BOMB_DODGE_MARGIN := 0.5
## 要走的方向前面這麼遠是預告圈，就往側邊繞。
const BOMB_LOOKAHEAD := 1.2
## 人在預告圈裡時往外找出口：試幾個方向、一步多遠、最多幾步。
const BOMB_EXIT_DIRECTIONS := 16
const BOMB_EXIT_STEP := 0.6
const BOMB_EXIT_STEPS := 10

## 正在躲的那顆炸彈、反應時間還剩幾秒。
var _bomb_threat: SuddenDeathBomb
var _bomb_react_left := 0.0


## 預告圈罩到自己：反應時間（bomb_dodge_reaction）過後，不管原本想去哪，往最近的安全出口跑（一定躲，不擲骰子）。
## 沒罩到：要走的方向前面是預告圈就往側邊繞。
func _avoid_bombs(direction: Vector3) -> Vector3:
	var here := _character.global_position
	var margin := _cfg.body_radius + BOMB_DODGE_MARGIN
	var bomb := SuddenDeathBomb.danger_at(get_tree(), here, margin)
	if bomb == null:
		_bomb_threat = null
		return _steer_around_bombs(here, direction, margin)
	if bomb != _bomb_threat:
		_bomb_threat = bomb
		_bomb_react_left = _profile.bomb_dodge_reaction
	_bomb_react_left -= get_process_delta_time()
	if _bomb_react_left > 0.0:
		return direction
	return _bomb_exit_direction(here, bomb, margin)


func _steer_around_bombs(here: Vector3, direction: Vector3, margin: float) -> Vector3:
	var length := direction.length()
	if length < 0.001:
		return direction
	var forward := direction / length
	if SuddenDeathBomb.danger_at(get_tree(), here + forward * BOMB_LOOKAHEAD, margin) == null:
		return direction
	for step in [1, -1, 2, -2, 3, -3]:
		var turned := forward.rotated(Vector3.UP, PI * 0.25 * step * _strafe_sign)
		if SuddenDeathBomb.danger_at(get_tree(), here + turned * BOMB_LOOKAHEAD, margin) == null:
			return turned * length
	return Vector3.ZERO


## 由近到遠、繞一圈找第一個不在任何預告圈裡、還在安全區與場地裡的點，往那裡走。都找不到就直直離開這顆炸彈。
func _bomb_exit_direction(here: Vector3, bomb: SuddenDeathBomb, margin: float) -> Vector3:
	for i in range(1, BOMB_EXIT_STEPS + 1):
		for k in BOMB_EXIT_DIRECTIONS:
			var angle := TAU * k / BOMB_EXIT_DIRECTIONS
			var exit_direction := Vector3(cos(angle), 0.0, sin(angle))
			var point := here + exit_direction * BOMB_EXIT_STEP * i
			if not ArenaBounds.contains(point, _cfg.body_radius) or not _zone.is_inside(point) or ArenaObstacles.blocks_point(point, _cfg.body_radius):
				continue
			if SuddenDeathBomb.danger_at(get_tree(), point, margin) != null:
				continue
			return exit_direction
	var away := here - bomb.global_position
	away.y = 0.0
	return away.normalized() if away.length() > 0.001 else Vector3.RIGHT
