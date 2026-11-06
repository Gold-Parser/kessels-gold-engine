{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Sample: parses the "Sum" grammar test cases A..M; output must equal docs/expected_output.txt. }
program GoldSample;

{$APPTYPE CONSOLE}
{$I Gold.Defines.inc}

uses
{$IFDEF FPC}
  SysUtils, Classes,
{$ELSE}
  System.SysUtils, System.Classes, System.IOUtils,
{$ENDIF}
  Gold.Engine.Types,
  Gold.Engine.Grammar,
  Gold.Engine.Token,
  Gold.Engine.Trace,
  Gold.Engine.Parser,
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
  finally
    Parser.Free;
    Grammar.Free;
  end;
end.
