"""Raw motion (Rocketbox .npz from read_fbx.py, Mesh2Motion .glb) -> the game's skeleton, one file: assets/people/motion.bin.
python bake_motion.py <rocketbox npz folder> <mesh2motion folder> <out folder> [clip name part to dump as npz for previews]
Limbs keep the exact directions of the performer; the trunk keeps how far it turned from standing; ankles are then put
where the performer's were (scaled to our leg length), so feet stay planted."""
import sys, os, glob, json, struct, re, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh, rig, quat, meshopt

I = rig.INDEX
N = rig.ANIMATED
REF = mh.human("male", age=0.55)
J = rig.joints(REF)
TIP = rig.tips(REF)
CHILD = {"upperarm": "lowerarm", "lowerarm": "hand", "hand": "middle_01", "thigh": "calf", "calf": "foot"}
TRUNK = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "clavicle_r"]
FACE = ["blink", "jaw", "smile", "frown", "pucker", "brow_up", "brow_down"]  # 0..1 a frame


def canon(P, tip):
    """For each limb bone a frame at rest: X along the bone, Y a direction both skeletons agree on (hinge, knuckles, toes)."""
    C = {}
    for s in "lr":
        a, e, h = P["upperarm_" + s], P["lowerarm_" + s], P["hand_" + s]
        hinge = np.cross(e - a, h - e)
        C["upperarm_" + s] = quat.frame(e - a, hinge)
        C["lowerarm_" + s] = quat.frame(h - e, hinge)
        knuckle = P["index_01_" + s] - P["pinky_01_" + s]
        C["hand_" + s] = quat.frame(P["middle_01_" + s] - h, knuckle)
        for f, _ in rig.FINGERS:
            for k in (1, 2, 3):
                b = "%s_0%d_%s" % (f, k, s)
                end = P["%s_0%d_%s" % (f, k + 1, s)] if k < 3 else tip[f + "_" + s]
                C[b] = quat.frame(end - P[b], knuckle)
        toes = P["ball_" + s] - P["foot_" + s]; toes = toes * [1, 0, 1]
        C["thigh_" + s] = quat.frame(P["calf_" + s] - P["thigh_" + s], toes)
        C["calf_" + s] = quat.frame(P["foot_" + s] - P["calf_" + s], toes)
        C["foot_" + s] = quat.frame(toes, np.array([0.0, 1, 0]))
        C["ball_" + s] = C["foot_" + s]
    return C


OURS = {b: J[I[b]] for b in rig.NAMES[:N]}
OUR_C = canon(OURS, TIP)


