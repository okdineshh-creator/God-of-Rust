
"""GOR Vane v02 armour detail: raised rims, edge lips and rivets on the v01 plate shells.
Run once inside GOR_Vane_v02.blend:  exec(open('art/tools/vane2_armor.py').read()); detail_all()
"""
import bpy, bmesh, math
from mathutils import Vector, Matrix

RIVET = ('Cuirass', 'Pauldron', 'Fauld', 'Tasset', 'Poleyn', 'Couter', 'Gorget', 'Vambrace', 'Greave', 'Cuisse', 'Rerebrace')

def detail(o):
    if o.get('gor_rim'): return None
    ss = next((m for m in o.modifiers if m.type == 'SUBSURF'), None)
    if ss:
        n = len(o.data.polygons); ss.levels = 2 if n <= 100 else (1 if n <= 600 or 'Cuirass' in o.name else 0)
        if ss.levels == 0: o.modifiers.remove(ss)
        else:
            with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
                bpy.ops.object.modifier_apply(modifier=ss.name)
    me = o.data
    bm = bmesh.new(); bm.from_mesh(me); bm.normal_update()
    size = max(o.dimensions)
    w = 0.008 if size < 0.25 else 0.012
    h = 0.0035 if size < 0.25 else 0.005
    r = bmesh.ops.inset_region(bm, faces=bm.faces[:], thickness=w, depth=0.0, use_boundary=True, use_even_offset=False)
    band = r['faces']
    bm.normal_update(); pn = {tuple(round(c, 5) for c in v.co): v.normal.copy() for v in bm.verts if v.is_boundary}
    if band:
        ex = bmesh.ops.extrude_face_region(bm, geom=band)
        nv = [g for g in ex['geom'] if isinstance(g, bmesh.types.BMVert)]
        nf = [g for g in ex['geom'] if isinstance(g, bmesh.types.BMFace)]
        bm.normal_update()
        for v in nv: v.co += v.normal * h
        # rivets
        if any(k in o.name for k in RIVET):
            dl = bm.verts.layers.deform.verify()
            picks = []
            for f in nf:
                c = f.calc_center_median()
                if all((c - q[0]).length > 0.05 for q in picks): picks.append((c, f.normal.copy(), dict(f.verts[0][dl])))
            for c, n, wts in picks:
                rot = n.to_track_quat('Z', 'Y').to_matrix().to_4x4()
                g = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.0038, matrix=Matrix.Translation(c + n * 0.0008) @ rot @ Matrix.Diagonal((1, 1, 0.6, 1)))
                for v in g['verts']:
                    for gi, wt in wts.items(): v[dl][gi] = wt
        # inner lip on the open edge
        be = [e for e in bm.edges if e.is_boundary]
        if be:
            bm.normal_update()
            ex = bmesh.ops.extrude_edge_only(bm, edges=be)
            for v in [g for g in ex['geom'] if isinstance(g, bmesh.types.BMVert)]:
                v.co -= pn.get(tuple(round(c, 5) for c in v.co), v.normal) * (h + 0.006)
    for f in bm.faces: f.smooth = True
    bm.to_mesh(me); bm.free()
    me.set_sharp_from_angle(angle=math.radians(38))
    o['gor_rim'] = 1
    return len(me.polygons)

def reappend(v01=None):
    """Replace the iron pieces in collection V01 with fresh copies from GOR_Vane_v01.blend."""
    import os
    v01 = v01 or os.path.join(os.path.dirname(bpy.data.filepath), 'GOR_Vane_v01.blend')
    col = bpy.data.collections['V01']; rig = bpy.data.objects['Vane_Rig']
    names = [o.name for o in col.objects if o.type == 'MESH' and any(s.material and s.material.name == 'VN_Iron' for s in o.material_slots)]
    for n in names:
        o = bpy.data.objects[n]; me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if me.users == 0: bpy.data.meshes.remove(me)
    before = set(bpy.data.objects); mats = set(bpy.data.materials)
    with bpy.data.libraries.load(v01, link=False) as (src, dst):
        dst.objects = [n for n in names if n in src.objects]
    for o in dst.objects:
        col.objects.link(o)
        o.parent = rig
        for m in o.modifiers:
            if m.type == 'ARMATURE': m.object = rig
        ss = o.modifiers.new('ss', 'SUBSURF'); ss.levels = 2
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
            bpy.ops.object.modifier_move_to_index(modifier='ss', index=0)
    for m in set(bpy.data.materials) - mats:
        base = bpy.data.materials.get(m.name.rsplit('.', 1)[0])
        if base and base is not m: m.user_remap(base); bpy.data.materials.remove(m)
    for o in set(bpy.data.objects) - before - set(dst.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    return names

def detail_all():
    out = {}
    for o in bpy.data.collections['V01'].objects:
        if o.type == 'MESH' and any(s.material and s.material.name == 'VN_Iron' for s in o.material_slots):
            out[o.name] = detail(o)
    print(out)
