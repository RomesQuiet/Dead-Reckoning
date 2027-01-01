// The bridge to the population (csharp/Sim/Population.cs, Phase 1.7 C3): everyone on every island as data.
// The game (src/view/world_gen.gd) builds it from the world, ticks it on a background thread, and asks it who's
// near the player to give them bodies (and hands their state back when the body goes). Saving keeps the people
// who matter (they remember you, or have a body that must stay); everyone else is regenerated from the seed.

using Godot;
using Godot.Collections;
using System.Collections.Generic;
using System.Linq;

public partial class PopulationBridge : RefCounted
{
    Sim.Population _made = new Sim.Population();
    System.Threading.Tasks.Task<Sim.Population> _making;  // Build() makes the people on a worker thread: the world goes on building meanwhile
    Sim.Population _pop
    {
        get
        {
            if (_making != null)
            {
                _made = _making.Result;  // (waits if it isn't done yet)
                _making = null;
            }
            return _made;
        }
    }
    readonly System.Collections.Generic.Dictionary<int, GodotObject> _bodies = new System.Collections.Generic.Dictionary<int, GodotObject>();

    public int Count => _pop.People.Count;
    /// <summary>How many are simulated as themselves (ADR-003), and the cap before the least important are cleared.</summary>
    public int KnownCount => _pop.Islands.Sum(i => i.Known.Count);
    public int KnownCap { get => _pop.KnownCap; set => _pop.KnownCap = value; }
    public bool IsKnown(int i) => _pop.People[i].Known;

    /// <summary>Notables (ADR-003 level 3): where the player was seen, their goals, the news they make.</summary>
    public void PlayerSeen(string island, double minutes) { _pop.Wait(); _pop.PlayerSeen(island, minutes); }
    public void SetGoal(int i, string goal) { _pop.Finish(); _pop.People[i].Goal = goal; }
    public void MakeNotable(int i, string goal) { _pop.Finish(); _pop.Know(_pop.People[i], _pop.People[i].Out); _pop.People[i].Notable = true; _pop.People[i].Goal = goal; }
    public void MoveTo(int i, string island) { _pop.Finish(); _pop.MoveTo(_pop.People[i], island); }
    public Array Notables()
    {
        _pop.Finish();
        var out_ = new Array();
        foreach (var p in _pop.People)
            if (p.Notable) out_.Add(p.Row);
        return out_;
    }

    /// <summary>The notables' news since the last call: [{island, text, minutes}] (the game pins it to the islands).</summary>
    public Array TakeNews()
    {
        var out_ = new Array();
        if (_pop.Busy) return out_;
        foreach (var (island, text, minutes) in _pop.News)
            out_.Add(new Dictionary { { "island", island }, { "text", text }, { "minutes", minutes } });
        _pop.News.Clear();
        return out_;
    }
    public bool Busy => _pop.Busy;

    /// <summary>The Ledger's head counts, made real (Population.Follow): moves [[from, to, rows]], targets {island: rows}.
    /// Returns [moved, born, died].</summary>
    public Array Follow(Array moves, Dictionary targets, double minutes)
    {
        var (m, t) = Moves(moves, targets);
        var (moved, born, died) = _pop.Follow(m, t, minutes);
        return new Array { moved, born, died };
    }

    /// <summary>The same, on the thread of the next Tick.</summary>
    public void FollowSoon(Array moves, Dictionary targets, double minutes)
    {
        var (m, t) = Moves(moves, targets);
        _pop.FollowSoon(m, t, minutes);
    }

    static (List<(string, string, int)>, System.Collections.Generic.Dictionary<string, int>) Moves(Array moves, Dictionary targets)
    {
        var m = new List<(string, string, int)>();
        foreach (var v in moves)
        {
            var a = v.AsGodotArray();
            m.Add((a[0].AsString(), a[1].AsString(), a[2].AsInt32()));
        }
        var t = new System.Collections.Generic.Dictionary<string, int>();
        foreach (var k in targets.Keys) t[k.AsString()] = targets[k].AsInt32();
        return (m, t);
    }

