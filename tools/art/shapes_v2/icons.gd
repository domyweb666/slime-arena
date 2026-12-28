extends "res://scripts/debug/gladiator_bake.gd"
## 只重烘大塊頭、瘦猴、瘋牛的頭像（做法照 scripts/debug/gladiator_bake.gd，換成新模型與自己的貼圖）。
## sh .autotest/onelife-rules/g.sh icons 60 "res://tools/art/shapes_v2/Icons.tscn" --audio-driver Dummy -- --bake，再跑一次 --headless --import

## [哪一隻, 存到哪, 大小（0＝小圓頭像）, 鏡頭裝幾公尺高, 鏡頭往上幾公尺]
const FACES := [[&"big", FoeLook.DIR + "icons/big.png", 0, 1.12, -0.12], [&"monkey", FoeLook.DIR + "icons/monkey.png", 0, 1.12, -0.16], [&"bull", EliteData.ART_DIR + "icons/bull.png", 512, 3.1, 0.1]]


func _run() -> void:
	for face: Array in FACES:
		var color: Color = BOSSES["bull"] if face[0] == &"bull" else FoeLook.color(face[0])
		_bake_avatar(color, face[1], FoeLook.current_model(face[0]), false, true, face[2])
		# 上面那行停在等畫面的地方，趁現在換上新貼圖、調鏡頭。
		var viewport := get_child(get_child_count() - 1) as SubViewport
		var paint := FoeLook.current_material(face[0], color)
		for mesh: MeshInstance3D in viewport.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = paint
			if mesh.name == &"Sword_L":
				mesh.visible = false
		var camera := viewport.find_children("*", "Camera3D", true, false)[0] as Camera3D
		camera.size = face[3]
		# 新造型的頭往上抬（遊戲鏡頭是俯看），頭像也從上面一點看，不然會看到鼻孔。
		var look := camera.position - Vector3(0.0, 0.39, 4.0) + Vector3.UP * float(face[4])
		if face[2] > 0:
			look.x -= 0.25      # 斧頭在畫面左邊，讓一點位置
		camera.look_at_from_position(look + Vector3(0.0, 1.9, 3.6), look)
		while is_instance_valid(viewport):
			await get_tree().process_frame
	get_tree().quit(1 if _failed else 0)
