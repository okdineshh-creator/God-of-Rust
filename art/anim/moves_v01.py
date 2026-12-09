"""GOR gameplay moves v01: in-place combat and locomotion clips for Crone and Vane (30 fps).

Names match the hooks the combat code fires (src/shared/AnimHooks.luau): Crone_<Move>, Vane_Atk_<Id>, Vane_<State>.
Timings follow src/shared/Config.luau and src/shared/EnemyAttacks.luau: the 'hit' event of every attack sits on the
frame the game resolves the blow (player Windup, boss Windup), so sound, sparks and damage land on the blade.

    exec(open(REPO + '/art/anim/session.py').read())      # tools in bpy.app.driver_namespace['A']
    M = A['M'] = {}; exec(open(REPO + '/art/anim/moves_v01.py').read(), M)
    M['build'](A)                      # bakes every move into the actions Crone_moves_v01 / Vane_moves_v01
    M['export_all'](A, A['REPO'])      # writes src/shared/AnimData/<name>.luau
    M['sheet'](A, P, '/tmp/crone.jpg', 'c')   # contact sheet for review (P = driver_namespace['P'])

Every move lives on its own stretch of the timeline (REG lists them). Crone stands at the origin, Vane 30 m in front
of him out of shot, both facing -y. Loops repeat their first frame as their last.
"""
import math
from mathutils import Vector

FPS = 30
REG = []
VANE_AT = Vector((0.0, -30.0, 0.0))
EL_R, EL_L = (-0.35, 1, -0.6), (0.35, 1, -0.6)        # default elbow hints (back and down)

def _reg(who, name, f0, f1, loop=False, events=(), speed=None, show=None):
    REG.append(dict(who=who, name=name, f0=f0, f1=f1, loop=loop, events=sorted(events or []), speed=speed, show=show))

# ------------------------------------------------------------------------------------------------ Crone
def c_feet(c):
    az = c.rh['foot_l'].z
    return dict(foot_l=(0.09, -0.20, az, 3), foot_r=(-0.24, 0.40, az, -40))

C_READY = dict(hips=(0, 0.05, -0.12), hips_rot=(3, -24, 0), spine=(7, -8, 0), head=(-3, 30, 0), shoulder_l=(0, 0), shoulder_r=(0, 0),
               hand_r=dict(pos=(-0.27, -0.30, 1.12), dir=(0.22, -0.55, 0.80)), hand_l=dict(pos=(0.30, -0.24, 1.02), twist=-30),
               grip_l=0.45, grip_r=1, elbow_r=EL_R, elbow_l=EL_L)

def c_ready(c, f, ease='SOFT', feet=True, face=True):
    c.key(f, ease, root=(0, 0, 0), yaw=0, **C_READY)
    if feet: c.key(f, ease, **c_feet(c))
    if face: c.key(f, ease, face=dict(jaw=0, brow=-0.5, blink=0))

def _start(c, f0):
    c.clear(); c_ready(c, f0)

def _done(c, who, name, f0, f1, **kw):
    c.bake(f0, f1, append=True); _reg(who, name, f0, f1, **kw)

def crone_idle(c, f0):
    """Guard stance, breathing: 68-frame loop."""
    _start(c, f0)
    c.key(f0 + 34, 'SOFT', hips=(0.008, 0.05, -0.128), spine=(8.2, -9, 0), head=(-3, 31, 0),
          hand_r=dict(pos=(-0.27, -0.29, 1.132), dir=(0.22, -0.53, 0.80)), hand_l=dict(pos=(0.30, -0.24, 1.03), twist=-30))
    c.key(f0 + 40, face=dict(blink=0)); c.key(f0 + 42, face=dict(blink=1)); c.key(f0 + 45, face=dict(blink=0))
    c_ready(c, f0 + 68, face=False)
    _done(c, 'c', 'Crone_Idle', f0, f0 + 68, loop=True)

def crone_run(c, f0, A):
    """Run with the sword carried low: one 16-frame cycle cut from the middle of a longer run, exported in place."""
    c.clear()
    speed = 3.9; sf = 8
    carry = dict(pos=(-0.34, 0.10, 1.02), dir=(0.15, 0.45, 0.88))
    A['gait'](c, f0, A['line_path'](Vector((0, 0, 0)), 0), speed, 10, step_frames=sf, run=True, carry=carry)
    c.key(f0, face=dict(jaw=0.15, brow=-0.6, blink=0))
    c.bake(f0, f0 + 10 * sf, append=True)
    a = f0 + 4 * sf
    ev = [(0.0, 'step_l'), (sf / FPS, 'step_r')]
    _reg('c', 'Crone_Run', a, a + 2 * sf, loop=True, speed=speed, events=None, show=[a, a + 2, a + 4, a + 6, a + 8, a + 12])
    REG[-1]['auto_steps'] = True

def crone_light1(c, f0):
    """Diagonal cut, high right to low left. Blade crosses the target on frame 4 (Windup 0.13 s)."""
    _start(c, f0)
    c.key(f0 + 2, 'OUT', hips=(0, 0.06, -0.12), hips_rot=(3, -32, 0), spine=(3, -24, 0), head=(-3, 44, 0), shoulder_r=(10, -8),
          hand_r=dict(pos=(-0.42, -0.04, 1.50), dir=(-0.25, 0.40, 0.88)), hand_l=dict(pos=(0.28, -0.32, 1.08), twist=-30), elbow_r=(-0.9, 0.5, -0.2))
    c.key(f0 + 4, 'LINEAR', hips=(0, -0.02, -0.15), hips_rot=(5, -10, 0), spine=(10, 4, 0), head=(-5, 8, 0), shoulder_r=(4, 12),
          hand_r=dict(pos=(-0.10, -0.56, 1.24), dir=(0.38, -0.92, 0.06)), hand_l=dict(pos=(0.34, -0.10, 1.02), twist=-10), elbow_r=EL_R)
    c.key(f0 + 6, 'OUT', hips=(0.02, -0.04, -0.17), hips_rot=(6, 8, 0), spine=(14, 26, 0), head=(-5, -14, 0), shoulder_r=(0, 16),
          hand_r=dict(pos=(0.28, -0.40, 0.92), dir=(0.85, -0.32, -0.42)), hand_l=dict(pos=(0.38, 0.02, 1.00), twist=0))
    c.key(f0 + 12, 'SOFT', hips=(0.02, -0.03, -0.16), spine=(12, 22, 0), hand_r=dict(pos=(0.25, -0.36, 0.95), dir=(0.8, -0.38, -0.36)))
    c.key(f0 + 3, face=dict(jaw=0.5, brow=-1)); c.key(f0 + 12, face=dict(jaw=0.2, brow=-0.8))
    c_ready(c, f0 + 24)
    _done(c, 'c', 'Crone_Light1', f0, f0 + 24, events=[(4 / FPS, 'hit'), (2 / FPS, 'swing')], show=[f0, f0 + 2, f0 + 4, f0 + 6, f0 + 12, f0 + 24])

def crone_light2(c, f0):
    """Backhand cut, left to right, rising. Blade crosses the target on frame 4."""
    _start(c, f0)
    c.key(f0 + 2, 'OUT', hips=(0.02, 0.02, -0.14), hips_rot=(4, -2, 0), spine=(8, 28, 0), head=(-3, -18, 0), shoulder_r=(4, 16),
          hand_r=dict(pos=(0.26, -0.30, 1.10), dir=(0.80, 0.20, 0.55)), hand_l=dict(pos=(0.36, 0.0, 1.0), twist=0))
    c.key(f0 + 4, 'LINEAR', hips=(0, -0.02, -0.15), hips_rot=(4, -14, 0), spine=(9, -2, 0), head=(-4, 16, 0), shoulder_r=(4, 8),
          hand_r=dict(pos=(-0.12, -0.56, 1.22), dir=(-0.30, -0.95, 0.10)), hand_l=dict(pos=(0.32, -0.16, 1.04), twist=-20))
    c.key(f0 + 6, 'OUT', hips=(-0.02, 0.0, -0.13), hips_rot=(3, -30, 0), spine=(5, -30, 0), head=(-3, 46, 0), shoulder_r=(8, -10),
          hand_r=dict(pos=(-0.52, -0.26, 1.34), dir=(-0.88, -0.22, 0.42)), hand_l=dict(pos=(0.26, -0.30, 1.06), twist=-30), elbow_r=(-0.6, 0.8, -0.3))
    c.key(f0 + 12, 'SOFT', spine=(5, -26, 0), hand_r=dict(pos=(-0.50, -0.24, 1.30), dir=(-0.84, -0.24, 0.48)))
    c.key(f0 + 3, face=dict(jaw=0.5, brow=-1)); c.key(f0 + 12, face=dict(jaw=0.2, brow=-0.8))
    c_ready(c, f0 + 24)
    _done(c, 'c', 'Crone_Light2', f0, f0 + 24, events=[(4 / FPS, 'hit'), (2 / FPS, 'swing')], show=[f0, f0 + 2, f0 + 4, f0 + 6, f0 + 12, f0 + 24])

