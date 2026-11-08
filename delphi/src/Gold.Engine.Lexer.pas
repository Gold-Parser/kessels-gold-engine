{ Lexer-only and chunked access to the tokenizer (comments and white space handled).
  Added on top of the Kessels engine port; the layout is identical in every language port.
  The parser itself reads its tokens through TLexer, so both always agree. }
unit Gold.Engine.Lexer;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  SysUtils, Generics.Collections,
{$ELSE}
  System.SysUtils, System.Generics.Collections,
{$ENDIF}
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.FlatTables, Gold.Engine.Text, Gold.Engine.Trace,
  Gold.Engine.Tokenizer;

type
  { Outcome of the last TLexer.Next. }
  TLexStatus = (
    lsOk,           { a terminal, or the EOF token once the input is complete }
    lsNeedMore,     { chunked input: call Feed or Finish, then Next again }
    lsLexicalError, { the token is the unrecognised character }
    lsTokenError,   { the tables produced a non-terminal (corrupt grammar) }
    lsCommentError  { end of input inside a block comment; the token is the innermost comment start }
  );

  { An open block comment; the text is an owned copy because a chunk buffer may move on before it ends. }
  TCommentStart = record
    Token: TScannedToken;
    Text: UnicodeString;
  end;

  TLexer = class;

  TLexEnumerator = record
  private
    FLexer: TLexer;
    FCurrent: TScannedToken;
  public
    function MoveNext: Boolean;
    property Current: TScannedToken read FCurrent;
  end;

  { Yields the significant terminals of an input: no tree, no LALR machine.

    White space and comments (nested block comments and line comments) are skipped exactly like the parser
    does. Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A
    lexical error does not stop the lexer; it continues behind the character.

    A lexer made by CreateStreaming receives its input in pieces: Feed chunks, then Finish. A token is only
    returned when it is certain that more input cannot change it, so the token stream (symbols, text, line,
    column, offsets) is identical for every way of cutting the input. Token views stay valid until the next
    Feed (a CommentError token: until the next Next). }
  TLexer = class
  private
    FTables: TFlatTables;
    FTrace: IParseTrace;
    FTokenizer: TDfaTokenizer;
    FOwnedText: TUtf16Text; { streaming only }
    FStreaming: Boolean;
    FComments: TList<TCommentStart>;
    FErrorText: UnicodeString;
    FSkippingLine: Boolean;
    FStatus: TLexStatus;
    function GetLine: Integer;
    function GetColumn: Integer;
    function GetOffset: Integer;
    function OpenComment(const AToken: TScannedToken): TCommentStart;
  public
    { Whole text; ATables and AText must outlive the lexer. }
    constructor Create(ATables: TFlatTables; AText: TUtf16Text; const ATrace: IParseTrace = nil);
    { A lexer fed with Feed / Finish. }
    constructor CreateStreaming(ATables: TFlatTables; const ATrace: IParseTrace = nil);
    destructor Destroy; override;
    { Appends input (streaming lexers only). Chunks may split tokens, surrogate pairs and CR LF.
      Raises EInvalidOperation for a whole-text lexer or after Finish. }
    procedure Feed(const AChunk: UnicodeString);
    { Declares the input complete (streaming lexers only). }
    procedure Finish;
    { The next significant token (on an error status: the offending token). Returns False when the status is
      lsNeedMore. }
    function Next(out AToken: TScannedToken): Boolean;
    { for Token in Lexer do ...: terminals up to (not including) EOF, an error or, when streaming, the end of the
      fed input. Afterwards Status tells which of those happened; enumerating again continues. }
    function GetEnumerator: TLexEnumerator;
    property Status: TLexStatus read FStatus;
    property Line: Integer read GetLine;
    property Column: Integer read GetColumn;
    property Offset: Integer read GetOffset;
  end;

function LexStatusName(AStatus: TLexStatus): UnicodeString;

implementation

function LexStatusName(AStatus: TLexStatus): UnicodeString;
begin
  case AStatus of
    lsOk: Result := 'Ok';
    lsNeedMore: Result := 'NeedMore';
    lsLexicalError: Result := 'LexicalError';
    lsTokenError: Result := 'TokenError';
  else
    Result := 'CommentError';
  end;
end;

function TLexEnumerator.MoveNext: Boolean;
begin
  Result := FLexer.Next(FCurrent) and (FLexer.Status = lsOk) and
    (FLexer.FTables.Grammar.Symbols[FCurrent.Symbol].Kind <> skEof);
