/// <summary>
///   Finds out the ODBC drivers installed on this PC and gets and installs missing ones with winget.
/// </summary>
/// <remarks>
///   An SQL Server or ODBC connection that does not specify a driver uses the newest installed one (ODBC Driver 18
///   → 17 → Windows's old "SQL Server"). The old driver does not know types after SQL Server 2005, so date, time
///   and datetime2 columns come as text. On a PC without a new driver, an app can find out with
///   <c>TOdbcDrivers.HasModernSqlServerDriver</c> and install with <c>InstallSqlServerDriver</c> — the library
///   does not install by itself.
/// </remarks>
unit Data.Sql.Odbc.Drivers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

const
  /// <summary>Driver name and winget package of Microsoft ODBC Driver 18 for SQL Server.</summary>
  ODBC_SQLSERVER_18 = 'ODBC Driver 18 for SQL Server';
  ODBC_SQLSERVER_17 = 'ODBC Driver 17 for SQL Server';
  ODBC_SQLSERVER_OLD = 'SQL Server';
  WINGET_SQLSERVER_DRIVER = 'Microsoft.msodbcsql.18';

  /// <summary>winget package of the PostgreSQL ODBC driver (psqlODBC).</summary>
  WINGET_POSTGRESQL_DRIVER = 'PostgreSQL.psqlODBC';

  /// <summary>Default time to wait for installation (ms).</summary>
  ODBC_INSTALL_TIMEOUT = 10 * 60 * 1000;

type
  /// <summary>Querying and installing the installed ODBC drivers.</summary>
  TOdbcDrivers = class
  public
    /// <summary>Names of the 64-bit ODBC drivers installed on this PC.</summary>
    class function Installed: TArray<string>; static;

    /// <summary>Whether the driver of that name is installed (case-insensitive).</summary>
    class function IsInstalled(const ADriverName: string): Boolean; static;

    /// <summary>Driver name an SQL Server connection without a specified driver uses. Empty text if there is
/// none.</summary>
    class function SqlServerDriver: string; static;

    /// <summary>Whether an SQL Server driver that knows date, time and datetime2 (18 or 17) is installed.</summary>
    class function HasModernSqlServerDriver: Boolean; static;

    /// <summary>Whether winget can be used (usually present since Windows 10 1809).</summary>
    class function WingetAvailable: Boolean; static;

    /// <summary>Quietly installs one winget package and waits until it finishes.</summary>
    /// <param name="APackageId">winget package ID (e.g. <c>WINGET_SQLSERVER_DRIVER</c>)</param>
    /// <param name="AMessage">Reason on failure (the end of the winget output)</param>
    /// <param name="ATimeoutMs">Time to wait</param>
    /// <returns>True if installed or already present</returns>
    /// <remarks>
    ///   Warning: treats this as agreeing to the package's terms of use (<c>--accept-package-agreements</c>) — ask
    ///     the user first and then call. If administrator rights are needed, Windows shows an approval window.
    ///   Warning: the calling thread stops until it finishes. In an app with a screen, call it from a worker
    ///     thread.
    /// </remarks>
    class function Install(const APackageId: string; out AMessage: string;
      ATimeoutMs: Cardinal = ODBC_INSTALL_TIMEOUT): Boolean; static;

    /// <summary>Installs Microsoft ODBC Driver 18 for SQL Server (the warnings of <c>Install</c> apply as
/// is).</summary>
    class function InstallSqlServerDriver(out AMessage: string;
      ATimeoutMs: Cardinal = ODBC_INSTALL_TIMEOUT): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  System.Process,
  System.Win.Registry,
  Winapi.Windows;
  {$ELSE}
  System.SysConst;
  {$ENDIF}
{$ENDREGION}

{$IFDEF MSWINDOWS}

const
  DRIVERS_KEY = 'SOFTWARE\ODBC\ODBCINST.INI\ODBC Drivers';
  // winget: 이미 깔려 있고 올릴 것도 없음(APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE)
  WINGET_NOTHING_TO_DO = Integer($8A15002B);
  MESSAGE_TAIL_CHARS = 600;

function WingetPath: string;
begin
  // 실행 별칭이라 PATH 에 없는 서비스 계정에서도 이 자리에 있다
  Result := GetEnvironmentVariable('LOCALAPPDATA') + '\Microsoft\WindowsApps\winget.exe';

  if not FileExists(Result) then
  begin
    Result := 'winget.exe';
  end;
end;

