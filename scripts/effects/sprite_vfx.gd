class_name SpriteVfx
extends MeshInstance3D
## 像素特效：讀 PVFX Foundry 的 manifest.json＋sprite-sheet.png（grid 版），在 3D 世界播一次就自己消失。
## 兩種擺法：BILLBOARD 永遠面向鏡頭（爆開、火花、塵土）；GROUND 平貼地面（震波圈）。
## 時間跟一般 _process 的 delta 走：擊殺慢動作（Engine.time_scale）會一起變慢，角色自己的 Hit Stop 不影響特效。
## 素材放在 res://assets/vfx/<效果名>/，原始素材是 CC0（同資料夾 LICENSE.txt）。
## 平塗模式（Art.is_flat()）改讀 res://assets/flat/vfx/<效果名>/（格式跟卡通版一樣：manifest.json＋sprite-sheet.png）；
## 那邊缺檔就大聲報錯、先用卡通版頂著，跟 Art.tex 一樣。

enum Facing { BILLBOARD, GROUND }

const VFX_ROOT := "res://assets/vfx"
const FLAT_VFX_ROOT := "res://assets/flat/vfx"
const MANIFEST_SCHEMA := "pvfx.fx.export-manifest/1"
## 貼地特效離地高度：蓋過地板，跟落點圈（0.07）差不多高。
const GROUND_HEIGHT := 0.06
## 面向鏡頭的特效，圖片最下緣至少要離地這麼高，不然會插進地板被吃掉一截。
const BILLBOARD_CLEARANCE := 0.03


## 一個特效讀進來的格子資訊。同一個特效只讀一次，之後共用。
class Sheet:
	extends RefCounted
	var texture: Texture2D
	var texture_size := Vector2.ZERO
	## 一格畫布的像素大小（manifest 的 source_size）。
	var cell_size := Vector2.ZERO
	## 特效的錨點，從一格左上角算的像素（manifest 的 pivot）。
	var pivot := Vector2.ZERO
	## 每一格在整張圖上的左上角（像素）。
	var cell_origins := PackedVector2Array()
	## 每一格停留幾秒。
	var durations := PackedFloat32Array()
	## 貼地時縱向拉長幾倍（manifest 的 ground_stretch；0 = 沒寫，照呼叫的人給的）。
	## 平塗的手繪貼地特效是從正上方畫的，寫 1；卡通版素材是斜看的橢圓，沒寫。
	var ground_stretch := 0.0
	## 以下兩個只有新整體風格的圖會寫：一格比原本那張寬幾倍、白色的圖要染成誰的什麼顏色（LookFx.owner_tint）。
	var width_scale := 1.0
	var tint := ""


static var _sheets: Dictionary = {}

var _sheet: Sheet
var _facing := Facing.BILLBOARD
var _material: StandardMaterial3D
## 錨點以下還有多高的圖（公尺），用來判斷會不會插進地板。
var _below_pivot := 0.0
var _frame := 0
var _frame_left := 0.0
## 以下三個只給 make() 生出來的用，加進場景前設定。
## 播完從頭再播（火舌、光環這種一直在的），不會自己消失。
var loops := false
## 整段播幾秒（0 = 照 manifest 每格的時間）。
var play_time := 0.0
## 面向鏡頭的圖插進地板時要不要沿視線往鏡頭挪（墊在角色身後的光環不能挪，挪了會跑到角色前面）。
var lift_above_ground := true
## 每格時間的倍率（play_time 換算出來的）。
var _time_scale := 1.0


## 在 parent 底下播一次特效。effect 是 assets/vfx 底下的資料夾名；at 是錨點位置（parent 的座標）；
## width 是一格畫布在世界裡的寬（公尺）；ground_stretch 只給 GROUND 用：素材是斜看的橢圓時，
## 縱向拉長幾倍才會在地上變回正圓。素材讀不到時回傳 null（已經 push_error）。
static func spawn(
	parent: Node,
	effect: String,
	at: Vector3,
	width: float,
	facing: Facing = Facing.BILLBOARD,
	ground_stretch := 1.0,
	owner_color := Color(0, 0, 0, 0)
) -> SpriteVfx:
	if parent == null or not parent.is_inside_tree():
		push_error("SpriteVfx：特效 %s 的 parent 不在場景裡，沒辦法播" % effect)
		return null
	if width <= 0.0 or ground_stretch <= 0.0:
		push_error("SpriteVfx：特效 %s 的大小不合法（width %.2f、ground_stretch %.2f）" % [effect, width, ground_stretch])
		return null
	var vfx := make(effect, width, facing, ground_stretch)
	if vfx == null:
		return null
	vfx.position = at
	vfx.set_owner_color(owner_color)
	if facing == Facing.GROUND:
		vfx.position.y = GROUND_HEIGHT
	parent.add_child(vfx)
	return vfx


