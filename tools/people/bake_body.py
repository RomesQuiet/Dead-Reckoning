"""Bodies, faces and what grows on them -> pieces (.npz) + shapes. Runs inside Blender (for its nearest-point search):
blender -b --factory-startup --python bake_body.py -- <out folder>"""
import sys, os, json, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts
from parts import BODY
OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
B = mh.base()
SEX = {"m": dict(sex="male", age=.55, muscle=.55, weight=.5, proportions=.6), "f": dict(sex="female", age=.52, muscle=.5, weight=.5, proportions=.6, cup=.45)}
metres = lambda v: (v - [0, mh.joint(v, "joint-ground")[1], 0]) * mh.SCALE
tall = lambda v: v[:BODY, 1].max() - v[:BODY, 1].min()

# ------------------------------------------------------------------ shapes: what the sliders do
def person(**kw):
    return mh.human(**kw)

def macro(base, **change):
    """The change a whole-body setting makes; ancestry never changes how tall someone is (that is its own setting)."""
    r, v = person(**base), person(**dict(base, **change))
    if "race" in change:
        v = (v - r[0] * 0) * (tall(r) / tall(v))
        v[:, 1] += r[:BODY, 1].min() - v[:BODY, 1].min()
    return v - r

D = mh.detail
FACES = {  # name: (what +1 does, what -1 does)
    "head_wide": (["head/head-scale-horiz-incr"], ["head/head-scale-horiz-decr"]),
    "head_long": (["head/head-scale-vert-incr"], ["head/head-scale-vert-decr"]),
    "face_round": (["head/head-round"], ["head/head-rectangular"]),
    "face_full": (["head/head-fat-incr"], ["head/head-fat-decr"]),
    "jaw_wide": (["chin/chin-bones-incr", "head/head-square"], ["chin/chin-bones-decr", "head/head-invertedtriangular"]),
    "chin_long": (["chin/chin-height-incr"], ["chin/chin-height-decr"]),
    "chin_out": (["chin/chin-prominent-incr"], ["chin/chin-prominent-decr"]),
    "chin_wide": (["chin/chin-width-incr"], ["chin/chin-width-decr"]),
    "chin_cleft": (["chin/chin-cleft-incr"], None),
    "cheekbones": (["cheek/?-cheek-bones-incr"], ["cheek/?-cheek-bones-decr"]),
    "cheeks": (["cheek/?-cheek-volume-incr"], ["cheek/?-cheek-volume-decr", "cheek/?-cheek-inner-decr"]),
    "forehead_high": (["forehead/forehead-scale-vert-incr"], ["forehead/forehead-scale-vert-decr"]),
    "forehead_out": (["forehead/forehead-nubian-incr"], ["forehead/forehead-trans-backward"]),
    "brow_high": (["eyebrows/eyebrows-trans-up"], ["eyebrows/eyebrows-trans-down"]),
    "brow_heavy": (["eyebrows/eyebrows-trans-forward"], ["eyebrows/eyebrows-trans-backward"]),
    "brow_tilt": (["eyebrows/eyebrows-angle-up"], ["eyebrows/eyebrows-angle-down"]),
    "eye_big": (["eyes/?-eye-scale-incr"], ["eyes/?-eye-scale-decr"]),
    "eye_open": (["eyes/?-eye-height2-incr", "eyes/?-eye-height1-incr"], ["eyes/?-eye-height2-decr", "eyes/?-eye-height1-decr"]),
    "eye_apart": (["eyes/?-eye-trans-out"], ["eyes/?-eye-trans-in"]),
    "eye_tilt": (["eyes/?-eye-corner2-up"], ["eyes/?-eye-corner2-down"]),
    "eye_deep": (["eyes/?-eye-push1-in", "eyes/?-eye-push2-in"], ["eyes/?-eye-push1-out"]),
    "eye_bags": (["eyes/?-eye-bag-incr", "eyes/?-eye-bag-out"], None),
    "eye_fold": (["eyes/?-eye-eyefold-down", "eyes/?-eye-eyefold-convex"], ["eyes/?-eye-eyefold-up"]),
    "nose_long": (["nose/nose-scale-vert-incr"], ["nose/nose-scale-vert-decr"]),
    "nose_wide": (["nose/nose-scale-horiz-incr", "nose/nose-width2-incr"], ["nose/nose-scale-horiz-decr", "nose/nose-width2-decr"]),
    "nose_out": (["nose/nose-scale-depth-incr"], ["nose/nose-scale-depth-decr"]),
    "nose_bridge": (["nose/nose-hump-incr", "nose/nose-curve-convex"], ["nose/nose-hump-decr", "nose/nose-curve-concave"]),
    "nose_tip": (["nose/nose-point-up"], ["nose/nose-point-down"]),
    "nose_point": (["nose/nose-point-width-incr", "nose/nose-volume-incr"], ["nose/nose-point-width-decr"]),
    "nostrils": (["nose/nose-nostrils-width-incr", "nose/nose-flaring-incr"], ["nose/nose-nostrils-width-decr"]),
    "nose_bent": (["nose/nose-trans-out"], ["nose/nose-trans-in"]),
    "mouth_wide": (["mouth/mouth-scale-horiz-incr"], ["mouth/mouth-scale-horiz-decr"]),
    "mouth_high": (["mouth/mouth-trans-up"], ["mouth/mouth-trans-down"]),
    "lip_upper": (["mouth/mouth-upperlip-height-incr", "mouth/mouth-upperlip-volume-incr"], ["mouth/mouth-upperlip-height-decr", "mouth/mouth-upperlip-volume-decr"]),
    "lip_lower": (["mouth/mouth-lowerlip-height-incr", "mouth/mouth-lowerlip-volume-incr"], ["mouth/mouth-lowerlip-height-decr", "mouth/mouth-lowerlip-volume-decr"]),
    "mouth_corners": (["mouth/mouth-angles-up"], ["mouth/mouth-angles-down"]),
    "laugh_lines": (["mouth/mouth-laugh-lines-in", "mouth/mouth-dimples-in"], None),
    "ears_big": (["ears/?-ear-scale-incr"], ["ears/?-ear-scale-decr"]),
    "ears_out": (["ears/?-ear-wing-incr"], ["ears/?-ear-wing-decr"]),
    "neck_thick": (["neck/measure-neck-circ-incr"], ["neck/measure-neck-circ-decr"]),
}
BODIES = {
    "shoulders": (["torso/measure-shoulder-dist-incr", "torso/torso-vshape-incr"], ["torso/measure-shoulder-dist-decr", "torso/torso-vshape-decr"]),
    "belly": (["stomach/stomach-pregnant-incr"], ["stomach/stomach-tone-incr"]),
    "hips": (["hip/hip-scale-horiz-incr"], ["hip/hip-scale-horiz-decr"]),
    "legs_long": (["legs/upperlegs-height-incr", "legs/lowerlegs-height-incr"], ["legs/upperlegs-height-decr", "legs/lowerlegs-height-decr"]),
}
HALF = {"jaw_wide": .7, "face_round": .7, "belly": .55, "nose_bent": .5, "nose_wide": .7, "neck_thick": .8, "legs_long": .5, "head_long": .7, "head_wide": .7, "brow_heavy": .8, "ears_big": .8}

