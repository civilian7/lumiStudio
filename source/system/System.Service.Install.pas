/// <summary>
///   서비스 설치·제거와 제어 CLI. <c>TService</c> 가 <c>--install</c> 류 인자를
///   보면 이 유닛이 <c>initialization</c> 에서 등록한 처리기를 부른다.
/// </summary>
/// <remarks>
///   주의: <c>System.Service.pas</c> 는 이 유닛을 <b>모른다</b> — 등록은 이쪽에서 한다.
///   그래야 명령이 필요 없는 앱이 SCM 코드를 링크하지 않고, 순환 참조도 생기지 않는다.
///   앱은 <c>.fpr</c> 의 <c>uses</c> 에 이 유닛을 넣기만 하면 된다.
/// </remarks>
unit System.Service.Install;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Service,
  System.Service.Types;
{$ENDREGION}

type
  /// <summary>서비스 하나의 조회 결과.</summary>
  /// <remarks>주의: <c>DisplayName</c>·<c>BinaryPath</c> 는 <c>Query</c> 가 채우지 않는다 —
  ///   그 둘은 <c>QueryServiceConfig</c> 가 필요해 목록 조회에서만 쓴다.</remarks>
  TServiceListItem = record
    ServiceName: string;
    DisplayName: string;
    BinaryPath: string;
    State: DWORD;
    Pid: DWORD;
  end;

  /// <summary>SCM 에 서비스를 등록·삭제한다.</summary>
  TServiceInstaller = class
  public
    /// <summary>서비스를 SCM 에 등록하고 데이터 폴더를 만듭니다.</summary>
    /// <param name="AService">이름·표시 이름·데이터 폴더를 가진 서비스 인스턴스.</param>
    /// <param name="AOptions">설치 옵션. <c>DisplayName</c> 이 비면 서비스의 것을 씁니다.</param>
    /// <param name="AConfigIncomplete">설명·지연 시작·복구 동작·프리셧다운 중 하나라도
    ///   설정에 실패했으면 <c>True</c>. 서비스 등록 자체는 성공한 상태입니다.</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    /// <remarks>주의: 관리자 권한이 필요하다 — 없으면 <c>SC_SVC_ACCESS_DENIED</c>.</remarks>
    class function Install(AService: TService; const AOptions: TServiceInstallOptions;
      out AConfigIncomplete: Boolean): Integer; static;

    /// <summary>서비스를 SCM 에서 지웁니다.</summary>
    /// <param name="AServiceName">지울 서비스 이름.</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    /// <remarks>주의: 데이터 폴더는 <b>그대로 둔다</b> — 지우기는 <c>--purge</c> 몫이다.</remarks>
    class function Uninstall(const AServiceName: string): Integer; static;
  end;

  /// <summary>등록된 서비스를 시작·정지·조회한다.</summary>
  TServiceControl = class
  public
    /// <summary>이 실행 파일로 등록된 서비스를 전부 나열합니다.</summary>
    /// <param name="AExePath">기준이 될 exe 경로 (보통 <c>ParamStr(0)</c>).</param>
    /// <param name="AResult">조회 결과 코드. <c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c>.</param>
    /// <returns><c>lpBinaryPathName</c> 이 <c>AExePath</c> 로 시작하는 서비스만
    ///   골라 담은 배열. 하나도 없으면 빈 배열입니다.</returns>
    /// <remarks>주의: 같은 exe 로 등록한 인스턴스만 걸러 낸다 — 그러지 않으면 시스템에
    ///   등록된 다른 모든 서비스가 섞여 나온다.
    ///   <para>주의: <b>빈 배열만으로 「없다」고 판단하지 말 것</b> — SCM 을 열지
    ///   못했거나 열거가 거부돼도 결과는 빈 배열이다. 반드시 <c>AResult</c> 를 먼저
    ///   본다. 이것을 빠뜨려 「권한 없음」이 「등록된 서비스 없음 + 종료 코드 0」으로
    ///   보이던 것이 이 파라미터가 생긴 이유다.</para></remarks>
    class function List(const AExePath: string; out AResult: Integer): TArray<TServiceListItem>; static;

    /// <summary>현재 상태와 PID 를 읽습니다.</summary>
    /// <param name="AServiceName">조회할 서비스 이름.</param>
    /// <param name="AItem">결과. 실패해도 <c>ServiceName</c> 은 채워집니다.</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    class function Query(const AServiceName: string; out AItem: TServiceListItem): Integer; static;

    /// <summary>정지시킨 뒤 다시 시작합니다.</summary>
    /// <param name="AServiceName">대상 서비스 이름.</param>
    /// <param name="ATimeoutMs">각 단계에 허용할 시간(밀리초).</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    /// <remarks>이미 멈춰 있던 것은 오류로 보지 않고 그대로 시작으로 갑니다.</remarks>
    class function Restart(const AServiceName: string; ATimeoutMs: Cardinal = 30000): Integer; static;

    /// <summary>서비스를 시작하고 <c>SERVICE_RUNNING</c> 이 될 때까지 기다립니다.</summary>
    /// <param name="AServiceName">대상 서비스 이름.</param>
    /// <param name="ATimeoutMs">기다릴 시간(밀리초).</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    class function Start(const AServiceName: string; ATimeoutMs: Cardinal = 30000): Integer; static;

    /// <summary>서비스를 정지시키고 <c>SERVICE_STOPPED</c> 가 될 때까지 기다립니다.</summary>
    /// <param name="AServiceName">대상 서비스 이름.</param>
    /// <param name="ATimeoutMs">기다릴 시간(밀리초).</param>
    /// <returns><c>SC_SVC_OK</c> 또는 <c>SC_SVC_*</c> 오류 코드.</returns>
    class function Stop(const AServiceName: string; ATimeoutMs: Cardinal = 30000): Integer; static;

    /// <summary><c>--background</c> 로 도는 프로세스를 이름 있는 이벤트로 세웁니다.</summary>
    /// <param name="AServiceName">대상 서비스 이름(인스턴스가 반영된 것).</param>
    /// <param name="ATimeoutMs">정리까지 끝나기를 기다릴 시간(밀리초).</param>
    /// <returns><c>SC_SVC_OK</c> · 이벤트가 없으면 <c>SC_SVC_NOT_FOUND</c> ·
    ///   시간 안에 정리가 끝나지 않으면 <c>SC_SVC_TIMEOUT</c>.</returns>
    /// <remarks>
    ///   주의: 관리자 권한이 필요 없다 — 이벤트는 <c>Local\</c> 네임스페이스라 만든
    ///   프로세스와 같은 세션의 아무 프로세스나 열 수 있다(사양서 15.2절).
    ///   <para>주의: 신호를 준 다음에는 그 이름의 커널 객체가 <b>사라지는 것</b>으로
    ///   정리 완료를 잰다 — 그 이벤트를 연 유일한 핸들은 백그라운드 프로세스
    ///   자신이고, <c>TService.RunBackground</c> 는 <c>InternalStop</c> 을
    ///   끝낸 뒤에야 그 핸들을 닫는다(<c>System.Service.pas</c> 참조). 그래서 객체가
    ///   없어졌다는 것은 신호만 받은 것이 아니라 정리까지 끝났다는 뜻이다.</para>
    /// </remarks>
    class function StopBackground(const AServiceName: string; ATimeoutMs: Cardinal = 30000): Integer; static;
  end;

  /// <summary>현재 프로세스의 관리자 권한을 확인하고, 필요하면 UAC 로 승격해 다시 띄운다.</summary>
  TServiceElevate = class
  public
    /// <summary>현재 프로세스가 Administrators 그룹 토큰으로 실행 중인지 확인합니다.</summary>
    /// <returns>관리자 권한이면 <c>True</c>. SID 생성·조회에 실패해도 <c>False</c>.</returns>
    class function IsElevated: Boolean; static;

    /// <summary><c>runas</c> 로 자기 자신을 다시 실행하고 끝날 때까지 기다립니다.</summary>
    /// <param name="AExitCode">자식 프로세스의 종료 코드. 띄우지 못했으면
    ///   <c>SC_SVC_ACCESS_DENIED</c>.</param>
    /// <param name="AWin32Error">실패 원인의 Win32 오류 코드. 사용자가 UAC 를
    ///   거부했으면 <c>ERROR_CANCELLED</c>(1223), 그 외 번호는 다른 원인(연결
    ///   깨짐·AppInfo 서비스 중단 등)이다. 원인을 알 수 없으면 0.</param>
    /// <returns>자식 프로세스를 띄우고 종료 코드를 온전히 받아 오면 <c>True</c>.
    ///   <c>False</c> 는 <c>ShellExecuteEx</c> 자체가 실패했거나(거부 포함),
    ///   프로세스 핸들을 받지 못했거나, 기다리거나 종료 코드를 읽는 데 실패했다는
    ///   뜻이고, 이때 <c>AExitCode</c> 는 여전히 <c>SC_SVC_ACCESS_DENIED</c>.</param>
    /// <remarks>
    ///   주의: 넘겨받은 커맨드라인 인자에 <c>--elevated</c> 를 덧붙여 자식에게 전달한다 —
    ///   자식이 그 표식을 보고 <c>HandleCommand</c> 의 관문을 다시 타지 않아야
    ///   사용자가 승격을 거부했을 때 UAC 창이 무한히 뜨지 않는다.
    ///   <para>주의: 인자는 <c>ParamStr</c> 로 다시 조립하지 않고 <c>GetCommandLine</c>
    ///   원본에서 실행 파일 이름만 걷어낸다 — <c>ParamStr</c> 은 이미 언쿼트된
    ///   값을 주므로, 공백이 있는 값을 그냥 다시 이어 붙이면
    ///   <c>--display="SC 서비스 데모 (서울)"</c> 같은 인자가 여러 토큰으로
    ///   쪼개져 자식에 전달된다.</para>
    ///   <para>주의: 승격된 자식의 출력이 부모 콘솔에 닿는다는 보장이 없다 —
    ///   <c>SEE_MASK_NO_CONSOLE</c> 을 주지만 프로세스를 만드는 것은 AppInfo 서비스이고
    ///   승격은 무결성 경계를 넘는다. 그래서 <c>HandleCommand</c> 는 이 반환값(종료
    ///   코드)에 더해, 자식이 인스턴스 데이터 폴더에 남긴 표식 파일을 읽어 문장을
    ///   옮긴다. <b>종료 코드만으로는 「부가 설정이 일부 실패한 설치」와 「온전한
    ///   설치」를 구별할 수 없다</b>(양쪽 다 0).</para>
    /// </remarks>
    class function Relaunch(out AExitCode: Integer; out AWin32Error: DWORD): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  System.IOUtils,
  System.StrUtils,
  System.Win.Registry,
  Winapi.Windows,
  Winapi.WinSvc,
  Winapi.ShellAPI,
  System.CommandLine,
  System.Log;
{$ENDREGION}

