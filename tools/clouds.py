"""The clouds' own picture (assets/textures/baked/clouds.png, read by src/view/sky.gdshader): noise that repeats without a
seam. R: where clouds gather (soft, wide), G: their round heaps, B: the fine curls that eat at the edges, A: high thin streaks.
Made by this script alone: nobody else's picture. python clouds.py <repo>"""
import sys, os, numpy as np
import OpenImageIO as oiio
N = 1024; rng = np.random.default_rng(12)
Y, X = np.meshgrid((np.arange(N) + .5) / N, (np.arange(N) + .5) / N, indexing="ij")


def cells(n, x=X, y=Y):
    """1 in the middle of a cell, 0 far from every middle (n x n cells, repeating)."""
    pt = rng.random((n, n, 2)); fx, fy = x * n, y * n; ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int); best = np.full(x.shape, 9.)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            q = pt[(iy + dy) % n, (ix + dx) % n]; best = np.minimum(best, (ix + dx + q[..., 0] - fx) ** 2 + (iy + dy + q[..., 1] - fy) ** 2)
    return 1 - np.clip(np.sqrt(best), 0, 1)


def soft(n, x=X, y=Y):
    """Gradient noise, about -1..1 (repeating)."""
    a = rng.random((n, n)) * 2 * np.pi; g = np.stack([np.cos(a), np.sin(a)], -1); fx, fy = x * n, y * n; ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int); tx, ty = fx - ix, fy - iy
    s = lambda t: t * t * t * (t * (t * 6 - 15) + 10); v = lambda dx, dy: (g[(iy + dy) % n, (ix + dx) % n] * np.stack([tx - dx, ty - dy], -1)).sum(-1)
    u, w = s(tx), s(ty); return 1.5 * ((v(0, 0) * (1 - u) + v(1, 0) * u) * (1 - w) + (v(0, 1) * (1 - u) + v(1, 1) * u) * w)


def layers(f, n, k, gain=.5, **q):
    return sum(f(n * 2 ** i, **q) * gain ** i for i in range(k)) / sum(gain ** i for i in range(k))


def spread(a):
    """Even out: every value as common as any other (a threshold t then covers 1 - t of the sky)."""
    o = np.empty(a.size); o[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size); return o.reshape(a.shape)


wide = spread(layers(soft, 4, 5, .55))
heaps = layers(cells, 7, 4, .52); heaps = (heaps - heaps.min()) / (heaps.max() - heaps.min())
curls = layers(cells, 22, 4, .55); curls = (curls - curls.min()) / (curls.max() - curls.min())
wx, wy = X + .05 * layers(soft, 3, 4), Y + .09 * layers(soft, 3, 4); streak = 1 - np.abs(sum(soft(n, wx % 1, (wy % 1)) * k for n, k in ((3, .6), (6, .3), (12, .18)))); fine = layers(soft, 24, 4, .6, x=(X * 1.0) % 1, y=(Y * 4) % 1)
high = spread(streak * .8 + .22 * fine + .3 * layers(soft, 2, 3))
im = np.stack([wide, heaps, curls, high], -1).astype(np.float32); out = os.path.join(sys.argv[1], "assets/textures/baked/clouds.png")
sp = oiio.ImageSpec(N, N, 4, oiio.UINT8); sp.attribute("oiio:UnassociatedAlpha", 1); b = oiio.ImageBuf(sp); b.set_pixels(oiio.ROI(), np.ascontiguousarray(im)); assert b.write(out), b.geterror(); print(out, im.reshape(-1, 4).mean(0).round(2))
