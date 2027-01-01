// Nothing comes from nowhere (ADR-009): ships are built in yards out of the islands' own timber, iron and cloth, pirates
// have a purse and something they live off, the Marines a treasury, and recruits are people who leave a town. One step a
// game day, over the Ledger's regions (Regions) and the cargoes at sea (Transit), which the game hands in; without them
// (old tests) the order runs as it did. Numbers: data/order.json "harbour".

using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;

namespace Sim
{
    public sealed class HarbourConfig
    {
        public double PeoplePerFisher = 160, PeoplePerTrader = 600, SlipPeople = 2000, MaterialShare = 0.5, KeepStock = 0.2;
        public double[] Mix = { 0.5, 0.25, 0.25 };  // how a ship's materials split by value: timber, iron, cloth
        public double Meal = 60, SoldierPay = 80, Tax = 0.0015, Tribute = 0.0012, PriceShare = 0.6;
        public double RobChance = 0.05, CoastRob = 150, SinkChance = 0.3, StealChance = 0.08, StrandedDays = 45;
        public double ShotPerGun = 2.0, BallsPerIron = 10, ShotAFight = 0.25, Adrift = 0.004;  // iron a gun's shot takes, balls a unit makes, the share shot away in a battle, what the sea gives back a day
        public double ShellChance = 0.03, HouseTimber = 60, HousePeople = 0.5, TreasuryDays = 60;

        public static HarbourConfig Parse(JsonNode n)
        {
            var c = new HarbourConfig(); if (n == null) return c;
            double D(string k, double d) => n[k] == null ? d : n[k].GetValue<double>();
            c.PeoplePerFisher = D("people_per_fisher", c.PeoplePerFisher); c.PeoplePerTrader = D("people_per_trader", c.PeoplePerTrader);
            c.SlipPeople = D("people_per_slip", c.SlipPeople); c.MaterialShare = D("material_share", c.MaterialShare); c.KeepStock = D("keep_stock", c.KeepStock);
            c.Meal = D("meal", c.Meal); c.SoldierPay = D("soldier_pay", c.SoldierPay); c.Tax = D("tax", c.Tax); c.Tribute = D("tribute", c.Tribute);
            c.PriceShare = D("price_share", c.PriceShare); c.RobChance = D("rob_chance", c.RobChance); c.CoastRob = D("coast_rob", c.CoastRob);
            c.SinkChance = D("sink_chance", c.SinkChance); c.StealChance = D("steal_chance", c.StealChance); c.StrandedDays = D("stranded_days", c.StrandedDays);
            c.ShotPerGun = D("shot_per_gun", c.ShotPerGun); c.BallsPerIron = D("balls_per_iron", c.BallsPerIron); c.ShotAFight = D("shot_a_fight", c.ShotAFight); c.Adrift = D("adrift", c.Adrift);
            c.HouseTimber = D("house_timber", c.HouseTimber); c.ShellChance = D("shell_chance", c.ShellChance); c.HousePeople = D("house_people", c.HousePeople); c.TreasuryDays = D("treasury_days", c.TreasuryDays);
            return c;
        }
    }

    /// <summary>A ship on the stocks (or waiting for a slip).</summary>
    public sealed class Build
    {
        public string Ship = "sloop", For = "trade";  // trade, fish, player, crew:<id>, unit:<id>
        public double Done;  // days of work put in
        public string Short = "";  // the good the work waits for ("" = going on)
        public int Island;  // who gets it (fish, trade)
    }

    /// <summary>What an island has in the water and on the stocks.</summary>
    public sealed class Haven
    {
        public double Fishers, Traders, FishersFull, TradersFull;
        public bool Yard;
        public List<Build> Stocks = new();
        public int Ruins, Houses;  // houses shot to ruins, of how many
        public double Rebuilt;  // work done on the next one
        public int Mended;  // houses rebuilt since the game last asked
        public int Shelled;  // houses raiders brought down since the game last asked (which ones, it picks)
        public double Scale = 1.0;
        public long People0;  // the head count its fleet was made for
    }

    /// <summary>Something a crew did to the people of an island: they remember it (src/view/wrongs.gd).</summary>
    public sealed class Wrong
    {
        public int Island, Crew; public string Kind = "raid", Good = "", From = ""; public double Minutes;
    }

    public sealed partial class Order
    {
        public List<Wrong> Wrongs = new();  // since the game last asked
        readonly HashSet<int> _wrongToday = new();
        void Wronged(int island, Crew c, string kind, double now, string good = "", string from = "") { if (Regions[island].Population > 0 && (kind != "raid" || _wrongToday.Add(island))) Wrongs.Add(new Wrong { Island = island, Crew = c.Id, Kind = kind, Minutes = now, Good = good, From = from }); }

        public HarbourConfig H = new();
        public List<Region> Regions;  // by island index; null = the order runs without an economy (old tests)
        public List<Shipment> Transit;
        public List<Haven> Havens = new();
        public double Treasury;
        public double Sunk = -1.0;  // coins on the sea floor and in the ground (ADR-020): what goes down with a ship; divers, diggers and maps bring it up again
        public string PlayerNear = "";  // the island you are at: what happens there, happens before your eyes, not here

        bool Real => Regions != null && Havens.Count == Islands.Count;
        public static readonly string[] STUFF = { "timber", "iron", "cloth" };

        // ------------------------------------------------------------------ setting up

