# The baroque ornaments of the UI, our own work: every scroll, leaf and shell is carved here as a relief (a height map) and
# Blender lights it as gold leaf over red bole.   blender -b --factory-startup --python tools/ui/baroque.py -- <out folder> [name,name]
import bpy, numpy as np, math, os, sys
OUT = sys.argv[sys.argv.index("--") + 1]; ONLY = sys.argv[sys.argv.index("--") + 2].split(",") if len(sys.argv) > sys.argv.index("--") + 2 else []
pi = math.pi
K = 2  # pictures are carved at twice the size they are designed in (sharp on a 4K screen); gilt.gd's RES

def grid(h, w):  # the design coordinates of every pixel
    Y, X = np.mgrid[0:h * K, 0:w * K].astype(np.float32); return Y / K, X / K

class Relief:
    def __init__(s, w, h): s.w, s.h = w * K, h * K; s.z = np.zeros((h * K, w * K), np.float32)
    def stroke(s, pts, wid, hei, groove=0.0, veins=1, base=0.0, flat=0.55):
        """A carved ridge along pts; wid/hei per point. veins = furrows across it (a leaf), groove = how deep."""
        p = np.asarray(pts, np.float32) * K; n = len(p); wid = np.broadcast_to(np.asarray(wid, np.float32) * K, n); hei = np.broadcast_to(np.asarray(hei, np.float32) * K, n); base = base * K
        m = float(wid.max()) + 2 * K; x0, y0 = np.floor(p.min(0) - m).astype(int); x1, y1 = np.ceil(p.max(0) + m).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, s.w), min(y1, s.h)
        if x1 <= x0 or y1 <= y0: return
        # the path is filled in point by point first: with points farther apart than a pixel a ridge came out as a row of beads
        run = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
        if run[-1] > 1.0:
            u = np.linspace(0, run[-1], int(run[-1] / 0.8) + 2)
            p = np.stack([np.interp(u, run, p[:, 0]), np.interp(u, run, p[:, 1])], 1).astype(np.float32); wid = np.interp(u, run, wid).astype(np.float32); hei = np.interp(u, run, hei).astype(np.float32)
        t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-6
        for ya in range(y0, y1, 64):
            for xa in range(x0, x1, 64):
                yb, xb = min(ya + 64, y1), min(xa + 64, x1)
                near = np.nonzero((p[:, 0] > xa - wid) & (p[:, 0] < xb + wid) & (p[:, 1] > ya - wid) & (p[:, 1] < yb + wid))[0]  # only the points that reach this patch
                if not len(near): continue
                Y, X = np.mgrid[ya:yb, xa:xb].astype(np.float32)
                q = p[near]; dx = X[..., None] - q[:, 0]; dy = Y[..., None] - q[:, 1]; d = np.sqrt(dx * dx + dy * dy) / np.maximum(wid[near], 0.5 * K); j = d.argmin(-1)
                ii, jj = np.indices(j.shape); sd = d[ii, jj, j]; n_ = near[j]; side = np.sign(dx[ii, jj, j] * t[n_, 1] - dy[ii, jj, j] * t[n_, 0]) * sd
                z = hei[n_] * np.clip(1 - sd * sd, 0, 1) ** flat
                if groove: z *= 1 - groove * np.abs(np.cos(side * veins * pi * 0.5 + (0 if veins % 2 else pi / 2))) ** 6 * np.clip(1.2 - sd, 0, 1)
                s.z[ya:yb, xa:xb] = np.maximum(s.z[ya:yb, xa:xb], np.where(sd < 1, base + z, 0))
    def ball(s, c, r, h, base=0.0): s.stroke([c, (c[0] + .01, c[1])], [r, r], [h, h], flat=0.5, base=base)
    def leaf(s, stem, size, hei, lobes=5, sides=(1, -1), base=0.0, spread=1.0):
        """An acanthus leaf along a stem: lobes that curl forward on both sides, each furrowed, the middle rib on top."""
        p = np.asarray(stem, np.float32); n = len(p); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-6
        for k in range(lobes):
            f = (k + 0.35) / lobes; i = min(int(f * (n - 1)), n - 1); L = size * (0.75 + 0.85 * math.sin(pi * min(f * 0.8 + 0.22, 1.0))) * (1 - 0.35 * f)
            for sd in sides:
                a = math.atan2(t[i, 1], t[i, 0]) + sd * (0.62 - 0.30 * f) * spread; q = [p[i]]
                for m in range(14): a += sd * (0.075 - 0.012 * m) * 0.9; q.append(q[-1] + np.array([math.cos(a), math.sin(a)]) * L / 14)
                u = np.linspace(0, 1, len(q)); w = size * 0.27 * np.sin(pi * np.clip(u ** 0.8 * 0.86 + 0.13, 0, 1)) ** 0.9 + 0.8; z = hei * (0.55 + 0.45 * np.sin(pi * np.clip(u * 0.9 + 0.1, 0, 1)))
                s.stroke(q, w, z, groove=0.55, veins=2, base=base + 0.02 * hei * (lobes - k))
        u = np.linspace(0, 1, n); s.stroke(p, size * 0.13 * (1 - 0.75 * u) + 1, hei * (1.12 - 0.3 * u), base=base + 0.1 * hei)
    def scroll(s, c, r0, a0, turns, d, w0, hei, grow=1.0, eye=True, leaves=0, size=0.0, tail=None, base=0.0):
        """A volute round c, from radius r0 inward; d = +1/-1 way round. tail = points it comes in from. Returns its path."""
        n = int(60 * turns) + 12; u = np.linspace(0, 1, n); r = r0 * (1 - 0.80 * u ** 0.85); a = a0 + d * u * turns * 2 * pi
        p = np.stack([c[0] + r * np.cos(a), c[1] + r * np.sin(a)], 1)
        if tail is not None: p = np.concatenate([curve(list(tail) + [p[0], ], 40)[:-1], p])
        v = np.linspace(0, 1, len(p)); w = w0 * (0.45 + 0.75 * np.sin(pi * np.clip(v * 0.75 + 0.18, 0, 1))) * (1 - 0.45 * v) * np.clip(0.12 + v * 4.5, 0, 1)
        s.stroke(p, w, hei * (0.75 + 0.35 * v), groove=0.5, veins=2, base=base)
        if eye: s.ball(p[-1], w0 * 0.78, hei * 1.25, base)
        for k in range(leaves):  # leaves that peel off its back
            i = int(len(p) * (0.10 + 0.62 * k / max(leaves, 1))); t = p[min(i + 1, len(p) - 1)] - p[i]; b = math.atan2(t[1], t[0]) - d * 0.55; q = [p[i]]
            L = size * (1 - 0.13 * k)
            for m in range(18): b += -d * 0.10 + d * 0.012 * m; q.append(q[-1] + np.array([math.cos(b), math.sin(b)]) * L / 18)
            s.leaf(q, L * 0.42, hei * 0.8, 3, base=base * 0.5)
        return p
    def shell(s, c, r, hei, ribs=9, a0=pi, a1=2 * pi, base=0.0):
        for k in range(ribs):
            a = a0 + (a1 - a0) * (k + 0.5) / ribs; e = (c[0] + math.cos(a) * r, c[1] + math.sin(a) * r); p = curve([c, e], 24); u = np.linspace(0, 1, 24)
            s.stroke(p, r * (0.035 + 0.155 * u ** 0.9) * (9 / ribs), hei * (0.55 + 0.6 * u), base=base); s.ball(e, r * 0.115 * 9 / ribs, hei * 1.25, base)
        s.ball(c, r * 0.20, hei * 1.3, base)
    def mirror(s): s.z = np.maximum(s.z, s.z[:, ::-1])
    def diagonal(s): s.z = np.maximum(s.z, s.z.T)

