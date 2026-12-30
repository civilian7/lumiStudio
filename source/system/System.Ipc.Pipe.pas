{******************************************************************************}
{                                                                              }
{       System.Ipc.Pipe — 이름 있는 파이프 IPC (운반 계층)                          }
{                                                                              }
{******************************************************************************}
unit System.Ipc.Pipe;

(*
  Windows 이름 있는 파이프로 같은 컴퓨터 안의 두 프로세스를 잇는다.

  주의: 이 유닛은 <b>운반</b>만 한다 — 실려 가는 것이 JSON 인지 오디오인지 모른다.
    파이프를 PIPE_TYPE_MESSAGE 로 만들므로 <b>메시지 경계는 OS 가 지켜 준다</b>.
    그래서 글과 바이너리를 같은 연결로 섞어 보낼 수 있다(경계를 줄바꿈 따위로
    다시 만들 필요가 없다).

  사용:
    var LServer := TIpcPipeServer.Create('myapp.control');
    LServer.OnMessage :=
      procedure(const AConnId: UInt64; const AData: TBytes)
      begin
        LServer.Send(AConnId, '{"ok":true}');
      end;
    LServer.Start;     // 실패하면 예외 — 이유가 드러난다
    ...
    LServer.Stop;

  리눅스에서는 파일 시스템의 소켓(AF_UNIX)이다. 같은 계약이고, 다른 점은 이렇다.
    - 이름의 자리: root 의 서버는 /run/lumi/, 다른 사용자의 서버는 $XDG_RUNTIME_DIR/lumi/(없으면
      /tmp/lumi-<uid>/). 클라이언트는 제 사용자의 자리를 먼저, 그다음 /run/lumi 를 본다. 그러므로 root 아닌
      사용자로 도는 서비스에 다른 사용자가 붙으려면 양쪽에 환경변수 LUMI_RUNTIME_DIR 로 같은 폴더를 주거나
      '/' 로 시작하는 전체 경로를 이름으로 쓴다. 남이 쓸 수 있는 폴더는 어느 쪽도 쓰지 않는다.
    - 이름은 대소문자를 가리고, 전체 경로는 107 바이트까지다.
    - SecuritySddl 은 소켓 파일의 모드가 된다: AU·WD 가 있으면 0666, SY·BA·OW 뿐이거나 비었으면 0600(서버의
      사용자와 root). 계정을 하나씩 적은 것, 거부 항목은 ENotImplemented 다. S: 의 무결성 레이블은 뜻이 없다.
    - 보내다가 시간이 다 되거나 멈추면, 메시지 일부가 이미 나갔을 때 그 연결을 끊는다.
    - 원격(\\host\pipe\…)은 없다.
*)

interface

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ELSE}
  UnixType,
{$ENDIF}
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>이름 있는 파이프의 로컬 접두어.</summary>
{$IFDEF MSWINDOWS}
  IPC_PIPE_PREFIX = '\\.\pipe\';
{$ELSE}
  /// <remarks>리눅스: root 로 도는 서비스의 이름이 있는 폴더. 다른 사용자의 이름은 제 폴더에 있다(<c>FullName</c>).</remarks>
  IPC_PIPE_PREFIX = '/run/lumi/';
{$ENDIF}

  /// <summary>파이프 인스턴스의 입·출력 버퍼 크기이자 한 번에 읽는 덩어리 크기(바이트).</summary>
  IPC_BUFFER_SIZE = 65536;

  /// <summary>한 메시지로 받아들이는 최대 크기(바이트). 넘으면 그 메시지를 버린다.</summary>
  IPC_DEFAULT_MAX_MESSAGE = 32 * 1024 * 1024;

  /// <summary>Send 가 완료를 기다리는 기본 상한(ms). 0 이면 무한 대기.</summary>
  IPC_DEFAULT_SEND_TIMEOUT_MS = 30000;

  /// <summary>Connect 가 서버를 기다리며 도는 간격(ms).</summary>
  IPC_CONNECT_SLICE_MS = 50;

  /// <summary>
  ///   기본 보안 서술자(SDDL). SYSTEM·Administrators 전체 권한 +
  ///   Authenticated Users 읽기·쓰기(단, 인스턴스 추가는 금지).
  /// </summary>
  /// <remarks>
  ///   주의: LocalSystem 으로 도는 서비스가 만든 파이프에 <b>일반 사용자 GUI 가 붙으려면</b>
  ///   이것이 필요하다. 프로세스 기본 DACL 로 만들면 만든 계정만 열 수 있어
  ///   「관리자로 띄우면 되고 아니면 안 되는」 물건이 된다.
  ///   주의: <c>GRGW</c> 를 쓰지 않고 <c>0x0012019b</c> 를 <b>손으로 적은 까닭</b>:
  ///   <c>FILE_APPEND_DATA</c>(0x0004)와 <c>FILE_CREATE_PIPE_INSTANCE</c> 는
  ///   <b>같은 비트</b>이고 그것이 <c>FILE_GENERIC_WRITE</c> 에 들어 있다. 그래서
  ///   <c>GW</c> 를 주면 <b>인증된 사용자 누구나 이 파이프에 인스턴스를 하나 더</b>
  ///   만들어 클라이언트를 가로챌 수 있다 — <c>FILE_FLAG_FIRST_PIPE_INSTANCE</c> 는
  ///   「먼저 차지하기」만 막고 「나중에 끼어들기」는 못 막는다.
  ///   0x0012019b = <c>FILE_GENERIC_READ</c>(0x00120089) or
  ///   <c>FILE_GENERIC_WRITE</c>(0x00120116) 에서 0x0004 만 뺀 값이다.
  ///   주의: <c>(A;;GA;;;OW)</c>(OWNER RIGHTS)가 <b>반드시 함께 있어야 한다</b>. 두 번째부터의
  ///   인스턴스는 <c>CreateNamedPipe</c> 가 <b>이미 있는 파이프의 DACL</b>로 접근 검사를
  ///   하는데, 서버가 SYSTEM·관리자가 아닌 <b>보통 계정</b>으로 돌면 자기도 AU 에 걸려
  ///   <b>자기 파이프에 인스턴스를 못 만든다</b>. 실측: 이 ACE 없이 두 번째 연결을 받으려는
  ///   순간 accept 루프가 <c>CreateNamedPipe</c> 오류 5 로 죽어 이후 접속이 전부 231
  ///   (ERROR_PIPE_BUSY)이 됐다. <c>CO</c>(CREATOR OWNER)는 상속 때만 치환되므로 소용없다
  ///   (역시 오류 5).
  ///   남는 구멍은 <b>같은 계정</b>의 다른 프로세스뿐이다 — 그 계정은 이미 서버 프로세스를
  ///   직접 만질 수 있으므로 새로 생기는 위험이 아니다.
  ///   실측 요약(비관리자 계정): AU 만으로는 인스턴스 추가 거부(5) · OW 가 있으면 서버
  ///   자신은 추가 가능 · 클라이언트 열기·왕복은 세 경우 모두 정상.
  /// </remarks>
  IPC_SDDL_AUTH_USERS = 'D:(A;;GA;;;SY)(A;;GA;;;BA)(A;;GA;;;OW)(A;;0x0012019b;;;AU)';

type
{$IFNDEF MSWINDOWS}
  DWORD = Cardinal;

