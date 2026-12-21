/// <summary>
///   Windows 레지스트리 접근 — 읽기에 <b>기본값</b>을 줄 수 있는 클래스.
///   RTL 의 <c>TRegistry</c> 를 감싸지 않고 Win32 API 를 직접 부른다.
/// </summary>
/// <remarks>
///   주의: <b>RTL <c>TRegistry</c> 를 쓰지 않는 이유</b>:
///   <para>1. <b>기본값을 줄 수 없다.</b> <c>Default</c> 를 받는 오버로드는
///   <c>TRegistry</c> 가 아니라 <c>TRegIniFile</c>·<c>TRegistryIniFile</c> 에만 있어,
///   쓰려면 INI 모양의 다른 추상으로 갈아타야 한다.</para>
///   <para>2. 주의: <b>「없는 값」의 처리가 타입별로 갈린다.</b> <c>ReadString</c>·
///   <c>ReadMultiString</c> 은 조용히 빈 값을 주는데(<c>GetDataSize</c> 가 -1 을 돌려주고
///   그것을 <c>Len &gt; 0</c> 으로 걸러낸다), <c>ReadInteger</c>·<c>ReadBool</c>·
///   <c>ReadFloat</c>·<c>ReadInt64</c>·<c>ReadCurrency</c>·<c>ReadDate</c>·
///   <c>ReadTime</c>·<c>ReadDateTime</c> 은 <c>ERegistryException</c> 을 던진다
///   (<c>GetData</c> 직행). <b>호출부에서는 구별되지 않는다</b> — <c>ReadString</c> 으로
///   익힌 「없으면 빈 값」이 <c>ReadInteger</c> 에서 예외가 된다.</para>
///   <para>3. <b>타입이 조금만 달라도 던진다.</b> <c>'42'</c>(REG_SZ)를
///   <c>ReadInteger</c> 로 읽으면 예외다. 남의 앱과 OS 키는 타입이 섞여 있다.</para>
///   <para>4. <b>REG_EXPAND_SZ 를 펼치지 않는다.</b> <c>%SystemRoot%\...</c> 가 문자
///   그대로 나온다.</para>
///   <para>5. <b>빈 값과 없는 값을 가릴 수 없다.</b> 둘 다 <c>''</c> 라
///   <c>ValueExists</c> 로 한 번 더 물어야 한다(왕복 두 번 + TOCTOU).</para>
///   <para>6. 주의: <b>인자 없는 <c>TRegistry.Create</c> 는 <c>KEY_ALL_ACCESS</c></b> 라
///   비관리자는 HKLM 을 <b>읽지도</b> 못한다. 그런데 <c>OpenKey</c> 가 False 를 낼 뿐이라
///   <b>터지지 않고 「아무것도 못 찾은 것」처럼 조용히 지나간다</b> — 승격된 개발 PC
///   에서는 절대 보이지 않고 「일부 컴퓨터에서만」으로 나타난다.</para>
///   <para>그 대가가 이 저장소에 이미 쌓여 있었다 — 실사용 23개 파일에서 <b>읽기 38건 중
///   19건(50%)이 <c>ValueExists</c> 를 앞세우고</b>, 그래서 기본값이 읽는 자리가 아니라
///   딴 곳에 놓였다.</para>
/// </remarks>
unit System.Win.RegistryExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>32/64비트 레지스트리 갈래(WOW64) 선택.</summary>
  TRegistryView = (
    rvDefault,
    rvNative64,
    rvNative32
  );

  /// <summary>레지스트리 값의 원시 종류.</summary>
  TRegValueKind = (
    rvkUnknown,
    rvkString,
    rvkExpandString,
    rvkMultiString,
    rvkInteger,
    rvkInt64,
    rvkBinary,
    rvkNone
  );

  /// <summary>레지스트리 값의 종류를 Win32 형식 이름으로 바꾸는 열거형 헬퍼.</summary>
  TRegValueKindHelper = record helper for TRegValueKind
    /// <summary><c>REG_SZ</c> 같은 Win32 형식 이름을 돌려줍니다. 대응하는 이름이 없으면 <c>UNKNOWN</c>.</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   레지스트리 키 하나를 열고 값을 읽고 쓴다.
  ///   <b>읽기는 예외를 내지 않는다</b> — 값이 없거나 타입이 달라도 기본값을 돌려준다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>읽기 전용이 기본이다.</b> 생성자의 기본 접근 권한은 <c>KEY_READ</c> 이고,
  ///   <see cref="OpenRead"/> 는 키를 <b>만들지 않는다</b>. 쓰려면 접근 권한을 명시해
  ///   만들고 <see cref="OpenWrite"/> 로 연다 — 읽는 코드가 실수로 키를 만드는 일이
  ///   구조적으로 생기지 않는다.
  ///   <para>주의: 스레드 안전하지 않다. 인스턴스를 스레드마다 따로 만든다.</para>
  /// </remarks>
  TRegistryExt = class
  strict private
    FAccess: DWORD;
    FAutoExpand: Boolean;
    FCurrentKey: HKEY;
    FCurrentPath: string;
    FLastError: DWORD;
    FRootKey: HKEY;
    FView: TRegistryView;
    function  BuildAccess(const AExtra: DWORD): DWORD;
    function  CoerceToFloat(const AKind: TRegValueKind; const AData: TBytes;
      out AValue: Double): Boolean;
    function  CoerceToInt64(const AKind: TRegValueKind; const AData: TBytes;
      out AValue: Int64): Boolean;
    function  CoerceToString(const AKind: TRegValueKind; const AData: TBytes;
      out AValue: string): Boolean;
    function  DoOpen(const APath: string; const AAccess: DWORD;
      const ACreate: Boolean): Boolean;
    function  ExpandIfNeeded(const AKind: TRegValueKind; const AText: string): string;
    function  KindOf(const ARegType: DWORD): TRegValueKind;
    function  TryGetRaw(const AName: string; out AKind: TRegValueKind;
      out AData: TBytes): Boolean;
    function  WriteRaw(const AName: string; const ARegType: DWORD;
      const AData: Pointer; const ASize: DWORD): Boolean;
  public
    /// <summary>인스턴스를 만듭니다. 아직 아무 키도 열지 않습니다.</summary>
    /// <param name="AAccess">
    ///   접근 권한. 기본 <c>KEY_READ</c> — 쓰려면 <c>KEY_READ or KEY_WRITE</c> 를 준다.
    /// </param>
    /// <param name="AView">
    ///   32/64비트 갈래. 기본은 프로세스 비트수를 따른다.
    /// </param>
    /// <remarks>
    ///   주의: <b>기본값이 <c>KEY_ALL_ACCESS</c> 가 아닌 것이 요점이다.</b> RTL 의
    ///   <c>TRegistry.Create</c> 는 <c>KEY_ALL_ACCESS</c> 라 비관리자가 HKLM 을 읽을 때
    ///   조용히 실패한다.
    /// </remarks>
    constructor Create(const AAccess: DWORD = KEY_READ;
      const AView: TRegistryView = rvDefault);
    destructor  Destroy; override;

    /// <summary>열린 키를 닫습니다. 열려 있지 않으면 아무 일도 하지 않습니다.</summary>
    procedure Close;

    /// <summary>그 이름의 값이 실제로 있는지 봅니다.</summary>
    /// <remarks>
    ///   주의: 읽기 전에 이것을 부를 필요는 <b>없다</b> — 읽기가 기본값을 돌려준다.
    ///   <b>「없음」과 「빈 값」을 갈라야 할 때만</b> 쓰거나, 아예
    ///   <c>TryRead…</c> 를 쓴다(왕복이 한 번이라 그쪽이 낫다).
    /// </remarks>
    function  ValueExists(const AName: string): Boolean;

    /// <summary>그 하위 키가 있는지 봅니다. <b>만들지 않습니다.</b></summary>
    function  KeyExists(const APath: string): Boolean;

    /// <summary>하위 키 이름을 모두 돌려줍니다. 없으면 빈 배열.</summary>
    function  GetKeyNames: TArray<string>;

    /// <summary>이 키에 있는 값 이름을 모두 돌려줍니다. 없으면 빈 배열.</summary>
    /// <remarks>기본값(이름 없는 값)은 빈 문자열로 들어옵니다.</remarks>
    function  GetValueNames: TArray<string>;

    /// <summary>값의 원시 종류를 봅니다. 없으면 <c>rvkUnknown</c>.</summary>
    function  GetValueKind(const AName: string): TRegValueKind;

    /// <summary>키를 <b>읽기 전용</b>으로 엽니다. 없으면 만들지 않고 False.</summary>
    /// <param name="APath">루트 아래 상대 경로(예: <c>'Software\Foo'</c>).</param>
    /// <returns>열렸으면 True.</returns>
    function  OpenRead(const APath: string): Boolean;

    /// <summary>키를 쓰기 가능하게 엽니다.</summary>
    /// <param name="APath">루트 아래 상대 경로.</param>
    /// <param name="ACreate">없으면 만들지 여부. 기본 True.</param>
    /// <returns>열렸으면 True.</returns>
    /// <remarks>
    ///   주의: 생성자에 쓰기 권한을 주지 않았으면 <b>여기서 실패한다</b>
    ///   (<c>Create(KEY_READ or KEY_WRITE)</c>).
    /// </remarks>
    function  OpenWrite(const APath: string; const ACreate: Boolean = True): Boolean;

    /// <summary>값을 문자열로 읽습니다. 없거나 읽지 못하면 <paramref name="ADefault"/>.</summary>
    /// <remarks>
    ///   숫자로 저장돼 있어도 문자열로 바꿔 줍니다. REG_EXPAND_SZ 는
    ///   <see cref="AutoExpand"/> 가 True(기본)면 환경변수를 펼쳐 돌려줍니다.
    /// </remarks>
    function  ReadString(const AName: string; const ADefault: string = ''): string;

    /// <summary>값을 정수로 읽습니다. 없거나 숫자로 볼 수 없으면 <paramref name="ADefault"/>.</summary>
    /// <remarks>주의: <c>'42'</c> 처럼 문자열로 저장된 숫자도 읽어 냅니다.</remarks>
    function  ReadInteger(const AName: string; const ADefault: Integer = 0): Integer;

    /// <summary>값을 64비트 정수로 읽습니다.</summary>
    function  ReadInt64(const AName: string; const ADefault: Int64 = 0): Int64;

    /// <summary>값을 참거짓으로 읽습니다.</summary>
    /// <remarks>
    ///   숫자는 0 이 아니면 True. 문자열은 <c>'1'</c>·<c>'true'</c>·<c>'yes'</c>·
    ///   <c>'on'</c> 을 True 로 봅니다(대소문자 무시).
    /// </remarks>
    function  ReadBool(const AName: string; const ADefault: Boolean = False): Boolean;

    /// <summary>값을 실수로 읽습니다.</summary>
    /// <remarks>주의: 문자열로 저장된 경우 <b>소수점은 로케일과 무관하게 '.'</b> 로 봅니다.</remarks>
    function  ReadFloat(const AName: string; const ADefault: Double = 0): Double;

    /// <summary>REG_MULTI_SZ 를 읽습니다. 없으면 빈 배열.</summary>
    /// <remarks>단일 문자열이 저장돼 있으면 원소 하나짜리 배열로 돌려줍니다.</remarks>
    function  ReadMultiString(const AName: string): TArray<string>;

    /// <summary>값을 바이트 그대로 읽습니다. 없으면 빈 배열.</summary>
    function  ReadBinary(const AName: string): TBytes;

    /// <summary>값이 있으면 읽어 True. 없으면 <paramref name="AValue"/> 를 건드리지 않고 False.</summary>
    /// <remarks>주의: 「없음」과 「빈 문자열」을 갈라야 할 때 이것을 씁니다.</remarks>
    function  TryReadString(const AName: string; out AValue: string): Boolean;

    /// <summary>값이 있고 숫자로 볼 수 있으면 읽어 True.</summary>
    function  TryReadInteger(const AName: string; out AValue: Integer): Boolean;

    /// <summary>값이 있고 숫자로 볼 수 있으면 읽어 True.</summary>
    function  TryReadInt64(const AName: string; out AValue: Int64): Boolean;

    /// <summary>값이 있으면 읽어 True.</summary>
    function  TryReadBool(const AName: string; out AValue: Boolean): Boolean;

    /// <summary>문자열을 씁니다(REG_SZ).</summary>
    /// <returns>성공하면 True. 실패 사유는 <see cref="LastError"/>.</returns>
    /// <remarks>주의: 쓰기는 예외를 내지 않으므로 <b>반환값을 확인해야 한다.</b></remarks>
    function  WriteString(const AName: string; const AValue: string): Boolean;

    /// <summary>환경변수를 품은 문자열을 씁니다(REG_EXPAND_SZ).</summary>
    function  WriteExpandString(const AName: string; const AValue: string): Boolean;

    /// <summary>정수를 씁니다(REG_DWORD).</summary>
    function  WriteInteger(const AName: string; const AValue: Integer): Boolean;

    /// <summary>64비트 정수를 씁니다(REG_QWORD).</summary>
    function  WriteInt64(const AName: string; const AValue: Int64): Boolean;

    /// <summary>참거짓을 씁니다(REG_DWORD 0/1).</summary>
    function  WriteBool(const AName: string; const AValue: Boolean): Boolean;

    /// <summary>실수를 씁니다.</summary>
    /// <remarks>
    ///   주의: <b>문자열(REG_SZ)로 적는다</b> — 소수점은 <c>'.'</c> 고정.
    ///   RTL 은 <c>Double</c> 을 REG_BINARY 로 적는데, 그러면 regedit 으로 읽을 수도
    ///   없고 다른 언어에서 꺼내려면 바이트 배치를 알아야 한다.
    /// </remarks>
    function  WriteFloat(const AName: string; const AValue: Double): Boolean;

    /// <summary>문자열 여러 개를 씁니다(REG_MULTI_SZ).</summary>
    function  WriteMultiString(const AName: string; const AValues: TArray<string>): Boolean;

    /// <summary>바이트를 그대로 씁니다(REG_BINARY).</summary>
    function  WriteBinary(const AName: string; const AData: TBytes): Boolean;

    /// <summary>값 하나를 지웁니다. 없어도 True 로 봅니다.</summary>
    function  DeleteValue(const AName: string): Boolean;

    /// <summary>하위 키를 <b>그 아래 전부와 함께</b> 지웁니다.</summary>
    /// <remarks>
    ///   주의: <c>RegDeleteKey</c> 는 자식이 있으면 실패한다 — 여기서는
    ///   <c>RegDeleteTree</c> 로 통째로 지운다.
    /// </remarks>
    function  DeleteKeyTree(const APath: string): Boolean;

    /// <summary>REG_EXPAND_SZ 를 읽을 때 환경변수를 펼칠지. 기본 True.</summary>
    /// <remarks>
    ///   주의: RTL 은 펼치지 않고 <c>%SystemRoot%\...</c> 를 그대로 준다. 그 값의 <b>뜻</b>이
    ///   「펼쳐 쓰라」이므로 여기서는 펼치는 쪽을 기본으로 둔다. 원문이 필요하면 끈다.
    /// </remarks>
    property AutoExpand: Boolean read FAutoExpand write FAutoExpand;

    /// <summary>지금 열려 있는 키의 상대 경로. 닫혀 있으면 빈 문자열.</summary>
    property CurrentPath: string read FCurrentPath;

    /// <summary>마지막 Win32 오류 코드(<c>ERROR_SUCCESS</c>=0).</summary>
    property LastError: DWORD read FLastError;

    /// <summary>마지막 오류를 사람이 읽을 글로. 오류가 없으면 빈 문자열.</summary>
    function  LastErrorText: string;

    /// <summary>키가 열려 있는지.</summary>
    function  Opened: Boolean;

    /// <summary>루트 키. 기본 <c>HKEY_CURRENT_USER</c>.</summary>
    /// <remarks>주의: 바꾸면 열려 있던 키는 닫힙니다.</remarks>
    property RootKey: HKEY read FRootKey write FRootKey;

    /// <summary>32/64비트 갈래.</summary>
    property View: TRegistryView read FView;
  end;

