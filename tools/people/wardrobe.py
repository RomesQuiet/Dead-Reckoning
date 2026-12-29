"""The clothes themselves (age of sail, about 1700-1750), each a short recipe for tailor.py.
blender -b --factory-startup --python wardrobe.py -- <out folder> <m|f> <name,name,...|all>
Slots (which fabric and dye a face takes, chosen per person in the game): 0 main cloth, 1 second cloth (cuffs, lining,
trimming), 2 leather, 3 metal, 4 bone or wood."""
import sys, os, math, numpy as np, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts, tailor as T
from tailor import Cut, Dummy, BVHTree

SIZE = 1024
S01 = lambda x, a, b: np.clip((np.asarray(x, float) - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))  # smooth step
ring_of = lambda c, test: next(r for r in c.loops() if test(c.v[r]))


class Trim:
    """Little solid things sewn on: buttons, buckles, cords, soles. They take plain light, not the fold picture."""
    def __init__(self):
        self.v, self.f, self.slot, self.at = [], [], [], []

    def add(self, v, f, slot, at=None):
        k = len(self.v)
        self.v += [np.asarray(p, float) for p in v]; self.f += [[a + k for a in x] for x in f]; self.slot += [slot] * len(f)
        self.at += [None if at is None else np.asarray(at, float)] * len(v)  # `at`: the point it is sewn to (moves with it, whole)

    def disc(self, p, n, r, h=.35, seg=10, slot=3):
        n = n / np.linalg.norm(n); a = np.cross(n, [.2, 1, .1]); a /= np.linalg.norm(a); b = np.cross(n, a)
        ang = np.arange(seg) * 2 * np.pi / seg
        rim = [p + (a * math.cos(t) + b * math.sin(t)) * r for t in ang]; mid = [p + (a * math.cos(t) + b * math.sin(t)) * r * .72 + n * r * h for t in ang]
        v = rim + mid + [p + n * r * h * 1.15]; m = seg
        self.add(v, [[i, (i + 1) % m, m + (i + 1) % m, m + i] for i in range(m)] + [[m + i, m + (i + 1) % m, 2 * m] for i in range(m)], slot, p)

    def tube(self, line, r, seg=6, slot=0, closed=False, flat=1.0, up=None, ends=True):
        """A cord or a rolled cloth along `line` (n,3); r = one radius or one per point; flat < 1 squashes it."""
        line = np.asarray(line, float); n = len(line); r = np.broadcast_to(r, n)
        tan = np.gradient(line, axis=0) if not closed else np.roll(line, -1, 0) - np.roll(line, 1, 0)
        tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-9)
        v = []; ref = np.array([0, 1, 0.0]) if up is None else np.asarray(up, float)
        for i in range(n):
            u = ref if np.ndim(ref) == 1 else ref[i]
            a = np.cross(tan[i], u); a /= max(np.linalg.norm(a), 1e-9); b = np.cross(a, tan[i])
            for k in range(seg):
                t = 2 * np.pi * k / seg
                v.append(line[i] + (a * math.cos(t) + b * math.sin(t) * flat) * r[i])
        f = [[i * seg + k, i * seg + (k + 1) % seg, ((i + 1) % n) * seg + (k + 1) % seg, ((i + 1) % n) * seg + k] for i in range(n if closed else n - 1) for k in range(seg)]
        if ends and not closed:
            f += [[k for k in range(seg - 1, -1, -1)][:4], [(n - 1) * seg + k for k in range(seg)][:4]] if seg == 4 else [[0, k + 1, k] for k in range(1, seg - 1)] + [[(n - 1) * seg, (n - 1) * seg + k, (n - 1) * seg + k + 1] for k in range(1, seg - 1)]
        self.add(v, f, slot)

    def sheet(self, grid, slot=0, thick=0.0):
        """A panel given as rows of points; `thick` closes it into a slab."""
        g = np.asarray(grid, float); h, w = g.shape[:2]
        idx = lambda i, j: i * w + j
        f = [[idx(i, j), idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1)] for i in range(h - 1) for j in range(w - 1)]
        if thick:
            n = parts.normals(g.reshape(-1, 3), parts.triangles(f, g.reshape(-1, 3))).reshape(h, w, 3)
            b = g - n * thick; k = h * w
            v = np.concatenate([g.reshape(-1, 3), b.reshape(-1, 3)])
            f += [[k + x for x in reversed(q)] for q in list(f)]
            edge = [idx(0, j) for j in range(w)] + [idx(i, w - 1) for i in range(1, h)] + [idx(h - 1, j) for j in range(w - 2, -1, -1)] + [idx(i, 0) for i in range(h - 2, 0, -1)]
            f += [[edge[(i + 1) % len(edge)], edge[i], k + edge[i], k + edge[(i + 1) % len(edge)]][::-1] for i in range(len(edge))]
            self.add(v, f, slot)
        else:
            self.add(g.reshape(-1, 3), f, slot)


def eased(d, c, how):
    """Moves the pattern off the skin by how(part, a, y, point) metres."""
    e = how(c.part, c.a, c.v[:, 1], c.v)
    c.v = c.v + c.n * np.asarray(e)[:, None]
    return c


_grid = np.random.default_rng(8).uniform(-1, 1, (64, 64))
def _noise(x, y):
    """Smooth noise over the plane, about -1..1."""
    i, j = np.floor(x).astype(int), np.floor(y).astype(int); u, v = x - i, y - j; u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v); g = lambda a, b: _grid[(i + a) % 64, (j + b) % 64]
    return (g(0, 0) * (1 - u) + g(1, 0) * u) * (1 - v) + (g(0, 1) * (1 - u) + g(1, 1) * u) * v

def _ridge(x, y, seed=0.0):
    """Folds that run along y: sharp crests, wide soft valleys, forking and dying out here and there. 0..1"""
    wx = x + .38 * _noise(x * .45 + seed, y * .8 + 7.1 + seed) + .16 * _noise(x * 1.3 + 3, y * 2.1 + seed); a = 1 - np.abs(_noise(wx + seed * 3.7, y * .33 + seed)) * 2.1; b = 1 - np.abs(_noise(wx * 1.9 + 11, y * .6 + seed * 1.3)) * 2.1
    return np.clip(a, 0, 1) ** 1.7 * .7 + np.clip(b, 0, 1) ** 1.7 * .3


def creases(d, v, n, part, a, how):
    """How far cloth stands out in the folds that wearing makes, which no draping over a still dummy gives: rings inside the
    elbow and behind the knee, pulls from the armpit, gathers over the waist, long folds down sleeves and legs, creases that
    spread from the crotch. how = metres for each: {limb, joint, pit, waist, crotch, body}. (2026-12-29: coats were balloons.)"""
    out = np.zeros(len(v)); j = d.j; g = lambda k: how.get(k, 0.0)
    for k, (s, chain) in enumerate((("l", ("upperarm_", "lowerarm_", "hand_")), ("r", ("upperarm_", "lowerarm_", "hand_")), ("l", ("thigh_", "calf_", "foot_")), ("r", ("thigh_", "calf_", "foot_")))):
        P, Q, R = (j[c + s] for c in chain); on = S01(np.where(part == k + 1, 1.0, 0.0), 0, 1); m = part == k + 1
        if not m.any(): continue
        up, lo = unit(Q - P), unit(R - Q); leg = k > 1; w = v[m]; low = ((w - Q) @ lo) > 0; ax = np.where(low[:, None], lo, up); along = np.where(low, (w - Q) @ lo, (w - Q) @ up); c = Q + ax * along[:, None]; q = unit(w - c)
        front = np.array([0, 0, 1.0]); side = np.array([1.0 if s == "l" else -1.0, 0, 0]); inner = -front if leg else unit(front * .85 - side * .5); f1 = unit(inner - up * (inner @ up)); f2 = np.cross(up, f1); th = np.arctan2(q @ f2, q @ f1); sd = 3.1 * k + (1 if leg else 0)
        # rings at the joint: close together inside the bend, running together to nothing outside it
        near = np.exp(-(along / (.105 if leg else .080)) ** 2); inside = S01(np.cos(th), -.75, .55); fan = along * (1 + .55 * (1 - np.cos(th))) + .012 * np.sin(th * 1.5 + sd)
        r1 = _ridge(fan * 46 if leg else fan * 60, th * 1.1, sd) * near * inside
        # long folds: they wind slowly round the limb
        r2 = _ridge(th * 1.5 + along * (4.5 if leg else 9) * (1 if s == "l" else -1), along * 5, sd + 5) * (.35 + .65 * S01(np.abs(along), .02, .12))
        # cloth pushed together above the cuff or the foot
        end = np.linalg.norm(R - Q); r3 = _ridge((along + .010 * np.sin(th * 2 + sd)) * 42, th * .9, sd + 9) * S01(along, end * .52, end * .80) * (1 - S01(along, end * .92, end * 1.02))
        top = np.linalg.norm(Q - P); start = S01(along, -top * .98, -top * .72)
        out[m] = (r1 * g("joint") + r2 * g("limb") + r3 * g("joint") * .75) * (start if not leg else 1)
    trunk = part == 0; w = v[trunk]
    if trunk.any():
        o = np.zeros(len(w))
        for s, x in (("l", 1), ("r", -1)):  # pulls that fan out from the armpit, over chest and back
            pit = j["upperarm_" + s] + [.012 * x, -.070, 0]; q = w - pit; r = np.hypot(q[:, 0], q[:, 1]);  # (as seen from in front: the point they come from lies under the arm, never on the back)
            ang = np.arctan2(q[:, 1], -q[:, 0] * x); o += _ridge(ang * 3.4 + r * 3, r * 6 + (w[:, 2] > 0) * 9, 2.2 + x) * S01(r, .035, .085) * (1 - S01(r, .09, .20)) * .7 * g("pit")
        turn = np.arctan2(w[:, 0], w[:, 2] - j["spine_02"][2]); up = w[:, 1] - d.waist
        o += _ridge(turn * 7.5 + .6 * _noise(up * 9, turn), up * 7, 6.4) * S01(up, -.05, .07) * (1 - S01(up, .10, .28)) * g("waist") + _ridge(turn * 3.2, up * 3, 1.7) * g("body")
        if g("crotch"):
            q = w - np.array([0, d.crotch, 0]); r = np.hypot(q[:, 0], q[:, 1]); ang = np.arctan2(q[:, 1], np.abs(q[:, 0])); o += _ridge(ang * 5, r * 7 + np.sign(w[:, 0]) * 3, 8.8) * S01(r, .02, .07) * (1 - S01(r, .13, .24)) * g("crotch")
        out[trunk] = o
    return out


