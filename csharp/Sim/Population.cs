// The population (C3, in three levels since ADR-003). Every islander has a fixed identity from the seed (name, face,
// home, work, traits, job). STRANGERS are only that plus their island's crowd numbers (a shared purse, stepped in
// bulk by the same rules); KNOWN people (you dealt with them, traders, their families) live as themselves with the
// full Living rules (csharp/Sim/Living.cs) and are kept for good, until the least important are cleared (KnownCap).
// Bodies exist only near the player (src/view/world_gen.gd asks Nearby()). Deterministic from the world seed.

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class Settlement
    {
        public string Island;
        public double X, Z, Radius, Height;
        public List<(double X, double Z)> Spots = new List<(double X, double Z)>();  // street spots (src/sim/town_plan.gd): people stand there, not inside houses
    }

    public sealed class RoleSpec
    {
        public Dictionary<string, double[]> Traits = new Dictionary<string, double[]>();
        public double[] Coins = { 0, 0 };
        public double Wage;
        public string Produces = "";
    }

    public sealed class IslandSpec
    {
        public string Name;
        public int Count;  // how many people live there
        public string[] Roles;  // drawn from this list (repeats = more common)
        public List<Settlement> Settlements = new List<Settlement>();
    }

    public sealed class PopulationSpec
    {
        public List<IslandSpec> Islands = new List<IslandSpec>();
        public Dictionary<string, RoleSpec> Roles = new Dictionary<string, RoleSpec>();
        public string[] FirstNames, LastNames, Models, Colors, TraitNames;
        public string[] FemaleNames;  // first names for bodies whose model file starts with "Female" (null/empty = FirstNames for everyone)
        public double FamilyChance = 0.5;
    }

    public sealed partial class Population
    {
        public readonly List<Person> People = new List<Person>();
        public const int Slots = 6;  // turns per game hour (one per 10-minute tick)

        /// <summary>One island's people, kept: all of them, by turn slot, and its traders (built once, never per tick).</summary>
        public sealed class IslandPeople
        {
            public string Name;
            public readonly List<Person> All = new List<Person>();
            public readonly List<Person>[] BySlot = Enumerable.Range(0, Slots).Select(_ => new List<Person>()).ToArray();
            public readonly List<Person> Traders = new List<Person>();
            public readonly Dictionary<string, int> RoleCount = new Dictionary<string, int>();  // kept as jobs change
            public readonly List<Person> Known = new List<Person>();  // the ones simulated as themselves
            public double Purse;  // the strangers' money, together
            public long AteDay = -1;  // the last day the crowd had its meal
            public double LastCrowd = -1;  // game minute of the crowd's last step
            public int OutCount;  // strangers with a body right now
            public readonly List<(long Day, int Fed, int Hungry)> Meals = new List<(long, int, int)>();  // the crowd's last few days (diaries)
            public int Going;  // still in All, about to be taken out (Together)
            public int Strangers => All.Count - Going - Known.Count - OutCount;
            public double Average => Strangers > 0 ? Math.Max(Purse, 0.0) / Strangers : 0.0;
        }

        static void SetRole(IslandPeople isl, Person p, string role)
        {
            isl.RoleCount[p.Role] = (isl.RoleCount.TryGetValue(p.Role, out var a) ? a : 1) - 1;
            p.Role = role;
            isl.RoleCount[role] = (isl.RoleCount.TryGetValue(role, out var b) ? b : 0) + 1;
        }

        public readonly List<IslandPeople> Islands = new List<IslandPeople>();
        readonly Dictionary<string, IslandPeople> _islandByName = new Dictionary<string, IslandPeople>();

        public static int SlotAt(double minutes) => (int)((long)Math.Floor(minutes / 10.0 + 0.5) % Slots);

        void Keep(Person p)
        {
            if (!_islandByName.TryGetValue(p.Island, out var isl))
            {
                isl = new IslandPeople { Name = p.Island };
                _islandByName[p.Island] = isl;
                Islands.Add(isl);
            }
            isl.All.Add(p);
            isl.RoleCount[p.Role] = (isl.RoleCount.TryGetValue(p.Role, out var n) ? n : 0) + 1;
            if (p.Known)
                AddKnown(isl, p);
            else
                isl.Purse += p.Coins;  // a stranger's money is the crowd's
        }

        static void AddKnown(IslandPeople isl, Person p)
        {
            isl.Known.Add(p);
            isl.BySlot[p.Row % Slots].Add(p);
            if (p.Role == "trader" && !isl.Traders.Contains(p))
                isl.Traders.Add(p);
        }

        /// <summary>Sets a job the way the sim does (counts, shops, what they make, wage): saves loading.</summary>
        public void ChangeRole(Person p, string role)
        {
            var isl = IslandOf(p);
            if (isl == null || role == "" || role == p.Role)
                return;
            if (p.Role == "trader")
                isl.Traders.Remove(p);
            SetRole(isl, p, role);
            p.Produces = Producers.TryGetValue(role, out var made) ? made : "";
            p.Wage = RoleWage.TryGetValue(role, out var w) ? w : 0.0;
            if (role == "trader" && p.Known)
                isl.Traders.Add(p);
        }

        static void Reset(Person p)
        {
            p.Memory.Entries.Clear();
            p.LifeLog.Clear();
            p.Debts = new OrderedMap();
            p.Goods = new OrderedMap();
            p.LastUpdate = -1;
        }

        IslandPeople IslandOf(Person p) => _islandByName.TryGetValue(p.Island, out var isl) ? isl : null;

        /// <summary>What a stranger looks like right now: the crowd's average purse and meal, their routine.</summary>
        public void Preview(Person p)
        {
            var isl = IslandOf(p);
            if (p.Known || p.Out || isl == null)
                return;
            p.Coins = Math.Round(isl.Average);
            p.AteDay = isl.AteDay;
            p.Doing = DoingAt(p, _hour);
            Story(isl, p);
        }

        /// <summary>A stranger's diary and debts, told from the crowd's days (ADR-003): the same every time you look
        /// (from the seed and their row), so their life reads like anyone's. Real debts to a known neighbour.</summary>
        void Story(IslandPeople isl, Person p)
        {
            p.LifeLog.Clear();
            p.Debts = new OrderedMap();
            // Built only if there are meals to tell: at world start every trader's household is "known" (Know -> Preview),
            // and building these per person made a big world's start quadratic (110 s for 556k people).
            List<Person> shops = null, lenders = null;
            if (isl.Meals.Count > 0)
            {
                shops = isl.Traders.Where(t => t.Known).ToList();
                lenders = isl.Known.Where(k => k.Role != "trader" && TraitRules.Lends(k)).ToList();
            }
            double food = Living.FoodPrice;
            foreach (var (day, fed, hungry) in isl.Meals)
            {
                double noon = (day - 1) * 1440.0 + 720.0;
                var rng = new GodotRng((ulong)(p.Row * 7919L + day * 104729L + 17));
                double hungryShare = fed + hungry > 0 ? (double)hungry / (fed + hungry) : 0.0;
                if (p.Role != "trader" && p.Role != "")
                    Living.Write(p, noon - 240.0, Producers.TryGetValue(p.Role, out var made) ? $"worked as a {p.Role}: {made}" : $"worked as a {p.Role}");
                if (rng.Randf() < hungryShare)
                {
                    if (lenders.Count > 0 && rng.Randf() < 0.5)
                    {
                        var l = lenders[(int)(rng.Next() % (uint)lenders.Count)];
                        p.Debts.Set(l.Id, p.Debts.Get(l.Id, 0.0) + food);
                        Living.Write(p, noon, $"borrowed {(long)food} coins from {l.RealName} for food", l.Id);
                    }
                    else
                        Living.Write(p, noon, "couldn't afford food and went hungry");
                }
                else if (shops.Count > 0)
                {
                    var t = shops[(int)(rng.Next() % (uint)shops.Count)];
                    Living.Write(p, noon, $"bought a meal from {t.RealName}", t.Id);
                }
                else
                    Living.Write(p, noon, "cooked a meal at home");
            }
            if (p.SwitchedAt >= 0 && Producers.ContainsKey(p.Role) && Producers.ContainsKey(p.SwitchedFrom))
                Living.Write(p, p.SwitchedAt, $"took up work as a {p.Role}: {Producers[p.Role]} pays better than {Producers[p.SwitchedFrom]} here");
            p.LifeLog.Sort((a, b) => a.Minutes.CompareTo(b.Minutes));
        }

        /// <summary>A stranger gets a body: their share of the crowd purse goes into their pocket.</summary>
        public void Materialize(Person p)
        {
            var isl = IslandOf(p);
            if (p.Known || p.Out || isl == null)
                return;
            Reset(p);
            Preview(p);  // (after the reset: the diary and debts their story gives them stay with the body)
            isl.Purse -= p.Coins;
            isl.OutCount++;
            p.Out = true;
        }

        /// <summary>Their body goes. If they remember you they're known from now on; else back into the crowd.</summary>
        public void Release(Person p)
        {
            var isl = IslandOf(p);
            if (!p.Out || isl == null)
                return;
            p.Out = false;
            isl.OutCount--;
            if (Remembers(p) || p.Kept != null && p.Kept.Met)
                Know(p, true);
            else
            {
                isl.Purse += p.Coins;
                Reset(p);
            }
        }

        /// <summary>From now on simulated as themselves, with their household (family gossip needs both).
        /// keepCoins: their purse is already theirs (a body's, or a save's); else they take the crowd's average.</summary>
        public void Know(Person p, bool keepCoins = false, bool household = true)
        {
            var isl = IslandOf(p);
            if (p.Known || isl == null)
                return;
            if (p.Out)
            {
                p.Out = false;
                isl.OutCount--;
                keepCoins = true;
            }
            if (!keepCoins)
            {
                Preview(p);
                isl.Purse -= p.Coins;
            }
            p.Known = true;
            p.LastUpdate = -1;
            AddKnown(isl, p);
            if (household)
                foreach (var f in p.Family)
                    if (RowOf(f) is var row && row >= 0 && People[row].Handle == null)
                        Know(People[row]);
        }

        /// <summary>Back into the crowd (cache clearing): purse to the crowd, details gone, identity kept.</summary>
        void Forget(Person p)
        {
            var isl = IslandOf(p);
            p.Known = false;
            isl.Known.Remove(p);
            isl.BySlot[p.Row % Slots].Remove(p);
            isl.Traders.Remove(p);
            isl.Purse += p.Coins;
            Reset(p);
        }

        /// <summary>The most known people kept (traders and their households not counted). Above it, the least important fold back.</summary>
        public int KnownCap = 3000;

        /// <summary>How much someone matters: what they remember of you, halving every 30 days since the last of it.</summary>
        public static double Importance(Person p, double now)
        {
            double w = 0, last = double.MinValue;
            foreach (var e in p.Memory.Entries)
            {
                if (e.About != "player")
                    continue;
                w += Math.Abs(e.Weight);
                last = Math.Max(last, e.Minutes ?? now);
            }
            return w <= 0 ? 0 : w * Math.Pow(0.5, Math.Max(now - last, 0) / (1440.0 * 30.0));
        }

        /// <summary>Traders and their households: the economy's anchors, never cleared and not counted in the cap.</summary>
        bool Anchor(Person p)
        {
            if (p.Role == "trader") return true;
            foreach (var f in p.Family) if (RowOf(f) is var r && r >= 0 && People[r].Role == "trader") return true;
            return false;
        }

        void Clear(double now)
        {
            var keep = Islands.SelectMany(i => i.Known).Where(p => !Anchor(p)).ToList();
            if (keep.Count <= KnownCap)
                return;
            double Weight(Person p)  // their own, or half a relative's (a household stays together while it matters)
            {
                double w = Importance(p, now);
                foreach (var f in p.Family)
                    if (RowOf(f) is var r && r >= 0)
                        w = Math.Max(w, 0.5 * Importance(People[r], now));
                return w;
            }
            foreach (var p in keep.Where(p => p.Handle == null && !p.Notable && !Pinned.Contains(p.Row) && !AtSea(p)).OrderBy(Weight).Take(keep.Count - (int)(KnownCap * 0.9)).ToList())
            {
                if (p.Kept != null) { if (p.Kept.Met) Tell(p, "forgotten"); Unmeet(p); }
                Forget(p);
            }
        }

        /// <summary>One tick for everyone: each island's people whose turn it is, plus `bodies` (the named people and
        /// anyone with a body right now: every tick). regions/relation as Living.Step. A time jump (> 1 h) = everyone.</summary>
        public List<LivingEvent> Step(double minutes, double hours, GodotRng rng, IDictionary<string, Region> regions,
            Func<string, string, double> relation, IList<Person> bodies)
        {
            var events = new List<LivingEvent>();
            var extra = new Dictionary<string, List<Person>>();
            foreach (var b in bodies)
            {
                if (b.Island == "")
                    continue;
                if (!extra.TryGetValue(b.Island, out var l))
                    extra[b.Island] = l = new List<Person>();
                l.Add(b);
            }
            int slot = SlotAt(minutes);
            _hour = minutes % 1440.0 / 60.0;
            _minutes = minutes;
            Land(minutes);
            LetGo(minutes, regions);
            var names = Islands.Select(i => i.Name).Concat(extra.Keys.Where(k => !_islandByName.ContainsKey(k))).ToList();
            foreach (var name in names)
            {
                _islandByName.TryGetValue(name, out var isl);
                extra.TryGetValue(name, out var mine);
                var folk = isl == null ? mine : (mine == null ? isl.Known : isl.Known.Concat(mine).ToList());
                var due = new List<Person>();
                if (isl != null)
                {
                    var turn = hours > 1.0 / Slots + 1e-6 || _first ? isl.Known : isl.BySlot[slot];
                    foreach (var p in turn)
                        if (p.Handle == null && !AtSea(p) && (p.Kept == null || !p.Kept.Met))  // (those you met have their own days: LiveMet)
                            due.Add(p);
                }
                if (mine != null)
                    due.AddRange(mine.Where(b => !b.Background || b.Handle != null));
                List<Person> traders = isl == null ? null : (mine == null ? isl.Traders : isl.Traders.Concat(mine.Where(b => b.Role == "trader")).ToList());
                regions.TryGetValue(name, out var region);
                if (folk.Count > 0)
                    events.AddRange(Living.StepIsland(folk, minutes, hours, rng, region, relation, due, traders));
                if (isl != null)
                {
                    if (Keeps.Count > 0)
                        LiveMet(isl, minutes, hours, rng, region, relation, events);
                    Jobs(isl, due, region, rng, minutes);
                    Crowd(isl, region, minutes, hours, rng, events);
                }
            }
            Clear(minutes);
            Notables(minutes);
            _first = false;
            Shares = ComputeShares();
            Owe(regions);
            return events;
        }

        /// <summary>Coins the tick took out of (-) or put into (+) each island's purse, for the game's own books: take them once it is done.</summary>
        public readonly Dictionary<string, double> Dues = new Dictionary<string, double>();
        /// <summary>Every coin the rows hold: the crowds' purses and the known people's.</summary>
        public double AllCoins() => Islands.Sum(i => i.Purse + i.Known.Where(p => p.Handle == null && !p.Out).Sum(p => p.Coins));

        /// <summary>{island: {job: share of its people}}: what the markets make (C4). Replaced whole after each tick.</summary>
        public Dictionary<string, Dictionary<string, double>> Shares = new Dictionary<string, Dictionary<string, double>>();

        Dictionary<string, Dictionary<string, double>> ComputeShares()
        {
            var all = new Dictionary<string, Dictionary<string, double>>();
            foreach (var isl in Islands)
            {
                var mix = new Dictionary<string, double>();
                foreach (var kv in isl.RoleCount)
                    mix[kv.Key] = (double)kv.Value / Math.Max(isl.All.Count, 1);
                all[isl.Name] = mix;
            }
            return all;
        }

        /// <summary>The trades that make something, and what (food = fish/crops, sold at the meal price).</summary>
        public static readonly Dictionary<string, string> Producers = new Dictionary<string, string>
            { ["fisher"] = "fish", ["farmer"] = "crops", ["woodcutter"] = "timber", ["miner"] = "iron", ["weaver"] = "cloth" };
        public readonly Dictionary<string, double> RoleWage = new Dictionary<string, double>();

        /// <summary>What a day of this trade earns here (its output x half the price, like selling to the market).</summary>
        static double Pays(string role, Region region)
        {
            string good = Producers[role];
            double unit = Market.Spec.Good(good) is GoodSpec g ? (region != null ? Market.Price(g, region) : g.BasePrice)
                : (region != null ? Ledger.Price(region) : Living.FoodPrice);
            return Living.MakePerHour * 10.0 * unit * 0.5;
        }

        double _hour = 8.0;

        // ---------------------------------------------------------------- notables (ADR-003 level 3)

        /// <summary>At most this many notables; a known person becomes one when they matter this much (Importance).</summary>
        public int NotableCap = 300;
        /// <summary>Ship speed for news and travellers (km a game day): the same pace as the word of your deeds.</summary>
        public double KmPerDay = 4.0;
        public double NotableAt = 40.0;  // more than one good deed or one beating: someone who really matters
        readonly Dictionary<string, (double X, double Z, double Y)> _towns = new Dictionary<string, (double, double, double)>();
        readonly Dictionary<string, Settlement> _townAt = new Dictionary<string, Settlement>();  // each island's main town (its street spots)
        public string SeenIsland = "";  // where the player arrived last, and when (saved)
        public double SeenAt = -1;
        public long NotableDay = -1;
        /// <summary>News the notables make, for the game to put on islands' boards: (island, text, minutes).</summary>
        public readonly List<(string Island, string Text, double Minutes)> News = new List<(string, string, double)>();

        /// <summary>The player arrived on `island` at `minutes` (news of it reaches notables a day later).</summary>
        public void PlayerSeen(string island, double minutes)
        {
            if (island == SeenIsland)
                return;  // still there: word spreads from when they arrived
            SeenIsland = island;
            SeenAt = minutes;
        }

        /// <summary>What they want, from what they remember of you and who they are.</summary>
        public static string GoalFor(Person p)
        {
            double good = 0, bad = 0;
            bool robbed = false;
            foreach (var e in p.Memory.Entries)
            {
                if (e.About != "player") continue;
                if (e.Weight > 0) good += e.Weight; else bad -= e.Weight;
                robbed |= e.Event.Contains("cheated") || e.Event.Contains("boarded") || e.Event.Contains("robbed") || e.Event.Contains("owe");
            }
            if (good >= bad)
                return good > 0 ? "repay" : "";
            if (robbed && p.Trait("greed", 0.5) >= 0.55)
                return "collect";  // they want their money back
            return p.Trait("bravery", 0.5) + p.Trait("aggression", 0.5) + p.Trait("pride", 0.5) >= 1.4 ? "revenge" : "";  // the timid just keep away
        }

        /// <summary>Game minutes for something to go from one island to another at ship speed.</summary>
        public double Sail(string from, string to)
        {
            if (!_towns.TryGetValue(from, out var a) || !_towns.TryGetValue(to, out var b))
                return 1440.0;
            double km = Math.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z)) / 1000.0;
            return km / Math.Max(KmPerDay, 0.001) * 1440.0;
        }

        /// <summary>Landings first (every tick); then once a game day: the ones who matter most become notables, goals
        /// follow what they remember NOW (make peace and revenge can turn to thanks), and a notable sets sail for where you
        /// are once word of it has reached their island (ship speed), arriving after the voyage (ship speed again).</summary>
        void Notables(double minutes)
        {
            foreach (var p in Islands.SelectMany(i => i.Known).Where(p => p.TravelTo != "" && p.TravelTo != p.Island && minutes >= p.ArriveAt).ToList())
            {
                string from = p.Island;
                MoveTo(p, p.TravelTo);
                Heads[from] = Heads.GetValueOrDefault(from) - 1;
                Heads[p.Island] = Heads.GetValueOrDefault(p.Island) + 1;
                p.LastUpdate = minutes;
                if (p.Kept != null) { p.Kept.At = minutes; Tell(p, "landed"); }
                p.TravelTo = "";
                p.ArriveAt = -1;
                Living.Write(p, minutes, $"landed on {p.Island}");
                News.Add((p.Island, $"{p.RealName} came in from {from}, {Why(p)}.", minutes));
            }
            long day = (long)(minutes / 1440.0);
            if (day == NotableDay)
                return;
            NotableDay = day;
            var known = Islands.SelectMany(i => i.Known).ToList();
            int count = known.Count(p => p.Notable);
            foreach (var p in known.Where(p => !p.Notable && p.Role != "trader").OrderByDescending(p => Importance(p, minutes)))
            {
                if (count >= NotableCap || Importance(p, minutes) < NotableAt)
                    break;
                p.Notable = p.Sworn = true;
                p.Goal = GoalFor(p);
                count++;
                Living.Write(p, minutes, p.Goal == "revenge" ? "swore to pay the newcomer back for what they did" : p.Goal == "repay" ? "promised myself to repay the newcomer one day"
                    : p.Goal == "collect" ? "decided the newcomer owes me, and I'll have it back" : "can't stop thinking about the newcomer");
            }
            foreach (var p in known.Where(p => p.Notable && p.Goal != ""))
            {
                string now = GoalFor(p);  // what they remember now (a goal that's done stays done; a story's goal stays)
                if (now != "")
                    p.Goal = now;
            }
            if (SeenAt < 0 || !_towns.ContainsKey(SeenIsland))
                return;
            foreach (var p in known.Where(p => p.Notable && p.Goal != "" && p.Island != SeenIsland && p.TravelTo == "" && p.Handle == null && !Pinned.Contains(p.Row)).ToList())
            {
                double voyage = Sail(p.Island, SeenIsland);
                if (minutes < SeenAt + voyage)
                    continue;  // word of you hasn't reached them yet (it sails at the same speed)
                p.TravelTo = SeenIsland;
                p.ArriveAt = minutes + voyage;
                Living.Write(p, minutes, $"set sail from {p.Island} for {SeenIsland}, {Why(p)}");
                News.Add((p.Island, $"{p.RealName} set sail for {SeenIsland}, {Why(p)}.", minutes));
            }
        }

        static string Why(Person p) => p.Goal == "revenge" ? "looking for the newcomer, and not to talk" : p.Goal == "repay" ? "looking for the newcomer, to thank them" : "looking for the newcomer, who owes them";

        /// <summary>Someone moves to another island (a notable on your trail): lists, job count and home go with them.</summary>
        public void MoveTo(Person p, string island)
        {
            var from = IslandOf(p);
            if (!_islandByName.TryGetValue(island, out var to) || from == null || from == to)
                return;
            Leaves(from, p);
            from.RoleCount[p.Role] = (from.RoleCount.TryGetValue(p.Role, out var a) ? a : 1) - 1;
            bool known = p.Known;
            if (known)
            {
                from.Known.Remove(p);
                from.BySlot[p.Row % Slots].Remove(p);
                from.Traders.Remove(p);
            }
            p.Island = island;
            Moved[p.Row] = island;  // (a notable's too: a save used to put them back where the seed had them)
            if (p.Kept != null) { p.Kept.Housed = false; p.Kept.OutsDay = -1; p.Kept.Outs = Array.Empty<double>(); }
            var (x, z, y) = _towns[island];
            var rng = new GodotRng((ulong)(p.Row * 31L + 7));
            (p.HomeX, p.HomeZ) = _townAt.TryGetValue(island, out var st) && st.Spots.Count > 0 ? Spot(rng, st, 0.85) : (x + rng.RandfRange(-25f, 25f), z + rng.RandfRange(-25f, 25f));
            (p.WorkX, p.WorkZ, p.HomeY) = (p.HomeX, p.HomeZ, y);
            to.All.Add(p);
            to.RoleCount[p.Role] = (to.RoleCount.TryGetValue(p.Role, out var b) ? b : 0) + 1;
            if (known)
                AddKnown(to, p);
            Index(p);
        }

        /// <summary>Chance a day to switch: the bigger the pay gap, the faster people move (up to 3x; a famine moves people).</summary>
        static double Urge(double best, double mine) =>
            Market.Spec.SwitchChancePerDay * Math.Clamp(best / Math.Max(mine * Market.Spec.SwitchBetterBy, 1e-9), 1.0, 3.0);

        /// <summary>Share of the strangers at work at this hour (work starts 6-9, ten hours, not over the noon meal).</summary>
        public const double Payroll = 0.12;  // of its purse, an island pays its people in a day

        static double WorkShare(double hour)
        {
            if (hour >= 21.0 || hour < 6.0 || (hour >= 12.0 && hour < 13.0))
                return 0.0;
            int n = 0;
            for (int s = 6; s <= 9; s++)
                if (hour >= s && hour < s + 10)
                    n++;
            return n / 4.0;
        }

        /// <summary>The island's strangers, in bulk, by the same rules as one person (ADR-003): wages, making and selling
        /// their goods, a meal a day from the island's traders (or hunger when the purse is dry), switching to the job
        /// that pays. Counts per job stay true, so the markets feel them.</summary>
        void Crowd(IslandPeople isl, Region region, double minutes, double hours, GodotRng rng, List<LivingEvent> events)
        {
            double from = isl.LastCrowd < 0 ? minutes - hours * 60.0 : isl.LastCrowd;
            isl.LastCrowd = minutes;
            double span = (minutes - from) / 60.0;
            if (isl.Strangers <= 0 && isl.Purse != 0.0 && region != null) { region.Put(isl.Purse); isl.Purse = 0.0; }  // (nobody left to own it)
            if (span <= 0 || isl.Strangers <= 0)
                return;
            // ADR-021: what the island pays its people for work and goods comes out of its purse, a share of it a day, and what they
            // use and have over goes back into it. All wants are met alike: a poor island pays everybody less.
            double wants = 0.0;
            var knownRoles = new Dictionary<string, int>();
            foreach (var p in isl.Known)
                knownRoles[p.Role] = (knownRoles.TryGetValue(p.Role, out var k) ? k : 0) + 1;
            int Count(string role) => Math.Max((isl.RoleCount.TryGetValue(role, out var c) ? c : 0) - (knownRoles.TryGetValue(role, out var k) ? k : 0), 0);
            double foodPrice = region != null ? Ledger.Price(region) : Living.FoodPrice;
            double wageFactor = region != null ? Ledger.WageFactor(region) : 1.0;
            double workHours = span <= 1.0 + 1e-9 ? span * WorkShare(minutes % 1440.0 / 60.0) : span * 10.0 / 24.0;
            foreach (var role in isl.RoleCount.Keys.ToList())
            {
                int m = Count(role);
                if (m == 0)
                    continue;
                wants += m * (RoleWage.TryGetValue(role, out var w) ? w : 0.0) * wageFactor * workHours;
                if (!Producers.TryGetValue(role, out var made))
                    continue;
                double units = m * Living.MakePerHour * workHours;
                var good = Market.Spec.Good(made);
                if (good != null)  // timber, iron, cloth: to the market at its price (like a person's sale)
                {
                    wants += units * (region != null ? Market.Price(good, region) : good.BasePrice) * 0.5;
                    continue;
                }
                // Fish and crops: the shops buy what they can pay for (money changes hands); the rest goes to the
                // island's stores at the market (like a person's sale when no trader can pay).
                double earned = units * foodPrice * 0.5;
                if (earned <= 0)
                    continue;
                var buyers = isl.Traders.Where(t => t.Known && t.Coins > 300.0).ToList();
                double cash = buyers.Sum(t => t.Coins - 300.0);  // (nobody buys till they are broke)
                double can = Math.Min(Math.Min(earned, cash * 0.5), region == null ? earned : isl.Strangers * foodPrice * 0.5 * workHours / 10.0 / Producers.Count(kv => kv.Value is "fish" or "crops"));  // (a shop buys what it sells)
                foreach (var t in buyers)
                {
                    double share = can * (t.Coins - 300.0) / cash;
                    t.Coins -= share;
                    t.Goods.Set("food", t.Goods.Get("food", 0.0) + units * share / earned);
                }
                isl.Purse += can;
                wants += earned - can;
                if (region != null)
                    region.Food += units * (1.0 - can / earned);
            }
            isl.Purse += region == null ? wants : region.Pay(wants, Math.Min(Payroll * workHours / 10.0, 0.5));
            if (region != null)
            {
                double days = span / 24.0, use = isl.Strangers * Living.Need * days, over = isl.Purse - isl.Strangers * Living.FoodPrice * 4.0;
                double back = Math.Min(use, Math.Max(isl.Purse - isl.Strangers * Living.FoodPrice, 0.0) * 0.5) + Math.Max(over, 0.0) * Math.Min(0.25 * days, 0.5);
                isl.Purse -= back;
                region.Put(back);
            }
            long d0 = (long)Math.Floor((from - 720.0) / 1440.0), d1 = (long)Math.Floor((minutes - 720.0) / 1440.0);
            for (long d = d0 + 1; d <= d1; d++)  // every noon since the last step: the crowd's meal
            {
                int n = isl.Strangers;
                int fed = (int)Math.Min(n, Math.Floor(Math.Max(isl.Purse, 0.0) / foodPrice));
                isl.Purse -= fed * foodPrice;
                isl.AteDay = d + 1;
                var shops = isl.Traders.Where(t => t.Known).ToList();
                foreach (var t in shops)
                {
                    t.Coins += fed * foodPrice / shops.Count;
                    t.Goods.Set("food", Math.Max(t.Goods.Get("food", 0.0) - (double)fed / shops.Count, 0.0));
                }
                isl.Meals.Add((d + 1, fed, n - fed));
                if (isl.Meals.Count > 4)
                    isl.Meals.RemoveAt(0);
                events.Add(new LivingEvent().Add("kind", "crowd_meal").Add("island", isl.Name).Add("fed", fed).Add("hungry", n - fed));
            }
            // Jobs react, like a person's turn: producers drift to the trade that pays clearly better here.
            var spec = Market.Spec;
            var pay = Producers.Keys.ToDictionary(r => r, r => Pays(r, region));
            string best = pay.OrderByDescending(kv => kv.Value).First().Key;
            foreach (var role in Producers.Keys)
            {
                if (role == best || pay[best] < pay[role] * spec.SwitchBetterBy)
                    continue;
                double expected = Count(role) * Urge(pay[best], pay[role]) * Math.Min(span, 24.0) / 24.0;
                int moves = (int)expected + (rng.Randf() < expected - Math.Floor(expected) ? 1 : 0);
                int moved = 0;
                int limit = moves * 4 * Math.Max(isl.All.Count / Math.Max(Count(role), 1), 1);  // enough random looks to find that many of a rare job
                for (int tries = 0; tries < limit && moved < moves && isl.All.Count > 0; tries++)
                {
                    var p = isl.All[(int)(rng.Next() % (uint)isl.All.Count)];
                    if (p.Known || p.Out || p.Role != role)
                        continue;
                    p.SwitchedAt = minutes;
                    p.SwitchedFrom = role;
                    SetRole(isl, p, best);
                    p.Produces = Producers[best];
                    p.Wage = RoleWage.TryGetValue(best, out var bw) ? bw : 0.0;
                    moved++;
                }
                if (moved > 0)
                    events.Add(new LivingEvent().Add("kind", "crowd_jobs").Add("island", isl.Name).Add("from", role).Add("to", best).Add("n", moved));
            }
        }

        /// <summary>Jobs react (C4): on their turn, producers may switch to a trade that pays clearly better here;
        /// a broke trader closes shop; an island with no shop gets one (its richest opens it). Once per tick.</summary>
        void Jobs(IslandPeople isl, List<Person> due, Region region, GodotRng rng, double minutes)
        {
            var spec = Market.Spec;
            var pay = Producers.Keys.ToDictionary(r => r, r => Pays(r, region));
            string best = pay.OrderByDescending(kv => kv.Value).First().Key;
            foreach (var p in due)
            {
                if (!p.Background || p.Handle != null || !Producers.ContainsKey(p.Role) || p.Role == best || Pinned.Contains(p.Row))
                    continue;
                if (pay[best] < pay[p.Role] * spec.SwitchBetterBy || rng.Randf() >= Urge(pay[best], pay[p.Role]) * Math.Min(p.Elapsed, 24.0) / 24.0)
                    continue;
                string was = Producers[p.Role];
                Living.Write(p, minutes, $"took up work as a {best}: {Producers[best]} pays better than {was} here");
                SetRole(isl, p, best);
                p.Produces = Producers[best];
                p.Wage = RoleWage.TryGetValue(best, out var w) ? w : 0.0;
            }
            // Shops: one closes when its trader is broke (and others remain); a shop opens where there is none.
            foreach (var t in isl.Traders.ToList())
            {
                if (isl.Traders.Count > 1 && t.Background && t.Handle == null && t.Coins < 50.0)
                {
                    isl.Traders.Remove(t);
                    SetRole(isl, t, "farmer");
                    t.Produces = "crops";
                    t.Wage = RoleWage.TryGetValue("farmer", out var w) ? w : 0.0;
                    Living.Write(t, minutes, "closed my shop: nobody could pay, and neither could I");
                }
            }
            if (isl.Traders.Count == 0)
            {
                var rich = isl.Known.Where(x => x.Background && x.Handle == null).OrderByDescending(x => x.Coins).FirstOrDefault()
                    ?? isl.All.FirstOrDefault(x => !x.Known && !x.Out);  // no one known: a stranger opens it (and is known from now on)
                if (rich != null)
                {
                    Know(rich);
                    SetRole(isl, rich, "trader");
                    rich.Produces = "";
                    rich.Wage = RoleWage.TryGetValue("trader", out var w) ? w : 0.0;
                    isl.Traders.Add(rich);
                    Living.Write(rich, minutes, "opened a shop: the island had none");
                }
            }
        }

        bool _first = true;
        System.Threading.Tasks.Task<List<LivingEvent>> _task;

        /// <summary>True while a tick is running on its own thread: don't touch anyone until it's done.</summary>
        /// <summary>Somebody is reading everyone on another thread (an autosave): nobody may be changed until it is done.</summary>
        public System.Threading.Tasks.Task Reading;
        public bool Busy => Reading != null && !Reading.IsCompleted || _task != null && !_task.IsCompleted;

        /// <summary>Starts a tick on a background thread (the people without a body only; bodies tick in the game).
        /// regions are copies made for this tick, so nothing is shared with the game while it runs.</summary>
        public bool StartStep(double minutes, double hours, GodotRng rng, IDictionary<string, Region> regions)
        {
            if (Busy)
                return false;
            _task = System.Threading.Tasks.Task.Run(() =>
            {
                Owed();
                return Step(minutes, hours, rng, regions, null, new List<Person>());
            });
            return true;
        }

        /// <summary>Waits for a running tick (saving, loading).</summary>
        public void Finish()
        {
            Reading?.Wait();
            _task?.Wait();
            Owed();
        }

        /// <summary>Waits for a running tick only; what is owed stays for the next one (for what doesn't look at who lives where).</summary>
        public void Wait() { Reading?.Wait(); _task?.Wait(); }

        Action _owed;  // moves, births and deaths waiting for the next tick's thread (FollowSoon)
        void Owed()
        {
            var o = _owed;
            _owed = null;
            o?.Invoke();
        }

        /// <summary>Follow(), but on the thread of the tick that starts next (50 ms and more at midnight, 2026-12-27).</summary>
        public void FollowSoon(IList<(string From, string To, int N)> moves, IDictionary<string, int> targets, double minutes)
        {
            Finish();
            _owed = () => FollowNow(moves, targets, minutes);
        }
        const double CellSize = 50.0;
        const int LookedAt = 150;  // people of one square Nearby looks at
        readonly Dictionary<(int, int), List<int>> _cells = new Dictionary<(int, int), List<int>>();  // home + work spots

        /// <summary>The islands' people, from the seed. Ids "bg_N" (never clash with the named "gen_N").</summary>
        /// <summary>Everyone, island by island. Islands are made side by side on all cores (each from its own dice: the same
        /// seed gives the same people whatever the order), then numbered in island order.</summary>
        public static Population Generate(long seed, PopulationSpec spec, System.Action<int> counted = null)
        {
            var pop = new Population { _seed = seed, _spec = spec };
            foreach (var kv in spec.Roles)
                pop.RoleWage[kv.Key] = kv.Value.Wage;
            foreach (var t in spec.TraitNames)
                TraitSet.SlotOf(t);  // (before the threads)
            var made = new List<Person>[spec.Islands.Count];
            System.Threading.Tasks.Parallel.For(0, spec.Islands.Count, i =>
            {
                var isl = spec.Islands[i];
                made[i] = new List<Person>();
                if (isl.Settlements.Count == 0 || isl.Roles.Length == 0)
                    return;
                var rng = new GodotRng((ulong)(seed + 31337 + 1000003L * (i + 1)));
                for (int k = 0; k < isl.Count; k++)
                {
                    var p = MakePerson(rng, spec, isl);
                    if (k > 0 && made[i][k - 1].Family.Count == 0 && rng.Randf() < spec.FamilyChance)
                    {
                        p.Family.Add("");  // households: partners or siblings next door (ids filled in once rows are known)
                        made[i][k - 1].Family.Add("");
                        (p.HomeX, p.HomeZ) = (made[i][k - 1].HomeX + 1.5, made[i][k - 1].HomeZ);
                    }
                    made[i].Add(p);
                    if ((k & 1023) == 1023)
                        counted?.Invoke(1024);  // (for the loading bar)
                }
                counted?.Invoke(isl.Count & 1023);
            });
            for (int i = 0; i < spec.Islands.Count; i++)
            {
                var isl = spec.Islands[i];
                if (isl.Settlements.Count > 0)
                {
                    pop._towns[isl.Name] = (isl.Settlements[0].X, isl.Settlements[0].Z, isl.Settlements[0].Height);
                    pop._townAt[isl.Name] = isl.Settlements[0];
                    pop._islandSpec[isl.Name] = isl;
                }
                int first = pop.People.Count;
                foreach (var p in made[i])
                {
                    p.Row = pop.People.Count;
                    p.Id = $"bg_{p.Row}";
                    pop.People.Add(p);
                }
                for (int k = 1; k < made[i].Count; k++)
                    if (made[i][k].Family.Count == 1 && made[i][k].Family[0] == "" && made[i][k - 1].Family.Count == 1 && made[i][k - 1].Family[0] == "")
                    {
                        made[i][k].Family[0] = made[i][k - 1].Id;
                        made[i][k - 1].Family[0] = made[i][k].Id;
                    }
                foreach (var p in made[i])
                {
                    pop.Index(p);
                    pop.Keep(p);
                }
            }
            pop.StartCount = pop.People.Count;
            foreach (var t in pop.People.Where(x => x.Known).ToList())  // a trader's household is known too
                foreach (var f in t.Family)
                    if (pop.RowOf(f) is var row && row >= 0)
                        pop.Know(pop.People[row]);
            return pop;
        }

        /// <summary>One islander from the dice: where they live (a settlement, by its area), job, purse, face, name, traits.</summary>
        static Person MakePerson(GodotRng rng, PopulationSpec spec, IslandSpec isl)
        {
            double weight = isl.Settlements.Sum(st => st.Radius * st.Radius);
            double roll = rng.Randf() * weight;
            var at = isl.Settlements[^1];
            foreach (var st in isl.Settlements)
            {
                roll -= st.Radius * st.Radius;
                if (roll <= 0) { at = st; break; }
            }
            string role = isl.Roles[(int)(rng.Next() % (uint)isl.Roles.Length)];
            spec.Roles.TryGetValue(role, out var r);
            r ??= new RoleSpec();
            uint firstDraw = rng.Next(), lastDraw = rng.Next();  // (the name is picked below, once the body is known)
            var p = new Person
            {
                Background = true, Island = isl.Name, Role = role, BornRole = role, Known = role == "trader",
                Coins = Math.Round(rng.RandfRange((float)r.Coins[0], (float)r.Coins[1])), Wage = r.Wage, Produces = r.Produces, HomeY = at.Height,
                StartWork = rng.RandiRange(6, 9),
                Model = spec.Models.Length > 0 ? spec.Models[rng.Next() % (uint)spec.Models.Length] : "",
                Color = spec.Colors.Length > 0 ? spec.Colors[rng.Next() % (uint)spec.Colors.Length] : "#808080",
            };
            var firsts = spec.FemaleNames is { Length: > 0 } && System.IO.Path.GetFileName(p.Model).StartsWith("Female") ? spec.FemaleNames : spec.FirstNames;
            p.RealName = $"{firsts[firstDraw % (uint)firsts.Length]} {spec.LastNames[lastDraw % (uint)spec.LastNames.Length]}";
            (p.HomeX, p.HomeZ) = Spot(rng, at, 0.85);
            (p.WorkX, p.WorkZ) = Spot(rng, at, 0.85);
            foreach (var t in spec.TraitNames)
            {
                var span = r.Traits.TryGetValue(t, out var sp) ? sp : new[] { 0.0, 1.0 };
                p.Traits[t] = Math.Round(rng.RandfRange((float)span[0], (float)span[1]), 2);
            }
            p.Memory.InsultScale = 0.5 + p.Trait("pride", 0.5);
            return p;
        }

        // ---- The Ledger's head counts are real people (developer 2026-12-04: "two-way") ----
        // The Ledger (csharp/Sim/Ledger.cs) decides how many live on each island: growth, famine deaths and families
        // leaving for a better island. Follow() makes the rows do the same: strangers move island, newcomers get a row,
        // the dead lose theirs. Only strangers with no body change (nobody vanishes in front of you; known people stay).
        // Food stays the Ledger's (it already feeds and starves these same head counts); the crowd reads it.
        // Saves keep what changed (BornOn, Dead, Moved): loading builds the seed's people, then replays it.
        long _seed;
        PopulationSpec _spec;
        readonly Dictionary<string, IslandSpec> _islandSpec = new Dictionary<string, IslandSpec>();
        public int StartCount;  // rows the seed made; rows after it were born since (BornOn says on which island)
        public readonly List<string> BornOn = new List<string>();
        public readonly HashSet<int> Dead = new HashSet<int>();
        public readonly Dictionary<int, string> Moved = new Dictionary<int, string>();  // row -> the island they moved to (last)

        /// <summary>moves: (from, to, how many rows); targets: island -> rows it should have. Returns rows moved, born, died.</summary>
        public (int Moved, int Born, int Died) Follow(IList<(string From, string To, int N)> moves, IDictionary<string, int> targets, double minutes)
        {
            Finish();
            return FollowNow(moves, targets, minutes);
        }

        (int Moved, int Born, int Died) FollowNow(IList<(string From, string To, int N)> moves, IDictionary<string, int> targets, double minutes)
        {
            var rng = new GodotRng((ulong)(_seed * 131 + (long)minutes));
            int moved = 0, born = 0, died = 0;
            foreach (var (fromName, toName, n) in moves)
            {
                if (!_islandByName.TryGetValue(fromName, out var from) || !_islandByName.ContainsKey(toName))
                    continue;
                Together(true);
                foreach (var p in AnyOf(from, n, rng))
                {
                    Sail(p, toName, minutes, false);  // (a voyage: they are there when the ship is)
                    moved++;
                }
                Together(false);
            }
            foreach (var kv in targets)
            {
                if (!_islandByName.TryGetValue(kv.Key, out var isl))
                    continue;
                int gap = kv.Value - isl.All.Count;
                if (gap < 0)
                {
                    Together(true);
                    foreach (var p in AnyOf(isl, -gap, rng))
                    {
                        if (p.Kept != null) Tell(p, "died");
                        Die(p);
                        died++;
                    }
                    Together(false);
                }
                else if (gap > 0 && _islandSpec.ContainsKey(kv.Key))
                    for (int k = 0; k < gap; k++)
                    {
                        if (EmptyRow(minutes) is var row && row >= 0) Again(row, Reborn.TryGetValue(row, out var had) ? had.Gen + 1 : 1, kv.Key);
                        else Born(kv.Key);
                        born++;
                    }
            }
            return (moved, born, died);
        }

        /// <summary>Many leave their island's list at once: each looked for by itself in tens of thousands stopped the game for up to a
        /// second at midnight (2026-12-27). Together(true) ... Together(false); what is left stays in the same order.</summary>
        Dictionary<IslandPeople, HashSet<Person>> _leaving;
        void Together(bool on)
        {
            if (on) { _leaving ??= new Dictionary<IslandPeople, HashSet<Person>>(); return; }
            foreach (var (isl, who) in _leaving) { isl.All.RemoveAll(who.Contains); isl.Going = 0; }
            _leaving = null;
        }
        void Leaves(IslandPeople isl, Person p)
        {
            if (_leaving == null) { isl.All.Remove(p); return; }
            if (!_leaving.TryGetValue(isl, out var who)) _leaving[isl] = who = new HashSet<Person>();
            if (who.Add(p)) isl.Going++;
        }

        /// <summary>A stranger moves island: their share of the crowd's purse goes with them.</summary>
        public void MoveStranger(Person p, string island)
        {
            var from = IslandOf(p);
            if (from == null || !_islandByName.TryGetValue(island, out var to))
                return;
            if (p.Known) { MoveTo(p, island); return; }  // (their purse is their own)
            double share = from.Average;
            from.Purse -= share;
            MoveTo(p, island);
            to.Purse += share;
        }

        /// <summary>Someone dies: out of every list, their row stays empty (Island "").</summary>
        public void Die(Person p)
        {
            var isl = IslandOf(p);
            if (isl == null)
                return;
            if (p.Out) { p.Out = false; isl.OutCount--; }  // their money left with the body
            else if (p.Known) Forget(p);  // (what they had stays with those who live)
            Leaves(isl, p);
            isl.RoleCount[p.Role] = (isl.RoleCount.TryGetValue(p.Role, out var a) ? a : 1) - 1;
            p.Island = "";
            p.TravelTo = "";
            p.Notable = false;
            p.Goal = "";
            _sailing.Remove(p);
            Drop(p);
            Dead.Add(p.Row);
            _empty.Enqueue((p.Row, _minutes));
        }

        /// <summary>Someone new on the island (born, grown up, or come in from the hills): a new row from the dice, no money.</summary>
        public Person Born(string island)
        {
            var p = MakeBorn(island, People.Count, 0);
            People.Add(p);
            Index(p);
            Keep(p);
            BornOn.Add(island);
            return p;
        }

        Person MakeBorn(string island, int row, int gen)
        {
            var spec = _islandSpec[island];
            var p = MakePerson(new GodotRng((ulong)(_seed * 7919 + row * 104729L + 17 + gen * 15485863L)), _spec, spec);
            p.Row = row;
            p.Id = gen == 0 ? $"bg_{row}" : $"bg_{row}_{gen}";
            p.Coins = 0.0;
            if (p.Known)  // (a newcomer isn't the island's trader)
            {
                p.Known = false;
                p.Role = p.BornRole = spec.Roles.FirstOrDefault(r => r != "trader") ?? p.Role;
            }
            return p;
        }

        /// <summary>A save's changes, replayed on the seed's people: the born first (rows in order), then moves, then the dead.</summary>
        public void Replay(IList<string> bornOn, IDictionary<int, string> moved, IEnumerable<int> dead, IDictionary<int, (int Gen, string Island)> reborn = null)
        {
            Finish();
            foreach (var island in bornOn)
            {
                if (_islandSpec.ContainsKey(island))
                    Born(island);
                else
                    return;  // (a save from another world: stop before the rows go out of step)
            }
            if (reborn != null)
            {
                var again = reborn.Where(kv => kv.Key >= 0 && kv.Key < People.Count && _islandSpec.ContainsKey(kv.Value.Island)).ToList();
                Together(true);
                foreach (var kv in again) Die(People[kv.Key]);
                Together(false);
                foreach (var kv in again) Again(kv.Key, kv.Value.Gen, kv.Value.Island);
            }
            Together(true);
            foreach (var kv in moved)
                if (kv.Key >= 0 && kv.Key < People.Count)
                    MoveStranger(People[kv.Key], kv.Value);
            Together(false);
            Together(true);
            foreach (int row in dead)
                if (row >= 0 && row < People.Count)
                    Die(People[row]);
            Together(false);
        }

        static (double, double) Spot(GodotRng rng, Settlement s, double share)
        {
            double a = rng.Randf() * Math.PI * 2.0;
            double d = Math.Sqrt(rng.Randf()) * s.Radius * share;  // even spread over the area
            if (s.Spots.Count > 0)  // the same two draws, so towns without spots give the same people as before
            {
                var (x, z) = s.Spots[(int)(a / (Math.PI * 2.0) * s.Spots.Count) % s.Spots.Count];
                return (x + Math.Cos(a * 7.0) * d / Math.Max(s.Radius * share, 1.0), z + Math.Sin(a * 7.0) * d / Math.Max(s.Radius * share, 1.0));  // within 1 m of it
            }
            return (s.X + Math.Cos(a) * d, s.Z + Math.Sin(a) * d);
        }

        void Index(Person p)
        {
            foreach (var (x, z) in new[] { (p.HomeX, p.HomeZ), (p.WorkX, p.WorkZ) })
            {
                var key = ((int)Math.Floor(x / CellSize), (int)Math.Floor(z / CellSize));
                if (!_cells.TryGetValue(key, out var list))
                    _cells[key] = list = new List<int>();
                if (list.Count == 0 || list[^1] != p.Row)
                    list.Add(p.Row);
            }
        }

        /// <summary>What they're doing at this hour (the background routine: like the bodies' one).</summary>
        public static string DoingAt(Person p, double hour)
        {
            if (hour >= 21.0 || hour < 6.0) return "sleep";
            if (hour >= 12.0 && hour < 13.0) return "eat";
            if (hour >= p.StartWork && hour < p.StartWork + 10) return "work";
            return "idle";
        }

        /// <summary>Where they are now (home or work), from what they're doing.</summary>
        public static (double X, double Z) Where(Person p) => p.Doing == "work" ? (p.WorkX, p.WorkZ) : (p.HomeX, p.HomeZ);

        /// <summary>People of `island` called that: their whole name, or only the first or the last of it. The whole name first.</summary>
        public List<Person> Named(string island, string name, int max)
        {
            var found = new List<Person>();
            if (!_islandByName.TryGetValue(island, out var isl) || name.Length < 2)
                return found;
            const StringComparison any = StringComparison.OrdinalIgnoreCase;
            foreach (var p in isl.All)
                if (string.Equals(p.RealName, name, any) && found.Count < max)
                    found.Add(p);
            if (found.Count == 0 && name.IndexOf(' ') < 0)
                foreach (var p in isl.All)
                    if (found.Count < max && (p.RealName.StartsWith(name + " ", any) || p.RealName.EndsWith(" " + name, any)))
                        found.Add(p);
            return found;
        }

        /// <summary>Up to n people of `island` without a body, picked by the seed (a ship's crew comes from its home port).</summary>
        public List<Person> Pick(string island, int n, GodotRng rng)
        {
            var found = new List<Person>();
            if (!_islandByName.TryGetValue(island, out var isl) || isl.All.Count == 0)
                return found;
            for (int tries = 0; tries < n * 6 && found.Count < n; tries++)
            {
                var p = isl.All[(int)(rng.Next() % (uint)isl.All.Count)];
                if (p.Handle == null && !AtSea(p) && !found.Contains(p))
                    found.Add(p);
            }
            return found;
        }

        /// <summary>Awake background people without a body whose current spot is within `radius` of (x, z), nearest first.
        /// `apart` > 0 spreads them over the streets instead: first those with nobody that close (another one picked, or a
        /// `taken` spot), loosely by distance; where that leaves places over, neighbours a third of it apart.</summary>
        public List<Person> Nearby(double x, double z, double radius, int max, double apart = 0.0, List<(double X, double Z)> taken = null)
        {
            var found = new List<(double, Person)>();
            var seen = new HashSet<int>();
            double reach = radius * radius * 1.0001;
            int r = (int)Math.Ceiling(radius / CellSize);
            int cx = (int)Math.Floor(x / CellSize), cz = (int)Math.Floor(z / CellSize);
            var yours = new List<(double, Person)>();
            void Look(Person p)
            {
                if (p.Kept != null && p.Kept.Met && p.Handle == null && p.Island != "" && !AtSea(p))  // somebody you met: wherever their day has them, abed too
                {
                    if (!seen.Add(p.Row)) return;
                    var (mx, mz, doing) = WhereAt(p, _minutes);
                    double far = Math.Sqrt((mx - x) * (mx - x) + (mz - z) * (mz - z));
                    if (far > radius) return;
                    p.Doing = doing == "stroll" ? "idle" : doing;
                    yours.Add((far, p));
                    return;
                }
                if (p.Handle != null || p.Island == "" || p.TravelTo != "")  // (a notable at sea isn't in town)
                    return;
                // (neither their work nor their home in reach: what they are at needn't be worked out)
                if ((p.WorkX - x) * (p.WorkX - x) + (p.WorkZ - z) * (p.WorkZ - z) > reach && (p.HomeX - x) * (p.HomeX - x) + (p.HomeZ - z) * (p.HomeZ - z) > reach)
                    return;
                if (!p.Known && !p.Out)
                    p.Doing = DoingAt(p, _hour);  // a stranger's routine: from the clock, nothing stored
                if (p.Doing == "sleep" || !seen.Add(p.Row))
                    return;
                var (px, pz) = Where(p);
                double d = Math.Sqrt((px - x) * (px - x) + (pz - z) * (pz - z));
                if (d <= radius)
                    found.Add((d, p));
            }
            string island = "";
            for (int i = cx - r; i <= cx + r; i++)
            {
                for (int j = cz - r; j <= cz + r; j++)
                {
                    if (!_cells.TryGetValue((i, j), out var list))
                        continue;
                    // The middle of a big town holds tens of thousands, and forty at most are wanted, spread out: of a crowded square a
                    // hundred and fifty are looked at, always the same ones (2026-12-28: all of them were 3 to 40 ms).
                    int step = apart > 0.0 ? Math.Max(1, list.Count / LookedAt) : 1;
                    for (int k = 0; k < list.Count; k += step)
                        Look(People[list[k]]);
                    if (step > 1 && island == "")
                        island = People[list[0]].Island;
                }
            }
            if (island != "" && _islandByName.TryGetValue(island, out var here))  // ...and everybody who is somebody to you
                foreach (var p in here.Known)
                    Look(p);
            var chosen = yours.OrderBy(f => f.Item1).Select(f => f.Item2).ToList();  // (before any stranger, and nobody makes them keep their distance)
            if (apart <= 0.0)
                return chosen.Concat(found.OrderBy(f => f.Item1).Select(f => f.Item2)).Take(max).ToList();
            var spots = taken ?? new List<(double X, double Z)>();
            max += chosen.Count;
            var order = found.OrderBy(f => f.Item1 + (uint)(f.Item2.Row * 2654435761L) % 1000 * 0.018).Select(f => f.Item2).ToList();
            foreach (double gap in new[] { apart, apart / 3.0 })
            {
                foreach (var p in order)
                {
                    if (chosen.Count >= max)
                        return chosen;
                    var (px, pz) = Where(p);
                    bool near = false;
                    for (int k = 0; k < spots.Count && !near; k++)
                        near = (spots[k].X - px) * (spots[k].X - px) + (spots[k].Z - pz) * (spots[k].Z - pz) < gap * gap;
                    if (near)
                        continue;
                    spots.Add((px, pz));
                    chosen.Add(p);
                }
            }
            return chosen;
        }
    }
}