{$ENDIF}
  /// <summary>파이프 서버 이름이 비었거나, 이미 시작했거나, 보안 서술자나 첫 파이프 인스턴스를 만들지 못했을 때 발생하는 예외.</summary>
  EIpcPipe = class(Exception);

  /// <summary>메시지가 도착했을 때 불린다. 주의: 워커 스레드에서 온다.</summary>
  TIpcMessageProc = reference to procedure(const AConnId: UInt64; const AData: TBytes);

  /// <summary>연결·끊김 통지. 주의: 워커 스레드에서 온다.</summary>
  TIpcConnectionProc = reference to procedure(const AConnId: UInt64);

  /// <summary>운반 계층이 삼킬 수 없는 오류를 알린다. 주의: 워커 스레드에서 온다.</summary>
  TIpcErrorProc = reference to procedure(const AContext: string; const AErrorCode: Cardinal;
    const AText: string);

  /// <summary>클라이언트 쪽 메시지 도착. 주의: 워커 스레드에서 온다.</summary>
  TIpcClientMessageProc = reference to procedure(const AData: TBytes);

  /// <summary>클라이언트 쪽 끊김 통지. 주의: 워커 스레드에서 온다.</summary>
  TIpcClientEventProc = reference to procedure;

  /// <summary>
  ///   서버가 들고 있는 연결 하나. 파이프 핸들과 그 핸들에 대한 입출력 잠금을 갖는다.
  /// </summary>
  /// <remarks>
  ///   주의: 내부용이다 — 이 유닛 밖에서 만들거나 해제하지 않는다. 공개 선언인 까닭은
  ///   서버의 사전(<c>TDictionary</c>) 원소 타입이라서일 뿐이다.
  ///   핸들을 닫는 것은 <b>읽기 스레드 하나뿐</b>이고(또는 읽기 스레드가 모두 끝난 뒤의
  ///   <c>Stop</c>), 다른 경로는 <see cref="RequestClose"/> 로 취소만 건다.
  /// </remarks>
  TIpcPipeConnection = class
  strict private
    FClosed: Boolean;
    FHandle: THandle;
    FId: UInt64;
    FIoLock: TCriticalSection;
  public
    constructor Create(const AId: UInt64; const AHandle: THandle);
    destructor  Destroy; override;

    /// <summary>핸들을 회수해 닫는다. 이미 닫혔으면 아무 일도 하지 않는다.</summary>
    procedure CloseIo;
    /// <summary>끊을 것을 요청한다 — 걸려 있는 읽기를 취소해 읽기 스레드를 깨운다.</summary>
    procedure RequestClose;

    /// <summary>끊기로 표시됐으면 True.</summary>
    property Closed: Boolean read FClosed;
    /// <summary>파이프 핸들. 닫힌 뒤에는 <c>INVALID_HANDLE_VALUE</c>.</summary>
    property Handle: THandle read FHandle;
    /// <summary>연결 식별자.</summary>
    property Id: UInt64 read FId;
    /// <summary>보내기와 닫기가 겹치지 않게 하는 잠금.</summary>
    property IoLock: TCriticalSection read FIoLock;
  end;

  /// <summary>
  ///   이름 있는 파이프 서버. <c>Start</c> 가 첫 인스턴스를 만들고 accept 스레드를 띄운다.
  ///   연결마다 읽기 스레드가 하나 붙고, 메시지는 <see cref="OnMessage"/> 로 올라온다.
  /// </summary>
  /// <remarks>
  ///   주의: 파이프는 <c>PIPE_REJECT_REMOTE_CLIENTS</c> 로 만든다 — <b>같은 컴퓨터 안에서만</b>
  ///   붙을 수 있다. 제어 채널을 네트워크로 여는 것은 이 계층의 일이 아니다.
  ///   주의: 콜백은 전부 <b>워커 스레드</b>에서 불린다 — VCL 을 직접 만지지 말고
  ///   <c>TThread.Queue</c> 로 넘긴다. 콜백 안에서 난 예외는 서버를 죽이지 않고
  ///   <see cref="OnError"/> 로만 알린다(파이프는 Authenticated Users 누구나 보낸다 —
  ///   한 요청이 깨졌다고 서버가 죽으면 안 된다).
  /// </remarks>
  TIpcPipeServer = class
  private
    FAcceptThread: TThread;
    FActive: Integer;
    FCleanupPending: Integer;
    FConnections: TDictionary<UInt64, TIpcPipeConnection>;
    FFirstPipe: THandle;
    FFullName: string;
    FLastError: string;
    FLock: TCriticalSection;
    FMaxMessageSize: Integer;
    FNextConnId: UInt64;
    FPipeName: string;
    FReaderCount: Integer;
    FReadersDone: THandle;
{$IFDEF MSWINDOWS}
    FSecAttrs: TSecurityAttributes;
    FSecAttrsPtr: PSecurityAttributes;
    FSecurityDescriptor: PSECURITY_DESCRIPTOR;
{$ELSE}
    FNameLock: THandle;
    FSocketMode: TMode;
{$ENDIF}
    FSecuritySddl: string;
    FSendTimeoutMs: Cardinal;
    FStopEvent: THandle;

    FOnConnection: TIpcConnectionProc;
    FOnDisconnect: TIpcConnectionProc;
    FOnError: TIpcErrorProc;
    FOnMessage: TIpcMessageProc;
{$IFDEF MSWINDOWS}
    function  CreatePipeInstance(const AFirstInstance: Boolean; out AError: DWORD): THandle;
{$ELSE}
    procedure CloseListener;
    function  OpenListener(out AError: DWORD): THandle;
{$ENDIF}
    function  GetActive: Boolean;
    // 주의: 이름을 GetLastError 로 지으면 Winapi.Windows.GetLastError 를 가려 이 클래스 안의
    //   모든 호출이 이 메서드로 붙는다. 그래서 Text 를 붙여 구분한다.
    function  GetLastErrorText: string;
    function  IsWorkerThread: Boolean;
    procedure ReaderEntered;
    procedure ReaderLeft;
    procedure ReleaseSecurity;
    procedure RemoveConnection(const AConnId: UInt64; const ANotify: Boolean);
    procedure ReportError(const AContext: string; const AErrorCode: DWORD; const AText: string = '');
    procedure SetLastErrorText(const AText: string);
    procedure SetupSecurity;
    // 주의: 워커 스레드가 부른다(TIpcAcceptThread·TIpcReaderThread). 그래서 strict 가 아니다.
    procedure AcceptThreadDied(const AError: Exception);
    procedure DoAcceptLoop;
    procedure DoReadLoop(const AConnection: TIpcPipeConnection);
  public
    /// <summary>파이프 이름을 정한다. 앞에 <c>\\.\pipe\</c> 를 붙이지 않은 이름을 준다.</summary>
    /// <param name="APipeName">파이프 이름. 빈 문자열이면 예외.</param>
    /// <exception cref="EIpcPipe">이름이 비었을 때</exception>
    constructor Create(const APipeName: string);
    destructor  Destroy; override;

    /// <summary>붙어 있는 모든 연결에 같은 바이트열을 보낸다.</summary>
    /// <param name="AData">보낼 바이트열</param>
    procedure Broadcast(const AData: TBytes); overload;
    /// <summary>붙어 있는 모든 연결에 같은 글을 UTF-8 로 보낸다.</summary>
    /// <param name="AText">보낼 글</param>
    procedure Broadcast(const AText: string); overload;
    /// <summary>지금 붙어 있는 연결 수.</summary>
    /// <returns>연결 수</returns>
    function  ConnectionCount: Integer;
    /// <summary>
    ///   한 연결을 끊는다. 걸려 있는 읽기를 취소해 그 연결의 읽기 스레드가 정리하게 한다.
    /// </summary>
    /// <param name="AConnId">끊을 연결의 식별자</param>
    procedure DisconnectClient(const AConnId: UInt64);
    /// <summary>한 연결에 바이트열 하나를 메시지로 보낸다.</summary>
    /// <param name="AConnId">받을 연결의 식별자</param>
    /// <param name="AData">보낼 바이트열. 비었으면 아무 일도 하지 않는다</param>
    /// <returns>전부 보냈으면 True</returns>
    function  Send(const AConnId: UInt64; const AData: TBytes): Boolean; overload;
    /// <summary>한 연결에 글 하나를 UTF-8 메시지로 보낸다.</summary>
    /// <param name="AConnId">받을 연결의 식별자</param>
    /// <param name="AText">보낼 글</param>
    /// <returns>전부 보냈으면 True</returns>
    function  Send(const AConnId: UInt64; const AText: string): Boolean; overload;
    /// <summary>
    ///   보안 서술자를 만들고 <b>첫 파이프 인스턴스를 이 스레드에서 만든 뒤</b>
    ///   accept 스레드를 띄운다.
    /// </summary>
    /// <exception cref="EIpcPipe">
    ///   이미 돌고 있을 때 · SDDL 파싱이 실패했을 때 ·
    ///   첫 인스턴스 생성이 실패했을 때(그 이름을 이미 누가 쓰고 있으면 여기서 걸린다)
    /// </exception>
    /// <remarks>
    ///   주의: 첫 인스턴스를 <b>여기서</b> 만드는 까닭: 실패를 호출자에게 돌려주기 위해서다.
    ///   accept 스레드 안에서 만들면 실패가 스레드와 함께 조용히 사라진다.
    ///   주의: <c>FILE_FLAG_FIRST_PIPE_INSTANCE</c> 를 준다 — 파이프 이름은 배타성을 주지
    ///   않으므로(<c>PIPE_UNLIMITED_INSTANCES</c>) 먼저 뜬 프로세스가 그 이름을 차지해
    ///   클라이언트를 가로챌 수 있다. 이 플래그가 그것을 <b>실패로 드러낸다</b>.
    /// </remarks>
    procedure Start;
    /// <summary>
    ///   accept 스레드를 세우고, 읽기 스레드가 모두 끝날 때까지 기다린 뒤 자원을 놓는다.
    /// </summary>
    /// <remarks>
    ///   주의: 읽기 스레드를 <b>무한히</b> 기다린다. 콜백에서 돌아오지 않으면 <c>Stop</c> 도
    ///   돌아오지 않는다 — 콜백을 짧게 유지하는 것이 계약이다.
    ///   주의: <b>콜백 안에서 불러도 교착하지 않는다.</b>
    ///   <see cref="OnMessage"/>(읽기 스레드)·<see cref="OnConnection"/>/
    ///   <see cref="OnDisconnect"/>/<see cref="OnError"/>(accept·읽기 스레드)에서 부르면
    ///   <b>정지 신호만 주고 곧바로 돌아온다</b> — 자기 자신을 기다리지 않는다.
    ///   제어 채널이 <c>{"method":"shutdown"}</c> 을 받아 스스로를 세우는 것이 이 유닛의
    ///   주 용도라 이 경로가 정상 경로다. 남은 정리(스레드 회수·핸들·보안 서술자)는
    ///   <b>바깥 스레드의 다음 <c>Stop</c> 이나 <c>Destroy</c></b> 가 맡는다.
    ///   즉 콜백에서 <c>Stop</c> 을 부른 뒤에도 <b>객체를 반드시 해제</b>해야 한다.
    /// </remarks>
    procedure Stop;

{$IFNDEF MSWINDOWS}
    /// <summary>강제로 끝난 서버들이 이름의 폴더에 남긴 소켓과 잠금 파일 중 이름이 <c>ANameStart</c> 로 시작하는 것을 지운다.
    /// 돌고 있는 서버의 것은 그대로 둔다. 프로세스마다 이름이 다른 서버들을 띄우는 쪽이 부른다.</summary>
    class procedure RemoveLeftovers(const ANameStart: string);

