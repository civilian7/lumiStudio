/// <summary>
///   RDBMS minimum supported version policy. Defines the minimum X.Y.Z per dialect + verification helpers.
///   Kept in sync with docs/design/dialect-version-policy.md.
///   Called right after Database.Open to check that the server is within the supported range.
///   Below it, only warns without blocking — the user can be aware and keep using it.
/// </summary>
unit Data.Sql.DialectVersion;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs;
{$ENDREGION}

type
  /// <summary>Version record storing major, minor and patch numbers as integers.</summary>
  TDialectVersion = record
    Major, Minor, Patch: Integer;
    /// <summary>Returns a string of the major, minor and patch numbers separated by dots.</summary>
    function ToString: string;
    /// <summary>Checks whether the major, minor and patch numbers are all 0.</summary>
    function IsZero: Boolean;
    /// <summary>Returns a record storing the three integers as is as the major, minor and patch numbers.</summary>
    class function Make(M, N, P: Integer): TDialectVersion; static;
    /// <summary>Extracts the major, minor and patch numbers from the first run of digits and dots.</summary>
    /// <remarks>Warning: items that are missing or cannot be converted to an integer are treated as 0.</remarks>
    class function Parse(const AStr: string): TDialectVersion; static;
    /// <summary>Compares in major, minor, patch order and returns A's value minus B's value of the first item that
/// differs. 0 if all are equal.</summary>
    class function Compare(const A, B: TDialectVersion): Integer; static;
  end;

  /// <summary>
  ///   Below-version notification callback — the UI shows it as a toast. Parameters: dialect, current version,
  ///   recommendation message.
  /// </summary>
  TVersionWarningCallback = reference to procedure(const ADialect, ACurrent, AMessage: string);

  /// <summary>Policy class that provides the minimum supported and recommended versions per dialect and warns when
/// below the minimum.</summary>
  TDialectVersionPolicy = class
  strict private
    class var FLock: TCriticalSection;
    class var FOnVersionWarning: TVersionWarningCallback;

    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>
    ///   Dialect names are lowercase 'sqlite'/'postgresql'/'mysql'/'mariadb'/'mssql'/'oracle'.
    ///   An unknown dialect returns 0.0.0 (passes verification).
    /// </summary>
    class function MinSupported(const ADialect: string): TDialectVersion; static;
    /// <summary>Returns the recommended version ignoring the case of the dialect name. An unknown dialect returns
/// 0.0.0.</summary>
    class function RecommendedVersion(const ADialect: string): TDialectVersion; static;
    /// <summary>
    ///   Whether the given version is at least the minimum supported.
    /// </summary>
    class function IsSupported(const ADialect: string; AMajor, AMinor, APatch: Integer): Boolean; static;
    /// <summary>
    ///   Summary for display to the user. 'PostgreSQL 12.0+ 권장 (현재 9.6.x)'.
    /// </summary>
    class function FormatWarning(const ADialect, ACurrent: string): string; static;
    /// <summary>
    ///   Registers the UI callback — Workspace registers it once at startup to show a toast. Showing again once per
    ///   30 days is recorded as an ISO8601 timestamp in settings.dialect.lastWarn.&lt;dialect&gt;.
    /// </summary>
    class procedure SetOnVersionWarning(ACallback: TVersionWarningCallback); static;
    /// <summary>
    ///   Called from Database.Open — after the version check, if below it, calls the callback with a 30-day
    ///   throttle.
    /// </summary>
    class procedure NotifyIfBelowMin(const ADialect, ACurrentVersion: string); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.StrUtils,
  System.Settings,
  System.Log;
{$ENDREGION}

{ TDialectVersion }

{$REGION 'TDialectVersion'}
class function TDialectVersion.Make(M, N, P: Integer): TDialectVersion;
begin
  Result.Major := M;
  Result.Minor := N;
  Result.Patch := P;
end;

class function TDialectVersion.Parse(const AStr: string): TDialectVersion;
var
  LBase: string;
  LParts: TArray<string>;
