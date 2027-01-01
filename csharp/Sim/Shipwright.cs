// Builds sailing ships, plank by plank (2026-12-26, developer: "boats look way more detailed and realistic"). Pure logic, no
// Godot: numbers in, meshes out; src/bridge/ShipBridge.cs hands them to the engine, src/view/ship_model.gd says which ship.
// The outline (Plan, Deck) is the one src/view/ship_model.gd uses for collisions, crews and guns: change both together.
// Metres, bow towards -Z, starboard +X, y = 0 the waterline.
// Every point of wood carries where it is on its plank (Uv: metres along, metres across) and what it is made of (Color.a):
// 0 painted planks, 1 bare deck, 2 spar, 3 rope, 4 iron, 5 gilt, 6 glass, 7 copper (x 1/8).

using System;
using System.Collections.Generic;
using System.Numerics;

namespace Sim
{
    public sealed class ShipPart
    {
        public string Name = ""; public Vector3 At; public float Swing;
        public readonly List<Vector3> Pos = new List<Vector3>(), Nrm = new List<Vector3>();
        public readonly List<Vector2> Uv = new List<Vector2>(), Uv2 = new List<Vector2>();
        public readonly List<uint> Color = new List<uint>();   // 0xAABBGGRR
        public readonly List<int> Tris = new List<int>();
        /// <summary>Front faces run clockwise in Godot, seen from where the normal points.</summary>
        public int[] Wound()
        {
            var t = Tris.ToArray();
            for (int i = 0; i + 2 < t.Length; i += 3)
            {
                var a = Pos[t[i]]; var g = Vector3.Cross(Pos[t[i + 1]] - a, Pos[t[i + 2]] - a);
                if (Vector3.Dot(g, Nrm[t[i]] + Nrm[t[i + 1]] + Nrm[t[i + 2]]) > 0f) (t[i + 1], t[i + 2]) = (t[i + 2], t[i + 1]);
            }
            return t;
        }
    }

    public sealed class ShipPlan
    {
        public string Kind = "sloop"; public float Length = 20f, Beam = 0.28f, Draft = 0.09f, Deck = 1.9f, Rail = 0.8f, Fore, Aft, Sprit = 0.3f;
        public bool Open; public int GunDecks;
        public List<(float u, float tall, string rig)> Masts = new List<(float, float, string)>();
        public uint Hull, Low, Wale, Strake, Trim, Inside = 0x35506e;  // 0xBBGGRR
        public int Plating, Sails, Rigging, Rudder;  // upgrades you can see
        public string Figure = "";                   // "", scroll, serpent, eagle
        public bool Fine = true;                     // near: every rope and pin. Far away: the hull, spars and sails
    }

    public sealed class Ship
    {
        public ShipPart Wood = new ShipPart { Name = "hull" };
        public readonly List<(ShipPart canvas, ShipPart spars)> Sails = new List<(ShipPart, ShipPart)>();
        public readonly List<Vector4> Solids = new List<Vector4>();  // things on deck you walk round: place, radius
        public Vector3 Name, Helm;  // where her name goes on the stern, where the helmsman stands
        public float NameWide;
    }

    public static class Shipwright
    {
        public const float PAINT = 0f, DECK = 1f, SPAR = 2f, ROPE = 3f, IRON = 4f, GILT = 5f, GLASS = 6f, COPPER = 7f;
        const uint WOOD = 0x2c4a6d, PALE = 0x7ea6c4, DARK = 0x1c2a3a, HEMP = 0x3d5468, TAR = 0x1c2229, BLACK = 0x26282a, GOLD = 0x3e93c8;
        const float PI = MathF.PI;

        static uint Col(uint rgb, float mat) => rgb & 0xFFFFFFu | (uint)(mat * 32f + 4f) << 24;
        static uint Mix(uint a, uint b, float k) { uint F(int s) { float x = a >> s & 255, y = b >> s & 255; return (uint)(x + (y - x) * k); } return F(0) | F(8) << 8 | F(16) << 16; }
        static uint Dim(uint a, float k) => Mix(0, a, k);

        // ------------------------------------------------------------------ the outline (= ship_model.gd)
        public static float Plan(float u) => u < 0.45f ? MathF.Max(MathF.Pow(MathF.Sin(u / 0.45f * PI / 2f), 0.75f), 0.03f) : 1f - 0.36f * MathF.Pow(MathF.Max(u - 0.55f, 0f) / 0.45f, 2f);
        static float Sheer(ShipPlan s, float u) => s.Deck + (u - 0.5f) * (u - 0.5f) * s.Length * 0.045f;
        public static float DeckAt(ShipPlan s, float u) => Sheer(s, u) + (u < 0.2f ? s.Fore : 0f) + (u > 0.7f ? s.Aft : 0f);

        static float S01(float x, float a, float b) { x = Math.Clamp((x - a) / (b - a), 0f, 1f); return x * x * (3f - 2f * x); }

        /// <summary>Half a cross-section: from the keel out round the bilge, up the side and in again to the rail.</summary>
        static Vector2[] Section(ShipPlan s, float u, int n)
        {
            float plan = Plan(u), h = s.Length * s.Beam * 0.5f * plan, deep = s.Length * s.Draft * (0.42f + 0.58f * MathF.Sqrt(plan)), low = Sheer(s, u), top = DeckAt(s, u);
            float fine = 0.30f + 0.70f * MathF.Pow(plan, 1.6f) * (1f - 0.45f * S01(u, 0.72f, 1f));  // sharp below at the ends, round amidships
            var c = new[] { new Vector2(0f, -deep), new Vector2(h * 0.30f * fine, -deep * 0.985f), new Vector2(h * (0.42f + 0.34f * fine), -deep * (0.55f + 0.16f * fine)), new Vector2(h * (0.72f + 0.24f * fine), -deep * 0.14f),
                new Vector2(h * 0.992f, low * 0.24f), new Vector2(h, low * 0.46f), new Vector2(h * 0.975f, low * 0.68f), new Vector2(h * 0.945f, low * 0.93f), new Vector2(h * 0.93f, MathF.Max(top, low * 0.99f)), new Vector2(h * 0.925f, top + s.Rail) };
            var o = new Vector2[n + 1]; int m = c.Length - 1;
            for (int i = 0; i <= n; i++)
            {
                float t = i / (float)n * m; int k = Math.Min((int)t, m - 1); float f = t - k; Vector2 P(int q) => c[Math.Clamp(q, 0, m)];
                var a = P(k - 1); var b = P(k); var d = P(k + 1); var e = P(k + 2);
                o[i] = 0.5f * (2f * b + (d - a) * f + (2f * a - 5f * b + 4f * d - e) * f * f + (3f * b - a - 3f * d + e) * f * f * f);
                if (k >= 7) o[i] = Vector2.Lerp(b, d, f);  // (straight up from the deck to the rail)
            }
            o[0].X = 0f; return o;
        }

        /// <summary>Her bones on the stocks: the keel on its blocks, stem and sternpost, then the frames, the first `share` of
        /// them from the middle out (as shipwrights raise them), and ribbands to hold them.</summary>
        public static ShipPart Frames(ShipPlan s, float share)
        {
            var p = new ShipPart { Name = "frames" }; uint oak = Col(0x4a6f96, SPAR), old = Col(0x2f4a68, SPAR); float L = s.Length, thick = Math.Clamp(L * 0.006f, 0.05f, 0.24f), deep = L * s.Draft; int all = Math.Clamp((int)(L / 0.9f), 7, 44);
            Box(p, new Vector3(0, -deep - thick, 0), new Vector3(thick, thick * 1.3f, L * 0.46f), oak); for (float z = -L * 0.42f; z < L * 0.43f; z += MathF.Max(L * 0.07f, 0.9f)) Box(p, new Vector3(0, -deep - thick * 3.6f, z), new Vector3(thick * 2.6f, thick * 1.3f, thick * 1.5f), old);
            if (share <= 0.06f) return p; Tube(p, new[] { new Vector3(0, -deep, -L * 0.45f), new Vector3(0, -deep * 0.3f, -L * 0.49f), Side(s, 0.01f, s.Deck + s.Fore, 0f) with { X = 0f } }, _ => thick * 1.2f, oak, 6); Tube(p, new[] { new Vector3(0, -deep, L * 0.46f), new Vector3(0, s.Deck, L * 0.485f) }, _ => thick * 1.2f, oak, 6);
            for (int k = 0; k < all; k++)
            {
                float u = 0.05f + 0.90f * (k + 0.5f) / all; if (MathF.Abs(u - 0.5f) / 0.46f > share) continue; float top = DeckAt(s, u) + s.Rail * 0.8f; var c = Section(s, u, 14);
                for (int side = -1; side <= 1; side += 2) { var line = new List<Vector3>(); foreach (var q in c) if (q.Y <= top) line.Add(new Vector3(side * MathF.Max(q.X - thick * 0.8f, 0f), q.Y, (u - 0.5f) * L + Rake(s, u, q.Y))); if (line.Count > 1) Tube(p, line, _ => thick, k % 3 == 0 ? old : oak, 4); }
                Box(p, new Vector3(0, s.Deck - thick, (u - 0.5f) * L), new Vector3(MathF.Max(WidthAt(s, u, s.Deck) - thick * 2f, 0.05f), thick * 0.7f, thick * 0.6f), oak);
            }
            if (share > 0.5f) foreach (float h in new[] { 0.25f, 0.7f }) for (int side = -1; side <= 1; side += 2) { var line = new List<Vector3>(); for (int k = 0; k <= 16; k++) { float u = 0.5f + (k / 16f - 0.5f) * 0.88f * share; line.Add(Side(s, u, s.Deck * h, side, thick * 0.6f)); } Tube(p, line, _ => thick * 0.45f, old, 4); }
            return p;
        }

        /// <summary>The stem rakes forward and curves up; nothing else leaves its place along her.</summary>
        static float Rake(ShipPlan s, float u, float y) => u >= 0.14f ? 0f : -s.Length * 0.050f * MathF.Pow(1f - u / 0.14f, 2f) * S01(y, -s.Length * s.Draft, s.Deck + s.Fore + s.Rail);

        static float WidthAt(ShipPlan s, float u, float y)
        {
            var c = Section(s, u, 40); for (int i = 0; i < 40; i++) if (c[i + 1].Y >= y && c[i + 1].Y > c[i].Y) { float f = Math.Clamp((y - c[i].Y) / MathF.Max(c[i + 1].Y - c[i].Y, 1e-5f), 0f, 1f); return c[i].X + (c[i + 1].X - c[i].X) * f; }
            return c[40].X;
        }

        static Vector3 Side(ShipPlan s, float u, float y, float side, float off = 0f) => new Vector3(side * (WidthAt(s, u, y) + off), y, (u - 0.5f) * s.Length + Rake(s, u, y));

        // ------------------------------------------------------------------ carpentry
        static int Put(ShipPart p, Vector3 at, Vector3 n, Vector2 uv, uint col, Vector2 uv2 = default) { p.Pos.Add(at); p.Nrm.Add(n); p.Uv.Add(uv); p.Uv2.Add(uv2); p.Color.Add(col); return p.Pos.Count - 1; }
        static void Tri(ShipPart p, int a, int b, int c) { p.Tris.Add(a); p.Tris.Add(b); p.Tris.Add(c); }
        static Vector3 Unit(Vector3 v) { float l = v.Length(); return l > 1e-9f ? v / l : Vector3.UnitY; }

        static void Quad(ShipPart p, Vector3 a, Vector3 b, Vector3 c, Vector3 d, uint col, Vector3 outward, float plank = 0.22f)
        {
            var n = Unit(Vector3.Cross(b - a, d - a)); if (Vector3.Dot(n, outward) < 0f) n = -n;
            var along = Unit(b - a); var across = Vector3.Cross(n, along); if ((d - a).Length() > (b - a).Length()) (along, across) = (across, along);
            Vector2 U(Vector3 q) => new Vector2(Vector3.Dot(q, along), Vector3.Dot(q, across)); var w = new Vector2(plank, 0f);
            int i = Put(p, a, n, U(a), col, w); Put(p, b, n, U(b), col, w); Put(p, c, n, U(c), col, w); Put(p, d, n, U(d), col, w); Tri(p, i, i + 1, i + 2); Tri(p, i, i + 2, i + 3);
        }

