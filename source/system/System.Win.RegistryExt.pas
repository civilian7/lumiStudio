/// <summary>
///   Windows registry access: a class where reads can be given a default.
///   It calls the Win32 API directly instead of wrapping the RTL's <c>TRegistry</c>.
/// </summary>
/// <remarks>
///   Warning: why the RTL <c>TRegistry</c> is not used:
///   <para>1. A default cannot be given. The overloads that take <c>Default</c> are not on <c>TRegistry</c> but only
///   on <c>TRegIniFile</c> and <c>TRegistryIniFile</c>, so using them means switching to another, INI-shaped
///   abstraction.</para>
///   <para>2. Warning: handling of a "missing value" differs by type. <c>ReadString</c> and
///   <c>ReadMultiString</c> quietly give an empty value (<c>GetDataSize</c> returns -1 and that is filtered with
///   <c>Len &gt; 0</c>), while <c>ReadInteger</c>, <c>ReadBool</c>, <c>ReadFloat</c>, <c>ReadInt64</c>,
///   <c>ReadCurrency</c>, <c>ReadDate</c>, <c>ReadTime</c> and <c>ReadDateTime</c> raise
///   <c>ERegistryException</c> (straight to <c>GetData</c>). The call site cannot tell them apart: the "empty if
///   missing" learned with <c>ReadString</c> becomes an exception in <c>ReadInteger</c>.</para>
///   <para>3. It raises when the type differs even slightly. Reading <c>'42'</c> (REG_SZ) with <c>ReadInteger</c>
///   is an exception. Keys of other apps and the OS mix types.</para>
///   <para>4. It does not expand REG_EXPAND_SZ. <c>%SystemRoot%\...</c> comes out literally.</para>
///   <para>5. An empty value and a missing value cannot be told apart. Both are <c>''</c>, so you have to ask once
///   more with <c>ValueExists</c> (two round trips + TOCTOU).</para>
///   <para>6. Warning: <c>TRegistry.Create</c> without arguments is <c>KEY_ALL_ACCESS</c>, so a non-administrator
///   cannot even read HKLM. And since <c>OpenKey</c> only returns False, it passes quietly as if "nothing was found"
///   without blowing up: it never shows on an elevated development PC and appears as "only on some
///   computers".</para>
///   <para>The cost had already piled up in this repository: among the files in real use, half of the reads put
///   <c>ValueExists</c> first, and so the default ended up somewhere other than where the value is read.</para>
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
  /// <summary>Selects the 32/64-bit registry view (WOW64).</summary>
  TRegistryView = (
    rvDefault,
    rvNative64,
    rvNative32
  );

  /// <summary>Raw kind of a registry value.</summary>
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

  /// <summary>Enumeration helper that turns a registry value kind into its Win32 type name.</summary>
  TRegValueKindHelper = record helper for TRegValueKind
    /// <summary>Returns the Win32 type name such as <c>REG_SZ</c>. <c>UNKNOWN</c> if there is no matching name.</summary>
    function ToString: string;
  end;

  /// <summary>
  ///   Opens one registry key and reads and writes values.
  ///   Reads never raise an exception: a missing value or a different type returns the default.
  /// </summary>
  /// <remarks>
  ///   Warning: read-only is the default. The constructor's default access right is <c>KEY_READ</c>, and
  ///   <see cref="OpenRead"/> does not create keys. To write, create with the access right given explicitly and open
  ///   with <see cref="OpenWrite"/>: code that only reads cannot create a key by mistake, by construction.
  ///   <para>Warning: not thread-safe. Create a separate instance per thread.</para>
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
    /// <summary>Creates the instance. No key is opened yet.</summary>
    /// <param name="AAccess">
    ///   Access rights. Default <c>KEY_READ</c>; to write, give <c>KEY_READ or KEY_WRITE</c>.
    /// </param>
    /// <param name="AView">
    ///   32/64-bit view. By default follows the bitness of the process.
    /// </param>
    /// <remarks>
    ///   Warning: the point is that the default is not <c>KEY_ALL_ACCESS</c>. The RTL's <c>TRegistry.Create</c> is
    ///   <c>KEY_ALL_ACCESS</c>, so it fails quietly when a non-administrator reads HKLM.
    /// </remarks>
    constructor Create(const AAccess: DWORD = KEY_READ;
      const AView: TRegistryView = rvDefault);
    destructor  Destroy; override;

    /// <summary>Closes the open key. Does nothing if none is open.</summary>
    procedure Close;

    /// <summary>Tells whether a value of that name really exists.</summary>
    /// <remarks>
    ///   Warning: there is no need to call this before reading: reads return the default.
    ///   Use it only when you must tell "missing" from "empty value", or use <c>TryRead…</c> instead (that is better,
    ///   being a single round trip).
    /// </remarks>
    function  ValueExists(const AName: string): Boolean;

    /// <summary>Tells whether the subkey exists. Does not create it.</summary>
    function  KeyExists(const APath: string): Boolean;

    /// <summary>Returns all subkey names. An empty array if there are none.</summary>
    function  GetKeyNames: TArray<string>;

    /// <summary>Returns all value names in this key. An empty array if there are none.</summary>
    /// <remarks>The default value (the unnamed value) comes in as an empty string.</remarks>
    function  GetValueNames: TArray<string>;

    /// <summary>Tells the raw kind of the value. <c>rvkUnknown</c> if missing.</summary>
    function  GetValueKind(const AName: string): TRegValueKind;

    /// <summary>Opens the key read-only. If it does not exist, returns False without creating it.</summary>
    /// <param name="APath">Path relative to the root (e.g. <c>'Software\Foo'</c>).</param>
    /// <returns>True if opened.</returns>
    function  OpenRead(const APath: string): Boolean;

    /// <summary>Opens the key writable.</summary>
    /// <param name="APath">Path relative to the root.</param>
    /// <param name="ACreate">Whether to create it if missing. Default True.</param>
    /// <returns>True if opened.</returns>
    /// <remarks>
    ///   Warning: if write access was not given to the constructor, it fails here
    ///   (<c>Create(KEY_READ or KEY_WRITE)</c>).
    /// </remarks>
    function  OpenWrite(const APath: string; const ACreate: Boolean = True): Boolean;

    /// <summary>Reads the value as a string. <paramref name="ADefault"/> if missing or unreadable.</summary>
    /// <remarks>
    ///   Converts to a string even if stored as a number. REG_EXPAND_SZ is returned with environment variables
    ///   expanded when <see cref="AutoExpand"/> is True (default).
    /// </remarks>
    function  ReadString(const AName: string; const ADefault: string = ''): string;

    /// <summary>Reads the value as an integer. <paramref name="ADefault"/> if missing or not a number.</summary>
    /// <remarks>Warning: also reads numbers stored as strings, such as <c>'42'</c>.</remarks>
    function  ReadInteger(const AName: string; const ADefault: Integer = 0): Integer;

    /// <summary>Reads the value as a 64-bit integer.</summary>
    function  ReadInt64(const AName: string; const ADefault: Int64 = 0): Int64;

    /// <summary>Reads the value as a Boolean.</summary>
    /// <remarks>
    ///   A number is True if not 0. For a string, <c>'1'</c>, <c>'true'</c>, <c>'yes'</c> and <c>'on'</c> count as True
    ///   (case-insensitive).
    /// </remarks>
    function  ReadBool(const AName: string; const ADefault: Boolean = False): Boolean;

    /// <summary>Reads the value as a floating-point number.</summary>
    /// <remarks>Warning: when stored as a string, the decimal point is '.' regardless of locale.</remarks>
    function  ReadFloat(const AName: string; const ADefault: Double = 0): Double;

    /// <summary>Reads a REG_MULTI_SZ. An empty array if missing.</summary>
    /// <remarks>If a single string is stored, returns it as an array of one element.</remarks>
    function  ReadMultiString(const AName: string): TArray<string>;

    /// <summary>Reads the value as raw bytes. An empty array if missing.</summary>
    function  ReadBinary(const AName: string): TBytes;

    /// <summary>If the value exists, reads it and returns True. Otherwise returns False without touching
