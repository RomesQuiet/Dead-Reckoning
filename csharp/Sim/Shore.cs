// Water over a shallow floor (2026-12-28): the shallow-water equations on a grid that goes with the player, for the last stretch
// before the land. The swell comes in from deep water (it is held to the sea's own sums there, Sea.cs, which also lets what runs
// back out leave), slows as the floor rises, turns toward the beach, rears up, breaks into a white bore, runs up the dry sand,
// stops, and drains back under the next one. Rocks, piers and hulls stand in its way; people are pushed by its flow. It carries
// its own foam, and leaves the sand wet. Half the resolution of the ripples (Ripples.cs), the same square, the same ring buffer.
// Pure: no Godot types.

using System;
using System.Threading.Tasks;

namespace Sim
{
    public sealed class Shore
    {
        public const float Handed = 2.2f, Open = 5.0f;  // metres of water: shallower the solver alone has the long waves, deeper the sums alone
        const float Thin = 0.004f;       // a film thinner than this does not flow
        const float Deepest = 6.0f;      // (the floor is taken as no deeper: the speed of a wave is the square root of this)
        const float Wall = 50f;

        public readonly int M;
        public readonly float Cell;
        /// <summary>Per cell: the floor against the resting level (below 0 = under water), the surface against it, the flow through the
        /// cell's east and south faces, foam, and how wet the ground is.</summary>
        public readonly float[] Floor, Eta, U, W, Foam, Wet;
        readonly float[] _bed, _share, _ne, _nu, _nw, _nf, _qu, _qw;
        readonly bool[] _on;             // sea (not a lake or a river), and known
        public int Active { get; private set; }
        /// <summary>The sea's waves for this step: a copy (Sea.Waves moves on while this runs on its own thread).</summary>
        public readonly float[] Waves = new float[Sea.Count * 4];
        /// <summary>Where water struck something hard in this step: (x, z, how hard in m/s), the hardest first come.</summary>
        public readonly (float x, float z, float hit)[] Hits = new (float, float, float)[12];
        public int HitCount;
        float _cool;

        public Shore(int m, float cell)
        {
            M = m; Cell = cell; int c = m * m;
            Floor = new float[c]; Eta = new float[c]; U = new float[c]; W = new float[c]; Foam = new float[c]; Wet = new float[c]; _bed = new float[c]; _share = new float[c]; _ne = new float[c]; _nu = new float[c]; _nw = new float[c]; _nf = new float[c]; _qu = new float[c]; _qw = new float[c]; _on = new bool[c];
            Array.Fill(Floor, -30f);
        }

        public void Forget(int i) { if (_on[i]) { _on[i] = false; Active--; } Floor[i] = _bed[i] = -30f; Eta[i] = U[i] = W[i] = Foam[i] = Wet[i] = 0f; }

        /// <summary>What lies at cell i: the floor against the sea's level (over 0 = land). sea = false: a lake, a river: not ours.</summary>
        public void Set(int i, float floor, bool sea)
        {
            bool on = sea && floor > -12f && floor < 4f;
            if (on != _on[i]) { _on[i] = on; Active += on ? 1 : -1; }
            Floor[i] = _bed[i] = floor;
            Eta[i] = MathF.Max(floor, 0f);
        }

        /// <summary>Something solid stands in it (a rock, a post, a hull lying on the sand).</summary>
        public void Block(int i, bool on)
        {
            if (on == Floor[i] > Wall * 0.5f) return;
            Floor[i] = on ? Wall : _bed[i];
            Eta[i] = on ? Wall : MathF.Max(_bed[i], 0f);
            if (on) U[i] = W[i] = 0f;
        }

        /// <summary>The ground at cell i against the sea's level, whatever stands on it.</summary>
        public float Bed(int i) => _on[i] ? _bed[i] : _bed[i] > 0f ? _bed[i] : 0f;
        public bool Has(int i) => _on[i];
        public float Depth(int i) => MathF.Max(Eta[i] - Floor[i], 0f);

