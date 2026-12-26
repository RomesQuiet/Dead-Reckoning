"""All baked pieces and shapes -> one file the game reads: assets/people/people.bin.
python pack.py raw <bake folder> <work folder>    then Godot: lods.gd    then    python pack.py final <bake> <work> <out folder>
Layout: "DRPE", length of the header, a JSON header (what there is and where), then plain little-endian numbers."""
import sys, os, json, struct, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig
how, bake, work = sys.argv[1:4]
BODY = 13380
blob = bytearray(); head = {}
def put(a, t):
    global blob
    blob += b"\0" * (-len(blob) % 4); at = len(blob); a = np.ascontiguousarray(a).astype(t); blob += a.tobytes(); return [at, int(a.size)]
def sparse(d):
    q = np.round(d * 1e5); ix = np.nonzero(np.abs(q).max(1) >= 5)[0]; assert np.abs(q).max() < 32767, "a shape moves more than 32 cm"
    return {"ix": put(ix, "<u2"), "by": put(q[ix], "<i2")}
i8 = lambda v: np.clip(np.round(v * 127), -127, 127)

lods = {}
if how == "final":
    j = json.load(open(work + "/lods.json")); raw = np.fromfile(work + "/lods.bin", "<i4")
    for k, rows in j.items(): lods[k] = [(size, raw[at:at + n]) for size, at, n in rows]
head["bones"] = rig.NAMES; head["parents"] = rig.PARENT; head["sexes"] = {}; head["pieces"] = {}
E = np.load(bake + "/expressions.npz", allow_pickle=True); head["expressions"] = [str(k) for k in E["order"]]
for s in "mf":
    z = np.load(bake + "/shapes_%s.npz" % s, allow_pickle=True); order = [str(k) for k in z["order"]]; sh = []
    for k in order:
        for sign in "+-":
            if "v" + sign + k in z: sh.append({"name": k, "sign": 1 if sign == "+" else -1, **sparse(z["v" + sign + k]), "joints": put(z["j" + sign + k], "<f4")})
    P = np.load(bake + "/paint_%s.npz" % s)["paint"]
    head["sexes"][s] = {"ref": put(z["ref"], "<f4"), "joints": put(z["joints"], "<f4"), "shapes": sh, "paint": put(P, "u1"), "expressions": [sparse(E[k]) for k in head["expressions"]]}
tri = pts = 0
for f in sorted(os.listdir(bake)):
    n = f[:-4]
    if not f.endswith(".npz") or n[:2] not in ("m_", "f_"): continue
    p = np.load(os.path.join(bake, f), allow_pickle=True); k = len(p["pos"]); ok = np.isfinite(p["pos"]).all() and np.isfinite(p["nrm"]).all(); assert ok, n
    t = p["tris"]; w = np.maximum(p["w"], 0); w = w / np.maximum(w.sum(1, keepdims=True), 1e-9); share = p["share"] / np.maximum(p["share"].sum(1, keepdims=True), 1e-9); q = np.floor(share * 255).astype(int); q[np.arange(k), share.argmax(1)] += 255 - q.sum(1)
    _, weld = np.unique(p["weld"], return_inverse=True)
    e = {"kind": str(p["kind"]), "points": k, "pos": put(p["pos"], "<f4"), "nrm": put(np.c_[i8(p["nrm"]), np.zeros(k)], "i1"), "tan": put(i8(np.nan_to_num(p["tan"])), "i1"), "uv": put(p["uv"], "<f4"), "ref": put(p["ref"], "<u2"), "w": put(np.round(w * 65535), "<u2"),
         "bones": put(p["bones"], "u1"), "share": put(q, "u1"), "weld": put(weld, "<u2"), "tris": put(t, "<u2")}
    if "slot" in p: e["slot"] = put(p["slot"], "u1")
    if "covers" in p and p["covers"].any(): e["covers"] = put(np.packbits(p["covers"], bitorder="little"), "u1")
    if "press" in p: e["press"] = put(p["press"], "u1")
    if "expr" in p: e["expr"] = put(np.round(p["expr"] * 1e5), "<i2")
    for x in ("layer", "metres", "lift", "hat_gap"):
        if x in p: e[x] = float(p[x])
    if "hat" in p: e["hat"] = [float(a) for a in p["hat"]]
    if "card" in p:  # hair cards: fewer cards further away
        c = p["card"].astype(int)
        if "slot" in p and (p["uv"][:, 0] > 60).any():  # fur: fewer layers further away (0..), long hairs (1000..) as above
            fur = c < 1000; deep = int(c[fur].max()) + 1; o2 = np.random.default_rng(1).permutation(max(int(c.max()) - 999, 1)); q = np.where(fur, 0, c - 1000)
            L = [(size, t[np.where(fur, np.isin(c, pick), o2[q] < len(o2) * part)]) for size, pick, part in ((.0032, range(0, deep, 2), .5), (.0075, range(0, deep, 3), .25), (.02, (1, deep // 2), .1))]; e["lods"] = [[size, *put(a, "<u2")] for size, a in L]
        else:
          order = np.random.default_rng(1).permutation(int(c.max()) + 1); L = [(.004, t[order[c] < len(order) * .62]), (.010, t[order[c] < len(order) * .34]), (.025, t[order[c] < len(order) * .14])]; e["lods"] = [[size, *put(a, "<u2")] for size, a in L]
    elif n in lods: e["lods"] = [[size, *put(a, "<u2")] for size, a in lods[n]]
    e["fold"] = n if "pic" in p else ""
    head["pieces"][n] = e; tri += len(t); pts += k
h = json.dumps(head, separators=(",", ":")).encode(); h += b" " * (-len(h) % 4)
out = work + "/people_raw.bin" if how == "raw" else sys.argv[4] + "/people.bin"
open(out, "wb").write(struct.pack("<4sI", b"DRPE", len(h)) + h + bytes(blob)); print(len(head["pieces"]), "pieces", pts, "points", tri, "triangles", "%.1f MB" % (os.path.getsize(out) / 1e6))
