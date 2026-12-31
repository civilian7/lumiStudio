/// <summary>Windowless scroll helper. Content-type platform controls hold one each and delegate scroll state, computation,
///   input and overlay rendering to it. Overlay display policy: shown when (focused) or (hovering over the scroll bar
///   track area) and there is overflow (if AutoHide=False, overflow alone always shows it).</summary>
unit Vcl.ScrollController;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.Types,
  System.Math,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Direct2D,
  Vcl.ScrollBarRenderer,
  Vcl.Themes;
{$ENDREGION}

type
  /// <summary>
  ///   Auto-repeat timer calling a callback at fixed intervals while a button is held. Shared wherever "keep
  ///   going while held" is needed, such as scroll bar arrows.
  /// </summary>
  /// <remarks>
  ///   Uses a Win32 timer set on the owner control's handle instead of TTimer: this object is not a VCL component,
  ///   so it has no owner and there is no clear point to free a TTimer safely.
  ///
  ///   Warning: do not use the return value of <c>SetTimer</c> as the timer ID. With a non-NULL hWnd the
  ///   return value is only "a nonzero integer meaning success" and the real ID is the nIDEvent passed.
  ///   Storing the return value made the ID comparison in the callback never match, so repetition never ran, and
  ///   KillTimer got the wrong ID so the timer did not die.
  /// </remarks>
  TScrollRepeater = class
  private
    FOwner: TWinControl;
    FTimerId: UINT_PTR;
    FWnd: HWND;

    FOnRepeat: TNotifyEvent;
  public
    /// <summary>Creates with the owner control (the window to set the timer on).</summary>
    /// <param name="AOwner">Control to set the timer on. It needs a handle to start.</param>
    constructor Create(AOwner: TWinControl);
    destructor Destroy; override;

    /// <summary>
    ///   Starts repeating. The first firing is after <c>REPEAT_DELAY</c>, then at <c>REPEAT_INTERVAL</c> intervals.
    ///   Restarts if already running.
    /// </summary>
    /// <returns>True if the timer was set. False if there is no handle or it failed.</returns>
    function  Start: Boolean;
    /// <summary>Stops repeating. Does nothing if not running.</summary>
    procedure Stop;
    /// <summary>Whether repeating now.</summary>
    function  Active: Boolean;

    /// <summary>Called on every repeat.</summary>
    property OnRepeat: TNotifyEvent read FOnRepeat write FOnRepeat;
  end;

  /// <summary>What caused the scroll, so event receivers can respond differently by cause.</summary>
  TScrollCause = (
    /// <summary>Code changed the offset directly (including ScrollTo*).</summary>
    sccProgram,
    /// <summary>Mouse wheel.</summary>
    sccWheel,
    /// <summary>Arrow button (one step or auto-repeat).</summary>
    sccArrow,
    /// <summary>Click in the empty track (page move).</summary>
    sccTrackPage,
    /// <summary>Thumb drag.</summary>
    sccThumbDrag
  );

  /// <summary>State bundle passed by scroll events.</summary>
  TScrollEventInfo = record
    /// <summary>True if the vertical axis.</summary>
    Vertical: Boolean;
    /// <summary>Cause.</summary>
    Cause: TScrollCause;
    /// <summary>Offset after the change.</summary>
    Offset: Integer;
    /// <summary>Maximum possible offset (= ContentSize - ViewSize, at least 0).</summary>
    MaxOffset: Integer;
    /// <summary>Total content length.</summary>
    ContentSize: Integer;
    /// <summary>Visible length.</summary>
    ViewSize: Integer;
  end;

  /// <summary>Scroll notification, with cause and position.</summary>
  TScrollInfoEvent = procedure(ASender: TObject; const AInfo: TScrollEventInfo) of object;

  /// <summary>
  ///   Asks for the hint text of a scroll position. Leaving an empty string shows no hint.
  /// </summary>
  /// <param name="ASender">The control that exposed the event.</param>
  /// <param name="AInfo">Current scroll state.</param>
  /// <param name="AText">Text to show (the input value is an empty string).</param>
  TScrollHintEvent = procedure(ASender: TObject; const AInfo: TScrollEventInfo;
    var AText: string) of object;
  /// <summary>Scroll bar display options</summary>
  TScrollBarVisible = (
    sbvNone,
    sbvVertical,
    sbvHorizontal,
    sbvBoth
  );

  /// <summary>Scroll bar render metrics; the actual definition moved to <see cref="Vcl.ScrollBarRenderer"/>.
  ///   Kept as an alias so existing references (including external controls such as TextEditor) do not break.
  ///   New code should use <c>Vcl.ScrollBarRenderer.TScrollBarMetrics</c> directly.</summary>
  TScrollBarMetrics = Vcl.ScrollBarRenderer.TScrollBarMetrics;

  /// <summary>Windowless scroll controller. Receives the viewport size from the owner and handles delegated mouse,
  ///   wheel and paint. It has no handle of its own and uses only owner.Invalidate/MouseCapture.</summary>
  TScrollController = class
  strict private
    /// Shape and geometry are all handled by TScrollBarRenderer (the single source); constants are not copied here.
    /// Wheel and arrow steps are behavior, not shape, so they stay as the controller's own values (96 DPI logical
    /// values).
    const WHEEL_STEP = 40;
  strict private
    FPPI: Integer;
    FOwner: TControl;
    FAutoHide: Boolean;
    FBarBounds: TRect;
    FContentHeight: Integer;
    FContentWidth: Integer;
    FHAreaHover: Boolean;
    FHDragOffStart: Integer;
    FHDragStart: Integer;
    FHDragging: Boolean;
    FHHover: Boolean;
    FHasFocus: Boolean;
    FHovered: Boolean;
    FOffsetX: Integer;
    FOffsetY: Integer;

    { Wheel delta not yet filling one notch. Warning: high resolution wheels (precision touchpads etc.) send small
      values below 120, so they are not discarded but accumulated and moved when a notch fills. }
    FWheelRemX: Integer;
    FWheelRemY: Integer;
    FVAreaHover: Boolean;
    FViewHeight: Integer;
    FViewLeft: Integer;
    FViewTop: Integer;
    FViewWidth: Integer;
    FVDragOffStart: Integer;
    FVDragStart: Integer;
    FVDragging: Boolean;
    FVHover: Boolean;
    FVisible: TScrollBarVisible;

    FOnScroll: TNotifyEvent;
    FOnScrollInfo: TScrollInfoEvent;
    FOnMarkDraw: TScrollMarkDrawEvent;
    FMarkSender: TObject;
    FVMarks: TScrollMarks;
    FHMarks: TScrollMarks;
    FCause: TScrollCause;
    FCauseVertical: Boolean;

    procedure ClampOffsets;
    procedure DoScroll;
    function  GetHScrollBarRect: TRect;
    function  GetHThumbRect: TRect;
    function  GetVScrollBarRect: TRect;
    function  GetVThumbRect: TRect;
    /// <summary>Makes a snapshot of the current state of the vertical/horizontal scroll bar (values passed to the
