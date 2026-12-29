// The bridge between GDScript and the C# Ledger (csharp/Sim/Ledger.cs). GDScript keeps the regions as
// dictionaries (saved in save files, also changed by factions.gd); this turns them into Sim.Region, runs the
// rule, and writes the numbers back. src/sim/ledger.gd forwards every call here, so callers don't change.
// Phase 1.7 C1. Later (C3) the simulation owns its data and only views cross the bridge.

using Godot;
using Godot.Collections;
using System.Collections.Generic;

public partial class LedgerBridge : RefCounted
{
    public Dictionary Create(Array islands, Dictionary config, long seed)
    {
        var infos = new List<Sim.IslandInfo>();
        for (int i = 0; i < islands.Count; i++)
        {
            var isl = islands[i].AsGodotDictionary();
            infos.Add(new Sim.IslandInfo
            {
                Id = isl.ContainsKey("id") ? isl["id"].AsString() : $"gen_{i}",
                Name = isl["name"].AsString(),
                Template = isl["template"].AsString(),
                Radius = isl["radius"].AsDouble(),
            });
        }
        var templates = new System.Collections.Generic.Dictionary<string, Sim.RegionTemplate>();
        var raw = config["regions"].AsGodotDictionary();
        foreach (var key in raw.Keys)
        {
            if (raw[key].VariantType != Variant.Type.Dictionary)
                continue;  // "_about" and other notes
            var t = raw[key].AsGodotDictionary();
            templates[key.AsString()] = new Sim.RegionTemplate
            {
                Population = Pair(t["population"]), FoodPerPerson = Pair(t["food_per_person"]), Wealth = Pair(t["wealth"]),
            };
        }
        var regions = new Dictionary();
        foreach (var r in Sim.Ledger.Create(infos, templates, seed))
        {
            var d = new Dictionary();
            Write(r, d);
            regions[r.Id] = d;
        }
        return regions;
    }

    /// <summary>[[what changed in each region, in their order], [the migrations]] (src/bridge/Books.cs: bytes in, bytes out).</summary>
    public byte[] Step(byte[] regions, double days, double minutes)
    {
        var list = Books.Regions(regions);
        var moves = Sim.Ledger.Step(list, days, minutes);
        var w = new Sim.PackedWriter(16384);
        w.Array(2).Array(list.Count);
        foreach (var r in list)
        {
            w.Dict((r.Leaving.HasValue ? 8 : 7) + (r.Births != 0.0 ? 1 : 0)).Str("estate").Num(r.Estate).Str("population").Int(r.Population).Str("food").Num(r.Food).Str("wealth").Num(r.Wealth)
                .Str("mood").Num(r.Mood).Str("unrest").Bool(r.Unrest);
            if (r.Leaving.HasValue) w.Str("leaving").Num(r.Leaving.Value);
            if (r.Births != 0.0) w.Str("births").Num(r.Births);
            Books.News(w, r);
        }
        w.Array(moves.Count);
        foreach (var m in moves)
            w.Dict(3).Str("from").Str(m.From).Str("to").Str(m.To).Str("people").Int(m.People);
        return w.Done();
    }

    public double Stock(byte[] r) => Sim.Ledger.Stock(Books.Region(r));
    public double Price(byte[] r) => Sim.Ledger.Price(Books.Region(r));
    public double WageFactor(byte[] r) => Sim.Ledger.WageFactor(Books.Region(r));
    public string TalkLine(byte[] r, double now) => Sim.Ledger.TalkLine(Books.Region(r), now);
    public string RumorFromElsewhere(Dictionary regions, string here, double now, Dictionary delays)
    {
        var d = new System.Collections.Generic.Dictionary<string, double>();
        foreach (var k in delays.Keys) d[k.AsString()] = delays[k].AsDouble();
        return Sim.Ledger.RumorFromElsewhere(Read(regions), here, now, d);
    }

    static List<Sim.Region> Read(Dictionary regions)
    {
        var list = new List<Sim.Region>();
        foreach (var key in regions.Keys)  // stored order (rumors: ties go to the first)
            list.Add(ToRegion(regions[key].AsGodotDictionary()));
        return list;
    }

    // Missing fields get neutral defaults: callers often pass only what a question needs (price: population + food).
    public static Sim.Region ToRegion(Dictionary d)
    {
        var r = new Sim.Region
        {
            Id = Get(d, "id", "").AsString(),
            Name = Get(d, "name", "").AsString(),
            Population = Get(d, "population", 0).AsInt64(),
            FoodRate = Get(d, "food_rate", 1.0).AsDouble(),
            Food = Get(d, "food", 0.0).AsDouble(),
            Wealth = Get(d, "wealth", 0.0).AsDouble(),
            Mood = Get(d, "mood", 0.5).AsDouble(),
            Estate = Get(d, "estate", 0.0).AsDouble(), Births = Get(d, "births", 0.0).AsDouble(), Room = d.ContainsKey("room") ? d["room"].AsDouble() : null,
            Control = Get(d, "control", "independent").AsString(),
            Unrest = Get(d, "unrest", false).AsBool(),
            Leaving = d.ContainsKey("leaving") ? d["leaving"].AsDouble() : null,
            RebelSupport = d.ContainsKey("rebel_support") ? d["rebel_support"].AsDouble() : null,
            Biome = Get(d, "biome", "").AsString(),
            Boats = Get(d, "boats", 1.0).AsDouble(), Homes = Get(d, "homes", 1.0).AsDouble(), Ships = Get(d, "ships", double.MaxValue).AsDouble(),
        };
        if (d.ContainsKey("market") && d["market"].VariantType == Variant.Type.Dictionary)
        {
            var m = d["market"].AsGodotDictionary();
            r.Market = new System.Collections.Generic.Dictionary<string, double>();
            foreach (var k in m.Keys) r.Market[k.AsString()] = m[k].AsDouble();
        }
        foreach (var n in Get(d, "news", new Array()).AsGodotArray())
        {
            var nd = n.AsGodotDictionary();
            r.News.Add(new Sim.News { Minutes = nd["minutes"].AsDouble(), Kind = nd["kind"].AsString(), Text = nd["text"].AsString() });
        }
        return r;
    }

    public static Variant Get(Dictionary d, string key, Variant fallback) => d.ContainsKey(key) ? d[key] : fallback;

    // Only the Ledger's own fields: anything else on the region (control, rebel_support... from factions.gd) stays.
    static void Write(Sim.Region r, Dictionary d)
    {
        d["id"] = r.Id;
        d["name"] = r.Name;
        d["population"] = r.Population;
        d["food_rate"] = r.FoodRate;
        d["food"] = r.Food;
        d["wealth"] = r.Wealth;
        d["mood"] = r.Mood;
        d["estate"] = r.Estate;
        if (r.Room.HasValue)
            d["room"] = r.Room.Value;
        if (!d.ContainsKey("control"))
            d["control"] = r.Control;
        d["unrest"] = r.Unrest;
        if (r.Leaving.HasValue)
            d["leaving"] = r.Leaving.Value;
        var news = new Array();
        foreach (var n in r.News)
            news.Add(new Dictionary { { "minutes", n.Minutes }, { "kind", n.Kind }, { "text", n.Text } });
        d["news"] = news;
    }

    static double[] Pair(Variant v)
    {
        var a = v.AsGodotArray();
        return new[] { a[0].AsDouble(), a[1].AsDouble() };
    }
}