const
  // 주의: Winapi.Windows.pas 에 없다(Delphi 13 RTL 소스 전수 검색으로 확인) —
  //   토큰 멤버십 API 는 Delphi 가 감싸지 않아 여기서 직접 선언한다.
  SECURITY_BUILTIN_DOMAIN_RID = $00000020;
  DOMAIN_ALIAS_RID_ADMINS     = $00000220;
  // SECURITY_NT_AUTHORITY. AllocateAndInitializeSid 는 이 값을 typed const 로만
  // 받을 수 있다 — 인라인 var 초기화(`:= (Value: (...))`)는 E2003 로 컴파일되지 않는다.
  SC_SECURITY_NT_AUTHORITY: SID_IDENTIFIER_AUTHORITY = (Value: (0, 0, 0, 0, 0, 5));

// 주의: Winapi.Windows.pas 에 선언이 없다 — advapi32.dll 을 직접 바인딩한다.
function CheckTokenMembership(ATokenHandle: THandle; ASidToCheck: PSID;
  var AIsMember: BOOL): BOOL; stdcall; external 'advapi32.dll' name 'CheckTokenMembership';

threadvar
  // 주의: MapLastError 가 붙잡아 둔 원본 Win32 코드. 이것이 없으면 DescribeResult 가
  //   출력할 때쯤엔 CloseServiceHandle 두 번과 Format 이 GetLastError 를 이미
  //   덮어, SC_SVC_FAIL(진단이 이 숫자뿐인 갈래)에 쓰레기값이 찍힌다.
  //   주의: managed 타입을 넣지 말 것 — threadvar 는 스레드 종료 시 finalize 되지 않아 샌다.
  GLastWin32: DWORD;

// MapLastError 가 마지막으로 붙잡은 원본 Win32 오류 코드. 없으면 0.
function LastWin32: DWORD;
begin
  Result := GLastWin32;
end;

// 이번 명령의 오류 기록을 지운다. 명령 처리 진입에서 한 번 부른다.
procedure ClearLastWin32;
begin
  GLastWin32 := 0;
end;

function DescribeResult(const AAction, AServiceName: string; ACode: Integer;
  AWin32: DWORD): string;
begin
  case ACode of
    SC_SVC_OK:
      Result := Format('%s 성공: %s', [AAction, AServiceName]);
    SC_SVC_ACCESS_DENIED:
      Result := Format('%s 실패: 권한이 없습니다 — 관리자 권한으로 실행하십시오.', [AAction]);
    SC_SVC_NOT_FOUND:
      Result := Format('%s 실패: 서비스가 없습니다 (%s).', [AAction, AServiceName]);
    SC_SVC_ALREADY:
      Result := Format('%s: 이미 그 상태입니다 (%s).', [AAction, AServiceName]);
    SC_SVC_TIMEOUT:
      Result := Format('%s 실패: 시간 안에 목표 상태가 되지 않았습니다 (%s).', [AAction, AServiceName]);
  else
    // 주의: 번호가 없으면 아예 적지 않는다 — SCM 이 아닌 곳(폴더 만들기 등)에서 실패하면
    //   붙잡아 둔 코드가 없다. 0 을 그대로 찍으면 「오류 0」이라는 거짓말이 된다.
    if AWin32 = 0 then
    begin
      Exit(Format('%s 실패: %s', [AAction, AServiceName]));
    end;

    Result := Format('%s 실패: %s (Win32 오류 %d)', [AAction, AServiceName, AWin32]);
  end;
end;

// 이미 붙잡아 둔 Win32 오류 코드를 계약 코드로 옮긴다. 로그를 남기느라
// GetLastError 가 덮인 뒤에도 원인을 그대로 쓸 수 있게 갈라 두었다.
function MapWin32Error(AError: DWORD): Integer;
begin
  GLastWin32 := AError;

  case GLastWin32 of
    ERROR_ACCESS_DENIED:
      Result := SC_SVC_ACCESS_DENIED;
    ERROR_SERVICE_DOES_NOT_EXIST:
      Result := SC_SVC_NOT_FOUND;
    ERROR_SERVICE_EXISTS,
    ERROR_SERVICE_ALREADY_RUNNING,
    ERROR_SERVICE_NOT_ACTIVE,
    // 주의: 삭제 예약된 서비스에 다시 손대는 것도 「이미 그 상태」다 — 핸들이 다 닫히기
    //   전에 재설치하면 여기로 온다.
    ERROR_SERVICE_MARKED_FOR_DELETE:
      Result := SC_SVC_ALREADY;
    // 주의: StartService 가 1053 을 돌려주는 것이 --start 의 가장 흔한 실패다(서비스가
    //   시간 안에 SCM 에 응답하지 않음). 계약이 5 를 시간 초과에 배정해 두었다.
    ERROR_SERVICE_REQUEST_TIMEOUT:
      Result := SC_SVC_TIMEOUT;
  else
    Result := SC_SVC_FAIL;
  end;
end;

function MapLastError: Integer;
begin
  // 주의: 부르기 전에 다른 API 를 부르지 않는다 — 값이 덮인다. 실패 직후 바로 부른다.
  //   여기서 붙잡아 둔 것을 DescribeResult 가 나중에 읽는다(LastWin32).
  Result := MapWin32Error(Winapi.Windows.GetLastError);
end;

function ParseStartType(const AText: string; ADefault: TServiceStartType): TServiceStartType;
begin
  var LText := AText.Trim.ToLower;

  if LText = 'auto' then
  begin
    Exit(sstAuto);
  end;

  if LText = 'delayed' then
  begin
    Exit(sstAutoDelayed);
  end;

  if LText = 'manual' then
  begin
    Exit(sstManual);
  end;

  if LText = 'disabled' then
  begin
    Exit(sstDisabled);
  end;

  Result := ADefault;
end;

function StateToText(AState: DWORD): string;
begin
  case AState of
    SERVICE_STOPPED:
      Result := 'stopped';
    SERVICE_START_PENDING:
      Result := 'starting';
    SERVICE_STOP_PENDING:
      Result := 'stopping';
    SERVICE_RUNNING:
      Result := 'running';
    SERVICE_CONTINUE_PENDING:
      Result := 'continuing';
    SERVICE_PAUSE_PENDING:
      Result := 'pausing';
    SERVICE_PAUSED:
      Result := 'paused';
  else
    Result := Format('unknown(%d)', [AState]);
  end;
