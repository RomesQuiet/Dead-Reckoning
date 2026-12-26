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
    public Array Step(Dictionary regions, Dictionary shares, double days, double minutes, Array transit = null, Dictionary ports = null)
    {
        var atSea = transit == null ? null : transit.Select(v => FromDict(v.AsGodotDictionary())).ToList();
        System.Collections.Generic.Dictionary<string, Sim.Port> where = null;
        if (ports != null)
        {
            where = new System.Collections.Generic.Dictionary<string, Sim.Port>();
            foreach (var k in ports.Keys)
            {
                var p = ports[k].AsGodotArray();
                where[k.AsString()] = new Sim.Port { X = p[0].AsDouble(), Z = p[1].AsDouble(), Radius = p[2].AsDouble() };
            }
        }
        var list = new List<Sim.Region>();
        foreach (var k in regions.Keys)
            list.Add(LedgerBridge.ToRegion(regions[k].AsGodotDictionary()));
        var mix = new System.Collections.Generic.Dictionary<string, System.Collections.Generic.Dictionary<string, double>>();
        foreach (var k in shares.Keys)
        {
            var m = shares[k].AsGodotDictionary();
            mix[k.AsString()] = m.Keys.ToDictionary(x => x.AsString(), x => m[x].AsDouble());
        }
        var ships = Sim.Market.Step(list, mix, days, minutes, atSea, where);
        if (transit != null)
        {
            transit.Clear();
            foreach (var sh in atSea)
                transit.Add(ToDict(sh));
        }
        foreach (var r in list)
        {
            var d = regions[r.Id].AsGodotDictionary();
            d["market"] = ToDict(r.Market);
            d["wealth"] = r.Wealth;
            var news = new Array();
            foreach (var n in r.News)
                news.Add(new Dictionary { { "minutes", n.Minutes }, { "kind", n.Kind }, { "text", n.Text } });
            d["news"] = news;
        }
        var out_ = new Array();
        foreach (var sh in ships)
            out_.Add(ToDict(sh));
        return out_;
    }

    /// <summary>A unit of `good` on this island now (base price if it has no market yet).</summary>
    public double Price(Dictionary region, string good)
    {
        var r = LedgerBridge.ToRegion(region);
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
