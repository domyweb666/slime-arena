class_name GladiatorVisual
extends Node3D
## 大劍客的外觀：骨架模型、動作、地面影子、腳下亮圈、護盾泡泡。只看角色的狀態決定播哪段動作，不影響任何規則。
## 動作的播放速度去配遊戲的時間（蓄勢、滯空、招式各要幾秒由規則決定），不是反過來。
##
## 節點層級（由外到內）：HeightPivot（跳起高度、被打時歪一下，原點在腳底）→ Core（被打飛時整個人往後倒，原點在身體中央）
## → Yaw（面向，原點回到腳底）→ Model（gladiator.glb，正面是 +Z）。

const MODEL := preload("res://assets/gladiator/gladiator.glb")
const TEAM_SHADER := preload("res://assets/gladiator/gladiator_team.gdshader")
const OUTLINE_SHADER := preload("res://shaders/style2/ink_outline.gdshader")
const GHOST_SHADER := preload("res://shaders/gladiator_ghost.gdshader")
const BASE_TEXTURE := preload("res://assets/gladiator/gladiator_base.png")
const MASK_TEXTURE := preload("res://assets/gladiator/gladiator_mask.png")
const ANIMATION_PLAYER_PATH := ^"AnimationPlayer"
const SKELETON_PATH := ^"GladiatorRig/Skeleton3D"

## 會循環的動作（模型檔裡沒帶循環設定）。
const LOOPING: Array[StringName] = [&"idle", &"run", &"leap_air", &"victory"]
## 揮劍的動作：旋風斬、沒有自己造型的陀螺用。
const SWING_CLIPS: Array[StringName] = [&"attack_1", &"attack_2"]
## run 這段動作對應每秒跑幾公尺（照模型的 README），跑多快就照比例播，腳才不會滑。
const RUN_CLIP_SPEED := 5.5
## 走得比這個快才算在跑。
const RUN_MIN_SPEED := 0.6
## 重摔起身時多留幾秒不播完（要比最慢的一格長）。
const SLAM_TAIL := 0.05
## leap_slam 播到這一刻是劍砸到地，要剛好對上落地。
const SLAM_CONTACT := 0.1
## 菁英自己的模型（assets/gladiator/elite/<id>.glb）：共用的貼圖與材質、會循環的動作。
const ELITE_SHADER := EliteData.ART_DIR + "elite_team.gdshader"
const ELITE_TEXTURES: Dictionary[StringName, String] = {
	&"base_tex": EliteData.ART_DIR + "elite_base.png", &"mask_tex": EliteData.ART_DIR + "elite_mask.png", &"glow_tex": EliteData.ART_DIR + "elite_glow.png",
}
const ELITE_LOOPING: Array[StringName] = [&"bull_ready", &"bull_charge", &"spin_loop", &"wall_hold", &"spear_empty", &"spear_empty_idle"]
## 成名技播哪幾段：warn 警示、active 出招中、rest 破綻，照那一段幾秒縮放。
## strike 是打出去的那一下，播到第 hit 秒打中，所以警示剩 hit 秒就開始播，一路播過出招那一刻。跳起來的部分用一般跳斬的動作。
const MOVE_CLIPS: Dictionary[String, Dictionary] = {
	"bull": {"warn": &"bull_ready", "active": &"bull_charge", "rest": &"bull_crash"},
	"net": {"strike": &"net_throw", "hit": 0.5, "rest": &"net_pull"},
	"spin": {"active": &"spin_loop", "rest": &"spin_dizzy"},
	"wall": {"warn": &"wall_hold", "strike": &"wall_bash", "hit": 0.25},
	"triple": {"rest": &"triple_tired"},
	"crack": {"warn": &"crack_ready", "strike": &"crack_slam", "hit": 0.13, "rest": &"crack_stuck"},
	"spear": {"warn": &"spear_ready", "strike": &"spear_throw", "hit": 0.12, "rest": &"spear_pull"},
	"champion": {"strike": &"champion_wave", "hit": 0.31, "rest": &"champion_rest"},
}
## 玩家招式：spear_throw 播到第幾秒矛離手、wall_bash 播到第幾秒撞到；擺姿勢時離結尾至少留幾秒，才不會播完重來。
const SPEAR_LET_GO := 0.133
const BASH_CONTACT := 0.25
const POSE_TAIL := 0.05
## wall_hold 的腳步對應每秒走幾公尺（一般體型）。
const WALL_WALK_SPEED := 0.6
## 倒下時留在身上的：身體、手上的武器、布做的與掛在腰上的。其他的都會噴飛（盾、頭盔、肩甲、胸甲、護腿）。
const KEPT_PARTS: Array[StringName] = [&"Body", &"Sword", &"Sword_L", &"Cape", &"Ribbons", &"NetHip", &"RopeCoil"]
## 網手新造型丟出去的網（手上那一張飛出去）：離地幾公尺、每秒自轉幾弧度、手到網口多遠（網口對準判定的前緣）。
const NET_FLY_HEIGHT := 0.95
const NET_FLY_SPIN := 5.0
const NET_DEPTH := 0.55
const BLEND := 0.12
const FAST_BLEND := 0.05
## 邊跑邊挨一下時，腿換成跑步的樣子；換過去的速度（每秒）。
const LEG_BONES: Array[StringName] = [
	&"upperleg.l", &"lowerleg.l", &"foot.l", &"toes.l", &"upperleg.r", &"lowerleg.r", &"foot.r", &"toes.r",
]
const LEGS_FADE_SPEED := 10.0
## 倒地淡掉幾秒；布娃娃整套關掉時，倒地播完再躺幾秒。
const CORPSE_FADE := 0.3
const CORPSE_HOLD := 0.15
const TURN_SPEED := 16.0
## 彈簧每一小步最多幾秒。
const SPRING_STEP := 1.0 / 240.0
## 被跳斬打飛時整個人往飛的方向倒多少（弧度）。
const FLING_ANGLE := 0.95
const FROZEN_SHAKE := 0.06
## 復活無敵時身體閃爍：每隔這麼久亮滅一輪。
const INVULN_BLINK_PERIOD := 0.14
## 「變大」時身體長大／縮回的速度（每秒變化多少倍）。
const GROW_SPEED := 4.0
## 身體中央、頭頂（含羽冠）、名字離地，是身高的幾倍。
const CORE_RATIO := 0.5
const TOP_RATIO := 1.12

## 腳下的落影：橢圓短的那一邊是碰撞半徑的幾倍、朝畫面右下多伸出去幾倍。
const SHADOW_SCALE := 1.0
const SHADOW_REACH_RATIO := 1.1
const SHADOW_FADE_HEIGHT := 4.0
## 腳下的圈：只有自己有（奶油白的半透明圓盤、粗外環、深色描邊），對手的節點還在但不顯示。跳起來時留在地上。
## 多米 2026-12-25 說自己腳下那一圈很醜、要拿掉。改回 true 就會再出現。
const SHOW_OWN_FOOT_RING := false
const FOOT_RING_HEIGHT := 0.035
const FOOT_RING_RATIO := 1.3
const OWN_MARK_RATIO := 1.85
const OWN_MARK_RING_WIDTH := 0.22
const OWN_MARK_FILL_ALPHA := 0.35
const OWN_MARK_OUTLINE := 0.09
## 護盾泡泡：半徑是身高的幾倍、顏色、快沒了開始閃的秒數。
const SHIELD_RADIUS_RATIO := 0.62
const SHIELD_BLINK_TIME := 1.0
## 閃白與殘血變紅蓋上去多濃。
const FLASH_ALPHA := 0.55
## 自己被打時閃得淡一點，才一直認得出自己在哪。
const OWN_FLASH_ALPHA := 0.35
const HURT_ALPHA := 0.4
## 右手握把中心到劍尖幾公尺（照模型的 README）。
const SWORD_REACH := 1.5

