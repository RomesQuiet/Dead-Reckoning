// The bridge to the world order (csharp/Sim/Order.cs, ADR-005): the game hands it the islands once, steps it with
// the clock, asks who is near, what a notice board shows, who the notables are; saves it as one (zipped) string.

using Godot;
using Godot.Collections;
using System.Collections.Generic;
using System.Linq;

public partial class OrderBridge : RefCounted
{
    Sim.Order _order;
    /// <summary>The world order. Whoever asks while its day is being worked out on the other thread waits for it (at most some 50 ms).</summary>
    Sim.Order _o { get { _day?.Wait(); return _order; } set => _order = value; }
    System.Threading.Tasks.Task<List<Sim.OrderNews>> _day;

    public bool Ready => _o != null;

    public void Create(long seed, Array islands, Array rulers, string configText, Dictionary names, int hq, double minutes)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var isl = new List<Sim.OrderIsland>();
        foreach (var v in islands)
        {
            var d = v.AsGodotDictionary();
            isl.Add(new Sim.OrderIsland
            {
                Id = d["id"].AsString(), Name = d["name"].AsString(), X = d["x"].AsDouble(), Z = d["z"].AsDouble(), Radius = d["radius"].AsDouble(),
                Population = d["population"].AsInt32(), Kingdom = d["kingdom"].AsBool(), Control = d["control"].AsString(),
            });
        }
        var rl = new List<(string, int, string, string)>();
        foreach (var v in rulers)
        {
            var d = v.AsGodotDictionary();
            rl.Add((d["faction"].AsString(), d["home"].AsInt32(), d["name"].AsString(), d["leader"].AsString()));
        }
        _o = Sim.Order.Create((ulong)seed, isl, rl, Sim.OrderConfig.Parse(configText), Strings(names, "first_names"), Strings(names, "female_first_names"),
            Strings(names, "last_names"), hq, minutes);
    }

    static List<string> Strings(Dictionary d, string key) => d.ContainsKey(key) ? d[key].AsGodotArray().Select(x => x.AsString()).ToList() : new List<string>();

    /// <summary>Who controls / which islands are kingdoms now (factions change it).</summary>
    public void SetControl(int island, string control, bool kingdom)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        _o.Islands[island].Control = control;
        _o.Islands[island].Kingdom = kingdom;
    }

    public Array Advance(double minutes, long rngState, double playerHonour, bool playerMarine)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        return Told(_o.Advance(minutes, (ulong)rngState, playerHonour, playerMarine));
    }

    static Array Told(List<Sim.OrderNews> news)
    {
        var out_ = new Array();
        // (thousands of crews: only what an island hears comes over, three things a day and every war: world_gen._order_news)
        var told = new System.Collections.Generic.Dictionary<(int, long), int>();
        foreach (var n in news.OrderBy(n => n.Kind == "war" ? 0 : n.Kind == "battle" ? 1 : 2))
        {
            var key = (n.Island, (long)(n.Minutes / 1440.0));
            told.TryGetValue(key, out int before);
            if (before >= 3 && n.Kind != "war")
                continue;
            told[key] = before + 1;
            out_.Add(new Dictionary { { "island", n.Island }, { "kind", n.Kind }, { "text", n.Text }, { "minutes", n.Minutes } });
        }
        return out_;
    }

    /// <summary>ADR-009: the order's day over the Ledger's own islands and the cargoes at sea; both are written back. Nothing is
    /// copied while the day has not turned (this is asked every heartbeat).</summary>
    public Array AdvanceWorld(double minutes, long rngState, double playerHonour, bool playerMarine, Dictionary regions, Array transit, string near)
    {
        if (!BeginDay(minutes, rngState, playerHonour, playerMarine, regions, transit, near))
            return new Array();
        return EndDay(regions);
    }

    List<Sim.Region> _list;
    List<Sim.Shipment> _sea;
    List<Dictionary> _seaBooks;

    /// <summary>Starts the order's day on another thread. false = the day has not turned. Then EndDay once DayDone (world_gen._live_order).</summary>
    public bool BeginDay(double minutes, long rngState, double playerHonour, bool playerMarine, Dictionary regions, Array transit, string near)
    {
        if ((long)(minutes / 1440.0) <= _o.Day || !SaveDone)  // (not while an autosave reads it: a moment later)
            return false;
        _list = _o.Islands.Select(i => LedgerBridge.ToRegion(regions[i.Id].AsGodotDictionary())).ToList();
        foreach (var r in _list)
            Sim.Market.SetUp(r);
        _was = _list.Select(r => (r.Population, r.Purse, r.Estate, new System.Collections.Generic.Dictionary<string, double>(r.Market))).ToList();
        _food = _list.Select(r => r.Food).ToList();
        _seaBooks = transit.Select(v => v.AsGodotDictionary()).ToList();
        _sea = _seaBooks.Select(MarketBridge.FromDict).ToList();
        (_o.Regions, _o.Transit, _o.PlayerNear) = (_list, _sea, near);
        _drawLast = _drawHalf = null;
        var o = _order;
        _day = System.Threading.Tasks.Task.Run(() => o.Advance(minutes, (ulong)rngState, playerHonour, playerMarine));
        return true;
    }

    System.Collections.Generic.List<(long, double, double, System.Collections.Generic.Dictionary<string, double>)> _was;
    System.Collections.Generic.List<double> _food;
    public double AllCoins => _o.AllCoins;
    /// <summary>[pirates, soldiers] at sea and in the posts.</summary>
    public long[] Hands() => new[] { _o.Crews.Where(c => !c.Gone).Sum(c => (long)c.Members), _o.Units.Sum(u => (long)u.Crew) };

    /// <summary>A crew sails for an island of its own accord (bounty hunters): false = it has no ship or is on its way already.</summary>
    public bool SendCrew(int id, int to, double minutes)
    {
        var c = _o.CrewById(id);
        if (c == null || c.Gone || c.To >= 0 || to < 0) return false;
        _drawLast = _drawHalf = null;
        return _o.Send(c, to, minutes);
    }

    /// <summary>Does this crew lie at that island now? (A voyage that is over by the clock ends here, not at midnight.)</summary>
    public bool CrewAt(int id, int island, double minutes)
    {
        var c = _o.CrewById(id);
        if (c == null || c.Gone) return false;
        if (c.To >= 0 && minutes >= c.Arrive) { c.Location = c.To; c.To = -1; c.Visited[c.Location] = minutes; _drawLast = _drawHalf = null; }
        return c.To < 0 && c.Location == island;
    }

    public bool DayDone => _day == null || _day.IsCompleted;

    /// <summary>What the day brought: written back into the regions and the cargoes at sea; returns the news.</summary>
    public Array EndDay(Dictionary regions)
    {
        if (_day == null)
            return new Array();
        var news = Told(_day.Result);
        _day = null;
        _drawLast = _drawHalf = null;
        for (int i = 0; i < _list.Count; i++)
        {
            var d = regions[_o.Islands[i].Id].AsGodotDictionary();
            var r = _list[i];
            // what the day changed, on top of whatever happened meanwhile (it was worked out on another thread: fares, wages and sales went on)
            var (people0, purse0, estate0, market0) = _was[i];
            long people = System.Math.Max(d["population"].AsInt64() + r.Population - people0, 0);
            double purse = d["wealth"].AsDouble() * d["population"].AsInt64() + r.Purse - purse0;
            d["estate"] = LedgerBridge.Get(d, "estate", 0.0).AsDouble() + r.Estate - estate0 + (people == 0 ? purse : 0.0);
            d["population"] = people; d["wealth"] = people > 0 ? purse / people : 0.0; d["mood"] = r.Mood;
            var stocks = LedgerBridge.Get(d, "market", new Dictionary()).AsGodotDictionary();
            foreach (var kv in r.Market)
                stocks[kv.Key] = System.Math.Max(LedgerBridge.Get(stocks, kv.Key, 0.0).AsDouble() + kv.Value - market0.GetValueOrDefault(kv.Key), 0.0);
            d["market"] = stocks; d["food"] = System.Math.Max(d["food"].AsDouble() + r.Food - _food[i], 0.0);
            d["boats"] = r.Boats; d["homes"] = r.Homes; d["ships"] = r.Ships;
        }
        for (int i = 0; i < _sea.Count; i++)
            if (_sea[i].Robbed)
            {
                var d = _seaBooks[i];
                d["robbed"] = true; d["by"] = _sea[i].By; d["amount"] = _sea[i].Amount;
            }
        return news;
    }

    /// <summary>The fleets and yards a world starts with: yards = island indices with a shipyard, houses = how many each island has.</summary>
    public void OpenHarbours(Array yards, Array houses, Dictionary regions)
    {
        _o.Regions = _o.Islands.Select(i => LedgerBridge.ToRegion(regions[i.Id].AsGodotDictionary())).ToList();
        _o.OpenHarbours(yards.Select(v => v.AsInt32()), houses.Select(v => v.AsInt32()).ToList());
    }

    /// <summary>What crews did to islanders since last asked: [{island, crew, name, captain, kind, minutes, good, from}].</summary>
    public Array TakeWrongs()
    {
        var out_ = new Array();
        foreach (var w in _o.Wrongs)
        {
            var c = _o.CrewById(w.Crew);
            if (c != null)
                out_.Add(new Dictionary { { "island", w.Island }, { "crew", w.Crew }, { "name", c.Name }, { "captain", c.Captain.Name }, { "kind", w.Kind }, { "minutes", w.Minutes }, { "good", w.Good }, { "from", w.From } });
        }
        _o.Wrongs.Clear();
        return out_;
    }

    /// <summary>What an island has in the water and on the stocks.</summary>
    public Dictionary Haven(int island)
    {
        if (island < 0 || island >= _o.Havens.Count)
            return new Dictionary();
        var h = _o.Havens[island];
        var stocks = new Array();
        foreach (var b in h.Stocks)
            stocks.Add(new Dictionary { { "ship", b.Ship }, { "for", b.For }, { "owner", Owner(b.For) }, { "share", System.Math.Clamp(b.Done / _o.C.Ships[b.Ship].BuildDays, 0, 1) }, { "short", b.Short },
                { "days", System.Math.Max(_o.C.Ships[b.Ship].BuildDays - b.Done, 0) } });
        return new Dictionary { { "fishers", h.Fishers }, { "traders", h.Traders }, { "fishers_full", h.FishersFull }, { "traders_full", h.TradersFull }, { "yard", h.Yard }, { "slips", _o.Slips(island) },
            { "stocks", stocks }, { "ruins", h.Ruins }, { "houses", h.Houses } };
    }

    string Owner(string who)
    {
        if (who.StartsWith("crew:"))
            return _o.CrewById(int.Parse(who.Substring(5)))?.Name ?? "";
        return who.StartsWith("unit:") ? "the Marines" : who == "fish" ? "the fishermen" : who == "trade" ? "a trader" : who == "player" ? "you" : "";
    }

    public double Need(string ship, string good) => _o.Need(ship, good);
    public double Treasury => _o.Treasury;
    /// <summary>A ship for an officer of the Marines (you): {how: "hull" = one of theirs, "laid" = being built, "" = not now; island, cost: the yard's
    /// island that earns it, for the caller to pay in}.</summary>
    public Dictionary OfficerShip(string ship, int near)
    {
        _drawLast = _drawHalf = null;
        var (how, island, cost) = _o.OfficerShip(ship, near);
        return new Dictionary { { "how", how }, { "island", island }, { "cost", cost } };
    }
    public string OfficerShipReady() => _o.OfficerShipReady();
    /// <summary>Balls out of a ship's locker (a crew's or a unit's): how many she still had of them.</summary>
    public int TakeShot(bool marine, int id, int balls) => _o.TakeShot(marine, id, balls);
    public int ShotLeft(bool marine, int id) => (int)System.Math.Floor(System.Math.Max(marine ? _o.UnitById(id)?.Shot ?? 0.0 : _o.CrewById(id)?.Shot ?? 0.0, 0.0) * _o.H.BallsPerIron + 1e-6);
    public Dictionary AllGoods()
    {
        var d = new Dictionary();
        foreach (var (g, n) in _o.AllGoods()) d[g] = n;
        return d;
    }
    public long Souls => _o.Souls;
    // ADR-020 (nothing from nothing): the Marines' chest pays what it can and takes what it is owed; coins on the sea floor
    public double Spend(double coins) => _o.Spend(coins);
    public void Bank(double coins) => _o.Treasury += System.Math.Max(coins, 0.0);
    public double RaiseSunk(double coins) => _o.RaiseSunk(coins);
    public void Sink(double coins) => _o.Sunk = System.Math.Max(_o.Sunk, 0.0) + System.Math.Max(coins, 0.0);
    public double Sunk => _o.Sunk;
    /// <summary>Coins out of a crew's purse (what it can: never more than a tenth at once).</summary>
    public double CrewPays(int crew, double coins)
    {
        var c = _o.CrewById(crew);
        if (c == null) return 0;
        double got = System.Math.Floor(System.Math.Clamp(coins, 0.0, System.Math.Max(c.Coins, 0.0) * 0.1));
        c.Coins -= got;
        return got;
    }
    /// <summary>Goods over the side: on the sea floor (the sea gives a little of it back every day).</summary>
    public void Overboard(int island, string good, double units) => _o.Drown(-1, good, units);
    /// <summary>What lies on the bottom of the sea, by good (tests: a sum over the whole world).</summary>
    public Dictionary SeaFloor()
    {
        var d = new Dictionary();
        foreach (var (good, units) in _o.Drowned) d[good] = units;
        return d;
    }
    public void BoatGained(int island, bool fisher) => _o.BoatGained(island, fisher);

    /// <summary>Your ship goes on this island's slip next (paid already).</summary>
    public bool OrderForPlayer(int island, string ship)
    {
        if (island < 0 || island >= _o.Havens.Count || !_o.Havens[island].Yard)
            return false;
        foreach (var x in _o.Havens)
            x.Stocks.RemoveAll(b => b.For == "player");
        _o.Havens[island].Stocks.Insert(0, new Sim.Build { Ship = ship, For = "player", Island = island });
        return true;
    }

    /// <summary>true once your ship is ready there; taking her clears the slip.</summary>
    public bool TakePlayerShip(int island)
    {
        if (island < 0 || island >= _o.Havens.Count)
            return false;
        var b = _o.Havens[island].Stocks.FirstOrDefault(x => x.For == "player");
        if (b == null || b.Done < _o.C.Ships[b.Ship].BuildDays)
            return false;
        _o.Havens[island].Stocks.Remove(b);
        return true;
    }

    /// <summary>A fishing boat or trader of this island went down, or was taken.</summary>
    public void BoatLost(int island, bool fisher) => _o.BoatLost(island, fisher);

    /// <summary>A house shot to a ruin: returns how many died in it. The bodies are off the region's head count at once.</summary>
    /// `already`: how many of them were seen to die (their deaths are booked one by one).
    public int HouseRuined(int island, Dictionary region, int already)
    {
        if (island < 0 || island >= _o.Havens.Count)
            return 0;
        _o.Regions ??= _o.Islands.Select(i => new Sim.Region { Id = i.Id, Population = i.Population }).ToList();
        _o.Regions[island] = LedgerBridge.ToRegion(region);
        int dead = _o.HouseRuined(island, already);
        region["population"] = _o.Regions[island].Population; region["wealth"] = _o.Regions[island].Wealth; region["estate"] = _o.Regions[island].Estate; region["mood"] = _o.Regions[island].Mood; region["homes"] = _o.Regions[island].Homes;
        if (region.TryGetValue("market", out var m) && _o.Regions[island].Market != null) m.AsGodotDictionary()["timber"] = _o.Regions[island].Market.GetValueOrDefault("timber");  // (what could be pulled out of it)
        return dead;
    }

    /// <summary>The ship on the slip was shot to pieces: what went into her is lost (yours stays: the yard starts her again).</summary>
    public string WreckStocks(int island)
    {
        if (island < 0 || island >= _o.Havens.Count || _o.Havens[island].Stocks.Count == 0)
            return "";
        var b = _o.Havens[island].Stocks[0];
        _o.Matchwood(island, b);
        if (b.For == "player")
            b.Done = 0;
        else
            _o.Havens[island].Stocks.RemoveAt(0);
        return b.Ship;
    }

    /// <summary>Houses rebuilt on this island since last asked.</summary>
    public int TakeMended(int island)
    {
        if (island < 0 || island >= _o.Havens.Count)
            return 0;
        int n = _o.Havens[island].Mended;
        _o.Havens[island].Mended = 0;
        return n;
    }

    /// <summary>Houses raiders shot down here since last asked.</summary>
    public int TakeShelled(int island)
    {
        if (island < 0 || island >= _o.Havens.Count)
            return 0;
        int n = _o.Havens[island].Shelled;
        _o.Havens[island].Shelled = 0;
        return n;
    }

    /// <summary>What is left of a crew's or a unit's ship (0..1), as you saw her last.</summary>
    public void ShipHurt(bool marine, int id, double share) { _drawLast = _drawHalf = null; _o.ShipHurt(marine, id, share); }

    /// <summary>A crew's ship went down but they live (another ship sank her): they are stranded ashore.</summary>
    public void Shipwreck(int crew, double minutes) { _drawLast = _drawHalf = null; _o.Shipwreck(crew, minutes); }
    public void UnitShipLost(int unit, bool shotToo) { _drawLast = _drawHalf = null; _o.UnitShipLost(unit, shotToo); }

    /// <summary>A real crew near you took a cargo before your eyes: it is in their hold.</summary>
    public void CargoTaken(int crew, string good, double amount)
    {
        var c = _o.CrewById(crew);
        if (c == null)
            return;
        double took = System.Math.Clamp(_o.HoldRoom(c.Ship) - c.Hold.Values.Sum(), 0.0, amount);
        c.Hold[good] = c.Hold.GetValueOrDefault(good) + took;
        _o.Drown(-1, good, amount - took);  // (what they have no room for goes over the side)
        c.Doing = "robbing";
        c.Captain.Honour *= 1.04;
    }

    /// <summary>What a beaten crew had: {coins, hold: {good: units}}. It is yours now, and gone from them.</summary>
    public void GivePurse(int crew, double coins, string good, double units)
    {
        var c = _o.CrewById(crew);
        if (c == null) return;
        c.Coins = System.Math.Max(c.Coins, 0.0) + coins;
        if (good != "" && units > 0) c.Hold[good] = c.Hold.GetValueOrDefault(good) + units;
        _drawLast = _drawHalf = null;
    }

    /// <summary>What is in a crew's hold: {good: units}, and no longer theirs.</summary>
    public Dictionary TakeHold(int crew)
    {
        var c = _o.CrewById(crew);
        var hold = new Dictionary();
        if (c == null) return hold;
        foreach (var (good, units) in c.Hold) hold[good] = units;
        c.Hold.Clear();
        _drawLast = _drawHalf = null;
        return hold;
    }

    public Dictionary TakePurse(int crew)
    {
        var c = _o.CrewById(crew);
        var out_ = new Dictionary { { "coins", 0 }, { "hold", new Dictionary() } };
        if (c == null)
            return out_;
        var hold = new Dictionary();
        foreach (var (good, units) in c.Hold)
        {
            hold[good] = (int)units;
            _o.Drown(-1, good, units - (int)units);  // (sweepings)
        }
        out_["coins"] = (long)System.Math.Max(c.Coins, 0.0);
        _o.Sunk = System.Math.Max(_o.Sunk, 0.0) + System.Math.Max(c.Coins, 0.0) - (long)System.Math.Max(c.Coins, 0.0);
        out_["hold"] = hold;
        c.Coins = 0;
        c.Hold.Clear();
        return out_;
    }

    public long Day => _o.Day;
    public string PlayerPost { get => _o.PlayerPost; set => _o.Claim(value); }
    public string PlayerName { get => _o.PlayerName; set => _o.PlayerName = value; }
    public int PlayerUnit => _o.PlayerUnit;
    public bool PlayerCapture(string tier, double honour, double minutes) { _drawLast = _drawHalf = null; return _o.PlayerCapture(tier, honour, minutes); }

    /// <summary>Your unit's victories since the last call: [{island, honour}].</summary>
    public Array TakeEarned()
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var out_ = new Array();
        foreach (var (island, honour) in _o.Earned)
            out_.Add(new Dictionary { { "island", island }, { "honour", honour } });
        _o.Earned.Clear();
        return out_;
    }
    public void PlayerOrder(int hunt, double minutes) { _drawLast = _drawHalf = null; _o.PlayerOrder(hunt, minutes); }
    public void Station(int island) { _drawLast = _drawHalf = null; _o.Station(island); }

    /// <summary>Islands a sea ruler took since the last call: [{island, faction}].</summary>
    public Array Seized()
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var out_ = new Array();
        foreach (var (island, faction) in _o.Seized)
            out_.Add(new Dictionary { { "island", island }, { "faction", faction } });
        _o.Seized.Clear();
        return out_;
    }

    public void StartRulerWar(int attacker, int defender, double minutes)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var a = _o.CrewById(attacker);
        var b = _o.CrewById(defender);
        if (a != null && b != null)
            _o.StartRulerWar(a, b, minutes, _o.News);
    }

    /// <summary>The ids of the sea rulers' crews.</summary>
    public Array Rulers() => new Array(_o.Crews.Where(c => c.Tier == "ruler" && !c.Gone).Select(c => (Variant)c.Id));
    public int Hq => _o.Hq;
    public int CrewCount => _o.Crews.Count;
    public int UnitCount => _o.Units.Count;

    (double, double) Coarse(int from, int to, double depart, double arrive, double minutes)
    {
        var a = _o.Islands[from];
        if (to < 0)
            return (a.X, a.Z);
        var b = _o.Islands[to];
        double t = System.Math.Clamp((minutes - depart) / System.Math.Max(arrive - depart, 1), 0, 1);
        return (a.X + (b.X - a.X) * t, a.Z + (b.Z - a.Z) * t);
    }

    /// <summary>Every crew and Marine unit whose waters are within `range` of (x, z) now: what the view needs to draw them.</summary>
    public Array Nearby(double x, double z, double range, double minutes)
    {
        long day = (long)(minutes / 1440.0);
        var out_ = new Array();
        foreach (var c in _o.Crews)
        {
            if (c.Gone || c.Ship == "")
                continue;
            var (px, pz) = Coarse(c.Location, c.To, c.Depart, c.Arrive, minutes);
            double reach = range + (c.To < 0 ? _o.Islands[c.Location].Radius + 600 : 0);
            if ((px - x) * (px - x) + (pz - z) * (pz - z) > reach * reach)
                continue;
            out_.Add(CrewDict(c, day));
        }
        foreach (var u in _o.Units)
        {
            if (u.Officer.Status != "alive")
                continue;
            int w = u.To >= 0 ? u.Location : _o.WatersOf(u, day);
            var (px, pz) = Coarse(w, u.To, u.Depart, u.Arrive, minutes);
            double reach = range + (u.To < 0 ? _o.Islands[w].Radius + 600 : 0);
            if ((px - x) * (px - x) + (pz - z) * (pz - z) > reach * reach)
                continue;
            out_.Add(UnitDict(u, day));
        }
        return out_;
    }

    /// <summary>The ships worth drawing: those Nearby would list, but only the most notorious few per island (a big
    /// island's waters hold thousands of crews and you see ten ships). keepCrew (yours) is always in. Building
    /// every record cost a third of a second.</summary>
    // (2026-12-17) the same question asked again within 5 game minutes and 60 m: the same answer (it walks every crew
    // and unit: up to ~90 ms; the order ships and the raids asked it every few frames: stutters)
    Array _drawLast;
    double _drawX = double.NaN, _drawZ, _drawRange, _drawMin;
    int _drawPer, _drawKeep;

    public Array Drawable(double x, double z, double range, double minutes, int perIsland, int keepCrew)
    {
        if (DrawnStill(x, z, range, minutes, perIsland, keepCrew))
            return _drawLast;
        _drawLast = new Array();
        DrawCrews(_drawLast, x, z, range, minutes, perIsland, keepCrew);
        DrawUnits(_drawLast, x, z, range, minutes, perIsland);
        _drawHalf = null;
        (_drawX, _drawZ, _drawRange, _drawMin, _drawPer, _drawKeep) = (x, z, range, minutes, perIsland, keepCrew);
        return _drawLast;
    }

    bool DrawnStill(double x, double z, double range, double minutes, int perIsland, int keepCrew) => _drawLast != null && range == _drawRange && perIsland == _drawPer && keepCrew == _drawKeep && minutes >= _drawMin && minutes - _drawMin < 5.0
        && (x - _drawX) * (x - _drawX) + (z - _drawZ) * (z - _drawZ) < 3600.0 && (long)(minutes / 1440.0) == (long)(_drawMin / 1440.0);

    Array _drawHalf;

    /// <summary>Drawable, made ready over three steps of the game (in one it was 5 to 8 ms): the pirates, then the Marines. True: ask for it now.</summary>
    public bool DrawableReady(double x, double z, double range, double minutes, int perIsland, int keepCrew)
    {
        if (DrawnStill(x, z, range, minutes, perIsland, keepCrew))
            return true;
        if (_drawHalf == null)
        {
            _drawHalf = new Array();
            DrawCrews(_drawHalf, x, z, range, minutes, perIsland, keepCrew);
            return false;
        }
        DrawUnits(_drawHalf, x, z, range, minutes, perIsland);
        _drawLast = _drawHalf;
        _drawHalf = null;
        (_drawX, _drawZ, _drawRange, _drawMin, _drawPer, _drawKeep) = (x, z, range, minutes, perIsland, keepCrew);
        return false;
    }

    /// <summary>The crew that lies at each island near (x, z), its best known (raids.gd): asked over the whole sea once a day, so
    /// only those few become dictionaries (all the crews there: half a second, 2026-12-27).</summary>
    public Array Moored(double x, double z, double range, double minutes)
    {
        long day = (long)(minutes / 1440.0);
        var out_ = new Array();
        var best = new System.Collections.Generic.Dictionary<int, Sim.Crew>();  // (only islands within reach are looked at: 1.8 ms -> next to nothing)
        var near = new bool[_o.Islands.Count];
        for (int k = 0; k < near.Length; k++)
        {
            var i = _o.Islands[k];
            double reach = range + i.Radius + 600;
            near[k] = (i.X - x) * (i.X - x) + (i.Z - z) * (i.Z - z) <= reach * reach;
        }
        foreach (var c in _o.Crews)
            if (!c.Gone && c.Ship != "" && c.To < 0 && c.Location >= 0 && c.Location < near.Length && near[c.Location] && !_o.AtSea(c, day)
                && (!best.TryGetValue(c.Location, out var was) || c.Captain.Honour > was.Captain.Honour))
                best[c.Location] = c;
        foreach (var c in best.Values)
            out_.Add(CrewDict(c, day));
        return out_;
    }

    bool Within(int from, int to, double depart, double arrive, double x, double z, double range, double minutes)
    {
        var (px, pz) = Coarse(from, to, depart, arrive, minutes);
        double reach = range + (to < 0 ? _o.Islands[from].Radius + 600 : 0);
        return (px - x) * (px - x) + (pz - z) * (pz - z) <= reach * reach;
    }

    void DrawCrews(Array out_, double x, double z, double range, double minutes, int perIsland, int keepCrew)
    {
        long day = (long)(minutes / 1440.0);
        var crews = _o.Crews.Where(c => !c.Gone && c.Ship != "" && Within(c.Location, c.To, c.Depart, c.Arrive, x, z, range, minutes));
        foreach (var here in crews.GroupBy(c => (c.Location, c.To < 0)))
            foreach (var c in here.OrderByDescending(c => c.Id == keepCrew ? double.MaxValue : c.Captain.Honour).Take(perIsland))
                out_.Add(CrewDict(c, day));
    }

    void DrawUnits(Array out_, double x, double z, double range, double minutes, int perIsland)
    {
        long day = (long)(minutes / 1440.0);
        var units = _o.Units.Where(u => u.Officer.Status == "alive")
            .Select(u => (u, w: u.To >= 0 ? u.Location : _o.WatersOf(u, day)))
            .Where(p => p.u.Hulls != 0 && Within(p.w, p.u.To, p.u.Depart, p.u.Arrive, x, z, range, minutes));
        foreach (var here in units.GroupBy(p => (p.w, p.u.To < 0)))
            foreach (var (u, _) in here.OrderByDescending(p => p.u.Officer.Honour).Take(perIsland))
                out_.Add(UnitDict(u, day));
    }

    /// <summary>The Marine units ashore today on an island near (x, z): their soldiers walk its town.</summary>
    public Array LandUnits(double x, double z, double range, double minutes)
    {
        long day = (long)(minutes / 1440.0);
        var out_ = new Array();
        foreach (var u in _o.Units)
        {
            if (u.Officer.Status != "alive" || u.To >= 0 || _o.ModeOf(u, day) != "land")
                continue;
            var island = _o.Islands[_o.WatersOf(u, day)];
            double reach = range + island.Radius + 600;
            if ((island.X - x) * (island.X - x) + (island.Z - z) * (island.Z - z) <= reach * reach)
                out_.Add(UnitDict(u, day));
        }
        return out_;
    }

    public Array Ashore(int island, double minutes)
    {
        long day = (long)(minutes / 1440.0);
        return new Array(_o.Ashore(island, day).Select(u => (Variant)UnitDict(u, day)));
    }

    /// <summary>A pirate of this crew killed ashore: one fewer (the last one aboard stays).</summary>
    public void PirateKilled(int id)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var c = _o.CrewById(id);
        if (c != null && c.Members > 0)
            c.Members--;
    }

    /// <summary>One of them in the Marines' hands: out of the crew, alive. true = there was one (the caller puts them on that island).</summary>
    public bool PirateTaken(int id)
    {
        _drawLast = _drawHalf = null;
        var c = _o.CrewById(id);
        if (c == null || c.Members <= 0)
            return false;
        c.Members--;
        return true;
    }

    /// <summary>Who brought that crew down: the Marine officer who has its captain, "" = nobody did (they broke up, or went to the bottom).</summary>
    public string TakenBy(int id)
    {
        var c = _o.CrewById(id);
        var u = c == null || c.CapturedBy < 0 ? null : _o.UnitById(c.CapturedBy);
        return u == null ? "" : $"{_o.C.Posts[u.Post].Label} {u.Officer.Name}";
    }

    /// <summary>Somebody signs on before your eyes (the caller takes them out of their island's head count): one more with that unit or crew.</summary>
    public bool Recruit(bool marine, int id)
    {
        _drawLast = _drawHalf = null;
        if (marine)
        {
            var u = _o.UnitById(id);
            if (u == null || u.Officer.Status != "alive") return false;
            u.Crew++;
            return true;
        }
        var c = _o.CrewById(id);
        if (c == null || c.Gone) return false;
        c.Members++;
        return true;
    }

    /// <summary>Their captain is dead (law 11: by anybody's hand): one fewer aboard; the mate takes the helm with the next day, or the crew scatters.</summary>
    public void CaptainKilled(int id, double minutes)
    {
        _drawLast = _drawHalf = null;
        var c = _o.CrewById(id);
        if (c == null || c.Captain.Status == "dead")
            return;
        c.Captain.Status = "dead";
        c.Members = System.Math.Max(c.Members - 1, 0);
        _o.News.Add(new Sim.OrderNews { Island = c.Location, Minutes = minutes, Kind = "battle", Text = $"{c.Captain.Title} of {c.Name} is dead." });
    }

    public void MateKilled(int id)
    {
        PirateKilled(id);
        var c = _o.CrewById(id);
        if (c != null)
            c.Mate = null;
    }

    public int CrewMembers(int id) => _o.CrewById(id)?.Members ?? 0;

    public void SoldierKilled(int id)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var u = _o.UnitById(id);
        if (u != null && u.Crew > 0)
            u.Crew--;
    }

    /// <summary>An officer killed ashore: dead for good, the post is filled on the next day.</summary>
    public void OfficerKilled(int id, double minutes)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var u = _o.UnitById(id);
        if (u == null || u.Officer.Status != "alive" || u.Officer.Id == Sim.Order.PlayerId)
            return;
        u.Officer.Status = "dead";
        _o.News.Add(new Sim.OrderNews { Island = u.Main, Minutes = minutes, Kind = "order", Text = $"{_o.C.Posts[u.Post].Label} {u.Officer.Name} of the Marines was killed." });
    }

    Dictionary OfficerDict(Sim.Officer o) => o == null ? new Dictionary() : new Dictionary
    {
        { "id", o.Id }, { "name", o.Name }, { "title", o.Title }, { "epithet", o.Epithet }, { "female", o.Female }, { "age", (int)o.Age },
        { "honour", o.Honour }, { "status", o.Status }, { "nature", o.Nature }, { "diary", new Array(o.Diary.Select(s => (Variant)s)) },
    };

    Dictionary CrewDict(Sim.Crew c, long day)
    {
        var n = _o.C.Natures[c.Nature];
        return new Dictionary
        {
            { "kind", "pirate" }, { "id", c.Id }, { "name", c.Name }, { "tier", c.Tier }, { "tier_label", _o.C.Tiers[c.Tier].Label }, { "nature", c.Nature },
            { "nature_label", n.Label }, { "attacks", n.AttacksPlayer }, { "robs", n.Robs }, { "ship", c.Ship }, { "members", c.Members },
            { "power", _o.PowerOf(c) }, { "faction", c.Faction }, { "home", c.Home }, { "island", c.Location }, { "to", c.To }, { "depart", c.Depart },
            { "arrive", c.Arrive }, { "at_sea", _o.AtSea(c, day) }, { "captain", OfficerDict(c.Captain) }, { "mate", OfficerDict(c.Mate) },
            { "bounty", c.Captain.Honour }, { "coins", (long)System.Math.Max(c.Coins, 0.0) }, { "hull", c.Hull }, { "doing", c.Doing }, { "doing_text", _o.DoingText(c) }, { "held", (int)c.Hold.Values.Sum() }, { "region", new Array(c.Region.Select(i => (Variant)i)) }, { "corsair", c.Corsair },
        };
    }

    Dictionary UnitDict(Sim.Unit u, long day)
    {
        var p = _o.C.Posts[u.Post];
        string mode = u.To >= 0 ? "voyage" : _o.ModeOf(u, day);
        return new Dictionary
        {
            { "kind", "marine" }, { "id", u.Id }, { "post", u.Post }, { "label", p.Label }, { "ship", p.Ship }, { "ships", System.Math.Clamp(u.Hulls, 1, System.Math.Max(p.Ships, 1)) }, { "escort", p.Escort ?? "" },
            { "crew", u.Crew }, { "hulls", u.Hulls }, { "hull", 1.0 - u.Hurt }, { "power", _o.PowerOf(u) }, { "mode", mode }, { "island", u.To >= 0 ? u.Location : _o.WatersOf(u, day) },
            { "islands", new Array(u.Islands.Select(i => (Variant)i)) }, { "base", _o.BaseIsland(u) }, { "fortress", _o.FortressIsland(u) },
            { "to", u.To }, { "depart", u.Depart }, { "arrive", u.Arrive }, { "officer", OfficerDict(u.Officer) }, { "hunt", u.Hunt },
            { "corrupt", _o.IsCorrupt(u.Officer) }, { "player", u.Officer.Id == Sim.Order.PlayerId },
        };
    }

    public Dictionary CrewInfo(int id)
    {
        var c = _o.CrewById(id);
        if (c == null || c.Gone)
            return new Dictionary();
        var d = CrewDict(c, _o.Day);
        var officers = new Array();
        foreach (var (post, who) in _o.Officers(c))
        {
            var o = OfficerDict(who);
            o["post"] = post;
            officers.Add(o);
        }
        d["officers"] = officers;
        return d;
    }

    /// <summary>The crew a piece of news names ({} = none that still sails).</summary>
    public Dictionary CrewNamed(string text)
    {
        foreach (var c in _o.Crews)
            if (!c.Gone && c.Ship != "" && c.Name.Length > 3 && text.Contains(c.Name, System.StringComparison.OrdinalIgnoreCase))
                return CrewDict(c, _o.Day);
        return new Dictionary();
    }

    public Dictionary UnitInfo(int id)
    {
        var u = _o.UnitById(id);
        return u == null ? new Dictionary() : UnitDict(u, _o.Day);
    }

    /// <summary>The wanted posters of an island's notice board, most wanted first.</summary>
    public Array KnownAt(int island, double minutes, int max)
    {
        var out_ = new Array();
        foreach (var c in _o.KnownAt(island, minutes).Take(max))
            out_.Add(CrewDict(c, _o.Day));
        return out_;
    }

    public bool BoardShows(int crew, int island, double minutes)
    {
        var c = _o.CrewById(crew);
        return c != null && _o.BoardShows(c, island, minutes);
    }

    public bool PersonKnows(long person, int crew, int island, double minutes)
    {
        var c = _o.CrewById(crew);
        return c != null && _o.PersonKnows(person, c, island, minutes);
    }

    /// <summary>Notables (ADR-005): [{officer..., what, island}], the most famous first.</summary>
    public Array Notables(int max)
    {
        var out_ = new Array();
        foreach (var (who, what, island) in _o.Notables().OrderByDescending(n => n.who.Honour).Take(max))
        {
            var d = OfficerDict(who);
            d["what"] = what;
            d["island"] = island;
            out_.Add(d);
        }
        return out_;
    }

    /// <summary>Islands with a captain's base, a vice-admiral's fortress; the HQ island.</summary>
    public Dictionary Sites() => new Dictionary
    {
        { "bases", new Array(_o.BaseIslands().OrderBy(i => i).Select(i => (Variant)i)) },
        { "fortresses", new Array(_o.FortressIslands().OrderBy(i => i).Select(i => (Variant)i)) },
        { "hq", _o.Hq },
    };

    /// <summary>The player beat a crew: it's broken, and the world hears of it. The dead were counted one by one as they fell; those who
    /// live are put ashore: returns {island, people} for the caller to put into that island's books (world_gen.crew_beaten).</summary>
    public Dictionary CrewBeaten(int id, double minutes, string where, bool captured) => Broken(id, minutes, captured, null, where);

    /// <summary>A Marine unit boarded a pirate ship before your eyes and has her: the crew is no more, its captain in irons, the officer's honour.</summary>
    public Dictionary CrewTaken(int id, int unit, double minutes)
    {
        var u = _o.UnitById(unit);
        var c = _o.CrewById(id);
        if (u != null && c != null && !c.Gone)
        {
            u.Officer.Honour += c.Captain.Honour / 1000000.0 + 1.0;
            u.Officer.Write(minutes, $"boarded the ship of {c.Name}");
            c.CapturedBy = u.Id;
        }
        return Broken(id, minutes, true, u == null ? "The Marines" : u.Officer.Name, "");
    }

    /// <summary>Pirates boarded a Marine ship and took her: one hull fewer for the unit, the pay chest (what the Marines' money can give) for them.</summary>
    public void UnitTaken(int unit, int crew, double minutes)
    {
        _drawLast = _drawHalf = null;
        var u = _o.UnitById(unit);
        var c = _o.CrewById(crew);
        if (u == null) return;
        u.Officer.Honour *= 0.8;  // (the hull leaves their books with UnitShipLost: naval.gd abandon)
        if (c == null) return;
        u.Officer.Write(minutes, $"lost a ship to {c.Name}");
        c.Coins = System.Math.Max(c.Coins, 0.0) + _o.Spend(60.0 * u.Crew);
        c.Captain.Honour *= 1.04;
        _o.News.Add(new Sim.OrderNews { Island = c.Location, Minutes = minutes, Kind = "battle", Text = $"{c.Name} took a Marine ship." });
    }

    Dictionary Broken(int id, double minutes, bool captured, string by, string where)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var c = _o.CrewById(id);
        if (c == null || c.Gone)
            return new Dictionary { { "island", -1 }, { "people", 0 } };
        c.Gone = c.Settled = true;  // (their ship is your prize or on the bottom, their purse was yours to take)
        if (c.Captain.Status == "alive")
            c.Captain.Status = captured ? "captured" : "beaten";
        int alive = System.Math.Max(c.Members, 0);
        c.Members = 0;
        if (c.Coins > 0) { _o.Sunk = System.Math.Max(_o.Sunk, 0.0) + c.Coins; c.Coins = 0; }  // (what you didn't take went down with her)
        foreach (var (good, units) in c.Hold)
            _o.Drown(-1, good, units);
        _o.Drown(-1, "iron", c.Shot);
        c.Shot = 0;
        c.Hold.Clear();
        foreach (var h in _o.Havens)
            h.Stocks.RemoveAll(b => b.For == "crew:" + c.Id);
        _o.News.Add(new Sim.OrderNews { Island = c.Location, Minutes = minutes, Kind = "battle", Text = by == null ? $"The newcomer beat {c.Captain.Title} of {c.Name}{where}." : $"{by} boarded the ship of {c.Name} and took {c.Captain.Title}." });
        return new Dictionary { { "island", c.Location }, { "people", alive } };
    }

    /// <summary>The player beat a Marine unit's crew: its officer loses honour. Its dead were counted as they fell; the rest limp home.</summary>
    public void UnitBeaten(int id, double minutes)
    {
        _drawLast = _drawHalf = null;  // (the world order changed: Drawable's cache is stale)
        var u = _o.UnitById(id);
        if (u == null)
            return;
        if (u.Officer.Status != "alive")
            return;
        u.Officer.Honour *= 0.8;
        u.Officer.Write(minutes, "was beaten by the newcomer");
    }

    public string Save() => _o.Save();
    System.Threading.Tasks.Task<string> _saving;
    /// <summary>The same on a worker thread (autosave.gd): begin, ask, take. The sea goes on meanwhile: if a list changes under it, it reads again.</summary>
    public void SaveSoon()
    {
        var o = _o;
        _saving = System.Threading.Tasks.Task.Run(() =>
        {
            for (int k = 0; k < 4; k++)
                try { return o.Save(); }
                catch (System.Exception e) when (e is System.InvalidOperationException or System.ArgumentException or System.NullReferenceException or System.IndexOutOfRangeException) { }
            return null;
        });
    }
    public bool SaveDone => _saving == null || _saving.IsCompleted;
    public string SaveTake() { var s = _saving?.Result ?? _o.Save(); _saving = null; return s; }
    public bool Load(string text) { _drawLast = _drawHalf = null; return _o.Load(text); }
}
