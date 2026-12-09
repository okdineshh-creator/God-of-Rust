
import bpy, os, json, urllib.request
ROOT="/Users/dineshsalunke/Documents/Roblox/Soulslike"
TEX=ROOT+"/art/textures/polyhaven"
def _get(u):
    req=urllib.request.Request(u, headers={"User-Agent":"blender-asset-fetch/1.0"})
    return urllib.request.urlopen(req, timeout=60).read()
def ph_fetch(aid, res="1k"):
    d=os.path.join(TEX,aid); os.makedirs(d, exist_ok=True)
    out={}
    files=None
    for key,short in (("Diffuse","diff"),("nor_gl","nor"),("Rough","rough"),("Metal","metal"),("AO","ao")):
        p=os.path.join(d,f"{aid}_{short}_{res}.jpg")
        if not os.path.exists(p):
            if files is None: files=json.loads(_get("https://api.polyhaven.com/files/"+aid))
            if key not in files: continue
            f=files[key][res]; url=(f.get("jpg") or f.get("png"))["url"]
            open(p,"wb").write(_get(url))
        if os.path.exists(p): out[short]=p
    return out

import numpy as np
GOR_TEX=ROOT+"/art/textures/gor"
def _load(path):
    im=bpy.data.images.load(path, check_existing=False); w,h=im.size
    a=np.array(im.pixels[:],dtype=np.float32).reshape(h,w,4); bpy.data.images.remove(im); return a
def _save(a, path):
    h,w=a.shape[:2]; im=bpy.data.images.new("tmp_save", w, h, alpha=False)
    im.pixels=a.astype(np.float32).ravel(); im.filepath_raw=path; im.file_format='JPEG' if path.endswith('.jpg') else 'PNG'
    bpy.context.scene.render.image_settings.quality=92
    im.save(); bpy.data.images.remove(im)
def _lin(c): return np.where(c<=0.04045, c/12.92, ((c+0.055)/1.055)**2.4)
def _srgb(c): return np.where(c<=0.0031308, c*12.92, 1.055*np.clip(c,0,None)**(1/2.4)-0.055)
def ph_material(name, aid, res="1k", scale=1.0, tint=None, metallic=None, metal_from_rust=False):
    """PBR material. Tint is baked into a new diffuse file so the look survives FBX export to Roblox."""
    t=dict(ph_fetch(aid,res)); os.makedirs(GOR_TEX, exist_ok=True)
    if tint or metal_from_rust:
        a=_load(t["diff"])
        if metal_from_rust:
            rgb=a[...,:3]; mx=rgb.max(axis=2)+1e-4
            rust=np.clip((rgb[...,0]-rgb[...,2])/mx*2.6,0,1)
            m=np.clip(1-rust,0,1)*0.95; out=np.dstack([m,m,m,np.ones_like(m)])
            t["metal"]=GOR_TEX+f"/{name}_metal.png"; _save(out,t["metal"])
        if tint:
            a[...,:3]=np.clip(_srgb(_lin(a[...,:3])*np.array(tint,dtype=np.float32)),0,1)
            t["diff"]=GOR_TEX+f"/{name}_diff.jpg"; _save(a,t["diff"])
    m=bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes=True; nt=m.node_tree; nt.nodes.clear()
    out=nt.nodes.new("ShaderNodeOutputMaterial"); b=nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    def img(k, cs):
        n=nt.nodes.new("ShaderNodeTexImage"); n.image=bpy.data.images.load(t[k], check_existing=True); n.image.reload()
        n.image.colorspace_settings.name=cs; return n
    nt.links.new(img("diff","sRGB").outputs[0], b.inputs["Base Color"])
    if "rough" in t: nt.links.new(img("rough","Non-Color").outputs[0], b.inputs["Roughness"])
    if "metal" in t and metallic is None: nt.links.new(img("metal","Non-Color").outputs[0], b.inputs["Metallic"])
    if metallic is not None: b.inputs["Metallic"].default_value=metallic
    if "nor" in t:
        nm=nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(img("nor","Non-Color").outputs[0], nm.inputs["Color"]); nt.links.new(nm.outputs[0], b.inputs["Normal"])
    m["gor_ph"]=aid; m["gor_scale"]=scale
    m["gor_tex"]=json.dumps(t)
    return m

def tris(me): return sum(len(p.vertices)-2 for p in me.polygons)
def export_fbx(colname, path, rig=None, join_by_material=True, keep_separate=(), prefix="GOR_"):
    """Bake modifiers to copies, join by material, export selected as FBX with embedded textures. Leaves the source collection untouched."""
    D=bpy.data; col=D.collections[colname]
    tmp=D.collections.get("_export_tmp") or D.collections.new("_export_tmp")
    if tmp.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(tmp)
    for o in list(tmp.objects): D.objects.remove(o, do_unlink=True)
    dg=bpy.context.evaluated_depsgraph_get(); groups={}
    for o in col.objects:
        if o.type!='MESH': continue
        arm=[m for m in o.modifiers if m.type=='ARMATURE']
        for m in arm: m.show_viewport=False
        dg=bpy.context.evaluated_depsgraph_get()
        me=D.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        for m in arm: m.show_viewport=True
        c=D.objects.new("x_"+o.name, me); tmp.objects.link(c); c.matrix_world=o.matrix_world.copy()
        for g in o.vertex_groups: 
            if g.name not in c.vertex_groups: c.vertex_groups.new(name=g.name)
        key=o.name if (not join_by_material or o.name in keep_separate or not me.materials) else "MAT:"+me.materials[0].name
        groups.setdefault(key,[]).append((c,o.name))
    out=[]
    for key,lst in groups.items():
        objs=[c for c,_ in lst]
        if len(objs)>1:
            with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs, object=objs[0]):
                bpy.ops.object.join()
        j=objs[0]; name=prefix+(key[4:] if key.startswith("MAT:") else lst[0][1]); j.name=name; j.data.name=name
        if rig:
            j.parent=rig; md=j.modifiers.new("Armature",'ARMATURE'); md.object=rig
        out.append(j)
    for o in bpy.context.view_layer.objects: o.select_set(False)
    sel=list(out)+([rig] if rig else [])
    for o in sel: o.hide_viewport=False; o.hide_set(False); o.select_set(True)
    bpy.context.view_layer.objects.active=sel[-1]
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={'ARMATURE','MESH'}, add_leaf_bones=False, bake_anim=False, path_mode='COPY', embed_textures=True, use_mesh_modifiers=False, mesh_smooth_type='OFF')
    rep=[(o.name, tris(o.data), o.data.materials[0].name if o.data.materials else None) for o in out]
    for o in out: D.objects.remove(o, do_unlink=True)
    return rep

MODELS=ROOT+"/art/textures/polyhaven_models"
def ph_model(aid, res="1k"):
    """Download a Poly Haven (CC0) glTF model with its textures and import it. Returns the new objects."""
    d=os.path.join(MODELS,aid); os.makedirs(d, exist_ok=True)
    gl=os.path.join(d,aid+"_"+res+".gltf")
    if not os.path.exists(gl):
        files=json.loads(_get("https://api.polyhaven.com/files/"+aid))
        g=files["gltf"][res]["gltf"]
        open(gl,"wb").write(_get(g["url"]))
        for rel,inf in g.get("include",{}).items():
            fp=os.path.join(d,rel); os.makedirs(os.path.dirname(fp), exist_ok=True)
            if not os.path.exists(fp): open(fp,"wb").write(_get(inf["url"]))
    before=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=gl)
    return [o for o in bpy.data.objects if o not in before]
