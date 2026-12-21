/// <summary>
///   폼/데이터모듈 간 통신(메시징) 코어.
///   ILink(명령 봉투) 를 TLinkManager 를 통해 대상(Target)에게 전달하고,
///   대상은 등록된 명령 핸들러로 Request 를 처리해 Response 를 채웁니다.
/// </summary>
/// <remarks>
/// 개념:
///   - ILink     : Command + Source/Target + Request/Response + Error 를 담은 봉투
///   - ILinkable : 링크를 수신할 수 있는 대상(폼/데이터모듈). LinkName 으로 식별
///   - TLinkManager : 링커블 전역 레지스트리. Execute(특정 대상) / Broadcast(전체·그룹)
///   - TLinkDispatcher : Command -> 핸들러 맵. 링커블이 내부에 보유하고 Execute 위임
///
/// 타입 기반 pub/sub 과 달리, Link 는 이름으로 지정한
/// 대상에게 요청을 보내고 응답을 돌려받는 1:1 요청/응답 + 그룹 브로드캐스트 모델입니다.
/// </remarks>
unit System.Link;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Value;
{$ENDREGION}

type
  /// <summary>
  ///   링크(명령 봉투). 송신측이 Command/Target/Request 를 채우고, 수신측이
  ///   Response/ErrorCode/Handled 를 채웁니다.
  /// </summary>
  ILink = interface
    ['{3166B154-4307-46FC-83C9-FADC2D7A28AF}']
    {$REGION 'Getter/Setter'}
    /// <summary>핸들러를 찾는 데 쓰는 대문자 명령 이름을 반환한다.</summary>
    function  GetCommand: string;
    /// <summary>링크 처리 오류 코드를 반환합니다(초깃값 0, 정상).</summary>
    function  GetErrorCode: Integer;
    /// <summary>링크 처리 오류를 설명하는 문자열을 반환한다.</summary>
    function  GetErrorMessage: string;
    /// <summary>수신측의 명령 처리 여부로 기록된 값을 반환한다.</summary>
    function  GetHandled: Boolean;
    /// <summary>송신측이 채우고 수신측이 읽는 요청 파라미터 객체를 반환한다.</summary>
    function  GetRequest: IValue;
    /// <summary>수신측이 채우고 송신측이 읽는 응답 파라미터 객체를 반환한다.</summary>
    function  GetResponse: IValue;
    /// <summary>브로드캐스트에서 송신자 인스턴스가 주어지지 않았을 때 송신자 제외에 쓰는 이름을 반환한다.</summary>
    function  GetSource: string;
    /// <summary>단일 전달에서 수신 대상을 찾는 데 쓰는 등록 이름을 반환한다.</summary>
    function  GetTarget: string;
    /// <summary>핸들러를 찾는 데 쓸 명령 이름을 대문자로 변환해 저장한다.</summary>
    procedure SetCommand(const AValue: string);
    /// <summary>링크 처리 결과를 나타내는 정수 코드를 기록합니다(0은 정상).</summary>
    procedure SetErrorCode(const AValue: Integer);
    /// <summary>링크 처리 오류를 설명하는 문자열을 기록한다.</summary>
    procedure SetErrorMessage(const AValue: string);
    /// <summary>수신측이 명령을 처리했는지 나타내는 값을 기록한다.</summary>
    procedure SetHandled(const AValue: Boolean);
    /// <summary>브로드캐스트에서 송신자 인스턴스를 넘기지 않을 때 송신자 제외에 쓸 이름을 설정한다.</summary>
    procedure SetSource(const AValue: string);
    /// <summary>단일 전달에서 링크를 받을 대상의 등록 이름을 설정한다.</summary>
    procedure SetTarget(const AValue: string);
    {$ENDREGION}

    /// <summary>명령 이름(대소문자 무시, 내부 대문자 정규화).</summary>
    property Command: string read GetCommand write SetCommand;
    /// <summary>처리 오류 코드(0=정상). 수신측이 설정.</summary>
    property ErrorCode: Integer read GetErrorCode write SetErrorCode;
    /// <summary>오류 메시지. 수신측이 설정.</summary>
    property ErrorMessage: string read GetErrorMessage write SetErrorMessage;
    /// <summary>수신측이 명령을 처리했으면 True. 디스패처가 자동 설정.</summary>
    property Handled: Boolean read GetHandled write SetHandled;
    /// <summary>요청 파라미터(송신 → 수신).</summary>
    property Request: IValue read GetRequest;
    /// <summary>응답 파라미터(수신 → 송신).</summary>
    property Response: IValue read GetResponse;
    /// <summary>송신자 식별 이름(선택).</summary>
    property Source: string read GetSource write SetSource;
    /// <summary>수신 대상 LinkName.</summary>
    property Target: string read GetTarget write SetTarget;
  end;

  /// <summary>
  ///   링크를 수신할 수 있는 대상(폼/데이터모듈 등).
  /// </summary>
  ILinkable = interface
    ['{D8557D65-8A91-471E-9A07-1CCAF1D53A8C}']
    {$REGION 'Getter/Setter'}
    /// <summary>그룹 브로드캐스트의 수신 여부를 판단하는 데 쓰는 그룹 이름을 반환한다.</summary>
    function  GetGroupName: string;
    /// <summary>링크 관리자가 수신 대상을 등록하고 찾을 때 쓰는 이름을 반환한다.</summary>
    function  GetLinkName: string;
    /// <summary>그룹 브로드캐스트 수신 여부를 판단할 때 비교할 그룹 이름을 설정한다.</summary>
    procedure SetGroupName(const AValue: string);
    {$ENDREGION}

    /// <summary>수신한 링크를 처리합니다.</summary>
    procedure LinkExecute(const ALink: ILink);

    /// <summary>브로드캐스트 그룹 이름(선택).</summary>
    property GroupName: string read GetGroupName write SetGroupName;
    /// <summary>대상 식별 이름(보통 클래스명에서 'T' 접두어 제거).</summary>
    property LinkName: string read GetLinkName;
  end;

  /// <summary>명령 핸들러.</summary>
  TLinkProc = reference to procedure(const ALink: ILink);

  /// <summary>
  ///   ILink 기본 구현(참조 카운팅). TLink.New 로 생성 권장.
  /// </summary>
  TLink = class(TInterfacedObject, ILink)
  strict private
    FCommand: string;
    FErrorCode: Integer;
    FErrorMessage: string;
    FHandled: Boolean;
    FRequest: IValue;
    FResponse: IValue;
    FSource: string;
    FTarget: string;

    {$REGION 'Getter/Setter'}
    function  GetCommand: string;
    function  GetErrorCode: Integer;
    function  GetErrorMessage: string;
    function  GetHandled: Boolean;
    function  GetRequest: IValue;
    function  GetResponse: IValue;
    function  GetSource: string;
    function  GetTarget: string;
    procedure SetCommand(const AValue: string);
    procedure SetErrorCode(const AValue: Integer);
    procedure SetErrorMessage(const AValue: string);
    procedure SetHandled(const AValue: Boolean);
    procedure SetSource(const AValue: string);
    procedure SetTarget(const AValue: string);
    {$ENDREGION}
  public
    constructor Create(const ACommand: string);

    /// <summary>새 링크를 생성합니다.</summary>
    class function New(const ACommand: string): ILink; static;
  end;

  /// <summary>
  ///   명령 디스패치 테이블. 링커블(폼/데이터모듈)이 내부에 보유하며,
  ///   AddCommand 로 핸들러를 등록하고 Execute 로 들어온 링크를 분배합니다.
  /// </summary>
  TLinkDispatcher = class
  strict private
    FCommands: TDictionary<string, TLinkProc>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>명령 핸들러를 등록(또는 교체)합니다.</summary>
    procedure Add(const ACommand: string; const AProc: TLinkProc);
    /// <summary>명령 핸들러를 제거합니다.</summary>
    procedure Remove(const ACommand: string);
    /// <summary>해당 명령 핸들러가 있는지 여부.</summary>
    function  Contains(const ACommand: string): Boolean;
    /// <summary>
    ///   링크의 Command 에 해당하는 핸들러를 호출합니다.
    ///   호출되면 ALink.Handled := True 로 표시하고 True 를 반환합니다.
    /// </summary>
    function  Execute(const ALink: ILink): Boolean;
  end;

  /// <summary>링크 전달 규칙 위반(깊이 초과·스레드 정책 위반).</summary>
  ELinkError = class(Exception);

  /// <summary>메인 스레드가 아닌 곳에서 <c>Execute</c>/<c>Broadcast</c>/<c>Send</c> 를 불렀을 때의 처리.</summary>
  TLinkThreadPolicy = (
    /// <summary>메인 스레드로 넘겨 실행한다(기본). 호출 스레드는 끝날 때까지 기다린다.</summary>
    ltpSynchronize,
    /// <summary><c>ELinkError</c> 를 낸다.</summary>
    ltpRaise,
    /// <summary>호출 스레드에서 그대로 실행한다. 수신자가 스레드 안전할 때만.</summary>
    ltpCallerThread);

  /// <summary>브로드캐스트 수신자 하나가 예외를 냈을 때 알림.</summary>
  TLinkErrorProc = reference to procedure(const ALinkable: ILinkable; const ALink: ILink;
    const AError: Exception);

