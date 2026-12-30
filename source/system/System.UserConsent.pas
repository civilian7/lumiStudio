/// <summary>
///   Static wrapper that verifies the user's identity with Windows Hello (fingerprint, face, PIN). Use it to get the
///   user's consent by biometrics instead of password entry or login. Internally it connects the WinRT
///   UserConsentVerifier to a desktop window handle (HWND) through IUserConsentVerifierInterop, waits with an STA
///   message pump until the consent dialog ends, and returns the result synchronously.
///   The Delphi RTL does not provide the IUserConsentVerifierInterop binding, so this unit declares it itself.
/// </summary>
unit System.UserConsent;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>Availability of Windows Hello user consent.</summary>
  TUserConsentAvailability = (
    ucaAvailable,
    ucaDeviceNotPresent,
    ucaNotConfigured,
    ucaDisabledByPolicy,
    ucaDeviceBusy,
    ucaNotSupported
  );

  /// <summary>Result of the Windows Hello user consent verification.</summary>
  TUserConsentResult = (
    ucrVerified,
    ucrDeviceNotPresent,
    ucrNotConfigured,
    ucrDisabledByPolicy,
    ucrDeviceBusy,
    ucrRetriesExhausted,
    ucrCanceled,
    ucrNotSupported,
    ucrError
  );

  /// <summary>TUserConsentAvailability string/test helper.</summary>
  TUserConsentAvailabilityHelper = record helper for TUserConsentAvailability
    /// <summary>Returns the Windows Hello user consent availability as a lowercase string. Other values return
/// 'not-supported'.</summary>
    function ToString: string;
    /// <summary>Whether it is ucaAvailable.</summary>
    function IsAvailable: Boolean;
  end;

  /// <summary>TUserConsentResult string/test helper.</summary>
  TUserConsentResultHelper = record helper for TUserConsentResult
    /// <summary>Returns the Windows Hello user consent verification result as a lowercase string. Other values return
/// 'error'.</summary>
    function ToString: string;
    /// <summary>Whether it is ucrVerified (authentication succeeded).</summary>
    function IsVerified: Boolean;
  end;

  /// <summary>Static wrapper for Windows Hello user consent verification.</summary>
  TUserConsent = class
  public
    /// <summary>Checks whether Windows Hello consent can be used on the current device/user. Returns ucaNotSupported on
    ///   an unsupported OS or when initialization fails (does not raise an exception).</summary>
    class function CheckAvailability: TUserConsentAvailability;
    /// <summary>Shorthand for CheckAvailability = ucaAvailable.</summary>
    class function IsAvailable: Boolean;
    /// <summary>Shows the Windows Hello dialog and obtains the user's consent (fingerprint, face, PIN). Waits until the
    ///   dialog ends (the message pump keeps running). ucrVerified on success.</summary>
    /// <param name="AMessage">Text to show in the dialog (e.g. '로그인하려면 인증하세요').</param>
    /// <param name="AWindow">Window handle to attach the consent dialog to. 0 means the dialog owner window
    /// (System.DialogOwner), and if there is none, the active window.</param>
    /// <returns>Verification result. Unsupported/error gives ucrNotSupported/ucrError.</returns>
    class function Verify(const AMessage: string; AWindow: HWND = 0): TUserConsentResult;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DialogOwner,
  Winapi.Messages,
  Winapi.WinRT,
  System.Win.WinRT,
  Winapi.CommonTypes,
  Winapi.Security.Credentials;
{$ENDREGION}

const
  // Windows.Foundation.IAsyncOperation`1<...UI.UserConsentVerificationResult> 의 IID.
  // interop 의 RequestVerificationForWindowAsync 에 riid 로 넘긴다.
  IID_IAsyncOp_VerificationResult: TGUID = '{FD596FFD-2318-558F-9DBE-D21DF43764A5}';

  // Winapi.Windows 에 선언돼 있지 않아 직접 정의한다(MsgWaitForMultipleObjectsEx 플래그).
  MWMO_INPUTAVAILABLE = $0004;

