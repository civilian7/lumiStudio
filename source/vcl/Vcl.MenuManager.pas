/// <summary>
///   Menu information manager (singleton). Takes the menu definition as JSON and holds it as one set of information
///   shared by the <c>main menu, toolbar and side menu</c>; whichever item is clicked, it passes the <c>menu
///   information (<see cref="TMenuInfo"/>)</c> through the same path.
/// </summary>
/// <remarks>
///   <para><c>How to use</c>: do not create an instance:</para>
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
///   <para>Binding to controls is done by <c>Vcl.MenuBinder</c> (<c>TMenuManager.Instance.BindMenuBar(Bar)</c> etc.).
///   This unit does not know controls: controls (<c>TBarItem</c>, <c>TMenuItem</c>, <c>TNavItem</c>) use this unit
///   and call <see cref="TMenuManager.Click"/> with their <c>MenuId</c> when clicked.</para>
///   <para><c>JSON shape</c>:</para>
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
///   <para>Item keys: <c>id</c> · <c>type</c> (<c>item</c> default / <c>separator</c> / <c>group</c>) ·
///   <c>caption</c> · <c>icon</c> · <c>shortcut</c> · <c>hint</c> · <c>command</c> (command name) · <c>badge</c> ·
///   <c>enabled</c> · <c>visible</c> · <c>checked</c> · <c>tag</c> · <c>items</c> (children). <c>All other keys are
///   free key-values</c> kept on the item and read through <see cref="TMenuInfo.Data"/>: values may be strings,
///   numbers, booleans, arrays or objects, and are passed as is when clicked
///   (e.g. <c>"screen": "OpenDialog"</c>, <c>"roles": ["admin"]</c>).
///   <c>{ "ref": "id" }</c> refers to an already defined item (puts the same information elsewhere without repeating
///   the definition): usable only in <c>side</c> and <c>toolbar</c>, and the target must be in <c>main</c>
///   (for <c>toolbar</c>, <c>side</c> too).</para>
///   <para><c>Action</c>: if there is a free key <c>"action"</c>, clicking runs the action registered under that name
///   (<see cref="TMenuManager.RegisterAction"/>). Built in: <c>package</c> (a package form, <c>Vcl.MenuActions</c>),
///   <c>form</c> (a form built into the exe, same unit), <c>url</c> (built-in browser, <c>Vcl.MenuWebAction</c>),
///   <c>custom</c> (user defined: a handler registered with <c>"handler": "name"</c>). Values the action needs are
///   written as free keys of the same item.</para>
///   <para>Warning: main thread only.</para>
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
  /// <summary>Error while reading or applying menu information.</summary>
  EMenuError = class(Exception);

  /// <summary>Kind of menu item.</summary>
  TMenuKind = (
    /// <summary>A clickable item (opens a submenu if it has children).</summary>
    mkItem,
    /// <summary>Separator.</summary>
    mkSeparator,
    /// <summary>Group header (a section of the side menu).</summary>
    mkGroup);

  /// <summary>
  ///   Information of one menu item. The values read from the definition (JSON), passed as is to the handler on click.
  ///   <see cref="Enabled"/>, <see cref="Visible"/> and <see cref="Checked"/> are changed with the manager's
  ///   <c>SetEnabled</c> etc.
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
    /// <summary>Whether the key is in the free key-values.</summary>
    /// <param name="AKey">Key.</param>
    function  Has(const AKey: string): Boolean;
    /// <summary>Reads a free key-value as text. The default value if absent.</summary>
    /// <param name="AKey">Key.</param>
    /// <param name="ADefault">Value to return if absent.</param>
    function  Str(const AKey: string; const ADefault: string = ''): string;
    /// <summary>Reads a free key-value as an integer. The default value if absent.</summary>
    /// <param name="AKey">Key.</param>
    /// <param name="ADefault">Value to return if absent.</param>
    function  Int(const AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>Reads a free key-value as a boolean. The default value if absent.</summary>
    /// <param name="AKey">Key.</param>
    /// <param name="ADefault">Value to return if absent.</param>
    function  Bool(const AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>Badge text (notification count etc.). The side menu shows it at the right of the line.</summary>
    property Badge: string read FBadge;
    /// <summary>Display text.</summary>
    property Caption: string read FCaption;
    /// <summary>Whether checked.</summary>
    property Checked: Boolean read FChecked;
    /// <summary>Name of the command to connect (<c>TCommandManager</c>). Empty means none.</summary>
    property CommandName: string read FCommandName;
    /// <summary>
    ///   <c>Free key-values</c> outside the standard keys (<c>id</c>, <c>caption</c> …). Always present (an empty object
    ///   if none). The item owns it, so <c>do not free it</c>: it disappears on reread or <c>Clear</c>, so copy values
    ///   to keep long.
    /// </summary>
    property Data: TJsonObject read FData;
    /// <summary>Whether it can be clicked.</summary>
    property Enabled: Boolean read FEnabled;
    /// <summary>Hint (tooltip).</summary>
    property Hint: string read FHint;
    /// <summary>SVG icon name.</summary>
    property Icon: string read FIcon;
    /// <summary>Identifier. The same value as the control item's <c>MenuId</c>. An empty string for separators and unnamed
/// groups.</summary>
    property Id: string read FId;
    /// <summary>Child items (the definition's <c>items</c>).</summary>
    property Items: TList<TMenuInfo> read FItems;
    /// <summary>Kind of item.</summary>
    property Kind: TMenuKind read FKind;
    /// <summary>Parent item. <c>nil</c> for top items.</summary>
    property Parent: TMenuInfo read FParent;
    /// <summary>Path of ids from the top to this item joined with <c>/</c> (items without id are skipped).</summary>
    property Path: string read GetPath;
    /// <summary>Shortcut text (e.g. <c>Ctrl+O</c>).</summary>
    property Shortcut: string read FShortcut;
    /// <summary>User integer.</summary>
    property Tag: Integer read FTag;
    /// <summary>Whether visible.</summary>
    property Visible: Boolean read FVisible;
  end;

  /// <summary>Handler called when an item is clicked.</summary>
  /// <param name="AInfo">Menu information of the clicked item.</param>
  /// <param name="ASource">Control item clicked (<c>TMenuItem</c>, <c>TToolItem</c>, <c>TNavItem</c> …). <c>nil</c> if
  /// none.</param>
  TMenuClickHandler = reference to procedure(const AInfo: TMenuInfo; ASource: TObject);

  /// <summary>
  ///   Contract implemented by the side that draws menu information on screen: the manager notifies it when the
  ///   information changes.
  /// </summary>
  IMenuView = interface
    ['{5F0B2C6E-3A41-4D9B-8E57-1C9D0A7B4E32}']
    /// <summary>The definition was reread: rebuild the controls.</summary>
    procedure MenuReloaded;
    /// <summary>The state (enabled, visible, checked) of one item changed.</summary>
    procedure MenuChanged(const AInfo: TMenuInfo);
  end;

  /// <summary>One set of menu definitions read at once: the manager swaps it in wholesale only after reading
/// succeeds.</summary>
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
  ///   Menu information manager: <c>singleton</c>. Use it through <see cref="Instance"/> and do not create it.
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
    ///   Reads the menu definition from JSON text. The existing definition is replaced <c>only on success</c>: if an
    ///   error occurs while reading, the previous one stays. After replacing, connected views
    ///   (<see cref="IMenuView"/>) are rebuilt.
    /// </summary>
    /// <param name="AJson">JSON text (an object with <c>main</c>, <c>toolbar</c>, <c>side</c> arrays).</param>
    /// <exception cref="EMenuError">When the definition is wrong (duplicate id, unknown ref, etc.).</exception>
    procedure LoadFromJson(const AJson: string);
    /// <summary>Reads from a JSON file (UTF-8). The rules are the same as <see cref="LoadFromJson"/>.</summary>
    /// <param name="AFileName">File name.</param>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Reads from an already parsed JSON object. The object's lifetime is the caller's, and needed values are
/// copied.</summary>
    /// <param name="ADoc">JSON object. If <c>nil</c>, nothing happens.</param>
    procedure LoadFromObject(const ADoc: TJsonObject);
    /// <summary>Empties the whole definition and has views rebuilt. Handlers (<see cref="Handle"/>) are kept.</summary>
    procedure Clear;

    /// <summary>Finds an item by id. <c>nil</c> if none. Case-insensitive.</summary>
    /// <param name="AId">id to find.</param>
    function  Find(const AId: string): TMenuInfo;
    /// <summary>Finds an item by id.</summary>
    /// <param name="AId">id to find.</param>
    /// <param name="AInfo">The item found. <c>nil</c> if none.</param>
    /// <returns><c>True</c> if present.</returns>
    function  TryFind(const AId: string; out AInfo: TMenuInfo): Boolean;

    /// <summary>
    ///   An item was clicked: <c>control items call this</c>. Calls that id's handler (<see cref="Handle"/>) first, then
    ///   <see cref="OnClick"/>. App code may also call it directly to simulate a click.
    /// </summary>
    /// <param name="AId"><c>MenuId</c> of the clicked item.</param>
    /// <param name="ASource">Control item clicked. <c>nil</c> if none.</param>
    /// <returns><c>True</c> if the item was found in the definition. Otherwise nothing is called and it returns
    /// <c>False</c>.</returns>
    function  Click(const AId: string; ASource: TObject = nil): Boolean;
    /// <summary>Sets the handler of one id (replaces an existing one). <c>nil</c> removes it.</summary>
    /// <param name="AId">Item id.</param>
    /// <param name="AHandler">Handler.</param>
    procedure Handle(const AId: string; const AHandler: TMenuClickHandler);
    /// <summary>
    ///   Registers an <c>action</c>: runs on click if the item's <c>"action"</c> key is <paramref name="AKind"/>.
    ///   Registering the same name again replaces it. Names are case-insensitive.
    /// </summary>
    /// <param name="AKind">Action name (besides <c>package</c>, <c>form</c>, <c>url</c>, <c>custom</c>, names the app
    /// chooses).</param>
    /// <param name="AHandler">Handler to run. All free keys of the item are read through <c>AInfo.Data</c>.</param>
    procedure RegisterAction(const AKind: string; const AHandler: TMenuClickHandler);
    /// <summary>Removes a registered action (nothing happens if none).</summary>
    procedure UnregisterAction(const AKind: string);
    /// <summary>Whether an action with that name is registered.</summary>
    function  HasAction(const AKind: string): Boolean;

    /// <summary>Changes whether the item is enabled and notifies connected views.</summary>
    /// <param name="AId">Item id. Raises <c>EMenuError</c> if absent.</param>
    /// <param name="AValue">New value.</param>
    procedure SetEnabled(const AId: string; AValue: Boolean);
    /// <summary>Changes whether the item is visible and notifies connected views.</summary>
    /// <param name="AId">Item id. Raises <c>EMenuError</c> if absent.</param>
    /// <param name="AValue">New value.</param>
    procedure SetVisible(const AId: string; AValue: Boolean);
    /// <summary>Changes the item's check and notifies connected views.</summary>
    /// <param name="AId">Item id. Raises <c>EMenuError</c> if absent.</param>
    /// <param name="AValue">New value.</param>
    procedure SetChecked(const AId: string; AValue: Boolean);

    /// <summary>Registers a view to receive change notifications (ignored if already registered). A view calls
/// <see cref="UnregisterView"/> when closing.</summary>
    /// <param name="AView">View to notify.</param>
    procedure RegisterView(const AView: IMenuView);
    /// <summary>Removes the notification registration.</summary>
    /// <param name="AView">View to remove.</param>
    procedure UnregisterView(const AView: IMenuView);

    /// <summary>
    ///   The <c>one and only instance.</c> Created when the unit loads, not on first use, and freed when the program
    ///   ends.
    /// </summary>
    class property Instance: TMenuManager read FInstance;
    /// <summary>Top items of the main menu (the definition's <c>main</c>).</summary>
    property MainItems: TList<TMenuInfo> read GetMainItems;
    /// <summary>Toolbar items (the definition's <c>toolbar</c>). A <c>ref</c> item holds the referenced information as
/// is.</summary>
    property ToolbarItems: TList<TMenuInfo> read GetToolbarItems;
    /// <summary>Top items of the side menu (the definition's <c>side</c>).</summary>
    property SideItems: TList<TMenuInfo> read GetSideItems;
    /// <summary>Handler called when any item is clicked (after the per-id handler). Only one can be set.</summary>
    property OnClick: TMenuClickHandler read FOnClick write FOnClick;
    /// <summary>
    ///   Whether a handler is being called. A value views check when rebuilding controls: <c>if the clicked item is
    ///   still on the call stack</c>, defer freeing it until later.
    /// </summary>
    property Dispatching: Boolean read GetDispatching;
    /// <summary>Increases by 1 each time the definition is reread.</summary>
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