        /// <summary>A box about a middle, its edges taken off (they catch the light).</summary>
        static void Box(ShipPart p, Vector3 mid, Vector3 half, uint col, Quaternion? turn = null, float bevel = 0.02f, float plank = 0.3f)
        {
            var q = turn ?? Quaternion.Identity; float e = MathF.Min(bevel, MathF.Min(half.X, MathF.Min(half.Y, half.Z)) * 0.45f); var h = half - new Vector3(e);
            Vector3 T(float x, float y, float z) => mid + Vector3.Transform(new Vector3(x, y, z), q);
            for (int ax = 0; ax < 3; ax++) for (int s = -1; s <= 1; s += 2)
                {
                    Vector3 C(float a, float b, float up) => ax == 0 ? T(s * up, a, b) : ax == 1 ? T(a, s * up, b) : T(a, b, s * up);
                    float ha = ax == 0 ? h.Y : h.X, hb = ax == 2 ? h.Y : h.Z, f = ax == 0 ? half.X : ax == 1 ? half.Y : half.Z; var o = Vector3.Transform(ax == 0 ? new Vector3(s, 0, 0) : ax == 1 ? new Vector3(0, s, 0) : new Vector3(0, 0, s), q);
                    Quad(p, C(-ha, -hb, f), C(ha, -hb, f), C(ha, hb, f), C(-ha, hb, f), col, o, plank);
                }
            if (e < 0.004f) return;
            for (int a = -1; a <= 1; a += 2) for (int b = -1; b <= 1; b += 2)
                {
                    Quad(p, T(-h.X, a * half.Y, b * h.Z), T(h.X, a * half.Y, b * h.Z), T(h.X, a * h.Y, b * half.Z), T(-h.X, a * h.Y, b * half.Z), col, Vector3.Transform(new Vector3(0, a, b), q), plank);
                    Quad(p, T(a * half.X, -h.Y, b * h.Z), T(a * half.X, h.Y, b * h.Z), T(a * h.X, h.Y, b * half.Z), T(a * h.X, -h.Y, b * half.Z), col, Vector3.Transform(new Vector3(a, 0, b), q), plank);
                    Quad(p, T(a * half.X, b * h.Y, -h.Z), T(a * half.X, b * h.Y, h.Z), T(a * h.X, b * half.Y, h.Z), T(a * h.X, b * half.Y, -h.Z), col, Vector3.Transform(new Vector3(a, b, 0), q), plank);
                }
        }

        /// <summary>A round thing along a line of points: a spar, a rope, a hoop.</summary>
        static void Tube(ShipPart p, IList<Vector3> line, Func<float, float> r, uint col, int sides, bool cap = true)
        {
            int n = line.Count; var frame = Vector3.UnitX; int start = p.Pos.Count; float len = 0f;
            for (int i = 0; i < n; i++)
            {
                var t = Unit(i == 0 ? line[1] - line[0] : i == n - 1 ? line[n - 1] - line[n - 2] : line[i + 1] - line[i - 1]);
                if (i == 0) frame = Unit(Vector3.Cross(t, MathF.Abs(t.Y) < 0.9f ? Vector3.UnitY : Vector3.UnitX)); else frame = Unit(frame - t * Vector3.Dot(frame, t));
                var b = Vector3.Cross(t, frame); if (i > 0) len += Vector3.Distance(line[i], line[i - 1]); float rr = r(i / (float)(n - 1));
                for (int k = 0; k <= sides; k++) { float a = 2f * PI * k / sides; var o = frame * MathF.Cos(a) + b * MathF.Sin(a); Put(p, line[i] + o * rr, o, new Vector2(len, a * rr), col, new Vector2(0.6f, 0f)); }
            }
            for (int i = 0; i < n - 1; i++) for (int k = 0; k < sides; k++) { int a = start + i * (sides + 1) + k, b = a + sides + 1; Tri(p, a, a + 1, b + 1); Tri(p, a, b + 1, b); }
            if (!cap) return;
            foreach (int i in new[] { 0, n - 1 })
            {
                var t = Unit(i == 0 ? line[0] - line[1] : line[n - 1] - line[n - 2]); int c = Put(p, line[i], t, default, col, new Vector2(0.6f, 0f)), first = p.Pos.Count;
                for (int k = 0; k <= sides; k++) Put(p, p.Pos[start + i * (sides + 1) + k], t, default, col, new Vector2(0.6f, 0f));
                for (int k = 0; k < sides; k++) Tri(p, c, first + k, first + k + 1);
            }
        }
        static void Spar(ShipPart p, Vector3 a, Vector3 b, float ra, float rb, uint col, int sides = 8) => Tube(p, new[] { a, b }, f => ra + (rb - ra) * f, col, sides);
        /// <summary>A yard: thick in the middle, tapering to both ends.</summary>
        static void Yard(ShipPart p, Vector3 a, Vector3 b, float r, uint col, int sides = 8) => Tube(p, new[] { a, Vector3.Lerp(a, b, .25f), Vector3.Lerp(a, b, .5f), Vector3.Lerp(a, b, .75f), b }, f => r * (1f - 0.55f * MathF.Pow(MathF.Abs(f * 2f - 1f), 2f)), col, sides);

        static void Rope(ShipPart p, Vector3 a, Vector3 b, float r, float sag = 0f, uint col = HEMP)
        {
            int n = sag > 0f ? 7 : 2; var l = new Vector3[n]; for (int i = 0; i < n; i++) { float f = i / (float)(n - 1); l[i] = Vector3.Lerp(a, b, f) - new Vector3(0, sag * 4f * f * (1f - f), 0); }
            Tube(p, l, _ => r, Col(col, ROPE), 4, false);
        }

        /// <summary>Something turned on a lathe: rows of (radius, height) round an upright line.</summary>
        static void Lathe(ShipPart p, Vector3 at, Vector2[] rows, uint col, int sides, Quaternion? turn = null)
        {
            var q = turn ?? Quaternion.Identity; int start = p.Pos.Count;
            for (int i = 0; i < rows.Length; i++)
            {
                var d = i == 0 ? rows[1] - rows[0] : i == rows.Length - 1 ? rows[i] - rows[i - 1] : rows[i + 1] - rows[i - 1]; var nn = Vector2.Normalize(new Vector2(d.Y, -d.X) + new Vector2(1e-6f, 0f));
                for (int k = 0; k <= sides; k++) { float a = 2f * PI * k / sides, x = MathF.Cos(a), z = MathF.Sin(a); Put(p, at + Vector3.Transform(new Vector3(x * rows[i].X, rows[i].Y, z * rows[i].X), q), Unit(Vector3.Transform(new Vector3(x * nn.X, nn.Y, z * nn.X), q)), new Vector2(rows[i].Y, a * rows[i].X), col, new Vector2(0.6f, 0f)); }
            }
            for (int i = 0; i < rows.Length - 1; i++) for (int k = 0; k < sides; k++) { int a = start + i * (sides + 1) + k, b = a + sides + 1; Tri(p, a, a + 1, b + 1); Tri(p, a, b + 1, b); }
        }

        static void Ball(ShipPart p, Vector3 at, Vector3 r, uint col, Quaternion? turn = null, int sides = 10)
        {
            var q = turn ?? Quaternion.Identity; int start = p.Pos.Count, rows = Math.Max(4, sides / 2);
            for (int i = 0; i <= rows; i++) for (int k = 0; k <= sides; k++) { float a = PI * i / rows, b = 2f * PI * k / sides; var o = new Vector3(MathF.Sin(a) * MathF.Cos(b), MathF.Cos(a), MathF.Sin(a) * MathF.Sin(b)); Put(p, at + Vector3.Transform(o * r, q), Unit(Vector3.Transform(o / r, q)), new Vector2(b * r.X, a * r.Y), col, new Vector2(0.6f, 0f)); }
            for (int i = 0; i < rows; i++) for (int k = 0; k < sides; k++) { int a = start + i * (sides + 1) + k, b = a + sides + 1; Tri(p, a, a + 1, b + 1); Tri(p, a, b + 1, b); }
        }

        /// <summary>A plank bent along the hull at a height: wales, the rail, mouldings. high/thick in metres, thick outward.</summary>
        static void Strip(ShipPart p, ShipPlan s, Func<float, float> y, float high, float thick, uint col, float from, float to, int n, float sink = 0.01f)
        {
            foreach (float side in new[] { -1f, 1f })
            {
                Vector3[] was = null; Vector3 on = default; float len = 0f; Vector3 last = default;
                for (int i = 0; i <= n; i++)
                {
                    float u = from + (to - from) * i / n, yy = y(u); var low = Side(s, u, yy - high / 2f, side, -sink); var up = Side(s, u, yy + high / 2f, side, -sink);
                    var o = new Vector3(side * 0.94f, 0f, u < 0.45f ? -0.34f * (1f - u / 0.45f) : 0f); o = Unit(o);
                    var r = new[] { low, low + o * (thick + sink) * 0.98f + new Vector3(0, high * 0.10f, 0), up + o * (thick + sink) - new Vector3(0, high * 0.10f, 0), up };
                    if (i > 0) len += Vector3.Distance(low, last); last = low;
                    if (was != null)
                        for (int k = 0; k < 3; k++)
                        {
                            var nn = Unit(Vector3.Cross(r[k + 1] - r[k], was[k] - r[k])); if (Vector3.Dot(nn, k == 0 ? new Vector3(0, -1, 0) + o : k == 2 ? new Vector3(0, 1, 0) + o * 0.3f : o) < 0f) nn = -nn;
                            var w = new Vector2(high, 0f); int q = Put(p, was[k], nn, new Vector2(len - Vector3.Distance(low, on), k * high), col, w); Put(p, r[k], nn, new Vector2(len, k * high), col, w); Put(p, r[k + 1], nn, new Vector2(len, k * high + high * 0.9f), col, w); Put(p, was[k + 1], nn, new Vector2(len - Vector3.Distance(low, on), k * high + high * 0.9f), col, w); Tri(p, q, q + 1, q + 2); Tri(p, q, q + 2, q + 3);
                        }
                    was = r; on = low;
                }
            }
        }

        // ------------------------------------------------------------------ the ship
        public static Ship Build(ShipPlan s)
        {
            var ship = new Ship(); var w = ship.Wood; float L = s.Length, k = Math.Clamp(L / 24f, 0.32f, 1.9f);  // k: how big a timber is
            int stations = s.Fine ? Math.Clamp((int)(L * 2.2f), 44, 96) : 24, rows = s.Fine ? 26 : 12;
            HullSkin(w, s, stations, rows);
            float half = L * s.Beam * 0.5f; uint hull = Col(s.Hull, PAINT), wale = Col(s.Wale, PAINT), trim = Col(s.Trim, PAINT), bare = Col(WOOD, SPAR), dark = Col(DARK, SPAR), iron = Col(BLACK, IRON), gold = Col(GOLD, GILT);
            int sn = s.Fine ? 40 : 14;
            // wales, a rubbing strake, mouldings either side of the gun strake
            Strip(w, s, u => Sheer(s, u) * 0.30f, 0.26f * k, 0.075f * k, wale, 0.012f, 0.998f, sn); Strip(w, s, u => Sheer(s, u) * 0.52f, 0.20f * k, 0.060f * k, wale, 0.012f, 0.998f, sn);
            if (s.Fine) { Strip(w, s, u => Sheer(s, u) * 0.92f, 0.07f * k, 0.045f * k, trim, 0.012f, 0.998f, sn); if (!s.Open) Strip(w, s, u => Sheer(s, u) * 1.02f, 0.05f * k, 0.03f * k, trim, 0.012f, 0.998f, sn); }
            Rails(w, s, k, sn);
            Decks(w, ship, s, k);
            Stem(w, s, k); Stern(w, ship, s, k);
            if (s.Open) Launch(w, s, k); else Fittings(w, ship, s, k);
            Rig(ship, s, k);
            float hu = 0.83f, hy = s.Open ? s.Deck : DeckAt(s, hu); ship.Helm = new Vector3(0, hy - 0.1f, (hu - 0.5f) * L);
            return ship;
        }