def curve(k, n):
    """A smooth line through the points (Catmull-Rom)."""
    k = [np.asarray(a, np.float32) for a in k]
    if len(k) == 2: return np.stack([k[0] + (k[1] - k[0]) * t for t in np.linspace(0, 1, n)])
    k = [2 * k[0] - k[1]] + k + [2 * k[-1] - k[-2]]; o = []; m = len(k) - 3
    for t in np.linspace(0, m - 1e-4, n):
        i = int(t); f = t - i; a, b, c, d = k[i:i + 4]; o.append(0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return np.stack(o)

def rim(w, h):  # distance to the nearest edge
    Y, X = grid(h, w); return np.minimum(np.minimum(X, w - 1 - X), np.minimum(Y, h - 1 - Y)), X, Y

def ridge(d, at, wid, hei): return K * hei * np.clip(1 - ((d - at) / wid) ** 2, 0, 1) ** 0.55
def beads(H, w, h, at, r, hei, step):
    for k in range(int(w / step) + 1):
        for (x, y) in ((k * step, at), (k * step, h - 1 - at)): 
            if at - 1 <= x <= w - at: H.ball((x, y), r, hei)
    for k in range(int(h / step) + 1):
        for (x, y) in ((at, k * step), (w - 1 - at, k * step)):
            if at - 1 <= y <= h - at: H.ball((x, y), r, hei)

def page():
    """The great frame: corners 352, edges repeat every 320 px."""
    H = Relief(512, 512); d, X, Y = rim(1024, 1024); q = Relief(1024, 1024); D = d
    q.z = np.maximum(ridge(D, 30, 13, 20), np.maximum(ridge(D, 62, 7, 13), ridge(D, 10, 7, 9))); q.z = np.maximum(q.z, np.where((D > 6) & (D < 66), 4.0 * K, 0)); beads(q, 1024, 1024, 47, 6.4, 13, 20)
    c = Relief(512, 512)
    c.scroll((150, 62), 46, pi * 0.62, 1.25, -1, 15, 26, leaves=2, size=66, tail=[(62, 62), (92, 98)])
    c.scroll((262, 44), 30, pi * 0.75, 1.15, -1, 10, 21, leaves=2, size=50, tail=[(168, 92), (212, 82)])
    c.leaf(curve([(232, 60), (292, 74), (346, 52)], 40), 30, 17, 6)
    c.leaf(curve([(60, 60), (100, 128), (112, 176)], 40), 44, 20, 6)
    c.diagonal()
    c.leaf(curve([(34, 34), (84, 84), (140, 140)], 50), 58, 30, 6); c.shell((58, 58), 56, 27, 9, pi * 0.75, pi * 1.75, base=8); c.ball((60, 60), 15, 44)
    n = 512 * K; q.z[:n, :n] = np.maximum(q.z[:n, :n], c.z); q.z[:n, n:] = np.maximum(q.z[:n, n:], c.z[:, ::-1]); q.z[n:] = np.maximum(q.z[n:], q.z[:n][::-1]); return q

def crest():
    """The cartouche on top of a page: a shell over an oval field, scrolls and leaves falling to both sides."""
    q = Relief(1000, 330); m = 500
    q.scroll((336, 208), 60, -pi * 0.10, 1.4, -1, 19, 28, leaves=3, size=100, tail=[(478, 276), (430, 262)])
    q.scroll((186, 246), 44, -pi * 0.12, 1.3, -1, 14, 23, leaves=3, size=84, tail=[(352, 284), (280, 306), (240, 288)])
    q.scroll((400, 112), 42, pi * 0.45, 1.3, 1, 15, 28, leaves=2, size=70, tail=[(372, 226), (366, 176)])
    q.leaf(curve([(196, 280), (120, 276), (22, 286)], 60), 42, 19, 6); q.leaf(curve([(318, 158), (268, 112), (214, 66)], 50), 42, 19, 5); q.leaf(curve([(168, 214), (120, 196), (76, 206)], 40), 32, 17, 4)
    q.leaf(curve([(432, 262), (438, 284), (426, 306)], 30), 26, 22, 3)
    q.mirror()
    th = np.linspace(0, 2 * pi, 160); q.stroke(np.stack([m + 92 * np.cos(th), 196 + 74 * np.sin(th)], 1), 13, 30, base=4); q.stroke(np.stack([m + 74 * np.cos(th), 196 + 57 * np.sin(th)], 1), 4, 18)
    Y, X = grid(330, 1000); e = ((X - m) / 72) ** 2 + ((Y - 196) / 55) ** 2; q.z = np.where(e < 1, 0, q.z)  # (the field stays open: a letter or an emblem goes in)
    q.shell((m, 122), 92, 30, 11, pi * 1.08, pi * 1.92, base=10); q.leaf(curve([(m, 262), (m, 284), (m, 308)], 24), 30, 30, 3); return q

def slim():
    """The small frame (HUD, buttons, fields): corners 120, edges repeat every 144 px."""
    q = Relief(384, 384); d, X, Y = rim(384, 384)
    q.z = np.maximum(ridge(d, 13, 8, 13), ridge(d, 28, 4, 7)); q.z = np.maximum(q.z, np.where((d > 5) & (d < 30), 2.5 * K, 0))
    c = Relief(192, 192); c.scroll((66, 27), 19, pi * 0.65, 1.1, -1, 7, 15, leaves=1, size=38, tail=[(22, 26), (40, 44)]); c.leaf(curve([(70, 30), (92, 26), (116, 15)], 30), 15, 11, 4); c.diagonal()
    c.leaf(curve([(14, 14), (34, 34), (58, 58)], 40), 25, 17, 4); c.ball((19, 19), 10, 25)
    n = 192 * K; q.z[:n, :n] = np.maximum(q.z[:n, :n], c.z); q.z[:n, n:] = np.maximum(q.z[:n, n:], c.z[:, ::-1]); q.z[n:] = np.maximum(q.z[n:], q.z[:n][::-1]); return q

def plate():
    """A button: a raised rim with a leaf at each end. Ends 150, the middle repeats every 84 px."""
    q = Relief(384, 128); d, X, Y = rim(384, 128); q.z = np.maximum(ridge(d, 12, 8, 13), ridge(d, 25, 3.5, 6)); q.z = np.maximum(q.z, np.where((d > 5) & (d < 27), 2.5 * K, 0))
    c = Relief(384, 128)
    for sg in (1, -1): c.scroll((52, 64 + sg * 27), 17, pi * 0.5 * -sg + pi, 1.1, -sg, 6.5, 14, leaves=1, size=34, tail=[(14, 64), (26, 64 + sg * 12)])
    c.leaf(curve([(18, 64), (58, 64), (112, 64)], 40), 27, 17, 5); c.ball((16, 64), 11, 24); c.mirror(); q.z = np.maximum(q.z, c.z); return q

def medal():
    """A round frame: a wreath of leaves between two mouldings, a shell on top."""
    q = Relief(400, 400); Y, X = grid(400, 400); r = np.hypot(X - 200, Y - 208)
    q.z = np.maximum(ridge(r, 124, 8, 16), ridge(r, 164, 7, 13)); q.z = np.maximum(q.z, np.where((r > 120) & (r < 168), 3.0 * K, 0))
    for k in range(22):
        for sg in (1, -1):
            a = pi / 2 + sg * (0.10 + k * (pi - 0.42) / 22); p = [(200 + 144 * math.cos(a + sg * f * 0.24), 208 + 144 * math.sin(a + sg * f * 0.24)) for f in np.linspace(0, 1, 16)]; q.leaf(p, 19, 12, 2)
    c = Relief(400, 400); c.scroll((140, 46), 25, 0.2, 1.2, 1, 9, 19, leaves=2, size=44, tail=[(196, 66), (180, 62)]); c.scroll((152, 366), 22, -0.2, 1.15, -1, 8, 18, leaves=1, size=40, tail=[(198, 358), (184, 356)]); c.mirror(); q.z = np.maximum(q.z, c.z)
    q.shell((200, 62), 50, 24, 9, pi * 1.02, pi * 1.98, base=5); q.leaf(curve([(200, 346), (200, 368), (200, 394)], 20), 22, 22, 3); return q

def bar():
    """The frame of a long bar: ends 150, middle repeats every 100 px. The trough is open (transparent)."""
    q = Relief(400, 112); Y, X = grid(112, 400); d = np.minimum(np.minimum(Y - 26, 86 - Y), np.minimum(X - 70, 330 - X)); d = np.where((Y >= 26) & (Y <= 86) & (X >= 70) & (X <= 330), d, -1)
    q.z = np.maximum(ridge(d, 7, 7, 12), 0); c = Relief(400, 112)
    for sg in (1, -1): c.scroll((40, 56 + sg * 25), 17, 0.2 * sg, 1.2, -sg, 6.5, 15, leaves=1, size=36, tail=[(84, 56 + sg * 12), (66, 56 + sg * 6)])
    c.leaf(curve([(74, 56), (44, 56), (6, 56)], 40), 24, 17, 5); c.ball((78, 56), 13, 24); c.mirror(); q.z = np.maximum(q.z, c.z); return q

def divider():
    q = Relief(1100, 100); m = 550
    q.scroll((470, 46), 24, 0.3, 1.2, -1, 9, 18, leaves=2, size=48, tail=[(546, 60), (516, 62)]); q.scroll((372, 56), 19, 0.2, 1.15, 1, 7, 16, leaves=2, size=44, tail=[(464, 66), (420, 42)])
    q.leaf(curve([(352, 54), (290, 44), (226, 52)], 50), 24, 14, 6); u = np.linspace(0, 1, 80); q.stroke(curve([(240, 51), (120, 51), (8, 51)], 80), 4.5 * (1 - u) + 1, 10 * (1 - 0.6 * u)); q.ball((222, 51), 7, 13); q.mirror()
    q.shell((m, 64), 44, 22, 9, pi * 1.05, pi * 1.95, base=5); q.leaf(curve([(m, 62), (m, 78), (m, 96)], 20), 20, 20, 3); return q

def knob():
    q = Relief(128, 128)
    for k in range(8): a = k * pi / 4; q.leaf(curve([(64 + 18 * math.cos(a), 64 + 18 * math.sin(a)), (64 + 58 * math.cos(a), 64 + 58 * math.sin(a))], 20), 20, 13, 3)
    q.ball((64, 64), 26, 26); return q

def pointer():
    q = Relief(160, 96); q.leaf(curve([(18, 48), (80, 48), (152, 48)], 40), 32, 20, 5); q.ball((20, 48), 13, 24); return q

def rose():
    """The wind rose: a ring, and a star of sixteen points, each split into a light and a dark side by its ridge."""
    q = Relief(512, 512); Y, X = grid(512, 512); r = np.hypot(X - 256, Y - 256); a = np.arctan2(X - 256, 256 - Y)
    q.z = np.maximum(ridge(r, 232, 11, 17), ridge(r, 206, 5, 9)); q.z = np.maximum(q.z, np.where((r > 200) & (r < 240), 3 * K, 0))
    for n, R, wd, z in ((8, 150, 0.17, 10), (4, 168, 0.20, 15), (0, 196, 0.24, 21)):
        for k in range(4 if n != 8 else 8):
            c = k * pi / 2 + (pi / 4 if n == 4 else 0) if n != 8 else k * pi / 4 + pi / 8
            da = (a - c + pi) % (2 * pi) - pi; al = r * np.cos(da); ac = np.abs(r * np.sin(da)); w = np.where(al < R * 0.26, al / 0.26 * wd, (R - al) / 0.74 * wd * 1.0); s = np.where((al > 0) & (al < R) & (ac < w), K * (z * (1 - ac / np.maximum(w, 1e-3)) + 4), 0); q.z = np.maximum(q.z, s)
    q.ball((256, 256), 26, 32)
    for k in range(32): b = k * pi / 16; q.ball((256 + 219 * math.sin(b), 256 - 219 * math.cos(b)), 4.5 if k % 2 else 7, 14)
    return q

def damask():
    """Silk damask, repeats every 384 px: bright = where the satin turns to the light. No light needed, tinted in the game."""
    n = 384; q = Relief(n * 3, n * 3)
    for (cx, cy) in [(n * (i + 0.5 * (k % 2)), n * 0.5 * k) for i in range(4) for k in range(7)]:
        for sd in (1, -1):
            q.stroke(curve([(cx, cy - 190), (cx + sd * 70, cy - 120), (cx + sd * 92, cy - 10), (cx + sd * 60, cy + 90), (cx, cy + 190)], 90), 7, 1); q.stroke(curve([(cx, cy - 168), (cx + sd * 54, cy - 108), (cx + sd * 72, cy - 10), (cx + sd * 44, cy + 80), (cx, cy + 160)], 90), 2.4, 1)
            q.scroll((cx + sd * 26, cy + 62), 20, pi / 2 - sd * pi / 2, 1.1, sd, 7, 1, tail=[(cx, cy + 118), (cx + sd * 22, cy + 100)]); q.leaf(curve([(cx, cy + 30), (cx + sd * 26, cy + 4), (cx + sd * 50, cy - 26)], 30), 20, 1, 4)
        q.leaf(curve([(cx, cy + 40), (cx, cy - 30), (cx, cy - 104)], 40), 36, 1, 5); q.shell((cx, cy + 40), 28, 1, 7)
        for sd in (1, -1): q.leaf(curve([(cx + sd * 92, cy - 10), (cx + sd * 112, cy - 40), (cx + sd * 118, cy - 74)], 20), 16, 1, 3)
    n *= K; z = np.clip(q.z[n:2 * n, n:2 * n] / K, 0, 1); a = np.clip(z * 3, 0, 1); rng = np.random.default_rng(3); Y, X = np.mgrid[0:n, 0:n]
    warp = 0.5 + 0.5 * np.sin(X * 2 * pi / (3 * K)); weft = 0.5 + 0.5 * np.sin(Y * 2 * pi / (3 * K)); v = 0.40 + a * (0.34 + 0.16 * z) + 0.05 * (warp * a + weft * (1 - a)) + rng.normal(0, 0.012, (n, n)); v = np.clip(v, 0, 1)
    im = bpy.data.images.new("damask", n, n); im.pixels.foreach_set(np.stack([v, v, v, np.ones_like(v)], -1)[::-1].astype(np.float32).ravel()); im.filepath_raw = os.path.join(OUT, "damask.png"); im.file_format = "PNG"; im.save()

def light():
    s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.samples = 40; s.cycles.use_denoising = True; s.render.film_transparent = True; s.view_settings.view_transform = "Standard"; s.view_settings.look = "None"; s.cycles.max_bounces = 5
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.36, 0.30, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    for at, size, power, col in (((-900, 1100, 900), 900, 3.9e7, (1, 0.90, 0.74)), ((1300, -300, 700), 700, 0.7e7, (0.62, 0.74, 1.0)), ((-200, -1400, 600), 800, 0.8e7, (1.0, 0.55, 0.32))):
        L = bpy.data.lights.new("a", "AREA"); L.size = size * K; L.energy = power * K * K; L.color = col; o = bpy.data.objects.new("a", L); o.location = [v * K for v in at]; s.collection.objects.link(o)
        import mathutils; o.rotation_euler = (-mathutils.Vector(at)).to_track_quat("-Z", "Y").to_euler()
    m = bpy.data.materials.new("gilt"); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links; b = n["Principled BSDF"]; b.inputs["Metallic"].default_value = 1.0; b.inputs["Roughness"].default_value = 0.30
    no = n.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 0.035 / K; no.inputs["Detail"].default_value = 8; tc = n.new("ShaderNodeTexCoord"); l.new(tc.outputs["Object"], no.inputs["Vector"])
    ge = n.new("ShaderNodeNewGeometry"); r = n.new("ShaderNodeValToRGB"); r.color_ramp.elements[0].position = 0.40; r.color_ramp.elements[0].color = (0.30, 0.07, 0.03, 1); r.color_ramp.elements[1].position = 0.485; r.color_ramp.elements[1].color = (0.80, 0.49, 0.17, 1); l.new(ge.outputs["Pointiness"], r.inputs[0])  # bole showing in the hollows
    mx = n.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.inputs[0].default_value = 0.25; l.new(r.outputs[0], mx.inputs[6]); r2 = n.new("ShaderNodeValToRGB"); r2.color_ramp.elements[0].position = 0.42; r2.color_ramp.elements[0].color = (0.55, 0.27, 0.08, 1); r2.color_ramp.elements[1].color = (0.92, 0.64, 0.28, 1); l.new(no.outputs[0], r2.inputs[0]); l.new(r2.outputs[0], mx.inputs[7]); ao = n.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 16.0 * K; deep = n.new("ShaderNodeMapRange"); deep.inputs[1].default_value = 0.35; deep.inputs[2].default_value = 0.92; deep.inputs[3].default_value = 0.42; l.new(ao.outputs["AO"], deep.inputs[0]); sh = n.new("ShaderNodeVectorMath"); sh.operation = "SCALE"; l.new(mx.outputs[2], sh.inputs[0]); l.new(deep.outputs[0], sh.inputs["Scale"]); l.new(sh.outputs[0], b.inputs["Base Color"])
    ro = n.new("ShaderNodeMapRange"); ro.inputs[3].default_value = 0.22; ro.inputs[4].default_value = 0.46; l.new(no.outputs[0], ro.inputs[0]); l.new(ro.outputs[0], b.inputs["Roughness"]); return m

def render(name, q, mat):
    z = q.z.copy(); mask = z > 0.8 * K
    for _ in range(1): z = (z * 4 + np.roll(z, 1, 0) + np.roll(z, -1, 0) + np.roll(z, 1, 1) + np.roll(z, -1, 1)) / 8
    h, w = z.shape; Y, X = np.mgrid[0:h, 0:w]; co = np.stack([X - w / 2 + 0.5, h / 2 - Y - 0.5, z], -1).reshape(-1, 3).astype(np.float32)
    keep = mask[:-1, :-1] | mask[1:, :-1] | mask[:-1, 1:] | mask[1:, 1:]; i = (np.arange(h * w).reshape(h, w)[:-1, :-1])[keep]; f = np.stack([i, i + w, i + w + 1, i + 1], 1)
    me = bpy.data.meshes.new(name); me.vertices.add(len(co)); me.vertices.foreach_set("co", co.ravel()); me.loops.add(f.size); me.loops.foreach_set("vertex_index", f.ravel()); me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(0, f.size, 4)); me.update(); me.validate(); me.shade_smooth(); me.materials.append(mat)
    o = bpy.data.objects.new(name, me); s = bpy.context.scene; s.collection.objects.link(o)
    c = bpy.data.cameras.new("c"); c.type = "ORTHO"; c.ortho_scale = max(w, h); c.clip_end = 5000 * K; co_ = bpy.data.objects.new("c", c); co_.location = (0, 0, 1000 * K); s.collection.objects.link(co_); s.camera = co_
    s.render.resolution_x, s.render.resolution_y = w, h; s.render.filepath = os.path.join(OUT, name + ".png"); s.render.image_settings.color_mode = "RGBA"; bpy.ops.render.render(write_still=True); bpy.data.objects.remove(o); bpy.data.objects.remove(co_)

