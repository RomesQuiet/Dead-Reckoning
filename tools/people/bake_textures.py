"""People's pictures -> assets/textures/people/*.png grids that Godot imports as texture arrays.
python bake_textures.py <bake folder (pieces)> <fabrics folder (Poly Haven textures)> <out folder> [only]"""
import sys, os, json, math, numpy as np, OpenImageIO as oiio
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh
bake, fab, out = sys.argv[1:4]; only = sys.argv[4] if len(sys.argv) > 4 else ""
os.makedirs(out, exist_ok=True)


def read(path, w=0, h=0, ch=3, crop=None):
    cfg = oiio.ImageSpec(); cfg.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(path, 0, 0, cfg); s = b.spec()  # (keep colours as they are: alpha is not always cover here)
    if crop:
        x0, x1, y0, y1 = crop; b = oiio.ImageBufAlgo.cut(b, oiio.ROI(int(x0 * s.width), int(x1 * s.width), int(y0 * s.height), int(y1 * s.height)))
    if w:
        b = oiio.ImageBufAlgo.resize(b, "lanczos3", roi=oiio.ROI(0, w, 0, h or w, 0, 1, 0, b.spec().nchannels))
    a = np.clip(b.get_pixels(oiio.FLOAT), 0, 1)
    if a.shape[2] < ch: a = np.concatenate([a] + [np.ones(a.shape[:2] + (1,), np.float32) if a.shape[2] == 3 else a[:, :, :1]] * (ch - a.shape[2]), 2)
    return a[:, :, :ch]

def blur(a, s):
    """A quick soft blur (three box passes)."""
    a = a.astype(np.float32); r = max(int(s), 1)
    for ax in (0, 1):
        for _ in range(3):
            p = np.concatenate([np.repeat(a.take([0], ax), r, ax), a, np.repeat(a.take([-1], ax), r, ax)], ax); c = np.cumsum(np.concatenate([np.zeros_like(p.take([0], ax)), p], ax), ax, dtype=np.float64)
            n = a.shape[ax]; hi = c.take(range(2 * r + 1, 2 * r + 1 + n), ax) if 2 * r + 1 + n <= c.shape[ax] else c.take(np.minimum(np.arange(n) + 2 * r + 1, c.shape[ax] - 1), ax)
            a = ((hi - c.take(range(n), ax)) / (2 * r + 1)).astype(np.float32)
    return a

