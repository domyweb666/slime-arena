class_name ImpactFeedback
extends Node3D
## 打擊感總指揮：聽戰鬥事件，負責 Hit Stop、像素特效、碎片、鏡頭震動、音效、擊殺慢動作。
## 戰鬥邏輯完全不知道這個檔案存在，拿掉它遊戲照樣能玩，只是沒有手感。

## 自己沒參與的戰鬥，音量降這麼多（dB）。
const BYSTANDER_VOLUME_DB := -9.0
## 死在圈外（被圈溶解）：卡通畫風用的紫紅（平塗用 FlatPalette.ZONE_EDGE），跟縮圈的圈同一個色系。
const ZONE_DEATH_CARTOON_COLOR := Color(0.85, 0.25, 0.62)
## 死在圈外：一道光柱收成腳下光環（復活光借來用）的寬、被打出圈時爆擊星的寬（公尺）。
const ZONE_DEATH_SHIMMER_WIDTH := 2.4
const RING_OUT_BURST_WIDTH := 3.8

## 像素特效：assets/vfx 底下的資料夾名。
const VFX_DUST := "dust-puff"
const VFX_LAND_RING := "shockwave-ring"
const VFX_HIT := "hit-spark"
const VFX_LETHAL_HIT := "crit-hit"
const VFX_DEATH := "death-poof"
const VFX_RESPAWN := "respawn-shimmer"
const VFX_PICKUP := "star-burst-pickup"
## 戰鬥表現力新增、只有平塗版的兩種（卡通畫風改用現有素材頂替，見 _spawn_slam、_spawn_kill_burst）。
const VFX_SLAM := "slam-burst"
const VFX_KILL_BURST := "kill-burst"
## 各特效一格畫布在世界裡的寬（公尺）。角色直徑約 1.2 公尺。
## 起跳塵土、命中火花的寬度在 game_config「打擊感」（takeoff_dust_width、hit_spark_width、lethal_spark_width）。
const LAND_DUST_WIDTH := 3.4
## 沙塵與殘影從幾個人開始減、幾個人減到底；減到底時別人的與自己的各剩幾成。
## 命中特效蓋在人身上，擠在一起時會看不到自己：x 是大小、y 是濃淡剩幾成。
## 自己被打的、別人在玩家身邊打的（近處全減、遠處不減）、玩家自己打中的（身邊圍了幾個人才減到底）。
const CLEAR_OWN := Vector2(0.55, 0.5)
const CLEAR_OTHERS := Vector2(0.6, 0.4)
const CLEAR_NEAR := 3.0
const CLEAR_FAR := 5.0
const CLEAR_DEALT := Vector2(0.75, 0.65)
const CLEAR_DEALT_CROWD := 4
const CROWD_FROM := 4
const CROWD_FULL := 10
const CROWD_AMOUNT := 0.5
const CROWD_OWN_AMOUNT := 0.85
## 連鎖碰撞（實驗規則）：定格是一般命中的幾成、命中聲的音高；撞牆反彈的落地聲音高。
## 普攻的聲音：風切小聲一點、一下比一下低；打中的聲音比跳斬輕、高一點。
const MELEE_SWING_DB := -9.0
const MELEE_SWING_PITCH: Array[float] = [1.35, 1.25, 1.05]
const MELEE_HIT_DB := -4.0
const MELEE_HIT_PITCH := 1.25
## 倒地噴的沙、倒地動作播到幾秒時背碰到地。
const SAND_COLOR := Color("d9b77e")
const FALL_CONTACT_TIME := 0.7
const CRASH_HITSTOP_SCALE := 0.7
const CRASH_PITCH := 1.2
const WALL_BOUNCE_PITCH := 1.3
const DEATH_WIDTH := 3.2
const RESPAWN_WIDTH := 2.3
const PICKUP_WIDTH := 1.6
## 落地震波圈：一格畫布寬 = 攻擊半徑 × 這個倍數（圈擴到最大時比攻擊範圍大一點）。有打中人時更大。
const LAND_RING_WIDTH_RATIO := 2.7
const LAND_RING_STRONG_WIDTH_RATIO := 3.3
## 震波圈素材畫的是斜看的橢圓（寬:高約 3.4:1），平貼地面時縱向拉長這麼多倍才會變回正圓。
const LAND_RING_GROUND_STRETCH := 3.4
## 撿書的星星爆開在角色頭頂上方，高度 = 身體半徑 × 這個倍數。
const PICKUP_HEIGHT_RATIO := 1.6
## 道具特效（都重複用現有素材）：護盾與變大用復活光、彈簧與放地雷用塵土、震地用落地震波圈、
## 護盾擋下用命中火花、踩到地雷用死亡煙霧（小一號）。
const SHIELD_VFX_WIDTH := 2.6
const GROW_VFX_WIDTH := 3.2
const SPRING_VFX_WIDTH := 2.0
const MINE_VFX_WIDTH := 1.8
const BLOCK_VFX_WIDTH := 3.0
const MINE_TRIGGER_VFX_WIDTH := 2.4
## 震地的震波圈：一格畫布寬 = 震地半徑 × 這個倍數。
const QUAKE_RING_WIDTH_RATIO := 2.6