        /// <summary>The fleets, purses and yards a world starts with. yards = the islands with a shipyard.</summary>
        public void OpenHarbours(IEnumerable<int> yards, IList<int> houses = null)
        {
            var has = yards.ToHashSet(); Havens = new List<Haven>();
            for (int i = 0; i < Islands.Count; i++)
            {
                var h = new Haven { Yard = has.Contains(i), Houses = houses != null && i < houses.Count ? houses[i] : 0, People0 = Math.Max(Islands[i].Population, 1) };
                if (Regions != null && Regions[i].Population > 0) h.Scale = Math.Clamp(Islands[i].Population / (double)Regions[i].Population, 1e-4, 1.0); h.FishersFull = h.Fishers = Math.Max(1, Math.Round(Islands[i].Population / H.PeoplePerFisher)); h.TradersFull = h.Traders = Math.Max(1, Math.Round(Islands[i].Population / H.PeoplePerTrader));
                if (h.Yard)
                {
                    double x = Hash01((long)Seed, i, 901); string cls = x < 0.4 ? "dinghy" : x < 0.8 ? "sloop" : "cutter";
                    h.Stocks.Add(new Build { Ship = cls, For = cls == "dinghy" ? "fish" : "trade", Island = i, Done = C.Ships[cls].BuildDays * Hash01((long)Seed, i, 903) * 0.8 });
                }
                Havens.Add(h);
            }
            foreach (var c in Crews) if (c.Coins < 0.0) c.Coins = StartPurse(c);
            foreach (var u in Units) if (u.Hulls < 0) u.Hulls = Math.Max(C.Posts[u.Post].Ships, 1);
            foreach (var c in Crews) if (c.Shot < 0.0) c.Shot = FullShot(c.Ship);
            foreach (var u in Units) if (u.Shot < 0.0) u.Shot = FullShot(C.Posts[u.Post].Ship);
            if (Treasury <= 0.0) Treasury = Units.Sum(u => u.Crew) * H.SoldierPay * H.TreasuryDays;
            if (Sunk < 0.0) Sunk = Crews.Sum(c => Math.Max(c.Coins, 0.0)) * 0.5;  // (the wrecks of the years before this world begins)
        }

        double StartPurse(Crew c) => c.Members * H.Meal * (8.0 + 40.0 * Hash01((long)Seed, c.Id, 905)) * (1 + C.TierOrder.IndexOf(c.Tier) * 2.5);

        public double Need(string ship, string good)
        {   // units of a good a class of ship takes
            int k = Array.IndexOf(STUFF, good); var g = Market.Spec.Good(good); return k < 0 || g == null ? 0.0 : C.Ships[ship].Price * H.MaterialShare * H.Mix[k] / g.BasePrice;
        }

        public double HoldRoom(string ship) => ship == "" ? 0.0 : C.Ships[ship].Length * 8.0;
        static double Held(Crew c) => c.Hold.Values.Sum();

        // ------------------------------------------------------------------ the day

        void Harbour(Rng r, double now, List<OrderNews> made)
        {
            for (int i = 0; i < Islands.Count; i++) Count(i);
            Taxes(); _guard.Clear(); _wrongToday.Clear();
            Cargoes(r, now, made);
            foreach (var c in Crews) if (!c.Gone) Purse(r, c, now, made);
            for (int i = 0; i < Islands.Count; i++) { Yard(i, now, made); Rebuild(i, now, made); Fleet(i); }
            Navy(r, now, made); WashUp();
        }

        // ------------------------------------------------------------------ shot, and what the sea has

        /// <summary>The iron in a full shot locker.</summary>
        public double FullShot(string ship) => ship == "" || !C.Ships.TryGetValue(ship, out var s) ? 0.0 : s.Guns * H.ShotPerGun;

        /// <summary>A battle in the books: a part of the shot is on the sea floor.</summary>
        void Fired(Crew c) { double used = Math.Min(Math.Max(c.Shot, 0.0), FullShot(c.Ship) * H.ShotAFight); c.Shot -= used; Drown(-1, "iron", used); }
        void Fired(Unit u) { if (u.Hulls <= 0) return; double used = Math.Min(Math.Max(u.Shot, 0.0), FullShot(C.Posts[u.Post].Ship) * H.ShotAFight); u.Shot -= used; Drown(-1, "iron", used); }

        /// <summary>Iron for the shot locker out of an island's stores, never its own last: what it gave, and the price of it.</summary>
        (double, double) LayIn(int at, double want, double purse)
        {
            var g = Regions[at]; var spec = Market.Spec.Good("iron"); if (want < 1.0 || purse <= 0.0 || spec == null || g.Market == null || g.Population <= 0) return (0.0, 0.0);
            double keep = g.Population * spec.UsedPerPerson * spec.KeepDays * H.KeepStock, price = Math.Max(Market.Price(spec, g), 0.01), got = Math.Min(Math.Min(want, Math.Max(g.Market.GetValueOrDefault("iron") - keep, 0.0)), purse / price);
            g.Market["iron"] = g.Market.GetValueOrDefault("iron") - got; Give(at, got * price); return (got, got * price);
        }

        /// <summary>What the guns of a ship close up want to fire (balls): what she still has of them (-1 = nobody the books know).</summary>
        public int TakeShot(bool marine, int id, int balls)
        {
            double have; Crew c = null; Unit u = null; if (marine) { u = UnitById(id); have = u?.Shot ?? 0.0; if (u == null) return -1; } else { c = CrewById(id); have = c?.Shot ?? 0.0; if (c == null) return -1; }
            int got = Math.Clamp(balls, 0, (int)Math.Floor(Math.Max(have, 0.0) * H.BallsPerIron + 1e-6)); if (u != null) u.Shot -= got / H.BallsPerIron; else if (c != null) c.Shot -= got / H.BallsPerIron; return got;
        }

        /// <summary>The sea gives back a little of what went down: on some coast, every day.</summary>
        void WashUp()
        {
            foreach (var (good, units) in Drowned.ToList()) { double up = units < 1.0 ? units : units * H.Adrift; int i = (int)(Hash01((long)Seed, Day, good.Length + good[0] * 7, 951) * Islands.Count) % Islands.Count; if (good == "food") Regions[i].Food += up; else Stock(i, good, up); Drowned[good] = units - up; if (Drowned[good] < 1e-6) Drowned.Remove(good); }
        }

        /// <summary>Goods that are the order's: in the crews' holds, the shot lockers, on the sea floor.</summary>
        public Dictionary<string, double> AllGoods()
        {
            var all = new Dictionary<string, double>(Drowned); void Add(string g, double n) { if (n > 0) all[g] = all.GetValueOrDefault(g) + n; }
            foreach (var c in Crews) { foreach (var (g, n) in c.Hold) Add(g, n); Add("iron", c.Shot); }
            foreach (var u in Units) Add("iron", u.Shot); return all;
        }

