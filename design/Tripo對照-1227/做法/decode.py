import bpy,sys
a,b=sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a, bone_heuristic='BLENDER')
for o in bpy.data.objects: print('OBJ',o.name,o.type,o.dimensions[:])
bpy.ops.export_scene.gltf(filepath=b, export_format='GLB', export_animations=False, export_yup=True, export_image_format='AUTO')