def crone_light3(c, f0):
    """Lunging thrust that ends the chain. Point arrives on frame 5-6 (Windup 0.18 s)."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 3, 'OUT', hips=(0, 0.11, -0.17), hips_rot=(3, -36, 0), spine=(4, -30, 0), head=(-3, 58, 0), shoulder_r=(2, -14),
          hand_r=dict(pos=(-0.36, 0.0, 1.22), dir=(0.14, -0.99, 0.02)), hand_l=dict(pos=(0.20, -0.44, 1.18), twist=-50), elbow_r=(-0.5, 1, -0.2))
    c.key(f0 + 6, 'SNAP', hips=(0, -0.20, -0.22), hips_rot=(9, -4, 0), spine=(16, 14, 0), head=(-12, -8, 0), shoulder_r=(4, 18),
          hand_r=dict(pos=(-0.13, -0.72, 1.27), dir=(0.10, -0.99, 0.04)), hand_l=dict(pos=(0.36, 0.06, 1.04), twist=10), elbow_r=EL_R)
    c.key(f0 + 10, 'OUT', hips=(0, -0.18, -0.21), spine=(15, 12, 0), hand_r=dict(pos=(-0.13, -0.69, 1.26), dir=(0.10, -0.99, 0.03)))
    c.key(f0 + 17, 'SOFT', hips=(0, -0.04, -0.15), hips_rot=(5, -16, 0), spine=(9, -2, 0), head=(-5, 18, 0), shoulder_r=(0, 0),
          hand_r=dict(pos=(-0.25, -0.38, 1.14), dir=(0.2, -0.8, 0.5)), hand_l=dict(pos=(0.32, -0.16, 1.02), twist=-20))
    # lead foot steps into the lunge and comes back
    c.key(f0 + 2, 'LINEAR', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 4, 'INOUT', foot_l=(0.10, -0.36, az + 0.06, 3, -10)); c.key(f0 + 6, 'OUT', foot_l=(0.10, -0.52, az, 3))
    c.key(f0 + 13, 'LINEAR', foot_l=(0.10, -0.52, az, 3)); c.key(f0 + 16, 'INOUT', foot_l=(0.10, -0.36, az + 0.05, 3, 8)); c.key(f0 + 19, 'OUT', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 5, face=dict(jaw=0.7, brow=-1)); c.key(f0 + 16, face=dict(jaw=0.2, brow=-0.8))
    c_ready(c, f0 + 28, feet=False)
    _done(c, 'c', 'Crone_Light3', f0, f0 + 28, events=[(5.5 / FPS, 'hit'), (3 / FPS, 'swing'), (6 / FPS, 'step_l')], show=[f0, f0 + 3, f0 + 5, f0 + 6, f0 + 10, f0 + 17])

def _two(pos, d, roll=0, gap=0.11):
    return dict(hand_r=dict(pos=pos, dir=d, roll=roll), hand_l=dict(grip=True, roll=180, gap=gap), grip_r=1, grip_l=1)

def crone_heavy(c, f0):
    """Two-handed overhead chop. Lands on frame 14 (Windup 0.45 s), whole move 0.95 s then recover."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 5, 'SOFT', **_two((-0.20, -0.24, 1.30), (0.0, -0.30, 0.95)), hips=(0, 0.06, -0.10), hips_rot=(2, -18, 0), spine=(3, -12, 0), head=(-2, 26, 0))
    c.key(f0 + 11, 'OUT', **_two((-0.12, 0.08, 1.86), (0.05, 0.74, 0.67)), hips=(0, 0.08, -0.05), hips_rot=(-2, -18, 0), spine=(-12, -10, 0), head=(9, 26, 0),
          shoulder_r=(18, -6), shoulder_l=(16, 6), elbow_r=(-0.8, 0.3, 0.4), elbow_l=(0.8, 0.2, 0.3))
    c.key(f0 + 14, 'WHIP', **_two((-0.04, -0.52, 0.98), (0.05, -0.90, -0.42)), hips=(0, -0.12, -0.25), hips_rot=(10, -6, 0), spine=(26, 6, 0), head=(-12, 4, 0),
          shoulder_r=(2, 12), shoulder_l=(2, 12), elbow_r=(-0.7, 0.3, -0.6), elbow_l=(0.7, 0.3, -0.6))
    c.key(f0 + 17, 'OUT', **_two((-0.04, -0.50, 1.03), (0.05, -0.92, -0.35)), spine=(23, 5, 0), hips=(0, -0.11, -0.235))
    c.key(f0 + 28, 'SOFT', **_two((-0.10, -0.42, 1.03), (0.10, -0.86, -0.20)), hips=(0, -0.06, -0.19), hips_rot=(7, -10, 0), spine=(16, 0, 0), head=(-8, 12, 0))
    c.key(f0 + 8, 'LINEAR', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 11, 'INOUT', foot_l=(0.09, -0.30, az + 0.07, 3, -8)); c.key(f0 + 14, 'IN', foot_l=(0.09, -0.42, az, 3))
    c.key(f0 + 29, 'LINEAR', foot_l=(0.09, -0.42, az, 3)); c.key(f0 + 33, 'INOUT', foot_l=(0.09, -0.31, az + 0.05, 3, 8)); c.key(f0 + 37, 'OUT', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 9, face=dict(jaw=0.3, brow=-1)); c.key(f0 + 13, face=dict(jaw=0.9, brow=-1)); c.key(f0 + 28, face=dict(jaw=0.3, brow=-0.8))
    c_ready(c, f0 + 42, feet=False)
    _done(c, 'c', 'Crone_Heavy', f0, f0 + 42, events=[(14 / FPS, 'hit'), (11.5 / FPS, 'swing'), (14 / FPS, 'step_l')], show=[f0, f0 + 5, f0 + 11, f0 + 13, f0 + 14, f0 + 28])

C_GUARD = dict(hips=(0, 0.05, -0.17), hips_rot=(4, -22, 0), spine=(9, -8, 0), head=(-7, 30, 0), shoulder_r=(6, 6), shoulder_l=(8, 6),
               hand_r=dict(pos=(-0.25, -0.38, 1.30), dir=(0.80, -0.08, 0.59)), hand_l=dict(pos=(0.20, -0.40, 1.47), twist=-75), grip_l=0.15, grip_r=1,
               elbow_r=(-0.9, 0.4, -0.5), elbow_l=(0.9, 0.4, -0.5))

def crone_guard(c, f0):
    """Held block: blade across the body, left palm behind the flat. First 6 frames raise it, then a 40-frame loop."""
    _start(c, f0)
    c.key(f0 + 6, 'OUT', **C_GUARD)
    c.key(f0 + 26, 'SOFT', hips=(0, 0.05, -0.178), spine=(10, -8, 0), hand_r=dict(pos=(-0.25, -0.38, 1.31), dir=(0.80, -0.08, 0.59)), hand_l=dict(pos=(0.20, -0.40, 1.48), twist=-75))
    c.key(f0 + 46, 'SOFT', **C_GUARD)
    c.key(f0 + 6, face=dict(brow=-0.8))
    c.bake(f0, f0 + 46, append=True)
    _reg('c', 'Crone_Guard', f0 + 6, f0 + 46, loop=True, show=[f0 + 6])
    _reg('c', 'Crone_GuardUp', f0, f0 + 6, show=[])

