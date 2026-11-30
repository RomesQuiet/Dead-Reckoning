// The bridge to Word (csharp/Sim/Word.cs): the player's deeds (a saved dictionary on the player,
// {"settled": {rep, bounty, members}, "deeds": [...]}) in, what every island knows out. Phase 1.7 / info rule.

using Godot;
using Godot.Collections;
using System.Collections.Generic;

public partial class WordBridge : RefCounted
{
    /// <summary>Settles deeds every island has heard (in place) and returns {island name: {rep, bounty, members}}.</summary>
    public Dictionary Update(Dictionary word, Array islands, double now, double kmPerDay)
    {
        var points = new List<Sim.IslandPoint>();
        foreach (var v in islands)
        {
            var d = v.AsGodotDictionary();
            var pos = d["pos"].AsGodotArray();
            points.Add(new Sim.IslandPoint { Name = d["name"].AsString(), X = pos[0].AsDouble(), Z = pos[1].AsDouble() });
        }
        var settled = ReadKnown(word["settled"].AsGodotDictionary());
        var deeds = new List<Sim.Deed>();
        foreach (var v in word["deeds"].AsGodotArray())
        {
            var d = v.AsGodotDictionary();
            deeds.Add(new Sim.Deed
            {
                Faction = d["faction"].AsString(), Rep = d["rep"].AsDouble(), Bounty = d["bounty"].AsDouble(), Joined = d["joined"].AsString(),
                Island = d["island"].AsString(), X = d["x"].AsDouble(), Z = d["z"].AsDouble(), Minutes = d["minutes"].AsDouble(),
            });
        }
        var travelling = Sim.Word.Settle(settled, deeds, points, now, kmPerDay);
        word["settled"] = WriteKnown(settled);
        var left = new Array();
        foreach (var d in travelling)
            left.Add(new Dictionary { { "faction", d.Faction }, { "rep", d.Rep }, { "bounty", d.Bounty }, { "joined", d.Joined },
                { "island", d.Island }, { "x", d.X }, { "z", d.Z }, { "minutes", d.Minutes } });
        word["deeds"] = left;
        var out_ = new Dictionary();
        foreach (var kv in Sim.Word.KnownAll(settled, travelling, points, now, kmPerDay))
            out_[kv.Key] = WriteKnown(kv.Value);
        return out_;
    }

    static Sim.Known ReadKnown(Dictionary d)
    {
        var k = new Sim.Known();
        var rep = d["rep"].AsGodotDictionary();
        foreach (var f in rep.Keys) k.Rep[f.AsString()] = rep[f].AsDouble();
        var bounty = d["bounty"].AsGodotDictionary();
        foreach (var f in bounty.Keys) k.Bounty[f.AsString()] = bounty[f].AsDouble();
        foreach (var f in d["members"].AsGodotArray()) k.Members.Add(f.AsString());
        return k;
    }

    static Dictionary WriteKnown(Sim.Known k)
    {
        var rep = new Dictionary();
        foreach (var kv in k.Rep) rep[kv.Key] = kv.Value;
        var bounty = new Dictionary();
        foreach (var kv in k.Bounty) bounty[kv.Key] = kv.Value;
        var members = new Array();
        foreach (var f in k.Members) members.Add(f);
        return new Dictionary { { "rep", rep }, { "bounty", bounty }, { "members", members } };
    }
}