type
  /// <summary>Windows Hello 데스크톱 연동 인터페이스. RTL 미제공이라 직접 선언한다. HWND 를
  ///   동의 다이얼로그에 연결해 클래식 Win32 앱에서도 정상 표시되게 한다.</summary>
  IUserConsentVerifierInterop = interface(IInspectable)
    ['{39E050C3-4E74-441A-8DC0-B81104DF949C}']
    function RequestVerificationForWindowAsync(appWindow: HWND; message: HSTRING;
      const riid: TGUID;
      out asyncOperation: IAsyncOperation_1__UI_UserConsentVerificationResult): HRESULT; stdcall;
  end;

  /// <summary>검증 async 완료 콜백. 결과를 필드에 담고 완료 플래그를 세운다. 수명은 인터페이스
  ///   참조로 관리하고(호출측이 IInterface 로 보유) 객체 참조로는 읽기만 한다.</summary>
  TVerifyHandler = class(TInterfacedObject, AsyncOperationCompletedHandler_1__UI_UserConsentVerificationResult)
  private
    FDone: Boolean;
    FStatus: AsyncStatus;
    FValue: UI_UserConsentVerificationResult;
  public
    procedure Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerificationResult;
      AStatus: AsyncStatus); safecall;
    property Done: Boolean read FDone;
    property Status: AsyncStatus read FStatus;
    property Value: UI_UserConsentVerificationResult read FValue;
  end;

  /// <summary>가용성 async 완료 콜백.</summary>
  TAvailHandler = class(TInterfacedObject, AsyncOperationCompletedHandler_1__UI_UserConsentVerifierAvailability)
  private
    FDone: Boolean;
    FStatus: AsyncStatus;
    FValue: UI_UserConsentVerifierAvailability;
  public
    procedure Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerifierAvailability;
      AStatus: AsyncStatus); safecall;
    property Done: Boolean read FDone;
    property Status: AsyncStatus read FStatus;
    property Value: UI_UserConsentVerifierAvailability read FValue;
  end;

{$REGION 'Handlers'}
procedure TVerifyHandler.Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerificationResult;
  AStatus: AsyncStatus); safecall;
begin
  FStatus := AStatus;
  if AStatus = AsyncStatus.Completed then
  begin
    FValue := asyncInfo.GetResults;
  end;

  FDone := True;
end;

procedure TAvailHandler.Invoke(asyncInfo: IAsyncOperation_1__UI_UserConsentVerifierAvailability;
  AStatus: AsyncStatus); safecall;
begin
  FStatus := AStatus;
  if AStatus = AsyncStatus.Completed then
  begin
    FValue := asyncInfo.GetResults;
  end;

  FDone := True;
end;
{$ENDREGION}

{$REGION 'Await pump'}
/// <summary>STA 메시지 펌프. WinRT 완료 콜백이 STA 스레드에서 디스패치되고 Windows Hello
///   다이얼로그도 메시지를 필요로 하므로, 완료될 때까지 메시지를 돌린다.</summary>
procedure PumpUntil(const AIsDone: TFunc<Boolean>);
var
  LMsg: TMsg;
  LDummy: THandle;
begin
  LDummy := 0;
  while not AIsDone do
  begin
    // 최대 100ms 대기(입력/콜백) 후 대기 중인 메시지를 모두 디스패치한다.
    MsgWaitForMultipleObjectsEx(0, @LDummy, 100, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    while PeekMessage(LMsg, 0, 0, 0, PM_REMOVE) do
    begin
      { 주의: 앱 종료 요청은 삼키지 않는다 — 다시 넣어 두고 기다림을 끝낸다. 꺼내서 버리면 확인 창이 떠 있는 사이 앱을
        닫았을 때 Application.Run 이 종료를 보지 못해 앱이 남아 돌았다. }
      if LMsg.message = WM_QUIT then
      begin
        PostQuitMessage(LMsg.wParam);
        Exit;
      end;

      TranslateMessage(LMsg);
      DispatchMessage(LMsg);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'Mapping'}
function MapResult(AValue: UI_UserConsentVerificationResult): TUserConsentResult;
begin
  case AValue of
    UI_UserConsentVerificationResult.Verified:
      Result := ucrVerified;
    UI_UserConsentVerificationResult.DeviceNotPresent:
      Result := ucrDeviceNotPresent;
    UI_UserConsentVerificationResult.NotConfiguredForUser:
      Result := ucrNotConfigured;
    UI_UserConsentVerificationResult.DisabledByPolicy:
      Result := ucrDisabledByPolicy;
    UI_UserConsentVerificationResult.DeviceBusy:
      Result := ucrDeviceBusy;
    UI_UserConsentVerificationResult.RetriesExhausted:
      Result := ucrRetriesExhausted;
    UI_UserConsentVerificationResult.Canceled:
      Result := ucrCanceled;
  else
    Result := ucrError;
  end;
end;

