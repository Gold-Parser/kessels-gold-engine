{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  DFA tokenizer (RetrieveToken / ReadString of engine.c). }
unit Gold.Engine.Tokenizer;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.Text;

type
  TDfaTokenizer = class
  private
    FGrammar: TGrammar;
    FText: TUtf16Text;
    FPos: Integer;
    FLine: Integer;
    FColumn: Integer;
    function Read(ACount: Integer): TTextSlice;
  public
    constructor Create(AGrammar: TGrammar; AText: TUtf16Text);
    { Longest-match scan. EOF yields symbol 0 and no data; an unmatched
      character yields the Error symbol (1) with one code unit. }
    procedure NextToken(out ASymbol: Integer; out AData: TTextSlice);
    procedure SkipLineComment;
    property Line: Integer read FLine;
    property Column: Integer read FColumn;
  end;

implementation

constructor TDfaTokenizer.Create(AGrammar: TGrammar; AText: TUtf16Text);
begin
  inherited Create;
  FGrammar := AGrammar;
  FText := AText;
  FPos := 0;
  FLine := 1;
  FColumn := 1;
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
  States: TDfaStateArray;
  Edges: TDfaEdgeArray;
  Dfa, Len, AcceptDfa, AcceptLen, I, Size: Integer;
  Ch: WideChar;
  Found: Boolean;
begin
  Size := FText.Count;
  if FPos >= Size then
  begin
    ASymbol := EofSymbolIndex;
    AData := TTextSlice.None;
    Exit;
  end;
  States := FGrammar.DfaStates;
  Dfa := FGrammar.InitialDfaState;
  Len := 0;
  AcceptDfa := -1;
  AcceptLen := 0;
  while FPos + Len < Size do
  begin
    if States[Dfa].AcceptSymbol >= 0 then
    begin
      AcceptDfa := Dfa;
      AcceptLen := Len;
    end;
    Ch := FText.At(FPos + Len);
    Edges := States[Dfa].Edges;
    Found := False;
    for I := 0 to High(Edges) do
      if CharSetContains(Edges[I].CharacterSet, Ch) then
      begin
        Found := True;
        Break;
      end;
    if not Found then
      Break;
    Dfa := Edges[I].TargetState;
    Inc(Len);
  end;
  if States[Dfa].AcceptSymbol >= 0 then
  begin
    ASymbol := States[Dfa].AcceptSymbol;
    AData := Read(Len);
  end
  else if AcceptDfa >= 0 then
  begin
    ASymbol := States[AcceptDfa].AcceptSymbol;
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