## 結算舞台（ResultStage）指定的：身體幾倍大（0 = 沒上台，照平常）、開心還是難過。
var stage_scale := 0.0
var stage_face := &""

var _character: SlimeCharacter
var _cfg: GameConfig
var _radius := 0.6
var _height := 2.0

var _shadow: MeshInstance3D
## 描邊的材質，全部角色共用一個。
static var _outline: ShaderMaterial
var _shadow_material: ShaderMaterial
var _foot_ring: GroundRing
var _height_pivot: Node3D
var _core: Node3D
var _yaw: Node3D
var _model: Node3D
var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _ragdoll: Ragdoll
var _meshes: Array[MeshInstance3D] = []
var _material: ShaderMaterial
## 臉上的東西用的：跟 _material 一樣，少了描邊（FoeLook.is_smooth）。
var _smooth_material: ShaderMaterial
var _ghost_material: ShaderMaterial
var _overlay: StandardMaterial3D
## 聯賽裝備的網格（也在 _meshes 裡）與它們的材質。
var _gear_meshes: Array[MeshInstance3D] = []
var _gear_material: ShaderMaterial
var _gear_ghost_material: ShaderMaterial
var _shield: MeshInstance3D

## 用的是菁英自己的模型；模型裡這一招的動作都齊了；模型檔已經放大了幾倍。
var _is_elite_model := false
## 用的是哪一個新造型（FoeLook.NEW_LOOKS 的名字；空的 = 舊模型）：貼圖、步幅、跳斬時身體倒幾度跟舊的不一樣。
var _new_look := &""
var _has_move_clips := false
var _baked_scale := 1.0
## 用的是哪一種對手的造型（FoeLook）；空的 = 不是。握把到武器尖端幾公尺。
var _foe_kind := &""
var _sword_reach := SWORD_REACH
## 玩家招式借來的東西（SkillLook）：手上的矛或盾；放招時收起來的武器。
var _skill_prop: Node3D
var _put_away: Array[MeshInstance3D] = []
## 正在飛的那張網（只有網手的新造型有）。
var _flying_net: MeshInstance3D
## 這次出招已經開始播的那一段，與它屬於哪一次、第幾跳：播完停在最後一格，不重播。
var _once_clip := &""
var _once_mark := -1
## 已經印過「沒有造型」的菁英。
static var _reported: Dictionary[String, bool] = {}

## 腿的骨頭編號與 run 動作裡對應的旋轉軌。
var _leg_bones: PackedInt32Array = PackedInt32Array()
var _leg_tracks: PackedInt32Array = PackedInt32Array()
var _run_clip: Animation
var _run_phase := 0.0
var _legs := 0.0

var _flash := 0.0
## 被打方向歪一下：往哪邊歪多少（x、z 是世界方向，長度是弧度）與角速度。
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO
var _fling := Vector2.ZERO
## 跳斬樣張（SlashStyle）：身體往面向倒幾弧度（負的 = 後仰）；這次被打的閃白要多濃（0 = 照原本）。
var _lean := 0.0
var _flash_alpha := 0.0
var _clock := 0.0
var _appear := 1.0
var _grow := 1.0
## 決勝那一下輸的人，與他該往哪飛。
var _is_finale := false
var _finale_away := Vector3.ZERO
## 被打飛、還在外面的盔甲。
var _loose_armor: Array[LooseArmor] = []
## 倒地時模型在世界的哪裡（復活時角色先移走才通知外觀，屍體要留在原地）。
var _corpse_at := Transform3D.IDENTITY
## 倒地幾秒了（負的 = 沒倒地）。
var _corpse := -1.0
## 從倒地後第幾秒開始淡掉（負的 = 還沒）。
var _fade_from := -1.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "GladiatorVisual 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	_radius = _cfg.body_radius
	_height = _cfg.body_height
	_clock = randf() * 10.0
	_build_shadow()
	_build_foot_ring()
	_build_model()
	_build_shield()
	_yaw.rotation.y = _facing_yaw()


## 每幀更新（角色沒被 Hit Stop 凍住時）。
func update_visual(delta: float) -> void:
	_clock += delta
	_yaw.rotation.y = lerp_angle(_yaw.rotation.y, _facing_yaw(), 1.0 - exp(-TURN_SPEED * delta))
	_model.position = Vector3.ZERO
	_ragdoll.restore_animation()
	_pick_clip()
	_player.advance(delta)
	_step_legs(delta)
	_show_thrown_weapon()
	_show_skill_prop()

	_appear = move_toward(_appear, 1.0, delta * 4.0)
	_grow = move_toward(_grow, stage_scale if stage_scale > 0.0 else _character.body_scale(), delta * GROW_SPEED)
	var height := _character.visual_height
	_height_pivot.scale = Vector3.ONE * maxf(_appear, 0.001) * _grow
	_height_pivot.position = Vector3(0.0, height, 0.0)
	_step_tilt(delta)
	var body_delta := delta * (_ragdoll.config.finale_speed if _is_finale and _ragdoll.is_loose() else 1.0)
	_ragdoll.apply(body_delta)
	for piece in _loose_armor:
		piece.step(body_delta)
	# 復活無敵：身體快速閃爍；無敵一結束就固定顯示。突然死亡預告的停手也是無敵，但大家都一樣，不閃。
	_model.visible = not _character.is_invulnerable() or SuddenDeath.is_truce(get_tree()) or fmod(_clock, INVULN_BLINK_PERIOD) < INVULN_BLINK_PERIOD * 0.5

	var lifted := clampf(height / SHADOW_FADE_HEIGHT, 0.0, 1.0)
	var shadow_size := _radius * lerpf(1.0, 0.6, lifted) * _grow
	DropShadow.place(_shadow, shadow_size * SHADOW_SCALE, shadow_size * SHADOW_REACH_RATIO)
	if _ragdoll.is_loose():
		_shadow.position += body_point() - global_position
	_shadow_material.set_shader_parameter(&"opacity", lerpf(1.0, 0.55, lifted))
	_foot_ring.set_radius(_radius * _foot_ring_ratio() * _grow)
	_update_shield()
	_flash = maxf(_flash - delta / _cfg.hit_flash_time, 0.0)
	_update_overlay()
	_step_corpse(delta)


## Hit Stop 期間每幀呼叫：姿勢定格，被打的那一個原地抖動。
func update_frozen() -> void:
	if _flash > 0.0:
		_model.position = Vector3(randf_range(-FROZEN_SHAKE, FROZEN_SHAKE), 0.0, randf_range(-FROZEN_SHAKE, FROZEN_SHAKE))


# ---------- 動作 ----------

## 現在播哪一段（測試用）。
func current_clip() -> StringName:
	return _player.current_animation


func clip_speed() -> float:
	return _player.get_playing_speed()


## 照角色的狀態挑動作。倒地由 play_death 開始播，這裡不碰。
func _pick_clip() -> void:
	match _character.state:
		SlimeCharacter.State.WINDUP:
			_play(&"leap_start", FAST_BLEND, _clip_length(&"leap_start") / maxf(_character.slash.windup_time(), 0.01))
		SlimeCharacter.State.AIRBORNE:
			# 快落地時換成往下砸，劍碰到地的那一格剛好是落地那一刻。
			var left := _character.slash.air_time_left()
			if _character.slash.is_heavy_cast():
				_pick_heavy_air_clip(left)
			elif left > SLAM_CONTACT:
				_play(&"leap_air", FAST_BLEND)
			elif not _is_playing(&"leap_slam"):
				_play(&"leap_slam", minf(FAST_BLEND, left), SLAM_CONTACT / maxf(left, 0.02))
		SlimeCharacter.State.RECOVERY:
			if _character.slash.is_heavy_cast():
				_pick_heavy_slam_clip()
			else:
				_play(&"leap_slam", FAST_BLEND)
		SlimeCharacter.State.KNOCKBACK:
			# 飛多久就仰多久，落地剛好站回來。
			_play(&"hit", FAST_BLEND, 0.0)
			_player.seek(_character.knockback.progress() * _clip_length(&"hit"), true)
		SlimeCharacter.State.STUNNED:
			_play(&"idle", BLEND)
		SlimeCharacter.State.FREE:
			_pick_free_clip()
		SlimeCharacter.State.SKILL:
			_pick_move_clip()
		SlimeCharacter.State.PLAYER_SKILL:
			_pick_skill_clip()


