unit LumiTarget;

{ The systems lumi builds for. A project says its own in its project file ("target": "linux64"), a command line with
  --target=linux64; without either it is Windows. For Linux there are console and server programs, libraries and packages:
  the visual library is for Windows. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

type
  TBuildTarget = (btWin64, btLinux64);

const
  { the key of a project file, or of one of its configurations }
  TargetKey = 'target';
  { as a project file and --target write them; also the folder in lib, redist and a project's out }
  TargetNames: array[TBuildTarget] of string = ('win64', 'linux64');
  { the value of $(PLATFORM), Delphi's names }
  TargetPlatforms: array[TBuildTarget] of string = ('Win64', 'Linux64');

{ The target AName names, in any case; False when it names none. }
function TryTarget(const AName: string; out ATarget: TBuildTarget): Boolean;

{ The text of a package's source (.fpk, in the folder AFolder) as ATarget reads it: without the branches of
  $IFDEF and $IFNDEF MSWINDOWS, WIN64, LINUX and POSIX that are another system's, with the include files of the clauses
  that stay ('x.linux.inc') in their place on Linux. A branch on any other name is kept, with its $ELSE. }
function PackageTextFor(ATarget: TBuildTarget; const AText, AFolder: string): string;

implementation

function TryTarget(const AName: string; out ATarget: TBuildTarget): Boolean;
begin
  ATarget := btWin64;
  for var Candidate := Low(TBuildTarget) to High(TBuildTarget) do
    if SameText(Trim(AName), TargetNames[Candidate]) then
    begin
      ATarget := Candidate;
      Exit(True);
    end;
  Result := False;
end;

function PackageTextFor(ATarget: TBuildTarget; const AText, AFolder: string): string;
const
  LinuxInclude = '.linux.inc';
type
  TBranch = record
    { the condition is on a system's name; IsTaken: its text is ATarget's }
    IsSystem, IsTaken: Boolean;
  end;

  function IsSystemName(const AName: string; out AIsDefined: Boolean): Boolean;
  begin
    var IsWindows := SameText(AName, 'MSWINDOWS') or SameText(AName, 'WIN64');
    Result := IsWindows or SameText(AName, 'LINUX') or SameText(AName, 'POSIX');
    AIsDefined := IsWindows = (ATarget = btWin64);
  end;

begin
  Result := '';
  var Branches: TArray<TBranch> := nil;
  var At := 1;
  while At <= Length(AText) do
  begin
    var IsRead := True;
    for var Branch in Branches do
      IsRead := IsRead and Branch.IsTaken;
    var Open := Pos('{', AText, At);
    var Close := if Open > 0 then Pos('}', AText, Open) else 0;
    if Close = 0 then
    begin
      if IsRead then
        Result := Result + Copy(AText, At, MaxInt);
      Exit;
    end;
    if IsRead then
      Result := Result + Copy(AText, At, Open - At);
    At := Close + 1;
    var Comment := Copy(AText, Open, Close - Open + 1);
    var Words := Copy(Comment, 2, Length(Comment) - 2).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
    var Directive := if Length(Words) > 0 then UpperCase(Words[0]) else '';
    var Name := if Length(Words) > 1 then Words[1] else '';

    if (Directive = '$IFDEF') or (Directive = '$IFNDEF') then
    begin
      var Branch := Default(TBranch);
      var IsDefined: Boolean;
      Branch.IsSystem := IsSystemName(Name, IsDefined);
      Branch.IsTaken := not Branch.IsSystem or (IsDefined = (Directive = '$IFDEF'));
      Branches := Branches + [Branch];
    end
    else if (Directive = '$IF') or (Directive = '$IFOPT') then
    begin
      var Branch := Default(TBranch);
      Branch.IsTaken := True;
      Branches := Branches + [Branch];
    end
    else if (Directive = '$ELSE') and (Branches <> nil) then
    begin
      if Branches[High(Branches)].IsSystem then
        Branches[High(Branches)].IsTaken := not Branches[High(Branches)].IsTaken;
    end
    else if ((Directive = '$ENDIF') or (Directive = '$IFEND')) and (Branches <> nil) then
      SetLength(Branches, High(Branches))
    else if IsRead then
    begin
      var Included := IncludeTrailingPathDelimiter(AFolder) + Name.DeQuotedString;
      if ((Directive = '$I') or (Directive = '$INCLUDE')) and (ATarget = btLinux64) and Name.DeQuotedString.EndsWith(LinuxInclude, True) and
        FileExists(Included) then
      begin
        var Lines := autofree TStringList.Create;
        Lines.LoadFromFile(Included, TEncoding.UTF8);
        Result := Result + Lines.Text;
      end
      else
        Result := Result + Comment;
    end;
  end;
end;

end.