def crone_deflect(c, f0):
    """Perfect deflect: the blade snaps up and out to meet the blow on frame 2, then settles."""
    _start(c, f0)
    c.key(f0, 'SOFT', **C_GUARD)
    c.key(f0 + 2, 'SNAP', hips=(0, 0.0, -0.13), hips_rot=(4, -12, 0), spine=(4, -18, 0), head=(-4, 28, 0), shoulder_r=(14, 10),
          hand_r=dict(pos=(-0.30, -0.50, 1.52), dir=(0.86, -0.22, 0.46)), hand_l=dict(pos=(0.24, -0.50, 1.66), twist=-75))
    c.key(f0 + 5, 'OUT', hips=(0, 0.07, -0.16), spine=(7, -12, 0), hand_r=dict(pos=(-0.27, -0.40, 1.43), dir=(0.82, -0.14, 0.55)), hand_l=dict(pos=(0.21, -0.41, 1.58), twist=-75))
    c.key(f0 + 2, face=dict(jaw=0.4, brow=-1))
    c.key(f0 + 14, 'SOFT', **C_GUARD); c.key(f0 + 14, face=dict(jaw=0.1, brow=-0.8))
    _done(c, 'c', 'Crone_Deflect', f0, f0 + 14, events=[(2 / FPS, 'deflect')], show=[f0, f0 + 2, f0 + 5])

def crone_dodge(c, f0):
    """Dash: drops low and drives off the rear leg for the 0.2 s the game moves him, then rises into the stance."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 3, 'OUT', hips=(0, -0.04, -0.36), hips_rot=(16, -20, 0), spine=(24, -6, 0), head=(-22, 26, 0),
          hand_r=dict(pos=(-0.36, -0.06, 0.82), dir=(0.15, 0.55, 0.82)), hand_l=dict(pos=(0.34, -0.30, 0.86), twist=-20))
    c.key(f0 + 7, 'LINEAR', hips=(0, -0.02, -0.33), hips_rot=(14, -22, 0), spine=(21, -7, 0), head=(-19, 28, 0))
    c.key(f0 + 3, 'OUT', foot_r=(-0.22, 0.52, az + 0.03, -30, 30)); c.key(f0 + 7, 'LINEAR', foot_r=(-0.22, 0.50, az + 0.02, -30, 24))
    c.key(f0 + 11, 'OUT', foot_r=(-0.24, 0.40, az, -40))
    c_ready(c, f0 + 16, feet=False)
    _done(c, 'c', 'Crone_Dodge', f0, f0 + 16, events=[(0.0, 'dash'), (11 / FPS, 'step_r')], show=[f0, f0 + 3, f0 + 7, f0 + 16])

def crone_stagger(c, f0):
    """Hit reaction (HitStun 0.35 s): the blow rocks him back onto the rear foot."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 2, 'OUT', hips=(0.02, 0.12, -0.09), hips_rot=(-6, -12, 0), spine=(-14, 14, 0), head=(14, 8, 0), shoulder_l=(10, -10), shoulder_r=(8, -10),
          hand_r=dict(pos=(-0.46, -0.06, 1.04), dir=(-0.2, -0.45, 0.87)), hand_l=dict(pos=(0.42, -0.02, 1.10), twist=0))
    c.key(f0 + 5, 'SOFT', hips=(0.02, 0.15, -0.14), spine=(-6, 10, 0), head=(-10, 14, 0))
    c.key(f0 + 2, 'LINEAR', foot_r=(-0.24, 0.40, az, -40)); c.key(f0 + 4, 'INOUT', foot_r=(-0.25, 0.48, az + 0.03, -40, 10)); c.key(f0 + 6, 'OUT', foot_r=(-0.26, 0.56, az, -42))
    c.key(f0 + 11, 'SOFT', hips=(0.01, 0.12, -0.16), hips_rot=(4, -20, 0), spine=(10, -4, 0), head=(-6, 26, 0),
          hand_r=dict(pos=(-0.32, -0.22, 1.06), dir=(0.1, -0.6, 0.79)), hand_l=dict(pos=(0.32, -0.20, 1.0), twist=-20))
    c.key(f0 + 12, 'LINEAR', foot_r=(-0.26, 0.56, az, -42)); c.key(f0 + 15, 'INOUT', foot_r=(-0.25, 0.48, az + 0.03, -40, 10)); c.key(f0 + 18, 'OUT', foot_r=(-0.24, 0.40, az, -40))
    c.key(f0 + 1, 'SNAP', face=dict(jaw=0.6, brow=-1, blink=1)); c.key(f0 + 8, face=dict(jaw=0.3, brow=-1, blink=0))
    c_ready(c, f0 + 20, feet=False)
    _done(c, 'c', 'Crone_Stagger', f0, f0 + 20, events=[(6 / FPS, 'step_r')], show=[f0, f0 + 2, f0 + 5, f0 + 11])

