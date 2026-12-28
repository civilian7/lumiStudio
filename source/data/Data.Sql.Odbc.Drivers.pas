/// <summary>
///   이 PC 에 깔린 ODBC 드라이버를 알아보고, 없는 것을 winget 으로 받아 설치합니다.
/// </summary>
/// <remarks>
///   SQL Server·ODBC 연결은 드라이버를 지정하지 않으면 깔린 것 중 새것(ODBC Driver 18 → 17 → Windows 의
///   옛 "SQL Server")을 씁니다. 옛 드라이버는 SQL Server 2005 뒤의 타입을 몰라 date·time·datetime2 열이
///   글로 옵니다. 새 드라이버가 없는 PC 에서는 앱이 <c>TOdbcDrivers.HasModernSqlServerDriver</c> 로 알아보고
///   <c>InstallSqlServerDriver</c> 로 설치할 수 있습니다 — 라이브러리가 스스로 설치하지는 않습니다.
/// </remarks>
unit Data.Sql.Odbc.Drivers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

const
  /// <summary>Microsoft ODBC Driver 18 for SQL Server 의 드라이버 이름과 winget 패키지.</summary>
  ODBC_SQLSERVER_18 = 'ODBC Driver 18 for SQL Server';
  ODBC_SQLSERVER_17 = 'ODBC Driver 17 for SQL Server';
  ODBC_SQLSERVER_OLD = 'SQL Server';
  WINGET_SQLSERVER_DRIVER = 'Microsoft.msodbcsql.18';

  /// <summary>PostgreSQL ODBC 드라이버(psqlODBC)의 winget 패키지.</summary>
  WINGET_POSTGRESQL_DRIVER = 'PostgreSQL.psqlODBC';

  /// <summary>설치를 기다리는 기본 시간(ms).</summary>
  ODBC_INSTALL_TIMEOUT = 10 * 60 * 1000;

type
  /// <summary>깔린 ODBC 드라이버 조회와 설치.</summary>
  TOdbcDrivers = class
  public
    /// <summary>이 PC 에 깔린 64비트 ODBC 드라이버 이름들.</summary>
    class function Installed: TArray<string>; static;

    /// <summary>그 이름의 드라이버가 깔려 있는지(대소문자 무시).</summary>
    class function IsInstalled(const ADriverName: string): Boolean; static;

    /// <summary>드라이버를 지정하지 않은 SQL Server 연결이 쓸 드라이버 이름. 하나도 없으면 빈 글.</summary>
    class function SqlServerDriver: string; static;

    /// <summary>date·time·datetime2 를 아는 SQL Server 드라이버(18 이나 17)가 깔려 있는지.</summary>
    class function HasModernSqlServerDriver: Boolean; static;

    /// <summary>winget 을 쓸 수 있는지(Windows 10 1809 뒤로는 대개 있음).</summary>
    class function WingetAvailable: Boolean; static;

    /// <summary>winget 패키지 하나를 조용히 설치하고 끝날 때까지 기다립니다.</summary>
    /// <param name="APackageId">winget 패키지 ID(예: <c>WINGET_SQLSERVER_DRIVER</c>)</param>
    /// <param name="AMessage">실패했을 때의 까닭(winget 출력의 끝부분)</param>
    /// <param name="ATimeoutMs">기다릴 시간</param>
    /// <returns>설치됐거나 이미 깔려 있으면 True</returns>
    /// <remarks>
    ///   주의: 패키지의 사용 조건에 동의하는 것으로 처리합니다(<c>--accept-package-agreements</c>) — 사용자에게
    ///     먼저 물은 뒤 부르세요. 관리자 권한이 필요하면 Windows 가 승인 창을 띄웁니다.
    ///   주의: 끝날 때까지 부른 스레드가 멈춥니다. 화면이 있는 앱은 작업 스레드에서 부르세요.
    /// </remarks>
    class function Install(const APackageId: string; out AMessage: string;
      ATimeoutMs: Cardinal = ODBC_INSTALL_TIMEOUT): Boolean; static;

    /// <summary>Microsoft ODBC Driver 18 for SQL Server 를 설치합니다(<c>Install</c> 의 주의 사항 그대로).</summary>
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
