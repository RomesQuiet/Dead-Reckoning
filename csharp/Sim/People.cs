// What people look like. Pure logic, no Godot: PeopleData is the file of every body, face, hairstyle and garment
// (assets/people/people.bin, made by tools/people/); Tailor.Make turns one Look (sliders, pieces, dyes) into the meshes
// to draw: one for the face (it moves: blinking, speech), one for everything else.
// Every piece knows the three nearest points of the body for each of its own, so clothes and hair follow any body shape;
// what lies under another garment is left out, or pressed flat where the upper one ends.

using System;
using System.Collections.Generic;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;

namespace Sim
{
    public sealed class PeoplePiece
    {
        public string Name, Kind;             // skin, wet (eyes, mouth), strand (hair), cloth
        public int Count, Layer, Fold;
        public float Metres = 1f, Lift, HatGap;
        public float[] Hat;                   // height on the head and slope of its rim
        internal Vector3[] Pos, Nrm;
        internal Vector4[] Tan;
        internal Vector2[] Uv;
        internal ushort[] Ref, Weld;
        internal float[] W;
        internal byte[] Bones, Share, Slot, Press;
        internal byte[] Covers;
        internal short[] Expr;
        internal ushort[] Tris;
        internal (float size, ushort[] tris)[] Lods;
        internal int Welds;
        /// <summary>How far each point is from the edge of the cloth, and from a seam between two of its panels (metres, at most REACH). Worked out once.</summary>
        internal float[] Hem, Seam; internal const float REACH = 0.05f;
        internal int[] One;       // a point of each welded group
        internal int[] Host;      // small loose pieces (buttons, buckles): the point of the garment they are sewn to; -1 = part of it
        internal int[] Skin;      // hair: the point of the plain body nearest to each of its own
        internal int[] Lip;       // the turned-in edge of the cloth (slots 6 and 7): the point of the rim each belongs to; null = none
        internal bool Turned(int i) => Slot != null && Slot[i] >= 6;
        int[] Sewn()
        {
            var of = new int[Welds]; Array.Fill(of, -1); var all = new List<List<int>>(); var to = new Stack<int>(); var one = One = new int[Welds]; for (int i = Count - 1; i >= 0; i--) one[Weld[i]] = i;
            for (int i = 0; i < Welds; i++)
            {
                if (of[i] >= 0) continue; var l = new List<int>(); of[i] = all.Count; to.Push(i); while (to.Count > 0) { int u = to.Pop(); l.Add(u); foreach (int o in Beside[u]) if (of[o] < 0) { of[o] = all.Count; to.Push(o); } } all.Add(l);
            }
            var host = new int[Count]; Array.Fill(host, -1); var by = new int[all.Count]; Array.Fill(by, -1); int most = 0; foreach (var l in all) most = Math.Max(most, l.Count); if (most < 60) return host;
            for (int n = 0; n < all.Count; n++)
            {
                var l = all[n]; if (l.Count > most / 12 || l.Count > 80) continue; var mid = Vector3.Zero; foreach (int u in l) mid += Pos[one[u]]; mid /= l.Count; float near = 0.03f * 0.03f;
                foreach (var big in all) if (big.Count > most / 12) foreach (int u in big) { float q = Vector3.DistanceSquared(Pos[one[u]], mid); if (q < near) { near = q; by[n] = one[u]; } }
            }
            for (int i = 0; i < Count; i++) host[i] = by[of[Weld[i]]]; return host;
        }
        internal int[] From, Near;  // the same as Beside, in one row
        internal int[][] Beside;  // which points of the cloth hang on which (by welded point)
        /// <summary>Round the neck each point of a collar hung on its own nearest bit of skin, some on the neck, some on the
        /// shoulder: as soon as somebody moved, the edge tore into spikes (2026-12-26). Neighbours share their bones there now.</summary>
        void Supple(string[] bones)
        {
            var used = new List<int>(); var slot = new int[256]; Array.Fill(slot, -1); for (int i = 0; i < Count * 4; i++) if (Share[i] > 0 && slot[Bones[i]] < 0) { slot[Bones[i]] = used.Count; used.Add(Bones[i]); }
            int B = used.Count; var w = new float[Welds * B]; var soft = new float[Welds]; bool Neck(int b) => bones[b].StartsWith("neck") || bones[b] == "Head";
            for (int g = 0; g < Welds; g++) for (int k = 0; k < 4; k++) { int i = One[g] * 4 + k; if (Share[i] == 0) continue; w[g * B + slot[Bones[i]]] += Share[i] / 255f; if (Neck(Bones[i])) soft[g] = 1f; }
            for (int n = 0; n < 5; n++) { var next = (float[])soft.Clone(); for (int g = 0; g < Welds; g++) for (int q = From[g]; q < From[g + 1]; q++) next[g] = MathF.Max(next[g], soft[Near[q]] - 0.17f); soft = next; }
            for (int n = 0; n < 16; n++)
            {
                var next = (float[])w.Clone();
                for (int g = 0; g < Welds; g++) { int a = From[g], b = From[g + 1]; if (soft[g] <= 0f || a == b) continue; for (int k = 0; k < B; k++) { float m = 0f; for (int q = a; q < b; q++) m += w[Near[q] * B + k]; next[g * B + k] = w[g * B + k] + (m / (b - a) - w[g * B + k]) * 0.7f * soft[g]; } }
                w = next;
            }
            for (int i = 0; i < Count; i++)
            {
                int g = Weld[i]; if (soft[g] <= 0f) continue; float all = 0f; Span<int> top = stackalloc int[4]; Span<float> much = stackalloc float[4]; much.Clear();
                for (int k = 0; k < B; k++) { float m = w[g * B + k]; for (int t = 0; t < 4; t++) if (m > much[t]) { for (int u = 3; u > t; u--) { much[u] = much[u - 1]; top[u] = top[u - 1]; } much[t] = m; top[t] = k; break; } }
                for (int t = 0; t < 4; t++) all += much[t]; int left = 255; for (int t = 3; t >= 0; t--) { int q = t == 0 ? left : (int)(much[t] / all * 255f); left -= q; Bones[i * 4 + t] = (byte)used[much[t] > 0f ? top[t] : top[0]]; Share[i * 4 + t] = (byte)q; }
            }
        }

        /// <summary>Only which point hangs on which (hair).</summary>
        internal void Joined()
        {
            lock (this)
            {
                if (From != null) return;
                var next = new HashSet<int>[Welds]; for (int i = 0; i + 2 < Tris.Length; i += 3) for (int k = 0; k < 3; k++) { int u = Weld[Tris[i + k]], v = Weld[Tris[i + (k + 1) % 3]]; if (u == v) continue; (next[u] ??= new HashSet<int>()).Add(v); (next[v] ??= new HashSet<int>()).Add(u); }
                var from = new int[Welds + 1]; var near = new List<int>(); for (int i = 0; i < Welds; i++) { if (next[i] != null) near.AddRange(next[i]); from[i + 1] = near.Count; }
                Near = near.ToArray(); From = from;
            }
        }