begin
  Result := Default(TDialectVersion);
  LBase := '';
  for var Ch in AStr do
  begin
    if CharInSet(Ch, ['0'..'9', '.']) then
      LBase := LBase + Ch
    else
    if LBase <> '' then
      Break;
  end;

  if LBase = '' then
    Exit;

  LParts := LBase.Split(['.']);
  if Length(LParts) > 0 then
    Result.Major := StrToIntDef(LParts[0], 0);

  if Length(LParts) > 1 then
    Result.Minor := StrToIntDef(LParts[1], 0);

  if Length(LParts) > 2 then
    Result.Patch := StrToIntDef(LParts[2], 0);
end;

function TDialectVersion.ToString: string;
begin
  Result := Format('%d.%d.%d', [Major, Minor, Patch]);
end;

function TDialectVersion.IsZero: Boolean;
begin
  Result := (Major = 0) and (Minor = 0) and (Patch = 0);
end;

class function TDialectVersion.Compare(const A, B: TDialectVersion): Integer;
begin
  if A.Major <> B.Major then
  begin
    Exit(A.Major - B.Major);
  end;

  if A.Minor <> B.Minor then
  begin
    Exit(A.Minor - B.Minor);
  end;

  Result := A.Patch - B.Patch;
end;

{$ENDREGION}

{$REGION 'TDialectVersionPolicy'}
class constructor TDialectVersionPolicy.Create;
begin
  FLock := TCriticalSection.Create;
end;

class destructor TDialectVersionPolicy.Destroy;
begin
  FreeAndNil(FLock);
end;

class function TDialectVersionPolicy.MinSupported(const ADialect: string): TDialectVersion;
begin
  { 정책 v2 (2026-05) — 모든 EOL 버전 폐기, LTS/모던 기능 활성 버전 채택.
    docs/design/dialect-version-policy.md 와 동기화. }
  var LD := LowerCase(ADialect);
  if LD = 'sqlite' then
    Exit(TDialectVersion.Make(3, 40, 0));   // 2022-11

  // PostgreSQL 도 레거시까지 — 10 부터 받는다.
  if (LD = 'postgresql') or (LD = 'pg') or (LD = 'postgres') then
    Exit(TDialectVersion.Make(10, 0, 0));

  // MySQL·MariaDB 도 레거시까지 — 지원 종료판(5.7 / 10.4·10.5)을 받는다.
  if LD = 'mysql' then
    Exit(TDialectVersion.Make(5, 7, 0));

  if LD = 'mariadb' then
    Exit(TDialectVersion.Make(10, 4, 0));

  // SQL Server 2012 — 2012~2016 은 리눅스 이미지가 없어 Hyper-V VM 의 Express 로 접속을 검증한다
  //   (LumiQuery tools\sqlref\vm). 2017~2025 는 Docker 리눅스판으로 검증.
  if (LD = 'mssql') or (LD = 'sqlserver') then
    Exit(TDialectVersion.Make(11, 0, 0));

  // 11g R2 — 레거시 운영 환경이 많아 지원 종료 판까지 받는다(Oracle 만 예외).
  //   12c 이상 전용 문법은 방언·메타 SQL 이 서버 주 버전으로 갈라 쓴다(Data.Sql.Oracle.Dialect·lumioracle_meta).
  if LD = 'oracle' then
    Exit(TDialectVersion.Make(11, 2, 0));

  if LD = 'firebird' then
    Exit(TDialectVersion.Make(2, 5, 0));

  Result := Default(TDialectVersion);
end;

class function TDialectVersionPolicy.RecommendedVersion(const ADialect: string): TDialectVersion;
begin
  var LD := LowerCase(ADialect);
  if LD = 'sqlite' then
    Exit(TDialectVersion.Make(3, 45, 0));   // jsonb 네이티브

  if (LD = 'postgresql') or (LD = 'pg') or (LD = 'postgres') then
    Exit(TDialectVersion.Make(15, 0, 0));   // MERGE 사용 가능

  if LD = 'mysql' then
    Exit(TDialectVersion.Make(8, 4, 0));    // 8.4 LTS, EOL 2032-04

  if LD = 'mariadb' then
    Exit(TDialectVersion.Make(10, 11, 0));  // 10.11 LTS, EOL 2028-02

  if (LD = 'mssql') or (LD = 'sqlserver') then
    Exit(TDialectVersion.Make(16, 0, 0));   // SQL Server 2022

  if LD = 'oracle' then
    Exit(TDialectVersion.Make(23, 0, 0));   // 23ai

  if LD = 'firebird' then
    Exit(TDialectVersion.Make(4, 0, 0));

  Result := MinSupported(ADialect);
