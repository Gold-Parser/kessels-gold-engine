// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.text;

import std.file : read;
import std.utf : toUTF16;

/// Immutable UTF-16 input. Slices are zero-copy views over the same memory (D: `wstring` slices).
final class Utf16Text
{
    private wstring _units;

    private this(wstring units)
    {
        _units = units;
    }

    /// From a (valid UTF-8) D string.
    static Utf16Text fromString(string text)
    {
        return new Utf16Text(text.toUTF16);
    }

    /// From UTF-16 code units, which may hold lone surrogates.
    static Utf16Text fromUnits(wstring units)
    {
        return new Utf16Text(units);
    }

    /// Reads a file; a BOM selects UTF-8 / UTF-16LE / UTF-16BE, otherwise UTF-8 is assumed. Invalid UTF-8 becomes U+FFFD.
    static Utf16Text fromFile(string path)
    {
        auto bytes = cast(immutable(ubyte)[]) read(path);
        if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF)
        {
            return new Utf16Text(decodeUtf8(bytes[3 .. $]));
        }
        if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE)
        {
            return new Utf16Text(decodeUtf16(bytes[2 .. $], false));
        }
        if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF)
        {
            return new Utf16Text(decodeUtf16(bytes[2 .. $], true));
        }
        return new Utf16Text(decodeUtf8(bytes));
    }

    size_t length() const @property
    {
        return _units.length;
    }

    /// All code units.
    wstring span() const @property
    {
        return _units;
    }

    wchar at(size_t index) const
    {
        return _units[index];
    }

    /// Zero-copy view of `length` code units starting at `start`.
    wstring slice(size_t start, size_t length) const
    {
        return _units[start .. start + length];
    }
}

private wstring decodeUtf16(const(ubyte)[] bytes, bool bigEndian)
{
    auto units = new wchar[bytes.length / 2];
    foreach (i; 0 .. units.length)
    {
        uint hi = bigEndian ? bytes[2 * i] : bytes[2 * i + 1];
        uint lo = bigEndian ? bytes[2 * i + 1] : bytes[2 * i];
        units[i] = cast(wchar)((hi << 8) | lo);
    }
    return cast(wstring) units;
}

/// Lenient UTF-8 decoder: every byte that does not belong to a valid sequence becomes U+FFFD.
private wstring decodeUtf8(const(ubyte)[] bytes)
{
    auto units = new wchar[bytes.length];
    size_t count = 0;
    size_t i = 0;
    while (i < bytes.length)
    {
        uint b = bytes[i];
        if (b < 0x80)
        {
            units[count++] = cast(wchar) b;
            i++;
            continue;
        }

        int extra = b >= 0xF0 && b <= 0xF4 ? 3 : b >= 0xE0 ? 2 : b >= 0xC2 ? 1 : -1;
        if (b > 0xF4 || extra < 0 || i + extra >= bytes.length)
        {
            units[count++] = 0xFFFD;
            i++;
            continue;
        }

        uint code = b & (0x3F >> extra);
        bool valid = true;
        foreach (k; 1 .. extra + 1)
        {
            uint c = bytes[i + k];
            if ((c & 0xC0) != 0x80)
            {
                valid = false;
                break;
            }
            code = (code << 6) | (c & 0x3F);
        }
        bool overlong = (extra == 2 && code < 0x800) || (extra == 3 && code < 0x10000);
        if (!valid || overlong || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF))
        {
            units[count++] = 0xFFFD;
            i++;
            continue;
        }

        i += extra + 1;
        if (code >= 0x10000)
        {
            code -= 0x10000;
            units[count++] = cast(wchar)(0xD800 + (code >> 10));
            units[count++] = cast(wchar)(0xDC00 + (code & 0x3FF));
        }
        else
        {
            units[count++] = cast(wchar) code;
        }
    }
    return cast(wstring) units[0 .. count].idup;
}

/// UTF-8 text of UTF-16 units; a lone surrogate becomes U+FFFD (a D `string` cannot hold one).
string utf8Lossy(const(wchar)[] units)
{
    auto result = new char[units.length * 3];
    size_t count = 0;
    for (size_t i = 0; i < units.length; i++)
    {
        uint code = units[i];
        if (code >= 0xD800 && code <= 0xDBFF && i + 1 < units.length && units[i + 1] >= 0xDC00 && units[i + 1] <= 0xDFFF)
        {
            code = 0x10000 + ((code - 0xD800) << 10) + (units[++i] - 0xDC00);
        }
        else if (code >= 0xD800 && code <= 0xDFFF)
        {
            code = 0xFFFD;
        }

        if (code < 0x80)
        {
            result[count++] = cast(char) code;
        }
        else if (code < 0x800)
        {
            result[count++] = cast(char)(0xC0 | (code >> 6));
            result[count++] = cast(char)(0x80 | (code & 0x3F));
        }
        else if (code < 0x10000)
        {
            result[count++] = cast(char)(0xE0 | (code >> 12));
            result[count++] = cast(char)(0x80 | ((code >> 6) & 0x3F));
            result[count++] = cast(char)(0x80 | (code & 0x3F));
        }
        else
        {
            result[count++] = cast(char)(0xF0 | (code >> 18));
            result[count++] = cast(char)(0x80 | ((code >> 12) & 0x3F));
            result[count++] = cast(char)(0x80 | ((code >> 6) & 0x3F));
            result[count++] = cast(char)(0x80 | (code & 0x3F));
        }
    }
    return cast(string) result[0 .. count].idup;
}
