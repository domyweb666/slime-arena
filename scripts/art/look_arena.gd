class_name LookArena
extends RefCounted
## 整體風格的場地資料（水燈夜、木版畫、果凍玩具）：地板掉洞的顏色、水面、圍牆的石頭、角柱、牆外的東西、縮圈的顏色。
## 現在用哪一份問 LookArena.current()。「原本」那一份只有 StagePit、SafeZone、地板磚會讀，欄位預設值就是原本的顏色。
## 數值照設計稿 .uiux/風格與結算-2026-12-24/battle.py 的 Lantern、Woodblock、Gummy；圖由 tools/art/looks/draw_arena.py 畫。
## 蓋場地的是 LookScenery（水面、水面小東西、光、氣氛層）與 LookWalls（石基、圍牆、角柱）。

enum Post { LANTERN, INK_LANTERN, PEBBLES }

const ZONE_LINES_SHADER := preload("res://shaders/look_zone_lines.gdshader")

## 圍牆的石頭：沿著牆從哪到哪、多高（公尺），兩端接到角柱。長短、高矮照設計稿（battle.py 的 wall_stones，同一組種子）。
## 前牆（畫面最下面那面）最高 0.9，不會比原本的牆多擋到貼著牆的人。
const WALL_BACK: Array[Vector3] = [
	Vector3(-7.85, -6.11, 0.89), Vector3(-6.11, -4.16, 0.91), Vector3(-4.16, -1.81, 0.76), Vector3(-1.81, -0.43, 0.97),
	Vector3(-0.43, 1.35, 0.81), Vector3(1.35, 4.28, 0.87), Vector3(4.28, 7.85, 0.87),
]
const WALL_FRONT: Array[Vector3] = [
	Vector3(-7.85, -5.77, 0.85), Vector3(-5.77, -2.95, 0.83), Vector3(-2.95, -0.78, 0.86), Vector3(-0.78, 0.87, 0.84),
	Vector3(0.87, 3.23, 0.9), Vector3(3.23, 4.74, 0.79), Vector3(4.74, 6.25, 0.9), Vector3(6.25, 7.85, 0.74),
]
const WALL_LEFT: Array[Vector3] = [
	Vector3(-7.85, -5.5, 0.95), Vector3(-5.5, -2.88, 1.0), Vector3(-2.88, -0.35, 1.0), Vector3(-0.35, 1.06, 0.87),
	Vector3(1.06, 3.91, 0.92), Vector3(3.91, 7.85, 0.77),
]
const WALL_RIGHT: Array[Vector3] = [
	Vector3(-7.85, -5.02, 1.0), Vector3(-5.02, -2.25, 0.76), Vector3(-2.25, 0.05, 0.86), Vector3(0.05, 2.25, 0.78),
	Vector3(2.25, 3.92, 0.86), Vector3(3.92, 5.63, 0.87), Vector3(5.63, 7.85, 0.76),
]


## 水面上的一個東西：貼圖第幾格、在哪（X, Z 公尺）、幾倍大、畫面上轉幾度、漂多遠（公尺）、不透明度。
class Decor:
	extends RefCounted
	var cell := 0
	var at := Vector2.ZERO
	var size := 1.0
	var turn := 0.0
	var drift := 0.0
	var opacity := 1.0

	func _init(p_cell: int, x: float, z: float, p_size := 1.0, p_drift := 0.0, p_turn := 0.0, p_opacity := 1.0) -> void:
		cell = p_cell
		at = Vector2(x, z)
		size = p_size
		drift = p_drift
		turn = p_turn
		opacity = p_opacity


var id := LookSkin.CLASSIC

# ---- 地板掉洞（Arena 的地板磚、StagePit） ----
var pit_wall := Arena.FLOOR_PIT_WALL_COLOR
var pit_wall_side := Arena.FLOOR_PIT_WALL_SIDE_COLOR
var pit_bottom := Arena.FLOOR_PIT_BOTTOM_COLOR
var crack := Arena.FLOOR_PIT_WALL_SIDE_COLOR
var warn_dark := StagePit.TILE_WARN_DARK
var warn_red := StagePit.TILE_WARN_RED
var chunk := StagePit.CHUNK_COLOR