/// <paramref name="AValue"/>.</summary>
    /// <remarks>Warning: use this when you must tell "missing" from "empty string".</remarks>
    function  TryReadString(const AName: string; out AValue: string): Boolean;

    /// <summary>If the value exists and is a number, reads it and returns True.</summary>
    function  TryReadInteger(const AName: string; out AValue: Integer): Boolean;

    /// <summary>If the value exists and is a number, reads it and returns True.</summary>
    function  TryReadInt64(const AName: string; out AValue: Int64): Boolean;

    /// <summary>If the value exists, reads it and returns True.</summary>
    function  TryReadBool(const AName: string; out AValue: Boolean): Boolean;

    /// <summary>Writes a string (REG_SZ).</summary>
    /// <returns>True on success. The reason for failure is in <see cref="LastError"/>.</returns>
    /// <remarks>Warning: writes do not raise exceptions, so the return value must be checked.</remarks>
    function  WriteString(const AName: string; const AValue: string): Boolean;

    /// <summary>Writes a string containing environment variables (REG_EXPAND_SZ).</summary>
    function  WriteExpandString(const AName: string; const AValue: string): Boolean;

    /// <summary>Writes an integer (REG_DWORD).</summary>
    function  WriteInteger(const AName: string; const AValue: Integer): Boolean;

    /// <summary>Writes a 64-bit integer (REG_QWORD).</summary>
    function  WriteInt64(const AName: string; const AValue: Int64): Boolean;

    /// <summary>Writes a Boolean (REG_DWORD 0/1).</summary>
    function  WriteBool(const AName: string; const AValue: Boolean): Boolean;

    /// <summary>Writes a floating-point number.</summary>
    /// <remarks>
    ///   Warning: it is written as a string (REG_SZ), with the decimal point fixed to <c>'.'</c>.
    ///   The RTL writes a <c>Double</c> as REG_BINARY, which regedit cannot read and which requires knowing the byte
    ///   layout to retrieve from another language.
    /// </remarks>
    function  WriteFloat(const AName: string; const AValue: Double): Boolean;

    /// <summary>Writes several strings (REG_MULTI_SZ).</summary>
    function  WriteMultiString(const AName: string; const AValues: TArray<string>): Boolean;

    /// <summary>Writes bytes as they are (REG_BINARY).</summary>
    function  WriteBinary(const AName: string; const AData: TBytes): Boolean;

    /// <summary>Deletes one value. True even if it did not exist.</summary>
    function  DeleteValue(const AName: string): Boolean;

    /// <summary>Deletes a subkey together with everything under it.</summary>
    /// <remarks>
    ///   Warning: <c>RegDeleteKey</c> fails when there are children: here <c>RegDeleteTree</c> removes it whole.
    /// </remarks>
    function  DeleteKeyTree(const APath: string): Boolean;

    /// <summary>Whether to expand environment variables when reading REG_EXPAND_SZ. Default True.</summary>
    /// <remarks>
    ///   Warning: the RTL does not expand and gives <c>%SystemRoot%\...</c> as it is. Since the meaning of that value
    ///   is "use it expanded", expanding is the default here. Turn it off if you need the original text.
    /// </remarks>
    property AutoExpand: Boolean read FAutoExpand write FAutoExpand;

    /// <summary>Relative path of the key open now. An empty string if closed.</summary>
    property CurrentPath: string read FCurrentPath;

    /// <summary>Last Win32 error code (<c>ERROR_SUCCESS</c>=0).</summary>
    property LastError: DWORD read FLastError;

    /// <summary>The last error as readable text. An empty string if there is no error.</summary>
    function  LastErrorText: string;

    /// <summary>Whether a key is open.</summary>
    function  Opened: Boolean;

    /// <summary>Root key. Default <c>HKEY_CURRENT_USER</c>.</summary>
    /// <remarks>Warning: changing it closes the open key.</remarks>
    property RootKey: HKEY read FRootKey write FRootKey;

    /// <summary>32/64-bit view.</summary>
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
  REG_INLINE_BUF = 512;

  // 이름 길이 상한(Win32 규약).
  REG_MAX_NAME = 16383;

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
  LName: array[0..REG_MAX_NAME] of Char;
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
  LName: array[0..REG_MAX_NAME] of Char;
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
  LInline: array[0..REG_INLINE_BUF - 1] of Byte;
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
  Result := WriteString(AName, FloatToStoredStr(AValue, LFmt));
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
  RegisterLangStrings('System.Win.RegistryExt', RegistryExtResStrings);

finalization
  UnregisterLangStrings(RegistryExtResStrings);

end.