def crone_guardbreak(c, f0):
    """Guard broken (1.0 s): arms knocked wide, he folds and has to fight his way back up."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0, 'SOFT', **C_GUARD)
    c.key(f0 + 3, 'OUT', hips=(0, 0.14, -0.10), hips_rot=(-8, -10, 0), spine=(-18, 8, 0), head=(16, 6, 0), shoulder_r=(14, -14), shoulder_l=(14, -14),
          hand_r=dict(pos=(-0.56, 0.04, 1.38), dir=(-0.5, 0.3, 0.81)), hand_l=dict(pos=(0.52, -0.04, 1.30), twist=10), grip_l=0.2, elbow_r=EL_R, elbow_l=EL_L)
    c.key(f0 + 11, 'SOFT', hips=(0, 0.20, -0.30), hips_rot=(10, -8, 0), spine=(22, 2, 0), head=(20, 8, 0), shoulder_r=(0, 8), shoulder_l=(0, 8),
          hand_r=dict(pos=(-0.30, -0.22, 0.78), dir=(0.3, -0.55, -0.78)), hand_l=dict(pos=(0.28, -0.26, 0.62), twist=-30))
    c.key(f0 + 22, 'SOFT', hips=(0, 0.19, -0.27), spine=(19, 2, 0), head=(12, 12, 0), hand_r=dict(pos=(-0.30, -0.23, 0.81), dir=(0.3, -0.57, -0.76)))
    c.key(f0 + 3, 'LINEAR', foot_l=(0.09, -0.20, az, 3)); c.key(f0 + 6, 'INOUT', foot_l=(0.10, -0.10, az + 0.04, 6, 6)); c.key(f0 + 9, 'OUT', foot_l=(0.11, 0.0, az, 8))
    c.key(f0 + 24, 'LINEAR', foot_l=(0.11, 0.0, az, 8)); c.key(f0 + 28, 'INOUT', foot_l=(0.10, -0.10, az + 0.04, 6, -6)); c.key(f0 + 32, 'OUT', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 2, 'SNAP', face=dict(jaw=0.7, brow=-1, blink=1)); c.key(f0 + 11, face=dict(jaw=0.5, brow=-1, blink=0.4)); c.key(f0 + 30, face=dict(jaw=0.2, brow=-0.9, blink=0))
    c_ready(c, f0 + 36, feet=False)
    _done(c, 'c', 'Crone_GuardBreak', f0, f0 + 36, events=[(9 / FPS, 'step_l')], show=[f0, f0 + 3, f0 + 11, f0 + 22, f0 + 36])

def crone_heal(c, f0):
    """Drinks from the flask at his belt (HealTime 0.9 s): sword lowered, head back."""
    _start(c, f0)
    low = dict(pos=(-0.34, -0.12, 0.88), dir=(0.15, -0.72, -0.68))
    c.key(f0 + 5, 'SOFT', hips=(0, 0.04, -0.07), hips_rot=(2, -14, 0), spine=(4, -4, 0), head=(4, 14, 0), hand_r=low, hand_l=dict(pos=(0.22, -0.10, 0.98), twist=-10), grip_l=0.9)
    c.key(f0 + 12, 'OUT', spine=(-4, 0, 0), head=(-20, 4, 0), shoulder_l=(10, 10), hand_l=dict(pos=(0.07, -0.19, 1.60), twist=-95), elbow_l=(0.9, -0.2, -0.4))
    c.key(f0 + 21, 'SOFT', spine=(-6, 0, 0), head=(-26, 4, 0), hand_l=dict(pos=(0.07, -0.18, 1.63), twist=-110))
    c.key(f0 + 27, 'SOFT', spine=(2, -4, 0), head=(0, 14, 0), shoulder_l=(0, 0), hand_l=dict(pos=(0.24, -0.12, 1.0), twist=-20), elbow_l=EL_L, hand_r=low)
    c.key(f0 + 10, face=dict(jaw=0.5, brow=0.2, blink=0.8)); c.key(f0 + 22, face=dict(jaw=0.5, brow=0.2, blink=0.8)); c.key(f0 + 27, face=dict(jaw=0, brow=-0.5, blink=0))
    c_ready(c, f0 + 34)
    _done(c, 'c', 'Crone_Heal', f0, f0 + 34, events=[(12 / FPS, 'drink')], show=[f0 + 5, f0 + 12, f0 + 21, f0 + 27])

def crone_crit(c, f0):
    """Critical strike on a broken enemy (1.1 s): steps in and drives the point down two-handed on frame 13."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 8, 'SOFT', **_two((-0.10, -0.16, 1.78), (0.0, -0.32, -0.95)), hips=(0, -0.06, -0.06), hips_rot=(0, -12, 0), spine=(-8, -6, 0), head=(14, 16, 0),
          shoulder_r=(16, 0), shoulder_l=(16, 0), elbow_r=(-0.9, 0.2, 0.3), elbow_l=(0.9, 0.2, 0.3))
    c.key(f0 + 13, 'WHIP', **_two((-0.05, -0.48, 1.12), (0.0, -0.24, -0.97)), hips=(0, -0.22, -0.27), hips_rot=(10, -6, 0), spine=(26, 0, 0), head=(4, 6, 0),
          shoulder_r=(0, 10), shoulder_l=(0, 10), elbow_r=(-0.8, 0.5, -0.3), elbow_l=(0.8, 0.5, -0.3))
    c.key(f0 + 16, 'OUT', **_two((-0.05, -0.48, 1.08), (0.0, -0.22, -0.975)), hips=(0, -0.22, -0.29), spine=(28, 0, 0))
    c.key(f0 + 24, 'SOFT', **_two((-0.07, -0.47, 1.10), (0.06, -0.26, -0.96)), spine=(27, 3, 0))
    c.key(f0 + 30, 'OUT', **_two((-0.14, -0.34, 1.36), (0.08, -0.45, -0.89)), hips=(0, -0.10, -0.16), hips_rot=(4, -12, 0), spine=(10, -4, 0), head=(-2, 18, 0))
    c.key(f0 + 3, 'LINEAR', foot_l=(0.09, -0.20, az, 3)); c.key(f0 + 6, 'INOUT', foot_l=(0.09, -0.34, az + 0.07, 3, -8)); c.key(f0 + 9, 'OUT', foot_l=(0.09, -0.50, az, 3))
    c.key(f0 + 30, 'LINEAR', foot_l=(0.09, -0.50, az, 3)); c.key(f0 + 34, 'INOUT', foot_l=(0.09, -0.34, az + 0.05, 3, 8)); c.key(f0 + 38, 'OUT', foot_l=(0.09, -0.20, az, 3))
    c.key(f0 + 8, face=dict(jaw=0.2, brow=-1)); c.key(f0 + 13, 'SNAP', face=dict(jaw=1.0, brow=-1)); c.key(f0 + 30, face=dict(jaw=0.3, brow=-0.8))
    c_ready(c, f0 + 42, feet=False)
    _done(c, 'c', 'Crone_Crit', f0, f0 + 42, events=[(13 / FPS, 'hit'), (9 / FPS, 'step_l'), (11 / FPS, 'swing')], show=[f0, f0 + 8, f0 + 12, f0 + 13, f0 + 24, f0 + 30])

def crone_death(c, f0):
    """Death: the legs go, he drops to his knees and hangs on the sword, then folds over it. Holds the last frame."""
    _start(c, f0); az = c.rh['foot_l'].z
    c.key(f0 + 5, 'OUT', hips=(0.02, 0.12, -0.10), hips_rot=(-6, -14, 0), spine=(-12, 10, 0), head=(14, 10, 0), hand_r=dict(pos=(-0.42, -0.10, 1.0), dir=(0.0, -0.4, 0.6)),
          hand_l=dict(pos=(0.40, -0.04, 1.05), twist=0), grip_l=0.2)
    c.key(f0 + 20, 'IN', hips=(0, 0.02, -0.50), hips_rot=(8, -10, 0), spine=(14, 0, 0), head=(18, 6, 0),
          hand_r=dict(pos=(-0.26, -0.34, 0.78), dir=(0.04, -0.16, -0.99)), hand_l=dict(pos=(0.30, -0.10, 0.52), twist=-10))
    c.key(f0 + 27, 'OUT', hips=(0, -0.06, -0.585), hips_rot=(6, -6, 0), spine=(18, 0, 0), head=(26, 4, 0),
          hand_r=dict(pos=(-0.24, -0.38, 0.74), dir=(0.04, -0.10, -0.995)), hand_l=dict(pos=(0.30, -0.16, 0.36), twist=-10))
    c.key(f0 + 46, 'SOFT', hips=(0, -0.07, -0.59), spine=(22, 0, 0), head=(30, 2, 0))
    c.key(f0 + 64, 'IN', hips=(0.05, -0.12, -0.64), hips_rot=(24, -4, 8), spine=(44, 0, 8), head=(34, 0, 0),
          hand_r=dict(pos=(-0.20, -0.46, 0.60), dir=(0.10, -0.05, -0.99)), hand_l=dict(pos=(0.32, -0.34, 0.16), twist=-10))
    c.key(f0 + 74, 'SOFT', hips=(0.05, -0.12, -0.65), spine=(46, 0, 9), head=(36, 0, 0))
    # feet roll onto the toes as the knees come down
    c.key(f0 + 12, 'LINEAR', **c_feet(c))
    c.key(f0 + 26, 'OUT', foot_l=(0.12, 0.16, az + 0.05, 4, 62), knee_l=(0.12, -0.75, -0.65), foot_r=(-0.24, 0.52, az + 0.05, -24, 66), knee_r=(-0.25, -0.70, -0.66))
    c.key(f0 + 2, 'SNAP', face=dict(jaw=0.7, brow=-1, blink=1)); c.key(f0 + 20, face=dict(jaw=0.5, brow=0.3, blink=0.3)); c.key(f0 + 64, face=dict(jaw=0.35, brow=0.4, blink=1))
    _done(c, 'c', 'Crone_Death', f0, f0 + 74, events=[(26 / FPS, 'knees'), (66 / FPS, 'fall')], show=[f0, f0 + 5, f0 + 20, f0 + 27, f0 + 46, f0 + 74])

CRONE_MOVES = [('idle', crone_idle), ('run', None), ('light1', crone_light1), ('light2', crone_light2), ('light3', crone_light3), ('heavy', crone_heavy),
               ('guard', crone_guard), ('deflect', crone_deflect), ('dodge', crone_dodge), ('stagger', crone_stagger), ('guardbreak', crone_guardbreak),
               ('heal', crone_heal), ('crit', crone_crit), ('death', crone_death)]

def build_crone(A):
    c = A['c']; c._acc = {}; c._bk = {}; c._act = 'Crone_moves_v01'
    REG[:] = [r for r in REG if r['who'] != 'c']
    f0 = 1000
    for name, fn in CRONE_MOVES:
        if name == 'run': crone_run(c, f0, A)
        else: fn(c, f0)
        f0 += 120
    return [(r['name'], r['f0'], r['f1']) for r in REG if r['who'] == 'c']