        static void HullSkin(ShipPart w, ShipPlan s, int stations, int rows)
        {
            var cuts = new List<float>(); for (int i = 0; i <= stations; i++) { float u = i / (float)stations; cuts.Add(u * u * (3f - 2f * u) * 0.35f + u * 0.65f); }  // (closer together at the ends, where she curves)
            if (s.Fore > 0f) { cuts.Add(0.1995f); cuts.Add(0.2005f); } if (s.Aft > 0f) { cuts.Add(0.6995f); cuts.Add(0.7005f); } cuts.Sort();
            float mid = 0f; { var c = Section(s, 0.5f, rows); for (int i = 1; i <= rows; i++) mid += Vector2.Distance(c[i], c[i - 1]); }
            uint low = s.Plating > 0 ? Col(0x3a62a0, COPPER) : Col(s.Low, PAINT);
            foreach (float side in new[] { -1f, 1f })
            {
                Vector3[] was = null, wasN = null; float[] wasV = null; float wasU = 0f, wasUU = 0f;
                foreach (float u in cuts)
                {
                    var c = Section(s, u, rows); var c2 = Section(s, MathF.Min(u + 0.004f, 1f), rows); var c0 = Section(s, MathF.Max(u - 0.004f, 0f), rows); float z = (u - 0.5f) * s.Length, uu = u * s.Length;
                    var p = new Vector3[rows + 1]; var n = new Vector3[rows + 1]; var v = new float[rows + 1];
                    for (int i = 0; i <= rows; i++)
                    {
                        p[i] = new Vector3(side * c[i].X, c[i].Y, z + Rake(s, u, c[i].Y)); if (i > 0) v[i] = v[i - 1] + Vector2.Distance(c[i], c[i - 1]);
                        var up = c[Math.Min(i + 1, rows)] - c[Math.Max(i - 1, 0)]; float du = MathF.Max((MathF.Min(u + 0.004f, 1f) - MathF.Max(u - 0.004f, 0f)) * s.Length, 1e-4f);
                        var tUp = new Vector3(side * up.X, up.Y, 0f); bool step = MathF.Abs(DeckAt(s, MathF.Min(u + 0.004f, 1f)) - DeckAt(s, MathF.Max(u - 0.004f, 0f))) > 0.2f;
                        var tAl = new Vector3(side * (c2[i].X - c0[i].X) / du, step ? 0f : (c2[i].Y - c0[i].Y) / du, 1f); n[i] = Unit(Vector3.Cross(tAl, tUp)); if (n[i].X * side < 0f && MathF.Abs(n[i].X) > 0.05f || n[i].Y > 0.8f) n[i] = -n[i];
                        if (i == 0) n[i] = Unit(new Vector3(side * 0.4f, -1f, 0f));
                    }
                    for (int i = 0; i <= rows; i++) v[i] *= mid / v[rows];  // (as many strakes at the bow as amidships, only narrower: planks taper)
                    if (was != null)
                        for (int i = 0; i < rows; i++)
                        {
                            float y = (p[i].Y + p[i + 1].Y + was[i].Y + was[i + 1].Y) * 0.25f, sh = Sheer(s, u); uint col = y < 0.16f ? low : y < sh * 0.555f ? Col(s.Hull, PAINT) : y < sh * 0.915f ? Col(s.Strake, PAINT) : y < sh ? Col(s.Hull, PAINT) : Col(Mix(s.Hull, s.Trim, 0.12f), PAINT);
                            var wd = new Vector2(Math.Clamp(s.Length * 0.0095f, 0.13f, 0.30f), 0f);
                            int q = Put(w, was[i], wasN[i], new Vector2(wasUU, wasV[i]), col, wd); Put(w, p[i], n[i], new Vector2(uu, v[i]), col, wd); Put(w, p[i + 1], n[i + 1], new Vector2(uu, v[i + 1]), col, wd); Put(w, was[i + 1], wasN[i + 1], new Vector2(wasUU, wasV[i + 1]), col, wd); Tri(w, q, q + 1, q + 2); Tri(w, q, q + 2, q + 3);
                        }
                    was = p; wasN = n; wasV = v; wasU = u; wasUU = uu;
                }
            }
        }

        // ------------------------------------------------------------------ what you can touch (2026-12-26)
        /// <summary>The ship as a solid thing, three corners a triangle: her sides as they are drawn, the stern, every deck,
        /// the bulwarks and the rail, the faces of the raised decks and a ramp where each ladder stands.</summary>
        public static List<Vector3> Solid(ShipPlan s)
        {
            var o = new List<Vector3>(); float L = s.Length; const int ROWS = 7;
            void Q(Vector3 a, Vector3 b, Vector3 c, Vector3 d) { o.Add(a); o.Add(b); o.Add(c); o.Add(a); o.Add(c); o.Add(d); }
            var us = new List<float> { 0f, 0.03f, 0.08f, 0.14f, 0.1995f, 0.2005f, 0.3f, 0.42f, 0.56f, 0.6995f, 0.7005f, 0.8f, 0.9f, 1f };
            float Y(float u) => s.Open ? s.Deck : DeckAt(s, u);
            for (int i = 0; i + 1 < us.Count; i++)
            {
                float u0 = us[i], u1 = us[i + 1]; var c0 = Section(s, u0, ROWS * 2); var c1 = Section(s, u1, ROWS * 2);
                float y0 = Y(u0), y1 = Y(u1), t0 = DeckAt(s, u0) + s.Rail, t1 = DeckAt(s, u1) + s.Rail;
                foreach (float side in new[] { -1f, 1f })
                {
                    Vector3 P(Vector2 c, float u) => new Vector3(side * c.X, c.Y, (u - 0.5f) * L + Rake(s, u, c.Y));
                    for (int r = 0; r < ROWS; r++) Q(P(c0[r * 2], u0), P(c1[r * 2], u1), P(c1[r * 2 + 2], u1), P(c0[r * 2 + 2], u0));
                    Vector3 I(float u, float y) => new Vector3(side * Inner(s, u, y), y, (u - 0.5f) * L + Rake(s, u, y)); Vector3 E(float u, float y) => new Vector3(side * WidthAt(s, u, y - 0.02f), y, (u - 0.5f) * L + Rake(s, u, y));
                    Q(I(u0, y0), I(u1, y1), I(u1, t1), I(u0, t0)); Q(I(u0, t0), I(u1, t1), E(u1, t1), E(u0, t0));
                }
                float w0 = Inner(s, u0, y0 + 0.05f), w1 = Inner(s, u1, y1 + 0.05f), z0 = (u0 - 0.5f) * L + Rake(s, u0, y0), z1 = (u1 - 0.5f) * L + Rake(s, u1, y1);
                Q(new Vector3(-w0, y0, z0), new Vector3(w0, y0, z0), new Vector3(w1, y1, z1), new Vector3(-w1, y1, z1));  // (between two decks this is the face of the higher one)
            }
            var st = Section(s, 1f, ROWS * 2);  // the stern
            for (int r = 0; r < ROWS; r++) { var a = st[r * 2]; var b = st[r * 2 + 2]; float z = L * 0.5f; Q(new Vector3(-a.X, a.Y, z), new Vector3(a.X, a.Y, z), new Vector3(b.X, b.Y, z), new Vector3(-b.X, b.Y, z)); }
            if (!s.Open)
                foreach (var (u, up, face) in new[] { (0.2f, s.Fore, 1f), (0.7f, s.Aft, -1f) })
                {
                    if (up <= 0.05f) continue;
                    float y = Sheer(s, u), z = (u - 0.5f) * L, lx = Inner(s, u, y + 0.1f) * 0.74f, run = up * 1.25f;  // (a little easier than the ladder looks: nobody climbs steeper on foot)
                    foreach (float side in new[] { -1f, 1f }) Q(new Vector3(side * lx - 0.45f, y - 0.02f, z + face * run), new Vector3(side * lx + 0.45f, y - 0.02f, z + face * run), new Vector3(side * lx + 0.45f, y + up, z - face * 0.05f), new Vector3(side * lx - 0.45f, y + up, z - face * 0.05f));
                }
            return o;
        }

        /// <summary>The same hull rounded off (no hollows), for a ship that has to push others about: her sides from the bilge to the deck.</summary>
        public static List<Vector3> Round(ShipPlan s, float low, float over)
        {
            var o = new List<Vector3>();
            foreach (float u in new[] { 0f, 0.06f, 0.14f, 0.25f, 0.45f, 0.6f, 0.8f, 1f })
                foreach (float y in new[] { low, s.Deck * 0.45f, s.Deck + over })
                    foreach (float side in new[] { -1f, 1f }) o.Add(new Vector3(side * WidthAt(s, u, y), y, (u - 0.5f) * s.Length + Rake(s, u, y)));
            return o;
        }

        /// <summary>Half the room there is on deck at u, and how high the deck lies there.</summary>
        public static Vector2 Room(ShipPlan s, float u) { float y = s.Open ? s.Deck : DeckAt(s, u); return new Vector2(Inner(s, u, y + 0.05f), y); }

        static float Inner(ShipPlan s, float u, float y) => MathF.Max(WidthAt(s, u, y) - Math.Clamp(s.Length * 0.006f, 0.05f, 0.22f), 0f);

        /// <summary>Bulwarks from inside, the timbers that hold them, and the rail on top.</summary>
        static void Rails(ShipPart w, ShipPlan s, float k, int n)
        {
            float L = s.Length; var runs = new List<(float a, float b)>(); float f = s.Fore > 0f ? 0.2f : 0.02f, q = s.Aft > 0f ? 0.7f : 0.998f;
            if (s.Fore > 0f) runs.Add((0.02f, 0.1995f)); runs.Add((f + 0.001f, q - 0.001f)); if (s.Aft > 0f) runs.Add((0.7005f, 0.998f));
            uint inside = Col(s.Inside, PAINT), cap = Col(Mix(s.Trim, WOOD, 0.75f), SPAR);
            foreach (var (a, b) in runs)
            {
                int m = Math.Max(3, (int)(n * (b - a)));
                foreach (float side in new[] { -1f, 1f })
                    for (int i = 0; i < m; i++)
                    {
                        float u0 = a + (b - a) * i / m, u1 = a + (b - a) * (i + 1) / m, y0 = s.Open ? s.Deck : DeckAt(s, u0), y1 = s.Open ? s.Deck : DeckAt(s, u1), t0 = DeckAt(s, u0) + s.Rail, t1 = DeckAt(s, u1) + s.Rail;
                        Vector3 P(float u, float y) => new Vector3(side * Inner(s, u, y), y, (u - 0.5f) * L + Rake(s, u, y));
                        Quad(w, P(u0, y0), P(u1, y1), P(u1, t1), P(u0, t0), inside, new Vector3(-side, 0, 0), 0.2f * k);
                        // the cap rail, sticking out a little either side
                        Vector3 C(float u, float t, float off, float up) => new Vector3(side * MathF.Max(WidthAt(s, u, t - 0.02f) + off, 0.02f), t + up, (u - 0.5f) * L + Rake(s, u, t)); float o = 0.05f * k, inn = -Math.Clamp(L * 0.006f, 0.05f, 0.22f) - 0.07f * k, h = 0.07f * k;
                        Quad(w, C(u0, t0, inn, h), C(u1, t1, inn, h), C(u1, t1, o, h), C(u0, t0, o, h), cap, Vector3.UnitY, 0.6f); Quad(w, C(u0, t0, o, 0), C(u1, t1, o, 0), C(u1, t1, o, h), C(u0, t0, o, h), cap, new Vector3(side, 0, 0), 0.6f); Quad(w, C(u0, t0, inn, 0), C(u1, t1, inn, 0), C(u1, t1, inn, h), C(u0, t0, inn, h), cap, new Vector3(-side, 0, 0), 0.6f);
                    }
                if (!s.Fine) continue;
                int posts = Math.Max(2, (int)((b - a) * L / (s.Open ? 0.75f : 1.15f)));
                for (int i = 0; i <= posts; i++)
                {
                    float u = Math.Clamp(a + (b - a) * i / posts, a + 0.004f, b - 0.004f), y0 = s.Open ? s.Deck : DeckAt(s, u), t = DeckAt(s, u) + s.Rail;
                    foreach (float side in new[] { -1f, 1f }) Box(w, new Vector3(side * (Inner(s, u, (y0 + t) / 2f) - 0.04f * k), (y0 + t) / 2f, (u - 0.5f) * L + Rake(s, u, t)), new Vector3(0.055f * k, (t - y0) / 2f, 0.06f * k), Col(Dim(s.Inside, 0.85f), PAINT), null, 0.012f);
                }
            }
        }

