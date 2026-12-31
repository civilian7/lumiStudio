unit Net.Tls.Trust;

{ What the system trusts: the certificate stores of Windows, the CA bundle of a Linux distribution. The certificates
  are only read here; Net.Tls makes a store of them. The part that knows the OS is one block. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>A copy of what the system trusts. It is a value, so several threads may read it together.</summary>
  TSystemTrust = record
    /// <summary>Trusted root and intermediate certificates (DER).</summary>
    Certificates: TArray<TBytes>;
    /// <summary>PEM bundle of trusted certificates (Linux).</summary>
    Bundles: TArray<TBytes>;
    /// <summary>Certificates to reject if in the chain (DER).</summary>
    Disallowed: TArray<TBytes>;
    /// <summary>The current trust store. Read again if an hour has passed since it was read.</summary>
    class function Current: TSystemTrust; overload; static;
    /// <summary>The caller provides the clock (non-decreasing milliseconds).</summary>
    class function Current(ANowMs: UInt64): TSystemTrust; overload; static;
    /// <summary>Reads the store immediately. Does not keep it.</summary>
    class function Fetch: TSystemTrust; static;
    /// <summary>Replaces the kept one with this value. For tests.</summary>
    class procedure Keep(const ATrust: TSystemTrust; ANowMs: UInt64); static;
    /// <summary>Discards the kept one. The next Current reads again.</summary>
    class procedure Forget; static;
    /// <summary>Reads from one PEM bundle file and one folder. Missing ones are skipped.</summary>
    class function FromFiles(const AFile, AFolder: string): TSystemTrust; static;
    function IsEmpty: Boolean;
  end;

const
  /// <summary>Time kept (milliseconds).</summary>
  TrustKeptMs = 60 * 60 * 1000;

implementation

{$REGION 'uses'}
uses
  System.IOUtils
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};
{$ENDREGION}

{$REGION 'what depends on the OS'}

{$IFDEF MSWINDOWS}

const
  StoreBySystemName = PAnsiChar(10);
  StoreOfCurrentUser = 1 shl 16;
  StoreOfLocalMachine = 2 shl 16;
  StoreReadOnly = $8000;
  StoreMustExist = $4000;
  DisallowedSinceProperty = 104;
  DisallowedUsageProperty = 122;
  NothingFound = $80092004;
  UsageServer: AnsiString = '1.3.6.1.5.5.7.3.1';
  UsageAny: AnsiString = '2.5.29.37.0';
  { the same usage as it is encoded in DER }
  UsageServerDer: array[0..9] of Byte = ($06, $08, $2B, $06, $01, $05, $05, $07, $03, $01);

type
  { CERT_CONTEXT of wincrypt.h }
  TStoreItem = record
    Encoding: Cardinal;
    Bytes: PByte;
    Count: Cardinal;
    Info: Pointer;
    Store: Pointer;
  end;
  PStoreItem = ^TStoreItem;

  { CTL_USAGE }
  TUsageList = record
    Count: Cardinal;
    Names: ^PAnsiChar;
  end;
  PUsageList = ^TUsageList;

function CertOpenStore(AProvider: PAnsiChar; AEncoding: Cardinal; ACryptProvider: NativeUInt; AFlags: Cardinal;
  AParameter: Pointer): Pointer; stdcall; external 'crypt32.dll';
function CertCloseStore(AStore: Pointer; AFlags: Cardinal): LongBool; stdcall; external 'crypt32.dll';
function CertEnumCertificatesInStore(AStore: Pointer; APrevious: PStoreItem): PStoreItem; stdcall; external 'crypt32.dll';
function CertVerifyTimeValidity(ATime: Pointer; AInfo: Pointer): Integer; stdcall; external 'crypt32.dll';
function CertGetEnhancedKeyUsage(AItem: PStoreItem; AFlags: Cardinal; AUsage: PUsageList; var ASize: Cardinal): LongBool;
  stdcall; external 'crypt32.dll';
function CertGetCertificateContextProperty(AItem: PStoreItem; AProperty: Cardinal; AData: Pointer;
  var ASize: Cardinal): LongBool; stdcall; external 'crypt32.dll';

