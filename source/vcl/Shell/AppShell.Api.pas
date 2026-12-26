/// <summary>
///   앱 셸 확장 API 의 뿌리 — 확장·화면 BPL 이 셸 서비스를 찾는 단 하나의 입구.
/// </summary>
/// <remarks>
///   <para>셸 폼이 <c>IShellServices</c> 를 등록하고(<c>RegisterShellServices</c>), 확장은
///   <c>ShellServices</c> 나 <c>TShell.Get&lt;T&gt;</c> 로 서비스를 얻는다.</para>
///   <para>주의: 저장은 rtl 의 <c>TContextRegistry</c> 가 맡는다(프로세스에 하나, GUID 키). 여기에
///   class var 를 두면 런타임 패키지마다 따로 생겨 exe 가 등록한 뿌리를 BPL 이 보지 못한다.</para>
///   <para>주의: <b>판 규칙 — 공개한 인터페이스의 GUID·메서드 순서·서명은 바꾸지 않는다.</b> 늘릴 때는
///   앞 인터페이스를 상속한 <c>I…2</c> 를 새 GUID 로 만들고 <c>SHELL_API_VERSION</c> 을 올린다.
///   확장은 기대하는 판을 <c>TShell.RequireApi</c> 로 확인한다. 이미 나간 BPL 은 옛 vtable 을 그대로
///   부르므로 순서 하나만 바뀌어도 엉뚱한 메서드가 불린다.</para>
///   <para>주의: 메인 스레드 전용이다. 다른 스레드에서 서비스를 찾으면 <c>EShellError</c>.</para>
///   <para>확장이 호스트에 넘기는 것은 인터페이스뿐이다 — 호스트 객체의 이벤트에 메서드 포인터를 대입하는
///   길은 API 에 없다. 그래야 확장 BPL 을 내릴 때 회수할 것이 기여 표식(<c>IContribution</c>)으로 모인다.</para>
/// </remarks>
unit AppShell.Api;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Generics.Collections,
  System.ContextRegistry,
  AppShell.Intf;
{$ENDREGION}

const
  /// <summary>이 API 의 판. 서비스나 <c>I…2</c> 를 더할 때 올린다.</summary>
  SHELL_API_VERSION = 2;

