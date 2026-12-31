/// <summary>
///   Implementation of <c>TSysInfo.UsbDevices</c> and <c>TSysInfo.AudioDevices</c>. Apps use <c>System.SysInfo</c>.
/// </summary>
unit System.SysInfo.Hardware;

interface

{$REGION 'uses'}
uses
  System.SysInfo;
{$ENDREGION}

function ReadUsbDevices: TArray<TUsbDevice>;
function ReadAudioDevices: TArray<TAudioEndpoint>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ComCalls,
  Winapi.Windows,
  Win32.Devices.DeviceAndDriverInstallation,
  Win32.Devices.Properties,
  Win32.Foundation,
  Win32.Media.Audio,
  Win32.System.Com,
  Win32.System.Com.StructuredStorage,
  Win32.UI.Shell.PropertiesSystem;
{$ENDREGION}

const
  DEVPKEY_NAME: DEVPROPKEY = (fmtid: '{540B947E-8B40-45BC-A8A2-6A0B894CBDA2}'; pid: 4);
  DEVPKEY_FRIENDLY_NAME: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 14);
  DEVPKEY_DESCRIPTION: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 2);
  DEVPKEY_MANUFACTURER: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 13);
  DEVPKEY_SERVICE: DEVPROPKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 6);
  AUDIO_NAME: PROPERTYKEY = (fmtid: '{A45C254E-DF1C-4EFD-8020-67D146A850E0}'; pid: 14);
  CLSID_DEVICE_ENUMERATOR: TGUID = '{BCDE0395-E52F-467C-8E3D-C4579291692E}';

procedure CheckCode(ACode: Cardinal);
begin
  if ACode = ERROR_SUCCESS then
    Exit;
  var Error := EOSError.Create(SysErrorMessage(Integer(ACode)).Trim);
  Error.ErrorCode := ACode;
  raise Error;
end;

procedure CheckDevice(AResult: CONFIGRET);
begin
  if AResult <> CR_SUCCESS then
    CheckCode(CM_MapCrToWin32Err(AResult, ERROR_GEN_FAILURE));
end;

procedure CheckCom(ACode: HRESULT);
begin
  if ACode >= 0 then
    Exit;
  var Error := EOSError.Create(ComErrorText(ACode));
  Error.ErrorCode := ACode;
  raise Error;
end;

{$REGION 'USB'}
function NodeText(ANode: Cardinal; const AKey: DEVPROPKEY): string;
begin
  Result := '';
  var Buffer: array[0..1023] of WideChar;
  var Size: Cardinal := SizeOf(Buffer);
  var Kind: DEVPROPTYPE := 0;
  if (CM_Get_DevNode_PropertyW(ANode, AKey, Kind, PByte(@Buffer[0]), @Size, 0) = CR_SUCCESS) and (Kind = DEVPROP_TYPE_STRING) then
    Result := string(PWideChar(@Buffer[0]));
end;

{ USB\VID_0403&PID_6001\A50285BI }
function NumberAfter(const AId, ATag: string): Word;
begin
  Result := 0;
  var Position := AId.ToUpper.IndexOf(ATag);
  if Position >= 0 then
    Result := Word(StrToIntDef('$' + AId.Substring(Position + ATag.Length, 4), 0));
end;

{ 꽂혀 있는 USB 장치의 이름들. 읽는 사이에 늘면 다시 읽는다. }
function UsbIds: TArray<string>;
const
  FILTER = CM_GETIDLIST_FILTER_ENUMERATOR or CM_GETIDLIST_FILTER_PRESENT;
begin
  Result := nil;
  var Buffer: TArray<WideChar>;
  while True do
  begin
    var Size: Cardinal := 0;
    CheckDevice(CM_Get_Device_ID_List_SizeW(Size, 'USB', FILTER));
    SetLength(Buffer, Size + 1);
    var Code := CM_Get_Device_ID_ListW('USB', @Buffer[0], Size, FILTER);
    if Code = CR_BUFFER_SMALL then
      Continue;
    CheckDevice(Code);
    Break;
  end;

  var Entry := PWideChar(@Buffer[0]);
  while Entry^ <> #0 do
  begin
    var Id := string(Entry);
    { 복합 장치의 인터페이스(MI_00)는 따로 꽂는 장치가 아니다 }
    if not Id.ToUpper.Contains('&MI_') then
      Result := Result + [Id];
    Inc(Entry, Id.Length + 1);
  end;
end;

{ 읽는 사이에 뽑혔으면 False }
function ReadNode(const AId: string; out ADevice: TUsbDevice): Boolean;
begin
  ADevice := Default(TUsbDevice);
  ADevice.InstanceId := AId;
  var Node: Cardinal := 0;
  if CM_Locate_DevNodeW(Node, PWideChar(AId), CM_LOCATE_DEVNODE_NORMAL) <> CR_SUCCESS then
    Exit(False);

  { 장치가 스스로 말한 이름이 먼저다: Windows 의 것은 "USB 복합 장치" 같은 이름이다 }
  ADevice.Name := NodeText(Node, DEVPKEY_NAME);
  if ADevice.Name = '' then
    ADevice.Name := NodeText(Node, DEVPKEY_FRIENDLY_NAME);
  if ADevice.Name = '' then
    ADevice.Name := NodeText(Node, DEVPKEY_DESCRIPTION);
  ADevice.Manufacturer := NodeText(Node, DEVPKEY_MANUFACTURER);
  ADevice.IsHub := NodeText(Node, DEVPKEY_SERVICE).ToUpper.StartsWith('USBHUB');
  ADevice.VendorId := NumberAfter(AId, 'VID_');
  ADevice.ProductId := NumberAfter(AId, 'PID_');

  var Status: CM_DEVNODE_STATUS_FLAGS := 0;
  var Problem: CM_PROB := 0;
  if (CM_Get_DevNode_Status(Status, Problem, Node, 0) = CR_SUCCESS) and (Cardinal(Status) and Cardinal(DN_HAS_PROBLEM) <> 0) then
    ADevice.ProblemCode := Integer(Problem);

  var Parent: Cardinal := 0;
  var Name: array[0..MAX_DEVICE_ID_LEN] of WideChar;
  if (CM_Get_Parent(Parent, Node, 0) = CR_SUCCESS) and (CM_Get_Device_IDW(Parent, @Name[0], Length(Name), 0) = CR_SUCCESS) then
    ADevice.ParentId := string(PWideChar(@Name[0]));
  Result := True;