## 只生出來、不加進場景（要循環播、要指定整段播幾秒、要掛在別的節點底下時用）。
## 呼叫的人設好 loops／play_time／lift_above_ground／position 再自己 add_child。素材讀不到時回傳 null（已經 push_error）。
static func make(
	effect: String, width: float, facing: Facing = Facing.BILLBOARD, ground_stretch := 1.0
) -> SpriteVfx:
	if width <= 0.0 or ground_stretch <= 0.0:
		push_error("SpriteVfx：特效 %s 的大小不合法（width %.2f、ground_stretch %.2f）" % [effect, width, ground_stretch])
		return null
	var sheet := _get_sheet(effect)
	if sheet == null:
		return null
	var vfx := SpriteVfx.new()
	vfx.name = "Vfx_" + effect.replace("-", "_")
	vfx._setup(sheet, width * sheet.width_scale, facing, sheet.ground_stretch if sheet.ground_stretch > 0.0 else ground_stretch)
	return vfx


## 從第幾格開始播（循環的特效錯開用；加進場景前呼叫）。
func start_at(frame: int) -> void:
	_frame = posmod(frame, _sheet.durations.size())


## 這個特效是誰弄出來的（角色色）：新整體風格有些圖是白的，照他的顏色染；其他的圖不變。
func set_owner_color(color: Color) -> void:
	if not _sheet.tint.is_empty():
		_material.albedo_color = LookFx.current().owner_tint(_sheet.tint, color)


## 變淡（1 = 原本）。只有平塗的圖是半透明混合，卡通版用剪裁、淡不了。
func soften(opacity: float) -> void:
	if _material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		_material.albedo_color.a *= opacity


## 換畫在誰上面（貼地的圈要蓋過落點圈時用）。
func set_render_priority(priority: int) -> void:
	_material.render_priority = priority


func _ready() -> void:
	assert(_sheet != null, "SpriteVfx 要用 SpriteVfx.spawn() 或 make() 生出來")
	if _facing == Facing.BILLBOARD and lift_above_ground:
		_lift_above_ground()
	if play_time > 0.0:
		var total := 0.0
		for duration in _sheet.durations:
			total += duration
		_time_scale = play_time / total
	_frame_left = _sheet.durations[_frame] * _time_scale
	_show_frame(_frame)


func _process(delta: float) -> void:
	_frame_left -= delta
	if _frame_left > 0.0:
		return
	# 慢的機器一個 delta 可能跨好幾格，跳到該在的那一格。
	while _frame_left <= 0.0:
		_frame += 1
		if _frame >= _sheet.durations.size():
			if not loops:
				queue_free()
				return
			_frame = 0
		_frame_left += _sheet.durations[_frame] * _time_scale
	_show_frame(_frame)


