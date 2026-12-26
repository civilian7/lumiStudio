unit Migrate.Repair.BorderStyle;

{ a control's border has another type than a form's }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TBorderStyleRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TBorderStyleRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('"TFormBorderStyle"', ABlamed.Text) > 0;
end;

function TBorderStyleRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  if Pos('"TBorderLineStyle"', ABlamed.Text) = 0 then
    Exit(False);
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(TRegEx.Replace(Before, '\bbsNone\b', 'blsNone', [roIgnoreCase]), '\bbsSingle\b', 'blsSolid', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(200, TBorderStyleRepair.Create);
end.
