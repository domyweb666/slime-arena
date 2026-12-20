# Handoff：單機版做完、iOS 編譯過，等多米試玩與 Apple 後台三件事

> 產出時間：2026-12-20 中午（上一份備份在 `.vibe/handoff/archive/2026-12-20-上午.md`；地板、草叢、特效的決定與試玩的坑都在那份，動畫面前先讀）
> 分支 `work/single-player-1220`，已推到私人倉庫 domyweb666/slime-arena（現在也是預設分支）。main 還停在這一輪之前。

## 多米要的

「1.這版本先幫我弄一版單機的，訓練一批電腦，讓我能單機玩 2.電腦弄好後，幫我弄成testflight」，計畫已點頭（含建私人倉庫並推程式）。
講好的順序：先給他試玩，他說可以了才上傳 TestFlight。**推 `tf-*` 標籤就是上傳，他沒說之前不要推。**

## 已完成

- 電腦對手：獵人、埋伏、搶寶、穩健四種打法，每場抽三種；簡單、普通、困難。參數在 `resources/ai/*.tres`，難度表在 `resources/ai_profile.gd` 的 `DIFFICULTY_TUNING`。數字與重練方法在 `docs/電腦對手訓練報告-2026-12-20.md`
- 開始畫面選難度、暫停、回主畫面、授權頁、瀏海避讓、改名框讓開鍵盤
- iOS 打包：`.github/workflows/ios.yml`、`tools/ios/`、`export_presets.cfg`。編號 org.domyweb.slimearena、0.1.0、Godot 4.7.2、A12 以上機型（iPhone XS、XR 之後）。內嵌 Noto 字型，沒存檔時預設平塗
- 驗證：平塗全組 404 項全過、時間到 48、選單兩種比例各 99、電腦對手 10；`.pck` 13.0 MB，從開始畫面與對戰場景各開一次沒有缺檔；CI 只編譯成功（run 50576579053）。簽章與上傳沒跑過

## 等多米

1. 試玩：三個難度好不好玩、打法看不看得出差別
2. 困難要不要放水：假新手在困難只贏 0.5%（我訂的目標 5～15%；簡單 36.5%、普通 27.5% 都達標）。照計畫「困難＝最強版」所以沒調。要調只改 `DIFFICULTY_TUNING` 的 HARD，報告裡有沒跑過的建議起點
3. 金鑰（2026-12-20 23:00 查）：TEAM_ID、ISSUER_ID、KEY_ID、ASC_PRIVATE_KEY 都放了（流程已改成 ASC_PRIVATE_KEY 也認）。還缺 APPLE_DIST_P12_BASE64、APPLE_DIST_P12_PASSWORD，AI 不能代填，指令已給多米。檔案在 `C:\Users\fcharlie\voicetype-signing\`：`apple-distribution-2026-11.p12`（2027-10-31 到期）與 `p12-password-2026-11.txt`，不要讀密碼檔
   App ID 與 App Store Connect 的 app 記錄建了沒，多米沒說，要問
4. 說可以上傳

## 下一步從哪繼續

- 多米有試玩回饋 → 先改。動到難度就用 `tools/ai_train/` 的驗收重跑假新手
- 多米說可以上傳，而且六個 secrets 都在（`gh secret list -R domyweb666/slime-arena`）→ 併回 main、推上去、預設分支改 main → 寫 `tools/ios/testflight_notes.txt` → 推 `tf-1` → 看簽章與上傳

## 還沒查清楚的

- 全組試玩 2026-12-20 有一次停在「撿取模式」截圖附近不動，跑滿 480 秒。原因沒查到。試過中途把視窗縮到最小，不會重現，不是那個原因。截圖現在最多等 10 秒，再發生會報失敗並寫出是哪張
- 草叢選目標那兩項失敗過一次：推論是測試時電腦停住、時鐘不走，「剛被打過」的紀錄不過期，分散目標就改挑別人。沒有直接抓到那一次，但把同樣的紀錄放進去會重現同樣的選擇；遊戲裡電腦不會追看不到的人，測試已改成固定驗這件事
- 簡單難度的電腦自己出圈或掉洞每場約 1 次，比改之前多；穩健型偏弱（19%）

## 真機才驗得到

瀏海實際數值、切背景自動暫停、授權連結、點改名鍵盤會不會跳出來與蓋到多少、效能。很罕見的字或表情符號在 iPhone 上可能顯示不出來。

## 規矩與環境

- 提交要指定檔名，不准 `commit -a`；`assets/tiles/dirt_block.png.import` 不是我們的，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖、跑完 `rmdir`。別的專案常有 Godot 在跑，只能停自己開的
- 全組 `timeout 480 <godot> --path . -- --autotest --art=flat --scene=old`（約 225 秒，會開視窗，電腦要空）；`--timeup`、`--aitest`（可 headless）、`--sceneshot` 都要跟 `--autotest` 一起下；選單 `--menutest`
- 主場景是 Start.tscn，檢查對戰載入要在指令後面加 `res://scenes/main/Main.tscn`
- 備用字型不要放系統字型，Mac 上的 Godot 讀不了蘋方
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 只試編譯：`gh workflow run ios.yml -R domyweb666/slime-arena --ref <分支> -f compile_only=true`