## 測試用：整體時間倍率（平常是 1）。慢動作會乘在這個上面。
var base_time_scale := 1.0:
	set(value):
		base_time_scale = value
		_apply_time_scale()
## 決勝一擊特寫的時間倍率（1 = 沒在放特寫）。由 DecisiveFinale 寫，跟擊殺慢動作取比較慢的那個。
var finale_time_scale := 1.0:
	set(value):
		finale_time_scale = value
		_apply_time_scale()

var _camera_rig: CameraRig
var _cfg: GameConfig
var _slowmo_left := 0.0
## 跳斬樣張：整個畫面頓一小格還剩幾秒、離可以再頓一次還有幾秒（都是真實時間）。
var _freeze_left := 0.0
var _freeze_gap := 0.0
## 跳斬樣張的演出（樣式 0 時什麼都不做）。
var slash_show: SlashShow
## 玩家連續擊殺幾隻，與離歸零還剩幾秒（真實時間）。
var kill_streak := 0
var _kill_streak_left := 0.0
## 擊飛煙尾：每隻角色離下一團煙還有幾秒。
var _trail_clock: Dictionary = {}
## 每隻角色一條拖尾（跳斬滯空、被擊飛時的光帶與殘影）。角色 → CombatTrail。
var _trails: Dictionary = {}
## 玩家參與的擊殺閃畫面（反相一瞬間＋奶油白）。
var screen_flash: ScreenFlash
## 這一下被打死、玩家有參與的人（身體爆開時碎屑多噴一些）。角色 → true。
var _showy_deaths: Dictionary = {}


func setup(camera_rig: CameraRig) -> void:
	_camera_rig = camera_rig


func _ready() -> void:
	assert(_camera_rig != null, "ImpactFeedback 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_jumped.connect(_on_slash_jumped)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.slash_denied.connect(_on_slash_denied)
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.melee_swung.connect(_on_melee_swung)
	GameEvents.melee_landed.connect(_on_melee_landed)
	GameEvents.death_burst.connect(_on_death_burst)
	GameEvents.character_respawned.connect(_on_character_respawned)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.zone_killed.connect(_on_zone_killed)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.item_used.connect(_on_item_used)
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	GameEvents.mine_triggered.connect(_on_mine_triggered)
	GameEvents.air_clashed.connect(_on_air_clashed)
	GameEvents.crash_hit.connect(_on_crash_hit)
	GameEvents.wall_bounced.connect(_on_wall_bounced)
	GameEvents.skill_landed.connect(_on_skill_landed)
	GameEvents.skill_blocked.connect(_on_skill_blocked)
	screen_flash = ScreenFlash.new()
	screen_flash.name = "ScreenFlash"
	add_child(screen_flash)
	# 排在上面那些事件之後才接：它的東西加在原本的落地特效後面。
	slash_show = SlashShow.new()
	slash_show.setup(self, _camera_rig)
	add_child(slash_show)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if _kill_streak_left > 0.0:
		_kill_streak_left -= real_delta
		if _kill_streak_left <= 0.0:
			kill_streak = 0
	_update_knockback_trails(delta)
	_ensure_trails()
	_freeze_gap = maxf(_freeze_gap - real_delta, 0.0)
	if _freeze_left > 0.0:
		_freeze_left -= real_delta
		if _freeze_left <= 0.0:
			_apply_time_scale()
	if _slowmo_left <= 0.0:
		return
	_slowmo_left -= real_delta
	if _slowmo_left <= 0.0:
		_apply_time_scale()


func _on_slash_started(character: SlimeCharacter, target: Vector3) -> void:
	if not character.is_local_player and not _cfg.show_enemy_landing_marker:
		return
	var marker := LandingMarker.new()
	marker.setup(character, target)
	add_child(marker)


## 離地：腳下塵土＋一圈奶油白往外擴（看得出「蹬」了一下）。
func _on_slash_jumped(character: SlimeCharacter) -> void:
	_spawn_dust(character.global_position, _cfg.takeoff_dust_width, character.is_local_player)
	var ring := ImpactRing.Spec.new()
	ring.radius_from = _cfg.body_radius * 0.6
	ring.radius_to = _cfg.takeoff_ring_radius
	ring.width_from = 0.28
	ring.width_to = 0.05
	ring.life = _cfg.takeoff_ring_time
	ring.color = FlatPalette.CREAM
	ring.ink_width = 0.04
	ImpactRing.spawn(self, character.global_position, ring)
	var volume := _volume_for(character.is_local_player)
	Sfx.play(&"jump", volume - 4.0)
	Sfx.play(&"whoosh", volume + _cfg.takeoff_whoosh_db)


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, kills: int) -> void:
	var involved := attacker.is_local_player
	for victim: SlimeCharacter in victims:
		involved = involved or victim.is_local_player
	var shake_scale := 1.0 if involved else _cfg.bystander_shake_scale
	var volume := _volume_for(involved)
	var has_hit := not victims.is_empty()

	_spawn_land_ring(center, attacker.slash.cast_radius(), has_hit)
	_spawn_dust(center, LAND_DUST_WIDTH, attacker.is_local_player)
	_spawn_impact_rings(center, attacker.slash.cast_radius(), has_hit)
	Sfx.play(&"land", volume)

	if not has_hit:
		_camera_rig.add_shake(_cfg.shake_land * shake_scale)
		return

	# 命中：攻擊者與被打的人一起定格。
	attacker.hit_stop.apply(_cfg.hitstop_kill if kills > 0 else _cfg.hitstop_hit)
	_show_heavy_hit(attacker, center, attacker.slash.cast_radius(), victims, kills, involved)


