class_name BoonEffect
extends Node
## 「打進羅馬」這一趟帶的跳斬強化，在一場對戰裡的那一份（Boons.apply 掛在玩家底下，一場一個）。
## 五個強化都是原本的技能書，書本身的效果還是 JumpSlash、DamageSystem 在算；這裡只管「把哪本書放在身上、放多久」，
## 以及現在的跳斬（存兩格、砸中還一格）下，照原本的書會沒感覺或太強的那三個多出來的部分：
##   二段：書照舊（花了格子的那一跳落地後，送一次不用等的）。多的：送的那一跳圈比較大（second_radius）。
##   致命：這一場第一下砸中人的跳斬，圈裡的小兵直接倒下（書的效果），用掉就沒了。
##         圈裡有頭目或帶隊的人時，那一下把書收起來、改成扣 big_hit 的血（頭目不會一下就倒）。
##   連鎖：書照舊（落地打倒人補滿）。多的：算在自己頭上的打倒（撞牆、出圈、掉洞也算）都補滿，而且接下來 fast_jumps 跳是瞬發。
##   瞬發：書照舊（一按就到）。少的：每隔 every 秒書才回到身上一次，跳掉一次瞬發就重新等。
##         整場都有、或「存滿才有」（砸中會還格子，等於一直有）的話對手完全躲不掉，代打量出來 60 場贏 57、58 場。
##   震盪：落地多暈 stun 秒，一個人一個人算，跟牌、招式的震暈用同一個限制（StatusLimits.DAZED）：正暈著、剛醒 1 秒內的人不會再被暈。
##         書自己那一份是每一下都暈、沒有限制（GameConfig.shock_stun_time，舊模式在用，不動），真人可以把同一個人一路暈到倒，
##         所以落地那一幀先把書收起來不讓它算，算完再放回身上。
## 身上的書就是「下一跳有沒有強化」：HUD 的書單、頭上的色點都看身上的書；這裡再加腳下一圈強化的顏色，強化發動的那一跳落地多一圈。
## 沒帶強化的人身上沒有這個節點，跳斬跟原本一模一樣。

## 比所有角色都晚跑：落地那一幀要等大家都動完，才看圈裡有沒有頭目（落地的傷害是那一幀最後才一起算）。
const PRIORITY := 100
## 看圈裡有沒有頭目時多抓這麼寬（公尺）：寧可把剛好在圈外的頭目算進來，不能漏掉真的會被砸到的。
const BIG_MARGIN := 0.5
const RING_SHADER := preload("res://shaders/style2/glow_ring.gdshader")
## 腳下那一圈：半徑是身體的幾倍、線多粗、離地多高。
const FOOT_RATIO := 2.3
const FOOT_STEP := 0.35
const FOOT_WIDTH := 0.11
const FOOT_HEIGHT := 0.045
## 落地多的那一圈：從攻擊圈的幾倍擴到幾倍、播幾秒、線多粗、離地多高。
const PULSE_FROM := 0.55
const PULSE_TO := 1.2
const PULSE_TIME := 0.42
const PULSE_WIDTH := 0.16
const PULSE_HEIGHT := 0.09

var id: StringName
var book: SkillBook.Type

var _character: SlimeCharacter
var _data: Dictionary
var _color: Color
var _foot: GroundRing
var _last_state := SlimeCharacter.State.FREE
## 這一跳落地要不要多一圈（起跳那一刻決定）。
var _show_landing := false
## 二段：圈放大中，這是放大前的半徑；沒放大是 -1。
var _radius_before := -1.0
## 致命：還沒用掉；這一下改成扣一大段血（傷害換掉中，這是換掉前的數字；沒換是 -1）。
var _lethal_left := false
var _damage_before := -1
## 連鎖：接下來還有幾跳是瞬發。
var _fast_left := 0
## 瞬發：還要等幾秒才又有。
var _instant_wait := 0.0
## 這個強化現在要放在身上的書（_hold）。
var _held: Array[SkillBook.Type] = []


