
import bpy, bmesh, sys, importlib, math, random, os, json
from mathutils import Vector, Matrix, noise
sys.path.insert(0,"/Users/dineshsalunke/Documents/Roblox/Soulslike/art/tools"); import gor; importlib.reload(gor)
D=bpy.data
kit=D.collections.get("GOR_EnvKit") or D.collections.new("GOR_EnvKit")
if kit.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(kit)
for o in list(kit.objects): D.objects.remove(o, do_unlink=True)
def box_uv(me, sc=1.0):
    uv=me.uv_layers.active or me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n=p.normal; a=max(range(3), key=lambda i: abs(n[i]))
        for li in p.loop_indices:
            co=me.vertices[me.loops[li].vertex_index].co
            u,v=[(co.y,co.z),(co.x,co.z),(co.x,co.y)][a]; uv.data[li].uv=(u*sc,v*sc)
def newobj(name, build, mat, smooth=True, uv=True):
    me=D.meshes.new(name); bm=bmesh.new(); build(bm)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    if uv: box_uv(me, mat.get("gor_scale",1.0))
    me.materials.append(mat)
    for p in me.polygons: p.use_smooth=smooth
    ob=D.objects.new(name, me); kit.objects.link(ob); return ob
# ---- keep / decimate Poly Haven pieces
KEEP={"fern_02_a":None,"fern_02_b":None,"fern_02_c":None,"calathea_orbifolia_01_a":None,"calathea_orbifolia_01_b":None,
 "anthurium_botany_01_a":0.5,"anthurium_botany_01_c":0.6,"pachira_aquatica_01_bark_d":None,"pachira_aquatica_01_leaves_d":0.6,"pachira_aquatica_01_leaves_c":0.6,
 "rock_moss_set_01_rock01":0.45,"rock_moss_set_01_rock03":0.8,"rock_moss_set_01_rock04":0.45,"rock_moss_set_01_rock06":0.5,
 "tree_stump_01":0.15,"root_cluster_01":0.07,"dead_tree_trunk":0.1,"shrub_03_a":None}
for o in list(D.objects):
    if o.type!='MESH' or o.name not in KEEP:
        if o.name not in kit.objects: D.objects.remove(o, do_unlink=True)
        continue
    for c in list(o.users_collection): c.objects.unlink(o)
    kit.objects.link(o); o.parent=None
    r=KEEP[o.name]
    if r:
        m=o.modifiers.new("Dec",'DECIMATE'); m.ratio=r
    with bpy.context.temp_override(active_object=o, object=o, selected_objects=[o], selected_editable_objects=[o]):
        for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
# save in-memory combined images (alpha) to disk
os.makedirs(gor.GOR_TEX, exist_ok=True)
for im in D.images:
    if im.users and (not im.filepath or im.packed_file or "-" in im.name) and im.size[0]>0 and im.name not in ("Render Result","Viewer Node"):
        fp=os.path.join(gor.GOR_TEX, im.name.replace("-","_").replace(".","_")+".png")
        im.filepath_raw=fp; im.file_format='PNG'; im.save(); im.filepath=fp
        if im.packed_file: im.unpack(method='REMOVE')
# ---- materials
bark=gor.ph_material("EN_Bark","bark_brown_02",scale=1.0,tint=(0.55,0.5,0.45),metallic=0.0)
wood=None
for wid in ("weathered_brown_planks","brown_planks_03","dark_wood","wood_planks_grey"):
    try: wood=gor.ph_material("EN_Timber",wid,scale=0.8,tint=(0.42,0.36,0.3),metallic=0.0); break
    except Exception as e: print("wood miss",wid,e)
rust=gor.ph_material("EN_RustIron","rust_coarse_01",scale=2.0,tint=(0.5,0.42,0.38),metal_from_rust=True)
rope=gor.ph_material("EN_Rope","hessian_230",scale=14.0,tint=(0.35,0.28,0.2),metallic=0.0)
# ---- giant buttress trunk
def trunk(seed, H=16.0, rb=0.95, rt=0.55, nb=5):
    rnd=random.Random(seed); ph=rnd.random()*6.28; A=1.6+rnd.random()*0.6
    def build(bm):
        zs=[-0.8,-0.3,0.0,0.3,0.7,1.2,1.9,2.8,4.0,5.5,7.5,10.0,13.0,H]; ns=22; rings=[]
        for z in zs:
            ring=[]
            for k in range(ns+1):
                th=2*math.pi*k/ns; zz=max(z,0)
                r=rt+(rb-rt)*math.exp(-zz/3.0)
                fl=A*math.exp(-zz/1.15)*max(0,math.cos(nb*th+ph+0.25*math.sin(th*2)))**3
                if z<0: fl*=1.25
                n=noise.noise(Vector((math.cos(th)*1.5,math.sin(th)*1.5,z*0.35+seed)))*0.12
                rr=r+fl+n; lean=0.03*zz
                v=bm.verts.new((rr*math.cos(th)+lean*math.cos(ph), rr*math.sin(th)+lean*math.sin(ph), z)); ring.append(v)
            rings.append(ring)
        uvl=bm.loops.layers.uv.verify()
        for j in range(len(rings)-1):
            for k in range(ns):
                f=bm.faces.new((rings[j][k],rings[j][k+1],rings[j+1][k+1],rings[j+1][k]))
                for l,(kk,jj) in zip(f.loops,((k,j),(k+1,j),(k+1,j+1),(k,j+1))): l[uvl].uv=(kk/ns*4.0, zs[jj]*0.5)
    return newobj(f"Trunk_Buttress_{seed}", build, bark, uv=False)
