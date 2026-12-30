// How people move. Pure logic, no Godot: the library of recorded motions (assets/people/motion.bin, made by
// tools/people/bake_motion.py) and Body, one person's animation: what they do now, blended out of what they did
// before, with the living part on top (gaze, blinking, breath, flinches, leaning, feet on uneven ground, cloth).
// Every bone's rest rotation is none, so a pose is "how far each bone has turned from the standing person".
// Axes: Y up, the person faces +Z, their left is +X. A positive yaw turns them to their left.

using System;
using System.Collections.Generic;
using System.Numerics;
using System.Text;
using System.Text.Json;

namespace Sim
{
    public sealed class Clip
    {
        public string Name;
        public int Frames;
        public float Fps, Seconds, Speed, Strike, Turn;
        public bool Loop;
        internal short[] Rot;   // frames x bones x 3 (w is worked out, always positive)
        internal short[] Pos;   // frames x 3
        internal short[] Yaw;   // frames
        internal byte[] Face;   // frames x 7
        public float Stride => Speed * Seconds;
    }

    /// <summary>A pose of the animated bones.</summary>
    public sealed class Pose
    {
        public readonly Quaternion[] R;
        public Vector3 P;                        // the hips, from where they stand at rest
        public readonly float[] F = new float[7]; // blink jaw smile frown pucker brow_up brow_down
        public float Yaw;
        public Pose(int bones) { R = new Quaternion[bones]; for (int i = 0; i < bones; i++) R[i] = Quaternion.Identity; }
        public void Copy(Pose o) { Array.Copy(o.R, R, R.Length); P = o.P; Array.Copy(o.F, F, F.Length); Yaw = o.Yaw; }
    }

    public sealed class MotionLibrary
    {
        public readonly string[] Bones;
        public readonly Dictionary<string, Clip> Clips = new Dictionary<string, Clip>();
        public int Count => Bones.Length;

        public MotionLibrary(byte[] file)
        {
            if (file.Length < 8 || Encoding.ASCII.GetString(file, 0, 4) != "DRMO") throw new ArgumentException("not a motion file");
            int n = BitConverter.ToInt32(file, 4);
            using var doc = JsonDocument.Parse(new ReadOnlyMemory<byte>(file, 8, n));
            int data = 8 + n + (4 - n % 4) % 4;
            var bones = new List<string>();
            foreach (var b in doc.RootElement.GetProperty("bones").EnumerateArray()) bones.Add(b.GetString());
            Bones = bones.ToArray();
            int B = Bones.Length;
            foreach (var c in doc.RootElement.GetProperty("clips").EnumerateArray())
            {
                float F(string k) => c.TryGetProperty(k, out var v) ? (float)v.GetDouble() : 0f;
                var clip = new Clip { Name = c.GetProperty("name").GetString(), Frames = c.GetProperty("frames").GetInt32(), Fps = F("fps"), Seconds = Math.Max(F("seconds"), 0.01f), Speed = F("speed"), Strike = F("strike"), Turn = F("turn"), Loop = c.GetProperty("loop").GetBoolean() };
                int at = data + c.GetProperty("at").GetInt32(), f = clip.Frames;
                short[] Take(int count) { var a = new short[count]; Buffer.BlockCopy(file, at, a, 0, count * 2); at += count * 2; return a; }
                clip.Rot = Take(f * B * 3); clip.Pos = Take(f * 3); clip.Yaw = Take(f);
                clip.Face = new byte[f * 7]; Buffer.BlockCopy(file, at, clip.Face, 0, f * 7);
                Clips[clip.Name] = clip;
            }
        }

        public Clip Find(string name, bool female)
        {
            if (string.IsNullOrEmpty(name)) return null;
            if (Clips.TryGetValue((female ? "f_" : "m_") + name, out var c) || Clips.TryGetValue(name, out c)) return c;
            return Clips.TryGetValue((female ? "m_" : "f_") + name, out c) ? c : null;
        }

        static Quaternion Q(short[] a, int i)
        {
            const float k = 1f / 32767f;
            float x = a[i] * k, y = a[i + 1] * k, z = a[i + 2] * k;
            return new Quaternion(x, y, z, MathF.Sqrt(MathF.Max(0f, 1f - x * x - y * y - z * z)));
        }

        /// <summary>The pose `t` seconds into the clip (looping clips go round, others hold their end).</summary>
        public void Sample(Clip c, float t, Pose o)
        {
            int B = Count, n = c.Frames;
            float f = c.Loop ? Wrap(t, c.Seconds) * c.Fps : Math.Clamp(t, 0f, c.Seconds) * c.Fps;
            int i = Math.Min((int)f, n - 1), j = Math.Min(i + 1, n - 1);
            float w = Math.Clamp(f - i, 0f, 1f);
            for (int b = 0; b < B; b++)
                o.R[b] = Blend(Q(c.Rot, (i * B + b) * 3), Q(c.Rot, (j * B + b) * 3), w);
            const float k = 1f / 16000f;
            var a = new Vector3(c.Pos[i * 3], c.Pos[i * 3 + 1], c.Pos[i * 3 + 2]); var e = new Vector3(c.Pos[j * 3], c.Pos[j * 3 + 1], c.Pos[j * 3 + 2]);
            o.P = Vector3.Lerp(a, e, w) * k;
            o.Yaw = (c.Yaw[i] + (c.Yaw[j] - c.Yaw[i]) * w) / 5000f;
            for (int q = 0; q < 7; q++) o.F[q] = (c.Face[i * 7 + q] + (c.Face[j * 7 + q] - c.Face[i * 7 + q]) * w) / 255f;
        }

        internal static float Wrap(float t, float len) { t %= len; return t < 0f ? t + len : t; }

        /// <summary>Straight-line blend the short way round (close enough for neighbouring poses, and quick).</summary>
        public static Quaternion Blend(Quaternion a, Quaternion b, float w)
        {
            if (Quaternion.Dot(a, b) < 0f) b = -b;
            return Quaternion.Normalize(Quaternion.Lerp(a, b, w));
        }
    }

    /// <summary>One person's body in motion. The game says what they want (Velocity, Facing, Look, Play...) and calls Step.</summary>
    public sealed class Body
    {
        readonly MotionLibrary _lib;
        readonly bool _female;
        readonly int _n;                       // animated bones
        readonly int[] _parent;
        readonly Vector3[] _off;               // each bone from its parent at rest
        float _legs; readonly float _refHip;   // our leg length / the recorded person's
        readonly Random _rng;
        // result
        public readonly Quaternion[] Local;    // every bone, the swinging ones too
        public Vector3 Hips;                   // where the hip bone is, model space
        public readonly float[] Face = new float[10]; // blink squint jaw smile frown pucker brow_up brow_sad brow_down sneer
        public float ModelYaw;                 // the way the feet point (world)

        // ---- what the game asks for
        public Vector3 Velocity;               // world, m/s
        public float Facing;                   // world yaw the game wants them to face
        public bool Strafe;                    // the facing is kept whatever way they go (locked on, aiming, a guard): else they turn to where they go
        public bool TurnOnSpot = true;         // step round when they turn standing still
        public bool Afloat;                    // no feet on the ground
        public Vector3 Look; public bool Looking; public float LookPull = 1f; // a world point their eyes go to
        public Vector3 At;                     // where the body stands (world), for Look
        string _gait = "";
        public string Gait                     // the way they walk: "", stroll_1, walk_cool, walk_sore, walk_drunk, walk_formal... crouch_walk = down low, moving or not
        {
            get => _gait;
            set { value ??= ""; if (_gait == value) return; bool was = Low; _gait = value; if (was != Low && _mode == Mode.Stand && _clip != null) { NextIdle(true); if (!_first) Leave(0.10f); } else if (was != Low && _mode == Mode.Move) Leave(0.10f); }
        }
        bool Low => _gait == "crouch_walk";
        string _rest = "";
        public string Rest                     // the way they stand: "", nervous, tired, stiff, bored, fists, blade, gun
        {
            get => _rest;
            set { value ??= ""; if (_rest == value) return; _rest = value; if (_mode == Mode.Stand && _clip != null && !_first) { NextIdle(true); Leave(0.13f); } }
        }
        public float Smile, Frown, Anger, Fear; // mood on the face, 0..1
        public float Exertion;                 // 0..1 out of breath
        public float GroundL, GroundR; public bool Uneven; // the ground under each foot, from where the body stands
        public Vector3 Wind;                   // world
        public float Lift;                     // sole thickness
        public bool Fine = true;               // near: fingers, gaze, cloth. Far away: just the body

        // ---- now
        enum Mode { Stand, Move, Hold }
        Mode _mode = Mode.Stand;
        Clip _clip; float _time, _rate = 1f;    // Stand / Hold
        string _hold = "";
        float _pace, _phase, _speed;                   // Move
        Clip _act; float _actTime, _actRate; bool _actUpper; float _actWeight; string _then = ""; bool _keepEnd; float _fadeOut;
        bool _turning; float _turnFrom, _turnBy;
        Clip _stance, _stanceNext; float _stanceTime, _stanceWeight; string _stanceName = "";
        float _yawWait;
        readonly Pose _now, _new, _tmp, _last;
        readonly Vector3[] _slip, _slipVel;    // what is left of the pose they came from, dying away
        Vector3 _slipP, _slipPV;
        readonly Quaternion[] _shown; Vector3 _shownP; readonly Vector3[] _turnRate; Vector3 _rateP;
        bool _snap = true, _first = true;
        float _slipHalf = 0.09f;
        // living part
        float _blinkIn, _blink; float _breath; Vector2 _head, _headV, _eyes, _wander; float _wanderIn;
        Vector3 _flinch, _flinchV; Vector3 _lean, _leanV, _oldVel;
        float _talk, _talkT; float _mouth, _round;
        float _legL, _legR, _drop, _sink, _sinkV, _fallen, _leapSide = 1f; bool _wasUp;  // _sink: the knees give under a landing or a hard stop
        readonly Vector2[] _swing, _swingV; Vector2 _tail, _tailV; Vector3 _hipVel, _hipVelOld, _oldHips; bool _hipsKnown; readonly float _breathSeed;
        readonly int _pelvis, _s1, _s2, _s3, _neck, _headB, _eyeL, _eyeR, _skirt, _tailB, _twistUL, _twistLL, _twistUR, _twistLR, _upL, _upR, _loL, _loR, _haL, _haR, _thL, _thR, _caL, _caR, _foL, _foR, _clL, _clR;
        readonly bool[] _upper;                // spine and everything on it
        readonly bool[] _small;                // fingers

