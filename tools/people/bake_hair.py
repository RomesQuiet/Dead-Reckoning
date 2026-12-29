"""Every head of hair, combed lock by lock over the skull (2026-12-26). Roots are strewn over the scalp; each lock grows the
way that style is combed, sinks under its own weight, lies on the head, the neck and the shoulders and never goes through.
Bottom locks are full and close, the ones above thinner and freer, and a few single hairs stand off: that is what
keeps it from looking like a cap. Neighbours belong to one lock: they follow its leading strand and draw together towards
the tip (2026-12-29: each strip went its own way, which is what made a head of hair look like straw).
blender -b --factory-startup --python bake_hair.py -- <bake folder> [style,style... [m|f]]"""
import sys, os, math, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts, tailor as T, hair_cards as H
from wardrobe import S01, Skull, unit
from tailor import Dummy, BVHTree
A = sys.argv[sys.argv.index("--") + 1:]; OUT = A[0]; ONLY = A[1].split(",") if len(A) > 1 and A[1] != "all" else None; SEXES = A[2] if len(A) > 2 else "mf"
I = rig.INDEX; STRAIGHT, WAVY, COARSE, COIL = 0, 1, 2, 3
T.fresh()

class Head:
    def __init__(self, sex):
        self.sex = sex; self.d = d = Dummy(sex); self.sk = Skull(d); self.c = self.sk.c.copy(); self.V, self.N = d.body, d.nrm
        self.scalp = np.load(OUT + "/paint_%s.npz" % sex)["paint"][:, 1] / 255.0
        q = (self.V - self.c); self.q = q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9)
        t = d.tris[(self.scalp[d.tris] > .35).all(1)]; self.t = t; e = np.cross(self.V[t[:, 1]] - self.V[t[:, 0]], self.V[t[:, 2]] - self.V[t[:, 0]]); self.ar = np.linalg.norm(e, axis=1)
        high = self.V[:, 1] > d.j["spine_03"][1] - .10; tri = d.tris[high[d.tris].all(1)]; arms = d.W[:, [I["hand_l"], I["hand_r"], I["lowerarm_l"], I["lowerarm_r"]]].sum(1); tri = tri[(arms[tri] < .3).all(1)]
        self.tree = BVHTree.FromPolygons(self.V.tolist(), tri.tolist()); self.neck = d.j["neck_01"]; self.chin = self.V[(self.d.hn > .5) & (np.abs(self.V[:, 0]) < .01)][:, 2].max()

    def roots(self, n, rng, want=None, rim=False):
        k = rng.choice(len(self.t), n * 6, p=self.ar / self.ar.sum()); b = rng.dirichlet((1, 1, 1), n * 6); p = (self.V[self.t[k]] * b[:, :, None]).sum(1); u = unit((self.N[self.t[k]] * b[:, :, None]).sum(1)); s = (self.scalp[self.t[k]] * b).sum(1)
        ok = s > rng.uniform(.30, .92, len(s))  # (the hairline thins out, it is no edge)
        if want is not None: ok &= want(p - self.c)
        if rim: ok &= s < .80  # (only along the hairline)
        p, u, k, b, s = p[ok], u[ok], k[ok], b[ok], s[ok]
        # spread evenly: each next root is the best of a few throws
        take = [0]; left = list(range(1, len(p)))
        P = p[:1]
        while len(take) < min(n, len(p)) and left:
            c = [left[i] for i in rng.integers(0, len(left), 5)]; dd = [np.min(((P - p[i]) ** 2).sum(1)) for i in c]; i = c[int(np.argmax(dd))]; take.append(i); left.remove(i); P = np.vstack([P, p[i]])
        return p[take], u[take], self.t[k[take]], b[take], s[take]

    def clear(self, p, gap, hug=0.0):
        gap = gap + .016 * float(S01(self.neck[1] + .02 - p[1], 0, .05))  # (a shirt lies there; whatever else is worn: People.cs Over)
        at, n, k, dist = self.tree.find_nearest(p.tolist())
        if at is None: return p, np.array([0, 1.0, 0])
        n = np.array(n); s = (p - np.array(at)) @ n
        if s < gap: p = p + n * (gap - s)
        elif hug and s > gap: p = p - n * (s - gap) * hug
        return p, n


