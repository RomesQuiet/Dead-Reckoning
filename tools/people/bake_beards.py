"""Beards, moustaches and a tied queue out of hair cards, and what is painted on the face (stubble, hairline, lips).
blender -b --factory-startup --python bake_beards.py -- <bake folder> <work folder with lods.json (pack.py raw + lods.gd)>"""
import sys, os, math, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts, tailor as T, hair_cards as H
from wardrobe import S01, Trim, solid, Skull, unit
from tailor import Dummy, BVHTree
OUT, WORK = sys.argv[sys.argv.index("--") + 1:][:2]
T.fresh()
for sex in "mf":
    d = Dummy(sex); Skull(d); V, N = d.body, d.nrm; J = d.j
    head = d.hn > .5
    open_ = np.linalg.norm(mh.detail("expression/units/caucasian/mouth-open")[:parts.BODY] * mh.SCALE, axis=1)
    lip = np.nonzero((open_ > .55 * open_.max()) & (np.abs(V[:, 0]) < .006))[0]; ym = V[lip][:, 1].max()  # where the lips meet
    chin = V[np.nonzero(head & (np.abs(V[:, 0]) < .004) & (V[:, 1] < ym - .02) & (V[:, 1] > ym - .06))[0]]; yc = chin[chin[:, 2].argmax()][1]; zc = chin[:, 2].max()
    eye = J["eye_l"]; half = .064 if sex == "m" else .060  # half the jaw's width
    x, y, z = np.abs(V[:, 0]), V[:, 1], V[:, 2]
    line = ym + .004 + (eye[1] + .004 - ym) * S01(x, .030, half + .004)  # from the corner of the mouth up to the sideburns
    out_ = N[:, 2] > -.75
    jaw = head & (y < line) & (y > yc - .030 - .010 * S01(x, 0, .05)) & (z > J["Head"][2] - .012) & ~((x < .024) & (y > ym - .014)) & out_ & (d.W[:, rig.INDEX["Head"]] > .35)
    lipz = V[lip][:, 2].max()
    tache = head & (y > ym + .0065) & (y < ym + .024) & (x < .034 + .3 * (ym + .024 - y)) & (z > lipz - .045) & (N[:, 2] > .15)
    def soft(m, times=2):
        return np.clip(T.smooth(m.astype(float)[:, None], d.faces, times, .5)[:, 0], 0, 1)
    # painted: beard shadow, hairline, lips
    hair = np.load(OUT + "/%s_hair_short02.npz" % sex, allow_pickle=True); tree = BVHTree.FromPolygons(hair["pos"].tolist(), hair["tris"].tolist())
    scalp = np.array([bool(head[i]) and tree.ray_cast((V[i] - N[i] * .02).tolist(), N[i].tolist(), .06)[0] is not None for i in range(parts.BODY)])
    lips = head & (x < .027) & (np.abs(y - ym) < .0085 - .0045 * S01(x, .006, .026)) & (z > lipz - .02) & (N[:, 2] > 0)
    paint = np.stack([soft(jaw | tache, 2), soft(scalp, 2), soft(lips, 1)], 1)
    np.savez_compressed(OUT + "/paint_%s.npz" % sex, paint=(paint * 255).astype(np.uint8))
    print(sex, "mouth %.3f chin %.3f" % (ym, yc), "beard points", int(jaw.sum()), int(tache.sum()), "scalp", int(scalp.sum()), "lips", int(lips.sum()))
    if sex == "f":
        continue
    rng = np.random.default_rng(7)
    def roots(mask, count):
        t = d.tris[mask[d.tris].all(1)]; ar = np.linalg.norm(np.cross(V[t[:, 1]] - V[t[:, 0]], V[t[:, 2]] - V[t[:, 0]]), axis=1); k = rng.choice(len(t), count, p=ar / ar.sum()); b = rng.dirichlet((1, 1, 1), count)
        return (V[t[k]] * b[:, :, None]).sum(1), unit((N[t[k]] * b[:, :, None]).sum(1)), t[k], b
    def grow(name, sets):
        L, U, Wd, Lk, R, B = [], [], [], [], [], []
        for mask, count, length, wide, locks, way in sets:
            p, n, t, b = roots(mask, count)
            for i in range(count):
                l = length * rng.uniform(.75, 1.2) * way(p[i], n[i])[1]; go = way(p[i], n[i])[0]; go = unit(go - n[i] * (go @ n[i]) * .85); q = [p[i] - n[i] * .0015]; dirn = unit(go + n[i] * .30); m = 4 if length > .02 else 3
                for k in range(1, m):
                    dirn = unit(dirn + np.array([0, -1, 0]) * .28 + go * .15 - n[i] * .10); s = q[-1] + dirn * l / (m - 1)
                    h = d.tree.find_nearest(s.tolist()); gap = (np.array(s) - np.array(h[0])) @ np.array(h[1])
                    if h[3] < .03 and gap < .0022: s = np.array(h[0]) + np.array(h[1]) * .0025
                    q.append(s)
                L.append(q); U.append(n[i]); Wd.append(wide * rng.uniform(.8, 1.25)); Lk.append(locks[rng.integers(len(locks))]); R.append(t[i]); B.append(b[i])
        v, f, uv = H.cards(L, U, Wd, Lk); per = [len(l) * 3 for l in L]; own = np.repeat(np.arange(len(L)), per)
        ref, w = np.array(R)[own], np.array(B)[own]; bn = np.zeros((len(v), 4), int); bn[:, 0] = rig.INDEX["Head"]; sh = np.zeros((len(v), 4)); sh[:, 0] = 1
        p = parts.piece(name, "strand", v, f, f, uv, ref, w, bn, sh); up = np.array(U)[own][p["weld"]]
        p["nrm"] = unit(up * .8 + p["nrm"] * np.sign((p["nrm"] * up).sum(1, keepdims=True)) * .45)  # lit like the chin it grows on
        order = own[p["weld"]][p["tris"][:, 0]]; p["card"] = order
        parts.save(OUT + "/m_%s.npz" % name, p); print(name, len(L), "cards", len(p["tris"]), "triangles")
    # close-cropped: layers of fur over the skin, thinning out at the edges. uv = centimetres along the skin + 64 x the layer;
    # "slot" = how long the hair is there (255 = the full depth). hair.gdshader draws a hair where it is longer than the layer.
    H0 = np.load(OUT + "/m_head.npz", allow_pickle=True); hr, hu, ht = H0["ref"][:, 0], H0["uv"], H0["tris"]
    J2 = json.load(open(WORK + "/lods.json"))["m_head"][2]; ht = np.fromfile(WORK + "/lods.bin", "<i4")[J2[1]:J2[1] + J2[2]].reshape(-1, 3)  # (a face a quarter as fine carries the layers)
    e1 = V[hr[ht[:, 1]]] - V[hr[ht[:, 0]]]; u1 = hu[ht[:, 1]] - hu[ht[:, 0]]; near = jaw[hr[ht]].all(1); scale = np.median(np.linalg.norm(e1[near], axis=1) / np.maximum(np.linalg.norm(u1[near], axis=1), 1e-6)) * 100
    def fur(sets, deep, layers):
        L = np.zeros(parts.BODY); W_ = np.zeros((parts.BODY, 3))
        for mask, much, way in sets:
            m = soft(mask, 3) * much; b = m > L; L[b] = m[b]
            W_[b] = [way(V[i], N[i])[0] for i in np.nonzero(b)[0]]
        W_ = unit(W_ + [0, -1e-6, 0]); W_ = W_ - N * (W_ * N).sum(1, keepdims=True); t = ht[(L[hr[ht]] > .06).any(1)]; used, t = np.unique(t, return_inverse=True); t = t.reshape(-1, 3); r_ = hr[used]; P, U_, T_, S_, C_, R_, Nn = [], [], [], [], [], [], []
        for k in range(1, layers + 1):
            f = k / layers; h = deep * L[r_][:, None]; P.append(V[r_] + N[r_] * (h * f * (1 - .35 * f) + .0009) + W_[r_] * h * f ** 1.7 * .85); U_.append(hu[used] * scale + [64 * k, 0]); T_.append(t + (k - 1) * len(used)); S_.append(L[r_]); C_.append(np.full(len(t), k - 1)); R_.append(r_); Nn.append(N[r_])
        return dict(pos=np.vstack(P), uv=np.vstack(U_), tris=np.vstack(T_), slot=(np.clip(np.concatenate(S_), 0, 1) * 255).astype(int), layer_of=np.concatenate(C_), at=np.concatenate(R_), nrm=np.vstack(Nn))
    def finish(name, f, cards=None):
        n = len(f["pos"]); ref = np.repeat(f["at"][:, None], 3, 1); w = np.tile([1.0, 0, 0], (n, 1)); bn = np.zeros((n, 4), int); bn[:, 0] = rig.INDEX["Head"]; sh = np.zeros((n, 4)); sh[:, 0] = 1
        p = dict(name=name, kind="strand", pos=f["pos"], uv=f["uv"], nrm=f["nrm"], tan=parts.tangents(f["pos"], f["uv"], f["tris"], f["nrm"]), tris=f["tris"], weld=np.arange(n), ref=ref, w=w, bones=bn, share=sh, slot=f["slot"], card=f["layer_of"])
        if cards is not None:
            c = dict(np.load(OUT + "/m_%s.npz" % cards, allow_pickle=True)); 
            for a in ("pos", "uv", "nrm", "tan", "ref", "w", "bones", "share"): p[a] = np.vstack([p[a], c[a]])
            p["tris"] = np.vstack([p["tris"], c["tris"] + n]); p["weld"] = np.append(p["weld"], c["weld"] + n); p["slot"] = np.append(p["slot"], np.full(len(c["pos"]), 255)); p["card"] = np.append(p["card"], c["card"] + 1000)
        parts.save(OUT + "/m_%s.npz" % name, p); print(name, len(p["tris"]), "triangles,", len(f["tris"]), "of them fur")
    down = lambda p, n: (np.array([p[0] * 1.2, -1.0, .10]), 1.0)
    side = lambda p, n: (np.array([np.sign(p[0]) * (1.0 if abs(p[0]) > .004 else .4), -.75, .0]), 1.0)
    chinny = lambda p, n: (np.array([-p[0] * 2.0, -1.0, .25]), .55 + .9 * float(S01(.050 - abs(p[0]), 0, .045)) * float(S01(ym - .008 - p[1], 0, .02)))
    front = jaw & (x < .036); B = (3, 4, 5); os.makedirs(OUT + "/../cards", exist_ok=True); keep = OUT
    OUT = keep + "/../cards"  # (long hair on its own, joined with the fur below)
    grow("beard_full", [(jaw & (y < ym - .010), 230, .034, .0115, (4, 5, 6), chinny), (tache, 90, .021, .0080, B, side)])
    grow("beard_long", [(jaw & (y < ym - .004), 300, .056, .0140, B, chinny), (front & (y < ym - .008), 230, .110, .016, (3, 4, 6), chinny), (tache, 130, .032, .009, B, side)])
    grow("goatee", [(front & (y < ym - .010), 150, .030, .0100, B, chinny), (tache, 70, .020, .0075, B, side)])
    grow("moustache", [(tache, 150, .027, .0080, B, side)])
    np.savez(OUT + "/m_head.npz", **dict(np.load(keep + "/m_head.npz", allow_pickle=True)))
    def join(name, sets, deep, layers, cards):
        global OUT
        f = fur(sets, deep, layers); src_ = OUT; finish(name, f, name if cards else None); q = np.load(src_ + "/m_%s.npz" % name, allow_pickle=True); parts.save(keep + "/m_%s.npz" % name, dict(q))
    join("beard_short", [(jaw, .85, down), (tache, 1.0, side)], .0085, 9, False)
    join("beard_full", [(jaw, 1.0, chinny), (tache, 1.0, side)], .0155, 11, True)
    join("beard_long", [(jaw, 1.0, chinny), (tache, 1.0, side)], .0165, 11, True)
    join("goatee", [(front & (y < ym - .006), 1.0, chinny), (tache, 1.0, side)], .0125, 10, True)
    join("moustache", [(tache, 1.0, side)], .0100, 9, True)
    join("sideburns", [(jaw & (x > .044) & (y > yc - .002), 1.0, down)], .0095, 9, False)
    OUT = keep
