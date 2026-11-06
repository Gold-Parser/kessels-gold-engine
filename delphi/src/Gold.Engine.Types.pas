{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Enumerations, the zero-copy TTextSlice view and the sorted UTF-16 character set helper. }
unit Gold.Engine.Types;

{$I Gold.Defines.inc}

interface

type
  { Same numeric values as the SYMBOL* defines of engine.h. }
  TSymbolKind = (skNonTerminal = 0, skTerminal = 1, skWhiteSpace = 2, skEof = 3,
    skCommentStart = 4, skCommentEnd = 5, skCommentLine = 6, skError = 7);

  { Same numeric values as the ACTION* defines of engine.h. }
  TActionKind = (akShift = 1, akReduce = 2, akGoto = 3, akAccept = 4);

  { Same numeric values as the PARSE* defines of engine.h. }
  TParseStatus = (psAccept = 0, psLexicalError = 1, psTokenError = 2,
    psSyntaxError = 3, psCommentError = 4, psMemoryError = 5);

  TIntArray = array of Integer;

  { Sorted array of UTF-16 code units. }
  TCharSet = array of WideChar;

  { Zero-copy view over UTF-16 code units owned by a TUtf16Text.
    Start = nil means "no data" (e.g. the EOF token). }
  TTextSlice = record
    Start: PWideChar;
    Count: Integer;
    class function Make(AStart: PWideChar; ACount: Integer): TTextSlice; static;
    class function None: TTextSlice; static;
    function HasData: Boolean;
    { Materialises a native string (the only place that copies). }
    function ToString: UnicodeString;
  end;

const
  EofSymbolIndex = 0;   { GOLD convention hard-coded by the C engine }
  ErrorSymbolIndex = 1;
  LinearSearchLimit = 11;

function CharSetOf(const Units: array of Word): TCharSet;
function CharSetContains(const CharSet: TCharSet; Ch: WideChar): Boolean;

implementation

class function TTextSlice.Make(AStart: PWideChar; ACount: Integer): TTextSlice;
begin
  Result.Start := AStart;
  Result.Count := ACount;
end;

class function TTextSlice.None: TTextSlice;
begin
  Result.Start := nil;
  Result.Count := 0;
end;

function TTextSlice.HasData: Boolean;
begin
  Result := Start <> nil;
end;

function TTextSlice.ToString: UnicodeString;
begin
  if Start = nil then
    Result := ''
  else
    SetString(Result, Start, Count);
end;

function CharSetOf(const Units: array of Word): TCharSet;
var
  I, J, Gap: Integer;
  Value: WideChar;
begin
  SetLength(Result, System.Length(Units));
  for I := 0 to High(Units) do
    Result[I] := WideChar(Units[I]);
  { GOLD templates list the characters in any order, CharSetContains needs them sorted:
    shell sort (no extra units, fast enough for the ~65000 entry sets of Unicode categories). }
  Gap := System.Length(Result) div 2;
  while Gap > 0 do
  begin
    for I := Gap to High(Result) do
    begin
      Value := Result[I];
      J := I;
      while (J >= Gap) and (Result[J - Gap] > Value) do
      begin
        Result[J] := Result[J - Gap];
        Dec(J, Gap);
      end;
      Result[J] := Value;
    end;
    Gap := Gap div 2;
  end;
end;

function CharSetContains(const CharSet: TCharSet; Ch: WideChar): Boolean;
var
  Lo, Hi, Mid, Size: Integer;
begin
  Result := False;
  Size := System.Length(CharSet);
  if Size < LinearSearchLimit then
  begin
    for Lo := 0 to Size - 1 do
      if CharSet[Lo] = Ch then
        Exit(True);
    Exit;
  end;
  Lo := 0;
  Hi := Size - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if CharSet[Mid] = Ch then
      Exit(True)
    else if CharSet[Mid] < Ch then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
end;

end.
