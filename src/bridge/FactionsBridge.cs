// The bridge to the C# faction rules (csharp/Sim/Factions.cs). Politics stays a GDScript dictionary
// ({"factions": {id: faction}}, saved in save files); regions are the Ledger's dictionaries. This reads them,
// runs the rules and writes back what they change. Phase 1.7 C2.

using Godot;
using Godot.Collections;
using System.Collections.Generic;
using System.Linq;

public partial class FactionsBridge : RefCounted
{
    public Dictionary Create(long seed, Array islands, Dictionary regions, Dictionary fconfig, Dictionary names)
    {
        var isl = new List<(string, double, double)>();
        for (int i = 0; i < islands.Count; i++)
        {
            var d = islands[i].AsGodotDictionary();
            var pos = d["pos"].AsGodotArray();
            isl.Add((LedgerBridge.Get(d, "id", $"gen_{i}").AsString(), pos[0].AsDouble(), pos[1].AsDouble()));
        }
        var regs = ReadRegions(regions);
        var made = Sim.Factions.Create(seed, isl, regs.ToDictionary(r => r.Id), Config(fconfig),
            Strings(names["first_names"]).Concat(names.ContainsKey("female_first_names") ? Strings(names["female_first_names"]) : new List<string>()).ToList(), Strings(names["last_names"]));
        foreach (var r in regs)
            regions[r.Id].AsGodotDictionary()["control"] = r.Control;
        var factions = new Dictionary();
        foreach (var f in made)
            factions[f.Id] = ToDict(f);
        return new Dictionary { { "factions", factions } };
    }

    public Array Step(Dictionary state, Dictionary regions, double days, double minutes, RandomNumberGenerator rng, Dictionary fconfig)
    {
        var raw = state["factions"].AsGodotDictionary();
        var factions = ReadFactions(raw);
        var regs = ReadRegions(regions);
        var dice = Sim.GodotRng.FromState(rng.State);
        var events = Sim.Factions.Step(factions.Values.ToList(), regs, days, minutes, dice, Config(fconfig));
        rng.State = dice.State;
        foreach (var f in factions.Values)
        {
            var d = raw[f.Id].AsGodotDictionary();
            d["strength"] = f.Strength;
            d["wealth"] = f.Wealth;
        }
        foreach (var r in regs)
        {
            var d = regions[r.Id].AsGodotDictionary();
            d["food"] = r.Food;
            d["wealth"] = r.Wealth;
            d["mood"] = r.Mood;
            d["control"] = r.Control;
            if (r.RebelSupport.HasValue)
                d["rebel_support"] = r.RebelSupport.Value;
            if (r.Market != null)
                d["market"] = MarketBridge.ToDict(r.Market);  // raids carry off goods
            var news = new Array();
            foreach (var n in r.News)
                news.Add(new Dictionary { { "minutes", n.Minutes }, { "kind", n.Kind }, { "text", n.Text } });
            d["news"] = news;
        }
        var out_ = new Array();
        foreach (var e in events)
        {
            var d = new Dictionary();
            foreach (var kv in e)
                d[kv.Key] = kv.Value is bool b ? (Variant)b : (Variant)kv.Value.ToString();
            out_.Add(d);
        }
        return out_;
    }

    /// <summary>Factions in their stored order (the rules' tie-breaks depend on it).</summary>
    public static System.Collections.Generic.Dictionary<string, Sim.Faction> ReadFactions(Dictionary raw)
    {
        var list = new System.Collections.Generic.Dictionary<string, Sim.Faction>();
        foreach (var key in raw.Keys)
        {
            var d = raw[key].AsGodotDictionary();
            var f = new Sim.Faction
            {
                Id = d["id"].AsString(), Kind = d["kind"].AsString(), Name = d["name"].AsString(), Color = d["color"].AsString(),
                Leader = d["leader"].AsString(), Strength = d["strength"].AsDouble(), Wealth = d["wealth"].AsDouble(), Home = d["home"].AsString(),
            };
            var rel = d["relations"].AsGodotDictionary();
            foreach (var other in rel.Keys)
                f.SetRelation(other.AsString(), rel[other].AsDouble());
            list[f.Id] = f;
        }
        return list;
    }

    static List<Sim.Region> ReadRegions(Dictionary regions)
    {
        var list = new List<Sim.Region>();
        foreach (var key in regions.Keys)
            list.Add(LedgerBridge.ToRegion(regions[key].AsGodotDictionary()));
        return list;
    }

    static Dictionary ToDict(Sim.Faction f)
    {
        var rel = new Dictionary();
        foreach (var other in f.RelationOrder)
            rel[other] = f.Relations[other];
        return new Dictionary { { "id", f.Id }, { "kind", f.Kind }, { "name", f.Name }, { "color", f.Color }, { "leader", f.Leader },
            { "strength", f.Strength }, { "wealth", f.Wealth }, { "home", f.Home }, { "relations", rel } };
    }

    static Sim.FactionConfig Config(Dictionary c)
    {
        var cfg = new Sim.FactionConfig
        {
            Kingdoms = Ints(c["kingdoms"]), PirateCrews = Ints(c["pirate_crews"]), KingdomIslands = Ints(c["kingdom_islands"]),
            PirateAdjectives = Strings(c["pirate_adjectives"]).ToArray(), PirateNouns = Strings(c["pirate_nouns"]).ToArray(),
            RebelWords = Strings(c["rebel_words"]).ToArray(),
            Tax = c["tax"].AsDouble(), TaxMood = c["tax_mood"].AsDouble(), Recruit = c["recruit"].AsDouble(), Upkeep = c["upkeep"].AsDouble(),
            RaidChance = c["raid_chance"].AsDouble(), HuntChance = c["hunt_chance"].AsDouble(), AnnexChance = c["annex_chance"].AsDouble(),
            RebelRecruit = c["rebel_recruit"].AsDouble(),
            RecruitCost = c.ContainsKey("recruit_cost") ? c["recruit_cost"].AsDouble() : 250.0,
        };
        var kinds = c["kinds"].AsGodotDictionary();
        foreach (var key in kinds.Keys)
        {
            if (kinds[key].VariantType != Variant.Type.Dictionary)
                continue;
            var k = kinds[key].AsGodotDictionary();
            var color = k["color"];
            cfg.Kinds[key.AsString()] = new Sim.FactionConfig.Kind
            {
                Label = k["label"].AsString(),
                Colors = color.VariantType == Variant.Type.Array ? Strings(color).ToArray() : new[] { color.AsString() },
                Strength = Doubles(k["strength"]), Wealth = Doubles(k["wealth"]),
            };
        }
        var rels = c["relations"].AsGodotDictionary();
        foreach (var key in rels.Keys)
        {
            var v = rels[key];
            cfg.Relations[key.AsString()] = v.VariantType == Variant.Type.Array ? Doubles(v) : new[] { v.AsDouble() };
        }
        return cfg;
    }

    static List<string> Strings(Variant v) => v.AsGodotArray().Select(x => x.AsString()).ToList();
    static int[] Ints(Variant v) => v.AsGodotArray().Select(x => x.AsInt32()).ToArray();
    static double[] Doubles(Variant v) => v.AsGodotArray().Select(x => x.AsDouble()).ToArray();
}
