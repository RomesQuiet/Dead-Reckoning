"""Every sound in assets/audio/made, worked out from recipes (our own work, nothing recorded: 2026-12-26).
Wood, iron and stone ring in modes that die away; water is bubbles and hiss; air is shaped noise; a crowd is a dozen
mumbling throats too far off to understand. Loops are built in a circle, so they have no seam.
Run with Blender's own Python (numpy) and Blender's sound library for the .ogg files:
    blender -b -P tools/sound/make_sounds.py -- [out folder] [name part ...]
"""
import sys, os, zlib
import numpy as np

SR = 44100
rng = np.random.default_rng(1)


# ---------------------------------------------------------------- tools

def secs(s): return int(s * SR)
def t_(s): return np.arange(secs(s)) / SR
def noise(s): return rng.standard_normal(secs(s))
def norm(x, peak=0.9): return x * (peak / max(1e-9, np.abs(x).max()))
def soft(x, drive=1.0): return np.tanh(x * drive) / np.tanh(drive)


def band(x, lo, hi, slope=0.25):
    """Keeps lo..hi Hz, with edges `slope` octaves soft (goes round in a circle: a loop stays a loop)."""
    f = np.fft.rfftfreq(len(x), 1 / SR) + 1e-6
    g = 1 / (1 + (lo / f) ** (2 / slope)) if lo > 0 else np.ones_like(f)
    if hi < SR / 2: g = g / (1 + (f / hi) ** (2 / slope))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def tilt(x, db_per_octave, at=1000.0):
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 20.0)
    return np.fft.irfft(np.fft.rfft(x) * (f / at) ** (db_per_octave / 6.02), len(x))


def env(s, attack, decay, power=1.0):
    """Up in `attack` s, down to 1/e in `decay` s."""
    t = t_(s)
    return np.minimum(t / max(attack, 1e-4), 1.0) ** power * np.exp(-np.maximum(t - attack, 0) / decay)


def put(into, x, at, gain=1.0):
    i = secs(at)
    if i >= len(into): return
    n = min(len(x), len(into) - i)
    into[i:i + n] += x[:n] * gain


def ring(x, at_loop, s, gain=1.0):
    """put(), round the end of a loop."""
    idx = (np.arange(len(x)) + secs(at_loop)) % len(s)
    np.add.at(s, idx, x * gain)


def modes(s, freqs, decays, amps, detune=0.0):
    t = t_(s)
    out = np.zeros(len(t))
    for f, d, a in zip(freqs, decays, amps):
        f = f * (1 + rng.uniform(-detune, detune))
        if f < SR * 0.45: out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / d)
    return out


def click(ms, lo, hi):
    s = 0.03 + ms / 1000 * 6
    return norm(band(noise(s) * env(s, 0.0003, ms / 1000), lo, hi))


def bubble(f, d=0.03, rise=0.35):
    t = t_(d * 6)
    return np.sin(2 * np.pi * f * (t + rise * t * t / (d * 6) * 0.5)) * np.exp(-t / d) * np.minimum(t / 0.002, 1)


def grit(s, per_second, lo, hi, env_=None):
    """Grains: gravel, leaves, sparks."""
    n = secs(s)
    x = np.zeros(n)
    k = rng.poisson(per_second * s)
    at = rng.integers(0, n, k)
    if env_ is not None: keep = rng.random(k) < env_[at] / env_.max(); at = at[keep]
    x[at] = rng.exponential(1.0, len(at)) * rng.choice([-1, 1], len(at))
    return band(x, lo, hi)


def room(x, seconds, wet, lo=150, hi=4000):
    """The answer of the place round it."""
    n = len(x) + secs(seconds)
    t = t_(seconds)
    ir = band(rng.standard_normal(len(t)) * np.exp(-t / (seconds / 5)) * np.minimum(t / 0.012, 1), lo, hi)
    ir /= np.sqrt((ir ** 2).sum())
    size = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:n]
    y[:len(x)] += x / max(wet, 1e-6)
    return y * wet


