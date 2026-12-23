/// <summary>
///   확장 진입점 — 확장 BPL 은 <c>IAddOn</c> 클래스를 <c>TAddOns.Register</c> 로 알리기만 한다.
/// </summary>
/// <remarks>
///   <para>확장 유닛의 모양:</para>
///   <code>initialization
///     TAddOns.Register(THelloAddOn);
///   finalization
///     TAddOns.Unregister(THelloAddOn);</code>
///   <para>셸의 확장 관리자(<c>TAddOnManager</c>)가 BPL 을 실은 뒤 그 모듈의 클래스를 찾아 만들고
///   <c>Initialize</c> 를 부른다. 내릴 때는 그 모듈의 화면 닫기 → <c>Finalize</c> → 그 확장의 기여를 역순으로 <c>Revoke</c>
///   → 알림 해제 → 대기 작업 버림 → 소유 뿌리 해제 → 등록 해제 → 인스턴스 놓기 → 잔여물 검사 → 내리기 차례다.</para>
///   <para>주의: <c>initialization</c> 에서는 <b>등록만</b> 한다. 그때는 셸이 확장을 받을 준비가 안 됐다.</para>
/// </remarks>
unit AppShell.Api.AddOn;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  AppShell.Api,
  AppShell.Api.Packages;
{$ENDREGION}

