"""GOR Crone v03 export: flat head textures, then either one skinned FBX (Studio importer) or the grouped meshes
handed to a sink (art/tools/emesh_export.py, the no-upload preview route).
Run inside GOR_Crone_v03.blend:  exec(open('art/tools/crone3_export.py').read()); export()
Parts: C3_Head, C3_Beard, C3_Brows, C3_Eyes, C3_Hair, C3_Lashes, C3_Teeth, C3_Tongue (new), C3_Torso (v02 body below the neck)
and the owner's v02 clothing and sword unchanged (C3_ArmWraps, C3_Belt, ...). Skin texture keeps head and neck texels only.
"""
import bpy, os, numpy as np

_TOOLS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))), 'tools')
X = {}
exec(open(os.path.join(_TOOLS, 'vane2_export.py')).read(), X)
SKIN_TINT = (0.93, 0.83, 0.76)
OLD_HEAD = ('GOR_Crone_Beard', 'GOR_Crone_Brows', 'GOR_Crone_Eyes', 'GOR_Crone_Hair', 'GOR_Crone_Lashes', 'GOR_Crone_Body')

def export_materials():
    os.makedirs(X['TEX'], exist_ok=True)
    O = {o.name[7:]: o for o in bpy.data.objects if o.name.startswith('Crone3_') and o.name != 'Crone3_Torso'}
    _np, _save, _src, _grey, _mat = X['_np'], X['_save'], X['_src_image'], X['_grey'], X['_mat']
    mats = {}
    a = _np(_src(O['Head'], 'dif')); a[..., :3] *= np.array(SKIN_TINT, np.float32)
    a = X['_mask_to_uv'](a, O['Head'])
    mats['Head'] = _mat('Crone3_Skin', _save('GOR_Crone_Skin_v03', a), rough=0.55)
    mats['Hair'] = _mat('Crone3_Hair', _save('GOR_Crone_Hair_v03', _grey(_np(_src(O['Hair'])), 0.55, 0.5)), alpha=True)
    mats['Brows'] = _mat('Crone3_Brows', _save('GOR_Crone_Brows_v03', _grey(_np(_src(O['Brows'])), 0.5, 0.45), 512), alpha=True)
    mats['Lashes'] = _mat('Crone3_Lashes', _save('GOR_Crone_Lashes_v03', _np(_src(O['Lashes'])), 512), alpha=True)
    mats['Eyes'] = _mat('Crone3_Eyes', _save('GOR_Crone_Eyes_v03', _grey(_np(_src(O['Eyes'])), 0.45, 0.55), 512), rough=0.2)
    t = _np(_src(O['Teeth'])); t[..., :3] *= np.array((0.82, 0.76, 0.66), np.float32)
    mats['Teeth'] = _mat('Crone3_Teeth', _save('GOR_Crone_Teeth_v03', t, 512), rough=0.3)
    mats['Tongue'] = _mat('Crone3_Tongue', _save('GOR_Crone_Tongue_v03', _np(_src(O['Tongue'])), 256), rough=0.4)
    mats['Beard'] = bpy.data.materials['CR3_Beard']
    return O, mats

def export(path=None, sink=None):
    D = bpy.data
    path = path or os.path.join(X['CH'], 'GOR_Crone_v03.fbx')
    rig = D.objects['Crone_Rig']; rig.data.pose_position = 'REST'
    O, mats = export_materials()
    tmp = D.collections.get('_export_tmp') or D.collections.new('_export_tmp')
    if tmp.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(tmp)
    for o in list(tmp.objects): D.objects.remove(o, do_unlink=True)
    def bake(o, name):
        arm = [m for m in o.modifiers if m.type == 'ARMATURE']
        for m in arm: m.show_viewport = False
        dg = bpy.context.evaluated_depsgraph_get()
        me = D.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        for m in arm: m.show_viewport = True
        c = D.objects.new(name, me); tmp.objects.link(c); c.matrix_world = o.matrix_world.copy()
        for g in o.vertex_groups:
            if g.name not in c.vertex_groups: c.vertex_groups.new(name=g.name)
        c.parent = rig; md = c.modifiers.new('Armature', 'ARMATURE'); md.object = rig
        return c
    out = []
    for kind, o in O.items():
        c = bake(o, 'C3_' + kind)
        for p in c.data.polygons: p.material_index = 0
        c.data.materials.clear(); c.data.materials.append(mats[kind])
        out.append(c)
    out.append(bake(D.objects['Crone3_Torso'], 'C3_Torso'))
    for o in sorted(D.collections['Crone_Export'].objects, key=lambda x: x.name):
        if o.type == 'MESH' and o.name not in OLD_HEAD: out.append(bake(o, 'C3_' + o.name[10:]))
    X['_guard'](out, rig)
    if sink:
        rep = sink(out, rig)
    else:
        for o in bpy.context.view_layer.objects: o.select_set(False)
        for o in out + [rig]: o.hide_viewport = False; o.hide_set(False); o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={'ARMATURE', 'MESH'}, add_leaf_bones=False, bake_anim=False,
                                 path_mode='COPY', embed_textures=True, use_mesh_modifiers=False, mesh_smooth_type='OFF')
        rep = [(o.name, X['tris'](o.data), o.data.materials[0].name) for o in out]
    for o in out: D.objects.remove(o, do_unlink=True)
    rig.data.pose_position = 'POSE'
    return rep