static func attach(character: SlimeCharacter, data: Dictionary) -> BoonEffect:
	var effect := BoonEffect.new()
	effect.name = "BoonEffect"
	effect.id = data["id"]
	effect.book = data["book"]
	effect._data = data
	character.add_child(effect)
	return effect


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "BoonEffect 必須掛在 SlimeCharacter 底下")
	process_priority = PRIORITY
	_color = SkillBook.color(book)
	_lethal_left = book == SkillBook.Type.LETHAL
	_hold(true)
	_last_state = _character.state
	_build_foot()
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.character_died.connect(_on_character_died)


## 下一跳有強化（腳下那一圈亮不亮）：震盪每一跳都有；瞬發是等到了的時候；二段是手上有送的那一跳；致命是還沒用掉；連鎖是打倒人之後的那幾跳。
func next_jump_boosted() -> bool:
	match book:
		SkillBook.Type.INSTANT:
			return _instant_ready()
		SkillBook.Type.DOUBLE:
			return _character.slash.has_followup()
		SkillBook.Type.LETHAL:
			return _lethal_left
		SkillBook.Type.CHAIN:
			return _fast_left > 0
	return true


## 致命還在不在（測試、畫面用）。
func lethal_left() -> bool:
	return _lethal_left


func _process(delta: float) -> void:
	var state := _character.state
	# 落地那一幀（角色已經落地、傷害還沒算）：致命要先看圈裡有沒有頭目。
	if _lethal_left and state == SlimeCharacter.State.RECOVERY and _last_state == SlimeCharacter.State.AIRBORNE:
		_soften_for_big_foe()
	# 震盪也在這一幀把書先收起來：暈不暈改由 _on_slash_landed 一個一個看。
	if book == SkillBook.Type.SHOCK and state == SlimeCharacter.State.RECOVERY and _last_state == SlimeCharacter.State.AIRBORNE:
		_hold(false)
	_last_state = state
	if book == SkillBook.Type.INSTANT:
		_instant_wait = maxf(_instant_wait - delta, 0.0)
		if _instant_ready() != _character.inventory.has_book(book):
			_hold(_instant_ready())
	_foot.visible = _character.is_alive() and next_jump_boosted()


func _on_slash_started(character: SlimeCharacter, _target: Vector3) -> void:
	if character != _character:
		return
	# 這一跳的圈、快慢在發這個訊號之前就定好了，所以這裡改的都是下一跳的。
	_show_landing = _foot.visible or next_jump_boosted()
	if _radius_before >= 0.0 and not _character.slash.has_followup():
		_character.stats.slash_radius = _radius_before
		_radius_before = -1.0
	if book == SkillBook.Type.INSTANT and _character.slash.is_instant_cast():
		_instant_wait = float(_data["every"])
	if _fast_left > 0:
		_fast_left -= 1
		if _fast_left == 0:
			_hold(true)


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, _kills: int) -> void:
	if attacker != _character:
		return
	if _damage_before >= 0:
		_character.stats.slash_damage = _damage_before
		_damage_before = -1
	if _lethal_left:
		# 打空（或被盾擋掉）不算用掉：書放回身上，下一跳還有。
		_lethal_left = victims.is_empty()
		_hold(_lethal_left)
	# 二段：這一跳落地送了一次不用等的，那一次圈放大。
	if book == SkillBook.Type.DOUBLE and _radius_before < 0.0 and _character.slash.has_followup():
		_radius_before = _character.stats.slash_radius
		_character.stats.slash_radius = _radius_before * float(_data["second_radius"])
	# 震盪：被砸中沒倒的人落地多暈 stun 秒；正暈著、剛醒的人不算（限制從現在數到他暈完）。書放回身上。
	if book == SkillBook.Type.SHOCK:
		var stun := float(_data["stun"])
		for victim: SlimeCharacter in victims:
			if victim.is_alive() and victim.limits.add(StatusLimits.Kind.DAZED, Cfg.data.knockback_time + stun):
				victim.add_knockback_stun(stun)
		_hold(true)
	# 震盪、致命要砸中人才算發動，其他的落地就算。
	var needs_hit := book == SkillBook.Type.SHOCK or book == SkillBook.Type.LETHAL
	if _show_landing and not (needs_hit and victims.is_empty()):
		_pulse(center, _character.slash.cast_radius())
	_show_landing = false


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if book != SkillBook.Type.CHAIN or killer != _character or victim == _character or not _character.is_alive():
		return
	_character.slash.cooldown_left = 0.0
	_fast_left = int(_data["fast_jumps"])
	_hold(true, true)
	_pulse(_character.global_position, _character.slash_radius() * 0.7)


