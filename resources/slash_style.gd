class_name SlashStyle
extends RefCounted
## 跳斬手感樣張（2026-12-25 多米：「目前的跳斬不夠帥」「砸下去沒力」）。四種可以當場切：
## 0 現在的／1 重摔（只改節奏與打擊感）／2 裂地（再加砸地的餘波）／3 蓄力（再加按住蓄力）。
## 全場所有人（玩家與電腦）用同一種。傷害、半徑、冷卻、存兩格四種都一樣（蓄力的那一下除外）。
## 選定之後只要改下面的 DEFAULT 就全面套用；試跳場（scenes/debug/SlashLab.tscn）用鍵盤 0～3 改 current。
## 這裡只放樣張自己的數字，原本的數字還是在 GameConfig。

enum Kind { CURRENT, HEAVY, CRACK, CHARGE }

## 正式遊戲用哪一種。多米 2026-12-26 試跳後選 1 重摔。
const DEFAULT := Kind.HEAVY
const NAMES: Array[String] = ["0 現在的", "1 重摔", "2 裂地", "3 蓄力"]

## ── 1 重摔：節奏（秒）──
## 蹲下舉劍的準備。
const WINDUP := 0.22
## 上升 = 基本 + 距離 × 每公尺；最高點停頓；下墜 = 基本 + 距離 × 每公尺（比上升短，像被重量拉下去）。
const RISE_BASE := 0.17
const RISE_PER_UNIT := 0.012
const HANG := 0.1
const FALL_BASE := 0.1
const FALL_PER_UNIT := 0.004
## 落地收招一共多久；其中前面這段是劍砸在地上不動。
const RECOVERY := 0.3
const SLAM_HOLD := 0.12
## 上升、停頓結束時，水平各飛完幾成（剩下的在下墜時斜斜撲過去）。
const RISE_TRAVEL := 0.58
const HANG_TRAVEL := 0.63
## 上升、下墜曲線的次方；停頓中高度沉到幾成；下墜一開始就帶的速度占比。
const RISE_POWER := 2.4
const FALL_POWER := 2.6
const FALL_KICK := 0.12
const HANG_SAG := 0.97
## 身體往面向倒幾弧度：最高點後仰、下墜前撲、砸地壓低。
const LEAN_HANG := -0.38
const LEAN_FALL := 0.5
const LEAN_SLAM := 0.3
## 整個畫面頓一下（真實秒數）：打中、打倒。只有玩家有參與的那一下才頓；頓的時候時間剩幾成；兩次至少隔幾秒（人多不會一直頓）。
const FREEZE_HIT := 0.06
const FREEZE_KILL := 0.09
const FREEZE_SCALE := 0.05
const FREEZE_GAP := 0.25
## 鏡頭往下頓一下（公尺）：打空、打中、打倒。
const KICK_MISS := 0.1
const KICK_HIT := 0.32
const KICK_KILL := 0.45
## 被打的人：閃白蓋多濃（另外再多歪一下，力道跟原本那一下一樣）。
const FLASH_ALPHA := 0.9

## ── 2 裂地 ──
## 打倒人整個畫面頓多久（取代上面的 FREEZE_KILL）。
const CRACK_FREEZE_KILL := 0.12
## 地上的裂痕留幾秒、最後幾秒淡掉；場上最多幾塊（超過就收最舊的）。
const CRACK_LIFE := 1.8
const CRACK_FADE := 0.7
const CRACK_MAX := 12
## 塵土衝擊波擴到攻擊半徑要幾秒；一圈幾團（十個人時照 ImpactFeedback.effect_amount 減）。
const WAVE_TIME := 0.28
const WAVE_PUFFS := 20
## 碎石幾塊、彈多高（公尺／秒）。
const ROCKS := 7
const ROCK_SPEED := 6.5
## 被打飛：一開始衝多猛（曲線的次方，原本是 2；越大一開始越快、後面越慢，落點不變）、彈多高（公尺，原本看 GameConfig.knockback_height）。
const KNOCK_POWER := 3.4
const KNOCK_HEIGHT := 2.3
## 打倒的人飛出去的力道是原本的幾倍（只是倒地的樣子，不影響勝負）。
const DEATH_PUSH_SCALE := 1.35
## 刀光（重摔也有）：一個點留幾秒、最不透明多少。
const SWORD_TRAIL_LIFE := 0.16
const SWORD_TRAIL_ALPHA := 0.75

## ── 3 蓄力 ──
## 按住超過這麼久才開始算蓄力（短短按一下就是普通跳斬）；之後再按這麼久蓄滿。
const CHARGE_DELAY := 0.2
const CHARGE_FULL := 0.8
## 蓄滿時：跳得遠幾成、攻擊圈大幾成、打飛遠幾成、跳得高幾成（再高，跳最遠時人會飛出畫面上緣）。傷害不加。
const CHARGE_RANGE := 0.3
const CHARGE_RADIUS := 0.5
const CHARGE_KNOCK := 0.5
const CHARGE_HEIGHT := 0.1
## 蓄滿時跑速剩幾成；蓄滿時蹲下準備縮短到幾秒（人已經蹲好了）。
const CHARGE_MOVE := 0.45
const CHARGE_WINDUP := 0.1
## 蓄到幾成以上算「滿」（落地多一圈、多一輪碎石、頓比較久）。
const CHARGE_FULL_FROM := 0.95
const CHARGE_FREEZE_FULL := 0.1

static var current: int = DEFAULT


## 1 以上：重摔的節奏與打擊感。
static func heavy() -> bool:
	return current >= Kind.HEAVY


## 2 以上：裂痕、衝擊波、碎石、打飛更猛、劍的殘影。
static func cracking() -> bool:
	return current >= Kind.CRACK


## 3：可以按住蓄力。
static func charging() -> bool:
	return current >= Kind.CHARGE


static func set_current(kind: int) -> void:
	assert(kind >= 0 and kind < NAMES.size(), "沒有這種跳斬樣式：%d" % kind)
	current = kind


static func rise_time(distance: float) -> float:
	return RISE_BASE + distance * RISE_PER_UNIT


static func fall_time(distance: float) -> float:
	return FALL_BASE + distance * FALL_PER_UNIT


static func air_time(distance: float) -> float:
	return rise_time(distance) + HANG + fall_time(distance)