function BytesOf(AItem: PStoreItem): TBytes;
begin
  Result := nil;
  SetLength(Result, AItem.Count);
  if AItem.Count > 0 then
    Move(AItem.Bytes^, Result[0], AItem.Count);
end;

{ both the extension in the certificate and what the administrator allowed in the store }
function IsForServers(AItem: PStoreItem): Boolean;
begin
  var Size: Cardinal := 0;
  if not CertGetEnhancedKeyUsage(AItem, 0, nil, Size) then
    Exit(GetLastError = NothingFound);
  if Size < SizeOf(TUsageList) then
    Exit(False);

  var Buffer: TBytes;
  SetLength(Buffer, Size);
  var Usage := PUsageList(@Buffer[0]);
  SetLastError(0);
  if not CertGetEnhancedKeyUsage(AItem, 0, Usage, Size) then
    Exit(GetLastError = NothingFound);
  { none listed: every usage if nothing limits it, no usage at all otherwise }
  if Usage.Count = 0 then
    Exit(GetLastError = NothingFound);

  Result := False;
  var Name := Usage.Names;
  for var I := 1 to Integer(Usage.Count) do
  begin
    var Text := AnsiString(Name^);
    Result := Result or (Text = UsageServer) or (Text = UsageAny);
    Inc(Name);
  end;
end;

function PropertyOf(AItem: PStoreItem; AProperty: Cardinal): TBytes;
begin
  Result := nil;
  var Size: Cardinal := 0;
  if not CertGetCertificateContextProperty(AItem, AProperty, nil, Size) or (Size = 0) then
    Exit;
  SetLength(Result, Size);
  if not CertGetCertificateContextProperty(AItem, AProperty, @Result[0], Size) then
    Result := nil;
end;

{ Microsoft withdraws a root by a date in the store, for all usages or for those listed }
function IsWithdrawn(AItem: PStoreItem): Boolean;
begin
  var Since := PropertyOf(AItem, DisallowedSinceProperty);
  if Length(Since) <> SizeOf(TFileTime) then
    Exit(False);

  var Now: TFileTime;
  GetSystemTimeAsFileTime(Now);
  if CompareFileTime(PFileTime(@Since[0])^, Now) > 0 then
    Exit(False);

  var Usages := PropertyOf(AItem, DisallowedUsageProperty);
  Result := Usages = nil;
  for var I := 0 to Length(Usages) - Length(UsageServerDer) do
    Result := Result or CompareMem(@Usages[I], @UsageServerDer[0], Length(UsageServerDer));
end;

procedure AddNew(var AList: TArray<TBytes>; var ACount: Integer; const ABytes: TBytes);
begin
  for var I := 0 to ACount - 1 do
    if (Length(AList[I]) = Length(ABytes)) and CompareMem(@AList[I][0], @ABytes[0], Length(ABytes)) then
      Exit;
  if ACount = Length(AList) then
    SetLength(AList, ACount * 2 + 64);
  AList[ACount] := ABytes;
  Inc(ACount);
end;

procedure ReadStore(const AName: UnicodeString; ALocation: Cardinal; AOnlyUsable: Boolean; var AList: TArray<TBytes>;
  var ACount: Integer);
begin
  { a store that is not there has nothing to say }
  var Store := CertOpenStore(StoreBySystemName, 0, 0, ALocation or StoreReadOnly or StoreMustExist, PWideChar(AName));
  if Store = nil then
    Exit;

  try
    { the enumeration frees the item it is given }
    var Item := CertEnumCertificatesInStore(Store, nil);
    while Item <> nil do
    begin
      if (Item.Count > 0) and (not AOnlyUsable
        or (CertVerifyTimeValidity(nil, Item.Info) = 0) and IsForServers(Item) and not IsWithdrawn(Item)) then
        AddNew(AList, ACount, BytesOf(Item));
      Item := CertEnumCertificatesInStore(Store, Item);
    end;
  finally
    CertCloseStore(Store, 0);
  end;
end;

