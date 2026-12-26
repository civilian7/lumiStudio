unit Migrate.Repair.NothingToOverride;

{ a method the platform's class never calls: it stays, for the code that calls it }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Math, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TNothingToOverrideRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TNothingToOverrideRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := Pos('There is no method in an ancestor class to be overridden', ABlamed.Text) > 0;
end;

function TNothingToOverrideRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  var Method := TRegEx.Match(ABlamed.Line, '^\s*(class\s+)?(procedure|function)\s+(\w+)', [roIgnoreCase]);
  if not Method.Success then
    Exit(False);
  { the word may stand some lines on }
  var Last := Min(ABlamed.At + 4, ABlamed.Lines.Count - 1);
  while (ABlamed.At <= Last) and not TRegEx.IsMatch(ABlamed.Line, '\boverride\s*;', [roIgnoreCase]) do
  begin
    Inc(ABlamed.At);
    if (ABlamed.At <= Last) and TRegEx.IsMatch(ABlamed.Line, '^\s*(procedure|function|constructor|destructor|property|end)\b', [roIgnoreCase]) then
      ABlamed.At := Last + 1;
  end;
  if ABlamed.At > Last then
    Exit(False);
  ABlamed.Line := TRegEx.Replace(ABlamed.Line, '\boverride\s*;', 'virtual;', [roIgnoreCase]);
  ABlamed.NotCalled := ABlamed.NotCalled + [Method.Groups[3].Value];
  Result := True;
end;

initialization
  RegisterRepair(500, TNothingToOverrideRepair.Create);
end.