const
  /// <summary>브로드캐스트 수신자 핸들러가 예외를 냈다(<c>ErrorMessage</c> 에 첫 예외).</summary>
  SC_LINK_E_HANDLER = -1;

type
  /// <summary>
  ///   링커블 전역 레지스트리 + 메시지 라우터. 레지스트리는 스레드 안전하고,
  ///   수신자 호출은 메인 스레드에서 한다(<see cref="ThreadPolicy"/>).
  /// </summary>
  /// <remarks>
  ///   주의: 아래 함정은 런타임 패키지(dcc64 37.0)에서 실제로 난다. 각각 이렇게 막는다.
  ///   <list type="bullet">
  ///     <item>L-1 브로드캐스트 중 수신자가 다른 수신자를 <c>Free</c> 하면 해제된 객체를
  ///       부르게 된다 → 스냅샷은 키만 뜨고, 호출 직전마다 락 안에서 등록 여부를 다시 본다.</item>
  ///     <item>L-2 작업 스레드에서 보내면 폼 코드가 작업 스레드에서 돈다 → 메인 스레드로 넘긴다.</item>
  ///     <item>L-3 BPL 을 언로드해도 그 BPL 의 링커블이 남으면 다음 브로드캐스트에서 AV →
  ///       등록 시 소유 모듈을 기록하고, 모듈 언로드 통지(<c>AddModuleUnloadProc</c>)에서 강제 해제한다.</item>
  ///     <item>L-4 종료 시 이 유닛이 VCL 보다 먼저 정리되면 남은 폼의 <c>Unregister</c> 가 AV →
  ///       레지스트리를 해제한 뒤의 호출은 아무 일도 하지 않는다.</item>
  ///     <item>L-5 수신자 하나의 예외가 브로드캐스트 전체를 멈출 수 있다 → 수신자별로 격리한다.</item>
  ///     <item>L-8 순환 브로드캐스트는 스택을 넘긴다 → 전달 깊이를 <see cref="MaxDepth"/> 로 막는다.</item>
  ///     <item>L-9 해제 시점의 <c>LinkName</c> 은 등록 때와 다를 수 있다 → 등록 때의 키를 기억한다.</item>
  ///   </list>
  ///   시험: <c>core/test/TestCore.Link.pas</c>.
  /// </remarks>
  TLinkManager = class sealed
  strict private
    type
      TEntry = record
        Linkable: ILinkable;
        Key: string;
        Module: HMODULE;
      end;
    /// <summary>
    ///   이름 하나에 <b>여럿</b>. 같은 폼을 여러 벌 띄우면 이름이 겹치기 때문이다.
    /// </summary>
    /// <remarks>
    ///   주의: 이름 하나에 링커블 하나(<c>TDictionary&lt;string, ILinkable&gt;</c>)로 두면 안 된다.
    ///   <c>TCustomForm.GetLinkName</c> 이 <b>클래스 이름</b>을 돌려주므로 같은 폼을 둘
    ///   띄우면 키가 같고, <c>AddOrSetValue</c> 가 <b>먼저 뜬 창을 밀어낸다</b>. 그러면
    ///   ①나중 창에만 통지가 가고 ②나중 창을 닫으면 <b>살아 있는 첫 창의 등록까지</b>
    ///   사라진다. 사용자에게는 「연동이 되다 말다 한다」로 보인다.
    /// </remarks>
    class var FItems: TObjectDictionary<string, TList<ILinkable>>;
    /// <summary>인스턴스(객체 주소) → 등록 키·소유 모듈. 해제·재확인·모듈 정리에 쓴다.</summary>
    class var FIndex: TDictionary<Pointer, TEntry>;
    class var FThreadPolicy: TLinkThreadPolicy;
    class var FMaxDepth: Integer;
    class var FOnHandlerError: TLinkErrorProc;

    class constructor Create;
    class destructor Destroy;
    class function  NormKey(const AName: string): string; static;
    class function  InstanceKey(const ALinkable: ILinkable): Pointer; static;
    class function  OwnerModule(const ALinkable: ILinkable): HMODULE; static;
    class function  TryGetLive(AKey: Pointer; out ALinkable: ILinkable): Boolean; static;
    class procedure RemoveLocked(AKey: Pointer); static;
    class function  NeedMarshal: Boolean; static;
    class procedure EnterDepth; static;
    class procedure LeaveDepth; static;
    class procedure ReportHandlerError(const ALinkable: ILinkable; const ALink: ILink;
      const AError: Exception); static;
    class function  DoExecute(const ALink: ILink): Boolean; static;
    class procedure DoBroadcast(const ALink: ILink; const AGroupName: string;
      const ASender: ILinkable); static;
  public
    /// <summary>
    ///   링커블을 등록합니다(<c>LinkName</c> 키).
    /// </summary>
    /// <remarks>
    ///   같은 이름이 이미 있으면 <b>덧붙입니다</b>(교체하지 않습니다). 같은 인스턴스를
    ///   두 번 넣어도 하나만 남으므로 중복 통지는 없습니다.
    /// </remarks>
    class procedure Register(const ALinkable: ILinkable); static;
    /// <summary>링커블을 등록 해제합니다. <b>그 인스턴스만</b> 빠지고 형제는 남습니다.</summary>
    class procedure Unregister(const ALinkable: ILinkable); static;
    /// <summary>
    ///   <c>LinkName</c> 으로 링커블을 찾습니다(없으면 <c>nil</c>).
    /// </summary>
    /// <remarks>
    ///   같은 이름이 여럿이면 <b>가장 최근에 등록된 것</b>을 돌려줍니다 — 방금 띄운 창이
    ///   대상이 되는 것이 자연스럽습니다.
    ///   특정 창을 지목하려면 인스턴스마다 다른 <c>LinkName</c> 을 주십시오.
    /// </remarks>
    class function  Find(const ALinkName: string): ILinkable; static;
    /// <summary>그 이름으로 등록된 <b>모든</b> 링커블. 없으면 빈 배열.</summary>
    class function  FindAll(const ALinkName: string): TArray<ILinkable>; static;

    /// <summary>
    ///   ALink.Target 으로 지정된 대상에게 링크를 전달합니다.
    ///   전달되면 True 를 반환합니다.
    /// </summary>
    class function  Execute(const ALink: ILink): Boolean; static;
    /// <summary>
    ///   링크를 브로드캐스트합니다. <c>AGroupName</c> 이 비면 전체, 아니면 해당 그룹에만.
    /// </summary>
    /// <param name="ALink">보낼 링크.</param>
    /// <param name="AGroupName">그룹 이름. 비우면 전체.</param>
    /// <param name="ASender">
    ///   보내는 자신. 주면 <b>그 인스턴스만</b> 빼고 나머지에는 모두 갑니다.
    /// </param>
    /// <remarks>
    ///   주의: <b>같은 폼을 여러 벌 띄운다면 <c>ASender</c> 를 주십시오.</b> 주지 않으면
    ///   송신자 제외를 <c>ALink.Source</c>(이름)로 하는데, 이름은 인스턴스를 가리지 못하므로
    ///   <b>같은 이름의 형제 창까지 통째로 빠진다</b> — 주문 창 셋 중 하나에서 보내면
    ///   나머지 둘도 못 받는다. 이름이 인스턴스마다 다르면 문제없다.
    /// </remarks>
    class procedure Broadcast(const ALink: ILink; const AGroupName: string = '';
      const ASender: ILinkable = nil); static;

    /// <summary>
    ///   링크를 만들어 Target 에게 전달하고 그 링크를 반환하는 편의 메서드.
    ///   AConfigure 로 Request 등을 채울 수 있으며, 반환된 링크에서 Response/Error 를 읽습니다.
    /// </summary>
    /// <example>
    ///   var L := TLinkManager.Send('frmOrder', 'GetTotal',
    ///     procedure(ALink: ILink)
    ///     begin
    ///       ALink.Request.I['orderId'] := 42;
    ///     end);
    ///   ShowMessage(L.Response.S['total']);
    /// </example>
    class function  Send(const ATarget, ACommand: string; const AConfigure: TProc<ILink> = nil): ILink; static;

    /// <summary>
    ///   등록된 링커블 <b>인스턴스</b> 수. 같은 이름이 셋이면 3 입니다(이름 수가 아닙니다).
    /// </summary>
    class function  Count: Integer; static;
    /// <summary>등록된 서로 다른 <c>LinkName</c> 의 수.</summary>
    class function  NameCount: Integer; static;

    /// <summary>
    ///   그 모듈(exe·BPL)에 클래스가 있는 링커블을 모두 등록 해제하고 그 수를 돌려줍니다.
    /// </summary>
    /// <remarks>
    ///   패키지 언로드 때 자동으로 불립니다(<c>AddModuleUnloadProc</c>). 0 보다 크면 그 BPL 이
    ///   화면·데이터모듈을 닫지 않고 언로드된 것이므로 디버그 출력으로 알립니다.
    ///   언로드 전에 직접 불러 잔여 여부를 점검할 수도 있습니다.
    /// </remarks>
    class function  PurgeModule(AModule: HMODULE): Integer; static;

    /// <summary>메인 스레드가 아닌 곳에서 보냈을 때의 처리. 기본 <c>ltpSynchronize</c>.</summary>
    /// <remarks>
    ///   주의: <c>ltpSynchronize</c> 는 메인 스레드가 메시지를 돌려야(또는 <c>CheckSynchronize</c>)
    ///   끝난다. 메인 스레드가 그 작업 스레드를 <c>WaitFor</c> 로 기다리면 RTL 이 처리해 주지만,
    ///   메시지 루프 없는 서비스·콘솔에서 작업 스레드끼리 주고받는다면 <c>ltpCallerThread</c> 로 둡니다.
    /// </remarks>
    class property ThreadPolicy: TLinkThreadPolicy read FThreadPolicy write FThreadPolicy;
    /// <summary>
    ///   <c>Execute</c>/<c>Broadcast</c> 중첩 한도(기본 16). 넘으면 <c>ELinkError</c> —
    ///   브로드캐스트 안에서 넘으면 그 수신자의 오류로 기록되고 순환이 끊깁니다.
    /// </summary>
    class property MaxDepth: Integer read FMaxDepth write FMaxDepth;
    /// <summary>
    ///   브로드캐스트 수신자의 예외 알림. 비어 있으면 디버그 출력만 합니다.
    ///   예외는 수신자별로 격리되어 나머지 수신자는 계속 받습니다.
    /// </summary>
    class property OnHandlerError: TLinkErrorProc read FOnHandlerError write FOnHandlerError;
  end;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Classes,
  System.Lang;
{$ENDREGION}