# ------------------------------------------------------------------------------------------------ Vane
def v_feet(v):
    az = v.rh['foot_l'].z
    return dict(foot_r=(-0.20, -0.20, az, -8), foot_l=(0.21, 0.22, az, 26))

V_GUARD = ((-0.30, -0.30, 1.00), (0.15, -0.70, -0.55))          # low guard: point forward and down, both hands on the Long Toll
def v_two(pos, d, roll=0): return dict(hand_r=dict(pos=pos, dir=d, roll=roll), hand_l=dict(grip=True, roll=180, gap=0.13), grip_r=1, grip_l=1)
V_READY = dict(hips=(0, 0.0, -0.07), hips_rot=(3, -10, 0), spine=(6, -6, 0), head=(6, 14, 0), shoulder_l=(0, 0), shoulder_r=(0, 0), elbow_r=EL_R, elbow_l=EL_L, **v_two(*V_GUARD))

def v_ready(v, f, ease='SOFT', feet=True, face=True):
    v.key(f, ease, root=VANE_AT, yaw=0, **V_READY)
    if feet: v.key(f, ease, **v_feet(v))
    if face: v.key(f, ease, face=dict(jaw=0, brow=-0.8, blink=0))

def _vstart(v, f0):
    v.clear(); v_ready(v, f0)

V_TOP = dict(spine=(-14, -22, 0), head=(14, 16, 0), shoulder_r=(20, -8), shoulder_l=(18, 6), elbow_r=(-0.8, 0.4, 0.4), elbow_l=(0.8, 0.2, 0.3))
V_DOWN = dict(spine=(28, 8, 0), head=(-8, -4, 0), shoulder_r=(4, 10), shoulder_l=(4, 10), elbow_r=(-0.7, 0.3, -0.6), elbow_l=(0.7, 0.3, -0.6))

def _step(v, sd, f_up, f_down, a, b, lift=0.07):
    """Lift one foot at f_up from a and plant it at f_down on b: (x, y, yaw)."""
    az = v.rh['foot_' + sd].z; k = 'foot_' + sd; m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    v.key(f_up, 'LINEAR', **{k: (a[0], a[1], az, a[2])})
    v.key((f_up + f_down) / 2.0, 'INOUT', **{k: (m[0], m[1], az + lift, (a[2] + b[2]) / 2, -8 if b[1] < a[1] else 10)})
    v.key(f_down, 'OUT', **{k: (b[0], b[1], az, b[2])})

FR0, FL0 = (-0.20, -0.20, -8), (0.21, 0.22, 26)

def vane_idle(v, f0):
    """Low guard, slow heavy breath: 84-frame loop."""
    _vstart(v, f0)
    v.key(f0 + 42, 'SOFT', hips=(0.006, 0, -0.078), spine=(7.6, -6, 0), head=(5, 14, 0), shoulder_l=(2.5, 0), shoulder_r=(2.5, 0),
          **v_two((-0.30, -0.30, 1.015), (0.15, -0.71, -0.54)))
    v.key(f0 + 50, face=dict(blink=0)); v.key(f0 + 52, face=dict(blink=1)); v.key(f0 + 56, face=dict(blink=0))
    v_ready(v, f0 + 84, face=False)
    _done(v, 'v', 'Vane_Idle', f0, f0 + 84, loop=True)

def vane_walk(v, f0, A):
    """Advance: a heavy stride with the sword held low in both hands. One cycle cut from the middle, exported in place."""
    v.clear()
    speed = 3.1; sf = 14
    A['gait'](v, f0, A['line_path'](VANE_AT, 0), speed, 8, step_frames=sf, arms=0, upper=False, lean=4)
    for i in range(0, 9):
        f = f0 + i * sf; sg = 1 if i % 2 == 0 else -1
        v.key(f, 'SOFT', **v_two((-0.30 + 0.015 * sg, -0.30, 1.00), (0.15, -0.70, -0.55)), spine=(7, -6 + 5 * sg, 0), head=(5, 10 - 4 * sg, 0))
        v.key(f + sf / 2.0, 'SOFT', **v_two((-0.30, -0.30, 1.02), (0.15, -0.70, -0.55)), spine=(6, -6, 1.5 * sg), head=(5, 10, 0))
    v.key(f0, face=dict(jaw=0, brow=-0.9, blink=0))
    v.bake(f0, f0 + 8 * sf, append=True)
    a = f0 + 4 * sf
    _reg('v', 'Vane_Walk', a, a + 2 * sf, loop=True, speed=speed, show=[a, a + 5, a + 9, a + 14, a + 19, a + 23])
    REG[-1]['auto_steps'] = True

def vane_overhead(v, f0):
    """Overhead chop. Lands on frame 28 (Windup 0.95 s); he has to heave the blade back up (Recovery 1.0 s)."""
    _vstart(v, f0)
    v.key(f0 + 10, 'SOFT', **v_two((-0.26, -0.22, 1.35), (0.05, -0.25, 0.95)), spine=(2, -18, 0), head=(6, 14, 0), shoulder_r=(8, -6), shoulder_l=(6, 8))
    v.key(f0 + 21, 'OUT', **v_two((-0.20, 0.02, 1.86), (0.10, 0.62, 0.78)), hips=(0, 0.04, -0.05), **V_TOP)
    v.key(f0 + 24, 'SOFT', **v_two((-0.16, 0.00, 1.92), (0.06, 0.70, 0.71)), spine=(-17, -16, 0), head=(16, 10, 0))
    v.key(f0 + 28, 'WHIP', **v_two((-0.03, -0.58, 1.00), (0.04, -0.88, -0.47)), hips=(0, -0.06, -0.15), hips_rot=(10, 6, 0), **V_DOWN)
    v.key(f0 + 32, 'OUT', **v_two((-0.03, -0.55, 1.06), (0.04, -0.90, -0.42)), spine=(25, 7, 0), hips=(0, -0.05, -0.14))
    v.key(f0 + 46, 'SOFT', **v_two((-0.12, -0.46, 1.02), (0.10, -0.80, -0.46)), hips=(0, -0.03, -0.11), hips_rot=(6, -2, 0), spine=(16, 2, 0), head=(-2, 6, 0))
    _step(v, 'r', f0 + 16, f0 + 26, FR0, (-0.20, -0.44, -8)); _step(v, 'r', f0 + 46, f0 + 56, (-0.20, -0.44, -8), FR0)
    v.key(f0 + 10, face=dict(jaw=0.1, brow=-1)); v.key(f0 + 22, face=dict(jaw=0.75, brow=-1)); v.key(f0 + 30, face=dict(jaw=0.9, brow=-1)); v.key(f0 + 46, face=dict(jaw=0.3, brow=-1))
    v_ready(v, f0 + 62, feet=False)
    _done(v, 'v', 'Vane_Atk_Overhead', f0, f0 + 62, events=[(28 / FPS, 'hit'), (24.5 / FPS, 'swing'), (26 / FPS, 'step_r'), (56 / FPS, 'step_r')], show=[f0, f0 + 10, f0 + 21, f0 + 26, f0 + 28, f0 + 46])

V_WIND = dict(hips=(0, 0.04, -0.10), hips_rot=(2, -22, 0), spine=(4, -38, 0), head=(4, 44, 0), shoulder_r=(6, -12), shoulder_l=(4, 14))
def _sweep(v, f_wind, f_hold, f_hit):
    v.key(f_wind, 'SOFT', **v_two((-0.42, -0.05, 1.22), (-0.80, 0.55, 0.15)), **V_WIND)
    v.key(f_hold, 'SOFT', **v_two((-0.44, 0.0, 1.24), (-0.72, 0.66, 0.18)), spine=(4, -42, 0))
    v.key(f_hit, 'WHIP', **v_two((-0.05, -0.50, 1.12), (0.15, -0.98, 0.0)), hips=(0, -0.06, -0.14), hips_rot=(6, 2, 0), spine=(10, 6, 0), head=(-2, -2, 0), shoulder_r=(2, 14), shoulder_l=(2, 4))
    v.key(f_hit + 3, 'OUT', **v_two((0.30, -0.30, 1.10), (0.90, -0.35, -0.10)), hips_rot=(6, 16, 0), spine=(10, 40, 0), head=(-2, -30, 0), shoulder_r=(0, 20), shoulder_l=(4, -10))

