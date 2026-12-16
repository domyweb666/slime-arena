extends Node
## 戰鬥事件匯流排（autoload 名稱：GameEvents）。
## 戰鬥邏輯只管發事件；特效、音效、HUD、計分各自來聽，彼此不互相認識。

## 放開搖桿、開始蓄勢。target 是鎖定的落點。
signal slash_started(character: SlimeCharacter, target: Vector3)
## 蓄勢結束、離地。
signal slash_jumped(character: SlimeCharacter)
## 落地。victims 是這一下打中的人，kills 是其中被打死幾個。
signal slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, kills: int)
## 想出手但還在冷卻。
signal slash_denied(character: SlimeCharacter)
## 有人被打中。lethal = 這一下致命。
signal character_hit(victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, lethal: bool)
## 有人死亡（命中當下就發，計分用）。
signal character_died(victim: SlimeCharacter, killer: SlimeCharacter)
## 死亡停頓結束、身體爆開的那一刻（特效用）。
signal death_burst(victim: SlimeCharacter, direction: Vector3)
signal character_respawned(character: SlimeCharacter)
## 撿到技能書。book_type 是 SkillBook.Type。
signal book_acquired(character: SlimeCharacter, book_type: int)
## 在安全區外被扣血。
signal zone_damaged(victim: SlimeCharacter, damage: int)
## 撿到問號箱、抽到道具。item_type 是 PowerItem.Type。
signal item_acquired(character: SlimeCharacter, item_type: int)
## 用掉身上的道具。
signal item_used(character: SlimeCharacter, item_type: int)
## 果凍護盾擋下一次跳斬（defender 的護盾破掉，attacker 被彈開）。
signal shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter)
## 兩隻跳斬在空中撞到（還沒往下砸的時候）。at 是撞到的位置（含高度）。
signal air_clashed(first: SlimeCharacter, second: SlimeCharacter, at: Vector3)
## 有人踩到黏液地雷被黏住。
signal mine_triggered(victim: SlimeCharacter, placer: SlimeCharacter, at: Vector3)