## 重的一下打中人（跳斬、玩家的招式）：被打的人定格、鏡頭震、命中聲；打倒人再加慢動作、閃畫面。
func _show_heavy_hit(attacker: SlimeCharacter, center: Vector3, radius: float, victims: Array, kills: int, involved: bool) -> void:
	var shake_scale := 1.0 if involved else _cfg.bystander_shake_scale
	var volume := _volume_for(involved)
	var stop_time := _cfg.hitstop_kill if kills > 0 else _cfg.hitstop_hit
	for victim: SlimeCharacter in victims:
		victim.hit_stop.apply(stop_time)

	if kills > 0:
		_camera_rig.add_shake(_cfg.shake_kill * shake_scale)
		Sfx.play(&"heavy_hit", volume + 2.0, _cfg.kill_pitch)
		Sfx.play(&"land", volume + 2.0 + _cfg.kill_bass_db, _cfg.kill_bass_pitch)
		if involved:
			# 擊殺音效不加隨機音高，連殺升調才聽得出一階一階。
			Sfx.play(&"kill", volume - 2.0, _kill_pitch(attacker, kills), 0.0)
			Sfx.play(&"heavy_hit", volume + _cfg.kill_sub_db, _cfg.kill_sub_pitch)
			_start_slowmo()
			_camera_rig.punch_at(_kill_point(victims, center))
			screen_flash.play()
		_spawn_kill_show(victims, attacker, involved, radius)
	else:
		_camera_rig.add_shake(_cfg.shake_hit * shake_scale)
		if attacker.is_local_player:
			_camera_rig.punch_at(center, _cfg.camera_hit_punch)
		Sfx.play(&"hit", volume, _cfg.hit_pitch)
		Sfx.play(&"land", volume + _cfg.hit_bass_db, _cfg.hit_bass_pitch)


## 玩家的招式打出去：旋風斬、盾撞腳下一圈塵土；打中人的手感跟重摔同一套。丟矛的人離得遠，不跟著定格。
func _on_skill_landed(attacker: SlimeCharacter, skill_id: String, center: Vector3, victims: Array, kills: int) -> void:
	if skill_id != "spear":
		_spawn_dust(center, LAND_DUST_WIDTH, attacker.is_local_player)
		Sfx.play(&"whoosh", _volume_for(attacker.is_local_player), 0.8)
		if victims.is_empty():
			_camera_rig.add_shake(_cfg.attack_shake)
			return
		attacker.hit_stop.apply(_cfg.hitstop_kill if kills > 0 else _cfg.hitstop_hit)
	var involved := attacker.is_local_player
	for victim: SlimeCharacter in victims:
		involved = involved or victim.is_local_player
	_show_heavy_hit(attacker, center, attacker.slash_radius(), victims, kills, involved)
	if involved:
		slash_show.punch(center, victims, kills)


## 舉盾擋下一下：兩個人都定格、鏡頭頓一下，盾前面爆一圈（火花由 _on_shield_blocked 出）。
func _on_skill_blocked(defender: SlimeCharacter, attacker: SlimeCharacter) -> void:
	defender.hit_stop.apply(_cfg.hitstop_hit)
	attacker.hit_stop.apply(_cfg.hitstop_hit)
	if not defender.is_local_player:
		return
	_camera_rig.add_shake(_cfg.shake_land)
	_camera_rig.kick(SlashStyle.KICK_HIT * 0.6)
	freeze_frame(SlashStyle.FREEZE_HIT)
	_spawn_hit_halo(defender.global_position + defender.facing * 0.9 + Vector3.UP * defender.chest_height(), false, Vector2.ONE)


## 連鎖碰撞（實驗規則）：飛過來的人撞到別人。兩個人短定格、震一下、命中聲音高拉高一點（聽得出是「撞」）。
## 火花、閃白、震動手機由 character_hit 那邊照常出。
func _on_crash_hit(flyer: SlimeCharacter, victim: SlimeCharacter, attacker: SlimeCharacter, lethal: bool) -> void:
	var involved := flyer.is_local_player or victim.is_local_player or attacker.is_local_player
	var stop_time := _cfg.hitstop_kill if lethal else _cfg.hitstop_hit * CRASH_HITSTOP_SCALE
	flyer.hit_stop.apply(stop_time)
	victim.hit_stop.apply(stop_time)
	var shake := _cfg.shake_kill if lethal else _cfg.shake_hit
	_camera_rig.add_shake(shake * (1.0 if involved else _cfg.bystander_shake_scale))
	var volume := _volume_for(involved)
	Sfx.play(&"heavy_hit" if lethal else &"hit", volume, CRASH_PITCH)
	Sfx.play(&"land", volume + _cfg.hit_bass_db, _cfg.hit_bass_pitch)


