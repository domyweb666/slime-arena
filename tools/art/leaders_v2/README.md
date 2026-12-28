# 鐵牆、陀螺、網手的新造型

遊戲用 `assets/foes/{wall,spin,net}_v2.glb` 加各自的 `_base.png`、`_mask.png`。樣子照多米 2026-12-28 點頭的樣張（`design/第二段角色樣張-1228/`）。只換外觀，判定、傷害、節奏都沒動。

## 換回舊的

`scripts/characters/foe_look.gd` 的 `NEW_FOES` 改成 `false`，全部對手一起換回去。只換一個人，把他的 `_v2.glb` 拿掉。舊的 `assets/foes/wall.glb`、`assets/gladiator/elite/spin.glb`、`net.glb` 不能刪，專屬招式的動作從那裡搬。頭像是圖檔，不會跟著換。

## 重做

```sh
python tools/art/leaders_v2/build.py wall spin net --sheet      # 一隻約半分鐘。--sheet 出 .autotest/leaders_v2/<名字>.png，每段動作四格，不用開 Godot
sh .autotest/onelife-rules/g.sh imp 300 --headless --import
sh .autotest/onelife-rules/g.sh icons 120 "res://tools/art/leaders_v2/Icons.tscn" -- --bake      # 殘影與地圖頭像，烘完再匯入一次
sh .autotest/onelife-rules/g.sh shots 280 "res://tools/art/leaders_v2/Shots.tscn" --audio-driver Dummy --resolution 1280x720 --fixed-fps 30 -- --autotest-run --staged --station=boss_wall --who=wall
python tools/art/leaders_v2/shots.py 輸出.png wall              # 把上一行拍的拼成一張。陀螺、網手用 --station=pen --who=spin,net
```

## 檔案

- `cast.py`：每個人的數字，包括用哪顆頭、膚色、加粗、手在每段動作擺哪。想改姿勢先改這裡。
- `gear.py`：裝備。`shape.py` 是做零件的小工具。
- `base.py`：借 `hero_v2/build.py` 烘出身體、頭與十一段基本動作，存在 `.autotest/leaders_v2/`。hero_v2 改過之後，跑一次 `python base.py` 重烘。
- `build.py`：把上面的組起來、搬專屬招式、算裙子與辮子、寫檔。
- `view.py`：不開 Godot 的預覽，顏色照遊戲的著色程式。
- `icons.gd`、`shots.gd`、`shots.py`：烘頭像與殘影、實機拍照、拼圖。

## 再加一個人（獵人、冠軍、裂地、三連跳）

1. `gear.py` 寫一個函式，回傳 `{網格名: [(跟著誰, 零件)]}`。跟著誰的寫法在檔頭。眼睛、嘴這種貼在臉上的放 `Eyes_On`；不會噴飛的放 `Outfit`。
2. `cast.py` 的 `CAST` 加一格。`extra` 是要從舊模型搬的招式，名字看 `gladiator_visual.gd` 的 `MOVE_CLIPS`。`hands` 先只寫 `""` 那一格，看圖再一段一段補。
3. 會噴飛的新網格名加進 `build.py` 的 `BONE`。
4. 跑 `build.py <名字> --sheet`，看有沒有穿模。面數印在畫面上，一人不要超過 11,800。
5. `foe_look.gd` 的 `NEW_LOOKS` 加一列；`icons.gd` 的 `WHO` 加一格取景。
6. 匯入一次產生 `<名字>_v2.glb.import`，把裡面的 `nodes/use_name_suffixes` 改成 `false`，再匯入一次。不改的話，名字結尾是 `_loop` 的動作會被 Godot 改名，招式就播不出來。
7. 照「重做」烘殘影、頭像、拍照，再跑 boss、leader、kind、rule2、foekind、ragdoll、elitelook。

用到雙手武器的人（冠軍的大劍、裂地的石劍）：`base.py` 現在固定單手，左手要自己在 `hands` 寫到握把上。

## 用 Tripo 素體的人（目前只有鐵牆）

1. Tripo 匯出的 glb 先用 Blender 解壓（`design/頭部重做-1228/做法/render.py`）。
2. `bodies.json` 加一格：關節位置（整隻約 1 高、腳底 0，只寫左邊）、手指、裙片每片幾面、皮帶高度、哪裡減面。
3. `python tools/art/leaders_v2/bind.py <名字> --look` 綁骨架，輸出 `bodies/<名字>.glb`，彎折圖在 `.autotest/leaders_v2/bind_<名字>.png`。
4. `cast.py` 加 `body="bodies/<名字>.glb"`，有裙片再加 `skirt=((腰半徑, 腰高), (裙擺半徑, 裙擺高))`。
5. 裝備函式收到的是 `tripo.Skin`：`shell` 把身體的面推成鐵甲、`radius` 量粗細、`cover` 刪掉被蓋住的皮膚。眼珠在 `texture` 重畫。

