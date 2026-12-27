unit Net.SslSocket.Base;

interface

uses
  System.SysUtils,
  System.Classes,

  Net.SocketAPI,
  Net.Socket.Base,
  Net.Socket,

  System.IOUtils;

type
  /// <summary>SSL 이 적용된 연결 인터페이스.</summary>
  ISslConnection = interface(IConnection)
  ['{7B7B1DE2-8EDE-4F10-8193-2769D29C59FB}']
    /// <summary>SSL 활성화 여부를 돌려준다.</summary>
    function GetSsl: Boolean;

    /// <summary>
    ///   SSL 활성화 여부
    /// </summary>
    property Ssl: Boolean read GetSsl;
  end;

  /// <summary>
  ///   SSL Socket
  /// </summary>
  /// <remarks>
  ///   올바른 사용 순서:
  ///   <list type="number">
  ///     <item>
  ///       SetCertificate 또는 SetCertificateFile
  ///     </item>
  ///     <item>
  ///       SetPrivateKey 또는 SetPrivateKeyFile, 클라이언트는 이 단계가 필요 없음
  ///     </item>
  ///     <item>
  ///       Connect / Listen
  ///     </item>
  ///   </list>
  /// </remarks>
  ISslSocket = interface(ISocket)
  ['{A4765486-A0F1-4EFD-BC39-FA16AED21A6A}']
    /// <summary>SSL 활성화 여부를 돌려준다.</summary>
    function GetSsl: Boolean;

    /// <summary>
    ///   메모리에서 인증서 로드
    /// </summary>
    /// <param name="ACertBuf">
    ///   인증서 버퍼
    /// </param>
    /// <param name="ACertBufSize">
    ///   인증서 버퍼 크기
    /// </param>
    procedure SetCertificate(const ACertBuf: Pointer; const ACertBufSize: Integer); overload;

    /// <summary>
    ///   문자열에서 인증서 로드
    /// </summary>
    /// <param name="ACertStr">
    ///   인증서 문자열
    /// </param>
    procedure SetCertificate(const ACertStr: string); overload;

    /// <summary>
    ///   파일에서 인증서 로드
    /// </summary>
    /// <param name="ACertFile">
    ///   인증서 파일
    /// </param>
    procedure SetCertificateFile(const ACertFile: string);

    /// <summary>
    ///   메모리에서 개인 키 로드
    /// </summary>
    /// <param name="APKeyBuf">
    ///   개인 키 버퍼
    /// </param>
    /// <param name="APKeyBufSize">
    ///   개인 키 버퍼 크기
    /// </param>
    procedure SetPrivateKey(const APKeyBuf: Pointer; const APKeyBufSize: Integer); overload;

    /// <summary>
    ///   문자열에서 개인 키 로드
    /// </summary>
    /// <param name="APKeyStr">
    ///   개인 키 문자열
    /// </param>
    procedure SetPrivateKey(const APKeyStr: string); overload;

    /// <summary>
    ///   파일에서 개인 키 로드
    /// </summary>
    /// <param name="APKeyFile">
    ///   개인 키 파일
    /// </param>
    procedure SetPrivateKeyFile(const APKeyFile: string);

    /// <summary>
    ///   SSL 활성화 여부
    /// </summary>
    property Ssl: Boolean read GetSsl;
  end;

  /// <summary>SSL 리슨 소켓 기반 클래스. TListen 에 추가된 기능은 없다.</summary>
  TSslListenBase = class(TListen);

  /// <summary>SSL 연결 기반 클래스. SSL 여부는 만들 때 소유 소켓(TSslSocketBase)에서 받아 둔다.</summary>
  TSslConnectionBase = class(TConnection, ISslConnection)
  private
    FSsl: Boolean;
  protected
    function GetSsl: Boolean;
  public
    constructor Create(const AOwner: TSocketBase; const AClientSocket: TSocket;
      const AConnectType: TConnectType; const AConnectedCb: TConnectionCallback); override;

    /// <summary>SSL 활성화 여부(소유 소켓 기준).</summary>
    property Ssl: Boolean read GetSsl;
  end;

  /// <summary>SSL 소켓 기반 클래스. 인증서와 개인 키는 Connect/Listen 전에 설정한다.</summary>
  TSslSocketBase = class(TNetSocket, ISslSocket)
  private
    FSsl: Boolean;
  protected
    function GetSsl: Boolean;
  public
    constructor Create(const AIoThreads: Integer; const ASsl: Boolean); reintroduce; virtual;

    /// <summary>메모리 버퍼에서 인증서를 로드한다. 구현은 하위 클래스가 맡는다.</summary>
    procedure SetCertificate(const ACertBuf: Pointer; const ACertBufSize: Integer); overload; virtual; abstract;
    /// <summary>바이트 배열에서 인증서를 로드한다.</summary>
    procedure SetCertificate(const ACertBytes: TBytes); overload; virtual;
    /// <summary>문자열(PEM)에서 인증서를 로드한다. 문자열은 UTF-8 로 바이트화한다.</summary>
    procedure SetCertificate(const ACertStr: string); overload; virtual;
    /// <summary>파일에서 인증서를 읽어 로드한다.</summary>
    procedure SetCertificateFile(const ACertFile: string); virtual;

    /// <summary>메모리 버퍼에서 개인 키를 로드한다. 구현은 하위 클래스가 맡는다.</summary>
    procedure SetPrivateKey(const APKeyBuf: Pointer; const APKeyBufSize: Integer); overload; virtual; abstract;
    /// <summary>바이트 배열에서 개인 키를 로드한다.</summary>
    procedure SetPrivateKey(const APKeyBytes: TBytes); overload; virtual;
    /// <summary>문자열(PEM)에서 개인 키를 로드한다. 문자열은 UTF-8 로 바이트화한다.</summary>
    procedure SetPrivateKey(const APKeyStr: string); overload; virtual;
    /// <summary>파일에서 개인 키를 읽어 로드한다.</summary>
    procedure SetPrivateKeyFile(const APKeyFile: string); virtual;

    /// <summary>SSL 활성화 여부. 생성 시 ASsl 인자로 정해진다.</summary>
    property Ssl: Boolean read GetSsl;
  end;

