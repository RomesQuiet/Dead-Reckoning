"""Makes clothes: a pattern cut from MakeHuman's tailor's dummy (its "tights" layer), draped by Blender's cloth physics
over the body, then boiled down to a light mesh + a picture of its folds. Recipes are in wardrobe.py. Runs in Blender."""
import bpy, bmesh, math, os, sys, collections, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, parts
from parts import BODY

SEX = {"m": dict(sex="male", age=.55, muscle=.55, weight=.5, proportions=.6), "f": dict(sex="female", age=.52, muscle=.5, weight=.5, proportions=.6, cup=.45)}
B = mh.base()
to_b = lambda p: np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)  # ours (Y up) -> Blender's (Z up)
from_b = lambda p: np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)


class Dummy:
    """The body to dress: its surface, joints, and the tailor's layer with where on the body each of its points is."""
    def __init__(self, s):
        self.s = s
        R = mh.human(**SEX[s])
        g = mh.joint(R, "joint-ground")[1]
        self.all = (R - [0, g, 0]) * mh.SCALE
        self.body = self.all[:BODY]
        self.J = rig.joints(R)
        self.j = {b: self.J[i] for b, i in rig.INDEX.items()}
        self.faces = [f for f, q in zip(B.faces, B.groups) if q == "body"]
        self.tris = parts.triangles(self.faces, self.body)
        self.nrm = parts.normals(self.body, self.tris)
        self.W = parts.body_weights()
        self.tree = BVHTree.FromPolygons(self.body.tolist(), self.tris.tolist())
        ids = sorted({i for f, q in zip(B.faces, B.groups) if q == "helper-tights" for i in f})
        back = {a: k for k, a in enumerate(ids)}
        self.v = self.all[ids]
        self.f = [[back[a] for a in f] for f, q in zip(B.faces, B.groups) if q == "helper-tights"]
        self.n = parts.normals(self.v, parts.triangles(self.f, self.v))
        self.where()

    def where(self):
        """part (0 trunk, 1/2 left/right arm, 3/4 left/right leg), `a` how far down the limb (0 joint, 1 elbow/knee, 2 wrist/ankle)."""
        near = [self.tree.find_nearest(p.tolist())[2] for p in self.v]
        dom = self.W[self.tris[near]].sum(1)
        arm = {s: sum(dom[:, rig.INDEX[b + s]] for b in ("upperarm_", "lowerarm_", "hand_", "upperarm_twist_", "lowerarm_twist_")) for s in "lr"}
        leg = {s: sum(dom[:, rig.INDEX[b + s]] for b in ("thigh_", "calf_", "foot_", "ball_")) for s in "lr"}
        self.part = np.zeros(len(self.v), int)
        self.a = np.zeros(len(self.v))
        for k, (w, chain) in enumerate(((arm["l"], ("upperarm_l", "lowerarm_l", "hand_l")), (arm["r"], ("upperarm_r", "lowerarm_r", "hand_r")), (leg["l"], ("thigh_l", "calf_l", "foot_l")), (leg["r"], ("thigh_r", "calf_r", "foot_r")))):
            on = w > 1.5
            self.part[on] = k + 1
            p, q, r = (self.j[c] for c in chain)
            t1 = ((self.v - p) @ (q - p)) / ((q - p) @ (q - p)); t2 = ((self.v - q) @ (r - q)) / ((r - q) @ (r - q))
            self.a[on] = np.where(t2 > 0, 1 + t2, np.minimum(t1, 1))[on]
        # measures
        j = self.j
        self.shoulder = j["upperarm_l"][1]; self.neck = j["neck_01"][1]; self.hip = j["thigh_l"][1]; self.knee = j["calf_l"][1]; self.ankle = j["foot_l"][1]
        self.waist = j["spine_02"][1] - .015 if self.s == "m" else j["spine_02"][1]
        self.crotch = min(self.v[(self.part == 0)][:, 1].min(), self.hip - .06)


