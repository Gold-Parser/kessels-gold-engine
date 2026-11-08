{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Sample: parses the "Sum" grammar test cases A..M; output must equal docs/expected_output.txt. }
program GoldSample;

{$APPTYPE CONSOLE}
{$I Gold.Defines.inc}

uses
{$IFDEF FPC}
  SysUtils, Classes, StrUtils,
{$ELSE}
  System.SysUtils, System.Classes, System.IOUtils, System.StrUtils,
{$ENDIF}
  Gold.Engine.Types,
  Gold.Engine.Grammar,
  Gold.Engine.Token,
  Gold.Engine.Trace,
  Gold.Engine.Text,
  Gold.Engine.FlatTables,
  Gold.Engine.Tokenizer,
  Gold.Engine.Lexer,
  Gold.Engine.Parser,
  Gold.Engine.Tree,
  Gold.Sample.SumGrammar;

var
  Grammar: TGrammar;
  Parser: TParser;

procedure Line(const S: UnicodeString = '');
begin
  Write(S, #10);
end;

function StatusName(AStatus: TParseStatus): UnicodeString;
begin
  case AStatus of
    psAccept: Result := 'Accept';
    psLexicalError: Result := 'LexicalError';
    psTokenError: Result := 'TokenError';
    psSyntaxError: Result := 'SyntaxError';
    psCommentError: Result := 'CommentError';
  else
    Result := 'MemoryError';
  end;
end;

procedure Dump(AToken: TToken; ADepth: Integer);
var
  Indent: UnicodeString;
  I: Integer;
begin
  Indent := StringOfChar(' ', ADepth * 2);
  if AToken.IsReduction then
  begin
    Line(Format('%s%s [rule %d: %s] @%d:%d',
      [Indent, Grammar.Symbols[AToken.Symbol].Name, AToken.ReductionRule,
       Grammar.Rules[AToken.ReductionRule].Description, AToken.Line, AToken.Column]));
    for I := 0 to AToken.ChildCount - 1 do
      Dump(AToken[I], ADepth + 1);
  end
  else
    Line(Format('%s%s ''%s'' @%d:%d',
      [Indent, Grammar.Symbols[AToken.Symbol].Name, AToken.DataText, AToken.Line, AToken.Column]));
end;

procedure Report(AResult: TParseResult);
begin
  Line('status: ' + StatusName(AResult.Status));
  if AResult.Status = psSyntaxError then
    Line('lalr state: ' + IntToStr(AResult.LalrState));
  if AResult.IsAccepted then
  begin
    if AResult.Token <> nil then
      Dump(AResult.Token, 0)
    else
      Line('(no tokens)');
  end
  else if AResult.Token <> nil then
    Line(Format('token: ''%s'' @%d:%d',
      [AResult.Token.DataText, AResult.Token.Line, AResult.Token.Column]));
  Line;
end;

procedure RunString(const ATitle, AText: UnicodeString; ATrim: Boolean;
  const ATrace: IParseTrace = nil);
var
  R: TParseResult;
begin
  Line('== ' + ATitle + ' ==');
  R := Parser.ParseString(AText, TParseOptions.Make(ATrim, ATrace));
  try
    Report(R);
  finally
    R.Free;
  end;
end;

function TempFilePath: string;
begin
{$IFDEF FPC}
  Result := GetTempFileName;
{$ELSE}
  Result := TPath.GetTempFileName;
{$ENDIF}
end;

procedure RunFile(const ATitle, AContent: UnicodeString; ATrim: Boolean);
var
  Path: string;
  Bytes: TBytes;
  Stream: TFileStream;
  R: TParseResult;
begin
  Line('== ' + ATitle + ' ==');
  Path := TempFilePath;
  try
    Bytes := TEncoding.UTF8.GetBytes(AContent);
    Stream := TFileStream.Create(Path, fmCreate);
    try
      Stream.WriteBuffer(Bytes[0], Length(Bytes));
    finally
      Stream.Free;
    end;
    R := Parser.ParseFile(Path, TParseOptions.Make(ATrim));
    try
      Report(R);
    finally
      R.Free;
    end;
  finally
    DeleteFile(Path);
  end;
end;

function Span(L, C, EL, EC, O, EO: Integer): UnicodeString;
begin
  Result := Format('%d:%d-%d:%d @%d..%d', [L, C, EL, EC, O, EO]);
end;

function LexLine(AStatus: TLexStatus; const T: TScannedToken): UnicodeString;
begin
  Result := LexStatusName(AStatus) + ' ' + Grammar.Symbols[T.Symbol].Name;
  if T.Data.HasData then
    Result := Result + ' ''' + T.Data.ToString + '''';
  Result := Result + ' ' + Span(T.Line, T.Column, T.EndLine, T.EndColumn, T.Offset, T.EndOffset);
end;

function IsEof(ALexer: TLexer; const T: TScannedToken): Boolean;
begin
  Result := (ALexer.Status = lsOk) and (Grammar.Symbols[T.Symbol].Kind = skEof);
end;

function LexWhole(ATables: TFlatTables; const ASource: UnicodeString): TStringList;
var
  Text: TUtf16Text;
  Lexer: TLexer;
  T: TScannedToken;
begin
  Result := TStringList.Create;
  Text := TUtf16Text.FromString(ASource);
  Lexer := TLexer.Create(ATables, Text);
  try
    while True do
    begin
      Lexer.Next(T);
      Result.Add(LexLine(Lexer.Status, T));
      if IsEof(Lexer, T) then
        Break;
    end;
  finally
    Lexer.Free;
    Text.Free;
  end;
end;

procedure Drain(ALexer: TLexer; ALines: TStringList);
var
  T: TScannedToken;
begin
  while ALexer.Next(T) do
  begin
    ALines.Add(LexLine(ALexer.Status, T));
    if IsEof(ALexer, T) then
      Exit;
  end;
end;

function LexChunked(ATables: TFlatTables; const ASource: UnicodeString; ASize: Integer): TStringList;
var
  Lexer: TLexer;
  Start: Integer;
begin
  Result := TStringList.Create;
  Lexer := TLexer.CreateStreaming(ATables);
  try
    Start := 1;
    while Start <= Length(ASource) do
    begin
      Lexer.Feed(Copy(ASource, Start, ASize));
      Drain(Lexer, Result);
      Inc(Start, ASize);
    end;
    Lexer.Finish;
    Drain(Lexer, Result);
  finally
    Lexer.Free;
  end;
end;

procedure DumpSpans(AToken: TToken; ADepth: Integer);
var
  Text: UnicodeString;
  I: Integer;
begin
  Text := StringOfChar(' ', ADepth * 2) + Grammar.Symbols[AToken.Symbol].Name;
  if not AToken.IsReduction then
    Text := Text + ' ''' + AToken.DataText + '''';
  Line(Text + ' ' + Span(AToken.Line, AToken.Column, AToken.EndLine, AToken.EndColumn, AToken.Offset,
    AToken.EndOffset));
  for I := 0 to AToken.ChildCount - 1 do
    DumpSpans(AToken[I], ADepth + 1);
end;

procedure LexerCases;
const
  Mixed = '40 +'#13#10' 22 /* a'#10' b */ + 3 // x'#13'+ 4';
var
  Tables: TFlatTables;
  Sources: array[0..3] of UnicodeString;
  Whole, Chunked: TStringList;
  I, Size, J: Integer;
  Same: Boolean;
  R: TParseResult;
begin
  Tables := TFlatTables.Create(Grammar);
  try
    Sources[0] := Mixed;
    Sources[1] := '1 $ 2';
    Sources[2] := '1 + /* never closed';
    Sources[3] := '7 // tail'#13#10'+ 8';
    Line('== N: lexer-only token list with positions ==');
    Whole := LexWhole(Tables, Mixed);
    try
      for J := 0 to Whole.Count - 1 do
        Line(Whole[J]);
    finally
      Whole.Free;
    end;
    Line;

    Line('== O: chunked lexing equals whole-text lexing ==');
    for I := 0 to 3 do
    begin
      Whole := LexWhole(Tables, Sources[I]);
      try
        Same := True;
        for Size := 1 to Length(Sources[I]) do
        begin
          Chunked := LexChunked(Tables, Sources[I], Size);
          try
            Same := Same and (Chunked.Text = Whole.Text);
          finally
            Chunked.Free;
          end;
        end;
        Line(Format('input %d: %d tokens, chunk sizes 1..%d %s',
          [I + 1, Whole.Count, Length(Sources[I]), IfThen(Same, 'identical', 'DIFFER')]));
        for J := 0 to Whole.Count - 1 do
          if Copy(Whole[J], 1, 3) <> 'Ok ' then
            Line('  problem: ' + Whole[J]);
      finally
        Whole.Free;
      end;
    end;
    Line;

    Line('== P: parse tree spans ==');
    R := Parser.ParseString('1 +'#10' 22 + 3', TParseOptions.Make(True));
    try
      DumpSpans(R.Token, 0);
    finally
      R.Free;
    end;
    Line;
  finally
    Tables.Free;
  end;
end;

type
  { Callbacks for the tree utilities (method pointers work in Delphi and in Free Pascal). }
  TTreeTools = class
  public
    Events: UnicodeString;
    function IsNumber(AToken: TToken): Boolean;
    function IsPlus(AToken: TToken): Boolean;
    function IsNope(AToken: TToken): Boolean;
    function EnterEvent(AToken: TToken): Boolean;
    procedure LeaveEvent(AToken: TToken);
  end;

function TTreeTools.IsNumber(AToken: TToken): Boolean;
begin
  Result := SymbolName(Grammar, AToken) = 'Number';
end;

function TTreeTools.IsPlus(AToken: TToken): Boolean;
begin
  Result := SymbolName(Grammar, AToken) = '+';
end;

function TTreeTools.IsNope(AToken: TToken): Boolean;
begin
  Result := SymbolName(Grammar, AToken) = 'Nope';
end;

function TTreeTools.EnterEvent(AToken: TToken): Boolean;
begin
  if Events <> '' then
    Events := Events + ' ';
  Events := Events + '>' + SymbolName(Grammar, AToken);
  Result := SymbolName(Grammar, AToken) <> 'Expr';
end;

procedure TTreeTools.LeaveEvent(AToken: TToken);
begin
  Events := Events + ' <' + SymbolName(Grammar, AToken);
end;

function JoinTexts(AList: TTokenList; const ASeparator: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to AList.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ASeparator;
    Result := Result + AList[I].DataText;
  end;
end;

function FoundOrNone(AToken: TToken): UnicodeString;
begin
  if AToken = nil then
    Result := '(none)'
  else
    Result := 'found';
end;

procedure TreeCases;
var
  R, RDeep: TParseResult;
  Root, Deep, Found: TToken;
  Tools: TTreeTools;
  List: TTokenList;
  Names: UnicodeString;
  Big: UnicodeString;
  I: Integer;
begin
  Tools := TTreeTools.Create;
  R := Parser.ParseString('1 +'#10' 22 + 3', TParseOptions.Make(True));
  try
    Root := R.Token;
    Line('== Q: tree utilities ==');
    Line('sexp: ' + ToSexp(Grammar, Root));
    Line('pretty:');
    Line(ToSexp(Grammar, Root, True));
    Line('text: ' + Text(Root));
    List := Terminals(Root);
    Line('terminals: ' + JoinTexts(List, ' | '));
    List.Free;
    List := Walk(Root);
    Names := '';
    for I := 0 to List.Count - 1 do
    begin
      if I > 0 then
        Names := Names + ' ';
      Names := Names + SymbolName(Grammar, List[I]);
    end;
    List.Free;
    Line('walk: ' + Names);
    List := FindAll(Root, Tools.IsNumber);
    Line('find_all Number: ' + JoinTexts(List, ' '));
    List.Free;
    Found := FindFirstToken(Root, Tools.IsPlus);
    Line('find_first +: ' + Span(Found.Line, Found.Column, Found.EndLine, Found.EndColumn, Found.Offset,
      Found.EndOffset));
    Line('find_first Nope: ' + FoundOrNone(FindFirstToken(Root, Tools.IsNope)));
    Line('child_named Expr: ' + ToSexp(Grammar, ChildNamed(Grammar, Root, 'Expr')));
    List := ChildrenNamed(Grammar, Root, '+');
    Line('children_named +: ' + IntToStr(List.Count));
    List.Free;
    Line('child_named Nope: ' + FoundOrNone(ChildNamed(Grammar, Root, 'Nope')));
    Visit(Root, Tools.EnterEvent, Tools.LeaveEvent);
    Line('visit (skip Expr children): ' + Tools.Events);
    Line('quoting: ' + Atom('a "b"\') + ' ' + Atom('') + ' ' + Atom('x;y') + ' ' + Atom('tab'#9'here'));
    Big := '1';
    for I := 1 to 20000 do
      Big := Big + ' + 1';
    RDeep := Parser.ParseString(Big, TParseOptions.Make(True));
    try
      Deep := RDeep.Token;
      List := Walk(Deep);
      Names := IntToStr(List.Count);
      List.Free;
      List := Terminals(Deep);
      Line('deep: ' + Names + ' tokens, ' + IntToStr(List.Count) + ' terminals, sexp ' +
        IntToStr(Length(ToSexp(Grammar, Deep))) + ' chars, text ' + IntToStr(Length(Text(Deep))) + ' chars');
      List.Free;
    finally
      RDeep.Free;
    end;
    Line;
  finally
    R.Free;
    Tools.Free;
  end;
end;

begin
  Grammar := CreateSumGrammar;
  Parser := TParser.Create(Grammar);
  try
    RunString('A: string, trim=off', '1 + 2 /* block */ + 3 // trailing'#10, False);
    RunString('B: string, trim=on', '1 + 2 /* block */ + 3 // trailing'#10, True);
    RunFile('C: file with CRLF, trim=on', '40 +'#13#10'  2'#13#10, True);
    RunString('D: syntax error', '1 + + 2', False);
    RunString('E: lexical error', '1 $ 2', False);
    RunString('F: unterminated comment', '1 + /* never closed', False);
    RunString('G: empty input', '', False);
    RunString('H: unicode whitespace', '1'#$00A0'+'#$3000'2', False);
    RunString('I: trace, trim=on', '1 + 2', True, TConsoleTrace.Create);
    RunString('J: syntax error at first token', '+ 1', False);
    RunString('K: nested comments', '1 /* a /* b */ c */ + 2', True);
    RunString('L: line comment at EOF', '1 + 2 // no newline', True);
    RunString('M: lone CR and CRLF line breaks', '1'#13'+'#13#10'2', True);
    LexerCases;
    TreeCases;
  finally
    Parser.Free;
    Grammar.Free;
  end;
end.
