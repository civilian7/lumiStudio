unit Migrate.Repair.MissingSemicolon;

{ Delphi does not miss the semicolon after "external", which stands some lines before the one that is blamed }

interface

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, Migrate.Repairs;
{$ENDREGION}

type
  TMissingSemicolonRepair = class(TLineRepair)
  public
    function Takes(ABlamed: TBlamedLine): Boolean; override;
    function Repair(ABlamed: TBlamedLine): Boolean; override;
  end;

function TMissingSemicolonRepair.Takes(ABlamed: TBlamedLine): Boolean;
begin
  Result := (Pos('";" expected but "FUNCTION" found', ABlamed.Text) > 0) or (Pos('";" expected but "PROCEDURE" found', ABlamed.Text) > 0);
end;

function TMissingSemicolonRepair.Repair(ABlamed: TBlamedLine): Boolean;
begin
  Dec(ABlamed.At);
  while (ABlamed.At > 0) and ((Trim(ABlamed.Line) = '') or Trim(ABlamed.Line).StartsWith('//') or TRegEx.IsMatch(ABlamed.Line, '^\s*\{[^}]*\}\s*$')) do
    Dec(ABlamed.At);
  if (ABlamed.At < 0) or not TRegEx.IsMatch(ABlamed.Line, '\bexternal\b[^;]*$', [roIgnoreCase]) or (Pos('//', ABlamed.Line) > 0) then
    Exit(False);
  ABlamed.Line := TrimRight(ABlamed.Line) + ';';
  Result := True;
end;

initialization
  RegisterRepair(400, TMissingSemicolonRepair.Create);
end.
