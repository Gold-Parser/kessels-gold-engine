{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Parser driver (Parse of engine.c): comments, whitespace and error kinds. }
unit Gold.Engine.Parser;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  SysUtils, Generics.Collections,
{$ELSE}
  System.SysUtils, System.Generics.Collections,
{$ENDIF}
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.FlatTables, Gold.Engine.Text, Gold.Engine.Token,
  Gold.Engine.Trace, Gold.Engine.Tokenizer, Gold.Engine.Lexer, Gold.Engine.Lalr;

type
  TParseOptions = record
    TrimReductions: Boolean;
    Trace: IParseTrace; { nil = tracing off }
    { Names of terminals to resynchronize on after a syntax error (error recovery, e.g. a semicolon or a closing brace); empty = stop
      at the first error. Parse raises EArgumentException for a name that is not a terminal. }
    SyncTokens: array of UnicodeString;
    { With recovery: stop after this many errors (0 = 100). }
    MaxErrors: Integer;
    class function Make(ATrimReductions: Boolean; const ATrace: IParseTrace = nil): TParseOptions; static;
    { A copy of these options with error recovery on. }
    function WithSync(const ANames: array of UnicodeString; AMaxErrors: Integer = 100): TParseOptions;
  end;

  TParseResult = class;
  TParseResultList = TObjectList<TParseResult>;

  { Owns the returned token tree and, for ParseString/ParseFile, the text the
    token slices point into. Free it when done. }
  TParseResult = class
  private
    FStatus: TParseStatus;
    FToken: TToken;
    FLalrState: Integer;
    FLalrStack: TIntArray;
    FOwnedText: TUtf16Text;
    FErrors: TParseResultList;
    FTree: TToken;
    FOwnsTree: Boolean;
    FTruncated: Boolean;
  public
    constructor Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer); overload;
    constructor Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer;
      const ALalrStack: TIntArray); overload;
    destructor Destroy; override;
    function IsAccepted: Boolean;
    { Root on Accept; offending token (or innermost unclosed "/*") on errors; may be nil. }
    property Token: TToken read FToken;
    property Status: TParseStatus read FStatus;
    { Only meaningful for psSyntaxError, otherwise -1. }
    property LalrState: Integer read FLalrState;
    { Only for psSyntaxError: the LALR state stack (bottom to top) before the failing token caused any
      reduction; see ExactExpectedSymbols. Empty otherwise. }
    property LalrStack: TIntArray read FLalrStack;
    { Error recovery (TParseOptions.SyncTokens): every error found, in input order, each a TParseResult of its own
      (so FormatError works on it; owned by this result); Status/Token/LalrState/LalrStack then describe the first
      one. Empty (not nil) without recovery. }
    property Errors: TParseResultList read FErrors;
    { The parse tree when the input was parsed to the end (also after recovered errors; it lacks the skipped
      input), otherwise nil; nil without recovery. Owned by the result (it is Token on a clean parse). }
    property Tree: TToken read FTree;
    { Parsing stopped because MaxErrors was reached. }
    property Truncated: Boolean read FTruncated;
  end;

  TParser = class
  private
    FGrammar: TGrammar;
    FTables: TFlatTables;
  public
    constructor Create(AGrammar: TGrammar);
    destructor Destroy; override;
    { AText must outlive the result. }
    function Parse(AText: TUtf16Text; const AOptions: TParseOptions): TParseResult;
    { Convenience: the result owns the text it created. }
    function ParseString(const AText: UnicodeString; const AOptions: TParseOptions): TParseResult;
    function ParseFile(const APath: string; const AOptions: TParseOptions): TParseResult;
  end;

implementation

class function TParseOptions.Make(ATrimReductions: Boolean; const ATrace: IParseTrace): TParseOptions;
begin
  Result.TrimReductions := ATrimReductions;
  Result.Trace := ATrace;
  Result.SyncTokens := nil;
  Result.MaxErrors := 100;
end;

function TParseOptions.WithSync(const ANames: array of UnicodeString; AMaxErrors: Integer): TParseOptions;
var
  I: Integer;
begin
  Result := Self;
  SetLength(Result.SyncTokens, System.Length(ANames));
  for I := 0 to High(ANames) do
    Result.SyncTokens[I] := ANames[I];
  Result.MaxErrors := AMaxErrors;
