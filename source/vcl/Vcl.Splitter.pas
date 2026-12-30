/// <summary>
///   Custom splitter. TCustomControl based, with D2D rendering, hover effect and drag resizing.
/// </summary>
unit Vcl.Splitter;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.PropertyTypes,
  Vcl.ResizeGrip,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Splitter direction
  /// </summary>
  TSplitterKind = (skVertical, skHorizontal);

  /// <summary>
  ///   Shape of the splitter grip (handle).
  /// </summary>
  TSplitterGripStyle = (
    sgsNone,   // no grip (background only)
    sgsLine,   // full length dividing line (default)
    sgsDots,   // three dots in the middle
    sgsBar,    // short bar in the middle
    sgsGrip,   // 2 rows × 3 columns of dots in the middle (grid-type handle that strongly looks like a grab point)
    sgsHatch   // fills the whole body with 45° diagonal lines: announces widely that "this is where you grab and drag"
  );

  TSplitter = class;

  /// <summary>
  ///   Grip (handle) shape, color and size group property. Values are delegated to the fields and setters of the
  ///   owning splitter.
  /// </summary>
  TSplitterGrip = class(TProperty)
  private
    FSplitter: TSplitter;
    function  GetColor: TColor;
    function  GetSize: Integer;
    function  GetStyle: TSplitterGripStyle;
    procedure SetColor(const AValue: TColor);
    procedure SetSize(const AValue: Integer);
    procedure SetStyle(const AValue: TSplitterGripStyle);
  public
    constructor Create(ASplitter: TSplitter); reintroduce;
  published
    /// <summary>Grip (handle) shape. Chosen among none/full line/3 dots/short bar/grid dots (2×3)/diagonal fill.
/// Default sgsLine.</summary>
    /// <remarks>
    ///   Warning: only <c>sgsHatch</c> uses the whole body; the others draw only in the middle.
    ///   So <c>HotZone</c> and <c>GripThickness</c> change meaning to diagonal spacing and thickness
    ///   (<c>GripThickness</c> = line thickness, <c>Size</c> = line spacing).
    /// </remarks>
    property Style: TSplitterGripStyle read GetStyle write SetStyle default sgsLine;
    /// <summary>Grip color (normal). With clNone the theme border color is used.</summary>
    property Color: TColor read GetColor write SetColor default clNone;
    /// <summary>Length of the sgsDots/sgsBar grip (px, on the cross axis). Diagonal spacing for <c>sgsHatch</c>.
