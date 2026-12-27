/// <summary>
///   WMI 조회. WQL 하나를 이름과 값의 줄들로 돌려줍니다. 읽기만 합니다.
/// </summary>
/// <remarks>
///   <code>
///   for var Row in TWmi.Query('SELECT Name, DriverVersion FROM Win32_VideoController') do
///     Memo1.Lines.Add(Row.Text('Name') + ' ' + Row.Text('DriverVersion'));
///   </code>
///
///   <para><b>먼저 <c>System.SysInfo</c> 를 볼 것.</b> 장비, CPU, 메모리, 디스크, 네트워크는 <c>TSysInfo</c> 가 WMI 없이 훨씬 빨리
///   준다. 여기는 거기에 없는 드문 정보를 얻는 길이다.</para>
///   <para><b>느리다.</b> 수십 ms 에서 몇 초까지 걸리고, 이 PC 의 WMI 가 고장 나 있으면 답이 없기도 하다. 그래서 시간 한도가 있고
///   (기본 15초) 넘으면 예외가 난다. 화면이 있는 앱에서는 작업 스레드에서 부른다. <c>Win32_Product</c> 는 조회만으로 설치된
///   프로그램을 검사하고 고치기까지 하므로 쓰지 않는다(<c>TSysInfo.InstalledPrograms</c>).</para>
///   <para><b>스레드.</b> 어느 스레드에서 불러도 되고 COM 을 미리 준비하지 않아도 된다. 조회는 안에서 만든 스레드가 한다.</para>
/// </remarks>
unit System.Wmi;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants;
{$ENDREGION}

const
  WMI_TIMEOUT_MS = 15000;
  WMI_NAMESPACE = 'ROOT\CIMV2';

type
  /// <summary>조회하지 못했을 때의 예외. <c>ErrorCode</c> 는 HRESULT 이고, 시간 한도를 넘겼으면 <c>ERROR_TIMEOUT</c>.</summary>
  EWmi = class(EOSError);

  /// <summary>속성 하나.</summary>
  /// <remarks>
  ///   WMI 는 64비트 수와 날짜를 글로 준다. 여기서는 <c>Int64</c>, <c>UInt64</c>, <c>TDateTime</c>(이 PC 의 시각)으로 바꿔 둔다.
  ///   값이 없으면 <c>Null</c>, 여럿이면 variant 배열이고, 안에 든 객체는 MOF 글이다.
  /// </remarks>
  TWmiValue = record
    Name: string;
    Value: Variant;
  end;

  /// <summary>줄 하나.</summary>
  TWmiRow = record
  strict private
    function GetItem(const AName: string): Variant;
  public
    /// <summary>모든 속성. 클래스에 적힌 차례다.</summary>
    Values: TArray<TWmiValue>;

    /// <summary>이름으로 찾는다. 대소문자는 가리지 않는다.</summary>
    function Find(const AName: string; out AValue: Variant): Boolean;
    /// <summary>글로. 값이 없으면 빈 글, 배열은 쉼표로 잇는다.</summary>
    function Text(const AName: string): string;
    /// <summary>값이 없는지(<c>Null</c>).</summary>
    function IsNull(const AName: string): Boolean;

    /// <summary>값. 조회에 없는 이름이면 예외가 난다.</summary>
    property Items[const AName: string]: Variant read GetItem; default;
  end;

  /// <summary>WMI 조회.</summary>
  TWmi = class
  public
    /// <summary>조회한다. 맞는 것이 없으면 빈 배열이고, 조회하지 못했으면 예외다.</summary>
    /// <param name="AWql"><c>SELECT ... FROM ... WHERE ...</c>. 쓸 속성만 적으면 빨라진다.</param>
    /// <param name="ATimeoutMs">시간 한도(ms).</param>
    class function Query(const AWql: string; const ANamespace: string = WMI_NAMESPACE; ATimeoutMs: Cardinal = WMI_TIMEOUT_MS):
      TArray<TWmiRow>; static;

    /// <summary>글을 WQL 의 값으로: 작은따옴표를 두르고 안의 따옴표와 <c>\</c> 를 바꾼다.</summary>
    class function Quote(const AText: string): string; static;
  end;

resourcestring
  SWmiFailed = 'WMI 조회를 하지 못했습니다: %s';
  SWmiTimeout = 'WMI 가 제한 시간(%d ms) 안에 답하지 않았습니다. 이 PC 의 Windows Management Instrumentation 서비스를 확인하십시오.';
  SWmiDenied = 'WMI 조회를 할 권한이 없습니다. 관리자로 실행해야 할 수 있습니다: %s';
  SWmiBadQuery = 'WQL 이 올바르지 않습니다: %s';
  SWmiNoClass = '이 PC 의 WMI 에 없는 클래스나 속성입니다: %s';
  SWmiNoNamespace = '이 PC 의 WMI 에 없는 네임스페이스입니다: %s';
  SWmiNoValue = '조회한 줄에 없는 속성입니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.Lang,
  System.SyncObjs,
  Winapi.Windows,
  Win32.Foundation,
  Win32.System.Com,
  Win32.System.Variant,
  Win32.System.Wmi;
{$ENDREGION}