{$ENDIF}
    /// <summary>돌고 있으면 True.</summary>
    property Active: Boolean read GetActive;
    /// <summary><c>\\.\pipe\</c> 를 붙인 전체 이름.</summary>
    property FullName: string read FFullName;
    /// <summary>마지막으로 실패한 까닭. 성공하면 빈 문자열이 된다.</summary>
    /// <remarks>
    ///   주의: 워커 스레드가 쓰고 아무 스레드나 읽으므로 읽기·쓰기를 모두 잠금 아래에서 한다.
    ///   잠그지 않으면 <c>string</c> 대입(옛 값 해제 + 새 참조)이 겹쳐 <b>해제된 문자열을
    ///   읽는다</b>.
    /// </remarks>
    property LastError: string read GetLastErrorText;
    /// <summary>한 메시지로 받아들이는 최대 크기(바이트). 넘는 메시지는 버리고 연결은 유지한다.</summary>
    /// <remarks>
    ///   주의: <c>Start</c> <b>이전에만</b> 뜻이 있다. 도는 중에 바꾸면 이미 읽고 있는 메시지에는
    ///   반영되지 않고 언제부터 적용될지도 정해지지 않는다 — 읽기 스레드마다 시점이 다르다.
    /// </remarks>
    property MaxMessageSize: Integer read FMaxMessageSize write FMaxMessageSize;
    /// <summary>생성자에 준 파이프 이름.</summary>
    property PipeName: string read FPipeName;
    /// <summary>
    ///   파이프에 걸 보안 서술자를 SDDL 로 지정한다. 기본값 <c>IPC_SDDL_AUTH_USERS</c>,
    ///   빈 문자열이면 프로세스 기본 DACL 로 만든다. <c>Start</c> 이전에만 뜻이 있다.
    /// </summary>
    property SecuritySddl: string read FSecuritySddl write FSecuritySddl;
    /// <summary>
    ///   Send 가 완료를 기다리는 상한(ms). 0 이면 무한 대기.
    ///   주의: 기본값이 무한이 아닌 까닭: 상대가 읽지 않아 파이프 버퍼가 차면 호출 스레드가
    ///   영구히 잡힌다.
    /// </summary>
    property SendTimeoutMs: Cardinal read FSendTimeoutMs write FSendTimeoutMs;

    /// <summary>새 연결이 붙었을 때.</summary>
    property OnConnection: TIpcConnectionProc read FOnConnection write FOnConnection;
    /// <summary>연결이 끊겼을 때.</summary>
    property OnDisconnect: TIpcConnectionProc read FOnDisconnect write FOnDisconnect;
    /// <summary>운반 계층이 삼킬 수 없는 오류를 만났을 때.</summary>
    property OnError: TIpcErrorProc read FOnError write FOnError;
    /// <summary>메시지가 도착했을 때.</summary>
    property OnMessage: TIpcMessageProc read FOnMessage write FOnMessage;
  end;

  /// <summary>
  ///   이름 있는 파이프 클라이언트. <c>Connect</c> 가 성공하면 읽기 스레드가 붙어
  ///   <see cref="OnMessage"/> 로 메시지를 올린다.
  /// </summary>
  TIpcPipeClient = class
  private
{$IFNDEF MSWINDOWS}
    FConnectError: Integer;
{$ENDIF}
    FErrorLock: TCriticalSection;
    FFullName: string;
    FHandle: THandle;
    FIoLock: TCriticalSection;
    FLastError: string;
    FMaxMessageSize: Integer;
    FPipeName: string;
    FReadThread: TThread;
    FSendTimeoutMs: Cardinal;
    FStopEvent: THandle;

    FOnDisconnect: TIpcClientEventProc;
    FOnError: TIpcErrorProc;
    FOnMessage: TIpcClientMessageProc;
    function  GetConnected: Boolean;
    // 주의: 이름을 GetLastError 로 지으면 Winapi.Windows.GetLastError 를 가린다.
    function  GetLastErrorText: string;
    procedure ReportError(const AContext: string; const AErrorCode: DWORD; const AText: string = '');
    procedure SetLastErrorText(const AText: string);
    // 주의: 워커 스레드(TIpcClientReadThread)가 부른다. 그래서 strict 가 아니다.
    procedure DoReadLoop;
  public
    /// <summary>
    ///   붙을 파이프 이름을 정한다. <c>\\</c> 로 시작하면 전체 경로로 보고 그대로 쓴다
    ///   (원격 <c>\\host\pipe\name</c> 를 그렇게 준다).
    /// </summary>
    /// <param name="APipeName">파이프 이름 또는 전체 경로</param>
    constructor Create(const APipeName: string);
    destructor  Destroy; override;

    /// <summary>서버에 붙는다. 인스턴스가 아직 없으면 예산 안에서 다시 시도한다.</summary>
    /// <param name="ATimeoutMs">기다릴 상한(ms). 0 이면 한 번만 시도한다</param>
    /// <returns>붙었으면 True. 실패하면 <see cref="LastError"/> 에 까닭이 남는다</returns>
    function  Connect(const ATimeoutMs: Cardinal = 5000): Boolean;
    /// <summary>연결을 끊고 읽기 스레드를 정리한다.</summary>
    /// <remarks>
    ///   주의: <see cref="OnDisconnect"/> 안에서 불러도 교착하지 않는다 — 자기 자신을
    ///   기다리지 않고 정리를 <c>Destroy</c> 나 다음 <c>Connect</c> 에 넘긴다.
    /// </remarks>
    procedure Disconnect;
    /// <summary>붙은 파이프의 서버가 이 프로세스와 같은 사용자의 것인가.</summary>
    /// <remarks>
    ///   파이프 이름은 먼저 만든 쪽이 차지한다 — 다 아는 이름으로 내보내는 것(로그 릴레이)은 받는 쪽이 제
    ///   사용자의 프로그램인지 보고 보낸다.
    /// </remarks>
    function ServerIsSameUser: Boolean;
    /// <summary>바이트열 하나를 메시지로 보낸다.</summary>
    /// <param name="AData">보낼 바이트열. 비었으면 아무 일도 하지 않는다</param>
    /// <returns>전부 보냈으면 True</returns>
    function  Send(const AData: TBytes): Boolean; overload;
    /// <summary>글 하나를 UTF-8 메시지로 보낸다.</summary>
    /// <param name="AText">보낼 글</param>
    /// <returns>전부 보냈으면 True</returns>
    function  Send(const AText: string): Boolean; overload;

    /// <summary>붙어 있으면 True.</summary>
    property Connected: Boolean read GetConnected;
    /// <summary><c>\\.\pipe\</c> 를 붙인 전체 이름.</summary>
    property FullName: string read FFullName;
    /// <summary>마지막으로 실패한 까닭. 성공하면 빈 문자열이 된다.</summary>
    /// <remarks>주의: 읽기 스레드가 쓰므로 읽기·쓰기를 모두 잠금 아래에서 한다.</remarks>
    property LastError: string read GetLastErrorText;
{$IFNDEF MSWINDOWS}
    /// <summary>마지막 <c>Connect</c> 가 붙지 못한 까닭(errno). <c>ENOENT</c>·<c>ECONNREFUSED</c>: 서버가 없다,
    /// <c>EACCES</c>: 들어갈 권한이 없다, <c>EPERM</c>: 이름의 폴더를 믿을 수 없다(우리도 root 도 아닌 사용자의 것). 붙었으면 0.</summary>
    property ConnectError: Integer read FConnectError;
{$ENDIF}
    /// <summary>한 메시지로 받아들이는 최대 크기(바이트).</summary>
    /// <remarks>주의: <c>Connect</c> 이전에만 뜻이 있다 — 도는 중에 바꾸면 적용 시점이 정해지지 않는다.</remarks>
    property MaxMessageSize: Integer read FMaxMessageSize write FMaxMessageSize;
    /// <summary>생성자에 준 파이프 이름.</summary>
    property PipeName: string read FPipeName;
    /// <summary>Send 가 완료를 기다리는 상한(ms). 0 이면 무한 대기.</summary>
    property SendTimeoutMs: Cardinal read FSendTimeoutMs write FSendTimeoutMs;

    /// <summary>연결이 끊겼을 때.</summary>
    property OnDisconnect: TIpcClientEventProc read FOnDisconnect write FOnDisconnect;
    /// <summary>운반 계층이 삼킬 수 없는 오류를 만났을 때.</summary>
    property OnError: TIpcErrorProc read FOnError write FOnError;
    /// <summary>메시지가 도착했을 때.</summary>
    property OnMessage: TIpcClientMessageProc read FOnMessage write FOnMessage;
  end;

/// <summary>글을 UTF-8 바이트열로 바꾼다(BOM 없음).</summary>
/// <param name="AText">바꿀 글</param>
/// <returns>UTF-8 바이트열</returns>
function IpcTextToBytes(const AText: string): TBytes;

/// <summary>UTF-8 바이트열을 글로 바꾼다.</summary>
/// <param name="AData">바꿀 바이트열</param>
/// <returns>글</returns>
/// <remarks>
///   주의: 깨진 바이트가 섞여 있어도 예외를 내지 않는다 — 바깥에서 온 것이라 <b>깨진 것이
///   정상 경로</b>다. <c>TEncoding.UTF8</c> 은 <c>MB_ERR_INVALID_CHARS</c> 로 만들어져
///   잘못된 시퀀스 하나에 버퍼 전체를 버리므로 쓰지 않는다.
/// </remarks>
function IpcBytesToText(const AData: TBytes): string;

implementation

{$IFNDEF MSWINDOWS}
{$REGION 'uses'}
uses
  BaseUnix,
  Syscall,
  System.SysConst,
  System.Internal.LinuxIo;
{$ENDREGION}

{$ENDIF}
const
  // 로컬 전용 파이프로 못 박는다 — Winapi.Windows 에 선언이 없어 여기서 적는다.
  PIPE_REJECT_REMOTE_CLIENTS = $00000008;

  SDDL_REVISION_1 = 1;

  // 대기 결과. 3·4 는 메시지 조각 이어 붙이기(아래 참조) 때문에 있는 것이라,
  // 「완료/중지/오류」 셋만 있는 흔한 형태보다 둘이 많다.
  IPC_WAIT_OK     = 0;
  IPC_WAIT_STOP   = 1;
  IPC_WAIT_ERROR  = 2;
  IPC_WAIT_MORE   = 3;   // ERROR_MORE_DATA — 이 메시지가 아직 안 끝났다
  IPC_WAIT_TOOBIG = 4;   // 상한을 넘겨 버렸다(연결은 살아 있다)

  // accept 가 이어서 실패할 때 되돌아가기 전에 쉬는 간격(ms)과 연속 실패 상한.
  // 주의: 지연이 없으면 CPU 를 태우며 OnError 를 초당 수천 번 부른다.
  IPC_ACCEPT_RETRY_MS   = 50;
  IPC_ACCEPT_MAX_FAILS  = 100;

threadvar
  // 주의: 이 스레드가 어느 서버의 워커(accept·reader)인지 표시한다. Stop 이 자기 자신을
  //   기다리는 것을 막는 데만 쓴다(C-2). 워커 진입에서 세우고 나갈 때 지운다.
  GIpcWorkerServer: Pointer;

type
  TIpcAcceptThread = class(TThread)
  strict private
    FServer: TIpcPipeServer;
  protected
    procedure Execute; override;
  public
    constructor Create(const AServer: TIpcPipeServer);
  end;

  TIpcReaderThread = class(TThread)
  strict private
    FConnection: TIpcPipeConnection;
    FServer: TIpcPipeServer;
  protected
    procedure Execute; override;
  public
    constructor Create(const AServer: TIpcPipeServer; const AConnection: TIpcPipeConnection);
  end;

  TIpcClientReadThread = class(TThread)
  strict private
    FClient: TIpcPipeClient;
  protected
    procedure Execute; override;
  public
    constructor Create(const AClient: TIpcPipeClient);
  end;

{$IFDEF MSWINDOWS}
// 주의: RTL 의 ReadFile/WriteFile 은 lpNumberOfBytes… 가 var 라 nil 을 넘길 수 없다.
//   그런데 overlapped 핸들에서 그 인자는 <b>쓰면 안 되는</b> 자리다(MSDN 이 NULL 을
//   요구한다) — 값이 언제 채워질지 정해져 있지 않다. 그 값을 믿으면 0으로 채워진
//   바이트열이 올라온다. 그래서 포인터 형으로
//   다시 선언해 nil 을 넘기고, 바이트 수는 GetOverlappedResult 로만 받는다.
function _ReadFileNoCount(hFile: THandle; var Buffer; nNumberOfBytesToRead: DWORD;
  lpNumberOfBytesRead: PDWORD; lpOverlapped: POverlapped): BOOL; stdcall;
  external kernel32 name 'ReadFile';

