"""Blender (no window): people wearing baked pieces, to judge them by eye.
blender -b --factory-startup --python prev_dress.py -- <bake folder> <out.jpg> <m|f>:<piece+piece:colour+...> ... [close=y,size]"""
import bpy, sys, os, math, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
folder, out = args[:2]; rest = args[2:]; close = [a for a in rest if a.startswith("close=")]; rest = [a for a in rest if not a.startswith("close=")]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
COL = {"linen": (.62, .56, .46), "white": (.75, .72, .66), "brown": (.16, .10, .065), "blue": (.045, .075, .14), "red": (.28, .035, .03), "green": (.07, .11, .055), "grey": (.17, .17, .165), "black": (.022, .021, .022), "tan": (.36, .25, .15), "ochre": (.40, .25, .07), "leather": (.10, .05, .025), "straw": (.55, .42, .2), "navy": (.02, .03, .075), "cream": (.6, .52, .38), "brass": (.5, .35, .12)}
FIX = {2: (.09, .045, .022), 3: (.55, .38, .14), 4: (.45, .38, .28)}
imgs = {}
def mat(name, col, pic=None, rough=.85, metal=0.0, skin=None):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; L = nt.links.new
    b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if skin:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(skin); L(t.outputs[0], b.inputs["Base Color"]); b.inputs["Subsurface Weight"].default_value = .15; b.inputs["Subsurface Radius"].default_value = (.01, .004, .002); return m
    b.inputs["Base Color"].default_value = (*col, 1)
    if pic is not None:
        h, w = pic.shape[:2]; im = bpy.data.images.new(name, w, h); im.colorspace_settings.name = "Non-Color"
        a = np.ones((h, w, 4), np.float32); a[..., 0] = pic[..., 0] / 255; a[..., 1] = pic[..., 1] / 255
        x, y = a[..., 0] * 2 - 1, a[..., 1] * 2 - 1; a[..., 2] = np.sqrt(np.clip(1 - x * x - y * y, 0, 1)) * .5 + .5; im.pixels.foreach_set(a.ravel())
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; nm = nt.nodes.new("ShaderNodeNormalMap"); L(t.outputs[0], nm.inputs["Color"]); L(nm.outputs[0], b.inputs["Normal"])
        im2 = bpy.data.images.new(name + "ao", w, h); im2.colorspace_settings.name = "Non-Color"; k = pic[..., 2] / 255; g = np.ones((h, w, 4), np.float32); g[..., :3] = (k ** 1.6)[..., None]; im2.pixels.foreach_set(g.ravel())
        t2 = nt.nodes.new("ShaderNodeTexImage"); t2.image = im2; mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs["Factor"].default_value = 1; mx.inputs[6].default_value = (*col, 1); L(t2.outputs[0], mx.inputs[7]); L(mx.outputs[2], b.inputs["Base Color"])
    return m
def add(name, v, f, uv, mats, which, x):
    me = bpy.data.meshes.new(name); me.from_pydata(np.stack([v[:, 0] + x, -v[:, 2], v[:, 1]], 1).tolist(), [], f.tolist()); u = me.uv_layers.new(); q = uv[f.ravel()].copy(); q[:, 1] = 1 - q[:, 1]; u.data.foreach_set("uv", q.ravel())
    for m in mats: me.materials.append(m)
    me.polygons.foreach_set("material_index", which); me.shade_smooth(); o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)
def eye_pic():
    if "eye" in bpy.data.images: return bpy.data.images["eye"]
    n = 256; y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1; r = np.sqrt(x * x + y * y); a = np.ones((n, n, 4), np.float32); a[..., :3] = (.75, .70, .66); a[r < .20] = (.13, .08, .04, 1); a[(r < .20) & (r > .175)] = (.03, .02, .015, 1); a[r < .085] = (.005, .005, .005, 1)
    im = bpy.data.images.new("eye", n, n); im.pixels.foreach_set(a.ravel()); return im
