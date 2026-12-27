unit System.WinCred;

{ Windows 계정으로 <b>지금 사용자가 본인인지</b> 확인한다.

  주의: <b>앱이 비밀번호를 갖지 않기 위한 유닛이다.</b> 자격 증명 창은 <b>OS 가</b> 띄우고
    (<c>CredUIPromptForWindowsCredentials</c>), 우리는 받은 것을 <c>LogonUser</c> 로
    검증만 한다. 저장하지 않는다.
  주의: <b>이 창은 PIN·지문도 받는다</b> — 그 컴퓨터에 설정돼 있으면 OS 가 알아서 보여 준다.
    <c>System.UserConsent</c>(Hello)가 안 되는 자리를 메우는 길이다.

  주의: <b>받은 비밀번호는 곧바로 지운다</b>(<c>SecureZeroMemory</c>). 안 지우면 프로세스
    메모리에 남아, 덤프를 뜨면 그대로 읽힌다. 컴파일러가 <b>지우는 코드를 최적화로
    없애지 못하게</b> 하는 것이 이 API 의 존재 이유다. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>Windows 계정 확인 정적 래퍼.</summary>
  TWinCred = class
  public
    /// <summary>이 컴퓨터에서 계정 확인 창을 쓸 수 있는지.</summary>
    /// <remarks>
    ///   주의: <c>credui.dll</c> 이 있으면 참이다 — 데스크톱 윈도에는 늘 있다.
    ///   Server Core 처럼 없는 판에서 <b>프로세스가 죽지 않게</b> 늦게 부른다.
    /// </remarks>
    class function IsAvailable: Boolean;

    /// <summary>계정 확인 창을 띄워 <b>지금 로그인한 사용자</b>가 맞는지 확인한다.</summary>
    /// <param name="ACaption">창 제목.</param>
    /// <param name="AMessage">안내문.</param>
    /// <param name="AWindow">창을 붙일 부모. <c>0</c> 이면 활성 창.</param>
    /// <returns>본인이 맞으면 <c>True</c>. 취소·불일치·오류는 <c>False</c>.</returns>
    /// <remarks>
    ///   주의: <b>다른 계정으로는 못 푼다</b> — 관리자 비밀번호를 넣어도 거짓이다.
    ///   잠근 사람이 돌아온 것을 확인하는 것이 목적이므로 그게 맞다.
    ///   주의: <b>도메인 계정도 된다</b> — <c>LOGON32_LOGON_NETWORK</c> 는 도메인
    ///     컨트롤러에 물어본다(그 사이 잠깐 멎을 수 있다).
    /// </remarks>
    class function VerifyCurrentUser(const ACaption, AMessage: string;
      AWindow: HWND = 0): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DialogOwner,
  Winapi.ActiveX;
{$ENDREGION}

{ 메모리를 0 으로 덮는다.

  주의: <c>SecureZeroMemory</c> 는 C 매크로라 임포트할 것이 없다 — 직접 쓴다.
    델파이는 <c>FillChar</c> 를 외부 호출로 다루어 <b>죽은 저장으로 없애지
    않는다</b>. 그래도 뒤에서 한 바이트를 읽어 <b>쓰임을 만든다</b> — 나중에
    최적화가 세져도 지우는 코드가 살아남는다. }
procedure SecureZero(APtr: Pointer; ASize: NativeUInt);
begin
  if (APtr = nil) or (ASize = 0) then
  begin
    Exit;
  end;

  FillChar(APtr^, ASize, 0);

  if PByte(APtr)^ <> 0 then
  begin
    { 닿지 않는다 — 위 지우기를 쓰임 있게 만드는 것이 이 줄의 유일한 일이다. }
    RaiseLastOSError;
  end;
end;

const
  CREDUI_DLL = 'credui.dll';

  CREDUIWIN_GENERIC = $00000001;
  CREDUIWIN_ENUMERATE_CURRENT_USER = $00000200;

  CRED_PACK_PROTECTED_CREDENTIALS = $1;

type
  TCredUIInfoW = record
    cbSize: DWORD;
    hwndParent: HWND;
    pszMessageText: PWideChar;
    pszCaptionText: PWideChar;
    hbmBanner: HBITMAP;
  end;

var
  GCredUILoaded: Boolean = False;
  GCredUIOk: Boolean = False;

  CredUIPromptForWindowsCredentialsW: function(const AUiInfo: TCredUIInfoW;
    AAuthError: DWORD; var AAuthPackage: ULONG; AInAuthBuffer: Pointer;
    AInAuthBufferSize: ULONG; out AOutAuthBuffer: Pointer;
    out AOutAuthBufferSize: ULONG; var ASave: BOOL; AFlags: DWORD): DWORD; stdcall = nil;

  CredUnPackAuthenticationBufferW: function(AFlags: DWORD; AAuthBuffer: Pointer;
    AAuthBufferSize: DWORD; AUserName: PWideChar; var AMaxUserName: DWORD;
    ADomainName: PWideChar; var AMaxDomainName: DWORD; APassword: PWideChar;
    var AMaxPassword: DWORD): BOOL; stdcall = nil;

procedure LoadCredUI;
begin
  if GCredUILoaded then
  begin
    Exit;
  end;

  GCredUILoaded := True;

  { 주의: <b>늦게 올린다</b> — 없는 판에서 프로세스가 아예 안 뜨는 것을 막는다.
    <c>delayed</c> 임포트로 두지 않은 이유는 그쪽 실패가 SEH 라 <c>try..except</c>
    로 안 잡히기 때문이다(LumiVoice 의 <c>lumiuia</c> 실측). }
  var LLib := LoadLibrary(CREDUI_DLL);
  if LLib = 0 then
  begin
    Exit;
  end;

  @CredUIPromptForWindowsCredentialsW :=
    GetProcAddress(LLib, 'CredUIPromptForWindowsCredentialsW');
  @CredUnPackAuthenticationBufferW :=
    GetProcAddress(LLib, 'CredUnPackAuthenticationBufferW');

  GCredUIOk := Assigned(CredUIPromptForWindowsCredentialsW) and
    Assigned(CredUnPackAuthenticationBufferW);
end;


{ 두 토큰의 사용자 SID 가 같은가. }
function TokenUsersEqual(ATokenA, ATokenB: THandle): Boolean;

  function UserSid(AToken: THandle; out ABuf: TBytes): PSID;
  begin
    Result := nil;
    var LLen: DWORD := 0;
    GetTokenInformation(AToken, TokenUser, nil, 0, LLen);
    if LLen = 0 then
    begin
      Exit;
    end;

    SetLength(ABuf, LLen);
    if GetTokenInformation(AToken, TokenUser, @ABuf[0], LLen, LLen) then
    begin
      Result := PTokenUser(@ABuf[0])^.User.Sid;
    end;
  end;

var
  LBufA, LBufB: TBytes;
begin
  var LSidA := UserSid(ATokenA, LBufA);
  var LSidB := UserSid(ATokenB, LBufB);
  Result := (LSidA <> nil) and (LSidB <> nil) and EqualSid(LSidA, LSidB);
end;

class function TWinCred.IsAvailable: Boolean;
begin
  LoadCredUI;
  Result := GCredUIOk;
end;

class function TWinCred.VerifyCurrentUser(const ACaption, AMessage: string;
  AWindow: HWND): Boolean;
begin
  Result := False;

  LoadCredUI;
  if not GCredUIOk then
  begin
    Exit;
  end;

  var LInfo: TCredUIInfoW;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(LInfo);
  LInfo.hwndParent := OwnerForDialog(AWindow);
  LInfo.pszCaptionText := PWideChar(ACaption);
  LInfo.pszMessageText := PWideChar(AMessage);

  var LPackage: ULONG := 0;
  var LSave: BOOL := False;
  var LBuf: Pointer := nil;
  var LBufSize: ULONG := 0;

  { 주의: <c>CREDUIWIN_ENUMERATE_CURRENT_USER</c> — <b>지금 로그인한 사용자</b>만 보여 준다.
    다른 계정을 고르게 두면 「누가 풀었는가」가 흐려진다. }
  var LRc := CredUIPromptForWindowsCredentialsW(LInfo, 0, LPackage, nil, 0,
    LBuf, LBufSize, LSave,
    CREDUIWIN_GENERIC or CREDUIWIN_ENUMERATE_CURRENT_USER);

  if (LRc <> ERROR_SUCCESS) or (LBuf = nil) then
  begin
    Exit;
  end;

  var LUser: array[0..512] of WideChar;
  var LDomain: array[0..512] of WideChar;
  var LPass: array[0..512] of WideChar;
  var LUserLen: DWORD := Length(LUser);
  var LDomainLen: DWORD := Length(LDomain);
  var LPassLen: DWORD := Length(LPass);

  FillChar(LUser, SizeOf(LUser), 0);
  FillChar(LDomain, SizeOf(LDomain), 0);
  FillChar(LPass, SizeOf(LPass), 0);

  try
    if not CredUnPackAuthenticationBufferW(CRED_PACK_PROTECTED_CREDENTIALS,
      LBuf, LBufSize, @LUser[0], LUserLen, @LDomain[0], LDomainLen,
      @LPass[0], LPassLen) then
    begin
      Exit;
    end;

    { 「도메인\사용자」 꼴로 쳐 넣으면 도메인 칸이 비어 온다 — 나눠서 넘긴다(UPN 은 그대로 둔다). }
    var LUserName := string(PWideChar(@LUser[0]));
    var LDomainName := string(PWideChar(@LDomain[0]));
    var LSlash := Pos('\', LUserName);
    if (LDomainName = '') and (LSlash > 0) then
    begin
      LDomainName := Copy(LUserName, 1, LSlash - 1);
      LUserName := Copy(LUserName, LSlash + 1, MaxInt);
    end;

    var LToken: THandle := 0;
    try
      { 주의: <c>LOGON32_LOGON_NETWORK</c> 를 쓴다 — <b>권한이 덜 필요하고 빠르다</b>.
        <c>INTERACTIVE</c> 는 「Log on locally」 권한을 요구해 정책이 조인 컴퓨터에서
        실패하는 일이 있다. 우리는 <b>맞는지만</b> 알면 된다. }
      Result := LogonUserW(PWideChar(LUserName), PWideChar(LDomainName), @LPass[0],
        LOGON32_LOGON_NETWORK, LOGON32_PROVIDER_DEFAULT, LToken);

      { 주의: 로그온에 성공한 계정이 <b>지금 사용자</b>인지 SID 로 확인한다 — 대화상자는 이름 칸을 고칠 수 있어,
        동료가 제 계정과 암호를 넣으면 남의 세션이 풀렸다(ENUMERATE_CURRENT_USER 는 보여 줄 타일만 정한다). }
      if Result then
      begin
        var LMine: THandle := 0;
        Result := OpenProcessToken(GetCurrentProcess, TOKEN_QUERY, LMine) and TokenUsersEqual(LToken, LMine);
        if LMine <> 0 then
        begin
          CloseHandle(LMine);
        end;
      end;
    finally
      if LToken <> 0 then
      begin
        CloseHandle(LToken);
      end;
    end;
  finally
    { 주의: <b>지운다.</b> 안 지우면 프로세스 메모리에 남아 덤프로 읽힌다.
      <c>SecureZeroMemory</c> 는 <b>컴파일러가 없애지 못하는</b> 지우기다. }
    SecureZero(@LPass[0], SizeOf(LPass));
    SecureZero(@LUser[0], SizeOf(LUser));
    SecureZero(@LDomain[0], SizeOf(LDomain));

    SecureZero(LBuf, LBufSize);
    CoTaskMemFree(LBuf);
  end;
end;

end.
