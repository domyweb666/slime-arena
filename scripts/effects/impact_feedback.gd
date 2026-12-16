class_name ImpactFeedback
extends Node3D
## 打擊感總指揮：聽戰鬥事件，負責 Hit Stop、像素特效、碎片、鏡頭震動、音效、擊殺慢動作。
## 戰鬥邏輯完全不知道這個檔案存在，拿掉它遊戲照樣能玩，只是沒有手感。

## 自己沒參與的戰鬥，音量降這麼多（dB）。
const BYSTANDER_VOLUME_DB := -9.0
## 圈外扣血的受擊聲音量（dB）。
const ZONE_HURT_VOLUME_DB := -11.0

## 像素特效：assets/vfx 底下的資料夾名。
const VFX_DUST := "dust-puff"
const VFX_LAND_RING := "shockwave-ring"
const VFX_HIT := "hit-spark"
const VFX_LETHAL_HIT := "crit-hit"
const VFX_DEATH := "death-poof"
const VFX_RESPAWN := "respawn-shimmer"
const VFX_PICKUP := "star-burst-pickup"
## 各特效一格畫布在世界裡的寬（公尺）。角色直徑約 1.2 公尺。
const JUMP_DUST_WIDTH := 2.2
const LAND_DUST_WIDTH := 3.4
const HIT_WIDTH := 2.6
const LETHAL_HIT_WIDTH := 3.8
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

var _camera_rig: CameraRig
var _stealth: StealthSystem
var _cfg: GameConfig
var _slowmo_left := 0.0
## 玩家連續擊殺幾隻，與離歸零還剩幾秒（真實時間）。
var kill_streak := 0
var _kill_streak_left := 0.0
## 擊飛煙尾：每隻角色離下一團煙還有幾秒。
var _trail_clock: Dictionary = {}


func setup(camera_rig: CameraRig, stealth: StealthSystem) -> void:
	_camera_rig = camera_rig
	_stealth = stealth


func _ready() -> void:
	assert(_camera_rig != null and _stealth != null, "ImpactFeedback 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_jumped.connect(_on_slash_jumped)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.slash_denied.connect(_on_slash_denied)
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.death_burst.connect(_on_death_burst)
	GameEvents.character_respawned.connect(_on_character_respawned)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.zone_damaged.connect(_on_zone_damaged)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.item_used.connect(_on_item_used)
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	GameEvents.mine_triggered.connect(_on_mine_triggered)
	GameEvents.air_clashed.connect(_on_air_clashed)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if _kill_streak_left > 0.0:
		_kill_streak_left -= real_delta
		if _kill_streak_left <= 0.0:
			kill_streak = 0
	_update_knockback_trails(delta)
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


func _on_slash_jumped(character: SlimeCharacter) -> void:
	SpriteVfx.spawn(self, VFX_DUST, character.global_position, JUMP_DUST_WIDTH)
	var volume := _volume_for(character.is_local_player)
	Sfx.play(&"jump", volume - 4.0)
	Sfx.play(&"whoosh", volume - 8.0)


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, kills: int) -> void:
	var involved := attacker.is_local_player
	for victim: SlimeCharacter in victims:
		involved = involved or victim.is_local_player
	var shake_scale := 1.0 if involved else _cfg.bystander_shake_scale
	var volume := _volume_for(involved)
	var has_hit := not victims.is_empty()

	_spawn_land_ring(center, attacker.slash.cast_radius(), has_hit)
	SpriteVfx.spawn(self, VFX_DUST, center, LAND_DUST_WIDTH)
	Sfx.play(&"land", volume)

	if not has_hit:
		_camera_rig.add_shake(_cfg.shake_land * shake_scale)
		return

	# 命中：攻擊者與被打的人一起定格。
	var stop_time := _cfg.hitstop_kill if kills > 0 else _cfg.hitstop_hit
	attacker.hit_stop.apply(stop_time)
	for victim: SlimeCharacter in victims:
		victim.hit_stop.apply(stop_time)

	if kills > 0:
		_camera_rig.add_shake(_cfg.shake_kill * shake_scale)
		Sfx.play(&"heavy_hit", volume + 2.0, _cfg.kill_pitch)
		Sfx.play(&"land", volume + 2.0 + _cfg.kill_bass_db, _cfg.kill_bass_pitch)
		if involved:
			# 擊殺音效不加隨機音高，連殺升調才聽得出一階一階。
			Sfx.play(&"kill", volume - 2.0, _kill_pitch(attacker, kills), 0.0)
			_start_slowmo()
			_camera_rig.punch_at(_kill_point(victims, center))
	else:
		_camera_rig.add_shake(_cfg.shake_hit * shake_scale)
		Sfx.play(&"hit", volume, _cfg.hit_pitch)
		Sfx.play(&"land", volume + _cfg.hit_bass_db, _cfg.hit_bass_pitch)


func _on_slash_denied(character: SlimeCharacter) -> void:
	if character.is_local_player:
		Sfx.play(&"deny", -6.0)


