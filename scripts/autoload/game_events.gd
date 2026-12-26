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
## 普攻開始揮（step 是連擊的第幾下，0～2）。
signal melee_swung(character: SlimeCharacter, step: int)
## 普攻有打中人（一次揮砍只發一次；揮空、只打到護盾不發）。
signal melee_landed(attacker: SlimeCharacter, victims: Array, kills: int)
## 有人被打中。lethal = 這一下致命。
signal character_hit(victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, lethal: bool)
## 有人死亡（命中當下就發，計分用）。
signal character_died(victim: SlimeCharacter, killer: SlimeCharacter)
## 死亡停頓結束、身體爆開的那一刻（特效用）。
signal death_burst(victim: SlimeCharacter, direction: Vector3)
## 開始用成名技；結束（收招、被打斷、死掉）；打中一個人。
signal move_started(character: SlimeCharacter)
signal move_ended(character: SlimeCharacter)
signal move_hit(attacker: SlimeCharacter, victim: SlimeCharacter, damage: int, lethal: bool)
## 玩家的招式（PlayerSkill）：開始放；打出去（victims 是打中的人，可以是空的）；舉盾擋下一下。
signal skill_started(character: SlimeCharacter)
signal skill_landed(attacker: SlimeCharacter, skill_id: String, center: Vector3, victims: Array, kills: int)
signal skill_blocked(defender: SlimeCharacter, attacker: SlimeCharacter)
signal character_respawned(character: SlimeCharacter)
## 撿到技能書。book_type 是 SkillBook.Type。
signal book_acquired(character: SlimeCharacter, book_type: int)
## 落地時人在安全區外，立刻死一次（緊接著就發 character_died）。
## killer 是剛把他打飛出圈的人（擊飛中或落地後 zone_kill_credit_window 秒內）；自己走出去就是 null。
signal zone_killed(victim: SlimeCharacter, killer: SlimeCharacter)
## 撿到問號箱、抽到道具。item_type 是 PowerItem.Type。
signal item_acquired(character: SlimeCharacter, item_type: int)
## 用掉身上的道具。
signal item_used(character: SlimeCharacter, item_type: int)
## 果凍護盾擋下一次跳斬（defender 的護盾破掉，attacker 被彈開）。
signal shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter)
## 兩隻跳斬在空中撞到（還沒往下砸的時候）。at 是撞到的位置（含高度）。
## 連鎖碰撞（實驗規則）：被打飛的 flyer 撞到 victim；attacker 是最一開始出手的人。
signal crash_hit(flyer: SlimeCharacter, victim: SlimeCharacter, attacker: SlimeCharacter, lethal: bool)
## 撞牆反彈（實驗規則）：被打飛的人撞到圍牆彈回來。
signal wall_bounced(character: SlimeCharacter)
signal air_clashed(first: SlimeCharacter, second: SlimeCharacter, at: Vector3)
## 有人踩到黏液地雷被黏住。
signal mine_triggered(victim: SlimeCharacter, placer: SlimeCharacter, at: Vector3)
## 被突然死亡的炸彈炸到。沒有攻擊者。
signal bomb_damaged(victim: SlimeCharacter, damage: int)
## 木箱被跳斬打碎。attacker 是打碎它的人。
signal crate_smashed(attacker: SlimeCharacter, at: Vector3)
