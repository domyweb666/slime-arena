class_name Crate
extends StaticBody3D
## 可破壞木箱（第四版，多米 2026-12-17 點頭的樣板 素材原圖/第四版樣板_草方塊箱子.png）：
## 立體的米色木箱，擋路（玩家、AI、擊飛都穿不過去，碰撞層跟牆一樣；跳斬是直接飛過去，不受影響）。
## 跳斬落點圈打到（落點圈碰到箱子的方塊）就碎：箱子消失、地上留一張碎箱一下子、噴木屑、播碎裂聲，
## 有出問號箱的模式（GameConfig.items_enabled）就在原地浮出一個問號箱（沿用 ItemBox）。
## 過 crate_respawn_time 秒長回來（原地沒人、沒問號箱、沒技能書才長，不然等到空出來）。
## 兩種畫風用同一套圖（tools/art/draw_flat_blocks.py）。位置由 Arena 擺（CRATE_CELLS）。

const GROUP := &"crates"
const TOP_TEXTURE_PATH := "props/crate_top.png"
const SIDE_TEXTURE_PATH := "props/crate_side.png"
const BROKEN_TEXTURE_PATH := "props/crate_broken.png"
const BOX_SHADER := preload("res://shaders/textured_box.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline_flat.gdshader")
const ITEM_BOX_SCENE := preload("res://scenes/items/ItemBox.tscn")

## 木箱多大（公尺）：比一格（約 1.22）小一圈。改了要一起改 tools/art/draw_flat_blocks.py 的 CRATE_M（貼圖照這個比例畫）。
const SIZE := Vector3(1.0, 0.9, 1.0)
## 碰撞體加高，確保擋得住（跟牆一樣）。
const COLLIDER_HEIGHT := 4.0
## 碎箱平貼在地上一張蓋多大（公尺，比箱子大一圈，碎板才放得下）、多高、留多久、最後淡掉花多久。
const DEBRIS_SIZE := 1.6
const DEBRIS_HEIGHT := 0.012
const DEBRIS_TIME := 1.2
const DEBRIS_FADE_TIME := 0.4
## 平塗畫風的碎箱不淡出：整張切成一邊幾格的亂數格，分幾階破洞到消失（同草叢火焦痕的做法）。
const DEBRIS_FLAT_NOISE_CELLS := 8
const DEBRIS_FLAT_STEPS := 5.0
## 平塗碎箱的材質：顏色與透明度照貼圖，每格一個 0～1 的亂數，比 hole 小的格子整格不畫。
const DEBRIS_FLAT_SHADER_CODE := "
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform float noise_cells = 8.0;
uniform float hole = 0.0;

void fragment() {
	vec2 cell = floor(UV * noise_cells);
	float noise = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	if (noise < hole) {
		discard;
	}
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb;
	ALPHA = tex.a;
}
"
## 碎裂聲：沿用命中音，音量小一點、音高低一點，聽起來像木頭裂開。
const SMASH_SOUND := &"hit"
const SMASH_VOLUME_DB := -3.0
const SMASH_PITCH := 0.75
## 長回來前要空出來的範圍：離箱子的方塊這麼近（公尺）有人、問號箱、技能書就先不長。
const RESPAWN_CLEAR_MARGIN := 0.3
## 原地不空，隔多久再看一次。
const RESPAWN_RETRY_INTERVAL := 0.5
## 長回來時從小長到大花多久。
const APPEAR_TIME := 0.25

var _cfg: GameConfig
var _visual: MeshInstance3D
var _shadow: MeshInstance3D
var _collider: CollisionShape3D
var _standing := true
var _respawn_left := 0.0
## 平塗碎箱的 shader，所有木箱共用一份（第一次打碎時才建）。
static var _debris_flat_shader: Shader


## 這個點（只看 XZ）附近 margin 公尺內有沒有立著的木箱（在箱子裡面也算）。
## 隨機挑點的地方（安全區挑點、AI 閒晃、出書、出問號箱、復活點）用它避開木箱。
static func blocks(tree: SceneTree, point: Vector3, margin: float) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		var crate := node as Crate
		if crate.is_standing() and crate.distance_to_point(point) < margin:
			return true
	return false


