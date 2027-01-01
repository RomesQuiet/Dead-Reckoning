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
    /// <summary>A string -> number map that keeps insertion order (like a GDScript Dictionary: results depend on it).
    /// Empty until the first Set (most of the world's people never owe or own anything: no memory spent on them).</summary>
    public sealed class OrderedMap
    {
        static readonly List<string> NoKeys = new List<string>();
        List<string> _keys;
        Dictionary<string, double> _values;

        public List<string> Keys => _keys ?? NoKeys;  // (read only: change it with Set/Remove)
        public double Get(string key, double fallback = 0.0) => _values != null && _values.TryGetValue(key, out var v) ? v : fallback;
        public bool Has(string key) => _values != null && _values.ContainsKey(key);

        public void Set(string key, double value)
        {
            _values ??= new Dictionary<string, double>();
            _keys ??= new List<string>();
            if (!_values.ContainsKey(key))
                _keys.Add(key);
            _values[key] = value;
        }

        public void Remove(string key)
        {
            if (_values != null && _values.Remove(key))
                _keys.Remove(key);
        }
    }

    /// <summary>A person's traits: name -> 0..1, in one small array (a Dictionary each cost ~400 bytes x a million people; this ~100).
    /// Names get a slot the first time anyone uses them; the order a person's traits were set in is kept.</summary>
    public sealed class TraitSet : IEnumerable<KeyValuePair<string, double>>
    {
        static readonly List<string> Names = new List<string>();
        static readonly Dictionary<string, int> Slots = new Dictionary<string, int>();
        static readonly object Lock = new object();
        double[] _v = Array.Empty<double>();  // NaN = not set
        byte[] _order = Array.Empty<byte>();  // slots in the order they were set

        public static int SlotOf(string name)
        {
            lock (Lock)
            {
                if (!Slots.TryGetValue(name, out int i))
                {
                    i = Names.Count;
                    Names.Add(name);
                    Slots[name] = i;
                }
                return i;
            }
        }

        public bool TryGetValue(string name, out double value)
        {
            value = 0.0;
            int i;
            lock (Lock)
                if (!Slots.TryGetValue(name, out i))
                    return false;
            if (i >= _v.Length || double.IsNaN(_v[i]))
                return false;
            value = _v[i];
            return true;
        }

        public double this[string name]
        {
            get => TryGetValue(name, out var v) ? v : throw new KeyNotFoundException(name);
            set
            {
                int i = SlotOf(name);
                if (i >= _v.Length)
                {
                    int old = _v.Length;
                    Array.Resize(ref _v, i + 1);
                    for (int k = old; k < _v.Length; k++) _v[k] = double.NaN;
                }
                if (double.IsNaN(_v[i]))
                {
                    Array.Resize(ref _order, _order.Length + 1);
                    _order[^1] = (byte)i;
                }
                _v[i] = value;
            }
        }

        public int Count => _order.Length;

        public IEnumerator<KeyValuePair<string, double>> GetEnumerator()
        {
            foreach (byte i in _order)
            {
                string name;
                lock (Lock) name = Names[i];
                yield return new KeyValuePair<string, double>(name, _v[i]);
            }
        }

        System.Collections.IEnumerator System.Collections.IEnumerable.GetEnumerator() => GetEnumerator();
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
        public TraitSet Traits = new TraitSet();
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
        public object Handle;  // the bridge's own reference back to the game object (null = no body right now)
        // C3: everyone else on the island lives as data. These are only used for them (bodies have a routine node).
        public bool Background;  // one of the island's many: no body unless the player is near
        public bool Known;  // ADR-003: simulated as themselves (you've dealt with them, a trader, or family of one); else a stranger in the crowd
        public string BornRole = "";  // the job the seed gave them (saves keep only the strangers whose job changed)
        public double SwitchedAt = -1;  // a stranger's last job change (game minute), and from what: for their diary
        public string SwitchedFrom = "";
        public bool Notable;  // ADR-003 level 3: matters most to the player's story; has a Goal and acts on it
        public string Goal = "";  // "revenge" | "repay" | "collect" | "" (done / none)
        public string TravelTo = "";  // a notable at sea, on the way to this island
        public double ArriveAt = -1;  // game minute they land there
        public bool Out;  // a stranger with a body right now (their share of the crowd purse is in their pocket)
        public double HomeX, HomeZ, HomeY, WorkX, WorkZ;  // where they sleep/eat and where they work
        public int StartWork = 8;  // work from this hour, for 10 hours
        public double Wage;  // coins per hour of work (x the island's wage factor)
        public string Model = "", Color = "";
        public int Row = -1;  // their index in the population
        public double LastUpdate = -1;  // game minute of their last turn (background people without a body)
        public double Elapsed;  // hours this turn covers
        public double Worked = -1;  // after a jump of time: hours of it they worked, and the meals that lay in it (LiveMet and Jump; -1 = by what they do now)
        public Kept Kept;  // you met them, hurt or disarmed them (Met.cs); null = nothing of their own
        public string SailedFrom = "";
        public bool Sworn;  // notable because of what they remember of you: over when that has worn off (a story's notable stays one)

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

    /// <summary>One island's people for a step, with quick lookups (an island can hold thousands: no scans
    /// of everyone per meal). Small islands behave exactly as before (every candidate is looked at, in order).</summary>
    sealed class Island
    {
        public readonly List<Person> Folk;
        public readonly List<Person> Traders = new List<Person>();  // (kept by Population for big islands)
        Dictionary<string, List<Person>> _byId;  // built the first time someone needs it
        const int AskAll = 24;  // up to this many people, a broke person may ask anyone (in order)
        const int Sample = 16;  // more than that: their family and a handful of others

        public Island(List<Person> folk, List<Person> traders = null)
        {
            Folk = folk;
            if (traders != null)
            {
                Traders = traders;
                return;
            }
            foreach (var p in folk)
            {
                if (p.Role == "trader")
                    Traders.Add(p);
            }
        }

        static readonly List<Person> None = new List<Person>();

        public List<Person> WithId(string id)
        {
            if (_byId == null)
            {
                _byId = new Dictionary<string, List<Person>>();
                foreach (var p in Folk)
                {
                    if (!_byId.TryGetValue(p.Id, out var list))
                        _byId[p.Id] = list = new List<Person>();
                    list.Add(p);
                }
            }
            return _byId.TryGetValue(id, out var l) ? l : None;
        }

        /// <summary>The island's last trader who isn't `p` (who sells you your meal).</summary>
        public Person LastTraderBut(Person p)
        {
            for (int i = Traders.Count - 1; i >= 0; i--)
                if (Traders[i] != p)
                    return Traders[i];
            return null;
        }

        public IEnumerable<Person> Relatives(Person p)
        {
            if (Folk.Count <= AskAll)
            {
                foreach (var o in Folk)
                    if (p.Family.Contains(o.Id))
                        yield return o;
                yield break;
            }
            foreach (var id in p.Family)
                foreach (var o in WithId(id))
                    yield return o;
        }

        public IEnumerable<Person> LenderCandidates(Person p, GodotRng rng)
        {
            if (Folk.Count <= AskAll)
                return Folk;
            var pick = new List<Person>(Relatives(p));
            for (int i = 0; i < Sample; i++)
                pick.Add(Folk[(int)(rng.Next() % (uint)Folk.Count)]);
            return pick;
        }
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
                regions.TryGetValue(island, out var region);
                events.AddRange(StepIsland(byIsland[island], minutes, hours, rng, region, relation));
            }
            return events;
        }

        /// <summary>One island's step (Population calls this with its kept lists: no regrouping of thousands).</summary>
        /// <summary>due/traders: given by Population (only the people whose turn it is; its kept traders list), so a tick
        /// never walks through all of an island's thousands. null = work them out here (small groups, tests).</summary>
        public static List<LivingEvent> StepIsland(List<Person> folk, double minutes, double hours, GodotRng rng, Region region,
            Func<string, string, double> relation, List<Person> due = null, List<Person> traders = null)
        {
            var events = new List<LivingEvent>();
            long day = (long)(minutes / 1440.0) + 1;
            double hour = minutes % 1440.0 / 60.0;
            {
                double foodPrice = region != null ? Ledger.Price(region) : FoodPrice;
                double wageFactor = region != null ? Ledger.WageFactor(region) : 1.0;
                var isl = new Island(folk, traders);
                if (due != null)
                {
                    foreach (var p in due)
                        TakeTurn(p, minutes, hour, hours, wageFactor, region);
                }
                else
                {
                due = new List<Person>(folk.Count);  // who updates this tick
                foreach (var p in folk)
                {
                    if (!p.Background || p.Handle != null)
                    {
                        TakeTurn(p, minutes, hour, hours, wageFactor, region);  // bodies (and small test groups): every tick, like before
                        due.Add(p);
                        continue;
                    }
                    // No body: once per game hour each, staggered over the ticks (a sixth of them each 10 minutes), with
                    // the hours since their last turn. Every hour-long window (the noon meal) still gets everyone once.
                    double since = p.LastUpdate < 0 ? hours : (minutes - p.LastUpdate) / 60.0;
                    bool slot = Population.SlotAt(minutes) == p.Row % Population.Slots;  // their 10 minutes of each hour
                    bool turn = p.LastUpdate < 0 || since >= 1.0 || (slot && since > 0.1);  // (> 1 h: a time jump)
                    if (!turn)
                        continue;
                    TakeTurn(p, minutes, hour, hours, wageFactor, region);
                    due.Add(p);
                }
                }
                foreach (var p in due)
                    Turn(p, isl, region, foodPrice, minutes, rng, events);
                if (folk.Count <= SmallIsland)
                {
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
                }
                else
                {
                    // Thousands: guess how many are up from the hour, then pick awake people at random (no list of all).
                    double up = hour >= 21.0 || hour < 6.0 ? 0.05 : 0.95;
                    int meetings = Count(folk.Count * up * MeetingsPerHour * hours, rng);
                    for (int m = 0; m < meetings; m++)
                    {
                        var a = AwakeAt(folk, rng);
                        var b = AwakeAt(folk, rng);
                        if (a != null && b != null && a != b)
                            events.Add(Meet(a, b, minutes, rng, relation));
                    }
                }
                foreach (var p in due)
                    Prune(p.Memory);
            }
            return events.Where(e => e.Count > 0).ToList();
        }

        /// <summary>One person's share of a step: their work, their meal, what they spend and owe.</summary>
        internal static void Turn(Person p, Island isl, Region region, double foodPrice, double minutes, GodotRng rng, List<LivingEvent> events)
        {
            long day = (long)(minutes / 1440.0) + 1;
            double worked = p.Worked >= 0 ? p.Worked : p.Doing == "work" ? p.Elapsed : 0.0;
            if (worked > 0.0 && p.Produces != "")
            {
                p.Goods.Set(p.Produces, p.Goods.Get(p.Produces, 0.0) + MakePerHour * worked);
                if (p.Goods.Get(p.Produces) >= SellAt)
                    events.Add(Sell(p, isl, region, foodPrice, minutes));
            }
            if (p.Worked >= 0)  // a jump of time: every noon in it
            {
                long last = (long)Math.Floor((minutes - 720.0) / 1440.0) + 1;
                for (long d = Math.Max((long)Math.Floor((minutes - p.Elapsed * 60.0 - 720.0) / 1440.0) + 2, last - 60); d <= last; d++)
                    if (p.AteDay < d)
                    {
                        events.Add(Meal(p, isl, d, (d - 1) * 1440.0 + 720.0, foodPrice, rng, region));
                        FamilyDinner(p, isl, minutes);
                    }
            }
            else if (p.Doing == "eat" && p.AteDay != day)
            {
                events.Add(Meal(p, isl, day, minutes, foodPrice, rng, region));
                FamilyDinner(p, isl, minutes);
            }
            Household(p, region, p.Elapsed / 24.0);
            if (p.Role == "trader")
                StockIsland(p, region, foodPrice, minutes);
            Repay(p, isl, minutes, events);
            p.Worked = -1;
        }

        /// <summary>Hours of [from, to] (game minutes) that somebody who starts at this hour works: ten a day, not over the noon meal.</summary>
        public static double WorkHours(double from, double to, int start)
        {
            double sum = 0.0;
            for (double day = Math.Floor(from / 1440.0) * 1440.0; day < to; day += 1440.0)
                foreach (var (a, b) in new[] { (start, Math.Min(12, start + 10)), (13, start + 10) })
                    sum += Math.Max(Math.Min(to, day + b * 60.0) - Math.Max(from, day + a * 60.0), 0.0);
            return sum / 60.0;
        }

        /// <summary>Starts someone's turn: bodies every tick; the many once an hour, covering the hours since their last.</summary>
        static void TakeTurn(Person p, double minutes, double hour, double hours, double wageFactor, Region region)
        {
            if (!p.Background || p.Handle != null)
            {
                p.Elapsed = hours;
                return;
            }
            double since = p.LastUpdate < 0 ? hours : (minutes - p.LastUpdate) / 60.0;
            p.LastUpdate = minutes;
            p.Elapsed = since;
            p.Doing = Population.DoingAt(p, hour);  // no body: their routine and wages run here (bodies do their own)
            p.Memory.Now = minutes;
            if (since > 1.5)  // time jumped: what they did in it, not what they do now for all of it (2026-12-31)
            {
                p.Worked = WorkHours(minutes - since * 60.0, minutes, p.StartWork);
                if (p.Worked > 0.0)
                    p.Coins += region == null ? p.Wage * p.Worked : region.Pay(p.Wage * wageFactor * p.Worked, Math.Min(0.01 * p.Worked, 0.2));
            }
            else if (p.Doing == "work")
                p.Coins += Paid(region, p.Wage * wageFactor * since);
        }

        const int SmallIsland = 24;  // up to this many people, everything works exactly as it always did

        static Person AwakeAt(List<Person> folk, GodotRng rng)
        {
            for (int tries = 0; tries < 4; tries++)
            {
                var p = folk[(int)(rng.Next() % (uint)folk.Count)];
                if (p.Doing != "sleep")
                    return p;
            }
            return null;
        }

        // Buying food: from the island's trader if there is one. Broke: borrow from someone who likes you, or go hungry.
        static LivingEvent Meal(Person p, Island isl, long day, double minutes, double foodPrice, GodotRng rng, Region region)
        {
            Person seller = isl.LastTraderBut(p);
            if (p.Coins < foodPrice)
            {
                Person lender = null;
                foreach (var o in isl.LenderCandidates(p, rng))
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
            region?.Put(foodPrice);  // (out of the island's stores: that is who they pay)
            Write(p, minutes, "cooked a meal at home");
            return new LivingEvent().Add("kind", "meal").Add("who", p.Id);
        }

        /// <summary>The island pays somebody (their work, their goods) out of its purse, which is all there is (ADR-021). No island given (tests): as before.</summary>
        internal static double Paid(Region region, double want) => region == null ? want : region.Pay(want, 0.01);

        public const double Need = 30.0;  // coins a day for wood, cloth and iron things
        public const double Saves = 700.0, TraderSaves = 3000.0, Spends = 0.45;  // what lies over it is spent, so much of it a day

        /// <summary>All the time, so much a day: what they use, and part of what they have over, goes back to the island (rent, clothes, tools, drink).</summary>
        static void Household(Person p, Region region, double days)
        {
            if (region == null || days <= 0.0) return;
            double left = p.Coins - (p.Role == "trader" ? TraderSaves : Saves);
            double pay = Math.Min(Need * days, Math.Max(p.Coins - 450.0, 0.0)) + Math.Max(left - Need * days, 0.0) * Math.Min(Spends * days, 0.5);
            pay += Math.Max(left - 3.0 * Saves - pay, 0.0) * Math.Min(Spends * days, 0.5);  // (the rich spend twice as fast)
            p.Coins -= pay;
            region.Put(pay);
        }

        // Over dinner, family on the same island tells each other what happened to them (that's how a family learns
        // you beat one of them up: only once someone who knows tells them).
        static void FamilyDinner(Person p, Island isl, double minutes)
        {
            foreach (var relative in isl.Relatives(p))
            {
                foreach (var e in p.Memory.Entries.ToList())
                {
                    if (e.About == relative.Id || e.Event.StartsWith("heard_") || Math.Abs(e.Weight) < 10.0)
                        continue;
                    if (e.Event == "killed_my_family")  // whoever saw it tells the rest of them (law 11: the dead can't)
                    {
                        if (!relative.Memory.HasAbout("killed_my_family", e.About))
                        {
                            relative.Memory.Remember("killed_my_family", e.About, -40.0);
                            Write(relative, minutes, $"heard from {p.RealName} who killed one of ours", p.Id);
                        }
                    }
                    else if (e.Event == "beat_me_up")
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
        static LivingEvent Sell(Person p, Island isl, Region region, double foodPrice, double minutes)
        {
            double units = p.Goods.Get(p.Produces);
            var good = Market.Spec.Good(p.Produces);
            if (good != null)  // C4: timber, iron, cloth go to the island's market at its price (its stock counts their work already)
            {
                double paid = units * (region != null ? Market.Price(good, region) : good.BasePrice) * 0.5;
                p.Goods.Set(p.Produces, 0.0);
                p.Coins += Paid(region, paid);
                Write(p, minutes, $"sold {(long)units} {p.Produces} at the market");
                return new LivingEvent().Add("kind", "sold").Add("who", p.Id).Add("to", "market").Add("units", units);
            }
            double pay = units * foodPrice * 0.5;
            Person trader = null;
            for (int i = isl.Traders.Count - 1; i >= 0; i--)  // the last one who can pay (same pick as scanning them all)
            {
                var o = isl.Traders[i];
                if (o != p && o.Coins >= pay)
                {
                    trader = o;
                    break;
                }
            }
            p.Goods.Set(p.Produces, 0.0);
            p.Coins += trader != null ? pay : Paid(region, pay);
            if (trader != null)
            {
                trader.Coins -= pay;
                trader.Goods.Set("food", trader.Goods.Get("food", 0.0) + units);
                Write(p, minutes, $"sold {(long)units} {p.Produces} to {trader.RealName}", trader.Id);
                trader.Memory.Remember("sold_to_me", p.Id, 1.0);
                return new LivingEvent().Add("kind", "sold").Add("who", p.Id).Add("to", trader.Id).Add("units", units);
            }
            if (region != null && !p.Background)  // the Ledger already counts the many (C3 limit: C4 joins them up)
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
            if (!trader.Background)
                region.Food += spare;
            trader.Coins += Paid(region, spare * foodPrice * 0.6);
            Write(trader, minutes, $"sold {(long)spare} goods to the island's stores");
        }

        static void Repay(Person p, Island isl, double minutes, List<LivingEvent> events)
        {
            if (p.Debts.Keys.Count == 0 || !TraitRules.PaysDebts(p))
                return;  // nothing owed; or a liar keeps the money (their creditor may ask you about it)
            foreach (var creditorId in p.Debts.Keys.ToList())
            {
                double owed = p.Debts.Get(creditorId);
                if (p.Coins < owed + FoodPrice * RepayAt)
                    continue;
                foreach (var o in isl.WithId(creditorId))
                {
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
            if (Steals(a, b, minutes))
                return Steal(a, b, minutes);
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

        /// <summary>A hand in somebody's purse, as close up (data/own_will.json "steal": keep in step): the dishonest who are poor or greedy, now
        /// and then, never their own family. No dice of the world's: it goes by who they are and the day.</summary>
        static bool Steals(Person a, Person b, double minutes) =>
            a.Trait("honesty", 0.5) < 0.33 && (a.Coins < 320.0 || a.Trait("greed", 0.5) > 0.62) && b.Coins >= 60.0 && a.Role != "soldier" && !a.Family.Contains(b.Id)
            && Roll(a.Id, minutes) < 0.12;

        static double Roll(string id, double minutes)
        {
            uint h = 2166136261;
            foreach (char c in id) h = (h ^ c) * 16777619;
            h = (h ^ (uint)(long)(minutes / 1440.0)) * 16777619;
            h ^= h >> 13; h *= 1274126177; h ^= h >> 16;
            return h % 10000 / 10000.0;
        }

        static LivingEvent Steal(Person thief, Person from, double minutes)
        {
            bool felt = Roll(from.Id, minutes + 7200.0) < 0.3 + 0.3 * from.Trait("cunning", 0.5);
            double taken = felt ? 0.0 : Math.Floor(from.Coins * (0.15 + 0.25 * thief.Trait("greed", 0.5)));
            from.Coins -= taken;
            thief.Coins += taken;
            if (felt)
            {
                from.Memory.Remember("robbed_me", thief.Id, -25.0);
                Write(from, minutes, $"caught {thief.RealName}'s hand in my purse", thief.Id);
                Write(thief, minutes, $"was caught with a hand in {from.RealName}'s purse", from.Id);
            }
            else
                Write(from, minutes, $"missed {(long)taken} coins: somebody had a hand in my purse");
            return new LivingEvent().Add("kind", "theft").Add("thief", thief.Id).Add("from", from.Id);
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
            loser.Kept?.Hurt(0.4);  // (somebody you know: you will see it on them)
            winner.Kept?.Hurt(0.15);
            Write(winner, minutes, $"fought {loser.RealName} and won", loser.Id);
            Write(loser, minutes, $"had to give in to {winner.RealName} and lost {(long)taken} coins", winner.Id);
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

        internal static void Prune(Memory memory)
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
