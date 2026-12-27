// The water near the player as a real simulated surface (developer, 2026-12-12: "real fluid physics, with the
// interaction of the player, NPCs and waves"). A height field on a square of cells that follows the player: every cell
// holds how far the water there stands above or below its resting level, and the wave equation moves it each step, so
// a push anywhere spreads out as rings, bounces off the shore and off anything solid, and dies away. Bodies in the water
// push it (Poke); rain drops hit it; a river carries its ripples downstream and sheds swirls behind rocks.
//
// Storage is a ring buffer in WORLD cells (cell (wx, wz) lives at [wx mod N, wz mod N]), so following the player never
// copies anything: only the row or column that comes into view is cleared and asked about (Wanted -> SetCells).
// Each cell also knows its resting LEVEL (sea, lake or river surface; NaN = dry land), the DEPTH of water under it and
// the FLOW of a river through it. Cells at very different levels (a waterfall's lip and pool) don't touch.
// Pure: no Godot types. The bridge (src/bridge/RipplesBridge.cs) turns it into a texture every frame.

using System;
using System.Collections.Generic;
using System.Threading.Tasks;

namespace Sim
{
    public sealed class RippleField
    {
        public readonly int N;
        public readonly float Cell;
        public float Speed = 1.9f;        // m/s ripples travel (a 1-2 m gravity ripple); slower where the water is shallow
        public float Shelter = 1f;        // how much of the swell the land lets through here (Waves.lee)
        public float Damping = 0.55f;     // per second: how fast the rings fade
        public const float StepTime = 1f / 60f;
        const int Edge = 10;              // cells at the window's edge where waves are soaked up (no false echo)
        const float LevelGap = 0.35f;     // neighbours whose resting levels differ more than this are not joined

        float[] _h, _prev; readonly float[] _level, _depth, _fx, _fz, _foam, _adv;
        readonly bool[] _known;
        readonly bool[] _solid;           // something stands in the water here: a rock, a post of a pier, a wall
        /// <summary>The swell that runs through (src/sim/waves.gd): 4 x (kx, kz, amplitude, phase). This field holds only
        /// what the swell does to things: where it meets a rock, a quay, a post, the water that cannot go on is thrown
        /// back (2026-12-26, developer: "the water doesn't react to the world").</summary>
        public float[] Swell => Shore.Waves;  // (kx, kz, amplitude, phase) of the sea's waves for this step
        int _cursor;
        int _cx, _cz;                     // world cell at the window's middle
        bool _placed;
        public readonly Shore Shore;      // the swell over a shallow floor, at half this resolution
        float _time;
        double _accum;
        readonly Queue<int> _wanted = new Queue<int>();  // storage indices waiting for their level/depth
        uint _rng = 2463534242u;

        public RippleField(int n, float cell)
        {
            N = Math.Max(16, n) / 2 * 2;
            Cell = cell;
            Shore = new Shore(N / 2, cell * 2f);
            int c = N * N;
            _h = new float[c]; _prev = new float[c]; _level = new float[c]; _depth = new float[c];
            _fx = new float[c]; _fz = new float[c]; _adv = new float[c]; _foam = new float[c]; _known = new bool[c]; _solid = new bool[c];
            for (int i = 0; i < c; i++) { _level[i] = float.NaN; }
        }

        public int CenterX => _cx;
        public int CenterZ => _cz;
        public int WaitingCells => _wanted.Count;
        public bool DepthDirty = true;  // a cell's depth changed since the last ExportHalf(withDepth)

        static int Mod(int a, int n) { int m = a % n; return m < 0 ? m + n : m; }
        int Index(int wx, int wz) => Mod(wz, N) * N + Mod(wx, N);
        public int CellOf(float x) => (int)Math.Floor(x / Cell);

        /// <summary>World cell (wx, wz) of storage index i, for the window centred where it is now.</summary>
        public void WorldOf(int i, out int wx, out int wz)
        {
            int sx = i % N, sz = i / N;
            int x0 = _cx - N / 2, z0 = _cz - N / 2;
            wx = x0 + Mod(sx - x0, N);
            wz = z0 + Mod(sz - z0, N);
        }