function _WriteFileNoCount(hFile: THandle; const Buffer; nNumberOfBytesToWrite: DWORD;
  lpNumberOfBytesWritten: PDWORD; lpOverlapped: POverlapped): BOOL; stdcall;
  external kernel32 name 'WriteFile';

// 주의: RTL 어디에도 SDDL 문자열 변환 함수가 선언돼 있지 않다(Winapi.AclAPI 는 SetEntriesInAcl
//   계열만, Winapi.Windows 는 InitializeSecurityDescriptor 같은 저수준만).
//   그래서 여기서 지역 선언한다. 만들어진 서술자는 LocalAlloc 계열이라 LocalFree 로 지운다.
function ConvertStringSecurityDescriptorToSecurityDescriptorW(AStringSD: LPCWSTR; ASDRevision: DWORD;
  var ASD: PSECURITY_DESCRIPTOR; ASDSize: PULONG): BOOL; stdcall;
  external 'advapi32.dll' name 'ConvertStringSecurityDescriptorToSecurityDescriptorW';
{$ENDIF}

function IpcTextToBytes(const AText: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(AText);
end;

function IpcBytesToText(const AData: TBytes): string;
begin
  if (Length(AData) = 0) then
  begin
    Exit('');
  end;

  Result := UTF8ArrayToString(AData);
end;

{$IFDEF MSWINDOWS}
// 0 은 "무한" 을 뜻한다 — Win32 의 대기 값으로 옮긴다.
function _WaitValue(const ATimeoutMs: Cardinal): DWORD;
begin
  if (ATimeoutMs = 0) then
  begin
    Result := INFINITE;
  end
  else
  begin
    Result := ATimeoutMs;
  end;
end;

// 두 스레드가 같은 핸들을 동시에 닫는 것을 막는다 — 이긴 쪽만 유효한 값을 받는다.
// 주의: Pointer 오버로드를 쓴다. Int64 로 바꾸면 Win32 에서 4바이트 옆까지 덮는다.
function _ClaimHandle(var AHandle: THandle): THandle;
begin
  Result := THandle(TInterlocked.Exchange(PPointer(@AHandle)^, Pointer(INVALID_HANDLE_VALUE)));
end;

// 진행 중인 overlapped I/O 를 취소하고 <b>끝날 때까지 기다린다</b>.
// 주의: 기다리지 않고 돌아가면 호출자가 finally 에서 CloseHandle(hEvent) 를 부르는 순간
//   커널이 아직 물고 있는 OVERLAPPED·이벤트에 쓴다 — 힙 손상이다.
procedure _CancelAndDrain(const AHandle: THandle; var AOverlapped: TOverlapped; out ATransferred: DWORD);
begin
  ATransferred := 0;

  // 실패는 정상이다 — 이미 완료됐거나 핸들이 닫힌 경우.
  CancelIoEx(AHandle, @AOverlapped);
  GetOverlappedResult(AHandle, AOverlapped, ATransferred, True);
end;

// 완료된 overlapped 의 바이트 수를 받는다. ERROR_MORE_DATA 는 오류가 아니라
// "이 메시지가 아직 안 끝났다" 는 뜻이고, 그때도 ATransferred 는 유효하다.
function _HarvestResult(const AHandle: THandle; var AOverlapped: TOverlapped; out ATransferred: DWORD): Integer;
begin
  ATransferred := 0;
  if GetOverlappedResult(AHandle, AOverlapped, ATransferred, False) then
  begin
    Exit(IPC_WAIT_OK);
  end;

  if (GetLastError = ERROR_MORE_DATA) then
  begin
    Exit(IPC_WAIT_MORE);
  end;

  Result := IPC_WAIT_ERROR;
end;

// 완료 이벤트와 정지 이벤트를 함께 기다린다.
function _OverlappedWait(const AHandle, AStopEvent: THandle; var AOverlapped: TOverlapped;
  out ATransferred: DWORD; const ATimeoutMs: DWORD = INFINITE): Integer;
var
  LHandles: array[0..1] of THandle;
  LRes: DWORD;
begin
  ATransferred := 0;
  LHandles[0] := AOverlapped.hEvent;
  LHandles[1] := AStopEvent;
  LRes := WaitForMultipleObjects(2, @LHandles[0], False, ATimeoutMs);
  case LRes of
    WAIT_OBJECT_0:
      begin
        Result := _HarvestResult(AHandle, AOverlapped, ATransferred);
      end;
    WAIT_OBJECT_0 + 1:
      begin
        _CancelAndDrain(AHandle, AOverlapped, ATransferred);
        Result := IPC_WAIT_STOP;
      end;
  else
    // 주의: 타임아웃과 대기 실패에서도 반드시 취소·회수한다.
    _CancelAndDrain(AHandle, AOverlapped, ATransferred);
    Result := IPC_WAIT_ERROR;
  end;
end;

// 덩어리 하나를 읽는다. 반환 IPC_WAIT_MORE 는 같은 메시지가 이어진다는 뜻.
function _ReadChunk(const AHandle, AStopEvent: THandle; var AOverlapped: TOverlapped;
  var ABuffer: TBytes; out ARead: DWORD): Integer;
var
  LErr: DWORD;
begin
  ARead := 0;
  ResetEvent(AOverlapped.hEvent);
  AOverlapped.Offset := 0;
  AOverlapped.OffsetHigh := 0;

  if _ReadFileNoCount(AHandle, ABuffer[0], Length(ABuffer), nil, @AOverlapped) then
  begin
    Exit(_HarvestResult(AHandle, AOverlapped, ARead));
  end;

  LErr := GetLastError;
  if (LErr = ERROR_IO_PENDING) then
  begin
    Exit(_OverlappedWait(AHandle, AStopEvent, AOverlapped, ARead));
  end;

  // 버퍼보다 큰 메시지는 여기로도 온다(동기 완료 + ERROR_MORE_DATA).
  if (LErr = ERROR_MORE_DATA) then
  begin
    Exit(_HarvestResult(AHandle, AOverlapped, ARead));
  end;

  Result := IPC_WAIT_ERROR;
end;

// 메시지 하나를 통째로 모은다.
// 주의: <b>고정 버퍼로 한 번만 읽으면 안 되는 자리다.</b> 버퍼보다 큰 메시지는
//   ERROR_MORE_DATA 로 나뉘어 오는데, 그것을 <b>오류로 보고 읽기 루프를 나가면
//   연결이 통째로 죽는다</b> — 잘리는 것이 아니라 끊긴다.
//   여기서는 끝날 때까지 이어 붙이고, 상한을
//   넘긴 메시지는 <b>끝까지 읽어 버린 뒤</b> 연결은 살려 둔다(중간에 그만두면 남은
//   덩어리가 다음 메시지로 읽혀 경계를 잃는다).
function _ReadMessage(const AHandle, AStopEvent: THandle; var AOverlapped: TOverlapped;
  var ABuffer: TBytes; const AMaxSize: Integer; out AData: TBytes): Integer;
var
  LCapacity: Integer;
  LNeed: Integer;
  LOverflow: Boolean;
  LRead: DWORD;
  LRes: Integer;
  LTotal: Integer;
begin
  SetLength(AData, 0);
  LTotal := 0;
  LOverflow := False;

  repeat
    LRes := _ReadChunk(AHandle, AStopEvent, AOverlapped, ABuffer, LRead);
    if (LRes <> IPC_WAIT_OK) and (LRes <> IPC_WAIT_MORE) then
    begin
      SetLength(AData, 0);
      Exit(LRes);
    end;

    if (LRead = 0) and (LTotal = 0) and (LRes = IPC_WAIT_OK) then
    begin
      // 0바이트 완료는 상대가 끊었다는 뜻이다.
      Exit(IPC_WAIT_ERROR);
    end;

    if (LRead > 0) and not LOverflow then
    begin
      LNeed := LTotal + Integer(LRead);
      if (LNeed > AMaxSize) then
      begin
        LOverflow := True;
        SetLength(AData, 0);
        LTotal := 0;
      end
      else
      begin
        LCapacity := Length(AData);
        if (LNeed > LCapacity) then
        begin
          if (LCapacity = 0) then
          begin
            LCapacity := Length(ABuffer);
          end;

          // 주의: 배증이 상한을 넘기지 않게 자른다 — 안 자르면 32MB 메시지에 64MB 를 잡는다.
          //   LNeed <= AMaxSize 는 위에서 이미 보장되므로 여기서 멈춘다.
          while (LCapacity < LNeed) do
          begin
            // 주의: 곱하기 전에 본다 — 상한이 1GB 를 넘으면 배증한 Integer 가 음수·0 으로 감겨 루프가 끝나지 않는다.
            if (LCapacity > AMaxSize div 2) then
            begin
              LCapacity := AMaxSize;
            end
            else
            begin
              LCapacity := LCapacity * 2;
            end;
          end;

          SetLength(AData, LCapacity);
        end;

        Move(ABuffer[0], AData[LTotal], LRead);
        LTotal := LNeed;
      end;
    end;
  until (LRes = IPC_WAIT_OK);

  if LOverflow then
  begin
    SetLength(AData, 0);
    Exit(IPC_WAIT_TOOBIG);
  end;

  SetLength(AData, LTotal);
  Result := IPC_WAIT_OK;
end;

// 주의: 실패에 <b>사유</b>를 돌려준다. False 만 돌려주면 호출자가 LastError 에 남아
//   있던 <b>무관한 옛 오류</b>를 원인으로 읽는다.
function _WriteMessage(const AHandle, AStopEvent: THandle; const AData: TBytes;
  const ATimeoutMs: Cardinal; out AError: DWORD; out AText: string): Boolean;
var
  LErr: DWORD;
  LOverlapped: TOverlapped;
  LRes: Integer;
  LWritten: DWORD;
begin
  Result := False;
  AError := 0;
  AText := '';
  LWritten := 0;

  if (Length(AData) = 0) then
  begin
    AText := '보낼 바이트열이 비었습니다.';
    Exit;
  end;

  if (AHandle = INVALID_HANDLE_VALUE) then
  begin
    AText := '파이프 핸들이 이미 닫혔습니다.';
    Exit;
  end;

  FillChar(LOverlapped, SizeOf(LOverlapped), 0);
  LOverlapped.hEvent := CreateEvent(nil, True, False, nil);
  if (LOverlapped.hEvent = 0) then
  begin
    AError := GetLastError;
    AText := '보내기 완료 이벤트를 만들지 못했습니다.';
    Exit;
  end;

  try
    if _WriteFileNoCount(AHandle, AData[0], Length(AData), nil, @LOverlapped) then
    begin
      Result := (_HarvestResult(AHandle, LOverlapped, LWritten) = IPC_WAIT_OK) and
        (LWritten = DWORD(Length(AData)));
      if not Result then
      begin
        AError := GetLastError;
        AText := Format('보내기 결과 회수 실패(%d/%d바이트)', [LWritten, Length(AData)]);
      end;

      Exit;
    end;

    LErr := GetLastError;
    if (LErr <> ERROR_IO_PENDING) then
    begin
      AError := LErr;
      AText := '보내기를 시작하지 못했습니다.';
      Exit;
    end;

    LRes := _OverlappedWait(AHandle, AStopEvent, LOverlapped, LWritten, _WaitValue(ATimeoutMs));
    Result := (LRes = IPC_WAIT_OK) and (LWritten = DWORD(Length(AData)));
    if Result then
    begin
      Exit;
    end;

    case LRes of
      IPC_WAIT_STOP:
        begin
          AText := '정지 신호로 보내기가 취소되었습니다.';
        end;
      IPC_WAIT_OK:
        begin
          AText := Format('일부만 보냈습니다(%d/%d바이트).', [LWritten, Length(AData)]);
        end;
    else
      AError := GetLastError;
      AText := Format('보내기가 실패했거나 시간이 초과되었습니다(상한 %dms).', [ATimeoutMs]);
    end;
  finally
    CloseHandle(LOverlapped.hEvent);
  end;
end;

// 서술자 생성 실패를 조용히 nil 로 떨어뜨리지 않는다 — 「기본 DACL 로 열렸는데 성공한
// 척」이 가장 나쁘다(가끔 되고 가끔 안 되는 물건이 된다).
function _CreateSecurityDescriptor(const ASddl: string): PSECURITY_DESCRIPTOR;
var
  LErr: DWORD;
begin
  Result := nil;
  if not ConvertStringSecurityDescriptorToSecurityDescriptorW(PWideChar(WideString(ASddl)),
    SDDL_REVISION_1, Result, nil) then
  begin
    // 주의: GetLastError 를 두 번 부르지 않는다 — 그 사이 SysErrorMessage 가 FormatMessage 로
    //   LastError 를 바꿔 번호와 글이 서로 다른 오류를 가리킨다.
    LErr := GetLastError;
    raise EIpcPipe.CreateFmt('파이프 보안 서술자 생성 실패(SDDL=%s, 오류 %d: %s)',
      [ASddl, LErr, SysErrorMessage(LErr)]);
  end;
end;
{$ELSE}
{$I System.Ipc.Pipe.Linux.inc}
{$ENDIF}

{$REGION 'TIpcAcceptThread'}

constructor TIpcAcceptThread.Create(const AServer: TIpcPipeServer);
begin
  inherited Create(True);

  FServer := AServer;
  FreeOnTerminate := False;
end;

procedure TIpcAcceptThread.Execute;
begin
  // 주의: 최상위 try..except 가 없으면 accept 스레드가 <b>조용히 죽고</b> Active 는 True 인 채
  //   아무도 받지 않는다 — Stop 도 안 걸려 겉보기 멀쩡하다(「죽었는데 초록불」).
  try
    FServer.DoAcceptLoop;
  except
    on E: Exception do
    begin
      FServer.AcceptThreadDied(E);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TIpcReaderThread'}

constructor TIpcReaderThread.Create(const AServer: TIpcPipeServer;
  const AConnection: TIpcPipeConnection);
begin
  inherited Create(True);

  FServer := AServer;
  FConnection := AConnection;
  // 주의: 스스로 없어진다. 원본은 FreeOnTerminate=False 인 채 사전에서 Remove 만 해서
  //   정상 종료한 연결마다 TThread 가 남았다. 여기서는 대신 서버가 「도는 읽기 스레드
  //   수」를 세고 Stop 이 그것이 0이 되기를 기다린다.
  FreeOnTerminate := True;
end;

procedure TIpcReaderThread.Execute;
begin
  // 주의: DoReadLoop 의 finally 가 연결 정리와 ReaderLeft 를 보장하지만, 그 뒤로 새어 나간
  //   예외는 스레드를 죽이며 아무 흔적도 남기지 않는다. 여기서 붙잡아 알린다.
  try
    FServer.DoReadLoop(FConnection);
  except
    on E: Exception do
    begin
      FServer.ReportError('ReaderThread', 0, Format('%s: %s', [E.ClassName, E.Message]));
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TIpcClientReadThread'}

constructor TIpcClientReadThread.Create(const AClient: TIpcPipeClient);
begin
  inherited Create(True);

  FClient := AClient;
  FreeOnTerminate := False;
end;

procedure TIpcClientReadThread.Execute;
begin
  try
    FClient.DoReadLoop;
  except
    on E: Exception do
    begin
      FClient.ReportError('ReadThread', 0, Format('%s: %s', [E.ClassName, E.Message]));
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TIpcPipeConnection'}

constructor TIpcPipeConnection.Create(const AId: UInt64; const AHandle: THandle);
begin
  inherited Create;

  FId := AId;
  FHandle := AHandle;
  FIoLock := TCriticalSection.Create;
end;

destructor TIpcPipeConnection.Destroy;
begin
  CloseIo;
  FreeAndNil(FIoLock);

  inherited;
end;

procedure TIpcPipeConnection.CloseIo;
var
  LHandle: THandle;
begin
  FClosed := True;
  FIoLock.Enter;
  try
    LHandle := _ClaimHandle(FHandle);
    if (LHandle <> INVALID_HANDLE_VALUE) then
    begin
      DisconnectNamedPipe(LHandle);
      CloseHandle(LHandle);
    end;
  finally
    FIoLock.Leave;
  end;
end;

procedure TIpcPipeConnection.RequestClose;
begin
  FClosed := True;

  // 주의: 핸들을 여기서 닫지 않는다. 걸려 있는 읽기를 취소해 읽기 스레드를 깨우면
  //   그쪽이 자기 I/O 를 회수한 뒤 닫는다. 남이 닫으면 커널이 아직 물고 있는
  //   OVERLAPPED 가 남는다.
  if (FHandle <> INVALID_HANDLE_VALUE) then
  begin
    CancelIoEx(FHandle, nil);
  end;
end;

{$ENDREGION}

{$REGION 'TIpcPipeServer'}

constructor TIpcPipeServer.Create(const APipeName: string);
begin
  inherited Create;

  if (APipeName = '') then
  begin
    raise EIpcPipe.Create('파이프 이름이 필요합니다.');
  end;

  FPipeName := APipeName;
{$IFDEF MSWINDOWS}
  FFullName := IPC_PIPE_PREFIX + APipeName;
{$ELSE}
  CheckName(APipeName);
  FFullName := if IsFullName(APipeName) then APipeName else OwnFolder + APipeName;
{$ENDIF}
  FLock := TCriticalSection.Create;
  FConnections := TDictionary<UInt64, TIpcPipeConnection>.Create;
  FFirstPipe := INVALID_HANDLE_VALUE;
  FMaxMessageSize := IPC_DEFAULT_MAX_MESSAGE;
  FNextConnId := 1;
  FSecuritySddl := IPC_SDDL_AUTH_USERS;
  FSendTimeoutMs := IPC_DEFAULT_SEND_TIMEOUT_MS;
  FStopEvent := CreateEvent(nil, True, False, nil);
  FReadersDone := CreateEvent(nil, True, True, nil);
end;

destructor TIpcPipeServer.Destroy;
begin
  Stop;
  if (FStopEvent <> 0) then
  begin
    CloseHandle(FStopEvent);
  end;

  if (FReadersDone <> 0) then
  begin
    CloseHandle(FReadersDone);
  end;

  FreeAndNil(FConnections);
  FreeAndNil(FLock);

  inherited;
end;

procedure TIpcPipeServer.AcceptThreadDied(const AError: Exception);
begin
  // 주의: accept 스레드가 죽었는데 Active 가 True 로 남으면 「아무도 받지 않는 서버」가
  //   겉보기 멀쩡해진다. 사실을 반영하고 알린다. 자원 정리는 Stop/Destroy 가 맡는다
  //   (FCleanupPending 이 서 있으므로 Stop 이 조기 반환하지 않는다).
  AtomicExchange(FActive, 0);
  SetEvent(FStopEvent);
  ReportError('AcceptThread', 0, Format('%s: %s', [AError.ClassName, AError.Message]));
end;

procedure TIpcPipeServer.Broadcast(const AData: TBytes);
var
  LIds: TArray<UInt64>;
begin
  FLock.Enter;
  try
    LIds := FConnections.Keys.ToArray;
  finally
    FLock.Leave;
  end;

  for var LId in LIds do
  begin
    Send(LId, AData);
  end;
end;

procedure TIpcPipeServer.Broadcast(const AText: string);
begin
  Broadcast(IpcTextToBytes(AText));
end;

function TIpcPipeServer.ConnectionCount: Integer;
begin
  FLock.Enter;
  try
    Result := FConnections.Count;
  finally
    FLock.Leave;
  end;
end;

{$IFDEF MSWINDOWS}
function TIpcPipeServer.CreatePipeInstance(const AFirstInstance: Boolean; out AError: DWORD): THandle;
var
  LOpenMode: DWORD;
begin
  AError := 0;
  LOpenMode := PIPE_ACCESS_DUPLEX or FILE_FLAG_OVERLAPPED;
  if AFirstInstance then
  begin
    LOpenMode := LOpenMode or FILE_FLAG_FIRST_PIPE_INSTANCE;
  end;

  Result := CreateNamedPipeW(PWideChar(WideString(FFullName)), LOpenMode,
    PIPE_TYPE_MESSAGE or PIPE_READMODE_MESSAGE or PIPE_WAIT or PIPE_REJECT_REMOTE_CLIENTS,
    PIPE_UNLIMITED_INSTANCES, IPC_BUFFER_SIZE, IPC_BUFFER_SIZE, 0, FSecAttrsPtr);

  if (Result = INVALID_HANDLE_VALUE) then
  begin
    AError := GetLastError;
  end;
end;
{$ENDIF}

procedure TIpcPipeServer.DisconnectClient(const AConnId: UInt64);
var
  LConnection: TIpcPipeConnection;
begin
  FLock.Enter;
  try
    if FConnections.TryGetValue(AConnId, LConnection) then
    begin
      LConnection.RequestClose;
    end;
  finally
    FLock.Leave;
  end;
end;

{$IFDEF MSWINDOWS}
procedure TIpcPipeServer.DoAcceptLoop;
var
  LConnId: UInt64;
  LConnection: TIpcPipeConnection;
  LErr: DWORD;
  LFailures: Integer;
  LNextPipe: THandle;
  LOverlapped: TOverlapped;
  LPipe: THandle;
  LRes: Integer;
  LTransferred: DWORD;

  // 실패가 이어질 때 잠깐 쉬고 되돌아간다. 계속 돌아도 되면 True.
  // 주의: 쉬는 동안에도 정지 신호에는 즉시 반응해야 하므로 Sleep 이 아니라 FStopEvent 를 기다린다.
  function BackOff: Boolean;
  begin
    Inc(LFailures);
    if (LFailures >= IPC_ACCEPT_MAX_FAILS) then
    begin
      ReportError('AcceptLoop', 0,
        Format('accept 가 연속 %d 회 실패해 멈춥니다.', [LFailures]));
      Exit(False);
    end;

    Result := WaitForSingleObject(FStopEvent, IPC_ACCEPT_RETRY_MS) <> WAIT_OBJECT_0;
  end;

  // 연결을 받지 못한 인스턴스를 되돌려 같은 것으로 다시 기다린다. 계속 돌아도 되면 True.
  // 주의: 닫고 새로 만들면 그 사이 파이프 <b>이름이 사라져</b> 클라이언트가 ERROR_FILE_NOT_FOUND 를
  //   받는다 — 서버가 없는 것으로 보인다. 붙었다가 곧바로 떠난 상대는 실패로 세지 않는다.
  function Recycle(const AError: DWORD): Boolean;
  begin
    DisconnectNamedPipe(LPipe);
    if (AError = ERROR_NO_DATA) or (AError = ERROR_BROKEN_PIPE) or (AError = ERROR_PIPE_NOT_CONNECTED) then
    begin
      Exit(True);
    end;

    ReportError('ConnectNamedPipe', AError);
    Result := BackOff;
  end;

begin
  GIpcWorkerServer := Pointer(Self);
  try
    LFailures := 0;
    FillChar(LOverlapped, SizeOf(LOverlapped), 0);
    LOverlapped.hEvent := CreateEvent(nil, True, False, nil);

    // Start 가 미리 만들어 둔 첫 인스턴스를 넘겨받는다.
    LPipe := _ClaimHandle(FFirstPipe);
    try
      while Active do
      begin
        if (LPipe = INVALID_HANDLE_VALUE) then
        begin
          LPipe := CreatePipeInstance(False, LErr);
          if (LPipe = INVALID_HANDLE_VALUE) then
          begin
            ReportError('CreateNamedPipe', LErr);
            Break;
          end;
        end;

        ResetEvent(LOverlapped.hEvent);
        if not ConnectNamedPipe(LPipe, @LOverlapped) then
        begin
          LErr := GetLastError;
          if (LErr = ERROR_PIPE_CONNECTED) then
          begin
            // 주의: 클라이언트가 ConnectNamedPipe 보다 먼저 붙었다. 이미 연결된 것이므로
            //   그대로 진행한다 — 이 분기가 없으면 그 연결을 놓친다.
          end
          else
          if (LErr = ERROR_IO_PENDING) then
          begin
            LRes := _OverlappedWait(LPipe, FStopEvent, LOverlapped, LTransferred);
            if (LRes = IPC_WAIT_STOP) then
            begin
              Break;
            end;

            if (LRes <> IPC_WAIT_OK) then
            begin
              LErr := ERROR_SUCCESS;
              if not GetOverlappedResult(LPipe, LOverlapped, LTransferred, False) then
              begin
                LErr := GetLastError;
              end;

              if (LErr <> ERROR_NO_DATA) then
              begin
                if not Recycle(LErr) then
                begin
                  Break;
                end;

                Continue;
              end;
            end;
          end
          else
          if (LErr <> ERROR_NO_DATA) then
          begin
            if not Recycle(LErr) then
            begin
              Break;
            end;

            Continue;
          end;

          // 주의: ERROR_NO_DATA 는 상대가 붙어서 쓰고 <b>이미 닫았다</b>는 뜻이다. 그가 쓴 것은 파이프에
          //   읽히지 않은 채 남아 있다 — 여기서 DisconnectNamedPipe 로 되돌리면 그 메시지를 버린다
          //   (몇 줄 남기고 곧 끝나는 프로그램의 것이 사라졌다). 연결된 것으로 넘겨, 읽는 쪽이
          //   남은 것을 다 읽고 ERROR_BROKEN_PIPE 로 끝내게 한다.
        end;

        if not Active then
        begin
          Break;
        end;

        // 주의: 다음 인스턴스는 이 연결을 넘기기 <b>전에</b> 만든다. 넘긴 뒤에는 상대가 먼저 끊어
        //   읽기 스레드가 핸들을 닫을 수 있고, 그것이 마지막 인스턴스면 이름이 사라진다.
        //   실패하면 루프 머리에서 한 번 더 만들어 보고 거기서 알린다.
        LNextPipe := CreatePipeInstance(False, LErr);

        // 주의: 연결 등록에서 예외가 새면 accept 스레드가 통째로 죽는다 — 이 연결 하나만
        //   버리고 계속 돈다.
        LConnection := nil;
        try
          FLock.Enter;
          try
            LConnId := FNextConnId;
            Inc(FNextConnId);
            LConnection := TIpcPipeConnection.Create(LConnId, LPipe);
            FConnections.Add(LConnId, LConnection);
          finally
            FLock.Leave;
          end;
        except
          on E: Exception do
          begin
            ReportError('AcceptConnection', 0, Format('%s: %s', [E.ClassName, E.Message]));
            if Assigned(LConnection) then
            begin
              LConnection.Free;   // 소멸자가 CloseIo 로 핸들을 닫는다
            end
            else
            begin
              CloseHandle(LPipe);
            end;

            LPipe := LNextPipe;
            if not BackOff then
            begin
              Break;
            end;

            Continue;
          end;
        end;

        LPipe := LNextPipe;
        LFailures := 0;

        if Assigned(FOnConnection) then
        begin
          try
            FOnConnection(LConnId);
          except
            on E: Exception do
            begin
              ReportError('OnConnection', 0, Format('%s: %s', [E.ClassName, E.Message]));
            end;
          end;
        end;

        ReaderEntered;
        try
          TIpcReaderThread.Create(Self, LConnection).Start;
        except
          on E: Exception do
          begin
            // 스레드를 못 띄우면 그 연결은 아무도 읽지 않는다 — 여기서 되돌린다.
            ReaderLeft;
            ReportError('CreateReaderThread', 0, Format('%s: %s', [E.ClassName, E.Message]));
            RemoveConnection(LConnId, False);
          end;
        end;
      end;
    finally
      if (LPipe <> INVALID_HANDLE_VALUE) then
      begin
        CloseHandle(LPipe);
      end;

      CloseHandle(LOverlapped.hEvent);
    end;
  finally
    GIpcWorkerServer := nil;
  end;
end;
{$ENDIF}

procedure TIpcPipeServer.DoReadLoop(const AConnection: TIpcPipeConnection);
var
  LBuffer: TBytes;
  LData: TBytes;
  LOverlapped: TOverlapped;
  LRes: Integer;
begin
  GIpcWorkerServer := Pointer(Self);
  try
    SetLength(LBuffer, IPC_BUFFER_SIZE);
    FillChar(LOverlapped, SizeOf(LOverlapped), 0);
    LOverlapped.hEvent := CreateEvent(nil, True, False, nil);
    try
      while Active and not AConnection.Closed do
      begin
        LRes := _ReadMessage(AConnection.Handle, FStopEvent, LOverlapped, LBuffer,
          FMaxMessageSize, LData);

        // 상한을 넘긴 메시지는 버리되 연결은 살려 둔다 — 다음 메시지는 정상이다.
        if (LRes = IPC_WAIT_TOOBIG) then
        begin
          ReportError('ReadMessage', 0,
            Format('연결 %d: 메시지가 상한(%d바이트)을 넘어 버렸습니다.', [AConnection.Id, FMaxMessageSize]));
          Continue;
        end;

        if (LRes <> IPC_WAIT_OK) then
        begin
          Break;
        end;

        if Assigned(FOnMessage) then
        begin
          try
            FOnMessage(AConnection.Id, LData);
          except
            on E: Exception do
            begin
              // 주의: 앱이 낸 예외로 연결을 끊지 않는다. 파이프는 누구나 보낼 수 있으므로
              //   한 요청이 깨진 것과 연결이 죽은 것은 다른 일이다.
              ReportError('OnMessage', 0, Format('%s: %s', [E.ClassName, E.Message]));
            end;
          end;
        end;
      end;
    finally
      CloseHandle(LOverlapped.hEvent);
    end;
  finally
    RemoveConnection(AConnection.Id, True);
    ReaderLeft;
    GIpcWorkerServer := nil;
  end;
end;

function TIpcPipeServer.GetActive: Boolean;
begin
  Result := AtomicCmpExchange(FActive, 0, 0) <> 0;
end;

function TIpcPipeServer.GetLastErrorText: string;
begin
  FLock.Enter;
  try
    Result := FLastError;
  finally
    FLock.Leave;
  end;
end;

function TIpcPipeServer.IsWorkerThread: Boolean;
begin
  Result := GIpcWorkerServer = Pointer(Self);
end;

// 주의: 증감과 이벤트 조작을 <b>한 임계 구역</b>으로 묶는다.
//   Interlocked 만 쓰면 증감은 원자적이어도 그 사이가 열려 있어 이런 순서가 난다:
//     ① reader A: Decrement→0 (아직 SetEvent 전)
//     ② accept:   Increment→1 → ResetEvent
//     ③ reader A: SetEvent          ← 카운트가 1인데 이벤트가 SET
//   그러면 Stop 의 WaitForSingleObject(FReadersDone) 가 즉시 통과하고, 그 뒤
//   RemoveConnection→CloseIo→Free 하는 동안 reader B 가 그 연결을 읽는다(use-after-free).
// 주의: FLock 을 쥔 채로는 절대 대기하지 않는다 — Stop 의 대기는 잠금 밖이다.
procedure TIpcPipeServer.ReaderEntered;
begin
  FLock.Enter;
  try
    Inc(FReaderCount);
    if (FReaderCount = 1) then
    begin
      ResetEvent(FReadersDone);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TIpcPipeServer.ReaderLeft;
begin
  FLock.Enter;
  try
    Dec(FReaderCount);
    if (FReaderCount <= 0) then
    begin
      FReaderCount := 0;
      SetEvent(FReadersDone);
    end;
  finally
    FLock.Leave;
  end;
end;

{$IFDEF MSWINDOWS}
procedure TIpcPipeServer.ReleaseSecurity;
begin
  FSecAttrsPtr := nil;
  if Assigned(FSecurityDescriptor) then
  begin
    LocalFree(HLOCAL(FSecurityDescriptor));
    FSecurityDescriptor := nil;
  end;
end;
{$ENDIF}

procedure TIpcPipeServer.RemoveConnection(const AConnId: UInt64; const ANotify: Boolean);
var
  LConnection: TIpcPipeConnection;
begin
  LConnection := nil;
  FLock.Enter;
  try
    if FConnections.TryGetValue(AConnId, LConnection) then
    begin
      FConnections.Remove(AConnId);
    end;
  finally
    FLock.Leave;
  end;

  if not Assigned(LConnection) then
  begin
    Exit;
  end;

  // CloseIo 가 IoLock 을 잡으므로 진행 중인 Send 가 끝난 뒤에 닫힌다.
  LConnection.CloseIo;
  LConnection.Free;

  if ANotify and Assigned(FOnDisconnect) then
  begin
    try
      FOnDisconnect(AConnId);
    except
      on E: Exception do
      begin
        ReportError('OnDisconnect', 0, Format('%s: %s', [E.ClassName, E.Message]));
      end;
    end;
  end;
end;

procedure TIpcPipeServer.ReportError(const AContext: string; const AErrorCode: DWORD;
  const AText: string);
var
  LText: string;
begin
  LText := AText;
  if (LText = '') then
  begin
    LText := SysErrorMessage(AErrorCode);
  end;

  SetLastErrorText(Format('%s: %s (오류 %d)', [AContext, LText, AErrorCode]));
  if not Assigned(FOnError) then
  begin
    Exit;
  end;

  try
    FOnError(AContext, AErrorCode, LText);
  except
    // 오류를 알리다 난 오류를 다시 알릴 곳이 없다. 여기서 예외를 올리면 accept·읽기
    // 스레드가 죽어 파이프만 조용히 멈춘다 — 그것이 더 나쁘다.
  end;
end;

function TIpcPipeServer.Send(const AConnId: UInt64; const AData: TBytes): Boolean;
var
  LConnection: TIpcPipeConnection;
  LErr: DWORD;
  LFailure: string;
begin
  Result := False;
  LConnection := nil;
  LFailure := '';
  LErr := 0;

  // 주의: 실패마다 사유를 남긴다. False 만 돌려주면 호출자가 LastError 에 남아 있던
  //   <b>무관한 옛 오류</b>를 이번 실패의 원인으로 읽는다.
  if (Length(AData) = 0) then
  begin
    SetLastErrorText(Format('Send: 연결 %d — 보낼 바이트열이 비었습니다.', [AConnId]));
    Exit;
  end;

  FLock.Enter;
  try
    if not FConnections.TryGetValue(AConnId, LConnection) then
    begin
      LFailure := Format('연결 %d 를 찾을 수 없습니다.', [AConnId]);
    end
    else
    if LConnection.Closed then
    begin
      LFailure := Format('연결 %d 는 이미 끊겼습니다.', [AConnId]);
    end
    else
    begin
      // 주의: FLock 을 놓기 전에 IoLock 을 잡는다. 그래야 연결 해제(사전에서 뺀 뒤 IoLock 을
      //   잡고 닫는다)와 겹치지 않는다 — 잠금 순서는 양쪽 다 FLock → IoLock 이다.
      LConnection.IoLock.Enter;
    end;
  finally
    FLock.Leave;
  end;

  if (LFailure <> '') then
  begin
    SetLastErrorText(Format('Send: %s', [LFailure]));
    Exit;
  end;

  try
    Result := _WriteMessage(LConnection.Handle, FStopEvent, AData, FSendTimeoutMs, LErr, LFailure);
  finally
    LConnection.IoLock.Leave;
  end;

  if not Result then
  begin
    ReportError('Send', LErr, Format('연결 %d: %s', [AConnId, LFailure]));
  end;
end;

function TIpcPipeServer.Send(const AConnId: UInt64; const AText: string): Boolean;
begin
  Result := Send(AConnId, IpcTextToBytes(AText));
end;

procedure TIpcPipeServer.SetLastErrorText(const AText: string);
begin
  FLock.Enter;
  try
    FLastError := AText;
  finally
    FLock.Leave;
  end;
end;

{$IFDEF MSWINDOWS}
procedure TIpcPipeServer.SetupSecurity;
begin
  ReleaseSecurity;
  if (FSecuritySddl = '') then
  begin
    Exit;
  end;

  FSecurityDescriptor := _CreateSecurityDescriptor(FSecuritySddl);

  // 주의: 루프 밖에서 한 번만 구성해 재사용한다 — 인스턴스마다(=연결마다) 새로 만들면
  //   연결마다 샌다.
  FillChar(FSecAttrs, SizeOf(FSecAttrs), 0);
  FSecAttrs.nLength := SizeOf(FSecAttrs);
  FSecAttrs.lpSecurityDescriptor := FSecurityDescriptor;
  FSecAttrs.bInheritHandle := False;
  FSecAttrsPtr := @FSecAttrs;
end;
{$ENDIF}

procedure TIpcPipeServer.Start;
var
  LErr: DWORD;
begin
  if (AtomicCmpExchange(FActive, 1, 0) <> 0) then
  begin
    raise EIpcPipe.Create('이미 시작된 파이프 서버입니다.');
  end;

  SetLastErrorText('');
  try
    SetupSecurity;

{$IFDEF MSWINDOWS}
    FFirstPipe := CreatePipeInstance(True, LErr);
{$ELSE}
    FFirstPipe := OpenListener(LErr);
{$ENDIF}
    if (FFirstPipe = INVALID_HANDLE_VALUE) then
    begin
      var LText := Format('파이프 %s 생성 실패: %s (오류 %d)',
        [FFullName, SysErrorMessage(LErr), LErr]);
      SetLastErrorText(LText);
      raise EIpcPipe.Create(LText);
    end;

    ResetEvent(FStopEvent);
    SetEvent(FReadersDone);
    FAcceptThread := TIpcAcceptThread.Create(Self);
    FAcceptThread.Start;

    // 주의: 여기부터 Stop 이 실제로 정리할 것이 생긴다. 콜백에서 부른 Stop 은 정리를 미루므로
    //   (자기-대기 가드) 이 표시가 서 있어야 나중의 Stop/Destroy 가 마저 치운다.
    AtomicExchange(FCleanupPending, 1);
  except
    AtomicExchange(FActive, 0);
    ReleaseSecurity;
{$IFDEF MSWINDOWS}
    var LPipe := _ClaimHandle(FFirstPipe);
    if (LPipe <> INVALID_HANDLE_VALUE) then
    begin
      CloseHandle(LPipe);
    end;
{$ELSE}
    CloseListener;
{$ENDIF}

    raise;
  end;
end;

procedure TIpcPipeServer.Stop;
var
  LIds: TArray<UInt64>;
begin
  if (AtomicExchange(FActive, 0) <> 0) then
  begin
    SetEvent(FStopEvent);
  end;

  // 주의: 자기-대기 가드. OnMessage(읽기 스레드)에서 Stop 을 부르면 아래
  //   WaitForSingleObject(FReadersDone) 가 <b>자기 자신</b>을 기다리고, OnConnection
  //   (accept 스레드)에서 부르면 FAcceptThread.WaitFor 가 자기 자신을 기다린다 — 둘 다
  //   영구 교착이다. 제어 채널이 {"method":"shutdown"} 을 받아 스스로를 세우는 것이 이
  //   유닛의 주 용도라 이것은 가상 시나리오가 아니다.
  //   여기서는 정지 신호만 주고 돌아가고, 남은 정리는 바깥 스레드의 다음 Stop 이나
  //   Destroy 가 맡는다(FCleanupPending 이 그 사실을 들고 있다).
  //   주의: 클라이언트 Disconnect 의 가드와 같은 모양이다.
  if IsWorkerThread then
  begin
    Exit;
  end;

  // 미룰 것이 남아 있지 않으면(한 번도 안 켰거나 이미 정리했다) 할 일이 없다.
  if (AtomicExchange(FCleanupPending, 0) = 0) then
  begin
    Exit;
  end;

  if Assigned(FAcceptThread) then
  begin
    FAcceptThread.WaitFor;
    FreeAndNil(FAcceptThread);
  end;

  // 주의: 읽기 스레드는 스스로 없어지므로(FreeOnTerminate) 객체를 붙잡고 기다리지 않고
  //   「도는 수」가 0이 되기를 기다린다. accept 가 끝난 뒤라 새로 늘 일은 없다.
  WaitForSingleObject(FReadersDone, INFINITE);

  FLock.Enter;
  try
    LIds := FConnections.Keys.ToArray;
  finally
    FLock.Leave;
  end;

  for var LId in LIds do
  begin
    RemoveConnection(LId, False);
  end;

{$IFDEF MSWINDOWS}
  var LPipe := _ClaimHandle(FFirstPipe);
  if (LPipe <> INVALID_HANDLE_VALUE) then
  begin
    CloseHandle(LPipe);
  end;
{$ELSE}
  CloseListener;
{$ENDIF}

  ReleaseSecurity;
end;

{$ENDREGION}

{$REGION 'TIpcPipeClient'}

constructor TIpcPipeClient.Create(const APipeName: string);
begin
  inherited Create;

  FPipeName := APipeName;
{$IFDEF MSWINDOWS}
  if APipeName.StartsWith('\\') then
  begin
    FFullName := APipeName;
  end
  else
  begin
    FFullName := IPC_PIPE_PREFIX + APipeName;
  end;
{$ELSE}
  CheckName(APipeName);
  { Connect says where it was found }
  FFullName := if IsFullName(APipeName) then APipeName else OwnFolder + APipeName;
{$ENDIF}

  FErrorLock := TCriticalSection.Create;
  FHandle := INVALID_HANDLE_VALUE;
  FIoLock := TCriticalSection.Create;
  FMaxMessageSize := IPC_DEFAULT_MAX_MESSAGE;
  FSendTimeoutMs := IPC_DEFAULT_SEND_TIMEOUT_MS;
  FStopEvent := CreateEvent(nil, True, False, nil);
end;

destructor TIpcPipeClient.Destroy;
begin
  Disconnect;
  if Assigned(FReadThread) then
  begin
    // Disconnect 가 자기-대기 가드로 넘긴 경우가 여기로 온다.
    FReadThread.WaitFor;
    FreeAndNil(FReadThread);
  end;

  if (FStopEvent <> 0) then
  begin
    CloseHandle(FStopEvent);
  end;

  FreeAndNil(FIoLock);
  FreeAndNil(FErrorLock);

  inherited;
end;

function TIpcPipeClient.Connect(const ATimeoutMs: Cardinal): Boolean;
var
  LDeadline: UInt64;
{$IFDEF MSWINDOWS}
  LErr: DWORD;
  LMode: DWORD;
{$ENDIF}
  LHandle: THandle;
begin
  Result := False;
  SetLastErrorText('');
  if Connected then
  begin
    Exit(True);
  end;

  // 앞선 연결의 읽기 스레드가 끝나 있으면 여기서 거둔다.
  if Assigned(FReadThread) then
  begin
    FReadThread.WaitFor;
    FreeAndNil(FReadThread);
  end;

  // 주의: WaitNamedPipeW 는 그 이름의 인스턴스가 <b>하나도 없으면</b> ATimeoutMs 와 무관하게
  //   즉시 ERROR_FILE_NOT_FOUND 로 돌아온다. 반환을 버리고 곧장 CreateFileW 로 가면
  //   예산을 쓰지도 않고 실패한다 — 서버가 accept 스레드를 띄우는 중이면 조금만
  //   기다리면 붙는데도 그랬다.
  LDeadline := GetTickCount64 + ATimeoutMs;
  repeat
{$IFDEF MSWINDOWS}
    WaitNamedPipeW(PWideChar(WideString(FFullName)), IPC_CONNECT_SLICE_MS);

    LHandle := CreateFileW(PWideChar(WideString(FFullName)), GENERIC_READ or GENERIC_WRITE,
      { 서버가 우리 신원을 볼 수는 있어도 우리 행세는 못 한다(기본은 SecurityImpersonation — 이름을 먼저 차지한
        서비스 계정의 프로세스가 높은 권한의 클라이언트로 행세할 수 있다) }
      0, nil, OPEN_EXISTING, FILE_FLAG_OVERLAPPED or SECURITY_SQOS_PRESENT or SECURITY_IDENTIFICATION, 0);
{$ELSE}
    var LReason: string;
    LHandle := OpenClient(FPipeName, FFullName, LReason, FConnectError);
{$ENDIF}

    if (LHandle <> INVALID_HANDLE_VALUE) then
    begin
      Break;
    end;

{$IFDEF MSWINDOWS}
    LErr := GetLastError;
{$ENDIF}

    // ATimeoutMs = 0 이면 여기서 끝난다 — 한 번만 시도한다.
    if (GetTickCount64 >= LDeadline) then
    begin
{$IFDEF MSWINDOWS}
      SetLastErrorText(Format('파이프 %s 열기 실패: %s (오류 %d)',
        [FFullName, SysErrorMessage(LErr), LErr]));
{$ELSE}
      SetLastErrorText(LReason);
{$ENDIF}
      Exit;
    end;

    Sleep(IPC_CONNECT_SLICE_MS);
  until False;

  FHandle := LHandle;
{$IFDEF MSWINDOWS}
  LMode := PIPE_READMODE_MESSAGE;
  if not SetNamedPipeHandleState(FHandle, PNAMED_PIPE_MODE(@LMode)) then
  begin
    ReportError('SetNamedPipeHandleState', GetLastError);
  end;
{$ENDIF}

  ResetEvent(FStopEvent);
  FReadThread := TIpcClientReadThread.Create(Self);
  FReadThread.Start;
  Result := True;
end;

{$IFDEF MSWINDOWS}
function TIpcPipeClient.ServerIsSameUser: Boolean;

  { the user of a process' token, as bytes (the SID inside) }
  function UserOf(AProcess: THandle; out ASid: TBytes): Boolean;
  begin
    Result := False;
    var LToken: THandle;
    if not OpenProcessToken(AProcess, TOKEN_QUERY, LToken) then
    begin
      Exit;
    end;

    try
      var LNeeded: Cardinal := 0;
      GetTokenInformation(LToken, TokenUser, nil, 0, LNeeded);
      if LNeeded = 0 then
      begin
        Exit;
      end;

      var LBuffer: TBytes;
      SetLength(LBuffer, LNeeded);
      if not GetTokenInformation(LToken, TokenUser, Pointer(LBuffer), LNeeded, LNeeded) then
      begin
        Exit;
      end;

      var LSid := PTOKEN_USER(Pointer(LBuffer))^.User.Sid;
      var LLength := GetLengthSid(LSid);
      SetLength(ASid, LLength);
      Move(LSid^, ASid[0], LLength);
      Result := LLength > 0;
    finally
      CloseHandle(LToken);
    end;
  end;

begin
  Result := False;
  if (FHandle = 0) or (FHandle = INVALID_HANDLE_VALUE) then
  begin
    Exit;
  end;

  var LServerId: Cardinal;
  if not GetNamedPipeServerProcessId(FHandle, LServerId) then
  begin
    Exit;
  end;

  { another user's process (a service's too) does not open for us: not the same user }
  var LServer := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, LServerId);
  if LServer = 0 then
  begin
    Exit;
  end;

  try
    var LTheirs, LOurs: TBytes;
    Result := UserOf(LServer, LTheirs) and UserOf(GetCurrentProcess, LOurs)
      and (Length(LTheirs) = Length(LOurs)) and CompareMem(Pointer(LTheirs), Pointer(LOurs), Length(LOurs));
  finally
    CloseHandle(LServer);
  end;
