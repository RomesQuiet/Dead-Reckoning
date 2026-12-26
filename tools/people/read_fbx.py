"""Blender (no window): raw bone matrices of Rocketbox .fbx clips -> one .npz each.
blender -b --factory-startup --python read_fbx.py -- <in folder> <out folder> <part> <parts>"""
import bpy, sys, os, glob, numpy as np
src, dst, part, parts = sys.argv[sys.argv.index("--") + 1:][:4]
os.makedirs(dst, exist_ok=True)
for path in sorted(glob.glob(src + "/*.fbx"))[int(part)::int(parts)]:
    name = os.path.basename(path)[:-4]
    out = os.path.join(dst, name + ".npz")
    if os.path.exists(out):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, use_anim=True, ignore_leaf_bones=False, automatic_bone_orientation=False)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    act = arm.animation_data.action
    first, last = (int(round(x)) for x in act.frame_range)
    scene = bpy.context.scene
    bones = [b.name.replace("Bip01 ", "") for b in arm.data.bones]
    rest = np.array([np.array(b.matrix_local) for b in arm.data.bones])  # in the armature's own space
    frames = []
    for f in range(first, last + 1):
        scene.frame_set(f)
        dg = bpy.context.evaluated_depsgraph_get()
        a = arm.evaluated_get(dg)
        w = np.array(a.matrix_world)
        frames.append(np.array([w @ np.array(p.matrix) for p in a.pose.bones]))
    np.savez_compressed(out, bones=bones, rest=rest, frames=np.array(frames, np.float32), fps=scene.render.fps, parents=[(bones.index(b.parent.name.replace("Bip01 ", "")) if b.parent else -1) for b in arm.data.bones])
    print("ok", name, last - first + 1)
