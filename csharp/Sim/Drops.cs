// The pictures of spray (2026-12-28): four of them side by side, 128 x 128 each. R: a sheet of water torn into strings and drops,
// its front up; the value says how long each lasts. G: soft uneven mist. Made here: nothing to license.
using System;

namespace Sim
{
    public static class Drops
    {
        public const int S = 128;
        public static byte[] Make(int seed)
        {
            var o = new byte[S * 4 * S * 2]; var rnd = new Random(seed); float R() => (float)rnd.NextDouble();
            for (int p = 0; p < 4; p++)
            {
                var a = new float[S * S];
                for (int k = 0; k < 420; k++)
                {
                    // in strings and clumps, thicker toward the front (up), thinning to a tail
                    int str = k % 9; float sx = Mid(p, str, 0) * 0.62f, sl = 0.25f + 0.75f * Mid(p, str, 1), run = MathF.Pow(R(), 0.8f);
                    float cx = 0.5f + sx * (0.35f + 0.65f * run) + (R() - 0.5f) * 0.10f * (0.4f + run), cz = 0.10f + run * 0.80f * sl + (R() - 0.5f) * 0.05f, ang = MathF.PI * 0.5f + (cx - 0.5f) * 1.2f;
                    float r = 0.0045f + 0.020f * MathF.Pow(R(), 4f) * (1.1f - run * 0.7f), lng = 1f + 2.2f * R(), last = (0.25f + 0.75f * R()) * (1f - 0.35f * run);
                    int reach = (int)(r * lng * S) + 2;
                    for (int z = (int)(cz * S) - reach; z <= cz * S + reach; z++) for (int x = (int)(cx * S) - reach; x <= cx * S + reach; x++)
                    {
                        if (x < 1 || z < 1 || x >= S - 1 || z >= S - 1) continue;
                        float dx = (x + 0.5f) / S - cx, dz = (z + 0.5f) / S - cz, u = (dx * MathF.Cos(ang) + dz * MathF.Sin(ang)) / lng, v = -dx * MathF.Sin(ang) + dz * MathF.Cos(ang);
                        float d = MathF.Sqrt(u * u + v * v) / r; if (d < 1.4f) a[z * S + x] = MathF.Max(a[z * S + x], last * Math.Clamp((1.4f - d) / 0.6f, 0f, 1f));
                    }
                }
                float ox = R() * 50f, oz = R() * 50f;
                for (int z = 0; z < S; z++) for (int x = 0; x < S; x++)
                {
                    float dx = (x + 0.5f) / S - 0.5f, dz = (z + 0.5f) / S - 0.5f, d = MathF.Sqrt(dx * dx + dz * dz) * 2f;
                    float n = 0.5f * Noise(x / 22f + ox, z / 22f + oz) + 0.3f * Noise(x / 10f + oz, z / 10f + ox) + 0.2f * Noise(x / 4.5f + ox, z / 4.5f - oz);
                    float soft = Sea.Smooth(1f, 0.15f, d + (0.5f - n) * 0.7f) * Sea.Smooth(0.98f, 0.7f, d);
                    int i = (z * S * 4 + p * S + x) * 2; o[i] = (byte)(a[z * S + x] * 255f); o[i + 1] = (byte)(Math.Clamp(soft * (0.45f + n * 0.8f), 0f, 1f) * 255f);
                }
            }
            return o;
        }
        static float Mid(int p, int k, int w) { uint h = (uint)(p * 7919 + k * 104729 + w * 1299709 + 17); h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16; float f = (h & 0xffff) / 65535f; return w == 0 ? f - 0.5f : f; }
        static float Noise(float x, float y)
        {
            int ix = (int)MathF.Floor(x), iy = (int)MathF.Floor(y); float fx = x - ix, fy = y - iy; fx = fx * fx * (3f - 2f * fx); fy = fy * fy * (3f - 2f * fy);
            float H(int a, int b) { uint h = (uint)(a * 374761393 + b * 668265263); h = (h ^ (h >> 13)) * 1274126177u; return ((h ^ (h >> 16)) & 0xffff) / 65535f; }
            return Sea.Lerp(Sea.Lerp(H(ix, iy), H(ix + 1, iy), fx), Sea.Lerp(H(ix, iy + 1), H(ix + 1, iy + 1), fx), fy);
        }
    }
}
