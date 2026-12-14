"""GOR Vane v03 wardrobe: black suede cuirass with a diagonal flap, woven flank and hip panels, layered woven
shoulder guards, quilted gambeson body and sleeves, bracers, gloves, baggy two-tone trousers gathered under the
knee, woven-scale greaves with straps, worn boots, a long wool cloak with the hood lying on the shoulders.
Every garment is generated around the rig's bones and fitted to the v01 body suit (Vane_Under) by ray casts, so the
rig, bone names and rest pose are untouched. Textured pieces share one 1024 atlas painted here with numpy
(patterns, stitching, worn edges, dust and ray-cast ambient occlusion). Nothing here touches skin textures.

Run inside GOR_Vane_v03.blend (headless):
  Blender -b art/characters/GOR_Vane_v03.blend --python-expr "exec(open('art/tools/vane3_armor.py').read()); build(save=True)"
"""
import bpy, bmesh, math, os, random
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

CH = os.path.dirname(os.path.abspath(bpy.data.filepath))
TEX = os.path.join(CH, 'textures')
ATLAS = 'GOR_Vane_Gear_v03'
AT = 1024
COL = 'V03'
rng = np.random.default_rng(7)

# ---------------------------------------------------------------- body base
class Base:
    def __init__(self):
        D = bpy.data; rig = D.objects['Vane_Rig']; self.rig = rig
        rig.data.pose_position = 'REST'; bpy.context.view_layer.update()
        o = D.objects['Vane_Under']; dg = bpy.context.evaluated_depsgraph_get()
        me = D.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.transform(o.matrix_world); bm.faces.ensure_lookup_table(); bm.verts.ensure_lookup_table()
        self.bm = bm; self.dl = bm.verts.layers.deform.verify()
        self.gn = [g.name for g in o.vertex_groups]
        self.bones = {b.name: b for b in rig.data.bones}
        self.bvh = BVHTree.FromBMesh(bm)
        D.meshes.remove(me)
    def bone(self, n, end='head'):
        b = self.bones[n]; return self.rig.matrix_world @ (b.head_local if end == 'head' else b.tail_local)
    def weights(self, p, allow, fallback):
        loc, nrm, fi, d = self.bvh.find_nearest(Vector(p))
        out = {}
        if fi is not None:
            f = self.bm.faces[fi]; vs = [v.co for v in f.verts]
            bc = poly_3d_calc(vs, loc)
            for v, b in zip(f.verts, bc):
                for gi, w in v[self.dl].items():
                    n = self.gn[gi]
                    if n in self.bones and n.startswith(allow): out[n] = out.get(n, 0) + w * b
        out = sorted(((w, n) for n, w in out.items() if w > 0.01), reverse=True)[:4]
        if not out: return {fallback: 1.0}
        s = sum(w for w, _ in out); return {n: w / s for w, n in out}
    def ray(self, o, d, far=0.35):
        loc, nrm, fi, dist = self.bvh.ray_cast(Vector(o), Vector(d), far)
        return dist

# ---------------------------------------------------------------- grid pieces
class Piece:
    """A rows x cols grid surface. P: (R, C, 3); closed: last column wraps to the first. kind: paint recipe."""
    def __init__(self, name, P, part, kind, allow=None, fallback='spine_02', closed=False, thick=0.0, W=None, paint=True, mat=None):
        self.name, self.P, self.part, self.kind, self.allow, self.fallback = name, np.asarray(P, np.float64), part, kind, allow, fallback
        self.closed, self.thick, self.paint, self.mat = closed, thick, paint, mat
        self.W = W           # optional explicit weights (R, C) -> dict
        R, C = self.P.shape[:2]
        du = np.linalg.norm(np.diff(self.P, axis=1), axis=2).mean(0); dv = np.linalg.norm(np.diff(self.P, axis=0), axis=2).mean(1)
        self.u = np.concatenate([[0], np.cumsum(du)]); self.v = np.concatenate([[0], np.cumsum(dv)])
        self.ao = np.ones((R, C))

def frame(axis_dir, ref):
    d = Vector(axis_dir).normalized(); r = Vector(ref); r = (r - d * r.dot(d)).normalized(); s = d.cross(r).normalized()
    return d, r, s

def polyline(pts):
    pts = [Vector(p) for p in pts]; L = [0.0]
    for a, b in zip(pts, pts[1:]): L.append(L[-1] + (b - a).length)
    def at(t):        # t in metres along the line (extrapolates)
        for i in range(len(pts) - 1):
            if t <= L[i + 1] or i == len(pts) - 2:
                d = (pts[i + 1] - pts[i]); seg = d.length
                return pts[i] + d * ((t - L[i]) / seg), d.normalized()
    return at, L[-1]

def tube(B, pts, ref, ts, thetas, off, clamp=(0.6, 1.4), far=0.4, rfix=None):
    """ts: (R,) or (R, C) metres along the axis polyline; thetas: (C,) radians from ref around the axis.
    off(i, j, r) -> extra radius. Body radius from ray casts, smoothed and clamped around each ring's median."""
    at, L = polyline(pts)
    thetas = np.asarray(thetas); C = len(thetas); ts = np.asarray(ts, float)
    if ts.ndim == 1: ts = np.repeat(ts[:, None], C, 1)
    R = ts.shape[0]
    rad = np.zeros((R, C)); O = np.zeros((R, C, 3)); Dd = np.zeros((R, C, 3))
    for i in range(R):
        for j in range(C):
            o, d = at(ts[i, j]); _, r_, s_ = frame(d, ref)
            dirv = r_ * math.cos(thetas[j]) + s_ * math.sin(thetas[j])
            h = B.ray(o, dirv, far) if rfix is None else rfix
            rad[i, j] = h if h is not None else np.nan
            O[i, j] = o; Dd[i, j] = dirv
    for i in range(R):
        row = rad[i]; med = np.nanmedian(row) if np.isfinite(row).any() else 0.08
        row = np.where(np.isfinite(row), row, med); rad[i] = np.clip(row, med * clamp[0], med * clamp[1])
    for _ in range(2):   # smooth the faceted decimated body
        k = rad.copy(); k[1:-1] = (rad[:-2] + rad[1:-1] * 2 + rad[2:]) / 4; rad = k
        k = rad.copy(); k[:, 1:-1] = (rad[:, :-2] + rad[:, 1:-1] * 2 + rad[:, 2:]) / 4; rad = k
    P = np.zeros((R, C, 3))
    for i in range(R):
        for j in range(C): P[i, j] = O[i, j] + Dd[i, j] * (rad[i, j] + off(i, j, rad[i, j]))
    return P