end;
{$ENDIF}

procedure TIpcPipeClient.Disconnect;
var
  LHandle: THandle;
begin
  // 주의: 핸들을 먼저 닫지 않는다. 정지 이벤트로 읽기 스레드를 깨우면 그쪽이 걸린 I/O 를
  //   취소·회수한 뒤 핸들을 반납한다. 남이 먼저 닫으면 커널이 아직 물고 있는
  //   OVERLAPPED 에 쓴다.
  SetEvent(FStopEvent);

  if Assigned(FReadThread) then
  begin
    // 주의: 읽기 스레드가 OnDisconnect 안에서 Disconnect 를 부르면 자기 자신을 기다리게
    //   되어 교착한다. 그 경우 정리는 Destroy 나 다음 Connect 가 맡는다.
    if (FReadThread.ThreadID <> TThread.CurrentThread.ThreadID) then
    begin
      FReadThread.WaitFor;
      FreeAndNil(FReadThread);
    end;
  end;

  FIoLock.Enter;
  try
    LHandle := _ClaimHandle(FHandle);
    if (LHandle <> INVALID_HANDLE_VALUE) then
    begin
      CloseHandle(LHandle);
    end;
  finally
    FIoLock.Leave;
  end;
end;

procedure TIpcPipeClient.DoReadLoop;
var
  LBuffer: TBytes;
  LData: TBytes;
  LHandle: THandle;
  LOverlapped: TOverlapped;
  LRes: Integer;
