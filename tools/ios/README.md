# 跳斬大戰送 TestFlight：多米要親手做的三件事

打包流程在 `.github/workflows/ios.yml`，跟公主下樓梯同一套。下面三件要登入 Apple 或碰到金鑰，要你自己來。順序照著做。

## 一、登記 App ID

1. 開 https://developer.apple.com/account/resources/identifiers/list ，按「+」，選 App IDs，再選 App。
2. Description 填 `Slime Arena`。
3. Bundle ID 選 Explicit，填 `org.domyweb.slimearena`。上架後不能改，填完對一次有沒有打錯字。
4. Capabilities 都不用勾，按 Continue、Register。

## 二、在 App Store Connect 建 app 記錄

1. 開 https://appstoreconnect.apple.com/apps ，按「+」、New App，勾 iOS。
2. Name 填 `跳斬大戰`。被別人用掉就換一個，上架前還能改。
3. Primary Language 選 Chinese (Traditional)，Bundle ID 選 `org.domyweb.slimearena`。
4. SKU 填 `slimearena-ios`，User Access 選 Full Access，按 Create。

## 三、把六個 secrets 放進新倉庫

secrets 就是放在 GitHub 上、打包時才拿出來用的金鑰。其他專案已經放過同樣的六個，但 GitHub 不讓人讀回來，所以要從你電腦上的原始檔重新放一次。

先找到這兩個檔，在檔案上按右鍵選「複製路徑」，等一下會用到：

- `.p12`：發佈憑證，當初匯出時設過一個密碼
- `.p8`：App Store Connect 的 API 金鑰，檔名長得像 `AuthKey_XXXXXXXXXX.p8`

打開 PowerShell，一行一行貼。前兩行先把單引號裡的路徑換成你剛剛複製的：

```powershell
$p12 = 'C:\放憑證的資料夾\dist.p12'
$p8  = 'C:\放金鑰的資料夾\AuthKey_XXXXXXXXXX.p8'
$repo = 'domyweb666/slime-arena'

[Convert]::ToBase64String([IO.File]::ReadAllBytes($p12)) | gh secret set APPLE_DIST_P12_BASE64 -R $repo
[Convert]::ToBase64String([IO.File]::ReadAllBytes($p8)) | gh secret set ASC_KEY_P8_BASE64 -R $repo
```

剩下四個，每跑一行它會問你內容，貼上後按 Enter。畫面上不會顯示你貼了什麼，這是正常的：

```powershell
gh secret set APPLE_DIST_P12_PASSWORD -R $repo
gh secret set APPLE_TEAM_ID -R $repo
gh secret set ASC_KEY_ID -R $repo
gh secret set ASC_ISSUER_ID -R $repo
```

| 名稱 | 去哪裡找 |
|---|---|
| `APPLE_DIST_P12_PASSWORD` | 匯出 `.p12` 時自己設的密碼 |
| `APPLE_TEAM_ID` | https://developer.apple.com/account 的 Membership details，十個英數字 |
| `ASC_KEY_ID` | `.p8` 檔名裡 `AuthKey_` 後面那十個字 |
| `ASC_ISSUER_ID` | App Store Connect 的 Users and Access、Integrations 頁最上面的 Issuer ID |

不要把密碼直接寫進命令裡，PowerShell 會把打過的命令存成紀錄檔。

放完看一下六個是不是都在：

```powershell
gh secret list -R domyweb666/slime-arena
```

## 每次出新版

1. 改 `tools/ios/testflight_notes.txt`，寫這版要你測什麼。
2. 要換版號的話，改 `export_presets.cfg` 的 `short_version`，還有 `project.godot` 的 `config/version`（遊戲裡設定頁顯示的是這個），兩邊寫一樣。括號裡的建置號會自己加一。
3. 提交，然後貼標籤推上去。第一版用 `tf-1`，下一版 `tf-2`，不能重複：

```powershell
git push
git tag tf-1
git push origin tf-1
```

平常 `git push` 不會打包，推了 `tf-` 標籤才會。進度看 https://github.com/domyweb666/slime-arena/actions 。傳完後 Apple 還要處理一陣子，手機的 TestFlight 才看得到。

第一次要到 App Store Connect 的 TestFlight 頁建一個內部測試群組，把自己加進去。

## 只想確認編不編得過

不用 secrets，也不會上傳：

```powershell
gh workflow run ios.yml -R domyweb666/slime-arena -f compile_only=true
```

這個倉庫是私人的，Mac 打包會吃 GitHub 的分鐘數，而且比 Linux 貴很多。所以流程會先在 Linux 機器檢查一遍，有錯就不開 Mac。

## 變紅的時候

點進紅色那一步看最後幾行，`::error::` 後面有中文說明。看不懂就整段複製給我。