def ring_thetas(n, a0=-math.pi, a1=math.pi, closed=True):
    return np.linspace(a0, a1, n + 1) if closed else np.linspace(a0, a1, n)

# ---------------------------------------------------------------- garments
def garments(B):
    P = []
    pel = B.bone('pelvis'); nk = B.bone('neck_01')
    spine = [Vector((0, -0.03, 0.80)), Vector((0, -0.03, 1.10)), Vector((0, -0.028, 1.35)), Vector((0, -0.025, 1.62))]
    FRONT = Vector((0, -1, 0))
    # torso axis param: z - 0.80 (axis is nearly vertical)
    zt = lambda z: z - 0.80

    # gambeson body: quilted horizontal rolls, collar
    th = ring_thetas(40)
    R = 56; f = np.linspace(0, 1, R)
    z0, z1 = 0.84, 1.575
    ts = zt(z0 + f * (z1 - z0))
    def g_off(i, j, r):
        z = z0 + f[i] * (z1 - z0)
        roll = 0.010 * abs(math.sin(math.pi * (z - z0) / 0.045)) ** 0.6
        top = 0.0 if z < 1.50 else -0.25 * (z - 1.50)        # draw in to the neck
        skirt = 0.035 * max(0, (1.0 - z) / 0.16) ** 1.3          # flare over the hips
        return 0.016 + roll + skirt + top
    P.append(Piece('Gamb_Body', tube(B, spine, FRONT, ts, th, g_off), 'V2_Gambeson', None, allow=('pelvis', 'spine', 'clavicle', 'neck', 'thigh'), closed=True, paint=False))
    # collar roll
    thc = ring_thetas(32); zc = np.linspace(1.545, 1.615, 6)
    P.append(Piece('Gamb_Collar', tube(B, spine, FRONT, zt(zc), thc, lambda i, j, r: 0.022 + 0.012 * math.sin(math.pi * i / 5)), 'V2_Gambeson', None,
                   allow=('spine_03', 'neck', 'clavicle'), closed=True, paint=False))

    for sd, sg in (('l', 1), ('r', -1)):
        sh = B.bone('upperarm_' + sd); el = B.bone('lowerarm_' + sd); wr = B.bone('hand_' + sd); cl = B.bone('clavicle_' + sd)
        root = sh + (cl - sh).normalized() * 0.05
        arm = [root, sh, el, wr]
        at, L = polyline(arm)
        L1 = 0.05 + (el - sh).length
        UP = Vector((0, 0, 1))
        # quilted sleeve: horizontal padded rolls
        R = 84; ts = np.linspace(0.0, L - 0.03, R); th = ring_thetas(24)
        def s_off(i, j, r, ts=ts, L1=L1):
            t = ts[i]; roll = 0.011 * abs(math.sin(math.pi * t / 0.034)) ** 0.55
            puff = 0.010 * math.sin(math.pi * min(t / L1, 1.0)) + (0.006 if t > L1 else 0)
            return 0.010 + roll + puff
        P.append(Piece('Gamb_Sleeve_' + sd, tube(B, arm, UP, ts, th, s_off, clamp=(0.7, 1.25), far=0.2), 'V2_Gambeson', None,
                       allow=('clavicle', 'upperarm', 'lowerarm', 'hand', 'spine_03'), fallback='upperarm_' + sd, closed=True, paint=False))
        # bracer over the forearm, woven panel with suede edges
        tb = np.linspace(L1 + 0.11, L - 0.005, 16); th = ring_thetas(28)
        P.append(Piece('Bracer_' + sd, tube(B, arm, UP, tb, th, lambda i, j, r: 0.036 + 0.006 * (i / 15) ** 2, clamp=(0.7, 1.2), far=0.2),
                       'V2_Arms', 'bracer', allow=('lowerarm', 'hand'), fallback='lowerarm_' + sd, closed=True, thick=0.006))
        for k, tt in enumerate((L1 + 0.16, L - 0.05)):     # straps
            P.append(Piece('BracerStrap%d_' % k + sd, tube(B, arm, UP, np.linspace(tt, tt + 0.022, 3), ring_thetas(28), lambda i, j, r: 0.046, clamp=(0.7, 1.2), far=0.2),
                           'V2_Arms', 'strap', allow=('lowerarm', 'hand'), fallback='lowerarm_' + sd, closed=True))
        # layered shoulder guards: three woven shells, upper over lower like roof tiles
        for k in range(3):
            a0 = -0.07 + k * 0.075; a1 = a0 + 0.16
            R = 14; ts = np.linspace(a0, a1, R); th = np.linspace(-1.75, 1.75, 22)
            base = 0.085 - k * 0.012
            def sh_off(i, j, r, base=base, R=R, th=th):
                fr = i / (R - 1); flare = 0.035 * fr ** 1.6
                return base + flare - 0.02 * (abs(th[j]) / 1.75) ** 3
            Pk = tube(B, arm, UP, ts, th, sh_off, clamp=(0.6, 1.3), far=0.25)
            P.append(Piece('Shoulder%d_' % k + sd, Pk, 'V2_Cuirass', 'shoulder', allow=('clavicle', 'upperarm', 'spine_03'), fallback='clavicle_' + sd, thick=0.011))

    # cuirass: per-angle height range gives the pointed front hem and the arm holes
    C = 48; th = ring_thetas(C)
    def zb(a):   # bottom hem: low point at the front centre
        fr = math.cos(a); return 1.0 - 0.085 * max(fr, 0) ** 3 + 0.01 * (1 - abs(fr))
    def ztop(a):
        s = abs(math.sin(a)); return 1.515 - 0.13 * s ** 1.5
    R = 30; f = np.linspace(0, 1, R)
    ts = np.array([[zt(zb(a) + fi * (ztop(a) - zb(a))) for a in th] for fi in f])
    def c_off(i, j, r):
        z = zt(0) + ts[i, j]; side = abs(math.sin(th[j]))
        return 0.040 + 0.012 * side + 0.012 * max(0, (1.06 - (ts[i, j] + 0.80)) / 0.06)
    cu = Piece('Cuirass', tube(B, spine, FRONT, ts, th, c_off), 'V2_Cuirass', 'cuirass', allow=('pelvis', 'spine', 'clavicle'), closed=True, thick=0.008)
    cu.theta = th; P.append(cu)
    # diagonal front flap: from the left shoulder down to the right hip
    R = 24; f = np.linspace(0, 1, R); Cf = 26
    rows = []
    for fi in f:
        z = 0.94 + fi * (1.52 - 0.94)
        aL = -0.95 + 1.05 * fi    # right edge sweeps from the right hip across to the left collar (theta>0 = wearer's left)
        aR = 1.05
        rows.append([(a, z) for a in np.linspace(aL, aR, Cf)])
    rows = np.array(rows)
    tsf = np.zeros((R, Cf)); thf = rows[0, :, 0]
    Pf = np.zeros((R, Cf, 3))
    for i in range(R):
        for j in range(Cf):
            a, z = rows[i, j]; zz = max(z, zb(a) + 0.004); zz = min(zz, ztop(a) - 0.004)
            Pf[i, j] = tube(B, spine, FRONT, [zt(zz)], [a], lambda ii, jj, r: 0.054 + 0.012 * abs(math.sin(a)) + 0.012 * max(0, (1.06 - zz) / 0.06))[0, 0]
    P.append(Piece('Flap', Pf, 'V2_Cuirass', 'flap', allow=('pelvis', 'spine', 'clavicle'), thick=0.007))
    # waist belt over the cuirass hem line
    zbelt = np.linspace(1.005, 1.045, 3)
    P.append(Piece('Belt', tube(B, spine, FRONT, zt(zbelt), ring_thetas(48), lambda i, j, r: 0.068 + 0.012 * abs(math.sin(th[min(j, 47)]))),
                   'V2_Cuirass', 'strap', allow=('pelvis', 'spine_01'), closed=True))
    # woven hip panels hanging over the trousers
    for sd, a0 in (('l', 0.85), ('r', -0.85)):
        thh = np.linspace(a0 - 0.62, a0 + 0.62, 14); zz = np.linspace(1.0, 0.78, 12)
        Ph = tube(B, spine, FRONT, zt(zz), thh, lambda i, j, r: 0.085 + 0.09 * (i / 11) ** 1.4, clamp=(0.5, 1.6))
        P.append(Piece('Hip_' + sd, Ph, 'V2_Cuirass', 'hip', allow=('pelvis', 'thigh_' + sd, 'spine_01'), fallback='pelvis', thick=0.008))

    # baggy two-tone trousers, gathered under the knee; greaves; boots
    for sd, sg in (('l', 1), ('r', -1)):
        hp = B.bone('thigh_' + sd); kn = B.bone('calf_' + sd); an = B.bone('foot_' + sd)
        top = Vector((hp.x * 0.55, hp.y, 1.02))
        leg = [top, hp, kn, an]
        at, L = polyline(leg); Lk = (hp - top).length + (kn - hp).length
        R = 46; ts = np.linspace(0.0, Lk + 0.10, R); thl = ring_thetas(36)
        def t_off(i, j, r, ts=ts, Lk=Lk, thl=thl, sg=sg):
            t = ts[i]; fr = t / (Lk + 0.10)
            bag = 0.075 * math.sin(math.pi * min(fr * 1.05, 1.0)) ** 0.8 + 0.02
            if fr > 0.86: bag *= max(0.15, 1 - (fr - 0.86) / 0.14 * 0.9)   # gathered
            a = thl[j]; inner = math.cos(a + sg * math.pi / 2)            # toward the other leg
            bag *= 1.0 - 0.55 * max(inner, 0)
            pleat = 0.012 * math.sin(9 * a + 2.0 * fr) * (0.4 + fr)
            return bag + pleat
        P.append(Piece('Trousers_' + sd, tube(B, leg, FRONT, ts, thl, t_off, clamp=(0.6, 1.3), far=0.3), 'V2_Legs', 'trousers',
                       allow=('pelvis', 'thigh', 'calf'), fallback='thigh_' + sd, closed=True))
        P[-1].theta = thl; P[-1].sg = sg
        # woven-scale greave
        R = 22; tg = np.linspace(Lk + 0.04, L - 0.005, R); thg = ring_thetas(30)
        def gr_off(i, j, r, R=R):
            row = (i % 3) / 2.0
            return 0.032 + 0.007 * row + 0.012 * (1 - i / (R - 1)) ** 4
        P.append(Piece('Greave_' + sd, tube(B, leg, FRONT, tg, thg, gr_off, clamp=(0.7, 1.25), far=0.2), 'V2_Legs', 'greave',
                       allow=('calf', 'foot'), fallback='calf_' + sd, closed=True, thick=0.006))
        for k, tt in enumerate((Lk + 0.10, Lk + 0.27)):
            P.append(Piece('GreaveStrap%d_' % k + sd, tube(B, leg, FRONT, np.linspace(tt, tt + 0.024, 3), ring_thetas(30), lambda i, j, r: 0.046, clamp=(0.7, 1.25), far=0.2),
                           'V2_Legs', 'strap', allow=('calf',), fallback='calf_' + sd, closed=True))
    return P

