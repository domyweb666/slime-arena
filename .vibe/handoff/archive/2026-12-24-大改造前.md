# Handoff：大改造前的存檔點（四種風格、結算 A 版、成就都在遊戲裡）

> 2026-12-24 晚。多米說「你先寫 handoff，等等要來大改造了」。**改造的內容他還沒講**，新會話先請他說，不要自己猜；講完先給一次簡要計畫，他點頭後一路做完。
> 分支 `work/polish-1224`，沒 push、沒併 main，比 TestFlight 0.1.0（8）多了這一整天的改動。
> **退回點：`a3348f1`**，遊戲程式最後一筆是 `66d3c8c`，全部測試在這版跑過、失敗 0。大改造從這裡開新分支（例如 `work/rework-日期`），不要直接改在這條上；不開 worktree，就在這個資料夾。
> 下一版 TestFlight 是 `tf-6`，他說了才推；標籤不能打在帶 `[skip ci]` 的提交上。
> 之前的：`.vibe/handoff/archive/2026-12-24-設計稿.md`（同一天前半）、`2026-12-24-tf5.md`（搶果凍、技能書、美術 B 版）。

## 打開來玩、跑測試

- 玩：`& "E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64.exe" --path "E:\跳斬大戰"`，指定風格在後面加 `-- --look=night`
- 整套測試：`sh tools/run_all_tests.sh`，14 組約一小時內，會一直開視窗，放背景跑；紀錄在 `.autotest/final/`

## 還沒回答的問題（大改造可能會一起蓋掉）

- 風格選哪一個。他問過客群，我答主客群國中到二十出頭、選水燈夜，要做小學生親子就選果凍玩具；他還沒回
- 要不要先出 `tf-6` 在手機上玩
- 線上對戰要不要做第一步。**大改造如果動到規則、停頓、時間流速或掉落物，先看 `docs/線上對戰做法-2026-12-24.md` 附錄 A**，順手寫成連線能用的樣子比較省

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
- 真的存檔 `progress.cfg` 裡有 4 場、8 顆果凍，應該是測試留下的；問過他要不要歸零，還沒回
- 主組偶爾失敗 1～4 項（走過去撿問號箱、邊移動邊瞄準），重跑都過，原因沒證實

## 2026-12-24 深夜收尾（work/gladiator-1224，沒推）

- 舊場地、四種風格、史萊姆與果凍的圖和程式已刪，要找回來看 work/polish-1224
- 還沒做：聯賽從頭走到結局的截圖、10 人對戰錄影、決勝時掉進洞的布娃娃
- 布娃娃測試還沒過：十人混戰偶爾腳趾穿地 0.17～0.19、出牆 0.38、膝蓋反折 32 度；彈太高已修（最高 5.3 公尺）
- 主測試跑四次有一次「16_result 截圖等不到畫面」，原因沒查
- 卡通畫風的圖還在（Art.tex 會檢查它們在不在），App 圖示還是史萊姆

## 規矩與環境

- 大任務拆給子代理，主對話只調度。這輪的經驗：一個子代理約 35～40 萬 token 就會被提醒收尾，一包不要塞太多；兩個同時改同一個資料夾時先分好各自的檔案，commit 帶路徑
- 他要看設計稿時用 Claude Design 畫，選方向只給兩三張代表畫面。產圖程式 `.uiux/風格與結算-2026-12-24/`，鏡頭角度跟遊戲一樣，畫完能直接照做
- 遊戲裡的字不自創術語，新句子要列給他看

- 提交要指定檔名，不准 `commit -a`；`*.import` 顯示有改只是換行，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖、跑完 `rmdir`。別的專案常有 Godot 在跑，只能停自己開的
- 新增 `class_name` 後要先跑一次 `--headless --import`，不然會編不過
- 全組 `timeout 480 <godot> --path . -- --mode=classic --autotest --art=flat --scene=old`（約 225 秒，會開視窗，電腦要空）；`--timeup`、`--aitest`（可 headless）、`--sceneshot` 都要跟 `--autotest` 一起下；選單 `--menutest`（用法在 `scripts/debug/menu_test.gd` 開頭）；難度 `python tools/ai_train/evaluate.py rookie --matches 100`（約 3 分鐘）
- 主場景是 Start.tscn，檢查對戰載入要在指令後面加 `res://scenes/main/Main.tscn`
- 備用字型不要放系統字型，Mac 上的 Godot 讀不了蘋方
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 只試編譯：`gh workflow run ios.yml -R domyweb666/slime-arena --ref <分支> -f compile_only=true`
