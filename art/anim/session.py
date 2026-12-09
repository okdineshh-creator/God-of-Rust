"""Start an animation session in Blender. Open art/anim/GOR_Anim_v01.blend, then in the Python console:

    exec(open('/path/to/repo/art/anim/session.py').read())

Afterwards bpy.app.driver_namespace['A'] holds the tools:
    A['c'], A['v']        Crone and Vane (anim_rig.Char): .key(...), .bake(...), .export(...)
    A['gait'], A['fwd']   walk / run generator and helpers (anim_moves.py)
    A['C']                the cinematic script (cinematic_v02.py): A['C']['build'](A), A['C']['export_all'](A, REPO)
    bpy.app.driver_namespace['P']   preview helpers (anim_preview.py): strip, views, movie
Nothing here needs Roblox Studio.
"""
import bpy, os
REPO = os.path.dirname(os.path.dirname(os.path.dirname(bpy.data.filepath)))
def _load(rel, ns):
    p = os.path.join(REPO, rel); exec(compile(open(p).read(), p, 'exec'), ns); return ns
A = _load('art/tools/anim_moves.py', _load('art/tools/anim_rig.py', {}))
A['c'] = A['Char']('Crone_Rig', sword='GOR_Crone_Sword'); A['v'] = A['Char']('Vane_Rig', sword='Vane_LongToll')
A['C'] = _load('art/anim/cinematic_v02.py', {})
A['REPO'] = REPO
bpy.app.driver_namespace['A'] = A
bpy.app.driver_namespace['P'] = _load('art/tools/anim_preview.py', {})
print('animation session ready:', REPO)
