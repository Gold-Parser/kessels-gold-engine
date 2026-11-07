{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  DFA tokenizer (RetrieveToken / ReadString of engine.c). }
unit Gold.Engine.Tokenizer;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.FlatTables, Gold.Engine.Text;

type
  TDfaTokenizer = class
  private
    FTables: TFlatTables;
    FOwnedTables: TFlatTables; { set when built from a plain grammar }
    FText: TUtf16Text;
    FPos: Integer;
    FLine: Integer;
    FColumn: Integer;
    function Read(ACount: Integer): TTextSlice;
  public
    { ATables is compiled once per grammar and must outlive the tokenizer. }
    constructor Create(ATables: TFlatTables; AText: TUtf16Text); overload;
    { Compiles (and owns) its own tables; prefer sharing one TFlatTables. }
    constructor Create(AGrammar: TGrammar; AText: TUtf16Text); overload;
    destructor Destroy; override;
    { Longest-match scan. EOF yields symbol 0 and no data; an unmatched
      character yields the Error symbol (1) with one code unit. }
    procedure NextToken(out ASymbol: Integer; out AData: TTextSlice);
    procedure SkipLineComment;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
  end;

implementation

constructor TDfaTokenizer.Create(ATables: TFlatTables; AText: TUtf16Text);
begin
  inherited Create;
  FTables := ATables;
  FText := AText;
  FPos := 0;
  FLine := 1;
  FColumn := 1;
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

function TDfaTokenizer.Read(ACount: Integer): TTextSlice;
var
  I, Size: Integer;
  Ch: WideChar;
begin
  Result := FText.Slice(FPos, ACount);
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
end;

procedure TDfaTokenizer.NextToken(out ASymbol: Integer; out AData: TTextSlice);
var
  Tables: TFlatTables;
  Dfa, Len, AcceptDfa, AcceptLen, Target, Size: Integer;
begin
  Size := FText.Count;
  if FPos >= Size then
  begin
    ASymbol := EofSymbolIndex;
    AData := TTextSlice.None;
    Exit;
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
  if Tables.DfaAccept(Dfa) >= 0 then
  begin
    ASymbol := Tables.DfaAccept(Dfa);
    AData := Read(Len);
  end
  else if AcceptDfa >= 0 then
  begin
    ASymbol := Tables.DfaAccept(AcceptDfa);
    AData := Read(AcceptLen);
  end
  else
  begin
    ASymbol := ErrorSymbolIndex;
    AData := Read(1);
  end;
end;

procedure TDfaTokenizer.SkipLineComment;
var
  Size: Integer;
begin
  Size := FText.Count;
  while (FPos < Size) and (FText.At(FPos) <> #13) and (FText.At(FPos) <> #10) do
    Inc(FPos);
  if (FPos < Size) and (FText.At(FPos) = #13) then
    Inc(FPos);
  if (FPos < Size) and (FText.At(FPos) = #10) then
    Inc(FPos);
  Inc(FLine);
  FColumn := 1;
end;

end.
