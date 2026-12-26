"""Reads a .glb whose data is packed with EXT_meshopt_compression (written from the published format description).
load(path) -> (json, get(accessor index) -> numpy array)"""
import json, struct, numpy as np

HEADER = [[0, 2, 4, 8], [0, 1, 2, 4], [1, 2, 4, 8]]
COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NUM = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def _attributes(src, count, stride):
    assert src[0] & 0xF0 == 0xA0, "not a vertex stream"
    version = src[0] & 0x0F
    block = min((0x2000 // stride) & ~0xF, 0x100)
    tail = stride if version == 0 else stride + stride // 4
    base = bytearray(src[len(src) - tail:len(src) - tail + stride])
    channels = None if version == 0 else src[len(src) - tail + stride:]
    out = bytearray(count * stride)
    at = 1
    for first in range(0, count, block):
        n = min(count - first, block)
        groups = (n + 15) // 16
        head = (groups + 3) // 4
        control = at
        if version:
            at += stride // 4
        planes = []
        for b in range(stride):
            buf = bytearray(groups * 16)
            mode = 0 if version == 0 else (src[control + (b >> 2)] >> ((b & 3) << 1)) & 3
            if version and mode == 2:
                planes.append(buf); continue
            if version and mode == 3:
                buf[:n] = src[at:at + n]; at += n
                planes.append(buf); continue
            hdr = at
            at += head
            table = HEADER[0 if version == 0 else mode + 1]
            for g in range(groups):
                bits = table[(src[hdr + (g >> 2)] >> ((g & 3) << 1)) & 3]
                o = g * 16
                if bits == 0:
                    continue
                if bits == 8:
                    buf[o:o + 16] = src[at:at + 16]; at += 16
                    continue
                s0 = at
                at += bits * 2
                top = (1 << bits) - 1
                per = 8 // bits
                for m in range(16):
                    shift = m & 7 if bits == 1 else 8 - bits - (m % per) * bits
                    v = (src[s0 + m // per] >> shift) & top
                    if v == top:
                        v = src[at]; at += 1
                    buf[o + m] = v
            planes.append(buf)
        for e in range(n):
            d = (first + e) * stride
            for w in range(0, stride, 4):
                ch = 0 if version == 0 else channels[w >> 2] & 3
                if ch == 0:
                    for b in range(w, w + 4):
                        v = planes[b][e]
                        base[b] = (base[b] + (-(v & 1) ^ (v >> 1))) & 0xFF
                elif ch == 1:
                    for b in (w, w + 2):
                        v = planes[b][e] | planes[b + 1][e] << 8
                        x = ((base[b] | base[b + 1] << 8) + (-(v & 1) ^ (v >> 1))) & 0xFFFF
                        base[b] = x & 0xFF; base[b + 1] = x >> 8
                else:
                    v = planes[w][e] | planes[w + 1][e] << 8 | planes[w + 2][e] << 16 | planes[w + 3][e] << 24
                    r = channels[w >> 2] >> 4
                    v = ((v >> r) | (v << (32 - r))) & 0xFFFFFFFF if r else v
                    x = struct.unpack("<I", base[w:w + 4])[0] ^ v
                    base[w:w + 4] = struct.pack("<I", x)
                out[d + w:d + w + 4] = base[w:w + 4]
    return bytes(out)

def _filter(data, name, stride):
    if name == "EXPONENTIAL":
        v = np.frombuffer(data, np.int32)
        return (np.ldexp(((v << 8) >> 8).astype(np.float64), v >> 24)).astype(np.float32).tobytes()
    if name == "QUATERNION":
        q = np.frombuffer(data, np.int16).reshape(-1, 4).astype(np.float64)
        w = q[:, 3].astype(np.int64)
        s = np.sqrt(0.5) / (w | 3)
        xyz = q[:, :3] * s[:, None]
        r = np.sqrt(np.maximum(0, 1 - (xyz ** 2).sum(1)))
        out = np.zeros_like(q)
        k = w & 3
        i = np.arange(len(q))
        out[i, (k + 1) % 4] = xyz[:, 0]; out[i, (k + 2) % 4] = xyz[:, 1]; out[i, (k + 3) % 4] = xyz[:, 2]; out[i, k] = r
        return np.round(out * 32767).astype(np.int16).tobytes()
    return data

def load(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    binary = b[20 + n + 8:]
    views = {}
    def view(i):
        if i not in views:
            v = j["bufferViews"][i]
            c = v.get("extensions", {}).get("EXT_meshopt_compression")
            if c is None:
                views[i] = binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
            else:
                assert c["mode"] == "ATTRIBUTES", c["mode"]
                raw = binary[c.get("byteOffset", 0):c.get("byteOffset", 0) + c["byteLength"]]
                views[i] = _filter(_attributes(raw, c["count"], c["byteStride"]), c.get("filter", "NONE"), c["byteStride"])
        return views[i]
    def get(i):
        a = j["accessors"][i]
        t = COMP[a["componentType"]]
        k = NUM[a["type"]]
        v = j["bufferViews"][a["bufferView"]]
        stride = v.get("byteStride") or v.get("extensions", {}).get("EXT_meshopt_compression", {}).get("byteStride") or np.dtype(t).itemsize * k
        d = view(a["bufferView"])
        o = a.get("byteOffset", 0)
        size = np.dtype(t).itemsize * k
        rows = np.frombuffer(b"".join(d[o + e * stride:o + e * stride + size] for e in range(a["count"])), t).reshape(a["count"], k)
        if a.get("normalized") and t != np.float32:
            rows = np.maximum(rows.astype(np.float64) / np.iinfo(t).max, -1.0)
        return rows.astype(np.float64)
    return j, get