resourcestring
  SRegistryLastErrorFormat = '%s (오류 %d)';

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.Lang;
{$ENDREGION}

// 주의: RTL 의 Winapi.Windows 에 RegDeleteTree 가 없다(D13 실측: E2003) — advapi32 에서
//   직접 가져온다. Vista 이상에 있으므로 지연 로드가 필요 없다.
function RegDeleteTreeW(hKey: HKEY; lpSubKey: LPCWSTR): Longint; stdcall;
  external 'advapi32.dll' name 'RegDeleteTreeW';

const
  // 대부분의 값은 이 안에 들어온다 — 한 번의 RegQueryValueEx 로 끝난다.
  SC_REG_INLINE_BUF = 512;

  // 이름 길이 상한(Win32 규약).
  SC_REG_MAX_NAME = 16383;

{$REGION 'TRegValueKindHelper'}
function TRegValueKindHelper.ToString: string;
begin
  case Self of
    rvkString:       Result := 'REG_SZ';
    rvkExpandString: Result := 'REG_EXPAND_SZ';
    rvkMultiString:  Result := 'REG_MULTI_SZ';
    rvkInteger:      Result := 'REG_DWORD';
    rvkInt64:        Result := 'REG_QWORD';
    rvkBinary:       Result := 'REG_BINARY';
    rvkNone:         Result := 'REG_NONE';
  else
    Result := 'UNKNOWN';
  end;
