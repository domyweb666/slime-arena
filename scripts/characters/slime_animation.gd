class_name SlimeVisual
extends Node3D
## 史萊姆的外觀與程式動畫：身體、臉（一張畫好的表情貼圖）、地面影子，以及擠壓拉伸。
## 不用骨骼。身體的高矮用一條彈簧在追目標值，所以落地會自己晃幾下。
##
## 節點層級（由外到內）：
##   HeightPivot（跳起高度）→ Yaw（面向）→ Lean（前傾）→ Squash（擠壓拉伸，原點在腳底）
##   → Spin（翻滾，原點在身體中心）→ 身體、頭上的配件、FaceTurn（臉轉回朝鏡頭的那半邊）→ 臉
##
## 新的三個整體風格（水燈夜、木版畫、果凍玩具；資料在 LookSlime，_look 不是 null）身體是設計稿那顆饅頭：
##   節點一樣，但 Yaw 的基底多乘了 _tilt——整隻往後仰，身體的「上」落在畫面的「上」、正面朝鏡頭，
##   所以往左右翻滾是在畫面裡轉。臉、描邊、肚子裡的果凍都畫在身體的著色器裡（slime_dome*），沒有 FaceTurn 與臉的節點。

const SLIME_SHADER := preload("res://shaders/slime.gdshader")
const SLIME_GHOST_SHADER := preload("res://shaders/slime_ghost.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
## 平塗模式的外框：描邊色、螢幕上固定像素粗細（數值寫在 shader 的 uniform 預設值）。
const FLAT_OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
## 頭上的配件（小芽、王冠）：一張圖貼在永遠正對鏡頭的小板子上。
const ACCESSORY_SHADER := preload("res://shaders/slime_accessory.gdshader")
const SPROUT_TEXTURE := preload("res://assets/flat/characters/acc_sprout.png")
const CROWN_TEXTURE := preload("res://assets/flat/characters/acc_crown.png")

## 腳下的落影（DropShadow）：橢圓短的那一邊是身體半徑的幾倍、朝畫面右下多伸出去身體半徑的幾倍。
const SHADOW_SCALE := 1.15
const SHADOW_REACH_RATIO := 0.9
## 跳到這個高度時影子縮到最小。
const SHADOW_FADE_HEIGHT := 4.0
## 腳下的圈：貼在地上、畫在影子上面（render_priority 比影子高）、被身體擋住（身體不透明）。跳起來時留在地上跟著走。
## 跟著整個外觀一起藏；死掉藏起來、復活再出現。
## 2026-12-22 多米：對戰畫面再精簡、自己要一眼找得到——
## 只有自己有：奶油白的半透明圓盤、一圈粗的奶油白外環、外環內外各一條深色描邊（不用四個角色色，混戰時才認得出來）。
## 敵人的圈節點還在（FootRing），但一律不顯示，敵人靠頭上的紅色血條認。
const FOOT_RING_HEIGHT := 0.035
## 半徑是身體半徑的幾倍（「變大」時跟著變大）。影子是 SHADOW_SCALE 倍，圈比影子大一點，邊才露得出來。
const FOOT_RING_RATIO := 1.3
## 邊的寬度占半徑的比例。
const FOOT_RING_WIDTH := 0.12
const FOOT_RING_EDGE_ALPHA := 0.9
const FOOT_RING_FILL_ALPHA := 0.3
## 自己的標記：半徑是身體半徑的幾倍、外環的寬度占半徑的比例、圓盤的不透明度、深色描邊的寬度占半徑的比例。
const OWN_MARK_RATIO := 1.85
const OWN_MARK_RING_WIDTH := 0.22
const OWN_MARK_FILL_ALPHA := 0.35
const OWN_MARK_OUTLINE := 0.09
## 卡通模式的顏色（平塗模式用 FlatPalette.FOOT_*）。玩家的綠偏薄荷、比本色亮，跟身體、黏液地雷的黃綠虛線圈分得開。
const FOOT_PLAYER_EDGE := Color(0.62, 1.0, 0.72)
const FOOT_PLAYER_FILL := Color(0.3, 0.88, 0.5)
const FOOT_ENEMY_EDGE := Color(1.0, 0.32, 0.3)
const FOOT_ENEMY_FILL := Color(0.9, 0.15, 0.18)
const SPRING_STEP := 0.008
## 蓄勢時身體收回原形的速度（每秒，越大越快）。2026-12-24 多米：預備跳的時候不要變形——
## 瞄準不拉長、放開後不壓扁；連著跳時上一下落地的回彈也在這裡收乾淨，不會晃著起跳。
const WINDUP_SETTLE := 30.0
const STRETCH_MIN := 0.3
const STRETCH_MAX := 1.9
## 垂直速度到這個值時拉伸到最長。
const STRETCH_FULL_SPEED := 10.0
const FROZEN_SHAKE := 0.09
## 復活無敵時身體閃爍：每隔這麼久亮滅一輪。
const INVULN_BLINK_PERIOD := 0.14
## 瞬發跳斬在空中的前傾角度（一般跳斬是翻滾，瞬發改成壓低身體衝過去）。
const INSTANT_LEAN := 0.75
## 臉的四種表情貼圖（256 方圖，五官置中、透明底）。
const FACE_NORMAL_PATH := "characters/face_normal.png"
const FACE_AIM_PATH := "characters/face_aim.png"
const FACE_HURT_PATH := "characters/face_hurt.png"
const FACE_DEAD_PATH := "characters/face_dead.png"
## 臉貼在身體正面：寬度是身體半徑的幾倍、中心往上抬幾度（弧度）、離球面多遠（半徑的倍數，避免跟身體搶深度）。
const FACE_WIDTH_RATIO := 1.4
const FACE_ELEVATION := 0.42
const FACE_LIFT := 1.015
## 臉這片曲面切成幾格（越多越貼球面）。
const FACE_GRID := 6
## 臉固定看得到：臉跟著面向轉，但最多只轉到離「正對鏡頭」這麼多（弧度，約 60 度；再多另一邊的眼睛就轉到看不見的那一面），不會轉到背向鏡頭那半邊。
## 鏡頭固定在世界 +Z 那一側、不會轉（CameraRig），所以「正對鏡頭」就是面向世界 +Z。
const FACE_TURN_MAX := 1.05
## 面向幾乎正背對鏡頭（離正對超過這麼多，約 150 度）時，臉留在原本那一邊，才不會左右來回甩。
const FACE_TURN_KEEP_SIDE := 2.62
## 臉轉到最側面時再往上抬這麼多（弧度）：鏡頭是從上面往下看，側面的臉不抬高會被壓成一條線。
const FACE_TURN_LIFT := 0.3
## 頭上配件的板子寬高（公尺，照圖的比例）：小芽、王冠。
const SPROUT_SIZE := Vector2(0.78, 0.55)
const CROWN_SIZE := Vector2(0.8, 0.455)
## 配件的底插在頭頂往下一點的地方（離身體中心是半徑的幾倍）。
const ACCESSORY_ROOT := 0.96
## 受傷表情（沒死的那種）維持幾秒。
const FACE_HURT_TIME := 0.45
## 「變大」時身體長大／縮回的速度（每秒變化多少倍）。
const GROW_SPEED := 4.0
## 果凍護盾：包住身體的半透明泡泡，半徑是身體的幾倍、顏色、快沒了開始閃的秒數。
const SHIELD_RADIUS_RATIO := 1.45
const SHIELD_COLOR := Color(0.45, 0.85, 1.0, 0.3)
const SHIELD_BLINK_TIME := 1.0
## 平塗模式的三階顏色在 FlatPalette.SLIME_TONES；角色色是 GameManager 給的 body_color（PLAYER_COLOR、AI_COLORS），用本色比對找是哪一組。
## body_color 跟色票本色每個通道最多差多少還算同一色（GameManager 寫的是小數兩位，差不到 0.005）。
## 掉進地洞：滑到坑中心、縮小沉下去花幾秒；沉多深（身體直徑的幾倍）；沉到底縮到幾成；邊沉邊水平轉幾圈。
const PIT_FALL_TIME := 0.45
const PIT_FALL_DEPTH_RATIO := 1.1
const PIT_FALL_END_SCALE := 0.4
const PIT_FALL_TURNS := 0.75
const FLAT_COLOR_TOLERANCE := 0.01
## 搶果凍：吃到一口時身體鼓多大（倍數加多少）、鼓一下幾秒、順便往上彈一點的力道。
const GULP_PUFF := 0.12
const GULP_TIME := 0.2
const GULP_KICK := 1.6
## 以下只給新的三個整體風格用（單位是設計稿的單位，身體寬 100）。
## 臉照面向往旁邊挪多少、走向畫面上方時抬多少、轉到最側面時壓窄幾成。
const DOME_FACE_SIDE := 9.0
const DOME_FACE_RISE := 5.0
const DOME_FACE_SQUEEZE := 0.1
## 翻滾的軸離「正對鏡頭翻」至少差這麼多（弧度）：往畫面上下跳時也斜斜地翻，不會有一瞬間只看到頭頂、臉突然上下顛倒。
const DOME_ROLL_SLANT := 0.8
## 肚子裡的果凍跟著身體晃：最多幾單位、追上的速度、多一塊要幾秒浮出來。
const DOME_JELLY_SWAY := 4.0
const DOME_JELLY_FOLLOW := 10.0
const DOME_JELLY_FADE := 0.25
## 跳在空中時深度往鏡頭多靠幾公尺（跳多高就靠多少，最多這麼多）。
const DOME_AIR_LIFT := 1.5
## 頭上的名字離配件頂端多遠（公尺）。
const DOME_NAME_LIFT := 0.1

## 結算舞台（ResultStage）指定的：身體幾倍大（0 = 沒上台，照平常）、哪張臉、戴不戴王冠。
var stage_scale := 0.0
var stage_face := &""
var stage_crown := false

var _character: SlimeCharacter
var _cfg: GameConfig
var _radius := 0.6

var _shadow: MeshInstance3D
var _shadow_material: ShaderMaterial
var _foot_ring: GroundRing
var _height_pivot: Node3D
var _yaw: Node3D
var _lean: Node3D
var _squash: Node3D
var _spin: Node3D
var _body_material: ShaderMaterial
## 躲草時換上的半透明身體材質。
var _ghost_material: ShaderMaterial
var _body: MeshInstance3D
## 臉的材質：本來就是半透明貼圖，躲草時再跟著身體一起調淡。
var _face_material: StandardMaterial3D
var _face: MeshInstance3D
## 臉掛在這個節點底下：身體照實際面向轉，這裡再轉回來，讓臉停在朝鏡頭的那半邊。
var _face_turn: Node3D
## 臉現在朝哪（世界座標的水平角度，0 = 正對鏡頭），在 ±FACE_TURN_MAX 之間。
var _face_yaw := 0.0
## 頭上的配件（只有平塗畫風有；卡通畫風是 null）與現在戴的是不是王冠。
var _accessory: MeshInstance3D
var _crowned := false
## 受傷表情還剩幾秒。
var _hurt_face_left := 0.0
## 半透明程度：0 = 實心，1 = 完全換成躲草的樣子。_ghost_on 是目標。
var _ghost := 0.0
var _ghost_on := false
var _shield: MeshInstance3D

var _stretch := 1.0
var _stretch_velocity := 0.0
var _flash := 0.0
## 被打方向果凍晃：往哪邊歪多少（x、z 是世界方向，長度是弧度）與角速度。
var _wobble := Vector2.ZERO
var _wobble_velocity := Vector2.ZERO
var _clock := 0.0
var _last_height := 0.0
## 復活時從 0 長回 1。
var _appear := 1.0
## 「變大」的目前倍數（1 = 正常）。
var _grow := 1.0
## 掉進地洞的下沉畫面走到哪（0～1；< 0 代表沒在播），與坑中心相對於角色的位置（只有 XZ）。
var _pit_fall := -1.0
var _pit_offset := Vector3.ZERO
## 吃到果凍鼓一下還剩幾成（1 → 0；0 = 沒在鼓）。
var _gulp := 0.0
## 新的三個整體風格的資料；「原本」是 null。
var _look: LookSlime
## 身體往後仰到正對鏡頭的那個轉動，與現在的面向（弧度，原本的風格直接看 _yaw.rotation.y）。
var _tilt := Basis.IDENTITY
var _yaw_angle := 0.0
## 肚子裡的果凍現在露出幾塊、往哪邊晃。
var _belly := 0.0
var _belly_sway := Vector2.ZERO
var _face_shown: Texture2D

## 配件的材質與板子全場共用：小芽、王冠各一份實心、一份躲草半透明（鍵是 "sprout"、"sprout_ghost"、"crown"、"crown_ghost"，新風格前面加風格名）。
static var _accessory_materials: Dictionary[String, ShaderMaterial] = {}
static var _accessory_mesh: QuadMesh
## 這一幀的第一名（每幀只算一次，四隻共用）。
static var _leader_frame := -1
static var _leader: SlimeCharacter


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "SlimeVisual 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	_radius = _cfg.body_radius
	_clock = randf() * 10.0
	_look = LookSlime.current()
	if _look != null:
		_step_tilt()
	_build_shadow()
	_build_foot_ring()
	_build_body()
	_build_shield()
	GameEvents.character_hit.connect(_on_character_hit)


## 每幀更新（角色沒被 Hit Stop 凍住時）。
func update_visual(delta: float) -> void:
	_clock += delta
	var height := _character.visual_height
	var stretch_target := 1.0
	var hop := 0.0
	var lean_target := 0.0
	var spin_angle := 0.0

	match _character.state:
		SlimeCharacter.State.FREE:
			var speed_ratio := clampf(_character.velocity.length() / _cfg.move_speed, 0.0, 1.0)
			var idle_bob := sin(_clock * 2.6) * 0.035
			var run_bob := sin(_clock * 13.0) * 0.1
			stretch_target = 1.0 + lerpf(idle_bob, run_bob, speed_ratio)
			hop = absf(sin(_clock * 6.5)) * 0.14 * speed_ratio
			lean_target = 0.22 * speed_ratio
		SlimeCharacter.State.STUNNED:
			stretch_target = 1.0 + sin(_clock * 32.0) * 0.07
		SlimeCharacter.State.AIRBORNE:
			var vertical_speed := absf(height - _last_height) / maxf(delta, 0.0001)
			var speed_ratio := clampf(vertical_speed / STRETCH_FULL_SPEED, 0.0, 1.0)
			stretch_target = lerpf(1.0, _cfg.air_stretch, speed_ratio)
			# 瞬發跳斬不翻滾，壓低身體衝過去。
			lean_target = INSTANT_LEAN
			if not _character.slash.is_instant_cast():
				spin_angle = TAU * _cfg.slash_flip_turns * smoothstep(0.0, 1.0, _character.slash.air_progress())
				lean_target = 0.2
		SlimeCharacter.State.KNOCKBACK:
			stretch_target = 1.12
			var remaining := 1.0 - _character.knockback.progress()
			spin_angle = -TAU * _cfg.knockback_spin_turns * (1.0 - remaining * remaining)

	if _character.state == SlimeCharacter.State.WINDUP:
		_settle_shape(delta)
	else:
		_step_spring(stretch_target, delta)
	_appear = move_toward(_appear, 1.0, delta * 4.0)
	var grow_target := stage_scale if stage_scale > 0.0 else _character.body_scale()
	_grow = move_toward(_grow, grow_target, delta * GROW_SPEED)
	var wide := 1.0 / sqrt(_stretch)
	_squash.scale = Vector3(wide, _stretch, wide) * maxf(_appear, 0.001) * _grow
	if _gulp > 0.0:
		_gulp = maxf(_gulp - delta / GULP_TIME, 0.0)
		_squash.scale *= 1.0 + GULP_PUFF * sin(PI * _gulp)
	_squash.position = Vector3.ZERO

	_height_pivot.position.y = height + hop
	var facing := _character.facing
	var yaw_target := atan2(facing.x, facing.z)
	if _look == null:
		_yaw.rotation.y = lerp_angle(_yaw.rotation.y, yaw_target, 1.0 - exp(-16.0 * delta))
	else:
		_step_tilt()
		_yaw_angle = lerp_angle(_yaw_angle, yaw_target, 1.0 - exp(-16.0 * delta))
		_yaw.basis = _tilt * Basis(Vector3.UP, _yaw_angle)
	_step_face_turn(yaw_target, delta)
	_lean.rotation.x = lerpf(_lean.rotation.x, lean_target, 1.0 - exp(-12.0 * delta))
	if _look == null:
		_spin.rotation.x = spin_angle
	else:
		_spin.basis = _along_body(_dome_roll(spin_angle), spin_angle)
	if _pit_fall >= 0.0:
		_step_pit_fall(delta, height)
	# 復活無敵：身體快速閃爍；無敵一結束就固定顯示。
	_spin.visible = true
	if _character.is_invulnerable():
		_spin.visible = fmod(_clock, INVULN_BLINK_PERIOD) < INVULN_BLINK_PERIOD * 0.5

	if _cfg.jelly_mode or _look != null:
		_keep_off_walls()
	var lifted := clampf(height / SHADOW_FADE_HEIGHT, 0.0, 1.0)
	var shadow_size := _radius * lerpf(1.0, 0.6, lifted) * _grow
	if _look == null:
		DropShadow.place(_shadow, shadow_size * SHADOW_SCALE, shadow_size * SHADOW_REACH_RATIO)
	else:
		_look.place_shadow(_shadow, shadow_size * SHADOW_SCALE, DropShadow.HEIGHT, true)
	_update_shield()
	_shadow_material.set_shader_parameter(&"opacity", lerpf(1.0, 0.55, lifted))
	_foot_ring.set_radius(_radius * _foot_ring_ratio() * _grow)

	_flash = maxf(_flash - delta / _cfg.hit_flash_time, 0.0)
	_set_body_param(&"flash", _flash)
	_set_body_param(&"hurt", hurt_tint())
	_step_ghost(delta)
	_step_wobble(delta)
	_hurt_face_left = maxf(_hurt_face_left - delta, 0.0)
	_update_face()
	_update_crown()
	if _look != null:
		_step_belly(delta)
		_place_dome()
	_last_height = height


## 搶果凍：角色的位置只照平常的身體半徑離牆，變大隻時身體會插進牆裡。畫面往場內讓開多出來的那一截（最多零點幾公尺）。
func _keep_off_walls() -> void:
	var limit := _cfg.arena_half_size - _radius * maxf(_grow, 1.0)
	# 新風格的身體比碰撞寬一點，左右兩邊照畫出來的半寬讓開。
	var side_limit := limit if _look == null else _cfg.arena_half_size - _radius * _look.half_width_ratio() * maxf(_grow, 1.0)
	var here := _character.global_position
	position = Vector3(clampf(here.x, -side_limit, side_limit) - here.x, 0.0, clampf(here.z, -limit, limit) - here.z)


## 整隻往後仰多少才會正對鏡頭：正面朝著鏡頭那一點、上面朝著畫面上方。每隻照自己的位置算，站在畫面角落也是正面。
func _step_tilt() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_tilt = Basis(Vector3.RIGHT, -deg_to_rad(_cfg.camera_pitch_deg))
		return
	var front := (camera.global_position - global_position - Vector3.UP * _character.visual_height).normalized()
	var right := camera.global_basis.y.cross(front).normalized()
	_tilt = Basis(right, front.cross(right), front)


## 翻滾：往左右跳是在畫面裡轉一圈；往畫面上下跳時軸斜一點（DOME_ROLL_SLANT），翻的時候還看得到臉。
func _dome_roll(angle: float) -> Basis:
	if angle == 0.0:
		return Basis.IDENTITY
	var toward := wrapf(_yaw_angle, -PI, PI)
	var side := signf(toward) if absf(sin(toward)) > 0.05 else (1.0 if _face_yaw >= 0.0 else -1.0)
	var roll_yaw := side * clampf(absf(toward), DOME_ROLL_SLANT, PI - DOME_ROLL_SLANT)
	return Basis(Basis(Vector3.UP, roll_yaw - _yaw_angle) * Vector3.RIGHT, angle)


## Squash 在 Spin 外面，轉到一半的饅頭直接被它拉長會歪成斜的：把外面那層縮放抵銷掉，改成沿身體自己的上下、左右縮放。
## 拉長的方向還是畫面的上下：身體躺平時換成左右那個方向拉長，斜著的時候兩邊平分。
func _along_body(turn: Basis, angle: float) -> Basis:
	var outer := _squash.scale
	var lying := sin(angle) * sin(angle)
	var wide := lerpf(outer.x, outer.y, lying)
	var inner := Vector3(wide, lerpf(outer.y, outer.x, lying), wide)
	return Basis.from_scale(outer).inverse() * turn * Basis.from_scale(inner)


## 肚子裡的果凍：照身上的顆數露出幾塊，跟著被打、擠壓輕輕晃。
func _step_belly(delta: float) -> void:
	if not _look.has_belly:
		return
	var pieces := _look.jelly_pieces(_character.jelly) if _cfg.jelly_mode else 0.0
	_belly = move_toward(_belly, pieces, delta / DOME_JELLY_FADE)
	var pull := Vector2(-_character.velocity.x * 0.4 - _wobble.x * 8.0, _stretch_velocity * 0.6)
	_belly_sway = _belly_sway.lerp(pull.limit_length(DOME_JELLY_SWAY), 1.0 - exp(-DOME_JELLY_FOLLOW * delta))
	_set_body_param(&"jelly_count", _belly)
	_set_body_param(&"jelly_sway", _belly_sway)


## 腳底在哪告訴著色器（深度照直立的樣子算）。
func _place_dome() -> void:
	var at := _height_pivot.global_position
	var foot := Vector4(at.x, at.y, at.z, clampf(_character.visual_height, 0.0, DOME_AIR_LIFT))
	for part: GeometryInstance3D in [_body, _accessory, _shield]:
		part.set_instance_shader_parameter(&"foot", foot)


## 頭上名字與血條該在的地方（世界座標，新風格用）：配件的頂端再往上一點。不跟著跑步的小跳與擠壓晃。
func name_point() -> Vector3:
	return _above_foot(LookSlime.TOP_HEIGHT) + _tilt.y * DOME_NAME_LIFT


## 身體正中央（世界座標，新風格用）。
func middle_point() -> Vector3:
	return _above_foot(LookSlime.CENTER_HEIGHT)


func _above_foot(units: float) -> Vector3:
	return global_position + Vector3.UP * _character.visual_height + _tilt.y * units * LookSlime.UNIT_RATIO * _radius * _grow


## Hit Stop 期間每幀呼叫：姿勢定格，被打的那一隻原地抖動。
func update_frozen() -> void:
	# 定格時表情照樣要換（被打的那一下就要擠眼、打死就要打叉）。
	_update_face()
	if _flash <= 0.0:
		return
	_squash.position = Vector3(
		randf_range(-FROZEN_SHAKE, FROZEN_SHAKE), 0.0, randf_range(-FROZEN_SHAKE, FROZEN_SHAKE)
	)


## 離地瞬間：往上彈一下（從原形一路拉長，力道 takeoff_stretch_kick）。
func on_takeoff() -> void:
	_stretch_velocity += _cfg.takeoff_stretch_kick


## 落地瞬間：直接壓扁，之後彈簧自己回彈。strength 0～1。
func on_land(strength: float) -> void:
	_stretch = lerpf(1.0, _cfg.land_squash, clampf(strength, 0.0, 1.0))
	_stretch_velocity = 0.0


## 搶果凍：吃到一口，鼓一下。連著吃的時候等前一下鼓過頂點才重來，才不會一直抖。
func gulp() -> void:
	if _gulp > 0.5:
		return
	_gulp = 1.0
	_stretch_velocity += GULP_KICK


## 被打：閃白。
func flash() -> void:
	_flash = 1.0
	_set_body_param(&"flash", _flash)


## 現在閃白到什麼程度（0～1，測試用）。Hit Stop 期間停在 1，停頓結束後 hit_flash_time 內淡掉。
func flash_amount() -> float:
	return _flash


## 被打中：身體往擊飛方向歪一下、壓扁一下，像果凍被打凹再彈回來。
## 停頓期間不動（update_frozen 不推彈簧），停頓結束才晃，所以會比閃白晚一拍。
func hit_wobble(direction: Vector3, lethal: bool) -> void:
	var flat := Vector2(direction.x, direction.z)
	if flat.length() < 0.01:
		return
	var speed := _cfg.hit_wobble_speed * (_cfg.hit_wobble_lethal_scale if lethal else 1.0)
	_wobble_velocity += flat.normalized() * speed
	_stretch_velocity -= 5.0


## 現在往哪邊歪多少（測試用）：x、z 是世界方向，長度是弧度。
func wobble_tilt() -> Vector2:
	return _wobble


## 殘血變紅的程度（0～1）：血量高於門檻是 0；低於門檻從 hurt_tint_min 往 hurt_tint_max 加深，並且慢慢呼吸。
func hurt_tint() -> float:
	var ratio := _character.health.ratio()
	var from := _cfg.hurt_tint_from_ratio
	if not _character.is_alive() or ratio >= from or from <= 0.0:
		return 0.0
	var depth := lerpf(_cfg.hurt_tint_min, _cfg.hurt_tint_max, 1.0 - ratio / from)
	var pulse := 0.75 + 0.25 * sin(_clock * TAU * _cfg.hurt_tint_pulse_speed)
	return clampf(depth * pulse, 0.0, 1.0)


## 躲在草叢裡、本機玩家看不到的時候：整個外觀連影子一起藏起來。
## 切的是這個節點自己的 visible，跟死亡（HeightPivot）、無敵閃爍（Spin）互不干擾。
func set_concealed(concealed: bool) -> void:
	visible = not concealed


## 躲在草裡、但本機玩家看得到（自己、同一叢草裡的人）：身體變半透明，讓人知道現在是隱身的。
## 進出草叢會在 grass_ghost_fade_time 內漸變。
func set_ghost(on: bool) -> void:
	_ghost_on = on


## 現在半透明到什麼程度（0 = 實心，1 = 完全半透明）。
func ghost_amount() -> float:
	return _ghost


func play_death() -> void:
	_height_pivot.visible = false
	_shadow.visible = false
	_foot_ring.visible = false


## 掉進地洞（SlimeCharacter 死掉後呼叫）：身體往坑中心滑過去，邊縮小、邊轉、邊沉到地板下面。
## 影子與腳下圈馬上收掉（人已經不在地上了）；沉完由 SlimeCharacter 接著呼叫 play_death 收掉身體。
func play_pit_fall(pit_center: Vector3) -> void:
	_pit_fall = 0.0
	_pit_offset = pit_center - _character.global_position
	_pit_offset.y = 0.0
	_shadow.visible = false
	_foot_ring.visible = false


## 下沉畫面還在播嗎。
func is_pit_falling() -> bool:
	return _pit_fall >= 0.0 and _pit_fall < 1.0


## 現在沉到地板下面多深（公尺，測試用）；沒在播就是 0。
func pit_fall_depth() -> float:
	if _pit_fall < 0.0:
		return 0.0
	return _radius * 2.0 * PIT_FALL_DEPTH_RATIO * _pit_fall * _pit_fall


func _step_pit_fall(delta: float, height: float) -> void:
	_pit_fall = minf(_pit_fall + delta / PIT_FALL_TIME, 1.0)
	# 先快後慢滑到坑中心；往下是越掉越快。
	var slide := 1.0 - (1.0 - _pit_fall) * (1.0 - _pit_fall)
	_height_pivot.position = Vector3(_pit_offset.x * slide, height - pit_fall_depth(), _pit_offset.z * slide)
	_squash.scale *= lerpf(1.0, PIT_FALL_END_SCALE, _pit_fall)
	if _look == null:
		_spin.rotation.y = TAU * PIT_FALL_TURNS * _pit_fall
	else:
		# 饅頭繞直立軸轉看不出來，改成在畫面裡轉。
		var turned := -TAU * PIT_FALL_TURNS * _pit_fall
		_spin.basis = _along_body(Basis(Basis(Vector3.UP, -_yaw_angle) * Vector3.BACK, turned), turned)


func play_respawn() -> void:
	_pit_fall = -1.0
	_pit_offset = Vector3.ZERO
	_height_pivot.position = Vector3.ZERO
	_spin.rotation.y = 0.0
	_height_pivot.visible = true
	_shadow.visible = true
	_foot_ring.visible = _character.is_local_player
	_flash = 0.0
	_appear = 0.0
	_stretch = 0.5
	_stretch_velocity = 6.0
	_last_height = 0.0
	_spin.rotation.x = 0.0
	_wobble = Vector2.ZERO
	_wobble_velocity = Vector2.ZERO
	_height_pivot.basis = Basis.IDENTITY
	_set_body_param(&"flash", 0.0)
	_ghost_on = false
	_ghost = 0.0
	_apply_ghost()
	_hurt_face_left = 0.0
	_update_face()


## 平常與半透明兩份身體材質的參數一起設，切換時才不會跳色。
func _set_body_param(param: StringName, value: Variant) -> void:
	_body_material.set_shader_parameter(param, value)
	_ghost_material.set_shader_parameter(param, value)


func _step_ghost(delta: float) -> void:
	var target := 1.0 if _ghost_on else 0.0
	if _ghost == target:
		return
	_ghost = move_toward(_ghost, target, delta / maxf(_cfg.grass_ghost_fade_time, 0.001))
	_apply_ghost()


## 半透明時換成沒有外框的半透明材質（外框是撐大的背面，身體透明時會從裡面透出來）。
func _apply_ghost() -> void:
	var ghosted := _ghost > 0.0
	_body.material_override = _ghost_material if ghosted else _body_material
	var opacity := lerpf(1.0, _cfg.grass_ghost_opacity, _ghost) if ghosted else 1.0
	if _face_material != null:
		_face_material.albedo_color.a = opacity
	if ghosted:
		_ghost_material.set_shader_parameter(&"opacity", opacity)
	_apply_accessory()


## 現在該擺哪張臉：死掉 > 受傷 > 瞄準／蓄勢 > 平常。
func _face_texture() -> Texture2D:
	if stage_face != &"":
		return Art.tex("characters/face_%s.png" % stage_face)
	if not _character.is_alive():
		return Art.tex(FACE_DEAD_PATH)
	if _hurt_face_left > 0.0:
		return Art.tex(FACE_HURT_PATH)
	if _character.slash.is_aiming or _character.state == SlimeCharacter.State.WINDUP:
		return Art.tex(FACE_AIM_PATH)
	# 新風格照設計稿：跳起來到砸下去那一刻都是那張凶臉。
	if _look != null and _character.state in [SlimeCharacter.State.AIRBORNE, SlimeCharacter.State.RECOVERY]:
		return Art.tex(FACE_AIM_PATH)
	return Art.tex(FACE_NORMAL_PATH)


func _update_face() -> void:
	var texture := _face_texture()
	if _look != null:
		# 戴王冠的人平常是得意的臉。
		if _crowned and texture == Art.tex(FACE_NORMAL_PATH):
			texture = _look.texture("face_smug")
		if _face_shown != texture:
			_face_shown = texture
			_set_body_param(&"face_art", texture)
		return
	if _face_material.albedo_texture != texture:
		_face_material.albedo_texture = texture


## 臉跟著面向（移動或瞄準的方向）轉，但只在朝鏡頭的那半邊：往畫面上方走時，臉停在側面，不會轉到背後看不到。
## 身體（Yaw）照實際面向轉，前傾、翻滾的方向都照舊；這裡只把臉在身體上的位置轉回來。
## 翻滾時臉是貼在身體上的，跟著身體一起滾。
func _step_face_turn(yaw_target: float, delta: float) -> void:
	var toward := wrapf(yaw_target, -PI, PI)
	var limited := clampf(toward, -FACE_TURN_MAX, FACE_TURN_MAX)
	if absf(toward) > FACE_TURN_KEEP_SIDE and _face_yaw != 0.0:
		limited = FACE_TURN_MAX * signf(_face_yaw)
	# 不用 lerp_angle：兩邊之間一定從正面繞過去，不會從背後繞。
	_face_yaw = lerpf(_face_yaw, limited, 1.0 - exp(-16.0 * delta))
	if _look != null:
		# 新風格：臉畫在正面，只往面向那邊挪一點、壓窄一點，永遠看得到整張臉。
		var turn := _face_yaw / FACE_TURN_MAX
		_set_body_param(&"face_shift", Vector2(turn * DOME_FACE_SIDE, -(1.0 - cos(_yaw_angle)) * 0.5 * DOME_FACE_RISE))
		_set_body_param(&"face_squeeze", 1.0 - DOME_FACE_SQUEEZE * absf(turn))
		return
	_face_turn.rotation.y = _face_yaw - _yaw.rotation.y
	_face_turn.rotation.x = -FACE_TURN_LIFT * absf(_face_yaw) / FACE_TURN_MAX


## 目前第一名的人戴王冠，其他人頂小芽。搶果凍玩法只有 JellySystem.crown_holder 戴王冠，不看擊殺。
func _update_crown() -> void:
	if _accessory == null:
		return
	var game := _character.get_parent() as GameManager
	if game == null or game.match_manager == null:
		return
	var crowned := false
	if stage_scale > 0.0:
		crowned = stage_crown
	elif _cfg.jelly_mode:
		crowned = game.jelly != null and game.jelly.crown_holder == _character
	else:
		crowned = _current_leader(game.match_manager) == _character
	if crowned != _crowned:
		_crowned = crowned
		_apply_accessory()


## 目前第一名的人；沒有人領先（開場都 0 殺、第一名被追平）就是 null。
## 排名照 MatchManager.get_ranking()（HUD 排名板同一套），這裡只多看第一名有沒有殺過人、有沒有被下一名追平。
static func _current_leader(match_manager: MatchManager) -> SlimeCharacter:
	var frame := Engine.get_process_frames()
	if frame == _leader_frame:
		return _leader
	_leader_frame = frame
	_leader = null
	var ranking := match_manager.get_ranking()
	if ranking.is_empty() or ranking[0].kills <= 0 or match_manager.is_eliminated(ranking[0]):
		return null
	if ranking.size() > 1 and ranking[1].kills == ranking[0].kills and not match_manager.is_eliminated(ranking[1]):
		return null
	_leader = ranking[0]
	return _leader


## 配件換圖（小芽／王冠）與換材質（實心／躲草半透明）。半透明跟身體同一刻換上，直接是躲草的透明度。
func _apply_accessory() -> void:
	if _accessory == null:
		return
	if _look != null:
		_accessory.mesh = _look.accessory_mesh(_radius, _crowned)
		_accessory.material_override = _accessory_material("crown" if _crowned else "sprout", _ghost > 0.0)
		return
	var size := CROWN_SIZE if _crowned else SPROUT_SIZE
	_accessory.scale = Vector3(size.x, size.y, 1.0)
	_accessory.material_override = _accessory_material("crown" if _crowned else "sprout", _ghost > 0.0)


static func _accessory_material(kind: String, ghosted: bool) -> ShaderMaterial:
	var key := kind + ("_ghost" if ghosted else "")
	var look := LookSlime.current()
	if look != null:
		key = "%s_%s" % [look.id, key]
		if not _accessory_materials.has(key):
			_accessory_materials[key] = look.accessory_material(kind == "crown", Cfg.data.grass_ghost_opacity if ghosted else 1.0)
		return _accessory_materials[key]
	if not _accessory_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = ACCESSORY_SHADER
		material.set_shader_parameter(&"art", CROWN_TEXTURE if kind == "crown" else SPROUT_TEXTURE)
		material.set_shader_parameter(&"opacity", Cfg.data.grass_ghost_opacity if ghosted else 1.0)
		# 跟臉一樣排在身體之後畫（躲草時身體也是半透明）。
		material.render_priority = 1
		_accessory_materials[key] = material
	return _accessory_materials[key]


## 被跳斬打中但沒死：擠一下眼。打死的交給 _face_texture 看死亡狀態。
func _on_character_hit(victim: SlimeCharacter, _attacker: SlimeCharacter, _damage: int, lethal: bool) -> void:
	if victim == _character and not lethal:
		_hurt_face_left = FACE_HURT_TIME


## 「變大」的目前倍數（1 = 正常大小）。
func grow_scale() -> float:
	return _grow


## 果凍護盾泡泡：有護盾才顯示，跟著身體大小，最後一秒閃爍。
func _update_shield() -> void:
	var shield_left := _character.items.shield_left
	_shield.visible = shield_left > 0.0
	if not _shield.visible:
		return
	if shield_left < SHIELD_BLINK_TIME:
		_shield.visible = fmod(_clock, 0.2) < 0.12
	_shield.scale = Vector3.ONE * _grow
	_shield.position.y = _radius * _grow
	if _look != null:
		_shield.position = _tilt.y * LookSlime.CENTER_HEIGHT * LookSlime.UNIT_RATIO * _radius * _grow


## 果凍晃的彈簧（跟擠壓一樣拆小步算），算完套在 HeightPivot 上：以腳底為軸往 _wobble 的方向歪。
func _step_wobble(delta: float) -> void:
	if _wobble == Vector2.ZERO and _wobble_velocity == Vector2.ZERO:
		return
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
		_height_pivot.basis = Basis.IDENTITY
		return
	# 繞「上方 × 傾倒方向」這條軸轉正角度，頭頂就會往傾倒方向倒。
	var lean_dir := Vector3(_wobble.x, 0.0, _wobble.y).normalized()
	var tipped := Basis(Vector3.UP.cross(lean_dir).normalized(), _wobble.length())
	# 新風格的身體往後仰，歪的方向也要放在仰過的座標裡，畫面上才看得出往哪邊倒。
	_height_pivot.basis = tipped if _look == null else _tilt * tipped * _tilt.transposed()


## 蓄勢：身體平順收回原形就停住，不走彈簧（彈簧會過頭、來回晃）。
func _settle_shape(delta: float) -> void:
	_stretch = lerpf(_stretch, 1.0, 1.0 - exp(-WINDUP_SETTLE * delta))
	_stretch_velocity = 0.0


## 彈簧拆成小步算，慢動作或掉幀時才不會爆掉。
func _step_spring(target: float, delta: float) -> void:
	var steps := maxi(ceili(delta / SPRING_STEP), 1)
	var step := delta / steps
	for i in steps:
		_stretch_velocity += (target - _stretch) * _cfg.squash_stiffness * step
		_stretch_velocity *= exp(-_cfg.squash_damping * step)
		_stretch += _stretch_velocity * step
	_stretch = clampf(_stretch, STRETCH_MIN, STRETCH_MAX)


## 腳下的落影：朝畫面右下拉長的橢圓（DropShadow）。材質自己一份，跳起來時個別變淡。
func _build_shadow() -> void:
	_shadow_material = DropShadow.new_material() if _look == null else _look.shadow_material(_look.hue_index(_character.body_color))
	_shadow = DropShadow.create(_radius * SHADOW_SCALE, _radius * SHADOW_REACH_RATIO)
	_shadow.name = "Shadow"
	_shadow.material_override = _shadow_material
	add_child(_shadow)


func _build_foot_ring() -> void:
	_foot_ring = GroundRing.new()
	_foot_ring.name = "FootRing"
	_foot_ring.position.y = FOOT_RING_HEIGHT
	_foot_ring.set_radius(_radius * _foot_ring_ratio())
	add_child(_foot_ring)
	if _character.is_local_player:
		_build_own_mark()
		return
	# 敵人：圈照原本的紅色建好但不顯示（對戰畫面精簡）。
	var edge := FlatPalette.FOOT_ENEMY_EDGE if Art.is_flat() else FOOT_ENEMY_EDGE
	var fill := FlatPalette.FOOT_ENEMY_FILL if Art.is_flat() else FOOT_ENEMY_FILL
	_foot_ring.set_ring_width(FOOT_RING_WIDTH)
	_foot_ring.set_colors(Color(edge, FOOT_RING_EDGE_ALPHA), Color(fill, FOOT_RING_FILL_ALPHA))
	# 影子是預設的 0，圈要畫在影子上面。
	_foot_ring.material.render_priority = 1
	_foot_ring.visible = false


## 自己腳下的標記：FootRing 畫奶油白的圓盤與外環，底下再墊一圈深色（子節點 Outline），從外環的內外兩側各露出一條描邊。
## 兩種畫風都用同一組顏色（色票的奶油白與描邊色）。
func _build_own_mark() -> void:
	if _look != null:
		_look.dress_mark(_foot_ring)
		_foot_ring.material.render_priority = 2
		return
	_foot_ring.set_ring_width(OWN_MARK_RING_WIDTH)
	_foot_ring.set_colors(FlatPalette.CREAM, Color(FlatPalette.CREAM, OWN_MARK_FILL_ALPHA))
	# 影子是預設的 0；描邊畫在影子上面，奶油白再畫在描邊上面。
	_foot_ring.material.render_priority = 2
	var outline := GroundRing.new()
	outline.name = "Outline"
	# 掛在 FootRing 底下：大小、顯示與否都跟著它。比外環往外、往內各多出 OWN_MARK_OUTLINE。
	outline.set_radius(1.0 + OWN_MARK_OUTLINE)
	outline.set_ring_width((OWN_MARK_RING_WIDTH + OWN_MARK_OUTLINE * 2.0) / (1.0 + OWN_MARK_OUTLINE))
	outline.set_colors(FlatPalette.INK, Color(FlatPalette.INK, 0.0))
	outline.material.render_priority = 1
	_foot_ring.add_child(outline)


## 腳下的圈半徑是身體半徑的幾倍：自己的標記比較大。
func _foot_ring_ratio() -> float:
	if _look != null and _character.is_local_player:
		return OWN_MARK_RATIO * LookSlime.MARK_ROOM
	return OWN_MARK_RATIO if _character.is_local_player else FOOT_RING_RATIO


## 腳下的圈（自動試玩用）。
func foot_ring() -> GroundRing:
	return _foot_ring


func _build_body() -> void:
	_height_pivot = _add_pivot(self, "HeightPivot")
	_yaw = _add_pivot(_height_pivot, "Yaw")
	_lean = _add_pivot(_yaw, "Lean")
	_squash = _add_pivot(_lean, "Squash")
	_spin = _add_pivot(_squash, "Spin")
	_spin.position.y = _radius
	if _look != null:
		_build_dome()
		return

	var outline_material := ShaderMaterial.new()
	outline_material.shader = FLAT_OUTLINE_SHADER if Art.is_flat() else OUTLINE_SHADER
	_body_material = ShaderMaterial.new()
	_body_material.shader = SLIME_SHADER
	_body_material.set_shader_parameter(&"albedo", _character.body_color)
	_body_material.next_pass = outline_material

	# 圓滑球體：果凍感由 slime shader 算出來。
	var sphere := SphereMesh.new()
	sphere.radius = _radius
	sphere.height = _radius * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = sphere
	body.material_override = _body_material
	_spin.add_child(body)
	_body = body

	_ghost_material = ShaderMaterial.new()
	_ghost_material.shader = SLIME_GHOST_SHADER
	_ghost_material.set_shader_parameter(&"albedo", _character.body_color)
	# 平塗模式：身體改成三階硬邊的平塗畫法（F2 切風格會重載場景，建一次就好）。
	if Art.is_flat():
		var tones := _flat_tones(_character.body_color)
		_set_body_param(&"flat_style", true)
		_set_body_param(&"flat_base", tones[0])
		_set_body_param(&"flat_dark", tones[1])
		_set_body_param(&"flat_light", tones[2])
		# 受擊閃白用色票的奶油白（純白在平塗畫面裡太冷、跟其他特效的奶油白接不起來）。
		_set_body_param(&"flash_color", FlatPalette.CREAM)

	# 臉：一片貼著球面的表情貼圖，掛在 Spin 底下，擠壓、翻滾、變大都跟著身體走。
	_face_material = StandardMaterial3D.new()
	_face_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_face_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_face_material.cull_mode = BaseMaterial3D.CULL_BACK
	_face_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face_material.albedo_texture = Art.tex(FACE_NORMAL_PATH)
	# 躲草時身體也是半透明：讓臉排在身體之後畫，才不會被身體蓋淡。
	_face_material.render_priority = 1
	_face = MeshInstance3D.new()
	_face.name = "Face"
	_face.mesh = _build_face_mesh()
	_face.material_override = _face_material
	_face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_face_turn = _add_pivot(_spin, "FaceTurn")
	_face_turn.add_child(_face)
	_build_accessory()


## 新風格的身體：一個網格一次畫完身體、描邊、臉、肚子裡的果凍（LookSlime、shaders/slime_dome*）。
func _build_dome() -> void:
	_spin.position.y = LookSlime.CENTER_HEIGHT * LookSlime.UNIT_RATIO * _radius
	var hue := _look.hue_index(_character.body_color)
	_body_material = _look.body_material(_radius, hue, false)
	_ghost_material = _look.body_material(_radius, hue, true)
	# 躲草的半透明身體要蓋在影子、腳下圈上面，配件再蓋在它上面。
	_ghost_material.render_priority = 3
	_body = MeshInstance3D.new()
	_body.name = "Body"
	_body.mesh = _look.body_mesh(_radius)
	_body.material_override = _body_material
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spin.add_child(_body)
	_accessory = MeshInstance3D.new()
	_accessory.name = "Accessory"
	_accessory.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_accessory.extra_cull_margin = 1.0
	_spin.add_child(_accessory)
	_apply_accessory()
	_yaw.basis = _tilt


## 頭上的配件：一片小板子插在頭頂，掛在 Spin 底下，擠壓、翻滾、變大、無敵閃爍、死亡隱藏都跟著身體走。
## 只有平塗畫風有（圖只畫了平塗版）。不跟著受擊閃白與殘血變紅。
func _build_accessory() -> void:
	if not Art.is_flat():
		return
	if _accessory_mesh == null:
		# 板子的底邊中點在原點，寬高由節點的縮放決定。
		_accessory_mesh = QuadMesh.new()
		_accessory_mesh.size = Vector2.ONE
		_accessory_mesh.center_offset = Vector3(0.0, 0.5, 0.0)
	_accessory = MeshInstance3D.new()
	_accessory.name = "Accessory"
	_accessory.mesh = _accessory_mesh
	_accessory.position.y = _radius * ACCESSORY_ROOT
	_accessory.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 板子在 shader 裡才轉成正對鏡頭，實際畫的位置會超出原本的範圍。
	_accessory.extra_cull_margin = 1.0
	_spin.add_child(_accessory)
	_apply_accessory()


## 平塗模式的三階顏色：照角色色找色票裡那一組。對不上（有人改了角色色沒改色票）就大聲報錯，
## 先用本色加卡通的暗面倍率、往白色推的亮面頂著，畫面還看得出是哪隻。
func _flat_tones(body_color: Color) -> Array:
	for tones in FlatPalette.SLIME_TONES:
		var base: Color = tones[0]
		if absf(base.r - body_color.r) <= FLAT_COLOR_TOLERANCE \
				and absf(base.g - body_color.g) <= FLAT_COLOR_TOLERANCE \
				and absf(base.b - body_color.b) <= FLAT_COLOR_TOLERANCE:
			return tones
	push_error("SlimeVisual：角色色 %s 在平塗色票裡找不到（FlatPalette.SLIME_TONES），先用推算的三階頂著" % body_color.to_html(false))
	return [body_color, body_color.darkened(0.38), body_color.lerp(Color.WHITE, 0.45)]


func _build_shield() -> void:
	if _look != null:
		_shield = MeshInstance3D.new()
		_shield.name = "Shield"
		_shield.mesh = _look.bubble_mesh(_radius)
		_shield.material_override = _look.bubble_material()
		_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield.extra_cull_margin = 1.0
		_shield.visible = false
		_height_pivot.add_child(_shield)
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(FlatPalette.TEAL, SHIELD_COLOR.a) if Art.is_flat() else SHIELD_COLOR
	var sphere := SphereMesh.new()
	sphere.radius = _radius * SHIELD_RADIUS_RATIO
	sphere.height = _radius * SHIELD_RADIUS_RATIO * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_shield = MeshInstance3D.new()
	_shield.name = "Shield"
	_shield.mesh = sphere
	_shield.material_override = material
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	_height_pivot.add_child(_shield)


func _add_pivot(parent: Node3D, pivot_name: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	parent.add_child(pivot)
	return pivot


## 臉的曲面：在身體正面（+Z，稍微往上）的切平面上畫一個方格，每個點再投影回比身體大一點的球面上，
## 所以整片臉貼著球面彎、不會像平板一樣邊角翹出去。
func _build_face_mesh() -> ArrayMesh:
	var center := Vector3(0.0, sin(FACE_ELEVATION), cos(FACE_ELEVATION))
	var right := Vector3.RIGHT
	# 切平面上往上的方向（跟 center 垂直、y 為正）。
	var up := Vector3(0.0, cos(FACE_ELEVATION), -sin(FACE_ELEVATION))
	var width := _radius * FACE_WIDTH_RATIO
	var surface_radius := _radius * FACE_LIFT
	var points: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for row in FACE_GRID + 1:
		for column in FACE_GRID + 1:
			var uv := Vector2(float(column) / FACE_GRID, float(row) / FACE_GRID)
			# 貼圖的上方（v = 0）朝上，右邊（u = 1）是看著臉的人的右邊。
			var flat := center * _radius + right * (uv.x - 0.5) * width + up * (0.5 - uv.y) * width
			points.append(flat.normalized() * surface_radius)
			uvs.append(uv)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in FACE_GRID:
		for column in FACE_GRID:
			var a := row * (FACE_GRID + 1) + column
			var b := a + 1
			var c := a + FACE_GRID + 1
			var d := c + 1
			for triangle: Array in [[a, b, c], [b, d, c]]:
				_add_face_triangle(tool, points, uvs, triangle)
	return tool.commit()


## Godot 的正面是「從外面看順時針」：算一下法線方向，反了就對調，cull back 才不會把臉剔掉。
func _add_face_triangle(tool: SurfaceTool, points: Array[Vector3], uvs: Array[Vector2], triangle: Array) -> void:
	var p0 := points[triangle[0]]
	var p1 := points[triangle[1]]
	var p2 := points[triangle[2]]
	if (p1 - p0).cross(p2 - p0).dot(p0 + p1 + p2) > 0.0:
		triangle = [triangle[0], triangle[2], triangle[1]]
	for index: int in triangle:
		tool.set_normal(points[index].normalized())
		tool.set_uv(uvs[index])
		tool.add_vertex(points[index])
