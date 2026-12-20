# Handoff：單機版（電腦對手、開始畫面）＋ TestFlight 打包，進行中

> 產出時間：2026-12-20 09:45（上一份備份在 `.vibe/handoff/archive/2026-12-20-上午.md`，地板草叢特效的決定與試玩的坑都在那份，動畫面或 autotest 前先讀）
> 分支：`work/single-player-1220`（已推到私人倉庫 domyweb666/slime-arena）。main 還是這一輪之前的版本。

## 多米要的（原話）

「1.這版本先幫我弄一版單機的，訓練一批電腦，讓我能單機玩 2.電腦弄好後，幫我弄成testflight」。計畫已點頭（「照計畫開工」），含建私人倉庫並推程式。
順序：單機版做好先給多米試玩，同時備好打包；他說可以了才上傳 TestFlight（推 `tf-*` 標籤＝上傳，現在不要推）。

## 已完成（都已提交）

- 接口 c94008d：`resources/ai_profile.gd`（四種打法參數）、`scripts/game/match_setup.gd`（難度存檔）、`AIController.setup(zone, stealth, profile)`
- iOS 打包 0b98869、c7a62c8：`.github/workflows/ios.yml`、`tools/ios/`、`export_presets.cfg`、內嵌 Noto Sans TC Bold、沒存檔時預設平塗。編號 org.domyweb.slimearena、Godot 4.7.2、A12 以上機型。`.pck` 約 13 MB，全新存檔打完一場沒缺檔（那時還沒有開始畫面）
- 開始畫面、暫停、授權頁、瀏海避讓 d708df6；改名框讓開鍵盤 226d02c。`--menutest` 瀏海與 16:9 各 99 項過，截圖看過

## 進行中

- 電腦對手：子代理在暫存資料夾的快照上訓練，專案裡還沒有它的改動。第 1～10 代分數進步不明顯，打法不平均（第 10 代埋伏 0.69、穩健 0.19），要看它的驗收數字再決定要不要調打法
- CI「只編譯」：第一次（run 50566469832）Linux 過、Mac 匯入失敗。原因是 `default_font.tres` 的備用系統字型列了蘋方，Mac 上的 Godot 4.7.2 讀不了、一直報錯；8e7e41f 已拿掉，只用內嵌 Noto（字寬行高量過一樣）。不要再把系統字型加回備用清單。第二次是 run 50569303877（`gh run view 50569303877 -R domyweb666/slime-arena`）

## 接下來

1. 收電腦對手：看勝率、打法差異、假新手三個難度的勝率（起始目標約 35～50%／20～30%／5～15%）
2. 電腦空下來再跑全組試玩、`--timeup`、`--menutest`（訓練或別的專案在跑模擬時會有假失敗）
3. 用合完的版本重新匯出 `.pck`、不帶 `--path` 開一次，確認開始畫面與 `resources/ai/` 有進包
4. 併回 main、推上去，預設分支改成 main（現在是 work/single-player-1220）
5. 請多米試玩；同時請他照 `tools/ios/README.md` 登記 App ID、建 app、放六個 secrets（AI 不能代填）
6. 多米說可以了才推 `tf-1`

## 真機才驗得到

瀏海實際數值、切背景自動暫停、授權連結、改名時鍵盤會不會自己跳出來與蓋到多少、效能、打法好不好玩。

## 規矩與環境

- 提交要指定檔名，不准 `commit -a`；`assets/tiles/dirt_block.png.import` 不是我們的，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案資料夾裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖
- 主場景改成 Start.tscn，檢查對戰載入要在 `--headless --path . --quit` 後面加 `res://scenes/main/Main.tscn`
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 電腦上常有別的專案的 Godot 在跑，只能停自己開的
