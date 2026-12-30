{ Backstage: the screen that covers the whole window when the ribbon's "파일" (File) button is pressed.

  Warning: the difference from an ordinary menu is that it "covers the window". Commands that deal with the document
  itself, such as file open, save, print and options, are better shown by changing the whole screen than by putting a
  small menu on the document: because there is no editing the document during that time.

  The left side is the command column (accent background) and the right side the content panel of the chosen item.
  Items are of two kinds.
    bikPage   : changes the right content panel (info, new, print …)
    bikAction : runs immediately and closes the backstage (save, close …) }
unit Vcl.Backstage;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl: screen readers and UI automation }
{$ENDREGION}

type
  /// <summary>Kind of item in the left column of the backstage.</summary>
  TBackstageItemKind = (
    /// <summary>Changes the right content panel. Set <c>Content</c>.</summary>
    bikPage,
    /// <summary>Runs immediately when pressed and closes the backstage.</summary>
    bikAction,
    /// <summary>Horizontal separator.</summary>
    bikSeparator
  );

  TBackstage = class;

  /// <summary>One item of the backstage left column.</summary>
  TBackstageItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FCommandName: string;
    FContent: TControl;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FKind: TBackstageItemKind;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;

    { Layout result: shared by drawing and hit testing. }
    FBounds: TRect;

    function  GetBackstage: TBackstage;
    procedure SetCaption(const AValue: string);
    procedure SetContent(AValue: TControl);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKind(AValue: TBackstageItemKind);
    procedure SetVisible(AValue: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function GetDisplayName: string; override;
  public
    destructor Destroy; override;
    /// <summary>Sends the click: the handler if there is a separate one, otherwise executes the linked action.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    procedure Assign(ASource: TPersistent); override;

    /// <summary>The backstage this item belongs to.</summary>
    property Backstage: TBackstage read GetBackstage;
    /// <summary>Rectangle it occupied in the last layout.</summary>
    property Bounds: TRect read FBounds;
  published
    /// <summary>Action to link. Caption, enabled, visible, hint, icon and check follow the action, and pressing executes
///   it.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>Name written in the left column.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Command name to link. If set, that command runs when pressed.</summary>
    property CommandName: string read FCommandName write FCommandName;
    /// <summary>
    ///   Control to show on the right for <c>bikPage</c>. Usually one <c>TPanel</c> holding the content is set.
    /// </summary>
    /// <remarks>
    ///   When set, the backstage changes its parent to itself and manages position and visibility: the caller need not
    ///   place it.
    /// </remarks>
    property Content: TControl read FContent write SetContent;
    /// <summary>Whether enabled.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>SVG icon name.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Index in the backstage <c>Images</c>. If set, takes precedence over <see cref="IconName"/>.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Item kind.</summary>
    property Kind: TBackstageItemKind read FKind write SetKind default bikPage;
    /// <summary>Whether visible.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>When pressed.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>Backstage item list.</summary>
  TBackstageItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TBackstageItem;
    procedure SetItem(AIndex: Integer; AValue: TBackstageItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one item.</summary>
    /// <returns>The added item.</returns>
    function Add: TBackstageItem;
    /// <summary>Adds a page item with a content panel.</summary>
    /// <param name="ACaption">Name.</param>
    /// <param name="AIconName">SVG icon name.</param>
    /// <param name="AContent">Control to show on the right (a placeholder is drawn if none).</param>
    /// <returns>The added item.</returns>
    function AddPage(const ACaption, AIconName: string;
      AContent: TControl = nil): TBackstageItem;
    /// <summary>Adds an item that runs immediately when pressed.</summary>
    /// <param name="ACaption">Name.</param>
    /// <param name="AIconName">SVG icon name.</param>
    /// <param name="AOnClick">Handler to run.</param>
    /// <returns>The added item.</returns>
    function AddAction(const ACaption, AIconName: string;
      AOnClick: TNotifyEvent = nil): TBackstageItem;
    /// <summary>Adds a separator.</summary>
    /// <returns>The added item.</returns>
    function AddSeparator: TBackstageItem;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TBackstageItem read GetItem write SetItem; default;
  end;

  /// <summary>When a backstage item is pressed.</summary>
  /// <param name="ASender">The backstage.</param>
  /// <param name="AItem">The pressed item.</param>
  TBackstageItemEvent = procedure(ASender: TObject; AItem: TBackstageItem) of object;

  /// <summary>
  ///   Backstage screen that covers the whole window. The ribbon's "파일" (File) button opens it.
  /// </summary>
  /// <remarks>
  ///   <para>Just put it on the form: normally it is hidden, and on <see cref="Open"/> it spreads as <c>alClient</c>
  ///   and comes to the front.</para>
  ///   <code>
  ///   Backstage.Items.AddPage('정보', 'info', pnlInfo);
  ///   Backstage.Items.AddPage('인쇄', 'report', pnlPrint);
  ///   Backstage.Items.AddSeparator;
  ///   Backstage.Items.AddAction('닫기', 'close', CloseDocClick);
  ///   Ribbon.Backstage := Backstage;   // link to the file button
  ///   </code>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBackstage = class(TCustomControl, IAccessibleControl)
  private
    FActiveIndex: Integer;
    FBackCaption: string;
    FImages: TImageList;
    FItems: TBackstageItems;
    FMenuColor: TColor;
    FMenuWidth: Integer;

    FOnClose: TNotifyEvent;
    FOnOpenChange: TNotifyEvent;
    FOnItemClick: TBackstageItemEvent;

    { Layout and interaction state. }
    FBackRect: TRect;
    FContentRect: TRect;
    FHotBack: Boolean;
    FHotIndex: Integer;
    FLayoutValid: Boolean;

    procedure CMDialogKey(var AMessage: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;

    function  GetActiveItem: TBackstageItem;
    procedure SetActiveIndex(AValue: Integer);
    procedure SetBackCaption(const AValue: string);
    procedure SetImages(AValue: TImageList);
    procedure SetItems(AValue: TBackstageItems);
    procedure SetMenuColor(AValue: TColor);
    procedure SetMenuWidth(AValue: Integer);


    procedure Relayout;
    procedure UpdateContentVisibility;
    procedure ExecuteItem(AItem: TBackstageItem);
    function  IsItemsStored: Boolean;
  protected
    function  FollowsFormFont: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Resize; override;
    function  KeepsFontOffsets: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>
    ///   "The color actually painted" that a control placed on the content panel asks for when filling outside its
    ///   rounded corners.
    /// </summary>
    /// <returns>Background color of the content panel.</returns>
    function  PaintedBgColor: TColor; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Applies the current theme colors again.</summary>
    procedure ApplyTheme; override;

    { IAccessibleControl: exposes the left command column as a list and "back" as a button. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    function  UIACanSelectMultiple: Boolean;

    /// <summary>Spreads the backstage: covers the whole parent and comes to the front.</summary>
    procedure Open;
    /// <summary>Closes the backstage.</summary>
    procedure Close;
    /// <summary>Right after it opens or closes: used by the ribbon that opens it (not written to the form file).</summary>
    property OnOpenChange: TNotifyEvent read FOnOpenChange write FOnOpenChange;
    /// <summary>Makes the layout be recalculated.</summary>
    procedure InvalidateLayout;

    /// <summary>Item index at the coordinate. -1 if none.</summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Item index.</returns>
    function ItemAt(AX, AY: Integer): Integer;

    /// <summary>Currently chosen item.</summary>
    property ActiveItem: TBackstageItem read GetActiveItem;
  published
    /// <summary>Index of the chosen page item.</summary>
    property ActiveIndex: Integer read FActiveIndex write SetActiveIndex default -1;
    /// <summary>Text to write on the back button (empty = arrow only).</summary>
    property BackCaption: string read FBackCaption write SetBackCaption;
    /// <summary>Image list the items reference by <c>ImageIndex</c>.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>Items of the left column.</summary>
    property Items: TBackstageItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Background color of the left column. <c>clNone</c> (default) is the theme accent color.</summary>
    property MenuColor: TColor read FMenuColor write SetMenuColor default clNone;
    /// <summary>Width of the left column (96 DPI logical value). Default 200.</summary>
    property MenuWidth: Integer read FMenuWidth write SetMenuWidth default 200;

    /// <summary>When the backstage closes.</summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    /// <summary>When an item is pressed.</summary>
    property OnItemClick: TBackstageItemEvent read FOnItemClick write FOnItemClick;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property ParentFont;
    /// <summary>
    ///   Not written to the form file: at run time it always starts closed and <c>Open</c> spreads it. At design time
    ///   it is visible for editing, and if that state were saved, the program would start with the backstage open.
    /// </summary>
    property Visible stored False;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.Canvas,
  Vcl.CommandManager,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Ribbon.Theme;    { 'ribbon.backstage.*' 토큰 }
{$ENDREGION}

const
  { 아래 값은 모두 96DPI 기준 논리 픽셀이다. 쓰는 자리에서 CurrentPPI 로 스케일한다. }
  CBACK_H = 58;        // 돌아가기 단추 줄이 차지하는 높이(항목이 시작하는 y)
  CBACK_SZ = 30;       // 돌아가기 동그란 단추 지름
  CITEM_H = 34;        // 항목 한 줄 높이
  CITEM_PAD = 8;       // 항목이 열 좌우로 물러나는 여백
  CSEP_H = 13;         // 구분선이 차지하는 높이
  CICON = 16;          // 항목 아이콘
  CPAD = 16;           // 왼쪽 열 안쪽 여백
  CCONTENT_PAD = 28;   // 내용 판 여백
  CSEL_BAR = 3;        // 선택 항목 왼쪽 강조 막대
  CITEM_RADIUS = 4;    // 항목 상자 모서리

  { UIA 요소 Id 대역. 0 은 '뒤로' 단추, 100 부터가 왼쪽 열의 항목이다. }
  CUIA_BACK = 0;
  CUIA_ITEM = 100;

{$REGION 'TBackstageItem'}
constructor TBackstageItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FEnabled := True;
  FImageIndex := -1;
  FKind := bikPage;
  FVisible := True;
end;

procedure TBackstageItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TBackstageItem) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  var LSrc := TBackstageItem(ASource);

  FCaption := LSrc.FCaption;
  FCommandName := LSrc.FCommandName;
  FEnabled := LSrc.FEnabled;
  FIconName := LSrc.FIconName;
  FImageIndex := LSrc.FImageIndex;
  FKind := LSrc.FKind;
  FVisible := LSrc.FVisible;

  Changed(False);
end;

function TBackstageItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := Format('항목 %d', [Index]);
  end;
end;

function TBackstageItem.GetBackstage: TBackstage;
begin
  Result := nil;

  if (Collection <> nil) and (Collection.Owner is TBackstage) then
  begin
    Result := TBackstage(Collection.Owner);
  end;
end;

procedure TBackstageItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TBackstageItem.SetContent(AValue: TControl);
begin
  if FContent = AValue then
  begin
    Exit;
  end;

  FContent := AValue;

  { 내용 판은 백스테이지가 부모가 되어야 자리·표시를 관리할 수 있다. }
  var LBs := GetBackstage;
  if Assigned(FContent) and Assigned(LBs) then
  begin
    FContent.Parent := LBs;      { 주의: Parent 를 먼저 }
    FContent.Visible := False;

    { 주의: 방향 주의 — 사라질 쪽(FContent)에게 '너 죽을 때 나(LBs)한테 알려라'.
      반대로 쓰면 정작 필요한 통보가 오지 않는다. }
    FContent.FreeNotification(LBs);
  end;

  Changed(False);
end;

procedure TBackstageItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TBackstageItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TBackstageItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TBackstageItem.SetKind(AValue: TBackstageItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TBackstageItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;
{$ENDREGION}

{$REGION 'TBackstageItems'}
constructor TBackstageItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TBackstageItem);
end;

function TBackstageItems.Add: TBackstageItem;
begin
  Result := TBackstageItem(inherited Add);
end;

function TBackstageItems.AddPage(const ACaption, AIconName: string;
  AContent: TControl): TBackstageItem;
begin
  Result := Add;

  BeginUpdate;
  try
    Result.Kind := bikPage;
    Result.Caption := ACaption;
    Result.IconName := AIconName;
    Result.Content := AContent;
  finally
    EndUpdate;
  end;
end;

function TBackstageItems.AddAction(const ACaption, AIconName: string;
  AOnClick: TNotifyEvent): TBackstageItem;
begin
  Result := Add;

  BeginUpdate;
  try
    Result.Kind := bikAction;
    Result.Caption := ACaption;
    Result.IconName := AIconName;
    Result.OnClick := AOnClick;
  finally
    EndUpdate;
  end;
end;

function TBackstageItems.AddSeparator: TBackstageItem;
begin
  Result := Add;
  Result.Kind := bikSeparator;
end;

function TBackstageItems.GetItem(AIndex: Integer): TBackstageItem;
begin
  Result := TBackstageItem(inherited Items[AIndex]);
end;

procedure TBackstageItems.SetItem(AIndex: Integer; AValue: TBackstageItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TBackstageItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  if Owner is TBackstage then
  begin
    TBackstage(Owner).InvalidateLayout;
  end;
end;
{$ENDREGION}

{$REGION 'TBackstage'}
function TBackstage.FollowsFormFont: Boolean;
begin
  { 리본의 것이다 }
  Result := False;
end;

function TBackstage.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TBackstage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FActiveIndex := -1;
  FBackCaption := '';
  FHotIndex := -1;
  FMenuColor := clNone;
  FMenuWidth := 200;

  FItems := TBackstageItems.Create(Self);

  { 주의: 디자이너 초기 크기 — 실행 중에는 Open 이 부모를 꽉 채우므로 이 값이 쓰이지 않지만,
    폼에 떨어뜨린 직후에는 이 크기로 보인다. 0x0 이면 잡을 수도 없어 항목을 편집할 수
    없다. 메뉴 폭(200)이 들어가고도 내용 영역이 남을 만큼 잡는다. }
  Width := 480;
  Height := 320;

  { 평소에는 숨어 있다가 Open 에서 펼쳐진다. 디자인 중에는 보여야 항목과 페이지를 편집한다. }
  Visible := csDesigning in ComponentState;
  TabStop := True;
end;

destructor TBackstage.Destroy;
begin
  { 이미지 목록에 걸어 둔 통보를 먼저 끊는다 — 안 끊으면 나중에 해제된 자신에게 통보가 온다. }
  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
    FImages := nil;
  end;

  FreeAndNil(FItems);

  inherited Destroy;
end;

procedure TBackstage.InvalidateLayout;
begin
  FLayoutValid := False;

  { 파괴 중에는 다시 그리지 않는다 — 컬렉션이 해제되며 Update 를 부르는 경로가 여기로 온다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  Invalidate;
end;

procedure TBackstage.ApplyTheme;
begin
  inherited ApplyTheme;

  InvalidateLayout;
end;

procedure TBackstage.Resize;
begin
  inherited Resize;

  InvalidateLayout;
end;

procedure TBackstage.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FImages then
  begin
    FImages := nil;

    if not (csDestroying in ComponentState) then
    begin
      Invalidate;
    end;
  end;

  { 주의: Destroy 가 FItems 를 해제한 뒤에도 Notification 은 들어온다 — 소유 컴포넌트가
    차례로 죽으며 통보하기 때문이다. 그때 nil 을 훑으면 폼을 닫을 때 AV 가 난다. }
  if not Assigned(FItems) then
  begin
    Exit;
  end;

  { 내용 판이 사라지면 참조를 끊는다(허상 포인터 방지). }
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].FContent = AComponent then
    begin
      FItems[I].FContent := nil;
    end;
  end;
end;

procedure TBackstage.Open;
begin
  { 주의: 백스테이지는 창을 <b>통째로</b> 덮는다 — 리본까지 가린다.
    alClient 는 이미 정렬된 형제(리본은 alTop)가 가져간 자리를 뺀 <b>나머지</b>만 채운다.
    그래서 종전에는 리본 아래쪽만 덮여 리본이 그대로 보였다. 정렬에서 빠져나와
    부모 클라이언트 전체를 차지하고, 네 방향 앵커로 창 크기를 따라가게 한다. }
  if Assigned(Parent) then
  begin
    Align := alNone;
    SetBounds(0, 0, Parent.ClientWidth, Parent.ClientHeight);
    Anchors := [akLeft, akTop, akRight, akBottom];
  end;

  Visible := True;
  BringToFront;

  { 첫 페이지를 골라 둔다 — 빈 화면으로 열리면 무엇을 눌러야 할지 알기 어렵다. }
  if FActiveIndex < 0 then
  begin
    for var I := 0 to FItems.Count - 1 do
    begin
      if FItems[I].Visible and (FItems[I].Kind = bikPage) then
      begin
        ActiveIndex := I;
        Break;
      end;
    end;
  end;

  if Assigned(FOnOpenChange) then
  begin
    FOnOpenChange(Self);
  end;

  InvalidateLayout;

  { 주의: SetFocus 는 SC 컨트롤에서 조용하다 — 못 받는 상황이면 그냥 넘어간다.
    포커스를 받아야 Esc 가 CM_DIALOGKEY 로 들어온다. }
  SetFocus;

  UpdateShownItemActions(Self);
end;

procedure TBackstage.Close;
begin
  if not Visible then
  begin
    Exit;
  end;

  Visible := False;

  if Assigned(FOnOpenChange) then
  begin
    FOnOpenChange(Self);
  end;

  if Assigned(FOnClose) then
  begin
    FOnClose(Self);
  end;
end;

procedure TBackstage.CMDialogKey(var AMessage: TCMDialogKey);
begin
  { Esc 로 닫는다 — 창을 덮는 화면에서 빠져나갈 길은 항상 있어야 한다. }
  if Visible and (AMessage.CharCode = VK_ESCAPE) then
  begin
    Close;
    AMessage.Result := 1;
    Exit;
  end;

  inherited;
end;

function TBackstage.GetActiveItem: TBackstageItem;
begin
  Result := nil;

  if (FActiveIndex >= 0) and (FActiveIndex < FItems.Count) then
  begin
    Result := FItems[FActiveIndex];
  end;
end;

procedure TBackstage.SetActiveIndex(AValue: Integer);
begin
  var LClamped := AValue;

  if (LClamped < -1) or (LClamped > FItems.Count - 1) then
  begin
    LClamped := -1;
  end;

  if FActiveIndex = LClamped then
  begin
    Exit;
  end;

  FActiveIndex := LClamped;
  UpdateContentVisibility;
  Invalidate;
end;

procedure TBackstage.SetBackCaption(const AValue: string);
begin
  if FBackCaption <> AValue then
  begin
    FBackCaption := AValue;
    InvalidateLayout;
  end;
end;

procedure TBackstage.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.RemoveFreeNotification(Self);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(Self);
  end;

  Invalidate;
end;

procedure TBackstage.SetItems(AValue: TBackstageItems);
begin
  FItems.Assign(AValue);
end;

procedure TBackstage.SetMenuColor(AValue: TColor);
begin
  if FMenuColor <> AValue then
  begin
    FMenuColor := AValue;
    Invalidate;
  end;
end;

procedure TBackstage.SetMenuWidth(AValue: Integer);
begin
  var LClamped := EnsureRange(AValue, 100, 400);

  if FMenuWidth <> LClamped then
  begin
    FMenuWidth := LClamped;
    InvalidateLayout;
  end;
end;

procedure TBackstage.Relayout;
begin
  var LW := Sc(FMenuWidth);

  { 주의: 돌아가기는 왼쪽 위의 <b>동그란 화살표 단추</b>다(Word 와 같다). 메뉴 폭
    전체를 클릭 영역으로 두면 위쪽 빈 곳을 눌러도 백스테이지가 닫혀 버린다. }
  var LBackSz := Sc(CBACK_SZ);
  FBackRect := Rect(Sc(CPAD), Sc(CPAD), Sc(CPAD) + LBackSz, Sc(CPAD) + LBackSz);

  FContentRect := Rect(LW, 0, Width, Height);

  var LY := Sc(CBACK_H);

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    LItem.FBounds := TRect.Empty;

    if not LItem.Visible then
    begin
      Continue;
    end;

    if LItem.Kind = bikSeparator then
    begin
      LItem.FBounds := Rect(0, LY, LW, LY + Sc(CSEP_H));
      Inc(LY, Sc(CSEP_H));
      Continue;
    end;

    { 항목은 열 안쪽에 여백을 두고 놓는다 — 선택 상자가 모서리에 붙지 않게. }
    LItem.FBounds := Rect(Sc(CITEM_PAD), LY, LW - Sc(CITEM_PAD), LY + Sc(CITEM_H));
    Inc(LY, Sc(CITEM_H));
  end;

  { 내용 판은 오른쪽 영역 안쪽에 여백을 두고 채운다. }
  for var I := 0 to FItems.Count - 1 do
  begin
    var LC := FItems[I].Content;

    if Assigned(LC) then
    begin
      LC.SetBounds(
        FContentRect.Left + Sc(CCONTENT_PAD),
        FContentRect.Top + Sc(CCONTENT_PAD),
        Max(0, FContentRect.Width - Sc(CCONTENT_PAD) * 2),
        Max(0, FContentRect.Height - Sc(CCONTENT_PAD) * 2));
    end;
  end;

  FLayoutValid := True;
end;

procedure TBackstage.UpdateContentVisibility;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    var LC := FItems[I].Content;

    if Assigned(LC) then
    begin
      LC.Visible := Visible and (I = FActiveIndex);
    end;
  end;
end;

function TBackstage.ItemAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if (LItem.Kind <> bikSeparator) and not LItem.FBounds.IsEmpty and
       LItem.FBounds.Contains(Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

{ --- IAccessibleControl ---------------------------------------------------------

  Id 0 은 '뒤로' 단추, 1 부터가 왼쪽 열의 항목(컬렉션 인덱스 + CUIA_ITEM)이다.
  구분선과 자리를 못 받은 항목은 트리에 내지 않는다. 오른쪽 내용 판의 컨트롤은
  자기 프로바이더로 따로 나오므로 여기서 다루지 않는다. }

function TBackstage.UIARole: TUIARole;
begin
  { 창을 덮는 명령 화면 — 목록형 메뉴로 보고한다. }
  Result := urMenu;
end;

function TBackstage.UIAName: string;
begin
  Result := Hint;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TBackstage.UIAValue: string;
begin
  var LItem := GetActiveItem;

  if Assigned(LItem) then
  begin
    Result := LItem.Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TBackstage.UIASelectionKey: NativeInt;
begin
  Result := FActiveIndex;
end;

function TBackstage.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TBackstage.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBackstage.UIAInvoke;
begin
  { 루트는 Invoke 대상이 아니다. }
end;

function TBackstage.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBackstage.UIAToggle;
begin
  { 루트는 토글 대상이 아니다. }
end;

function TBackstage.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBackstage.UIASetValue(const AValue: string);
begin
  { 값 쓰기 미지원. }
end;

function TBackstage.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TBackstage.UIASelectSelf;
begin
  { 백스테이지 자체는 선택 항목이 아니다. }
end;

function TBackstage.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TBackstage.UIARangeSetValue(const AValue: Double);
begin
  { RangeValue 미지원. }
end;

function TBackstage.UIAExpanded: Boolean;
begin
  Result := Visible;
end;

procedure TBackstage.UIAExpandSelf(const AExpand: Boolean);
begin
  if AExpand then
  begin
    Open;
  end
  else
  begin
    Close;
  end;
end;

function TBackstage.UIACanSelectMultiple: Boolean;
begin
  Result := False;
end;

function TBackstage.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 프로바이더가 메인 스레드에서 부른다 — 값 복사 스냅샷을 돌려준다. }
  Result := nil;

  LList := TList<TUIAElement>.Create;
  try
    if not FBackRect.IsEmpty then
    begin
      var LBackTL := ClientToScreen(FBackRect.TopLeft);
      var LBackBR := ClientToScreen(FBackRect.BottomRight);

      var LBe := Default(TUIAElement);
      LBe.Id := CUIA_BACK;
      LBe.Role := urButton;
      LBe.Name := UIACaptionName(FBackCaption);
      LBe.Bounds := TRect.Create(LBackTL.X, LBackTL.Y, LBackBR.X, LBackBR.Y);
      LBe.Patterns := [upInvoke];
      LBe.Row := -1;
      LBe.Col := -1;
      LBe.Level := -1;
      LBe.ParentId := -1;
      LBe.Enabled := Enabled;
      LList.Add(LBe);
    end;

    for var I := 0 to FItems.Count - 1 do
    begin
      var LItem := FItems[I];

      if not LItem.Visible or (LItem.Kind = bikSeparator) or
         LItem.FBounds.IsEmpty then
      begin
        Continue;
      end;

      var LTopLeft := ClientToScreen(LItem.FBounds.TopLeft);
      var LBotRight := ClientToScreen(LItem.FBounds.BottomRight);

      var LE := Default(TUIAElement);
      LE.Id := CUIA_ITEM + I;
      LE.Name := UIACaptionName(LItem.Caption);
      LE.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := -1;
      LE.ParentId := -1;
      LE.Enabled := LItem.Enabled;

      { 페이지는 고르는 것(선택), 실행형은 누르는 것(Invoke)이다. }
      if LItem.Kind = bikPage then
      begin
        LE.Role := urListItem;
        LE.Patterns := [upSelectionItem, upInvoke];
        LE.Selected := I = FActiveIndex;
      end
      else
      begin
        LE.Role := urMenuItem;
        LE.Patterns := [upInvoke];
      end;

      LList.Add(LE);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TBackstage.UIAElementInvoke(const AId: Integer);
begin
  if AId = CUIA_BACK then
  begin
    Close;
    Exit;
  end;

  var LIdx := AId - CUIA_ITEM;

  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    ExecuteItem(FItems[LIdx]);
  end;
end;

procedure TBackstage.UIAElementSelect(const AId: Integer);
begin
  var LIdx := AId - CUIA_ITEM;

  if (LIdx >= 0) and (LIdx < FItems.Count) and (FItems[LIdx].Kind = bikPage) then
  begin
    ExecuteItem(FItems[LIdx]);
  end;
end;

procedure TBackstage.UIAElementToggle(const AId: Integer);
begin
  { 백스테이지 항목에는 토글이 없다. }
end;

procedure TBackstage.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 백스테이지 항목에는 확장/축소가 없다. }
end;

procedure TBackstage.ExecuteItem(AItem: TBackstageItem);
begin
  if not Assigned(AItem) or not AItem.Enabled then
  begin
    Exit;
  end;

  { 주의: 아래 세 호출은 앱 코드다. 「최근 파일」 항목처럼 누르면 목록을 다시 채우는 항목은 그 안에서 <b>자기 자신이
    해제된다</b>. 필요한 값은 먼저 읽어 두고, 호출 사이마다 항목이 아직 목록에 있는지 본다. }
  var LKind := AItem.Kind;
  var LCommandName := AItem.CommandName;

  { 항목이 아직 이 백스테이지의 목록에 있는가(주소 비교만 — 해제됐을 수 있어 건드리지 않는다). }
  var LStillThere :=
    function: Boolean
    begin
      Result := False;
      for var I := 0 to FItems.Count - 1 do
      begin
        if FItems[I] = AItem then
        begin
          Exit(True);
        end;
      end;
    end;

  if LCommandName <> '' then
  begin
    var LCmd := TCommandManager.Instance.Get(LCommandName);
    if Assigned(LCmd) then
    begin
      LCmd.Execute;
    end;
  end;

  if LStillThere() then
  begin
    AItem.InvokeClick;
  end;

  if LStillThere() and Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AItem);
  end;

  { 주의: 실행형 항목은 누르면 백스테이지를 닫는다 — '저장' 을 누르고도 화면이 그대로면
    저장이 됐는지 알 수 없다. 페이지형은 내용만 바꾸므로 열어 둔다. }
  if LKind = bikAction then
  begin
    Close;
  end;
end;

procedure TBackstage.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited MouseDown(AButton, AShift, AX, AY);

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if FBackRect.Contains(Point(AX, AY)) then
  begin
    Close;
    Exit;
  end;

  var LIdx := ItemAt(AX, AY);
  if LIdx < 0 then
  begin
    Exit;
  end;

  var LItem := FItems[LIdx];

  if LItem.Kind = bikPage then
  begin
    ActiveIndex := LIdx;
  end;

  ExecuteItem(LItem);
end;

procedure TBackstage.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited MouseMove(AShift, AX, AY);

  var LIdx := ItemAt(AX, AY);
  var LBack := FBackRect.Contains(Point(AX, AY));

  if (LIdx = FHotIndex) and (LBack = FHotBack) then
  begin
    Exit;
  end;

  FHotIndex := LIdx;
  FHotBack := LBack;
  Invalidate;
end;

procedure TBackstage.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if (FHotIndex < 0) and not FHotBack then
  begin
    Exit;
  end;

  FHotIndex := -1;
  FHotBack := False;
  Invalidate;
end;

function TBackstage.PaintedBgColor: TColor;
begin
  { 리본과 같은 이유 — Color 를 놔둔 채 테마색을 칠하므로 알려 주어야 한다.
    페이지의 Content 컨트롤은 내용 판(FContentRect) 위에 놓인다. }
  Result := RibbonColor(rcBackstage);
end;

function TBackstage.KeepsFontOffsets: Boolean;
begin
  { 제목은 Font.Size + 12 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TBackstage.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  if not FLayoutValid then
  begin
    Relayout;
    UpdateContentVisibility;
  end;

  { --- 오른쪽 내용 배경 --- }
  D2D.FillRect(FContentRect, RibbonColor(rcBackstage));

  { --- 왼쪽 명령 열 ---
    주의: Word 의 백스테이지 왼쪽 열은 <b>강조색 판이 아니라 앱과 같은 바탕</b>이다.
    강조색으로 칠하면 Office 2013 처럼 보이고, 글자를 흰색으로 강제하게 되어
    테마(다크/라이트)와도 어긋난다. 기본을 중립 바탕으로 두고 세로 경계선만 긋는다. }
  var LMenuW := Sc(FMenuWidth);
  var LMenuBg := FMenuColor;

  if LMenuBg = clNone then
  begin
    LMenuBg := RibbonColor(rcBackstageMenu);
  end;

  D2D.FillRect(Rect(0, 0, LMenuW, Height), LMenuBg);
  D2D.DrawVLine(LMenuW - 1, 0, Height, RibbonColor(rcBackstageSeparator), 0.7, 1.0);

  { 글자색은 테마의 본문색을 쓴다 — 열이 더 이상 강조색 판이 아니다. }
  var LBackFg := RibbonColor(rcBackstageText);

  { 돌아가기 — 동그란 테두리 안에 왼쪽 화살표(Word 와 같다). }
  if FHotBack then
  begin
    D2D.FillEllipse(FBackRect, LBackFg, 0.12);
  end;

  D2D.DrawEllipse(FBackRect, LBackFg, 0.55, 1.0);
  D2D.DrawArrow(FBackRect.CenterPoint.X, FBackRect.CenterPoint.Y,
    adLeft, LBackFg, Sc(5));

  if FBackCaption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    var LTs := D2D.MeasureText(FBackCaption);
    D2D.DrawText(FBackCaption, FBackRect.Right + Sc(10),
      FBackRect.CenterPoint.Y - Round(LTs.cy / 2), LBackFg);
  end;

  { 항목들 }
  D2D.SetFont(Font.Name, Font.Size);

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];

    if LItem.FBounds.IsEmpty then
    begin
      Continue;
    end;

    var LR := LItem.FBounds;

    if LItem.Kind = bikSeparator then
    begin
      D2D.DrawHLine(LR.Left + Sc(6), LR.Right - Sc(6), LR.CenterPoint.Y,
        RibbonColor(rcBackstageSeparator), 1.0, 1.0);
      Continue;
    end;

    var LSelected := (I = FActiveIndex) and (LItem.Kind = bikPage);
    var LFg := LBackFg;
    var LAlpha: Single := 1.0;

    if not LItem.Enabled then
    begin
      LAlpha := 0.45;
    end;

    if LSelected then
    begin
      { 주의: 고른 항목은 <b>테두리 있는 둥근 상자</b>다(Word 와 같다). 열 자체가 중립
        바탕이라 내용 배경색만 칠해서는 표가 나지 않는다.
        왼쪽 강조 막대로 어느 것이 열려 있는지 한 번 더 알린다. }
      { 주의: 포커스가 없으면 강조를 죽인다(Windows 표준) — 그대로 진하면 키보드가 지금 어디로
        가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다 —
        어느 페이지가 열려 있는지는 여전히 읽혀야 한다. }
      var LSelFade: Single := 1.0;
      if not Focused then
      begin
        LSelFade := 0.45;
      end;

      D2D.FillRoundRect(LR, Sc(CITEM_RADIUS), RibbonColor(rcBackstageSelection), 0.12 * LSelFade);
      D2D.DrawRoundRectOutline(LR, Sc(CITEM_RADIUS), RibbonColor(rcBackstageSelection), 0.55 * LSelFade);
      D2D.FillRect(Rect(LR.Left + Sc(1), LR.Top + Sc(4),
        LR.Left + Sc(1) + Sc(CSEL_BAR), LR.Bottom - Sc(4)), RibbonColor(rcBackstageSelection), LSelFade);

      { 키보드 커서 — 지금 열려 있는 항목을 점선으로 두른다. Focused 일 때만. }
      if Focused then
      begin
        D2D.DrawFocusRect(Rect(LR.Left + Sc(2), LR.Top + Sc(2),
          LR.Right - Sc(2), LR.Bottom - Sc(2)), LFg, 0.55);
      end;
    end
    else
    if (I = FHotIndex) and LItem.Enabled then
    begin
      D2D.FillRoundRect(LR, Sc(CITEM_RADIUS), LBackFg, 0.10);
    end;

    { 주의: 아이콘이 있는 항목과 없는 항목이 섞여도 글자는 같은 세로선에서 시작해야 한다
      (Word 도 아래쪽 '정보/저장/인쇄' 는 아이콘 없이 같은 열에 맞춰져 있다). }
    var LIcon := ItemIcon(FImages, LItem.ImageIndex, LItem.IconName);
    var LSz := Sc(CICON);
    var LIconX := LR.Left + Sc(CPAD) - Sc(CITEM_PAD);
    var LTextX := LIconX + LSz + Sc(10);

    if Assigned(LIcon) then
    begin
      LIcon.Draw(D2D, LIconX, LR.Top + (LR.Height - LSz) div 2, LSz, LFg, LAlpha);
    end;

    if LItem.Caption <> '' then
    begin
      var LTs := D2D.MeasureText(LItem.Caption);
      D2D.DrawText(LItem.Caption, LTextX,
        LR.Top + (LR.Height - Round(LTs.cy)) div 2, LFg, LAlpha);
    end;
  end;

  { --- 내용 판이 없는 페이지는 제목만 크게 적어 자리를 알린다. --- }
  var LActive := GetActiveItem;

  if Assigned(LActive) and not Assigned(LActive.Content) and (LActive.Caption <> '') then
  begin
    D2D.SetFont(Font.Name, Font.Size + 12, True);
    D2D.DrawText(LActive.Caption,
      FContentRect.Left + Sc(CCONTENT_PAD),
      FContentRect.Top + Sc(CCONTENT_PAD), RibbonColor(rcBackstageText));
  end;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 나오지 않는다. }
end;
{$ENDREGION}

{$REGION 'TBackstageItem (Action)'}
function TBackstageItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TBackstageItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TBackstageItem.ActionShownOn: TControl;
begin
  Result := GetBackstage;
end;

procedure TBackstageItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if icCaption in LAct.Changes then
    Caption := LAct.Caption;
  if icEnabled in LAct.Changes then
    Enabled := LAct.Enabled;
  if icVisible in LAct.Changes then
    Visible := LAct.Visible;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TBackstageItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TBackstageItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

end.