def vane_sweep(v, f0):
    """Horizontal sweep, his right to his left, 170 degrees. Crosses the front on frame 24 (Windup 0.8 s)."""
    _vstart(v, f0)
    _sweep(v, f0 + 10, f0 + 19, f0 + 24)
    v.key(f0 + 38, 'SOFT', **v_two((0.28, -0.28, 1.06), (0.86, -0.40, -0.20)), spine=(9, 34, 0), head=(0, -22, 0))
    v.key(f0 + 10, face=dict(jaw=0.1, brow=-1)); v.key(f0 + 23, face=dict(jaw=0.8, brow=-1)); v.key(f0 + 38, face=dict(jaw=0.3, brow=-1))
    v_ready(v, f0 + 54)
    _done(v, 'v', 'Vane_Atk_Sweep', f0, f0 + 54, events=[(24 / FPS, 'hit'), (21 / FPS, 'swing')], show=[f0, f0 + 10, f0 + 22, f0 + 24, f0 + 27, f0 + 38])

def vane_combo(v, f0):
    """Two blows: the sweep (frame 22) carried straight up and round into a chop (frame 36, 0.45 s later). Recovery 1.2 s."""
    _vstart(v, f0)
    _sweep(v, f0 + 9, f0 + 17, f0 + 22)
    v.key(f0 + 31, 'OUT', **v_two((-0.08, 0.02, 1.90), (0.10, 0.64, 0.76)), hips=(0, 0.03, -0.06), hips_rot=(0, 0, 0), spine=(-14, -6, 0), head=(14, 4, 0),
          shoulder_r=(20, -8), shoulder_l=(18, 6), elbow_r=(-0.8, 0.4, 0.4), elbow_l=(0.8, 0.2, 0.3))
    v.key(f0 + 36, 'WHIP', **v_two((-0.03, -0.58, 1.00), (0.04, -0.88, -0.47)), hips=(0, -0.06, -0.15), hips_rot=(10, 6, 0), **V_DOWN)
    v.key(f0 + 40, 'OUT', **v_two((-0.03, -0.55, 1.06), (0.04, -0.90, -0.42)), spine=(25, 7, 0))
    v.key(f0 + 58, 'SOFT', **v_two((-0.12, -0.46, 1.02), (0.10, -0.80, -0.46)), hips=(0, -0.03, -0.11), hips_rot=(6, -2, 0), spine=(16, 2, 0), head=(-2, 6, 0))
    _step(v, 'r', f0 + 27, f0 + 35, FR0, (-0.20, -0.44, -8)); _step(v, 'r', f0 + 58, f0 + 68, (-0.20, -0.44, -8), FR0)
    v.key(f0 + 9, face=dict(jaw=0.1, brow=-1)); v.key(f0 + 21, face=dict(jaw=0.7, brow=-1)); v.key(f0 + 35, face=dict(jaw=0.95, brow=-1)); v.key(f0 + 58, face=dict(jaw=0.3, brow=-1))
    v_ready(v, f0 + 76, feet=False)
    _done(v, 'v', 'Vane_Atk_Combo', f0, f0 + 76, events=[(22 / FPS, 'hit'), (36 / FPS, 'hit'), (19 / FPS, 'swing'), (33 / FPS, 'swing'), (35 / FPS, 'step_r')],
          show=[f0 + 9, f0 + 22, f0 + 25, f0 + 31, f0 + 36, f0 + 58])

def vane_grab(v, f0):
    """Grab: the left hand lets go of the hilt, he coils and lunges with it open. Closes on frame 30 (Windup 1.0 s)."""
    _vstart(v, f0)
    low = dict(pos=(-0.46, 0.04, 0.96), dir=(0.10, -0.62, -0.78))
    v.key(f0 + 12, 'SOFT', hand_r=low, hand_l=dict(pos=(0.40, -0.16, 1.30), twist=-30), grip_l=0.0, hips=(0, 0.07, -0.13), hips_rot=(2, -16, 0), spine=(2, -22, 0), head=(4, 34, 0), shoulder_l=(8, -8))
    v.key(f0 + 24, 'SOFT', hand_l=dict(pos=(0.45, -0.04, 1.36), twist=-20), hips=(0, 0.09, -0.15), spine=(0, -26, 0))
    v.key(f0 + 30, 'SNAP', hand_r=dict(pos=(-0.50, 0.16, 0.98), dir=(0.05, -0.40, -0.92)), hand_l=dict(pos=(0.06, -0.80, 1.16), twist=-70), grip_l=0.15,
          hips=(0, -0.20, -0.20), hips_rot=(10, 14, 0), spine=(22, 24, 0), head=(-12, -30, 0), shoulder_l=(4, 22))
    v.key(f0 + 32, 'LINEAR', grip_l=1.0)
    v.key(f0 + 40, 'SOFT', hand_l=dict(pos=(0.10, -0.66, 1.22), twist=-70), hips=(0, -0.16, -0.18), spine=(19, 20, 0))
    v.key(f0 + 52, 'SOFT', hand_r=low, hand_l=dict(pos=(0.30, -0.30, 1.10), twist=-30), grip_l=0.5, hips=(0, -0.04, -0.10), hips_rot=(4, -4, 0), spine=(8, 0, 0), head=(4, 6, 0), shoulder_l=(0, 0))
    _step(v, 'l', f0 + 24, f0 + 30, FL0, (0.20, -0.34, 6), lift=0.05); _step(v, 'l', f0 + 44, f0 + 54, (0.20, -0.34, 6), FL0)
    v.key(f0 + 12, face=dict(jaw=0.1, brow=-1)); v.key(f0 + 29, face=dict(jaw=0.8, brow=-1)); v.key(f0 + 52, face=dict(jaw=0.2, brow=-1))
    v_ready(v, f0 + 64, feet=False)
    _done(v, 'v', 'Vane_Atk_Grab', f0, f0 + 64, events=[(30 / FPS, 'hit'), (30 / FPS, 'step_l'), (27 / FPS, 'swing')], show=[f0, f0 + 12, f0 + 24, f0 + 30, f0 + 40, f0 + 52])

def vane_recoil(v, f0):
    """His blow has been deflected (CounterTime 0.9 s): the blade is thrown high and he rocks back a step."""
    _vstart(v, f0)
    v.key(f0, 'SOFT', **v_two((-0.03, -0.58, 1.00), (0.04, -0.88, -0.47)), hips=(0, -0.06, -0.15), hips_rot=(10, 6, 0), **V_DOWN)
    v.key(f0 + 4, 'OUT', **v_two((-0.12, -0.22, 1.72), (0.22, 0.30, 0.93)), hips=(0, 0.12, -0.08), hips_rot=(-6, -6, 0), spine=(-16, -12, 0), head=(12, 8, 0),
          shoulder_r=(16, -10), shoulder_l=(14, -4), elbow_r=EL_R, elbow_l=EL_L)
    v.key(f0 + 9, 'SOFT', **v_two((-0.16, -0.18, 1.66), (0.26, 0.20, 0.94)), hips=(0, 0.16, -0.12), spine=(-10, -10, 0))
    v.key(f0 + 18, 'SOFT', **v_two((-0.27, -0.30, 1.12), (0.20, -0.62, -0.42)), hips=(0, 0.10, -0.13), hips_rot=(5, -8, 0), spine=(11, -6, 0), head=(2, 12, 0), shoulder_r=(0, 0), shoulder_l=(0, 0))
    _step(v, 'r', f0 + 3, f0 + 9, FR0, (-0.22, 0.02, -12), lift=0.04); _step(v, 'r', f0 + 19, f0 + 26, (-0.22, 0.02, -12), FR0, lift=0.04)
    v.key(f0 + 3, 'SNAP', face=dict(jaw=0.6, brow=-0.2, blink=0.6)); v.key(f0 + 18, face=dict(jaw=0.2, brow=-1, blink=0))
    v_ready(v, f0 + 28, feet=False)
    _done(v, 'v', 'Vane_Recoil', f0, f0 + 28, events=[(9 / FPS, 'step_r')], show=[f0, f0 + 4, f0 + 9, f0 + 18])