def grow(h, s, p, n, L, swirl, off, rise, lead=None):
    """One strand from its root: (points, outward directions). lead = the points of the lock's leading strand."""
    m = s.get("parts", 4); step = L / (m - 1); u = n; way = unit(np.asarray(s["way"]((p - h.c) / .1, None), float)); g = way - u * (way @ u); g = unit(g if np.linalg.norm(g) > .05 else np.cross(u, [1, 0, .3])); dirn = unit(g + u * rise)
    pts = [p - u * .0006 - g * .0045]; ups = [u]; x, nn = h.clear(p + g * min(.005, step * .3) + u * .0016, .0014 + off * .35); pts.append(x); ups.append(u)  # (out of the skin at once: the first piece used to run under it, and left every root bald)
    for k in range(1, m):
        at = pts[-1]; f = k / (m - 1); w2 = unit(np.asarray(s["way"]((at - h.c) / .1, None), float)); dirn = unit(dirn * (1 - s.get("obey", .5)) + w2 * s.get("obey", .5) + np.array([0, -1, 0]) * s.get("fall", .3) * f + swirl * .5); x = at + dirn * step
        if lead is not None: x = x + (lead[min(k + 1, len(lead) - 1)] - x) * s.get("draw", .5) * f ** 1.2
        x, nn = h.clear(x, .0015 + off * (min(k, 2) / 2) + s.get("puff", 0.0) * math.sin(math.pi * min(f * .8 + .1, 1)), s.get("hug", 0.0) if x[1] > h.c[1] - .03 else s.get("hug", 0.0) * .25)
        if (x - at) @ (x - at) < (step * .25) ** 2: x = at + unit(x - at + 1e-6) * step * .25
        x = at + unit(x - at) * step; dirn = unit(x - at); pts.append(x); out_ = unit((x - h.c) * [1, .35, 1]); ups.append(unit(nn * (1 if f < .5 else .5) + out_ * .5))
    pts = np.array(pts)
    for _ in range(3): pts[1:-1] += (.25 * (pts[:-2] + pts[2:]) - .5 * pts[1:-1]) * .8  # (hair bends, it has no corners)
    for k in range(1, m + 1): pts[k] = h.clear(pts[k], .0013 + off * (.35 if k == 1 else .7))[0]
    return pts, np.array(ups)


