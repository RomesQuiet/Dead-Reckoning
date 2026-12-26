"""Strands we draw ourselves: a picture of locks of hair for beards, moustaches and queues, and those pieces."""
import numpy as np, math


def picture(n):
    """R strands, G lights and darks, B root to tip, A cover. Eight upright locks side by side: 0-2 full (queues), 3-5 loose (beards), 6-7 thin."""
    r = np.random.default_rng(11); img = np.zeros((n, n, 4), np.float32); img[..., :2] = .5; img[..., 2] = np.linspace(0, 1, n)[:, None]
    depth = np.full((n, n), -1.0); w = n // 8; ys = np.arange(n) / (n - 1)
    for lock in range(8):
        many = (240, 240, 220, 74, 64, 56, 34, 28)[lock]
        for k in range(many):
            x0 = r.normal(0, .19) if lock < 3 else r.uniform(-.40, .40); x1 = x0 * (.55 if lock < 3 else .8) + r.normal(0, .10); bow = r.normal(0, .06); wave = r.uniform(0, .025); ph = r.uniform(0, 6.28); end = min(1.0, r.uniform(.62, 1.02) if lock < 3 else r.uniform(.35, 1.0)); thick = r.uniform(.8, 1.7) * (1.0 if lock < 3 else 1.55) * n / 1024; shade = r.uniform(.25, .85); z = r.uniform(0, 1)
            t = ys[ys <= end]; x = (.5 + (x0 + (x1 - x0) * t ** 1.4 + bow * np.sin(t * 3.1) + wave * np.sin(t * 14 + ph))) * w
            for y in range(len(t)):
                th = thick * (1 - .75 * (t[y] / end) ** 3); a = max(int(math.floor(x[y] - th)), 1); b = min(int(math.ceil(x[y] + th)), w - 2)
                for q in range(a, b + 1):
                    c = min(max(th + .5 - abs(q - x[y]), 0), 1)
                    if c <= 0: continue
                    X = lock * w + q; e = 1 - abs(q - x[y]) / (th + .5)
                    if z >= depth[y, X] or img[y, X, 3] < .5:
                        img[y, X, 0] = shade * .6 + e * .4; img[y, X, 1] = .35 + z * .4; depth[y, X] = max(z, depth[y, X])
                    img[y, X, 3] = max(img[y, X, 3], c)
    return img


def cards(lines, ups, wide, lock, v0=0.0, v1=1.0, cup=.35):
    """One card along each line of points (root first): (points, faces, picture places). lock = which lock(s) of the picture."""
    v, f, uv = [], [], []
    for i, (l, u) in enumerate(zip(lines, ups)):
        l = np.asarray(l, float); m = len(l); t = np.gradient(l, axis=0); t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9); k = len(v); L = lock[i % len(lock)]; wd = wide[i] if np.ndim(wide) else wide
        for j in range(m):
            s = np.cross(t[j], u); s /= max(np.linalg.norm(s), 1e-9); g = j / (m - 1); w = wd * (1 - .25 * g)
            for a in (-1, 0, 1):
                v.append(l[j] + s * a * w / 2 - np.asarray(u) * abs(a) * w * cup * .5); uv.append([(L + .5 + a * .46) / 8, 1 - (v0 + (v1 - v0) * g)])
        for j in range(m - 1):
            for a in (0, 1): f.append([k + j * 3 + a, k + (j + 1) * 3 + a, k + (j + 1) * 3 + a + 1, k + j * 3 + a + 1])
    return np.array(v), f, np.array(uv)