trunk(1); trunk(2,H=15,rb=0.8,nb=4)
def tube_path(bm, pts, radii, seg=8, vscale=1.0):
    rings=[]; uvl=bm.loops.layers.uv.verify(); acc=0; lens=[0]
    for i in range(1,len(pts)): acc+=(Vector(pts[i])-Vector(pts[i-1])).length; lens.append(acc)
    for i,(p,r) in enumerate(zip(pts,radii)):
        p=Vector(p); t=(Vector(pts[min(i+1,len(pts)-1)])-Vector(pts[max(i-1,0)])).normalized()
        a=t.cross(Vector((1,0,0)))
        if a.length<1e-3: a=t.cross(Vector((0,1,0)))
        a.normalize(); b=t.cross(a).normalized()
        rings.append([bm.verts.new(p+(a*math.cos(2*math.pi*k/seg)+b*math.sin(2*math.pi*k/seg))*r) for k in range(seg+1)])
    for i in range(len(rings)-1):
        for k in range(seg):
            f=bm.faces.new((rings[i][k],rings[i][k+1],rings[i+1][k+1],rings[i+1][k]))
            for l,(kk,ii) in zip(f.loops,((k,i),(k+1,i),(k+1,i+1),(k,i+1))): l[uvl].uv=(kk/seg, lens[ii]*vscale)
def vine(seed, L=9.0):
    rnd=random.Random(seed)
    pts=[(0.35*math.sin(i*0.9+seed)+0.1*rnd.random(), 0.3*math.cos(i*0.7+seed*2), -i*L/14) for i in range(15)]
    return newobj(f"Vine_{seed}", lambda bm: tube_path(bm,pts,[0.045-0.0015*i for i in range(15)],seg=6,vscale=1.5), bark, uv=False)
vine(1); vine(2,L=6.5)
def logs(bm):
    for i,(ang,ln) in enumerate([(0,0.9),(55,0.8),(110,0.95),(160,0.7)]):
        a=math.radians(ang); d=Vector((math.cos(a),math.sin(a),0.12)).normalized(); c=Vector((0,0,0.1+0.03*i))
        tube_path(bm,[c-d*ln/2,c-d*ln/6,c+d*ln/6,c+d*ln/2],[0.07,0.075,0.07,0.065],seg=8,vscale=2.0)
newobj("Fire_Logs", logs, bark, uv=False)
# ---- riveted pot
def pot(bm):
    prof=[(0.0,0.02),(0.22,0.02),(0.34,0.10),(0.40,0.24),(0.40,0.36),(0.36,0.46),(0.33,0.50),(0.36,0.535),(0.375,0.55),(0.345,0.55),(0.31,0.50),(0.36,0.36),(0.36,0.24),(0.30,0.12),(0.0,0.09)]
    ns=28; rings=[[bm.verts.new((r*math.cos(2*math.pi*k/ns), r*math.sin(2*math.pi*k/ns), z)) for k in range(ns)] for r,z in prof[1:-1]]
    for i in range(len(rings)-1):
        for k in range(ns): bm.faces.new((rings[i][k],rings[i][(k+1)%ns],rings[i+1][(k+1)%ns],rings[i+1][k]))
    b=bm.verts.new((0,0,0.02)); t=bm.verts.new((0,0,0.09))
    for k in range(ns): bm.faces.new((b,rings[0][(k+1)%ns],rings[0][k])); bm.faces.new((t,rings[-1][k],rings[-1][(k+1)%ns]))
    for zr,rr,n,off in ((0.36,0.402,14,0),(0.24,0.402,14,0.5),(0.47,0.355,14,0.25)):
        for k in range(n):
            a=2*math.pi*(k+off)/n
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.02, matrix=Matrix.Translation((rr*math.cos(a),rr*math.sin(a),zr))@Matrix.Diagonal((1,1,1,1)))
    for k in range(3):
        a=2*math.pi*k/3+0.4
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.03, radius2=0.05, depth=0.2, matrix=Matrix.Translation((0.27*math.cos(a),0.27*math.sin(a),-0.06))@Matrix.Rotation(0.25,4,Vector((-math.sin(a),math.cos(a),0))))
    for sg in (1,-1):
        pts=[(sg*0.37,0.09*math.cos(t),0.47+0.09*math.sin(t)-0.02) for t in [i*math.pi/6 for i in range(-1,8)]]
        pts=[(sg*(0.36+0.06*math.sin(max(0,min(math.pi,i*math.pi/8)))) ,0.1*math.cos(i*math.pi/8),0.42) for i in range(9)]
        tube_path(bm,pts,[0.014]*9,seg=6)
