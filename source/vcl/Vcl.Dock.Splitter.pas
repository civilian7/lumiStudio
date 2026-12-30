unit Vcl.Dock.Splitter;

{
  SC docking component — split handle between dock zones.

  [Why TSplitter is not used]
  Dragging `TSplitter` is Align-based — `Align in [alLeft, alRight]` decides the drag axis and it changes
  `LinkedControl.Width/Height` directly. That is, only for layouts placed by VCL alignment.
  The dock manager instead places all zones by absolute coordinates with the layout tree (Vcl.Dock.Layout) as the
  single authority (so the distribution and hit testing computations unit-tested in T1 do not diverge from the screen).
  Mixing the two creates two authorities, tree and VCL alignment, and synchronization bugs.

  So this control does not resize itself and only reports the drag displacement (px) to the manager.
  The manager reflects it into the tree's size specification and relayouts. The axis is given by
  <see cref="Orientation"/> rather than Align.

  It is still an SC* family control rather than standard VCL (derived from TCustomControl, D2D rendering and theme
  tokens).

  Design: LumiReport/docs/design/25-sc-docking-component.md §3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.ResizeGrip,
  Vcl.Dock.Types;
{$ENDREGION}

type
  TDockSplitter = class;

  /// <summary>Drag displacement notification. ADelta is the pixel displacement along the split axis (not cumulative, the increment since the previous one).</summary>
  TDockSplitDragEvent = procedure(ASender: TDockSplitter; ADelta: Integer) of object;

  /// <summary>Relayout method during splitter drag.</summary>
  TDockResizeStyle = (
    /// <summary>Relayouts immediately while dragging (existing behavior). Responds instantly, but with many panels the whole
    ///   layout redraws every pixel and flickers.</summary>
    drsLive,
    /// <summary>While dragging only a position bar moves, and relayout happens once on button release.</summary>
    drsDeferred
  );

  /// <summary>
  ///   Split handle between dock zones. Does not resize itself, only reports the drag displacement.
  /// </summary>
  TDockSplitter = class(TCustomControl)
  strict private
    class var FDefaultResizeStyle: TDockResizeStyle;
  private
    FDragging: Boolean;
    FEdgeHit: TEdgeHit;
    FEdgeHot: Boolean;
    FEdgeLine: TEdgeLine;
    FHover: Boolean;
    FLastPos: Integer;
    FOrientation: TDockOrientation;
    FPendingDelta: Integer;
    FResizeStyle: TDockResizeStyle;
    FOnSplitDrag: TDockSplitDragEvent;
    procedure SetOrientation(AValue: TDockOrientation);
    /// <summary>While it can be grabbed (hover, drag) shows a gray line at the boundary, and removes it otherwise.</summary>
    procedure UpdateEdgeLine;
    /// <summary>Starts dragging — common to pressing the body and pressing the widened range (<c>TEdgeHit</c>).</summary>
    procedure StartDrag;
    class function  GetDefaultResizeStyle: TDockResizeStyle; static;
    class procedure SetDefaultResizeStyle(AValue: TDockResizeStyle); static;
    /// <summary>Mouse screen coordinate on the current axis.</summary>
    function  AxisPos: Integer;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseEnter(var AMessage: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    /// <summary>If capture is taken while dragging (another window grabs, panel hidden), folds the drag and removes the position bar.</summary>
    procedure CancelPointerTracking; override;
    /// <summary>When hidden, releases the hover highlight — no mouse leave notification comes while hidden.</summary>
    procedure CMVisibleChanged(var AMessage: TMessage); message CM_VISIBLECHANGED;
    /// <summary>Drag displacement notification.</summary>
    procedure DoSplitDrag(ADelta: Integer); virtual;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Split axis. doHorizontal = a vertical handle dividing left and right neighbors (horizontal drag).</summary>
    property Orientation: TDockOrientation read FOrientation write SetOrientation;

    /// <summary>
    ///   Relayout method during drag. The default follows <see cref="DefaultResizeStyle"/>.
    /// </summary>
    property ResizeStyle: TDockResizeStyle read FResizeStyle write FResizeStyle;

    /// <summary>
    ///   Default relayout method of newly created splitters. Use this to change at once even the splitters the manager
    ///   creates automatically. Default <c>drsLive</c> (keeps existing behavior).
    /// </summary>
    class property DefaultResizeStyle: TDockResizeStyle
      read GetDefaultResizeStyle write SetDefaultResizeStyle;

    /// <summary>Reports the axis displacement while dragging (incremental px).</summary>
    property OnSplitDrag: TDockSplitDragEvent read FOnSplitDrag write FOnSplitDrag;
    /// <summary>Extra grab width on both sides of the line on a windowless floor — cursor, press and drag all work within
    ///   this range (no need to aim exactly at the 1px line).</summary>
    function HitMargin: Single; override;

  public
    function AutomationKind: TAutomationKind; override;
  end;

const
  /// <summary>
  ///   Visible thickness of the split handle (96 DPI logical) — one line. The grab range is widened on both sides by
  ///   <see cref="DOCK_SPLITTER_HIT"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: if it is a 1px line in the middle of a background-colored band (e.g. 5px), the space between panels is
  ///   empty and looks wide.
  /// </remarks>
  DOCK_SPLITTER_SIZE = 1;
  /// <summary>Extra grab width outside the visible line (each side, 96 DPI logical).</summary>
  DOCK_SPLITTER_HIT = 3;

implementation

{$REGION 'uses'}
uses
  Vcl.Style;
{$ENDREGION}

{$REGION 'TDockSplitter'}

constructor TDockSplitter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csCaptureMouse, csOpaque];
  FOrientation := doHorizontal;
  FResizeStyle := FDefaultResizeStyle;
  Cursor := crSizeWE;
  Width := DOCK_SPLITTER_SIZE;
  Height := DOCK_SPLITTER_SIZE;

  // 선 하나짜리라 몸통만으로는 잡기 어렵다 — 이웃 위 양옆까지 마우스 훅으로 넓힌다(TSplitter 와 같다).
  FEdgeHit := TEdgeHit.Create(Self,
    function: Boolean
    begin
      Result := FOrientation = doHorizontal;
    end,
    function: Integer
    begin
      Result := Sc(DOCK_SPLITTER_HIT);
    end,
    function: Boolean
    begin
      Result := FDragging;
    end,
    procedure(APt: TPoint)
    begin
      StartDrag;
    end,
    procedure(AHot: Boolean)
    begin
      FEdgeHot := AHot;
      UpdateEdgeLine;
    end);
end;

destructor TDockSplitter.Destroy;
begin
  // 주의: 훅이 파괴 중인 스플리터를 부르지 않게 먼저 내린다.
  FreeAndNil(FEdgeHit);
  inherited;
end;

procedure TDockSplitter.SetOrientation(AValue: TDockOrientation);
begin
  if FOrientation = AValue then
  begin
    Exit;
  end;

  FOrientation := AValue;
  // 축에 맞는 리사이즈 커서 — 가로 분할(좌우 이웃)은 좌우 화살표.
  if FOrientation = doHorizontal then
  begin
    Cursor := crSizeWE;
  end
  else
  begin
    Cursor := crSizeNS;
  end;

  Invalidate;
end;

function TDockSplitter.AxisPos: Integer;
begin
  // 스크린 좌표를 쓴다 — 드래그 중 이 컨트롤 자신이 재배치되어도 기준이 흔들리지 않는다.
  if FOrientation = doHorizontal then
  begin
    Result := Mouse.CursorPos.X;
  end
  else
  begin
    Result := Mouse.CursorPos.Y;
  end;
end;

class function TDockSplitter.GetDefaultResizeStyle: TDockResizeStyle;
begin
  Result := FDefaultResizeStyle;
end;

class procedure TDockSplitter.SetDefaultResizeStyle(AValue: TDockResizeStyle);
begin
  FDefaultResizeStyle := AValue;
end;

procedure TDockSplitter.UpdateEdgeLine;
begin
  // 주의: 지연 모드의 「놓일 자리」도 이 선 하나가 맡는다 — 강조색 바를 따로 띄우면 선이 둘 선다.
  if Visible and Assigned(Parent) and (FDragging or FHover or FEdgeHot) then
  begin
    if not Assigned(FEdgeLine) then
    begin
      FEdgeLine := TEdgeLine.Create(Self);
    end;

    FEdgeLine.ShowOver(Self, FOrientation = doHorizontal, FPendingDelta);
  end
  else
  if Assigned(FEdgeLine) then
  begin
    FEdgeLine.Visible := False;
  end;
end;

procedure TDockSplitter.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  // 겹쳐 띄운 선은 부모가 먼저 해제하며 거둘 수 있다.
  if (AOperation = opRemove) and (AComponent = FEdgeLine) then
  begin
    FEdgeLine := nil;
  end;
end;

procedure TDockSplitter.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  StartDrag;
end;

function TDockSplitter.HitMargin: Single;
begin
  Result := DOCK_SPLITTER_HIT;
end;

procedure TDockSplitter.StartDrag;
begin
  FDragging := True;
  FLastPos := AxisPos;
  FPendingDelta := 0;

  // 넓힌 범위에서 눌렀으면 마우스는 이웃 위에 있다 — 캡처를 잡아야 이동·뗌이 이리로 온다.
  MouseCapture := True;

  UpdateEdgeLine;
end;

procedure TDockSplitter.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if not FDragging then
  begin
    Exit;
  end;

  var LPos := AxisPos;
  var LDelta := LPos - FLastPos;
  if LDelta = 0 then
  begin
    Exit;
  end;

  // 증분만 통지하고 기준을 갱신한다 — 매니저가 재배치해도 누적 오차가 생기지 않는다.
  FLastPos := LPos;

  if FResizeStyle = drsDeferred then
  begin
    { 지연 모드 — 재배치는 미루고 표시 바만 옮긴다. 변위는 놓았을 때 한 번에 통지한다. }
    Inc(FPendingDelta, LDelta);
    UpdateEdgeLine;

    Exit;
  end;

  DoSplitDrag(LDelta);

  // 매니저가 이 선을 새 자리로 옮긴 뒤다 — 회색 선도 따라간다.
  UpdateEdgeLine;
end;

procedure TDockSplitter.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbLeft then
  begin
    FDragging := False;

    if FResizeStyle = drsDeferred then
    begin
      { 드래그 내내 미뤄 둔 변위를 여기서 한 번만 통지한다 — 재배치도 한 번뿐이라 깜빡이지 않는다. }
      if FPendingDelta <> 0 then
      begin
        var LDelta := FPendingDelta;
        FPendingDelta := 0;
        DoSplitDrag(LDelta);
      end;
    end;

    UpdateEdgeLine;
  end;
end;

procedure TDockSplitter.CancelPointerTracking;
begin
  inherited;

  { 주의: MouseUp 이 오지 않는 경로다 — 그대로 두면 지연 모드의 위치 표시 선이 화면에 남는다
    (감추기/보이기를 되풀이하면 세로선 잔상). 미뤄 둔 변위는 버린다.
    주의: 캡처를 잃은 것은 기반(WMCaptureChanged)이 가려 이리로 보낸다 — 자기 WM_CAPTURECHANGED 를 따로 보면 VCL 이
    캡처를 옮길 때 오는 LParam = 0 통지에도 끌기를 내려, 1px 선 자체를 누르면 끌기가 시작하자마자 꺼졌다. }
  if not FDragging then
  begin
    Exit;
  end;

  FDragging := False;
  FPendingDelta := 0;
  UpdateEdgeLine;
end;

procedure TDockSplitter.CMVisibleChanged(var AMessage: TMessage);
begin
  inherited;

  // 호버 선이 감췄다 다시 보일 때까지 남지 않게 한다(CancelPointerTracking 과 같은 신고).
  if not Visible and FHover then
  begin
    FHover := False;
    ChangeVisualState(ssNormal);
  end;

  // 끄는 중 감춰지면 마우스가 이리로 오지 않으므로 여기서 끌기를 접는다.
  if not Visible and FDragging then
  begin
    CancelPointerTracking;
  end;

  UpdateEdgeLine;
end;

procedure TDockSplitter.CMMouseEnter(var AMessage: TMessage);
begin
  inherited;
  FHover := True;
  ChangeVisualState(ssHover);
  UpdateEdgeLine;
end;

procedure TDockSplitter.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  FHover := False;
  ChangeVisualState(ssNormal);
  UpdateEdgeLine;
end;

procedure TDockSplitter.DoSplitDrag(ADelta: Integer);
begin
  if Assigned(FOnSplitDrag) then
  begin
    FOnSplitDrag(Self, ADelta);
  end;
end;

procedure TDockSplitter.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // 주의: 몸통은 호버·끌기에도 그대로다(강조색으로 물들이지 않는다) — 잡을 수 있다는 표시는 겹쳐 띄우는
  //   회색 2px 선(UpdateEdgeLine)이 맡는다.
  var LColor: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LColor);

  // 몸통이 곧 선이다 — 통째로 칠한다(가운데 선을 긋는 방식은 두께가 1px 이면 반 픽셀씩 번진다).
  D2D.Clear(LColor);
end;

{$ENDREGION}

function TDockSplitter.AutomationKind: TAutomationKind;
begin
  Result := akSeparator;
end;

end.
