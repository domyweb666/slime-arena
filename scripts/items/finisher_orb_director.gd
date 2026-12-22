class_name FinisherOrbDirector
extends Node3D
## 必殺球的總管：照 GameConfig「必殺球」的時刻表出球、管誰打中、打破的人拿到必殺「三連斬」，
## 三連斬落地時多畫一圈震波。
## 時刻表：對戰時間到「出現時間 − 預告秒數」時，在安全區裡（不在木箱上）挑一點，地上畫預告圈、發 orb_warned
## （HUD 跳「必殺球要出現了」）；預告秒數過後在那一點出球。上一顆還在場上或還在預告，這一顆就不出。
## 時刻表跟縮圈一樣照「對戰已經過了幾秒」算；對戰計時停著（MatchManager 沒在跑，例如自動試玩的單項測試）時也跟著停。
## 打中：任何人的跳斬落點在球腳下的圈裡（FinisherOrb.can_be_hit_at）就算一下，大家一起累積；
## 打滿就破，打破那一下的人（還活著的話）拿到三連斬。

## 預告：地上畫出預告圈。point 是球會出現的位置（地面上）。
signal orb_warned(point: Vector3)
signal orb_spawned(orb: FinisherOrb)
## 有人打中球一下。hits_left 是這一下之後還要打幾下（0 = 這一下打破了）。
signal orb_struck(orb: FinisherOrb, attacker: SlimeCharacter, hits_left: int)
## 球被打破。breaker 是打破的人（他這一刻已經死了就是 null，沒人拿到三連斬）。
signal orb_broken(orb: FinisherOrb, breaker: SlimeCharacter)
signal finisher_gained(character: SlimeCharacter)
## 某人的三連斬沒了（用完、時間到、死掉）。reason 是 Finisher.EndReason。
signal finisher_ended(character: SlimeCharacter, reason: int)

## 預告圈：在哪些群組（測試清場用）、多大、離地多高、虛線幾段、一閃一閃多快。
const WARNING_GROUP := &"finisher_orb_warnings"
const WARNING_HEIGHT := 0.05
const WARNING_DASHES := 18.0
const WARNING_BLINK_SPEED := 4.0
## 出球的點離圈邊與牆至少幾公尺。
const SPAWN_MARGIN := 2.0
## 三連斬落地多一圈震波：從攻擊圈的幾倍擴到幾倍、花幾秒；線寬；群組（測試數用）。
const FINISHER_WAVE_GROUP := &"finisher_waves"
const FINISHER_WAVE_FROM := 0.5
const FINISHER_WAVE_TO := 1.35
const FINISHER_WAVE_TIME := 0.4
const FINISHER_WAVE_WIDTH := 0.1
## 平塗（手繪特效風）的震波不平滑放大，分這麼多階跳著變大（每階停 FINISHER_WAVE_TIME ÷ 階數 秒），不淡出。
const FLAT_WAVE_STEPS := 5
## 另外疊一張像素震波（比一般落地的大一號）：一格畫布寬 = 攻擊半徑 × 這個倍數。
const FINISHER_WAVE_VFX_RATIO := 4.0
## 震波素材是斜看的橢圓，平貼地面時縱向拉長這麼多倍才是正圓（跟 ImpactFeedback 一樣）。
const VFX_GROUND_STRETCH := 3.4
## 特效素材（assets/vfx 底下的資料夾名）與大小（公尺）。
const VFX_SHOCKWAVE := "shockwave-ring"
const VFX_HIT := "hit-spark"
const VFX_BREAK := "crit-hit"
const VFX_BREAK_STARS := "star-burst-pickup"
const VFX_SPAWN := "respawn-shimmer"
const HIT_VFX_WIDTH := 2.2
const BREAK_VFX_WIDTH := 4.2
const BREAK_STARS_WIDTH := 3.0
const SPAWN_VFX_WIDTH := 2.6
## 鏡頭震動（0～1）：打中球、打破球、三連斬落地。玩家沒參與時照 bystander_shake_scale 縮小。
const SHAKE_ORB_HIT := 0.3
const SHAKE_ORB_BREAK := 0.6
const SHAKE_FINISHER_WAVE := 0.35
## 卡通模式的預告圈與震波顏色；平塗模式用色票（PINK、CREAM）。
const CARTOON_WARNING_COLOR := Color(1.0, 0.5, 0.85)
const CARTOON_WAVE_COLOR := Color(1.0, 0.9, 0.45)


