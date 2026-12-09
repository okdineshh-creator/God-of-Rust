"""GOR animation previews (Blender): contact strips for checking poses, and a rendered motion preview movie.
These are Blender renders for judging MOTION only. They are not in-engine footage and must never be shown as such.

    exec(open('art/tools/anim_preview.py').read())
    strip('/tmp/s.jpg', [0, 4, 8, 12], cam=((3.2, -0.2, 1.3), (0, 0, 1.0)))            # one tile per frame
    views('/tmp/v.jpg', 8)                                                              # front / side / three-quarter of one frame
    movie('/tmp/m.mp4', 0, 120, shots=[(0, ((3, 0, 1.4), (0, 0, 1.0)), 50)], fps=30)    # shots: (first frame, (cam, target), lens)
"""
import bpy, os, subprocess
import numpy as np
from mathutils import Vector

def _cam(loc, target, lens=50):
    c = bpy.data.objects.get('PV_Cam')
    if not c:
        c = bpy.data.objects.new('PV_Cam', bpy.data.cameras.new('PV_Cam')); bpy.context.scene.collection.objects.link(c)
    c.data.lens = lens; c.location = loc
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = c
    return c

def stage(size=14):
    """Plain floor and three lights so silhouettes read."""
    D = bpy.data
    if 'PV_Floor' not in D.objects:
        me = D.meshes.new('PV_Floor'); s = size
        me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
        o = D.objects.new('PV_Floor', me); bpy.context.scene.collection.objects.link(o)
        m = D.materials.new('PV_Floor'); m.diffuse_color = (0.16, 0.17, 0.16, 1); m.use_nodes = True
        m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.13, 0.14, 0.13, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.9
        me.materials.append(m)
    for name, loc, p, col in (('PV_Key', (3.5, -3.5, 4.5), 900, (1.0, 0.9, 0.78)), ('PV_Fill', (-4, -2, 2.5), 250, (0.7, 0.8, 1.0)), ('PV_Rim', (-1.5, 4.5, 3.5), 700, (0.85, 0.92, 1.0))):
        o = D.objects.get(name)
        if not o:
            o = D.objects.new(name, D.lights.new(name, 'AREA')); bpy.context.scene.collection.objects.link(o)
        o.data.energy = p; o.data.color = col; o.data.size = 3; o.location = loc
        o.rotation_euler = (Vector((0, 0, 1.0)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    for n in ('LD_Key', 'LD_Fill', 'LD_Rim'):
        o = D.objects.get(n)
        if o: o.hide_render = True
    w = bpy.context.scene.world or D.worlds.new('PV_World'); bpy.context.scene.world = w
    w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (0.045, 0.05, 0.06, 1)

def _render(path, res, samples=16):
    sc = bpy.context.scene; sc.render.engine = 'BLENDER_EEVEE'
    try: sc.eevee.taa_render_samples = samples
    except Exception: pass
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'JPEG'; sc.render.image_settings.quality = 85
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)

def _load(p):
    im = bpy.data.images.load(p); w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); os.remove(p)
    return a.reshape(h, w, 4)

def _save(path, a):
    h, w = a.shape[:2]; out = bpy.data.images.new('_pv', w, h); out.pixels.foreach_set(a.ravel())
    out.filepath_raw = path; out.file_format = 'JPEG'; out.save(); bpy.data.images.remove(out)

def strip(path, frames, cam=((3.4, -0.3, 1.3), (0, -0.2, 1.0)), lens=45, res=(420, 520), rows=1):
    _cam(cam[0], cam[1], lens); tiles = []
    for f in frames:
        bpy.context.scene.frame_set(int(f)); p = '%s.%d.jpg' % (path, f); _render(p, res, 8); tiles.append(_load(p))
    n = len(tiles); per = (n + rows - 1) // rows
    while len(tiles) < per * rows: tiles.append(np.zeros_like(tiles[0]))
    a = np.concatenate([np.concatenate(tiles[r * per:(r + 1) * per], 1) for r in reversed(range(rows))], 0)
    _save(path, a); return path

def views(path, frame, centre=(0, 0, 1.0), dist=3.6, res=(460, 560), lens=45):
    bpy.context.scene.frame_set(int(frame)); c = Vector(centre); tiles = []
    for i, off in enumerate(((0, -dist, 0.3), (dist, 0, 0.3), (dist * 0.7, -dist * 0.7, 0.5), (0, 0.01, dist * 1.3))):
        _cam(c + Vector(off), c, lens); p = '%s.%d.jpg' % (path, i); _render(p, res, 8); tiles.append(_load(p))
    _save(path, np.concatenate(tiles, 1)); return path

def movie(path, f0, f1, shots, fps=30, res=(1280, 720), samples=16, label=True, encode=True, first=0):
    """Renders f0..f1 into <path>_frames (frame numbers are absolute, so long clips can be rendered in several calls with encode=False), then encodes."""
    sc = bpy.context.scene; d = path + '_frames'; os.makedirs(d, exist_ok=True)
    shots = sorted(shots)
    for f in range(int(f0), int(f1) + 1):
        cur = [s for s in shots if s[0] <= f][-1]
        nxt = [s for s in shots if s[0] > f]
        lens = cur[2]
        if callable(cur[1]): l0, t0 = cur[1](f)
        else: l0, t0 = cur[1]
        if len(cur) > 3 and not callable(cur[1]):                                        # (f, (cam, target), lens, (cam_end, target_end)): linear move until the next shot
            end = (nxt[0][0] - 1) if nxt else f1; u = (f - cur[0]) / max(1, end - cur[0]); u = u * u * (3 - 2 * u)
            l0 = Vector(l0).lerp(Vector(cur[3][0]), u); t0 = Vector(t0).lerp(Vector(cur[3][1]), u)
        _cam(l0, t0, lens); sc.frame_set(f); _render(os.path.join(d, 'f_%05d.jpg' % f), res, samples)
    if not encode: return d
    ff = '/opt/homebrew/bin/ffmpeg'
    vf = "drawtext=text='Blender motion preview, not in-engine':fontcolor=white@0.55:fontsize=20:x=20:y=h-36" if label else 'null'
    r = subprocess.run([ff, '-y', '-framerate', str(fps), '-start_number', str(first), '-i', os.path.join(d, 'f_%05d.jpg'), '-vf', vf, '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', path], capture_output=True, text=True)
    if r.returncode != 0:      # ffmpeg without drawtext support: write the movie without the burned-in label
        r = subprocess.run([ff, '-y', '-framerate', str(fps), '-start_number', str(first), '-i', os.path.join(d, 'f_%05d.jpg'), '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', path], capture_output=True, text=True)
    return path, r.returncode, r.stderr[-300:]