func _ready() -> void:
	_cfg = Cfg.data
	add_to_group(GROUP)
	collision_layer = SlimeCharacter.WALL_LAYER
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(SIZE.x, COLLIDER_HEIGHT, SIZE.z)
	_collider = CollisionShape3D.new()
	_collider.shape = shape
	_collider.position.y = SIZE.y * 0.5
	add_child(_collider)
	_build_visual()
	GameEvents.slash_landed.connect(_on_slash_landed)


func _process(delta: float) -> void:
	if _standing:
		return
	_respawn_left -= delta
	if _respawn_left > 0.0:
		return
	if not _spot_clear():
		_respawn_left = RESPAWN_RETRY_INTERVAL
		return
	_restore()


func is_standing() -> bool:
	return _standing


## 半邊寬（公尺，箱子是正方形）。
func half_extent() -> float:
	return SIZE.x * 0.5


## 這個點（只看 XZ）離箱子的方塊多遠；在箱子裡面是 0。
func distance_to_point(point: Vector3) -> float:
	var dx := maxf(absf(point.x - global_position.x) - half_extent(), 0.0)
	var dz := maxf(absf(point.z - global_position.z) - half_extent(), 0.0)
	return Vector2(dx, dz).length()


## 打碎：箱子消失、地上留碎箱、噴木屑、播碎裂聲，有出問號箱的模式就在原地浮出一個問號箱。
func smash() -> void:
	assert(_standing, "木箱已經碎了，不能再打碎一次")
	_standing = false
	_respawn_left = _cfg.crate_respawn_time
	# 落地結算是在角色的 _process 裡發的事件，碰撞留到這一幀結束再關，不在別人的移動途中改。
	_collider.set_deferred(&"disabled", true)
	_visual.visible = false
	_shadow.visible = false
	_spawn_debris()
	_spawn_chips()
	Sfx.play(SMASH_SOUND, SMASH_VOLUME_DB, SMASH_PITCH)
	# 突然死亡期間不出問號箱（打碎照樣碎）。
	# 搶果凍玩法掉的是果凍（JellySystem 聽 crate_smashed）。
	if _cfg.items_enabled() and not _cfg.jelly_mode and not SuddenDeath.is_on(get_tree()):
		var box := ITEM_BOX_SCENE.instantiate() as ItemBox
		box.setup(position)
		get_parent().add_child(box)


## 跳斬的落點圈碰到箱子就碎（攻擊圈半徑用這一下實際的，吃了「變大」會比較大）。
func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int) -> void:
	if not _standing:
		return
	if distance_to_point(center) > attacker.slash.cast_radius():
		return
	smash()
	GameEvents.crate_smashed.emit(attacker, global_position)


func _restore() -> void:
	_standing = true
	_collider.set_deferred(&"disabled", false)
	_visual.visible = true
	_shadow.visible = true
	_visual.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_visual, ^"scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 原地空不空：附近沒有活著的史萊姆、問號箱、技能書（長回來不會把人或東西關在箱子裡）。