/// renderer).</summary>
    function  VState: TScrollBarState;
    function  HState: TScrollBarState;
    procedure SetHasFocus(AValue: Boolean);
    procedure SetCause(ACause: TScrollCause; AVertical: Boolean);
    procedure SetOffsetX(AValue: Integer);
    procedure SetOffsetY(AValue: Integer);
  private
    { Arrow auto-repeat: keeps scrolling while held (Windows behavior).
      Uses a Win32 timer on the owner control's handle instead of TTimer. The controller is not a VCL component,
      so it has no owner and there is no clear point to free a TTimer safely.
      Warning: must be private, not strict private: the unit-level timer callback (a global function)
        reads these members (strict blocks even the same unit). }
    FRepeatPart: TScrollBarPart;   // arrow being repeated (sbpNone = no repeat)
    FRepeatVertical: Boolean;        // whether the pressed arrow belongs to the vertical bar (axis decision)
    FRepeater: TScrollRepeater;

    procedure ArrowStep(APart: TScrollBarPart);
    procedure RepeatStep(ASender: TObject);
    procedure StartRepeat(APart: TScrollBarPart; AVertical: Boolean);
    procedure StopRepeat;
  public
    constructor Create(AOwner: TControl);
    destructor Destroy; override;

    /// <summary>Returns the total content height (pixels) including the part overflowing the viewport.</summary>
    function  ContentHeight: Integer;
    /// <summary>Returns the total content width (pixels) including the part overflowing the viewport.</summary>
    function  ContentWidth: Integer;
    /// <summary>Scroll bar width (pixels) scaled to the current PPI. The owner uses it to reserve layout
/// margin.</summary>
    function  EffectiveScrollBarWidth: Integer;
    /// <summary>True if the horizontal scroll bar is allowed and the content width exceeds the viewport
/// width.</summary>
    function  HasH: Boolean;
    /// <summary>True if the vertical scroll bar is allowed and the content height exceeds the viewport
/// height.</summary>
    function  HasV: Boolean;
    /// <summary>True while the thumb of the horizontal or vertical scroll bar is being dragged.</summary>
    function  IsDragging: Boolean;
    /// <summary>Determines whether host client coordinates fall in the input area of either scroll bar.</summary>
    function  IsScrollBarHit(AX, AY: Integer): Boolean;
    /// <summary>Returns content width minus viewport width (at least 0).</summary>
    function  MaxOffsetX: Integer;
    /// <summary>Returns content height minus viewport height (at least 0).</summary>
    function  MaxOffsetY: Integer;
    /// <summary>On a left button press on a scroll bar, starts a thumb drag or handles the arrow or track
/// action.</summary>
    /// <returns>True if the left button input was handled by a scroll bar.</returns>
    function  MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean;
    /// <summary>When the mouse enters the host, turns on the hover state and requests a repaint.</summary>
    procedure MouseEnter;
    /// <summary>When the mouse leaves the host, clears the hover state of host and scroll bars and requests a
/// repaint.</summary>
    procedure MouseLeave;
    /// <summary>Moves the dragged thumb to the mouse position, or updates the hover state of scroll bar and
/// thumb.</summary>
    /// <returns>True while dragging the thumb. False when only updating hover.</returns>
    function  MouseMove(AShift: TShiftState; AX, AY: Integer): Boolean;
    /// <summary>On button release, ends the thumb drag and arrow auto-repeat.</summary>
    /// <returns>True if it was in thumb drag or arrow repeat state.</returns>
    function  MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean;
    /// <summary>Accumulates wheel delta by notches and scrolls vertically. With Shift, scrolls
/// horizontally.</summary>
    /// <returns>True if the chosen axis has a scroll bar. The input is consumed even before the delta fills a
    /// notch.</returns>
    function  MouseWheel(AShift: TShiftState; AWheelDelta: Integer): Boolean;
    /// <summary>Draws the scroll bars according to the auto-hide conditions. A hovered or dragged bar is drawn
/// expanded.</summary>
    procedure Paint(AD2D: TD2DCanvas);
    /// <summary>Adds the per-axis movement to the current offset, limits it to the range, and notifies once if the
/// position changed.</summary>
    procedure ScrollBy(ADX, ADY: Integer);
    /// <summary>Sets the reference area for placing the vertical bar at the right and the horizontal bar at the
/// bottom.</summary>
    /// <remarks>Warning: <c>SetViewport</c> and <c>SetViewportSize</c> overwrite this area, so call it after
    /// setting the viewport.</remarks>
    procedure SetBarBounds(const ARect: TRect);
    /// <summary>Sets the total content size and limits the offset to the new range without scroll
