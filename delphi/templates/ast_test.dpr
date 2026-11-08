program AstTest;
{ Evaluates a Calc expression through the generated typed AST and exercises the tree utilities
  (run by run_test.sh; the output is compared with tools/pgt/ast_expected.txt). }

{$APPTYPE CONSOLE}
{$I Gold.Defines.inc}

uses
{$IFDEF FPC}
  SysUtils, Generics.Collections,
{$ELSE}
  System.SysUtils, System.Generics.Collections,
{$ENDIF}
  Gold.Engine.Types,
  Gold.Engine.Grammar,
  Gold.Engine.Token,
  Gold.Engine.Parser,
  Gold.Engine.Tree,
  CalcGrammar,
  CalcAst;

type
  TEvaluator = class(TAstVisitor)
  public
    Value: Int64;
    function Eval(ANode: TAstNode): Int64;
    procedure VisitAst_AddExp_AddExp_Plus_MultExp(ANode: TAst_AddExp_AddExp_Plus_MultExp); override;
    procedure VisitAst_AddExp_AddExp_Minus_MultExp(ANode: TAst_AddExp_AddExp_Minus_MultExp); override;
    procedure VisitAst_AddExp_MultExp(ANode: TAst_AddExp_MultExp); override;
    procedure VisitAst_MultExp_MultExp_Times_NegateExp(ANode: TAst_MultExp_MultExp_Times_NegateExp); override;
    procedure VisitAst_MultExp_MultExp_Div_NegateExp(ANode: TAst_MultExp_MultExp_Div_NegateExp); override;
    procedure VisitAst_MultExp_NegateExp(ANode: TAst_MultExp_NegateExp); override;
    procedure VisitAst_NegateExp_Minus_Value(ANode: TAst_NegateExp_Minus_Value); override;
    procedure VisitAst_NegateExp_Value(ANode: TAst_NegateExp_Value); override;
    procedure VisitAst_Value_Number(ANode: TAst_Value_Number); override;
    procedure VisitAst_Value_Lparen_AddExp_Rparen(ANode: TAst_Value_Lparen_AddExp_Rparen); override;
  end;

  TCounter = class(TAstVisitor)
  public
    Nodes: Integer;
    procedure VisitDefault(ANode: TAstNode); override;
  end;

  { Callbacks for the tree utilities (method pointers work in Delphi and in Free Pascal). }
  TTools = class
  public
    Grammar: TGrammar;
    Depth, MaxDepth, Entered: Integer;
    function IsNumber(AToken: TToken): Boolean;
    function EnterDepth(AToken: TToken): Boolean;
    procedure LeaveDepth(AToken: TToken);
    function EnterNotValue(AToken: TToken): Boolean;
  end;

function TEvaluator.Eval(ANode: TAstNode): Int64;
begin
  ANode.Accept(Self);
  Result := Value;
end;

procedure TEvaluator.VisitAst_AddExp_AddExp_Plus_MultExp(ANode: TAst_AddExp_AddExp_Plus_MultExp);
var
  A: Int64;
begin
  A := Eval(ANode.Children[0]);
  Value := A + Eval(ANode.Children[2]);
end;

procedure TEvaluator.VisitAst_AddExp_AddExp_Minus_MultExp(ANode: TAst_AddExp_AddExp_Minus_MultExp);
var
  A: Int64;
begin
  A := Eval(ANode.Children[0]);
  Value := A - Eval(ANode.Children[2]);
end;

procedure TEvaluator.VisitAst_AddExp_MultExp(ANode: TAst_AddExp_MultExp);
begin
  Eval(ANode.Children[0]);
end;

procedure TEvaluator.VisitAst_MultExp_MultExp_Times_NegateExp(ANode: TAst_MultExp_MultExp_Times_NegateExp);
var
  A: Int64;
begin
  A := Eval(ANode.Children[0]);
  Value := A * Eval(ANode.Children[2]);
end;

procedure TEvaluator.VisitAst_MultExp_MultExp_Div_NegateExp(ANode: TAst_MultExp_MultExp_Div_NegateExp);
var
  A: Int64;
begin
  A := Eval(ANode.Children[0]);
  Value := A div Eval(ANode.Children[2]);
end;