## 撞牆反彈（實驗規則）：腳下一團塵土、落地聲、小震一下。
func _on_wall_bounced(character: SlimeCharacter) -> void:
	_spawn_dust(character.global_position, LAND_DUST_WIDTH, character.is_local_player)
	Sfx.play(&"land", _volume_for(character.is_local_player), WALL_BOUNCE_PITCH)
	_camera_rig.add_shake(_cfg.shake_land * (1.0 if character.is_local_player else _cfg.bystander_shake_scale))


## 普攻揮出去：劍光與一聲短的風切。
func _on_melee_swung(character: SlimeCharacter, step: int) -> void:
	add_child(SlashArc.create(character, step))
	Sfx.play(&"whoosh", _volume_for(character.is_local_player) + MELEE_SWING_DB, MELEE_SWING_PITCH[step])


## 普攻打中人：只停打的人和被打的人一下下、輕輕震一下。打倒人才重一點，但沒有慢動作與閃光。
func _on_melee_landed(attacker: SlimeCharacter, victims: Array, kills: int) -> void:
	var involved := attacker.is_local_player
	var stop_time := _cfg.attack_kill_hitstop if kills > 0 else _cfg.attack_hitstop
	attacker.hit_stop.apply(stop_time)
	for victim: SlimeCharacter in victims:
		victim.hit_stop.apply(stop_time)
		involved = involved or victim.is_local_player
	var volume := _volume_for(involved)
	if kills > 0:
		_camera_rig.add_shake(_cfg.shake_land * (1.0 if involved else _cfg.bystander_shake_scale))
		Sfx.play(&"heavy_hit", volume, _cfg.kill_pitch)
		if involved:
			Sfx.play(&"kill", volume - 2.0, _kill_pitch(attacker, kills), 0.0)
		return
	_camera_rig.add_shake(_cfg.attack_shake * (1.0 if involved else _cfg.bystander_shake_scale))
	Sfx.play(&"hit", volume + MELEE_HIT_DB, MELEE_HIT_PITCH)


func _on_slash_denied(character: SlimeCharacter) -> void:
	if character.is_local_player:
		Sfx.play(&"deny", -6.0)


## 被打中：普通一擊爆小火花，致命一擊換成更大的暴擊爆開。
## 火花往擊飛方向（從攻擊者往外）偏，後面再補一團小的，看起來是被砸出去；擊殺另外在反方向補一團大的。
func _on_character_hit(
	victim: SlimeCharacter, attacker: SlimeCharacter, _damage: int, lethal: bool
) -> void:
	if victim.is_local_player:
		Sfx.play(&"hurt", -2.0)
	var origin := victim.global_position + Vector3.UP * (victim.chest_height() + victim.visual_height)
	var away := _away_from(attacker, victim)
	var clear := hit_clearance(victim, attacker)
	# 普攻：一小團火花就好，噴在靠攻擊者那一側；打倒人才照下面的大火花。
	if attacker != null and attacker.melee.is_striking() and not lethal:
		_spawn_spark(VFX_HIT, origin - away * _cfg.body_radius * 0.5, _cfg.attack_spark_width, clear)
		return
	var main_at := origin + away * _cfg.hit_spark_shift
	var trail_at := main_at + away * _cfg.hit_spark_trail_gap
	_spawn_hit_halo(origin, lethal, clear)
	_spawn_spark(VFX_HIT, trail_at, _cfg.hit_spark_width * _cfg.hit_spark_trail_scale, clear)
	if lethal:
		_spawn_spark(VFX_LETHAL_HIT, main_at, _cfg.lethal_spark_width, clear)
		var back_at := origin - away * _cfg.kill_spark_back_shift
		_spawn_spark(VFX_HIT, back_at, _cfg.hit_spark_width * _cfg.kill_spark_back_scale, clear)
	else:
		_spawn_spark(VFX_HIT, main_at, _cfg.hit_spark_width, clear)


func _spawn_spark(effect: String, at: Vector3, width: float, clear: Vector2) -> void:
	var spark := SpriteVfx.spawn(self, effect, at, width * clear.x)
	if spark != null:
		spark.soften(clear.y)


## victim 身上的命中特效要縮到幾成（x）、淡到幾成（y），玩家自己才一直看得到。
func hit_clearance(victim: SlimeCharacter, attacker: SlimeCharacter) -> Vector2:
	if victim.is_local_player:
		return CLEAR_OWN
	var me: SlimeCharacter = null
	var around := 0
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		if (node as SlimeCharacter).is_local_player:
			me = node
	if me == null or not me.is_alive():
		return Vector2.ONE
	if attacker == me:
		for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
			var other := node as SlimeCharacter
			around += int(other != me and other != victim and other.is_alive() and me.flat_distance_to(other.global_position) < CLEAR_NEAR)
		return Vector2.ONE.lerp(CLEAR_DEALT, clampf(float(around) / CLEAR_DEALT_CROWD, 0.0, 1.0))
	return CLEAR_OTHERS.lerp(Vector2.ONE, smoothstep(CLEAR_NEAR, CLEAR_FAR, me.flat_distance_to(victim.global_position)))


