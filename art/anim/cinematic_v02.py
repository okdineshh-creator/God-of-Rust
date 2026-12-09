"""GOR opening cinematic v02, character animation (Verdant Reach, 15 s at 30 fps, hit on frame 339).
Same beats, places and timings as trailer/src/Anim.luau v01, so camera, FX, audio and narrator cues still line up.
World metres here = Roblox studs * 0.28343 with x flipped: blender (x, y) = (-X, Z) * K.

    A = bpy.app.driver_namespace['A']  (anim_rig.py + anim_moves.py already exec'd, A['c'] = Crone, A['v'] = Vane)
    exec(open('art/anim/cinematic_v02.py').read()); build(A)
Segments (a cut between them): Crone 0-101 walk, 102-287 arrive and ready, 288-450 run, block, driven down.
                               Vane 0-287 seated, looks up, rises; 288-450 advance, overhead blow, bears down.
"""
import math
from mathutils import Vector

K = 0.28343
HIT = 339
VANE_SEAT = (0.283, -4.053)
VANE_END = (0.170, -0.992)
CRONE_END = (0.595, 1.871)

def crone_path(z0):
    def f(s):
        Z = z0 - s / K; X = 5 * math.sin(Z / 38)
        return Vector((-X * K, Z * K, 0)), math.degrees(math.atan2(5 * math.cos(Z / 38) / 38, 1))
    return f

CARRY = dict(pos=(-0.30, -0.02, 0.90), dir=(0.12, -0.62, -0.75))

def crone_a(A, c):
    c.clear()
    A['gait'](c, 0, crone_path(62), 1.30, 7, step_frames=16, carry=CARRY)
    for f in (20, 70): c.key(f - 2, face=dict(blink=0)); c.key(f, face=dict(blink=1)); c.key(f + 3, face=dict(blink=0))
    c.key(0, face=dict(brow=-0.3, jaw=0))
    c.bake(0, 101, 'Crone_cinematic_v02')

def crone_b(A, c):
    c.clear()
    path = crone_path(25.8)
    fe, d, P = A['gait'](c, 102, path, 1.30, 4, step_frames=16, carry=CARRY, stop=True)       # last plant: left foot at fe = 166
    p, yaw = path(d); fw = A['fwd'](yaw); lf = A['left'](yaw)
    stop = p + fw * 0.15
    c.key(fe, 'LINEAR', root=p, yaw=yaw); c.key(fe + 22, 'OUT', root=stop, yaw=yaw)
    # rear (right) foot comes up and sets wide and turned out; hips sink into the stance, blade rises to guard
    rf = c.tr['foot_r_pos'][-1][1].copy()
    back = stop + fw * -0.40 + lf * -0.24 + Vector((0, 0, c.rh['foot_r'].z))
    c.key(fe + 4, 'LINEAR', foot_r=dict(w=rf, yaw=yaw - 7, pitch=20))
    c.key(fe + 11, 'INOUT', foot_r=dict(w=rf.lerp(back, 0.55) + Vector((0, 0, 0.07)), yaw=yaw - 25, pitch=14))
    c.key(fe + 18, 'OUT', foot_r=dict(w=back, yaw=yaw - 40, pitch=0))
    READY = dict(hips=(0, 0.05, -0.12), hips_rot=(3, -24, 0), spine=(7, -8, 0), head=(-3, 30, 0),
                 hand_r=dict(pos=(-0.27, -0.30, 1.12), dir=(0.22, -0.55, 0.80)), hand_l=dict(pos=(0.30, -0.24, 1.02), twist=-30), grip_l=0.45, grip_r=1)
    c.key(fe + 8, 'SOFT', hips=(0, 0.0, -0.05), hips_rot=(3, -8, 0), spine=(5, 4, 0), head=(-2, 6, 0), hand_r=dict(pos=(-0.30, -0.12, 0.98), dir=(0.15, -0.75, 0.1)))
    c.key(fe + 26, 'SOFT', **READY)
    f = fe + 26; i = 0
    while f < 287:                                   # held stance: breath and a slow weight shift, never frozen
        f += 34; i += 1; s = 1 if i % 2 else -1
        c.key(f, 'SOFT', hips=(0.008 * s, 0.05, -0.12 - 0.008 * (i % 2)), spine=(7 + 1.2 * s, -8 - s, 0), head=(-3, 30 + s, 0),
              hand_r=dict(pos=(-0.27, -0.30 + 0.01 * s, 1.12 + 0.012 * s), dir=(0.22, -0.55 + 0.02 * s, 0.80)))
    c.key(102, face=dict(brow=-0.4)); c.key(200, face=dict(brow=-0.75))
    for f in (150, 236): c.key(f - 2, face=dict(blink=0)); c.key(f, face=dict(blink=1)); c.key(f + 3, face=dict(blink=0))
    c.bake(102, 287, append=True)

