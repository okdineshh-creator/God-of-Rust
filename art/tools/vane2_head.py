
"""GOR Vane v02 head: regenerate the MPFB head set and fit it to the v01 rig.
Run inside art/characters/GOR_Vane_v02.blend:  exec(open('art/tools/vane2_head.py').read()); build()
"""
import bpy, os, glob, math
from mathutils import Vector, Matrix
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

UD = os.path.expanduser('~/Library/Application Support/Blender/5.3/extensions/.user/blender_org/mpfb/data')
SKULL_TOP = 1.826
MACRO = {'gender': 1.0, 'age': 0.74, 'muscle': 0.9, 'weight': 0.58, 'proportions': 0.6, 'height': 0.6,
         'cupsize': 0.5, 'firmness': 0.5, 'race': {'asian': 0.0, 'caucasian': 1.0, 'african': 0.0}}
TARGETS = {
    'head-square': 0.55, 'head-rectangular': 0.35, 'head-age-incr': 0.35,
    'chin-width-incr': 0.6, 'chin-prominent-incr': 0.45, 'chin-bones-incr': 0.7, 'chin-height-incr': 0.25,
    'l-cheek-bones-incr': 0.55, 'r-cheek-bones-incr': 0.55, 'l-cheek-volume-decr': 0.45, 'r-cheek-volume-decr': 0.45,
    'eyebrows-trans-down': 0.6, 'eyebrows-angle-down': 0.35, 'eyebrows-trans-forward': 0.5,
    'nose-hump-incr': 0.5, 'nose-width1-incr': 0.3, 'nose-width2-incr': 0.35, 'nose-scale-vert-incr': 0.25,
    'nose-scale-depth-incr': 0.3,
    'mouth-scale-horiz-incr': 0.3, 'mouth-angles-down': 0.4, 'mouth-upperlip-volume-decr': 0.5, 'mouth-lowerlip-volume-decr': 0.35,
    'neck-scale-horiz-incr': 0.6, 'neck-scale-depth-incr': 0.4,
    'l-eye-scale-decr': 0.25, 'r-eye-scale-decr': 0.25, 'l-eye-bag-incr': 0.5, 'r-eye-bag-incr': 0.5,
    'l-eye-eyefold-down': 0.4, 'r-eye-eyefold-down': 0.4,
    'forehead-temple-decr': 0.3,
}
SKIN = 'old_caucasian_male'
EYE_TEX = 'grey_eye.png'
# per-character settings (art/tools/crone3_head.py overrides these and reuses the functions below)
RIG = 'Vane_Rig'; PREFIX = 'Vane2_'
BEARD_TEX = 'GOR_Vane_Beard_v02'; BEARD_MAT = 'VN2_Beard'; BEARD_RGB = (0.93, 0.92, 0.9); BEARD_STYLE = 'french'
HAIR_LOOK = (('Hair', 0.1, 1.35), ('Brows', 0.12, 0.75))   # (part, saturation, value)
BEARD_THICK = (0.008, 0.012); BEARD_POINT = 0.06; BEARD_BACK = 0.118; BEARD_SMOOTH = 0   # shell thickness (base, extra at chin), chin point, reach toward the ear, edge smoothing passes
EYE_LOOK = None   # (saturation, value) for the iris texture, or None
BEARD_SUBDIV = 0   # 1 = cut the beard outline on a finer copy of the face (cleaner edge)
BEARD_ERODE = 0; BEARD_GRAIN = (2, 6, 24); BEARD_VAL = (0.2, 0.62, 1.4)   # spike-trim passes, strand widths (px), value floor / range / gamma
ASSETS = [  # (kind, folder, name, asset_type)
    ('Eyes', 'eyes', 'low-poly', 'Eyes'), ('Teeth', 'teeth', 'teeth_base', 'Teeth'),
    ('Brows', 'eyebrows', 'eyebrow009', 'Eyebrows'), ('Lashes', 'eyelashes', 'eyelashes02', 'Eyelashes'),
    ('Tongue', 'tongue', 'tongue01', 'Tongue'), ('Hair', 'hair', 'ponytail01', 'Hair'),
]

