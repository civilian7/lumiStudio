unit Net.Tls.OpenSsl;

{ The functions of OpenSSL 3 that Net.Tls uses, bound at run time. Declared from OpenSSL's own headers
  (include/openssl of 3.5) and docs.openssl.org. The part that knows the OS is marked and is one block. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types;
{$ENDREGION}

type
  /// <summary>The TLS library cannot be used.</summary>
  ETlsLibrary = class(ENetError);
  /// <summary>The library file was not found.</summary>
  ETlsLibraryNotFound = class(ETlsLibrary);
  /// <summary>The file exists but cannot be used: the version is not 3.x, required functions are missing, or it does not
/// load.</summary>
  ETlsLibraryUnusable = class(ETlsLibrary);

  { C's long: 32 bits on Windows, 64 on Linux }
  TSslLong = {$IFDEF MSWINDOWS} Int32 {$ELSE} Int64 {$ENDIF};
  TSslULong = {$IFDEF MSWINDOWS} UInt32 {$ELSE} UInt64 {$ENDIF};

  PSsl = Pointer;
  PSslCtx = Pointer;
  PSslSession = Pointer;
  PSslMethod = Pointer;
  PSslCipher = Pointer;
  PBio = Pointer;
  PX509 = Pointer;
  PX509Name = Pointer;
  PX509Store = Pointer;
  PX509StoreCtx = Pointer;
  PEvpKey = Pointer;
  POpenSslStack = Pointer;

  TSslPasswordProc = function(ABuffer: PAnsiChar; ASize, AForWriting: Integer; AData: Pointer): Integer; cdecl;
  TSslVerifyProc = function(APreverified: Integer; AStoreCtx: PX509StoreCtx): Integer; cdecl;
  TSslAlpnProc = function(ASsl: PSsl; AOut: PPointer; AOutCount: PByte; AIn: PByte; AInCount: Cardinal; AData: Pointer): Integer; cdecl;
  TSslHelloProc = function(ASsl: PSsl; AAlert: PInteger; AData: Pointer): Integer; cdecl;
  TSslInfoProc = procedure(ASsl: PSsl; AKind, AValue: Integer); cdecl;
  TSslNewSessionProc = function(ASsl: PSsl; ASession: PSslSession): Integer; cdecl;

  { Pointers only, in the order of FunctionNames: the loader fills it as an array. }
  TOpenSslFunctions = record
    TLS_server_method: function: PSslMethod; cdecl;
    TLS_client_method: function: PSslMethod; cdecl;
    OPENSSL_init_ssl: function(AOptions: UInt64; ASettings: Pointer): Integer; cdecl;
    SSL_CTX_new: function(AMethod: PSslMethod): PSslCtx; cdecl;
    SSL_CTX_free: procedure(ACtx: PSslCtx); cdecl;
    SSL_CTX_ctrl: function(ACtx: PSslCtx; ACommand: Integer; ANumber: TSslLong; AData: Pointer): TSslLong; cdecl;
    SSL_CTX_set_options: function(ACtx: PSslCtx; AOptions: UInt64): UInt64; cdecl;
    SSL_CTX_set_cipher_list: function(ACtx: PSslCtx; AList: PAnsiChar): Integer; cdecl;
    SSL_CTX_set_ciphersuites: function(ACtx: PSslCtx; AList: PAnsiChar): Integer; cdecl;
    SSL_CTX_set_alpn_select_cb: procedure(ACtx: PSslCtx; ACallback: TSslAlpnProc; AData: Pointer); cdecl;
    SSL_CTX_set_alpn_protos: function(ACtx: PSslCtx; AList: PByte; ACount: Cardinal): Integer; cdecl;
    SSL_CTX_set_verify: procedure(ACtx: PSslCtx; AMode: Integer; ACallback: TSslVerifyProc); cdecl;
    SSL_CTX_set_cert_store: procedure(ACtx: PSslCtx; AStore: PX509Store); cdecl;
    SSL_CTX_use_cert_and_key: function(ACtx: PSslCtx; ALeaf: PX509; AKey: PEvpKey; AChain: POpenSslStack; AOverride: Integer): Integer; cdecl;
    SSL_CTX_set_session_id_context: function(ACtx: PSslCtx; AText: PByte; ACount: Cardinal): Integer; cdecl;
    SSL_CTX_add_client_CA: function(ACtx: PSslCtx; ACertificate: PX509): Integer; cdecl;
    SSL_CTX_set_client_hello_cb: procedure(ACtx: PSslCtx; ACallback: TSslHelloProc; AData: Pointer); cdecl;
    SSL_CTX_set_info_callback: procedure(ACtx: PSslCtx; ACallback: TSslInfoProc); cdecl;
    SSL_CTX_sess_set_new_cb: procedure(ACtx: PSslCtx; ACallback: TSslNewSessionProc); cdecl;
    SSL_client_hello_get0_ext: function(ASsl: PSsl; AType: Cardinal; AOut: PPointer; ACount: PNativeUInt): Integer; cdecl;
    SSL_new: function(ACtx: PSslCtx): PSsl; cdecl;
    SSL_free: procedure(ASsl: PSsl); cdecl;
    SSL_ctrl: function(ASsl: PSsl; ACommand: Integer; ANumber: TSslLong; AData: Pointer): TSslLong; cdecl;
    SSL_set_ex_data: function(ASsl: PSsl; ASlot: Integer; AData: Pointer): Integer; cdecl;
    SSL_get_ex_data: function(ASsl: PSsl; ASlot: Integer): Pointer; cdecl;
    SSL_get_ex_data_X509_STORE_CTX_idx: function: Integer; cdecl;
    SSL_set_bio: procedure(ASsl: PSsl; AReadBio, AWriteBio: PBio); cdecl;
    SSL_set0_rbio: procedure(ASsl: PSsl; ABio: PBio); cdecl;
    SSL_set0_wbio: procedure(ASsl: PSsl; ABio: PBio); cdecl;
    SSL_set_connect_state: procedure(ASsl: PSsl); cdecl;
    SSL_set_accept_state: procedure(ASsl: PSsl); cdecl;
    SSL_do_handshake: function(ASsl: PSsl): Integer; cdecl;
    SSL_read_ex: function(ASsl: PSsl; ABuffer: Pointer; ASize: NativeUInt; ADone: PNativeUInt): Integer; cdecl;
    SSL_write_ex: function(ASsl: PSsl; ABuffer: Pointer; ASize: NativeUInt; ADone: PNativeUInt): Integer; cdecl;
    SSL_shutdown: function(ASsl: PSsl): Integer; cdecl;
    SSL_get_error: function(ASsl: PSsl; AResult: Integer): Integer; cdecl;
    SSL_has_pending: function(ASsl: PSsl): Integer; cdecl;
    SSL_version: function(ASsl: PSsl): Integer; cdecl;
    SSL_get_current_cipher: function(ASsl: PSsl): PSslCipher; cdecl;
    SSL_CIPHER_get_name: function(ACipher: PSslCipher): PAnsiChar; cdecl;
    SSL_get0_alpn_selected: procedure(ASsl: PSsl; AOut: PPointer; ACount: PCardinal); cdecl;
    SSL_get1_peer_certificate: function(ASsl: PSsl): PX509; cdecl;
    SSL_set_SSL_CTX: function(ASsl: PSsl; ACtx: PSslCtx): PSslCtx; cdecl;
    SSL_session_reused: function(ASsl: PSsl): Integer; cdecl;
    SSL_set_session: function(ASsl: PSsl; ASession: PSslSession): Integer; cdecl;
    SSL_SESSION_free: procedure(ASession: PSslSession); cdecl;
    SSL_set_hostflags: procedure(ASsl: PSsl; AFlags: Cardinal); cdecl;
    SSL_set1_host: function(ASsl: PSsl; AName: PAnsiChar): Integer; cdecl;
    SSL_get0_param: function(ASsl: PSsl): Pointer; cdecl;
    ERR_clear_error: procedure; cdecl;
    ERR_get_error: function: TSslULong; cdecl;
    BIO_new: function(AMethod: Pointer): PBio; cdecl;
    BIO_s_mem: function: Pointer; cdecl;
    BIO_new_mem_buf: function(ABuffer: Pointer; ACount: Integer): PBio; cdecl;
    BIO_free: function(ABio: PBio): Integer; cdecl;
    BIO_read: function(ABio: PBio; ABuffer: Pointer; ASize: Integer): Integer; cdecl;
    BIO_write: function(ABio: PBio; ABuffer: Pointer; ACount: Integer): Integer; cdecl;
    BIO_ctrl_pending: function(ABio: PBio): NativeUInt; cdecl;
    PEM_read_bio_X509: function(ABio: PBio; ATarget: PPointer; APassword: TSslPasswordProc; AData: Pointer): PX509; cdecl;
    PEM_read_bio_PrivateKey: function(ABio: PBio; ATarget: PPointer; APassword: TSslPasswordProc; AData: Pointer): PEvpKey; cdecl;
    EVP_PKEY_free: procedure(AKey: PEvpKey); cdecl;
    EVP_sha256: function: Pointer; cdecl;
    X509_free: procedure(ACertificate: PX509); cdecl;
    d2i_X509: function(ATarget: PPointer; ABytes: PPointer; ACount: TSslLong): PX509; cdecl;
    X509_digest: function(ACertificate: PX509; AKind: Pointer; ADigest: PByte; ACount: PCardinal): Integer; cdecl;
    X509_STORE_new: function: PX509Store; cdecl;
    X509_STORE_free: procedure(AStore: PX509Store); cdecl;
    X509_STORE_up_ref: function(AStore: PX509Store): Integer; cdecl;
    X509_STORE_add_cert: function(AStore: PX509Store; ACertificate: PX509): Integer; cdecl;
    X509_STORE_CTX_get_error: function(AStoreCtx: PX509StoreCtx): Integer; cdecl;
    X509_STORE_CTX_set_error: procedure(AStoreCtx: PX509StoreCtx; ACode: Integer); cdecl;
    X509_STORE_CTX_get_current_cert: function(AStoreCtx: PX509StoreCtx): PX509; cdecl;
    X509_STORE_CTX_get_ex_data: function(AStoreCtx: PX509StoreCtx; ASlot: Integer): Pointer; cdecl;
    X509_VERIFY_PARAM_set1_ip: function(AParam: Pointer; ABytes: PByte; ACount: NativeUInt): Integer; cdecl;
    X509_get_subject_name: function(ACertificate: PX509): PX509Name; cdecl;
    X509_get_issuer_name: function(ACertificate: PX509): PX509Name; cdecl;
    X509_NAME_print_ex: function(ABio: PBio; AName: PX509Name; AIndent: Integer; AFlags: TSslULong): Integer; cdecl;
    X509_get0_notBefore: function(ACertificate: PX509): Pointer; cdecl;
    X509_get0_notAfter: function(ACertificate: PX509): Pointer; cdecl;
    ASN1_TIME_to_tm: function(ATime: Pointer; AParts: PInteger): Integer; cdecl;
    X509_get_ext_by_NID: function(ACertificate: PX509; AKind, AAfter: Integer): Integer; cdecl;
    X509_get_ext: function(ACertificate: PX509; APlace: Integer): Pointer; cdecl;
    OPENSSL_sk_new_null: function: POpenSslStack; cdecl;
    OPENSSL_sk_push: function(AStack: POpenSslStack; AItem: Pointer): Integer; cdecl;
    OPENSSL_sk_free: procedure(AStack: POpenSslStack); cdecl;
    { optional: nil when the library has not got them }
    SSL_key_update: function(ASsl: PSsl; AKind: Integer): Integer; cdecl;
    i2d_SSL_SESSION: function(ASession: PSslSession; AOut: PPointer): Integer; cdecl;
    d2i_SSL_SESSION: function(ATarget: PPointer; ABytes: PPointer; ACount: TSslLong): PSslSession; cdecl;
    X509V3_EXT_print: function(ABio: PBio; AExtension: Pointer; AFlags: TSslULong; AIndent: Integer): Integer; cdecl;
    X509_verify_cert_error_string: function(ACode: TSslLong): PAnsiChar; cdecl;
    ERR_reason_error_string: function(ACode: TSslULong): PAnsiChar; cdecl;
    SSL_alert_desc_string_long: function(AValue: Integer): PAnsiChar; cdecl;
    OpenSSL_version: function(AKind: Integer): PAnsiChar; cdecl;
  end;

const
  SSL_CTRL_MODE = 33;
  SSL_CTRL_SET_SESS_CACHE_MODE = 44;
  SSL_CTRL_SET_TLSEXT_HOSTNAME = 55;
  SSL_CTRL_SET_DH_AUTO = 118;
  SSL_CTRL_SET_MIN_PROTO_VERSION = 123;
  SSL_CTRL_SET_MAX_PROTO_VERSION = 124;

  SSL_MODE_ENABLE_PARTIAL_WRITE = $01;
  SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER = $02;
  SSL_MODE_NO_AUTO_CHAIN = $08;
  SSL_MODE_RELEASE_BUFFERS = $10;

  SSL_OP_NO_COMPRESSION = UInt64(1) shl 17;
  SSL_OP_CIPHER_SERVER_PREFERENCE = UInt64(1) shl 22;
  SSL_OP_NO_RENEGOTIATION = UInt64(1) shl 30;

  SSL_SESS_CACHE_OFF = 0;
  SSL_SESS_CACHE_CLIENT = 1;
  SSL_SESS_CACHE_NO_INTERNAL = $300;

  SSL_VERIFY_NONE = 0;
  SSL_VERIFY_PEER = 1;
  SSL_VERIFY_FAIL_IF_NO_PEER_CERT = 2;

  SSL_ERROR_WANT_READ = 2;
  SSL_ERROR_ZERO_RETURN = 6;

  SSL_CB_READ_ALERT = $4004;
  SSL_CB_WRITE_ALERT = $4008;

  SSL_CLIENT_HELLO_SUCCESS = 1;
  SSL_CLIENT_HELLO_ERROR = 0;
  SSL_TLSEXT_ERR_OK = 0;
  SSL_TLSEXT_ERR_NOACK = 3;
  TLSEXT_TYPE_server_name = 0;
  TLSEXT_TYPE_alpn = 16;
  SSL_KEY_UPDATE_NOT_REQUESTED = 0;
  SSL_KEY_UPDATE_REQUESTED = 1;

  TLS1_2_VERSION = $0303;
  TLS1_3_VERSION = $0304;

  X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS = $04;
  X509_CHECK_FLAG_NEVER_CHECK_SUBJECT = $20;

  X509_V_OK = 0;
  X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT = 2;
  X509_V_ERR_CERT_NOT_YET_VALID = 9;
  X509_V_ERR_CERT_HAS_EXPIRED = 10;
  X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT = 18;
  X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN = 19;
  X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY = 20;
  X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE = 21;
  X509_V_ERR_CERT_REJECTED = 28;
  X509_V_ERR_HOSTNAME_MISMATCH = 62;
  X509_V_ERR_IP_ADDRESS_MISMATCH = 64;

  { one line, ", " between the parts, UTF-8 left as it is, control characters escaped }
  NAME_PRINT_FLAGS = $0313 or (2 shl 16);
  NID_subject_alt_name = 85;

var
  /// <summary>The bound functions. Use only after TOpenSslLibrary.Load has returned.</summary>
  OpenSsl: TOpenSslFunctions;

type
  /// <summary>The one library per process. Once loaded it is not unloaded, and failure is not remembered.</summary>
  TOpenSslLibrary = class sealed
  public
    /// <summary>Folder to search first (full path). Meaningful only before loading. Raises if called after loading.</summary>
    class procedure SetFolder(const AFolder: string); static;
    /// <summary>Loads. Returns right away if already done. Several threads may call it together.</summary>
    /// <remarks>Searches the given folder, the executable's folder, the folder of the package containing this unit, then
    /// PATH. If a libcrypto of the same name is already in the process, its folder comes first: Windows binds libssl to
    /// it.</remarks>
    class procedure Load; static;
    class function IsLoaded: Boolean; static;
    /// <summary>Full path of the libssl in use. Empty text before loading.</summary>
    class function SslPath: string; static;
    /// <summary>Full path of the libcrypto in use.</summary>
    class function CryptoPath: string; static;
    /// <summary>Version text (e.g. "OpenSSL 3.5.4 30 Sep 2025").</summary>
    class function VersionText: string; static;
  end;

implementation

{$REGION 'uses'}
{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;
{$ENDIF}
{$ENDREGION}

resourcestring
  SNotFound = 'TLS 라이브러리(%s, %s)를 찾지 못했습니다. 찾은 폴더: %s';
  SUnusable = 'TLS 라이브러리를 쓸 수 없습니다: %s';
  SWrongVersion = '%s: 판이 3.x 가 아닙니다(%s)';
  SNoFunction = '%s: 함수 %s 가 없습니다';
  SNotLoadable = '%s: 적재하지 못했습니다(오류 %d)';
  SInitFailed = '%s: 라이브러리를 준비하지 못했습니다';
  SFolderTooLate = 'TLS 라이브러리를 이미 적재했으므로 폴더를 바꿀 수 없습니다: %s';

const
  { "?" in front: optional }
  FunctionNames: array[0..92] of string = (
    'TLS_server_method', 'TLS_client_method', 'OPENSSL_init_ssl', 'SSL_CTX_new', 'SSL_CTX_free', 'SSL_CTX_ctrl',
    'SSL_CTX_set_options', 'SSL_CTX_set_cipher_list', 'SSL_CTX_set_ciphersuites', 'SSL_CTX_set_alpn_select_cb',
    'SSL_CTX_set_alpn_protos', 'SSL_CTX_set_verify', 'SSL_CTX_set_cert_store', 'SSL_CTX_use_cert_and_key',
    'SSL_CTX_set_session_id_context', 'SSL_CTX_add_client_CA', 'SSL_CTX_set_client_hello_cb',
    'SSL_CTX_set_info_callback', 'SSL_CTX_sess_set_new_cb', 'SSL_client_hello_get0_ext', 'SSL_new', 'SSL_free',
    'SSL_ctrl', 'SSL_set_ex_data', 'SSL_get_ex_data', 'SSL_get_ex_data_X509_STORE_CTX_idx', 'SSL_set_bio',
    'SSL_set0_rbio', 'SSL_set0_wbio', 'SSL_set_connect_state', 'SSL_set_accept_state', 'SSL_do_handshake',
    'SSL_read_ex', 'SSL_write_ex', 'SSL_shutdown', 'SSL_get_error', 'SSL_has_pending', 'SSL_version',
    'SSL_get_current_cipher', 'SSL_CIPHER_get_name', 'SSL_get0_alpn_selected', 'SSL_get1_peer_certificate',
    'SSL_set_SSL_CTX', 'SSL_session_reused', 'SSL_set_session', 'SSL_SESSION_free', 'SSL_set_hostflags',
    'SSL_set1_host', 'SSL_get0_param', 'ERR_clear_error', 'ERR_get_error', 'BIO_new', 'BIO_s_mem', 'BIO_new_mem_buf',
    'BIO_free', 'BIO_read', 'BIO_write', 'BIO_ctrl_pending', 'PEM_read_bio_X509', 'PEM_read_bio_PrivateKey',
    'EVP_PKEY_free', 'EVP_sha256', 'X509_free', 'd2i_X509', 'X509_digest', 'X509_STORE_new', 'X509_STORE_free',
    'X509_STORE_up_ref', 'X509_STORE_add_cert', 'X509_STORE_CTX_get_error', 'X509_STORE_CTX_set_error',
    'X509_STORE_CTX_get_current_cert', 'X509_STORE_CTX_get_ex_data', 'X509_VERIFY_PARAM_set1_ip',
    'X509_get_subject_name', 'X509_get_issuer_name', 'X509_NAME_print_ex', 'X509_get0_notBefore',
    'X509_get0_notAfter', 'ASN1_TIME_to_tm', 'X509_get_ext_by_NID', 'X509_get_ext', 'OPENSSL_sk_new_null',
    'OPENSSL_sk_push', 'OPENSSL_sk_free', '?SSL_key_update', '?i2d_SSL_SESSION', '?d2i_SSL_SESSION',
    '?X509V3_EXT_print', '?X509_verify_cert_error_string', '?ERR_reason_error_string', '?SSL_alert_desc_string_long',
    '?OpenSSL_version'
  );

  OPENSSL_INIT_NO_LOAD_CONFIG = UInt64($80);
  OPENSSL_INIT_NO_ATEXIT = UInt64($80000);

{$REGION 'what depends on the OS'}

{$IFDEF MSWINDOWS}
const
  SslFile = 'libssl-3-x64.dll';
  CryptoFile = 'libcrypto-3-x64.dll';
  PathDelimiterOfList = ';';
  LOAD_ALTERED_SEARCH_PATH = $08;
  MODULE_FROM_ADDRESS = $04;
  MODULE_UNCHANGED_COUNT = $02;

type
  TModule = HMODULE;

function OpenModule(const APath: string; out AError: Integer): TModule;
begin
  { the altered search path looks for what the file needs beside the file itself }
  Result := LoadLibraryExW(PWideChar(UnicodeString(APath)), 0, LOAD_ALTERED_SEARCH_PATH);
  AError := if Result = 0 then Integer(GetLastError) else 0;
end;

procedure CloseModule(AModule: TModule);
begin
  FreeLibrary(AModule);
end;

function FindFunction(AModule: TModule; const AName: string): Pointer;
begin
  Result := Pointer(GetProcAddress(AModule, PAnsiChar(AnsiString(AName))));
end;

function PathOfModule(AModule: TModule): string;
begin
  var Buffer: array[0..32767] of WideChar;
  var Count := GetModuleFileNameW(AModule, @Buffer[0], Length(Buffer));
  SetString(Result, PWideChar(@Buffer[0]), Count);
end;

procedure Anchor;
begin
end;

{ the folder of the module this unit was linked into: a package or the program }
function OwnFolder: string;
begin
  Result := '';
  var Module: HMODULE := 0;
  if GetModuleHandleExW(MODULE_FROM_ADDRESS or MODULE_UNCHANGED_COUNT, PWideChar(@Anchor), Module) then
    Result := ExtractFilePath(PathOfModule(Module));
end;

{ the folder of a libcrypto that something else in this process has loaded }
function LoadedFolder: string;
begin
  Result := '';
  var Module := GetModuleHandleW(CryptoFile);
  if Module <> 0 then
    Result := ExtractFilePath(PathOfModule(Module));
end;

function ProgramFolder: string;
begin
  Result := ExtractFilePath(PathOfModule(0));
end;

function IsFullPath(const AFolder: string): Boolean;
begin
  Result := (Length(AFolder) >= 3) and ((AFolder[2] = ':') and CharInSet(AFolder[3], ['\', '/'])
    or (AFolder[1] = '\') and (AFolder[2] = '\'));
end;

{ the folders of PATH, tried one by one by full path: the loader's own search would take the current folder too }
function LastFolders: TArray<string>;
begin
  Result := GetEnvironmentVariable('PATH').Split([PathDelimiterOfList]);
end;

{$ELSE}

const
  SslFile = 'libssl.so.3';
  CryptoFile = 'libcrypto.so.3';
  RTLD_NOW = 2;

type
  TModule = NativeUInt;

  TDlInfo = record
    FileName: PAnsiChar;
    Base: Pointer;
    SymbolName: PAnsiChar;
    SymbolAddress: Pointer;
  end;

function dlopen(AName: PAnsiChar; AFlags: Integer): Pointer; cdecl; external 'c';
function dlclose(AModule: Pointer): Integer; cdecl; external 'c';
function dlsym(AModule: Pointer; AName: PAnsiChar): Pointer; cdecl; external 'c';
function dladdr(AAddress: Pointer; out AInfo: TDlInfo): Integer; cdecl; external 'c';
function readlink(APath, ABuffer: PAnsiChar; ASize: NativeUInt): NativeInt; cdecl; external 'c';

function OpenModule(const APath: string; out AError: Integer): TModule;
begin
  Result := TModule(dlopen(PAnsiChar(UTF8String(APath)), RTLD_NOW));
  AError := if Result = 0 then -1 else 0;
end;

procedure CloseModule(AModule: TModule);
begin
  dlclose(Pointer(AModule));
end;

function FindFunction(AModule: TModule; const AName: string): Pointer;
begin
  Result := dlsym(Pointer(AModule), PAnsiChar(AnsiString(AName)));
end;

function PathOfAddress(AAddress: Pointer): string;
begin
  var Info: TDlInfo;
  Result := '';
  if (dladdr(AAddress, Info) <> 0) and (Info.FileName <> nil) then
    Result := string(UTF8String(Info.FileName));
end;

function PathOfModule(AModule: TModule): string;
begin
  { a function that each of the two has }
  var Address := FindFunction(AModule, 'SSL_new');
  if Address = nil then
    Address := FindFunction(AModule, 'OpenSSL_version_num');
  Result := PathOfAddress(Address);
end;

procedure Anchor;
begin
end;

function OwnFolder: string;
begin
  Result := ExtractFilePath(PathOfAddress(@Anchor));
end;

function LoadedFolder: string;
begin
  Result := '';
end;

function ProgramFolder: string;
begin
  var Buffer: array[0..4095] of AnsiChar;
  var Count := readlink('/proc/self/exe', @Buffer[0], SizeOf(Buffer) - 1);
  if Count <= 0 then
    Exit('');
  Buffer[Count] := #0;
  Result := ExtractFilePath(string(UTF8String(PAnsiChar(@Buffer[0]))));
end;

function IsFullPath(const AFolder: string): Boolean;
begin
  Result := (AFolder <> '') and (AFolder[1] = '/');
end;

{ '' : by name alone, where the distribution keeps its libraries }
function LastFolders: TArray<string>;
begin
  Result := [''];
end;
{$ENDIF}

{$ENDREGION}

var
  { no initialization section is needed: zero is "free" and "not loaded" }
  LoadLock: Integer;
  LoadDone: Integer;
  WantedFolder: string;
  SslModule, CryptoModule: TModule;

procedure Enter;
begin
  while InterlockedCompareExchange(LoadLock, 1, 0) <> 0 do
    Sleep(1);
end;

procedure Leave;
begin
  InterlockedExchange(LoadLock, 0);
end;

{ False: AWhy tells what is wrong with these two files }
function TryPair(const ASslPath, ACryptoPath: string; out AWhy: string): Boolean;
type
  TVersionNumber = function: TSslULong; cdecl;
  TPointers = array[0..High(FunctionNames)] of Pointer;
begin
  Result := False;
  AWhy := '';
  var Error := 0;
  var Crypto := OpenModule(ACryptoPath, Error);
  if Crypto = 0 then
  begin
    AWhy := Format(SNotLoadable, [ACryptoPath, Error]);
    Exit;
  end;

  var Ssl: TModule := 0;
  try
    var VersionAddress := FindFunction(Crypto, 'OpenSSL_version_num');
    var Version: UInt64 := 0;
    if VersionAddress <> nil then
      Version := TVersionNumber(VersionAddress)();
    { MNN00PP0: the major version is the highest of the 32 bits }
    if (Version shr 28) and $F <> 3 then
    begin
      AWhy := Format(SWrongVersion, [ACryptoPath, IntToHex(Int64(Version), 8)]);
      Exit;
    end;

    Ssl := OpenModule(ASslPath, Error);
    if Ssl = 0 then
    begin
      AWhy := Format(SNotLoadable, [ASslPath, Error]);
      Exit;
    end;

    var Functions: TOpenSslFunctions;
    Assert(SizeOf(Functions) = SizeOf(TPointers), 'FunctionNames');
    var Pointers: ^TPointers := @Functions;
    for var I := 0 to High(FunctionNames) do
    begin
      var Name := FunctionNames[I];
      var IsOptional := Name[1] = '?';
      if IsOptional then
        Name := Copy(Name, 2, MaxInt);

      Pointers^[I] := FindFunction(Ssl, Name);
      if Pointers^[I] = nil then
        Pointers^[I] := FindFunction(Crypto, Name);
      if (Pointers^[I] = nil) and not IsOptional then
      begin
        AWhy := Format(SNoFunction, [ASslPath, Name]);
        Exit;
      end;
    end;

    { No exit handler: threads may still run then. On Windows no configuration file: its built-in folder could be
      one that anybody may write to. On Linux it carries the distribution's policy. }
    var Options := OPENSSL_INIT_NO_ATEXIT {$IFDEF MSWINDOWS} or OPENSSL_INIT_NO_LOAD_CONFIG {$ENDIF};
    if Functions.OPENSSL_init_ssl(Options, nil) <> 1 then
    begin
      AWhy := Format(SInitFailed, [ASslPath]);
      Exit;
    end;

    OpenSsl := Functions;
    SslModule := Ssl;
    CryptoModule := Crypto;
    Result := True;
  finally
    if not Result then
    begin
      if Ssl <> 0 then
        CloseModule(Ssl);
      CloseModule(Crypto);
    end;
  end;
end;

procedure LoadLocked;
begin
  var Folders: TArray<string> := [LoadedFolder, WantedFolder, ProgramFolder, OwnFolder];
  var FullCount := Length(Folders);
  Folders := Folders + LastFolders;

  var Tried := '';
  var Problems := '';
  var Seen: TArray<string> := [];
  for var I := 0 to High(Folders) do
  begin
    var Folder := Folders[I].Trim.Trim(['"']);
    if IsFullPath(Folder) then
      Folder := IncludeTrailingPathDelimiter(Folder)
    else if (Folder <> '') or (I < FullCount) then
      Continue;

    var IsNew := True;
    for var Earlier in Seen do
      IsNew := IsNew and not SameText(Earlier, Folder);
    if not IsNew then
      Continue;
    Seen := Seen + [Folder];

    { without a folder (Linux, last) only the loader knows whether there is one }
    if (Folder <> '') and not (FileExists(Folder + SslFile) and FileExists(Folder + CryptoFile)) then
    begin
      if I < FullCount then
        Tried := Tried + (if Tried = '' then '' else ', ') + ExcludeTrailingPathDelimiter(Folder);
      Continue;
    end;

    var Why := '';
    if TryPair(Folder + SslFile, Folder + CryptoFile, Why) then
      Exit;
    Problems := Problems + (if Problems = '' then '' else '; ') + Why;
  end;

  if Problems <> '' then
    raise ETlsLibraryUnusable.CreateFmt(SUnusable, [Problems]);
  raise ETlsLibraryNotFound.CreateFmt(SNotFound, [SslFile, CryptoFile, Tried + (if Tried = '' then '' else ', ') + 'PATH']);
end;

{ TOpenSslLibrary }

class procedure TOpenSslLibrary.SetFolder(const AFolder: string);
begin
  Enter;
  try
    if LoadDone <> 0 then
      raise ETlsLibrary.CreateFmt(SFolderTooLate, [AFolder]);
    WantedFolder := AFolder;
  finally
    Leave;
  end;
end;

class procedure TOpenSslLibrary.Load;
begin
  if IsLoaded then
    Exit;

  Enter;
  try
    if LoadDone = 0 then
    begin
      LoadLocked;
      { the exchange is a full barrier: who sees 1 sees the functions }
      InterlockedExchange(LoadDone, 1);
    end;
  finally
    Leave;
  end;
end;

class function TOpenSslLibrary.IsLoaded: Boolean;
begin
  Result := InterlockedCompareExchange(LoadDone, 0, 0) <> 0;
end;

class function TOpenSslLibrary.SslPath: string;
begin
  Result := if IsLoaded then PathOfModule(SslModule) else '';
end;

class function TOpenSslLibrary.CryptoPath: string;
begin
  Result := if IsLoaded then PathOfModule(CryptoModule) else '';
end;

class function TOpenSslLibrary.VersionText: string;
begin
  Result := '';
  if IsLoaded and Assigned(OpenSsl.OpenSSL_version) then
    Result := string(AnsiString(OpenSsl.OpenSSL_version(0)));
end;

end.
