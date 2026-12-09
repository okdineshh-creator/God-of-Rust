"""GOR animation system (Blender 5.x): sparse pose keys -> eased splines -> analytic IK -> dense FK action + game data.

The export skeleton (58 bones, shared by Crone, Vane and Grell) is never changed and gets no constraints.
A pose key describes the whole body with a few controls; bake() solves every frame and writes a normal Blender
action (one key per frame on the real bones), so the result also exports as a plain FBX animation.

Character space = armature space: +x is the character's LEFT, -y is FORWARD, +z is up, metres.

    exec(open('art/tools/anim_rig.py').read())
    c = Char('Crone_Rig', sword='GOR_Crone_Sword')
    c.key(0,  root=(0, 1.2, 0), yaw=0, hips=(0, 0, -0.06), spine=(8, -15, 0),
              hand_r=dict(pos=(-0.25, -0.35, 1.25), dir=(0.2, -0.4, 1), roll=0), hand_l=dict(pos=(0.3, -0.2, 1.0)),
              foot_l=(0.18, -0.25, 0.11, 10), foot_r=(-0.2, 0.25, 0.1, -35), grip_r=1)
    c.key(8,  ease='SNAP', hand_r=dict(pos=(0.2, -0.9, 1.1), dir=(0.3, -1, -0.1)))     # arrives fast: a strike
    c.bake(0, 40, 'crone_light_1')

Pose parts (all optional, a missing part repeats the previous key):
    root=(x, y[, z]) yaw=deg          where the character stands in the scene and where it faces (0 = toward -y)
    hips=(left, back, up) offset, hips_rot=(pitch, yaw, roll) deg       pitch: lean forward, yaw: turn left, roll: tilt left
    spine=(pitch, yaw, roll), head=(pitch, yaw, roll), shoulder_l/r=(raise, forward) deg
    hand_r / hand_l = dict(pos=(x, y, z), dir=blade direction, roll=deg)   sword hand, absolute orientation
                    = dict(pos=..., twist=deg)                             free hand, follows the forearm
                    = dict(grip=True, roll=deg)                            second hand on the hilt of the other hand's sword
    elbow_l/r, knee_l/r = direction the joint points (defaults: elbows back and down, knees along the foot)
    foot_l / foot_r = (x, y, z[, yaw, pitch])   ankle position, yaw = toes out to the left +, pitch = toes down +
    grip_l / grip_r = 0..1 finger curl, face=dict(jaw=0..1, brow=-1..1, blink=0..1)
Easing names describe how the motion ARRIVES at the key: INOUT, SOFT, LINEAR, IN, SNAP, WHIP, OUT, SETTLE, HOLD.
"""
import bpy, math, base64, struct, os, json
from mathutils import Vector, Matrix, Quaternion

SPINE = (('spine_01', 0.25), ('spine_02', 0.35), ('spine_03', 0.40))
NECK = (('neck_01', 0.4), ('head', 0.6))
FINGERS = ('index', 'middle', 'ring', 'pinky')
LAG = {'spine': 0.6, 'head': 1.6, 'shoulder_l': 0.4, 'shoulder_r': 0.4}      # frames of drag behind the hips (overlap)

def ease(name, u):
    u = min(1.0, max(0.0, u))
    if name == 'LINEAR': return u
    if name == 'HOLD': return 0.0 if u < 1.0 else 1.0
    if name == 'SOFT': return u * u * u * (u * (u * 6 - 15) + 10)
    if name == 'IN': return u * u
    if name == 'SNAP': return u * u * u
    if name == 'WHIP': return u ** 4
    if name == 'OUT': return 1 - (1 - u) ** 2
    if name == 'SETTLE':
        c1 = 1.70158; c3 = c1 + 1
        return 1 + c3 * (u - 1) ** 3 + c1 * (u - 1) ** 2
    return u * u * (3 - 2 * u)      # INOUT

