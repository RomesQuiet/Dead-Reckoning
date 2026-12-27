// The bridge to the sea's arithmetic (csharp/Sim/Sea.cs): the game sends the frame's eight waves once (src/sim/waves.gd), and
// everything that floats, swims or draws a wake asks here instead of adding sines in script.

using Godot;
using System;

public partial class SeaBridge : RefCounted
{
    static RipplesBridge _near;  // the simulated water round you, if it runs

    /// <summary>The waves of this frame, (kx, kz, amplitude, phase) each; longs = a bit for each that the shore solver carries.</summary>
    public void Tell(Vector4[] waves, int longs)
    {
        for (int i = 0; i < Sim.Sea.Count; i++)
        {
            var w = i < waves.Length ? waves[i] : Vector4.Zero;
            (Sim.Sea.Waves[i * 4], Sim.Sea.Waves[i * 4 + 1], Sim.Sea.Waves[i * 4 + 2], Sim.Sea.Waves[i * 4 + 3]) = (w.X, w.Y, w.Z, w.W);
            Sim.Sea.Long[i] = (longs >> i & 1) != 0;
        }
    }

    /// <summary>The film of the wind's small waves (csharp/Sim/FineWaves.cs), a picture a frame, and the lace of foam.</summary>
    public static Godot.Collections.Array<Image> Film()
    {
        var film = Sim.FineWaves.Film(7); var o = new Godot.Collections.Array<Image>();
        foreach (var f in film)
        {
            var b = new byte[f.Length * 2]; Buffer.BlockCopy(f, 0, b, 0, b.Length);
            var img = Image.CreateFromData(Sim.FineWaves.N, Sim.FineWaves.N, false, Image.Format.Rgbah, b);
            img.GenerateMipmaps(); o.Add(img);
        }
        return o;
    }
    public Godot.Collections.Array<Image> TheFilm() => Film();
    public Image Lace() { var img = Image.CreateFromData(256, 256, false, Image.Format.Rg8, Sim.FineWaves.Lace(256, 5)); img.GenerateMipmaps(); return img; }

    public Image DropPictures() { var img = Image.CreateFromData(Sim.Drops.S * 4, Sim.Drops.S, false, Image.Format.Rg8, Sim.Drops.Make(3)); img.GenerateMipmaps(); return img; }

    public void Near(RipplesBridge near) => _near = near;

    static float Handed(float x, float z) => _near != null && GodotObject.IsInstanceValid(_near) ? _near.Handed(x, z) : 0f;
    static float Surge(float x, float z) => _near != null && GodotObject.IsInstanceValid(_near) ? _near.Surge(x, z) : 0f;

    /// <summary>The sea's surface over its resting level: swell, and near you what the shallows make of it (no ripples).</summary>
    public float Height(float x, float z, float depth, float shelter) => Sim.Sea.Height(x, z, depth, shelter, Handed(x, z)) + Surge(x, z);

    public Vector2 Orbital(float x, float z, float depth, float shelter) { var o = Sim.Sea.Orbital(x, z, depth, shelter, Handed(x, z)); return new Vector2(o.x, o.z); }

    /// <summary>A hull on this sea: (mean height, slope along her, slope across), the ripples and wakes near you included.</summary>
    public Vector3 Fit(Vector3 at, Vector3 forward, float length, float beam, float depth, float shelter)
    {
        float handed = Handed(at.X, at.Z);
        var f = Sim.Sea.Fit(at.X, at.Z, forward.X, forward.Z, length, beam, depth, shelter, handed, handed > 0f ? _near.Over : null);
        return new Vector3(f.heave, f.along, f.across);
    }
}