def convert(rest, G, pos, rest_g, tip):
    """rest = {our bone: place at rest}, G = {bone: (frames,3,3) world rotation}, pos = {bone: (frames,3)}, rest_g = {bone: 3x3}."""
    n = len(pos["pelvis"])
    src_c = canon(rest, tip)
    R = np.tile(np.eye(3), (n, N, 1, 1))  # our bones' world rotations, measured from rest
    for b in rig.NAMES[1:N]:
        if b not in G:
            continue
        turn = G[b] @ np.linalg.inv(rest_g[b])
        R[:, I[b]] = turn if b in TRUNK or b.startswith("eye") else turn @ src_c[b] @ OUR_C[b].T
    # leg length: how much bigger or smaller we are than the performer
    ank = lambda P: (P["foot_l"][1] + P["foot_r"][1]) / 2
    hip = lambda P: (P["thigh_l"][1] + P["thigh_r"][1]) / 2
    r = (hip(OURS) - ank(OURS)) / (hip(rest) - ank(rest))
    up = ank(OURS) - ank(rest) * r
    pelvis = pos["pelvis"] * r
    # our pelvis joint sits elsewhere in the hips than the performer's: line up the middle of the hip joints instead
    mid_src = (pos["thigh_l"] + pos["thigh_r"]) / 2 * r + [0, up, 0]
    off = (OURS["thigh_l"] + OURS["thigh_r"]) / 2 - OURS["pelvis"]
    pelvis = mid_src - (R[:, I["pelvis"]] @ off)
    # ankles where the performer's were, by turning thigh and calf (two-bone reach)
    for s in "lr":
        th, ca, fo = "thigh_" + s, "calf_" + s, "foot_" + s
        want = pos[fo] * r + [0, up, 0]
        a = pelvis + R[:, I["pelvis"]] @ (OURS[th] - OURS["pelvis"])
        l1, l2 = np.linalg.norm(OURS[ca] - OURS[th]), np.linalg.norm(OURS[fo] - OURS[ca])
        d1, d2 = R[:, I[th]] @ (OURS[ca] - OURS[th]), R[:, I[ca]] @ (OURS[fo] - OURS[ca])
        knee = a + d1
        to = want - a; dist = np.clip(np.linalg.norm(to, axis=1), 0.2, (l1 + l2) * 0.9995); ax = quat.unit(to)
        bend = knee - a; bend = quat.unit(bend - (bend * ax).sum(1, keepdims=True) * ax)  # keep the knee where it pointed
        x = (dist ** 2 + l1 ** 2 - l2 ** 2) / (2 * dist); y = np.sqrt(np.maximum(l1 ** 2 - x ** 2, 0))
        k2 = a + ax * x[:, None] + bend * y[:, None]
        R[:, I[th]] = quat.mat(quat.between(d1, k2 - a)) @ R[:, I[th]]
        R[:, I[ca]] = quat.mat(quat.between(d2, a + ax * dist[:, None] - k2)) @ R[:, I[ca]]
    return R, pelvis


def finish(name, R, pelvis, fps, face, loop, move):
    """World rotations -> each bone's turn relative to its parent; walking and turning on the spot taken out and noted."""
    n = len(R)
    t = np.arange(n) / fps
    q = quat.from_mat(R)
    fwd = R[:, I["pelvis"]] @ np.array([0, 0, 1.0])
    head = np.unwrap(np.arctan2(fwd[:, 0], fwd[:, 2]))
    info = {"name": name, "fps": fps, "loop": bool(loop)}
    yaw = np.zeros(n)
    if move == "turn":  # the heading goes into its own track: the game turns the body with it
        k = np.ones(9) / 9
        yaw = np.convolve(np.pad(head - head[0], 4, "edge"), k, "valid")
        info["turn"] = float(yaw[-1])
    ground = pelvis * [1, 0, 1]
    if move == "walk":
        speed = (ground[-1] - ground[0]) / t[-1]
        info["speed"] = float(np.linalg.norm(speed))
        ground = t[:, None] * speed + ground[0]
    elif move == "turn":
        ground = np.zeros((n, 3))
    else:
        ground = ground if move == "seat" else np.zeros((n, 3))
    if move == "seat":  # the place they end up sitting is the middle: the game puts them there and they step back onto it
        ground = np.tile(ground[-1] if name.find("down") >= 0 or name.find("enter") >= 0 else ground[0], (n, 1))
    back = quat.yaw(-yaw)
    q = quat.mul(back[:, None], q)
    p = quat.rot(back, pelvis - ground)
    L = np.zeros((n, N, 4))
    for b in range(N):
        a = rig.PARENT[b]
        L[:, b] = q[:, b] if a < 0 else quat.mul(quat.inv(q[:, a]), q[:, b])
    L[:, 0] = [0, 0, 0, 1]
    for k in range(1, n):  # the short way round from frame to frame
        flip = (L[k] * L[k - 1]).sum(-1) < 0
        L[k][flip] *= -1
    if move in ("walk", "gait"):  # when the left foot lands (0..1 of the step cycle), and how fast the ground goes by
        W = np.zeros((n, N, 3, 3)); P = np.zeros((n, N, 3))
        for b in range(N):
            a = rig.PARENT[b]; m = quat.mat(L[:, b])
            W[:, b] = m if a < 0 else W[:, a] @ m
            P[:, b] = J[b] if a < 0 else P[:, a] + (W[:, a] @ (J[b] - J[a])) + (p - J[I["pelvis"]] if b == I["pelvis"] else 0)
        away = np.array([0, 0, 1.0])
        lead = P[:, I["ball_l"]] @ away - P[:, I["ball_r"]] @ away
        info["strike"] = float(lead.argmax() / max(n - 1, 1))
        if "speed" not in info or info["speed"] < .05:
            v = []
            for s in "lr":
                q = P[:, I["ball_" + s]]; d = np.gradient(q, axis=0) * fps; low = q[:, 1] < q[:, 1].min() + .025
                v += list(np.linalg.norm(d[low][:, [0, 2]], axis=1))
            info["speed"] = float(np.median(v)) if v else 0.0
    info["frames"] = n
    info["seconds"] = float(t[-1]) if n > 1 else 0.0
    return info, L.astype(np.float32), (p - J[I["pelvis"]]).astype(np.float32), yaw.astype(np.float32), face.astype(np.float32)