const
  { 멈추라고 했는지 보는 간격 }
  STEP_MS = 200;
  RPC_C_AUTHN_WINNT = 10;
  RPC_C_AUTHZ_NONE = 0;
  CLSID_WBEM_LOCATOR: TGUID = '{4590F811-1D3A-11D0-891F-00AA004B2E24}';

type
  { 조회 하나. 부른 쪽과 스레드가 함께 쥔다: 시간 한도를 넘겨 부른 쪽이 떠나도 스레드가 끝까지 쓸 수 있다. }
  IWmiJob = interface
    ['{0B8E8C35-6A0F-4B0B-8E9A-3A1C7F5D2E94}']
    procedure Execute;
    function  WaitRows(ATimeoutMs: Cardinal): TArray<TWmiRow>;
  end;

  TWmiJob = class(TInterfacedObject, IWmiJob)
  strict private
    FCancelled: Boolean;
    FDone: TEvent;
    FErrorCode: HRESULT;
    FErrorText: string;
    FNamespace: string;
    FRows: TArray<TWmiRow>;
    FWql: string;
    procedure Check(ACode: HRESULT);
    function  Connect: IWbemServices;
    procedure ReadAll;
    function  ReadRow(const AObject: IWbemClassObject): TWmiRow;
  public
    constructor Create(const AWql, ANamespace: string);
    destructor Destroy; override;

    procedure Execute;
    function  WaitRows(ATimeoutMs: Cardinal): TArray<TWmiRow>;
  end;

{ WMI 의 오류 글은 Windows 의 것이 아니라 wmiutils.dll 에 있다 }
function WmiErrorText(ACode: HRESULT): string;
begin
  Result := '';
  var Folder: array[0..MAX_PATH] of WideChar;
  GetSystemDirectoryW(@Folder[0], Length(Folder));
  var Source := LoadLibraryExW(PWideChar(string(PWideChar(@Folder[0])) + '\wbem\wmiutils.dll'), 0, LOAD_LIBRARY_AS_DATAFILE);
  var Flags: Cardinal := FORMAT_MESSAGE_FROM_SYSTEM or FORMAT_MESSAGE_IGNORE_INSERTS;
  if Source <> 0 then
    Flags := Flags or FORMAT_MESSAGE_FROM_HMODULE;

  var Buffer: array[0..1023] of WideChar;
  var Count := FormatMessageW(Flags, Pointer(Source), Cardinal(ACode), 0, @Buffer[0], Length(Buffer), nil);
  SetString(Result, PWideChar(@Buffer[0]), Count);
  Result := (Result.Trim + ' (0x' + IntToHex(Cardinal(ACode), 8) + ')').Trim;
  if Source <> 0 then
    FreeLibrary(Source);
end;

procedure RaiseWmi(ACode: HRESULT; const AMessage: string);
begin
  var Error := EWmi.Create(AMessage);
  Error.ErrorCode := ACode;
  raise Error;
end;

{ 20261227093000.123456+540: 끝은 UTC 와의 차이(분). 기간(..:000)과 * 가 든 것은 날짜가 아니다. }
function TryCimDate(const AText: string; out ATime: TDateTime): Boolean;
begin
  Result := False;
  if (AText.Length <> 25) or not CharInSet(AText.Chars[21], ['+', '-']) then
    Exit;

  var Parts: array[0..6] of Integer;
  const STARTS: array[0..6] of Integer = (0, 4, 6, 8, 10, 12, 22);
  const COUNTS: array[0..6] of Integer = (4, 2, 2, 2, 2, 2, 3);
  for var I := 0 to High(Parts) do
  begin
    if not TryStrToInt(AText.Substring(STARTS[I], COUNTS[I]), Parts[I]) then
      Exit;
  end;

  var Universal: TDateTime;
  if not TryEncodeDateTime(Parts[0], Parts[1], Parts[2], Parts[3], Parts[4], Parts[5], 0, Universal) then
    Exit;
  if AText.Chars[21] = '-' then
    Parts[6] := -Parts[6];
  ATime := TTimeZone.Local.ToLocalTime(IncMinute(Universal, -Parts[6]));
  Result := True;
end;

function ObjectText(const AObject: IUnknown): Variant;
begin
  Result := Null;
  var Native: IWbemClassObject;
  if not Supports(AObject, IWbemClassObject, Native) then
    Exit;
  var Raw: BSTR := nil;
  if Native.GetObjectText(0, Raw) >= 0 then
    Result := string(PWideChar(Raw));
  SysFreeString(Raw);