def paint(seconds, shape, hop=1024, win=4096):
    """A seamless loop from a picture: shape(time 0..1, frequencies) -> loudness of each frequency."""
    frames = max(4, int(round(seconds * SR / hop)))
    n = frames * hop
    out = np.zeros(n)
    f = np.fft.rfftfreq(win, 1 / SR) + 1e-6
    w = np.hanning(win)
    for k in range(frames):
        mag = shape(k / frames, f)
        spec = mag * np.exp(2j * np.pi * rng.random(len(f)))
        out[(np.arange(win) + k * hop) % n] += np.fft.irfft(spec, win) * w
    return out


class Drift:
    """A slow random movement 0..1 that comes back to where it began."""
    def __init__(self, waves):
        self.a = [(k, rng.uniform(0, 6.28), rng.uniform(0.5, 1) / k ** 0.5) for k in range(1, waves + 1)]
        g = [self.raw(i / 400) for i in range(400)]
        self.lo, self.hi = min(g), max(g)
    def raw(self, t): return sum(a * np.sin(2 * np.pi * k * t + p) for k, p, a in self.a)
    def __call__(self, t): return (self.raw(t) - self.lo) / (self.hi - self.lo)


def hump(f, mid, octaves): return np.exp(-(np.log2(f / mid) / octaves) ** 2)


# ---------------------------------------------------------------- steps

def step(kind):
    s = 0.5 if kind != "water" else 0.8
    out = np.zeros(secs(s))
    for at, g in [(0.0, 1.0), (rng.uniform(0.07, 0.11), rng.uniform(0.35, 0.6))]:  # heel, then the ball of the foot
        n = s - at
        low = np.sin(2 * np.pi * np.cumsum(60 + 70 * np.exp(-t_(n) / 0.02)) / SR) * env(n, 0.002, 0.03)
        if kind == "dirt":
            x = 0.8 * low + 0.7 * norm(band(noise(n), 120, 1100)) * env(n, 0.004, 0.045) + 0.35 * norm(grit(n, 500, 1200, 5000, env(n, 0.01, 0.05)))
        elif kind == "grass":
            e = env(n, 0.018, 0.07)
            x = 0.35 * low + 0.45 * norm(band(noise(n), 900, 6500)) * e + 0.6 * norm(grit(n, 900, 1500, 8000, e)) + 0.3 * norm(band(noise(n), 150, 700)) * env(n, 0.005, 0.04)
        elif kind == "sand":
            e = env(n, 0.03, 0.08, 0.7)
            x = 0.4 * low + 0.7 * norm(band(noise(n), 350, 4200)) * e + 0.3 * norm(grit(n, 2500, 2500, 9000, e))
        elif kind == "stone":
            x = 0.55 * low
            c = np.zeros(secs(n)); put(c, click(2.5, 600, 5200), 0.0); put(c, click(4, 300, 1800), 0.001, 0.8)
            x = x + 0.8 * c + 0.18 * modes(n, [820, 1370, 2240, 3100], [0.012, 0.01, 0.007, 0.005], [1, .8, .6, .4], 0.1) + 0.12 * norm(grit(n, 350, 2500, 9000, env(n, 0.01, 0.05)))
        elif kind == "wood":
            c = np.zeros(secs(n)); put(c, click(3, 250, 2600), 0.0)
            x = 0.5 * low + 0.45 * c + 0.55 * modes(n, [92, 168, 274, 431, 690, 1100], [0.06, 0.05, 0.04, 0.025, 0.015, 0.008], [1, .9, .7, .45, .25, .12], 0.08)
        else:  # water
            e = env(n, 0.012, 0.11)
            x = 0.25 * low + 0.6 * norm(band(noise(n), 450, 6000)) * e
            for _ in range(rng.integers(8, 16)): put(x, bubble(rng.uniform(380, 1900), rng.uniform(0.01, 0.035)), rng.uniform(0.02, 0.35), rng.uniform(0.05, 0.22))
        put(out, x, at, g)
    return out


# ---------------------------------------------------------------- blows

def whoosh(length, lo, hi, body=0.5):
    s = length * 1.6
    t = t_(s)
    out = np.zeros(len(t))
    for k in range(10):
        u = k / 9
        f = lo * (hi / lo) ** u
        mid = length * (0.35 + 0.42 * u * (1 if k % 2 else 0.8))
        out += band(noise(s), f * 0.75, f * 1.35) * np.exp(-((t - mid) / (length * 0.17)) ** 2) * (1 - 0.45 * u)
    return out + body * band(noise(s), 90, 350) * np.exp(-((t - length * 0.5) / (length * 0.2)) ** 2)