type
  /// <summary>셸이 확장에 건네는 문맥.</summary>
  IAddOnContext = interface
    ['{D8C5E634-5387-40BC-9617-FE5FDF37437B}']
    /// <summary>셸 서비스 뿌리.</summary>
    function  Services: IShellServices;
    /// <summary>이 확장의 ID(매니페스트의 <c>id</c>).</summary>
    function  AddOnId: string;
    /// <summary>
    ///   확장이 만드는 컴포넌트의 주인. 셸이 확장을 내릴 때 해제한다 — 확장은 여기에 매단 것을 따로 풀 필요가 없다.
    /// </summary>
    function  Owner: TComponent;
    /// <summary>메인 스레드 유휴에 할 일을 넣는다. 확장을 내리면 아직 돌지 않은 것은 버린다.</summary>
    procedure Queue(const AProc: TProc);
    /// <summary>확장 이름을 붙여 로그를 남긴다.</summary>
    procedure Log(const AText: string);
    /// <summary>이 확장의 설정 절 이름(<c>addon.&lt;id&gt;</c>).</summary>
    function  SettingsSection: string;
  end;

  /// <summary>확장 하나.</summary>
  IAddOn = interface
    ['{2B63AA86-F8A8-4D21-915A-E383566BF79C}']
    /// <summary>확장 ID — 매니페스트의 <c>id</c> 와 같아야 한다.</summary>
    function  Id: string;
    /// <summary>
    ///   셸에 기여를 넣는다. 셸이 이 확장의 문맥(<c>TAddOnScope</c>) 안에서 부르므로 넣은 것은 모두 이 확장에
    ///   붙는다. 예외를 내면 이 확장만 격리된다.
    /// </summary>
    procedure Initialize(const ACtx: IAddOnContext);
    /// <summary>내리기 직전 — 확장이 따로 붙든 것을 놓는다. 기여는 셸이 걷는다.</summary>
    procedure Finalize;
  end;

  /// <summary>확장 클래스의 바탕 — 가상 생성자로 셸이 클래스 참조만으로 만든다.</summary>
  TAddOn = class(TInterfacedObject, IAddOn)
  public
    /// <summary>셸이 부르는 생성자. 여기서는 셸 서비스를 만지지 않는다(<c>Initialize</c> 에서).</summary>
    constructor Create; virtual;
    /// <summary>확장 ID.</summary>
    function  Id: string; virtual; abstract;
    /// <summary>기여를 넣는다. 기본은 아무 일도 하지 않는다.</summary>
    procedure Initialize(const ACtx: IAddOnContext); virtual;
    /// <summary>붙든 것을 놓는다. 기본은 아무 일도 하지 않는다.</summary>
    procedure Finalize; virtual;
  end;

  /// <summary>확장 클래스 참조.</summary>
  TAddOnClass = class of TAddOn;

  /// <summary>
  ///   확장 관리자가 확장을 내릴 때 호스트 창들에 묻는 쪽 — 워크스페이스(떠 있는 창 포함)가 구현해
  ///   <c>IAddOnServices2.AddHostLink</c> 로 건다.
  /// </summary>
  IAddOnHostLink = interface
    ['{0C8F0B7D-5B0A-4E0F-9D5C-6F27B1E5A3C4}']
    /// <summary>
    ///   그 모듈이 내놓은 화면을 모든 호스트에서 닫는다(<c>CanClose</c>·상태 저장을 거친다).
    /// </summary>
    /// <param name="AModule">내릴 BPL 의 모듈 핸들.</param>
    /// <param name="AAddOnId">내릴 확장 ID.</param>
    /// <returns>모두 닫았으면 True. 하나라도 닫기를 거절했으면 False — 관리자는 내리지 않는다.</returns>
    function  CloseModuleScreens(AModule: HMODULE; const AAddOnId: string): Boolean;
    /// <summary>잔여물 검사에 넘길 뿌리(호스트 창들). 셸 폼은 관리자가 이미 넣는다.</summary>
    function  HostRoots: TArray<TComponent>;
  end;

  /// <summary>
  ///   확장 목록·상태에 켜기·끄기, 요청으로 싣기·내리기, 서버 배포 확장 받기를 더한 판.
  /// </summary>
  /// <remarks>
  ///   주의: 메인 스레드 전용이다. 싣고 내리는 일은 그 자리에서 끝난다(비동기가 아니다).
  /// </remarks>
  IAddOnServices2 = interface(IAddOnServices)
    ['{3E1A7C52-9F4B-4D8E-A6C1-0B5D27E9F318}']
    /// <summary>켜져 있는가(설정에 남은 값. 처음 보는 확장은 켜져 있다).</summary>
    function  IsEnabled(const AId: string): Boolean;
    /// <summary>켜거나 끄고 설정에 남긴다 — 켜면 싣고, 끄면 내린다.</summary>
    /// <returns>요청한 상태에 이르렀으면 True(끄기는 내리지 못해도 다음 실행에 빠지므로 True).</returns>
    function  SetEnabled(const AId: string; AEnabled: Boolean): Boolean;
    /// <summary>싣는다. 이미 실렸으면 True. 꺼져 있거나 검사에 걸리면 False(사유는 <c>Info.Message</c>).</summary>
    function  Load(const AId: string): Boolean;
    /// <summary>내린다. 실려 있지 않으면 True. 화면이 닫기를 거절했거나 잔여물이 남으면 False.</summary>
    function  Unload(const AId: string): Boolean;
    /// <summary>내렸다가 다시 싣는다(폴더의 새 BPL 을 읽는다).</summary>
    function  Reload(const AId: string): Boolean;
    /// <summary>
    ///   서버가 내려준 확장(패키지 종류 <c>addon</c>) 폴더를 목록에 올리고 싣는다. 패키지 관리자가 부른다.
    /// </summary>
    /// <param name="AFolder"><c>manifest.json</c> 과 진입 BPL 이 든 폴더(설치된 판 폴더).</param>
    /// <param name="AVerifiedKeyId">
    ///   패키지 관리자가 서명 봉투와 파일 해시를 확인한 키 ID. 비어 있으면 서명이 없는 것으로 보고 거절한다.
    /// </param>
    /// <param name="AId">읽은 확장 ID.</param>
    /// <returns>실었으면 True.</returns>
    function  AddDelivered(const AFolder, AVerifiedKeyId: string; out AId: string): Boolean;
    /// <summary>서버 배포 확장을 내리고 목록에서 뺀다(패키지를 지우기 전에).</summary>
    function  RemoveDelivered(const AId: string): Boolean;
    /// <summary>호스트 창 연결을 건다 — 내릴 때 화면 닫기와 잔여물 뿌리를 묻는다.</summary>
    function  AddHostLink(const ALink: IAddOnHostLink): Integer;
    /// <summary>그 번호의 연결을 푼다.</summary>
    procedure RemoveHostLink(AIndex: Integer);
  end;

  /// <summary>등록 하나 — 클래스와 그 클래스가 든 모듈.</summary>
  TAddOnRegistration = record
    /// <summary>확장 클래스.</summary>
    AddOnClass: TAddOnClass;
    /// <summary>그 클래스가 든 모듈(BPL·exe).</summary>
    Module: HMODULE;
  end;

  /// <summary>
  ///   확장 클래스 등록부. 등록에 모듈이 붙어, 관리자는 막 실은 BPL 의 확장만 골라 만든다.
  /// </summary>
  /// <remarks>
  ///   주의: 저장은 이 유닛의 전역 하나다 — appshell 패키지에 있으므로 프로세스에 하나다(제네릭 class var 가
  ///   아니다). 모듈이 내려가면 그 모듈의 등록이 저절로 빠진다.
  /// </remarks>
  TAddOns = record
  public
    /// <summary>확장 클래스를 등록한다. 이미 있으면 아무 일도 하지 않는다.</summary>
    class procedure Register(AClass: TAddOnClass); static;
    /// <summary>등록을 푼다. 없으면 아무 일도 하지 않는다.</summary>
    class procedure Unregister(AClass: TAddOnClass); static;
    /// <summary>모든 등록(등록한 차례).</summary>
    class function  Registrations: TArray<TAddOnRegistration>; static;
    /// <summary>그 모듈에 든 확장 클래스들(등록한 차례).</summary>
    class function  FindByModule(AModule: HMODULE): TArray<TAddOnClass>; static;
    /// <summary>등록 수.</summary>
    class function  Count: Integer; static;
    /// <summary>그 모듈의 등록을 모두 빼고 그 수를 돌려준다(모듈을 내릴 때 저절로 불린다).</summary>
    class function  PurgeModule(AModule: HMODULE): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

