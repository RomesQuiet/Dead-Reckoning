"""The one format every piece of a person is baked to (skin, eyes, hair, clothes), and the helpers that make it.
A piece remembers, for each of its points, the three nearest points of the body: when a body changes shape (fat, old, a
wider jaw) every piece on it follows by moving with those three. See people.gd / PeopleBuilder.cs for the other end."""
import numpy as np, mh, rig

BODY = mh.BODY


def triangles(faces, v):
    """Quads cut along their shorter diagonal."""
    out = []
    for f in faces:
        if len(f) == 3:
            out.append(f)
        else:
            a, b, c, d = f[:4]
            if np.linalg.norm(v[a] - v[c]) <= np.linalg.norm(v[b] - v[d]):
                out += [[a, b, c], [a, c, d]]
            else:
                out += [[a, b, d], [b, c, d]]
    return np.array(out, int)


def normals(v, tris, weld=None):
    """Smooth normals; points with the same `weld` number share one (seams in the picture are not seams in the skin)."""
    weld = np.arange(len(v)) if weld is None else weld
    n = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    acc = np.zeros((weld.max() + 1, 3))
    for k in range(3):
        np.add.at(acc, weld[tris[:, k]], n)
    acc /= np.maximum(np.linalg.norm(acc, axis=1, keepdims=True), 1e-12)
    return acc[weld]


def tangents(v, uv, tris, nrm):
    e1, e2 = v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]]
    d1, d2 = uv[tris[:, 1]] - uv[tris[:, 0]], uv[tris[:, 2]] - uv[tris[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    s = np.where(np.abs(det) > 1e-12, 1 / np.where(np.abs(det) > 1e-12, det, 1), 0)[:, None]
    t = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * s
    b = (e2 * d1[:, :1] - e1 * d2[:, :1]) * s
    T, B = np.zeros_like(v), np.zeros_like(v)
    for k in range(3):
        np.add.at(T, tris[:, k], t); np.add.at(B, tris[:, k], b)
    T -= nrm * (T * nrm).sum(1, keepdims=True)
    bad = np.linalg.norm(T, axis=1) < 1e-9
    T[bad] = np.cross(nrm[bad], [0.3, 0.9, 0.2])
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    # Godot: V runs down the picture, bitangent = cross(n, t) * w points toward +V(up in glTF terms) -> see people shaders
    w = np.where((np.cross(nrm, T) * B).sum(1) < 0, -1.0, 1.0)
    return np.concatenate([T, w[:, None]], 1)


def split(faces, uvs):
    """One render point for every (point, picture point) pair. -> (render faces, point of each, picture point of each)"""
    seen, src, tex, out = {}, [], [], []
    for f, u in zip(faces, uvs):
        row = []
        for a, b in zip(f, u):
            k = (a, b)
            if k not in seen:
                seen[k] = len(src); src.append(a); tex.append(b)
            row.append(seen[k])
        out.append(row)
    return out, np.array(src), np.array(tex)


def top4(W):
    """The four strongest bones of each point and their shares (adding to 1)."""
    ix = np.argsort(-W, 1)[:, :4]
    w = np.take_along_axis(W, ix, 1)
    w = w / np.maximum(w.sum(1, keepdims=True), 1e-9)
    return ix, w


_near = {}


def nearest(points, v, tris, key=None, back=None):
    """For each point the closest spot on the body's surface: (three body points, their shares). `back` = allowed triangles."""
    from mathutils.bvhtree import BVHTree  # (Blender's; the bake of clothes and hair runs inside it)
    use = tris if back is None else tris[back]
    tree = BVHTree.FromPolygons(v.tolist(), use.tolist())
    ref, w = np.zeros((len(points), 3), int), np.zeros((len(points), 3))
    for i, p in enumerate(points):
        at, n, k, d = tree.find_nearest(p.tolist())
        a, b, c = use[k]
        q = np.array(at)
        e0, e1, e2 = v[b] - v[a], v[c] - v[a], q - v[a]
        d00, d01, d11, d20, d21 = e0 @ e0, e0 @ e1, e1 @ e1, e2 @ e0, e2 @ e1
        den = max(d00 * d11 - d01 * d01, 1e-18)
        y, z = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        ref[i] = a, b, c
        w[i] = np.clip([1 - y - z, y, z], 0, 1); w[i] /= w[i].sum()
    return ref, w


def piece(name, kind, v, faces, uvs, uvtab, ref, w, bones, share, **extra):
    """`v` metres (model space, feet at 0); ref/w/bones/share are per point of `v`."""
    f, src, tex = split(faces, uvs)
    pos = v[src]
    tris = triangles(f, pos)
    uv = uvtab[tex].copy()
    uv[:, 1] = 1 - uv[:, 1]  # pictures run downward in the game
    n = normals(pos, tris, src)
    return dict(name=name, kind=kind, pos=pos, uv=uv, nrm=n, tan=tangents(pos, uv, tris, n), tris=tris, weld=src,
                ref=ref[src], w=w[src], bones=bones[src], share=share[src], **extra)


def save(path, p):
    np.savez_compressed(path, **{k: (np.array(x, dtype=object) if isinstance(x, (str, dict)) else x) for k, x in p.items()})


def body_weights():
    """(points, bones): MakeHuman's own weights on our skeleton, with the forearm and upper arm twist worked in, and eyes."""
    W = np.zeros((BODY, len(rig.NAMES)))
    for k, a in mh.weights("game_engine", BODY).items():
        W[:, rig.INDEX[{"head": "Head", "Root": "root"}.get(k, k)]] += a
    v = mh.human("male", age=.55)
    J = rig.joints(v); g = mh.joint(v, "joint-ground")[1]
    p = (v[:BODY] - [0, g, 0]) * mh.SCALE
    for s in "lr":
        for arm, end, tw, flip in (("lowerarm_" + s, "hand_" + s, "lowerarm_twist_" + s, False), ("upperarm_" + s, "lowerarm_" + s, "upperarm_twist_" + s, True)):
            a, b = J[rig.INDEX[arm]], J[rig.INDEX[end]]
            t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            t = 1 - t if flip else t  # the wrist end of the forearm turns with the hand; the shoulder end of the arm does not turn
            i, k = rig.INDEX[arm], rig.INDEX[tw]
            W[:, k] = W[:, i] * t; W[:, i] *= 1 - t
    return W / np.maximum(W.sum(1, keepdims=True), 1e-9)