# ---- 縮圈（SafeZone） ----
var zone_outside := SafeZone.OUTSIDE_COLOR
var zone_edge := SafeZone.EDGE_COLOR
## 圈邊線、下一圈白線外面包的深色（只有新風格的線有包邊）。
var zone_halo := FlatPalette.INK
var zone_sketch := true

# ---- 水面 ----
## 底色照世界 Z 漸層的四個顏色，與各在哪個 Z。
var water_colors: Array[Color] = []
var water_stops := Vector4(-10.8, -2.3, 5.3, 9.0)
var water_lines := Color.WHITE
var water_shore := Color.WHITE
var water_sway := 0.05
var water_drift := Vector2.ZERO
var water_calm := 0.7

# ---- 圍牆 ----
## 石頭頂面抽這幾個顏色；正面、朝場內的側面是頂面往 stone_shade 混幾成。
var stone_tops: Array[Color] = []
var stone_shade := Color.BLACK
var stone_front_mix := 0.5
var stone_side_mix := 0.38
var stone_corner := 0.2
## 頂面邊緣往下斜一圈多寬（果凍的圓潤感，0 = 不做）。
var stone_bevel := 0.0
## 墨線：顏色（透明就不畫）、每邊多寬（公尺）。
var ink := Color(0.0, 0.0, 0.0, 0.0)
var ink_width := 0.042
## 頂面靠裡那條亮邊：顏色、多寬、離邊多遠、占多長。
var shine := Color(0.0, 0.0, 0.0, 0.0)
var shine_width := 0.05
var shine_inset := 0.06
var shine_length := 1.0
## 青苔、刻痕：顏色（透明就不畫）、幾成的石頭有。
var moss := Color(0.0, 0.0, 0.0, 0.0)
var moss_chance := 0.0
var notch := Color(0.0, 0.0, 0.0, 0.0)
var notch_chance := 0.0
var plinth := Color.BLACK
var plinth_front := Color.BLACK
## 石基外圍的圓角（公尺）。
var plinth_corner := 0.0
var post := Post.LANTERN
## 角柱的燈把旁邊的石頭染暖：顏色、最靠近時染幾成。
var lamp_light := Color(0.0, 0.0, 0.0, 0.0)

# ---- 牆外的東西與氣氛 ----
## decor.png 每一格在世界裡多寬（公尺），跟 tools/art/looks/draw_arena.py 的 CELLS 一致。
var cell_meters: Array[float] = []
var decors: Array[Decor] = []
## 石燈的光暈、螢火蟲幾顆（只有夜有）。
var glows := false
var fireflies := 0
## 氣氛層的圖是平鋪（紙紋）還是拉滿整個畫面（暗角、陽光）；不透明度。
var overlay_tiled := false
var overlay_opacity := 1.0

static var _looks: Dictionary[StringName, LookArena] = {}


static func current() -> LookArena:
	var which := Art.skin().id
	if _looks.has(which):
		return _looks[which]
	var look := LookArena.new()
	look.id = which
	match which:
		LookSkin.NIGHT:
			look._setup_night()
		LookSkin.WOOD:
			look._setup_wood()
		LookSkin.GUMMY:
			look._setup_gummy()
	_looks[which] = look
	return look


## 對戰中途才第一次畫的著色器（縮圈的線），給 EffectWarmup 先編好。
static func warmup_shaders() -> Array[Shader]:
	return [] if Art.skin().is_classic() else [ZONE_LINES_SHADER]


## 這個風格自己的場地圖（assets/looks/<風格>/ 底下的相對路徑）。
func texture(rel: String) -> Texture2D:
	var path := "%s%s/%s" % [Art.LOOKS_DIR, id, rel]
	assert(ResourceLoader.exists(path), "找不到風格的場地圖：%s（跑 tools/art/looks/draw_arena.py）" % path)
	return load(path) as Texture2D