resourcestring
  SLink_01 = '모듈 %s 의 링커블 %d 개가 해제되지 않은 채 언로드되어 강제로 등록 해제했다';
  SLink_02 = 'System.Link: 메인 스레드가 아닌 곳에서 링크를 보냈다(ThreadPolicy=ltpRaise)';
  SLink_03 = 'System.Link: 전달 깊이 %d 를 넘었다 — 브로드캐스트 순환이 의심된다';
  SLink_04 = '%s 가 %s 처리 중 예외: %s: %s';

{$REGION 'TLink'}
constructor TLink.Create(const ACommand: string);
begin
  inherited Create;

  FCommand := ACommand.ToUpper;
  FErrorCode := 0;
  FRequest := TValueObject.Create;
  FResponse := TValueObject.Create;
end;

class function TLink.New(const ACommand: string): ILink;
begin
  Result := TLink.Create(ACommand);
end;

function TLink.GetCommand: string;
begin
  Result := FCommand;
end;

function TLink.GetErrorCode: Integer;
begin
  Result := FErrorCode;
end;

function TLink.GetErrorMessage: string;
begin
  Result := FErrorMessage;
end;

function TLink.GetHandled: Boolean;
begin
  Result := FHandled;
end;

function TLink.GetRequest: IValue;
begin
  Result := FRequest;