        readonly Dictionary<int, double> _guard = new();  // Marine ships on patrol, by island, today

        /// <summary>The order's own head count follows the Ledger's (a test world shows only a part of the people: Scale).</summary>
        void Count(int i) => Islands[i].Population = (int)Math.Min(Math.Ceiling(Regions[i].Population * Havens[i].Scale), int.MaxValue);

        double Coins(int i) => Regions[i].Wealth * Math.Max(Regions[i].Population, 0);
        /// <summary>Takes coins from an island (never its last tenth): what it could give.</summary>
        double Take(int i, double coins)
        {
            return Regions[i].Pay(coins, 0.1);
        }
        /// <summary>Coins spent on an island. A hamlet can't take a crew's whole purse: it is spent in the nearest town.</summary>
        void Give(int i, double coins)
        {
            if (coins <= 0.0) return; if (Regions[i].Population < 500) foreach (int j in Islands[i].Near) if (Regions[j].Population >= 500) { i = j; break; }
            Regions[i].Put(coins);
        }
        void Stock(int i, string good, double units) { var m = Regions[i].Market; if (m != null) m[good] = (m.TryGetValue(good, out var s) ? s : 0.0) + units; }

        /// <summary>Crews and soldiers eat out of the stores of the island they lie at, as long as it has more than a few days for its own;
        /// else they live on what they fish.</summary>
        void Eaten(int i, double meals) { var g = Regions[i]; g.Food -= Math.Clamp(g.Food - g.Population * 8.0, 0.0, meals); }
        /// <summary>Goods in the water: a part drifts ashore, the rest lies on the sea floor (Drowned: so many units, by good).</summary>
        public void Drown(int i, string good, double units) { if (units <= 0.0) return; if (i < 0) { Drowned[good] = Drowned.GetValueOrDefault(good) + units; return; } Stock(i, good, units * 0.3); Drowned[good] = Drowned.GetValueOrDefault(good) + units * 0.7; }
        public readonly Dictionary<string, double> Drowned = new();
        /// <summary>Every coin of the order's own: the Marines' chest, the crews' purses, the sea floor.</summary>
        public double AllCoins => Treasury + Math.Max(Sunk, 0.0) + Crews.Sum(c => Math.Max(c.Coins, 0.0));

        /// <summary>People leave an island (to sea, to the Marines): how many there were to go.</summary>
        int Enlist(int i, int people)
        {
            var g = Regions[i]; int n = (int)Math.Min(people, Math.Max(g.Population - 1, 0)); if (g.Population == 1 && people > 0) n = 1; g.People(g.Population - n); Count(i); return n;
        }
        void Home(int i, int people) { Regions[i].People(Regions[i].Population + people); Count(i); }

        void Taxes()
        {
            var held = new HashSet<int>(); foreach (var c in Crews) if (!c.Gone && c.Tier == "ruler") foreach (int i in c.Region) if (Islands[i].Control == c.Faction) held.Add(i);
            double enough = Units.Sum(u => u.Crew) * H.SoldierPay * H.TreasuryDays * 1.5, rate = H.Tax * Math.Clamp(2.0 - Treasury / Math.Max(enough, 1.0), 0.03, 1.0);  // (a full chest: lighter taxes)
            for (int i = 0; i < Islands.Count; i++) if (!held.Contains(i)) Treasury += Take(i, Coins(i) * rate);
        }

        // ------------------------------------------------------------------ pirates

        static bool Robber(OrderConfig.Nature n) => n.Robs || n.Raids;

        /// <summary>Real cargoes, taken by real crews: whoever lies off either end of the route and lives off it. Marines there
        /// make it harder. What happens near you is left to what you can see.</summary>
        void Cargoes(Rng r, double now, List<OrderNews> made)
        {
            var index = new Dictionary<string, int>(); for (int i = 0; i < Islands.Count; i++) index[Islands[i].Id] = i;
            var off = new Dictionary<int, List<Crew>>(); foreach (var c in Crews) if (!c.Gone && c.Ship != "" && c.To < 0 && Robber(C.Natures[c.Nature]) && !c.Corsair && Held(c) < HoldRoom(c.Ship) * 0.6) { if (!off.TryGetValue(c.Location, out var l)) off[c.Location] = l = new List<Crew>(); l.Add(c); }
            var guard = _guard; foreach (var u in Units) if (u.Officer.Status == "alive" && u.Hulls > 0 && u.To < 0 && ModeOf(u, Day) == "patrol") { int w = WatersOf(u, Day); guard[w] = guard.GetValueOrDefault(w) + 1; }
            if (Transit == null) return;
            foreach (var s in Transit)
            {
                if (s.Robbed || s.From == PlayerNear || s.To == PlayerNear || !index.TryGetValue(s.From, out int a) || !index.TryGetValue(s.To, out int b)) continue;
                foreach (int i in new[] { a, b })
                {
                    if (!off.TryGetValue(i, out var l) || l.Count == 0) continue;
                    double chance = H.RobChance * Math.Min(l.Count / 40.0, 1.0) * 1.6 / (1.0 + guard.GetValueOrDefault(i) * 0.4); if (r.Float() >= chance) continue;
                    var c = l[(int)(r.Float() * l.Count)]; double room = HoldRoom(c.Ship) - Held(c), got = Math.Min(s.Amount, room); if (got <= 0) continue;
                    c.Hold[s.Good] = c.Hold.GetValueOrDefault(s.Good) + got; c.Captain.Honour *= 1.04; c.Doing = "robbing"; s.Robbed = true; s.By = c.Name; Drown(i, s.Good, s.Amount - got); s.Amount = 0.0; Wronged(b, c, "cargo", Math.Max(s.Arrive, now), s.Good, Islands[a].Name);
                    c.Captain.Write(now, $"took a {s.Good} ship off {Islands[i].Name}"); if (c.Tier != "small") Say(made, i, now, "battle", $"{c.Name} took a {s.Good} ship off {Islands[i].Name}.");
                    break;
                }
            }
        }