function MapAvailability(AValue: UI_UserConsentVerifierAvailability): TUserConsentAvailability;
begin
  case AValue of
    UI_UserConsentVerifierAvailability.Available:
      Result := ucaAvailable;
    UI_UserConsentVerifierAvailability.DeviceNotPresent:
      Result := ucaDeviceNotPresent;
    UI_UserConsentVerifierAvailability.NotConfiguredForUser:
      Result := ucaNotConfigured;
    UI_UserConsentVerifierAvailability.DisabledByPolicy:
      Result := ucaDisabledByPolicy;
    UI_UserConsentVerifierAvailability.DeviceBusy:
      Result := ucaDeviceBusy;
  else
    Result := ucaNotSupported;
  end;
end;
{$ENDREGION}

{$REGION 'TUserConsentAvailabilityHelper'}
function TUserConsentAvailabilityHelper.ToString: string;
begin
  case Self of
    ucaAvailable:
      Result := 'available';
    ucaDeviceNotPresent:
      Result := 'device-not-present';
    ucaNotConfigured:
      Result := 'not-configured';
    ucaDisabledByPolicy:
      Result := 'disabled-by-policy';
    ucaDeviceBusy:
      Result := 'device-busy';
  else
    Result := 'not-supported';
  end;
end;

function TUserConsentAvailabilityHelper.IsAvailable: Boolean;
begin
  Result := Self = ucaAvailable;
end;
{$ENDREGION}

{$REGION 'TUserConsentResultHelper'}
function TUserConsentResultHelper.ToString: string;
begin
  case Self of
    ucrVerified:
      Result := 'verified';
    ucrDeviceNotPresent:
      Result := 'device-not-present';
    ucrNotConfigured:
      Result := 'not-configured';
    ucrDisabledByPolicy:
      Result := 'disabled-by-policy';
    ucrDeviceBusy:
      Result := 'device-busy';
    ucrRetriesExhausted:
      Result := 'retries-exhausted';
    ucrCanceled:
      Result := 'canceled';
    ucrNotSupported:
      Result := 'not-supported';
  else
    Result := 'error';
  end;
end;

function TUserConsentResultHelper.IsVerified: Boolean;
begin
  Result := Self = ucrVerified;
end;
{$ENDREGION}

{$REGION 'TUserConsent'}
class function TUserConsent.CheckAvailability: TUserConsentAvailability;
begin
  try
    var LAsync := TUI_UserConsentVerifier.CheckAvailabilityAsync;
    if LAsync = nil then
    begin
      Exit(ucaNotSupported);
    end;

    var LHandler := TAvailHandler.Create;
    var LKeep: IInterface := LHandler;   // 인터페이스 참조로 수명 유지(콜백 중 조기 해제 방지)
    LAsync.put_Completed(LHandler);

    PumpUntil(
      function: Boolean
      begin
        Result := LHandler.Done;
      end);

    if LHandler.Status <> AsyncStatus.Completed then
    begin
      Exit(ucaNotSupported);
    end;

    Result := MapAvailability(LHandler.Value);
  except
    Result := ucaNotSupported;
  end;
end;

class function TUserConsent.IsAvailable: Boolean;
begin
  Result := CheckAvailability = ucaAvailable;
end;

class function TUserConsent.Verify(const AMessage: string; AWindow: HWND): TUserConsentResult;
begin
  try
    var LStatics := TUI_UserConsentVerifier.Statics;

    var LInterop: IUserConsentVerifierInterop;
    if not Supports(LStatics, IUserConsentVerifierInterop, LInterop) then
    begin
      Exit(ucrNotSupported);
    end;

    var LWin := OwnerForDialog(AWindow);
    if LWin = 0 then
    begin
      LWin := GetActiveWindow;
    end;

    var LWS := TWindowsString.Create(AMessage);
    var LAsync: IAsyncOperation_1__UI_UserConsentVerificationResult;
    if Failed(LInterop.RequestVerificationForWindowAsync(LWin, LWS, IID_IAsyncOp_VerificationResult, LAsync)) then
    begin
      Exit(ucrError);
    end;

    if LAsync = nil then
    begin
      Exit(ucrError);
    end;

    var LHandler := TVerifyHandler.Create;
    var LKeep: IInterface := LHandler;   // 인터페이스 참조로 수명 유지
    LAsync.put_Completed(LHandler);

    PumpUntil(
      function: Boolean
      begin
        Result := LHandler.Done;
      end);

    // 취소와 오류를 가른다 — 오류(잘못된 창 등)를 취소로 보고하면 호출자가 다시 묻지도, 원인을 남기지도 못한다.
    if LHandler.Status = AsyncStatus.Error then
    begin
      Exit(ucrError);
    end;

    if LHandler.Status <> AsyncStatus.Completed then
    begin
      Exit(ucrCanceled);
    end;

    Result := MapResult(LHandler.Value);
  except
    Result := ucrError;
  end;
end;
{$ENDREGION}

end.