end;

function TLink.GetResponse: IValue;
begin
  Result := FResponse;
end;

function TLink.GetSource: string;
begin
  Result := FSource;
end;

function TLink.GetTarget: string;
begin
  Result := FTarget;
end;

procedure TLink.SetCommand(const AValue: string);
begin
  FCommand := AValue.ToUpper;
end;

procedure TLink.SetErrorCode(const AValue: Integer);
begin
  FErrorCode := AValue;
end;

procedure TLink.SetErrorMessage(const AValue: string);
begin
  FErrorMessage := AValue;
end;

procedure TLink.SetHandled(const AValue: Boolean);
begin
  FHandled := AValue;
end;

procedure TLink.SetSource(const AValue: string);
begin
  FSource := AValue;
end;

procedure TLink.SetTarget(const AValue: string);
begin
  FTarget := AValue;
end;
{$ENDREGION}

{$REGION 'TLinkDispatcher'}
constructor TLinkDispatcher.Create;
begin
  inherited Create;

  FCommands := TDictionary<string, TLinkProc>.Create;
end;

destructor TLinkDispatcher.Destroy;
begin
  FCommands.Free;

  inherited;
end;

procedure TLinkDispatcher.Add(const ACommand: string; const AProc: TLinkProc);
begin
  FCommands.AddOrSetValue(ACommand.ToUpper, AProc);
