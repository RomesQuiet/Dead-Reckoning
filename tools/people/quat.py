"""Small rotation helpers on arrays (matrices ...x3x3, quaternions ...x4 as x, y, z, w)."""
import numpy as np

def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)

def frame(d, up):
    """Rotation whose X runs along d and whose Y is `up` made square to it."""
    x = unit(d); z = unit(np.cross(x, up)); y = np.cross(z, x)
    return np.stack([x, y, z], -1)

def from_mat(m):
    m = np.asarray(m, float); t = np.trace(m, axis1=-2, axis2=-1)
    q = np.empty(m.shape[:-2] + (4,))
    c = np.stack([m[..., 0, 0], m[..., 1, 1], m[..., 2, 2], t], -1); k = c.argmax(-1)
    for i, j, l in ((0, 1, 2), (1, 2, 0), (2, 0, 1)):
        w = k == i
        a = m[w]
        s = np.sqrt(np.maximum(1 + a[:, i, i] - a[:, j, j] - a[:, l, l], 1e-12)) * 2
        r = np.empty((len(a), 4)); r[:, i] = s / 4; r[:, j] = (a[:, j, i] + a[:, i, j]) / s; r[:, l] = (a[:, l, i] + a[:, i, l]) / s; r[:, 3] = (a[:, l, j] - a[:, j, l]) / s
        q[w] = r
    w = k == 3
    a = m[w]; s = np.sqrt(np.maximum(1 + t[w], 1e-12)) * 2
    q[w] = np.stack([(a[:, 2, 1] - a[:, 1, 2]) / s, (a[:, 0, 2] - a[:, 2, 0]) / s, (a[:, 1, 0] - a[:, 0, 1]) / s, s / 4], -1)
    return unit(q)

def mat(q):
    q = unit(np.asarray(q, float)); x, y, z, w = np.moveaxis(q, -1, 0)
    return np.stack([np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], -1),
                     np.stack([2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], -1),
                     np.stack([2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1)], -2)

def mul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0); bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)

def inv(q):
    return q * np.array([-1, -1, -1, 1.0])

def between(a, b):
    """The shortest turn that takes direction a to direction b."""
    a, b = unit(a), unit(b); c = np.cross(a, b); w = 1 + (a * b).sum(-1, keepdims=True)
    return unit(np.concatenate([c, np.maximum(w, 1e-6)], -1))

def yaw(a):
    a = np.asarray(a, float)
    return np.stack([0 * a, np.sin(a / 2), 0 * a, np.cos(a / 2)], -1)

def rot(q, v):
    return (mat(q) @ np.asarray(v, float)[..., None])[..., 0]