def _q(pitch, yaw, roll):
    return (Quaternion((0, 0, 1), math.radians(yaw)) @ Quaternion((1, 0, 0), math.radians(pitch)) @ Quaternion((0, 1, 0), math.radians(roll)))

def _frame(d, bend):
    y = Vector(d).normalized(); z = Vector(bend) - y * y.dot(bend)
    if z.length < 1e-6: z = y.orthogonal()
    z.normalize(); x = y.cross(z)
    return Matrix((x, y, z)).transposed()

def _v(x, n=3):
    x = tuple(x) + (0.0,) * n
    return Vector(x[:n])

class Char:
    def __init__(self, rig, sword=None):
        self.rig = bpy.data.objects[rig] if isinstance(rig, str) else rig
        self.name = self.rig.name.replace('_Rig', '')
        B = self.rig.data.bones; self.B = B
        self.order = [b.name for b in B]                                    # parents come first
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in B}
        self.rh = {b.name: b.head_local.copy() for b in B}                  # rest head, armature space
        self.rq = {b.name: b.matrix_local.to_quaternion() for b in B}       # rest orientation
        self.rt = {b.name: b.tail_local.copy() for b in B}
        self.tr = {}
        self.scale = self.rig.scale.x          # a bigger character (Vane 1.556) keeps armature metres; world = root + Rz(yaw) * p * scale
        self.blade = {}
        if sword: self._sword(bpy.data.objects[sword] if isinstance(sword, str) else sword)
        self.curl_axis = {}
        for s in ('l', 'r'):
            h = self.rh['hand_' + s]
            n = (self.rh['index_01_' + s] - h).cross(self.rh['pinky_01_' + s] - h).normalized()
            for fn in FINGERS + ('thumb',):
                for i in (1, 2, 3):
                    b = '%s_0%d_%s' % (fn, i, s)
                    self.curl_axis[b] = (self.rt[b] - self.rh[b]).normalized().cross(n).normalized() * (1 if s == 'l' else -1)
        self.limb = {}
        for key, (up, low, end, hint) in {'hand_l': ('upperarm_l', 'lowerarm_l', 'hand_l', (0.35, 1, -0.6)), 'hand_r': ('upperarm_r', 'lowerarm_r', 'hand_r', (-0.35, 1, -0.6)),
                                         'foot_l': ('thigh_l', 'calf_l', 'foot_l', (0, -1, 0)), 'foot_r': ('thigh_r', 'calf_r', 'foot_r', (0, -1, 0))}.items():
            a, b, c = self.rh[up], self.rh[low], self.rh[end]
            self.limb[key] = dict(up=up, low=low, end=end, l1=(b - a).length, l2=(c - b).length, hint=Vector(hint),
                                  f_up=_frame(b - a, hint).inverted(), f_low=_frame(c - b, hint).inverted())

    def _sword(self, sw):
        import numpy as np
        inv = self.rig.matrix_world.inverted() @ sw.matrix_world
        co = np.array([(inv @ v.co)[:] for v in sw.data.vertices]); c = co.mean(0)
        ax = Vector(np.linalg.svd(co - c, full_matrices=False)[2][0])
        hand = self.rh['hand_r']; t = (co - np.array(hand)) @ np.array(ax)
        if abs(t.min()) > abs(t.max()): ax = -ax
        ax.normalize(); self.blade['r'] = ax; self.blade['l'] = Vector((-ax.x, ax.y, ax.z)); self.blade_len = float(abs(t).max())

    # ---------- keys: every channel has its own key list, so body, feet and hands can be keyed on different frames ----------
    def clear(self):
        self.tr = {}

    def _defaults(self):
        d = {'root': Vector((0, 0, 0)), 'yaw': 0.0, 'hips': Vector((0, 0, 0)), 'hips_rot': Vector((0, 0, 0)), 'spine': Vector((0, 0, 0)), 'head': Vector((0, 0, 0)),
             'jaw': 0.0, 'brow': 0.0, 'blink': 0.0}
        for sd in ('l', 'r'):
            d['shoulder_' + sd] = Vector((0, 0, 0)); d['grip_' + sd] = 0.0; d['toe_' + sd] = 0.0
            d['foot_%s_pos' % sd] = self.rh['foot_' + sd].copy(); d['foot_%s_rot' % sd] = Vector((0, 0, 0))
            d['knee_' + sd] = Vector((0, 0, 0)); d['elbow_' + sd] = self.limb['hand_' + sd]['hint'].normalized()
            d['hand_%s_pos' % sd] = self.rh['hand_' + sd].copy(); d['hand_%s_q' % sd] = Quaternion(); d['hand_%s_rel' % sd] = 1.0; d['hand_%s_twist' % sd] = 0.0
        return d

    def _put(self, ch, frame, val, ease):
        K = self.tr.setdefault(ch, [])
        K[:] = [k for k in K if abs(k[0] - frame) > 1e-6]
        K.append((float(frame), val, ease)); K.sort(key=lambda k: k[0])

    def _to_world(self, frame, p, root=None, yaw=None):
        root = root if root is not None else self._chan('root', frame); yaw = yaw if yaw is not None else self._chan('yaw', frame)
        return root + Quaternion((0, 0, 1), math.radians(yaw)) @ (Vector(p) * self.scale)

    def key(self, frame, ease='INOUT', **s):
        """Keys only the parts named. Order inside one call: root and yaw first, then everything else."""
        if not hasattr(self, 'tr'): self.tr = {}
        put = lambda ch, v: self._put(ch, frame, v, ease)
        if 'root' in s: put('root', _v(s['root']))
        if 'yaw' in s: put('yaw', float(s['yaw']))
        for ch in ('hips', 'hips_rot', 'spine', 'head', 'shoulder_l', 'shoulder_r'):
            if ch in s: put(ch, _v(s[ch]))
        for ch in ('grip_l', 'grip_r', 'toe_l', 'toe_r'):
            if ch in s: put(ch, float(s[ch]))
        for sd in ('l', 'r'):
            f = s.get('foot_' + sd)
            if f is not None:                                   # stored in WORLD space so a planted foot stays planted while the root moves
                yaw = self._chan('yaw', frame)
                if isinstance(f, dict): pos = _v(f['w']); fy = f.get('yaw', 0.0); pitch = f.get('pitch', 0.0)
                else: pos = self._to_world(frame, f[:3]); fy = (f[3] if len(f) > 3 else 0.0) + yaw; pitch = f[4] if len(f) > 4 else 0.0
                put('foot_%s_pos' % sd, pos); put('foot_%s_rot' % sd, Vector((fy, pitch, 0)))
            if 'knee_' + sd in s: put('knee_' + sd, _v(s['knee_' + sd]).normalized())
            if 'elbow_' + sd in s: put('elbow_' + sd, _v(s['elbow_' + sd]).normalized())
        hr = {}
        for sd in ('r', 'l'):
            h = s.get('hand_' + sd); k = 'hand_' + sd
            if h is None: continue
            if h.get('grip'):
                o = 'l' if sd == 'r' else 'r'
                if o in hr: pos, d = hr[o]
                else: pos = self._chan('hand_%s_pos' % o, frame); d = (self._chan('hand_%s_q' % o, frame) @ self.blade[o]).normalized()
                put(k + '_pos', pos - d * h.get('gap', 0.11)); put(k + '_q', Quaternion(d, math.radians(h.get('roll', 0))) @ self.blade[sd].rotation_difference(d)); put(k + '_rel', 0.0)
            elif 'dir' in h:
                d = _v(h['dir']).normalized(); pos = _v(h['pos'])
                put(k + '_pos', pos); put(k + '_q', Quaternion(d, math.radians(h.get('roll', 0))) @ self.blade[sd].rotation_difference(d)); put(k + '_rel', 0.0)
                hr[sd] = (pos, d)
            else:
                put(k + '_pos', _v(h['pos'])); put(k + '_rel', 1.0); put(k + '_twist', float(h.get('twist', 0.0)))
        fc = s.get('face')
        if fc:
            for ch in ('jaw', 'brow', 'blink'):
                if ch in fc: put(ch, float(fc[ch]))

    def local(self, frame, world_point):
        """World point -> character space at that frame (for sword contact points)."""
        root = self._chan('root', frame); yaw = self._chan('yaw', frame)
        return (Quaternion((0, 0, 1), math.radians(-yaw)) @ (Vector(world_point) - root)) / self.scale

    def aim(self, frame, hand_pos, world_point):
        """Blade direction (character space) so the blade passes through a world point."""
        return (self.local(frame, world_point) - Vector(hand_pos)).normalized()

    def world(self, frame, p):
        return self._to_world(frame, p)

    # ---------- interpolation ----------
    def _chan(self, ch, f):
        K = getattr(self, 'tr', {}).get(ch)
        if not K:
            if not hasattr(self, '_def'): self._def = self._defaults()
            if ch.startswith('foot_') and ch.endswith('_pos'): return self._to_world(f, self._def[ch])
            if ch.startswith('foot_') and ch.endswith('_rot'): return Vector((self._chan('yaw', f), 0, 0))
            return self._def[ch]
        if f <= K[0][0]: return K[0][1]
        if f >= K[-1][0]: return K[-1][1]
        i = 0
        while K[i + 1][0] < f: i += 1
        f0, p1, _ = K[i]; f1, p2, e1 = K[i + 1]
        u = ease(e1, (f - f0) / (f1 - f0))
        if isinstance(p1, Quaternion):
            return p1.slerp(p2 if p1.dot(p2) >= 0 else -p2, u)
        if isinstance(p1, float): return p1 + (p2 - p1) * u
        if e1 in ('LINEAR', 'HOLD', 'SETTLE') or ch in ('hips_rot', 'spine', 'head', 'shoulder_l', 'shoulder_r') or ch.endswith('_rot'): return p1 + (p2 - p1) * u
        p0 = K[i - 1][1] if i > 0 else p1; p3 = K[i + 2][1] if i + 2 < len(K) else p2
        still = lambda a, b: (a - b).length < 1e-5
        m1 = Vector((0, 0, 0)) if still(p1, p0) or still(p2, p1) else (p2 - p0) * 0.5
        m2 = Vector((0, 0, 0)) if still(p3, p2) or still(p2, p1) else (p3 - p1) * 0.5
        u2 = u * u; u3 = u2 * u
        return p1 * (2 * u3 - 3 * u2 + 1) + m1 * ((u3 - 2 * u2 + u) * 0.6) + p2 * (-2 * u3 + 3 * u2) + m2 * ((u3 - u2) * 0.6)

    CHANNELS = ('root', 'yaw', 'hips', 'hips_rot', 'spine', 'head', 'jaw', 'brow', 'blink', 'shoulder_l', 'shoulder_r', 'grip_l', 'grip_r', 'toe_l', 'toe_r',
                'foot_l_pos', 'foot_l_rot', 'foot_r_pos', 'foot_r_rot', 'knee_l', 'knee_r', 'elbow_l', 'elbow_r',
                'hand_l_pos', 'hand_l_q', 'hand_l_rel', 'hand_l_twist', 'hand_r_pos', 'hand_r_q', 'hand_r_rel', 'hand_r_twist')

    def pose_at(self, f):
        S = {ch: self._chan(ch, f - LAG.get(ch, 0.0)) for ch in self.CHANNELS}
        inv = Quaternion((0, 0, 1), math.radians(-S['yaw']))
        for sd in ('l', 'r'):                                   # feet: world -> character space with this frame's root
            S['foot_%s_pos' % sd] = (inv @ (S['foot_%s_pos' % sd] - S['root'])) / self.scale
            fr = S['foot_%s_rot' % sd]; S['foot_%s_rot' % sd] = Vector((fr[0] - S['yaw'], fr[1], 0))
            if S['knee_' + sd].length < 1e-6:
                y = math.radians(S['foot_%s_rot' % sd][0]); S['knee_' + sd] = Vector((math.sin(y), -math.cos(y), 0.0))
        return S

    # ---------- solve one frame: per-bone rotation delta D (armature space) and head position H ----------
    def solve(self, S):
        D = {}; H = {}; rh = self.rh
        D['Root'] = Quaternion(); H['Root'] = rh['Root'].copy()
        D['pelvis'] = _q(*S['hips_rot']); H['pelvis'] = rh['pelvis'] + S['hips']
        def child(b, q=None):
            p = self.parent[b]; D[b] = D[p] @ q if q is not None else D[p].copy()
            H[b] = H[p] + D[p] @ (rh[b] - rh[p])
        sp = S['spine']
        for n, w in SPINE: child(n, _q(sp[0] * w, sp[1] * w, sp[2] * w))
        hd = S['head']
        for n, w in NECK: child(n, _q(hd[0] * w, hd[1] * w, hd[2] * w))
        for s, sg in (('l', 1), ('r', -1)):
            sh = S['shoulder_' + s]
            child('clavicle_' + s, Quaternion((0, 1, 0), math.radians(-sh[0] * sg)) @ Quaternion((0, 0, 1), math.radians(-sh[1] * sg)))
        for key in ('hand_l', 'hand_r', 'foot_l', 'foot_r'):
            L = self.limb[key]; s = key[-1]; up, low, end = L['up'], L['low'], L['end']
            p = self.parent[up]; a = H[p] + D[p] @ (rh[up] - rh[p]); H[up] = a
            c = S[key + '_pos'].copy(); l1, l2 = L['l1'], L['l2']
            v = c - a; d = v.length; dmax = (l1 + l2) * 0.999; dmin = abs(l1 - l2) + 1e-3
            if d > dmax: v = v * (dmax / d); d = dmax; c = a + v
            if d < dmin: v = (v.normalized() if d > 1e-6 else Vector((0, 0, -1))) * dmin; d = dmin; c = a + v
            dirv = v / d
            hint = S[('elbow_' if 'hand' in key else 'knee_') + s]
            if 'hand' in key: hint = D['spine_03'] @ hint                     # elbows keep their place relative to the chest
            perp = hint - dirv * dirv.dot(hint)
            if perp.length < 1e-4: perp = dirv.orthogonal()
            perp.normalize()
            ca = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d); ca = max(-1.0, min(1.0, ca)); sa = math.sqrt(1 - ca * ca)
            b = a + dirv * (l1 * ca) + perp * (l1 * sa)
            D[up] = (_frame(b - a, perp) @ L['f_up']).to_quaternion(); H[low] = b
            D[low] = (_frame(c - b, perp) @ L['f_low']).to_quaternion(); H[end] = c
            if 'hand' in key:
                rel = D[low] @ Quaternion((c - b).normalized(), math.radians(S[key + '_twist']))
                D[end] = S[key + '_q'].slerp(rel, S[key + '_rel']) if S[key + '_rel'] < 1 else rel
                if S[key + '_rel'] <= 0: D[end] = S[key + '_q'].copy()
                g = S['grip_' + s]
                for fn in FINGERS:
                    for i in (1, 2, 3): bn = '%s_0%d_%s' % (fn, i, s); child(bn, Quaternion(self.curl_axis[bn], math.radians(80 * g * (0.75 if i == 1 else 1.0))))
                for i in (1, 2, 3): bn = 'thumb_0%d_%s' % (i, s); child(bn, Quaternion(self.curl_axis[bn], math.radians(28 * g)))
            else:
                fr = S[key + '_rot']
                D[end] = Quaternion((0, 0, 1), math.radians(fr[0])) @ Quaternion((1, 0, 0), math.radians(fr[1]))
                child('ball_' + s, Quaternion((1, 0, 0), math.radians(S['toe_' + s])))
        L = {}                                                              # extra local translations (armature space, relative to the rigid place)
        if 'jaw' in rh:
            child('jaw', Quaternion((1, 0, 0), math.radians(18 * S['jaw'])))
            for s, sx in (('l', 1), ('r', -1)):
                child('brow_' + s); child('lid_' + s, Quaternion((1, 0, 0), math.radians(28 * S['blink'])))
                off = D['head'] @ Vector((-sx * 0.003 * max(0.0, -S['brow']), 0, 0.006 * S['brow'])); H['brow_' + s] += off; L['brow_' + s] = off
        for b in self.order:
            if b not in D: child(b)
        L['pelvis'] = S['hips'].copy()
        return D, H, L

    # ---------- bake to a dense Blender action ----------
    def bake(self, f0, f1, name=None, append=False):
        """Solve frames f0..f1 from the current keys. append=True adds to what is already baked (next shot after a cut)."""
        rig = self.rig
        rig.rotation_mode = 'XYZ'
        for pb in rig.pose.bones: pb.rotation_mode = 'QUATERNION'
        if not append or not hasattr(self, '_acc'): self._acc = {}; self._bk = {}
        acc = self._acc; prevq = {}
        for f in range(int(f0), int(f1) + 1):
            S = self.pose_at(f); D, H, L = self.solve(S)
            self._bk[f] = (S['root'].copy(), S['yaw'], {b: D[b].copy() for b in self.order}, {k: v.copy() for k, v in L.items()})
            acc.setdefault(('', 'location'), {})[f] = tuple(S['root']); acc.setdefault(('', 'rotation_euler'), {})[f] = (0.0, 0.0, math.radians(S['yaw']))
            for b in self.order:
                p = self.parent[b]
                if p is None: continue
                q = self.rq[b].inverted() @ (D[p].inverted() @ D[b]) @ self.rq[b]
                if b in prevq and prevq[b].dot(q) < 0: q = -q
                prevq[b] = q
                acc.setdefault((b, 'rotation_quaternion'), {})[f] = tuple(q)
                if b in L: acc.setdefault((b, 'location'), {})[f] = tuple(self.rq[b].inverted() @ (D[p].inverted() @ L[b]))
        self.frames = sorted(self._bk)
        nm = name or getattr(self, '_act', None) or (self.name + '_anim'); self._act = nm
        act = bpy.data.actions.get(nm)
        if act: bpy.data.actions.remove(act)
        act = bpy.data.actions.new(nm)
        rig.animation_data_create(); rig.animation_data.action = act
        for (b, path), vals in acc.items():
            dp = path if b == '' else 'pose.bones["%s"].%s' % (b, path)
            fr = sorted(vals)
            for i in range(len(vals[fr[0]])):
                fc = act.fcurve_ensure_for_datablock(rig, dp, index=i)
                fc.keyframe_points.add(len(fr))
                flat = []
                for f in fr: flat += [f, vals[f][i]]
                fc.keyframe_points.foreach_set('co', flat)
                for k in fc.keyframe_points: k.interpolation = 'LINEAR'
                fc.update()
        return act

    # ---------- game data ----------
    def export(self, path, name, fps=30, events=None, loop=False, f0=None, f1=None, origin=None, in_place=False, speed=None):
        """Luau clip module for src/shared/AnimData, played by src/shared/AnimPlayer.luau.
        rot: per frame, per bone, the bone's rotation RELATIVE TO ITS PARENT'S MOTION, as a quaternion in character axes
             (int16 x, y, z, w). Roblox axes: (x, y, z)rbx = (-x, z, y)blender. Runtime: Bone.Transform = R^-1 * q * R, R = rest rotation in root space.
        pos: extra translation for posBones (pelvis, brows), metres, same axes and same parent-relative frame.
        root: where the model stands, per frame: x, y, z (world metres, Roblox axes, relative to `origin`) and yaw (radians about +Y).
        fixed: bones that hold one constant rotation for the whole clip (finger curl).
        in_place=True zeroes the root track (locomotion loops and combat moves: the game moves the character).
        speed: for locomotion loops, the ground speed the feet were animated for, in world metres per second (0 = not a locomotion clip)."""
        fr = [f for f in self.frames if (f0 is None or f >= f0) and (f1 is None or f <= f1)]
        B = [self._bk[f] for f in fr]; n = len(B)
        def local(b, D): return D[self.parent[b]].inverted() @ D[b]
        anim = []; fixed = {}
        for b in self.order:
            if self.parent[b] is None: continue
            l0 = local(b, B[0][2]); mx = max(l0.rotation_difference(local(b, x[2])).angle for x in B)
            if mx > 0.0015: anim.append(b)
            elif l0.angle > 0.0015: fixed[b] = l0
        rot = bytearray()
        for x in B:
            for b in anim:
                q = local(b, x[2])
                if q.w < 0: q = -q
                for c in (-q.x, q.z, q.y, q.w): rot += struct.pack('<h', int(round(max(-1, min(1, c)) * 32767)))
        posb = [b for b in ('pelvis', 'brow_l', 'brow_r') if any(x[3].get(b, Vector()).length > 1e-5 for x in B)]
        pos = bytearray()
        for x in B:
            for b in posb:
                v = x[2][self.parent[b]].inverted() @ x[3].get(b, Vector()); pos += struct.pack('<fff', -v.x, v.z, v.y)
        root = bytearray(); o = Vector(origin) if origin is not None else Vector((0, 0, 0))
        for x in B:
            r = x[0] - o
            if in_place: root += struct.pack('<ffff', 0.0, 0.0, 0.0, 0.0)       # gameplay clip: the game moves the character, the clip only poses it
            else: root += struct.pack('<ffff', -r.x, r.z, r.y, math.radians(x[1]))
        def lua_list(xs): return '{' + ', '.join('"%s"' % s for s in xs) + '}'
        out = ['-- Generated by art/tools/anim_rig.py (source keys: art/anim). Do not edit by hand.', 'return {',
               '\tname = "%s", fps = %d, frames = %d, loop = %s, scale = %.6f, speed = %.4f,' % (name, fps, n, 'true' if loop else 'false', self.scale, speed or 0.0),
               '\tbones = %s,' % lua_list(anim),
               '\trot = "%s",' % base64.b64encode(bytes(rot)).decode(),
               '\tposBones = %s,' % lua_list(posb),
               '\tpos = "%s",' % base64.b64encode(bytes(pos)).decode(),
               '\troot = "%s",' % base64.b64encode(bytes(root)).decode(),
               '\tfixed = {']
        for b, q in fixed.items():
            if q.w < 0: q = -q
            out.append('\t\t%s = {%.5f, %.5f, %.5f, %.5f},' % (b, -q.x, q.z, q.y, q.w))
        out.append('\t},'); out.append('\tevents = {')
        for t, ev in (events or []): out.append('\t\t{%.3f, "%s"},' % (t, ev))
        out += ['\t},', '}', '']
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, 'w').write('\n'.join(out))
        return dict(name=name, frames=n, bones=len(anim), fixed=len(fixed), chars=sum(len(l) + 1 for l in out))

    def foot_events(self, f0, f1, fps=30):
        """Footfalls in the baked action between f0 and f1: [(seconds from f0, 'step_l' | 'step_r')].
        A foot is in the air once its ankle is 3.5 cm (character scale) above rest height and lands when it is back within 2 cm."""
        sc = bpy.context.scene; cur = sc.frame_current; out = []
        s = self.rig.scale.z; rest = {sd: self.rig.data.bones['foot_' + sd].head_local.z * s for sd in 'lr'}
        air = {'l': False, 'r': False}
        for f in range(int(f0), int(f1) + 1):
            sc.frame_set(f)
            for sd in 'lr':
                z = (self.rig.matrix_world @ self.rig.pose.bones['foot_' + sd].head).z - rest[sd]
                if z > 0.035 * s: air[sd] = True
                elif air[sd] and z < 0.02 * s: air[sd] = False; out.append((round((f - f0) / fps, 3), 'step_' + sd))
        sc.frame_set(cur)
        return sorted(out)