def clang(size, long, bright=1.0):
    n = 16
    f = np.sort(rng.uniform(1.0, 9.0, n)) * 760 / size
    f[0] = 760 / size
    d = long * (1.2 / (1 + 0.22 * np.arange(n))) * rng.uniform(0.6, 1.2, n)
    a = rng.uniform(0.35, 1, n) / (1 + 0.10 * np.arange(n) / bright)
    x = modes(long * 4, np.concatenate([f, f * 1.004]), np.concatenate([d, d]), np.concatenate([a, a * 0.6]))
    put(x, click(2, 1500, 12000), 0, 3.0)
    put(x, click(9, 2500, 9000), 0.002, 1.2)
    return x


def punch(weight):
    s = 0.45
    t = t_(s)
    low = np.sin(2 * np.pi * np.cumsum((52 + 120 * np.exp(-t / 0.022)) / weight ** 0.3) / SR) * env(s, 0.001, 0.06 * weight)
    slap = norm(band(noise(s), 380, 2600)) * env(s, 0.0008, 0.014) + 0.5 * norm(band(noise(s), 150, 700)) * env(s, 0.002, 0.04)
    return soft(low + 0.55 * slap + 0.12 * norm(band(noise(s), 1500, 6000)) * env(s, 0.004, 0.05), 1.6)


def cut():
    s = 0.5
    x = 0.6 * punch(0.7)
    x = np.pad(x, (0, secs(s) - len(x)))
    e = env(s, 0.004, 0.05)
    return x + 0.6 * norm(band(noise(s), 900, 7000)) * e + 0.5 * norm(grit(s, 700, 500, 3500, e))


def shot(size):
    """Powder: a crack, a push of air, a tail. size 1 = pistol, 6 = ship's gun."""
    s = 0.9 + 0.5 * size
    t = t_(s)
    crack = norm(tilt(noise(s), -2.5)) * env(s, 0.0004, 0.012 * size ** 0.7)
    push = np.sin(2 * np.pi * np.cumsum(30 + 130 / size ** 0.55 * np.exp(-t / (0.03 * size))) / SR) * env(s, 0.002, 0.05 * size ** 0.85)
    roar = norm(band(noise(s), 40, 1400 / size ** 0.35)) * env(s, 0.004 * size, 0.07 * size)
    x = soft(1.0 * crack + 0.95 * push + 0.6 * roar, 2.2)
    return room(x, 1.2 + 0.4 * size, 0.55, 60, 3200 / size ** 0.3)


def far_shot():
    x = np.pad(shot(6), (0, secs(1)))
    x[-secs(2.5):] *= np.linspace(1, 0, secs(2.5)) ** 2
    x = band(x, 28, 330)
    return room(x, 3.5, 0.8, 30, 420)


def splinter(big):
    s = 1.1 + 0.5 * big
    out = np.zeros(secs(s))
    put(out, punch(1.8), 0, 1.0)
    for k in range(int(7 + 9 * big)):
        at = rng.exponential(0.12 + 0.08 * big)
        size = rng.uniform(0.7, 2.2)
        x = modes(0.35, np.array([180, 330, 520, 840, 1500]) * size, [0.05, 0.04, 0.03, 0.02, 0.01], [1, .8, .6, .5, .3], 0.12)
        put(x, click(rng.uniform(1, 5), 900, 7000), 0, 1.5)
        put(out, x, at, rng.uniform(0.15, 0.6) * np.exp(-at * 1.5))
    out += 0.5 * norm(grit(s, 260, 700, 6000, env(s, 0.005, 0.25)))
    return room(soft(norm(out), 1.8), 0.7, 0.6)


def splash(power):
    s = 0.8 + 1.4 * power
    t = t_(s)
    out = 0.9 * norm(band(noise(s), 250, 7000 - 3000 * power)) * env(s, 0.006 + 0.02 * power, 0.10 + 0.22 * power)
    out += 0.8 * power * np.sin(2 * np.pi * np.cumsum(45 + 60 * np.exp(-t / 0.05)) / SR) * env(s, 0.004, 0.10)
    e = env(s, 0.10, 0.25 + 0.3 * power)
    out += 0.5 * norm(grit(s, 500, 1200, 8000, e))  # the drops coming down again
    for _ in range(int(20 + 50 * power)):
        at = rng.uniform(0.04, s * 0.7)
        put(out, bubble(rng.uniform(250, 1700) / (1 + power * 0.5), rng.uniform(0.012, 0.05)), at, rng.uniform(0.05, 0.25) * np.exp(-at / (0.3 + 0.4 * power)))
    return out


