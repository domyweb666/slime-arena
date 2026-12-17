class_name ImpactRing
extends Node3D
## 打擊感用的「往外擴的一圈」：起跳、落地、命中、擊殺都用它，兩種畫風共用（不靠貼圖，卡通、平塗都看得到）。
## 一圈是兩層 GroundRing：底下一層描邊色（比色圈寬一點），上面一層色圈，照平塗規格有深色描邊。
## 平貼地面（GROUND）或面向鏡頭（FACING，命中時墊在被打的人後面的亮圈）。
## 時間跟一般 _process 的 delta 走（擊殺慢動作會一起變慢），播完自己消失。
## 一次事件只生一兩個，不是每幀生，所以不用池。

enum Facing { GROUND, CAMERA }

## 貼地的圈離地多高：蓋過落點圈（0.07）與腳下圈。
const GROUND_HEIGHT := 0.08
## 畫在落點圈（2）、腳下圈（1）上面。
const RENDER_PRIORITY := 3


## 一圈怎麼擴：半徑、線寬（公尺）從 from 變到 to，播 life 秒；最後 fade_from 那段淡掉。
class Spec:
	extends RefCounted
	var radius_from := 0.2
	var radius_to := 2.0
	var width_from := 0.4
	var width_to := 0.06
	var life := 0.3
	var color := Color.WHITE
	## 圈裡面填一層顏色（fill_alpha 0 = 不填）；fill_color 沒設（透明）就跟色圈同色。
	var fill_alpha := 0.0
	var fill_color := Color(0, 0, 0, 0)
	## 描邊比色圈兩邊各寬多少（公尺）；0 = 不描邊。
	var ink_width := 0.05
	var ink_color := Color("2D1F25")
	## 播到幾成開始淡出。
	var fade_from := 0.55
	## 半徑變化的緩動次方（越大越「一下子就衝出去」）。
	var ease_power := 2.6
	var facing := Facing.GROUND


var spec: Spec
var _ink: GroundRing
var _ring: GroundRing
var _age := 0.0


## 在 parent 底下放一圈。GROUND 時 at 的高度不管，一律貼地；CAMERA 時 at 是圈心（含高度）。
static func spawn(parent: Node, at: Vector3, ring_spec: Spec) -> ImpactRing:
	if parent == null or not parent.is_inside_tree():
		push_error("ImpactRing：parent 不在場景裡，沒辦法播")
		return null
	if ring_spec.life <= 0.0 or ring_spec.radius_to <= 0.0:
		push_error("ImpactRing：時間或半徑不合法（life %.2f、radius_to %.2f）" % [ring_spec.life, ring_spec.radius_to])
		return null
	var ring := ImpactRing.new()
	ring.name = "ImpactRing"
	ring.spec = ring_spec
	ring.position = at
	if ring_spec.facing == Facing.GROUND:
		ring.position.y = GROUND_HEIGHT
	parent.add_child(ring)
	return ring


func _ready() -> void:
	assert(spec != null, "ImpactRing 要用 ImpactRing.spawn() 生出來")
	if spec.facing == Facing.CAMERA:
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			push_error("ImpactRing：場景裡沒有鏡頭，面向鏡頭的圈擺不正")
		else:
			# PlaneMesh 的法線是 +Y；轉 90 度讓它朝鏡頭（鏡頭的 +Z）。
			global_basis = camera.global_basis * Basis(Vector3.RIGHT, PI * 0.5)
	if spec.ink_width > 0.0:
		_ink = _make_ring()
	_ring = _make_ring()
	_apply(0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= spec.life:
		queue_free()
		return
	_apply(_age / spec.life)


## 現在播到幾成（0～1，測試用）。
func progress() -> float:
	return clampf(_age / spec.life, 0.0, 1.0)


func _make_ring() -> GroundRing:
	var ring := GroundRing.new()
	ring.material.render_priority = RENDER_PRIORITY
	add_child(ring)
	return ring


func _apply(t: float) -> void:
	var grow := 1.0 - pow(1.0 - t, spec.ease_power)
	var radius := lerpf(spec.radius_from, spec.radius_to, grow)
	var width := minf(lerpf(spec.width_from, spec.width_to, t), radius)
	var opacity := 1.0
	if t > spec.fade_from:
		opacity = 1.0 - (t - spec.fade_from) / maxf(1.0 - spec.fade_from, 0.001)
	_ring.set_radius(radius)
	_ring.set_ring_width(width / radius)
	var fill := spec.fill_color if spec.fill_color.a > 0.0 else spec.color
	_ring.set_colors(spec.color, Color(fill, spec.fill_alpha))
	_ring.set_fill_ratio(1.0 if spec.fill_alpha > 0.0 else 0.0)
	_ring.set_opacity(opacity)
	if _ink != null:
		var ink_radius := radius + spec.ink_width
		_ink.set_radius(ink_radius)
		_ink.set_ring_width(minf((width + spec.ink_width * 2.0) / ink_radius, 1.0))
		_ink.set_colors(spec.ink_color, Color(0, 0, 0, 0))
		_ink.set_fill_ratio(0.0)
		_ink.set_opacity(opacity)
		# 描邊那層先畫、色圈蓋上去（同一個 render_priority 時透明物件照距離排，不保證順序）。
		_ink.material.render_priority = RENDER_PRIORITY
		_ring.material.render_priority = RENDER_PRIORITY + 1