shapes = {}
for s, base in SEX.items():
    R = person(**base)
    rows = {}
    rows["old"] = macro(base, age=.96), None
    rows["heavy"] = macro(base, weight=.95), macro(base, weight=.08)
    rows["strong"] = macro(base, muscle=1.0), macro(base, muscle=.1)
    rows["african"] = macro(base, race={"african": 1.0}), None
    rows["asian"] = macro(base, race={"asian": 1.0}), None
    if s == "f":
        rows["bust"] = macro(base, cup=.85), macro(base, cup=.05)
    for k, (up, down) in list(BODIES.items()) + list(FACES.items()):
        h = HALF.get(k, 1.0)
        rows[k] = D(*up) * h, (D(*down) * h if down else None)
    Rm = metres(R); J = rig.joints(R)
    out = {"ref": Rm[:BODY], "joints": J}
    for k, pair in rows.items():
        for sign, d in zip("+-", pair):
            if d is None:
                continue
            v = R + d
            out["v" + sign + k] = (metres(v) - Rm)[:BODY].astype(np.float32)
            out["j" + sign + k] = (rig.joints(v) - J).astype(np.float32)
    np.savez_compressed(OUT + "/shapes_%s.npz" % s, order=np.array(list(rows)), **out)
    shapes[s] = (R, Rm, J)
    print(s, "height %.3f" % (tall(R) * .1), len(rows), "sliders")

