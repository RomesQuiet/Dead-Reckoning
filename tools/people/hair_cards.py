"""Hair we draw ourselves: four pictures of locks, and the strips ("cards") that wear them. A picture holds eight upright
locks side by side, roots at the top: two full, two thinner, two loose, two of a few single hairs. Every lock is made of
strands, each of some twenty hairs that run together towards the tip (2026-12-29: hairs were strewn evenly before, and from a
step away they averaged out to a flat ribbon). R = a hair's own shade, G = how deep it lies in the lock, B = which way its
side of the strand faces (0.5 = straight out), A = cover. Root to tip is the picture's own height (UV.y).
Pictures: 0 straight, 1 wavy, 2 short and coarse (beards, cropped heads), 3 coils."""
import numpy as np, math

KINDS = ("straight", "wavy", "coarse", "coil")


def picture(n, kind):
    r = np.random.default_rng(11 + KINDS.index(kind)); w = n // 8; ys = np.arange(n) / (n - 1)
    img = np.zeros((n, n, 4), np.float32); img[..., 0] = .5; img[..., 1] = .35; img[..., 2] = .5; depth = np.full((n, n), -9.0)
    strands = {"straight": (13, 12, 9, 8, 6, 5, 3, 2), "wavy": (12, 11, 9, 8, 6, 5, 3, 2), "coarse": (22, 20, 16, 15, 12, 10, 7, 5), "coil": (12, 12, 9, 9, 7, 6, 4, 3)}[kind]
    hairs = {"straight": 22, "wavy": 20, "coarse": 2, "coil": 13}[kind]
    for lock in range(8):
        m = strands[lock]; few = lock >= 6; lw, lp, lf = r.uniform(.010, .030) * (2.2 if kind == "wavy" else 1), r.uniform(0, 6.28), r.uniform(4, 7)
        at = (np.arange(m) + .5) / m * 2 - 1 + r.normal(0, .35 / m, m)     # the strands side by side, then drawn in by the lock
        for s in range(m):
            big = r.uniform(.75, 1.3) * .43 / max(m, 5) * (2.1 if not few else 1.0) * (.55 if kind == "coarse" else 1); x0 = at[s] * .36; x1 = x0 * r.uniform(.35, .85) + r.normal(0, .035)
            z0 = r.uniform(0, 1); shade0 = np.clip(r.normal(.5, .20), .08, .95); end0 = 1 - abs(r.normal(0, .15)) if not few else r.uniform(.55, 1.0)
            if kind == "coarse": end0 = r.uniform(.45, 1.0); x1 = x0 + r.normal(0, .12)
            if kind == 'coil': x1 = x0 + r.normal(0, .05); end0 = 1 - abs(r.normal(0, .22))
            wave = {"straight": r.uniform(0, .010), "wavy": r.uniform(.022, .042), "coarse": r.uniform(0, .04), "coil": r.uniform(.06, .13)}[kind]
            fr = {"straight": 8, "wavy": lf * 1.8, "coarse": r.uniform(2, 5), "coil": r.uniform(30, 48)}[kind]; ph = lp + r.normal(0, .5) if kind == "wavy" else r.uniform(0, 6.28)
            for k in range(hairs if not few else max(hairs // 5, 2)):
                u = r.uniform(-1, 1); up = math.sqrt(1 - u * u) if r.uniform() < .75 else 0.0          # round the strand: the ones beneath are seen between
                end = min(1.0, end0 * r.uniform(.80, 1.06)); fly = r.normal(0, .05) if r.uniform() < .07 else 0.0
                start = r.uniform(0, 1) ** 1.5 * (.10 if lock < 4 else .24) * (1.6 if kind == 'coarse' else 1)  # (hairs leave the skin one by one: no lock begins in a straight line)
                t = ys[(ys <= end) & (ys >= start)]; j = t ** .85; draw = 1 - (.72 if kind != 'coil' else .12) * (t / end) ** 1.6                    # wide at the root, together at the tip
                x = (.5 + x0 * (1 - j) + x1 * j + u * big * draw + fly * t * t + wave * np.sin(t * fr + ph) * np.minimum(t * 5, 1) + lw * np.sin(t * lf + lp)) * w
                thick = r.uniform(.60, .95) * (1.35 if kind == "coarse" else 1.0) * n / 1024; th = np.maximum(thick * (1 - .75 * (t / end) ** 3) * np.clip((t - start) * 30 + .4, 0, 1), .32)
                q = np.floor(x)[:, None] + np.arange(-2, 4)[None]; c_ = np.clip(th[:, None] + .5 - np.abs(q - x[:, None]), 0, 1); ok = (c_ > 0) & (q >= 1) & (q <= w - 2)
                yy, kk = np.nonzero(ok); row = np.searchsorted(ys, t[0]); X = lock * w + q[yy, kk].astype(int); cv = c_[yy, kk]; yy = yy + row; z = z0 * .55 + up * .45
                top = (z >= depth[yy, X]) | (img[yy, X, 3] < .45); Y, XX = yy[top], X[top]
                img[Y, XX, 0] = np.clip(shade0 + r.normal(0, .13), .04, .98); img[Y, XX, 1] = .12 + .88 * (z0 * .45 + up * .55); img[Y, XX, 2] = .5 + .42 * u * (1 if up else .4)
                depth[Y, XX] = np.maximum(z, depth[Y, XX]); img[yy, X, 3] = np.maximum(img[yy, X, 3], cv)
    # bleed the values outward under the cover, so that lighter copies of the picture don't mix in the empty ground
    have = img[..., 3] > .2; a = img[..., :3] * have[..., None]; c = have.astype(np.float32)
    for step in (1, 2, 4, 8):
        b, e = a.copy(), c.copy()
        for dx in (-step, step): b += np.roll(a, dx, 1); e += np.roll(c, dx, 1)
        a, c = b, e
    img[..., :3] = np.where(have[..., None], img[..., :3], np.where(c[..., None] > 0, a / np.maximum(c[..., None], 1e-6), img[..., :3]))
    return img


def cards(lines, ups, wide, lock, kind=0, v0=0.0, v1=1.0, cup=.35, across=(-1, 0, 1)):
    """One strip along each line of points (root first): (points, faces, picture places). ups = which way is outward, one per
    line or one per point; lock = which lock of the picture for each line; kind = which picture (goes into the whole part of u)."""
    v, f, uv = [], [], []; c = len(across)  # (a short strip needs no middle)
    for i, (l, u) in enumerate(zip(lines, ups)):
        l = np.asarray(l, float); m = len(l); t = np.gradient(l, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9); k = len(v); wd = wide[i] if np.ndim(wide) else wide; u = np.asarray(u, float); K = kind[i] if np.ndim(kind) else kind
        flip = 1 if (i * 7919) % 2 else -1
        for j in range(m):
            uj = u if u.ndim == 1 else u[j]; s = np.cross(t[j], uj); s /= max(np.linalg.norm(s), 1e-9); g = j / (m - 1); w = wd * (1 - .18 * g)
            for a in across:
                v.append(l[j] + s * a * w / 2 - uj * abs(a) * w * cup * .5); uv.append([K + (lock[i % len(lock)] + .5 + flip * a * .46) / 8, 1 - (v0 + (v1 - v0) * g)])
        for j in range(m - 1):
            for a in range(c - 1): f.append([k + j * c + a, k + (j + 1) * c + a, k + (j + 1) * c + a + 1, k + j * c + a + 1])
    return np.array(v), f, np.array(uv)


def shaded(v, tris, up, seed=2):
    """How open each point of a head of hair is (1 on top, towards 0 under many others): what a lock is seen by."""
    from mathutils.bvhtree import BVHTree  # (Blender's)
    unit = lambda x: x / max(np.linalg.norm(x), 1e-9); tree = BVHTree.FromPolygons(v.tolist(), tris.tolist()); r = np.random.default_rng(seed); out = np.zeros(len(v)); rays = 5
    for i in range(len(v)):
        for _ in range(rays):
            q = unit(up[i] + r.normal(0, .45, 3)); o = v[i] + up[i] * .0011; left = .045; hits = 0
            while left > .001 and hits < 6:
                at = tree.ray_cast(o.tolist(), q.tolist(), left)
                if at[0] is None: break
                hits += 1; o = np.array(at[0]) + q * .0006; left -= at[3] + .0006
            out[i] += math.exp(-.42 * hits) / rays
    return out