type
  /// <summary>
  ///   셸 서비스의 뿌리 — 서비스 인터페이스를 GUID 로 내준다(IDE ToolsAPI 의 BorlandIDEServices 자리).
  /// </summary>
  IShellServices = interface
    ['{ABCCE41F-9E75-4C79-98EC-52AC7E07B161}']
    /// <summary>호스트가 구현한 API 판(<c>SHELL_API_VERSION</c>).</summary>
    function  ApiVersion: Integer;
    /// <summary>호스트 앱의 판 문자열(표시·로그용).</summary>
    function  HostVersion: string;
    /// <summary>그 서비스를 내준다.</summary>
    /// <param name="IID">서비스 인터페이스의 GUID.</param>
    /// <param name="Svc">찾으면 그 인터페이스(참조 수가 하나 늘어 있다).</param>
    /// <returns>호스트가 그 서비스를 갖고 있으면 True. 모르는 GUID 면 False.</returns>
    function  Supports(const IID: TGUID; out Svc): Boolean;
  end;

  /// <summary>서비스 찾기 도우미 — 인터페이스에는 제네릭 메서드를 둘 수 없어 여기 둔다.</summary>
  TShell = record
  strict private
    class procedure RaiseMissing(AInfo: PTypeInfo); static;
  public
    /// <summary>셸 서비스 <c>T</c> 를 돌려준다. 셸이 없거나 그 서비스가 없으면 <c>EShellError</c>.</summary>
    class function  Get<T: IInterface>: T; static;
    /// <summary>셸 서비스 <c>T</c> 를 찾는다. 셸이 없거나 그 서비스가 없으면 False.</summary>
    class function  TryGet<T: IInterface>(out AService: T): Boolean; static;
    /// <summary>셸 뿌리가 등록되어 있는가.</summary>
    class function  Available: Boolean; static;
    /// <summary>
    ///   호스트가 <c>AVersion</c> 판 이상의 API 를 갖췄는지 본다. 모자라면 <c>EShellError</c> — 확장의
    ///   <c>Initialize</c> 첫 줄에서 부른다(그 확장만 격리된다).
    /// </summary>
    class procedure RequireApi(AVersion: Integer); static;
  end;

  /// <summary>
  ///   GUID → 서비스 표. 호스트(셸 폼)와 시험이 쓰는 <c>IShellServices</c> 의 기본 구현.
  /// </summary>
  /// <remarks>
  ///   주의: 표에 넣은 서비스는 표가 사라질 때까지 붙든다. 셸은 확장을 다 내린 <b>뒤</b>
  ///   <c>UnregisterShellServices</c> 와 <c>Clear</c> 를 부른다.
  /// </remarks>
  TShellServiceTable = class(TInterfacedObject, IShellServices)
  strict private
    FApiVersion: Integer;
    FHostVersion: string;
    FItems: TDictionary<TGUID, IInterface>;
  public
    /// <summary>빈 표를 만든다.</summary>
    /// <param name="AHostVersion">호스트 앱의 판 문자열.</param>
    /// <param name="AApiVersion">알릴 API 판. 시험에서만 바꾼다.</param>
    constructor Create(const AHostVersion: string; AApiVersion: Integer = SHELL_API_VERSION);
    destructor Destroy; override;

    /// <summary>서비스를 넣는다. 같은 GUID 가 있으면 덮어쓴다.</summary>
    /// <param name="AIID">서비스 인터페이스의 GUID. 그 서비스가 이 인터페이스를 구현해야 한다.</param>
    /// <param name="AService">서비스 구현.</param>
    procedure Add(const AIID: TGUID; const AService: IInterface);
    /// <summary>그 GUID 의 서비스를 뺀다. 없으면 아무 일도 하지 않는다.</summary>
    procedure Remove(const AIID: TGUID);
    /// <summary>모든 서비스를 뺀다.</summary>
    procedure Clear;
    /// <summary>들고 있는 서비스 수.</summary>
    function  Count: Integer;

    /// <summary>생성자에 준 API 판.</summary>
    function  ApiVersion: Integer;
    /// <summary>생성자에 준 호스트 판 문자열.</summary>
    function  HostVersion: string;
    /// <summary>표에서 찾아 그 GUID 로 질의한 결과를 준다. 없거나 구현하지 않으면 False.</summary>
    function  Supports(const IID: TGUID; out Svc): Boolean;
  end;

/// <summary>등록된 셸 뿌리. 없으면 <c>EShellError</c>.</summary>
function  ShellServices: IShellServices;
/// <summary>등록된 셸 뿌리를 찾는다. 없으면 False. 메인 스레드가 아니면 <c>EShellError</c>.</summary>
function  TryShellServices(out AServices: IShellServices): Boolean;
/// <summary>셸 뿌리를 등록한다(호스트만 부른다). 이미 있으면 덮어쓴다.</summary>
procedure RegisterShellServices(const AServices: IShellServices);
/// <summary>
///   셸 뿌리 등록을 푼다 — 지금 등록된 것이 <c>AServices</c> 일 때만. 다른 호스트가 덮어썼으면 그대로 둔다.
/// </summary>
procedure UnregisterShellServices(const AServices: IShellServices);
/// <summary>판 협상 — 확장이 요구하는 판을 호스트가 갖췄는가.</summary>
/// <param name="ARequired">확장이 요구하는 판(매니페스트의 <c>api</c>). 1 이상.</param>
/// <param name="AAvailable">호스트가 갖춘 판(<c>IShellServices.ApiVersion</c>).</param>
/// <returns>1 ≤ ARequired ≤ AAvailable 이면 True.</returns>
function  ShellApiCompatible(ARequired, AAvailable: Integer): Boolean;

resourcestring
  SShellApiText1 = 'Shell: 셸 서비스는 메인 스레드에서만 찾는다';
  SShellApiText2 = 'Shell: 셸 서비스가 등록되지 않았다 — 셸 폼이 만들어지기 전이거나 이미 닫혔다';
  SShellApiText3 = 'Shell: 셸에 %s 서비스가 없다';
  SShellApiText4 = 'Shell: API 버전 %d 이 필요한데 호스트는 %d 이다';

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Lang;
{$ENDREGION}

{ 셸 전체의 영어 문구 }
{$embedstr ShellLangEnglish 'lang\en.lang'}

