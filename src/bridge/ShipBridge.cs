// The ships of csharp/Sim/Shipwright.cs as Godot meshes. Thin.

using Godot;
using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using N = System.Numerics;

public partial class ShipBridge : RefCounted
{
    static uint Rgb(Variant c) { var q = c.VariantType == Variant.Type.String ? new Color(c.AsString()) : c.AsColor(); return (uint)(q.R * 255f) | (uint)(q.G * 255f) << 8 | (uint)(q.B * 255f) << 16; }

    static Sim.ShipPlan Read(Godot.Collections.Dictionary d)
    {
        float F(string k, float o) => d.TryGetValue(k, out var v) ? v.AsSingle() : o; int I(string k) => d.TryGetValue(k, out var v) ? v.AsInt32() : 0;
        var s = new Sim.ShipPlan { Kind = d["kind"].AsString(), Length = F("length", 20f), Beam = F("beam", .28f), Draft = F("draft", .09f), Deck = F("deck", 2f), Rail = F("rail", .8f), Fore = F("fore", 0f), Aft = F("aft", 0f), Sprit = F("sprit", .3f), Open = d.TryGetValue("open", out var o) && o.AsBool(),
            GunDecks = I("gun_decks"), Hull = Rgb(d["hull"]), Low = Rgb(d["low"]), Wale = Rgb(d["wale"]), Strake = Rgb(d["strake"]), Trim = Rgb(d["trim"]), Plating = I("plating"), Sails = I("sails_up"), Rigging = I("rigging"), Rudder = I("rudder"), Figure = d.TryGetValue("figure", out var g) ? g.AsString() : "" };
        if (d.TryGetValue("inside", out var ins)) s.Inside = Rgb(ins);
        foreach (var m in d["masts"].AsGodotArray()) { var a = m.AsGodotArray(); s.Masts.Add((a[0].AsSingle(), a[1].AsSingle(), a[2].AsString())); }
        return s;
    }

    static void Surface(ArrayMesh m, Sim.ShipPart p)
    {
        int n = p.Pos.Count; if (n == 0) return;
        var v = new Vector3[n]; var nn = new Vector3[n]; var uv = new Vector2[n]; var uv2 = new Vector2[n]; var c = new Color[n];
        for (int i = 0; i < n; i++) { var a = p.Pos[i]; var b = p.Nrm[i]; v[i] = new Vector3(a.X, a.Y, a.Z); nn[i] = new Vector3(b.X, b.Y, b.Z); uv[i] = new Vector2(p.Uv[i].X, p.Uv[i].Y); uv2[i] = new Vector2(p.Uv2[i].X, p.Uv2[i].Y); uint k = p.Color[i]; c[i] = Color.Color8((byte)k, (byte)(k >> 8), (byte)(k >> 16), (byte)(k >> 24)); }
        using var arr = new Godot.Collections.Array(); arr.Resize((int)Mesh.ArrayType.Max);
        arr[(int)Mesh.ArrayType.Vertex] = v; arr[(int)Mesh.ArrayType.Normal] = nn; arr[(int)Mesh.ArrayType.TexUV] = uv; arr[(int)Mesh.ArrayType.TexUV2] = uv2; arr[(int)Mesh.ArrayType.Color] = c; arr[(int)Mesh.ArrayType.Index] = p.Wound();
        m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arr);
    }

    static Godot.Collections.Dictionary Meshes(Sim.Ship ship)
    {
        var hull = new ArrayMesh(); Surface(hull, ship.Wood); var sails = new Godot.Collections.Array(); int tris = ship.Wood.Tris.Count / 3;
        foreach (var (canvas, spars) in ship.Sails) { var m = new ArrayMesh(); Surface(m, canvas); Surface(m, spars); tris += (canvas.Tris.Count + spars.Tris.Count) / 3; sails.Add(new Godot.Collections.Dictionary { { "mesh", m }, { "at", new Vector3(canvas.At.X, canvas.At.Y, canvas.At.Z) }, { "swing", canvas.Swing } }); }
        var solids = new Godot.Collections.Array<Vector4>(); foreach (var s in ship.Solids) solids.Add(new Vector4(s.X, s.Y, s.Z, s.W));
        return new Godot.Collections.Dictionary { { "hull", hull }, { "sails", sails }, { "helm", new Vector3(ship.Helm.X, ship.Helm.Y, ship.Helm.Z) }, { "name_at", new Vector3(ship.Name.X, ship.Name.Y, ship.Name.Z) }, { "name_wide", ship.NameWide }, { "solids", solids }, { "triangles", tris } };
    }

    /// <summary>One ship, now. fine = every rope and pin (near you); else hull, spars and sails for far away.</summary>
    public static Godot.Collections.Dictionary Build(Godot.Collections.Dictionary plan, bool fine) { var p = Read(plan); p.Fine = fine; return Meshes(Sim.Shipwright.Build(p)); }

    static Vector3[] Points(List<N.Vector3> a) { var o = new Vector3[a.Count]; for (int i = 0; i < o.Length; i++) o[i] = new Vector3(a[i].X, a[i].Y, a[i].Z); return o; }
    /// <summary>What you can touch of her, as triangles (Shipwright.Solid).</summary>
    public static Vector3[] Solid(Godot.Collections.Dictionary plan) => Points(Sim.Shipwright.Solid(Read(plan)));
    /// <summary>Her hull without hollows, as points.</summary>
    public static Vector3[] Round(Godot.Collections.Dictionary plan, float low, float over) => Points(Sim.Shipwright.Round(Read(plan), low, over));
    /// <summary>(half the room on deck, height of the deck) at u, 0 bow .. 1 stern.</summary>
    public static Vector2 Room(Godot.Collections.Dictionary plan, float u) { var r = Sim.Shipwright.Room(Read(plan), u); return new Vector2(r.X, r.Y); }

    /// <summary>Her frames on the stocks, the first `share` of them (Shipwright.Frames).</summary>
    public static ArrayMesh Frames(Godot.Collections.Dictionary plan, float share) { var m = new ArrayMesh(); Surface(m, Sim.Shipwright.Frames(Read(plan), share)); return m; }

    /// <summary>One gun port, looking to starboard: frame, lid triced up, muzzle. hw, hh = half its opening.</summary>
    public static ArrayMesh Port(float hw, float hh, string lid, string frame) { var m = new ArrayMesh(); Surface(m, Sim.Shipwright.Port(hw, hh, Rgb(lid), Rgb(frame))); return m; }

    // ---- the fine one takes a tenth of a second for a big ship: worked out on another thread
    static readonly Dictionary<string, Task<Sim.Ship>> _making = new Dictionary<string, Task<Sim.Ship>>();
    public static void Ask(string key, Godot.Collections.Dictionary plan) { if (_making.ContainsKey(key)) return; var p = Read(plan); p.Fine = true; _making[key] = Task.Run(() => Sim.Shipwright.Build(p)); }
    /// <summary>The fine ship asked for, once it is ready (else an empty dictionary).</summary>
    public static Godot.Collections.Dictionary Take(string key) { if (!_making.TryGetValue(key, out var t) || !t.IsCompleted) return new Godot.Collections.Dictionary(); _making.Remove(key); return Meshes(t.GetAwaiter().GetResult()); }
}