        /// <summary>A crew's day in coins: they eat, they do what they live off, they sell what they hold, they mend or replace
        /// their ship, or they break up.</summary>
        void Purse(Rng r, Crew c, double now, List<OrderNews> made)
        {
            var n = C.Natures[c.Nature]; int at = c.Location; bool moored = c.To < 0; var land = Regions[at];
            c.Coins = Math.Max(c.Coins, 0.0); c.Owed += c.Members * H.Meal; double eat = Math.Min(c.Coins, c.Owed); c.Coins -= eat; c.Owed -= eat; Give(at, eat); Eaten(at, c.Members);  // (what they eat is paid for where they are, or owed there)
            if (c.Ship == "") { Stranded(r, c, now, made); if (c.Gone) return; }
            else if (moored)
            {
                if (Held(c) > 0.0 && (!AtSea(c, Day) || Held(c) > HoldRoom(c.Ship) * 0.6)) Fence(c, at);
                if (c.Hull >= 0.5 && c.Hull < 0.97 && land.Population > 0 && land.Market != null)
                {   // smaller wounds are patched by their own hands wherever they lie, with timber they buy there
                    double part = Math.Min(1.0 - c.Hull, 0.04), wood = Need(c.Ship, "timber") * part * 0.5, cost = wood * Market.Price("timber", land);
                    if (land.Market.GetValueOrDefault("timber") > wood * 10.0 && c.Coins > cost * 3.0) { land.Market["timber"] -= wood; c.Coins -= cost; Give(at, cost); c.Hull += part; }
                }
                if (c.Hull < 0.5 && Havens[at].Yard && land.Population > 0)
                {   // laid up for repairs: timber and coins for the part that is broken
                    double part = Math.Min(1.0 - c.Hull, 0.15), wood = Need(c.Ship, "timber") * part, cost = C.Ships[c.Ship].Price * H.PriceShare * part * 0.5;
                    c.Doing = "refitting"; if (land.Market != null && land.Market.GetValueOrDefault("timber") > wood && c.Coins > cost) { land.Market["timber"] -= wood; c.Coins -= cost; Give(at, cost); c.Hull = Math.Min(c.Hull + part, 1.0); }
                }
                else if (c.Tier == "ruler" && c.Region.Count > 0 && !AtSea(c, Day)) { c.Doing = "tribute"; foreach (int i in c.Region) c.Coins += Take(i, Coins(i) * H.Tribute); }
                else if (Robber(n) && !c.Corsair)
                {
                    bool out_ = AtSea(c, Day); double full = c.Members * H.Meal * 30.0;
                    c.Doing = !out_ && c.Coins > full ? "spending" : !out_ && c.Coins > c.Members * H.Meal * 6.0 && _guard.GetValueOrDefault(at) > 0 ? "lying low" : n.Raids && !out_ ? "raiding" : "robbing";
                    if (c.Doing is "robbing" or "raiding" && (Islands[at].Id != PlayerNear || c.Doing == "robbing")) { c.Coins += Take(at, c.Members * H.CoastRob * (0.3 + 1.4 * r.Float())); if (c.Doing == "raiding" && Islands[at].Id != PlayerNear && Hash01((long)Seed, Day, c.Id, 941) < 0.4) { Wronged(at, c, "raid", now); Shell(c, at, now, made); } }
                }
                else if (c.Corsair) { c.Doing = "hunting pirates"; double pay = Math.Min(c.Members * H.SoldierPay * 1.5, Math.Max(Treasury, 0.0)); Treasury -= pay; c.Coins += pay; }
                else if (c.Nature == "adventurer" && r.Float() < 0.5) { c.Doing = "treasure"; if (r.Float() < 0.06) c.Coins += RaiseSunk(c.Members * H.Meal * (10 + 50 * r.Float())); }
                else Trade(c, at);
                if (c.Owed > 0 && !Robber(n) && r.Float() < 0.05 && Hash01((long)Seed, c.Id, 911) < 0.5) { c.Nature = "greedy"; c.Captain.Nature = "greedy"; c.Captain.Write(now, "hungry, turned to robbing"); }
            }
            else if (c.Doing == "" || c.Doing == "refitting") c.Doing = "sailing";
            if (moored && c.Ship != "" && c.Shot < FullShot(c.Ship) * 0.7) { var (iron, paid) = LayIn(at, FullShot(c.Ship) - c.Shot, c.Coins * 0.2); c.Shot += iron; c.Coins -= paid; }
            double plenty = c.Members * H.Meal * 45.0; if (moored && c.Coins > plenty) { double spent = (c.Coins - plenty) * 0.12; c.Coins -= spent; Give(at, spent); }  // drink, clothes, the crew's shares
            // hungry men leave; what is left of a crew that can't go on goes home
            if (c.Owed > c.Members * H.Meal * 5.0 && moored && r.Float() < 0.2)
            {
                int go = Math.Max(1, c.Members / 6); c.Members -= go; Home(at, go); c.Owed *= 0.7;
                if (c.Members < Math.Max(C.Tiers[c.Tier].CrewMin / 2, 2)) { c.Gone = true; Say(made, at, now, "order", $"{c.Name} are no more: broke and hungry, they broke up on {Islands[at].Name}."); return; }
            }
            // a bigger ship, ordered like anyone orders one
            string want = C.Tiers[c.Tier].Ship;
            if (c.Ship != "" && c.Ship != want && C.Ships[want].Price > C.Ships[c.Ship].Price && c.Coins > C.Ships[want].Price * H.PriceShare && moored) Lay(want, "crew:" + c.Id, at, c);
        }

        /// <summary>Robbed goods sold cheap on the quay: they are in the island's market again.</summary>
        void Fence(Crew c, int at)
        {
            foreach (var (good, units) in c.Hold.ToList())
            {
                var g = Market.Spec.Good(good); if (g == null) continue; double price = Market.Price(g, Regions[at]) * 0.6, paid = Take(at, units * price), sold = price > 0 ? paid / price : units;
                Stock(at, good, sold); c.Coins += paid; c.Hold[good] = units - sold; if (c.Hold[good] < 1.0) c.Hold.Remove(good);
            }
        }