/// Default 24.</summary>
    property Size: Integer read GetSize write SetSize default 24;
  end;

  /// <summary>A bar dragged to resize a neighbour: give it the same <c>Align</c> as that control. <c>LinkedControl</c> names it when it is not the one just before.</summary>
  /// <remarks>
  ///   Custom splitter. Supports D2D rendering, hover effect and drag resizing.
  ///
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TSplitter = class(TCustomControl, IAccessibleControl)
  private
    FDeferResize: Boolean;
    FDragging: Boolean;
    FOnMoved: TNotifyEvent;
    FDragLine: TGhostWindow;
    FDragPending: Integer;
    FDragStart: Integer;
    FDragOrigSize: Integer;
    FEdgeHit: TEdgeHit;
    FEdgeHot: Boolean;
    FEdgeLine: TEdgeLine;
    FGrip: TSplitterGrip;
    FGripColor: TColor;
    FGripSize: Integer;
    FGripStyle: TSplitterGripStyle;
    FHotColor: TColor;
    FHotZone: Integer;
    FDragColor: TColor;
    FDragLineColor: TColor;
    FDragLineWidth: Integer;
    FGripHotThickness: Integer;
    FGripThickness: Integer;
    FHitExtent: Integer;
    FHover: Boolean;
    FKind: TSplitterKind;
    FLinkedControl: TControl;
    FMinSize: Integer;
    FMaxSize: Integer;
    procedure SetDragLineColor(AValue: TColor);
    procedure SetDragLineWidth(AValue: Integer);

    function  GetTargetControl: TControl;
    procedure CancelDrag;
    procedure FinishDrag(AApply: Boolean);
    procedure SetGripColor(AValue: TColor);
    procedure SetGripSize(AValue: Integer);
    procedure SetGripStyle(AValue: TSplitterGripStyle);
    procedure SetDragColor(AValue: TColor);
    procedure SetGripHotThickness(AValue: Integer);
    procedure SetGripThickness(AValue: Integer);
    procedure SetHotColor(AValue: TColor);
    procedure SetHotZone(AValue: Integer);
    procedure SetLinkedControl(AValue: TControl);
    procedure ApplyHotZoneThickness;
    function  IsEdgeActive: Boolean;
    procedure UpdateEdgeLine;
    procedure ShowDragLine(AScreenPos: Integer);
    procedure HideDragLine;
    procedure StartDrag(const AScreenPt: TPoint);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMCancelMode(var AMsg: TCMCancelMode); message CM_CANCELMODE;
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
    /// <summary>
    ///   So that it can be dragged in the form designer: takes the mouse only for a bar built into a composite
    ///   control (split panel etc.).
    ///   A bar placed directly on a form must be selected and moved by the designer, so it does not.
    /// </summary>
    procedure CMDesignHitTest(var AMsg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    function  IsColorStored: Boolean;
  protected
    function CursorAt(X, Y: Single): TCursor; override;
    procedure CancelPointerTracking; override;
    procedure Loaded; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure ThemeChanged; override;

    // IAccessibleControl: exposes the split bar (panel resize grip) as a UIA Pane (minimal role, no value or pattern).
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

  // Warning: the following must be published: public generates no classic RTTI, so DFM streaming is impossible
  // (Grip.Style/HotZone etc. set in the form designer fail with EReadError).
  published
    /// <summary>
    ///   Splitter kind (vertical/horizontal). Set automatically according to Align.
    /// </summary>
    property Kind: TSplitterKind read FKind write FKind default skVertical;
    /// <summary>
    ///   Linked control. If nil, the previous sibling control is detected automatically.
    /// </summary>
    property LinkedControl: TControl read FLinkedControl write SetLinkedControl;
    /// <summary>
    ///   Minimum size (default 80)
    /// </summary>
    property MinSize: Integer read FMinSize write FMinSize default 80;
    /// <summary>
    ///   Occurs once after resizing has finished (corresponds to VCL <c>TSplitter.OnMoved</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: it does not come during the drag: only once, when the target's new size is fixed and the
    ///   parent relayout is done. Do saving and recomputing here.
    /// </remarks>
    property OnMoved: TNotifyEvent read FOnMoved write FOnMoved;
    /// <summary>
    ///   Maximum size (default 0 = no limit)
    /// </summary>
    property MaxSize: Integer read FMaxSize write FMaxSize default 0;
    /// <summary>
    ///   If True, only a line is shown during drag and the size is applied on MouseUp (for heavy controls such as
    ///   WebView2)
    /// </summary>
    property DeferResize: Boolean read FDeferResize write FDeferResize default True;

    /// <summary>
    ///   Grip (handle) shape, color and size group (Style/Color/Size).
    /// </summary>
    property Grip: TSplitterGrip read FGrip;

    /// <summary>
    ///   Highlight color on hover/drag. With clNone the theme splitter.hover (gray) is used.
    /// </summary>
    property HotColor: TColor read FHotColor write SetHotColor default clNone;
    /// <summary>
    ///   Grip color while dragging. With <c>clNone</c> (default) it follows <see cref="HotColor"/>.
    /// </summary>
    /// <remarks>
    ///   Using different colors for hover and drag distinguishes dragging from merely being over it.
    /// </remarks>
    property DragColor: TColor read FDragColor write SetDragColor default clNone;
    /// <summary>
    ///   Color of the guide line following during drag. With <c>clNone</c> (default), theme splitter.hover (gray).
    /// </summary>
    property DragLineColor: TColor read FDragLineColor write SetDragLineColor default clNone;
    /// <summary>Thickness of the drag guide line (96DPI logical px, default 2).</summary>
    property DragLineWidth: Integer read FDragLineWidth write SetDragLineWidth default 2;
    /// <summary>Normal grip thickness (96DPI logical px, default 2). Used when <c>HotZone &gt; 0</c>.</summary>
    property GripThickness: Integer read FGripThickness write SetGripThickness default 2;
    /// <summary>Grip thickness on hover/drag (96DPI logical px, default 3).</summary>
    property GripHotThickness: Integer read FGripHotThickness write SetGripHotThickness default 3;

    /// <summary>
    ///   Width of the hit/drag area (96DPI logical px, default 0). 0 behaves exactly as before
    ///   (hit = visual = current control width). Greater than 0 makes the control thickness in the align direction
    ///   (Width for alLeft/alRight, Height for alTop/alBottom) this value (scaled to the current DPI) for a wide
    ///   hit/drag area, while the visual grip is drawn thin in the middle. The grip is highlighted when the mouse
    ///   enters this area.
    ///   Its purpose is to make a thin splitter easier to aim at and drag.
    /// </summary>
    property HotZone: Integer read FHotZone write SetHotZone default 0;
    /// <summary>
    ///   Extra width caught outside the control (on each side). Logical value at 96DPI, default 0
    ///   (off).
    /// </summary>
    /// <remarks>
    ///   Warning: a device in the opposite direction from <c>HotZone</c>: that one thickens the control and takes
    ///   space, this one keeps the width a 1px line and widens only the grab range over the neighbors
    ///   (<see cref="TEdgeHit"/>). A thick band mismatched neighbors whose colors differ row by row (gray tab row,
    ///   white body) and made the boundary look split in two. Presses in the widened range are not received by the
    ///   neighbor. It does not widen over a window of another process (WebView2).
    ///   While it can be grabbed (hover, drag), a gray line (<see cref="TEdgeLine"/>) is overlaid at the boundary.
    /// </remarks>
    property HitExtent: Integer read FHitExtent write FHitExtent default 0;

    property Align;
    /// <summary>Background color. If it is the color decided by the theme (<c>bg</c>), it is not written to
/// <c>.dfm</c>.</summary>
    property Color stored IsColorStored;
    /// <summary>A bar for resizing by dragging, so the horizontal resize cursor is the default.</summary>
    property Cursor default crSizeWE;
    property Height;
    property Visible;
    property Width;
  end;

implementation

uses
  Vcl.Style;

{$REGION 'TSplitterGrip'}
constructor TSplitterGrip.Create(ASplitter: TSplitter);
begin
  inherited Create(ASplitter);
  FSplitter := ASplitter;
end;

function TSplitterGrip.GetColor: TColor;
begin
  Result := FSplitter.FGripColor;
end;

function TSplitterGrip.GetSize: Integer;
begin
  Result := FSplitter.FGripSize;
end;

function TSplitterGrip.GetStyle: TSplitterGripStyle;
begin
  Result := FSplitter.FGripStyle;
end;

procedure TSplitterGrip.SetColor(const AValue: TColor);
begin
  FSplitter.SetGripColor(AValue);
end;

procedure TSplitterGrip.SetSize(const AValue: Integer);
begin
  FSplitter.SetGripSize(AValue);
end;

procedure TSplitterGrip.SetStyle(const AValue: TSplitterGripStyle);
begin
  FSplitter.SetGripStyle(AValue);
end;
{$ENDREGION}

{$REGION 'TSplitter'}
function TSplitter.IsColorStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, PlainColor = Theme('bg'));
end;

