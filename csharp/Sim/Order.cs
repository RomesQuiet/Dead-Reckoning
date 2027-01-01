// The world order (ADR-005): every pirate crew and every Marine unit as data. Pure C#, deterministic.
// Pirates: small / medium / great crews and the sea rulers (members are counts, captains are named people).
// The Marines: lieutenants, captains, vice-admirals, admirals and the Great Marine Commander, each with a ship
// (or a fleet), islands to keep, and a daily mode drawn from their post's time split (patrol, land, base...).
// Once per game day: ageing and deaths, recruiting, rare homecomings, bounties growing, pirates rising a tier,
// battles where hostile ships share waters, vice-admirals hunting famous crews, admirals hunting sea rulers, wars,
// and promotions to fill every post left empty (the most honoured of the post below; a great capture can jump).
// Data: data/order.json (parsed here, so the tests read the same file the game does).

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Sim
{
    public sealed class OrderConfig
    {
        public sealed class Tier
        {
            public string Id, Label, Ship, Known, Roam;
            public double Share, Power, BountyMin, BountyMax, AtSea, Growth;
            public int CrewMin, CrewMax, Officers;  // named officers below the first mate
        }
        public sealed class Nature
        {
            public string Id, Label;
            public double Weight;
            public bool AttacksPlayer, Robs, Raids;
        }
        public sealed class Post
        {
            public string Id, Label, Ship, Escort;
            public int Crew, Ships, Islands, PerMin, PerMax;
            public double Power, HonourMin, HonourMax, AgeMin, AgeMax;
            public Dictionary<string, double> Time = new(), TimeKingdom;
        }
        public sealed class ShipClass
        {
            public string Id, Label, Slot;
            public double Length, Hull, Guns, Crew, Speed, Price, BuildDays;
        }

        public Dictionary<string, Tier> Tiers = new();
        public List<string> TierOrder = new();
        public Dictionary<string, Nature> Natures = new();
        public Dictionary<string, Post> Posts = new();
        public List<string> PostOrder = new();
        public Dictionary<string, ShipClass> Ships = new();
        public List<string> Epithets = new(), CrewWords = new(), PiratePosts = new();
        public int CorsairSeats;
        public double UnitOnlyShare;  // your unit's victories without you count this much
        public List<string> CorsairTiers = new();
        public double CorruptShare, ExposedPerYear, RulerWarPerYear, RulerWarDays = 6;
        public HarbourConfig Harbour = new();
        public double KnownDays = 60, PersonKnowsMedium = 0.1, HonourPerDay = 0.05, ShipSpeed = 6.0;
        public string CaptureTier = "great";
        public double MortA = 0.0005, MortB = 0.085, Illness = 0.01, HomeReturn = 0.0004, RecruitPerDay = 0.02;
        public double MeetChance = 0.08, LossMin = 0.1, LossMax = 0.4, OfficerDeath = 0.15, CaptureChance = 0.35;
        public double BountyGain = 0.15, HonourGain = 0.05, HuntBounty = 50000000, WarPerYear = 0.15;

        static double D(JsonNode n, double d = 0) => n == null ? d : n.GetValue<double>();
        static int I(JsonNode n, int d = 0) => n == null ? d : (int)n.GetValue<double>();
        static string S(JsonNode n, string d = "") => n == null ? d : n.GetValue<string>();

        public static OrderConfig Parse(string json)
        {
            var root = JsonNode.Parse(json);
            var c = new OrderConfig();
            var p = root["pirates"];
            foreach (var kv in p["tiers"].AsObject())
            {
                var t = kv.Value;
                c.Tiers[kv.Key] = new Tier
                {
                    Id = kv.Key, Label = S(t["label"]), Ship = S(t["ship"]), Known = S(t["known"]), Roam = S(t["roam"]),
                    Share = D(t["share"]), Power = D(t["power"]), BountyMin = D(t["bounty"][0]), BountyMax = D(t["bounty"][1]),
                    AtSea = D(t["at_sea"]), Growth = D(t["growth"]), CrewMin = I(t["crew"][0]), CrewMax = I(t["crew"][1]), Officers = I(t["officers"]),
                };
            }
            foreach (var x in p["order"].AsArray())
                c.TierOrder.Add(S(x));
            foreach (var kv in p["natures"].AsObject())
            {
                var n = kv.Value;
                c.Natures[kv.Key] = new Nature
                {
                    Id = kv.Key, Label = S(n["label"]), Weight = D(n["weight"]), AttacksPlayer = n["attacks_player"]?.GetValue<bool>() ?? false,
                    Robs = n["robs"]?.GetValue<bool>() ?? false, Raids = n["raids"]?.GetValue<bool>() ?? false,
                };
            }
            c.KnownDays = D(p["known_days"], 60);
            c.PersonKnowsMedium = D(p["person_knows_medium"], 0.1);
            foreach (var x in p["epithets"].AsArray())
                c.Epithets.Add(S(x));
            foreach (var x in p["crew_words"].AsArray())
                c.CrewWords.Add(S(x));
            foreach (var x in p["posts"].AsArray())
                c.PiratePosts.Add(S(x));
            var m = root["marines"];
            foreach (var kv in m["posts"].AsObject())
            {
                var q = kv.Value;
                var post = new Post
                {
                    Id = kv.Key, Label = S(q["label"]), Ship = S(q["ship"]), Escort = S(q["escort"]), Crew = I(q["crew"]), Ships = I(q["ships"], 1),
                    Islands = I(q["islands"], 0), Power = D(q["power"]), HonourMin = D(q["honour"][0]), HonourMax = D(q["honour"][1]),
                    AgeMin = D(q["age"][0]), AgeMax = D(q["age"][1]),
                    PerMin = q["per_superior"] == null ? 0 : I(q["per_superior"][0]), PerMax = q["per_superior"] == null ? 0 : I(q["per_superior"][1]),
                };
                foreach (var t in q["time"].AsObject())
                    post.Time[t.Key] = D(t.Value);
                if (q["time_kingdom"] != null)
                {
                    post.TimeKingdom = new();
                    foreach (var t in q["time_kingdom"].AsObject())
                        post.TimeKingdom[t.Key] = D(t.Value);
                }
                c.Posts[kv.Key] = post;
            }
            foreach (var x in m["order"].AsArray())
                c.PostOrder.Add(S(x));
            c.HonourPerDay = D(m["honour_per_day"], 0.05);
            c.CaptureTier = S(m["capture_tier"], "great");
            c.UnitOnlyShare = D(m["honour_share"]["unit_only"]);
            var life = root["life"];
            c.MortA = D(life["mortality"][0]);
            c.MortB = D(life["mortality"][1]);
            c.Illness = D(life["illness"]);
            c.HomeReturn = D(life["home_return"]);
            c.RecruitPerDay = D(life["recruit_per_day"]);
            var b = root["battles"];
            c.MeetChance = D(b["meet_chance"]);
            c.LossMin = D(b["loss_share"][0]);
            c.LossMax = D(b["loss_share"][1]);
            c.OfficerDeath = D(b["officer_death"]);
            c.CaptureChance = D(b["capture_chance"]);
            c.BountyGain = D(b["bounty_gain"]);
            c.HonourGain = D(b["honour_gain"]);
            c.HuntBounty = D(b["hunt_bounty"]);
            c.WarPerYear = D(b["war_chance_per_year"]);
            foreach (var kv in root["ships"].AsObject())
            {
                var s = kv.Value;
                c.Ships[kv.Key] = new ShipClass
                {
                    Id = kv.Key, Label = S(s["label"]), Slot = S(s["slot"]), Length = D(s["length"]), Hull = D(s["hull"]), Guns = D(s["guns"]),
                    Crew = D(s["crew"]), Speed = D(s["speed"], 1), Price = D(s["price"]), BuildDays = D(s["build_days"]),
                };
            }
            c.Harbour = HarbourConfig.Parse(root["harbour"]);
            c.ShipSpeed = D(root["ship_speed"], 6.0);
            c.CorsairSeats = I(root["corsairs"]["seats"]);
            foreach (var x in root["corsairs"]["tiers"].AsArray())
                c.CorsairTiers.Add(S(x));
            c.CorruptShare = D(root["corruption"]["share"]);
            c.ExposedPerYear = D(root["corruption"]["exposed_per_year"]);
            c.RulerWarPerYear = D(root["ruler_war"]["chance_per_year"]);
            c.RulerWarDays = D(root["ruler_war"]["days"], 6);
            return c;
        }
    }

    /// <summary>A named person of the order: a Marine officer or a pirate captain / first mate.</summary>
    public sealed class Officer
    {
        public int Id;
        public string Name = "", Epithet = "", Nature = "";
        public bool Female;
        public double Age, Honour;  // Honour = a Marine's honour, or a pirate's bounty
        public string Status = "alive";  // alive, dead, captured
        public List<string> Diary = new();

        public void Write(double minutes, string text)
        {
            Diary.Add($"Day {(int)(minutes / 1440.0) + 1}: {text}");
            if (Diary.Count > 8)
                Diary.RemoveAt(0);
        }

        public string Title => Epithet == "" ? Name : $"\"{Epithet}\" {Name}";
    }

    public sealed class Crew
    {
        public int Id;
        public string Name = "", Tier = "small", Nature = "greedy", Ship = "sloop", Faction = "";
        public Officer Captain, Mate;
        public int Members, Home, Location;  // islands by index
        public List<int> Region = new();  // small crews: home (+ a neighbour); rulers: their islands
        public bool Gone;  // dissolved or captured: kept a while for notice boards and news, then dropped
        public int To = -1;  // on a voyage to this island (-1 = not sailing anywhere)
        public double Depart, Arrive;
        public Dictionary<int, double> Visited = new();  // island -> game minute last there (word of them)
        public double ShipReady = -1;  // game minute their new (bigger) ship is ready
        public int CapturedBy = -1;  // unit id
        public double Owed;  // meals nobody was paid for: what makes men leave
        public double Shot = -1;  // round shot and powder aboard, in units of iron (-1 = not laid in yet)
        public double Coins = -1, Hull = 1.0, Ashore = -1;  // their purse, how sound the ship is (Ship "" = they have none, since Ashore): Harbour.cs
        public Dictionary<string, double> Hold = new();
        public string Doing = "";  // what they live off just now
        public bool Settled;  // their end is in the books
        public bool Corsair;  // sails with the World Government's letter: the Marines leave it be
    }

    public sealed class Unit
    {
        public int Id;
        public string Post = "lieutenant";
        public Officer Officer;
        public int Crew, Superior = -1, Hulls = -1;  // Hulls: ships it has now (0 = it serves ashore)
        public double Shot = -1;  // its shot and powder, in units of iron
        public double Hurt;  // the part of its flagship that is shot away (0..1), till the yard has mended it
        public List<int> Islands = new();
        public int Hunt = -1;  // crew id hunted
        public double HuntUntil;
        public int HuntIsland = -1;
        public bool War;
        public int To = -1;
        public double Depart, Arrive;
        public int Location;  // the island it last reached
        public int Main => Islands.Count > 0 ? Islands[0] : 0;
    }

    public sealed class OrderIsland
    {
        public string Id = "", Name = "", Control = "";
        public double X, Z, Radius;
        public int Population;
        public bool Kingdom;
        public List<int> Near = new();  // nearest islands, nearest first
    }

    public sealed class OrderNews
    {
        public int Island;
        public string Kind = "", Text = "";
        public double Minutes;
    }

    public sealed partial class Order
    {
        public OrderConfig C;
        public ulong Seed;
        public List<OrderIsland> Islands = new();
        public List<Crew> Crews = new();
        public List<Unit> Units = new();
        public int Hq;  // the HQ island
        public long Day = -1;  // the last day stepped
        public int NextId = 1;
        public string PlayerPost = "";  // the player's Marine post ("" = none, or below Lieutenant)
        public List<string> FirstNames = new(), FemaleNames = new(), LastNames = new();
        public List<OrderNews> News = new();
        public bool WarOn;
        public double WarUntil;
        public int WarIsland = -1;
        public int RulerA = -1, RulerB = -1, RulerIsland = -1;  // two sea rulers at war over an island (crew ids)
        public double RulerUntil;
        public List<(int island, string faction)> Seized = new();  // islands that changed hands: the game takes them
        public int PlayerUnit = -1;  // the Marine unit the player commands
        public string PlayerName = "";
        public List<(int island, double honour)> Earned = new();  // your unit's victories: the game adds them to your honour

        public const int PlayerId = -2;  // the officer id that means "the player"

        // ------------------------------------------------------------------ helpers

        public static ulong Mix(ulong x)
        {
            x += 0x9E3779B97F4A7C15UL;
            x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9UL;
            x = (x ^ (x >> 27)) * 0x94D049BB133111EBUL;
            return x ^ (x >> 31);
        }

        /// <summary>0..1 from any keys (stable across runs and machines).</summary>
        public static double Hash01(params long[] keys)
        {
            ulong h = 1469598103934665603UL;
            foreach (var k in keys)
                h = Mix(h ^ (ulong)k);
            return (h >> 11) / 9007199254740992.0;
        }

        static int RangeI(Rng r, int a, int b) => a + (int)(r.Float() * (b - a + 1));

        static string Pick(Rng r, List<string> list) => list.Count == 0 ? "" : list[(int)(r.Float() * list.Count)];

        double Dist(int a, int b) => Math.Sqrt(Sq(Islands[a].X - Islands[b].X) + Sq(Islands[a].Z - Islands[b].Z));
        static double Sq(double x) => x * x;

        Officer NewOfficer(Rng r, double ageMin, double ageMax, double honourMin, double honourMax, bool epithet, string nature = "")
        {
            bool female = r.Float() < 0.35 && FemaleNames.Count > 0;
            var o = new Officer
            {
                Id = NextId++, Female = female,
                Name = Pick(r, female ? FemaleNames : FirstNames) + " " + Pick(r, LastNames),
                Age = ageMin + (ageMax - ageMin) * r.Float(), Honour = honourMin + (honourMax - honourMin) * r.Float(), Nature = nature,
            };
            if (epithet)
                o.Epithet = Pick(r, C.Epithets);
            return o;
        }

        double LogBounty(Rng r, OrderConfig.Tier t)
        {
            double u = r.Float() * r.Float();  // most crews sit low in their tier
            return Math.Exp(Math.Log(t.BountyMin) + (Math.Log(t.BountyMax) - Math.Log(t.BountyMin)) * u);
        }

        string PickNature(Rng r)
        {
            double total = C.Natures.Values.Sum(n => n.Weight), x = r.Float() * total;
            foreach (var n in C.Natures.Values)
            {
                x -= n.Weight;
                if (x <= 0)
                    return n.Id;
            }
            return C.Natures.Keys.First();
        }

        int WeightedIsland(Rng r, int total)
        {
            double x = r.Float() * Math.Max(total, 1);
            for (int i = 0; i < Islands.Count; i++)
            {
                x -= Islands[i].Population;
                if (x <= 0)
                    return i;
            }
            return Islands.Count - 1;
        }

        // ------------------------------------------------------------------ power

        /// <summary>How strong a crew is now: its tier's power x how full it is x how famous its captain is.</summary>
        public double PowerOf(Crew c)
        {
            var t = C.Tiers[c.Tier];
            double mid = (t.CrewMin + t.CrewMax) / 2.0;
            double fame = Math.Clamp((Math.Log(Math.Max(c.Captain.Honour, 1)) - Math.Log(t.BountyMin)) / (Math.Log(t.BountyMax) - Math.Log(t.BountyMin)), 0, 1);
            return t.Power * Math.Sqrt(Math.Max(c.Members, 1) / mid) * (0.75 + 0.5 * fame);
        }

        public double PowerOf(Unit u)
        {
            var p = C.Posts[u.Post];
            if (p.Crew <= 0)
                return p.Power;
            return p.Power * Math.Sqrt(Math.Max(u.Crew, 1) / (double)p.Crew);
        }

        // ------------------------------------------------------------------ making the world's order

        public static Order Create(ulong seed, List<OrderIsland> islands, List<(string faction, int home, string name, string leader)> rulers,
            OrderConfig config, List<string> first, List<string> female, List<string> last, int hq, double minutes)
        {
            var o = new Order { C = config, H = config.Harbour, Seed = seed, Islands = islands, FirstNames = first, FemaleNames = female, LastNames = last, Hq = hq };
            o.Day = (long)(minutes / 1440.0);
            for (int i = 0; i < islands.Count; i++)
                islands[i].Near = Enumerable.Range(0, islands.Count).Where(j => j != i).OrderBy(j => o.Dist(i, j)).ToList();
            var r = new Rng(seed ^ 0x0ADE5005UL);
            o.MakeMarines(r);
            o.MakePirates(r, rulers, minutes);
            o.FillCorsairs(minutes, null);
            return o;
        }

        void MakeMarines(Rng r)
        {
            int n = Islands.Count;
            // vice-admirals each keep 3 islands that lie together (round the world's middle, in turn)
            var byAngle = Enumerable.Range(0, n).OrderBy(i => Math.Atan2(Islands[i].Z, Islands[i].X)).ToList();
            var gmc = NewUnit(r, "commander", -1, new List<int> { Hq });
            int perVa = Math.Max(C.Posts["vice_admiral"].Islands, 1);
            int vas = (n + perVa - 1) / perVa;
            int perAdm = Math.Max(C.Posts["vice_admiral"].PerMax, 1);
            int admirals = Math.Max((vas + perAdm - 1) / perAdm, 1);
            var adm = new List<Unit>();
            for (int a = 0; a < admirals; a++)
                adm.Add(NewUnit(r, "admiral", gmc.Id, new List<int> { Hq }));
            for (int v = 0; v < vas; v++)
            {
                var isl = byAngle.Skip(v * perVa).Take(perVa).OrderByDescending(i => Islands[i].Population).ToList();
                var va = NewUnit(r, "vice_admiral", adm[v % admirals].Id, isl);
                var cp = C.Posts["captain"];
                int captains = RangeI(r, cp.PerMin, cp.PerMax);
                var caps = new List<Unit>();
                for (int k = 0; k < captains; k++)
                    caps.Add(NewUnit(r, "captain", va.Id, new List<int>()));
                for (int k = 0; k < Math.Max(captains, isl.Count); k++)  // each island has a captain; a captain keeps 1 (or shares one)
                {
                    var cap = caps[k % captains];
                    if (!cap.Islands.Contains(isl[k % isl.Count]))
                        cap.Islands.Add(isl[k % isl.Count]);
                }
                var lp = C.Posts["lieutenant"];
                foreach (var cap in caps)
                {
                    cap.Location = cap.Main;
                    int lts = RangeI(r, lp.PerMin, lp.PerMax);
                    for (int k = 0; k < lts; k++)
                        NewUnit(r, "lieutenant", cap.Id, new List<int> { cap.Islands[k % cap.Islands.Count] });
                }
            }
        }

        Unit NewUnit(Rng r, string post, int superior, List<int> islands)
        {
            var p = C.Posts[post];
            var u = new Unit
            {
                Id = NextId++, Post = post, Superior = superior, Islands = islands, Crew = p.Crew,
                Officer = NewOfficer(r, p.AgeMin, p.AgeMax, p.HonourMin, p.HonourMax, post != "lieutenant" && post != "captain"),
            };
            u.Location = u.Main;
            Units.Add(u);
            return u;
        }

        void MakePirates(Rng r, List<(string faction, int home, string name, string leader)> rulers, double minutes)
        {
            int people = Islands.Sum(i => i.Population);
            foreach (var tier in C.TierOrder)
            {
                var t = C.Tiers[tier];
                double want = t.Share * people;
                double have = 0;
                while (have < want)
                {
                    var c = NewCrew(r, tier, WeightedIsland(r, people), minutes);
                    have += c.Members;
                }
            }
            foreach (var (faction, home, name, leader) in rulers)  // the pirate factions are the sea rulers' crews
            {
                var c = NewCrew(r, "ruler", Math.Clamp(home, 0, Islands.Count - 1), minutes);
                c.Faction = faction;
                c.Name = name;
                if (leader != "")
                    c.Captain.Name = leader;
                c.Region = Enumerable.Range(0, Islands.Count).Where(i => Islands[i].Control == faction).ToList();
                if (!c.Region.Contains(c.Home))
                    c.Region.Insert(0, c.Home);
            }
        }

        Crew NewCrew(Rng r, string tier, int home, double minutes)
        {
            var t = C.Tiers[tier];
            var c = new Crew
            {
                Id = NextId++, Tier = tier, Nature = PickNature(r), Ship = t.Ship, Home = home, Location = home,
                Members = RangeI(r, t.CrewMin, t.CrewMax),
            };
            bool famous = tier != "small";
            c.Captain = NewOfficer(r, 18, 55, 0, 0, famous, c.Nature);
            c.Captain.Honour = LogBounty(r, t);
            if (famous)
                c.Mate = NewOfficer(r, 18, 55, c.Captain.Honour * 0.2, c.Captain.Honour * 0.5, false, c.Nature);
            string last = c.Captain.Name.Split(' ').Last();
            c.Name = r.Float() < 0.5 ? $"the {last} Pirates" : $"the {Pick(r, C.CrewWords)} Pirates";
            c.Region.Add(home);
            if (tier == "small" && r.Float() < 0.5 && Islands[home].Near.Count > 0)
                c.Region.Add(Islands[home].Near[0]);  // known round 1-2 islands
            if (t.Roam == "world" && Islands[home].Near.Count > 0)
                c.Location = r.Float() < 0.5 ? home : Islands[home].Near[(int)(r.Float() * Math.Min(5, Islands[home].Near.Count))];
            c.Visited[c.Location] = minutes;
            Crews.Add(c);
            return c;
        }

        // ------------------------------------------------------------------ daily modes and where things are

        /// <summary>What a Marine unit does on a game day: patrol, land, base, fortress, hq, hunt, war.</summary>
        public string ModeOf(Unit u, long day)
        {
            if (u.War)
                return "war";
            if (u.Hunt >= 0)
                return "hunt";
            if (u.Hulls == 0)
                return Hash01((long)Seed, u.Id, day, 79) < 0.5 ? "land" : "base";  // (no ship: they serve ashore)
            var p = C.Posts[u.Post];
            var split = p.TimeKingdom != null && Islands[u.Main].Kingdom ? p.TimeKingdom : p.Time;
            double x = Hash01((long)Seed, u.Id, day, 77);
            foreach (var kv in split)
            {
                x -= kv.Value;
                if (x <= 0)
                    return kv.Key;
            }
            return split.Keys.Last();
        }

        /// <summary>Whether a pirate crew is out at sea on a game day (else moored: home cove or the island it is at).</summary>
        public bool AtSea(Crew c, long day) => c.Ship != "" && (c.To >= 0 || Hash01((long)Seed, c.Id, day, 91) < C.Tiers[c.Tier].AtSea);

        /// <summary>The island whose waters a unit is in on this day (for battles and for who is near you).</summary>
        public int WatersOf(Unit u, long day)
        {
            switch (ModeOf(u, day))
            {
                case "hq":
                    return Hq;
                case "fortress":
                    return FortressIsland(u);
                case "base":
                    return BaseIsland(u);
                case "patrol":
                    return u.Islands.Count == 0 ? u.Main : u.Islands[(int)(Hash01((long)Seed, u.Id, day, 5) * u.Islands.Count)];
                default:
                    return u.Location;
            }
        }

        /// <summary>The officers who are in their building on this island today (ADR-005's time split; not the player).</summary>
        public IEnumerable<Unit> Ashore(int island, long day) => Units.Where(u => u.Officer.Status == "alive" && u.Officer.Id != PlayerId && u.To < 0
            && ModeOf(u, day) is "base" or "fortress" or "hq" && WatersOf(u, day) == island);

        public Unit UnitById(int id) => Units.FirstOrDefault(x => x.Id == id);
        public Crew CrewById(int id) => Crews.FirstOrDefault(x => x.Id == id);

        /// <summary>A lieutenant's base is its captain's; a captain's is its own island.</summary>
        public int BaseIsland(Unit u)
        {
            if (u.Post == "lieutenant")
            {
                var cap = UnitById(u.Superior);
                return cap != null ? cap.Main : u.Main;
            }
            return u.Main;
        }

        /// <summary>The fortress a unit reports to: its vice-admiral's main island.</summary>
        public int FortressIsland(Unit u)
        {
            var x = u;
            for (int guard = 0; x != null && guard < 6; guard++)
            {
                if (x.Post == "vice_admiral")
                    return x.Main;
                x = UnitById(x.Superior);
            }
            return u.Main;
        }

        /// <summary>Islands with a base (captains), a fortress (vice-admirals) and the HQ.</summary>
        public HashSet<int> BaseIslands() => Units.Where(u => u.Post == "captain").SelectMany(u => u.Islands.Take(1)).ToHashSet();
        public HashSet<int> FortressIslands() => Units.Where(u => u.Post == "vice_admiral").Select(u => u.Main).ToHashSet();

        // ------------------------------------------------------------------ the daily step

        /// <summary>Steps every whole day up to `minutes`. Returns the news made (also kept in News).</summary>
        public List<OrderNews> Advance(double minutes, ulong rngState, double playerHonour, bool playerMarine)
        {
            var made = new List<OrderNews>();
            long today = (long)(minutes / 1440.0);
            int steps = 0;
            while (Day < today && steps < 30)  // (a long fast travel: at most a month of days at once)
            {
                Day++;
                steps++;
                var r = new Rng(rngState ^ Mix((ulong)Day));
                StepDay(r, Day * 1440.0 + 720.0, made, playerHonour, playerMarine);
            }
            if (Day < today)
                Day = today;
            News.AddRange(made);
            if (News.Count > 200)
                News.RemoveRange(0, News.Count - 200);
            return made;
        }

        void Say(List<OrderNews> made, int island, double minutes, string kind, string text)
        {
            made.Add(new OrderNews { Island = island, Minutes = minutes, Kind = kind, Text = text });
        }

        void StepDay(Rng r, double now, List<OrderNews> made, double playerHonour, bool playerMarine)
        {
            var vacant = Units.Where(u => u.Officer.Status != "alive").ToList();  // e.g. the post the player left
            // ageing, deaths of age and illness
            foreach (var u in Units)
            {
                u.Officer.Age += 1.0 / 365.0;
                u.Officer.Honour += C.HonourPerDay;
                if (u.Officer.Id == PlayerId)
                    u.Officer.Honour = playerHonour;
                else if (IsCorrupt(u.Officer) && u.Officer.Status == "alive" && Hash01((long)Seed, Day, u.Id, 73) < C.ExposedPerYear / 365.0)
                {
                    u.Officer.Status = "dismissed";
                    Say(made, u.Main, now, "order", $"{C.Posts[u.Post].Label} {u.Officer.Name} was found taking pirates' money and thrown out of the Marines.");
                    vacant.Add(u);
                }
                if (u.Officer.Id != PlayerId && Dies(r, u.Officer))
                {
                    u.Officer.Status = "dead";
                    Say(made, u.Main, now, "order", $"{C.Posts[u.Post].Label} {u.Officer.Name} of the Marines has died, aged {(int)u.Officer.Age}.");
                    vacant.Add(u);
                }
                if (!Real && u.Crew < C.Posts[u.Post].Crew && r.Float() < 0.3)
                    u.Crew++;  // recruits
                if (u.Crew > 1 && r.Float() < C.HomeReturn * u.Crew / 365.0 * 50.0)  // very, very rarely a soldier goes home
                {
                    u.Crew--;
                    if (Real) Home(u.Main, 1);
                    int home = (int)(Hash01((long)Seed, u.Id, Day, 41) * Islands.Count);
                    Say(made, home, now, "order", $"A Marine soldier came home to {Islands[home].Name} after years away.");
                }
            }
            if (Real)
                Harbour(r, now, made);
            int people = Islands.Sum(i => i.Population);
            foreach (var c in Crews.Where(c => !c.Gone).ToList())
                StepCrew(r, c, now, made);
            // however a sea ruler fell (age, a fight, you), the seat passes on (ADR-005)
            foreach (var c in Crews.Where(c => c.Gone && c.Tier == "ruler").ToList())
                if (!Crews.Any(x => !x.Gone && x.Tier == "ruler" && x.Faction == c.Faction))
                    Succession(c, now, made);
            foreach (var c in Crews)
                if (c.Gone)
                    Settle(c);
            Crews.RemoveAll(c => c.Gone);  // (their end is in the news; hunts of them stop)
            // new small crews form when there are fewer pirates than the data's share
            var small = C.Tiers["small"];
            double have = Crews.Where(c => !c.Gone && c.Tier == "small").Sum(c => c.Members);
            for (int k = 0; k < (Real ? 60 : 20) && have < small.Share * people * 0.97; k++)
            {
                int from = WeightedIsland(r, people);
                if (Real && (Havens[from].Traders < Math.Max(Havens[from].TradersFull * 0.4, 1) || Regions[from].Population < 200 || r.Float() > 1.5 - Regions[from].Mood))
                    continue;  // (no ship to be had there, nobody to go, or life is good)
                var c = NewCrew(r, "small", from, now);
                have += c.Members;
                if (Real)
                {
                    c.Members = Enlist(from, c.Members);
                    Havens[from].Traders--;
                    c.Coins = Take(from, c.Members * H.Meal * 5.0);  // (their savings)
                }
                Say(made, c.Home, now, "order", Real ? $"{c.Captain.Name} and a few others took a sloop out of {Islands[c.Home].Name} and turned pirate: {c.Name}, they call themselves." : $"A new pirate crew, {c.Name}, put to sea from {Islands[c.Home].Name} under {c.Captain.Name}.");
            }
            Hunts(r, now, made);
            Battles(r, now, made, vacant);
            War(r, now, made, vacant);
            RulerWars(now, made);
            FillCorsairs(now, made);
            Promote(r, vacant, now, made, playerHonour, playerMarine);
            // Marine voyages (hunts, war) arrive
            foreach (var u in Units.Where(u => u.To >= 0 && now >= u.Arrive))
            {
                u.Location = u.To;
                u.To = -1;
            }
        }

        bool Dies(Rng r, Officer o)
        {
            if (o.Status != "alive")
                return false;
            double yearly = C.MortA * Math.Exp(C.MortB * o.Age) + C.Illness;
            return r.Float() < yearly / 365.0;
        }

        void StepCrew(Rng r, Crew c, double now, List<OrderNews> made)
        {
            var t = C.Tiers[c.Tier];
            c.Captain.Age += 1.0 / 365.0;
            if (c.Mate != null)
                c.Mate.Age += 1.0 / 365.0;
            if (c.Captain.Status == "dead" || Dies(r, c.Captain))  // (killed close up: OrderBridge.CaptainKilled)
            {
                c.Captain.Status = "dead";
                if (c.Mate != null && c.Mate.Status == "alive")
                {
                    Say(made, c.Location, now, "order", $"{c.Captain.Name}, captain of {c.Name}, is dead. {c.Mate.Name} takes the helm.");
                    var old = c.Captain;
                    c.Captain = c.Mate;
                    c.Captain.Honour = Math.Max(c.Captain.Honour, old.Honour * 0.6);
                    c.Mate = null;
                }
                else
                {
                    Say(made, c.Location, now, "order", $"{c.Captain.Name}, captain of {c.Name}, is dead; the crew scattered.");
                    c.Gone = true;
                    return;
                }
            }
            if (c.Mate != null && Dies(r, c.Mate))
                c.Mate.Status = "dead";
            if (c.Mate == null && c.Tier != "small" && r.Float() < 0.02)
                c.Mate = NewOfficer(r, 18, 50, c.Captain.Honour * 0.2, c.Captain.Honour * 0.4, false, c.Nature);
            if (c.Members < t.CrewMax && r.Float() < C.RecruitPerDay * 10 && (!Real || c.Coins > 0 && c.To < 0))
                c.Members += Real ? (Regions[c.Location].Population > 60 ? Enlist(c.Location, 1) : 0) : 1;
            if (r.Float() < C.HomeReturn * c.Members / 365.0 * 50.0 && c.Members > t.CrewMin)  // (x50: across the whole world a few a year)
            {
                c.Members--;
                if (Real) Home(c.Home, 1);
                Say(made, c.Home, now, "order", $"A sailor of {c.Name} came home to {Islands[c.Home].Name} after years at sea.");
            }
            bool sea = AtSea(c, Day);
            var n = C.Natures[c.Nature];
            if (sea && !c.Corsair && (n.Robs || n.Raids || c.Nature == "adventurer"))
                c.Captain.Honour *= 1.0 + t.Growth * (0.5 + r.Float()) * (n.Raids ? 1.5 : 1.0);
            // a new ship for a crew that rose a tier
            if (Real)
                c.ShipReady = -1;  // (a yard builds it: Harbour.cs)
            if (c.ShipReady >= 0 && now >= c.ShipReady)
            {
                c.Ship = t.Ship;
                c.ShipReady = -1;
            }
            // rising a tier
            int ti = C.TierOrder.IndexOf(c.Tier);
            if (c.Captain.Honour > t.BountyMax && ti < C.TierOrder.Count - 1)
            {
                string next = C.TierOrder[ti + 1];
                if (next != "ruler")
                {
                    c.Tier = next;
                    if (c.Captain.Epithet == "")
                        c.Captain.Epithet = Pick(r, C.Epithets);
                    var nt = C.Tiers[next];
                    c.ShipReady = now + C.Ships[nt.Ship].BuildDays * 1440.0;
                    if (c.Region.Count < 2 && nt.Roam == "world")
                        c.Region = new List<int> { c.Home };
                    c.Captain.Write(now, $"rose to fame: now one of the {nt.Label.ToLower()}, with a bounty of {c.Captain.Honour:0}");
                    Say(made, c.Location, now, "order", $"{c.Captain.Title} of {c.Name} is now worth {c.Captain.Honour:0} coins.");
                }
                else
                    c.Captain.Honour = Math.Min(c.Captain.Honour, t.BountyMax * 0.999);  // a sea ruler's seat must fall free first
            }
            // where they go
            if (c.To >= 0)
            {
                if (now >= c.Arrive)
                {
                    c.Location = c.To;
                    c.To = -1;
                    c.Visited[c.Location] = now;
                }
            }
            else if (sea && c.Id != RulerA && c.Id != RulerB)  // (rulers at war stay where the war is)
            {
                var roam = t.Roam;
                List<int> pool = roam == "home" ? c.Region : Islands[c.Location].Near.Take(5).ToList();
                if (pool.Count > 1 || (pool.Count == 1 && pool[0] != c.Location))
                {
                    int to = pool[(int)(r.Float() * pool.Count)];
                    if (to != c.Location)
                        SetVoyage(c, to, now);
                }
            }
            if (c.Tier != "small")
                c.Visited[c.Location] = c.To >= 0 ? c.Visited.GetValueOrDefault(c.Location, now) : now;
        }

        /// <summary>A crew sets out for an island now (true also if it lies there already).</summary>
        public bool Send(Crew c, int to, double now)
        {
            if (c.Ship == "" || to >= Islands.Count) return false;
            if (c.Location != to) SetVoyage(c, to, now);
            return true;
        }

        void SetVoyage(Crew c, int to, double now)
        {
            if (c.Ship == "")
                return;
            c.To = to;
            c.Depart = now;
            c.Arrive = now + Dist(c.Location, to) * 1.3 / (C.ShipSpeed * C.Ships[c.Ship].Speed);
        }

        void SetVoyage(Unit u, int to, double now)
        {
            if (u.Location == to || u.Hulls == 0)
                return;
            u.To = to;
            u.Depart = now;
            u.Arrive = now + Dist(u.Location, to) * 1.3 / (C.ShipSpeed * C.Ships[C.Posts[u.Post].Ship].Speed);
        }

        // ------------------------------------------------------------------ hunts, battles, war

        void Hunts(Rng r, double now, List<OrderNews> made)
        {
            foreach (var u in Units.Where(u => u.Hunt >= 0))
            {
                var prey = CrewById(u.Hunt);
                if (prey == null || prey.Gone || prey.Corsair || now > u.HuntUntil)
                {
                    u.Hunt = -1;
                    if (!u.War)
                        SetVoyage(u, u.Main, now);
                    continue;
                }
                if (u.To < 0 && u.Location != prey.Location)
                    SetVoyage(u, prey.Location, now);
            }
            foreach (var va in Units.Where(u => u.Post == "vice_admiral" && u.Hunt < 0 && !u.War && u.Officer.Id != PlayerId && !IsCorrupt(u.Officer)))
            {
                var prey = Crews.Where(c => !c.Gone && c.Tier != "small" && c.Tier != "ruler" && !c.Corsair && c.Captain.Honour >= C.HuntBounty
                        && va.Islands.Any(i => Dist(i, c.Location) < 6000.0))
                    .OrderByDescending(c => c.Captain.Honour).FirstOrDefault();
                if (prey != null && r.Float() < 0.1)
                {
                    va.Hunt = prey.Id;
                    va.HuntUntil = now + 20 * 1440.0;
                    SetVoyage(va, prey.Location, now);
                    va.Officer.Write(now, $"set out to hunt {prey.Captain.Title} of {prey.Name}");
                    Say(made, va.Main, now, "order", $"Vice-Admiral {va.Officer.Title} has sailed to hunt {prey.Captain.Title}.");
                }
            }
            if (Real)  // ADR-009: a captain goes after whoever lives off robbing in his own waters
                foreach (var cap in Units.Where(u => u.Post == "captain" && u.Hunt < 0 && u.To < 0 && !u.War && u.Hulls > 0 && u.Officer.Status == "alive" && u.Officer.Id != PlayerId && !IsCorrupt(u.Officer)))
                {
                    if (r.Float() >= 0.12)
                        continue;
                    double mine = PowerOf(cap);
                    var prey = Crews.Where(c => !c.Gone && c.Ship != "" && c.To < 0 && !c.Corsair && (c.Doing is "robbing" or "raiding") && cap.Islands.Contains(c.Location) && c.Tier != "ruler").OrderByDescending(c => c.Captain.Honour).FirstOrDefault(c => PowerOf(c) < mine * 1.6);
                    if (prey == null)
                        continue;
                    cap.Hunt = prey.Id;
                    cap.HuntUntil = now + 8 * 1440.0;
                    if (prey.Tier != "small")
                        Say(made, cap.Main, now, "order", $"Captain {cap.Officer.Name} of the Marines is after {prey.Name}, who have been robbing off {Islands[prey.Location].Name}.");
                }
            foreach (var adm in Units.Where(u => u.Post == "admiral" && u.Hunt < 0 && !u.War && u.Officer.Id != PlayerId && !IsCorrupt(u.Officer)))
            {
                var ruler = Crews.Where(c => !c.Gone && c.Tier == "ruler" && C.Natures[c.Nature].Raids).OrderByDescending(c => c.Captain.Honour).FirstOrDefault();
                if (ruler != null && r.Float() < 0.01)
                {
                    adm.Hunt = ruler.Id;
                    adm.HuntUntil = now + 30 * 1440.0;
                    SetVoyage(adm, ruler.Location, now);
                    Say(made, Hq, now, "order", $"Admiral {adm.Officer.Title} leaves the Marine HQ to hunt the sea ruler {ruler.Captain.Title}.");
                }
            }
        }

        static bool Hostile(Crew a, Crew b)
        {
            bool badA = a.Nature == "cruel" || a.Nature == "conqueror", badB = b.Nature == "cruel" || b.Nature == "conqueror";
            return a.Faction == "" || b.Faction == "" ? (badA || badB) : a.Faction != b.Faction;
        }

        void Battles(Rng r, double now, List<OrderNews> made, List<Unit> vacant)
        {
            var units = new Dictionary<int, List<Unit>>();
            foreach (var u in Units.Where(u => u.Officer.Status == "alive" && u.To < 0 && u.Post != "commander" && !u.War))
            {
                int w = WatersOf(u, Day);
                if (!units.ContainsKey(w))
                    units[w] = new List<Unit>();
                units[w].Add(u);
            }
            var crews = new Dictionary<int, List<Crew>>();
            foreach (var c in Crews.Where(c => !c.Gone && c.To < 0))
            {
                if (!crews.ContainsKey(c.Location))
                    crews[c.Location] = new List<Crew>();
                crews[c.Location].Add(c);
            }
            foreach (var kv in crews)
            {
                var here = units.GetValueOrDefault(kv.Key);
                foreach (var c in kv.Value)
                {
                    if (c.Gone)
                        continue;
                    var hunter = here?.FirstOrDefault(u => u.Hunt == c.Id && u.Location == c.Location);
                    bool meet = !c.Corsair && (hunter != null || (here != null && here.Count > 0 && r.Float() < C.MeetChance * (AtSea(c, Day) ? 1.0 : 0.3)));
                    if (meet)
                    {
                        var u = hunter ?? here[(int)(r.Float() * here.Count)];
                        if (c.Tier == "ruler" && u.Post != "admiral" && hunter == null)
                            continue;  // nobody below an admiral picks a fight with a sea ruler
                        if (hunter == null && IsCorrupt(u.Officer))  // paid to see nothing
                        {
                            if (Hash01((long)Seed, Day, c.Id, 71) < 0.1)
                                Say(made, c.Location, now, "order", $"Pirates came and went off {Islands[c.Location].Name}; the Marines saw nothing, they say.");
                            continue;
                        }
                        Fight(r, u, c, now, made, vacant);
                        continue;
                    }
                    if (r.Float() < C.MeetChance * (c.Corsair ? 1.0 : 0.3))  // pirate against pirate (corsairs go looking)
                    {
                        var other = kv.Value.FirstOrDefault(o => o != c && !o.Gone && (Hostile(c, o) || c.Corsair != o.Corsair));
                        if (other != null)
                            Fight(r, c, other, now, made);
                    }
                }
            }
        }

        double Losses(Rng r, bool won) => won ? C.LossMin * r.Float() : C.LossMin + (C.LossMax - C.LossMin) * r.Float();

        /// <summary>A Marine unit against a pirate crew, decided by power.</summary>
        public void Fight(Rng r, Unit u, Crew c, double now, List<OrderNews> made, List<Unit> vacant)
        {
            double pu = PowerOf(u), pc = PowerOf(c);
            bool marinesWin = r.Float() < pu / (pu + pc);
            u.Crew = Math.Max(1, u.Crew - (int)Math.Round(u.Crew * Losses(r, marinesWin)));
            c.Members = Math.Max(1, c.Members - (int)Math.Round(c.Members * Losses(r, !marinesWin)));
            if (Real)
            {
                Fired(u); Fired(c);
                if (marinesWin)
                    Spoils(r, c, null, now, made);
                else if (u.Hulls > 0 && r.Float() < H.SinkChance)
                    u.Hulls--;
            }
            string where = Islands[c.Location].Name;
            string who = $"{C.Posts[u.Post].Label} {u.Officer.Name}";
            if (marinesWin)
            {
                bool mine = u.Officer.Id == PlayerId;
                if (mine)  // won without you: your own scale, and only a small part of it
                {
                    double got = Math.Clamp(pc / 10.0, 1.0, 60.0) * C.UnitOnlyShare;
                    u.Officer.Honour += got;
                    Earned.Add((c.Location, got));
                }
                else
                    u.Officer.Honour += C.HonourGain * pc * 10.0;
                if (r.Float() < C.CaptureChance || u.Hunt == c.Id)
                {
                    c.Gone = true;
                    c.CapturedBy = u.Id;
                    c.Captain.Status = "captured";
                    if (!mine)
                        u.Officer.Honour += c.Captain.Honour / 1000000.0;
                    u.Officer.Write(now, $"captured {c.Captain.Title} of {c.Name} off {where}");
                    Say(made, c.Location, now, "battle", $"{who} captured {c.Captain.Title} of {c.Name} off {where}!");
                    if (u.Hunt == c.Id)
                        u.Hunt = -1;
                    if (C.TierOrder.IndexOf(c.Tier) >= C.TierOrder.IndexOf(C.CaptureTier))
                        JumpPost(u, now, made, vacant);
                }
                else if (c.Tier != "small" || r.Float() < 0.25)
                    Say(made, c.Location, now, "battle", $"{who} beat {c.Name} off {where}; they fled.");
                if (r.Float() < C.OfficerDeath && c.Captain.Status == "alive")
                {
                    c.Captain.Status = "dead";
                    c.Gone = c.Mate == null || c.Mate.Status != "alive";
                    if (!c.Gone)
                    {
                        c.Captain = c.Mate;
                        c.Mate = null;
                    }
                }
            }
            else
            {
                c.Captain.Honour *= 1.0 + C.BountyGain * Math.Min(pu / Math.Max(pc, 1), 3.0);
                c.Captain.Write(now, $"beat the Marines of {u.Officer.Name} off {where}");
                Say(made, c.Location, now, "battle", $"{c.Captain.Title} of {c.Name} beat the Marines of {who} off {where}!");
                if (r.Float() < C.OfficerDeath && u.Officer.Status == "alive" && u.Officer.Id != PlayerId)
                {
                    u.Officer.Status = "dead";
                    Say(made, u.Main, now, "order", $"{who} fell in battle.");
                    vacant.Add(u);
                }
                if (u.Hunt == c.Id)
                    u.Hunt = -1;
            }
        }

        /// <summary>Pirates against pirates.</summary>
        public void Fight(Rng r, Crew a, Crew b, double now, List<OrderNews> made)
        {
            double pa = PowerOf(a), pb = PowerOf(b);
            bool aWins = r.Float() < pa / (pa + pb);
            var (w, l) = aWins ? (a, b) : (b, a);
            w.Members = Math.Max(1, w.Members - (int)Math.Round(w.Members * Losses(r, true)));
            l.Members = Math.Max(1, l.Members - (int)Math.Round(l.Members * Losses(r, false)));
            w.Captain.Honour *= 1.0 + C.BountyGain * 0.5;
            Spoils(r, l, w, now, made);
            if (w.Tier != "small" || l.Tier != "small" || r.Float() < 0.25)
                Say(made, w.Location, now, "battle", $"{w.Name} fought {l.Name} off {Islands[w.Location].Name} and won.");
            if (r.Float() < C.OfficerDeath)
            {
                l.Captain.Status = "dead";
                l.Gone = l.Mate == null || l.Mate.Status != "alive";
                if (!l.Gone)
                {
                    l.Captain = l.Mate;
                    l.Mate = null;
                }
            }
        }

        void War(Rng r, double now, List<OrderNews> made, List<Unit> vacant)
        {
            if (WarOn && now >= WarUntil)
            {
                WarOn = false;
                var ruler = Crews.FirstOrDefault(c => c.Tier == "ruler" && !c.Gone && c.Location == WarIsland);
                var fleet = Units.Where(u => u.War).ToList();
                double pm = fleet.Sum(PowerOf), pr = ruler != null ? PowerOf(ruler) + Crews.Where(c => !c.Gone && c.Faction != "" && c.Faction == ruler.Faction && c != ruler).Sum(PowerOf) : 0;
                bool marinesWin = ruler == null || r.Float() < pm / (pm + pr);
                foreach (var u in fleet)
                {
                    u.War = false;
                    u.Crew = Math.Max(1, u.Crew - (int)Math.Round(u.Crew * Losses(r, marinesWin)));
                    if (u.Post == "admiral" && !marinesWin && r.Float() < C.OfficerDeath && u.Officer.Id != PlayerId)
                    {
                        u.Officer.Status = "dead";
                        vacant.Add(u);
                        Say(made, WarIsland, now, "order", $"Admiral {u.Officer.Title} fell in the war.");
                    }
                    SetVoyage(u, Hq, now);
                }
                if (ruler != null)
                {
                    ruler.Members = Math.Max(1, ruler.Members - (int)Math.Round(ruler.Members * Losses(r, !marinesWin)));
                    if (marinesWin && r.Float() < 0.5)
                    {
                        ruler.Captain.Status = r.Float() < 0.5 ? "dead" : "captured";
                        ruler.Gone = true;
                        Say(made, WarIsland, now, "war", $"The war is over: the sea ruler {ruler.Captain.Title} has {(ruler.Captain.Status == "dead" ? "fallen" : "been taken")}.");
                        Succession(ruler, now, made);
                    }
                    else
                    {
                        ruler.Captain.Honour *= marinesWin ? 1.0 : 1.2;
                        Say(made, WarIsland, now, "war", marinesWin ? $"The Marines drove {ruler.Captain.Title} back." : $"The Marines lost the war against {ruler.Captain.Title}!");
                    }
                }
                return;
            }
            if (WarOn || r.Float() >= C.WarPerYear / 365.0)
                return;
            var foe = Crews.Where(c => c.Tier == "ruler" && !c.Gone).OrderBy(_ => r.Float()).FirstOrDefault();
            if (foe == null)
                return;
            WarOn = true;
            WarIsland = foe.Location;
            WarUntil = now + 4 * 1440.0;
            foreach (var u in Units.Where(u => (u.Post == "admiral" || u.Post == "commander") && u.Officer.Status == "alive"))
            {
                u.War = true;
                SetVoyage(u, WarIsland, now);
            }
            Say(made, Hq, now, "war", $"WAR! The Great Marine Commander {Units.First(u => u.Post == "commander").Officer.Title} and the admirals sail against the sea ruler {foe.Captain.Title}.");
        }

        /// <summary>A sea ruler is gone: the great pirate with the highest bounty takes the seat (and the faction).</summary>
        void Succession(Crew fallen, double now, List<OrderNews> made)
        {
            var heir = Crews.Where(c => !c.Gone && c.Tier == "great").OrderByDescending(c => c.Captain.Honour).FirstOrDefault();
            if (heir == null)
                return;
            heir.Tier = "ruler";
            heir.Corsair = false;  // a sea ruler answers to nobody
            heir.Faction = fallen.Faction;
            heir.Region = new List<int>(fallen.Region);
            heir.Captain.Honour = Math.Max(heir.Captain.Honour, C.Tiers["ruler"].BountyMin * 1.05);
            heir.ShipReady = now + C.Ships[C.Tiers["ruler"].Ship].BuildDays * 1440.0;
            Say(made, heir.Location, now, "war", $"{heir.Captain.Title} of {heir.Name} is the new sea ruler.");
        }

        // ------------------------------------------------------------------ posts

        int PostIndex(string post) => C.PostOrder.IndexOf(post);

        /// <summary>A great capture: the officer takes the post above from its least honoured holder (who steps down).</summary>
        void JumpPost(Unit u, double now, List<OrderNews> made, List<Unit> vacant)
        {
            int pi = PostIndex(u.Post);
            if (u.Officer.Status != "alive" || pi < 0 || pi + 2 >= C.PostOrder.Count)  // never into the admirals' or the commander's seat this way
                return;
            string above = C.PostOrder[pi + 1];
            var low = Units.Where(x => x.Post == above && x.Officer.Status == "alive" && !vacant.Contains(x)).OrderBy(x => x.Officer.Honour).FirstOrDefault();
            if (low == null || low.Officer.Honour >= u.Officer.Honour * 2.0)
                return;
            (u.Officer, low.Officer) = (low.Officer, u.Officer);
            foreach (var x in new[] { u, low })  // you can rise this way, and be pushed down this way
                if (x.Officer.Id == PlayerId)
                {
                    PlayerUnit = x.Id;
                    PlayerPost = x.Post;
                    x.Hunt = -1;
                }
            Say(made, low.Main, now, "order", $"For the great capture, {low.Officer.Name} is made {C.Posts[above].Label}; {u.Officer.Name} steps down to {C.Posts[u.Post].Label}.");
            low.Officer.Write(now, $"was made {C.Posts[above].Label} for a great capture");
        }

        /// <summary>Every empty post goes to the most honoured officer of the post below (who leaves an empty post in turn);
        /// an empty lieutenant's post goes to a new officer from the ranks. The player competes like anyone.</summary>
        void Promote(Rng r, List<Unit> vacant, double now, List<OrderNews> made, double playerHonour, bool playerMarine)
        {
            int people = Islands.Sum(i => i.Population);
            var queue = new Queue<Unit>(vacant.OrderByDescending(u => PostIndex(u.Post)));
            int guard = 0;
            while (queue.Count > 0 && guard++ < 500)
            {
                var u = queue.Dequeue();
                int pi = PostIndex(u.Post);
                if (pi <= 0)
                {
                    var lp = C.Posts[u.Post];
                    if (Real && u.Crew <= 0 && Islands[u.Main].Population <= 0)
                        continue;  // (nobody left to serve)
                    var fresh = NewOfficer(r, lp.AgeMin, lp.AgeMax, lp.HonourMin * 0.6, lp.HonourMin, false);
                    u.Officer = fresh;
                    if (playerMarine && PlayerPost == "" && playerHonour >= 200 && playerHonour > fresh.Honour)
                    {
                        Give(u, playerHonour);
                        Say(made, u.Main, now, "order", "The newcomer has been made a Marine Lieutenant.");
                    }
                    if (Real)
                        u.Crew += Enlist(u.Main, Math.Max(lp.Crew / 2 - u.Crew, 0));
                    else
                        u.Crew = Math.Max(u.Crew, lp.Crew / 2);
                    continue;
                }
                string below = C.PostOrder[pi - 1];
                var best = Units.Where(x => x.Post == below && x.Officer.Status == "alive" && x.Officer.Id != PlayerId && !queue.Contains(x)).OrderByDescending(x => x.Officer.Honour).FirstOrDefault();
                if (playerMarine && PlayerPost == below && (best == null || playerHonour > best.Officer.Honour))
                {
                    var old = UnitById(PlayerUnit);
                    Give(u, playerHonour);
                    Say(made, u.Main, now, "order", $"The newcomer has been made {C.Posts[u.Post].Label} of the Marines.");
                    if (old != null && old != u)
                    {
                        old.Officer = Empty();
                        queue.Enqueue(old);
                    }
                    continue;
                }
                if (best == null)
                {
                    var p = C.Posts[u.Post];
                    if (Real && u.Crew <= 0 && people <= 0)
                        continue;
                    u.Officer = NewOfficer(r, p.AgeMin, p.AgeMax, p.HonourMin, p.HonourMax, true);
                    continue;
                }
                u.Officer = best.Officer;
                u.Officer.Write(now, $"was made {C.Posts[u.Post].Label}");
                Say(made, u.Main, now, "order", $"{best.Officer.Name} is the new {C.Posts[u.Post].Label} of the Marines.");
                var p2 = C.Posts[below];
                best.Officer = new Officer { Id = -1, Status = "dead" };  // empty until filled
                queue.Enqueue(best);
            }
        }

        // ------------------------------------------------------------------ the player's command

        static Officer Empty() => new Officer { Id = -1, Status = "dead" };  // a post nobody holds (filled next day)

        void Give(Unit u, double honour)
        {
            u.Officer = new Officer { Id = PlayerId, Name = PlayerName == "" ? "the newcomer" : PlayerName, Honour = honour, Age = 20 };
            u.Hunt = -1;
            PlayerUnit = u.Id;
            PlayerPost = u.Post;
        }

        /// <summary>The player holds `post` ("" = none): they command a unit of it; the one they had falls free.</summary>
        public void Claim(string post)
        {
            var mine = UnitById(PlayerUnit);
            if (post != "" && mine != null && mine.Post == post && mine.Officer.Id == PlayerId)
            {
                PlayerPost = post;
                return;
            }
            if (mine != null && mine.Officer.Id == PlayerId)
                mine.Officer = Empty();
            PlayerUnit = -1;
            PlayerPost = post;
            if (post == "")
                return;
            var u = Units.Where(x => x.Post == post && x.Officer.Status == "alive").OrderBy(x => x.Officer.Honour).FirstOrDefault();
            if (u != null)
                Give(u, u.Officer.Honour);
        }

        /// <summary>You captured a pirate yourself: a great one or above may win you the post above. true = it did.</summary>
        public bool PlayerCapture(string tier, double honour, double now)
        {
            var u = UnitById(PlayerUnit);
            if (u == null || C.TierOrder.IndexOf(tier) < C.TierOrder.IndexOf(C.CaptureTier))
                return false;
            string before = u.Post;
            u.Officer.Honour = honour;
            JumpPost(u, now, News, new List<Unit>());
            return PlayerPost != before;
        }

        /// <summary>Your order to your unit: hunt that crew, or (hunt -1) sail home and keep your own islands.</summary>
        public void PlayerOrder(int hunt, double now)
        {
            var u = UnitById(PlayerUnit);
            if (u == null)
                return;
            var prey = hunt >= 0 ? CrewById(hunt) : null;
            u.Hunt = prey == null ? -1 : prey.Id;
            u.HuntUntil = now + 20 * 1440.0;
            SetVoyage(u, prey == null ? u.Main : prey.Location, now);
        }

        /// <summary>Your unit sails with you: it is wherever you are.</summary>
        public void Station(int island)
        {
            var u = UnitById(PlayerUnit);
            if (u == null || island < 0 || island >= Islands.Count)
                return;
            u.Location = island;
            u.To = -1;
            u.Hunt = -1;
        }

        // ------------------------------------------------------------------ corruption, corsairs, crews' officers, rulers' wars

        /// <summary>Some officers take pirates' money. A fixed part of who they are; nobody is told.</summary>
        public bool IsCorrupt(Officer o) => o.Id > 0 && Hash01((long)Seed, o.Id, 57) < C.CorruptShare;

        /// <summary>Keeps the World Government's letters of marque filled (never to the cruel).</summary>
        void FillCorsairs(double now, List<OrderNews> made)
        {
            int free = C.CorsairSeats - Crews.Count(c => c.Corsair && !c.Gone);
            if (free <= 0)
                return;
            var picks = Crews.Where(c => !c.Gone && !c.Corsair && C.CorsairTiers.Contains(c.Tier) && c.Nature != "cruel" && c.Nature != "conqueror")
                .OrderBy(c => Hash01((long)Seed, c.Id, 61)).Take(free).ToList();
            foreach (var c in picks)
            {
                c.Corsair = true;
                if (made != null)
                    Say(made, Hq, now, "order", $"The World Government gave {c.Captain.Title} of {c.Name} a letter: they sail as corsairs now.");
            }
        }

        /// <summary>A crew's navigator, sniper, cook...: the same people every time they are asked for.</summary>
        public List<(string post, Officer who)> Officers(Crew c)
        {
            var list = new List<(string, Officer)>();
            var posts = C.PiratePosts.Where(p => p != "Captain" && p != "First Mate").ToList();
            int n = Math.Min(C.Tiers[c.Tier].Officers, posts.Count);
            for (int k = 0; k < n; k++)
            {
                var r = new Rng(Mix(Seed ^ Mix((ulong)(c.Id * 131 + k))));
                bool female = r.Float() < 0.35 && FemaleNames.Count > 0;
                list.Add((posts[k], new Officer
                {
                    Id = -(c.Id * 16 + k) - 10, Female = female, Name = Pick(r, female ? FemaleNames : FirstNames) + " " + Pick(r, LastNames),
                    Age = 18 + 30 * r.Float(), Honour = c.Captain.Honour * 0.1 / (k + 1), Nature = c.Nature,
                }));
            }
            return list;
        }

        public void StartRulerWar(Crew attacker, Crew defender, double now, List<OrderNews> made)
        {
            var prize = defender.Region.Where(i => i != defender.Home).OrderBy(i => Hash01((long)Seed, Day, i, 307)).DefaultIfEmpty(defender.Home).First();
            RulerA = attacker.Id;
            RulerB = defender.Id;
            RulerIsland = prize;
            RulerUntil = now + C.RulerWarDays * 1440.0;
            SetVoyage(attacker, prize, now);
            SetVoyage(defender, prize, now);
            Say(made, prize, now, "war", $"The sea rulers {attacker.Captain.Title} and {defender.Captain.Title} are at war over {Islands[prize].Name}.");
        }

        void RulerWars(double now, List<OrderNews> made)
        {
            if (RulerA >= 0)
            {
                var a = CrewById(RulerA);
                var b = CrewById(RulerB);
                if (a == null || b == null || a.Gone || b.Gone)
                {
                    RulerA = RulerB = -1;
                    return;
                }
                if (now < RulerUntil)
                    return;
                RulerA = RulerB = -1;
                var r = new Rng(Mix(Seed ^ Mix((ulong)Day) ^ 311UL));
                double pa = PowerOf(a), pb = PowerOf(b);
                var (w, l) = r.Float() < pa / (pa + pb) ? (a, b) : (b, a);
                w.Members = Math.Max(1, w.Members - (int)Math.Round(w.Members * Losses(r, true)));
                l.Members = Math.Max(1, l.Members - (int)Math.Round(l.Members * Losses(r, false)));
                w.Captain.Honour *= 1.0 + C.BountyGain;
                if (RulerIsland != l.Home && l.Region.Contains(RulerIsland))
                {
                    l.Region.Remove(RulerIsland);
                    if (!w.Region.Contains(RulerIsland))
                        w.Region.Add(RulerIsland);
                    Islands[RulerIsland].Control = w.Faction;
                    Seized.Add((RulerIsland, w.Faction));
                    Say(made, RulerIsland, now, "war", $"{w.Captain.Title} took {Islands[RulerIsland].Name} from {l.Captain.Title}.");
                }
                else
                    Say(made, RulerIsland, now, "war", $"{w.Captain.Title} beat {l.Captain.Title} at {Islands[RulerIsland].Name}.");
                if (r.Float() < C.OfficerDeath)
                {
                    l.Captain.Status = "dead";
                    l.Gone = true;
                    Say(made, RulerIsland, now, "war", $"The sea ruler {l.Captain.Title} fell.");
                    Succession(l, now, made);
                }
                return;
            }
            if (Hash01((long)Seed, Day, 303) >= C.RulerWarPerYear / 365.0)
                return;
            var rulers = Crews.Where(c => c.Tier == "ruler" && !c.Gone).OrderBy(c => Hash01((long)Seed, Day, c.Id, 305)).ToList();
            if (rulers.Count >= 2)
                StartRulerWar(rulers[0], rulers[1], now, made);
        }

        // ------------------------------------------------------------------ what people know

        /// <summary>Whether an island's notice board shows this crew, by the information rule (data "known").</summary>
        public bool BoardShows(Crew c, int island, double now)
        {
            if (c.Captain.Status != "alive")
                return false;
            switch (C.Tiers[c.Tier].Known)
            {
                case "local":
                    return c.Region.Contains(island);
                case "visited":
                    return c.Visited.TryGetValue(island, out var when) && now - when < C.KnownDays * 1440.0;
                case "half_boards":
                    return Hash01((long)Seed, c.Id, island, 13) < 0.5;
                default:
                    return true;
            }
        }

        /// <summary>The crews an island's board shows, most wanted first. Goes through every crew: for one crew
        /// ask BoardShows, and don't call this every frame.</summary>
        public List<Crew> KnownAt(int island, double now) =>
            Crews.Where(c => BoardShows(c, island, now)).OrderByDescending(c => c.Captain.Honour).ToList();

        /// <summary>Whether one person knows a crew: everyone knows the great and the rulers, 10% a given medium crew.</summary>
        public bool PersonKnows(long person, Crew c, int island, double now)
        {
            string k = C.Tiers[c.Tier].Known;
            if (k == "visited")
                return Hash01((long)Seed, person, c.Id, 3) < C.PersonKnowsMedium;
            if (k == "local")
                return c.Region.Contains(island);
            return true;
        }

        /// <summary>Notables (ADR-005): Marine captains and up, pirate captains of medium crews and up.</summary>
        public List<(Officer who, string what, int island)> Notables()
        {
            var list = new List<(Officer, string, int)>();
            foreach (var u in Units.Where(u => PostIndex(u.Post) >= PostIndex("captain") && u.Officer.Status == "alive"))
                list.Add((u.Officer, C.Posts[u.Post].Label + " of the Marines", u.Main));
            foreach (var c in Crews.Where(c => !c.Gone && c.Tier != "small"))
            {
                list.Add((c.Captain, $"captain of {c.Name} ({C.Tiers[c.Tier].Label})", c.Location));
                if (c.Mate != null && c.Mate.Status == "alive" && (c.Tier == "great" || c.Tier == "ruler"))
                    list.Add((c.Mate, $"first mate of {c.Name}", c.Location));
            }
            return list;
        }

        // ------------------------------------------------------------------ saving

        public string Save()
        {
            var o = new JsonObject
            {
                ["day"] = Day, ["next"] = NextId, ["player_post"] = PlayerPost, ["war"] = WarOn, ["war_until"] = WarUntil, ["war_island"] = WarIsland,
                ["player_unit"] = PlayerUnit, ["rulers"] = new JsonArray(RulerA, RulerB, RulerIsland, RulerUntil),
                ["harbour"] = SaveHarbour(),
            };
            var crews = Crews.ToArray().Select(c => new JsonObject
                {
                    ["id"] = c.Id, ["name"] = c.Name, ["tier"] = c.Tier, ["nature"] = c.Nature, ["ship"] = c.Ship, ["faction"] = c.Faction,
                    ["members"] = c.Members, ["home"] = c.Home, ["loc"] = c.Location, ["to"] = c.To, ["depart"] = c.Depart, ["arrive"] = c.Arrive,
                    ["gone"] = c.Gone, ["ready"] = c.ShipReady, ["by"] = c.CapturedBy, ["corsair"] = c.Corsair,
                    ["coins"] = c.Coins, ["shot"] = c.Shot, ["owed"] = c.Owed, ["hull"] = c.Hull, ["ashore"] = c.Ashore, ["doing"] = c.Doing, ["hold"] = new JsonArray(c.Hold.SelectMany(kv => new JsonNode[] { kv.Key, kv.Value }).ToArray()),
                    ["region"] = new JsonArray(c.Region.Select(i => (JsonNode)i).ToArray()),
                    ["visited"] = new JsonArray(c.Visited.SelectMany(kv => new JsonNode[] { kv.Key, kv.Value }).ToArray()),
                    ["captain"] = OfficerJson(c.Captain), ["mate"] = c.Mate == null ? null : OfficerJson(c.Mate),
                });
            var units = Units.ToArray().Select(u => new JsonObject
                {
                    ["id"] = u.Id, ["post"] = u.Post, ["crew"] = u.Crew, ["sup"] = u.Superior, ["hunt"] = u.Hunt, ["until"] = u.HuntUntil,
                    ["war"] = u.War, ["to"] = u.To, ["depart"] = u.Depart, ["arrive"] = u.Arrive, ["loc"] = u.Location, ["hulls"] = u.Hulls, ["shot"] = u.Shot, ["hurt"] = u.Hurt,
                    ["islands"] = new JsonArray(u.Islands.Select(i => (JsonNode)i).ToArray()), ["officer"] = OfficerJson(u.Officer),
                });
            using var mem = new System.IO.MemoryStream();
            using (var gz = new System.IO.Compression.GZipStream(mem, System.IO.Compression.CompressionLevel.Fastest))
            using (var w = new System.Text.Json.Utf8JsonWriter(gz))
            {   // one crew after the other straight into the file: all of them as one tree was so much to clear up that the game stood still
                w.WriteStartObject();
                foreach (var kv in o) { w.WritePropertyName(kv.Key); if (kv.Value == null) w.WriteNullValue(); else kv.Value.WriteTo(w); }
                foreach (var (name, rows) in new[] { ("crews", crews), ("units", units) })
                {
                    w.WriteStartArray(name);
                    foreach (var row in rows) row.WriteTo(w);
                    w.WriteEndArray();
                }
                w.WriteEndObject();
            }
            return "gz:" + Convert.ToBase64String(mem.ToArray());  // (a full world's order is megabytes of text: zipped ~6x smaller)
        }

        static string Unzip(string text)
        {
            if (!text.StartsWith("gz:"))
                return text;
            using var src = new System.IO.MemoryStream(Convert.FromBase64String(text.Substring(3)));
            using var gz = new System.IO.Compression.GZipStream(src, System.IO.Compression.CompressionMode.Decompress);
            using var rd = new System.IO.StreamReader(gz);
            return rd.ReadToEnd();
        }

        static JsonObject OfficerJson(Officer o) => new JsonObject
        {
            ["id"] = o.Id, ["name"] = o.Name, ["epithet"] = o.Epithet, ["nature"] = o.Nature, ["female"] = o.Female, ["age"] = o.Age,
            ["honour"] = o.Honour, ["status"] = o.Status, ["diary"] = new JsonArray(o.Diary.Select(d => (JsonNode)d).ToArray()),
        };

        static Officer OfficerFrom(JsonNode n) => n == null ? null : new Officer
        {
            Id = (int)n["id"].GetValue<double>(), Name = n["name"].GetValue<string>(), Epithet = n["epithet"].GetValue<string>(),
            Nature = n["nature"].GetValue<string>(), Female = n["female"].GetValue<bool>(), Age = n["age"].GetValue<double>(),
            Honour = n["honour"].GetValue<double>(), Status = n["status"].GetValue<string>(),
            Diary = n["diary"].AsArray().Select(d => d.GetValue<string>()).ToList(),
        };

        static int Int(JsonNode n) => (int)n.GetValue<double>();

        /// <summary>Loads a saved order over this one (same world). False = the text was bad: nothing changed.</summary>
        public bool Load(string text)
        {
            try
            {
                var o = JsonNode.Parse(Unzip(text));
                var crews = o["crews"].AsArray().Select(n =>
                {
                    var c = new Crew
                    {
                        Id = Int(n["id"]), Name = n["name"].GetValue<string>(), Tier = n["tier"].GetValue<string>(), Nature = n["nature"].GetValue<string>(),
                        Ship = n["ship"].GetValue<string>(), Faction = n["faction"].GetValue<string>(), Members = Int(n["members"]), Home = Int(n["home"]),
                        Location = Int(n["loc"]), To = Int(n["to"]), Depart = n["depart"].GetValue<double>(), Arrive = n["arrive"].GetValue<double>(),
                        Gone = n["gone"].GetValue<bool>(), ShipReady = n["ready"].GetValue<double>(), CapturedBy = Int(n["by"]), Corsair = n["corsair"]?.GetValue<bool>() ?? false,
                        Region = n["region"].AsArray().Select(Int).ToList(), Captain = OfficerFrom(n["captain"]), Mate = OfficerFrom(n["mate"]),
                    };
                    c.Coins = n["coins"] == null ? -1 : n["coins"].GetValue<double>(); c.Owed = n["owed"] == null ? 0 : n["owed"].GetValue<double>();
                    c.Hull = n["hull"] == null ? 1 : n["hull"].GetValue<double>(); c.Shot = n["shot"] == null ? FullShot(c.Ship) : n["shot"].GetValue<double>();
                    c.Ashore = n["ashore"] == null ? -1 : n["ashore"].GetValue<double>();
                    c.Doing = n["doing"]?.GetValue<string>() ?? "";
                    if (n["hold"] is JsonArray hold)
                        for (int i = 0; i + 1 < hold.Count; i += 2)
                            c.Hold[hold[i].GetValue<string>()] = hold[i + 1].GetValue<double>();
                    var v = n["visited"].AsArray();
                    for (int i = 0; i + 1 < v.Count; i += 2)
                        c.Visited[Int(v[i])] = v[i + 1].GetValue<double>();
                    return c;
                }).ToList();
                var units = o["units"].AsArray().Select(n => new Unit
                {
                    Id = Int(n["id"]), Post = n["post"].GetValue<string>(), Crew = Int(n["crew"]), Superior = Int(n["sup"]), Hunt = Int(n["hunt"]),
                    HuntUntil = n["until"].GetValue<double>(), War = n["war"].GetValue<bool>(), To = Int(n["to"]), Depart = n["depart"].GetValue<double>(),
                    Arrive = n["arrive"].GetValue<double>(), Location = Int(n["loc"]), Islands = n["islands"].AsArray().Select(Int).ToList(),
                    Officer = OfficerFrom(n["officer"]), Hulls = n["hulls"] == null ? Math.Max(C.Posts[n["post"].GetValue<string>()].Ships, 1) : Int(n["hulls"]), Hurt = n["hurt"] == null ? 0.0 : n["hurt"].GetValue<double>(),
                    Shot = n["shot"] == null ? FullShot(C.Posts[n["post"].GetValue<string>()].Ship) : n["shot"].GetValue<double>(),
                }).ToList();
                bool ok = crews.All(c => C.Tiers.ContainsKey(c.Tier) && C.Natures.ContainsKey(c.Nature) && (c.Ship == "" || C.Ships.ContainsKey(c.Ship))
                        && c.Home >= 0 && c.Home < Islands.Count && c.Location >= 0 && c.Location < Islands.Count && c.To < Islands.Count && c.Captain != null)
                    && units.All(u => C.Posts.ContainsKey(u.Post) && u.Islands.All(i => i >= 0 && i < Islands.Count) && u.Officer != null && u.Location >= 0 && u.Location < Islands.Count);
                if (!ok)
                    return false;
                Crews = crews;
                Units = units;
                LoadHarbour(o["harbour"]);
                foreach (var c in Crews)
                    if (c.Coins == -1 && Havens.Count > 0)
                        c.Coins = StartPurse(c);  // (a save from before crews had a purse)
                Day = (long)o["day"].GetValue<double>();
                NextId = Int(o["next"]);
                PlayerPost = o["player_post"].GetValue<string>();
                WarOn = o["war"].GetValue<bool>();
                WarUntil = o["war_until"].GetValue<double>();
                WarIsland = Int(o["war_island"]);
                PlayerUnit = o["player_unit"] == null ? -1 : Int(o["player_unit"]);
                if (o["rulers"] is JsonArray w && w.Count == 4)
                {
                    RulerA = Int(w[0]);
                    RulerB = Int(w[1]);
                    RulerIsland = Math.Clamp(Int(w[2]), -1, Islands.Count - 1);
                    RulerUntil = w[3].GetValue<double>();
                }
                if (PlayerPost != "" && UnitById(PlayerUnit) == null)
                    Claim(PlayerPost);  // a save from before the player commanded a unit
                return true;
            }
            catch (Exception)
            {
                return false;
            }
        }
    }
}
