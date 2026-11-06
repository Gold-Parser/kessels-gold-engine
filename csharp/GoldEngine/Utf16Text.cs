// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

using System.Text;

/// <summary>Immutable UTF-16 input. Slices are zero-copy views over the same memory.</summary>
public sealed class Utf16Text
{
    private readonly ReadOnlyMemory<char> _memory;

    private Utf16Text(ReadOnlyMemory<char> memory) => _memory = memory;

    public static Utf16Text FromString(string text) => new(text.AsMemory());

    /// <summary>Reads a file; a BOM selects UTF-8 / UTF-16LE / UTF-16BE, otherwise UTF-8 is assumed.</summary>
    public static Utf16Text FromFile(string path)
    {
        byte[] bytes = File.ReadAllBytes(path);
        var (encoding, offset) = DetectEncoding(bytes);
        return new Utf16Text(encoding.GetString(bytes, offset, bytes.Length - offset).AsMemory());
    }

    public int Length => _memory.Length;

    public ReadOnlySpan<char> Span => _memory.Span;

    public char At(int index) => _memory.Span[index];

    /// <summary>Zero-copy view of <paramref name="length"/> code units starting at <paramref name="start"/>.</summary>
    public ReadOnlyMemory<char> Slice(int start, int length) => _memory.Slice(start, length);

    private static (Encoding Encoding, int Offset) DetectEncoding(byte[] bytes)
    {
        if (bytes.Length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF)
        {
            return (new UTF8Encoding(false), 3);
        }
        if (bytes.Length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE)
        {
            return (new UnicodeEncoding(false, false), 2);
        }
        if (bytes.Length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF)
        {
            return (new UnicodeEncoding(true, false), 2);
        }
        return (new UTF8Encoding(false), 0);
    }
}
