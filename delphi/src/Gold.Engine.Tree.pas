{ Tree utilities: walking, visiting, searching, text extraction and S-expressions.

  An add-on: nothing in the engine core uses it (add Gold.Engine.Tree to the uses clause). Every routine is
  iterative, so very deep trees (long left-recursive chains) are safe. Identical in design in every language port;
  see docs/TREE.md.

  Callbacks are method pointers ("of object"), or anonymous methods in Delphi. Lists returned by Walk, Terminals,
  FindAll and ChildrenNamed hold the tokens without owning them: free the list, never the tokens. }
unit Gold.Engine.Tree;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  SysUtils, Generics.Collections,
{$ELSE}
  System.SysUtils, System.Generics.Collections,
{$ENDIF}
  Gold.Engine.Types, Gold.Engine.Grammar, Gold.Engine.Token;

type
  TTokenList = TList<TToken>;
{$IFDEF FPC}
  { Test or enter callback; for Visit, False skips the children. }
  TTokenPredicate = function(AToken: TToken): Boolean of object;
  TTokenAction = procedure(AToken: TToken) of object;
{$ELSE}
  TTokenPredicate = reference to function(AToken: TToken): Boolean;
  TTokenAction = reference to procedure(AToken: TToken);
{$ENDIF}

{ Every token of the tree, parents before children, children in order (pre-order). The caller frees the list. }
function Walk(ARoot: TToken): TTokenList;

{ Depth-first visit with callbacks. AEnter runs before the children; returning False skips them (ALeave still
  runs). ALeave runs after the children. Either may be nil. }
procedure Visit(ARoot: TToken; AEnter: TTokenPredicate; ALeave: TTokenAction);

{ The terminals of the tree in source order. The caller frees the list. }
function Terminals(ARoot: TToken): TTokenList;

{ The texts of all terminals concatenated (no separators). }
function Text(ARoot: TToken): UnicodeString;

{ Name of the token's symbol (for a reduction: the rule's nonterminal). }
function SymbolName(AGrammar: TGrammar; AToken: TToken): UnicodeString;

{ All tokens (pre-order) for which the predicate is true. The caller frees the list. }
function FindAll(ARoot: TToken; APredicate: TTokenPredicate): TTokenList;

{ The first token (pre-order) for which the predicate is true, else nil. }
function FindFirstToken(ARoot: TToken; APredicate: TTokenPredicate): TToken;

{ The direct children whose symbol is called AName. The caller frees the list. }
function ChildrenNamed(AGrammar: TGrammar; AToken: TToken; const AName: UnicodeString): TTokenList;

{ The first direct child whose symbol is called AName, else nil. }
function ChildNamed(AGrammar: TGrammar; AToken: TToken; const AName: UnicodeString): TToken;

{ The tree as an S-expression. A reduction is (Name child ...) with spaces in the name written as _; a terminal
  is its text. Text is written bare when it is non-empty and made of the characters ! .. ~ except ( ) " ; \ ;
  otherwise it is double-quoted with \", \\, \n, \r and \t escapes.
  APretty puts every child of a reduction that has a reduction child on its own line, indented two spaces per
  level; a reduction whose children are all terminals stays on one line. }
function ToSexp(AGrammar: TGrammar; ARoot: TToken; APretty: Boolean = False): UnicodeString;

{ AValue as an S-expression atom: bare when safe, otherwise quoted and escaped (see ToSexp). }
function Atom(const AValue: UnicodeString): UnicodeString;

implementation

type
  TVisitFrame = record
    Token: TToken;
    Leaving: Boolean;
  end;

  { An open reduction while writing an S-expression. }
  TSexpFrame = record
    Token: TToken;
    Next: Integer;
    Indent: Integer;
    Block: Boolean; { children on their own lines }
  end;

function VisitFrame(AToken: TToken; ALeaving: Boolean): TVisitFrame;
begin
  Result.Token := AToken;
  Result.Leaving := ALeaving;
end;

function Walk(ARoot: TToken): TTokenList;
var
  Stack: TTokenList;
  Token: TToken;
  I: Integer;
begin
  Result := TTokenList.Create;
  Stack := TTokenList.Create;
  try
    Stack.Add(ARoot);
    while Stack.Count > 0 do
    begin
      Token := Stack[Stack.Count - 1];
      Stack.Delete(Stack.Count - 1);
      Result.Add(Token);
      for I := Token.ChildCount - 1 downto 0 do
        Stack.Add(Token[I]);
    end;
  finally
    Stack.Free;
  end;
end;

procedure Visit(ARoot: TToken; AEnter: TTokenPredicate; ALeave: TTokenAction);
var
  Stack: TList<TVisitFrame>;
  Frame: TVisitFrame;
  Descend: Boolean;
  I: Integer;
begin
  Stack := TList<TVisitFrame>.Create;
  try
    Stack.Add(VisitFrame(ARoot, False));
    while Stack.Count > 0 do
    begin
      Frame := Stack[Stack.Count - 1];
      Stack.Delete(Stack.Count - 1);
      if Frame.Leaving then
      begin
        if Assigned(ALeave) then
          ALeave(Frame.Token);
        Continue;
      end;
      Descend := (not Assigned(AEnter)) or AEnter(Frame.Token);
      Stack.Add(VisitFrame(Frame.Token, True));
      if Descend then
        for I := Frame.Token.ChildCount - 1 downto 0 do
          Stack.Add(VisitFrame(Frame.Token[I], False));
    end;
  finally
    Stack.Free;
  end;
