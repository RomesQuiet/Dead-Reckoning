// The small waves the wind makes on the big ones (2026-12-28), too small to move the mesh: a patch of sea worked out once, from a
// real wind spectrum (many thousand waves from 16 m down to a hand's breadth, each at its own speed), as a film that ends where it
// began. The shader lays it over the sea twice, coarse and fine; its small copies (mipmaps) keep the light right far away. It
// replaces eleven layers of noise a pixel. Also the lace of foam. Pure: no Godot types.

using System;
using System.Numerics;
using System.Threading.Tasks;

namespace Sim
{
    public static class FineWaves
    {
        public const int N = 128, Frames = 32;
        public const float Tile = 15f, Period = 6.4f;  // metres, seconds

        /// <summary>Per frame N x N x 4 half floats: slope x, slope z (both with a root mean square of 1 together), height, and how much
        /// the crests bunch up. The wind blows toward +x.</summary>
        public static ushort[][] Film(int seed)
        {
            var rnd = new Random(seed);
            var h0 = new Complex[N * N]; var hm = new Complex[N * N]; var om = new float[N * N];
            double Gauss() => Math.Sqrt(-2.0 * Math.Log(1.0 - rnd.NextDouble())) * Math.Cos(2.0 * Math.PI * rnd.NextDouble());
            double Spec(double kx, double kz)
            {
                double k = Math.Sqrt(kx * kx + kz * kz); if (k < 1e-6) return 0.0;
                double c = kx / k;  // short waves spread wider round the wind than long ones
                double spread = 0.25 + 0.75 * Math.Pow(Math.Max(c, 0.0), 2.0) + (c < 0 ? -0.2 : 0.0);
                double kp = 2.0 * Math.PI / 7.0;
                return Math.Exp(-1.25 * Math.Pow(kp / k, 2.0)) / Math.Pow(k, 3.7) * Math.Max(spread, 0.02) * Math.Exp(-k * k * 0.0009);
            }
            float dk = 2f * MathF.PI / Tile, dw = 2f * MathF.PI / Period;
            for (int z = 0; z < N; z++) for (int x = 0; x < N; x++)
            {
                int i = z * N + x; double kx = (x < N / 2 ? x : x - N) * dk, kz = (z < N / 2 ? z : z - N) * dk;
                h0[i] = new Complex(Gauss(), Gauss()) * Math.Sqrt(Spec(kx, kz) * 0.5);
                double k = Math.Sqrt(kx * kx + kz * kz);
                om[i] = MathF.Round(MathF.Sqrt((float)(9.81 * k * (1.0 + k * k * 7.4e-6))) / dw) * dw;  // (each wave turns a whole number of times in the film)
            }
            for (int z = 0; z < N; z++) for (int x = 0; x < N; x++) hm[z * N + x] = Complex.Conjugate(h0[((N - z) % N) * N + (N - x) % N]);
            var film = new ushort[Frames][]; var raw = new float[Frames][]; var sums = new double[Frames]; var hs = new double[Frames];
            Parallel.For(0, Frames, f =>
            {
                float t = f * Period / Frames;
                var sx = new Complex[N * N]; var hh = new Complex[N * N]; var dd = new Complex[N * N];
                for (int z = 0; z < N; z++) for (int x = 0; x < N; x++)
                {
                    int i = z * N + x; double kx = (x < N / 2 ? x : x - N) * dk, kz = (z < N / 2 ? z : z - N) * dk, k = Math.Sqrt(kx * kx + kz * kz);
                    var e = Complex.FromPolarCoordinates(1.0, om[i] * t);
                    var h = h0[i] * Complex.Conjugate(e) + hm[i] * e;
                    if (x == N / 2 || z == N / 2) h = Complex.Zero;
                    sx[i] = new Complex(0, kx) * h + new Complex(0, 1) * (new Complex(0, kz) * h);  // (two real fields in one transform)
                    hh[i] = h + new Complex(0, 1) * (k > 1e-6 ? h * k : Complex.Zero);
                }
                Turn(sx); Turn(hh);
                var o = raw[f] = new float[N * N * 4]; double s = 0, q = 0;
                for (int i = 0; i < N * N; i++) { o[i * 4] = (float)sx[i].Real; o[i * 4 + 1] = (float)sx[i].Imaginary; o[i * 4 + 2] = (float)hh[i].Real; o[i * 4 + 3] = (float)hh[i].Imaginary; s += o[i * 4] * o[i * 4] + o[i * 4 + 1] * o[i * 4 + 1]; q += o[i * 4 + 2] * o[i * 4 + 2]; }
                sums[f] = s; hs[f] = q;
            });
            double slope = 0, high = 0; for (int f = 0; f < Frames; f++) { slope += sums[f]; high += hs[f]; }
            float a = (float)(1.0 / Math.Sqrt(slope / (Frames * N * N))), b = (float)(1.0 / Math.Sqrt(high / (Frames * N * N)));
            Parallel.For(0, Frames, f =>
            {
                var o = film[f] = new ushort[N * N * 4];
                for (int i = 0; i < N * N; i++) { o[i * 4] = H(raw[f][i * 4] * a); o[i * 4 + 1] = H(raw[f][i * 4 + 1] * a); o[i * 4 + 2] = H(raw[f][i * 4 + 2] * b); o[i * 4 + 3] = H(raw[f][i * 4 + 3] * a); }
            });
            return film;
        }