        /// <summary>Honest enough: they carry goods from where they are cheap to where they go next.</summary>
        void Trade(Crew c, int at)
        {
            c.Doing = "running goods"; var m = Regions[at].Market; if (m == null || Held(c) > 0.0 || c.Coins <= 0) return;
            var g = Market.Spec.Goods.Where(x => Market.Price(x, Regions[at]) < x.BasePrice).OrderBy(x => Market.Price(x, Regions[at]) / x.BasePrice).FirstOrDefault(); if (g == null) return;
            double price = Market.Price(g, Regions[at]), n = Math.Min(Math.Min(HoldRoom(c.Ship) * 0.8, c.Coins * 0.5 / price), m.GetValueOrDefault(g.Id) * 0.1); if (n < 1.0) return;
            m[g.Id] -= n; c.Coins -= n * price; Give(at, n * price); c.Hold[g.Id] = n;
        }

        /// <summary>A crew without a ship: they buy one, steal one, or give it up.</summary>
        void Stranded(Rng r, Crew c, double now, List<OrderNews> made)
        {
            c.Doing = "stranded"; if (c.Ashore < 0) c.Ashore = now; int at = c.Location;
            var n = C.Natures[c.Nature]; string want = C.Tiers[c.Tier].Ship;
            if (Robber(n) && Havens[at].Traders >= 1 && Islands[at].Id != PlayerNear && r.Float() < H.StealChance)
            {
                Havens[at].Traders--; Float(c, "sloop"); Wronged(at, c, "stolen", now); Say(made, at, now, "order", $"{c.Name} stole a trading ship from the harbour of {Islands[at].Name}."); return;
            }
            string id = "crew:" + c.Id; bool ordered = Havens.Any(h => h.Stocks.Any(b => b.For == id));
            if (!ordered) { string can = c.Coins > C.Ships[want].Price * H.PriceShare ? want : c.Coins > C.Ships["sloop"].Price * H.PriceShare ? "sloop" : ""; if (can != "") Lay(can, id, at, c); }
            else c.Doing = "waiting for a ship";
            if (!ordered && now - c.Ashore > H.StrandedDays * 1440.0) { c.Gone = true; Say(made, at, now, "order", $"{c.Name} never found another ship. They have gone home."); }
        }

        void Float(Crew c, string ship) { c.Ship = ship; c.Hull = 1.0; c.Ashore = -1; c.Doing = "sailing"; }

        /// <summary>What a crew leaves behind when it ends: its people go ashore, its ship is a trader's now, its coins are spent there.</summary>
        void Settle(Crew c)
        {
            if (!Real || c.Settled) return; c.Settled = true; int at = c.Location;
            if (c.Captain.Status != "captured") Home(at, Math.Max(c.Members - 1, 0));
            if (c.Ship != "") Havens[at].Traders++; if (c.Coins > 0) Give(at, c.Coins); foreach (var (good, units) in c.Hold) Stock(at, good, units); if (c.Shot > 0) Stock(at, "iron", c.Shot); c.Hold.Clear(); c.Coins = c.Shot = 0;
            foreach (var h in Havens) h.Stocks.RemoveAll(b => b.For == "crew:" + c.Id);
        }

        /// <summary>After a sea fight: what the loser had goes to the winner, both are damaged, and some ships go down.</summary>
        void Spoils(Rng r, Crew loser, Crew winner, double now, List<OrderNews> made)
        {
            if (!Real) return; if (winner != null) { Fired(loser); Fired(winner); }
            if (winner != null) { double coins = Math.Max(loser.Coins, 0) * 0.6; loser.Coins -= coins; winner.Coins += coins; foreach (var (good, units) in loser.Hold.ToList()) { double take = Math.Min(units, Math.Max(HoldRoom(winner.Ship) - Held(winner), 0)); winner.Hold[good] = winner.Hold.GetValueOrDefault(good) + take; loser.Hold[good] = units - take; } winner.Hull -= 0.05 + 0.2 * r.Float(); if (winner.Hull <= 0.05) winner.Hull = 0.05; }
            loser.Hull -= 0.2 + 0.4 * r.Float();
            if (loser.Ship != "" && !loser.Gone && (loser.Hull <= 0 || r.Float() < H.SinkChance)) Wreck(loser, now, made, "");
        }

        void Wreck(Crew c, double now, List<OrderNews> made, string how)
        {
            if (c.Ship == "") return; c.Ship = ""; foreach (var (good, units) in c.Hold) Drown(c.Location, good, units); c.Hold.Clear(); Drown(-1, "iron", c.Shot); c.Shot = 0; c.Hull = 0; c.To = -1; c.Ashore = now; if (c.Coins > 0) { Sunk = Math.Max(Sunk, 0.0) + c.Coins * 0.6; c.Coins *= 0.4; } c.Doing = "stranded";
            if (c.Tier != "small") Say(made, c.Location, now, "battle", $"The ship of {c.Name} went down off {Islands[c.Location].Name}{how}. The crew swam ashore.");
        }

        // ------------------------------------------------------------------ the yards

        int NearestYard(int from)
        {
            int best = -1; double near = double.MaxValue; for (int i = 0; i < Havens.Count; i++) if (Havens[i].Yard && Regions[i].Population > 0) { double d = Dist(from, i) + Havens[i].Stocks.Count * 4000.0; if (d < near) { near = d; best = i; } } return best;
        }

        /// <summary>Lays a ship down (or puts it in the queue) at the nearest yard. payer = the crew that pays; null = already paid.</summary>
        public bool Lay(string ship, string who, int from, Crew payer = null)
        {
            int y = NearestYard(from); if (y < 0) return false; if (who != "trade" && who != "fish" && Havens.Any(h => h.Stocks.Any(b => b.For == who))) return false;
            if (payer != null) { double cost = C.Ships[ship].Price * H.PriceShare; payer.Coins -= cost; Give(y, cost); }
            var b = new Build { Ship = ship, For = who, Island = from }; var l = Havens[y].Stocks; if (who == "trade" || who == "fish") l.Add(b); else l.Insert(Math.Min(1, l.Count), b); return true;  // (ordered and paid for: next after what is on the slip)
        }

