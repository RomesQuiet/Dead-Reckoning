# blender -b -P enc.py -- in.avi first last out.mp4 [width] : cut and encode; also out.jpg from the middle and a contact sheet
import bpy, sys, os
a = sys.argv[sys.argv.index("--")+1:]
src, first, last, out = a[0], int(a[1]), int(a[2]), a[3]; w = int(a[4]) if len(a) > 4 else 1280
s = bpy.context.scene; s.sequence_editor_create(); se = s.sequence_editor
strips = se.strips if hasattr(se, "strips") else se.sequences
s.render.fps = 60
m = strips.new_movie("m", src, 1, 1)
snd = None
try: snd = strips.new_sound("a", src, 2, 1)
except Exception as e: print("no sound", e)
s.render.resolution_x = w; s.render.resolution_y = w*9//16; s.render.resolution_percentage = 100
pass
s.view_settings.view_transform = "Standard"; s.sequencer_colorspace_settings.name = "sRGB"
s.frame_start, s.frame_end = first, last
s.frame_step = 1
try: s.render.image_settings.media_type = "VIDEO"
except Exception: pass
s.render.image_settings.file_format = "FFMPEG"
f = s.render.ffmpeg; f.format = "MPEG4"; f.codec = "H264"; f.constant_rate_factor = os.environ.get("CRF","MEDIUM"); f.ffmpeg_preset = "GOOD"; f.gopsize = 60
f.audio_codec = "AAC"; f.audio_bitrate = 128
s.render.filepath = out; s.render.use_file_extension = False
bpy.ops.render.render(animation=True)
try: s.render.image_settings.media_type = "IMAGE"
except Exception: pass
s.render.image_settings.file_format = "JPEG"; s.render.image_settings.quality = 85
for i in range(6):
    s.frame_set(first + (last-first)*(2*i+1)//12); s.render.filepath = out[:-4] + "_%d.jpg" % i; bpy.ops.render.render(write_still=True)