class Cut:
    """A piece of cloth being made: points, four-cornered faces, and per point: pin (0 free .. 1 held), slot (which fabric)."""
    def __init__(self, v, f):
        self.v, self.f = np.array(v, float), [list(x) for x in f]
        self.pin = np.zeros(len(v)); self.slot = np.zeros(len(f), int)
        self.tag = {}

    @classmethod
    def from_dummy(cls, d, keep):
        """`keep` = a yes/no for every point of the dummy; a face stays if all its corners do."""
        f = [x for x in d.f if all(keep[a] for a in x)]
        ids = sorted({a for x in f for a in x}); back = {a: i for i, a in enumerate(ids)}
        c = cls(d.v[ids], [[back[a] for a in x] for x in f])
        c.n = d.n[ids].copy(); c.part = d.part[ids].copy(); c.a = d.a[ids].copy(); c.src = np.array(ids)
        return c

    def tris(self):
        return parts.triangles(self.f, self.v)

    def normals(self):
        return parts.normals(self.v, self.tris())

    def loops(self):
        """Open edges as rings of points (in order), longest first."""
        e = collections.Counter(); dirn = {}
        for x in self.f:
            for i in range(len(x)):
                a, b = x[i], x[(i + 1) % len(x)]
                e[(min(a, b), max(a, b))] += 1; dirn[(a, b)] = True
        nxt = collections.defaultdict(list)
        for x in self.f:
            for i in range(len(x)):
                a, b = x[i], x[(i + 1) % len(x)]
                if e[(min(a, b), max(a, b))] == 1:
                    nxt[a].append(b)
        out, used = [], set()
        for s in list(nxt):
            if s in used:
                continue
            ring, x = [s], s
            used.add(s)
            while True:
                go = [y for y in nxt[x] if y not in used]
                if not go:
                    break
                x = go[0]; used.add(x); ring.append(x)
            out.append(ring)
        return sorted(out, key=len, reverse=True)

    def add_points(self, p, pin=0.0, like=None):
        k = len(self.v)
        p = np.atleast_2d(p)
        self.v = np.vstack([self.v, p]); self.pin = np.append(self.pin, np.full(len(p), pin))
        for name in ("part", "a", "src"):
            if hasattr(self, name):
                old = getattr(self, name)
                setattr(self, name, np.append(old, old[like] if like is not None else np.zeros(len(p), old.dtype)))
        if hasattr(self, "n"):
            self.n = np.vstack([self.n, self.n[like] if like is not None else np.zeros((len(p), 3))])
        return np.arange(k, k + len(p))

    def grow(self, ring, places, closed=True, slot=0, pin=0.0):
        """Sews a new strip onto the open edge `ring`: `places` = where its far edge goes. Returns the new edge."""
        there = {(x[i], x[(i + 1) % len(x)]) for x in self.f for i in range(len(x))}
        m = len(ring); same = sum((ring[i], ring[(i + 1) % m]) in there for i in range(m)) * 2 >= sum((ring[(i + 1) % m], ring[i]) in there for i in range(m)) * 2
        new = self.add_points(places, pin, like=np.array(ring))
        for i in range(m if closed else m - 1):
            k = (i + 1) % m
            q = [ring[k], ring[i], new[i], new[k]]
            self.f.append(q if same else q[::-1]); self.slot = np.append(self.slot, slot)
        return list(new)

    def scissors(self, g):
        """Cuts along the line where g (a number per point) is 0 and keeps the side above it: the edge comes out clean."""
        g = np.asarray(g, float); keep = [x for x in range(len(self.f)) if any(g[a] > 0 for a in self.f[x])]
        nb = collections.defaultdict(set)
        for i in keep:
            x = self.f[i]
            for k in range(len(x)):
                nb[x[k]].add(x[(k + 1) % len(x)]); nb[x[(k + 1) % len(x)]].add(x[k])
        new = self.v.copy(); late = []
        for a in nb:
            if g[a] > 0:
                continue
            c = [self.v[b] + (self.v[a] - self.v[b]) * (g[b] / (g[b] - g[a])) for b in nb[a] if g[b] > 0]
            if c: new[a] = np.mean(c, 0)
            else: late.append(a)
        for a in late:
            new[a] = np.mean([new[b] for b in nb[a]], 0)
        self.v = new; k = set(keep); self.drop_faces([i not in k for i in range(len(self.f))])

    def turn(self, ring, places_list, closed=True, slot=0, pin=1.0):
        """Folds the cloth over at `ring`: what shows from there on is its other side, so it is a new sheet facing out."""
        there = {(x[i], x[(i + 1) % len(x)]) for x in self.f for i in range(len(x))}
        m = len(ring); same = sum((ring[i], ring[(i + 1) % m]) in there for i in range(m)) >= sum((ring[(i + 1) % m], ring[i]) in there for i in range(m))
        cur = list(self.add_points(self.v[ring], pin, like=np.array(ring)))
        for places in places_list:
            new = list(self.add_points(places, pin, like=np.array(ring)))
            for i in range(m if closed else m - 1):
                k = (i + 1) % m; q = [cur[i], cur[k], new[k], new[i]]
                self.f.append(q if same else q[::-1]); self.slot = np.append(self.slot, slot)
            cur = new
        return cur

    def hem(self, ring, y, closed=True, slot=0, pin=0.0):
        """A straight edge at height y sewn below (or above) a ragged one."""
        self.even(ring, 4, closed)
        return self.grow(ring, [[self.v[i][0], y, self.v[i][2]] for i in ring], closed, slot, pin)

    def drop_faces(self, bad):
        keep = [i for i in range(len(self.f)) if not bad[i]]
        self.f = [self.f[i] for i in keep]; self.slot = self.slot[keep]
        self.compact()

    def compact(self):
        ids = sorted({a for x in self.f for a in x}); back = {a: i for i, a in enumerate(ids)}
        self.f = [[back[a] for a in x] for x in self.f]
        for name in ("v", "pin", "part", "a", "src", "n"):
            if hasattr(self, name):
                setattr(self, name, getattr(self, name)[ids])

    def even(self, ring, times=6, closed=True, k=.5):
        """Straightens a ragged edge."""
        r = np.array(ring)
        for _ in range(times):
            p = self.v[r]; q = (np.roll(p, 1, 0) + np.roll(p, -1, 0)) / 2
            if not closed:
                q[0], q[-1] = p[0], p[-1]
            self.v[r] = p + (q - p) * k

    def slit(self, cut, through=False):
        """Opens the cloth along the edges whose both ends are in `cut` (points, in a line): the far side gets its own points. `through` = open at both ends."""
        cut = set(cut)
        side = {}
        for i, x in enumerate(self.f):
            if any(a in cut for a in x):
                side[i] = np.mean([self.v[a][0] for a in x]) > 0
        ends = set()
        ordered = sorted(cut, key=lambda a: self.v[a][1])
        if not through:
            ends.add(ordered[0])  # the bottom of the slit stays closed
        move = [a for a in cut if a not in ends]
        new = dict(zip(move, self.add_points(self.v[move], 0, like=np.array(move))))
        for i, left in side.items():
            if left:
                self.f[i] = [new.get(a, a) for a in self.f[i]]
        return move, [new[a] for a in move]