end;

// 목표 상태가 될 때까지 200ms 간격으로 확인한다.
function WaitForState(const AServiceName: string; ATarget: DWORD; ATimeoutMs: Cardinal): Integer;
begin
  var LDeadline := Winapi.Windows.GetTickCount64 + ATimeoutMs;

  while Winapi.Windows.GetTickCount64 < LDeadline do
  begin
    var LItem: TServiceListItem;
    var LCode := TServiceControl.Query(AServiceName, LItem);

    if LCode <> SC_SVC_OK then
    begin
      Exit(LCode);
    end;

    if LItem.State = ATarget then
    begin
      Exit(SC_SVC_OK);
    end;

    { 시작을 기다리는데 이미 멈췄으면 실패다 — 끝까지 기다리면 「시간 초과」 로 진짜 원인(시작 중 예외)을 가렸다. }
    if (ATarget = SERVICE_RUNNING) and (LItem.State = SERVICE_STOPPED) then
    begin
      Exit(SC_SVC_FAIL);
    end;

    Winapi.Windows.Sleep(200);
  end;

  Result := SC_SVC_TIMEOUT;
end;

const
  // 주의: 사양서 9절 — 메시지 DLL 을 만들지 않기로 한 결정에 따른 우회다. EventCreate.exe 를
  //   EventMessageFile 로 등록하면 ReportEvent 가 실어 보낸 원문(%1)이 그대로 나온다.
  //   실측: 실제로 같은 방식으로 등록된 서비스(CoworkVMService)와 미확장 원문까지 대조해
  //   세 값을 그대로 맞춘다 —
  //   EventMessageFile(REG_EXPAND_SZ, 미확장 문자열 그대로) · TypesSupported(REG_DWORD 7) ·
  //   CustomSource(REG_DWORD 1, eventcreate.exe 가 남기는 관행적 표식). CustomSource 가
  //   없어도 렌더링이 되는지는 확인하지 못했다 — 「필수」가 아니라 「실물과 같은 모양」
  //   근거로 넣는다.
  SC_EVENTLOG_KEY_BASE = 'SYSTEM\CurrentControlSet\Services\EventLog\Application\';
  SC_EVENTLOG_MESSAGE_FILE = '%SystemRoot%\System32\EventCreate.exe';
  SC_EVENTLOG_TYPES_SUPPORTED = 7;
  SC_EVENTLOG_CUSTOM_SOURCE = 1;

// 이벤트 로그 소스를 등록한다. 실패해도 예외를 내보내지 않는다 — 부가 설정이라
// 서비스 등록 자체를 막지 않는다(호출부가 AConfigIncomplete 로 알린다).
//
// 주의: TRegistry.WriteExpandString·WriteInteger 는 실패하면 ERegistryException 을 던진다
//   (RTL 소스 확인 — System.Win.Registry.pas 의 PutData 가 CheckResult 실패 시 raise한다).
//   여기서 잡아 Boolean 으로 바꾼다.
// 주의: Reg* Win32 API 는 GetLastError 가 아니라 반환값 자체가 오류 코드다. TRegistry 는 그
//   반환값을 CheckResult 에서 FLastError 에 그대로 담아 두므로(LastError 프로퍼티),
//   여기서는 Winapi.Windows.GetLastError 를 부르지 않고 LReg.LastError 를 읽는다 —
//   레지스트리 호출은 GetLastError 를 갱신하지 않아 그것을 읽으면 엉뚱하거나 묵은 값이 나온다.
function RegisterEventLogSource(const AServiceName: string; out AWin32Error: DWORD): Boolean;
begin
  AWin32Error := 0;

  var LReg := System.Win.Registry.TRegistry.Create(KEY_WRITE or KEY_WOW64_64KEY);
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;

    try
      if not LReg.OpenKey(SC_EVENTLOG_KEY_BASE + AServiceName, True) then
      begin
        AWin32Error := DWORD(LReg.LastError);
        Exit(False);
      end;

      LReg.WriteExpandString('EventMessageFile', SC_EVENTLOG_MESSAGE_FILE);
      LReg.WriteInteger('TypesSupported', SC_EVENTLOG_TYPES_SUPPORTED);
      LReg.WriteInteger('CustomSource', SC_EVENTLOG_CUSTOM_SOURCE);
      Result := True;
    except
      on E: Exception do
      begin
        AWin32Error := DWORD(LReg.LastError);
        TLog.Instance.Warn(Format('이벤트 로그 소스 값 쓰기 실패: %s: %s',
          [E.ClassName, E.Message]), 'SVC');
        Result := False;
      end;
    end;
  finally
    LReg.Free;
  end;
end;

// 이벤트 로그 소스 키를 지운다. 키가 애초에 없어도 성공으로 본다 — 2단계 이전에
// 설치된 서비스를 --uninstall 하는 정상 경로다(RegDeleteKey 는 이 경우
// ERROR_FILE_NOT_FOUND(2)를 돌려준다).
function UnregisterEventLogSource(const AServiceName: string; out AWin32Error: DWORD): Boolean;
begin
  AWin32Error := 0;

  var LReg := System.Win.Registry.TRegistry.Create(KEY_ALL_ACCESS or KEY_WOW64_64KEY);
  try
    LReg.RootKey := HKEY_LOCAL_MACHINE;

    if LReg.DeleteKey(SC_EVENTLOG_KEY_BASE + AServiceName) then
    begin
      Exit(True);
    end;

    AWin32Error := DWORD(LReg.LastError);
    Result := AWin32Error = ERROR_FILE_NOT_FOUND;
  finally
    LReg.Free;
  end;
end;

{$REGION 'TServiceInstaller'}

class function TServiceInstaller.Install(AService: TService;
  const AOptions: TServiceInstallOptions; out AConfigIncomplete: Boolean): Integer;