views = [0, 140] if not close else [0]
W = 0
for n, spec in enumerate(rest):
    sex, items = spec.split(":", 1); worn = []
    for it in items.split("+"):
        q = it.split("="); worn.append((dict(np.load("%s/%s_%s.npz" % (folder, sex, q[0]), allow_pickle=True)), (q[1].split("/") if len(q) > 1 else ["linen"])))
    hid = np.zeros(mh.BODY, bool)
    for p, _ in worn: hid |= p["covers"] if "covers" in p else False
    hairs = [w for w in worn if str(w[0]["kind"]) == "strand"]; worn = [w for w in worn if str(w[0]["kind"]) != "strand"]
    for a in views:
        x = W * .92; W += 1; c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        for part in ("head", "body"):
            p = np.load("%s/%s_%s.npz" % (folder, sex, part), allow_pickle=True); t = p["tris"]; t = t[~hid[p["weld"][t]].all(1)]
            uv = p["uv"].copy()
            if part == "head": inn = uv[:, 0] < 1.5; uv = np.where(inn[:, None], uv * [1 - .632, .822 - .145] + [.632, .145], uv - 2)
            sk = mh.MH + ("/skins/young_caucasian_male/young_lightskinned_male_diffuse.png" if sex == "m" else "/skins/young_caucasian_female/young_lightskinned_female_diffuse.png")
            add(part, p["pos"] @ R.T, t, uv, [mat("skin", None, skin=sk, rough=.5)], np.zeros(len(t), int), x)
        for e in ("eyes",):
            p = np.load("%s/%s_%s.npz" % (folder, sex, e), allow_pickle=True); m = bpy.data.materials.new("eye"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = eye_pic(); m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = .08; add("eyes", p["pos"] @ R.T, p["tris"], p["uv"], [m], np.zeros(len(p["tris"]), int), x)
        for p, _ in hairs:
            h = str(p["name"])[5:]; m = bpy.data.materials.new(h); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load("%s/hair/%s/%s_diffuse.png" % (mh.MH, h, h.replace("afro01", "afro"))); m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"]); m.node_tree.links.new(t.outputs[1], b.inputs["Alpha"]); b.inputs["Roughness"].default_value = .5
            v = p["pos"]; T3 = p["tris"]; hats = [w for w, _ in worn if "hat" in w]
            if hats: lim = hats[0]["hat"]; up = v[:, 1] - (lim[0] + (v[:, 2]) * lim[1] * 0); T3 = T3[~(up[T3] > .012).all(1)]
            add(h, v @ R.T, T3, p["uv"], [m], np.zeros(len(T3), int), x)
        for p, cols in worn:
            over = np.zeros(mh.BODY, bool)  # what outer layers hide of this one
            for q, _ in worn:
                if int(q["layer"]) > int(p["layer"]) and "covers" in q: over |= q["covers"]
            keep = ~over[p["ref"][p["tris"]]].all((1, 2)) if "ref" in p else np.ones(len(p["tris"]), bool); T3 = p["tris"][keep]
            pic = p["pic"] if "pic" in p else None; sl = p["slot"][T3[:, 0]] if "slot" in p else np.zeros(len(T3), int)
            nm = str(p["name"]); ms = [mat(nm + str(k), COL.get(cols[min(k, len(cols) - 1)], (.4, .4, .4)) if k < 2 else FIX[k], pic if k < 3 else None, .9 if k < 2 else (.55 if k == 2 else .35), 1.0 if k == 3 else 0) for k in range(5)]
            add(nm, p["pos"] @ R.T, T3, p["uv"], ms, sl, x)
cy, size = (.9, max(W * .92, 1.95)) if not close else (float(close[0][6:].split(",")[0]), float(close[0].split(",")[1]))
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.lens = 85
wide = W * .92; aspect = min(max(wide / 1.95, .8), 2.6) if not close else max(1.0, wide / size * .6)
dist = (wide if not close else size * aspect) / .42 * 1.02; cam.location = ((W - 1) * .46, -dist, cy + .12); cam.rotation_euler = (Vector(((W - 1) * .46, 0, cy)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sun = bpy.data.lights.new("s", "SUN"); sun.energy = 3.2; sun.angle = .05; o = bpy.data.objects.new("s", sun); o.rotation_euler = (math.radians(52), 0, math.radians(38)); sc.collection.objects.link(o)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.42, .5, .6, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .75
sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 16; sc.eevee.use_raytracing = False
sc.render.resolution_x = 1600; sc.render.resolution_y = int(1600 / aspect); sc.render.filepath = out; sc.render.image_settings.file_format = "JPEG"; sc.view_settings.view_transform = "AgX"
bpy.ops.render.render(write_still=True)