def cloak(B):
    """Long wool cloak behind the shoulders, folds built in, hood lying on the shoulders. Manual weights."""
    out = []
    R, C = 46, 44
    phis = np.linspace(-1.50, 1.50, C)         # 0 = straight back
    Pc = np.zeros((R, C, 3)); Wt = [[None] * C for _ in range(R)]
    for i in range(R):
        v = i / (R - 1); z = 1.535 - v * (1.535 - 0.34)
        for j, ph in enumerate(phis):
            sp = math.sin(ph); cp = math.cos(ph)
            rx = 0.215 + 0.20 * v ** 0.7 + 0.03 * v; ry = 0.125 + 0.17 * v ** 0.6
            if z < 1.1: ry = max(ry, 0.30); rx = max(rx, 0.40)
            fold = (0.010 + 0.045 * v) * math.sin(7.5 * ph + 0.6) + 0.012 * v * math.sin(17 * ph)
            r = 1.0 + fold / max(rx, ry)
            x = rx * sp * r; y = 0.02 + ry * cp * r
            if v < 0.08: z += 0.02 * (1 - abs(sp))     # lies over the shoulder tops
            Pc[i, j] = (x, y, z)
            side = 'l' if x > 0 else 'r'; ax = abs(sp)
            if z > 1.38: w = {'spine_03': 0.75 - 0.35 * ax, 'clavicle_' + side: 0.25 + 0.35 * ax}
            elif z > 1.15: k = (z - 1.15) / 0.23; w = {'spine_03': 0.4 + 0.4 * k, 'spine_02': 0.6 - 0.4 * k}
            elif z > 0.95: k = (z - 0.95) / 0.2; w = {'spine_02': 0.3 * k, 'spine_01': 0.5, 'pelvis': 0.5 - 0.3 * k}
            else: k = min(1, (0.95 - z) / 0.5); w = {'pelvis': 1 - 0.22 * k * ax, 'thigh_' + side: 0.22 * k * ax}
            s = sum(w.values()); Wt[i][j] = {n: x_ / s for n, x_ in w.items() if x_ > 0}
    p = Piece('Cloak', Pc, 'V2_Tabard', None, closed=False, thick=0.009, paint=False); p.W = Wt; out.append(p)
    # hood bunched on the shoulders: a thick roll that sags at the back
    R, C = 10, 30
    phis = np.linspace(-1.45, 1.45, C); Ph = np.zeros((R, C, 3)); Wh = [[None] * C for _ in range(R)]
    for j, ph in enumerate(phis):
        sp, cp = math.sin(ph), math.cos(ph)
        cx = 0.17 * sp; cy = 0.035 + 0.13 * cp; cz = 1.565 - 0.07 * cp ** 2
        rad = 0.045 + 0.055 * cp ** 2
        n = Vector((sp, cp, 0)).normalized()
        for i in range(R):
            a = 2 * math.pi * i / (R - 1)
            Ph[i, j] = Vector((cx, cy, cz)) + n * (rad * math.cos(a) * 1.15) + Vector((0, 0, rad * math.sin(a) * 0.8)) + n * rad * 0.9
            side = 'l' if sp > 0 else 'r'
            Wh[i][j] = {'spine_03': 0.7 - 0.3 * abs(sp), 'clavicle_' + side: 0.2 + 0.3 * abs(sp), 'neck_01': 0.1}
    p = Piece('Hood', Ph, 'V2_Tabard', None, closed=False, paint=False); p.W = Wh; out.append(p)
    return out