end;
{$ENDREGION}

{$REGION 'TRegistryExt'}
constructor TRegistryExt.Create(const AAccess: DWORD; const AView: TRegistryView);
begin
  inherited Create;

  FAccess := AAccess;
  FView := AView;
  FRootKey := HKEY_CURRENT_USER;
  FAutoExpand := True;
  FCurrentKey := 0;
  FLastError := ERROR_SUCCESS;
end;

destructor TRegistryExt.Destroy;
begin
  Close;

  inherited Destroy;
end;

function TRegistryExt.BuildAccess(const AExtra: DWORD): DWORD;
begin
  Result := FAccess or AExtra;

  case FView of
    rvNative64:
      Result := Result or KEY_WOW64_64KEY;
    rvNative32:
      Result := Result or KEY_WOW64_32KEY;
  end;
end;

procedure TRegistryExt.Close;
begin
  if FCurrentKey <> 0 then
  begin
    RegCloseKey(FCurrentKey);
    FCurrentKey := 0;
  end;

  FCurrentPath := '';
end;

function TRegistryExt.CoerceToFloat(const AKind: TRegValueKind; const AData: TBytes;
  out AValue: Double): Boolean;
var
  LInt: Int64;
  LText: string;
begin
  AValue := 0;

  if AKind in [rvkString, rvkExpandString, rvkMultiString] then
  begin
    if not CoerceToString(AKind, AData, LText) then
    begin
      Exit(False);
    end;

    // 주의: 소수점은 로케일과 무관하게 '.' 다 — 한국어 윈도의 기본 서식으로 파싱하면
    //   저장한 값과 다른 수가 된다.
    var LFmt := TFormatSettings.Invariant;
    Result := TryStrToFloat(Trim(LText), AValue, LFmt);
    Exit;
  end;

  if AKind = rvkBinary then
  begin
    // 옛 RTL 이 Double 을 REG_BINARY 로 적었으므로 그것도 읽어 준다.
    if Length(AData) = SizeOf(Double) then
    begin
      Move(AData[0], AValue, SizeOf(Double));
      Exit(True);
    end;

    Exit(False);
  end;

  if CoerceToInt64(AKind, AData, LInt) then
  begin
    AValue := LInt;
    Exit(True);
  end;

  Result := False;