# ------------------------------------------------------------------ expressions (moves of the face, for blend shapes)
U = lambda *n: sum(D("expression/units/caucasian/" + x) for x in n)
EXPR = {
    "blink": U("eye-left-closure", "eye-right-closure"), "squint": U("eye-left-slit", "eye-right-slit"),
    "jaw": U("mouth-open"), "smile": U("mouth-corner-puller"), "frown": U("mouth-depression"),
    "pucker": U("mouth-pursing"), "brow_up": U("eyebrows-left-up", "eyebrows-right-up"),
    "brow_sad": U("eyebrows-left-inner-up", "eyebrows-right-inner-up"), "brow_down": U("eyebrows-left-down", "eyebrows-right-down"),
    "sneer": U("nose-left-elevation", "nose-right-elevation"),
}
np.savez_compressed(OUT + "/expressions.npz", order=np.array(list(EXPR)), **{k: (d[:BODY] * mh.SCALE).astype(np.float32) for k, d in EXPR.items()})

# ------------------------------------------------------------------ skin
W = parts.body_weights()
bones, share = parts.top4(W)
me = np.arange(BODY)
own = np.stack([me, me, me], 1), np.tile([1.0, 0, 0], (BODY, 1))
face_ix = [i for i, g in enumerate(B.groups) if g == "body"]
hn = W[:, rig.INDEX["Head"]] + W[:, rig.INDEX["neck_01"]]
is_head = [min(hn[a] for a in B.faces[i]) > 0.5 for i in face_ix]
HX = (0.632, 1.0); HY = (0.145, 0.822)  # the head's corner of the skin picture (measured downward), see bake_textures.py
for s, (R, Rm, J) in shapes.items():
    for name, want in (("head", True), ("body", False)):
        ix = [i for i, h in zip(face_ix, is_head) if h == want]
        t = B.t.copy()
        p = parts.piece(name, "skin", Rm[:BODY], [B.faces[i] for i in ix], [B.uvs[i] for i in ix], t, *own, bones, share)
        if want:  # inside of the mouth and other bits outside the corner keep their place in the body picture (uv + 2)
            u, v = p["uv"][:, 0], p["uv"][:, 1]
            inside = (u >= HX[0]) & (u <= HX[1]) & (v >= HY[0]) & (v <= HY[1])
            p["uv"] = np.where(inside[:, None], np.stack([(u - HX[0]) / (HX[1] - HX[0]), (v - HY[0]) / (HY[1] - HY[0])], 1), p["uv"] + 2.0)
        p["nrm"] = parts.normals(Rm[:BODY], parts.triangles([B.faces[i] for i in face_ix], Rm[:BODY]))[p["weld"]]
        parts.save(OUT + "/%s_%s.npz" % (s, name), p)
        print(s, name, len(p["pos"]), "points", len(p["tris"]), "triangles")

