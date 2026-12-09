"""GOR move library: generators that write pose keys with art/tools/anim_rig.py (walk, run) and shared stances.
exec(open('art/tools/anim_rig.py').read()); exec(open('art/tools/anim_moves.py').read())
"""
import math
from mathutils import Vector, Quaternion

def fwd(yaw): return Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), 0.0))
def left(yaw): return Vector((math.cos(math.radians(yaw)), math.sin(math.radians(yaw)), 0.0))

def line_path(p0, yaw):
    p0 = Vector((p0[0], p0[1], 0.0)); d = fwd(yaw)
    return lambda s: (p0 + d * s, yaw)

def gait(ch, f0, path, speed, steps, step_frames=16, fps=30, first='l', run=False, carry=None, start_d=0.0, arms=1.0, lean=None, stop=False, upper=True, lead=2):
    """Walk or run along path(distance) -> (position, yaw). speed m/s. Writes root, feet, hips, spine, head and arm keys.
    carry: sword-hand pose dict(pos, dir) kept (with a small swing) while moving. Returns (end frame, end distance)."""
    step_len = speed * step_frames / fps
    stance = 0.62 if run else 1.12            # share of a step the foot stays down
    k = ch.scale
    lift = (0.20 if run else 0.085) * k
    bob_lo, bob_hi = (-0.10, -0.03) if run else (-0.05, -0.012)
    lean = lean if lean is not None else (16 if run else 3)
    width = (0.07 if run else 0.09) * k
    reach = 0.55 if run else 0.5
    ankle = {'l': ch.rh['foot_l'].z * ch.scale, 'r': ch.rh['foot_r'].z * ch.scale}
    sides = [first, 'r' if first == 'l' else 'l']
    d_at = lambda f: start_d + speed * (f - f0) / fps
    fe = f0 + steps * step_frames
    # root: constant speed along the path
    f = f0
    while f <= fe + 0.01:
        p, yaw = path(d_at(f)); ch.key(f, 'LINEAR', root=(p.x, p.y, 0), yaw=yaw); f += step_frames / 2.0
    def plant(i):
        fc = f0 + i * step_frames; p, yaw = path(d_at(fc)); sd = sides[i % 2]; sg = 1 if sd == 'l' else -1
        return fc, p + fwd(yaw) * (step_len * reach) + left(yaw) * (sg * width) + Vector((0, 0, ankle[sd])), yaw, sd
    P = [plant(i) for i in range(-lead, steps + (1 if stop else 2))]
    for j, (fc, pos, yaw, sd) in enumerate(P):
        toe_out = 7 if sd == 'l' else -7
        ch.key(fc, 'INOUT', **{'foot_' + sd: dict(w=pos + Vector((0, 0, 0.015 * k)), yaw=yaw + toe_out, pitch=-14 if not run else -4)})
        ch.key(fc + (2 if run else 3), 'LINEAR', **{'foot_' + sd: dict(w=pos, yaw=yaw + toe_out, pitch=0)})
        fl = fc + stance * step_frames
        if stop and j >= len(P) - 2: continue                     # the last two plants stay down: the caller poses the stop
        ch.key(fl - 3, 'LINEAR', **{'foot_' + sd: dict(w=pos, yaw=yaw + toe_out, pitch=6)})
        ch.key(fl, 'LINEAR', **{'foot_' + sd: dict(w=pos + Vector((0, 0, 0.05 * k)), yaw=yaw + toe_out, pitch=32 if not run else 45)})
        if j + 2 < len(P):
            fn, pn, yn, _ = P[j + 2]; fm = fl + (fn - fl) * 0.5
            mid = pos.lerp(pn, 0.5 if not run else 0.42) + Vector((0, 0, lift))
            ch.key(fm, 'INOUT', **{'foot_' + sd: dict(w=mid, yaw=yn + toe_out, pitch=18 if not run else 55)})
    for i in range(0, steps + 1):
        fc = f0 + i * step_frames; sd = sides[i % 2]; sg = 1 if sd == 'l' else -1          # sd = the foot that has just landed in front
        tw = 6 if not run else 12
        ch.key(fc, 'SOFT', hips=(0, 0, bob_lo), hips_rot=(lean * 0.35, -sg * tw, 0))
        if i < steps or not stop: ch.key(fc + step_frames * 0.5, 'SOFT', hips=(sg * (0.022 if not run else 0.012), 0, bob_hi), hips_rot=(lean * 0.35, 0, -sg * 2.5))
        if upper:
            ch.key(fc, 'SOFT', spine=(lean * 0.65, sg * tw * 1.5, 0), head=(-lean * 0.5, -sg * tw * 0.3, 0), shoulder_l=(0, 0), shoulder_r=(0, 0))
            ch.key(fc + step_frames * 0.5, 'SOFT', spine=(lean * 0.65, 0, sg * 2.0), head=(-lean * 0.5, 0, 0))
        if not arms: continue
        # arms: the hand opposite the front foot is forward
        sw = (0.16 if not run else 0.26) * arms
        hz = 0.90 if not run else 1.02
        lpos = (0.27, sg * sw + 0.02, hz + (0.03 if sg > 0 else 0.0) + (0.10 if run and sg < 0 else 0))
        ch.key(fc, 'SOFT', hand_l=dict(pos=lpos, twist=-20), elbow_l=(0.5, 1, -0.3), grip_l=0.35)
        if carry:
            cp = Vector(carry['pos']) + Vector((0, -sg * sw * 0.35, 0.0)); ch.key(fc, 'SOFT', hand_r=dict(pos=cp, dir=carry['dir'], roll=carry.get('roll', 0)), grip_r=1.0)
        else:
            ch.key(fc, 'SOFT', hand_r=dict(pos=(-0.27, -sg * sw + 0.02, hz), twist=20), grip_r=0.35)
    return fe, d_at(fe), P
