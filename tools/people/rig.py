"""The game's own skeleton (names as in the old Unreal-style rig, so weapons and poses keep finding their bones).
Every bone's rest rotation is none: a pose is just "how far each bone has turned from the standing person", so any body
shape can wear any motion. Joint places come from the MakeHuman mesh and move with the person's shape."""
import numpy as np, mh

FINGERS = [("thumb", 1), ("index", 2), ("middle", 3), ("ring", 4), ("pinky", 5)]
BONES = [("root", ""), ("pelvis", "root"), ("spine_01", "pelvis"), ("spine_02", "spine_01"), ("spine_03", "spine_02"),
         ("neck_01", "spine_03"), ("Head", "neck_01"), ("eye_l", "Head"), ("eye_r", "Head")]
CUBE = {"pelvis": "joint-pelvis", "spine_01": "joint-spine-4", "spine_02": "joint-spine-3", "spine_03": "joint-spine-2",
        "neck_01": "joint-neck", "Head": "joint-head", "eye_l": "joint-l-eye", "eye_r": "joint-r-eye"}
for s in "lr":
    BONES += [("clavicle_" + s, "spine_03"), ("upperarm_" + s, "clavicle_" + s), ("lowerarm_" + s, "upperarm_" + s), ("hand_" + s, "lowerarm_" + s)]
    CUBE.update({"clavicle_" + s: "joint-%s-clavicle" % s, "upperarm_" + s: "joint-%s-shoulder" % s, "lowerarm_" + s: "joint-%s-elbow" % s, "hand_" + s: "joint-%s-hand" % s})
    for f, n in FINGERS:
        for k in (1, 2, 3):
            b = "%s_0%d_%s" % (f, k, s)
            BONES.append((b, "hand_" + s if k == 1 else "%s_0%d_%s" % (f, k - 1, s)))
            CUBE[b] = "joint-%s-finger-%d-%d" % (s, n, k)
for s in "lr":
    BONES += [("thigh_" + s, "pelvis"), ("calf_" + s, "thigh_" + s), ("foot_" + s, "calf_" + s), ("ball_" + s, "foot_" + s)]
    CUBE.update({"thigh_" + s: "joint-%s-upper-leg" % s, "calf_" + s: "joint-%s-knee" % s, "foot_" + s: "joint-%s-ankle" % s, "ball_" + s: "joint-%s-foot-1" % s})
ANIMATED = len(BONES)  # the clips move these; the ones below are worked out by the game as it runs
for s in "lr":
    BONES += [("upperarm_twist_" + s, "upperarm_" + s), ("lowerarm_twist_" + s, "lowerarm_" + s)]
SKIRTS = 8  # hanging cloth: this many strings round the hips, two bones each, swung by the game
for i in range(SKIRTS):
    BONES += [("skirt_%d_a" % i, "pelvis"), ("skirt_%d_b" % i, "skirt_%d_a" % i)]
BONES += [("tail_a", "Head"), ("tail_b", "tail_a")]  # a queue, a plait or a ponytail
NAMES = [b for b, _ in BONES]
INDEX = {b: i for i, b in enumerate(NAMES)}
PARENT = [INDEX[p] if p else -1 for _, p in BONES]
TIPS = {f + "_" + s: "joint-%s-finger-%d-4" % (s, n) for f, n in FINGERS for s in "lr"}


def joints(v):
    """Joint places in metres, feet on y = 0, for the vertices `v` of a person (decimetres, helpers included)."""
    ground = mh.joint(v, "joint-ground")[1]
    out = np.zeros((len(NAMES), 3))
    at = lambda cube: (mh.joint(v, cube) - [0, ground, 0]) * mh.SCALE
    for b, c in CUBE.items():
        out[INDEX[b]] = at(c)
    for s in "lr":
        out[INDEX["upperarm_twist_" + s]] = out[INDEX["upperarm_" + s]]
        out[INDEX["lowerarm_twist_" + s]] = out[INDEX["hand_" + s]]
    hip = out[INDEX["pelvis"]]
    knee = (out[INDEX["calf_l"]] + out[INDEX["calf_r"]])[1] / 2
    wide = abs(out[INDEX["thigh_l"]][0]) + 0.05
    for i in range(SKIRTS):
        a = 2 * np.pi * (i + 0.5) / SKIRTS  # 0 = ahead, going to the left
        ring = np.array([np.sin(a) * wide, 0, np.cos(a) * wide * 0.8])
        out[INDEX["skirt_%d_a" % i]] = [hip[0] + ring[0], hip[1] - 0.02, hip[2] + ring[2]]
        out[INDEX["skirt_%d_b" % i]] = [hip[0] + ring[0] * 1.25, (hip[1] + knee) / 2 - 0.03, hip[2] + ring[2] * 1.25]
    head = out[INDEX["Head"]]
    out[INDEX["tail_a"]] = head + [0, 0.05, -0.105]
    out[INDEX["tail_b"]] = head + [0, -0.06, -0.125]
    return out


def tips(v):
    ground = mh.joint(v, "joint-ground")[1]
    t = {k: (mh.joint(v, c) - [0, ground, 0]) * mh.SCALE for k, c in TIPS.items()}
    for s in "lr":
        t["toe_" + s] = (mh.joint(v, "joint-%s-toe-2-4" % s) - [0, ground, 0]) * mh.SCALE
    return t
