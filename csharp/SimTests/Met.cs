// The laws about the people you have met (ADR-023: 4, 7, 9, 10): csharp/Sim/Met.cs. `ONLY=met dotnet run --project csharp/SimTests`.
using System;
using System.Collections.Generic;
using System.Linq;
using Sim;

static partial class Program
{
    static PopulationSpec MetSpec(int count = 600)
    {
        var spec = new PopulationSpec { FirstNames = new[] { "Ana", "Bo", "Cy" }, LastNames = new[] { "Hook", "Reef" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed", "aggression", "kindness" }, FamilyChance = 0.3 };
        spec.Roles["fisher"] = new RoleSpec { Coins = new[] { 3000.0, 3000 }, Produces = "fish", Wage = 20 };
        spec.Roles["guard"] = new RoleSpec { Coins = new[] { 3000.0, 3000 }, Wage = 100 };
        spec.Roles["trader"] = new RoleSpec { Coins = new[] { 9000.0, 9000 }, Wage = 100 };
        foreach (var (name, x) in new[] { ("Ash", 0.0), ("Elm", 8000.0) })
        {
            var isl = new IslandSpec { Name = name, Count = count, Roles = Enumerable.Repeat("fisher", 12).Concat(new[] { "guard", "trader" }).ToArray() };
            var st = new Settlement { Island = name, X = x, Z = 0, Radius = 200, Height = 5 };
            for (int k = 0; k < 80; k++) st.Spots.Add((x + (k % 10) * 20 - 100, k / 10 * 20 - 80));
            isl.Settlements.Add(st);
            spec.Islands.Add(isl);
        }
        return spec;
    }

    static Dictionary<string, Region> MetLand() => new[] { "Ash", "Elm" }.ToDictionary(n => n, n => { var r = new Region { Id = n, Name = n, Population = 600, Food = 9000, Wealth = 3000 }; Market.SetUp(r); return r; });

    static Person MeetOne(Population pop, string island, string role, Func<Person, bool> fit = null)
    {
        var p = pop.Islands.First(i => i.Name == island).All.First(x => x.Role == role && !x.Known && (fit == null || fit(x)));
        pop.Know(p);
        p.Memory.Remember("helped_me", "player", 30.0);
        p.Memory.Entries[^1].Minutes = 480;
        var k = pop.Keeping(p);
        k.LastTalk = k.LastSeen = k.At = 480;
        return p;
    }

    static void MetPeople()
    {
        // A jump of time is lived, not skipped (audit P4): the same person over five days, in ten-minute steps and in one.
        (double Coins, double Fish, int Meals) Five(bool jump, bool met, string role)
        {
            var pop = Population.Generate(4, MetSpec());
            var land = MetLand();
            var rng = new GodotRng(3);
            pop.Step(480, 1.0 / 6.0, rng, land, null, new List<Person>());
            Person p;
            if (met) p = MeetOne(pop, "Ash", role);
            else { p = pop.Islands[0].All.First(x => x.Role == role && !x.Known); pop.Know(p); p.LastUpdate = 480; p.Memory.Remember("x", "player", 1.0); }
            p.Traits["aggression"] = 0.0; p.Traits["kindness"] = 1.0;
            double region0 = land["Ash"].Purse;
            int meals = 0;
            double end = 480 + 5 * 1440 + 360;  // (arrives at two in the afternoon: working)
            if (jump) meals = pop.Step(end, (end - 480) / 60.0, rng, land, null, new List<Person>()).Count(e => e.Kind == "meal" && (string)e.First(kv => kv.Key == "who").Value == p.Id);
            else for (double m = 490; m <= end; m += 10) meals += pop.Step(m, 1.0 / 6.0, rng, land, null, new List<Person>()).Count(e => e.Kind == "meal" && (string)e.First(kv => kv.Key == "who").Value == p.Id);
            return (p.Coins, p.Goods.Get("fish"), meals);
        }
        foreach (bool met in new[] { true, false })
        {
            var slow = Five(false, met, "guard");
            var quick = Five(true, met, "guard");
            Check(slow.Meals == 6 && quick.Meals == 6 && Math.Abs(slow.Coins - quick.Coins) < Math.Max(slow.Coins, 600) * 0.3,
                $"five days at once are five days lived ({(met ? "somebody you met" : "a name in the books")}): {quick.Meals} meals and {quick.Coins:F0} coins, step by step {slow.Meals} and {slow.Coins:F0}");
        }
        Check(Living.WorkHours(0, 1440, 8) == 9 && Living.WorkHours(600, 660, 8) == 1 && Living.WorkHours(1200, 1320, 8) == 0 && Living.WorkHours(0, 7200, 7) == 45, "hours at work: ten a day less the noon meal, none at night");

        // Law 9: thirty days away, and they are still themselves.
        var world = Population.Generate(4, MetSpec());
        var lands = MetLand();
        lands["Ash"].Market["iron"] = 100;
        var dice = new GodotRng(8);
        world.Step(480, 1.0 / 6.0, dice, lands, null, new List<Person>());
        var you = MeetOne(world, "Ash", "fisher");
        world.Pinned.Add(you.Row);  // (one of your quests: nothing in the books takes them)
        world.SetHome(you, 40, 40, 5);
        var kept = you.Kept;
        kept.Weapon = ""; kept.WeaponAt = 480;
        kept.Health = 12; kept.HealthMax = 60;
        kept.Extra = new byte[] { 1, 2, 3 };
        you.Goods.Set("keepsake", 1.0);
        string job = you.Role, called = you.RealName;
        double now = 480;
        var places = new HashSet<(int, int)>();
        bool asleep = false, foundAsleep = false, closing = false, onTheWay = false;
        double hurtAfterDay = 0, hungriest = 0, least = 1;
        void Days(double d)
        {
            for (double end = now + d * 1440; now < end;)
            {
                now += 10;
                world.Step(now, 1.0 / 6.0, dice, lands, null, new List<Person>());
                var (x, z, doing) = world.WhereAt(you, now);
                places.Add(((int)Math.Round(x / 5), (int)Math.Round(z / 5)));
                if (Math.Abs(x - 40) + Math.Abs(z - 40) > 1 && Math.Abs(x - you.WorkX) + Math.Abs(z - you.WorkZ) > 1) onTheWay = true;
                if (doing == "sleep") { asleep = true; foundAsleep |= world.Nearby(40, 40, 60, 8, 7.0, null).FirstOrDefault() == you; }
                closing |= kept.Health > 12 && kept.Health < 60;
                hungriest = Math.Max(hungriest, kept.Hunger); least = Math.Min(least, kept.Hunger);
            }
        }
        Days(1); hurtAfterDay = kept.Health;
        Check(closing && hurtAfterDay < 0, $"their wounds close while you are away, little by little, as fast as beside you: whole after a day");
        Check(kept.Weapon == "", "a blade you took from them stays taken");
        Check(asleep && foundAsleep, "at night they lie at home, and that is where you find them (they come before any stranger)");
        Check(places.Count > 6 && onTheWay, $"their day takes them through the streets: home, work and all the way between ({places.Count} spots)");
        Check(hungriest > 0.3 && least < 0.2, $"they get hungry and eat ({least:F2} .. {hungriest:F2})");
        Days(29);
        Check(you.Known && you.Island == "Ash" && you.Role == job && you.RealName == called && you.HomeX == 40 && kept == you.Kept && kept.Extra.Length == 3 && you.Goods.Get("keepsake") == 1.0 && you.Memory.HasAbout("helped_me", "player") && kept.Health < 0,
            "thirty days on: the same name, trade, home, things and memory of you, and whole again");
        Check(kept.Weapon == null && you.LifeLog.Count > 0, "...and they bought another blade, out of the island's iron");

        // Law 10: what has to do with you wears off, for people without a body too; not for those you need.
        var small = MeetOne(world, "Ash", "fisher", p => p.Family.Count == 0);
        small.Memory.Entries.Clear(); small.Memory.Remember("chatted_with_me", "player", 2.0); small.Memory.Entries[^1].Minutes = now;
        world.Pinned.Add(small.Row);  // (while the days run, no death or voyage by chance)
        var pinned = MeetOne(world, "Ash", "fisher", p => p.Family.Count == 0 && p != small);
        pinned.Memory.Entries.Clear(); world.Pinned.Add(pinned.Row);
        Days(15);
        Check(small.Memory.HasAbout("chatted_with_me", "player"), "two weeks after a chat they still know it");
        Days(12);
        Check(!small.Memory.HasAbout("chatted_with_me", "player"), "...after four they don't, though they have no body near you");
        Check(small.Known, "you still know them, so they are still themselves");
        world.Unmeet(small); world.Unmeet(pinned); world.Pinned.Remove(small.Row);
        Days(1.2);
        Check(!small.Known && small.Kept == null && pinned.Known, "once you have forgotten them too, a face in the crowd again; not those your quests need");

        // Law 3: nobody is on another island at once.
        var pop2 = Population.Generate(4, MetSpec());
        var lands2 = MetLand();
        pop2.Step(480, 1.0 / 6.0, dice, lands2, null, new List<Person>());
        int ash0 = pop2.Islands[0].All.Count, elm0 = pop2.Islands[1].All.Count;
        var mover = MeetOne(pop2, "Ash", "fisher");
        pop2.Follow(new List<(string, string, int)> { ("Ash", "Elm", ash0 - 60) }, new Dictionary<string, int> { ["Ash"] = 60, ["Elm"] = elm0 + ash0 - 60 }, 490);
        var fate = pop2.Fates.FirstOrDefault(f => f.Row == mover.Row);
        double way = pop2.Sail("Ash", "Elm");
        Check(mover.Island == "Elm" && mover.TravelTo == "Elm" && Math.Abs(mover.ArriveAt - 490 - way) < 1 && fate != null && fate.Kind == "left" && pop2.Islands[1].All.Count == elm0 + ash0 - 60,
            $"people with a name leave with the others now, by ship: {way / 1440:F1} days, counted where they are going");
        Check(!pop2.Nearby(mover.HomeX, mover.HomeZ, 60, 400).Any(p => p.TravelTo != ""), "nobody meets them while they are on the water");
        for (double m = 500; m < 490 + way + 60; m += 30) pop2.Step(m, 0.5, dice, lands2, null, new List<Person>());
        Check(mover.TravelTo == "" && mover.Island == "Elm" && pop2.Fates.Any(f => f.Row == mover.Row && f.Kind == "landed") && mover.LifeLog.Any(l => l.Text.Contains("landed")), "...and they land when the ship is in");

        // Laws 7 and 10: the dead of the books are people with names too, and a long game's lists stay bounded.
        var pop3 = Population.Generate(4, MetSpec(200));
        var r3 = new GodotRng(5);
        var names = pop3.Islands[0].All.Take(40).ToList();
        foreach (var p in names) { pop3.Know(p, false, false); pop3.Keeping(p).LastTalk = 1; }
        pop3.Pinned = new HashSet<int> { names[0].Row };
        for (int day = 1; day <= 200; day++)
            pop3.Follow(new List<(string, string, int)>(), new Dictionary<string, int> { ["Ash"] = day % 2 == 0 ? 200 : 180, ["Elm"] = day % 2 == 0 ? 180 : 200 }, day * 1440.0);
        Check(pop3.Fates.Count(f => f.Kind == "died") > 5 && !pop3.Dead.Contains(names[0].Row), $"those you met can die while you are away, as anybody can ({pop3.Fates.Count(f => f.Kind == "died")} of 40 in 200 bad days), but not one a quest of yours needs");
        Check(pop3.People.Count < 1000 && pop3.BornOn.Count < 600 && pop3.Dead.Count < 700, $"200 days of births and deaths: {pop3.People.Count} rows, {pop3.BornOn.Count} born, {pop3.Dead.Count} dead on the lists (it was 4000 of each)");
        var twin = Population.Generate(4, MetSpec(200));
        twin.Replay(pop3.BornOn, pop3.Moved, pop3.Dead, pop3.Reborn);
        Check(twin.People.Select(p => p.Id + p.Island + p.RealName + p.HomeX).SequenceEqual(pop3.People.Select(p => p.Id + p.Island + p.RealName + p.HomeX)) && twin.Islands.Zip(pop3.Islands).All(z => z.First.All.Count == z.Second.All.Count), "a save plays all of it back: the same people in the same rows");
        Check(pop3.Reborn.Count > 0 && pop3.RowOf("bg_" + pop3.Reborn.Keys.First()) == -1, "somebody born into an old row is not taken for the one who had it");

        // What it costs: a thousand people met, on the tick's thread.
        var big = Population.Generate(4, MetSpec(3000));
        foreach (var p in big.Islands[0].All.Take(1000).ToList()) { big.Know(p, false, false); var k = big.Keeping(p); k.LastTalk = 1; k.At = 480; }
        var land4 = MetLand();
        big.Step(480, 1.0 / 6.0, r3, land4, null, new List<Person>());
        var watch = System.Diagnostics.Stopwatch.StartNew();
        for (double m = 490; m < 490 + 1440; m += 10) big.StepMet(m, r3, land4);
        Check(watch.Elapsed.TotalMilliseconds / 144 < 12.0, $"a thousand people you met, a step: {watch.Elapsed.TotalMilliseconds / 144:F2} ms (off the game's thread)");
    }
}