def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def clear_old():
    for o in list(bpy.data.objects):
        if o.name.startswith(PREFIX):
            bpy.data.objects.remove(o, do_unlink=True)

def make_human(skin=SKIN, macro=MACRO, targets=TARGETS):
    bpy.ops.object.select_all(action='DESELECT')
    base = HumanService.create_human(mask_helpers=True, detailed_helpers=False, extra_vertex_groups=True,
                                     feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
    bpy.context.view_layer.objects.active = base
    for name, w in targets.items():
        TargetService.load_target(base, TargetService.target_full_path(name), weight=w, name=name)
    parts = {}
    for kind, folder, name, atype in ASSETS:
        f = glob.glob(os.path.join(UD, folder, name, '*.mhclo'))[0]
        parts[kind] = HumanService.add_mhclo_asset(f, base, asset_type=atype, subdiv_levels=0,
                                                   material_type='MAKESKIN', set_up_rigging=False)
    mh = glob.glob(os.path.join(UD, 'skins', skin, '*.mhmat'))[0]
    HumanService.set_character_skin(mh, base, skin_type='ENHANCED')
    return base, parts

def fit(base, parts):
    rig = bpy.data.objects[RIG]
    bpy.context.view_layer.objects.active = base
    TargetService.bake_targets(base)
    objs = {'Head': base}; objs.update(parts)
    for o in objs.values():
        for m in list(o.modifiers): o.modifiers.remove(m)
        if o.data.shape_keys: o.shape_key_clear()
        o.parent = None
        o.data.transform(o.matrix_world); o.matrix_world = Matrix.Identity(4)
    # drop helper geometry
    import bmesh
    gi = base.vertex_groups['body'].index
    bm = bmesh.new(); bm.from_mesh(base.data)
    dl = bm.verts.layers.deform.verify()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if gi not in v[dl]], context='VERTS')
    top = max(v.co.z for v in bm.verts)
    k = SKULL_TOP / top
    bm.to_mesh(base.data); bm.free()
    S = Matrix.Scale(k, 4)
    for o in objs.values(): o.data.transform(S)
    # cut the body below the neck
    bm = bmesh.new(); bm.from_mesh(base.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 1.505 or (abs(v.co.x) > 0.15 and v.co.z < 1.575)], context='VERTS')
    bm.to_mesh(base.data); bm.free()
    for kind, o in objs.items():
        o.name = PREFIX + kind; o.data.name = o.name
        o.vertex_groups.clear()
        gh = o.vertex_groups.new(name='head'); gn = o.vertex_groups.new(name='neck_01'); gs = o.vertex_groups.new(name='spine_03')
        for v in o.data.vertices:
            z, y = v.co.z, v.co.y
            wh = smooth(1.585, 1.655, z - 0.25 * (y + 0.05)) if kind in ('Head', 'Hair') else 1.0
            ws = (1 - smooth(1.50, 1.56, z)) * (1 - wh)
            wn = max(0.0, 1 - wh - ws)
            if wh > 1e-4: gh.add([v.index], wh, 'REPLACE')
            if wn > 1e-4: gn.add([v.index], wn, 'REPLACE')
            if ws > 1e-4: gs.add([v.index], ws, 'REPLACE')
        m = o.modifiers.new('Armature', 'ARMATURE'); m.object = rig
        o.parent = rig
        for p in o.data.polygons: p.use_smooth = True
        for c in list(o.users_collection): c.objects.unlink(o)
        bpy.context.scene.collection.objects.link(o)
    return k, objs