# ---------------------------------------------------------------- Rocketbox
RB = {"pelvis": "Pelvis", "spine_01": "Spine", "spine_02": "Spine1", "spine_03": "Spine2", "neck_01": "Neck", "Head": "Head", "eye_l": "LEye", "eye_r": "REye"}
for s, S in (("l", "L "), ("r", "R ")):
    RB.update({"clavicle_" + s: S + "Clavicle", "upperarm_" + s: S + "UpperArm", "lowerarm_" + s: S + "Forearm", "hand_" + s: S + "Hand",
               "thigh_" + s: S + "Thigh", "calf_" + s: S + "Calf", "foot_" + s: S + "Foot", "ball_" + s: S + "Toe0"})
    for i, f in enumerate(["thumb", "index", "middle", "ring", "pinky"]):
        for k, e in ((1, ""), (2, "1"), (3, "2")):
            RB["%s_0%d_%s" % (f, k, s)] = S + "Finger%d%s" % (i, e)
AX = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)  # Blender (Z up, faces -Y) -> ours (Y up, faces +Z)


def rocketbox(path):
    d = np.load(path)
    B = {b: i for i, b in enumerate(d["bones"])}
    F = d["frames"].astype(float)
    # rest = the relaxed stance every clip starts from (their figure pose has odd arms); all clips share it
    G, P, rest, rest_g = {}, {}, {}, {}
    st = STANCE[1 if os.path.basename(path).startswith("f_") else 0]  # (each performer's own resting face)
    for b, sb in RB.items():
        m = F[:, B[sb]]
        rot = m[:, :3, :3] / np.linalg.norm(m[:, :3, :3], axis=1, keepdims=True)
        G[b] = AX @ rot
        P[b] = m[:, :3, 3] @ AX.T
        rest[b], rest_g[b] = st["p"][b], st["g"][b]
    tip = {f + "_" + s: st["p"]["tip_%s_%s" % (f, s)] for f, _ in rig.FINGERS for s in "lr"}
    H = np.linalg.inv(F[:, B["Head"]])
    H0 = st["face"]
    rel = {b: (H @ F[:, B[b]])[:, :3, 3] for b in ("LEyeBlinkTop", "REyeBlinkTop", "LMouthCorner", "RMouthCorner", "LInnerEyebrow", "RInnerEyebrow", "LOuterEyebrow", "ROuterEyebrow", "MBottomLip", "MUpperLip")}
    ax = st["axes"]  # head-space directions: up, forward, side
    mv = lambda b, a: ((rel[b] - H0[b]) @ ax[a])
    lid = -(mv("LEyeBlinkTop", 0) + mv("REyeBlinkTop", 0)) / 2
    corner = (mv("LMouthCorner", 0) + mv("RMouthCorner", 0)) / 2
    wide = np.linalg.norm(rel["LMouthCorner"] - rel["RMouthCorner"], axis=1) - np.linalg.norm(H0["LMouthCorner"] - H0["RMouthCorner"])
    brow = (mv("LInnerEyebrow", 0) + mv("RInnerEyebrow", 0) + mv("LOuterEyebrow", 0) + mv("ROuterEyebrow", 0)) / 4
    jaw = -mv("MBottomLip", 0) + mv("MUpperLip", 0)
    c = lambda x, full: np.clip(x / full, 0, 1)
    face = np.stack([c(lid, st["lid"]), c(jaw, .022), c(corner * .5 + wide * .5, .009), c(-corner, .009), c(-wide, .012), c(brow, .008), c(-brow, .006)], 1)
    return (*convert(rest, G, P, rest_g, tip), int(d["fps"]), face)


