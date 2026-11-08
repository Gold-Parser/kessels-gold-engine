{ Tokenizer-only and full-parse throughput. Usage: Bench FILE [rounds] }
program Bench;

{$I Gold.Defines.inc}
{$APPTYPE CONSOLE}

uses
{$IFDEF FPC}
  SysUtils, DateUtils,
{$ELSE}
  System.SysUtils, System.DateUtils,
{$ENDIF}
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.Text, Gold.Engine.Token,
  Gold.Engine.Tokenizer, Gold.Engine.Parser, Gold.Engine.FlatTables, CalcGrammar;

function NowSeconds: Double;
begin
  Result := GetTickCount64 / 1000.0;
end;

var
  Grammar: TGrammar;
  Tables: TFlatTables;
  Text: TUtf16Text;
  Tokenizer: TDfaTokenizer;
  Parser: TParser;
  Result_: TParseResult;
  Tokens, Rounds, R: Integer;
  Scanned: TScannedToken;
  T, BestLex, BestParse, MB: Double;
begin
  Rounds := 3;
  if ParamCount >= 2 then
    Rounds := StrToInt(ParamStr(2));
  Text := TUtf16Text.FromFile(ParamStr(1));
  Grammar := CreateCalcGrammar;
  Tables := TFlatTables.Create(Grammar);
  MB := Text.Count / 1e6;
  Parser := TParser.Create(Grammar);
  BestLex := 1e9;
  BestParse := 1e9;
  Tokens := 0;
  for R := 1 to Rounds do
  begin
    T := NowSeconds;
    Tokenizer := TDfaTokenizer.Create(Tables, Text);
    Tokens := 0;
    repeat
      Tokenizer.NextToken(Scanned);
      Inc(Tokens);
    until Scanned.Symbol = EofSymbolIndex;
    Tokenizer.Free;
    if NowSeconds - T < BestLex then
      BestLex := NowSeconds - T;

    T := NowSeconds;
    Result_ := Parser.Parse(Text, TParseOptions.Make(True));
    if Result_.Status <> psAccept then
    begin
      WriteLn('parse failed');
      Halt(1);
    end;
    Result_.Free;
    if NowSeconds - T < BestParse then
      BestParse := NowSeconds - T;
  end;
  WriteLn(Format('input %.1f MB, %d tokens | tokenize %.3f s (%.2f MB/s) | parse %.3f s (%.2f MB/s)',
    [MB, Tokens, BestLex, MB / BestLex, BestParse, MB / BestParse]));
end.