def grid(name, layers, cols, srgb, mode="hq"):
    """Layers side by side in one PNG + the import settings that make it a texture array."""
    h, w, c = layers[0].shape; rows = math.ceil(len(layers) / cols); img = np.zeros((rows * h, cols * w, c), np.float32)
    for i, l in enumerate(layers): img[(i // cols) * h:(i // cols) * h + h, (i % cols) * w:(i % cols) * w + w] = l
    path = os.path.join(out, name + ".webp"); sp = oiio.ImageSpec(img.shape[1], img.shape[0], c, oiio.UINT8); sp.attribute("Compression", "webp:93"); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(img)); b.write(path)
    open(path + ".import", "w", newline="\n").write('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=%s\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=%d\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=%d\nslices/vertical=%d\n' % ("true", 0 if srgb else 1, cols, rows))
    print(name, len(layers), "layers", w, "x", h, "%.1f MB" % (os.path.getsize(path) / 1e6), flush=True); return rows * cols

SKINS = ["%s_%s_%s" % (a, r, s) for s in ("male", "female") for r in ("caucasian", "african", "asian") for a in ("young", "middleage", "old")]
HEAD = (0.632, 1.0, 0.145, 0.822)  # = HX, HY in bake_body.py
HAIR = ["short01", "short02", "short03", "short04", "ponytail01", "long01", "bob01", "bob02", "braid01", "afro01"]
FABRICS = [  # name, picture, how wide one repeat really is (m), (the game picks by number)
    ("linen", "rough_linen", .16), ("wool", "poly_wool_herringbone", .20), ("canvas", "hessian_230", .14), ("cotton", "cotton_jersey", .10), ("leather", "brown_leather", .35), ("suede", "fabric_leather_01", .40), ("knit", "knitted_fleece", .16), ("velvet", "velour_velvet", .30), ("brocade", "quatrefoil_jacquard_fabric", .22), ("fine", "crepe_georgette", .10), ("cord", "ribbed_corduroy", .12), ("straw", "hessian_230", .06)]
lum = lambda a: a[..., :3] @ np.array([.2126, .7152, .0722], np.float32)
info = {"skins": SKINS, "hair": HAIR, "fabrics": [f[0] for f in FABRICS], "fabric_metres": [f[2] for f in FABRICS]}

if not only or "skin" in only:  # ("skinhead" / "skinbody" = one of the two)
    heads, bodies = [], []
    for s in SKINS:
        d = os.path.join(mh.MH, "skins", s); f = os.path.join(d, [x for x in os.listdir(d) if x.endswith(".png")][0])
        a = read(f, 1024, 1536, 3, HEAD); L = lum(a); fine = np.clip(.5 + (L - blur(L, 5)) * 3.2, 0, 1)  # lines and pores, as height
        heads.append(np.concatenate([a, fine[..., None]], 2))
        b = read(f, 1024, 1024, 3); L = lum(b); fine = np.clip(.5 + (L - blur(L, 4)) * 3.2, 0, 1); bodies.append(np.concatenate([b, fine[..., None]], 2))
    info["skin_grid"] = [6, 3]
    if only != "skinbody": grid("skin_head", heads, 6, True)
    if only != "skinhead": grid("skin_body", bodies, 6, True)
if not only or "hair" in only:
    L = []
    for h in HAIR:
        a = read(os.path.join(mh.MH, "hair", h, h.replace("afro01", "afro") + "_diffuse.png"), 1024, 1024, 4); g = lum(a); al = a[..., 3]; m = al > .1
        soft = blur(np.where(m, g, 0), 40) / np.maximum(blur(m.astype(np.float32), 40), .02); fine = blur(np.where(m, g, 0), 9) / np.maximum(blur(m.astype(np.float32), 9), .02)
        strand = np.clip(.5 + .5 * (g - fine) / np.maximum(fine, .035) * 1.25, 0, 1); shape = np.clip(.5 + .5 * (fine - soft) / np.maximum(soft, .04), 0, 1)  # strands; lights and darks between locks
        y = np.linspace(0, 1, 1024, dtype=np.float32)[:, None].repeat(1024, 1); k = np.stack([np.where(m, strand, .5), np.where(m, shape, .5), y, al], 2); L.append(k)
    # one more: lashes (top) and twelve eyebrows, 4 x 4 cells
    cells = [os.path.join(mh.MH, "eyelashes/eyelashes01/eyelashes01.png"), os.path.join(mh.MH, "eyelashes/eyelashes02/eyelashes02.png")] + [None] * 2 + [os.path.join(mh.MH, "eyebrows/eyebrow%03d/eyebrow%03d.png" % (i, i)) for i in range(1, 13)]
    a = np.zeros((1024, 1024, 4), np.float32); a[..., :2] = .5
    for i, c in enumerate(cells):
        if c: q = read(c, 256, 256, 4); a[(i // 4) * 256:(i // 4) * 256 + 256, (i % 4) * 256:(i % 4) * 256 + 256, 3] = q[..., 3]
    L.append(a); import hair_cards; L.append(hair_cards.picture(1024))  # (beards, moustaches, queues: strands drawn by us)
    grid("hair", L, 4, False)
if not only or "fabric" in only:
    A, N = [], []
    for n, src, w in FABRICS:
        d = os.path.join(fab, src); f = lambda k: next(os.path.join(d, x) for x in os.listdir(d) if k in x)
        a = read(f("_diff") if any("_diff" in x for x in os.listdir(d)) else f("_albedo"), 1024, 1024, 3); g = lum(a); low = blur(g, 90); k = np.clip(g / np.maximum(low, .02) * .5, 0, 1)  # the weave only: the dye comes from the game
        nor = read(f("nor_gl"), 1024, 1024, 3); arm = read(f("arm"), 1024, 1024, 3)
        A.append(np.stack([nor[..., 0], nor[..., 1], k, arm[..., 1]], 2))
    grid("fabric", A, 4, False)
if not only or "fold" in only:
    names, L = ["plain"], []
    flat = np.zeros((1024, 1024, 3), np.float32); flat[..., :2] = .5; flat[..., 2] = 1; L.append(flat)
    for f in sorted(os.listdir(bake)):
        if not f.endswith(".npz") or f.startswith("shapes") or f.startswith("expr"): continue
        p = np.load(os.path.join(bake, f), allow_pickle=True)
        if "pic" not in p: continue
        q = p["pic"][::-1].astype(np.float32) / 255  # (drawn bottom up, read top down)
        if q.shape[0] != 1024: q = q.repeat(1024 // q.shape[0], 0).repeat(1024 // q.shape[0], 1)
        L.append(q); names.append(f[:-4])
    info["folds"] = names; grid("folds", L, 8, False)
if not only or "wet" in only:
    # eyes left, teeth and tongue right, in one small picture; the iris is grey: the game colours it
    e = read(os.path.join(mh.MH, "eyes/materials/brown_eye.png"), 1024, 1024, 4); n = 512; c = np.zeros((n, 2 * n, 4), np.float32)
    # the eyeball in their picture: centre about (.707, .297), radius .29
    y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1; r = np.sqrt(x * x + y * y); X = np.clip((.707 + x * .285) * 1024, 0, 1023).astype(int); Y = np.clip((.297 + y * .285) * 1024, 0, 1023).astype(int); ball = e[Y, X, :3]
    iris = np.clip((.40 - r) / .03, 0, 1); g = lum(ball); g = np.clip(g / max(np.percentile(g[iris > .9], 90), .01), 0, 1.0); mask = iris
    c[:, :n, :3] = ball * (1 - mask[..., None]) + g[..., None] * mask[..., None]; c[:, :n, 3] = mask
    t = read(os.path.join(mh.MH, "teeth/teeth_base/teeth.png"), n, n, 4); to = read(os.path.join(mh.MH, "tongue/tongue01/tongue01_diffuse.png"), n // 4, n // 4, 3)
    c[:, n:, :3] = t[..., :3] * t[..., 3:] + (1 - t[..., 3:]) * np.array([.35, .12, .11]); c[:n // 4, 2 * n - n // 4:, :3] = to; c[:, n:, 3] = 0
    path = os.path.join(out, "wet.png"); sp = oiio.ImageSpec(2 * n, n, 4, oiio.UINT8); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(c)); b.write(path); print("wet done")
if not only or "pores" in only:
    # fine skin: a repeating normal map of pores and creases (made here: random cells, no photograph)
    n = 512; r = np.random.default_rng(4); P = r.uniform(0, 1, (2600, 2)); y, x = np.mgrid[0:n, 0:n] / n; d1 = np.full((n, n), 9.0); d2 = d1.copy()
    from itertools import product
    cell = {}
    for i, p in enumerate(P): cell.setdefault((int(p[0] * 32), int(p[1] * 32)), []).append(p)
    gx, gy = (x * 32).astype(int), (y * 32).astype(int)
    for ox, oy in product((-1, 0, 1), repeat=2):
        for (cx, cy), ps in cell.items():
            m = ((gx + ox) % 32 == cx) & ((gy + oy) % 32 == cy)
            if not m.any(): continue
            for p in ps:
                dx = np.abs(x[m] - p[0]); dy = np.abs(y[m] - p[1]); dx = np.minimum(dx, 1 - dx); dy = np.minimum(dy, 1 - dy); q = np.hypot(dx, dy) * 32; a, b = d1[m], d2[m]; d2[m] = np.where(q < a, a, np.minimum(b, q)); d1[m] = np.minimum(a, q)
    h = np.clip(d2 - d1, 0, .35) / .35; h = h ** .6 - .5 * np.exp(-(d1 / .16) ** 2)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)); dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)); N = np.stack([np.clip(.5 - dx * .55, 0, 1), np.clip(.5 - dy * .55, 0, 1), np.clip(h * .5 + .5, 0, 1)], 2).astype(np.float32)
    path = os.path.join(out, "pores.png"); b = oiio.ImageBuf(oiio.ImageSpec(n, n, 3, oiio.UINT8)); b.set_pixels(oiio.ROI(), np.ascontiguousarray(N)); b.write(path); print("pores done")
j = os.path.join(out, "people_textures.json"); old = json.load(open(j)) if os.path.exists(j) else {}; old.update(info); json.dump(old, open(j, "w"), indent="\t")
