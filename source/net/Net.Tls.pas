unit Net.Tls;

{ TLS as a transform of bytes: ciphertext in, plaintext and events out, and the other way. It knows no socket, no
  thread, no lock and no timer; OpenSSL looks at the wall clock when it checks the dates of a certificate.

  Who owns what:
  - Options (TTlsServerOptions, TTlsClientOptions) are the caller's, to fill in. Settings copy what they need.
  - Settings (TTlsServerSettings, TTlsClientSettings) are the caller's too and never change. They may be shared by any
    number of threads and may be freed at any time: a session holds what it needs of them by a count of its own.
    A new certificate is new settings; the sessions there are keep the old one.
  - A session belongs to one connection. Its calls may come from different threads, but one after another. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types;
{$ENDREGION}

type
  /// <summary>The settings cannot be made: a certificate or key could not be read, they do not match, or a value is wrong.</summary>
  ETlsSettings = class(ENetError)
  private
    FCode: Integer;
  public
    /// <summary>OpenSSL error number. 0 if none.</summary>
    property Code: Integer read FCode;
  end;

  TTlsVersion = (tvNone, tvTls12, tvTls13);
  TTlsVersions = set of tvTls12..tvTls13;

  /// <summary>Reason of a failure. The text is in TNetError.Text; this is for the program to tell them apart.</summary>
  TTlsFault = (
    tfNone,
    /// <summary>The peer certificate has expired.</summary>
    tfExpired,
    /// <summary>The peer certificate's validity has not started yet.</summary>
    tfNotYetValid,
    /// <summary>The issuer of the peer certificate is not trusted (including self-signed).</summary>
    tfUnknownIssuer,
    /// <summary>The peer certificate is not for the name or address connected to.</summary>
    tfWrongName,
    /// <summary>A certificate the system blocks is in the chain.</summary>
    tfDisallowed,
    /// <summary>The peer certificate failed verification for some other reason.</summary>
    tfBadCertificate,
    /// <summary>The requested client certificate was not given.</summary>
    tfNoCertificate,
    /// <summary>The peer sent an alert and disconnected. The number is in AlertReceived.</summary>
    tfRefusedByPeer,
    /// <summary>The two have no version or cipher suite in common.</summary>
    tfNothingInCommon,
    /// <summary>What was received is not TLS.</summary>
    tfNotTls,
    /// <summary>A record is broken or violates the protocol.</summary>
    tfBroken,
    /// <summary>The transport ended without a close notification.</summary>
    tfTruncated,
    /// <summary>The name to connect to cannot be used (empty or wrong characters).</summary>
    tfBadHost,
    /// <summary>Tried to send on a closed session.</summary>
    tfClosed);

  /// <summary>A certificate chain and private key set. It is PEM with the leaf first and intermediates following.</summary>
  /// <remarks>If the key is left empty, the key is looked for in the chain text (both in one file).</remarks>
  TTlsIdentity = record
    Chain: TBytes;
    Key: TBytes;
    Passphrase: string;
    class function FromText(const AChain, AKey: string; const APassphrase: string = ''): TTlsIdentity; static;
    class function FromFiles(const AChainFile, AKeyFile: string; const APassphrase: string = ''): TTlsIdentity; static;
    function IsEmpty: Boolean;
    /// <summary>Reads them and checks they match. ETlsSettings exception if wrong.</summary>
    procedure Check;
  end;

  /// <summary>Client certificate: not asked, asked but optional (verified if given), required.</summary>
  TTlsClientCertificate = (ccNotAsked, ccAsked, ccRequired);

  /// <summary>One certificate set chosen by name.</summary>
  TTlsNamedIdentity = record
    /// <summary>Server names. "*.example.com" matches one leftmost name.</summary>
    Names: TArray<string>;
    Identity: TTlsIdentity;
    /// <summary>ALPN list for this name. If empty, the settings' list is used.</summary>
    Alpn: TArray<string>;
    /// <summary>If not empty, chosen only when the client offers this ALPN (acme-tls/1 of RFC 8737).</summary>
    OnlyForAlpn: string;
  end;

  /// <summary>Ingredients of server settings. The creator frees it.</summary>
  TTlsServerOptions = class
  public
    /// <summary>Certificate when no name matches. If left empty, unknown names are rejected (it can be empty only when there
/// are per-name certificates).</summary>
    Identity: TTlsIdentity;
    Named: TArray<TTlsNamedIdentity>;
    /// <summary>Protocol names written in order of preference. The server's order wins.</summary>
    Alpn: TArray<string>;
    Versions: TTlsVersions;
    ClientCertificate: TTlsClientCertificate;
    /// <summary>CA that issues client certificates (PEM, several allowed). The system trust store is not used.</summary>
    ClientAuthorities: string;
    constructor Create;
    procedure AddNamed(const ANames: TArray<string>; const AIdentity: TTlsIdentity);
  end;

  /// <summary>Ingredients of client settings. The creator frees it. Left as is, only servers the system trusts are
/// accepted.</summary>
  TTlsClientOptions = class
  private
    FAnyPeerReason: string;
  public
    /// <summary>Additional CAs to trust (PEM, several allowed).</summary>
    ExtraAuthorities: string;
    /// <summary>Leaves out the system trust store and trusts only ExtraAuthorities.</summary>
    OnlyExtraAuthorities: Boolean;
    /// <summary>Certificate to present if the server asks.</summary>
    Identity: TTlsIdentity;
    Alpn: TArray<string>;
    Versions: TTlsVersions;
    /// <summary>Keeps a ticket that shortens the next connection (TTlsSession.TakeTicket).</summary>
    KeepTickets: Boolean;
    constructor Create;
    /// <summary>Does not check the peer's certificate. Anyone in the middle can read and modify.</summary>
    /// <remarks>This is the only way to turn it off. A reason must be written; empty raises. The reason remains in the
    /// settings' AnyPeerReason.</remarks>
    procedure DangerouslyAcceptAnyPeer(const AReason: string);
  end;

  /// <summary>A ticket used when reconnecting. It is a value. Used only when the settings it was received with and the server
/// name are the same. It contains secrets.</summary>
  TTlsTicket = record
  private
    FSettings: Integer;
    FHost: string;
    FBytes: TBytes;
  public
    function IsEmpty: Boolean;
  end;

  /// <summary>A certificate decoded to be readable. Times are UTC.</summary>
  TTlsCertificateInfo = record
    /// <summary>Whether there is a certificate. If False the rest is empty.</summary>
    Present: Boolean;
    Subject: string;
    Issuer: string;
    /// <summary>Text of the subject alternative names (e.g. "DNS:localhost, IP Address:127.0.0.1").</summary>
    Names: string;
    NotBefore: TDateTime;
    NotAfter: TDateTime;
    /// <summary>SHA-256 fingerprint (lower-case hex).</summary>
    Fingerprint: string;
  end;

  /// <summary>What the handshake decided.</summary>
  TTlsAgreement = record
    Version: TTlsVersion;
    Cipher: string;
    /// <summary>Chosen protocol. Empty text if none matched.</summary>
    Alpn: string;
    /// <summary>Server: the name the client sent (lower case). Client: the name sent. Empty text if none.</summary>
    ServerName: string;
    Resumed: Boolean;
  end;

  /// <summary>Result of one call.</summary>
  /// <remarks>The order is fixed: send Output, report Secured, deliver Plain, then PeerEnded or Failure.
  /// Even with a Failure, send Output (the alert) first, then disconnect.</remarks>
  TTlsStep = record
    /// <summary>Bytes to send to the peer. Pieces are 256 KiB or less.</summary>
    Output: TArray<TBytes>;
    /// <summary>Decrypted plain text. Pieces are 256 KiB or less.</summary>
    Plain: TArray<TBytes>;
    /// <summary>The handshake finished in this call. True only once per session.</summary>
    Secured: Boolean;
    /// <summary>The peer's close notification was received in this call. True only once. This side can still send.</summary>
    PeerEnded: Boolean;
    Failure: TNetError;
  end;

  /// <summary>TLS state of one connection. Same shape for both roles. Calls may come from any thread, one at a time.</summary>
  /// <remarks>No call raises an exception (except out of memory).</remarks>
  TTlsSession = class abstract
  public
    /// <summary>Starts. For a client the first message comes out in Output. A server has nothing to do but may call it.</summary>
    function Start: TTlsStep; virtual; abstract;
    /// <summary>Received ciphertext. It may arrive cut anywhere. Also give here the bytes left after a plain conversation.</summary>
    function Received(const ABytes: TBytes): TTlsStep; overload;
    function Received(ABytes: PByte; ACount: Integer): TTlsStep; overload; virtual; abstract;
    /// <summary>Plain text to send. Before the handshake it is kept and put into Output when it finishes (the array is not
/// copied).</summary>
    function Sending(const ABytes: TBytes): TTlsStep; virtual; abstract;
    /// <summary>Sends the close notification. After that nothing can be sent but receiving is possible. Before the handshake
/// there is nothing to send.</summary>
    function Close: TTlsStep; virtual; abstract;
    /// <summary>The transport ended (the peer's TCP end). If cut without a close notification, there is a Failure.</summary>
    function TransportEnded: TTlsStep; virtual; abstract;
    /// <summary>Changes the TLS 1.3 sending keys. Nothing happens in 1.2. Done automatically when much is sent.</summary>
    function UpdateKeys(AAskPeer: Boolean = False): TTlsStep; virtual; abstract;
    function IsSecured: Boolean; virtual; abstract;
    /// <summary>Whether the peer ended with a close notification. Can be asked after disconnection too.</summary>
    function EndedCleanly: Boolean; virtual; abstract;
    /// <summary>What the handshake decided. Empty before it finishes. ServerName may exist earlier.</summary>
    function Agreement: TTlsAgreement; virtual; abstract;
    function PeerCertificate: TTlsCertificateInfo; virtual; abstract;
    /// <summary>Takes out the newest ticket received. An empty ticket if none. Each is best used only once (RFC 8446 C.4).</summary>
    function TakeTicket: TTlsTicket; virtual; abstract;
    function Fault: TTlsFault; virtual; abstract;
    /// <summary>Number of the fatal alert received. -1 if none.</summary>
    function AlertReceived: Integer; virtual; abstract;
    /// <summary>Number of the fatal alert sent. -1 if none.</summary>
    function AlertSent: Integer; virtual; abstract;
  end;

  /// <summary>Server settings. Immutable once made. The creator frees it, even while sessions remain.</summary>
  TTlsServerSettings = class
  private
    FShared: TObject;
  public
    /// <summary>Reads and checks the ingredients. ETlsSettings if wrong, ETlsLibrary if there is no library.</summary>
    constructor Create(AOptions: TTlsServerOptions);
    destructor Destroy; override;
    function NewSession: TTlsSession;
  end;

  /// <summary>Client settings. Immutable once made. The creator frees it, even while sessions remain.</summary>
  TTlsClientSettings = class
  private
    FShared: TObject;
    FAnyPeerReason: string;
    FKeepsTickets: Boolean;
  public
    /// <summary>Reads and checks the ingredients. nil means defaults: only servers the system trusts are accepted.</summary>
    constructor Create(AOptions: TTlsClientOptions = nil);
    destructor Destroy; override;
    /// <summary>AHost is the name or numeric address of the URL. It may differ from where TCP connected. SNI and the name
/// check use it.</summary>
    /// <remarks>For an unusable name Start returns a failure instead of raising. Give internationalized names in the xn--
    /// form.</remarks>
    function NewSession(const AHost: string): TTlsSession; overload;
    function NewSession(const AHost: string; const ATicket: TTlsTicket): TTlsSession; overload;
    /// <summary>If verification is off, the reason. Empty text if on.</summary>
    property AnyPeerReason: string read FAnyPeerReason;
    /// <summary>Whether these settings keep tickets (TTlsClientOptions.KeepTickets).</summary>
    property KeepsTickets: Boolean read FKeepsTickets;
  end;

const
  /// <summary>Upper limit of the pieces handed over.</summary>
  TlsBlockSize = 256 * 1024;

/// <summary>Name of an alert number (e.g. 48 = "unknown CA").</summary>
function TlsAlertText(AAlert: Integer): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Net.Tls.OpenSsl,
  Net.Tls.Trust;
{$ENDREGION}

resourcestring
  SNoCertificateInPem = '%s: PEM 인증서가 없습니다';
  SBadCertificatePem = '%s: 인증서를 읽지 못했습니다(%s)';
  SNoKeyInPem = '%s: PEM 개인 키가 없습니다';
  SBadKeyPem = '%s: 개인 키를 읽지 못했습니다(%s)';
  SKeyLocked = '%s: 개인 키가 암호로 잠겨 있는데 암호를 주지 않았습니다';
  SKeyWrongPassphrase = '%s: 개인 키의 암호가 맞지 않습니다(%s)';
  SNotAPair = '%s: 인증서(%s)와 개인 키가 짝이 아니거나 쓸 수 없습니다(%s)';
  SServerIdentity = '서버 인증서';
  SClientIdentity = '클라이언트 인증서';
  SNamedIdentity = '이름별 인증서 %s';
  SExtraAuthorities = '더 믿을 CA';
  SClientAuthorities = '클라이언트 인증서의 CA';
  SFileUnreadable = '파일을 읽지 못했습니다: %s(%s)';
  SNoIdentity = '서버 설정에 인증서가 없습니다';
  SNoClientAuthorities = '클라이언트 인증서를 물으려면 그것을 발급한 CA 를 주어야 합니다';
  SBadServerName = '서버 이름으로 쓸 수 없습니다: "%s"';
  SDuplicateName = '서버 이름이 두 번 적혔습니다: %s';
  SBadAlpn = 'ALPN 이름은 0x21~0x7E 의 1~255 글자입니다: "%s"';
  SNoVersion = 'TLS 1.2 와 1.3 가운데 하나는 켜야 합니다';
  SNoReason = '상대 검증을 끄는 까닭을 적어야 합니다';
  SNoAuthorities = '믿을 CA 가 없습니다. ExtraAuthorities 를 주거나 시스템의 신뢰 저장소를 쓰십시오';
  SLibraryCall = 'OpenSSL %s 가 실패했습니다(%s)';

  SCertificateFailed = '상대의 인증서를 믿을 수 없습니다: %s';
  SExpired = '"%s" 의 기한이 %s 에 지났습니다';
  SNotYetValid = '"%s" 의 기한이 %s 에 시작됩니다. 이 컴퓨터의 시계도 확인하십시오';
  SSelfSigned = '"%s" 는 자체 서명 인증서이고 믿을 목록에 없습니다';
  SUnknownIssuer = '"%s" 를 발급한 "%s" 을(를) 믿을 목록에서 찾지 못했습니다';
  SWrongName = '접속한 이름은 "%s" 인데 "%s" 의 이름은 %s 입니다';
  SNoNames = '없음(주체 대체 이름이 비어 있음)';
  SDisallowed = '"%s" 는 시스템이 막은 인증서입니다';
  SOtherCertificate = '"%s": %s';
  SNoClientCertificate = '클라이언트가 인증서를 내지 않았습니다';
  SRefusedByPeer = '상대가 TLS 연결을 거절했습니다: 경고 %d(%s)';
  SRefusedOurCertificate = '상대가 이쪽의 인증서를 받아들이지 않았습니다: 경고 %d(%s)';
  SNothingInCommon = '상대와 함께 쓸 수 있는 TLS 판이나 암호 묶음이 없습니다';
  SUnknownServerName = '이 서버에 없는 이름으로 접속했습니다: "%s"';
  SNotTls = '상대가 보낸 것이 TLS 가 아닙니다. 포트나 https 여부를 확인하십시오';
  SDamaged = 'TLS 기록이 깨졌거나 도중에 바뀌었습니다';
  SProtocol = 'TLS 규약에 어긋난 것을 받았습니다';
  STruncatedHandshake = 'TLS 핸드셰이크 도중에 상대가 연결을 끊었습니다';
  STruncated = '상대가 종료 알림 없이 연결을 끊었습니다. 받은 데이터가 잘렸을 수 있습니다';
  SBadHost = 'TLS 로 접속할 이름을 쓸 수 없습니다: "%s"';
  SSessionClosed = '닫은 TLS 연결에는 보낼 수 없습니다';

const
  RecordSize = 16384;
  { a memory BIO never gives memory back: one that has held more than this is replaced }
  SmallBio = 2048;
  { RFC 8446, 5.5: AES-GCM keys are good for 2^24.5 full records }
  RecordsPerKey = 1 shl 23;
  { the longest text of the peer's that goes into a message }
  MaxPeerText = 300;

  Tls13Ciphers = 'TLS_AES_256_GCM_SHA384:TLS_CHACHA20_POLY1305_SHA256:TLS_AES_128_GCM_SHA256';
  Tls12Ciphers = 'ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:ECDHE+AES+SHA384:ECDHE+AES+SHA256:DHE+AES+SHA256:HIGH:'
    + '!aNULL:!eNULL:!EXPORT:!DES:!3DES:!RC4:!MD5:!PSK:!SRP:!CAMELLIA';

  AlertUnrecognizedName = 112;

  { SSL_R_ and PEM_R_ numbers of sslerr.h and pemerr.h; the libraries' numbers are in err.h }
  LibraryPem = 9;
  LibrarySsl = 20;
  ReasonNoStartLine = 108;
  ReasonHttpRequest = 156;
  ReasonHttpsProxyRequest = 155;
  ReasonWrongVersionNumber = 267;
  ReasonNoSharedCipher = 193;
  ReasonUnsupportedProtocol = 258;
  ReasonNoCertificateReturned = 199;
  ReasonBadRecordMac = 281;

{$REGION 'errors, text and certificates of OpenSSL'}

type
  { the first error of the thread's queue: that is where it went wrong, the rest is how it was passed on }
  TSslFailure = record
    Number: TSslULong;
    function Owner: Integer;
    function Reason: Integer;
    function Text: string;
  end;

function TSslFailure.Owner: Integer;
begin
  Result := Integer((Number shr 23) and $FF);
end;

function TSslFailure.Reason: Integer;
begin
  Result := Integer(Number and $7FFFFF);
end;

function TSslFailure.Text: string;
begin
  Result := 'OpenSSL ' + IntToHex(Int64(Number and $FFFFFFFF), 8);
  if (Number <> 0) and Assigned(OpenSsl.ERR_reason_error_string) then
  begin
    var Words := OpenSsl.ERR_reason_error_string(Number);
    if Words <> nil then
      Result := Result + ': ' + string(AnsiString(Words));
  end;
end;

{ reads the queue to its end, so nothing is left for the next user of this thread }
function TakeFailure: TSslFailure;
begin
  Result.Number := OpenSsl.ERR_get_error();
  if Result.Number <> 0 then
    while OpenSsl.ERR_get_error() <> 0 do;
end;

procedure RaiseSettings(const AText: string; ACode: TSslULong = 0);
begin
  var Error := ETlsSettings.Create(AText);
  Error.FCode := Integer(Cardinal(ACode and $FFFFFFFF));
  raise Error;
end;

procedure RaiseCall(const AFunction: string);
begin
  var Failure := TakeFailure;
  RaiseSettings(Format(SLibraryCall, [AFunction, Failure.Text]), Failure.Number);
end;

function TlsAlertText(AAlert: Integer): string;
begin
  Result := 'alert ' + IntToStr(AAlert);
  if (AAlert < 0) or not TOpenSslLibrary.IsLoaded or not Assigned(OpenSsl.SSL_alert_desc_string_long) then
    Exit;
  var Words := OpenSsl.SSL_alert_desc_string_long(AAlert);
  if Words <> nil then
    Result := string(AnsiString(Words));
end;

{ Text the peer chose: no control characters and no end to it would be a way into somebody's log. }
function Harmless(const AText: string): string;
begin
  Result := AText;
  if Length(Result) > MaxPeerText then
    Result := Copy(Result, 1, MaxPeerText) + '...';
  for var I := 1 to Length(Result) do
    if (Result[I] < ' ') or (Result[I] = #127) then
      Result[I] := '?';
end;

function TextOfBio(ABio: PBio): string;
begin
  var Bytes: TBytes;
  SetLength(Bytes, OpenSsl.BIO_ctrl_pending(ABio));
  if Length(Bytes) = 0 then
    Exit('');
  SetLength(Bytes, OpenSsl.BIO_read(ABio, @Bytes[0], Length(Bytes)));
  { bytes that are no UTF-8 become replacement characters }
  Result := Harmless(TEncoding.UTF8.GetString(Bytes));
end;

function TextOfName(AName: PX509Name): string;
begin
  Result := '';
  var Bio := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
  if Bio = nil then
    Exit;
  OpenSsl.X509_NAME_print_ex(Bio, AName, 0, NAME_PRINT_FLAGS);
  Result := TextOfBio(Bio);
  OpenSsl.BIO_free(Bio);
end;

function TimeOf(ATime: Pointer): TDateTime;
begin
  { struct tm begins with nine ints: sec, min, hour, day, month from 0, year from 1900, ...; Linux adds two fields }
  var Parts: array[0..19] of Integer;
  FillChar(Parts, SizeOf(Parts), 0);
  Result := 0;
  if (ATime = nil) or (OpenSsl.ASN1_TIME_to_tm(ATime, @Parts[0]) <> 1) then
    Exit;

  var Day: TDateTime;
  var Time: TDateTime;
  if TryEncodeDate(Word(Parts[5] + 1900), Word(Parts[4] + 1), Word(Parts[3]), Day)
    and TryEncodeTime(Word(Parts[2]), Word(Parts[1]), Word(Parts[0]), 0, Time) then
    Result := Day + Time;
end;

function TimeText(ATime: TDateTime): string;
begin
  Result := FormatDateTime('yyyy"-"mm"-"dd hh":"nn', ATime) + ' UTC';
end;

function DigestOf(ACertificate: PX509): string;
begin
  var Digest: array[0..63] of Byte;
  var Count: Cardinal := 0;
  Result := '';
  if OpenSsl.X509_digest(ACertificate, OpenSsl.EVP_sha256(), @Digest[0], @Count) <> 1 then
    Exit;
  for var I := 0 to Integer(Count) - 1 do
    Result := Result + LowerCase(IntToHex(Digest[I], 2));
end;

function NamesOf(ACertificate: PX509): string;
begin
  Result := '';
  if not Assigned(OpenSsl.X509V3_EXT_print) then
    Exit;
  var Place := OpenSsl.X509_get_ext_by_NID(ACertificate, NID_subject_alt_name, -1);
  if Place < 0 then
    Exit;

  var Bio := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
  if Bio = nil then
    Exit;
  OpenSsl.X509V3_EXT_print(Bio, OpenSsl.X509_get_ext(ACertificate, Place), 0, 0);
  Result := TextOfBio(Bio);
  OpenSsl.BIO_free(Bio);
end;

function Describe(ACertificate: PX509): TTlsCertificateInfo;
begin
  Result := Default(TTlsCertificateInfo);
  if ACertificate = nil then
    Exit;
  Result.Present := True;
  Result.Subject := TextOfName(OpenSsl.X509_get_subject_name(ACertificate));
  Result.Issuer := TextOfName(OpenSsl.X509_get_issuer_name(ACertificate));
  Result.Names := NamesOf(ACertificate);
  Result.NotBefore := TimeOf(OpenSsl.X509_get0_notBefore(ACertificate));
  Result.NotAfter := TimeOf(OpenSsl.X509_get0_notAfter(ACertificate));
  Result.Fingerprint := DigestOf(ACertificate);
end;

type
  TPassphrase = record
    Bytes: TBytes;
    WasAsked: Boolean;
  end;
  PPassphrase = ^TPassphrase;

{ Always given to OpenSSL: without a function of ours it would ask at the console. }
function GivePassphrase(ABuffer: PAnsiChar; ASize, AForWriting: Integer; AData: Pointer): Integer; cdecl;
begin
  Result := -1;
  if AData = nil then
    Exit;
  var Phrase := PPassphrase(AData);
  Phrase.WasAsked := True;
  var Count := Length(Phrase.Bytes);
  if (Count = 0) or (Count > ASize) then
    Exit;
  Move(Phrase.Bytes[0], ABuffer^, Count);
  Result := Count;
end;

procedure FreeCertificates(var AList: TArray<PX509>);
begin
  for var Certificate in AList do
    OpenSsl.X509_free(Certificate);
  AList := nil;
end;

function OpenPem(const ABytes: TBytes): PBio;
begin
  Result := OpenSsl.BIO_new_mem_buf(@ABytes[0], Length(ABytes));
  if Result = nil then
    RaiseCall('BIO_new_mem_buf');
end;

{ every certificate of a PEM text, in its order. AWhat: whose, for the message }
function ReadCertificates(const ABytes: TBytes; const AWhat: string; ASkipBroken: Boolean = False): TArray<PX509>;
begin
  Result := nil;
  if Length(ABytes) = 0 then
    if ASkipBroken then
      Exit
    else
      RaiseSettings(Format(SNoCertificateInPem, [AWhat]));

  OpenSsl.ERR_clear_error();
  var Bio := OpenPem(ABytes);
  try
    var Count := 0;
    while True do
    begin
      var Certificate := OpenSsl.PEM_read_bio_X509(Bio, nil, GivePassphrase, nil);
      if Certificate <> nil then
      begin
        if Count = Length(Result) then
          SetLength(Result, Count * 2 + 4);
        Result[Count] := Certificate;
        Inc(Count);
        Continue;
      end;

      { the text ends with "no start line"; anything else is a certificate that cannot be read }
      var Failure := TakeFailure;
      var IsEnd := (Failure.Owner = LibraryPem) and (Failure.Reason = ReasonNoStartLine) or (Failure.Number = 0);
      if not IsEnd and ASkipBroken and (OpenSsl.BIO_ctrl_pending(Bio) > 0) then
        Continue;

      SetLength(Result, Count);
      if ASkipBroken or IsEnd and (Count > 0) then
        Exit;
      FreeCertificates(Result);
      if IsEnd then
        RaiseSettings(Format(SNoCertificateInPem, [AWhat]));
      RaiseSettings(Format(SBadCertificatePem, [AWhat, Failure.Text]), Failure.Number);
    end;
  finally
    OpenSsl.BIO_free(Bio);
  end;
end;

function ReadKey(const AIdentity: TTlsIdentity; const AWhat: string): PEvpKey;
begin
  var Bytes := if Length(AIdentity.Key) > 0 then AIdentity.Key else AIdentity.Chain;
  { OpenSSL's answer to a text without a key is "unsupported", which helps nobody }
  if Pos('PRIVATE KEY-----', TEncoding.ASCII.GetString(Bytes)) = 0 then
    RaiseSettings(Format(SNoKeyInPem, [AWhat]));

  var Phrase: TPassphrase;
  Phrase.Bytes := TEncoding.UTF8.GetBytes(AIdentity.Passphrase);
  Phrase.WasAsked := False;

  OpenSsl.ERR_clear_error();
  var Bio := OpenPem(Bytes);
  try
    Result := OpenSsl.PEM_read_bio_PrivateKey(Bio, nil, GivePassphrase, @Phrase);
  finally
    OpenSsl.BIO_free(Bio);
  end;
  if Length(Phrase.Bytes) > 0 then
    FillChar(Phrase.Bytes[0], Length(Phrase.Bytes), 0);
  if Result <> nil then
  begin
    OpenSsl.ERR_clear_error();
    Exit;
  end;

  var Failure := TakeFailure;
  if Phrase.WasAsked and (AIdentity.Passphrase = '') then
    RaiseSettings(Format(SKeyLocked, [AWhat]), Failure.Number);
  if Phrase.WasAsked then
    RaiseSettings(Format(SKeyWrongPassphrase, [AWhat, Failure.Text]), Failure.Number);
  RaiseSettings(Format(SBadKeyPem, [AWhat, Failure.Text]), Failure.Number);
end;

{ all three at once, or none }
procedure UseIdentity(ACtx: PSslCtx; const AIdentity: TTlsIdentity; const AWhat: string);
begin
  var Certificates := ReadCertificates(AIdentity.Chain, AWhat);
  var Key: PEvpKey := nil;
  var Chain: POpenSslStack := nil;
  try
    Key := ReadKey(AIdentity, AWhat);
    Chain := OpenSsl.OPENSSL_sk_new_null();
    if Chain = nil then
      RaiseCall('OPENSSL_sk_new_null');
    for var I := 1 to High(Certificates) do
      if OpenSsl.OPENSSL_sk_push(Chain, Certificates[I]) <= 0 then
        RaiseCall('OPENSSL_sk_push');

    { the context takes references of its own }
    if OpenSsl.SSL_CTX_use_cert_and_key(ACtx, Certificates[0], Key, Chain, 1) <> 1 then
    begin
      var Failure := TakeFailure;
      RaiseSettings(Format(SNotAPair, [AWhat, TextOfName(OpenSsl.X509_get_subject_name(Certificates[0])), Failure.Text]),
        Failure.Number);
    end;
  finally
    if Chain <> nil then
      OpenSsl.OPENSSL_sk_free(Chain);
    if Key <> nil then
      OpenSsl.EVP_PKEY_free(Key);
    FreeCertificates(Certificates);
  end;
end;

{$ENDREGION}

{$REGION 'names'}

{ RFC 1035 labels, with the underscore that is met in practice. AWildcard: "*" may be the whole leftmost label }
function IsHostName(const AName: string; AWildcard: Boolean): Boolean;
begin
  Result := False;
  if (AName = '') or (Length(AName) > 253) then
    Exit;

  var Labels := AName.Split(['.']);
  for var I := 0 to High(Labels) do
  begin
    if AWildcard and (I = 0) and (Labels[0] = '*') and (Length(Labels) > 1) then
      Continue;
    if (Labels[I] = '') or (Length(Labels[I]) > 63) or (Labels[I][1] = '-') then
      Exit;
    for var Letter in Labels[I] do
      if not CharInSet(Letter, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
        Exit;
  end;
  Result := True;
end;

{ Lower case, without the dot at the end that marks a full name. }
function PlainName(const AName: string): string;
begin
  Result := LowerCase(AName);
  if Result.EndsWith('.') then
    SetLength(Result, Length(Result) - 1);
end;

{ the protocol list as it goes over the wire (RFC 7301, 3.1) }
function AlpnWire(const ANames: TArray<string>): TBytes;
begin
  Result := nil;
  for var Name in ANames do
  begin
    var IsGood := (Length(Name) >= 1) and (Length(Name) <= 255);
    for var Letter in Name do
      IsGood := IsGood and (Letter >= #$21) and (Letter <= #$7E);
    if not IsGood then
      RaiseSettings(Format(SBadAlpn, [Name]));
    Result := Result + [Byte(Length(Name))] + TEncoding.ASCII.GetBytes(Name);
  end;
end;

{ is the name at ANameAt (its length first) in the list? Returns where, or nil }
function FindAlpn(AList: PByte; ACount: Integer; AName: PByte): PByte;
begin
  var Place := 0;
  while Place < ACount do
  begin
    var Size := AList[Place];
    if Place + 1 + Size > ACount then
      Exit(nil);
    if (Size = AName[0]) and CompareMem(@AList[Place + 1], @AName[1], Size) then
      Exit(@AList[Place]);
    Inc(Place, 1 + Size);
  end;
  Result := nil;
end;

{$ENDREGION}

{$REGION 'what the sessions share'}

type
  { one certificate with its names }
  TContext = class
  public
    Ctx: PSslCtx;
    Names: TArray<string>;
    Alpn: TBytes;
    { with its length in front; empty: whatever the client offers }
    OnlyFor: TBytes;
    destructor Destroy; override;
    procedure SetUp(AIsServer: Boolean; AVersions: TTlsVersions; AStore: PX509Store);
  end;

  { Counted: the settings hold one, each session one. Never changed once it is made. }
  TShared = class
  private
    FHolders: Integer;
  public
    IsServer: Boolean;
    { a client that takes any peer }
    AnyPeer: Boolean;
    { tells one client's settings from another's, for the tickets }
    Number: Integer;
    { the contexts; the first is the one a session begins with }
    Contexts: TArray<TContext>;
    { server: the first has a certificate }
    HasDefault: Boolean;
    { digests of certificates that no chain may have }
    Disallowed: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    procedure Hold;
    procedure Release;
    function Choose(const AName: string; AOffered: PByte; AOfferedCount: Integer): TContext;
  end;

var
  LastNumber: Integer;

destructor TContext.Destroy;
begin
  if Ctx <> nil then
    OpenSsl.SSL_CTX_free(Ctx);
  inherited;
end;

constructor TShared.Create;
begin
  inherited;
  FHolders := 1;
  Number := InterlockedIncrement(LastNumber);
end;

destructor TShared.Destroy;
begin
  for var Context in Contexts do
    Context.Free;
  inherited;
end;

procedure TShared.Hold;
begin
  InterlockedIncrement(FHolders);
end;

procedure TShared.Release;
begin
  if InterlockedDecrement(FHolders) = 0 then
    Destroy;
end;

{ the exact name wins over the wildcard, a certificate for one protocol only over both }
function TShared.Choose(const AName: string; AOffered: PByte; AOfferedCount: Integer): TContext;
begin
  Result := nil;
  if AName = '' then
    Exit;

  var Dot := Pos('.', AName);
  var Wildcard := if Dot > 1 then '*' + Copy(AName, Dot, MaxInt) else '';
  var BestRank := 0;
  for var Context in Contexts do
  begin
    var Rank := 0;
    for var Name in Context.Names do
      if Name = AName then
        Rank := 2
      else if (Name = Wildcard) and (Rank = 0) then
        Rank := 1;
    if Rank = 0 then
      Continue;

    if Length(Context.OnlyFor) > 0 then
    begin
      if (AOffered = nil) or (FindAlpn(AOffered, AOfferedCount, @Context.OnlyFor[0]) = nil) then
        Continue;
      Inc(Rank, 2);
    end;

    if Rank > BestRank then
    begin
      BestRank := Rank;
      Result := Context;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'the session'}

type
  TState = (stHandshake, stOpen, stDead);

  { collects bytes in blocks of at most TlsBlockSize }
  TBlocks = record
  private
    FLast: TBytes;
    FUsed: Integer;
  public
    List: TArray<TBytes>;
    procedure Clear;
    { room for at least one byte. AExpected: how much is still to come, for the size of the block }
    function Room(AExpected: Int64; out ASize: Integer): PByte;
    procedure Took(ACount: Integer);
    procedure Finish;
  end;

  { why the peer's certificate was not taken; filled in by the callback }
  TCertificateProblem = record
    Code: Integer;
    Certificate: TTlsCertificateInfo;
  end;

  TOpenSslSession = class(TTlsSession)
  private
    FShared: TShared;
    FSsl: PSsl;
    { belong to FSsl }
    FInput, FOutput: PBio;
    FInputPeak, FOutputPeak: NativeUInt;
    FState: TState;
    FWriteClosed: Boolean;
    FPeerEnded: Boolean;
    FHost: string;
    FHostIsBad: Boolean;
    { the name the client sent }
    FServerName: string;
    FNameIsUnknown: Boolean;
    { plaintext given before the handshake was done }
    FWaiting: TArray<TBytes>;
    { ciphertext that OpenSSL may still hold of a record that has not come to its end }
    FCarried: Integer;
    FRecordsSent: Integer;
    FTicket: PSslSession;
    FProblem: TCertificateProblem;
    FFault: TTlsFault;
    FAlertReceived, FAlertSent: Integer;
    procedure SetUpClient(const ATicket: TTlsTicket);
    procedure RenewBios;
    procedure Drain(var AOutput: TBlocks; AExpected: Int64);
    procedure GoOn(var AStep: TTlsStep; var AOutput, APlain: TBlocks; AExpected: Int64);
    procedure ReadPlain(var AStep: TTlsStep; var APlain: TBlocks; AExpected: Int64);
    procedure Encrypt(const ABytes: TBytes; var AStep: TTlsStep; var AOutput: TBlocks);
    procedure Fail(var AStep: TTlsStep);
    function Explain(const AFailure: TSslFailure): string;
    function ExplainCertificate: string;
    procedure Die(var AStep: TTlsStep; AKind: TNetFailure; AFault: TTlsFault; const AText: string);
    procedure Finish(var AStep: TTlsStep; var AOutput, APlain: TBlocks);
  public
    constructor Create(AShared: TShared; const AHost: string; const ATicket: TTlsTicket);
    destructor Destroy; override;
    function Start: TTlsStep; override;
    function Received(ABytes: PByte; ACount: Integer): TTlsStep; override;
    function Sending(const ABytes: TBytes): TTlsStep; override;
    function Close: TTlsStep; override;
    function TransportEnded: TTlsStep; override;
    function UpdateKeys(AAskPeer: Boolean): TTlsStep; override;
    function IsSecured: Boolean; override;
    function EndedCleanly: Boolean; override;
    function Agreement: TTlsAgreement; override;
    function PeerCertificate: TTlsCertificateInfo; override;
    function TakeTicket: TTlsTicket; override;
    function Fault: TTlsFault; override;
    function AlertReceived: Integer; override;
    function AlertSent: Integer; override;
  end;

procedure TBlocks.Clear;
begin
  List := nil;
  FLast := nil;
  FUsed := 0;
end;

function TBlocks.Room(AExpected: Int64; out ASize: Integer): PByte;
begin
  if FUsed = Length(FLast) then
  begin
    if FUsed > 0 then
      List := List + [FLast];
    FLast := nil;
    if AExpected < 64 then
      AExpected := 64;
    if AExpected > TlsBlockSize then
      AExpected := TlsBlockSize;
    SetLength(FLast, Integer(AExpected));
    FUsed := 0;
  end;
  ASize := Length(FLast) - FUsed;
  Result := @FLast[FUsed];
end;

procedure TBlocks.Took(ACount: Integer);
begin
  Inc(FUsed, ACount);
end;

procedure TBlocks.Finish;
begin
  if FUsed > 0 then
  begin
    SetLength(FLast, FUsed);
    List := List + [FLast];
  end;
  FLast := nil;
  FUsed := 0;
end;

{ ---- what OpenSSL calls. No exception may leave these; the session is the first slot of the SSL object ---- }

function SessionOf(ASsl: PSsl): TOpenSslSession;
begin
  Result := TOpenSslSession(OpenSsl.SSL_get_ex_data(ASsl, 0));
end;

procedure OnInfo(ASsl: PSsl; AKind, AValue: Integer); cdecl;
begin
  if (AKind <> SSL_CB_READ_ALERT) and (AKind <> SSL_CB_WRITE_ALERT) then
    Exit;
  { the level is in the high byte: only what ends the connection (2) is kept }
  if AValue shr 8 <> 2 then
    Exit;
  var Session := SessionOf(ASsl);
  if Session = nil then
    Exit;
  if AKind = SSL_CB_READ_ALERT then
    Session.FAlertReceived := AValue and $FF
  else
    Session.FAlertSent := AValue and $FF;
end;

function OnVerify(APreverified: Integer; AStoreCtx: PX509StoreCtx): Integer; cdecl;
begin
  Result := 0;
  try
    var Ssl := OpenSsl.X509_STORE_CTX_get_ex_data(AStoreCtx, OpenSsl.SSL_get_ex_data_X509_STORE_CTX_idx());
    if Ssl = nil then
      Exit;
    var Session := SessionOf(Ssl);
    if Session = nil then
      Exit;
    if Session.FShared.AnyPeer then
      Exit(1);

    var Certificate := OpenSsl.X509_STORE_CTX_get_current_cert(AStoreCtx);
    var Code := if APreverified <> 0 then X509_V_OK else OpenSsl.X509_STORE_CTX_get_error(AStoreCtx);
    if (Code = X509_V_OK) and (Certificate <> nil) and (Length(Session.FShared.Disallowed) > 0) then
    begin
      var Digest := DigestOf(Certificate);
      for var Bad in Session.FShared.Disallowed do
        if Bad = Digest then
          Code := X509_V_ERR_CERT_REJECTED;
      if Code <> X509_V_OK then
        OpenSsl.X509_STORE_CTX_set_error(AStoreCtx, Code);
    end;
    if Code = X509_V_OK then
      Exit(1);

    Session.FProblem.Code := Code;
    Session.FProblem.Certificate := Describe(Certificate);
  except
    Result := 0;
  end;
end;

{ Chooses the certificate before anything else of the ClientHello is looked at, so that resumption agrees with it. }
function OnClientHello(ASsl: PSsl; AAlert: PInteger; AData: Pointer): Integer; cdecl;
begin
  Result := SSL_CLIENT_HELLO_ERROR;
  AAlert^ := 80;
  try
    var Session := SessionOf(ASsl);
    var Bytes: PByte := nil;
    var Count: NativeUInt := 0;

    { RFC 6066, 3: list length (2), type (1), name length (2), name. What is malformed OpenSSL itself refuses later }
    if (OpenSsl.SSL_client_hello_get0_ext(ASsl, TLSEXT_TYPE_server_name, @Bytes, @Count) = 1) and (Count > 5)
      and (Bytes[2] = 0) then
    begin
      var Size := Bytes[3] * 256 + Bytes[4];
      if NativeUInt(Size) + 5 <= Count then
      begin
        var Name: string;
        SetString(Name, PAnsiChar(@Bytes[5]), Size);
        Name := PlainName(Name);
        if IsHostName(Name, False) then
          Session.FServerName := Name;
      end;
    end;

    Bytes := nil;
    Count := 0;
    if (OpenSsl.SSL_client_hello_get0_ext(ASsl, TLSEXT_TYPE_alpn, @Bytes, @Count) = 1) and (Count > 2) then
    begin
      Inc(Bytes, 2);
      Dec(Count, 2);
    end
    else
      Bytes := nil;

    var Shared := Session.FShared;
    var Context := Shared.Choose(Session.FServerName, Bytes, Integer(Count));
    if Context <> nil then
    begin
      if OpenSsl.SSL_set_SSL_CTX(ASsl, Context.Ctx) = nil then
        Exit;
    end
    else if not Shared.HasDefault then
    begin
      Session.FNameIsUnknown := True;
      AAlert^ := AlertUnrecognizedName;
      Exit;
    end;
    Result := SSL_CLIENT_HELLO_SUCCESS;
  except
    Result := SSL_CLIENT_HELLO_ERROR;
  end;
end;

{ the server's order wins; without a match the connection goes on without a protocol }
function OnChooseAlpn(ASsl: PSsl; AOut: PPointer; AOutCount: PByte; AIn: PByte; AInCount: Cardinal; AData: Pointer): Integer; cdecl;
begin
  Result := SSL_TLSEXT_ERR_NOACK;
  var Context := TContext(AData);
  var Place := 0;
  while Place < Length(Context.Alpn) do
  begin
    var Found := FindAlpn(AIn, Integer(AInCount), @Context.Alpn[Place]);
    if Found <> nil then
    begin
      AOut^ := @Found[1];
      AOutCount^ := Found[0];
      Exit(SSL_TLSEXT_ERR_OK);
    end;
    Inc(Place, 1 + Context.Alpn[Place]);
  end;
end;

{ 1: the reference is ours now }
function OnNewSession(ASsl: PSsl; ASession: PSslSession): Integer; cdecl;
begin
  Result := 0;
  var Session := SessionOf(ASsl);
  if Session = nil then
    Exit;
  if Session.FTicket <> nil then
    OpenSsl.SSL_SESSION_free(Session.FTicket);
  Session.FTicket := ASession;
  Result := 1;
end;

{ TContext }

procedure TContext.SetUp(AIsServer: Boolean; AVersions: TTlsVersions; AStore: PX509Store);
begin
  if AVersions = [] then
    RaiseSettings(SNoVersion);

  OpenSsl.ERR_clear_error();
  Ctx := OpenSsl.SSL_CTX_new(if AIsServer then OpenSsl.TLS_server_method() else OpenSsl.TLS_client_method());
  if Ctx = nil then
    RaiseCall('SSL_CTX_new');

  var Lowest := if tvTls12 in AVersions then TLS1_2_VERSION else TLS1_3_VERSION;
  var Highest := if tvTls13 in AVersions then TLS1_3_VERSION else TLS1_2_VERSION;
  if (OpenSsl.SSL_CTX_ctrl(Ctx, SSL_CTRL_SET_MIN_PROTO_VERSION, Lowest, nil) <> 1)
    or (OpenSsl.SSL_CTX_ctrl(Ctx, SSL_CTRL_SET_MAX_PROTO_VERSION, Highest, nil) <> 1) then
    RaiseCall('SSL_CTX_set_min_proto_version');
  if OpenSsl.SSL_CTX_set_ciphersuites(Ctx, Tls13Ciphers) <> 1 then
    RaiseCall('SSL_CTX_set_ciphersuites');
  if OpenSsl.SSL_CTX_set_cipher_list(Ctx, Tls12Ciphers) <> 1 then
    RaiseCall('SSL_CTX_set_cipher_list');

  OpenSsl.SSL_CTX_set_options(Ctx, SSL_OP_NO_COMPRESSION or SSL_OP_CIPHER_SERVER_PREFERENCE or SSL_OP_NO_RENEGOTIATION);
  OpenSsl.SSL_CTX_ctrl(Ctx, SSL_CTRL_MODE, SSL_MODE_ENABLE_PARTIAL_WRITE or SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER
    or SSL_MODE_RELEASE_BUFFERS or SSL_MODE_NO_AUTO_CHAIN, nil);
  OpenSsl.SSL_CTX_set_info_callback(Ctx, OnInfo);

  { the context frees the store it is given; several contexts may have the same one }
  if AStore <> nil then
  begin
    if OpenSsl.X509_STORE_up_ref(AStore) <> 1 then
      RaiseCall('X509_STORE_up_ref');
    OpenSsl.SSL_CTX_set_cert_store(Ctx, AStore);
  end;

  if not AIsServer then
    Exit;

  { DHE suites need parameters; OpenSSL has good ones for the size of the key }
  OpenSsl.SSL_CTX_ctrl(Ctx, SSL_CTRL_SET_DH_AUTO, 1, nil);
  { Resumption is by tickets alone: the server keeps nothing of a session that has ended. }
  OpenSsl.SSL_CTX_ctrl(Ctx, SSL_CTRL_SET_SESS_CACHE_MODE, SSL_SESS_CACHE_OFF, nil);
  { the same in all contexts of the settings; other settings have other ticket keys }
  var Mark: Byte := 1;
  if OpenSsl.SSL_CTX_set_session_id_context(Ctx, @Mark, 1) <> 1 then
    RaiseCall('SSL_CTX_set_session_id_context');
end;

{ TOpenSslSession }

constructor TOpenSslSession.Create(AShared: TShared; const AHost: string; const ATicket: TTlsTicket);
begin
  inherited Create;
  FShared := AShared;
  FShared.Hold;
  FAlertReceived := -1;
  FAlertSent := -1;
  FHost := AHost;

  OpenSsl.ERR_clear_error();
  FSsl := OpenSsl.SSL_new(FShared.Contexts[0].Ctx);
  if FSsl = nil then
    RaiseCall('SSL_new');
  FInput := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
  FOutput := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
  if (FInput = nil) or (FOutput = nil) then
  begin
    { not FSsl's yet }
    if FInput <> nil then
      OpenSsl.BIO_free(FInput);
    if FOutput <> nil then
      OpenSsl.BIO_free(FOutput);
    RaiseCall('BIO_new');
  end;
  OpenSsl.SSL_set_bio(FSsl, FInput, FOutput);
  if OpenSsl.SSL_set_ex_data(FSsl, 0, Self) <> 1 then
    RaiseCall('SSL_set_ex_data');

  if FShared.IsServer then
    OpenSsl.SSL_set_accept_state(FSsl)
  else
  begin
    OpenSsl.SSL_set_connect_state(FSsl);
    SetUpClient(ATicket);
  end;
end;

destructor TOpenSslSession.Destroy;
begin
  if FTicket <> nil then
    OpenSsl.SSL_SESSION_free(FTicket);
  if FSsl <> nil then
    OpenSsl.SSL_free(FSsl);
  if FShared <> nil then
    FShared.Release;
  inherited;
end;

{ Whatever cannot be set up for the check of the name makes the host bad: it must not end in a check left out. }
procedure TOpenSslSession.SetUpClient(const ATicket: TTlsTicket);
begin
  var Host := FHost;
  if Host.StartsWith('[') and Host.EndsWith(']') then
    Host := Copy(Host, 2, Length(Host) - 2);
  { the zone of an IPv6 address means something on this machine only }
  var Zone := Pos('%', Host);
  if (Zone > 0) and (Pos(':', Host) > 0) then
    Host := Copy(Host, 1, Zone - 1);

  var Address: TNetAddress;
  if TNetAddress.TryParse(Host, 0, Address) then
  begin
    { an address is not sent as a server name (RFC 6066, 3) }
    var Count := if Address.Family = nfaIpv4 then 4 else 16;
    FHostIsBad := OpenSsl.X509_VERIFY_PARAM_set1_ip(OpenSsl.SSL_get0_param(FSsl), @Address.Bytes[0], Count) <> 1;
  end
  else
  begin
    Host := PlainName(Host);
    if IsHostName(Host, False) then
    begin
      var Name := AnsiString(Host);
      { RFC 9525: the names are in the extension, never in the subject; "*" is a whole label }
      OpenSsl.SSL_set_hostflags(FSsl, X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS or X509_CHECK_FLAG_NEVER_CHECK_SUBJECT);
      FHostIsBad := (OpenSsl.SSL_set1_host(FSsl, PAnsiChar(Name)) <> 1)
        or (OpenSsl.SSL_ctrl(FSsl, SSL_CTRL_SET_TLSEXT_HOSTNAME, 0, PAnsiChar(Name)) <> 1);
      FServerName := Host;
    end
    else
      { without a check a connection needs no name }
      FHostIsBad := (FHost <> '') or not FShared.AnyPeer;
  end;
  FHost := Host;

  { A resumed connection is not checked again, so a ticket is good for the same name and the same settings only. }
  if FHostIsBad or ATicket.IsEmpty or (ATicket.FSettings <> FShared.Number) or (ATicket.FHost <> FHost)
    or not Assigned(OpenSsl.d2i_SSL_SESSION) then
    Exit;
  var Place := Pointer(@ATicket.FBytes[0]);
  var Earlier := OpenSsl.d2i_SSL_SESSION(nil, @Place, Length(ATicket.FBytes));
  if Earlier <> nil then
  begin
    OpenSsl.SSL_set_session(FSsl, Earlier);
    OpenSsl.SSL_SESSION_free(Earlier);
  end;
end;

{ Both BIOs are empty here. One that has been large would keep that memory as long as the connection lives. }
procedure TOpenSslSession.RenewBios;
begin
  if FInputPeak > SmallBio then
  begin
    var Fresh := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
    if Fresh <> nil then
    begin
      OpenSsl.SSL_set0_rbio(FSsl, Fresh);
      FInput := Fresh;
      FInputPeak := 0;
    end;
  end;
  if FOutputPeak > SmallBio then
  begin
    var Fresh := OpenSsl.BIO_new(OpenSsl.BIO_s_mem());
    if Fresh <> nil then
    begin
      OpenSsl.SSL_set0_wbio(FSsl, Fresh);
      FOutput := Fresh;
      FOutputPeak := 0;
    end;
  end;
end;

{ AExpected: how much more will follow what is there now }
procedure TOpenSslSession.Drain(var AOutput: TBlocks; AExpected: Int64);
begin
  var Pending := OpenSsl.BIO_ctrl_pending(FOutput);
  if Pending > FOutputPeak then
    FOutputPeak := Pending;
  while Pending > 0 do
  begin
    var Size := 0;
    var Target := AOutput.Room(Int64(Pending) + AExpected, Size);
    var Count := OpenSsl.BIO_read(FOutput, Target, Size);
    if Count <= 0 then
      Exit;
    AOutput.Took(Count);
    Dec(Pending, Count);
  end;
end;

procedure TOpenSslSession.Finish(var AStep: TTlsStep; var AOutput, APlain: TBlocks);
begin
  Drain(AOutput, 0);
  AOutput.Finish;
  APlain.Finish;
  AStep.Output := AOutput.List;
  AStep.Plain := APlain.List;
  if FState = stOpen then
    RenewBios;
end;

procedure TOpenSslSession.Die(var AStep: TTlsStep; AKind: TNetFailure; AFault: TTlsFault; const AText: string);
begin
  FState := stDead;
  FWaiting := nil;
  FFault := AFault;
  AStep.Failure := TNetError.Make(AKind, AText);
end;

function TOpenSslSession.ExplainCertificate: string;
begin
  var Who := FProblem.Certificate.Subject;
  if Who = '' then
    Who := FProblem.Certificate.Names;
  case FProblem.Code of
    X509_V_ERR_CERT_HAS_EXPIRED:
      begin
        FFault := tfExpired;
        Result := Format(SExpired, [Who, TimeText(FProblem.Certificate.NotAfter)]);
      end;
    X509_V_ERR_CERT_NOT_YET_VALID:
      begin
        FFault := tfNotYetValid;
        Result := Format(SNotYetValid, [Who, TimeText(FProblem.Certificate.NotBefore)]);
      end;
    X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT, X509_V_ERR_SELF_SIGNED_CERT_IN_CHAIN:
      begin
        FFault := tfUnknownIssuer;
        Result := Format(SSelfSigned, [Who]);
      end;
    X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT, X509_V_ERR_UNABLE_TO_GET_ISSUER_CERT_LOCALLY,
    X509_V_ERR_UNABLE_TO_VERIFY_LEAF_SIGNATURE:
      begin
        FFault := tfUnknownIssuer;
        Result := Format(SUnknownIssuer, [Who, FProblem.Certificate.Issuer]);
      end;
    X509_V_ERR_HOSTNAME_MISMATCH, X509_V_ERR_IP_ADDRESS_MISMATCH:
      begin
        FFault := tfWrongName;
        Result := Format(SWrongName, [FHost, Who,
          if FProblem.Certificate.Names <> '' then FProblem.Certificate.Names else SNoNames]);
      end;
    X509_V_ERR_CERT_REJECTED:
      begin
        FFault := tfDisallowed;
        Result := Format(SDisallowed, [Who]);
      end;
  else
    FFault := tfBadCertificate;
    var Words := 'X509 ' + IntToStr(FProblem.Code);
    if Assigned(OpenSsl.X509_verify_cert_error_string) then
      Words := string(AnsiString(OpenSsl.X509_verify_cert_error_string(FProblem.Code)));
    Result := Format(SOtherCertificate, [Who, Words]);
  end;
  Result := Format(SCertificateFailed, [Result]);
end;

function TOpenSslSession.Explain(const AFailure: TSslFailure): string;
begin
  if FProblem.Code <> X509_V_OK then
    Exit(ExplainCertificate);

  if FAlertReceived >= 0 then
  begin
    FFault := tfRefusedByPeer;
    { 41..49 and 116: about a certificate, and it can only be ours }
    var Words := if (FAlertReceived in [41..49, 116]) then SRefusedOurCertificate else SRefusedByPeer;
    Exit(Format(Words, [FAlertReceived, TlsAlertText(FAlertReceived)]));
  end;

  if FNameIsUnknown then
  begin
    FFault := tfNothingInCommon;
    Exit(Format(SUnknownServerName, [FServerName]));
  end;

  FFault := tfBroken;
  Result := SProtocol;
  if AFailure.Owner <> LibrarySsl then
    Exit;
  case AFailure.Reason of
    ReasonNoCertificateReturned:
      begin
        FFault := tfNoCertificate;
        Result := SNoClientCertificate;
      end;
    ReasonNoSharedCipher, ReasonUnsupportedProtocol:
      begin
        FFault := tfNothingInCommon;
        Result := SNothingInCommon;
      end;
    ReasonHttpRequest, ReasonHttpsProxyRequest, ReasonWrongVersionNumber:
      { once there are keys a wrong header is damage }
      if FState = stHandshake then
      begin
        FFault := tfNotTls;
        Result := SNotTls;
      end
      else
        Result := SDamaged;
    ReasonBadRecordMac:
      Result := SDamaged;
  end;
end;

{ Directly after the call that failed, in the same thread: the queue of errors is the thread's. }
procedure TOpenSslSession.Fail(var AStep: TTlsStep);
begin
  var Failure := TakeFailure;
  var Text := Explain(Failure);
  if Failure.Number <> 0 then
    Text := Text + ' (' + Failure.Text + ')';
  if (FAlertSent >= 0) and (FAlertReceived < 0) then
    Text := Text + ' [alert ' + IntToStr(FAlertSent) + ']';
  Die(AStep, nfTls, FFault, Text);
  AStep.Failure.Code := Integer(Cardinal(Failure.Number and $FFFFFFFF));
end;

procedure TOpenSslSession.ReadPlain(var AStep: TTlsStep; var APlain: TBlocks; AExpected: Int64);
begin
  while not FPeerEnded do
  begin
    var Size := 0;
    var Target := APlain.Room(AExpected, Size);
    var Count: NativeUInt := 0;
    OpenSsl.ERR_clear_error();
    var Answer := OpenSsl.SSL_read_ex(FSsl, Target, Size, @Count);
    if Answer = 1 then
    begin
      APlain.Took(Integer(Count));
      Dec(AExpected, Count);
      Continue;
    end;

    case OpenSsl.SSL_get_error(FSsl, Answer) of
      SSL_ERROR_WANT_READ:
        Exit;
      SSL_ERROR_ZERO_RETURN:
        begin
          FPeerEnded := True;
          AStep.PeerEnded := True;
        end;
    else
      Fail(AStep);
      Exit;
    end;
  end;
end;

{ as far as the bytes in the input BIO go }
procedure TOpenSslSession.GoOn(var AStep: TTlsStep; var AOutput, APlain: TBlocks; AExpected: Int64);
begin
  if FState = stHandshake then
  begin
    OpenSsl.ERR_clear_error();
    var Answer := OpenSsl.SSL_do_handshake(FSsl);
    if Answer <> 1 then
    begin
      if OpenSsl.SSL_get_error(FSsl, Answer) <> SSL_ERROR_WANT_READ then
        Fail(AStep);
      Drain(AOutput, 0);
      Exit;
    end;

    FState := stOpen;
    AStep.Secured := True;
    Drain(AOutput, 0);
    { what the handshake needed will not be needed again }
    FInputPeak := SmallBio + 1;
    FOutputPeak := SmallBio + 1;

    { what was sent too early goes out now, in its order }
    var Waiting := FWaiting;
    FWaiting := nil;
    for var Bytes in Waiting do
      if FState = stOpen then
        Encrypt(Bytes, AStep, AOutput);
  end;

  if FState = stOpen then
    ReadPlain(AStep, APlain, AExpected);
end;

procedure TOpenSslSession.Encrypt(const ABytes: TBytes; var AStep: TTlsStep; var AOutput: TBlocks);
begin
  var Place := 0;
  while Place < Length(ABytes) do
  begin
    var Size := Length(ABytes) - Place;
    if Size > RecordSize then
      Size := RecordSize;
    var Count: NativeUInt := 0;
    OpenSsl.ERR_clear_error();
    if OpenSsl.SSL_write_ex(FSsl, @ABytes[Place], Size, @Count) <> 1 then
    begin
      { a memory BIO always takes, and renegotiation is off: there is nothing to wait for }
      Fail(AStep);
      Exit;
    end;
    Inc(Place, Integer(Count));

    { emptied record by record, so the BIO stays small and OpenSSL does not copy it to grow it }
    var Rest := Int64(Length(ABytes) - Place);
    Drain(AOutput, if Rest > 0 then Rest + (Rest div RecordSize + 1) * 32 else 0);

    Inc(FRecordsSent);
    if FRecordsSent >= RecordsPerKey then
    begin
      FRecordsSent := 0;
      if (OpenSsl.SSL_version(FSsl) = TLS1_3_VERSION) and Assigned(OpenSsl.SSL_key_update) then
        OpenSsl.SSL_key_update(FSsl, SSL_KEY_UPDATE_NOT_REQUESTED);
    end;
  end;
end;

function TOpenSslSession.Start: TTlsStep;
begin
  Result := Default(TTlsStep);
  if FState <> stHandshake then
    Exit;
  if FHostIsBad then
  begin
    Die(Result, nfTls, tfBadHost, Format(SBadHost, [Harmless(FHost)]));
    Exit;
  end;

  var Output, Plain: TBlocks;
  Output.Clear;
  Plain.Clear;
  GoOn(Result, Output, Plain, 0);
  Finish(Result, Output, Plain);
end;

function TOpenSslSession.Received(ABytes: PByte; ACount: Integer): TTlsStep;
begin
  Result := Default(TTlsStep);
  if (FState = stDead) or FPeerEnded or (ACount <= 0) then
    Exit;
  if FHostIsBad then
    Exit(Start);

  var Output, Plain: TBlocks;
  Output.Clear;
  Plain.Clear;
  while (ACount > 0) and (FState <> stDead) and not FPeerEnded do
  begin
    { a record at a time, so the BIO stays small }
    var Size := if ACount > RecordSize then RecordSize else ACount;
    if OpenSsl.BIO_write(FInput, ABytes, Size) <> Size then
    begin
      OpenSsl.ERR_clear_error();
      OutOfMemoryError;
    end;
    if NativeUInt(Size) > FInputPeak then
      FInputPeak := Size;

    GoOn(Result, Output, Plain, Int64(FCarried) + ACount);
    Inc(ABytes, Size);
    Dec(ACount, Size);

    { what a record that is not complete may add to the next plaintext }
    if FState <> stDead then
      if OpenSsl.SSL_has_pending(FSsl) = 0 then
        FCarried := 0
      else if FCarried < RecordSize then
        Inc(FCarried, Size);
  end;
  Finish(Result, Output, Plain);
end;

function TOpenSslSession.Sending(const ABytes: TBytes): TTlsStep;
begin
  Result := Default(TTlsStep);
  if FWriteClosed or (FState = stDead) then
  begin
    { the first failure stays the one that is asked for }
    Result.Failure := TNetError.Make(nfClosed, SSessionClosed);
    if FFault = tfNone then
      FFault := tfClosed;
    Exit;
  end;
  if Length(ABytes) = 0 then
    Exit;
  if FState = stHandshake then
  begin
    FWaiting := FWaiting + [ABytes];
    Exit;
  end;

  var Output, Plain: TBlocks;
  Output.Clear;
  Plain.Clear;
  Encrypt(ABytes, Result, Output);
  Finish(Result, Output, Plain);
end;

function TOpenSslSession.Close: TTlsStep;
begin
  Result := Default(TTlsStep);
  if FWriteClosed or (FState = stDead) then
    Exit;
  FWriteClosed := True;
  if FState = stHandshake then
  begin
    { nobody has agreed on anything yet }
    FState := stDead;
    FWaiting := nil;
    Exit;
  end;

  var Output, Plain: TBlocks;
  Output.Clear;
  Plain.Clear;
  OpenSsl.ERR_clear_error();
  { 0: sent, the peer's has not come. 1: both. Less: it cannot be sent, which ends as a cut would }
  if OpenSsl.SSL_shutdown(FSsl) < 0 then
    OpenSsl.ERR_clear_error();
  Finish(Result, Output, Plain);
end;

function TOpenSslSession.TransportEnded: TTlsStep;
begin
  Result := Default(TTlsStep);
  if FState = stHandshake then
    Die(Result, nfTls, tfTruncated, STruncatedHandshake)
  else if (FState = stOpen) and not FPeerEnded and not FWriteClosed then
    Die(Result, nfClosed, tfTruncated, STruncated);
  FState := stDead;
end;

function TOpenSslSession.UpdateKeys(AAskPeer: Boolean): TTlsStep;
begin
  Result := Default(TTlsStep);
  if (FState <> stOpen) or FWriteClosed or not Assigned(OpenSsl.SSL_key_update)
    or (OpenSsl.SSL_version(FSsl) <> TLS1_3_VERSION) then
    Exit;

  var Output, Plain: TBlocks;
  Output.Clear;
  Plain.Clear;
  OpenSsl.ERR_clear_error();
  if OpenSsl.SSL_key_update(FSsl, if AAskPeer then SSL_KEY_UPDATE_REQUESTED else SSL_KEY_UPDATE_NOT_REQUESTED) = 1 then
  begin
    FRecordsSent := 0;
    if OpenSsl.SSL_do_handshake(FSsl) <> 1 then
      Fail(Result);
  end
  else
    OpenSsl.ERR_clear_error();
  Finish(Result, Output, Plain);
end;

function TOpenSslSession.IsSecured: Boolean;
begin
  Result := FState = stOpen;
end;

function TOpenSslSession.EndedCleanly: Boolean;
begin
  Result := FPeerEnded;
end;

function TOpenSslSession.Agreement: TTlsAgreement;
begin
  Result := Default(TTlsAgreement);
  Result.ServerName := FServerName;
  var Cipher := OpenSsl.SSL_get_current_cipher(FSsl);
  if (FState = stHandshake) or (Cipher = nil) then
    Exit;

  case OpenSsl.SSL_version(FSsl) of
    TLS1_2_VERSION: Result.Version := tvTls12;
    TLS1_3_VERSION: Result.Version := tvTls13;
  end;
  Result.Cipher := string(AnsiString(OpenSsl.SSL_CIPHER_get_name(Cipher)));
  Result.Resumed := OpenSsl.SSL_session_reused(FSsl) = 1;

  var Name: PAnsiChar := nil;
  var Count: Cardinal := 0;
  OpenSsl.SSL_get0_alpn_selected(FSsl, @Name, @Count);
  if Count > 0 then
    SetString(Result.Alpn, Name, Integer(Count));
end;

function TOpenSslSession.PeerCertificate: TTlsCertificateInfo;
begin
  { one that was refused is worth showing too }
  if FProblem.Code <> X509_V_OK then
    Exit(FProblem.Certificate);
  var Certificate := OpenSsl.SSL_get1_peer_certificate(FSsl);
  Result := Describe(Certificate);
  if Certificate <> nil then
    OpenSsl.X509_free(Certificate);
end;

function TOpenSslSession.TakeTicket: TTlsTicket;
begin
  Result := Default(TTlsTicket);
  if (FTicket = nil) or not Assigned(OpenSsl.i2d_SSL_SESSION) then
    Exit;

  OpenSsl.ERR_clear_error();
  var Count := OpenSsl.i2d_SSL_SESSION(FTicket, nil);
  if Count > 0 then
  begin
    SetLength(Result.FBytes, Count);
    var Place := Pointer(@Result.FBytes[0]);
    OpenSsl.i2d_SSL_SESSION(FTicket, @Place);
    Result.FSettings := FShared.Number;
    Result.FHost := FHost;
  end;
  OpenSsl.SSL_SESSION_free(FTicket);
  FTicket := nil;
end;

function TOpenSslSession.Fault: TTlsFault;
begin
  Result := FFault;
end;

function TOpenSslSession.AlertReceived: Integer;
begin
  Result := FAlertReceived;
end;

function TOpenSslSession.AlertSent: Integer;
begin
  Result := FAlertSent;
end;

{ TTlsSession }

function TTlsSession.Received(const ABytes: TBytes): TTlsStep;
begin
  Result := Received(PByte(ABytes), Length(ABytes));
end;

{$ENDREGION}

{$REGION 'options and settings'}

{ TTlsIdentity }

class function TTlsIdentity.FromText(const AChain, AKey, APassphrase: string): TTlsIdentity;
begin
  Result.Chain := TEncoding.UTF8.GetBytes(AChain);
  Result.Key := TEncoding.UTF8.GetBytes(AKey);
  Result.Passphrase := APassphrase;
end;

class function TTlsIdentity.FromFiles(const AChainFile, AKeyFile, APassphrase: string): TTlsIdentity;

  function BytesOfFile(const AFile: string): TBytes;
  begin
    try
      Result := TFile.ReadAllBytes(AFile);
    except
      on Error: Exception do
        RaiseSettings(Format(SFileUnreadable, [AFile, Error.Message]));
    end;
  end;

begin
  Result.Chain := BytesOfFile(AChainFile);
  Result.Key := if AKeyFile <> '' then BytesOfFile(AKeyFile) else nil;
  Result.Passphrase := APassphrase;
end;

function TTlsIdentity.IsEmpty: Boolean;
begin
  Result := (Length(Chain) = 0) and (Length(Key) = 0);
end;

procedure TTlsIdentity.Check;
begin
  TOpenSslLibrary.Load;
  var Context := TContext.Create;
  try
    Context.SetUp(True, [tvTls12, tvTls13], nil);
    UseIdentity(Context.Ctx, Self, SServerIdentity);
  finally
    Context.Free;
  end;
end;

{ TTlsServerOptions }

constructor TTlsServerOptions.Create;
begin
  inherited;
  Versions := [tvTls12, tvTls13];
end;

procedure TTlsServerOptions.AddNamed(const ANames: TArray<string>; const AIdentity: TTlsIdentity);
begin
  var Item := Default(TTlsNamedIdentity);
  Item.Names := ANames;
  Item.Identity := AIdentity;
  Named := Named + [Item];
end;

{ TTlsClientOptions }

constructor TTlsClientOptions.Create;
begin
  inherited;
  Versions := [tvTls12, tvTls13];
end;

procedure TTlsClientOptions.DangerouslyAcceptAnyPeer(const AReason: string);
begin
  if AReason.Trim = '' then
    RaiseSettings(SNoReason);
  FAnyPeerReason := AReason;
end;

{ TTlsTicket }

function TTlsTicket.IsEmpty: Boolean;
begin
  Result := Length(FBytes) = 0;
end;

procedure AddToStore(AStore: PX509Store; ACertificate: PX509);
begin
  if OpenSsl.X509_STORE_add_cert(AStore, ACertificate) <> 1 then
    RaiseCall('X509_STORE_add_cert');
end;

{ TTlsServerSettings }

constructor TTlsServerSettings.Create(AOptions: TTlsServerOptions);
begin
  inherited Create;
  TOpenSslLibrary.Load;
  if AOptions.Identity.IsEmpty and (Length(AOptions.Named) = 0) then
    RaiseSettings(SNoIdentity);

  var Shared := TShared.Create;
  FShared := Shared;
  Shared.IsServer := True;
  Shared.HasDefault := not AOptions.Identity.IsEmpty;
  var CommonAlpn := AlpnWire(AOptions.Alpn);

  var Authorities: TArray<PX509> := nil;
  var Store: PX509Store := nil;
  try
    if AOptions.ClientCertificate <> ccNotAsked then
    begin
      if AOptions.ClientAuthorities.Trim = '' then
        RaiseSettings(SNoClientAuthorities);
      Authorities := ReadCertificates(TEncoding.UTF8.GetBytes(AOptions.ClientAuthorities), SClientAuthorities);
      Store := OpenSsl.X509_STORE_new();
      if Store = nil then
        RaiseCall('X509_STORE_new');
      for var Authority in Authorities do
        AddToStore(Store, Authority);
    end;

    { the first is the default; the others have names }
    var Taken: TArray<string> := nil;
    for var I := -1 to High(AOptions.Named) do
    begin
      var Context := TContext.Create;
      Shared.Contexts := Shared.Contexts + [Context];
      Context.SetUp(True, AOptions.Versions, Store);
      Context.Alpn := CommonAlpn;

      if I < 0 then
      begin
        if Shared.HasDefault then
          UseIdentity(Context.Ctx, AOptions.Identity, SServerIdentity);
      end
      else
      begin
        var Item := AOptions.Named[I];
        if Length(Item.Names) = 0 then
          RaiseSettings(Format(SBadServerName, ['']));
        for var Name in Item.Names do
        begin
          var Plain := PlainName(Name);
          if not IsHostName(Plain, True) then
            RaiseSettings(Format(SBadServerName, [Name]));
          { the same name twice is a mistake, unless one of them is for a protocol of its own }
          for var Earlier in Taken do
            if Earlier = Plain + '|' + Item.OnlyForAlpn then
              RaiseSettings(Format(SDuplicateName, [Name]));
          Taken := Taken + [Plain + '|' + Item.OnlyForAlpn];
          Context.Names := Context.Names + [Plain];
        end;
        if Item.OnlyForAlpn <> '' then
        begin
          Context.OnlyFor := AlpnWire([Item.OnlyForAlpn]);
          Context.Alpn := Context.OnlyFor;
        end;
        if Length(Item.Alpn) > 0 then
          Context.Alpn := AlpnWire(Item.Alpn);
        UseIdentity(Context.Ctx, Item.Identity, Format(SNamedIdentity, [Item.Names[0]]));
      end;

      OpenSsl.SSL_CTX_set_client_hello_cb(Context.Ctx, OnClientHello, nil);
      if Length(Context.Alpn) > 0 then
        OpenSsl.SSL_CTX_set_alpn_select_cb(Context.Ctx, OnChooseAlpn, Context);

      var Mode := SSL_VERIFY_NONE;
      if AOptions.ClientCertificate <> ccNotAsked then
        Mode := SSL_VERIFY_PEER;
      if AOptions.ClientCertificate = ccRequired then
        Mode := Mode or SSL_VERIFY_FAIL_IF_NO_PEER_CERT;
      OpenSsl.SSL_CTX_set_verify(Context.Ctx, Mode, OnVerify);
      { the names a client chooses its certificate by }
      for var Authority in Authorities do
        if OpenSsl.SSL_CTX_add_client_CA(Context.Ctx, Authority) <> 1 then
          RaiseCall('SSL_CTX_add_client_CA');
    end;
  finally
    if Store <> nil then
      OpenSsl.X509_STORE_free(Store);
    FreeCertificates(Authorities);
  end;
end;

destructor TTlsServerSettings.Destroy;
begin
  if FShared <> nil then
    TShared(FShared).Release;
  inherited;
end;

function TTlsServerSettings.NewSession: TTlsSession;
begin
  Result := TOpenSslSession.Create(TShared(FShared), '', Default(TTlsTicket));
end;

{ TTlsClientSettings }

procedure AddSystemTrust(AStore: PX509Store; AShared: TShared);
begin
  var Trust := TSystemTrust.Current;

  { One certificate that OpenSSL cannot read must not keep the others out: the system's list is not ours. }
  for var Bytes in Trust.Certificates do
  begin
    var Place := Pointer(@Bytes[0]);
    var Certificate := OpenSsl.d2i_X509(nil, @Place, Length(Bytes));
    if Certificate <> nil then
    begin
      OpenSsl.X509_STORE_add_cert(AStore, Certificate);
      OpenSsl.X509_free(Certificate);
    end;
  end;

  for var Bundle in Trust.Bundles do
  begin
    var Certificates := ReadCertificates(Bundle, '', True);
    for var Certificate in Certificates do
      OpenSsl.X509_STORE_add_cert(AStore, Certificate);
    FreeCertificates(Certificates);
  end;

  for var Bytes in Trust.Disallowed do
  begin
    var Place := Pointer(@Bytes[0]);
    var Certificate := OpenSsl.d2i_X509(nil, @Place, Length(Bytes));
    if Certificate <> nil then
    begin
      AShared.Disallowed := AShared.Disallowed + [DigestOf(Certificate)];
      OpenSsl.X509_free(Certificate);
    end;
  end;
  OpenSsl.ERR_clear_error();
end;

constructor TTlsClientSettings.Create(AOptions: TTlsClientOptions);
begin
  inherited Create;
  TOpenSslLibrary.Load;

  var Defaults: TTlsClientOptions := nil;
  if AOptions = nil then
  begin
    Defaults := TTlsClientOptions.Create;
    AOptions := Defaults;
  end;

  var Shared := TShared.Create;
  FShared := Shared;
  FAnyPeerReason := AOptions.FAnyPeerReason;
  FKeepsTickets := AOptions.KeepTickets;
  Shared.AnyPeer := FAnyPeerReason <> '';

  var Store: PX509Store := nil;
  try
    Store := OpenSsl.X509_STORE_new();
    if Store = nil then
      RaiseCall('X509_STORE_new');
    if not Shared.AnyPeer then
    begin
      if AOptions.OnlyExtraAuthorities and (AOptions.ExtraAuthorities.Trim = '') then
        RaiseSettings(SNoAuthorities);
      if not AOptions.OnlyExtraAuthorities then
        AddSystemTrust(Store, Shared);
    end;
    if AOptions.ExtraAuthorities.Trim <> '' then
    begin
      var Extra := ReadCertificates(TEncoding.UTF8.GetBytes(AOptions.ExtraAuthorities), SExtraAuthorities);
      try
        for var Certificate in Extra do
          AddToStore(Store, Certificate);
      finally
        FreeCertificates(Extra);
      end;
    end;

    var Context := TContext.Create;
    Shared.Contexts := [Context];
    Context.SetUp(False, AOptions.Versions, Store);
    if not AOptions.Identity.IsEmpty then
      UseIdentity(Context.Ctx, AOptions.Identity, SClientIdentity);

    Context.Alpn := AlpnWire(AOptions.Alpn);
    { this one answers 0 when it is done }
    if (Length(Context.Alpn) > 0)
      and (OpenSsl.SSL_CTX_set_alpn_protos(Context.Ctx, @Context.Alpn[0], Length(Context.Alpn)) <> 0) then
      RaiseCall('SSL_CTX_set_alpn_protos');

    OpenSsl.SSL_CTX_set_verify(Context.Ctx, if Shared.AnyPeer then SSL_VERIFY_NONE else SSL_VERIFY_PEER, OnVerify);
    if AOptions.KeepTickets then
    begin
      OpenSsl.SSL_CTX_ctrl(Context.Ctx, SSL_CTRL_SET_SESS_CACHE_MODE, SSL_SESS_CACHE_CLIENT or SSL_SESS_CACHE_NO_INTERNAL, nil);
      OpenSsl.SSL_CTX_sess_set_new_cb(Context.Ctx, OnNewSession);
    end;
  finally
    if Store <> nil then
      OpenSsl.X509_STORE_free(Store);
    Defaults.Free;
  end;
end;

destructor TTlsClientSettings.Destroy;
begin
  if FShared <> nil then
    TShared(FShared).Release;
  inherited;
end;

function TTlsClientSettings.NewSession(const AHost: string): TTlsSession;
begin
  Result := NewSession(AHost, Default(TTlsTicket));
end;

function TTlsClientSettings.NewSession(const AHost: string; const ATicket: TTlsTicket): TTlsSession;
begin
  Result := TOpenSslSession.Create(TShared(FShared), AHost, ATicket);
end;

{$ENDREGION}

end.
