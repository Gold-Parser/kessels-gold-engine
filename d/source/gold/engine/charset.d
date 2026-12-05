// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.charset;

import std.algorithm.sorting : sort;

/// Sorted set of UTF-16 code units (replaces the C FindChar() helper).
struct CharSet
{
    /// Below this size a linear scan beats a binary search.
    private enum linearLimit = 11;

    private wchar[] _units;

    this(const(wchar)[] characters)
    {
        _units = characters.dup;
        (cast(ushort[]) _units).sort();
    }

    /// Builds a set from UTF-16 code unit values (GOLD template output); the order does not matter.
    static CharSet fromUnits(int[] codeUnits...)
    {
        auto characters = new wchar[codeUnits.length];
        foreach (i, unit; codeUnits)
        {
            characters[i] = cast(wchar) unit;
        }
        return CharSet(characters);
    }

    size_t count() const @property
    {
        return _units.length;
    }

    bool contains(wchar unit) const
    {
        if (_units.length < linearLimit)
        {
            foreach (u; _units)
            {
                if (u == unit)
                {
                    return true;
                }
            }
            return false;
        }

        size_t low = 0;
        size_t high = _units.length;
        while (low < high)
        {
            size_t mid = low + (high - low) / 2;
            if (_units[mid] < unit)
            {
                low = mid + 1;
            }
            else
            {
                high = mid;
            }
        }
        return low < _units.length && _units[low] == unit;
    }
}