end;

constructor TParseResult.Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer);
begin
  inherited Create;
  FStatus := AStatus;
  FToken := AToken;
  FLalrState := ALalrState;
  FErrors := TParseResultList.Create(True);
end;

constructor TParseResult.Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer;
  const ALalrStack: TIntArray);
begin
  Create(AStatus, AToken, ALalrState);
  FLalrStack := ALalrStack;
end;

destructor TParseResult.Destroy;
begin
  FErrors.Free;
  if FOwnsTree then
    FTree.Free;
  FToken.Free;
  FOwnedText.Free; { after the tokens that point into it }
  inherited;
end;

function TParseResult.IsAccepted: Boolean;
begin
  Result := FStatus = psAccept;
end;

constructor TParser.Create(AGrammar: TGrammar);
begin
  inherited Create;
  FGrammar := AGrammar;
  FTables := TFlatTables.Create(AGrammar);
end;

destructor TParser.Destroy;
begin
  FTables.Free;
  inherited;
end;

function TParser.ParseString(const AText: UnicodeString; const AOptions: TParseOptions): TParseResult;
var
  Text: TUtf16Text;
begin
  Text := TUtf16Text.FromString(AText);
  try
    Result := Parse(Text, AOptions);
  except
    Text.Free;
    raise;
  end;
  Result.FOwnedText := Text;
end;

function TParser.ParseFile(const APath: string; const AOptions: TParseOptions): TParseResult;
var
  Text: TUtf16Text;
begin
  Text := TUtf16Text.FromFile(APath);
  try
    Result := Parse(Text, AOptions);
  except
    Text.Free;
    raise;
  end;
  Result.FOwnedText := Text;
end;

function MakeToken(const AScanned: TScannedToken): TToken;
begin
  Result := TToken.CreateTerminal(AScanned.Symbol, AScanned.Data, AScanned.Line, AScanned.Column,
    AScanned.Offset, AScanned.EndLine, AScanned.EndColumn, AScanned.EndOffset);
end;

function CloneTerminal(AToken: TToken): TToken;
begin
  Result := TToken.CreateTerminal(AToken.Symbol, AToken.Data, AToken.Line, AToken.Column, AToken.Offset,
    AToken.EndLine, AToken.EndColumn, AToken.EndOffset);
end;

{ The result of a recovering parse that found errors; takes over AErrors and ATree. The first error gives the
  status fields. }
function RecoveredResult(AErrors: TParseResultList; ATree: TToken; ATruncated: Boolean): TParseResult;
var
  First: TParseResult;
begin
  First := AErrors[0];
  Result := TParseResult.Create(First.Status, CloneTerminal(First.Token), First.LalrState, First.LalrStack);
  Result.FErrors.Free;
  Result.FErrors := AErrors;
  Result.FTree := ATree;
  Result.FOwnsTree := ATree <> nil;
  Result.FTruncated := ATruncated;
end;

function TParser.Parse(AText: TUtf16Text; const AOptions: TParseOptions): TParseResult;
var
  Lexer: TLexer;
  Machine: TLalrMachine;
  Scanned: TScannedToken;
  Token: TToken; { the current token; owned here until the machine takes it }
  ValueText: UnicodeString;
  Recover, Skipping, AtEnd: Boolean;
  Sync: array of Boolean;
  Errors: TParseResultList;
  MaxErrors, I, J, Symbol: Integer;
  Failed: TParseStatus;
  Failure: TParseResult;
  Found: Boolean;

  function Resync(ASymbol: Integer): Boolean;
  var
    H: Integer;
  begin
    for H := Machine.Height downto 0 do
      if Machine.AcceptsAt(H, ASymbol) then
      begin
        Machine.Truncate(H);
        Exit(True);
      end;
    Result := False;
  end;