/// notification.</summary>
    procedure SetContentSize(AWidth, AHeight: Integer);
    /// <summary>Sets the viewport position and size, and matches the scroll bar placement area to the same
/// rectangle.</summary>
    /// <remarks>The offset is limited to the new range without scroll notification.</remarks>
    procedure SetViewport(const ARect: TRect);
    /// <summary>Sets a viewport with origin (0, 0). The scroll bar placement area and offset are updated the same way
/// as <c>SetViewport</c>.</summary>
    procedure SetViewportSize(AWidth, AHeight: Integer);
    /// <summary>Returns the current viewport area in host client coordinates.</summary>
    function  ViewportRect: TRect;

    /// <summary>If True (default), scroll bars are drawn only when (focused) or (hovering over the scroll bar track
    /// area) (auto-hide overlay). If False, always shown when content overflows (for cases needing permanent
    /// scroll bars, such as editors/memos).</summary>
    property AutoHide: Boolean read FAutoHide write FAutoHide;
    /// <summary>Whether the owner control has focus. If True, the scroll bar shows even with AutoHide (focused ||
    /// hovering over the scroll bar area). Updated by the owner (TScrollControl) in DoEnter/DoExit.</summary>
    property HasFocus: Boolean read FHasFocus write SetHasFocus;
    /// <summary>Whether the mouse is inside the host control. Updated in <c>MouseEnter</c> and
/// <c>MouseLeave</c>.</summary>
    property Hovered: Boolean read FHovered;
    /// <summary>Horizontal scroll distance from the content's left (pixels). Assigned values are limited between 0 and
/// the maximum horizontal offset.</summary>
    property OffsetX: Integer read FOffsetX write SetOffsetX;
    /// <summary>Vertical scroll distance from the content's top (pixels). Assigned values are limited between 0 and
/// the maximum vertical offset.</summary>
    property OffsetY: Integer read FOffsetY write SetOffsetY;
    /// <summary>Current DPI (pixels/inch). The owner sets it to CurrentPPI on entering paint/layout. Default
/// 96.</summary>
    property PPI: Integer read FPPI write FPPI;
    /// <summary>Sets the axes on which scroll bars are allowed. A bar becomes a display candidate when that axis'
/// content exceeds the viewport.</summary>
    property ScrollBarVisible: TScrollBarVisible read FVisible write FVisible;

    /// <summary>Called with the host control as Sender when scrolling changes the offset.</summary>
    property OnScroll: TNotifyEvent read FOnScroll write FOnScroll;
    /// <summary>Scroll notification (with cause and position). Called right after <c>OnScroll</c>.</summary>
    property OnScrollInfo: TScrollInfoEvent read FOnScrollInfo write FOnScrollInfo;
    /// <summary>Scroll bar custom drawing callback, passed to the renderer as is.</summary>
    property OnMarkDraw: TScrollMarkDrawEvent read FOnMarkDraw write FOnMarkDraw;
    /// <summary>Object passed as Sender of custom drawing and info events (usually the host control).</summary>
    property MarkSender: TObject read FMarkSender write FMarkSender;
    /// <summary>Position markers shown on the vertical scroll bar.</summary>
    property VMarks: TScrollMarks read FVMarks write FVMarks;
    /// <summary>Position markers shown on the horizontal scroll bar.</summary>
    property HMarks: TScrollMarks read FHMarks write FHMarks;
    /// <summary>Makes the current scroll state bundle.</summary>
    /// <param name="AVertical">True for the vertical axis.</param>
    function  ScrollInfo(AVertical: Boolean): TScrollEventInfo;
    /// <summary>The same scroll bar state passed to the renderer. The host uses it for coordinate
/// computation.</summary>
    /// <param name="AVertical">True for the vertical axis.</param>
    function  BarState(AVertical: Boolean): TScrollBarState;
      /// <summary>When the scroll bar track (empty area, neither thumb nor arrow) is pressed.</summary>
    /// <param name="AVertical">True for the vertical scroll bar.</param>
    /// <param name="APos">Pressed point (Y if vertical, X if horizontal). Control coordinates.</param>
    /// <param name="APage">True to move one screen (old behavior), False to jump to that spot.</param>
    /// <remarks>
    ///   Warning: jumping is the default: it moves so the pressed point becomes the middle of the
    ///   thumb. In long lists one press reaches an approximate position instead of pressing screen by screen many
    ///   times.
    ///   <para>The old behavior of one screen at a time comes with <c>Shift</c>-click
    ///   (<c>PageUp</c>/<c>PageDown</c> keys are unchanged).</para>
    /// </remarks>
    procedure TrackClick(AVertical: Boolean; APos: Integer; APage: Boolean);
    /// <summary>Current thumb area (host client coordinates).</summary>
    /// <param name="AVertical">True for the vertical axis.</param>
    function  ThumbRect(AVertical: Boolean): TRect;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;   // FreeAndNil
{$ENDREGION}

type
  // TControl.MouseCapture 는 protected — cracker 로 접근
  TControlCracker = class(TControl);

const
  /// 화살표를 누르고 있을 때 첫 반복까지의 지연(ms) — Windows 키보드 반복 관례와 동일.
  REPEAT_DELAY = 400;
  /// 이후 반복 간격(ms).
  REPEAT_INTERVAL = 50;
  /// <summary>
  ///   화살표 반복 타이머의 ID. <b>직접 정한 상수를 쓴다</b> — 소유 컨트롤 핸들 안에서만
  ///   유일하면 되고, KillTimer 에도 이 값을 그대로 넘긴다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>SetTimer</c> 의 반환값을 ID 로 쓰면 안 된다. hWnd 가 non-NULL 이면 반환값은
  ///   "성공했다는 0 아닌 정수"일 뿐 타이머 ID 가 아니며, 실제 ID 는 <b>넘긴 nIDEvent</b> 다.
  ///   반환값을 저장했더니 콜백의 ID 비교가 영원히 불일치해 반복이 한 번도 돌지 않았고,
  ///   KillTimer 도 엉뚱한 ID 라 타이머가 죽지 않았다.
  /// </remarks>
  { 주의: 주인 컨트롤의 창에 거는 타이머라 그 컨트롤이 쓰는 ID 와 겹치면 안 된다. 1 은 메모의 캐럿 타이머다 —
    겹치면 화살표를 누르는 순간 캐럿 타이머가 덮이고, 손을 떼면 죽는다(캐럿이 멈춘다). }
  REPEAT_TIMER_ID = $53435201;