def look(objs):
    # grey eyes
    f = os.path.join(UD, 'eyes', 'materials', EYE_TEX)
    for s in objs['Eyes'].material_slots:
        for n in s.material.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image: n.image = bpy.data.images.load(f, check_existing=True)
        if EYE_LOOK:
            nt = s.material.node_tree
            tex = next((n for n in nt.nodes if n.type == 'TEX_IMAGE' and n.image), None)
            if tex:
                hs = nt.nodes.new('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = EYE_LOOK[0]; hs.inputs['Value'].default_value = EYE_LOOK[1]
                for l in list(tex.outputs['Color'].links):
                    to = l.to_socket; nt.links.remove(l); nt.links.new(hs.outputs['Color'], to)
                nt.links.new(tex.outputs['Color'], hs.inputs['Color'])
    # grey hair, brows
    for kind, sat, val in HAIR_LOOK:
        for s in objs[kind].material_slots:
            nt = s.material.node_tree
            tex = next((n for n in nt.nodes if n.type == 'TEX_IMAGE' and n.image), None)
            bsdf = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if not tex or not bsdf: continue
            hs = nt.nodes.new('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value = sat; hs.inputs['Value'].default_value = val
            nt.links.new(tex.outputs['Color'], hs.inputs['Color']); nt.links.new(hs.outputs['Color'], bsdf.inputs['Base Color'])

SKIN_TINT = (0.88, 0.74, 0.66)
TEXDIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))), 'characters', 'textures')

def tint_skin(head):
    for s in head.material_slots:
        nt = s.material.node_tree
        tex = next((n for n in nt.nodes if n.type == 'TEX_IMAGE' and n.image and 'diffuse' in n.image.filepath.lower()), None)
        if not tex: continue
        for l in list(tex.outputs['Color'].links):
            mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'
            mx.inputs[0].default_value = 1.0; mx.inputs[7].default_value = (*SKIN_TINT, 1)
            to = l.to_socket; nt.links.remove(l)
            nt.links.new(tex.outputs['Color'], mx.inputs[6]); nt.links.new(mx.outputs[2], to)

