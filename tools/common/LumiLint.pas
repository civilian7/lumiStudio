unit LumiLint;

(* Which code inspections (Insight.Inspections, LUMI4001..) a project wants: .lumiproj "lint", for lumi lint, lumi build
  and check, and the IDE's editor:

    "lint": {"disable": ["with"], "enable": ["destroy"], "errors": ["LUMI4012"]}

  by kind or by code. disable: never reported. enable: lumi build and check report it too, though it is a matter of
  style. errors: an error, the build fails. *)

interface

{$REGION 'uses'}
uses
  System.Json;
{$ENDREGION}

type
  TLintRules = record
    { kinds, |a|b| }
    Disabled, Enabled, Errors: string;
    { names in "lint" that are no inspection }
    Unknown: TArray<string>;
    { AStyle: what is a matter of style too (lumi lint) }
    function Reports(const AKind: string; AStyle: Boolean): Boolean;
    function IsError(const AKind: string): Boolean;
  end;

{ a project's (its .lumiproj object; nil: none) }
function LintRulesOf(AProject: TJsonObject): TLintRules;
{ the project's in AFolder, read again when its file changes; no project there, or one that cannot be read: no rules }
function LintRulesIn(const AFolder: string): TLintRules;

implementation

{$REGION 'uses'}
uses
  SysUtils, Classes, LumiProjectFile, Insight.Inspections;
{$ENDREGION}

var
  ReadFile: string;
  ReadAge: TDateTime;
  ReadRules: TLintRules;

function TLintRules.Reports(const AKind: string; AStyle: Boolean): Boolean;
begin
  var Name := '|' + AKind + '|';
  if Disabled.Contains(Name) then
    Exit(False);
  if AStyle or Enabled.Contains(Name) or Errors.Contains(Name) then
    Exit(True);
  Result := True;
  for var Known in InspectionKinds do
    if Known.Kind = AKind then
      Exit(not Known.Style);
end;

function TLintRules.IsError(const AKind: string): Boolean;
begin
  Result := Errors.Contains('|' + AKind + '|');
end;

function LintRulesOf(AProject: TJsonObject): TLintRules;
begin
  Result := Default(TLintRules);
  if (AProject = nil) or (AProject.Types['lint'] <> jdtObject) then
    Exit;
  var Lint := AProject.O['lint'];
  for var Key in ['disable', 'enable', 'errors'] do
  begin
    if Lint.Types[Key] <> jdtArray then
      Continue;
    var Items := Lint.A[Key];
    var Kinds := '|';
    for var I := 0 to Items.Count - 1 do
    begin
      var Name := if Items.Types[I] = jdtString then Items.S[I] else '';
      var Kind := InspectionKindOf(Name);
      if Kind = '' then
        Result.Unknown := Result.Unknown + [Name]
      else
        Kinds := Kinds + Kind + '|';
    end;
    if Key = 'disable' then
      Result.Disabled := Kinds
    else if Key = 'enable' then
      Result.Enabled := Kinds
    else
      Result.Errors := Kinds;
  end;
end;

function LintRulesIn(const AFolder: string): TLintRules;
begin
  Result := Default(TLintRules);
  if (AFolder = '') or not HasProjectFile(AFolder) then
    Exit;
  var FileName := ProjectFileOf(AFolder);
  var Age: TDateTime := 0;
  if not FileAge(FileName, Age) then
    Exit;
  if SameText(FileName, ReadFile) and (Age = ReadAge) then
    Exit(ReadRules);
  var Text := TStringList.Create;
  try
    try
      Text.LoadFromFile(FileName, TEncoding.UTF8);
      var Project := ParseJsonObject(Text.Text);
      try
        Result := LintRulesOf(Project);
      finally
        Project.Free;
      end;
    except
      { being written, or not JSON (yet): the build says so }
      on Exception do
        Exit;
    end;
  finally
    Text.Free;
  end;
  ReadFile := FileName;
  ReadAge := Age;
  ReadRules := Result;
end;

end.
