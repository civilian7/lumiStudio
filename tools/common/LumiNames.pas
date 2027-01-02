unit LumiNames;

{ The names a new program, unit, form or class can have, for lumi new, add and rename: what the compiler, or a uses
  clause of a new source, would take for something else is refused before a file is made. }

interface

{ Why AName cannot be the name of a program, a unit or a form, a sentence without its full stop; '' when it can. ADotted:
  a unit's name may have dots (Shop.Orders). Refused: what is no identifier, a reserved word, the name of a unit of the
  platform - also the short one a source finds it by (SysUtils, Classes, Windows, DB) }
function NameProblem(const AName: string; ADotted: Boolean = False): string;
{ Raises NameProblem when there is one }
procedure CheckNewName(const AName: string; ADotted: Boolean = False);

implementation

{$REGION 'uses'}
uses
  System.SysUtils, Insight.Format;
{$ENDREGION}

{ a unit called AName is in the platform's library beside the program, or the compiler finds one there by that name }
function IsPlatformUnit(const AName: string): Boolean;
begin
  Result := False;
  var Library_ := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\lib\win64') + '\';
  for var Folder in ['', 'rtl\', 'base\'] do
    if FileExists(Library_ + Folder + AName + '.ppu') then
      Exit(True);
  if AName.Contains('.') then
    Exit;
  { the scopes of platform.cfg (-FN); of System. those of the run-time library alone, which Delphi's sources name so }
  for var Scope in ['Winapi.', 'System.Win.', 'System.'] do
    if FileExists(Library_ + 'rtl\' + Scope + AName + '.ppu') then
      Exit(True);
  Result := FileExists(Library_ + 'Data.' + AName + '.ppu');
end;

function NameProblem(const AName: string; ADotted: Boolean): string;
begin
  if not IsValidIdent(AName, ADotted) then
    Exit(AName + ' is not a name a program, a unit or a form can have');
  for var Part in AName.Split(['.']) do
    if IsReservedWord(Part) then
      Exit(Part + ' is a reserved word');
  Result := if IsPlatformUnit(AName) then AName + ' is a unit of the platform' else '';
end;

procedure CheckNewName(const AName: string; ADotted: Boolean);
begin
  var Problem := NameProblem(AName, ADotted);
  if Problem <> '' then
    raise Exception.Create(Problem);
end;

end.