def lined(v, f1, pos, uv, tris, slot, weld, src, slots):
    """Cloth has an edge you can see: every open rim is turned in, 2.6 mm thick and a finger wide. -> what bake() adds: (points,
    picture places, triangles, slots, the welded number of the rim point each belongs to)."""
    c = Cut(v, f1); V, UV, T_, S_, H = [], [], [], [], []; nn = parts.normals(v, parts.triangles(f1, v)); nb = {}
    for x in f1:
        for i in range(len(x)):
            nb.setdefault(x[i], set()).update(x)
    at = {}  # a drawn point for each welded one
    for i, w in enumerate(src): at.setdefault(int(w), i)
    there = {(x[i], x[(i + 1) % len(x)]) for x in f1 for i in range(len(x))}
    for ring in c.loops():
        if len(ring) < 6: continue
        m = len(ring); rim = set(ring); k = len(V); k0 = len(pos)
        closed = (ring[-1], ring[0]) in there or (ring[0], ring[-1]) in there; inn = []
        for i in ring:
            o = [a for a in nb[i] if a not in rim]; t = np.mean([v[a] for a in o], 0) - v[i] if o else np.zeros(3); t = t - nn[i] * (t @ nn[i]); inn.append((unit(t), (np.mean([uv[at[a]] for a in o], 0) if o else uv[at[i]]), max(np.linalg.norm(t), .004)))
        inn2 = [unit(inn[a - 1][0] + 2 * inn[a][0] + inn[(a + 1) % m][0]) for a in range(m)]
        for i, (t, u, l), t2 in zip(ring, inn, inn2):
            for off, deep in ((.0026, .0004), (.0030, .012)):
                V.append(v[i] - nn[i] * off + t2 * deep); UV.append(uv[at[i]] + (u - uv[at[i]]) * min(deep / l, .9)); H.append(i)
        for a in range(m if closed else m - 1):
            b = (a + 1) % m; ra, rb = at[ring[a]], at[ring[b]]; pa, pb = k0 + k + a * 2, k0 + k + b * 2; sl = 7 if slots.get(ring[a], 0) == 1 else 6
            q = [[rb, ra, pa, pb], [pb, pa, pa + 1, pb + 1]] if (ring[a], ring[b]) in there else [[ra, rb, pb, pa], [pa, pb, pb + 1, pa + 1]]
            for x in q: T_ += [[x[0], x[1], x[2]], [x[0], x[2], x[3]]]; S_ += [sl, sl]
    return np.array(V).reshape(-1, 3), np.array(UV).reshape(-1, 2), np.array(T_, int).reshape(-1, 3), np.array(S_, int), np.array(H, int)


def bake(d, name, c, out, sim=None, under=(), trim=None, gap=.003, layer=1, hide=.03, open_=False, chart=None, soft=1, ao_with=(), slots=None, calm=None, stiff_weights=None, weld_trunk=False, size=SIZE, extra=None, folds=None):
    """Pattern -> two finer meshes -> drape -> piece with its fold picture."""
    t0 = time.time()
    lab = T.charts(c.v, c.f, getattr(c, "part", None)) if chart is None else chart
    uv0, metres = T.flatten(c.v, c.f, lab)
    v1, f1, uv1, (pin1,) = T.subdivide(c.v, c.f, uv0, [c.pin])
    v2, f2, uv2, (pin2,) = T.subdivide(v1, f1, uv1, [pin1])
    if folds is not None:  # which limb, how far down it: carried to the fine meshes
        lim = [(c.part == k).astype(float) for k in range(5)]; _, _, _, l1 = T.subdivide(c.v, c.f, None, lim); _, _, _, l2 = T.subdivide(v1, f1, None, l1); part2 = np.argmax(l2, 0); body2 = np.array(l2)
    n1 = len(v1)
    slot1 = np.repeat(c.slot, 4); slot2 = np.repeat(slot1, 4)
    body = [(d.body, d.tris)] + [(u[0], u[1]) for u in under]
    trees = [d.tree] + [BVHTree.FromPolygons(u[0].tolist(), np.asarray(u[1]).tolist()) for u in under]
    if sim is not None:
        w2 = T.drape(v2, f2, np.where(pin2 > .5, pin2, 0), body, **sim)
        if not np.isfinite(w2).all() or np.abs(w2 - v2).max() > .8:
            print("  !!", name, "blew up:", np.abs(w2 - v2).max())
    else:
        w2 = v2
    if soft:
        w2 = T.smooth(w2, f2, soft, .35)
    if calm is not None:  # a place where the cloth bunches badly (the crotch): eased out
        k = calm(w2); hold = 1 - k
        w2 = T.smooth(w2, f2, 40, .5, hold=hold)
    w2 = T.clear_of(w2, trees, gap)
    n1_ = n1; low = w2[:n1].copy(); f3, uv3, w3 = f2, uv2, w2
    if folds is not None:  # one step finer still, for the picture only: folds a few millimetres wide
        v3, f3, uv3, l3 = T.subdivide(w2, f2, uv2, [*l2, pin2]); pin3 = l3[5]; part3 = np.argmax(l3[:5], 0); n3 = parts.normals(v3, parts.triangles(f3, v3)); h3 = creases(d, v3, n3, part3, None, folds) * (1 - .85 * S01(pin3, .3, .9))
        seam = np.max(l3[:5], 0); h3 = h3 * (.25 + .75 * S01(seam, .5, .95)); w3 = v3 + n3 * h3[:, None]; low = w3[:n1].copy(); w2 = w3[:len(w2)].copy()
    # ---- fold picture: the fine mesh's surface seen from the light one
    tri1, k1 = corner_tris(f1, low); tri2, k2 = corner_tris(f3, w3)
    U1 = np.concatenate([np.asarray(u) for u in uv1]); U2 = np.concatenate([np.asarray(u) for u in uv3])
    f1s, src, _ = parts.split(f1, [[a + 100000000 * int(q) for a in x] for x, q in zip(corner_ids(f1, U1), slot1)]); uvr = np.zeros((len(src), 2))
    flat1 = np.concatenate([np.array(x) for x in f1s]); uvr[flat1] = U1
    tr = parts.triangles(f1s, low[src])
    nl = parts.normals(low[src], tr, src); down = uvr.copy(); down[:, 1] = 1 - down[:, 1]
    tl = parts.tangents(low[src], down, tr, nl)
    nh = parts.normals(w3, parts.triangles(f3, w3))
    tree2 = BVHTree.FromPolygons(w2.tolist(), parts.triangles(f2, w2).tolist())
    # shade is worked out on the light mesh and spread over the fine one: four times quicker, folds come from the normals
    ao1 = T.shade(low, nh[:n1], [tree2] + trees + list(ao_with), rays=20)
    ao = np.zeros(len(w3)); cnt = np.zeros(len(w3)); ao[:n1] = ao1; cnt[:n1] = 1
    while (cnt == 0).any():  # (new points take the mean of the known ones round them)
        s = np.zeros(len(w3)); k = np.zeros(len(w3))
        for a in range(4):
            i = np.array([x[a] for x in f3]); j = np.array([x[(a + 1) % 4] for x in f3])
            np.add.at(s, i, ao[j] * (cnt[j] > 0)); np.add.at(k, i, cnt[j] > 0); np.add.at(s, j, ao[i] * (cnt[i] > 0)); np.add.at(k, j, cnt[i] > 0)
        new = (cnt == 0) & (k > 0); ao[new] = s[new] / k[new]; cnt[new] = 1
        if not new.any(): ao[cnt == 0] = 1; break
    if folds is not None: ao = ao * (.80 + .20 * S01(h3, .0, .0012))  # (the bottom of a fold is dark)
    hv = np.concatenate([nh, ao[:, None]], 1)
    img, hit = T.raster(U2[k2], tri2, hv[tri2], size)
    lv = np.concatenate([nl, tl], 1)
    base, h1 = T.raster(uvr[tr], tr, lv[tr], size)
    N = unit(base[..., :3]); Tn = base[..., 3:6]; Tn = unit(Tn - N * (Tn * N).sum(-1, keepdims=True)); sg = np.sign(base[..., 6:7] + 1e-9)
    Bn = np.cross(N, Tn) * sg
    H = unit(img[..., :3])
    ts = np.stack([(H * Tn).sum(-1), (H * Bn).sum(-1)], -1)
    ok = hit & h1
    pic = np.zeros((size, size, 3), np.float32); pic[..., 0] = .5 + .5 * ts[..., 0]; pic[..., 1] = .5 + .5 * ts[..., 1]; pic[..., 2] = img[..., 3]
    pic, done = T.spread(pic, ok, 14)
    pic[~done] = (.5, .5, 1)
    pic[int(size * .985):] = (.5, .5, .85)  # the plain strip (top of the picture, V near 1)
    # ---- the piece
    pos, uv, tris, slot, weld = low[src], down, tr, slot1[face_of(f1s, tr)], src
    # turned edges: open rims get a few millimetres of cloth thickness
    cc = Cut(low, f1); rims = [r for r in cc.loops() if len(r) > 3]
    ref, w = parts.nearest(low, d.body, d.tris)
    trunk = trunk_only(d, low, c, n1) if weld_trunk else None
    bones_full = (d.W[ref] * w[:, :, None]).sum(1)
    if stiff_weights is not None:
        bones_full = stiff_weights(d, low, bones_full)
    if callable(trim):
        trim = trim(BVHTree.FromPolygons(low.tolist(), parts.triangles(f1, low).tolist()))
    turned = {}; [turned.__setitem__(int(a), int(q)) for x, q in zip(f1, slot1) for a in x]
    ev, eu, et, es, eh = lined(low, f1, pos, uv, tris, slot, weld, src, turned) if gap > .0025 else (np.zeros((0, 3)), np.zeros((0, 2)), np.zeros((0, 3), int), np.zeros(0, int), np.zeros(0, int)); nr = len(pos)
    pos = np.vstack([pos, ev]); uv = np.vstack([uv, eu]); tris = np.vstack([tris, et]); slot = np.append(slot, es); weld = np.append(weld, n1 + np.arange(len(ev))); src = np.append(src, eh)
    if trim is not None and trim.v:
        tv = np.array(trim.v); tf = trim.f
        base_n = len(pos)
        ttri = parts.triangles(tf, tv); ts_ = np.concatenate([[trim.slot[i]] * (len(x) - 2) for i, x in enumerate(tf)])
        anchor = np.array([p if a is None else a for p, a in zip(tv, trim.at)])
        tree1 = BVHTree.FromPolygons(low.tolist(), parts.triangles(f1, low).tolist()); lt = parts.triangles(f1, low)
        tr_ref, tr_w, tb = [], [], []
        for q in anchor:  # a button moves exactly as the cloth under it does
            at, _, k, _ = tree1.find_nearest(q.tolist()); a = lt[k]; ds = np.linalg.norm(low[a] - np.array(at), axis=1); i = a[ds.argmin()]
            tr_ref.append(ref[i]); tr_w.append(w[i]); tb.append(bones_full[i])
        # hard edges: every trim face group keeps smooth normals within itself
        pos = np.vstack([pos, tv]); uv = np.vstack([uv, np.tile([.5, .004], (len(tv), 1))]); tris = np.vstack([tris, ttri + base_n]); slot = np.append(slot, ts_)
        weld = np.append(weld, np.arange(len(tv)) + n1 + len(ev))
        ref_all = np.vstack([ref[src], tr_ref]); w_all = np.vstack([w[src], tr_w]); bw = np.vstack([bones_full[src], tb])
    else:
        ref_all, w_all, bw = ref[src], w[src], bones_full[src]
    nrm = parts.normals(pos, tris, weld); tan = parts.tangents(pos, uv, tris, nrm)
    bn, sh = parts.top4(bw)
    vs = np.zeros(len(pos), int); vs[tris[:len(tr)].ravel()] = np.repeat(slot[:len(tr)], 3); vs[tris[len(tr) + len(et):].ravel()] = np.repeat(slot[len(tr) + len(et):], 3); vs[nr:nr + len(ev)] = np.where(np.isin(np.arange(nr, nr + len(ev)), et[es == 7]), 7, 6)
    covers, press = covered(d, w2, f2, hide, open_)
    p = dict(name=name, kind="cloth", layer=layer, pos=pos, uv=uv, nrm=nrm, tan=tan, tris=tris, weld=weld, ref=ref_all, w=w_all, bones=bn, share=sh, slot=vs, metres=metres, covers=covers, press=(press * 255).astype(np.uint8), pic=(np.clip(pic, 0, 1) * 255).astype(np.uint8), **(extra or {}))
    parts.save(os.path.join(out, "%s_%s.npz" % (d.s, name)), p)
    print("%s %s: %d points %d triangles, %.0f s" % (d.s, name, len(pos), len(tris), time.time() - t0), flush=True)
    return w2, parts.triangles(f2, w2)


unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)

def corner_tris(f, v):
    """Triangles as point numbers and as corner numbers (a corner = one point of one face)."""
    a, b, k = [], [], 0
    for x in f:
        m = len(x); flip = m == 4 and np.linalg.norm(v[x[0]] - v[x[2]]) > np.linalg.norm(v[x[1]] - v[x[3]])
        for t in ([(0, 1, 2)] if m == 3 else ([(0, 1, 3), (1, 2, 3)] if flip else [(0, 1, 2), (0, 2, 3)])):
            a.append([x[i] for i in t]); b.append([k + i for i in t])
        k += m
    return np.array(a), np.array(b)

def corner_ids(f, U):
    """Numbers equal picture places alike, so points split only at seams."""
    key = np.round(U * 65536).astype(np.int64); _, inv = np.unique(key[:, 0] * 200000 + key[:, 1], return_inverse=True)
    out, k = [], 0
    for x in f:
        out.append([int(i) for i in inv[k:k + len(x)]]); k += len(x)
    return out

def face_of(f, tr):
    n = np.array([len(x) - 2 for x in f]); return np.repeat(np.arange(len(f)), n)

def trunk_only(d, low, c, n1):
    return None

def covered(d, v, f, reach, open_):
    """-> (points of the body this garment hides, well inside its edges; how firmly it lies on each point, 0..1: what is under it is pressed flat there)."""
    tree = BVHTree.FromPolygons(v.tolist(), parts.triangles(f, v).tolist())
    rim = Cut(v, f).loops(); rim = np.concatenate([v[r] for r in rim]) if rim else np.zeros((0, 3))
    under = np.zeros(parts.BODY, bool); edge = np.full(parts.BODY, 9.0)
    for i in range(parts.BODY):
        p, n = d.body[i], d.nrm[i]
        h = tree.ray_cast((p - n * .012).tolist(), n.tolist(), .16)
        if h[0] is None:
            h = tree.find_nearest(p.tolist(), .012)
        under[i] = h[0] is not None
        if len(rim): edge[i] = math.sqrt(np.min(((rim - p) ** 2).sum(1)))
    return under & (edge > reach), np.where(under, 1.0, np.clip(1 - (edge - .012) / .022, 0, 1))


# =================================================================== recipes
def outline(d, y, gap, n, lo=0.0, hi=2 * math.pi, tilt=None, tree=None):
    """Points round the trunk at height y, `gap` off the skin; angle 0 = ahead, then to the left. `tilt` = extra height by angle."""
    out = []; full = abs(hi - lo - 2 * math.pi) < 1e-6
    for t in np.linspace(lo, hi, n, endpoint=not full):
        yy = y + (tilt(t) if tilt else 0); q = np.array([math.sin(t), 0, math.cos(t)]); c = np.array([0, yy, d.j["pelvis"][2] * .5 + d.j["spine_03"][2] * .5])
        h = d.tree.ray_cast(c.tolist(), q.tolist(), .5); r = h[3] if h[0] is not None else .15  # (from the inside out: the hands are out there too)
        if tree is not None:  # lying on another garment
            k = tree.ray_cast((c + q * (r + .12)).tolist(), (-q).tolist(), .2); r = max(r, r + .12 - k[3]) if k[0] is not None else r
        out.append(c + q * (r + gap))
    return np.array(out)


def ringed(rows, closed=True, part=0):
    """A cloth from rows of points (top row first)."""
    g = np.asarray(rows, float); h, w = g.shape[:2]
    f = [[i * w + (j + 1) % w, i * w + j, (i + 1) * w + j, (i + 1) * w + (j + 1) % w] for i in range(h - 1) for j in range(w if closed else w - 1)]
    c = Cut(g.reshape(-1, 3), f)
    n = parts.normals(c.v, c.tris()); mid = c.v.mean(0)
    if ((c.v - mid) * [1, 0, 1] * n).sum() < 0:
        c.f = [x[::-1] for x in c.f]
    c.part = np.full(len(c.v), part); c.a = np.zeros(len(c.v)); c.rows = np.arange(h * w).reshape(h, w)
    return c


def swung(d, v, full, top=None):
    """Weights for hanging cloth: hips at the top, then the strings of swinging bones round them (rig.py SKIRTS)."""
    top = d.hip - .02 if top is None else top
    out = full.copy(); I = rig.INDEX; mid = d.j["skirt_0_b"][1]; c = d.j["pelvis"]
    for i, p in enumerate(v):
        k = float(S01(top - p[1], 0, .10))
        if k <= 0:
            continue
        a = (math.atan2(p[0] - c[0], p[2] - c[2]) % (2 * math.pi)) / (2 * math.pi) * rig.SKIRTS - .5
        b = float(S01(mid + .06 - p[1], 0, .16)); w = np.zeros(full.shape[1]); f = a - math.floor(a)
        for j, x in ((int(math.floor(a)) % rig.SKIRTS, 1 - f), ((int(math.floor(a)) + 1) % rig.SKIRTS, f)):
            w[I["skirt_%d_a" % j]] += x * (1 - b); w[I["skirt_%d_b" % j]] += x * b
        out[i] = full[i] * (1 - k) + w * k
    return out


def worn(d, out, name):
    """A piece baked before, as something to lie over."""
    p = np.load(os.path.join(out, "%s_%s.npz" % (d.s, name)), allow_pickle=True)
    return p["pos"], p["tris"]


def solid(d, name, tr, out, layer, uv_from=None, head=False, stiff=None, metres=1.0, hide=None, extra=None):
    """A piece made only of modelled parts (belts, hats): no fold picture."""
    v = np.array(tr.v); tris = parts.triangles(tr.f, v); slot = np.concatenate([[tr.slot[i]] * (len(x) - 2) for i, x in enumerate(tr.f)])
    anchor = np.array([p if a is None else a for p, a in zip(v, tr.at)])
    back = np.array([d.hn[t].min() > .5 for t in d.tris]) if head else None
    ref, w = parts.nearest(anchor, d.body, d.tris, back=back)
    bw = (d.W[ref] * w[:, :, None]).sum(1)
    if head:
        bw = np.zeros_like(bw); bw[:, rig.INDEX["Head"]] = 1
    if stiff is not None:
        bw = stiff(d, v, bw)
    n = parts.normals(v, tris); uv = np.array(uv_from) if uv_from is not None else np.stack([np.arctan2(v[:, 0], v[:, 2]) * .15, -v[:, 1]], 1)
    bn, sh = parts.top4(bw); vs = np.zeros(len(v), int); vs[tris.ravel()] = np.repeat(slot, 3)
    cov = np.zeros(parts.BODY, bool) if hide is None else hide
    parts.save(os.path.join(out, "%s_%s.npz" % (d.s, name)), dict(name=name, kind="cloth", layer=layer, pos=v, uv=uv, nrm=n, tan=parts.tangents(v, uv, tris, n), tris=tris, weld=np.arange(len(v)), ref=ref, w=w, bones=bn, share=sh, slot=vs, metres=metres, covers=cov, **(extra or {})))
    print("%s %s: %d points %d triangles" % (d.s, name, len(v), len(tris)), flush=True)


def on_front(tree, x, y, z=.7, side=1):
    h = tree.ray_cast((float(x), float(y), z * side), (0, 0, -side), 1.4)
    return None if h[0] is None else (np.array(h[0]), np.array(h[1]) * (1 if h[1][2] * side > 0 else -1))


def open_front(c, r, l, wide, reach=.17):
    """Opens a slit down the front `wide(height)` to each side; the cloth beside it eases over instead of folding on itself."""
    mz = np.median(c.v[:, 2]); edge = {i: -1 for i in r}; edge.update({i: 1 for i in l})
    for i in range(len(c.v)):
        x = c.v[i, 0]; s = edge.get(i, np.sign(x))
        if c.part[i] != 0 or c.v[i, 2] < mz or abs(x) >= reach: continue
        w = float(wide(c.v[i, 1])); c.v[i, 0] = s * (w + (0 if i in edge else abs(x)) * (1 - w / reach))