## 瞬發這一刻在不在。
func _instant_ready() -> bool:
	return _instant_wait <= 0.0


## 致命那一下的圈裡有頭目或帶隊的人：書先收起來（不然 DamageSystem 會照血量上限扣，一下就倒），這一下改成扣 big_hit。
## 傷害在 _on_slash_landed 還原；沒砸中任何人的話書也在那裡放回去。
func _soften_for_big_foe() -> void:
	var slash := _character.slash
	var reach := slash.cast_radius() + Cfg.data.slash_hit_leniency + BIG_MARGIN
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var foe := node as SlimeCharacter
		if not _character.is_foe(foe) or not foe.is_alive() or not Boons.is_big_foe(foe):
			continue
		if foe.flat_distance_to(slash.cast_target) > reach + foe.extra_radius():
			continue
		_hold(false)
		_damage_before = _character.stats.slash_damage
		_character.stats.slash_damage = maxi(_damage_before, int(_data["big_hit"]))
		return


## 身上放哪幾本書：這個強化的那一本、連鎖打倒人之後多的那本瞬發。
## 一趟可以帶兩個強化（身上兩個 BoonEffect）：各自記自己要放的，合起來才是身上的書，不會互相蓋掉。
func _hold(own: bool, fast := false) -> void:
	_held.clear()
	if own:
		_held.append(book)
	if fast:
		_held.append(SkillBook.Type.INSTANT)
	var books: Array[SkillBook.Type] = []
	for child in _character.get_children():
		var effect := child as BoonEffect
		if effect == null:
			continue
		for held in effect._held:
			if not held in books:
				books.append(held)
	_character.inventory.keep_for_match(books)


func _build_foot() -> void:
	_foot = _make_ring(FOOT_WIDTH, 2)
	_foot.name = "BoonRing"
	_foot.position.y = FOOT_HEIGHT
	# 帶第二個強化時，它的圈畫在外面一圈，兩個顏色都看得到。
	var earlier := _character.get_children().filter(func(child: Node) -> bool: return child is BoonEffect and child != self).size()
	_foot.set_radius(Cfg.data.body_radius * _character.body_scale() * (FOOT_RATIO + FOOT_STEP * earlier))
	_foot.visible = false
	_character.add_child(_foot)


## 強化發動的那一跳落地：多一圈強化的顏色往外擴、淡掉。
func _pulse(at: Vector3, radius: float) -> void:
	var ring := _make_ring(PULSE_WIDTH, 3)
	ring.position = Vector3(at.x, PULSE_HEIGHT, at.z)
	ring.set_radius(radius * PULSE_FROM)
	_character.get_parent().add_child(ring)
	var tween := ring.create_tween()
	tween.tween_method(func(ratio: float) -> void:
		ring.set_radius(radius * lerpf(PULSE_FROM, PULSE_TO, 1.0 - pow(1.0 - ratio, 2.6)))
		ring.set_opacity(1.0 - ratio * ratio)
	, 0.0, 1.0, PULSE_TIME)
	tween.tween_callback(ring.queue_free)


func _make_ring(width: float, priority: int) -> GroundRing:
	var ring := GroundRing.new()
	ring.material.shader = RING_SHADER
	ring.material.render_priority = priority
	ring.set_ring_width(width)
	ring.set_colors(_color, Color(_color, 0.14))
	return ring