procedure TEvaluator.VisitAst_MultExp_NegateExp(ANode: TAst_MultExp_NegateExp);
begin
  Eval(ANode.Children[0]);
end;

procedure TEvaluator.VisitAst_NegateExp_Minus_Value(ANode: TAst_NegateExp_Minus_Value);
begin
  Value := -Eval(ANode.Children[1]);
end;

procedure TEvaluator.VisitAst_NegateExp_Value(ANode: TAst_NegateExp_Value);
begin
  Eval(ANode.Children[0]);
end;

procedure TEvaluator.VisitAst_Value_Number(ANode: TAst_Value_Number);
begin
  Value := StrToInt64(string(ANode.Children[0].Text));
end;

procedure TEvaluator.VisitAst_Value_Lparen_AddExp_Rparen(ANode: TAst_Value_Lparen_AddExp_Rparen);
begin
  Eval(ANode.Children[1]);
end;

procedure TCounter.VisitDefault(ANode: TAstNode);
begin
  Inc(Nodes);
  inherited VisitDefault(ANode);
end;

function TTools.IsNumber(AToken: TToken): Boolean;
begin
  Result := SymbolName(Grammar, AToken) = 'Number';
end;

function TTools.EnterDepth(AToken: TToken): Boolean;
begin
  Inc(Depth);
  if Depth > MaxDepth then
    MaxDepth := Depth;
  Result := True;
end;

procedure TTools.LeaveDepth(AToken: TToken);
begin
  Dec(Depth);
end;

function TTools.EnterNotValue(AToken: TToken): Boolean;
begin
  Inc(Entered);
  Result := SymbolName(Grammar, AToken) <> 'Value';
end;

function Join(AList: TTokenList; const ASeparator: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to AList.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ASeparator;
    Result := Result + string(AList[I].DataText);
  end;
end;

var
  Grammar: TGrammar;
  Parser: TParser;
  Parsed, Small: TParseResult;
  Root: TAstNode;
  Counter: TCounter;
  Evaluator: TEvaluator;
  Tools: TTools;
  List: TTokenList;
  Top, Child: TToken;
  RootName: string;
begin
  Grammar := CreateCalcGrammar;
  Parser := TParser.Create(Grammar);
  Tools := TTools.Create;
  Tools.Grammar := Grammar;
  try
    Parsed := Parser.ParseString('10 / 2 + 1 * (3 - 4) - -5', TParseOptions.Make(False));
    try
      Root := BuildAst(Parsed.Token);
      Counter := TCounter.Create;
      Evaluator := TEvaluator.Create;
      try
        Root.Accept(Counter);
        WriteLn('value: ', Evaluator.Eval(Root));
        RootName := Root.Name;
        Delete(RootName, 1, 1); { the leading "T" of the class name }
        WriteLn('root: ', RootName, ' rule ', Root.Rule, ' head ', Root.Head);
        WriteLn('nodes: ', Counter.Nodes, ' text: ', string(Root.Text));
      finally
        Evaluator.Free;
        Counter.Free;
        Root.Free;
      end;

      { tree utilities on the generic parse tree }
      Top := Parsed.Token;
      List := Terminals(Top);
      WriteLn('terminals: ', Join(List, ' '));
      List.Free;
      List := FindAll(Top, Tools.IsNumber);
      WriteLn('numbers: ', Join(List, ','));
      List.Free;
      List := ChildrenNamed(Grammar, Top, 'Add Exp');
      Child := ChildNamed(Grammar, Top, 'Mult Exp');
      WriteLn('named: ', List.Count, ' ', string(Text(Child)));
      List.Free;
      Visit(Top, Tools.EnterDepth, Tools.LeaveDepth);
      WriteLn('depth: ', Tools.MaxDepth);
      Visit(Top, Tools.EnterNotValue, nil);
      WriteLn('skip-value: ', Tools.Entered);
      WriteLn('sexp: ', string(ToSexp(Grammar, Top)));
    finally
      Parsed.Free;
    end;
    Small := Parser.ParseString('(1 + 2) * 3', TParseOptions.Make(True));
    try
      WriteLn('pretty:');
      WriteLn(string(ToSexp(Grammar, Small.Token, True)));
    finally
      Small.Free;
    end;
  finally
    Tools.Free;
    Parser.Free;
    Grammar.Free;
  end;
end.