# ------------------------------------------------------------------ Blender side
def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def mesh_obj(name, v, f):
    me = bpy.data.meshes.new(name); me.from_pydata(to_b(np.asarray(v)).tolist(), [], [list(map(int, x)) for x in f]); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    return o

def read(o):
    dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh()
    v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v)
    f = [list(p.vertices) for p in me.polygons]
    uv = None
    if me.uv_layers:
        uv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
        k = 0; u = []
        for p in f:
            u.append(uv[k:k + len(p)]); k += len(p)
        uv = u
    e.to_mesh_clear()
    return from_b(v.reshape(-1, 3)), f, uv


def subdivide(v, f, uv=None, extra=(), smooth=True):
    """One Catmull-Clark step (the first points of the answer are the old ones, moved). `extra` = per-point numbers carried along."""
    o = mesh_obj("sub", v, f)
    if uv is not None:
        l = o.data.uv_layers.new(); l.data.foreach_set("uv", np.concatenate([np.asarray(u) for u in uv]).ravel())
    for k, x in enumerate(extra):
        a = o.data.attributes.new("x%d" % k, "FLOAT", "POINT"); a.data.foreach_set("value", np.asarray(x, float))
    m = o.modifiers.new("s", "SUBSURF"); m.levels = 1; m.subdivision_type = "CATMULL_CLARK" if smooth else "SIMPLE"
    m.uv_smooth = "NONE"; m.boundary_smooth = "ALL"; m.use_limit_surface = False
    dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh()
    ex = []
    for k in range(len(extra)):
        a = np.empty(len(me.vertices)); me.attributes["x%d" % k].data.foreach_get("value", a); ex.append(a)
    e.to_mesh_clear()
    nv, nf, nuv = read(o)
    bpy.data.objects.remove(o)
    return nv, nf, nuv, ex


