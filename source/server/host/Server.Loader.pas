unit Server.Loader;

{ Loads the packages of the services. Loading one runs its units' initialization, and the loader of Windows takes a
  package built for another version of the platform without a word - its calls then land in the wrong place. So a
  package is looked at first, as a file: where it is, its stamp, the packages it was built against, the units in it. }

interface

{$REGION 'uses'}
uses
  Server.Config;
{$ENDREGION}

{ the packages AConfig names, from AFolder; what is wrong with one goes to AErrors and it is not loaded. Packages are
  never unloaded: a changed service is a restart }
procedure LoadServicePackages(AConfig: TServerConfig; const AFolder: string; var AErrors: TArray<string>);

{ one package, wherever it is; the shared ones it requires are beside it or in AServicesFolder. '' or what is wrong }
function LoadPackageFile(const AFileName, AServicesFolder: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  LumiAbi,
  LumiPe,
  Server.Contract;
{$ENDREGION}

const
  PackageExtension = '.fpl';
  { what lumiserver itself runs on: with what that requires, the packages in the process }
  ServerPackage = 'server';

type
  TPackageLoader = class
  strict private
    FBaseFolder: string;
    { where the packages are looked for, in this order }
    FFolders: TArray<string>;
    { unit=package, of all that is in the process }
    FUnits: TStringList;
    { the packages of the platform whose units are in FUnits }
    FBasePackages: TStringList;
    FLoaded: TStringList;
    { the platform's package APackage and those it requires: their units are known from here on }
    procedure AddBase(const APackage: string);
    { '' when it may be loaded }
    function FindFault(const AFileName: string): string;
    { the package file AFile of the folders; '' when it is in none }
    function FindFile(const AFile: string): string;
    function FindUnitFault(const AFileName: string): string;
  public
    constructor Create(const AFolders: array of string);
    destructor Destroy; override;
    { with the packages of the services folder it requires; '' or what is wrong }
    function Load(const AFile: string): string;
  end;

constructor TPackageLoader.Create(const AFolders: array of string);
begin
  inherited Create;
  for var Folder in AFolders do
    FFolders := FFolders + [IncludeTrailingPathDelimiter(Folder)];
  FBaseFolder := ExtractFilePath(ParamStr(0));
  FUnits := TStringList.Create;
  FBasePackages := TStringList.Create;
  FLoaded := TStringList.Create;
  AddBase(ServerPackage);
end;

destructor TPackageLoader.Destroy;
begin
  FUnits.Free;
  FBasePackages.Free;
  FLoaded.Free;
  inherited Destroy;
end;

procedure TPackageLoader.AddBase(const APackage: string);
begin
  if FBasePackages.IndexOf(LowerCase(APackage)) >= 0 then
    Exit;
  FBasePackages.Add(LowerCase(APackage));

  var FileName := FBaseFolder + APackage + PackageExtension;
  var Names := autofree PackageUnitNames(FileName);
  for var Name in Names do
    FUnits.Values[Name] := APackage;
  var Abi: TPackageAbi;
  if ReadPackageAbi(FileName, Abi) then
    for var Required in Abi.Names do
      AddBase(Required);
end;

{ a unit in two packages is two units: two sets of variables, classes that are not each other's }
function TPackageLoader.FindUnitFault(const AFileName: string): string;
begin
  Result := '';
  var Package := ChangeFileExt(ExtractFileName(AFileName), '');
  var Names := autofree PackageUnitNames(AFileName);
  for var Name in Names do
  begin
    var Owner := FUnits.Values[Name];
    if Owner <> '' then
      Exit(Format('it holds the unit %s, which is in %s: require that package', [Name, Owner]));
  end;
  for var Name in Names do
    FUnits.Values[Name] := Package;
end;

function TPackageLoader.FindFile(const AFile: string): string;
begin
  Result := '';
  for var Folder in FFolders do
    if FileExists(Folder + AFile) then
      Exit(Folder + AFile);
end;

function TPackageLoader.FindFault(const AFileName: string): string;
begin
  var Abi: TPackageAbi;
  if not ReadPackageAbi(AFileName, Abi) or (Abi.Own = '') or (Length(Abi.Names) = 0) then
    Exit('it has no stamp of what it was built against: build it with lumi build');

  { a required package without a stamp would pass the comparison }
  for var Required in Abi.Names do
  begin
    var RequiredFile := FBaseFolder + Required + PackageExtension;
    if not FileExists(RequiredFile) then
      RequiredFile := FindFile(Required + PackageExtension);
    var RequiredAbi: TPackageAbi;
    if FileExists(RequiredFile) and not ReadPackageAbi(RequiredFile, RequiredAbi) then
      Exit(Format('%s, which it requires, has no stamp', [Required]));
  end;

  var Mismatched := MismatchedPackages(AFileName, [FBaseFolder] + FFolders);
  if Mismatched <> '' then
    Exit('it was built against another version of ' + Mismatched + ': build it again');
  Result := '';
end;

function TPackageLoader.Load(const AFile: string): string;
begin
  { only a name: a path would lead out of the folder only an administrator writes to }
  if (AFile <> ExtractFileName(AFile)) or AFile.Contains('/') or AFile.Contains(':') or
    not SameText(ExtractFileExt(AFile), PackageExtension) then
    Exit('must be the name of a ' + PackageExtension + ' file in the services folder, without a path');
  if FLoaded.IndexOf(LowerCase(AFile)) >= 0 then
    Exit('');

  var FileName := FindFile(AFile);
  if FileName = '' then
    Exit('is not in ' + string.Join(' or ', FFolders));
  Result := FindFault(FileName);
  if Result <> '' then
    Exit;

  { what it requires: the platform's are beside this program; a shared one of the services folder goes first }
  FLoaded.Add(LowerCase(AFile));
  var Abi: TPackageAbi;
  ReadPackageAbi(FileName, Abi);
  for var Required in Abi.Names do
    if FileExists(FBaseFolder + Required + PackageExtension) then
      AddBase(Required)
    else
    begin
      Result := Load(Required + PackageExtension);
      if Result <> '' then
        Exit(Required + ': ' + Result);
    end;

  Result := FindUnitFault(FileName);
  if Result <> '' then
    Exit;

  SetRegisteringPackage(AFile);
  try
    try
      LoadPackage(FileName);
    except
      on E: Exception do
        Result := E.Message;
    end;
  finally
    SetRegisteringPackage('');
  end;
end;

procedure LoadServicePackages(AConfig: TServerConfig; const AFolder: string; var AErrors: TArray<string>);
begin
  var Loader := autofree TPackageLoader.Create([AFolder]);
  for var Service in AConfig.ServiceNames do
  begin
    var Package := AConfig.ServicePackage(Service);
    if Package = '' then
      Continue;
    var Fault := Loader.Load(Package);
    if Fault <> '' then
      AErrors := AErrors + [Format('services.%s: %s: %s', [Service, Package, Fault])];
  end;
end;

function LoadPackageFile(const AFileName, AServicesFolder: string): string;
begin
  var FullName := ExpandFileName(AFileName);
  var Loader := autofree TPackageLoader.Create([ExtractFilePath(FullName), AServicesFolder]);
  Result := Loader.Load(ExtractFileName(FullName));
end;

end.