        /// <summary>One step. (x0, z0) = world cell of the square's corner; shelter = the land's; time only for the foam.</summary>
        public void Step(float dt, int x0, int z0, float shelter)
        {
            HitCount = 0;
            if (Active == 0) return;
            _cool -= dt;
            float g = Sea.G, dx = Cell;
            var w = Waves;
            // 1. deep water keeps to the sea's own waves
            Parallel.For(0, M, sz =>
            {
                int wz = z0 + Mod(sz - z0, M), row = sz * M;
                Span<float> k = stackalloc float[Sea.Count];
                for (int sx = 0; sx < M; sx++)
                {
                    int i = row + sx;
                    if (!_on[i] || Floor[i] > -0.25f) continue;
                    int wx = x0 + Mod(sx - x0, M);
                    // (on a beach as good as level all of the square is shallow: the swell comes in over its rim, or there was none at all: 2026-12-28)
                    if (Floor[i] > -Handed && Math.Min(Math.Min(wx - x0, x0 + M - 1 - wx), Math.Min(wz - z0, z0 + M - 1 - wz)) >= 4) continue;
                    float depth = -Floor[i], keep = Sea.Smooth(Handed, Open, depth);
                    // the square's own edge as well: nothing may come back from there
                    int e = Math.Min(Math.Min(wx - x0, x0 + M - 1 - wx), Math.Min(wz - z0, z0 + M - 1 - wz));
                    float hold = MathF.Max(keep * 0.35f, e < 4 ? 0.5f : 0f);
                    float x = (wx + 0.5f) * dx, z = (wz + 0.5f) * dx, eta = 0f, u = 0f, v = 0f, sh = Sea.Shoal(depth) * shelter, c = MathF.Sqrt(g / MathF.Min(depth, Deepest));
                    for (int q = 0, p = 0; q < Sea.Count; q++, p += 4)
                    {
                        if (!Sea.Long[q]) continue;
                        float kx = w[p], kz = w[p + 1], kk = MathF.Sqrt(kx * kx + kz * kz) + 1e-6f;
                        float h = w[p + 2] * sh * MathF.Sin(kx * x + kz * z + w[p + 3]);
                        eta += h; u += h * c * kx / kk; v += h * c * kz / kk;
                    }
                    if (depth < Handed) { float most = depth * 0.42f, by = MathF.Min(1f, most / MathF.Max(MathF.Abs(eta), 1e-4f)); eta *= by; u *= by; v *= by; }  // (no wave stands higher than its water carries)
                    Eta[i] += (eta - Eta[i]) * hold; U[i] += (u - U[i]) * hold; W[i] += (v - W[i]) * hold;
                }
            });
            // 2. the surface's slope sets the water moving, the floor holds it back
            Parallel.For(0, M, sz =>
            {
                int row = sz * M, down = Mod(sz + 1, M) * M, up = Mod(sz - 1, M) * M;
                bool lastZ = Mod(sz + 1 - z0, M) == 0;
                for (int sx = 0; sx < M; sx++)
                {
                    int i = row + sx, r = row + (sx + 1 == M ? 0 : sx + 1), l = row + (sx == 0 ? M - 1 : sx - 1), d = down + sx, n = up + sx;
                    if (!_on[i]) { _nu[i] = _nw[i] = 0f; continue; }
                    bool lastX = Mod(sx + 1 - x0, M) == 0;
                    _nu[i] = lastX || !_on[r] ? 0f : Face(i, r, U[i], Carry(U, _qu, l, i, r) + Aside(U[i], U[n], U[d], (W[i] + W[n] + W[r] + W[Mod(sz - 1, M) * M + (sx + 1 == M ? 0 : sx + 1)]) * 0.25f), i, r, dt, g, dx);
                    _nw[i] = lastZ || !_on[d] ? 0f : Face(i, d, W[i], Carry(W, _qw, n, i, d) + Aside(W[i], W[l], W[r], (U[i] + U[l] + U[d] + U[down + (sx == 0 ? M - 1 : sx - 1)]) * 0.25f), i, d, dt, g, dx);
                }
            });
            Array.Copy(_nu, U, U.Length); Array.Copy(_nw, W, W.Length);
            // 3. never more out of a cell than there is in it
            Parallel.For(0, M, sz =>
            {
                int row = sz * M, up = Mod(sz - 1, M) * M;
                for (int sx = 0; sx < M; sx++)
                {
                    int i = row + sx, l = row + (sx == 0 ? M - 1 : sx - 1), n = up + sx;
                    if (!_on[i]) { _share[i] = 1f; continue; }
                    float have = Depth(i), h = MathF.Min(have, Deepest);
                    float gone = (MathF.Max(U[i], 0f) + MathF.Max(-U[l], 0f) + MathF.Max(W[i], 0f) + MathF.Max(-W[n], 0f)) * h * dt / dx;
                    _share[i] = gone > have * 0.95f && gone > 1e-7f ? have * 0.95f / gone : 1f;
                }
            });
            // 4. the water goes where it flows, and takes its foam along
            float fade = MathF.Exp(-0.42f * dt), dry = MathF.Exp(-dt / 22f);
            Parallel.For(0, M, sz =>
            {
                int row = sz * M, up = Mod(sz - 1, M) * M, down = Mod(sz + 1, M) * M;
                for (int sx = 0; sx < M; sx++)
                {
                    int i = row + sx;
                    if (!_on[i]) { _nf[i] = 0f; continue; }
                    int r = row + (sx + 1 == M ? 0 : sx + 1), l = row + (sx == 0 ? M - 1 : sx - 1), d = down + sx, n = up + sx;
                    float e = Flux(i, r, U[i]), wst = Flux(l, i, U[l]), s = Flux(i, d, W[i]), nth = Flux(n, i, W[n]);
                    _qu[i] = e; _qw[i] = s;
                    float change = (wst - e + nth - s) * dt / dx;
                    float eta = Eta[i] + change, depth = eta - Floor[i];
                    if (depth < 0f) { eta = Floor[i]; depth = 0f; }
                    // white water: a front that climbs faster than its own depth can carry it, and flows that run into each other
                    float quick = change / dt, own = MathF.Sqrt(g * MathF.Max(MathF.Min(depth, Deepest), 0.02f));
                    float into = MathF.Max(-(U[i] - U[l] + W[i] - W[n]) / dx, 0f);
                    float make = MathF.Max(quick - 0.16f * own, 0f) * 1.6f + MathF.Max(into - 0.9f, 0f) * 0.35f;
                    make *= Sea.Smooth(4.2f, 2.6f, -Floor[i]);  // (waves break where it is shallow; the solver's own edges, further out, make none)
                    float ux = (U[i] + U[l]) * 0.5f, uz = (W[i] + W[n]) * 0.5f;
                    float ax = MathF.Min(MathF.Abs(ux) * dt / dx, 0.9f), az = MathF.Min(MathF.Abs(uz) * dt / dx, 0.9f), f = Foam[i];
                    f += ax * ((ux > 0f ? Foam[l] : Foam[r]) - Foam[i]) + az * ((uz > 0f ? Foam[n] : Foam[d]) - Foam[i]);
                    f = f * (depth < 0.03f ? MathF.Exp(-1.4f * dt) : fade) + make * dt * 3f;
                    _nf[i] = Math.Clamp(f, 0f, 1.6f);
                    _ne[i] = eta;  // (kept aside: the neighbours still read the old one)
                    Wet[i] = depth > 0.006f ? 1f : Wet[i] * dry;
                }
            });
            for (int i = 0; i < Eta.Length; i++) if (_on[i] && Floor[i] < Wall * 0.5f) { Eta[i] = _ne[i]; Foam[i] = _nf[i]; }
            if (_cool <= 0f) Strikes(x0, z0);
        }

