import bpy, math, os
from mathutils import Vector, Matrix, Quaternion, Euler
# 只讀不改：先用交件裡的新人物；併進專案後改讀 assets/gladiator
_P=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../..'))
R=next(p for p in (os.environ.get('ICON_SRC',''),_P+'/.autotest/交件/s2_hero/out/assets/gladiator/',_P+'/assets/gladiator/') if p and os.path.exists(p+'gladiator.glb'))
def reset(size=1024,samples=48):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene
    s.render.engine='CYCLES'
    try:
        p=bpy.context.preferences.addons['cycles'].preferences
        p.compute_device_type='OPTIX'; p.get_devices()
        for d in p.devices: d.use=True
        s.cycles.device='GPU'
    except Exception as e: print('GPU',e)
    s.cycles.samples=samples; s.cycles.use_denoising=True
    s.render.resolution_x=s.render.resolution_y=size
    s.render.film_transparent=True
    s.view_settings.view_transform='Standard'
    s.render.image_settings.color_mode='RGBA'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True
    return s
def world(c,st):
    b=[n for n in bpy.context.scene.world.node_tree.nodes if n.type=='BACKGROUND'][0]
    b.inputs[0].default_value=(*c,1); b.inputs[1].default_value=st
def mat(name,base,mask,team,emis=0.35,sat=1.15,val=1.15):
    m=bpy.data.materials.new(name); m.use_nodes=True; nt=m.node_tree; N=nt.nodes; L=nt.links
    p=[n for n in N if n.type=='BSDF_PRINCIPLED'][0]
    t=N.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(R+base,check_existing=True)
    k=N.new('ShaderNodeTexImage'); k.image=bpy.data.images.load(R+mask,check_existing=True); k.image.colorspace_settings.name='Non-Color'
    sp=N.new('ShaderNodeSeparateColor'); L.new(k.outputs[0],sp.inputs[0])
    mx=N.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'
    L.new(sp.outputs[0],mx.inputs['Factor']); L.new(t.outputs[0],mx.inputs[6]); mx.inputs[7].default_value=(*team,1)
    h=N.new('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value=sat; h.inputs['Value'].default_value=val
    L.new(mx.outputs[2],h.inputs['Color'])
    L.new(h.outputs[0],p.inputs['Base Color'])
    L.new(h.outputs[0],p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value=emis
    sb=N.new('ShaderNodeMath'); sb.operation='SUBTRACT'; L.new(sp.outputs[1],sb.inputs[0]); L.new(sp.outputs[2],sb.inputs[1]); sb.use_clamp=True
    mt=N.new('ShaderNodeMath'); mt.operation='MULTIPLY'; L.new(sb.outputs[0],mt.inputs[0]); mt.inputs[1].default_value=0.75
    L.new(mt.outputs[0],p.inputs['Metallic'])
    ro=N.new('ShaderNodeMapRange'); L.new(sb.outputs[0],ro.inputs[0]); ro.inputs[3].default_value=0.7; ro.inputs[4].default_value=0.32
    L.new(ro.outputs[0],p.inputs['Roughness'])
    return m
def load(p):
    b=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=p)
    n=[o for o in bpy.data.objects if o not in b]
    for o in [o for o in n if o.name.startswith('Icosphere')]: n.remove(o); bpy.data.objects.remove(o)
    return n
def hero(team=(0.80,0.03,0.02),**k):
    n=load(R+'gladiator.glb'); m=mat('hero','gladiator_base.png','gladiator_mask.png',team,**k)
    d={}
    for o in n:
        if o.type=='MESH':
            o.data.materials.clear(); o.data.materials.append(m)
            for pl in o.data.polygons: pl.material_index=0
        d[o.name.split('.')[0]]=o
    return d
def pose(rig,act,frame):
    rig.animation_data_create(); rig.animation_data.action=bpy.data.actions[act]
    try: rig.animation_data.action_slot=bpy.data.actions[act].slots[0]
    except Exception as e: print(e)
    for t in rig.animation_data.nla_tracks: t.mute=True
    bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame))
    bpy.context.view_layer.update()
def freeze(rig):
    M={b.name:b.matrix_basis.copy() for b in rig.pose.bones}; rig.animation_data.action=None
    for b in rig.pose.bones: b.matrix_basis=M[b.name]
    bpy.context.view_layer.update()
def rot(rig,b,axis,deg):
    "繞世界軸轉一根骨頭"
    bpy.context.view_layer.update()
    pb=rig.pose.bones[b]; M=rig.matrix_world@pb.matrix; o=M.translation.copy()
    pb.matrix=rig.matrix_world.inverted()@(Matrix.Translation(o)@Matrix.Rotation(math.radians(deg),4,Vector(axis))@Matrix.Translation(-o)@M)
    bpy.context.view_layer.update()
def cam(loc,at,fov=30,roll=0,ortho=None):
    c=bpy.data.cameras.new('c'); o=bpy.data.objects.new('c',c); bpy.context.collection.objects.link(o)
    o.location=loc; q=(Vector(at)-Vector(loc)).to_track_quat('-Z','Y')
    o.rotation_mode='QUATERNION'; o.rotation_quaternion=q@Quaternion((0,0,1),math.radians(roll))
    if ortho: c.type='ORTHO'; c.ortho_scale=ortho
    else: c.angle=math.radians(fov)
    bpy.context.scene.camera=o; return o
def light(loc,at,col,power,size=1.5):
    l=bpy.data.lights.new('l','AREA'); l.energy=power; l.color=col; l.size=size
    o=bpy.data.objects.new('l',l); bpy.context.collection.objects.link(o); o.location=loc
    o.rotation_mode='QUATERNION'; o.rotation_quaternion=(Vector(at)-Vector(loc)).to_track_quat('-Z','Y'); return o
def shot(path,transparent=True):
    s=bpy.context.scene; s.render.film_transparent=transparent; s.render.filepath=path; bpy.ops.render.render(write_still=True)
