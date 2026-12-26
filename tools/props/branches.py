"""Blender (no window): pictures of real branches (Poly Haven trees, CC0) for the leaf cards of src/view/tree_maker.gd.
leaves_broad.png / leaves_small.png = 2 x 2 branches, each growing up from the middle of its cell's lower edge;
leaves_needle.png = three fir branches in rows, base on the right, pointing left; tufts.png / wildflowers.png = 4 x 2 clumps
of grass (0.6 x 0.45 m each) and of flowering plants (0.42 m), standing on their cell's lower edge.
blender -b --factory-startup --python branches.py -- <poly haven models> <repo> <broad|small|needle|tufts|wildflowers>"""
import bpy, sys, os, glob, math, numpy as np
from mathutils import Vector, Matrix
src, repo, what = sys.argv[sys.argv.index("--") + 1:][:3]
tmp = os.path.join(src, "..", "branch"); os.makedirs(tmp, exist_ok=True)


def scene(model, keep=None):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(src, model, "*.gltf"))[0])
    obs = []
    for o in list(sc.objects):
        if o.type == "MESH" and (keep is None or o.name.startswith(keep)): obs.append(o)
        else: o.hide_render = True
    for m in bpy.data.materials:  # flat colour: the game lights it
        if not m.use_nodes: continue
        nt = m.node_tree; b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None); out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        if b is None: continue
        e = nt.nodes.new("ShaderNodeEmission"); l = b.inputs["Base Color"].links
        if l: nt.links.new(l[0].from_socket, e.inputs[0])
        nt.links.new(e.outputs[0], out.inputs[0])
    sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 24; sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
    return sc, obs


def shoot(sc, centre, up, look, wide, high, px, out):
    """An orthographic picture: `up` points up in it, seen along `look`; its lower edge's middle is `centre`."""
    up = up.normalized(); right = look.cross(up).normalized(); back = right.cross(up).normalized()
    cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = max(wide, high); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
    M = Matrix((right, up, back)).transposed().to_4x4(); M.translation = centre + up * high / 2 + back * 6; co.matrix_world = M; cam.clip_end = 20; cam.clip_start = .01
    sc.render.resolution_x = px; sc.render.resolution_y = int(px * high / wide); sc.render.filepath = out; bpy.ops.render.render(write_still=True); bpy.data.objects.remove(co)


def crop(o, root, dirn, reach, spread, without=()):
    """Only the fan that opens from `root` toward `dirn` (spread = half its angle), and none of the materials named."""
    import bmesh
    n = len(o.data.vertices); v = np.empty(n * 3, np.float32); o.data.vertices.foreach_get("co", v); M = np.array(o.matrix_world); w = v.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    q = w - np.array(root); along = q @ np.array(dirn); off = np.linalg.norm(q - along[:, None] * np.array(dirn), axis=1); wob = .12 * np.sin(np.arctan2(q[:, 2], q[:, 0]) * 5 + along * 7)
    far = (along < -.02) | (along > reach) | (off > .05 + along * math.tan(spread) * (1 + wob)) | (off > reach * .52 * (1 + wob)); bm = bmesh.new(); bm.from_mesh(o.data)
    bad = [i for i, m in enumerate(o.material_slots) if m.material and any(m.material.name.split(".")[0] == x for x in without)]
    if bad: bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in bad], context="FACES_ONLY")
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.nonzero(far)[0]], context="VERTS"); me = o.data.copy(); bm.to_mesh(me); bm.free(); return me


def points(o):
    v = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get("co", v); M = np.array(o.matrix_world); return v.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]


import OpenImageIO as oiio
def sheet(files, cols, cell, out, turn=False):
    rows = -(-len(files) // cols); W, H = cell; im = np.zeros((rows * H, cols * W, 4), np.float32)
    for i, f in enumerate(files):
        b = oiio.ImageBuf(f); s = b.spec(); a = b.get_pixels(oiio.FLOAT).reshape(s.height, s.width, -1)[..., :4]; al = a[..., 3:4]; a = np.concatenate([a[..., :3] / np.maximum(al, 1e-4) * (al > .004), al], -1)
        if turn: a = np.rot90(a, 1)  # (grew up: now it points left)
        p = oiio.ImageBuf(oiio.ImageSpec(a.shape[1], a.shape[0], 4, oiio.FLOAT)); q = np.concatenate([a[..., :3] * a[..., 3:4], a[..., 3:4]], -1); p.set_pixels(oiio.ROI(), np.ascontiguousarray(q))
        r = oiio.ImageBufAlgo.resize(p, roi=oiio.ROI(0, W, 0, H, 0, 1, 0, 4)).get_pixels(oiio.FLOAT); y, x = divmod(i, cols); al = np.clip(r[..., 3:4], 0, 1)
        im[y * H:(y + 1) * H, x * W:(x + 1) * W] = np.concatenate([np.clip(r[..., :3] / np.maximum(al, 1e-4), 0, 1) * (al > .01), al], -1)
    # colour under the empty places (no dark rims in the distance)
    al = im[..., 3:4]; mean = (im[..., :3] * al).sum((0, 1)) / al.sum(); im[..., :3] = np.where(al > .02, im[..., :3], mean)
    sp = oiio.ImageSpec(im.shape[1], im.shape[0], 4, oiio.UINT8); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(im)); assert b.write(out), b.geterror(); print(out, im.shape, "cover %.2f" % (al > .45).mean())