def comb(h, rng, sets):
    """-> lines of points, outward directions, widths, locks, pictures, root triangles and shares."""
    out = []
    for s in sets:
        p, n, tri, b, edge = h.roots(s["n"], rng, s.get("where"), s.get("rim", False)); rag = s.get("ragged", .2); stray = s.get("stray", .12)
        every = s.get("lock", 9); many = max(len(p) // every, 1); lead = []  # (roots come out evenly spread, so the first ones are too)
        ways = np.array([unit(np.asarray(s["way"]((q - h.c) / .1, None), float)) for q in p])
        for i in range(many):
            swirl = rng.normal(0, stray, 3); L = s["long"]((p[i] - h.c) / .1) * rng.uniform(1 - rag, 1 + rag * .6); off = s["off"] * rng.uniform(.5, 1.6); rise = s.get("rise", .25) * rng.uniform(.6, 1.5)
            lead.append((swirl, L, off, rise, grow(h, s, p[i], n[i], L, swirl, off, rise)[0]))
        for i in range(len(p)):
            d = ((p[:many] - p[i]) ** 2).sum(1) + .0012 * (1 - ways[:many] @ ways[i]); k = i if i < many else int(np.argmin(d)); swirl, L, off, rise, line = lead[k]
            L2 = (L * .7 + .3 * s["long"]((p[i] - h.c) / .1)) * rng.uniform(1 - rag * .6, 1 + rag * .3); pts, ups = grow(h, s, p[i], n[i], L2, swirl * .85 + rng.normal(0, stray * .35, 3), off * rng.uniform(.7, 1.3), rise * rng.uniform(.8, 1.2), None if i < many or d[k] > .0009 else line)
            wide = s["wide"] * rng.uniform(.75, 1.25) * (1 if edge[i] > .92 else .7); lock = s["locks"][rng.integers(len(s["locks"]))] if edge[i] > .9 else [4, 5, 6][rng.integers(3)]
            out.append((pts, ups, wide, lock, s["kind"], tri[i], b[i]))
    return out


def save(h, name, locks, tail=None, extra=None, turn=.65, file=None):
    L, U, W, K, P, R, B = [list(x) for x in zip(*locks)]; v, f, uv = H.cards(L, U, W, K, P, cup=.10); per = [len(l) * 3 for l in L]; own = np.repeat(np.arange(len(L)), per)
    ref, w = np.array(R)[own], np.array(B)[own]; up = np.concatenate([np.repeat(u, 3, 0) for u in U])
    if extra:  # solid plaits and knots: (points, faces, uv, outward)
        for ev, ef, eu, eo in extra:
            k = len(v); v = np.vstack([v, ev]); f = list(f) + [[a + k for a in x] for x in ef]; uv = np.vstack([uv, eu]); up = np.vstack([up, eo]); own = np.append(own, np.full(len(ev), own.max() + 1)); base = h.c + [0, -.04, -.09]
            r1, w1 = parts.nearest(np.repeat(base[None], len(ev), 0), h.d.body, h.d.tris, back=np.array([h.d.hn[t].min() > .5 for t in h.d.tris])); ref = np.vstack([ref, r1]); w = np.vstack([w, w1])
    n = len(v); bn = np.zeros((n, 4), int); sh = np.zeros((n, 4)); bn[:, 0], bn[:, 1], bn[:, 2] = I["Head"], I["tail_a"], I["tail_b"]
    k1, k2 = tail(v) if tail else (np.zeros(n), np.zeros(n)); sh[:, 0] = 1 - k1; sh[:, 1] = k1 * (1 - k2); sh[:, 2] = k1 * k2
    p = parts.piece(name, "strand", v, f, f, uv, ref, w, bn, sh); o = up[p["weld"]]; own2 = own[p["weld"]]
    p["nrm"] = unit(o * turn + p["nrm"] * np.sign((p["nrm"] * o).sum(1, keepdims=True) + 1e-9) * (1 - turn)); p["tan"] = parts.tangents(p["pos"], p["uv"], p["tris"], p["nrm"]); p["card"] = own2[p["tris"][:, 0]]
    p["slot"] = np.clip(H.shaded(p["pos"], p["tris"], o) * 255, 8, 255).astype(int)
    parts.save(OUT + "/%s_%s.npz" % (h.sex, file or "hair_" + name), p); print(h.sex, name, len(L), "locks", len(p["tris"]), "triangles", flush=True)


crown = np.array([.12, .80, -.55])
def from_crown(q, r=None):  # out from the whorl at the back of the head and down: how short hair grows
    w = unit(q) - unit(crown); return w * [1, .6, 1] + [0, -.55 * S01(np.linalg.norm(w), .3, 1.2), 0]
def back(q, r=None):  # combed back over the head and behind the ears
    s = S01(-q[2], .1, .9); return [-.42 * np.sign(q[0]) * s * min(abs(q[0]) * 2, 1), -.10 - .85 * S01(-q[2], .2, .95) - .25 * S01(-q[1], -.3, .5), -1.0 + .75 * s]
def nape(h):  # drawn together at a point behind the neck
    tie = h.sk.at(math.pi, -.050, .014)[0]; t = (tie - h.c) / .1
    def way(q, r=None): g = t - np.asarray(q); return unit(g) + [0, -.10, -.55 * S01(q[2], -.5, .3)]
    return tie, way
def parted(at, down=1.0):  # falls to both sides of a parting; on the shoulder it slides off in front or behind
    def way(q, r=None): x = q[0] - at; top = S01(q[1], .25, .85); on = S01(-q[1], .9, 1.4) * S01(abs(q[0]), .45, .9); return np.array([-.9 * np.sign(q[0]) * on, 0, (.5 if q[2] > .1 else -.7) * on]) + [np.sign(x) * (1.0 * top + .02), -.12 - 1.4 * down * (1 - top), -.22 * top - .08 - .15 * (abs(q[0]) < .3)]
    return way
def swept(q, r=None): return [.75 * S01(q[1], .1, .8) + .15 * np.sign(q[0]), -.2 - .8 * (1 - S01(q[1], 0, .7)), .55 * S01(q[2] + .6, 0, .8) - .30 - .35 * S01(q[2], .5, 1.0)]
behind = lambda h: (lambda v: (S01(h.c[1] - .02 - v[:, 1], 0, .09) * S01(h.c[2] + .02 - v[:, 2], 0, .05), S01(h.c[1] - .13 - v[:, 1], 0, .09)))
FULL, MID, LOOSE, WISP = [0, 1], [2, 3], [4, 5], [6, 7]

def tube(line, r, lock, kind, seg=7, v=(0, 1), about=None):
    line = np.asarray(line, float); n = len(line); r = np.broadcast_to(r, n); tan = unit(np.gradient(line, axis=0)); V, UV, O = [], [], []
    for i in range(n):
        a = unit(np.cross(tan[i], [0.2, .1, 1])); b = np.cross(tan[i], a)
        for k in range(seg + 1): t = 2 * math.pi * k / seg; o = a * math.cos(t) + b * math.sin(t); V.append(line[i] + o * r[i]); O.append(o); UV.append([kind + (lock + .06 + .88 * k / seg) / 8, 1 - (v[0] + (v[1] - v[0]) * i / (n - 1))])
    F = [[i * (seg + 1) + k, i * (seg + 1) + k + 1, (i + 1) * (seg + 1) + k + 1, (i + 1) * (seg + 1) + k] for i in range(n - 1) for k in range(seg)]
    return np.array(V), F, np.array(UV), np.array(O)

def plait(h, tie, length, r):
    out = []; t = np.linspace(0, 1, 26); way = np.stack([0 * t, -length * t, -.018 * np.sin(t * 2.4)], 1)
    pts = [tie + w for w in way]; pts = np.array([h.clear(p, .012 + r)[0] for p in pts])
    for s in range(3):
        a = t * length / (r * 5.2) * 2 * math.pi + s * 2 * math.pi / 3; k = r * (1 - .45 * t); line = pts + np.stack([np.sin(a) * k * .95, 0 * a, np.sin(2 * a) * k * .50], 1); out.append(tube(line, k * .72, s % 2, 0, 7, (.02, .75)))
    return out, pts[-1]

for sex in SEXES:
    h = Head(sex); w = sex == "f"; rng = np.random.default_rng(5)
    def do(name, sets, **kw):
        if ONLY is None or name in ONLY: save(h, name, comb(h, rng, sets), **kw)
    short = lambda k: (lambda q: k * (.75 + .45 * S01(q[1], -.2, .8)))
    face = lambda way, much=.9: (lambda q, r=None: np.asarray(way(q)) + np.array([0, 0, -much]) * S01(q[2], .25, .8) * (1 - S01(q[1], .55, .95)))  # (kept out of the face, behind the cheekbones)
    fine = lambda way, long, n=130: dict(n=n, way=way, long=lambda q: long, wide=.0075, off=.0008, rise=.22, kind=STRAIGHT, locks=LOOSE + WISP, parts=3, rim=True, lock=2, stray=.30, obey=.6, hug=.6)  # the short fine hairs a hairline ends in
    do("short03", [dict(n=560, way=from_crown, long=short(.020), wide=.0150, off=.001, rise=.40, kind=WAVY, locks=FULL, parts=3, obey=.3, fall=.0, lock=5), dict(n=820, way=from_crown, long=short(.026), wide=.0105, off=.003, rise=.60, kind=COIL, locks=MID + FULL, parts=4, obey=.45, fall=.15, stray=.40, lock=3, draw=.2), fine(from_crown, .012)], turn=.7)
    do("short01", [dict(n=520, way=swept, long=short(.042), wide=.0165, off=.0012, rise=.15, kind=STRAIGHT, locks=FULL, hug=.8, obey=.6, lock=8), dict(n=400, way=swept, long=short(.056), wide=.0145, off=.006, rise=.40, kind=WAVY, locks=MID + FULL, stray=.26, puff=.006, hug=.4, obey=.5, lock=11, draw=.65), dict(n=80, way=swept, long=short(.058), wide=.0090, off=.010, rise=.55, kind=WAVY, locks=LOOSE + WISP, stray=.35, puff=.007, hug=.3, lock=3), fine(swept, .016)])
    whorl = lambda long, n=70: dict(n=n, where=lambda q: (np.abs(q[:, 0]) < .030) & (q[:, 1] > .02) & (q[:, 2] < .035), way=lambda q, r=None: [.35 * math.sin(q[2] * 40), -.35 - .6 * S01(-q[2], .2, .9), -1.0], long=lambda q: long, wide=.0150, off=.0035, rise=.10, kind=STRAIGHT, locks=FULL, hug=.8, parts=5, obey=.7, lock=6, stray=.10)  # over the crown, where a parting ends
    side = face(parted(.45, .9), 1.1)
    do("short02", [dict(n=540, way=side, long=short(.060), wide=.0175, off=.0012, rise=.12, kind=STRAIGHT, locks=FULL, hug=.8, obey=.65, lock=8), dict(n=430, way=side, long=short(.074), wide=.0155, off=.005, rise=.24, kind=WAVY, locks=MID + FULL, stray=.13, puff=.007, hug=.5, obey=.6, lock=12, draw=.55, ragged=.2), dict(n=80, way=side, long=short(.080), wide=.0090, off=.010, rise=.40, kind=WAVY, locks=LOOSE + WISP, stray=.28, puff=.009, hug=.35, obey=.5, lock=3), whorl(.055), fine(side, .018)])
    far = lambda q: .055 + .070 * S01(q[2], -.8, .9)
    do("short04", [dict(n=540, way=back, long=far, wide=.0180, off=.0012, rise=.12, kind=STRAIGHT, locks=FULL, hug=.8, parts=5, lock=9), dict(n=360, way=back, long=far, wide=.0155, off=.005, rise=.26, kind=WAVY, locks=MID + FULL, hug=.4, parts=5, stray=.11, lock=12, draw=.65), dict(n=80, way=back, long=far, wide=.0085, off=.008, rise=.4, kind=WAVY, locks=WISP + LOOSE, parts=5, stray=.25, lock=3), fine(back, .020)])
    tie, to = nape(h); reach = lambda q: np.linalg.norm((tie - h.c) / .1 - q) * .1 * 1.10 + .006
    drawn = [dict(n=600, way=to, long=reach, wide=.0185, off=.0014, rise=.10, kind=STRAIGHT, locks=FULL, hug=.8, parts=6, obey=.75, fall=.0, ragged=.05, lock=8, draw=.25), dict(n=300, way=to, long=reach, wide=.0150, off=.0045, rise=.20, kind=STRAIGHT, locks=MID + FULL, hug=.5, parts=6, obey=.75, fall=0, ragged=.05, lock=9, draw=.4), dict(n=70, way=to, long=lambda q: reach(q) * .8, wide=.0080, off=.006, rise=.2, kind=WAVY, locks=WISP + LOOSE, parts=5, obey=.65, fall=.1, stray=.14, hug=.3, lock=2), fine(to, .024, 150)]
    def tail_locks(at, n, long, r, t0):
        L = []
        for i in range(n):
            a = rng.uniform(0, 6.28); s = np.array([math.cos(a), 0, math.sin(a)]) * math.sqrt(rng.uniform(.02, 1)); l = rng.uniform(.72, 1.05) * long; q = [at + s * r * .5 + [0, .012, 0]]
            for k in range(1, 6): f = k / 5; q.append(h.clear(at + s * r * (.75 + math.sin(f * 2.6)) + [0, -l * f, -.012 * math.sin(f * 3)], .010)[0])
            L.append((q, np.repeat(unit(s * [1, 0, 1] + [0, .1, -.25])[None], 6, 0), .016 * rng.uniform(.7, 1.2), [0, 1, 2, 3, 4][rng.integers(5)], WAVY, *t0))
        return L
    if ONLY is None or "queue" in ONLY:  # tied at the nape with a ribbon (bake_beards.py makes that, at the same place)
        base = h.sk.at(math.pi, -.052, .012)[0] + np.array([0, -.010, -.012]); near = np.argmin(((h.V - base) ** 2).sum(1)); tr = h.d.tris[np.nonzero((h.d.tris == near).any(1))[0][0]]
        save(h, "queue", tail_locks(base, 90, .19, .013, (tr, np.array([1., 0, 0]))), tail=behind(h), file="queue")
    if ONLY is None or "ponytail01" in ONLY:
        L = comb(h, rng, drawn); L += tail_locks(tie, 120, .28 if w else .21, .016, (L[0][5], L[0][6]))  # (their scalp point: only the build of the head moves it)
        save(h, "ponytail01", L, tail=behind(h), extra=[tube([tie + [0, .006 - .012 * t, 0] for t in np.linspace(0, 1, 4)], [.0125, .0145, .0145, .0125], 0, STRAIGHT, 9, (.1, .2))])
    if ONLY is None or "braid01" in ONLY:
        P, end = plait(h, tie, .30 if w else .20, .0165); L = comb(h, rng, drawn)
        for i in range(26): a = rng.uniform(0, 6.28); s = np.array([math.cos(a), 0, math.sin(a)]); L.append(([end + s * .004, end + s * .010 + [0, -.022, 0], end + s * .006 + [0, -.048, 0]], np.repeat(unit(s)[None], 3, 0), .012, [2, 3, 4][i % 3], STRAIGHT, L[0][5], L[0][6]))
        save(h, "braid01", L, tail=behind(h), extra=P)
    mid = parted(.0, 1.0); loose = lambda k: (lambda q: k * (1.0 - .12 * S01(q[2], .2, .9)) + .05 * S01(q[1], 0, .9))
    do("long01", [dict(n=520, way=face(mid), long=loose(.33 if w else .27), wide=.0205, off=.002, rise=.08, kind=STRAIGHT, locks=FULL, hug=.85, parts=9, obey=.75, fall=.9, lock=9), dict(n=360, way=face(mid), long=loose(.35 if w else .28), wide=.0185, off=.008, rise=.15, kind=WAVY, locks=MID + FULL, parts=9, obey=.7, fall=.9, puff=.006, stray=.07, hug=.65, lock=13, draw=.6, ragged=.22), dict(n=80, way=face(mid), long=loose(.32), wide=.0090, off=.012, rise=.22, kind=WAVY, locks=LOOSE + WISP, parts=9, obey=.65, fall=.8, puff=.008, stray=.09, hug=.5, lock=3), whorl(.16), fine(face(mid), .030)], tail=behind(h))
    do("bob02", [dict(n=520, way=face(parted(.25)), long=loose(.155), wide=.0200, off=.002, rise=.08, kind=STRAIGHT, locks=FULL, hug=.85, parts=7, obey=.75, fall=.8, ragged=.14, lock=9), dict(n=370, way=face(parted(.25)), long=loose(.172), wide=.0180, off=.009, rise=.18, kind=WAVY, locks=MID + FULL, parts=7, obey=.7, fall=.8, puff=.008, stray=.08, ragged=.18, hug=.6, lock=13, draw=.6), dict(n=80, way=face(parted(.25)), long=loose(.165), wide=.0090, off=.012, rise=.25, kind=WAVY, locks=LOOSE + WISP, parts=7, obey=.65, fall=.7, puff=.009, stray=.11, hug=.5, lock=3), whorl(.12), fine(face(parted(.25)), .028)])
    out_ = lambda q, r=None: unit(q) + (r.normal(0, .35, 3) if r is not None else 0)
    do("afro01", [dict(n=480, way=from_crown, long=lambda q: .024, wide=.0210, off=.002, rise=.5, kind=COIL, locks=FULL, parts=3, obey=.2, fall=0, lock=5), dict(n=760, way=out_, long=lambda q: .038, wide=.0210, off=.008, rise=1.6, kind=COIL, locks=FULL + MID, parts=3, obey=.5, fall=0, stray=.5, ragged=.3, lock=4), dict(n=300, way=out_, long=lambda q: .047, wide=.0165, off=.014, rise=2.2, kind=COIL, locks=LOOSE + MID, parts=3, obey=.6, fall=.05, stray=.6, ragged=.3, lock=2), fine(from_crown, .012)], turn=.8)