begin
  SetLength(LBuffer, IPC_BUFFER_SIZE);
  FillChar(LOverlapped, SizeOf(LOverlapped), 0);
  LOverlapped.hEvent := CreateEvent(nil, True, False, nil);
  try
    while Connected do
    begin
      LHandle := FHandle;
      if (LHandle = INVALID_HANDLE_VALUE) then
      begin
        Break;
      end;

      LRes := _ReadMessage(LHandle, FStopEvent, LOverlapped, LBuffer, FMaxMessageSize, LData);

      if (LRes = IPC_WAIT_TOOBIG) then
      begin
        ReportError('ReadMessage', 0,
          Format('메시지가 상한(%d바이트)을 넘어 버렸습니다.', [FMaxMessageSize]));
        Continue;
      end;

      if (LRes <> IPC_WAIT_OK) then
      begin
        Break;
      end;

      if Assigned(FOnMessage) then
      begin
        try
          FOnMessage(LData);
        except
          on E: Exception do
          begin
            ReportError('OnMessage', 0, Format('%s: %s', [E.ClassName, E.Message]));
          end;
        end;
      end;
    end;
  finally
    CloseHandle(LOverlapped.hEvent);
  end;

  // 주의: 끊김을 본 쪽이 핸들을 되돌려야 Connected 가 사실을 말한다. 안 하면 broken pipe
  //   뒤에도 Connected 가 영원히 True 라 재접속 루프가 "이미 붙어 있다"고 판단해 멈춘다.
  FIoLock.Enter;
  try
    LHandle := _ClaimHandle(FHandle);
    if (LHandle <> INVALID_HANDLE_VALUE) then
    begin
      CloseHandle(LHandle);
    end;
  finally
    FIoLock.Leave;
  end;

  if Assigned(FOnDisconnect) then
  begin
    try
      FOnDisconnect();
    except
      on E: Exception do
      begin
        ReportError('OnDisconnect', 0, Format('%s: %s', [E.ClassName, E.Message]));
      end;
    end;
  end;