def _v_kneel(v, f, ease='SOFT', sag=0.0):
    az = v.rh['foot_l'].z
    v.key(f, ease, hips=(0.02, 0.0, -0.40 - 0.02 * sag), hips_rot=(10, -6, 0), spine=(24 + 6 * sag, 0, 0), head=(26 + 4 * sag, 0, 0), shoulder_l=(0, 8), shoulder_r=(4, 8),
          hand_r=dict(pos=(-0.40, -0.40, 0.99 - 0.02 * sag), dir=(0.03, -0.08, -1)), hand_l=dict(pos=(0.27, -0.36, 0.74 - 0.02 * sag), twist=-50), grip_r=1, grip_l=0.3,
          elbow_r=EL_R, elbow_l=EL_L)

def vane_broken(v, f0):
    """Posture broken (BrokenTime 3.0 s): he drops to a knee on the planted sword, heaving. In (20 f), loop (60 f), and BrokenEnd: back to his feet."""
    _vstart(v, f0); az = v.rh['foot_l'].z
    v.key(f0 + 5, 'OUT', **v_two((-0.20, -0.20, 1.40), (0.2, -0.2, 0.9)), hips=(0, 0.10, -0.10), hips_rot=(-4, -6, 0), spine=(-12, -8, 0), head=(12, 6, 0))
    v.key(f0 + 12, 'SOFT', hand_r=dict(pos=(-0.36, -0.36, 1.02), dir=(0.03, -0.20, -0.98)), hand_l=dict(pos=(0.30, -0.30, 0.95), twist=-30), grip_l=0.3,
          hips=(0, 0.04, -0.22), spine=(14, 0, 0), head=(18, 0, 0))
    _v_kneel(v, f0 + 20, 'OUT')
    # right knee to the ground, left foot stays flat in front
    v.key(f0 + 8, 'LINEAR', **v_feet(v))
    v.key(f0 + 14, 'INOUT', foot_r=(-0.22, 0.16, az + 0.07, -10, 30), foot_l=(0.22, -0.10, az + 0.03, 14))
    v.key(f0 + 20, 'OUT', foot_r=(-0.22, 0.46, az + 0.05, -10, 64), knee_r=(-0.15, -0.72, -0.68), foot_l=(0.22, -0.30, az, 10))
    _v_kneel(v, f0 + 50, sag=1.0); _v_kneel(v, f0 + 80)
    v.key(f0 + 4, 'SNAP', face=dict(jaw=0.7, brow=-0.3, blink=0.7)); v.key(f0 + 20, face=dict(jaw=0.55, brow=-0.6, blink=0.4)); v.key(f0 + 50, face=dict(jaw=0.75, brow=-0.6, blink=0.5)); v.key(f0 + 80, face=dict(jaw=0.55, brow=-0.6, blink=0.4))
    # back up
    v.key(f0 + 92, 'SOFT', hips=(0, -0.06, -0.22), hips_rot=(14, -6, 0), spine=(22, 0, 0), head=(4, 6, 0), hand_r=dict(pos=(-0.38, -0.42, 1.04), dir=(0.04, -0.14, -0.99)))
    v.key(f0 + 86, 'LINEAR', foot_r=(-0.22, 0.46, az + 0.05, -10, 64), foot_l=(0.22, -0.30, az, 10)); v.key(f0 + 94, 'INOUT', foot_r=(-0.21, 0.14, az + 0.06, -9, 20))
    v.key(f0 + 100, 'OUT', foot_r=(-0.20, -0.20, az, -8), knee_r=(0, 0, 0))
    v.key(f0 + 100, 'LINEAR', foot_l=(0.22, -0.30, az, 10)); v.key(f0 + 105, 'INOUT', foot_l=(0.21, -0.04, az + 0.05, 18, 8)); v.key(f0 + 110, 'OUT', foot_l=(0.21, 0.22, az, 26))
    v_ready(v, f0 + 112, feet=False)
    v.bake(f0, f0 + 112, append=True)
    _reg('v', 'Vane_Broken', f0, f0 + 20, events=[(20 / FPS, 'knee')], show=[f0, f0 + 5, f0 + 12, f0 + 20])
    _reg('v', 'Vane_BrokenLoop', f0 + 20, f0 + 80, loop=True, show=[f0 + 50])
    _reg('v', 'Vane_BrokenEnd', f0 + 80, f0 + 112, events=[(20 / FPS, 'step_r'), (30 / FPS, 'step_l')], show=[f0 + 92, f0 + 100, f0 + 112])

def vane_death(v, f0):
    """Death: knocked back, down to both knees, the sword point drags in the dirt and he folds. Holds the last frame."""
    _vstart(v, f0); az = v.rh['foot_l'].z
    v.key(f0 + 6, 'OUT', **v_two((-0.20, -0.18, 1.36), (0.25, -0.1, 0.9)), hips=(0, 0.12, -0.10), hips_rot=(-6, -6, 0), spine=(-14, -8, 0), head=(14, 6, 0))
    v.key(f0 + 22, 'IN', hand_r=dict(pos=(-0.38, -0.34, 0.92), dir=(0.05, -0.30, -0.95)), hand_l=dict(pos=(0.34, -0.14, 0.80), twist=-10), grip_l=0.2,
          hips=(0, 0.04, -0.36), hips_rot=(6, -4, 0), spine=(12, 0, 0), head=(16, 4, 0))
    v.key(f0 + 32, 'OUT', hand_r=dict(pos=(-0.40, -0.36, 0.70), dir=(0.08, -0.45, -0.89)), hand_l=dict(pos=(0.34, -0.16, 0.44), twist=-10),
          hips=(0, -0.04, -0.585), hips_rot=(4, -2, 0), spine=(14, 0, 0), head=(22, 2, 0))
    v.key(f0 + 56, 'SOFT', hips=(0, -0.02, -0.60), hips_rot=(-2, 0, 0), spine=(24, 0, 4), head=(34, 0, 0), hand_r=dict(pos=(-0.42, -0.30, 0.52), dir=(0.10, -0.80, -0.59)),
          hand_l=dict(pos=(0.36, -0.14, 0.30), twist=-10))
    v.key(f0 + 84, 'IN', hips=(0.04, -0.10, -0.64), hips_rot=(22, 0, 6), spine=(44, 0, 8), head=(36, 0, 0), hand_r=dict(pos=(-0.44, -0.40, 0.30), dir=(0.10, -0.97, -0.22)),
          hand_l=dict(pos=(0.36, -0.36, 0.16), twist=-10))
    v.key(f0 + 96, 'SOFT', hips=(0.04, -0.10, -0.65), spine=(46, 0, 9))
    v.key(f0 + 14, 'LINEAR', **v_feet(v))
    v.key(f0 + 31, 'OUT', foot_l=(0.22, 0.44, az + 0.05, 14, 64), knee_l=(0.2, -0.72, -0.66), foot_r=(-0.22, 0.30, az + 0.05, -10, 64), knee_r=(-0.2, -0.72, -0.66))
    v.key(f0 + 3, 'SNAP', face=dict(jaw=0.8, brow=-0.2, blink=0.8)); v.key(f0 + 30, face=dict(jaw=0.6, brow=0.2, blink=0.2)); v.key(f0 + 84, face=dict(jaw=0.4, brow=0.3, blink=1))
    _done(v, 'v', 'Vane_Death', f0, f0 + 96, events=[(31 / FPS, 'knees'), (86 / FPS, 'fall')], show=[f0, f0 + 6, f0 + 22, f0 + 32, f0 + 56, f0 + 96])