var
  GAddOns: TList<TAddOnRegistration> = nil;

procedure AddOnsModuleUnload(AInstance: THandle);
begin
  TAddOns.PurgeModule(HMODULE(AInstance));
end;

{$REGION 'TAddOn'}

constructor TAddOn.Create;
begin
  inherited Create;
end;

procedure TAddOn.Initialize(const ACtx: IAddOnContext);
begin
  // 기본 확장은 넣는 것이 없다.
end;

procedure TAddOn.Finalize;
begin
  // 기본 확장은 붙든 것이 없다.
end;

{$ENDREGION}

{$REGION 'TAddOns'}

class procedure TAddOns.Register(AClass: TAddOnClass);
var
  LReg: TAddOnRegistration;
begin
  if (GAddOns = nil) or (AClass = nil) then
  begin
    Exit;
  end;

  for var LItem in GAddOns do
  begin
    if LItem.AddOnClass = AClass then
    begin
      Exit;
    end;
  end;

  LReg.AddOnClass := AClass;
  LReg.Module := FindClassHInstance(AClass);
  GAddOns.Add(LReg);
end;

class procedure TAddOns.Unregister(AClass: TAddOnClass);
begin
  if GAddOns = nil then
  begin
    Exit;
  end;

  for var I := GAddOns.Count - 1 downto 0 do
  begin
    if GAddOns[I].AddOnClass = AClass then
    begin
      GAddOns.Delete(I);
    end;
  end;
end;

class function TAddOns.Registrations: TArray<TAddOnRegistration>;
begin
  Result := nil;
  if GAddOns <> nil then
  begin
    Result := GAddOns.ToArray;
  end;
end;

class function TAddOns.FindByModule(AModule: HMODULE): TArray<TAddOnClass>;
begin
  Result := nil;
  if GAddOns = nil then
  begin
    Exit;
  end;

  for var LItem in GAddOns do
  begin
    if LItem.Module = AModule then
    begin
      Result := Result + [LItem.AddOnClass];
    end;
  end;
end;

class function TAddOns.Count: Integer;
begin
  Result := 0;
  if GAddOns <> nil then
  begin
    Result := GAddOns.Count;
  end;
end;

class function TAddOns.PurgeModule(AModule: HMODULE): Integer;
begin
  Result := 0;
  if (GAddOns = nil) or (AModule = 0) then
  begin
    Exit;
  end;

  for var I := GAddOns.Count - 1 downto 0 do
  begin
    if GAddOns[I].Module = AModule then
    begin
      GAddOns.Delete(I);
      Inc(Result);
    end;
  end;
end;

{$ENDREGION}

initialization
  GAddOns := TList<TAddOnRegistration>.Create;
  AddModuleUnloadProc(AddOnsModuleUnload);

finalization
  RemoveModuleUnloadProc(AddOnsModuleUnload);
  FreeAndNil(GAddOns);

end.