## 地上的預告圈：一閃一閃，填色從圓心慢慢長滿，時間到發 finished。
class Warning:
	extends GroundRing
	signal finished(point: Vector3)
	var duration := 0.0
	var _left := 0.0
	var _clock := 0.0

	func _ready() -> void:
		add_to_group(FinisherOrbDirector.WARNING_GROUP)
		_left = duration

	func _process(delta: float) -> void:
		_clock += delta
		_left -= delta
		set_fill_ratio(clampf(1.0 - _left / maxf(duration, 0.001), 0.0, 1.0))
		set_opacity(0.6 + 0.4 * absf(sin(_clock * PI * FinisherOrbDirector.WARNING_BLINK_SPEED * 0.5)))
		if _left <= 0.0:
			finished.emit(Vector3(global_position.x, 0.0, global_position.z))
			queue_free()
			set_process(false)


var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
var _characters: Array[SlimeCharacter] = []
var _camera_rig: CameraRig
## 時刻表上已經走到第幾顆（跟縮圈一樣，跨過那一刻才觸發）。
var _warned_count := 0


func setup(
	match_manager: MatchManager, safe_zone: SafeZone, characters: Array[SlimeCharacter], camera_rig: CameraRig
) -> void:
	_match = match_manager
	_zone = safe_zone
	_characters = characters
	_camera_rig = camera_rig


func _ready() -> void:
	assert(_match != null and _zone != null, "FinisherOrbDirector 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	_validate_schedule()
	_warned_count = _events_reached(_match.elapsed())
	GameEvents.slash_landed.connect(_on_slash_landed)
	for character in _characters:
		var finisher := character.slash.finisher
		finisher.gained.connect(func() -> void: finisher_gained.emit(character))
		finisher.ended.connect(func(reason: Finisher.EndReason) -> void: finisher_ended.emit(character, reason))


func _process(_delta: float) -> void:
	# 搶果凍玩法不出必殺球。
	if _cfg.jelly_mode or not _match.is_running() or not _match.can_process():
		return
	var reached := _events_reached(_match.elapsed())
	if reached < _warned_count:
		# 對戰時間被往回調（只有測試會這樣）：照新的時間重新對齊，之後跨過去才會再出。
		_warned_count = reached
		return
	if reached == _warned_count:
		return
	_warned_count = reached
	_announce()


## 場上現在的球（沒有就是 null）。
func current_orb() -> FinisherOrb:
	for node in get_tree().get_nodes_in_group(FinisherOrb.GROUP):
		var orb := node as FinisherOrb
		if not orb.is_broken():
			return orb
	return null


## 在 point 出一顆球（預告結束時呼叫；測試也直接用）。回傳那顆球。
func spawn_at(point: Vector3) -> FinisherOrb:
	var orb := FinisherOrb.new()
	orb.name = "FinisherOrb"
	orb.setup(point, _zone)
	add_child(orb)
	SpriteVfx.spawn(self, VFX_SPAWN, orb.ground_position(), SPAWN_VFX_WIDTH)
	Sfx.play(&"respawn", -4.0, 1.3)
	orb_spawned.emit(orb)
	return orb


## 時刻表上到這個時間已經該預告的有幾顆。
func _events_reached(elapsed: float) -> int:
	var count := 0
	for spawn_time in _cfg.finisher_orb_spawn_at:
		if elapsed >= spawn_time - _cfg.finisher_orb_warning_time:
			count += 1
	return count


## 預告下一顆：場上還有球或還在預告就跳過這一顆。
func _announce() -> void:
	if current_orb() != null or not get_tree().get_nodes_in_group(WARNING_GROUP).is_empty():
		print("[必殺球] 上一顆還在場上，第 %d 顆不出" % _warned_count)
		return
	var point := _zone.random_point_inside(SPAWN_MARGIN)
	var warning := Warning.new()
	warning.name = "OrbWarning"
	warning.duration = _cfg.finisher_orb_warning_time
	warning.position = Vector3(point.x, WARNING_HEIGHT, point.z)
	warning.set_radius(_cfg.finisher_orb_hit_radius)
	warning.set_ring_width(0.1)
	warning.set_dashes(WARNING_DASHES)
	# 平塗：手繪圈線（斷口照手繪圖，虛線段數不用）。
	warning.use_sketch()
	var color: Color = FlatPalette.PINK if Art.is_flat() else CARTOON_WARNING_COLOR
	warning.set_colors(Color(color, 0.95), Color(color, 0.3))
	warning.set_fill_ratio(0.0)
	warning.finished.connect(_on_warning_finished)
	add_child(warning)
	orb_warned.emit(point)


func _on_warning_finished(point: Vector3) -> void:
	if not _match.is_running():
		return
	spawn_at(point)


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int) -> void:
	if attacker.slash.last_cast_was_finisher():
		_play_finisher_wave(attacker, center)
	for node in get_tree().get_nodes_in_group(FinisherOrb.GROUP):
		var orb := node as FinisherOrb
		if not orb.can_be_hit_at(center):
			continue
		var broke := orb.strike(center, attacker.facing)
		orb_struck.emit(orb, attacker, orb.hits_left)
		if broke:
			_break(orb, attacker)
		else:
			SpriteVfx.spawn(self, VFX_HIT, orb.ball_position(), HIT_VFX_WIDTH)
			Sfx.play(&"hit", _volume_for(attacker), 1.4)
			_shake(SHAKE_ORB_HIT, attacker)


