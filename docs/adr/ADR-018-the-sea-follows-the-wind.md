# ADR-018: the sea follows the wind, and breaks on the shore (2026-12-27)

**Status:** built (1.13.0-alpha). **Context:** developer: "readjust the calculations and water physics, so they look real, specially with the wind, particles and interactions with objects (and people)". Until now four waves of fixed length only grew higher with the wind, the surf was painted on the sand, small waves were noise, and every splash was its own set of square particles.

**Decision.**
1. Eight waves whose length AND height follow the wind, plus an old swell that comes from elsewhere. One set of sums (C#) for ships, swimmers and the picture.
2. Where it is less than 5 m deep near you, the shallow-water equations take over the long waves, on worker threads (0.64 ms a step). Breaking, running up the sand, rocks and piers in the way, foam, wet sand and the push on people all come out of the same numbers.
3. Small waves come from a wind spectrum, worked out once at loading. How rough they are follows measured values for the wind (Cox and Munk).
4. One set of GPU particles for all spray, thrown by real events: waves striking something, crests in a wind, a bow, feet, falls.

**Options left out.** Full 3D water (far too dear). Simulating the whole sea (only what is near you can be seen to break). Foam streaks along the wind: tried twice, they looked like scratches.

**Consequences.** The formulas for how waves change with depth stand in Sea.cs and in water.gdshader: change both. Waves come in sets, so tests of the surf must wait for them.