def vane_phasechange(v, f0):
    """Start of the second phase: he straightens, lays the Long Toll on his shoulder, then levels it at Crone."""
    _vstart(v, f0)
    v.key(f0 + 16, 'SOFT', hand_r=dict(pos=(-0.30, -0.08, 1.46), dir=(-0.20, 0.76, 0.62)), hand_l=dict(pos=(0.34, -0.10, 0.92), twist=-10), grip_l=0.4,
          hips=(0, 0.02, -0.02), hips_rot=(-2, -4, 0), spine=(-4, 0, 0), head=(-4, 4, 6), shoulder_r=(4, -4))
    v.key(f0 + 34, 'SOFT', hips=(0.01, 0.02, -0.025), spine=(-5, 2, 0), head=(-6, 0, -5))
    v.key(f0 + 44, 'OUT', hand_r=dict(pos=(-0.24, -0.62, 1.44), dir=(0.10, -0.99, -0.06)), hips=(0, -0.03, -0.05), hips_rot=(3, 14, 0), spine=(4, 16, 0), head=(4, -26, 0), shoulder_r=(4, 16))
    v.key(f0 + 62, 'SOFT', hand_r=dict(pos=(-0.24, -0.61, 1.43), dir=(0.10, -0.99, -0.07)), spine=(4, 15, 0))
    v.key(f0 + 16, face=dict(jaw=0.0, brow=-0.4)); v.key(f0 + 30, face=dict(jaw=0.5, brow=-0.6)); v.key(f0 + 36, face=dict(jaw=0.15, brow=-0.6)); v.key(f0 + 46, face=dict(jaw=0.6, brow=-1)); v.key(f0 + 62, face=dict(jaw=0.1, brow=-1))
    v_ready(v, f0 + 78)
    _done(v, 'v', 'Vane_PhaseChange', f0, f0 + 78, show=[f0, f0 + 16, f0 + 34, f0 + 44, f0 + 62, f0 + 78])

VANE_MOVES = [vane_idle, None, vane_overhead, vane_sweep, vane_combo, vane_grab, vane_recoil, vane_broken, vane_death, vane_phasechange]

def build_vane(A):
    v = A['v']; v._acc = {}; v._bk = {}; v._act = 'Vane_moves_v01'
    REG[:] = [r for r in REG if r['who'] != 'v']
    f0 = 4000
    for fn in VANE_MOVES:
        if fn is None: vane_walk(v, f0, A)
        else: fn(v, f0)
        f0 += 140
    return [(r['name'], r['f0'], r['f1']) for r in REG if r['who'] == 'v']

def build(A):
    return build_crone(A) + build_vane(A)

# ------------------------------------------------------------------------------------------------ export and review
def export_all(A, repo, who=None):
    import os
    out = []
    for r in REG:
        if who and r['who'] != who: continue
        ch = A[r['who']]
        ev = list(r['events'] or [])
        if r.get('auto_steps'): ev = ch.foot_events(r['f0'] - 1, r['f1']); ev = [(max(0.0, round(t - 1 / FPS, 3)), n) for t, n in ev]
        info = ch.export(os.path.join(repo, 'src', 'shared', 'AnimData', r['name'] + '.luau'), r['name'], events=sorted(ev), loop=r['loop'], f0=r['f0'], f1=r['f1'],
                         in_place=True, speed=r['speed'])
        out.append((info['name'], info['frames'], info['chars'], sorted(ev)))
    return out

def sheet(A, P, path, who, names=None, cam=(1.9, -2.25, 1.3), target=(0, -0.1, 0.95), lens=40, res=(300, 400), cols=6):
    """Contact sheet: one row per move, `show` frames (or evenly spaced) left to right. Camera follows the character's root."""
    import numpy as np, bpy
    rows = []
    ch = A[who]
    other = A['v' if who == 'c' else 'c'].rig
    hidden = [o for o in bpy.data.objects if o.type == 'MESH' and not o.hide_render and (o.parent == other or any(m.type == 'ARMATURE' and m.object == other for m in o.modifiers))]
    for o in hidden: o.hide_render = True
    for r in REG:
        if r['who'] != who or (names and r['name'] not in names): continue
        fr = r['show'] if r['show'] is not None else [round(r['f0'] + (r['f1'] - r['f0']) * i / (cols - 1)) for i in range(cols)]
        if not fr: continue
        tiles = []
        for f in fr[:cols]:
            bpy.context.scene.frame_set(int(f))
            root = ch.rig.matrix_world.translation.copy(); root.z = 0
            k = ch.scale
            P['_cam'](root + Vector(cam) * k, root + Vector(target) * k, lens)
            p = '%s.%d.jpg' % (path, f); P['_render'](p, res, 8); tiles.append(P['_load'](p))
        while len(tiles) < cols: tiles.append(np.zeros_like(tiles[0]))
        rows.append(np.concatenate(tiles, 1))
    for o in hidden: o.hide_render = False
    P['_save'](path, np.concatenate(list(reversed(rows)), 0))
    return path, len(rows)

# ------------------------------------------------------------------------------------------------ motion reel (Blender preview)
def reel_plan(who, loops=2, gap=10):
    """[(scene frame, move name)] in play order: loops repeat, every move ends on a short hold."""
    plan = []
    for r in REG:
        if r['who'] != who or r['name'].endswith('GuardUp'): continue
        fr = list(range(r['f0'], r['f1'] + 1))
        if r['loop']: fr = fr[:-1] * loops + fr[-1:]
        plan += [(f, r['name']) for f in fr] + [(fr[-1], r['name'])] * gap
    return plan

def reel(A, P, path, who, i0=0, i1=None, res=(960, 540), cam=(2.9, -3.5, 1.2), target=(0, -0.1, 0.85), lens=36, samples=12):
    """Renders reel frames i0..i1-1 to <path>_frames/f_%05d.jpg (call in chunks), camera and lights travelling with the character.
    Every frame is stamped with the move name and 'Blender motion preview, not in-engine'. Returns the total frame count."""
    import bpy, os
    plan = reel_plan(who); i1 = len(plan) if i1 is None else min(i1, len(plan))
    d = path + '_frames'; os.makedirs(d, exist_ok=True)
    ch = A[who]; other = A['v' if who == 'c' else 'c'].rig; sc = bpy.context.scene; rn = sc.render
    hidden = [o for o in bpy.data.objects if o.type == 'MESH' and not o.hide_render and (o.parent == other or any(m.type == 'ARMATURE' and m.object == other for m in o.modifiers))]
    for o in hidden: o.hide_render = True
    lights = {n: bpy.data.objects[n].location.copy() for n in ('PV_Key', 'PV_Fill', 'PV_Rim') if n in bpy.data.objects}
    rn.use_stamp = True
    for a in ('date', 'time', 'render_time', 'frame', 'frame_range', 'memory', 'hostname', 'camera', 'lens', 'scene', 'marker', 'filename', 'sequencer_strip'):
        if hasattr(rn, 'use_stamp_' + a): setattr(rn, 'use_stamp_' + a, False)
    rn.use_stamp_note = True; rn.use_stamp_labels = False; rn.stamp_font_size = 20; rn.stamp_background = (0, 0, 0, 0.35)
    k = ch.scale
    try:
        for i in range(i0, i1):
            f, name = plan[i]
            sc.frame_set(int(f)); root = ch.rig.matrix_world.translation.copy(); root.z = 0
            for n, loc in lights.items(): bpy.data.objects[n].location = root + loc * k
            P['_cam'](root + Vector(cam) * k, root + Vector(target) * k, lens)
            rn.stamp_note_text = '%s   |   Blender motion preview, not in-engine' % name
            P['_render'](os.path.join(d, 'f_%05d.jpg' % i), res, samples)
    finally:
        rn.use_stamp = False
        for n, loc in lights.items(): bpy.data.objects[n].location = loc
        for o in hidden: o.hide_render = False
    return len(plan)

def reel_encode(path, fps=30):
    import subprocess, os
    r = subprocess.run(['/opt/homebrew/bin/ffmpeg', '-y', '-framerate', str(fps), '-i', os.path.join(path + '_frames', 'f_%05d.jpg'), '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '21', path],
                       capture_output=True, text=True)
    return path, r.returncode, r.stderr[-300:]