begin
  AConfigIncomplete := False;

  // 주의: 필요한 권리만 청구한다 — SC_MANAGER_ALL_ACCESS 는 이 함수가 쓰지도 않는
  //   열거·DB 잠금까지 달라는 것이라, 그것만 막아 둔 환경에서 이유 없이 거부당한다.
  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil,
    SC_MANAGER_CONNECT or SC_MANAGER_CREATE_SERVICE);

  if LMgr = 0 then
  begin
    Exit(MapLastError);
  end;

  try
    var LBinary := SCComposeBinaryPath(ParamStr(0), AOptions.Instance, AOptions.ExtraArgs);
    var LDisplay := AOptions.DisplayName;

    if LDisplay = '' then
    begin
      LDisplay := AService.DisplayName;

      if AOptions.Instance <> '' then
      begin
        LDisplay := Format('%s (%s)', [LDisplay, AOptions.Instance]);
      end;
    end;

    { 주의: 실행 계정을 넘긴다 — 비워 두면 LocalSystem 이다. 옵션에 Account 를 주고도 nil 을 넘겨, 권한을 줄이려던
      서비스가 성공 응답과 함께 SYSTEM 으로 돌았다. }
    var LAccount: PChar := nil;
    var LPassword: PChar := nil;
    if AOptions.Account <> '' then
    begin
      LAccount := PChar(AOptions.Account);
      if AOptions.Password <> '' then
      begin
        LPassword := PChar(AOptions.Password);
      end;
    end;

    var LSvc := Winapi.WinSvc.CreateService(LMgr, PChar(AService.ServiceName),
      PChar(LDisplay), SERVICE_ALL_ACCESS, SERVICE_WIN32_OWN_PROCESS,
      SCServiceStartTypeToNT(AOptions.StartType), SERVICE_ERROR_NORMAL,
      PChar(LBinary), nil, nil, nil, LAccount, LPassword);

    if LSvc = 0 then
    begin
      // 주의: MapLastError 를 finally 보다 먼저 평가한다 — CloseServiceHandle 이
      //   GetLastError 를 덮으므로, 결과를 받아 두지 않으면 원인이 사라진다.
      Exit(MapLastError);
    end;

    try
      // 주의: 설명·지연 시작·복구 동작·프리셧다운은 부가 설정이다 — CreateService 는 이미
      //   성공해 서비스가 SCM 에 등록된 뒤라, 이 넷 중 하나가 실패해도 설치를 되돌리지
      //   않는다(SC_SVC_FAIL 로 답하지 않는다). 서비스는 그 설정 없이도 동작은 한다 —
      //   경고만 남기고 계속 진행해, 사람이 서비스 하나 세우려다 반쯤 등록된 채
      //   실패한 설치와 실랑이하지 않게 한다.
      var LDesc: SERVICE_DESCRIPTION;
      LDesc.lpDescription := PChar(AOptions.Description);

      if not Winapi.WinSvc.ChangeServiceConfig2(LSvc, SERVICE_CONFIG_DESCRIPTION, @LDesc) then
      begin
        TLog.Instance.Warn(Format('서비스 설명 설정 실패 (Win32 오류 %d)',
          [Winapi.Windows.GetLastError]), 'SVC');
        AConfigIncomplete := True;
      end;

      if AOptions.StartType = sstAutoDelayed then
      begin
        var LDelayed: SERVICE_DELAYED_AUTO_START_INFO;
        LDelayed.fDelayedAutostart := True;

        if not Winapi.WinSvc.ChangeServiceConfig2(LSvc, SERVICE_CONFIG_DELAYED_AUTO_START_INFO, @LDelayed) then
        begin
          TLog.Instance.Warn(Format('지연 자동 시작 설정 실패 (Win32 오류 %d)',
            [Winapi.Windows.GetLastError]), 'SVC');
          AConfigIncomplete := True;
        end;
      end;

      if Length(AOptions.RestartDelaysMs) > 0 then
      begin
        var LActions: TArray<SC_ACTION>;
        SetLength(LActions, Length(AOptions.RestartDelaysMs));

        for var I := 0 to High(AOptions.RestartDelaysMs) do
        begin
          LActions[I].Type := SC_ACTION_RESTART;
          LActions[I].Delay := AOptions.RestartDelaysMs[I];
        end;

        var LFailure: SERVICE_FAILURE_ACTIONS;
        FillChar(LFailure, SizeOf(LFailure), 0);
        LFailure.dwResetPeriod := 86400;          // 하루가 지나면 실패 횟수를 잊는다
        LFailure.cActions := Length(LActions);
        LFailure.lpsaActions := @LActions[0];

        if not Winapi.WinSvc.ChangeServiceConfig2(LSvc, SERVICE_CONFIG_FAILURE_ACTIONS, @LFailure) then
        begin
          TLog.Instance.Warn(Format('복구 동작 설정 실패 (Win32 오류 %d)',
            [Winapi.Windows.GetLastError]), 'SVC');
          AConfigIncomplete := True;
        end;

        // 주의: 이 한 줄이 없으면 복구 동작이 크래시에만 걸린다. ExitCode <> 0 으로
        //   스스로 끝난 경우는 복구가 돌지 않아 「재시작하도록 해 뒀는데 안 살아난다」가 된다.
        var LFlag: SERVICE_FAILURE_ACTIONS_FLAG;
        // 주의: fFailureActionsOnNonCrashFailures 는 DWord 필드다(Boolean 프로퍼티가 아니다) —
        //   True 를 그대로 대입하면 E2010(형식 불일치)이 난다. 1/0 으로 대입한다.
        LFlag.fFailureActionsOnNonCrashFailures := 1;

        if not Winapi.WinSvc.ChangeServiceConfig2(LSvc, SERVICE_CONFIG_FAILURE_ACTIONS_FLAG, @LFlag) then
        begin
          TLog.Instance.Warn(Format('복구 동작 플래그 설정 실패 (Win32 오류 %d)',
            [Winapi.Windows.GetLastError]), 'SVC');
          AConfigIncomplete := True;
        end;
      end;

      if AOptions.PreShutdownMs > 0 then
      begin
        var LPre: SERVICE_PRESHUTDOWN_INFO;
        LPre.dwPreshutdownTimeout := AOptions.PreShutdownMs;

        if not Winapi.WinSvc.ChangeServiceConfig2(LSvc, SERVICE_CONFIG_PRESHUTDOWN_INFO, @LPre) then
        begin
          TLog.Instance.Warn(Format('프리셧다운 타임아웃 설정 실패 (Win32 오류 %d)',
            [Winapi.Windows.GetLastError]), 'SVC');
          AConfigIncomplete := True;
        end;
      end;

      // 주의: 이벤트 로그 소스 등록도 부가 설정이다(사양서 9절) — 실패해도 서비스 등록
      //   자체를 되돌리지 않는다. 등록하지 않으면 이벤트 뷰어가 "이 컴퓨터에
      //   이벤트 ID …에 대한 설명을 찾을 수 없습니다"를 덧붙일 뿐, 서비스 동작
      //   자체에는 영향이 없다.
      var LEventLogWin32: DWORD := 0;

      if not RegisterEventLogSource(AService.ServiceName, LEventLogWin32) then
      begin
        TLog.Instance.Warn(Format('이벤트 로그 소스 등록 실패 (Win32 오류 %d)',
          [LEventLogWin32]), 'SVC');
        AConfigIncomplete := True;
      end;

      try
        System.IOUtils.TDirectory.CreateDirectory(AService.DataDir);
        Result := SC_SVC_OK;
      except
        // 주의: TDirectory.CreateDirectory 는 실패를 예외로 알린다. 그런데 여기는
        //   CreateService 가 이미 성공한 뒤다 — 예외를 그대로 올리면 TService.Run
        //   에 except 가 없어(try..finally 뿐) 예외가 .fpr 까지 빠져나가, 서비스는
        //   등록된 채 종료 코드도 없이 VCL 예외 대화상자가 뜬다. 코드로 답한다.
        on E: Exception do
        begin
          TLog.Instance.Error(Format('데이터 폴더를 만들지 못했습니다: %s (%s: %s)',
            [AService.DataDir, E.ClassName, E.Message]), 'SVC');
          Result := SC_SVC_FAIL;
        end;
      end;
    finally
      Winapi.WinSvc.CloseServiceHandle(LSvc);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;
end;

class function TServiceInstaller.Uninstall(const AServiceName: string): Integer;
begin
  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil, SC_MANAGER_CONNECT);

  if LMgr = 0 then
  begin
    Exit(MapLastError);
  end;

  try
    { 주의: 도는 서비스는 먼저 멈춘다 — 그대로 지우면 삭제 「예약」만 되어 서비스가 계속 돌고, 곧이은 --install 이
      「이미 그 상태」로 끝나 재부팅 전까지 아무것도 설치되지 않았다. 이미 멈췄거나 멈추지 못해도 삭제는 시도한다. }
    TServiceControl.Stop(AServiceName);

    // 주의: 삭제 접근권 상수의 이름은 _DELETE 다(Winapi.Windows.pas:1927). DELETE 는
    //   다른 이름과 겹쳐 밑줄이 붙었다.
    var LSvc := Winapi.WinSvc.OpenService(LMgr, PChar(AServiceName), _DELETE);

    if LSvc = 0 then
    begin
      Exit(MapLastError);
    end;

    try
      if not Winapi.WinSvc.DeleteService(LSvc) then
      begin
        Exit(MapLastError);
      end;

      // 주의: 서비스 삭제는 이미 끝났다 — 이벤트 로그 키 정리 실패로 Uninstall 을 실패로
      //   되돌리지 않는다(등록 실패를 치명적으로 보지 않는 것과 같은 판단). 다만
      //   지우지 못하면 죽은 소스가 이벤트 뷰어에 남으므로 로그에는 남긴다.
      var LEventLogWin32: DWORD := 0;

      if not UnregisterEventLogSource(AServiceName, LEventLogWin32) then
      begin
        TLog.Instance.Warn(Format('이벤트 로그 소스 제거 실패 (Win32 오류 %d)',
          [LEventLogWin32]), 'SVC');
      end;

      Result := SC_SVC_OK;
    finally
      Winapi.WinSvc.CloseServiceHandle(LSvc);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;
end;

{$ENDREGION}

// 서비스의 lpBinaryPathName 을 읽는다. 못 읽으면 빈 문자열.
function QueryBinaryPath(const AMgr: SC_HANDLE; const AServiceName: string): string;
begin
  Result := '';

  var LSvc := Winapi.WinSvc.OpenService(AMgr, PChar(AServiceName), SERVICE_QUERY_CONFIG);

  if LSvc = 0 then
  begin
    Exit;
  end;

  try
    // 주의: 두 번 부른다 — 첫 호출은 실패하지만 필요한 바이트 수를 LNeeded 에 남긴다.
    var LNeeded: DWORD := 0;
    Winapi.WinSvc.QueryServiceConfig(LSvc, nil, 0, LNeeded);

    if LNeeded = 0 then
    begin
      Exit;
    end;

    var LBuf: TBytes;
    SetLength(LBuf, LNeeded);

    if Winapi.WinSvc.QueryServiceConfig(LSvc, PQueryServiceConfig(@LBuf[0]), LNeeded, LNeeded) then
    begin
      Result := string(PQueryServiceConfig(@LBuf[0])^.lpBinaryPathName);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LSvc);
  end;