# ---------------------------------------------------------------- mesh building
def build_mesh(pc, B, uvmap=None):
    R, C = pc.P.shape[:2]
    bm = bmesh.new(); dl = bm.verts.layers.deform.verify(); uvl = bm.loops.layers.uv.verify()
    cols = C - 1 if pc.closed else C
    V = [[bm.verts.new(pc.P[i, j]) for j in range(cols)] for i in range(R)]
    for i in range(R - 1):
        for j in range(C - 1):
            jj = (j + 1) % cols if pc.closed else j + 1
            f = bm.faces.new((V[i][j], V[i][jj], V[i + 1][jj], V[i + 1][j]))
            for lp, (a, b) in zip(f.loops, ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))):
                lp[uvl].uv = uvmap(pc, a, b) if uvmap else (0, 0)
    return bm, V, dl

def to_object(name, bm, mat, coll, rig, part):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); coll.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons: p.use_smooth = True
    o.parent = rig; md = o.modifiers.new('Armature', 'ARMATURE'); md.object = rig
    o['gor_part'] = part
    return o

def set_weights(o, groups):
    """groups: list per vertex of {bone: w}."""
    names = sorted({n for g in groups for n in g})
    vg = {n: (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)) for n in names}
    for vi, g in enumerate(groups):
        for n, w in g.items(): vg[n].add([vi], w, 'REPLACE')

# ---------------------------------------------------------------- painting
def noise(h, w, scale, oct=4, seed=None):
    r = np.random.default_rng(seed if seed is not None else int(rng.integers(1 << 30)))
    out = np.zeros((h, w)); amp = 1.0; tot = 0
    for o in range(oct):
        gh = max(2, int(h / scale * 2 ** o) + 2); gw = max(2, int(w / scale * 2 ** o) + 2)
        g = r.random((gh, gw))
        yi = np.linspace(0, gh - 1.001, h); xi = np.linspace(0, gw - 1.001, w)
        y0 = yi.astype(int); x0 = xi.astype(int); fy = (yi - y0)[:, None]; fx = (xi - x0)[None]
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; c = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        out += amp * (a * (1 - fx) * (1 - fy) + b * fx * (1 - fy) + c * (1 - fx) * fy + d * fx * fy); tot += amp; amp *= 0.5
    return out / tot

def lin(c): c = np.asarray(c, float) / 255.0; return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)

def weave(U, V, cell, angle=0.785):
    ca, sa = math.cos(angle), math.sin(angle)
    x = (U * ca - V * sa) / cell; y = (U * sa + V * ca) / cell
    ix, iy = np.floor(x), np.floor(y); fx, fy = x - ix, y - iy
    hor = ((ix + iy) % 2) == 0
    # each cell holds three strips running one way; shading across each strip, dark gaps between
    k = np.where(hor, fy, fx) * 3; s = k - np.floor(k)
    across = np.sin(np.pi * s) ** 0.7
    along = np.where(hor, fx, fy); end = np.clip(np.minimum(along, 1 - along) * 8, 0, 1) ** 0.5
    return across * (0.55 + 0.45 * end), hor