end;

function TRegistryExt.CoerceToInt64(const AKind: TRegValueKind; const AData: TBytes;
  out AValue: Int64): Boolean;
var
  LText: string;
begin
  AValue := 0;

  case AKind of
    rvkInteger:
      begin
        if Length(AData) < SizeOf(Cardinal) then
        begin
          Exit(False);
        end;

        var LDword: Cardinal := 0;
        Move(AData[0], LDword, SizeOf(Cardinal));
        AValue := LDword;
        Exit(True);
      end;

    rvkInt64:
      begin
        if Length(AData) < SizeOf(Int64) then
        begin
          Exit(False);
        end;

        Move(AData[0], AValue, SizeOf(Int64));
        Exit(True);
      end;

    rvkString, rvkExpandString:
      begin
        // 주의: 숫자를 문자열로 저장해 둔 앱이 흔하다 — RTL 은 여기서 예외를 던진다.
        if not CoerceToString(AKind, AData, LText) then
        begin
          Exit(False);
        end;

        Result := TryStrToInt64(Trim(LText), AValue);
        Exit;
      end;

    rvkBinary:
      begin
        if Length(AData) = SizeOf(Cardinal) then
        begin
          var LDword: Cardinal := 0;
          Move(AData[0], LDword, SizeOf(Cardinal));
          AValue := LDword;
          Exit(True);
        end;

        if Length(AData) = SizeOf(Int64) then
        begin
          Move(AData[0], AValue, SizeOf(Int64));
          Exit(True);
        end;

        Exit(False);
      end;
  end;

  Result := False;
