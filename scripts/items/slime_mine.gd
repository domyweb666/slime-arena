class_name SlimeMine
extends Node3D
## 黏液地雷：一灘貼在地上的綠色黏液，腳下一圈表示踩到的範圍。
## 放的人以外、站在地上的人踩進圈裡就被黏住（定身，沿用角色的眩暈），地雷跟著消失。
## 沒人踩的話放 mine_lifetime 秒後自己消失。數值在 GameConfig 的「道具」。

const GROUP := &"slime_mines"
const TOON_SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const MINE_COLOR := Color(0.45, 1.0, 0.35)
const RING_HEIGHT := 0.04
## 黏液本體：壓扁的球，半徑占判定半徑的比例、高度。
const BLOB_RADIUS_RATIO := 0.55
const BLOB_HEIGHT := 0.22
## 黏液上下呼吸的速度與幅度（看得出它是活的）。
const PULSE_SPEED := 5.0
const PULSE_AMOUNT := 0.12
## 最後幾秒開始閃，提醒快消失了。
const FADE_WARNING_TIME := 2.0
const APPEAR_TIME := 0.2

var placer: SlimeCharacter

var _cfg: GameConfig
var _blob: MeshInstance3D
var _ring: GroundRing
var _life_left := 0.0
var _clock := 0.0
var _triggered := false


## 加進場景前呼叫：誰放的、放在哪裡。
func setup(placed_by: SlimeCharacter, point: Vector3) -> void:
	placer = placed_by
	position = Vector3(point.x, 0.0, point.z)


func _ready() -> void:
	assert(placer != null, "SlimeMine 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	add_to_group(GROUP)
	_life_left = _cfg.mine_lifetime
	_build()
	_blob.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_blob, ^"scale", Vector3.ONE, APPEAR_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _triggered:
		return
	_clock += delta
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()
		return
	var pulse := 1.0 + sin(_clock * PULSE_SPEED) * PULSE_AMOUNT
	_blob.position.y = BLOB_HEIGHT * 0.5 * pulse
	# 快消失時一閃一閃。
	visible = _life_left > FADE_WARNING_TIME or fmod(_clock, 0.25) < 0.17
	var victim := _find_victim()
	if victim == null:
		return
	_triggered = true
	victim.apply_stun(_cfg.mine_root_time)
	GameEvents.mine_triggered.emit(victim, placer, global_position)
	queue_free()


## 圈裡第一個會被黏住的人：不是放的人、活著、站在地上、不在復活無敵。
func _find_victim() -> SlimeCharacter:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if character == placer or not character.is_alive() or character.is_invulnerable():
			continue
		if not character.is_grounded():
			continue
		if character.flat_distance_to(global_position) < _cfg.mine_trigger_radius:
			return character
	return null


func _build() -> void:
	_ring = GroundRing.new()
	_ring.name = "Ring"
	_ring.position.y = RING_HEIGHT
	_ring.set_radius(_cfg.mine_trigger_radius)
	_ring.set_ring_width(0.12)
	_ring.set_dashes(12.0)
	_ring.set_colors(Color(MINE_COLOR, 0.9), Color(MINE_COLOR, 0.25))
	add_child(_ring)

	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	outline_material.set_shader_parameter(&"thickness", 0.03)
	var material := ShaderMaterial.new()
	material.shader = TOON_SHADER
	material.set_shader_parameter(&"albedo", MINE_COLOR)
	material.next_pass = outline_material
	var radius := _cfg.mine_trigger_radius * BLOB_RADIUS_RATIO
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = BLOB_HEIGHT
	sphere.radial_segments = 16
	sphere.rings = 6
	_blob = MeshInstance3D.new()
	_blob.name = "Blob"
	_blob.mesh = sphere
	_blob.material_override = material
	_blob.position.y = BLOB_HEIGHT * 0.5
	add_child(_blob)