end;

{ WMI 의 형식대로: 64비트 수와 날짜는 글로, 부호 없는 32비트 수는 음수로 온다 }
function Decode(const AValue: Variant; ACimType: Integer): Variant;
begin
  Result := AValue;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    Exit(Null);

  if (VarType(AValue) and varTypeMask) in [varUnknown, varDispatch] then
  begin
    if not VarIsArray(AValue) then
      Exit(ObjectText(IUnknown(AValue)));
    { 객체는 이 스레드 밖으로 내보내지 않는다 }
    Result := VarArrayCreate([VarArrayLowBound(AValue, 1), VarArrayHighBound(AValue, 1)], varVariant);
    for var I := VarArrayLowBound(AValue, 1) to VarArrayHighBound(AValue, 1) do
      Result[I] := ObjectText(IUnknown(AValue[I]));
    Exit;
  end;
  if VarIsArray(AValue) then
    Exit;

  case ACimType of
    CIM_UINT32:
      Result := Int64(Cardinal(Integer(AValue)));
    CIM_SINT64:
      Result := StrToInt64(string(AValue));
    CIM_UINT64:
      Result := StrToUInt64(string(AValue));
    CIM_DATETIME:
      begin
        var Time: TDateTime;
        if TryCimDate(string(AValue), Time) then
          Result := Time;
      end;
  end;
end;

{$REGION 'TWmiRow'}
function TWmiRow.Find(const AName: string; out AValue: Variant): Boolean;
begin
  AValue := Null;
  for var Item in Values do
  begin
    if SameText(Item.Name, AName) then
    begin
      AValue := Item.Value;
      Exit(True);
    end;
  end;
  Result := False;
end;

function TWmiRow.GetItem(const AName: string): Variant;
begin
  if not Find(AName, Result) then
    raise EArgumentException.Create(SRes(@SWmiNoValue, [AName]));
end;

function TWmiRow.IsNull(const AName: string): Boolean;
begin
  Result := VarIsNull(GetItem(AName));
end;

function TWmiRow.Text(const AName: string): string;
begin
  var Value := GetItem(AName);
  if not VarIsArray(Value) then
    Exit(VarToStr(Value));

  Result := '';
  for var I := VarArrayLowBound(Value, 1) to VarArrayHighBound(Value, 1) do
  begin
    if I > VarArrayLowBound(Value, 1) then
      Result := Result + ', ';
    Result := Result + VarToStr(Value[I]);
  end;
end;
{$ENDREGION}

{$REGION 'TWmiJob'}
constructor TWmiJob.Create(const AWql, ANamespace: string);
begin
  inherited Create;
  FWql := AWql;
  FNamespace := ANamespace;
  FDone := TEvent.Create(nil, True, False, '');
end;

destructor TWmiJob.Destroy;
begin
  FDone.Free;
  inherited;
end;

procedure TWmiJob.Check(ACode: HRESULT);
begin
  if ACode >= 0 then
    Exit;

  case Cardinal(ACode) of
    Cardinal(WBEM_E_ACCESS_DENIED), Cardinal(E_ACCESSDENIED):
      RaiseWmi(ACode, SRes(@SWmiDenied, [FWql]));
    Cardinal(WBEM_E_INVALID_QUERY), Cardinal(WBEM_E_UNPARSABLE_QUERY):
      RaiseWmi(ACode, SRes(@SWmiBadQuery, [FWql]));
    Cardinal(WBEM_E_INVALID_CLASS), Cardinal(WBEM_E_NOT_FOUND):
      RaiseWmi(ACode, SRes(@SWmiNoClass, [FWql]));
    Cardinal(WBEM_E_INVALID_NAMESPACE):
      RaiseWmi(ACode, SRes(@SWmiNoNamespace, [FNamespace]));
  else
    RaiseWmi(ACode, SRes(@SWmiFailed, [WmiErrorText(ACode)]));
  end;
end;

function TWmiJob.Connect: IWbemServices;
begin
  Result := nil;
  var Locator: IWbemLocator := nil;
  Check(CoCreateInstance(CLSID_WBEM_LOCATOR, nil, CLSCTX_INPROC_SERVER, IWbemLocator, Locator));

  var Path := SysAllocString(PWideChar(FNamespace));
  try
    Check(Locator.ConnectServer(Path, nil, nil, nil, WBEM_FLAG_CONNECT_USE_MAX_WAIT, nil, nil, Result));
  finally
    SysFreeString(Path);
  end;
  Check(CoSetProxyBlanket(Result, RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, nil, RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nil, 0));
end;