def behead(o):
    """The seed heads of the free grass are fuzz on black, and their cut-out picture is not in the pack: those pieces go."""
    me = o.data; mat = next(m for m in me.materials if m); img = next(n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image and "diff" in n.image.name.lower())
    w, h = img.size; px = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(px); px = px.reshape(h, w, 4)[..., :3].mean(-1)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    par = list(range(len(me.vertices)))
    def find(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    for p in me.polygons:
        r = find(p.vertices[0])
        for v in p.vertices[1:]: par[find(v)] = r
    tot = {}
    for p in me.polygons:
        q = uv[list(p.loop_indices)]; c = q.mean(0); s = np.concatenate([[c], (q + c) / 2, q * .8 + c * .2]) % 1.0
        dark = (px[(s[:, 1] * (h - 1)).astype(int), (s[:, 0] * (w - 1)).astype(int)] < .055).mean(); t = tot.setdefault(find(p.vertices[0]), [0., 0.]); t[0] += p.area * dark; t[1] += p.area
    bad = {k for k, t in tot.items() if t[0] > .45 * t[1]}
    if not bad: return
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[v for v in bm.verts if find(v.index) in bad], context="VERTS"); bm.to_mesh(me); bm.free(); print("beheaded", o.name, len(bad), "of", len(tot))


def even(path, cells, target=.10, how=.7):
    """Every cell of a sheet about as bright as the others (they stand side by side in one field)."""
    b = oiio.ImageBuf(path); a = b.get_pixels(oiio.FLOAT); H, W = a.shape[:2]; cx, cy = cells
    for k in range(cx * cy):
        s = np.s_[k // cx * H // cy:(k // cx + 1) * H // cy, k % cx * W // cx:(k % cx + 1) * W // cx]; q = a[s]; al = q[..., 3] > .45; l = np.where(q[..., :3] <= .04045, q[..., :3] / 12.92, ((q[..., :3] + .055) / 1.055) ** 2.4)
        m = (l[al] @ np.array([.2126, .7152, .0722])).mean(); l = np.clip(l * (target / m) ** how, 0, 1); a[s][..., :3] = np.where(l <= .0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - .055)
    o = oiio.ImageBuf(b.spec()); o.set_pixels(oiio.ROI(), np.ascontiguousarray(a)); o.write(path)


def bed(models):
    """Several models at once, all hidden: their pieces are planted cell by cell."""
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    for m in models: bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(src, m, "*.gltf"))[0])
    have = {}
    for o in list(sc.objects):
        o.hide_render = True
        if o.type == "MESH":
            have[o.name] = o
            if o.name.startswith("grass_"): behead(o)
    for m in bpy.data.materials:
        nt = m.node_tree; b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None) if nt else None
        if b is None: continue
        e = nt.nodes.new("ShaderNodeEmission"); l = b.inputs["Base Color"].links; out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"); a = b.inputs["Alpha"].links
        if l: nt.links.new(l[0].from_socket, e.inputs[0])
        if a:  # leaves cut out by their picture
            t = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader"); nt.links.new(a[0].from_socket, mix.inputs[0]); nt.links.new(t.outputs[0], mix.inputs[1]); nt.links.new(e.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs[0])
        elif l:  # (some pictures have no cover of their own: what is black in them is empty)
            t = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader"); bw = nt.nodes.new("ShaderNodeRGBToBW"); c = nt.nodes.new("ShaderNodeMath"); c.operation = "GREATER_THAN"; c.inputs[1].default_value = .05 if m.name.startswith("grass_medium_02") else .016
            nt.links.new(l[0].from_socket, bw.inputs[0]); nt.links.new(bw.outputs[0], c.inputs[0]); nt.links.new(c.outputs[0], mix.inputs[0]); nt.links.new(t.outputs[0], mix.inputs[1]); nt.links.new(e.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs[0])
        else: nt.links.new(e.outputs[0], out.inputs[0])
    sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 24; sc.render.film_transparent = True; sc.view_settings.view_transform = "Standard"; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"
    return sc, have