def beard_texture():
    import numpy as np
    os.makedirs(TEXDIR, exist_ok=True)
    f = os.path.join(TEXDIR, BEARD_TEX + '.png')
    N = 512; rng = np.random.default_rng(7)
    def cols(width):
        c = rng.random(N + width); k = np.ones(width) / width
        return np.convolve(c, k, 'valid')[:N]
    s = 0.5 * cols(BEARD_GRAIN[0]) + 0.3 * cols(BEARD_GRAIN[1]) + 0.2 * cols(BEARD_GRAIN[2])
    s = (s - s.min()) / (s.max() - s.min())
    img = np.tile(s[None, :], (N, 1))
    wob = rng.random((N // 8, N)).repeat(8, axis=0) * 0.12
    v = np.clip(BEARD_VAL[0] + BEARD_VAL[1] * img ** BEARD_VAL[2] + wob - 0.06, 0, 1)
    rgb = np.stack([v * BEARD_RGB[0], v * BEARD_RGB[1], v * BEARD_RGB[2], np.ones_like(v)], -1).astype(np.float32)
    im = bpy.data.images.get(BEARD_TEX) or bpy.data.images.new(BEARD_TEX, N, N)
    im.pixels.foreach_set(rgb.ravel()); im.filepath_raw = f; im.file_format = 'PNG'; im.save()
    return im

def make_beard(head):
    import bmesh
    from mathutils.bvhtree import BVHTree
    from mathutils import noise
    rig = bpy.data.objects[RIG]
    me = head.data
    lips = [i for i, s in enumerate(head.material_slots) if 'lips' in s.material.name]
    ears = [i for i, s in enumerate(head.material_slots) if 'ears' in s.material.name]
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bm.normal_update()
    bvh = BVHTree.FromBMesh(bm)
    lf = [f for f in bm.faces if f.material_index in lips]
    M = sum((f.calc_center_median() for f in lf), Vector()) / len(lf)
    half = max(abs(f.calc_center_median().x) for f in lf)
    chin_z = min(v.co.z for v in bm.verts if abs(v.co.x) < 0.015 and v.co.y < M.y + 0.035 and v.co.z < M.z)
    if BEARD_SUBDIV:
        cand = [f for f in bm.faces if f.calc_center_median().y - M.y < BEARD_BACK + 0.03 and chin_z - 0.04 < f.calc_center_median().z < M.z + 0.06]
        bmesh.ops.subdivide_edges(bm, edges=list({e for f in cand for e in f.edges}), cuts=BEARD_SUBDIV, use_grid_fill=True)
        bm.faces.ensure_lookup_table(); bm.normal_update()
    keep = []
    for f in bm.faces:
        if f.material_index in lips or (BEARD_SMOOTH and f.material_index in ears): continue
        c = f.calc_center_median(); n = f.normal
        ax, yb, dz = abs(c.x), c.y - M.y, c.z - M.z
        if yb > BEARD_BACK or c.z < chin_z - 0.016: continue
        zu = 0.002 + min(max(yb - 0.035, 0.0), 0.08) * 0.95
        stache = ax < half + 0.014 and 0 <= dz < 0.024 and yb < 0.04 and n.z > -0.7
        if not (dz < zu or stache): continue
        if BEARD_STYLE == 'french' and ax > half + 0.016: continue      # French beard: moustache + pointed chin beard, cheeks bare
        if yb > 0.06 and dz < -0.05: continue
        if not (BEARD_SMOOTH and stache) and bvh.ray_cast(c + n * 0.002, n, 0.25)[0] is not None: continue
        keep.append(f)
    kept = set(keep)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in kept], context='FACES')
    # drop tiny islands
    bm.verts.ensure_lookup_table()
    seen = set(); islands = []
    for v in bm.verts:
        if v in seen: continue
        st = [v]; isl = []; seen.add(v)
        while st:
            a = st.pop(); isl.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen: seen.add(b); st.append(b)
        islands.append(isl)
    islands.sort(key=len, reverse=True)
    for isl in islands[1:]:
        bmesh.ops.delete(bm, geom=isl, context='VERTS')
    for _ in range(BEARD_ERODE):       # trim spikes
        spikes = [f for f in bm.faces if sum(1 for e in f.edges if e.is_boundary) >= 2]
        if spikes: bmesh.ops.delete(bm, geom=spikes, context='FACES')
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    for _ in range(BEARD_SMOOTH):      # relax the outline so the beard edge reads as a clean line
        new = {}
        for v in bm.verts:
            if not v.is_boundary: continue
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2: new[v] = v.co * 0.4 + (nb[0].co + nb[1].co) * 0.3
        for v, co in new.items(): v.co = co
    bm.normal_update()
    # ring distance from the boundary
    dist = {v: (0 if v.is_boundary else None) for v in bm.verts}
    front = [v for v in bm.verts if v.is_boundary]; d = 0
    while front:
        d += 1; nxt = []
        for a in front:
            for e in a.link_edges:
                b = e.other_vert(a)
                if dist[b] is None: dist[b] = d; nxt.append(b)
        front = nxt
    for v in bm.verts:
        ax, z = abs(v.co.x), v.co.z
        tp = smooth(0, 3, dist[v] or 0)
        chin = (1 - smooth(0.02, 0.075, ax)) * smooth(M.z - 0.012, M.z - 0.04, z)
        t = BEARD_THICK[0] + BEARD_THICK[1] * chin
        if z > M.z: t = 0.007
        off = v.normal * (t * tp - 0.001 * (1 - tp))
        q = smooth(M.z - 0.02, chin_z, z) * (1 - smooth(0.004, 0.04, ax)) * tp
        off += Vector((0, -0.25, -1)) * (BEARD_POINT * q)
        v.co += off
    nm = bpy.data.meshes.new(PREFIX + 'Beard'); bm.to_mesh(nm); bm.free()
    o = bpy.data.objects.new(PREFIX + 'Beard', nm); bpy.context.scene.collection.objects.link(o)
    for g in head.vertex_groups: o.vertex_groups.new(name=g.name)   # indices preserved in deform layer
    ss = o.modifiers.new('ss', 'SUBSURF'); ss.levels = 1; ss.subdivision_type = 'SIMPLE' if BEARD_SUBDIV else 'CATMULL_CLARK'
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.object.modifier_apply(modifier='ss')
    nm = o.data
    uv = nm.uv_layers.active or nm.uv_layers.new(name='UVMap')
    bm = bmesh.new(); bm.from_mesh(nm); bm.normal_update()
    for v in bm.verts:
        if v.is_boundary: continue
        a = noise.noise(v.co * 55.0); b = noise.noise(v.co * 160.0 + Vector((3, 1, 7)))
        v.co += v.normal * (0.0035 * a + 0.0015 * b) + Vector((0, 0, -1)) * 0.004 * max(0.0, a)
    ul = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            c = l.vert.co
            l[ul].uv = (math.atan2(c.x, -(c.y + 0.03)) / math.pi * 3.0 + 0.5, (c.z - 1.45) * 4.0)
        f.smooth = True
    bm.to_mesh(nm); bm.free()
    mat = bpy.data.materials.get(BEARD_MAT) or bpy.data.materials.new(BEARD_MAT)
    mat.use_nodes = True; nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled'); tx = nt.nodes.new('ShaderNodeTexImage')
    tx.image = beard_texture(); bs.inputs['Roughness'].default_value = 0.6
    nt.links.new(tx.outputs['Color'], bs.inputs['Base Color']); nt.links.new(bs.outputs[0], out.inputs[0])
    nm.materials.clear(); nm.materials.append(mat)
    m = o.modifiers.new('Armature', 'ARMATURE'); m.object = rig; o.parent = rig
    return o