    /// <summary>How many live on an island now (rows; the dead aren't counted).</summary>
    public int CountOn(string island) => Settled().Islands.FirstOrDefault(i => i.Name == island)?.All.Count ?? 0;

    int _counted, _wanted;
    /// <summary>Is the crowd still being made, and how far is it (0..1)? For the loading bar.</summary>
    public bool Making => _making != null && !_making.IsCompleted;
    public double Progress => _wanted == 0 ? 1.0 : System.Math.Min(1.0, (double)System.Threading.Volatile.Read(ref _counted) / _wanted);

    public void Build(long seed, Dictionary spec)
    {
        _pop.Finish();
        _bodies.Clear();
        var s = new Sim.PopulationSpec
        {
            FirstNames = Strings(spec["first_names"]), LastNames = Strings(spec["last_names"]), Models = Strings(spec["models"]), FemaleNames = spec.ContainsKey("female_first_names") ? Strings(spec["female_first_names"]) : null,
            Colors = Strings(spec["colors"]), TraitNames = Strings(spec["trait_names"]), FamilyChance = spec["family_chance"].AsDouble(),
        };
        var roles = spec["roles"].AsGodotDictionary();
        foreach (var k in roles.Keys)
        {
            var r = roles[k].AsGodotDictionary();
            var rs = new Sim.RoleSpec { Coins = Doubles(r["coins"]), Wage = r["wage"].AsDouble(), Produces = r["produces"].AsString() };
            var traits = r["traits"].AsGodotDictionary();
            foreach (var t in traits.Keys)
                rs.Traits[t.AsString()] = Doubles(traits[t]);
            s.Roles[k.AsString()] = rs;
        }
        foreach (var v in spec["islands"].AsGodotArray())
        {
            var d = v.AsGodotDictionary();
            var isl = new Sim.IslandSpec { Name = d["name"].AsString(), Count = d["count"].AsInt32(), Roles = Strings(d["roles"]) };
            foreach (var sv in d["settlements"].AsGodotArray())
            {
                var sd = sv.AsGodotDictionary();
                var st = new Sim.Settlement { Island = isl.Name, X = sd["x"].AsDouble(), Z = sd["z"].AsDouble(), Radius = sd["r"].AsDouble(), Height = sd["h"].AsDouble() };
                if (sd.ContainsKey("spots"))
                    foreach (var pv in sd["spots"].AsGodotArray())
                    {
                        var pa = pv.AsGodotArray();
                        st.Spots.Add((pa[0].AsDouble(), pa[1].AsDouble()));
                    }
                isl.Settlements.Add(st);
            }
            s.Islands.Add(isl);
        }
        _counted = 0;
        _wanted = s.Islands.Where(i => i.Settlements.Count > 0 && i.Roles.Length > 0).Sum(i => i.Count);
        _making = System.Threading.Tasks.Task.Run(() => Sim.Population.Generate(seed, s, n => System.Threading.Interlocked.Add(ref _counted, n)));
    }

    /// <summary>Starts a background tick for everyone without a body. False if one is still running.</summary>
    public bool Tick(double minutes, double hours, ulong rngState, byte[] books)
    {
        if (_pop.Busy)
            return false;
        var regions = new System.Collections.Generic.Dictionary<string, Sim.Region>();
        foreach (var r in Books.Regions(books))
            regions[r.Name] = r;
        return _pop.StartStep(minutes, hours, Sim.GodotRng.FromState(rngState), regions);
    }

    public void Finish() => _pop.Finish();