end;

procedure TLinkDispatcher.Remove(const ACommand: string);
begin
  FCommands.Remove(ACommand.ToUpper);
end;

function TLinkDispatcher.Contains(const ACommand: string): Boolean;
begin
  Result := FCommands.ContainsKey(ACommand.ToUpper);
end;

function TLinkDispatcher.Execute(const ALink: ILink): Boolean;
var
  LProc: TLinkProc;
begin
  Result := FCommands.TryGetValue(ALink.Command, LProc);
  if Result then
  begin
    LProc(ALink);
    ALink.Handled := True;
  end;
end;
{$ENDREGION}

{$REGION 'TLinkManager'}
threadvar
  /// <summary>현재 스레드의 Execute/Broadcast 중첩 깊이(L-8).</summary>
  GLinkDepth: Integer;

procedure SCLinkModuleUnload(AInstance: THandle);
begin
  TLinkManager.PurgeModule(HMODULE(AInstance));
end;

procedure SCLinkDebugOut(const AText: string);
begin
{$IFDEF MSWINDOWS}
  OutputDebugString(PChar('System.Link: ' + AText));
{$ENDIF}
end;

class constructor TLinkManager.Create;
begin
  // doOwnsValues — 목록은 사전이 만들어 주고 사전이 해제한다.
  FItems := TObjectDictionary<string, TList<ILinkable>>.Create([doOwnsValues]);
  FIndex := TDictionary<Pointer, TEntry>.Create;
  FThreadPolicy := ltpSynchronize;
  FMaxDepth := 16;
  AddModuleUnloadProc(SCLinkModuleUnload);