## 被打中：普通一擊爆小火花，致命一擊換成更大的暴擊爆開。
## 火花往擊飛方向（從攻擊者往外）偏，後面再補一團小的，看起來是被砸出去；擊殺另外在反方向補一團大的。
func _on_character_hit(
	victim: SlimeCharacter, attacker: SlimeCharacter, _damage: int, lethal: bool
) -> void:
	var origin := victim.global_position + Vector3.UP * (_cfg.body_radius + victim.visual_height)
	var away := _away_from(attacker, victim)
	var main_at := origin + away * _cfg.hit_spark_shift
	var trail_at := main_at + away * _cfg.hit_spark_trail_gap
	SpriteVfx.spawn(self, VFX_HIT, trail_at, HIT_WIDTH * _cfg.hit_spark_trail_scale)
	if lethal:
		SpriteVfx.spawn(self, VFX_LETHAL_HIT, main_at, LETHAL_HIT_WIDTH)
		var back_at := origin - away * _cfg.kill_spark_back_shift
		SpriteVfx.spawn(self, VFX_HIT, back_at, HIT_WIDTH * _cfg.kill_spark_back_scale)
	else:
		SpriteVfx.spawn(self, VFX_HIT, main_at, HIT_WIDTH)
	if victim.is_local_player:
		Sfx.play(&"hurt", -2.0)


func _on_death_burst(victim: SlimeCharacter, direction: Vector3) -> void:
	var origin := victim.global_position + Vector3.UP * _cfg.body_radius
	var chunks := ParticleBurst.Spec.new()
	chunks.color = victim.body_color
	chunks.amount = 30
	chunks.lifetime = 0.8
	chunks.speed_min = 4.0
	chunks.speed_max = 11.0
	chunks.direction = (direction + Vector3.UP * 0.8).normalized()
	chunks.spread = 80.0
	chunks.size = 0.3
	ParticleBurst.spawn(self, origin, chunks)
	# 身體色的方塊碎塊保留（看得出是誰死掉），原本的白色小方塊換成像素煙霧爆開。
	SpriteVfx.spawn(self, VFX_DEATH, origin, DEATH_WIDTH)

	Sfx.play(&"death", _volume_for(victim.is_local_player) - 2.0)


## 復活：光柱往下收成一圈腳下的光環。圖裡同時有直立光柱和腳下光環，所以面向鏡頭、錨點在腳下。
func _on_character_respawned(character: SlimeCharacter) -> void:
	SpriteVfx.spawn(self, VFX_RESPAWN, character.global_position, RESPAWN_WIDTH)
	if character.is_local_player:
		Sfx.play(&"respawn", -4.0)


## 撿到技能書：頭頂一顆星星爆開。自己撿到才有聲音。躲在草裡玩家看不到的人撿，不爆星星（會洩漏位置）。
func _on_book_acquired(character: SlimeCharacter, _book_type: int) -> void:
	if not _stealth.visible_to_local(character):
		return
	var origin := character.global_position + Vector3.UP * (_cfg.body_radius * PICKUP_HEIGHT_RATIO)
	SpriteVfx.spawn(self, VFX_PICKUP, origin, PICKUP_WIDTH)
	if character.is_local_player:
		Sfx.play(&"pickup", -3.0)


## 在安全區外被扣血：自己被扣才有聲音，比被跳斬打中小聲。
func _on_zone_damaged(victim: SlimeCharacter, _damage: int) -> void:
	if victim.is_local_player:
		Sfx.play(&"hurt", ZONE_HURT_VOLUME_DB)


## 撿到問號箱：跟撿書一樣頭頂星星爆開，自己撿到才有聲音。躲在草裡玩家看不到的人撿，不爆星星。
func _on_item_acquired(character: SlimeCharacter, _item_type: int) -> void:
	if not _stealth.visible_to_local(character):
		return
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
	var origin := defender.global_position + Vector3.UP * (_cfg.body_radius + defender.visual_height)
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


## 擊飛煙尾：被擊飛、飛得夠快的人身後每隔一小段冒一團煙。停頓中不冒；玩家看不到的人不冒。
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
			left += _cfg.knockback_trail_interval
			if _stealth.visible_to_local(character):
				var at := character.global_position + Vector3.UP * (character.visual_height + _cfg.body_radius * 0.5)
				SpriteVfx.spawn(self, VFX_DUST, at, _cfg.knockback_trail_width)
		_trail_clock[character] = left


func _start_slowmo() -> void:
	if _cfg.kill_slowmo_scale >= 1.0 or _cfg.kill_slowmo_time <= 0.0:
		return
	_slowmo_left = _cfg.kill_slowmo_time
	_apply_time_scale()


func _apply_time_scale() -> void:
	var slow := _cfg.kill_slowmo_scale if _slowmo_left > 0.0 else 1.0
	Engine.time_scale = base_time_scale * slow


func _volume_for(involved: bool) -> float:
	return 0.0 if involved else BYSTANDER_VOLUME_DB