        static ushort H(float v) => BitConverter.HalfToUInt16Bits((Half)v);

        /// <summary>The inverse transform in both directions (radix 2, in place).</summary>
        static void Turn(Complex[] a)
        {
            var line = new Complex[N];
            for (int z = 0; z < N; z++) { Array.Copy(a, z * N, line, 0, N); One(line); Array.Copy(line, 0, a, z * N, N); }
            for (int x = 0; x < N; x++) { for (int z = 0; z < N; z++) line[z] = a[z * N + x]; One(line); for (int z = 0; z < N; z++) a[z * N + x] = line[z]; }
        }

        static void One(Complex[] a)
        {
            for (int i = 1, j = 0; i < N; i++) { int bit = N >> 1; for (; (j & bit) != 0; bit >>= 1) j ^= bit; j ^= bit; if (i < j) (a[i], a[j]) = (a[j], a[i]); }
            for (int len = 2; len <= N; len <<= 1)
            {
                var w = Complex.FromPolarCoordinates(1.0, 2.0 * Math.PI / len);
                for (int i = 0; i < N; i += len) { var t = Complex.One; for (int k = 0; k < len / 2; k++) { var u = a[i + k]; var v = a[i + k + len / 2] * t; a[i + k] = u + v; a[i + k + len / 2] = u - v; t *= w; } }
            }
        }

        /// <summary>Foam as it lies on the water, size x size x 2 bytes: R = how soon foam shows here (its lace of bubbles, dense knots first,
        /// thin threads last), G = the bubbles themselves, for the light. It repeats without a seam.</summary>
        public static byte[] Lace(int size, int seed)
        {
            var o = new byte[size * size * 2]; var rnd = new Random(seed);
            (float x, float z)[] Points(int cells) { var p = new (float, float)[cells * cells]; for (int i = 0; i < p.Length; i++) p[i] = ((float)rnd.NextDouble(), (float)rnd.NextDouble()); return p; }
            int[] scales = { 7, 17, 41 }; var pts = Array.ConvertAll(scales, Points);
            float Edge(int s, float u, float v)
            {   // distance to the wall between the two nearest points: the threads of the lace
                int c = scales[s]; float x = u * c, z = v * c; int cx = (int)x, cz = (int)z; float a = 9f, b = 9f;
                for (int dz = -1; dz <= 1; dz++) for (int dx = -1; dx <= 1; dx++)
                {
                    var p = pts[s][((cz + dz + c) % c) * c + (cx + dx + c) % c]; float ox = cx + dx + p.x - x, oz = cz + dz + p.z - z, d = MathF.Sqrt(ox * ox + oz * oz);
                    if (d < a) { b = a; a = d; } else if (d < b) b = d;
                }
                return b - a;
            }
            Parallel.For(0, size, z =>
            {
                for (int x = 0; x < size; x++)
                {
                    float u = (x + 0.5f) / size, v = (z + 0.5f) / size;
                    float wu = u + 0.012f * MathF.Sin(2f * MathF.PI * (3f * v + 0.2f)), wv = v + 0.012f * MathF.Sin(2f * MathF.PI * (3f * u + 0.7f));
                    wu -= MathF.Floor(wu); wv -= MathF.Floor(wv);
                    float big = 1f - Math.Clamp(Edge(0, wu, wv) / 0.55f, 0f, 1f), mid = 1f - Math.Clamp(Edge(1, wu, wv) / 0.5f, 0f, 1f), small = 1f - Math.Clamp(Edge(2, u, v) / 0.45f, 0f, 1f);
                    float lace = Math.Clamp(big * 0.45f + mid * 0.33f + small * 0.22f, 0f, 1f);
                    o[(z * size + x) * 2] = (byte)(lace * 255f);
                    o[(z * size + x) * 2 + 1] = (byte)(Math.Clamp(small * 0.6f + mid * 0.4f, 0f, 1f) * 255f);
                }
            });
            return o;
        }
    }
}
