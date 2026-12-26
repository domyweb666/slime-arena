extends Hazard
## 尖刺牆：沿整圈圍牆內側兩排削尖的木樁朝場內。被打飛撞上牆就扣血，一次擊飛每人最多扣一次；走路碰到不扣。
## 只算圍牆，場內的石頭沒有尖刺。樣子由程式拼（HazardMesh），圓的、橢圓的場地都照牆的弧線排。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")

## 撞的地方離圍牆這麼近才算撞上尖刺（場內的石頭不算）。
const WALL_REACH := 0.3
## 兩排木樁：下排平平朝場內、上排斜斜立著（都避開 42 度：鏡頭順著看過去，那個角度的木樁只剩一個點）。隔多遠一根、多長、多粗、往上翹幾度、底離地多高、底離牆多遠。
const ROWS: Array[Dictionary] = [
	{"gap": 0.60, "length": 0.86, "radius": 0.115, "lift": 4.0, "height": 0.40, "back": 0.16},
	{"gap": 0.60, "length": 1.20, "radius": 0.120, "lift": 74.0, "height": -0.05, "back": -0.06},
]
## 每根隨便歪幾度、長短差幾成。
const WOBBLE_DEG := 8.0
const LENGTH_SPREAD := 0.12
const BARK := Color("5a3a26")
const CUT := Color("c49a68")
const TIP := Color("94241c")
const SEED := 20261226
## 切成幾段：畫面外的不用畫，被撞到的那一段會往前刺一下。
const SECTORS := 16
const JAB := 0.16
const JAB_TIME := 0.22
## 扎到時噴出來的木屑。
const CHIP_COLOR := Color("e2b87c")

var _damage: int = RunData.hazard(&"spikes")["damage"]
## 每個人已經算過的是第幾次擊飛。
var _counted: Dictionary[SlimeCharacter, int] = {}
var _sectors: Array[MeshInstance3D] = []


func _ready() -> void:
	_build()


func on_wall_hit(character: SlimeCharacter, at: Vector3, normal: Vector3, _speed: float) -> void:
	if not character.is_alive() or character.is_invulnerable() or ArenaBounds.wall_gap(at) > WALL_REACH:
		return
	var flight := character.knockback.flight
	if _counted.get(character, -1) == flight:
		return
	_counted[character] = flight
	_show_stab(at, normal)
	var attacker := character.knockback.launcher()
	if attacker == null:
		attacker = character.ring_out_killer()
	if attacker != null and attacker != character:
		character.receive_light_hit(attacker, _damage, normal)
	elif _damage >= character.health.hp:
		# 沒有人把他打過來（被炸彈炸飛、被盾彈開）：不算任何人的。
		character.die_in_hazard()
	else:
		character.health.take_damage(_damage)
		character.visual.flash()
		GameEvents.zone_burned.emit(character, _damage)


func _show_stab(at: Vector3, normal: Vector3) -> void:
	var chips := ParticleBurst.Spec.new()
	chips.color = CHIP_COLOR
	chips.amount = 16
	chips.speed_min = 3.0
	chips.speed_max = 8.0
	chips.direction = (normal + Vector3.UP * 0.7).normalized()
	chips.spread = 50.0
	chips.size = 0.15
	ParticleBurst.spawn(self, at + Vector3.UP * 0.8, chips)
	Sfx.play(&"heavy_hit", -3.0, 1.35)
	var sector := _sectors[_sector_of(at)]
	var tween := sector.create_tween()
	tween.tween_property(sector, ^"position", normal * JAB, JAB_TIME * 0.25).set_ease(Tween.EASE_OUT)
	tween.tween_property(sector, ^"position", Vector3.ZERO, JAB_TIME * 0.75).set_ease(Tween.EASE_IN_OUT)


func _sector_of(at: Vector3) -> int:
	return posmod(floori(Vector2(at.x, at.z).angle() / TAU * SECTORS), SECTORS)


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var made: Array = []
	for i in SECTORS:
		made.append(HazardMesh.new())
	var ring := ArenaBounds.walk_rim(ArenaBounds.half, Vector3.RIGHT)
	var around: float = ring["length"]
	for r in ROWS.size():
		var row := ROWS[r]
		var count := roundi(around / float(row["gap"]))
		for i in count:
			# 上下兩排錯開半根。
			var rim := ArenaBounds.point_on_rim(ring, around * (i + 0.5 * r) / count)
			var inward := ArenaBounds.inward(rim)
			var level := inward.rotated(Vector3.UP, deg_to_rad(rng.randf_range(-WOBBLE_DEG, WOBBLE_DEG)))
			var lift := deg_to_rad(float(row["lift"]) + rng.randf_range(-WOBBLE_DEG, WOBBLE_DEG))
			var base := rim - inward * float(row["back"]) + Vector3.UP * float(row["height"])
			made[_sector_of(rim)].stake(
				base, level * cos(lift) + Vector3.UP * sin(lift), float(row["length"]) * rng.randf_range(1.0 - LENGTH_SPREAD, 1.0 + LENGTH_SPREAD),
				row["radius"], BARK.lightened(rng.randf() * 0.12), CUT.darkened(rng.randf() * 0.12), TIP
			)
	for i in SECTORS:
		var sector: MeshInstance3D = made[i].instance("Stakes%d" % i)
		add_child(sector)
		_sectors.append(sector)