        /// <summary>Follow (x, z): cells that leave the window are wiped and the new ones queued to be asked about.</summary>
        public void Recenter(float x, float z)
        {
            int cx = CellOf(x), cz = CellOf(z);
            if (_placed && cx == _cx && cz == _cz)
                return;
            if (!_placed || Math.Abs(cx - _cx) >= N || Math.Abs(cz - _cz) >= N)
            {
                _cx = cx; _cz = cz; _placed = true;
                _wanted.Clear();
                // Nearest first, so the water round the player is right at once.
                var order = new List<(int d, int i)>(N * N);
                for (int i = 0; i < N * N; i++)
                {
                    Wipe(i);
                    WorldOf(i, out int wx, out int wz);
                    order.Add((Math.Max(Math.Abs(wx - cx), Math.Abs(wz - cz)), i));
                }
                order.Sort((a, b) => a.d.CompareTo(b.d));
                foreach (var o in order) _wanted.Enqueue(o.i);
                return;
            }
            int ox0 = _cx - N / 2, oz0 = _cz - N / 2;
            int nx0 = cx - N / 2, nz0 = cz - N / 2;
            _cx = cx; _cz = cz;
            for (int wz = nz0; wz < nz0 + N; wz++)
                for (int wx = nx0; wx < nx0 + N; wx++)
                {
                    bool was = wx >= ox0 && wx < ox0 + N && wz >= oz0 && wz < oz0 + N;
                    if (was) continue;
                    int i = Index(wx, wz);
                    Wipe(i);
                    _wanted.Enqueue(i);
                }
        }

        void Wipe(int i)
        {
            if (_known[i] && !float.IsNaN(_level[i])) Wet--;
            _h[i] = 0; _prev[i] = 0; _foam[i] = 0; _fx[i] = 0; _fz[i] = 0; _depth[i] = 30f;
            _level[i] = float.NaN; _known[i] = false; _solid[i] = false; DepthDirty = true;
            if (Whole(i)) Shore.Forget(Half(i));
        }

        bool Whole(int i) => (i % N) % 2 == 0 && (i / N) % 2 == 0;  // (one of the four cells in a shore cell speaks for it)
        int Half(int i) => (i / N / 2) * (N / 2) + (i % N) / 2;

        bool Dry(int i) => _known[i] && (_solid[i] || float.IsNaN(_level[i]));

        /// <summary>Cells with water in them. 0 (and none waiting) = you are inland: there is nothing to work out.</summary>
        public int Wet { get; private set; }

        /// <summary>Something stands in the water at (x, z) (or no longer does).</summary>
        public void SetSolid(int i, bool on) { if (i >= 0 && i < _solid.Length && _solid[i] != on) { _solid[i] = on; if (on) { _h[i] = 0; _prev[i] = 0; } if (Whole(i)) Shore.Block(Half(i), on); } }
        public void SetSolidAt(float x, float z) { int cx = CellOf(x), cz = CellOf(z); if (_placed && Inside(cx, cz)) SetSolid(Index(cx, cz), true); }
        public bool SolidAt(float x, float z) { int cx = CellOf(x), cz = CellOf(z); return _placed && Inside(cx, cz) && _solid[Index(cx, cz)]; }

        /// <summary>The next up to `max` cells of shallow water (rocks and posts stand in the shallows), going round and round:
        /// the game looks whether something stands there.</summary>
        public List<(int wx, int wz, int i, float level)> Shallows(int max, float deepest)
        {
            var list = new List<(int, int, int, float)>();
            for (int k = 0; k < 6000 && list.Count < max; k++)
            {
                _cursor = (_cursor + 7) % _h.Length;  // (7 and N x N have nothing in common: every cell gets its turn)
                if (!_known[_cursor] || float.IsNaN(_level[_cursor]) || _depth[_cursor] > deepest) continue;
                WorldOf(_cursor, out int wx, out int wz);
                list.Add((wx, wz, _cursor, _level[_cursor]));
            }
            return list;
        }

        /// <summary>Up to `max` cells that need their level, depth and flow: (wx, wz) pairs plus the storage index.</summary>
        public List<(int wx, int wz, int i)> Wanted(int max)
        {
            var list = new List<(int, int, int)>();
            while (list.Count < max && _wanted.Count > 0)
            {
                int i = _wanted.Dequeue();
                if (_known[i]) continue;
                WorldOf(i, out int wx, out int wz);
                list.Add((wx, wz, i));
            }
            return list;
        }

