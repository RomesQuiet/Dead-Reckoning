// An exact copy of Godot 4's RandomNumberGenerator (core/math/random_pcg.h + pcg.cpp): same seed or state =
// the same numbers as GDScript, bit for bit. The simulation's dice (Living, factions) use it so the C# ports
// match the old GDScript rules exactly, and a game seeded in GDScript continues in C# without a jump.
// Verified against Godot 4.6.3 by csharp/SimTests (numbers printed from the engine, 2026-11-30).

using System.Numerics;

namespace Sim
{
    public sealed class GodotRng
    {
        public const ulong DefaultInc = 1442695040888963407UL;  // PCG_DEFAULT_INC_64
        public ulong State;
        public ulong Inc;

        public GodotRng(ulong seed)
        {
            Seed(seed);
        }

        /// <summary>Continue from a GDScript RandomNumberGenerator's `state` (its inc is always the default).</summary>
        public static GodotRng FromState(ulong state) => new GodotRng(0) { State = state };

        public void Seed(ulong seed)  // pcg32_srandom_r(&pcg, seed, DEFAULT_INC)
        {
            State = 0;
            Inc = (DefaultInc << 1) | 1;
            Next();
            State += seed;
            Next();
        }

        /// <summary>randi(): 0 .. 2^32-1.</summary>
        public uint Next()  // pcg32_random_r
        {
            ulong old = State;
            State = unchecked(old * 6364136223846793005UL + Inc);
            uint xorshifted = (uint)(((old >> 18) ^ old) >> 27);
            int rot = (int)(old >> 59);
            return (xorshifted >> rot) | (xorshifted << ((-rot) & 31));
        }

        /// <summary>randf(): 0..1 as Godot makes it: the 1st draw picks the exponent (leading zeros), the 2nd the
        /// significand with its top bit set (proper uniform floats); float precision.</summary>
        public float Randf()
        {
            uint protoExpOffset = Next();
            if (protoExpOffset == 0)
                return 0f;
            return System.MathF.ScaleB((float)(Next() | 0x80000001), -32 - BitOperations.LeadingZeroCount(protoExpOffset));
        }

        /// <summary>randf_range(from, to): float maths, like the engine (real_t = float).</summary>
        public float RandfRange(float from, float to) => Randf() * (to - from) + from;

        /// <summary>randi_range(from, to), both ends included.</summary>
        public int RandiRange(int from, int to)
        {
            if (from == to)
                return from;
            return (int)(Bounded((uint)System.Math.Abs(from - to) + 1) + System.Math.Min(from, to));
        }

        uint Bounded(uint bound)  // pcg32_boundedrand_r
        {
            uint threshold = unchecked((uint)-bound) % bound;
            while (true)
            {
                uint r = Next();
                if (r >= threshold)
                    return r % bound;
            }
        }
    }
}
