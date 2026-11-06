{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Immutable grammar tables (replaces the global "Grammar" of engine.c). }
unit Gold.Engine.Grammar;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types;

type
  TSymbol = record
    Kind: TSymbolKind;
    Name: UnicodeString;
  end;

  TDfaEdge = record
    TargetState: Integer;
    CharacterSet: TCharSet;
  end;
  TDfaEdgeArray = array of TDfaEdge;

  TDfaState = record
    AcceptSymbol: Integer; { -1 = not accepting }
    Edges: TDfaEdgeArray;
  end;

  TRule = record
    Head: Integer;
    Symbols: TIntArray;
    Description: UnicodeString;
  end;

  TLalrAction = record
    Entry: Integer;
    Kind: TActionKind;
    Target: Integer;
  end;
  TLalrActionArray = array of TLalrAction;

  TLalrState = record
    Actions: TLalrActionArray;
  end;

  TSymbolArray = array of TSymbol;
  TRuleArray = array of TRule;
  TDfaStateArray = array of TDfaState;
  TLalrStateArray = array of TLalrState;

  TGrammar = class
  private
    FCaseSensitive: Boolean;
    FInitialSymbol: Integer;
    FInitialDfaState: Integer;
    FInitialLalrState: Integer;
    FSymbols: TSymbolArray;
    FRules: TRuleArray;
    FDfaStates: TDfaStateArray;
    FLalrStates: TLalrStateArray;
  public
    constructor Create(ACaseSensitive: Boolean; AInitialSymbol, AInitialDfaState,
      AInitialLalrState: Integer; const ASymbols: array of TSymbol;
      const ARules: array of TRule; const ADfaStates: array of TDfaState;
      const ALalrStates: array of TLalrState);
    property CaseSensitive: Boolean read FCaseSensitive;
    property InitialSymbol: Integer read FInitialSymbol;
    property InitialDfaState: Integer read FInitialDfaState;
    property InitialLalrState: Integer read FInitialLalrState;
    property Symbols: TSymbolArray read FSymbols;
    property Rules: TRuleArray read FRules;
    property DfaStates: TDfaStateArray read FDfaStates;
    property LalrStates: TLalrStateArray read FLalrStates;
  end;

{ Table builders keeping grammar definitions declarative. }
function SymbolOf(AKind: TSymbolKind; const AName: UnicodeString): TSymbol;
function EdgeOf(ATarget: Integer; const ACharSet: TCharSet): TDfaEdge;
function DfaStateOf(AAccept: Integer; const AEdges: array of TDfaEdge): TDfaState;
function RuleOf(AHead: Integer; const ASymbols: array of Integer;
  const ADescription: UnicodeString): TRule;
function ActionOf(AEntry: Integer; AKind: TActionKind; ATarget: Integer): TLalrAction;
function LalrStateOf(const AActions: array of TLalrAction): TLalrState;

implementation

function SymbolOf(AKind: TSymbolKind; const AName: UnicodeString): TSymbol;
begin
  Result.Kind := AKind;
  Result.Name := AName;
end;

function EdgeOf(ATarget: Integer; const ACharSet: TCharSet): TDfaEdge;
begin
  Result.TargetState := ATarget;
  Result.CharacterSet := ACharSet;
end;

function DfaStateOf(AAccept: Integer; const AEdges: array of TDfaEdge): TDfaState;
var
  I: Integer;
begin
  Result.AcceptSymbol := AAccept;
  SetLength(Result.Edges, System.Length(AEdges));
  for I := 0 to High(AEdges) do
    Result.Edges[I] := AEdges[I];
end;

function RuleOf(AHead: Integer; const ASymbols: array of Integer;
  const ADescription: UnicodeString): TRule;
var
  I: Integer;
begin
  Result.Head := AHead;
  SetLength(Result.Symbols, System.Length(ASymbols));
  for I := 0 to High(ASymbols) do
    Result.Symbols[I] := ASymbols[I];
  Result.Description := ADescription;
end;

function ActionOf(AEntry: Integer; AKind: TActionKind; ATarget: Integer): TLalrAction;
begin
  Result.Entry := AEntry;
  Result.Kind := AKind;
  Result.Target := ATarget;
end;

function LalrStateOf(const AActions: array of TLalrAction): TLalrState;
var
  I: Integer;
begin
  SetLength(Result.Actions, System.Length(AActions));
  for I := 0 to High(AActions) do
    Result.Actions[I] := AActions[I];
end;

constructor TGrammar.Create(ACaseSensitive: Boolean; AInitialSymbol, AInitialDfaState,
  AInitialLalrState: Integer; const ASymbols: array of TSymbol;
  const ARules: array of TRule; const ADfaStates: array of TDfaState;
  const ALalrStates: array of TLalrState);
var
  I: Integer;
begin
  inherited Create;
  FCaseSensitive := ACaseSensitive;
  FInitialSymbol := AInitialSymbol;
  FInitialDfaState := AInitialDfaState;
  FInitialLalrState := AInitialLalrState;
  SetLength(FSymbols, System.Length(ASymbols));
  for I := 0 to High(ASymbols) do
    FSymbols[I] := ASymbols[I];
  SetLength(FRules, System.Length(ARules));
  for I := 0 to High(ARules) do
    FRules[I] := ARules[I];
  SetLength(FDfaStates, System.Length(ADfaStates));
  for I := 0 to High(ADfaStates) do
    FDfaStates[I] := ADfaStates[I];
  SetLength(FLalrStates, System.Length(ALalrStates));
  for I := 0 to High(ALalrStates) do
    FLalrStates[I] := ALalrStates[I];
end;

end.