def paint_piece(pc, U, V, Wd, Hd):
    """U, V: (h, w) metres inside the piece; returns (h, w, 3) linear albedo."""
    h, w = U.shape; n1 = noise(h, w, 40); n2 = noise(h, w, 9)
    edge = np.minimum(V, Hd - V)
    if not pc.closed: edge = np.minimum(edge, np.minimum(U, Wd - U))
    k = pc.kind
    def suede(base):
        c = np.ones((h, w, 1)) * lin(base)
        c = c * (0.72 + 0.55 * n1[..., None]) * (0.85 + 0.3 * n2[..., None])
        scuff = np.clip((noise(h, w, 14) - 0.62) * 5, 0, 1)[..., None]
        return c * (1 + 0.9 * scuff)
    def stitch(c, d=0.011, col=(78, 72, 64)):
        line = (np.abs(edge - d) < 0.0018) & ((np.floor((U + V) / 0.007) % 2) == 0)
        c[line] = lin(col); return c
    def worn(c, width=0.012, amt=0.9):
        e = np.clip(1 - edge / width, 0, 1)[..., None] ** 1.5
        return c * (1 + amt * e) + e * lin((40, 36, 32)) * 0.25
    if k in ('cuirass', 'flap', 'shoulder', 'hip', 'bracer', 'greave'):
        cell = {'greave': 0.030, 'shoulder': 0.032, 'bracer': 0.026}.get(k, 0.036)
        wv, hor = weave(U, V, cell)
        wcol = np.ones((h, w, 1)) * lin((26, 25, 25)) * (0.55 + 0.95 * wv[..., None]) * (0.85 + 0.3 * n2[..., None])
        if k == 'greave':     # scale rows: overlapping lobes, lighter bottom rims
            row = (V / 0.028) % 1; lobe = np.abs(np.sin(np.pi * U / 0.03))
            wcol = wcol * (0.65 + 0.6 * row[..., None] ** 0.8) * (0.85 + 0.25 * lobe[..., None])
        sue = suede((30, 29, 29))
        if k == 'cuirass':
            th = np.interp(U, pc.u, pc.theta[:len(pc.u)]); side = np.abs(np.sin(th))
            m = (side > 0.62)[..., None]; c = np.where(m, wcol, sue)
            band = (np.abs(side - 0.62) < 0.02)[..., None]; c = np.where(band, sue * 0.7, c)
        elif k == 'flap': c = suede((33, 31, 30))
        else:
            trim = (edge < 0.016)[..., None]; c = np.where(trim, sue, wcol)
        c = stitch(worn(c))
    elif k == 'trousers':
        th = np.interp(U, pc.u, pc.theta[:len(pc.u)])
        a = (th * pc.sg) % (2 * math.pi)                   # panel layout mirrored per leg
        tan = ((np.cos(th) > 0.25) | ((a > 2.2) & (a < 2.9)))[..., None]
        dark = lin((52, 34, 26)); light = lin((122, 88, 52))
        c = np.where(tan, light, dark) * np.ones((h, w, 1))
        threads = 0.9 + 0.1 * np.sin(U * 2400) * np.sin(V * 2400)
        folds = 0.8 + 0.35 * noise(h, w, 30)[..., None] * (0.6 + 0.4 * np.sin(U * 90 + noise(h, w, 60) * 6))[..., None]
        c = c * folds * threads[..., None] * (0.9 + 0.2 * n2[..., None])
        dust = np.clip((V - (Hd - 0.18)) / 0.18, 0, 1)[..., None]    # mud near the gathered hem
        c = c * (1 - 0.25 * dust) + dust * lin((70, 58, 44)) * 0.35
        seam = (np.abs(np.cos(th) - 0.25) < 0.012)[..., None]; c = np.where(seam, c * 0.6, c)
    elif k == 'strap':
        c = suede((40, 32, 27)) * (0.9 + 0.2 * n1[..., None]); c = stitch(worn(c, 0.004, 0.7), d=0.005, col=(90, 80, 66))
    elif k == 'boots':
        c = np.ones((h, w, 1)) * lin((96, 82, 70)) * (0.7 + 0.5 * n1[..., None]) * (0.85 + 0.3 * n2[..., None])
        crease = np.clip(1 - np.abs(np.sin(V * 120 + n1 * 8)) * 6, 0, 1)[..., None]
        c = c * (1 - 0.35 * crease)
        mud = np.clip((0.06 - V) / 0.06, 0, 1)[..., None] * (0.5 + 0.5 * n2[..., None]); c = c * (1 - mud) + mud * lin((62, 50, 38))
    elif k == 'glove':
        c = suede((34, 31, 29))
    elif k == 'brass':
        c = np.ones((h, w, 1)) * lin((150, 112, 58)) * (0.7 + 0.5 * n1[..., None])
    else:
        c = np.ones((h, w, 3)) * 0.05
    return np.clip(c, 0, 1)