def crone_c(A, c):
    c.clear()
    start = Vector((-0.085, 4.393, 0)); end = Vector((CRONE_END[0], CRONE_END[1], 0))
    yaw_run = math.degrees(math.atan2(end.x - start.x, -(end.y - start.y)))
    path = A['line_path'](start, yaw_run)
    RUNCARRY = dict(pos=(-0.34, 0.10, 1.02), dir=(0.15, 0.45, 0.88))
    fe, d, P = A['gait'](c, 288, path, 2.75, 3, step_frames=9, run=True, carry=RUNCARRY, stop=True, first='r')    # plants: r 288, l 297, r 306, l 315 (lead foot)
    p, yaw = path(d); fw = A['fwd'](yaw); lf = A['left'](yaw)
    yaw_f = -8.0
    brace = end
    c.key(fe, 'LINEAR', root=p, yaw=yaw); c.key(fe + 12, 'OUT', root=brace, yaw=yaw_f)
    # lead (left) foot skids a hand's width, right foot swings behind and digs in
    lfoot = c.tr['foot_l_pos'][-1][1].copy(); rfoot = c.tr['foot_r_pos'][-1][1].copy()
    lfin = c.world(fe + 12, (0.17, -0.42, c.rh['foot_l'].z)); rfin = c.world(fe + 12, (-0.20, 0.50, c.rh['foot_r'].z))
    c.key(fe + 3, 'LINEAR', foot_l=dict(w=lfoot, yaw=yaw, pitch=0))
    c.key(fe + 10, 'OUT', foot_l=dict(w=lfin, yaw=yaw_f + 12, pitch=0))
    c.key(fe + 2, 'LINEAR', foot_r=dict(w=rfoot + Vector((0, 0, 0.04)), yaw=yaw, pitch=40))
    c.key(fe + 7, 'INOUT', foot_r=dict(w=rfoot.lerp(rfin, 0.5) + Vector((0, 0, 0.10)), yaw=yaw_f - 20, pitch=30))
    c.key(fe + 13, 'OUT', foot_r=dict(w=rfin, yaw=yaw_f - 45, pitch=8))
    # the block: blade flat overhead, right hand on the grip, left palm under the flat near the tip
    def block(hz, lean, drop, tw=0):
        return dict(hips=(0, 0.02, drop), hips_rot=(lean * 0.3, tw, 0), spine=(lean * 0.7, tw * 0.5, 0), head=(-14 + lean * 0.3, 8, 0),
                    hand_r=dict(pos=(-0.34, -0.34, hz), dir=(1, 0.02, 0.07), roll=0), hand_l=dict(pos=(0.31, -0.36, hz + 0.045), twist=-80),
                    elbow_r=(-0.9, 0.3, -0.5), elbow_l=(0.9, 0.3, -0.5), grip_l=0.15, grip_r=1, shoulder_l=(14, 0), shoulder_r=(14, 0))
    c.key(fe + 6, 'SOFT', hips=(0, 0, -0.14), hips_rot=(10, 6, 0), spine=(10, 6, 0), head=(-10, 0, 0), hand_r=dict(pos=(-0.30, -0.25, 1.25), dir=(0.75, 0.1, 0.65)), hand_l=dict(pos=(0.22, -0.32, 1.25), twist=-60))
    c.key(HIT - 5, 'OUT', **block(1.96, 2, -0.12))
    c.key(HIT, 'LINEAR', **block(1.97, 2, -0.115))
    c.key(HIT + 3, 'OUT', **block(1.80, 9, -0.27))                         # the blow lands: everything compresses
    c.key(HIT + 9, 'SOFT', **block(1.86, 7, -0.22))                        # rebound
    c.key(HIT + 34, 'SOFT', **block(1.74, 11, -0.31))
    c.key(450, 'SOFT', **block(1.62, 14, -0.40, tw=-4))
    # rear foot skids back on the hit, the rear knee sinks toward the ground while he is pressed
    r2 = c.world(HIT + 3, (-0.21, 0.62, c.rh['foot_r'].z))
    c.key(HIT, 'LINEAR', foot_r=dict(w=rfin, yaw=yaw_f - 45, pitch=8)); c.key(HIT + 4, 'OUT', foot_r=dict(w=r2, yaw=yaw_f - 45, pitch=22))
    c.key(450, 'SOFT', foot_r=dict(w=r2 + Vector((0, 0, 0.05)), yaw=yaw_f - 45, pitch=48), knee_r=(-0.35, -0.5, -0.8))
    f = HIT + 12; i = 0
    while f < 448:                                                         # arms shake under the load
        i += 1; s = 1 if i % 2 else -1; u = (f - HIT) / 111.0; hz = 1.86 - 0.24 * u
        b = block(hz + 0.007 * s, 7 + 7 * u, -0.22 - 0.18 * u, tw=-4 * u); c.key(f, 'SOFT', hand_r=b['hand_r'], hand_l=b['hand_l']); f += 4
    c.key(288, face=dict(brow=-0.6, jaw=0.25)); c.key(HIT - 4, face=dict(brow=-1, jaw=0.1)); c.key(HIT + 3, 'SNAP', face=dict(brow=-1, jaw=0.55, blink=0.7))
    c.key(HIT + 14, face=dict(brow=-1, jaw=0.3, blink=0.25)); c.key(450, face=dict(brow=-1, jaw=0.45, blink=0.3))
    c.bake(288, 450, append=True)