        /// <summary>What lies at storage cell i: the resting water level (NaN = dry), the water's depth there and a river's flow.</summary>
        /// <summary>floor: the ground against the sea's level (over 0 = land), NaN where the water is no sea (Shore.cs).</summary>
        public void SetCell(int i, float level, float depth, float fx, float fz, float floor = float.NaN)
        {
            if (i < 0 || i >= _h.Length) return;
            if (_known[i] && !float.IsNaN(_level[i])) Wet--;
            if (!float.IsNaN(level)) Wet++;
            _level[i] = level; _depth[i] = Math.Max(depth, 0f); _fx[i] = fx; _fz[i] = fz; _known[i] = true; DepthDirty = true;
            if (float.IsNaN(level)) { _h[i] = 0; _prev[i] = 0; }
            if (Whole(i)) Shore.Set(Half(i), float.IsNaN(floor) ? -30f : floor, !float.IsNaN(floor));
        }

        public bool IsWater(int i) => !float.IsNaN(_level[i]) || !_known[i];

        bool Inside(int wx, int wz) => Math.Abs(wx - _cx) < N / 2 - 1 && Math.Abs(wz - _cz) < N / 2 - 1;

        /// <summary>Push the water at (x, z): a smooth bump of `height` metres (negative = a dip) over `radius`, and foam.</summary>
        public void Poke(float x, float z, float radius, float height, float foam = 0f)
        {
            if (!_placed) return;
            radius = Math.Max(radius, Cell * 0.75f);
            int r = (int)Math.Ceiling(radius / Cell);
            int cx = CellOf(x), cz = CellOf(z);
            for (int dz = -r; dz <= r; dz++)
                for (int dx = -r; dx <= r; dx++)
                {
                    int wx = cx + dx, wz = cz + dz;
                    if (!Inside(wx, wz)) continue;
                    float px = (wx + 0.5f) * Cell - x, pz = (wz + 0.5f) * Cell - z;
                    float q = (px * px + pz * pz) / (radius * radius);
                    if (q >= 1f) continue;
                    float w = (1f - q) * (1f - q);
                    int i = Index(wx, wz);
                    if (!IsWater(i)) continue;
                    _h[i] += height * w;
                    _prev[i] += height * w;  // (a shape, not a kick: Speed moves it from here)
                    _foam[i] = Math.Min(_foam[i] + foam * w, 1.5f);
                }
        }

        /// <summary>Raindrops: `perSquareMetre` drops a second land at random cells, each a small dip.</summary>
        public void Rain(float perSquareMetre, float dt, float size)
        {
            if (!_placed || perSquareMetre <= 0f) return;
            float area = N * Cell * N * Cell;
            double drops = perSquareMetre * area * dt;
            int n = (int)drops + (Next() < drops - Math.Floor(drops) ? 1 : 0);
            for (int k = 0; k < n; k++)
            {
                int i = (int)(Next() * N * N) % (N * N);
                if (!IsWater(i)) continue;
                _h[i] -= size; _prev[i] -= size;
            }
        }

        double Next()
        {
            _rng ^= _rng << 13; _rng ^= _rng >> 17; _rng ^= _rng << 5;
            return _rng / 4294967296.0;
        }

        /// <summary>Runs the water forward by dt (fixed 1/60 s steps, at most 4 a call so a hitch can't spiral).</summary>
        public int Step(float dt)
        {
            if (!_placed) return 0;
            _accum = Math.Min(_accum + dt, StepTime * 2);  // (a slow frame: the water slows a little rather than costing more)
            int steps = 0;
            while (_accum >= StepTime)
            {
                _accum -= StepTime;
                One(StepTime);
                Shore.Step(StepTime, (_cx - N / 2) >> 1, (_cz - N / 2) >> 1, Shelter);
                steps++;
            }
            return steps;
        }

