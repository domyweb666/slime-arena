class_name ScreenFlash
extends CanvasLayer
## 玩家有參與的擊殺：整個 3D 畫面先反相一瞬間（衝擊幀），再蓋一層奶油白快速淡掉。HUD 不受影響（這層在 HUD 底下）。
## 用真實時間算，擊殺慢動作時一樣快閃完。只有一個，ImpactFeedback 建。

const SHADER := preload("res://shaders/screen_flash.gdshader")
## HUD 是 layer 1，決勝特寫是 2；這層在它們底下、3D 畫面上面。
const LAYER := 0

var _cfg: GameConfig
var _rect: ColorRect
var _material: ShaderMaterial
var _age := INF


func _ready() -> void:
	_cfg = Cfg.data
	layer = LAYER
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"flash_color", FlatPalette.CREAM)
	_rect = ColorRect.new()
	_rect.name = "Flash"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)


## 閃一次。
func play() -> void:
	_age = 0.0
	_apply()


## 現在正在閃（測試用）。
func is_active() -> bool:
	return _rect.visible


## 現在反相多少、閃光多少（測試用）。
func amounts() -> Vector2:
	return Vector2(
		float(_material.get_shader_parameter(&"invert")), float(_material.get_shader_parameter(&"flash"))
	)


func _process(delta: float) -> void:
	if _age == INF:
		return
	_age += delta / maxf(Engine.time_scale, 0.001)
	_apply()


func _apply() -> void:
	var invert_time := _cfg.kill_invert_time
	var flash_time := _cfg.kill_flash_time
	if _age >= invert_time + flash_time:
		_age = INF
		_rect.visible = false
		return
	_rect.visible = true
	var invert := _cfg.kill_invert if _age < invert_time else 0.0
	var flash := 0.0
	if _age >= invert_time:
		var t := (_age - invert_time) / maxf(flash_time, 0.001)
		flash = _cfg.kill_flash_alpha * (1.0 - t) * (1.0 - t)
	_material.set_shader_parameter(&"invert", invert)
	_material.set_shader_parameter(&"flash", flash)