        public string Playing => _act != null ? _act.Name : _mode == Mode.Move ? "move" : _mode == Mode.Hold ? _hold : _clip?.Name ?? "";
        public bool Busy => _act != null;
        public bool Turning => _turning;
        public float ActLeft => _act == null ? 0f : MathF.Max((_act.Seconds - _actTime) / MathF.Max(_actRate, 0.01f), 0f);

        /// <summary>bones/parents: the whole skeleton (animated bones first). joints: each bone's place at rest. refHip: the hip-to-ankle height the clips were made for.</summary>
        public Body(MotionLibrary lib, bool female, string[] bones, int[] parents, Vector3[] joints, float refHip, int seed)
        {
            _lib = lib; _female = female; _n = lib.Count; _parent = parents; _rng = new Random(seed);
            int all = bones.Length;
            _off = new Vector3[all];
            Local = new Quaternion[all];
            for (int i = 0; i < all; i++) Local[i] = Quaternion.Identity;
            int I(string b) => Array.IndexOf(bones, b);
            _pelvis = I("pelvis"); _s1 = I("spine_01"); _s2 = I("spine_02"); _s3 = I("spine_03"); _neck = I("neck_01"); _headB = I("Head"); _eyeL = I("eye_l"); _eyeR = I("eye_r");
            _skirt = I("skirt_0_a"); _tailB = I("tail_a"); _twistUL = I("upperarm_twist_l"); _twistUR = I("upperarm_twist_r"); _twistLL = I("lowerarm_twist_l"); _twistLR = I("lowerarm_twist_r");
            _upL = I("upperarm_l"); _upR = I("upperarm_r"); _loL = I("lowerarm_l"); _loR = I("lowerarm_r"); _haL = I("hand_l"); _haR = I("hand_r"); _clL = I("clavicle_l"); _clR = I("clavicle_r");
            _thL = I("thigh_l"); _thR = I("thigh_r"); _caL = I("calf_l"); _caR = I("calf_r"); _foL = I("foot_l"); _foR = I("foot_r");
            _refHip = refHip; _bones = bones; Refit(joints);
            _upper = new bool[all]; _small = new bool[all];
            for (int i = 0; i < all; i++)
            {
                _upper[i] = i == _s1 || (parents[i] >= 0 && _upper[parents[i]]);
                _small[i] = bones[i].Contains("_0") && (bones[i].StartsWith("thumb") || bones[i].StartsWith("index") || bones[i].StartsWith("middle") || bones[i].StartsWith("ring") || bones[i].StartsWith("pinky"));
            }
            _now = new Pose(_n); _new = new Pose(_n); _tmp = new Pose(_n); _last = new Pose(_n); _legsPose = new Pose(_n);
            _slip = new Vector3[_n]; _slipVel = new Vector3[_n]; _shown = new Quaternion[_n]; _turnRate = new Vector3[_n];
            for (int i = 0; i < _n; i++) _shown[i] = Quaternion.Identity;
            _swing = new Vector2[8]; _swingV = new Vector2[8];
            _blinkIn = 1f + (float)_rng.NextDouble() * 4f; _phase = (float)_rng.NextDouble(); _breath = (float)_rng.NextDouble() * 6f; _breathSeed = _breath; Flap = _breath * 40f;
            NextIdle(true);
        }

        /// <summary>The same person on other bones (their clothes or their build changed): whatever they were doing goes on.</summary>
        public void Refit(Vector3[] joints)
        {
            for (int i = 0; i < _off.Length; i++) _off[i] = _parent[i] < 0 ? joints[i] : joints[i] - joints[_parent[i]];
            _legs = (joints[_thL].Y - joints[_foL].Y) / _refHip; _hipsKnown = false; Palms(joints);
        }

        /// <summary>The game has just put the body somewhere else by this much (model space): what you see stays where it was and eases over.</summary>
        public void Shift(Vector3 by)
        {
            _shownP -= by / _legs; _slipP -= by / _legs; _oldHips -= by; Leave(0.10f);
        }

        /// <summary>How far from standing the hips are at the start or the end of a clip (model space, metres).</summary>
        public Vector3 Travel(string name, bool end)
        {
            var c = _lib.Find(name, _female); if (c == null) return Vector3.Zero;
            _lib.Sample(c, end ? c.Seconds : 0f, _tmp); return _tmp.P * _legs;
        }

        /// <summary>How far they still have to turn to face where the game wants (radians).</summary>
        public float Askew => MathF.Abs(Angle(Facing - ModelYaw));

        float Rnd(float a, float b) => a + (float)_rng.NextDouble() * (b - a);

        // ------------------------------------------------------------------ orders
        static readonly string[] CALM = { "idle_1", "idle_2", "idle_3", "idle_4", "idle_5", "breathe_1", "idle_1", "idle_3", "look_1", "breathe_2", "wait" };
        static readonly string[] NERVOUS = { "nervous", "look_1", "look_2", "nervous", "look_3", "idle_2" };
        static readonly string[] TIRED = { "breathe_1", "yawn", "breathe_2", "stretch", "idle_4", "neck" };
        static readonly string[] STIFF = { "idle_2", "breathe_1", "idle_5", "breathe_2" };
        static readonly string[] BORED = { "wait", "idle_foldarms", "look_2", "sway", "cross", "idle_4", "look_1" };
        static readonly string[] FISTS = { "fighting_idle" }, BLADE = { "one_hand_weapon_idle", "idle_sword" }, GUN = { "pistol_idle" }, CROUCH = { "crouch_idle" };

        void NextIdle(bool anywhere)
        {
            var set = Low ? CROUCH : _rest switch { "nervous" => NERVOUS, "tired" => TIRED, "stiff" => STIFF, "bored" => BORED, "fists" => FISTS, "blade" => BLADE, "gun" => GUN, _ => CALM };
            var next = _lib.Find(set[_rng.Next(set.Length)], _female) ?? _clip;
            if (next == _clip) next = _lib.Find(set[_rng.Next(set.Length)], _female) ?? _clip;  // seldom the same twice
            _clip = next; _rate = Rnd(0.92f, 1.08f);
            _time = anywhere && _clip != null ? Rnd(0f, _clip.Seconds * 0.8f) : 0f;
        }

        void Leave(float half) { _snap = true; _slipHalf = half; }

        /// <summary>Stand about (or walk, as Velocity says).</summary>
        public void Free()
        {
            _walkOff = false;
            if (_mode != Mode.Hold) return;
            _hold = ""; _mode = Mode.Stand; NextIdle(true); Leave(0.12f);
        }

        /// <summary>Keep doing something: a trade, a seat, a stance.</summary>
        public bool Hold(string name, float rate = 1f)
        {
            if (_walkOff) { if (_speed > 0.5f && !Afloat && !Stays(name)) return true; _walkOff = false; }
            if (_mode == Mode.Hold && _hold == name) { _rate = rate; return true; }
            var c = _lib.Find(name, _female);
            if (c == null) return false;
            _mode = Mode.Hold; _hold = name; _clip = c; _rate = rate; _time = c.Loop ? Rnd(0f, c.Seconds) : 0f; _turning = false; Leave(0.12f);
            return true;
        }

        /// <summary>Do something once. seconds 0 = as recorded. upper = only from the waist up (the legs go on). then = what they keep doing after. keep = stay in the last pose.</summary>
        public bool Play(string name, float seconds = 0f, bool upper = false, string then = "", bool keep = false, float half = 0.05f)
        {
            var c = _lib.Find(name, _female);
            if (c == null) return false;
            _blow = false; _act = c; _actTime = 0f; _actRate = seconds > 0f ? c.Seconds / seconds : 1f; _actUpper = upper; _then = then ?? ""; _keepEnd = keep; _fadeOut = 0f; _turning = false;
            if (!upper) { _actWeight = 1f; Leave(half); }
            return true;
        }

        // ---- blows (2026-12-26): a clip is not squeezed to a length any more. It is worked out once when its blow lands, and
        // played so that it lands exactly when the game says it does: a quick wind-back, a held breath, the snap, and then the
        // follow-through at its own pace. Whoever is on the move keeps walking under it.
        bool _blow; float _blowT, _blowWind, _blowFrom, _blowHit, _blowEnd; readonly Pose _legsPose;
        static readonly Dictionary<string, float> LANDS = new Dictionary<string, float>();

        /// <summary>Strike so that it lands `wind` seconds from now. after = how much of the follow-through to show.</summary>
        public bool Blow(string name, float wind, float after = 0.45f)
        {
            var c = _lib.Find(name, _female); if (c == null) return false;
            float hit = Lands(c); wind = MathF.Max(wind, 0.03f);
            _act = c; _actRate = 1f; _actUpper = false; _then = ""; _keepEnd = false; _fadeOut = 0f; _turning = false; _actWeight = 1f;
            _blow = true; _blowT = 0f; _blowWind = wind; _blowHit = hit; _blowFrom = MathF.Max(0f, hit - wind * 1.7f); _blowEnd = MathF.Min(c.Seconds, hit + after); _actTime = _blowFrom;
            Leave(MathF.Min(0.06f, wind * 0.35f)); return true;
        }

        /// <summary>When the blow in a clip lands: the hand or foot that moves fastest, at its furthest reach just after.</summary>
        public float Lands(string name) { var c = _lib.Find(name, _female); return c == null ? 0f : Lands(c); }
        float Lands(Clip c)
        {
            lock (LANDS) if (LANDS.TryGetValue(c.Name, out float known)) return known;
            var p = new Pose(_n); int steps = Math.Max(8, (int)(c.Seconds * 60f)); float dt = c.Seconds / steps; int[] limbs = { _haR, _haL, _foR, _foL }; var at = new Vector3[limbs.Length, steps + 1];
            for (int s = 0; s <= steps; s++)
            {
                _lib.Sample(c, MathF.Min(s * dt, c.Seconds - 1e-4f), p);
                for (int l = 0; l < limbs.Length; l++) { var q = Vector3.Zero; for (int i = limbs[l]; i >= 0 && i != _pelvis; i = _parent[i]) q = _off[i] + Vector3.Transform(q, i < _n ? p.R[i] : Quaternion.Identity); at[l, s] = Vector3.Transform(q, p.R[_pelvis]) + p.P * _legs; }
            }
            // (q above starts at the limb itself: its own turn does not move it)
            float best = 0f; int bl = 0, bs = 0;
            for (int l = 0; l < limbs.Length; l++) for (int s = 2; s < steps; s++) { var v = (at[l, s] - at[l, s - 2]) / (2f * dt); float go = v.Length() * (v.Z > 0f ? 1f : 0.55f) * (l > 1 ? 0.8f : 1f); if (go > best) { best = go; bl = l; bs = s; } }
            int hit = bs; for (int s = bs; s <= Math.Min(steps, bs + (int)(0.22f / dt)); s++) if (at[bl, s].Z > at[bl, hit].Z) hit = s;
            float when = Math.Clamp(hit * dt, 0.05f, c.Seconds); lock (LANDS) LANDS[c.Name] = when; return when;
        }