        void One(float dt)
        {
            _time += dt;
            float unit = dt * dt / (Cell * Cell), most = Math.Min(Speed * Speed * unit, 0.45f);  // (stability)
            float keep = (float)Math.Exp(-Damping * dt);
            float foamKeep = (float)Math.Exp(-0.45f * dt);
            int x0 = _cx - N / 2, z0 = _cz - N / 2;
            var next = _prev;  // written in place of the old previous step (it is not needed after this cell)
            float swellTop = 0f;
            for (int k = 0; k < Sea.Count; k++) swellTop += Swell[k * 4 + 2];
            for (int sz = 0; sz < N; sz++)
            {
                int wz = z0 + Mod(sz - z0, N);
                int ez = Math.Min(wz - z0, z0 + N - 1 - wz);
                int up = Mod(sz - 1, N) * N, down = Mod(sz + 1, N) * N, row = sz * N;
                for (int sx = 0; sx < N; sx++)
                {
                    int i = row + sx;
                    float lv = _level[i];
                    if (Dry(i)) { next[i] = 0f; continue; }
                    int wx = x0 + Mod(sx - x0, N);
                    int ex = Math.Min(wx - x0, x0 + N - 1 - wx);
                    float h = _h[i];
                    int l = row + Mod(sx - 1, N), r = row + Mod(sx + 1, N), u = up + sx, d = down + sx;
                    float sum = Side(l, h, lv) + Side(r, h, lv) + Side(u, h, lv) + Side(d, h, lv);
                    float slap = 0f;
                    if (swellTop > 0.004f && _known[i] && _depth[i] > (Shore.Active > 0 ? Shore.Handed : 0.3f))
                    {
                        bool wl = Dry(l), wr = Dry(r), wu = Dry(u), wd = Dry(d);
                        if (wl || wr || wu || wd)
                        {   // the swell cannot go on here: what it would have carried through comes back as a wave of its own
                            float x = (wx + 0.5f) * Cell, z = (wz + 0.5f) * Cell, gx = 0f, gz = 0f, rise = 0f;
                            for (int k = 0; k < Sea.Count * 4; k += 4)
                            {
                                float kx = Swell[k], kz = Swell[k + 1], a = Swell[k + 2];
                                float c = MathF.Cos(kx * x + kz * z + Swell[k + 3]) * a;
                                gx += kx * c; gz += kz * c;
                                rise -= c * MathF.Sqrt(9.81f * MathF.Sqrt(kx * kx + kz * kz));
                            }
                            float steep = Math.Min((_depth[i] - 0.3f) * 1.2f, 1f) * 3.5f * Cell;  // (a beach lets it run up instead)
                            if (wl) sum += gx * steep;
                            if (wr) sum -= gx * steep;
                            if (wu) sum += gz * steep;
                            if (wd) sum -= gz * steep;
                            slap = Math.Max(rise - 0.10f, 0f) * Math.Min((_depth[i] - 0.3f) * 2f, 1f);  // it rises against it: white water
                        }
                    }
                    float lap = sum - 4f * h, c2 = Math.Min(most, Sea.G * Math.Max(_depth[i], 0.05f) * unit);  // (a ripple feels the floor: it slows and turns toward the beach)
                    float v = (h - _prev[i]) * keep + c2 * lap;
                    float nh = h + v;
                    int e = Math.Min(ex, ez);
                    if (e < Edge) nh *= 0.80f + 0.02f * e;  // soak up at the window's edge
                    // Shallow water can't hold a big wave: it breaks (loses height, makes foam).
                    float dep = _depth[i];
                    float cap = 0.15f + dep * 0.6f;
                    if (Math.Abs(nh) > cap) { _foam[i] = Math.Min(_foam[i] + (Math.Abs(nh) - cap) * 2f, 1.5f); nh = Math.Sign(nh) * cap; }
                    float f = _foam[i] * foamKeep + Math.Abs(lap) * 0.8f * dt * 60f * 0.02f + slap * 2.6f * dt;
                    // A river carries its ripples and foam downstream (upwind), and sheds swirls off anything in its way.
                    float fx = _fx[i], fz = _fz[i];
                    if (fx != 0f || fz != 0f)
                    {
                        float ax = fx * dt / Cell, az = fz * dt / Cell;
                        float hx = fx > 0 ? h - Get(l, h) : Get(r, h) - h;
                        float hz = fz > 0 ? h - Get(u, h) : Get(d, h) - h;
                        _adv[i] = ax * hx + az * hz;
                        nh -= _adv[i];
                        float ffx = fx > 0 ? _foam[i] - GetF(l) : GetF(r) - _foam[i];
                        float ffz = fz > 0 ? _foam[i] - GetF(u) : GetF(d) - _foam[i];
                        f -= ax * ffx + az * ffz;
                        int upstream = Math.Abs(fx) > Math.Abs(fz) ? (fx > 0 ? l : r) : (fz > 0 ? u : d);
                        if (Dry(upstream))
                        {
                            float sp = (float)Math.Sqrt(fx * fx + fz * fz);
                            nh += (float)Math.Sin(_time * (5f + (i % 7)) + i) * 0.012f * sp;
                            f += 0.04f * sp * dt * 60f * 0.05f;
                        }
                    }
                    next[i] = nh;
                    _foam[i] = Math.Clamp(f, 0f, 1.5f);
                }
            }
            // swap: what was "previous" now holds the new heights
            (_h, _prev) = (_prev, _h);
            // the water that was carried along keeps its own speed: move the previous heights with it too
            for (int i = 0; i < _adv.Length; i++)
                if (_adv[i] != 0f) { _prev[i] -= _adv[i]; _adv[i] = 0f; }
        }

