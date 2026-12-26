unit Migrate.Repair.SimpleCombo;

{ a combo box whose list is always open (csSimple) does not exist here: what asks for that style has its answer }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TSimpleComboRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TSimpleComboRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('"csSimple"', ABlamed.Text) > 0;
end;

function TSimpleComboRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(TRegEx.Replace(Before, '\b(\w+\.)*Style\s*<>\s*csSimple\b', 'True{csSimple}', [roIgnoreCase]),
    '\b(\w+\.)*Style\s*=\s*csSimple\b', 'False{csSimple}', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(700, TSimpleComboRepair.Create);
end.
