"""GOR look-dev renders (EEVEE, quick): shot(path, loc, target) and sheet(path, shots) for approval previews.
exec(open('art/tools/lookdev.py').read()); sheet('/tmp/x.jpg', [((0.5,-0.9,1.72),(0,0,1.68)), ...])
"""
import bpy, os
from mathutils import Vector

def _cam():
    c = bpy.data.objects.get('LD_Cam')
    if not c:
        c = bpy.data.objects.new('LD_Cam', bpy.data.cameras.new('LD_Cam')); bpy.context.scene.collection.objects.link(c)
    return c

def lights(target=(0, 0, 1.6), power=170):
    t = Vector(target)
    for name, off, p, col in (('LD_Key', (1.2, -1.8, 0.9), power, (1.0, 0.86, 0.72)), ('LD_Fill', (-1.6, -1.2, 0.2), power * 0.25, (0.7, 0.8, 1.0)), ('LD_Rim', (-0.6, 1.8, 0.8), power * 0.8, (0.8, 0.9, 1.0))):
        o = bpy.data.objects.get(name)
        if not o:
            o = bpy.data.objects.new(name, bpy.data.lights.new(name, 'AREA')); bpy.context.scene.collection.objects.link(o)
        o.data.energy = p; o.data.color = col; o.data.size = 1.2
        o.location = t + Vector(off)
        o.rotation_euler = (t - o.location).to_track_quat('-Z', 'Y').to_euler()

def shot(path, loc, target, lens=85, res=(900, 1100), samples=32):
    sc = bpy.context.scene; c = _cam(); c.data.lens = lens
    c.location = loc; c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = c; sc.render.engine = 'BLENDER_EEVEE'
    try: sc.eevee.taa_render_samples = samples
    except Exception: pass
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'JPEG'; sc.render.image_settings.quality = 88
    sc.render.film_transparent = False
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path

def sheet(path, shots, res=(700, 880), lens=85):
    import numpy as np
    tiles = []
    for i, (loc, target) in enumerate(shots):
        p = shot(path + '.%d.jpg' % i, loc, target, lens=lens, res=res)
        im = bpy.data.images.load(p); w, h = im.size
        a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); tiles.append(a.reshape(h, w, 4)); bpy.data.images.remove(im); os.remove(p)
    a = np.concatenate(tiles, 1); h, w = a.shape[:2]
    out = bpy.data.images.new('_sheet', w, h); out.pixels.foreach_set(a.ravel())
    out.filepath_raw = path; out.file_format = 'JPEG'; out.save(); bpy.data.images.remove(out)
    return path