func _on_death_burst(victim: SlimeCharacter, direction: Vector3) -> void:
	# 死在圈外的人在 _on_zone_killed 放過溶解演出了，不再往外爆開。
	if victim.zone_death:
		return
	# 人是倒下去、不爆開：順著被打的方向噴一把沙。
	var origin := victim.global_position + Vector3.UP * (victim.chest_height() * 0.6 + victim.visual_height)
	var chunks := ParticleBurst.Spec.new()
	chunks.color = SAND_COLOR
	chunks.amount = 22
	chunks.lifetime = 0.8
	chunks.speed_min = 4.0
	chunks.speed_max = 11.0
	chunks.direction = (direction + Vector3.UP * 0.8).normalized()
	chunks.spread = 80.0
	chunks.size = 0.16
	ParticleBurst.spawn(self, origin, chunks)
	_dust_when_down(victim)
	# 玩家參與的擊殺：再噴一把奶油白與琥珀碎屑，爆得更開；底下多一層更低的悶響。
	var showy: bool = _showy_deaths.get(victim, false)
	_showy_deaths.erase(victim)
	if showy:
		for color: Color in [FlatPalette.CREAM, FlatPalette.AMBER]:
			var bits := ParticleBurst.Spec.new()
			bits.color = color
			bits.amount = maxi(int(_cfg.kill_chips * 0.5), 1)
			bits.lifetime = 0.6
			bits.speed_min = 6.0
			bits.speed_max = 14.0
			bits.direction = Vector3.UP
			bits.spread = 180.0
			bits.flatness = 0.55
			bits.size = 0.2
			ParticleBurst.spawn(self, origin, bits)
		Sfx.play(&"land", _volume_for(true) - 1.0, 0.5)



## 倒地碰到沙地的那一刻：身體旁邊揚起一團沙、一聲悶響。中途復活或退場就不放。
func _dust_when_down(victim: SlimeCharacter) -> void:
	await get_tree().create_timer(FALL_CONTACT_TIME, false).timeout
	if not is_instance_valid(victim) or victim.is_alive():
		return
	_spawn_dust(victim.global_position - victim.facing * 0.7, LAND_DUST_WIDTH, victim.is_local_player)
	Sfx.play(&"land", _volume_for(victim.is_local_player) - 4.0, 0.8)


## 復活：光柱往下收成一圈腳下的光環。圖裡同時有直立光柱和腳下光環，所以面向鏡頭、錨點在腳下。
func _on_character_respawned(character: SlimeCharacter) -> void:
	SpriteVfx.spawn(self, VFX_RESPAWN, character.global_position, RESPAWN_WIDTH)
	if character.is_local_player:
		Sfx.play(&"respawn", -4.0)


## 撿到技能書：頭頂一顆星星爆開。自己撿到才有聲音。
func _on_book_acquired(character: SlimeCharacter, _book_type: int) -> void:
	var origin := character.global_position + Vector3.UP * (_cfg.body_radius * PICKUP_HEIGHT_RATIO)
	SpriteVfx.spawn(self, VFX_PICKUP, origin, PICKUP_WIDTH)
	if character.is_local_player:
		Sfx.play(&"pickup", -3.0)




