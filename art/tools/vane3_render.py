import bpy, math, sys, os
from mathutils import Vector
argv = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
OUT = argv[0] if argv else '/private/tmp/claude-501/s/031621735030/scratchpad/vane3/r'
views = argv[1].split(',') if len(argv)>1 else ['front','34','side','back']
pose = argv[2] if len(argv)>2 else 'rest'
sc = bpy.context.scene
for o in sc.objects:
    if o.type=='MESH':
        vis = o.visible_get() and not o.hide_render
        o.hide_render = not vis
for n in list(bpy.data.objects):
    if n.name.startswith('_r_'): bpy.data.objects.remove(n)
rig = bpy.data.objects['Vane_Rig']; rig.data.pose_position='POSE'
for pb in rig.pose.bones: pb.rotation_mode='XYZ'; pb.rotation_euler=(0,0,0); pb.location=(0,0,0)
def R(b, x=0,y=0,z=0):
    pb=rig.pose.bones[b]; pb.rotation_euler=(math.radians(x),math.radians(y),math.radians(z))
if pose=='raise':
    R('upperarm_l',0,0,0); R('clavicle_l',0,0,-25); R('upperarm_l',0,0,-80); R('upperarm_r',0,0,80); R('clavicle_r',0,0,25)
    R('lowerarm_l',-40,0,0); R('lowerarm_r',-40,0,0)
elif pose=='lunge':
    R('thigh_r',-75,0,0); R('calf_r',80,0,0); R('thigh_l',35,0,0); R('calf_l',30,0,0)
    R('spine_01',20,0,0); R('spine_02',10,0,25); R('spine_03',5,0,20)
    R('upperarm_r',-70,0,0); R('upperarm_l',60,0,0)
elif pose=='twist':
    R('spine_01',0,0,30); R('spine_02',0,0,25); R('spine_03',0,0,20); R('upperarm_r',-90,0,30); R('lowerarm_r',-60,0,0)
    R('upperarm_l',0,40,0)
sc.render.engine='BLENDER_EEVEE' if 'BLENDER_EEVEE' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else 'BLENDER_EEVEE_NEXT'
sc.render.resolution_x=720; sc.render.resolution_y=1080; sc.render.resolution_percentage=100
try: sc.eevee.taa_render_samples=16
except: pass
sc.render.image_settings.file_format='JPEG'
w = bpy.data.worlds.get('_rw') or bpy.data.worlds.new('_rw'); sc.world=w; w.use_nodes=True
bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(0.18,0.18,0.18,1); bg.inputs[1].default_value=0.6
sc.view_settings.view_transform='AgX' if 'AgX' in [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties['view_transform'].enum_items] else 'Filmic'
def light(name, typ, loc, energy, size=2):
    d=bpy.data.lights.new(name,typ); d.energy=energy
    if typ=='AREA': d.size=size
    o=bpy.data.objects.new('_r_'+name,d); sc.collection.objects.link(o); o.location=loc
    o.rotation_euler=(Vector((0,0,1.1))-Vector(loc)).to_track_quat('-Z','Y').to_euler()
light('key','AREA',(-2.0,-2.6,2.6),900,2.5)
light('fill','AREA',(2.5,-1.5,1.4),250,3)
light('rim','AREA',(1.2,2.8,2.4),700,2)
light('rim2','AREA',(-1.6,2.4,1.6),400,2)
cd=bpy.data.cameras.new('_c'); cd.lens=50; cam=bpy.data.objects.new('_r_cam',cd); sc.collection.objects.link(cam); sc.camera=cam
ang={'front':0,'34':35,'side':90,'back':180,'34b':-140}
for v in views:
    a=math.radians(ang[v]); dist=5.2
    cam.location=(math.sin(a)*dist*-1*-1 if False else -math.sin(-a)*dist, -math.cos(a)*dist, 1.0)
    cam.location=(math.sin(a)*dist, -math.cos(a)*dist, 1.0)
    cam.rotation_euler=(Vector((0,0,0.95))-cam.location).to_track_quat('-Z','Y').to_euler()
    sc.render.filepath=OUT+'_'+pose+'_'+v+'.jpg'
    bpy.ops.render.render(write_still=True)
