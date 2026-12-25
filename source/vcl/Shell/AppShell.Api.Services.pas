/// <summary>
///   셸 크롬 서비스 계약 — 명령·메뉴·툴바·상태바·팔레트·설정·테마·알림.
/// </summary>
/// <remarks>
///   <para>확장은 <c>TShell.Get&lt;ICommandServices&gt;</c> 처럼 얻는다. 넣는 메서드는 모두
///   <c>IContribution</c> 을 돌려주고, 확장을 내릴 때 셸이 그 확장의 것을 역순으로 걷는다.</para>
///   <para>주의: VCL 을 쓰지 않는다 — 판·뷰처럼 컨트롤이 필요한 계약은 <c>AppShell.Api.Vcl</c>
///   (vclshell 패키지)에 있다.</para>
///   <para>주의: 판 규칙 — 공개한 GUID·메서드 순서는 바꾸지 않는다. 늘리면 <c>I…2</c>(<c>AppShell.Api</c> 참조).</para>
/// </remarks>
unit AppShell.Api.Services;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Value,
  AppShell.Intf,
  AppShell.Api.Contrib;
{$ENDREGION}

const
  /// <summary>표준 상태 패널 — 문구·명령 힌트(늘어남).</summary>
  STATUS_MESSAGE = 'shell.message';
  /// <summary>표준 상태 패널 — 로그인 사용자·역할.</summary>
  STATUS_USER = 'shell.user';
  /// <summary>표준 상태 패널 — 서버 연결·오프라인.</summary>
  STATUS_SERVER = 'shell.server';
  /// <summary>표준 상태 패널 — 패키지 내려받기·비동기 명령 진행.</summary>
  STATUS_PROGRESS = 'shell.progress';
  /// <summary>표준 상태 패널 — 앱 줌.</summary>
  STATUS_ZOOM = 'shell.zoom';

