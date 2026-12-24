class_name StagePit
extends StaticBody3D
## 場地事件「地板塌陷」的一格坑（StageEvents 擺在場地格子上、給時間，自己照時間走完再消失）：
## 裂開（閃琥珀／紅警告、裂縫越長越長）→ 坑（深色的洞，擋路）→ 長回來（洞從四邊往中間收）→ 自己消失。
## 坑的碰撞層是 LAYER（不是牆的那層）：StageEvents 只讓走路、暈眩中的史萊姆撞得到它，
## 被擊飛、跳斬照樣會飛進坑裡，掉坑的判定在 StageEvents（掉進去直接死）。
## 外觀有兩種：
##  - 場地有地板磚（平塗舊場景，Arena.has_floor_tiles()）：直接動那一格的地板磚（多米 2026-12-19：整格抽掉）。
##    裂開時磚本身搖晃、閃暗紅、長裂縫；變成坑時磚往下掉，露出洞壁與洞底；長回來時磚從下面升回來。
##  - 其他畫風／場景：疊在地板上的一張圖（shaders/stage_pit.gdshader，顏色用 FlatPalette）。
## 兩種只差在畫面：擋路、掉坑的範圍與時間都一樣。

enum State { CRACKING, OPEN, CLOSING }

## 坑的碰撞層（第 3 層）。牆是 SlimeCharacter.WALL_LAYER（第 1 層）、史萊姆是第 2 層。
const LAYER := 4
const SHADER := preload("res://shaders/stage_pit.gdshader")
## 平面離地多高：蓋在安全區染色（0.025）之上、落點圈與腳下圈之下。
const HEIGHT := 0.035
## 碰撞體加高，確保擋得住（跟牆一樣）。
const COLLIDER_HEIGHT := 4.0
## 長回來時洞收起來花多久。
const CLOSE_TIME := 0.5
## 警告閃爍：剛裂開時每秒閃幾下、快塌時每秒閃幾下。
const FLASH_RATE_START := 2.5
const FLASH_RATE_END := 7.0
## 坑的深色與遠側內壁的顏色（描邊色再壓暗、陶土色壓暗）。
const HOLE_COLOR := Color("140D10")
const WALL_COLOR := Color("4E3431")
## 塌下去那一下噴的地板碎塊。
const CHUNK_COLOR := Color("4E3431")
## 地板磚版：磚掉下去花多久（只是畫面；擋路與掉坑照舊在變成坑的那一刻就生效）。
const TILE_DROP_TIME := 0.3
## 地板磚版：裂開警告時磚面在這兩個顏色之間閃（偏暗的磚縫色 ↔ 警告紅），各染幾成；變成坑後掉下去的磚染暗。
const TILE_WARN_DARK := Color("71413b")
const TILE_WARN_RED := Color("b4202a")
const TILE_WARN_DARK_MIX := 0.6
const TILE_WARN_RED_MIX := 0.7
## 地板磚版：剛裂開時搖幾成（之後越搖越兇，快塌時搖到十成）。
const TILE_SHAKE_START := 0.35
## 手繪風（平塗畫風）：裂縫分幾次跳著長到底、長回來時（洞縮起來／磚升回來）分幾階走完、地板磚掉下去分幾階。
const SKETCH_CRACK_STEPS := 4
const SKETCH_CLOSE_STEPS := 5
const SKETCH_DROP_STEPS := 4

var state := State.CRACKING

var _size := 1.0
var _crack_time := 2.0
var _open_time := 10.0
var _time := 0.0
var _flash_phase := 0.0
var _material: ShaderMaterial
var _collider: CollisionShape3D
## 地板磚版：場地與這個坑在哪一格。沒給（或場地沒有地板磚）就用疊圖版。
var _arena: Arena
var _cell := Vector2i(-1, -1)
var _uses_tile := false
## 要不要畫成手繪風（平塗畫風才要，疊圖版、地板磚版都看它）：警告色硬切、裂縫與洞（或磚）一階一階跳。
var _sketch := false
## 這個整體風格的顏色（原本的風格就是上面那幾個常數）。
var _look: LookArena


