// A person on screen: skeleton, face, clothes and motion. Thin: how they look is Sim.Tailor (csharp/Sim/People.cs), how
// they move is Sim.Body (Motion.cs); this makes the Godot meshes on worker threads and hands poses to the skeleton.
// PeopleStage runs everybody's motion once a frame in one go (several at a time), less often the further away they are.
// The person faces +Z in their own node; src/view/rig.gd wraps this for the game's scripts.

using Godot;
using System;
using System.Buffers;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using N = System.Numerics;

public partial class PersonBridge : Node3D
{
    // ------------------------------------------------------------------ shared: the files and the materials
    static Sim.PeopleData _data; static Sim.MotionLibrary _motion; static Task _loading; static readonly object _lock = new object();
    static Material _skinM, _clothM, _hairM, _hairNearM, _wetM, _fringeM;
    static string[] _names; static NodePath _none;
    static readonly bool Headless = DisplayServer.GetName() == "headless";
    static readonly Dictionary<string, Meshes> _cache = new Dictionary<string, Meshes>(); static readonly LinkedList<string> _recent = new LinkedList<string>();
    const int CACHE = 56;

    /// <summary>BodyLite, Far: for people further off (Lite). Used: the bones something hangs on.</summary>
    sealed class Meshes { public ArrayMesh Face, Body, BodyLite, Far; public Sim.Made Made; public Vector3[] Joints; public Skin Skin; public bool[] Used; }

    /// <summary>Reads the two files (once, on a worker thread). The rest waits for it.</summary>
    public static void Load()
    {
        lock (_lock)
        {
            if (_loading != null) return;
            var people = FileAccess.GetFileAsBytes("res://assets/people/people.bin"); var motion = FileAccess.GetFileAsBytes("res://assets/people/motion.bin");
            var folds = new Dictionary<string, int>(); var j = Json.ParseString(FileAccess.GetFileAsString("res://assets/textures/people/people_textures.json")).AsGodotDictionary();
            int i = 0; if (j.ContainsKey("folds")) foreach (var f in j["folds"].AsGodotArray()) folds[f.AsString()] = i++;
            _loading = Task.Run(() => { _motion = new Sim.MotionLibrary(motion); _data = new Sim.PeopleData(people, folds); });
        }
    }

    static void Ready_()
    {
        Load(); _loading.Wait();
        if (_names != null) return;
        _names = _data.Bones;
        if (Headless) return;
        Texture T(string n) => GD.Load<Texture>("res://assets/textures/people/" + n);
        ShaderMaterial M(string s, params (string, Variant)[] p) { var m = new ShaderMaterial { Shader = GD.Load<Shader>("res://src/view/people/" + s + ".gdshader") }; foreach (var (k, v) in p) m.SetShaderParameter(k, v); return m; }
        var info = Json.ParseString(FileAccess.GetFileAsString("res://assets/textures/people/people_textures.json")).AsGodotDictionary();
        var metres = new float[16]; int i = 0; foreach (var x in info["fabric_metres"].AsGodotArray()) metres[i++] = x.AsSingle(); for (; i < 16; i++) metres[i] = 0.2f;
        _skinM = M("skin", ("heads", T("skin_head.webp")), ("bodies", T("skin_body.webp")), ("pores", T("pores.png")));
        _clothM = M("cloth", ("folds", T("folds.webp")), ("fabric", T("fabric.webp")), ("fabric_metres", metres));
        _hairM = M("hair", ("strands", T("hair.webp")));
        _hairNearM = M("hair", ("strands", T("hair.webp")), ("cut", 0.55f)); _hairNearM.NextPass = M("hair_soft", ("strands", T("hair.webp")), ("cut", 0.55f));  // (near you the thin edges of the hairs are drawn too, fading)
        _fringeM = M("fringe", ("strands", T("hair.webp"))); _wetM = M("wet", ("picture", T("wet.png")));
    }

    /// <summary>Every piece there is ("m_coat", "f_braid01"...).</summary>
    public static string[] Pieces() { Ready_(); var l = new List<string>(_data.Pieces.Keys); return l.ToArray(); }
    public static Material[] SharedMaterials() { Ready_(); return Headless ? Array.Empty<Material>() : new[] { _skinM, _clothM, _hairM, _hairNearM, _hairNearM.NextPass, _wetM, _fringeM }; }

    // ------------------------------------------------------------------ one person
    Skeleton3D _skel; MeshInstance3D _face, _body; Sim.Body _anim; Meshes _worn; string _key = "", _makingKey = ""; Sim.Look _look; Task<Meshes> _making; bool _queued;
    bool _female, _animFemale; int _seed; float _yawHere; readonly float[] _shownFace = new float[10]; Node3D _handR, _handL; BoneAttachment3D _holdR, _holdL;
    internal float Due; internal double Far = 0; internal bool Dirty = true; float _range; bool _shadow = true; Material _overlay; int _tick; bool _grounded = true;
    /// <summary>Not drawn and not moved (frozen far away).</summary>
    public bool Asleep;
    /// <summary>Goes on moving while the world is paused (you are talking to them).</summary>
    public bool Always;
    public bool OnGround { get => _grounded; set => _grounded = value; }

