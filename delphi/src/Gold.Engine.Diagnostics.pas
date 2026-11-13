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

type
  TNameArray = array of UnicodeString;

  { A position: Offset is a UTF-16 code-unit index; Line and Column are 1-based. }
  TDiagPosition = record
    Offset, Line, Column: Integer;
  end;

  { Half-open range of the offending token. }
  TDiagRange = record
    Start, Stop: TDiagPosition;
  end;

  { The token that was found; HasText is False at the end of input. }
  TDiagFound = record
    Symbol: UnicodeString;
    Text: UnicodeString;
    HasText: Boolean;
  end;

  { A suggestion: Kind is 'did-you-mean'; Replacement would replace the diagnostic's range. }
  THint = record
    Kind, Message, Replacement: UnicodeString;
  end;
  THintArray = array of THint;

  { Structured error (see docs/DIAGNOSTICS.md): the data step of FormatError. Range, Found and Caption (the label)
    exist only when HasRange / HasFound / HasCaption; Expected holds terminal names (EOF is 'EOF') and is empty
    unless the error is a syntax error. Code is syntax-error, lexical-error, tokenizer-error, comment-error or
    memory-error. }
  TDiagnostic = record
    Severity, Code, Message: UnicodeString;
    Caption: UnicodeString;
    HasCaption: Boolean;
    Source: UnicodeString;
    HasRange: Boolean;
    Range: TDiagRange;
    HasFound: Boolean;
    Found: TDiagFound;
    Expected: TNameArray;
    Hints: THintArray; { suggestions such as "did you mean" }
  end;

  TDiagnosticArray = array of TDiagnostic;

{ Optimal-string-alignment (Damerau-Levenshtein) distance of two UTF-16 strings, ASCII case-insensitive: insertions,
  deletions, substitutions and swaps of two neighbouring units each cost 1. }
function EditDistance(const ALeft, ARight: UnicodeString): Integer;

{ Does the grammar's DFA read exactly AUnits as one token of ASymbol? True for a keyword spelled as its terminal's
  name, false for a class such as Number whose name is not text it matches. }
function LexesAs(AGrammar: TGrammar; ASymbol: Integer; const AUnits: UnicodeString): Boolean;

{ The expected keyword closest to a misspelled word (False when there is none). Candidates are the expected terminals
  whose name is a word that the grammar's own DFA reads back as that terminal (so then, not Number); the found text
  must be a word of 2 to 64 units that is not itself a keyword spelled correctly. The distance must not exceed
  max(1, max(found length, candidate length) div 3); the nearest wins, the first in index order on a tie. }
function DidYouMean(AGrammar: TGrammar; AFoundSymbol: Integer; const AFound: UnicodeString;
  const AExpected: TIntArray; out AHint: THint): Boolean;

{ Data step of FormatError: False when the parse was accepted, else the Diagnostic of the failure. Needs no source text. }
function Diagnose(AGrammar: TGrammar; AResult: TParseResult; const ASourceName: UnicodeString;
  out ADiagnostic: TDiagnostic): Boolean;

{ Every error of a parse: the recovered errors in input order, or the single error, or an empty array. }
function DiagnoseAll(AGrammar: TGrammar; AResult: TParseResult; const ASourceName: UnicodeString): TDiagnosticArray;

{ Render step: the compiler-style message (lines separated by #10) of a diagnostic; AText is the parsed input. }
function RenderText(const ADiagnostic: TDiagnostic; AText: TUtf16Text): UnicodeString;

{ One diagnostic as a JSON object: severity code message label source range found expected. Compact, or
  JSON.stringify(v, null, 2) layout when APretty; byte-identical in every language port. }
function RenderJson(const ADiagnostic: TDiagnostic; APretty: Boolean = False): UnicodeString;
{ A JSON array of RenderJson objects ('[]' for none). }
function RenderJsonList(const ADiagnostics: TDiagnosticArray; APretty: Boolean = False): UnicodeString;
{ One diagnostic as a Language Server Protocol Diagnostic object (0-based range, severity 1 = Error). }
function RenderLsp(const ADiagnostic: TDiagnostic; APretty: Boolean = False;
  const ATool: UnicodeString = 'kessels-gold'): UnicodeString;
{ The diagnostics array of textDocument/publishDiagnostics. }
function RenderLspList(const ADiagnostics: TDiagnosticArray; APretty: Boolean = False;
  const ATool: UnicodeString = 'kessels-gold'): UnicodeString;

{ Multi-line message (lines separated by #10) for a failed parse; '' when the parse was accepted:
  RenderText(Diagnose(...)). }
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

function JoinNames(const ANames: TNameArray; ACount: Integer): UnicodeString;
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

function NameList(const ANames: TNameArray): UnicodeString;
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

const
  MaxSuggestUnits = 64;

function Fold(AUnit: Word): Word;
begin
  if (AUnit >= 65) and (AUnit <= 90) then
    Result := AUnit + 32
  else
    Result := AUnit;
end;

{ ASCII letters, digits and _, not starting with a digit. }
function WordLike(const AUnits: UnicodeString): Boolean;
var
  I: Integer;
  U: Word;
begin
  Result := False;
  if System.Length(AUnits) = 0 then
    Exit;
  U := Ord(AUnits[1]);
  if (U >= 48) and (U <= 57) then
    Exit;
  for I := 1 to System.Length(AUnits) do
  begin
    U := Ord(AUnits[I]);
    if not (((U >= 65) and (U <= 90)) or ((U >= 97) and (U <= 122)) or ((U >= 48) and (U <= 57)) or (U = 95)) then
      Exit;
  end;
  Result := True;
end;

function EditDistance(const ALeft, ARight: UnicodeString): Integer;
var
  N, M, I, J, Cost, Best: Integer;
  Previous2, Previous, Row: array of Integer;
begin
  N := System.Length(ALeft);
  M := System.Length(ARight);
  SetLength(Previous2, M + 1);
  SetLength(Previous, M + 1);
  SetLength(Row, M + 1);
  for J := 0 to M do
    Previous[J] := J;
  for I := 1 to N do
  begin
    Row[0] := I;
    for J := 1 to M do
    begin
      if Fold(Ord(ALeft[I])) = Fold(Ord(ARight[J])) then
        Cost := 0
      else
        Cost := 1;
      Best := Previous[J] + 1;
      if Row[J - 1] + 1 < Best then
        Best := Row[J - 1] + 1;
      if Previous[J - 1] + Cost < Best then
        Best := Previous[J - 1] + Cost;
      if (I > 1) and (J > 1) and (Fold(Ord(ALeft[I])) = Fold(Ord(ARight[J - 1]))) and
         (Fold(Ord(ALeft[I - 1])) = Fold(Ord(ARight[J]))) and (Previous2[J - 2] + 1 < Best) then
        Best := Previous2[J - 2] + 1;
      Row[J] := Best;
    end;
    Previous2 := Copy(Previous);
    Previous := Copy(Row);
  end;
  Result := Previous[M];
end;

function LexesAs(AGrammar: TGrammar; ASymbol: Integer; const AUnits: UnicodeString): Boolean;
var
  State, Next, I, E, K: Integer;
  Edge: TDfaEdge;
begin
  Result := False;
  State := AGrammar.InitialDfaState;
  for I := 1 to System.Length(AUnits) do
  begin
    Next := -1;
    for E := 0 to High(AGrammar.DfaStates[State].Edges) do
    begin
      Edge := AGrammar.DfaStates[State].Edges[E];
      for K := 0 to High(Edge.CharacterSet) do
        if Edge.CharacterSet[K] = AUnits[I] then
        begin
          Next := Edge.TargetState;
          Break;
        end;
      if Next >= 0 then
        Break;
    end;
    if Next < 0 then
      Exit;
    State := Next;
  end;
  Result := AGrammar.DfaStates[State].AcceptSymbol = ASymbol;
end;

function DidYouMean(AGrammar: TGrammar; AFoundSymbol: Integer; const AFound: UnicodeString;
  const AExpected: TIntArray; out AHint: THint): Boolean;
var
  I, Symbol, Distance, BestDistance, Limit: Integer;
  Name, BestName: UnicodeString;
begin
  Result := False;
  AHint := Default(THint);
  if (System.Length(AFound) < 2) or (System.Length(AFound) > MaxSuggestUnits) or not WordLike(AFound) then
    Exit;
  if AGrammar.Symbols[AFoundSymbol].Name = AFound then
    Exit; { a keyword spelled correctly, just in the wrong place }
  BestDistance := -1;
  BestName := '';
  for I := 0 to High(AExpected) do
  begin
    Symbol := AExpected[I];
    if (AGrammar.Symbols[Symbol].Kind <> skTerminal) or (Symbol = AFoundSymbol) then
      Continue;
    Name := AGrammar.Symbols[Symbol].Name;
    if (System.Length(Name) < 2) or not WordLike(Name) or not LexesAs(AGrammar, Symbol, Name) then
      Continue;
    Distance := EditDistance(AFound, Name);
    Limit := System.Length(AFound);
    if System.Length(Name) > Limit then
      Limit := System.Length(Name);
    Limit := Limit div 3;
    if Limit < 1 then
      Limit := 1;
    if ((Distance = 0) and (Name = AFound)) or (Distance > Limit) then
      Continue;
    if (BestDistance < 0) or (Distance < BestDistance) then
    begin
      BestDistance := Distance;
      BestName := Name;
    end;
  end;
  if BestDistance < 0 then
    Exit;
  AHint.Kind := 'did-you-mean';
  AHint.Message := 'did you mean `' + BestName + '`?';
  AHint.Replacement := BestName;
  Result := True;
end;

function WellFormed(const AData: TTextSlice): UnicodeString;
var
  I: Integer;
  U, V: Word;
begin
  Result := '';
  I := 0;
  while I < AData.Count do
  begin
    U := Ord(AData.Start[I]);
    if (U >= $D800) and (U <= $DBFF) and (I + 1 < AData.Count) and
       (Ord(AData.Start[I + 1]) >= $DC00) and (Ord(AData.Start[I + 1]) <= $DFFF) then
    begin
      V := Ord(AData.Start[I + 1]);
      Result := Result + WideChar(U) + WideChar(V);
      Inc(I);
    end
    else if (U >= $D800) and (U <= $DFFF) then
      Result := Result + WideChar($FFFD)
    else
      Result := Result + WideChar(U);
    Inc(I);
  end;
end;

function Diagnose(AGrammar: TGrammar; AResult: TParseResult; const ASourceName: UnicodeString;
  out ADiagnostic: TDiagnostic): Boolean;
var
  Token: TToken;
  Shown, Found, Message, Caption, Code: UnicodeString;
  Names: TNameArray;
  Expected: TIntArray;
  HasData: Boolean;
  I: Integer;
  FoundUnits: UnicodeString;
  Hint: THint;
begin
  Result := False;
  ADiagnostic := Default(TDiagnostic);
  if AResult.Status = psAccept then
    Exit;
  Result := True;
  ADiagnostic.Severity := 'error';
  ADiagnostic.Source := ASourceName;
  if AResult.Status = psMemoryError then
  begin
    ADiagnostic.Code := 'memory-error';
    ADiagnostic.Message := 'out of memory';
    Exit;
  end;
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
        SetLength(ADiagnostic.Expected, System.Length(Expected));
        for I := 0 to High(Expected) do
        begin
          Names[I] := SymbolName(AGrammar, Expected[I]);
          ADiagnostic.Expected[I] := AGrammar.Symbols[Expected[I]].Name;
        end;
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
        Code := 'syntax-error';
      end;
    psLexicalError:
      begin
        Message := 'unexpected character ' + Found;
        Caption := 'not recognised';
        Code := 'lexical-error';
      end;
    psTokenError:
      begin
        Message := 'invalid token ' + Found;
        Caption := 'invalid token';
        Code := 'tokenizer-error';
      end;
  else
    Message := 'unterminated comment';
    Caption := 'comment starts here';
    Code := 'comment-error';
  end;
  ADiagnostic.Code := Code;
  ADiagnostic.Message := Message;
  if Token = nil then
    Exit;
  ADiagnostic.Caption := Caption;
  ADiagnostic.HasCaption := True;
  ADiagnostic.HasRange := True;
  ADiagnostic.Range.Start.Offset := Token.Offset;
  ADiagnostic.Range.Start.Line := Token.Line;
  ADiagnostic.Range.Start.Column := Token.Column;
  ADiagnostic.Range.Stop.Offset := Token.EndOffset;
  ADiagnostic.Range.Stop.Line := Token.EndLine;
  ADiagnostic.Range.Stop.Column := Token.EndColumn;
  ADiagnostic.HasFound := True;
  ADiagnostic.Found.Symbol := AGrammar.Symbols[Token.Symbol].Name;
  ADiagnostic.Found.HasText := HasData;
  if HasData then
    ADiagnostic.Found.Text := WellFormed(Token.Data);
  if HasData and (AResult.Status = psSyntaxError) then
  begin
    FoundUnits := '';
    for I := 0 to Token.Data.Count - 1 do
      FoundUnits := FoundUnits + Token.Data.Start[I];
    if DidYouMean(AGrammar, Token.Symbol, FoundUnits, Expected, Hint) then
    begin
      SetLength(ADiagnostic.Hints, 1);
      ADiagnostic.Hints[0] := Hint;
    end;
  end;
end;

function DiagnoseAll(AGrammar: TGrammar; AResult: TParseResult; const ASourceName: UnicodeString): TDiagnosticArray;
var
  I: Integer;
  D: TDiagnostic;
begin
  Result := nil;
  if AResult.Errors.Count = 0 then
  begin
    if Diagnose(AGrammar, AResult, ASourceName, D) then
    begin
      SetLength(Result, 1);
      Result[0] := D;
    end;
    Exit;
  end;
  for I := 0 to AResult.Errors.Count - 1 do
    if Diagnose(AGrammar, AResult.Errors[I], ASourceName, D) then
    begin
      SetLength(Result, System.Length(Result) + 1);
      Result[High(Result)] := D;
    end;
end;

function RenderText(const ADiagnostic: TDiagnostic; AText: TUtf16Text): UnicodeString;
var
  I: Integer;
begin
  Result := ADiagnostic.Severity + ': ' + ADiagnostic.Message;
  if not ADiagnostic.HasRange then
    Exit;
  Result := Result + #10 + Snippet(AText, ADiagnostic.Range.Start.Line, ADiagnostic.Range.Start.Column,
    ADiagnostic.Range.Stop.Offset - ADiagnostic.Range.Start.Offset, ADiagnostic.Caption, ADiagnostic.Source);
  for I := 0 to High(ADiagnostic.Hints) do
    Result := Result + #10 + StringOfChar(' ', System.Length(UnicodeString(IntToStr(ADiagnostic.Range.Start.Line)))) +
      ' = help: ' + ADiagnostic.Hints[I].Message;
end;

function FormatError(AGrammar: TGrammar; AResult: TParseResult; AText: TUtf16Text;
  const ASourceName: UnicodeString): UnicodeString;
var
  D: TDiagnostic;
begin
  Result := '';
  if Diagnose(AGrammar, AResult, ASourceName, D) then
    Result := RenderText(D, AText);
end;

{ ---- JSON and LSP: one writer, so the output is byte-identical in every language ---- }

type
  TJsonWriter = class
  private
    FOut: UnicodeString;
    FPretty: Boolean;
    FIsObject: array of Boolean;
    FHasItems: array of Boolean;
    procedure Separate;
    procedure Escape(const AText: UnicodeString);
    procedure Open(AChar: WideChar; AIsObject: Boolean);
    procedure Close(AChar: WideChar);
  public
    constructor Create(APretty: Boolean);
    procedure BeginObject;
    procedure EndObject;
    procedure BeginArray;
    procedure EndArray;
    procedure Key(const AName: UnicodeString);
    procedure Str(const AValue: UnicodeString);
    procedure OptStr(AHas: Boolean; const AValue: UnicodeString);
    procedure Int(AValue: Integer);
    procedure Null;
    property Text: UnicodeString read FOut;
  end;

constructor TJsonWriter.Create(APretty: Boolean);
begin
  inherited Create;
  FPretty := APretty;
end;

{ Comma and line break before an object key or an array element. }
procedure TJsonWriter.Separate;
var
  Top: Integer;
begin
  Top := System.Length(FHasItems) - 1;
  if FHasItems[Top] then
    FOut := FOut + ',';
  FHasItems[Top] := True;
  if FPretty then
    FOut := FOut + #10 + StringOfChar(' ', 2 * System.Length(FHasItems));
end;

procedure TJsonWriter.Escape(const AText: UnicodeString);
var
  I: Integer;
  C: Word;
begin
  FOut := FOut + '"';
  for I := 1 to System.Length(AText) do
  begin
    C := Ord(AText[I]);
    case C of
      34: FOut := FOut + '\"';
      92: FOut := FOut + '\\';
      8: FOut := FOut + '\b';
      9: FOut := FOut + '\t';
      10: FOut := FOut + '\n';
      12: FOut := FOut + '\f';
      13: FOut := FOut + '\r';
    else
      if C < 32 then
        FOut := FOut + '\u' + UnicodeString(LowerCase(IntToHex(C, 4)))
      else
        FOut := FOut + AText[I];
    end;
  end;
  FOut := FOut + '"';
end;

procedure TJsonWriter.Open(AChar: WideChar; AIsObject: Boolean);
begin
  { an array element needs its separator; an object value follows its key }
  if (System.Length(FHasItems) > 0) and not FIsObject[High(FIsObject)] then
    Separate;
  FOut := FOut + AChar;
  SetLength(FIsObject, System.Length(FIsObject) + 1);
  SetLength(FHasItems, System.Length(FHasItems) + 1);
  FIsObject[High(FIsObject)] := AIsObject;
  FHasItems[High(FHasItems)] := False;
end;

procedure TJsonWriter.Close(AChar: WideChar);
var
  Had: Boolean;
begin
  Had := FHasItems[High(FHasItems)];
  SetLength(FIsObject, System.Length(FIsObject) - 1);
  SetLength(FHasItems, System.Length(FHasItems) - 1);
  if Had and FPretty then
    FOut := FOut + #10 + StringOfChar(' ', 2 * System.Length(FHasItems));
  FOut := FOut + AChar;
end;

procedure TJsonWriter.BeginObject;
begin
  Open('{', True);
end;

procedure TJsonWriter.EndObject;
begin
  Close('}');
end;

procedure TJsonWriter.BeginArray;
begin
  Open('[', False);
end;

procedure TJsonWriter.EndArray;
begin
  Close(']');
end;

procedure TJsonWriter.Key(const AName: UnicodeString);
begin
  Separate;
  Escape(AName);
  FOut := FOut + ':';
  if FPretty then
    FOut := FOut + ' ';
end;

procedure TJsonWriter.Str(const AValue: UnicodeString);
begin
  if (System.Length(FHasItems) > 0) and not FIsObject[High(FIsObject)] then
    Separate;
  Escape(AValue);
end;

procedure TJsonWriter.OptStr(AHas: Boolean; const AValue: UnicodeString);
begin
  if AHas then
    Str(AValue)
  else
    Null;
end;

procedure TJsonWriter.Int(AValue: Integer);
begin
  if (System.Length(FHasItems) > 0) and not FIsObject[High(FIsObject)] then
    Separate;
  FOut := FOut + UnicodeString(IntToStr(AValue));
end;

procedure TJsonWriter.Null;
begin
  if (System.Length(FHasItems) > 0) and not FIsObject[High(FIsObject)] then
    Separate;
  FOut := FOut + 'null';
end;

procedure WritePosition(W: TJsonWriter; const APosition: TDiagPosition);
begin
  W.BeginObject;
  W.Key('offset'); W.Int(APosition.Offset);
  W.Key('line'); W.Int(APosition.Line);
  W.Key('column'); W.Int(APosition.Column);
  W.EndObject;
end;

procedure WriteFound(W: TJsonWriter; const ADiagnostic: TDiagnostic);
begin
  if not ADiagnostic.HasFound then
  begin
    W.Null;
    Exit;
  end;
  W.BeginObject;
  W.Key('symbol'); W.Str(ADiagnostic.Found.Symbol);
  W.Key('text'); W.OptStr(ADiagnostic.Found.HasText, ADiagnostic.Found.Text);
  W.EndObject;
end;

procedure WriteExpected(W: TJsonWriter; const ADiagnostic: TDiagnostic);
var
  I: Integer;
begin
  W.BeginArray;
  for I := 0 to High(ADiagnostic.Expected) do
    W.Str(ADiagnostic.Expected[I]);
  W.EndArray;
end;

procedure WriteHints(W: TJsonWriter; const D: TDiagnostic);
var
  I: Integer;
begin
  W.BeginArray;
  for I := 0 to High(D.Hints) do
  begin
    W.BeginObject;
    W.Key('kind'); W.Str(D.Hints[I].Kind);
    W.Key('message'); W.Str(D.Hints[I].Message);
    W.Key('replacement'); W.Str(D.Hints[I].Replacement);
    W.EndObject;
  end;
  W.EndArray;
end;

procedure WriteJsonObject(W: TJsonWriter; const D: TDiagnostic);
begin
  W.BeginObject;
  W.Key('severity'); W.Str(D.Severity);
  W.Key('code'); W.Str(D.Code);
  W.Key('message'); W.Str(D.Message);
  W.Key('label'); W.OptStr(D.HasCaption, D.Caption);
  W.Key('source'); W.Str(D.Source);
  W.Key('range');
  if D.HasRange then
  begin
    W.BeginObject;
    W.Key('start'); WritePosition(W, D.Range.Start);
    W.Key('end'); WritePosition(W, D.Range.Stop);
    W.EndObject;
  end
  else
    W.Null;
  W.Key('found'); WriteFound(W, D);
  W.Key('expected'); WriteExpected(W, D);
  W.Key('hints'); WriteHints(W, D);
  W.EndObject;
end;

procedure WriteLspPosition(W: TJsonWriter; ALine, ACharacter: Integer);
begin
  W.BeginObject;
  W.Key('line'); W.Int(ALine);
  W.Key('character'); W.Int(ACharacter);
  W.EndObject;
end;

procedure WriteLspObject(W: TJsonWriter; const D: TDiagnostic; const ATool: UnicodeString);
begin
  W.BeginObject;
  W.Key('range');
  W.BeginObject;
  W.Key('start');
  if D.HasRange then
    WriteLspPosition(W, D.Range.Start.Line - 1, D.Range.Start.Column - 1)
  else
    WriteLspPosition(W, 0, 0);
  W.Key('end');
  if D.HasRange then
    WriteLspPosition(W, D.Range.Stop.Line - 1, D.Range.Stop.Column - 1)
  else
    WriteLspPosition(W, 0, 0);
  W.EndObject;
  W.Key('severity'); W.Int(1);
  W.Key('code'); W.Str(D.Code);
  W.Key('source'); W.Str(ATool);
  W.Key('message'); W.Str(D.Message);
  W.Key('data');
  W.BeginObject;
  W.Key('file'); W.Str(D.Source);
  W.Key('label'); W.OptStr(D.HasCaption, D.Caption);
  W.Key('found'); WriteFound(W, D);
  W.Key('expected'); WriteExpected(W, D);
  W.Key('hints'); WriteHints(W, D);
  W.EndObject;
  W.EndObject;
end;

function RenderJson(const ADiagnostic: TDiagnostic; APretty: Boolean): UnicodeString;
var
  W: TJsonWriter;
begin
  W := TJsonWriter.Create(APretty);
  try
    WriteJsonObject(W, ADiagnostic);
    Result := W.Text;
  finally
    W.Free;
  end;
end;

function RenderJsonList(const ADiagnostics: TDiagnosticArray; APretty: Boolean): UnicodeString;
var
  W: TJsonWriter;
  I: Integer;
begin
  W := TJsonWriter.Create(APretty);
  try
    W.BeginArray;
    for I := 0 to High(ADiagnostics) do
      WriteJsonObject(W, ADiagnostics[I]);
    W.EndArray;
    Result := W.Text;
  finally
    W.Free;
  end;
end;

function RenderLsp(const ADiagnostic: TDiagnostic; APretty: Boolean; const ATool: UnicodeString): UnicodeString;
var
  W: TJsonWriter;
begin
  W := TJsonWriter.Create(APretty);
  try
    WriteLspObject(W, ADiagnostic, ATool);
    Result := W.Text;
  finally
    W.Free;
  end;
end;

function RenderLspList(const ADiagnostics: TDiagnosticArray; APretty: Boolean;
  const ATool: UnicodeString): UnicodeString;
var
  W: TJsonWriter;
  I: Integer;
begin
  W := TJsonWriter.Create(APretty);
  try
    W.BeginArray;
    for I := 0 to High(ADiagnostics) do
      WriteLspObject(W, ADiagnostics[I], ATool);
    W.EndArray;
    Result := W.Text;
  finally
    W.Free;
  end;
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