def vane_a(A, v):
    v.clear()
    v.key(0, root=(VANE_SEAT[0], VANE_SEAT[1], 0), yaw=180)
    fl = (0.21, -0.50, v.rh['foot_l'].z, 8); fr = (-0.21, -0.46, v.rh['foot_r'].z, -10)
    v.key(0, foot_l=fl, foot_r=fr)
    REST_SW = dict(pos=(-0.40, -0.40, 0.98), dir=(0.03, -0.08, -1))                # sword stood on its point by his right knee
    SEAT = dict(hips=(0, 0, -0.355), hips_rot=(-6, 0, 0), spine=(22, 0, 0), head=(26, 0, 0), hand_r=REST_SW, hand_l=dict(pos=(0.24, -0.36, 0.66), twist=-50),
                grip_r=1, grip_l=0.3, shoulder_l=(-4, 6), shoulder_r=(2, 6))
    v.key(0, **SEAT)
    for i, f in enumerate(range(26, 141, 26)):                                     # slow breathing while he waits
        s = 1 if i % 2 == 0 else -1; v.key(f, 'SOFT', spine=(22 - 1.6 * s, 0, 0), hips=(0, 0, -0.355 + 0.004 * s), shoulder_l=(-4 + 1.5 * s, 6), shoulder_r=(2 + 1.5 * s, 6))
    v.key(141, 'SOFT', **SEAT)
    v.key(165, 'SOFT', spine=(15, 0, 0), head=(-2, 4, 0))                          # 5.5 s: the head comes up, he has heard him
    v.key(201, 'SOFT', spine=(14, 0, 0), head=(-4, 5, 0))
    v.key(219, 'SOFT', hips=(0, -0.10, -0.335), hips_rot=(14, 0, 0), spine=(34, 0, 0), head=(-18, 4, 0),             # 7.3 s: weight over the feet
          hand_r=dict(pos=(-0.38, -0.46, 1.02), dir=(0.03, -0.02, -1)), hand_l=dict(pos=(0.26, -0.40, 0.70), twist=-50))
    v.key(238, 'INOUT', hips=(0, -0.26, -0.17), hips_rot=(18, 0, 0), spine=(24, 0, 0), head=(-14, 3, 0),             # pushes up through the legs
          hand_r=dict(pos=(-0.38, -0.50, 1.10), dir=(0.04, -0.10, -1)), hand_l=dict(pos=(0.30, -0.38, 0.92), twist=-30))
    v.key(262, 'OUT', hips=(0, -0.36, -0.012), hips_rot=(2, 0, 0), spine=(3, 0, 0), head=(6, 2, 0),                  # 8.75 s: upright, blade drawn free
          hand_r=dict(pos=(-0.36, -0.42, 1.02), dir=(0.10, -0.55, -0.83)), hand_l=dict(pos=(0.32, -0.30, 0.92), twist=-10), shoulder_l=(0, 0), shoulder_r=(0, 0))
    v.key(288, 'SOFT', hips=(0, -0.36, -0.02), spine=(5, -6, 0), head=(9, 6, 0), hand_r=dict(pos=(-0.36, -0.36, 0.98), dir=(0.12, -0.75, -0.65)))
    v.key(238, foot_l=fl, foot_r=fr); v.key(250, 'INOUT', foot_r=(-0.22, -0.52, v.rh['foot_r'].z + 0.05, -12, 10)); v.key(260, 'OUT', foot_r=(-0.23, -0.62, v.rh['foot_r'].z, -14))
    v.key(0, face=dict(brow=-0.2, blink=0.85)); v.key(150, face=dict(brow=-0.2, blink=0.85)); v.key(162, 'OUT', face=dict(brow=-0.5, blink=0))
    for f in (224, 279): v.key(f - 2, face=dict(blink=0)); v.key(f, face=dict(blink=1)); v.key(f + 3, face=dict(blink=0))
    v.key(270, face=dict(brow=-0.9))
    v.bake(0, 287, 'Vane_cinematic_v02')