def fall():
    out = np.zeros(secs(0.9))
    put(out, punch(1.7), 0, 1.0); put(out, punch(1.1), rng.uniform(0.09, 0.16), 0.55); put(out, punch(0.8), rng.uniform(0.24, 0.34), 0.25)
    e = env(0.9, 0.02, 0.16)
    return band(out, 30, 2200) + 0.25 * norm(band(noise(0.9), 500, 4000)) * e + 0.15 * norm(grit(0.9, 500, 1000, 6000, e))


# ---------------------------------------------------------------- wood, iron, doors, ships

def creak(s, low, slow):
    """Wood that sticks and slips."""
    n = secs(s)
    d = Drift(5)
    rate = np.array([slow * (0.4 + 1.9 * d(i / 200)) for i in range(200)])
    rate = np.interp(np.arange(n) / n, np.arange(200) / 200, rate)
    ph = np.cumsum(rate) / SR
    hits = np.flatnonzero(np.diff(np.floor(ph)) > 0)
    x = np.zeros(n)
    x[hits] = rng.uniform(0.5, 1.0, len(hits))
    body = modes(0.25, np.array([1, 1.83, 2.71, 4.2, 6.1]) * low, [0.03, 0.022, 0.016, 0.01, 0.006], [1, .9, .7, .5, .3], 0.05)
    size = 1 << (n + len(body)).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(body, size), size)[:n]
    e = np.sin(np.pi * np.clip(np.arange(n) / n, 0, 1)) ** 0.7
    return y * e + 0.03 * norm(band(noise(s), 300, 3000)) * e * np.abs(y).max()


def door(opening):
    s = 1.1 if opening else 0.9
    out = np.zeros(secs(s))
    latch = click(2, 1500, 7000)
    if opening:
        put(out, latch, 0.0, 0.5); put(out, norm(creak(0.7, rng.uniform(420, 620), rng.uniform(30, 55))), 0.08, 0.45)
    else:
        put(out, norm(creak(0.4, rng.uniform(400, 560), 40)), 0.0, 0.25)
        thud = modes(0.4, [78, 142, 233, 361, 540], [0.09, 0.07, 0.05, 0.03, 0.02], [1, .9, .7, .4, .2], 0.08)
        put(thud, click(4, 200, 2000), 0, 1.2)
        put(out, norm(thud), 0.42, 0.9); put(out, latch, 0.45, 0.5)
    return room(out, 0.4, 0.6)


def hammer(iron):
    if iron:
        x = clang(0.62, 0.42, 1.5)
        return room(norm(x) + np.pad(0.5 * punch(0.6), (0, len(x) - secs(0.45))), 0.8, 0.5, 400, 7000)
    x = modes(0.5, [210, 395, 610, 980, 1650], [0.05, 0.035, 0.025, 0.015, 0.008], [1, 1, .8, .5, .3], 0.12)
    put(x, click(2, 700, 6000), 0, 1.8)
    return room(norm(x), 0.6, 0.5, 200, 4000)


def saw():
    out = np.zeros(secs(3.2))
    for k in range(4):
        L = rng.uniform(0.55, 0.68)
        t = t_(L)
        teeth = 0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(70, 95) * t * (1 + 0.15 * np.sin(np.pi * t / L)))
        x = (norm(band(noise(L), 700, 5200)) + 0.6 * norm(band(noise(L), 220, 600))) * teeth * np.sin(np.pi * t / L) ** 0.6
        put(out, x, 0.05 + 0.77 * k, 0.6 if k % 2 else 1.0)
    return room(out, 0.4, 0.6)