procedure TSplitter.SetDragLineColor(AValue: TColor);
begin
  if FDragLineColor <> AValue then
  begin
    FDragLineColor := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TSplitter.SetDragLineWidth(AValue: Integer);
begin
  if FDragLineWidth <> AValue then
  begin
    FDragLineWidth := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TSplitter.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  Width := 4;
  Height := 4;
  FMinSize := 80;
  FMaxSize := 0;
  FKind := skVertical;
  FDeferResize := True; { 기본 — 드래그 중 라인만 표시. 양쪽 패널 실시간 paint 캐스케이드 제거 }
  FGripStyle := sgsLine;
  FGripColor := clNone;
  FHotColor := clNone;
  FDragColor := clNone;        { 미지정 = HotColor 를 따른다 }
  FDragLineColor := clNone;    { 미지정 = 테마 splitter.hover }
  FDragLineWidth := 2;
  FGripThickness := 2;         { HotZone 갈래의 기본 그립 두께 }
  FGripHotThickness := 3;
  FGripSize := 24;
  FHotZone := 0;
  Cursor := crSizeWE;
  GiveColor(Theme('bg'));

  // 평면 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 위 F필드/사설 세터에 위임한다.
  FGrip := TSplitterGrip.Create(Self);

  FHitExtent := 0;
  FEdgeHit := TEdgeHit.Create(Self,
    function: Boolean
    begin
      Result := Align in [alLeft, alRight];
    end,
    function: Integer
    begin
      Result := 0;
      if FHitExtent > 0 then
      begin
        Result := Sc(FHitExtent);
      end;
    end,
    function: Boolean
    begin
      Result := FDragging;
    end,
    procedure(APt: TPoint)
    begin
      StartDrag(APt);
    end,
    procedure(AHot: Boolean)
    begin
      FEdgeHot := AHot;
      UpdateEdgeLine;
    end);
end;

destructor TSplitter.Destroy;
begin
  // 주의: 훅이 파괴 중인 스플리터를 부르지 않게 먼저 내린다.
  FreeAndNil(FEdgeHit);

  { 드래그 도중 폼이 닫히면 MouseUp 이 호출되지 않아 드래그 선이
    화면에 떠 있는 채로 누수된다. 소멸 시 강제 정리. }
  HideDragLine;
  FreeAndNil(FGrip);
  inherited;
end;

procedure TSplitter.SetGripColor(AValue: TColor);
begin
  if FGripColor <> AValue then
  begin
    FGripColor := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetGripSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FGripSize <> AValue then
  begin
    FGripSize := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetGripStyle(AValue: TSplitterGripStyle);
begin
  if FGripStyle <> AValue then
  begin
    FGripStyle := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetDragColor(AValue: TColor);