func has_ink() -> bool:
	return ink.a > 0.0


func _setup_night() -> void:
	pit_wall = Color("1b2250")
	pit_wall_side = Color("121739")
	pit_bottom = Color("070b20")
	crack = Color("0b1130")
	warn_dark = Color("2a1a4a")
	warn_red = Color("ff2f52")
	chunk = Color("4a4f92")
	zone_outside = Color("7a1038")
	zone_edge = Color("ff8a95")
	zone_halo = Color("2a0418")
	zone_sketch = false
	water_colors = [Color("0d1b45"), Color("123463"), Color("123463"), Color("0a2048")]
	water_stops = Vector4(-10.8, 0.6, 1.2, 9.0)
	water_lines = Color("7fa9e8")
	water_shore = Color("8fc4ff")
	water_calm = 0.75
	stone_tops = [Color("7c83b8"), Color("6f77ae"), Color("8890c2"), Color("747cb0")]
	stone_shade = Color("080e41")
	stone_front_mix = 0.7
	stone_side_mix = 0.6
	stone_corner = 0.17
	stone_bevel = 0.02
	shine = Color("c3cbf2", 0.7)
	moss = Color("2e7f74")
	moss_chance = 0.34
	plinth = Color("131b3d")
	plinth_front = Color("0c1230")
	post = Post.LANTERN
	lamp_light = Color("ff9a4a", 0.42)
	glows = true
	fireflies = 20
	overlay_opacity = 0.85
	cell_meters = [4.4, 4.0, 2.4, 1.8]
	# 光先畫（月光、四個角的燈照在水面上），再來荷葉、水燈。
	decors = [Decor.new(1, 8.0, -10.6, 4.6)]
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		decors.append(Decor.new(0, corner.x * 9.7, corner.y * 9.0, 1.7))
	for leaf: Vector3 in [
		Vector3(-10.9, -8.2, 0.55), Vector3(-12.6, 0.3, 0.5), Vector3(-12.0, 5.6, 0.62), Vector3(12.6, -5.6, 0.5),
		Vector3(12.8, 3.8, 0.6), Vector3(-13.1, -4.6, 0.4), Vector3(10.9, 3.4, 0.42),
		Vector3(-17.0, -1.2, 0.55), Vector3(-19.0, 5.0, 0.5), Vector3(-18.4, -8.0, 0.45), Vector3(17.2, -1.8, 0.5),
		Vector3(18.8, 6.6, 0.55), Vector3(17.9, -10.0, 0.45), Vector3(-6.4, -11.4, 0.4), Vector3(5.6, -11.8, 0.42), Vector3(1.0, 11.0, 0.5),
	]:
		decors.append(Decor.new(3, leaf.x, leaf.y, leaf.z / 0.6, 0.03))
	for lamp: Vector3 in [
		Vector3(-15.6, -7.4, 0.7), Vector3(15.6, -8.2, 0.7), Vector3(2.6, -10.1, 0.5), Vector3(-4.5, -10.25, 0.5),
		Vector3(11.9, -7.0, 1.0), Vector3(-11.6, -6.0, 1.0), Vector3(13.6, -3.6, 0.85), Vector3(-13.4, -2.2, 0.8),
		Vector3(11.3, -1.0, 0.9), Vector3(-11.2, 1.2, 0.9), Vector3(14.6, 1.6, 1.05), Vector3(-14.4, 4.2, 1.1),
		Vector3(11.5, 6.4, 1.0), Vector3(-11.0, 7.6, 0.9),
		Vector3(-21.0, -10.0, 0.7), Vector3(20.6, -10.8, 0.7), Vector3(-9.6, -12.6, 0.55), Vector3(8.4, -12.9, 0.55),
		Vector3(-18.6, -4.4, 0.85), Vector3(18.6, -5.4, 0.85), Vector3(-19.6, 1.8, 0.95), Vector3(19.4, 2.8, 0.95),
		Vector3(-17.2, 8.0, 0.95), Vector3(16.8, 9.2, 0.95), Vector3(-5.8, 11.4, 0.8), Vector3(6.4, 11.6, 0.8),
	]:
		# 光暈中心在燈身（稿子往上 6 像素），跟燈一起漂。
		decors.append(Decor.new(0, lamp.x, lamp.y - 0.13 * lamp.z, lamp.z, 0.12))
		decors.append(Decor.new(2, lamp.x, lamp.y, lamp.z, 0.12))


