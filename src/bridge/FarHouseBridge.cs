// A house in one piece for the distance (src/view/far_house.gd): all its outside parts joined into one mesh, each point
// carrying its own colour, picture and place on that picture, so one material draws every house in every town.
// Pure number work on the arrays the parts were made from; runs on worker threads.
using Godot;
using System;
using System.Collections.Generic;

public partial class FarHouseBridge : RefCounted
{
    readonly List<Vector3> _v = new(), _n = new(); readonly List<Vector2> _uv = new(); readonly List<Color> _c = new(); readonly List<float> _k = new();

    /// <summary>One part. `how`: [layer, span, tint_amount, squash, roofing, lying, metal, uv unit x, y].</summary>
    public void Add(Vector3[] v, Vector3[] n, Vector2[] uv, int[] index, Transform3D xf, Color tint, float[] how)
    {
        var turn = xf.Basis.Orthonormalized();
        int count = index.Length > 0 ? index.Length : v.Length;
        for (int t = 0; t + 2 < count; t += 3)
        {
            int a = index.Length > 0 ? index[t] : t, b = index.Length > 0 ? index[t + 1] : t + 1, c = index.Length > 0 ? index[t + 2] : t + 2;
            Vector3 pa = xf * v[a], pb = xf * v[b], pc = xf * v[c];
            var g = (pc - pa).Cross(pb - pa); if (g.LengthSquared() < 1e-9f) continue; g = g.Normalized();
            foreach (var (i, p) in new[] { (a, pa), (b, pb), (c, pc) })
            {
                _v.Add(p); _n.Add(turn * n[i]);
                _uv.Add(how[7] > 0f && uv.Length > 0 ? new Vector2(uv[i].X * how[7], uv[i].Y * how[8]) : Lay(p, g, turn, how));
                _c.Add(tint); _k.Add(how[0]); _k.Add(how[2]); _k.Add(how[6]); _k.Add(0f);
            }
        }
    }

    // As prop.gdshader lays a picture on a face: level on walls, down the slope on roofs, along the piece on floors.
    static Vector2 Lay(Vector3 p, Vector3 g, Basis turn, float[] how)
    {
        Vector2 uv; float up = MathF.Abs(g.Y); bool slope = how[4] > 0.5f && up > 0.15f && up < 0.97f;
        if (!slope && up < 0.7f) { var h = new Vector2(g.X, g.Z).Normalized(); uv = new Vector2(p.Dot(new Vector3(-h.Y, 0, h.X)), -p.Y); }
        else if (slope) { var d = new Vector2(g.X, g.Z).Normalized(); uv = new Vector2(p.Dot(new Vector3(-d.Y, 0, d.X)), new Vector2(p.X, p.Z).Dot(d) / MathF.Max(up, 0.25f)); }
        else { var own = turn.Transposed() * p; uv = new Vector2(own.X, own.Z); }
        uv /= MathF.Max(how[1], 0.01f); uv.Y *= how[3];
        return how[5] > 0.5f ? new Vector2(uv.Y, uv.X) : uv;
    }

    /// <summary>For the test: lighter copies made, and for the lightest the share of its triangles and of the house's outside kept.</summary>
    public int Levels; public float TrianglesKept = 1f, AreaKept = 1f;

    /// <summary>The house without its trimmings thinner than `limit` metres (bars, sills, mouldings, battens): whole closed pieces go
    /// or stay. (2026-12-27: Godot's own simplifier took whole walls out of it, and from afar you looked into black houses.)</summary>
    static int[] Without(List<Vector3> v, int[] index, float limit)
    {
        var at = new Dictionary<(int, int, int), int>(v.Count); var root = new List<int>(v.Count); var lo = new List<Vector3>(); var hi = new List<Vector3>(); var own = new int[v.Count];
        int Find(int i) { while (root[i] != i) { root[i] = root[root[i]]; i = root[i]; } return i; }
        for (int i = 0; i < v.Count; i++)
        {
            var key = ((int)MathF.Round(v[i].X * 500f), (int)MathF.Round(v[i].Y * 500f), (int)MathF.Round(v[i].Z * 500f));
            if (!at.TryGetValue(key, out int id)) { at[key] = id = root.Count; root.Add(id); }
            own[i] = id;
        }
        for (int t = 0; t + 2 < index.Length; t += 3) { int a = Find(own[index[t]]); root[Find(own[index[t + 1]])] = a; root[Find(own[index[t + 2]])] = a; }
        for (int i = 0; i < root.Count; i++) { lo.Add(new Vector3(1e9f, 1e9f, 1e9f)); hi.Add(-lo[i]); }
        for (int i = 0; i < v.Count; i++) { int r = Find(own[i]); lo[r] = lo[r].Min(v[i]); hi[r] = hi[r].Max(v[i]); }
        var keep = new List<int>(index.Length);
        for (int t = 0; t + 2 < index.Length; t += 3)
        {
            int r = Find(own[index[t]]); var s = hi[r] - lo[r]; float least = MathF.Min(s.X, MathF.Min(s.Y, s.Z)), most = MathF.Max(s.X, MathF.Max(s.Y, s.Z)), middle = s.X + s.Y + s.Z - least - most;
            if (least > 0.005f && middle < limit) continue;  // (a flat piece is a wall, a pane, a slope of the roof: it stays, however narrow)
            keep.Add(index[t]); keep.Add(index[t + 1]); keep.Add(index[t + 2]);
        }
        return keep.ToArray();
    }

    static float Area(List<Vector3> v, int[] ix) { float sum = 0f; for (int t = 0; t + 2 < ix.Length; t += 3) sum += (v[ix[t + 1]] - v[ix[t]]).Cross(v[ix[t + 2]] - v[ix[t]]).Length() * 0.5f; return sum; }

