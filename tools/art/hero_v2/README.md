# 主角與四個小兵的新造型（大頭卡通）

對戰裡的主角用 `assets/foes/hero_v2.glb`，骨頭、節點、動作的名字跟舊的 `hero.glb` 一樣，動作有加大，長度與時間點沒變，規則也沒變。

## 換回舊的

`scripts/characters/foe_look.gd` 的 `NEW_HERO` 改成 `false`。兩個模型檔都留著，隨時可以換來換去。

穿了商店裝備的舊模式（聯賽、舊「打上去」）會自動用舊主角，因為那些裝備是照舊身體做的。

## 重做

```sh
python tools/art/hero_v2/build.py                                   # 約一分鐘，要 numpy、Pillow、scipy、numba
sh .autotest/onelife-rules/g.sh imp 300 --headless --import
sh .autotest/onelife-rules/g.sh look 60 "res://tools/art/hero_v2/Look.tscn" --resolution 1920x1080 -- --look
```

最後一行把十一段動作排成圖，存在 `.autotest/hero_v2/`。加 `--model=hero` 看舊的，加 `--clips=run,idle` 只看幾段。

## 動作誇張到什麼程度

強度表是 `tools/art/motion/exaggerate.py` 最上面的 `STRENGTH`，一段一個數字：0 是原本的動作，1 是做滿。多米 2026-12-28 選「很誇張」，所以全部是 1，只有砸地（`leap_slam`）從 1 開始、第 3 格收到 0.55，不然身體折太深會擋住臉。改完跑上面三行。

- 想改動作本身長什麼樣（彎幾度、劍往哪擺），改同一支的 `PLAN`。
- 每段的長度、劍打到的那一刻都不會變，遊戲的判定靠它們。
- 只要原本的動作：`build.py --plain`。
- 劍和手有沒有插進頭盔：`python tools/art/motion/clash.py assets/foes/hero_v2.glb`。
- 跳斬時整個人前後再倒幾度，新主角用 `gladiator_visual.gd` 的 `NEW_HERO_LEAN_HANG`、`NEW_HERO_LEAN_SLAM`，別的角色照 `slash_style.gd`。

`tools/art/motion/` 每個角色都能用：`python exaggerate.py 輸入.glb 輸出.glb`。

## 臉更明顯（八個角色共用）

多米 2026-12-28 選「全套」：頭放大 1.25 倍、多抬 10 度、頭盔往後推、只把臉打亮。數字都在 `tools/art/motion/face.py`，`shapes_v2/build.py` 也用它。

- 頭多大：`BIG`。做進頂點，骨頭沒有縮放，噴飛的頭盔才不會縮回去。
- 頭盔推多少：`HATS`，一人一行。
- 抬頭：這五個人改 `build.py` 的 `LIFT`，大塊頭、瘦猴、瘋牛改 `cast.json` 的「抬頭」。
- 哪裡是臉：寫在有貼圖那些點的頂點色紅色，1 不是、0 是。`gladiator_team.gdshader` 和倒下淡出的 `gladiator_ghost.gdshader` 看到就打亮，亮法在 `shaders/style2/hero_light.gdshaderinc` 的 `face_light`。
- 盾兵盔縫裡的眼睛是 `build.py` 的 `slot_eyes()`，做成自己的網格 `Eyes`，遊戲把它掛在頭盔底下，盔飛掉就一起不見。
- 倒地時頭離沙子多高：`foe_look.gd` 的 `NEW_LOOKS` 的 `head`。

改完要重烘殘影和頭像：`scenes/debug/GladiatorBake.tscn -- --bake --ghosts`、`-- --bake --only=hero_v2,recruit,shield,lancer,bomber,big,monkey,bull`，再匯入一次。頭像怎麼取景在 `gladiator_bake.gd` 的 `FACE_VIEWS`。

## 檔案

