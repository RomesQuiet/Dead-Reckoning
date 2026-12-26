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
        public Vector3[] Pos, Nrm; public Vector4[] Tan; public Vector2[] Uv; public uint[] Color, Custom; public int[] Bones; public float[] Weights; public int[] Tris;
        public List<(float size, int[] tris)> Lods = new List<(float, int[])>();
        public Vector3[][] Expr;              // per expression, how far each point moves (null = none)
        public Vector3[][] ExprNrm;           // and which way its surface then points (skin only)
    }

    public sealed class Made
    {
        public readonly List<Part> Head = new List<Part>(), Body = new List<Part>();
        public Vector3[] Joints;
        public float Lift, Height;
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
                cloth.Add(p, pos, press != null || changed ? Smooth(p, pos) : p.Nrm, gone, (i) =>
                {
                    int slot = p.Slot != null ? p.Slot[i] : 0; uint dye = slot == 1 ? w.Dye1 : slot == 0 ? w.Dye0 : slot == 2 ? LEATHER : slot == 3 ? BRASS : BONE;
                    int fabric = slot == 1 ? w.Cloth1 : slot == 0 ? w.Cloth0 : slot == 2 ? 4 : slot == 3 ? 200 : 201;  // 200 metal, 201 bone or wood
                    return (dye | 0xFF000000u, (uint)(p.Fold & 255) | (uint)(fabric & 255) << 8 | (uint)Math.Clamp((int)(p.Metres * 60f), 1, 255) << 16 | (uint)(slot | (slot == 0 ? w.Pattern << 3 : 0)) << 24);
                });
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
                if (name.StartsWith("hair_") && hat != null) gone = UnderHat(p, pos, v, dir, hat, hatGap, joints[Array.IndexOf(d.Bones, "Head")]);
                j.Add(p, pos, changed ? Smooth(p, pos) : p.Nrm, gone, p.Slot == null ? (i) => (0xFFFFFFFFu, custom) : (i) => (0x00FFFFFFu | (uint)p.Slot[i] << 24, custom));  // (alpha = how long the fur is there)
                if (express) j.Express(d, sex, p, p.Expr);
            }
            Put(fringe, "lashes", 10u | (look.Female ? 1u : 0u) << 8, true);
            int brow = int.TryParse(look.Brow.Replace("brow_", ""), out int bi) ? Math.Clamp(bi, 0, 12) : 1; if (brow > 0) Put(fringe, "brow_" + brow, 10u | (uint)(brow + 3) << 8, true);
            if (look.Beard != "" && look.Beard != "none") Put(strands, look.Beard, 11u | 255u << 8, true);
            for (int i = 0; i < 3; i++) Put(wet, HEAD_WET[i], (uint)i, true);
            if (strands.Any) made.Head.Add(strands.Done()); made.Head.Add(wet.Done()); made.Head.Add(fringe.Done());
            var hair = new Joiner("strand");
            int style = Array.IndexOf(HAIRS, look.Hair); if (style >= 0) Put(hair, "hair_" + look.Hair, (uint)style | 255u << 8, false);
            if (look.Queue) Put(hair, "queue", 11u | 255u << 8, false);
            if (cloth.Any) made.Body.Add(cloth.Done());
            if (hair.Any) made.Body.Add(hair.Done());
            return made;
        }

        public static readonly string[] HAIRS = { "short01", "short02", "short03", "short04", "ponytail01", "long01", "bob01", "bob02", "braid01", "afro01" };  // = HAIR in bake_textures.py
        const uint LEATHER = 0x18284au, BRASS = 0x4a8fc0u, BONE = 0x8fb0c8u;  // 0xBBGGRR

        /// <summary>A piece's points, moved along with the three body points under each.</summary>
        static Vector3[] Follow(PeoplePiece p, Vector3[] move, bool changed)
        {
            var q = (Vector3[])p.Pos.Clone(); if (!changed) return q;
            for (int i = 0; i < q.Length; i++) q[i] += move[p.Ref[i * 3]] * p.W[i * 3] + move[p.Ref[i * 3 + 1]] * p.W[i * 3 + 1] + move[p.Ref[i * 3 + 2]] * p.W[i * 3 + 2];
            return q;
        }

        static Vector3[] Smooth(PeoplePiece p, Vector3[] pos)
        {
            var acc = new Vector3[p.Welds]; var t = p.Tris;
            for (int i = 0; i + 2 < t.Length; i += 3) { var q = Vector3.Cross(pos[t[i + 1]] - pos[t[i]], pos[t[i + 2]] - pos[t[i]]); acc[p.Weld[t[i]]] += q; acc[p.Weld[t[i + 1]]] += q; acc[p.Weld[t[i + 2]]] += q; }
            var n = new Vector3[pos.Length];
            for (int i = 0; i < n.Length; i++) { var q = acc[p.Weld[i]]; float l = q.Length(); n[i] = l > 1e-12f ? q / l : p.Nrm[i]; if (p.Kind == "strand" && Vector3.Dot(n[i], p.Nrm[i]) < 0.5f) n[i] = p.Nrm[i]; }
            return n;
        }

        /// <summary>Hair under a hat: gone where the crown is, tucked in just below the rim.</summary>
        static bool[] UnderHat(PeoplePiece p, Vector3[] pos, Vector3[] v, Vector3[] dir, float[] hat, float gap, Vector3 head)
        {
            var gone = new bool[p.Count];
            for (int i = 0; i < p.Count; i++)
            {
                float up = pos[i].Y - (hat[0] + (pos[i].Z - head.Z) * hat[1]);
                gone[i] = up > 0.014f; if (up < -0.045f) continue;
                int r = p.Ref[i * 3]; var n = dir[r]; float off = Vector3.Dot(pos[i] - v[r], n), most = MathF.Max(gap - 0.002f, 0.003f), k = Math.Clamp((up + 0.045f) / 0.035f, 0f, 1f);
                if (off > most) pos[i] -= n * ((off - most) * k);
            }
            return gone;
        }

        /// <summary>Puts pieces together into one surface.</summary>
        sealed class Joiner
        {
            readonly Part _p; int _n;
            readonly List<Vector3> _pos = new(), _nrm = new(); readonly List<Vector4> _tan = new(); readonly List<Vector2> _uv = new(); readonly List<uint> _col = new(), _cus = new(); readonly List<int> _bones = new(), _tris = new(); readonly List<float> _w = new();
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
                            var t = new Vector3(p.Tan[q].X, p.Tan[q].Y, p.Tan[q].Z); t = PeopleData.Unit(t - nn * Vector3.Dot(t, nn)); _tan.Add(new Vector4(t, p.Tan[q].W)); _uv.Add(p.Uv[q] + new Vector2(Shift));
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
                    var by = new Vector3[p.Count];
                    if (own != null) for (int i = 0; i < p.Count; i++) by[i] = new Vector3(own[(e * p.Count + i) * 3], own[(e * p.Count + i) * 3 + 1], own[(e * p.Count + i) * 3 + 2]) * 1e-5f;
                    else
                    {
                        var skin = new Vector3[PeopleData.Body]; var (ix, b) = sex.Expressions[e]; for (int i = 0; i < ix.Length; i++) skin[ix[i]] = new Vector3(b[i * 3], b[i * 3 + 1], b[i * 3 + 2]) * 1e-5f;
                        if (!p.Name.EndsWith("eyes")) for (int i = 0; i < p.Count; i++) by[i] = skin[p.Ref[i * 3]] * p.W[i * 3] + skin[p.Ref[i * 3 + 1]] * p.W[i * 3 + 1] + skin[p.Ref[i * 3 + 2]] * p.W[i * 3 + 2];
                    }
                    (_expr[e] ??= new List<(int, Vector3[])>()).Add((_pieces.Count - 1, by));
                }
            }

            public Part Done()
            {
                var p = _p; p.Pos = _pos.ToArray(); p.Nrm = _nrm.ToArray(); p.Tan = _tan.ToArray(); p.Uv = _uv.ToArray(); p.Color = _col.ToArray(); p.Custom = _cus.ToArray(); p.Bones = _bones.ToArray(); p.Weights = _w.ToArray(); p.Tris = _tris.ToArray();
                int most = 0; foreach (var (q, _) in _pieces) most = Math.Max(most, q.Lods.Length);
                for (int l = 0; l < Math.Min(most, 6); l++)
                {
                    var t = new List<int>(); float size = 0f;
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
                    for (int e = 0; e < n; e++) { var o = p.Expr[e] = new Vector3[_n]; foreach (var (at, by) in _expr[e]) { var map = _pieces[at].map; for (int i = 0; i < by.Length; i++) if (map[i] >= 0) o[map[i]] = by[i]; } }
                    if (p.Kind == "skin")
                    {
                        // which points are one point of the skin (cut apart along seams of the picture)
                        var (q, map) = _pieces[0]; var one = new int[_n]; for (int i = 0; i < q.Count; i++) if (map[i] >= 0) one[map[i]] = q.Ref[i * 3];
                        p.ExprNrm = new Vector3[n][];
                        System.Threading.Tasks.Parallel.For(0, n, e =>
                        {
                            var v = new Vector3[_n]; for (int i = 0; i < _n; i++) v[i] = p.Pos[i] + p.Expr[e][i];
                            var a = new Vector3[PeopleData.Body]; var b = new Vector3[PeopleData.Body];
                            for (int i = 0; i + 2 < p.Tris.Length; i += 3)
                            {
                                int x = p.Tris[i], y = p.Tris[i + 1], z = p.Tris[i + 2]; var m0 = Vector3.Cross(p.Pos[y] - p.Pos[x], p.Pos[z] - p.Pos[x]); var m1 = Vector3.Cross(v[y] - v[x], v[z] - v[x]);
                                a[one[x]] += m0; a[one[y]] += m0; a[one[z]] += m0; b[one[x]] += m1; b[one[y]] += m1; b[one[z]] += m1;
                            }
                            var o = p.ExprNrm[e] = new Vector3[_n];
                            for (int i = 0; i < _n; i++) o[i] = PeopleData.Unit(p.Nrm[i] + PeopleData.Unit(b[one[i]]) - PeopleData.Unit(a[one[i]]));
                        });
                    }
                }
                return p;
            }
        }
    }
}
