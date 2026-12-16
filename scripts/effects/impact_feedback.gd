class_name ImpactFeedback
extends Node3D
## 打擊感總指揮：聽戰鬥事件，負責 Hit Stop、震波、碎片、鏡頭震動、音效、擊殺慢動作。
## 戰鬥邏輯完全不知道這個檔案存在，拿掉它遊戲照樣能玩，只是沒有手感。

## 自己沒參與的戰鬥，音量降這麼多（dB）。
const BYSTANDER_VOLUME_DB := -9.0
## 圈外扣血的受擊聲音量（dB）。
const ZONE_HURT_VOLUME_DB := -11.0
const SPARK_COLOR := Color(1.0, 0.95, 0.55)
const DUST_COLOR := Color(0.99, 0.96, 0.86)

## 測試用：整體時間倍率（平常是 1）。慢動作會乘在這個上面。
var base_time_scale := 1.0:
	set(value):
		base_time_scale = value
		_apply_time_scale()

var _camera_rig: CameraRig
var _cfg: GameConfig
var _slowmo_left := 0.0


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
	GameEvents.death_burst.connect(_on_death_burst)
	GameEvents.character_respawned.connect(_on_character_respawned)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.zone_damaged.connect(_on_zone_damaged)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _slowmo_left <= 0.0:
		return
	_slowmo_left -= delta / maxf(Engine.time_scale, 0.001)
	if _slowmo_left <= 0.0:
		_apply_time_scale()


func _on_slash_started(character: SlimeCharacter, target: Vector3) -> void:
	if not character.is_local_player and not _cfg.show_enemy_landing_marker:
		return
	var marker := LandingMarker.new()
	marker.setup(character, target)
	add_child(marker)


func _on_slash_jumped(character: SlimeCharacter) -> void:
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

	_spawn_shockwave(center, attacker.body_color, has_hit)
	_spawn_dust(center)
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
		Sfx.play(&"heavy_hit", volume + 2.0)
		if involved:
			Sfx.play(&"kill", volume - 2.0, 1.0, 0.0)
			_start_slowmo()
	else:
		_camera_rig.add_shake(_cfg.shake_hit * shake_scale)
		Sfx.play(&"hit", volume)


func _on_slash_denied(character: SlimeCharacter) -> void:
	if character.is_local_player:
		Sfx.play(&"deny", -6.0)


func _on_character_hit(
	victim: SlimeCharacter, attacker: SlimeCharacter, _damage: int, lethal: bool
) -> void:
	var away := victim.global_position - attacker.global_position
	away.y = 0.0
	var sparks := ParticleBurst.Spec.new()
	sparks.color = SPARK_COLOR
	sparks.amount = 22 if lethal else 14
	sparks.lifetime = 0.35
	sparks.speed_min = 6.0
	sparks.speed_max = 13.0
	sparks.direction = (away.normalized() + Vector3.UP * 0.6).normalized()
	sparks.spread = 55.0
	sparks.gravity = Vector3(0.0, -10.0, 0.0)
	sparks.size = 0.2
	var origin := victim.global_position + Vector3.UP * (_cfg.body_radius + victim.visual_height)
	ParticleBurst.spawn(self, origin, sparks)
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

	var pop := ParticleBurst.Spec.new()
	pop.color = Color.WHITE
	pop.amount = 14
	pop.lifetime = 0.3
	pop.speed_min = 5.0
	pop.speed_max = 9.0
	pop.size = 0.18
	ParticleBurst.spawn(self, origin, pop)

	Sfx.play(&"death", _volume_for(victim.is_local_player) - 2.0)


func _on_character_respawned(character: SlimeCharacter) -> void:
	var wave := Shockwave.new()
	wave.setup(character.global_position, _cfg.body_radius * 2.5, character.body_color, false, true)
	add_child(wave)
	if character.is_local_player:
		Sfx.play(&"respawn", -4.0)


## 撿到技能書：腳下一圈書的顏色往內收。自己撿到才有聲音。
func _on_book_acquired(character: SlimeCharacter, book_type: int) -> void:
	var color := SkillBook.color(book_type as SkillBook.Type)
	var wave := Shockwave.new()
	wave.setup(character.global_position, _cfg.body_radius * 3.0, color, false, true)
	add_child(wave)
	if character.is_local_player:
		Sfx.play(&"pickup", -3.0)


## 在安全區外被扣血：自己被扣才有聲音，比被跳斬打中小聲。
func _on_zone_damaged(victim: SlimeCharacter, _damage: int) -> void:
	if victim.is_local_player:
		Sfx.play(&"hurt", ZONE_HURT_VOLUME_DB)


func _spawn_shockwave(center: Vector3, color: Color, strong: bool) -> void:
	var wave := Shockwave.new()
	wave.setup(center, _cfg.slash_radius, color, strong)
	add_child(wave)


func _spawn_dust(center: Vector3) -> void:
	var dust := ParticleBurst.Spec.new()
	dust.color = DUST_COLOR
	dust.amount = 18
	dust.lifetime = 0.4
	dust.speed_min = 5.0
	dust.speed_max = 9.0
	# 方向取水平、角度開到 180、再壓扁：變成貼著地面往四周噴的一圈。
	dust.direction = Vector3.BACK
	dust.spread = 180.0
	dust.flatness = 0.85
	dust.gravity = Vector3(0.0, -4.0, 0.0)
	dust.size = 0.2
	ParticleBurst.spawn(self, center + Vector3.UP * 0.15, dust)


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
