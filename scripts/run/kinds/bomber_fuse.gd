extends SuddenDeathBomb
## 炸彈兵點著的引信：地上紅圈跟著他（被砸飛就跟著身體飛），桶子越閃越快，時間到就炸，誰都炸。
## 繼承突然死亡的炸彈，電腦躲炸彈、不往圈裡跳那一套就直接認得它；畫面、倒數、爆炸都自己來。

const FUSE_TIME := 0.8
const BLAST_RADIUS := 2.8
const BLAST_DAMAGE := 45
## 桶子一秒閃幾下：從點火到快炸。
const BLINK_FROM := 4.0
const BLINK_TO := 14.0
const SPARK_HEIGHT := 1.75

var bomber: EnemyKind
## 誰把他打倒的，炸到人算他的。
var credit: SlimeCharacter

var _blink := 0.0
var _barrel: MeshInstance3D
var _glow := StandardMaterial3D.new()


func _ready() -> void:
	_cfg = Cfg.data
	radius = BLAST_RADIUS
	add_to_group(GROUP)
	_ring = GroundRing.new()
	_ring.position.y = WARNING_HEIGHT
	_ring.material.render_priority = WARNING_PRIORITY + 1
	_ring.set_radius(radius)
	_ring.set_colors(FlatPalette.WARN_RED, Color(FlatPalette.WARN_RED, WARNING_FILL_ALPHA))
	_ring.set_ring_width(WARNING_RING_WIDTH * 0.8)
	_ring.set_fill_ratio(0.0)
	add_child(_ring)
	var spark := SpriteVfx.make(FLAT_SPARK_VFX, FLAT_SPARK_WIDTH)
	if spark != null:
		spark.loops = true
		spark.position.y = SPARK_HEIGHT
		_spark = spark
		add_child(_spark)
	_barrel = bomber.call(&"barrel_mesh")
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_follow()
	Sfx.play(&"whoosh", -4.0, 1.6)


func _process(delta: float) -> void:
	if _exploded:
		return
	_age += delta
	_follow()
	var progress := warning_progress()
	_ring.set_fill_ratio(progress)
	_blink += delta * lerpf(BLINK_FROM, BLINK_TO, progress)
	var lit := fmod(_blink, 1.0) < 0.5
	_ring.set_opacity(1.0 if lit else 0.7)
	if is_instance_valid(_barrel):
		_glow.albedo_color = Color(FlatPalette.CREAM, 0.9) if lit else Color(FlatPalette.WARN_RED, 0.55)
		_barrel.material_overlay = _glow
	if _age >= FUSE_TIME:
		_explode()


func warning_progress() -> float:
	return clampf(_age / FUSE_TIME, 0.0, 1.0)


## 不炸了，收掉。
func put_out() -> void:
	_exploded = true
	if is_instance_valid(_barrel):
		_barrel.material_overlay = null
	queue_free()


func _follow() -> void:
	var character := bomber.character
	var at := character.global_position if character.is_alive() else character.visual.body_point()
	global_position = ArenaBounds.clamp_point(Vector3(at.x, 0.0, at.z), 0.0)
	if _spark != null:
		_spark.position.y = SPARK_HEIGHT + character.visual_height if character.is_alive() else 0.8


func _explode() -> void:
	var center := global_position
	put_out()
	if is_instance_valid(_barrel):
		_barrel.visible = false
	var gm := get_parent() as GameManager
	if gm != null:
		gm.sudden_death.play_blast(center, radius)
	# 這一場已經分出勝負：只剩畫面，不能再把贏的人炸倒。
	if gm != null and not gm.match_manager.is_running():
		return
	var character := bomber.character
	# 還站著就先看是不是剛被人打飛過來的，是就算那個人的。
	var by := credit if credit != null else character.ring_out_killer()
	DamageSystem.blast(get_tree(), center, radius, BLAST_DAMAGE, _cfg.bomb_knockback_distance, by if by != null else character, true)
	if not character.is_alive():
		return
	# 自己一定炸倒。
	if by != null:
		character.receive_hit(by, character.health.max_hp, -character.facing)
	else:
		character.take_bomb_hit(character.health.max_hp, -character.facing)