# ------------------------------------------------------------------ eyes: two half balls whose picture is centred on the iris
def eyeballs(R, Rm, J):
    v, f, uv, uvf, bone = [], [], [], [], []
    for side, grp in (("l", "helper-l-eye"), ("r", "helper-r-eye")):
        c = J[rig.INDEX["eye_" + side]]
        pts = Rm[mh.group_verts(grp)]
        c = (pts.max(0) + pts.min(0)) / 2; r = np.ptp(pts, axis=0)[1] / 2
        rings, seg = 12, 24
        first = len(v)
        v.append(c + [0, 0, r]); uv.append([.5, .5]); bone.append(side)
        for i in range(1, rings + 1):
            a = i / rings * np.pi * .62
            for k in range(seg):
                b = 2 * np.pi * k / seg
                d = np.array([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a)])
                bulge = 1 + .045 * np.exp(-(a / .33) ** 4)  # the cornea stands out a little: it catches the light
                v.append(c + d * r * bulge); uv.append([.5 + .5 * a / (np.pi * .62) * np.cos(b), .5 + .5 * a / (np.pi * .62) * np.sin(b)]); bone.append(side)
        for k in range(seg):
            f.append([first, first + 1 + k, first + 1 + (k + 1) % seg])
        for i in range(rings - 1):
            for k in range(seg):
                a, b = first + 1 + i * seg + k, first + 1 + i * seg + (k + 1) % seg
                f.append([a, a + seg, b + seg, b])
    v = np.array(v)
    bn = np.zeros((len(v), 4), int); sh = np.zeros((len(v), 4)); sh[:, 0] = 1
    bn[:, 0] = [rig.INDEX["eye_" + x] for x in bone]
    return v, f, f, np.array(uv), bn, sh

def fitted(path, R):
    F = mh.Fitted(path)
    g = mh.joint(R, "joint-ground")[1]
    return F, (F.verts(R) - [0, g, 0]) * mh.SCALE

body_tris = parts.triangles([B.faces[i] for i in face_ix], shapes["m"][1])
head_tri = np.array([min(hn[a] for a in t) > .5 for t in body_tris])
for s, (R, Rm, J) in shapes.items():
    v, f, uf, uv, bn, sh = eyeballs(R, Rm, J)
    ref, w = parts.nearest(v, Rm[:BODY], body_tris, back=head_tri)
    # an eyeball moves as one: all its points follow the lids' average (the ring of points round the eye)
    for side in "lr":
        mine = bn[:, 0] == rig.INDEX["eye_" + side]
        c = v[mine].mean(0); d = np.linalg.norm(Rm[:BODY] - c, axis=1)
        ring = np.argsort(d)[:60]; ring = ring[[0, 20, 40]]
        ref[mine] = ring; w[mine] = 1 / 3
    parts.save(OUT + "/%s_eyes.npz" % s, parts.piece("eyes", "wet", v, f, uf, uv, ref, w, bn, sh))
    def hang(name, kind, path, bone="Head", **extra):
        F, q = fitted(path, R)
        ref, w = parts.nearest(q, Rm[:BODY], body_tris, back=head_tri)
        n = len(q)
        bn = np.zeros((n, 4), int); bn[:, 0] = rig.INDEX[bone]; sh = np.zeros((n, 4)); sh[:, 0] = 1
        p = parts.piece(name, kind, q, F.obj.faces, F.obj.uvs, F.obj.t, ref, w, bn, sh, **extra)
        parts.save(OUT + "/%s_%s.npz" % (s, name), p)
        return p
    # teeth and tongue open with the jaw: their own bind points on MakeHuman's helper teeth give the exact move
    for nm, path in (("teeth", "teeth/teeth_base/teeth_base.mhclo"), ("tongue", "tongue/tongue01/tongue01.mhclo")):
        p = hang(nm, "wet", os.path.join(mh.MH, path))
        F = mh.Fitted(os.path.join(mh.MH, path))
        q0 = F.verts(R)
        p["expr"] = np.stack([((F.verts(R + d) - q0) * mh.SCALE)[p["weld"]] for d in EXPR.values()]).astype(np.float32)
        parts.save(OUT + "/%s_%s.npz" % (s, nm), p)
    lash = "eyelashes02" if s == "f" else "eyelashes01"
    hang("lashes", "strand", os.path.join(mh.MH, "eyelashes/%s/%s.mhclo" % (lash, lash)))
    for i in range(1, 13):
        hang("brow_%d" % i, "strand", os.path.join(mh.MH, "eyebrows/eyebrow%03d/eyebrow%03d.mhclo" % (i, i)))
    for h in ("afro01", "bob01", "bob02", "braid01", "long01", "ponytail01", "short01", "short02", "short03", "short04"):
        p = hang("hair_" + h, "strand", os.path.join(mh.MH, "hair/%s/%s.mhclo" % (h, h)))
    print(s, "eyes, teeth, brows, hair done")