        /// <summary>Momentum in and out of the two cells of face i (Stelling and Duinmeijer 2003: what a breaking wave loses is then what a
        /// real bore loses). a, i, b: the faces before, here and after, along the flow; per metre, times the depth.</summary>
        float Carry(float[] v, float[] q, int a, int i, int b)
        {
            float qa = (q[a] + q[i]) * 0.5f, qb = (q[i] + q[b]) * 0.5f;
            float va = qa > 0f ? v[a] : v[i], vb = qb > 0f ? v[i] : v[b];
            float mean = (Depth(i) + Depth(b)) * 0.5f;
            return mean < 0.02f ? 0f : (qb * vb - qa * va - v[i] * (qb - qa)) / mean;
        }

        /// <summary>...and what the flow across it carries past.</summary>
        static float Aside(float v, float before, float after, float across) => across > 0f ? across * (v - before) : across * (after - v);

        float Face(int a, int b, float u, float gone, int ia, int ib, float dt, float g, float dx)
        {
            if (Floor[a] > Wall * 0.5f || Floor[b] > Wall * 0.5f) return 0f;
            float floor = MathF.Max(Floor[a], Floor[b]), h = MathF.Min(MathF.Max(Eta[a], Eta[b]) - floor, Deepest);
            if (h < Thin) return 0f;
            // against a floor that stands dry on one side only the water that is above it pushes
            float ea = MathF.Max(Eta[a], floor), eb = MathF.Max(Eta[b], floor);
            float v = u - Math.Clamp(gone * dt / dx, -1.5f, 1.5f) - g * (eb - ea) / dx * dt;
            float rub = 9.81f * 0.014f * 0.014f / MathF.Pow(MathF.Max(h, 0.015f), 4f / 3f);  // wet sand is smooth (Manning 0.014)
            v /= 1f + dt * rub * MathF.Abs(v);
            return Math.Clamp(v, -8f, 8f);
        }

