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
    Sim.Population _pop = new Sim.Population();
    readonly System.Collections.Generic.Dictionary<int, GodotObject> _bodies = new System.Collections.Generic.Dictionary<int, GodotObject>();

    public int Count => _pop.People.Count;
    /// <summary>How many are simulated as themselves (ADR-003), and the cap before the least important are cleared.</summary>
    public int KnownCount => _pop.Islands.Sum(i => i.Known.Count);
    public int KnownCap { get => _pop.KnownCap; set => _pop.KnownCap = value; }
    public bool IsKnown(int i) => _pop.People[i].Known;
    public bool Busy => _pop.Busy;

    public void Build(long seed, Dictionary spec)
    {
        _pop.Finish();
        _bodies.Clear();
        var s = new Sim.PopulationSpec
        {
            FirstNames = Strings(spec["first_names"]), LastNames = Strings(spec["last_names"]), Models = Strings(spec["models"]),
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
                isl.Settlements.Add(new Sim.Settlement { Island = isl.Name, X = sd["x"].AsDouble(), Z = sd["z"].AsDouble(), Radius = sd["r"].AsDouble(), Height = sd["h"].AsDouble() });
            }
            s.Islands.Add(isl);
        }
        _pop = Sim.Population.Generate(seed, s);
    }

    /// <summary>Starts a background tick for everyone without a body. False if one is still running.</summary>
    public bool Tick(double minutes, double hours, ulong rngState, Dictionary regionsByName)
    {
        if (_pop.Busy)
            return false;
        var regions = new System.Collections.Generic.Dictionary<string, Sim.Region>();
        foreach (var k in regionsByName.Keys)
            regions[k.AsString()] = LedgerBridge.ToRegion(regionsByName[k].AsGodotDictionary());
        return _pop.StartStep(minutes, hours, Sim.GodotRng.FromState(rngState), regions);
    }

    public void Finish() => _pop.Finish();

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

    /// <summary>Awake people without a body near (x, z): [row index].</summary>
    public Array Nearby(double x, double z, double radius, int max)
    {
        var out_ = new Array();
        if (_pop.Busy)
            return out_;
        foreach (var p in _pop.Nearby(x, z, radius, max))
            out_.Add(p.Row);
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

    /// <summary>For the save file: everyone who remembers you (and their state). bodies: {row: save_state} of the
    /// people who have a body right now (their body is the truth while it exists).</summary>
    public Array SaveState(Dictionary bodies)
    {
        _pop.Finish();
        var out_ = new Array();
        foreach (var p in _pop.People)
        {
            var st = bodies.ContainsKey(p.Row) ? bodies[p.Row].AsGodotDictionary() : null;
            if (st == null && !p.Memory.Entries.Any(e => e.About == "player"))
                continue;
            var d = st != null ? st.Duplicate(true) : State(p);
            d["row"] = p.Row;
            out_.Add(d);
        }
        return out_;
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
                _pop.Know(_pop.People[i], true);  // whoever a save kept is known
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
        return new Dictionary { { "coins", p.Coins }, { "debts", debts }, { "goods", goods }, { "life_log", log }, { "ate_day", p.AteDay }, { "memory", mem } };
    }

    static void Apply(Sim.Person p, Dictionary d)
    {
        if (d.ContainsKey("coins")) p.Coins = d["coins"].AsDouble();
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

    static string[] Strings(Variant v) => v.AsGodotArray().Select(x => x.AsString()).ToArray();
    static double[] Doubles(Variant v) => v.AsGodotArray().Select(x => x.AsDouble()).ToArray();
}