## 樣張「重摔」的滯空：上升照原本；到最高點舉劍定住（leap_slam 的第一格）；往下砸那段剛好在落地那一刻砸到地。
func _pick_heavy_air_clip(left: float) -> void:
	match _character.slash.air_phase():
		0:
			_play(&"leap_air", FAST_BLEND)
		1:
			if not _is_playing(&"leap_slam"):
				_restart(&"leap_slam", FAST_BLEND, 0.0)
		_:
			if not _is_playing(&"leap_slam"):
				_restart(&"leap_slam", FAST_BLEND, 0.0)
			_player.speed_scale = maxf(SLAM_CONTACT - _player.current_animation_position, 0.0) / maxf(left, 0.02)


## 樣張「重摔」的落地：劍砸在地上停一下，剩下的時間起身。
func _pick_heavy_slam_clip() -> void:
	var slash := _character.slash
	if not _is_playing(&"leap_slam"):
		_restart(&"leap_slam", FAST_BLEND, 0.0)
	if _player.current_animation_position < SLAM_CONTACT:
		_player.seek(SLAM_CONTACT, true)
	if slash.recovery_elapsed() < SlashStyle.SLAM_HOLD:
		_player.speed_scale = 0.0
		return
	# 留一點沒播完：動作要是比收招早一格播完，會從砸地的姿勢重播，閃一下。
	var left := maxf(slash.recovery_time() - slash.recovery_elapsed(), 0.0)
	_player.speed_scale = maxf(_clip_length(&"leap_slam") - _player.current_animation_position, 0.0) / (left + SLAM_TAIL)


## 樣張的身體前後倒：最高點後仰、往下砸前撲、砸地壓低；其他時候站直。
func _lean_target() -> float:
	var slash := _character.slash
	if not slash.is_heavy_cast():
		return 0.0
	match _character.state:
		SlimeCharacter.State.AIRBORNE:
			match slash.air_phase():
				1:
					return FoeLook.NEW_LOOKS[_new_look]["lean_hang"] if _new_look != &"" else SlashStyle.LEAN_HANG
				2:
					return SlashStyle.LEAN_FALL
		SlimeCharacter.State.RECOVERY:
			if slash.recovery_elapsed() < SlashStyle.SLAM_HOLD:
				return FoeLook.NEW_LOOKS[_new_look]["lean_slam"] if _new_look != &"" else SlashStyle.LEAN_SLAM
	return 0.0


## 右手的武器現在在哪（世界座標）：第一個是握把、第二個是尖端。刀光照這個畫。
func sword_line() -> Array[Vector3]:
	var bone := _grip_bone()
	assert(bone >= 0, "%s 的模型找不到握武器的骨頭，刀光畫不出來" % _character.display_name)
	var grip := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
	return [grip.origin, grip.origin + grip.basis.y.normalized() * _sword_reach * _grow]


func _grip_bone() -> int:
	var bone := _skeleton.find_bone(&"handslot.r")
	return bone if bone >= 0 else _skeleton.find_bone(&"handslot_r")


## 照網格量武器從握把到尖端多長（公尺，模型現在擺的大小，不含 _grow）；量不到是 0。
func weapon_length() -> float:
	var mesh := _skeleton.find_child("Sword", true, false) as MeshInstance3D
	if mesh == null or mesh.skin == null:
		return 0.0
	for i in mesh.skin.get_bind_count():
		if mesh.skin.get_bind_bone(i) == _grip_bone() or mesh.skin.get_bind_name(i) == _skeleton.get_bone_name(_grip_bone()):
			var top := 0.0
			for point in mesh.mesh.get_faces():
				top = maxf(top, (mesh.skin.get_bind_pose(i) * point).y)
			return top * _model.scale.y
	return 0.0


## 裝上玩家的招式（空字串就是拿掉）：動作與手上的東西先準備好。
func learn_skill(id: String) -> void:
	_show_weapon(true)
	if _skill_prop != null:
		_skill_prop.queue_free()
		_skill_prop = null
	if _player.has_animation_library(SkillLook.LIBRARY):
		_restart(&"idle", 0.0, 1.0)
		_player.remove_animation_library(SkillLook.LIBRARY)
	_skill_prop = SkillLook.borrow(id, _player, _skeleton, _character.body_color)


## 玩家招式的動作：照招式現在的時間擺，出手的那一格剛好對上出招那一刻。
func _pick_skill_clip() -> void:
	var skill := _character.skill
	var at := skill.since_release()
	match skill.id:
		"whirl":
			# 揮第一劍的姿勢，整個人轉一圈。
			_pose(&"attack_1", clampf(at + 0.16, 0.04, 0.2) if skill.phase != PlayerSkill.Phase.REST else 0.2 + skill.phase_time)
			_yaw.rotation.y = _facing_yaw() + skill.spin_angle()
		"spear":
			var windup: float = skill.data["windup"]
			if at < -SPEAR_LET_GO:
				_pose(&"skill/spear_ready", (at + windup) / (windup - SPEAR_LET_GO) * _clip_length(&"skill/spear_ready"))
			else:
				_pose(&"skill/spear_throw", at + SPEAR_LET_GO)
		"shield":
			if at < -BASH_CONTACT:
				# 播放速度是 0 的話過場也會停住，盾舉不起來：剛舉的那一下照常播。
				_play(&"skill/wall_hold", FAST_BLEND, 1.0 if skill.phase_time < FAST_BLEND * 2.0 else _ground_speed() / WALL_WALK_SPEED)
			else:
				_pose(&"skill/wall_bash", at + BASH_CONTACT)


## 停在 clip 的第 at 秒（從別的動作接過來照樣有過場）。
func _pose(clip: StringName, at: float) -> void:
	_play(clip, FAST_BLEND)
	_player.seek(clampf(at, 0.0, _clip_length(clip) - POSE_TAIL), true)


## 矛從手上飛出去之前、舉盾與撞出去的時候，手上才有東西；拿矛時大劍先收起來。
func _show_skill_prop() -> void:
	if _skill_prop == null:
		return
	var skill := _character.skill
	var casting := skill != null and skill.is_casting()
	_skill_prop.visible = casting and (skill.id == "shield" or skill.phase == PlayerSkill.Phase.WINDUP)
	_show_weapon(not casting or skill.id != "spear")


func _show_weapon(shown: bool) -> void:
	if shown:
		for mesh in _put_away:
			mesh.visible = true
		_put_away.clear()
	elif _put_away.is_empty():
		for mesh in _meshes:
			var hook := mesh.get_parent() as BoneAttachment3D
			if mesh.visible and (mesh.name == &"Sword" or (hook != null and hook.bone_name in ["handslot.r", "handslot_r"])):
				mesh.visible = false
				_put_away.append(mesh)


func _pick_move_clip() -> void:
	var move := _character.signature
	if _has_move_clips:
		_pick_own_move_clip(move)
	else:
		_pick_stand_in_clip(move)