def stance(folder, who):
    d = np.load(os.path.join(folder, who + "_idle_neutral_01.npz"))
    B = {b: i for i, b in enumerate(d["bones"])}
    m = d["frames"][0].astype(float)
    p, g = {}, {}
    for b, sb in RB.items():
        g[b] = AX @ (m[B[sb], :3, :3] / np.linalg.norm(m[B[sb], :3, :3], axis=0))
        p[b] = AX @ m[B[sb], :3, 3]
    for i, f in enumerate(["thumb", "index", "middle", "ring", "pinky"]):
        for s, S in (("l", "L "), ("r", "R ")):
            p["tip_%s_%s" % (f, s)] = AX @ m[B[S + "Finger%dNub" % i], :3, 3]
    H = np.linalg.inv(m[B["Head"]])
    face = {b: (H @ m[B[b]])[:3, 3] for b in B if "Nub" not in b}
    up = H[:3, :3] @ np.array([0, 0, 1.0]); fw = H[:3, :3] @ np.array([0, -1.0, 0]); sd = H[:3, :3] @ np.array([1.0, 0, 0])
    F = d["frames"].astype(float); HH = np.linalg.inv(F[:, B["Head"]])
    s0 = 1 / np.linalg.norm(m[B["Head"], :3, 0])  # (their bones are in centimetres under a 0.01 scale)
    ax = [quat.unit(a) / s0 for a in (up, fw, sd)]
    lid = -((HH @ F[:, B["LEyeBlinkTop"]])[:, :3, 3] - face["LEyeBlinkTop"]) @ ax[0]
    return {"p": p, "g": g, "face": face, "axes": ax, "lid": max(np.percentile(lid, 99.5), 0.004)}


# ---------------------------------------------------------------- Mesh2Motion
def mesh2motion(path):
    j, get = meshopt.load(path)
    nodes = j["nodes"]
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
    name = lambda i: "Head" if nodes[i].get("name") == "head" else nodes[i].get("name")
    a = j["animations"][0]
    chan = {}
    end = 0.0
    for c in a["channels"]:
        s = a["samplers"][c["sampler"]]
        chan[(c["target"]["node"], c["target"]["path"])] = (get(s["input"])[:, 0], get(s["output"]))
        end = max(end, chan[(c["target"]["node"], c["target"]["path"])][0][-1])
    fps = 30
    n = max(2, int(round(end * fps)) + 1)
    t = np.linspace(0, end, n)
    def track(i, path, default):
        if (i, path) not in chan:
            return np.tile(np.array(nodes[i].get(path, default), float), (n, 1))
        x, v = chan[(i, path)]
        k = np.clip(np.searchsorted(x, t, "right") - 1, 0, max(len(x) - 2, 0)); k2 = np.minimum(k + 1, len(x) - 1)
        f = np.where(x[k2] > x[k], (t - x[k]) / np.maximum(x[k2] - x[k], 1e-9), 0)[:, None]; f = np.clip(f, 0, 1)
        A, B = v[k], v[k2]
        if path == "rotation":
            B = np.where((A * B).sum(1, keepdims=True) < 0, -B, B)
            return quat.unit(A * (1 - f) + B * f)
        return A * (1 - f) + B * f
    world, wp = {}, {}
    def go(i):
        if i in world:
            return
        T, Q = track(i, "translation", [0, 0, 0]), quat.mat(track(i, "rotation", [0, 0, 0, 1]))
        S = np.array(nodes[i].get("scale", [1, 1, 1]), float)[0]
        if i in parent:
            go(parent[i])
            G, P, s = world[parent[i]], wp[parent[i]], scale[parent[i]]
            world[i] = G @ Q; wp[i] = P + (G @ (T * s)[..., None])[..., 0]; scale[i] = s * S
        else:
            world[i], wp[i], scale[i] = Q, T, S
    scale = {}
    skin = j["skins"][0]
    ibm = get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    bind = {}
    for k, i in enumerate(skin["joints"]):
        bind[i] = np.linalg.inv(ibm[k])
    G, P, rest, rest_g, tip = {}, {}, {}, {}, {}
    for i in skin["joints"]:
        go(i)
        b = name(i)
        g0 = bind[i][:3, :3] / np.linalg.norm(bind[i][:3, :3], axis=0)
        m = re.match(r"(thumb|index|middle|ring|pinky)_04_leaf_([lr])", b or "")
        if m:
            tip[m.group(1) + "_" + m.group(2)] = bind[i][:3, 3]
        if b in I and I[b] < N and b != "root":
            G[b], P[b], rest[b], rest_g[b] = world[i], wp[i], bind[i][:3, 3], g0
    R, pelvis = convert(rest, G, P, rest_g, tip)
    return R, pelvis, fps, np.zeros((n, len(FACE)))