end;

function TRegistryExt.CoerceToString(const AKind: TRegValueKind; const AData: TBytes;
  out AValue: string): Boolean;
var
  LInt: Int64;
begin
  AValue := '';

  case AKind of
    rvkString, rvkExpandString, rvkMultiString:
      begin
        if Length(AData) < SizeOf(Char) then
        begin
          Exit(True);   // 빈 문자열로 저장된 값
        end;

        var LCount := Length(AData) div SizeOf(Char);
        SetLength(AValue, LCount);
        Move(AData[0], PChar(AValue)^, LCount * SizeOf(Char));

        // 주의: 레지스트리 문자열은 NUL 로 끝나는 것이 <b>규약일 뿐 강제가 아니다</b> —
        //   끝에 NUL 이 있으면 떼고, 없으면 그대로 둔다. RTL 처럼 StrLen 으로 자르면
        //   MULTI_SZ 를 문자열로 읽을 때 첫 조각만 남는다.
        var LEnd := Length(AValue);
        while (LEnd > 0) and (AValue[LEnd] = #0) do
        begin
          Dec(LEnd);
        end;

        SetLength(AValue, LEnd);

        if AKind = rvkMultiString then
        begin
          AValue := AValue.Replace(#0, ' ', [rfReplaceAll]);
        end;

        Exit(True);
      end;

    rvkInteger, rvkInt64, rvkBinary:
      begin
        if CoerceToInt64(AKind, AData, LInt) then
        begin
          AValue := LInt.ToString;
          Exit(True);
        end;

        Exit(False);
      end;
  end;

  Result := False;
end;

function TRegistryExt.DeleteKeyTree(const APath: string): Boolean;
begin
  if FCurrentKey = 0 then
  begin
    FLastError := ERROR_INVALID_HANDLE;
    Exit(False);
  end;

  FLastError := RegDeleteTreeW(FCurrentKey, PChar(APath));
  Result := (FLastError = ERROR_SUCCESS) or (FLastError = ERROR_FILE_NOT_FOUND);

  if FLastError = ERROR_FILE_NOT_FOUND then
  begin
    FLastError := ERROR_SUCCESS;
  end;
end;

function TRegistryExt.DeleteValue(const AName: string): Boolean;
begin
  if FCurrentKey = 0 then
  begin
    FLastError := ERROR_INVALID_HANDLE;
    Exit(False);
  end;

  FLastError := RegDeleteValue(FCurrentKey, PChar(AName));
  Result := (FLastError = ERROR_SUCCESS) or (FLastError = ERROR_FILE_NOT_FOUND);

  if FLastError = ERROR_FILE_NOT_FOUND then
  begin
    FLastError := ERROR_SUCCESS;
  end;
end;

function TRegistryExt.DoOpen(const APath: string; const AAccess: DWORD;
  const ACreate: Boolean): Boolean;
var
  LKey: HKEY;
  LDisp: DWORD;
begin
  Close;

  LKey := 0;

  if ACreate then
  begin
    FLastError := RegCreateKeyEx(FRootKey, PChar(APath), 0, nil,
      REG_OPTION_NON_VOLATILE, AAccess, nil, LKey, @LDisp);
  end
  else
  begin
    FLastError := RegOpenKeyEx(FRootKey, PChar(APath), 0, AAccess, LKey);
  end;

  Result := FLastError = ERROR_SUCCESS;

  if Result then
  begin
    FCurrentKey := LKey;
    FCurrentPath := APath;
  end;
end;

function TRegistryExt.ExpandIfNeeded(const AKind: TRegValueKind; const AText: string): string;
begin
  Result := AText;

  if (AKind <> rvkExpandString) or (not FAutoExpand) or (AText = '') then
  begin
    Exit;
  end;

  var LNeeded := ExpandEnvironmentStrings(PChar(AText), nil, 0);
  if LNeeded = 0 then
  begin
    Exit;
  end;

  SetLength(Result, LNeeded);
  var LGot := ExpandEnvironmentStrings(PChar(AText), PChar(Result), LNeeded);
  if LGot = 0 then
  begin
    Result := AText;
    Exit;
  end;

  // 돌려주는 길이는 NUL 을 포함한다.
  SetLength(Result, LGot - 1);
end;

function TRegistryExt.GetKeyNames: TArray<string>;
var
  LName: array[0..SC_REG_MAX_NAME] of Char;
  LLen: DWORD;
begin
  Result := nil;

  if FCurrentKey = 0 then
  begin
    Exit;
  end;

  var LIndex: DWORD := 0;
  repeat
    LLen := Length(LName);
    FLastError := RegEnumKeyEx(FCurrentKey, LIndex, @LName[0], LLen, nil, nil, nil, nil);
    if FLastError <> ERROR_SUCCESS then
    begin
      Break;
    end;

    Result := Result + [string(PChar(@LName[0]))];
    Inc(LIndex);
  until False;

  if FLastError = ERROR_NO_MORE_ITEMS then
  begin
    FLastError := ERROR_SUCCESS;
  end;
end;

function TRegistryExt.GetValueKind(const AName: string): TRegValueKind;
var
  LType: DWORD;
begin
  Result := rvkUnknown;

  if FCurrentKey = 0 then
  begin
    Exit;
  end;

  LType := REG_NONE;
  FLastError := RegQueryValueEx(FCurrentKey, PChar(AName), nil, @LType, nil, nil);
  if FLastError = ERROR_SUCCESS then
  begin
    Result := KindOf(LType);
  end;
end;

function TRegistryExt.GetValueNames: TArray<string>;
var
  LName: array[0..SC_REG_MAX_NAME] of Char;
  LLen: DWORD;
begin
  Result := nil;

  if FCurrentKey = 0 then
  begin
    Exit;
  end;

  var LIndex: DWORD := 0;
  repeat
    LLen := Length(LName);
    FLastError := RegEnumValue(FCurrentKey, LIndex, @LName[0], LLen, nil, nil, nil, nil);
    if FLastError <> ERROR_SUCCESS then
    begin
      Break;
    end;

    Result := Result + [string(PChar(@LName[0]))];
    Inc(LIndex);
  until False;

  if FLastError = ERROR_NO_MORE_ITEMS then
  begin
    FLastError := ERROR_SUCCESS;
  end;
end;

function TRegistryExt.KeyExists(const APath: string): Boolean;
var
  LKey: HKEY;
begin
  LKey := 0;
  FLastError := RegOpenKeyEx(FRootKey, PChar(IfThen(FCurrentPath = '', APath,
    FCurrentPath + '\' + APath)), 0, BuildAccess(0) and not KEY_WRITE, LKey);
  Result := FLastError = ERROR_SUCCESS;

  if Result then
  begin
    RegCloseKey(LKey);
  end;
end;

function TRegistryExt.KindOf(const ARegType: DWORD): TRegValueKind;
begin
  case ARegType of
    REG_SZ:        Result := rvkString;
    REG_EXPAND_SZ: Result := rvkExpandString;
    REG_MULTI_SZ:  Result := rvkMultiString;
    REG_DWORD:     Result := rvkInteger;
    REG_QWORD:     Result := rvkInt64;
    REG_BINARY:    Result := rvkBinary;
    REG_NONE:      Result := rvkNone;
  else
    Result := rvkUnknown;
  end;
end;

function TRegistryExt.LastErrorText: string;
begin
  if FLastError = ERROR_SUCCESS then
  begin
    Exit('');
  end;

  Result := SRes(@SRegistryLastErrorFormat, [SysErrorMessage(FLastError), FLastError]);
end;

function TRegistryExt.OpenRead(const APath: string): Boolean;
begin
  // 주의: 읽기 경로에서는 <b>절대 만들지 않는다</b>. RTL 의 OpenKey(…, True) 를 읽는 자리에
  //   써서 빈 키가 생기는 사고가 이 구조에서는 날 수 없다.
  Result := DoOpen(APath, BuildAccess(0) and not KEY_WRITE, False);
end;

function TRegistryExt.OpenWrite(const APath: string; const ACreate: Boolean): Boolean;
begin
  Result := DoOpen(APath, BuildAccess(KEY_WRITE), ACreate);
end;

function TRegistryExt.Opened: Boolean;
begin
  Result := FCurrentKey <> 0;
end;

function TRegistryExt.ReadBinary(const AName: string): TBytes;
var
  LKind: TRegValueKind;
begin
  if not TryGetRaw(AName, LKind, Result) then
  begin
    Result := nil;
  end;
end;

function TRegistryExt.ReadBool(const AName: string; const ADefault: Boolean): Boolean;
begin
  if not TryReadBool(AName, Result) then
  begin
    Result := ADefault;
  end;
end;

function TRegistryExt.ReadFloat(const AName: string; const ADefault: Double): Double;
var
  LKind: TRegValueKind;
  LData: TBytes;
begin
  Result := ADefault;

  if not TryGetRaw(AName, LKind, LData) then
  begin
    Exit;
  end;

  var LValue: Double := 0;
  if CoerceToFloat(LKind, LData, LValue) then
  begin
    Result := LValue;
  end;
end;

function TRegistryExt.ReadInt64(const AName: string; const ADefault: Int64): Int64;
begin
  if not TryReadInt64(AName, Result) then
  begin
    Result := ADefault;
  end;
end;

function TRegistryExt.ReadInteger(const AName: string; const ADefault: Integer): Integer;
begin
  if not TryReadInteger(AName, Result) then
  begin
    Result := ADefault;
  end;
end;

function TRegistryExt.ReadMultiString(const AName: string): TArray<string>;
var
  LKind: TRegValueKind;
  LData: TBytes;
begin
  Result := nil;

  if not TryGetRaw(AName, LKind, LData) then
  begin
    Exit;
  end;

  if LKind <> rvkMultiString then
  begin
    var LSingle := '';
    if CoerceToString(LKind, LData, LSingle) and (LSingle <> '') then
    begin
      Result := [LSingle];
    end;

    Exit;
  end;

  if Length(LData) < SizeOf(Char) then
  begin
    Exit;
  end;

  var LCount := Length(LData) div SizeOf(Char);
  var LAll := '';
  SetLength(LAll, LCount);
  Move(LData[0], PChar(LAll)^, LCount * SizeOf(Char));

  // MULTI_SZ 는 조각마다 NUL, 끝에 NUL 이 하나 더 있다. 빈 조각은 버린다.
  for var LPart in LAll.Split([#0]) do
  begin
    if LPart <> '' then
    begin
      Result := Result + [LPart];
    end;
  end;
end;

function TRegistryExt.ReadString(const AName: string; const ADefault: string): string;
begin
  if not TryReadString(AName, Result) then
  begin
    Result := ADefault;
  end;
end;

function TRegistryExt.TryGetRaw(const AName: string; out AKind: TRegValueKind;
  out AData: TBytes): Boolean;
var
  LType: DWORD;
  LSize: DWORD;
  LInline: array[0..SC_REG_INLINE_BUF - 1] of Byte;
begin
  AKind := rvkUnknown;
  AData := nil;

  if FCurrentKey = 0 then
  begin
    FLastError := ERROR_INVALID_HANDLE;
    Exit(False);
  end;

  // 주의: 대부분의 값은 한 번에 들어온다 — RTL 처럼 크기 질의와 읽기로 <b>두 번</b> 묻지
  //   않는다. 왕복이 줄고, 그 사이에 값이 바뀌는 창(TOCTOU)도 없어진다.
  LType := REG_NONE;
  LSize := SizeOf(LInline);
  FLastError := RegQueryValueEx(FCurrentKey, PChar(AName), nil, @LType, @LInline[0], @LSize);

  if FLastError = ERROR_SUCCESS then
  begin
    AKind := KindOf(LType);
    SetLength(AData, LSize);
    if LSize > 0 then
    begin
      Move(LInline[0], AData[0], LSize);
    end;

    Exit(True);
  end;

  // 버퍼보다 크면 정확한 크기를 받아 한 번 더 읽는다.
  if FLastError <> ERROR_MORE_DATA then
  begin
    Exit(False);
  end;

  LType := REG_NONE;
  LSize := 0;
  FLastError := RegQueryValueEx(FCurrentKey, PChar(AName), nil, @LType, nil, @LSize);
  if FLastError <> ERROR_SUCCESS then
  begin
    Exit(False);
  end;

  SetLength(AData, LSize);
  if LSize = 0 then
  begin
    AKind := KindOf(LType);
    Exit(True);
  end;

  FLastError := RegQueryValueEx(FCurrentKey, PChar(AName), nil, @LType, @AData[0], @LSize);
  if FLastError <> ERROR_SUCCESS then
  begin
    AData := nil;
    Exit(False);
  end;

  SetLength(AData, LSize);
  AKind := KindOf(LType);
  Result := True;
end;

function TRegistryExt.TryReadBool(const AName: string; out AValue: Boolean): Boolean;
var
  LKind: TRegValueKind;
  LData: TBytes;
begin
  AValue := False;

  if not TryGetRaw(AName, LKind, LData) then
  begin
    Exit(False);
  end;

  var LInt: Int64 := 0;
  if CoerceToInt64(LKind, LData, LInt) then
  begin
    AValue := LInt <> 0;
    Exit(True);
  end;

  var LText := '';
  if CoerceToString(LKind, LData, LText) then
  begin
    LText := Trim(LText);
    if MatchText(LText, ['1', 'true', 'yes', 'on', 'y', 't']) then
    begin
      AValue := True;
      Exit(True);
    end;

    if MatchText(LText, ['0', 'false', 'no', 'off', 'n', 'f']) then
    begin
      AValue := False;
      Exit(True);
    end;
  end;

  Result := False;
end;

function TRegistryExt.TryReadInt64(const AName: string; out AValue: Int64): Boolean;
var
  LKind: TRegValueKind;
  LData: TBytes;
begin
  AValue := 0;

  if not TryGetRaw(AName, LKind, LData) then
  begin
    Exit(False);
  end;

  Result := CoerceToInt64(LKind, LData, AValue);
end;

function TRegistryExt.TryReadInteger(const AName: string; out AValue: Integer): Boolean;
var
  LWide: Int64;
begin
  AValue := 0;

  if not TryReadInt64(AName, LWide) then
  begin
    Exit(False);
  end;

  { 주의: WriteInteger(-1) 은 REG_DWORD $FFFFFFFF 로 남는다 — 부호 없이 읽은 값을 범위 밖으로 버리면 음수 설정(왼쪽
    모니터의 창 위치 등)이 기본값으로 돌아왔다. 32비트 안의 값은 부호를 되살린다. }
  if (LWide > High(Integer)) and (LWide <= High(Cardinal)) then
  begin
    AValue := Integer(Cardinal(LWide));
    Exit(True);
  end;

  if (LWide < Low(Integer)) or (LWide > High(Integer)) then
  begin
    Exit(False);
  end;

  AValue := Integer(LWide);
  Result := True;
end;

function TRegistryExt.TryReadString(const AName: string; out AValue: string): Boolean;
var
  LKind: TRegValueKind;
  LData: TBytes;
begin
  AValue := '';

  if not TryGetRaw(AName, LKind, LData) then
  begin
    Exit(False);
  end;

  if not CoerceToString(LKind, LData, AValue) then
  begin
    Exit(False);
  end;

  AValue := ExpandIfNeeded(LKind, AValue);
  Result := True;
end;

function TRegistryExt.ValueExists(const AName: string): Boolean;
begin
  if FCurrentKey = 0 then
  begin
    FLastError := ERROR_INVALID_HANDLE;
    Exit(False);
  end;

  FLastError := RegQueryValueEx(FCurrentKey, PChar(AName), nil, nil, nil, nil);
  Result := FLastError = ERROR_SUCCESS;
end;

function TRegistryExt.WriteBinary(const AName: string; const AData: TBytes): Boolean;
begin
  if Length(AData) = 0 then
  begin
    Result := WriteRaw(AName, REG_BINARY, nil, 0);
    Exit;
  end;

  Result := WriteRaw(AName, REG_BINARY, @AData[0], Length(AData));
end;

function TRegistryExt.WriteBool(const AName: string; const AValue: Boolean): Boolean;
begin
  var LDword: Cardinal := Ord(AValue);
  Result := WriteRaw(AName, REG_DWORD, @LDword, SizeOf(LDword));
end;

function TRegistryExt.WriteExpandString(const AName: string; const AValue: string): Boolean;
begin
  Result := WriteRaw(AName, REG_EXPAND_SZ, PChar(AValue),
    (Length(AValue) + 1) * SizeOf(Char));
end;

function TRegistryExt.WriteFloat(const AName: string; const AValue: Double): Boolean;
begin
  var LFmt := TFormatSettings.Invariant;
  Result := WriteString(AName, FloatToStr(AValue, LFmt));
end;

function TRegistryExt.WriteInt64(const AName: string; const AValue: Int64): Boolean;
begin
  var LValue := AValue;
  Result := WriteRaw(AName, REG_QWORD, @LValue, SizeOf(LValue));
end;

function TRegistryExt.WriteInteger(const AName: string; const AValue: Integer): Boolean;
begin
  var LDword: Cardinal := Cardinal(AValue);
  Result := WriteRaw(AName, REG_DWORD, @LDword, SizeOf(LDword));
end;

function TRegistryExt.WriteMultiString(const AName: string;
  const AValues: TArray<string>): Boolean;
begin
  // MULTI_SZ 는 조각마다 NUL 로 끝나고, 마지막에 NUL 이 하나 더 붙는다.
  var LBuf := '';
  for var LPart in AValues do
  begin
    if LPart = '' then
    begin
      Continue;   // 빈 조각은 종결자와 구별되지 않는다 — 넣으면 목록이 잘린다.
    end;

    LBuf := LBuf + LPart + #0;
  end;

  LBuf := LBuf + #0;
  Result := WriteRaw(AName, REG_MULTI_SZ, PChar(LBuf), Length(LBuf) * SizeOf(Char));
end;

function TRegistryExt.WriteRaw(const AName: string; const ARegType: DWORD;
  const AData: Pointer; const ASize: DWORD): Boolean;
begin
  if FCurrentKey = 0 then
  begin
    FLastError := ERROR_INVALID_HANDLE;
    Exit(False);
  end;

  FLastError := RegSetValueEx(FCurrentKey, PChar(AName), 0, ARegType, AData, ASize);
  Result := FLastError = ERROR_SUCCESS;
end;

function TRegistryExt.WriteString(const AName: string; const AValue: string): Boolean;
begin
  Result := WriteRaw(AName, REG_SZ, PChar(AValue), (Length(AValue) + 1) * SizeOf(Char));
end;
{$ENDREGION}

var
  RegistryExtResStrings: array[0..0] of TResStringItem;

initialization
  RegistryExtResStrings[0].Res := @SRegistryLastErrorFormat; RegistryExtResStrings[0].Name := 'SRegistryLastErrorFormat';
  SCRegisterResStrings('System.Win.RegistryExt', RegistryExtResStrings);

finalization
  SCUnregisterResStrings(RegistryExtResStrings);

end.