procedure TWmiJob.Execute;
begin
  var Opened := CoInitializeEx(nil, COINIT_MULTITHREADED) >= 0;
  try
    try
      ReadAll;
    except
      on E: Exception do
      begin
        FErrorText := E.Message;
        FErrorCode := if E is EOSError then EOSError(E).ErrorCode else E_FAIL;
      end;
    end;
  finally
    if Opened then
      CoUninitialize;
    FDone.SetEvent;
  end;
end;

procedure TWmiJob.ReadAll;
begin
  { 인터페이스는 이 메서드 안에서 놓인다: CoUninitialize 보다 먼저여야 한다 }
  var Services := Connect;
  var Language := SysAllocString('WQL');
  var Wql := SysAllocString(PWideChar(FWql));
  var Items: IEnumWbemClassObject := nil;
  try
    Check(Services.ExecQuery(Language, Wql, WBEM_FLAG_FORWARD_ONLY or WBEM_FLAG_RETURN_IMMEDIATELY, nil, Items));
  finally
    SysFreeString(Wql);
    SysFreeString(Language);
  end;
  Check(CoSetProxyBlanket(Items, RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, nil, RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nil, 0));

  while not FCancelled do
  begin
    var Item: IWbemClassObject := nil;
    var Count: Cardinal := 0;
    var Code := Items.Next(STEP_MS, 1, @Item, Count);
    Check(Code);
    if Count > 0 then
      FRows := FRows + [ReadRow(Item)]
    else if Code <> WBEM_S_TIMEDOUT then
      Exit;
  end;
end;

function TWmiJob.ReadRow(const AObject: IWbemClassObject): TWmiRow;
begin
  Result.Values := nil;
  Check(AObject.BeginEnumeration(WBEM_FLAG_NONSYSTEM_ONLY));
  while True do
  begin
    var Name: BSTR := nil;
    var Native: Variant := Unassigned;
    var CimType := 0;
    var Code := AObject.Next(0, Name, VARIANT_(TVarData(Native)), @CimType, nil);
    Check(Code);
    if Code = WBEM_S_NO_MORE_DATA then
      Break;

    var Item: TWmiValue;
    Item.Name := string(PWideChar(Name));
    SysFreeString(Name);
    Item.Value := Decode(Native, CimType);
    Result.Values := Result.Values + [Item];
  end;
  AObject.EndEnumeration;
end;

function TWmiJob.WaitRows(ATimeoutMs: Cardinal): TArray<TWmiRow>;
begin
  if FDone.WaitFor(ATimeoutMs) <> wrSignaled then
  begin
    FCancelled := True;
    RaiseWmi(ERROR_TIMEOUT, SRes(@SWmiTimeout, [ATimeoutMs]));
  end;
  if FErrorText <> '' then
    RaiseWmi(FErrorCode, FErrorText);
  Result := FRows;
end;
{$ENDREGION}

{$REGION 'TWmi'}
class function TWmi.Query(const AWql, ANamespace: string; ATimeoutMs: Cardinal): TArray<TWmiRow>;
begin
  { WMI 는 빈 글에 "매개 변수가 잘못되었다"고만 한다 }
  if AWql.Trim = '' then
    RaiseWmi(WBEM_E_INVALID_QUERY, SRes(@SWmiBadQuery, [AWql]));

  var Job: IWmiJob := TWmiJob.Create(AWql, ANamespace);
  TThread.CreateAnonymousThread(
    procedure
    begin
      Job.Execute;
    end).Start;
  Result := Job.WaitRows(ATimeoutMs);
end;

class function TWmi.Quote(const AText: string): string;
begin
  Result := '''' + AText.Replace('\', '\\').Replace('''', '\''') + '''';
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  WmiResStrings: array[0..6] of TResStringItem;

initialization
  WmiResStrings[0].Res := @SWmiFailed; WmiResStrings[0].Name := 'SWmiFailed';
  WmiResStrings[1].Res := @SWmiTimeout; WmiResStrings[1].Name := 'SWmiTimeout';
  WmiResStrings[2].Res := @SWmiDenied; WmiResStrings[2].Name := 'SWmiDenied';
  WmiResStrings[3].Res := @SWmiBadQuery; WmiResStrings[3].Name := 'SWmiBadQuery';
  WmiResStrings[4].Res := @SWmiNoClass; WmiResStrings[4].Name := 'SWmiNoClass';
  WmiResStrings[5].Res := @SWmiNoNamespace; WmiResStrings[5].Name := 'SWmiNoNamespace';
  WmiResStrings[6].Res := @SWmiNoValue; WmiResStrings[6].Name := 'SWmiNoValue';
  RegisterLangStrings('System.Wmi', WmiResStrings);

finalization
  UnregisterLangStrings(WmiResStrings);

end.
