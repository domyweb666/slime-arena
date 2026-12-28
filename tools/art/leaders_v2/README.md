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

## 踩過的坑

- 打光的白色最多只到六成多亮，會變灰。要乾淨的白，用 `gear.py` 的 `white()`，它不打光。
- 名牌與金冠的高度照綁在 `head` 骨頭上的頂點量。會甩的長東西（辮子）綁自己的骨頭，名牌才不會被推高。
- 盾跟著上半身左右轉的話，盾擊時會朝旁邊。`build.py` 的 `FACING` 讓盾在舉盾、盾擊時朝正前方。
- 裙子、辮子的骨頭不歸布娃娃管，倒地時播的是 `death` 那段，所以裙子收起來寫在 `death` 裡。
