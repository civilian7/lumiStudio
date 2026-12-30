/// <summary>
///   Button group control. Visually joins several buttons into a group.
///   Supports action (independent), single toggle and multiple toggle modes.
/// </summary>
unit Vcl.ButtonGroup;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  TButtonGroup = class;

  /// <summary>
  ///   Button group behavior mode
  /// </summary>
  TButtonGroupMode = (
    bgmActions,      // Independent actions: no selected state, each raises OnItemClick
    bgmSingleToggle, // Single-selection toggle
    bgmMultiToggle   // Multiple-selection toggle
  );

  /// <summary>
  ///   Button group orientation
  /// </summary>
  TButtonGroupOrientation = (
    bgoHorizontal,
    bgoVertical
  );

  /// <summary>
  ///   Button group item
  /// </summary>
  TButtonGroupItem = class(TCollectionItem)
  private
    FCaption: string;
    FDown: Boolean;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FTag: NativeInt;

    procedure SetCaption(const AValue: string);
    procedure SetDown(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>
    ///   Button text
    /// </summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Pressed (selected) state in toggle mode
    /// </summary>
    property Down: Boolean read FDown write SetDown default False;
    /// <summary>
    ///   Whether enabled
    /// </summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   SVG icon name. A valid ImageIndex takes priority.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in TButtonGroup.Images. When -1 (default), IconName is used.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   User-defined tag
    /// </summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>
  ///   Collection of button group items
  /// </summary>
  TButtonGroupItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TButtonGroupItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>
    ///   Adds an item.
    /// </summary>
    function Add(const ACaption: string; const AIconName: string = ''): TButtonGroupItem;

    /// <summary>Accesses a button by index.</summary>
    property Items[AIndex: Integer]: TButtonGroupItem read GetItem; default;
  end;

  /// <summary>
  ///   Item click event
  /// </summary>
  TButtonGroupClickEvent = procedure(ASender: TObject; AIndex: Integer;
    AItem: TButtonGroupItem) of object;

  /// <summary>
  ///   Themed button group. Works as independent actions, single toggle or multiple toggle depending on the mode.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TButtonGroup = class(TCustomControl, IAccessibleControl, IAccessibleMultiSelect)
  private
    FCornerRadius: Integer;
    /// <summary>Keyboard cursor item (-1 = none). A different concept from mouse hover (FHoverIndex).</summary>
    FFocusIndex: Integer;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FItems: TButtonGroupItems;
    FMode: TButtonGroupMode;
    FOrientation: TButtonGroupOrientation;
    FPressedIndex: Integer;
    FRoundedEnds: Boolean;

    FOnChange: TNotifyEvent;
    FOnItemClick: TButtonGroupClickEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure FillRoundedEndRect(const ARect: TRect; ARoundTL, ARoundTR, ARoundBR, ARoundBL: Boolean; AColor: TColor; AAlpha: Single = 1.0);
    function  GetImages: TImageList;
    function  ItemRect(AIndex: Integer): TRect;
    procedure ItemsChanged;
    function  IndexAt(AX, AY: Integer): Integer;
    procedure SetCornerRadius(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetItems(AValue: TButtonGroupItems);
    procedure ReadNoItems(AReader: TReader);
    procedure WriteNoItems(AWriter: TWriter);
    procedure SetMode(AValue: TButtonGroupMode);
    procedure SetOrientation(AValue: TButtonGroupOrientation);
    procedure SetRoundedEnds(AValue: Boolean);
    procedure ToggleItem(AIndex: Integer);
  protected
    /// <summary>
    ///   In a descendant whose constructor creates default items, marks in the <c>.dfm</c> (<c>NoItems</c>) that all
    ///   items were removed.
    /// </summary>
    /// <remarks>
    ///   Warning: an empty collection erases nothing when read (<c>TReader.ReadCollection</c>): unless the removed
    ///   state is written separately, the constructor's default items come back on reopening.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    /// <summary>Whether the constructor creates default items. The default is False.</summary>
    /// <returns>True if it creates them.</returns>
    function  HasDefaultItems: Boolean; virtual;
    /// <summary>Whether to write <see cref="Items"/> to the <c>.dfm</c>. By default, when there are items.</summary>
    /// <returns>True if it is to be written.</returns>
    function  IsItemsStored: Boolean; virtual;
    /// <summary>The button at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Arrows move between items, and Space/Enter runs or toggles.</summary>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: UIA group container (items each have a caption but are not exposed as separate UIA elements).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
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

    // IAccessibleMultiSelect: reflects the real value of SelectionPattern.CanSelectMultiple (multiple toggle mode).
    function  UIACanSelectMultiple: Boolean;
  published
    /// <summary>SVG image list used to draw item icons by ImageIndex. If empty, the item's IconName is used.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   When on, the outer corners of the buttons at both ends of the group are rounded (segmented control look).
    ///   Horizontally, the left corners of the first item and the right corners of the last item are rounded;
    ///   vertically, the top corners of the first item and the bottom corners of the last item are rounded.
    ///   With a single item all four corners are rounded.
    /// </summary>
    property RoundedEnds: Boolean read FRoundedEnds write SetRoundedEnds default True;
    /// <summary>
    ///   Corner radius (pixels) used when RoundedEnds is True.
    ///   It applies to the outer border DrawRoundRectOutline as well.
    /// </summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 5;
    /// <summary>
    ///   List of button items
    /// </summary>
    /// <remarks>
    ///   A setter is mandatory. A published property without a setter fails during DFM streaming with EReadError
    ///   (SReadOnlyProperty) unless the value is a TComponent that is csSubComponent
    ///   (System.Classes.TReader.ReadProperty). A TCollection is a TPersistent, so it is caught by this exception.
    /// </remarks>
    property Items: TButtonGroupItems read FItems write SetItems stored IsItemsStored;
    /// <summary>
    ///   Behavior mode
    /// </summary>
    property Mode: TButtonGroupMode read FMode write SetMode default bgmActions;
    /// <summary>
    ///   Layout orientation
    /// </summary>
    property Orientation: TButtonGroupOrientation read FOrientation write SetOrientation default bgoHorizontal;
    /// <summary>It must be reachable with Tab, so it is a tab stop by default (see the constructor).</summary>
    property TabStop default True;

    /// <summary>
    ///   Occurs when the toggle state changes (toggle modes)
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   Occurs when an item is clicked
    /// </summary>
    property OnItemClick: TButtonGroupClickEvent read FOnItemClick write FOnItemClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.D2D1,
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

const
  CRadius = 5;
  CIconSize = 16;
  CIconGap = 6;
  CPadH = 12;

{$REGION 'TButtonGroupItem'}

constructor TButtonGroupItem.Create(ACollection: TCollection);
begin
  inherited;

  FEnabled := True;
  FImageIndex := -1;
end;

function TButtonGroupItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TButtonGroupItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TButtonGroupItem.SetDown(AValue: Boolean);
begin
  if FDown <> AValue then
  begin
    FDown := AValue;
    Changed(False);
  end;
end;

procedure TButtonGroupItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TButtonGroupItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TButtonGroupItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TButtonGroupItems'}

function TButtonGroupItems.Add(const ACaption: string; const AIconName: string): TButtonGroupItem;
begin
  Result := TButtonGroupItem(inherited Add);
  Result.FCaption := ACaption;
  Result.FIconName := AIconName;
  Changed;
end;

function TButtonGroupItems.GetItem(AIndex: Integer): TButtonGroupItem;
begin
  Result := TButtonGroupItem(inherited Items[AIndex]);
end;

procedure TButtonGroupItems.Update(AItem: TCollectionItem);
begin
  inherited;

  if GetOwner is TButtonGroup then
    TButtonGroup(GetOwner).ItemsChanged;
end;

{$ENDREGION}

{$REGION 'TButtonGroup'}

function TButtonGroup.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TButtonGroup.Create(AOwner: TComponent);
begin
  inherited;

  FCornerRadius := CRadius;
  ControlStyle := ControlStyle - [csDoubleClicks];
  { 주의: upSelection 을 광고하므로 탭으로 닿아야 한다 — 항목이 오너드로우라 자식 컨트롤도
    없어, TabStop 이 없으면 키보드만 쓰는 사용자는 조작할 방법이 아예 없다. }
  TabStop := True;
  FFocusIndex := -1;
  FHoverIndex := -1;
  FImagesLink := TImageListLink.Create(Self);
  FItems := TButtonGroupItems.Create(Self, TButtonGroupItem);
  FMode := bgmActions;
  FOrientation := bgoHorizontal;
  FPressedIndex := -1;
  FRoundedEnds := True;
  Width := 240;
  Height := 30;
end;

destructor TButtonGroup.Destroy;
begin
  FItems.Free;
  FreeAndNil(FImagesLink);
  inherited;
end;

function TButtonGroup.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TButtonGroup.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TButtonGroup.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineProperty('NoItems', ReadNoItems, WriteNoItems, HasDefaultItems and (FItems.Count = 0));
end;

function TButtonGroup.HasDefaultItems: Boolean;
begin
  Result := False;
end;

function TButtonGroup.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TButtonGroup.ReadNoItems(AReader: TReader);
begin
  if AReader.ReadBoolean then
  begin
    FItems.Clear;
  end;
end;

procedure TButtonGroup.WriteNoItems(AWriter: TWriter);
begin
  AWriter.WriteBoolean(True);
end;

procedure TButtonGroup.SetItems(AValue: TButtonGroupItems);
begin
  FItems.Assign(AValue);
end;

procedure TButtonGroup.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TButtonGroup.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    Invalidate;
  end;
end;

function TButtonGroup.ItemRect(AIndex: Integer): TRect;
begin
  var LCount := FItems.Count;
  if LCount = 0 then
  begin
    Exit(TRect.Empty);
  end;

  if FOrientation = bgoHorizontal then
  begin
    var LW := Width div LCount;
    var LLeft := AIndex * LW;
    var LRight := LLeft + LW;
    if AIndex = LCount - 1 then
      LRight := Width;

    Result := Rect(LLeft, 0, LRight, Height);
  end
  else
  begin
    var LH := Height div LCount;
    var LTop := AIndex * LH;
    var LBottom := LTop + LH;
    if AIndex = LCount - 1 then
      LBottom := Height;

    Result := Rect(0, LTop, Width, LBottom);
  end;
end;

procedure TButtonGroup.ItemsChanged;
begin
  FHoverIndex := -1;
  Invalidate;
end;

function TButtonGroup.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIdx := IndexAt(AX, AY);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

function TButtonGroup.IndexAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FItems.Count - 1 do
  begin
    if ItemRect(I).Contains(Point(AX, AY)) then
      Exit(I);
  end;
end;

procedure TButtonGroup.FillRoundedEndRect(const ARect: TRect; ARoundTL, ARoundTR, ARoundBR, ARoundBL: Boolean; AColor: TColor; AAlpha: Single);
{ 지정한 모서리만 둥글게 처리한 채운 사각형을 D2D PathGeometry로 렌더링합니다.
  BeginFigure → 모서리 순회(직선 또는 호) → EndFigure(Closed) 패턴을 사용합니다. }
var
  LFactory: ID2D1Factory;
  LGeometry: ID2D1PathGeometry;
  LSink: ID2D1GeometrySink;
  LR: Single;
  LArc: TD2D1ArcSegment;
  L, T, R, B: Single;
begin
  LFactory := TD2DCanvas.D2DFactory;
  if LFactory = nil then
  begin
    { 팩토리가 없으면 단순 사각형으로 폴백 }
    D2D.FillRect(ARect, AColor, AAlpha);
    Exit;
  end;

  if not Succeeded(LFactory.CreatePathGeometry(LGeometry)) or (LGeometry = nil) then
  begin
    D2D.FillRect(ARect, AColor, AAlpha);
    Exit;
  end;

  if not Succeeded(LGeometry.Open(LSink)) or (LSink = nil) then
  begin
    D2D.FillRect(ARect, AColor, AAlpha);
    Exit;
  end;

  { CornerRadius 는 96DPI 논리값 — 쓰는 자리에서 현재 DPI 로 스케일한다(전역 노브와 같은 경로).
    반경이 버튼의 절반을 넘으면 호 끝점이 교차해 지오메트리가 깨지므로 클램프한다. }
  LR := System.Math.Min(ControlRadius(FCornerRadius, CurrentPPI),
    System.Math.Min(ARect.Width, ARect.Height) div 2);
  L := ARect.Left;
  T := ARect.Top;
  R := ARect.Right;
  B := ARect.Bottom;

  { 호 공통 크기 }
  LArc.size.width := LR;
  LArc.size.height := LR;
  LArc.rotationAngle := 0;
  LArc.arcSize := D2D1_ARC_SIZE_SMALL;
  LArc.sweepDirection := D2D1_SWEEP_DIRECTION_CLOCKWISE;

  { 시계 방향으로 경로 추적: 왼쪽 위 → 오른쪽 위 → 오른쪽 아래 → 왼쪽 아래 }

  { 시작점: 왼쪽 위 모서리 직후 (TL 이면 (L, T+R), 아니면 (L, T)) }
  if ARoundTL then
    LSink.BeginFigure(D2D1PointF(L, T + LR), D2D1_FIGURE_BEGIN_FILLED)
  else
    LSink.BeginFigure(D2D1PointF(L, T), D2D1_FIGURE_BEGIN_FILLED);

  try
    { 왼쪽 위(TL) 모서리 }
    if ARoundTL then
    begin
      LArc.point := D2D1PointF(L + LR, T);
      LSink.AddArc(LArc);
    end;

    { 상단 선: TL 이후 → TR 직전 }
    if ARoundTR then
      LSink.AddLine(D2D1PointF(R - LR, T))
    else
      LSink.AddLine(D2D1PointF(R, T));

    { 오른쪽 위(TR) 모서리 }
    if ARoundTR then
    begin
      LArc.point := D2D1PointF(R, T + LR);
      LSink.AddArc(LArc);
    end;

    { 우측 선: TR 이후 → BR 직전 }
    if ARoundBR then
      LSink.AddLine(D2D1PointF(R, B - LR))
    else
      LSink.AddLine(D2D1PointF(R, B));

    { 오른쪽 아래(BR) 모서리 }
    if ARoundBR then
    begin
      LArc.point := D2D1PointF(R - LR, B);
      LSink.AddArc(LArc);
    end;

    { 하단 선: BR 이후 → BL 직전 }
    if ARoundBL then
      LSink.AddLine(D2D1PointF(L + LR, B))
    else
      LSink.AddLine(D2D1PointF(L, B));

    { 왼쪽 아래(BL) 모서리 }
    if ARoundBL then
    begin
      LArc.point := D2D1PointF(L, B - LR);
      LSink.AddArc(LArc);
    end;

    { 좌측 선: BL 이후 → 시작점(TL 직전) }
    if ARoundTL then
      LSink.AddLine(D2D1PointF(L, T + LR))
    else
      LSink.AddLine(D2D1PointF(L, T));

    LSink.EndFigure(D2D1_FIGURE_END_CLOSED);
  finally
    LSink.Close;
  end;

  D2D.FillGeometry(LGeometry, AColor, AAlpha);
end;

procedure TButtonGroup.SetCornerRadius(AValue: Integer);
begin
  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

procedure TButtonGroup.SetMode(AValue: TButtonGroupMode);
begin
  if FMode <> AValue then
  begin
    FMode := AValue;
    Invalidate;
  end;
end;

procedure TButtonGroup.SetOrientation(AValue: TButtonGroupOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

procedure TButtonGroup.SetRoundedEnds(AValue: Boolean);
begin
  if FRoundedEnds <> AValue then
  begin
    FRoundedEnds := AValue;
    Invalidate;
  end;
end;

procedure TButtonGroup.ToggleItem(AIndex: Integer);
begin
  case FMode of
    bgmSingleToggle:
      begin
        for var I := 0 to FItems.Count - 1 do
          FItems[I].FDown := I = AIndex;
      end;
    bgmMultiToggle:
      begin
        FItems[AIndex].FDown := not FItems[AIndex].FDown;
      end;
  end;

  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TButtonGroup.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TButtonGroup.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FItems.Count = 0) then
  begin
    Exit;
  end;

  if (AKey = VK_SPACE) or (AKey = VK_RETURN) then
  begin
    if (FFocusIndex >= 0) and FItems[FFocusIndex].Enabled and not Vcl.Base.Controls.KeyIsRepeated then
    begin
      { 마우스로 눌렀을 때와 같은 경로 — 토글 모드면 상태를 뒤집고, 어느 모드든 알린다. }
      if FMode <> bgmActions then
      begin
        ToggleItem(FFocusIndex);
      end;

      if Assigned(FOnItemClick) then
      begin
        FOnItemClick(Self, FFocusIndex, FItems[FFocusIndex]);
      end;
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  case AKey of
    VK_LEFT, VK_UP:
      begin
        LDelta := -1;
      end;
    VK_RIGHT, VK_DOWN:
      begin
        LDelta := 1;
      end;
  else
    Exit;
  end;

  { 꺼진 항목은 건너뛴다 — 거기서 멈추면 더 갈 수 없다. }
  var LNext := FFocusIndex;
  if LNext < 0 then
  begin
    LNext := -LDelta;   { 처음 누르면 진행 방향의 첫 항목부터 }
  end;

  for var I := 1 to FItems.Count do
  begin
    LNext := (LNext + LDelta + FItems.Count) mod FItems.Count;
    if FItems[LNext].Enabled then
    begin
      FFocusIndex := LNext;
      Invalidate;
      AKey := 0;

      Break;
    end;
  end;
end;

procedure TButtonGroup.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := IndexAt(AX, AY);
    if (LIdx >= 0) and FItems[LIdx].Enabled then
    begin
      FPressedIndex := LIdx;
      { 마우스로 만진 항목이 곧 키보드 커서가 된다 — 그래야 이어서 화살표를 눌렀을 때
        엉뚱한 자리에서 출발하지 않는다. }
      FFocusIndex := LIdx;
      Invalidate;
    end;
  end;

  inherited;
end;

procedure TButtonGroup.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LIdx := IndexAt(AX, AY);
  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    Invalidate;
  end;

  inherited;
end;

procedure TButtonGroup.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    var LIdx := IndexAt(AX, AY);
    var LWasPressed := FPressedIndex;
    FPressedIndex := -1;

    if (LIdx >= 0) and (LIdx = LWasPressed) and FItems[LIdx].Enabled then
    begin
      if FMode <> bgmActions then
        ToggleItem(LIdx);

      if Assigned(FOnItemClick) then
        FOnItemClick(Self, LIdx, FItems[LIdx]);
    end
    else
      Invalidate;
  end;

  inherited;
end;

procedure TButtonGroup.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 컨트롤 box 는 ssNormal, down(선택) 항목은 ssSelected 로 1회씩 해석(루프 밖 — 핫패스).
    disabled/pressed/hover 도 같은 관례로 추가 — 기존엔 selected 만 캐스케이드를 탔다. }
  var LStyleNorm := ResolvedStyle(ssNormal);
  var LStyleSel := ResolvedStyle(ssSelected);
  var LStyleDisabled := ResolvedStyle(ssDisabled);
  var LStylePressed := ResolvedStyle(ssPressed);
  var LStyleHover := ResolvedStyle(ssHover);

  { 배경 — 컨트롤 전체 box(미지정 시 Theme('bg') 폴백 = 회귀 0) }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyleNorm.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 테두리/구분선 색 — 스타일 BorderColor 지정 시 교체(미지정이면 border) }
  var LBorder := Theme('border');
  ResolveStyleColor(LStyleNorm.BorderColor, Theme('border'), LBorder);

  StyleApplyFont(LStyleNorm);

  var LCount := FItems.Count;
  var LLast := LCount - 1;

  for var I := 0 to LLast do
  begin
    var LItem := FItems[I];
    var LRect := ItemRect(I);

    { 배경 상태색 — down(선택) 항목은 ssSelected 스타일 Bg 로 교체(미지정이면 기존 accent).
      disabled/pressed/hover 도 각자 상태 스타일로 교체(미지정이면 기존 리터럴).
      주의: 특수 상태가 아닌 기본값은 LStyleNorm.Bg 를 재사용하지 않는다 — 그 필드는 위에서
      이미 "컨트롤 전체 배경"(다른 의미)으로 읽었다. 같은 Bg 를 두 의미로 겹쳐 읽으면
      본체 bg 규칙이 전체 배경뿐 아니라 항목 기본 배경까지 덮어써
      hover/selected 강조가 보이지 않게 된다(3파 리뷰에서 지적된 함정과 동일). 리터럴 그대로. }
    var LBg := Theme('button.bg');
    if not LItem.Enabled then
      ResolveStyleColor(LStyleDisabled.Bg, Theme('bg.disabled'), LBg)
    else
    if (FMode <> bgmActions) and LItem.FDown then
    begin
      LBg := Theme('accent');
      ResolveStyleColor(LStyleSel.Bg, Theme('accent'), LBg);
    end
    else
    if I = FPressedIndex then
      ResolveStyleColor(LStylePressed.Bg, Theme('button.pressed'), LBg)
    else
    begin
      { hover 배경색은 진행률만큼 옮겨간다. }
      var LHoverT := PartHoverAlpha(I);
      if LHoverT > 0.001 then
      begin
        var LBgHover: TColor;
        ResolveStyleColor(LStyleHover.Bg, Theme('button.hover'), LBgHover);
        LBg := BlendPartColor(LBg, LBgHover, LHoverT);
      end;
    end;

    { 배경 채우기 — RoundedEnds 시 첫/마지막 항목의 바깥 모서리만 둥글게 처리 }
    if FRoundedEnds then
    begin
      var LIsFirst := I = 0;
      var LIsLast := I = LLast;
      var LSingle := LCount = 1;

      if LSingle then
      begin
        { 항목이 하나뿐이면 네 모서리 모두 둥글게 }
        FillRoundedEndRect(LRect, True, True, True, True, LBg);
      end
      else
      if FOrientation = bgoHorizontal then
      begin
        { 가로: 첫 항목 왼쪽 두 모서리 / 마지막 항목 오른쪽 두 모서리 }
        FillRoundedEndRect(LRect,
          LIsFirst, LIsLast, LIsLast, LIsFirst,
          LBg);
      end
      else
      begin
        { 세로: 첫 항목 위쪽 두 모서리 / 마지막 항목 아래쪽 두 모서리 }
        FillRoundedEndRect(LRect,
          LIsFirst, LIsFirst, LIsLast, LIsLast,
          LBg);
      end;
    end
    else
    begin
      D2D.FillRect(LRect, LBg);
    end;

    { 항목 사이 구분선 (첫 항목 제외) }
    if I > 0 then
    begin
      if FOrientation = bgoHorizontal then
        D2D.DrawVLine(LRect.Left, 0, Height, LBorder, 0.5)
      else
        D2D.DrawHLine(0, Width, LRect.Top, LBorder, 0.5);
    end;

    { 전경색 — down(선택) 항목은 ssSelected 스타일 Fg 로 교체(미지정이면 기존 text.inverse) }
    var LFg := Theme('button.fg');
    if not LItem.Enabled then
      ResolveStyleColor(LStyleDisabled.Fg, Theme('text.disabled'), LFg)
    else
    if (FMode <> bgmActions) and LItem.FDown then
    begin
      LFg := Theme('text.inverse');
      var LSelFgDraw: Boolean;
      var LSelFg := StyleTextColor(LStyleSel, Theme('text.inverse'), LSelFgDraw);
      if LSelFgDraw then
      begin
        LFg := LSelFg;
      end;
    end
    else
    begin
      { 비선택 항목 텍스트색도 ssNormal 스타일 Fg 지정 시 교체(미지정이면 기존) }
      var LNormFgDraw: Boolean;
      var LNormFg := StyleTextColor(LStyleNorm, LFg, LNormFgDraw);
      if LNormFgDraw then
      begin
        LFg := LNormFg;
      end;
    end;

    { 아이콘 + 텍스트 (가운데 정렬) }
    var LContentW: Integer;
    { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIcon: TSvgIcon := ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName);
    var LHasIcon := LIcon <> nil;

    var LTextW := 0;
    if LItem.Caption <> '' then
      LTextW := D2D.TextWidth(LItem.Caption);

    LContentW := LTextW;
    if LHasIcon then
    begin
      Inc(LContentW, MulDiv(CIconSize, CurrentPPI, 96));
      if LTextW > 0 then
        Inc(LContentW, MulDiv(CIconGap, CurrentPPI, 96));
    end;

    var LCX := LRect.Left + (LRect.Width - LContentW) div 2;

    if LHasIcon then
    begin
      { 아이콘·간격은 96DPI 논리값 — 위 LContentW 와 같은 배율로 올린다. }
      var LIconPx := MulDiv(CIconSize, CurrentPPI, 96);
      LIcon.DrawState(D2D, LCX, LRect.Top + (LRect.Height - LIconPx) div 2, LIconPx, LFg, LItem.Enabled);
      Inc(LCX, LIconPx + MulDiv(CIconGap, CurrentPPI, 96));
    end;

    if LTextW > 0 then
      D2D.DrawTextRect(Rect(LCX, LRect.Top, LCX + LTextW, LRect.Bottom),
        LItem.Caption, taLeftJustify, LFg, 1.0, 0);

    { 키보드 커서 — 마우스 호버와 <b>구분되어야 한다</b>. 호버는 "가리키는 중",
      커서는 "Space 를 누르면 이것이 실행된다" 로 뜻이 다르다. }
    if Focused and Enabled and (I = FFocusIndex) then
    begin
      D2D.DrawFocusRect(Rect(LRect.Left + 2, LRect.Top + 2,
        LRect.Right - 2, LRect.Bottom - 2), LFg, 0.55);
    end;
  end;

  { 외곽 둥근 테두리 — RoundedEnds 면 CornerRadius(사용자 지정), 아니면 전역 노브를 따른다.
    주의: 둘 다 ControlRadius 를 거쳐 DPI 스케일된다 — 논리값을 device px 로 그대로 쓰면
      150% 에서 모서리만 덜 둥글다. }
  if FRoundedEnds then
    D2D.DrawRoundRectOutline(ClientRect, ControlRadius(FCornerRadius, CurrentPPI), LBorder, 0.6)
  else
    D2D.DrawRoundRectOutline(ClientRect, ControlRadius(-1, CurrentPPI), LBorder, 0.6);