    /// <summary>look: see src/view/people/looks.gd. The body and its motion are there at once; the meshes follow in a moment.</summary>
    public void Dress(Godot.Collections.Dictionary look)
    {
        Ready_();
        _look = Read(look); _female = _look.Female; _seed = look.TryGetValue("seed", out var sd) ? sd.AsInt32() : 0;
        string key = Json.Stringify(look.TryGetValue("shape", out var sh) ? sh : look);
        if (_skel == null) Skeleton();
        Tones(look);
        Scale = Vector3.One * (look.TryGetValue("tall", out var tall) ? tall.AsSingle() : 1f);
        if (key == _key) return;
        _key = key;
        if (Headless) { Wear(new Meshes { Made = null, Joints = Joints(_data.Sexes[_female ? 1 : 0].Joints) }); return; }
        if (_cache.TryGetValue(key, out var ready)) { Touch(key); Wear(ready); return; }
        _queued = true; PeopleStage.Ask(this);
    }

    /// <summary>Waits for the meshes (the character screen, photographs).</summary>
    public void Finish() { if (_queued) { _queued = false; _makingKey = _key; _making = Task.Run(MakeNow(_look)); } if (_making != null) { _making.Wait(); Take(); } }
    public bool Dressed => _worn != null && _worn.Face != null || Headless;

    internal bool Queued => _queued;
    internal void Begin() { _queued = false; _makingKey = _key; _making = Task.Run(MakeNow(_look)); }
    internal bool Making => _making != null;
    internal bool Take()
    {
        if (_making == null || !_making.IsCompleted) return false;
        var t = _making; _making = null;
        if (t.IsFaulted) { GD.PushError("person: " + t.Exception?.GetBaseException()); return true; }
        if (!_cache.ContainsKey(_makingKey)) { _cache[_makingKey] = t.Result; Touch(_makingKey); while (_recent.Count > CACHE) { var old = _recent.Last.Value; _recent.RemoveLast(); _cache.Remove(old); } }
        Wear(t.Result); return true;
    }
    static void Touch(string k) { _recent.Remove(k); _recent.AddFirst(k); }

    static Vector3[] Joints(N.Vector3[] a) { var o = new Vector3[a.Length]; for (int i = 0; i < a.Length; i++) o[i] = new Vector3(a[i].X, a[i].Y, a[i].Z); return o; }

    static Func<Meshes> MakeNow(Sim.Look look) => () =>
    {
        var made = Sim.Tailor.Make(_data, look); var m = new Meshes { Made = made, Joints = Joints(made.Joints) };
        m.Face = Mesh_(made.Head, true); m.Body = Mesh_(made.Body, false);
        var lite = made.Body.ConvertAll(p => Lite(p, 1f)); m.BodyLite = Mesh_(lite, false, true);
        foreach (var p in made.Head) if (p.Kind != "fringe") lite.Add(Lite(p, FACE_BIAS / BODY_BIAS));  // (lashes and brows have faded to nothing there)
        m.Far = Mesh_(lite, false, true); m.Used = Used(made);
        foreach (var l in new[] { made.Head, made.Body }) foreach (var p in l) p.LetGo();
        made.Head.Clear(); made.Body.Clear(); return m;  // (the graphics card has it now: some 4 MB a person)
    };

    const float LITE = 0.03f;  // how coarse (metres) the light copies begin
    const float FACE_BIAS = 3.0f, BODY_BIAS = 2.2f;
    /// <summary>The same triangles from the first coarse list on, without the points only the finer ones use: the graphics card
    /// moves every point of a mesh with the bones, whichever list is drawn, and past some 11 m four in five were never seen.
    /// bias: for a part of the face that is drawn with the body.</summary>
    static Sim.Part Lite(Sim.Part p, float bias)
    {
        int k = -1; for (int i = 0; i < p.Lods.Count; i++) if (p.Lods[i].size * bias <= LITE) k = i;
        var map = new int[p.Pos.Length]; Array.Fill(map, -1); var kept = new List<int>();
        void See(int[] t) { foreach (int v in t) if (map[v] < 0) { map[v] = kept.Count; kept.Add(v); } }
        var first = k < 0 ? p.Tris : p.Lods[k].tris; See(first); for (int i = k + 1; i < p.Lods.Count; i++) See(p.Lods[i].tris);
        T[] Some<T>(T[] a, int w) { if (a == null) return null; var o = new T[kept.Count * w]; for (int i = 0; i < kept.Count; i++) Array.Copy(a, kept[i] * w, o, i * w, w); return o; }
        int[] Renamed(int[] t) { var o = new int[t.Length]; for (int i = 0; i < t.Length; i++) o[i] = map[t[i]]; return o; }
        var q = new Sim.Part { Kind = p.Kind, Pos = Some(p.Pos, 1), Nrm = Some(p.Nrm, 1), Tan = Some(p.Tan, 1), Uv = Some(p.Uv, 1), Sewn = Some(p.Sewn, 1), Color = Some(p.Color, 1), Custom = Some(p.Custom, 1), Bones = Some(p.Bones, 4), Weights = Some(p.Weights, 4), Tris = Renamed(first) };
        for (int i = k + 1; i < p.Lods.Count; i++) q.Lods.Add((p.Lods[i].size * bias, Renamed(p.Lods[i].tris)));
        return q;
    }

