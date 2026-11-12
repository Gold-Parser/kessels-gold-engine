program RecoverTest;
{ Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
  The output is compared with tools/pgt/recover_expected.txt, which every language reproduces. }

{$APPTYPE CONSOLE}
{$I Gold.Defines.inc}

uses
{$IFDEF FPC}
  SysUtils,
{$ELSE}
  System.SysUtils,
{$ENDIF}
  Gold.Engine.Types,
  Gold.Engine.Grammar,
  Gold.Engine.Text,
  Gold.Engine.Token,
  Gold.Engine.Parser,
  Gold.Engine.Diagnostics,
  Gold.Engine.Tree,
  StmtsGrammar;

function StatusName(AStatus: TParseStatus): string;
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

type
  TCase = record
    Source: UnicodeString;
    UseSync: Boolean;
    Limit: Integer;
  end;

function MakeCase(const ASource: UnicodeString; AUseSync: Boolean; ALimit: Integer): TCase;
begin
  Result.Source := ASource;
  Result.UseSync := AUseSync;
  Result.Limit := ALimit;
end;

var
  Grammar: TGrammar;
  Parser: TParser;
  Cases: array of TCase;
  Result_: TParseResult;
  Text: TUtf16Text;
  Options: TParseOptions;
  Shown, Label_, Message: UnicodeString;
  Errors: TDiagnosticArray;
  I: Integer;
begin
  Grammar := CreateStmtsGrammar;
  Parser := TParser.Create(Grammar);
  try
    SetLength(Cases, 12);
    Cases[0] := MakeCase('1 + 2; 3 * 4;', True, 100);
    Cases[1] := MakeCase('1 + ; 2 * 3;', True, 100);
    Cases[2] := MakeCase('1 2; 3 + ; 4 * ; 5;', True, 100);
    Cases[3] := MakeCase('{ 1 + ; 2; } 3;', True, 100);
    Cases[4] := MakeCase('1 + 2; $ 3; 4 @ 5;', True, 100);
    Cases[5] := MakeCase('(1 +; 2; 3;', True, 100);
    Cases[6] := MakeCase('4; (1 + ; 5;', True, 100);
    Cases[7] := MakeCase('1 + 2', True, 100);
    Cases[8] := MakeCase('1; 2 + 3', True, 100);
    Cases[9] := MakeCase('1 +'#10';'#10'2 * ;'#10'3;', True, 100);
    Cases[10] := MakeCase('1 2; 3 + ; 4 * ; 5;', True, 2);
    Cases[11] := MakeCase('1 + ; 2;', False, 100);
    for I := 0 to High(Cases) do
    begin
      Options := TParseOptions.Make(True);
      if Cases[I].UseSync then
        Options := Options.WithSync([';', '}'], Cases[I].Limit);
      Text := TUtf16Text.FromString(Cases[I].Source);
      Result_ := Parser.Parse(Text, Options);
      try
        Shown := StringReplace(Cases[I].Source, #10, '\n', [rfReplaceAll]);
        if Cases[I].Limit <> 100 then
          Label_ := 'max_errors=2'
        else if not Cases[I].UseSync then
          Label_ := 'no recovery'
        else
          Label_ := 'sync ; }';
        WriteLn('== ', I + 1, ': ', Shown, '  [', Label_, '] ==');
        WriteLn('status: ', StatusName(Result_.Status));
        WriteLn('errors: ', Result_.Errors.Count);
        if Result_.Truncated then
          WriteLn('truncated: true')
        else
          WriteLn('truncated: false');
        if Result_.Tree <> nil then
          WriteLn('tree: ', string(ToSexp(Grammar, Result_.Tree)))
        else
          WriteLn('tree: (none)');
        Message := FormatErrors(Grammar, Result_, Text, 'input.txt');
        if Message <> '' then
        begin
          WriteLn('diagnostics:');
          WriteLn(string(Message));
          Errors := DiagnoseAll(Grammar, Result_, 'input.txt');
          WriteLn('json:');
          WriteLn(string(RenderJsonList(Errors)));
          WriteLn('lsp:');
          WriteLn(string(RenderLspList(Errors)));
        end;
        WriteLn;
      finally
        Result_.Free;
        Text.Free;
      end;
    end;
    try
      Options := TParseOptions.Make(False).WithSync(['nope']);
      Text := TUtf16Text.FromString('1;');
      try
        Parser.Parse(Text, Options).Free;
        WriteLn('unknown sync token: accepted (wrong)');
      finally
        Text.Free;
      end;
    except
      on EArgumentException do
        WriteLn('unknown sync token: rejected');
    end;
  finally
    Parser.Free;
    Grammar.Free;
  end;
end.