func _setup(sheet: Sheet, width: float, facing: Facing, ground_stretch: float) -> void:
	_sheet = sheet
	_facing = facing
	var pixel := width / sheet.cell_size.x
	var stretch := ground_stretch if facing == Facing.GROUND else 1.0
	_below_pivot = (sheet.cell_size.y - sheet.pivot.y) * pixel

	var quad := QuadMesh.new()
	quad.size = Vector2(sheet.cell_size.x * pixel, sheet.cell_size.y * pixel * stretch)
	# QuadMesh 以中心為原點；整片挪一下，讓 manifest 的錨點剛好落在節點原點上。
	quad.center_offset = Vector3(
		(sheet.cell_size.x * 0.5 - sheet.pivot.x) * pixel,
		(sheet.pivot.y - sheet.cell_size.y * 0.5) * pixel * stretch,
		0.0
	)
	mesh = quad

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if Art.is_flat():
		# 平塗的手繪特效是硬邊色塊（圖裡只有邊緣那一個像素是半透明的抗鋸齒，沒有淡出）：
		# 用半透明混合加線性取樣，邊才是平滑的硬邊；剪裁＋最近鄰會鋸齒。
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		# 掛在有縮放的節點底下（吃了變大的角色身上的光環）時跟著放大。
		_material.billboard_keep_scale = true
	else:
		# strict 版素材每個像素不是全透明就是全不透明，用剪裁就好，不用排序半透明。
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_material.alpha_scissor_threshold = 0.5
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_texture = sheet.texture
	_material.uv1_scale = Vector3(
		sheet.cell_size.x / sheet.texture_size.x, sheet.cell_size.y / sheet.texture_size.y, 1.0
	)
	if facing == Facing.BILLBOARD:
		_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		# 面向鏡頭後實際範圍跟原本的 AABB 不一樣，放寬一點免得在畫面邊緣被提早剔除。
		extra_cull_margin = maxf(quad.size.x, quad.size.y)
		if not Art.skin().is_classic():
			# 新整體風格的果凍、書是半透明板子，特效要蓋在它們上面。
			_material.render_priority = LookFx.VFX_PRIORITY
	else:
		# QuadMesh 原本面向 +Z；往後倒 90 度平躺，圖的上方朝 -Z（畫面上方）。
		rotation.x = -PI * 0.5
	ShaderKeeper.keep("vfx/%s/%s" % ["flat" if Art.is_flat() else "cartoon", Facing.keys()[facing]], _material)
	material_override = _material
	set_owner_color(Color(0, 0, 0, 0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _show_frame(index: int) -> void:
	var origin := _sheet.cell_origins[index]
	_material.uv1_offset = Vector3(
		origin.x / _sheet.texture_size.x, origin.y / _sheet.texture_size.y, 0.0
	)


## 面向鏡頭的圖，錨點以下那截可能插進地板被擋掉：沿著視線往鏡頭方向挪。
## 鏡頭是正交投影，沿視線挪動在畫面上的位置不變。
func _lift_above_ground() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		push_error("SpriteVfx：場景裡沒有鏡頭，特效 %s 沒辦法抬離地面" % name)
		return
	var view := camera.global_transform.basis
	var lowest := global_position.y - view.y.y * _below_pivot
	if lowest >= BILLBOARD_CLEARANCE:
		return
	var toward_camera := view.z
	if toward_camera.y <= 0.01:
		# 鏡頭沒有往下看時沿視線挪不會變高，這個遊戲的鏡頭固定往下看，不會走到這裡。
		push_error("SpriteVfx：鏡頭沒有往下看，特效 %s 沒辦法抬離地面" % name)
		return
	global_position += toward_camera * ((BILLBOARD_CLEARANCE - lowest) / toward_camera.y)


static func _get_sheet(effect: String) -> Sheet:
	# 卡通、平塗各自快取（F2 切換風格後要換一套圖）。
	var key := (String(Art.skin().id) + "/" if Art.is_flat() else "cartoon/") + effect
	if _sheets.has(key):
		return _sheets[key]
	var sheet := _load_sheet(_effect_dir(effect))
	if sheet != null:
		_sheets[key] = sheet
	return sheet


## 這個特效要讀哪個資料夾。平塗模式那邊缺 manifest 或圖就大聲報錯、用卡通版頂著（每種特效只報一次，之後走快取）。
static func _effect_dir(effect: String) -> String:
	var cartoon_dir := VFX_ROOT.path_join(effect)
	if not Art.is_flat():
		return cartoon_dir
	# 新整體風格有自己的那張就用自己的，沒有才用平塗的。
	var own_sheet := Art.look_path("vfx/%s/sprite-sheet.png" % effect)
	if not own_sheet.is_empty():
		return own_sheet.get_base_dir()
	var flat_dir := FLAT_VFX_ROOT.path_join(effect)
	if FileAccess.file_exists(flat_dir.path_join("manifest.json")) \
			and ResourceLoader.exists(flat_dir.path_join("sprite-sheet.png")):
		return flat_dir
	push_error("SpriteVfx：平塗特效還沒畫：%s，先用卡通版頂著" % flat_dir)
	return cartoon_dir


## 讀 manifest 與圖。任何一項不對都 push_error 並回傳 null，不猜預設值。
static func _load_sheet(dir: String) -> Sheet:
	var manifest_path := dir.path_join("manifest.json")
	if not FileAccess.file_exists(manifest_path):
		push_error("SpriteVfx：找不到特效 manifest：%s" % manifest_path)
		return null
	var raw := FileAccess.get_file_as_string(manifest_path)
	if raw.is_empty():
		push_error("SpriteVfx：讀不到 %s（錯誤碼 %d）" % [manifest_path, FileAccess.get_open_error()])
		return null
	var json := JSON.new()
	if json.parse(raw) != OK:
		push_error(
			"SpriteVfx：%s 不是合法 JSON（第 %d 行：%s）"
			% [manifest_path, json.get_error_line(), json.get_error_message()]
		)
		return null
	if typeof(json.data) != TYPE_DICTIONARY:
		push_error("SpriteVfx：%s 最外層不是物件" % manifest_path)
		return null
	var manifest: Dictionary = json.data
	if manifest.get("schema", "") != MANIFEST_SCHEMA:
		push_error("SpriteVfx：%s 的 schema 不是 %s" % [manifest_path, MANIFEST_SCHEMA])
		return null
	if manifest.get("loop_mode", "") != "none":
		push_error("SpriteVfx：%s 不是播一次的特效（loop_mode 要是 none）" % manifest_path)
		return null

	var cell_size := _read_vec2(manifest.get("source_size"))
	var pivot := _read_vec2(manifest.get("pivot"))
	if cell_size.x <= 0.0 or cell_size.y <= 0.0:
		push_error("SpriteVfx：%s 的 source_size 不合法" % manifest_path)
		return null
	if pivot.x < 0.0 or pivot.y < 0.0 or pivot.x > cell_size.x or pivot.y > cell_size.y:
		push_error("SpriteVfx：%s 的 pivot 不在畫布裡" % manifest_path)
		return null

	var texture_path := dir.path_join("sprite-sheet.png")
	if not ResourceLoader.exists(texture_path):
		push_error("SpriteVfx：找不到特效圖 %s（還沒匯入？）" % texture_path)
		return null
	var texture := load(texture_path) as Texture2D
	if texture == null:
		push_error("SpriteVfx：%s 載入失敗或不是圖片" % texture_path)
		return null
	var texture_size := Vector2(texture.get_size())

	var frames: Variant = manifest.get("frames")
	if typeof(frames) != TYPE_ARRAY or (frames as Array).is_empty():
		push_error("SpriteVfx：%s 沒有 frames" % manifest_path)
		return null

	var sheet := Sheet.new()
	if manifest.has("ground_stretch"):
		var stretch := _read_number(manifest, "ground_stretch")
		if stretch <= 0.0:
			push_error("SpriteVfx：%s 的 ground_stretch 不合法" % manifest_path)
			return null
		sheet.ground_stretch = stretch
	if manifest.has("width_scale"):
		sheet.width_scale = _read_number(manifest, "width_scale")
		if sheet.width_scale <= 0.0:
			push_error("SpriteVfx：%s 的 width_scale 不合法" % manifest_path)
			return null
	sheet.tint = str(manifest.get("tint", ""))
	sheet.texture = texture
	sheet.texture_size = texture_size
	sheet.cell_size = cell_size
	sheet.pivot = pivot
	for index: int in (frames as Array).size():
		var entry: Variant = (frames as Array)[index]
		if typeof(entry) != TYPE_DICTIONARY:
			push_error("SpriteVfx：%s 第 %d 格不是物件" % [manifest_path, index])
			return null
		var frame: Dictionary = entry
		var placement: Variant = frame.get("sheet")
		var duration: Variant = frame.get("duration")
		if typeof(placement) != TYPE_DICTIONARY or typeof(duration) != TYPE_DICTIONARY:
			push_error("SpriteVfx：%s 第 %d 格缺 sheet 或 duration" % [manifest_path, index])
			return null
		var origin := Vector2(_read_number(placement, "x"), _read_number(placement, "y"))
		var size := Vector2(_read_number(placement, "width"), _read_number(placement, "height"))
		if size != cell_size:
			push_error("SpriteVfx：%s 第 %d 格大小跟畫布不同，只支援 grid 版素材" % [manifest_path, index])
			return null
		if origin.x < 0.0 or origin.y < 0.0 \
				or origin.x + size.x > texture_size.x or origin.y + size.y > texture_size.y:
			push_error("SpriteVfx：%s 第 %d 格超出圖片範圍" % [manifest_path, index])
			return null
		var numerator := _read_number(duration, "numerator_ms")
		var denominator := _read_number(duration, "denominator")
		if numerator <= 0.0 or denominator <= 0.0:
			push_error("SpriteVfx：%s 第 %d 格的停留時間不合法" % [manifest_path, index])
			return null
		sheet.cell_origins.append(origin)
		sheet.durations.append(numerator / denominator / 1000.0)
	return sheet


## 讀兩個數字的陣列；格式不對回傳 (-1, -1)，讓呼叫的人擋掉。
static func _read_vec2(value: Variant) -> Vector2:
	if typeof(value) != TYPE_ARRAY:
		return Vector2(-1.0, -1.0)
	var pair: Array = value
	if pair.size() != 2 or not _is_number(pair[0]) or not _is_number(pair[1]):
		return Vector2(-1.0, -1.0)
	return Vector2(float(pair[0]), float(pair[1]))


## 讀物件裡的一個數字；缺了或不是數字回傳 -1，讓呼叫的人擋掉。
static func _read_number(data: Dictionary, key: String) -> float:
	var value: Variant = data.get(key)
	if not _is_number(value):
		return -1.0
	return float(value)


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
