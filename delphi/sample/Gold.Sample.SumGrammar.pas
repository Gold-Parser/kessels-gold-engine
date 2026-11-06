{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Hand-built tables of the "Sum" sample grammar (see docs/DESIGN.md, section 8). }
unit Gold.Sample.SumGrammar;

{$I Gold.Defines.inc}

interface

uses
  Gold.Engine.Types, Gold.Engine.Grammar;

function CreateSumGrammar: TGrammar;

implementation

function CreateSumGrammar: TGrammar;
var
  Digits, Plus, Slash, Star, WhiteSpace: TCharSet;
begin
  Digits := CharSetOf([$30, $31, $32, $33, $34, $35, $36, $37, $38, $39]);
  Plus := CharSetOf([$2B]);
  Slash := CharSetOf([$2F]);
  Star := CharSetOf([$2A]);
  WhiteSpace := CharSetOf([$0009, $000A, $000B, $000C, $000D, $0020, $00A0,
    $2028, $2029, $202F, $205F, $3000]);

  Result := TGrammar.Create(True, 9, 0, 0,
    [ SymbolOf(skEof, 'EOF'),
      SymbolOf(skError, 'Error'),
      SymbolOf(skWhiteSpace, 'Whitespace'),
      SymbolOf(skCommentLine, '//'),
      SymbolOf(skCommentStart, '/*'),
      SymbolOf(skCommentEnd, '*/'),
      SymbolOf(skTerminal, 'Number'),
      SymbolOf(skTerminal, '+'),
      SymbolOf(skNonTerminal, 'Expr'),
      SymbolOf(skNonTerminal, 'Program') ],
    [ RuleOf(9, [8], '<Program> ::= <Expr>'),
      RuleOf(8, [8, 7, 6], '<Expr> ::= <Expr> + Number'),
      RuleOf(8, [6], '<Expr> ::= Number') ],
    [ DfaStateOf(-1, [EdgeOf(1, Digits), EdgeOf(2, Plus), EdgeOf(3, WhiteSpace),
        EdgeOf(4, Slash), EdgeOf(7, Star)]),
      DfaStateOf(6, [EdgeOf(1, Digits)]),
      DfaStateOf(7, []),
      DfaStateOf(2, [EdgeOf(3, WhiteSpace)]),
      DfaStateOf(-1, [EdgeOf(5, Slash), EdgeOf(6, Star)]),
      DfaStateOf(3, []),
      DfaStateOf(4, []),
      DfaStateOf(-1, [EdgeOf(8, Slash)]),
      DfaStateOf(5, []) ],
    [ LalrStateOf([ActionOf(6, akShift, 1), ActionOf(8, akGoto, 2), ActionOf(9, akGoto, 3)]),
      LalrStateOf([ActionOf(0, akReduce, 2), ActionOf(7, akReduce, 2)]),
      LalrStateOf([ActionOf(0, akReduce, 0), ActionOf(7, akShift, 4)]),
      LalrStateOf([ActionOf(0, akAccept, 0)]),
      LalrStateOf([ActionOf(6, akShift, 5)]),
      LalrStateOf([ActionOf(0, akReduce, 1), ActionOf(7, akReduce, 1)]) ]);
end;

end.