# ------------------------------------------------ shirts
def shirt(d, out, rolled=False, chemise=False):
    top = 1.35 if rolled else (1.12 if chemise else 1.93)
    line_y = d.waist + .030
    throat = lambda v: np.full(len(v), d.neck + (.012 if chemise else .034))
    c = Cut.from_dummy(d, ((d.part == 0) & (d.v[:, 1] > line_y + .012) & (d.v[:, 1] < throat(d.v))) | (np.isin(d.part, (1, 2)) & (d.a < top)))
    loose = .030 if chemise else .020
    eased(d, c, lambda p, a, y, v: np.where(p == 0, .013 + .009 * S01(-y, -d.shoulder + .08, -d.waist), .012 + loose * S01(a, .15, 1.0) - (loose + .004) * S01(a, top - .20, top - .02)))
    if chemise:  # a wide round neckline
        mz = d.j["spine_03"][2]; c.scissors(np.where(c.part == 0, d.shoulder - .022 - .020 * S01(c.v[:, 2] - mz, -.02, .05) + .075 * S01(np.abs(c.v[:, 0]), .046, .084) - c.v[:, 1], .1))
    if not chemise:  # a clean round neckline, a little lower in front (the pattern's own edge runs in steps: the collar on it came out in rags)
        mz = d.j["neck_01"][2]; c.scissors(np.where((c.part == 0) & (c.v[:, 1] > d.shoulder - .02) & (np.abs(c.v[:, 0]) < .13), d.neck + .010 - .020 * S01(c.v[:, 2] - mz, -.02, .07) - c.v[:, 1], .1))
        c.even(max((r for r in c.loops() if abs(c.v[r][:, 0].mean()) < .06), key=lambda r: c.v[r][:, 1].mean()), 10)
    low_ring = c.hem(ring_of(c, lambda v: v[:, 1].mean() < d.waist + .1 and abs(v[:, 0].mean()) < .05), line_y)
    if not chemise:  # open at the throat
        line = [i for i in range(len(c.v)) if abs(c.v[i, 0]) < .004 and c.v[i, 2] > 0 and c.v[i, 1] > d.neck - (.15 if d.s == "m" else .10) and c.part[i] == 0]
        if len(line) > 2:
            r, l = c.slit(line)
            open_front(c, r, l, lambda y: .036 * S01(y, d.neck - .16, d.neck + .01), .11)
            c.v[list(r) + list(l), 2] += .004
    neck = max((r for r in c.loops() if abs(c.v[r][:, 0].mean()) < .06), key=lambda r: c.v[r][:, 1].mean())
    wrists = [r for r in c.loops() if abs(c.v[r][:, 0].mean()) > .2]
    c.pin[low_ring] = 1
    for r in wrists:
        s = "l" if c.v[r][:, 0].mean() > 0 else "r"
        ax = unit(d.j["hand_" + s] - d.j["lowerarm_" + s]); mid = c.v[r].mean(0); c.pin[r] = 1
        at = lambda k, along: [mid + (c.v[i] - mid) * k + ax * along for i in r]
        if rolled:
            r2 = c.grow(r, at(.99, .012), pin=1); c.turn(r2, [at(1.07, .007), at(1.10, -.014), at(1.05, -.036)])
        elif chemise:  # a gathered frill
            r2 = c.grow(r, at(1.12, .030), pin=.0); c.grow(r2, at(1.45, .075), pin=.0)
        else:
            r2 = c.grow(r, at(.97, .022), pin=1); c.grow(r2, at(.98, .044), pin=1)
    if chemise:
        c.even(neck, 14); c.pin[neck] = 1
        c.grow(neck, [c.v[i] + unit(c.n[i]) * .004 + [0, .014, 0] for i in neck], pin=1)
    else:  # collar: up the neck, then falling open over it
        mid = np.array([0, 0, d.j["neck_01"][2]]); flat = lambda p: unit((p - mid) * [1, 0, 1])
        order = sorted([i for i in neck if c.v[i, 1] > d.neck - .045], key=lambda i: math.atan2(c.v[i, 0], -c.v[i, 2]))
        c.pin[neck] = np.where(c.v[neck, 1] > d.neck - .05, 1, 0)
        for k in range(12):  # (the collar stands on an even line)
            p = c.v[order]; p[1:-1] += (.5 * (p[:-2] + p[2:]) - p[1:-1]) * .5; c.v[order] = p
        base = [c.v[i].copy() for i in order]
        front = [float(S01(abs(math.atan2(p[0], -p[2])), 1.5, 2.9)) for p in base]
        u1 = c.grow(order, [p + [0, .015 - .006 * k, 0] - flat(p) * .005 for p, k in zip(base, front)], closed=False, pin=1)
        u2 = c.grow(u1, [p + [0, .020 - .009 * k, 0] + flat(p) * .002 for p, k in zip(base, front)], closed=False, pin=1)
        c.turn(u2, [[p + [0, .008 - .012 * k, 0] + flat(p) * (.010 + .005 * k) for p, k in zip(base, front)], [p + [0, -.016 - .022 * k, 0] + flat(p) * (.021 + .012 * k) for p, k in zip(base, front)]], closed=False, slot=5)  # (5 = main cloth that lies over whatever is worn on top)
    band = [worn(d, out, "breeches")] if os.path.exists(os.path.join(out, "%s_breeches.npz" % d.s)) else []
    return bake(d, "chemise" if chemise else ("shirt_rolled" if rolled else "shirt"), c, out, folds={k: x * (.55 if chemise else 1) for k, x in dict(limb=.0050, joint=.0070, pit=.0042, waist=.0052, body=.0022).items()}, sim=dict(frames=42, full=.11 if chemise else .085, stiff=12, bend=.25, mass=.18), under=band, layer=1, hide=.055 if chemise else .038)


# ------------------------------------------------ legs
def breeches(d, out, long=False):
    end = 1.74 if long else 1.17
    c = Cut.from_dummy(d, ((d.part == 0) & (d.v[:, 1] < d.waist - .022)) | (np.isin(d.part, (3, 4)) & (d.a < end)))
    if long:
        eased(d, c, lambda p, a, y, v: np.where(p == 0, .014, .020 + .034 * S01(a, .1, 1.0) + .02 * S01(a, 1.0, end)))
    else:
        eased(d, c, lambda p, a, y, v: np.where(p == 0, .013 + .008 * S01(-y, -d.waist, -d.hip), .024 + .010 * S01(a, .1, .6) - .026 * S01(a, end - .32, end - .06)))
    waist = ring_of(c, lambda v: v[:, 1].mean() > d.hip)
    knees = [r for r in c.loops() if c.v[r][:, 1].mean() < d.hip - .1]
    waist = c.hem(waist, d.waist - .006, pin=1)
    r2 = c.grow(waist, [c.v[i] + [0, .020, 0] for i in waist], pin=1); r3 = c.grow(r2, [c.v[i] + [0, .038, 0] for i in waist], pin=1)
    c.grow(r3, [c.v[i] + [0, .036, 0] - unit(c.n[i] * [1, 0, 1]) * .010 for i in waist], pin=1)
    tr = Trim()
    for r in knees:
        if not long:
            c.pin[r] = 1; mid = c.v[r].mean(0)
            r2 = c.grow(r, [mid + (c.v[i] - mid) * .98 + [0, -.018, 0] for i in r], pin=1); c.grow(r2, [mid + (c.v[i] - mid) * .97 + [0, -.036, 0] for i in r], pin=1)
            side = max(r, key=lambda i: abs(c.v[i, 0])); s = np.sign(c.v[side, 0])
            for k in (0, 1, 2):
                tr.disc(c.v[side] + [s * .003, .042 - k * .03, .004], np.array([s, 0, .15]), .0075, slot=3)
    for x in (-.085, -.055, .055, .085):  # the fall front's buttons
        i = min([i for i in waist if c.v[i, 2] > 0], key=lambda i: abs(c.v[i, 0] - x)); tr.disc(c.v[i] + [0, .012, .001], np.array([c.v[i, 0], 0, .1]), .0085, slot=4)
    return bake(d, "trousers" if long else "breeches", c, out, folds=dict(limb=.0060, joint=.0075, crotch=.0055, body=.0015), sim=dict(frames=42, full=.055 if long else .075, stiff=16, bend=.6, mass=.3), trim=tr, layer=1, hide=.025, calm=lambda v: S01(.085 - np.abs(v[:, 0]), 0, .05) * S01(v[:, 1] - d.crotch + .085, 0, .04) * S01(d.crotch + .10 - v[:, 1], 0, .05))


def stockings(d, out):
    c = Cut.from_dummy(d, np.isin(d.part, (3, 4)) & (d.a > .98))
    eased(d, c, lambda p, a, y, v: np.full(len(p), .0035))
    return bake(d, "stockings", c, out, sim=None, layer=0, gap=.0022, hide=.018, size=512, soft=0)


# ------------------------------------------------ waistcoat, jacket, coat
def over_body(d, gap):
    """The body with clothes already on it: what a waistcoat or coat is draped over."""
    return d.body + d.nrm * (gap * S01(d.shoulder + .07 - d.body[:, 1], -.02, .06))[:, None], d.tris


def buttons(tr, tree, xs, ys, r=.0085, slot=3, side=1):
    for x, y in zip(np.broadcast_to(xs, len(ys)), ys):
        h = on_front(tree, x, y, side=side)
        if h:
            tr.disc(h[0] + h[1] * .002, h[1], r, slot=slot)


def flap(tr, tree, x, y, wide=.115, high=.055, slot=0, drop=0.0):
    """A pocket flap lying on the cloth, with three buttons under it."""
    rows = []
    for i in range(4):
        row = []
        for j in range(7):
            u = j / 6 - .5; q = tree.find_nearest((x + np.sign(x) * u * wide * .75, y - i / 3 * (high + .010 * math.cos(u * 9)), .16 - abs(u) * .02 - .05 * (np.sign(x) * u + .5)))
            row.append(np.array(q[0]) + np.array(q[1]) * (.0045 if np.dot(q[1], [x, 0, .1]) > 0 else -.0045))
        rows.append(row)
    tr.sheet(rows, slot, .003)


