class_name AimIndicator
extends Node3D
## 玩家瞄準跳斬時地上的提示：只有落點一個圈，方向與距離都看它，史萊姆的臉也朝著它。
## 以前的大拱弧與射程圈都拿掉了；史萊姆自己不變形（2026-12-24 多米：預備跳的時候不要形變）。
## 圈的半徑就是這一下的攻擊圈（吃了「變大」、三連斬會跟著變大），中間不填色，看得清楚會砸到誰。
## 放不出來（冷卻中、復活無敵中）換成細的虛線、冷卻色。只讀角色的 JumpSlash 狀態來畫，不參與任何判定。

const TARGET_HEIGHT := 0.06
## 圈線占半徑的比例：放得出來、放不出來。
const READY_RING_WIDTH := 0.085
const BLOCKED_RING_WIDTH := 0.045
## 放不出來時的虛線段數。
const BLOCKED_DASHES := 18.0
const RING_ALPHA := 0.95
## 卡通模式的顏色（平塗模式用 FlatPalette：CREAM、WALL_MID）。
## 奶油白：在卡通的土色地板、平塗的陶土地板上都最亮最清楚，也不會跟角色色、書、問號箱的圈撞色。
const READY_COLOR := Color(1.0, 0.96, 0.86)
const COOLDOWN_COLOR := Color(0.55, 0.58, 0.65)

var _character: SlimeCharacter
var _target_ring: GroundRing


## 放得出來時落點圈的顏色（LandingMarker 自己的落點圈也用這個，放開前後才接得上）。
static func ready_color() -> Color:
	return FlatPalette.CREAM if Art.is_flat() else READY_COLOR


## 放不出來（冷卻中、復活無敵中）的顏色。
static func cooldown_color() -> Color:
	return FlatPalette.WALL_MID if Art.is_flat() else COOLDOWN_COLOR


## 把圈畫成「放得出來」或「放不出來」的樣子。
static func style_ring(ring: GroundRing, ready: bool) -> void:
	var look := LookFx.current()
	if look != null:
		look.style_aim(ring, ready)
		return
	ring.set_ring_width(READY_RING_WIDTH if ready else BLOCKED_RING_WIDTH)
	ring.set_dashes(0.0 if ready else BLOCKED_DASHES)
	ring.set_colors(Color(ready_color() if ready else cooldown_color(), RING_ALPHA), Color(ready_color(), 0.0))


func setup(character: SlimeCharacter) -> void:
	_character = character


func _ready() -> void:
	assert(_character != null, "AimIndicator 要先呼叫 setup() 再加進場景")
	_target_ring = GroundRing.new()
	_target_ring.name = "TargetRing"
	_target_ring.material.render_priority = 1
	add_child(_target_ring)
	visible = false


func _process(_delta: float) -> void:
	var slash := _character.slash
	visible = slash.is_aiming and _character.is_alive()
	if not visible:
		return
	style_ring(_target_ring, _character.can_slash())
	_target_ring.global_position = Vector3(slash.aim_target.x, TARGET_HEIGHT, slash.aim_target.z)
	# 下一下的攻擊圈（「變大」、三連斬都會放大）。
	_target_ring.set_radius(slash.next_cast_radius())
