unit Migrate.Repair.InheritedAbstract;

{ "inherited;" where the method above is abstract does nothing in Delphi, and is an error here }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TInheritedAbstractRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TInheritedAbstractRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('Abstract methods cannot be called directly', ABlamed.Text) > 0;
end;

{ with a name behind it, it is an error in Delphi as well. A "begin end" does nothing wherever a statement may stand }
function TInheritedAbstractRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '\binherited\s*(?=;|$)', 'begin {inherited: abstract} end', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(1000, TInheritedAbstractRepair.Create);
end.