def plant(sc, have, rows, room=0.):
    """rows = (piece name starts with, across, deep, turn, size)."""
    out = []
    for start, x, y, yaw, k in rows:
        o = next(v for n, v in have.items() if n.startswith(start)); p = points(o); lo = p.min(0); mid = p[p[:, 2] < lo[2] + .03].mean(0); q = bpy.data.objects.new("p", o.data); sc.collection.objects.link(q)
        if room:  # nothing may reach over the edge of its cell: it would be cut off straight there
            r = (p - mid)[:, :2] @ np.array([math.cos(yaw), -math.sin(yaw)]) * k; f = min(1., 1.9 * room / (r.max() - r.min())); k *= f; r = r * f; x = min(max(x, -room - r.min()), room - r.max())
        q.matrix_world = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(k, 4) @ Matrix.Translation((-mid[0], -mid[1], -lo[2] - .004)) @ o.matrix_world; out.append(q)
    return out


baked = os.path.join(repo, "assets/textures/baked"); files = []
if what == "tufts":
    sc, have = bed(["grass_medium_01", "grass_medium_02", "weed_plant_02"]); A, B = "grass_medium_01_", "grass_medium_02_"; rng = np.random.default_rng(4)
    KIT = [[A + "large_a", A + "mid_a", A + "small_a"], [A + "large_b", A + "mid_b", B + "b"], [B + "e", B + "d", B + "c"], [B + "d", B + "e", A + "mid_a"], [A + "large_c", A + "mid_c", A + "mid_a"], [B + "c", B + "b", B + "e"], [A + "large_a", "weed_plant_02_a", A + "mid_b", "weed_plant_02_b"], [B + "e", A + "large_b", B + "d", A + "mid_b"]]
    for k, kit in enumerate(KIT):
        rows = [(kit[i % len(kit)], (i / 10 - .45) * .44 + rng.uniform(-.02, .02), rng.uniform(-.10, .10), rng.uniform(0, 6.28), rng.uniform(1.0, 1.35) * (1.0 if kit[i % len(kit)].startswith(B) else 1.75)) for i in range(11)]
        obs = plant(sc, have, rows, .292); f = os.path.join(tmp, "tuft%d.png" % k); shoot(sc, Vector((0, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0)), .60, .45, 1024, f); files.append(f)
        for o in obs: bpy.data.objects.remove(o)
    sheet(files, 4, (512, 384), os.path.join(baked, "tufts.png")); even(os.path.join(baked, "tufts.png"), (4, 2))
elif what == "wildflowers":
    sc, have = bed(["flower_empodium", "flower_gazania", "flower_ursinia", "celandine_01", "dandelion_01", "periwinkle_plant", "shrub_03", "calathea_orbifolia_01", "anthurium_botany_01"])
    KIT = [[("flower_empodium_a", -.07, 0, 0, 1.25), ("flower_empodium_c", .08, .03, 2, 1.25)], [("flower_gazania_h", -.05, 0, .4, 1.3), ("flower_gazania_g", .09, .02, 2, 1.2)], [("flower_ursinia_a", 0, 0, .3, 1.0), ("flower_ursinia_b", .06, -.05, 2, 1.2)], [("dandelion_01_a", -.06, 0, 0, 1.35), ("dandelion_01_b", .09, .02, 1, 1.35)],
           [("periwinkle_plant_01", -.02, 0, 0, .98), ("periwinkle_plant_05", .12, 0, 1, 1.0)], [("shrub_03_a", -.08, 0, 0, 1.0), ("shrub_03_b", .02, .02, 1, 1.0), ("shrub_03_c", .10, 0, 2, 1.05)], [("calathea_orbifolia_01_a", -.02, 0, .5, .62), ("calathea_orbifolia_01_d", .13, -.02, 2, .8)], [("anthurium_botany_01_b", 0, 0, .5, .52)]]
    for k, rows in enumerate(KIT):
        obs = plant(sc, have, rows); f = os.path.join(tmp, "flower%d.png" % k); shoot(sc, Vector((0, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0)), .42, .42, 1024, f); files.append(f)
        for o in obs: bpy.data.objects.remove(o)
    sheet(files, 4, (512, 512), os.path.join(baked, "wildflowers.png"))
elif what == "small":
    for k, name in enumerate(("searsia_lucida_a", "searsia_lucida_b", "searsia_lucida_c", "searsia_lucida_d")):
        sc, obs = scene("searsia_lucida", name); p = points(obs[0]); lo, hi = p.min(0), p.max(0); size = max(hi[2] - lo[2], hi[0] - lo[0], .1) * 1.02; f = os.path.join(tmp, "small%d.png" % k)
        root = p[p[:, 2] < lo[2] + .08].mean(0); shoot(sc, Vector((root[0], root[1], lo[2])), Vector((0, 0, 1)), Vector((0, 1, 0)), size, size, 1024, f); files.append(f)
    sheet(files, 2, (512, 512), os.path.join(baked, "leaves_small.png"))