def armholes(d, c, inside, deep=.125):
    """How far each point is from the hole for the arm (below 0 = in the hole)."""
    x = np.abs(c.v[:, 0]) - (abs(d.j["upperarm_l"][0]) - inside); y = c.v[:, 1] - (d.shoulder - deep)
    return np.where(y > 0, np.minimum(-x, 9), np.hypot(np.maximum(x, 0), y) + np.where(x < 0, -x, 0) * .0 + .0001) if False else np.maximum(-x, -y)


def waistcoat(d, out):
    low = d.hip - .035
    c = Cut.from_dummy(d, (d.part == 0) & (d.v[:, 1] > low + .022) & (d.v[:, 1] < d.neck + .030))
    c.scissors(np.where((c.v[:, 1] > d.shoulder - .02) & (np.abs(c.v[:, 0]) < .13), d.neck - .004 - c.v[:, 1], .1)); c.scissors(armholes(d, c, .020))
    for r in c.loops():
        m = c.v[r].mean(0)
        if abs(m[0]) > .1 or m[1] > d.shoulder - .05:
            c.even(r, 12)  # armholes, neck
        elif m[1] < d.waist:
            c.hem(r, low)
    eased(d, c, lambda p, a, y, v: .022 + .008 * S01(-y, -d.waist, -low))
    line = [i for i in range(len(c.v)) if abs(c.v[i, 0]) < .004 and c.v[i, 2] > 0]
    r, l = c.slit(line, through=True)
    wide = lambda y: .058 * S01(y, d.shoulder - .15, d.neck - .02) + .060 * S01(-y, -d.waist + .03, -low) - .006
    open_front(c, r, l, wide)
    for a, b in zip(r, l):
        c.v[a, 1] -= .035 * S01(-c.v[a, 1], -d.waist, -low); c.v[b, 1] -= .035 * S01(-c.v[b, 1], -d.waist, -low)  # points at the front
    c.pin = S01(c.v[:, 1], d.shoulder - .10, d.shoulder - .02)
    ys = np.linspace(d.shoulder - .14, d.waist - .03, 10)
    held = {}
    def sew(tree):
        tr = Trim(); buttons(tr, tree, .010, ys)
        for x in (.115, -.115):
            flap(tr, tree, x, d.waist - .055)
        return tr
    return bake(d, "waistcoat", c, out, folds=dict(pit=.0030, waist=.0022, body=.0010), sim=dict(frames=34, full=.012, stiff=40, bend=6, mass=.4), under=[over_body(d, .010)], trim=sew, gap=.014, layer=2, hide=.030)


def coat(d, out, long=True):
    low = d.hip - (.02 if long else .045)
    c = Cut.from_dummy(d, ((d.part == 0) & (d.v[:, 1] > low + .022) & (d.v[:, 1] < d.neck + .036)) | (np.isin(d.part, (1, 2)) & (d.a < 1.86)))
    c.scissors(np.where((c.part == 0) & (c.v[:, 1] > d.shoulder - .02) & (np.abs(c.v[:, 0]) < .13), d.neck + .006 - c.v[:, 1], .1))
    c.even(max(c.loops(), key=lambda q: c.v[q][:, 1].mean()), 10)
    c.hem(ring_of(c, lambda v: v[:, 1].mean() < d.waist and abs(v[:, 0].mean()) < .05), low)
    eased(d, c, lambda p, a, y, v: np.where(p == 0, .028 + .012 * S01(-y, -d.waist, -low), .017 + .012 * S01(a, .2, 1.0)))
    line = [i for i in range(len(c.v)) if abs(c.v[i, 0]) < .004 and c.v[i, 2] > 0]
    r, l = c.slit(line, through=True)
    half = lambda y: .050 + .025 * S01(y, d.shoulder - .20, d.neck - .02) + .030 * S01(-y, -d.waist, -low)
    open_front(c, r, l, half)
    for a, b in zip(r, l):
        c.v[a, 2] -= half(c.v[a, 1]) * .10; c.v[b, 2] -= half(c.v[b, 1]) * .10
    order = sorted([i for i in range(len(c.v)) if abs(c.v[i, 1] - low) < .012 and c.part[i] == 0], key=lambda i: math.atan2(c.v[i, 0], c.v[i, 2]) % (2 * math.pi))
    lps = c.loops()
    hem = max(lps, key=lambda q: sum(abs(c.v[i, 1] - low) < .02 for i in q))
    hem = [i for i in hem if abs(c.v[i, 1] - low) < .02]
    ang = lambda i: math.atan2(c.v[i, 0], c.v[i, 2]) % (2 * math.pi)
    hem = sorted(set(hem), key=ang)
    if long:  # tails to the knee, fuller at the sides
        rows = 9; end = d.knee - .015; mid = np.array([0, 0, d.j["pelvis"][2]])
        base = [c.v[i].copy() for i in hem]; an = [ang(i) for i in hem]; cur = hem
        for k in range(1, rows + 1):
            t = k / rows; y = low + (end - low) * t
            place = []
            for p, a in zip(base, an):
                o = unit((p - mid) * [1, 0, 1]); side = abs(math.sin(a)); back = max(-math.cos(a), 0)
                place.append([p[0], y, p[2]] + o * (.045 * t + .085 * t * side ** 2 + .05 * t * back + .012 * t * math.sin(a * 14)))
            cur = c.grow(cur, place, closed=False)
    wrists = [q for q in c.loops() if abs(c.v[q][:, 0].mean()) > .2]
    pins = np.maximum(S01(c.v[:, 1], d.shoulder - .10, d.shoulder - .03) * (c.part == 0), 0)
    c.pin = np.maximum(c.pin, pins)
    cuffs = []
    for q in wrists:
        s = "l" if c.v[q][:, 0].mean() > 0 else "r"; ax = unit(d.j["hand_" + s] - d.j["lowerarm_" + s]); m = c.v[q].mean(0); c.pin[q] = 1
        at = lambda k, along: [m + (c.v[i] - m) * k + ax * along for i in q]
        r2 = c.grow(q, at(1.02, .014), pin=1, slot=1); c.turn(r2, [at(1.22, .016), at(1.28, -.040), at(1.33, -.105 if long else -.070)], slot=1); cuffs.append((s, m, ax))
    # no collar (they came later): a narrow band round the neck
    neck = max((q for q in c.loops()), key=lambda q: np.sort(c.v[q][:, 1])[-6:].mean())
    rim = sorted([i for i in neck if c.v[i, 1] > d.neck - .05], key=lambda i: math.atan2(c.v[i, 0], -c.v[i, 2])); base = [c.v[i].copy() for i in rim]; c.pin[rim] = 1
    c.grow(rim, [p + [0, .009, 0] for p in base], closed=False, pin=1, slot=1)
    def sew(tree):
        tr = Trim()
        for s in (1, -1):
            ys = np.linspace(d.shoulder - .09, d.waist - .03, 8 if long else 6)
            buttons(tr, tree, [s * (half(y) + .022) for y in ys], ys, r=.0100)
            flap(tr, tree, s * .150, d.waist - .075, wide=.14, high=.06)
        for s, m, ax in cuffs:  # three on each cuff
            out_ = unit(np.array([1.0 if s == "l" else -1.0, .55, .1]))
            for k in (-.018, -.048, -.078) if long else (-.02, -.045):
                h = tree.ray_cast((m + ax * k + out_ * .2).tolist(), (-out_).tolist(), .25)
                if h[0] is not None:
                    tr.disc(np.array(h[0]) + out_ * .002, out_, .0095, slot=3)
        return tr
    return bake(d, "coat" if long else "jacket", c, out, folds=dict(limb=.0040, joint=.0068, pit=.0050, waist=.0026, body=.0014), sim=dict(frames=40, full=.020, stiff=30, bend=2.5, mass=.45), under=[over_body(d, .014)], trim=sew, gap=.018, layer=3, hide=.035, stiff_weights=swung if long else None)


# ------------------------------------------------ women's clothes
def skirt(d, out):
    n = 88; rows = 15; top, end = d.waist + .012, d.ankle + .045
    r = np.random.default_rng(3); ph = r.uniform(0, 6.28, 3)
    fold = lambda t: math.sin(t * 22 + ph[0]) * .6 + math.sin(t * 13 + ph[1]) * .4 + math.sin(t * 31 + ph[2]) * .25
    g = []
    c0 = np.array([0, 0, d.j["pelvis"][2]])
    hipw = outline(d, d.hip - .02, .028, n)
    for k in range(rows):
        t = k / (rows - 1); y = top + (end - top) * t
        if y > d.hip - .02:
            ring = outline(d, y, .012 + .018 * (top - y) / (top - d.hip + .02), n)
        else:
            q = (d.hip - .02 - y) / (d.hip - .02 - end); o = unit((hipw - c0) * [1, 0, 1]); ring = hipw + o * (.02 + .17 * q ** .85)[..., None] if False else hipw + o * (.17 * q ** .85); ring[:, 1] = y
        an = np.arctan2(ring[:, 0], ring[:, 2]); o = unit((ring - c0) * [1, 0, 1])
        ring = ring + o * (np.array([fold(a) for a in an]) * (.002 + .026 * S01(t, .02, .5)))[:, None]; ring[:, 1] = y
        g.append(ring)
    c = ringed(g); c.pin[c.rows[0]] = 1; c.pin[c.rows[1]] = .8
    c.grow(list(c.rows[0]), [c.v[i] + [0, .022, 0] for i in c.rows[0]], pin=1)
    return bake(d, "skirt", c, out, sim=dict(frames=46, full=.03, stiff=14, bend=.8, mass=.3), layer=1, hide=.03, stiff_weights=swung, gap=.008)


