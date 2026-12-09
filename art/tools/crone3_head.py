"""GOR Crone v03 head: a new MPFB head set (face, full beard, teeth, tongue, face bones) for the Crone rig.
The owner's Crone v02 stays untouched: this builds new objects named Crone3_* in art/characters/GOR_Crone_v03.blend.
Run inside that file:  exec(open('art/tools/crone3_head.py').read()); build()
Reuses the functions of art/tools/vane2_head.py with Crone settings (both rigs share one skeleton).
"""
import bpy, os

_TOOLS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))), 'tools')
H = {}
exec(open(os.path.join(_TOOLS, 'vane2_head.py')).read(), H)
H.update(
    RIG='Crone_Rig', PREFIX='Crone3_', SKULL_TOP=1.838,
    SKIN='jartur69_middleage_slavic_male_with_genitals_and_beard', EYE_TEX='brown_eye.png', SKIN_TINT=(0.93, 0.83, 0.76),
    BEARD_TEX='GOR_Crone_Beard_v03', BEARD_MAT='CR3_Beard', BEARD_RGB=(0.36, 0.27, 0.21), BEARD_STYLE='full',
    HAIR_LOOK=(('Hair', 0.55, 0.5), ('Brows', 0.5, 0.45)), EYE_LOOK=(0.45, 0.55),
    BEARD_THICK=(0.006, 0.006), BEARD_POINT=0.004, BEARD_BACK=0.112, BEARD_SMOOTH=8, BEARD_ERODE=0, BEARD_SUBDIV=1,
    BEARD_GRAIN=(1, 3, 10), BEARD_VAL=(0.32, 0.4, 1.2),
    MACRO={'gender': 1.0, 'age': 0.6, 'muscle': 0.8, 'weight': 0.48, 'proportions': 0.6, 'height': 0.55,
           'cupsize': 0.5, 'firmness': 0.5, 'race': {'asian': 0.0, 'caucasian': 1.0, 'african': 0.0}},
    TARGETS={
        'head-square': 0.25, 'head-rectangular': 0.45,
        'chin-width-incr': 0.25, 'chin-prominent-incr': 0.3, 'chin-bones-incr': 0.45,
        'l-cheek-bones-incr': 0.7, 'r-cheek-bones-incr': 0.7, 'l-cheek-volume-decr': 0.7, 'r-cheek-volume-decr': 0.7,
        'eyebrows-trans-down': 0.35, 'eyebrows-angle-down': 0.15, 'eyebrows-trans-forward': 0.3,
        'nose-hump-incr': 0.25, 'nose-width1-incr': 0.1, 'nose-scale-vert-incr': 0.15, 'nose-scale-depth-incr': 0.2,
        'mouth-scale-horiz-incr': 0.15, 'mouth-angles-down': 0.25, 'mouth-upperlip-volume-decr': 0.3,
        'neck-scale-horiz-incr': 0.3, 'neck-scale-depth-incr': 0.2,
        'l-eye-bag-incr': 0.3, 'r-eye-bag-incr': 0.3, 'l-eye-eyefold-down': 0.2, 'r-eye-eyefold-down': 0.2,
        'forehead-temple-decr': 0.15,
    },
)
BODY_SKIN = 'Jartur_mid_old_Slavic_Male_with_Genitals_and_Beard_lsdif_lighter.png'   # the map the v02 body was baked from
NECK_CUT = 1.52     # the v02 body keeps everything below this (chest, forearms, hands); the new head reaches down to 1.505
OLD_HEAD = ('GOR_Crone_Beard', 'GOR_Crone_Brows', 'GOR_Crone_Eyes', 'GOR_Crone_Hair', 'GOR_Crone_Lashes')

def _tint(head):
    """Multiply the skin diffuse by SKIN_TINT inside the MPFB skin group, so look-dev renders show the export tone."""
    def walk(nt):
        for n in list(nt.nodes):
            if n.type == 'GROUP' and n.node_tree: walk(n.node_tree)
            if n.type == 'TEX_IMAGE' and n.image and 'dif' in n.image.filepath.lower():
                for l in list(n.outputs['Color'].links):
                    if l.to_node.type == 'MIX': continue
                    mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'
                    mx.inputs[0].default_value = 1.0; mx.inputs[7].default_value = (*H['SKIN_TINT'], 1)
                    to = l.to_socket; nt.links.remove(l)
                    nt.links.new(n.outputs['Color'], mx.inputs[6]); nt.links.new(mx.outputs[2], to)
    for s in head.material_slots: walk(s.material.node_tree)

def _match_skin(head):
    """Use the same diffuse file as the v02 body so the neck and chest tones agree."""
    f = os.path.join(H['UD'], 'skins', H['SKIN'], BODY_SKIN)
    if not os.path.exists(f): return False
    img = bpy.data.images.load(f, check_existing=True)
    def walk(nt):
        for n in nt.nodes:
            if n.type == 'TEX_IMAGE' and n.image and 'dif' in n.image.filepath.lower(): n.image = img
            if n.type == 'GROUP' and n.node_tree: walk(n.node_tree)
    for s in head.material_slots: walk(s.material.node_tree)
    return True

def torso():
    """Copy of the v02 body without its head: chest, forearms and hands stay exactly as the owner approved them."""
    import bmesh
    D = bpy.data
    src = D.objects['GOR_Crone_Body']
    old = D.objects.get('Crone3_Torso')
    if old: D.objects.remove(old, do_unlink=True)
    o = src.copy(); o.data = src.data.copy(); o.name = 'Crone3_Torso'; o.data.name = 'Crone3_Torso'
    bpy.context.scene.collection.objects.link(o)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > NECK_CUT and abs(v.co.x) < 0.2], context='VERTS')
    bm.to_mesh(o.data); bm.free()
    return o

def build():
    objs = H['build']()
    _match_skin(objs['Head']); _tint(objs['Head'])
    t = torso()
    D = bpy.data
    hid = D.collections.get('V02_head_replaced') or D.collections.new('V02_head_replaced')
    if hid.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(hid)
    for n in OLD_HEAD + ('GOR_Crone_Body', 'Crone_Beard', 'Crone_Body.eyebrow001', 'Crone_Body.eyelashes01', 'Crone_Body.low-poly', 'Crone_Body.ponytail01'):
        o = D.objects.get(n)
        if o: o.hide_viewport = True; o.hide_render = True
    if not any(m.type == 'DECIMATE' for m in objs['Teeth'].modifiers):
        dm = objs['Teeth'].modifiers.new('Decimate', 'DECIMATE'); dm.ratio = 0.3
    objs['Torso'] = t
    return objs
