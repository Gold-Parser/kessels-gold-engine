{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Flat lookup tables compiled once from a TGrammar.
  DFA: a row of 256 targets per state for code units below 256 (first matching edge wins,
  -1 = no edge); other units fall back to the edge scan. LALR: a dense state x symbol grid of
  (target shl 3) or kind cells (0 = no action) while it stays within DenseLimit cells, otherwise
  the linear action scan. }
unit Gold.Engine.FlatTables;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar;

const
  DenseLimit = 4000000;

type
  TFlatTables = class
  private
    FGrammar: TGrammar;
    FDfaAscii: TIntArray;
    FDfaAccept: TIntArray;
    FLalrDense: TIntArray; { empty when the grid would exceed DenseLimit }
    FSymbolCount: Integer;
    FHasDense: Boolean;
  public
    { The grammar must outlive the tables. }
    constructor Create(AGrammar: TGrammar);
    { Target DFA state for ACh or -1. }
    function DfaNext(AState: Integer; ACh: WideChar): Integer; inline;
    function DfaAccept(AState: Integer): Integer; inline;
    { Encoded action (Target shl 3) or Ord(Kind), or 0 when there is none. }
    function LalrCell(AState, ASymbol: Integer): Integer; inline;
    property Grammar: TGrammar read FGrammar;
  end;

implementation

constructor TFlatTables.Create(AGrammar: TGrammar);
var
  States: TDfaStateArray;
  Actions: TLalrActionArray;
  I, J, K, Base, Slot, Target: Integer;
begin
  inherited Create;
  FGrammar := AGrammar;
  States := AGrammar.DfaStates;
  SetLength(FDfaAscii, System.Length(States) * 256);
  SetLength(FDfaAccept, System.Length(States));
  for I := 0 to High(States) do
  begin
    FDfaAccept[I] := States[I].AcceptSymbol;
    for J := 0 to 255 do
    begin
      Target := -1;
      for K := 0 to High(States[I].Edges) do
        if CharSetContains(States[I].Edges[K].CharacterSet, WideChar(J)) then
        begin
          Target := States[I].Edges[K].TargetState;
          Break;
        end;
      FDfaAscii[I * 256 + J] := Target;
    end;
  end;

  FSymbolCount := System.Length(AGrammar.Symbols);
  FHasDense := System.Length(AGrammar.LalrStates) * FSymbolCount <= DenseLimit;
  if FHasDense then
  begin
    SetLength(FLalrDense, System.Length(AGrammar.LalrStates) * FSymbolCount);
    for I := 0 to High(AGrammar.LalrStates) do
    begin
      Base := I * FSymbolCount;
      Actions := AGrammar.LalrStates[I].Actions;
      for J := 0 to High(Actions) do
      begin
        Slot := Base + Actions[J].Entry;
        if FLalrDense[Slot] = 0 then { first action wins }
          FLalrDense[Slot] := (Actions[J].Target shl 3) or Ord(Actions[J].Kind);
      end;
    end;
  end;
end;

function TFlatTables.DfaNext(AState: Integer; ACh: WideChar): Integer;
var
  Edges: TDfaEdgeArray;
  I: Integer;
begin
  if Ord(ACh) < 256 then
    Exit(FDfaAscii[AState * 256 + Ord(ACh)]);
  Edges := FGrammar.DfaStates[AState].Edges;
  for I := 0 to High(Edges) do
    if CharSetContains(Edges[I].CharacterSet, ACh) then
      Exit(Edges[I].TargetState);
  Result := -1;
end;

function TFlatTables.DfaAccept(AState: Integer): Integer;
begin
  Result := FDfaAccept[AState];
end;

function TFlatTables.LalrCell(AState, ASymbol: Integer): Integer;
var
  Actions: TLalrActionArray;
  I: Integer;
begin
  if FHasDense then
    Exit(FLalrDense[AState * FSymbolCount + ASymbol]);
  Actions := FGrammar.LalrStates[AState].Actions;
  for I := 0 to High(Actions) do
    if Actions[I].Entry = ASymbol then
      Exit((Actions[I].Target shl 3) or Ord(Actions[I].Kind));
  Result := 0;
end;

end.
