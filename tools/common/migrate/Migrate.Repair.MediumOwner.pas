unit Migrate.Repair.MediumOwner;

{ the field of TStgMedium that Delphi calls unkForRelease has the name of the Windows headers here }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TMediumOwnerRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TMediumOwnerRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('no member "unkForRelease"', ABlamed.Text) > 0;
end;

function TMediumOwnerRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Before := ABlamed.Line;
  ABlamed.Line := TRegEx.Replace(Before, '\.\s*unkForRelease\b', '.pUnkForRelease', [roIgnoreCase]);
  Result := ABlamed.Line <> Before;
end;

initialization
  RegisterRepair(600, TMediumOwnerRepair.Create);
end.