def bodice(d, out):
    low = d.waist - .035
    line_f, line_b = d.shoulder - .070, d.shoulder - .015
    top = lambda v: np.where(v[:, 2] > d.j["spine_03"][2], line_f, line_b) + np.where((np.abs(v[:, 0]) > .080) & (np.abs(v[:, 0]) < .125), .16, 0)
    c = Cut.from_dummy(d, (d.part == 0) & (d.v[:, 1] > low + .022) & (d.v[:, 1] < d.neck))
    mz = d.j["spine_03"][2]
    # neckline: a wide scoop, straps over the shoulders
    line = lambda v: np.where(v[:, 2] > mz, line_f, line_b) + .20 * S01(np.abs(v[:, 0]), .070, .098)
    c.scissors(line(c.v) - c.v[:, 1]); c.scissors(armholes(d, c, .030, .105))
    c.v = T.smooth(c.v, c.f, 10, .5, hold=np.isin(np.arange(len(c.v)), np.concatenate(c.loops())).astype(float))
    for q in c.loops():
        m = c.v[q].mean(0)
        if m[1] < d.waist:
            k = c.hem(q, low); c.v[k, 1] = low - .045 * S01(.09 - np.abs(c.v[k, 0]), 0, .09) * (c.v[k, 2] > 0)
        else:
            c.even(q, 4)
    c.v = c.v + parts.normals(c.v, c.tris()) * .014
    def sew(tree):
        tr = Trim(); pan = []
        for y in np.linspace(line_f + .002, low - .040, 16):
            row = [on_front(tree, x, y) for x in np.linspace(-.040, .040, 9)]
            if all(q is not None for q in row): pan.append([q[0] + q[1] * .0022 for q in row])
        tr.sheet(pan, 1, .0015); ys = np.linspace(line_f - .012, low + .010, 8); a, b = [], []
        for y in ys:
            for s, box in ((1, a), (-1, b)):
                h = on_front(tree, s * .043, y)
                if h: box.append(h[0] + h[1] * .0055); tr.disc(h[0] + h[1] * .003, h[1], .0045, slot=3, seg=8)
        zig = lambda p, q: [p[i] if i % 2 == 0 else q[i] for i in range(min(len(p), len(q)))]
        for z in (zig(a, b), zig(b, a)):
            fine = np.concatenate([np.linspace(z[i], z[i + 1], 5)[:-1] + np.array([0, 0, .006]) * np.sin(np.linspace(0, np.pi, 5))[:-1, None] for i in range(len(z) - 1)] + [[z[-1]]])
            tr.tube(fine, .0022, 5, slot=4)
        return tr
    return bake(d, "bodice", c, out, sim=None, trim=sew, layer=2, hide=.022, gap=.010, soft=0)


def apron(d, out):
    over = "skirt" if d.s == "f" else "trousers"; under = worn(d, out, over); tree = BVHTree.FromPolygons(under[0].tolist(), under[1].tolist())
    cols, rows = 23, 15; top, end = d.waist + .010, d.knee - (.12 if d.s == "f" else .02); g = []
    for k in range(rows):
        t = k / (rows - 1); y = top + (end - top) * t; row = []
        for j in range(cols):
            a = (j / (cols - 1) - .5) * math.radians(150 - 20 * t); q = np.array([math.sin(a), 0, math.cos(a)]); c0 = np.array([0, y, d.j["pelvis"][2]])
            h = tree.ray_cast((c0 + q * .45).tolist(), (-q).tolist(), .45); r = .45 - h[3] if h[0] is not None else (row[-1][2] if row else .2)
            row.append((c0, q, r))
        rr = np.array([x[2] for x in row]); w = np.array([rr[max(j - 3, 0):j + 4].max() for j in range(cols)]); w = np.convolve(np.pad(w, 3, "edge"), np.ones(7) / 7, "valid")
        g.append([c0 + q * (x + .010 + .003 * math.sin(j * 1.9)) for j, ((c0, q, r), x) in enumerate(zip(row, w))])
    if d.s == "m":  # between the legs the cloth hangs straight
        G = np.array(g); keep = G[:, :, 2].copy()
        for k in range(rows):
            G[k, :, 2] = np.maximum(G[k, :, 2], np.interp(np.arange(cols), [0, cols / 2, cols - 1], [keep[k, 0], keep[min(k, 4)].max() - .01, keep[k, -1]]))
        g = G
    c = ringed(g, closed=False); c.pin[c.rows[0]] = 1; c.pin[c.rows[1]] = .6
    tr = Trim(); tie = outline(d, top - .004, .036 if d.s == "f" else .030, 40); tr.tube(tie, .011, 6, closed=True, flat=.35)
    back = min(tie, key=lambda p: p[2]) + [0, 0, -.012]
    for s in (1, -1):  # a bow behind
        loop = [back + [s * .055 * math.sin(t), .018 * math.sin(2 * t) - .012 * math.sin(t), -.010 * math.sin(t)] for t in np.linspace(0, math.pi, 9)]; tr.tube(loop, .009, 6, flat=.35)
        tr.tube([back + [s * (.010 + .030 * t), -.20 * t, -.008 - .012 * math.sin(3 * t)] for t in np.linspace(0, 1, 7)], np.linspace(.008, .013, 7), 6, flat=.3)
    return bake(d, "apron", c, out, sim=dict(frames=26, full=.004, stiff=14, bend=.7, mass=.25), under=[under], trim=tr, layer=2, hide=9.0, gap=.008, stiff_weights=swung)


# ------------------------------------------------ feet
def sole(tr, d, side, foot, thick=.018, heel=.018, slot=2):
    """`foot` = the shoe's own points: its outline, seen from above, becomes the sole."""
    low = foot[foot[:, 1] < .045]; mid = (low.max(0) + low.min(0)) / 2; ang = np.linspace(0, 2 * np.pi, 36, endpoint=False); ring = []
    long = np.ptp(low[:, 2]) / 2
    for a in ang:
        q = np.array([math.cos(a), math.sin(a)]); s = (low[:, [0, 2]] - mid[[0, 2]]) / [1, 1]; k = (s @ q); u = s / np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9)
        near = (u @ q) > .975; r = np.linalg.norm(s[near], axis=1).max() if near.any() else 0; ring.append([mid[0] + q[0] * (r + .004), mid[2] + q[1] * (r + .004)])
    ring = np.array(ring)
    for _ in range(2):
        ring = (np.roll(ring, 1, 0) + 2 * ring + np.roll(ring, -1, 0)) / 4
    back = low[:, 2].min(); arch = lambda z: S01(z - back, long * .62, long * .74) * S01(back + long * 1.25 - z, 0, long * .28)
    rows = []
    for y, k in ((.010, .985), (.004, 1.0), (-.008, 1.01), (-thick, 1.0)):
        rows.append([[mid[0] + (p[0] - mid[0]) * k, y if y > -.005 else y + (abs(y) - .006) * arch(p[1]), mid[2] + (p[1] - mid[2]) * k] for p in ring])
    n = len(ring); v = [p for r in rows for p in r]; f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(3) for j in range(n)]
    c = np.mean(rows[3], 0); v.append(c); f += [[3 * n + j, 3 * n + (j + 1) % n, 4 * n] for j in range(n)]
    vv = np.array(v); t = parts.normals(vv, parts.triangles(f, vv))
    if ((vv[:n * 3] - np.append(mid[[0]], [0, mid[2]])) * t[:n * 3] * [1, 0, 1]).sum() < 0:
        f = [x[::-1] for x in f]
    tr.add(v, f, slot)


def footwear(d, out, boot=False):
    c = Cut.from_dummy(d, np.isin(d.part, (3, 4)) & (d.a > (1.22 if boot else 1.90)))
    c.v = T.smooth(c.v, c.f, 4, .5, hold=S01(c.v[:, 1], .05, .12))  # (no toes)
    c.n = parts.normals(c.v, c.tris())
    eased(d, c, lambda p, a, y, v: (.007 + .011 * S01(y, .10, .30) + .010 * S01(-a, -1.5, -1.22)) if boot else np.full(len(p), .0062))
    c.v[:, 1] = np.maximum(c.v[:, 1], .001)
    c.slot[:] = 0
    def sew(tree):
        tr = Trim()
        for s in (1, -1):
            foot = low_v[np.sign(low_v[:, 0]) == s]; sole(tr, d, s, foot[foot[:, 1] < .12])
            if not boot:  # tongue and buckle on the instep
                a, b = d.j["foot_l" if s > 0 else "foot_r"], d.j["ball_l" if s > 0 else "ball_r"]; at = a + (b - a) * .52; up = unit(np.array([0, 1.0, .45])); h = tree.ray_cast((at + up * .15).tolist(), (-up).tolist(), .3)
                p = np.array(h[0]) + np.array(h[1]) * .004 if h[0] is not None else at + up * .05; n = up; x = unit(np.cross([0, 1, 0], unit((b - a) * [1, 0, 1]))); z = np.cross(x, n)
                w, l = .019, .015; ring = [p + x * w * i + z * l * j - n * abs(i) * .004 for i, j in ((-1, -1), (0, -1.1), (1, -1), (1.05, 0), (1, 1), (0, 1.1), (-1, 1), (-1.05, 0))]; tr.tube(ring, .0024, 5, slot=3, closed=True)
                strap = [[p + x * i * .040 * k + z * j * .011 - n * (.002 + (i * k) ** 2 * .014) for k in (1,)] [0] for i in np.linspace(-1, 1, 7) for j in (-1, 1)]; tr.sheet(np.array(strap).reshape(7, 2, 3), 0, .002)
        return tr
    global low_v
    low_v = c.v.copy()
    if boot:
        for q in [r for r in c.loops()]:  # the top folds over
            m = c.v[q].mean(0); at = lambda k, y: [m + (c.v[i] - m) * k + [0, y, 0] for i in q]
            c.even(q, 4); r2 = c.grow(q, at(1.02, .020)); c.turn(r2, [at(1.10, .022), at(1.14, -.020), at(1.17, -.075)])
    sim = None
    return bake(d, "boots" if boot else "shoes", c, out, sim=sim, trim=sew, layer=1, gap=.0045, hide=.012, soft=1, size=512, extra={"lift": .018})


# ------------------------------------------------ straps and scarves
def strap(tr, line, wide, thick, slot, up=(0, 1, 0), wave=None):
    """A flat band along a closed line of points, standing off the body by its thickness."""
    line = np.asarray(line, float); n = len(line); mid = line.mean(0); t = unit(np.roll(line, -1, 0) - np.roll(line, 1, 0)); o = unit(np.cross(np.broadcast_to(up, (n, 3)), t)); o *= np.sign(((line - mid) * o).sum(1, keepdims=True)); u = unit(np.cross(t, o)); u *= np.sign(u @ np.asarray(up, float))[:, None]
    rows = [line + o * thick * a + u * wide * b for a, b in ((0, -.5), (1, -.47), (1.15, 0), (1, .47), (0, .5))]; k = len(rows); v = np.array(rows).reshape(-1, 3)
    f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(k - 1) for j in range(n)]
    nn = parts.normals(v, parts.triangles(f, v))
    if (nn[n * 2:n * 3] * o).sum() < 0:
        f = [x[::-1] for x in f]
    tr.add(v, f, slot)
    return o


def buckle(tr, p, n, x, w=.026, h=.030, r=.0035):
    y = np.cross(n, x); ring = [p + x * w * i + y * h * j for i, j in ((-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0))]; tr.tube(ring, r, 6, slot=3, closed=True); tr.tube([p - x * w + n * .002, p + x * w * 1.05 + n * .003], r * .7, 5, slot=3)


