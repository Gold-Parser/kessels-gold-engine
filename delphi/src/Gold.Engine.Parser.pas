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
  Gold.Engine.Trace, Gold.Engine.Tokenizer, Gold.Engine.Lalr;

type
  TParseOptions = record
    TrimReductions: Boolean;
    Trace: IParseTrace; { nil = tracing off }
    class function Make(ATrimReductions: Boolean; const ATrace: IParseTrace = nil): TParseOptions; static;
  end;

  { Owns the returned token tree and, for ParseString/ParseFile, the text the
    token slices point into. Free it when done. }
  TParseResult = class
  private
    FStatus: TParseStatus;
    FToken: TToken;
    FLalrState: Integer;
    FLalrStack: TIntArray;
    FOwnedText: TUtf16Text;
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
end;

constructor TParseResult.Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer);
begin
  inherited Create;
  FStatus := AStatus;
  FToken := AToken;
  FLalrState := ALalrState;
end;

constructor TParseResult.Create(AStatus: TParseStatus; AToken: TToken; ALalrState: Integer;
  const ALalrStack: TIntArray);
begin
  Create(AStatus, AToken, ALalrState);
  FLalrStack := ALalrStack;
end;

destructor TParseResult.Destroy;
begin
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

function TParser.Parse(AText: TUtf16Text; const AOptions: TParseOptions): TParseResult;
var
  Tokenizer: TDfaTokenizer;
  Machine: TLalrMachine;
  Comments: TList<TToken>; { unclosed comment starts; innermost last }
  Token, Innermost: TToken;
  Data: TTextSlice;
  Symbol, Line, Column, I: Integer;
  Kind: TSymbolKind;
  ValueText: UnicodeString;
begin
  if AText.Count = 0 then
    Exit(TParseResult.Create(psAccept, nil, -1));

  Tokenizer := TDfaTokenizer.Create(FTables, AText);
  Machine := TLalrMachine.Create(FTables, AOptions.TrimReductions, AOptions.Trace);
  Comments := TList<TToken>.Create;
  try
    while True do
    begin
      Line := Tokenizer.Line;
      Column := Tokenizer.Column;
      Tokenizer.NextToken(Symbol, Data);
      Token := TToken.CreateTerminal(Symbol, Data, Line, Column);
      Kind := FGrammar.Symbols[Symbol].Kind;

      if Comments.Count > 0 then
      begin
        case Kind of
          skCommentStart:
            Comments.Add(Token);
          skCommentEnd:
            begin
              Token.Free;
              Comments[Comments.Count - 1].Free;
              Comments.Delete(Comments.Count - 1);
            end;
          skEof:
            begin
              Token.Free;
              Innermost := Comments[Comments.Count - 1];
              Comments.Delete(Comments.Count - 1);
              Exit(TParseResult.Create(psCommentError, Innermost, -1));
            end;
        else
          Token.Free;
        end;
        Continue;
      end;

      case Kind of
        skCommentStart:
          begin
            if AOptions.Trace <> nil then
              AOptions.Trace.WriteLine('Parse: skipping comment.');
            Comments.Add(Token);
            Continue;
          end;
        skCommentLine:
          begin
            Token.Free;
            Tokenizer.SkipLineComment;
            Continue;
          end;
        skError:
          Exit(TParseResult.Create(psLexicalError, Token, -1));
        skWhiteSpace:
          begin
            Token.Free;
            Continue;
          end;
        skNonTerminal:
          begin
            if AOptions.Trace <> nil then
              AOptions.Trace.WriteLine('Error: tokenizer returned SYMBOLNONTERMINAL ''' +
                Token.DataText + '''.');
            Exit(TParseResult.Create(psTokenError, Token, -1));
          end;
      end;

      if AOptions.Trace <> nil then
      begin
        if Data.HasData then
          ValueText := Data.ToString
        else
          ValueText := '(null)';
        AOptions.Trace.WriteLine(Format('Token Read: Lalr=%d Symbol=%s[%d] Value=''%s''',
          [Machine.State, FGrammar.Symbols[Symbol].Name, Symbol, ValueText]));
      end;

      case Machine.Feed(Token) of
        lrSyntaxError:
          Exit(TParseResult.Create(psSyntaxError, Token, Machine.State, Machine.ErrorStack));
        lrAccept:
          begin
            Token.Free;
            Exit(TParseResult.Create(psAccept, Machine.DetachTop, -1));
          end;
      end; { Shift/Goto: the machine now owns Token }
    end;
  finally
    for I := 0 to Comments.Count - 1 do
      Comments[I].Free;
    Comments.Free;
    Machine.Free;
    Tokenizer.Free;
  end;
end;

end.
