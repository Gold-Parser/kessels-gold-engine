{ Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
  Parse tree node. Freeing the root frees the whole tree (replaces DeleteTokens). }
unit Gold.Engine.Token;

{$I Gold.Defines.inc}

interface

uses
{$IFDEF FPC}
  Generics.Collections,
{$ELSE}
  System.Generics.Collections,
{$ENDIF}
  Gold.Engine.Types;

type
  TToken = class
  private
    FReductionRule: Integer;
    FSymbol: Integer;
    FData: TTextSlice;
    FLine: Integer;
    FColumn: Integer;
    FChildren: TObjectList<TToken>; { owns the children; nil for terminals }
    function GetChild(AIndex: Integer): TToken;
  public
    constructor CreateTerminal(ASymbol: Integer; const AData: TTextSlice; ALine, AColumn: Integer);
    constructor CreateReduction(ARule, ASymbol, ALine, AColumn: Integer);
    destructor Destroy; override;
    { Takes ownership of AChild. }
    procedure InsertChild(AIndex: Integer; AChild: TToken);
    function ChildCount: Integer;
    function IsReduction: Boolean;
    function DataText: UnicodeString;
    property ReductionRule: Integer read FReductionRule; { -1 = terminal }
    property Symbol: Integer read FSymbol write FSymbol;
    property Data: TTextSlice read FData;
    property Line: Integer read FLine write FLine;
    property Column: Integer read FColumn write FColumn;
    property Children[AIndex: Integer]: TToken read GetChild; default;
  end;

implementation

constructor TToken.CreateTerminal(ASymbol: Integer; const AData: TTextSlice; ALine, AColumn: Integer);
begin
  inherited Create;
  FReductionRule := -1;
  FSymbol := ASymbol;
  FData := AData;
  FLine := ALine;
  FColumn := AColumn;
end;

constructor TToken.CreateReduction(ARule, ASymbol, ALine, AColumn: Integer);
begin
  inherited Create;
  FReductionRule := ARule;
  FSymbol := ASymbol;
  FData := TTextSlice.None;
  FLine := ALine;
  FColumn := AColumn;
  FChildren := TObjectList<TToken>.Create(True);
end;

{ Moves the children of ANode onto APending without freeing them. }
procedure DetachChildren(ANode: TToken; APending: TList<TToken>);
var
  I: Integer;
begin
  if (ANode.FChildren = nil) or (ANode.FChildren.Count = 0) then
    Exit;
  ANode.FChildren.OwnsObjects := False;
  for I := 0 to ANode.FChildren.Count - 1 do
    APending.Add(ANode.FChildren[I]);
  ANode.FChildren.Clear;
end;

{ Iterative: a deeply nested tree (e.g. a long left-recursive list) must not exhaust the stack. }
destructor TToken.Destroy;
var
  Pending: TList<TToken>;
  Node: TToken;
begin
  if (FChildren <> nil) and (FChildren.Count > 0) then
  begin
    Pending := TList<TToken>.Create;
    try
      DetachChildren(Self, Pending);
      while Pending.Count > 0 do
      begin
        Node := Pending[Pending.Count - 1];
        Pending.Delete(Pending.Count - 1);
        DetachChildren(Node, Pending);
        Node.Free;
      end;
    finally
      Pending.Free;
    end;
  end;
  FChildren.Free;
  inherited;
end;

procedure TToken.InsertChild(AIndex: Integer; AChild: TToken);
begin
  FChildren.Insert(AIndex, AChild);
end;

function TToken.ChildCount: Integer;
begin
  if FChildren = nil then
    Result := 0
  else
    Result := FChildren.Count;
end;

function TToken.GetChild(AIndex: Integer): TToken;
begin
  Result := FChildren[AIndex];
end;

function TToken.IsReduction: Boolean;
begin
  Result := FReductionRule >= 0;
end;

function TToken.DataText: UnicodeString;
begin
  Result := FData.ToString;
end;

end.