def bell():
    f = rng.uniform(0.98, 1.02) * 392
    parts = [0.5, 1, 1.19, 1.5, 2, 2.51, 2.66, 3.01, 4.02, 5.2]
    x = modes(7.0, np.array(parts) * f, [4.5, 3.6, 2.6, 2.0, 1.9, 1.2, 1.0, 0.8, 0.55, 0.35], [.7, 1, .8, .45, .8, .35, .3, .3, .2, .15])
    x += modes(7.0, np.array(parts) * f * 1.0021, [4.0, 3.2, 2.4, 1.8, 1.7, 1.1, 0.9, 0.7, 0.5, 0.3], [.4, .6, .5, .3, .5, .2, .2, .2, .1, .1])
    put(x, click(5, 600, 6000), 0, 1.5)
    x[-secs(3):] *= np.linspace(1, 0, secs(3)) ** 2
    return room(x, 2.0, 0.5, 150, 3000)


def coins():
    out = np.zeros(secs(0.9))
    for _ in range(rng.integers(4, 7)):
        f = rng.uniform(3000, 5200)
        put(out, modes(0.35, [f, f * 1.47, f * 2.09, f * 2.56], [0.09, 0.07, 0.04, 0.03], [1, .7, .5, .3]), rng.uniform(0, 0.32), rng.uniform(0.3, 1))
    return out + 0.15 * np.pad(click(6, 2000, 9000), (0, secs(0.9)))[:secs(0.9)]


def draw():
    s = 0.7
    t = t_(s)
    x = norm(band(noise(s), 2600, 9500)) * np.exp(-((t - 0.17) / 0.10) ** 2) * (0.7 + 0.3 * np.sin(2 * np.pi * 140 * t))
    y = clang(0.45, 0.16, 1.4)[:secs(s)]
    out = 0.6 * x
    put(out, norm(y), 0.24, 0.35)
    return out


def flap(hard):
    s = 0.6
    out = np.zeros(secs(s))
    for k in range(rng.integers(1, 4)):
        L = 0.3
        x = norm(band(noise(L), 70, 900 + 1200 * hard)) * env(L, 0.004, 0.035) + 0.5 * hard * np.pad(click(3, 700, 5000), (0, secs(L)))[:secs(L)]
        put(out, x, k * rng.uniform(0.09, 0.15), rng.uniform(0.5, 1))
    return out


def thunder():
    s = 7.0
    t = t_(s)
    e = np.zeros(len(t))
    for _ in range(9):
        a = rng.uniform(0, 3.5)
        e += rng.uniform(0.3, 1) * np.where(t > a, np.exp(-(t - a) / rng.uniform(0.3, 1.1)), 0) * np.clip((t - a) / 0.05, 0, 1)
    return room(band(noise(s), 24, 240) * e + 0.12 * band(noise(s), 200, 900) * e ** 2 * 0.5, 2.5, 0.6, 25, 400)


def heart():
    out = np.zeros(secs(0.8))
    for at, g in [(0.02, 1.0), (0.24, 0.7)]:
        put(out, np.sin(2 * np.pi * np.cumsum(38 + 34 * np.exp(-t_(0.3) / 0.03)) / SR) * env(0.3, 0.008, 0.055), at, g)
    return out


def whistle():
    s = 1.3
    t = t_(s)
    f = 1500 * np.exp(-t * 0.55)
    x = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.01 * np.sin(2 * np.pi * 23 * t))) / SR)
    return (0.35 * x + 0.65 * norm(band(noise(s), 500, 1900))) * np.sin(np.pi * np.clip(t / s, 0, 1)) ** 1.5


def fingers():
    """Two notes through the teeth: come here."""
    s = 0.62
    t = t_(s)
    f = np.where(t < 0.2, 1900 + 1100 * t, 2650 - 900 * (t - 0.2)) * (1 + 0.004 * np.sin(2 * np.pi * 31 * t))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.12 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    env = np.clip(t / 0.03, 0, 1) * np.clip((s - t) / 0.12, 0, 1) * (1 - 0.75 * np.exp(-((t - 0.2) / 0.025) ** 2))
    return room((x + 0.35 * norm(band(noise(s), 1500, 5200))) * env, 0.5, 0.2, 600, 5000)


# ---------------------------------------------------------------- animals