def even(name, corner, step, bead):
    """The light drifts along an edge: evened out over the piece that repeats (and into the corners), or every repeat shows."""
    band = (24 if corner < 200 else 60) * K; corner, step, bead, fade = corner * K, step * K, bead * K, 90 * K
    im = bpy.data.images.load(os.path.join(OUT, name + ".png")); w, h = im.size; a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(h, w, 4)
    for ax in (0, 1):
        for sl in (slice(0, band), slice(-band, None)):
            b = a[:, sl] if ax == 0 else a[sl]; n = b.shape[ax]; m = b[..., :3].mean(axis=(1 - ax, 2)); k = np.ones(bead) / bead; m = np.convolve(np.pad(m, bead, mode="edge"), k, "same")[bead:-bead]
            goal = m[corner:corner + step].mean(); g = goal / np.maximum(m, 1e-3); u = np.arange(n); ramp = np.clip(np.minimum(u - (corner - fade), (corner + step + fade) - u) / fade, 0, 1); g = 1 + (g - 1) * ramp
            b[..., :3] *= g[:, None, None] if ax == 0 else g[None, :, None]
    im.pixels.foreach_set(np.clip(a, 0, 1).ravel()); im.save()

bpy.ops.wm.read_factory_settings(use_empty=True); os.makedirs(OUT, exist_ok=True)
if not ONLY or "damask" in ONLY: damask(); print("made damask", flush=True)
gold = light()
for f in (page, crest, slim, plate, medal, bar, divider, knob, pointer, rose):
    if not ONLY or f.__name__ in ONLY: render(f.__name__, f(), gold); print("made", f.__name__, flush=True)
for n, c, st, b in (("page", 352, 320, 20), ("slim", 120, 144, 12)):
    if not ONLY or n in ONLY: even(n, c, st, b)