        float Side(int j, float h, float lv)
        {
            float o = _level[j];
            if (Dry(j)) return h;                                // the shore, a rock: it reflects
            if (!float.IsNaN(lv) && !float.IsNaN(o) && Math.Abs(o - lv) > LevelGap) return h;  // a fall's lip and its pool don't touch
            return _h[j];
        }

        float Get(int j, float h) => Dry(j) ? h : _h[j];
        float GetF(int j) => Dry(j) ? 0f : _foam[j];

        bool Sample(float x, float z, float[] a, out float v)
        {
            v = 0f;
            if (!_placed) return false;
            float gx = x / Cell - 0.5f, gz = z / Cell - 0.5f;
            int ix = (int)Math.Floor(gx), iz = (int)Math.Floor(gz);
            if (!Inside(ix, iz) || !Inside(ix + 1, iz + 1)) return false;
            float tx = gx - ix, tz = gz - iz;
            float a00 = a[Index(ix, iz)], a10 = a[Index(ix + 1, iz)], a01 = a[Index(ix, iz + 1)], a11 = a[Index(ix + 1, iz + 1)];
            v = (a00 * (1 - tx) + a10 * tx) * (1 - tz) + (a01 * (1 - tx) + a11 * tx) * tz;
            return true;
        }

        /// <summary>Height of the simulated water above its resting level at (x, z) (0 outside the window).</summary>
        public float Height(float x, float z) => Sample(x, z, _h, out float v) ? v : 0f;
        public float FoamAt(float x, float z) => Sample(x, z, _foam, out float v) ? v + Lee(x, z, Shore.Foam) : 0f;

        /// <summary>0..1: how far (x, z) is inside the square (it fades out at the edge, as in the shader).</summary>
        public float Inner(float x, float z)
        {
            if (!_placed) return 0f;
            float half = N * Cell * 0.5f, d = Math.Max(Math.Abs(x - (_cx + 0.5f) * Cell), Math.Abs(z - (_cz + 0.5f) * Cell)) / half;
            return 1f - Sea.Smooth(0.78f, 0.94f, d);
        }

        /// <summary>The swell over a shallow floor at (x, z), against the resting level (Shore.cs); 0 where the sea's sums have it all.</summary>
        public float Surge(float x, float z)
        {
            if (Shore.Active == 0) return 0f;
            float gx = x / Shore.Cell - 0.5f, gz = z / Shore.Cell - 0.5f; int ix = (int)Math.Floor(gx), iz = (int)Math.Floor(gz); float tx = gx - ix, tz = gz - iz;
            float S(int a, int b) => Shore.Shown(Shore.Mod(b, Shore.M) * Shore.M + Shore.Mod(a, Shore.M));
            return ((S(ix, iz) * (1 - tx) + S(ix + 1, iz) * tx) * (1 - tz) + (S(ix, iz + 1) * (1 - tx) + S(ix + 1, iz + 1) * tx) * tz) * Inner(x, z);
        }

        float Lee(float x, float z, float[] a) => Shore.Active == 0 ? 0f : a[Shore.Mod((int)Math.Floor(z / Shore.Cell), Shore.M) * Shore.M + Shore.Mod((int)Math.Floor(x / Shore.Cell), Shore.M)];

        /// <summary>How the water runs there (m/s) and how deep it stands (m): the push of a breaker, the drag of the backwash.</summary>
        public (float x, float z, float deep) Run(float x, float z)
        {
            if (Shore.Active == 0 || Inner(x, z) <= 0f) return (0f, 0f, 0f);
            int i = Shore.Mod((int)Math.Floor(z / Shore.Cell), Shore.M) * Shore.M + Shore.Mod((int)Math.Floor(x / Shore.Cell), Shore.M);
            if (!Shore.Has(i)) return (0f, 0f, 0f);
            float mine = 1f - Sea.Offshore(-Shore.Floor[i]);  // (further out the sums tell it: Sea.Orbital)
            return (Lee(x, z, Shore.U) * mine, Lee(x, z, Shore.W) * mine, Shore.Depth(i));
        }

