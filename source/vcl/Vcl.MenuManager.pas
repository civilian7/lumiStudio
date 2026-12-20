/// <summary>
///   메뉴 정보 관리자(싱글턴). 메뉴 정의를 JSON 으로 받아 <b>메인 메뉴·툴바·사이드 메뉴</b>가 함께 쓰는 한 벌의
///   정보로 들고 있고, 어느 쪽 항목이 눌리든 같은 경로로 <b>메뉴 정보(<see cref="TMenuInfo"/>)</b> 를 넘겨 준다.
/// </summary>
/// <remarks>
///   <para><b>쓰는 법</b> — 인스턴스를 만들지 않는다:</para>
///   <code>
///   TMenuManager.Instance.LoadFromFile('menus.json');
///   TMenuManager.Instance.OnClick :=
///     procedure(const AInfo: TMenuInfo; ASource: TObject)
///     begin
///       Navigate(AInfo.Id, AInfo.Data);
///     end;
///   TMenuManager.Instance.Handle('file.exit', procedure(const AInfo: TMenuInfo; ASource: TObject)
///     begin
///       Close;
///     end);
///   </code>
///   <para>컨트롤에 거는 것은 <c>Vcl.MenuBinder</c> 가 한다(<c>TMenuManager.Instance.BindMenuBar(Bar)</c> 등).
///   이 유닛은 컨트롤을 모른다 — 컨트롤(<c>TBarItem</c>·<c>TMenuItem</c>·<c>TNavItem</c>)이 이 유닛을 쓰고,
///   항목이 눌리면 자기 <c>MenuId</c> 로 <see cref="TMenuManager.Click"/> 을 부른다.</para>
///   <para><b>JSON 모양</b>:</para>
///   <code>
///   {
///     "main": [
///       { "id": "file", "caption": "파일(&amp;F)", "items": [
///           { "id": "file.open", "caption": "열기", "icon": "folder-open", "shortcut": "Ctrl+O",
///             "hint": "파일을 연다", "screen": "OpenDialog", "roles": ["admin", "user"] },
///           { "type": "separator" },
///           { "id": "file.exit", "caption": "끝내기" } ] } ],
///     "toolbar": [ { "ref": "file.open" }, { "type": "separator" }, { "id": "help", "icon": "help" } ],
///     "side": [ { "type": "group", "caption": "업무", "items": [
///           { "id": "sales", "caption": "영업", "icon": "chart", "badge": "3" } ] } ]
///   }
///   </code>
///   <para>항목 키: <c>id</c> · <c>type</c>(<c>item</c> 기본 / <c>separator</c> / <c>group</c>) · <c>caption</c> ·
///   <c>icon</c> · <c>shortcut</c> · <c>hint</c> · <c>command</c>(명령 이름) · <c>badge</c> · <c>enabled</c> ·
///   <c>visible</c> · <c>checked</c> · <c>tag</c> · <c>items</c>(하위). <b>그 밖의 키는 모두 자유 키-값</b>으로 항목에 보관되어
///   <see cref="TMenuInfo.Data"/> 로 읽는다 — 값은 문자열·숫자·참거짓·배열·객체 무엇이든 되고, 눌렀을 때 그대로 넘어간다
///   (예: <c>"screen": "OpenDialog"</c>, <c>"roles": ["admin"]</c>).
///   <c>{ "ref": "id" }</c> 는 이미 정의된 항목을 가리킨다(정의를 되풀이하지 않고 같은 정보를 다른 곳에 놓는다) —
///   <c>side</c> 와 <c>toolbar</c> 에서만 쓸 수 있고, 가리키는 쪽은 <c>main</c>(<c>toolbar</c> 는 <c>side</c> 도) 에 있어야 한다.</para>
///   <para><b>동작(action)</b>: 자유 키 <c>"action"</c> 이 있으면 눌렀을 때 그 이름으로 등록된 동작이 실행된다
///   (<see cref="TMenuManager.RegisterAction"/>). 기본 제공 — <c>package</c>(패키지의 폼, <c>Vcl.MenuActions</c>),
///   <c>form</c>(exe 에 내장된 폼, 같은 유닛), <c>url</c>(내장 브라우저, <c>Vcl.MenuWebAction</c>), <c>custom</c>(사용자 정의 —
///   <c>"handler": "이름"</c> 으로 등록한 처리기). 동작에 필요한 값은 같은 항목의 자유 키로 적는다.</para>
///   <para>주의: 메인 스레드 전용이다.</para>
/// </remarks>
unit Vcl.MenuManager;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

