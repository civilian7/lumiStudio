unit Migrate.Repair.FlatButton;

{ a speed button is always flat here, so there is no Flat. The table takes the line out where it can tell the class;
  this is for those it can not, FSpin.FUp.Flat := True }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TFlatButtonRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TFlatButtonRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('idents no member "flat"', LowerCase(ABlamed.Text)) > 0;
end;

{ only a whole statement on the line. An empty one stays, for the "then" that may stand before it }
function TFlatButtonRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '^(\s*)([\w.]+\.Flat\s*:=\s*[^;{}'']+);\s*$', '$1begin {$2} end;', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(1100, TFlatButtonRepair.Create);
end.