def vane_b(A, v, contact):
    """contact(frame) -> world point where the blades meet."""
    v.clear()
    start = Vector((VANE_END[0], -2.891, 0))
    path = A['line_path'](start, 180)
    fe, d, P = A['gait'](v, 288, path, 1.31, 2, step_frames=21, stop=True, arms=0, upper=False, first='r', lean=4)       # plants: r 288, l 309, r 330 (lead foot under the blow)
    v.key(fe, 'LINEAR', root=(VANE_END[0], VANE_END[1], 0), yaw=180)
    def two(pos, d, roll=0, lroll=180): return dict(hand_r=dict(pos=pos, dir=d, roll=roll), hand_l=dict(grip=True, roll=lroll, gap=0.13), grip_r=1, grip_l=1)
    v.key(288, **two((-0.30, -0.30, 1.00), (0.15, -0.70, -0.55)), spine=(6, -8, 0), head=(8, 6, 0))
    v.key(303, 'SOFT', **two((-0.26, -0.22, 1.35), (0.05, -0.25, 0.95)), spine=(2, -18, 0), head=(6, 14, 0), shoulder_r=(8, -6), shoulder_l=(6, 8))
    v.key(322, 'OUT', **two((-0.20, 0.02, 1.86), (0.10, 0.62, 0.78)), spine=(-14, -22, 0), head=(14, 16, 0), shoulder_r=(20, -8), shoulder_l=(18, 6),
          elbow_r=(-0.8, 0.4, 0.4), elbow_l=(0.8, 0.2, 0.3))                                   # top of the wind-up: hips still coming forward
    v.key(330, 'SOFT', **two((-0.16, 0.00, 1.92), (0.06, 0.70, 0.71)), spine=(-17, -16, 0), head=(16, 10, 0))
    hp = (-0.03, -0.55, 1.27)
    v.key(HIT, 'WHIP', **two(hp, v.aim(HIT, hp, contact(HIT))), spine=(24, 8, 0), head=(-6, -4, 0), shoulder_r=(4, 10), shoulder_l=(4, 10),
          elbow_r=(-0.7, 0.3, -0.6), elbow_l=(0.7, 0.3, -0.6))
    v.key(HIT, 'WHIP', hips=(0, 0, -0.10), hips_rot=(8, 6, 0))
    hp2 = (-0.03, -0.50, 1.31)
    v.key(HIT + 4, 'OUT', **two(hp2, v.aim(HIT + 4, hp2, contact(HIT + 4) + Vector((0, 0, 0.05)))), spine=(19, 6, 0))          # the blade jumps off the block
    for f in (HIT + 12, HIT + 34, HIT + 60, HIT + 86, 450):                                    # then he leans his weight down the sword
        u = (f - HIT) / 111.0; hpf = (-0.03, -0.56 - 0.05 * u, 1.25 - 0.13 * u)
        v.key(f, 'SOFT', **two(hpf, v.aim(f, hpf, contact(f))), spine=(24 + 10 * u, 8, 0), head=(-8 - 6 * u, -4, 0), hips=(0, -0.03 * u, -0.10 - 0.07 * u), hips_rot=(8 + 5 * u, 6, 0))
    v.key(288, face=dict(brow=-0.9, jaw=0.0)); v.key(322, face=dict(brow=-1, jaw=0.75)); v.key(HIT + 2, face=dict(brow=-1, jaw=0.9))
    v.key(HIT + 20, 'SOFT', face=dict(brow=-1, jaw=0.35)); v.key(400, face=dict(blink=0)); v.key(402, face=dict(blink=1)); v.key(405, face=dict(blink=0)); v.key(450, face=dict(brow=-1, jaw=0.5))
    v.bake(288, 450, append=True)