end;

function Terminals(ARoot: TToken): TTokenList;
var
  All: TTokenList;
  Token: TToken;
begin
  Result := TTokenList.Create;
  All := Walk(ARoot);
  try
    for Token in All do
      if not Token.IsReduction then
        Result.Add(Token);
  finally
    All.Free;
  end;
end;

function Text(ARoot: TToken): UnicodeString;
var
  List: TTokenList;
  Token: TToken;
begin
  Result := '';
  List := Terminals(ARoot);
  try
    for Token in List do
      Result := Result + Token.DataText;
  finally
    List.Free;
  end;
end;

function SymbolName(AGrammar: TGrammar; AToken: TToken): UnicodeString;
begin
  Result := AGrammar.Symbols[AToken.Symbol].Name;
end;

function FindAll(ARoot: TToken; APredicate: TTokenPredicate): TTokenList;
var
  All: TTokenList;
  Token: TToken;
begin
  Result := TTokenList.Create;
  All := Walk(ARoot);
  try
    for Token in All do
      if APredicate(Token) then
        Result.Add(Token);
  finally
    All.Free;
  end;
end;

function FindFirstToken(ARoot: TToken; APredicate: TTokenPredicate): TToken;
var
  All: TTokenList;
  Token: TToken;
begin
  Result := nil;
  All := Walk(ARoot);
  try
    for Token in All do
      if APredicate(Token) then
        Exit(Token);
  finally
    All.Free;
  end;
end;

function ChildrenNamed(AGrammar: TGrammar; AToken: TToken; const AName: UnicodeString): TTokenList;
var
  I: Integer;
begin
  Result := TTokenList.Create;
  for I := 0 to AToken.ChildCount - 1 do
    if SymbolName(AGrammar, AToken[I]) = AName then
      Result.Add(AToken[I]);
end;

function ChildNamed(AGrammar: TGrammar; AToken: TToken; const AName: UnicodeString): TToken;
var
  I: Integer;
begin
  for I := 0 to AToken.ChildCount - 1 do
    if SymbolName(AGrammar, AToken[I]) = AName then
      Exit(AToken[I]);
  Result := nil;
end;

function Atom(const AValue: UnicodeString): UnicodeString;
var
  Bare: Boolean;
  C: WideChar;
begin
  Bare := AValue <> '';
  for C in AValue do
    if (C < '!') or (C > '~') or (C = '(') or (C = ')') or (C = '"') or (C = ';') or (C = '\') then
    begin
      Bare := False;
      Break;
    end;
  if Bare then
    Exit(AValue);
  Result := '"';
  for C in AValue do
    case C of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      #9: Result := Result + '\t';
    else
      Result := Result + C;
    end;
  Result := Result + '"';
end;

function ToSexp(AGrammar: TGrammar; ARoot: TToken; APretty: Boolean): UnicodeString;
var
  Stack: TList<TSexpFrame>;
  Frame: TSexpFrame;
  Top: Integer;
  Child: TToken;
  I: Integer;

  procedure Open(AToken: TToken; AIndent: Integer; ANewline: Boolean);
  var
    Entry: TSexpFrame;
    J: Integer;
  begin
    Entry.Token := AToken;
    Entry.Next := 0;
    Entry.Indent := AIndent;
    Entry.Block := False;
    if APretty then
      for J := 0 to AToken.ChildCount - 1 do
        if AToken[J].IsReduction then
        begin
          Entry.Block := True;
          Break;
        end;
    if ANewline then
      Result := Result + #10 + StringOfChar(' ', AIndent * 2);
    Result := Result + '(' + Atom(StringReplace(SymbolName(AGrammar, AToken), ' ', '_', [rfReplaceAll]));
    Stack.Add(Entry);
  end;

begin
  Result := '';
  Stack := TList<TSexpFrame>.Create;
  try
    if ARoot.IsReduction then
      Open(ARoot, 0, False)
    else
      Result := Atom(ARoot.DataText);
    while Stack.Count > 0 do
    begin
      Top := Stack.Count - 1;
      Frame := Stack[Top];
      if Frame.Next >= Frame.Token.ChildCount then
      begin
        Result := Result + ')';
        Stack.Delete(Top);
        Continue;
      end;
      Child := Frame.Token[Frame.Next];
      Inc(Frame.Next);
      Stack[Top] := Frame;
      if Child.IsReduction then
      begin
        if not Frame.Block then
          Result := Result + ' ';
        Open(Child, Frame.Indent + 1, Frame.Block);
      end
      else if Frame.Block then
        Result := Result + #10 + StringOfChar(' ', (Frame.Indent + 1) * 2) + Atom(Child.DataText)
      else
        Result := Result + ' ' + Atom(Child.DataText);
    end;
  finally
    Stack.Free;
  end;
end;

end.