end;

function ReadUsbDevices: TArray<TUsbDevice>;
begin
  var Items: TArray<TUsbDevice> := nil;
  for var Id in UsbIds do
  begin
    var Item: TUsbDevice;
    if ReadNode(Id, Item) then
      Items := Items + [Item];
  end;

  { 위에서 아래로: 부모가 목록에 없는 것(루트 허브)이 처음이다 }
  var Ordered: TArray<TUsbDevice> := nil;
  var Placed: TArray<Boolean>;
  SetLength(Placed, Length(Items));
  var Place: TProc<string, Integer>;
  Place :=
    procedure(AParentId: string; ALevel: Integer)
    begin
      for var J := 0 to High(Items) do
      begin
        if Placed[J] or not SameText(Items[J].ParentId, AParentId) then
          Continue;
        Placed[J] := True;
        Items[J].Level := ALevel;
        Ordered := Ordered + [Items[J]];
        Place(Items[J].InstanceId, ALevel + 1);
      end;
    end;

  for var I := 0 to High(Items) do
  begin
    var HasParent := False;
    for var Item in Items do
      HasParent := HasParent or SameText(Item.InstanceId, Items[I].ParentId);
    if HasParent or Placed[I] then
      Continue;
    Placed[I] := True;
    Ordered := Ordered + [Items[I]];
    Place(Items[I].InstanceId, 1);
  end;
  { 자기를 붙들고 있는 함수를 놓는다 }
  Place := nil;
  Result := Ordered;
end;
{$ENDREGION}

{$REGION '소리'}
function DefaultId(const ASource: IMMDeviceEnumerator; AFlow: EDataFlow): string;
begin
  Result := '';
  var Device: IMMDevice := nil;
  { 기본 장치가 없으면 오류다: 소리 장치가 하나도 없는 PC }
  if ASource.GetDefaultAudioEndpoint(AFlow, eConsole, Device) < 0 then
    Exit;
  var Raw: PWideChar := nil;
  CheckCom(Device.GetId(Raw));
  Result := string(Raw);
  CoTaskMemFree(Raw);
end;

function EndpointName(const ADevice: IMMDevice): string;
begin
  Result := '';
  var Store: IPropertyStore := nil;
  if ADevice.OpenPropertyStore(STGM_READ, Store) < 0 then
    Exit;
  var Value := Default(PROPVARIANT);
  if Store.GetValue(AUDIO_NAME, Value) < 0 then
    Exit;
  var Raw: PWideChar := nil;
  if PropVariantToStringAlloc(Value, Raw) >= 0 then
    Result := string(Raw);
  CoTaskMemFree(Raw);
  PropVariantClear(Value);
end;

function ReadAudioDevices: TArray<TAudioEndpoint>;
begin
  var Items: TArray<TAudioEndpoint> := nil;
  InCom(
    procedure
    begin
      var Source: IMMDeviceEnumerator := nil;
      CheckCom(CoCreateInstance(CLSID_DEVICE_ENUMERATOR, nil, CLSCTX_INPROC_SERVER, IMMDeviceEnumerator, Source));

      for var Flow in [eRender, eCapture] do
      begin
        var Standard := DefaultId(Source, Flow);
        var List: IMMDeviceCollection := nil;
        CheckCom(Source.EnumAudioEndpoints(Flow, DEVICE_STATE_ACTIVE or DEVICE_STATE_DISABLED or DEVICE_STATE_UNPLUGGED, List));
        var Count: Cardinal := 0;
        CheckCom(List.GetCount(Count));

        for var I := 0 to Integer(Count) - 1 do
        begin
          var Device: IMMDevice := nil;
          CheckCom(List.Item(I, Device));
          var Item := Default(TAudioEndpoint);
          var Raw: PWideChar := nil;
          CheckCom(Device.GetId(Raw));
          Item.Id := string(Raw);
          CoTaskMemFree(Raw);

          Item.Name := EndpointName(Device);
          Item.IsInput := Flow = eCapture;
          Item.IsDefault := (Item.Id <> '') and (Item.Id = Standard);
          var State: DEVICE_STATE := 0;
          CheckCom(Device.GetState(State));
          if State = DEVICE_STATE_ACTIVE then
            Item.State := asReady
          else if State = DEVICE_STATE_UNPLUGGED then
            Item.State := asUnplugged
          else
            Item.State := asDisabled;
          Items := Items + [Item];
        end;
      end;
    end);
  Result := Items;
end;
{$ENDREGION}

end.