## 打破：爆開、收掉球，打破的人還活著就拿到三連斬。
func _break(orb: FinisherOrb, attacker: SlimeCharacter) -> void:
	var at := orb.ball_position()
	SpriteVfx.spawn(self, VFX_BREAK, at, BREAK_VFX_WIDTH)
	SpriteVfx.spawn(self, VFX_BREAK_STARS, at, BREAK_STARS_WIDTH)
	Sfx.play(&"heavy_hit", _volume_for(attacker), 1.2)
	Sfx.play(&"pickup", _volume_for(attacker) + 2.0, 1.0)
	_shake(SHAKE_ORB_BREAK, attacker)
	orb.shatter()
	var breaker: SlimeCharacter = attacker if attacker.is_alive() else null
	if breaker != null:
		breaker.slash.finisher.grant()
	orb_broken.emit(orb, breaker)


## 三連斬落地：在一般的落地震波外面再擴一圈（攻擊圈已經放大），加一張大一號的像素震波。
func _play_finisher_wave(attacker: SlimeCharacter, center: Vector3) -> void:
	var radius := attacker.slash.cast_radius()
	var color: Color = FlatPalette.CREAM if Art.is_flat() else CARTOON_WAVE_COLOR
	var wave := GroundRing.new()
	wave.name = "FinisherWave"
	wave.add_to_group(FINISHER_WAVE_GROUP)
	wave.position = Vector3(center.x, WARNING_HEIGHT + 0.01, center.z)
	wave.set_ring_width(FINISHER_WAVE_WIDTH)
	# 平塗：手繪圈線。
	wave.use_sketch()
	wave.set_colors(Color(color, 1.0), Color(color, 0.12))
	wave.set_radius(radius * FINISHER_WAVE_FROM)
	add_child(wave)
	if Art.is_flat():
		# 平塗：跳格放大（先快後慢），每階停一下，不淡出；最後一階停完直接消失。
		var step_time := FINISHER_WAVE_TIME / FLAT_WAVE_STEPS
		var steps := wave.create_tween()
		for step in range(1, FLAT_WAVE_STEPS):
			var left := 1.0 - float(step) / (FLAT_WAVE_STEPS - 1)
			var ratio := lerpf(FINISHER_WAVE_FROM, FINISHER_WAVE_TO, 1.0 - left * left)
			steps.tween_interval(step_time)
			steps.tween_callback(wave.set_radius.bind(radius * ratio))
		steps.tween_interval(step_time)
		steps.tween_callback(wave.queue_free)
	else:
		var tween := wave.create_tween().set_parallel()
		tween.tween_property(wave, ^"scale", Vector3(radius * FINISHER_WAVE_TO, 1.0, radius * FINISHER_WAVE_TO), FINISHER_WAVE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_method(wave.set_opacity, 1.0, 0.0, FINISHER_WAVE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(wave.queue_free)
	SpriteVfx.spawn(self, VFX_SHOCKWAVE, center, radius * FINISHER_WAVE_VFX_RATIO, SpriteVfx.Facing.GROUND, VFX_GROUND_STRETCH)
	Sfx.play(&"heavy_hit", _volume_for(attacker) - 2.0, 0.7)
	_shake(SHAKE_FINISHER_WAVE, attacker)


func _shake(amount: float, attacker: SlimeCharacter) -> void:
	if _camera_rig == null:
		return
	var factor := 1.0 if attacker.is_local_player else _cfg.bystander_shake_scale
	_camera_rig.add_shake(amount * factor)


## 玩家自己打的照原音量，別人打的小聲一點（跟 ImpactFeedback 的旁觀音量一樣）。
func _volume_for(attacker: SlimeCharacter) -> float:
	return 0.0 if attacker.is_local_player else ImpactFeedback.BYSTANDER_VOLUME_DB


## 時刻表要照時間先後排、每一顆都要晚於預告秒數（不然開場就要預告）。填錯就大聲停下。
func _validate_schedule() -> void:
	assert(_cfg.finisher_orb_warning_time >= 0.0, "finisher_orb_warning_time 不能是負的")
	var previous := -INF
	for spawn_time in _cfg.finisher_orb_spawn_at:
		assert(
			spawn_time >= _cfg.finisher_orb_warning_time and spawn_time > previous,
			"必殺球時刻表填錯：%s（要照時間先後排，每一顆都要晚於預告的 %.1f 秒）"
			% [_cfg.finisher_orb_spawn_at, _cfg.finisher_orb_warning_time],
		)
		previous = spawn_time