    /// <summary>The bones that carry any of it, and those the game asks for (hands, head, feet), with all that hold them up.</summary>
    static bool[] Used(Sim.Made made)
    {
        var used = new bool[_data.Bones.Length];
        foreach (var l in new[] { made.Head, made.Body }) foreach (var p in l) for (int i = 0; i < p.Bones.Length; i++) if (p.Weights[i] > 0f) used[p.Bones[i]] = true;
        foreach (var b in new[] { "hand_l", "hand_r", "Head", "ball_l", "ball_r" }) { int i = Array.IndexOf(_data.Bones, b); if (i >= 0) used[i] = true; }
        for (int b = 0; b < used.Length; b++) if (used[b]) for (int i = _data.Parents[b]; i >= 0; i = _data.Parents[i]) used[i] = true;
        return used;
    }

    // Lists go over to the engine as they lie in memory (the same floats in the same order), and what is made on the way is
    // borrowed and given back: copies of everything were most of what .NET had to stop the game for to clear away.
    static Variant Vec(N.Vector3[] a, int n = -1) => Variant.CreateFrom(MemoryMarshal.Cast<N.Vector3, Vector3>(n < 0 ? a.AsSpan() : a.AsSpan(0, n)));
    static Variant Vec(N.Vector2[] a) => Variant.CreateFrom(MemoryMarshal.Cast<N.Vector2, Vector2>(a.AsSpan()));
    static Variant Turned(int[] t)  // (Godot's front faces run clockwise)
    {
        int n = t.Length / 3 * 3; var o = ArrayPool<int>.Shared.Rent(n); for (int i = 0; i < n; i += 3) { o[i] = t[i]; o[i + 1] = t[i + 2]; o[i + 2] = t[i + 1]; }
        var v = Variant.CreateFrom(o.AsSpan(0, n)); ArrayPool<int>.Shared.Return(o); return v;
    }
    static Variant Colors(uint[] a)
    {
        var o = ArrayPool<Color>.Shared.Rent(a.Length); for (int i = 0; i < a.Length; i++) { uint c = a[i]; o[i] = new Color((c & 255) / 255f, (c >> 8 & 255) / 255f, (c >> 16 & 255) / 255f, (c >> 24) / 255f); }
        var v = Variant.CreateFrom(o.AsSpan(0, a.Length)); ArrayPool<Color>.Shared.Return(o); return v;
    }
    static Variant Moved(N.Vector3[] at, N.Vector3[] by)
    {
        var o = ArrayPool<Vector3>.Shared.Rent(at.Length); for (int i = 0; i < at.Length; i++) o[i] = new Vector3(at[i].X, at[i].Y, at[i].Z) + new Vector3(by[i].X, by[i].Y, by[i].Z);
        var v = Variant.CreateFrom(o.AsSpan(0, at.Length)); ArrayPool<Vector3>.Shared.Return(o); return v;
    }
    static void Put(Godot.Collections.Array a, Mesh.ArrayType what, Variant v) { a[(int)what] = v; v.Dispose(); }  // (the array keeps its own hold on it)

