{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  LALR state machine and parse stack (ParseToken of engine.c, made iterative). }
unit Gold.Engine.Lalr;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  SysUtils,
{$ELSE}
  System.SysUtils,
{$ENDIF}
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.Token, Gold.Engine.Trace;

type
  TLalrResult = (lrShift, lrGoto, lrAccept, lrSyntaxError);

  TStackEntry = record
    Token: TToken;
    State: Integer; { machine state before the token was shifted }
  end;

  { Owns every token on its stack. }
  TLalrMachine = class
  private
    FGrammar: TGrammar;
    FTrimReductions: Boolean;
    FTrace: IParseTrace;
    FState: Integer;
    FStack: array of TStackEntry;
    FCount: Integer;
    procedure Emit(const AFormat: string; const AArgs: array of const);
    procedure Push(AToken: TToken; APreviousState: Integer);
    function Pop: TStackEntry;
    function FindAction(AState, ASymbol: Integer; out AAction: TLalrAction): Boolean;
    function StepNonTerminal(AToken: TToken; APreviousState: Integer): Boolean;
    function Reduce(AInput: TToken; ARuleIndex: Integer): Boolean;
    function SymbolName(AIndex: Integer): UnicodeString;
  public
    constructor Create(AGrammar: TGrammar; ATrimReductions: Boolean; const ATrace: IParseTrace);
    destructor Destroy; override;
    { Ownership of AInput moves to the machine on Shift/Goto only. }
    function Feed(AInput: TToken): TLalrResult;
    { Removes and returns the top token (nil if the stack is empty). }
    function DetachTop: TToken;
    property State: Integer read FState;
  end;

implementation

constructor TLalrMachine.Create(AGrammar: TGrammar; ATrimReductions: Boolean;
  const ATrace: IParseTrace);
begin
  inherited Create;
  FGrammar := AGrammar;
  FTrimReductions := ATrimReductions;
  FTrace := ATrace;
  FState := AGrammar.InitialLalrState;
end;

destructor TLalrMachine.Destroy;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    FStack[I].Token.Free;
  inherited;
end;

procedure TLalrMachine.Emit(const AFormat: string; const AArgs: array of const);
begin
  if FTrace <> nil then
    FTrace.WriteLine(Format(AFormat, AArgs));
end;

function TLalrMachine.SymbolName(AIndex: Integer): UnicodeString;
begin
  Result := FGrammar.Symbols[AIndex].Name;
end;

procedure TLalrMachine.Push(AToken: TToken; APreviousState: Integer);
begin
  if FCount = System.Length(FStack) then
    SetLength(FStack, FCount * 2 + 16);
  FStack[FCount].Token := AToken;
  FStack[FCount].State := APreviousState;
  Inc(FCount);
end;

function TLalrMachine.Pop: TStackEntry;
begin
  Dec(FCount);
  Result := FStack[FCount];
  FStack[FCount].Token := nil;
end;

function TLalrMachine.DetachTop: TToken;
begin
  if FCount = 0 then
    Result := nil
  else
    Result := Pop.Token;
end;

function TLalrMachine.FindAction(AState, ASymbol: Integer; out AAction: TLalrAction): Boolean;
var
  Actions: TLalrActionArray;
  I: Integer;
begin
  Actions := FGrammar.LalrStates[AState].Actions;
  for I := 0 to High(Actions) do
    if Actions[I].Entry = ASymbol then
    begin
      AAction := Actions[I];
      Exit(True);
    end;
  Result := False;
end;

{ Feeds a non-terminal (reduction result) to the machine: it must be a goto. }
function TLalrMachine.StepNonTerminal(AToken: TToken; APreviousState: Integer): Boolean;
var
  Action: TLalrAction;
begin
  Result := False;
  if not FindAction(FState, AToken.Symbol, Action) then
    Exit;
  if Action.Kind = akGoto then
    Emit('LALR Goto: Lalr=%d', [Action.Target])
  else if Action.Kind = akShift then
    Emit('LALR Shift: Lalr=%d', [Action.Target])
  else
    Exit;
  FState := Action.Target;
  Push(AToken, APreviousState);
  Result := True;
