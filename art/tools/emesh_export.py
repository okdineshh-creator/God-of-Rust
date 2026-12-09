"""GOR local-mesh export: writes skinned meshes + textures as plain data files that a Luau script in Studio
turns into EditableMesh / EditableImage objects. Nothing is uploaded to Roblox; this is a local preview route
for when the Studio importer cannot be used. Final game assets still go through the normal importer.

Run inside the character .blend, after exec() of the character's export script (it supplies export(sink=...)):
    exec(open('art/tools/emesh_export.py').read()); emesh_export(export, 'vane2', scale=5.4914120584726334)
Output: trailer/emesh/<name>/manifest.json, <part>.b64 (mesh), tex_<image>.b64 (RGBA rows, top row first).
Mesh blob (little endian): u32 nVerts, u32 nTris, f32 pos[nV*3] (root space studs, centred on the part's box),
i8 normal[nV*3], f32 uv[nV*2] (v down), u8 bone[nV*4], u8 weight[nV*4], u32 index[nT*3].
Axes: Blender (x, y, z) -> Roblox (-x, z, y) * scale.
"""
import bpy, os, json, base64, numpy as np

def _repo():
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(bpy.data.filepath))))

def _conv(a):  # (n,3) Blender -> Roblox axes
    return np.stack([-a[:, 0], a[:, 2], a[:, 1]], 1)

def _tex_blob(img, size):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a); a = a.reshape(h, w, 4)
    if max(w, h) > size:
        k = max(w, h) // size; a = a[:h - h % k, :w - w % k].reshape(h // k, k, w // k, k, 4).mean((1, 3)); h, w = a.shape[:2]
    a = np.clip(a[::-1] * 255.0 + 0.5, 0, 255).astype(np.uint8)
    return w, h, a.tobytes()

def _image_of(mat):
    for n in mat.node_tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image: return n.image
    return None

def emesh_export(export, name, scale, tex_size=1024, small=256, small_parts=('Eyes', 'Teeth', 'Tongue', 'Brows', 'Lashes'), tex_mats=('Vane2_', 'VN2_')):
    out_dir = os.path.join(_repo(), 'trailer', 'emesh', name); os.makedirs(out_dir, exist_ok=True)
    man = {'name': name, 'scale': scale, 'parts': [], 'bones': [], 'textures': {}}
    def sink(objs, rig):
        bones = [b.name for b in rig.data.bones]; bidx = {n: i for i, n in enumerate(bones)}
        mw = rig.matrix_world
        for b in rig.data.bones:
            h = mw @ b.head_local
            man['bones'].append({'n': b.name, 'p': b.parent.name if b.parent else None, 'pos': [round(-h.x * scale, 5), round(h.z * scale, 5), round(h.y * scale, 5)]})
        rep = []
        for o in objs:
            me = o.data; me.calc_loop_triangles()
            nl = len(me.loops)
            co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
            M = np.array(o.matrix_world, np.float32); co = co @ M[:3, :3].T + M[:3, 3]
            lv = np.empty(nl, np.int32); me.loops.foreach_get('vertex_index', lv)
            ln = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get('vector', ln); ln = ln.reshape(-1, 3) @ M[:3, :3].T
            ln /= np.maximum(np.linalg.norm(ln, axis=1, keepdims=True), 1e-9)
            uv = np.zeros((nl, 2), np.float32)
            if me.uv_layers.active:
                u = np.empty(nl * 2, np.float32); me.uv_layers.active.data.foreach_get('uv', u); uv = u.reshape(-1, 2)
            tl = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get('loops', tl)
            key = np.concatenate([lv[:, None].astype(np.float64), np.round(ln, 2), np.round(uv, 4)], 1)
            _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
            inv = inv.reshape(-1)
            vi = lv[first]
            pos = _conv(co[vi]) * scale; nrm = _conv(ln[first]); uvs = uv[first].copy(); uvs[:, 1] = 1.0 - uvs[:, 1]
            lo, hi = pos.min(0), pos.max(0); centre = (lo + hi) / 2; pos = pos - centre
            # skin: 4 strongest groups that are bones
            gname = [g.name for g in o.vertex_groups]
            bi = np.zeros((len(me.vertices), 4), np.uint8); bw = np.zeros((len(me.vertices), 4), np.float32)
            for v in me.vertices:
                ws = sorted(((g.weight, bidx[gname[g.group]]) for g in v.groups if gname[g.group] in bidx and g.weight > 0.003), reverse=True)[:4]
                if not ws: ws = [(1.0, bidx.get('head', 0))]
                for k, (w, b) in enumerate(ws): bi[v.index, k] = b; bw[v.index, k] = w
            bw /= bw.sum(1, keepdims=True)
            q = np.floor(bw * 255 + 0.5).astype(np.int32); q[:, 0] += 255 - q.sum(1); q = q.astype(np.uint8)
            idx = inv[tl].astype(np.uint32)
            blob = (np.array([len(first), len(idx) // 3], np.uint32).tobytes() + pos.astype(np.float32).tobytes()
                    + np.clip(np.round(nrm * 127), -127, 127).astype(np.int8).tobytes() + uvs.astype(np.float32).tobytes()
                    + bi[vi].tobytes() + q[vi].tobytes() + idx.tobytes())
            open(os.path.join(out_dir, o.name + '.b64'), 'w').write(base64.b64encode(blob).decode())
            mat = o.data.materials[0] if o.data.materials else None
            tex = None
            img = _image_of(mat) if mat and mat.name.startswith(tex_mats) else None
            kind = o.name.split('_', 1)[1]
            if img is not None:
                tex = img.name
                if tex not in man['textures']:
                    w, h, raw = _tex_blob(img, small if kind in small_parts else tex_size)
                    open(os.path.join(out_dir, 'tex_' + tex + '.b64'), 'w').write(base64.b64encode(raw).decode())
                    man['textures'][tex] = {'w': w, 'h': h}
            man['parts'].append({'n': o.name, 'verts': int(len(first)), 'tris': int(len(idx) // 3), 'centre': [round(float(c), 5) for c in centre],
                                 'size': [round(float(c), 5) for c in (hi - lo)], 'mat': mat.name if mat else None, 'tex': tex})
            rep.append((o.name, int(len(first)), int(len(idx) // 3)))
        return rep
    rep = export(sink=sink)
    json.dump(man, open(os.path.join(out_dir, 'manifest.json'), 'w'))
    return rep
