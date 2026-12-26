unit Migrate.Repair.TypePointer;

{ what a type's data refer to (BaseType, CompType …) is a pointer to a pointer in Delphi, and the pointer itself here }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TTypePointerRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TTypePointerRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := TRegEx.IsMatch(ABlamed.Text, 'Got "TTypeInfo",? expected "PTypeInfo"', [roIgnoreCase]);
end;

function TTypePointerRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '\b(BaseType|CompType|ParentInfo|IntfParent|ElType2|ElType|InstanceType|RefType|PropType)\^(?!\.)', '$1', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(800, TTypePointerRepair.Create);
end.
