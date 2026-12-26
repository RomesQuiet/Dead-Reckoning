"""Blender (no window): a picture sheet of converted clips on the MakeHuman body, to check them by eye.
blender -b --factory-startup --python prev_motion.py -- <npz folder> <out.jpg> <frames a clip> name name ..."""
import bpy, sys, os, math, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, quat
folder, out, per, names = sys.argv[sys.argv.index("--") + 1], sys.argv[sys.argv.index("--") + 2], int(sys.argv[sys.argv.index("--") + 3]), sys.argv[sys.argv.index("--") + 4:]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
b = mh.base()
faces = [f for f, g in zip(b.faces, b.groups) if g == "body"]
mat = bpy.data.materials.new("m"); mat.diffuse_color = (.75, .6, .5, 1)
people = {}
for s in ("male", "female"):
    v = mh.human(s, age=.55); w = mh.weights("game_engine", mh.BODY); g = mh.joint(v, "joint-ground")[1]
    W = np.zeros((mh.BODY, len(rig.NAMES)))
    for k, a in w.items():
        W[:, rig.INDEX[{"head": "Head", "Root": "root"}.get(k, k)]] = a
    people[s] = ((v[:mh.BODY] - [0, g, 0]) * mh.SCALE, W, rig.joints(v))
cols = max(1, int(math.ceil(12 / per)))
for n, name in enumerate(names):
    d = np.load(os.path.join(folder, name + ".npz")); info = json.loads(str(d["info"])); L, p, yaw = d["L"], d["p"], d["yaw"]
    V, W, J = people["female" if name.startswith("f_") else "male"]
    legs = (J[rig.INDEX["thigh_l"]][1] - J[rig.INDEX["foot_l"]][1]) / (people["male"][2][rig.INDEX["thigh_l"]][1] - people["male"][2][rig.INDEX["foot_l"]][1])
    for k in range(per):
        f = int(round(k * (len(L) - 1) / max(per - (0 if info["loop"] else 1), 1)))
        G = np.zeros((len(rig.NAMES), 3, 3)); P = np.zeros((len(rig.NAMES), 3))
        for i in range(len(rig.NAMES)):
            a = rig.PARENT[i]; R = quat.mat(L[f][i]) if i < rig.ANIMATED else np.eye(3)
            if a < 0:
                G[i] = quat.mat(quat.yaw(yaw[f])); P[i] = J[i]
            else:
                off = J[i] - J[a] + (p[f] * legs if i == 1 else 0)
                G[i] = G[a] @ R; P[i] = P[a] + G[a] @ off
        M = np.einsum("vb,bij->vij", W, G); T = W @ (P - np.einsum("bij,bj->bi", G, J))
        q = np.einsum("vij,vj->vi", M, V) + T
        x = (n % cols) * per * 1.05 + k * 1.0; z = -(n // cols) * 2.1
        me = bpy.data.meshes.new(name); me.from_pydata(np.stack([q[:, 0] + x, -q[:, 2], q[:, 1] + z], 1).tolist(), [], faces); me.shade_smooth(); me.materials.append(mat)
        o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)
    t = bpy.data.curves.new("t", "FONT"); t.body = name; t.size = .16; o = bpy.data.objects.new("t", t); o.location = ((n % cols) * per * 1.05 - .4, -.6, z - .12); o.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(o)
rows = math.ceil(len(names) / cols); wide = cols * per * 1.05; high = rows * 2.1
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = max(wide, high); cam.location = (wide / 2 - .55 - 6, -11, -(rows - 1) * 1.05 + .95 + 2.0)
from mathutils import Vector
cam.rotation_euler = (Vector((wide / 2 - .55, 0, -(rows - 1) * 1.05 + .92)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.render.engine = "BLENDER_WORKBENCH"; sc.display.shading.light = "STUDIO"; sc.display.shading.show_cavity = True; sc.display.shading.color_type = "MATERIAL"
s = 1700 / max(wide, high); sc.render.resolution_x = int(wide * s); sc.render.resolution_y = int(high * s); sc.render.filepath = out; sc.render.image_settings.file_format = "JPEG"
bpy.ops.render.render(write_still=True)