def face_rig(objs=None):
    """Add jaw, brow and upper-lid bones to Vane_Rig and weight the head set to them (expressions)."""
    from mathutils.kdtree import KDTree
    rig = bpy.data.objects[RIG]
    objs = objs or {o.name[len(PREFIX):]: o for o in bpy.data.objects if o.name.startswith(PREFIX)}
    head = objs['Head']; me = head.data
    lips = [i for i, s in enumerate(head.material_slots) if 'lips' in s.material.name]
    lf = [p for p in me.polygons if p.material_index in lips]
    M = sum((p.center for p in lf), Vector()) / len(lf)
    chin_z = min(v.co.z for v in me.vertices if abs(v.co.x) < 0.015 and v.co.y < M.y + 0.035 and v.co.z < M.z)
    ev = objs['Eyes'].data.vertices
    eye = {}
    for side, sg in (('l', 1), ('r', -1)):
        pts = [v.co for v in ev if v.co.x * sg > 0]
        eye[side] = sum(pts, Vector()) / len(pts)
    bv = objs['Brows'].data.vertices
    brow = {}
    for side, sg in (('l', 1), ('r', -1)):
        pts = [v.co for v in bv if v.co.x * sg > 0]
        brow[side] = sum(pts, Vector()) / len(pts)
    hinge = Vector((0, M.y + 0.105, M.z + 0.035))
    # bones
    bpy.context.view_layer.objects.active = rig
    for o in bpy.context.selected_objects: o.select_set(False)
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = rig.data.edit_bones
    def bone(name, h, t):
        b = eb.get(name) or eb.new(name)
        b.head = h; b.tail = t; b.parent = eb['head']; b.use_connect = False; b.roll = 0; b.use_deform = True
    bone('jaw', hinge, Vector((0, M.y + 0.01, chin_z + 0.01)))
    for s in ('l', 'r'):
        bone('brow_' + s, brow[s], brow[s] + Vector((0, -0.03, 0)))
        bone('lid_' + s, eye[s], eye[s] + Vector((0, -0.03, 0)))
    bpy.ops.object.mode_set(mode='OBJECT')
    kd = KDTree(len(bv))
    for i, v in enumerate(bv): kd.insert(v.co, i)
    kd.balance()

    lipv = {vi for p in lf for vi in p.vertices}
    half = max(abs(me.vertices[i].co.x) for i in lipv)
    seam = [me.vertices[i] for i in lipv if abs(me.vertices[i].normal.z) > 0.6 and abs(me.vertices[i].co.x) < half * 0.7]
    seam_z = sum(v.co.z for v in seam) / len(seam) if seam else M.z
    hk = KDTree(len(me.vertices))
    for v in me.vertices: hk.insert(v.co, v.index)
    hk.balance()
    def wjaw_v(v):
        co = v.co
        zl = seam_z + min(max((co.y - (M.y + 0.02)) / 0.085, 0.0), 1.0) * 0.035
        soft = smooth(zl + 0.002, zl - 0.012, co.z)
        if co.y < M.y + 0.04 and abs(co.x) < half:
            c = smooth(half * 0.97, half * 0.65, abs(co.x))
            sharp = smooth(seam_z + 0.0004, seam_z - 0.0012, co.z)
            if abs(co.z - seam_z) < 0.004 and v.normal.z > 0.3: sharp = 1.0
            if abs(co.z - seam_z) < 0.004 and v.normal.z < -0.3: sharp = 0.0
            soft = soft + (sharp - soft) * c
        return (soft * (1 - smooth(M.y + 0.075, M.y + 0.115, co.y)) * smooth(chin_z - 0.04, chin_z - 0.012, co.z))
    WJ = [wjaw_v(v) for v in me.vertices]
    def wjaw(co):
        return WJ[hk.find(co)[1]]
    def wbrow(co):
        return 0.85 * smooth(0.024, 0.005, kd.find(co)[1])
    def wlid(co, s):
        e = eye[s]; d = (co - e).length
        return smooth(-0.001, 0.005, co.z - e.z) * smooth(0.024, 0.013, d) * (1.0 if co.y < e.y + 0.012 else 0.0)

    def setw(o, fn):
        gs = {n: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)) for n in ('jaw', 'brow_l', 'brow_r', 'lid_l', 'lid_r')}
        gh = o.vertex_groups['head']
        for v in o.data.vertices:
            for g in gs.values(): g.remove([v.index])
            try: wh = gh.weight(v.index)
            except RuntimeError: wh = 0.0
            if wh <= 0: continue
            w = {k: x * wh for k, x in fn(v.co).items() if x > 1e-3}
            tot = sum(w.values())
            if tot <= 0: continue
            if tot > 1: w = {k: x / tot for k, x in w.items()}; tot = 1.0
            for k, x in w.items(): gs[k].add([v.index], x, 'REPLACE')
            gh.add([v.index], max(wh * 0 + wh - tot, 0.0), 'REPLACE')

    def skin(co):
        s = 'l' if co.x > 0 else 'r'
        l = wlid(co, s); b = wbrow(co) * (1 - l) if co.z > eye[s].z + 0.004 else 0.0
        return {'jaw': wjaw(co), 'brow_' + s: b, 'lid_' + s: l}
    setw(head, skin)
    if 'Beard' in objs:
        def wbeard(co):
            near = hk.find_n(co, 4)
            return {'jaw': sum(WJ[i] for _, i, _ in near) / len(near) if co.z < seam_z - 0.001 else 0.0}
        setw(objs['Beard'], wbeard)
    tz = sorted(v.co.z for v in objs['Teeth'].data.vertices); tmid = tz[len(tz) // 2]
    setw(objs['Teeth'], lambda co: {'jaw': 1.0 if co.z < tmid else 0.0})
    setw(objs['Tongue'], lambda co: {'jaw': 1.0})
    setw(objs['Brows'], lambda co: {('brow_l' if co.x > 0 else 'brow_r'): 1.0})
    setw(objs['Lashes'], lambda co: {('lid_l' if co.x > 0 else 'lid_r'): 1.0 if co.z > eye['l' if co.x > 0 else 'r'].z + 0.001 else 0.0})
    return {'M': tuple(M), 'chin_z': chin_z, 'eye': {k: tuple(v) for k, v in eye.items()}}

def pose_face(jaw=0.0, brow=0.0, lid=0.0):
    """Look-dev check: jaw open (deg), brows down (m), lids closed (deg)."""
    rig = bpy.data.objects[RIG]; pb = rig.pose.bones
    def rot_world_x(b, deg):
        b.rotation_mode = 'QUATERNION'
        ax = (b.bone.matrix_local.to_3x3().inverted() @ Vector((1, 0, 0))).normalized()
        from mathutils import Quaternion
        b.rotation_quaternion = Quaternion(ax, math.radians(deg))
    rot_world_x(pb['jaw'], jaw)
    for s in ('l', 'r'):
        b = pb['brow_' + s]; b.location = b.bone.matrix_local.to_3x3().inverted() @ Vector(((0.002 if s == 'r' else -0.002) * (brow / 0.004 if brow else 0), 0, -brow))
        rot_world_x(pb['lid_' + s], lid)

def build(**kw):
    clear_old()
    base, parts = make_human(**kw)
    k, objs = fit(base, parts)
    look(objs)
    tint_skin(objs['Head'])
    objs['Beard'] = make_beard(objs['Head'])
    face_rig(objs)
    print('k', round(k, 4), {n: len(o.data.vertices) for n, o in objs.items()})
    return objs