## 菁英自己的動作（MOVE_CLIPS）。
func _pick_own_move_clip(move: SignatureMove) -> void:
	var clips := MOVE_CLIPS[move.id]
	var triple := move as TripleMove
	var jumping := triple != null and triple.jump < int(move.data["jumps"])
	var strike: StringName = clips.get("strike", &"")
	var hit: float = clips.get("hit", 0.0)
	match move.phase:
		SignatureMove.Phase.WARN:
			if jumping:
				_play_once(&"leap_start", move, move.phase_length)
			elif strike != &"" and move.time_left() <= hit:
				_play_once(strike, move)
			elif move.id == "wall":
				# 先舉盾，再舉著盾走。
				if move.phase_time < _clip_length(&"wall_up"):
					_play_once(&"wall_up", move)
				else:
					_play(&"wall_hold", FAST_BLEND, _ground_speed() / (WALL_WALK_SPEED * _grow))
			elif clips.has("warn"):
				_play_once(clips["warn"], move, move.phase_length - hit)
		SignatureMove.Phase.ACTIVE:
			if jumping:
				if move.time_left() > SLAM_CONTACT:
					_play(&"leap_air", FAST_BLEND)
				else:
					_play_once(&"leap_slam", move)
			elif strike != &"":
				_play_once(strike, move)
			else:
				_play(clips["active"], FAST_BLEND)
		SignatureMove.Phase.REST:
			if not clips.has("rest"):
				return
			# 沒撞到牆只是煞車，不演頭暈。
			if move.id == "bull" and not move.dizzy:
				_play(&"idle", BLEND)
			else:
				_play_once(clips["rest"], move, move.phase_length)


## 同一次出招（同一跳）只從頭播一次。給 seconds 就剛好在這幾秒內播完。
func _play_once(clip: StringName, move: SignatureMove, seconds := 0.0) -> void:
	var jump := (move as TripleMove).jump if move is TripleMove else 0
	var mark := move.casts * 8 + jump
	if _once_clip == clip and _once_mark == mark:
		return
	_once_clip = clip
	_once_mark = mark
	_restart(clip, FAST_BLEND, _clip_length(clip) / seconds if seconds > 0.0 else 1.0)


## 獵人丟出長矛到撿回來之前手上是空的，漁夫撒出去的網也不在腰上。
func _show_thrown_weapon() -> void:
	var move := _character.signature
	if _new_look == &"net":
		_show_net(move)
		return
	if not _is_elite_model or not _character.is_alive() or not _character.elite_id in ["spear", "net"]:
		return
	var away := move.phase == SignatureMove.Phase.ACTIVE or (move.id == "net" and move.phase == SignatureMove.Phase.REST)
	away = away or (move.id == "spear" and _character.limits.has(StatusLimits.Kind.UNARMED))
	for mesh in _meshes:
		if mesh.name == (&"Sword" if move.id == "spear" else &"NetHip"):
			mesh.visible = not away


## 網手的新造型：丟出去到收完網之前手上沒有網，飛的那一段換成同一張網跟著判定的前緣往前飛。
func _show_net(move: SignatureMove) -> void:
	var held := _skeleton.get_node_or_null(^"Net") as MeshInstance3D
	assert(held != null, "網手的新造型少了網（Net）")
	var alive := _character.is_alive()
	var flying := alive and move != null and move.phase == SignatureMove.Phase.ACTIVE and move.area != null
	if alive:
		held.visible = not flying and (move == null or move.phase != SignatureMove.Phase.REST)
	if _flying_net == null:
		if not flying:
			return
		_flying_net = MeshInstance3D.new()
		_flying_net.name = "FlyingNet"
		_flying_net.mesh = held.mesh
		_flying_net.layers = held.layers
		_flying_net.material_override = _material
		_flying_net.top_level = true
		add_child(_flying_net)
	_flying_net.visible = flying
	if not flying:
		return
	var toward := move.area.direction.normalized()
	var size := _model.global_transform.basis.y.length()
	var front: float = move.get(&"front")
	var at := move.area.origin + toward * (front - NET_DEPTH * size)
	at.y = global_position.y + NET_FLY_HEIGHT
	# 網口（+Y）朝前，一邊飛一邊轉。
	var basis_now := Basis(toward, _clock * NET_FLY_SPIN) * Basis(Vector3.UP.cross(toward), toward, Vector3.UP).orthonormalized()
	var rest := _skeleton.get_bone_global_rest(_grip_bone())
	_flying_net.global_transform = Transform3D(basis_now.scaled(Vector3.ONE * size), at) * rest.affine_inverse()


## 沒有菁英造型時，用一般大劍客的動作頂著：警示舉劍、衝撞用跑的、轉圈連著揮、跳起來照跳斬。
func _pick_stand_in_clip(move: SignatureMove) -> void:
	match move.phase:
		SignatureMove.Phase.WARN:
			_play(&"idle" if move.id == "wall" else &"leap_start", FAST_BLEND, _clip_length(&"leap_start") / maxf(move.phase_length, 0.01))
		SignatureMove.Phase.ACTIVE:
			if move.is_airborne():
				_play(&"leap_air" if move.time_left() > SLAM_CONTACT else &"leap_slam", FAST_BLEND)
			elif move.id == "bull":
				_play(&"run", FAST_BLEND, 2.0)
			elif move.id == "spin":
				_play(&"attack_2", FAST_BLEND, 0.0)
				_yaw.rotation.y = -move.phase_time * 16.0
			elif not _is_playing(&"leap_slam"):
				_play(&"leap_slam", FAST_BLEND)
		SignatureMove.Phase.REST:
			if not _is_playing(&"leap_slam"):
				_play(&"idle", BLEND)


func _pick_free_clip() -> void:
	if stage_scale > 0.0:
		_play(&"victory" if stage_face == &"happy" else &"idle", BLEND)
		return
	# 挨一下的那一仰讓它播完，邊跑的話腿照樣跑（_step_legs）。
	if _is_playing(&"hit"):
		return
	# 樣張「蓄力」：蓄越多蹲越低（起跳準備那段，照蓄了幾成停在那一格）；邊走的話腿照樣跑。
	var charge := _character.slash.charge_ratio()
	if charge > 0.0:
		_play(&"leap_start", BLEND, 0.0)
		_player.seek(_clip_length(&"leap_start") * (0.25 + 0.7 * charge), true)
		return
	# 菁英的模型比較大，一步也比較長；新造型腿短，一步比較短。
	var stride := RUN_CLIP_SPEED * _baked_scale
	if _has_move_clips and _character.elite_id == "spear" and _character.limits.has(StatusLimits.Kind.UNARMED):
		# 長矛還沒撿回來：空手跑、空手站。
		if _ground_speed() > RUN_MIN_SPEED:
			_play(&"spear_empty", BLEND, _ground_speed() / stride)
		else:
			_play(&"spear_empty_idle", BLEND)
		return
	if _ground_speed() > RUN_MIN_SPEED:
		if not _is_playing(&"run"):
			_play(&"run", BLEND)
			_player.seek(_run_phase)
		_player.speed_scale = _ground_speed() / stride
	elif not _is_playing(&"leap_slam"):
		_play(&"idle", BLEND)


## 挨了一下但沒被推開：上半身往 direction 推一下再彈回來，疊在正在做的動作上。
## 布娃娃關掉就是原本的樣子：站著（或跑著）往後一仰，正在跳斬的不打斷動作。
func flinch(direction: Vector3) -> void:
	if _ragdoll.config.enabled:
		_ragdoll.nudge(direction, false)
		return
	if _character.state == SlimeCharacter.State.FREE:
		_restart(&"hit", FAST_BLEND, 1.0)


func _play(clip: StringName, blend: float, speed := 1.0) -> void:
	_player.speed_scale = speed
	if not _is_playing(clip):
		_player.play(clip, blend)


func _restart(clip: StringName, blend: float, speed: float) -> void:
	_player.speed_scale = speed
	_player.play(clip, blend)
	_player.seek(0.0)


