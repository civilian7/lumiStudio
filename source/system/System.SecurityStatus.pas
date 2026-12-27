/// <summary>
///   이 PC 의 보안 상태를 읽습니다: 백신, 방화벽, 자동 업데이트, TPM, BitLocker. 바꾸는 기능은 없습니다.
/// </summary>
/// <remarks>
///   <code>
///   if TSecurityStatus.Health(saAntivirus) = shPoor then
///     Memo1.Lines.Add('백신을 확인하십시오.');
///   for var Product in TSecurityStatus.Products(saAntivirus) do
///     Memo1.Lines.Add(Product.Name);
///   </code>
///
///   <para><b>증명이 아니다.</b> Windows 보안 센터에 제품이 스스로 알린 것을 읽는다. 지원할 때 참고하는 자료이지, 안전한 PC 인지
///   가려 접근을 막는 근거로 쓰지 않는다: 이 PC 의 관리자는 무엇이든 다르게 보이게 할 수 있다.</para>
///   <para><b>모름.</b> 읽지 못한 것은 꺼짐이 아니라 모름이다. Windows Server 에는 보안 센터가 없어 <c>Health</c> 는 늘
///   <c>shUnknown</c> 이고 <c>Products</c> 는 예외가 난다. 방화벽은 <c>System.Firewall</c> 이 Server 에서도 읽는다.</para>
///   <para>어느 스레드에서 불러도 된다.</para>
/// </remarks>
unit System.SecurityStatus;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>보안 센터가 보는 분야.</summary>
  TSecurityArea = (
    saAntivirus,
    saFirewall,
    saAutoUpdate,
    saUserAccountControl
  );

  /// <summary>분야의 상태.</summary>
  TSecurityHealth = (
    /// <summary>모름: 보안 센터가 없거나(Windows Server) 서비스가 돌지 않는다.</summary>
    shUnknown,
    shGood,
    /// <summary>보안 센터가 지켜보지 않는다.</summary>
    shNotMonitored,
    /// <summary>꺼졌거나 오래되었다.</summary>
    shPoor,
    /// <summary>잠시 꺼 두었다.</summary>
    shSnoozed
  );

  /// <summary>등록된 제품의 상태.</summary>
  TSecurityProductState = (spUnknown, spOn, spOff, spSnoozed, spExpired);

  /// <summary>예, 아니요, 모름.</summary>
  TSecurityAnswer = (sqUnknown, sqNo, sqYes);

  /// <summary>보안 센터에 등록된 제품.</summary>
  TSecurityProduct = record
    Name: string;
    State: TSecurityProductState;
    /// <summary>백신의 바이러스 정보가 최신인지. 방화벽에는 없어 <c>sqUnknown</c>.</summary>
    UpToDate: TSecurityAnswer;
  end;

  /// <summary>TPM.</summary>
  TTpmInfo = record
    /// <summary>쓸 수 있는 TPM 이 있는지. 펌웨어에서 꺼 두면 없는 것으로 나온다.</summary>
    Present: TSecurityAnswer;
    /// <summary><c>2.0</c> 이나 <c>1.2</c>. 모르면 빈 글.</summary>
    Version: string;
  end;

  /// <summary>드라이브의 BitLocker.</summary>
  TBitLockerState = (
    /// <summary>모름: 이 Windows 에 없거나, 보호할 수 없는 드라이브이거나, 뜻을 모르는 값이다.</summary>
    blUnknown,
    blOn,
    blOff,
    blEncrypting,
    blDecrypting,
    /// <summary>암호화되어 있지만 보호를 잠시 멈추었다.</summary>
    blSuspended,
    blLocked,
    /// <summary>암호화되어 있지만 아직 켜지 않았다.</summary>
    blWaitingForActivation
  );

  /// <summary>보안 상태 조회.</summary>
  TSecurityStatus = class
  public
    /// <summary>이 Windows 에 보안 센터가 있는지. Windows Server 에는 없다.</summary>
    class function Supported: Boolean; static;
    /// <summary>한 분야의 상태.</summary>
    class function Health(AArea: TSecurityArea): TSecurityHealth; static;
    /// <summary>등록된 제품. <c>saAntivirus</c> 와 <c>saFirewall</c> 만 된다. Windows 방화벽은 제품으로 등록되지 않는다.</summary>
    class function Products(AArea: TSecurityArea): TArray<TSecurityProduct>; static;

    /// <summary>TPM 이 있는지와 그 판. 읽지 못하면 예외가 아니라 <c>sqUnknown</c>.</summary>
    class function Tpm: TTpmInfo; static;

    /// <summary>드라이브가 보호되는지. 관리자가 아니어도 된다.</summary>
    /// <param name="ADrive"><c>C:</c> 또는 <c>C:\</c>.</param>
    /// <remarks>탐색기가 쓰는 셸 속성(<c>System.Volume.BitLockerProtection</c>)을 읽는다. 값의 뜻은 Microsoft 문서에 적혀
    /// 있지 않아, 아는 값이 아니면 <c>blUnknown</c> 이다.</remarks>
    class function BitLocker(const ADrive: string): TBitLockerState; static;
  end;

