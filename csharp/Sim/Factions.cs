// Factions (M2.2, C# since Phase 1.7 C2): the world government and its navy, kingdoms, pirate crews, a rebel
// movement. Made from the seed; who rules each island lives in the Ledger region (Control = faction id).
// Each day (rules, not the AI): taxes and recruiting, pirate raids, the navy hunting pirates, rebellions growing
// out of unrest, kingdoms annexing independent islands. Results become regional news.
// Ported line by line from src/sim/factions.gd (matched it exactly, then its rules were deleted; the small
// lookups the game's UI uses, relation/holdings/rank/join_refusal, stay in GDScript).

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class Faction
    {
        public string Id;
        public string Kind;
        public string Name;
        public string Color;
        public string Leader;
        public double Strength;
        public double Wealth;
        public string Home;
        public List<string> RelationOrder = new List<string>();  // insertion order, like the GDScript dictionary
        public Dictionary<string, double> Relations = new Dictionary<string, double>();

        public void SetRelation(string other, double v)
        {
            if (!Relations.ContainsKey(other))
                RelationOrder.Add(other);
            Relations[other] = v;
        }
    }

    /// <summary>data/factions.json, the parts the rules read.</summary>
    public sealed class FactionConfig
    {
        public sealed class Kind
        {
            public string Label;
            public string[] Colors;  // one, or several (kingdoms)
            public double[] Strength;
            public double[] Wealth;
        }

        public Dictionary<string, Kind> Kinds = new Dictionary<string, Kind>();
        public int[] Kingdoms, PirateCrews, KingdomIslands;
        public string[] PirateAdjectives, PirateNouns, RebelWords;
        public Dictionary<string, double[]> Relations = new Dictionary<string, double[]>();  // [v] fixed or [lo, hi]
        public double RecruitCost = 250.0;
        public double Tax, TaxMood, Recruit, Upkeep, RaidChance, HuntChance, AnnexChance, RebelRecruit;
        public double WorldTax = 0.004, TaxFree = 600.0, ReliefShare = 0.25, Reserve = 25.0, Rich = 6000.0, RichTax = 0.03;  // ADR-021: a day; coins a head that go free; of its chest for relief; coins a head it keeps by; what lies over Rich coins a head pays RichTax (a few heirs of a dead town held millions)
    }

    public sealed class FactionEvent : List<KeyValuePair<string, object>>
    {
        public FactionEvent Add(string key, object value)
        {
            base.Add(new KeyValuePair<string, object>(key, value));
            return this;
        }
    }

    public static class Factions
    {
        /// <summary>The factions of a new world. islands: (id, x, z) in world order; regions by id (Control is set
        /// here). firstNames/lastNames: for the leaders. Returns the factions in creation order.</summary>
        public static List<Faction> Create(long seed, IList<(string Id, double X, double Z)> islands, IDictionary<string, Region> regions,
            FactionConfig config, IList<string> firstNames, IList<string> lastNames)
        {
            var rng = new GodotRng((ulong)(seed + 4242));
            var factions = new List<Faction>();
            var free = new List<string>();  // islands nobody rules yet (never the start island)
            foreach (var isl in islands)
            {
                if (isl.Id != "start" && regions.ContainsKey(isl.Id))
                    free.Add(isl.Id);
            }
            free = StableSort(free, (x, y) => regions[x].Population > regions[y].Population);
            var kinds = config.Kinds;
            string capital = free.Count > 0 ? PopFront(free) : "";
            factions.Add(Make(rng, "government", kinds["government"].Label, kinds["government"], capital, firstNames, lastNames));
            factions.Add(Make(rng, "navy", kinds["navy"].Label, kinds["navy"], capital, firstNames, lastNames));
            if (capital != "")
                regions[capital].Control = "government";
            int kingdomCount = rng.RandiRange(config.Kingdoms[0], config.Kingdoms[1]);
            for (int k = 0; k < kingdomCount; k++)
            {
                if (free.Count == 0)
                    break;
                int at = (int)((long)rng.Next() % free.Count);
                string seat = free[at];
                free.RemoveAt(at);
                var f = Make(rng, $"kingdom_{k}", Format(kinds["kingdom"].Label, regions[seat].Name.Split(' ')[0]), kinds["kingdom"], seat, firstNames, lastNames);
                f.Kind = "kingdom";
                f.Color = kinds["kingdom"].Colors[k % kinds["kingdom"].Colors.Length];
                factions.Add(f);
                regions[seat].Control = f.Id;
                int more = rng.RandiRange(config.KingdomIslands[0], config.KingdomIslands[1]) - 1;
                for (int m = 0; m < more; m++)
                {
                    if (free.Count == 0)
                        break;
                    string nearest = Nearest(islands, seat, free);
                    free.Remove(nearest);
                    regions[nearest].Control = f.Id;
                }
            }
            // Pirate crews: each holds a small island as a hideout (outposts first).
            free = StableSort(free, (x, y) => regions[x].Population < regions[y].Population);
            int crews = rng.RandiRange(config.PirateCrews[0], config.PirateCrews[1]);
            for (int c = 0; c < crews; c++)
            {
                string adjective = config.PirateAdjectives[(long)rng.Next() % config.PirateAdjectives.Length];
                string noun = config.PirateNouns[(long)rng.Next() % config.PirateNouns.Length];
                string crewName = Format(kinds["pirates"].Label, adjective, noun);
                string bas = free.Count > 0 ? PopFront(free) : "";
                var f = Make(rng, $"pirates_{c}", crewName, kinds["pirates"], bas, firstNames, lastNames);
                f.Kind = "pirates";
                factions.Add(f);
                if (bas != "")
                    regions[bas].Control = f.Id;
            }
            string word = config.RebelWords[(long)rng.Next() % config.RebelWords.Length];
            factions.Add(Make(rng, "rebels", Format(kinds["rebels"].Label, word), kinds["rebels"], "", firstNames, lastNames));
            // Relations from the kind pair, then made symmetric.
            foreach (var a in factions)
            {
                foreach (var b in factions)
                {
                    if (a != b)
                        a.SetRelation(b.Id, Relation(rng, a.Kind, b.Kind, config.Relations));
                }
            }
            foreach (var a in factions)
            {
                foreach (var b in factions)
                {
                    if (string.CompareOrdinal(a.Id, b.Id) < 0)
                        b.SetRelation(a.Id, a.Relations[b.Id]);
                }
            }
            return factions;
        }

        static Faction Make(GodotRng rng, string id, string label, FactionConfig.Kind kind, string home, IList<string> firstNames, IList<string> lastNames)
        {
            string first = firstNames[(int)((long)rng.Next() % firstNames.Count)];
            string last = lastNames[(int)((long)rng.Next() % lastNames.Count)];
            return new Faction
            {
                Id = id, Kind = id, Name = label, Color = kind.Colors[0], Leader = $"{first} {last}",
                Strength = rng.RandfRange((float)kind.Strength[0], (float)kind.Strength[1]),
                Wealth = rng.RandfRange((float)kind.Wealth[0], (float)kind.Wealth[1]),
                Home = home,
            };
        }

        static double Relation(GodotRng rng, string a, string b, Dictionary<string, double[]> table)
        {
            string key = string.CompareOrdinal(a, b) <= 0 ? $"{a}-{b}" : $"{b}-{a}";
            if (!table.TryGetValue(key, out var v))
                return 0.0;
            return v.Length == 2 ? rng.RandfRange((float)v[0], (float)v[1]) : v[0];
        }

        // Godot's Vector2 is float: distances in float, like the GDScript did.
        static string Nearest(IList<(string Id, double X, double Z)> islands, string fromId, List<string> candidates)
        {
            var pos = new Dictionary<string, (float X, float Z)>();
            foreach (var isl in islands)
                pos[isl.Id] = ((float)isl.X, (float)isl.Z);
            var from = pos[fromId];
            string best = candidates[0];
            foreach (var c in candidates)
            {
                if (Dist(pos[c], from) < Dist(pos[best], from))
                    best = c;
            }
            return best;
        }

        static float Dist((float X, float Z) a, (float X, float Z) b)
        {
            float dx = a.X - b.X;
            float dz = a.Z - b.Z;
            return MathF.Sqrt(dx * dx + dz * dz);
        }

        public static double RelationOf(IDictionary<string, Faction> factions, string a, string b)
        {
            if (a == "" || b == "" || !factions.ContainsKey(a))
                return 0.0;
            if (a == b)
                return 100.0;
            return factions[a].Relations.TryGetValue(b, out var v) ? v : 0.0;
        }

        static List<Region> Holdings(IList<Region> regions, string factionId) => regions.Where(r => r.Control == factionId).ToList();

        /// <summary>One `days` step of politics. factions/regions in their stored order. Returns the events.</summary>
        public static List<FactionEvent> Step(IList<Faction> factionList, IList<Region> regionList, double days, double minutes, GodotRng rng, FactionConfig config)
        {
            var events = new List<FactionEvent>();
            var byId = factionList.ToDictionary(f => f.Id);
            var fIds = factionList.Select(f => f.Id).OrderBy(x => x, StringComparer.Ordinal).ToList();
            var rIds = regionList.OrderBy(r => r.Id, StringComparer.Ordinal).ToList();
            // Money and men: taxes from the islands you rule (they grumble), recruits from wealth, upkeep.
            foreach (var fid in fIds)
            {
                var f = byId[fid];
                foreach (var r in Holdings(regionList, fid))
                {
                    f.Wealth += r.Pay(r.Purse * config.Tax * days, 0.1);
                    r.Mood = Math.Clamp(r.Mood - config.TaxMood * days, 0.0, 1.0);
                }
                if (fid == "navy")  // the government pays for its navy
                {
                    double grant = byId["government"].Wealth * 0.01 * days;
                    byId["government"].Wealth -= grant;
                    f.Wealth += grant;
                }
                double recruits = f.Wealth * config.Recruit * days;
                double upkeep = f.Strength * config.Upkeep * days, cost = recruits * config.RecruitCost + upkeep;
                f.Strength += recruits;
                if (cost > f.Wealth)
                    f.Strength = Math.Max(f.Strength * (1.0 - 0.05 * days), 0.0);  // unpaid fighters leave
                Spend(f, Math.Min(cost, f.Wealth), regionList);
                if (f.Kind == "pirates" || f.Kind == "rebels")
                    Spend(f, f.Wealth * 0.05 * days, regionList);  // what they took, they drink
            }
            Government(byId["government"], regionList, days, minutes, config);
            foreach (var fid in fIds)  // a king looks after his own islands
                if (byId[fid].Kind == "kingdom")
                    Relief(byId[fid], Holdings(regionList, fid), byId[fid].Wealth * 0.05 * days, days, minutes, "The king's purse");
            // Pirates raid rich, badly defended islands; the navy may drive them off.
            foreach (var fid in fIds)
            {
                var crew = byId[fid];
                if (crew.Kind != "pirates" || crew.Strength < 5.0 || rng.Randf() > config.RaidChance * days)
                    continue;
                var target = RaidTarget(byId, regionList, rIds, fid);
                if (target == null)
                    continue;
                double defence = Garrison(byId, regionList, target) + byId["navy"].Strength * 0.05;
                if (crew.Strength * rng.RandfRange(0.5f, 1.5f) > defence)
                {
                    double food = Math.Min(target.Food * 0.1, crew.Strength * 100.0);
                    double coins = target.Pay(Math.Min(target.Purse * 0.05, crew.Strength * Loot), 1.0);
                    target.Food -= food;
                    var lair = regionList.FirstOrDefault(r => r.Id == crew.Home) ?? target;  // where they carry it
                    lair.Food += food;
                    target.Mood = Math.Clamp(target.Mood - 0.1, 0.0, 1.0);
                    Market.Plunder(target, 0.1, lair, crew.Strength * 5.0);  // C4: they take goods too (prices there jump)
                    crew.Wealth += coins;
                    crew.Strength *= 0.97;
                    AddNews(target, minutes, "raid", $"{Capitalize(crew.Name)} raided {target.Name} and sailed off with food and coin.");
                    events.Add(new FactionEvent().Add("kind", "raid").Add("by", fid).Add("on", target.Id).Add("won", true));
                }
                else
                {
                    crew.Strength *= 0.85;
                    AddNews(target, minutes, "raid", $"{Capitalize(crew.Name)} tried to raid {target.Name} but were driven off.");
                    events.Add(new FactionEvent().Add("kind", "raid").Add("by", fid).Add("on", target.Id).Add("won", false));
                }
            }
            // The navy hunts the strongest crew.
            var navy = byId["navy"];
            if (rng.Randf() < config.HuntChance * days)
            {
                Faction prey = null;
                foreach (var fid in fIds)
                {
                    var f = byId[fid];
                    if (f.Kind == "pirates" && f.Strength > 5.0 && (prey == null || f.Strength > prey.Strength))
                        prey = f;
                }
                if (prey != null)
                {
                    bool won = navy.Strength * 0.2 * rng.RandfRange(0.5f, 1.5f) > prey.Strength;
                    if (won)
                    {
                        prey.Strength *= 0.6;
                        navy.Wealth += prey.Wealth * 0.3;  // (prize money)
                        prey.Wealth *= 0.7;
                    }
                    else
                    {
                        navy.Strength = Math.Max(navy.Strength - prey.Strength * 0.3, 0.0);
                    }
                    var home = regionList.FirstOrDefault(r => r.Id == prey.Home);
                    if (prey.Home != "" && home != null)
                        AddNews(home, minutes, "hunt", won ? $"The navy smashed {Capitalize(prey.Name)}'s ships." : $"{Capitalize(prey.Name)} beat off a navy squadron.");
                    events.Add(new FactionEvent().Add("kind", "hunt").Add("on", prey.Id).Add("won", won));
                }
            }
            // Rebellion: unrest feeds rebel support; when it outgrows the garrison, the island falls to the rebels.
            var rebels = byId["rebels"];
            foreach (var r in rIds)
            {
                if (r.Control == "rebels" && r.Mood > 0.5 && r.Population > 0 && rng.Randf() < 0.02 * days)
                {   // fed and quiet: they lay down their arms, and are nobody's (a king or the Government will come)
                    r.Control = "independent";
                    rebels.Strength *= 0.7;
                    AddNews(r, minutes, "peace", $"The rebels of {r.Name} have gone back to their work. The island rules itself.");
                    events.Add(new FactionEvent().Add("kind", "peace").Add("on", r.Id));
                }
                if (r.Id == "start" || r.Control == "rebels")
                    continue;
                double support = r.RebelSupport ?? 0.0;
                support = r.Unrest ? support + r.Population * config.RebelRecruit * days : support * (1.0 - 0.1 * days);
                r.RebelSupport = Math.Max(support, 0.0);
                if (r.Unrest && r.RebelSupport > Math.Max(Garrison(byId, regionList, r), 5.0))
                {
                    string old = r.Control;
                    r.Control = "rebels";
                    rebels.Strength += r.RebelSupport.Value;
                    r.RebelSupport = 0.0;
                    r.Mood = Math.Clamp(r.Mood + 0.2, 0.0, 1.0);  // hope, for now
                    AddNews(r, minutes, "revolt", $"Rebels have taken {r.Name}!");
                    events.Add(new FactionEvent().Add("kind", "revolt").Add("on", r.Id).Add("from", old));
                }
            }
            // Strong kingdoms annex independent islands nearby.
            foreach (var fid in fIds)
            {
                var k = byId[fid];
                if (k.Kind != "kingdom" || rng.Randf() > config.AnnexChance * days)
                    continue;
                foreach (var r in rIds)
                {
                    if (r.Control == "independent" && r.Id != "start" && k.Strength > r.Population * 0.05 + 20.0)
                    {
                        r.Control = fid;
                        AddNews(r, minutes, "annexed", $"{r.Name} now flies the flag of the {k.Name}.");
                        events.Add(new FactionEvent().Add("kind", "annex").Add("by", fid).Add("on", r.Id));
                        break;
                    }
                }
            }
            return events;
        }

        /// <summary>A faction's coins go into the hands of those who live where it does (its soldiers, its suppliers).</summary>
        static void Spend(Faction f, double coins, IList<Region> all)
        {
            if (coins <= 0.0) return;
            var where = Holdings(all, f.Id).Where(r => r.Population > 0).ToList();
            if (where.Count == 0) where = all.Where(r => r.Id == f.Home && r.Population > 0).ToList();
            if (where.Sum(r => r.Population) < 300) where = all.Where(r => r.Population >= 300).ToList();  // (a rock with five people on it sells no rum: they spend it in the towns)
            if (where.Count == 0) return;  // (nowhere to spend it: they keep it)
            double people = where.Sum(r => (double)r.Population);
            f.Wealth -= coins;
            foreach (var r in where) r.Put(coins * r.Population / people);
        }

        /// <summary>The World Government (ADR-021): a tax on every island that is not a pirate's or a rebel's, on what it has over the
        /// first few hundred coins a head, so the rich carry it; relief for the poor and the hungry; and what it has too much of goes
        /// into works on all its islands. It also takes in what the dead left where nobody lives.</summary>
        static void Government(Faction gov, IList<Region> all, double days, double minutes, FactionConfig config)
        {
            var under = all.Where(r => r.Population > 0 && !r.Control.StartsWith("pirates") && r.Control != "rebels").OrderBy(r => r.Id, StringComparer.Ordinal).ToList();
            foreach (var r in all) { gov.Wealth += r.Estate; r.Flow -= r.Estate; r.Estate = 0.0; }
            foreach (var r in under)
                gov.Wealth += r.Pay(r.Population * (Math.Max(r.Wealth - config.TaxFree, 0.0) * config.WorldTax + Math.Max(r.Wealth - config.Rich, 0.0) * config.RichTax) * days, 0.1);
            double folk = under.Sum(r => (double)r.Population);
            foreach (var r in all)  // an island the tax man can't reach spends abroad what it has too much of
                if (folk > 0.0 && r.Population > 0 && r.Wealth > config.Rich && !under.Contains(r))
                {
                    double out_ = r.Pay(r.Population * (r.Wealth - config.Rich) * config.RichTax * 4.0 * days, 0.2);
                    foreach (var o in under) o.Put(out_ * o.Population / folk);
                }
            Relief(gov, under, gov.Wealth * config.ReliefShare * days, days, minutes, "The World Government");
            double people = under.Sum(r => (double)r.Population), enough = people * config.Reserve, over = (gov.Wealth - enough) * 0.25 * days;
            if (over <= 0.0 || people <= 0.0) return;
            gov.Wealth -= over;
            foreach (var r in under) r.Put(over * r.Population / people);
        }

        /// <summary>Coins for islands below the line, the neediest most; twice as much where there is hunger (it buys them food: Ledger.Trade).</summary>
        static void Relief(Faction from, List<Region> islands, double budget, double days, double minutes, string who)
        {
            const double Line = 900.0;
            double Lacks(Region r) => r.Population <= 0 ? 0.0 : r.Population * Math.Max(Line - r.Wealth, 0.0) * (Ledger.Stock(r) < 3.0 ? 2.0 : 1.0);
            double all = islands.Sum(Lacks);
            if (all <= 0.0 || budget <= 0.0) return;
            foreach (var r in islands)
            {
                double need = Lacks(r);
                if (need <= 0.0) continue;
                double got = Math.Min(budget * need / all, need * Math.Min(0.2 * days, 1.0));
                from.Wealth -= got;
                r.Put(got);
                if (r.Wealth < Line * 0.6) AddNews(r, minutes, "relief", $"{who} sent coins to {r.Name}: the island is on its knees.");
            }
        }

        const double Loot = 2000.0;  // coins one raider can carry off (5% of a city's purse was 60 million, 2026-12-29)

        static Region RaidTarget(Dictionary<string, Faction> byId, IList<Region> all, List<Region> rIds, string crewId)
        {
            Region best = null;
            double bestScore = 0.0;
            foreach (var r in rIds)
            {
                if (r.Control == crewId || r.Population <= 0)
                    continue;
                double score = r.Wealth * r.Population / Math.Max(Garrison(byId, all, r) + 10.0, 1.0);
                if (score > bestScore)
                {
                    best = r;
                    bestScore = score;
                }
            }
            return best;
        }

        // Fighters guarding a region: its ruler's strength spread over everything it rules.
        static double Garrison(Dictionary<string, Faction> byId, IList<Region> all, Region r)
        {
            if (!byId.TryGetValue(r.Control, out var f))
                return 0.0;
            return f.Strength / Math.Max((double)Holdings(all, f.Id).Count, 1.0);
        }

        static void AddNews(Region r, double minutes, string kind, string text)
        {
            foreach (var n in r.News)
            {
                if (n.Kind == kind && minutes - n.Minutes < 1440.0)
                    return;
            }
            r.News.Add(new News { Minutes = minutes, Kind = kind, Text = text });
            if (r.News.Count > 6)
                r.News.RemoveAt(0);
        }

        // GDScript's String.capitalize(): words split on spaces/underscores, each Capitalized, joined by spaces.
        public static string Capitalize(string s) => GdString.Capitalize(s);

        static string Format(string pattern, params string[] values)
        {
            int i = 0;
            int at;
            while ((at = pattern.IndexOf("%s", StringComparison.Ordinal)) >= 0 && i < values.Length)
                pattern = pattern.Substring(0, at) + values[i++] + pattern.Substring(at + 2);
            return pattern;
        }

        static string PopFront(List<string> list)
        {
            string x = list[0];
            list.RemoveAt(0);
            return x;
        }

        // Godot's sort_custom is not stable... but with distinct keys it doesn't matter; ties keep a fixed order here.
        static List<string> StableSort(List<string> list, Func<string, string, bool> before)
        {
            var copy = list.ToList();
            copy.Sort((x, y) => before(x, y) ? -1 : (before(y, x) ? 1 : 0));
            return copy;
        }
    }
}
