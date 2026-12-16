class_name GrassPatch
extends Node3D
## 草叢：地上一塊深綠的圓，上面長著一根根尖尖的草。站在裡面的人會隱身（規則在 StealthSystem）。
## 被跳斬砸到會壓平一陣子，這段時間藏不了人，之後自己長回來。
## 半徑與長回來的時間在 GameConfig 的「草叢」。

const TOON_SHADER := preload("res://shaders/toon.gdshader")

const BLADE_COUNT := 20
const BLADE_COLORS: Array[Color] = [
	Color(0.3, 0.7, 0.3), Color(0.2, 0.55, 0.26), Color(0.45, 0.78, 0.32),
]
const BASE_COLOR := Color(0.13, 0.36, 0.19)
const BASE_ALPHA := 0.9
## 底下那塊圓的高度：比安全區染色、影子、其他地面標記都低。
const BASE_HEIGHT := 0.015
## 草散佈到半徑的幾成（太靠邊會長到圓外面）。
const BLADE_SPREAD_RATIO := 0.86
const BLADE_HEIGHT_MIN := 0.55
const BLADE_HEIGHT_MAX := 0.95
const BLADE_WIDTH_MIN := 0.16
const BLADE_WIDTH_MAX := 0.24
## 每根草隨機歪多少（弧度）。
const BLADE_TILT := 0.22
## 向日葵種子排列用的黃金角（弧度），照這個角度一根根往外繞會散得很平均。
const GOLDEN_ANGLE := 2.39996
## 被壓平時草的高度縮到幾成、顏色暗到幾成。
const FLAT_HEIGHT_SCALE := 0.12
const FLAT_DARKEN := 0.5
const REGROW_TWEEN_TIME := 0.4
const SCRAP_COLOR := Color(0.4, 0.75, 0.32)

var _cfg: GameConfig
var _base: GroundRing
var _blades: Node3D
var _blade_materials: Array[ShaderMaterial] = []
var _flattened := false
var _regrow_left := 0.0
var _regrow_tween: Tween


func _ready() -> void:
	_cfg = Cfg.data
	_build_base()
	_build_blades()
	_apply_brightness(1.0)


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
	_apply_brightness(FLAT_DARKEN)
	_spawn_scraps()


func _regrow() -> void:
	_flattened = false
	_apply_brightness(1.0)
	_regrow_tween = create_tween()
	_regrow_tween.tween_property(_blades, ^"scale", Vector3.ONE, REGROW_TWEEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 整叢草的明暗（1 = 原色）。壓平時調暗，一眼看得出這叢現在藏不了人。
func _apply_brightness(brightness: float) -> void:
	var base_color := BASE_COLOR * brightness
	_base.set_colors(Color(base_color, 0.0), Color(base_color, BASE_ALPHA))
	for i in _blade_materials.size():
		_blade_materials[i].set_shader_parameter(&"albedo", BLADE_COLORS[i] * brightness)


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
	_base = GroundRing.new()
	_base.name = "Base"
	_base.position.y = BASE_HEIGHT
	_base.set_radius(_cfg.grass_radius)
	_base.set_ring_width(0.0)
	# 比安全區的染色還早畫，圈外的草叢才會跟地板一起被染到。
	_base.material.render_priority = -2
	add_child(_base)


func _build_blades() -> void:
	_blades = Node3D.new()
	_blades.name = "Blades"
	add_child(_blades)
	for i in BLADE_COLORS.size():
		var material := ShaderMaterial.new()
		material.shader = TOON_SHADER
		_blade_materials.append(material)

	# 用自己的位置當亂數種子：每次開場草都長得一樣，五叢彼此又不一樣。
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	var reach := _cfg.grass_radius * BLADE_SPREAD_RATIO
	for i in BLADE_COUNT:
		var from_center := sqrt((i + 0.5) / BLADE_COUNT) * reach
		var angle := i * GOLDEN_ANGLE + rng.randf_range(-0.35, 0.35)
		var height := rng.randf_range(BLADE_HEIGHT_MIN, BLADE_HEIGHT_MAX)
		# 低面數的尖錐：四或五個邊、頂端收成一點。
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = rng.randf_range(BLADE_WIDTH_MIN, BLADE_WIDTH_MAX)
		mesh.height = height
		mesh.radial_segments = 4 + i % 2
		mesh.rings = 1
		var blade := MeshInstance3D.new()
		blade.name = "Blade"
		blade.mesh = mesh
		blade.material_override = _blade_materials[i % _blade_materials.size()]
		blade.position = Vector3(cos(angle) * from_center, height * 0.5, sin(angle) * from_center)
		blade.rotation = Vector3(
			rng.randf_range(-BLADE_TILT, BLADE_TILT), rng.randf() * TAU, rng.randf_range(-BLADE_TILT, BLADE_TILT)
		)
		_blades.add_child(blade)