## 加進場景前呼叫：一格多寬、裂開幾秒、坑留幾秒；arena 與 cell 是這個坑在哪個場地的哪一格（有地板磚的場地用來動那塊磚）。
func setup(cell_size: float, crack_time: float, open_time: float, arena: Arena = null, cell := Vector2i(-1, -1)) -> void:
	assert(cell_size > 0.0, "坑的格寬要大於 0：%.2f" % cell_size)
	assert(crack_time >= 0.0 and open_time > 0.0, "坑的時間不合法：裂開 %.2f、留 %.2f" % [crack_time, open_time])
	_size = cell_size
	_crack_time = crack_time
	_open_time = open_time
	_arena = arena
	_cell = cell


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(_size, COLLIDER_HEIGHT, _size)
	_collider = CollisionShape3D.new()
	_collider.shape = shape
	_collider.position.y = COLLIDER_HEIGHT * 0.5
	add_child(_collider)

	_sketch = Art.is_flat()
	_look = LookArena.current()
	_uses_tile = _arena != null and _arena.has_floor_tiles()
	if _uses_tile:
		_apply_look()
		return
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"warn_a", FlatPalette.AMBER)
	_material.set_shader_parameter(&"warn_b", FlatPalette.CRIMSON)
	_material.set_shader_parameter(&"ink", FlatPalette.INK)
	_material.set_shader_parameter(&"hole_color", HOLE_COLOR)
	_material.set_shader_parameter(&"wall_color", WALL_COLOR)
	_material.set_shader_parameter(&"seed", randf() * TAU)
	_material.set_shader_parameter(&"sketch", _sketch)
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(_size, _size)
	var visual := MeshInstance3D.new()
	visual.name = "PitVisual"
	visual.mesh = mesh
	visual.material_override = _material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.position.y = HEIGHT
	add_child(visual)
	_apply_look()


func _process(delta: float) -> void:
	_time += delta
	match state:
		State.CRACKING:
			var ratio := clampf(_time / maxf(_crack_time, 0.001), 0.0, 1.0)
			_flash_phase += delta * lerpf(FLASH_RATE_START, FLASH_RATE_END, ratio) * TAU
			if _time >= _crack_time:
				_open()
		State.OPEN:
			if _time >= _crack_time + _open_time:
				_close()
		State.CLOSING:
			if _time >= _crack_time + _open_time + CLOSE_TIME:
				queue_free()
				return
	_apply_look()


## 現在是坑（擋路、掉得進去）。
func is_open() -> bool:
	return state == State.OPEN


## 現在算不算危險區：裂開中、坑都算；長回來中不算。
func is_hazard() -> bool:
	return state != State.CLOSING and not is_queued_for_deletion()


func half_extent() -> float:
	return _size * 0.5


## 這個點（只看 XZ）在不在這格裡。
func contains(point: Vector3) -> bool:
	return absf(point.x - global_position.x) <= half_extent() and absf(point.z - global_position.z) <= half_extent()


## 這個點（只看 XZ）離這格多遠；在格子裡是 0。
func distance_to_point(point: Vector3) -> float:
	var dx := maxf(absf(point.x - global_position.x) - half_extent(), 0.0)
	var dz := maxf(absf(point.z - global_position.z) - half_extent(), 0.0)
	return Vector2(dx, dz).length()


## 馬上收掉（測試清場用）。
func remove_now() -> void:
	state = State.CLOSING
	collision_layer = 0
	queue_free()


func _open() -> void:
	state = State.OPEN
	collision_layer = LAYER
	var chunks := ParticleBurst.Spec.new()
	chunks.color = _look.chunk
	chunks.amount = 8
	chunks.lifetime = 0.5
	chunks.speed_min = 2.5
	chunks.speed_max = 5.0
	chunks.direction = Vector3.UP
	chunks.spread = 60.0
	chunks.size = 0.18
	ParticleBurst.spawn(self, Vector3.UP * 0.1, chunks)


func _close() -> void:
	state = State.CLOSING
	# 長回來就不擋路了；洞還在收，但人可以走上去。
	collision_layer = 0