end;

constructor TLexer.Create(ATables: TFlatTables; AText: TUtf16Text; const ATrace: IParseTrace);
begin
  inherited Create;
  FTables := ATables;
  FTrace := ATrace;
  FTokenizer := TDfaTokenizer.Create(ATables, AText);
  FComments := TList<TCommentStart>.Create;
end;

constructor TLexer.CreateStreaming(ATables: TFlatTables; const ATrace: IParseTrace);
begin
  inherited Create;
  FTables := ATables;
  FTrace := ATrace;
  FStreaming := True;
  FOwnedText := TUtf16Text.Create('');
  FTokenizer := TDfaTokenizer.Create(ATables, FOwnedText, 1, 1, 0, False);
  FComments := TList<TCommentStart>.Create;
end;

destructor TLexer.Destroy;
begin
  FComments.Free;
  FTokenizer.Free;
  FOwnedText.Free;
  inherited;
end;

function TLexer.GetLine: Integer;
begin
  Result := FTokenizer.Line;
end;

function TLexer.GetColumn: Integer;
begin
  Result := FTokenizer.Column;
end;

function TLexer.GetOffset: Integer;
begin
  Result := FTokenizer.Offset;
end;

procedure TLexer.Feed(const AChunk: UnicodeString);
var
  NewText: TUtf16Text;
  NewTokenizer: TDfaTokenizer;
begin
  if not FStreaming then
    raise EInvalidOpException.Create('Feed needs a lexer created with CreateStreaming');
  if FTokenizer.Complete then
    raise EInvalidOpException.Create('Feed after Finish');
  NewText := TUtf16Text.Create(FTokenizer.Remaining + AChunk);
  NewTokenizer := TDfaTokenizer.Create(FTables, NewText, FTokenizer.Line, FTokenizer.Column,
    FTokenizer.Offset, False);
  FTokenizer.Free;
  FOwnedText.Free;
  FTokenizer := NewTokenizer;
  FOwnedText := NewText;
end;

procedure TLexer.Finish;
begin
  if FStreaming then
    FTokenizer.SetComplete;
end;

function TLexer.OpenComment(const AToken: TScannedToken): TCommentStart;
begin
  Result.Token := AToken;
  Result.Text := AToken.Data.ToString;
end;

function TLexer.GetEnumerator: TLexEnumerator;
begin
  Result.FLexer := Self;
end;

function TLexer.Next(out AToken: TScannedToken): Boolean;
var
  Grammar: TGrammar;
  Kind: TSymbolKind;
  Start: TCommentStart;
begin
  Grammar := FTables.Grammar;
  while True do
  begin
    if FSkippingLine then
    begin
      if not FTokenizer.SkipLineComment then
      begin
        FStatus := lsNeedMore;
        Exit(False);
      end;
      FSkippingLine := False;
    end;
    if not FTokenizer.NextToken(AToken) then
    begin
      FStatus := lsNeedMore;
      Exit(False);
    end;
    Kind := Grammar.Symbols[AToken.Symbol].Kind;

    if FComments.Count > 0 then
    begin
      case Kind of
        skCommentStart:
          FComments.Add(OpenComment(AToken));
        skCommentEnd:
          FComments.Delete(FComments.Count - 1);
        skEof:
          begin
            Start := FComments[FComments.Count - 1];
            FComments.Clear;
            FErrorText := Start.Text;
            AToken := Start.Token;
            AToken.Data := TTextSlice.Make(PWideChar(FErrorText), Length(FErrorText));
            FStatus := lsCommentError;
            Exit(True);
          end;
      else
      end;
      Continue;
    end;

    case Kind of
      skCommentStart:
        begin
          if FTrace <> nil then
            FTrace.WriteLine('Parse: skipping comment.');
          FComments.Add(OpenComment(AToken));
        end;
      skCommentLine:
        FSkippingLine := True;
      skError:
        begin
          FStatus := lsLexicalError;
          Exit(True);
        end;
      skWhiteSpace:
        begin
        end;
      skNonTerminal:
        begin
          if FTrace <> nil then
            FTrace.WriteLine('Error: tokenizer returned SYMBOLNONTERMINAL ''' + AToken.Data.ToString + '''.');
          FStatus := lsTokenError;
          Exit(True);
        end;
    else
      FStatus := lsOk;
      Exit(True);
    end;
  end;
end;

end.