{$REGION 'TScrollRepeater'}
{ Win32 타이머 콜백은 전역 함수라 인스턴스를 알 수 없다. 살아 있는 repeater 목록을
  전역으로 두고 (HWND, TimerId) 로 대상을 찾는다. 동시에 반복되는 것은 보통 1개
  (마우스 버튼 1개)지만 여러 폼이 떠 있을 수 있어 리스트로 관리한다. }
var
  GRepeaters: TList<TObject> = nil;

procedure ScrollRepeatProc(AWnd: HWND; AMsg: UINT; AId: UINT_PTR; ATick: DWORD); stdcall;
begin
  if GRepeaters = nil then
  begin
    Exit;
  end;

  for var LObj in GRepeaters do
  begin
    var LRep := TScrollRepeater(LObj);
    { 타이머 ID 는 모두 같은 상수를 쓰므로 <b>창 핸들</b>로 대상을 가린다. }
    if (LRep.FTimerId = AId) and (LRep.FWnd = AWnd) then
    begin
      { 첫 발화 후에는 짧은 간격으로 바꾼다(지연 → 연속). }
      Winapi.Windows.SetTimer(AWnd, AId, REPEAT_INTERVAL, @ScrollRepeatProc);

      if Assigned(LRep.FOnRepeat) then
      begin
        LRep.FOnRepeat(LRep.FOwner);
      end;

      Exit;
    end;
  end;
end;

constructor TScrollRepeater.Create(AOwner: TWinControl);
begin
  inherited Create;
  FOwner := AOwner;
end;

destructor TScrollRepeater.Destroy;
begin
  { 타이머가 살아 있으면 해제된 인스턴스를 콜백이 참조한다 — 반드시 정리. }
  Stop;

  inherited;
end;

function TScrollRepeater.Active: Boolean;
begin
  Result := FTimerId <> 0;
end;

function TScrollRepeater.Start: Boolean;
begin
  Stop;

  Result := False;
  if not Assigned(FOwner) or not FOwner.HandleAllocated then
  begin
    Exit;
  end;

  if GRepeaters = nil then
  begin
    GRepeaters := TList<TObject>.Create;
  end;

  if GRepeaters.IndexOf(Self) < 0 then
  begin
    GRepeaters.Add(Self);
  end;

  FTimerId := REPEAT_TIMER_ID;
  FWnd := FOwner.Handle;

  if Winapi.Windows.SetTimer(FWnd, REPEAT_TIMER_ID, REPEAT_DELAY, @ScrollRepeatProc) = 0 then
  begin
    Stop;
    Exit;
  end;

  Result := True;
end;

procedure TScrollRepeater.Stop;
begin
  if (FTimerId <> 0) and (FWnd <> 0) then
  begin
    Winapi.Windows.KillTimer(FWnd, FTimerId);
  end;

  FWnd := 0;
  FTimerId := 0;

  if Assigned(GRepeaters) then
  begin
    GRepeaters.Remove(Self);
  end;
end;
{$ENDREGION}

{$REGION 'TScrollController'}
constructor TScrollController.Create(AOwner: TControl);
begin
  inherited Create;
  FOwner := AOwner;
  FPPI := 96;
  FVisible := sbvVertical;
  FAutoHide := True;   // 기본: hover 중에만 표시(오버레이). 메모 등은 False 로 상시 표시.
  FRepeatPart := sbpNone;
  FCause := sccProgram;
  FCauseVertical := True;
end;

destructor TScrollController.Destroy;
begin
  { 반복 타이머가 살아 있으면 해제된 인스턴스를 콜백이 참조한다 — 반드시 정리. }
  StopRepeat;
  FreeAndNil(FRepeater);

  inherited;
end;

procedure TScrollController.ArrowStep(APart: TScrollBarPart);
begin
  var LStep := MulDiv(WHEEL_STEP, FPPI, 96);

  { 주의: 어느 축을 움직일지는 FRepeatVertical(=눌린 화살표가 세로바의 것인지)로 판단한다.
    HasV 로 가르면 세로·가로 스크롤바가 <b>둘 다 있는</b> 컨트롤에서는
    HasV 가 항상 True 라 가로 화살표를 눌러도 세로로 스크롤된다. }
  SetCause(sccArrow, FRepeatVertical);

  case APart of
    sbpArrowLess:
      begin
        if FRepeatVertical then
        begin
          SetOffsetY(FOffsetY - LStep);
        end
        else
        begin
          SetOffsetX(FOffsetX - LStep);
        end;
      end;

    sbpArrowMore:
      begin
        if FRepeatVertical then
        begin
          SetOffsetY(FOffsetY + LStep);
        end
        else
        begin
          SetOffsetX(FOffsetX + LStep);
        end;
      end;
  end;
end;

{ 반복 타이머가 발화할 때마다 호출된다. }
procedure TScrollController.RepeatStep(ASender: TObject);
begin
  ArrowStep(FRepeatPart);
end;

