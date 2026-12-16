# 交接便條（2026-12-16）

## 現在在哪

跳斬大戰（Slime Arena）第一版單機戰鬥原型做完，規格 Phase 1–6 都在。機器測試全過，**等多米親手玩、回饋手感**。清單在 `.vibe/操作清單-待驗.md`。

## 環境

- Godot 用 `E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64.exe`（console 版同資料夾）。多米的 Downloads 裡另有 4.8 的 zip，沒解開、沒用。
- 開遊戲：`Godot --path E:\跳斬大戰`。進編輯器加 `-e`。
- 改完程式先跑 `--headless --path . --import` 再跑，class_name 才會更新。
- 自動試玩：`-- --autotest`（操作、戰鬥、搖桿、打到結束，48 項）與 `-- --autotest --timeup`（跑滿 180 秒、再來一局，10 項）。會開視窗，截圖存 `.autotest/`。測試時真實滑鼠別在視窗上亂晃。

## 架構一句話版

- 數值全在 `resources/game_config.tres`（定義在 `game_config.gd`），程式從 `Cfg.data` 讀。
- `SlimeCharacter` 是角色本體，玩家與 AI 共用；底下掛 `PlayerController` 或 `AIController`，兩者都只呼叫 `move_input` 與 `JumpSlash.begin_aim / update_aim / release`。
- 戰鬥只發事件到 `GameEvents`；特效與音效（`ImpactFeedback`）、HUD、計分（`MatchManager`）、復活（`RespawnManager`）各自聽。
- Hit Stop 是每隻角色自己的凍結計時（`HitStop`），不動 `Engine.time_scale`。只有擊殺慢動作會動全域時間，而且只在玩家有參與時。
- 場景檔都只有根節點加腳本，子節點在 `_ready` 用程式建。

## 踩到的坑

- Godot 4.7 內建一個叫 `VirtualJoystick` 的節點，自訂類別不能同名，所以搖桿類別叫 `TouchStick`（檔名仍是 `virtual_joystick.gd`）。
- Control 加進場景樹之後設 `position` 是相對父節點左上角，會無視錨點。要靠右、靠下的東西用 `offset_*`。
- CPUParticles3D 要貼地往四周噴：方向取水平、spread 180、flatness 接近 1。方向取朝上會變成往天上噴。

## 我替你選的（規格沒寫清楚的地方）

1. **橫向畫面**。雙搖桿遊戲預設橫拿，基準 1280×720。
2. **鏡頭俯角 56 度**，不是正上方。正上方看不出跳起來的高度。`camera_pitch_deg` 可調。
3. **敵人起跳後地上會出現紅色落點圈**，讓你能躲。不想要就把 `show_enemy_landing_marker` 關掉。
4. **空中的人也會被打到**。兩人對跳，先落地的贏。
5. **冷卻從放開的那一刻開始算**。蓄勢中被打斷，冷卻照扣。
6. **擊飛落地後暈 0.18 秒**（規格說先建眩暈狀態）。
7. **復活點挑離其他人最遠的那個固定點**，沒做復活無敵（規格列為未來）。
8. **AI 打最近的人**，不分玩家或其他 AI，所以是四人混戰。
9. **擊殺慢動作 0.3 秒**（規格說可以有）。不要就把 `kill_slowmo_scale` 設成 1。
10. **音效是程式合成的暫代品**，之後換正式音檔只改 `sfx.gd` 的 `_build_all()`。
11. 規格結構裡的 `skills/JumpSlash.tscn` 沒做成場景，跳斬是掛在角色底下的元件（`jump_slash.gd`）。

## 沒做、沒驗

- 沒裝到真手機。iOS 要 Mac 或 CI，Android 要匯出範本與 SDK，都還沒設。
- 手機瀏海安全區沒處理，搖桿只留了固定邊距。
- 第二階段功能（技能書、瞬發跳斬、草叢、縮圈、連線）都沒動，也沒預留多餘架構。
- gdlint 與 pre-commit 沒裝。

## 下一步

1. 多米玩，照 `.vibe/操作清單-待驗.md` 回饋手感。
2. 依回饋調 `game_config.tres` 的數字，或改 `impact_feedback.gd`、`slime_animation.gd`。
3. 手感過關後，再決定先上手機實機還是先做第二階段哪一項。