    /// <summary>{island: coins} the last ticks paid out of (-) or into (+) its purse (empty while one runs).</summary>
    public Dictionary TakeDues()
    {
        var out_ = new Dictionary();
        if (_pop.Busy) return out_;
        foreach (var kv in _pop.Dues) out_[kv.Key] = kv.Value;
        _pop.Dues.Clear();
        return out_;
    }
    public double AllCoins() { _pop.Finish(); return _pop.AllCoins(); }
    Sim.Population Settled() { _pop.Finish(); return _pop; }

    /// <summary>One thorough clean-up of .NET's memory, for the end of a loading screen: what building a world leaves behind
    /// otherwise stops the game three or four times for 40-70 ms in the first seconds of play (measured 2026-12-26).</summary>
    public void Tidy()
    {
        _pop.Finish();
        MemoryBridge.Grow();
        System.GC.Collect(2, System.GCCollectionMode.Forced, true, true);
        System.GC.WaitForPendingFinalizers();
        System.GC.Collect(2, System.GCCollectionMode.Forced, true, false);
        // (from here on it clears up beside the game wherever it can. Said here: the project's own settings don't reach .NET when the game runs from its folder)
        System.Runtime.GCSettings.LatencyMode = System.Runtime.GCLatencyMode.SustainedLowLatency;
    }

    /// <summary>Shares() as bytes (Books.cs).</summary>
    public byte[] SharesPacked()
    {
        var w = new Sim.PackedWriter();
        w.Dict(_pop.Shares.Count);
        foreach (var kv in _pop.Shares)
        {
            w.Str(kv.Key).Dict(kv.Value.Count);
            foreach (var j in kv.Value) w.Str(j.Key).Num(j.Value);
        }
        return w.Done();
    }

    /// <summary>{island: {job: share}}: the job mix after the last tick (the markets make goods from it).</summary>
    public Dictionary Shares()
    {
        var out_ = new Dictionary();
        foreach (var kv in _pop.Shares)
        {
            var mix = new Dictionary();
            foreach (var j in kv.Value) mix[j.Key] = j.Value;
            out_[kv.Key] = mix;
        }
        return out_;
    }

    /// <summary>Up to n people of an island without a body (a ship's crew): [row index]. Empty while a tick runs.</summary>
    public Array Pick(string island, int n, long seed)
    {
        var out_ = new Array();
        if (_pop.Busy)
            return out_;
        foreach (var p in _pop.Pick(island, n, new Sim.GodotRng((ulong)seed)))
            out_.Add(p.Row);
        return out_;
    }

    /// <summary>People of an island called that (asking.gd): [row index], at most max.</summary>
    public Array Named(string island, string name, int max)
    {
        var out_ = new Array();
        foreach (var p in Settled().Named(island, name, max))
            out_.Add(p.Row);
        return out_;
    }

    /// <summary>Awake people without a body near (x, z): [row index].</summary>
    public Array Nearby(double x, double z, double radius, int max, double apart, Vector2[] taken)
    {
        var out_ = new Array();
        if (_pop.Busy)
            return out_;
        foreach (var p in _pop.Nearby(x, z, radius, max, apart, taken.Select(t => ((double)t.X, (double)t.Y)).ToList()))
        {
            var (px, pz) = Sim.Population.Where(p);
            out_.Add(new Array { p.Row, new Vector2((float)px, (float)pz) });
        }
        return out_;
    }

    /// <summary>Everything the game needs to make a body for row `i` (who they are + their state now).</summary>
    public Dictionary Person(int i)
    {
        var p = _pop.People[i];
        _pop.Preview(p);  // a stranger: the crowd's average, right now
        var (x, z) = Sim.Population.Where(p);
        var traits = new Dictionary();
        foreach (var kv in p.Traits) traits[kv.Key] = kv.Value;
        var family = new Array();
        foreach (var f in p.Family) family.Add(f);
        return new Dictionary
        {
            { "row", i }, { "id", p.Id }, { "name", p.RealName }, { "island", p.Island }, { "role", p.Role }, { "traits", traits },
            { "coins", p.Coins }, { "model", p.Model }, { "color", p.Color }, { "produces", p.Produces }, { "family", family },
            { "home", new Array { p.HomeX, p.HomeZ } }, { "home_y", p.HomeY }, { "work", new Array { p.WorkX, p.WorkZ } },
            { "start_work", p.StartWork }, { "doing", p.Doing }, { "at", new Array { x, z } }, { "state", State(p) },
        };
    }

