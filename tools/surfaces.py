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


def rgb(x): return (np.array([int(x[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255)


def cells(n, seed, metric=1.0):
    """n scattered points on the tile, wrapped round: how far the nearest and the second nearest lie from each pixel, and which is nearest."""
    g = np.random.default_rng(seed); k = int(n ** .5); pts = (np.stack(np.meshgrid(np.arange(k), np.arange(k)), -1).reshape(-1, 2) + .5 + g.uniform(-.42, .42, (k * k, 2))) / k * SIZE
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32); w = 14 * SIZE / 1024
    wob = lambda q, s: sum(np.sin(2 * np.pi * (a * x + b * y) / SIZE + c) / (abs(a) + abs(b)) for a, b, c in np.random.default_rng(s).integers(-9, 10, (14, 3))if abs(a) + abs(b)) * w
    x2, y2 = x + wob(x, seed + 1), y + wob(y, seed + 2); d1 = np.full((SIZE, SIZE), 1e9, np.float32); d2 = d1.copy(); who = np.zeros((SIZE, SIZE), int)
    cx, cy = (np.floor(x2 / SIZE * k).astype(int), np.floor(y2 / SIZE * k).astype(int))
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            i = ((cy + dy) % k) * k + (cx + dx) % k; px = pts[i, 0] + SIZE * np.floor_divide(cx + dx, k); py = pts[i, 1] + SIZE * np.floor_divide(cy + dy, k)
            d = np.hypot(x2 - px, y2 - py); near = d < d1; d2 = np.where(near, d1, np.minimum(d2, d)); who = np.where(near, i, who); d1 = np.where(near, d, d1)
    return d1, d2, who, SIZE / k


def slopes(h, strength):
    """A normal map (OpenGL) from heights."""
    nx = (np.roll(h, 1, 1) - np.roll(h, -1, 1)) * strength; ny = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength; n = np.stack([nx, ny, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); return n * .5 + .5


def strewn(q, c, h, n, r, ao):
    """What we lay over a photo ourselves: leaves, needles, petals; or a bed of pebbles; or cracks in dried clay."""
    g = np.random.default_rng(5); what = q["strew"]; h = h.copy(); c = c.copy(); r = r.copy(); ao = ao.copy()
    if what in ("pebbles", "cracks"):
        d1, d2, who, cell = cells(900 if what == "pebbles" else 90, 11)
        edge = np.clip((d2 - d1) / cell, 0, 1)
        if what == "cracks":
            e = np.clip(edge / .10, 0, 1); lift = e ** .5 * .8 + .2 * h[..., 0]; tone = (1 + .16 * np.random.default_rng(3).uniform(-1, 1, who.max() + 1))[who]
            c = c * (.38 + .62 * e[..., None]) * tone[..., None]; H = lift; ao = ao * (.35 + .65 * e[..., None]); N = slopes(blur(H[..., None], 2)[..., 0], 9.0)
        else:
            # small gravel first, rounded stones of all sizes lying on it
            g1, g2, small, sc = cells(5200, 21); k0 = 1 - np.clip(g1 / (g1 + g2 + 1e-3) * 2, 0, 1) ** 3; rad = np.random.default_rng(4).uniform(.24, .56, who.max() + 1)[who] * cell
            inside = np.clip(1 - (d1 / rad) ** 2, 0, 1); stone = inside > .02; dome = np.where(stone, .35 + .65 * np.sqrt(inside), .55 * k0 ** .5 * .6); H = np.where(stone, .3 + .7 * np.sqrt(inside), .28 * k0); who = np.where(stone, who, small % (who.max() + 1))
            pal = np.array([rgb(x) for x in q.get("colors", ["#8c857a", "#a39a8c", "#6f6b66", "#b8ad9a", "#7e7468", "#94897b", "#5e5b58"])]); col = pal[np.random.default_rng(6).integers(0, len(pal), who.max() + 1)][who]
            grain = (c.mean(-1, keepdims=True) / c.mean()); c = col * (.75 + .25 * grain) * (.30 + .70 * dome[..., None]); ao = .3 + .7 * dome[..., None]; r = r * 0 + .72; N = slopes(blur(H[..., None], 2)[..., 0], 13.0)
        return np.clip(c, 0, 1), np.clip(H, 0, 1)[..., None], np.clip(N, 0, 1), r, ao
    pal = [rgb(x) for x in q["colors"]]; H = h[..., 0] * .35; add = np.zeros_like(H)
    count = q.get("count", {"leaves": 4200, "needles": 9000, "petals": 4600}[what])
    for k in range(count):
        L = {"leaves": g.uniform(38, 78), "needles": g.uniform(40, 80), "petals": g.uniform(17, 30)}[what]; R = int(L * .75); cx, cy = g.uniform(0, SIZE, 2); a = g.uniform(0, 2 * np.pi); yy, xx = np.mgrid[-R:R + 1, -R:R + 1].astype(np.float32)
        u = (xx * np.cos(a) + yy * np.sin(a)) / L; v = (-xx * np.sin(a) + yy * np.cos(a)) / L; col = pal[g.integers(len(pal))] * g.uniform(.7, 1.15); fold = g.uniform(-.5, .5)
        if what == "leaves":  # an oval drawn out to a point, its veins, one half turned from the light
            t = np.clip(u + .5, 0, 1); wide = g.uniform(.17, .27) * np.sin(np.pi * t ** .8) ** .85; vv = v + fold * .25 * u * u; m = (np.abs(vv) < wide) & (np.abs(u) < .5); stalk = (np.abs(vv) < .012) & (u > -.68) & (u <= -.45); m = m | stalk
            vein = np.abs(((np.abs(vv) * 1.1 - u) * 9) % 1 - .5); tone = np.where(np.abs(vv) < .014, 1.35, np.where(vein < .07, 1.18, 1.0)) * np.where(vv > 0, 1.0, .80 + .1 * fold) * (1 - .35 * np.clip(np.abs(vv) / np.maximum(wide, .01) - .75, 0, 1) * 2); paint = col * np.clip(tone, .4, 1.5)[..., None]; up = .3 + .6 * np.abs(vv) / .27 + fold * u
        elif what == "needles": m = (np.abs(v + .12 * u * u * np.sign(fold)) < 1.5 / L) & (np.abs(u) < .5); paint = np.broadcast_to(col, u.shape + (3,)); up = np.full_like(u, .4)
        else: m = (u * 2) ** 2 + (v * 3 + u * u * 2) ** 2 < 1; paint = col * (1.0 - .25 * np.clip(u + .4, 0, 1)[..., None]); up = .3 + .6 * np.abs(v)
        iy = (int(cy) + np.arange(-R, R + 1)) % SIZE; ix = (int(cx) + np.arange(-R, R + 1)) % SIZE; I = np.ix_(iy, ix)
        sh = np.roll(np.roll(m, 3, 0), 2, 1); cc = c[I]; cc[sh & ~m] *= .62; cc[m] = paint[m]; c[I] = cc; base = min(.25 + .6 * k / count, .85); hh = H[I]; hh[m] = base + .12 * up[m]; H[I] = hh; rr = r[I]; rr[m] = .78; r[I] = rr
    N = slopes(blur(H[..., None], 1)[..., 0], 5.0); w = .7; return np.clip(c, 0, 1), np.clip(H, 0, 1)[..., None], np.clip(n * (1 - w) + N * w, 0, 1), r, ao


for kind, rows in L.items():
    if kind.startswith("_") or only and kind != only: continue
    A, N = [], []
    for q in rows:
        c, h, n, r, ao = pics(q)
        if "strew" in q: c, h, n, r, ao = strewn(q, c, h, n, r, ao)
        if "rows" in q:
            d = int(round(phase(h[..., 0].mean(1), q["rows"]))); c, h, n, r, ao = [np.roll(x, -d, 0) for x in (c, h, n, r, ao)]
        if "mend" in q:
            d = phase(h[..., 0].mean(0), q["mend"]); c, h, n, r, ao = [mended(x, d, SIZE / q["mend"]) for x in (c, h, n, r, ao)]
        lin = c ** 2.2; lum = (lin * [.2126, .7152, .0722]).sum(-1, keepdims=True)
        lin = lum + (lin - lum) * q.get("sat", 1.0)
        if "even" in q:  # level the big light and dark patches, keep the grain
            f = np.fft.rfft2(np.log(np.maximum((lin * [.2126, .7152, .0722]).sum(-1), 1e-3))); fy = np.fft.fftfreq(SIZE)[:, None] * SIZE; fx = np.fft.rfftfreq(SIZE)[None] * SIZE; low = np.exp(-(fx ** 2 + fy ** 2) / (2 * 5.0 ** 2)); low[0, 0] = 1
            big = np.exp(np.fft.irfft2(f * low, s=(SIZE, SIZE)))[..., None]; lin = lin * (big.mean() / big) ** q["even"]
        if "soft" in q: lin = lin.mean((0, 1)) + (lin - lin.mean((0, 1))) * q["soft"]  # (its stains less loud)
        if "mean" in q: lin = lin * (q["mean"] ** 2.2 / (lin * [.2126, .7152, .0722]).sum(-1).mean())
        lin = np.clip(lin * q.get("light", 1.0) ** 1.0, 0, 1); lo, hi = np.percentile(h, (1, 99)); h = np.clip((h - lo) / max(hi - lo, 1e-3), 0, 1)
        h, ao = np.maximum(h, 3 / 255), np.maximum(ao, 3 / 255)  # (never 0: WebP drops the colour where alpha is 0, and the lowest spots turned into flat squares)
        A.append(np.concatenate([lin ** (1 / 2.2), h], -1)); N.append(np.concatenate([n[..., :2], r, ao], -1))
        print(kind, len(A) - 1, q["is"], "<-", q["from"], "mean", (A[-1][..., :3].mean((0, 1)) * 255).round().astype(int), flush=True)
    for name, X, quality in (("albedo", A, 90), ("nrao", N, 92)):
        cols = 1 if len(X) <= 15 else 4; X = X + [np.full((SIZE, SIZE, 4), .5, np.float32)] * (-len(X) % cols)  # (a WebP is at most 16383 high: then four abreast, row by row)
        im = np.concatenate([np.concatenate(X[i:i + cols], 1) for i in range(0, len(X), cols)], 0).astype(np.float32); out = os.path.join(repo, "assets/textures/baked/%s_%s.webp" % (kind, name))
        sp = oiio.ImageSpec(im.shape[1], im.shape[0], 4, oiio.UINT8); sp.attribute("Compression", "webp:%d" % quality); sp.attribute("webp:method", 2); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(im)); assert b.write(out), b.geterror()
        res = "res://assets/textures/baked/%s_%s.webp" % (kind, name)
        open(out + ".import", "w", newline="\n").write('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=%d\nslices/vertical=%d\n' % (res, cols, len(X) // cols))
        print(out, "%.1f MB" % (os.path.getsize(out) / 1e6), flush=True)