        static void Decks(ShipPart w, Ship ship, ShipPlan s, float k)
        {
            float L = s.Length; uint deck = Col(PALE, DECK), water = Col(Dim(WOOD, 0.8f), SPAR); var levels = new List<(float a, float b, float up)>();
            if (s.Open) levels.Add((0.03f, 0.995f, 0f)); else { if (s.Fore > 0f) levels.Add((0.012f, 0.2f, s.Fore)); levels.Add((s.Fore > 0f ? 0.2f : 0.012f, s.Aft > 0f ? 0.7f : 0.998f, 0f)); if (s.Aft > 0f) levels.Add((0.7f, 0.998f, s.Aft)); }
            foreach (var (a, b, up) in levels)
            {
                int m = Math.Max(2, (int)((s.Fine ? 30 : 12) * (b - a)));
                for (int i = 0; i < m; i++)
                {
                    float u0 = a + (b - a) * i / m, u1 = a + (b - a) * (i + 1) / m, z0 = (u0 - 0.5f) * L, z1 = (u1 - 0.5f) * L, y0 = s.Open ? s.Deck : Sheer(s, u0) + up, y1 = s.Open ? s.Deck : Sheer(s, u1) + up, w0 = Inner(s, u0, y0 + 0.05f) + 0.02f, w1 = Inner(s, u1, y1 + 0.05f) + 0.02f, r0 = Rake(s, u0, y0), r1 = Rake(s, u1, y1), camber = s.Open ? 0f : 0.012f;
                    var wd = new Vector2(Math.Clamp(0.17f * k, 0.13f, 0.24f), 0f);
                    for (int c = -4; c < 4; c++)  // (a deck is a little higher in the middle: water runs off it)
                    {
                        float x0 = c / 4f, x1 = (c + 1) / 4f; float H(float x, float ww) => camber * ww * (1f - x * x); var n = Unit(new Vector3((x0 + x1) * camber, 1f, 0f));
                        int q = Put(w, new Vector3(x0 * w0, y0 + H(x0, w0), z0 + r0), n, new Vector2(z0, x0 * w0), deck, wd); Put(w, new Vector3(x1 * w0, y0 + H(x1, w0), z0 + r0), n, new Vector2(z0, x1 * w0), deck, wd); Put(w, new Vector3(x1 * w1, y1 + H(x1, w1), z1 + r1), n, new Vector2(z1, x1 * w1), deck, wd); Put(w, new Vector3(x0 * w1, y1 + H(x0, w1), z1 + r1), n, new Vector2(z1, x0 * w1), deck, wd); Tri(w, q, q + 1, q + 2); Tri(w, q, q + 2, q + 3);
                    }
                    if (s.Fine) foreach (float side in new[] { -1f, 1f }) Quad(w, new Vector3(side * (w0 - 0.16f * k), y0 + 0.025f, z0 + r0), new Vector3(side * (w1 - 0.16f * k), y1 + 0.025f, z1 + r1), new Vector3(side * w1, y1 + 0.06f * k, z1 + r1), new Vector3(side * w0, y0 + 0.06f * k, z0 + r0), water, new Vector3(-side * 0.3f, 1f, 0f), 0.6f);
                }
            }
            if (s.Open) return;
            // the faces of the raised decks: planked, with a door, windows and ladders; a carved rail along the top
            foreach (var (u, up, face) in new[] { (0.2f, s.Fore, 1f), (0.7f, s.Aft, -1f) })
            {
                if (up <= 0.2f) continue;
                float y = Sheer(s, u), z = (u - 0.5f) * L, x = Inner(s, u, y + 0.1f); var o = new Vector3(0, 0, face);
                Quad(w, new Vector3(-x, y, z), new Vector3(x, y, z), new Vector3(x, y + up, z), new Vector3(-x, y + up, z), Col(Mix(s.Hull, s.Trim, 0.18f), PAINT), o, 0.2f * k);
                Box(w, new Vector3(0, y + up, z + face * 0.05f * k), new Vector3(x, 0.07f * k, 0.10f * k), Col(s.Trim, PAINT));
                if (!s.Fine) continue;
                if (up > 1.15f)
                {
                    Box(w, new Vector3(0, y + MathF.Min(up * 0.46f, 0.95f), z + face * 0.03f), new Vector3(0.42f, MathF.Min(up * 0.46f, 0.95f), 0.05f), Col(DARK, SPAR), null, 0.02f, 0.18f); Box(w, new Vector3(0.28f, y + 0.9f, z + face * 0.10f), new Vector3(0.03f, 0.03f, 0.04f), Col(GOLD, GILT));
                    foreach (float side in new[] { -1f, 1f }) Window(w, new Vector3(side * x * 0.55f, y + up * 0.62f, z + face * 0.02f), new Vector3(1, 0, 0), Vector3.UnitY, o, 0.30f * MathF.Min(k, 1.2f), MathF.Min(up * 0.22f, 0.42f), Col(s.Trim, PAINT));
                }
                float lx = x * 0.74f; int steps = Math.Max(3, (int)(up / 0.24f));  // ladders, one each side
                foreach (float side in new[] { -1f, 1f })
                {
                    float run = up * 0.62f; foreach (float r in new[] { -0.32f, 0.32f }) { var a = new Vector3(side * lx + r, y, z + face * run); var b = new Vector3(side * lx + r, y + up, z + face * 0.02f); var d = b - a; Box(w, (a + b) / 2f, new Vector3(0.03f, 0.075f, d.Length() / 2f), Col(WOOD, SPAR), Between(Vector3.UnitZ, Unit(d))); }
                    for (int i = 1; i < steps; i++) Box(w, new Vector3(side * lx, y + up * i / steps, z + face * run * (1f - i / (float)steps)), new Vector3(0.30f, 0.018f, 0.10f), Col(PALE, DECK), null, 0.01f);
                }
                Balusters(w, new Vector3(-x * 0.55f, y + up, z), new Vector3(x * 0.55f, y + up, z), s.Rail, k, Col(s.Trim, PAINT)); foreach (float side in new[] { -1f, 1f }) Balusters(w, new Vector3(side * x * 0.90f, y + up, z), new Vector3(side * x, y + up, z), s.Rail, k, Col(s.Trim, PAINT));
            }
        }

        static Quaternion Between(Vector3 a, Vector3 b) { var c = Vector3.Cross(a, b); float w = 1f + Vector3.Dot(a, b); return w < 1e-5f ? Quaternion.CreateFromAxisAngle(Vector3.UnitX, PI) : Quaternion.Normalize(new Quaternion(c, w)); }

        static readonly Vector2[] BALUSTER = { new(0.030f, 0f), new(0.030f, 0.10f), new(0.018f, 0.16f), new(0.034f, 0.36f), new(0.030f, 0.48f), new(0.014f, 0.70f), new(0.026f, 0.86f), new(0.026f, 1f) };
        static void Balusters(ShipPart w, Vector3 a, Vector3 b, float high, float k, uint col)
        {
            float len = Vector3.Distance(a, b); int n = Math.Max(1, (int)(len / 0.24f)); var rows = new Vector2[BALUSTER.Length]; for (int i = 0; i < rows.Length; i++) rows[i] = new Vector2(BALUSTER[i].X * MathF.Max(k, 0.8f) * 1.2f, BALUSTER[i].Y * high);
            for (int i = 0; i <= n; i++) Lathe(w, Vector3.Lerp(a, b, i / (float)n), rows, col, 6);
            var d = b - a; Box(w, (a + b) / 2f + new Vector3(0, high, 0), new Vector3(len / 2f + 0.05f, 0.045f, 0.07f * k), Col(WOOD, SPAR), Between(Vector3.UnitX, Unit(d)));
        }

        /// <summary>A window: frame, bars and panes, looking along `o`. x, y = its own right and up; hw, hh = half its size.</summary>
        static void Window(ShipPart w, Vector3 at, Vector3 x, Vector3 y, Vector3 o, float hw, float hh, uint frame)
        {
            Vector3 P(float a, float b, float c) => at + x * (a * hw) + y * (b * hh) + o * c; Quad(w, P(-1, -1, 0.015f), P(1, -1, 0.015f), P(1, 1, 0.015f), P(-1, 1, 0.015f), Col(0x6fb2d8, GLASS), o);
            void Bar(Vector3 a, Vector3 b, float r, float deep) { var d = b - a; var side = Unit(Vector3.Cross(o, d)) * r; Quad(w, a - side + o * deep, b - side + o * deep, b + side + o * deep, a + side + o * deep, frame, o); Quad(w, a + side + o * deep, b + side + o * deep, b + side, a + side, frame, side); Quad(w, a - side + o * deep, b - side + o * deep, b - side, a - side, frame, -side); }
            float t = MathF.Min(hw, hh) * 0.16f; Bar(P(-1, -1.05f, 0), P(-1, 1.05f, 0), t, 0.07f); Bar(P(1, -1.05f, 0), P(1, 1.05f, 0), t, 0.07f); Bar(P(-1.08f, 1, 0), P(1.08f, 1, 0), t, 0.08f); Bar(P(-1.12f, -1, 0), P(1.12f, -1, 0), t * 1.3f, 0.10f);
            Bar(P(0, -1, 0), P(0, 1, 0), t * 0.4f, 0.045f); for (int i = -1; i <= 1; i += 2) Bar(P(-1, i * 0.33f, 0), P(1, i * 0.33f, 0), t * 0.4f, 0.045f);
        }

        /// <summary>Keel, stem, the knee of the head with its rails, the figure under the bowsprit, anchors.</summary>
        static void Stem(ShipPart w, ShipPlan s, float k)
        {
            float L = s.Length, deep = L * s.Draft; uint wood = Col(Dim(s.Wale, 1.0f), PAINT), gold = Col(GOLD, GILT); int n = s.Fine ? 16 : 7; float t = 0.10f * k;
            // the stem: a curved timber up her very front, from the keel to over the rail
            var line = new List<Vector3>(); for (int i = 0; i <= n; i++) { float f = i / (float)n, d0 = L * s.Draft * (0.42f + 0.58f * MathF.Sqrt(Plan(0f))), y = -d0 - 0.05f + (DeckAt(s, 0f) + s.Rail + 0.15f * k + d0) * f; line.Add(new Vector3(0, y, -0.5f * L + Rake(s, 0f, y) - 0.05f * k - (s.Open ? 0f : 0.35f * k * S01(f, 0.35f, 0.8f)) + 0.55f * k * MathF.Pow(1f - f, 4f))); }
            for (int i = 0; i < n; i++)
            {
                var a = line[i]; var b = line[i + 1]; var back = new Vector3(0, 0, 0.45f * k); foreach (float side in new[] { -1f, 1f }) { var o = new Vector3(side * t, 0, 0); Quad(w, a + o, b + o, b + o + back, a + o + back, wood, o, 0.5f); }
                Quad(w, a - new Vector3(t, 0, 0), a + new Vector3(t, 0, 0), b + new Vector3(t, 0, 0), b - new Vector3(t, 0, 0), wood, new Vector3(0, 0, -1), 0.5f);
            }
            var top = line[n]; Box(w, top + new Vector3(0, 0, 0.2f * k), new Vector3(t * 1.1f, 0.05f * k, 0.28f * k), Col(s.Trim, PAINT));
            // the keel: straight, with the deadwood between it and her rising ends
            float under = -deep - 0.20f * k; Vector3 was = default; bool some = false; int cuts = s.Fine ? 20 : 8;
            for (int i = 0; i <= cuts; i++)
            {
                float u = 0.03f + 0.965f * i / cuts, z = (u - 0.5f) * L, up = -L * s.Draft * (0.42f + 0.58f * MathF.Sqrt(Plan(u))) + 0.04f, foot = under + (u < 0.12f ? deep * 0.45f * MathF.Pow(1f - (u - 0.03f) / 0.09f, 2f) : 0f); var now = new Vector3(up, foot, z);
                if (some) { foreach (float side in new[] { -1f, 1f }) { var o = new Vector3(side * t, 0, 0); Quad(w, new Vector3(0, was.X, was.Z) + o, new Vector3(0, now.X, now.Z) + o, new Vector3(0, now.Y, now.Z) + o, new Vector3(0, was.Y, was.Z) + o, Col(s.Low, PAINT), o, 0.4f); } Quad(w, new Vector3(-t, was.Y, was.Z), new Vector3(t, was.Y, was.Z), new Vector3(t, now.Y, now.Z), new Vector3(-t, now.Y, now.Z), Col(s.Low, PAINT), -Vector3.UnitY, 0.4f); }
                was = now; some = true;
            }
            if (s.Open || !s.Fine) return;
            // head rails: three carved curves from the bow to the figure
            var fig = new Vector3(0, line[n].Y - 0.55f * k, line[n].Z - 0.45f * k);
            foreach (float side in new[] { -1f, 1f })
                for (int r = 0; r < 3; r++)
                {
                    float y0 = DeckAt(s, 0.05f) + s.Rail * (0.75f - 0.42f * r) - r * 0.18f * k; var a = Side(s, 0.055f, y0, side, 0.03f); var b = fig + new Vector3(side * 0.10f * k, -0.10f * k - r * 0.22f * k, 0.18f * k * r);
                    var c = new List<Vector3>(); for (int i = 0; i <= 8; i++) { float f = i / 8f; c.Add(Vector3.Lerp(a, b, f) - new Vector3(0, MathF.Sin(f * PI) * 0.28f * k, 0) + new Vector3(side * MathF.Sin(f * PI) * 0.06f * k, 0, 0)); }
                    Tube(w, c, _ => 0.045f * k * (1f - 0.15f * r), r == 1 ? gold : Col(s.Trim, PAINT), 6);
                }
            Figure(w, s, fig, k);
            // catheads and anchors
            foreach (float side in new[] { -1f, 1f })
            {
                float u = 0.115f, y = DeckAt(s, u) + s.Rail * 0.9f; var root = Side(s, u, y, side, -0.3f * k); var tip = root + new Vector3(side * 0.95f * k, 0.16f * k, -0.45f * k); var d = tip - root; Box(w, (root + tip) / 2f, new Vector3(0.075f * k, 0.085f * k, d.Length() / 2f), Col(s.Wale, PAINT), Between(Vector3.UnitZ, Unit(d)));
                var ring = tip + new Vector3(0, -0.45f * k, 0); Rope(w, tip, ring, 0.018f * k); Anchor(w, ring, k, side); Rope(w, ring, Side(s, 0.07f, Sheer(s, 0.07f) * 0.72f, side, 0.02f), 0.030f * k, 0.25f * k);
            }
        }