    /// <summary>The body now speaks for row i (the background tick leaves them alone).</summary>
    public void Bind(int i, GodotObject body)
    {
        _pop.Finish();  // (ADR-003) the crowd's lists change here: never while a tick runs on its thread
        _bodies[i] = body;
        _pop.Materialize(_pop.People[i]);  // a stranger takes their share of the crowd purse
        _pop.People[i].Handle = body;
    }

    /// <summary>The body goes: its state (a character's save_state()) goes back into the row.</summary>
    public void Unbind(int i, Dictionary saved)
    {
        _pop.Finish();
        var p = _pop.People[i];
        Apply(p, saved);
        p.Handle = null;
        p.LastUpdate = -1;  // catch up from now on their next turn
        _bodies.Remove(i);
        _pop.Release(p);  // remembers you: known from now on; else back into the crowd
    }

    /// <summary>Someone you killed: out of the population (saved with the other dead). After Unbind.</summary>
    public void Die(int i)
    {
        _pop.Finish();
        _pop.Die(_pop.People[i]);
    }

    /// <summary>For the save file: everyone who remembers you (and their state). bodies: {row: save_state} of the
    /// people who have a body right now (their body is the truth while it exists).</summary>
    public Array SaveState(Dictionary bodies)
    {
        _pop.Finish();
        var out_ = new Array();
        foreach (int row in bodies.Keys.Select(k => k.AsInt32()).OrderBy(k => k))  // (the ones without a body are in SaveBlob: fast and compact)
        {
            var p = _pop.People[row]; var st = bodies[row].AsGodotDictionary();
            if (!p.Known && !Remembers(st))  // (ADR-003) everyone simulated as themselves is saved; strangers are the crowd
                continue;
            var d = st.Duplicate(true);
            d["row"] = p.Row;
            out_.Add(d);
        }
        return out_;
    }

    /// <summary>For the save file, FAST: every known person without a body, as compressed binary chunks written in parallel
    /// (Godot Dictionaries for 260,000 people took seconds). The game keeps it beside the save file (save_x.json.pop).</summary>
    public byte[] SaveBlob(Dictionary bodies)
    {
        _pop.Finish();
        return Blob(_pop, new HashSet<int>(bodies.Keys.Select(k => k.AsInt32())), 16);
    }

    System.Threading.Tasks.Task<byte[]> _blob;
    /// <summary>The same on worker threads (autosave.gd): begin, ask, take. Until it is done the people count as Busy.</summary>
    public void BlobSoon(Dictionary bodies)
    {
        _pop.Finish();
        var pop = _pop; var skip = new HashSet<int>(bodies.Keys.Select(k => k.AsInt32()));
        pop.Reading = _blob = System.Threading.Tasks.Task.Run(() => { _crowd = Crowd(pop); return Blob(pop, skip, 2); });
    }
    Dictionary _crowd;
    /// <summary>What CrowdState gives, read along with the blob.</summary>
    public Dictionary CrowdTake() { var c = _crowd ?? CrowdState(); _crowd = null; return c; }
    public bool BlobDone => _blob == null || _blob.IsCompleted;
    public byte[] BlobTake() { var b = _blob?.Result ?? System.Array.Empty<byte>(); _blob = null; return b; }