# a tied queue: hair drawn back to the nape, then a hanging tail and its ribbon
for sex in "mf":
    d = Dummy(sex); sk = Skull(d); rng = np.random.default_rng(3); L, U, Wd, Lk = [], [], [], []
    base, q, r = sk.at(math.pi, -.052, .012); tie = base + np.array([0, -.010, -.012])
    for i in range(46):
        a = rng.uniform(0, 2 * math.pi); s = np.array([math.cos(a), 0, math.sin(a)]) * rng.uniform(.2, 1); l = rng.uniform(.17, .23)
        L.append([tie + s * .009 + [0, .012, .004], tie + s * .012 + [0, -.012, -.004], tie + s * .017 + [0, -.30 * l, -.012], tie + s * .016 + [0, -.62 * l, -.012], tie + s * .008 + [0, -l, -.006]]); U.append(unit(s + [0, 0, -.3])); Wd.append(.018); Lk.append(int(rng.integers(3)))
    v, f, uv = H.cards(L, U, Wd, Lk); n = len(v); bn = np.zeros((n, 4), int); sh = np.zeros((n, 4)); k = S01(tie[1] - v[:, 1], .0, .05); k2 = S01(tie[1] - v[:, 1], .08, .16); I = rig.INDEX
    bn[:, 0], bn[:, 1], bn[:, 2] = I["Head"], I["tail_a"], I["tail_b"]; sh[:, 0] = 1 - k; sh[:, 1] = k * (1 - k2); sh[:, 2] = k * k2
    ref, w = parts.nearest(np.repeat(tie[None], n, 0), d.body, d.tris, back=np.array([d.hn[t].min() > .5 for t in d.tris])); p = parts.piece("queue", "strand", v, f, f, uv, ref, w, bn, sh); p["card"] = np.repeat(np.arange(len(L)), 15)[p["weld"]][p["tris"][:, 0]]
    parts.save(OUT + "/%s_queue.npz" % sex, p); print(sex, "queue", len(p["tris"]))
    tr = Trim(); tr.tube([tie + [0, .004 - .010 * t, -.001] for t in np.linspace(0, 1, 4)], [.013, .0165, .0165, .013], 10, slot=0)
    for s in (-1, 1):
        tr.tube([tie + [s * .034 * math.sin(t), .012 * math.sin(2 * t) - .008 * math.sin(t), -.014 - .008 * math.sin(t)] for t in np.linspace(0, math.pi, 9)], .006, 6, flat=.35); tr.tube([tie + [s * (.006 + .014 * t), -.085 * t, -.016 - .006 * t] for t in np.linspace(0, 1, 5)], [.004, .006, .007, .007, .008], 6, flat=.3)
    solid(d, "ribbon", tr, OUT, 6, head=True)