procedure TScrollController.StartRepeat(APart: TScrollBarPart; AVertical: Boolean);
begin
  StopRepeat;

  FRepeatVertical := AVertical;

  if not (APart in [sbpArrowLess, sbpArrowMore]) then
  begin
    Exit;
  end;

  if (FOwner = nil) or not (FOwner is TWinControl) then
  begin
    Exit;
  end;

  { 누른 채 컨트롤 밖으로 나가도 MouseUp 을 받으려면 캡처가 필요하다. 캡처가 없으면
    바깥에서 버튼을 떼는 순간 StopRepeat 이 호출되지 않아 반복이 계속 돈다.
    (VCL 은 WM_LBUTTONUP 에서 MouseCapture 를 자동 해제하므로 해제 코드는 불필요) }
  TControlCracker(FOwner).MouseCapture := True;

  FRepeatPart := APart;

  if not Assigned(FRepeater) then
  begin
    FRepeater := TScrollRepeater.Create(TWinControl(FOwner));
    FRepeater.OnRepeat := RepeatStep;
  end;

  { 타이머를 못 걸어도 누른 순간의 1스텝은 이미 처리됐다 — 반복만 포기한다. }
  FRepeater.Start;
end;

procedure TScrollController.StopRepeat;
begin
  if Assigned(FRepeater) then
  begin
    FRepeater.Stop;
  end;

  FRepeatPart := sbpNone;
end;

procedure TScrollController.ClampOffsets;
begin
  if FOffsetY > MaxOffsetY then
  begin
    FOffsetY := MaxOffsetY;
  end;

  if FOffsetY < 0 then
  begin
    FOffsetY := 0;
  end;

  if FOffsetX > MaxOffsetX then
  begin
    FOffsetX := MaxOffsetX;
  end;

  if FOffsetX < 0 then
  begin
    FOffsetX := 0;
  end;
end;

function TScrollController.ContentHeight: Integer;
begin
  Result := FContentHeight;
end;

function TScrollController.ContentWidth: Integer;
begin
  Result := FContentWidth;
end;

function TScrollController.EffectiveScrollBarWidth: Integer;
begin
  // 자리 차지 폭(얇은 띠)이다. 확장되면 렌더러가 안쪽으로 넓혀 내용 위에 겹쳐 그리므로
  // 이 값을 예약하는 owner 에서 호버 시 리플로우가 생기지 않는다.
  Result := TScrollBarRenderer.BarThickness(FPPI);
end;

function TScrollController.VState: TScrollBarState;
begin
  Result := Default(TScrollBarState);
  Result.Orientation := sboVertical;
  Result.Bounds      := GetVScrollBarRect;
  Result.ContentSize := FContentHeight;
  Result.ViewSize    := FViewHeight;
  Result.Offset      := FOffsetY;
  Result.PPI         := FPPI;
  Result.Expanded    := FVAreaHover or FVDragging;
  Result.ThumbHot    := FVHover;
  Result.Dragging    := FVDragging;
  Result.HotArrow    := sbpNone;
  Result.ShowArrows  := True;
  Result.Marks       := FVMarks;
end;

function TScrollController.HState: TScrollBarState;
begin
  Result := Default(TScrollBarState);
  Result.Orientation := sboHorizontal;
  Result.Bounds      := GetHScrollBarRect;
  Result.ContentSize := FContentWidth;
  Result.ViewSize    := FViewWidth;
  Result.Offset      := FOffsetX;
  Result.PPI         := FPPI;
  Result.Expanded    := FHAreaHover or FHDragging;
  Result.ThumbHot    := FHHover;
  Result.Dragging    := FHDragging;
  Result.HotArrow    := sbpNone;
  Result.ShowArrows  := True;
end;

function TScrollController.BarState(AVertical: Boolean): TScrollBarState;
begin
  if AVertical then
  begin
    Result := VState;
  end
  else
  begin
    Result := HState;
  end;
end;

procedure TScrollController.TrackClick(AVertical: Boolean; APos: Integer;
  APage: Boolean);
begin
  SetCause(sccTrackPage, AVertical);

  if APage then
  begin
    { 옛 동작 — 한 화면씩. Shift 를 누른 채 누른 경우다. }
    if AVertical then
    begin
      if APos < TScrollBarRenderer.ThumbRect(VState).Top then
      begin
        SetOffsetY(FOffsetY - FViewHeight);
      end
      else
      begin
        SetOffsetY(FOffsetY + FViewHeight);
      end;
    end
    else
    begin
      if APos < TScrollBarRenderer.ThumbRect(HState).Left then
      begin
        SetOffsetX(FOffsetX - FViewWidth);
      end
      else
      begin
        SetOffsetX(FOffsetX + FViewWidth);
      end;
    end;

    Exit;
  end;

  { 주의: 기하는 렌더러에게 묻는다 — 화살표가 있고 없고에 따라 트랙이 짧아지므로 여기서 다시
    계산하면 누른 자리와 그림이 어긋난다(MouseDown 의 HitTest 와 같은 이유). }
  var LState := VState;
  if not AVertical then
  begin
    LState := HState;
  end;

  var LTrack := TScrollBarRenderer.TrackRect(LState);
  var LThumb := TScrollBarRenderer.ThumbRect(LState);

  { 누른 곳이 썸의 <b>가운데</b>가 되게 한다 — 썸의 끝을 맞추면 누른 자리보다 한쪽으로
    치우쳐 보인다. 움직일 수 있는 폭은 트랙에서 썸 길이를 뺀 만큼뿐이다. }
  var LPos: Integer;
  var LSpan: Integer;
  var LMax: Integer;

  if AVertical then
  begin
    LPos := APos - LTrack.Top - LThumb.Height div 2;
    LSpan := LTrack.Height - LThumb.Height;
    LMax := MaxOffsetY;
  end
  else
  begin
    LPos := APos - LTrack.Left - LThumb.Width div 2;
    LSpan := LTrack.Width - LThumb.Width;
    LMax := MaxOffsetX;
  end;

  { 썸이 트랙을 꽉 채우면 옮길 자리가 없다 — 0 으로 나누지 않는다. }
  if LSpan <= 0 then
  begin
    Exit;
  end;

  var LOffset := Round(LPos / LSpan * LMax);

  if AVertical then
  begin
    SetOffsetY(LOffset);
  end
  else
  begin
    SetOffsetX(LOffset);
  end;