elif what == "broad":
    sc, obs = scene("island_tree_02"); o = obs[0]; p = points(o); whole = o.data; mid = Vector((p[:, 0].mean(), p[:, 1].mean(), p[:, 2].min() + (p[:, 2].max() - p[:, 2].min()) * .52)); d = p - np.array(mid)
    for k, (yaw, up) in enumerate(((3.3, .45), (5.3, .85), (4.4, .70), (1.2, 1.0))):
        dirn = np.array([math.cos(yaw) * math.cos(up), math.sin(yaw) * math.cos(up), math.sin(up)]); along = d @ dirn; off = np.linalg.norm(d - along[:, None] * dirn, axis=1); reach = np.percentile(along[off < .45], 99.7)
        size = 1.55; root = np.array(mid) + dirn * (reach - size * .97); o.data = crop(o, root, dirn, size * .99, .62, ("island_tree_02",)); f = os.path.join(tmp, "broad%d.png" % k); D = Vector(dirn); side = D.cross(Vector((0, 0, 1))).normalized()
        shoot(sc, Vector(root), D, side.cross(D).normalized() * -1, size, size, 1024, f); o.data = whole; files.append(f)
    sheet(files, 2, (512, 512), os.path.join(baked, "leaves_broad.png"))
else:
    for k, (name, z, yaw) in enumerate((("fir_sapling_a", .42, 5.4), ("fir_sapling_a", .38, 2.4), ("fir_sapling_b", .34, 4.1))):
        sc, obs = scene("fir_sapling", name); o = obs[0]; p = points(o); lo, hi = p.min(0), p.max(0); axis = p[(p[:, 2] < lo[2] + .05)].mean(0); h = lo[2] + (hi[2] - lo[2]) * z; q = p[np.abs(p[:, 2] - h) < .13] - [axis[0], axis[1], h]
        a = np.arctan2(q[:, 1], q[:, 0]); r = np.hypot(q[:, 0], q[:, 1]); bins = [(r[np.abs((a - b + math.pi) % (2 * math.pi) - math.pi) < .22].max(initial=0), b) for b in np.linspace(yaw - 1, yaw + 1, 21)]; reach, b = max(bins)
        tip = q[(np.abs((a - b + math.pi) % (2 * math.pi) - math.pi) < .22) & (r > reach * .9)].mean(0); root = np.array([axis[0], axis[1], h]) + np.array([tip[0], tip[1], 0]) * .06; dirn = tip / np.linalg.norm(tip); L = reach * 1.03
        me = o.data; v = p - root; along = v @ dirn; off = np.linalg.norm(v - along[:, None] * dirn, axis=1)
        o.data = crop(o, root, dirn, L * 1.01, .40); f = os.path.join(tmp, "needle%d.png" % k); D = Vector(dirn); shoot(sc, Vector(root), D, Vector((0, 0, -1)), L / 1.0, L, 1024, f); files.append(f)
    sheet(files, 1, (1024, 1024), os.path.join(tmp, "needles_big.png"), turn=True)
    b = oiio.ImageBuf(os.path.join(tmp, "needles_big.png")); a = b.get_pixels(oiio.FLOAT); rows = []
    for k in range(3):  # each cut to its own height, then 3 : 1
        c = a[k * 1024:(k + 1) * 1024]; ys = np.nonzero((c[..., 3] > .4).sum(1) > 6)[0]; m = (ys.min() + ys.max()) // 2; half = min(max((ys.max() - ys.min()) // 2 + 6, 170), 511); c = c[max(m - half, 0):m + half]; rows.append(c); print("row", k, c.shape)
    H = 341; im = np.zeros((1024, 1024, 4), np.float32)
    for k, c in enumerate(rows):
        p = oiio.ImageBuf(oiio.ImageSpec(c.shape[1], c.shape[0], 4, oiio.FLOAT)); q = np.concatenate([c[..., :3] * c[..., 3:4], c[..., 3:4]], -1); p.set_pixels(oiio.ROI(), np.ascontiguousarray(q)); r = oiio.ImageBufAlgo.resize(p, roi=oiio.ROI(0, 1024, 0, H, 0, 1, 0, 4)).get_pixels(oiio.FLOAT); al = np.clip(r[..., 3:4], 0, 1); im[k * H:(k + 1) * H] = np.concatenate([np.clip(r[..., :3] / np.maximum(al, 1e-4), 0, 1), al], -1)
    al = im[..., 3:4]; mean = (im[..., :3] * al).sum((0, 1)) / al.sum(); im[..., :3] = np.where(al > .02, im[..., :3], mean); sp = oiio.ImageSpec(1024, 1024, 4, oiio.UINT8); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(im)); assert b.write(os.path.join(baked, "leaves_needle.png")); print("needles", [round(c.shape[1] / c.shape[0], 2) for c in rows])