class function TOdbcDrivers.Installed: TArray<string>;
begin
  Result := nil;

  var LRegistry := TRegistry.Create(KEY_READ or KEY_WOW64_64KEY);
  var LNames := TStringList.Create;
  try
    LRegistry.RootKey := HKEY_LOCAL_MACHINE;

    if LRegistry.OpenKeyReadOnly(DRIVERS_KEY) then
    begin
      LRegistry.GetValueNames(LNames);
      Result := LNames.ToStringArray;
    end;
  finally
    LNames.Free;
    LRegistry.Free;
  end;
end;

{$ELSE}

{ 리눅스의 드라이버 목록(odbcinst.ini)은 아직 읽지 않는다. 빈 목록으로 답하면 "깔린 것이 없다"로 읽히므로 예외를 낸다. }
class function TOdbcDrivers.Installed: TArray<string>;
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TOdbcDrivers.Installed']);
end;

{$ENDIF}

class function TOdbcDrivers.IsInstalled(const ADriverName: string): Boolean;
begin
  for var LName in Installed do
  begin
    if SameText(LName, ADriverName) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

class function TOdbcDrivers.SqlServerDriver: string;
const
  // 주의: lumiodbc 의 BuildOdbcConnStr 가 고르는 순서와 같아야 한다
  PREFERENCE: array[0..2] of string = (ODBC_SQLSERVER_18, ODBC_SQLSERVER_17, ODBC_SQLSERVER_OLD);
begin
  var LInstalled := Installed;

  for var LWanted in PREFERENCE do
  begin
    for var LName in LInstalled do
    begin
      if SameText(LName, LWanted) then
      begin
        Exit(LWanted);
      end;
    end;
  end;

  Result := '';
end;

class function TOdbcDrivers.HasModernSqlServerDriver: Boolean;
begin
  Result := IsInstalled(ODBC_SQLSERVER_18) or IsInstalled(ODBC_SQLSERVER_17);
end;

{$IFDEF MSWINDOWS}
class function TOdbcDrivers.WingetAvailable: Boolean;
begin
  var LOptions := TProcOptions.Create;
  LOptions.TimeoutMs := 15000;

  var LRun := TProcess.Exec(WingetPath, ['--version'], LOptions);
  Result := (not LRun.SpawnFailed) and (LRun.ExitCode = 0);
end;

class function TOdbcDrivers.Install(const APackageId: string; out AMessage: string; ATimeoutMs: Cardinal): Boolean;
begin
  AMessage := '';

  var LOptions := TProcOptions.Create;
  LOptions.TimeoutMs := ATimeoutMs;
  // 설치 도중에 앱이 끝나도 설치는 마저 끝나야 한다(반쯤 깔린 드라이버가 남지 않게)
  LOptions.KillOnParentExit := False;

  var LRun := TProcess.Exec(WingetPath,
    ['install', '--id', APackageId, '--exact', '--silent', '--disable-interactivity',
     '--accept-package-agreements', '--accept-source-agreements'], LOptions);

  if LRun.SpawnFailed then
  begin
    AMessage := 'winget not found';
    Exit(False);
  end;

  Result := (LRun.ExitCode = 0) or (LRun.ExitCode = WINGET_NOTHING_TO_DO);

  if not Result then
  begin
    if LRun.TimedOut then
    begin
      AMessage := 'winget timed out';
    end
    else
    begin
      AMessage := Trim(LRun.StdOut + sLineBreak + LRun.StdErr);

      if Length(AMessage) > MESSAGE_TAIL_CHARS then
      begin
        AMessage := Copy(AMessage, Length(AMessage) - MESSAGE_TAIL_CHARS + 1, MESSAGE_TAIL_CHARS);
      end;

      AMessage := Format('winget exit %d: %s', [LRun.ExitCode, AMessage]);
    end;
  end;
end;

{$ELSE}

{ winget 은 Windows 의 것 }
class function TOdbcDrivers.WingetAvailable: Boolean;
begin
  Result := False;
end;

class function TOdbcDrivers.Install(const APackageId: string; out AMessage: string; ATimeoutMs: Cardinal): Boolean;
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TOdbcDrivers.Install']);
end;

{$ENDIF}

class function TOdbcDrivers.InstallSqlServerDriver(out AMessage: string; ATimeoutMs: Cardinal): Boolean;
begin
  Result := Install(WINGET_SQLSERVER_DRIVER, AMessage, ATimeoutMs);
end;

end.
