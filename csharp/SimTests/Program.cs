// Fast tests of the pure C# simulation (no Godot): dotnet run --project csharp/SimTests
// Exit code 0 = all pass. Phase 1.7. The golden numbers come from the old GDScript Ledger (same scenario,
// 2026-11-30), so the C# rules can't drift from what the game was tuned with.

using System;
using System.Collections.Generic;
using System.Linq;
using Sim;

static partial class Program
{
    static int _failed;

    static int Main()
    {
        if (Environment.GetEnvironmentVariable("ONLY") == "people") { Clothes(); Hair(); People(); return _failed > 0 ? 1 : 0; }
        if (Environment.GetEnvironmentVariable("ONLY") == "new") { FlatBeach(); OddKeys(); return 0; }
        if (Environment.GetEnvironmentVariable("ONLY") == "feet") { Holds(); Hills(); FootSlip(); OddKeys(); return _failed > 0 ? 1 : 0; }
        if (Environment.GetEnvironmentVariable("ONLY") == "harbour") { Harbours(); return 0; }
        if (Environment.GetEnvironmentVariable("ONLY") == "economy") { Economy(); return _failed > 0 ? 1 : 0; }
        if (Environment.GetEnvironmentVariable("ONLY") == "met") { MetPeople(); PopulationAtScale(); Tiers(); StreetSpots(); LedgerRows(); Notables(); LivingRules(); return _failed > 0 ? 1 : 0; }
        MetPeople();
        LedgerGolden();
        LedgerRules();
        RngIsStable();
        GodotRngMatchesEngine();
        CapitalizeMatchesEngine();
        PackedBytes();
        LivingRules();
        FactionRules();
        WordTravels();
        PopulationAtScale();
        Tiers();
        StreetSpots();
        LedgerRows();
        Notables();
        Markets();
        Voyages();
        Routes();
        SeaRoutes();
        WorldOrder();
        Ripples();
        Beach(); FlatBeach(); OddKeys(); FootSlip(); Hills(); Holds();
        Clothes(); Hair(); People();
        Harbours(); Economy();
        Leap(); Crouch();
        Console.WriteLine(_failed == 0 ? "RESULT: PASS" : $"RESULT: FAIL ({_failed})");
        return _failed == 0 ? 0 : 1;
    }

    static List<Region> Three() => new List<Region>
    {
        // (wealth x50 since the money rescale: the golden numbers below must then be the same, wealth x50)
        new Region { Id = "a", Name = "Ash", Population = 200, FoodRate = 1.3, Food = 4000, Wealth = 1500, Mood = 0.9 },
        new Region { Id = "b", Name = "Bel", Population = 150, FoodRate = 0.5, Food = 0, Wealth = 500, Mood = 0.3 },
        new Region { Id = "c", Name = "Cor", Population = 80, FoodRate = 1.0, Food = 900, Wealth = 3000, Mood = 0.6 },
    };

    static void LedgerGolden()
    {
        var regions = Three();
        double coins = regions.Sum(r => r.Purse), rich = regions[2].Wealth;
        for (int k = 0; k < 40; k++)
            Ledger.Step(regions, 0.5, 480.0 + k * 720.0);
        var (a, b, c) = (regions[0], regions[1], regions[2]);
        Check(Math.Abs(regions.Sum(r => r.Purse + r.Estate) - coins) < 0.01, "ledger: three weeks of births, trade and people moving: not a coin more or less");
        Check(Ledger.Stock(b) > 2.0 && b.Mood > 0.3 && b.News.Any(n => n.Kind == "trade_a" || n.Kind == "trade_c"), $"ledger: the hungry island is fed by trade ({Ledger.Stock(b):F1} days of food)");
        Check(b.Purse < 75000, $"ledger: ...and pays for it ({b.Purse:F0} of 75000 coins left)");
        var poor = Three(); poor[1].Wealth = 0; poor[1].Food = 0; for (int k = 0; k < 20; k++) Ledger.Step(poor, 0.5, 480.0 + k * 720.0);
        Check(Ledger.Stock(poor[1]) < 1.0 && poor[1].Population < 150, "ledger: no coins, no food: without anybody's relief it starves and people leave");
        Check(a.Population >= 200 && c.Population >= 75, $"ledger: the others live on ({a.Population}, {c.Population} people)");
    }

    static void LedgerRules()
    {
        var regions = Three();
        double before = Ledger.Price(regions[1]);
        Check(before == Ledger.BasePrice * 4.0, $"no food at all: a meal costs 4x ({before})");
        Check(Ledger.Price(regions[0]) < Ledger.BasePrice, "plenty: food is cheap");
        Ledger.Step(regions, 1.0, 0.0);
        Check(regions[1].News.Any(n => n.Kind == "trade_a"), "the rich island ships food to the hungry one");
        Check(regions[1].News.Any(n => n.Text.Contains("Ash")) && Ledger.TalkLine(regions[1], 10.0) != "", "and people talk about it");
        Check(Ledger.RumorFromElsewhere(regions, "c", 10.0).StartsWith("They say:"), "traders elsewhere hear of it");
        var empty = new Region { Id = "e", Name = "E", Population = 0, Food = 0 };
        Check(Ledger.Price(empty) == Ledger.BasePrice && Ledger.Stock(empty) == 0.0, "an empty island doesn't divide by zero");
    }

    static void RngIsStable()
    {
        var x = new Rng(42);
        var y = new Rng(42);
        bool same = true;
        for (int i = 0; i < 1000; i++)
            same &= x.Next() == y.Next();
        var z = new Rng(43);
        Check(same && new Rng(42).Next() != z.Next(), "same seed = same numbers; another seed = others");
        var r = new Rng(7);
        bool inRange = Enumerable.Range(0, 10000).Select(_ => r.Float()).All(f => f >= 0.0 && f < 1.0);
        Check(inRange, "Float() stays in 0..1");
    }

    // Numbers printed by Godot 4.6.3 itself (RandomNumberGenerator, seed 12345), 2026-11-30.
    static void GodotRngMatchesEngine()
    {
        var r = new GodotRng(12345);
        var got = new List<string>();
        for (int i = 0; i < 4; i++) got.Add(r.Next().ToString());
        for (int i = 0; i < 4; i++) got.Add(((double)r.Randf()).ToString("F12", System.Globalization.CultureInfo.InvariantCulture));
        for (int i = 0; i < 4; i++) got.Add(((double)r.RandfRange(0.3f, 0.9f)).ToString("F12", System.Globalization.CultureInfo.InvariantCulture));
        for (int i = 0; i < 6; i++) got.Add(r.RandiRange(3, 9).ToString());
        for (int i = 0; i < 4; i++) got.Add(r.RandiRange(-5, 5).ToString());
        for (int i = 0; i < 2; i++) got.Add(r.RandiRange(0, 0).ToString());
        const string engine = "1321476956 17539747 3348728241 2863338820 0.023081934080 0.742241680622 0.873262226582 0.977104842663 "
            + "0.683135867119 0.742774546146 0.892343819141 0.749082922935 6 5 6 9 5 7 -4 1 2 1 0 0";
        Check(string.Join(" ", got) == engine, "GodotRng gives exactly Godot's numbers\n   got    " + string.Join(" ", got) + "\n   engine " + engine);
    }

    // Printed by Godot 4.6.3's String.capitalize(), 2026-11-30.
    static void CapitalizeMatchesEngine()
    {
        var cases = new (string, string)[] { ("the Iron Gulls", "The Iron Gulls"), ("the black Sharks", "The Black Sharks"), ("World Navy", "World Navy"),
            ("Kingdom of Modrathu", "Kingdom Of Modrathu"), ("kingdom_0", "Kingdom 0"), ("the Red-Eye Crew", "The Red Eye Crew"),
            ("O'Malley's  crew", "O'malley's Crew"), ("McRaven Hook", "Mc Raven Hook"), ("the ABC gang", "The Abc Gang"), ("pirates_1", "Pirates 1"), ("the Sea's Teeth", "The Sea's Teeth") };
        var wrong = cases.Where(c => GdString.Capitalize(c.Item1) != c.Item2).Select(c => $"{c.Item1} -> {GdString.Capitalize(c.Item1)} (want {c.Item2})").ToList();
        Check(wrong.Count == 0, "capitalize() like Godot's " + string.Join("; ", wrong));
    }

    static Person P(string id, string role = "fisher", double coins = 10, string island = "I")
    {
        var p = new Person { Id = id, RealName = id.ToUpper(), Role = role, Coins = coins, Island = island, Doing = "eat" };
        p.Traits["kindness"] = 0.5;
        return p;
    }

    // The old GDScript Living matched this C# exactly for 279 people x 300 steps (2026-11-30); these pin its rules.
    /// <summary>Godot's own bytes (var_to_bytes, written by the engine 2026-12-25), read back; and ours, read back.</summary>
    static void PackedBytes()
    {
        var r = new PackedReader(Convert.FromHexString("1c0000000b00000002000000f9ffffff0200010000f2052a01000000030001009a9999999999b93f03000000000020420100000001000000000000000400000006000000416e6120c3a900001b0000000200000004000000010000006100000002000000010000000400000001000000620000001c00000002000000020000000200000003000000000060401c0001001b000000010000001b0000000300000004000000050000006576656e7400000004000000040000006368617404000000060000007765696768740000030000000000204015000000070000006d696e75746573000300000000402144050000000000803f000000400400000003000000656e6400"));
        bool ok = r.Array() == 11 && r.Int() == -7 && r.Int() == 5000000000 && r.Num() == 0.1 && r.Num() == 40.0 && r.Num() == 1.0 && r.IsNull;
        r.Skip();
        ok = ok && r.Str() == "Ana \u00e9" && r.Dict() == 2 && r.Str() == "a" && r.Num() == 1.0 && r.Str() == "b" && r.Array() == 2 && r.Num() == 2.0 && r.Num() == 3.5;
        ok = ok && r.Array() == 1 && r.Dict() == 3 && r.Str() == "event" && r.Str() == "chat" && r.Str() == "weight" && r.Num() == 2.5 && r.Str() == "minutes" && r.Num() == 645.0;  // (a typed array, a StringName key)
        r.Skip();
        Check(ok && r.Str() == "end", "bytes: what Godot packs reads back exactly");
        var back = new PackedReader(new PackedWriter(8).Array(6).Num(1.0 / 3.0).Int(long.MinValue).Str("d\u00eda").Str("").Dict(1).Str("x").Bool(true).Null().Done());
        Check(back.Array() == 6 && back.Num() == 1.0 / 3.0 && back.Int() == long.MinValue && back.Str() == "d\u00eda" && back.Str() == "" && back.Dict() == 1 && back.Str() == "x" && back.Num() == 1.0 && back.IsNull, "bytes: ...and so does what we pack");
    }

    static void LivingRules()
    {
        var rng = new GodotRng(1);
        var broke = P("ana", coins: 0);
        var friend = P("bo", coins: 2500);
        friend.Memory.Remember("helped_me", "ana", 30);
        var trader = P("vera", "trader", 2500);
        Living.Step(new List<Person> { broke, friend, trader }, 720, 0.1, rng, new Dictionary<string, Region>(), null);
        Check(broke.Debts.Get("bo") == 150.0 && friend.Coins == 2200.0 && trader.Coins == 2650.0, $"broke: a friend lends the meal money (lent 150 + own meal 150: {friend.Coins}); the trader is paid for 2 meals, cooks their own ({trader.Coins})");
        var greedy = P("cy", coins: 2500);
        greedy.Traits["greed"] = 0.9;
        greedy.Memory.Remember("helped_me", "dee", 30);
        var dee = P("dee", coins: 0);
        Living.Step(new List<Person> { dee, greedy }, 720, 0.1, rng, new Dictionary<string, Region>(), null);
        Check(dee.LifeLog.Any(e => e.Text.Contains("went hungry")), "a greedy friend won't lend: they go hungry");
        var liar = P("eve", coins: 5000);
        liar.Traits["honesty"] = 0.1;
        liar.Debts.Set("bo", 250);
        liar.Doing = "idle";
        Living.Step(new List<Person> { liar, friend }, 800, 0.1, rng, new Dictionary<string, Region>(), null);
        Check(liar.Debts.Has("bo") && liar.Coins == 5000, "a liar never pays a debt back, money or not");
        var mum = P("mum");
        var kid = P("kid");
        kid.Family.Add("mum");
        kid.Memory.Remember("beat_me_up", "player", -20);
        Living.Step(new List<Person> { kid, mum }, 2000, 0.1, rng, new Dictionary<string, Region>(), null);
        Check(mum.Memory.HasAbout("hurt_my_family", "player"), "over dinner, family hear you beat one of them up");
        var region = new Region { Id = "i", Name = "I", Population = 10, Food = 100, Wealth = 2000 };
        var fisher = P("fi");
        fisher.Doing = "work";
        fisher.Produces = "fish";
        Living.Step(new List<Person> { fisher }, 900, 5.0, rng, new Dictionary<string, Region> { ["I"] = region }, null);
        var thief = P("tom", coins: 50);
        thief.Traits["honesty"] = 0.1; thief.Traits["greed"] = 0.9;
        var rich = P("lou", coins: 1000);
        int stolen = 0, caught = 0;
        for (int day = 0; day < 120; day++)
        {
            double had = rich.Coins, sum = rich.Coins + thief.Coins;
            var met = Living.Meet(thief, rich, day * 1440.0 + 600.0, rng, null);
            if (met.Any(e => e.Key == "kind" && (string)e.Value == "theft")) { if (rich.Coins < had) stolen++; else caught++; }
            if (Math.Abs(rich.Coins + thief.Coins - sum) > 0.001) { stolen = -1000; break; }
        }
        Check(stolen > 0 && caught > 0 && rich.Memory.HasAbout("robbed_me", "tom"), $"law 6: a thief has a hand in a purse now and then ({stolen} times, felt {caught} times), and not a coin is lost");
        int honest = 0;
        for (int day = 0; day < 120; day++) if (Living.Meet(rich, thief, day * 1440.0 + 600.0, rng, null).Any(e => (string)e.Value == "theft")) honest++;
        Check(honest == 0, "an honest person never does");
        Check(region.Food == 110.0 && fisher.Coins > 100 && Math.Abs(fisher.Coins + region.Purse - 20010.0) < 0.01, "with no trader a fisher sells at the market: the island's stores fill up");
    }

    static void FactionRules()
    {
        var cfg = new FactionConfig { Tax = 0.0005, TaxMood = 0.01, Recruit = 0.00004, Upkeep = 1.0, RecruitCost = 250, RaidChance = 0, HuntChance = 0, AnnexChance = 0, RebelRecruit = 0.004 };
        var gov = new Faction { Id = "government", Kind = "government", Name = "Gov", Strength = 100, Wealth = 500000, Home = "cap" };
        var navy = new Faction { Id = "navy", Kind = "navy", Name = "Navy", Strength = 100, Wealth = 50000, Home = "cap" };
        var rebels = new Faction { Id = "rebels", Kind = "rebels", Name = "the Dawn Movement", Strength = 10, Wealth = 5000, Home = "" };
        var cap = new Region { Id = "cap", Name = "Cap", Population = 5000, Wealth = 2000, Mood = 0.6, Food = 50000, Control = "government" };
        var poor = new Region { Id = "poor", Name = "Poor", Population = 4000, Wealth = 250, Mood = 0.1, Food = 100, Control = "independent", Unrest = true };
        var list = new List<Faction> { gov, navy, rebels };
        Factions.Step(list, new List<Region> { cap, poor }, 1.0, 0, new GodotRng(5), cfg);
        double govBefore = 500000 + 5000 * 2000 * 0.0005;  // + the tax
        Check(cap.Wealth < 2000 && gov.Strength > 100, "the government taxes its island and recruits");
        Check(gov.Wealth < govBefore && navy.Strength > 100, "...and pays for its navy, which recruits with it");
        Check(poor.Control == "rebels" && poor.News.Any(n => n.Kind == "revolt"), "an island in unrest with no garrison falls to the rebels");
    }