        /// <summary>How they hold their arms and back whatever the legs are doing: a guard, a carried crate, a lantern ("" = as they like).</summary>
        public bool Stance(string name)
        {
            name ??= "";
            if (_stanceName == name) return true;
            var c = name == "" ? null : _lib.Find(name, _female);
            if (name != "" && c == null) return false;
            _stanceName = name; _stanceNext = c;
            if (_stance == null || _stanceWeight < 0.03f) { _stance = c; _stanceTime = 0f; _stanceWeight = 0f; }
            return true;
        }

        public void Quit()
        {
            if (_act == null) return;
            if (!_actUpper) Leave(0.12f);
            _act = null; _then = "";
        }

        /// <summary>A blow or a shove: dir = the way it pushes (world), strength 1 = a good punch.</summary>
        public void Flinch(Vector3 dir, float strength)
        {
            var d = Vector3.Transform(dir, Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw));
            if (d.LengthSquared() > 1e-6f) d = Vector3.Normalize(d);
            _flinchV += new Vector3(d.Z, d.X * 0.7f, -d.X) * (6.5f * strength);
        }

        public void Say(float seconds) { _talk = MathF.Max(_talk, seconds); }
        public void Hush() { _talk = 0f; }

        // ------------------------------------------------------------------ one step
        public void Step(float dt)
        {
            if (dt <= 0f) return;
            dt = MathF.Min(dt, 0.1f);
            var flat = new Vector3(Velocity.X, 0f, Velocity.Z);
            float speed = flat.Length();
            _speed += (speed - _speed) * (1f - MathF.Exp(-dt * 12f));
            if (_first) { ModelYaw = Facing; _speed = _pace = speed; }
            _pace += Math.Clamp((_speed - _pace) * (1f - MathF.Exp(-dt * 7f)), -9f * dt, 9f * dt);
            // pushed or walked along in a pose made for standing (talking, working, sitting): they walk (2026-12-28: they slid like a statue)
            _slide = _mode == Mode.Hold && !Afloat && speed > 0.7f && !Stays(_hold) ? _slide + dt : 0f;
            if (_slide > 0.10f) { _walkOff = true; _mode = Mode.Move; _phase = 0.02f; _slide = 0f; Leave(0.10f); }
            if (_mode != Mode.Hold)
            {
                bool move = speed > (_mode == Mode.Move ? 0.12f : 0.25f);
                if (move && _mode == Mode.Stand) { _mode = Mode.Move; _turning = false; _phase = 0.02f; Leave(0.10f); if (_act != null && !_actUpper && IsGesture(_act.Name)) { _act = null; _then = ""; } }
                else if (!move && _mode == Mode.Move) { _mode = Mode.Stand; NextIdle(false); Leave(0.13f); }
            }
            Turn(dt, flat, speed);
            Base(dt, flat, speed);
            _legsOwn = 1f;
            Settle(dt);
            Act(dt);
            Hips_(dt);
            Living(dt, flat);
            for (int i = 0; i < _n; i++) Local[i] = _now.R[i];
            Weight(dt, flat);
            for (int i = 0; i < _n; i++) Local[i] = _now.R[i];
            Hands(dt);
            Holding(dt);
            Twists();
            Feet(dt);
            Hips = _off[_pelvis] + _now.P * _legs + new Vector3(0f, Lift - _drop - _sink, 0f);
            Planted(dt);
            if (Fine) Cloth(dt, flat);
            _first = false;
        }

        static bool IsFall(string n) => n.StartsWith("death") || n.StartsWith("roll") || n.StartsWith("dodge") || n.StartsWith("hit_knock") || n.StartsWith("laytoidle") || n.StartsWith("jump") || n.StartsWith("ledge") || n.StartsWith("sit") || n.StartsWith("m_") || n.StartsWith("f_");

        static bool IsGesture(string n) { n = n.Length > 2 && n[1] == '_' ? n.Substring(2) : n; return n.StartsWith("talk") || n.StartsWith("listen") || n.StartsWith("agree") || n.StartsWith("deny") || n.StartsWith("laugh") || n is "shrug" or "think" or "yawn" or "cough" or "scratch" or "face" or "hair" or "stretch" or "leg" or "neck" or "dust" or "cross" or "wave_1" or "wave_2" or "clap" or "cheer" or "drink" or "nervous" or "wait" || n.StartsWith("look"); }

        static float Angle(float a) { a = (a + MathF.PI) % (2f * MathF.PI); return a < 0f ? a + MathF.PI : a - MathF.PI; }

        void Turn(float dt, Vector3 flat, float speed)
        {
            float off = Angle(Facing - ModelYaw);
            if (_mode == Mode.Move)
            {
                _turning = false;
                ModelYaw += off * (1f - MathF.Exp(-dt * 9f));
                return;
            }
            if (!TurnOnSpot || _mode == Mode.Hold || Afloat) { _turning = false; ModelYaw += off * (1f - MathF.Exp(-dt * 7f)); return; }
            if (_turning)
            {
                if (_act == null) { _turning = false; return; }
                ModelYaw = _turnFrom + _turnBy * Math.Clamp(_new.Yaw / (MathF.Abs(_act.Turn) > 0.1f ? _act.Turn : 1f), 0f, 1.05f);
                return;
            }
            if (_act != null && !_actUpper && !IsGesture(_act.Name)) { ModelYaw += off * (1f - MathF.Exp(-dt * 9f)); return; }  // (in a fight there is no time for steps)
            _yawWait = MathF.Abs(off) > 0.35f ? _yawWait + dt : 0f;
            if (MathF.Abs(off) > 0.95f || _yawWait > 1.1f)
            {
                float deg = MathF.Abs(off) * 57.3f;
                int size = deg < 75f ? 60 : deg < 105f ? 90 : deg < 150f ? 120 : 180;
                if (Play((off > 0f ? "turn_left_" : "turn_right_") + size, 0f, false, "", false, 0.08f)) { _actRate = 1.35f; _turning = true; _turnFrom = ModelYaw; _turnBy = off; _yawWait = 0f; }
            }
        }

        readonly Clip[] _gaits = new Clip[7]; string _gaitsFor = null;

        /// <summary>The clips they walk and run with, slowest first.</summary>
        void Gaits()
        {
            if (_gaitsFor == Gait) return;
            _gaitsFor = Gait;
            var own = _lib.Find(Gait, _female);
            if (Low && own != null) { for (int i = 0; i < _gaits.Length; i++) _gaits[i] = own; return; }  // (at any pace: creeping was mixed with upright walks, and at 2 m/s nothing of the crouch was left)
            _gaits[0] = _lib.Find("stroll_2", _female); _gaits[1] = _lib.Find("walk_slow_1", _female); _gaits[2] = _lib.Find("walk", _female); _gaits[3] = _lib.Find("walk_fast_2", _female);
            _gaits[4] = _lib.Find("run_slow", _female); _gaits[5] = _lib.Find("run", _female); _gaits[6] = _lib.Find("run_fast", _female);
            if (own != null && own.Speed > 0.1f)  // their own walk takes the place of the usual ones round its speed
            {
                if (own.Speed > 2.2f) _gaits[5] = own;
                else { _gaits[1] = own; _gaits[2] = own; }
            }
        }

