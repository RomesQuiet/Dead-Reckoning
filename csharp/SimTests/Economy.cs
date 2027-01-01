// ADR-021: the whole world's money, all the books together (Ledger, Factions, Market, the crowd, the order): not a coin more or less,
// islands stay in balance by themselves, a ruined one grows back. LOUD=1 prints how it goes. ONLY=economy runs just this.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using Sim;

static partial class Program
{
    sealed class Little
    {
        public List<Region> Reg = new(); public Order O; public List<Shipment> Sea = new(); public Population Pop; public List<Faction> Fac;
        public FactionConfig Cfg; public Dictionary<string, Port> Ports = new(); public Dictionary<string, Region> ByName; public GodotRng Dice = new(77); public double Now; public int Births;
        public double Coins => Reg.Sum(r => r.Purse + r.Estate) + Fac.Sum(f => f.Wealth) + O.AllCoins + Pop.AllCoins();

        public void Days(int n)
        {
            const int A = 3;  // steps a day
            for (int k = 0; k < n * A; k++)
            {
                Now += 1440.0 / A;
                var moves = Ledger.Step(Reg, 1.0 / A, Now); Sim.Factions.Step(Fac, Reg, 1.0 / A, Now, Dice, Cfg); O.Advance(Now, 77, 0, false);
                Market.Step(Reg, Pop.Shares, 1.0 / A, Now, Sea, Ports);
                Pop.Follow(moves.Select(m => (Reg.First(r => r.Id == m.From).Name, Reg.First(r => r.Id == m.To).Name, (int)m.People)).ToList(), Reg.ToDictionary(r => r.Name, r => (int)r.Population), Now);
                foreach (var r in Reg) r.Flow = 0; var food = Reg.Select(r => r.Food).ToList(); Pop.Step(Now, 24.0 / A, Dice, ByName, null, new List<Person>()); Pop.Dues.Clear(); for (int i = 0; i < Reg.Count; i++) Reg[i].Food = food[i];  // (here the rows work on the very regions; food stays the Ledger's, as in the game)
            }
        }
        public string Line(string w) => $"  {w}: coins {Coins / 1e6:F3}M  people {Reg.Sum(r => r.Population)}  a head {Reg.Where(r => r.Population > 0).Average(r => r.Wealth):F0} (least {Reg.Where(r => r.Population > 0).Min(r => r.Wealth):F0}, most {Reg.Max(r => r.Wealth):F0})  in pockets {Pop.Islands.Sum(i => i.Purse) / Math.Max(Pop.Islands.Sum(i => i.Strangers), 1):F0}  traders {Pop.Islands.SelectMany(i => i.Traders).DefaultIfEmpty().Average(t => t?.Coins ?? 0):F0}  food {Reg.Where(r => r.Population > 0).Average(Ledger.Stock):F1}  mood {Reg.Average(r => r.Mood):F2}  gov {Fac[0].Wealth / 1e6:F2}M navy {Fac[1].Wealth / 1e6:F2}M chest {O.Treasury / 1e6:F2}M sea {O.Sunk / 1e6:F2}M crews {O.Crews.Count}/{O.Crews.Sum(c => Math.Max(c.Coins, 0)) / 1e6:F2}M timber {Reg.Average(r => Market.Price("timber", r)):F0} iron {Reg.Average(r => Market.Price("iron", r)):F0} cloth {Reg.Average(r => Market.Price("cloth", r)):F0}\n      where: islands {Reg.Sum(r => r.Purse) / 1e6:F1} estate {Reg.Sum(r => r.Estate) / 1e6:F1} others {Fac.Skip(2).Sum(f => f.Wealth) / 1e6:F1} crowd {Pop.Islands.Sum(i => i.Purse) / 1e6:F1} known {Pop.Islands.Sum(i => i.Known.Count)}/{Pop.Islands.SelectMany(i => i.Known).Sum(p => p.Coins) / 1e6:F1} traders {Pop.Islands.Sum(i => i.Traders.Count)}/{Pop.Islands.SelectMany(i => i.Traders).Sum(p => p.Coins) / 1e6:F1} ruled {string.Join(",", Reg.GroupBy(r => r.Control).Select(g => g.Key + g.Count()))} soldiers {O.Units.Sum(u => u.Crew)}";
    }

