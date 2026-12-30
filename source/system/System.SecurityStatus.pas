/// <summary>
///   Reads the security status of this PC: antivirus, firewall, automatic update, TPM, BitLocker. Changes nothing.
/// </summary>
/// <remarks>
///   <code>
///   if TSecurityStatus.Health(saAntivirus) = shPoor then
///     Memo1.Lines.Add('백신을 확인하십시오.');
///   for var Product in TSecurityStatus.Products(saAntivirus) do
///     Memo1.Lines.Add(Product.Name);
///   </code>
///
///   <para>Not proof. It reads what products themselves reported to the Windows Security Center. It is reference
///   material for support, not a basis to decide whether a PC is safe and block access: an administrator of this PC can
///   make anything look different.</para>
///   <para>Unknown. What could not be read is unknown, not off. Windows Server has no Security Center, so
///   <c>Health</c> is always <c>shUnknown</c> and <c>Products</c> raises an exception. The firewall is read by
///   <c>System.Firewall</c> on Server too.</para>
///   <para>Callable from any thread.</para>
/// </remarks>
unit System.SecurityStatus;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Areas the Security Center watches.</summary>
  TSecurityArea = (
    saAntivirus,
    saFirewall,
    saAutoUpdate,
    saUserAccountControl
  );

  /// <summary>State of an area.</summary>
  TSecurityHealth = (
    /// <summary>Unknown: there is no Security Center (Windows Server) or the service is not running.</summary>
    shUnknown,
    shGood,
    /// <summary>The Security Center does not watch it.</summary>
    shNotMonitored,
    /// <summary>Off or out of date.</summary>
    shPoor,
    /// <summary>Turned off for a while.</summary>
    shSnoozed
  );

  /// <summary>State of a registered product.</summary>
  TSecurityProductState = (spUnknown, spOn, spOff, spSnoozed, spExpired);

  /// <summary>Yes, no, unknown.</summary>
  TSecurityAnswer = (sqUnknown, sqNo, sqYes);

  /// <summary>A product registered in the Security Center.</summary>
  TSecurityProduct = record
    Name: string;
    State: TSecurityProductState;
    /// <summary>Whether the antivirus definitions are up to date. Firewalls have none, so <c>sqUnknown</c>.</summary>
    UpToDate: TSecurityAnswer;
  end;

  /// <summary>TPM.</summary>
  TTpmInfo = record
    /// <summary>Whether there is a usable TPM. Disabled in firmware it shows as absent.</summary>
    Present: TSecurityAnswer;
    /// <summary><c>2.0</c> or <c>1.2</c>. Empty text if unknown.</summary>
    Version: string;
  end;

  /// <summary>BitLocker of a drive.</summary>
  TBitLockerState = (
    /// <summary>Unknown: not on this Windows, a drive that cannot be protected, or a value of unknown meaning.</summary>
    blUnknown,
    blOn,
    blOff,
    blEncrypting,
    blDecrypting,
    /// <summary>Encrypted but protection is suspended.</summary>
    blSuspended,
    blLocked,
    /// <summary>Encrypted but not yet turned on.</summary>
    blWaitingForActivation
  );

  /// <summary>Security status query.</summary>
  TSecurityStatus = class
  public
    /// <summary>Whether this Windows has a Security Center. Windows Server does not.</summary>
    class function Supported: Boolean; static;
    /// <summary>State of one area.</summary>
    class function Health(AArea: TSecurityArea): TSecurityHealth; static;
    /// <summary>Registered products. Only <c>saAntivirus</c> and <c>saFirewall</c>. Windows Firewall is not registered as a product.</summary>
    class function Products(AArea: TSecurityArea): TArray<TSecurityProduct>; static;

    /// <summary>Whether there is a TPM and its version. <c>sqUnknown</c>, not an exception, if it cannot be read.</summary>
    class function Tpm: TTpmInfo; static;

    /// <summary>Whether the drive is protected. Administrator rights not needed.</summary>
    /// <param name="ADrive"><c>C:</c> or <c>C:\</c>.</param>
    /// <remarks>Reads the shell property Explorer uses (<c>System.Volume.BitLockerProtection</c>). The meaning of the
    /// values is not in Microsoft documentation, so a value not known is <c>blUnknown</c>.</remarks>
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