    static void WordTravels()
    {
        var islands = new List<IslandPoint> { new IslandPoint { Name = "Here", X = 0, Z = 0 }, new IslandPoint { Name = "Near", X = 4000, Z = 0 }, new IslandPoint { Name = "Far", X = 12000, Z = 0 } };
        var crime = new Deed { Faction = "navy", Rep = -15, Bounty = 75000, Island = "Here", X = 0, Z = 0, Minutes = 1000 };
        var settled = new Known();
        var deeds = new List<Deed> { crime };
        var now = Word.KnownAll(settled, deeds, islands, 1000, 4.0);
        Check(now["Here"].Bounty["navy"] == 75000 && !now["Near"].Bounty.ContainsKey("navy"), "a crime is known at once where it happened, not yet elsewhere");
        var dayLater = Word.KnownAll(settled, deeds, islands, 1000 + 1440, 4.0);
        Check(dayLater["Near"].Bounty.ContainsKey("navy") && !dayLater["Far"].Bounty.ContainsKey("navy"), "a day later the island 4 km away has heard (ships, 4 km a day); 12 km away hasn't");
        var left = Word.Settle(settled, deeds, islands, 1000 + 3 * 1440, 4.0);
        Check(left.Count == 0 && settled.Bounty["navy"] == 75000, "once every island has heard, the deed folds into what everyone knows");
        var joined = new Deed { Joined = "pirates_0", Island = "Here", Minutes = 0 };
        var k = Word.KnownAll(new Known(), new List<Deed> { joined }, islands, 0, 4.0);
        Check(k["Here"].Members.Contains("pirates_0") && !k["Far"].Members.Contains("pirates_0"), "joining a crew: they know here, the far island doesn't (yet)");
        var regions = new List<Region> { new Region { Id = "x", Name = "X", Population = 10, Food = 100 }, new Region { Id = "y", Name = "Y", Population = 10, Food = 100 } };
        regions[0].News.Add(new News { Minutes = 1000, Kind = "raid", Text = "Pirates raided X." });
        var delays = new Dictionary<string, double> { ["x"] = 1440 };
        Check(Ledger.RumorFromElsewhere(regions, "y", 1500, delays) == "" && Ledger.RumorFromElsewhere(regions, "y", 2500, delays).Contains("raided"),
            "a trader only hears news from another island once a ship could have brought it");
    }

