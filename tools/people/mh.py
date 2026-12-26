"""MakeHuman's body data (CC0) as numpy arrays: the base mesh, its shapes ("targets"), rigs, and things fitted to it.
Used by the bake scripts beside this file. Nothing here ships with the game: only what the scripts write does.
Units: metres, Y up, +Z ahead (Godot's and glTF's axes for a model that faces +Z)."""
import gzip, json, os, numpy as np

SRC = os.environ.get("DR_PEOPLE_SRC", "")  # folder with mpfb2-master/ and mh/ (see tools/people/README.md)
DATA = os.path.join(SRC, "mpfb", "mpfb2-master", "src", "mpfb", "data")
MH = os.path.join(SRC, "mh")
SCALE = 0.1  # MakeHuman works in decimetres
BODY = 13380  # the first vertices are the body; helpers (clothes, eyes, joints) follow
SKINS = ["caucasian", "african", "asian"]


class Obj:
    """A Wavefront mesh: verts, uvs, faces as (vertex indices, uv indices), and the group each face belongs to."""
    def __init__(self, path):
        v, t, self.faces, self.uvs, self.groups = [], [], [], [], []
        g = ""
        for line in open(path, encoding="utf-8", errors="replace"):
            p = line.split()
            if not p:
                continue
            if p[0] == "v":
                v.append([float(x) for x in p[1:4]])
            elif p[0] == "vt":
                t.append([float(p[1]), float(p[2])])
            elif p[0] == "g":
                g = p[1] if len(p) > 1 else ""
            elif p[0] == "f":
                c = [q.split("/") for q in p[1:]]
                keep = [i for i in range(len(c)) if c[i][0] not in [q[0] for q in c[:i]]]  # (triangles are stored as quads with a corner twice)
                c = [c[i] for i in keep]
                if len(c) < 3:
                    continue
                self.faces.append([int(q[0]) - 1 for q in c])
                self.uvs.append([int(q[1]) - 1 for q in c] if len(c[0]) > 1 and c[0][1] else None)
                self.groups.append(g)
        self.v = np.array(v, float)
        self.t = np.array(t, float) if t else np.zeros((0, 2))


_base = None
_targets = {}


def base():
    global _base
    if _base is None:
        _base = Obj(os.path.join(DATA, "3dobjs", "base.obj"))
    return _base


def target(name):
    """A shape as a full array of offsets (decimetres). Missing file = no change (MakeHuman leaves out the zero ones)."""
    if name not in _targets:
        d = np.zeros((len(base().v), 3))
        p = os.path.join(DATA, "targets", name + ".target.gz")
        if os.path.exists(p):
            for line in gzip.open(p, "rt"):
                q = line.split()
                if len(q) == 4 and q[0] != "#":
                    d[int(q[0])] = [float(x) for x in q[1:]]
        elif not name.startswith("macrodetails") and not name.startswith("breast"):
            raise FileNotFoundError(name)
        _targets[name] = d
    return _targets[name]


def _two(x, low, mid, high):
    """0..1 with 0.5 in the middle -> the two named steps it lies between and how much of each."""
    return {low: 1 - x * 2, mid: x * 2} if x < 0.5 else {mid: 2 - x * 2, high: x * 2 - 1}