func _spot_clear() -> bool:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if character.is_alive() and distance_to_point(character.global_position) < _cfg.body_radius + RESPAWN_CLEAR_MARGIN:
			return false
	for group in [ItemBox.GROUP, BookPickup.GROUP, JellyBit.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			if distance_to_point((node as Node3D).global_position) < RESPAWN_CLEAR_MARGIN:
				return false
	return true


func _build_visual() -> void:
	var material := ShaderMaterial.new()
	material.shader = BOX_SHADER
	material.set_shader_parameter(&"side_texture", Art.tex(SIDE_TEXTURE_PATH))
	material.set_shader_parameter(&"top_texture", Art.tex(TOP_TEXTURE_PATH))
	material.set_shader_parameter(&"box_size", SIZE)
	material.set_shader_parameter(&"side_tile", Vector2(SIZE.x, SIZE.y))
	material.set_shader_parameter(&"top_tile", Vector2(SIZE.x, SIZE.z))
	# 兩種畫風都照平塗算：頂面、正面照貼圖原色，朝畫面右邊的面暗一階（樣板的木箱）。
	material.set_shader_parameter(&"flat_style", true)
	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	outline_material.set_shader_parameter(&"box_mode", true)
	# 毒圈外的部分不畫（圈外要一片純深紅，木箱不能凸出來）：箱子本體與外框都裁。
	material.set_shader_parameter(&"zone_clip_on", true)
	outline_material.set_shader_parameter(&"zone_clip_on", true)
	material.next_pass = outline_material
	var mesh := BoxMesh.new()
	mesh.size = SIZE
	_visual = MeshInstance3D.new()
	_visual.name = "Box"
	_visual.mesh = mesh
	_visual.material_override = material
	_visual.position.y = SIZE.y * 0.5
	add_child(_visual)
	# 落影：跟角色同一個方向（畫面右下）。箱子碎掉時跟著藏。
	_shadow = DropShadow.create(SIZE.x * 0.62, SIZE.y * 0.7)
	add_child(_shadow)


## 碎箱：平貼在地上的一張圖，留一下子再消失。
## 平塗畫風（手繪特效風）不淡出，破洞一階一階變大到整張不見；卡通畫風照舊淡掉。
func _spawn_debris() -> void:
	if Art.is_flat():
		_spawn_flat_debris()
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = Art.tex(BROKEN_TEXTURE_PATH)
	ShaderKeeper.keep("unlit_alpha_two_sided", material)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(DEBRIS_SIZE, DEBRIS_SIZE)
	var debris := MeshInstance3D.new()
	debris.name = "Debris"
	debris.mesh = mesh
	debris.material_override = material
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris.position.y = DEBRIS_HEIGHT
	add_child(debris)
	var tween := debris.create_tween()
	tween.tween_interval(DEBRIS_TIME)
	tween.tween_property(material, ^"albedo_color:a", 0.0, DEBRIS_FADE_TIME)
	tween.tween_callback(debris.queue_free)


## 平塗畫風的碎箱：同一張圖，停 DEBRIS_TIME 後破洞分 DEBRIS_FLAT_STEPS 階變大（做法同草叢火的平塗焦痕）。
func _spawn_flat_debris() -> void:
	if _debris_flat_shader == null:
		_debris_flat_shader = Shader.new()
		_debris_flat_shader.code = DEBRIS_FLAT_SHADER_CODE
	var material := ShaderMaterial.new()
	material.shader = _debris_flat_shader
	material.set_shader_parameter(&"albedo_texture", Art.tex(BROKEN_TEXTURE_PATH))
	material.set_shader_parameter(&"noise_cells", float(DEBRIS_FLAT_NOISE_CELLS))
	material.set_shader_parameter(&"hole", 0.0)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(DEBRIS_SIZE, DEBRIS_SIZE)
	var debris := MeshInstance3D.new()
	debris.name = "Debris"
	debris.mesh = mesh
	debris.material_override = material
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris.position.y = DEBRIS_HEIGHT
	add_child(debris)
	var tween := debris.create_tween()
	tween.tween_interval(DEBRIS_TIME)
	# gone 從 0 走到 1，切成幾階再交給 shader：亂數比 hole 小的格子不畫。
	tween.tween_method(
		func(gone: float) -> void:
			material.set_shader_parameter(&"hole", floorf(gone * DEBRIS_FLAT_STEPS) / DEBRIS_FLAT_STEPS),
		0.0, 1.0, DEBRIS_FADE_TIME,
	)
	tween.tween_callback(debris.queue_free)


func _spawn_chips() -> void:
	var chips := ParticleBurst.Spec.new()
	chips.color = FlatPalette.WALL
	chips.amount = 10
	chips.lifetime = 0.55
	chips.speed_min = 3.5
	chips.speed_max = 7.0
	chips.direction = Vector3.UP
	chips.spread = 70.0
	chips.size = 0.2
	ParticleBurst.spawn(self, Vector3.UP * SIZE.y * 0.5, chips)