end;

{$REGION 'TServiceControl'}

class function TServiceControl.List(const AExePath: string;
  out AResult: Integer): TArray<TServiceListItem>;
begin
  Result := nil;
  AResult := SC_SVC_OK;

  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil, SC_MANAGER_ENUMERATE_SERVICE);

  if LMgr = 0 then
  begin
    AResult := MapLastError;

    Exit;
  end;

  try
    // 주의: pcbBytesNeeded·lpServicesReturned·lpResumeHandle 은 Winapi.WinSvc.pas 선언에서
    //   var 파라미터가 아니라 LPDWORD(포인터) 형식이다 — 변수를 그냥 넘기면 E2033 이
    //   나므로 반드시 @ 로 주소를 넘긴다(QueryServiceConfig 의 pcbBytesNeeded 는
    //   반대로 진짜 var 라 @ 가 필요 없다 — 아래 QueryBinaryPath 참조).
    var LResume: DWORD := 0;
    // 주의: 한 번의 왕복(크기 조회 → 버퍼 채움)으로 전부 받지 못할 수 있다 — 두 호출
    //   사이에 서비스가 새로 등록되면 채움 호출도 ERROR_MORE_DATA 로 돌아온다.
    //   그 경우 이미 채운 배치는 버리지 않고 결과에 담은 뒤 LResume 으로 이어서
    //   받는다(루프). 매 회 크기를 다시 묻는 것이 최적은 아니지만, 목록이 짧고
    //   자주 부르는 명령이 아니므로 정확함을 우선한다.
    var LMoreData := True;

    while LMoreData do
    begin
      var LNeeded: DWORD := 0;
      var LCount: DWORD := 0;

      // 주의: 첫 호출은 버퍼가 0바이트라 실패가 정상이지만, 그 실패가 정말
      //   ERROR_MORE_DATA(필요한 크기를 알려 주는 정상 신호)인지 확인해야 한다.
      //   다른 오류(예: ACCESS_DENIED)를 그냥 넘기면 "서비스가 없다"와 "권한이
      //   없다"가 똑같이 빈 목록으로 보여 사람이 오진단한다.
      if not Winapi.WinSvc.EnumServicesStatusEx(LMgr, SC_ENUM_PROCESS_INFO, SERVICE_WIN32,
        SERVICE_STATE_ALL, nil, 0, @LNeeded, @LCount, @LResume, nil) then
      begin
        var LErr := Winapi.Windows.GetLastError;

        if LErr <> ERROR_MORE_DATA then
        begin
          TLog.Instance.Warn(Format('서비스 목록 크기 조회 실패 (Win32 오류 %d)', [LErr]), 'SVC');

          // 주의: 로그는 명령 모드에서 운영자가 보는 콘솔이 아니다 — 코드로도 알린다.
          //   MapWin32Error 를 쓰는 것은 위 Warn 이 이미 GetLastError 를 덮었기 때문이다.
          AResult := MapWin32Error(LErr);

          Exit;
        end;
      end;

      if LNeeded = 0 then
      begin
        Exit;
      end;

      var LBuf: TBytes;
      SetLength(LBuf, LNeeded);

      LMoreData := not Winapi.WinSvc.EnumServicesStatusEx(LMgr, SC_ENUM_PROCESS_INFO, SERVICE_WIN32,
        SERVICE_STATE_ALL, @LBuf[0], LNeeded, @LNeeded, @LCount, @LResume, nil);

      if LMoreData then
      begin
        var LErr := Winapi.Windows.GetLastError;

        if LErr <> ERROR_MORE_DATA then
        begin
          TLog.Instance.Warn(Format('서비스 목록 조회 실패 (Win32 오류 %d)', [LErr]), 'SVC');
          AResult := MapWin32Error(LErr);

          Exit;
        end;
      end;

      var LEntries := LPENUM_SERVICE_STATUS_PROCESS(@LBuf[0]);

      for var I := 0 to Integer(LCount) - 1 do
      begin
        var LEntry := LPENUM_SERVICE_STATUS_PROCESS(PByte(LEntries) +
          I * SizeOf(ENUM_SERVICE_STATUS_PROCESS))^;
        var LName := string(LEntry.lpServiceName);
        var LBinary := QueryBinaryPath(LMgr, LName);

        // 주의: 바이너리 경로는 "C:\...\app.exe" --service --instance=a 형태다 — 따옴표가
        //   있을 수도 없을 수도 있으므로 둘 다 본다. 대소문자는 무시한다.
        // 주의: 따옴표 없는 쪽 StartsText 는 "…\ServiceDemo.exe.bak" 같은 것도 우연히
        //   맞아떨어지고, ParamStr(0) 이 짧은 경로(PROGRA~1)로 오면 아무것도 못
        //   맞힌다 — 지금은 두 경우 다 드물다고 보고 정규화하지 않는다.
        if not (System.StrUtils.StartsText('"' + AExePath + '"', LBinary)
          or System.StrUtils.StartsText(AExePath, LBinary)) then
        begin
          Continue;
        end;

        var LItem: TServiceListItem;
        LItem.ServiceName := LName;
        LItem.DisplayName := string(LEntry.lpDisplayName);
        LItem.BinaryPath := LBinary;
        LItem.State := LEntry.ServiceStatus.dwCurrentState;
        LItem.Pid := LEntry.ServiceStatus.dwProcessId;

        // 주의: 서비스 수가 짧으므로(수십 개 안팎) 매 반복 재할당을 감수하고 읽기 쉬움을
        //   택한다 — 수백 단위라면 SetLength 로 미리 잡고 인덱스로 채우는 편이 낫다.
        Result := Result + [LItem];
      end;
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;
end;

class function TServiceControl.Query(const AServiceName: string;
  out AItem: TServiceListItem): Integer;
begin
  AItem := Default(TServiceListItem);
  AItem.ServiceName := AServiceName;

  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil, SC_MANAGER_CONNECT);

  if LMgr = 0 then
  begin
    Exit(MapLastError);
  end;

  try
    // 주의: QueryServiceStatusEx 만 부르므로 SERVICE_QUERY_STATUS 하나면 된다.
    //   SERVICE_QUERY_CONFIG 까지 달라고 하면, 그것을 내주지 않는 SD 를 가진
    //   서비스에서 --status 가 이유 없이 「권한 없음」으로 실패한다.
    var LSvc := Winapi.WinSvc.OpenService(LMgr, PChar(AServiceName), SERVICE_QUERY_STATUS);

    if LSvc = 0 then
    begin
      Exit(MapLastError);
    end;

    try
      var LStatus: SERVICE_STATUS_PROCESS;
      var LNeeded: DWORD := 0;

      if not Winapi.WinSvc.QueryServiceStatusEx(LSvc, SC_STATUS_PROCESS_INFO,
        LPBYTE(@LStatus), SizeOf(LStatus), LNeeded) then
      begin
        Exit(MapLastError);
      end;

      AItem.State := LStatus.dwCurrentState;
      AItem.Pid := LStatus.dwProcessId;
      Result := SC_SVC_OK;
    finally
      Winapi.WinSvc.CloseServiceHandle(LSvc);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;
end;

class function TServiceControl.Restart(const AServiceName: string; ATimeoutMs: Cardinal): Integer;
begin
  Result := Stop(AServiceName, ATimeoutMs);

  // 이미 멈춰 있던 것은 오류가 아니다 — 그대로 시작으로 간다.
  if not (Result in [SC_SVC_OK, SC_SVC_ALREADY]) then
  begin
    Exit;
  end;

  Result := Start(AServiceName, ATimeoutMs);
end;

class function TServiceControl.Start(const AServiceName: string; ATimeoutMs: Cardinal): Integer;
begin
  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil, SC_MANAGER_CONNECT);

  if LMgr = 0 then
  begin
    Exit(MapLastError);
  end;

  try
    // 상태 폴링은 WaitForState 가 자기 핸들로 한다 — 여기는 시작 권리만 있으면 된다.
    var LSvc := Winapi.WinSvc.OpenService(LMgr, PChar(AServiceName), SERVICE_START);

    if LSvc = 0 then
    begin
      Exit(MapLastError);
    end;

    try
      var LArgs: PChar := nil;

      if not Winapi.WinSvc.StartService(LSvc, 0, LArgs) then
      begin
        // 이미 돌고 있으면 ALREADY 로 돌아간다.
        Exit(MapLastError);
      end;
    finally
      Winapi.WinSvc.CloseServiceHandle(LSvc);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;

  Result := WaitForState(AServiceName, SERVICE_RUNNING, ATimeoutMs);