def drape(v, f, pin, body, frames=50, full=0.0, stiff=15.0, bend=.5, mass=.3, gravity=1.0, thick=.004, pin_hold=1.0, damp=8.0, selfhit=False, pressure=0.0):
    """Lets the cloth fall over `body` = [(points, triangles), ...]. full = how much bigger the cloth is than cut (it wrinkles)."""
    sc = bpy.context.scene
    sc.gravity = (0, 0, -9.81 * gravity)
    for k, (bv, bt) in enumerate(body):
        b = mesh_obj("body%d" % k, bv, bt)
        b.modifiers.new("c", "COLLISION"); b.collision.thickness_outer = thick; b.collision.cloth_friction = 6
    o = mesh_obj("cloth", v, f)
    g = o.vertex_groups.new(name="pin")
    for i in np.nonzero(pin > .001)[0]:
        g.add([int(i)], float(min(pin[i], 1)), "REPLACE")
    m = o.modifiers.new("cloth", "CLOTH"); s = m.settings
    s.quality = 7; s.mass = mass; s.air_damping = 1.5
    s.tension_stiffness = s.compression_stiffness = stiff; s.shear_stiffness = stiff * .4; s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = damp; s.shear_damping = damp * .6; s.bending_damping = .6
    s.vertex_group_mass = "pin"; s.pin_stiffness = pin_hold
    s.shrink_min = -full
    if pressure:
        s.use_pressure = True; s.uniform_pressure_force = pressure
    m.collision_settings.distance_min = .002; m.collision_settings.collision_quality = 3
    m.collision_settings.use_self_collision = selfhit; m.collision_settings.self_distance_min = .003
    m.point_cache.frame_end = frames + 1
    for fr in range(1, frames + 2):
        sc.frame_set(fr)
    out, _, _ = read(o)
    for x in list(bpy.data.objects):
        bpy.data.objects.remove(x)
    sc.frame_set(1)
    return out


def smooth(v, f, times=1, k=.5, hold=None):
    nb = collections.defaultdict(set)
    for x in f:
        for i in range(len(x)):
            nb[x[i]].add(x[(i + 1) % len(x)]); nb[x[(i + 1) % len(x)]].add(x[i])
    a = np.concatenate([np.full(len(nb[i]), i) for i in range(len(v))]); b = np.concatenate([np.array(sorted(nb[i]), int) for i in range(len(v))])
    cnt = np.bincount(a, minlength=len(v))[:, None]
    for _ in range(times):
        s = np.zeros_like(v); np.add.at(s, a, v[b])
        d = (s / np.maximum(cnt, 1) - v) * k
        v = v + (d if hold is None else d * (1 - hold)[:, None])
    return v


