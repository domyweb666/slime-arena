class_name SuddenDeathBomb
extends Node3D
## 突然死亡的一顆炸彈（SuddenDeath 丟的）：地上先畫紅色預告圈（裡面的紅色從圓心慢慢蓋滿），
## 最後一小段炸彈從天上掉下來，預告時間到就在圈心爆炸。
## 圈裡站在地上的人被炸飛＋扣血（血只剩 1，等於死），不算任何人的擊殺；人在空中（跳斬、被擊飛）炸不到。
## 時間跟一般 _process 的 delta 走（慢動作時一起變慢）。兩種畫風共用（不靠貼圖，顏色用平塗色票）。

const GROUP := &"sudden_death_bombs"
## 預告圈離地多高、畫在誰上面（落點圈是 2）。
const WARNING_HEIGHT := 0.075
const WARNING_PRIORITY := 2
## 預告圈：外圈線寬（占半徑）、裡面紅色最濃多少、外圈一閃一閃多快（每秒幾下）。底下多墊一圈深色描邊（寬多少公尺）。
const WARNING_RING_WIDTH := 0.1
const WARNING_FILL_ALPHA := 0.38
const WARNING_BLINK_SPEED := 5.0
const WARNING_INK_WIDTH := 0.08
## 炸彈本體：半徑、上面亮點、引信、火花（公尺）。
const BOMB_RADIUS := 0.45
const FUSE_SIZE := Vector3(0.1, 0.22, 0.1)
const SPARK_RADIUS := 0.12
## 爆炸：碎屑幾顆、煙多寬、火光多寬（公尺），音效。
const BLAST_CHIPS := 22
const BLAST_SMOKE_WIDTH := 4.0
const BLAST_FLASH_WIDTH := 3.6
const BLAST_SOUND := &"heavy_hit"
const BLAST_BASS_SOUND := &"land"
## 平塗（手繪特效風）：引信火花換成手繪序列圖（循環），一格畫布多寬（公尺）；預告圈一亮一暗用兩階，不漸變。
const FLAT_SPARK_VFX := "fuse-spark"
const FLAT_SPARK_WIDTH := 0.7

var radius := 1.8
var _cfg: GameConfig
var _owner_node: SuddenDeath
var _age := 0.0
var _exploded := false
var _ink: GroundRing
var _ring: GroundRing
var _bomb: Node3D
var _spark: MeshInstance3D
var _whoosh_played := false


## 在 parent 底下放一顆，at 是地上的落點。
static func spawn(parent: SuddenDeath, at: Vector3) -> SuddenDeathBomb:
	var bomb := SuddenDeathBomb.new()
	bomb.name = "Bomb"
	bomb._owner_node = parent
	bomb.position = Vector3(at.x, 0.0, at.z)
	parent.add_child(bomb)
	return bomb


## 這個點（只看 XZ）在不在某顆還沒爆的炸彈的危險範圍裡（預告圈半徑 + margin）；在就回傳那顆，不在回傳 null。
## AI 躲炸彈用。
static func danger_at(tree: SceneTree, point: Vector3, margin: float) -> SuddenDeathBomb:
	for node in tree.get_nodes_in_group(GROUP):
		var bomb := node as SuddenDeathBomb
		if bomb._exploded or bomb.is_queued_for_deletion():
			continue
		var offset := point - bomb.global_position
		offset.y = 0.0
		if offset.length() < bomb.radius + margin:
			return bomb
	return null


func _ready() -> void:
	assert(_owner_node != null, "SuddenDeathBomb 要用 SuddenDeathBomb.spawn() 生出來")
	_cfg = Cfg.data
	assert(_cfg.bomb_warning_time > 0.0 and _cfg.bomb_fall_time > 0.0, "炸彈的預告與掉落時間要大於 0")
	radius = _cfg.bomb_radius
	add_to_group(GROUP)
	_build()


func _process(delta: float) -> void:
	if _exploded:
		return
	_age += delta
	var warning := _cfg.bomb_warning_time
	var progress := clampf(_age / warning, 0.0, 1.0)
	_ring.set_fill_ratio(progress)
	var blink := 0.5 + 0.5 * sin(_age * TAU * WARNING_BLINK_SPEED)
	if Art.is_flat():
		blink = roundf(blink)
	_ring.set_opacity(lerpf(0.65, 1.0, blink))
	_ink.set_opacity(lerpf(0.65, 1.0, blink))

	# 最後 bomb_fall_time 秒炸彈從天上掉下來（越掉越快）。
	var fall_start := maxf(warning - _cfg.bomb_fall_time, 0.0)
	if _age >= fall_start:
		if not _whoosh_played:
			_whoosh_played = true
			Sfx.play(&"whoosh", -6.0, 0.8)
		var fall := clampf((_age - fall_start) / _cfg.bomb_fall_time, 0.0, 1.0)
		_bomb.visible = true
		_bomb.position.y = BOMB_RADIUS + _cfg.bomb_drop_height * (1.0 - fall * fall)
		# 平塗的火花是一直在換格的手繪圖，不用再閃。
		_spark.visible = Art.is_flat() or fmod(_age * 20.0, 1.0) < 0.6
	if _age >= warning:
		_explode()