end;

function TLalrMachine.Reduce(AInput: TToken; ARuleIndex: Integer): Boolean;
var
  Rule: TRule;
  Entry: TStackEntry;
  Reduction: TToken;
  I, N: Integer;
begin
  Result := False;
  Rule := FGrammar.Rules[ARuleIndex];
  N := System.Length(Rule.Symbols);
  Emit('LALR Reduce: Lalr=%d TargetRule=%s[%d] ==> %s',
    [FState, SymbolName(Rule.Head), Rule.Head, Rule.Description]);

  if FTrimReductions and (N = 1) and
    (FGrammar.Symbols[Rule.Symbols[0]].Kind = skNonTerminal) then
  begin
    Emit('LALR TrimReduction.', []);
    if FCount = 0 then
      Exit;
    Entry := Pop;
    FState := Entry.State;
    Entry.Token.Symbol := Rule.Head;
    if not StepNonTerminal(Entry.Token, Entry.State) then
    begin
      Entry.Token.Free;
      Exit;
    end;
    Exit(True);
  end;

  Reduction := TToken.CreateReduction(ARuleIndex, Rule.Head, AInput.Line, AInput.Column);
  try
    for I := N downto 1 do
    begin
      if FCount = 0 then
        Exit; { corrupt tables: stack underflow }
      Entry := Pop;
      if Entry.Token.Data.HasData then
        Emit('  + Symbol=%s[%d] RuleSymbol=%s[%d] Value=''%s'' Lalr=%d',
          [SymbolName(Entry.Token.Symbol), Entry.Token.Symbol,
           SymbolName(Rule.Symbols[I - 1]), Rule.Symbols[I - 1],
           Entry.Token.DataText, Entry.State])
      else
        Emit('  + Symbol=%s[%d] RuleSymbol=%s[%d] Lalr=%d',
          [SymbolName(Entry.Token.Symbol), Entry.Token.Symbol,
           SymbolName(Rule.Symbols[I - 1]), Rule.Symbols[I - 1], Entry.State]);
      Reduction.Line := Entry.Token.Line;
      Reduction.Column := Entry.Token.Column;
      Reduction.InsertChild(0, Entry.Token);
      FState := Entry.State;
    end;
    Emit('Calling Lalr 1: Lalr=%d Symbol=%s[%d]', [FState, SymbolName(Rule.Head), Rule.Head]);
    if not StepNonTerminal(Reduction, FState) then
      Exit;
    Reduction := nil; { now owned by the stack }
    Emit('Calling Lalr 2: Lalr=%d Symbol=%s[%d]',
      [FState, SymbolName(AInput.Symbol), AInput.Symbol]);
    Result := True;
  finally
    Reduction.Free;
  end;
end;

function TLalrMachine.Feed(AInput: TToken): TLalrResult;
var
  Action: TLalrAction;
  Previous: Integer;
begin
  while True do
  begin
    if not FindAction(FState, AInput.Symbol, Action) then
    begin
      Emit('LALR Syntax error: symbol %d not found in LALR table %d.', [AInput.Symbol, FState]);
      Exit(lrSyntaxError);
    end;
    case Action.Kind of
      akAccept:
        begin
          Emit('LALR Accept: Target=%d', [Action.Target]);
          Exit(lrAccept);
        end;
      akShift, akGoto:
        begin
          Previous := FState;
          FState := Action.Target;
          if Action.Kind = akShift then
          begin
            Emit('LALR Shift: Lalr=%d', [FState]);
            Result := lrShift;
          end
          else
          begin
            Emit('LALR Goto: Lalr=%d', [FState]);
            Result := lrGoto;
          end;
          Push(AInput, Previous);
          Exit;
        end;
      akReduce:
        if not Reduce(AInput, Action.Target) then
          Exit(lrSyntaxError);
    end;
  end;
end;

end.