## 這段正在播（一次性的動作播完就不算）。
func _is_playing(clip: StringName) -> bool:
	return _player.current_animation == clip


func _clip_length(clip: StringName) -> float:
	return _player.get_animation(clip).length


func _ground_speed() -> float:
	return Vector2(_character.velocity.x, _character.velocity.z).length()


## 上半身在揮劍或挨打、人還在跑：把腿換成 run 的腿，不然會像在冰上滑。往面向的反方向走就倒著播。
func _step_legs(delta: float) -> void:
	if _is_playing(&"run") or _is_playing(&"spear_empty"):
		_run_phase = _player.current_animation_position
		_legs = 0.0
		return
	var speed := _ground_speed()
	var mixing := _character.state == SlimeCharacter.State.FREE and speed > RUN_MIN_SPEED and stage_scale <= 0.0
	_legs = move_toward(_legs, 1.0 if mixing else 0.0, delta * LEGS_FADE_SPEED)
	if _legs <= 0.0:
		return
	var backward := _character.velocity.dot(_character.facing) < 0.0
	_run_phase = fposmod(_run_phase + delta * speed / (RUN_CLIP_SPEED * (_baked_scale if _new_look != &"" else 1.0)) * (-1.0 if backward else 1.0), _run_clip.length)
	for i in _leg_bones.size():
		var bone := _leg_bones[i]
		var target := _run_clip.rotation_track_interpolate(_leg_tracks[i], _run_phase)
		_skeleton.set_bone_pose_rotation(bone, _skeleton.get_bone_pose_rotation(bone).slerp(target, _legs))


# ---------- 被打、倒地、復活 ----------

## 開始擊飛（Knockback.start 呼叫）：往 direction 飛、會彈到 height 公尺高。
func launched(direction: Vector3, height: float) -> void:
	_ragdoll.launch(direction, height)


## 這一下就是決勝：輸的人一定用完整布娃娃，沒有受力方向時往 away（從攻擊者指向他）飛。DecisiveFinale 在倒地之前呼叫。
func mark_finale(away: Vector3) -> void:
	_is_finale = _ragdoll.config.enabled and _ragdoll.config.finale_enabled
	_finale_away = away


## 身體現在在哪（世界座標，貼地）：平常就是角色的位置，倒地飛出去之後是身體真正的地方。
func body_point() -> Vector3:
	if not _ragdoll.is_loose():
		return global_position
	var at := _ragdoll.pelvis()
	return Vector3(at.x, global_position.y, at.z)


## 正飛在外面的盔甲有幾件（測試用）。
func loose_armor() -> Array[LooseArmor]:
	return _loose_armor


## 布娃娃（測試與截圖用）。
func ragdoll() -> Ragdoll:
	return _ragdoll


## 被打：閃白。
func flash() -> void:
	_flash = 1.0
	_flash_alpha = 0.0
	_update_overlay()


## 樣張：這次被打的閃白蓋濃一點（要在 flash() 之後呼叫）。
func flash_harder(alpha: float) -> void:
	_flash_alpha = alpha
	_update_overlay()


## 現在閃白到什麼程度（0～1，測試用）。Hit Stop 期間停在 1，停頓結束後 hit_flash_time 內淡掉。
func flash_amount() -> float:
	return _flash


## 被打中：身體往被打的方向歪一下再站直。停頓期間不動，停頓結束才歪。
func hit_wobble(direction: Vector3, lethal: bool) -> void:
	var flat := Vector2(direction.x, direction.z)
	if flat.length() < 0.01:
		return
	_wobble_velocity += flat.normalized() * _cfg.hit_wobble_speed * (_cfg.hit_wobble_lethal_scale if lethal else 1.0)


## 現在往哪邊歪多少（測試用）：x、z 是世界方向，長度是弧度。
func wobble_tilt() -> Vector2:
	return _wobble


func _step_tilt(delta: float) -> void:
	var steps := maxi(ceili(delta / SPRING_STEP), 1)
	var step := delta / steps
	for i in steps:
		_wobble_velocity += -_wobble * _cfg.hit_wobble_stiffness * step
		_wobble_velocity *= exp(-_cfg.hit_wobble_damping * step)
		_wobble += _wobble_velocity * step
	_wobble = _wobble.limit_length(_cfg.hit_wobble_max)
	if _wobble.length() < 0.001 and _wobble_velocity.length() < 0.01:
		_wobble = Vector2.ZERO
		_wobble_velocity = Vector2.ZERO
	_height_pivot.basis = _tilt_basis(_wobble).scaled(_height_pivot.scale)
	# 被打飛：飛到一半倒最多，落地剛好站直。被拉過去的那一小段離地很低，照高度比例幾乎不倒。
	var fling_target := Vector2.ZERO
	if _character.state == SlimeCharacter.State.KNOCKBACK and not _ragdoll.is_active():
		var push := Vector2(_character.velocity.x, _character.velocity.z)
		if push.length() > 0.1:
			var lifted := clampf(_character.visual_height / _cfg.knockback_height, 0.0, 1.0)
			fling_target = push.normalized() * FLING_ANGLE * lifted
	_fling = _fling.lerp(fling_target, 1.0 - exp(-20.0 * delta))
	_lean = lerpf(_lean, _lean_target(), 1.0 - exp(-28.0 * delta))
	if absf(_lean) < 0.001:
		_lean = 0.0
	_core.basis = _tilt_basis(_fling + Vector2(_character.facing.x, _character.facing.z) * _lean)


## 往 tilt（x、z 是世界方向，長度是弧度）倒的轉動：繞「上方 × 傾倒方向」這條軸轉，頭頂就往那邊倒。
static func _tilt_basis(tilt: Vector2) -> Basis:
	if tilt.length() < 0.0005:
		return Basis.IDENTITY
	var toward := Vector3(tilt.x, 0.0, tilt.y).normalized()
	return Basis(Vector3.UP.cross(toward).normalized(), tilt.length())


## 殘血變紅的程度（0～1）：血量高於門檻是 0；低於門檻從 hurt_tint_min 往 hurt_tint_max 加深，並且慢慢呼吸。
func hurt_tint() -> float:
	var ratio := _character.health.ratio()
	var from := _cfg.hurt_tint_from_ratio
	if not _character.is_alive() or ratio >= from or from <= 0.0:
		return 0.0
	var depth := lerpf(_cfg.hurt_tint_min, _cfg.hurt_tint_max, 1.0 - ratio / from)
	var pulse := 0.75 + 0.25 * sin(_clock * TAU * _cfg.hurt_tint_pulse_speed)
	return clampf(depth * pulse, 0.0, 1.0)


## 閃白與殘血變紅是蓋在原本顏色上面的一層，沒有的時候整層拿掉，不多畫。
func _update_overlay() -> void:
	var hurt := hurt_tint()
	var shown := _flash > 0.0 or hurt > 0.0
	for mesh in _meshes:
		mesh.material_overlay = _overlay if shown else null
	if not shown:
		return
	var red := Color(FlatPalette.FX_RED, hurt * HURT_ALPHA)
	var flash_alpha := OWN_FLASH_ALPHA if _character.is_local_player else FLASH_ALPHA
	if _flash_alpha > 0.0:
		flash_alpha = _flash_alpha * (flash_alpha / FLASH_ALPHA)
	_overlay.albedo_color = red.lerp(Color(FlatPalette.CREAM, flash_alpha), _flash)