end;

function TScrollController.ThumbRect(AVertical: Boolean): TRect;
begin
  Result := TScrollBarRenderer.ThumbRect(BarState(AVertical));
end;

function TScrollController.ScrollInfo(AVertical: Boolean): TScrollEventInfo;
begin
  Result.Vertical := AVertical;
  Result.Cause := FCause;

  if AVertical then
  begin
    Result.Offset := FOffsetY;
    Result.MaxOffset := MaxOffsetY;
    Result.ContentSize := FContentHeight;
    Result.ViewSize := FViewHeight;
  end
  else
  begin
    Result.Offset := FOffsetX;
    Result.MaxOffset := MaxOffsetX;
    Result.ContentSize := FContentWidth;
    Result.ViewSize := FViewWidth;
  end;
end;

procedure TScrollController.DoScroll;
begin
  if Assigned(FOwner) then
  begin
    FOwner.Invalidate;
  end;

  if Assigned(FOnScroll) then
  begin
    FOnScroll(FOwner);
  end;

  if Assigned(FOnScrollInfo) then
  begin
    var LSender := FMarkSender;
    if LSender = nil then
    begin
      LSender := FOwner;
    end;

    FOnScrollInfo(LSender, ScrollInfo(FCauseVertical));
  end;

  { 원인은 <b>1회성</b>이다. 보고한 뒤 기본값으로 되돌려, 원인을 지정하지 않은 다음 변경이
    직전 원인(휠·드래그 등)을 잘못 물려받지 않게 한다. }
  FCause := sccProgram;
end;

function TScrollController.GetHScrollBarRect: TRect;
begin
  var LSBWidth := EffectiveScrollBarWidth;
  Result := Rect(FBarBounds.Left, FBarBounds.Bottom - LSBWidth,
    FBarBounds.Right, FBarBounds.Bottom);
  if HasV then
  begin
    Dec(Result.Right, LSBWidth);
  end;
end;

function TScrollController.GetHThumbRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not HasH then
  begin
    Exit;
  end;

  // 기하는 TScrollBarRenderer 가 단일 출처 — 여기서 다시 계산하지 않는다.
  Result := TScrollBarRenderer.ThumbRect(HState);
end;

function TScrollController.GetVScrollBarRect: TRect;
begin
  // 바는 FBarBounds(컨트롤 안쪽 가장자리) 우측에 배치하고, 트랙 높이는 그 영역 전체.
  // FBarBounds 기본값은 뷰포트와 동일(SetViewport) → 기존 컨트롤 동작 불변.
  var LSBWidth := EffectiveScrollBarWidth;
  Result := Rect(FBarBounds.Right - LSBWidth, FBarBounds.Top,
    FBarBounds.Right, FBarBounds.Bottom);
  if HasH then
  begin
    Dec(Result.Bottom, LSBWidth);
  end;
end;

function TScrollController.GetVThumbRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not HasV then
  begin
    Exit;
  end;

  // 기하는 TScrollBarRenderer 가 단일 출처 — 여기서 다시 계산하지 않는다.
  Result := TScrollBarRenderer.ThumbRect(VState);
end;

function TScrollController.HasH: Boolean;
begin
  Result := (FVisible in [sbvHorizontal, sbvBoth]) and (FContentWidth > FViewWidth);
end;

function TScrollController.HasV: Boolean;
begin
  Result := (FVisible in [sbvVertical, sbvBoth]) and (FContentHeight > FViewHeight);
end;

function TScrollController.IsDragging: Boolean;
begin
  Result := FVDragging or FHDragging;
end;

function TScrollController.IsScrollBarHit(AX, AY: Integer): Boolean;
begin
  Result := (HasV and TScrollBarRenderer.ActiveBounds(VState).Contains(Point(AX, AY))) or
    (HasH and TScrollBarRenderer.ActiveBounds(HState).Contains(Point(AX, AY)));
end;

function TScrollController.MaxOffsetX: Integer;
begin
  Result := FContentWidth - FViewWidth;
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TScrollController.MaxOffsetY: Integer;
begin
  Result := FContentHeight - FViewHeight;
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TScrollController.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer): Boolean;
begin
  Result := False;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if HasV and TScrollBarRenderer.ActiveBounds(VState).Contains(Point(AX, AY)) then
  begin
    { 구성 요소 판정은 렌더러와 동일한 기하를 쓴다 — 화살표가 생기면 트랙이 짧아지므로
      여기서 별도로 계산하면 클릭 지점과 그림이 어긋난다. }
    case TScrollBarRenderer.HitTest(VState, AX, AY) of
      sbpThumb:
        begin
          FVDragging := True;
          // 썸 안쪽 어디를 잡았는지(grab offset)를 고정 보관 — 이동 중 재계산하면 어긋난다.
          FVDragStart := AY - TScrollBarRenderer.ThumbRect(VState).Top;
          FVDragOffStart := FOffsetY;
          if Assigned(FOwner) then
          begin
            TControlCracker(FOwner).MouseCapture := True;
          end;
        end;

      sbpArrowLess:
        begin
          // 즉시 1스텝 + 누르고 있으면 자동 반복(Windows 동작)
          FRepeatVertical := True;
          ArrowStep(sbpArrowLess);
          StartRepeat(sbpArrowLess, True);
        end;

      sbpArrowMore:
        begin
          FRepeatVertical := True;
          ArrowStep(sbpArrowMore);
          StartRepeat(sbpArrowMore, True);
        end;

      sbpTrackBefore:
        begin
          TrackClick(True, AY, ssShift in AShift);
        end;
    else
      begin
        TrackClick(True, AY, ssShift in AShift);
      end;
    end;

    Result := True;
    Exit;
  end;

  if HasH and TScrollBarRenderer.ActiveBounds(HState).Contains(Point(AX, AY)) then
  begin
    case TScrollBarRenderer.HitTest(HState, AX, AY) of
      sbpThumb:
        begin
          FHDragging := True;
          // 썸 안쪽 grab offset 고정(위 수직과 동일 이유)
          FHDragStart := AX - TScrollBarRenderer.ThumbRect(HState).Left;
          FHDragOffStart := FOffsetX;
          if Assigned(FOwner) then
          begin
            TControlCracker(FOwner).MouseCapture := True;
          end;
        end;

      sbpArrowLess:
        begin
          FRepeatVertical := False;
          ArrowStep(sbpArrowLess);
          StartRepeat(sbpArrowLess, False);
        end;

      sbpArrowMore:
        begin
          FRepeatVertical := False;
          ArrowStep(sbpArrowMore);
          StartRepeat(sbpArrowMore, False);
        end;

      sbpTrackBefore:
        begin
          TrackClick(False, AX, ssShift in AShift);
        end;
    else
      begin
        TrackClick(False, AX, ssShift in AShift);
      end;
    end;

    Result := True;
    Exit;
  end;