    static byte[] Blob(Sim.Population pop, HashSet<int> skip, int threads)
    {
        var rows = new List<Sim.Person>();
        foreach (var p in pop.People)
            if (p.Known && !skip.Contains(p.Row))
                rows.Add(p);
        int parts = System.Math.Max(1, System.Math.Min(16, rows.Count / 2000));
        var chunks = new byte[parts][];
        System.Threading.Tasks.Parallel.For(0, parts, new System.Threading.Tasks.ParallelOptions { MaxDegreeOfParallelism = threads }, k =>
        {
            using var ms = new System.IO.MemoryStream();
            using (var gz = new System.IO.Compression.GZipStream(ms, System.IO.Compression.CompressionLevel.Fastest, true))
            using (var w = new System.IO.BinaryWriter(gz, System.Text.Encoding.UTF8))
            {
                int from = (int)((long)rows.Count * k / parts), to = (int)((long)rows.Count * (k + 1) / parts);
                w.Write(to - from);
                for (int i = from; i < to; i++)
                {
                    var p = rows[i];
                    w.Write(p.Row); w.Write(p.Role ?? ""); w.Write(p.Notable); w.Write(p.Goal ?? ""); w.Write(p.TravelTo ?? "");
                    w.Write(p.ArriveAt); w.Write(p.Coins); w.Write(p.AteDay);
                    WriteMap(w, p.Debts); WriteMap(w, p.Goods);
                    w.Write(p.LifeLog.Count);
                    foreach (var e in p.LifeLog) { w.Write(e.Minutes); w.Write(e.Text ?? ""); w.Write(e.With ?? ""); }
                    w.Write(p.Memory.Entries.Count);
                    foreach (var e in p.Memory.Entries) { w.Write(e.Event ?? ""); w.Write(e.About ?? ""); w.Write(e.Weight); w.Write(e.Minutes.HasValue); w.Write(e.Minutes ?? 0.0); }
                }
            }
            chunks[k] = ms.ToArray();
        });
        using var all = new System.IO.MemoryStream();
        using (var w = new System.IO.BinaryWriter(all))
        {
            w.Write(1);  // format
            w.Write(parts);
            foreach (var c in chunks) { w.Write(c.Length); w.Write(c); }
        }
        return all.ToArray();
    }

    static void WriteMap(System.IO.BinaryWriter w, Sim.OrderedMap m)
    {
        w.Write(m.Keys.Count);
        foreach (var k in m.Keys) { w.Write(k); w.Write(m.Get(k)); }
    }

    sealed class Row
    {
        public int Id; public string Role = "", Goal = "", TravelTo = ""; public bool Notable; public double ArriveAt, Coins; public long AteDay;
        public List<(string, double)> Debts = new(), Goods = new();
        public List<Sim.LogEntry> Log = new();
        public List<Sim.MemEntry> Mem = new();
    }