## 倒地：播完、躺一下、淡掉才退場。腳下的圈馬上收掉（人已經不能打了）。
## direction 是最後一擊的方向，distance 是這一下原本會打飛幾公尺；布娃娃照這兩個飛出去。
func play_death(direction: Vector3, distance: float) -> void:
	_show_skill_prop()
	_foot_ring.visible = false
	_corpse = 0.0
	_fade_from = -1.0
	if _is_finale:
		distance = maxf(distance, _ragdoll.config.finale_distance)
		if direction.length() < 0.05:
			direction = _finale_away
	# 樣張「裂地」：倒下的人飛出去更猛（只是樣子）。
	if SlashStyle.cracking():
		distance *= SlashStyle.DEATH_PUSH_SCALE
	_throw_armor(direction, distance)
	_ragdoll.die(direction, distance, _is_finale)
	# 布娃娃蓋在上面；沒接手（關掉、名額滿了）就看得到這段。
	_restart(&"death", FAST_BLEND, 1.0)


## 倒在地上、還沒退場。
func is_corpse_shown() -> bool:
	return _corpse >= 0.0 and _height_pivot.visible


func _step_corpse(delta: float) -> void:
	if _corpse < 0.0 or not _height_pivot.visible:
		return
	_corpse += delta
	_corpse_at = _model.global_transform
	if _fade_from < 0.0 and _corpse >= _corpse_time():
		_fade_from = _corpse
	var fading := (_corpse - _fade_from) / CORPSE_FADE if _fade_from >= 0.0 else 0.0
	if fading <= 0.0:
		return
	_use_ghost_material(1.0 - fading)
	_shadow_material.set_shader_parameter(&"opacity", 1.0 - fading)
	if fading >= 1.0:
		_leave()


## 倒地幾秒之後開始淡掉。會復活的人等不到這個：復活時屍體留在原地才淡（_leave_corpse）；不會復活的躺差不多久。
func _corpse_time() -> float:
	return _cfg.respawn_delay if _ragdoll.config.enabled else _clip_length(&"death") + CORPSE_HOLD


## 要在出生點站起來了：還躺在地上的那具留在原地淡掉。還在飛（才剛倒就復活）的不留。
func _leave_corpse() -> void:
	var lying := _ragdoll.rested_for() >= 0.0 if _ragdoll.is_loose() else _corpse >= _clip_length(&"death")
	if not _ragdoll.config.enabled or not is_corpse_shown() or _fade_from >= 0.0 or not lying or not _character.is_alive():
		return
	LeftCorpse.leave(self, _model, _corpse_at, _loose_armor, _shadow, _ragdoll.config.corpse_fade_time)
	_loose_armor.clear()


## 頭盔、肩甲（護甲）從身上脫離，沿受力方向噴出去。沒穿的不會有；布娃娃沒要到名額也照噴。
func _throw_armor(direction: Vector3, distance: float) -> void:
	var config := _ragdoll.config
	if not config.enabled or not config.armor_enabled:
		return
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	var speed := _ragdoll.launch_speed(distance) * config.armor_speed_scale
	for mesh in _meshes:
		var bone := _armor_bone(mesh) if mesh.visible else &""
		if bone == &"":
			continue
		var at := mesh.global_transform
		if mesh.skin != null:
			# 蒙皮的網格存的是靜止姿勢的座標，用它那根骨頭現在的位置換過去。
			var index := _skeleton.find_bone(bone)
			at = _skeleton.global_transform * _skeleton.get_bone_global_pose(index) * _skeleton.get_bone_global_rest(index).affine_inverse()
		# 每件往不同的邊散開：左右肩甲各往自己那邊，頭盔隨便。
		var aside := Vector3.UP.cross(forward) if forward != Vector3.ZERO else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		var velocity := forward * speed * randf_range(0.8, 1.25) + aside * randf_range(-2.0, 2.0)
		velocity.y = config.armor_lift * randf_range(0.8, 1.2)
		var spin := (Vector3.UP.cross(forward) + Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))) * config.armor_spin
		var piece := LooseArmor.throw(mesh, self, at, velocity, spin, config, _is_finale)
		if piece != null:
			_loose_armor.append(piece)


## 這個網格是不是打得飛的盔甲：是就回傳它跟著哪根骨頭，身體與大劍回傳空的。
## 菁英與新造型的部件在模型檔裡寫了跟著哪根骨頭（extras 的 bone）。
func _armor_bone(mesh: MeshInstance3D) -> StringName:
	if mesh.name in KEPT_PARTS:
		return &""
	if _is_elite_model or (_new_look != &"" and not mesh in _gear_meshes):
		return StringName((mesh.get_meta(&"extras", {}) as Dictionary).get("bone", ""))
	if mesh.name == &"Helmet":
		return &"head"
	var hook := mesh.get_parent() as BoneAttachment3D
	if hook != null:
		return &"" if hook.bone_name == "handslot.r" else StringName(hook.bone_name)
	# 護甲：只有一邊的跟著那邊的肩甲，整圈的跟著胸口。
	var box := mesh.mesh.get_aabb()
	if box.position.x > 0.0:
		return &"pauldron.l"
	return &"pauldron.r" if box.end.x < 0.0 else &"chest"


func _take_back_armor() -> void:
	for piece in _loose_armor:
		piece.put_back()
	_loose_armor.clear()


func _leave() -> void:
	_ragdoll.reset()
	_take_back_armor()
	_height_pivot.visible = false
	_shadow.visible = false


func play_respawn() -> void:
	_leave_corpse()
	_ragdoll.reset()
	_take_back_armor()
	_show_thrown_weapon()
	_is_finale = false
	_corpse = -1.0
	_height_pivot.transform = Transform3D.IDENTITY
	_height_pivot.visible = true
	_shadow.visible = true
	_foot_ring.visible = (_character.is_local_player and SHOW_OWN_FOOT_RING) or not _character.elite_id.is_empty()
	_flash = 0.0
	_appear = 0.0
	_legs = 0.0
	_wobble = Vector2.ZERO
	_wobble_velocity = Vector2.ZERO
	_fling = Vector2.ZERO
	_use_solid_material()
	_yaw.rotation.y = _facing_yaw()
	_restart(&"idle", 0.0, 1.0)
	_update_overlay()


# ---------- 半透明（屍體淡出） ----------

func _use_solid_material() -> void:
	for mesh in _meshes:
		mesh.material_override = _gear_material if mesh in _gear_meshes else (_smooth_material if FoeLook.is_smooth(mesh) else _material)


func _use_ghost_material(opacity: float) -> void:
	_ghost_material.set_shader_parameter(&"opacity", clampf(opacity, 0.0, 1.0))
	if _gear_ghost_material != null:
		_gear_ghost_material.set_shader_parameter(&"opacity", clampf(opacity, 0.0, 1.0))
	for mesh in _meshes:
		mesh.material_override = _gear_ghost_material if mesh in _gear_meshes else _ghost_material


# ---------- 給別人掛東西用的位置 ----------

## 「變大」的目前倍數（1 = 正常大小）。
func grow_scale() -> float:
	return _grow


## 身體中央的節點（拖尾從這裡拉出來）。
func core() -> Node3D:
	return _core


## 模型現在的位置與轉向。
func model_transform() -> Transform3D:
	return _yaw.global_transform


## 用的是哪一個新造型（FoeLook.NEW_LOOKS 的名字；空的 = 舊模型）。
func new_look() -> StringName:
	return _new_look


## 殘影照這個擺（殘影的網格由 scripts/debug/gladiator_bake.gd 烘）。新造型的剪影是原始大小，要連模型自己的縮放一起算。
func ghost_transform() -> Transform3D:
	return _model.global_transform if _new_look != &"" else _yaw.global_transform


## 身體正中央（世界座標）。
func middle_point() -> Vector3:
	return global_position + Vector3.UP * (_character.visual_height + _height * CORE_RATIO * _grow)


## 腳下的圈（自動試玩用）。
func foot_ring() -> GroundRing:
	return _foot_ring


# ---------- 建節點 ----------