end;

class destructor TLinkManager.Destroy;
begin
  RemoveModuleUnloadProc(SCLinkModuleUnload);

  { 주의: L-4: 런타임 패키지 앱에서는 이 유닛(FBSystem)이 VCL 보다 <b>먼저</b> 정리된다. 그 뒤에
    VCL 이 남은 폼을 소멸시키며 Unregister 를 부르므로, 먼저 nil 로 만들어 두고 모든 진입점이
    nil 이면 물러서게 한다(열린 폼 5개 전부 AV 였다). }
  var LItems := FItems;
  var LIndex := FIndex;
  FItems := nil;
  FIndex := nil;
  FOnHandlerError := nil;
  LIndex.Free;
  LItems.Free;
end;

class function TLinkManager.NormKey(const AName: string): string;
begin
  Result := AName.ToLower;
end;

class function TLinkManager.InstanceKey(const ALinkable: ILinkable): Pointer;
begin
  { 객체 주소를 키로 쓴다. 인터페이스 포인터는 같은 객체라도 어느 클래스 문맥에서
    캐스트했느냐(파생 클래스가 인터페이스를 다시 구현한 경우)에 따라 달라질 수 있다. }
  var LObj := ALinkable as TObject;
  if LObj <> nil then
    Result := LObj
  else
    Result := Pointer(ALinkable);
end;

class function TLinkManager.OwnerModule(const ALinkable: ILinkable): HMODULE;
begin
  { 업무 화면은 클래스(VMT)가 업무 BPL 안에 있다 — 인터페이스 구현이 FBControls 에 있더라도
    언로드로 사라지는 것은 VMT 쪽이므로 VMT 주소로 모듈을 정한다. }
  var LObj := ALinkable as TObject;
  if LObj <> nil then
    Result := FindHInstance(PPointer(LObj)^)
  else
    Result := FindHInstance(PPointer(PPointer(ALinkable)^)^);
end;

class procedure TLinkManager.Register(const ALinkable: ILinkable);
var
  LList: TList<ILinkable>;
  LEntry: TEntry;
begin
  if (ALinkable = nil) or (FItems = nil) then
  begin
    Exit;
  end;

  var LInst := InstanceKey(ALinkable);
  var LKey := NormKey(ALinkable.LinkName);
  var LModule := OwnerModule(ALinkable);

  System.TMonitor.Enter(FItems);
  try
    { 같은 인스턴스를 두 번 넣지 않는다 — 넣으면 통지가 두 번 간다.
      이름이 바뀐 채 다시 등록되면 옛 키에서 빼고 새 키로 옮긴다(L-9). }
    if FIndex.TryGetValue(LInst, LEntry) then
    begin
      if LEntry.Key = LKey then
      begin
        Exit;
      end;
      RemoveLocked(LInst);
    end;

    if not FItems.TryGetValue(LKey, LList) then
    begin
      LList := TList<ILinkable>.Create;
      FItems.Add(LKey, LList);
    end;
    LList.Add(ALinkable);

    LEntry.Linkable := ALinkable;
    LEntry.Key := LKey;
    LEntry.Module := LModule;
    FIndex.Add(LInst, LEntry);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class procedure TLinkManager.RemoveLocked(AKey: Pointer);
var
  LEntry: TEntry;
  LList: TList<ILinkable>;
