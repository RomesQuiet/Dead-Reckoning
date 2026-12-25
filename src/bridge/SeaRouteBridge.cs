// The bridge to the sea routes (csharp/Sim/SeaRoute.cs): src/sim/sea_route.gd forwards here. Plan and Timing keep
// nothing between calls, so they may run on worker threads.

using System.Linq;
using Godot;
using V = Sim.SeaRoute.V;

public partial class SeaRouteBridge : RefCounted
{
    Sim.SeaRoute _r;

    public void Setup(byte[] land, int size, double cell, double extent, double[] angles, double[] shares, int maxExpand) =>
        _r = new Sim.SeaRoute(land, size, cell, extent, angles, shares, maxExpand);

    static V To(Vector2 v) => new V(v.X, v.Y);

    /// <summary>winds empty = one wind (`wind`) everywhere and no current.</summary>
    static Sim.SeaRoute.Weather Weather(Vector2[] winds, Vector2[] currents, int side, double grid, double maxCurrent, Vector2 wind) =>
        winds.Length == 0 ? new Sim.SeaRoute.Weather { Wind = To(wind) }
            : new Sim.SeaRoute.Weather { Winds = winds.Select(To).ToArray(), Currents = currents.Select(To).ToArray(), Side = side, Grid = grid, MaxCurrent = maxCurrent };

    public Vector2[] Plan(Vector2 from, Vector2 to, Vector2[] winds, Vector2[] currents, int side, double grid, double maxCurrent, Vector2 wind) =>
        _r.Plan(To(from), To(to), Weather(winds, currents, side, grid, maxCurrent, wind)).Select(p => new Vector2(p.X, p.Y)).ToArray();

    public float[] Timing(Vector2[] pts, Vector2[] winds, Vector2[] currents, int side, double grid, double maxCurrent, Vector2 wind) =>
        _r.Timing(pts.Select(To).ToArray(), Weather(winds, currents, side, grid, maxCurrent, wind));
}
