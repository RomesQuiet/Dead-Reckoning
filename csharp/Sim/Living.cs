// The Living sim (M2.3, C# since Phase 1.7 C2): the people of an island live their days even when you're far
// away. Money: meals cost coins (paid to the island's trader); broke people borrow from friends and pay back
// later. Social: awake islanders meet: they chat (and gossip), argue, or fight, by their traits and what they
// think of each other. Everything goes into their memory and a short diary (life_log).
// Ported line by line from src/sim/living.gd (matched it exactly over a long run, then the GDScript rules were
// deleted). Dice: GodotRng, continuing the game's own RandomNumberGenerator.

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    /// <summary>A string -> number map that keeps insertion order (like a GDScript Dictionary: results depend on it).</summary>
    public sealed class OrderedMap
    {
        public readonly List<string> Keys = new List<string>();
        readonly Dictionary<string, double> _values = new Dictionary<string, double>();

        public double Get(string key, double fallback = 0.0) => _values.TryGetValue(key, out var v) ? v : fallback;
        public bool Has(string key) => _values.ContainsKey(key);

        public void Set(string key, double value)
        {
            if (!_values.ContainsKey(key))
                Keys.Add(key);
            _values[key] = value;
        }

        public void Remove(string key)
        {
            if (_values.Remove(key))
                Keys.Remove(key);
        }
    }

    public sealed class MemEntry
    {
        public string Event;
        public string About;
        public double Weight;
        public double? Minutes;  // null = remembered with no clock (pure tests): never fades
    }

    /// <summary>What a character remembers (src/sim/memory.gd): events about someone with a weight; opinion = sum,
    /// faded by age (half every HalfLifeDays). Proud people feel insults more (InsultScale).</summary>
    public sealed class Memory
    {
        public List<MemEntry> Entries = new List<MemEntry>();
        public double Now = -1.0;
        public double HalfLifeDays = 3.0;
        public double InsultScale = 1.0;

        public void Remember(string ev, string about, double weight)
        {
            if (weight < 0.0 && ev.Contains("insult"))
                weight *= InsultScale;
            Entries.Add(new MemEntry { Event = ev, About = about, Weight = weight, Minutes = Now >= 0.0 ? Now : null });
        }

        public bool Has(string ev) => Entries.Any(e => e.Event == ev);
        public bool HasAbout(string ev, string about) => Entries.Any(e => e.Event == ev && e.About == about);

        public double OpinionOf(string who)
        {
            double total = 0.0;
            foreach (var e in Entries)
            {
                if (e.About == who)
                    total += FadedWeight(e);
            }
            return total;
        }

        public double FadedWeight(MemEntry e)
        {
            if (Now < 0.0 || e.Minutes == null)
                return e.Weight;
            double ageDays = Math.Max(Now - e.Minutes.Value, 0.0) / 1440.0;
            return e.Weight * Math.Pow(0.5, ageDays / HalfLifeDays);
        }
    }

    public sealed class LogEntry
    {
        public double Minutes;
        public string Text;
        public string With;
    }

    public sealed class Person
    {
        public string Id = "";
        public string RealName = "";
        public string Island = "";
        public string Role = "";
        public Dictionary<string, double> Traits = new Dictionary<string, double>();
        public double Coins;
        public string Doing = "";
        public OrderedMap Debts = new OrderedMap();
        public List<LogEntry> LifeLog = new List<LogEntry>();
        public long AteDay = -1;
        public string Produces = "";
        public List<string> Family = new List<string>();
        public string Faction = "";
        public OrderedMap Goods = new OrderedMap();
        public Memory Memory = new Memory();
        public object Handle;  // the bridge's own reference back to the game object

        public double Trait(string name, double fallback) => Traits.TryGetValue(name, out var v) ? v : fallback;
    }

    /// <summary>One thing that happened, its fields in a fixed order (the game shows and tests them).</summary>
    public sealed class LivingEvent : List<KeyValuePair<string, object>>
    {
        public LivingEvent Add(string key, object value)
        {
            base.Add(new KeyValuePair<string, object>(key, value));
            return this;
        }

        public string Kind => this.Count > 0 ? (string)this[0].Value : "";
    }

    /// <summary>The rules from src/sim/traits.gd that the people simulation needs. Keep the numbers in sync.</summary>
    public static class TraitRules
    {
        public static double Of(Person p, string name) => p.Trait(name, 0.5);
        public static bool Lends(Person p) => Of(p, "greed") < 0.7;
        public static bool PaysDebts(Person p) => Of(p, "honesty") >= 0.35;
    }

    public static class Living
    {
        public const double FoodPrice = 150.0;  // x50 money scale (2026-11-30)
        public const double LendOpinion = 15.0;  // a lender must think at least this well of the borrower
        public const double RepayAt = 3.0;  // pay a debt back once you have this many meals' worth of coins
        public const double MeetingsPerHour = 0.35;  // per awake person
        public const int LogSize = 12;
        public const int MemoryLimit = 80;  // oldest memories about other islanders are dropped beyond this
        public const double MakePerHour = 2.0;  // goods a fisher/farmer makes per hour of work
        public const double SellAt = 8.0;  // a producer sells once they have this many goods
        public const double TraderKeeps = 20.0;  // a trader's stock beyond this goes to the island's stores

        /// <summary>One step for everyone: `hours` of game time ending at `minutes`. regions: by island NAME.
        /// relation: faction a, faction b -> -100..100 (null = no politics).</summary>
        public static List<LivingEvent> Step(IList<Person> people, double minutes, double hours, GodotRng rng,
            IDictionary<string, Region> regions, Func<string, string, double> relation)
        {
            var events = new List<LivingEvent>();
            long day = (long)(minutes / 1440.0) + 1;
            var islands = new List<string>();
            var byIsland = new Dictionary<string, List<Person>>();
            foreach (var p in people)
            {
                if (p.Island == "")
                    continue;
                if (!byIsland.ContainsKey(p.Island))
                {
                    byIsland[p.Island] = new List<Person>();
                    islands.Add(p.Island);
                }
                byIsland[p.Island].Add(p);
            }
            foreach (var island in islands)
            {
                var folk = byIsland[island];
                regions.TryGetValue(island, out var region);
                double foodPrice = region != null ? Ledger.Price(region) : FoodPrice;
                foreach (var p in folk)
                {
                    if (p.Doing == "work" && p.Produces != "")
                    {
                        p.Goods.Set(p.Produces, p.Goods.Get(p.Produces, 0.0) + MakePerHour * hours);
                        if (p.Goods.Get(p.Produces) >= SellAt)
                            events.Add(Sell(p, folk, region, foodPrice, minutes));
                    }
                    if (p.Doing == "eat" && p.AteDay != day)
                    {
                        events.Add(Meal(p, folk, day, minutes, foodPrice));
                        FamilyDinner(p, folk, minutes);
                    }
                    if (p.Role == "trader")
                        StockIsland(p, region, foodPrice, minutes);
                    Repay(p, folk, minutes, events);
                }
                var awake = folk.Where(p => p.Doing != "sleep").ToList();
                if (awake.Count >= 2)
                {
                    int meetings = Count(awake.Count * MeetingsPerHour * hours, rng);
                    for (int m = 0; m < meetings; m++)
                    {
                        var a = awake[(int)((long)rng.Next() % awake.Count)];
                        var b = awake[(int)((long)rng.Next() % awake.Count)];
                        if (a != b)
                            events.Add(Meet(a, b, minutes, rng, relation));
                    }
                }
                foreach (var p in folk)
                    Prune(p.Memory);
            }
            return events.Where(e => e.Count > 0).ToList();
        }

        // Buying food: from the island's trader if there is one. Broke: borrow from someone who likes you, or go hungry.
        static LivingEvent Meal(Person p, List<Person> folk, long day, double minutes, double foodPrice)
        {
            Person seller = null;
            foreach (var o in folk)
            {
                if (o != p && o.Role == "trader")
                    seller = o;
            }
            if (p.Coins < foodPrice)
            {
                Person lender = null;
                foreach (var o in folk)
                {
                    if (o != p && o.Coins >= foodPrice * 2.0 && o.Memory.OpinionOf(p.Id) >= LendOpinion && TraitRules.Lends(o))
                        lender = o;
                }
                if (lender == null)
                {
                    p.AteDay = day;
                    Write(p, minutes, "couldn't afford food and went hungry");
                    p.Memory.Remember("went_hungry", p.Id, 0.0);
                    return new LivingEvent().Add("kind", "hungry").Add("who", p.Id);
                }
                lender.Coins -= foodPrice;
                p.Coins += foodPrice;
                p.Debts.Set(lender.Id, p.Debts.Get(lender.Id, 0.0) + foodPrice);
                Write(lender, minutes, $"lent {p.RealName} {(long)Math.Ceiling(foodPrice)} coins for food", p.Id);
                Write(p, minutes, $"borrowed {(long)Math.Ceiling(foodPrice)} coins from {lender.RealName} for food", lender.Id);
                lender.Memory.Remember("lent_money", p.Id, 2.0);
                p.Memory.Remember("lent_me_money", lender.Id, 8.0);
            }
            p.Coins -= foodPrice;
            p.AteDay = day;
            if (seller != null)
            {
                seller.Coins += foodPrice;
                seller.Goods.Set("food", Math.Max(seller.Goods.Get("food", 0.0) - 1.0, 0.0));  // the meal comes out of their stock
                Write(p, minutes, $"bought a meal from {seller.RealName}", seller.Id);
                return new LivingEvent().Add("kind", "meal").Add("who", p.Id).Add("from", seller.Id);
            }
            Write(p, minutes, "cooked a meal at home");
            return new LivingEvent().Add("kind", "meal").Add("who", p.Id);
        }

        // Over dinner, family on the same island tells each other what happened to them (that's how a family learns
        // you beat one of them up: only once someone who knows tells them).
        static void FamilyDinner(Person p, List<Person> folk, double minutes)
        {
            foreach (var relative in folk)
            {
                if (!p.Family.Contains(relative.Id))
                    continue;
                foreach (var e in p.Memory.Entries.ToList())
                {
                    if (e.About == relative.Id || e.Event.StartsWith("heard_") || Math.Abs(e.Weight) < 10.0)
                        continue;
                    if (e.Event == "beat_me_up")
                    {
                        if (!relative.Memory.HasAbout("hurt_my_family", e.About))
                        {
                            relative.Memory.Remember("hurt_my_family", e.About, -25.0);
                            Write(relative, minutes, $"heard from {p.RealName} that {(e.About == "player" ? "a stranger" : "someone")} beat them up", p.Id);
                        }
                    }
                    else if (!relative.Memory.HasAbout("heard_" + e.Event, e.About) && !relative.Memory.HasAbout(e.Event, e.About))
                    {
                        relative.Memory.Remember("heard_" + e.Event, e.About, e.Weight * 0.5);
                    }
                }
            }
        }

        // A fisher/farmer sells their catch: to the island's trader, else at the market (into the island's stores).
        static LivingEvent Sell(Person p, List<Person> folk, Region region, double foodPrice, double minutes)
        {
            double units = p.Goods.Get(p.Produces);
            double pay = units * foodPrice * 0.5;
            Person trader = null;
            foreach (var o in folk)
            {
                if (o != p && o.Role == "trader" && o.Coins >= pay)
                    trader = o;
            }
            p.Goods.Set(p.Produces, 0.0);
            p.Coins += pay;
            if (trader != null)
            {
                trader.Coins -= pay;
                trader.Goods.Set("food", trader.Goods.Get("food", 0.0) + units);
                Write(p, minutes, $"sold {(long)units} {p.Produces} to {trader.RealName}", trader.Id);
                trader.Memory.Remember("sold_to_me", p.Id, 1.0);
                return new LivingEvent().Add("kind", "sold").Add("who", p.Id).Add("to", trader.Id).Add("units", units);
            }
            if (region != null)
                region.Food += units;
            Write(p, minutes, $"sold {(long)units} {p.Produces} at the market");
            return new LivingEvent().Add("kind", "sold").Add("who", p.Id).Add("to", "market").Add("units", units);
        }

        // A trader's spare stock goes to the island's stores (the Ledger), for a price.
        static void StockIsland(Person trader, Region region, double foodPrice, double minutes)
        {
            double spare = trader.Goods.Get("food", 0.0) - TraderKeeps;
            if (spare <= 0.0 || region == null)
                return;
            trader.Goods.Set("food", trader.Goods.Get("food") - spare);
            region.Food += spare;
            trader.Coins += spare * foodPrice * 0.6;
            Write(trader, minutes, $"sold {(long)spare} goods to the island's stores");
        }

        static void Repay(Person p, List<Person> folk, double minutes, List<LivingEvent> events)
        {
            if (!TraitRules.PaysDebts(p))
                return;  // a liar keeps the money (their creditor may ask you about it)
            foreach (var creditorId in p.Debts.Keys.ToList())
            {
                double owed = p.Debts.Get(creditorId);
                if (p.Coins < owed + FoodPrice * RepayAt)
                    continue;
                foreach (var o in folk)
                {
                    if (o.Id == creditorId)
                    {
                        p.Coins -= owed;
                        o.Coins += owed;
                        p.Debts.Remove(creditorId);
                        Write(p, minutes, $"paid {o.RealName} back {(long)owed} coins", o.Id);
                        Write(o, minutes, $"got {(long)owed} coins back from {p.RealName}", p.Id);
                        o.Memory.Remember("paid_me_back", p.Id, 6.0);
                        events.Add(new LivingEvent().Add("kind", "repaid").Add("who", p.Id).Add("to", o.Id));
                    }
                }
            }
        }

        /// <summary>Two islanders meet. Kind people who get on chat (and swap gossip); prickly ones argue; enemies may fight.</summary>
        public static LivingEvent Meet(Person a, Person b, double minutes, GodotRng rng, Func<string, string, double> relation)
        {
            double mutual = (a.Memory.OpinionOf(b.Id) + b.Memory.OpinionOf(a.Id)) / 2.0;
            if (a.Faction != "" && b.Faction != "" && relation != null && relation(a.Faction, b.Faction) < -50.0)
                mutual -= 30.0;  // a navy sailor and a pirate on the same island: trouble
            double kindness = (a.Trait("kindness", 0.5) + b.Trait("kindness", 0.5)) / 2.0;
            double temper = Math.Max(a.Trait("aggression", 0.0), b.Trait("aggression", 0.0));
            if (temper > 0.7 && mutual < -15.0 && rng.Randf() < 0.5)
                return Fight(a, b, minutes, rng);
            if (rng.Randf() < kindness + mutual / 100.0 - temper * 0.3)
            {
                foreach (var (x, y) in new[] { (a, b), (b, a) })
                {
                    x.Memory.Remember("chatted", y.Id, 3.0);
                    Write(x, minutes, $"chatted with {y.RealName}", y.Id);
                }
                Gossip(a, b, minutes);
                Gossip(b, a, minutes);
                return new LivingEvent().Add("kind", "chat").Add("a", a.Id).Add("b", b.Id);
            }
            if (temper > 0.4 && rng.Randf() < temper - kindness * 0.5)
            {
                foreach (var (x, y) in new[] { (a, b), (b, a) })
                {
                    x.Memory.Remember("argued", y.Id, -6.0);
                    Write(x, minutes, $"argued with {y.RealName}", y.Id);
                }
                return new LivingEvent().Add("kind", "argue").Add("a", a.Id).Add("b", b.Id);
            }
            return new LivingEvent();
        }

        static LivingEvent Fight(Person a, Person b, double minutes, GodotRng rng)
        {
            double aPower = a.Trait("bravery", 0.5) + a.Trait("aggression", 0.5) + rng.Randf();
            double bPower = b.Trait("bravery", 0.5) + b.Trait("aggression", 0.5) + rng.Randf();
            var winner = aPower >= bPower ? a : b;
            var loser = winner == a ? b : a;
            double taken = Math.Min(loser.Coins, FoodPrice * 2.0);
            loser.Coins -= taken;
            winner.Coins += taken;
            loser.Memory.Remember("beat_me_up", winner.Id, -20.0);
            winner.Memory.Remember("fought", loser.Id, -5.0);
            Write(winner, minutes, $"fought {loser.RealName} and won", loser.Id);
            Write(loser, minutes, $"got beaten up by {winner.RealName} and lost {(long)taken} coins", winner.Id);
            return new LivingEvent().Add("kind", "fight").Add("winner", winner.Id).Add("loser", loser.Id);
        }

        // The teller passes on their strongest first-hand memory about someone else (the player too) at half weight.
        static void Gossip(Person teller, Person listener, double minutes)
        {
            MemEntry best = null;
            foreach (var e in teller.Memory.Entries)
            {
                if (e.Event.StartsWith("heard_") || e.About == teller.Id || e.About == listener.Id || Math.Abs(e.Weight) < 10.0)
                    continue;
                if (listener.Memory.HasAbout(e.Event, e.About) || listener.Memory.HasAbout("heard_" + e.Event, e.About))
                    continue;
                if (best == null || Math.Abs(e.Weight) > Math.Abs(best.Weight))
                    best = e;
            }
            if (best == null)
                return;
            listener.Memory.Remember("heard_" + best.Event, best.About, best.Weight * 0.5);
            Write(listener, minutes, $"heard some gossip from {teller.RealName} about {(best.About == "player" ? "you" : "someone")}", teller.Id);
        }

        /// <summary>Adds a line to someone's diary (verb phrase, past tense).</summary>
        public static void Write(Person p, double minutes, string text, string withId = "")
        {
            p.LifeLog.Add(new LogEntry { Minutes = minutes, Text = text, With = withId });
            if (p.LifeLog.Count > LogSize)
                p.LifeLog.RemoveAt(0);
        }

        // A whole number of events from an expected count (keeps long time jumps fair without looping per minute).
        static int Count(double expected, GodotRng rng)
        {
            int n = (int)expected;
            if (rng.Randf() < expected - n)
                n += 1;
            return Math.Min(n, 40);
        }

        static void Prune(Memory memory)
        {
            int extra = memory.Entries.Count - MemoryLimit;
            int i = 0;
            while (extra > 0 && i < memory.Entries.Count)
            {
                if (memory.Entries[i].About != "player")
                {
                    memory.Entries.RemoveAt(i);
                    extra -= 1;
                }
                else
                {
                    i += 1;
                }
            }
        }
    }
}
