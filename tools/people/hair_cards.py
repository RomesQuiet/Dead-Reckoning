"""Hair we draw ourselves (2026-12-26, all of it: before, heads wore MakeHuman's wig-like meshes): four pictures of locks,
and the strips ("cards") that wear them. A picture holds eight upright locks side by side, roots at the top: two full,
two thinner, two loose, two of a few single hairs. R = a hair's own shade, G = how deep it lies in the lock, B = root to
tip, A = cover. Pictures: 0 straight, 1 wavy, 2 short and coarse (beards, cropped heads), 3 coils."""
import numpy as np, math

KINDS = ("straight", "wavy", "coarse", "coil")


def picture(n, kind):
    r = np.random.default_rng(11 + KINDS.index(kind)); w = n // 8; ys = np.arange(n) / (n - 1)
    img = np.zeros((n, n, 4), np.float32); img[..., :2] = .5; img[..., 2] = ys[:, None]; depth = np.full((n, n), -1.0)
    many = {"straight": (210, 210, 130, 130, 70, 60, 22, 14), "wavy": (190, 190, 120, 120, 66, 58, 22, 14), "coarse": (40, 36, 27, 25, 18, 16, 9, 6), "coil": (150, 150, 100, 100, 60, 50, 24, 16)}[kind]
    for lock in range(8):
        clumps = r.uniform(-.34, .34, 7 if lock < 4 else 5)                     # hairs run together in finer locks inside the lock
        lw = r.uniform(.010, .040) * (2.6 if kind == "wavy" else 1); lp = r.uniform(0, 6.28); lf = r.uniform(6, 9)
        for k in range(many[lock]):
            z = r.uniform(0, 1); c = clumps[r.integers(len(clumps))]
            x0 = r.uniform(-.40, .40); x1 = c + r.normal(0, .045)
            if kind == "coarse": x1 = x0 + r.normal(0, .10); end = r.uniform(.40, 1.0)
            else: end = min(1.0, 1.0 - abs(r.normal(0, .16)) if lock < 6 else r.uniform(.5, 1.0))
            wave, ph, fr = {"straight": (r.uniform(0, .010), r.uniform(0, 6.28), 9), "wavy": (r.uniform(.03, .055), lp + r.normal(0, .5), lf * 1.7), "coarse": (r.uniform(.0, .05), r.uniform(0, 6.28), r.uniform(3, 7)), "coil": (r.uniform(.07, .16), r.uniform(0, 6.28), r.uniform(34, 60))}[kind]
            thick = r.uniform(.75, 1.35) * (1.55 if kind == "coarse" else 1.0) * n / 1024; shade = np.clip(r.normal(.5, .18), .1, .95)
            t = ys[ys <= end]; j = t ** .8; x = (.5 + x0 * (1 - j) + x1 * j + wave * np.sin(t * fr + ph) * np.minimum(t * 6, 1) + lw * np.sin(t * lf + lp)) * w
            th = np.maximum(thick * (1 - .72 * (t / end) ** 3), .45); m = int(math.ceil(thick)) + 1; q = np.floor(x)[:, None] + np.arange(-m, m + 1)[None]
            c_ = np.clip(th[:, None] + .5 - np.abs(q - x[:, None]), 0, 1); ok = (c_ > 0) & (q >= 1) & (q <= w - 2); yy, kk = np.nonzero(ok); X = lock * w + q[yy, kk].astype(int); cv = c_[yy, kk]; e = 1 - np.abs(q[yy, kk] - x[yy]) / (th[yy] + .5)
            old = depth[yy, X]; top = (z >= old) | (img[yy, X, 3] < .5); Y, XX = yy[top], X[top]
            img[Y, XX, 0] = shade * .72 + e[top] * .28; img[Y, XX, 1] = .22 + z * .78; depth[Y, XX] = np.maximum(z, old[top]); img[yy, X, 3] = np.maximum(img[yy, X, 3], cv)
    return img


def cards(lines, ups, wide, lock, kind=0, v0=0.0, v1=1.0, cup=.35):
    """One strip along each line of points (root first): (points, faces, picture places). ups = which way is outward, one per
    line or one per point; lock = which lock of the picture for each line; kind = which picture (goes into the whole part of u)."""
    v, f, uv = [], [], []
    for i, (l, u) in enumerate(zip(lines, ups)):
        l = np.asarray(l, float); m = len(l); t = np.gradient(l, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9); k = len(v); wd = wide[i] if np.ndim(wide) else wide; u = np.asarray(u, float); K = kind[i] if np.ndim(kind) else kind
        flip = 1 if (i * 7919) % 2 else -1
        for j in range(m):
            uj = u if u.ndim == 1 else u[j]; s = np.cross(t[j], uj); s /= max(np.linalg.norm(s), 1e-9); g = j / (m - 1); w = wd * (1 - .18 * g)
            for a in (-1, 0, 1):
                v.append(l[j] + s * a * w / 2 - uj * abs(a) * w * cup * .5); uv.append([K + (lock[i % len(lock)] + .5 + flip * a * .46) / 8, 1 - (v0 + (v1 - v0) * g)])
        for j in range(m - 1):
            for a in (0, 1): f.append([k + j * 3 + a, k + (j + 1) * 3 + a, k + (j + 1) * 3 + a + 1, k + j * 3 + a + 1])
    return np.array(v), f, np.array(uv)
