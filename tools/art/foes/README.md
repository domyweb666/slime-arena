# 主角、頭目、五種對手的模型

`bash tools/art/foes/run.sh` 重做十個模型（約 5 秒），再跑一次 Godot `--headless --import`。改了造型要重烘頭像：`scenes/debug/GladiatorBake.tscn -- --bake`，再 import 一次。

身體是把 `assets/gladiator/` 原本的模型改粗細長短，武器、盾、木桶、披風、牛角這些用 Sculta 做（安裝看 `tools/art/rome_sculta/README.md`）。骨頭名字和動作沒變，所以換裝、噴盔甲、布娃娃都照舊。

- `props.sculta`：零件。`mat("team")` 會換成隊伍色，`mat("metal")` 會反光，其他照寫的顏色
- `build.py`：每個人的比例（骨頭：寬、長、厚幾倍）與零件掛在哪根骨頭，在檔案最下面
- 大小、顏色、名字：`scripts/characters/foe_look.gd`
- 零件沒有貼圖，UV 是 -1，著色器看到就改用頂點色
- 主角與頭目不改骨頭長度，不然商店裝備和規則的體型會對不上