- `body.glb`：Tripo 生的共用素體，總高 1.0，面向 +X，Mixamo 骨架。
- `heads/`：四個小兵的素體（膚色不同）；`recruit_head.glb`、`lancer_head.glb`、`bomber_head.glb` 是 Tripo 生的整顆頭；`parts.glb` 是舊的頭髮鬍子零件，現在只剩盾兵在用。來源在 `design/頭部樣張-1228/`、`design/頭部重做-1228/`。
- `newhead.py`：`build.py` 用它把素體的頭換成整顆頭。
- `gear.glb`：Sculta 做的 20 個零件，顏色在頂點色裡。原始碼在 `parts/gear.sculta`，改了跑 `parts/run.sh`，再跑 `build.py`。
- `build.py`：把上面兩個裝到舊骨頭名字的骨架上，動作從 `assets/foes/hero.glb` 換算，最後叫 `tools/art/motion/exaggerate.py` 加大。輸出 `hero_v2.glb`、`body_base.png`（素體貼圖）、`body_mask.png`（全黑）。
- `foes_shot.gd`、`FoesShot.tscn`：開一站檢查對手的樣子。
- `play.gd`、`Play.tscn`：真的開一場「打進羅馬」錄影，用法寫在檔頭。

## 四個小兵（新兵、盾兵、矛兵、炸彈兵）

同一支 `build.py`，每個人是角色表 `CAST` 裡的一行：

```sh
python tools/art/hero_v2/build.py --who=recruit     # 還有 shield、lancer、bomber，一個約半分鐘
sh .autotest/onelife-rules/g.sh imp 300 --headless --import
sh .autotest/onelife-rules/g.sh look 60 "res://tools/art/hero_v2/Look.tscn" --resolution 1920x1080 -- --look --model=recruit_v2
sh .autotest/onelife-rules/g.sh shot 200 "res://tools/art/hero_v2/FoesShot.tscn" --resolution 1280x720 --fixed-fps 30 -- --autotest-run --staged --station=hard --only=pose,die
```

輸出 `assets/foes/<名字>_v2.glb`、`<名字>_base.png`（盾兵 512，換過頭的三個 1024）、`<名字>_mask.png`。最後一行是真的開一站，把站、跑、跳斬、打倒各拍一張，存在 `.autotest/hero_v2/shot/`；`--only=fight` 放他們自己打。頭像用 `scenes/debug/GladiatorBake.tscn -- --bake --only=recruit,shield,lancer,bomber` 重烘。

角色表的欄位寫在 `CAST` 上面的註解。武器卡進身體、擋到臉時改 `open`（右臂張開幾度）、`left`（左拳位置）、`grip`（握把再移幾公尺），改完用 `clash.py` 看數字。

## 換整顆頭（新兵、矛兵、炸彈兵）

`CAST` 那一行寫了 `head=dict(...)` 就會換。每一格的意思寫在 `CAST` 上面的註解。

- 頭太大、太高、太前面：`place`。脖子的接縫會自己貼好，顏色也會接上身體。
- 顏色不對：`tone`，左邊是 Tripo 貼圖裡的顏色，右邊是想要的顏色。
- 頭髮穿出頭盔：先看 `build.py` 印的「壓完還穿出盔殼的點」，現在三個人都是 0 或 1。多的話把 `under` 調低，或把 `fit` 放寬。
- 鬍子插進胸口或護耳：`bend`、`sweep`；護耳太長用 `flap` 縮短。
- 只想先看樣子、不蓋掉遊戲的檔：加 `--out=../../某資料夾/recruit_v2 --skin=../../某資料夾/recruit`。

換一顆新的頭：檔案放 `heads/<名字>_head.glb`，面向 +X、要解壓過、含脖子。

## 遊戲怎麼用

- 換回舊的：`foe_look.gd` 的 `NEW_FOES` 改成 `false`。單一個角色想換回去，把它的 `_v2.glb` 拿掉，會自動用舊模型。
- 大小、武器長度、跳斬時身體再倒幾度：`foe_look.gd` 的 `NEW_LOOKS`，一個角色一列。
- 每個網格在模型檔裡寫 `extras.bone`：倒下時跟著哪根骨頭噴飛，空的就留在身上。頭髮鬍子在 `Body` 和 `Face`，盔飛掉還在。
- 臉上的眼睛、眉毛、鼻子放 `Face`，`extras.no_outline` 是 `true`，遊戲就不描黑邊，不然整張臉會糊成黑的。

## 再加一個角色

體型一樣的：素體放 `heads/<名字>.glb`（骨架與骨頭順序要跟 `body.glb` 一樣），`CAST` 加一行，`NEW_LOOKS` 加一行。體型不一樣的（大塊頭、瘦猴、瘋牛）看 `tools/art/shapes_v2/`。
