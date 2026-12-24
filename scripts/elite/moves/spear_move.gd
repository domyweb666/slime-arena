extends LaneMove
## 獵人：丟長矛，射中第一個人就拉到面前。長矛撿回來之前手上沒武器，不能普攻。

## 拉到離自己多遠、花幾秒。
const PULL_GAP := 1.6
const PULL_TIME := 0.35

## 長矛落在哪（撿回來之前）。
var landed_at := Vector3.ZERO


func can_start() -> bool:
	return super() and not _character.limits.has(StatusLimits.Kind.UNARMED)


func _hit(victim: SlimeCharacter) -> bool:
	if _strike(victim, data["damage"], direction) and victim.is_alive():
		victim.pull_to(_character.global_position + direction * PULL_GAP, PULL_TIME, _character)
	rest(data["rest"])
	return true


func rest(seconds: float, is_dizzy := false) -> void:
	landed_at = area.origin + area.direction * front
	_character.limits.clear_kind(StatusLimits.Kind.UNARMED)
	_character.limits.add(StatusLimits.Kind.UNARMED, data["unarmed"])
	super(seconds, is_dizzy)


## 手上沒武器的那段都算破綻。
func is_exposed() -> bool:
	return super() or _character.limits.has(StatusLimits.Kind.UNARMED)