        public int Slips(int i) => Havens[i].Yard ? 1 + (int)(Regions[i].Population / H.SlipPeople) : 0;

        void Yard(int i, double now, List<OrderNews> made)
        {
            var h = Havens[i]; if (!h.Yard || h.Stocks.Count == 0) return; var g = Regions[i]; if (g.Population <= 0 || g.Market == null) { foreach (var b in h.Stocks) b.Short = "hands"; return; }
            int slips = Slips(i); bool dry = false; string lack = "";
            for (int k = 0; k < Math.Min(slips, h.Stocks.Count); k++)
            {
                var b = h.Stocks[k]; double days = C.Ships[b.Ship].BuildDays; b.Short = "";
                foreach (var good in STUFF)
                {
                    var spec = Market.Spec.Good(good); if (spec == null) continue; double keep = g.Population * spec.UsedPerPerson * spec.KeepDays * H.KeepStock;
                    if (g.Market.GetValueOrDefault(good) - Need(b.Ship, good) / days < keep) { b.Short = good; lack = good; dry = true; break; }
                }
                if (b.Short != "") continue;
                foreach (var good in STUFF) g.Market[good] = g.Market.GetValueOrDefault(good) - Need(b.Ship, good) / days; b.Done += 1.0;
            }
            if (dry && Hash01((long)Seed, Day, i, 921) < 0.2) Say(made, i, now, "crisis", $"The shipyard of {Islands[i].Name} stands still: there is no {lack} to be had.");
            for (int k = h.Stocks.Count - 1; k >= 0; k--) if (h.Stocks[k].Done >= C.Ships[h.Stocks[k].Ship].BuildDays && h.Stocks[k].For is not ("player" or "navy")) { var b = h.Stocks[k]; h.Stocks.RemoveAt(k); Launch(b, i, now, made); }
        }

        void Launch(Build b, int at, double now, List<OrderNews> made)
        {
            if (b.For == "fish") { Havens[b.Island].Fishers++; return; } if (b.For == "trade") { Havens[b.Island].Traders++; return; }
            int id = int.Parse(b.For.Substring(b.For.IndexOf(':') + 1));
            if (b.For[0] == 'c')
            {
                var c = CrewById(id); if (c == null || c.Gone) { Havens[at].Traders++; return; }
                if (c.Ship != "") Havens[at].Traders++;  // (the old one is sold)
                Float(c, b.Ship); if (c.To < 0) { c.Location = at; c.Visited[at] = now; } Say(made, at, now, "order", $"A new {C.Ships[b.Ship].Label.ToLowerInvariant()} was launched at {Islands[at].Name} for {c.Name}.");
            }
            else { var u = UnitById(id); if (u == null) Havens[at].Traders++; else { u.Hulls++; Say(made, at, now, "order", $"A Marine {C.Ships[b.Ship].Label.ToLowerInvariant()} was launched at {Islands[at].Name}."); } }
        }

        /// <summary>An island short of boats orders them, if it can pay; and tells the Ledger how many it has.</summary>
        void Fleet(int i)
        {
            var h = Havens[i]; var g = Regions[i]; double size = Math.Clamp(g.Population * h.Scale / h.People0, 0.0, 2.0); double fish = h.FishersFull * size, trade = h.TradersFull * size;
            int comingF = 0, comingT = 0; foreach (var o in Havens) foreach (var b in o.Stocks) if (b.Island == i) { if (b.For == "fish") comingF++; else if (b.For == "trade") comingT++; }
            if (g.Population > 20 && Hash01((long)Seed, Day, i, 923) < 0.5)
            {
                string what = h.Fishers + comingF < fish * 0.98 ? "fish" : h.Traders + comingT < trade * 0.98 ? "trade" : ""; int room = Math.Max(2, (int)(fish * 0.05));
                if (what != "" && comingF + comingT < room) { string ship = what == "fish" ? "dinghy" : "sloop"; double cost = C.Ships[ship].Price * H.PriceShare; if (Coins(i) * 0.1 > cost && Lay(ship, what, i)) { int y = NearestYard(i); double paid = Take(i, cost); Give(Math.Max(y, 0), paid); } }
            }
            g.Boats = fish <= 0 ? 0.0 : Math.Clamp(h.Fishers / fish, 0.0, 1.0); g.Ships = h.Traders; g.Homes = h.Houses <= 0 ? 1.0 : Math.Clamp(1.0 - h.Ruins / (double)h.Houses, 0.0, 1.0);
        }

        void Rebuild(int i, double now, List<OrderNews> made)
        {
            var h = Havens[i]; if (h.Ruins <= 0) return; var g = Regions[i]; if (g.Population < 5 || g.Market == null || g.Market.GetValueOrDefault("timber") < H.HouseTimber) return;
            g.Market["timber"] -= H.HouseTimber; h.Rebuilt += 1.0 + g.Population / 4000.0; while (h.Rebuilt >= 4.0 && h.Ruins > 0) { h.Rebuilt -= 4.0; h.Ruins--; h.Mended++; }
            if (h.Ruins == 0) Say(made, i, now, "order", $"The last ruin on {Islands[i].Name} has been rebuilt.");
        }

        // ------------------------------------------------------------------ the Marines