def clear_of(v, trees, gap):
    """Pushes points that sink into a body (or an under-layer) back out to `gap` metres above it."""
    v = v.copy()
    for tree in trees:
        for i, p in enumerate(v):
            at, n, k, d = tree.find_nearest(p.tolist())
            if at is None:
                continue
            s = (Vector(p.tolist()) - at).dot(n)
            if s < gap and d < .06:
                v[i] = np.array(at + n * gap) if s < 0 else p + np.array(n) * (gap - s)
    return v


# ------------------------------------------------------------------ pattern -> flat pieces
def flatten(v, f, chart):
    """Unfolds each chart (a number per face) flat, upright and in true size, and packs them. -> uv per face corner (0..1), metres per 1.0"""
    o = mesh_obj("uv", v, f)
    me = o.data; me.uv_layers.new()
    bm = bmesh.new(); bm.from_mesh(me)
    for e in bm.edges:
        e.seam = bool(len(e.link_faces) != 2 or chart[e.link_faces[0].index] != chart[e.link_faces[1].index])
    bm.to_mesh(me); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0, correct_aspect=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    bpy.data.objects.remove(o)
    start = np.cumsum([0] + [len(x) for x in f])
    # islands = connected faces of one chart
    par = list(range(len(f)))
    def find(x):
        while par[x] != x:
            par[x] = par[par[x]]; x = par[x]
        return x
    edge = {}
    for i, x in enumerate(f):
        for k in range(len(x)):
            e = tuple(sorted((x[k], x[(k + 1) % len(x)])))
            if e in edge and chart[edge[e]] == chart[i]:
                par[find(i)] = find(edge[e])
            edge.setdefault(e, i)
    isl = collections.defaultdict(list)
    for i in range(len(f)):
        isl[find(i)].append(i)
    boxes = []
    for fs in isl.values():
        c = np.concatenate([np.arange(start[i], start[i + 1]) for i in fs]); p = np.array([v[a] for i in fs for a in f[i]]); q = uv[c]
        q = q - q.mean(0); up = p[:, 1] - p[:, 1].mean()
        g = np.linalg.lstsq(q, up, rcond=None)[0]; g /= max(np.linalg.norm(g), 1e-9)  # which way on the flat piece is up on the person
        q = np.stack([q[:, 0] * g[1] - q[:, 1] * g[0], q[:, 0] * g[0] + q[:, 1] * g[1]], 1)
        a3 = a2 = 0.0; k = 0
        for i in fs:
            m = len(f[i]); P = p[k:k + m]; Q = q[k:k + m]; k += m
            for t in range(1, m - 1):
                a3 += np.linalg.norm(np.cross(P[t] - P[0], P[t + 1] - P[0])); d1, d2 = Q[t] - Q[0], Q[t + 1] - Q[0]; a2 += abs(d1[0] * d2[1] - d1[1] * d2[0])
        q *= math.sqrt(a3 / max(a2, 1e-12))
        q -= q.min(0); uv[c] = q
        boxes.append([c, q.max(0)])
    # shelves
    gap = .012
    boxes.sort(key=lambda b: -b[1][1])
    best = None
    for wide in np.linspace(max(b[1][0] for b in boxes) + 2 * gap, sum(b[1][0] for b in boxes) + gap * (len(boxes) + 1), 60):
        x = y = gap; row = 0; at = []
        for c, s in boxes:
            if x + s[0] + gap > wide + 1e-9:
                x = gap; y += row + gap; row = 0
            at.append((x, y)); x += s[0] + gap; row = max(row, s[1])
        side = max(wide, y + row + gap)
        if best is None or side < best[0]:
            best = (side, at)
    side, at = best
    side *= 1.02  # (a free strip at the top: plain cloth for hems, see trim)
    for (c, s), (x, y) in zip(boxes, at):
        uv[c] = (uv[c] + [x, y]) / side
    return [uv[start[i]:start[i + 1]] for i in range(len(f))], side