begin
  { 호출자가 락을 쥐고 있어야 한다. }
  if not FIndex.TryGetValue(AKey, LEntry) then
  begin
    Exit;
  end;

  { 주의: <b>그 인스턴스만</b> 뺀다. 키를 통째로 지우면 창 하나를 닫을 때 같은 이름의
    <b>살아 있는 형제까지</b> 등록이 사라진다.
    주의: 키는 <b>등록 때의 키</b>다 — 해제 시점의 LinkName(가상)으로 찾으면, 이름이 바뀐
    인스턴스는 옛 키에 죽은 항목으로 남는다(L-9). }
  if FItems.TryGetValue(LEntry.Key, LList) then
  begin
    for var I := LList.Count - 1 downto 0 do
    begin
      if InstanceKey(LList[I]) = AKey then
      begin
        LList.Delete(I);
      end;
    end;
    if LList.Count = 0 then
    begin
      FItems.Remove(LEntry.Key);
    end;
  end;
  FIndex.Remove(AKey);
end;

class procedure TLinkManager.Unregister(const ALinkable: ILinkable);
begin
  if (ALinkable = nil) or (FItems = nil) then
  begin
    Exit;
  end;

  var LInst := InstanceKey(ALinkable);
  System.TMonitor.Enter(FItems);
  try
    RemoveLocked(LInst);
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.PurgeModule(AModule: HMODULE): Integer;
var
  LDoomed: TList<Pointer>;
begin
  Result := 0;
  if (FItems = nil) or (AModule = 0) then
  begin
    Exit;
  end;

  LDoomed := TList<Pointer>.Create;
  try
    System.TMonitor.Enter(FItems);
    try
      for var LPair in FIndex do
      begin
        if LPair.Value.Module = AModule then
        begin
          LDoomed.Add(LPair.Key);
        end;
      end;
      for var LInst in LDoomed do
      begin
        RemoveLocked(LInst);
      end;
      Result := LDoomed.Count;
    finally
      System.TMonitor.Exit(FItems);
    end;
  finally
    LDoomed.Free;
  end;

  if Result > 0 then
  begin
    SCLinkDebugOut(Format(SRes(@SLink_01),
      [GetModuleName(AModule), Result]));
  end;
end;

class function TLinkManager.TryGetLive(AKey: Pointer; out ALinkable: ILinkable): Boolean;
var
  LEntry: TEntry;
begin
  ALinkable := nil;
  if FItems = nil then
  begin
    Exit(False);
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FIndex.TryGetValue(AKey, LEntry);
    if Result then
    begin
      ALinkable := LEntry.Linkable;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.Find(const ALinkName: string): ILinkable;
var
  LList: TList<ILinkable>;
begin
  Result := nil;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    { 여럿이면 <b>가장 최근에 등록된 것</b> — 방금 띄운 창이 대상이 되는 것이 자연스럽다. }
    if FItems.TryGetValue(NormKey(ALinkName), LList) and (LList.Count > 0) then
    begin
      Result := LList[LList.Count - 1];
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.FindAll(const ALinkName: string): TArray<ILinkable>;
var
  LList: TList<ILinkable>;
begin
  Result := nil;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    if FItems.TryGetValue(NormKey(ALinkName), LList) then
    begin
      Result := LList.ToArray;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.NeedMarshal: Boolean;
begin
  Result := TThread.CurrentThread.ThreadID <> MainThreadID;
  if Result then
  begin
    case FThreadPolicy of
      ltpRaise:
        raise ELinkError.Create(SRes(@SLink_02));
      ltpCallerThread:
        Result := False;
    end;
  end;
end;

class procedure TLinkManager.EnterDepth;
begin
  if GLinkDepth >= FMaxDepth then
  begin
    raise ELinkError.CreateFmt(SRes(@SLink_03), [FMaxDepth]);
  end;
  Inc(GLinkDepth);
end;

class procedure TLinkManager.LeaveDepth;
begin
  Dec(GLinkDepth);
end;

class procedure TLinkManager.ReportHandlerError(const ALinkable: ILinkable; const ALink: ILink;
  const AError: Exception);
begin
  if ALink.ErrorCode = 0 then
  begin
    ALink.ErrorCode := SC_LINK_E_HANDLER;
    ALink.ErrorMessage := Format('%s: %s: %s', [ALinkable.LinkName, AError.ClassName, AError.Message]);
  end;

  if Assigned(FOnHandlerError) then
  begin
    try
      FOnHandlerError(ALinkable, ALink, AError);
    except
      // 알림 콜백의 실패가 나머지 수신자 전달을 막지 않게 한다.
    end;
  end
  else
  begin
    SCLinkDebugOut(Format(SRes(@SLink_04),
      [ALinkable.LinkName, ALink.Command, AError.ClassName, AError.Message]));
  end;
end;