    static ArrayMesh Mesh_(List<Sim.Part> parts, bool face, bool far = false)
    {
        var m = new ArrayMesh();
        if (face) { m.BlendShapeMode = Mesh.BlendShapeMode.Normalized; foreach (var e in _data.Expressions) m.AddBlendShape(e); }
        foreach (var p in parts)
        {
            int n = p.Pos.Length; if (n == 0) continue;
            using var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
            using var nrm = Vec(p.Nrm); using var tan = Variant.CreateFrom(MemoryMarshal.Cast<N.Vector4, float>(p.Tan.AsSpan()));
            Put(a, Mesh.ArrayType.Vertex, Vec(p.Pos)); a[(int)Mesh.ArrayType.Normal] = nrm; a[(int)Mesh.ArrayType.Tangent] = tan;
            Put(a, Mesh.ArrayType.TexUV, Vec(p.Uv)); Put(a, Mesh.ArrayType.Color, Colors(p.Color)); Put(a, Mesh.ArrayType.Custom0, Variant.CreateFrom(MemoryMarshal.Cast<uint, byte>(p.Custom.AsSpan())));
            if (p.Sewn != null) Put(a, Mesh.ArrayType.TexUV2, Vec(p.Sewn));
            Put(a, Mesh.ArrayType.Bones, Variant.CreateFrom(p.Bones.AsSpan())); Put(a, Mesh.ArrayType.Weights, Variant.CreateFrom(p.Weights.AsSpan())); Put(a, Mesh.ArrayType.Index, Turned(p.Tris));
            using var lods = new Godot.Collections.Dictionary(); foreach (var (size, t) in p.Lods) { using var o = Turned(t); lods[size] = o; }
            var blend = new Godot.Collections.Array<Godot.Collections.Array>(); using var hold = (Godot.Collections.Array)blend;  // (only the plain array can be let go by hand)
            if (face)
                for (int e = 0; e < p.Expr.Length; e++)
                {
                    using var b = new Godot.Collections.Array(); b.Resize((int)Mesh.ArrayType.Max); Put(b, Mesh.ArrayType.Vertex, Moved(p.Pos, p.Expr[e]));
                    if (p.ExprNrm != null) Put(b, Mesh.ArrayType.Normal, Vec(p.ExprNrm[e], n)); else b[(int)Mesh.ArrayType.Normal] = nrm;
                    b[(int)Mesh.ArrayType.Tangent] = tan; blend.Add(b);
                }
            m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a, blend, lods);
            m.SurfaceSetMaterial(m.GetSurfaceCount() - 1, p.Kind == "skin" ? _skinM : p.Kind == "cloth" ? _clothM : p.Kind == "strand" ? (far ? _hairM : _hairNearM) : p.Kind == "fringe" ? _fringeM : _wetM);
        }
        return m;
    }

    static Sim.Look Read(Godot.Collections.Dictionary d)
    {
        var s = d.TryGetValue("shape", out var sh) ? sh.AsGodotDictionary() : d; var l = new Sim.Look();
        l.Female = s.TryGetValue("female", out var f) && f.AsBool(); if (s.TryGetValue("hair", out var h)) l.Hair = h.AsString(); if (s.TryGetValue("beard", out var b)) l.Beard = b.AsString(); if (s.TryGetValue("brow", out var br)) l.Brow = "brow_" + br.AsInt32(); if (s.TryGetValue("queue", out var q)) l.Queue = q.AsBool();
        if (s.TryGetValue("sliders", out var sl)) foreach (var (k, v) in sl.AsGodotDictionary()) l.Sliders[k.AsString()] = Mathf.Clamp(v.AsSingle(), -1.5f, 1.5f);
        if (s.TryGetValue("wears", out var ws))
            foreach (var w in ws.AsGodotArray())
            {
                var x = w.AsGodotDictionary(); uint C(string k, uint o) => x.TryGetValue(k, out var c) ? Rgb(c.VariantType == Variant.Type.String ? new Color(c.AsString()) : c.AsColor()) : o; int I(string k, int o) => x.TryGetValue(k, out var c) ? c.AsInt32() : o;
                uint d0 = C("dye", 0x8899AAu); l.Wears.Add(new Sim.Worn { Piece = x["piece"].AsString(), Dye0 = d0, Dye1 = C("dye2", d0), Cloth0 = I("cloth", 0), Cloth1 = I("cloth2", I("cloth", 0)), Pattern = Math.Clamp(I("pattern", 0), 0, 7) });
            }
        return l;
    }
    static uint Rgb(Color c) => (uint)Mathf.Clamp((int)(c.R * 255f + 0.5f), 0, 255) | (uint)Mathf.Clamp((int)(c.G * 255f + 0.5f), 0, 255) << 8 | (uint)Mathf.Clamp((int)(c.B * 255f + 0.5f), 0, 255) << 16;

    void Skeleton()
    {
        _skel = new Skeleton3D { Name = "Skeleton" };
        var j = _data.Sexes[_female ? 1 : 0].Joints;
        for (int i = 0; i < _names.Length; i++) { _skel.AddBone(_names[i]); if (_data.Parents[i] >= 0) _skel.SetBoneParent(i, _data.Parents[i]); }
        AddChild(_skel);
        _face = new MeshInstance3D { Name = "Face", CustomAabb = WIDE }; _body = new MeshInstance3D { Name = "Body", CustomAabb = WIDE };
        _face.LodBias = FACE_BIAS; _body.LodBias = BODY_BIAS; _skel.AddChild(_face); _skel.AddChild(_body); _face.Skeleton = new NodePath(".."); _body.Skeleton = new NodePath("..");
        Rest(Joints(j)); Animator(j);
    }

    void Rest(Vector3[] j)
    {
        for (int i = 0; i < j.Length; i++) { int p = _data.Parents[i]; var off = p < 0 ? j[i] : j[i] - j[p]; _skel.SetBoneRest(i, new Transform3D(Basis.Identity, off)); _skel.SetBonePosePosition(i, off); }
    }

    void Animator(N.Vector3[] j)
    {
        if (_anim != null && _animFemale == _female) { _anim.Refit(j); _anim.Lift = _worn?.Made?.Lift ?? 0f; return; }
        var men = _data.Sexes[0].Joints; int th = Array.IndexOf(_names, "thigh_l"), fo = Array.IndexOf(_names, "foot_l"); var old = _anim; _animFemale = _female;
        _anim = new Sim.Body(_motion, _female, _names, _data.Parents, j, men[th].Y - men[fo].Y, _seed) { Lift = _worn?.Made?.Lift ?? 0f };
        if (old != null) { _anim.Facing = old.Facing; _anim.ModelYaw = old.ModelYaw; _anim.Velocity = old.Velocity; }
    }

    void Wear(Meshes m)
    {
        _worn = m; _face.Mesh = m.Face; _body.Mesh = m.Body; _tier = 0; _face.Visible = true;
        if (m.Made != null)
        {
            Rest(m.Joints); Animator(m.Made.Joints);
            if (m.Skin == null) { var s = new Skin(); for (int i = 0; i < m.Joints.Length; i++) s.AddBind(i, new Transform3D(Basis.Identity, -m.Joints[i])); m.Skin = s; }
            _face.Skin = m.Skin; _body.Skin = m.Skin; foreach (var h in new[] { _handR, _handL }) if (h != null) h.Transform = Grip(h == _handR);
            Array.Fill(_shownFace, -1f);
        }
        Show_(); Dirty = true;
        _anim.Step(0.016f); Apply(true);
    }

    static readonly string[] TONES = { "skin", "marks", "hair_tone", "tone", "eye_tone" };
    void Tones(Godot.Collections.Dictionary d)
    {
        foreach (var k in TONES) if (d.TryGetValue(k, out var v)) Tone(k, v);
    }
    /// <summary>One of the person's own colours or states: skin, marks (dirt, wet, flushed/worn, freckles), hair_tone, tone, eye_tone.</summary>
    public void Tone(string name, Variant value) { if (Headless) return; _face.SetInstanceShaderParameter(name, value); _body.SetInstanceShaderParameter(name, value); }

    int _tier;  // which meshes are on: 0 all of it, 1 the light body, 2 the light body and head in one
    /// <summary>From how far off (metres) the engine draws nothing finer of the body than LITE, by its own sum: how big the error
    /// looks against the threshold in pixels. The same triangles are drawn with the light copies, so nothing changes on screen.</summary>
    internal static float LiteFrom(Camera3D cam, Vector2I window, float pixels)
    {
        if (cam == null || pixels <= 0f || cam.Projection != Camera3D.ProjectionType.Perspective) return float.MaxValue;
        return LITE * BODY_BIAS * (cam.KeepAspect == Camera3D.KeepAspectEnum.Height ? window.Y : window.X) / (pixels * 2f * MathF.Tan(Mathf.DegToRad(cam.Fov) * 0.5f));
    }
    internal void Tier(float start)
    {
        if (_worn?.Far == null) return;
        float d = (float)Far, near = (start + 3f) * MathF.Max(Scale.Y, 1f), off = MathF.Max(near, 24.5f);  // (+3: the engine measures to the box round them; 24.5: lashes and brows fade out at 22.4)
        int t = d > off + (_tier == 2 ? 0f : 1.5f) ? 2 : d > near + (_tier > 0 ? 0f : 1.5f) ? 1 : 0;
        if (t == _tier) return;
        bool head = t == 2 || _tier == 2; _tier = t; _body.Mesh = t == 2 ? _worn.Far : t == 1 ? _worn.BodyLite : _worn.Body; _face.Visible = t != 2;
        if (head) foreach (var k in TONES) { var v = _face.GetInstanceShaderParameter(k); if (v.VariantType != Variant.Type.Nil) _body.SetInstanceShaderParameter(k, v); }  // (a mesh without hair may have dropped the hair's colour)
    }

    void Show_()
    {
        foreach (var m in new[] { _face, _body }) { m.CastShadow = _shadow ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off; m.VisibilityRangeEnd = _range; m.MaterialOverlay = _overlay; }
    }
    public void Shadows(bool on) { if (_shadow == on) return; _shadow = on; if (_skel != null) Show_(); }
    public void DrawRange(float end) { if (_range == end) return; _range = end; if (_skel != null) Show_(); }
    public void Overlay(Material m) { if (_overlay == m) return; _overlay = m; if (_skel != null) Show_(); }

    // ------------------------------------------------------------------ what the game tells them
    /// <summary>velocity: world m/s. facing: the game's yaw (forward = -Z).</summary>
    public void Drive(Vector3 velocity, float facing, bool afloat)
    {
        if (_anim == null) return;
        _anim.Velocity = new N.Vector3(velocity.X, velocity.Y, velocity.Z); _anim.Facing = facing + Mathf.Pi; _anim.Afloat = afloat; _yawHere = facing;
    }
    /// <summary>They keep facing something while they go any way at all (locked on, aiming, fighting).</summary>
    public void Strafe(bool on) { if (_anim != null) _anim.Strafe = on; }
    /// <summary>What sort of thing is in the right hand (Motion.cs Carried) and how thick it is there.</summary>
    public void Carry(int kind, float thick) { if (_anim != null) { _anim.Carried = kind; _anim.Thick = thick; } }
    /// <summary>Hands on something: two places in the world (a wheel's rim); grip 0 lets go.</summary>
    public void HoldOn(Vector3 left, Vector3 right, float grip)
    {
        if (_anim == null) return;
        _anim.Grip = grip; if (grip <= 0f) return;
        N.Vector3 In(Vector3 w) { var v = _skel.ToLocal(w); return new N.Vector3(v.X, v.Y, v.Z); }
        _anim.HandL = In(left); _anim.HandR = In(right);
    }
    public void LookAt_(Vector3 point, float pull) { if (_anim == null) return; _anim.Look = new N.Vector3(point.X, point.Y, point.Z); _anim.Looking = true; _anim.LookPull = pull; }
    public void LookAway() { if (_anim != null) _anim.Looking = false; }
    public bool Hold(string clip, float rate) => _anim != null && _anim.Hold(clip, rate);
    public void Free() => _anim?.Free();
    public bool Play(string clip, float seconds, bool upper, string then, bool keep, float half) => _anim != null && _anim.Play(clip, seconds, upper, then, keep, half);
    /// <summary>Strike so that it lands `wind` seconds from now.</summary>
    public bool Blow(string clip, float wind, float after) => _anim != null && _anim.Blow(clip, wind, after);
    /// <summary>When the blow in a clip lands, at its own pace.</summary>
    public float Lands(string clip) => _anim?.Lands(clip) ?? 0f;
    public void Quit() => _anim?.Quit();
    public bool Stance(string clip) => _anim != null && _anim.Stance(clip);
    public void Flinch(Vector3 dir, float strength) => _anim?.Flinch(new N.Vector3(dir.X, dir.Y, dir.Z), strength);
    public void Say(float seconds) => _anim?.Say(seconds);
    public void Hush() => _anim?.Hush();
    public void Mood(float smile, float frown, float anger, float fear) { if (_anim == null) return; _anim.Smile = smile; _anim.Frown = frown; _anim.Anger = anger; _anim.Fear = fear; }
    public void Manner(string gait, string rest, float exertion, Vector3 wind) { if (_anim == null) return; _anim.Gait = gait; _anim.Rest = rest; _anim.Exertion = exertion; _anim.Wind = new N.Vector3(wind.X, wind.Y, wind.Z); }
    public void TurnOnSpot(bool on) { if (_anim != null) _anim.TurnOnSpot = on; }
    public void Snap(float facing) { if (_anim != null) { _anim.Facing = facing + Mathf.Pi; _anim.ModelYaw = facing + Mathf.Pi; _yawHere = facing; } }
    public bool Loops(string clip) => _motion?.Find(clip, _female)?.Loop ?? false;
    /// <summary>The body's origin has just been moved by `by` (world): the person is still seen where they were, and eases over.</summary>
    public void Shift(Vector3 by) { if (_anim == null) return; var v = N.Vector3.Transform(new N.Vector3(by.X, by.Y, by.Z), N.Quaternion.CreateFromAxisAngle(N.Vector3.UnitY, -_anim.ModelYaw)) / Scale.Y; _anim.Shift(v); }
    /// <summary>Where the hips are at the start or end of a clip, from standing (x = their left, z = ahead), metres.</summary>
    public Vector3 Travel(string clip, bool end) { if (_anim == null) return Vector3.Zero; var v = _anim.Travel(clip, end) * Scale.Y; return new Vector3(v.X, v.Y, v.Z); }
    public float Askew => _anim?.Askew ?? 0f;
    /// <summary>Between the hands (something carried).</summary>
    public Vector3 Hands => (BoneAt("hand_l") + BoneAt("hand_r")) * 0.5f;
    public string Playing => _anim?.Playing ?? "";
    public bool Busy => _anim != null && _anim.Busy;
    public bool Turning => _anim != null && _anim.Turning;
    public float Seconds(string clip) => _motion?.Find(clip, _female)?.Seconds ?? 0f;
    public bool Has(string clip) { Ready_(); return _motion.Find(clip, _female) != null; }
    public Skeleton3D Bones => _skel;
    public float Tall => (_worn?.Made?.Height ?? (_female ? 1.61f : 1.75f)) * Scale.Y;

    /// <summary>A node in the person's hand: +Y runs up out of the fist (a blade), +Z along the fingers (a barrel is turned by the caller).</summary>
    public Node3D HandNode(bool right)
    {
        if (right ? _handR != null : _handL != null) return right ? _handR : _handL;
        var b = new BoneAttachment3D { Name = right ? "HandR" : "HandL" }; _skel.AddChild(b); b.BoneName = right ? "hand_r" : "hand_l"; var n = new Node3D { Name = "Grip", Transform = Grip(right) }; b.AddChild(n);
        if (right) { _handR = n; _holdR = b; } else { _handL = n; _holdL = b; }
        return n;
    }
    /// <summary>A place on the body where something hangs (a belt, the back): a node that goes with `bone`, at `at` (body space standing at rest: x = their left, z = ahead).</summary>
    public Node3D Socket(string bone, string name, Vector3 at, Basis turn)
    {
        var old = _skel.GetNodeOrNull<BoneAttachment3D>(name); if (old != null) return old.GetChild<Node3D>(0);
        var j = _worn?.Joints ?? Joints(_data.Sexes[_female ? 1 : 0].Joints); int i = Array.IndexOf(_names, bone); if (i < 0) return null;
        var b = new BoneAttachment3D { Name = name }; _skel.AddChild(b); b.BoneName = bone; var n = new Node3D { Name = "On", Transform = new Transform3D(turn, at - j[i]) }; b.AddChild(n); return n;
    }
    Transform3D Grip(bool right)
    {
        string s = right ? "_r" : "_l"; var j = _worn?.Joints ?? Joints(_data.Sexes[_female ? 1 : 0].Joints); Vector3 A(string b) => j[Array.IndexOf(_names, b + s)];
        var hand = A("hand"); var fingers = ((A("middle_01") + A("index_01")) * 0.5f - hand).Normalized(); var thumb = (A("index_01") - A("pinky_01")).Normalized(); thumb = (thumb - fingers * thumb.Dot(fingers)).Normalized(); var palm = fingers.Cross(thumb) * (right ? -1f : 1f);
        return new Transform3D(new Basis(thumb.Cross(fingers), thumb, fingers), (A("middle_01") + A("index_01")) * 0.5f - hand - fingers * 0.010f + palm * 0.030f);
    }

    // ------------------------------------------------------------------ each frame (PeopleStage)
    internal void Think(float dt) { _anim.Fine = Far < 26.0; _anim.Step(dt); }
    internal Sim.Body Anim => _anim;
    static readonly int[] COARSE = { 1, 2, 3, 4, 5, 6 };
    // the box round them: wide for lying, rolling and leaping, slim for somebody on their feet some way off (fewer are drawn who are not in the picture)
    static readonly Aabb WIDE = new Aabb(new Vector3(-2f, -0.6f, -2f), new Vector3(4f, 3f, 4f)), SLIM = new Aabb(new Vector3(-1.25f, -0.6f, -1.25f), new Vector3(2.5f, 3f, 2.5f));
    bool _slim; N.Quaternion[] _sent; int _turn; float _yawSent = float.MaxValue;

    internal void Prepare(PhysicsDirectSpaceState3D space)
    {
        var at = GlobalPosition; _anim.At = new N.Vector3(at.X, at.Y, at.Z);
        if (space == null || !_grounded || Far > 11.0) { _anim.Uneven = false; return; }
        if ((_tick++ & 1) != 0) return;  // (every other frame is plenty)
        if (_ballL < 0) { _ballL = Array.IndexOf(_names, "ball_l"); _ballR = Array.IndexOf(_names, "ball_r"); }
        float l = Under(space, _ballL), r = Under(space, _ballR);
        if (float.IsNaN(l) || float.IsNaN(r)) { _anim.Uneven = false; return; }
        _anim.GroundL = l; _anim.GroundR = r; _anim.Uneven = true;
    }
    static int _ballL = -1, _ballR = -1;
    static readonly Variant _position = "position";
    static readonly PhysicsRayQueryParameters3D _ray = new PhysicsRayQueryParameters3D { CollisionMask = 1 };
    float Under(PhysicsDirectSpaceState3D space, int bone)
    {
        var p = _skel.GlobalTransform * _skel.GetBoneGlobalPose(bone).Origin; float y = GlobalPosition.Y;
        _ray.From = new Vector3(p.X, y + 0.55f, p.Z); _ray.To = new Vector3(p.X, y - 0.55f, p.Z); using var hit = space.IntersectRay(_ray);  // (thrown away here and now: left lying, hundreds a second stop the game when .NET clears up)
        return hit.TryGetValue(_position, out var where) ? where.AsVector3().Y - y : float.NaN;
    }

    internal void Apply(bool all)
    {
        // Each bone is a call into the engine, 76 a person: those that carry nothing (skirts on a man in breeches) or have not
        // moved since they were last sent are left out, and fingers past 12 m (a pixel or two) take turns.
        var q = _anim.Local; int n = q.Length; bool fine = all || Far < 26.0, rough = !all && Far > 12.0; var used = _worn?.Used; _sent ??= new N.Quaternion[n]; int turn = _turn++;
        for (int i = 1; i < n; i++)
        {
            var c = q[i];
            if (!all)
            {
                if (!fine && Small[i] || used != null && !used[i] || rough && Finger[i] && ((turn + i) & 3) != 0) continue;
                var o = _sent[i]; if (MathF.Abs(o.X - c.X) + MathF.Abs(o.Y - c.Y) + MathF.Abs(o.Z - c.Z) + MathF.Abs(o.W - c.W) < 5e-5f) continue;
            }
            _sent[i] = c; _skel.SetBonePoseRotation(i, new Quaternion(c.X, c.Y, c.Z, c.W));
        }
        var hips = _anim.Hips; _skel.SetBonePosePosition(1, new Vector3(hips.X, hips.Y, hips.Z));
        float y = Mathf.Wrap(_anim.ModelYaw - _yawHere, -Mathf.Pi, Mathf.Pi);
        if (all || MathF.Abs(y - _yawSent) > 1e-5f) { _yawSent = y; var r = Rotation; r.Y = y; Rotation = r; }
        bool slim = !all && Far > 6.0 && !_anim.Busy && !_anim.Afloat && hips.Y > 0.7f && hips.X * hips.X + hips.Z * hips.Z < 0.09f;  // (upright, over their own spot)
        if (slim != _slim) { _slim = slim; _face.CustomAabb = _body.CustomAabb = slim ? SLIM : WIDE; }
        if (_face.Mesh == null || Far > 16.0 && !all) return;
        if (!Headless) { var a = _anim.AirOn; var blow = new Vector4(a.X, a.Y, a.Z, _anim.Flap); _body.SetInstanceShaderParameter(_blow, blow); }
        for (int i = 0; i < 10; i++) if (MathF.Abs(_anim.Face[i] - _shownFace[i]) > 0.006f) { _shownFace[i] = _anim.Face[i]; _face.SetBlendShapeValue(i, _anim.Face[i]); }
    }
    static readonly StringName _blow = "blow";
    static bool[] _small; static bool[] Small { get { if (_small == null) { _small = new bool[_names.Length]; for (int i = 0; i < _names.Length; i++) { var b = _names[i]; _small[i] = b.Contains("_0") && !b.StartsWith("spine") && !b.StartsWith("neck") || b.StartsWith("eye") || b.StartsWith("skirt") || b.StartsWith("tail"); } } return _small; } }

    static bool[] _finger; static bool[] Finger { get { if (_finger == null) { var f = new bool[_names.Length]; for (int i = 0; i < f.Length; i++) { var b = _names[i]; f[i] = b.StartsWith("thumb") || b.StartsWith("index") || b.StartsWith("middle") || b.StartsWith("ring") || b.StartsWith("pinky"); } _finger = f; } return _finger; } }

    public override void _EnterTree() { PeopleStage.Join(this); }
    public override void _ExitTree() { PeopleStage.Leave(this); }
    /// <summary>One step by hand (tests, a photograph).</summary>
    public void StepNow(float dt) { if (_anim == null) return; Prepare(null); Far = 0; Think(dt); Apply(true); }
    public Vector3 BoneAt(string bone) { int i = Array.IndexOf(_names, bone); return i < 0 ? Vector3.Zero : _skel.GlobalTransform * _skel.GetBoneGlobalPose(i).Origin; }
    public float[] FaceNow() => _anim?.Face ?? new float[10];
}

