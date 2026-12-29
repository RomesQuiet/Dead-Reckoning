// The Ledger (M2.3, C# since Phase 1.7 C1): every island is a REGION of numbers, living on whether anyone is
// there or not. The few people you can meet (Living) are the visible tip; the Ledger is everyone else.
// Per region: population, food (units in stock), wealth (coins per person), mood (0..1), control, unrest.
// Each day: produce food, eat, trade surpluses to hungry regions, grow or starve, mood follows.
// Pure + deterministic: no Godot types, no clock, no randomness except Create's seeded one.
// Ported line by line from src/sim/ledger.gd; the numbers must match it exactly (SimTests: golden values).

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class News
    {
        public double Minutes;
        public string Kind;
        public string Text;
    }

    public sealed class Region
    {
        public string Id = "";
        public string Name = "";
        public long Population;
        public double FoodRate;  // food made per person per day
        public double Food;
        public double Wealth;
        public double Mood;
        public string Control = "independent";
        public bool Unrest;
        public double Births;  // parts of a person still to come (or to go)
        public double? Leaving;  // fractions of people on their way out add up over steps (null = never set)
        public double? RebelSupport;  // factions: unrest turned into support for the rebels (null = never set)
        public string Biome = "";  // what the land is like (C4: what it's good for)
        public double Boats = 1.0, Homes = 1.0;  // ADR-009: share of the fishing boats it needs, of its houses that stand
        public double Ships = double.MaxValue;  // traders of its own (not set = as many as it likes)
        public Dictionary<string, double> Market;  // C4: stock of each trade good (null = not set up yet)
        public List<News> News = new List<News>();
        public double Estate;  // coins nobody is left to own (everybody died): the World Government collects them
        public double? Room;  // how many the land carries (null = as many as like)
        public double Flow;  // coins that came in (+) or went out (-) since this copy was made (Population's own thread)

        // ADR-021: coins are never made. The island's purse = Wealth x Population; these are the only ways in and out of it.
        public double Purse => Population > 0 ? Wealth * Population : 0.0;
        /// <summary>The island pays what it can of `want`: at most `share` of its purse. Returns what it paid.</summary>
        public double Pay(double want, double share = 0.1)
        {
            if (Population <= 0 || want <= 0.0) return 0.0;
            double got = Math.Min(want, Math.Max(Purse, 0.0) * share);
            Wealth -= got / Population; Flow -= got; return got;
        }
        /// <summary>Coins come to the island.</summary>
        public void Put(double coins)
        {
            if (Population > 0) Wealth += coins / Population; else Estate += coins;
            Flow += coins;
        }
        /// <summary>More or fewer people; the purse stays what it was. Newcomers to an empty island find its estate.</summary>
        public void People(long n)
        {
            n = Math.Max(n, 0); double purse = Purse; bool none = Population <= 0;
            Population = n;
            if (n == 0) { Estate += purse; Wealth = 0.0; }
            else { if (none) { purse = Estate; Estate = 0.0; } Wealth = purse / n; }
        }
    }

    public sealed class Move
    {
        public string From;
        public string To;
        public long People;
    }

    /// <summary>A region template's starting ranges (data/worldgen.json "regions").</summary>
    public sealed class RegionTemplate
    {
        public double[] Population = { 0, 0 };
        public double[] FoodPerPerson = { 1, 1 };
        public double[] Wealth = { 0, 0 };
    }

    public sealed class IslandInfo
    {
        public string Id;
        public string Name;
        public string Template;
        public double Radius;
    }

    public static class Ledger
    {
        public const double FoodPerPerson = 1.0;  // food units a person eats per day
        public const double BasePrice = 150.0;  // coins per meal when food is normal (x50 money scale, 2026-11-30)
        public const double TradeShare = 0.25;  // share of a surplus traders ship each day
        public const double UnrestMood = 0.25;  // below this mood a region turns restless
        public const double LeaveShare = 0.03;  // share of a suffering region's people who leave per day
        public const double BetterBy = 0.2;
        // ADR-021: how the books keep themselves going, with not a coin more or less in the world
        public const double Wholesale = 0.25;  // what a shipload of food costs, of the price of a meal where it comes from
        public const double Growth = 0.012;  // births a day on empty land; none where the land is full (Region.Room)
        public const double KeepsDays = 60.0;  // days of food a store can hold before it rots
        public const double BirthFood = 20.0;  // food a new islander has eaten before they count
        public const double RoomOver = 1.3;  // a new world's islands could carry this many times their people
        public const double Pull = 3.0;  // times as many coins a head, and people sail there
        public const int Settlers = 20;  // who sail out to an island where nobody is left
        public const double SettleAfter = 30.0;  // ...once it has lain empty for so many days

        /// <summary>The starting numbers of every island. order = the islands' order (results keep it).</summary>
        public static List<Region> Create(IList<IslandInfo> islands, IDictionary<string, RegionTemplate> templates, long seed)
        {
            var rng = new Rng((ulong)(seed + 9001));
            var regions = new List<Region>();
            foreach (var isl in islands)
            {
                var t = templates.TryGetValue(isl.Template, out var found) ? found : templates["village"];
                double size = isl.Template == "start" ? 1.0 : isl.Radius / 500.0;  // bigger islands hold more people
                long pop = (long)(rng.Range(t.Population[0], t.Population[1]) * Math.Max(size, 0.1));
                regions.Add(new Region
                {
                    Id = isl.Id, Name = isl.Name, Population = pop,
                    FoodRate = rng.Range(t.FoodPerPerson[0], t.FoodPerPerson[1]),
                    Food = pop * rng.Range(5.0, 20.0),
                    Wealth = rng.Range(t.Wealth[0], t.Wealth[1]),
                    Mood = rng.Range(0.5, 0.8), Room = Math.Max(pop * RoomOver, 10.0),
                });
            }
            return regions;
        }

        /// <summary>`days` of time for all regions (fractions are fine). Returns the migrations that happened.</summary>
        public static List<Move> Step(IList<Region> regions, double days, double minutes)
        {
            var ids = regions.OrderBy(r => r.Id, StringComparer.Ordinal).ToList();  // order must not change the result
            foreach (var r in ids)
            {
                double made = r.Population * r.FoodRate * (0.7 + 0.3 * r.Boats) * (0.75 + 0.25 * r.Homes) * Effort(r) * days;
                double eaten = r.Population * FoodPerPerson * days;
                r.Food = Math.Max(r.Food + made - eaten, 0.0);
                if (r.Food > r.Population * KeepsDays) r.Food = r.Population * KeepsDays;  // (more than a store can keep rots)
            }
            Trade(ids, days, minutes);
            foreach (var r in ids)
            {
                double stockDays = Stock(r);
                bool beforeUnrest = r.Unrest;
                // Growth: fed + happy grows slowly; hunger kills and drives people away.
                double growth = 0.0;
                if (stockDays < 1.0)
                {
                    growth = -0.02 * days;
                    AddNews(r, minutes, "famine", $"Food has run out on {r.Name}.");
                }
                else if (stockDays > 3.0 && r.Mood > 0.4)
                {
                    double room = r.Room ?? r.Population * RoomOver;
                    growth = Growth * Math.Max(1.0 - r.Population / Math.Max(room, 1.0), 0.0) * Math.Min((stockDays - 3.0) / 5.0, 1.0) * days;
                }
                if (r.Population > 0 && growth != 0.0)
                {
                    r.Births += r.Population * growth;  // (parts of a person add up: small islands grow too)
                    long n = (long)Math.Truncate(r.Births);
                    if (n != 0)
                    {
                        r.Births -= n;
                        if (n > 0) r.Food = Math.Max(r.Food - n * BirthFood, 0.0);
                        r.People(r.Population + n);
                    }
                }
                // Mood drifts toward what life is like: food first, then money (which can't buy food that isn't there).
                double target = Math.Clamp(0.15 + Math.Clamp(stockDays / 15.0, 0.0, 0.6) + Math.Clamp(r.Wealth / 5000.0, 0.0, 0.25)
                    - (stockDays < 1.0 ? 0.35 : 0.0), 0.0, 1.0);
                r.Mood = Lerp(r.Mood, target, Math.Clamp(0.3 * days, 0.0, 1.0));
                r.Unrest = r.Mood < UnrestMood && r.Population > 0;
                if (r.Unrest && !beforeUnrest)
                    AddNews(r, minutes, "unrest", $"People on {r.Name} are angry; there's talk of rising up.");
            }
            return Migrate(ids, days, minutes);
        }

        // People leave regions in famine or unrest for the happiest region that has food (if it's clearly better).
        static List<Move> Migrate(List<Region> ids, double days, double minutes)
        {
            var moves = new List<Move>();
            foreach (var r in ids)
            {
                if (r.Population <= 0 || !(r.Unrest || Stock(r) < 2.0))
                    continue;
                Region best = null;
                foreach (var o in ids)
                {
                    if (o != r && o.Population > 0 && Stock(o) > 5.0 && o.Mood >= r.Mood + BetterBy && (best == null || o.Mood > best.Mood))
                        best = o;
                }
                if (best == null)
                    continue;
                r.Leaving = (r.Leaving ?? 0.0) + r.Population * LeaveShare * days;
                long n = Math.Min((long)r.Leaving.Value, r.Population);
                if (n <= 0)
                    continue;
                r.Leaving -= n;
                Sail(r, best, n, 3.0);
                moves.Add(new Move { From = r.Id, To = best.Id, People = n });
                AddNews(r, minutes, "leaving", $"Families are leaving {r.Name} for {best.Name}.");
                AddNews(best, minutes, "arriving", $"Newcomers from {r.Name} are arriving on {best.Name}.");
            }
            // Coins draw people: from the poorest island there is to the one with most a head, while there is room and food for them.
            Region rich = null, poor = null;
            foreach (var o in ids)
            {
                if (o.Population <= 0) continue;
                if (o.Population < (o.Room ?? double.MaxValue) && Stock(o) > 3.0 && (rich == null || o.Wealth > rich.Wealth)) rich = o;
                if (o.Population > 200 && (poor == null || o.Wealth < poor.Wealth)) poor = o;
            }
            if (rich != null && poor != null && rich != poor && rich.Wealth > Math.Max(poor.Wealth, 300.0) * Pull)
            {
                poor.Leaving = (poor.Leaving ?? 0.0) + Math.Min(poor.Population * 0.002, rich.Room.HasValue ? (rich.Room.Value - rich.Population) * 0.1 : 1e9) * days;
                long n = (long)poor.Leaving.Value;
                if (n > 0)
                {
                    poor.Leaving -= n;
                    Sail(poor, rich, n, 3.0);
                    moves.Add(new Move { From = poor.Id, To = rich.Id, People = n });
                    AddNews(poor, minutes, "fortune", $"People are off to {rich.Name}: they say there is money there.");
                }
            }
            // An island where nobody is left: after a while people from the liveliest one that has plenty settle there.
            foreach (var r in ids)
            {
                if (r.Population > 0 || r.Name == "")
                    continue;
                r.Leaving = Math.Max(r.Leaving ?? 0.0, 0.0) + days;  // (here: days it has lain empty)
                if (r.Leaving < SettleAfter)
                    continue;
                Region from = null;
                foreach (var o in ids)
                    if (o.Population > Settlers * 10 && Stock(o) > 5.0 && o.Mood > 0.5 && (from == null || o.Population > from.Population))
                        from = o;
                if (from == null)
                    continue;
                r.Leaving = 0.0;
                r.Mood = 0.6;
                r.News.Clear();
                Sail(from, r, Settlers, 20.0);
                moves.Add(new Move { From = from.Id, To = r.Id, People = Settlers });
                AddNews(r, minutes, "settled", $"People from {from.Name} have come to live on {r.Name}, where nobody was left.");
                AddNews(from, minutes, "settlers", $"A shipload of people left {from.Name} to start again on {r.Name}.");
            }
            return moves;
        }

        /// <summary>People go from one island to another, with their share of the coins and some days of food out of the stores.</summary>
        static void Sail(Region from, Region to, long n, double foodEach)
        {
            double coins = Math.Max(from.Wealth, 0.0) * n, food = Math.Min(n * foodEach, from.Food);
            from.Put(-coins);
            from.People(from.Population - n);
            to.People(to.Population + n);
            to.Put(coins);
            from.Food -= food;
            to.Food += food;
        }

        // Traders ship part of each surplus to the hungriest region; the seller gets richer.
        static void Trade(List<Region> ids, double days, double minutes)
        {
            foreach (var seller in ids)
            {
                double spare = seller.Food - seller.Population * FoodPerPerson * 6.0;  // keep six days for yourself
                if (spare <= 0.0)
                    continue;
                Region buyer = null;
                foreach (var o in ids)
                {
                    if (o != seller && o.Population > 0 && Stock(o) < 5.0 && (buyer == null || Stock(o) < Stock(buyer)))
                        buyer = o;
                }
                if (buyer == null)
                    continue;
                double each = Price(seller) * Wholesale;
                double amount = Math.Min(spare * Math.Clamp(TradeShare * days, 0.0, 1.0), Math.Max(buyer.Population * FoodPerPerson * 10.0 - buyer.Food, 0.0));
                amount = Math.Min(amount, Math.Max(buyer.Purse, 0.0) * Math.Min(0.5 * days, 0.5) / each);  // (no coins, no food: the World Government's relief buys it)
                if (amount <= 0.0)
                    continue;
                seller.Food -= amount;
                buyer.Food += amount;
                seller.Put(buyer.Pay(amount * each, 1.0));
                if (amount > buyer.Population * 0.5)
                    AddNews(buyer, minutes, "trade_" + seller.Id, $"Ships from {seller.Name} brought food to {buyer.Name}.");
            }
        }

        /// <summary>Hungry islands fish and sow all they can, full ones let the nets hang: what keeps the stores from emptying and from bursting.</summary>
        static double Effort(Region r) => Math.Clamp(1.5 - 0.05 * Stock(r), 0.6, 1.5);

        /// <summary>Days of food left.</summary>
        public static double Stock(Region r) => r.Food / Math.Max(r.Population * FoodPerPerson, 1.0);

        /// <summary>Coins a meal costs here: scarce food is dear (x4 at most), plenty is cheap (x0.7).</summary>
        public static double Price(Region r) =>
            r.Population > 0 ? BasePrice * Math.Clamp(10.0 / Math.Max(Stock(r), 0.1), 0.7, 4.0) : BasePrice;

        /// <summary>How much a wage is worth here (Living: wage per hour x this).</summary>
        public static double WageFactor(Region r) => Math.Clamp(r.Wealth / 2000.0, 0.0, 2.5);

        /// <summary>One line someone from here would say about their island (news first, then how things are).</summary>
        public static string TalkLine(Region r, double now)
        {
            if (r.News.Count > 0 && now - r.News[^1].Minutes < 2880.0)
                return r.News[^1].Text;
            double s = Stock(r);
            if (s < 2.0)
                return $"Food's running out on {r.Name}.";
            if (r.Unrest)
                return "People here are angry. Something's going to break.";
            if (s > 20.0 && r.Mood > 0.6)
                return $"Good times on {r.Name}: full stores, full bellies.";
            return "";
        }

        /// <summary>The news a trader hears from other islands: the most recent item anywhere else that a ship could
        /// have brought by now (delays: minutes from each region id to here). regions in stored order (ties: the first).</summary>
        public static string RumorFromElsewhere(IList<Region> regions, string here, double now, IDictionary<string, double> delays = null)
        {
            News best = null;
            foreach (var r in regions)
            {
                if (r.Id == here)
                    continue;
                double delay = delays != null && delays.TryGetValue(r.Id, out var dl) ? dl : 0.0;  // the ship has to get here first
                foreach (var n in r.News)
                {
                    double age = now - n.Minutes - delay;
                    if (age >= 0.0 && age < 2880.0 && (best == null || n.Minutes > best.Minutes))
                        best = n;
                }
            }
            return best != null ? $"They say: {best.Text}" : "";
        }

        static void AddNews(Region r, double minutes, string kind, string text)
        {
            foreach (var n in r.News)  // one of each kind per two days
            {
                if (n.Kind == kind && minutes - n.Minutes < 2880.0)
                    return;
            }
            r.News.Add(new News { Minutes = minutes, Kind = kind, Text = text });
            if (r.News.Count > 6)
                r.News.RemoveAt(0);
        }

        static double Lerp(double from, double to, double weight) => from + (to - from) * weight;
    }

    /// <summary>The simulation's own seeded random numbers (PCG32): the same seed gives the same numbers on
    /// every machine and .NET version.</summary>
    public sealed class Rng
    {
        ulong _state;
        const ulong Inc = 1442695040888963407UL;

        public Rng(ulong seed)
        {
            _state = 0;
            Next();
            _state += seed;
            Next();
        }

        public uint Next()
        {
            ulong old = _state;
            _state = old * 6364136223846793005UL + Inc;
            uint xorshifted = (uint)(((old >> 18) ^ old) >> 27);
            int rot = (int)(old >> 59);
            return (xorshifted >> rot) | (xorshifted << ((-rot) & 31));
        }

        /// <summary>0 (inclusive) .. 1 (exclusive).</summary>
        public double Float() => Next() / 4294967296.0;

        public double Range(double from, double to) => from + (to - from) * Float();
    }
}
