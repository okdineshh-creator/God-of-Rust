
import bpy, bmesh, sys, importlib, math
from mathutils import Vector, Matrix
sys.path.insert(0,"/Users/dineshsalunke/Documents/Roblox/Soulslike/art/tools"); import gor; importlib.reload(gor)
D=bpy.data
col=D.collections["GOR_Vane"]
for o in list(col.objects):
    if o.type=='MESH': D.objects.remove(o, do_unlink=True)
src=D.objects["Crone_Body"]; rig=D.objects["Vane_Rig"]
B={b.name:(b.head_local.copy(), b.tail_local.copy()) for b in rig.data.bones}
gnames=[g.name for g in src.vertex_groups]
deform=set(B.keys())
dom=[];inbody=[];lips=[]
for v in src.data.vertices:
    best=None;bw=0;ib=False
    for g in v.groups:
        n=gnames[g.group]
        if n=="body" and g.weight>0: ib=True
        if n=="lips" and g.weight>0: lips.append(v.co.copy())
        if n in deform and g.weight>bw: bw=g.weight;best=n
    dom.append(best); inbody.append(ib)
FING=("index","middle","pinky","ring","thumb")
def base(n): return n[:-2] if n and n[-2:] in("_l","_r") else n
def isfinger(d): return d is not None and base(d)[:-3] in FING
def tparam(co,bone):
    h,t=B[bone]; ax=t-h; return (co-h).dot(ax)/ax.length_squared
UVS=1.0
def box_uv(me):
    uv=me.uv_layers.active or me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n=p.normal; a=max(range(3), key=lambda i: abs(n[i]))
        for li in p.loop_indices:
            co=me.vertices[me.loops[li].vertex_index].co
            u_,v_=[(co.y,co.z),(co.x,co.z),(co.x,co.y)][a]; uv.data[li].uv=(u_*UVS,v_*UVS)
def finish(name, me, mat, decim=None, smooth=True, bone=None, groups=gnames):
    me.materials.clear(); me.materials.append(mat)
    sc=mat.get('gor_scale',1.0)
    if sc!=1.0 and me.uv_layers.active:
        for l in me.uv_layers.active.data: l.uv=(l.uv[0]*sc,l.uv[1]*sc)
    for p in me.polygons: p.use_smooth=smooth
    ob=D.objects.new(name, me); col.objects.link(ob)
    if bone:
        vg=ob.vertex_groups.new(name=bone); vg.add(range(len(me.vertices)),1.0,'REPLACE')
    else:
        for g in groups: ob.vertex_groups.new(name=g)
    ob.parent=rig; md=ob.modifiers.new("Armature",'ARMATURE'); md.object=rig
    if decim:
        dm=ob.modifiers.new("Dec",'DECIMATE'); dm.ratio=decim
    return ob
def add_rim(bm, rim):
    be=[e for e in bm.edges if e.is_boundary]
    if not be: return
    bm.normal_update()
    onrm={v:v.normal.copy() for e in be for v in e.verts}
    olds=set(v for e in be for v in e.verts)
    r=bmesh.ops.extrude_edge_only(bm, edges=be)
    nv=[g for g in r['geom'] if isinstance(g,bmesh.types.BMVert)]
    for v in nv:
        n=None
        for e in v.link_edges:
            o=e.other_vert(v)
            if o in olds: n=onrm[o]; break
        if n is not None: v.co -= n*rim
def make_shell(name, pred, offset, smooth=8, rim=0.02, mat=None, decim=None, post=None):
    me=src.data.copy(); me.name=name
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    keep=[inbody[v.index] and pred(v.co, dom[v.index]) for v in bm.verts]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(keep[v.index] for v in f.verts)], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    for i in range(smooth): bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True,use_axis_y=True,use_axis_z=True)
    bm.normal_update()
    for v in bm.verts: v.co += v.normal*offset
    if post: post(bm)
    if rim: add_rim(bm, rim)
    bm.normal_update(); bm.to_mesh(me); bm.free(); box_uv(me)
    return finish(name, me, mat, decim)