    /// <summary>Reads what SaveBlob wrote (decoded in parallel, then applied one by one). False if the data is broken.</summary>
    public bool LoadBlob(byte[] data)
    {
        _pop.Finish();
        Row[][] decoded;
        try
        {
            using var all = new System.IO.BinaryReader(new System.IO.MemoryStream(data));
            if (all.ReadInt32() != 1)
                return false;
            int parts = all.ReadInt32();
            var raw = new byte[parts][];
            for (int k = 0; k < parts; k++)
                raw[k] = all.ReadBytes(all.ReadInt32());
            decoded = new Row[parts][];
            System.Threading.Tasks.Parallel.For(0, parts, k =>
            {
                using var gz = new System.IO.Compression.GZipStream(new System.IO.MemoryStream(raw[k]), System.IO.Compression.CompressionMode.Decompress);
                using var r = new System.IO.BinaryReader(gz, System.Text.Encoding.UTF8);
                int n = r.ReadInt32();
                var list = new Row[n];
                for (int i = 0; i < n; i++)
                {
                    var d = new Row { Id = r.ReadInt32(), Role = r.ReadString(), Notable = r.ReadBoolean(), Goal = r.ReadString(), TravelTo = r.ReadString(), ArriveAt = r.ReadDouble(), Coins = r.ReadDouble(), AteDay = r.ReadInt64() };
                    for (int m = r.ReadInt32(); m > 0; m--) d.Debts.Add((r.ReadString(), r.ReadDouble()));
                    for (int m = r.ReadInt32(); m > 0; m--) d.Goods.Add((r.ReadString(), r.ReadDouble()));
                    for (int m = r.ReadInt32(); m > 0; m--) d.Log.Add(new Sim.LogEntry { Minutes = r.ReadDouble(), Text = r.ReadString(), With = r.ReadString() });
                    for (int m = r.ReadInt32(); m > 0; m--)
                    {
                        var e = new Sim.MemEntry { Event = r.ReadString(), About = r.ReadString(), Weight = r.ReadDouble() };
                        bool has = r.ReadBoolean(); double mins = r.ReadDouble();
                        e.Minutes = has ? mins : null;
                        d.Mem.Add(e);
                    }
                    list[i] = d;
                }
                decoded[k] = list;
            });
        }
        catch (System.Exception)
        {
            return false;
        }
        foreach (var part in decoded)
            foreach (var d in part)
            {
                if (d.Id < 0 || d.Id >= _pop.People.Count)
                    continue;
                var p = _pop.People[d.Id];
                p.Coins = d.Coins; p.Notable = d.Notable; p.Goal = d.Goal; p.TravelTo = d.TravelTo; p.ArriveAt = d.ArriveAt; p.AteDay = d.AteDay;
                p.Debts = new Sim.OrderedMap(); foreach (var (k, v) in d.Debts) p.Debts.Set(k, v);
                p.Goods = new Sim.OrderedMap(); foreach (var (k, v) in d.Goods) p.Goods.Set(k, v);
                p.LifeLog.Clear(); p.LifeLog.AddRange(d.Log);
                p.Memory.Entries.Clear(); p.Memory.Entries.AddRange(d.Mem);
                if (d.Role != "") _pop.ChangeRole(p, d.Role);
                _pop.Know(p, true, false);
            }
        return true;
    }

    /// <summary>For the save file: each island's crowd (purse, meals) and the strangers whose job changed.</summary>
    public Dictionary CrowdState()
    {
        _pop.Finish();
        return Crowd(_pop);
    }

    static Dictionary Crowd(Sim.Population _pop)
    {
        var islands = new Dictionary();
        foreach (var isl in _pop.Islands)
        {
            var meals = new Array();
            foreach (var (day, fed, hungry) in isl.Meals) meals.Add(new Array { day, fed, hungry });
            islands[isl.Name] = new Dictionary { { "purse", isl.Purse }, { "ate_day", isl.AteDay }, { "last", isl.LastCrowd }, { "meals", meals } };
        }
        var roles = new Dictionary();
        foreach (var p in _pop.People)
            if (!p.Known && p.Role != p.BornRole)
                roles[p.Row] = new Array { p.Role, p.SwitchedAt, p.SwitchedFrom };
        var born = new Array();
        foreach (var b in _pop.BornOn) born.Add(b);
        var dead = new Array();
        foreach (var d in _pop.Dead.OrderBy(x => x)) dead.Add(d);
        var moved = new Dictionary();
        foreach (var kv in _pop.Moved) moved[kv.Key] = kv.Value;
        return new Dictionary { { "islands", islands }, { "roles", roles }, { "born", born }, { "dead", dead }, { "moved", moved },
            { "seen", new Dictionary { { "island", _pop.SeenIsland }, { "at", _pop.SeenAt }, { "day", _pop.NotableDay } } } };
    }

