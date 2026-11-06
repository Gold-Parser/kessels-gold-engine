// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Sorted set of UTF-16 code units (replaces the C FindChar() helper).</summary>
public sealed class CharSet
{
    /// <summary>Below this size a linear scan beats a binary search.</summary>
    private const int LinearLimit = 11;

    private readonly char[] _units;

    public CharSet(string characters)
    {
        _units = characters.ToCharArray();
        Array.Sort(_units);
    }

    /// <summary>Builds a set from UTF-16 code unit values (GOLD template output); the order does not matter.</summary>
    public static CharSet FromUnits(params int[] codeUnits)
    {
        var characters = new char[codeUnits.Length];
        for (int i = 0; i < codeUnits.Length; i++)
        {
            characters[i] = (char)codeUnits[i];
        }

        return new CharSet(new string(characters));
    }

    public int Count => _units.Length;

    public bool Contains(char unit) =>
        _units.Length < LinearLimit
            ? Array.IndexOf(_units, unit) >= 0
            : Array.BinarySearch(_units, unit) >= 0;
}
