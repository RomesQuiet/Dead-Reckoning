"""Bakes the photo materials into what the shaders read (assets/textures/baked): ground_* and surface_* texture arrays.
albedo = RGB colour, A height; nrao = R normal x, G normal y (OpenGL), B roughness, A occlusion. One tall picture, a layer
under the other (four abreast where that gets too tall). The list and its adjustments: surfaces.json. (Leaves, fronds and grass blades: art_bake.gd.)
python surfaces.py <folder with the Poly Haven textures> [ground|surface]        (Blender's own python has what it needs)"""
import sys, os, glob, json, numpy as np
import OpenImageIO as oiio
here = os.path.dirname(os.path.abspath(__file__)); repo = os.path.dirname(here); src = sys.argv[1]; only = sys.argv[2] if len(sys.argv) > 2 else ""
L = json.load(open(os.path.join(here, "surfaces.json"))); SIZE = 1024


def read(path, ch):
    b = oiio.ImageBuf(path); s = b.spec()
    if s.nchannels < ch: b = oiio.ImageBufAlgo.channels(b, (0,) * ch)
    r = oiio.ImageBufAlgo.resize(b, filtername="lanczos3", roi=oiio.ROI(0, SIZE, 0, SIZE, 0, 1, 0, ch)); return np.clip(r.get_pixels(oiio.FLOAT), 0, 1).reshape(SIZE, SIZE, -1)[..., :ch]


def pics(q):
    if q["from"].startswith("pbr/"):
        d = os.path.join(repo, "assets/textures", q["from"]); g = lambda n: os.path.join(d, n + ".jpg")
        ao = read(g("ao"), 1) if os.path.exists(g("ao")) else np.ones((SIZE, SIZE, 1), np.float32)
        return read(g("color"), 3), read(g("height"), 1), read(g("normal"), 3), read(g("rough"), 1), ao
    d = os.path.join(src, q["from"]); f = lambda k: sorted(glob.glob(os.path.join(d, "*_%s_*" % k)))
    col = read((f("diff") or f("col"))[0], 3); h = read(f("disp")[0], 1) if f("disp") else col.mean(-1, keepdims=True); n = read(f("nor_gl")[0], 3)
    if f("arm"): a = read(f("arm")[0], 3); return col, h, n, a[..., 1:2], a[..., :1]
    return col, h, n, read(f("rough")[0], 1), read(f("ao")[0], 1) if f("ao") else np.ones((SIZE, SIZE, 1), np.float32)


def blur(x, r):
    k = np.exp(-np.linspace(-2, 2, 2 * r + 1) ** 2); k /= k.sum(); s = max(r // 8, 1); y = x
    for ax in (0, 1): y = sum(np.roll(y, i * 1, ax) * w for i, w in zip(range(-r, r + 1, 1), k)) if r < 40 else y
    return y


def phase(p, k):
    """Where (in pixels) the k evenly spaced joints of a profile lie: its lowest places."""
    f = np.fft.rfft(p - p.mean())[k]; return ((np.pi - np.angle(f)) / (2 * np.pi * k) * SIZE) % (SIZE / k)


def mended(x, first, step, r=17, far=62):
    """Boards without their joints: each joint is covered by the wood on either side, mirrored over it."""
    y = x.copy(); n = int(round(SIZE / step))
    for j in range(n):
        c = int(round(first + j * step)); i = np.arange(c - r, c + r + 1); t = np.clip((i - c) / r * .5 + .5, 0, 1); t = (t * t * (3 - 2 * t))[None, :, None]
        y[:, i % SIZE] = x[:, (2 * (c - r) - i) % SIZE] * (1 - t) + x[:, (2 * (c + r) - i) % SIZE] * t
    return y


for kind, rows in L.items():
    if kind.startswith("_") or only and kind != only: continue
    A, N = [], []
    for q in rows:
        c, h, n, r, ao = pics(q)
        if "rows" in q:
            d = int(round(phase(h[..., 0].mean(1), q["rows"]))); c, h, n, r, ao = [np.roll(x, -d, 0) for x in (c, h, n, r, ao)]
        if "mend" in q:
            d = phase(h[..., 0].mean(0), q["mend"]); c, h, n, r, ao = [mended(x, d, SIZE / q["mend"]) for x in (c, h, n, r, ao)]
        lin = c ** 2.2; lum = (lin * [.2126, .7152, .0722]).sum(-1, keepdims=True)
        lin = lum + (lin - lum) * q.get("sat", 1.0)
        if "even" in q:  # level the big light and dark patches, keep the grain
            f = np.fft.rfft2(np.log(np.maximum((lin * [.2126, .7152, .0722]).sum(-1), 1e-3))); fy = np.fft.fftfreq(SIZE)[:, None] * SIZE; fx = np.fft.rfftfreq(SIZE)[None] * SIZE; low = np.exp(-(fx ** 2 + fy ** 2) / (2 * 5.0 ** 2)); low[0, 0] = 1
            big = np.exp(np.fft.irfft2(f * low, s=(SIZE, SIZE)))[..., None]; lin = lin * (big.mean() / big) ** q["even"]
        if "mean" in q: lin = lin * (q["mean"] ** 2.2 / (lin * [.2126, .7152, .0722]).sum(-1).mean())
        lin = np.clip(lin * q.get("light", 1.0) ** 1.0, 0, 1); lo, hi = np.percentile(h, (1, 99)); h = np.clip((h - lo) / max(hi - lo, 1e-3), 0, 1)
        h, ao = np.maximum(h, 3 / 255), np.maximum(ao, 3 / 255)  # (never 0: WebP drops the colour where alpha is 0, and the lowest spots turned into flat squares)
        A.append(np.concatenate([lin ** (1 / 2.2), h], -1)); N.append(np.concatenate([n[..., :2], r, ao], -1))
        print(kind, len(A) - 1, q["is"], "<-", q["from"], "mean", (A[-1][..., :3].mean((0, 1)) * 255).round().astype(int), flush=True)
    for name, X, quality in (("albedo", A, 90), ("nrao", N, 92)):
        cols = 1 if len(X) <= 15 else 4; X = X + [np.full((SIZE, SIZE, 4), .5, np.float32)] * (-len(X) % cols)  # (a WebP is at most 16383 high: then four abreast, row by row)
        im = np.concatenate([np.concatenate(X[i:i + cols], 1) for i in range(0, len(X), cols)], 0).astype(np.float32); out = os.path.join(repo, "assets/textures/baked/%s_%s.webp" % (kind, name))
        sp = oiio.ImageSpec(im.shape[1], im.shape[0], 4, oiio.UINT8); sp.attribute("Compression", "webp:%d" % quality); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(im)); assert b.write(out), b.geterror()
        res = "res://assets/textures/baked/%s_%s.webp" % (kind, name)
        open(out + ".import", "w", newline="\n").write('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=%d\nslices/vertical=%d\n' % (res, cols, len(X) // cols))
        print(out, "%.1f MB" % (os.path.getsize(out) / 1e6), flush=True)
