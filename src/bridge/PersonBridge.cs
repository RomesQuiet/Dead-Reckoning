// A person on screen: skeleton, face, clothes and motion. Thin: how they look is Sim.Tailor (csharp/Sim/People.cs), how
// they move is Sim.Body (Motion.cs); this makes the Godot meshes on worker threads and hands poses to the skeleton.
// PeopleStage runs everybody's motion once a frame in one go (several at a time), less often the further away they are.
// The person faces +Z in their own node; src/view/rig.gd wraps this for the game's scripts.

using Godot;
using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using N = System.Numerics;

public partial class PersonBridge : Node3D
{
    // ------------------------------------------------------------------ shared: the files and the materials
    static Sim.PeopleData _data; static Sim.MotionLibrary _motion; static Task _loading; static readonly object _lock = new object();
    static Material _skinM, _clothM, _hairM, _wetM, _fringeM;
    static string[] _names; static NodePath _none;
    static readonly bool Headless = DisplayServer.GetName() == "headless";
    static readonly Dictionary<string, Meshes> _cache = new Dictionary<string, Meshes>(); static readonly LinkedList<string> _recent = new LinkedList<string>();
    const int CACHE = 56;

    sealed class Meshes { public ArrayMesh Face, Body; public Sim.Made Made; public Vector3[] Joints; public Skin Skin; }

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
        _hairM = M("hair", ("strands", T("hair.webp"))); _fringeM = M("fringe", ("strands", T("hair.webp"))); _wetM = M("wet", ("picture", T("wet.png")));
    }

    /// <summary>Every piece there is ("m_coat", "f_braid01"...).</summary>
    public static string[] Pieces() { Ready_(); var l = new List<string>(_data.Pieces.Keys); return l.ToArray(); }
    public static Material[] SharedMaterials() { Ready_(); return Headless ? Array.Empty<Material>() : new[] { _skinM, _clothM, _hairM, _wetM, _fringeM }; }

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
        made.Head.Clear(); made.Body.Clear(); return m;  // (the graphics card has it now: some 4 MB a person)
    };

    static ArrayMesh Mesh_(List<Sim.Part> parts, bool face)
    {
        var m = new ArrayMesh();
        if (face) { m.BlendShapeMode = Mesh.BlendShapeMode.Normalized; foreach (var e in _data.Expressions) m.AddBlendShape(e); }
        foreach (var p in parts)
        {
            int n = p.Pos.Length; if (n == 0) continue;
            var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
            var pos = V(p.Pos); var nrm = V(p.Nrm); var tan = new float[n * 4]; for (int i = 0; i < n; i++) { tan[i * 4] = p.Tan[i].X; tan[i * 4 + 1] = p.Tan[i].Y; tan[i * 4 + 2] = p.Tan[i].Z; tan[i * 4 + 3] = p.Tan[i].W; }
            var uv = new Vector2[n]; var col = new Color[n]; var cus = new byte[n * 4];
            for (int i = 0; i < n; i++) { uv[i] = new Vector2(p.Uv[i].X, p.Uv[i].Y); uint c = p.Color[i]; col[i] = new Color((c & 255) / 255f, (c >> 8 & 255) / 255f, (c >> 16 & 255) / 255f, (c >> 24) / 255f); BitConverter.TryWriteBytes(cus.AsSpan(i * 4), p.Custom[i]); }
            a[(int)Mesh.ArrayType.Vertex] = pos; a[(int)Mesh.ArrayType.Normal] = nrm; a[(int)Mesh.ArrayType.Tangent] = tan; a[(int)Mesh.ArrayType.TexUV] = uv; a[(int)Mesh.ArrayType.Color] = col; a[(int)Mesh.ArrayType.Custom0] = cus;
            if (p.Sewn != null) { var sw = new Vector2[n]; for (int i = 0; i < n; i++) sw[i] = new Vector2(p.Sewn[i].X, p.Sewn[i].Y); a[(int)Mesh.ArrayType.TexUV2] = sw; }
            a[(int)Mesh.ArrayType.Bones] = p.Bones; a[(int)Mesh.ArrayType.Weights] = p.Weights; a[(int)Mesh.ArrayType.Index] = Turn(p.Tris);
            var lods = new Godot.Collections.Dictionary(); foreach (var (size, t) in p.Lods) lods[size] = Turn(t);
            var blend = new Godot.Collections.Array<Godot.Collections.Array>();
            if (face)
                for (int e = 0; e < p.Expr.Length; e++)
                {
                    var b = new Godot.Collections.Array(); b.Resize((int)Mesh.ArrayType.Max); var q = new Vector3[n]; for (int i = 0; i < n; i++) q[i] = pos[i] + new Vector3(p.Expr[e][i].X, p.Expr[e][i].Y, p.Expr[e][i].Z);
                    b[(int)Mesh.ArrayType.Vertex] = q; b[(int)Mesh.ArrayType.Normal] = p.ExprNrm != null ? V(p.ExprNrm[e]) : nrm; b[(int)Mesh.ArrayType.Tangent] = tan; blend.Add(b);
                }
            m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a, blend, lods);
            m.SurfaceSetMaterial(m.GetSurfaceCount() - 1, p.Kind == "skin" ? _skinM : p.Kind == "cloth" ? _clothM : p.Kind == "strand" ? _hairM : p.Kind == "fringe" ? _fringeM : _wetM);
        }
        return m;
    }
    static Vector3[] V(N.Vector3[] a) { var o = new Vector3[a.Length]; for (int i = 0; i < a.Length; i++) o[i] = new Vector3(a[i].X, a[i].Y, a[i].Z); return o; }
    static int[] Turn(int[] t) { var o = new int[t.Length]; for (int i = 0; i + 2 < t.Length; i += 3) { o[i] = t[i]; o[i + 1] = t[i + 2]; o[i + 2] = t[i + 1]; } return o; }  // (Godot's front faces run clockwise)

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
        _face = new MeshInstance3D { Name = "Face", CustomAabb = new Aabb(new Vector3(-2f, -0.6f, -2f), new Vector3(4f, 3f, 4f)) }; _body = new MeshInstance3D { Name = "Body", CustomAabb = _face.CustomAabb };
        _face.LodBias = 3.0f; _body.LodBias = 2.2f; _skel.AddChild(_face); _skel.AddChild(_body); _face.Skeleton = new NodePath(".."); _body.Skeleton = new NodePath("..");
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
        _worn = m; _face.Mesh = m.Face; _body.Mesh = m.Body;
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
    Transform3D Grip(bool right)
    {
        string s = right ? "_r" : "_l"; var j = _worn?.Joints ?? Joints(_data.Sexes[_female ? 1 : 0].Joints); Vector3 A(string b) => j[Array.IndexOf(_names, b + s)];
        var hand = A("hand"); var fingers = ((A("middle_01") + A("index_01")) * 0.5f - hand).Normalized(); var thumb = (A("index_01") - A("pinky_01")).Normalized(); thumb = (thumb - fingers * thumb.Dot(fingers)).Normalized(); var palm = fingers.Cross(thumb) * (right ? 1f : -1f);
        return new Transform3D(new Basis(thumb.Cross(fingers), thumb, fingers), (A("middle_01") + A("index_01")) * 0.5f - hand + fingers * 0.012f + palm * 0.030f);
    }

    // ------------------------------------------------------------------ each frame (PeopleStage)
    internal void Think(float dt) { _anim.Fine = Far < 26.0; _anim.Step(dt); }
    internal Sim.Body Anim => _anim;
    static readonly int[] COARSE = { 1, 2, 3, 4, 5, 6 };

    internal void Prepare(PhysicsDirectSpaceState3D space)
    {
        var at = GlobalPosition; _anim.At = new N.Vector3(at.X, at.Y, at.Z);
        if (space == null || !_grounded || Far > 11.0) { _anim.Uneven = false; return; }
        if ((_tick++ & 1) != 0) return;  // (every other frame is plenty)
        float l = Under(space, "ball_l"), r = Under(space, "ball_r");
        if (float.IsNaN(l) || float.IsNaN(r)) { _anim.Uneven = false; return; }
        _anim.GroundL = l; _anim.GroundR = r; _anim.Uneven = true;
    }
    static readonly Variant _position = "position";
    static readonly PhysicsRayQueryParameters3D _ray = new PhysicsRayQueryParameters3D { CollisionMask = 1 };
    float Under(PhysicsDirectSpaceState3D space, string bone)
    {
        var p = _skel.GlobalTransform * _skel.GetBoneGlobalPose(Array.IndexOf(_names, bone)).Origin; float y = GlobalPosition.Y;
        _ray.From = new Vector3(p.X, y + 0.55f, p.Z); _ray.To = new Vector3(p.X, y - 0.55f, p.Z); using var hit = space.IntersectRay(_ray);  // (thrown away here and now: left lying, hundreds a second stop the game when .NET clears up)
        return hit.TryGetValue(_position, out var where) ? where.AsVector3().Y - y : float.NaN;
    }

    internal void Apply(bool all)
    {
        var q = _anim.Local; int n = q.Length; bool fine = all || Far < 26.0;
        for (int i = 1; i < n; i++)
        {
            if (!fine && Small[i]) continue;
            _skel.SetBonePoseRotation(i, new Quaternion(q[i].X, q[i].Y, q[i].Z, q[i].W));
        }
        _skel.SetBonePosePosition(1, new Vector3(_anim.Hips.X, _anim.Hips.Y, _anim.Hips.Z));
        var r = Rotation; r.Y = Mathf.Wrap(_anim.ModelYaw - _yawHere, -Mathf.Pi, Mathf.Pi); Rotation = r;
        if (_face.Mesh == null || Far > 16.0 && !all) return;
        if (!Headless) { var a = _anim.AirOn; var blow = new Vector4(a.X, a.Y, a.Z, _anim.Flap); _body.SetInstanceShaderParameter(_blow, blow); }
        for (int i = 0; i < 10; i++) if (MathF.Abs(_anim.Face[i] - _shownFace[i]) > 0.006f) { _shownFace[i] = _anim.Face[i]; _face.SetBlendShapeValue(i, _anim.Face[i]); }
    }
    static readonly StringName _blow = "blow";
    static bool[] _small; static bool[] Small { get { if (_small == null) { _small = new bool[_names.Length]; for (int i = 0; i < _names.Length; i++) { var b = _names[i]; _small[i] = b.Contains("_0") && !b.StartsWith("spine") && !b.StartsWith("neck") || b.StartsWith("eye") || b.StartsWith("skirt") || b.StartsWith("tail"); } } return _small; } }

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
        _work.Clear(); _dt.Clear(); Shown = 0; var space = cam?.GetWorld3D()?.DirectSpaceState;
        foreach (var p in _all)
        {
            if (p.Asleep || p.Anim == null || paused && !p.Always || !p.IsVisibleInTree()) continue;
            Shown++; p.Far = p.Always ? 0.0 : p.GlobalPosition.DistanceTo(eye); p.Due += (float)delta;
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
