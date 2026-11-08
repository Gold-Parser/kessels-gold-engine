{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  DFA tokenizer (RetrieveToken / ReadString of engine.c). }
unit Gold.Engine.Tokenizer;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.FlatTables, Gold.Engine.Text;

type
  { A terminal as the scanner sees it: a view of the text plus its span (see TToken for the conventions).
    A plain record, so scanning allocates nothing. }
  TScannedToken = record
    Symbol: Integer;
    Data: TTextSlice; { no data for EOF }
    Line, Column, Offset: Integer;
    EndLine, EndColumn, EndOffset: Integer;
  end;

  TDfaTokenizer = class
  private
    FTables: TFlatTables;
    FOwnedTables: TFlatTables; { set when built from a plain grammar }
    FText: TUtf16Text;
    FPos: Integer;
    FBase: Integer; { absolute offset of FText[0] }
    FLine: Integer;
    FColumn: Integer;
    FComplete: Boolean;
    function Read(ASymbol, ACount: Integer): TScannedToken;
    function GetOffset: Integer;
  public
    { ATables is compiled once per grammar and must outlive the tokenizer. }
    constructor Create(ATables: TFlatTables; AText: TUtf16Text); overload;
    { Continues a chunked input: ALine, AColumn and AOffset give the position of the first unit of AText. With
      AComplete = False more input may follow, so a token touching the end of AText is not decided yet and
      NextToken returns False. }
    constructor Create(ATables: TFlatTables; AText: TUtf16Text; ALine, AColumn, AOffset: Integer;
      AComplete: Boolean); overload;
    { Compiles (and owns) its own tables; prefer sharing one TFlatTables. }
    constructor Create(AGrammar: TGrammar; AText: TUtf16Text); overload;
    destructor Destroy; override;
    { Longest-match scan. EOF yields symbol 0 and no data; an unmatched character yields the Error symbol (1)
      with one code unit. Returns False when a chunked input must grow before the token can be decided. }
    function NextToken(out AToken: TScannedToken): Boolean;
    { Skips the rest of the current line including its terminator (after a line-comment symbol). Returns False
      when a chunked input ended before the line break (or right after a CR that might be followed by an LF);
      the units seen so far are consumed and the call is repeated after more input arrived. }
    function SkipLineComment: Boolean;
    { The units that have not been consumed yet (a copy). }
    function Remaining: UnicodeString;
    { Declares that no more input follows. }
    procedure SetComplete;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
    { Absolute index (UTF-16 units) of the next unit to read. }
    property Offset: Integer read GetOffset;
    property Complete: Boolean read FComplete;
  end;

implementation

constructor TDfaTokenizer.Create(ATables: TFlatTables; AText: TUtf16Text);
begin
  Create(ATables, AText, 1, 1, 0, True);
end;

constructor TDfaTokenizer.Create(ATables: TFlatTables; AText: TUtf16Text; ALine, AColumn, AOffset: Integer;
  AComplete: Boolean);
begin
  inherited Create;
  FTables := ATables;
  FText := AText;
  FPos := 0;
  FBase := AOffset;
  FLine := ALine;
  FColumn := AColumn;
  FComplete := AComplete;
end;

constructor TDfaTokenizer.Create(AGrammar: TGrammar; AText: TUtf16Text);
begin
  Create(TFlatTables.Create(AGrammar), AText);
  FOwnedTables := FTables;
end;

destructor TDfaTokenizer.Destroy;
begin
  FOwnedTables.Free;
  inherited;
end;

function TDfaTokenizer.GetOffset: Integer;
begin
  Result := FBase + FPos;
end;

procedure TDfaTokenizer.SetComplete;
begin
  FComplete := True;
end;

function TDfaTokenizer.Remaining: UnicodeString;
begin
  Result := FText.Slice(FPos, FText.Count - FPos).ToString;
end;

function TDfaTokenizer.Read(ASymbol, ACount: Integer): TScannedToken;
var
  I, Size: Integer;
  Ch: WideChar;
begin
  Result.Symbol := ASymbol;
  Result.Data := FText.Slice(FPos, ACount);
  Result.Line := FLine;
  Result.Column := FColumn;
  Result.Offset := FBase + FPos;
  Size := FText.Count;
  for I := 1 to ACount do
  begin
    Ch := FText.At(FPos);
    if (Ch = #13) and (FPos + 1 < Size) and (FText.At(FPos + 1) <> #10) then
    begin
      Inc(FLine);
      FColumn := 0;
    end;
    if Ch = #10 then
    begin
      Inc(FLine);
      FColumn := 0;
    end;
    Inc(FPos);
    Inc(FColumn);
  end;
  Result.EndLine := FLine;
  Result.EndColumn := FColumn;
  Result.EndOffset := FBase + FPos;
end;

function TDfaTokenizer.NextToken(out AToken: TScannedToken): Boolean;
var
  Tables: TFlatTables;
  Dfa, Len, AcceptDfa, AcceptLen, Target, Size: Integer;
begin
  Size := FText.Count;
  if FPos >= Size then
  begin
    if not FComplete then
      Exit(False);
    AToken.Symbol := EofSymbolIndex;
    AToken.Data := TTextSlice.None;
    AToken.Line := FLine;
    AToken.Column := FColumn;
    AToken.Offset := Offset;
    AToken.EndLine := FLine;
    AToken.EndColumn := FColumn;
    AToken.EndOffset := Offset;
    Exit(True);
  end;
  Tables := FTables;
  Dfa := Tables.Grammar.InitialDfaState;
  Len := 0;
  AcceptDfa := -1;
  AcceptLen := 0;
  while FPos + Len < Size do
  begin
    if Tables.DfaAccept(Dfa) >= 0 then
    begin
      AcceptDfa := Dfa;
      AcceptLen := Len;
    end;
    Target := Tables.DfaNext(Dfa, FText.At(FPos + Len));
    if Target < 0 then
      Break;
    Dfa := Target;
    Inc(Len);
  end;
  if (not FComplete) and (FPos + Len >= Size) then
    Exit(False); { the match might still grow }
  if Tables.DfaAccept(Dfa) >= 0 then
    AToken := Read(Tables.DfaAccept(Dfa), Len)
  else if AcceptDfa >= 0 then
    AToken := Read(Tables.DfaAccept(AcceptDfa), AcceptLen)
  else
    AToken := Read(ErrorSymbolIndex, 1);
  Result := True;
end;

function TDfaTokenizer.SkipLineComment: Boolean;
var
  Size: Integer;
begin
  Size := FText.Count;
  while (FPos < Size) and (FText.At(FPos) <> #13) and (FText.At(FPos) <> #10) do
    Inc(FPos);
  if (not FComplete) and ((FPos >= Size) or ((FText.At(FPos) = #13) and (FPos + 1 >= Size))) then
    Exit(False);
  if (FPos < Size) and (FText.At(FPos) = #13) then
    Inc(FPos);
  if (FPos < Size) and (FText.At(FPos) = #10) then
    Inc(FPos);
  Inc(FLine);
  FColumn := 1;
  Result := True;
end;

end.
