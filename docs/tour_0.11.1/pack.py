"""One file to give away: every film, picture and font of index.html inside it.  python pack.py out.html"""
import base64, pathlib, re, sys
here = pathlib.Path(__file__).parent
kind = {".mp4": "video/mp4", ".jpg": "image/jpeg", ".png": "image/png", ".ttf": "font/ttf"}
def inside(m):
    f = here / m.group(0)
    return "data:%s;base64,%s" % (kind[f.suffix], base64.b64encode(f.read_bytes()).decode())
page = (here / "index.html").read_text(encoding="utf-8")
out = pathlib.Path(sys.argv[-1])
out.write_text(re.sub(r"media/[\w.]+\.(?:mp4|jpg|png|ttf)", inside, page), encoding="utf-8")
print(out, out.stat().st_size // 1048576, "MB")