## 死在圈外：被圈吸收溶解——身體色與紫紅的碎屑往上慢慢飄散、一道光柱收成腳下光環，
## 配低沉的專屬音效（壓低的復活音＋拉低的水花），不往外爆碎塊、不冒死亡煙霧，跟被打死分得出來。
## 被打出圈的（有擊殺者）再照一般擊殺放：爆擊星、重擊聲、擊殺音（玩家的連殺照樣升調）；
## 玩家有參與的話再加擊殺震動、慢動作、鏡頭拉近。
func _on_zone_killed(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	var involved := victim.is_local_player or (killer != null and killer.is_local_player)
	var volume := _volume_for(involved)
	if killer != null and involved:
		# 擊殺音效不加隨機音高，連殺升調才聽得出一階一階。
		Sfx.play(&"kill", volume - 2.0, _kill_pitch(killer, 1), 0.0)
	var color := FlatPalette.ZONE_EDGE if Art.is_flat() else ZONE_DEATH_CARTOON_COLOR
	var at := victim.global_position
	var origin := at + Vector3.UP * _cfg.body_radius
	for chunk_color: Color in [victim.body_color, color]:
		var bits := ParticleBurst.Spec.new()
		bits.color = chunk_color
		bits.amount = 18
		bits.lifetime = 1.0
		bits.speed_min = 1.2
		bits.speed_max = 3.2
		bits.direction = Vector3.UP
		bits.spread = 35.0
		bits.gravity = Vector3(0.0, 2.5, 0.0)
		bits.size = 0.24
		ParticleBurst.spawn(self, origin, bits)
	SpriteVfx.spawn(self, VFX_RESPAWN, at, ZONE_DEATH_SHIMMER_WIDTH)
	Sfx.play(&"respawn", volume - 3.0, 0.5)
	Sfx.play(&"death", volume - 4.0, 0.65)
	if killer == null:
		_camera_rig.add_shake(_cfg.shake_hit * (1.0 if involved else _cfg.bystander_shake_scale))
		return
	_knocked_out_kill_show(at, volume, involved)


## 被人打出圈（有擊殺者）：照一般擊殺加爆擊星與重擊聲；玩家有參與的再加震動、慢動作、鏡頭拉近。
## at 是死掉的人腳下的位置。
func _knocked_out_kill_show(at: Vector3, volume: float, involved: bool) -> void:
	SpriteVfx.spawn(self, VFX_LETHAL_HIT, at + Vector3.UP * _cfg.body_radius, RING_OUT_BURST_WIDTH)
	Sfx.play(&"heavy_hit", volume + 2.0, _cfg.kill_pitch)
	_camera_rig.add_shake(_cfg.shake_kill * (1.0 if involved else _cfg.bystander_shake_scale))
	if involved:
		_start_slowmo()
		_camera_rig.punch_at(at)


## 撿到問號箱：跟撿書一樣頭頂星星爆開，自己撿到才有聲音。
func _on_item_acquired(character: SlimeCharacter, _item_type: int) -> void:
	var origin := character.global_position + Vector3.UP * (_cfg.body_radius * PICKUP_HEIGHT_RATIO)
	SpriteVfx.spawn(self, VFX_PICKUP, origin, PICKUP_WIDTH)
	if character.is_local_player:
		Sfx.play(&"pickup", -3.0, 1.15)


## 用道具：每種道具一個特效加一個音效（都是現有素材）。
func _on_item_used(character: SlimeCharacter, item_type: int) -> void:
	var at := character.global_position
	var volume := _volume_for(character.is_local_player)
	match item_type as PowerItem.Type:
		PowerItem.Type.SHIELD:
			SpriteVfx.spawn(self, VFX_RESPAWN, at, SHIELD_VFX_WIDTH)
			Sfx.play(&"respawn", volume - 4.0, 1.3)
		PowerItem.Type.SPRING:
			SpriteVfx.spawn(self, VFX_DUST, at, SPRING_VFX_WIDTH)
			Sfx.play(&"jump", volume - 2.0, 1.4)
		PowerItem.Type.MINE:
			SpriteVfx.spawn(self, VFX_DUST, at, MINE_VFX_WIDTH)
			Sfx.play(&"death", volume - 8.0, 1.4)
		PowerItem.Type.QUAKE:
			SpriteVfx.spawn(
				self, VFX_LAND_RING, at, _cfg.quake_radius * QUAKE_RING_WIDTH_RATIO,
				SpriteVfx.Facing.GROUND, LAND_RING_GROUND_STRETCH
			)
			SpriteVfx.spawn(self, VFX_DUST, at, LAND_DUST_WIDTH)
			_camera_rig.add_shake(_cfg.shake_hit * (1.0 if character.is_local_player else _cfg.bystander_shake_scale))
			Sfx.play(&"land", volume + 1.0, 0.8)
		PowerItem.Type.GROW:
			SpriteVfx.spawn(self, VFX_RESPAWN, at, GROW_VFX_WIDTH)
			Sfx.play(&"respawn", volume - 2.0, 0.7)


## 跳斬撞到果凍護盾：擋下的人身上爆火花、攻擊者被彈開。
func _on_shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter) -> void:
	var origin := defender.global_position + Vector3.UP * (defender.chest_height() + defender.visual_height)
	SpriteVfx.spawn(self, VFX_HIT, origin, BLOCK_VFX_WIDTH)
	var involved := defender.is_local_player or attacker.is_local_player
	_camera_rig.add_shake(_cfg.shake_land * (1.0 if involved else _cfg.bystander_shake_scale))
	Sfx.play(&"deny", _volume_for(involved), 0.8)


## 空中互撞：撞到的地方爆火花、鏡頭震一下（重複用護盾擋下的火花與音效）。
func _on_air_clashed(first: SlimeCharacter, second: SlimeCharacter, at: Vector3) -> void:
	SpriteVfx.spawn(self, VFX_HIT, at + Vector3.UP * _cfg.body_radius, BLOCK_VFX_WIDTH)
	var involved := first.is_local_player or second.is_local_player
	_camera_rig.add_shake(_cfg.shake_land * (1.0 if involved else _cfg.bystander_shake_scale))
	Sfx.play(&"deny", _volume_for(involved), 0.8)


## 踩到黏液地雷：一團煙霧加水花聲。
func _on_mine_triggered(victim: SlimeCharacter, placer: SlimeCharacter, at: Vector3) -> void:
	var involved := victim.is_local_player or placer.is_local_player
	SpriteVfx.spawn(self, VFX_DEATH, at + Vector3.UP * _cfg.body_radius, MINE_TRIGGER_VFX_WIDTH)
	Sfx.play(&"death", _volume_for(involved) - 2.0, 1.2)