        internal void Sewing(string[] bones = null)
        {
            lock (this)
            {
                if (Hem != null) return;
                var one = new Dictionary<long, (int n, int a, int b, bool split)>();
                for (int i = 0; i + 2 < Tris.Length; i += 3)
                    for (int k = 0; k < 3; k++)
                    {
                        if (Turned(Tris[i]) || Turned(Tris[i + 1]) || Turned(Tris[i + 2])) break;  // (the hem is where the cloth turns, not where the turned bit ends)
                        int a = Tris[i + k], b = Tris[i + (k + 1) % 3], u = Weld[a], v = Weld[b]; if (u == v) continue; long key = (long)Math.Min(u, v) << 32 | (uint)Math.Max(u, v);
                        if (one.TryGetValue(key, out var e)) one[key] = (e.n + 1, e.a, e.b, e.split || !(e.a == b && e.b == a)); else one[key] = (1, a, b, false);
                    }
                // where the cut follows the grain of the mesh in zigzags there is no line a tailor would sew: only straight runs count
                var ends = new Dictionary<int, List<(int from, int to)>>(); void Join(int u, int a, int b) { if (!ends.TryGetValue(u, out var l)) ends[u] = l = new List<(int, int)>(); l.Add((a, b)); }
                foreach (var e in one.Values) if (e.n > 1 && e.split) { Join(Weld[e.a], e.a, e.b); Join(Weld[e.b], e.b, e.a); }
                bool Straight(int u) { var l = ends[u]; if (l.Count != 2) return l.Count == 1; var p = Unit(Pos[l[0].to] - Pos[l[0].from]); var q = Unit(Pos[l[1].to] - Pos[l[1].from]); return Vector3.Dot(p, q) < -0.80f; }
                static Vector3 Unit(Vector3 v) => v / MathF.Max(v.Length(), 1e-9f);
                var next = new HashSet<int>[Welds]; for (int i = 0; i + 2 < Tris.Length; i += 3) for (int k = 0; k < 3; k++) { int u = Weld[Tris[i + k]], v = Weld[Tris[i + (k + 1) % 3]]; if (u == v) continue; (next[u] ??= new HashSet<int>()).Add(v); (next[v] ??= new HashSet<int>()).Add(u); }
                Beside = new int[Welds][]; for (int i = 0; i < Welds; i++) Beside[i] = next[i] == null ? Array.Empty<int>() : System.Linq.Enumerable.ToArray(next[i]);
                From = new int[Welds + 1]; for (int i = 0; i < Welds; i++) From[i + 1] = From[i] + Beside[i].Length; Near = new int[From[Welds]]; for (int i = 0; i < Welds; i++) Beside[i].CopyTo(Near, From[i]);
                Host = Sewn(); if (Layer >= 1 && Layer <= 4 && bones != null) Supple(bones);
                Seam = Along(one.Values, e => e.n > 1 && e.split && Straight(Weld[e.a]) && Straight(Weld[e.b])); bool Cloth_(int i) => Host[i] < 0 && (Slot == null || Slot[i] < 2 || Slot[i] == 5); Hem = Along(one.Values, e => e.n == 1 && Cloth_(e.a) && Cloth_(e.b));  // (buttons and buckles have no hem: each used to wear a ring of stitches)
                Lips();
            }
        }
        void Lips()
        {
            if (Slot == null || Array.FindIndex(Slot, x => x >= 6) < 0) return;
            var lip = new int[Count]; Array.Fill(lip, -1); var rims = new Dictionary<(int, int, int), List<int>>(); const float C = 0.02f; (int, int, int) At(Vector3 p) => ((int)MathF.Floor(p.X / C), (int)MathF.Floor(p.Y / C), (int)MathF.Floor(p.Z / C));
            for (int i = 0; i < Count; i++) if (Slot[i] < 6 && Hem[i] < 0.0001f) { var c = At(Pos[i]); if (!rims.TryGetValue(c, out var l)) rims[c] = l = new List<int>(); l.Add(i); }
            for (int i = 0; i < Count; i++)
            {
                if (Slot[i] < 6) continue; var (x, y, z) = At(Pos[i]); float best = 1f;
                for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int c = -1; c <= 1; c++) if (rims.TryGetValue((x + a, y + b, z + c), out var l)) foreach (int r in l) { float q = Vector3.DistanceSquared(Pos[i], Pos[r]); if (q < best) { best = q; lip[i] = r; } }
            }
            Lip = lip;
        }
        float[] Along(IEnumerable<(int n, int a, int b, bool split)> edges, Func<(int n, int a, int b, bool split), bool> want)
        {
            var cells = new Dictionary<(int, int, int), List<(Vector3, Vector3)>>();
            (int, int, int) At(Vector3 p) => ((int)MathF.Floor(p.X / REACH), (int)MathF.Floor(p.Y / REACH), (int)MathF.Floor(p.Z / REACH));
            foreach (var e in edges)
            {
                if (!want(e)) continue;
                var p = Pos[e.a]; var q = Pos[e.b]; int n = 1 + (int)(Vector3.Distance(p, q) / REACH);
                for (int s = 0; s <= n; s++) { var c = At(Vector3.Lerp(p, q, s / (float)n)); if (!cells.TryGetValue(c, out var l)) cells[c] = l = new List<(Vector3, Vector3)>(); if (l.Count == 0 || l[l.Count - 1] != (p, q)) l.Add((p, q)); }
            }
            var d = new float[Count];
            for (int i = 0; i < Count; i++)
            {
                float best = REACH; var p = Pos[i]; var (x, y, z) = At(p);
                for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int c = -1; c <= 1; c++)
                    if (cells.TryGetValue((x + a, y + b, z + c), out var l)) foreach (var (s, t) in l) { var st = t - s; float k = Math.Clamp(Vector3.Dot(p - s, st) / MathF.Max(st.LengthSquared(), 1e-12f), 0f, 1f); best = MathF.Min(best, Vector3.Distance(p, s + st * k)); }
                d[i] = best;
            }
            return d;
        }
    }

    public sealed class PeopleShape { public string Name; public int Sign; internal ushort[] Ix; internal short[] By; internal float[] Joints; }

    public sealed class PeopleSex
    {
        internal Vector3[] Ref, Nrm;          // the plain body and its surface directions
        public Vector3[] Joints;
        public List<PeopleShape> Shapes = new List<PeopleShape>();
        internal byte[] Paint;
        internal (ushort[] ix, short[] by)[] Expressions;
    }

    public sealed class PeopleData
    {
        public const int Body = 13380;
        public string[] Bones, Expressions;
        public int[] Parents;
        public readonly PeopleSex[] Sexes = new PeopleSex[2];  // 0 men, 1 women
        public readonly Dictionary<string, PeoplePiece> Pieces = new Dictionary<string, PeoplePiece>();
        internal int[] BodyTris;              // the whole skin, for surface directions

        internal int[][] Beside;              // which points of the body touch which

        public PeopleData(byte[] file, IDictionary<string, int> folds = null)
        {
            if (file.Length < 8 || Encoding.ASCII.GetString(file, 0, 4) != "DRPE") throw new ArgumentException("not a people file");
            int n = BitConverter.ToInt32(file, 4), data = 8 + n;
            T[] Take<T>(JsonElement e) where T : unmanaged
            {
                int at = e[0].GetInt32(), size = e[1].GetInt32(); var a = new T[size];
                MemoryMarshal.Cast<byte, T>(file.AsSpan(data + at, size * Marshal.SizeOf<T>())).CopyTo(a); return a;
            }
            Vector3[] V3(JsonElement e) => MemoryMarshal.Cast<float, Vector3>(Take<float>(e)).ToArray();
            using var doc = JsonDocument.Parse(new ReadOnlyMemory<byte>(file, 8, n));
            var root = doc.RootElement;
            Bones = Strings(root.GetProperty("bones")); Expressions = Strings(root.GetProperty("expressions"));
            Parents = new int[Bones.Length]; int k = 0; foreach (var p in root.GetProperty("parents").EnumerateArray()) Parents[k++] = p.GetInt32();
            for (int s = 0; s < 2; s++)
            {
                var e = root.GetProperty("sexes").GetProperty(s == 0 ? "m" : "f"); var x = Sexes[s] = new PeopleSex { Ref = V3(e.GetProperty("ref")), Joints = V3(e.GetProperty("joints")), Paint = Take<byte>(e.GetProperty("paint")) };
                foreach (var h in e.GetProperty("shapes").EnumerateArray())
                    x.Shapes.Add(new PeopleShape { Name = h.GetProperty("name").GetString(), Sign = h.GetProperty("sign").GetInt32(), Ix = Take<ushort>(h.GetProperty("ix")), By = Take<short>(h.GetProperty("by")), Joints = Take<float>(h.GetProperty("joints")) });
                var ex = new List<(ushort[], short[])>(); foreach (var h in e.GetProperty("expressions").EnumerateArray()) ex.Add((Take<ushort>(h.GetProperty("ix")), Take<short>(h.GetProperty("by")))); x.Expressions = ex.ToArray();
            }
            foreach (var q in root.GetProperty("pieces").EnumerateObject())
            {
                var e = q.Value; float F(string a, float d) => e.TryGetProperty(a, out var v) ? (float)v.GetDouble() : d;
                var p = new PeoplePiece { Name = q.Name, Kind = e.GetProperty("kind").GetString(), Count = e.GetProperty("points").GetInt32(), Layer = (int)F("layer", 0), Metres = F("metres", 1f), Lift = F("lift", 0f), HatGap = F("hat_gap", 0f) };
                p.Pos = V3(e.GetProperty("pos")); p.Uv = MemoryMarshal.Cast<float, Vector2>(Take<float>(e.GetProperty("uv"))).ToArray();
                var nr = Take<sbyte>(e.GetProperty("nrm")); var tn = Take<sbyte>(e.GetProperty("tan")); p.Nrm = new Vector3[p.Count]; p.Tan = new Vector4[p.Count];
                for (int i = 0; i < p.Count; i++) { p.Nrm[i] = Unit(new Vector3(nr[i * 4], nr[i * 4 + 1], nr[i * 4 + 2])); var t = Unit(new Vector3(tn[i * 4], tn[i * 4 + 1], tn[i * 4 + 2])); p.Tan[i] = new Vector4(t, tn[i * 4 + 3] < 0 ? -1f : 1f); }
                p.Ref = Take<ushort>(e.GetProperty("ref")); var w = Take<ushort>(e.GetProperty("w")); p.W = new float[w.Length]; for (int i = 0; i < w.Length; i++) p.W[i] = w[i] / 65535f;
                p.Bones = Take<byte>(e.GetProperty("bones")); p.Share = Take<byte>(e.GetProperty("share")); p.Weld = Take<ushort>(e.GetProperty("weld")); foreach (var a in p.Weld) p.Welds = Math.Max(p.Welds, a + 1);
                p.Tris = Take<ushort>(e.GetProperty("tris"));
                if (e.TryGetProperty("slot", out var sl)) p.Slot = Take<byte>(sl);
                if (e.TryGetProperty("covers", out var cv)) p.Covers = Take<byte>(cv);
                if (e.TryGetProperty("press", out var pr)) p.Press = Take<byte>(pr);
                if (e.TryGetProperty("expr", out var xp)) p.Expr = Take<short>(xp);
                if (e.TryGetProperty("hat", out var ht)) p.Hat = new[] { (float)ht[0].GetDouble(), (float)ht[1].GetDouble() };
                var lods = new List<(float, ushort[])>();
                if (e.TryGetProperty("lods", out var ls)) foreach (var l in ls.EnumerateArray()) { int at = l[1].GetInt32(), c = l[2].GetInt32(); var a = new ushort[c]; Buffer.BlockCopy(file, data + at, a, 0, c * 2); lods.Add(((float)l[0].GetDouble(), a)); }
                p.Lods = lods.ToArray();
                string fold = e.TryGetProperty("fold", out var fd) ? fd.GetString() : "";
                p.Fold = fold != "" && folds != null && folds.TryGetValue(fold, out int fi) ? fi : 0;
                Pieces[q.Name] = p;
            }
            // the whole skin's triangles (head + body share their points through Ref)
            var bt = new List<int>(); foreach (var part in new[] { "m_head", "m_body" }) { var p = Pieces[part]; foreach (var i in p.Tris) bt.Add(p.Ref[i * 3]); }
            BodyTris = bt.ToArray();
            var beside = new HashSet<int>[Body]; for (int i = 0; i < Body; i++) beside[i] = new HashSet<int>();
            for (int i = 0; i + 2 < BodyTris.Length; i += 3) for (int q = 0; q < 3; q++) { int a = BodyTris[i + q], b = BodyTris[i + (q + 1) % 3]; beside[a].Add(b); beside[b].Add(a); }
            Beside = new int[Body][]; for (int i = 0; i < Body; i++) { Beside[i] = new int[beside[i].Count]; beside[i].CopyTo(Beside[i]); }
            for (int s = 0; s < 2; s++) Sexes[s].Nrm = Directions(Sexes[s].Ref, BodyTris);
        }

        static string[] Strings(JsonElement e) { var l = new List<string>(); foreach (var x in e.EnumerateArray()) l.Add(x.GetString()); return l.ToArray(); }
        internal static Vector3 Unit(Vector3 v) { float l = v.Length(); return l > 1e-9f ? v / l : Vector3.UnitY; }

        internal static Vector3[] Directions(Vector3[] v, int[] tris)
        {
            var n = new Vector3[v.Length];
            for (int i = 0; i + 2 < tris.Length; i += 3) { int a = tris[i], b = tris[i + 1], c = tris[i + 2]; var q = Vector3.Cross(v[b] - v[a], v[c] - v[a]); n[a] += q; n[b] += q; n[c] += q; }
            for (int i = 0; i < n.Length; i++) n[i] = Unit(n[i]);
            return n;
        }
    }

    /// <summary>One garment on a person: which, and the colours and cloths of its parts.</summary>
    public struct Worn { public string Piece; public uint Dye0, Dye1; public int Cloth0, Cloth1, Pattern; }

    /// <summary>Everything that makes one person look like themselves.</summary>
    public sealed class Look
    {
        public bool Female;
        public readonly Dictionary<string, float> Sliders = new Dictionary<string, float>();
        public string Hair = "", Beard = "", Brow = "brow_1";
        public bool Queue;
        public readonly List<Worn> Wears = new List<Worn>();
    }

    /// <summary>One surface to draw. Colours are 0xAABBGGRR (bytes r, g, b, a).</summary>
    public sealed class Part
    {
        public string Kind;                   // skin, strand, wet, cloth
        public Vector2[] Sewn;                // clothes: how far from an edge, how far from a seam
        public Vector3[] Pos, Nrm; public Vector4[] Tan; public Vector2[] Uv; public uint[] Color, Custom; public int[] Bones; public float[] Weights; public int[] Tris;
        public List<(float size, int[] tris)> Lods = new List<(float, int[])>();
        public Vector3[][] Expr;              // per expression, how far each point moves (null = none)
        public Vector3[][] ExprNrm;           // and which way its surface then points (skin only). Both borrowed: go by Pos.Length, and Let go
        public void LetGo() { foreach (var l in new[] { Expr, ExprNrm }) if (l != null) foreach (var a in l) Bench.Back(a); Expr = ExprNrm = null; }
    }

    public sealed class Made
    {
        public readonly List<Part> Head = new List<Part>(), Body = new List<Part>();
        public Vector3[] Joints;
        public float Lift, Height;
    }

    /// <summary>Arrays to work in, borrowed and given back: made anew for every person they were 40 MB each time, and .NET kept stopping
    /// the game to clear them away (2026-12-29). They may be longer than asked for: go by the count, never by Length.</summary>
    static class Bench
    {
        public static T[] Take<T>(int n) { var a = System.Buffers.ArrayPool<T>.Shared.Rent(n); Array.Clear(a, 0, n); return a; }
        public static T[] Copy<T>(T[] of, int n) { var a = System.Buffers.ArrayPool<T>.Shared.Rent(n); Array.Copy(of, a, n); return a; }
        public static void Back<T>(T[] a) { if (a != null) System.Buffers.ArrayPool<T>.Shared.Return(a); }
    }

    public static class Tailor
    {
        static readonly string[] HEAD_WET = { "eyes", "teeth", "tongue" };

        public static Made Make(PeopleData d, Look look)
        {
            string s = look.Female ? "f_" : "m_"; var sex = d.Sexes[look.Female ? 1 : 0];
            // 1. the body with its sliders
            var v = (Vector3[])sex.Ref.Clone(); var joints = (Vector3[])sex.Joints.Clone(); bool changed = false;
            foreach (var h in sex.Shapes)
            {
                if (!look.Sliders.TryGetValue(h.Name, out float a) || a * h.Sign <= 0.001f) continue;
                float k = MathF.Abs(a) * 1e-5f; changed = true;
                for (int i = 0; i < h.Ix.Length; i++) v[h.Ix[i]] += new Vector3(h.By[i * 3], h.By[i * 3 + 1], h.By[i * 3 + 2]) * k;
                float q = MathF.Abs(a);
                for (int i = 0; i < joints.Length; i++) joints[i] += new Vector3(h.Joints[i * 3], h.Joints[i * 3 + 1], h.Joints[i * 3 + 2]) * q;
            }
            var move = new Vector3[v.Length];
            if (changed) for (int i = 0; i < v.Length; i++) move[i] = v[i] - sex.Ref[i];
            var dir = changed ? PeopleData.Directions(v, d.BodyTris) : sex.Nrm;
            var made = new Made { Joints = joints };
            float top = 0f; foreach (var p in v) top = MathF.Max(top, p.Y); made.Height = top;

            // 2. what is worn, inner layers first; what each point of the body has over it
            var worn = new List<(PeoplePiece p, Worn w)>();
            foreach (var w in look.Wears) if (d.Pieces.TryGetValue(s + w.Piece, out var p)) worn.Add((p, w));
            worn.Sort((a, b) => a.p.Layer.CompareTo(b.p.Layer));
            float[] hat = null; float hatGap = 0f;
            foreach (var (p, _) in worn) { made.Lift = MathF.Max(made.Lift, p.Lift); if (p.Hat != null) { hat = p.Hat; hatGap = p.HatGap; } }
            bool Hidden(byte[] cov, int i) => cov != null && (cov[i >> 3] >> (i & 7) & 1) != 0;

            // 3. clothes
            var cloth = new Joiner("cloth");
            var hang = new float[ROUND * DOWN];      // the same for what hangs free below the hips, by direction and height
            var thick = new float[PeopleData.Body];  // how far out the clothes put on so far reach, over each point of the body
            var cut = new List<(PeoplePiece p, Worn w, Vector3[] pos, bool[] gone, float[] loose)>();
            for (int n = 0; n < worn.Count; n++)
            {
                var (p, w) = worn[n];
                bool[] gone = null; float[] press = null;
                for (int m = 0; m < worn.Count; m++)
                {
                    var o = worn[m].p; if (o.Layer <= p.Layer) continue;
                    if (o.Covers != null) { gone ??= new bool[p.Count]; for (int i = 0; i < p.Count; i++) gone[i] |= Hidden(o.Covers, p.Ref[i * 3]) && Hidden(o.Covers, p.Ref[i * 3 + 1]) && Hidden(o.Covers, p.Ref[i * 3 + 2]); }
                    if (o.Press != null) { press ??= new float[p.Count]; for (int i = 0; i < p.Count; i++) press[i] = MathF.Max(press[i], (o.Press[p.Ref[i * 3]] * p.W[i * 3] + o.Press[p.Ref[i * 3 + 1]] * p.W[i * 3 + 1] + o.Press[p.Ref[i * 3 + 2]] * p.W[i * 3 + 2]) / 255f); }
                }
                var pos = Follow(p, move, changed);
                if (press != null && p.Layer < 6)
                    for (int i = 0; i < p.Count; i++)
                    {
                        if (press[i] <= 0.01f) continue;
                        int a = p.Ref[i * 3], b = p.Ref[i * 3 + 1], c = p.Ref[i * 3 + 2]; float wa = p.W[i * 3], wb = p.W[i * 3 + 1], wc = p.W[i * 3 + 2];
                        var at = v[a] * wa + v[b] * wb + v[c] * wc; var up = PeopleData.Unit(dir[a] * wa + dir[b] * wb + dir[c] * wc); float off = Vector3.Dot(pos[i] - at, up), flat = 0.004f + 0.0025f * p.Layer;
                        if (off > flat) pos[i] -= up * ((off - flat) * press[i]);
                    }
                p.Sewing(d.Bones); if (p.Layer < 4) Settle(d, p, pos, v, dir); var was = Follow(p, move, changed); cut.Add((p, w, pos, gone, Layered(d, p, pos, v, dir, thick, gone, press)));
                Hang(d, p, pos, joints, hang);
                for (int i = 0; i < p.Count; i++)
                {
                    int h = p.Host[i]; if (h < 0) continue; var o = p.Nrm[h]; var by = pos[h] - was[h]; foreach (int g in p.Beside[p.Weld[h]]) { int q = p.One[g]; var m = pos[q] - was[q]; if (Vector3.Dot(m, o) > Vector3.Dot(by, o)) by = m; }  // (it goes with the cloth round it, on top)
                    pos[i] = was[i] + by + o * 0.0022f;
                }
                Bench.Back(was);
            }
            foreach (var (p, w, pos, gone, loose) in cut)
            {
                if (p.Slot != null && Array.IndexOf(p.Slot, (byte)5) >= 0)  // a collar folds down over the waistcoat and the coat put on after it
                {   // it moves as one piece: the same all through its height, changing slowly round the neck
                    var neck = joints[Array.IndexOf(d.Bones, "neck_01")]; const int N = 24; var need = new float[N]; var by = new float[p.Count];
                    int Way(Vector3 q) => Math.Min((int)((MathF.Atan2(q.X - neck.X, q.Z - neck.Z) + MathF.PI) / (2f * MathF.PI) * N), N - 1);
                    for (int i = 0; i < p.Count; i++)
                    {
                        if (p.Slot[i] != 5) continue; if (gone != null) gone[i] = false; loose[i] *= 0.3f;
                        int a = p.Ref[i * 3], b = p.Ref[i * 3 + 1], c = p.Ref[i * 3 + 2]; float wa = p.W[i * 3], wb = p.W[i * 3 + 1], wc = p.W[i * 3 + 2]; var at = v[a] * wa + v[b] * wb + v[c] * wc; var up = PeopleData.Unit(dir[a] * wa + dir[b] * wb + dir[c] * wc);
                        float off = Vector3.Dot(pos[i] - at, up); by[i] = Math.Clamp((off - 0.005f) / 0.006f, 0f, 1f); if (by[i] <= 0.3f) continue;  // (the stand of the collar stays at the neck, the fall goes over)
                        float least = thick[a] * wa + thick[b] * wb + thick[c] * wc + 0.013f; int u = Way(pos[i]); need[u] = MathF.Max(need[u], Math.Clamp(least - off, 0f, 0.036f));
                    }
                    for (int n = 0; n < 4; n++) { var next = new float[N]; for (int u = 0; u < N; u++) { float side = (need[(u + 1) % N] + need[(u + N - 1) % N]) * 0.5f; next[u] = MathF.Max(need[u] * 0.85f, need[u] * 0.5f + side * 0.5f); } need = next; }
                    for (int i = 0; i < p.Count; i++)
                    {
                        if (p.Slot[i] != 5 || by[i] <= 0f) continue; float t = (MathF.Atan2(pos[i].X - neck.X, pos[i].Z - neck.Z) + MathF.PI) / (2f * MathF.PI) * N - 0.5f; int u = (int)MathF.Floor(t); t -= u; float m = need[(u + N) % N] * (1f - t) + need[(u + 1) % N] * t;
                        var o = PeopleData.Unit(new Vector3(pos[i].X - neck.X, 0f, pos[i].Z - neck.Z)); pos[i] += (o + Vector3.UnitY * 0.25f) * (m * by[i]);
                    }
                }
                if (p.Lip != null) for (int i = 0; i < p.Count; i++) { int r = p.Lip[i]; if (r < 0) continue; pos[i] = pos[r] + p.Pos[i] - p.Pos[r]; loose[i] = loose[r]; if (gone != null) gone[i] = gone[r]; }
                var facing = Smooth(p, pos);
                cloth.Add(p, pos, facing, gone, (i) =>
                {
                    int slot = p.Slot != null ? p.Slot[i] : 0; if (slot == 5 || slot == 6) slot = 0; else if (slot == 7) slot = 1; uint dye = slot == 1 ? w.Dye1 : slot == 0 ? w.Dye0 : slot == 2 ? LEATHER : slot == 3 ? BRASS : BONE;
                    int fabric = slot == 1 ? w.Cloth1 : slot == 0 ? w.Cloth0 : slot == 2 ? 4 : slot == 3 ? 200 : 201;  // 200 metal, 201 bone or wood
                    return (dye & 0xFFFFFFu | (uint)(loose[i] * 255f) << 24, (uint)(p.Fold & 255) | (uint)(fabric & 255) << 8 | (uint)Math.Clamp((int)(p.Metres * 60f), 1, 255) << 16 | (uint)(slot | (slot == 0 ? w.Pattern << 3 : 0)) << 24);
                });
                Bench.Back(facing);
            }

            // 4. skin that still shows
            var skin = new bool[PeopleData.Body];
            foreach (var (p, _) in worn) if (p.Covers != null) for (int i = 0; i < skin.Length; i++) skin[i] |= Hidden(p.Covers, i);
            if (hat != null) { float back = joints[Array.IndexOf(d.Bones, "Head")].Z; for (int i = 0; i < skin.Length; i++) if (v[i].Y - (hat[0] + (v[i].Z - back) * hat[1]) > 0.016f) skin[i] = true; }  // (the skull inside a cap or a hat: some heads are bigger than their hat)
            foreach (var part in new[] { "head", "body" })
            {
                var p = d.Pieces[s + part]; var pos = new Vector3[p.Count]; var nrm = new Vector3[p.Count]; var gone = new bool[p.Count];
                for (int i = 0; i < p.Count; i++) { int r = p.Ref[i * 3]; pos[i] = v[r]; nrm[i] = dir[r]; gone[i] = skin[r]; }
                var j = new Joiner("skin") { Shift = part == "body" ? 2f : 0f }; j.Add(p, pos, nrm, gone, (i) => { int r = p.Ref[i * 3]; return ((uint)sex.Paint[r * 3] | (uint)sex.Paint[r * 3 + 1] << 8 | (uint)sex.Paint[r * 3 + 2] << 16 | 0xFF000000u, 0u); });
                if (part == "head") j.Express(d, sex, p, null); (part == "head" ? made.Head : made.Body).Add(j.Done());
            }

            // 5. lashes, brows and beard move with the face; eyes and mouth too
            var fringe = new Joiner("fringe"); var strands = new Joiner("strand"); var wet = new Joiner("wet");
            void Put(Joiner j, string name, uint custom, bool express)
            {
                if (!d.Pieces.TryGetValue(s + name, out var p)) return;
                var pos = Follow(p, move, changed); bool[] gone = null;
                if (p.Kind == "strand" && changed) OffTheSkin(p, pos, sex, v, dir);
                if (name.StartsWith("hair_") && hat != null) gone = UnderHat(p, SkinUnder(p, sex), pos, v, dir, hat, hatGap, joints[Array.IndexOf(d.Bones, "Head")]);
                if (name.StartsWith("hair_") || name == "queue") OverClothes(p, pos, cut, joints[Array.IndexOf(d.Bones, "neck_01")].Y);
                var facing = changed ? Smooth(p, pos) : null; j.Add(p, pos, facing ?? p.Nrm, gone, p.Slot == null ? (i) => (0xFFFFFFFFu, custom) : (i) => (0x00FFFFFFu | (uint)p.Slot[i] << 24, custom));  // (alpha = how long the fur is there)
                Bench.Back(pos); Bench.Back(facing); if (express) j.Express(d, sex, p, p.Expr);
            }
            Put(fringe, "lashes", 4u | (look.Female ? 1u : 0u) << 8, true);
            int brow = int.TryParse(look.Brow.Replace("brow_", ""), out int bi) ? Math.Clamp(bi, 0, 12) : 1; if (brow > 0) Put(fringe, "brow_" + brow, 4u | (uint)(brow + 3) << 8, true);
            if (look.Beard != "" && look.Beard != "none") Put(strands, look.Beard, 0u, true);
            for (int i = 0; i < 3; i++) Put(wet, HEAD_WET[i], (uint)i, true);
            if (strands.Any) made.Head.Add(strands.Done()); made.Head.Add(wet.Done()); made.Head.Add(fringe.Done());
            var hair = new Joiner("strand");
            if (look.Hair != "") Put(hair, "hair_" + look.Hair, 0u, false);
            if (look.Queue) Put(hair, "queue", 0u, false);
            if (cloth.Any) made.Body.Add(cloth.Done());
            if (hair.Any) made.Body.Add(hair.Done());
            foreach (var c in cut) Bench.Back(c.pos);  // (the hair was laid over them)
            return made;
        }

        const uint LEATHER = 0x18284au, BRASS = 0x4a8fc0u, BONE = 0x8fb0c8u;  // 0xBBGGRR

        /// <summary>A piece's points, moved along with the three body points under each.</summary>
        static Vector3[] Follow(PeoplePiece p, Vector3[] move, bool changed)
        {
            var q = Bench.Copy(p.Pos, p.Count); if (!changed) return q;
            for (int i = 0; i < p.Count; i++) q[i] += move[p.Ref[i * 3]] * p.W[i * 3] + move[p.Ref[i * 3 + 1]] * p.W[i * 3 + 1] + move[p.Ref[i * 3 + 2]] * p.W[i * 3 + 2];
            return q;
        }

        /// <summary>Puts one garment on over the ones already there: it lies outside them everywhere (they used to show through
        /// each other), its armholes and necklines lie down on what is under them, and `thick` grows by it. Returns how loosely
        /// each point hangs, 0 held .. 1 free: what the wind may move (people/cloth.gdshader).</summary>
        static float[] Layered(PeopleData d, PeoplePiece p, Vector3[] pos, Vector3[] v, Vector3[] dir, float[] thick, bool[] gone, float[] press)
        {
            var loose = new float[p.Count]; const int Body = PeopleData.Body; var mine = Bench.Take<float>(Body); const float GAP = 0.0032f;
            var push = Bench.Take<Vector3>(p.Count); bool any = false;
            for (int i = 0; i < p.Count; i++)
            {
                if (p.Slot != null && p.Slot[i] >= 5) continue;
                int a = p.Ref[i * 3], b = p.Ref[i * 3 + 1], c = p.Ref[i * 3 + 2]; float wa = p.W[i * 3], wb = p.W[i * 3 + 1], wc = p.W[i * 3 + 2];
                float under = MathF.Max(thick[a] * wa + thick[b] * wb + thick[c] * wc, MathF.Max(thick[a], MathF.Max(thick[b], thick[c])) * 0.8f); if (under <= 0f) continue;
                var by = pos[i] - (v[a] * wa + v[b] * wb + v[c] * wc); if (by.LengthSquared() >= 0.06f * 0.06f) continue;
                var up = PeopleData.Unit(dir[a] * wa + dir[b] * wb + dir[c] * wc); float off = Vector3.Dot(by, up); if (off < under + GAP) { push[i] = up * (under + GAP - off); any = true; }
            }
            if (any) Ease(p, pos, push);
            Bench.Back(push); var lay = Bench.Take<Vector3>(p.Count); bool low = false;
            for (int i = 0; i < p.Count; i++)
            {
                int a = p.Ref[i * 3], b = p.Ref[i * 3 + 1], c = p.Ref[i * 3 + 2]; float wa = p.W[i * 3], wb = p.W[i * 3 + 1], wc = p.W[i * 3 + 2];
                var at = v[a] * wa + v[b] * wb + v[c] * wc; var up = PeopleData.Unit(dir[a] * wa + dir[b] * wb + dir[c] * wc); var by = pos[i] - at; float off = Vector3.Dot(by, up);
                float under = MathF.Max(thick[a] * wa + thick[b] * wb + thick[c] * wc, MathF.Max(thick[a], MathF.Max(thick[b], thick[c])) * 0.8f), least = under > 0f ? under + GAP : 0f;
                bool trunk = by.LengthSquared() < 0.06f * 0.06f;  // (a skirt or a coat tail hangs far from the skin: nothing to lie on)
                if (p.Slot != null && p.Slot[i] >= 5) { loose[i] = 0.3f; continue; }
                if (trunk && off < least) { pos[i] += up * (least - off); off = least; }
                else if (trunk && p.Layer >= 2 && under > 0f && p.Hem[i] < 0.022f && off > least + 0.002f) { float k = 1f - p.Hem[i] / 0.022f; k = k * k * (3f - 2f * k); float down = (off - least - 0.002f) * k; lay[i] = up * -down; low = true; off -= down; }
                float free = trunk ? Math.Clamp((off - under - 0.008f) / 0.045f, 0f, 0.55f) * Math.Clamp(p.Hem[i] / 0.03f, 0f, 1f) : 1f;
                loose[i] = Math.Clamp(free * (press != null ? 1f - press[i] : 1f), 0f, 1f);
                if (gone != null && gone[i] || !trunk || p.Slot != null && p.Slot[i] == 5) continue;
                if (wa > 0.15f) mine[a] = MathF.Max(mine[a], off); if (wb > 0.15f) mine[b] = MathF.Max(mine[b], off); if (wc > 0.15f) mine[c] = MathF.Max(mine[c], off);
            }
            if (low) Ease(p, pos, lay, false);
            Bench.Back(lay);
            for (int n = 0; n < 3; n++)  // (the body has more points than the cloth: the ones between take their neighbours')
            {
                var next = Bench.Copy(mine, Body);
                for (int i = 0; i < Body; i++) { if (mine[i] > 0f) continue; float s = 0f; int k = 0; foreach (int j in d.Beside[i]) if (mine[j] > 0f) { s += mine[j]; k++; } if (k > (n == 0 ? 0 : 1)) next[i] = s / k; }
                Bench.Back(mine); mine = next;
            }
            for (int i = 0; i < thick.Length; i++) thick[i] = MathF.Max(thick[i], mine[i]);
            Bench.Back(mine);
            return loose;
        }

        /// <summary>Moves cloth out by `push`, and the cloth round it along with it, less and less: a garment lifts as a sheet.
        /// (2026-12-26: every point went by itself, which tore collars and necklines into spikes.)</summary>
        static void Ease(PeoplePiece p, Vector3[] pos, Vector3[] push, bool must = true)
        {
            var all = Bench.Take<Vector3>(p.Welds); for (int i = 0; i < p.Count; i++) { int w = p.Weld[i]; if (push[i].LengthSquared() > all[w].LengthSquared()) all[w] = push[i]; }
            var least = must ? Bench.Copy(all, p.Welds) : null;
            // only where something moves, and round it: most of a garment stays as it is
            int[] from = p.From, near = p.Near; var mark = Bench.Take<bool>(p.Welds); var on = Bench.Take<int>(p.Welds); int many = 0; for (int w = 0; w < p.Welds; w++) if (all[w] != Vector3.Zero) { mark[w] = true; on[many++] = w; }
            var next = Bench.Take<Vector3>(p.Welds); int rounds = must ? 5 : 9;
            for (int n = 0; n < rounds; n++)
            {
                for (int k = 0, m0 = many; k < m0; k++) for (int q = from[on[k]]; q < from[on[k] + 1]; q++) if (!mark[near[q]]) { mark[near[q]] = true; on[many++] = near[q]; }
                for (int k = 0; k < many; k++)
                {
                    int w = on[k];
                    int a = from[w], b = from[w + 1]; if (a == b) { next[w] = all[w]; continue; }
                    var m = Vector3.Zero; for (int q = a; q < b; q++) m += all[near[q]]; m = m * (0.6f / (b - a)) + all[w] * 0.4f;
                    if (must) { float need = least[w].LengthSquared(); if (need > 0f) { float has = m.LengthSquared(); if (need > has) m = has > 1e-12f ? m * MathF.Sqrt(need / has) : least[w]; } }
                    next[w] = m;
                }
                (all, next) = (next, all);
            }
            for (int i = 0; i < p.Count; i++) pos[i] += all[p.Weld[i]];
            Bench.Back(all); Bench.Back(next); Bench.Back(least); Bench.Back(mark); Bench.Back(on);
        }

        /// <summary>Cloth has weight: on shoulders, the upper side of the arms and the thighs it lies on what is under it, and what
        /// there is too much of hangs below. (2026-12-26: sleeves stood 5 cm off the arm all round, like blown up.)</summary>
        static void Settle(PeopleData d, PeoplePiece p, Vector3[] pos, Vector3[] v, Vector3[] dir)
        {
            bool legs = p.Name.Contains("breeches") || p.Name.Contains("trousers"), boots = p.Name.Contains("boots") || p.Name.Contains("shoes") || p.Name.Contains("stockings"); if (boots) return;
            var lies = new float[d.Bones.Length]; for (int b = 0; b < lies.Length; b++) { string q = d.Bones[b]; lies[b] = legs ? (q.StartsWith("thigh") || q.StartsWith("calf") ? 1f : 0f) : q.StartsWith("upperarm") || q.StartsWith("clavicle") ? 1f : q.StartsWith("lowerarm") ? 0.45f : q.StartsWith("spine_0") ? 0.7f : 0f; }
            var push = Bench.Take<Vector3>(p.Count); bool any = false; float least = legs ? 0.016f : 0.004f + 0.0030f * p.Layer, hold = p.Layer >= 3 ? 0.93f : 0.82f;  // (a coat is cut to the shoulder)
            for (int i = 0; i < p.Count; i++)
            {
                if (p.Slot != null && p.Slot[i] > 1) continue; float k = 0f; for (int j = 0; j < 4; j++) k += lies[p.Bones[i * 4 + j]] * p.Share[i * 4 + j] / 255f; if (k < 0.05f) continue;
                int a = p.Ref[i * 3], b = p.Ref[i * 3 + 1], c = p.Ref[i * 3 + 2]; float wa = p.W[i * 3], wb = p.W[i * 3 + 1], wc = p.W[i * 3 + 2];
                var by = pos[i] - (v[a] * wa + v[b] * wb + v[c] * wc); if (by.LengthSquared() > 0.10f * 0.10f) continue; var up = PeopleData.Unit(dir[a] * wa + dir[b] * wb + dir[c] * wc); float off = Vector3.Dot(by, up);
                float side = p.Layer >= 3 ? 0.70f : 0.35f, top = legs ? 0.55f : side + (1f - side) * Math.Clamp((up.Y + 0.35f) / 0.6f, 0f, 1f); k *= top * hold * (legs ? 1f : Math.Clamp((p.Hem[i] - 0.03f) / 0.06f, 0f, 1f)); if (off <= least) continue;
                push[i] = up * ((least - off) * k); any = true;
            }
            if (any) Ease(p, pos, push, false);
            Bench.Back(push);
        }

        const int ROUND = 48, DOWN = 64; const float STEP = 0.016f;

        /// <summary>What hangs from the hips (skirts, aprons, coat tails) keeps outside all that hangs or stands under it, legs
        /// and breeches too: at every direction and height it is at least as far out as the layer beneath and a little more.
        /// (2026-12-26: only what lies ON the body was kept in order; aprons cut through skirts, tails through breeches.)</summary>
        static void Hang(PeopleData d, PeoplePiece p, Vector3[] pos, Vector3[] joints, float[] outer)
        {
            int first = Array.IndexOf(d.Bones, "skirt_0_a"), hips = Array.IndexOf(d.Bones, "pelvis"); if (first < 0) return; if (hips < 0) hips = 1;
            var mid = joints[hips]; float top = mid.Y + 0.06f; const float GAP = 0.007f;
            int Row(float y) => (int)((top - y) / STEP); int Way(Vector3 v) => Math.Min((int)((MathF.Atan2(v.X - mid.X, v.Z - mid.Z) + MathF.PI) / (2f * MathF.PI) * ROUND), ROUND - 1);
            float Out(Vector3 v) => MathF.Sqrt((v.X - mid.X) * (v.X - mid.X) + (v.Z - mid.Z) * (v.Z - mid.Z));
            var field = new float[ROUND * DOWN]; int At(int a, int r) => (a + ROUND) % ROUND * DOWN + Math.Clamp(r, 0, DOWN - 1);
            for (int a = 0; a < ROUND; a++) for (int r = 0; r < DOWN; r++) { float m = 0f; for (int da = -1; da <= 1; da++) for (int dr = -1; dr <= 1; dr++) m = MathF.Max(m, outer[At(a + da, r + dr)]); field[a * DOWN + r] = m; }
            for (int n = 0; n < 2; n++) { var next = new float[field.Length]; for (int a = 0; a < ROUND; a++) for (int r = 0; r < DOWN; r++) { float m = 0f, k = 0f; for (int da = -1; da <= 1; da++) for (int dr = -1; dr <= 1; dr++) { float f = field[At(a + da, r + dr)]; if (f > 0f) { m += f; k++; } } next[a * DOWN + r] = field[a * DOWN + r] > 0f ? m / k : 0f; } field = next; }
            float Under(Vector3 v)
            {   // how far what is under it reaches here, read smoothly
                float r = (top - v.Y) / STEP - 0.5f, a = (MathF.Atan2(v.X - mid.X, v.Z - mid.Z) + MathF.PI) / (2f * MathF.PI) * ROUND - 0.5f; int r0 = (int)MathF.Floor(r), a0 = (int)MathF.Floor(a); r -= r0; a -= a0;
                float A(int x, int y) => field[At(a0 + x, r0 + y)]; float q = A(0, 0), w = A(1, 0), e = A(0, 1), t = A(1, 1); if (MathF.Min(MathF.Min(q, w), MathF.Min(e, t)) <= 0f) return MathF.Max(MathF.Max(q, w), MathF.Max(e, t));
                return (q * (1f - a) + w * a) * (1f - r) + (e * (1f - a) + t * a) * r;
            }
            var mine = new float[ROUND * DOWN]; var push = Bench.Take<Vector3>(p.Count); bool any = false; bool Arm(int b) { var q = d.Bones[b]; return q.StartsWith("upperarm") || q.StartsWith("lowerarm") || q.StartsWith("hand") || q.StartsWith("thumb") || q.StartsWith("index") || q.StartsWith("middle") || q.StartsWith("ring") || q.StartsWith("pinky") || q.StartsWith("clavicle"); }
            for (int i = 0; i < p.Count; i++)
            {
                int r = Row(pos[i].Y); if (r < 0 || r >= DOWN) continue; float free = 0f; for (int k = 0; k < 4; k++) { int b = p.Bones[i * 4 + k]; if (b >= first && b < first + 16) free += p.Share[i * 4 + k] / 255f; }
                if (free < 0.02f && Arm(p.Bones[i * 4])) continue; float far = Out(pos[i]); if (far > 0.55f) continue;
                if (free >= 0.02f && p.Layer > 0)
                {
                    float least = Under(pos[i]); if (least > 0f && far < least + GAP && far > 0.02f) { float k = (least + GAP) / far; float s = Math.Clamp(free * 2f, 0f, 1f) * Math.Clamp((0.060f - (least - far)) / 0.030f, 0f, 1f); k = (k - 1f) * s;  // (deeper in it is a fold on the inside: let it be)
                        push[i] = new Vector3((pos[i].X - mid.X) * k, 0f, (pos[i].Z - mid.Z) * k); any = true; }
                }
            }
            if (any) Ease(p, pos, push);
            Bench.Back(push);
            for (int i = 0; i < p.Count; i++)
            {
                int r = Row(pos[i].Y); if (r < 0 || r >= DOWN) continue; float free = 0f; for (int k = 0; k < 4; k++) { int b = p.Bones[i * 4 + k]; if (b >= first && b < first + 16) free += p.Share[i * 4 + k] / 255f; }
                if (free < 0.02f && Arm(p.Bones[i * 4])) continue; float far = Out(pos[i]); if (far > 0.55f) continue;
                int c = Way(pos[i]) * DOWN + r; mine[c] = MathF.Max(mine[c], far);
            }
            for (int c = 0; c < outer.Length; c++) outer[c] = MathF.Max(outer[c], mine[c]);
        }

        static Vector3[] Smooth(PeoplePiece p, Vector3[] pos)
        {
            var acc = Bench.Take<Vector3>(p.Welds); var t = p.Tris;
            for (int i = 0; i + 2 < t.Length; i += 3) { var q = Vector3.Cross(pos[t[i + 1]] - pos[t[i]], pos[t[i + 2]] - pos[t[i]]); acc[p.Weld[t[i]]] += q; acc[p.Weld[t[i + 1]]] += q; acc[p.Weld[t[i + 2]]] += q; }
            var n = Bench.Take<Vector3>(p.Count);
            for (int i = 0; i < p.Count; i++) { var q = acc[p.Weld[i]]; float l = q.Length(); n[i] = l > 1e-12f ? q / l : p.Nrm[i]; if (p.Kind == "strand" && Vector3.Dot(n[i], p.Nrm[i]) < 0.5f) n[i] = p.Nrm[i]; }
            Bench.Back(acc); return n;
        }

        /// <summary>The point of the plain body nearest to each point of a hairstyle (within 4 cm, else -1). Worked out once.</summary>
        static int[] SkinUnder(PeoplePiece hair, PeopleSex sex)
        {
            var on = hair.Skin; if (on == null) lock (hair) if ((on = hair.Skin) == null)
            {
                const float C = 0.04f; (int, int, int) At(Vector3 q) => ((int)MathF.Floor(q.X / C), (int)MathF.Floor(q.Y / C), (int)MathF.Floor(q.Z / C));
                var cells = new Dictionary<(int, int, int), List<int>>(); for (int i = 0; i < sex.Ref.Length; i++) { if (sex.Ref[i].Y < sex.Joints[1].Y + 0.25f) continue; var c = At(sex.Ref[i]); if (!cells.TryGetValue(c, out var l)) cells[c] = l = new(); l.Add(i); }
                on = new int[hair.Count]; Array.Fill(on, -1);
                for (int i = 0; i < hair.Count; i++)
                {
                    var (x, y, z) = At(hair.Pos[i]); float best = 0.04f * 0.04f;
                    for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int c = -1; c <= 1; c++) if (cells.TryGetValue((x + a, y + b, z + c), out var l)) foreach (int k in l) { float q = Vector3.DistanceSquared(sex.Ref[k], hair.Pos[i]); if (q < best) { best = q; on[i] = k; } }
                }
                hair.Skin = on;
            }
            return on;
        }

        /// <summary>Every point of a lock goes with its root when a head has another shape, but the skull further along the lock may
        /// have grown more: there it is lifted back to as far off the skin as it was combed. (2026-12-29: bald patches.)</summary>
        static void OffTheSkin(PeoplePiece hair, Vector3[] pos, PeopleSex sex, Vector3[] v, Vector3[] dir)
        {
            var on = SkinUnder(hair, sex);
            var push = new Vector3[hair.Count]; bool any = false;
            for (int i = 0; i < hair.Count; i++)
            {
                int k = on[i]; if (k < 0) continue; float was = Vector3.Dot(hair.Pos[i] - sex.Ref[k], sex.Nrm[k]), now = Vector3.Dot(pos[i] - v[k], dir[k]);
                if (now < was - 0.0002f && was > -0.004f) { push[i] = dir[k] * MathF.Min(was - now, 0.03f); any = true; }
            }
            if (!any) return; hair.Joined(); Ease(hair, pos, push);
        }

        /// <summary>Long hair falls over what they wear, however many layers: every point of it is lifted clear of the cloth near it.
        /// (2026-12-29: it was combed over the bare body, so a coat swallowed it below the collar.)</summary>
        static void OverClothes(PeoplePiece hair, Vector3[] pos, List<(PeoplePiece p, Worn w, Vector3[] pos, bool[] gone, float[] loose)> cut, float neck)
        {
            float top = neck + 0.05f, low = float.MaxValue; for (int i = 0; i < hair.Count; i++) low = MathF.Min(low, pos[i].Y); if (low > top) return;
            const float CELL = 0.03f, GAP = 0.007f; var cells = new Dictionary<(int, int, int), List<(Vector3 at, Vector3 n)>>(); (int, int, int) At(Vector3 q) => ((int)MathF.Floor(q.X / CELL), (int)MathF.Floor(q.Y / CELL), (int)MathF.Floor(q.Z / CELL));
            var seen = new HashSet<(int, int, int)>(); const float FINE = 1f / 0.011f;  // (a point a centimetre says enough, outer garments first)
            for (int g = cut.Count - 1; g >= 0; g--)
            {
                var (p, _, at, gone, _) = cut[g]; if (p.Layer >= 6) continue;
                for (int i = 0; i < p.Count; i++) { if (at[i].Y > top + CELL || at[i].Y < low - CELL || gone != null && gone[i] || p.Host != null && p.Host[i] >= 0 || p.Turned(i) || !seen.Add(((int)MathF.Floor(at[i].X * FINE), (int)MathF.Floor(at[i].Y * FINE), (int)MathF.Floor(at[i].Z * FINE)))) continue; var c = At(at[i]); if (!cells.TryGetValue(c, out var l)) cells[c] = l = new(); l.Add((at[i], p.Nrm[i])); }
            }
            if (cells.Count == 0) return; var push = new Vector3[hair.Count]; bool any = false;
            for (int i = 0; i < hair.Count; i++)
            {
                if (pos[i].Y > top) continue;
                for (int round = 0; round < 2; round++)  // (once more from where that put it: the coat may reach further than the shirt)
                {
                    float most = 0f; var way = Vector3.Zero; var (x, y, z) = At(pos[i]);
                    for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int c = -1; c <= 1; c++)
                        if (cells.TryGetValue((x + a, y + b, z + c), out var l)) foreach (var (at, n) in l)
                        {
                            var by = pos[i] - at; float off = Vector3.Dot(by, n), need = GAP - off; if (need <= most || need > 0.05f) continue;
                            if ((by - n * off).LengthSquared() < 0.018f * 0.018f) { most = need; way = n; }
                        }
                    if (most <= 0f) break; pos[i] += way * most; push[i] += way * most; any = true;
                }
            }
            if (!any) return; hair.Joined(); for (int i = 0; i < hair.Count; i++) pos[i] -= push[i]; Ease(hair, pos, push);  // (a lock lifts as a whole, no hooks at the collar)
        }

        /// <summary>Hair under a hat: gone where the crown is, tucked in just below the rim.</summary>
        static bool[] UnderHat(PeoplePiece p, int[] skin, Vector3[] pos, Vector3[] v, Vector3[] dir, float[] hat, float gap, Vector3 head)
        {
            var gone = new bool[p.Count];
            for (int i = 0; i < p.Count; i++)
            {
                float up = pos[i].Y - (hat[0] + (pos[i].Z - head.Z) * hat[1]);
                gone[i] = up > 0.014f; if (up < -0.062f) continue;
                int r = skin[i] >= 0 ? skin[i] : p.Ref[i * 3]; var n = dir[r]; float off = Vector3.Dot(pos[i] - v[r], n), under = Math.Clamp((up + 0.012f) / 0.012f, 0f, 1f), most = MathF.Max(gap - 0.002f, 0.003f) * (1f - under) + 0.0006f * under, k = Math.Clamp((up + 0.062f) / 0.040f, 0f, 1f);  // (a hat presses the hair flat a little way below its rim too)
                if (off > most) pos[i] -= n * ((off - most) * k);
            }
            return gone;
        }

        /// <summary>Puts pieces together into one surface.</summary>
        sealed class Joiner
        {
            readonly Part _p; int _n;
            // (the lists grow to their size once and go round from one person to the next)
            sealed class Lists { public readonly List<Vector3> Pos = new(), Nrm = new(); public readonly List<Vector4> Tan = new(); public readonly List<Vector2> Uv = new(), Sewn = new(); public readonly List<uint> Col = new(), Cus = new(); public readonly List<int> Bones = new(), Tris = new(), Lod = new(); public readonly List<float> W = new(); }
            static readonly System.Collections.Concurrent.ConcurrentBag<Lists> _spare = new();
            readonly Lists _l = _spare.TryTake(out var l) ? l : new Lists();
            List<Vector3> _pos => _l.Pos; List<Vector3> _nrm => _l.Nrm; List<Vector4> _tan => _l.Tan; List<Vector2> _uv => _l.Uv; List<Vector2> _sewn => _l.Sewn; List<uint> _col => _l.Col; List<uint> _cus => _l.Cus; List<int> _bones => _l.Bones; List<int> _tris => _l.Tris; List<float> _w => _l.W;
            readonly List<(PeoplePiece p, int[] map)> _pieces = new(); readonly List<(int at, Vector3[] by)>[] _expr = new List<(int, Vector3[])>[16];
            public bool Any => _n > 0; public float Shift;
            public Joiner(string kind) { _p = new Part { Kind = kind }; }

            public void Add(PeoplePiece p, Vector3[] pos, Vector3[] nrm, bool[] gone, Func<int, (uint, uint)> paint)
            {
                var map = new int[p.Count]; Array.Fill(map, -1);
                for (int i = 0; i + 2 < p.Tris.Length; i += 3)
                {
                    int a = p.Tris[i], b = p.Tris[i + 1], c = p.Tris[i + 2];
                    if (gone != null && gone[a] && gone[b] && gone[c]) continue;
                    foreach (int q in stackalloc[] { a, b, c })
                    {
                        if (map[q] < 0)
                        {
                            map[q] = _n++; _pos.Add(pos[q]); var nn = nrm[q]; _nrm.Add(nn);
                            var t = new Vector3(p.Tan[q].X, p.Tan[q].Y, p.Tan[q].Z); t = PeopleData.Unit(t - nn * Vector3.Dot(t, nn)); _tan.Add(new Vector4(t, p.Tan[q].W)); _uv.Add(p.Uv[q] + new Vector2(Shift)); if (p.Hem != null) _sewn.Add(new Vector2(p.Hem[q], p.Seam[q]));
                            var (col, cus) = paint(q); _col.Add(col); _cus.Add(cus);
                            for (int k = 0; k < 4; k++) { _bones.Add(p.Bones[q * 4 + k]); _w.Add(p.Share[q * 4 + k] / 255f); }
                        }
                        _tris.Add(map[q]);
                    }
                }
                _pieces.Add((p, map));
            }

            /// <summary>What each expression does to the piece added last. own = its own moves (teeth), else it follows the skin.</summary>
            public void Express(PeopleData d, PeopleSex sex, PeoplePiece p, short[] own)
            {
                var map = _pieces[^1].map;
                for (int e = 0; e < sex.Expressions.Length; e++)
                {
                    var by = Bench.Take<Vector3>(p.Count);
                    if (own != null) for (int i = 0; i < p.Count; i++) by[i] = new Vector3(own[(e * p.Count + i) * 3], own[(e * p.Count + i) * 3 + 1], own[(e * p.Count + i) * 3 + 2]) * 1e-5f;
                    else
                    {
                        var skin = Bench.Take<Vector3>(PeopleData.Body); var (ix, b) = sex.Expressions[e]; for (int i = 0; i < ix.Length; i++) skin[ix[i]] = new Vector3(b[i * 3], b[i * 3 + 1], b[i * 3 + 2]) * 1e-5f;
                        if (!p.Name.EndsWith("eyes")) for (int i = 0; i < p.Count; i++) by[i] = skin[p.Ref[i * 3]] * p.W[i * 3] + skin[p.Ref[i * 3 + 1]] * p.W[i * 3 + 1] + skin[p.Ref[i * 3 + 2]] * p.W[i * 3 + 2];
                        Bench.Back(skin);
                    }
                    (_expr[e] ??= new List<(int, Vector3[])>()).Add((_pieces.Count - 1, by));
                }
            }

            public Part Done()
            {
                var p = _p; p.Pos = _pos.ToArray(); p.Nrm = _nrm.ToArray(); p.Tan = _tan.ToArray(); p.Uv = _uv.ToArray(); p.Sewn = _n > 0 && _sewn.Count == _n ? _sewn.ToArray() : null; p.Color = _col.ToArray(); p.Custom = _cus.ToArray(); p.Bones = _bones.ToArray(); p.Weights = _w.ToArray(); p.Tris = _tris.ToArray();
                _pos.Clear(); _nrm.Clear(); _tan.Clear(); _uv.Clear(); _sewn.Clear(); _col.Clear(); _cus.Clear(); _bones.Clear(); _tris.Clear(); _w.Clear();
                int most = 0; foreach (var (q, _) in _pieces) most = Math.Max(most, q.Lods.Length);
                for (int l = 0; l < Math.Min(most, 6); l++)
                {
                    var t = _l.Lod; t.Clear(); float size = 0f;
                    foreach (var (q, map) in _pieces)
                    {
                        var src = q.Lods.Length == 0 ? q.Tris : q.Lods[Math.Min(l, q.Lods.Length - 1)].tris; if (q.Lods.Length > 0) size = MathF.Max(size, q.Lods[Math.Min(l, q.Lods.Length - 1)].size);
                        for (int i = 0; i + 2 < src.Length; i += 3) { int a = map[src[i]], b = map[src[i + 1]], c = map[src[i + 2]]; if (a >= 0 && b >= 0 && c >= 0) { t.Add(a); t.Add(b); t.Add(c); } }
                    }
                    if (t.Count >= 36 && t.Count < (p.Lods.Count > 0 ? p.Lods[^1].tris.Length : p.Tris.Length)) p.Lods.Add((MathF.Max(size, p.Lods.Count > 0 ? p.Lods[^1].size * 1.05f : 0.0005f), t.ToArray()));
                }
                if (_expr[0] != null)
                {
                    int n = 0; while (n < _expr.Length && _expr[n] != null) n++;
                    p.Expr = new Vector3[n][];
                    for (int e = 0; e < n; e++) { var o = p.Expr[e] = Bench.Take<Vector3>(_n); foreach (var (at, by) in _expr[e]) { var (piece, map) = _pieces[at]; for (int i = 0; i < piece.Count; i++) if (map[i] >= 0) o[map[i]] = by[i]; Bench.Back(by); } }
                    if (p.Kind == "skin")
                    {
                        // which points are one point of the skin (cut apart along seams of the picture)
                        var (q, map) = _pieces[0]; var one = new int[_n]; for (int i = 0; i < q.Count; i++) if (map[i] >= 0) one[map[i]] = q.Ref[i * 3];
                        p.ExprNrm = new Vector3[n][];
                        System.Threading.Tasks.Parallel.For(0, n, e =>
                        {
                            var v = Bench.Take<Vector3>(_n); for (int i = 0; i < _n; i++) v[i] = p.Pos[i] + p.Expr[e][i];
                            var a = Bench.Take<Vector3>(PeopleData.Body); var b = Bench.Take<Vector3>(PeopleData.Body);
                            for (int i = 0; i + 2 < p.Tris.Length; i += 3)
                            {
                                int x = p.Tris[i], y = p.Tris[i + 1], z = p.Tris[i + 2]; var m0 = Vector3.Cross(p.Pos[y] - p.Pos[x], p.Pos[z] - p.Pos[x]); var m1 = Vector3.Cross(v[y] - v[x], v[z] - v[x]);
                                a[one[x]] += m0; a[one[y]] += m0; a[one[z]] += m0; b[one[x]] += m1; b[one[y]] += m1; b[one[z]] += m1;
                            }
                            var o = p.ExprNrm[e] = Bench.Take<Vector3>(_n);
                            for (int i = 0; i < _n; i++) o[i] = PeopleData.Unit(p.Nrm[i] + PeopleData.Unit(b[one[i]]) - PeopleData.Unit(a[one[i]]));
                            Bench.Back(v); Bench.Back(a); Bench.Back(b);
                        });
                    }
                }
                _spare.Add(_l);  // (done with: this Joiner is not used again)
                return p;
            }
        }
    }
}