end;

class function TServiceControl.Stop(const AServiceName: string; ATimeoutMs: Cardinal): Integer;
begin
  var LMgr := Winapi.WinSvc.OpenSCManager(nil, nil, SC_MANAGER_CONNECT);

  if LMgr = 0 then
  begin
    Exit(MapLastError);
  end;

  try
    // 상태 폴링은 WaitForState 가 자기 핸들로 한다 — 여기는 정지 권리만 있으면 된다.
    var LSvc := Winapi.WinSvc.OpenService(LMgr, PChar(AServiceName), SERVICE_STOP);

    if LSvc = 0 then
    begin
      Exit(MapLastError);
    end;

    try
      var LStatus: TServiceStatus;
      FillChar(LStatus, SizeOf(LStatus), 0);

      if not Winapi.WinSvc.ControlService(LSvc, SERVICE_CONTROL_STOP, LStatus) then
      begin
        // 이미 멈춰 있으면 ERROR_SERVICE_NOT_ACTIVE → ALREADY.
        Exit(MapLastError);
      end;
    finally
      Winapi.WinSvc.CloseServiceHandle(LSvc);
    end;
  finally
    Winapi.WinSvc.CloseServiceHandle(LMgr);
  end;

  Result := WaitForState(AServiceName, SERVICE_STOPPED, ATimeoutMs);
end;

class function TServiceControl.StopBackground(const AServiceName: string; ATimeoutMs: Cardinal): Integer;
begin
  var LName := SCBackgroundStopEventName(AServiceName);
  var LEvent := Winapi.Windows.OpenEvent(EVENT_MODIFY_STATE, False, PChar(LName));

  if LEvent = 0 then
  begin
    var LErr := Winapi.Windows.GetLastError;

    // 주의: ERROR_FILE_NOT_FOUND 는 「그런 이름의 커널 객체가 없다」다 — SCM 의
    //   ERROR_SERVICE_DOES_NOT_EXIST 와 같은 자리에 대응시킨다. HandleCommand 의
    //   --stop 이 이 코드를 보고서야 「서비스도 백그라운드도 없다」로 최종 판단한다.
    if LErr = ERROR_FILE_NOT_FOUND then
    begin
      Exit(SC_SVC_NOT_FOUND);
    end;

    Exit(MapWin32Error(LErr));
  end;

  try
    if not Winapi.Windows.SetEvent(LEvent) then
    begin
      Exit(MapLastError);
    end;
  finally
    Winapi.Windows.CloseHandle(LEvent);
  end;

  // 주의: 신호는 줬다 — 실제로 멈췄는지는 이름 있는 이벤트가 사라지는 것으로 잰다
  //   (인터페이스 XML doc 의 remarks 참조).
  var LDeadline := Winapi.Windows.GetTickCount64 + ATimeoutMs;

  while Winapi.Windows.GetTickCount64 < LDeadline do
  begin
    var LCheck := Winapi.Windows.OpenEvent(SYNCHRONIZE, False, PChar(LName));

    if LCheck = 0 then
    begin
      Exit(SC_SVC_OK);
    end;

    Winapi.Windows.CloseHandle(LCheck);
    Winapi.Windows.Sleep(200);
  end;

  Result := SC_SVC_TIMEOUT;
end;

{$ENDREGION}

// GetCommandLine 원본에서 실행 파일 이름(argv[0])만 걷어낸다.
//
// 주의: ParamStr 로 인자를 다시 모아 공백으로 이어 붙이면 안 된다 — ParamStr 은 이미
//   언쿼트된 값을 주므로, 값 안에 공백이 있던 인자(예:
//   --display="SC 서비스 데모 (서울)")는 여러 토큰으로 쪼개진다. 그래서 이 함수는
//   CommandLineToArgvW 의 이스케이프 규칙을 다시 구현하는 대신, 원본 문자열에서
//   맨 앞의 실행 파일 이름만 걷어내고 나머지는 손대지 않는다.
function StripModuleName(const ARaw: string): string;
begin
  var LIndex := 1;

  if (LIndex <= Length(ARaw)) and (ARaw[LIndex] = '"') then
  begin
    // 따옴표로 감싼 경로 — 닫는 따옴표까지가 실행 파일 이름이다.
    Inc(LIndex);

    while (LIndex <= Length(ARaw)) and (ARaw[LIndex] <> '"') do
    begin
      Inc(LIndex);
    end;

    Inc(LIndex);
  end
  else
  begin
    // 따옴표 없는 경로 — 첫 공백까지가 실행 파일 이름이다.
    while (LIndex <= Length(ARaw)) and (ARaw[LIndex] <> ' ') do
    begin
      Inc(LIndex);
    end;
  end;

  Result := Trim(Copy(ARaw, LIndex, MaxInt));
end;

{$REGION 'TServiceElevate'}

class function TServiceElevate.IsElevated: Boolean;
begin
  var LSid: PSID := nil;

  if not Winapi.Windows.AllocateAndInitializeSid(SC_SECURITY_NT_AUTHORITY, 2,
    SECURITY_BUILTIN_DOMAIN_RID, DOMAIN_ALIAS_RID_ADMINS, 0, 0, 0, 0, 0, 0, LSid) then
  begin
    Exit(False);
  end;

  try
    var LMember: BOOL := False;

    if not CheckTokenMembership(0, LSid, LMember) then
    begin
      Exit(False);
    end;

    Result := LMember;
  finally
    Winapi.Windows.FreeSid(LSid);
  end;
end;

class function TServiceElevate.Relaunch(out AExitCode: Integer; out AWin32Error: DWORD): Boolean;
begin
  AExitCode := SC_SVC_ACCESS_DENIED;
  AWin32Error := 0;

  // 주의: ParamStr 로 인자를 다시 모아 공백으로 이어 붙이지 않는다 — 원본은
  //   GetCommandLine 에서 실행 파일 이름만 걷어내 그대로 쓴다(위 StripModuleName 참조).
  var LArgs := StripModuleName(Winapi.Windows.GetCommandLine);

  // 주의: 이 표식이 없으면 승격이 거부됐을 때 자식이 다시 같은 관문을 타 UAC 창이
  //   무한히 뜬다.
  LArgs := Trim(LArgs + ' --elevated');

  var LInfo: TShellExecuteInfo;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(LInfo);

  // 주의: SEE_MASK_NO_CONSOLE 은 「새 콘솔을 만들지 말고 부모 것을 쓰라」는 요청이다.
  //   먹히면 자식의 출력이 부모 콘솔에 그대로 보이고 창이 번쩍이지도 않는다.
  //   다만 승격은 무결성 경계를 넘고 프로세스를 만드는 것은 AppInfo 서비스라,
  //   실제로 물려받는지는 보장되지 않는다 — 이 머신은 UAC 가 고장 나 있어 실측하지
  //   못했다. 그래서 이 플래그에 기대지 않고, 자식이 남기는 표식 파일
  //   (ElevatedNoticePath)로 통지를 따로 건넨다.
  LInfo.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NO_CONSOLE;
  // 콘솔 창을 주인으로 준다 — 없으면 동의 대화상자가 임자 없이 떠 콘솔 뒤로 숨을 수 있다.
  LInfo.Wnd := Winapi.Windows.GetConsoleWindow;
  LInfo.lpVerb := 'runas';
  LInfo.lpFile := PChar(ParamStr(0));
  LInfo.lpParameters := PChar(LArgs);
  LInfo.nShow := SW_SHOWNORMAL;

  if not Winapi.ShellAPI.ShellExecuteEx(@LInfo) then
  begin
    // 주의: 사용자가 UAC 를 거부하면 ERROR_CANCELLED(1223) — 그 외 번호는 다른 원인
    //   (셸 연결이 깨졌거나 AppInfo 서비스가 죽은 등)이라 같은 문장으로 뭉개면
    //   호출자가 오진단한다. 판단은 HandleCommand 가 AWin32Error 로 한다.
    AWin32Error := Winapi.Windows.GetLastError;
    Exit(False);
  end;

  // 주의: SEE_MASK_NOCLOSEPROCESS 를 줘도 새 프로세스가 뜨지 않으면(기존 인스턴스로
  //   합쳐지는 셸 연결 등) hProcess 가 0으로 돌아온다 — 그 상태로 WaitForSingleObject
  //   를 부르면 WAIT_FAILED 가 곧바로 나오는데, 반환값을 안 보면 "성공"으로 보인다.
  //   여기서 남는 GetLastError 는 신뢰할 수 없어(직전 API 호출이 성공이었다) 0 으로 둔다.
  if LInfo.hProcess = 0 then
  begin
    Exit(False);
  end;

  try
    if Winapi.Windows.WaitForSingleObject(LInfo.hProcess, INFINITE) <> WAIT_OBJECT_0 then
    begin
      AWin32Error := Winapi.Windows.GetLastError;
      Exit(False);
    end;

    var LCode: DWORD := 0;

    // 주의: 반환값을 버리면 안 된다 — LCode 는 0으로 미리 채워 둬서, 이 호출이
    //   실패해도 "종료 코드 0(성공)" 으로 잘못 읽힌다.
    if not Winapi.Windows.GetExitCodeProcess(LInfo.hProcess, LCode) then
    begin
      AWin32Error := Winapi.Windows.GetLastError;
      Exit(False);
    end;

    AExitCode := Integer(LCode);
    Result := True;
  finally
    Winapi.Windows.CloseHandle(LInfo.hProcess);
  end;