## 落地衝擊圈（兩種畫風共用）：落空是一圈細的奶油白，擴到攻擊範圍就淡掉；
## 命中是粗的琥珀圈＋裡面一圈奶油白，擴得比攻擊範圍大、播得久，再加尖刺爆開與琥珀碎屑。
func _spawn_impact_rings(center: Vector3, radius: float, strong: bool) -> void:
	var outer := ImpactRing.Spec.new()
	if not strong:
		outer.radius_from = radius * 0.3
		outer.radius_to = radius * _cfg.land_miss_ring_scale
		outer.width_from = 0.16
		outer.width_to = 0.04
		outer.life = _cfg.land_miss_ring_time
		outer.color = FlatPalette.CREAM
		outer.ink_width = 0.03
		ImpactRing.spawn(self, center, outer)
		return
	outer.radius_from = radius * 0.25
	outer.radius_to = radius * _cfg.land_hit_ring_scale
	outer.width_from = 0.7
	outer.width_to = 0.08
	outer.life = _cfg.land_hit_ring_time
	outer.color = FlatPalette.AMBER
	outer.ink_width = 0.06
	ImpactRing.spawn(self, center, outer)
	var inner := ImpactRing.Spec.new()
	inner.radius_from = radius * 0.1
	inner.radius_to = radius * _cfg.land_hit_ring_scale * 0.7
	inner.width_from = 0.4
	inner.width_to = 0.05
	inner.life = _cfg.land_hit_ring_time * 0.75
	inner.color = FlatPalette.CREAM
	inner.ink_width = 0.04
	inner.fill_alpha = 0.35
	ImpactRing.spawn(self, center, inner)
	_spawn_slam(center, radius)
	var chips := ParticleBurst.Spec.new()
	chips.color = FlatPalette.AMBER
	chips.amount = _cfg.land_hit_chips
	chips.lifetime = 0.45
	chips.speed_min = 5.0
	chips.speed_max = 10.0
	chips.direction = Vector3.UP
	chips.spread = 180.0
	chips.flatness = 0.85
	chips.size = 0.16
	ParticleBurst.spawn(self, center + Vector3.UP * 0.2, chips)


## 命中落地的尖刺爆開：平塗用新畫的 slam-burst；卡通沒有這張，改用大一號的震波圈頂替。
func _spawn_slam(center: Vector3, radius: float) -> void:
	if Art.is_flat():
		SpriteVfx.spawn(
			self, VFX_SLAM, center, radius * LAND_RING_STRONG_WIDTH_RATIO * 0.9,
			SpriteVfx.Facing.GROUND, LAND_RING_GROUND_STRETCH
		)
	else:
		SpriteVfx.spawn(
			self, VFX_LAND_RING, center, radius * LAND_RING_STRONG_WIDTH_RATIO * 1.25,
			SpriteVfx.Facing.GROUND, LAND_RING_GROUND_STRETCH
		)