resourcestring
  SMenuRootNotObject = '메뉴 JSON: 최상위가 객체가 아닙니다.';
  SMenuSectionNotArray = '메뉴 JSON: "%s" 는 배열이어야 합니다.';
  SMenuItemNotObject = '메뉴 JSON: "%s" 의 항목이 객체가 아닙니다.';
  SMenuDuplicateIdFormat = '메뉴 JSON: id "%s" 가 두 번 나옵니다.';
  SMenuRefNotAllowedFormat = '메뉴 JSON: "%s" 에서는 ref 를 쓸 수 없습니다.';
  SMenuRefUnknownFormat = '메뉴 JSON: ref "%s" 가 가리키는 항목이 없습니다.';
  SMenuActionUnknownFormat = '메뉴 "%s": 등록되지 않은 동작 "%s" 입니다.';
  SMenuActionNoHandlerFormat = '메뉴 "%s": action "custom" 에는 등록된 이름의 handler 키가 필요합니다("%s").';
  SMenuUnknownTypeFormat = '메뉴 JSON: 알 수 없는 type "%s" (item, separator, group).';

type
  /// <summary>메뉴 정보를 읽거나 적용할 때의 오류.</summary>
  EMenuError = class(Exception);

  /// <summary>메뉴 항목의 종류.</summary>
  TMenuKind = (
    /// <summary>눌리는 항목(하위가 있으면 하위 메뉴를 연다).</summary>
    mkItem,
    /// <summary>구분선.</summary>
    mkSeparator,
    /// <summary>묶음 머리글(사이드 메뉴의 섹션).</summary>
    mkGroup);

  /// <summary>
  ///   메뉴 한 항목의 정보. 정의(JSON)에서 읽은 값이고, 눌렸을 때 처리기에 그대로 넘어간다.
  ///   <see cref="Enabled"/>·<see cref="Visible"/>·<see cref="Checked"/> 는 관리자의 <c>SetEnabled</c> 등으로 바꾼다.
  /// </summary>
  TMenuInfo = class
  private
    FBadge: string;
    FCaption: string;
    FChecked: Boolean;
    FCommandName: string;
    FData: TJsonObject;
    FEnabled: Boolean;
    FHint: string;
    FIcon: string;
    FId: string;
    FItems: TList<TMenuInfo>;
    FKind: TMenuKind;
    FParent: TMenuInfo;
    FShortcut: string;
    FTag: Integer;
    FVisible: Boolean;
    function GetPath: string;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>자유 키-값에 그 키가 있는지.</summary>
    /// <param name="AKey">키.</param>
    function  Has(const AKey: string): Boolean;
    /// <summary>자유 키-값을 글로 읽는다. 없으면 기본값.</summary>
    /// <param name="AKey">키.</param>
    /// <param name="ADefault">없을 때 돌려줄 값.</param>
    function  Str(const AKey: string; const ADefault: string = ''): string;
    /// <summary>자유 키-값을 정수로 읽는다. 없으면 기본값.</summary>
    /// <param name="AKey">키.</param>
    /// <param name="ADefault">없을 때 돌려줄 값.</param>
    function  Int(const AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>자유 키-값을 참거짓으로 읽는다. 없으면 기본값.</summary>
    /// <param name="AKey">키.</param>
    /// <param name="ADefault">없을 때 돌려줄 값.</param>
    function  Bool(const AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>뱃지 글(알림 개수 등). 사이드 메뉴가 줄 오른쪽에 보인다.</summary>
    property Badge: string read FBadge;
    /// <summary>표시 글.</summary>
    property Caption: string read FCaption;
    /// <summary>체크 표시 여부.</summary>
    property Checked: Boolean read FChecked;
    /// <summary>연결할 명령 이름(<c>TCommandManager</c>). 비면 없다.</summary>
    property CommandName: string read FCommandName;
    /// <summary>
    ///   표준 키(<c>id</c>·<c>caption</c> …) 밖의 <b>자유 키-값</b>. 항상 있다(없으면 빈 객체). 항목이 소유하니 <b>해제하지 않는다</b> —
    ///   다시 읽거나 <c>Clear</c> 하면 사라지므로 오래 쥘 값은 복사한다.
    /// </summary>
    property Data: TJsonObject read FData;
    /// <summary>눌릴 수 있는지.</summary>
    property Enabled: Boolean read FEnabled;
    /// <summary>힌트(툴팁).</summary>
    property Hint: string read FHint;
    /// <summary>SVG 아이콘 이름.</summary>
    property Icon: string read FIcon;
    /// <summary>식별자. 컨트롤 항목의 <c>MenuId</c> 와 같은 값. 구분선·이름 없는 묶음은 빈 문자열.</summary>
    property Id: string read FId;
    /// <summary>하위 항목(정의의 <c>items</c>).</summary>
    property Items: TList<TMenuInfo> read FItems;
    /// <summary>항목의 종류.</summary>
    property Kind: TMenuKind read FKind;
    /// <summary>위 항목. 맨 위 항목은 <c>nil</c>.</summary>
    property Parent: TMenuInfo read FParent;
    /// <summary>맨 위에서 이 항목까지의 id 를 <c>/</c> 로 이은 경로(id 없는 항목은 건너뛴다).</summary>
    property Path: string read GetPath;
    /// <summary>단축키 글(예: <c>Ctrl+O</c>).</summary>
    property Shortcut: string read FShortcut;
    /// <summary>사용자 정수.</summary>
    property Tag: Integer read FTag;
    /// <summary>보이는지.</summary>
    property Visible: Boolean read FVisible;
  end;

  /// <summary>항목이 눌렸을 때 부르는 처리기.</summary>
  /// <param name="AInfo">눌린 항목의 메뉴 정보.</param>
  /// <param name="ASource">누른 컨트롤 항목(<c>TMenuItem</c>·<c>TToolItem</c>·<c>TNavItem</c> …). 없으면 <c>nil</c>.</param>
  TMenuClickHandler = reference to procedure(const AInfo: TMenuInfo; ASource: TObject);

  /// <summary>
  ///   메뉴 정보를 화면에 그리는 쪽이 구현하는 계약 — 정보가 바뀌면 관리자가 알려 준다.
  /// </summary>
  IMenuView = interface
    ['{5F0B2C6E-3A41-4D9B-8E57-1C9D0A7B4E32}']
    /// <summary>정의를 새로 읽었다 — 컨트롤을 다시 만든다.</summary>
    procedure MenuReloaded;
    /// <summary>한 항목의 상태(사용·보임·체크)가 바뀌었다.</summary>
    procedure MenuChanged(const AInfo: TMenuInfo);
  end;

  /// <summary>한 번에 읽어 들인 메뉴 정의 한 벌 — 읽기가 성공한 뒤에야 관리자가 통째로 바꿔 쥔다.</summary>
  TMenuSet = class
  private
    FById: TDictionary<string, TMenuInfo>;
    FMain: TList<TMenuInfo>;
    FSide: TList<TMenuInfo>;
    FStore: TObjectList<TMenuInfo>;
    FToolbar: TList<TMenuInfo>;
  public
    constructor Create;
    destructor Destroy; override;
  end;

  /// <summary>
  ///   메뉴 정보 관리자 — <b>싱글턴</b>. <see cref="Instance"/> 로 쓰고 직접 만들지 않는다.
  /// </summary>
  TMenuManager = class
  strict private
    class var FInstance: TMenuManager;
    class constructor Create;
    class destructor Destroy;
  private
    FClickDepth: Integer;
    FActions: TDictionary<string, TMenuClickHandler>;
    FHandlers: TDictionary<string, TMenuClickHandler>;
    FOnClick: TMenuClickHandler;
    FSet: TMenuSet;
    FVersion: Integer;
    FViews: TList<IMenuView>;
    function  GetDispatching: Boolean;
    function  GetMainItems: TList<TMenuInfo>;
    function  GetSideItems: TList<TMenuInfo>;
    function  GetToolbarItems: TList<TMenuInfo>;
    procedure ChangeState(const AId: string; ASetter: TProc<TMenuInfo>);
    procedure DispatchClick(const AId: string; AInfo: TMenuInfo; ASource: TObject);
    procedure RunAction(const AInfo: TMenuInfo; ASource: TObject);
    procedure NotifyChanged(AInfo: TMenuInfo);
    procedure NotifyReloaded;
    procedure ParseItems(AArray: TJsonArray; AParent: TMenuInfo; ATarget: TList<TMenuInfo>; ASet: TMenuSet;
      const ASection: string; AAllowRef: Boolean);
    function  ParseItem(AObject: TJsonObject; AParent: TMenuInfo; ASet: TMenuSet; const ASection: string;
      AAllowRef: Boolean): TMenuInfo;
    procedure ReadSection(ADoc: TJsonObject; const AName: string; ATarget: TList<TMenuInfo>; ASet: TMenuSet;
      AAllowRef: Boolean);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   메뉴 정의를 JSON 글에서 읽는다. <b>성공했을 때만</b> 기존 정의를 바꾼다 — 읽다가 오류가 나면 이전 것이
    ///   그대로 남는다. 바꾼 뒤 연결된 화면(<see cref="IMenuView"/>)이 다시 만들어진다.
    /// </summary>
    /// <param name="AJson">JSON 글(<c>main</c>·<c>toolbar</c>·<c>side</c> 배열을 가진 객체).</param>
    /// <exception cref="EMenuError">정의가 맞지 않을 때(중복 id·알 수 없는 ref 등).</exception>
    procedure LoadFromJson(const AJson: string);
    /// <summary>JSON 파일(UTF-8)에서 읽는다. 규칙은 <see cref="LoadFromJson"/> 과 같다.</summary>
    /// <param name="AFileName">파일 이름.</param>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>이미 읽은 JSON 객체에서 읽는다. 객체의 수명은 호출자 몫이고, 필요한 값은 복사해 둔다.</summary>
    /// <param name="ADoc">JSON 객체. <c>nil</c> 이면 아무 일도 하지 않는다.</param>
    procedure LoadFromObject(const ADoc: TJsonObject);
    /// <summary>정의를 모두 비우고 화면을 다시 만들게 한다. 처리기(<see cref="Handle"/>)는 그대로 둔다.</summary>
    procedure Clear;

    /// <summary>id 로 항목을 찾는다. 없으면 <c>nil</c>. 대소문자를 가리지 않는다.</summary>
    /// <param name="AId">찾을 id.</param>
    function  Find(const AId: string): TMenuInfo;
    /// <summary>id 로 항목을 찾는다.</summary>
    /// <param name="AId">찾을 id.</param>
    /// <param name="AInfo">찾은 항목. 없으면 <c>nil</c>.</param>
    /// <returns>있으면 <c>True</c>.</returns>
    function  TryFind(const AId: string; out AInfo: TMenuInfo): Boolean;

    /// <summary>
    ///   항목이 눌렸다 — <b>컨트롤 항목이 부른다</b>. 그 id 의 처리기(<see cref="Handle"/>)를 먼저, 이어서
    ///   <see cref="OnClick"/> 을 부른다. 앱 코드가 직접 불러 눌림을 흉내 낼 수도 있다.
    /// </summary>
    /// <param name="AId">눌린 항목의 <c>MenuId</c>.</param>
    /// <param name="ASource">누른 컨트롤 항목. 없으면 <c>nil</c>.</param>
    /// <returns>정의에서 항목을 찾았으면 <c>True</c>. 못 찾으면 아무것도 부르지 않고 <c>False</c>.</returns>
    function  Click(const AId: string; ASource: TObject = nil): Boolean;
    /// <summary>한 id 의 처리기를 건다(이미 있으면 바꾼다). <c>nil</c> 이면 지운다.</summary>
    /// <param name="AId">항목 id.</param>
    /// <param name="AHandler">처리기.</param>
    procedure Handle(const AId: string; const AHandler: TMenuClickHandler);
    /// <summary>
    ///   <b>동작</b>을 등록한다 — 항목의 <c>"action"</c> 키가 <paramref name="AKind"/> 이면 눌렀을 때 실행된다.
    ///   같은 이름을 다시 등록하면 바꿔 쥔다. 이름은 대소문자를 가리지 않는다.
    /// </summary>
    /// <param name="AKind">동작 이름(<c>package</c>·<c>form</c>·<c>url</c>·<c>custom</c> 말고도 앱이 정한 이름).</param>
    /// <param name="AHandler">실행할 처리기. 항목의 모든 자유 키는 <c>AInfo.Data</c> 로 읽는다.</param>
    procedure RegisterAction(const AKind: string; const AHandler: TMenuClickHandler);
    /// <summary>등록한 동작을 뺀다(없으면 아무 일 없다).</summary>
    procedure UnregisterAction(const AKind: string);
    /// <summary>그 이름의 동작이 등록돼 있는지.</summary>
    function  HasAction(const AKind: string): Boolean;

    /// <summary>항목의 사용 여부를 바꾸고 연결된 화면에 알린다.</summary>
    /// <param name="AId">항목 id. 없으면 <c>EMenuError</c>.</param>
    /// <param name="AValue">새 값.</param>
    procedure SetEnabled(const AId: string; AValue: Boolean);
    /// <summary>항목의 보임 여부를 바꾸고 연결된 화면에 알린다.</summary>
    /// <param name="AId">항목 id. 없으면 <c>EMenuError</c>.</param>
    /// <param name="AValue">새 값.</param>
    procedure SetVisible(const AId: string; AValue: Boolean);
    /// <summary>항목의 체크를 바꾸고 연결된 화면에 알린다.</summary>
    /// <param name="AId">항목 id. 없으면 <c>EMenuError</c>.</param>
    /// <param name="AValue">새 값.</param>
    procedure SetChecked(const AId: string; AValue: Boolean);

    /// <summary>화면이 변경 알림을 받도록 등록한다(이미 있으면 무시). 화면은 닫힐 때 <see cref="UnregisterView"/> 한다.</summary>
    /// <param name="AView">알림을 받을 화면.</param>
    procedure RegisterView(const AView: IMenuView);
    /// <summary>알림 등록을 푼다.</summary>
    /// <param name="AView">푸는 화면.</param>
    procedure UnregisterView(const AView: IMenuView);

    /// <summary>
    ///   <b>유일한 인스턴스.</b> 처음 쓸 때가 아니라 유닛이 올라올 때 만들어지고 프로그램이 끝날 때 해제된다.
    /// </summary>
    class property Instance: TMenuManager read FInstance;
    /// <summary>메인 메뉴의 맨 위 항목(정의의 <c>main</c>).</summary>
    property MainItems: TList<TMenuInfo> read GetMainItems;
    /// <summary>툴바 항목(정의의 <c>toolbar</c>). <c>ref</c> 항목은 가리키는 정보를 그대로 담는다.</summary>
    property ToolbarItems: TList<TMenuInfo> read GetToolbarItems;
    /// <summary>사이드 메뉴의 맨 위 항목(정의의 <c>side</c>).</summary>
    property SideItems: TList<TMenuInfo> read GetSideItems;
    /// <summary>모든 항목이 눌릴 때 부르는 처리기(id 별 처리기 다음). 하나만 걸 수 있다.</summary>
    property OnClick: TMenuClickHandler read FOnClick write FOnClick;
    /// <summary>
    ///   처리기를 부르는 중인가. 화면이 컨트롤을 다시 만들 때 보는 값 — <b>눌린 항목이 아직 호출 스택에 있으면</b>
    ///   해제하지 말고 나중으로 미룬다.
    /// </summary>
    property Dispatching: Boolean read GetDispatching;
    /// <summary>정의를 새로 읽을 때마다 1 씩 올라간다.</summary>
    property Version: Integer read FVersion;
  end;

implementation

uses
  System.Lang;

const
  { 항목 정의에서 뜻이 정해진 키 — 이 밖의 키는 자유 키-값(TMenuInfo.Data)이다. }
  StandardKeys: array[0..13] of string = ('id', 'type', 'caption', 'icon', 'shortcut', 'hint', 'command', 'badge',
    'enabled', 'visible', 'checked', 'tag', 'items', 'ref');

{$REGION 'TMenuInfo'}

constructor TMenuInfo.Create;
begin
  inherited Create;

  FEnabled := True;
  FVisible := True;
  FItems := TList<TMenuInfo>.Create;
  FData := TJsonObject.Create;
end;

destructor TMenuInfo.Destroy;
begin
  FItems.Free;
  FData.Free;

  inherited Destroy;
end;

function TMenuInfo.Has(const AKey: string): Boolean;
begin
  Result := FData.Contains(AKey);
end;

function TMenuInfo.Str(const AKey: string; const ADefault: string): string;
begin
  if FData.Contains(AKey) then
  begin
    Result := FData.S[AKey];
  end
  else
  begin
    Result := ADefault;
  end;
end;

function TMenuInfo.Int(const AKey: string; ADefault: Integer): Integer;
begin
  if FData.Contains(AKey) then
  begin
    Result := FData.I[AKey];
  end
  else
  begin
    Result := ADefault;
  end;
end;

function TMenuInfo.Bool(const AKey: string; ADefault: Boolean): Boolean;
begin
  if FData.Contains(AKey) then
  begin
    Result := FData.B[AKey];
  end
  else
  begin
    Result := ADefault;
  end;
end;

function TMenuInfo.GetPath: string;
begin
  if FParent <> nil then
  begin
    Result := FParent.Path;
  end
  else
  begin
    Result := '';
  end;

  if FId = '' then
  begin
    Exit;
  end;

  if Result <> '' then
  begin
    Result := Result + '/';
  end;

  Result := Result + FId;
end;
{$ENDREGION}

{$REGION 'TMenuSet'}

constructor TMenuSet.Create;
begin
  inherited Create;

  FStore := TObjectList<TMenuInfo>.Create(True);
  FById := TDictionary<string, TMenuInfo>.Create;
  FMain := TList<TMenuInfo>.Create;
  FToolbar := TList<TMenuInfo>.Create;
  FSide := TList<TMenuInfo>.Create;
end;

destructor TMenuSet.Destroy;
begin
  FSide.Free;
  FToolbar.Free;
  FMain.Free;
  FById.Free;
  FStore.Free;

  inherited Destroy;
end;
{$ENDREGION}

{$REGION 'TMenuManager'}

class constructor TMenuManager.Create;
begin
  FInstance := TMenuManager.Create;
end;

class destructor TMenuManager.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TMenuManager.Create;
begin
  inherited Create;

  FSet := TMenuSet.Create;
  FHandlers := TDictionary<string, TMenuClickHandler>.Create;
  FActions := TDictionary<string, TMenuClickHandler>.Create;
  FViews := TList<IMenuView>.Create;
end;

destructor TMenuManager.Destroy;
begin
  FViews.Free;
  FActions.Free;
  FHandlers.Free;
  FSet.Free;

  inherited Destroy;
end;

function TMenuManager.GetDispatching: Boolean;
begin
  Result := FClickDepth > 0;
end;

function TMenuManager.GetMainItems: TList<TMenuInfo>;
begin
  Result := FSet.FMain;
end;

function TMenuManager.GetSideItems: TList<TMenuInfo>;
begin
  Result := FSet.FSide;
end;

function TMenuManager.GetToolbarItems: TList<TMenuInfo>;
begin
  Result := FSet.FToolbar;
end;

function TMenuManager.ParseItem(AObject: TJsonObject; AParent: TMenuInfo; ASet: TMenuSet; const ASection: string;
  AAllowRef: Boolean): TMenuInfo;
begin
  if AObject.Contains('ref') then
  begin
    { 가리키기 — 새 정보를 만들지 않고 이미 있는 것을 놓는다. }
    if not AAllowRef then
    begin
      raise EMenuError.Create(SRes(@SMenuRefNotAllowedFormat, [ASection]));
    end;

    if not ASet.FById.TryGetValue(LowerCase(AObject.S['ref']), Result) then
    begin
      raise EMenuError.Create(SRes(@SMenuRefUnknownFormat, [AObject.S['ref']]));
    end;

    Exit;
  end;

  Result := TMenuInfo.Create;
  ASet.FStore.Add(Result);   // 소유는 곧바로 목록에 — 아래에서 오류가 나도 새지 않는다
  Result.FParent := AParent;

  var LType := LowerCase(AObject.S['type']);
  if (LType = '') or (LType = 'item') then
  begin
    Result.FKind := mkItem;
  end
  else if LType = 'separator' then
  begin
    Result.FKind := mkSeparator;
  end
  else if LType = 'group' then
  begin
    Result.FKind := mkGroup;
  end
  else
  begin
    raise EMenuError.Create(SRes(@SMenuUnknownTypeFormat, [AObject.S['type']]));
  end;

  Result.FId := AObject.S['id'];
  if (Result.FId <> '') and (Result.FKind <> mkSeparator) then
  begin
    var LKey := LowerCase(Result.FId);
    if ASet.FById.ContainsKey(LKey) then
    begin
      raise EMenuError.Create(SRes(@SMenuDuplicateIdFormat, [Result.FId]));
    end;

    ASet.FById.Add(LKey, Result);
  end;

  Result.FCaption := AObject.S['caption'];
  Result.FIcon := AObject.S['icon'];
  Result.FShortcut := AObject.S['shortcut'];
  Result.FHint := AObject.S['hint'];
  Result.FCommandName := AObject.S['command'];
  Result.FBadge := AObject.S['badge'];
  Result.FTag := AObject.I['tag'];

  if AObject.Contains('enabled') then
  begin
    Result.FEnabled := AObject.B['enabled'];
  end;

  if AObject.Contains('visible') then
  begin
    Result.FVisible := AObject.B['visible'];
  end;

  Result.FChecked := AObject.B['checked'];

  { 표준 키가 아닌 것은 모두 자유 키-값 — 값의 종류를 그대로 지닌 채 복사하고 표준 키만 걷어 낸다. }
  Result.FData.Free;
  Result.FData := AObject.Clone;
  for var I := 0 to High(StandardKeys) do
  begin
    Result.FData.Remove(StandardKeys[I]);
  end;

  if AObject.Contains('items') then
  begin
    ParseItems(AObject.A['items'], Result, Result.FItems, ASet, ASection, AAllowRef);
  end;
end;

procedure TMenuManager.ParseItems(AArray: TJsonArray; AParent: TMenuInfo; ATarget: TList<TMenuInfo>;
  ASet: TMenuSet; const ASection: string; AAllowRef: Boolean);
begin
  for var I := 0 to AArray.Count - 1 do
  begin
    if AArray.Types[I] <> jdtObject then
    begin
      raise EMenuError.Create(SRes(@SMenuItemNotObject, [ASection]));
    end;

    ATarget.Add(ParseItem(AArray.O[I], AParent, ASet, ASection, AAllowRef));
  end;
end;

procedure TMenuManager.ReadSection(ADoc: TJsonObject; const AName: string; ATarget: TList<TMenuInfo>;
  ASet: TMenuSet; AAllowRef: Boolean);
begin
  if not ADoc.Contains(AName) then
  begin
    Exit;
  end;

  if ADoc.Types[AName] <> jdtArray then
  begin
    raise EMenuError.Create(SRes(@SMenuSectionNotArray, [AName]));
  end;

  ParseItems(ADoc.A[AName], nil, ATarget, ASet, AName, AAllowRef);
end;

procedure TMenuManager.LoadFromObject(const ADoc: TJsonObject);
begin
  if ADoc = nil then
  begin
    Exit;
  end;

  { 새 한 벌에 다 읽은 뒤에야 바꿔 쥔다 — 읽다가 오류가 나면 이전 정의가 그대로다. 순서: main → side → toolbar
    (ref 가 앞선 것을 가리킬 수 있게). }
  var LNew := TMenuSet.Create;
  try
    ReadSection(ADoc, 'main', LNew.FMain, LNew, False);
    ReadSection(ADoc, 'side', LNew.FSide, LNew, True);
    ReadSection(ADoc, 'toolbar', LNew.FToolbar, LNew, True);
  except
    LNew.Free;
    raise;
  end;

  var LOld := FSet;
  FSet := LNew;
  Inc(FVersion);
  LOld.Free;

  NotifyReloaded;
end;

procedure TMenuManager.LoadFromJson(const AJson: string);
begin
  var LDoc := TJsonObject.Parse(AJson);
  try
    if not (LDoc is TJsonObject) then
    begin
      raise EMenuError.Create(SRes(@SMenuRootNotObject));
    end;

    LoadFromObject(TJsonObject(LDoc));
  finally
    LDoc.Free;
  end;
end;

procedure TMenuManager.LoadFromFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    var LDoc := TJsonObject.ParseFromStream(LStream);
    try
      if not (LDoc is TJsonObject) then
      begin
        raise EMenuError.Create(SRes(@SMenuRootNotObject));
      end;

      LoadFromObject(TJsonObject(LDoc));
    finally
      LDoc.Free;
    end;
  finally
    LStream.Free;
  end;
end;

procedure TMenuManager.Clear;
begin
  var LOld := FSet;
  FSet := TMenuSet.Create;
  Inc(FVersion);
  LOld.Free;

  NotifyReloaded;
end;

function TMenuManager.Find(const AId: string): TMenuInfo;
begin
  if not TryFind(AId, Result) then
  begin
    Result := nil;
  end;
end;

function TMenuManager.TryFind(const AId: string; out AInfo: TMenuInfo): Boolean;
begin
  Result := (AId <> '') and FSet.FById.TryGetValue(LowerCase(AId), AInfo);
  if not Result then
  begin
    AInfo := nil;
  end;
end;

function TMenuManager.Click(const AId: string; ASource: TObject): Boolean;
var
  LInfo: TMenuInfo;
begin
  Result := TryFind(AId, LInfo);
  if not Result then
  begin
    Exit;
  end;

  Inc(FClickDepth);
  try
    DispatchClick(AId, LInfo, ASource);
  finally
    Dec(FClickDepth);
  end;
end;

procedure TMenuManager.DispatchClick(const AId: string; AInfo: TMenuInfo; ASource: TObject);
var
  LInfo: TMenuInfo;
  LHandler: TMenuClickHandler;
begin
  LInfo := AInfo;

  { 처리기 안에서 정의를 다시 읽거나 처리기를 바꿔도 되도록 지역 복사로 부른다 — 다시 읽으면 LInfo 가 사라지므로
    그 뒤로는 LInfo 를 만지지 않는다(OnClick 은 이미 쥔 값으로 부른다). }
  var LOnClick := FOnClick;
  if FHandlers.TryGetValue(LowerCase(AId), LHandler) and Assigned(LHandler) then
  begin
    LHandler(LInfo, ASource);
  end;

  { 항목에 "action" 이 있으면 등록된 동작을 실행한다. 처리기(Handle)가 먼저 보고 OnClick 이 마지막으로 본다. }
  if LInfo.Str('action') <> '' then
  begin
    RunAction(LInfo, ASource);
  end;

  if Assigned(LOnClick) then
  begin
    { 이 처리기 앞에서 정의가 바뀌었을 수 있다 — 다시 찾는다. 없어졌으면 부르지 않는다. }
    if TryFind(AId, LInfo) then
    begin
      LOnClick(LInfo, ASource);
    end;
  end;
end;

procedure TMenuManager.RunAction(const AInfo: TMenuInfo; ASource: TObject);
var
  LHandler: TMenuClickHandler;
begin
  var LKind := LowerCase(AInfo.Str('action'));
  var LKey := LKind;

  { 사용자 정의: 처리기 이름은 항목의 handler 키로 정한다. 같은 처리기를 여러 항목이 나눠 쓸 수 있다. }
  if LKind = 'custom' then
  begin
    LKey := LowerCase(AInfo.Str('handler'));
    if (LKey = '') or not FActions.ContainsKey(LKey) then
    begin
      raise EMenuError.Create(SRes(@SMenuActionNoHandlerFormat, [AInfo.Id, AInfo.Str('handler')]));
    end;
  end;

  if not FActions.TryGetValue(LKey, LHandler) or not Assigned(LHandler) then
  begin
    raise EMenuError.Create(SRes(@SMenuActionUnknownFormat, [AInfo.Id, AInfo.Str('action')]));
  end;

  LHandler(AInfo, ASource);
end;

procedure TMenuManager.RegisterAction(const AKind: string; const AHandler: TMenuClickHandler);
begin
  FActions.AddOrSetValue(LowerCase(AKind), AHandler);
end;

procedure TMenuManager.UnregisterAction(const AKind: string);
begin
  FActions.Remove(LowerCase(AKind));
end;

function TMenuManager.HasAction(const AKind: string): Boolean;
begin
  Result := FActions.ContainsKey(LowerCase(AKind));
end;

procedure TMenuManager.Handle(const AId: string; const AHandler: TMenuClickHandler);
begin
  if Assigned(AHandler) then
  begin
    FHandlers.AddOrSetValue(LowerCase(AId), AHandler);
  end
  else
  begin
    FHandlers.Remove(LowerCase(AId));
  end;
end;

procedure TMenuManager.ChangeState(const AId: string; ASetter: TProc<TMenuInfo>);
begin
  var LInfo := Find(AId);
  if LInfo = nil then
  begin
    raise EMenuError.Create(SRes(@SMenuRefUnknownFormat, [AId]));
  end;

  ASetter(LInfo);
  NotifyChanged(LInfo);
end;

procedure TMenuManager.SetEnabled(const AId: string; AValue: Boolean);
begin
  ChangeState(AId,
    procedure(AInfo: TMenuInfo)
    begin
      AInfo.FEnabled := AValue;
    end);
end;

procedure TMenuManager.SetVisible(const AId: string; AValue: Boolean);
begin
  ChangeState(AId,
    procedure(AInfo: TMenuInfo)
    begin
      AInfo.FVisible := AValue;
    end);
end;

procedure TMenuManager.SetChecked(const AId: string; AValue: Boolean);
begin
  ChangeState(AId,
    procedure(AInfo: TMenuInfo)
    begin
      AInfo.FChecked := AValue;
    end);
end;

procedure TMenuManager.RegisterView(const AView: IMenuView);
begin
  if FViews.IndexOf(AView) < 0 then
  begin
    FViews.Add(AView);
  end;
end;

procedure TMenuManager.UnregisterView(const AView: IMenuView);
begin
  FViews.Remove(AView);
end;

procedure TMenuManager.NotifyReloaded;
begin
  { 알림 안에서 화면이 등록을 풀 수 있다 — 복사본을 돈다. }
  var LViews := FViews.ToArray;
  for var I := 0 to Length(LViews) - 1 do
  begin
    LViews[I].MenuReloaded;
  end;
end;

procedure TMenuManager.NotifyChanged(AInfo: TMenuInfo);
begin
  var LViews := FViews.ToArray;
  for var I := 0 to Length(LViews) - 1 do
  begin
    LViews[I].MenuChanged(AInfo);
  end;
end;
{$ENDREGION}

end.