def belt(d, out):
    tr = Trim(); y = d.waist + .012; line = outline(d, y, .026, 56); strap(tr, line, .046, .0045, 0)
    f = line[0] + [0, 0, .007]; buckle(tr, f, np.array([0, 0, 1.0]), np.array([1.0, 0, 0]))
    end = [outline(d, y - .006 * t - .012 * t * t, .034, 1, lo=.05 + .42 * t)[0] for t in np.linspace(0, 1, 7)]; tr.sheet([[p + [0, .019, 0] for p in end], [p + [0, 0, .001] for p in end], [p - [0, .019, 0] for p in end]], 0, .003)
    solid(d, "belt", tr, out, 4)


def sash(d, out):
    tr = Trim(); n = 64; rows = 13; r = np.random.default_rng(5); g = []; uv = []
    for k in range(rows):
        t = k / (rows - 1); y = d.waist + .050 - .115 * t; body = outline(d, y, .024 + .010 * math.sin(math.pi * t), n, lo=1.15, hi=1.15 + 2 * math.pi); body = np.vstack([body, body[:1]])  # (it closes under the knot)
        an = 1.15 + np.arange(n + 1) * 2 * np.pi / n; wob = .0045 * np.sin(t * 19 + 1.7 * np.sin(an * 2 + 1) + an) + .003 * np.sin(t * 33 + 2.5 * np.sin(an * 3))
        o = unit((body - [0, 0, d.j["pelvis"][2]]) * [1, 0, 1]); body = body + o * (wob - .010 * (k in (0, rows - 1)))[:, None]; g.append(body); uv += [[t * .115, a * .16] for a in an]  # (stripes run the long way of a sash)
    c = ringed(g, closed=False); tr.add(c.v, c.f, 0)
    kn = outline(d, d.waist - .004, .040, 1, lo=1.15)[0]; o = unit(kn * [1, 0, 1])
    ball = [kn + o * .012 + np.array([0, .030 * math.cos(t), 0]) for t in np.linspace(0, math.pi, 6)]; tr.tube(ball, [.010, .022, .027, .027, .022, .010], 8, flat=.7)
    for s, l in ((-1, .30), (1, .24)):
        x = np.cross([0, 1, 0], o); rowsq = [[kn + o * (.010 + .018 * math.sin(2.2 * t) + .006 * math.sin(j * 2.1 + t * 5)) + x * (s * (.012 + .030 * t) + j * (.010 + .020 * t)) - np.array([0, .012 + l * t, 0]) for j in (-1, -.5, 0, .5, 1)] for t in np.linspace(0, 1, 9)]
        tr.sheet(rowsq, 0, .002)
    m = len(tr.v) - len(uv); v = np.array(tr.v[len(uv):]); uv += [[p[0], -p[1]] for p in v]
    solid(d, "sash", tr, out, 4, uv_from=uv, stiff=swung)


def baldric(d, out, over=""):
    top = BVHTree.FromPolygons(*[x.tolist() for x in worn(d, out, over)]) if over else None
    tr = Trim(); pts = []; a, b = np.array([-.115, d.shoulder + .055, d.j["spine_03"][2]]), np.array([.165, d.hip + .035, d.j["pelvis"][2]])
    mid = (a + b) / 2; ax = unit(b - a); z = np.array([0, 0, 1.0]); full = over_body(d, .0); tree = d.tree
    for t in np.linspace(0, 2 * math.pi, 60, endpoint=False):
        q = ax * math.cos(t) + z * math.sin(t); h = tree.ray_cast(mid.tolist(), q.tolist(), .8); r = h[3] if h[0] is not None else .3
        p = mid + q * r
        if abs(p[0]) > .21 and p[1] > d.shoulder - .1: p = mid + q * min(r, np.linalg.norm(a - mid))
        if top is not None:
            k = top.ray_cast((mid + q * (r + .25)).tolist(), (-q).tolist(), .25); p = mid + q * max(r + .030, r + .25 - k[3] if k[0] is not None else 0)
        pts.append(p + unit(p - mid) * (.012 if over else .042))
    pts = np.array(pts)
    for _ in range(5): pts = (np.roll(pts, 1, 0) + 2 * pts + np.roll(pts, -1, 0)) / 4
    pts = pts + unit(pts - mid) * .006
    side = np.cross(ax, z); strap(tr, pts, .055, .004, 0, up=side)
    i = min(range(len(pts)), key=lambda i: abs(pts[i][1] - (d.shoulder - .13)) + (pts[i][2] < 0) * 9); n = unit((pts[i] - mid)); t = unit(pts[(i + 1) % 60] - pts[i - 1]); buckle(tr, pts[i] + n * .007, n, t, .030, .034, .0032)
    solid(d, "baldric_coat" if over else "baldric", tr, out, 5)


def kerchief(d, out):
    tr = Trim(); c = np.array([0, d.neck - .012, d.j["neck_01"][2] + .004]); n = 40; g = []; uv = []; r = np.random.default_rng(2)
    for t in np.arange(n) * 2 * np.pi / n:
        q = np.array([math.sin(t), 0, math.cos(t)]); lift = .026 * (-math.cos(t)) - .022 * S01(math.cos(t), .5, 1.0); o = c + [0, lift, 0]; h = d.tree.ray_cast(o.tolist(), q.tolist(), .3); rad = h[3] if h[0] is not None else .07
        rad = min(rad, .085); g.append(o + q * (rad + .010))
    g = np.array(g)
    for _ in range(4): g = (np.roll(g, 1, 0) + 2 * g + np.roll(g, -1, 0)) / 4
    seg = 12; v = []; f = []
    for i in range(n):
        o = unit((g[i] - c) * [1, 0, 1]); t = 2 * np.pi * i / n
        for k in range(seg):
            a = 2 * np.pi * k / seg; w = 1 + .16 * math.sin(3 * a + 5 * t) + .08 * math.sin(5 * a - 9 * t); v.append(g[i] + o * math.cos(a) * .012 * w + np.array([0, 1, 0]) * math.sin(a) * .024 * w); uv.append([t * .08, a * .02])
    f = [[i * seg + k, ((i + 1) % n) * seg + k, ((i + 1) % n) * seg + (k + 1) % seg, i * seg + (k + 1) % seg] for i in range(n) for k in range(seg)]; tr.add(v, f, 0)
    kn = g[0] + [0, -.012, .012]; first = len(tr.v); tr.tube([kn + [0, .020 * math.cos(t), .006 * math.sin(t)] for t in np.linspace(0, math.pi, 6)], [.008, .016, .020, .020, .016, .008], 8, flat=.8)
    for s in (-1, 1):
        tr.sheet([[kn + [s * (.010 + .040 * t) + j * .017 * (1 - t * .75) * (1 + t), -.010 - .085 * t, .010 + .010 * math.sin(3 * t) - .012 * t + .003 * j * j] for j in (-1, -.33, .33, 1)] for t in np.linspace(0, 1, 6)], 0, .0022)
    uv += [[p[0], -p[1]] for p in tr.v[first:]]
    solid(d, "kerchief", tr, out, 4, uv_from=uv)


# ------------------------------------------------ hats
class Skull:
    """The head as distances from its middle: hats are drawn round it."""
    def __init__(self, d):
        d.hn = d.W[:, rig.INDEX["Head"]] + d.W[:, rig.INDEX["neck_01"]]
        self.d = d; top = d.body[:, 1].max(); self.c = np.array([0, top - .105, d.j["Head"][2] - .012]); self.top = top
        high = d.body[:, 1] > d.j["Head"][1] - .02; tri = d.tris[[d.hn[t].min() > .5 or high[t].all() for t in d.tris]]; self.tree = BVHTree.FromPolygons(d.body.tolist(), tri.tolist())

    def at(self, t, y, gap):
        """Angle round the head (0 ahead), height above the middle, distance off the skin."""
        q = np.array([math.sin(t), 0, math.cos(t)]); o = self.c + [0, y, 0]; h = self.tree.ray_cast((o + q * .4).tolist(), (-q).tolist(), .4); r = .4 - h[3] if h[0] is not None else 0
        return o + q * (r + gap), q, r


def hat_rows(sk, band, high, gap, n, rows, crown):
    """From the band up: `band(t)` = height of the rim by angle, crown(k, r0) -> (share of the band's radius, height 0..1)."""
    ang = np.arange(n) * 2 * np.pi / n; R = np.array([sk.at(t, band(t), 0)[2] for t in ang])
    med = np.median([np.roll(R, i) for i in range(-9, 10)], 0); R = np.where(np.abs(R - med) > .012, med, R)  # (a ray that slipped past the skull)
    soft = np.mean([np.roll(R, i) for i in range(-5, 6)], 0); R = np.maximum(soft, R - .003)  # a hat is rounder than a head
    g = []
    for k in range(rows):
        row = []
        for t, r in zip(ang, R):
            o = sk.c + [0, band(t), 0]; q = np.array([math.sin(t), 0, math.cos(t)]); s, h = crown(k / (rows - 1)); up = band(t) + (high - band(t)) * h
            under = [sk.at(t, up + e, 0)[2] for e in (-.012, 0, .008)]; full = max([u for u in under if u < r + .03] or [0])  # never inside the skull at any height
            x = o + q * max((r + gap) * s, full + .0075); x[1] = o[1] + (high - band(t)) * h; row.append(x)
        g.append(row)
    return g


def lid(tr, g, slot, uv, flip=False):
    """Rows of rings closed with a point at the top."""
    g = np.array(g); h, n = g.shape[:2]; v = np.vstack([g.reshape(-1, 3), g[-1].mean(0)]); f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(h - 1) for j in range(n)] + [[(h - 1) * n + j, (h - 1) * n + (j + 1) % n, h * n] for j in range(n)]
    tr.add(v, f, slot); uv += [[math.atan2(p[0] - g[0][:, 0].mean(), p[2] - g[0][:, 2].mean()) * .11, -p[1]] for p in v]


