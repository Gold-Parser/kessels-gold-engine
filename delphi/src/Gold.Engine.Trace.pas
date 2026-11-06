{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Optional debug trace sink (replaces the "Debug" flag + fprintf of engine.c). }
unit Gold.Engine.Trace;

{$I Gold.Defines.inc}

interface

type
  IParseTrace = interface
    ['{6F1D3A52-8C3B-4B6E-9A57-2D4E0B7C91AF}']
    { Receives one finished trace line, without line terminator. }
    procedure WriteLine(const ALine: UnicodeString);
  end;

  { Writes each line plus #10 to standard output. }
  TConsoleTrace = class(TInterfacedObject, IParseTrace)
  public
    procedure WriteLine(const ALine: UnicodeString);
  end;

implementation

procedure TConsoleTrace.WriteLine(const ALine: UnicodeString);
begin
  Write(ALine, #10);
end;

end.
