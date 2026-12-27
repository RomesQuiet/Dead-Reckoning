// The sea's own arithmetic (2026-12-28, developer: "readjust the calculations and water physics, so they look real specially with
// the wind"). Eight waves in all: seven of a wind sea, whose LENGTH as well as height follows the wind (a breeze makes short low
// waves, a gale long steep ones), and one old swell from far away that runs on when the wind has died. Everything that floats asks
// here; src/view/water.gdshader draws the same sums. Pure: no Godot types.

using System;

namespace Sim
{
    public static class Sea
    {
        public const int Count = 8;
        public const float G = 9.81f;
        /// <summary>(kx, kz, amplitude, phase) of each wave this frame; which of them the shore solver carries (long enough for its grid).</summary>
        public static readonly float[] Waves = new float[Count * 4];
        public static readonly bool[] Long = new bool[Count];

        /// <summary>How much of a wave stands in water this deep (it rears up over a shelf and lies down on a beach).</summary>
        public static float Shoal(float depth) => Lerp(0.25f, 1f, Smooth(0f, 3f, depth)) * (1f + 0.55f * (1f - Smooth(2f, 12f, depth)));
        /// <summary>How much of the long waves is drawn from the sums: over a shallow floor the shore solver (Shore.cs) carries them.</summary>
        public static float Offshore(float depth) => Smooth(Shore.Handed, Shore.Open, depth);

        public static float Lerp(float a, float b, float t) => a + (b - a) * t;
        public static float Smooth(float a, float b, float x) { x = Math.Clamp((x - a) / (b - a), 0f, 1f); return x * x * (3f - 2f * x); }

        /// <summary>The swell at (x, z). shelter = how much of it the land lets through. handed (0..1): near you the shore solver has
        /// the long waves over shallow water.</summary>
        public static float Height(float x, float z, float depth, float shelter, float handed)
        {
            float all = 0f, far = 0f;
            for (int i = 0, k = 0; i < Count; i++, k += 4)
            {
                float h = Waves[k + 2] * MathF.Sin(Waves[k] * x + Waves[k + 1] * z + Waves[k + 3]);
                if (Long[i]) far += h; else all += h;
            }
            return (all + far * Lerp(1f, Offshore(depth), handed)) * Shoal(depth) * shelter;
        }

        /// <summary>How the water itself moves at the surface: forward under a crest, back in a trough (m/s).</summary>
        public static (float x, float z) Orbital(float x, float z, float depth, float shelter, float handed)
        {
            float ox = 0f, oz = 0f, s = Shoal(depth) * shelter, off = Lerp(1f, Offshore(depth), handed);
            for (int i = 0, k = 0; i < Count; i++, k += 4)
            {
                float kx = Waves[k], kz = Waves[k + 1], kk = MathF.Sqrt(kx * kx + kz * kz);
                if (kk <= 0f) continue;
                float u = Waves[k + 2] * MathF.Sqrt(G * kk) * MathF.Sin(kx * x + kz * z + Waves[k + 3]) * (Long[i] ? off : 1f) / kk;
                ox += kx * u; oz += kz * u;
            }
            return (ox * s, oz * s);
        }

        /// <summary>A hull on the water: the plane that fits the sea under its whole waterplane (nAlong x 3 points). Returns the mean
        /// height, the slope along her and the slope across. extra = what the simulated water near you adds at a point.</summary>
        public static (float heave, float along, float across) Fit(float x, float z, float fx, float fz, float length, float beam, float depth, float shelter, float handed, Func<float, float, float> extra)
        {
            float rx = -fz, rz = fx;  // to her right
            float sum = 0f, ac = 0f, av = 0f, bc = 0f, bv = 0f;
            const int Along = 9;
            for (int a = 0; a < Along; a++)
            {
                float sa = (a / (Along - 1f) - 0.5f) * length * 0.9f;
                for (int b = -1; b <= 1; b++)
                {
                    float sb = b * 0.45f * beam, px = x + fx * sa + rx * sb, pz = z + fz * sa + rz * sb;
                    float h = Height(px, pz, depth, shelter, handed) + (extra != null ? extra(px, pz) : 0f);
                    sum += h; ac += h * sa; av += sa * sa; bc += h * sb; bv += sb * sb;
                }
            }
            return (sum / (Along * 3), ac / MathF.Max(av, 1e-3f), bc / MathF.Max(bv, 1e-3f));
        }
    }
}