    public void LoadCrowd(Dictionary d)
    {
        _pop.Finish();
        if (d.ContainsKey("born") && d["born"].VariantType == Variant.Type.Array)  // the Ledger's births, moves and deaths first: rows must line up
        {
            var born = new List<string>();
            foreach (var b in d["born"].AsGodotArray()) born.Add(b.AsString());
            var moved = new System.Collections.Generic.Dictionary<int, string>();
            if (d.ContainsKey("moved") && d["moved"].VariantType == Variant.Type.Dictionary)
                foreach (var kv in d["moved"].AsGodotDictionary()) moved[kv.Key.AsInt32()] = kv.Value.AsString();
            var dead = new List<int>();
            if (d.ContainsKey("dead") && d["dead"].VariantType == Variant.Type.Array)
                foreach (var x in d["dead"].AsGodotArray()) dead.Add(x.AsInt32());
            _pop.Replay(born, moved, dead);
        }
        if (d.ContainsKey("islands") && d["islands"].VariantType == Variant.Type.Dictionary)
        {
            var islands = d["islands"].AsGodotDictionary();
            foreach (var isl in _pop.Islands)
            {
                if (!islands.ContainsKey(isl.Name) || islands[isl.Name].VariantType != Variant.Type.Dictionary)
                    continue;
                var c = islands[isl.Name].AsGodotDictionary();
                isl.Purse = LedgerBridge.Get(c, "purse", isl.Purse).AsDouble();
                isl.AteDay = LedgerBridge.Get(c, "ate_day", isl.AteDay).AsInt64();
                isl.LastCrowd = LedgerBridge.Get(c, "last", isl.LastCrowd).AsDouble();
                isl.Meals.Clear();
                if (c.ContainsKey("meals") && c["meals"].VariantType == Variant.Type.Array)
                    foreach (var m in c["meals"].AsGodotArray())
                    {
                        var a = m.AsGodotArray();
                        if (a.Count == 3) isl.Meals.Add((a[0].AsInt64(), a[1].AsInt32(), a[2].AsInt32()));
                    }
            }
        }
        if (d.ContainsKey("seen") && d["seen"].VariantType == Variant.Type.Dictionary)
        {
            var seen = d["seen"].AsGodotDictionary();
            _pop.SeenIsland = LedgerBridge.Get(seen, "island", "").AsString();
            _pop.SeenAt = LedgerBridge.Get(seen, "at", -1.0).AsDouble();
            _pop.NotableDay = LedgerBridge.Get(seen, "day", -1).AsInt64();
        }
        if (d.ContainsKey("roles") && d["roles"].VariantType == Variant.Type.Dictionary)
        {
            var roles = d["roles"].AsGodotDictionary();
            foreach (var k in roles.Keys)
            {
                int i = k.AsInt32();
                var a = roles[k].AsGodotArray();
                if (i < 0 || i >= _pop.People.Count || a.Count != 3)
                    continue;
                var p = _pop.People[i];
                _pop.ChangeRole(p, a[0].AsString());
                p.SwitchedAt = a[1].AsDouble();
                p.SwitchedFrom = a[2].AsString();
            }
        }
    }

    public void LoadState(Array rows)
    {
        _pop.Finish();
        foreach (var v in rows)
        {
            if (v.VariantType != Variant.Type.Dictionary)
                continue;
            var d = v.AsGodotDictionary();
            int i = d.ContainsKey("row") ? d["row"].AsInt32() : -1;
            if (i >= 0 && i < _pop.People.Count)
            {
                Apply(_pop.People[i], d);
                if (d.ContainsKey("role")) _pop.ChangeRole(_pop.People[i], d["role"].AsString());
                _pop.Know(_pop.People[i], true, false);  // whoever a save kept is known (their household is saved too)
            }
        }
    }