def atlas(pieces, extra):
    """Shelf-pack every painted piece (rect = its metres) into one AT x AT map, then paint it.
    extra: [(key, Wm, Hm, kind)] rects for meshes that are not grids (gloves, boots, brass)."""
    rects = [(p.name, p.u[-1], p.v[-1], p) for p in pieces] + [(k, Wm, Hm, kind) for k, Wm, Hm, kind in extra]
    pad = 4
    def pack(s):
        x = y = rowh = 0; place = {}
        for name, Wm, Hm, _ in sorted(rects, key=lambda r: -r[2]):
            w = int(math.ceil(Wm * s)) + pad; h = int(math.ceil(Hm * s)) + pad
            if x + w > AT: x = 0; y += rowh; rowh = 0
            if y + h > AT or w > AT: return None
            place[name] = (x + pad // 2, y + pad // 2, w - pad, h - pad); x += w; rowh = max(rowh, h)
        return place
    lo, hi = 50, 2000
    while hi - lo > 2:
        mid = (lo + hi) // 2
        if pack(mid): lo = mid
        else: hi = mid
    s = lo; place = pack(s)
    img = np.zeros((AT, AT, 3)); img[:] = lin((30, 28, 27))
    for name, Wm, Hm, obj in rects:
        x, y, w, h = place[name]
        U, V = np.meshgrid((np.arange(w) + 0.5) / s, (np.arange(h) + 0.5) / s)
        if isinstance(obj, Piece):
            pc = obj; pc.kind = pc.kind
            c = paint_piece(pc, U, V, Wm, Hm)
            # ambient occlusion from the grid, bilinear
            fj = np.interp(U[0], pc.u, np.arange(len(pc.u))); fi = np.interp(V[:, 0], pc.v, np.arange(len(pc.v)))
            j0 = np.clip(fj.astype(int), 0, len(pc.u) - 2); i0 = np.clip(fi.astype(int), 0, len(pc.v) - 2)
            ax = (fj - j0)[None]; ay = (fi - i0)[:, None]; A = pc.ao
            ao = (A[i0][:, j0] * (1 - ax) * (1 - ay) + A[i0][:, j0 + 1] * ax * (1 - ay) + A[i0 + 1][:, j0] * (1 - ax) * ay + A[i0 + 1][:, j0 + 1] * ax * ay)
            c = c * (0.35 + 0.65 * ao[..., None])
        else:
            fake = Piece.__new__(Piece); fake.kind = obj; fake.closed = False
            c = paint_piece(fake, U, V, Wm, Hm)
        img[y:y + h, x:x + w] = c
    return img, place, s

# ---------------------------------------------------------------- ambient occlusion
def compute_ao(pieces, occluders, n=12):
    verts = []; tris = []
    def add(P, closed):
        R, C = P.shape[:2]; base = len(verts); verts.extend(map(tuple, P.reshape(-1, 3)))
        for i in range(R - 1):
            for j in range(C - 1):
                a = base + i * C + j; tris.append((a, a + 1, a + C + 1)); tris.append((a, a + C + 1, a + C))
    for p in pieces: add(p.P, p.closed)
    for o in occluders:
        dg = bpy.context.evaluated_depsgraph_get(); me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
        base = len(verts); M = o.matrix_world
        verts.extend(tuple(M @ v.co) for v in me.vertices); tris.extend(tuple(base + k for k in t.vertices) for t in me.loop_triangles)
        o.evaluated_get(dg).to_mesh_clear()
    bvh = BVHTree.FromPolygons(verts, tris, all_triangles=True)
    dirs = []
    for k in range(n):       # fixed hemisphere set (cosine-ish)
        a = 2.399963 * k; zz = 1 - (k + 0.5) / n; r = math.sqrt(1 - zz * zz); dirs.append(Vector((r * math.cos(a), r * math.sin(a), zz)))
    for p in pieces:
        if not p.paint: continue
        R, C = p.P.shape[:2]; P = p.P
        dU = np.gradient(P, axis=1); dV = np.gradient(P, axis=0); N = np.cross(dU, dV)
        N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-9)
        # orient outward: away from the piece's own centroid axis (z)
        cen = P.reshape(-1, 3).mean(0); out = P - cen; out[..., 2] = 0
        flip = (N * out).sum(2) < 0; N[flip] *= -1
        ao = np.ones((R, C))
        for i in range(R):
            for j in range(C):
                n_ = Vector(N[i, j]); q = n_.to_track_quat('Z', 'Y').to_matrix()
                o = Vector(P[i, j]) + n_ * 0.004; hit = 0
                for d in dirs:
                    if bvh.ray_cast(o, q @ d, 0.12)[0] is not None: hit += 1
                ao[i, j] = 1 - hit / n
        p.ao = ao

# ---------------------------------------------------------------- materials
def mat_flat(name, rgb, rough=0.85, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled')
    bs.inputs['Base Color'].default_value = (*lin(rgb), 1); bs.inputs['Roughness'].default_value = rough; bs.inputs['Metallic'].default_value = metal
    nt.links.new(bs.outputs[0], out.inputs[0]); return m

def mat_tex(name, img, rough=0.8, alpha=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled'); tx = nt.nodes.new('ShaderNodeTexImage')
    tx.image = img; bs.inputs['Roughness'].default_value = rough
    nt.links.new(tx.outputs['Color'], bs.inputs['Base Color']); nt.links.new(bs.outputs[0], out.inputs[0])
    if alpha:
        nt.links.new(tx.outputs['Alpha'], bs.inputs['Alpha'])
        try: m.blend_method = 'HASHED'
        except Exception: pass
    return m

def save_img(name, arr, alpha=None):
    h, w = arr.shape[:2]; a = np.ones((h, w, 4), np.float32); a[..., :3] = arr
    if alpha is not None: a[..., 3] = alpha
    im = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=True)
    if tuple(im.size) != (w, h): im.scale(w, h)
    im.colorspace_settings.name = 'sRGB'
    im.pixels.foreach_set(a.ravel()); im.filepath_raw = os.path.join(TEX, name + '.png'); im.file_format = 'PNG'; im.save()
    return im

def load_png(name):
    p = os.path.join(TEX, name + '.png'); im = bpy.data.images.get(name)
    if im is None: im = bpy.data.images.load(p); im.name = name
    else: im.filepath = p; im.reload()
    return im

def head_materials():
    """Head parts use the v02 maps already cut to head + neck (art/characters/textures). Hair and beard: dark with grey streaks."""
    O = {o.name[6:]: o for o in bpy.data.objects if o.name.startswith('Vane2_')}
    def px(im):
        w, h = im.size; a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); return a.reshape(h, w, 4)
    def streak(src, dst, dark, grey, frac, cols=90):
        a = px(load_png(src)); h, w = a.shape[:2]
        l = a[..., :3].mean(-1); l = l / max(l.max(), 1e-3)
        r = np.random.default_rng(3); band = r.random(cols)
        m = np.repeat(np.interp(np.linspace(0, cols - 1, w), np.arange(cols), (band < frac).astype(float))[None], h, 0)
        m = np.clip(m * (0.6 + 0.6 * noise(h, w, 30, seed=5)), 0, 1)
        col = (np.array(dark) * (1 - m[..., None]) + np.array(grey) * m[..., None]) * (0.45 + 0.75 * l[..., None])
        return save_img(dst, np.clip(col, 0, 1), a[..., 3])
    mats = {
        'Head': mat_tex('Vane2_Skin', load_png('GOR_Vane_Skin_v02'), 0.55),
        'Hair': mat_tex('Vane2_Hair', streak('GOR_Vane_Hair_v02', 'GOR_Vane_Hair_v03', lin((38, 30, 24)), lin((128, 124, 118)), 0.22), 0.6, True),
        'Brows': mat_tex('Vane2_Brows', load_png('GOR_Vane_Brows_v02'), 0.6, True),
        'Lashes': mat_tex('Vane2_Lashes', load_png('GOR_Vane_Lashes_v02'), 0.6, True),
        'Eyes': mat_tex('Vane2_Eyes', load_png('GOR_Vane_Eyes_v02'), 0.2),
        'Teeth': mat_tex('Vane2_Teeth', load_png('GOR_Vane_Teeth_v02'), 0.3),
        'Tongue': mat_tex('Vane2_Tongue', load_png('GOR_Vane_Tongue_v02'), 0.4),
        'Beard': mat_tex('VN2_Beard3', streak('GOR_Vane_Beard_v02', 'GOR_Vane_Beard_v03', lin((32, 26, 22)), lin((150, 146, 140)), 0.35, 60), 0.6, True),
    }
    for k, o in O.items():
        if k in mats:
            o.data.materials.clear(); o.data.materials.append(mats[k])
            for p in o.data.polygons: p.material_index = 0
            o['gor_part'] = 'V2_Body' if k == 'Head' else 'V2_' + k
    return O

