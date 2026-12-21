unit System.AppInfo;

{ The application's identity and folders, for every unit of a program: a console tool, a service, the data and
  rtl units below the screen. TApplication (Vcl.Base.Forms) shows the same: Application.Title is TAppInfo.Title,
  Application.Paths is TAppInfo.Paths - one rule for the whole program (2026-12-21; System.Global had a second one,
  portable by default and with "data" both the shipped files and, through TAppPaths, the portable settings).

  TAppPaths, the folders:
    Config     %APPDATA%\Company\App       roaming: settings
    Data       %LOCALAPPDATA%\Company\App  this machine: window positions, the user's data
    Cache      Data\Cache, Logs  Data\Logs
    Machine    %PROGRAMDATA%\Company\App   for every user (administrators)
    Resources  <exe>\data                  what the application ships, read only (themes, highlighters, languages)
  A file named "portable" next to the executable keeps the writable ones in a "userdata" folder beside it (not in
  "data": that is Resources); LUMI_APP_ROOT does the same for any folder (tests). }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TAppPaths = class
  private
    FFolder, FExeDir, FRoot: string;
    FPortable: Boolean;
  public
    { ACompany may be empty: then the folders are just AName }
    constructor Create(const ACompany, AName: string);
    { the folders of another name (TAppInfo when Title or Company changes) }
    procedure Rename(const ACompany, AName: string);
    function Config: string;
    function Data: string;
    function Cache: string;
    function Logs: string;
    function Machine: string;
    function Documents: string;
    function ExeDir: string;
    { the files the application ships beside its executable: <exe>\data }
    function Resources: string;
    { portable (a "portable" file next to the executable) }
    property Portable: Boolean read FPortable;
    { the folder the writable ones are under when portable or LUMI_APP_ROOT is set, else '' }
    property Root: string read FRoot;
  end;

  { The application's identity and folders. Title and Company name the folders; Paths follows them when they
    change (TApplication refuses the change once settings are loaded from those folders). }
  TAppInfo = class sealed
  strict private
    class var
      FCompany: string;
      FPaths: TAppPaths;
      FShuttingDown: Boolean;
      FTitle: string;

    class destructor Destroy;
    class procedure IdentityChanged; static;
    class function GetPaths: TAppPaths; static;
    class function GetTitle: string; static;
    class procedure SetCompany(const AValue: string); static;
    class procedure SetTitle(const AValue: string); static;
  public
    const
      { the string resource with the title the build put in (.lumiproj "title"; Delphi's Project Options >
        Application > Title) }
      TitleResource = 64000;

    { the application's name: set, else the title the build put in, else the executable's name }
    class property Title: string read GetTitle write SetTitle;
    { its publisher; may be empty }
    class property Company: string read FCompany write SetCompany;
    class property Paths: TAppPaths read GetPaths;
    { the application is ending (TApplication sets it when its message loop is over): work queued for the main
      thread is dropped instead of run on what is being freed }
    class property ShuttingDown: Boolean read FShuttingDown write FShuttingDown;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils;
{$ENDREGION}

{$REGION 'TAppPaths'}
constructor TAppPaths.Create(const ACompany, AName: string);
begin
  inherited Create;
  Rename(ACompany, AName);
  FExeDir := ExtractFilePath(ExpandFileName(ParamStr(0)));
  FRoot := GetEnvironmentVariable('LUMI_APP_ROOT');
  if FRoot = '' then
  begin
    FPortable := FileExists(FExeDir + 'portable');
    if FPortable then
      FRoot := FExeDir + 'userdata';
  end;
  if FRoot <> '' then
    FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(FRoot));
end;

procedure TAppPaths.Rename(const ACompany, AName: string);
begin
  FFolder := if ACompany <> '' then TPath.Combine(ACompany, AName) else AName;
end;

function TAppPaths.Config: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'config') else TPath.Combine(TPath.GetHomePath, FFolder);
end;

function TAppPaths.Data: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'data') else TPath.Combine(TPath.GetCachePath, FFolder);
end;

function TAppPaths.Cache: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'cache') else TPath.Combine(Data, 'Cache');
end;

function TAppPaths.Logs: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'logs') else TPath.Combine(Data, 'Logs');
end;

function TAppPaths.Machine: string;
begin
  Result := if FRoot <> '' then TPath.Combine(FRoot, 'machine') else TPath.Combine(TPath.GetPublicPath, FFolder);
end;

function TAppPaths.Documents: string;
begin
  Result := TPath.GetDocumentsPath;
end;

function TAppPaths.ExeDir: string;
begin
  Result := ExcludeTrailingPathDelimiter(FExeDir);
end;

function TAppPaths.Resources: string;
begin
  Result := TPath.Combine(ExeDir, 'data');
end;
{$ENDREGION}

{$REGION 'TAppInfo'}
class destructor TAppInfo.Destroy;
begin
  FreeAndNil(FPaths);
end;

class procedure TAppInfo.IdentityChanged;
begin
  if Assigned(FPaths) then
    FPaths.Rename(FCompany, Title);
end;

class function TAppInfo.GetPaths: TAppPaths;
begin
  if not Assigned(FPaths) then
    FPaths := TAppPaths.Create(FCompany, Title);
  Result := FPaths;
end;

class function TAppInfo.GetTitle: string;
begin
  if FTitle = '' then
    FTitle := LoadStr(TitleResource);
  if FTitle = '' then
    FTitle := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  Result := FTitle;
end;

class procedure TAppInfo.SetCompany(const AValue: string);
begin
  FCompany := AValue;
  IdentityChanged;
end;

class procedure TAppInfo.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  IdentityChanged;
end;
{$ENDREGION}

end.