func _facing_yaw() -> float:
	return atan2(_character.facing.x, _character.facing.z)


func _build_model() -> void:
	_height_pivot = _add_pivot(self, "HeightPivot", 0.0)
	_core = _add_pivot(_height_pivot, "Core", _height * CORE_RATIO)
	_yaw = _add_pivot(_core, "Yaw", -_height * CORE_RATIO)
	var made := _make_elite_model()
	if made == null:
		made = _make_foe_model()
	_is_elite_model = made != null
	if made == null:
		made = _make_hero_model(FoeLook.hero_id()) if _character.is_local_player else _make_plain_model()
	_use_model(made)


## 主角的模型；沒有檔案就用一般大劍客。
func _make_hero_model(id: String) -> Node3D:
	var hero := FoeLook.model(id)
	_new_look = &"hero_v2" if hero != null and id == FoeLook.HERO_V2 else &""
	if hero != null:
		_sword_reach = FoeLook.HERO_REACH
	return (hero if hero != null else MODEL).instantiate() as Node3D


## 一般大劍客；「打進羅馬」的新兵、網手有新造型就用新的（他們不設 foe_kind，體型跟一般大劍客一樣）。
func _make_plain_model() -> Node3D:
	var id := _character.kind.id if _character.kind != null else &""
	if not id in [&"recruit", &"net"] or not FoeLook.has_new(id):
		return MODEL.instantiate() as Node3D
	_new_look = id
	return FoeLook.current_model(id).instantiate() as Node3D


## 商店的裝備是照舊身體做的，新造型穿不上：換回舊模型。剛進場、還沒開打時才會呼叫。
func _go_back_to_old_model() -> void:
	_ragdoll.free()
	_model.free()
	_meshes.clear()
	_leg_bones.clear()
	_leg_tracks.clear()
	_baked_scale = 1.0
	_new_look = &""
	_use_model(_make_hero_model(FoeLook.HERO) if _character.is_local_player else MODEL.instantiate() as Node3D)


func _use_model(made: Node3D) -> void:
	_model = made
	_model.name = "Model"
	_yaw.add_child(_model)
	_player = _model.get_node(ANIMATION_PLAYER_PATH) as AnimationPlayer
	_skeleton = _model.get_node(SKELETON_PATH) as Skeleton3D
	assert(_player != null and _skeleton != null, "大劍客模型少了 AnimationPlayer 或 Skeleton3D")
	# 自己推進：Hit Stop 時停在那一格。
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in LOOPING:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if _foe_kind != &"":
		_set_up_foe_model()
	elif _is_elite_model:
		_set_up_elite_model()
	elif _new_look != &"":
		_set_up_new_look()
		# 網手是小兵，不是菁英，但丟網、收網的動作一樣在自己的模型裡。
		_has_move_clips = _new_look == &"net"
	_run_clip = _player.get_animation(&"run")
	for bone in LEG_BONES:
		var index := _skeleton.find_bone(bone)
		var track := _run_clip.find_track(NodePath("%s:%s" % [SKELETON_PATH, bone]), Animation.TYPE_ROTATION_3D)
		assert(index >= 0, "大劍客模型少了骨頭 %s" % bone)
		# 沒動過的骨頭匯入時不會有軌，跳過就好。
		if track >= 0:
			_leg_bones.append(index)
			_leg_tracks.append(track)

	_material = team_material(_character.body_color)
	if _new_look == &"hero_v2":
		FoeLook.paint_new_body(_material)
	elif _new_look != &"":
		_material = FoeLook.current_material(_new_look, _character.body_color)
	elif _is_elite_model:
		_material = elite_material(_character.body_color)
	_smooth_material = FoeLook.smooth(_material)
	_ghost_material = _material.duplicate() as ShaderMaterial
	_ghost_material.shader = GHOST_SHADER
	_ghost_material.next_pass = null
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for node in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = _smooth_material if FoeLook.is_smooth(mesh) else _material
		mesh.layers = FighterLight.LAYER
		_meshes.append(mesh)
	_tuck_under_helmet()
	_ragdoll = Ragdoll.new()
	_ragdoll.name = "Ragdoll"
	add_child(_ragdoll)
	_ragdoll.setup(_skeleton, _character, FoeLook.thickness(_new_look), FoeLook.head_thickness(_new_look))
	_play(&"idle", 0.0)
	_player.advance(randf() * _clip_length(&"idle"))


## 畫在頭盔上的東西（盾兵盔縫裡的眼睛）掛到頭盔底下：盔飛掉就跟著看不到，盔回來就一起回來。
func _tuck_under_helmet() -> void:
	var eyes := _skeleton.get_node_or_null(^"Eyes") as MeshInstance3D
	var helmet := _skeleton.get_node_or_null(^"Helmet") as MeshInstance3D
	if eyes == null or helmet == null:
		return
	eyes.reparent(helmet, false)
	eyes.skeleton = eyes.get_path_to(_skeleton)


## 菁英自己的模型。檔案還沒有、或少了一般動作與骨頭，就回傳 null，用放大的一般大劍客頂著，印一行。
func _make_elite_model() -> Node3D:
	var id := _character.elite_id
	if id.is_empty():
		return null
	var scene := FoeLook.current_model(id)
	if scene == null:
		scene = EliteData.model(id)
	var problem := "還沒有造型檔" if scene == null else ""
	for path: String in ELITE_TEXTURES.values() + [ELITE_SHADER]:
		if problem.is_empty() and not ResourceLoader.exists(path):
			problem = "少了 %s" % path
	if problem.is_empty():
		var made := scene.instantiate() as Node3D
		problem = _model_problem(made)
		if problem.is_empty():
			_new_look = StringName(id) if FoeLook.has_new(id) else &""
			return made
		if made != null:
			made.free()
	if not _reported.has(id):
		_reported[id] = true
		print("[GladiatorVisual] 菁英 %s %s，先用一般大劍客" % [id, problem])
	return null


## 五種對手自己的模型（FoeLook）；不是那幾種、或沒有檔案，就回傳 null 用一般大劍客。
func _make_foe_model() -> Node3D:
	var kind := _character.foe_kind
	if not FoeLook.is_kind(kind):
		return null
	var scene := FoeLook.current_model(kind)
	if scene == null:
		return null
	var made := scene.instantiate() as Node3D
	var problem := _model_problem(made)
	assert(problem.is_empty(), "對手 %s：%s" % [kind, problem])
	_foe_kind = kind
	_new_look = kind if FoeLook.has_new(kind) else &""
	return made


## 對手的模型照 FoeLook 定案的大小擺；HeightPivot 會照規則的體型放大，這裡先除掉。
func _set_up_foe_model() -> void:
	if _new_look != &"":
		_set_up_new_look()
		return
	var look := FoeLook.KINDS[_foe_kind]
	_model.scale = Vector3.ONE * float(look["size"]) / _character.stats.body_scale
	_baked_scale = _hips_ratio() * float(look["size"])
	_sword_reach = float(look["reach"]) / _character.stats.body_scale


## 新造型照 FoeLook.NEW_LOOKS 的大小擺，步幅、刀光跟著算。主角本來就是定案的大小，只算步幅。
func _set_up_new_look() -> void:
	if _new_look == &"hero_v2":
		_baked_scale = _hips_ratio()
		return
	var look := FoeLook.NEW_LOOKS[_new_look]
	var size: float = look["size"]
	_model.scale = Vector3.ONE * size / _character.stats.body_scale
	_baked_scale = _hips_ratio() * size
	_sword_reach = float(look["reach"]) / _character.stats.body_scale


