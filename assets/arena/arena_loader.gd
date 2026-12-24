extends RefCounted
## 載入圓形場地的模型。用法：preload("res://assets/arena/arena_loader.gd").load_arena(16)
## glb 直接 instantiate 會少兩件事，這裡補上：
## 1. Godot 4.7 匯入不打光材質時，不會自己打開頂點色。明暗和衣服顏色都在頂點色裡，沒開整個場地會是白的。
## 2. Godot 匯入時會自動做遠看用的簡化網格，地面的貼圖座標會被它拉歪，所以固定用原本的網格。

const PATH := "res://assets/arena/arena_%d.glb"
const FULL_DETAIL := 128.0


static func load_arena(diameter: int) -> Node3D:
	var arena := (load(PATH % diameter) as PackedScene).instantiate() as Node3D
	for node: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
		node.lod_bias = FULL_DETAIL
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(surface) as BaseMaterial3D
			material.vertex_color_use_as_albedo = true
	return arena