        static void Anchor(ShipPart w, Vector3 ring, float k, float side)
        {
            uint iron = Col(BLACK, IRON); float l = 1.35f * k; var foot = ring + new Vector3(-side * 0.12f * k, -l, 0.18f * k); Tube(w, new[] { ring, foot }, f => (0.035f + 0.02f * f) * k, iron, 6);
            var arm = new List<Vector3>(); for (int i = 0; i <= 8; i++) { float a = -1.05f + 2.1f * i / 8f; arm.Add(foot + new Vector3(0, (1f - MathF.Cos(a)) * 0.62f * k, MathF.Sin(a) * 0.62f * k)); } Tube(w, arm, f => 0.045f * k * (1f - 0.45f * MathF.Abs(f * 2f - 1f)), iron, 6);
            foreach (int e in new[] { 0, 8 }) Box(w, arm[e] + new Vector3(0, -0.04f * k, 0), new Vector3(0.10f * k, 0.14f * k, 0.02f * k), iron, Quaternion.CreateFromAxisAngle(Vector3.UnitX, e == 0 ? 0.6f : -0.6f));
            Box(w, ring + new Vector3(0, -0.16f * k, 0), new Vector3(0.62f * k, 0.055f * k, 0.055f * k), Col(WOOD, SPAR));
        }

        static void Figure(ShipPart w, ShipPlan s, Vector3 at, float k)
        {
            uint gold = Col(GOLD, GILT);
            void Curl(float side, float r, float turns, Vector3 mid) { var l = new List<Vector3>(); int n = 26; for (int i = 0; i <= n; i++) { float f = i / (float)n, a = f * turns * 2f * PI, q = r * (1f - 0.82f * f); l.Add(mid + new Vector3(side * 0.02f * k * f, MathF.Cos(a) * q, -MathF.Sin(a) * q)); } Tube(w, l, f => 0.085f * k * (1f - 0.6f * f), gold, 7); }
            switch (s.Figure)
            {
                case "serpent":
                    {
                        var l = new List<Vector3>(); for (int i = 0; i <= 18; i++) { float f = i / 18f; l.Add(at + new Vector3(0, (-0.55f + 1.75f * f + 0.18f * MathF.Sin(f * 7f)) * k, (0.35f - 0.95f * MathF.Sin(f * 2.4f)) * k)); } Tube(w, l, f => (0.19f - 0.09f * f) * k, gold, 10);
                        var h = l[18]; Ball(w, h + new Vector3(0, 0.05f, -0.16f) * k, new Vector3(0.13f, 0.12f, 0.28f) * k, gold); Ball(w, h + new Vector3(0, -0.07f, -0.20f) * k, new Vector3(0.09f, 0.05f, 0.20f) * k, gold, Quaternion.CreateFromAxisAngle(Vector3.UnitX, -0.35f));
                        for (int i = 2; i < 17; i += 2) Tube(w, new[] { l[i] + new Vector3(0, 0.02f, 0.08f) * k, l[i] + new Vector3(0, 0.16f, 0.30f) * k }, f => 0.05f * k * (1f - 0.9f * f), gold, 5); foreach (float x in new[] { -1f, 1f }) { Tube(w, new[] { h + new Vector3(x * 0.07f, 0.12f, -0.02f) * k, h + new Vector3(x * 0.14f, 0.36f, 0.20f) * k }, f => 0.03f * k * (1f - 0.9f * f), gold, 5); Ball(w, h + new Vector3(x * 0.09f, 0.09f, -0.26f) * k, new Vector3(0.03f) * k, Col(0x1a1a60, GILT)); }
                        break;
                    }
                case "eagle":
                    {
                        Ball(w, at + new Vector3(0, 0.10f, -0.10f) * k, new Vector3(0.22f, 0.42f, 0.24f) * k, gold, Quaternion.CreateFromAxisAngle(Vector3.UnitX, 0.55f)); var h = at + new Vector3(0, 0.58f, -0.42f) * k; Ball(w, h, new Vector3(0.12f, 0.13f, 0.17f) * k, gold); Tube(w, new[] { h + new Vector3(0, 0.01f, -0.13f) * k, h + new Vector3(0, -0.02f, -0.26f) * k, h + new Vector3(0, -0.10f, -0.29f) * k }, f => 0.055f * k * (1f - 0.85f * f), gold, 6);
                        foreach (float side in new[] { -1f, 1f }) for (int i = 0; i < 7; i++) { float f = i / 6f; var a = at + new Vector3(side * 0.16f, 0.30f - 0.10f * f, -0.05f + 0.10f * f) * k; var b = a + new Vector3(side * (0.55f - 0.25f * f), 0.55f - 0.75f * f, 0.75f + 0.25f * f) * k; Tube(w, new[] { a, Vector3.Lerp(a, b, .5f) + new Vector3(side * 0.12f * k, 0.05f * k, 0), b }, q => 0.055f * k * (1f - 0.7f * q), gold, 5); }
                        break;
                    }
                case "":
                    Curl(0f, 0.20f * k, 1.4f, at); break;
                default:
                    foreach (float side in new[] { -1f, 1f }) Curl(side, 0.36f * k, 2.2f, at + new Vector3(side * 0.09f * k, 0.05f * k, -0.05f * k)); break;
            }
        }

        /// <summary>The transom: planks, windows with bars, carved mouldings, quarter galleries, lantern posts, rudder.</summary>
        static void Stern(ShipPart w, Ship ship, ShipPlan s, float k)
        {
            float L = s.Length, z = L * 0.5f, deck = DeckAt(s, 1f), top = deck + s.Rail; uint body = Col(Dim(s.Hull, 0.92f), PAINT), gold = Col(GOLD, GILT), trim = Col(s.Trim, PAINT); int n = s.Fine ? 26 : 12; var back = Vector3.UnitZ;
            var c = Section(s, 1f, n); for (int i = 0; i < n; i++) { var a = c[i]; var b = c[i + 1]; uint col = (a.Y + b.Y) / 2f < 0.16f ? (s.Plating > 0 ? Col(0x3a62a0, COPPER) : Col(s.Low, PAINT)) : body; Quad(w, new Vector3(-a.X, a.Y, z), new Vector3(a.X, a.Y, z), new Vector3(b.X, b.Y, z), new Vector3(-b.X, b.Y, z), col, back, 0.2f * k); }
            float x = c[n].X;  // the taffrail: an arch of carving over it
            var arch = new List<Vector3>(); for (int i = 0; i <= 16; i++) { float f = -1f + i / 8f; arch.Add(new Vector3(f * x, top + 0.02f + (s.Open ? 0.03f : 0.30f * k) * MathF.Cos(f * PI / 2f), z)); }
            for (int i = 0; i < 16; i++) { var a = arch[i]; var b = arch[i + 1]; foreach (float o in new[] { 0.02f, -0.10f * k }) Quad(w, new Vector3(a.X, top - 0.01f, z + o), new Vector3(b.X, top - 0.01f, z + o), b + new Vector3(0, 0, o), a + new Vector3(0, 0, o), body, o > 0f ? back : -back, 0.2f * k); }
            Tube(w, arch, _ => 0.055f * k, trim, 7);
            float ny = s.Open ? s.Deck * 0.66f : Sheer(s, 1f) * 0.74f; ship.Name = new Vector3(0, ny, z + 0.035f * k); ship.NameWide = WidthAt(s, 1f, ny) * 1.5f;
            // rudder: hung on iron straps
            float d = L * s.Draft * (0.42f + 0.58f * MathF.Sqrt(Plan(1f))), rh = Sheer(s, 1f) * (s.Open ? 0.95f : 0.62f), deepK = L * s.Draft; float big = 1f + 0.12f * s.Rudder;
            var r = new[] { new Vector3(0, -deepK * 0.98f, z - 0.02f), new Vector3(0, -deepK * 0.98f, z + 0.050f * L * big), new Vector3(0, -deepK * 0.2f, z + 0.034f * L * big), new Vector3(0, rh, z + 0.014f * L), new Vector3(0, rh, z - 0.02f) }; float rt = 0.055f * k;
            foreach (float side in new[] { -1f, 1f }) { var o = new Vector3(side * rt, 0, 0); Quad(w, r[0] + o, r[1] + o, r[2] + o, new Vector3(0, -deepK * 0.2f, z - 0.02f) + o, Col(s.Low, PAINT), o, 0.25f * k); Quad(w, new Vector3(0, -deepK * 0.2f, z - 0.02f) + o, r[2] + o, r[3] + o, r[4] + o, Col(s.Wale, PAINT), o, 0.25f * k); }
            Quad(w, r[1] - new Vector3(rt, 0, 0), r[1] + new Vector3(rt, 0, 0), r[2] + new Vector3(rt, 0, 0), r[2] - new Vector3(rt, 0, 0), Col(s.Low, PAINT), back); Quad(w, r[2] - new Vector3(rt, 0, 0), r[2] + new Vector3(rt, 0, 0), r[3] + new Vector3(rt, 0, 0), r[3] - new Vector3(rt, 0, 0), Col(s.Wale, PAINT), back);
            if (!s.Fine) return;
            for (int i = 0; i < 4 + s.Rudder; i++) { float y = -deepK * 0.85f + (rh + deepK * 0.75f) * i / (3f + s.Rudder); Box(w, new Vector3(0, y, z + 0.016f * L), new Vector3(rt * 1.25f, 0.028f * k, 0.022f * L), Col(BLACK, IRON), null, 0.005f); }
            if (s.Open) return;
            // stern windows between gilt pilasters, one row for every deck behind them
            float cabin = Sheer(s, 1f); int tiers = s.Aft > 2.2f ? 2 : 1; float room = deck - cabin * 0.90f;
            for (int q = 0; q < tiers; q++)
            {
                float hh = MathF.Min(room / tiers * 0.32f, 0.55f), y = cabin * 0.90f + room * (q + 0.55f) / tiers; if (room < 0.45f) { hh = 0.24f; y = cabin * 1.02f; }
                float wx = WidthAt(s, 1f, y) * 0.86f; int many = Math.Max(3, (int)(wx * 2f / (0.80f * MathF.Max(k, 0.8f)))); float step = wx * 2f / many;
                for (int i = 0; i < many; i++) { float px = -wx + step * (i + 0.5f); Window(w, new Vector3(px, y, z + 0.01f), Vector3.UnitX, Vector3.UnitY, back, step * 0.34f, hh, trim); if (i > 0) Box(w, new Vector3(px - step / 2f, y, z + 0.05f), new Vector3(0.045f * k, hh * 1.18f, 0.045f * k), gold, null, 0.012f); }
                foreach (float e in new[] { -1f, 1f }) { var mo = new List<Vector3>(); for (int i = 0; i <= 10; i++) { float f = -1f + i / 5f; mo.Add(new Vector3(f * WidthAt(s, 1f, y + e * hh * 1.35f) * 0.97f, y + e * hh * 1.35f + 0.05f * k * MathF.Cos(f * PI / 2f), z + 0.04f * k)); } Tube(w, mo, _ => 0.040f * k, gold, 6); }
            }
            foreach (float side in new[] { -1f, 1f }) for (int i = 0; i < 2; i++) { var l = new List<Vector3>(); var mid = new Vector3(side * x * (0.62f - 0.34f * i), top + (0.05f + 0.10f * i) * k, z + 0.05f * k); for (int j = 0; j <= 16; j++) { float f = j / 16f, a = f * 3.2f * PI, q = 0.17f * k * (1f - 0.8f * f); l.Add(mid + new Vector3(side * MathF.Cos(a) * q, MathF.Sin(a) * q, 0)); } Tube(w, l, f => 0.028f * k * (1f - 0.5f * f), gold, 5); }  // carved scrolls
            if (L >= 26f)  // quarter galleries: small glazed bays either side
                foreach (float side in new[] { -1f, 1f })
                {
                    float y0 = cabin * 0.82f, y1 = MathF.Min(cabin * 0.90f + MathF.Max(room, 0.9f), deck + s.Rail * 0.3f), u0 = 0.915f, u1 = 0.995f, o = 0.55f * k; var a = Side(s, u0, y0, side); var b = Side(s, u1, y0, side); var a2 = a + new Vector3(side * o, 0, 0.22f * (b.Z - a.Z)); var b2 = b + new Vector3(side * o, 0, -0.05f); var h = new Vector3(0, y1 - y0, 0); uint col = Col(Mix(s.Hull, s.Trim, 0.25f), PAINT);
                    Quad(w, a, a2, a2 + h, a + h, col, new Vector3(side * 0.4f, 0, -1), 0.2f); Quad(w, a2, b2, b2 + h, a2 + h, col, new Vector3(side, 0, 0), 0.2f); Quad(w, b, b2, b2 + h, b + h, col, back, 0.2f); Quad(w, a + h, a2 + h, b2 + h, b + h, trim, Vector3.UnitY); var tail = Vector3.Lerp(a, b, 0.5f) - new Vector3(0, 0.9f * k, 0); Quad(w, a, a2, tail, tail, col, new Vector3(side, -1, -0.5f)); Quad(w, a2, b2, tail, tail, col, new Vector3(side, -1, 0)); Quad(w, b2, b, tail, tail, col, new Vector3(side, -1, 0.6f));
                    var al = Unit(b2 - a2); for (int i = 0; i < 2; i++) Window(w, Vector3.Lerp(a2, b2, 0.27f + 0.46f * i) + h * 0.56f, al, Vector3.UnitY, new Vector3(side, 0, 0), (b2 - a2).Length() * 0.19f, (y1 - y0) * 0.24f, trim); foreach (float e in new[] { 0f, 1f }) Tube(w, new[] { a + h * e, a2 + h * e, b2 + h * e, b + h * e }, _ => 0.04f * k, gold, 6);
                }
        }

