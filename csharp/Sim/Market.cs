// Markets (Phase 1.7 C4): every island has a stock and a price for each trade good (data/goods.json: timber, iron,
// cloth; food stays the Ledger's). Each day an island MAKES goods from how many of its people work each trade
// (the population's real job mix), USES some per person, and ships its spare to the island that pays most.
// Prices follow scarcity, so a raid, a run on the market or a famine shows in them. Pure + deterministic.

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class GoodSpec
    {
        public string Id, Name, MadeBy;
        public double BasePrice, MadePerWorker, UsedPerPerson, KeepDays;
    }

    public sealed class MarketSpec
    {
        public List<GoodSpec> Goods = new List<GoodSpec>();
        public Dictionary<string, Dictionary<string, double>> BiomeBonus = new Dictionary<string, Dictionary<string, double>>();
        public double SwitchChancePerDay = 0.05, SwitchBetterBy = 1.4;

        public GoodSpec Good(string id) => Goods.FirstOrDefault(g => g.Id == id);

        public double Bonus(string biome, string good) =>
            biome != null && BiomeBonus.TryGetValue(biome, out var b) && b.TryGetValue(good, out var x) ? x : 1.0;
    }

    public sealed class Shipment
    {
        public string From, To, Good;
        public double Amount;
    }

    public static class Market
    {
        public const double ShipShare = 0.25;  // share of an island's spare stock its ships carry each day
        public const double ShipIfDearerBy = 1.5;  // only worth a voyage if the price there is this much higher

        /// <summary>The spec the game loaded (data/goods.json); the Living and Population rules read it too.</summary>
        public static MarketSpec Spec = new MarketSpec();

        static double Use(GoodSpec g, Region r) => Math.Max(r.Population, 0) * g.UsedPerPerson;  // per day

        /// <summary>What a unit costs on this island: scarce is dear (x5 at most), plenty cheap (x0.4).</summary>
        public static double Price(GoodSpec g, Region r)
        {
            if (r.Market == null || r.Population <= 0)
                return g.BasePrice;
            double target = Use(g, r) * g.KeepDays;
            double stock = r.Market.TryGetValue(g.Id, out var s) ? s : target;
            return g.BasePrice * Math.Clamp(target / Math.Max(stock, 0.01), 0.4, 5.0);
        }

        public static double Price(string good, Region r)
        {
            var g = Spec.Good(good);
            return g == null ? 0.0 : Price(g, r);
        }

        /// <summary>A new market: a normal stock of everything (prices at base).</summary>
        public static void SetUp(Region r)
        {
            r.Market ??= new Dictionary<string, double>();
            foreach (var g in Spec.Goods)
            {
                if (!r.Market.ContainsKey(g.Id))
                    r.Market[g.Id] = Use(g, r) * g.KeepDays;
            }
        }

        /// <summary>`days` for every island. shares: {island name: {job: share of its people}} (the population's real
        /// mix). Returns the cargo ships sent (the game shows them sailing).</summary>
        public static List<Shipment> Step(IList<Region> regions, IDictionary<string, Dictionary<string, double>> shares, double days, double minutes)
        {
            var ids = regions.OrderBy(r => r.Id, StringComparer.Ordinal).ToList();
            foreach (var r in ids)
            {
                SetUp(r);
                shares.TryGetValue(r.Name, out var mix);
                foreach (var g in Spec.Goods)
                {
                    double workers = r.Population * (mix != null && mix.TryGetValue(g.MadeBy, out var sh) ? sh : 0.0);
                    double made = workers * g.MadePerWorker * Spec.Bonus(r.Biome, g.Id) * days;
                    r.Market[g.Id] = Math.Max(r.Market[g.Id] + made - Use(g, r) * days, 0.0);
                }
            }
            var ships = new List<Shipment>();
            foreach (var g in Spec.Goods)
            {
                Region seller = null, buyer = null;
                double spareBest = 0.0;
                foreach (var r in ids)
                {
                    double spare = r.Market[g.Id] - Use(g, r) * g.KeepDays;
                    if (spare > spareBest)
                    {
                        spareBest = spare;
                        seller = r;
                    }
                }
                foreach (var r in ids)
                {
                    if (r != seller && r.Population > 0 && (buyer == null || Price(g, r) > Price(g, buyer)))
                        buyer = r;
                }
                if (seller == null || buyer == null || Price(g, buyer) < Price(g, seller) * ShipIfDearerBy)
                    continue;
                double amount = spareBest * Math.Clamp(ShipShare * days, 0.0, 1.0);
                if (amount < 1.0)
                    continue;
                double paid = amount * Price(g, buyer);
                seller.Market[g.Id] -= amount;
                buyer.Market[g.Id] += amount;
                seller.Wealth += paid / Math.Max((double)seller.Population, 1.0) * 0.1;
                ships.Add(new Shipment { From = seller.Id, To = buyer.Id, Good = g.Id, Amount = amount });
                AddNews(buyer, minutes, "cargo_" + g.Id, $"Ships from {seller.Name} brought {g.Name.ToLowerInvariant()} to {buyer.Name}.");
            }
            return ships;
        }

        /// <summary>A raid carries off part of every stock.</summary>
        public static void Plunder(Region r, double share)
        {
            if (r.Market == null)
                return;
            foreach (var k in r.Market.Keys.ToList())
                r.Market[k] *= 1.0 - share;
        }

        static void AddNews(Region r, double minutes, string kind, string text)
        {
            foreach (var n in r.News)
            {
                if (n.Kind == kind && minutes - n.Minutes < 2880.0)
                    return;
            }
            r.News.Add(new News { Minutes = minutes, Kind = kind, Text = text });
            if (r.News.Count > 6)
                r.News.RemoveAt(0);
        }
    }
}
