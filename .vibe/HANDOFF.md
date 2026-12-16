# 交接便條（2026-12-16 晚）

## 現在在哪

跳斬大戰（Slime Arena）。第一版原型多米玩過說「目前還 ok」。第二階段的單機功能（復活無敵與隨機復活、縮圈、技能書、草叢隱身）都做完，自動試玩 145 項全過，**多米還沒玩過第二階段**。清單在 `.vibe/操作清單-待驗.md`。

2026-12-16 深夜（6bbae92）素材已套用：地板 Viking Fjord 泥土圖磚（沒用 Adventure Begins，綠草地會跟綠史萊姆、草叢混在一起）、特效 PVFX Foundry 七種（新類別 SpriteVfx，shockwave.gd 刪掉）、音效 Helton Yan's Pixel Combat 十一個。多米中途說「不太有打擊感」「要不要調傾斜角度」「史萊姆外觀要不要渲染」，我做了：鏡頭俯角 56 → 45、命中與死亡特效放大、地板降對比、史萊姆改 shaders/slime.gdshader（圓滑明暗、反光、邊緣透光）。自動試玩 134 + 11 全過，**多米還沒看過也還沒聽過**。
- 素材授權：Pixel Combat 音效整個資料夾找不到授權檔；Viking Fjord 不准把原圖單獨散布。
- 匯出時 export filter 要加 `*.json`（SpriteVfx 執行時讀 manifest.json）。
- 素材 png 的 .import 都手寫成 Lossless、無 mipmap，別讓 Godot 改成 VRAM 壓縮。
- 原本落地會閃一下攻擊範圍白圈，換特效時拿掉了；震波圈與撿書圈不再染角色／書的顏色。

## 環境

- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64.exe`（console 版同資料夾）。
- 開遊戲：`Godot --path E:\跳斬大戰`，進編輯器加 `-e`。
- 新增 class_name 後先跑 `--headless --path . --import`。
- 自動試玩：`-- --autotest`（134 項）與 `-- --autotest --timeup`（11 項）。會開視窗，截圖存 `.autotest/`。偶爾「按 W 往畫面上方走」會因為視窗失焦失敗一次，重跑就過。
- 只有本機 git，沒有遠端。提交要指定檔名，Godot 產生的 `.uid` 要一起帶。

## 架構一句話版

- 數值全在 `resources/game_config.tres`（定義在 `game_config.gd`），程式從 `Cfg.data` 讀。
- `SlimeCharacter` 玩家與 AI 共用；控制器只呼叫 `move_input` 與 `JumpSlash.begin_aim / update_aim / release`。
- 戰鬥只發事件到 `GameEvents`；`ImpactFeedback`（特效音效）、HUD、`MatchManager`、`RespawnManager` 各自聽。
- 第二階段新增：`SafeZone`（縮圈）、`StealthSystem` 與 `GrassPatch`（草叢）、`SkillBook / SkillInventory / BookPickup / BookSpawner`（技能書）。設計定案在 `.vibe/第二階段-實作計畫.md`。
- Hit Stop 是每隻角色自己的凍結計時，不動 `Engine.time_scale`；只有玩家參與的擊殺慢動作會動全域時間。
- 場景檔只有根節點加腳本，子節點在 `_ready` 用程式建。音效目前是 `sfx.gd` 用程式合成的暫代品。

## 踩到的坑

- Godot 4.7 內建 `VirtualJoystick` 節點，自訂搖桿類別叫 `TouchStick`。
- Control 加進樹之後定位用 `offset_*`，用 `position` 會無視錨點。
- CPUParticles3D 要貼地往四周噴：方向取水平、spread 180、flatness 接近 1。
- Git Bash 裡 python 印含 emoji 的字串會因 cp950 報錯（檔案其實已寫入），別印出來。

## 多米講過的話（原話）

- 2026-12-16：「目前還ok，繼續往下做」（玩完第一版）。
- 2026-12-16：「踩到，改成把別人撞開，往邊緣彈開這樣，這樣縮圈才有意義」。我做了「擊飛偏向場地邊緣」，接著他更正：「從落點往外推可以，改回你原樣，只是因為目前推的不明顯，所以我才以為你沒改到」。
  - 現況：方向改回從落點往外（`knockback_edge_bias = 0`，選項留著）；我的解讀是他要推得明顯，所以把擊飛距離 4.6 → 7.0、時間 0.42 → 0.5、高度 1.3 → 1.7。**這組數字他還沒看過。**
- 2026-12-16：給了三個素材資料夾，還沒動（見下一步）。

## 我替多米選的（還沒被他看過）

第一階段 11 項見 git 歷史裡舊版 HANDOFF。第二階段：

1. 技能書是被動效果，撿到就改變你的跳斬（兩支搖桿沒有第三個按鈕）。
2. 技能書定時出現在地上，走過去撿；同一本不能重複撿。
3. 二段跳斬＝一次冷卻內兩下；冷卻本來就好了才出手，存著的那次額外出手作廢。
4. 致命跳斬打中一次就用掉（`lethal_book_single_use`）。
5. 縮圈是圓形：40 秒開始，兩段各縮 25 秒、中間停 25 秒，最後半徑 5；圈外每秒扣 10。開始縮之前不畫圈。
6. 死在圈外不算任何人的擊殺。
7. 同一叢草裡的人互相看得到；在草裡出手或被打，現形 1.5 秒。
8. 復活無敵 1.5 秒，期間打不到也不能出手，瞄準圈是灰的。
9. 五叢草的位置寫在 `arena.gd`。

## 等多米決定的小事

- 躲在草裡的人在圈外被扣血會跳「-10」、撿書時腳下有收縮圈，兩者都會洩漏位置。要不要藏？
- 對戰中常同時有兩三叢草是平的。要不要把草長回來的時間（12 秒）調短，或把壓平的判定收緊？
- 縮圈後留在圈外的書不會消失；人在空中飛過圈外也會被扣血。

## 沒做、沒驗

- 第二階段沒有人玩過，音效沒人聽過。
- 沒裝到真手機，瀏海安全區沒處理。
- 多人連線、好友房間、配對沒動；要開之前先補 security-gate 階段 A。
- gdlint 與 pre-commit 沒裝。

## 下一步

1. 多米試玩新素材、45 度鏡頭、果凍史萊姆，回饋打擊感還差在哪（可再調的：hitstop、shake、特效大小、俯角）。
2. 多米玩第二階段，照 `.vibe/操作清單-待驗.md` 回饋。
3. 之後才談手機實機或連線。