end;

{$ENDREGION}

const
  // 승격된 자식이 부모에게 문장을 건네는 통로. 인스턴스 데이터 폴더에 둔다.
  SC_ELEVATED_NOTICE_FILE = 'elevated-notice.txt';

function ElevatedNoticePath(AService: TService): string;
begin
  Result := System.IOUtils.TPath.Combine(AService.DataDir, SC_ELEVATED_NOTICE_FILE);
end;

procedure DeleteElevatedNotice(const APath: string);
begin
  try
    if System.IOUtils.TFile.Exists(APath) then
    begin
      System.IOUtils.TFile.Delete(APath);
    end;
  except
    // 못 지워도 해가 없다 — 낡은 표식은 ReadElevatedNotice 의 시각 비교가 걸러 낸다.
    // (표준 사용자인 부모가 관리자 자식이 만든 파일을 못 지우는 경우가 여기다.)
    on E: Exception do
    begin
      TLog.Instance.Debug(Format('승격 표식을 지우지 못했습니다: %s: %s',
        [E.ClassName, E.Message]), 'SVC');
    end;
  end;
end;

// 승격된 자식이 남긴 줄을 읽어 온다. 없거나 낡았으면 빈 배열.
//
// 주의: 「지웠는지」에 기대지 않는다 — 표준 사용자인 부모는 관리자 자식이 만든 파일을
//   지우지 못할 수 있다. 자식을 띄운 시각보다 새것인가로 가른다(파일 시각과 Now 의
//   눈금이 어긋날 수 있어 2초를 무른다 — 낡은 표식은 그보다 훨씬 오래된 것이다).
function ReadElevatedNotice(const APath: string; ALaunchedAt: TDateTime): TArray<string>;
begin
  Result := nil;

  try
    if not System.IOUtils.TFile.Exists(APath) then
    begin
      Exit;
    end;

    if System.IOUtils.TFile.GetLastWriteTime(APath) <
      System.DateUtils.IncSecond(ALaunchedAt, -2) then
    begin
      Exit;
    end;

    var LText := System.IOUtils.TFile.ReadAllText(APath, TEncoding.UTF8);

    for var LLine in LText.Split([sLineBreak, #10]) do
    begin
      if LLine.Trim <> '' then
      begin
        Result := Result + [LLine.TrimRight];
      end;
    end;
  except
    // 주의: TEncoding.UTF8 은 잘못된 바이트 하나에 파일 전체를 버린다(EEncodingError).
    //   표식을 못 읽는 것은 명령의 실패가 아니다 — 안내가 없어질 뿐이라 여기서 끊는다.
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('승격 표식을 읽지 못했습니다: %s (%s: %s)',
        [APath, E.ClassName, E.Message]), 'SVC');
    end;
  end;
end;

// 명령의 출력 한 줄.
//
// 주의: 승격된 자식일 때는 표식 파일에도 남긴다. 자식의 콘솔은 자식과 함께 닫혀
//   사라지므로 부모에게는 종료 코드밖에 남지 않는데, 그것만으로는 「부가 설정이
//   일부 실패한 설치」와 「온전한 설치」가 구별되지 않는다(양쪽 다 0). 부모가
//   HandleCommand 의 승격 갈래에서 이 파일을 읽어 자기 콘솔로 옮긴다.
procedure CommandOut(AService: TService; const AText: string);
begin
  AService.WriteOut(AText);

  if not TCommandLine.Instance.HasFlag('elevated') then
  begin
    Exit;
  end;

  try
    System.IOUtils.TFile.AppendAllText(ElevatedNoticePath(AService), AText + sLineBreak,
      TEncoding.UTF8);
  except
    // 표식은 편의일 뿐이다 — 못 남겨도 명령 자체는 계속한다(종료 코드는 그대로 간다).
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('승격 표식을 남기지 못했습니다: %s: %s',
        [E.ClassName, E.Message]), 'SVC');
    end;
  end;
end;

// 주의: 고정폭 열을 실제로 고정폭으로 만든다. Format('%-28s') 은 채우기만 하고 자르지
//   않아, 28자를 넘는 이름 하나가 뒤 열을 전부 밀어 낸다 — 고정폭으로 읽는 쪽
//   (verify-stage1.ps1 의 Substring 파서)은 그것을 알아채지 못하고 조용히 잘못 판다.
function FitColumn(const AText: string; AWidth: Integer): string;
begin
  if Length(AText) <= AWidth then
  begin
    Exit(AText.PadRight(AWidth));
  end;

  Result := Copy(AText, 1, AWidth - 1) + '…';
end;

function HandleCommand(AService: TService): Integer;

  // 주의: 관리자 권한으로 자신을 다시 실행하고, 종료 코드와 자식이 남긴 안내 문장을
  //   그대로 옮겨 반환한다. install/uninstall/start/restart 앞의 공통 관문과
  //   --stop 이 「진짜 서비스인데 권한이 없다」로 판명된 뒤에 쓰는 재승격이
  //   똑같은 절차라 함수로 뺐다(중복 두 벌을 만들지 않는다).
  function RelaunchElevatedAndReport: Integer;
  begin
    var LChildCode := 0;
    var LWin32Error: DWORD := 0;
    var LNoticePath := ElevatedNoticePath(AService);

    // 지난 실행이 남긴 표식을 미리 치운다(못 지워도 아래 시각 비교가 가른다).
    DeleteElevatedNotice(LNoticePath);

    var LLaunchedAt := Now;

    if not TServiceElevate.Relaunch(LChildCode, LWin32Error) then
    begin
      // ERROR_CANCELLED 만 「거부」다 — 그 외 번호를 같은 문장으로 뭉개면
      // 셸 연결이 깨졌거나 AppInfo 서비스가 죽은 경우를 오진단하게 된다.
      if LWin32Error = ERROR_CANCELLED then
      begin
        CommandOut(AService, '관리자 권한이 필요합니다 — 승격이 거부되었습니다.');
      end
      else
      if LWin32Error = 0 then
      begin
        CommandOut(AService, '관리자 권한으로 다시 실행하지 못했습니다.');
      end
      else
      begin
        CommandOut(AService, Format('관리자 권한으로 다시 실행하지 못했습니다 (Win32 오류 %d).',
          [LWin32Error]));
      end;

      Exit(SC_SVC_ACCESS_DENIED);
    end;

    CommandOut(AService, Format('관리자 권한으로 다시 실행했습니다 (종료 코드 %d).', [LChildCode]));

    // 주의: 자식이 남긴 문장을 부모 콘솔로 옮긴다. 이것이 없으면 「부가 설정이 일부
    //   적용되지 않았습니다」 같은 통지가 자식 콘솔과 함께 사라지고, 종료 코드는
    //   양쪽 다 0 이라 온전한 설치와 구별할 길이 없다.
    for var LLine in ReadElevatedNotice(LNoticePath, LLaunchedAt) do
    begin
      AService.WriteOut(LLine);
    end;

    DeleteElevatedNotice(LNoticePath);

    Result := LChildCode;
  end;

