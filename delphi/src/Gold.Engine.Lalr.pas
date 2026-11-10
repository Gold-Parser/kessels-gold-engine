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
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.FlatTables, Gold.Engine.Token,
  Gold.Engine.Trace;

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
    FTables: TFlatTables;
    FOwnedTables: TFlatTables; { set when built from a plain grammar }
    FTrimReductions: Boolean;
    FTrace: IParseTrace;
    FState: Integer;
    FStack: array of TStackEntry;
    FCount: Integer;
    { Journal for exact error reporting: while one token is fed, every pop below the stack height that
      existed when Feed started is remembered (FLow = lowest height reached). }
    FStartState: Integer;
    FLow: Integer;
    FJournal: TIntArray;
    FJournalCount: Integer;
    procedure Emit(const AFormat: string; const AArgs: array of const);
    procedure Push(AToken: TToken; APreviousState: Integer);
    function Pop: TStackEntry;
    function StepNonTerminal(AToken: TToken; APreviousState: Integer): Boolean;
    function Reduce(AInput: TToken; ARuleIndex: Integer): Boolean;
    function SymbolName(AIndex: Integer): UnicodeString;
  public
    { ATables is compiled once per grammar and must outlive the machine. }
    constructor Create(ATables: TFlatTables; ATrimReductions: Boolean;
      const ATrace: IParseTrace); overload;
    { Compiles (and owns) its own tables; prefer sharing one TFlatTables. }
    constructor Create(AGrammar: TGrammar; ATrimReductions: Boolean;
      const ATrace: IParseTrace); overload;
    destructor Destroy; override;
    { Ownership of AInput moves to the machine on Shift/Goto only. }
    function Feed(AInput: TToken): TLalrResult;
    { LALR state stack (bottom to top, ending with the current state) as it was when the last Feed started,
      i.e. before that token triggered any reductions. }
    function ErrorStack: TIntArray;
    { Dry run: would terminal ASymbol be accepted from this state stack? Works on a copy of AStates
      (bottom to top); only states are needed, no tokens. }
    class function Accepts(AGrammar: TGrammar; const AStates: TIntArray;
      ASymbol: Integer): Boolean; static;
    { Removes and returns the top token (nil if the stack is empty). }
    function DetachTop: TToken;
    { Number of entries on the parse stack. }
    function Height: Integer;
    { Dry run: would terminal ASymbol be accepted if the stack were cut to AHeight entries? Reductions are
      followed on a virtual stack; nothing is changed. }
    function AcceptsAt(AHeight, ASymbol: Integer): Boolean;
    { Pops the parse stack down to AHeight entries (the discarded tokens are freed). }
    procedure Truncate(AHeight: Integer);
    property State: Integer read FState;
  end;

implementation

constructor TLalrMachine.Create(ATables: TFlatTables; ATrimReductions: Boolean;
  const ATrace: IParseTrace);
begin
  inherited Create;
  FTables := ATables;
  FGrammar := ATables.Grammar;
  FTrimReductions := ATrimReductions;
  FTrace := ATrace;
  FState := FGrammar.InitialLalrState;
  FStartState := FState;
end;

constructor TLalrMachine.Create(AGrammar: TGrammar; ATrimReductions: Boolean;
  const ATrace: IParseTrace);
begin
  Create(TFlatTables.Create(AGrammar), ATrimReductions, ATrace);
  FOwnedTables := FTables;
end;

destructor TLalrMachine.Destroy;
var
  I: Integer;
begin
  for I := 0 to FCount - 1 do
    FStack[I].Token.Free;
  FOwnedTables.Free;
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
  if (FCount > 0) and (FCount <= FLow) then
  begin
    FLow := FCount - 1;
    if FJournalCount = System.Length(FJournal) then
      SetLength(FJournal, FJournalCount * 2 + 16);
    FJournal[FJournalCount] := FStack[FCount - 1].State;
    Inc(FJournalCount);
  end;
  Dec(FCount);
  Result := FStack[FCount];
  FStack[FCount].Token := nil;
end;

function TLalrMachine.ErrorStack: TIntArray;
var
  I, N: Integer;
