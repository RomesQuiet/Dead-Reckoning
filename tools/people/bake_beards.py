"""Beards, moustaches and a tied queue out of hair cards, and what is painted on the face (stubble, hairline, lips).
blender -b --factory-startup --python bake_beards.py -- <bake folder>"""
import sys, os, math, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts, tailor as T, hair_cards as H
from wardrobe import S01, Trim, solid, Skull, unit
from tailor import Dummy, BVHTree
OUT = sys.argv[sys.argv.index("--") + 1]
T.fresh()
for sex in "mf":
    d = Dummy(sex); Skull(d); V, N = d.body, d.nrm; J = d.j
    head = d.hn > .5
    open_ = np.linalg.norm(mh.detail("expression/units/caucasian/mouth-open")[:parts.BODY] * mh.SCALE, axis=1)
    lip = np.nonzero((open_ > .55 * open_.max()) & (np.abs(V[:, 0]) < .006))[0]; ym = V[lip][:, 1].max()  # where the lips meet
    chin = V[np.nonzero(head & (np.abs(V[:, 0]) < .004) & (V[:, 1] < ym - .02) & (V[:, 1] > ym - .06))[0]]; yc = chin[chin[:, 2].argmax()][1]; zc = chin[:, 2].max()
    eye = J["eye_l"]; half = .064 if sex == "m" else .060  # half the jaw's width
    x, y, z = np.abs(V[:, 0]), V[:, 1], V[:, 2]
    line = ym + .004 + .010 * S01(x, .026, .046) + (eye[1] - .020 - ym - .014) * S01(x, half - .016, half + .004) ** 1.4  # low along the cheek, then up only in front of the ear
    out_ = N[:, 2] > -.75
    jaw = head & (y < line) & (y > yc - .030 - .010 * S01(x, 0, .05)) & (z > J["Head"][2] + .002) & (x < half + .010) & ~((x < .024) & (y > ym - .014)) & out_ & (d.W[:, rig.INDEX["Head"]] > .35)
    lipz = V[lip][:, 2].max()
    tache = head & (y > ym + .0065) & (y < ym + .024) & (x < .034 + .3 * (ym + .024 - y)) & (z > lipz - .045) & (N[:, 2] > .15)
    def soft(m, times=2):
        return np.clip(T.smooth(m.astype(float)[:, None], d.faces, times, .5)[:, 0], 0, 1)
    # painted: beard shadow, hairline, lips
    # the hairline: over the forehead, back at the temples, down before the ear, round it and across the nape
    top = V[:, 1].max(); mz = J["Head"][2]; ear = half + .006; fz = z - mz
    over = eye[1] + (.052 if sex == "m" else .047) + (.007 if sex == "m" else .003) * S01(x, .022, .044) * (1 - S01(x, .046, .058))   # in front: high over the brow, higher still at the temples
    over = over + (eye[1] - .012 - over) * S01(x, .052, .066)                                                      # comes down before the ear
    behind = eye[1] - .012 - .058 * S01(-fz, -.030, .030)                                                          # and round behind it to the nape
    k = S01(-fz, -.052, -.022); lineh = over * (1 - k) + behind * k
    scalp = head & (y > lineh) & ~((x > ear) & (y < eye[1] + .018) & (fz > -.012) & (fz < .045)) & (d.W[:, rig.INDEX["Head"]] > .3)
    lips = head & (x < .027) & (np.abs(y - ym) < .0085 - .0045 * S01(x, .006, .026)) & (z > lipz - .02) & (N[:, 2] > 0)
    paint = np.stack([soft(jaw | tache, 2), soft(scalp, 2), soft(lips, 1)], 1)
    np.savez_compressed(OUT + "/paint_%s.npz" % sex, paint=(paint * 255).astype(np.uint8))
    print(sex, "mouth %.3f chin %.3f" % (ym, yc), "beard points", int(jaw.sum()), int(tache.sum()), "scalp", int(scalp.sum()), "lips", int(lips.sum()))
    if sex == "f":
        continue
    rng = np.random.default_rng(7)
    near_x = lambda q: 90 * q[0]  # neighbours wave together
    def grow(name, sets):
        """Locks of coarse hair, each rooted in the skin, growing down and out and curling back in. Short ones lie nearly flat
        and close as fur; only longer ones hang. (2026-12-26: was layers of dots over the skin, which looked like static.)"""
        L, U, W, K, R, B = [], [], [], [], [], []
        for mask, count, length, wide, locks, way, rise in sets:
            edge = soft(mask, 7); sm = np.minimum(soft(mask, 2), np.clip(edge * 1.5, 0, 1))  # thins out over a finger's breadth: no beard ends in a line
            t = d.tris[(sm[d.tris] > .08).all(1)]; ar = np.linalg.norm(np.cross(V[t[:, 1]] - V[t[:, 0]], V[t[:, 2]] - V[t[:, 0]]), axis=1); k = rng.choice(len(t), count * 3, p=ar / ar.sum()); b = rng.dirichlet((1, 1, 1), count * 3)
            p, n, s = (V[t[k]] * b[:, :, None]).sum(1), unit((N[t[k]] * b[:, :, None]).sum(1)), (sm[t[k]] * b).sum(1); keep = np.nonzero(s > rng.uniform(.05, .85, len(s)))[0][:count]
            runs = p[keep][rng.choice(len(keep), max(6, len(keep) // 14), replace=False)]  # longer hair runs together in strands
            for i in keep:
                go, much = way(p[i], n[i]); l = length * much * (rng.uniform(.75, 1.2) if length < .06 else rng.uniform(.45, 1.15)) * (.35 + .65 * s[i]); wave = rng.uniform(0, 1.6) + near_x(p[i]); hangs = float(S01(l, .018, .045)); go = unit(go - n[i] * (go @ n[i])); go = unit(go + rng.normal(0, .13 - .07 * hangs, 3)); q = [p[i] - n[i] * .0002]; dirn = unit(go + n[i] * rise * rng.uniform(.6, 1.4)); m = 3 if l < .016 else 4 if l < .035 else 5 if l < .055 else 7; up = [n[i]]
                near = runs[np.argmin(((runs - p[i]) ** 2).sum(1))]; pull = np.array([near[0] * .72 - p[i][0], 0, 0]) * (.8 * hangs)  # and draws in to a blunt point under the chin
                for j in range(1, m):
                    f = j / (m - 1); dirn = unit(dirn + np.array([0, -1, 0]) * ((.10 + .30 * f) * min(l / .03, 1) + .9 * hangs) + go * .10 * (1 - hangs) - n[i] * .10 * f * (1 - hangs)); x = q[-1] + dirn * l / (m - 1) + pull * (f ** 1.3 - ((j - 1) / (m - 1)) ** 1.3) + np.array([math.sin(wave + f * 7), 0, .6 * math.cos(wave + f * 6)]) * .0032 * hangs * f; at = d.tree.find_nearest(x.tolist()); gap = (np.array(x) - np.array(at[0])) @ np.array(at[1]); least = .0020 + (.0020 + .010 * hangs) * f
                    if at[3] < .03 and gap < least:  # it lies on the throat and chest, pushed forward and never off to the side
                        off = np.array(at[0]) + np.array(at[1]) * least - x; off[0] *= 1 - hangs; x = x + off
                    q.append(x); up.append(unit(n[i] * (.8 - .5 * hangs * f) + unit((x - J["Head"]) * [1, .2, 1]) * .4))
                L.append(q); U.append(np.array(up)); W.append(wide * rng.uniform(.7, 1.2) * (.55 + .45 * s[i])); K.append(locks[rng.integers(len(locks))] if s[i] > .75 else [4, 5, 6][rng.integers(3)] if s[i] > .4 else [6, 7][rng.integers(2)]); R.append(t[k[i]]); B.append(b[i])
        v, f, uv = H.cards(L, U, W, K, 2, cup=-.04, across=(-1, 1)); per = [len(l) * 2 for l in L]; own = np.repeat(np.arange(len(L)), per)
        ref, w = np.array(R)[own], np.array(B)[own]; bn = np.zeros((len(v), 4), int); bn[:, 0] = rig.INDEX["Head"]; sh = np.zeros((len(v), 4)); sh[:, 0] = 1
        p = parts.piece(name, "strand", v, f, f, uv, ref, w, bn, sh); up = np.concatenate([np.repeat(u, 2, 0) for u in U])[p["weld"]]
        p["nrm"] = unit(up * .7 + p["nrm"] * np.sign((p["nrm"] * up).sum(1, keepdims=True) + 1e-9) * .3); p["tan"] = parts.tangents(p["pos"], p["uv"], p["tris"], p["nrm"]); p["card"] = own[p["weld"]][p["tris"][:, 0]]; p["slot"] = np.clip(H.shaded(p["pos"], p["tris"], up) * 255, 8, 255).astype(int)
        parts.save(OUT + "/m_%s.npz" % name, p); print(name, len(L), "locks", len(p["tris"]), "triangles", flush=True)
    down = lambda p, n: (np.array([p[0] * 1.2, -1.0, .10 - .8 * float(S01(abs(p[0]), .040, .068))]), 1.0)
    side = lambda p, n: (np.array([np.sign(p[0]) * (.35 + .9 * float(S01(abs(p[0]), .002, .012))), -.85, .0]), .75 + .5 * float(S01(abs(p[0]), .004, .020)))
    chinny = lambda p, n: (np.array([-p[0] * 2.0, -1.0, .25]), .50 + 1.0 * float(S01(.050 - abs(p[0]), 0, .045)) * float(S01(ym - .008 - p[1], 0, .02)))
    front = jaw & (x < .036); under = jaw & (y < ym - .004); F, M_, B_ = (2, 3, 4), (1, 2, 3), (3, 4, 5)
    grow("beard_short", [(jaw, 1500, .0080, .0062, F, down, .34), (jaw, 520, .0108, .0058, M_, down, .50), (tache, 460, .0095, .0048, F, side, .32)])
    grow("beard_full", [(jaw, 1300, .0112, .0066, F, down, .36), (under, 560, .0290, .0090, M_, chinny, .40), (under, 200, .0350, .0075, B_, chinny, .5), (tache, 480, .0150, .0052, F, side, .32)])
    grow("beard_long", [(jaw, 1100, .0130, .0070, F, down, .36), (under, 520, .0480, .0092, M_, chinny, .40), (front & (y < ym - .008), 350, .0880, .0128, M_, chinny, .35), (front & (y < ym - .008), 130, .0950, .0095, B_, chinny, .45), (tache, 460, .0220, .0056, F, side, .4)])
    grow("goatee", [(front & (y < ym - .006), 560, .0110, .0064, F, chinny, .3), (front & (y < ym - .010), 260, .0280, .0095, M_, chinny, .5), (tache, 340, .0130, .0056, F, side, .3)])
    grow("moustache", [(tache, 400, .0140, .0058, F, side, .3), (tache, 130, .0220, .0075, M_, side, .5)])
    grow("sideburns", [(jaw & (x > .044) & (y > yc - .002), 680, .0100, .0062, F, down, .3), (jaw & (x > .044) & (y > yc - .002), 200, .0145, .0075, M_, down, .55)])
# the ribbon of a tied queue (the hair itself: bake_hair.py)
for sex in "mf":
    d = Dummy(sex); sk = Skull(d); 
    base, q, r = sk.at(math.pi, -.052, .012); tie = base + np.array([0, -.010, -.012])
    tr = Trim(); tr.tube([tie + [0, .004 - .010 * t, -.001] for t in np.linspace(0, 1, 4)], [.013, .0165, .0165, .013], 10, slot=0)
    for s in (-1, 1):
        tr.tube([tie + [s * .034 * math.sin(t), .012 * math.sin(2 * t) - .008 * math.sin(t), -.014 - .008 * math.sin(t)] for t in np.linspace(0, math.pi, 9)], .006, 6, flat=.35); tr.tube([tie + [s * (.006 + .014 * t), -.085 * t, -.016 - .006 * t] for t in np.linspace(0, 1, 5)], [.004, .006, .007, .007, .008], 6, flat=.3)
    solid(d, "ribbon", tr, OUT, 6, head=True)
