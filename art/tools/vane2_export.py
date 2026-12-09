
"""GOR Vane v02 export: flat export materials + textures, then one skinned FBX for the Studio importer.
Run inside GOR_Vane_v02.blend:  exec(open('art/tools/vane2_export.py').read()); export()
"""
import bpy, os, numpy as np

CH = os.path.dirname(os.path.abspath(bpy.data.filepath))
TEX = os.path.join(CH, 'textures')
UD = os.path.expanduser('~/Library/Application Support/Blender/5.3/extensions/.user/blender_org/mpfb/data')
TRI_BUDGET = 15000

def _np(img):
    w, h = img.size; a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)

def _save(name, arr, size=1024):
    h, w = arr.shape[:2]
    im = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=True)
    if tuple(im.size) != (w, h): im.scale(w, h)
    im.pixels.foreach_set(np.ascontiguousarray(arr, np.float32).ravel())
    if max(w, h) > size: im.scale(size * w // max(w, h), size * h // max(w, h))
    im.filepath_raw = os.path.join(TEX, name + '.png'); im.file_format = 'PNG'; im.save()
    return im

def _src_image(obj, hint=None):
    def walk(nt):
        for n in nt.nodes:
            if n.type == 'TEX_IMAGE' and n.image and (hint is None or hint in n.image.filepath.lower()): return n.image
            if n.type == 'GROUP' and n.node_tree:
                r = walk(n.node_tree)
                if r: return r
        return None
    for s in obj.material_slots:
        r = walk(s.material.node_tree)
        if r: return r
    return None

def _grey(a, sat, val):
    l = a[..., :3].mean(-1, keepdims=True)
    o = a.copy(); o[..., :3] = np.clip((l + (a[..., :3] - l) * sat) * val, 0, 1)
    return o

def _mask_to_uv(a, obj, pad=8):
    """Flat-fill every texel that the object's faces do not use."""
    h, w = a.shape[:2]; me = obj.data; me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    mask = np.zeros((h, w), bool)
    for t in me.loop_triangles:
        p = uv[list(t.loops)] * (w, h)
        x0, y0 = np.floor(p.min(0)).astype(int); x1, y1 = np.ceil(p.max(0)).astype(int)
        mask[max(y0 - 1, 0):min(y1 + 2, h), max(x0 - 1, 0):min(x1 + 2, w)] = True   # per-triangle bounding box is tight enough here
    for _ in range(pad):
        m = mask.copy(); m[1:] |= mask[:-1]; m[:-1] |= mask[1:]; m[:, 1:] |= mask[:, :-1]; m[:, :-1] |= mask[:, 1:]; mask = m
    out = a.copy(); mean = a[mask][:, :3].mean(0)
    out[~mask, :3] = mean; out[~mask, 3] = 1.0
    return out

def _mat(name, img, alpha=False, rough=0.6):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial'); bs = nt.nodes.new('ShaderNodeBsdfPrincipled'); tx = nt.nodes.new('ShaderNodeTexImage')
    tx.image = img; bs.inputs['Roughness'].default_value = rough
    nt.links.new(tx.outputs['Color'], bs.inputs['Base Color']); nt.links.new(bs.outputs[0], out.inputs[0])
    if alpha: nt.links.new(tx.outputs['Alpha'], bs.inputs['Alpha'])
    return m

def export_materials():
    os.makedirs(TEX, exist_ok=True)
    O = {o.name[6:]: o for o in bpy.data.objects if o.name.startswith('Vane2_')}
    from_tint = (0.88, 0.74, 0.66)
    mats = {}
    a = _np(_src_image(O['Head'], 'diffuse')); a[..., :3] *= np.array(from_tint, np.float32)
    a = _mask_to_uv(a, O['Head'])      # keep only the head and neck texels; the rest of the body map is never uploaded
    mats['Head'] = _mat('Vane2_Skin', _save('GOR_Vane_Skin_v02', a), rough=0.55)
    mats['Hair'] = _mat('Vane2_Hair', _save('GOR_Vane_Hair_v02', _grey(_np(_src_image(O['Hair'])), 0.1, 1.35)), alpha=True)
    mats['Brows'] = _mat('Vane2_Brows', _save('GOR_Vane_Brows_v02', _grey(_np(_src_image(O['Brows'])), 0.12, 0.75), 512), alpha=True)
    mats['Lashes'] = _mat('Vane2_Lashes', _save('GOR_Vane_Lashes_v02', _np(_src_image(O['Lashes'])), 512), alpha=True)
    mats['Eyes'] = _mat('Vane2_Eyes', _save('GOR_Vane_Eyes_v02', _np(_src_image(O['Eyes'])), 512), rough=0.2)
    mats['Teeth'] = _mat('Vane2_Teeth', _save('GOR_Vane_Teeth_v02', _np(_src_image(O['Teeth'])), 512), rough=0.3)
    mats['Tongue'] = _mat('Vane2_Tongue', _save('GOR_Vane_Tongue_v02', _np(_src_image(O['Tongue'])), 256), rough=0.4)
    mats['Beard'] = bpy.data.materials['VN2_Beard']
    return O, mats

def _guard(objs, rig):
    """Stops the export if any skin mesh or skin texture shows more than head, neck, chest top, forearms and hands."""
    G = {}; exec(open(os.path.join(os.path.dirname(CH), 'tools', 'upload_guard.py')).read(), G)
    try: return G['check_export'](objs, rig)
    except Exception:
        for o in objs: bpy.data.objects.remove(o, do_unlink=True)
        rig.data.pose_position = 'POSE'
        raise

def tris(me): return sum(len(p.vertices) - 2 for p in me.polygons)

def export(path=None, sink=None):
    D = bpy.data
    path = path or os.path.join(CH, 'GOR_Vane_v02.fbx')
    rig = D.objects['Vane_Rig']; rig.data.pose_position = 'REST'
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
        return c
    groups = {}
    for kind, o in O.items():
        c = bake(o, 'x_' + kind)
        for p in c.data.polygons: p.material_index = 0
        c.data.materials.clear(); c.data.materials.append(mats[kind])
        groups['V2_' + ('Body' if kind == 'Head' else kind)] = [c]
    iron_n = 0; iron_t = 0
    for o in sorted(D.collections['V01'].objects, key=lambda x: x.name):
        if o.type != 'MESH' or not o.data.materials: continue
        c = bake(o, 'x_' + o.name); mn = o.data.materials[0].name
        if mn == 'VN_Iron':
            t = tris(c.data)
            if iron_t + t > TRI_BUDGET: iron_n += 1; iron_t = 0
            iron_t += t; key = 'V2_Iron%d' % iron_n
        elif mn == 'VN_Blade': key = 'V2_' + o.name[5:]
        else: key = 'V2_' + mn[3:]
        groups.setdefault(key, []).append(c)
    out = []
    for key, objs in groups.items():
        if len(objs) > 1:
            with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs, object=objs[0]):
                bpy.ops.object.join()
        j = objs[0]; j.name = key; j.data.name = key
        j.parent = rig; md = j.modifiers.new('Armature', 'ARMATURE'); md.object = rig
        out.append(j)
    _guard(out, rig)
    if sink:      # other back ends (art/tools/emesh_export.py) take the grouped, baked meshes instead of an FBX
        rep = sink(out, rig)
        for o in out: D.objects.remove(o, do_unlink=True)
        rig.data.pose_position = 'POSE'
        return rep
    for o in bpy.context.view_layer.objects: o.select_set(False)
    sel = out + [rig]
    for o in sel: o.hide_viewport = False; o.hide_set(False); o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={'ARMATURE', 'MESH'}, add_leaf_bones=False, bake_anim=False,
                             path_mode='COPY', embed_textures=True, use_mesh_modifiers=False, mesh_smooth_type='OFF')
    rep = [(o.name, tris(o.data), o.data.materials[0].name) for o in out]
    for o in out: D.objects.remove(o, do_unlink=True)
    rig.data.pose_position = 'POSE'
    return rep