/// <summary>Moves everybody once a frame.</summary>
public partial class PeopleStage : Node
{
    static PeopleStage _it; static readonly List<PersonBridge> _all = new List<PersonBridge>(); static readonly List<PersonBridge> _asking = new List<PersonBridge>();
    readonly List<PersonBridge> _work = new List<PersonBridge>(); readonly List<float> _dt = new List<float>();
    public static int Shown, Moved; public static double Millis;

    public static void Join(PersonBridge p)
    {
        if (!_all.Contains(p)) _all.Add(p);
        if (_it == null || !GodotObject.IsInstanceValid(_it)) { _it = new PeopleStage { Name = "PeopleStage", ProcessMode = ProcessModeEnum.Always, ProcessPriority = 90 }; p.GetTree().Root.CallDeferred(Node.MethodName.AddChild, _it); }
    }
    public static void Leave(PersonBridge p) { _all.Remove(p); _asking.Remove(p); }
    public static void Ask(PersonBridge p) { if (!_asking.Contains(p)) _asking.Add(p); }

    public override void _Process(double delta)
    {
        var t0 = Time.GetTicksUsec(); bool paused = GetTree().Paused; var cam = GetViewport().GetCamera3D(); var eye = cam?.GlobalPosition ?? Vector3.Zero;
        // new clothes: the nearest first, two at a time, one put on per frame
        if (_asking.Count > 0)
        {
            int busy = 0; bool took = false; PersonBridge best = null; float near = float.MaxValue;
            for (int i = _asking.Count - 1; i >= 0; i--)
            {
                var p = _asking[i];
                if (!GodotObject.IsInstanceValid(p)) { _asking.RemoveAt(i); continue; }
                if (p.Making) { if (!took && p.Take()) { took = true; if (!p.Queued) _asking.RemoveAt(i); } else busy++; continue; }
                if (!p.Queued) { _asking.RemoveAt(i); continue; }
                float d = p.IsInsideTree() ? p.GlobalPosition.DistanceSquaredTo(eye) : float.MaxValue; if (d < near) { near = d; best = p; }
            }
            if (best != null && busy < 2) best.Begin();
        }
        _work.Clear(); _dt.Clear(); Shown = 0; var space = cam?.GetWorld3D()?.DirectSpaceState; float lite = PersonBridge.LiteFrom(cam, GetWindow().Size, GetViewport().MeshLodThreshold);
        foreach (var p in _all)
        {
            if (p.Asleep || p.Anim == null || !p.IsVisibleInTree()) continue;
            p.Far = p.Always ? 0.0 : p.GlobalPosition.DistanceTo(eye); p.Tier(lite);  // (the world paused or not: the camera may still come nearer)
            if (paused && !p.Always) continue;
            Shown++; p.Due += (float)delta;
            float wait = p.Far < 28.0 ? 0f : p.Far < 55.0 ? 0.030f : p.Far < 100.0 ? 0.062f : 0.125f;
            if (wait < 0.066f && p.Far > 4.0 && cam != null && !cam.IsPositionInFrustum(p.GlobalPosition + Vector3.Up)) wait = 0.066f;  // (behind your back: nobody sees the difference)
            if (p.Due < wait) continue;
            p.Prepare(space); _work.Add(p); _dt.Add(Mathf.Min(p.Due, 0.2f)); p.Due = 0f;
        }
        if (_work.Count > 5) Parallel.For(0, _work.Count, i => _work[i].Think(_dt[i])); else for (int i = 0; i < _work.Count; i++) _work[i].Think(_dt[i]);
        foreach (var p in _work) p.Apply(false);
        Moved = _work.Count; Millis = (Time.GetTicksUsec() - t0) / 1000.0;
    }
    public static double[] Cost() => new[] { Shown, Moved, Millis };
}