def slim(info, L, p, yaw, face, keep):
    """Slow gestures keep every second frame."""
    if keep == 1:
        return info, L, p, yaw, face
    ix = np.unique(np.round(np.linspace(0, len(L) - 1, (len(L) - 1) // keep + 1)).astype(int))
    info = dict(info, frames=len(ix), fps=(len(ix) - 1) / info["seconds"])
    return info, L[ix], p[ix], yaw[ix], face[ix]


if __name__ == "__main__":
    rb, m2, out = sys.argv[1:4]
    pick = sys.argv[4] if len(sys.argv) > 4 else ""
    STANCE = [stance(rb, "m"), stance(rb, "f")]
    STANCE[1]["p"], STANCE[1]["g"] = STANCE[0]["p"], STANCE[0]["g"]  # (one skeleton: the same bones at rest)
    os.makedirs(out, exist_ok=True)
    table = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "clips.json")))
    clips = []
    for name, row in table.items():
        if name.startswith("_") or (pick and not re.search(pick, name)):
            continue
        src, how = row[0], row[1]
        keep = 2 if "slow" in row[2:] else 1
        if src.startswith("rb:"):
            R, pelvis, fps, face = rocketbox(os.path.join(rb, src[3:] + ".npz"))
        else:
            R, pelvis, fps, face = mesh2motion(os.path.join(m2, src[3:] + ".glb"))
        clips.append(slim(*finish(name, R, pelvis, fps, face, "loop" in row[2:], how), keep))
    blob = bytearray(); index = []
    for info, L, p, yaw, face in clips:
        info["at"] = len(blob)
        w = np.where(L[..., 3:] < 0, -1, 1)
        blob += np.round(L[..., :3] * w * 32767).astype("<i2").tobytes()  # w is worked out: always positive
        blob += np.round(np.clip(p, -2, 2) * 16000).astype("<i2").tobytes()
        blob += np.round(np.clip(yaw, -6, 6) * 5000).astype("<i2").tobytes()
        blob += np.round(face * 255).astype("u1").tobytes()
        blob += b"\0" * (-len(blob) % 4)
        index.append(info)
    head = json.dumps({"bones": rig.NAMES[:N], "face": FACE, "clips": index}).encode()
    if not pick:
        open(os.path.join(out, "motion.bin"), "wb").write(struct.pack("<4sI", b"DRMO", len(head)) + head + b" " * (-len(head) % 4) + bytes(blob))
        print(len(clips), "clips, %.0f s, %.1f MB" % (sum(c[0]["seconds"] for c in clips), len(blob) / 1e6))
    else:
        for info, L, p, yaw, face in clips:
            np.savez(os.path.join(out, info["name"] + ".npz"), L=L, p=p, yaw=yaw, face=face, info=json.dumps(info))
            print(info["name"], {k: (round(v, 2) if isinstance(v, float) else v) for k, v in info.items()}, "face max", face.max(0).round(2))