        /// <summary>Through the face between a and b (a on its west or north side), limited to what there is to give.</summary>
        float Flux(int a, int b, float u)
        {
            if (u == 0f || !_on[a] || !_on[b]) return 0f;
            int from = u > 0f ? a : b;
            float h = MathF.Min(MathF.Max(Eta[from] - MathF.Max(Floor[a], Floor[b]), 0f), Deepest);
            h = MathF.Min(h, Depth(from));
            return u * h * _share[from];
        }

        /// <summary>The surface as it is drawn at cell i, against the resting level: what the sums don't draw there. Just under the sand
        /// where it is dry (so the edge of the water lies where the two cross).</summary>
        public float Shown(int i)
        {
            if (!_on[i]) return 0f;
            if (Floor[i] > Wall * 0.5f)
            {
                float s = 0f; int n = 0, x = i % M, z = i / M;
                for (int q = 0; q < 4; q++)
                {
                    int j = Mod(z + (q == 2 ? 1 : q == 3 ? -1 : 0), M) * M + Mod(x + (q == 0 ? 1 : q == 1 ? -1 : 0), M);
                    if (_on[j] && Floor[j] < Wall * 0.5f && Depth(j) > Thin) { s += Shown(j); n++; }
                }
                return n > 0 ? s / n : 0f;
            }
            if (Depth(i) <= Thin)
            {
                if (Floor[i] <= 0f) return Eta[i];
                int x = i % M, z = i / M;  // (beside water only: farther up the coarse mesh of the distance stood out of the hill as blue sheets)
                for (int dz = -1; dz <= 1; dz++)
                    for (int dx = -1; dx <= 1; dx++)
                    {
                        int j = Mod(z + dz, M) * M + Mod(x + dx, M);
                        if (_on[j] && Floor[j] < Wall * 0.5f && Depth(j) > Thin) return Floor[i] - 0.06f;
                    }
                return 0f;
            }
            return Eta[i] * (1f - Sea.Offshore(-Floor[i]));
        }

        void Strikes(int x0, int z0)
        {
            for (int sz = 0; sz < M; sz++)
                for (int sx = 0; sx < M; sx++)
                {
                    int i = sz * M + sx;
                    if (!_on[i] || Floor[i] < Wall * 0.5f) continue;
                    // the four neighbours: water that stood high or ran hard against this
                    float best = 0f; int at = -1;
                    for (int q = 0; q < 4; q++)
                    {
                        int nx = q == 0 ? 1 : q == 1 ? -1 : 0, nz = q == 2 ? 1 : q == 3 ? -1 : 0, j = Mod(sz + nz, M) * M + Mod(sx + nx, M);
                        if (!_on[j] || Floor[j] > 0f || Depth(j) < 0.25f) continue;
                        int fx = Mod(sx + 2 * nx, M), fz = Mod(sz + 2 * nz, M); int far = fz * M + fx;
                        float run = nx != 0 ? -nx * (nx > 0 ? U[j] : U[far]) : -nz * (nz > 0 ? W[j] : W[far]);
                        float hard = run + MathF.Max(Eta[j] - 0.15f, 0f) * 1.5f;
                        if (hard > best) { best = hard; at = j; }
                    }
                    if (at < 0 || best < 1.1f) continue;
                    if (HitCount < Hits.Length)
                    {
                        int wx = x0 + Mod(at % M - x0, M), wz = z0 + Mod(at / M - z0, M);
                        Hits[HitCount++] = ((wx + 0.5f) * Cell, (wz + 0.5f) * Cell, best);
                    }
                    Foam[at] = MathF.Min(Foam[at] + best * 0.25f, 1.6f);
                }
            if (HitCount > 0) _cool = 0.12f;
        }

        public static int Mod(int a, int n) { int m = a % n; return m < 0 ? m + n : m; }

        /// <summary>All the water over the resting level in the square, m3 (a check: it can't come from nowhere on a closed floor).</summary>
        public double Volume() { double s = 0; for (int i = 0; i < Eta.Length; i++) if (_on[i] && Floor[i] < Wall * 0.5f) s += Depth(i); return s * Cell * Cell; }
    }
}