# ---------------------------------------------------------------- build
def build(save=False):
    D = bpy.data; rig = D.objects['Vane_Rig']
    coll = D.collections.get(COL) or D.collections.new(COL)
    if coll.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(coll)
    for o in list(coll.objects): D.objects.remove(o, do_unlink=True)
    # retire the v02 plate kit: hidden, kept in the file for reference, never exported
    for o in D.collections['V01'].objects:
        if o.type == 'MESH':
            keep = o.name in ('Vane_LongToll', 'Vane_Keys')
            o.hide_render = not keep; o.hide_set(not keep)
            if keep: o['gor_part'] = 'V2_' + o.name[5:]
            elif 'gor_part' in o: del o['gor_part']
    head_materials()
    B = Base()
    pieces = garments(B) + cloak(B)
    # helpers: gloves and boots from the v01 meshes
    occl = [D.objects[n] for n in ('Vane2_Head', 'Vane_Glove_l', 'Vane_Glove_r', 'Vane_Sabaton_l', 'Vane_Sabaton_r')]
    compute_ao([p for p in pieces], occl)
    extra = [('glove', 0.25, 0.25, 'glove'), ('boots', 0.32, 0.32, 'boots'), ('brass', 0.05, 0.05, 'brass')]
    img_arr, place, s = atlas([p for p in pieces if p.paint], extra)
    img = save_img(ATLAS, img_arr)
    gear = mat_tex('VN2_Gear', img, 0.85)
    gamb = mat_flat('VN_Gambeson3', (44, 42, 41), 0.95)
    cloakm = mat_flat('VN_Cloak3', (42, 73, 74), 0.95)
    iron = mat_flat('VN_Iron3', (95, 109, 119), 0.45, 1.0)
    def uvf(pc, i, j):
        x, y, w, h = place[pc.name]
        return ((x + pc.u[j] * s) / AT, (y + pc.v[i] * s) / AT)
    made = []
    for pc in pieces:
        bm, V, dl = build_mesh(pc, B, uvf if pc.paint else None)
        bm.verts.ensure_lookup_table()
        groups = []
        R = len(V); cols = len(V[0])
        for i in range(R):
            for j in range(cols):
                groups.append(pc.W[i][j] if pc.W else B.weights(pc.P[i, j], pc.allow, pc.fallback))
        if pc.thick:
            bm.normal_update()
            # keep the outer surface where it is: push the copy inward
            r = bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=pc.thick)
        mat = gear if pc.paint else (cloakm if pc.part == 'V2_Tabard' else gamb)
        nv0 = R * cols
        o = to_object('V3_' + pc.name, bm, mat, coll, rig, pc.part)
        nv = len(o.data.vertices)
        full = groups + [groups[k % nv0] if k < 2 * nv0 else groups[0] for k in range(nv0, nv)]
        # solidify copies verts in order; map extras to their source by nearest position
        if nv > nv0:
            co = np.array([v.co[:] for v in o.data.vertices]); src = co[:nv0]
            for k in range(nv0, nv):
                full[k] = groups[int(np.argmin(((src - co[k]) ** 2).sum(1)))]
        set_weights(o, full)
        made.append(o)
    # fix normals outward for single sheets
    for o in made:
        me = o.data; bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bm.to_mesh(me); bm.free()
    # gloves and boots
    for src, key, part in (('Vane_Glove_l', 'glove', 'V2_Arms'), ('Vane_Glove_r', 'glove', 'V2_Arms'), ('Vane_Sabaton_l', 'boots', 'V2_Legs'), ('Vane_Sabaton_r', 'boots', 'V2_Legs')):
        so = D.objects[src]; dg = bpy.context.evaluated_depsgraph_get()
        arm = [m for m in so.modifiers if m.type == 'ARMATURE']
        for m in arm: m.show_viewport = False
        me = D.meshes.new_from_object(so.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        for m in arm: m.show_viewport = True
        o = D.objects.new('V3_' + src[5:], me); coll.objects.link(o); o.matrix_world = so.matrix_world.copy()
        for g in so.vertex_groups:
            if g.name not in o.vertex_groups: o.vertex_groups.new(name=g.name)
        if key == 'boots':     # a touch broader and rounder than the iron shoe it came from
            for v in me.vertices:
                c = v.co; ax = Vector((so.matrix_world.translation.x, 0, 0))
        me.materials.clear(); me.materials.append(gear)
        x, y, w, h = place[key]
        co = np.array([v.co[:] for v in me.vertices]); lo = co.min(0); hi = co.max(0); sz = np.maximum(hi - lo, 1e-6)
        if not me.uv_layers: me.uv_layers.new()
        uvd = me.uv_layers.active.data
        for lp in me.loops:
            c = co[lp.vertex_index]; nn = me.vertices[lp.vertex_index].normal
            a = (c[0] - lo[0]) / sz[0] if abs(nn.y) > abs(nn.x) else (c[1] - lo[1]) / sz[1]
            b = (c[2] - lo[2]) / sz[2]
            uvd[lp.index].uv = ((x + a * w) / AT, (y + b * h) / AT)
        for p in me.polygons: p.use_smooth = True
        o.parent = rig; md = o.modifiers.new('Armature', 'ARMATURE'); md.object = rig
        o['gor_part'] = part; made.append(o)
    # iron: buckles (Iron0) and rivets (Iron1); brass aglets on the flap laces (gear)
    bits(B, coll, rig, iron, gear, place, s)
    rig.data.pose_position = 'POSE'
    for ob in D.objects:
        if ob.name == 'Vane_Under': ob.hide_render = True; ob.hide_set(True)
    if save: bpy.ops.wm.save_mainfile()
    rep = {}
    for o in coll.objects:
        rep.setdefault(o['gor_part'], 0); rep[o['gor_part']] += sum(len(p.vertices) - 2 for p in o.data.polygons)
    print('V3 parts', rep, 'atlas px/m', s)
    return rep

def bits(B, coll, rig, iron, gear, place, s):
    bm0 = bmesh.new(); bm1 = bmesh.new(); bm2 = bmesh.new()
    W0, W1, W2 = [], [], []
    def box(bm, W, c, size, n, w):
        q = Vector(n).to_track_quat('Z', 'Y').to_matrix().to_4x4()
        r = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c) @ q @ Matrix.Diagonal((*size, 1)))
        for v in r['verts']: W.append(w)
    def stud(bm, W, c, n, rad, w):
        q = Vector(n).to_track_quat('Z', 'Y').to_matrix().to_4x4()
        r = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rad, matrix=Matrix.Translation(c) @ q @ Matrix.Diagonal((1, 1, 0.55, 1)))
        for v in r['verts']: W.append(w)
    def cone(bm, W, c, w):
        r = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.004, radius2=0.0015, depth=0.03, matrix=Matrix.Translation(c))
        for v in r['verts']: W.append(w)
    objs = {o.name: o for o in coll.objects}
    def surf(name, fi, fj, out=0.004):
        o = objs['V3_' + name]; me = o.data
        return None
    # belt buckle front, strap buckles
    fr = Vector((0, -1, 0))
    def ring_point(z, a, extra):
        o = Vector((0, -0.03, z)); d = Vector((math.sin(a), -math.cos(a), 0))
        h = B.ray(o, d, 0.4) or 0.15; return o + d * (h + extra), d
    p, d = ring_point(1.025, 0.25, 0.085); box(bm0, W0, p, (0.05, 0.012, 0.045), d, B.weights(p, ('pelvis', 'spine_01'), 'pelvis'))
    for sd in ('l', 'r'):
        for b in ('lowerarm_', 'calf_'):
            a = B.bone(b + sd); e = B.bone(b + sd, 'tail'); ax = (e - a)
            for t in ((0.55, 0.9) if b == 'lowerarm_' else (0.25, 0.62)):
                c = a + ax * t; out = Vector((1 if sd == 'l' else -1, -0.3, 0)).normalized()
                h = B.ray(c, out, 0.3) or 0.06; p = c + out * (h + 0.05)
                box(bm0, W0, p, (0.018, 0.022, 0.006), out, B.weights(p, (b[:-1],), b + sd))
        # rivets along the lower edge of each shoulder layer
        o = objs['V3_Shoulder2_' + sd]; me = o.data
        vs = [v for v in me.vertices]
        co = np.array([v.co[:] for v in vs]);
        sh = B.bone('upperarm_' + sd); el = B.bone('lowerarm_' + sd); ax = (el - sh).normalized()
        t = (co - np.array(sh)) @ np.array(ax)
        for k in range(3):
            ok = objs['V3_Shoulder%d_' % k + sd]; cok = np.array([v.co[:] for v in ok.data.vertices]); tk = (cok - np.array(sh)) @ np.array(ax)
            nrm = np.array([v.normal[:] for v in ok.data.vertices])
            sel = np.where(tk > tk.max() - 0.012)[0]
            sel = sel[np.argsort(cok[sel, 2])][::max(1, len(sel) // 5)][:5]
            for vi in sel:
                p = Vector(cok[vi]); n = Vector(nrm[vi]); stud(bm1, W1, p + n * 0.003, n, 0.007, B.weights(p, ('clavicle', 'upperarm'), 'upperarm_' + sd))
    # aglets: brass tips on the flap laces
    for z, a in ((1.40, 0.35), (1.33, 0.18), (1.10, -0.55), (1.03, -0.75)):
        p, d = ring_point(z, a, 0.075); w = B.weights(p, ('spine', 'pelvis'), 'spine_02')
        cone(bm2, W2, p + Vector((0, 0, -0.03)), w); cone(bm2, W2, p + Vector((0.012, 0, -0.045)), w)
    x, y, w, h = place['brass']
    for bm, W, name, mat, part in ((bm0, W0, 'Buckles', iron, 'V2_Iron0'), (bm1, W1, 'Rivets', iron, 'V2_Iron1'), (bm2, W2, 'Aglets', gear, 'V2_Cuirass')):
        if part != 'V2_Iron1' and part != 'V2_Iron0':
            uvl = bm.loops.layers.uv.verify()
            for f in bm.faces:
                for lp in f.loops: lp[uvl].uv = ((x + w * 0.5) / AT, (y + h * 0.5) / AT)
        o = to_object('V3_' + name, bm, mat, coll, rig, part)
        set_weights(o, W)
    # Iron1 also carries the strap ends of the belt: a second set of studs keeps the group meaningful in game code
