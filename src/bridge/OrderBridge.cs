// The bridge to the world order (csharp/Sim/Order.cs, ADR-005): the game hands it the islands once, steps it with
// the clock, asks who is near, what a notice board shows, who the notables are; saves it as one (zipped) string.

using Godot;
using Godot.Collections;
using System.Collections.Generic;
using System.Linq;

public partial class OrderBridge : RefCounted
{
    Sim.Order _o;

    public bool Ready => _o != null;

    public void Create(long seed, Array islands, Array rulers, string configText, Dictionary names, int hq, double minutes)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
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
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        _o.Islands[island].Control = control;
        _o.Islands[island].Kingdom = kingdom;
    }

    public Array Advance(double minutes, long rngState, double playerHonour, bool playerMarine)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var out_ = new Array();
        foreach (var n in _o.Advance(minutes, (ulong)rngState, playerHonour, playerMarine))
            out_.Add(new Dictionary { { "island", n.Island }, { "kind", n.Kind }, { "text", n.Text }, { "minutes", n.Minutes } });
        return out_;
    }

    public long Day => _o.Day;
    public string PlayerPost { get => _o.PlayerPost; set => _o.Claim(value); }
    public string PlayerName { get => _o.PlayerName; set => _o.PlayerName = value; }
    public int PlayerUnit => _o.PlayerUnit;
    public bool PlayerCapture(string tier, double honour, double minutes) { _drawLast = null; return _o.PlayerCapture(tier, honour, minutes); }

    /// <summary>Your unit's victories since the last call: [{island, honour}].</summary>
    public Array TakeEarned()
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var out_ = new Array();
        foreach (var (island, honour) in _o.Earned)
            out_.Add(new Dictionary { { "island", island }, { "honour", honour } });
        _o.Earned.Clear();
        return out_;
    }
    public void PlayerOrder(int hunt, double minutes) { _drawLast = null; _o.PlayerOrder(hunt, minutes); }
    public void Station(int island) { _drawLast = null; _o.Station(island); }

    /// <summary>Islands a sea ruler took since the last call: [{island, faction}].</summary>
    public Array Seized()
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var out_ = new Array();
        foreach (var (island, faction) in _o.Seized)
            out_.Add(new Dictionary { { "island", island }, { "faction", faction } });
        _o.Seized.Clear();
        return out_;
    }

    public void StartRulerWar(int attacker, int defender, double minutes)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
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
            if (c.Gone)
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
        if (_drawLast != null && range == _drawRange && perIsland == _drawPer && keepCrew == _drawKeep && minutes >= _drawMin && minutes - _drawMin < 5.0
                && (x - _drawX) * (x - _drawX) + (z - _drawZ) * (z - _drawZ) < 3600.0 && (long)(minutes / 1440.0) == (long)(_drawMin / 1440.0))
            return _drawLast;
        _drawLast = DrawableNow(x, z, range, minutes, perIsland, keepCrew);
        (_drawX, _drawZ, _drawRange, _drawMin, _drawPer, _drawKeep) = (x, z, range, minutes, perIsland, keepCrew);
        return _drawLast;
    }

    Array DrawableNow(double x, double z, double range, double minutes, int perIsland, int keepCrew)
    {
        long day = (long)(minutes / 1440.0);
        var out_ = new Array();
        bool Within(int from, int to, double depart, double arrive)
        {
            var (px, pz) = Coarse(from, to, depart, arrive, minutes);
            double reach = range + (to < 0 ? _o.Islands[from].Radius + 600 : 0);
            return (px - x) * (px - x) + (pz - z) * (pz - z) <= reach * reach;
        }
        var crews = _o.Crews.Where(c => !c.Gone && Within(c.Location, c.To, c.Depart, c.Arrive));
        foreach (var here in crews.GroupBy(c => (c.Location, c.To < 0)))
            foreach (var c in here.OrderByDescending(c => c.Id == keepCrew ? double.MaxValue : c.Captain.Honour).Take(perIsland))
                out_.Add(CrewDict(c, day));
        var units = _o.Units.Where(u => u.Officer.Status == "alive")
            .Select(u => (u, w: u.To >= 0 ? u.Location : _o.WatersOf(u, day)))
            .Where(p => Within(p.w, p.u.To, p.u.Depart, p.u.Arrive));
        foreach (var here in units.GroupBy(p => (p.w, p.u.To < 0)))
            foreach (var (u, _) in here.OrderByDescending(p => p.u.Officer.Honour).Take(perIsland))
                out_.Add(UnitDict(u, day));
        return out_;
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
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var c = _o.CrewById(id);
        if (c != null && c.Members > 1)
            c.Members--;
    }

    public int CrewMembers(int id) => _o.CrewById(id)?.Members ?? 0;

    public void SoldierKilled(int id)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var u = _o.UnitById(id);
        if (u != null && u.Crew > 1)
            u.Crew--;
    }

    /// <summary>An officer killed ashore: dead for good, the post is filled on the next day.</summary>
    public void OfficerKilled(int id, double minutes)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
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
            { "bounty", c.Captain.Honour }, { "region", new Array(c.Region.Select(i => (Variant)i)) }, { "corsair", c.Corsair },
        };
    }

    Dictionary UnitDict(Sim.Unit u, long day)
    {
        var p = _o.C.Posts[u.Post];
        string mode = u.To >= 0 ? "voyage" : _o.ModeOf(u, day);
        return new Dictionary
        {
            { "kind", "marine" }, { "id", u.Id }, { "post", u.Post }, { "label", p.Label }, { "ship", p.Ship }, { "ships", p.Ships }, { "escort", p.Escort ?? "" },
            { "crew", u.Crew }, { "power", _o.PowerOf(u) }, { "mode", mode }, { "island", u.To >= 0 ? u.Location : _o.WatersOf(u, day) },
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

    /// <summary>The player beat a crew (its captain down, its fighters beaten): it's broken, and the world hears of it.</summary>
    public void CrewBeaten(int id, double minutes, string where, bool captured)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var c = _o.CrewById(id);
        if (c == null || c.Gone)
            return;
        c.Gone = true;
        c.Captain.Status = captured ? "captured" : "beaten";
        _o.News.Add(new Sim.OrderNews { Island = c.Location, Minutes = minutes, Kind = "battle", Text = $"The newcomer beat {c.Captain.Title} of {c.Name}{where}." });
    }

    /// <summary>The player beat a Marine unit's crew: its officer loses honour, the unit limps home with fewer soldiers.</summary>
    public void UnitBeaten(int id, double minutes)
    {
        _drawLast = null;  // (the world order changed: Drawable's cache is stale)
        var u = _o.UnitById(id);
        if (u == null)
            return;
        u.Crew = System.Math.Max(1, u.Crew / 2);
        u.Officer.Honour *= 0.8;
        u.Officer.Write(minutes, "was beaten by the newcomer");
    }

    public string Save() => _o.Save();
    public bool Load(string text) { _drawLast = null; return _o.Load(text); }
}