resourcestring
  SSecurityNotSupported = '이 Windows 에는 보안 센터가 없습니다(Windows Server). 방화벽은 TFirewall 로 읽을 수 있습니다.';
  SSecurityNoProducts = '등록된 제품을 알 수 있는 것은 백신과 방화벽뿐입니다.';
  SSecurityFailed = '보안 센터를 읽지 못했습니다: %s';
  SSecurityBadDrive = '드라이브가 아닙니다: %s. C: 처럼 적으십시오.';

implementation

{$REGION 'uses'}
uses
  System.ComCalls,
  System.DllLoader,
  System.Lang,
  System.SysInfo,
  Winapi.Windows,
  Win32.Foundation,
  Win32.System.Com,
  Win32.System.SecurityCenter,
  Win32.System.TpmBaseServices,
  Win32.UI.Shell,
  Win32.UI.Shell.PropertiesSystem;
{$ENDREGION}

const
  CLSID_WSC_PRODUCT_LIST: TGUID = '{17072F7B-9ABE-4A74-A261-1EB76B55107A}';
  PROVIDERS: array[TSecurityArea] of Cardinal = (WSC_SECURITY_PROVIDER_ANTIVIRUS, WSC_SECURITY_PROVIDER_FIREWALL,
    WSC_SECURITY_PROVIDER_AUTOUPDATE_SETTINGS, WSC_SECURITY_PROVIDER_USER_ACCOUNT_CONTROL);
  { tbs.h: 이 PC 에 TPM 이 없다 }
  TPM_NOT_FOUND = Cardinal($8028400F);

procedure Check(ACode: HRESULT);
begin
  if ACode >= 0 then
    Exit;
  var Error := EOSError.Create(SRes(@SSecurityFailed, [ComErrorText(ACode)]));
  Error.ErrorCode := ACode;
  raise Error;
end;

function ReadProduct(const AProduct: IWscProduct; AArea: TSecurityArea): TSecurityProduct;
begin
  Result := Default(TSecurityProduct);
  var Raw: BSTR := nil;
  Check(AProduct.get_ProductName(Raw));
  Result.Name := TakeBstr(Raw);

  var State: WSC_SECURITY_PRODUCT_STATE := -1;
  Check(AProduct.get_ProductState(State));
  case State of
    WSC_SECURITY_PRODUCT_STATE_ON: Result.State := spOn;
    WSC_SECURITY_PRODUCT_STATE_OFF: Result.State := spOff;
    WSC_SECURITY_PRODUCT_STATE_SNOOZED: Result.State := spSnoozed;
    WSC_SECURITY_PRODUCT_STATE_EXPIRED: Result.State := spExpired;
  end;

  { 방화벽에는 바이러스 정보가 없다 }
  if AArea <> saAntivirus then
    Exit;
  var Signature: WSC_SECURITY_SIGNATURE_STATUS := -1;
  Check(AProduct.get_SignatureStatus(Signature));
  case Signature of
    WSC_SECURITY_PRODUCT_UP_TO_DATE: Result.UpToDate := sqYes;
    WSC_SECURITY_PRODUCT_OUT_OF_DATE: Result.UpToDate := sqNo;
  end;
end;

{$REGION 'TSecurityStatus'}
class function TSecurityStatus.Supported: Boolean;
begin
  Result := not TSysInfo.OS.IsServer and TDllLoader.HasSystemLibrary('wscapi.dll');
end;

