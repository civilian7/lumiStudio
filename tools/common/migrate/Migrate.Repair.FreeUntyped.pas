unit Migrate.Repair.FreeUntyped;

{ FreeAndNil takes an object here, as Delphi's does since 10.4; an older library hands it a parameter without a type }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TFreeUntypedRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TFreeUntypedRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := (Pos('Got "<Formal type>", expected "TObject"', ABlamed.Text) > 0) and (Pos('freeandnil', LowerCase(ABlamed.Line)) > 0);
end;

function TFreeUntypedRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '\b(FreeAndNil\s*\(\s*)(\w+)(\s*\))', '$1TObject($2)$3', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(900, TFreeUntypedRepair.Create);
end.
