// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
namespace Kessels.Gold.Engine;

/// <summary>Sink for the engine's debug messages; one finished line (no newline) per call.</summary>
public interface IParseTrace
{
    void Write(string line);
}

/// <summary>Writes trace lines to standard output.</summary>
public sealed class ConsoleTrace : IParseTrace
{
    public void Write(string line) => Console.Out.Write(line + "\n");
}