func _setup_wood() -> void:
	ink = Color("1b2238")
	pit_wall = Color("7a5f42")
	pit_wall_side = Color("4f3d33")
	pit_bottom = ink
	crack = ink
	warn_dark = Color("8f7550")
	warn_red = Color("db4b32")
	chunk = Color("c9ae7f")
	zone_outside = Color("8c241c")
	zone_edge = Color("f0573c")
	zone_halo = ink
	water_colors = [Color("142a57"), Color("24508b"), Color("3c79a8"), Color("2a5c93")]
	water_stops = Vector4(-10.8, -2.3, 5.3, 9.0)
	water_lines = Color("cfe0d2")
	water_shore = Color("cfe0d2")
	water_sway = 0.04
	stone_tops = [Color("8e99a3"), Color("7f8b98"), Color("9ba49f"), Color("87929b")]
	stone_shade = ink
	stone_front_mix = 0.5
	stone_side_mix = 0.38
	stone_corner = 0.14
	moss = Color("6c9440")
	moss_chance = 0.4
	notch = Color("c7cdbf")
	notch_chance = 0.6
	plinth = Color("566073")
	plinth_front = Color("3a4256")
	post = Post.INK_LANTERN
	overlay_tiled = true
	cell_meters = [1.8, 1.8, 2.0, 3.8]
	for curl: Vector3 in [
		Vector3(11.8, -8.9, 0.8), Vector3(-12.2, -5.6, 1.0), Vector3(12.9, -3.4, 0.9), Vector3(-13.6, 3.0, 1.15), Vector3(13.6, 5.0, 1.1),
		Vector3(-11.9, 7.6, 0.8), Vector3(-18.6, -8.6, 0.9), Vector3(18.4, -7.2, 1.0), Vector3(-19.4, 0.2, 1.1), Vector3(19.0, 1.4, 1.1),
		Vector3(-18.0, 8.2, 1.0), Vector3(18.4, 8.8, 1.0), Vector3(-6.8, -12.2, 0.8), Vector3(3.8, -12.6, 0.8), Vector3(4.6, 11.4, 0.8),
	]:
		decors.append(Decor.new(3, curl.x, curl.y, curl.z, 0.05))
	for leaf: Vector3 in [
		Vector3(-12.2, -8.3, 0.42), Vector3(-10.9, 2.6, 0.5), Vector3(11.3, -6.2, 0.6), Vector3(12.1, 7.4, 0.6),
		Vector3(-14.6, -2.9, 0.5), Vector3(14.9, 2.6, 0.5), Vector3(-17.0, 5.2, 0.55), Vector3(17.2, -3.2, 0.5),
		Vector3(-20.4, -4.2, 0.55), Vector3(20.8, 5.2, 0.55), Vector3(1.2, -11.6, 0.4), Vector3(-7.4, 11.2, 0.5),
	]:
		decors.append(Decor.new(0, leaf.x, leaf.y, leaf.z / 0.6, 0.03))
	for leaf: Vector3 in [
		Vector3(-11.1, -7.6, 0.62), Vector3(-11.8, 5.2, 0.66), Vector3(12.4, -5.7, 0.42), Vector3(11.1, 3.0, 0.5),
		Vector3(-16.4, -10.6, 0.5), Vector3(16.6, -11.0, 0.5), Vector3(-15.8, 9.8, 0.55), Vector3(9.6, 11.3, 0.5),
	]:
		decors.append(Decor.new(1, leaf.x, leaf.y, leaf.z / 0.6, 0.03))
	for koi: Vector3 in [
		Vector3(-12.1, 0.2, -18.0), Vector3(12.9, 0.9, 160.0), Vector3(-16.6, 1.8, 24.0), Vector3(17.0, 4.0, -160.0),
		Vector3(-9.0, -11.8, 8.0), Vector3(-1.8, 11.3, 176.0),
	]:
		decors.append(Decor.new(2, koi.x, koi.y, 1.0, 0.18, koi.z))


