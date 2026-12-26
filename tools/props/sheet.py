"""Blender (no window): a small picture of every model of a folder, each separate piece side by side, to choose from.
blender -b --factory-startup --python sheet.py -- <models folder> <out folder> id id ..."""
import bpy, sys, os, glob, math
from mathutils import Vector
root, out, ids = sys.argv[sys.argv.index("--") + 1], sys.argv[sys.argv.index("--") + 2], sys.argv[sys.argv.index("--") + 3:]
os.makedirs(out, exist_ok=True)
for m in ids:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(root, m, "*.gltf"))[0])
    obs = [o for o in sc.objects if o.type == "MESH"]
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in obs:
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c); lo = Vector(map(min, lo, p)); hi = Vector(map(max, hi, p))
        print("PIECE", m, o.name, len(o.data.polygons), "at %.2f %.2f %.2f" % tuple(o.matrix_world.translation), "size %.2f %.2f %.2f" % tuple(o.dimensions), [s.material.name for s in o.material_slots if s.material])
    mid = (lo + hi) / 2; r = max((hi - lo).length / 2, .02)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 60
    d = Vector((.55, -1, .45)).normalized(); co.location = mid + d * r * 3.7; co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); cam.clip_start = r * .02; cam.clip_end = r * 30
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .66, 1)
    s = bpy.data.lights.new("s", "SUN"); s.energy = 3.2; so = bpy.data.objects.new("s", s); so.rotation_euler = (.8, .2, .6); sc.collection.objects.link(so)
    sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 8; sc.render.resolution_x = 380; sc.render.resolution_y = 300; sc.view_settings.view_transform = "AgX"
    sc.render.image_settings.file_format = "JPEG"; sc.render.filepath = os.path.join(out, m + ".jpg"); bpy.ops.render.render(write_still=True)