begin
  if FDragColor <> AValue then
  begin
    FDragColor := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetGripHotThickness(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FGripHotThickness <> AValue then
  begin
    FGripHotThickness := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetGripThickness(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FGripThickness <> AValue then
  begin
    FGripThickness := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetHotColor(AValue: TColor);
begin
  if FHotColor <> AValue then
  begin
    FHotColor := AValue;
    Invalidate;
  end;
end;

procedure TSplitter.SetHotZone(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHotZone <> AValue then
  begin
    FHotZone := AValue;
    ApplyHotZoneThickness;
    Invalidate;
  end;
end;

{ HotZone(96DPI 논리) 를 현재 DPI 로 스케일해 align 방향의 컨트롤 두께로 반영한다.
  이미 원하는 두께이면 대입을 생략해 부모 레이아웃과의 재정렬 싸움을 피한다.
  Width/Height 대입 자체가 부모 Realign 을 유발하므로 별도 Realign 호출은 하지 않는다. }
procedure TSplitter.ApplyHotZoneThickness;
begin
  if FHotZone <= 0 then
  begin
    Exit;
  end;

  var LThickness := MulDiv(FHotZone, CurrentPPI, 96);
  if LThickness < 1 then
  begin
    LThickness := 1;
  end;

  if Align in [alLeft, alRight] then
  begin
    if Width <> LThickness then
    begin
      Width := LThickness;
    end;
  end
  else
  if Align in [alTop, alBottom] then
  begin
    if Height <> LThickness then
    begin
      Height := LThickness;
    end;
  end;
end;

procedure TSplitter.Loaded;
begin
  inherited;

  // DFM 스트리밍에서 HotZone 이 Align 보다 먼저 설정되면 그 시점엔 두께를 못 잡으므로
  // 로드 완료 후(모든 프로퍼티 확정) 다시 반영한다.
  ApplyHotZoneThickness;
end;

procedure TSplitter.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  // FHotZone 은 96DPI 논리값이므로 그대로 두고, 갱신된 CurrentPPI 기준으로 물리 두께만 재반영.
  ApplyHotZoneThickness;

  // 주의: 선 하나짜리 경계(HitExtent 켬)는 배율과 무관하게 <b>물리 1px</b> 이다 — 이웃의 테두리·탭 밑줄이 모두 D2D 의
  //   1px 선이라, 배율대로 키우면(1.5배 → 2px) 그 선만 두꺼워 보인다. 잡는 범위는 훅이 맡는다.
  if FHitExtent > 0 then
  begin
    if Align in [alLeft, alRight] then
    begin
      Width := 1;
    end
    else
    begin
      Height := 1;
    end;
  end;

  // 주의: MinSize·MaxSize 는 <b>화면 px</b> 다(Vcl.MainForm·Vcl.SplitPanel 이 Sc 로 올린 값을 넣는다) —
  //   그래서 끄는 크기와 그대로 비교하고, 대신 배율이 바뀔 때 Constraints 처럼 함께 옮긴다.
  //   안 옮기면 기본 80 과 .dfm 값이 고배율에서 96DPI 크기에 머문다.
  FMinSize := MulDiv(FMinSize, M, D);
  FMaxSize := MulDiv(FMaxSize, M, D);
end;

procedure TSplitter.SetLinkedControl(AValue: TControl);
begin
  if FLinkedControl = AValue then
  begin
    Exit;
  end;

  if Assigned(FLinkedControl) then
  begin
    FLinkedControl.RemoveFreeNotification(Self);
  end;

  FLinkedControl := AValue;

  if Assigned(FLinkedControl) then
  begin
    FLinkedControl.FreeNotification(Self);
  end;
end;

procedure TSplitter.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 연결 대상이 먼저 해제되면 dangling 참조를 끊는다(MouseMove/Up 의 LTarget 접근 AV 방지)
  if (Operation = opRemove) and (AComponent = FLinkedControl) then
  begin
    FLinkedControl := nil;
  end;

  // 겹쳐 띄운 선은 부모가 먼저 해제하며 거둘 수 있다.
  if (Operation = opRemove) and (AComponent = FEdgeLine) then
  begin
    FEdgeLine := nil;
  end;
end;

function TSplitter.IsEdgeActive: Boolean;
begin
  // 주의: 놓을 자리를 드래그 선이 따로 보이는 동안(DeferResize)은 끈다 — 회색 선이 둘 서지 않게.
  if FDragging then
  begin
    Result := not FDeferResize;
  end
  else
  begin
    Result := FHover or FEdgeHot;
  end;
end;

procedure TSplitter.UpdateEdgeLine;
begin
  // 겹쳐 띄우는 것은 선 하나짜리 경계(HitExtent)뿐이다 — 띠가 넓으면 제 몸 안에 그린다(DoPaintD2D).
  if (FHitExtent > 0) and Visible and IsEdgeActive then
  begin
    if not Assigned(FEdgeLine) then
    begin
      FEdgeLine := TEdgeLine.Create(Self);
    end;

    FEdgeLine.ShowOver(Self, Align in [alLeft, alRight]);
  end
  else
  if Assigned(FEdgeLine) then
  begin
    FEdgeLine.Visible := False;
  end;
end;

procedure TSplitter.CancelPointerTracking;
begin
  inherited;

  { 주의: 버튼이 <b>실제로 떼어진</b> 뒤에만 접는다. 끄는 동안에도 이 통지가 온다(끌기 선 창을 만들 때 캡처가 잠깐
    옮겨간다) — 그때 접으면 끌기가 시작하자마자 꺼진다. 버튼 떼기를 받지 못하고 남은 끌기(끄는 도중 다른 창으로
    넘어갔다 온 경우)는 버튼 없이 마우스가 움직일 때 이리로 와서 취소된다. }
  if FDragging and ((GetAsyncKeyState(VK_LBUTTON) and $8000) = 0) then
  begin
    FinishDrag(False);
  end;
end;

procedure TSplitter.CancelDrag;
begin
  if FDragging then
  begin
    // 왼쪽 버튼이 아직 눌린 상태라면, 진짜 취소가 아니라 드래그 라인 창 생성 등으로
    // 캡처만 가짜로 바뀐 경우다 — 드래그를 유지하고 캡처를 되찾는다.
    if (GetAsyncKeyState(VK_LBUTTON) and $8000) <> 0 then
    begin
      MouseCapture := True;
      Exit;
    end;

    // 버튼이 떼진 상태에서의 캡처 해제 — 정상 종료다. 보류 크기를 적용하고 마무리한다.
    // (마우스업 시 WM_CAPTURECHANGED 가 WM_LBUTTONUP 보다 먼저 오는 경우가 있어, 여기서
    //  적용하지 않으면 이후 MouseUp 이 FDragging=False 를 보고 리사이즈를 건너뛴다.)
    FinishDrag(True);
  end;
end;

{ 드래그를 마무리한다. AApply=True 면 보류 중인 크기를 대상 컨트롤에 적용한다.
  MouseUp / CancelDrag(버튼 뗌) 양쪽에서 호출되며, FDragging 가드로 1회만 수행된다. }
procedure TSplitter.FinishDrag(AApply: Boolean);
begin
  if not FDragging then
  begin
    Exit;
  end;

  FDragging := False;
  HideDragLine;
  UpdateEdgeLine;

  if AApply and FDeferResize and (FDragPending > 0) then
  begin
    var LTarget := GetTargetControl;
    if LTarget <> nil then
    begin
      if Align in [alLeft, alRight] then
      begin
        LTarget.Width := FDragPending;
      end
      else
      begin
        LTarget.Height := FDragPending;
      end;
    end;

    if Parent <> nil then
    begin
      Parent.Realign;
    end;
  end;

  FDragPending := 0;

  { 크기가 확정되고 재배치까지 끝난 뒤에 알린다 — 도중에 부르면 받는 쪽이 옛 크기를 본다. }
  if AApply and Assigned(FOnMoved) then
  begin
    FOnMoved(Self);
  end;

  // 캡처 해제는 마지막 — WM_CAPTURECHANGED→CancelDrag 는 FDragging=False 라 no-op.
  if MouseCapture then
  begin
    MouseCapture := False;
  end;

  Invalidate;
end;

procedure TSplitter.WMCaptureChanged(var AMsg: TMessage);
begin
  inherited;

  CancelDrag;
end;

procedure TSplitter.CMCancelMode(var AMsg: TCMCancelMode);
begin
  inherited;

  CancelDrag;
end;

procedure TSplitter.ShowDragLine(AScreenPos: Integer);
var
  LForm: TCustomWinForm;
  LRect: TRect;
  LX, LY, LW, LH: Integer;
begin
  LForm := GetParentForm(Self);
  if LForm = nil then
    Exit;

  if Parent = nil then
    Exit;

  { 주의: 드래그 선의 길이는 <b>스플리터 자신의 범위</b>에 맞춘다.
    Parent.ClientRect 만 쓰면, 부모가 AdjustClientRect 로 영역을 예약할 때
    (TSplitPanel 의 헤더/푸터 스트립) ClientRect 는 그 예약을 모르므로 드래그 선이
    헤더·푸터 위까지 그어진다. 스플리터 자신은 정렬(Align)로 이미 예약된 영역 안에 들어와 있으므로,
    그 범위를 쓰면 부모가 무엇을 예약하든 자동으로 맞는다. }
  LRect := Parent.ClientRect;
  var LSelfTopLeft := ClientToScreen(Point(0, 0));

  if Align in [alLeft, alRight] then
  begin
    LX := AScreenPos;
    LY := LSelfTopLeft.Y;
    LW := System.Math.Max(1, MulDiv(FDragLineWidth, CurrentPPI, 96));
    LH := Height;
  end
  else
  begin
    LX := LSelfTopLeft.X;
    LY := AScreenPos;
    LW := Width;
    LH := System.Math.Max(1, MulDiv(FDragLineWidth, CurrentPPI, 96));
  end;

  if (LW <= 0) or (LH <= 0) then
    Exit;

  if not Assigned(FDragLine) then
  begin
    FDragLine := TGhostWindow.Create(LForm.Handle);
  end;

  { 주의: 굽는 것은 크기가 바뀔 때뿐이다 — 드래그 중에는 자리만 옮긴다 —
    마우스가 움직일 때마다 DIB 를 새로 만들어 채우지 않는다. }
  if (FDragLine.Width <> LW) or (FDragLine.Height <> LH) then
  begin
    var LLineCol := FDragLineColor;
    if LLineCol = clNone then
    begin
      // 호버 때 경계에 뜨는 회색 선과 같은 색 — 잡은 선이 그대로 따라오는 것으로 보이게.
      LLineCol := Theme('splitter.hover');
    end;

    FDragLine.Render(LW, LH,
      procedure(AD2D: TD2DCanvas)
      begin
        AD2D.FillRect(Rect(0, 0, LW, LH), LLineCol);
      end);
  end;

  FDragLine.MoveTo(Point(LX, LY));
  FDragLine.Show;
end;

procedure TSplitter.HideDragLine;
begin
  FreeAndNil(FDragLine);
end;

function TSplitter.GetTargetControl: TControl;
var
  I: Integer;
begin
  if FLinkedControl <> nil then
    Exit(FLinkedControl);

  { 이전 형제 컨트롤을 찾기 }
  Result := nil;
  if Parent = nil then
    Exit;

  for I := 0 to Parent.ControlCount - 1 do
  begin
    if Parent.Controls[I] = Self then
      Break;
    if Parent.Controls[I].Visible then
      Result := Parent.Controls[I];
  end;
end;

procedure TSplitter.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;
  if not FHover then
  begin
    FHover := True;
    ChangeVisualState(ssHover);
    Invalidate;
    UpdateEdgeLine;
  end;
end;

procedure TSplitter.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHover and not FDragging then
  begin
    FHover := False;
    ChangeVisualState(ssNormal);
    Invalidate;
    UpdateEdgeLine;
  end;
end;

{ 주의: 창 없는 컨트롤의 커서는 WM_SETCURSOR 가 아니라 여기서 정해진다 — 재정의하지 않아 생성자의 crSizeWE 가
  위·아래에 붙은 막대에서도 나왔다. Cursor 를 따로 정했으면 그 값이다. }
function TSplitter.CursorAt(X, Y: Single): TCursor;
begin
  Result := inherited CursorAt(X, Y);
  if (Result = crSizeWE) and (Align in [alTop, alBottom]) then
  begin
    Result := crSizeNS;
  end;
end;

procedure TSplitter.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if Align in [alLeft, alRight] then
    Winapi.Windows.SetCursor(Screen.Cursors[crSizeWE])
  else
    Winapi.Windows.SetCursor(Screen.Cursors[crSizeNS]);
  AMsg.Result := 1;
end;

procedure TSplitter.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
    Exit;

  StartDrag(Mouse.CursorPos);
end;

procedure TSplitter.StartDrag(const AScreenPt: TPoint);
begin
  var LTarget := GetTargetControl;
  if LTarget = nil then
  begin
    Exit;
  end;

  FDragging := True;
  FDragPending := 0;
  // 드래그 동안 마우스 캡처 — DeferResize 드래그 라인(topmost) 위로 커서가 지나가도
  // 이동/해제 이벤트가 끊기지 않도록 모든 마우스 메시지를 스플리터로 라우팅한다.
  MouseCapture := True;
  if Align in [alLeft, alRight] then
  begin
    FDragStart := AScreenPt.X;
    FDragOrigSize := LTarget.Width;
  end
  else
  begin
    FDragStart := AScreenPt.Y;
    FDragOrigSize := LTarget.Height;
  end;

  if FDeferResize then
  begin
    ShowDragLine(FDragStart);
  end;

  UpdateEdgeLine;
  Invalidate;
end;

procedure TSplitter.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LTarget: TControl;
  LDelta, LNewSize: Integer;
begin
  inherited;
  if not FDragging then
    Exit;

  LTarget := GetTargetControl;
  if LTarget = nil then
    Exit;

  if Align in [alLeft, alRight] then
  begin
    LDelta := Mouse.CursorPos.X - FDragStart;
    if Align = alRight then
      LDelta := -LDelta;
    LNewSize := FDragOrigSize + LDelta;
  end
  else
  begin
    LDelta := Mouse.CursorPos.Y - FDragStart;
    if Align = alBottom then
      LDelta := -LDelta;
    LNewSize := FDragOrigSize + LDelta;
  end;

  if LNewSize < FMinSize then
    LNewSize := FMinSize;
  if (FMaxSize > 0) and (LNewSize > FMaxSize) then
    LNewSize := FMaxSize;

  if FDeferResize then
  begin
    FDragPending := LNewSize;
    if Align in [alLeft, alRight] then
      ShowDragLine(Mouse.CursorPos.X)
    else
      ShowDragLine(Mouse.CursorPos.Y);
  end
  else
  begin
    if Align in [alLeft, alRight] then
      LTarget.Width := LNewSize
    else
      LTarget.Height := LNewSize;

    UpdateEdgeLine;
  end;
end;

procedure TSplitter.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;
  if FDragging then
  begin
    if not PtInRect(ClientRect, Point(AX, AY)) then
    begin
      FHover := False;
    end;

    FinishDrag(True);

    { 디자인타임에 끈 것 — 바뀐 비율이 DFM 에 남도록 디자이너에 알린다. }
    if csDesigning in ComponentState then
    begin
      var LForm := GetParentForm(Self);
      if Assigned(LForm) and Assigned(LForm.Designer) then
      begin
        LForm.Designer.Modified;
      end;
    end;
  end;
end;

procedure TSplitter.CMDesignHitTest(var AMsg: TCMDesignHitTest);
begin
  AMsg.Result := 0;
  if (Owner is TWinControl) and not (Owner is TCustomWinForm) and not (Owner is TCustomFrame) then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TSplitter.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LGripColor: TColor;
  LGripAlpha: Single;
begin
  { 상태 산정 — 드래그 > 호버 > 일반 }
  var LState := ssNormal;
  if FDragging then
  begin
    LState := ssPressed;
  end
  else
  if FHover then
  begin
    LState := ssHover;
  end;

  // 주의: 띠 가운데 선은 놓을 자리를 드래그 선이 따로 보이는 동안 평상시 모습으로 둔다 — 선이 둘 서지 않게.
  if (FGripStyle = sgsLine) and (FHotZone = 0) and FDragging and FDeferResize then
  begin
    LState := ssNormal;
  end;

  var LStyle := BlendedStyle(LState);

  { 배경 box — 미지정 시 기존 Theme('bg') 폴백 = 회귀 0 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 그립 색 — 캐스케이드(::scrollbar, 드래그 손잡이라는 점에서 그리드 스크롤바/줌 슬라이더
    썸과 같은 개념 재사용) > GripColor/HotColor 프로퍼티 > 테마 리터럴 순.
    평상시엔 GripColor(미지정 시 테마 splitter.line), 호버/드래그 시 HotColor(미지정 시 splitter.hover).
    평상시에도 은은히 보이게 해 발견성을 높인다. }
  var LGripStyle := ResolvedPartStyle('scrollbar', LState);
  if LState = ssNormal then
  begin
    if not ResolveStyleColor(PickColor(LGripStyle.Bg, FGripColor), Theme('splitter.line'), LGripColor) then
    begin
      LGripColor := Theme('splitter.line');
    end;
    LGripAlpha := 0.9;
  end
  else
  begin
    { 드래그 중이면 DragColor 를 먼저 본다 — 지정하지 않았으면 HotColor 로 떨어진다.
      호버와 드래그가 같은 색이면 끌고 있는 중인지 구분되지 않는다. }
    var LStateColor := FHotColor;
    if FDragging and (FDragColor <> clNone) then
    begin
      LStateColor := FDragColor;
    end;

    if not ResolveStyleColor(PickColor(LGripStyle.Bg, LStateColor), Theme('splitter.hover'), LGripColor) then
    begin
      LGripColor := Theme('splitter.hover');
    end;
    LGripAlpha := 1.0;
  end;

  var LHorz := not (Align in [alLeft, alRight]);   // 수평 스플리터(상/하 분할)

  // 주의: HitExtent 를 켠 스플리터는 <b>선 하나짜리 경계</b>다 — 몸통 전체를 선 색으로 칠한다. 잡는 범위는 훅이 넓힌다.
  //   주의: 두께로 판정하지 않는다: Sc(1) 이 배율에 따라 2px 로 반올림되면 「1px 이하」에 걸리지 않아 흰 바탕에
  //   가운데 선, 호버 시 파란 선이라는 일반 그립 그림으로 떨어진다.
  // 주의: 몸통은 호버·드래그에도 색을 바꾸지 않는다 — 1px 안에는 2px 를 그릴 수 없어, 잡을 수 있는 동안의 회색 2px
  //   선은 겹쳐 띄운다(UpdateEdgeLine). 평상시는 그대로다.
  if (FGripStyle <> sgsNone) and (FHitExtent > 0) then
  begin
    if not ResolveStyleColor(FGripColor, Theme('splitter.line'), LGripColor) then
    begin
      LGripColor := Theme('splitter.line');
    end;

    D2D.Clear(LGripColor);
    Exit;
  end;

  if FGripStyle = sgsHatch then
  begin
    { 주의: <b>색 폴백을 사선에 맞춰 바꾼다.</b> 45° 선은 안티에일리어싱에 무게를 크게 잃는다 —
      실측: <c>border</c>(#BDBDBD)는 거의 안 보이고, <c>border.strong</c>(#888888)
      으로도 화면에는 #959595 로 앉는다. 무늬는 <b>선</b>이 아니라 <b>질감</b>이라 같은
      회색이라도 훨씬 옅게 읽힌다. 지정한 색(<c>Grip.Color</c>/<c>HotColor</c>/<c>DragColor</c>)이
      있으면 그대로 쓴다. }
    if LState = ssNormal then
    begin
      if FGripColor = clNone then
      begin
        LGripColor := Theme('text.secondary');
      end;
    end
    else
    begin
      { 주의: 호버·드래그에 <c>accent</c>(파랑)를 쓰지 않는다 — 몸통을 가득 채운 무늬가 통째로
        파래지면 <b>내용보다 먼저 눈에 든다</b>. 점 세 개짜리 그립과 다른 점이다.
        같은 회색 계열에서 한 단계 짙게 해 「잡았다」만 알린다. }
      if (FHotColor = clNone) and (FDragColor = clNone) then
      begin
        LGripColor := Theme('text');
      end;
    end;

    { 주의: 사선 채움만 <b>몸통 전체</b>를 쓴다 — 그래서 HotZone 분기보다 앞에서 끝낸다.
      45° 로 한 방향만 긋는다(격자로 겹치면 무늬가 무거워 내용을 밀어낸다).
      x 절편을 -Height 부터 시작해야 왼쪽 위 모서리가 비지 않는다. }
    var LStep := MulDiv(Max(2, FGripSize), CurrentPPI, 96);
    var LWidth: Single := MulDiv(Max(1, FGripThickness), CurrentPPI, 96);

    D2D.PushClip(RectF(0, 0, Width, Height));
    try
      var LX := -Height;
      while LX < Width do
      begin
        D2D.DrawLine(LX, Height, LX + Height, 0, LGripColor, LGripAlpha, LWidth);
        Inc(LX, LStep);
      end;
    finally
      D2D.PopClip;
    end;

    Exit;
  end;

  if FHotZone > 0 then
  begin
    { HotZone > 0 — 넓어진 히트 폭 안에서 그립을 얇게 중앙 렌더한다(폭 전체를 채우지 않음).
      호버/드래그(강조) 시 그립 두께를 키워 더 도드라지게 한다. 두께는 96DPI 논리값을 현재 DPI 로 스케일. }
    { 두께는 프로퍼티다(GripThickness/GripHotThickness). }
    var LThickLogical := FGripThickness;
    if LState <> ssNormal then
    begin
      LThickLogical := FGripHotThickness;
    end;

    var LThick := MulDiv(LThickLogical, CurrentPPI, 96);
    if LThick < 1 then
    begin
      LThick := 1;
    end;

    var LHalfThick := LThick div 2;

    case FGripStyle of
      sgsLine:
      begin
        { 전체 길이 분할선 — 넓은 폭 안에서 중앙에 얇게 }
        if LHorz then
        begin
          var LCY := Height div 2;
          D2D.FillRoundRect(Rect(0, LCY - LHalfThick, Width, LCY - LHalfThick + LThick), LHalfThick, LGripColor, LGripAlpha);
        end
        else
        begin
          var LCX := Width div 2;
          D2D.FillRoundRect(Rect(LCX - LHalfThick, 0, LCX - LHalfThick + LThick, Height), LHalfThick, LGripColor, LGripAlpha);
        end;
      end;

      sgsDots:
      begin
        { 중앙 점 3개(교차축을 따라 배치). 강조 시 반경도 살짝 커진다. }
        var LR := Max(1, LThick div 2);
        var LGap := MulDiv(5, CurrentPPI, 96);
        if LHorz then
        begin
          var LCY := Height div 2;
          var LCX := Width div 2;
          for var I := -1 to 1 do
          begin
            D2D.FillCircle(LCX + I * LGap, LCY, LR, LGripColor, LGripAlpha);
          end;
        end
        else
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var I := -1 to 1 do
          begin
            D2D.FillCircle(LCX, LCY + I * LGap, LR, LGripColor, LGripAlpha);
          end;
        end;
      end;

      sgsBar:
      begin
        { 중앙 짧은 바(GripSize 길이). 넓은 폭 안에서 중앙에 얇게 }
        var LLen := MulDiv(FGripSize, CurrentPPI, 96);
        if LHorz then
        begin
          var LHalf := Min(LLen, Width) div 2;
          var LCX := Width div 2;
          var LCY := Height div 2;
          D2D.FillRoundRect(Rect(LCX - LHalf, LCY - LHalfThick, LCX + LHalf, LCY - LHalfThick + LThick), LHalfThick, LGripColor, LGripAlpha);
        end
        else
        begin
          var LHalf := Min(LLen, Height) div 2;
          var LCX := Width div 2;
          var LCY := Height div 2;
          D2D.FillRoundRect(Rect(LCX - LHalfThick, LCY - LHalf, LCX - LHalfThick + LThick, LCY + LHalf), LHalfThick, LGripColor, LGripAlpha);
        end;
      end;

      sgsGrip:
      begin
        { 격자형 손잡이 — 점 2행×3열. 점 하나짜리 sgsDots 보다 "잡는 곳"이라는 인상이
          강하다(전형적인 리사이즈 그립 모티프). 강조 시 반경도 살짝 커진다. }
        var LR := Max(1, LThick div 2);
        var LGap := MulDiv(5, CurrentPPI, 96);
        var LRowGap := MulDiv(4, CurrentPPI, 96);
        if LHorz then
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var LRow := 0 to 1 do
          begin
            var LY := LCY + (LRow * 2 - 1) * LRowGap div 2;
            for var LCol := -1 to 1 do
            begin
              D2D.FillCircle(LCX + LCol * LGap, LY, LR, LGripColor, LGripAlpha);
            end;
          end;
        end
        else
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var LCol := 0 to 1 do
          begin
            var LX := LCX + (LCol * 2 - 1) * LRowGap div 2;
            for var LRow := -1 to 1 do
            begin
              D2D.FillCircle(LX, LCY + LRow * LGap, LR, LGripColor, LGripAlpha);
            end;
          end;
        end;
      end;
    end;
    // sgsNone: 배경만(그립 없음)
  end
  else
  begin
    case FGripStyle of
      sgsLine:
      begin
        { 전체 길이 분할선 — 잡을 수 있는 동안(호버·끌기)만 같은 자리에 2px 로 굵힌다. }
        if LState <> ssNormal then
        begin
          var LThick := Max(1, MulDiv(EDGE_ACTIVE_WIDTH, CurrentPPI, 96));
          if LHorz then
          begin
            var LTop := (Height - LThick) div 2;
            D2D.FillRect(Rect(0, LTop, Width, LTop + LThick), LGripColor, LGripAlpha);
          end
          else
          begin
            var LLeft := (Width - LThick) div 2;
            D2D.FillRect(Rect(LLeft, 0, LLeft + LThick, Height), LGripColor, LGripAlpha);
          end;
        end
        else
        if LHorz then
        begin
          D2D.DrawHLine(0, Width, Height div 2, LGripColor, LGripAlpha);
        end
        else
        begin
          D2D.DrawVLine(Width div 2, 0, Height, LGripColor, LGripAlpha);
        end;
      end;

      sgsDots:
      begin
        { 중앙 점 3개(교차축을 따라 배치).
          주의: LR/LGap 도 DPI 스케일한다 — 리터럴(1·5)로 두면 고DPI 에서 점 간격이 커지지 않아
          HotZone 갈래의 같은 렌더(MulDiv)와 어긋난다. }
        var LR := Max(1, MulDiv(1, CurrentPPI, 96));
        var LGap := MulDiv(5, CurrentPPI, 96);
        if LHorz then
        begin
          var LCY := Height div 2;
          var LCX := Width div 2;
          for var I := -1 to 1 do
          begin
            D2D.FillCircle(LCX + I * LGap, LCY, LR, LGripColor, LGripAlpha);
          end;
        end
        else
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var I := -1 to 1 do
          begin
            D2D.FillCircle(LCX, LCY + I * LGap, LR, LGripColor, LGripAlpha);
          end;
        end;
      end;

      sgsBar:
      begin
        { 중앙 짧은 바(GripSize 길이). 주의: 두께도 DPI 스케일(위와 같은 이유). }
        var LHalfThick := Max(1, MulDiv(1, CurrentPPI, 96));
        if LHorz then
        begin
          var LHalf := Min(MulDiv(FGripSize, CurrentPPI, 96), Width) div 2;
          var LCX := Width div 2;
          var LY := Height div 2;
          D2D.FillRoundRect(Rect(LCX - LHalf, LY - LHalfThick, LCX + LHalf, LY + LHalfThick), LHalfThick, LGripColor, LGripAlpha);
        end
        else
        begin
          var LHalf := Min(MulDiv(FGripSize, CurrentPPI, 96), Height) div 2;
          var LCY := Height div 2;
          var LX := Width div 2;
          D2D.FillRoundRect(Rect(LX - LHalfThick, LCY - LHalf, LX + LHalfThick, LCY + LHalf), LHalfThick, LGripColor, LGripAlpha);
        end;
      end;

      sgsGrip:
      begin
        { 격자형 손잡이 — 점 2행×3열(HotZone 갈래와 같은 모양). }
        var LR := Max(1, MulDiv(1, CurrentPPI, 96));
        var LGap := MulDiv(5, CurrentPPI, 96);
        var LRowGap := MulDiv(4, CurrentPPI, 96);
        if LHorz then
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var LRow := 0 to 1 do
          begin
            var LY := LCY + (LRow * 2 - 1) * LRowGap div 2;
            for var LCol := -1 to 1 do
            begin
              D2D.FillCircle(LCX + LCol * LGap, LY, LR, LGripColor, LGripAlpha);
            end;
          end;
        end
        else
        begin
          var LCX := Width div 2;
          var LCY := Height div 2;
          for var LCol := 0 to 1 do
          begin
            var LX := LCX + (LCol * 2 - 1) * LRowGap div 2;
            for var LRow := -1 to 1 do
            begin
              D2D.FillCircle(LX, LCY + LRow * LGap, LR, LGripColor, LGripAlpha);
            end;
          end;
        end;
      end;
    end;
    // sgsNone: 배경만(그립 없음)
  end;
end;

procedure TSplitter.ThemeChanged;
begin
  GiveColor(Theme('bg'));
  inherited;
end;

function TSplitter.UIARole: TUIARole;
begin
  // 분할바 — 전용 UIA 역할이 없어 Pane 으로 최소 노출.
  Result := urPane;
end;

function TSplitter.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSplitter.UIAValue: string;
begin
  Result := '';
end;

function TSplitter.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TSplitter.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSplitter.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TSplitter.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSplitter.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TSplitter.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSplitter.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TSplitter.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TSplitter.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TSplitter.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TSplitter.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TSplitter.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSplitter.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSplitter.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TSplitter.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSplitter.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TSplitter.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSplitter.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TSplitter]);

end.