    /// <summary>A row's changing state in the same shape as a character's save_state() (so bodies load it as is).</summary>
    static Dictionary State(Sim.Person p)
    {
        var mem = new Array();
        foreach (var e in p.Memory.Entries)
        {
            var d = new Dictionary { { "event", e.Event }, { "about", e.About }, { "weight", e.Weight } };
            if (e.Minutes.HasValue) d["minutes"] = e.Minutes.Value;
            mem.Add(d);
        }
        var debts = new Dictionary();
        foreach (var k in p.Debts.Keys) debts[k] = p.Debts.Get(k);
        var goods = new Dictionary();
        foreach (var k in p.Goods.Keys) goods[k] = p.Goods.Get(k);
        var log = new Array();
        foreach (var e in p.LifeLog)
            log.Add(new Dictionary { { "minutes", e.Minutes }, { "text", e.Text }, { "with", e.With } });
        return new Dictionary { { "role", p.Role }, { "notable", p.Notable }, { "goal", p.Goal }, { "travel_to", p.TravelTo }, { "arrive_at", p.ArriveAt }, { "coins", p.Coins }, { "debts", debts }, { "goods", goods }, { "life_log", log }, { "ate_day", p.AteDay }, { "memory", mem } };
    }

    static void Apply(Sim.Person p, Dictionary d)
    {
        if (d.ContainsKey("coins")) p.Coins = d["coins"].AsDouble();
        if (d.ContainsKey("notable")) p.Notable = d["notable"].AsBool();
        if (d.ContainsKey("goal")) p.Goal = d["goal"].AsString();
        if (d.ContainsKey("travel_to")) p.TravelTo = d["travel_to"].AsString();
        if (d.ContainsKey("arrive_at")) p.ArriveAt = d["arrive_at"].AsDouble();
        if (d.ContainsKey("ate_day")) p.AteDay = d["ate_day"].AsInt64();
        if (d.ContainsKey("debts") && d["debts"].VariantType == Variant.Type.Dictionary)
        {
            p.Debts = new Sim.OrderedMap();
            var debts = d["debts"].AsGodotDictionary();
            foreach (var k in debts.Keys) p.Debts.Set(k.AsString(), debts[k].AsDouble());
        }
        if (d.ContainsKey("goods") && d["goods"].VariantType == Variant.Type.Dictionary)
        {
            p.Goods = new Sim.OrderedMap();
            var goods = d["goods"].AsGodotDictionary();
            foreach (var k in goods.Keys) p.Goods.Set(k.AsString(), goods[k].AsDouble());
        }
        if (d.ContainsKey("life_log") && d["life_log"].VariantType == Variant.Type.Array)
        {
            p.LifeLog.Clear();
            foreach (var v in d["life_log"].AsGodotArray())
            {
                var e = v.AsGodotDictionary();
                p.LifeLog.Add(new Sim.LogEntry { Minutes = e["minutes"].AsDouble(), Text = e["text"].AsString(), With = LedgerBridge.Get(e, "with", "").AsString() });
            }
        }
        if (d.ContainsKey("memory") && d["memory"].VariantType == Variant.Type.Array)
        {
            p.Memory.Entries.Clear();
            foreach (var v in d["memory"].AsGodotArray())
            {
                if (v.VariantType != Variant.Type.Dictionary)
                    continue;
                var e = v.AsGodotDictionary();
                if (!e.ContainsKey("event") || !e.ContainsKey("about") || !e.ContainsKey("weight"))
                    continue;
                p.Memory.Entries.Add(new Sim.MemEntry { Event = e["event"].AsString(), About = e["about"].AsString(), Weight = e["weight"].AsDouble(),
                    Minutes = e.ContainsKey("minutes") ? e["minutes"].AsDouble() : null });
            }
        }
    }

    /// <summary>A body's saved state holds a memory of the player (they'll be known once loaded).</summary>
    static bool Remembers(Dictionary st) => st.ContainsKey("memory") && st["memory"].VariantType == Variant.Type.Array
        && st["memory"].AsGodotArray().Any(v => v.VariantType == Variant.Type.Dictionary && v.AsGodotDictionary().ContainsKey("about") && v.AsGodotDictionary()["about"].AsString() == "player");

    static string[] Strings(Variant v) => v.AsGodotArray().Select(x => x.AsString()).ToArray();
    static double[] Doubles(Variant v) => v.AsGodotArray().Select(x => x.AsDouble()).ToArray();
}