def build(A):
    c, v = A['c'], A['v']
    crone_a(A, c); crone_b(A, c); crone_c(A, c)
    # where Crone's blade is, 2/5 along from the grip, on every frame of the clash: Vane's blade is aimed through it
    def contact(f):
        S = c.pose_at(f); d = (S['hand_r_q'] @ c.blade['r']).normalized(); p = S['hand_r_pos'] + d * 0.36 + Vector((0, 0, 0.02))
        return c.world(f, p)
    vane_a(A, v); vane_b(A, v, contact)
    return contact

def preview_shots(A):
    """The five Director cameras (trailer/src/Anim.luau) in Blender coordinates, for the motion preview."""
    c = A['c']
    sm = lambda u: u * u * (3 - 2 * u)
    def s1(f):
        u = f / 102.0; cz = 62 - 4.6 * f / 30
        pos = Vector((-3.50, 24.37, 0.383)).lerp(Vector((-3.28, 22.53, 0.539)), u)
        return pos, Vector((-5 * math.sin(cz / 38) * 0.6 * K, (cz - 14) * K, 5.2 * K))
    def s2(f):
        u = (f - 102) / 90.0; r = c._bk[min(max(int(f), 102), 287)][0]
        return r + Vector((-0.567, 1.02, 1.686)).lerp(Vector((-0.453, 0.82, 1.63)), u), Vector((0.283, -3.826, 1.70))
    def s3(f):
        u = sm((f - 192) / 96.0); w = sm(min(1, max(0, (f - 207) / 60.0)))
        return Vector((-1.304, 1.474, 0.312)).lerp(Vector((-1.077, 1.134, 0.383)), u), Vector((0.283, -3.97 + 0.46 * u, 1.30 + 0.57 * w))
    def s4(f):
        u = (f - 288) / 90.0
        return Vector((5.243, 0.057 + 0.396 * u, 0.425)), Vector((0, 0.227, 1.417 + 0.17 * u))
    def s5(f):
        u = min(1, (f - 378) / 39.0)
        return Vector((-0.255, 2.948, 1.389)).lerp(Vector((-0.142, 2.778, 1.445)), u), Vector((0.425, 0, 1.956))
    return [(0, s1, 27.8), (102, s2, 37.8), (192, s3, 23.9), (288, s4, 25.0), (378, s5, 35.3)]

CLIPS = [('c', 'Cine_Crone_A', 0, 101), ('c', 'Cine_Crone_B', 102, 287), ('c', 'Cine_Crone_C', 288, 450),
         ('v', 'Cine_Vane_A', 0, 287), ('v', 'Cine_Vane_B', 288, 450)]

def export_all(A, repo):
    """Write the five clips to src/shared/AnimData (played by src/shared/AnimPlayer.luau and trailer/src/AnimV2.luau).
    Events: 'hit' on the impact frame, 'step_l' / 'step_r' on every footfall."""
    import os
    out = []
    for who, name, f0, f1 in CLIPS:
        ch = A[who]
        ev = ch.foot_events(f0, f1)
        if f0 <= HIT <= f1: ev.append((round((HIT - f0) / 30.0, 3), 'hit'))
        out.append((ch.export(os.path.join(repo, 'src', 'shared', 'AnimData', name + '.luau'), name, events=sorted(ev), f0=f0, f1=f1), sorted(ev)))
    return out
