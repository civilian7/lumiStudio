unit Migrate.Repairs;

(* lumi migrate, a line of a library's unit that the compiler blames: the cases with only one way out.

  A case is a class of its own, in a unit of its own (Migrate.Repair.*.pas), which registers it. It says which messages
  it is for (Takes) and changes the line (Repair). The first one that takes a message has it, whether it can change the
  line or not; the others are not asked. The units are named in Migrate.Cases, and nowhere else.

  The cases are used by several threads at once: they keep nothing. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  { the line the compiler blames, in its unit }
  TBlamedLine = class
  public
    Lines: TStringList;
    { counted from 0; a case that changes another line moves it }
    At: Integer;
    { what the compiler says }
    Text: string;
    { what a person is told: properties taken out, methods that nothing calls }
    NotShown, NotCalled: TArray<string>;
    function GetLine: string;
    procedure SetLine(const AText: string);
    property Line: string read GetLine write SetLine;
  end;

  TLineRepair = class abstract
  public
    function Takes(ABlamed: TBlamedLine): Boolean; virtual; abstract;
    { False: nothing to do here }
    function Repair(ABlamed: TBlamedLine): Boolean; virtual; abstract;
  end;

{ AOrder: the lower goes first; two cases with one order are a mistake }
procedure RegisterRepair(AOrder: Integer; ARepair: TLineRepair);
{ True: a line was changed }
function RepairLine(ABlamed: TBlamedLine): Boolean;

implementation

var
  Repairs: TObjectList<TLineRepair>;
  Orders: TList<Integer>;

function TBlamedLine.GetLine: string;
begin
  Result := Lines[At];
end;

procedure TBlamedLine.SetLine(const AText: string);
begin
  Lines[At] := AText;
end;

procedure RegisterRepair(AOrder: Integer; ARepair: TLineRepair);
begin
  var Place := 0;
  while (Place < Orders.Count) and (Orders[Place] < AOrder) do
    Inc(Place);
  if (Place < Orders.Count) and (Orders[Place] = AOrder) then
    raise Exception.CreateFmt('%s and %s have the same order, %d', [ARepair.ClassName, Repairs[Place].ClassName, AOrder]);
  Orders.Insert(Place, AOrder);
  Repairs.Insert(Place, ARepair);
end;

function RepairLine(ABlamed: TBlamedLine): Boolean;
begin
  for var Item in Repairs do
    if Item.Takes(ABlamed) then
      Exit(Item.Repair(ABlamed));
  Result := False;
end;

initialization
  Repairs := TObjectList<TLineRepair>.Create(True);
  Orders := TList<Integer>.Create;

finalization
  Orders.Free;
  Repairs.Free;
end.