def human(sex, age=0.5, muscle=0.5, weight=0.5, height=0.5, proportions=0.6, race=None, cup=0.5, firm=0.6):
    """Vertices (decimetres, helpers too) of a person. age 0.5 = 25 years, 1.0 = 90. race = {"caucasian": share, ...}."""
    race = race or {"caucasian": 1.0}
    v = base().v.copy()
    ages = _two(age, "child", "young", "old")
    mus = _two(muscle, "minmuscle", "averagemuscle", "maxmuscle")
    wei = _two(weight, "minweight", "averageweight", "maxweight")
    hei = {"minheight": 1 - height * 2} if height < 0.5 else {"maxheight": height * 2 - 1}
    pro = {"uncommonproportions": 1 - proportions * 2} if proportions < 0.5 else {"idealproportions": proportions * 2 - 1}
    for a, wa in ages.items():
        for r, wr in race.items():
            v += wa * wr * target("macrodetails/%s-%s-%s" % (r, sex, a))
        for m, wm in mus.items():
            for w, ww in wei.items():
                k = wa * wm * ww
                if k < 1e-6:
                    continue
                v += k * target("macrodetails/universal-%s-%s-%s-%s" % (sex, a, m, w))
                for h, wh in hei.items():
                    if wh > 1e-6:
                        v += k * wh * target("macrodetails/height/%s-%s-%s-%s-%s" % (sex, a, m, w, h))
                for p, wp in pro.items():
                    if wp > 1e-6:
                        v += k * wp * target("macrodetails/proportions/%s-%s-%s-%s-%s" % (sex, a, m, w, p))
                if sex == "female":
                    for c, wc in _two(cup, "mincup", "averagecup", "maxcup").items():
                        for f, wf in _two(firm, "minfirmness", "averagefirmness", "maxfirmness").items():
                            if wc * wf > 1e-6:
                                v += k * wc * wf * target("breast/female-%s-%s-%s-%s-%s" % (a, m, w, c, f))
    return v


def detail(*names):
    """Sum of face/body detail shapes; "l-x|r-x" pairs are given once as "?-x"."""
    d = np.zeros((len(base().v), 3))
    for n in names:
        folder, f = n.rsplit("/", 1)
        for side in (["l", "r"] if f.startswith("?") else [""]):
            d += target("%s/%s" % (folder, f.replace("?", side)))
    return d


def group_verts(name):
    b = base()
    return sorted({i for f, g in zip(b.faces, b.groups) if g == name for i in f})


_joints = {}


def joint(v, cube):
    if cube not in _joints:
        _joints[cube] = group_verts(cube)
    return v[_joints[cube]].mean(0)


class Fitted:
    """Something modelled round the base mesh (.mhclo): follows any person's shape."""
    def __init__(self, path):
        self.dir = os.path.dirname(path)
        self.scale, rows, reading, self.obj, self.delete = {}, [], False, None, []
        dele = False
        for line in open(path, encoding="utf-8", errors="replace"):
            p = line.split()
            if not p or p[0] == "#":
                continue
            if p[0] == "obj_file":
                self.obj = Obj(os.path.join(self.dir, p[1]))
            elif p[0] in ("x_scale", "y_scale", "z_scale"):
                self.scale[p[0][0]] = (int(p[1]), int(p[2]), float(p[3]))
            elif p[0] == "verts":
                reading = True
            elif p[0] == "delete_verts":
                dele, reading = True, False
            elif dele and (p[0].isdigit() or p[0] == "-"):
                self.delete += p
            elif reading and p[0].isdigit():  # (a material line may stand between "verts" and the rows)
                rows.append([float(x) for x in p])
        n = len(rows)
        self.ref = np.zeros((n, 3), int)
        self.w = np.zeros((n, 3))
        self.off = np.zeros((n, 3))
        for i, r in enumerate(rows):
            if len(r) == 1:
                self.ref[i] = int(r[0]); self.w[i] = [1, 0, 0]
            else:
                self.ref[i] = [int(x) for x in r[:3]]; self.w[i] = r[3:6]
                if len(r) >= 9:
                    self.off[i] = r[6:9]

    def verts(self, v):
        s = np.ones(3)
        for k, axis in (("x", 0), ("y", 1), ("z", 2)):
            if k in self.scale:
                a, b, d = self.scale[k]
                s[axis] = abs(v[a][axis] - v[b][axis]) / d
        return (v[self.ref] * self.w[:, :, None]).sum(1) + self.off * s


def rig(name):
    return json.load(open(os.path.join(DATA, "rigs", "standard", "rig.%s.json" % name)))


def weights(name, count):
    """{bone: array of a weight per vertex}"""
    j = json.load(open(os.path.join(DATA, "rigs", "standard", "weights.%s.json" % name)))
    out = {}
    for b, rows in j["weights"].items():
        a = np.zeros(count)
        for i, w in rows:
            if i < count:
                a[i] = w
        out[b] = a
    return out
