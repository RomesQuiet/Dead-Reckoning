"""Blender (no window): Poly Haven models (CC0, polyhaven.com) -> the game's props: assets/models/props/<name>.glb (shape only)
+ assets/textures/props/<source>_{d,n,r}.webp (colour, normal, occlusion/roughness/metal). What becomes what: list.json.
blender -b --factory-startup --python convert.py -- <poly haven models folder> <repo> [name ...]"""
import bpy, sys, os, glob, json, re, math, numpy as np
import OpenImageIO as oiio
from mathutils import Matrix, Vector
src, repo, only = sys.argv[sys.argv.index("--") + 1], sys.argv[sys.argv.index("--") + 2], sys.argv[sys.argv.index("--") + 3:]
here = os.path.dirname(os.path.abspath(__file__)); L = json.load(open(os.path.join(here, "list.json")))
mdir, tdir = os.path.join(repo, "assets/models/props"), os.path.join(repo, "assets/textures/props"); os.makedirs(mdir, exist_ok=True); os.makedirs(tdir, exist_ok=True)
info_file = os.path.join(repo, "data/props.json"); info = json.load(open(info_file)) if os.path.exists(info_file) else {}


def picture(path, out, px, normal=False):
    b = oiio.ImageBuf(path); s = b.spec(); w, h = (px, px * s.height // s.width) if s.width >= s.height else (px * s.width // s.height, px)
    r = oiio.ImageBufAlgo.resize(b, roi=oiio.ROI(0, w, 0, h, 0, 1, 0, min(s.nchannels, 3)))
    if r.spec().nchannels == 1: r = oiio.ImageBufAlgo.channels(r, (0, 0, 0))
    r.specmod().attribute("Compression", "webp:%d" % (92 if normal else 86)); r.set_write_format(oiio.UINT8); r.write(out)


for name, q in L.items():
    if name.startswith("_") or only and name not in only: continue
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    folder = os.path.join(src, q["from"]); bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(folder, "*.gltf"))[0])
    keep = re.compile(q.get("keep", ".*")); obs = []
    for o in list(sc.objects):
        if o.type == "MESH" and keep.search(o.name) and o.name != "Icosphere" and not re.search(q.get("drop", "^$"), o.name): obs.append(o)
    for o in obs:
        m = o.matrix_world.copy(); o.parent = None; o.matrix_world = m
    for o in list(sc.objects):
        if o not in obs: bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.data = o.data.copy()
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # surfaces nobody wants (glass, flames)
    bad = [i for i, s in enumerate(o.material_slots) if s.material and re.search(q.get("without", "glass|flame"), s.material.name)]
    import bmesh
    bm = bmesh.new(); bm.from_mesh(o.data)
    if bad: bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in bad], context="FACES")
    # glTF cuts points apart along seams: weld them again so the slimming keeps the surface whole
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bm.to_mesh(o.data); bm.free()
    me = o.data; tris = sum(len(p.vertices) - 2 for p in me.polygons); want = q.get("tris", 2000)
    if tris > want:
        d = o.modifiers.new("d", "DECIMATE"); d.ratio = want / tris; d.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier="d")
    me = o.data
    if me.has_custom_normals:
        with bpy.context.temp_override(object=o, active_object=o): bpy.ops.mesh.customdata_custom_splitnormals_clear()
    me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(q.get("smooth", 48)))
    # one origin: standing on the ground in its middle, or the grip of something held
    v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3); M = Matrix.Identity(4)
    for ax, deg in q.get("turn", []): M = Matrix.Rotation(math.radians(deg), 4, ax) @ M
    M = Matrix.Scale(q.get("scale", 1.0), 4) @ M; o.data.transform(M); me.vertices.foreach_get("co", v.ravel()) if False else None
    v = np.array([list(p.co) for p in me.vertices]); lo, hi = v.min(0), v.max(0); mid = (lo + hi) / 2
    at = [mid[0], mid[1], lo[2]] if "grip" not in q else [mid[0], mid[1], lo[2] + q["grip"]]
    if q.get("grip_axis") is not None:  # the middle of the handle, not of the whole thing
        near = v[np.abs(v[:, 2] - at[2]) < .05]; at[0], at[1] = near[:, 0].mean(), near[:, 1].mean()
    o.data.transform(Matrix.Translation(-Vector(at))); v -= at; lo, hi = v.min(0), v.max(0)
    if q.get("sink"): o.data.transform(Matrix.Translation((0, 0, -q["sink"])))
    # which picture each surface wears
    pics = []
    for k, s in enumerate(o.material_slots):
        used = any(p.material_index == k for p in me.polygons)
        if not used or not s.material: continue
        mat = s.material; pics.append(re.sub(r"\.\d+$", "", mat.name)); mat.name = pics[-1]
    o.name = name; o.data.name = name
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(mdir, name + ".glb"), use_selection=True, export_image_format="NONE", export_yup=True, export_tangents=False, export_animations=False)
    tex = {}
    for f in glob.glob(os.path.join(folder, "textures", "*")):
        b = os.path.basename(f); k = re.match(r"(.*)_(diff|nor_gl|arm|col|rough|alpha|metal|ao)_\d+k\.", b)
        if k: tex.setdefault(k.group(1), {})[k.group(2)] = f
    sheets = {}
    for p in pics or [q["from"]]:
        key = p if p in tex else (q["from"] if q["from"] in tex else (list(tex)[0] if tex else None))
        if key is None: print("NO PICTURES", name, p, list(tex)); continue
        t = tex[key]; sheets[p] = key; px = q.get("px", 1024)
        for kind, short in (("diff", "d"), ("nor_gl", "n"), ("arm", "r")):
            out = os.path.join(tdir, key + "_" + short + ".webp")
            if kind in t and (not os.path.exists(out) or only): picture(t[kind], out, px if short != "r" else px // 2, short == "n")
            elif kind == "arm" and "rough" in t:  # no occlusion or metal in this one: only how rough it is
                if not os.path.exists(out) or only:
                    g = oiio.ImageBuf(t["rough"]); w = g.spec().width; k2 = max(1, px // 2); g = oiio.ImageBufAlgo.resize(oiio.ImageBufAlgo.channels(g, (0,)), roi=oiio.ROI(0, k2, 0, k2 * g.spec().height // w, 0, 1, 0, 1))
                    r = oiio.ImageBufAlgo.channels(g, (1.0, 0, 0.0), newchannelnames=("R", "G", "B")); r.specmod().attribute("Compression", "webp:86"); r.set_write_format(oiio.UINT8); r.write(out)
            elif kind not in t: print("MISSING", name, key, kind, list(t))
    size = [round(float(x), 3) for x in (hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1])]
    info[name] = {"size": size, "pictures": sheets, **({"solid": q["solid"]} if "solid" in q else {})}
    print("PROP", name, len(me.polygons), "size", size, sheets)
    json.dump(dict(sorted(info.items())), open(info_file, "w", newline="\n"), indent=1)
