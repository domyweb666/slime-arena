class_name CrowdMeter
extends Control
## 歡呼條：時間牌右邊細細一條，前面一個舉手的小人。滿了閃一下。有人的名字、血條在下面就變淡。
## 條子跟頭上的血條同一種畫法（Kit.draw_bar），黃色。
## 玩家撿到戰鼓時，跳斬搖桿也在這裡改成「可以跳」，上面用原本的格子圓點畫還剩幾下。

## 條子多大（含描邊與底下的厚度）。
const BAR_SIZE := Vector2(112.0, 20.0)
const ICON_WIDTH := 22.0
const ICON_GAP := 8.0
const TIMER_GAP := 14.0
const HEIGHT := 28.0
## 時間牌上的字的中心離牌子上緣多遠：條子對齊那裡（牌子下面有一截厚度，不能對齊整塊的正中間）。
const TIMER_TEXT_CENTER := 27.0
const FLASH_TIME := 0.7
const FLASHES := 3.0
## 條子追上數字一秒走多少；有人在下面時多淡、淡多快。
const FILL_SPEED := 1.6
const COVER_ALPHA := 0.4
const FADE_SPEED := 6.0

var _crowd: CrowdDirector
var _timer: Control
var _overlay: WorldOverlay
var _stick: TouchStick
var _player: SlimeCharacter
var _match: MatchManager
var _shown := 0.0
var _flash_left := 0.0


static func create(crowd: CrowdDirector, timer: Control, overlay: WorldOverlay, stick: TouchStick, player: SlimeCharacter, match_manager: MatchManager) -> CrowdMeter:
	var made := CrowdMeter.new()
	made.name = "CrowdMeter"
	made._crowd = crowd
	made._timer = timer
	made._overlay = overlay
	made._stick = stick
	made._player = player
	made._match = match_manager
	return made


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(ICON_WIDTH + ICON_GAP + BAR_SIZE.x, HEIGHT)
	_crowd.filled.connect(func() -> void:
		_flash_left = FLASH_TIME
		_shown = 0.0
	)


func is_flashing() -> bool:
	return _flash_left > 0.0


func _process(delta: float) -> void:
	visible = _match.is_running()
	if not visible:
		return
	# 跟著時間牌走：瀏海、轉向、「突然死亡」變寬都不用另外算。
	var plate := _timer.get_global_rect()
	global_position = Vector2(plate.end.x + TIMER_GAP, plate.position.y + TIMER_TEXT_CENTER - HEIGHT * 0.5)
	_flash_left = maxf(_flash_left - delta, 0.0)
	_shown = move_toward(_shown, _crowd.cheer, FILL_SPEED * delta)
	var wanted := COVER_ALPHA if _overlay.covers_someone(get_global_rect()) else 1.0
	modulate.a = move_toward(modulate.a, wanted, FADE_SPEED * delta)
	_show_free_slashes()
	queue_redraw()


## 戰鼓：接下來幾下不用等，搖桿不畫冷卻，頭上的圓點是還剩幾下。敲完 GameHUD 自己會改回來。
func _show_free_slashes() -> void:
	var left := _player.slash.free_left
	if left <= 0:
		return
	_stick.cooldown_seconds = 0.0
	_stick.cooldown_ratio = 0.0
	_stick.charge_slots = RunData.drop(&"drum")["slashes"]
	_stick.charges = left
	_stick.charge_progress = 0.0


func _draw() -> void:
	var flash := is_flashing() and fmod((FLASH_TIME - _flash_left) / FLASH_TIME * FLASHES, 1.0) < 0.6
	var color := KitColors.WHITE if flash else KitColors.NUMBER
	_draw_fan(color)
	var bar := Rect2(Vector2(ICON_WIDTH + ICON_GAP, (HEIGHT - BAR_SIZE.y + Kit.BAR_DEPTH) * 0.5), BAR_SIZE)
	Kit.draw_bar(self, bar, 1.0 if is_flashing() else _shown, color)


## 舉著兩隻手的觀眾：先畫粗的深色當描邊，再畫亮的。
func _draw_fan(color: Color) -> void:
	var c := Vector2(ICON_WIDTH * 0.5, HEIGHT * 0.5)
	var arms := PackedVector2Array([c + Vector2(-8.0, -9.0), c + Vector2(-4.5, 3.0), c + Vector2(4.5, 3.0), c + Vector2(8.0, -9.0)])
	for pass_index in 2:
		var ink := pass_index == 0
		var tone := KitColors.OUTLINE if ink else color
		var grow := 2.0 if ink else 0.0
		draw_polyline(arms, tone, 4.0 + grow * 2.0, true)
		draw_circle(c + Vector2(0.0, -5.0), 4.2 + grow, tone, true, -1.0, true)
		draw_rect(Rect2(c + Vector2(-4.5, 2.0), Vector2(9.0, 9.0)).grow(grow), tone)