P=newobj("Pot_Riveted", pot, rust)
stewm=D.materials.get("EN_Stew") or D.materials.new("EN_Stew"); stewm.use_nodes=True; stewm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(0.12,0.06,0.025,1)
newobj("Pot_Stew", lambda bm: bmesh.ops.create_circle(bm, cap_ends=True, segments=24, radius=0.345, matrix=Matrix.Translation((0,0,0.45))), stewm, uv=False)
# ---- shrine beam (toll gate): two posts, crossbeam, tie beam, hanging iron tokens
def cham_box(bm, size, loc, rot=None):
    r=bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(loc)@(rot or Matrix.Identity(4))@Matrix.Diagonal((*size,1)))
def shrine(bm):
    for sx in (-2.3,2.3):
        cham_box(bm,(0.36,0.36,5.2),(sx,0,2.2), Matrix.Rotation(math.radians(2.0 if sx>0 else -2.0),4,'Y'))
    cham_box(bm,(6.4,0.34,0.4),(0,0,4.55), Matrix.Rotation(math.radians(1.5),4,'Y'))
    cham_box(bm,(5.4,0.22,0.26),(0,0,3.75))
    cham_box(bm,(7.0,0.5,0.16),(0,0,4.85), Matrix.Rotation(math.radians(1.5),4,'Y'))
    for sx in (-2.3,2.3):
        cham_box(bm,(0.7,0.7,0.5),(sx,0,-0.15))
S=newobj("Shrine_Beam", shrine, wood, smooth=False)
bv=S.modifiers.new("Bevel",'BEVEL'); bv.width=0.03; bv.segments=2
def tokens(bm):
    rnd=random.Random(7)
    for i,x in enumerate([-1.7,-1.05,-0.35,0.3,0.95,1.6]):
        ln=0.5+rnd.random()*0.6
        bmesh.ops.create_cube(bm,size=1,matrix=Matrix.Translation((x,0,3.62-ln/2))@Matrix.Diagonal((0.016,0.016,ln,1)))
        M=Matrix.Translation((x,0,3.62-ln))@Matrix.Rotation(rnd.uniform(-0.5,0.5),4,'Z')
        k=i%3
        if k==0:  # key
            bmesh.ops.create_cube(bm,size=1,matrix=M@Matrix.Translation((0,0,-0.2))@Matrix.Diagonal((0.012,0.03,0.34,1)))
            bmesh.ops.create_cube(bm,size=1,matrix=M@Matrix.Translation((0,0.04,-0.34))@Matrix.Diagonal((0.012,0.07,0.06,1)))
            bmesh.ops.create_cone(bm,cap_ends=True,segments=10,radius1=0.06,radius2=0.06,depth=0.012,matrix=M@Matrix.Translation((0,0,-0.02))@Matrix.Rotation(math.radians(90),4,'Y'))
        elif k==1:  # broken blade
            bmesh.ops.create_cube(bm,size=1,matrix=M@Matrix.Translation((0,0,-0.24))@Matrix.Diagonal((0.012,0.07,0.46,1)))
            bmesh.ops.create_cube(bm,size=1,matrix=M@Matrix.Translation((0,0,-0.03))@Matrix.Diagonal((0.02,0.2,0.03,1)))
        else:       # plate
            bmesh.ops.create_cone(bm,cap_ends=True,segments=12,radius1=0.13,radius2=0.13,depth=0.012,matrix=M@Matrix.Translation((0,0,-0.13))@Matrix.Rotation(math.radians(90),4,'Y'))
newobj("Shrine_Tokens", tokens, rust, smooth=False)
for o in kit.objects:
    with bpy.context.temp_override(active_object=o, object=o, selected_objects=[o], selected_editable_objects=[o]):
        for m in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
x=0; tot=0
for o in sorted(kit.objects, key=lambda o:o.name):
    o.location=(0,0,0); bb=[Vector(c) for c in o.bound_box]
    cx=(min(b.x for b in bb)+max(b.x for b in bb))/2
    o.location.x=x-min(b.x for b in bb); x+=o.dimensions.x+0.5
    n=gor.tris(o.data); tot+=n; print(o.name,n,[round(d,2) for d in o.dimensions])
print("total",tot)