        void Navy(Rng r, double now, List<OrderNews> made)
        {
            double pay = Units.Sum(u => u.Crew) * H.SoldierPay; bool broke = Treasury < pay; double share = pay > 0 ? Math.Min(Treasury / pay, 1.0) : 0.0; Treasury -= pay * share; foreach (var u in Units) { Give(WatersOf(u, Day), u.Crew * H.SoldierPay * share); Eaten(WatersOf(u, Day), u.Crew); }
            if (broke && Hash01((long)Seed, Day, 931) < 0.1) Say(made, Hq, now, "crisis", "The Marines' pay is late: the World Government's chest is empty.");
            foreach (var u in Units)
            {
                var p = C.Posts[u.Post]; int full = Math.Max(p.Ships, 1);
                if (u.Crew < p.Crew && !broke && r.Float() < 0.5) u.Crew += Enlist(u.Main, Math.Clamp(p.Crew / 20, 1, p.Crew - u.Crew));
                if (broke && u.Crew > 1 && r.Float() < 0.05) { u.Crew--; Home(u.Main, 1); }  // unpaid: some walk home
                if (u.Hulls > 0 && u.To < 0 && !broke && u.Shot < FullShot(p.Ship) * 0.7) { var (iron, paid) = LayIn(u.Main, FullShot(p.Ship) - u.Shot, Treasury * 0.01); u.Shot += iron; Treasury -= paid; }
                if (u.Hurt > 0.02 && u.Hulls > 0 && u.To < 0 && !broke)
                {   // shot at: laid up a day at a time, with their island's timber and the World Government's coins
                    double part = Math.Min(u.Hurt, 0.12), wood = Need(p.Ship, "timber") * part, price = C.Ships[p.Ship].Price * H.PriceShare * part * 0.5; var m = Regions[u.Main].Market;
                    if (m != null && m.GetValueOrDefault("timber") > wood && Treasury > price) { m["timber"] -= wood; Treasury -= price; Give(u.Main, price); u.Hurt -= part; }
                }
                if (u.Hulls >= full || u.Crew <= 0) continue; string id = "unit:" + u.Id, ship = u.Hulls > 0 && p.Escort != null && p.Escort != "" ? p.Escort : p.Ship; double cost = C.Ships[ship].Price * H.PriceShare;
                if (Treasury > cost + pay * 5.0 && !Havens.Any(h => h.Stocks.Any(b => b.For == id)) && Lay(ship, id, u.Main)) { Treasury -= cost; Give(Math.Max(NearestYard(u.Main), 0), cost); }
            }
        }

        // ------------------------------------------------------------------ what you do, close up

        /// <summary>A fishing boat or a trader of this island is on the bottom.</summary>
        public void BoatLost(int island, bool fisher) { if (island < 0 || island >= Havens.Count) return; var h = Havens[island]; if (fisher) h.Fishers = Math.Max(h.Fishers - 1, 0); else h.Traders = Math.Max(h.Traders - 1, 0); if (Real) { Regions[island].Ships = h.Traders; } }

        /// <summary>Your guns or your deck beat a crew: `coins` were taken, and she is sunk, or taken as a prize.</summary>
        public void Shipwreck(int crew, double now) { var c = CrewById(crew); if (c != null && !c.Gone) Wreck(c, now, News, ""); }

        /// <summary>Coins found on the sea floor or in the ground: never more than went down.</summary>
        public double RaiseSunk(double coins) { double got = Math.Floor(Math.Clamp(coins, 0.0, Math.Max(Sunk, 0.0) * 0.25)); Sunk -= got; return got; }

        /// <summary>The Marines' chest pays (what it can) or is paid.</summary>
        public double Spend(double coins) { double got = Math.Floor(Math.Clamp(coins, 0.0, Math.Max(Treasury, 0.0))); Treasury -= got; return got; }

        /// <summary>A ship somebody gave up is the island's again.</summary>
        public void BoatGained(int island, bool fisher) { if (island < 0 || island >= Havens.Count) return; var h = Havens[island]; if (fisher) h.Fishers++; else h.Traders++; if (Real) Regions[island].Ships = h.Traders; }

        /// <summary>One of a unit's ships is gone, and her share of the shot with her.</summary>
        /// <summary>shotToo: her share of the shot goes down with her (false = it stays in her, she was taken).</summary>
        public void UnitShipLost(int unit, bool shotToo = true) { var u = UnitById(unit); if (u == null) return; if (shotToo && u.Hulls > 0) { double part = Math.Max(u.Shot, 0.0) / u.Hulls; u.Shot -= part; Drown(-1, "iron", part); } u.Hulls = Math.Max(u.Hulls - 1, 0); }

        /// <summary>A ship for an officer of theirs (you): one of the Marines' own of that class, out of a unit's hands (the yard builds that unit
        /// another), else she is laid down. island: who gets `cost` for building her (-1 = nobody: she was there). How: "hull", "laid", "" = not now.</summary>
        public (string How, int Island, double Cost) OfficerShip(string ship, int near)
        {
            double cost = C.Ships[ship].Price * H.PriceShare; if (Treasury < cost * 2.0) return ("", -1, 0.0);
            var u = Units.Where(x => x.Hulls > 0 && (C.Posts[x.Post].Ship == ship || C.Posts[x.Post].Escort == ship && x.Hulls > 1)).OrderBy(x => x.Officer.Id == PlayerId ? 1 : 0).ThenBy(x => near < 0 ? 0.0 : Dist(x.Main, near)).FirstOrDefault();
            if (u != null) { u.Hulls--; return ("hull", -1, 0.0); }
            int y = NearestYard(near < 0 ? Hq : near); if (y < 0 || !Lay(ship, "navy", near < 0 ? Hq : near)) return ("", -1, 0.0);
            Treasury -= cost; return ("laid", y, cost);
        }

        /// <summary>The ship laid down for you is off the slip: her class, "" = not yet.</summary>
        public string OfficerShipReady()
        {
            foreach (var h in Havens) { var b = h.Stocks.FirstOrDefault(x => x.For == "navy" && x.Done >= C.Ships[x.Ship].BuildDays); if (b != null) { h.Stocks.Remove(b); return b.Ship; } }
            return "";
        }