class function TSecurityStatus.Health(AArea: TSecurityArea): TSecurityHealth;
begin
  Result := shUnknown;
  if not Supported then
    Exit;

  var Native: WSC_SECURITY_PROVIDER_HEALTH := -1;
  var Code := WscGetSecurityProviderHealth(PROVIDERS[AArea], Native);
  Check(Code);
  { S_FALSE: 보안 센터 서비스가 돌지 않는다. 그때의 값은 상태가 아니다. }
  if Code <> S_OK then
    Exit;

  case Native of
    WSC_SECURITY_PROVIDER_HEALTH_GOOD: Result := shGood;
    WSC_SECURITY_PROVIDER_HEALTH_NOTMONITORED: Result := shNotMonitored;
    WSC_SECURITY_PROVIDER_HEALTH_POOR: Result := shPoor;
    WSC_SECURITY_PROVIDER_HEALTH_SNOOZE: Result := shSnoozed;
  end;
end;

class function TSecurityStatus.Products(AArea: TSecurityArea): TArray<TSecurityProduct>;
begin
  if not (AArea in [saAntivirus, saFirewall]) then
    raise EArgumentException.Create(SRes(@SSecurityNoProducts));
  if not Supported then
    raise ENotSupportedException.Create(SRes(@SSecurityNotSupported));

  var Items: TArray<TSecurityProduct> := nil;
  InCom(
    procedure
    begin
      var List: IWSCProductList := nil;
      Check(CoCreateInstance(CLSID_WSC_PRODUCT_LIST, nil, CLSCTX_INPROC_SERVER, IWSCProductList, List));
      Check(List.Initialize(PROVIDERS[AArea]));

      var Count := 0;
      Check(List.get_Count(Count));
      for var I := 0 to Count - 1 do
      begin
        var Product: IWscProduct := nil;
        Check(List.get_Item(I, Product));
        Items := Items + [ReadProduct(Product, AArea)];
      end;
    end);
  Result := Items;
end;

class function TSecurityStatus.Tpm: TTpmInfo;
begin
  Result := Default(TTpmInfo);
  var Info := Default(TPM_DEVICE_INFO);
  Info.structVersion := TPM_VERSION_20;
  var Code := Tbsi_GetDeviceInfo(SizeOf(Info), @Info);
  if Code = TPM_NOT_FOUND then
    Result.Present := sqNo;
  if Code <> TBS_SUCCESS then
    Exit;

  Result.Present := sqYes;
  case Info.tpmVersion of
    TPM_VERSION_12: Result.Version := '1.2';
    TPM_VERSION_20: Result.Version := '2.0';
  end;
end;

class function TSecurityStatus.BitLocker(const ADrive: string): TBitLockerState;
begin
  var Root := ADrive.TrimRight(['\']) + '\';
  if (Root.Length <> 3) or not CharInSet(UpCase(Root.Chars[0]), ['A'..'Z']) or (Root.Chars[1] <> ':') then
    raise EArgumentException.Create(SRes(@SSecurityBadDrive, [ADrive]));

  var Value := 0;
  InCom(
    procedure
    begin
      var Key: PROPERTYKEY;
      if PSGetPropertyKeyFromName('System.Volume.BitLockerProtection', Key) < 0 then
        Exit;
      var Item: IShellItem2 := nil;
      Check(SHCreateItemFromParsingName(PWideChar(Root), nil, IShellItem2, Item));
      { 이 속성이 없는 드라이브(네트워크, CD)면 0 으로 남는다 }
      if Item.GetInt32(Key, Value) < 0 then
        Value := 0;
    end);

  case Value of
    1: Result := blOn;
    2: Result := blOff;
    3: Result := blEncrypting;
    4: Result := blDecrypting;
    5: Result := blSuspended;
    6: Result := blLocked;
    8: Result := blWaitingForActivation;
  else
    Result := blUnknown;
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  SecurityStatusResStrings: array[0..3] of TResStringItem;

initialization
  SecurityStatusResStrings[0].Res := @SSecurityNotSupported; SecurityStatusResStrings[0].Name := 'SSecurityNotSupported';
  SecurityStatusResStrings[1].Res := @SSecurityNoProducts; SecurityStatusResStrings[1].Name := 'SSecurityNoProducts';
  SecurityStatusResStrings[2].Res := @SSecurityFailed; SecurityStatusResStrings[2].Name := 'SSecurityFailed';
  SecurityStatusResStrings[3].Res := @SSecurityBadDrive; SecurityStatusResStrings[3].Name := 'SSecurityBadDrive';
  RegisterLangStrings('System.SecurityStatus', SecurityStatusResStrings);

finalization
  UnregisterLangStrings(SecurityStatusResStrings);

end.