## 陀螺、網手

- 裝備在 `gear_spin.py`、`gear_net.py`，烘頭像加 `--who=spin,net`。
- `cast.py` 的 `path`：辮子的中心線，傳點數、回傳一串位置，第一點在頭上、最後一點是鐵球。辮子的三根骨頭沿這條線放；沒寫就用 `gear.braid_path`。
- `loose=(半徑, 寬)`：裙子從離中軸幾公尺開始不跟骨盆、改跟四片裙骨，再過幾公尺完全跟裙骨。沒寫是 `(.33, .14)`，腰細的人要改小。
- `room`：裙面比腿多抬幾弧度，沒寫是 .30。跑步時膝蓋穿出裙子就加大，陀螺用 .60。
- `bright`：素體貼圖調亮幾倍。Tripo 給的膚色太暗時用，陀螺是 1.45。
- `bodies.json` 的「眼」決定頭上的獨立小塊哪些算眼珠。寫 `[低, 高]` 就是中心落在這個高度範圍的才算（單位跟「關節」一樣），其他的跟著頭；寫一個數字是看面數；沒寫就全部當眼珠。陀螺和網手的嘴邊也有獨立小塊，所以要寫範圍。
- 大裙的內襯半徑要跟外層一樣，只往下移。半徑不同，骨頭權重就不同，裙子一收內襯會穿出來。
- `shots.gd` 的「仰倒」「趴倒」只播倒地，人還活著，裙子會張開、網手手上會多一張網。要看真的倒地，用 `foe.receive_hit(me, 999, 方向)` 打死再拍。

- `hair.py`：Tripo 給的後腦勺太平滑，帽子飛掉以後像光頭，在貼圖上畫髮束。`cast.py` 用 `paint=hair.net`、`hair.spin` 接上，只動貼圖。

## 裂地、三連跳

- 裝備在 `gear_crack.py`、`gear_triple.py`。拍照：`--station=bounty --who=crack`；`--station=spikepit --who=triple --at=5,3`（中間有坑）。只烘這兩個人的頭像：`Icons.tscn` 加 `--who=crack,triple`。
- 裂地全程單手。他肩寬 1.2 公尺、手長 0.8 公尺，兩隻手在胸前和頭頂都碰不到同一根劍柄。
- 三連跳的彈簧是兩根多出來的骨頭 `spring.l`、`spring.r`，每段動作伸縮幾倍寫在 `cast.py` 的 `spring`。貼地連彈簧一起量；倒地時改成背貼地。
- `cast.py` 的 `paint` 是貼圖再加工的函式（裂紋畫亮、皮裙染藍）；零件設 `hard` 可以改硬邊的角度，石頭用 12。

## 雙手武器、長武器（獵人、冠軍）

`cast.py` 那一格可以多寫這幾項，沒寫就照原本的：

- `hold="two"`：借雙手握劍的基本動作。
- `two=.25`：左手握在右手下面幾公尺。手短搆不到時，`build.py` 會把右手往左肩拉近，劍的方向不變。
- `free=("champion_roar", "victory")`：這幾段左手放開，位置自己寫在 `hands` 的 `"l"`。倒下那段一律放開。
- `deep=.14`：武器最多插進地裡幾公尺（放大之前），太深會自動轉平。
- `eyes=dict(iris=(紅, 綠, 藍))`：眼珠顏色，0 到 1。
- `paint=函式`：寫檔前改身體貼圖。冠軍用它把胸甲底下的肚皮畫成紅布衣。
- 裝備的「跟著誰」寫 `"cape"`：領口跟胸口，下面跟披風的骨頭飄。

獵人丟出去的魚叉是另一個檔：`python gear_spear.py` 產生 `assets/foes/spear_flying_v2.glb`，長度跟舊的一樣。改了 `harpoon()` 要重跑。玩家的擲矛仍用舊的那支。

實機拍照：獵人 `--station=boss_spear --who=spear`，冠軍 `--station=boss_champion --who=champion`。

## 踩過的坑

- 打光的白色最多只到六成多亮，會變灰。要乾淨的白，用 `gear.py` 的 `white()`，它不打光。
- 名牌與金冠的高度照綁在 `head` 骨頭上的頂點量。會甩的長東西（辮子）綁自己的骨頭，名牌才不會被推高。
- 盾跟著上半身左右轉的話，盾擊時會朝旁邊。`build.py` 的 `FACING` 讓盾在舉盾、盾擊時朝正前方。
- 裙子、辮子的骨頭不歸布娃娃管，倒地時播的是 `death` 那段，所以裙子收起來寫在 `death` 裡。