def charts(v, f, part=None):
    """Front, back, and each sleeve or leg in two halves: seams where a tailor puts them."""
    c = np.array([v[x].mean(0) for x in f]); n = parts.normals(v, parts.triangles(f, v)); fn = np.array([n[x].mean(0) for x in f])
    p = np.array([np.bincount(part[x], minlength=5).argmax() for x in f]) if part is not None else np.zeros(len(f), int)
    front = np.zeros(len(f), int)
    for k in range(5):
        m = p == k
        if m.any():
            d = fn[m][:, 2] + .15 * (0 if k else 0)
            front[m] = (d > 0).astype(int)
    lab = p * 2 + front
    # a lone face of the other kind inside a chart is a stray: give it to its neighbours
    nb = collections.defaultdict(list); edge = {}
    for i, x in enumerate(f):
        for k in range(len(x)):
            e = tuple(sorted((x[k], x[(k + 1) % len(x)])))
            if e in edge:
                nb[i].append(edge[e]); nb[edge[e]].append(i)
            else:
                edge[e] = i
    for _ in range(6):
        new = lab.copy()
        for i in range(len(f)):
            around = [lab[k] for k in nb[i]]
            if around:
                w, m = collections.Counter(around).most_common(1)[0]
                if m >= 3 and w != lab[i]:
                    new[i] = w
        lab = new
    return lab


# ------------------------------------------------------------------ folds -> picture
def raster(uv, tris, vals, size):
    """Paints per-corner values into a picture. uv: (tris,3,2) 0..1, vals: (tris,3,k)"""
    k = vals.shape[2]
    img = np.zeros((size, size, k), np.float32); hit = np.zeros((size, size), bool)
    p = uv * size - .5
    lo = np.floor(p.min(1)).astype(int); hi = np.ceil(p.max(1)).astype(int)
    for t in range(len(p)):
        x0, y0 = max(lo[t, 0], 0), max(lo[t, 1], 0); x1, y1 = min(hi[t, 0], size - 1), min(hi[t, 1], size - 1)
        if x1 < x0 or y1 < y0:
            continue
        a, b, c = p[t]
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9:
            continue
        X, Y = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w1 = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        w0 = 1 - w1 - w2; e = -.08
        m = (w0 >= e) & (w1 >= e) & (w2 >= e)
        if m.any():
            img[Y[m], X[m]] = w0[m][:, None] * vals[t, 0] + w1[m][:, None] * vals[t, 1] + w2[m][:, None] * vals[t, 2]
            hit[Y[m], X[m]] = True
    return img, hit


def spread(img, hit, n=12):
    """Bleeds the edges of each flat piece outward so no seam shows a line."""
    for _ in range(n):
        if hit.all():
            break
        s = np.zeros_like(img); c = np.zeros(hit.shape, np.float32)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            h = np.roll(hit, (dy, dx), (0, 1)); s += np.roll(img, (dy, dx), (0, 1)) * h[..., None]; c += h
        new = ~hit & (c > 0)
        img[new] = s[new] / c[new][:, None]; hit = hit | new
    return img, hit


def shade(v, n, trees, rays=40, reach=.25, seed=1):
    """How open to the sky each point is (0 closed .. 1 open)."""
    r = np.random.default_rng(seed); d = r.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    out = np.zeros(len(v))
    for i in range(len(v)):
        q = d * np.sign(d @ n[i])[:, None] + n[i] * .35  # a half ball round the normal
        q /= np.linalg.norm(q, axis=1, keepdims=True); o = v[i] + n[i] * .0025; s = 0.0
        for x in q:
            near = reach
            for t in trees:
                h = t.ray_cast(o.tolist(), x.tolist(), near)
                if h[0] is not None:
                    near = h[3]
            s += near / reach
        out[i] = s / rays
    return out
