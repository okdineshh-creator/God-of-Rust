"""GOR upload guard. Nothing that shows an unclothed body may reach Roblox or the public repo.

Why: on 2026-12-09 a full-body MPFB skin map inside an FBX import got the Roblox account banned for a day.
Rule: skin textures hold visible skin only (head, neck, upper chest, forearms, hands). Everything under clothing
or armour is flat colour, and no skin-material geometry exists on the belly, the pelvis or the legs.
The cast so far is male (Crone, Vane, Grell). For a female character also keep the chest out of the skin mesh.

Two uses:
  1. Inside Blender, the export scripts call check_export(objs, rig) before writing an FBX or local-mesh data.
     It raises GuardError and the export stops.
  2. From a shell, before any Studio import or git push (needs numpy + Pillow):
         python3 art/tools/upload_guard.py art/characters            # scans images, .fbm folders and FBX files
     Exit code 1 and a FAIL line for every image that breaks the rule.
"""
import os, re, sys, io
import numpy as np

SKIN_NAME = re.compile(r'skin|body|base_?color|diffuse_?body|human', re.I)
TORSO_BOX = (0.15, 0.27, 0.60, 0.78)   # x0, y0, x1, y1 from the top-left: torso + pelvis island of the MakeHuman / MPFB body layout
MAX_COVER = 0.45                       # masked maps sit at 0.20-0.35, a full body map at 0.75+
MAX_BOX = 0.02
ARM = ('clavicle', 'upperarm', 'lowerarm', 'hand', 'index', 'middle', 'pinky', 'ring', 'thumb')
BODY = ('pelvis', 'thigh', 'calf', 'foot', 'ball', 'spine_01')

class GuardError(RuntimeError):
    pass

def flat_mask(a, tol):
    """True where the pixel sits in a perfectly even area (the flat fill). a: (h, w, 3+) uint8, top row first."""
    g = a[..., :3].astype(np.int16)
    lo = g.copy(); hi = g.copy()
    for ax in (0, 1):
        for s in (1, -1):
            r = np.roll(g, s, ax); lo = np.minimum(lo, r); hi = np.maximum(hi, r)
    return (hi - lo).max(-1) <= tol

def texture_report(a, tol=1):
    f = flat_mask(a, tol); h, w = f.shape; x0, y0, x1, y1 = TORSO_BOX
    return {'cover': float(1 - f.mean()), 'torso': float(1 - f[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w)].mean())}

def texture_ok(a, tol=1):
    r = texture_report(a, tol)
    return r['cover'] <= MAX_COVER and r['torso'] <= MAX_BOX, r

# ---------- Blender side ----------
def _pixels(img):
    w, h = img.size; a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a)
    return np.clip(a.reshape(h, w, 4)[::-1] * 255 + 0.5, 0, 255).astype(np.uint8)

def check_export(objs, rig):
    """objs: baked export meshes (first material = the export material). Raises GuardError on any breach."""
    bad = []
    bones = {b.name: b.head_local.z for b in rig.data.bones}
    chest = bones.get('spine_02', max(bones.values()) * 0.66)     # belly line; a male chest under a shirt may exist as geometry, its texels stay flat
    for o in objs:
        mat = o.data.materials[0] if o.data.materials else None
        if not mat or not SKIN_NAME.search(mat.name): continue
        names = [g.name for g in o.vertex_groups]
        low = 0; body = 0
        for v in o.data.vertices:
            gs = [g for g in v.groups if names[g.group] in bones]     # helper groups (Left, Right, Mid) are not bones
            if not gs: continue
            top = names[max(gs, key=lambda g: g.weight).group]
            if top.startswith(BODY): body += 1
            elif (o.matrix_world @ v.co).z < chest and not top.startswith(ARM): low += 1
        if body or low: bad.append('%s: %d verts on pelvis/legs/belly bones, %d skin verts below the belly line' % (o.name, body, low))
        for n in (mat.node_tree.nodes if mat.node_tree else ()):
            if n.type == 'TEX_IMAGE' and n.image:
                ok, r = texture_ok(_pixels(n.image))
                if not ok: bad.append('%s: texture %s cover %.2f torso %.2f' % (o.name, n.image.name, r['cover'], r['torso']))
    if bad: raise GuardError('UPLOAD GUARD FAILED, export stopped:\n  ' + '\n  '.join(bad))
    return True

# ---------- shell side ----------
def _scan_bytes(label, data, out):
    from PIL import Image
    try: im = Image.open(io.BytesIO(data)); im.load()
    except Exception: return
    if min(im.size) < 256: return
    lossy = (im.format == 'JPEG')
    ok, r = texture_ok(np.asarray(im.convert('RGB')), tol=4 if lossy else 1)
    out.append((ok, label, r))

def scan(paths):
    out = []
    for root in paths:
        files = [root] if os.path.isfile(root) else [os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs]
        for p in sorted(files):
            ext = p.lower().rsplit('.', 1)[-1]
            if ext in ('png', 'jpg', 'jpeg') and SKIN_NAME.search(os.path.basename(p)):
                _scan_bytes(p, open(p, 'rb').read(), out)
            elif ext == 'fbx':           # embedded PNG files (Blender embeds the texture bytes whole)
                d = open(p, 'rb').read(); i = 0; k = 0
                while True:
                    i = d.find(b'\x89PNG\r\n\x1a\n', i)
                    if i < 0: break
                    j = d.find(b'IEND', i)
                    if j < 0: break
                    names = re.findall(rb'[\w\.\-]+\.(?:png|jpg)', d[max(0, i - 600):i])
                    blob = d[i:j + 8]; i = j + 8; k += 1
                    name = names[-1].decode() if names else ''
                    from PIL import Image
                    try: im = Image.open(io.BytesIO(blob)); im.load()
                    except Exception: continue
                    a = np.asarray(im.convert('RGB')); m = a.reshape(-1, 3).mean(0)
                    warm = min(im.size) >= 512 and m[0] > m[1] > m[2] and m[0] - m[2] > 25      # unnamed: judge by a skin-like average
                    if (name and SKIN_NAME.search(name)) or (not name and warm):
                        ok, r = texture_ok(a); out.append((ok, '%s [embedded %s]' % (p, name or 'png %d' % k), r))
    return out

if __name__ == '__main__':
    res = scan(sys.argv[1:] or ['art/characters'])
    for ok, label, r in res:
        print('%s  cover %.2f  torso %.2f  %s' % ('PASS' if ok else 'FAIL', r['cover'], r['torso'], label))
    fails = sum(1 for ok, _, _ in res if not ok)
    print('%d checked, %d failed' % (len(res), fails))
    sys.exit(1 if fails else 0)
