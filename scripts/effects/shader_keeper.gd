class_name ShaderKeeper
extends RefCounted
## 讓特效用的著色器編過一次就一直留著。
## 引擎的規矩：同一種設定的 StandardMaterial3D 共用一份著色器，最後一個用它的材質消失，著色器也跟著刪掉。
## 特效播完就整個丟掉，所以以前每次跳、每次落地都從頭重編 4～5 個，桌機一次卡 20～30 毫秒、手機更久
## （2026-12-22 多米真機說很卡，量出來整場 29 次停頓全是這個）。這裡每種設定留一個材質不放，就不會再重編。

static var _kept: Dictionary[String, Material] = {}


## key 是「這種設定」的名字：設定一樣的材質給同一個 key，只會留第一個。
static func keep(key: String, material: Material) -> void:
	if not _kept.has(key):
		_kept[key] = material