begin
  SetLength(Result, FLow + FJournalCount + 1);
  N := 0;
  for I := 0 to FLow - 1 do
  begin
    Result[N] := FStack[I].State;
    Inc(N);
  end;
  for I := FJournalCount - 1 downto 0 do
  begin
    Result[N] := FJournal[I];
    Inc(N);
  end;
  Result[N] := FStartState;
end;

class function TLalrMachine.Accepts(AGrammar: TGrammar; const AStates: TIntArray;
  ASymbol: Integer): Boolean;
var
  Stack: TIntArray;
  Size, Guard, Count: Integer;
  Action, GoTo_: TLalrAction;

  function Find(AState, ASym: Integer; out AAction: TLalrAction): Boolean;
  var
    A: TLalrAction;
  begin
    for A in AGrammar.LalrStates[AState].Actions do
      if A.Entry = ASym then
      begin
        AAction := A;
        Exit(True);
      end;
    Result := False;
  end;

begin
  Result := False;
  Stack := Copy(AStates);
  Size := System.Length(Stack);
  for Guard := 1 to 10000 do { guards against cyclic (malformed) tables }
  begin
    if not Find(Stack[Size - 1], ASymbol, Action) then
      Exit;
    if Action.Kind <> akReduce then
      Exit(True); { shift or accept }
    Count := System.Length(AGrammar.Rules[Action.Target].Symbols);
    if Size <= Count then
      Exit;
    Dec(Size, Count);
    if not Find(Stack[Size - 1], AGrammar.Rules[Action.Target].Head, GoTo_) then
      Exit;
    if (GoTo_.Kind <> akShift) and (GoTo_.Kind <> akGoto) then
      Exit;
    if Size = System.Length(Stack) then
      SetLength(Stack, Size * 2);
    Stack[Size] := GoTo_.Target;
    Inc(Size);
  end;
end;

function TLalrMachine.DetachTop: TToken;
begin
  if FCount = 0 then
    Result := nil
  else
    Result := Pop.Token;
end;

{ Feeds a non-terminal (reduction result) to the machine: it must be a goto. }
function TLalrMachine.Height: Integer;
begin
  Result := FCount;
end;

function TLalrMachine.AcceptsAt(AHeight, ASymbol: Integer): Boolean;
var
  Extra: TIntArray;
  ExtraCount, Base, Guard, Cell, Pops, Top, Go_: Integer;
  Rule: TRule;

  function StateAt(AIndex: Integer): Integer;
  begin
    if AIndex < FCount then
      Result := FStack[AIndex].State
    else
      Result := FState;
  end;

begin
  Result := False;
  Base := AHeight;
  ExtraCount := 0;
  SetLength(Extra, 8);
  for Guard := 1 to 10000 do { guards against cyclic (malformed) tables }
  begin
    if ExtraCount > 0 then
      Top := Extra[ExtraCount - 1]
    else
      Top := StateAt(Base);
    Cell := FTables.LalrCell(Top, ASymbol);
    if Cell = 0 then
      Exit;
    if (Cell and 7) <> Ord(akReduce) then
      Exit(True); { shift or accept }
    Rule := FGrammar.Rules[Cell shr 3];
    Pops := System.Length(Rule.Symbols);
    while (Pops > 0) and (ExtraCount > 0) do
    begin
      Dec(ExtraCount);
      Dec(Pops);
    end;
    if Pops > Base then
      Exit;
    Dec(Base, Pops);
    if ExtraCount > 0 then
      Top := Extra[ExtraCount - 1]
    else
      Top := StateAt(Base);
    Go_ := FTables.LalrCell(Top, Rule.Head);
    if (Go_ = 0) or (((Go_ and 7) <> Ord(akShift)) and ((Go_ and 7) <> Ord(akGoto))) then
      Exit;
    if ExtraCount = System.Length(Extra) then
      SetLength(Extra, ExtraCount * 2);
    Extra[ExtraCount] := Go_ shr 3;
    Inc(ExtraCount);
  end;
end;

procedure TLalrMachine.Truncate(AHeight: Integer);
var
  I: Integer;
begin
  if AHeight < FCount then
  begin
    FState := FStack[AHeight].State;
    for I := AHeight to FCount - 1 do
    begin
      FStack[I].Token.Free;
      FStack[I].Token := nil;
    end;
    FCount := AHeight;
  end;
end;