implementation

{ TSslSocketBase }

constructor TSslSocketBase.Create(const AIoThreads: Integer;
  const ASsl: Boolean);
begin
  inherited Create(AIoThreads);

  FSsl := ASsl;
end;

function TSslSocketBase.GetSsl: Boolean;
begin
  Result := FSsl;
end;

procedure TSslSocketBase.SetCertificate(const ACertBytes: TBytes);
begin
  SetCertificate(Pointer(ACertBytes), Length(ACertBytes));
end;

procedure TSslSocketBase.SetCertificate(const ACertStr: string);
begin
  // PEM 은 ASCII 이므로 UTF-8 로 변환해도 무손실(ANSI 는 128 이상 바이트에서 손실 발생)
  SetCertificate(TEncoding.UTF8.GetBytes(ACertStr));
end;

procedure TSslSocketBase.SetCertificateFile(const ACertFile: string);
begin
  SetCertificate(TFile.ReadAllBytes(ACertFile));
end;

procedure TSslSocketBase.SetPrivateKey(const APKeyBytes: TBytes);
begin
  SetPrivateKey(Pointer(APKeyBytes), Length(APKeyBytes));
end;

procedure TSslSocketBase.SetPrivateKey(const APKeyStr: string);
begin
  // PEM 은 ASCII 이므로 UTF-8 로 변환해도 무손실(ANSI 는 128 이상 바이트에서 손실 발생)
  SetPrivateKey(TEncoding.UTF8.GetBytes(APKeyStr));
end;

procedure TSslSocketBase.SetPrivateKeyFile(const APKeyFile: string);
begin
  SetPrivateKey(TFile.ReadAllBytes(APKeyFile));
end;

{ TSslConnectionBase }

constructor TSslConnectionBase.Create(const AOwner: TSocketBase;
  const AClientSocket: TSocket; const AConnectType: TConnectType;
  const AConnectedCb: TConnectionCallback);
begin
  // 주의: 소켓에 묻지 않고 여기서 받아 둔다. 응답 등이 연결을 소켓보다 오래 쥐면 소멸자가 Ssl 을
  //   읽는 때에 소켓은 이미 풀려 있다. 파생 생성자가 예외를 내도 Destroy 가 이 값을 읽으므로 먼저 정한다.
  FSsl := (AOwner is TSslSocketBase) and TSslSocketBase(AOwner).Ssl;

  inherited Create(AOwner, AClientSocket, AConnectType, AConnectedCb);
end;

function TSslConnectionBase.GetSsl: Boolean;
begin
  Result := FSsl;
end;

end.