        void Base(float dt, Vector3 flat, float speed)
        {
            if (_mode != Mode.Move)
            {
                _time += dt * _rate;
                if (_mode == Mode.Stand && _clip != null && _time >= _clip.Seconds) NextIdle(false);  // every idle starts and ends in the same stance: no blend needed
                if (_clip != null) _lib.Sample(_clip, _time, _new);
                return;
            }
            Gaits();
            var dir = Vector3.Transform(flat, Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw));
            float way = speed > 0.05f ? MathF.Atan2(dir.X, dir.Z) : 0f;
            // Backwards only where they keep facing something (locked on, aiming, a guard), and not to and fro at the border between the two;
            // whoever simply turns about is through it in a moment: the feet go where they face until the body has come round.
            // Of the two ways to do it (hips toward where they go, or away from it and the legs going backwards) they take the one their hips
            // are nearer to: from left to right and back again the hips stay as they are.
            if (Strafe)
            {
                float ahead = MathF.Abs(Angle(way - _hipsNow)) + MathF.Max(MathF.Abs(way) - 1.5f, 0f) * 3f, astern = MathF.Abs(Angle(way - MathF.PI - _hipsNow)) + MathF.Max(1.5f - MathF.Abs(way), 0f) * 3f + 0.25f;
                _back = _back ? astern < ahead + 0.35f : astern < ahead - 0.35f;
            }
            else _back = false;
            bool back = _back;
            float v = _speed / _legs;
            int k = 0; float like = _pace / _legs;  // (WHICH walk or run it is changes at a body's own rate: the game gets to a sprint in a fifth of a second, and arms flew up in two frames)
            while (k < 5 && _gaits[k + 1].Speed <= like) k++;
            var a = _gaits[k]; var b = _gaits[k + 1];
            float w = b.Speed > a.Speed + 0.01f ? Math.Clamp((like - a.Speed) / (b.Speed - a.Speed), 0f, 1f) : 1f;
            float stride = a.Stride + (b.Stride - a.Stride) * w;
            float over = Math.Clamp(v / MathF.Max(a.Speed + (b.Speed - a.Speed) * w, 0.1f), 0.55f, 1.5f);  // faster or slower than any clip: longer or shorter steps, and quicker ones
            _phase = MotionLibrary.Wrap(_phase + dt * v / MathF.Max(stride, 0.2f) * MathF.Pow(over, -0.35f) * (back ? -1f : 1f), 1f);
            _lib.Sample(a, (_phase + a.Strike) * a.Seconds, _new);
            if (w > 0.001f)
            {
                _lib.Sample(b, (_phase + b.Strike) * b.Seconds, _tmp);
                for (int i = 0; i < _n; i++) _new.R[i] = MotionLibrary.Blend(_new.R[i], _tmp.R[i], w);
                _new.P = Vector3.Lerp(_new.P, _tmp.P, w);
                for (int i = 0; i < 7; i++) _new.F[i] += (_tmp.F[i] - _new.F[i]) * w;
            }
            // going sideways or backwards: the hips turn that way (Hips_ below), the chest stays facing ahead
            float hips = back ? Angle(way - MathF.PI) : way;
            if (!Strafe) hips *= Math.Clamp((2.2f - MathF.Abs(way)) / 0.9f, 0f, 1f);
            _hipsWant = Math.Clamp(hips, -1.40f, 1.40f) * Math.Clamp(speed / 0.6f, 0f, 1f);
        }

        bool _back, _walkOff; float _hipsWant, _hipsNow, _legsOwn = 1f, _legsShare = 1f, _slide;

        /// <summary>The hips turn the way they go, whatever arms and chest are doing on top (2026-12-28: it was done before a guard or a blow was laid over the
        /// spine, which then pointed where the hips did; and it was done at once: from sideways to backwards they snapped round by 120 degrees).</summary>
        void Hips_(float dt)
        {
            if (_mode != Mode.Move && !Afloat) _hipsWant = 0f;  // (in a leap they stay as they left the ground)
            float gap = _hipsWant - _hipsNow; _hipsNow += Math.Clamp(gap * (1f - MathF.Exp(-dt * 13f)), -9f * dt, 9f * dt);
            _legsShare += (_legsOwn - _legsShare) * (1f - MathF.Exp(-dt * 16f));
            float turn = _hipsNow * _legsShare; if (MathF.Abs(turn) < 0.01f) return;
            _now.R[_pelvis] = Quaternion.CreateFromAxisAngle(Vector3.UnitY, turn) * _now.R[_pelvis];
            var undo = Quaternion.CreateFromAxisAngle(Vector3.UnitY, -turn / 3f);
            _now.R[_s1] = undo * _now.R[_s1]; _now.R[_s2] = undo * _now.R[_s2]; _now.R[_s3] = undo * _now.R[_s3];
        }

        /// <summary>What is done on the spot, or is a way of moving itself: held whatever their speed.</summary>
        bool Stays(string name)
        {
            foreach (var w in STAYS) if (name.Contains(w)) return true;
            return _lib.Find(name, _female) is Clip c && c.Speed > 0.1f;
        }
        static readonly string[] STAYS = { "swim", "jump", "climb", "ledge", "death", "rail", "roll" };

        // ---- the pose they leave dies away instead of being cut off (Bollo 2018, "inertialization")
        static Vector3 Log(Quaternion q)
        {
            if (q.W < 0f) q = -q;
            float s = MathF.Sqrt(MathF.Max(0f, 1f - q.W * q.W));
            if (s < 1e-5f) return new Vector3(q.X, q.Y, q.Z) * 2f;
            return new Vector3(q.X, q.Y, q.Z) * (2f * MathF.Atan2(s, q.W) / s);
        }
        static Quaternion Exp(Vector3 v)
        {
            float a = v.Length();
            if (a < 1e-6f) return new Quaternion(v.X * 0.5f, v.Y * 0.5f, v.Z * 0.5f, 1f);
            float s = MathF.Sin(a * 0.5f) / a;
            return new Quaternion(v.X * s, v.Y * s, v.Z * s, MathF.Cos(a * 0.5f));
        }
        static void Decay(ref Vector3 x, ref Vector3 v, float half, float dt)
        {
            float y = 2f * 0.69314718f / MathF.Max(half, 1e-4f), e = MathF.Exp(-y * dt);
            var j = v + x * y; x = e * (x + j * dt); v = e * (v - j * y * dt);
        }

        void Settle(float dt)
        {
            if (_act != null && !_actUpper)
            {
                if (_blow)
                {
                    _blowT += dt; float u = _blowT / _blowWind;
                    _actTime = u < 1f ? _blowFrom + (_blowHit - _blowFrom) * (u + 0.13f * MathF.Sin(u * 2f * MathF.PI)) : MathF.Min(_blowHit + (_blowT - _blowWind), _blowEnd);
                }
                else _actTime += dt * _actRate;
                float stride = _mode == Mode.Move && !IsFall(_act.Name) ? Math.Clamp((_speed - 0.35f) / 0.9f, 0f, 1f) : 0f;
                _legsOwn = stride; if (stride > 0f) _legsPose.Copy(_new);
                _lib.Sample(_act, _actTime, _new);
                if (stride > 0f)
                {   // the legs go on under it; the chest still faces where the blow turns it
                    var chest = _new.R[_pelvis] * _new.R[_s1];
                    for (int i = 0; i < _n; i++) if (!_upper[i]) _new.R[i] = MotionLibrary.Blend(_new.R[i], _legsPose.R[i], stride);
                    _new.P = Vector3.Lerp(_new.P, _legsPose.P, stride); _new.R[_s1] = Quaternion.Normalize(Quaternion.Inverse(_new.R[_pelvis]) * chest);
                }
            }
            if (_snap)
            {
                _snap = false;
                if (!_first)
                {
                    for (int i = 0; i < _n; i++) { _slip[i] = Log(_shown[i] * Quaternion.Inverse(_new.R[i])); _slipVel[i] = Vector3.Clamp(_turnRate[i], new Vector3(-9f), new Vector3(9f)) * 0.6f; }
                    _slipP = _shownP - _new.P; _slipPV = Vector3.Clamp(_rateP, new Vector3(-1.5f), new Vector3(1.5f)) * 0.6f;
                }
                else { Array.Clear(_slip); Array.Clear(_slipVel); _slipP = _slipPV = Vector3.Zero; }
            }
            else
            {
                for (int i = 0; i < _n; i++) Decay(ref _slip[i], ref _slipVel[i], _slipHalf, dt);
                Decay(ref _slipP, ref _slipPV, _slipHalf, dt);
            }
            for (int i = 0; i < _n; i++)
            {
                var q = _slip[i].LengthSquared() > 1e-8f ? Quaternion.Normalize(Exp(_slip[i]) * _new.R[i]) : _new.R[i];
                _turnRate[i] = _first ? Vector3.Zero : Log(q * Quaternion.Inverse(_shown[i])) / dt;
                _shown[i] = q; _now.R[i] = q;
            }
            var p = _new.P + _slipP; _rateP = _first ? Vector3.Zero : (p - _shownP) / dt; _shownP = p; _now.P = p;
            for (int i = 0; i < 7; i++) _now.F[i] += (_new.F[i] - _now.F[i]) * (1f - MathF.Exp(-dt * 25f));
            if (_act != null && !_actUpper && (_blow ? _blowT >= _blowWind + (_blowEnd - _blowHit) : _actTime >= _act.Seconds))
            {
                bool turned = _turning; _blow = false;
                if (_turning) { ModelYaw = _turnFrom + _turnBy; _turning = false; }
                if (!_keepEnd)
                {
                    var then = _then; _act = null; _then = "";
                    if (then != "" && _lib.Find(then, _female) is Clip c) { _mode = Mode.Hold; _hold = then; _clip = c; _time = 0f; _rate = 1f; Leave(0.10f); }
                    else { if (_mode == Mode.Stand) NextIdle(false); Leave(turned ? 0.08f : 0.12f); }
                }
            }
        }

        void Act(float dt)
        {
            if (_stance != null)
            {
                _stanceTime += dt;
                bool free = _act == null || _actUpper || _turning;  // (a blow or a fall takes the whole body)
                _stanceWeight = Math.Clamp(_stanceWeight + (_stance == _stanceNext && free ? dt : -dt) / 0.13f, 0f, 1f);
                if (_stanceWeight > 0f)
                {
                    _lib.Sample(_stance, _stanceTime, _tmp);
                    float w = _stanceWeight * _stanceWeight * (3f - 2f * _stanceWeight);
                    for (int i = 0; i < _n; i++) if (_upper[i]) _now.R[i] = MotionLibrary.Blend(_now.R[i], _tmp.R[i], w);
                }
                else if (_stance != _stanceNext) { _stance = _stanceNext; _stanceTime = 0f; }
            }
            if (_act == null || !_actUpper) return;
            _actTime += dt * _actRate;
            float left = (_act.Seconds - _actTime) / MathF.Max(_actRate, 0.01f);
            float want = _keepEnd ? 1f : Math.Clamp(left / 0.18f, 0f, 1f);
            _actWeight = _actTime <= dt * _actRate * 1.5f ? 0f : _actWeight;
            _actWeight = MathF.Min(_actWeight + dt / 0.10f, want);
            _lib.Sample(_act, _actTime, _tmp);
            for (int i = 0; i < _n; i++) if (_upper[i]) _now.R[i] = MotionLibrary.Blend(_now.R[i], _tmp.R[i], _actWeight);
            for (int i = 0; i < 7; i++) _now.F[i] += (_tmp.F[i] - _now.F[i]) * _actWeight;
            if (left <= 0f && !_keepEnd) { _act = null; _then = ""; }
        }

        // ------------------------------------------------------------------ the living part
        static void Spring(ref Vector3 x, ref Vector3 v, Vector3 goal, float freq, float damp, float dt)
        {
            float w = freq * 2f * MathF.PI; int n = dt > 0.02f ? 3 : 1; float h = dt / n;
            for (int i = 0; i < n; i++) { v += ((goal - x) * (w * w) - v * (2f * damp * w)) * h; x += v * h; }
        }
        static void Follow(ref Vector2 x, ref Vector2 v, Vector2 goal, float half, float dt)
        {
            float y = 2f * 0.69314718f / half, e = MathF.Exp(-y * dt); var j0 = x - goal; var j1 = v + j0 * y; x = e * (j0 + j1 * dt) + goal; v = e * (v - j1 * y * dt);
        }

        void Living(float dt, Vector3 flat)
        {
            var unturn = Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw);
            // leaning into a start, back from a stop, into a bend
            var acc = Vector3.Transform((flat - _oldVel) / dt, unturn); _oldVel = flat;
            acc = Vector3.Clamp(acc, new Vector3(-30f), new Vector3(30f));
            if (!Afloat && acc.Z < -16f && _speed > 2.5f) _sinkV = MathF.Max(_sinkV, 0.55f);  // a hard stop goes into the knees
            var want = new Vector3(Math.Clamp(acc.Z * 0.014f, -0.30f, 0.26f) + Math.Clamp((_speed - 3f) * 0.016f, 0f, 0.09f), 0f, Math.Clamp(-acc.X * 0.012f, -0.15f, 0.15f));
            Spring(ref _lean, ref _leanV, want, 1.6f, 0.85f, dt);
            Spring(ref _flinch, ref _flinchV, Vector3.Zero, 2.4f, 0.38f, dt);
            _flinch = Vector3.Clamp(_flinch, new Vector3(-0.55f), new Vector3(0.55f));
            _breath += dt * (1.5f + 3.2f * Exertion);
            float air = MathF.Sin(_breath) * (0.010f + 0.030f * Exertion);
            var bend = _lean * 0.5f + _flinch * 0.45f;
            _now.R[_s1] = Exp(bend * 0.7f) * _now.R[_s1];
            _now.R[_s2] = Exp(bend * 0.7f + new Vector3(-air, 0f, 0f)) * _now.R[_s2];
            _now.R[_s3] = Exp(bend * 0.6f + new Vector3(-air * 0.6f, 0f, 0f)) * _now.R[_s3];
            _now.R[_neck] = Exp(_flinch * -0.25f + new Vector3(air * 0.8f, 0f, 0f)) * _now.R[_neck];
            _now.R[_headB] = Exp(_flinch * 0.55f) * _now.R[_headB];
            if (_flinch.LengthSquared() > 1e-5f) { _now.R[_upL] = Exp(new Vector3(-_flinch.X * 0.5f, 0f, MathF.Abs(_flinch.X) * 0.5f)) * _now.R[_upL]; _now.R[_upR] = Exp(new Vector3(-_flinch.X * 0.5f, 0f, -MathF.Abs(_flinch.X) * 0.5f)) * _now.R[_upR]; }
            if (Exertion > 0.05f || air != 0f) { _now.R[_clL] = Exp(new Vector3(0f, 0f, air * 0.9f)) * _now.R[_clL]; _now.R[_clR] = Exp(new Vector3(0f, 0f, -air * 0.9f)) * _now.R[_clR]; }
            if (Fine) Gaze(dt);
            Mouth(dt);
        }

        static float Key(float p, ReadOnlySpan<float> k)
        {   // k = place, value, place, value...: smoothly from one to the next
            if (p <= k[0]) return k[1]; for (int i = 2; i < k.Length; i += 2) if (p <= k[i]) { float t = (p - k[i - 2]) / (k[i] - k[i - 2]); t = t * t * (3f - 2f * t); return k[i - 1] + (k[i + 1] - k[i - 1]) * t; } return k[^1];
        }

        float _armsFree = 1f, _airP, _airRun;
        float _airW, _airT;  // how much of them is in the air pose, how long they have been up

        /// <summary>Off the ground and back on it. The joints are set here in degrees a leg can really do, by where they are in
        /// the leap (0 taking off .. 0.5 at the top .. 1 about to land): the back leg pushes off straight and folds behind,
        /// the front knee drives up and then reaches for the ground; from standing both legs push, tuck a little and
        /// stretch out again. (2026-12-26: turns were added on top of a recorded crouch: knees folded to 167 degrees.)</summary>
        void Weight(float dt, Vector3 flat)
        {
            bool up = Afloat && _mode == Mode.Hold && _clip != null && _clip.Name.EndsWith("jump_air");
            if (up && !_wasUp) { _leapSide = -_leapSide; _airT = 0f; }
            if (_act != null && !_actUpper && IsFall(_act.Name)) up = false;  // (a roll, a fall, a knock have their own way through the air)
            _airW = up ? MathF.Min(_airW + dt / 0.13f, 1f) : MathF.Max(_airW - dt / 0.10f, 0f);
            if (up) { _airT += dt; _fallen = MathF.Max(_fallen, -Velocity.Y); }
            if (_airW > 0f)
            {
                if (up) { _airP = Math.Clamp(0.5f - Velocity.Y / 13f, 0f, 1f); _airRun = Math.Clamp((flat.Length() - 1.2f) / 3.2f, 0f, 1f); }  // (once down, out of the pose they landed in: the fall ending at once threw the knees up for a frame)
                const float D = MathF.PI / 180f; float p = _airP, run = _airRun, ease = _airW * _airW * (3f - 2f * _airW), long_ = Math.Clamp((_airT - 0.9f) / 0.5f, 0f, 1f), pedal = MathF.Sin(_airT * 5.2f) * 16f * long_;
                float leadHip = Key(p, stackalloc float[] { 0f, 48f, 0.3f, 60f, 0.6f, 46f, 1f, 27f }), leadKnee = Key(p, stackalloc float[] { 0f, 74f, 0.3f, 62f, 0.6f, 34f, 1f, 13f }), backHip = Key(p, stackalloc float[] { 0f, -24f, 0.3f, -18f, 0.6f, -4f, 1f, 6f }), backKnee = Key(p, stackalloc float[] { 0f, 10f, 0.3f, 48f, 0.6f, 62f, 1f, 46f });
                float hip = Key(p, stackalloc float[] { 0f, -5f, 0.25f, 16f, 0.5f, 27f, 0.8f, 21f, 1f, 13f }), knee = Key(p, stackalloc float[] { 0f, 7f, 0.25f, 34f, 0.5f, 47f, 0.8f, 32f, 1f, 17f }), toes = Key(p, stackalloc float[] { 0f, 38f, 0.35f, 22f, 0.75f, 12f, 1f, 2f });
                float L(float a, float b, float t) => a + (b - a) * t; bool left = _leapSide > 0f;
                (int th, int ca, int fo) lead = left ? (_thL, _caL, _foL) : (_thR, _caR, _foR), back = left ? (_thR, _caR, _foR) : (_thL, _caL, _foL);
                void Set(int b, Quaternion q) => _now.R[b] = MotionLibrary.Blend(_now.R[b], q, ease);
                Quaternion Rx(float deg) => Exp(new Vector3(deg * D, 0f, 0f));
                Set(lead.th, Rx(-(L(hip + 3f, leadHip, run) + pedal))); Set(lead.ca, Rx(L(knee + 5f, leadKnee, run) + MathF.Abs(pedal) * 0.6f)); Set(lead.fo, Rx(L(toes, toes * 0.5f, run)));
                Set(back.th, Rx(-(L(hip - 3f, backHip, run) - pedal))); Set(back.ca, Rx(L(knee - 4f, backKnee, run) + MathF.Abs(pedal) * 0.6f)); Set(back.fo, Rx(L(toes, toes * 0.9f, run)));
                // arms: against the legs on the run; from standing they swing up with the push and out for balance coming down
                float swing = Key(p, stackalloc float[] { 0f, 62f, 0.4f, 44f, 0.8f, 18f, 1f, 6f }), outward = Key(p, stackalloc float[] { 0f, 14f, 0.5f, 30f, 1f, 38f }) + 10f * long_, elbow = Key(p, stackalloc float[] { 0f, 48f, 0.5f, 38f, 1f, 30f });
                void Arm(int upper, int lower, float side, float fwd, float bent)
                {   // rest = out at the side; brought down, held `outward`, swung forward, bent at the elbow
                    var lie = Exp(new Vector3(0f, 0f, side * (outward - 44f) * D)); Set(upper, Rx(-fwd) * lie); var hinge = Vector3.Transform(Vector3.UnitX, Quaternion.Inverse(lie)); Set(lower, Exp(hinge * (-bent * D)));
                }
                // a blow struck up there, a guard, somebody over the shoulder: the arms are busy, only the legs leap
                _armsFree += ((_act != null || _stanceWeight > 0.3f ? 0f : 1f) - _armsFree) * (1f - MathF.Exp(-dt * 18f)); float whole = ease; ease *= _armsFree;
                float foreL = left ? -34f : 46f, foreR = left ? 46f : -34f; Arm(_upL, _loL, 1f, L(swing, foreL, run), L(elbow, 62f, run)); Arm(_upR, _loR, -1f, L(swing, foreR, run), L(elbow, 62f, run));
                Set(_s1, Rx(L(Key(p, stackalloc float[] { 0f, -4f, 0.4f, 7f, 1f, 9f }), 11f, run)));
            }
            else _armsFree = 1f;
            if (!up && _fallen > 0f)
            {
                if (!Afloat) _sinkV = Math.Clamp(_fallen * (flat.Length() < 1.5f ? 0.78f : 0.42f), 0.6f, 6.5f);  // the knees take it: more when all of it is downward
                _fallen = 0f;
            }
            _wasUp = up;
            float w = 2.1f * 2f * MathF.PI; int n = dt > 0.02f ? 3 : 1; float h = dt / n;  // a spring that gives and comes back once
            for (int i = 0; i < n; i++) { _sinkV += (-_sink * (w * w) - _sinkV * (2f * 0.72f * w)) * h; _sink += _sinkV * h; }
            _sink = Math.Clamp(_sink, -0.02f, 0.40f);
            if (_sink > 0.004f) { _now.R[_s1] = Exp(new Vector3(_sink * 1.1f, 0f, 0f)) * _now.R[_s1]; _now.R[_neck] = Exp(new Vector3(-_sink * 0.7f, 0f, 0f)) * _now.R[_neck]; }
        }

        /// <summary>World turn of a bone in the model's own space, from the pose so far.</summary>
        Quaternion Turned(int b)
        {
            var q = Quaternion.Identity;
            for (int i = b; i >= 0; i = _parent[i]) q = _now.R[i] * q;
            return q;
        }

        void Gaze(float dt)
        {
            Vector2 aim = Vector2.Zero; bool on = false;
            var chest = Turned(_s3);
            if (Looking)
            {
                var eye = new Vector3(0f, 0f, 0f);
                for (int i = _headB; i >= 0; i = _parent[i]) eye += _off[i];
                eye.Y += 0.06f;
                var to = Vector3.Transform(Look - At, Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw)) - eye;
                var f = Vector3.Transform(to, Quaternion.Inverse(chest));  // as the chest sees it
                float yaw = MathF.Atan2(f.X, f.Z), pitch = MathF.Atan2(-f.Y, MathF.Sqrt(f.X * f.X + f.Z * f.Z));
                if (MathF.Abs(yaw) < 2.0f && to.LengthSquared() > 0.04f) { aim = new Vector2(Math.Clamp(yaw, -1.35f, 1.35f), Math.Clamp(pitch, -0.7f, 0.7f)); on = true; }
            }
            // the head goes most of the way and takes its time; it keeps what the recorded head was doing when there is nothing to look at
            var turn = on ? aim * new Vector2(0.78f, 0.72f) * LookPull : Vector2.Zero;
            Follow(ref _head, ref _headV, turn, on ? 0.13f : 0.26f, dt);
            float follow = on ? Math.Clamp(LookPull, 0f, 1f) : 0f;
            if (follow > 0f) { _now.R[_headB] = MotionLibrary.Blend(_now.R[_headB], Quaternion.Identity, follow * 0.55f); _now.R[_neck] = MotionLibrary.Blend(_now.R[_neck], Quaternion.Identity, follow * 0.35f); }
            if (_head.LengthSquared() > 1e-6f)
            {
                float far = MathF.Max(MathF.Abs(_head.X) - 0.6f, 0f) * MathF.Sign(_head.X);
                if (far != 0f) _now.R[_s3] = Exp(new Vector3(0f, far * 0.5f, 0f)) * _now.R[_s3];
                _now.R[_neck] = Exp(new Vector3(_head.Y * 0.35f, (_head.X - far * 0.5f) * 0.4f, 0f)) * _now.R[_neck];
                _now.R[_headB] = Exp(new Vector3(_head.Y * 0.65f, (_head.X - far * 0.5f) * 0.6f, -_head.X * 0.05f)) * _now.R[_headB];
            }
            // eyes: there first, and never quite still
            _wanderIn -= dt;
            if (_wanderIn <= 0f)
            {
                _wanderIn = on ? Rnd(0.5f, 1.8f) : Rnd(0.8f, 3.2f);
                _wander = on ? new Vector2(Rnd(-0.05f, 0.05f), Rnd(-0.04f, 0.03f)) : new Vector2(Rnd(-0.30f, 0.30f), Rnd(-0.06f, 0.12f));
            }
            var eyes = on ? aim - _head + _wander : _wander;
            eyes = Vector2.Clamp(eyes, new Vector2(-0.52f, -0.32f), new Vector2(0.52f, 0.36f));
            _eyes += (eyes - _eyes) * (1f - MathF.Exp(-dt * 45f));
            var q = Exp(new Vector3(_eyes.Y, _eyes.X, 0f));
            _now.R[_eyeL] = q; _now.R[_eyeR] = q;
        }

        void Mouth(float dt)
        {
            _blinkIn -= dt;
            if (_blinkIn <= 0f) { _blinkIn = Rnd(1.8f, 6.5f) * (Fear > 0.4f ? 0.6f : 1f); if (_rng.NextDouble() < 0.12) _blinkIn = 0.28f; _blink = 1f; }
            _blink = MathF.Max(_blink - dt / 0.17f, 0f);
            float lid = _blink > 0f ? MathF.Sin(MathF.Min((1f - _blink) * 1.35f, 1f) * MathF.PI) : 0f;
            float jaw = 0f, round = 0f;
            if (_talk > 0f)
            {
                _talk -= dt; _talkT += dt;
                float beat = MathF.Sin(_talkT * 27f + 2.1f * MathF.Sin(_talkT * 6.3f)) * 0.5f + 0.5f, word = MathF.Sin(_talkT * 7.1f + 1.7f * MathF.Sin(_talkT * 2.3f)) * 0.5f + 0.5f;
                jaw = beat * (0.10f + 0.34f * word); round = MathF.Max(MathF.Sin(_talkT * 11f + 3f * MathF.Sin(_talkT * 3.1f)), 0f) * 0.45f;
            }
            _mouth += (jaw - _mouth) * (1f - MathF.Exp(-dt * 30f)); _round += (round - _round) * (1f - MathF.Exp(-dt * 22f));
            var f = _now.F;
            Face[0] = Math.Clamp(MathF.Max(f[0], lid), 0f, 1f);
            Face[1] = Math.Clamp(Smile * 0.35f + Anger * 0.45f, 0f, 1f);
            Face[2] = Math.Clamp(f[1] * 0.7f + _mouth + Fear * 0.10f + Exertion * 0.10f, 0f, 1f);
            Face[3] = Math.Clamp(f[2] * 0.8f + Smile * 0.7f, 0f, 1f);
            Face[4] = Math.Clamp(f[3] * 0.8f + Frown * 0.6f + Anger * 0.25f, 0f, 1f);
            Face[5] = Math.Clamp(f[4] * 0.45f + _round, 0f, 1f);
            Face[6] = Math.Clamp(f[5] + Fear * 0.6f, 0f, 1f);
            Face[7] = Math.Clamp(Frown * 0.6f + Fear * 0.7f, 0f, 1f);
            Face[8] = Math.Clamp(f[6] + Anger * 0.9f, 0f, 1f);
            Face[9] = Math.Clamp(Anger * 0.45f, 0f, 1f);
        }

        /// <summary>The part of a turn that goes round `axis`.</summary>
        static Quaternion Twist(Quaternion q, Vector3 axis)
        {
            float d = q.X * axis.X + q.Y * axis.Y + q.Z * axis.Z;
            var t = new Quaternion(axis.X * d, axis.Y * d, axis.Z * d, q.W);
            return t.LengthSquared() < 1e-9f ? Quaternion.Identity : Quaternion.Normalize(t);
        }

        void Twists()
        {
            if (_twistLL < 0) return;
            Local[_twistLL] = Twist(Local[_haL], Vector3.Normalize(_off[_haL])); Local[_twistLR] = Twist(Local[_haR], Vector3.Normalize(_off[_haR]));
            Local[_twistUL] = Quaternion.Inverse(Twist(Local[_upL], Vector3.Normalize(_off[_loL]))); Local[_twistUR] = Quaternion.Inverse(Twist(Local[_upR], Vector3.Normalize(_off[_loR])));
        }

        /// <summary>Uneven ground: the hips sink to the lower foot, the other knee bends.</summary>
        void Feet(float dt)
        {
            // up a hill they lean into it and lift their knees, down it they sit back (2026-12-30); how steep: how fast the ground under them rises
            float rise = _first || Afloat || _wasUp ? 0f : Math.Clamp((At.Y - _groundY) / dt, -4f, 4f); _groundY = At.Y;
            float want = _mode == Mode.Move && _speed > 0.6f ? Math.Clamp(rise / MathF.Max(_speed, 1f), -0.7f, 0.7f) : 0f; _grade += (want - _grade) * (1f - MathF.Exp(-dt * 5f));
            if (MathF.Abs(_grade) > 0.03f && (_act == null || _actUpper))
            {
                float tip = _grade > 0f ? _grade * 0.42f : _grade * 0.22f; var lean = Quaternion.CreateFromAxisAngle(Vector3.UnitX, tip * 0.5f);
                Local[_s1] = Quaternion.Normalize(lean * Local[_s1]); Local[_s2] = Quaternion.Normalize(lean * Local[_s2]); Local[_neck] = Quaternion.Normalize(Quaternion.CreateFromAxisAngle(Vector3.UnitX, -tip * 0.6f) * Local[_neck]);
                if (_grade > 0.05f)
                {
                    float hl = FootAt(_thL, _caL, _foL).Y, hr = FootAt(_thR, _caR, _foR).Y, apart = MathF.Abs(hl - hr); // the foot in the air goes higher
                    if (apart > 0.02f) { if (hl > hr) Raise(_thL, _caL, _foL, apart * _grade * 1.1f); else Raise(_thR, _caR, _foR, apart * _grade * 1.1f); }
                }
            }
            float l = Uneven ? Math.Clamp(GroundL, -0.45f, 0.45f) : 0f, r = Uneven ? Math.Clamp(GroundR, -0.45f, 0.45f) : 0f, k = 1f - MathF.Exp(-dt * 11f);
            _legL += (l - _legL) * k; _legR += (r - _legR) * k;
            float low = MathF.Min(MathF.Min(_legL, _legR), 0f); _drop += (-low - _drop) * k;
            float a = _legL + _drop + MathF.Max(_sink, 0f), b = _legR + _drop + MathF.Max(_sink, 0f);
            if (a > 0.004f) Raise(_thL, _caL, _foL, a);
            if (b > 0.004f) Raise(_thR, _caR, _foR, b);
        }

        /// <summary>Hands on something (a ship's wheel): where each hand goes, in the model's own space. Grip 0 = the arms do as they like.</summary>
        public Vector3 HandL, HandR; public float Grip; float _grip;

        void Hands(float dt)
        {
            _grip += (Grip - _grip) * (1f - MathF.Exp(-dt * 8f)); if (_grip < 0.02f) return;
            var hips = _off[_pelvis] + _now.P * _legs + new Vector3(0f, Lift - _drop - _sink, 0f);
            Arm(_clL, _upL, _loL, _haL, HandL - hips, 1f, _grip); Arm(_clR, _upR, _loR, _haR, HandR - hips, -1f, _grip);
        }

        // ---- what they hold (2026-12-30): every kind of thing has its own way to be carried, and the fingers close round it
        /// <summary>0 nothing, 1 blade or short tool, 2 pole (upright), 3 long gun (across the body, both hands), 4 over the shoulder, 5 pistol, 6 hangs from the fist.</summary>
        public int Carried; /// <summary>How thick the thing is where they hold it (radius, metres).</summary>
        public float Thick = 0.018f;
        readonly string[] _bones; int _was; float _fist, _carry, _left; float _shaftAt = 0.38f;
        readonly Vector3[] _fing = new Vector3[2], _thumb = new Vector3[2], _palm = new Vector3[2], _fistAt = new Vector3[2];
        int[][] _digits;  // hand 0 right, 1 left: thumb 1..3, index 1..3, middle, ring, pinky
        readonly Vector3[] _digitAx = new Vector3[30];

        void Palms(Vector3[] j)
        {
            string[] names = { "thumb", "index", "middle", "ring", "pinky" };
            if (_digits == null) { _digits = new[] { new int[15], new int[15] }; for (int s = 0; s < 2; s++) for (int d = 0; d < 15; d++) _digits[s][d] = Array.IndexOf(_bones, $"{names[d / 3]}_0{d % 3 + 1}{(s == 0 ? "_r" : "_l")}"); }
            for (int s = 0; s < 2; s++)
            {
                var h = j[s == 0 ? _haR : _haL]; var ix = j[_digits[s][3]]; var mid = (j[_digits[s][6]] + ix) * 0.5f;
                var f = Vector3.Normalize(mid - h); var t = ix - j[_digits[s][12]]; t = Vector3.Normalize(t - f * Vector3.Dot(t, f)); var p = Vector3.Cross(f, t) * (s == 0 ? -1f : 1f);
                _fing[s] = f; _thumb[s] = t; _palm[s] = p; _fistAt[s] = mid - h - f * 0.010f + p * 0.030f;
                for (int d = 0; d < 15; d++)
                {
                    int a = _digits[s][d], b = d % 3 < 2 ? _digits[s][d + 1] : a, from = d % 3 < 2 ? a : _digits[s][d - 1]; var way = Vector3.Normalize(j[b] - j[from]);
                    _digitAx[s * 15 + d] = Vector3.Normalize(Vector3.Cross(way, d < 3 ? p + f * 0.35f : p));
                }
            }
        }

        /// <summary>How a bone is turned and where it is, counted from the hips.</summary>
        (Quaternion q, Vector3 at) From(int bone)
        {
            Span<int> chain = stackalloc int[14]; int n = 0; for (int i = bone; i >= 0 && i != _pelvis; i = _parent[i]) chain[n++] = i;
            var q = Local[_pelvis]; var at = Vector3.Zero; for (int k = n - 1; k >= 0; k--) { at += Vector3.Transform(_off[chain[k]], q); q *= Local[chain[k]]; }
            return (q, at);
        }

        /// <summary>The thing in the right hand: where the fist is (from the hips) and which way it runs (a barrel along the fingers, all else up out of the fist).</summary>
        public (Vector3 at, Vector3 way) Held { get { var (q, at) = From(_haR); return (at + Vector3.Transform(_fistAt[0], q), Vector3.Transform(Carried is 3 or 5 ? _fing[0] : _thumb[0], q)); } }

        void Holding(float dt)
        {
            float Ease(float v, float to, float rate) => v + (to - v) * (1f - MathF.Exp(-dt * rate));
            if (Carried != 0 && Carried != _was) { if (_carry > 0.3f) _carry = 0.3f; _was = Carried; }
            _fist = Ease(_fist, Carried != 0 ? 1f : 0f, 14f); if (_fist < 0.01f) { _carry = _left = 0f; return; }
            bool free = Carried != 0 && _act == null && _mode != Mode.Hold && _stanceName == "" && !Afloat && _grip < 0.02f && !(_rest is "fists" or "blade" or "gun");
            _carry = Ease(_carry, free && _was != 6 ? 1f : 0f, free ? 6f : 16f);
            if (_carry > 0.01f)
            {
                // where the hand goes from the shoulder, which way the thing points, and which way the rest of the hand looks (x: their left)
                bool move = _was is 2 or 3 or 4; Vector3 to, way, other; float run = Math.Clamp((_speed - 2.5f) / 2.5f, 0f, 1f);
                switch (_was)
                {
                    case 2: to = new Vector3(-0.07f, -0.33f, 0.27f); way = new Vector3(0.02f, 1f, 0.10f + 0.35f * run); other = new Vector3(0.55f, 0f, 0.83f); break;
                    case 3: to = new Vector3(0.05f, -0.43f, 0.19f); way = new Vector3(0.62f, 0.72f, 0.20f); other = new Vector3(-0.3f, 0.1f, 0.9f); break;
                    case 4: to = new Vector3(0.02f, -0.27f, 0.22f); way = new Vector3(-0.10f, 0.40f, -0.24f); other = new Vector3(0.6f, 0.3f, 0.7f); break;
                    case 5: to = default; way = new Vector3(0.03f, -0.86f, 0.5f); other = new Vector3(0f, 0.5f, 0.86f); break;
                    default: to = default; way = new Vector3(0.10f, -0.42f - 0.2f * run, 0.90f); other = new Vector3(0.25f, -0.9f, -0.35f); break;
                }
                if (move) Arm(_clR, _upR, _loR, _haR, From(_upR).at + to * _legs - Vector3.Transform(_fistAt[0], From(_haR).q) * 0.4f, -1f, _carry);
                way = Vector3.Normalize(way); other = Vector3.Normalize(other - way * Vector3.Dot(other, way)); bool gun = _was is 3 or 5;
                var want = Frame(gun ? other : way, gun ? way : other) * Quaternion.Inverse(Frame(_thumb[0], _fing[0])); var above = From(_loR).q; var own = above * Local[_haR];
                float w = _carry; if (!move) { float turn = 2f * MathF.Acos(MathF.Min(MathF.Abs(Quaternion.Dot(own, want)), 1f)); w *= MathF.Min(1f, 0.9f / MathF.Max(turn, 0.01f)); }  // (a wrist only bends so far)
                Local[_haR] = Quaternion.Normalize(Quaternion.Inverse(above) * MotionLibrary.Blend(own, want, w));
            }
            // the other hand takes hold too, where it belongs on a long gun, else wherever it is near the shaft
            float pull = 0f;
            if (_was is 2 or 3 or 4 && Carried != 0 && !Afloat)
            {
                var (at, way) = Held; var (lq, la) = From(_haL); var palm = la + Vector3.Transform(_fistAt[1], lq); float along = Vector3.Dot(palm - at, way);
                if (_was == 3) { along = 0.36f; pull = 1f; }
                else if (_carry < 0.5f) { along = along < 0f ? Math.Clamp(along, -0.55f, -0.16f) : Math.Clamp(along, 0.16f, 0.8f); pull = 1f - Math.Clamp(((at + way * along - palm).Length() - 0.28f) / 0.2f, 0f, 1f); }
                var spot = at + way * (_shaftAt = Ease(_shaftAt, along, 10f)); var sh = From(_upL).at; float reach = _off[_loL].Length() + _off[_haL].Length();
                pull *= 1f - Math.Clamp(((spot - sh).Length() - reach) / 0.12f, 0f, 1f);
                _left = Ease(_left, pull, 9f);
                if (_left > 0.02f)
                {
                    // the palm lies under the shaft, the thumb along it
                    var thumb = Vector3.Normalize(way); var reachTo = Vector3.Normalize(spot - sh); var f = reachTo - thumb * Vector3.Dot(reachTo, thumb); f = f.LengthSquared() > 1e-4f ? Vector3.Normalize(f) : Vector3.UnitZ;
                    var want = Frame(thumb, f) * Quaternion.Inverse(Frame(_thumb[1], _fing[1]));
                    Arm(_clL, _upL, _loL, _haL, spot - Vector3.Transform(_fistAt[1], want), 1f, _left);
                    var above = From(_loL).q; Local[_haL] = Quaternion.Normalize(Quaternion.Inverse(above) * MotionLibrary.Blend(above * Local[_haL], want, _left));
                }
            }
            else _left = Ease(_left, 0f, 9f);
            if (!Fine) return;
            Close(0, _fist, Thick); if (_left > 0.02f) Close(1, _left, Thick);
        }

        static Quaternion Frame(Vector3 up, Vector3 fwd) { var x = Vector3.Cross(up, fwd); return Quaternion.Normalize(Quaternion.CreateFromRotationMatrix(new Matrix4x4(x.X, x.Y, x.Z, 0f, up.X, up.Y, up.Z, 0f, fwd.X, fwd.Y, fwd.Z, 0f, 0f, 0f, 0f, 1f))); }

        static readonly float[] CURL = { 0.35f, 0.55f, 0.55f, 1.05f, 1.50f, 0.85f };  // thumb, then fingers: root, middle, tip (radians, round something thin)
        void Close(int hand, float w, float thick)
        {
            float k = Math.Clamp(1.12f - thick * 9f, 0.55f, 1.05f);
            for (int d = 0; d < 15; d++) { int b = _digits[hand][d]; if (b < 0 || b >= _n) continue; float a = CURL[d < 3 ? d : 3 + d % 3] * k; Local[b] = MotionLibrary.Blend(Local[b], Quaternion.CreateFromAxisAngle(_digitAx[hand * 15 + d], a), w); }
        }

        /// <summary>One arm to a point: shoulder and elbow worked out, the elbow hanging down and a little out.</summary>
        void Arm(int cl, int up, int lo, int ha, Vector3 to, float side, float weight)
        {
            var q = Quaternion.Identity; var at = Vector3.Zero; Span<int> chain = stackalloc int[12]; int n = 0;
            for (int i = up; i >= 0 && i != _pelvis; i = _parent[i]) chain[n++] = i;
            q = Local[_pelvis]; for (int k = n - 1; k >= 0; k--) { at += Vector3.Transform(_off[chain[k]], q); if (k > 0) q *= Local[chain[k]]; }
            var above = q; var u = above * Local[up]; var l = u * Local[lo]; var h = l * Local[ha];
            float l1 = _off[lo].Length(), l2 = _off[ha].Length(); var goal = to - at; float dist = Math.Clamp(goal.Length(), 0.12f, (l1 + l2) * 0.985f); var ax = Vector3.Normalize(goal);
            var hint = new Vector3(side * 0.45f, -1f, -0.35f); var bend = Vector3.Normalize(hint - ax * Vector3.Dot(hint, ax));
            float x = (dist * dist + l1 * l1 - l2 * l2) / (2f * dist), y = MathF.Sqrt(MathF.Max(l1 * l1 - x * x, 0f)); var elbow = ax * x + bend * y; var hand = ax * dist;
            var u2 = Between(Vector3.Transform(_off[lo], u), elbow) * u; var l2q = Between(Vector3.Transform(_off[ha], u2 * Local[lo]), hand - elbow) * (u2 * Local[lo]);
            Local[up] = MotionLibrary.Blend(Local[up], Quaternion.Normalize(Quaternion.Inverse(above) * u2), weight); Local[lo] = MotionLibrary.Blend(Local[lo], Quaternion.Normalize(Quaternion.Inverse(u2) * l2q), weight);
        }

        void Raise(int th, int ca, int fo, float up, Vector3 aside = default)
        {
            var g0 = Local[_pelvis]; var t = g0 * Local[th]; var c = t * Local[ca]; var f = c * Local[fo];
            var d1 = Vector3.Transform(_off[ca], t); var d2 = Vector3.Transform(_off[fo], c);
            var to = d1 + d2 + new Vector3(0f, up, 0f) + aside; float l1 = _off[ca].Length(), l2 = _off[fo].Length(), dist = Math.Clamp(to.Length(), 0.15f, (l1 + l2) * 0.999f);
            if (aside != default) { float own = (d1 + d2).Length(), full = l1 + l2; dist = MathF.Min(dist, MathF.Max(own, full * 0.975f)); dist = MathF.Min(dist, own + (full - own) * 0.5f + 0.001f); }  // (a leg pulled straight snaps at the knee)
            var ax = Vector3.Normalize(to); var bend = d1 - ax * Vector3.Dot(d1, ax);
            if (aside != default) bend += Vector3.Transform(Vector3.UnitZ, g0) * 0.015f;  // (a leg nearly straight: the knee knows which way is forward)
            if (bend.LengthSquared() < 1e-6f) bend = Vector3.Transform(Vector3.UnitZ, g0);
            bend = Vector3.Normalize(bend);
            float x = (dist * dist + l1 * l1 - l2 * l2) / (2f * dist), y = MathF.Sqrt(MathF.Max(l1 * l1 - x * x, 0f));
            var knee = ax * x + bend * y; var foot = ax * dist;
            var t2 = Between(d1, knee) * t; var c2 = Between(Vector3.Transform(_off[fo], c), foot - knee) * c;
            Local[th] = Quaternion.Normalize(Quaternion.Inverse(g0) * t2); Local[ca] = Quaternion.Normalize(Quaternion.Inverse(t2) * c2); Local[fo] = Quaternion.Normalize(Quaternion.Inverse(c2) * f);
        }

        // ---- a foot that stands, stands (2026-12-30: nothing held it, so every sole slid a little on every step, most in starts, stops and turns)
        /// <summary>Off = as it was (only to measure).</summary>
        public static bool FootLock = true;
        float _grade, _groundY;
        /// <summary>How steep it goes for them now: 0.5 = half a metre up for each metre on.</summary>
        public float Grade => _grade;
        readonly Vector3[] _foot = new Vector3[2], _spot = new Vector3[2], _hold2 = new Vector3[2]; readonly bool[] _stands = new bool[2]; bool _feetKnown; float _yawWas, _sole = -1f, _rise;

        Vector3 FootAt(int th, int ca, int fo)
        {
            var g = Local[_pelvis]; var p = Hips + Vector3.Transform(_off[th], g); g *= Local[th]; p += Vector3.Transform(_off[ca], g); g *= Local[ca]; return p + Vector3.Transform(_off[fo], g);
        }

        void Planted(float dt)
        {
            if (!FootLock || !Fine) { _feetKnown = false; _hold2[0] = _hold2[1] = Vector3.Zero; return; }
            _rise = Low ? 0.4f : _rise - dt; bool may = !Afloat && !Strafe && _rise <= 0f && !_wasUp && (_act == null || _actUpper || _turning) && (_mode != Mode.Hold);
            // the ground runs away under the body: where a spot on it has gone in the body's own space since the last step
            var back = Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw); var turned = Quaternion.CreateFromAxisAngle(Vector3.UnitY, _yawWas - ModelYaw);
            var run = Vector3.Transform(new Vector3(Velocity.X, 0f, Velocity.Z), back) * dt;
            for (int k = 0; k < 2; k++)
            {
                int th = k == 0 ? _thL : _thR, ca = k == 0 ? _caL : _caR, fo = k == 0 ? _foL : _foR;
                var at = FootAt(th, ca, fo); float leg = _off[ca].Length() + _off[fo].Length();
                if (_sole < 0f) _sole = leg * 0.10f;
                if (_feetKnown)
                {
                    var spot = Vector3.Transform(_foot[k], turned) - run; float slides = MathF.Sqrt((at.X - spot.X) * (at.X - spot.X) + (at.Z - spot.Z) * (at.Z - spot.Z)) / dt;
                    float up = at.Y - (k == 0 ? _legL : _legR) - Lift;
                    _spot[k] = Vector3.Transform(_spot[k], turned) - run;
                    var off = _spot[k] - at; off.Y = 0f; float far = off.Length(), most = leg * (0.16f + 0.03f * MathF.Min(_speed, 4f));
                    if (_stands[k]) { if (!may || up > _sole + leg * 0.11f || far > most || slides > 1.1f + _speed * 0.55f) _stands[k] = false; }
                    else if (may && up < _sole + leg * 0.055f && slides < 0.55f + _speed * 0.28f) { _stands[k] = true; _spot[k] = at + _hold2[k]; off = _hold2[k]; }
                    var goal = _stands[k] ? new Vector3(off.X, 0f, off.Z) : _hold2[k] * MathF.Exp(-dt * 11f);
                    var by = goal - _hold2[k]; float step = by.Length(), fast = (0.9f + _speed * 1.25f) * dt; if (step > fast) by *= fast / step;  // (never a jerk of the knee)
                    _hold2[k] += by;
                }
                _foot[k] = at;
                if (_hold2[k].LengthSquared() > 1e-6f) Raise(th, ca, fo, 0f, _hold2[k]);
            }
            _feetKnown = true; _yawWas = ModelYaw;
        }

        static Quaternion Between(Vector3 a, Vector3 b)
        {
            a = Vector3.Normalize(a); b = Vector3.Normalize(b); var c = Vector3.Cross(a, b); float w = 1f + Vector3.Dot(a, b);
            return w < 1e-5f ? Quaternion.Identity : Quaternion.Normalize(new Quaternion(c.X, c.Y, c.Z, w));
        }

        /// <summary>The air on them, as they feel it (model space, m/s: the wind in its gusts, their own speed against it, a jerk of the body), and how far the loose cloth has fluttered: for the cloth's shader.</summary>
        public Vector3 AirOn; public float Flap;
        float _gustT; Vector3 _jerk;

        /// <summary>Skirts, coat tails and plaits: strings that lag behind the body, never go through a leg, and catch the wind.</summary>
        void Cloth(float dt, Vector3 flat)
        {
            if (_skirt < 0) return;
            var unturn = Quaternion.CreateFromAxisAngle(Vector3.UnitY, -ModelYaw);
            var v = _hipsKnown ? (Hips - _oldHips) / dt : Vector3.Zero; _oldHips = Hips; _hipsKnown = true;
            var move = Vector3.Transform(flat, unturn) + v * 0.5f; _hipVel += (move - _hipVel) * (1f - MathF.Exp(-dt * 10f));
            _gustT += dt; float g = 1f + 0.42f * MathF.Sin(_gustT * 0.83f + _breathSeed) * MathF.Sin(_gustT * 0.31f + _breathSeed * 1.7f) + 0.25f * MathF.Sin(_gustT * 2.17f + _breathSeed * 2.3f) * MathF.Sin(_gustT * 1.27f);
            var was = _hipVelOld; _hipVelOld = _hipVel; _jerk += ((_hipVel - was) / dt - _jerk) * (1f - MathF.Exp(-dt * 14f));
            var air = Vector3.Transform(Wind, unturn) * (12f * g) - _hipVel;
            AirOn = air - Vector3.Clamp(_jerk * 0.22f, new Vector3(-5f), new Vector3(5f)); Flap = (Flap + dt * (0.6f + 0.95f * AirOn.Length())) % 256f;
            var drag = air * (0.35f + air.Length() * 0.16f);  // (cloth feels the square of the wind)
            var hip = Local[_pelvis]; var down = Vector3.Transform(-Vector3.UnitY, Quaternion.Inverse(hip));  // cloth hangs straight down whatever the hips do
            var tl = Vector3.Transform(_off[_caL], Local[_thL]); var tr = Vector3.Transform(_off[_caR], Local[_thR]);
            var cl = Vector3.Transform(_off[_foL], Local[_thL] * Local[_caL]); var cr = Vector3.Transform(_off[_foR], Local[_thR] * Local[_caR]);
            for (int i = 0; i < 8; i++)
            {
                float a = 2f * MathF.PI * (i + 0.5f) / 8f; var d = new Vector3(MathF.Sin(a), 0f, MathF.Cos(a));
                float hang = MathF.Atan2(Vector3.Dot(down, d), -down.Y);
                // wool and linen are heavy: a breeze stirs them, a gale lifts them a hand's breadth, and they always hang from the hip
                float goal = hang + Math.Clamp(Vector3.Dot(drag, d) * 0.019f, -0.10f, 0.30f);
                var x = new Vector2(_swing[i].X, _swing[i].Y); var vel = _swingV[i];
                float w = 2f * MathF.PI * 1.25f;
                vel.X += ((goal - x.X) * w * w - vel.X * 2f * 0.62f * w) * dt; x.X += vel.X * dt;
                float goal2 = (goal - x.X) * 0.8f + Math.Clamp(-vel.X * 0.06f, -0.4f, 0.4f);
                vel.Y += ((goal2 - x.Y) * w * w * 1.3f - vel.Y * 2f * 0.62f * w) * dt; x.Y += vel.Y * dt;
                // the legs push it out: each string minds the leg on its side, the ones in the middle both
                float left = Math.Clamp(0.5f + d.X * 1.6f, 0f, 1f);
                float pushL = MathF.Atan2(Vector3.Dot(tl, d) + 0.035f, MathF.Max(-tl.Y, 0.02f)), pushR = MathF.Atan2(Vector3.Dot(tr, d) + 0.035f, MathF.Max(-tr.Y, 0.02f));
                float min = MathF.Max(left > 0.05f ? pushL - (1f - left) * 0.5f : -9f, left < 0.95f ? pushR - left * 0.5f : -9f);
                if (x.X < min) { x.X = min; vel.X = MathF.Max(vel.X, 0f); }
                x.X = Math.Clamp(x.X, -0.35f, 1.65f);
                float lowL = MathF.Atan2(Vector3.Dot(cl, d) + 0.02f, MathF.Max(-cl.Y, 0.02f)) - x.X, lowR = MathF.Atan2(Vector3.Dot(cr, d) + 0.02f, MathF.Max(-cr.Y, 0.02f)) - x.X;
                float min2 = MathF.Max(left > 0.05f ? lowL - (1f - left) * 0.6f : -9f, left < 0.95f ? lowR - left * 0.6f : -9f);
                if (x.X > 0.9f) min2 = MathF.Max(min2, -1.5f); 
                if (x.Y < min2) { x.Y = min2; vel.Y = MathF.Max(vel.Y, 0f); }
                x.Y = Math.Clamp(x.Y, -1.7f, 1.0f);
                if (!float.IsFinite(x.X + x.Y + vel.X + vel.Y)) { x = Vector2.Zero; vel = Vector2.Zero; }
                _swing[i] = x; _swingV[i] = vel;
            }
            // one cloth all round: a string can't stand out while the two beside it hang down
            Span<Vector2> even = stackalloc Vector2[8]; for (int i = 0; i < 8; i++) { var m = (_swing[(i + 7) % 8] + _swing[(i + 1) % 8]) * 0.5f; even[i] = Vector2.Max(_swing[i], _swing[i] + (m - _swing[i]) * 0.45f); }
            for (int i = 0; i < 8; i++)
            {
                float a = 2f * MathF.PI * (i + 0.5f) / 8f; var d = new Vector3(MathF.Sin(a), 0f, MathF.Cos(a)); var x = even[i];
                var axis = Vector3.Cross(-Vector3.UnitY, d);  // turning about it swings the string outward
                Local[_skirt + i * 2] = Quaternion.CreateFromAxisAngle(axis, x.X); Local[_skirt + i * 2 + 1] = Quaternion.CreateFromAxisAngle(axis, x.Y);
            }
            // a plait or the ends of a scarf behind the head
            var h = Quaternion.Inverse(Turned(_headB)); var hd = Vector3.Transform(-Vector3.UnitY, h); var ha = Vector3.Transform(air, h);
            var want = new Vector2(Math.Clamp(MathF.Atan2(hd.X, -hd.Y) + ha.X * 0.09f, -0.9f, 0.9f), Math.Clamp(MathF.Atan2(hd.Z, -hd.Y) + ha.Z * 0.09f, -1.1f, 0.12f));
            float tw = 2f * MathF.PI * 1.7f; _tailV += ((want - _tail) * (tw * tw) - _tailV * (2f * 0.35f * tw)) * dt; _tail += _tailV * dt;
            _tail = Vector2.Clamp(_tail, new Vector2(-1.2f, -1.4f), new Vector2(1.2f, 0.15f));
            if (!float.IsFinite(_tail.X + _tail.Y)) { _tail = _tailV = Vector2.Zero; }
            Local[_tailB] = Exp(new Vector3(-_tail.Y, 0f, _tail.X) * 0.6f); Local[_tailB + 1] = Exp(new Vector3(-_tail.Y, 0f, _tail.X) * 0.5f);
        }

        /// <summary>Where a bone is, in the model's space (tests, hands on things).</summary>
        public Vector3 Where(int bone)
        {
            var chain = new List<int>(); for (int i = bone; i >= 0; i = _parent[i]) chain.Add(i);
            var p = Vector3.Zero; var q = Quaternion.Identity;
            for (int k = chain.Count - 1; k >= 0; k--) { int i = chain[k]; p = i == _pelvis ? Hips : p + Vector3.Transform(_off[i], q); q *= Local[i]; }
            return p;
        }
    }
}