def prim(name, build, mat, bone, rim=0.0, smooth=True):
    me=D.meshes.new(name); bm=bmesh.new(); build(bm)
    if rim: add_rim(bm, rim)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update(); bm.to_mesh(me); bm.free(); box_uv(me)
    return finish(name, me, mat, bone=bone, smooth=smooth)
def cap(bm, center, scale, rot=None, cut=-0.15, seg=14, ring=8):
    r=bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=ring, radius=1.0)
    vs=r['verts']
    bmesh.ops.delete(bm, geom=[v for v in vs if v.co.z<cut], context='VERTS')
    vs=[v for v in vs if v.is_valid]
    M=Matrix.Translation(center) @ (rot or Matrix.Identity(4)) @ Matrix.Diagonal((*scale,1))
    bmesh.ops.transform(bm, matrix=M, verts=vs)
def tube(bm, pts, radii, seg=8, flat=(1,1)):
    rings=[]
    for i,(p,r) in enumerate(zip(pts,radii)):
        p=Vector(p)
        t=(Vector(pts[min(i+1,len(pts)-1)])-Vector(pts[max(i-1,0)])).normalized()
        a=t.cross(Vector((1,0,0)));
        if a.length<1e-3: a=t.cross(Vector((0,1,0)))
        a.normalize(); b=t.cross(a).normalized()
        rings.append([bm.verts.new(p+ (a*math.cos(2*math.pi*k/seg)*flat[0]+b*math.sin(2*math.pi*k/seg)*flat[1])*r) for k in range(seg)])
    for i in range(len(rings)-1):
        for k in range(seg):
            bm.faces.new((rings[i][k],rings[i][(k+1)%seg],rings[i+1][(k+1)%seg],rings[i+1][k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
def grid(bm, fn, nu, nv):
    vs=[[bm.verts.new(fn(u/(nu-1),v/(nv-1))) for u in range(nu)] for v in range(nv)]
    for j in range(nv-1):
        for i in range(nu-1): bm.faces.new((vs[j][i],vs[j][i+1],vs[j+1][i+1],vs[j+1][i]))
iron=gor.ph_material("VN_Iron","rusty_metal_sheet",scale=2.2,tint=(0.30,0.29,0.31),metal_from_rust=True)
under=gor.ph_material("VN_Gambeson","hessian_230",scale=9.0,tint=(0.05,0.045,0.042),metallic=0.0)
leather=gor.ph_material("VN_Leather","brown_leather",scale=5.0,tint=(0.2,0.15,0.12),metallic=0.0)
cloth=gor.ph_material("VN_Tabard","hessian_230",scale=6.0,tint=(0.14,0.03,0.026),metallic=0.0)
blade=gor.ph_material("VN_Blade","rusty_metal_sheet",scale=1.5,tint=(0.6,0.58,0.58),metal_from_rust=True)
hairm=D.materials.get("VN_Beard") or D.materials.new("VN_Beard"); hairm.use_nodes=True
hb=hairm.node_tree.nodes.get("Principled BSDF"); hb.inputs["Base Color"].default_value=(0.035,0.03,0.028,1); hb.inputs["Roughness"].default_value=0.75
def chest(bm):
    for v in bm.verts:
        if v.co.y<-0.02:
            k=max(0,1-((v.co.z-1.36)/0.17)**2)*max(0,1-(v.co.x/0.2)**2); v.co.y-=0.04*k
TOR={"spine_01","spine_02","spine_03","clavicle","pelvis"}
make_shell("Vane_Cuirass", lambda co,d: base(d) in TOR and 1.10<co.z<1.50 and abs(co.x)<0.20, 0.07, smooth=30, rim=0.035, mat=iron, post=chest)
make_shell("Vane_Fauld", lambda co,d: base(d) in {"pelvis","spine_01","thigh"} and 0.93<co.z<1.10, 0.075, smooth=24, rim=0.035, mat=iron)
for s in ("l","r"):
    sg=1 if s=="l" else -1
    make_shell("Vane_Cuisse_"+s, lambda co,d,s=s,sg=sg: d=="thigh_"+s and 0.60<co.z<0.85 and co.x*sg>0.02, 0.045, smooth=14, rim=0.025, mat=iron)
    make_shell("Vane_Greave_"+s, lambda co,d,s=s: d=="calf_"+s and 0.16<co.z<0.49, 0.045, smooth=14, rim=0.025, mat=iron)
    make_shell("Vane_Sabaton_"+s, lambda co,d,s=s,sg=sg: (d in("foot_"+s,"ball_"+s) or (d=="calf_"+s and co.z<0.17)) and co.x*sg>0, 0.03, smooth=40, rim=0, mat=iron, decim=0.5)
    make_shell("Vane_Rerebrace_"+s, lambda co,d,s=s: d=="upperarm_"+s and 0.32<tparam(co,"upperarm_"+s)<0.88, 0.036, smooth=12, rim=0.02, mat=iron)
    make_shell("Vane_Vambrace_"+s, lambda co,d,s=s: d=="lowerarm_"+s and 0.14<tparam(co,"lowerarm_"+s)<0.9, 0.036, smooth=12, rim=0.02, mat=iron)
    make_shell("Vane_Glove_"+s, lambda co,d,s=s,sg=sg: co.x*sg>0 and d is not None and d.endswith("_"+s) and (base(d)=="hand" or isfinger(d) or (d=="lowerarm_"+s and tparam(co,"lowerarm_"+s)>0.86)), 0.006, smooth=1, rim=0, mat=leather, decim=0.5)
    # pauldron lames
    sh=B["upperarm_"+s][0]; ax=(B["upperarm_"+s][1]-sh).normalized()
    tilt=Matrix.Rotation(math.radians(-24*sg),4,'Y')
    for i,(d0,sc) in enumerate([(0.0,(0.175,0.18,0.115)),(0.07,(0.16,0.165,0.105)),(0.135,(0.14,0.15,0.095))]):
        c=sh+ax*d0+Vector((sg*0.03,0.0,0.012-d0*0.15))
        prim(f"Vane_Pauldron{i}_{s}", lambda bm,c=c,sc=sc: cap(bm,c,sc,tilt,cut=-0.25), iron, "clavicle_"+s if i==0 else "upperarm_"+s, rim=0.018)
    el=B["lowerarm_"+s][0]
    prim("Vane_Couter_"+s, lambda bm: cap(bm, el+Vector((sg*0.02,0.035,-0.01)), (0.085,0.085,0.085), Matrix.Rotation(math.radians(-90),4,'X')@Matrix.Rotation(math.radians(-45*sg),4,'Y'), cut=0.05), iron, "lowerarm_"+s, rim=0.012)
    kn=B["calf_"+s][0]
    prim("Vane_Poleyn_"+s, lambda bm: cap(bm, kn+Vector((0,-0.045,0.0)), (0.1,0.1,0.11), Matrix.Rotation(math.radians(90),4,'X'), cut=0.0), iron, "calf_"+s, rim=0.012)
    # tassets (front-side plates hanging from fauld)
    def tas(u,v,sg=sg):
        ang=math.radians(-90 + sg*(18+u*62)); R=0.205+0.02*v
        return Vector((R*math.cos(ang)*0.95, -0.02+R*0.78*math.sin(ang), 0.96-0.25*v))
    prim("Vane_Tasset_"+s, lambda bm: grid(bm,tas,6,4), iron, "thigh_"+s, rim=0.012)
make_shell("Vane_Under", lambda co,d: d is not None and base(d) not in("head","neck_01","hand","foot","ball") and not isfinger(d) and co.z<1.555, 0.014, smooth=3, rim=0, mat=under, decim=0.4)
# gorget
def gorget(bm):
    def f(u,v):
        a=2*math.pi*u; r=0.118-0.035*v
        return Vector((r*math.cos(a), -0.03+r*0.95*math.sin(a), 1.505+0.095*v))
    grid(bm,f,17,4)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
prim("Vane_Gorget", gorget, iron, "spine_03", rim=0.012)
# belt
def belt(bm):
    def f(u,v):
        a=2*math.pi*u
        return Vector((0.215*math.cos(a), -0.02+0.17*math.sin(a), 1.075+0.07*v))
    grid(bm,f,25,2); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
prim("Vane_Belt", belt, leather, "pelvis", rim=0.012)
# tabard front/back
def tab(front):
    yb=-0.2 if front else 0.15
    def f(u,v):
        x=(u-0.5)*0.25*(1-0.12*v); bow=0.03*(1-(2*u-1)**2)
        y=yb+(-bow if front else bow)+(0.02*math.sin(v*5+u*3)*v)*(1 if front else -1)
        rag=(0.05*math.sin(u*17.0)+0.035*math.sin(u*41.0+1.0)) if v>0.99 else 0.0
        return Vector((x,y,1.10-(0.6+rag)*v))
    return lambda bm: grid(bm,f,13,9)
prim("Vane_TabardF", tab(True), cloth, "pelvis"); prim("Vane_TabardB", tab(False), cloth, "pelvis")
# keys at left hip
def keys(bm):
    c=Vector((0.225,-0.07,1.045))
    bmesh.ops.create_cone(bm, cap_ends=False, segments=12, radius1=0.04, radius2=0.04, depth=0.008, matrix=Matrix.Translation(c+Vector((0.012,0,-0.04)))@Matrix.Rotation(math.radians(90),4,'Y'))
    for i,(dy,ln,rz) in enumerate([(-0.03,0.13,8),(0.0,0.15,-4),(0.03,0.12,10),(0.012,0.1,-12)]):
        M=Matrix.Translation(c+Vector((0.014+0.004*i,dy,-0.075)))@Matrix.Rotation(math.radians(rz),4,'X')
        bmesh.ops.create_cube(bm, size=1, matrix=M@Matrix.Translation((0,0,-ln/2))@Matrix.Diagonal((0.006,0.012,ln,1)))
        bmesh.ops.create_cube(bm, size=1, matrix=M@Matrix.Translation((0,0.014,-ln+0.012))@Matrix.Diagonal((0.006,0.026,0.022,1)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.02, radius2=0.02, depth=0.006, matrix=M@Matrix.Rotation(math.radians(90),4,'Y'))
prim("Vane_Keys", keys, blade, "pelvis", smooth=False)
# sword: Long Toll, held in right hand, blade up
def sword(bm):
    hp=Vector((-0.545,-0.275,1.105))
    L=1.3; w=0.05; th=0.009
    prof=[(0.0,1.0),(0.25,0.97),(0.8,0.86),(0.93,0.6),(1.0,0.02)]
    rings=[]
    for t,k in prof:
        z=0.12+L*t
        rings.append([bm.verts.new(hp+Vector((0,-w*k,z))),bm.verts.new(hp+Vector((th*k,0,z))),bm.verts.new(hp+Vector((0,w*k,z))),bm.verts.new(hp+Vector((-th*k,0,z)))])
    for i in range(len(rings)-1):
        for k in range(4): bm.faces.new((rings[i][k],rings[i][(k+1)%4],rings[i+1][(k+1)%4],rings[i+1][k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bmesh.ops.create_cube(bm,size=1,matrix=Matrix.Translation(hp+Vector((0,0,0.105)))@Matrix.Diagonal((0.028,0.34,0.03,1)))
    bmesh.ops.create_cone(bm,cap_ends=True,segments=10,radius1=0.019,radius2=0.016,depth=0.3,matrix=Matrix.Translation(hp+Vector((0,0,-0.055))))
    bmesh.ops.create_uvsphere(bm,u_segments=10,v_segments=6,radius=0.034,matrix=Matrix.Translation(hp+Vector((0,0,-0.225)))@Matrix.Diagonal((0.7,1,1,1)))
prim("Vane_LongToll", sword, blade, "hand_r", smooth=False)
# head + hair from Crone export meshes
def headxf(co):
    P=Vector((0,-0.025,1.60)); w=min(1,max(0,(co.z-1.56)/0.06)); return P+(co-P)*(1-0.05*w)
def take(srcname, name, pred=None, xf=headxf, mat=None, post=None):
    so=D.objects[srcname]; me=so.data.copy(); me.name=name
    names=[g.name for g in so.vertex_groups]
    bm=bmesh.new(); bm.from_mesh(me)
    if pred:
        dl=bm.verts.layers.deform.verify()
        def domv(v):
            best=None;bw=0
            for gi,w in v[dl].items():
                if names[gi] in deform and w>bw: bw=w;best=names[gi]
            return best
        keep={v:pred(v.co,domv(v)) for v in bm.verts}
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not all(keep[v] for v in f.verts)], context='FACES')
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    if post: post(bm)
    for v in bm.verts: v.co=xf(v.co)
    bm.normal_update(); bm.to_mesh(me); bm.free()
    ob=D.objects.new(name, me); col.objects.link(ob)
    for g in names: ob.vertex_groups.new(name=g)
    if mat: me.materials.clear(); me.materials.append(mat)
    ob.parent=rig; md=ob.modifiers.new("Armature",'ARMATURE'); md.object=rig
    return ob
take("GOR_Crone_Body","Vane_Head", pred=lambda co,d: co.z>1.50 and abs(co.x)<0.16)
for a,b in (("GOR_Crone_Eyes","Vane_Eyes"),("GOR_Crone_Brows","Vane_Brows"),("GOR_Crone_Lashes","Vane_Lashes")): take(a,b)
def longtail(bm):
    for v in bm.verts:
        if v.co.y>0.075 and v.co.z<1.70: v.co.z -= (1.70-v.co.z)*1.5; v.co.y += 0.01
take("GOR_Crone_Hair","Vane_Hair", post=longtail)
# french beard
lx=[c.x for c in lips]; ly=min(c.y for c in lips); lz=sum(c.z for c in lips)/len(lips); ltop=max(c.z for c in lips); lbot=min(c.z for c in lips)
hv=[v.co for v in src.data.vertices if inbody[v.index] and dom[v.index]=="head" and abs(v.co.x)<0.02 and v.co.y<-0.05]
chz=min(c.z for c in hv); chy=min(c.y for c in hv if c.z<chz+0.02)
print("lips",ly,lz,ltop,lbot,"chin",chy,chz)
def beard(bm):
    for sg in (1,-1):
        tube(bm,[(sg*0.002,ly-0.004,ltop+0.012),(sg*0.02,ly-0.003,ltop+0.008),(sg*0.037,ly+0.008,ltop-0.006),(sg*0.046,ly+0.02,lbot-0.022)],[0.009,0.0085,0.0065,0.002],seg=8)
    tube(bm,[(0,ly+0.004,lbot-0.006),(0,chy-0.006,chz+0.03),(0,chy-0.01,chz-0.005),(0,chy-0.006,chz-0.035),(0,chy+0.0,chz-0.062)],[0.012,0.028,0.03,0.017,0.003],seg=10,flat=(1.25,0.8))
bd=prim("Vane_Beard", beard, hairm, "head")
for v in bd.data.vertices: v.co=headxf(v.co)
tot=0
dg=bpy.context.evaluated_depsgraph_get()
for o in col.objects:
    if o.type=='MESH':
        e=o.evaluated_get(dg).data; tot+=sum(len(p.vertices)-2 for p in e.polygons)
print("tris evaluated",tot, "objects", len([o for o in col.objects if o.type=='MESH']))