        /// <summary>An open launch: thwarts, frames, oars lashed along the side, a coil, a bailer.</summary>
        static void Launch(ShipPart w, ShipPlan s, float k)
        {
            float L = s.Length; uint wood = Col(WOOD, SPAR);
            foreach (float u in new[] { 0.30f, 0.52f }) { float x = Inner(s, u, s.Deck + 0.3f), z = (u - 0.5f) * L; Box(w, new Vector3(0, s.Deck + 0.30f, z), new Vector3(x, 0.022f, 0.13f), Col(PALE, DECK)); foreach (float side in new[] { -1f, 1f }) Box(w, new Vector3(side * x * 0.5f, s.Deck + 0.15f, z), new Vector3(0.03f, 0.14f, 0.03f), wood); }
            if (!s.Fine) return;
            foreach (float side in new[] { -1f, 1f }) for (int i = 0; i < 2; i++) { float x = Inner(s, 0.45f, s.Deck + 0.4f) - 0.12f - 0.07f * i, y = s.Deck + 0.36f + 0.05f * i; var a = new Vector3(side * x, y, -0.26f * L); var b = new Vector3(side * x * 0.96f, y, 0.20f * L); Spar(w, a, b, 0.022f, 0.026f, Col(PALE, SPAR), 6); Box(w, a - new Vector3(0, 0, 0.22f), new Vector3(0.012f, 0.065f, 0.26f), Col(PALE, SPAR)); }
            Coil(w, new Vector3(0.35f, s.Deck, -0.33f * L), 0.20f, 0.018f, 4); Coil(w, new Vector3(-0.55f, s.Deck, 0.14f * L), 0.16f, 0.014f, 5);
            Lathe(w, new Vector3(-0.4f, s.Deck, -0.30f * L), new Vector2[] { new(0.10f, 0), new(0.13f, 0.02f), new(0.15f, 0.24f), new(0.135f, 0.24f), new(0.11f, 0.05f) }, wood, 12);
            for (float u = 0.12f; u < 0.95f; u += 0.075f) { var p = new List<Vector3>(); foreach (float f in new[] { -1f, -0.6f, 0f, 0.6f, 1f }) p.Add(new Vector3(f * Inner(s, u, s.Deck + 0.05f), s.Deck + 0.012f, (u - 0.5f) * L)); Tube(w, p, _ => 0.022f, Col(Dim(WOOD, 0.9f), SPAR), 4); }  // ribs across the bottom boards
        }

        /// <summary>A gun port on its own (many of them along a side): looks to +X.</summary>
        public static ShipPart Port(float hw, float hh, uint lid, uint frame)
        {
            var w = new ShipPart(); var o = Vector3.UnitX; uint f = Col(Dim(frame, 0.8f), PAINT), red = Col(0x22308a, PAINT); float t = hw * 0.16f;
            Quad(w, new Vector3(0.012f, -hh, -hw), new Vector3(0.012f, -hh, hw), new Vector3(0.012f, hh, hw), new Vector3(0.012f, hh, -hw), Col(0x060607, PAINT), o, 1f);
            foreach (float s in new[] { -1f, 1f }) { Box(w, new Vector3(0.03f, 0, s * (hw + t / 2f)), new Vector3(0.05f, hh + t, t / 2f), f); Box(w, new Vector3(0.03f, s * (hh + t / 2f), 0), new Vector3(0.05f, t / 2f, hw + t), f); }
            var q = Quaternion.CreateFromAxisAngle(Vector3.UnitZ, 0.22f); var mid = new Vector3(0.06f, hh + t, 0) + Vector3.Transform(new Vector3(hh, 0, 0), q); Box(w, mid, new Vector3(hh, 0.035f, hw), Col(lid, PAINT), q); Box(w, mid - Vector3.Transform(new Vector3(0, 0.040f, 0), q), new Vector3(hh * 0.94f, 0.010f, hw * 0.94f), red, q, 0.003f);
            float r = MathF.Min(hw, hh) * 0.42f; Lathe(w, new Vector3(-0.02f, -hh * 0.15f, 0), new Vector2[] { new(r * 1.15f, 0), new(r, 0.25f), new(r * 0.92f, 0.42f), new(r * 1.20f, 0.50f), new(r * 1.15f, 0.60f), new(r * 0.62f, 0.61f), new(r * 0.55f, 0.35f) }, Col(BLACK, IRON), 12, Quaternion.CreateFromAxisAngle(Vector3.UnitZ, -PI / 2f));
            return w;
        }

        static void Coil(ShipPart w, Vector3 at, float r, float thick, int turns) { var l = new List<Vector3>(); int n = turns * 14; for (int i = 0; i <= n; i++) { float f = i / (float)n, a = f * turns * 2f * PI; l.Add(at + new Vector3(MathF.Cos(a) * r * (1f - 0.10f * MathF.Sin(f * 9f)), thick + f * thick * 1.7f * turns, MathF.Sin(a) * r)); } Tube(w, l, _ => thick, Col(0x6a93ab, ROPE), 5, false); }

        static void Fittings(ShipPart w, Ship ship, ShipPlan s, float k)
        {
            float L = s.Length; uint wood = Col(WOOD, SPAR), dark = Col(DARK, SPAR), pale = Col(PALE, DECK), iron = Col(BLACK, IRON);
            Vector3 On(float u, float x = 0f) => new Vector3(x, DeckAt(s, u) + 0.01f, (u - 0.5f) * L); bool clear(float u) { foreach (var m in s.Masts) if (MathF.Abs(m.u - u) * L < 1.1f) return false; return true; }
            void Solid(Vector3 p, float r) => ship.Solids.Add(new Vector4(p, r));
            float big = Math.Clamp(L * 0.030f, 0.55f, 1.25f);
            foreach (float u0 in new[] { 0.36f, 0.56f })  // cargo hatches with gratings
            {
                float u = clear(u0) ? u0 : u0 + 0.05f; var p = On(u); Solid(p, big * 1.15f); foreach (float side in new[] { -1f, 1f }) { Box(w, p + new Vector3(side * big, 0.14f, 0), new Vector3(0.07f, 0.15f, big + 0.07f), wood); Box(w, p + new Vector3(0, 0.14f, side * big), new Vector3(big, 0.15f, 0.07f), wood); }
                Quad(w, p + new Vector3(-big, 0.12f, -big), p + new Vector3(big, 0.12f, -big), p + new Vector3(big, 0.12f, big), p + new Vector3(-big, 0.12f, big), Col(0x080a0c, PAINT), Vector3.UnitY);
                if (s.Fine) { int n = (int)(big * 2f / 0.17f); for (int i = 1; i < n; i++) { float f = -big + 2f * big * i / n; Box(w, p + new Vector3(f, 0.25f, 0), new Vector3(0.030f, 0.022f, big), wood, null, 0.006f); Box(w, p + new Vector3(0, 0.245f, f), new Vector3(big, 0.020f, 0.030f), wood, null, 0.006f); } }
            }
            if (!s.Fine) return;
            if (L >= 17f)
            {
                var cap = On(clear(0.46f) ? 0.46f : 0.48f); Solid(cap, 0.75f);  // the capstan
                Lathe(w, cap, new Vector2[] { new(0.46f, 0), new(0.46f, 0.08f), new(0.30f, 0.12f), new(0.24f, 0.55f), new(0.30f, 0.78f), new(0.42f, 0.82f), new(0.44f, 1.00f), new(0.36f, 1.06f), new(0f, 1.08f) }, wood, 14); for (int i = 0; i < 8; i++) { float a = i * PI / 4f; Box(w, cap + new Vector3(MathF.Cos(a) * 0.31f, 0.42f, MathF.Sin(a) * 0.31f), new Vector3(0.09f, 0.30f, 0.035f), dark, Quaternion.CreateFromAxisAngle(Vector3.UnitY, -a)); }
                foreach (float a in new[] { 0.4f, 2.5f }) Spar(w, cap + new Vector3(MathF.Cos(a) * 0.3f, 0.91f, MathF.Sin(a) * 0.3f), cap + new Vector3(MathF.Cos(a) * 1.5f, 0.91f, MathF.Sin(a) * 1.5f), 0.045f, 0.035f, Col(PALE, SPAR), 7);
                var comp = On(s.Aft > 0f ? 0.655f : 0.66f); if (clear(0.655f)) { Solid(comp, 0.8f); Box(w, comp + new Vector3(0, 0.42f, 0), new Vector3(0.50f, 0.42f, 0.55f), Col(Mix(s.Hull, s.Trim, 0.3f), PAINT), null, 0.02f, 0.16f); Box(w, comp + new Vector3(0, 0.88f, 0.02f), new Vector3(0.56f, 0.035f, 0.62f), dark, Quaternion.CreateFromAxisAngle(Vector3.UnitX, 0.08f)); Window(w, comp + new Vector3(0, 0.50f, -0.56f), Vector3.UnitX, Vector3.UnitY, new Vector3(0, 0, -1), 0.26f, 0.22f, dark); }  // companion
                var bell = On(s.Fore > 0f ? 0.215f : 0.24f); foreach (float side in new[] { -1f, 1f }) Box(w, bell + new Vector3(side * 0.30f, 0.75f, 0), new Vector3(0.05f, 0.75f, 0.05f), wood); Box(w, bell + new Vector3(0, 1.52f, 0), new Vector3(0.44f, 0.05f, 0.14f), Col(s.Trim, PAINT)); Lathe(w, bell + new Vector3(0, 1.12f, 0), new Vector2[] { new(0.17f, 0), new(0.15f, 0.03f), new(0.105f, 0.15f), new(0.085f, 0.25f), new(0.03f, 0.31f), new(0.015f, 0.36f) }, Col(0x3f8fc0, GILT), 14); Solid(bell, 0.4f);
                var bin = On(0.83f - 1.5f / L); Box(w, bin + new Vector3(0, 0.42f, 0), new Vector3(0.24f, 0.42f, 0.18f), wood); Box(w, bin + new Vector3(0, 0.88f, 0), new Vector3(0.28f, 0.04f, 0.22f), dark); Window(w, bin + new Vector3(0, 0.62f, 0.185f), Vector3.UnitX, Vector3.UnitY, Vector3.UnitZ, 0.14f, 0.10f, Col(GOLD, GILT)); Solid(bin, 0.35f);  // the binnacle, before the wheel
            }
            foreach (var (u, _, _) in s.Masts)  // pin rails round the masts, with the falls coiled on the pins
            {
                var p = On(u); float r = 0.55f * MathF.Max(k, 0.7f); Solid(p, r + 0.15f); foreach (float side in new[] { -1f, 1f }) { foreach (float e in new[] { -1f, 1f }) Box(w, p + new Vector3(side * r, 0.45f, e * r * 0.8f), new Vector3(0.05f, 0.45f, 0.05f), wood); Box(w, p + new Vector3(side * r, 0.86f, 0), new Vector3(0.07f, 0.035f, r * 0.95f), wood); for (int i = 0; i < 4; i++) { var q = p + new Vector3(side * r, 0.86f, (i - 1.5f) * r * 0.45f); Spar(w, q - new Vector3(0, 0.16f, 0), q + new Vector3(0, 0.17f, 0), 0.012f, 0.020f, Col(PALE, SPAR), 5); if (i % 2 == 0) Hank(w, q + new Vector3(side * 0.05f, 0.02f, 0), 0.10f, 0.34f); } }
            }
            var rnd = new Random((int)(L * 100f) + s.Kind.Length);
            for (int i = 0; i < (int)(L / 5f); i++) { float u = 0.24f + 0.44f * (float)rnd.NextDouble(), side = rnd.Next(2) == 0 ? -1f : 1f; var p = On(u); p.X = side * (Inner(s, u, p.Y + 0.2f) - 0.42f); Coil(w, p, 0.20f + 0.08f * (float)rnd.NextDouble(), 0.020f, 5); }
            foreach (float side in new[] { -1f, 1f }) for (int i = 0; i < (int)(L / 6f); i++) { float u = 0.27f + 0.40f * i / MathF.Max(L / 6f - 1f, 1f); var q = On(u); q.X = side * (Inner(s, u, q.Y + s.Rail) - 0.12f * k); q.Y += s.Rail * 0.86f; Box(w, q, new Vector3(0.05f, 0.03f, 0.42f), wood); for (int j = -1; j <= 1; j++) { Spar(w, q + new Vector3(0, -0.14f, j * 0.26f), q + new Vector3(0, 0.15f, j * 0.26f), 0.011f, 0.018f, Col(PALE, SPAR), 5); Hank(w, q + new Vector3(-side * 0.05f, 0f, j * 0.26f), 0.085f, 0.30f); } }
            if (L >= 28f)  // her boat on skids amidships, keel up
            {
                float u = 0.505f; var p = On(u) + new Vector3(0, 1.25f, 0); float bl = MathF.Min(L * 0.16f, 7f), bw = bl * 0.17f; Solid(On(u), bw * 1.2f); foreach (float e in new[] { -0.3f, 0.3f }) { Box(w, p + new Vector3(0, -0.55f, e * bl), new Vector3(bw * 1.7f, 0.07f, 0.08f), wood); foreach (float side in new[] { -1f, 1f }) Box(w, p + new Vector3(side * bw * 1.55f, -0.90f, e * bl), new Vector3(0.06f, 0.36f, 0.06f), wood); }
                int n = 14, m = 8; for (int i = 0; i < n; i++) for (int j = 0; j < m; j++) { Vector3 B(int a, int b) { float t = a / (float)n * 2f - 1f, g = b / (float)m * PI, ww = bw * MathF.Sqrt(MathF.Max(1f - MathF.Pow(MathF.Abs(t), 2.6f), 0f)); return p + new Vector3(MathF.Cos(g) * ww, -0.45f + MathF.Sin(g) * 0.72f * MathF.Max(MathF.Sqrt(ww / bw), 0.2f), t * bl / 2f); } Quad(w, B(i, j), B(i + 1, j), B(i + 1, j + 1), B(i, j + 1), Col(j is 0 or 7 ? s.Trim : s.Strake, PAINT), (B(i, j) + B(i + 1, j + 1)) / 2f - p + new Vector3(0, 0.6f, 0), 0.12f); }
            }
        }
        static void Hank(ShipPart w, Vector3 top, float wide, float high) { var l = new List<Vector3>(); for (int i = 0; i <= 20; i++) { float a = i / 20f * 4f * PI; l.Add(top + new Vector3(0.012f * MathF.Sin(a * 0.5f), -high / 2f + MathF.Cos(a) * high / 2f, MathF.Sin(a) * wide * (0.75f + 0.25f * MathF.Cos(a)))); } Tube(w, l, _ => 0.011f, Col(0x6a93ab, ROPE), 4, false); }