        /// <summary>A house shot to a ruin: part of those who lived in it are dead (`already` of them were seen to die and are booked one by one).
        /// Returns how many in all. A quarter of its beams can be used again (the rest is firewood and dust).</summary>
        public int HouseRuined(int island, int already = 0)
        {
            if (!Real || island < 0 || island >= Havens.Count) return 0; var h = Havens[island]; var g = Regions[island]; h.Ruins++; double share = g.Population / (double)Math.Max(h.Houses - h.Ruins + 1, 1);
            int dead = (int)Math.Min(Math.Max(Math.Ceiling(share * H.HousePeople) - already, 0.0), g.Population); g.People(g.Population - dead); dead += already; Count(island); Stock(island, "timber", H.HouseTimber); g.Homes = h.Houses <= 0 ? 1.0 : Math.Clamp(1.0 - h.Ruins / (double)h.Houses, 0.0, 1.0); g.Mood = Math.Max(g.Mood - 0.05, 0.0); return dead;
        }

        /// <summary>A crew that raids with guns now and then brings a house down (ADR-023: laws 5 and 7). Never what is before your eyes.</summary>
        void Shell(Crew c, int at, double now, List<OrderNews> made)
        {
            var h = Havens[at]; if (c.Ship == "" || c.Members < 12 || h.Ruins > 1 + h.Houses / 12 || h.Houses - h.Ruins < 3 || Hash01((long)Seed, Day, c.Id, 947) >= H.ShellChance) return;
            int dead = HouseRuined(at); h.Shelled++; Say(made, at, now, "battle", $"The guns of {c.Name} brought down a house on {Islands[at].Name}. {dead} died in it.");
        }

        /// <summary>What was seen of a ship's planks close up goes into the books: share = what is left of her (0..1).</summary>
        public void ShipHurt(bool marine, int id, double share)
        {
            share = Math.Clamp(share, 0.05, 1.0); if (marine) { var u = UnitById(id); if (u != null) u.Hurt = 1.0 - share; } else { var c = CrewById(id); if (c != null && !c.Gone && c.Ship != "") c.Hull = share; }
        }

        /// <summary>A ship on the slip was wrecked: some of what went into her can be used again, the rest is lost.</summary>
        public void Matchwood(int island, Build b)
        {
            if (!Real) return; double done = Math.Clamp(b.Done / Math.Max(C.Ships[b.Ship].BuildDays, 1), 0.0, 1.0);
            foreach (var good in STUFF) { double units = Need(b.Ship, good) * done; Stock(island, good, units * 0.4); Drowned[good] = Drowned.GetValueOrDefault(good) + units * 0.6; }
        }

        /// <summary>Everybody who is left in the world: on the islands, in the crews, in the Marines.</summary>
        public long Souls => (Real ? Regions.Sum(g => Math.Max(g.Population, 0)) : Islands.Sum(i => (long)i.Population)) + Crews.Where(c => !c.Gone).Sum(c => (long)c.Members) + Units.Where(u => u.Officer.Status == "alive").Sum(u => (long)u.Crew);

        static readonly Dictionary<string, string> DOING = new()
        {
            ["robbing"] = "robbing traders", ["raiding"] = "raiding the towns", ["tribute"] = "taking tribute", ["running goods"] = "running goods", ["treasure"] = "looking for treasure", ["refitting"] = "patching up their ship",
            ["hunting pirates"] = "hunting other pirates", ["stranded"] = "stranded without a ship", ["waiting for a ship"] = "waiting for a ship to be built", ["sailing"] = "on their way", ["spending"] = "spending what they took", ["lying low"] = "lying low from the Marines",
        };
        public string DoingText(Crew c) => c.To >= 0 ? $"bound for {Islands[c.To].Name}" : DOING.GetValueOrDefault(c.Doing, "on their way") + $" at {Islands[c.Location].Name}";

        // ------------------------------------------------------------------ saving

        JsonNode SaveHarbour() => new JsonObject
        {
            ["treasury"] = Treasury, ["sunk"] = Sunk, ["drowned"] = new JsonObject(Drowned.Select(kv => new KeyValuePair<string, JsonNode>(kv.Key, kv.Value))),
            ["havens"] = new JsonArray(Havens.Select(h => (JsonNode)new JsonObject
            {
                ["f"] = h.Fishers, ["t"] = h.Traders, ["ff"] = h.FishersFull, ["tf"] = h.TradersFull, ["ruins"] = h.Ruins, ["rebuilt"] = h.Rebuilt, ["mended"] = h.Mended, ["shelled"] = h.Shelled, ["p0"] = h.People0,
                ["stocks"] = new JsonArray(h.Stocks.Select(b => (JsonNode)new JsonArray(b.Ship, b.For, b.Done, b.Short, b.Island)).ToArray()),
            }).ToArray()),
        };

        void LoadHarbour(JsonNode n)
        {
            if (n == null || n["havens"] is not JsonArray a || a.Count != Havens.Count) return; double D(JsonNode x) => x.GetValue<double>(); Treasury = Math.Max(D(n["treasury"]), 0); if (n["sunk"] != null) Sunk = D(n["sunk"]);
            Drowned.Clear(); if (n["drowned"] is JsonObject wet) foreach (var kv in wet) if (Market.Spec.Good(kv.Key) != null || kv.Key == "food") Drowned[kv.Key] = Math.Max(D(kv.Value), 0.0);
            for (int i = 0; i < a.Count; i++)
            {
                var h = Havens[i]; var o = a[i]; h.Fishers = Math.Max(D(o["f"]), 0); h.Traders = Math.Max(D(o["t"]), 0); h.FishersFull = D(o["ff"]); h.TradersFull = D(o["tf"]); h.Ruins = Math.Max(Int(o["ruins"]), 0); h.Rebuilt = D(o["rebuilt"]); h.Mended = Int(o["mended"]); h.Shelled = o["shelled"] == null ? 0 : Int(o["shelled"]); h.People0 = Math.Max((long)D(o["p0"]), 1);
                h.Stocks = o["stocks"].AsArray().Select(b => new Build { Ship = b[0].GetValue<string>(), For = b[1].GetValue<string>(), Done = D(b[2]), Short = b[3].GetValue<string>(), Island = Math.Clamp(Int(b[4]), 0, Islands.Count - 1) }).Where(b => C.Ships.ContainsKey(b.Ship)).ToList();
            }
        }
    }
}