func _setup_gummy() -> void:
	pit_wall = Color("b27f5c")
	pit_wall_side = Color("8f5f52")
	pit_bottom = Color("5a3550")
	crack = Color("8a5a5c")
	warn_dark = Color("cf9c6d")
	warn_red = Color("ff2b4e")
	chunk = Color("f9d9ab")
	zone_outside = Color("c2154a")
	zone_edge = Color("ff8fa3")
	zone_halo = Color("5a0f3c")
	zone_sketch = false
	water_colors = [Color("2fa9d8"), Color("45c9dc"), Color("45c9dc"), Color("35b4da")]
	water_stops = Vector4(-10.8, 1.6, 2.2, 9.0)
	water_lines = Color.WHITE
	water_shore = Color.WHITE
	water_sway = 0.14
	water_drift = Vector2(0.05, 0.03)
	stone_tops = [Color("fff3df"), Color("ffe9d0"), Color("f6e2ee"), Color("fdebd9"), Color("e8e2f7")]
	stone_shade = Color("8a5a8c")
	stone_front_mix = 0.42
	stone_side_mix = 0.3
	stone_corner = 0.32
	stone_bevel = 0.05
	shine = Color.WHITE
	shine_width = 0.12
	shine_inset = 0.17
	shine_length = 0.55
	plinth = Color("b98a6a")
	plinth_front = Color("98694f")
	plinth_corner = 0.5
	post = Post.PEBBLES
	cell_meters = [1.9, 1.9, 2.0, 2.0]
	for swimmer: Vector3 in [
		Vector3(-12.8, -1.2, -20.0), Vector3(13.4, -2.2, 165.0), Vector3(-17.4, 6.4, 12.0), Vector3(18.0, 5.6, -168.0), Vector3(3.4, 11.3, 176.0),
	]:
		decors.append(Decor.new(2, swimmer.x, swimmer.y, 1.0, 0.2, swimmer.z))
	for swimmer: Vector3 in [Vector3(-13.6, 1.0, -20.0), Vector3(17.6, -6.4, 165.0), Vector3(-18.8, -5.8, -12.0), Vector3(-2.6, -12.0, 6.0)]:
		decors.append(Decor.new(3, swimmer.x, swimmer.y, 0.75, 0.2, swimmer.z))
	for leaf: Vector3 in [
		Vector3(-12.5, -8.4, 0.46), Vector3(-11.2, 2.4, 0.52), Vector3(12.7, -5.5, 0.46), Vector3(11.4, 3.0, 0.56),
		Vector3(-14.6, -3.0, 0.52), Vector3(15.0, 2.2, 0.56), Vector3(-19.0, 1.6, 0.6), Vector3(19.4, -1.6, 0.6),
		Vector3(-20.6, 7.0, 0.5), Vector3(16.6, 9.6, 0.5), Vector3(5.4, -11.8, 0.42), Vector3(-6.2, 11.4, 0.5),
	]:
		decors.append(Decor.new(0, leaf.x, leaf.y, leaf.z / 0.6, 0.04))
	for leaf: Vector3 in [
		Vector3(-11.2, -7.7, 0.7), Vector3(-12.4, 5.4, 0.74), Vector3(11.6, -6.6, 0.7), Vector3(12.7, 7.2, 0.7),
		Vector3(-17.6, -9.6, 0.66), Vector3(18.6, -10.2, 0.66), Vector3(-16.6, 10.0, 0.66), Vector3(20.4, 3.4, 0.66), Vector3(8.8, 11.6, 0.6),
	]:
		decors.append(Decor.new(1, leaf.x, leaf.y, leaf.z / 0.6, 0.04))
