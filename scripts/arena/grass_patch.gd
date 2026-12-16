class_name GrassPatch
extends Node3D
## 草叢：地上一塊圓形草皮，上面長著一撮撮草（側面畫的貼圖，左右永遠轉向鏡頭）。站在裡面的人會隱身（規則在 StealthSystem）。
## 被跳斬砸到會壓平一陣子，這段時間藏不了人，之後自己長回來。
## 半徑與長回來的時間在 GameConfig 的「草叢」。

## 一撮草的側面圖（512x512，草的底部貼著圖片下緣、左右置中）：1 矮寬、2 高瘦、3 中等。
const TUFT_TEXTURES: Array[Texture2D] = [
	preload("res://assets/env/grass_tuft_1.png"),
	preload("res://assets/env/grass_tuft_2.png"),
	preload("res://assets/env/grass_tuft_3.png"),
]
## 從上往下看的圓形草皮（圓的直徑約等於圖寬，圓外透明）。
const BASE_TEXTURE := preload("res://assets/env/grass_base.png")
## 壓平後的草皮：一樣的圓，但被踩扁、顏色較暗。
const FLAT_TEXTURE := preload("res://assets/env/grass_flat.png")

const TUFT_COUNT := 8
## 每撮草在世界裡的寬度（公尺）。貼圖是正方形，高度一樣。
const TUFT_WIDTH_MIN := 1.4
const TUFT_WIDTH_MAX := 2.0
## 草撮比底下的草皮亮一點，站起來的草才看得出來（2026-12-17 截圖看太混）。
const TUFT_BRIGHTNESS := 1.3
## 草皮比半徑大一點：圖片邊緣是柔邊，放大一點看起來才剛好蓋滿。
const BASE_SIZE_RATIO := 1.08
## 底下那塊圓的高度：比安全區染色、影子、其他地面標記都低。
const BASE_HEIGHT := 0.015
## 向日葵種子排列用的黃金角（弧度），照這個角度一撮撮往外繞會散得很平均。
const GOLDEN_ANGLE := 2.39996
## 被壓平時草的高度縮到幾成、顏色暗到幾成。
const FLAT_HEIGHT_SCALE := 0.12
const FLAT_DARKEN := 0.5
const REGROW_TWEEN_TIME := 0.4
const SCRAP_COLOR := Color(0.25, 0.6, 0.5)

var _cfg: GameConfig
var _base_material: StandardMaterial3D
var _blades: Node3D
var _tufts: Array[Sprite3D] = []
var _flattened := false
var _regrow_left := 0.0
var _regrow_tween: Tween


func _ready() -> void:
	_cfg = Cfg.data
	_build_base()
	_build_blades()
	_apply_look(false)


func _process(delta: float) -> void:
	if not _flattened:
		return
	_regrow_left -= delta
	if _regrow_left <= 0.0:
		_regrow()


## 這個點（只看 XZ）在不在這叢草的範圍內。
func contains(point: Vector3) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	return offset.length() <= _cfg.grass_radius


## 現在藏不藏得了人（被壓平的期間藏不了）。
func conceals() -> bool:
	return not _flattened


## 被跳斬砸到：草瞬間壓扁變暗、噴幾片碎草，過一陣子自己長回來。已經壓平時再砸會重新計時。
func flatten() -> void:
	_flattened = true
	_regrow_left = _cfg.grass_regrow_time
	if _regrow_tween != null:
		_regrow_tween.kill()
	_blades.scale = Vector3(1.0, FLAT_HEIGHT_SCALE, 1.0)
	_apply_look(true)
	_spawn_scraps()


func _regrow() -> void:
	_flattened = false
	_apply_look(false)
	_regrow_tween = create_tween()
	_regrow_tween.tween_property(_blades, ^"scale", Vector3.ONE, REGROW_TWEEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 壓平時草皮換成踩扁的那張、每撮草調暗，一眼看得出這叢現在藏不了人；長回來再換回去。
func _apply_look(flat: bool) -> void:
	_base_material.albedo_texture = FLAT_TEXTURE if flat else BASE_TEXTURE
	var shade := TUFT_BRIGHTNESS * (FLAT_DARKEN if flat else 1.0)
	for tuft in _tufts:
		tuft.modulate = Color(shade, shade, shade)


func _spawn_scraps() -> void:
	var scraps := ParticleBurst.Spec.new()
	scraps.color = SCRAP_COLOR
	scraps.amount = 10
	scraps.lifetime = 0.5
	scraps.speed_min = 3.0
	scraps.speed_max = 6.5
	scraps.direction = Vector3.UP
	scraps.spread = 65.0
	scraps.size = 0.18
	ParticleBurst.spawn(self, Vector3.UP * 0.2, scraps)


func _build_base() -> void:
	_base_material = StandardMaterial3D.new()
	_base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_base_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_base_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# 比安全區的染色還早畫，圈外的草叢才會跟地板一起被染到。
	_base_material.render_priority = -2
	var side := _cfg.grass_radius * 2.0 * BASE_SIZE_RATIO
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(side, side)
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = mesh
	base.material_override = _base_material
	base.position.y = BASE_HEIGHT
	add_child(base)


func _build_blades() -> void:
	_blades = Node3D.new()
	_blades.name = "Blades"
	add_child(_blades)

	# 用自己的位置當亂數種子：每次開場草都長得一樣，五叢彼此又不一樣。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	for i in TUFT_COUNT:
		var texture := TUFT_TEXTURES[rng.randi() % TUFT_TEXTURES.size()]
		var width := rng.randf_range(TUFT_WIDTH_MIN, TUFT_WIDTH_MAX)
		# 圖片左右各一半寬要留在圓裡面，所以越寬的那撮能離中心越近。
		var reach := maxf(_cfg.grass_radius - width * 0.5, 0.0)
		var from_center := sqrt((i + 0.5) / TUFT_COUNT) * reach
		var angle := i * GOLDEN_ANGLE + rng.randf_range(-0.35, 0.35)
		var tuft := Sprite3D.new()
		tuft.name = "Tuft"
		tuft.texture = texture
		tuft.pixel_size = width / texture.get_width()
		# 只繞直立軸轉向鏡頭，草不會往後倒。
		tuft.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		# 半透明的邊直接切掉，不用排前後順序，疊在一起也不會亂。
		tuft.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		tuft.shaded = false
		tuft.flip_h = rng.randf() < 0.5
		# 圖片往上挪半張高：節點放在地面上，草的底部剛好貼地。
		tuft.centered = true
		tuft.offset = Vector2(0.0, texture.get_height() * 0.5)
		tuft.position = Vector3(cos(angle) * from_center, 0.0, sin(angle) * from_center)
		_blades.add_child(tuft)
		_tufts.append(tuft)