function TLalrMachine.StepNonTerminal(AToken: TToken; APreviousState: Integer): Boolean;
var
  Cell, Kind, Target: Integer;
begin
  Result := False;
  Cell := FTables.LalrCell(FState, AToken.Symbol);
  if Cell = 0 then
    Exit;
  Kind := Cell and 7;
  Target := Cell shr 3;
  if (Kind <> Ord(akGoto)) and (Kind <> Ord(akShift)) then
    Exit;
  if FTrace <> nil then
    if Kind = Ord(akGoto) then
      Emit('LALR Goto: Lalr=%d', [Target])
    else
      Emit('LALR Shift: Lalr=%d', [Target]);
  FState := Target;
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
  if FTrace <> nil then
    Emit('LALR Reduce: Lalr=%d TargetRule=%s[%d] ==> %s',
      [FState, SymbolName(Rule.Head), Rule.Head, Rule.Description]);

  if FTrimReductions and (N = 1) and
    (FGrammar.Symbols[Rule.Symbols[0]].Kind = skNonTerminal) then
  begin
    if FTrace <> nil then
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

  Reduction := TToken.CreateReduction(ARuleIndex, Rule.Head, AInput.Line, AInput.Column, AInput.Offset);
  try
    for I := N downto 1 do
    begin
      if FCount = 0 then
        Exit; { corrupt tables: stack underflow }
      Entry := Pop;
      if FTrace = nil then
        { tracing off: build no strings }
      else if Entry.Token.Data.HasData then
        Emit('  + Symbol=%s[%d] RuleSymbol=%s[%d] Value=''%s'' Lalr=%d',
          [SymbolName(Entry.Token.Symbol), Entry.Token.Symbol,
           SymbolName(Rule.Symbols[I - 1]), Rule.Symbols[I - 1],
           Entry.Token.DataText, Entry.State])
      else
        Emit('  + Symbol=%s[%d] RuleSymbol=%s[%d] Lalr=%d',
          [SymbolName(Entry.Token.Symbol), Entry.Token.Symbol,
           SymbolName(Rule.Symbols[I - 1]), Rule.Symbols[I - 1], Entry.State]);
      if I = N then
        Reduction.SetEnd(Entry.Token);
      Reduction.SetStart(Entry.Token);
      Reduction.InsertChild(0, Entry.Token);
      FState := Entry.State;
    end;
    if FTrace <> nil then
      Emit('Calling Lalr 1: Lalr=%d Symbol=%s[%d]', [FState, SymbolName(Rule.Head), Rule.Head]);
    if not StepNonTerminal(Reduction, FState) then
      Exit;
    Reduction := nil; { now owned by the stack }
    if FTrace <> nil then
      Emit('Calling Lalr 2: Lalr=%d Symbol=%s[%d]',
        [FState, SymbolName(AInput.Symbol), AInput.Symbol]);
    Result := True;
  finally
    Reduction.Free;
  end;
end;

function TLalrMachine.Feed(AInput: TToken): TLalrResult;
var
  Cell, Kind, Target, Previous: Integer;
begin
  FStartState := FState;
  FLow := FCount;
  FJournalCount := 0;
  while True do
  begin
    Cell := FTables.LalrCell(FState, AInput.Symbol);
    if Cell = 0 then
    begin
      if FTrace <> nil then
        Emit('LALR Syntax error: symbol %d not found in LALR table %d.', [AInput.Symbol, FState]);
      Exit(lrSyntaxError);
    end;
    Kind := Cell and 7;
    Target := Cell shr 3;
    if Kind = Ord(akAccept) then
    begin
      if FTrace <> nil then
        Emit('LALR Accept: Target=%d', [Target]);
      Exit(lrAccept);
    end;
    if (Kind = Ord(akShift)) or (Kind = Ord(akGoto)) then
    begin
      Previous := FState;
      FState := Target;
      if Kind = Ord(akShift) then
      begin
        if FTrace <> nil then
          Emit('LALR Shift: Lalr=%d', [FState]);
        Result := lrShift;
      end
      else
      begin
        if FTrace <> nil then
          Emit('LALR Goto: Lalr=%d', [FState]);
        Result := lrGoto;
      end;
      Push(AInput, Previous);
      Exit;
    end;
    if not Reduce(AInput, Target) then
      Exit(lrSyntaxError);
  end;
end;

end.