begin
  // 주의: 지난 명령이 남긴 코드를 물려받지 않게 먼저 지운다 — 실패 갈래에서 붙잡히지
  //   않은 오류를 옛 번호로 설명하면 사람을 엉뚱한 데로 보낸다.
  ClearLastWin32;

  var LCmd := TCommandLine.Instance;

  // 주의: 승격된 자식은 표식을 빈 채로 시작한다. CommandOut 은 덧붙이기만 하고
  //   지우는 것은 부모뿐인데, 표준 사용자인 부모는 관리자 자식이 만든 파일을 지우지
  //   못할 수 있다(DeleteElevatedNotice 주석 참조). 그러면 지난 실행의 문장이 그대로
  //   쌓이고, 시각 판정은 파일 하나 단위라 지난 실행분까지 함께 새것으로 읽힌다 —
  //   멀쩡히 끝난 설치 뒤에 「일부 부가 설정이 적용되지 않았습니다」가 다시 찍힌다.
  //   진실을 전하려고 만든 통로가 거짓을 전하는 자리라, 싱크가 아니라 소스에서 끊는다.
  if LCmd.HasFlag('elevated') then
  begin
    DeleteElevatedNotice(ElevatedNoticePath(AService));
  end;

  // --status·--list 는 읽기만 하므로 승격이 필요 없다. 그 외 SCM 변경 명령은
  // 관리자 권한이 없으면 여기서 스스로 승격해 다시 띄운다.
  // 주의: --stop 은 여기 없다 — 백그라운드 정지는 관리자 권한이 필요 없어야 한다
  //   (사양서 15.5절). 미리 승격부터 하면 그 설계를 이 자리가 조용히 뒤집는다.
  //   대신 아래 --stop 분기가 SCM 을 먼저 보고, 「진짜 서비스인데 권한이 없다」로
  //   판명된 뒤에야 RelaunchElevatedAndReport 를 부른다.
  var LNeedsAdmin := LCmd.HasFlag('install') or LCmd.HasFlag('uninstall')
    or LCmd.HasFlag('start') or LCmd.HasFlag('restart');

  if LNeedsAdmin and not TServiceElevate.IsElevated and not LCmd.HasFlag('elevated') then
  begin
    Exit(RelaunchElevatedAndReport);
  end;

  if LCmd.HasFlag('install') then
  begin
    var LOptions := Default(TServiceInstallOptions);
    LOptions.Instance := AService.Instance;
    LOptions.DisplayName := LCmd.GetValue('display');
    LOptions.Description := LCmd.GetValue('description', AService.Description);
    LOptions.ExtraArgs := LCmd.GetValue('args');
    LOptions.PreShutdownMs := 60000;
    LOptions.RestartDelaysMs := [5000, 30000, 300000];
    LOptions.StartType := ParseStartType(LCmd.GetValue('start-type'), sstAutoDelayed);

    var LConfigIncomplete := False;
    Result := TServiceInstaller.Install(AService, LOptions, LConfigIncomplete);
    var LMsg := DescribeResult('설치', AService.ServiceName, Result, LastWin32);

    // 등록 자체는 성공했지만 설명·지연 시작·복구 동작·프리셧다운 중 하나가 빠졌다 —
    // 로그에는 이미 남았으나 그것만으로는 「성공」줄에 가려 아무도 모른다.
    if (Result = SC_SVC_OK) and LConfigIncomplete then
    begin
      LMsg := LMsg + ' (일부 부가 설정이 적용되지 않았습니다 — 로그를 확인하십시오.)';
    end;

    CommandOut(AService, LMsg);

    Exit;
  end;

  if LCmd.HasFlag('uninstall') then
  begin
    Result := TServiceInstaller.Uninstall(AService.ServiceName);
    CommandOut(AService, DescribeResult('제거', AService.ServiceName, Result, LastWin32));

    Exit;
  end;

  if LCmd.HasFlag('start') then
  begin
    Result := TServiceControl.Start(AService.ServiceName);
    CommandOut(AService, DescribeResult('시작', AService.ServiceName, Result, LastWin32));

    Exit;
  end;

  if LCmd.HasFlag('stop') then
  begin
    Result := TServiceControl.Stop(AService.ServiceName);

    // 주의: SCM 에 그런 서비스가 없으면 백그라운드로 도는 것을 찾는다 — 사용자는
    //   동사 하나(--stop)만 기억하면 된다. 어느 경로로 멈췄는지는 문장으로 밝힌다.
    if Result = SC_SVC_NOT_FOUND then
    begin
      var LBgResult := TServiceControl.StopBackground(AService.ServiceName);

      if LBgResult = SC_SVC_OK then
      begin
        CommandOut(AService, Format('백그라운드 프로세스를 정지시켰습니다: %s', [AService.ServiceName]));

        Exit(SC_SVC_OK);
      end;

      if LBgResult <> SC_SVC_NOT_FOUND then
      begin
        CommandOut(AService, DescribeResult('정지', AService.ServiceName, LBgResult, LastWin32));

        Exit(LBgResult);
      end;

      // 서비스도 백그라운드 프로세스도 없다 — 원래의 SCM 결과(NOT_FOUND)를 알린다.
      CommandOut(AService, DescribeResult('정지', AService.ServiceName, Result, LastWin32));

      Exit(Result);
    end;

    // 주의: --stop 은 사전 승격 대상에서 뺐다(위 LNeedsAdmin 참조) — 백그라운드
    //   정지는 관리자 권한이 필요 없어야 하기 때문이다. 그래서 「진짜 서비스인데
    //   권한이 없다」로 판명된 지금에야 승격을 시도한다.
    if (Result = SC_SVC_ACCESS_DENIED) and not TServiceElevate.IsElevated and not LCmd.HasFlag('elevated') then
    begin
      Exit(RelaunchElevatedAndReport);
    end;

    CommandOut(AService, DescribeResult('정지', AService.ServiceName, Result, LastWin32));

    Exit(Result);
  end;

  if LCmd.HasFlag('restart') then
  begin
    Result := TServiceControl.Restart(AService.ServiceName);
    CommandOut(AService, DescribeResult('재시작', AService.ServiceName, Result, LastWin32));

    Exit;
  end;

  if LCmd.HasFlag('status') then
  begin
    var LItem: TServiceListItem;
    Result := TServiceControl.Query(AService.ServiceName, LItem);

    if Result = SC_SVC_OK then
    begin
      CommandOut(AService, Format('%s  %s  PID %d',
        [AService.ServiceName, StateToText(LItem.State), LItem.Pid]));
    end
    else
    begin
      CommandOut(AService, DescribeResult('상태 조회', AService.ServiceName, Result, LastWin32));
    end;

    Exit;
  end;

  if LCmd.HasFlag('list') then
  begin
    var LListCode := SC_SVC_OK;
    var LItems := TServiceControl.List(ParamStr(0), LListCode);

    // 주의: 빈 배열은 「없다」가 아니다 — SCM 을 열지 못했거나 열거가 거부돼도 빈
    //   배열이 온다. 먼저 코드를 본다. 이것이 없던 동안 --list 는 권한 없음을
    //   「등록된 서비스 없음 + 종료 코드 0」으로 답했고, 자동화가 바로 그 코드로
    //   분기한다.
    if LListCode <> SC_SVC_OK then
    begin
      CommandOut(AService, DescribeResult('목록 조회', ParamStr(0), LListCode, LastWin32));

      Exit(LListCode);
    end;

    if Length(LItems) = 0 then
    begin
      CommandOut(AService, '이 실행 파일로 등록된 서비스가 없습니다.');

      Exit(SC_SVC_OK);
    end;

    // 주의: 열 너비는 문자 수다 — 한글은 콘솔에서 폭이 두 배라 눈으로는 어긋나 보이지만,
    //   고정폭으로 읽는 쪽과는 이쪽이 맞는다. 넘치면 FitColumn 이 잘라 폭을 지킨다.
    CommandOut(AService, Format('%s %s %s %s',
      [FitColumn('이름', 28), FitColumn('표시 이름', 28), FitColumn('상태', 10), 'PID']));

    for var LItem in LItems do
    begin
      CommandOut(AService, Format('%s %s %s %d',
        [FitColumn(LItem.ServiceName, 28), FitColumn(LItem.DisplayName, 28),
         FitColumn(StateToText(LItem.State), 10), LItem.Pid]));
    end;

    Exit(SC_SVC_OK);
  end;

  CommandOut(AService, '알 수 없는 명령입니다.');
  Result := SC_SVC_FAIL;
end;

initialization
  SCSetServiceCommandProc(HandleCommand);

end.