function TryShellServices(out AServices: IShellServices): Boolean;
begin
  AServices := nil;
  if TThread.CurrentThread.ThreadID <> MainThreadID then
  begin
    raise EShellError.Create(SRes(@SShellApiText1));
  end;

  Result := TContextRegistry.TryGet<IShellServices>(AServices);
end;

function ShellServices: IShellServices;
begin
  if not TryShellServices(Result) then
  begin
    raise EShellError.Create(SRes(@SShellApiText2));
  end;
end;

procedure RegisterShellServices(const AServices: IShellServices);
begin
  TContextRegistry.Register<IShellServices>(AServices);
end;

procedure UnregisterShellServices(const AServices: IShellServices);
begin
  TContextRegistry.UnregisterInstance(IShellServices, AServices);
end;

function ShellApiCompatible(ARequired, AAvailable: Integer): Boolean;
begin
  Result := (ARequired >= 1) and (ARequired <= AAvailable);
end;

{$REGION 'TShell'}

class procedure TShell.RaiseMissing(AInfo: PTypeInfo);
begin
  raise EShellError.CreateFmt(SRes(@SShellApiText3), [string(AInfo^.Name)]);
end;

class function TShell.TryGet<T>(out AService: T): Boolean;
var
  LRoot: IShellServices;
begin
  AService := Default(T);
  if not TryShellServices(LRoot) then
  begin
    Exit(False);
  end;

  Result := LRoot.Supports(TContextRegistry.GuidOf<T>, AService);
end;

class function TShell.Get<T>: T;
begin
  if not TryGet<T>(Result) then
  begin
    RaiseMissing(TypeInfo(T));
  end;
end;

class function TShell.Available: Boolean;
var
  LRoot: IShellServices;
begin
  Result := TryShellServices(LRoot);
end;

class procedure TShell.RequireApi(AVersion: Integer);
begin
  var LHas := ShellServices.ApiVersion;
  if not ShellApiCompatible(AVersion, LHas) then
  begin
    raise EShellError.CreateFmt(SRes(@SShellApiText4), [AVersion, LHas]);
  end;
end;

{$ENDREGION}

{$REGION 'TShellServiceTable'}

constructor TShellServiceTable.Create(const AHostVersion: string; AApiVersion: Integer);
begin
  inherited Create;
  FHostVersion := AHostVersion;
  FApiVersion := AApiVersion;
  FItems := TDictionary<TGUID, IInterface>.Create;
end;

destructor TShellServiceTable.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TShellServiceTable.Add(const AIID: TGUID; const AService: IInterface);
begin
  if AService = nil then
  begin
    Remove(AIID);
    Exit;
  end;

  FItems.AddOrSetValue(AIID, AService);
end;

procedure TShellServiceTable.Remove(const AIID: TGUID);
begin
  FItems.Remove(AIID);
end;

procedure TShellServiceTable.Clear;
begin
  FItems.Clear;
end;

function TShellServiceTable.Count: Integer;
begin
  Result := FItems.Count;
end;

function TShellServiceTable.ApiVersion: Integer;
begin
  Result := FApiVersion;
end;

function TShellServiceTable.HostVersion: string;
begin
  Result := FHostVersion;
end;

function TShellServiceTable.Supports(const IID: TGUID; out Svc): Boolean;
var
  LService: IInterface;
begin
  Pointer(Svc) := nil;
  Result := FItems.TryGetValue(IID, LService) and (LService.QueryInterface(IID, Svc) = S_OK);
end;

{$ENDREGION}

var
  ApiResStrings: array[0..3] of TResStringItem;

initialization
  ApiResStrings[0].Res := @SShellApiText1; ApiResStrings[0].Name := 'SShellApiText1';
  ApiResStrings[1].Res := @SShellApiText2; ApiResStrings[1].Name := 'SShellApiText2';
  ApiResStrings[2].Res := @SShellApiText3; ApiResStrings[2].Name := 'SShellApiText3';
  ApiResStrings[3].Res := @SShellApiText4; ApiResStrings[3].Name := 'SShellApiText4';
  RegisterLangStrings('AppShell.Api', ApiResStrings);
  RegisterLangText('en', ShellLangEnglish);

finalization
  UnregisterLangStrings(ApiResStrings);

end.