def brimmed(d, name, out, corners, wide, turn, flat, crown_h, crown, tilt=.10, braid=True, sweep=0.0, thick=.004):
    sk = Skull(d); tr = Trim(); uv = []; n = 72; band = lambda t: .012 + tilt * -.35 * math.cos(t) * .4; gap = .012
    g = hat_rows(sk, band, crown_h, gap, n, 9, crown); lid(tr, g, 0, uv)
    ang = np.arange(n) * 2 * np.pi / n
    near = lambda t: min(abs((t - c + math.pi) % (2 * math.pi) - math.pi) for c in corners) if corners else 9
    rows = [np.array(g[0])]; steps = 9; o = np.array([sk.c[0], 0, sk.c[2]]); cur = rows[0].copy(); cur_t = np.zeros(n)
    for k in range(1, steps):
        s = k / (steps - 1); nxt = []
        for j, t in enumerate(ang):
            up = flat + (turn - flat) * S01(near(t), .10, .72) if corners else flat + sweep * math.cos(2 * t); a = math.radians(up) * float(S01(s, .10, .62)); w = wide(t) / (steps - 1); q = unit((rows[0][j] - o) * [1, 0, 1]); nxt.append(cur[j] + q * math.cos(a) * w + np.array([0, math.sin(a) * w, 0]))
        cur = np.array(nxt); rows.append(cur)
    # a cocked brim pulls straight between its points
    R = np.array(rows); h = len(rows); v = R.reshape(-1, 3); f = [[i * n + (j + 1) % n, i * n + j, (i + 1) * n + j, (i + 1) * n + (j + 1) % n] for i in range(h - 1) for j in range(n)]
    nn = parts.normals(v, parts.triangles(f, v)); w = np.vstack([v + nn * 0, v - nn * thick]); m = len(v)
    f2 = f + [[m + a for a in x[::-1]] for x in f] + [[(h - 1) * n + (j + 1) % n, (h - 1) * n + j, m + (h - 1) * n + j, m + (h - 1) * n + (j + 1) % n][::-1] for j in range(n)]
    tr.add(w, f2, 0); uv += [[math.atan2(p[0], p[2] - sk.c[2]) * .16, np.linalg.norm((p - o) * [1, 0, 1])] for p in w]
    if braid:
        k = len(tr.v); tr.tube(R[-1], .0045, 6, slot=1, closed=True); tr.tube(np.array(g[0]) + unit((np.array(g[0]) - o) * [1, 0, 1]) * .003 + [0, .012, 0], .0085, 6, slot=1, closed=True, flat=.35, up=(1, 0, 0) if False else None); uv += [[p[0], -p[1]] for p in tr.v[k:]]
    # leaning a little
    a = math.radians(-6); V = np.array(tr.v); piv = sk.c + [0, .02, 0]; q = V - piv; V = piv + np.stack([q[:, 0], q[:, 1] * math.cos(a) - q[:, 2] * math.sin(a), q[:, 1] * math.sin(a) + q[:, 2] * math.cos(a)], 1); tr.v = list(V)
    solid(d, name, tr, out, 6, uv_from=uv, head=True, extra={"hat": np.array([sk.c[1] + .012, .0]), "hat_gap": gap})


dome = lambda flat_at=.0, p=2.2: (lambda t: ((1 - t ** p) ** (1 / p) if t < 1 else 0.0, t))
def felt(t):  # a hat crown: straight up, then rounded over
    a = t * math.pi / 2; return (max(math.cos(a), .0) ** .42, math.sin(a) ** .85)
def straw_crown(t):
    return (1.0 - .06 * t, t * 1.35) if t < .74 else (max((1 - (t - .74) / .26), 0) * .95, 1.0)


def tricorn(d, out):
    brimmed(d, "tricorn", out, [0.0, 2.25, -2.25], lambda t: .118, 84, 14, .118, felt)
def bicorne(d, out):
    brimmed(d, "bicorne", out, [math.pi / 2, -math.pi / 2], lambda t: .125 + .035 * abs(math.cos(t)), 88, 24, .118, felt)
def straw(d, out):
    brimmed(d, "straw", out, [], lambda t: .115, 0, -7, .112, straw_crown, braid=True, sweep=5, thick=.003)


def bandana(d, out):
    sk = Skull(d); tr = Trim(); uv = []; n = 64; band = lambda t: .024 * math.cos(t) - .030 * (1 - math.cos(t)) * .5 + .010; g = []; rows = 12
    for k in range(rows):
        s = k / (rows - 1); row = []
        for t in np.arange(n) * 2 * np.pi / n:
            y = band(t) + (sk.top - sk.c[1] - band(t)) * math.sin(s * math.pi / 2) ** 1.0 * .985; p, q, r = sk.at(t, y, .0065 + .0030 * math.sin(3 * t + 9 * s) * (1 - s) + .0022 * math.sin(11 * t + 4 * s) * (1 - s) + .004 * (k == 1))
            row.append(p)
        g.append(row)
    lid(tr, g, 0, uv); first = len(tr.v); kn = sk.at(math.pi, band(math.pi) + .012, .014)[0]
    tr.tube([kn + [x, .004 * math.cos(x * 200), 0] for x in np.linspace(-.022, .022, 6)], [.007, .014, .017, .017, .014, .007], 8, flat=.8)
    for s, l in ((-1, .13), (1, .16)):
        tr.sheet([[kn + [s * (.010 + .022 * t) + j * (.008 + .012 * t), -.010 - l * t, -.006 - .020 * math.sin(2.4 * t) + .004 * math.sin(j * 3)] for j in (-1, -.33, .33, 1)] for t in np.linspace(0, 1, 7)], 0, .002)
    uv += [[p[0], -p[1]] for p in tr.v[first:]]
    solid(d, "bandana", tr, out, 6, uv_from=uv, head=True, extra={"hat": np.array([sk.c[1] + .004, .35]), "hat_gap": .004}, stiff=lambda d, v, w: tail_swing(d, v, w, kn))


def tail_swing(d, v, w, kn):
    out = w.copy()
    for i, p in enumerate(v):
        k = float(S01(kn[1] - p[1], .015, .07)) * (p[2] < kn[2] + .03)
        if k > 0:
            out[i] = 0; out[i, rig.INDEX["Head"]] = 1 - k; out[i, rig.INDEX["tail_a"]] = k
    return out


def cap(d, out):
    sk = Skull(d); tr = Trim(); uv = []; n = 56; g = []; rows = 13; band = lambda t: .034 * math.cos(t) - .006; high = sk.top - sk.c[1] + .022
    for k in range(rows):
        s = k / (rows - 1); row = []; b = s * math.pi / 2
        for t in np.arange(n) * 2 * np.pi / n:
            rim, q, r = sk.at(t, band(t), .011); y = band(t) + (high - band(t)) * math.sin(b); o = np.array([sk.c[0], sk.c[1] + y, sk.c[2]])
            row.append(o + q * (r + .011) * max(math.cos(b), 0) ** .62 + np.array([0, -.006, -.026]) * float(S01(s, .45, 1)) + q * .0035 * math.sin(3 * t + 6 * s) * math.sin(b * 2))
        g.append(row)
    lid(tr, g[:-1], 0, uv); first = len(tr.v); fold = []
    for y, o in ((.000, .005), (-.004, .011), (.018, .014), (.038, .011), (.042, .004)):
        fold.append([sk.at(t, band(t) + y, .010 + o)[0] for t in np.arange(n) * 2 * np.pi / n])
    c = ringed(fold[::-1]); tr.add(c.v, c.f, 0); uv += [[math.atan2(p[0], p[2] - sk.c[2]) * .11, -p[1]] for p in tr.v[first:]]
    solid(d, "cap", tr, out, 6, uv_from=uv, head=True, extra={"hat": np.array([sk.c[1] + .008, .28]), "hat_gap": .006})


def mobcap(d, out):
    sk = Skull(d); tr = Trim(); uv = []; n = 96; band = lambda t: .044 * math.cos(t) + .002; g = []; rows = 14; high = sk.top - sk.c[1] + .030
    for k in range(rows):
        s = k / (rows - 1); row = []; b = s * math.pi / 2
        for t in np.arange(n) * 2 * np.pi / n:
            rim, q, r = sk.at(t, band(t), .008); y = band(t) + (high - band(t)) * math.sin(b); o = np.array([sk.c[0], sk.c[1] + y, sk.c[2]])
            full = .026 * float(S01(s, 0, .22)); row.append(o + q * ((r + .006 + full) * max(math.cos(b), 0) ** .60 + .0040 * math.sin(24 * t) * (1 - s) ** 1.6 * float(S01(s, .02, .15))) + np.array([0, -.004, -.016]) * float(S01(s, .3, 1)))
        g.append(row)
    lid(tr, g[:-1], 0, uv); first = len(tr.v)
    fr = [[sk.at(t, band(t) - y, .007 + o + a * math.sin(24 * t))[0] for t in np.arange(n) * 2 * np.pi / n] for y, o, a in ((.0, .001, .0), (.010, .007, .003), (.022, .015, .006))]; c = ringed(fr); tr.add(c.v, c.f, 0); uv += [[math.atan2(p[0], p[2] - sk.c[2]) * .11, -p[1]] for p in tr.v[first:]]
    k = len(tr.v); tr.tube([sk.at(t, band(t) + .004, .010)[0] for t in np.arange(48) * 2 * np.pi / 48], .009, 6, slot=1, closed=True, flat=.35); uv += [[p[0], -p[1]] for p in tr.v[k:]]
    solid(d, "mobcap", tr, out, 6, uv_from=uv, head=True, extra={"hat": np.array([sk.c[1] + .004, .33]), "hat_gap": .006})


RECIPES = {"breeches": breeches, "trousers": lambda d, o: breeches(d, o, True), "stockings": stockings, "shirt": shirt, "shirt_rolled": lambda d, o: shirt(d, o, True),
           "waistcoat": waistcoat, "jacket": lambda d, o: coat(d, o, False), "coat": coat, "shoes": footwear, "boots": lambda d, o: footwear(d, o, True), "belt": belt, "sash": sash, "baldric": baldric, "baldric_coat": lambda d, o: baldric(d, o, "coat"),
           "kerchief": kerchief, "tricorn": tricorn, "bicorne": bicorne, "straw": straw, "bandana": bandana, "cap": cap, "apron": apron}
WOMEN = {"chemise": lambda d, o: shirt(d, o, chemise=True), "skirt": skirt, "bodice": bodice, "mobcap": mobcap}

if __name__ == "__main__":
    out, sex, names = sys.argv[sys.argv.index("--") + 1:][:3]
    os.makedirs(out, exist_ok=True)
    T.fresh()
    d = Dummy(sex); R = dict(RECIPES, **(WOMEN if sex == "f" else {}))
    for n in (R if names == "all" else names.split(",")):
        R[n](d, out)
