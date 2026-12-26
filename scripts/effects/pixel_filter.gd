class_name PixelFilter
extends CanvasLayer
## 像素風濾鏡（多米 2026-12-26：上層疊一層）。蓋在對戰的 3D 畫面上、閃光與介面底下，名字、血條、按鈕保持清楚。
## 2026-12-26 多米說效果不好，改成厚塗畫風（shaders/style2），先關著。要看就把 ENABLED 改 true。
## 開著時命令列加 --no-pixel 比較。粗細用 ROWS 調，數字越小格子越大。

const ENABLED := false
const OFF_FLAG := "--no-pixel"
const SHADER := preload("res://shaders/pixel_filter.gdshader")
## ScreenFlash 是 0、HUD 是 1；這層在它們底下。
const LAYER := -1
## 畫面由上到下切成幾格。
const ROWS := 270.0


static func wanted() -> bool:
	return ENABLED and not OFF_FLAG in OS.get_cmdline_user_args()


func _ready() -> void:
	layer = LAYER
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"rows", ROWS)
	var rect := ColorRect.new()
	rect.name = "Pixels"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	add_child(rect)