function FetchFromSystem: TSystemTrust;
begin
  Result := Default(TSystemTrust);
  var Count := 0;
  for var Name in TArray<string>(['ROOT', 'CA']) do
  begin
    ReadStore(UnicodeString(Name), StoreOfCurrentUser, True, Result.Certificates, Count);
    ReadStore(UnicodeString(Name), StoreOfLocalMachine, True, Result.Certificates, Count);
  end;
  SetLength(Result.Certificates, Count);

  Count := 0;
  ReadStore('Disallowed', StoreOfCurrentUser, False, Result.Disallowed, Count);
  ReadStore('Disallowed', StoreOfLocalMachine, False, Result.Disallowed, Count);
  SetLength(Result.Disallowed, Count);
end;

{$ELSE}

const
  { where the distributions keep the bundle: Debian and its kin, Red Hat and its kin, SUSE, Alpine }
  KnownBundles: array[0..4] of string = (
    '/etc/ssl/certs/ca-certificates.crt',
    '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',
    '/etc/pki/tls/certs/ca-bundle.crt',
    '/etc/ssl/ca-bundle.pem',
    '/etc/ssl/cert.pem');
  KnownFolder = '/etc/ssl/certs';

function FetchFromSystem: TSystemTrust;
begin
  { the two names that OpenSSL itself honours come first and stand alone }
  var AskedFile := GetEnvironmentVariable('SSL_CERT_FILE');
  var AskedFolder := GetEnvironmentVariable('SSL_CERT_DIR');
  if (AskedFile <> '') or (AskedFolder <> '') then
    Exit(TSystemTrust.FromFiles(AskedFile, AskedFolder));

  for var Name in KnownBundles do
  begin
    Result := TSystemTrust.FromFiles(Name, '');
    if not Result.IsEmpty then
      Exit;
  end;
  Result := TSystemTrust.FromFiles('', KnownFolder);
end;
{$ENDIF}

{$ENDREGION}

var
  { zero is "free" and "nothing kept": no initialization section is needed }
  KeptLock: Integer;
  HasKept: Boolean;
  KeptAt: UInt64;
  Kept: TSystemTrust;

procedure Enter;
begin
  while InterlockedCompareExchange(KeptLock, 1, 0) <> 0 do
    Sleep(1);
end;

procedure Leave;
begin
  InterlockedExchange(KeptLock, 0);
end;

{ TSystemTrust }

class function TSystemTrust.Current: TSystemTrust;
begin
  Result := Current(GetTickCount64);
end;

class function TSystemTrust.Current(ANowMs: UInt64): TSystemTrust;
begin
  Enter;
  try
    if not HasKept or (ANowMs >= KeptAt + TrustKeptMs) then
    begin
      var Fresh := Fetch;
      { an empty answer is a failure to read; what was known is better }
      if not HasKept or not Fresh.IsEmpty then
        Kept := Fresh;
      HasKept := not Kept.IsEmpty;
      KeptAt := ANowMs;
    end;
    Result := Kept;
  finally
    Leave;
  end;
end;

class function TSystemTrust.Fetch: TSystemTrust;
begin
  Result := FetchFromSystem;
end;

class procedure TSystemTrust.Keep(const ATrust: TSystemTrust; ANowMs: UInt64);
begin
  Enter;
  try
    Kept := ATrust;
    HasKept := True;
    KeptAt := ANowMs;
  finally
    Leave;
  end;
end;

class procedure TSystemTrust.Forget;
begin
  Enter;
  try
    Kept := Default(TSystemTrust);
    HasKept := False;
  finally
    Leave;
  end;
end;

class function TSystemTrust.FromFiles(const AFile, AFolder: string): TSystemTrust;
begin
  Result := Default(TSystemTrust);
  if (AFile <> '') and FileExists(AFile) then
    Result.Bundles := [TFile.ReadAllBytes(AFile)];

  if (AFolder = '') or not DirectoryExists(AFolder) then
    Exit;
  for var Name in TDirectory.GetFiles(AFolder) do
    { a broken link or a file that is no longer there is not worth a failure }
    try
      Result.Bundles := Result.Bundles + [TFile.ReadAllBytes(Name)];
    except
      on EOutOfMemory do
        raise;
      on Exception do;
    end;
end;

function TSystemTrust.IsEmpty: Boolean;
begin
  Result := (Length(Certificates) = 0) and (Length(Bundles) = 0);
end;

end.