class function TLinkManager.Execute(const ALink: ILink): Boolean;
begin
  if NeedMarshal then
  begin
    var LResult := False;
    TThread.Synchronize(nil,
      procedure
      begin
        LResult := DoExecute(ALink);
      end);
    Result := LResult;
  end
  else
  begin
    Result := DoExecute(ALink);
  end;
end;

class function TLinkManager.DoExecute(const ALink: ILink): Boolean;
begin
  var LTarget := Find(ALink.Target);
  Result := LTarget <> nil;
  if Result then
  begin
    EnterDepth;
    try
      LTarget.LinkExecute(ALink);
    finally
      LeaveDepth;
    end;
  end;
end;

class procedure TLinkManager.Broadcast(const ALink: ILink; const AGroupName: string;
  const ASender: ILinkable);
begin
  if NeedMarshal then
  begin
    TThread.Synchronize(nil,
      procedure
      begin
        DoBroadcast(ALink, AGroupName, ASender);
      end);
  end
  else
  begin
    DoBroadcast(ALink, AGroupName, ASender);
  end;
end;

class procedure TLinkManager.DoBroadcast(const ALink: ILink; const AGroupName: string;
  const ASender: ILinkable);
var
  LSnapshot: TArray<Pointer>;
  LLinkable: ILinkable;
begin
  if FItems = nil then
  begin
    Exit;
  end;

  { 주의: L-1: 스냅샷은 <b>객체 주소(키)만</b> 뜬다. 인터페이스 참조로 떠 두면, 앞 수신자의
    핸들러가 뒤 수신자를 Free 했을 때 ①해제된 객체를 호출하고 ②배열이 정리될 때 해제된
    객체에 _Release 까지 부른다(해제된 폼 2개의 LinkExecute 가 그대로 불렸다).
    호출 직전마다 락 안에서 「아직 등록되어 있는가」를 다시 보고, 그때 얻은 참조로 부른다.
    등록 순서는 이름별 목록 순서를 따른다. }
  System.TMonitor.Enter(FItems);
  try
    var LCount := 0;
    for var LList in FItems.Values do
    begin
      Inc(LCount, LList.Count);
    end;

    SetLength(LSnapshot, LCount);
    var LIndex := 0;
    for var LList in FItems.Values do
    begin
      for var LItem in LList do
      begin
        LSnapshot[LIndex] := InstanceKey(LItem);
        Inc(LIndex);
      end;
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;

  var LSenderKey: Pointer := nil;
  if Assigned(ASender) then
  begin
    LSenderKey := InstanceKey(ASender);
  end;

  EnterDepth;
  try
    for var LKey in LSnapshot do
    begin
      { 송신자 자신은 제외.
        주의: 인스턴스를 받았으면 <b>그것으로만</b> 가린다. 이름으로 가리면 같은 폼을 여러 벌
        띄웠을 때 <b>형제 창까지 통째로 빠진다</b> — 이름은 인스턴스를 가리키지 못한다. }
      if (LSenderKey <> nil) and (LKey = LSenderKey) then
      begin
        Continue;
      end;

      if not TryGetLive(LKey, LLinkable) then
      begin
        Continue; // 앞 수신자의 핸들러가 닫았다
      end;

      if (LSenderKey = nil) and (ALink.Source <> '') and SameText(LLinkable.LinkName, ALink.Source) then
      begin
        Continue;
      end;

      if (AGroupName = '') or SameText(LLinkable.GroupName, AGroupName) then
      begin
        { L-5: 수신자 하나의 예외가 나머지 전달을 막지 않게 격리한다. }
        try
          LLinkable.LinkExecute(ALink);
        except
          on E: Exception do
          begin
            ReportHandlerError(LLinkable, ALink, E);
          end;
        end;
      end;
      LLinkable := nil;
    end;
  finally
    LeaveDepth;
  end;
end;

class function TLinkManager.Send(const ATarget, ACommand: string; const AConfigure: TProc<ILink>): ILink;
begin
  Result := TLink.New(ACommand);
  Result.Target := ATarget;

  if Assigned(AConfigure) then
    AConfigure(Result);

  Execute(Result);
end;

class function TLinkManager.Count: Integer;
begin
  Result := 0;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    { 이름 수가 아니라 <b>인스턴스 수</b>다 — 「지금 몇 개가 듣고 있나」가 알고 싶은 값이다. }
    for var LList in FItems.Values do
    begin
      Inc(Result, LList.Count);
    end;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;

class function TLinkManager.NameCount: Integer;
begin
  Result := 0;
  if FItems = nil then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FItems);
  try
    Result := FItems.Count;
  finally
    System.TMonitor.Exit(FItems);
  end;
end;
{$ENDREGION}

end.