end;

function TButtonGroup.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TButtonGroup.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TButtonGroup.UIAValue: string;
begin
  Result := '';
end;

function TButtonGroup.UIAPatterns: TUIAPatterns;
begin
  // 토글 모드(단일/다중)는 선택 컨테이너로 광고. 액션 모드는 선택 개념이 없어 패턴 없음.
  if FMode = bgmActions then
  begin
    Result := [];
  end
  else
  begin
    Result := [upSelection];
  end;
end;

function TButtonGroup.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TButtonGroup.UIAInvoke;
begin
  // 버튼 그룹 자체는 Invoke 패턴 미지원 — 무동작.
end;

function TButtonGroup.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TButtonGroup.UIAToggle;
begin
  // 버튼 그룹 자체는 Toggle 패턴 미지원 — 무동작.
end;

function TButtonGroup.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TButtonGroup.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TButtonGroup.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  // 세그먼트는 각자 컨트롤이 아닌 커스텀 페인트 항목이라 TSegmentedButton 과 동일한
  // 방식(항목별 프래그먼트)으로 노출한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LItem := FItems[I];
      var LClientRect := ItemRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Name := UIACaptionName(LItem.Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (FMode <> bgmActions) and LItem.FDown;
      LElement.Enabled := LItem.Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      // 액션 모드: 클릭만(선택 개념 없음) → urButton+upInvoke.
      // 토글 모드(단일/다중): 선택 항목 → urListItem+upSelectionItem(+upInvoke 로 클릭 동일 처리).
      if FMode = bgmActions then
      begin
        LElement.Role := urButton;
        LElement.Patterns := [upInvoke];
      end
      else
      begin
        LElement.Role := urListItem;
        LElement.Patterns := [upSelectionItem, upInvoke];
      end;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TButtonGroup.UIAElementInvoke(const AId: Integer);
begin
  // 실제 클릭 경로(MouseUp)와 동일하게 처리: 토글 모드는 ToggleItem, 항상 OnItemClick 통지.
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  if not FItems[AId].Enabled then
  begin
    Exit;
  end;

  if FMode <> bgmActions then
  begin
    ToggleItem(AId);
  end;

  if Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AId, FItems[AId]);
  end;
end;

procedure TButtonGroup.UIAElementSelect(const AId: Integer);
begin
  // Select() 도 Invoke() 와 동일한 실경로(Enabled 가드 + ToggleItem + OnItemClick 통지)를 태운다.
  UIAElementInvoke(AId);
end;

procedure TButtonGroup.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TButtonGroup.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TButtonGroup.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TButtonGroup.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TButtonGroup.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TButtonGroup.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TButtonGroup.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TButtonGroup.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

function TButtonGroup.UIACanSelectMultiple: Boolean;
begin
  Result := FMode = bgmMultiToggle;
end;

{$ENDREGION}

end.