    // C3 "done when": 20,000+ simulated people with no frame hitch (their tick runs on its own thread).
    static void PopulationAtScale()
    {
        var spec = new PopulationSpec
        {
            FirstNames = new[] { "Ana", "Bo", "Cy", "Dee" }, LastNames = new[] { "Hook", "Reef" }, Models = new[] { "m" }, Colors = new[] { "#fff" },
            TraitNames = new[] { "bravery", "aggression", "kindness", "curiosity", "greed", "honesty", "loyalty", "pride" },
        };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 250.0, 1000 }, Produces = "fish" };
        spec.Roles["farmer"] = new RoleSpec { Coins = new[] { 250.0, 1250 }, Produces = "crops" };
        spec.Roles["trader"] = new RoleSpec { Coins = new[] { 2000.0, 4500 }, Wage = 250 };
        spec.Roles["thug"] = new RoleSpec { Coins = new[] { 1000.0, 3000 } };
        for (int i = 0; i < 6; i++)
        {
            var isl = new IslandSpec { Name = $"Isle{i}", Count = 3400, Roles = new[] { "fisher", "farmer", "trader", "thug", "fisher", "farmer" } };
            isl.Settlements.Add(new Settlement { Island = isl.Name, X = i * 3000, Z = 0, Radius = 60, Height = 5 });
            isl.Settlements.Add(new Settlement { Island = isl.Name, X = i * 3000 + 400, Z = 300, Radius = 30, Height = 20 });
            spec.Islands.Add(isl);
        }
        var pop = Population.Generate(7, spec);
        Check(pop.People.Count == 20400 && pop.People.Select(p => p.Id).Distinct().Count() == 20400, $"20,400 people, every one their own ({pop.People.Count})");
        Check(Population.Generate(7, spec).People[123].RealName == pop.People[123].RealName, "same seed = the same people");
        spec.FemaleNames = new[] { "Zed", "Yu" };  // bodies named Female_* get these; the rest keep FirstNames
        spec.Models = new[] { "x/Male_A.gltf", "x/Female_A.gltf" };
        var mixed = Population.Generate(7, spec).People;
        Check(mixed.Any(p => p.Model.Contains("Female")) && mixed.Any(p => !p.Model.Contains("Female"))
            && mixed.All(p => p.Model.Contains("Female") == (p.RealName.StartsWith("Zed ") || p.RealName.StartsWith("Yu "))), "a person's first name follows the sex of their body");
        spec.Models = new[] { "m" };
        spec.FemaleNames = null;
        var regions = new Dictionary<string, Region>();
        for (int i = 0; i < 6; i++)
            regions[$"Isle{i}"] = new Region { Id = $"r{i}", Name = $"Isle{i}", Population = 3400, Food = 3400 * 12, Wealth = 2000 };
        var rng = new GodotRng(1);
        pop.Step(480, 1.0 / 6.0, rng, regions, null, new List<Person>());  // warm up (the first tick: everyone)
        var watch = System.Diagnostics.Stopwatch.StartNew();
        double worst = 0;
        int ticks = 0;
        long events = 0;
        for (double m = 1440 + 360; m < 1440 * 2 + 360; m += 10)  // a whole day, every 10 game minutes
        {
            var t0 = watch.Elapsed.TotalMilliseconds;
            events += pop.Step(m, 1.0 / 6.0, rng, regions, null, new List<Person>()).Count;
            worst = Math.Max(worst, watch.Elapsed.TotalMilliseconds - t0);
            ticks++;
        }
        double avg = watch.Elapsed.TotalMilliseconds / ticks;
        // It runs on its own thread every 10 s (Population.StartStep): no frame waits for it, so the budget is "well
        // inside its 10 s", not one frame. (A first try at 2 ms on the game thread needed data-oriented arrays: later.)
        // (Measured on the 2017 dev Mac: 5.6 ms cool, 23-29 ms hot. The budget is the real need: done long before the
        // next tick, 10 s later, so 100 ms = 1% of its window.)
        Check(avg < 100.0, $"a background tick for 20,400 people takes {avg:F2} ms on average (worst {worst:F1} ms, the noon rush); budget < 100 ms of every 10 s");
        Check(events > 1000 && pop.People.Count(p => p.Coins <= 0) < pop.People.Count / 2, $"and they really live: {events} events in a day, most can still afford food");
        pop.Step(1440 * 3 + 600, 3.0, rng, regions, null, new List<Person>());  // 10:00, after a jump: everyone's up
        var spread = pop.Nearby(30, 0, 60, 10, 6.0).Select(Population.Where).ToList();
        double Closest(int n) => spread.Take(n).SelectMany((a, i) => spread.Take(i).Select(b => Math.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Z - b.Z) * (a.Z - b.Z)))).DefaultIfEmpty(99.0).Min();
        Check(spread.Count >= 3 && Closest(2) >= 6.0 && Closest(spread.Count) >= 2.0, $"...or spread out along the streets: the first 6 m apart, nobody closer than 2 m ({spread.Count}, closest {Closest(spread.Count):0.0} m)");
        Check(pop.Nearby(30, 0, 60, 10).Count == 10 && pop.Nearby(-5000, -5000, 60, 10).Count == 0, "the bodies' search finds the awake people near a spot, nobody in the empty sea");
    }

    // Town plans (2026-12-04): a town with street spots puts everyone's home and work within 1 m of one (never inside a house).
    static void StreetSpots()
    {
        var spec = new PopulationSpec { FirstNames = new[] { "Ana" }, LastNames = new[] { "Hook" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed" }, FamilyChance = 0.0 };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 500.0, 500 } };
        var isl = new IslandSpec { Name = "Ash", Count = 200, Roles = new[] { "fisher" } };
        var st = new Settlement { Island = "Ash", X = 0, Z = 0, Radius = 80, Height = 5 };
        st.Spots.Add((10, 0));
        st.Spots.Add((-30, 40));
        isl.Settlements.Add(st);
        spec.Islands.Add(isl);
        var pop = Population.Generate(3, spec);
        bool near((double, double) at) => st.Spots.Any(s => Math.Sqrt((s.X - at.Item1) * (s.X - at.Item1) + (s.Z - at.Item2) * (s.Z - at.Item2)) <= 1.01);
        Check(pop.People.All(p => near((p.HomeX, p.HomeZ)) && near((p.WorkX, p.WorkZ))) && pop.People.Select(p => p.HomeX).Distinct().Count() > 20,
            "with street spots, homes and work spots sit within 1 m of a street spot (and still spread out)");
    }

    // Two-way Ledger link (2026-12-04): the rows follow the Ledger's head counts (moves, births, deaths); a save replays them.
    static void LedgerRows()
    {
        PopulationSpec Spec()
        {
            var spec = new PopulationSpec { FirstNames = new[] { "Ana", "Bo" }, LastNames = new[] { "Hook" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed", "pride" }, FamilyChance = 0.3 };
            spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 500.0, 500 } };
            spec.Roles["trader"] = new RoleSpec { Coins = new[] { 3000.0, 3000 } };
            foreach (var (name, x) in new[] { ("Ash", 0.0), ("Elm", 5000.0) })
            {
                var isl = new IslandSpec { Name = name, Count = 1000, Roles = new[] { "fisher", "fisher", "fisher", "trader" } };
                isl.Settlements.Add(new Settlement { Island = name, X = x, Z = 0, Radius = 80, Height = 5 });
                spec.Islands.Add(isl);
            }
            return spec;
        }
        var a = Population.Generate(9, Spec());
        var b = Population.Generate(9, Spec());
        Check(a.People.Select(p => p.RealName + p.Role + p.HomeX + p.Trait("greed", -1)).SequenceEqual(b.People.Select(p => p.RealName + p.Role + p.HomeX + p.Trait("greed", -1))),
            "islands made side by side on all cores: the same seed still gives the same people");
        double purse = a.Islands.Sum(i => i.Purse), all = a.AllCoins();
        var (moved, born, died) = a.Follow(new List<(string, string, int)> { ("Ash", "Elm", 50) }, new Dictionary<string, int> { ["Ash"] = 900, ["Elm"] = 1120 }, 600);
        var ash = a.Islands.First(i => i.Name == "Ash");
        var elm = a.Islands.First(i => i.Name == "Elm");
        Check(moved == 50 && ash.All.Count == 900 && elm.All.Count == 1120 && died == 50 && born == 70,
            $"the rows follow the Ledger: 50 families' rows move island, then births and deaths match its counts (moved {moved}, born {born}, died {died}; Ash {ash.All.Count}, Elm {elm.All.Count})");
        Check(a.Moved.Keys.All(r => a.People[r].Island == "Elm" || a.Dead.Contains(r)) && a.Moved.Keys.All(r => Math.Abs(a.People[r].HomeX - 5000) < 100 || a.Dead.Contains(r)),
            "...the movers live on Elm now (home in its town)");
        Check(a.Dead.All(r => a.People[r].Island == "" && !a.People[r].Known) && a.People.Skip(a.StartCount).All(p => p.Coins == 0 && !p.Known) && Math.Abs(a.AllCoins() - all) < 0.01,
            "...the dead's rows are empty, newcomers start with nothing, and not a coin is lost over it");
        b.Replay(a.BornOn, a.Moved, a.Dead);
        Check(b.People.Count == a.People.Count && b.People.Select(p => p.Island + p.RealName + p.HomeX).SequenceEqual(a.People.Select(p => p.Island + p.RealName + p.HomeX)),
            "a save replays the births, moves and deaths on the seed's people: the same rows, the same places");
        var t = new TraitSet();
        t["pride"] = 0.37;
        t["greed"] = 0.9;
        Check(t.TryGetValue("greed", out var g) && g == 0.9 && t.Select(kv => kv.Key).SequenceEqual(new[] { "pride", "greed" }) && !t.TryGetValue("honesty", out _),
            "traits in a small array: same values, the order they were set in, missing ones missing");
    }

    // ADR-003: strangers are crowd numbers, known people are themselves, the least important are cleared.
    static void Tiers()
    {
        var spec = new PopulationSpec { FirstNames = new[] { "Ana", "Bo" }, LastNames = new[] { "Hook" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed" }, FamilyChance = 0.5 };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 500.0, 500 }, Produces = "fish" };
        spec.Roles["trader"] = new RoleSpec { Coins = new[] { 3000.0, 3000 }, Wage = 250 };
        var isl = new IslandSpec { Name = "Ash", Count = 2000, Roles = new[] { "fisher", "fisher", "fisher", "fisher", "fisher", "fisher", "fisher", "trader" } };
        isl.Settlements.Add(new Settlement { Island = "Ash", X = 0, Z = 0, Radius = 80, Height = 5 });
        spec.Islands.Add(isl);
        var pop = Population.Generate(5, spec);
        var ash = pop.Islands[0];
        Check(ash.Known.Count > 0 && ash.Known.Count < 2000 / 3 && ash.Known.All(p => p.Role == "trader" || p.Family.Any(f => pop.People[int.Parse(f.Substring(3))].Role == "trader")),
            $"at the start only traders and their households are themselves ({ash.Known.Count} of 2000): the rest are the crowd");
        var region = new Region { Id = "a", Name = "Ash", Population = 2000, Food = 24000, Wealth = 2000 };
        var regions = new Dictionary<string, Region> { ["Ash"] = region };
        var rng = new GodotRng(4);
        double purse0 = ash.Purse, shop0 = ash.Traders.Sum(t => t.Coins);
        var events = new List<LivingEvent>();
        for (double m = 360; m < 360 + 1440; m += 10)
            events.AddRange(pop.Step(m, 1.0 / 6.0, rng, regions, null, new List<Person>()));
        var meal = events.FirstOrDefault(e => e.Kind == "crowd_meal");
        Check(meal != null && Convert.ToInt32(meal.First(kv => kv.Key == "fed").Value) > ash.Strangers / 2 && ash.Traders.Sum(t => t.Coins) > shop0,
            "the crowd works, eats its noon meal from the island's shops, and the shopkeepers get paid");
        Check(Math.Abs(ash.Purse - purse0) > 1.0, $"the crowd's purse moves with the day ({purse0:F0} -> {ash.Purse:F0})");
        var told = ash.All.First(p => !p.Known);
        pop.Preview(told);
        var again = told.LifeLog.Select(e => e.Text).ToList();
        pop.Preview(told);
        Check(told.LifeLog.Any(e => e.Text.StartsWith("worked as a")) && told.LifeLog.Any(e => e.Text.Contains("meal") || e.Text.Contains("hungry") || e.Text.Contains("borrowed"))
            && told.LifeLog.Select(e => e.Text).SequenceEqual(again), $"a stranger's diary is told from the crowd's days, the same each time (\"{told.LifeLog.Last().Text}\")");
        // A stranger gets a body: their share of the purse; they leave without knowing you: back into the crowd.
        var s1 = ash.All.First(p => !p.Known);
        double before = ash.Purse;
        pop.Materialize(s1);
        Check(s1.Out && Math.Abs(ash.Purse + s1.Coins - before) < 1e-6 && s1.Coins > 0, $"a stranger near you gets a body and the crowd's average purse ({s1.Coins:F0})");
        pop.Release(s1);
        Check(!s1.Known && !s1.Out && Math.Abs(ash.Purse - before) < 1e-6, "walk away without dealing with them: they fold back into the crowd, nothing kept");
        // ...but deal with them and they're themselves from now on, household too.
        var s2 = ash.All.First(p => !p.Known && p.Family.Count > 0);
        pop.Materialize(s2);
        s2.Memory.Remember("helped_me", "player", 30.0);
        s2.Coins = 4321;
        pop.Release(s2);
        var kin = pop.People[int.Parse(s2.Family[0].Substring(3))];
        Check(s2.Known && s2.Coins == 4321 && kin.Known && ash.Known.Contains(s2), "deal with someone and they're known for good, with their purse, and their household too");
        // Cache clearing: over the cap, the least important fold back; the ones who matter stay.
        var met = ash.All.Where(p => !p.Known).Take(40).ToList();
        foreach (var p in met)
        {
            pop.Materialize(p);
            p.Memory.Remember("answered_a_question", "player", 1.0);
            pop.Release(p);
        }
        pop.KnownCap = 25;  // (traders and their households don't count): 40 small talks + you helped one + their household
        string name = met[0].RealName;
        pop.Step(360 + 1440 + 10, 1.0 / 6.0, rng, regions, null, new List<Person>());
        Check(s2.Known && kin.Known && met.Count(p => !p.Known) >= 15 && met[0].RealName == name && met.Where(p => !p.Known).All(p => p.Memory.Entries.Count == 0),
            $"over the cap, the least important are cleared ({met.Count(p => !p.Known)} of 40 small talks), the one you helped stays; the cleared keep their name and face");
    }

    // ADR-003 level 3: notables want something from you, and come after you once word of you reaches them.
    static void Notables()
    {
        var spec = new PopulationSpec { FirstNames = new[] { "Oren", "Mira" }, LastNames = new[] { "Salt" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "bravery", "aggression", "pride", "greed" }, FamilyChance = 0 };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 500.0, 500 }, Produces = "fish" };
        spec.Roles["trader"] = new RoleSpec { Coins = new[] { 3000.0, 3000 }, Wage = 250 };
        foreach (var (name, x) in new[] { ("Ash", 0.0), ("Bel", 4000.0) })
        {
            var isl = new IslandSpec { Name = name, Count = 200, Roles = new[] { "fisher", "fisher", "fisher", "trader" } };
            isl.Settlements.Add(new Settlement { Island = name, X = x, Z = 0, Radius = 60, Height = 5 });
            spec.Islands.Add(isl);
        }
        var pop = Population.Generate(11, spec);
        var ash = pop.Islands.First(i => i.Name == "Ash");
        Person Met(Func<Person, bool> ok, string ev, double w)
        {
            var p = ash.All.First(x => !x.Known && ok(x));
            pop.Materialize(p);
            p.Memory.Remember(ev, "player", w);
            pop.Release(p);
            return p;
        }
        var brute = Met(p => p.Trait("bravery", 0.5) + p.Trait("aggression", 0.5) + p.Trait("pride", 0.5) >= 1.6, "beat_me_up", -45);
        var timid = Met(p => p.Trait("bravery", 0.5) + p.Trait("aggression", 0.5) + p.Trait("pride", 0.5) < 1.1, "beat_me_up", -45);
        var saved = Met(p => true, "helped_me", 40);
        var small = Met(p => true, "answered_a_question", 2);
        var regions = new Dictionary<string, Region> { ["Ash"] = new Region { Id = "a", Name = "Ash", Population = 200, Food = 2400 }, ["Bel"] = new Region { Id = "b", Name = "Bel", Population = 200, Food = 2400 } };
        var rng = new GodotRng(3);
        pop.PlayerSeen("Bel", 400);
        pop.Step(400, 1.0 / 6.0, rng, regions, null, new List<Person>());
        Check(brute.Notable && brute.Goal == "revenge" && saved.Goal == "repay" && timid.Notable && timid.Goal == "" && !small.Notable,
            $"who matters becomes a notable with a goal: the brave one you beat wants revenge, the one you saved wants to repay you, the timid one keeps away, small talk isn't enough ({brute.Goal}/{saved.Goal}/{timid.Goal})");
        Check(brute.Island == "Ash", "...but nobody sails before word of where you are has had time to travel");
        pop.Step(400 + 1440 + 10, 1.0 / 6.0, rng, regions, null, new List<Person>());  // 4 km away: word takes a day...
        Check(brute.TravelTo == "Bel" && brute.Island == "Ash" && timid.TravelTo == "" && pop.News.Any(n => n.Island == "Ash" && n.Text.Contains(brute.RealName) && n.Text.Contains("set sail") && n.Text.Contains("not to talk")),
            "word of where you are reaches them at ship speed (a day for 4 km): they set sail, and their island talks about it (the timid one stays home)");
        pop.Step(400 + 2880 + 20, 1.0 / 6.0, rng, regions, null, new List<Person>());  // ...and so does the voyage
        var bel = pop.Islands.First(i => i.Name == "Bel");
        Check(brute.Island == "Bel" && saved.Island == "Bel" && bel.Known.Contains(brute) && Math.Abs(brute.HomeX - 4000) < 60 && pop.News.Any(n => n.Island == "Bel" && n.Text.Contains("came in from Ash"))
            && brute.LifeLog.Any(e => e.Text.StartsWith("set sail from Ash")), "the voyage takes as long again: they land where you were seen, and it's news there too");
        // Make peace and revenge turns to thanks: goals follow what they remember now.
        brute.Memory.Remember("saved_my_life", "player", 120.0);
        pop.Step(400 + 4320 + 30, 1.0 / 6.0, rng, regions, null, new List<Person>());
        Check(brute.Goal == "repay", $"make peace (save their life) and the one who wanted revenge wants to thank you now ({brute.Goal})");
    }

    // C4 "done when": prices and jobs visibly react to a famine, a raid, or you buying out a market.
    static void Markets()
    {
        Market.Spec = new MarketSpec { SwitchChancePerDay = 1.0, SwitchBetterBy = 1.4 };
        Market.Spec.Goods.Add(new GoodSpec { Id = "timber", Name = "Timber", MadeBy = "woodcutter", BasePrice = 80, MadePerWorker = 6, UsedPerPerson = 0.15, KeepDays = 15 });
        Market.Spec.Goods.Add(new GoodSpec { Id = "iron", Name = "Iron", MadeBy = "miner", BasePrice = 300, MadePerWorker = 2, UsedPerPerson = 0.03, KeepDays = 20 });
        Market.Spec.BiomeBonus["volcanic"] = new Dictionary<string, double> { ["iron"] = 2.5 };
        var forest = new Region { Id = "f", Name = "Forest", Population = 1000, Food = 12000, Wealth = 2000, Biome = "temperate" };
        var fire = new Region { Id = "v", Name = "Fire", Population = 1000, Food = 12000, Wealth = 2000, Biome = "volcanic" };
        var shares = new Dictionary<string, Dictionary<string, double>>
        {
            ["Forest"] = new Dictionary<string, double> { ["woodcutter"] = 0.10, ["miner"] = 0.0 },
            ["Fire"] = new Dictionary<string, double> { ["woodcutter"] = 0.0, ["miner"] = 0.05 },
        };
        var regions = new List<Region> { forest, fire };
        Market.SetUp(forest);
        Market.SetUp(fire);
        Check(Market.Price("timber", forest) == 80 && Market.Price("iron", fire) == 300, "a new market: normal stock, base prices");
        var shipped = new List<Shipment>();
        for (int d = 0; d < 20; d++)
            shipped.AddRange(Market.Step(regions, shares, 1.0, d * 1440.0));
        Check(Market.Price("timber", forest) < 80 && Market.Price("iron", fire) < 300 * 0.7, $"what an island makes gets cheap there (timber {Market.Price("timber", forest):F0} in the forest, iron {Market.Price("iron", fire):F0} on the volcano)");
        Check(shipped.Any(s => s.Good == "timber" && s.From == "f" && s.To == "v") && shipped.Any(s => s.Good == "iron" && s.From == "v"), "ships carry the spare to the island that pays more");
        Check(fire.News.Any(n => n.Text.Contains("brought timber")), "...and it's news there");
        double before = Market.Price("iron", forest);
        forest.Market["iron"] *= 0.3;  // you buy out the smithy
        Check(Market.Price("iron", forest) > before * 2.5, $"buy out a market and its price shoots up ({before:F0} -> {Market.Price("iron", forest):F0})");
        double t0 = Market.Price("timber", fire);
        Market.Plunder(fire, 0.5);
        Check(Market.Price("timber", fire) > t0 * 1.5, "a raid carries off goods: prices jump");
        // Jobs react: when iron pays far better than fish here, fishers take up mining.
        var spec = new PopulationSpec { FirstNames = new[] { "A" }, LastNames = new[] { "B" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed" } };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 500.0, 500 }, Produces = "fish" };
        spec.Roles["miner"] = new RoleSpec { Coins = new[] { 500.0, 500 }, Produces = "iron" };
        spec.Roles["trader"] = new RoleSpec { Coins = new[] { 5000.0, 5000 }, Wage = 250 };
        var isl = new IslandSpec { Name = "Forest", Count = 300, Roles = new[] { "fisher", "fisher", "fisher", "trader" } };
        isl.Settlements.Add(new Settlement { Island = "Forest", X = 0, Z = 0, Radius = 50, Height = 5 });
        spec.Islands.Add(isl);
        var pop = Population.Generate(3, spec);
        forest.Market["iron"] = 0.5;  // no iron at all: it pays a fortune
        var byName = new Dictionary<string, Region> { ["Forest"] = forest };
        var rng = new GodotRng(9);
        for (double m = 360; m < 360 + 3 * 1440; m += 10)
            pop.Step(m, 1.0 / 6.0, rng, byName, null, new List<Person>());
        int miners = pop.People.Count(p => p.Role == "miner");
        Check(miners > 30 && pop.People.Any(p => p.LifeLog.Any(e => e.Text.Contains("took up work as a miner"))), $"jobs react: with iron dear, {miners} fishers took up mining in 3 days (and say so)");
        Check(pop.Shares["Forest"].TryGetValue("miner", out var sh) && sh > 0.1, "...which the market will feel (miners are now a share of the island)");
    }

    // ADR-001: shipments are voyages: goods are in exactly one place (seller, ship, hold, buyer).
    static void Voyages()
    {
        var a = new Region { Id = "a", Name = "Ash", Population = 1000, Food = 12000, Wealth = 2000, Biome = "temperate" };
        var b = new Region { Id = "b", Name = "Bel", Population = 1000, Food = 12000, Wealth = 2000, Biome = "volcanic" };
        Market.SetUp(a);
        Market.SetUp(b);
        a.Market["timber"] = 20000;  // plenty here
        b.Market["timber"] = 10;  // none there
        var ports = new Dictionary<string, Port> { ["a"] = new Port { X = 0, Z = 0, Radius = 500 }, ["b"] = new Port { X = 5000, Z = 0, Radius = 500 } };
        var transit = new List<Shipment>();
        var none = new Dictionary<string, Dictionary<string, double>>();
        double total0 = a.Market["timber"] + b.Market["timber"];
        Market.Step(new List<Region> { a, b }, none, 1.0 / 144.0, 0, transit, ports);
        var ship = transit.FirstOrDefault(s => s.Good == "timber");
        double use = 1.0 / 144.0 * 2000 * 0.15;  // what both islands used up in that step
        Check(ship != null && ship.Arrive > 400 && Math.Abs(a.Market["timber"] + b.Market["timber"] + ship.Amount - total0 + use) < 0.01,
            $"a voyage takes time ({ship?.Arrive:F0} game minutes for ~4 km); the goods are aboard, not yet there");
        var (x, z) = Market.Where(ship, ship.Arrive / 2);
        Check(x > 1000 && x < 4000 && Math.Abs(z) < 1, $"halfway through the voyage the ship is halfway across ({x:F0}, {z:F0})");
        double before = b.Market["timber"];
        Market.Step(new List<Region> { a, b }, none, 1.0 / 144.0, ship.Arrive + 1, transit, ports);
        Check(b.Market["timber"] >= before + ship.Amount - use * 0.5 - 0.01 && b.News.Any(n => n.Text.Contains("brought timber")), $"it arrives: the goods land ({before:F0} -> {b.Market["timber"]:F0}), and it's news there");
        // A robbed ship never arrives: the island stays short and hears it's lost when it's overdue.
        Market.Step(new List<Region> { a, b }, none, 1.0 / 144.0, 2000, transit, ports);
        b.Market["timber"] = 10;
        var next = transit.FirstOrDefault(s => s.Good == "timber" && !s.Robbed) ?? new Shipment();
        if (next.Id == null)
        {
            Market.Step(new List<Region> { a, b }, none, 1.0 / 144.0, 2010, transit, ports);
            next = transit.First(s => s.Good == "timber");
        }
        next.Robbed = true;
        double stockB = b.Market["timber"];
        Market.Step(new List<Region> { a, b }, none, 1.0 / 144.0, next.Arrive + 1, transit, ports);
        Check(b.Market["timber"] <= stockB + 1 && b.News.Any(n => n.Text.Contains("never came")) && !transit.Contains(next),
            "a robbed ship never arrives: the price there stays high, and they hear it's lost when it's overdue");
    }

    // ADR-005: pirates, the Marines, posts, bounties, battles (data/order.json, the game's own file).
    static Order MakeOrder(int islands, int perIsland, ulong seed = 7)
    {
        string dir = AppContext.BaseDirectory;
        while (!System.IO.File.Exists(System.IO.Path.Combine(dir, "data", "order.json")))
            dir = System.IO.Path.GetDirectoryName(dir);
        var cfg = OrderConfig.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(dir, "data", "order.json")));
        var isl = new List<OrderIsland>();
        var r = new Rng(seed);
        for (int i = 0; i < islands; i++)
        {
            double a = i * 2.4, d = 2000 + 500 * i;
            isl.Add(new OrderIsland { Id = $"i{i}", Name = $"Isle{i}", X = Math.Cos(a) * d, Z = Math.Sin(a) * d, Radius = 600, Population = perIsland,
                Kingdom = i % 5 == 1, Control = i == 3 || i == 4 ? "pirates_0" : "" });
        }
        var rulers = new List<(string, int, string, string)> { ("pirates_0", 3, "the Iron Tide", "Old Bram"), ("pirates_1", 9, "the Red Gulls", "") };
        return Order.Create(seed, isl, rulers, cfg, new List<string> { "Ana", "Rui", "Tom" }, new List<string> { "Mia", "Eva" }, new List<string> { "Silva", "Hart", "Moss" }, 0, 600);
    }

    static void WorldOrder()
    {
        var o = MakeOrder(30, 4000);
        int people = 30 * 4000;
        foreach (var (tier, share) in new[] { ("small", 0.15), ("medium", 0.075), ("great", 0.02) })
        {
            var list = o.Crews.Where(c => c.Tier == tier).ToList();
            double members = list.Sum(c => c.Members);
            var t = o.C.Tiers[tier];
            Check(Math.Abs(members / people - share) < 0.01 && list.All(c => c.Members >= t.CrewMin && c.Members <= t.CrewMax)
                && list.All(c => c.Captain.Honour >= t.BountyMin && c.Captain.Honour <= t.BountyMax),
                $"{tier} pirates: {members / people:P1} of all people (want {share:P1}) in {list.Count} crews of {t.CrewMin}-{t.CrewMax}, bounties in range");
        }
        Check(o.Crews.Count(c => c.Tier == "ruler") == 2 && o.Crews.First(c => c.Faction == "pirates_0").Captain.Name == "Old Bram"
            && o.Crews.First(c => c.Faction == "pirates_0").Region.OrderBy(i => i).SequenceEqual(new[] { 3, 4 }),
            "the pirate factions are the sea rulers: their leader, their islands");
        Check(o.Crews.Where(c => c.Tier == "small").All(c => c.Region.Count is 1 or 2), "small crews keep to 1-2 islands");
        int vas = o.Units.Count(u => u.Post == "vice_admiral"), adms = o.Units.Count(u => u.Post == "admiral");
        var caps = o.Units.Where(u => u.Post == "captain").ToList();
        Check(vas == 10 && adms == 3 && o.Units.Count(u => u.Post == "commander") == 1, $"10 vice-admirals keep 3 islands each, 3 admirals (4 each), 1 commander (got {vas}, {adms})");
        bool capsOk = o.Units.Where(u => u.Post == "vice_admiral").All(v => o.Units.Count(c => c.Superior == v.Id) is >= 2 and <= 4) && caps.All(c => c.Islands.Count == 1);
        bool ltsOk = caps.All(c => o.Units.Count(l => l.Superior == c.Id) is >= 4 and <= 6);
        Check(capsOk && ltsOk && Enumerable.Range(0, 30).All(i => caps.Any(c => c.Islands.Contains(i))),
            "each vice-admiral commands 2-4 captains, each captain one island and 4-6 lieutenants, every island has a captain");
        Check(o.Units.Where(u => u.Post == "lieutenant").All(u => u.Crew == 20) && Math.Abs(o.PowerOf(o.Units.First(u => u.Post == "lieutenant")) - 20) < 0.01
            && o.Units.First(u => u.Post == "admiral").Crew == 1500, "a lieutenant's 20 soldiers = 20 points; an admiral's fleet has 1500");
        var full = new Crew { Tier = "small", Members = 8, Captain = new Officer { Honour = Math.Sqrt(1e6 * 1e7) } };
        double p = o.PowerOf(full);
        Check(p > 17 && p < 23, $"a full small crew is ~20 points ({p:F1})");
        // daily modes follow the posts' time split
        var lt = o.Units.First(u => u.Post == "lieutenant" && !o.Islands[u.Main].Kingdom);
        var ltk = o.Units.FirstOrDefault(u => u.Post == "lieutenant" && o.Islands[u.Main].Kingdom);
        var cap = caps[0];
        var va = o.Units.First(u => u.Post == "vice_admiral");
        double Share(Unit u, string mode) => Enumerable.Range(0, 4000).Count(d => o.ModeOf(u, d) == mode) / 4000.0;
        Check(Math.Abs(Share(lt, "patrol") - 0.8) < 0.03 && Math.Abs(Share(lt, "land") - 0.15) < 0.03 && Math.Abs(Share(lt, "base") - 0.05) < 0.02,
            $"a lieutenant: 80% patrol, 15% land, 5% base ({Share(lt, "patrol"):P0}/{Share(lt, "land"):P0}/{Share(lt, "base"):P0})");
        Check(ltk != null && Math.Abs(Share(ltk, "land") - 0.8) < 0.03 && Math.Abs(Share(ltk, "patrol") - 0.15) < 0.03, "on a kingdom's island sea and land swap");
        Check(Math.Abs(Share(cap, "base") - 0.5) < 0.03 && Math.Abs(Share(cap, "patrol") - 0.4) < 0.03 && Math.Abs(Share(cap, "fortress") - 0.1) < 0.02
            && Math.Abs(Share(va, "fortress") - 0.9) < 0.02 && Share(o.Units.First(u => u.Post == "admiral"), "hq") == 1.0,
            "a captain: half at base, 40% patrol, 10% fortress; a vice-admiral 90% at the fortress; an admiral always at HQ");
        // the most honoured of the post below takes an empty post
        var dead = caps[0];
        var below = o.Units.Where(u => u.Post == "lieutenant").OrderByDescending(u => u.Officer.Honour).First();
        string heir = below.Officer.Name;
        dead.Officer.Status = "dead";
        var made = new List<OrderNews>();
        typeof(Order).GetMethod("Promote", System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance)
            .Invoke(o, new object[] { new Rng(1), new List<Unit> { dead }, 1000.0, made, 0.0, false });
        Check(dead.Officer.Name == heir && below.Officer.Status == "alive" && o.Units.All(u => u.Officer.Status == "alive"),
            $"a captain dies: the most honoured lieutenant ({heir}) takes the post, a new officer fills theirs, no post stays empty");
        // a great capture lets a captain take a vice-admiral's post from the least honoured one
        var hero = caps[1];
        var weakest = o.Units.Where(u => u.Post == "vice_admiral").OrderBy(u => u.Officer.Honour).First();
        string heroName = hero.Officer.Name, weakName = weakest.Officer.Name;
        hero.Officer.Honour = weakest.Officer.Honour * 0.9;
        var great = o.Crews.First(c => c.Tier == "great");
        great.Location = hero.Location;
        for (int k = 0; k < 50 && !great.Gone; k++)  // keep fighting until they win and capture (power decides each fight)
        {
            great.Members = 2;
            hero.Crew = 40;
            hero.Hunt = great.Id;
            o.Fight(new Rng((ulong)k + 5), hero, great, 2000, made, new List<Unit>());
        }
        Check(great.Gone && great.Captain.Status == "captured" && weakest.Officer.Name == heroName && hero.Officer.Name == weakName,
            "a captain who captures a great pirate takes the least honoured vice-admiral's post; that one steps down");
        // a crew whose bounty passes its tier rises
        var riser = o.Crews.First(c => c.Tier == "small" && !c.Gone);
        riser.Captain.Honour = 1.2e7;
        o.Advance(o.Day * 1440.0 + 1440.0 * 2, 99, 0, false);
        Check(riser.Gone || riser.Tier == "medium", $"a small crew worth more than 10M becomes a medium crew ({riser.Tier})");
        // a year goes by: people die, posts are filled, crews come and go, news is made
        int before = o.Crews.Count;
        var sw = System.Diagnostics.Stopwatch.StartNew();
        double now = o.Day * 1440.0;
        int news = 0;
        for (int d = 1; d <= 365; d++)
            news += o.Advance(now + d * 1440.0, (ulong)d * 31, 0, false).Count;
        sw.Stop();
        double smallShare = o.Crews.Where(c => c.Tier == "small").Sum(c => c.Members) / (double)people;
        Check(o.Units.All(u => u.Officer.Status == "alive") && news > 20 && smallShare > 0.12 && smallShare < 0.2,
            $"a year later every post is filled, {news} pieces of news, small pirates still ~15% ({smallShare:P1}); {sw.ElapsedMilliseconds} ms");
        Check(o.Crews.Count(c => c.Tier == "ruler") >= 1, "the sea rulers are still there (or an heir took a seat)");
        var fallen = o.Crews.First(c => c.Tier == "ruler" && !c.Gone);
        fallen.Gone = true;  // as when you beat them, or an admiral takes them
        o.Advance((o.Day + 1) * 1440.0, 99, 0, false);
        Check(o.Crews.Any(c => c != fallen && c.Tier == "ruler" && !c.Gone && c.Faction == fallen.Faction), "a fallen sea ruler's seat goes to a great pirate, however they fell");
        // what each notice board knows
        var local = o.Crews.First(c => c.Tier == "small" && !c.Gone && c.Region.Count == 1);
        int far = Enumerable.Range(0, 30).First(i => !local.Region.Contains(i));
        var greats = o.Crews.Where(c => c.Tier == "great" && !c.Gone).ToList();
        double shown = greats.Count(c => o.KnownAt(5, now).Contains(c)) / (double)Math.Max(greats.Count, 1);
        Check(o.KnownAt(local.Home, now).Contains(local) && !o.KnownAt(far, now).Contains(local) && shown > 0.25 && shown < 0.75
            && o.Crews.Where(c => c.Tier == "ruler" && !c.Gone).All(c => o.KnownAt(far, now).Contains(c)),
            $"boards: a small crew only on its own island, about half of the great pirates on each board ({shown:P0}), sea rulers on all");
        int notables = o.Notables().Count;
        Check(notables >= o.Units.Count(u => u.Post != "lieutenant") + o.Crews.Count(c => c.Tier != "small"), $"{notables} notables: Marine captains and up, pirate captains of medium crews and up");
        // saving
        string saved = o.Save();
        var copy = MakeOrder(30, 4000);
        Check(copy.Load(saved) && copy.Save() == saved && !copy.Load("{\"crews\": 5}"), $"the order saves and loads exactly ({saved.Length / 1024} KB); a bad file changes nothing");
        OrderExtras();
    }

    // ADR-005, the second half: corsairs, corruption, crews' officers, sea rulers' wars, the player's own unit.
    static void OrderExtras()
    {
        var o = MakeOrder(30, 4000);
        double now = o.Day * 1440.0;
        double fresh = o.Units.Count(u => o.IsCorrupt(u.Officer)) / (double)o.Units.Count;
        var corsairs = o.Crews.Where(c => c.Corsair).ToList();
        Check(corsairs.Count == o.C.CorsairSeats && corsairs.All(c => o.C.CorsairTiers.Contains(c.Tier) && c.Nature != "cruel" && c.Nature != "conqueror"),
            $"{corsairs.Count} crews hold the World Government's letter, none cruel");
        for (int d = 1; d <= 60; d++)
            o.Advance(now + d * 1440.0, (ulong)d * 17, 0, false);
        now += 60 * 1440.0;
        Check(o.Crews.Count(c => c.Corsair && !c.Gone) == o.C.CorsairSeats, "an empty seat is filled again");
        double share = o.Units.Count(u => o.IsCorrupt(u.Officer)) / (double)o.Units.Count;
        Check(fresh > 0.05 && fresh < 0.16 && share < 0.3, $"some officers take pirates' money ({fresh:P0} at first, {share:P0} after 60 days: they dodge fights), fixed by who they are");
        var crew = o.Crews.First(c => c.Tier == "great" && !c.Gone);
        var a = o.Officers(crew);
        var b = o.Officers(crew);
        Check(a.Count == 4 && a[0].post == "Navigator" && a.Select(x => x.who.Name).SequenceEqual(b.Select(x => x.who.Name))
            && o.Officers(o.Crews.First(c => c.Tier == "ruler" && !c.Gone)).Count == 7, "a crew's navigator, sniper, cook... are always the same people (4 great, 7 ruler)");
        // two sea rulers fight over an island
        var rulers = o.Crews.Where(c => c.Tier == "ruler" && !c.Gone).ToList();
        if (rulers.Count >= 2)
        {
            var made = new List<OrderNews>();
            o.RulerA = -1;
            var loser = rulers[1].Region.Count > 1 ? rulers[1] : rulers[0];
            var winner = loser == rulers[1] ? rulers[0] : rulers[1];
            loser.Members = 1;
            winner.Members = 5000;
            winner.Captain.Honour = 5e9;
            o.StartRulerWar(winner, loser, now, made);
            int prize = o.RulerIsland;
            for (int d = 1; d <= 8; d++)
                o.Advance(now + d * 1440.0, (ulong)d, 0, false);
            now += 8 * 1440.0;
            Check(o.RulerA < 0 && o.Seized.Any(s => s.island == prize && s.faction == winner.Faction) && o.Islands[prize].Control == winner.Faction
                && winner.Region.Contains(prize) && !loser.Region.Contains(prize), "the stronger ruler takes the island they fought over");
        }
        else
            Check(false, "two sea rulers to fight");
        // the player's own unit
        o.PlayerName = "Marta";
        o.Claim("captain");
        var mine = o.UnitById(o.PlayerUnit);
        Check(mine != null && mine.Post == "captain" && mine.Officer.Name == "Marta", "a player captain commands a captain's unit");
        for (int d = 1; d <= 200; d++)
            o.Advance(now + d * 1440.0, (ulong)d * 7, 500, true);
        now += 200 * 1440.0;
        mine = o.UnitById(o.PlayerUnit);
        Check(mine != null && mine.Officer.Id == Order.PlayerId && mine.Officer.Status == "alive" && o.Units.Count(u => u.Officer.Id == Order.PlayerId) == 1,
            "200 days on it is still theirs (or a higher one): never two, never taken by age");
        var prey = o.Crews.First(c => c.Tier == "small" && !c.Gone);
        o.PlayerOrder(prey.Id, now);
        Check(mine.Hunt == prey.Id, "your order sends it hunting that crew");
        string saved = o.Save();
        var copy = MakeOrder(30, 4000);
        Check(copy.Load(saved) && copy.PlayerUnit == mine.Id && copy.Crews.Count(c => c.Corsair) == o.Crews.Count(c => c.Corsair) && copy.Save() == saved,
            "your unit, the corsairs and the wars are saved");
        CaptureJumps();
        int was = mine.Id;
        o.Claim("");
        o.Advance(now + 1440.0, 3, 0, false);
        Check(o.PlayerUnit < 0 && o.UnitById(was).Officer.Status == "alive" && o.UnitById(was).Officer.Id != Order.PlayerId, "leave, and another officer takes the post");
    }

    // A great capture moves the player up, an NPC's great capture can move them down, and their unit's own wins count little.
    static void CaptureJumps()
    {
        var o = MakeOrder(30, 4000);
        o.PlayerName = "Marta";
        o.Claim("captain");
        var mine = o.UnitById(o.PlayerUnit);
        var weakest = o.Units.Where(u => u.Post == "vice_admiral").OrderBy(u => u.Officer.Honour).First();
        double honour = weakest.Officer.Honour * 0.9;
        Check(!o.PlayerCapture("medium", honour, 1000) && o.PlayerPost == "captain", "a medium pirate wins you no post");
        Check(!o.PlayerCapture("great", weakest.Officer.Honour * 0.4, 1000) && o.PlayerPost == "captain", "nor a great one while the holder has over twice your honour");
        string weakName = weakest.Officer.Name;
        Check(o.PlayerCapture("great", honour, 1000) && o.PlayerPost == "vice_admiral" && o.PlayerUnit == weakest.Id && weakest.Officer.Id == Order.PlayerId
            && mine.Officer.Name == weakName, "your great capture takes the least honoured vice-admiral's post; they take yours");
        // now an NPC captain captures a great pirate while you are the least honoured vice-admiral
        var hero = o.Units.First(u => u.Post == "captain");
        weakest.Officer.Honour = 1;
        hero.Officer.Honour = 5000;
        var great = o.Crews.First(c => c.Tier == "great" && !c.Gone);
        great.Location = hero.Location;
        for (int k = 0; k < 50 && !great.Gone; k++)
        {
            great.Members = 2;
            hero.Crew = 40;
            hero.Hunt = great.Id;
            o.Fight(new Rng((ulong)k + 5), hero, great, 2000, new List<OrderNews>(), new List<Unit>());
        }
        Check(great.Gone && o.PlayerPost == "captain" && o.PlayerUnit == hero.Id && hero.Officer.Id == Order.PlayerId && weakest.Officer.Id != Order.PlayerId,
            "another officer's great capture pushes you down to their post");
        // your unit wins without you
        var small = o.Crews.First(c => c.Tier == "small" && !c.Gone);
        small.Location = hero.Location;
        o.Earned.Clear();
        double had = hero.Officer.Honour;
        for (int k = 0; k < 50 && o.Earned.Count == 0; k++)
        {
            hero.Crew = 40;
            o.Fight(new Rng((ulong)k + 5), hero, small, 3000, new List<OrderNews>(), new List<Unit>());
        }
        double want = Math.Clamp(o.PowerOf(small) / 10.0, 1.0, 60.0) * o.C.UnitOnlyShare;
        Check(o.Earned.Count == 1 && o.Earned[0].honour <= 60 * o.C.UnitOnlyShare && Near(hero.Officer.Honour - had, o.Earned[0].honour),
            $"your unit's own win is worth little to you ({(o.Earned.Count > 0 ? o.Earned[0].honour : 0):F1}, about {want:F1})");
    }

    static bool Near(double x, double want) => Math.Abs(x - want) < 1e-6;

    static void Check(bool ok, string what)
    {
        Console.WriteLine((ok ? "PASS  " : "FAIL  ") + what);
        if (!ok)
            _failed++;
    }

    // Walking routes (csharp/Sim/Pathing.cs, ported from src/sim/pathing.gd): round a wall, never through it.
    static void Routes()
    {
        Func<Pathing.P, bool> wall = p => Math.Abs(p.Y + 6.0) < 1.4 && Math.Abs(p.X) < 12.4;  // 24 m wall at z = -6
        var route = Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0, -12), wall);
        bool crosses = false;
        var at = new Pathing.P(0, 0);
        foreach (var w in route) { if (!Pathing.LineClear(at, w, wall)) crosses = true; at = w; }
        Check(route.Count >= 2 && !crosses && Math.Abs(route[^1].Y + 12.0) < 0.01, $"a route goes round the wall's end, every leg clear ({route.Count} legs)");
        Check(string.Join(" ", route.Select(p => $"{p.X:0.0},{p.Y:0.0}")) == "-13.2,-3.6 -13.2,-8.4 0.0,-12.0",
            "golden route: " + string.Join(" ", route.Select(p => $"{p.X:0.0},{p.Y:0.0}")));
        Check(Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0, 30), wall).Count == 1, "open ground: one straight leg");
        Check(Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0.5f, 0), wall).Count == 0, "already there: nothing to walk");
        // the walkability store: known ground is read, not asked again; forgotten and old ground is
        var grid = new WalkGrid(); int asked = 0;
        Func<Pathing.P, bool> ask = p => { asked++; bool w = wall(p); int x = (int)Math.Round(p.X / Pathing.Cell), y = (int)Math.Round(p.Y / Pathing.Cell); if (p.X == (float)(x * Pathing.Cell) && p.Y == (float)(y * Pathing.Cell)) grid.Set(x, y, w ? WalkGrid.Solid : WalkGrid.Free, 5); return w; };
        var one = Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0, -12), grid.Over(ask, 5)); int first = asked; var two = Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0, -12), grid.Over(ask, 6));
        Check(one.Select(p => (p.X, p.Y)).SequenceEqual(route.Select(p => (p.X, p.Y))) && two.Select(p => (p.X, p.Y)).SequenceEqual(one.Select(p => (p.X, p.Y))), "a route over the store is the same route");
        Check(first > 50 && asked == first, $"the second search asks nothing ({first}, then {asked - first})");
        grid.Forget(0, -6, 3); Pathing.Find(new Pathing.P(0, 0), new Pathing.P(0, -12), grid.Over(ask, 7)); Check(asked > first, "forgotten ground is asked again");
        Check(grid.Get(-30, -30, 5) == WalkGrid.Unknown && grid.Get(0, 0, 5 + WalkGrid.MaxAge * 2.1) == WalkGrid.Unknown, "unknown ground is unknown, old answers expire");
        grid.Set(-28, -55, WalkGrid.Solid, 5); Check(grid.Get(-28, -55, 5) == WalkGrid.Solid && grid.Get(-27, -55, 5) == WalkGrid.Unknown, "negative cells keep their own place");
        Check(Pathing.Find(new Pathing.P(0.55f, 0.55f), new Pathing.P(-0.55f, -0.55f), p => Math.Abs(p.X) < 0.2 && Math.Abs(p.Y) < 0.2).Count == 1, "start and goal in one cell with something between: no crash");
    }

    // Sea routes (csharp/Sim/SeaRoute.cs, ported 2026-12-25): round an island, tacking upwind, quick, the same on every thread.
    static void SeaRoutes()
    {
        const int size = 200;
        var land = new byte[size * size];
        for (int y = 0; y < size; y++)
            for (int x = 0; x < size; x++)
                if ((x - 100) * (x - 100) + (y - 100) * (y - 100) < 400) land[y * size + x] = 1;  // an island 6.4 km in radius in the middle
        var sea = new SeaRoute(land, size, 320.0, 32000.0, new[] { 0.0, 60, 100, 135, 150, 180 }, new[] { 0.75, 0.9, 1.0, 0.6, 0.0, 0.0 }, 45000);
        SeaRoute.V a = new SeaRoute.V(-20000, 0), b = new SeaRoute.V(20000, 0);
        var calm = new SeaRoute.Weather();
        var way = sea.Plan(a, b, calm);
        bool dry = true;
        for (int i = 1; i < way.Count; i++) dry &= sea.Clear(way[i - 1], way[i]);
        Check(way.Count >= 3 && dry && way[0].Same(a) && way[^1].Same(b), $"a sea route goes round the island ({way.Count} points)");
        var up = new SeaRoute.Weather { Wind = new SeaRoute.V(-1, 0) };
        var tack = sea.Plan(a, b, up);
        Check(tack.Count > 3 && sea.Timing(tack, up)[^1] > sea.Timing(way, calm)[^1], $"into the wind it tacks and takes longer ({tack.Count} points)");
        var all = new List<SeaRoute.V>[16];
        System.Threading.Tasks.Parallel.For(0, 16, i => all[i] = sea.Plan(a, b, up));
        Check(all.All(r => r.SequenceEqual(tack)), "planned on 16 threads at once: the same route");
    }

    // The simulated water near the player (csharp/Sim/Ripples.cs): rings spread at the ripple speed, the shore
    // reflects them, nothing leaks through dry land or between a fall's lip and its pool, and they die away.
    static RippleField Pond(Func<int, int, float> level)
    {
        var f = new RippleField(128, 0.5f);
        f.Recenter(0, 0);
        foreach (var (wx, wz, i) in f.Wanted(1 << 20))
            f.SetCell(i, level(wx, wz), 8f, 0f, 0f);
        return f;
    }

    /// <summary>A leap bends legs as legs bend (2026-12-26: knees folded to 167 degrees just after take-off).</summary>
    static void Leap()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin"))); int B(string n) => Array.IndexOf(d.Bones, n);
        var joints = d.Sexes[0].Joints; float hip = joints[B("thigh_l")].Y - joints[B("foot_l")].Y;
        foreach (var (name, run) in new[] { ("from standing", 0f), ("on the run", 5f), ("at a sprint", 9f) })
        {
            var b = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true }; float y = 0f, vy = 0f, worst = 0f, wrong = 0f, off = 0f; bool air = false;
            float Bend(string calf) { var q = b.Local[B(calf)]; return 2f * MathF.Atan2(q.X, q.W) * 57.3f; }
            for (int f = 0; f < 170; f++)
            {
                if (f == 90) { vy = 7f; air = true; } if (air) { vy -= 19.6f / 60f; y += vy / 60f; if (y <= 0f && vy < 0f) { y = 0f; vy = 0f; air = false; } }
                b.Velocity = new System.Numerics.Vector3(0f, vy, run); b.At = new System.Numerics.Vector3(0f, y, 0f); b.Afloat = air; if (air) b.Hold("jump_air"); else b.Free(); b.Step(1f / 60f); if (!air) continue;
                foreach (var c in new[] { "calf_l", "calf_r" }) { float k = Bend(c); worst = MathF.Max(worst, k); wrong = MathF.Min(wrong, k); if (f == 92 && run == 0f) off = MathF.Max(off, k); }
            }
            Check(worst < 118f && wrong > -8f && off < 40f, $"leap: {name} the knees bend to {worst:F0} deg at most and never the wrong way ({wrong:F0}){(run == 0f ? $"; pushing off they are nearly straight ({off:F0})" : "")}");
        }
    }

    /// <summary>Who crouches is seen crouching, standing and creeping, whatever they hold (2026-12-27: "I keep stood up but it says I'm crouched").</summary>
    static void Crouch()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin"))); int B(string n) => Array.IndexOf(d.Bones, n);
        foreach (bool female in new[] { false, true }) foreach (string rest in new[] { "", "fists", "blade", "gun" })
        {
            var joints = d.Sexes[female ? 1 : 0].Joints; float hip = joints[B("thigh_l")].Y - joints[B("foot_l")].Y; var said = new List<string>(); float worst = 0f, up = 0f;
            foreach (float v in new[] { 0f, 0.4f, 1.0f, 1.6f, 2.1f, 3.7f })
            {
                float Low(bool low)
                {
                    var b = new Body(lib, female, d.Bones, d.Parents, joints, hip, 3) { Fine = true, Rest = rest, Gait = low ? "crouch_walk" : "" }; float sum = 0f; int n = 0;
                    for (int f = 0; f < 200; f++) { b.Velocity = new System.Numerics.Vector3(0f, 0f, v); b.Free(); b.Step(1f / 60f); if (f >= 80) { sum += b.Hips.Y; n++; } }
                    return sum / n;
                }
                float share = Low(true) / Low(false); worst = MathF.Max(worst, share); said.Add($"{v:0.0}:{share:0.00}");
            }
            Check(worst < 0.82f, $"crouch: {(female ? "a woman" : "a man")} ({(rest == "" ? "empty hands" : rest)}) stays low at every pace, hips against standing: {string.Join(" ", said)}");
        }
    }

    /// <summary>ADR-009: ships, people, goods and coins come from somewhere and can run out. A world of the game's own data
    /// lives a year by itself; then its boats, its timber and at last its people are taken away.</summary>
    static void Harbours()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "data/goods.json"))) dir = System.IO.Path.GetDirectoryName(dir);
        var goods = System.Text.Json.Nodes.JsonNode.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(dir, "data/goods.json"))); var old = Market.Spec; Market.Spec = new MarketSpec();
        foreach (var kv in goods["goods"].AsObject()) { var g = kv.Value; double D(string k) => g[k].GetValue<double>(); Market.Spec.Goods.Add(new GoodSpec { Id = kv.Key, Name = g["name"].GetValue<string>(), MadeBy = g["made_by"].GetValue<string>(), BasePrice = D("base_price"), MadePerWorker = D("made_per_worker"), UsedPerPerson = D("used_per_person"), KeepDays = D("keep_days") }); }
        const int N = 30; bool loud = Environment.GetEnvironmentVariable("LOUD") != null;
        (Order o, List<Region> regions, List<Shipment> sea, Dictionary<string, Dictionary<string, double>> shares, Dictionary<string, Port> ports) World()
        {
            var o = MakeOrder(N, 9000); var regions = new List<Region>(); var shares = new Dictionary<string, Dictionary<string, double>>(); var ports = new Dictionary<string, Port>(); var r = new Rng(5);
            for (int i = 0; i < N; i++)
            {
                var isl = o.Islands[i]; isl.Id = "gen_" + i; long pop = i % 5 == 0 ? 60 : i % 3 == 0 ? 24000 : 7000; regions.Add(new Region { Id = isl.Id, Name = isl.Name, Population = pop, Room = pop * 1.3, FoodRate = r.Range(1.0, 1.4), Food = pop * 12, Wealth = r.Range(1000, 3000), Mood = 0.65, Control = isl.Control }); Market.SetUp(regions[i]);
                bool wood = i % 2 == 0; shares[isl.Name] = new Dictionary<string, double> { ["woodcutter"] = wood ? 0.06 : 0.016, ["miner"] = wood ? 0.008 : 0.03, ["weaver"] = 0.022 }; ports[isl.Id] = new Port { X = isl.X, Z = isl.Z, Radius = isl.Radius }; isl.Population = (int)pop;
            }
            o.Regions = regions; o.Transit = new List<Shipment>(); o.OpenHarbours(Enumerable.Range(0, N).Where(i => regions[i].Population > 1000), Enumerable.Repeat(200, N).ToList()); return (o, regions, o.Transit, shares, ports);
        }
        var (w, reg, seaNow, mix, port) = World(); var clock = System.Diagnostics.Stopwatch.StartNew(); double orderMs = 0; int shipped = 0, lost = 0; var counted = new HashSet<string>(); int day0 = (int)w.Day; var news = new List<OrderNews>();
        void Days(int n, Action<int> each = null)
        {
            for (int k = 0; k < n; k++) { double now = (w.Day + 1) * 1440.0 + 1; each?.Invoke(k); Ledger.Step(reg, 1.0, now); clock.Restart(); news.AddRange(w.Advance(now, 77, 0, false)); orderMs += clock.Elapsed.TotalMilliseconds; foreach (var t in w.Transit) if (t.Robbed && counted.Add(t.Id)) lost++; shipped += Market.Step(reg, mix, 1.0, now, w.Transit, port).Count; if (loud && k % 40 == 0) Tell(); }
        }
        void Tell() => Console.WriteLine($"  day {w.Day - day0,4}: people {reg.Sum(g => g.Population),7} wealth {reg.Average(g => g.Wealth),6:F0} food {reg.Average(Ledger.Stock),5:F1} timber {Market.Price("timber", reg[3]),4:F0} iron {Market.Price("iron", reg[3]),4:F0} fishers {w.Havens.Sum(h => h.Fishers),4} traders {w.Havens.Sum(h => h.Traders),4} at sea {w.Transit.Count,3} | crews {w.Crews.Count,5} pirates {w.Crews.Sum(c => c.Members),6} shipless {w.Crews.Count(c => c.Ship == ""),4} purse {w.Crews.Average(c => c.Coins),8:F0} | chest {w.Treasury / 1e6,6:F2}M soldiers {w.Units.Sum(u => u.Crew),5} hulls {w.Units.Sum(u => u.Hulls),4} | stocks {w.Havens.Sum(h => h.Stocks.Count),3} waiting {w.Havens.Sum(h => h.Stocks.Count(b => b.Short != "")),3}");
        if (loud) { var bare = MakeOrder(N, 9000); foreach (int k in new[] { 0, 1, 2, 3, 4, 5 }) { Console.WriteLine($"  day {k * 60} without an economy: crews {bare.Crews.Count} pirates {bare.Crews.Sum(c => c.Members)} soldiers {bare.Units.Sum(u => u.Crew)}"); for (int d = 0; d < 60; d++) bare.Advance((bare.Day + 1) * 1440.0 + 1, 77, 0, false); } }
        long people = reg.Sum(g => g.Population); int crews = w.Crews.Count; double boats = w.Havens.Sum(h => h.Fishers + h.Traders); Days(360);
        if (loud) { Tell(); foreach (var g in w.Crews.GroupBy(c => c.Tier + " " + c.Doing).OrderByDescending(g => g.Count()).Take(14)) Console.WriteLine($"    {g.Key}: {g.Count()} purse {g.Average(c => c.Coins):F0}"); foreach (var n in news.GroupBy(n => n.Kind)) Console.WriteLine($"    news {n.Key} {n.Count()}: {string.Join(" / ", n.Take(3).Select(x => x.Text))}"); Console.WriteLine($"    {orderMs / 360:F1} ms a day"); }
        double left = w.Havens.Sum(h => h.Fishers + h.Traders);
        Check(reg.Sum(g => g.Population) > people * 0.8 && w.Crews.Count > crews * 0.4 && w.Crews.Count < crews * 1.3 && left > boats * 0.75, $"harbours: a year by itself and the world still stands ({people} -> {reg.Sum(g => g.Population)} people, {crews} -> {w.Crews.Count} crews, {boats:F0} -> {left:F0} boats)");
        Check(shipped > 60 && lost < shipped * 0.45, $"harbours: cargoes sail and most arrive ({shipped} sent, {lost} taken by pirates)");
        Check(w.Crews.Select(c => c.Doing).Distinct().Count() >= 5 && w.Crews.Count(c => c.Coins > 0) > w.Crews.Count * 0.6, "harbours: crews live off different things, most have something in the purse");
        // no timber: no boats
        double wood = w.Need("sloop", "timber"); Check(wood > 20, $"harbours: a sloop takes {wood:F0} timber"); double was = w.Havens.Sum(h => h.Fishers + h.Traders); foreach (var h in w.Havens) { h.Fishers = Math.Floor(h.Fishers * 0.3); h.Traders = Math.Floor(h.Traders * 0.3); }
        double sunk = w.Havens.Sum(h => h.Fishers + h.Traders), foodBefore = reg.Sum(g => g.Food); Days(40, _ => { foreach (var g in reg) g.Market["timber"] = 0; });
        double still = w.Havens.Sum(h => h.Fishers + h.Traders); Check(still < sunk * 1.15 && w.Havens.Any(h => h.Stocks.Any(b => b.Short == "timber")) && reg.Any(g => Market.Price("timber", g) > 300), $"harbours: boats sunk and no timber = a boat crisis ({was:F0} -> {sunk:F0} -> {still:F0} after 40 days, yards stand still, timber at {reg.Max(g => Market.Price("timber", g)):F0})");
        Check(reg.Sum(g => g.Food) < foodBefore, "harbours: ...and less food, for want of fishing boats"); Days(200); double back = w.Havens.Sum(h => h.Fishers + h.Traders); Check(back > still * 1.15, $"harbours: with timber again the yards build ({still:F0} -> {back:F0} boats in 200 days)");
        if (loud) Tell();
        // a wreck stays a wreck until a yard, a theft or money gives them another
        var c0 = w.Crews.First(c => c.Tier == "great" && c.Ship != "" && c.To < 0); c0.Coins = 0; w.Shipwreck(c0.Id, w.Day * 1440.0); Check(c0.Ship == "" && !w.AtSea(c0, w.Day), "harbours: a crew you sink is stranded ashore");
        // everybody dead: nobody comes back
        foreach (var g in reg) g.Population = 0; foreach (var i in w.Islands) i.Population = 0; foreach (var c in w.Crews) c.Gone = c.Settled = true; foreach (var u in w.Units) { u.Crew = 0; u.Officer.Status = "dead"; } Days(30);
        Check(w.Souls == 0 && w.Crews.Count == 0 && reg.All(g => g.Population == 0) && w.Units.All(u => u.Officer.Status != "alive"), $"harbours: a world where everyone is dead stays empty ({w.Souls} souls, {w.Crews.Count} crews, {w.Units.Count(u => u.Officer.Status == "alive")} officers)");
        {   // matter at sea (ADR-023): battles, wrecks, shot and settling keep every unit of goods somewhere
            var (m, mr, _, _, _) = World(); double All() => m.AllGoods().Values.Sum() + mr.Sum(g => g.Market.Values.Sum() + g.Food); var dice = new Rng(3); var said = new List<OrderNews>(); m.Crews[0].Hold["timber"] = 30; m.Crews[1].Hold["cloth"] = 12;
            double all = All(), coins = m.AllCoins; Check(m.Crews.All(c => c.Ship == "" || c.Shot > 0) && m.Units.All(u => u.Shot > 0), "harbours: every ship has shot in her locker");
            for (int k = 0; k < 20; k++) m.Fight(dice, m.Crews[k % 4], m.Crews[4 + k % 5], 100, said); for (int k = 0; k < 10; k++) m.Fight(dice, m.Units[k], m.Crews[k % 9], 100, said, new List<Unit>()); m.Shipwreck(m.Crews[12].Id, 100); m.UnitShipLost(m.Units[2].Id);
            Check(Math.Abs(All() - all) < 1e-6 && m.Drowned.GetValueOrDefault("iron") > 0, $"harbours: thirty battles and a wreck: not a unit of goods made or lost ({All() - all:F6})"); Check(Math.Abs(m.AllCoins - coins) < 1e-6, "harbours: ...nor a coin");
            int id = m.Crews[20].Id; double before = m.Crews[20].Shot; int got = m.TakeShot(false, id, 7); Check(got == 7 && Math.Abs(before - m.Crews[20].Shot - 0.7) < 1e-9 && m.TakeShot(false, id, 100000) < 100000 && m.TakeShot(false, id, 5) == 0, "harbours: a ship fires what she has, then nothing");
            double chest = m.Treasury; var (how, _, cost) = m.OfficerShip("cutter", -1); Check(how == "hull" && cost == 0 && m.Treasury == chest, "harbours: an officer's cutter is one of the Marines' own"); var (how2, y, cost2) = m.OfficerShip("frigate", -1); Check(how2 == "laid" && y >= 0 && Math.Abs(chest - m.Treasury - cost2) < 1e-6 && m.OfficerShipReady() == "", "harbours: a frigate they have none of is laid down, and the yard is paid");
            string wet = m.Save(); var (m2, _, _, _, _) = World(); Check(m2.Load(wet) && Math.Abs(m2.AllGoods().Values.Sum() - m.AllGoods().Values.Sum()) < 1e-6, "harbours: what lies on the sea floor and in the lockers is saved");
        }
        // saved and loaded
        var (a, _, _, _, _) = World(); a.Crews[3].Hold["iron"] = 12; a.Crews[3].Coins = 777; a.Havens[1].Fishers = 5; string text = a.Save(); var (b2, _, _, _, _) = World(); Check(b2.Load(text) && b2.Crews[3].Hold.GetValueOrDefault("iron") == 12 && b2.Crews[3].Coins == 777 && b2.Havens[1].Fishers == 5 && b2.Units.All(u => u.Hulls > 0), "harbours: purses, holds, fleets and yards are saved");
        Market.Spec = old;
    }

    /// <summary>Making a person leaves little for .NET to clear away (2026-12-29: 50 MB each, several a second in a town: most of what
    /// stopped the game). LOUD prints what each is made of as one number, to compare two versions.</summary>
    static void People()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        if (dir == null) { Check(false, "people: assets/people is there"); return; }
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin")));
        var dice = new Random(5); double mb = 0; ulong all = 14695981039346656037; const int N = 24;
        void Mix<T>(T[] a) where T : struct { if (a == null) return; foreach (byte b in System.Runtime.InteropServices.MemoryMarshal.AsBytes(a.AsSpan())) all = (all ^ b) * 1099511628211; }
        for (int k = 0; k < N; k++)
        {
            bool female = k % 2 == 1; string s = female ? "f_" : "m_"; var look = new Look { Female = female, Brow = "brow_" + (k % 12 + 1), Queue = k % 5 == 0 };
            foreach (var h in d.Sexes[female ? 1 : 0].Shapes) if (dice.Next(3) == 0) look.Sliders[h.Name] = (float)(dice.NextDouble() * 1.4 - 0.7);
            foreach (var name in d.Pieces.Keys.Where(n => n.StartsWith(s)).OrderBy(n => n, StringComparer.Ordinal))
            {
                string q = name.Substring(2); if (q is "head" or "body" or "eyes" or "teeth" or "tongue" or "lashes" or "queue" || q.StartsWith("brow_")) continue;
                if (q.StartsWith("hair_")) { if (dice.Next(3) == 0) look.Hair = q.Substring(5); } else if (q.Contains("beard") || q.Contains("moust") || q.Contains("stubble") || d.Pieces[name].Kind == "strand") { if (dice.Next(3) == 0) look.Beard = q; }
                else if (dice.Next(3) == 0) look.Wears.Add(new Worn { Piece = q, Dye0 = (uint)dice.Next(1 << 24), Dye1 = (uint)dice.Next(1 << 24), Cloth0 = dice.Next(4), Pattern = dice.Next(4) });
            }
            long was = GC.GetTotalAllocatedBytes(true); var made = Tailor.Make(d, look); if (k > 3) mb += (GC.GetTotalAllocatedBytes(true) - was) / 1048576.0 / (N - 4);
            foreach (var l in new[] { made.Head, made.Body }) foreach (var p in l)
            {
                Mix(p.Pos); Mix(p.Nrm); Mix(p.Tan); Mix(p.Uv); Mix(p.Sewn); Mix(p.Color); Mix(p.Custom); Mix(p.Bones); Mix(p.Weights); Mix(p.Tris); foreach (var (size, t) in p.Lods) { Mix(new[] { size }); Mix(t); }
                if (p.Expr != null) foreach (var e in p.Expr) Mix(e[..p.Pos.Length]); if (p.ExprNrm != null) foreach (var e in p.ExprNrm) Mix(e[..p.Pos.Length]);
                p.LetGo();
            }
        }
        if (Environment.GetEnvironmentVariable("LOUD") != null) Console.WriteLine($"PEOPLE {mb:F1} MB each, all as one number {all:x}");
        Check(mb < 22, $"people: one is made with {mb:F1} MB of memory");
    }

    /// <summary>Clothes hang and lie as cloth does (2026-12-26): plumb in still air, stirred by a breeze and no more, sleeves on
    /// the arm, tails and aprons outside what is under them, every button on its coat.</summary>
    static void Clothes()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        if (dir == null) { Check(false, "clothes: assets/people is there"); return; }
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin")));
        int first = Array.IndexOf(d.Bones, "skirt_0_a"), thigh = Array.IndexOf(d.Bones, "thigh_l"), foot = Array.IndexOf(d.Bones, "foot_l"), hips = Array.IndexOf(d.Bones, "pelvis");
        foreach (var (female, wears) in new[] { (false, new[] { "shirt", "waistcoat", "breeches", "coat" }), (true, new[] { "chemise", "bodice", "skirt", "apron" }) })
        {
            var look = new Look { Female = female }; for (int k = 0; k < wears.Length; k++) look.Wears.Add(new Worn { Piece = wears[k], Dye0 = (uint)(k + 1), Dye1 = (uint)(k + 1) });
            var made = Tailor.Make(d, look); string who = female ? "a skirt and apron" : "a coat"; float hip = d.Sexes[0].Joints[thigh].Y - d.Sexes[0].Joints[foot].Y;
            foreach (var (name, wind, most) in new[] { ("still air", 0f, 9f), ("a breeze", 0.4f, 11f), ("a gale", 0.8f, 24f) })
            {
                var b = new Body(lib, female, d.Bones, d.Parents, made.Joints, hip, 7) { Lift = made.Lift, Fine = true, Wind = new System.Numerics.Vector3(wind * 0.8f, 0f, wind * 0.6f) }; double sum = 0; int n = 0;
                for (int f = 0; f < 300; f++)
                {
                    b.Step(1f / 60f); if (f < 120 || f % 15 != 0) continue;
                    for (int i = 0; i < 8; i++) { int j = first + i * 2 + 1; var q = System.Numerics.Quaternion.Identity; for (int p = j; p > 0; p = d.Parents[p]) q = b.Local[p] * q; var down = System.Numerics.Vector3.Transform(-System.Numerics.Vector3.UnitY, q); sum += Math.Acos(Math.Clamp(-down.Y, -1f, 1f)) * 57.3; n++; }
                }
                Check(sum / n < most, $"clothes: {who} hangs {sum / n:F1} deg off plumb in {name}");
            }
            // round the hips and legs, by direction and height: the outer garment stays outside the ones beneath
            var cloth = made.Body.First(x => x.Kind == "cloth"); var mid = made.Joints[hips < 0 ? 1 : hips]; var outer = new float[wears.Length + 1, 40, 44]; int bad = 0, all = 0;
            (int g, int a, int r, float far) At(int i) { var q = cloth.Pos[i]; float x = q.X - mid.X, z = q.Z - mid.Z; return ((int)(cloth.Color[i] & 0xFFFFFF), Math.Min((int)((MathF.Atan2(x, z) + MathF.PI) / (2f * MathF.PI) * 40f), 39), (int)((mid.Y - 0.05f - q.Y) / 0.018f), MathF.Sqrt(x * x + z * z)); }
            for (int i = 0; i < cloth.Pos.Length; i++) { var (g, a, r, far) = At(i); if (g <= wears.Length && r >= 0 && r < 44 && far < 0.42f) outer[g, a, r] = MathF.Max(outer[g, a, r], far); }
            for (int i = 0; i < cloth.Pos.Length; i++) { var (g, a, r, far) = At(i); if (g != wears.Length || r < 0 || r >= 44 || far > 0.42f) continue; float under = 0f; for (int o = 2; o < g; o++) under = MathF.Max(under, outer[o, a, r]); if (under <= 0f) continue; all++; if (far < under - 0.012f) bad++; }
            Check(all > 200 && bad < all * 0.12, $"clothes: {who} lies over what is under it ({bad} of {all} points inside)");
        }
    }

    /// <summary>Hair and cloth close up (2026-12-29): long hair falls over whatever is worn, hats keep it under, buttons wear no
    /// hem, and every strip of hair knows how deep in the head it lies.</summary>
    static void Hair()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        if (dir == null) { Check(false, "hair: assets/people is there"); return; }
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); int neck = Array.IndexOf(d.Bones, "neck_01"); Hats(d);
        foreach (var (female, style, wears) in new[] { (false, "long01", new[] { "shirt", "waistcoat", "breeches", "coat" }), (true, "long01", new[] { "chemise", "bodice", "skirt" }), (false, "ponytail01", new[] { "shirt", "breeches", "jacket" }) })
        {
            var look = new Look { Female = female, Hair = style }; foreach (var w in wears) look.Wears.Add(new Worn { Piece = w });
            var made = Tailor.Make(d, look); var cloth = made.Body.First(x => x.Kind == "cloth"); var hair = made.Body.First(x => x.Kind == "strand"); float top = made.Joints[neck].Y; int under = 0, all = 0;
            for (int i = 0; i < hair.Pos.Length; i++)
            {
                var q = hair.Pos[i]; if (q.Y > top - 0.02f) continue; float near = 0.02f * 0.02f; int at = -1; bool outside = false;
                for (int k = 0; k < cloth.Pos.Length; k++) { float u = System.Numerics.Vector3.DistanceSquared(cloth.Pos[k], q); if (u < near) { near = u; at = k; } }
                if (at < 0) continue; all++; outside = System.Numerics.Vector3.Dot(q - cloth.Pos[at], cloth.Nrm[at]) > -0.003f; if (!outside) under++;
            }
            Check(all > 50 && under < all * 0.10, $"hair: {style} over {wears[^1]} lies on the clothes ({under} of {all} points in them)");
            var deep = hair.Color.Select(c => (int)(c >> 24)).ToArray(); Check(deep.Min() < 110 && deep.Max() > 235 && deep.Average() > 45, $"hair: {style} shades itself ({deep.Min()} to {deep.Max()}, mean {deep.Average():F0} of 255)");
            int brass = 0, hemmed = 0; for (int i = 0; i < cloth.Pos.Length; i++) if ((cloth.Custom[i] >> 8 & 255) == 200) { brass++; if (cloth.Sewn[i].X < 0.0005f) hemmed++; }
            if (brass > 0) Check(hemmed < brass * 0.05, $"clothes: buttons have no hem of their own ({hemmed} of {brass} points)");
        }
    }

    /// <summary>Under a hat no hair comes through: above its rim, every strip that is still drawn lies closer to the head than the hat.</summary>
    static void Hats(PeopleData d)
    {
        foreach (var (female, style, hat) in new[] { (true, "ponytail01", "bandana"), (false, "short02", "cap"), (true, "long01", "mobcap") })
        {
            var look = new Look { Female = female, Hair = style }; foreach (var (k, a) in new[] { ("head_wide", 0.5f), ("head_long", -0.4f), ("forehead_high", 0.4f), ("african", hat == "cap" ? 0.8f : 0f) }) look.Sliders[k] = a; look.Wears.Add(new Worn { Piece = hat });
            var made = Tailor.Make(d, look); var cloth = made.Body.First(x => x.Kind == "cloth"); var hair = made.Body.First(x => x.Kind == "strand"); var head = made.Joints[Array.IndexOf(d.Bones, "Head")]; float slope = hat == "bandana" ? 0.35f : hat == "tricorn" ? 0f : 0.31f; var mid = new System.Numerics.Vector3(0f, made.Height - 0.105f, head.Z - 0.012f); int through = 0, all = 0;
            for (int t = 0; t + 2 < hair.Tris.Length; t += 3)  // (the middle of every strip's faces: that is what shows)
            {
                var q = (hair.Pos[hair.Tris[t]] + hair.Pos[hair.Tris[t + 1]] + hair.Pos[hair.Tris[t + 2]]) / 3f; if (q.Y - mid.Y - (q.Z - mid.Z) * slope < (hat == "tricorn" ? 0.030f : 0.016f)) continue; all++; var way = System.Numerics.Vector3.Normalize(q - mid); float far = System.Numerics.Vector3.Distance(q, mid), best = 0.93f, there = far;
                for (int k = 0; k < cloth.Pos.Length; k++) { var o = cloth.Pos[k] - mid; float l = o.Length(), c = System.Numerics.Vector3.Dot(o / l, way); if (c > best && l < 0.17f) { best = c; there = l; } }
                if (far > there + 0.0018f) through++;  // (the hat is measured at its points: a millimetre is the error of that)
            }
            Check(all > 100 && through <= all * 0.02, $"hair: {style} stays under a {hat} ({through} of {all} points come through)");
        }
    }

    /// <summary>The swell on a beach (csharp/Sim/Shore.cs): it comes in, slows, breaks, runs up the sand and drains back.</summary>
    static void Beach()
    {
        const int M = 128; const float C = 0.9f;
        Shore Make(Func<int, int, float> floor) { var f = new Shore(M, C); for (int z = 0; z < M; z++) for (int x = 0; x < M; x++) f.Set(z * M + x, floor(x, z), true); return f; }
        void Sea1(float t, Shore on, float amp, float len) { Array.Clear(on.Waves); Array.Clear(Sea.Long); Sea.Long[0] = true; float k = 2f * MathF.PI / len; on.Waves[0] = k; on.Waves[2] = amp; on.Waves[3] = -MathF.Sqrt(9.81f * k) * t; }
        // a beach that rises 1 in 14 toward +x, waterline at cell 90
        float Sand(int x, int z) => (x - 90) * C / 14f;
        var s = Make(Sand);
        double before = s.Volume(); s.Step(1f / 60f, 0, 0, 1f);
        for (int k = 0; k < 600; k++) s.Step(1f / 60f, 0, 0, 1f);
        float still = 0f; for (int i = 0; i < M * M; i++) if (s.Floor[i] < 0f) still = MathF.Max(still, MathF.Abs(s.Eta[i]));
        Check(still < 0.002f && Math.Abs(s.Volume() - before) < before * 0.001, $"beach: a flat sea stays flat ({still:F4} m)");
        float top = 0f, foam = 0f, back = 0f, most = 0f, bar = 0f; int wetTo = 0; float t = 0f; double peak = 0, crest = 0, behind = 0;
        for (int k = 0; k < 60 * 60; k++)
        {
            t += 1f / 60f; Sea1(t, s, 0.5f, 58f); s.Step(1f / 60f, 0, 0, 1f);
            if (k < 60 * 25) continue;
            int row = 64 * M;
            for (int x = 90; x < M - 5; x++) if (s.Depth(row + x) > 0.02f) { wetTo = Math.Max(wetTo, x); top = MathF.Max(top, s.Eta[row + x]); back = MathF.Min(back, s.U[row + x]); most = MathF.Max(most, s.U[row + x]); }
            for (int x = 60; x < 95; x++) foam = MathF.Max(foam, s.Foam[row + x]);
            for (int x = 20; x < 90; x++) { bar = MathF.Max(bar, s.Eta[row + x]); if (float.IsNaN(s.Eta[row + x])) peak = 1; }
            crest = Math.Max(crest, s.Eta[row + 74]); behind = Math.Min(behind, s.Eta[row + 74]);
        }
        Check(peak == 0 && bar < 1.6f, $"beach: it stays sound for a minute of waves (highest {bar:F2} m from a swell of 0.5)");
        Check(wetTo >= 93 && wetTo < 118 && top > 0.15f, $"beach: waves run {(wetTo - 90) * C:F1} m up the sand, {top:F2} m high");
        Check(most > 0.5f && back < -0.3f, $"beach: up at {most:F1} m/s, back at {-back:F1}");
        Check(foam > 0.25f, $"beach: they break white ({foam:F2})");
        Check(crest > -behind * 1.05, $"beach: crests stand higher than troughs are deep ({crest:F2} against {-behind:F2} m)");
        Check(s.Wet[64 * M + 91] > 0.5f && s.Wet[64 * M + 126] < 0.01f, "beach: the sand they reached is wet, the dune is dry");
        // a rock in the shallows: water strikes it, and lies quieter behind it
        var rock = Make(Sand); for (int z = 58; z < 70; z++) for (int x = 70; x < 74; x++) rock.Block(z * M + x, true);
        double lee = 0, open = 0, leeM = 0, openM = 0; int struck = 0, n9 = 0; t = 0f;
        for (int k = 0; k < 60 * 45; k++) { t += 1f / 60f; Sea1(t, rock, 0.6f, 58f); rock.Step(1f / 60f, 0, 0, 1f); struck += rock.HitCount; if (k > 1500) { double a9 = rock.Eta[64 * M + 77], b9 = rock.Eta[20 * M + 77]; lee += a9 * a9; open += b9 * b9; leeM += a9; openM += b9; n9++; } }
        lee = lee / n9 - leeM * leeM / n9 / n9; open = open / n9 - openM * openM / n9 / n9;  // (the waves, not the water they pile up)
        Check(struck > 5 && lee < open * 0.75, $"beach: a rock is struck ({struck} times) and shelters what is behind it ({Math.Sqrt(lee / open):P0} of the waves beside it)");
        var watch = System.Diagnostics.Stopwatch.StartNew(); for (int k = 0; k < 300; k++) rock.Step(1f / 60f, 0, 0, 1f); Console.WriteLine($"      beach: {watch.Elapsed.TotalMilliseconds / 300:F2} ms a step of {M} x {M}");
        Array.Clear(Sea.Long);
    }

    /// <summary>A beach as good as level (2026-12-28, developer: "waves in the beach get buggy, specially on horizontal beaches"): sand at 1 in 120 with low
    /// humps in it. The water must stay water there: no saw teeth from cell to cell, no cells that blink between wet and dry.</summary>
    static void FlatBeach()
    {
        const int M = 160; const float C = 0.84f;
        var s = new Shore(M, C);
        float Sand(int x, int z) => MathF.Max((x - 110) * C / 120f + 0.05f * MathF.Sin(x * 0.31f) * MathF.Cos(z * 0.23f), x < 25 ? -0.55f - (25 - x) * 0.25f : -9f);
        for (int z = 0; z < M; z++) for (int x = 0; x < M; x++) s.Set(z * M + x, Sand(x, z), true);
        void Sea1(float t, float amp, float len) { Array.Clear(s.Waves); Array.Clear(Sea.Long); Sea.Long[0] = true; float k = 2f * MathF.PI / len, a = 0.35f; s.Waves[0] = k * MathF.Cos(a); s.Waves[1] = k * MathF.Sin(a); s.Waves[2] = amp; s.Waves[3] = -MathF.Sqrt(9.81f * k) * t; }
        var wet = new bool[M * M]; int blinks = 0, edge = 0; double teeth = 0, size = 0, foam = 0; float top = 0f, step = 0f, shownStep = 0f; int nf = 0;
        for (int k = 0; k < 60 * 60; k++)
        {
            Sea1(k / 60f, 0.35f, 40f); s.Step(1f / 60f, 0, 0, 1f);
            if (k == 60 * 45 && Environment.GetEnvironmentVariable("PROFILE") != null) for (int x = 2; x < M - 2; x++) Console.Write($"{x}:{s.Eta[80 * M + x]:F2}/{s.Floor[80 * M + x]:F2} ");
            if (k < 60 * 30) continue;
            for (int z = 14; z < M - 14; z += 3) for (int x = 14; x < M - 14; x++)
            {
                int i = z * M + x; bool w = s.Depth(i) > 0.004f; if (k > 60 * 30 && w != wet[i]) blinks++; wet[i] = w;
                if (s.Floor[i] > -0.6f && w && s.Depth(i - 1) > 0.02f && s.Depth(i + 1) > 0.02f && s.Depth(i - M) > 0.02f && s.Depth(i + M) > 0.02f)
                {
                    float d0 = s.Eta[i] - s.Eta[i - 1], d1 = s.Eta[i + 1] - s.Eta[i], d2 = s.Eta[i + 2] - s.Eta[i + 1]; if (d0 * d1 < 0f && d1 * d2 < 0f) teeth += d1 * d1; size += s.Eta[i] * s.Eta[i]; nf++; top = MathF.Max(top, s.Eta[i]); step = MathF.Max(step, MathF.Abs(s.Eta[i + 1] - s.Eta[i])); foam += s.Foam[i];
                }
                if (k % 30 == 0) { float a = s.Shown(i), b = s.Shown(i + 1); if (MathF.Abs(a - b) > shownStep && (s.Depth(i) > 0.004f || s.Depth(i + 1) > 0.004f)) shownStep = MathF.Abs(a - b); if (w != (s.Depth(i + 1) > 0.004f)) edge++; }
            }
        }
        double saw = Math.Sqrt(teeth / Math.Max(size, 1e-9)); double each = blinks / 30.0 / Math.Max(edge / 60.0, 1.0);
        Console.WriteLine($"      flat beach: teeth {saw:P1} of the waves, top {top:F2} m, steepest {step:F2} m a cell, drawn step at the edge {shownStep:F2} m, {each:F2} blinks a second a cell of the edge, foam {foam / Math.Max(nf, 1):F2}");
        Check(top > 0.12f && top < 0.9f && saw < 0.08, $"flat beach: waves run in ({top:F2} m), and no saw teeth from cell to cell ({saw:P1})");
        Check(each < 1.2, $"flat beach: the edge of the water doesn't blink ({each:F2} a second)");
        Check(shownStep < 0.55f, $"flat beach: no walls in the water that is drawn ({shownStep:F2} m)");
        Array.Clear(Sea.Long);
    }

    /// <summary>Keys pressed as people press them (2026-12-28, developer: "so they don't look weird in strange positions and in strange key pressing"): sideways,
    /// back and forth in a hurry, round and round, blows and guards in every one of them. No joint may jump, the chest looks where they face, the
    /// feet go the way the body goes.</summary>
    /// <summary>What they hold: a pole stands up, a long gun has both hands on it, and nothing jerks when they set off or stop.</summary>
    static void Holds()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin")));
        int B(string n) => Array.IndexOf(d.Bones, n); string[] kinds = { "", "blade", "pole", "long gun", "shoulder", "pistol", "hanging" };
        float bare = 0f; for (int sex = 0; sex < 2; sex++) for (int kind = 0; kind <= 6; kind++)
        {
            var joints = d.Sexes[sex].Joints; var b = new Body(lib, sex == 1, d.Bones, d.Parents, joints, joints[B("thigh_l")].Y - joints[B("foot_l")].Y, 3) { Fine = true, Carried = kind };
            float up = 0f, gap = 0f, pop = 0f; int n = 0; var was = System.Numerics.Quaternion.Identity; var wasL = was;
            for (int f = 0; f < 480; f++)
            {
                b.Velocity = new System.Numerics.Vector3(0f, 0f, f < 150 ? 0f : f < 300 ? 1.6f : f < 400 ? 5f : 0f); b.Step(1f / 60f); var h = b.Held; up += h.way.Y; n++;
                var left = b.Where(B("middle_01_l")) - b.Where(B("pelvis")) - h.at; if (f > 90) gap = MathF.Max(gap, (left - h.way * System.Numerics.Vector3.Dot(left, h.way)).Length());
                var q = b.Local[B("lowerarm_r")]; var l = b.Local[B("lowerarm_l")];
                if (f > 90) pop = MathF.Max(pop, 114.6f * MathF.Max(MathF.Acos(MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(q, was)), 1f)), MathF.Acos(MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(l, wasL)), 1f)))); was = q; wasL = l;
            }
            up /= n; if (kind == 0) { bare = pop; continue; }
            bool ok = pop < bare + 4f && (kind != 2 || up > 0.85f) && (kind != 3 || gap < 0.12f && up > 0.4f) && (kind != 4 || up > 0.5f) && (kind != 5 || up < -0.1f);
            Check(ok, $"holding, {(sex == 0 ? "man" : "woman")}, {kinds[kind]}: points up {up:F2}, left hand {gap * 100:F0} cm off it, arms at most {pop:F0} deg a frame (empty hands {bare:F0})");
        }
    }

    /// <summary>Up and down a hill: they lean into it, sit back from it, and never jerk.</summary>
    static void Hills()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin")));
        int B(string n) => Array.IndexOf(d.Bones, n); var joints = d.Sexes[0].Joints; float hip = joints[B("thigh_l")].Y - joints[B("foot_l")].Y;
        (float lean, float pop) Go(float grade, float speed)
        {
            var b = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true }; float y = 0f, sum = 0f, pop = 0f; int n = 0; var was = System.Numerics.Quaternion.Identity;
            for (int f = 0; f < 420; f++)
            {
                float g = f > 120 ? grade : 0f; y += g * speed / 60f; b.Velocity = new System.Numerics.Vector3(0f, 0f, speed); b.At = new System.Numerics.Vector3(0f, y, 0f); b.Step(1f / 60f);
                var q = b.Local[B("calf_l")]; if (f > 60) pop = MathF.Max(pop, 2f * MathF.Acos(MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(q, was)), 1f)) * 57.3f); was = q;
                if (f > 240) { sum += b.Where(B("Head")).Z - b.Where(B("pelvis")).Z; n++; }
            }
            return (sum / n, pop);
        }
        foreach (var (name, v) in new[] { ("walking", 1.8f), ("running", 5f) })
        {
            var flat = Go(0f, v); var up = Go(0.5f, v); var down = Go(-0.5f, v);
            Check(up.lean > flat.lean + 0.04f && down.lean < flat.lean - 0.015f && up.pop < flat.pop + 9f, $"hills, {name}: head before the hips {down.lean * 100:F0} cm down, {flat.lean * 100:F0} level, {up.lean * 100:F0} up; knee at most {up.pop:F0} deg a frame ({flat.pop:F0} level)");
        }
    }

    /// <summary>How fast a sole that is on the ground slides over it (cm/s), with the feet held and without.</summary>
    static void FootSlip()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin")));
        int B(string n) => Array.IndexOf(d.Bones, n); var joints = d.Sexes[0].Joints; float hip = joints[B("thigh_l")].Y - joints[B("foot_l")].Y;
        (float mean, float worst) Slip(bool held, Func<int, (float speed, float yaw)> way)
        {
            Body.FootLock = held; var b = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true }; double sum = 0; int n = 0; var all = new List<float>();
            var pos = System.Numerics.Vector3.Zero; var was = new System.Numerics.Vector3[2]; float v = 0f, yaw = 0f, low = 9f; var worldWas = new float[2];
            for (int f = 0; f < 1200; f++)
            {
                var (speed, to) = way(f); v += Math.Clamp(speed - v, -0.25f, 0.25f); float gap = (to - yaw) % (2 * MathF.PI); if (gap > MathF.PI) gap -= 2 * MathF.PI; if (gap < -MathF.PI) gap += 2 * MathF.PI; yaw += Math.Clamp(gap, -0.12f, 0.12f);
                var vel = new System.Numerics.Vector3(MathF.Sin(yaw), 0f, MathF.Cos(yaw)) * v; pos += vel / 60f; b.Velocity = vel; b.Facing = yaw; b.At = pos; b.Step(1f / 60f);
                for (int k = 0; k < 2; k++)
                {
                    var p = pos + System.Numerics.Vector3.Transform(b.Where(B(k == 0 ? "foot_l" : "foot_r")), System.Numerics.Quaternion.CreateFromAxisAngle(System.Numerics.Vector3.UnitY, b.ModelYaw));
                    if (f > 60) { low = MathF.Min(low, p.Y); if (p.Y < low + 0.035f && worldWas[k] < low + 0.035f) { float s = new System.Numerics.Vector2(p.X - was[k].X, p.Z - was[k].Z).Length() * 6000f; sum += s; n++; all.Add(s); } }
                    was[k] = p; worldWas[k] = p.Y;
                }
            }
            Body.FootLock = true; all.Sort(); return ((float)(sum / Math.Max(n, 1)), all.Count > 0 ? all[(int)(all.Count * 0.95f)] : 0f);
        }
        foreach (var (name, way) in new (string, Func<int, (float, float)>)[] {
            ("a stroll", f => (1.3f, 0f)), ("a walk", f => (2.0f, 0f)), ("a run", f => (5.0f, 0f)), ("starts and stops", f => (f / 70 % 2 == 0 ? 2.2f : 0f, 0f)), ("round corners", f => (1.8f, (f / 80) * 1.57f)), ("standing", f => (0f, 0f)), ("turning on the spot", f => (0f, (f / 120) * 1.57f)) })
        {
            var a = Slip(false, way); var b = Slip(true, way);
            Check(b.mean < MathF.Max(a.mean * 0.75f, 6f), $"soles on the ground, {name}: slide {a.mean:F0} -> {b.mean:F0} cm/s (worst 5%: {a.worst:F0} -> {b.worst:F0})");
        }
    }

    static void OddKeys()
    {
        string dir = AppContext.BaseDirectory; while (dir != null && !System.IO.File.Exists(System.IO.Path.Combine(dir, "assets/people/people.bin"))) dir = System.IO.Path.GetDirectoryName(dir);
        var d = new PeopleData(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/people.bin"))); var lib = new MotionLibrary(System.IO.File.ReadAllBytes(System.IO.Path.Combine(dir, "assets/people/motion.bin"))); int B(string n) => Array.IndexOf(d.Bones, n);
        var joints = d.Sexes[0].Joints; float hip = joints[B("thigh_l")].Y - joints[B("foot_l")].Y; const float D = 57.2958f;
        string[] watch = { "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r" };
        static float Yaw(System.Numerics.Quaternion q) { var f = System.Numerics.Vector3.Transform(System.Numerics.Vector3.UnitZ, q); return MathF.Atan2(f.X, f.Z); }
        static float Wrap(float a) { a = (a + MathF.PI) % (2 * MathF.PI); return a < 0 ? a + MathF.PI : a - MathF.PI; }
        // keys(frame) -> (x, z) in the world; lockOn = they keep facing +Z
        void Run(string name, Func<int, (float x, float z)> keys, bool lockOn, float pace, Action<Body, int> also = null, float popMax = 19f, float twistMax = 40f, Func<int, bool> air = null)
        {
            var b = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true, TurnOnSpot = false, Rest = "fists" }; var v = System.Numerics.Vector3.Zero; float face = 0f, y = 0f, vy = 0f; bool up = false;
            var was = new System.Numerics.Quaternion[watch.Length]; float pop = 0f, twist = 0f, slip = 0f; string where = ""; int slips = 0; float worstKnee = 0f;
            for (int f = 0; f < 900; f++)
            {
                var (x, z) = keys(f); var want = new System.Numerics.Vector3(x, 0f, z); if (want.Length() > 1f) want /= want.Length(); want *= pace;
                var gap = want - v; float step = 28f / 60f; v = gap.Length() <= step ? want : v + gap / gap.Length() * step;
                if (!lockOn && want.Length() > 0.1f) face += Wrap(MathF.Atan2(want.X, want.Z) - face) * MathF.Min(12f / 60f, 1f);
                if (air != null && air(f) && !up) { up = true; vy = 7f; } if (up) { vy -= 19.6f / 60f; y += vy / 60f; if (y <= 0f && vy < 0f) { y = 0f; vy = 0f; up = false; } }
                b.Velocity = new System.Numerics.Vector3(v.X, vy, v.Z); b.Facing = face; b.Strafe = lockOn; b.At = new System.Numerics.Vector3(0f, y, 0f); b.Afloat = up; if (up) b.Hold("jump_air"); else b.Free(); also?.Invoke(b, f); b.Step(1f / 60f);
                var g = System.Numerics.Quaternion.Identity; foreach (var n in new[] { "pelvis", "spine_01", "spine_02", "spine_03" }) g = g * b.Local[B(n)];
                if (f > 30)
                {
                    for (int i = 0; i < watch.Length; i++) { float dot = MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(was[i], b.Local[B(watch[i])])), 1f), a = 2f * MathF.Acos(dot) * D; if (a > pop) { pop = a; where = $"{watch[i]} at {f}"; } }
                    if (!up && b.Playing is "move" or "fighting_idle") twist = MathF.Max(twist, MathF.Abs(Wrap(Yaw(g))) * D);
                    if (!up && v.Length() > 1.2f && b.Playing == "move") { float go = Wrap(MathF.Atan2(v.X, v.Z) - b.ModelYaw), hips = Yaw(b.Local[B("pelvis")]); float off = MathF.Abs(Wrap(go - hips)); off = MathF.Min(off, MathF.PI - off); slip += off * D; slips++; }
                    foreach (var c in new[] { "calf_l", "calf_r" }) { var q = b.Local[B(c)]; worstKnee = MathF.Min(worstKnee, 2f * MathF.Atan2(q.X, q.W) * D); }
                }
                if (Environment.GetEnvironmentVariable("SHOW") == name && f is > 432 and < 446) Console.WriteLine($"  {f} {b.Playing} v {v.Length():F2} back {b.ModelYaw * D:F0} arm {2f * MathF.Acos(MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(was[9], b.Local[B(watch[9])])), 1f)) * D:F0} q {b.Local[B(watch[9])]}");
                for (int i = 0; i < watch.Length; i++) was[i] = b.Local[B(watch[i])];
            }
            Check(pop < popMax && twist < twistMax && (slips == 0 || slip / slips < 26f) && worstKnee > -14f, $"odd keys, {name}: biggest jump {pop:F0} deg a frame ({where}), chest off by {twist:F0}, feet off their way by {(slips > 0 ? slip / slips : 0f):F0}, knees {worstKnee:F0}");
        }
        (float, float) Spin(int f, float w) => (MathF.Sin(f * w), MathF.Cos(f * w));
        Run("left and right in turns, locked on", f => (f / 20 % 2 == 0 ? 1f : -1f, 0f), true, 3.6f);
        Run("sideways to backwards and back, locked on", f => f / 25 % 2 == 0 ? (1f, 0f) : (1f, -1f), true, 3.6f);
        Run("round in a circle, locked on", f => Spin(f, 0.05f), true, 3.6f);
        Run("round in a circle, guard up", f => Spin(f, 0.05f), true, 1.8f, (b, f) => b.Stance("defend"), 19f, 55f);  // (the guard itself is held a little sideways)
        Run("turning about at a run", f => (0f, f / 30 % 2 == 0 ? 1f : -1f), false, 6.2f);
        Run("all four ways in a hurry", f => (f / 9 % 4) switch { 0 => (0f, 1f), 1 => (1f, 0f), 2 => (0f, -1f), _ => (-1f, 0f) }, false, 3.6f);
        Run("tapping a key", f => (0f, f % 12 < 3 ? 1f : 0f), false, 3.6f);
        Run("blows on the move, sideways", f => (f / 40 % 2 == 0 ? 1f : -1f, 0.2f), true, 2.4f, (b, f) => { if (f % 34 == 0) b.Blow(f % 68 == 0 ? "punch_jab" : "punch_cross", 0.12f); }, 70f, 75f);
        Run("guard up and down", f => (0f, 1f), true, 1.8f, (b, f) => b.Stance(f / 10 % 2 == 0 ? "defend" : ""), 24f, 55f);
        Run("crouch and stand in turns, walking", f => (0f, 1f), false, 2f, (b, f) => b.Gait = f / 14 % 2 == 0 ? "crouch_walk" : "", 24f);
        Run("jumping sideways", f => (1f, 0f), true, 3.6f, null, 24f, 60f, f => f % 60 == 0);
        Run("a guard kept up in a leap", f => (0f, 1f), true, 3.6f, (b, f) => b.Stance("defend"), 24f, 60f, f => f % 70 == 0);
        // a blow struck in the air is a blow: the fist goes out
        float Reach(bool up)
        {
            var b = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true, TurnOnSpot = false }; float far = 0f; int hl = B("hand_l"), hr = B("hand_r");
            for (int f = 0; f < 100; f++) { b.Afloat = up && f > 60; b.Velocity = new System.Numerics.Vector3(0f, b.Afloat ? 6f - (f - 60) * 0.3f : 0f, 0f); if (b.Afloat) b.Hold("jump_air"); else b.Free(); if (f == 68) b.Blow("punch_cross", 0.12f); b.Step(1f / 60f); if (f > 70 && f < 84) far = MathF.Max(far, MathF.Max(b.Where(hl).Z, b.Where(hr).Z) - b.Hips.Z); }
            return far;
        }
        float ground = Reach(false), leap = Reach(true); Check(leap > ground * 0.75f, $"odd keys, a punch in mid-air is a punch: the fist reaches {leap:F2} m ({ground:F2} on the ground)");
        // nobody slides about in a pose made for standing still
        var held = new Body(lib, false, d.Bones, d.Parents, joints, hip, 3) { Fine = true }; float moved = 0f; System.Numerics.Quaternion last = default;
        for (int f = 0; f < 120; f++) { held.Hold("talk_1"); held.Velocity = new System.Numerics.Vector3(0f, 0f, f > 60 ? 2f : 0f); held.Step(1f / 60f); if (f > 90) moved += MathF.Acos(MathF.Min(MathF.Abs(System.Numerics.Quaternion.Dot(last, held.Local[B("thigh_l")])), 1f)) * 2f * D; last = held.Local[B("thigh_l")]; }
        Check(moved > 25f, $"odd keys, pushed along while talking: they walk, they don't slide (thigh turned {moved:F0} deg)");
    }

    static void Ripples()
    {
        var f = Pond((x, z) => 0f);
        Check(f.WaitingCells == 0, "ripples: every cell of the window was asked about");
        f.Poke(0, 0, 1.0f, 0.5f);
        for (int k = 0; k < 120; k++) f.Step(1f / 60f);  // 2 s
        float ring = 0f, inside = Math.Abs(f.Height(0.25f, 0.25f));
        for (float r = 2.5f; r <= 5.5f; r += 0.25f) ring = Math.Max(ring, Math.Abs(f.Height(r, 0.25f)));
        float far = Math.Abs(f.Height(20f, 0.25f));
        Check(ring > 0.004f && far < 0.0005f, $"ripples: after 2 s the ring is 2.5-5.5 m out (peak {ring:F4} m), nothing yet at 20 m ({far:F5})");
        Check(Math.Abs(f.Height(-4f, 0.25f) - f.Height(4f, 0.25f)) < 1e-4f && Math.Abs(f.Height(0.25f, 4f) - f.Height(4f, 0.25f)) < 2e-3f,
            "ripples: the ring is round (same height east, west and north)");
        double e0 = f.Energy();
        for (int k = 0; k < 600; k++) f.Step(1f / 60f);  // 10 s more
        Check(f.Energy() < e0 * 0.05, $"ripples: they die away (energy {f.Energy() / e0:P1} of what it was after 10 s)");

        // A wall of dry land at x = 3 m: nothing gets through it.
        var w = Pond((x, z) => x >= 6 && x <= 7 ? float.NaN : 0f);
        w.Poke(0, 0, 1.0f, 0.5f);
        float behind = 0f;
        for (int k = 0; k < 240; k++) { w.Step(1f / 60f); behind = Math.Max(behind, Math.Abs(w.Height(6f, 0.25f))); }
        Check(behind < 1e-6f, $"ripples: dry land stops them ({behind:E1} m behind the wall)");
        float echo = 0f;
        for (int k = 0; k < 30; k++) { w.Step(1f / 60f); echo = Math.Max(echo, Math.Abs(w.Height(1.5f, 0.25f))); }
        Check(echo > 0.001f, $"ripples: the shore throws them back ({echo:F4} m of echo)");

        // A fall: the pool (x > 2 m) lies 3 m below the lip: a ring on the lip stays up there.
        var fall = Pond((x, z) => x >= 4 ? -3f : 0f);
        fall.Poke(0, 0, 1.0f, 0.5f);
        float pool = 0f;
        for (int k = 0; k < 240; k++) { fall.Step(1f / 60f); pool = Math.Max(pool, Math.Abs(fall.Height(5f, 0.25f))); }
        Check(pool < 1e-6f, "ripples: a fall's lip and its pool don't share ripples");

        // Following the player: moving 10 cells east asks only about the 10 new columns.
        var m = Pond((x, z) => 0f);
        m.Recenter(5.2f, 0f);
        Check(m.WaitingCells == 10 * 128, $"ripples: moving 10 cells asks about 10 columns ({m.WaitingCells} cells)");

        // A river carries a bump downstream.
        var river = new RippleField(128, 0.5f);
        river.Recenter(0, 0);
        foreach (var (wx, wz, i) in river.Wanted(1 << 20)) river.SetCell(i, 0f, 2f, 2.0f, 0f);
        river.Poke(0, 0, 1.5f, 0.3f);
        river.Damping = 0f;
        for (int k = 0; k < 60; k++) river.Step(1f / 60f);
        float down = 0f, up = 0f;
        for (float r = 0.5f; r <= 6f; r += 0.25f) { down += Math.Abs(river.Height(r, 0.25f)); up += Math.Abs(river.Height(-r, 0.25f)); }
        Check(down > up * 1.3f, $"ripples: a river carries them downstream ({down:F3} below vs {up:F3} above)");
    }}
