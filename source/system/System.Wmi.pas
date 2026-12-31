/// <summary>
///   WMI query. Returns one WQL as rows of names and values. Read only.
/// </summary>
/// <remarks>
///   <code>
///   for var Row in TWmi.Query('SELECT Name, DriverVersion FROM Win32_VideoController') do
///     Memo1.Lines.Add(Row.Text('Name') + ' ' + Row.Text('DriverVersion'));
///   </code>
///
///   <para>Look at <c>System.SysInfo</c> first. <c>TSysInfo</c> gives machine, CPU, memory, disk and network much
///   faster without WMI. This is the way to get the rare information that is not there.</para>
///   <para>It is slow. It takes from tens of ms to several seconds, and if this PC's WMI is broken there may be no
///   answer. So there is a time limit (15 seconds by default) and exceeding it raises an exception. In an app with a
///   screen, call it from a worker thread. <c>Win32_Product</c> is not used because merely querying it checks and even
///   repairs installed programs (<c>TSysInfo.InstalledPrograms</c>).</para>
///   <para>Threads. May be called from any thread, and COM does not need to be prepared beforehand. The query is done
///   by a thread created inside.</para>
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
  /// <summary>Exception raised when the query fails. <c>ErrorCode</c> is the HRESULT, and <c>ERROR_TIMEOUT</c> if the
/// time limit was exceeded.</summary>
  EWmi = class(EOSError);

  /// <summary>One property.</summary>
  /// <remarks>
  ///   WMI gives 64-bit numbers and dates as text. Here they are converted to <c>Int64</c>, <c>UInt64</c> and
  ///   <c>TDateTime</c> (time of this PC).
  ///   A missing value is <c>Null</c>, multiple values are a variant array, and an embedded object is MOF text.
  /// </remarks>
  TWmiValue = record
    Name: string;
    Value: Variant;
  end;

  /// <summary>One row.</summary>
  TWmiRow = record
  strict private
    function GetItem(const AName: string): Variant;
  public
    /// <summary>All properties. In the order written in the class.</summary>
    Values: TArray<TWmiValue>;

    /// <summary>Finds by name. Case-insensitive.</summary>
    function Find(const AName: string; out AValue: Variant): Boolean;
    /// <summary>As text. Empty if there is no value; an array is joined with commas.</summary>
    function Text(const AName: string): string;
    /// <summary>Whether there is no value (<c>Null</c>).</summary>
    function IsNull(const AName: string): Boolean;

    /// <summary>The value. A name that is not in the query raises an exception.</summary>
    property Items[const AName: string]: Variant read GetItem; default;
  end;

  /// <summary>WMI query.</summary>
  TWmi = class
  public
    /// <summary>Queries. An empty array if nothing matches, and an exception if the query fails.</summary>
    /// <param name="AWql"><c>SELECT ... FROM ... WHERE ...</c>. Listing only the properties you use makes it
    /// faster.</param>
    /// <param name="ATimeoutMs">Time limit (ms).</param>
    class function Query(const AWql: string; const ANamespace: string = WMI_NAMESPACE; ATimeoutMs: Cardinal = WMI_TIMEOUT_MS):
      TArray<TWmiRow>; static;

    /// <summary>Turns text into a WQL value: surrounds it with single quotes and replaces the inner quotes and
/// <c>\</c>.</summary>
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
