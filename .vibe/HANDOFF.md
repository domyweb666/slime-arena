# Handoff：四種風格可切換、結算 A 版與成就都做進遊戲，等多米玩過選風格

> 2026-12-24 晚。分支 `work/polish-1224`，沒 push、沒併 main。下一版 TestFlight 是 `tf-6`，要多米說了才推；標籤不能打在帶 `[skip ci]` 的提交上。
> 之前的：`.vibe/handoff/archive/2026-12-24-設計稿.md`（同一天的前半）、`2026-12-24-tf5.md`（搶果凍、技能書、美術 B 版）。

## 做完的

- 預備跳不變形、鏡頭稍微跟隨（`camera_follow_*`）、移除樹與小島
- 風格切換：開始畫面左下「風格」鈕，水燈夜 → 木版畫 → 果凍玩具 → 原本，會記住；命令列 `-- --look=classic|night|wood|gummy`。預設 night，自動測試沒指定時用 classic
  - 資料在 `scripts/art/look_skin.gd`（介面）、`look_slime.gd`、`look_arena.gd`、`look_fx.gd`；貼圖由 `tools/art/looks/` 從設計稿截出來
  - 固定場面截圖 `--lookshot`（用法在 `scripts/debug/look_shot.gd` 開頭），切換測試 `--looktest`
- 結算 A「場上慶祝」：`scripts/game/result_stage.gd`、`scripts/ui/game_result.gd`；截圖用 `res://scenes/debug/ResultShot.tscn`
- 成就 15 個：`scripts/game/achievements.gd`（門檻表）、`achievement_*.gd`、`scripts/ui/achievement_page.gd`，存在 `user://progress.cfg`。門檻照 160 場電腦對戰調過：吃到飽 150、整袋灑光 40、飛最遠 80 公尺、冰箱滿了 3000
- 改名、成就入口在開始畫面；趣味獎與 `match_stats.gd` 刪了
- 線上對戰文件 `docs/線上對戰做法-2026-12-24.md`，沒動程式

設計稿畫布 https://claude.ai/artifact/8LCXbsYSQmeg9HWkkDEu1X

## 等多米

- 玩過之後選一個風格；選定後把其他三個的圖與字型拿掉（四種一起包，app 多約 12.8 MB 字型、顯示記憶體多 50～75 MB）
- 成就名稱、條件、結算新句子他還沒逐句看過
- 要不要出 `tf-6`；線上對戰要不要做第一步
- 真機：鏡頭會不會暈、效能、發熱，全部沒驗

## 最後一輪測試（最終版本上跑）

主組 449、時間到 46、電腦對手 10、搶果凍截圖四個風格各 8、成就 101／97、選單搶果凍 129／129、舊玩法 128／128、水燈夜 129，失敗 0。

客群討論（2026-12-24）：我建議主客群國中到二十出頭，風格選水燈夜；多米還沒回。

## 還留著的

- 落地砸中的那一下特效疊得多，會蓋住自己，木版畫最明顯
- 新風格的必殺球、炸彈、強風、草叢火、木箱、決勝特寫沒在遊戲裡看過
- 主組搭 `--look=night` 會失敗 2 項（測試寫死原本的腳下圈與身體位置）
- 站上緣正中間，名字會被時間牌蓋住；16:9 站角落時對角敵人只露出約七成；16:9 的跳斬鈕會遮到右下對手約一半
- 主組偶爾失敗 1～4 項（走過去撿問號箱、邊移動邊瞄準），重跑都過，原因沒證實

## 規矩與環境

- 提交要指定檔名，不准 `commit -a`；`*.import` 顯示有改只是換行，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖、跑完 `rmdir`。別的專案常有 Godot 在跑，只能停自己開的
- 新增 `class_name` 後要先跑一次 `--headless --import`，不然會編不過
- 全組 `timeout 480 <godot> --path . -- --mode=classic --autotest --art=flat --scene=old`（約 225 秒，會開視窗，電腦要空）；`--timeup`、`--aitest`（可 headless）、`--sceneshot` 都要跟 `--autotest` 一起下；選單 `--menutest`（用法在 `scripts/debug/menu_test.gd` 開頭）；難度 `python tools/ai_train/evaluate.py rookie --matches 100`（約 3 分鐘）
- 主場景是 Start.tscn，檢查對戰載入要在指令後面加 `res://scenes/main/Main.tscn`
- 備用字型不要放系統字型，Mac 上的 Godot 讀不了蘋方
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 只試編譯：`gh workflow run ios.yml -R domyweb666/slime-arena --ref <分支> -f compile_only=true`