        // ------------------------------------------------------------------ masts, yards, rigging, canvas
        static void Rig(Ship ship, ShipPlan s, float k)
        {
            var w = ship.Wood; float L = s.Length, half = L * s.Beam * 0.5f, thick = Math.Clamp(L * 0.0090f, 0.065f, 0.52f), rope = MathF.Max(0.010f * k, 0.009f); uint wood = Col(WOOD, SPAR), dark = Col(DARK, SPAR), iron = Col(BLACK, IRON); int sides = s.Fine ? 12 : 6;
            var bow = new Vector3(0, DeckAt(s, 0.03f) + s.Rail * 0.62f, -L * 0.47f + Rake(s, 0.03f, s.Deck)); var sprit = bow + new Vector3(0, L * s.Sprit * 0.30f, -L * s.Sprit);
            if (s.Sprit > 0f)
            {
                var mid = Vector3.Lerp(bow, sprit, 0.60f); Spar(w, bow + (bow - sprit) * 0.14f, mid, thick * 0.95f, thick * 0.72f, wood, sides); Spar(w, Vector3.Lerp(bow, sprit, 0.42f) + new Vector3(0, thick * 1.1f, 0), sprit, thick * 0.60f, thick * 0.30f, wood, sides);
                if (s.Fine) { foreach (float f in new[] { 0.46f, 0.58f }) Hoop(w, Vector3.Lerp(bow, sprit, f) + new Vector3(0, thick * 0.5f, 0), Unit(sprit - bow), thick * 1.45f, iron); var foot = new Vector3(0, 0.25f * k, -L * 0.5f - 0.03f * L); var strike = mid - new Vector3(0, L * 0.055f, 0); if (!s.Open) { Spar(w, mid, strike, thick * 0.28f, thick * 0.20f, wood, 6); Rope(w, strike, sprit, rope); Rope(w, strike, foot, rope * 1.3f, 0, TAR); } else Rope(w, sprit, foot, rope * 1.2f, 0, TAR); foreach (float side in new[] { -1f, 1f }) Rope(w, mid, Side(s, 0.06f, Sheer(s, 0.06f) * 0.8f, side), rope * 1.2f, 0, TAR); }
            }
            var tops = new List<Vector3>(); var hounds = new List<Vector3>();
            foreach (var (u, tallShare, rig) in s.Masts)
            {
                if (rig == "stub")
                {   // shot through: what is left of it, splintered at the top
                    float zz = (u - 0.5f) * L; var high = new Vector3(0, s.Deck + L * tallShare * 0.16f, zz); Tube(w, new[] { new Vector3(0, s.Deck - 0.35f, zz), high }, f => thick * (1.08f - 0.1f * f), wood, sides);
                    for (int i = 0; i < 7; i++) { float a = PI * 2f * i / 7f; var r0 = high + new Vector3(MathF.Cos(a), 0, MathF.Sin(a)) * thick * 0.6f; Spar(w, r0, r0 + new Vector3(MathF.Cos(a) * thick * 0.3f, thick * (1.2f + 1.9f * ((i * 5) % 7) / 7f), MathF.Sin(a) * thick * 0.3f), thick * 0.30f, 0.01f, wood, 4); }
                    tops.Add(high); hounds.Add(high); continue;
                }
                float z = (u - 0.5f) * L, tall = L * tallShare; var foot = new Vector3(0, s.Deck - 0.35f, z); bool square = rig is "square" or "brig" or "mizzen"; float cut = square ? 0.50f : 0.74f, rake = 0.018f * tall * (u > 0.5f ? 1f : 0.4f);
                Vector3 M(float f, float fwd = 0f) => new Vector3(0, s.Deck + tall * f, z + rake * f + fwd); var top = M(1f); tops.Add(top);
                Tube(w, new[] { foot, M(cut * 0.4f), M(cut) }, f => thick * (1.08f - 0.22f * f), wood, sides); float dbl = 0.10f, off = -thick * 1.75f;  // the topmast stands before the lower mast's head, doubled
                if (square || rig == "sloop") { Tube(w, new[] { M(cut - dbl, off), M(0.80f, off), M(1f, off) }, f => thick * (0.74f - 0.44f * f), wood, sides); if (s.Fine) { Box(w, M(cut, off * 0.5f), new Vector3(thick * 0.95f, thick * 0.35f, thick * 2.1f), dark); Box(w, M(cut - dbl, off * 0.5f), new Vector3(thick * 1.2f, thick * 0.30f, thick * 2.2f), dark); } }
                else Tube(w, new[] { M(cut), M(1f) }, f => thick * (0.84f - 0.50f * f), wood, sides);
                hounds.Add(M(cut - dbl)); Ball(w, top + new Vector3(0, thick * 0.4f, square || rig == "sloop" ? off : 0), new Vector3(thick * 0.5f, thick * 0.35f, thick * 0.5f), Col(GOLD, GILT), null, 8);
                if (s.Fine) for (int i = 1; i <= 6; i++) Hoop(w, M(cut * i / 7f), Vector3.UnitY, thick * 1.05f, square ? iron : wood);
                float plat = square && L >= 26f ? half * 0.36f : 0f;
                if (plat > 0f) { var c = M(cut - dbl, off * 0.3f); Lathe(w, c, new Vector2[] { new(plat * 0.45f, -0.10f * k), new(plat, 0f), new(plat, 0.07f * k), new(0f, 0.08f * k) }, dark, s.Fine ? 18 : 8); if (s.Fine) for (int i = 0; i < 7; i++) { float a = PI * i / 6f; Spar(w, c + new Vector3(MathF.Cos(a) * plat * 0.95f, 0, MathF.Sin(a) * plat * 0.95f), c + new Vector3(MathF.Cos(a) * plat * 0.95f, 0.8f, MathF.Sin(a) * plat * 0.95f), 0.025f, 0.02f, wood, 5); } }
                // shrouds from the channels up, tarred, with deadeyes and ratlines
                float railY = DeckAt(s, u) + s.Rail, chY = s.Open ? railY - 0.05f : Sheer(s, u) + 0.10f; int many = (L >= 40f ? 6 : L >= 17f ? 4 : 2) + (s.Rigging >= 2 ? 1 : 0); float gap = Math.Clamp(L * 0.021f, 0.35f, 0.75f);
                foreach (float side in new[] { -1f, 1f })
                {
                    var feet = new List<Vector3>(); float chOut = s.Open ? -0.02f : 0.32f * k;
                    for (int i = 0; i < many; i++) { float uu = u + (0.25f + i * gap) / L; feet.Add(Side(s, uu, chY, side, chOut)); }
                    if (!s.Open) { var a = Side(s, u + (0.25f - 0.35f) / L, chY, side, chOut * 0.45f); var b = Side(s, u + (0.25f + (many - 1) * gap + 0.35f) / L, chY, side, chOut * 0.45f); var d = b - a; Box(w, (a + b) / 2f - new Vector3(0, 0.05f * k, 0), new Vector3(chOut * 0.62f, 0.035f * k, d.Length() / 2f), Col(s.Wale, PAINT), Between(Vector3.UnitZ, Unit(d))); }
                    var head = M(cut - dbl * 0.7f); foreach (var f in feet) { var up = Unit(head - f); if (s.Fine) { var e1 = f + up * 0.10f * k; var e2 = f + up * MathF.Min(0.75f * k, 0.8f); foreach (var e in new[] { e1, e2 }) Ball(w, e, new Vector3(0.075f * k, 0.085f * k, 0.04f * k), Col(TAR, SPAR), null, 8); for (int j = -1; j <= 1; j++) Rope(w, e1 + new Vector3(0, 0, j * 0.03f * k), e2 + new Vector3(0, 0, j * 0.03f * k), rope * 0.7f); if (!s.Open) Rope(w, e1, Side(s, f.Z / L + 0.5f, Sheer(s, u) * 0.5f, side, 0.05f * k), rope * 1.6f, 0, BLACK); Rope(w, e2, head, rope * 1.5f, 0, TAR); } else Rope(w, f, head, rope * 1.8f, 0, TAR); }
                    if (s.Fine && L >= 12f) { var a = feet[0]; var b = feet[many - 1]; float len = (head - a).Length(); int steps = (int)(len / 0.40f); for (int i = 3; i < steps - 1; i++) { float f = i / (float)steps; if (f > 0.96f) break; Rope(w, Vector3.Lerp(a, head, f), Vector3.Lerp(b, head, f), rope * 0.8f, 0.02f, TAR); } }
                    if (square || rig == "sloop") for (int i = 0; i < 2; i++) { var th = M(0.80f + 0.16f * i, off); Rope(w, th, Side(s, MathF.Min(u + ((many + i) * gap + 0.4f) / L, 0.99f), chY, side, chOut * 0.7f), rope * 1.2f, 0, TAR); if (plat > 0f && s.Fine) for (int j = 0; j < 3; j++) Rope(w, M(cut - dbl, 0) + new Vector3(side * plat * 0.95f, 0.05f, (j - 0.6f) * plat * 0.5f), M(0.80f, off), rope, 0, TAR); }
                }
            }
            // stays, from each mast forward
            for (int m = 0; m < tops.Count; m++)
            {
                if (s.Masts[m].rig == "stub") continue;
                var to = m == 0 ? (s.Sprit > 0f ? sprit : new Vector3(0, DeckAt(s, 0.02f) + s.Rail, -L * 0.48f)) : hounds[m - 1]; Rope(w, tops[m] - new Vector3(0, L * 0.02f, thick * 1.7f), to, rope * 1.2f, 0, TAR);
                var to2 = m == 0 ? (s.Sprit > 0f ? Vector3.Lerp(bow, sprit, 0.58f) : to) : new Vector3(0, s.Deck + 0.4f, (s.Masts[m - 1].u - 0.5f) * L + 0.8f); Rope(w, hounds[m] + new Vector3(0, L * 0.02f, 0), to2, rope * 1.7f, 0, TAR);
            }
            for (int m = 0; m < s.Masts.Count; m++)
            {
                var (u, tallShare, rig) = s.Masts[m]; float z = (u - 0.5f) * L, tall = L * tallShare, span = half * 1.62f, off = -thick * 3.0f; var at = new Vector3(0, s.Deck, z);
                if (rig == "stub") continue;
                if (rig is "square" or "brig" or "mizzen")
                {
                    var lv = L >= 28f ? new List<float[]> { new[] { 0.17f, 0.45f, 1f }, new[] { 0.47f, 0.72f, 0.80f }, new[] { 0.74f, 0.90f, 0.58f } } : new List<float[]> { new[] { 0.21f, 0.55f, 1f }, new[] { 0.58f, 0.86f, 0.72f } }; if (rig == "mizzen") lv.RemoveAt(0); if (s.Sails >= 2) lv.Add(new[] { 0.915f, 0.985f, 0.38f });  // (better sails: royals)
                    var canvas = new ShipPart { At = at, Swing = 0.45f }; var spars = new ShipPart(); int j = 0;
                    foreach (var l in lv) { SquareSail(canvas, spars, tall, l[0], l[1], span * l[2], off * (j == 0 ? 1f : 1.05f), thick, rope, s.Fine, j < 2); j++; }
                    ship.Sails.Add((canvas, spars)); if (rig != "square") ship.Sails.Add(Gaff(s, at, tall * 0.44f, MathF.Min(L * 0.2f, half * 2.4f), thick, rope));
                }
                else if (rig == "lateen")
                {
                    var canvas = new ShipPart { At = at, Swing = 1f }; var spars = new ShipPart(); var low = new Vector3(0, tall * 0.18f, -L * 0.07f); var high = new Vector3(0, tall * 0.98f, L * 0.14f); Yard(spars, low, high, thick * 0.45f, wood, sides);
                    Canvas(canvas, spars, low, high, new Vector3(0, tall * 0.2f, L * 0.17f), Vector3.Lerp(new Vector3(0, tall * 0.2f, L * 0.17f), low, 0.98f), new Vector3(L * 0.03f, 0, 0), s.Fine, rope, 0); ship.Sails.Add((canvas, spars));
                }
                else
                {
                    ship.Sails.Add(Gaff(s, at, tall * (rig == "gaff" ? 0.74f : 0.56f), L * (rig == "gaff" ? 0.36f : 0.34f), thick, rope));
                    if (rig == "sloop") { var canvas = new ShipPart { At = at, Swing = 0.45f }; var spars = new ShipPart(); SquareSail(canvas, spars, tall, 0.64f, 0.88f, span * 0.86f, off, thick, rope, s.Fine, true); if (s.Sails >= 2) SquareSail(canvas, spars, tall, 0.895f, 0.98f, span * 0.52f, off, thick, rope, s.Fine, false); ship.Sails.Add((canvas, spars)); }
                }
            }
            if (s.Sprit > 0f && s.Masts[0].rig != "stub")
            {
                var canvas = new ShipPart(); var spars = new ShipPart(); int count = (L >= 17f ? 2 : 1) + (s.Sails >= 1 ? 1 : 0); float z = (s.Masts[0].u - 0.5f) * L; var a = tops[0] - new Vector3(0, L * 0.02f, thick * 1.7f);
                for (int j = 0; j < count; j++)
                {   // each hanked to its stay, foot near the deck
                    float f = j * 0.36f; var tack = Vector3.Lerp(sprit, bow, f) + new Vector3(0, 0.12f * k, 0); var headAt = Vector3.Lerp(tack, Vector3.Lerp(a, hounds[0], MathF.Min(j, 1)), 0.86f - 0.06f * j); tack.X += 0.05f * k * j; headAt.X += 0.07f * k * j; var clew = new Vector3(half * (0.16f + 0.14f * j), s.Deck + s.Rail + (0.35f + 0.25f * j) * k, z - L * (0.030f + j * 0.045f));
                    Canvas(canvas, spars, tack, headAt, clew, Vector3.Lerp(clew, tack, 0.985f), new Vector3(L * 0.022f, 0, 0), s.Fine, rope, 0); if (s.Fine) { for (int i = 1; i < 10; i++) Ball(spars, Vector3.Lerp(tack, headAt, i / 10f), new Vector3(0.022f * k), iron, null, 5); Rope(spars, clew, Side(s, 0.34f + 0.05f * j, DeckAt(s, 0.34f) + s.Rail * 0.7f, 1f, -0.1f), rope, 0.12f); }
                }
                ship.Sails.Add((canvas, spars));
            }
        }