## 離開場景（走完自己消失、被清場收掉）：那塊地板磚變回原樣。
func _exit_tree() -> void:
	if _uses_tile and is_instance_valid(_arena):
		_arena.reset_tile_look(_cell)


func _apply_look() -> void:
	if _uses_tile:
		_apply_tile_look()
		return
	match state:
		State.CRACKING:
			var grown := clampf(_time / maxf(_crack_time, 0.001), 0.0, 1.0)
			var flash := 0.5 + 0.5 * sin(_flash_phase)
			if _sketch:
				# 手繪風：裂縫跳著長（最後一階長到底）、警告色只有琥珀與紅兩種，一拍換一次。
				grown = minf(floorf(grown * (SKETCH_CRACK_STEPS + 1)) / SKETCH_CRACK_STEPS, 1.0)
				flash = 1.0 if flash >= 0.5 else 0.0
			_material.set_shader_parameter(&"phase", 0.0)
			_material.set_shader_parameter(&"crack", clampf(0.25 + 0.75 * grown, 0.0, 1.0))
			_material.set_shader_parameter(&"flash", flash)
		State.OPEN:
			_material.set_shader_parameter(&"phase", 1.0)
			_material.set_shader_parameter(&"hole", 1.0)
		State.CLOSING:
			var ratio := clampf((_time - _crack_time - _open_time) / CLOSE_TIME, 0.0, 1.0)
			if _sketch:
				# 手繪風：洞一階一階縮，不平滑。
				ratio = floorf(ratio * SKETCH_CLOSE_STEPS) / SKETCH_CLOSE_STEPS
			_material.set_shader_parameter(&"phase", 1.0)
			_material.set_shader_parameter(&"hole", 1.0 - ratio)


## 地板磚版的外觀：照現在的階段去動那一格的地板磚。
func _apply_tile_look() -> void:
	match state:
		State.CRACKING:
			var ratio := clampf(_time / maxf(_crack_time, 0.001), 0.0, 1.0)
			var flash := 0.5 + 0.5 * sin(_flash_phase)
			var grown := ratio
			if _sketch:
				# 手繪風：磚面只有暗磚色與警告紅兩種，一拍換一次；裂縫跳著長（最後一階長到底）。
				flash = 1.0 if flash >= 0.5 else 0.0
				grown = minf(floorf(ratio * (SKETCH_CRACK_STEPS + 1)) / SKETCH_CRACK_STEPS, 1.0)
			var tint := _look.warn_dark.lerp(_look.warn_red, flash)
			tint.a = lerpf(TILE_WARN_DARK_MIX, TILE_WARN_RED_MIX, flash)
			_arena.set_tile_look(_cell, 0.0, lerpf(TILE_SHAKE_START, 1.0, ratio), 0.25 + 0.75 * grown, tint)
		State.OPEN:
			var fall := clampf((_time - _crack_time) / TILE_DROP_TIME, 0.0, 1.0)
			if _sketch:
				# 手繪風：磚一階一階往下跳（一變成坑就先跳第一階）。
				fall = minf(floorf(fall * SKETCH_DROP_STEPS) + 1.0, SKETCH_DROP_STEPS) / SKETCH_DROP_STEPS
			# 越掉越快。
			_arena.set_tile_look(_cell, fall * fall, 0.0, 1.0, Color(_look.warn_dark, TILE_WARN_DARK_MIX))
		State.CLOSING:
			var ratio := clampf((_time - _crack_time - _open_time) / CLOSE_TIME, 0.0, 1.0)
			if _sketch:
				# 手繪風：磚一階一階升回來。
				ratio = floorf(ratio * SKETCH_CLOSE_STEPS) / SKETCH_CLOSE_STEPS
			# 升回來：先快後慢，回到原位時是一塊完好的新磚。
			var left := (1.0 - ratio) * (1.0 - ratio)
			_arena.set_tile_look(_cell, left, 0.0, 0.0, Color(_look.warn_dark, TILE_WARN_DARK_MIX * left))
