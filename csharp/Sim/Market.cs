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

    /// <summary>Goods at sea (ADR-001): they left the seller at Depart and reach the buyer at Arrive, unless robbed.</summary>
    public sealed class Shipment
    {
        public string Id, From, To, Good;
        public double Amount;
        public double Depart, Arrive;  // game minutes
        public double FromX, FromZ, ToX, ToZ;  // the route, shore to shore
        public string By = "";  // who took it, if they were known
        public bool Robbed;  // taken at sea: never arrives (its island hears when it's overdue)
    }

    public sealed class Port
    {
        public double X, Z, Radius;
    }

    public static class Market
    {
        public const double ShipShare = 0.25;  // share of an island's spare stock its ships carry each day
        public const double ShipIfDearerBy = 1.5;  // only worth a voyage if the price there is this much higher
        public const double Wholesale = 0.6;  // a shipload's price, of what the goods fetch on that island
        public const double BuyShare = 0.08;  // an island spends at most this part of its purse on one cargo
        public const double RouteEvery = 360.0;  // game minutes between two ships on the same route (ADR-002)
        public const double ShipSpeed = 9.0;  // metres per game minute (= per real second: the ship you see sails this fast)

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
        /// <summary>ports: {region id: where the island is}. transit: the ships at sea, kept by the game; arrivals are
        /// delivered (or, if robbed, reported overdue) and removed from it; new voyages are added to it and returned.</summary>
        public static List<Shipment> Step(IList<Region> regions, IDictionary<string, Dictionary<string, double>> shares, double days, double minutes,
            List<Shipment> transit = null, IDictionary<string, Port> ports = null)
        {
            if (transit != null)
                Deliver(regions, transit, minutes);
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
            bool voyages = transit != null && ports != null;
            foreach (var g in Spec.Goods)
            {
                // ADR-002: with voyages, the two islands with most to spare each send a real load (not a trickle every
                // tick), at most one ship per route every RouteEvery minutes. Without them (tests): the old daily trickle.
                var sellers = ids.Where(r => r.Market[g.Id] - Use(g, r) * g.KeepDays > 0.0)
                    .OrderByDescending(r => r.Market[g.Id] - Use(g, r) * g.KeepDays).Take(voyages ? 2 : 1).ToList();
                foreach (var seller in sellers)
                {
                    double spareBest = seller.Market[g.Id] - Use(g, seller) * g.KeepDays;
                    Region buyer = null;  // whoever the load earns most from: what it fetches there x what they lack and can pay
                    double most = 0.0;
                    foreach (var r in ids)
                    {
                        if (r == seller || r.Population <= 0)
                            continue;
                        double price = Price(g, r), lacks = Math.Max(Use(g, r) * g.KeepDays * 1.5 - r.Market[g.Id], 0.0);
                        double earns = Math.Min(Math.Min(spareBest * ShipShare, lacks), Math.Max(r.Purse, 0.0) * BuyShare / (price * Wholesale)) * price;
                        if (earns > most && price >= Price(g, seller) * ShipIfDearerBy)
                            (most, buyer) = (earns, r);
                    }
                    if (buyer == null || Price(g, buyer) < Price(g, seller) * ShipIfDearerBy)
                        continue;
                    if (voyages && transit.Count(t => t.From == seller.Id) >= seller.Ships)
                        continue;  // ADR-009: every trader it has is at sea (or on the bottom)
                    if (voyages && transit.Any(t => t.From == seller.Id && t.To == buyer.Id && t.Good == g.Id && minutes - t.Depart < RouteEvery))
                        continue;  // a ship already left on this route not long ago
                    double amount = spareBest * (voyages ? ShipShare : Math.Clamp(ShipShare * days, 0.0, 1.0));
                    amount = Math.Min(amount, Math.Max(buyer.Purse, 0.0) * BuyShare / (Price(g, buyer) * Wholesale));  // (nobody sails to an island that can't pay)
                    if (amount < 1.0)
                        continue;
                    seller.Market[g.Id] -= amount;
                    var ship = new Shipment { Id = $"{(long)minutes}_{seller.Id}_{g.Id}", From = seller.Id, To = buyer.Id, Good = g.Id, Amount = amount, Depart = minutes, Arrive = minutes };
                    if (!voyages || !ports.ContainsKey(seller.Id) || !ports.ContainsKey(buyer.Id))
                    {
                        seller.Put(buyer.Pay(amount * Price(g, buyer) * Wholesale, 1.0));
                        buyer.Market[g.Id] += amount;  // no voyage to model (tests, old callers): it arrives at once
                        AddNews(buyer, minutes, "cargo_" + g.Id, $"Ships from {seller.Name} brought {g.Name.ToLowerInvariant()} to {buyer.Name}.");
                    }
                    else
                    {
                        var a = ports[seller.Id];
                        var b = ports[buyer.Id];
                        double dx = b.X - a.X, dz = b.Z - a.Z, len = Math.Max(Math.Sqrt(dx * dx + dz * dz), 1.0);
                        (ship.FromX, ship.FromZ) = (a.X + dx / len * (a.Radius + 60.0), a.Z + dz / len * (a.Radius + 60.0));
                        (ship.ToX, ship.ToZ) = (b.X - dx / len * (b.Radius + 40.0), b.Z - dz / len * (b.Radius + 40.0));
                        double sea = Math.Sqrt((ship.ToX - ship.FromX) * (ship.ToX - ship.FromX) + (ship.ToZ - ship.FromZ) * (ship.ToZ - ship.FromZ));
                        ship.Arrive = minutes + sea / ShipSpeed;
                        transit.Add(ship);
                    }
                    ships.Add(ship);
                }
            }
            return ships;
        }

        /// <summary>Ships whose voyage is over: the cargo lands (news), or a robbed one is reported overdue (news) and is gone.</summary>
        static void Deliver(IList<Region> regions, List<Shipment> transit, double minutes)
        {
            foreach (var ship in transit.ToList())
            {
                if (minutes < ship.Arrive)
                    continue;
                transit.Remove(ship);
                var buyer = regions.FirstOrDefault(r => r.Id == ship.To);
                var seller = regions.FirstOrDefault(r => r.Id == ship.From);
                if (buyer == null)
                    continue;
                SetUp(buyer);
                var g = Spec.Good(ship.Good);
                string what = g != null ? g.Name.ToLowerInvariant() : ship.Good;
                if (ship.Robbed)
                {
                    AddNews(buyer, minutes, "lost_" + ship.Good, $"The {what} ship from {seller?.Name ?? "abroad"} never came. {(ship.By != "" ? $"It was {ship.By}, they say." : "Pirates, they say.")}");
                    continue;
                }
                if (g != null && seller != null)  // paid for as it is landed, at what it is worth there now
                    seller.Put(buyer.Pay(ship.Amount * Price(g, buyer) * Wholesale, BuyShare * 1.5));
                buyer.Market[ship.Good] = (buyer.Market.TryGetValue(ship.Good, out var st) ? st : 0.0) + ship.Amount;
                AddNews(buyer, minutes, "cargo_" + ship.Good, $"Ships from {seller?.Name ?? "abroad"} brought {what} to {buyer.Name}.");
            }
        }

        /// <summary>Where a ship is now along its route (it sails straight from shore to shore).</summary>
        public static (double X, double Z) Where(Shipment s, double minutes)
        {
            double t = Math.Clamp((minutes - s.Depart) / Math.Max(s.Arrive - s.Depart, 1.0), 0.0, 1.0);
            return (s.FromX + (s.ToX - s.FromX) * t, s.FromZ + (s.ToZ - s.FromZ) * t);
        }

        /// <summary>A raid carries off part of every stock.</summary>
        public static void Plunder(Region r, double share, Region to = null, double most = double.MaxValue)
        {
            if (r.Market == null)
                return;
            foreach (var k in r.Market.Keys.ToList())
            {
                double took = Math.Min(r.Market[k] * share, most);
                if (to != null && to != r) { SetUp(to); to.Market[k] = to.Market.GetValueOrDefault(k) + took; }
                r.Market[k] -= took;
            }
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
