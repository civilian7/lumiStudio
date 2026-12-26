unit Migrate.Repair.Transparent;

{ SetBkMode(DC, TRANSPARENT) in a class that has a property Transparent here: the property hides the constant }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TTransparentRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TTransparentRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := (Pos('Got "Boolean", expected "LongInt"', ABlamed.Text) > 0) and (Pos('setbkmode', LowerCase(ABlamed.Line)) > 0);
end;

function TTransparentRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '(?<=,)\s*TRANSPARENT(?=\s*\))', ' 1{TRANSPARENT}', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(300, TTransparentRepair.Create);
end.
