unit Migrate.Repair.ShownProperty;

{ a property of the base's shown again, and the base has none: the line is out }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TShownPropertyRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TShownPropertyRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('No property found to override', ABlamed.Text) > 0;
end;

function TShownPropertyRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Shown := TRegEx.Match(ABlamed.Line, '^\s*property\s+(\w+)\s*(default\s+[^;]+|stored\s+[^;]+|nodefault)?;', [roIgnoreCase]);
  if not Shown.Success then
    Exit(False);
  ABlamed.NotShown := ABlamed.NotShown + [Shown.Groups[1].Value];
  ABlamed.Line := '//' + ABlamed.Line;
  Result := True;
end;

initialization
  RegisterRepair(100, TShownPropertyRepair.Create);
end.
