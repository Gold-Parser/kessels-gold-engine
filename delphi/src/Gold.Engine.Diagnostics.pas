{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
  Added on top of the engine port; the layout is identical in every language port. }
unit Gold.Engine.Diagnostics;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.Text, Gold.Engine.Token, Gold.Engine.Lalr, Gold.Engine.Parser;

{ Terminals the LALR state accepts, ascending by index with EOF last. }
function ExpectedSymbols(AGrammar: TGrammar; ALalrState: Integer): TIntArray;

{ Terminals that really are acceptable next, ascending by index with EOF last. Each terminal is dry-run on a
  copy of the state stack as it was before the failing token triggered its reductions, so LALR lookahead
  merging cannot add or hide entries. }
function ExactExpectedSymbols(AGrammar: TGrammar; const ALalrStack: TIntArray): TIntArray;

{ Multi-line message (lines separated by #10) for a failed parse; '' when the parse was accepted. }
function FormatError(AGrammar: TGrammar; AResult: TParseResult; AText: TUtf16Text;
  const ASourceName: UnicodeString): UnicodeString;

{ All errors of a parse with error recovery (TParseOptions.SyncTokens): one FormatError block per error, separated by
  blank lines, then 'N error(s) found' (plus a note when MaxErrors stopped the parse). Without recovered errors this
  is FormatError of the result, so it is safe to call on any result. }
function FormatErrors(AGrammar: TGrammar; AResult: TParseResult; AText: TUtf16Text;
  const ASourceName: UnicodeString): UnicodeString;

implementation

uses
{$IFDEF FPC}
  SysUtils;
{$ELSE}
  System.SysUtils;
{$ENDIF}

const
  MaxFoundUnits = 40;
  MaxListed = 6;

type
  TStringArray = array of UnicodeString;

procedure AddSorted(var AItems: TIntArray; AValue: Integer);
var
  I, J: Integer;
begin
  I := 0;
  while (I < Length(AItems)) and (AItems[I] < AValue) do
    Inc(I);
  if (I < Length(AItems)) and (AItems[I] = AValue) then
    Exit;
  SetLength(AItems, Length(AItems) + 1);
  for J := High(AItems) downto I + 1 do
    AItems[J] := AItems[J - 1];
  AItems[I] := AValue;
end;

function ExactExpectedSymbols(AGrammar: TGrammar; const ALalrStack: TIntArray): TIntArray;
var
  Kind: TSymbolKind;
  I, State: Integer;
begin
  Result := nil;
  if System.Length(ALalrStack) = 0 then
    Exit;
  for State in ALalrStack do
    if (State < 0) or (State >= System.Length(AGrammar.LalrStates)) then
      Exit;
  for Kind in [skTerminal, skEof] do
    for I := 0 to High(AGrammar.Symbols) do
      if (AGrammar.Symbols[I].Kind = Kind) and TLalrMachine.Accepts(AGrammar, ALalrStack, I) then
      begin
        SetLength(Result, System.Length(Result) + 1);
        Result[High(Result)] := I;
      end;
end;

function ExpectedSymbols(AGrammar: TGrammar; ALalrState: Integer): TIntArray;
var
  Terminals, Eof: TIntArray;
  Action: TLalrAction;
  I: Integer;
begin
  Result := nil;
  if (ALalrState < 0) or (ALalrState >= Length(AGrammar.LalrStates)) then
    Exit;
  Terminals := nil;
  Eof := nil;
  for Action in AGrammar.LalrStates[ALalrState].Actions do
  begin
    if Action.Kind = akGoto then
      Continue;
    case AGrammar.Symbols[Action.Entry].Kind of
      skTerminal: AddSorted(Terminals, Action.Entry);
      skEof: AddSorted(Eof, Action.Entry);
    end;
  end;
  SetLength(Result, Length(Terminals) + Length(Eof));
  for I := 0 to High(Terminals) do
    Result[I] := Terminals[I];
  for I := 0 to High(Eof) do
    Result[Length(Terminals) + I] := Eof[I];
end;

function SymbolName(AGrammar: TGrammar; ASymbol: Integer): UnicodeString;
begin
  if AGrammar.Symbols[ASymbol].Kind = skEof then
    Result := 'end of input'
  else
    Result := '`' + AGrammar.Symbols[ASymbol].Name + '`';
end;

function JoinNames(const ANames: TStringArray; ACount: Integer): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to ACount - 1 do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + ANames[I];
  end;
end;

function NameList(const ANames: TStringArray): UnicodeString;
var
  N: Integer;
begin
  N := Length(ANames);
  if N = 1 then
    Result := ANames[0]
  else if N <= MaxListed then
    Result := JoinNames(ANames, N - 1) + ' or ' + ANames[N - 1]
  else
    Result := 'one of ' + JoinNames(ANames, MaxListed) + ' or ' +
      UnicodeString(IntToStr(N - MaxListed)) + ' more';
end;

function Quote(const AData: TTextSlice): UnicodeString;
var
  I, Shown: Integer;
  Unit_: Word;
begin
  Result := '';
  Shown := AData.Count;
  if Shown > MaxFoundUnits then
    Shown := MaxFoundUnits;
  for I := 0 to Shown - 1 do
  begin
    Unit_ := Ord(AData.Start[I]);
    if (Unit_ >= 32) and (Unit_ <= 126) then
      Result := Result + WideChar(Unit_)
    else
      Result := Result + '[' + UnicodeString(IntToHex(Unit_, 4)) + ']';
  end;
  Result := '`' + Result;
  if AData.Count > MaxFoundUnits then
    Result := Result + '...';
  Result := Result + '`';
end;

{ [Start, End) of the 1-based line; AEnd excludes the line break. }
procedure LineBounds(AText: TUtf16Text; ALine: Integer; out AStart, AEnd: Integer);
var
  Current, Index, Count: Integer;
  Unit_: WideChar;
begin
  Count := AText.Count;
  AStart := 0;
  Current := 1;
  Index := 0;
  while (Current < ALine) and (Index < Count) do
  begin
    Unit_ := AText.At(Index);
    if (Unit_ = #10) or ((Unit_ = #13) and (Index + 1 < Count) and (AText.At(Index + 1) <> #10)) then
    begin
      Inc(Current);
      AStart := Index + 1;
    end;
    Inc(Index);
  end;
  AEnd := AStart;
  while (AEnd < Count) and (AText.At(AEnd) <> #10) and (AText.At(AEnd) <> #13) do
    Inc(AEnd);
end;

function UnitWidth(AText: TUtf16Text; AIndex, AStart: Integer): Integer;
var
  Unit_: Word;
begin
  Unit_ := Ord(AText.At(AIndex));
  if Unit_ = 9 then
    Result := 4
  else if (Unit_ >= $DC00) and (Unit_ <= $DFFF) and (AIndex > AStart) and
    (Ord(AText.At(AIndex - 1)) >= $D800) and (Ord(AText.At(AIndex - 1)) <= $DBFF) then
    Result := 0
  else
    Result := 1;
end;

function Display(AText: TUtf16Text; AStart, AEnd: Integer): UnicodeString;
var
  I: Integer;
  Unit_: Word;
begin
  Result := '';
  for I := AStart to AEnd - 1 do
  begin
    Unit_ := Ord(AText.At(I));
    if Unit_ = 9 then
      Result := Result + '    '
    else if (Unit_ < 32) or (Unit_ = 127) then
      Result := Result + '?'
    else
      Result := Result + WideChar(Unit_);
  end;
end;

function Numbered(ANumber, AGutter: Integer; const ARow: UnicodeString): UnicodeString;
var
  Digits: UnicodeString;
begin
  Digits := UnicodeString(IntToStr(ANumber));
  Result := StringOfChar(' ', AGutter - Length(Digits)) + Digits + ' |';
  if ARow <> '' then
    Result := Result + ' ' + ARow;
end;

function Snippet(AText: TUtf16Text; ALine, AColumn, ALength: Integer; const ALabel, ASourceName: UnicodeString): UnicodeString;
var
  Start, Finish, First, Last, Offset, Span, I, Gutter, PreviousStart, PreviousEnd: Integer;
  Pad: UnicodeString;
begin
  LineBounds(AText, ALine, Start, Finish);
  First := Start + AColumn - 1;
  if First > Finish then First := Finish;
  if First < Start then First := Start;
  Last := First + ALength;
  if Last > Finish then Last := Finish;
  if Last < First then Last := First;
  Offset := 0;
  for I := Start to First - 1 do
    Inc(Offset, UnitWidth(AText, I, Start));
  Span := 0;
  for I := First to Last - 1 do
    Inc(Span, UnitWidth(AText, I, Start));
  if Span < 1 then
    Span := 1;
  Gutter := Length(IntToStr(ALine));
  Pad := StringOfChar(' ', Gutter);

  Result := Pad + '--> ' + ASourceName + ':' + UnicodeString(IntToStr(ALine)) + ':' +
    UnicodeString(IntToStr(AColumn)) + #10 + Pad + ' |' + #10;
  if ALine > 1 then
  begin
    LineBounds(AText, ALine - 1, PreviousStart, PreviousEnd);
    Result := Result + Numbered(ALine - 1, Gutter, Display(AText, PreviousStart, PreviousEnd)) + #10;
  end;
  Result := Result + Numbered(ALine, Gutter, Display(AText, Start, Finish)) + #10 +
    Pad + ' | ' + StringOfChar(' ', Offset) + StringOfChar('^', Span) + ' ' + ALabel;
end;

function FormatError(AGrammar: TGrammar; AResult: TParseResult; AText: TUtf16Text;
  const ASourceName: UnicodeString): UnicodeString;
var
  Token: TToken;
  Shown, Found, Message, Caption: UnicodeString;
  Names: TStringArray;
  Expected: TIntArray;
  HasData: Boolean;
  I, Length_: Integer;
begin
  Result := '';
  if AResult.Status = psAccept then
    Exit;
  if AResult.Status = psMemoryError then
    Exit('error: out of memory');
  Token := AResult.Token;
  HasData := (Token <> nil) and Token.Data.HasData;
  Shown := '';
  Found := 'end of input';
  if HasData then
  begin
    Shown := Quote(Token.Data);
    Found := Shown;
  end;
  case AResult.Status of
    psSyntaxError:
      begin
        if System.Length(AResult.LalrStack) > 0 then
          Expected := ExactExpectedSymbols(AGrammar, AResult.LalrStack)
        else
          Expected := ExpectedSymbols(AGrammar, AResult.LalrState);
        SetLength(Names, System.Length(Expected));
        for I := 0 to High(Expected) do
          Names[I] := SymbolName(AGrammar, Expected[I]);
        if System.Length(Names) = 0 then
          Message := 'unexpected ' + Found
        else
          Message := 'expected ' + NameList(Names) + ', found ' + Found;
        if System.Length(Names) = 1 then
          Caption := 'expected ' + Names[0] + ' here'
        else if HasData then
          Caption := 'unexpected token'
        else
          Caption := 'unexpected end of input';
      end;
    psLexicalError:
      begin
        Message := 'unexpected character ' + Found;
        Caption := 'not recognised';
      end;
    psTokenError:
      begin
        Message := 'invalid token ' + Found;
        Caption := 'invalid token';
      end;
  else
    Message := 'unterminated comment';
    Caption := 'comment starts here';
  end;
  if Token = nil then
    Exit('error: ' + Message);
  Length_ := 0;
  if HasData then
    Length_ := Token.Data.Count;
  Result := 'error: ' + Message + #10 + Snippet(AText, Token.Line, Token.Column, Length_, Caption, ASourceName);
end;

function FormatErrors(AGrammar: TGrammar; AResult: TParseResult; AText: TUtf16Text;
  const ASourceName: UnicodeString): UnicodeString;
var
  I, Count: Integer;
begin
  if AResult.Errors.Count = 0 then
    Exit(FormatError(AGrammar, AResult, AText, ASourceName));
  Result := '';
  for I := 0 to AResult.Errors.Count - 1 do
    Result := Result + FormatError(AGrammar, AResult.Errors[I], AText, ASourceName) + #10#10;
  Count := AResult.Errors.Count;
  if Count = 1 then
    Result := Result + '1 error found'
  else
    Result := Result + IntToStr(Count) + ' errors found';
  if AResult.Truncated then
    Result := Result + ' (stopped after ' + IntToStr(Count) + ': too many errors)';
end;

end.