        /// <summary>The surface's slope (dh/dx, dh/dz) at (x, z): water runs down it and pushes what floats.</summary>
        public (float x, float z) Slope(float x, float z)
        {
            float e = Cell;
            return ((Height(x + e, z) - Height(x - e, z)) / (2 * e), (Height(x, z + e) - Height(x, z - e)) / (2 * e));
        }

        /// <summary>How fast the surface rises at (x, z) (m/s): a lift for anything floating.</summary>
        public float Rise(float x, float z)
        {
            float now = Height(x, z);
            float before = Sample(x, z, _prev, out float v) ? v : 0f;
            return (now - before) / StepTime;
        }

        /// <summary>Total height of the water in the window (a check: a poke that is left alone should not grow).</summary>
        public double Energy()
        {
            double s = 0;
            for (int i = 0; i < _h.Length; i++) s += _h[i] * _h[i];
            return s;
        }

        /// <summary>The picture the shaders read, as half floats in storage order: `main` 4 a cell = height, slope x, slope z,
        /// foam (slopes worked out here once, so a pixel reads 4 values instead of 20); `depth` 1 a cell = metres of water
        /// (0 = dry), written only when `withDepth` (it changes only when cells come in).</summary>
        public void ExportHalf(ushort[] main, ushort[] depth, bool withDepth)
        {
            float inv = 1f / (2f * Cell);
            bool shore = Shore.Active > 0;
            int half = N / 2;
            if (shore)
            {   // the shore's surface, twice as fine: each cell lies a quarter of the way to its neighbour
                _shown ??= new float[half * half]; _all ??= new float[N * N];
                Parallel.For(0, half, z => { for (int x = 0; x < half; x++) _shown[z * half + x] = Shore.Shown(z * half + x); });
                Parallel.For(0, N, sz =>
                {
                    int z = sz / 2, z2 = Mod(sz % 2 == 0 ? z - 1 : z + 1, half);
                    for (int sx = 0; sx < N; sx++)
                    {
                        int x = sx / 2, x2 = Mod(sx % 2 == 0 ? x - 1 : x + 1, half);
                        _all[sz * N + sx] = _h[sz * N + sx] + _shown[z * half + x] * 0.5625f + _shown[z * half + x2] * 0.1875f + _shown[z2 * half + x] * 0.1875f + _shown[z2 * half + x2] * 0.0625f;
                    }
                });
            }
            var top = shore ? _all : _h;
            for (int sz = 0; sz < N; sz++)
            {
                int row = sz * N, up = Mod(sz - 1, N) * N, down = Mod(sz + 1, N) * N;
                for (int sx = 0; sx < N; sx++)
                {
                    int i = row + sx;
                    float gx = (top[row + Mod(sx + 1, N)] - top[row + Mod(sx - 1, N)]) * inv;
                    float gz = (top[down + sx] - top[up + sx]) * inv;
                    int k = i * 4;
                    main[k] = BitConverter.HalfToUInt16Bits((Half)top[i]);
                    main[k + 1] = BitConverter.HalfToUInt16Bits((Half)gx);
                    main[k + 2] = BitConverter.HalfToUInt16Bits((Half)gz);
                    main[k + 3] = BitConverter.HalfToUInt16Bits((Half)(shore ? _foam[i] + Shore.Foam[(sz / 2) * half + sx / 2] : _foam[i]));
                    if (withDepth)
                        depth[i] = BitConverter.HalfToUInt16Bits((Half)(_known[i] && float.IsNaN(_level[i]) ? Math.Min(-Shore.Bed(Half(i)), 0f) : Math.Min(_depth[i], 60f)));  // (under 0 = land, as high as it stands)
                }
            }
        }

        float[] _shown, _all;

        /// <summary>How wet the sand is (0..255 a shore cell, storage order), for the ground's shader.</summary>
        public void ExportWet(byte[] wet) { for (int i = 0; i < wet.Length; i++) wet[i] = (byte)(Math.Clamp(Shore.Wet[i], 0f, 1f) * 255f); }

        /// <summary>Copies the field into `rgba` (4 values a cell, storage order): height, depth, foam, water(1)/dry(0).</summary>
        public void Export(float[] rgba)
        {
            for (int i = 0; i < _h.Length; i++)
            {
                int k = i * 4;
                rgba[k] = _h[i];
                rgba[k + 1] = Math.Min(_depth[i], 60f);
                rgba[k + 2] = _foam[i];
                rgba[k + 3] = _known[i] && float.IsNaN(_level[i]) ? 0f : 1f;
            }
        }
    }
}
