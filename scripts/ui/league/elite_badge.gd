class_name EliteBadge
extends VBoxContainer
## 聯賽場地那一排的一個菁英：頭像、名字，自己打倒過的右下角有勾。
## 頭像載不到就用通用的頭盔圖。

const SIDE := 64.0
const NAME_FONT_SIZE := 19
## 四個字的名字剛好放得下，每一格一樣寬才會對齊。
const WIDTH := 76.0
const TICK_RADIUS := 12.0
const TICK_COLOR := Color("3f8a3a")
const FALLBACK_ICON := "icon_helmet"

static var _textures: Dictionary[String, Texture2D] = {}

var beaten := false
var icon: TextureRect
var name_label: Label


func _init(id: String, is_beaten: bool, name_color: Color) -> void:
	beaten = is_beaten
	name = "Elite_%s" % id
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	add_theme_constant_override(&"separation", 2)
	var frame := Panel.new()
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2.ONE * SIDE
	frame.size_flags_horizontal = SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = LeagueStyle.INK
	style.border_color = LeagueStyle.GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	frame.add_theme_stylebox_override(&"panel", style)
	add_child(frame)
	icon = LeagueStyle.picture(texture_for(id), Vector2.ZERO)
	frame.add_child(icon)
	icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 3)
	if beaten:
		var tick := Control.new()
		tick.name = "Tick"
		tick.mouse_filter = MOUSE_FILTER_IGNORE
		tick.draw.connect(_draw_tick.bind(tick))
		frame.add_child(tick)
		tick.position = Vector2.ONE * (SIDE - TICK_RADIUS + 2.0)
	name_label = LeagueStyle.label(EliteData.entry(id)["name"], NAME_FONT_SIZE, name_color)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(name_label)


## 頭像縮很小：切掉四周空的地方（照人的高度切成正方形），再做縮圖層才不會有鋸齒。
static func texture_for(id: String) -> Texture2D:
	if not _textures.has(id):
		var source := EliteData.icon(id)
		var image := source.get_image() if source != null else null
		if image == null:
			return LeagueStyle.texture(FALLBACK_ICON)
		if image.is_compressed():
			image.decompress()
		var used := image.get_used_rect()
		if used.has_area():
			var left := clampi(used.get_center().x - used.size.y / 2, 0, maxi(image.get_width() - used.size.y, 0))
			image = image.get_region(Rect2i(left, used.position.y, mini(used.size.y, image.get_width()), used.size.y))
		image.generate_mipmaps()
		_textures[id] = ImageTexture.create_from_image(image)
	return _textures[id]


func _draw_tick(tick: Control) -> void:
	tick.draw_circle(Vector2.ZERO, TICK_RADIUS, LeagueStyle.CREAM, true, -1.0, true)
	tick.draw_circle(Vector2.ZERO, TICK_RADIUS - 2.0, TICK_COLOR, true, -1.0, true)
	tick.draw_polyline(PackedVector2Array([Vector2(-5.0, 0.0), Vector2(-1.5, 4.0), Vector2(5.5, -4.0)]), Color.WHITE, 3.0, true)