## 這個模型的髖關節是一般大劍客的幾倍高（腿長一步就長）。
func _hips_ratio() -> float:
	var plain := MODEL.instantiate()
	var theirs := plain.get_node(SKELETON_PATH) as Skeleton3D
	var ratio := _skeleton.get_bone_global_rest(_skeleton.find_bone(&"hips")).origin.y / theirs.get_bone_global_rest(theirs.find_bone(&"hips")).origin.y
	plain.free()
	return ratio


static func _model_problem(made: Node3D) -> String:
	if made == null:
		return "造型檔不是 3D 模型"
	var player := made.get_node_or_null(ANIMATION_PLAYER_PATH) as AnimationPlayer
	var skeleton := made.get_node_or_null(SKELETON_PATH) as Skeleton3D
	if player == null or skeleton == null:
		return "造型檔少了 AnimationPlayer 或 Skeleton3D"
	for clip: StringName in LOOPING + SWING_CLIPS + ([&"leap_start", &"leap_slam", &"hit", &"death"] as Array[StringName]):
		if not player.has_animation(clip):
			return "造型檔少了動作 %s" % clip
	for bone: StringName in LEG_BONES + Ragdoll.BONES + Ragdoll.POINT_BONES:
		if skeleton.find_bone(bone) < 0:
			return "造型檔少了骨頭 %s" % bone
	return ""


## 造型檔已經照體型放大過，先縮回一般大小，讓 HeightPivot 照規則的體型放大：看起來多大就跟判定一樣大。
func _set_up_elite_model() -> void:
	if _new_look != &"":
		_set_up_new_look()
	else:
		_baked_scale = _hips_ratio()
		_model.scale = Vector3.ONE / _baked_scale
		var length := weapon_length()
		if length > 0.0:
			_sword_reach = length
	for clip in ELITE_LOOPING:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var id := _character.elite_id
	var wanted: Array[StringName] = []
	for part: String in ["warn", "strike", "active", "rest"]:
		if MOVE_CLIPS[id].has(part):
			wanted.append(MOVE_CLIPS[id][part])
	if id == "wall":
		wanted.append(&"wall_up")
	elif id == "spear":
		wanted.append(&"spear_empty")
		wanted.append(&"spear_empty_idle")
	var missing := wanted.filter(func(clip: StringName) -> bool: return not _player.has_animation(clip))
	_has_move_clips = missing.is_empty()
	if not _has_move_clips and not _reported.has(id):
		_reported[id] = true
		print("[GladiatorVisual] 菁英 %s 少了動作 %s，出招先用一般的動作" % [id, missing])


## 用的是不是菁英自己的模型（測試用）。
func is_elite_model() -> bool:
	return _is_elite_model


## 穿上聯賽的裝備（GearLook 換部件）。裝備有自己的貼圖，閃白、變透明跟身體一起變。
func wear(gear_ids: Array[String]) -> void:
	if _new_look != &"":
		_go_back_to_old_model()
	if gear_ids.any(func(id: String) -> bool: return LeagueData.gear(id)["slot"] == LeagueData.SLOT_SWORD):
		_sword_reach = SWORD_REACH
	_gear_material = _material.duplicate()
	_gear_ghost_material = _ghost_material.duplicate()
	if ResourceLoader.exists(GearLook.BASE_TEXTURE) and ResourceLoader.exists(GearLook.MASK_TEXTURE):
		for material: ShaderMaterial in [_gear_material, _gear_ghost_material]:
			material.set_shader_parameter(&"base_tex", load(GearLook.BASE_TEXTURE))
			material.set_shader_parameter(&"mask_tex", load(GearLook.MASK_TEXTURE))
	for mesh in GearLook.apply(_skeleton, gear_ids):
		mesh.material_override = _gear_material
		_gear_meshes.append(mesh)
		mesh.layers = FighterLight.LAYER
		_meshes.append(mesh)


## 換上某個隊伍色的材質（頭像、殘影的烘圖工具也用這個）。
static func team_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TEAM_SHADER
	material.set_shader_parameter(&"base_tex", BASE_TEXTURE)
	material.set_shader_parameter(&"mask_tex", MASK_TEXTURE)
	material.set_shader_parameter(&"team_color", color)
	if _outline == null:
		_outline = ShaderMaterial.new()
		_outline.shader = OUTLINE_SHADER
	material.next_pass = _outline
	return material


## 菁英那組貼圖的材質（菁英本人、玩家招式的矛與盾）。
static func elite_material(color: Color) -> ShaderMaterial:
	var material := team_material(color)
	material.shader = load(ELITE_SHADER)
	for key in ELITE_TEXTURES:
		material.set_shader_parameter(key, load(ELITE_TEXTURES[key]))
	return material


func _build_shadow() -> void:
	_shadow_material = DropShadow.new_material()
	_shadow = DropShadow.create(_radius * SHADOW_SCALE, _radius * SHADOW_REACH_RATIO)
	_shadow.name = "Shadow"
	_shadow.material_override = _shadow_material
	add_child(_shadow)


## 自己腳下的標記：FootRing 畫奶油白的圓盤與外環，底下再墊一圈深色（子節點 Outline），從外環的內外兩側各露出一條描邊。
func _build_foot_ring() -> void:
	_foot_ring = GroundRing.new()
	_foot_ring.name = "FootRing"
	_foot_ring.position.y = FOOT_RING_HEIGHT
	_foot_ring.set_radius(_radius * _foot_ring_ratio())
	add_child(_foot_ring)
	if not _character.elite_id.is_empty():
		_foot_ring.set_ring_width(0.12)
		_foot_ring.set_colors(EliteVfx.GOLD, Color(EliteVfx.GOLD, 0.12))
		_foot_ring.material.shader = preload("res://shaders/style2/glow_ring.gdshader")
		return
	if not _character.is_local_player:
		_foot_ring.visible = false
		return
	_foot_ring.visible = SHOW_OWN_FOOT_RING
	_foot_ring.set_ring_width(OWN_MARK_RING_WIDTH)
	_foot_ring.material.shader = preload("res://shaders/style2/glow_ring.gdshader")
	_foot_ring.set_colors(_character.body_color.lightened(0.15), Color(FlatPalette.CREAM, OWN_MARK_FILL_ALPHA))
	# 影子是預設的 0；描邊畫在影子上面，奶油白再畫在描邊上面。
	_foot_ring.material.render_priority = 2
	var outline := GroundRing.new()
	outline.name = "Outline"
	outline.set_radius(1.0 + OWN_MARK_OUTLINE)
	# 風格二：柔光圈不用深色描邊，節點留著給測試找。
	outline.visible = false
	outline.set_ring_width((OWN_MARK_RING_WIDTH + OWN_MARK_OUTLINE * 2.0) / (1.0 + OWN_MARK_OUTLINE))
	outline.set_colors(FlatPalette.INK, Color(FlatPalette.INK, 0.0))
	outline.material.render_priority = 1
	_foot_ring.add_child(outline)


func _foot_ring_ratio() -> float:
	return OWN_MARK_RATIO if _character.is_local_player else FOOT_RING_RATIO


func _build_shield() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/style2/bubble.gdshader")
	material.set_shader_parameter(&"albedo", FlatPalette.ARCANE)
	var sphere := SphereMesh.new()
	sphere.radius = _height * SHIELD_RADIUS_RATIO
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_shield = MeshInstance3D.new()
	_shield.name = "Shield"
	_shield.mesh = sphere
	_shield.material_override = material
	_shield.position.y = _height * CORE_RATIO
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	_height_pivot.add_child(_shield)


## 有護盾才顯示，最後一秒閃爍（大小跟著 HeightPivot 一起變）。
func _update_shield() -> void:
	var left := _character.items.shield_left
	_shield.visible = left > 0.0 and (left >= SHIELD_BLINK_TIME or fmod(_clock, 0.2) < 0.12)


func _add_pivot(parent: Node3D, pivot_name: String, height: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position.y = height
	parent.add_child(pivot)
	return pivot
