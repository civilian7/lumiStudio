unit LumiMigrateExtension;

{ lumi migrate by itself converts what comes with Delphi. A unit that is compiled into lumi beside it (the define
  LUMI_MIGRATE_EXTENSION, MigrateExtensionUnit) may do more: it derives TMigrateExtension and registers one object.
  Without one every question here has the answer of a project that uses Delphi's own components and its own units. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections, System.Json, LumiDfm, LumiAdapters, LumiMigrate, LumiMigrateUnit;
{$ENDREGION}

type
  { a unit from outside of the project that comes along with it }
  TMigrateUnit = class
  public
    Name, Source, Target: string;
    { the units it uses, in its interface and in its implementation }
    NeededBy, NeededInside: TArray<string>;
  end;

  TToolRunner = reference to function(const AExe: string; const AArguments: TArray<string>; const AFolder: string; out AOutput: string): Integer;
  TTextWriter = reference to procedure(const AFile, AText: string);
  TJsonReader = reference to function(const AFile: string): TJsonObject;
  TRulesReader = reference to function: TJsonObject;
  TTextTeller = reference to procedure(const AText: string);
  TFolderLister = reference to function: TArray<string>;

  { what lumi has for an extension }
  TMigrateTools = record
    Compiler, LibDir, PlatformDir: string;
    Run: TToolRunner;
    Write: TTextWriter;
    Read: TJsonReader;
    { the table, with the extension's rules }
    Rules: TRulesReader;
    Say: TTextTeller;
    { the unit of the platform's, or of those put into the project, that declares a type }
    UnitOf: TUnitOfType;
    { the compiler's options for the units put into the project }
    OwnUnitsPath: TFolderLister;
  end;

  TMigrateExtension = class
  public
    Tools: TMigrateTools;
    { the units that come along; nil: none }
    Units: TList<TMigrateUnit>;
    { its options, as the usage shows them }
    function Usage: string; virtual;
    function TakeOption(const AArgument: string): Boolean; virtual;
    { AArgument asks for something else than a converted project, and it is done; what it reports }
    function RunInstead(const ASource: string; out AReport: TJsonObject): Boolean; virtual;
    { a file of the converter's data; '': not one of its own }
    function DataFile(const AName: string): string; virtual;
    { its rules over the table's; then those of the project's }
    procedure AddRules(ARules: TJsonObject); virtual;
    procedure AddProjectRules(ARules: TJsonObject); virtual;
    { the project's rules say what becomes of the class }
    function IsDecided(const AClass: string): Boolean; virtual;
    { units outside of the project that its classes may come from, and those of them that are used }
    procedure FindUnits(AUnits: TStrings); virtual;
    function UnitsInUse(AUnits, APrograms, AOutside: TStrings): TStringList; virtual;
    { the classes of components nobody has an answer for }
    procedure AnswerUnknown(AComponents: TObjectDictionary<string, TComponentCount>; AResolver: TMigrateRules; AProjectClasses: TStrings;
      AOutsideCount: Integer; const AIsFree: TFunc<string, Boolean>); virtual;
    { Units, before they are converted with the project's }
    procedure Bring(const ATarget: string; AInUse: TStrings; AResolver: TMigrateRules; ADeclared: TDictionary<string, string>); virtual;
    { Units are written: what is left to do with them }
    procedure Finish(ANotes: TList<TMigrateNote>); virtual;
    { it is not the unit's own code any more }
    function IsReplaced(AUnit: TMigrateUnit): Boolean; virtual;
    { the project's packages are written, with what they are built on; AHomes: the platform's package by the unit }
    function MakePackages(const ASource, ATarget: string; APackages, APrograms, AProjects: TStrings;
      APlaces, AHomes: TDictionary<string, string>; ANotes: TList<TMigrateNote>; out ACount: Integer): Boolean; virtual;
  end;

var
  { nil: lumi migrate as it is }
  MigrateExtension: TMigrateExtension;
  { the code page of texts that are not Unicode }
  MigrateCodePage: Integer;

procedure FindDelphiFiles(const AFolder, AExtension: string; AFiles: TStringList);
function ProgramPlace(const ASource, ATarget, AProgram: string; APrograms: TStrings; out AIsApart: Boolean): string;
function NewFolder(const AName: string): string;

implementation

function TMigrateExtension.Usage: string;
begin
  Result := '';
end;

function TMigrateExtension.TakeOption(const AArgument: string): Boolean;
begin
  Result := False;
end;

function TMigrateExtension.RunInstead(const ASource: string; out AReport: TJsonObject): Boolean;
begin
  AReport := nil;
  Result := False;
end;

function TMigrateExtension.DataFile(const AName: string): string;
begin
  Result := '';
end;

procedure TMigrateExtension.AddRules(ARules: TJsonObject);
begin
end;

procedure TMigrateExtension.AddProjectRules(ARules: TJsonObject);
begin
end;

function TMigrateExtension.IsDecided(const AClass: string): Boolean;
begin
  Result := False;
end;

procedure TMigrateExtension.FindUnits(AUnits: TStrings);
begin
end;

function TMigrateExtension.UnitsInUse(AUnits, APrograms, AOutside: TStrings): TStringList;
begin
  Result := TStringList.Create;
end;

procedure TMigrateExtension.AnswerUnknown(AComponents: TObjectDictionary<string, TComponentCount>; AResolver: TMigrateRules; AProjectClasses: TStrings;
  AOutsideCount: Integer; const AIsFree: TFunc<string, Boolean>);
begin
end;

procedure TMigrateExtension.Bring(const ATarget: string; AInUse: TStrings; AResolver: TMigrateRules; ADeclared: TDictionary<string, string>);
begin
end;

procedure TMigrateExtension.Finish(ANotes: TList<TMigrateNote>);
begin
end;

function TMigrateExtension.IsReplaced(AUnit: TMigrateUnit): Boolean;
begin
  Result := False;
end;

function TMigrateExtension.MakePackages(const ASource, ATarget: string; APackages, APrograms, AProjects: TStrings;
  APlaces, AHomes: TDictionary<string, string>; ANotes: TList<TMigrateNote>; out ACount: Integer): Boolean;
begin
  ACount := 0;
  Result := False;
end;

{ the files of a kind under AFolder; Delphi's own folders, build output and hidden ones are not looked at }
procedure FindDelphiFiles(const AFolder, AExtension: string; AFiles: TStringList);
begin
  var Found: TSearchRec;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + '*', faAnyFile, Found) = 0 then
    try
      repeat
        var Name := IncludeTrailingPathDelimiter(AFolder) + Found.Name;
        if (Found.Attr and faDirectory) <> 0 then
        begin
          if not Found.Name.StartsWith('.') and not Found.Name.StartsWith('__') and not SameText(Found.Name, 'Win32') and
            not SameText(Found.Name, 'Win64') and not SameText(Found.Name, 'out') then
            FindDelphiFiles(Name, AExtension, AFiles);
        end
        else if SameText(ExtractFileExt(Found.Name), AExtension) then
          AFiles.Add(Name);
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
end;

{ where a program goes: the platform has one project in a folder, so that programs that shared one get a folder each }
function ProgramPlace(const ASource, ATarget, AProgram: string; APrograms: TStrings; out AIsApart: Boolean): string;
begin
  var Folder := ExtractFilePath(AProgram);
  var Count := 0;
  for var Other in APrograms do
    if SameText(ExtractFilePath(Other), Folder) then
      Inc(Count);
  AIsApart := Count > 1;
  Result := IncludeTrailingPathDelimiter(ATarget) + ExtractRelativePath(IncludeTrailingPathDelimiter(ASource), Folder);
  if AIsApart then
    Result := Result + ChangeFileExt(ExtractFileName(AProgram), '') + '\';
  Result := Result + ChangeFileExt(ExtractFileName(AProgram), if SameText(ExtractFileExt(AProgram), '.dpk') then '.fpk' else '.fpr');
end;

{ a new or empty folder: what a person changed there is never written over }
function NewFolder(const AName: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(AName));
  if DirectoryExists(Result) and (Length(TDirectory.GetFileSystemEntries(Result)) > 0) then
    raise Exception.Create('not empty: ' + Result);
end;

end.
