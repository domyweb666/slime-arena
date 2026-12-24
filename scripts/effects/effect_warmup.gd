class_name EffectWarmup
extends Node3D
## 開場先把對戰中會冒出來的特效全部生一次：圖先讀好、著色器先編好，打到一半才不會第一次出現就卡一下。
## 做的事都在換場景的那一刻，東西縮到看不見、幾幀後自己收掉。GameManager 開場加一個就好。

## 對戰中會播的特效（assets/vfx、assets/flat/vfx 底下的資料夾名）。
const COMMON_SHEETS: Array[String] = [
	"dust-puff", "shockwave-ring", "hit-spark", "crit-hit", "death-poof", "respawn-shimmer", "star-burst-pickup",
]
## 只有平塗畫風才有的。
const FLAT_SHEETS: Array[String] = [
	"slam-burst", "kill-burst", "bomb-blast", "fire-flame", "fire-smoke", "fuse-spark", "orb-halo",
	"halo-amber", "halo-red", "ring-amber", "ring-cream", "ring-red",
	"wind-streak-a", "wind-streak-b", "wind-streak-c",
]
## 對戰中途才會出現的東西（地洞、強風、書、問號箱、必殺球、出局的影子）用的著色器。
const SHADERS: Array[Shader] = [
	preload("res://shaders/stage_pit.gdshader"),
	preload("res://shaders/wind_streak.gdshader"),
	preload("res://shaders/toon.gdshader"),
	preload("res://shaders/outline.gdshader"),
	preload("res://shaders/outline_flat.gdshader"),
	preload("res://shaders/textured_box.gdshader"),
	preload("res://shaders/finisher_orb.gdshader"),
	preload("res://shaders/finisher_halo.gdshader"),
	preload("res://shaders/slime_ghost.gdshader"),
	preload("res://shaders/ring.gdshader"),
	preload("res://shaders/slime_accessory.gdshader"),
]
const FACES: Array[String] = ["normal", "aim", "hurt", "dead"]
## 縮到這麼小（看不見），畫幾幀就收掉。
const TINY := 0.001
const LIVE_FRAMES := 4

var _frames_left := LIVE_FRAMES


func _ready() -> void:
	name = "EffectWarmup"
	for face in FACES:
		Art.tex("characters/face_%s.png" % face)
	for type in SkillBook.all_types():
		SkillBook.icon(type)
	for type: PowerItem.Type in PowerItem.Type.values():
		PowerItem.icon(type)
	var sheets := COMMON_SHEETS.duplicate()
	if Art.is_flat():
		sheets.append_array(FLAT_SHEETS)
	for sheet in sheets:
		for facing: SpriteVfx.Facing in SpriteVfx.Facing.values():
			var vfx := SpriteVfx.make(sheet, 1.0, facing)
			if vfx == null:
				continue
			vfx.lift_above_ground = false
			_add_tiny(vfx)
	var shaders := SHADERS.duplicate()
	var look := LookFx.current()
	if look != null:
		look.warmup_props()
		shaders.append_array(LookFx.warmup_shaders())
		shaders.append_array(LookSlime.warmup_shaders())
		shaders.append_array(LookArena.warmup_shaders())
	for shader: Shader in shaders:
		var material := ShaderMaterial.new()
		material.shader = shader
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.material_override = material
		_add_tiny(box)
	var chips := ParticleBurst.Spec.new()
	chips.amount = 1
	chips.size = TINY
	chips.lifetime = 0.1
	ParticleBurst.spawn(self, Vector3.ZERO, chips)


func _process(_delta: float) -> void:
	_frames_left -= 1
	if _frames_left <= 0:
		queue_free()


func _add_tiny(node: Node3D) -> void:
	add_child(node)
	node.scale = Vector3.ONE * TINY