begin
  if AText.Count = 0 then
    Exit(TParseResult.Create(psAccept, nil, -1));

  Recover := System.Length(AOptions.SyncTokens) > 0;
  SetLength(Sync, 0);
  if Recover then
  begin
    SetLength(Sync, System.Length(FGrammar.Symbols));
    for I := 0 to High(AOptions.SyncTokens) do
    begin
      Found := False;
      for J := 0 to System.Length(FGrammar.Symbols) - 1 do
        if (FGrammar.Symbols[J].Kind = skTerminal) and (FGrammar.Symbols[J].Name = AOptions.SyncTokens[I]) then
        begin
          Sync[J] := True;
          Found := True;
          Break;
        end;
      if not Found then
        raise EArgumentException.Create('unknown synchronizing token: ' + string(AOptions.SyncTokens[I]));
    end;
  end;
  MaxErrors := AOptions.MaxErrors;
  if MaxErrors <= 0 then
    MaxErrors := 100;

  Errors := TParseResultList.Create(True);
  Token := nil;
  Skipping := False;
  Lexer := TLexer.Create(FTables, AText, AOptions.Trace);
  Machine := TLalrMachine.Create(FTables, AOptions.TrimReductions, AOptions.Trace);
  try
    while True do
    begin
      if Token = nil then
      begin
        Lexer.Next(Scanned); { a whole text is always complete }
        Failed := psAccept;
        case Lexer.Status of
          lsLexicalError: Failed := psLexicalError;
          lsTokenError: Failed := psTokenError;
          lsCommentError:
            begin
              { the lexer's copy of the text dies with it: view the input instead }
              Scanned.Data := AText.Slice(Scanned.Offset, Scanned.EndOffset - Scanned.Offset);
              Failed := psCommentError;
            end;
        else
        end;
        if Failed <> psAccept then
        begin
          Failure := TParseResult.Create(Failed, MakeToken(Scanned), -1);
          if (not Recover) or (Failed = psTokenError) then
          begin
            if Errors.Count = 0 then
            begin
              Errors.Free;
              Exit(Failure);
            end;
            Errors.Add(Failure);
            Exit(RecoveredResult(Errors, nil, False));
          end;
          Errors.Add(Failure); { lexical and comment errors: report, drop the token, go on }
          if Errors.Count >= MaxErrors then
            Exit(RecoveredResult(Errors, nil, True));
          Continue;
        end;
        Token := MakeToken(Scanned);
      end;
      Symbol := Token.Symbol;

      if Skipping then
      begin
        { Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts. }
        AtEnd := FGrammar.Symbols[Symbol].Kind = skEof;
        if ((not Sync[Symbol]) and (not AtEnd)) or (not Resync(Symbol)) then
        begin
          FreeAndNil(Token);
          if AtEnd then
            Exit(RecoveredResult(Errors, nil, False));
          Continue;
        end;
        Skipping := False;
      end;

      if AOptions.Trace <> nil then
      begin
        if Scanned.Data.HasData then
          ValueText := Scanned.Data.ToString
        else
          ValueText := '(null)';
        AOptions.Trace.WriteLine(Format('Token Read: Lalr=%d Symbol=%s[%d] Value=''%s''',
          [Machine.State, FGrammar.Symbols[Symbol].Name, Symbol, ValueText]));
      end;

      case Machine.Feed(Token) of
        lrSyntaxError:
          begin
            if not Recover then
            begin
              Errors.Free;
              Result := TParseResult.Create(psSyntaxError, Token, Machine.State, Machine.ErrorStack);
              Token := nil;
              Exit;
            end;
            Errors.Add(TParseResult.Create(psSyntaxError, CloneTerminal(Token), Machine.State, Machine.ErrorStack));
            if Errors.Count >= MaxErrors then
              Exit(RecoveredResult(Errors, nil, True));
            Skipping := True; { the offending token is looked at again: it may be the synchronizing token }
          end;
        lrAccept:
          begin
            FreeAndNil(Token);
            if Errors.Count > 0 then
              Exit(RecoveredResult(Errors, Machine.DetachTop, False));
            Errors.Free;
            Result := TParseResult.Create(psAccept, Machine.DetachTop, -1);
            if Recover then
              Result.FTree := Result.FToken; { not owned: it is Token }
            Exit;
          end;
      else
        Token := nil; { Shift/Goto: the machine now owns the token }
      end;
    end;
  finally
    Token.Free;
    Machine.Free;
    Lexer.Free;
  end;
end;

end.