## 被打中的那一下，在被打的人身後墊一圈奶油白亮圈（只亮一兩幀就縮掉）。
## 圈心往鏡頭反方向推，所以身體擋在前面、亮圈只從邊緣透出來，不會蓋住角色。
func _spawn_hit_halo(origin: Vector3, lethal: bool, clear: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	var behind := Vector3.ZERO
	if camera != null:
		behind = -camera.global_basis.z * (_cfg.body_radius * 1.6)
	var halo := ImpactRing.Spec.new()
	var size := _cfg.hit_halo_radius * (1.35 if lethal else 1.0) * clear.x
	halo.strength = clear.y
	halo.radius_from = size * 0.8
	halo.radius_to = size * 1.15
	halo.width_from = size * 0.35
	halo.width_to = size * 0.12
	halo.life = _cfg.hit_halo_time * (1.5 if lethal else 1.0)
	halo.color = FlatPalette.AMBER if not lethal else FlatPalette.FX_RED
	halo.fill_alpha = 0.95
	halo.ink_width = 0.05
	halo.fade_from = 0.4
	halo.ease_power = 1.5
	halo.facing = ImpactRing.Facing.CAMERA
	# 裡面填奶油白、外圈琥珀（致命是紅）。
	halo.fill_color = FlatPalette.CREAM
	ImpactRing.spawn(self, origin + behind, halo)


## 擊殺演出：每個被打死的人腳下一圈紅往外擴、身上爆一圈放射線；玩家沒參與的全部縮小（不閃畫面、不另加碎屑）。
func _spawn_kill_show(victims: Array, attacker: SlimeCharacter, involved: bool, radius: float) -> void:
	var size_scale := 1.0 if involved else _cfg.bystander_kill_scale
	for victim: SlimeCharacter in victims:
		if victim.is_alive():
			continue
		var clear := hit_clearance(victim, attacker)
		if involved:
			_showy_deaths[victim] = true
		var ring := ImpactRing.Spec.new()
		ring.radius_from = radius * 0.3 * size_scale
		ring.radius_to = radius * _cfg.kill_ring_scale * size_scale
		ring.width_from = 0.9 * size_scale
		ring.width_to = 0.1
		ring.life = _cfg.kill_ring_time
		ring.color = FlatPalette.FX_RED
		ring.ink_width = 0.07
		ImpactRing.spawn(self, victim.global_position, ring)
		var origin := victim.global_position + Vector3.UP * (victim.chest_height() + victim.visual_height)
		# 放射線往鏡頭反方向推一段：攻擊者站在旁邊時身體擋在前面，不會被整片紅蓋住。
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			origin -= camera.global_basis.z * (_cfg.body_radius * 2.5)
		_spawn_kill_burst(origin, _cfg.kill_burst_width * size_scale, clear)


## 擊殺的放射線：平塗用新畫的 kill-burst；卡通沒有這張，改用大一號的爆擊星頂替。
func _spawn_kill_burst(origin: Vector3, width: float, clear: Vector2) -> void:
	if Art.is_flat():
		_spawn_spark(VFX_KILL_BURST, origin, width, clear)
	else:
		_spawn_spark(VFX_LETHAL_HIT, origin, width * 0.85, clear)


## 人越多，沙塵與殘影越少（1 = 照原本的量）：四個人以下不減，十個人時別人剩一半、自己的剩八成五。
func effect_amount(own: bool) -> float:
	var crowd := clampf(float(get_tree().get_node_count_in_group(SlimeCharacter.GROUP) - CROWD_FROM) / (CROWD_FULL - CROWD_FROM), 0.0, 1.0)
	return lerpf(1.0, CROWD_OWN_AMOUNT if own else CROWD_AMOUNT, crowd)


## 一團沙塵。面積照 effect_amount 縮小。
func _spawn_dust(at: Vector3, width: float, own: bool) -> void:
	SpriteVfx.spawn(self, VFX_DUST, at, width * sqrt(effect_amount(own)))


## 每隻角色一條拖尾，第一次看到就建（角色數固定，之後不會再建）。
func _ensure_trails() -> void:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if _trails.has(character):
			continue
		var trail := CombatTrail.new()
		trail.setup(character)
		trail.amount = effect_amount(character.is_local_player)
		add_child(trail)
		_trails[character] = trail


## 某隻角色的拖尾（測試用；還沒建就回傳 null）。
func trail_of(character: SlimeCharacter) -> CombatTrail:
	return _trails.get(character)


## 落地震波圈：平貼地面，大小跟著這一下的攻擊半徑走（吃了「變大」會比較大）；有打中人時更大。
func _spawn_land_ring(center: Vector3, radius: float, strong: bool) -> void:
	var ratio := LAND_RING_STRONG_WIDTH_RATIO if strong else LAND_RING_WIDTH_RATIO
	SpriteVfx.spawn(
		self, VFX_LAND_RING, center, radius * ratio,
		SpriteVfx.Facing.GROUND, LAND_RING_GROUND_STRETCH
	)


## 擊飛方向（水平、已正規化）：從攻擊者往被打的人。兩個疊在一起就用攻擊者的面向。
func _away_from(attacker: SlimeCharacter, victim: SlimeCharacter) -> Vector3:
	var away := victim.global_position - attacker.global_position
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(attacker.facing.x, 0.0, attacker.facing.z)
	return away.normalized() if away.length() > 0.001 else Vector3.ZERO


## 鏡頭拉近要對準哪裡：這一下打死的人（取第一個），找不到就用落點。
func _kill_point(victims: Array, center: Vector3) -> Vector3:
	for victim: SlimeCharacter in victims:
		if not victim.is_alive():
			return victim.global_position
	return center


## 擊殺音效的音高：玩家自己的擊殺照連殺數升調（每多一隻升一個半音），別人的擊殺不升。
func _kill_pitch(attacker: SlimeCharacter, kills: int) -> float:
	if not attacker.is_local_player:
		return 1.0
	kill_streak += kills
	_kill_streak_left = _cfg.kill_streak_window
	var semitones := mini(kill_streak - 1, _cfg.kill_streak_max_semitones)
	return pow(2.0, semitones / 12.0)


## 擊飛煙尾：被擊飛、飛得夠快的人身後每隔一小段冒一團煙。停頓中不冒。
func _update_knockback_trails(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		var flying := (
			character.state == SlimeCharacter.State.KNOCKBACK
			and not character.hit_stop.is_active()
			and Vector2(character.velocity.x, character.velocity.z).length() >= _cfg.knockback_trail_min_speed
		)
		if not flying:
			_trail_clock.erase(character)
			continue
		var left: float = _trail_clock.get(character, 0.0) - delta
		if left <= 0.0:
			left += _cfg.knockback_trail_interval / effect_amount(character.is_local_player)
			var at := character.global_position + Vector3.UP * (character.visual_height + _cfg.body_radius * 0.5)
			_spawn_dust(at, _cfg.knockback_trail_width, character.is_local_player)
		_trail_clock[character] = left


func _start_slowmo() -> void:
	if _cfg.kill_slowmo_scale >= 1.0 or _cfg.kill_slowmo_time <= 0.0:
		return
	_slowmo_left = _cfg.kill_slowmo_time
	_apply_time_scale()


## 跳斬樣張：整個畫面頓 seconds 秒（真實時間）。跟擊殺慢動作同一套（改 Engine.time_scale，頓完照原本的慢動作接下去）。
## 正在頓、或剛頓完 FREEZE_GAP 秒內再叫不會疊加，所以好幾個人連著砸也不會一直卡。
func freeze_frame(seconds: float) -> void:
	if seconds <= 0.0 or _freeze_left > 0.0 or _freeze_gap > 0.0:
		return
	_freeze_left = seconds
	_freeze_gap = seconds + SlashStyle.FREEZE_GAP
	_apply_time_scale()


func _apply_time_scale() -> void:
	var slow := _cfg.kill_slowmo_scale if _slowmo_left > 0.0 else 1.0
	if _freeze_left > 0.0:
		slow = minf(slow, SlashStyle.FREEZE_SCALE)
	Engine.time_scale = base_time_scale * minf(slow, finale_time_scale)


func _volume_for(involved: bool) -> float:
	return 0.0 if involved else BYSTANDER_VOLUME_DB