end;

procedure TScrollController.MouseEnter;
begin
  if not FHovered then
  begin
    FHovered := True;
    if Assigned(FOwner) then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

procedure TScrollController.MouseLeave;
begin
  if FHovered or FVHover or FHHover or FVAreaHover or FHAreaHover then
  begin
    FHovered := False;
    FVHover := False;
    FHHover := False;
    FVAreaHover := False;
    FHAreaHover := False;
    if Assigned(FOwner) then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

function TScrollController.MouseMove(AShift: TShiftState; AX, AY: Integer): Boolean;
begin
  Result := False;

  { 드래그 환산도 렌더러 기하를 쓴다 — 확장 시 화살표가 트랙을 줄이므로 자체 계산하면
    커서와 썸이 어긋난다. 드래그 시작 시점의 썸 안쪽 물림(grab offset)을 유지한다. }
  if FVDragging then
  begin
    // FVDragStart 는 MouseDown 에서 고정한 썸 안쪽 grab offset 이다.
    SetCause(sccThumbDrag, True);
    SetOffsetY(TScrollBarRenderer.OffsetFromThumbPos(VState, AY - FVDragStart));

    Result := True;
    Exit;
  end;

  if FHDragging then
  begin
    SetCause(sccThumbDrag, False);
    SetOffsetX(TScrollBarRenderer.OffsetFromThumbPos(HState, AX - FHDragStart));

    Result := True;
    Exit;
  end;

  var LNewV := HasV and PtInRect(GetVThumbRect, Point(AX, AY));
  var LNewH := HasH and PtInRect(GetHThumbRect, Point(AX, AY));
  // 트랙(스크롤바) 영역 호버 — thumb 호버(FVHover/FHHover, active 진하게용)와 별개로,
  // "포커스 없어도 스크롤바 영역에 마우스가 있으면 표시"를 판정하기 위한 상태.
  // 주의: 확장된 동안은 넓어진 띠로 판정한다 — 얇은 띠로 재면 넓어진 부분으로 옮기는 순간 다시
  //   접혀 화살표·굵은 썸을 누를 수 없다.
  var LNewVArea := HasV and TScrollBarRenderer.ActiveBounds(VState).Contains(Point(AX, AY));
  var LNewHArea := HasH and TScrollBarRenderer.ActiveBounds(HState).Contains(Point(AX, AY));
  if (LNewV <> FVHover) or (LNewH <> FHHover) or (LNewVArea <> FVAreaHover) or (LNewHArea <> FHAreaHover) then
  begin
    FVHover := LNewV;
    FHHover := LNewH;
    FVAreaHover := LNewVArea;
    FHAreaHover := LNewHArea;
    if Assigned(FOwner) then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

function TScrollController.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer): Boolean;
begin
  { 버튼을 떼면 화살표 자동 반복을 멈춘다. 반복 중이었다면 이 MouseUp 은 처리된 것으로 본다. }
  var LWasRepeating := FRepeatPart <> sbpNone;
  StopRepeat;

  Result := FVDragging or FHDragging or LWasRepeating;
  if (FVDragging or FHDragging) and Assigned(FOwner) then
  begin
    TControlCracker(FOwner).MouseCapture := False;
  end;

  FVDragging := False;
  FHDragging := False;
end;

{ 주의: <b>고해상도 휠은 120 보다 <u>작은</u> 델타를 보낸다.</b> 정밀 터치패드와 요즘
  마우스가 그렇다 — 한 칸(<c>WHEEL_DELTA</c>=120)을 여러 조각으로 잘게 나눠 보낸다.
  <c>-(AWheelDelta div 120) * LStep</c> 식은 그런 델타에서 <b>언제나 0</b> 이라
  <b>한 칸도 안 움직인다</b>(델타 40 을 여섯 번 보내도 화면이 그대로 — 「어떤 마우스로는
  되고 어떤 마우스로는 안 되는」 증상이 된다).
  주의: <b>버리지 않고 모은다.</b> 남은 조각을 들고 있다가 한 칸이 차면 그만큼 움직인다 —
    작은 델타도 결국 스크롤되고, 큰 델타(120)는 그대로 한 칸이다.
  주의: <b>방향이 바뀌면 모아 둔 것을 버린다</b> — 위로 굴리다 아래로 꺾을 때 남은 조각이
    반대로 더해지면 첫 칸이 굼떠진다. }
