// The bridge to the markets (csharp/Sim/Market.cs, Phase 1.7 C4). Market stocks live in each Ledger region
// dictionary ("market": {good: stock}), so they are saved with the Ledger.

using Godot;
using Godot.Collections;
using System.Collections.Generic;
using System.Linq;

public partial class MarketBridge : RefCounted
{
    /// <summary>data/goods.json, once per world (the rules on every thread read it).</summary>
    public void SetSpec(Dictionary goods)
    {
        var spec = new Sim.MarketSpec
        {
            SwitchChancePerDay = goods.ContainsKey("switch_chance_per_day") ? goods["switch_chance_per_day"].AsDouble() : 0.05,
            SwitchBetterBy = goods.ContainsKey("switch_better_by") ? goods["switch_better_by"].AsDouble() : 1.4,
        };
        var g = goods["goods"].AsGodotDictionary();
        foreach (var id in g.Keys)
        {
            var d = g[id].AsGodotDictionary();
            spec.Goods.Add(new Sim.GoodSpec
            {
                Id = id.AsString(), Name = d["name"].AsString(), MadeBy = d["made_by"].AsString(), BasePrice = d["base_price"].AsDouble(),
                MadePerWorker = d["made_per_worker"].AsDouble(), UsedPerPerson = d["used_per_person"].AsDouble(), KeepDays = d["keep_days"].AsDouble(),
            });
        }
        var bonus = goods["biome_bonus"].AsGodotDictionary();
        foreach (var b in bonus.Keys)
        {
            if (bonus[b].VariantType != Variant.Type.Dictionary)
                continue;
            var m = bonus[b].AsGodotDictionary();
            spec.BiomeBonus[b.AsString()] = m.Keys.ToDictionary(k => k.AsString(), k => m[k].AsDouble());
        }
        Sim.Market.Spec = spec;
    }

    /// <summary>`days` of making, using and shipping for every island; writes the stocks back. Returns the ships
    /// sent: [{from, to, good, amount}] (region ids).</summary>
    /// <summary>In (var_to_bytes): [[region, ...], {island: {job: share}}, [ship at sea, ...] or null, {region id: [x, z, radius]}]. Out:
    /// [[what changed in each region], [the ships at sea now], [the ships sent]] (Books.cs).</summary>
    public byte[] Step(byte[] packed, double days, double minutes)
    {
        var p = new Sim.PackedReader(packed);
        p.Array();
        var list = new List<Sim.Region>();
        for (int n = p.Array(); n > 0; n--) list.Add(Books.Region(p));
        var mix = new System.Collections.Generic.Dictionary<string, System.Collections.Generic.Dictionary<string, double>>();
        for (int n = p.Dict(); n > 0; n--) { var k = p.Str(); mix[k] = Books.Numbers(p); }
        var atSea = new List<Sim.Shipment>();
        for (int n = p.Array(); n > 0; n--) atSea.Add(Ship(p));
        var where = new System.Collections.Generic.Dictionary<string, Sim.Port>();
        for (int n = p.Dict(); n > 0; n--)
        {
            var k = p.Str(); p.Array();
            where[k] = new Sim.Port { X = p.Num(), Z = p.Num(), Radius = p.Num() };
        }
        var ships = Sim.Market.Step(list, mix, days, minutes, atSea, where);
        var w = new Sim.PackedWriter(16384);
        w.Array(3).Array(list.Count);
        foreach (var r in list)
        {
            w.Dict(4).Str("estate").Num(r.Estate);
            Books.Numbers(w.Str("market"), r.Market).Str("wealth").Num(r.Wealth);
            Books.News(w, r);
        }
        foreach (var fleet in new[] { atSea, ships })
        {
            w.Array(fleet.Count);
            foreach (var s in fleet)
                w.Dict(13).Str("id").Str(s.Id).Str("from").Str(s.From).Str("to").Str(s.To).Str("good").Str(s.Good).Str("amount").Num(s.Amount)
                    .Str("depart").Num(s.Depart).Str("arrive").Num(s.Arrive).Str("fx").Num(s.FromX).Str("fz").Num(s.FromZ).Str("tx").Num(s.ToX)
                    .Str("tz").Num(s.ToZ).Str("robbed").Bool(s.Robbed).Str("by").Str(s.By);
        }
        return w.Done();
    }

    static Sim.Shipment Ship(Sim.PackedReader p)
    {
        var s = new Sim.Shipment();
        for (int n = p.Dict(); n > 0; n--)
            switch (p.Str())
            {
                case "id": s.Id = p.Str(); break;
                case "from": s.From = p.Str(); break;
                case "to": s.To = p.Str(); break;
                case "good": s.Good = p.Str(); break;
                case "amount": s.Amount = p.Num(); break;
                case "depart": s.Depart = p.Num(); break;
                case "arrive": s.Arrive = p.Num(); break;
                case "fx": s.FromX = p.Num(); break;
                case "fz": s.FromZ = p.Num(); break;
                case "tx": s.ToX = p.Num(); break;
                case "tz": s.ToZ = p.Num(); break;
                case "robbed": s.Robbed = p.Num() != 0.0; break;
                case "by": s.By = p.Str(); break;
                default: p.Skip(); break;
            }
        return s;
    }

    /// <summary>A unit of `good` on this island now (base price if it has no market yet).</summary>
    public double Price(byte[] region, string good)
    {
        var r = Books.Region(region);
        Sim.Market.SetUp(r);
        return Sim.Market.Price(good, r);
    }

    /// <summary>Where a ship at sea is now, from its route and the clock: [x, z].</summary>
    public Array Where(Dictionary ship, double minutes)
    {
        var (x, z) = Sim.Market.Where(FromDict(ship), minutes);
        return new Array { x, z };
    }

    public static Dictionary ToDict(Sim.Shipment s) => new Dictionary
    {
        { "id", s.Id }, { "from", s.From }, { "to", s.To }, { "good", s.Good }, { "amount", s.Amount }, { "depart", s.Depart },
        { "arrive", s.Arrive }, { "fx", s.FromX }, { "fz", s.FromZ }, { "tx", s.ToX }, { "tz", s.ToZ }, { "robbed", s.Robbed }, { "by", s.By },
    };

    public static Sim.Shipment FromDict(Dictionary d) => new Sim.Shipment
    {
        Id = d["id"].AsString(), From = d["from"].AsString(), To = d["to"].AsString(), Good = d["good"].AsString(), Amount = d["amount"].AsDouble(),
        Depart = d["depart"].AsDouble(), Arrive = d["arrive"].AsDouble(), FromX = d["fx"].AsDouble(), FromZ = d["fz"].AsDouble(),
        ToX = d["tx"].AsDouble(), ToZ = d["tz"].AsDouble(), Robbed = d.ContainsKey("robbed") && d["robbed"].AsBool(), By = d.ContainsKey("by") ? d["by"].AsString() : "",
    };

    public static Dictionary ToDict(System.Collections.Generic.Dictionary<string, double> m)
    {
        var d = new Dictionary();
        foreach (var kv in m) d[kv.Key] = kv.Value;
        return d;
    }
}
