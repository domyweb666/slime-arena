# Tripo 的頭（壓縮 glb）→ 解壓 glb＋四個角度的預覽圖。
# blender -b -P render.py -- 壓縮.glb 原始.glb 預覽.png
import bpy, sys, math
from mathutils import Vector
a, b, out = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a)
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
for o in meshes:
    o.data.calc_loop_triangles()
    print('OBJ', o.name, 'tris', len(o.data.loop_triangles), 'verts', len(o.data.vertices), [round(x, 3) for x in o.dimensions])
for i in bpy.data.images: print('IMG', i.name, i.size[:])
bpy.ops.export_scene.gltf(filepath=b, export_format='GLB', export_animations=False, export_yup=True, export_image_format='AUTO')
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector([min(p[k] for p in pts) for k in range(3)]); hi = Vector([max(p[k] for p in pts) for k in range(3)])
mid = (lo + hi) / 2; size = max(hi - lo)
print('BOX', lo[:], hi[:])
s = bpy.context.scene
s.render.engine = 'BLENDER_WORKBENCH'
s.display.shading.light = 'STUDIO'; s.display.shading.color_type = 'TEXTURE'; s.display.shading.show_cavity = False
s.render.resolution_x = s.render.resolution_y = 700
s.view_settings.view_transform = 'Standard'
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); s.collection.objects.link(cam); s.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = size * 1.08
# Tripo 面向 +X（glTF），進 Blender 後也是 +X
for n, (yaw, pitch) in enumerate(((0, 0), (40, 20), (90, 0), (180, 0))):
    y, p = math.radians(yaw), math.radians(pitch)
    d = Vector((math.cos(y) * math.cos(p), math.sin(y) * math.cos(p), math.sin(p)))
    cam.location = mid + d * size * 3
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    s.render.filepath = out.replace('.png', f'_{n}.png'); bpy.ops.render.render(write_still=True)