type
  /// <summary>셸 명령 정의 — 메뉴·툴바·단축키·팔레트가 함께 쓴다.</summary>
  TCommandDef = record
    /// <summary>명령 ID(<c>hello.toggle</c> 처럼 점으로 나눈 이름). 대소문자를 가리지 않는다.</summary>
    Id: string;
    /// <summary>표시 이름.</summary>
    Caption: string;
    /// <summary>SVG 아이콘 레지스트리 이름. 비면 아이콘 없음.</summary>
    Icon: string;
    /// <summary>기본 단축키(<c>Ctrl+Alt+H</c>). 앱·사용자 키와 겹치면 앱·사용자 쪽이 이긴다.</summary>
    Shortcut: string;
    /// <summary>팔레트·키맵 편집기에서 묶는 갈래.</summary>
    Category: string;
    /// <summary>툴팁 설명.</summary>
    Hint: string;
    /// <summary>정의를 만든다.</summary>
    class function Make(const AId, ACaption: string; const AIcon: string = '';
      const AShortcut: string = ''): TCommandDef; static;
  end;

  /// <summary>명령을 실행하고 상태를 답하는 쪽 — 확장이 구현한다.</summary>
  ICommandHandler = interface
    ['{A8EBD2F6-576F-4E30-886D-014C8B6E531E}']
    /// <summary>명령을 실행한다.</summary>
    /// <param name="ACommandId">실행할 명령 ID(한 처리기가 여러 명령을 받을 수 있다).</param>
    /// <param name="AParams">매개변수. 없으면 nil.</param>
    procedure Execute(const ACommandId: string; const AParams: IValue);
    /// <summary>지금 실행할 수 있는가. 유휴마다 불리므로 가볍게 답한다.</summary>
    function  IsEnabled(const ACommandId: string): Boolean;
    /// <summary>켜짐 표시(토글 명령).</summary>
    function  IsChecked(const ACommandId: string): Boolean;
  end;

  /// <summary>클로저로 만드는 명령 처리기.</summary>
  TShellCommandHandler = class(TInterfacedObject, ICommandHandler)
  strict private
    FChecked: TFunc<Boolean>;
    FEnabled: TFunc<Boolean>;
    FExecute: TProc;
  public
    /// <summary>처리기를 만든다.</summary>
    /// <param name="AExecute">실행할 것.</param>
    /// <param name="AEnabled">사용 가능 여부. nil 이면 늘 True.</param>
    /// <param name="AChecked">켜짐 여부. nil 이면 늘 False.</param>
    constructor Create(const AExecute: TProc; const AEnabled: TFunc<Boolean> = nil;
      const AChecked: TFunc<Boolean> = nil);
    /// <summary>생성자에 준 실행 프로시저를 부른다.</summary>
    procedure Execute(const ACommandId: string; const AParams: IValue);
    /// <summary>생성자에 준 판정을 부른다. 없으면 True.</summary>
    function  IsEnabled(const ACommandId: string): Boolean;
    /// <summary>생성자에 준 판정을 부른다. 없으면 False.</summary>
    function  IsChecked(const ACommandId: string): Boolean;
  end;

  /// <summary>명령 목록의 변화를 받는다.</summary>
  ICommandNotifier = interface(INotifier)
    ['{E251FBD3-D858-484E-9562-7300301004FC}']
    /// <summary>명령이 더해졌다.</summary>
    procedure CommandAdded(const ACommandId: string);
    /// <summary>명령이 빠졌다(기여를 되돌림).</summary>
    procedure CommandRemoved(const ACommandId: string);
    /// <summary>명령을 실행하기 직전.</summary>
    procedure BeforeExecute(const ACommandId: string);
    /// <summary>명령을 실행한 뒤(처리기가 예외를 냈어도 부른다).</summary>
    procedure AfterExecute(const ACommandId: string);
  end;

  /// <summary>셸 명령 — 메뉴·툴바·단축키·팔레트가 함께 쓰는 한 벌(떠 있는 창도 같은 것을 쓴다).</summary>
  ICommandServices = interface
    ['{05DC587D-1AD0-4A7C-B914-DCBD5806CA35}']
    /// <summary>명령을 더한다. 같은 ID 가 있으면 나중 것이 이기고, 되돌리면 앞의 것이 돌아온다.</summary>
    function  Add(const ADef: TCommandDef; const AHandler: ICommandHandler): IContribution;
    /// <summary>명령을 실행한다. 없거나 꺼져 있으면(권한 포함) False.</summary>
    function  Execute(const ACommandId: string; const AParams: IValue = nil): Boolean;
    /// <summary>명령 정의를 찾는다.</summary>
    function  Find(const ACommandId: string; out ADef: TCommandDef): Boolean;
    /// <summary>등록된 명령 ID 들.</summary>
    function  Ids: TArray<string>;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: ICommandNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>메뉴 슬롯에 넣는 항목.</summary>
  TMenuContribution = record
    /// <summary>실행할 명령 ID. 구분선이면 비어 있다.</summary>
    CommandId: string;
    /// <summary>표시 이름. 비면 명령의 이름을 쓴다.</summary>
    Caption: string;
    /// <summary>슬롯 안의 정렬 순서(작을수록 앞).</summary>
    Order: Integer;
    /// <summary>같은 그룹 사이에 구분선을 자동으로 넣는다.</summary>
    Group: string;
    /// <summary>구분선인가.</summary>
    IsSeparator: Boolean;
    /// <summary>명령 항목을 만든다.</summary>
    class function ForCommand(const ACommandId: string; AOrder: Integer = 0;
      const AGroup: string = ''): TMenuContribution; static;
    /// <summary>구분선을 만든다.</summary>
    class function Separator(AOrder: Integer = 0): TMenuContribution; static;
  end;

  /// <summary>메뉴 — 확장은 앱이 둔 <b>슬롯</b>에만 넣는다(업무 항목의 자리는 서버가 정한다).</summary>
  IMenuServices = interface
    ['{C732ED96-50EB-4892-9F5F-6F3358A72E87}']
    /// <summary>슬롯에 항목을 넣는다. 없는 슬롯이면 넣지 않고 경고를 남긴 표식을 돌려준다.</summary>
    /// <param name="ASlot">슬롯 경로(<c>view/plugin-slot</c>).</param>
    /// <param name="AItem">넣을 항목.</param>
    function  AddItem(const ASlot: string; const AItem: TMenuContribution): IContribution;
    /// <summary>앱이 둔 슬롯 경로들.</summary>
    function  Slots: TArray<string>;
    /// <summary>메뉴를 다시 짓는다(지연 — 다음 유휴에).</summary>
    procedure Rebuild;
  end;

  /// <summary>툴바 — 밴드와 명령 단추.</summary>
  IToolbarServices = interface
    ['{3AAD5E5A-5041-4B6D-9460-389762E758E2}']
    /// <summary>밴드를 더한다. 같은 ID 가 있으면 그 밴드를 같이 쓴다.</summary>
    function  AddBand(const ABandId, ACaption: string): IContribution;
    /// <summary>밴드에 명령 단추를 더한다.</summary>
    /// <param name="ABandId">넣을 밴드.</param>
    /// <param name="ACommandId">단추가 실행할 명령.</param>
    /// <param name="AOrder">밴드 안 정렬 순서.</param>
    /// <param name="AShowText">아이콘 옆에 글자를 보일지.</param>
    function  AddButton(const ABandId, ACommandId: string; AOrder: Integer = 0;
      AShowText: Boolean = False): IContribution;
    /// <summary>밴드 ID 들.</summary>
    function  Bands: TArray<string>;
  end;

  /// <summary>상태바 — 표준 패널(<c>STATUS_*</c>)과 확장 패널.</summary>
  IStatusServices = interface
    ['{2A694442-4422-4284-BE3F-C67112B31E6A}']
    /// <summary>패널을 더한다.</summary>
    /// <param name="APanelId">패널 ID.</param>
    /// <param name="AAlignment">글자 정렬.</param>
    /// <param name="AWidth">폭(96dpi 논리값). 0 이면 남는 자리를 채운다.</param>
    /// <param name="AMinWidth">최소 폭(96dpi 논리값).</param>
    function  AddPanel(const APanelId: string; AAlignment: TAlignment; AWidth: Integer;
      AMinWidth: Integer = 0): IContribution;
    /// <summary>패널 글자를 바꾼다. 없는 패널이면 아무 일도 하지 않는다.</summary>
    procedure SetText(const APanelId, AText: string);
    /// <summary>패널에 진행 막대를 보인다. <c>AMax</c> 가 0 이면 막대를 감춘다.</summary>
    procedure SetProgress(const APanelId: string; APosition, AMax: Integer);
    /// <summary>패널 ID 들(표준 포함).</summary>
    function  Panels: TArray<string>;
  end;

  /// <summary>명령 팔레트의 항목 하나.</summary>
  TPaletteItem = record
    /// <summary>공급자 안에서 유일한 ID.</summary>
    Id: string;
    /// <summary>표시 이름. 팔레트가 검색어와 견주는 글이다 — 초성('ㅍㅇ')·섞어 쓰기('파ㅇ')·영문 흩어 찾기.</summary>
    Caption: string;
    /// <summary>이름 뒤에 흐리게 보일 설명(코드·경로). 자리가 모자라면 말줄임(…)으로 잘린다.</summary>
    /// <remarks>주의: 보이기만 한다 — 팔레트는 <c>Caption</c> 만 검색어와 견준다.</remarks>
    Detail: string;
    /// <summary>SVG 아이콘 이름.</summary>
    Icon: string;
    /// <summary>항목을 만든다.</summary>
    class function Make(const AId, ACaption: string; const ADetail: string = '';
      const AIcon: string = ''): TPaletteItem; static;
  end;

  /// <summary>팔레트에 항목을 대는 쪽(최근 화면·열린 화면·확장 데이터 등).</summary>
  IPaletteProvider = interface
    ['{920C7136-FE11-47EE-A2D0-3A97BFCCFC3A}']
    /// <summary>갈래 이름 — 항목의 오른쪽에 분류로 보인다.</summary>
    function  Name: string;
    /// <summary>검색어에 맞는 항목. 빈 검색어면 기본 항목.</summary>
    /// <param name="AQuery">사용자가 친 글자.</param>
    /// <param name="AMaxCount">돌려줄 최대 개수.</param>
    /// <remarks>
    ///   주의: 돌려준 항목을 팔레트가 <c>Caption</c> 으로 한 번 더 거른다(초성·흩어 찾기, <c>System.Hangul.HangulFuzzyMatch</c>).
    ///   그러니 여기서 초성을 따로 풀 필요가 없다 — 검색어와 상관없이 후보를 넉넉히 돌려줘도 된다. 반대로
    ///   <c>Detail</c>(코드 등)로만 맞은 항목은 팔레트에 나오지 않는다.
    /// </remarks>
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    /// <summary>항목을 골랐다.</summary>
    procedure Invoke(const AItem: TPaletteItem);
  end;

  /// <summary>명령 팔레트.</summary>
  IPaletteServices = interface
    ['{2A8D2000-5478-4212-AAAF-B1EC59A2F559}']
    /// <summary>공급자를 더한다.</summary>
    function  AddProvider(const AProvider: IPaletteProvider): IContribution;
    /// <summary>팔레트를 띄운다.</summary>
    /// <param name="AQuery">처음 넣어 둘 검색어.</param>
    procedure Show(const AQuery: string = '');
  end;

  /// <summary>설정 — 확장은 자기 절(<c>addon.&lt;id&gt;</c>)만 쓴다.</summary>
  /// <remarks>주의: 개인정보를 넣지 않는다 — 설정 파일은 사용자 폴더에 평문으로 남는다.</remarks>
  ISettingsServices = interface
    ['{DA5C411D-2612-4433-B4AC-E75EF968118D}']
    /// <summary>확장의 설정 절 이름.</summary>
    function  SectionFor(const AAddOnId: string): string;
    /// <summary>문자열 값을 읽는다. 없으면 <c>ADefault</c>.</summary>
    function  ReadString(const ASection, AKey: string; const ADefault: string = ''): string;
    /// <summary>문자열 값을 쓴다.</summary>
    procedure WriteString(const ASection, AKey, AValue: string);
    /// <summary>정수 값을 읽는다. 없거나 정수가 아니면 <c>ADefault</c>.</summary>
    function  ReadInteger(const ASection, AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>정수 값을 쓴다.</summary>
    procedure WriteInteger(const ASection, AKey: string; AValue: Integer);
    /// <summary>참거짓 값을 읽는다. 없으면 <c>ADefault</c>.</summary>
    function  ReadBool(const ASection, AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>참거짓 값을 쓴다.</summary>
    procedure WriteBool(const ASection, AKey: string; AValue: Boolean);
  end;

  /// <summary>테마가 바뀌었음을 받는다.</summary>
  IThemeNotifier = interface(INotifier)
    ['{D9FBB4BC-5377-4988-AF61-2AB2C0870DC5}']
    /// <summary>테마가 바뀌었다(모든 호스트 창에 방송한 뒤).</summary>
    procedure ThemeChanged(const AThemeName: string);
  end;

  /// <summary>테마 — 이름과 색 토큰.</summary>
  IThemeServices = interface
    ['{48EAC767-7CF1-4B43-A930-AA3BFF37FD7D}']
    /// <summary>지금 테마 이름.</summary>
    function  ThemeName: string;
    /// <summary>어두운 테마인가.</summary>
    function  IsDark: Boolean;
    /// <summary>색 토큰(<c>surface</c>·<c>accent</c> …)의 지금 색. 모르는 토큰이면 <c>ADefault</c>.</summary>
    function  Color(const AToken: string; ADefault: TColor): TColor;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IThemeNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>사용자 알림 — 토스트와 화면 위 정보 막대.</summary>
  INotificationServices = interface
    ['{40248E1E-8F3C-45ED-A8F0-678CE1D60E14}']
    /// <summary>토스트를 띄운다.</summary>
    /// <param name="AText">문구.</param>
    /// <param name="AKind">종류.</param>
    /// <param name="ATimeoutMs">자동으로 닫을 시간. 0 이면 셸 기본값.</param>
    procedure Toast(const AText: string; AKind: TNotifyKind = nkInfo; ATimeoutMs: Integer = 0);
    /// <summary>화면 위에 정보 막대를 띄운다. 표식을 되돌리면 닫힌다.</summary>
    /// <param name="AScreenInstance">화면 인스턴스 ID. 0 이면 활성 화면.</param>
    /// <param name="AText">문구.</param>
    /// <param name="AKind">종류.</param>
    /// <param name="AActionCaption">단추 글자. 비면 단추 없음.</param>
    /// <param name="AActionCommand">단추가 실행할 명령 ID.</param>
    function  InfoBar(AScreenInstance: Integer; const AText: string; AKind: TNotifyKind;
      const AActionCaption: string = ''; const AActionCommand: string = ''): IContribution;
  end;

  /// <summary>사이드바 판의 자리.</summary>
  TPageArea = (
    spaLeft,
    spaRight,
    spaBottom
  );

  /// <summary>사이드바 판·설정 페이지 정의(뷰를 만드는 팩토리는 <c>AppShell.Api.Vcl</c>).</summary>
  TPageDef = record
    /// <summary>판 ID. 배치 저장의 키다.</summary>
    Id: string;
    /// <summary>판 제목.</summary>
    Caption: string;
    /// <summary>아이콘 줄(rail)에 보일 SVG 아이콘 이름.</summary>
    Icon: string;
    /// <summary>처음 놓일 자리.</summary>
    Area: TPageArea;
    /// <summary>같은 자리 안의 정렬 순서.</summary>
    Order: Integer;
    /// <summary>정의를 만든다.</summary>
    class function Make(const AId, ACaption, AIcon: string; AArea: TPageArea;
      AOrder: Integer = 0): TPageDef; static;
  end;

implementation

{$REGION 'TCommandDef'}

class function TCommandDef.Make(const AId, ACaption, AIcon, AShortcut: string): TCommandDef;
begin
  Result := Default(TCommandDef);
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Icon := AIcon;
  Result.Shortcut := AShortcut;
end;

{$ENDREGION}

{$REGION 'TShellCommandHandler'}

constructor TShellCommandHandler.Create(const AExecute: TProc; const AEnabled, AChecked: TFunc<Boolean>);
begin
  inherited Create;
  FExecute := AExecute;
  FEnabled := AEnabled;
  FChecked := AChecked;
end;

procedure TShellCommandHandler.Execute(const ACommandId: string; const AParams: IValue);
begin
  if Assigned(FExecute) then
  begin
    FExecute();
  end;
end;

function TShellCommandHandler.IsEnabled(const ACommandId: string): Boolean;
begin
  Result := True;
  if Assigned(FEnabled) then
  begin
    Result := FEnabled();
  end;
end;

function TShellCommandHandler.IsChecked(const ACommandId: string): Boolean;
begin
  Result := False;
  if Assigned(FChecked) then
  begin
    Result := FChecked();
  end;
end;

{$ENDREGION}

{$REGION 'TMenuContribution'}

class function TMenuContribution.ForCommand(const ACommandId: string; AOrder: Integer;
  const AGroup: string): TMenuContribution;
begin
  Result := Default(TMenuContribution);
  Result.CommandId := ACommandId;
  Result.Order := AOrder;
  Result.Group := AGroup;
end;

class function TMenuContribution.Separator(AOrder: Integer): TMenuContribution;
begin
  Result := Default(TMenuContribution);
  Result.Order := AOrder;
  Result.IsSeparator := True;
end;

{$ENDREGION}

{$REGION 'TPaletteItem'}

class function TPaletteItem.Make(const AId, ACaption, ADetail, AIcon: string): TPaletteItem;
begin
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Detail := ADetail;
  Result.Icon := AIcon;
end;

{$ENDREGION}

{$REGION 'TPageDef'}

class function TPageDef.Make(const AId, ACaption, AIcon: string; AArea: TPageArea;
  AOrder: Integer): TPageDef;
begin
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Icon := AIcon;
  Result.Area := AArea;
  Result.Order := AOrder;
end;

{$ENDREGION}

end.