function TScrollController.MouseWheel(AShift: TShiftState; AWheelDelta: Integer): Boolean;
begin
  var LStep := MulDiv(WHEEL_STEP, FPPI, 96);

  if ssShift in AShift then
  begin
    if HasH then
    begin
      if (FWheelRemX <> 0) and ((FWheelRemX > 0) <> (AWheelDelta > 0)) then
      begin
        FWheelRemX := 0;
      end;

      Inc(FWheelRemX, AWheelDelta);
      var LNotch := FWheelRemX div WHEEL_DELTA;
      Dec(FWheelRemX, LNotch * WHEEL_DELTA);

      if LNotch <> 0 then
      begin
        SetCause(sccWheel, False);
        SetOffsetX(FOffsetX - LNotch * LStep);
      end;

      Result := True;
      Exit;
    end;
  end
  else
  begin
    if HasV then
    begin
      if (FWheelRemY <> 0) and ((FWheelRemY > 0) <> (AWheelDelta > 0)) then
      begin
        FWheelRemY := 0;
      end;

      Inc(FWheelRemY, AWheelDelta);
      var LNotch := FWheelRemY div WHEEL_DELTA;
      Dec(FWheelRemY, LNotch * WHEEL_DELTA);

      if LNotch <> 0 then
      begin
        SetCause(sccWheel, True);
        SetOffsetY(FOffsetY - LNotch * LStep);
      end;

      Result := True;
      Exit;
    end;
  end;

  Result := False;
end;

procedure TScrollController.Paint(AD2D: TD2DCanvas);
begin
  { Windows 11 표준 2단계 — 모든 SC 컨트롤이 이 규칙 하나를 공유한다(Vcl.Grid 포함).
      0) 숨김  : 마우스가 컨트롤 밖 + 포커스 없음
      1) 얇은 바: 컨트롤 위 호버 또는 포커스  → 썸만 가늘게(트랙·화살표 없음)
      2) 굵은 바: 스크롤바 띠 위 호버/드래그  → 트랙 + 굵은 썸 + 화살표
    AutoHide=False 면 0단계를 건너뛰어 내용이 넘치는 한 항상 표시한다(에디터/메모). }
  if FAutoHide and not (FHovered or FHasFocus or FVDragging or FHDragging) then
  begin
    Exit;
  end;

  if HasV then
  begin
    TScrollBarRenderer.Paint(AD2D, VState, FMarkSender, FOnMarkDraw);
  end;

  if HasH then
  begin
    TScrollBarRenderer.Paint(AD2D, HState, FMarkSender, FOnMarkDraw);
  end;
end;

procedure TScrollController.ScrollBy(ADX, ADY: Integer);
begin
  var LOldX := FOffsetX;
  var LOldY := FOffsetY;
  FOffsetX := FOffsetX + ADX;
  FOffsetY := FOffsetY + ADY;
  ClampOffsets;
  if (FOffsetX <> LOldX) or (FOffsetY <> LOldY) then
  begin
    DoScroll;
  end;
end;

procedure TScrollController.SetContentSize(AWidth, AHeight: Integer);
begin
  FContentWidth := AWidth;
  FContentHeight := AHeight;
  ClampOffsets;
end;

procedure TScrollController.SetHasFocus(AValue: Boolean);
begin
  if AValue <> FHasFocus then
  begin
    FHasFocus := AValue;
    if Assigned(FOwner) then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

{ 다음 DoScroll 이 보고할 원인을 기록한다. 오프셋을 바꾸기 <b>직전</b>에 호출한다.
  기본값은 sccProgram 이므로, 원인을 지정하지 않은 경로(외부 코드의 OffsetX/Y 대입 등)는
  자동으로 "코드에 의한 스크롤"로 보고된다. }
procedure TScrollController.SetCause(ACause: TScrollCause; AVertical: Boolean);
begin
  FCause := ACause;
  FCauseVertical := AVertical;
end;

procedure TScrollController.SetOffsetX(AValue: Integer);
begin
  { 원인이 지정되지 않은(=코드에 의한) 변경이면 축은 여기서 확정한다. }
  if FCause = sccProgram then
  begin
    FCauseVertical := False;
  end;

  if AValue > MaxOffsetX then
  begin
    AValue := MaxOffsetX;
  end;

  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue <> FOffsetX then
  begin
    FOffsetX := AValue;
    DoScroll;
  end;
end;

procedure TScrollController.SetOffsetY(AValue: Integer);
begin
  if FCause = sccProgram then
  begin
    FCauseVertical := True;
  end;

  if AValue > MaxOffsetY then
  begin
    AValue := MaxOffsetY;
  end;

  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue <> FOffsetY then
  begin
    FOffsetY := AValue;
    DoScroll;
  end;
end;

procedure TScrollController.SetViewport(const ARect: TRect);
begin
  FViewLeft := ARect.Left;
  FViewTop := ARect.Top;
  FViewWidth := ARect.Width;
  FViewHeight := ARect.Height;
  FBarBounds := ARect;   // 기본: 바 영역 = 뷰포트(SetBarBounds 로 별도 지정 가능)
  ClampOffsets;
end;

procedure TScrollController.SetBarBounds(const ARect: TRect);
begin
  // 스크롤바를 그릴 영역(컨트롤 안쪽 가장자리). 텍스트 패딩과 무관하게 가장자리에 붙이려는
  // 컨트롤(예: 메모)이 뷰포트와 다른 영역을 지정한다. SetViewport 이후에 호출해야 한다.
  FBarBounds := ARect;
end;

procedure TScrollController.SetViewportSize(AWidth, AHeight: Integer);
begin
  SetViewport(Rect(0, 0, AWidth, AHeight));
end;

function TScrollController.ViewportRect: TRect;
begin
  Result := Rect(FViewLeft, FViewTop, FViewLeft + FViewWidth, FViewTop + FViewHeight);
end;
{$ENDREGION}

initialization

finalization
  { repeater 목록 해제. 여기 남아 있는 항목이 있다면 타이머를 켠 채 해제된 것이므로
    (정상 경로에서는 Destroy 가 Stop 으로 비운다) 리스트만 지운다. }
  GRepeaters.Free;
  GRepeaters := nil;

end.