        static void Hoop(ShipPart w, Vector3 at, Vector3 axis, float r, uint col) { var a = Unit(Vector3.Cross(axis, MathF.Abs(axis.Y) < 0.9f ? Vector3.UnitY : Vector3.UnitX)); var b = Vector3.Cross(axis, a); var l = new List<Vector3>(); for (int i = 0; i <= 12; i++) { float t = 2f * PI * i / 12f; l.Add(at + (a * MathF.Cos(t) + b * MathF.Sin(t)) * r); } Tube(w, l, _ => r * 0.13f, col, 5, false); }

        static void SquareSail(ShipPart canvas, ShipPart spars, float tall, float low, float high, float w, float z, float thick, float rope, bool fine, bool reefs)
        {
            uint wood = Col(WOOD, SPAR); float y1 = tall * high, y0 = tall * low; Yard(spars, new Vector3(-w * 1.08f, y1, z), new Vector3(w * 1.08f, y1, z), thick * 0.42f, wood, fine ? 10 : 6);
            Canvas(canvas, spars, new Vector3(-w * 0.86f, y1 - thick * 0.4f, z), new Vector3(w * 0.86f, y1 - thick * 0.4f, z), new Vector3(w, y0, z), new Vector3(-w, y0, z), new Vector3(0, 0, -w * 0.26f), fine, rope, reefs ? 2 : 0, 0.10f * (y1 - y0));
            if (!fine) return;
            foreach (float side in new[] { -1f, 1f })
            {
                Rope(spars, new Vector3(side * w * 1.02f, y1 + thick * 0.4f, z), new Vector3(0, y1 + MathF.Min(tall * 0.10f, w * 0.7f), z * 0.7f), rope);  // lifts
                Rope(spars, new Vector3(side * w * 0.10f, y1 - thick * 0.4f, z + thick * 0.3f), new Vector3(side * w * 1.02f, y1 - thick * 0.4f, z + thick * 0.3f), rope * 0.9f, 0.55f + 0.02f * w);  // footropes
                Rope(spars, new Vector3(side * w, y0, z), new Vector3(side * w * 0.96f, MathF.Max(y0 - tall * 0.035f, 1.2f), z + thick), rope);  // sheets
                Hoop(spars, new Vector3(side * w * 1.0f, y1, z), Vector3.UnitX, thick * 0.33f, Col(BLACK, IRON));
            }
        }

        static (ShipPart, ShipPart) Gaff(ShipPlan s, Vector3 at, float height, float boom, float thick, float rope)
        {
            var canvas = new ShipPart { At = at, Swing = 1f }; var spars = new ShipPart(); uint wood = Col(WOOD, SPAR); float low = s.Open ? (boom > 3f ? 1.5f : 0.9f) : s.Rail + 1.0f + (at.Z + boom > s.Length * 0.2f ? s.Aft * 0.55f : 0f); int sides = s.Fine ? 10 : 6;
            var tack = new Vector3(0, low, thick * 1.1f); var clew = new Vector3(0, low + boom * 0.06f, boom); var throat = new Vector3(0, height * 0.82f, thick * 1.1f); var peak = new Vector3(0, height, boom * 0.68f);
            Yard(spars, tack - new Vector3(0, 0, thick * 0.4f), clew + Unit(clew - tack) * boom * 0.05f, thick * 0.50f, wood, sides); Yard(spars, throat - new Vector3(0, 0, thick * 0.4f), peak + Unit(peak - throat) * boom * 0.05f, thick * 0.42f, wood, sides);
            Canvas(canvas, spars, throat, peak, clew - new Vector3(0, -thick * 0.5f, 0), tack + new Vector3(0, thick * 0.5f, 0), new Vector3(boom * 0.075f, 0, 0), s.Fine, rope, 3, -0.03f * height);
            if (s.Fine)
            {
                for (int i = 1; i < 9; i++) Hoop(spars, new Vector3(0, low + (height * 0.82f - low) * i / 9f, 0), Vector3.UnitY, thick * 1.25f, wood);  // hoops that ride the mast
                Rope(spars, peak, new Vector3(0, height * 1.12f, thick * 0.6f), rope); Rope(spars, Vector3.Lerp(throat, peak, 0.55f), new Vector3(0, height * 1.12f, thick * 0.6f), rope); Rope(spars, clew, new Vector3(0, height * 1.10f, thick * 0.6f), rope * 0.8f); foreach (float x in new[] { -0.12f, 0.12f }) Rope(spars, new Vector3(x * 0.4f, clew.Y, boom * 0.86f), new Vector3(x, s.Open ? 0.35f : (at.Z + boom > s.Length * 0.2f ? s.Aft : 0f) + 0.15f, boom * 0.90f), rope); Ball(spars, new Vector3(0, clew.Y - 0.12f, boom * 0.86f), new Vector3(0.05f, 0.09f, 0.07f), Col(DARK, SPAR), null, 8);
            }
            return (canvas, spars);
        }

        /// <summary>Canvas between four corners, cut with a belly and a curved foot, roped along its edges, with rows of reef points.
        /// Uv.x how loose a point is, Uv.y how deep it bellies; Uv2 metres on the cloth; Color = place across and down (0..1), rows of reefs.</summary>
        static void Canvas(ShipPart c, ShipPart spars, Vector3 tl, Vector3 tr, Vector3 br, Vector3 bl, Vector3 belly, bool fine, float rope, int reefs, float roach = 0f)
        {
            int cols = fine ? 18 : 8, rows = fine ? 14 : 6; float wide = MathF.Max(Vector3.Distance(tl, tr), Vector3.Distance(bl, br)), tall = MathF.Max(Vector3.Distance(tl, bl), Vector3.Distance(tr, br)), deep = belly.Length();
            Vector3 P(float a, float b) { var up = Unit((tl + tr) - (bl + br)); var p = Vector3.Lerp(Vector3.Lerp(tl, tr, a), Vector3.Lerp(bl, br, a), b); p += up * (roach * 4f * a * (1f - a) * b * b); return p + belly * (MathF.Sin(PI * Math.Clamp(a, 0f, 1f)) * MathF.Sin(PI * MathF.Min(MathF.Pow(b, 0.85f) * 0.93f, 1f)) * 0.75f); }
            int start = c.Pos.Count;
            for (int j = 0; j <= rows; j++) for (int i = 0; i <= cols; i++)
                {
                    float a = i / (float)cols, b = j / (float)rows; var p = P(a, b); var n = Unit(Vector3.Cross(P(MathF.Min(a + 0.02f, 1f), b) - P(MathF.Max(a - 0.02f, 0f), b), P(a, MathF.Min(b + 0.02f, 1f)) - P(a, MathF.Max(b - 0.02f, 0f)))); if (Vector3.Dot(n, belly) < 0f) n = -n;
                    float loose = MathF.Sin(PI * a) * MathF.Sin(PI * Math.Clamp(b, 0f, 0.90f)); c.Pos.Add(p); c.Nrm.Add(n); c.Uv.Add(new Vector2(loose, deep)); c.Uv2.Add(new Vector2(a * wide, b * tall)); c.Color.Add((uint)(a * 255f) | (uint)(b * 255f) << 8 | (uint)(reefs * 40) << 16 | 0xFF000000u);
                }
            for (int j = 0; j < rows; j++) for (int i = 0; i < cols; i++) { int q = start + j * (cols + 1) + i; Tri(c, q, q + 1, q + cols + 2); Tri(c, q, q + cols + 2, q + cols + 1); }
            if (!fine) return;
            foreach (float a in new[] { 0f, 1f }) { var l = new List<Vector3>(); for (int i = 0; i <= 8; i++) l.Add(P(a, i / 8f)); Tube(spars, l, _ => rope * 1.1f, Col(HEMP, ROPE), 4, false); }
        }
    }
}
