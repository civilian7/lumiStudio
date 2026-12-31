unit LumiProjectPackages;

(* The packages of a project's own: an application in several .fpl that are built with it. The project file names the
  folders of their projects (each a project with a package - .fpk - as its main source):

    { "main": "Shop.fpr", "runtimePackages": true,
      "packages": ["../packages/core", "../packages/sales"],
      "loadedPackages": ["../packages/reports"] }

  "packages" are linked: the program uses their units. "loadedPackages" are only built with it, for the program to load
  while it runs (LoadPackage, Vcl.ModuleManager). Both are relative to the project file, as "paths" is, and $(LUMI) is
  the platform's folder. A package's own project file has the same keys, for a build of that package alone; the ones it
  names are the application's too, without being named again.

  lumi build builds them first, each after the ones it requires, and only what changed; what it makes goes to the
  output folder of the project being built (the .fpl beside the program) and under its folder of units - never beside
  the package's sources, to the platform's library or to its bin. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, LumiTarget;
{$ENDREGION}

const
  LinkedPackagesKey = 'packages';
  LoadedPackagesKey = 'loadedPackages';

type
  TProjectPackage = record
    Name: string;
    { its project's folder and its .fpk }
    Folder, Source: string;
    { linked to the program: named in "packages", or required by one that is }
    Linked: Boolean;
    { all of its requires, the platform's too }
    Required: TStringArray;
    { where it is loaded (hexadecimal) }
    ImageBase: string;
    { its project's folder and its "paths": where its units and forms are }
    Folders: TArray<string>;
  end;

  { what is wrong with a project's list, and the file to say it at }
  TPackageProblem = record
    FileName, Text: string;
  end;

var
  { the system PackageUnits and PackageRequires read a package for: a package may contain other units on another }
  PackageTarget: TBuildTarget = btWin64;

{ the names in a package source's clause (AClause: 'contains' or 'requires'), in their order: the source
  without its comments and strings (a comment may run over lines and hold commas; an include directive is
  not followed), from the clause's word to its ';', the first word of each item ("X in 'x.pas'") }
function PackageClauseIn(const AText, AClause: string): TStringArray;
function PackageClause(const ADpk, AClause: string): TStringArray;
{ The units a package (.fpk) contains, in its order. }
function PackageUnits(const ADpk: string): TStringArray;
{ a package source's required packages }
function PackageRequires(const ADpk: string): TStringArray;

{ The units AMain (a program, a package) and the units it uses name with their files ("X in 'below\X.pas'"): the files
  that are there, AMain's own first. A path is relative to the folder of the source it is written in. AFolders: where
  the units named without a file are looked for }
function NamedUnitFiles(const AMain: string; const AFolders: TArray<string>): TArray<string>;

{ a path of a project file: relative to it, or to the platform's folder: $(LUMI)/tools/common }
function PathOfProject(const APath, AProjectDir, APlatformDir: string): string;

{ AProject (the project file of AProjectDir) names packages of its own }
function HasProjectPackages(AProject: TJsonObject): Boolean;

{ the packages of AProject and the ones those name, each after the ones it requires. AProblems: what keeps them from
  being built (then the result is not to be used) }
function ReadProjectPackages(const AProjectDir: string; AProject: TJsonObject; const APlatformDir: string;
  out AProblems: TArray<TPackageProblem>): TArray<TProjectPackage>;

{ the package of that name; -1 none }
function PackageIndex(const APackages: TArray<TProjectPackage>; const AName: string): Integer;

{ the packages among APackages that ARequired names, and the ones they require, in the order of APackages }
function RequiredPackages(const APackages: TArray<TProjectPackage>; const ARequired: array of string): TArray<TProjectPackage>;

{ the list as a build of one of them reads it (AFileName, JSON): AOutput the folder the .fpl go to }
procedure SaveProjectPackages(const AFileName, AOutput: string; const APackages: TArray<TProjectPackage>);
{ nil when it is not there, or is none }
function LoadProjectPackages(const AFileName: string; out AOutput: string): TArray<TProjectPackage>;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections, LumiProjectFile;
{$ENDREGION}

const
  { above the design-time packages of the platform (180000000 up); a package of an application may be large }
  FirstImageBase = $200000000;
  ImageStep = $4000000;

function PackageClauseIn(const AText, AClause: string): TStringArray;
begin
  Result := nil;
  var Text := AText;
  var Clean := autofree TStringBuilder.Create(Length(Text));
  var I := 1;
  while I <= Length(Text) do
  begin
    if Text[I] = '{' then
    begin
      while (I <= Length(Text)) and (Text[I] <> '}') do
        Inc(I);
      Clean.Append(' ');
    end
    else if (Text[I] = '(') and (I < Length(Text)) and (Text[I + 1] = '*') then
    begin
      Inc(I, 2);
      while (I < Length(Text)) and not ((Text[I] = '*') and (Text[I + 1] = ')')) do
        Inc(I);
      Inc(I);
      Clean.Append(' ');
    end
    else if (Text[I] = '/') and (I < Length(Text)) and (Text[I + 1] = '/') then
    begin
      while (I <= Length(Text)) and not CharInSet(Text[I], [#10, #13]) do
        Inc(I);
      Clean.Append(' ');
      Continue;
    end
    else if Text[I] = #39 then
    begin
      Inc(I);
      while (I <= Length(Text)) and (Text[I] <> #39) do
        Inc(I);
      Clean.Append(' ');
    end
    else
      Clean.Append(Text[I]);
    Inc(I);
  end;

  var Words := Clean.ToString.Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
  var Start := -1;
  for var K := 0 to High(Words) do
    if SameText(Words[K], AClause) then
    begin
      Start := K + 1;
      Break;
    end;
  if Start < 0 then
    Exit;
  var Clause := string.Join(' ', Words, Start, Length(Words) - Start);
  var Stop := Clause.IndexOf(';');
  if Stop >= 0 then
    Clause := Clause.Substring(0, Stop);
  for var Item in Clause.Split([','], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Parts := Trim(Item).Split([' '], TStringSplitOptions.ExcludeEmpty);
    if Length(Parts) > 0 then
      Result := Result + [Parts[0]];
  end;
end;

function PackageClause(const ADpk, AClause: string): TStringArray;
begin
  var Source := autofree TStringList.Create;
  Source.LoadFromFile(ADpk);
  Result := PackageClauseIn(PackageTextFor(PackageTarget, Source.Text, ExtractFilePath(ADpk)), AClause);
end;

function PackageUnits(const ADpk: string): TStringArray;
begin
  Result := PackageClause(ADpk, 'contains');
end;

function PackageRequires(const ADpk: string): TStringArray;
begin
  Result := PackageClause(ADpk, 'requires');
  { platform.cfg reads the two names so for Linux: one source for both }
  if PackageTarget = btLinux64 then
    for var I := 0 to High(Result) do
      if SameText(Result[I], 'rtlwin') then
        Result[I] := 'rtllinux'
      else if SameText(Result[I], 'rtlwinx') then
        Result[I] := 'rtllinuxx';
end;

type
  { a unit in a uses or contains clause; FileName: the file of "X in 'below\X.pas'", full, '' none or not there }
  TUsedName = record
    Name, FileName: string;
  end;

{ the units the source AFile uses, a package's contained ones too, up to the end of the implementation's uses }
function UsedNames(const AFile: string): TArray<TUsedName>;
begin
  Result := nil;
  var Source := autofree TStringList.Create;
  Source.LoadFromFile(AFile);
  var Text := Source.Text;
  var Count := Length(Text);
  var Folder := ExtractFilePath(ExpandFileName(AFile));
  { inside "uses" or "contains", up to its ';' }
  var InClause := False;
  var InImplementation := False;
  var Word := '';
  var I := 1;
  while I <= Count do
  begin
    var Letter := Text[I];
    if CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Letter > #127) then
    begin
      var Start := I;
      while (I <= Count) and (CharInSet(Text[I], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Text[I] > #127)) do
        Inc(I);
      Word := Copy(Text, Start, I - Start);
      if InClause then
      begin
        if not SameText(Word, 'in') then
        begin
          var Used := Default(TUsedName);
          Used.Name := Word;
          Result := Result + [Used];
        end;
      end
      else if SameText(Word, 'uses') or SameText(Word, 'contains') then
        InClause := True
      else if InImplementation then
        Exit
      else
        InImplementation := SameText(Word, 'implementation');
      Continue;
    end;
    var Next := if I < Count then Text[I + 1] else #0;
    if Letter = '{' then
      while (I <= Count) and (Text[I] <> '}') do
        Inc(I)
    else if (Letter = '(') and (Next = '*') then
    begin
      Inc(I, 2);
      while (I < Count) and not ((Text[I] = '*') and (Text[I + 1] = ')')) do
        Inc(I);
      Inc(I);
    end
    else if (Letter = '/') and (Next = '/') then
      while (I <= Count) and not CharInSet(Text[I], [#10, #13]) do
        Inc(I)
    else if Letter = #39 then
    begin
      var Start := I + 1;
      Inc(I);
      while (I <= Count) and (Text[I] <> #39) do
        Inc(I);
      if InClause and SameText(Word, 'in') and (Result <> nil) then
      begin
        var Named := Copy(Text, Start, I - Start).Replace('/', '\');
        if ExtractFileDrive(Named) = '' then
          Named := Folder + Named;
        Named := ExpandFileName(Named);
        if FileExists(Named) then
          Result[High(Result)].FileName := Named;
      end;
      Word := '';
    end
    else if Letter > ' ' then
    begin
      if Letter = ';' then
      begin
        { the implementation has one uses clause, and it comes first }
        if InClause and InImplementation then
          Exit;
        InClause := False;
      end;
      Word := '';
    end;
    Inc(I);
  end;
end;

function NamedUnitFiles(const AMain: string; const AFolders: TArray<string>): TArray<string>;
begin
  Result := nil;
  if not FileExists(AMain) then
    Exit;
  var Sources: TArray<string> := [ExpandFileName(AMain)];
  { the units named without a file and not found yet, and every name and file seen }
  var Plain := autofree TStringList.Create;
  var Seen := autofree TDictionary<string, Boolean>.Create;
  Seen.Add(LowerCase(Sources[0]), True);
  var Folders: TArray<string> := [ExtractFilePath(Sources[0])] + AFolders;
  var Next := 0;
  while Next < Length(Sources) do
  begin
    for var Used in UsedNames(Sources[Next]) do
      if Used.FileName = '' then
      begin
        if Seen.TryAdd('unit ' + LowerCase(Used.Name), True) then
          Plain.Add(Used.Name);
      end
      else if Seen.TryAdd(LowerCase(Used.FileName), True) then
      begin
        Result := Result + [Used.FileName];
        Sources := Sources + [Used.FileName];
      end;
    Inc(Next);
    if Next < Length(Sources) then
      Continue;

    { the ones of the search path: they name files of their own }
    for var Named in Result do
      if Seen.TryAdd('folder ' + LowerCase(ExtractFilePath(Named)), True) then
        Folders := Folders + [ExtractFilePath(Named)];
    for var I := Plain.Count - 1 downto 0 do
      for var Folder in Folders do
      begin
        var FileName := ExpandFileName(IncludeTrailingPathDelimiter(Folder) + Plain[I] + '.pas');
        if not FileExists(FileName) then
          Continue;
        if Seen.TryAdd(LowerCase(FileName), True) then
          Sources := Sources + [FileName];
        Plain.Delete(I);
        Break;
      end;
  end;
end;

function PathOfProject(const APath, AProjectDir, APlatformDir: string): string;
begin
  var Text := APath.Replace('$(LUMI)', ExcludeTrailingPathDelimiter(APlatformDir), [rfIgnoreCase]);
  var IsRooted := ((Length(Text) > 1) and (Text[2] = ':')) or Text.StartsWith('\\') or Text.StartsWith('/');
  Result := ExpandFileName(if IsRooted then Text else IncludeTrailingPathDelimiter(AProjectDir) + Text);
end;

function ListOf(AProject: TJsonObject; const AKey: string): TArray<string>;
begin
  Result := nil;
  if Assigned(AProject) and (AProject.Types[AKey] = jdtArray) then
    for var I := 0 to AProject.A[AKey].Count - 1 do
      Result := Result + [AProject.A[AKey].S[I]];
end;

function HasProjectPackages(AProject: TJsonObject): Boolean;
begin
  Result := (Length(ListOf(AProject, LinkedPackagesKey)) > 0) or (Length(ListOf(AProject, LoadedPackagesKey)) > 0);
end;

{ the project file of a folder; nil when it is not there or is no JSON object }
function ReadProjectOf(const AFolder: string): TJsonObject;
begin
  var ProjectFile := ProjectFileOf(AFolder);
  if ProjectFile = '' then
    Exit(nil);
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(ProjectFile, TEncoding.UTF8);
  Result := ParseJsonObject(Lines.Text);
end;

function PackageIndex(const APackages: TArray<TProjectPackage>; const AName: string): Integer;
begin
  for var I := 0 to High(APackages) do
    if SameText(APackages[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

function RequiredPackages(const APackages: TArray<TProjectPackage>; const ARequired: array of string): TArray<TProjectPackage>;
begin
  var Wanted: TArray<Boolean>;
  SetLength(Wanted, Length(APackages));
  for var Name in ARequired do
    if PackageIndex(APackages, Name) >= 0 then
      Wanted[PackageIndex(APackages, Name)] := True;
  { from the last: a package is after the ones it requires }
  for var I := High(APackages) downto 0 do
    if Wanted[I] then
      for var Name in APackages[I].Required do
        if PackageIndex(APackages, Name) >= 0 then
          Wanted[PackageIndex(APackages, Name)] := True;
  Result := nil;
  for var I := 0 to High(APackages) do
    if Wanted[I] then
      Result := Result + [APackages[I]];
end;

function IsIn(const AName: string; const ANames: TArray<string>): Boolean;
begin
  for var Name in ANames do
    if SameText(Name, AName) then
      Exit(True);
  Result := False;
end;

function ReadProjectPackages(const AProjectDir: string; AProject: TJsonObject; const APlatformDir: string;
  out AProblems: TArray<TPackageProblem>): TArray<TProjectPackage>;
begin
  var Found: TArray<TProjectPackage> := nil;
  var Problems: TArray<TPackageProblem> := nil;
  var Complain := procedure(const AFileName, AText: string)
    begin
      var Problem: TPackageProblem;
      Problem.FileName := AFileName;
      Problem.Text := AText;
      Problems := Problems + [Problem];
    end;

  { the packages a project file names, then the ones theirs name: in the order they are named }
  var Take := procedure(AOwner: TJsonObject; const AOwnerDir: string; const AKey: string; ALinked: Boolean)
    begin
      for var Path in ListOf(AOwner, AKey) do
      begin
        var OwnerFile := ProjectFileFor(AOwnerDir);
        var Folder := PathOfProject(Path, AOwnerDir, APlatformDir);
        if IsProjectFileName(Folder) then
          Folder := ExtractFilePath(Folder);
        Folder := IncludeTrailingPathDelimiter(Folder);
        var Files := ProjectFilesIn(Folder);
        if Length(Files) <> 1 then
        begin
          Complain(OwnerFile, Format('"%s": %s in %s', [AKey, if Length(Files) = 0 then 'there is no project file (*' +
            ProjectFileExtension + ')' else 'there is more than one project file', Folder]));
          Continue;
        end;
        var PackageProject := autofree ReadProjectOf(Folder);
        var Main := if Assigned(PackageProject) and (PackageProject.Types['main'] = jdtString) then
          PackageProject.S['main'] else '';
        if not IsPackageFileName(Main) or not FileExists(Folder + Main) then
        begin
          Complain(OwnerFile, Format('"%s": the project in %s has no package (%s) as its "main"', [AKey, Folder,
            PackageFileExtension]));
          Continue;
        end;

        var Package := Default(TProjectPackage);
        Package.Folder := Folder;
        Package.Source := ExpandFileName(Folder + Main);
        Package.Name := ChangeFileExt(ExtractFileName(Package.Source), '');
        Package.Linked := ALinked;
        Package.Required := PackageRequires(Package.Source);
        Package.ImageBase := if PackageProject.Types['imageBase'] = jdtString then
          Trim(PackageProject.S['imageBase']).Replace('$', '').Replace('0x', '', [rfIgnoreCase]) else '';
        Package.Folders := [Folder];
        for var UnitPath in ListOf(PackageProject, 'paths') do
        begin
          var UnitFolder := IncludeTrailingPathDelimiter(PathOfProject(UnitPath, Folder, APlatformDir));
          if not SameText(UnitFolder, Folder) then
            Package.Folders := Package.Folders + [UnitFolder];
        end;
        var Index := PackageIndex(Found, Package.Name);
        if Index < 0 then
          Found := Found + [Package]
        else if not SameText(Found[Index].Source, Package.Source) then
          Complain(OwnerFile, Format('"%s": two packages are called %s: %s and %s', [AKey, Package.Name,
            Found[Index].Source, Package.Source]))
        else
          Found[Index].Linked := Found[Index].Linked or ALinked;
      end;
    end;
  Take(AProject, AProjectDir, LinkedPackagesKey, True);
  Take(AProject, AProjectDir, LoadedPackagesKey, False);
  { what is linked is the application's to say: the ones a package brings along are linked when a linked one requires them }
  var At := 0;
  while At < Length(Found) do
  begin
    var PackageProject := autofree ReadProjectOf(Found[At].Folder);
    Take(PackageProject, Found[At].Folder, LinkedPackagesKey, False);
    Take(PackageProject, Found[At].Folder, LoadedPackagesKey, False);
    Inc(At);
  end;
  { the project itself, when it is a package one of them names }
  var Own := if Assigned(AProject) and (AProject.Types['main'] = jdtString) then AProject.S['main'] else '';
  if IsPackageFileName(Own) then
  begin
    var Index := PackageIndex(Found, ChangeFileExt(ExtractFileName(Own), ''));
    if Index >= 0 then
      Complain(ProjectFileFor(AProjectDir), Format('the package %s is among the packages it is built with',
        [Found[Index].Name]));
  end;

  { a place in memory for each, by its place in the list: another order of requires moves none }
  for var I := 0 to High(Found) do
    if Found[I].ImageBase = '' then
      Found[I].ImageBase := IntToHex(Int64(FirstImageBase) + Int64(I) * ImageStep, 9);

  { each after the ones it requires }
  Result := nil;
  while (Length(Result) < Length(Found)) and (Length(Problems) = 0) do
  begin
    var Before := Length(Result);
    for var Package in Found do
    begin
      if PackageIndex(Result, Package.Name) >= 0 then
        Continue;
      var IsReady := True;
      for var Name in Package.Required do
        if (PackageIndex(Found, Name) >= 0) and (PackageIndex(Result, Name) < 0) then
          IsReady := False;
      if IsReady then
        Result := Result + [Package];
    end;
    if Length(Result) = Before then
    begin
      { along the requires of one that is left: the first met twice is in the circle }
      var Path: TArray<string> := nil;
      var Next := '';
      for var Package in Found do
        if (Next = '') and (PackageIndex(Result, Package.Name) < 0) then
          Next := Package.Name;
      while not IsIn(Next, Path) do
      begin
        Path := Path + [Next];
        for var Name in Found[PackageIndex(Found, Next)].Required do
          if (PackageIndex(Found, Name) >= 0) and (PackageIndex(Result, Name) < 0) then
          begin
            Next := Name;
            Break;
          end;
      end;
      var Circle := '';
      for var Name in Path do
        if (Circle <> '') or SameText(Name, Next) then
          Circle := Circle + Name + ' requires ';
      Complain(Found[PackageIndex(Found, Next)].Source, 'the packages require each other in a circle: ' + Circle + Next);
    end;
  end;

  { linked with a linked one: what it requires }
  for var I := High(Result) downto 0 do
    if Result[I].Linked then
      for var Name in Result[I].Required do
        if PackageIndex(Result, Name) >= 0 then
          Result[PackageIndex(Result, Name)].Linked := True;
  AProblems := Problems;
end;

procedure SaveProjectPackages(const AFileName, AOutput: string; const APackages: TArray<TProjectPackage>);
begin
  var Root := autofree TJsonObject.Create;
  Root.S['output'] := AOutput;
  var List := Root.A['packages'];
  for var Package in APackages do
  begin
    var Item := JsonObjectOf(['name', Package.Name, 'folder', Package.Folder, 'source', Package.Source,
      'linked', Package.Linked, 'imageBase', Package.ImageBase]);
    for var Name in Package.Required do
      Item.A['requires'].Add(Name);
    for var Folder in Package.Folders do
      Item.A['folders'].Add(Folder);
    List.Add(Item);
  end;
  ForceDirectories(ExtractFilePath(AFileName));
  var Lines := autofree TStringList.Create;
  Lines.Text := Root.ToJSON(False);
  Lines.WriteBOM := False;
  Lines.SaveToFile(AFileName, TEncoding.UTF8);
end;

function LoadProjectPackages(const AFileName: string; out AOutput: string): TArray<TProjectPackage>;
begin
  Result := nil;
  AOutput := '';
  if not FileExists(AFileName) then
    Exit;
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(AFileName, TEncoding.UTF8);
  var Root := autofree ParseJsonObject(Lines.Text);
  if Root = nil then
    Exit;
  AOutput := Root.S['output'];
  var List := Root.A['packages'];
  for var I := 0 to List.Count - 1 do
  begin
    var Item := List.O[I];
    var Package := Default(TProjectPackage);
    Package.Name := Item.S['name'];
    Package.Folder := Item.S['folder'];
    Package.Source := Item.S['source'];
    Package.Linked := Item.B['linked'];
    Package.ImageBase := Item.S['imageBase'];
    Package.Required := ListOf(Item, 'requires');
    Package.Folders := ListOf(Item, 'folders');
    Result := Result + [Package];
  end;
end;

end.