    static Little LittleWorld()
    {
        string dir = AppContext.BaseDirectory; while (!System.IO.File.Exists(System.IO.Path.Combine(dir, "data/goods.json"))) dir = System.IO.Path.GetDirectoryName(dir);
        JsonNode J(string f) => JsonNode.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(dir, f)));
        double[] Two(JsonNode n) => n.AsArray().Select(x => x.GetValue<double>()).ToArray(); double D(JsonNode n) => n.GetValue<double>();
        var goods = J("data/goods.json"); Market.Spec = new MarketSpec();
        foreach (var kv in goods["goods"].AsObject()) Market.Spec.Goods.Add(new GoodSpec { Id = kv.Key, Name = kv.Value["name"].GetValue<string>(), MadeBy = kv.Value["made_by"].GetValue<string>(), BasePrice = D(kv.Value["base_price"]), MadePerWorker = D(kv.Value["made_per_worker"]), UsedPerPerson = D(kv.Value["used_per_person"]), KeepDays = D(kv.Value["keep_days"]) });
        const int N = 18; var w = new Little(); var r = new Rng(11); w.O = MakeOrder(N, 1100); foreach (var p in w.O.C.Posts.Values) p.Crew = Math.Max(p.Crew / 20, 1); foreach (var u in w.O.Units) u.Crew = Math.Max(u.Crew / 20, 1);  // (as many soldiers for its people as in the real game: 1.6%)
         var roles = J("data/worldgen.json")["roles"];
        for (int i = 0; i < N; i++)
        {
            var isl = w.O.Islands[i]; isl.Id = "gen_" + i; long pop = i % 6 == 0 ? 90 : i % 4 == 0 ? 3000 : 900; isl.Population = (int)pop;
            w.Reg.Add(new Region { Id = isl.Id, Name = isl.Name, Population = pop, FoodRate = r.Range(0.95, 1.3), Food = pop * 12, Wealth = r.Range(500, 4000), Mood = 0.65, Room = pop * 1.3, Biome = "" });
            w.Ports[isl.Id] = new Port { X = isl.X, Z = isl.Z, Radius = isl.Radius };
        }
        foreach (var g in w.Reg) Market.SetUp(g);
        var f = J("data/factions.json"); string[] S(JsonNode n) => n.AsArray().Select(x => x.GetValue<string>()).ToArray(); int[] I(JsonNode n) => n.AsArray().Select(x => x.GetValue<int>()).ToArray();
        w.Cfg = new FactionConfig { Kingdoms = I(f["kingdoms"]), PirateCrews = I(f["pirate_crews"]), KingdomIslands = I(f["kingdom_islands"]), PirateAdjectives = S(f["pirate_adjectives"]), PirateNouns = S(f["pirate_nouns"]), RebelWords = S(f["rebel_words"]),
            Tax = D(f["tax"]), TaxMood = D(f["tax_mood"]), Recruit = D(f["recruit"]), Upkeep = D(f["upkeep"]), RaidChance = D(f["raid_chance"]), HuntChance = D(f["hunt_chance"]), AnnexChance = D(f["annex_chance"]), RebelRecruit = D(f["rebel_recruit"]), RecruitCost = D(f["recruit_cost"]),
            WorldTax = D(f["world_tax"]), TaxFree = D(f["tax_free"]), ReliefShare = D(f["relief_share"]), Reserve = D(f["reserve"]) };
        foreach (var kv in f["kinds"].AsObject()) if (kv.Value is JsonObject k) w.Cfg.Kinds[kv.Key] = new FactionConfig.Kind { Label = k["label"].GetValue<string>(), Colors = k["color"] is JsonArray a ? S(a) : new[] { k["color"].GetValue<string>() }, Strength = Two(k["strength"]), Wealth = Two(k["wealth"]) };
        foreach (var kv in f["relations"].AsObject()) if (kv.Value is JsonArray || kv.Value.GetValueKind() == System.Text.Json.JsonValueKind.Number) w.Cfg.Relations[kv.Key] = kv.Value is JsonArray ? Two(kv.Value) : new[] { D(kv.Value) };
        w.Fac = Sim.Factions.Create(5, w.O.Islands.Select(i => (i.Id, i.X, i.Z)).ToList(), w.Reg.ToDictionary(x => x.Id), w.Cfg, new[] { "A" }, new[] { "B" });
        w.O.Regions = w.Reg; w.O.Transit = w.Sea; w.O.OpenHarbours(Enumerable.Range(0, N).Where(i => w.Reg[i].Population > 500), Enumerable.Repeat(60, N).ToList());
        var spec = new PopulationSpec { FirstNames = new[] { "A" }, LastNames = new[] { "B" }, Models = new string[0], Colors = new string[0], TraitNames = new[] { "greed" } };
        foreach (var kv in roles.AsObject()) if (kv.Value is JsonObject o) spec.Roles[kv.Key] = new RoleSpec { Coins = Two(o["coins"]), Wage = D(o["wage"]), Produces = o["produces"]?.GetValue<string>() ?? "" };
        var mix = new[] { "fisher", "fisher", "farmer", "woodcutter", "miner", "weaver", "trader", "hermit", "thug", "navigator" }.Where(x => spec.Roles.ContainsKey(x)).ToArray();
        for (int i = 0; i < N; i++) { var s = new IslandSpec { Name = w.Reg[i].Name, Count = (int)w.Reg[i].Population, Roles = mix }; s.Settlements.Add(new Settlement { Island = w.Reg[i].Name, X = w.O.Islands[i].X, Z = w.O.Islands[i].Z, Radius = 50, Height = 5 }); spec.Islands.Add(s); }
        w.Pop = Population.Generate(3, spec); w.ByName = w.Reg.ToDictionary(x => x.Name); return w;
    }

    static void Economy()
    {
        var old = Market.Spec; bool loud = Environment.GetEnvironmentVariable("LOUD") != null; var clock = System.Diagnostics.Stopwatch.StartNew(); var w = LittleWorld(); double all = w.Coins; long people = w.Reg.Sum(r => r.Population);
        void Say(string t) { if (loud) Console.WriteLine(w.Line(t)); }
        Say("start");
        foreach (int d in new[] { 1, 4, 25, 60, 90, 180 }) { w.Days(d); Say($"+{d}"); }
        Check(Math.Abs(w.Coins / all - 1) < 1e-6, $"economy: a year, and not a coin more or less ({all:F0} -> {w.Coins:F0})");
        var lives = w.Reg.Where(r => r.Population > 0).ToList(); double mean = lives.Average(r => r.Wealth);
        Check(mean > 700 && lives.Count(r => r.Wealth > 300) > lives.Count * 0.85 && lives.Max(r => r.Wealth) < mean * 6, $"economy: islands stay in balance ({lives.Min(r => r.Wealth):F0} to {lives.Max(r => r.Wealth):F0} coins a head, {mean:F0} on average)");
        Check(w.Reg.Sum(r => r.Population) > people * 0.85 && w.Reg.Sum(r => r.Population) < people * 1.4 && lives.Average(Ledger.Stock) > 5, $"economy: people live ({people} -> {w.Reg.Sum(r => r.Population)}), with {lives.Average(Ledger.Stock):F0} days of food");
        // ruin: half its people dead, purse, food and goods gone (to the sea floor)
        var a = w.Reg[1]; double was = a.Wealth; long folk = a.Population; void Ruin(Region r) { double gone = r.Pay(1e18, 0.97); w.O.Sunk += gone; r.Food = 0; foreach (var g in r.Market.Keys.ToList()) r.Market[g] = 0; }
        Ruin(a); a.People(a.Population / 2); w.Days(3); double low = a.Wealth, mood = a.Mood; if (loud) Console.WriteLine($"  ruined {a.Name} ({a.Control}): {was:F0} -> {low:F0} a head, mood {mood:F2}, {a.Population} of {folk}");
        int t30 = -1; long least = a.Population; for (int d = 0; d < 360; d += 10) { w.Days(10); least = Math.Min(least, a.Population); if (loud && d % 40 == 0) Console.WriteLine($"    day {d + 13}: {a.Wealth:F0} a head, food {Ledger.Stock(a):F1}, mood {a.Mood:F2}, people {a.Population}, iron {Market.Price("iron", a):F0}"); if (t30 < 0 && a.Wealth > mean * 0.5 && Ledger.Stock(a) > 5) t30 = d + 13; }
        Check(low < was * 0.55 && t30 > 5 && t30 < 300, $"economy: an island that is ruined is poor, and on its feet again by itself ({was:F0} -> {low:F0} coins a head, half the usual after {t30} days)");
        Check(a.Population > least && a.Population > folk * 0.55, $"economy: ...and people come back ({folk} -> {least} -> {a.Population})");
        // a third of the world at once
        var many = w.Reg.Where((r, i) => i % 3 == 0 && r.Population > 0).ToList(); foreach (var r in many) Ruin(r); w.Days(2); Say("a third in ruins"); double hurt = many.Average(r => r.Wealth); w.Days(300); Say("+300"); Check(many.Count(r => r.Population > 0 && Ledger.Stock(r) > 4 && r.Mood > 0.5 && r.Wealth > 200) >= many.Count * 0.6, $"economy: a third of the world in ruins climbs back: {many.Count(r => r.Population > 0 && Ledger.Stock(r) > 4 && r.Mood > 0.5 && r.Wealth > 200)} of {many.Count} fed and content again ({hurt:F0} -> {many.Where(r => r.Population > 0).Average(r => r.Wealth):F0} a head)");
        // everybody on one island dead: settlers
        var dead = w.Reg[2]; dead.People(0); w.Days(120); Check(dead.Population > 0, $"economy: an island where nobody was left is settled again ({dead.Population} people, {dead.Wealth:F0} coins a head)");
        Check(Math.Abs(w.Coins / all - 1) < 1e-6, $"economy: after all that, still every coin ({all:F0} -> {w.Coins:F0}) [{clock.Elapsed.TotalSeconds:F0} s]");
        Market.Spec = old;
    }
}