## 還沒爆（AI 躲、測試看）。
func is_pending() -> bool:
	return not _exploded


## 預告了幾成（0～1）。
func warning_progress() -> float:
	return clampf(_age / _cfg.bomb_warning_time, 0.0, 1.0)


## 爆炸：炸圈裡站在地上的人，播火光、煙、碎屑、震波與聲音，自己消失。
func _explode() -> void:
	_exploded = true
	var center := global_position
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or not character.is_grounded():
			continue
		# 身體有擦到圈就算。
		if character.flat_distance_to(center) > radius + character.current_body_radius():
			continue
		var away := character.global_position - center
		away.y = 0.0
		if away.length() < 0.05:
			away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
		character.take_bomb_hit(_cfg.bomb_damage, away.normalized())
	_owner_node.play_blast(center, radius)
	queue_free()


func _build() -> void:
	_ink = GroundRing.new()
	_ink.name = "WarningInk"
	_ink.position.y = WARNING_HEIGHT - 0.002
	_ink.material.render_priority = WARNING_PRIORITY
	_ink.set_radius(radius + WARNING_INK_WIDTH)
	_ink.set_colors(FlatPalette.INK, Color(0, 0, 0, 0))
	_ink.set_ring_width((WARNING_RING_WIDTH * radius + WARNING_INK_WIDTH * 2.0) / (radius + WARNING_INK_WIDTH))
	add_child(_ink)

	_ring = GroundRing.new()
	_ring.name = "WarningRing"
	_ring.position.y = WARNING_HEIGHT
	_ring.material.render_priority = WARNING_PRIORITY + 1
	_ring.set_radius(radius)
	_ring.set_colors(FlatPalette.WARN_RED, Color(FlatPalette.WARN_RED, WARNING_FILL_ALPHA))
	_ring.set_ring_width(WARNING_RING_WIDTH)
	_ring.set_fill_ratio(0.0)
	add_child(_ring)
	if Art.is_flat():
		# 平塗：圈線自己會壓暗底下的地，深色描邊藏起來。
		_ink.visible = false

	# 炸彈：敲出來的鐵球（邊緣燒紅）＋頂上的引信與火花。掉下來之前藏著。
	_bomb = Node3D.new()
	_bomb.name = "BombBody"
	_bomb.visible = false
	add_child(_bomb)
	var ball := _sphere(BOMB_RADIUS, FlatPalette.INK, Vector3.ZERO)
	var iron := ShaderMaterial.new()
	iron.shader = preload("res://shaders/style2/hero_prop.gdshader")
	iron.set_shader_parameter(&"albedo", Color("20222e"))
	iron.set_shader_parameter(&"gloss", 0.7)
	iron.set_shader_parameter(&"heat", 0.22)
	ball.material_override = iron
	_bomb.add_child(ball)
	var fuse := MeshInstance3D.new()
	var fuse_mesh := BoxMesh.new()
	fuse_mesh.size = FUSE_SIZE
	fuse_mesh.material = _flat_material(FlatPalette.WALL)
	fuse.mesh = fuse_mesh
	fuse.position = Vector3(0.0, BOMB_RADIUS + FUSE_SIZE.y * 0.4, 0.0)
	fuse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bomb.add_child(fuse)
	_spark = _sphere(SPARK_RADIUS, FlatPalette.AMBER, Vector3(0.0, BOMB_RADIUS + FUSE_SIZE.y + 0.05, 0.0))
	if Art.is_flat():
		var flat_spark := SpriteVfx.make(FLAT_SPARK_VFX, FLAT_SPARK_WIDTH)
		if flat_spark != null:
			flat_spark.loops = true
			flat_spark.position = _spark.position
			_spark = flat_spark
	_bomb.add_child(_spark)


func _sphere(sphere_radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = sphere_radius
	mesh.height = sphere_radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = _flat_material(color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	ShaderKeeper.keep("unlit_plain", material)
	return material