def chirp(kind):
    """Birds: a few notes that slide, each kind its own song."""
    out = np.zeros(secs(2.2))
    def note(f0, f1, L, trill=0.0, rate=0.0):
        t = t_(L)
        f = f0 + (f1 - f0) * (t / L) + trill * np.sin(2 * np.pi * rate * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        return (np.sin(ph) + 0.18 * np.sin(2 * ph)) * np.sin(np.pi * t / L) ** 0.8
    at = 0.05
    base = rng.uniform(0.92, 1.08)
    if kind == 0:  # a sparrow: short chips
        for _ in range(rng.integers(3, 7)):
            put(out, note(4300 * base, 3300 * base, 0.07, 350, 60), at, rng.uniform(0.6, 1)); at += rng.uniform(0.14, 0.32)
    elif kind == 1:  # two falling whistles and a trill
        put(out, note(5200 * base, 4300 * base, 0.22), at); put(out, note(4600 * base, 3800 * base, 0.24), at + 0.32); put(out, note(4100 * base, 4100 * base, 0.6, 420, 26), at + 0.68, 0.7)
    elif kind == 2:  # a blackbird: low, round, unhurried
        for _ in range(rng.integers(3, 5)):
            a = rng.uniform(1700, 2700) * base
            put(out, note(a, a * rng.uniform(0.8, 1.3), rng.uniform(0.14, 0.3), 60, 9), at, rng.uniform(0.7, 1)); at += rng.uniform(0.26, 0.42)
        put(out, note(5200, 6400, 0.12, 700, 45), at, 0.3)
    else:  # a finch: a run downhill
        for k in range(rng.integers(7, 11)):
            put(out, note((5600 - 260 * k) * base, (4900 - 260 * k) * base, 0.06), at, 0.5 + 0.05 * k); at += 0.095
    return room(out, 0.9, 0.45, 1200, 8000)


def owl():
    out = np.zeros(secs(2.6))
    for at, L, g in [(0.1, 0.26, 0.6), (0.62, 0.16, 0.5), (0.86, 0.85, 1.0)]:
        t = t_(L)
        f = 372 * (1 + 0.035 * np.sin(np.pi * t / L)) + 3 * np.sin(2 * np.pi * 5.5 * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        put(out, (np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.05 * band(rng.standard_normal(len(t)), 300, 900)) * np.sin(np.pi * t / L) ** 0.6, at, g)
    return room(out, 1.8, 0.5, 200, 1500)


# ---------------------------------------------------------------- loops

def wind(high):
    a, b, c = Drift(9), Drift(13), Drift(7)
    def shape(t, f):
        g = 0.25 + 0.75 * a(t)
        if not high: return g * (hump(f, 170 + 160 * a(t), 1.5) + 0.25 * hump(f, 700, 1.2) * b(t)) / f ** 0.35
        w = 420 + 380 * b(t)  # what whistles round corners and rigging
        return g * (hump(f, 260, 1.4) / f ** 0.35 * 2 + 0.9 * (hump(f, w, 0.10) + 0.55 * hump(f, w * 1.52 + 60 * c(t), 0.08)) * c(t) / 12 + 0.12 * hump(f, 2600, 1.0) / f ** 0.2)
    return paint(20, shape)


def surf():
    waves = [(0.02, 1.0), (0.23, 0.7), (0.46, 0.95), (0.71, 0.8)]
    def shape(t, f):
        m = 0.05 * hump(f, 300, 2)
        for at, g in waves:
            d = ((t - at) % 1.0) * 26.0  # seconds since this wave began to rise
            if d < 11:
                up = np.clip(d / 2.6, 0, 1) ** 2
                body = up * np.exp(-max(d - 2.6, 0) / 1.0)
                wash = np.clip((d - 2.4) / 0.8, 0, 1) * np.exp(-max(d - 3.2, 0) / 2.3)
                m = m + g * (1.2 * body * hump(f, 130 + 230 * up, 1.6) + 0.55 * wash * hump(f, 2300 - 1100 * min(d / 9, 1), 1.7))
        return m
    x = paint(26, shape)
    for _ in range(500): ring(bubble(rng.uniform(600, 3200), rng.uniform(0.005, 0.02)), rng.uniform(0, 26), x, rng.uniform(0.002, 0.012) * np.abs(x).max())
    return x


def river(strong):
    a, b = Drift(11), Drift(17)
    def shape(t, f):
        if strong: return (0.8 + 0.2 * a(t)) * (hump(f, 260, 2.2) + 0.55 * hump(f, 2400, 1.8)) / f ** 0.2
        return (0.65 + 0.35 * a(t)) * (0.6 * hump(f, 420 + 140 * b(t), 1.1) + 0.4 * hump(f, 1900, 1.3))
    x = norm(paint(14, shape), 0.5)
    for _ in range(300 if strong else 1500):
        ring(bubble(np.exp(rng.uniform(np.log(260), np.log(1900))), rng.uniform(0.012, 0.05)), rng.uniform(0, 14), x, rng.exponential(0.05))
    return x


def rush():  # water along a hull
    a, b = Drift(15), Drift(9)
    x = norm(paint(14, lambda t, f: (0.45 + 0.55 * a(t)) * (hump(f, 210, 1.4) + 0.5 * hump(f, 1300 + 500 * b(t), 1.5))), 0.7)
    for _ in range(420): ring(bubble(rng.uniform(180, 900), rng.uniform(0.02, 0.06)), rng.uniform(0, 14), x, rng.exponential(0.05))
    return x


def roof_rain():
    x = 0.25 * norm(paint(12, lambda t, f: hump(f, 900, 1.6)))
    drop = [norm(modes(0.12, np.array([240, 430, 700, 1150]) * k, [0.018, 0.013, 0.009, 0.005], [1, .8, .6, .4])) for k in np.linspace(0.7, 1.8, 24)]
    for _ in range(4200): ring(drop[rng.integers(24)], rng.uniform(0, 12), x, rng.exponential(0.035))
    return x


def fire():
    a = Drift(21)
    x = 0.4 * norm(paint(12, lambda t, f: (0.5 + 0.5 * a(t)) * (hump(f, 110, 1.3) + 0.10 * hump(f, 1500, 1.3))))
    for _ in range(150):
        L = rng.uniform(0.6, 4)
        ring(click(L, rng.uniform(500, 1600), rng.uniform(3000, 9000)), rng.uniform(0, 12), x, min(rng.exponential(0.16), 0.9))
    return x


def under():
    a = Drift(6)
    x = norm(paint(16, lambda t, f: (0.6 + 0.4 * a(t)) * hump(f, 95, 1.3)), 0.8)
    for _ in range(26):
        at = rng.uniform(0, 16)
        for k in range(rng.integers(2, 9)): ring(bubble(rng.uniform(180, 520), rng.uniform(0.03, 0.08), 0.8), (at + k * rng.uniform(0.03, 0.09)) % 16, x, rng.uniform(0.03, 0.14))
    return x


VOWELS = [(730, 1090, 2440), (530, 1840, 2480), (390, 1990, 2550), (570, 840, 2410), (440, 1020, 2240), (300, 870, 2240), (270, 2290, 3010), (640, 1190, 2390)]


def murmur():
    """A street full of people, none of whom you can understand."""
    L = 18.0
    n = secs(L)
    out = np.zeros(n)
    for v in range(15):
        man = rng.random() < 0.6
        f0 = rng.uniform(88, 135) if man else rng.uniform(170, 235)
        k = 1.0 if man else 1.16
        voice = np.zeros(n)
        at = rng.uniform(0, L)
        end = at + L * 0.96
        while at < end:
            for w in range(rng.integers(3, 11)):  # one breath's worth of syllables
                d = rng.uniform(0.09, 0.24)
                t = t_(d)
                f = f0 * (1.12 - 0.02 * w + 0.10 * rng.uniform(-1, 1)) * (1 + 0.05 * np.sin(np.pi * t / d))
                src = (np.cumsum(f) / SR % 1.0) * 2 - 1
                src = src - np.convolve(src, np.ones(9) / 9, "same") * 0.2 + 0.08 * rng.standard_normal(len(t))
                y = np.zeros(len(t))
                for fr, a in zip(VOWELS[rng.integers(len(VOWELS))], (1.0, 0.5, 0.16)): y += a * band(src, fr * k * 0.86, fr * k * 1.16)
                ring(y * np.sin(np.pi * t / d) ** 0.6, at % L, voice, rng.uniform(0.5, 1.0))
                at += d * rng.uniform(0.9, 1.25)
            at += rng.uniform(0.4, 2.6)
        out += norm(voice) * rng.uniform(0.25, 1.0)
    f = np.fft.rfftfreq(n, 1 / SR) + 1e-6
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t / 0.16)
    wet = np.fft.irfft(np.fft.rfft(out) * np.fft.rfft(ir), n)  # (round the circle, like everything in a loop)
    return band(norm(out) * 0.45 + norm(wet) * 0.8, 160, 2300)


# ---------------------------------------------------------------- the list: name -> [recipe, how many, loop?]

LIST = {
    **{"step_" + k: [lambda k=k: step(k), 5, False] for k in ["dirt", "grass", "sand", "stone", "wood", "water"]},
    "swing": [lambda: whoosh(rng.uniform(0.20, 0.27), 420, 3600, 0.3), 4, False], "swing_heavy": [lambda: whoosh(rng.uniform(0.36, 0.46), 220, 2100, 0.9), 3, False],
    "punch": [lambda: punch(rng.uniform(0.85, 1.15)), 4, False], "punch_heavy": [lambda: punch(rng.uniform(1.7, 2.1)), 3, False],
    "cut": [cut, 3, False], "clang": [lambda: clang(rng.uniform(0.85, 1.2), 0.22), 4, False], "parry": [lambda: clang(rng.uniform(0.6, 0.72), 0.55, 1.6), 3, False],
    "guard": [lambda: 0.8 * punch(0.9) + 0.4 * norm(hammer(False))[:secs(0.45)], 3, False], "draw": [draw, 2, False], "fall": [fall, 3, False],
    "pistol": [lambda: shot(1.0), 3, False], "cannon": [lambda: shot(6.0), 3, False], "cannon_far": [far_shot, 3, False], "ball": [whistle, 2, False],
    "splinter": [lambda: splinter(0.3), 3, False], "crash": [lambda: splinter(1.3), 3, False],
    "splash": [lambda: splash(0.25), 4, False], "splash_big": [lambda: splash(1.0), 3, False],
    "creak": [lambda: creak(rng.uniform(1.0, 2.0), rng.uniform(150, 260), rng.uniform(14, 30)), 6, False], "flap": [lambda: flap(0.4), 4, False], "sail": [lambda: flap(1.0), 3, False],
    "door_open": [lambda: door(True), 3, False], "door_close": [lambda: door(False), 3, False],
    "hammer_iron": [lambda: hammer(True), 4, False], "hammer_wood": [lambda: hammer(False), 4, False], "saw": [saw, 2, False], "bell": [bell, 1, False], "whistle": [fingers, 2, False],
    "glint": [lambda: modes(0.3, [2350, 3520, 5180], [0.09, 0.06, 0.035], [1.0, 0.55, 0.3], 0.02), 2, False],  # (the warning light of a blow)
    "coins": [coins, 3, False], "thunder": [thunder, 3, False], "heart": [heart, 1, False],
    **{"bird%d" % k: [lambda k=k: chirp(k), 3, False] for k in range(4)}, "owl": [owl, 2, False],
    "wind_low": [lambda: wind(False), 1, True], "wind_high": [lambda: wind(True), 1, True], "surf": [surf, 1, True], "river": [lambda: river(False), 1, True],
    "waterfall": [lambda: river(True), 1, True], "rush": [rush, 1, True], "roof_rain": [roof_rain, 1, True], "fire": [fire, 1, True], "under": [under, 1, True], "murmur": [murmur, 1, True],
}


def main():
    global rng
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = args[0] if args else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "made")
    os.makedirs(out, exist_ok=True)
    import aud
    for name, (make, many, loop) in LIST.items():
        if len(args) > 1 and not any(a in name for a in args[1:]): continue
        for k in range(many):
            rng = np.random.default_rng(zlib.crc32(("%s/%d" % (name, k)).encode()))  # (each sound by itself: adding one leaves the others as they are)
            x = make()
            x = x - x.mean()
            if not loop:  # cut the silence behind it, end softly
                loud = np.flatnonzero(np.abs(x) > np.abs(x).max() * 0.003)
                x = x[:min(len(x), loud[-1] + secs(0.02))]
                n = max(secs(0.03), len(x) // 6)
                x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
            x = norm(x, 0.9)
            path = os.path.join(out, "%s_%d.ogg" % (name, k + 1) if many > 1 else name + ".ogg")
            aud.Sound.buffer(x.astype(np.float32).reshape(-1, 1), SR).write(path, SR, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 128000)
        print("made", name, many, "%.1f s" % (len(x) / SR), flush=True)


main()