end;

class function TDialectVersionPolicy.IsSupported(const ADialect: string; AMajor, AMinor, APatch: Integer): Boolean;
var
  LMin, LCur: TDialectVersion;
begin
  LMin := MinSupported(ADialect);
  if LMin.IsZero then
    Exit(True);  // 정책 미정의 dialect — 통과

  LCur := TDialectVersion.Make(AMajor, AMinor, APatch);
  Result := TDialectVersion.Compare(LCur, LMin) >= 0;
end;

class function TDialectVersionPolicy.FormatWarning(const ADialect, ACurrent: string): string;
var
  LMin: TDialectVersion;
begin
  LMin := MinSupported(ADialect);
  if LMin.IsZero then
  begin
    Exit('');
  end;

  Result := Format('%s %s 가 최소 지원 버전 %s 미만입니다. 일부 기능이 동작하지 않을 수 있습니다.', [ADialect, ACurrent, LMin.ToString]);
end;

class procedure TDialectVersionPolicy.SetOnVersionWarning(ACallback: TVersionWarningCallback);
begin
  FOnVersionWarning := ACallback;
end;

class procedure TDialectVersionPolicy.NotifyIfBelowMin(const ADialect, ACurrentVersion: string);

  // TThread.Queue 클로저가 캡처하는 변수는 인라인이 아닌 var 블록으로 선언해야 한다(캡처 규칙).
  // string 은 값 복사로 안전하지만, 콜백 호출 시점의 값을 고정하기 위해 별도 변수에 복사한다.
var
  LCallback: TVersionWarningCallback;
  LDialect: string;
  LCurrent: string;
  LMsg: string;
begin
  var LCur := TDialectVersion.Parse(ACurrentVersion);
  if IsSupported(ADialect, LCur.Major, LCur.Minor, LCur.Patch) then
  begin
    Exit;
  end;

  var LKey := 'lastWarn.' + LowerCase(ADialect);

  // TAppConfig 는 스스로 잠그지만, 읽고 판단하고 쓰는 한 묶음이 끼어들지 않게
  // 본 유닛 전용 임계영역으로 설정 읽기/쓰기를 직렬화한다.
  FLock.Enter;
  try
    // 30일 1회 throttle — settings.dialect.lastWarn.&lt;dialect&gt; 에 마지막 경고 ISO8601 저장.
    var LLastIso := TAppConfig.Default.ReadString('dialect.' + LKey, '');
    if LLastIso <> '' then
    begin
      try
        var LLast := ISO8601ToDate(LLastIso, False);
        if DaysBetween(Now, LLast) < 30 then
        begin
          // 아직 30일 미만 — skip
          Exit;
        end;
      except
        on E: Exception do
        begin
          // 파싱 실패 시 경고 진행 (throttle 무시). 손상된 값일 수 있어 진단만 남긴다.
          TLog.Instance.Warn(Format('lastWarn 타임스탬프 파싱 실패: "%s" (%s)',
            [LLastIso, E.Message]), 'DB');
        end;
      end;
    end;

    // 30일 throttle 기록은 부가 기능 — 저장 실패가 본 기능(연결)을 깨뜨려선 안 된다.
    try
      TAppConfig.Default.WriteString('dialect.' + LKey, DateToISO8601(Now, False));
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('버전 경고 throttle 저장 실패 (%s: %s)', [E.ClassName, E.Message]), 'DB');
      end;
    end;
  finally
    FLock.Leave;
  end;

  // UI 콜백(토스트)은 메인 스레드에서만 안전. Database.Open 은 워커 스레드일 수 있으므로
  // TThread.Queue 로 메인 스레드에 위임한다. 캡처 변수는 위 var 블록에 복사해 고정.
  LCallback := FOnVersionWarning;
  if Assigned(LCallback) then
  begin
    LDialect := ADialect;
    LCurrent := ACurrentVersion;
    LMsg := FormatWarning(ADialect, ACurrentVersion);
    TThread.Queue(nil,
      procedure
      begin
        LCallback(LDialect, LCurrent, LMsg);
      end
    );
  end;
end;

{$ENDREGION}

end.
