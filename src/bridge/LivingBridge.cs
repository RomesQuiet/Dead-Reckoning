// The bridge to the C# Living sim (csharp/Sim/Living.cs). The game's people are characters (or the tests'
// Living.Person objects): this reads what the rules need from each, runs a step, and writes the results back
// into the very same objects (coins, debts, diary, meals, goods, memories). The game's RandomNumberGenerator
// continues in C# and gets its new state back, so the dice are the same as before.
// Phase 1.7 C2. In C3 people become C# data and this copying goes away.

using Godot;
using Godot.Collections;
using System.Collections.Generic;

public partial class LivingBridge : RefCounted
{
    static System.Func<string, string, double> _rel;
    static double _relAt = -1.0;

    public Array Step(Array people, double minutes, double hours, RandomNumberGenerator rng, Dictionary regionsByName, Dictionary politics)
    {
        var persons = new List<Sim.Person>();
        foreach (var v in people)
            persons.Add(Read(v.AsGodotObject()));
        // (2026-12-17) only the islands these people live on: every call used to convert all ~30 islands (markets, news)
        // and every faction, 10-60 ms a call whatever its size: the stutter every 10 s
        var regions = new System.Collections.Generic.Dictionary<string, Sim.Region>();
        foreach (var p in persons)
            if (!regions.ContainsKey(p.Island) && regionsByName.ContainsKey(p.Island))
                regions[p.Island] = LedgerBridge.ToRegion(regionsByName[p.Island].AsGodotDictionary());
        var dice = Sim.GodotRng.FromState(rng.State);
        if (_relAt != minutes || _rel == null)  // (the factions change only once a sim step: read them once for all its batches)
        {
            _rel = Relations(politics);
            _relAt = minutes;
        }
        var events = Sim.Living.Step(persons, minutes, hours, dice, regions, _rel);
        rng.State = dice.State;
        foreach (var p in persons)
            Write(p);
        foreach (var key in regions.Keys)  // fishers and traders fill the island's stores
            regionsByName[key].AsGodotDictionary()["food"] = regions[key].Food;
        return Events(events);
    }

    public Dictionary Meet(GodotObject a, GodotObject b, double minutes, RandomNumberGenerator rng, Dictionary politics)
    {
        var pa = Read(a);
        var pb = Read(b);
        var dice = Sim.GodotRng.FromState(rng.State);
        var ev = Sim.Living.Meet(pa, pb, minutes, dice, Relations(politics));
        rng.State = dice.State;
        Write(pa);
        Write(pb);
        return Event(ev);
    }

    static System.Func<string, string, double> Relations(Dictionary politics)
    {
        if (politics == null || politics.Count == 0 || !politics.ContainsKey("factions"))
            return null;
        var factions = FactionsBridge.ReadFactions(politics["factions"].AsGodotDictionary());
        return (x, y) => Sim.Factions.RelationOf(factions, x, y);
    }

    static Sim.Person Read(GodotObject o)
    {
        var p = new Sim.Person
        {
            Handle = o,
            Id = Str(o, "id"), RealName = Str(o, "real_name"), Island = Str(o, "island"), Role = Str(o, "role"),
            Doing = Str(o, "doing"), Produces = Str(o, "produces"), Faction = Str(o, "faction"),
            Coins = o.Get("coins").AsDouble(), AteDay = o.Get("ate_day").AsInt64(),
        };
        var traits = o.Get("traits").AsGodotDictionary();
        foreach (var k in traits.Keys)
            p.Traits[k.AsString()] = traits[k].AsDouble();
        ReadMap(o.Get("debts").AsGodotDictionary(), p.Debts);
        ReadMap(o.Get("goods").AsGodotDictionary(), p.Goods);
        var family = o.Get("family");
        if (family.VariantType == Variant.Type.Array)
            foreach (var f in family.AsGodotArray())
                p.Family.Add(f.AsString());
        foreach (var e in o.Get("life_log").AsGodotArray())
        {
            var d = e.AsGodotDictionary();
            p.LifeLog.Add(new Sim.LogEntry { Minutes = d["minutes"].AsDouble(), Text = d["text"].AsString(), With = LedgerBridge.Get(d, "with", "").AsString() });
        }
        var mem = o.Get("memory").AsGodotObject();
        p.Memory.Now = mem.Get("now").AsDouble();
        p.Memory.HalfLifeDays = mem.Get("half_life_days").AsDouble();
        var scale = mem.Get("insult_scale");
        p.Memory.InsultScale = scale.VariantType == Variant.Type.Nil ? 1.0 : scale.AsDouble();
        foreach (var e in mem.Get("entries").AsGodotArray())
        {
            var d = e.AsGodotDictionary();
            p.Memory.Entries.Add(new Sim.MemEntry
            {
                Event = d["event"].AsString(), About = d["about"].AsString(), Weight = d["weight"].AsDouble(),
                Minutes = d.ContainsKey("minutes") ? d["minutes"].AsDouble() : null,
            });
        }
        return p;
    }

    static void Write(Sim.Person p)
    {
        var o = (GodotObject)p.Handle;
        o.Set("coins", p.Coins);
        o.Set("ate_day", p.AteDay);
        WriteMap(p.Debts, o.Get("debts").AsGodotDictionary());
        WriteMap(p.Goods, o.Get("goods").AsGodotDictionary());
        var log = o.Get("life_log").AsGodotArray();
        log.Clear();
        foreach (var e in p.LifeLog)
            log.Add(new Dictionary { { "minutes", e.Minutes }, { "text", e.Text }, { "with", e.With } });
        var entries = o.Get("memory").AsGodotObject().Get("entries").AsGodotArray();
        entries.Clear();
        foreach (var e in p.Memory.Entries)
        {
            var d = new Dictionary { { "event", e.Event }, { "about", e.About }, { "weight", e.Weight } };
            if (e.Minutes.HasValue)
                d["minutes"] = e.Minutes.Value;
            entries.Add(d);
        }
    }

    static void ReadMap(Dictionary from, Sim.OrderedMap to)
    {
        foreach (var k in from.Keys)
            to.Set(k.AsString(), from[k].AsDouble());
    }

    static void WriteMap(Sim.OrderedMap from, Dictionary to)
    {
        to.Clear();
        foreach (var k in from.Keys)
            to[k] = from.Get(k);
    }

    static string Str(GodotObject o, string name)
    {
        var v = o.Get(name);
        return v.VariantType == Variant.Type.Nil ? "" : v.AsString();
    }

    static Array Events(List<Sim.LivingEvent> events)
    {
        var out_ = new Array();
        foreach (var e in events)
            out_.Add(Event(e));
        return out_;
    }

    static Dictionary Event(Sim.LivingEvent e)
    {
        var d = new Dictionary();
        foreach (var kv in e)
            d[kv.Key] = kv.Value switch { double x => (Variant)x, long x => (Variant)x, bool x => (Variant)x, _ => (Variant)kv.Value.ToString() };
        return d;
    }
}