    public int Triangles() => _v.Count / 3;

    /// <summary>The mesh, with lighter copies for further away.</summary>
    public ArrayMesh Done()
    {
        var where = new Dictionary<(Vector3, Vector3, Vector2, Color, float), int>(_v.Count);
        var v = new List<Vector3>(); var n = new List<Vector3>(); var uv = new List<Vector2>(); var c = new List<Color>(); var k = new List<byte>(); var index = new int[_v.Count];
        for (int i = 0; i < _v.Count; i++)
        {
            var key = (_v[i], _n[i], _uv[i], _c[i], _k[i * 4]);
            if (!where.TryGetValue(key, out int at)) { where[key] = at = v.Count; v.Add(_v[i]); n.Add(_n[i]); uv.Add(_uv[i]); c.Add(_c[i]); k.Add((byte)(_k[i * 4] + 2f)); k.Add((byte)Math.Clamp(_k[i * 4 + 1] * 127f, 0f, 255f)); k.Add((byte)Math.Clamp(_k[i * 4 + 2] * 127f, 0f, 255f)); k.Add(0); }
            index[i] = at;
        }
        using var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
        a[(int)Mesh.ArrayType.Vertex] = v.ToArray(); a[(int)Mesh.ArrayType.Normal] = n.ToArray(); a[(int)Mesh.ArrayType.TexUV] = uv.ToArray(); a[(int)Mesh.ArrayType.Color] = c.ToArray();
        a[(int)Mesh.ArrayType.Custom0] = k.ToArray(); a[(int)Mesh.ArrayType.Index] = index;
        using var lods = new Godot.Collections.Dictionary(); int last = index.Length; Levels = 0;
        foreach (float limit in new[] { 0.13f, 0.32f })
        {
            var less = Without(v, index, limit); if (less.Length > last * 0.8f || less.Length < 3) continue;
            lods[limit * 0.5f] = less; last = less.Length; Levels++; TrianglesKept = less.Length / (float)index.Length; AreaKept = Area(v, less) / MathF.Max(Area(v, index), 0.01f);
        }
        using var im = new ImporterMesh();
        im.AddSurface(Mesh.PrimitiveType.Triangles, a, null, lods, null, "", ((ulong)Mesh.ArrayCustomFormat.Rgba8Unorm << (int)Mesh.ArrayFormat.FormatCustom0Shift));
        _v.Clear(); _n.Clear(); _uv.Clear(); _c.Clear(); _k.Clear();
        return im.GetMesh();
    }

    // ---- the same house near you: its parts joined floor by floor, nothing left out (prop_many.gdshader, 2026-12-28)

    readonly List<Vector3> _nv = new(), _nn = new(); readonly List<Vector2> _nuv = new(); readonly List<Color> _nc = new(); readonly List<float> _nm = new(); readonly List<int> _ni = new();

    /// <summary>One part, moved by `middle` (never turned). `kind`: its row in the shader's table. The order of the corners stays: the shader reads
    /// the face's direction from the first of them.</summary>
    public void Near(Vector3[] v, Vector3[] n, Vector2[] uv, int[] index, Vector3 middle, Color tint, int kind)
    {
        int first = _nv.Count, count = index.Length > 0 ? index.Length : v.Length;
        // (a quarter of a step more: whether the engine cuts or rounds to bytes, the byte is the one meant)
        static float Byte(float x) => (MathF.Round(x * 255f) + 0.25f) / 255f;
        var c = new Color(Byte(tint.R), Byte(tint.G), Byte(tint.B), (kind + 0.25f) / 255f);
        void Put(int i) { _nv.Add(v[i] + middle); _nn.Add(n[i]); _nuv.Add(uv.Length > 0 ? uv[i] : Vector2.Zero); _nc.Add(c); _nm.Add(middle.X); _nm.Add(middle.Y); _nm.Add(middle.Z); }
        if (index.Length > 0)
        {
            for (int i = 0; i < v.Length; i++) Put(i);
            foreach (int i in index) _ni.Add(first + i);
            return;
        }
        for (int i = 0; i < count; i++)
        {
            int same = -1; var p = v[i] + middle; var u = uv.Length > 0 ? uv[i] : Vector2.Zero;
            for (int k = _nv.Count - 1; k >= first && k >= _nv.Count - 6 && same < 0; k--) if (_nv[k] == p && _nn[k] == n[i] && _nuv[k] == u) same = k;  // (the second triangle of a square)
            if (same < 0) { same = _nv.Count; Put(i); }
            _ni.Add(same);
        }
    }

    /// <summary>What was added since the last time as one mesh (null = nothing).</summary>
    public ArrayMesh NearMesh()
    {
        if (_ni.Count == 0) return null;
        using var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
        a[(int)Mesh.ArrayType.Vertex] = _nv.ToArray(); a[(int)Mesh.ArrayType.Normal] = _nn.ToArray(); a[(int)Mesh.ArrayType.TexUV] = _nuv.ToArray(); a[(int)Mesh.ArrayType.Color] = _nc.ToArray();
        a[(int)Mesh.ArrayType.Custom0] = _nm.ToArray(); a[(int)Mesh.ArrayType.Index] = _ni.ToArray();
        var m = new ArrayMesh();
        m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a, null, null, (Mesh.ArrayFormat)((ulong)Mesh.ArrayCustomFormat.RgbFloat << (int)Mesh.ArrayFormat.FormatCustom0Shift));
        _nv.Clear(); _nn.Clear(); _nuv.Clear(); _nc.Clear(); _nm.Clear(); _ni.Clear();
        return m;
    }
}