end;

function TIpcPipeClient.GetConnected: Boolean;
begin
  Result := FHandle <> INVALID_HANDLE_VALUE;
end;

function TIpcPipeClient.GetLastErrorText: string;
begin
  FErrorLock.Enter;
  try
    Result := FLastError;
  finally
    FErrorLock.Leave;
  end;
end;

procedure TIpcPipeClient.ReportError(const AContext: string; const AErrorCode: DWORD;
  const AText: string);
var
  LText: string;
begin
  LText := AText;
  if (LText = '') then
  begin
    LText := SysErrorMessage(AErrorCode);
  end;

  SetLastErrorText(Format('%s: %s (오류 %d)', [AContext, LText, AErrorCode]));
  if not Assigned(FOnError) then
  begin
    Exit;
  end;

  try
    FOnError(AContext, AErrorCode, LText);
  except
    // 오류를 알리다 난 오류를 다시 알릴 곳이 없다. 여기서 예외를 올리면 읽기 스레드가
    // 죽어 연결만 조용히 멈춘다.
  end;
end;

function TIpcPipeClient.Send(const AData: TBytes): Boolean;
var
  LErr: DWORD;
  LText: string;
begin
  Result := False;

  // 주의: 실패에 사유를 남긴다 — 그러지 않으면 호출자가 옛 오류 문자열을 원인으로 읽는다.
  if not Connected then
  begin
    SetLastErrorText('Send: 연결되어 있지 않습니다. (오류 0)');
    Exit;
  end;

  FIoLock.Enter;
  try
    Result := _WriteMessage(FHandle, FStopEvent, AData, FSendTimeoutMs, LErr, LText);
  finally
    FIoLock.Leave;
  end;

  if not Result then
  begin
    ReportError('Send', LErr, LText);
  end;
end;

function TIpcPipeClient.Send(const AText: string): Boolean;
begin
  Result := Send(IpcTextToBytes(AText));
end;

procedure TIpcPipeClient.SetLastErrorText(const AText: string);
begin
  FErrorLock.Enter;
  try
    FLastError := AText;
  finally
    FErrorLock.Leave;
  end;
end;

{$ENDREGION}

end.
