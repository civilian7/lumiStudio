/// <summary>
///   The set used to scroll the content of something holding child controls: measures the content size, moves
///   children according to the bars and reveals hidden cells.
///   Shared by <c>TScrollBox</c> (<see cref="TScrollContent"/>) and self-scrolling forms
///   (<see cref="TFormScrollContent"/>).
/// </summary>
unit Vcl.ScrollContent;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ScrollController,
  Vcl.ScrollControl;
{$ENDREGION}

type
  TScrollContent = class;

  /// <summary>
  ///   Delphi's <c>TControlScrollBar</c>: handles one bar of a scroll box or form by Delphi names
  ///   (<c>VertScrollBar.Position</c>). Holds no value of its own; reads and writes the scroll state directly.
  /// </summary>
  /// <remarks>
  ///   While nothing scrolls (a form with <c>AutoScroll</c> off) it only keeps the values, and starts from them when
  ///   turned on.
  /// </remarks>
  TControlScrollBar = class(TPersistent)
  private
    FContent: TScrollContent;
    FVertical: Boolean;
    FTracking: Boolean;
    FSmooth: Boolean;
    FMinRange: Integer;
    FMargin: Integer;
    { Values kept while nothing scrolls }
    FHeldPosition: Integer;
    FHeldVisible: Boolean;
    FHeldIncrement: Integer;
    function  GetPosition: Integer;
    procedure SetPosition(AValue: Integer);
    function  GetRange: Integer;
    procedure SetRange(AValue: Integer);
    function  GetVisible: Boolean;
    procedure SetVisible(AValue: Boolean);
    function  GetIncrement: Integer;
    procedure SetIncrement(AValue: Integer);
    procedure SetMargin(AValue: Integer);
    function  IsRangeSet: Boolean;
  public
    constructor Create(AContent: TScrollContent; AVertical: Boolean);
    /// <summary>Takes another bar's values (range, position, visibility, step, Tracking, Smooth).</summary>
    procedure Assign(Source: TPersistent); override;
    /// <summary>Whether the content overflows enough for the bar to show now.</summary>
    function IsScrollBarVisible: Boolean;
  published
    /// <summary>Whether to use the bar of this direction: the box's <c>ScrollBarVisible</c>.</summary>
    property Visible: Boolean read GetVisible write SetVisible default True;
    /// <summary>
    ///   Content size (px). Reading gives the current size; writing makes that value the minimum size: it grows to
    ///   a child's position if a child is farther (Delphi keeps the written value).
    /// </summary>
    property Range: Integer read GetRange write SetRange stored IsRangeSet;
    /// <summary>
    ///   Margin in this direction added past the end of the children (px, default 0): the empty space left when
    ///   scrolled to the end and beside a control shown by <c>ScrollInView</c>.
    /// </summary>
    /// <remarks>The box's <c>ContentMargin</c> is added to both directions; if both are set they add up.</remarks>
    property Margin: Integer read FMargin write SetMargin default 0;
    /// <summary>
    ///   Size of one step (px). In a box it is <c>ScrollStep</c> (shared by both directions). In a form the value is
    ///   only kept: a form scrolls only by wheel and the bar arrows, and that step is the same for all scroll
    ///   controls.
    /// </summary>
    property Increment: Integer read GetIncrement write SetIncrement default 8;
    /// <summary>Value is only stored: it always follows even while dragging.</summary>
    property Tracking: Boolean read FTracking write FTracking default True;
    property Smooth: Boolean read FSmooth write FSmooth default False;
    /// <summary>Scroll position (px): the box's <c>ScrollTop</c>/<c>ScrollLeft</c>.</summary>
    property Position: Integer read GetPosition write SetPosition stored False;
  end;

  /// <summary>
  ///   Scrolls the content of one control. Children are not moved into another control; they are moved in place by
  ///   the scrolled amount.
  /// </summary>
  /// <remarks>
  ///   Design contract: as in Delphi, a child's position is in currently visible window coordinates: placing
  ///   a child at (0, 0) while scrolled puts it at the top of what is visible, not of the content. To put it at the
  ///   top, give -Position.
  /// </remarks>
  TScrollContent = class(TContentScroll)
  private
    FOwner: Vcl.Base.Controls.TControl;
    FBars: TScrollBars;
    FHorz: TControlScrollBar;
    FVert: TControlScrollBar;
    FAutoScroll: Boolean;
    FContentMargin: Integer;
    FUpdating: Boolean;
    { An inner cell got focus while measuring was not possible yet: after measuring, show that cell }
    FRevealLater: Boolean;
    { Scroll position last applied to the children }
    FShiftedX: Integer;
    FShiftedY: Integer;
    { Right and bottom ends of the children last measured (in unscrolled coordinates, without margin) and the child that set them.
      Warning: child pointers are only compared: they may already be freed. }
    FExtent: TSize;
    FMeasures: Integer;
    FRightmost: TObject;
    FLowest: TObject;
    procedure SetAutoScroll(AValue: Boolean);
    procedure SetContentMargin(AValue: Integer);
    procedure RevealFocus;
  protected
    /// <summary>Things holding the content. The first is the owner; a form may have one more panel holding
/// content.</summary>
    function  Containers: TArray<Vcl.Base.Controls.TControl>; virtual;
    /// <summary>Whether it can be measured now.</summary>
    function  Ready: Boolean; virtual;
    /// <summary>Whether to follow each time one child moves. While layout is suspended, measure once when it
/// ends.</summary>
    function  Follows: Boolean; virtual;
    procedure HoldLayout(AHold: Boolean); virtual;
    /// <summary>Right and bottom ends of a child put back to unscrolled coordinates. 0 for directions not counted as
/// content.</summary>
    procedure EndsOf(AContainer, AChild: Vcl.Base.Controls.TControl; out ARight, ABottom: Integer); virtual;
    /// <summary>Measures where content ends by walking all children. Not called each time one child moves.</summary>
    procedure Measure; virtual;
    /// <summary>Content size: measured size plus margin and <c>Range</c>.</summary>
    function  WantedSize: TSize; virtual;
    procedure Apply; virtual;
    function  GetIncrement: Integer; virtual;
    procedure SetIncrement(AValue: Integer); virtual;
    procedure SetShown(AValue: TScrollBarVisible); virtual;
    property Owner: Vcl.Base.Controls.TControl read FOwner;
  public
    constructor Create(AOwner: Vcl.Base.Controls.TControl; ABars: TScrollBars);
    /// <summary>Makes the two bars scroll this.</summary>
    procedure Attach(AHorz, AVert: TControlScrollBar);

    function  StaysPut(AContainer, AChild: Vcl.Base.Controls.TControl): Boolean; override;
    procedure TakeBars(AContainer: Vcl.Base.Controls.TControl; var AArea: TRectF); override;
    procedure AnchorSize(AContainer: Vcl.Base.Controls.TControl; var AWidth, AHeight: Single); override;
    function  ScrolledBy: TPointF; override;
    function  ClipsTo(AContainer: Vcl.Base.Controls.TControl; out AView: TRectF): Boolean; override;
    procedure LaidOut(AContainer: Vcl.Base.Controls.TControl); override;
    procedure ChildMoved(AContainer, AChild: Vcl.Base.Controls.TControl); override;
    procedure ChildTaken(AContainer, AChild: Vcl.Base.Controls.TControl); override;
    procedure FocusCame(AContainer, ATarget: Vcl.Base.Controls.TControl); override;
    function  WheelLeft(AContainer: Vcl.Base.Controls.TControl; ADelta: Integer; AKeys: Word): Boolean; override;
    function  PageLeft(AContainer: Vcl.Base.Controls.TControl; ADown: Boolean): Boolean; override;

    /// <summary>Measures the content size again and fits bars and children to it.</summary>
    procedure Update;
    /// <summary>Moves children by the change of scroll position. Does nothing if unchanged.</summary>
    procedure Shift;
    /// <summary>Scrolls just enough, keeping the bar's <c>Margin</c>, to make <paramref name="AControl"/> visible,
/// however deeply nested.</summary>
    procedure ScrollInView(AControl: Vcl.Base.Controls.TControl);
    property Bars: TScrollBars read FBars;
    /// <summary>Number of times all children were walked; tests check it does not walk on each single move.</summary>
    property Measures: Integer read FMeasures;
    property AutoScroll: Boolean read FAutoScroll write SetAutoScroll;
    property ContentMargin: Integer read FContentMargin write SetContentMargin;
  end;

  /// <summary>
  ///   Content of a self-scrolling form (<c>AutoScroll</c>). Has its own bars and their state.
  /// </summary>
  /// <remarks>
  ///   <para>Things that keep their place (<c>KeepsPlace</c>: caption bar, menu bar, ribbon, status bar, dialog
  ///   button row) are placed at the edges first, and content scrolls only between them.</para>
  ///   <para>Content width is decided by unaligned controls and <c>alLeft</c>, height by unaligned controls and
  ///   <c>alTop</c>. Other alignments fit the visible area, so they do not overflow. Controls anchored to the right
  ///   or bottom follow the inside of the bar, and count only when they are still outside.</para>
  /// </remarks>
  TFormScrollContent = class(TScrollContent)
  private
    FController: TScrollController;
    FForm: TCustomWinForm;
    FPanel: TCustomWinControl;
    { Area between the things that keep their place, including the bars' spots. In form coordinates }
    FBetween: TRect;
    { Bars the current layout left room for. The controller's answer changes with size, but this changes only on re-layout }
    FLaidV: Boolean;
    FLaidH: Boolean;
    { Area the layout used, without those bars }
    FLaidView: TRect;
    procedure FindBetween;
    procedure SyncBars;
    procedure ControllerScrolled(ASender: TObject);
    function  FormColor: TColor;
  protected
    function  Containers: TArray<Vcl.Base.Controls.TControl>; override;
    function  Ready: Boolean; override;
    function  Follows: Boolean; override;
    procedure HoldLayout(AHold: Boolean); override;
    procedure EndsOf(AContainer, AChild: Vcl.Base.Controls.TControl; out ARight, ABottom: Integer); override;
    procedure Measure; override;
    function  WantedSize: TSize; override;
    procedure Apply; override;
  public
    /// <summary>Scrolls <paramref name="AForm"/>. <paramref name="APanel"/> is the panel holding that form's content
/// (nil if none).</summary>
    constructor Create(AForm: TCustomWinForm; APanel: TCustomWinControl);
    /// <summary>Puts the content back to its first position and steps back. The bars keep their values of that
/// time.</summary>
    destructor Destroy; override;
    /// <summary>Makes the two bars scroll the form, starting from the values the bars kept.</summary>
    procedure Start(AHorz, AVert: TControlScrollBar);
    procedure TakeBars(AContainer: Vcl.Base.Controls.TControl; var AArea: TRectF); override;
    function  StaysPut(AContainer, AChild: Vcl.Base.Controls.TControl): Boolean; override;
    procedure AnchorSize(AContainer: Vcl.Base.Controls.TControl; var AWidth, AHeight: Single); override;
    function  ClipsTo(AContainer: Vcl.Base.Controls.TControl; out AView: TRectF): Boolean; override;
    /// <summary>Wheel turned over the form. True if there was something to scroll.</summary>
    function  Wheel(AShift: TShiftState; ADelta: Integer): Boolean;
    /// <summary>While a bar is dragged the mouse is captured by the form. True if it belongs to the bar.</summary>
    function  DragMove(AShift: TShiftState; X, Y: Integer): Boolean;
    function  DragEnd(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils;
{$ENDREGION}

type
  { 자식과 바탕을 다루는 자리는 protected 다 }
  TControlReach = class(Vcl.Base.Controls.TControl);
  TWinReach = class(TCustomWinControl);
  TFormReach = class(TCustomWinForm);

{$REGION 'TControlScrollBar'}

constructor TControlScrollBar.Create(AContent: TScrollContent; AVertical: Boolean);
begin
  inherited Create;

  FContent := AContent;
  FVertical := AVertical;
  FTracking := True;
  FHeldVisible := True;
  FHeldIncrement := 8;
end;

procedure TControlScrollBar.Assign(Source: TPersistent);
begin
  if Source is TControlScrollBar then
  begin
    var LSource := TControlScrollBar(Source);

    Visible := LSource.Visible;
    Range := LSource.Range;
    Position := LSource.Position;
    Increment := LSource.Increment;
    Margin := LSource.Margin;
    FTracking := LSource.FTracking;
    FSmooth := LSource.FSmooth;
  end
  else
  begin
    inherited Assign(Source);
  end;
end;

function TControlScrollBar.GetPosition: Integer;
begin
  if not Assigned(FContent) then
  begin
    Exit(FHeldPosition);
  end;

  Result := if FVertical then FContent.FBars.Controller.OffsetY else FContent.FBars.Controller.OffsetX;
end;

procedure TControlScrollBar.SetPosition(AValue: Integer);
begin
  if not Assigned(FContent) then
  begin
    { 범위 안에서만 — 범위가 0 이면 늘 0 이다(델파이도 굴릴 것이 없으면 0 에 머문다). }
    FHeldPosition := EnsureRange(AValue, 0, FMinRange);
    Exit;
  end;

  if FVertical then
  begin
    FContent.FBars.Controller.OffsetY := AValue;
  end
  else
  begin
    FContent.FBars.Controller.OffsetX := AValue;
  end;
end;

function TControlScrollBar.GetRange: Integer;
begin
  if not Assigned(FContent) then
  begin
    Exit(FMinRange);
  end;

  Result := if FVertical then FContent.FBars.Controller.ContentHeight else FContent.FBars.Controller.ContentWidth;
end;

procedure TControlScrollBar.SetRange(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FMinRange <> AValue then
  begin
    FMinRange := AValue;
    if not Assigned(FContent) then
    begin
      FHeldPosition := Min(FHeldPosition, FMinRange);
    end
    else
    begin
      FContent.Update;
    end;
  end;
end;

function TControlScrollBar.IsRangeSet: Boolean;
begin
  Result := FMinRange > 0;
end;

function TControlScrollBar.GetVisible: Boolean;
begin
  if not Assigned(FContent) then
  begin
    Exit(FHeldVisible);
  end;

  var LShown := FContent.FBars.Controller.ScrollBarVisible;
  Result := (LShown = sbvBoth) or (FVertical and (LShown = sbvVertical)) or (not FVertical and (LShown = sbvHorizontal));
end;

procedure TControlScrollBar.SetVisible(AValue: Boolean);
begin
  if not Assigned(FContent) then
  begin
    FHeldVisible := AValue;
    Exit;
  end;

  if AValue = GetVisible then
  begin
    Exit;
  end;

  var LVertical := if FVertical then AValue else FContent.FVert.Visible;
  var LHorizontal := if FVertical then FContent.FHorz.Visible else AValue;

  if LVertical and LHorizontal then
  begin
    FContent.SetShown(sbvBoth);
  end
  else
  if LVertical then
  begin
    FContent.SetShown(sbvVertical);
  end
  else
  if LHorizontal then
  begin
    FContent.SetShown(sbvHorizontal);
  end
  else
  begin
    FContent.SetShown(sbvNone);
  end;
end;

function TControlScrollBar.GetIncrement: Integer;
begin
  Result := if Assigned(FContent) then FContent.GetIncrement else FHeldIncrement;
end;

procedure TControlScrollBar.SetIncrement(AValue: Integer);
begin
  FHeldIncrement := AValue;
  if Assigned(FContent) then
  begin
    FContent.SetIncrement(AValue);
  end;
end;

procedure TControlScrollBar.SetMargin(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FMargin <> AValue then
  begin
    FMargin := AValue;
    if Assigned(FContent) then
    begin
      FContent.Update;
    end;
  end;
end;

function TControlScrollBar.IsScrollBarVisible: Boolean;
begin
  { 값만 든 막대는 화면에 없다 }
  if not Assigned(FContent) then
  begin
    Exit(False);
  end;

  FContent.FBars.Sync;
  Result := if FVertical then FContent.FBars.Controller.HasV else FContent.FBars.Controller.HasH;
end;

{$ENDREGION}

{$REGION 'TScrollContent'}

constructor TScrollContent.Create(AOwner: Vcl.Base.Controls.TControl; ABars: TScrollBars);
begin
  inherited Create;

  FOwner := AOwner;
  FBars := ABars;
  FAutoScroll := True;
end;

procedure TScrollContent.Attach(AHorz, AVert: TControlScrollBar);
begin
  FHorz := AHorz;
  FVert := AVert;
  FHorz.FContent := Self;
  FVert.FContent := Self;
end;

function TScrollContent.Containers: TArray<Vcl.Base.Controls.TControl>;
begin
  Result := [FOwner];
end;

function TScrollContent.Ready: Boolean;
begin
  { 창이 생긴 뒤에야 잰다 }
  Result := TWinReach(FOwner).HandleAllocated and not (csDestroying in FOwner.ComponentState);
end;

function TScrollContent.Follows: Boolean;
begin
  Result := not FUpdating and Ready and not (csLoading in FOwner.ComponentState) and
    not TWinReach(FOwner).AlignDisabled;
end;

procedure TScrollContent.HoldLayout(AHold: Boolean);
begin
  if AHold then
  begin
    TWinReach(FOwner).DisableAlign;
  end
  else
  begin
    TWinReach(FOwner).EnableAlign;
  end;
end;

function TScrollContent.StaysPut(AContainer, AChild: Vcl.Base.Controls.TControl): Boolean;
begin
  { 스크롤바 띠는 보이는 자리에 고정된다. 내용으로 치면 오른쪽·아래 끝에 붙은 띠가 범위를 계속 키운다. }
  Result := AChild is TScrollStrip;
end;

procedure TScrollContent.TakeBars(AContainer: Vcl.Base.Controls.TControl; var AArea: TRectF);
begin
  { 띠가 자식을 덮지 않게 그 폭만큼 줄인다 }
  FBars.Sync;
  if FBars.Controller.HasV then
  begin
    AArea.Right := AArea.Right - FBars.Controller.EffectiveScrollBarWidth;
  end;

  if FBars.Controller.HasH then
  begin
    AArea.Bottom := AArea.Bottom - FBars.Controller.EffectiveScrollBarWidth;
  end;
end;

procedure TScrollContent.AnchorSize(AContainer: Vcl.Base.Controls.TControl; var AWidth, AHeight: Single);
begin
end;

function TScrollContent.ScrolledBy: TPointF;
begin
  Result := TPointF.Create(FBars.Controller.OffsetX, FBars.Controller.OffsetY);
end;

function TScrollContent.ClipsTo(AContainer: Vcl.Base.Controls.TControl; out AView: TRectF): Boolean;
begin
  Result := False;
end;

procedure TScrollContent.LaidOut(AContainer: Vcl.Base.Controls.TControl);
begin
  Update;
end;

procedure TScrollContent.EndsOf(AContainer, AChild: Vcl.Base.Controls.TControl; out ARight, ABottom: Integer);
begin
  ARight := 0;
  ABottom := 0;

  { 감춘 자식은 자리를 차지하지 않는다(델파이와 같다 — 디자이너에서는 보이므로 센다). }
  if not StaysPut(AContainer, AChild) and (AChild.Visible or (csDesigning in FOwner.ComponentState)) then
  begin
    ARight := Round(AChild.Left + AChild.Width) + FShiftedX;
    ABottom := Round(AChild.Top + AChild.Height) + FShiftedY;

    { 상자의 너비나 높이를 따라가는 것은 넘칠 때만 내용이다 — 막대가 생기면 다시 배치되어 그만큼 줄어든다 }
    if (AChild.Align in [alTop, alBottom, alClient]) and (ARight <= TWinReach(FOwner).ClientWidth) then
    begin
      ARight := 0;
    end;
    if (AChild.Align in [alLeft, alRight, alClient]) and (ABottom <= TWinReach(FOwner).ClientHeight) then
    begin
      ABottom := 0;
    end;
  end;
end;

procedure TScrollContent.Measure;
begin
  Inc(FMeasures);
  FExtent := Default(TSize);
  FRightmost := nil;
  FLowest := nil;

  for var LContainer in Containers do
  begin
    for var I := 0 to LContainer.ControlCount - 1 do
    begin
      var LChild: Vcl.Base.Controls.TControl := LContainer.Controls[I];
      var LRight, LBottom: Integer;
      EndsOf(LContainer, LChild, LRight, LBottom);

      if LRight > FExtent.cx then
      begin
        FExtent.cx := LRight;
        FRightmost := LChild;
      end;

      if LBottom > FExtent.cy then
      begin
        FExtent.cy := LBottom;
        FLowest := LChild;
      end;
    end;
  end;
end;

procedure TScrollContent.ChildMoved(AContainer, AChild: Vcl.Base.Controls.TControl);
begin
  if not Follows or StaysPut(AContainer, AChild) then
  begin
    Exit;
  end;

  { 자식이 수백 개일 때 하나 움직일 때마다 모두 훑지 않는다: 끝을 정하던 자식이 물러났을 때만 다시 잰다. }
  var LRight, LBottom: Integer;
  EndsOf(AContainer, AChild, LRight, LBottom);
  if ((AChild = FRightmost) and (LRight < FExtent.cx)) or ((AChild = FLowest) and (LBottom < FExtent.cy)) then
  begin
    Update;
    Exit;
  end;

  if (LRight <= FExtent.cx) and (LBottom <= FExtent.cy) then
  begin
    Exit;
  end;

  if LRight > FExtent.cx then
  begin
    FExtent.cx := LRight;
    FRightmost := AChild;
  end;

  if LBottom > FExtent.cy then
  begin
    FExtent.cy := LBottom;
    FLowest := AChild;
  end;

  FUpdating := True;
  try
    Apply;
  finally
    FUpdating := False;
  end;
end;

procedure TScrollContent.ChildTaken(AContainer, AChild: Vcl.Base.Controls.TControl);
begin
  if ((AChild = FRightmost) or (AChild = FLowest)) and Follows then
  begin
    Update;
  end;
end;

procedure TScrollContent.FocusCame(AContainer, ATarget: Vcl.Base.Controls.TControl);
begin
  { 판과 그 폼이 함께 듣는다 — 한 번만 굴린다 }
  if (AContainer <> FOwner) or FBars.PressedByMouse(ATarget) then
  begin
    Exit;
  end;

  if not Ready then
  begin
    { 내용의 크기를 아직 모른다 }
    FRevealLater := True;
    Exit;
  end;

  FRevealLater := False;
  FBars.Reveal(ATarget, True, FHorz.FMargin, FVert.FMargin);
end;

procedure TScrollContent.RevealFocus;
begin
  FRevealLater := False;

  var LWindow := FOwner.WindowControl;
  if not Assigned(LWindow) or not Assigned(LWindow.FocusedControl) then
  begin
    Exit;
  end;

  { 안에 있는 칸인가 }
  var LTarget := LWindow.FocusedControl;
  var LAround := LTarget;
  while Assigned(LAround) and (LAround <> FOwner) do
  begin
    LAround := LAround.Parent;
  end;

  { 이것이 굴러 칸의 자리가 바뀌었으니 바깥 것들도 다시 본다 }
  while Assigned(LAround) do
  begin
    var LContent := TControlReach(LAround).ContentScroll;
    if Assigned(LContent) then
    begin
      LContent.FocusCame(LAround, LTarget);
    end;
    LAround := LAround.Parent;
  end;
end;

function TScrollContent.WheelLeft(AContainer: Vcl.Base.Controls.TControl; ADelta: Integer; AKeys: Word): Boolean;
begin
  { 안쪽 것이 휠을 부모로 넘기지 않았다(라벨처럼 휠을 모르는 것). 막대가 있는 방향이면 아직 묻지 않은 것이다 —
    물었으면 이미 굴렸다. }
  var LShift := KeysToShiftState(AKeys);
  var LHasBar := if ssShift in LShift then FBars.Controller.HasH else FBars.Controller.HasV;
  if (AContainer <> FOwner) or not LHasBar then
  begin
    Exit(False);
  end;

  if FOwner is TCustomWinForm then
  begin
    TFormReach(FOwner).DoMouseWheel(LShift, ADelta, Mouse.CursorPos);
  end
  else
  begin
    TWinReach(FOwner).DoMouseWheel(LShift, ADelta, Mouse.CursorPos);
  end;
  Result := True;
end;

function TScrollContent.PageLeft(AContainer: Vcl.Base.Controls.TControl; ADown: Boolean): Boolean;
begin
  FBars.Sync;
  Result := (AContainer = FOwner) and FBars.Controller.HasV;
  if Result then
  begin
    var LPage := FBars.Controller.ViewportRect.Height;
    FBars.Controller.OffsetY := FBars.Controller.OffsetY + (if ADown then LPage else -LPage);
  end;
end;

procedure TScrollContent.Update;
begin
  if FUpdating or not Ready then
  begin
    Exit;
  end;

  FUpdating := True;
  try
    { 뷰포트가 커지면 오프셋만 말없이 당겨졌을 수 있다 — 자식을 그 자리로 먼저 옮기고 잰다. }
    Shift;
    Measure;
    Apply;
  finally
    FUpdating := False;
  end;

  if FRevealLater then
  begin
    RevealFocus;
  end;
end;

procedure TScrollContent.Shift;
begin
  var LDeltaX := FShiftedX - FBars.Controller.OffsetX;
  var LDeltaY := FShiftedY - FBars.Controller.OffsetY;
  FShiftedX := FBars.Controller.OffsetX;
  FShiftedY := FBars.Controller.OffsetY;

  if (LDeltaX = 0) and (LDeltaY = 0) then
  begin
    Exit;
  end;

  { 옮기는 동안 자식마다 다시 배치하지 않는다 — 끝나고 한 번 }
  HoldLayout(True);
  try
    for var LContainer in Containers do
    begin
      for var I := 0 to LContainer.ControlCount - 1 do
      begin
        var LChild: Vcl.Base.Controls.TControl := LContainer.Controls[I];
        if not StaysPut(LContainer, LChild) then
        begin
          LChild.SetBounds(LChild.Left + LDeltaX, LChild.Top + LDeltaY, LChild.Width, LChild.Height);
        end;
      end;
    end;
  finally
    HoldLayout(False);
  end;
end;

function TScrollContent.WantedSize: TSize;
begin
  Result := FExtent;

  { 주의: 자식 <b>바깥</b>으로 두를 여백. 내용의 크기는 자식의 오른쪽·아래 끝에서 끝나므로, 끝까지 스크롤하면 자식이 창
    가장자리에 딱 붙는다. }
  if Assigned(FRightmost) or Assigned(FLowest) then
  begin
    var LMargin := MulDiv(FContentMargin, FBars.Controller.PPI, 96);
    Inc(Result.cx, LMargin + FHorz.FMargin);
    Inc(Result.cy, LMargin + FVert.FMargin);
  end;

  if not FAutoScroll then
  begin
    { 범위는 앱이 정한다(아래의 Range) }
    Result := Default(TSize);
  end;

  { 델파이 이름으로 정한 범위(VertScrollBar.Range)는 내용의 최소 크기다 }
  Result.cx := Max(Result.cx, FHorz.FMinRange);
  Result.cy := Max(Result.cy, FVert.FMinRange);
end;

procedure TScrollContent.Apply;
begin
  FBars.Sync;

  { 내용이 보이는 곳보다 작으면 그 크기로 — 막대가 없다 }
  { 막대가 있는지는 내용의 크기로 정해지고, 보이는 곳은 막대를 뺀 자리다 }
  var LSize := WantedSize;
  FBars.Controller.SetContentSize(LSize.cx, LSize.cy);
  FBars.Sync;
  var LView := FBars.Controller.ViewportRect;
  FBars.Controller.SetContentSize(Max(LSize.cx, LView.Width), Max(LSize.cy, LView.Height));

  { 내용이 줄었으면 오프셋이 말없이 당겨졌다 — 자식을 거기에 맞춘다(다음 스크롤에서 튀지 않게). }
  Shift;
  TWinReach(FOwner).Invalidate;
end;

procedure TScrollContent.ScrollInView(AControl: Vcl.Base.Controls.TControl);
begin
  { 막 놓은 자식까지 재고, 위치를 그 범위에 맞춘다 }
  Update;
  FBars.Reveal(AControl, False, FHorz.FMargin, FVert.FMargin);
end;

function TScrollContent.GetIncrement: Integer;
begin
  Result := FVert.FHeldIncrement;
end;

procedure TScrollContent.SetIncrement(AValue: Integer);
begin
end;

procedure TScrollContent.SetShown(AValue: TScrollBarVisible);
begin
  FBars.Controller.ScrollBarVisible := AValue;
  Update;
end;

procedure TScrollContent.SetAutoScroll(AValue: Boolean);
begin
  if FAutoScroll <> AValue then
  begin
    FAutoScroll := AValue;
    Update;
  end;
end;

procedure TScrollContent.SetContentMargin(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FContentMargin <> AValue then
  begin
    FContentMargin := AValue;
    Update;
  end;
end;

{$ENDREGION}

{$REGION 'TFormScrollContent'}

constructor TFormScrollContent.Create(AForm: TCustomWinForm; APanel: TCustomWinControl);
begin
  FForm := AForm;
  FPanel := APanel;

  FController := TScrollController.Create(AForm);
  FController.ScrollBarVisible := sbvBoth;
  FController.AutoHide := False;
  FController.OnScroll := ControllerScrolled;

  inherited Create(AForm, TScrollBars.Create(AForm, FController));

  FBars.OnSync := SyncBars;
  FBars.OnStripColor := FormColor;
  FBars.Inner := APanel;
  FBars.HasKept := True;

  TFormReach(FForm).ContentScroll := Self;
  if Assigned(FPanel) then
  begin
    TWinReach(FPanel).ContentScroll := Self;
  end;
end;

destructor TFormScrollContent.Destroy;
begin
  if not (csDestroying in FForm.ComponentState) then
  begin
    { 막대가 붙은 것만 물러난다(Start) }
    var LPosition := Point(FController.OffsetX, FController.OffsetY);
    var LShown := FController.ScrollBarVisible;
    FHorz.FHeldVisible := LShown in [sbvHorizontal, sbvBoth];
    FVert.FHeldVisible := LShown in [sbvVertical, sbvBoth];
    FHorz.FHeldPosition := EnsureRange(LPosition.X, 0, FHorz.FMinRange);
    FVert.FHeldPosition := EnsureRange(LPosition.Y, 0, FVert.FMinRange);

    { 내용을 처음 자리로 }
    FController.OffsetX := 0;
    FController.OffsetY := 0;
    Shift;
    FUpdating := True;
    FBars.Discard;
  end;

  if Assigned(FHorz) then
  begin
    FHorz.FContent := nil;
    FVert.FContent := nil;
  end;

  TFormReach(FForm).ContentScroll := nil;
  if Assigned(FPanel) then
  begin
    TWinReach(FPanel).ContentScroll := nil;
  end;

  FreeAndNil(FBars);
  FreeAndNil(FController);

  if not (csDestroying in FForm.ComponentState) then
  begin
    { 막대가 차지하던 자리를 돌려준다 }
    TFormReach(FForm).LayoutChildren;
    FForm.Invalidate;
  end;

  inherited;
end;

function TFormScrollContent.Containers: TArray<Vcl.Base.Controls.TControl>;
begin
  Result := [FForm];
  if Assigned(FPanel) then
  begin
    Result := Result + [FPanel];
  end;
end;

function TFormScrollContent.Ready: Boolean;
begin
  { 폼은 창이 없어도 제 크기를 안다. 막대 둘이 붙은 뒤에야 잰다 }
  Result := Assigned(FVert) and Assigned(FController) and (FForm.ComponentState * [csLoading, csDestroying] = []);
end;

function TFormScrollContent.Follows: Boolean;
begin
  Result := not FUpdating and Ready and not FForm.AlignDisabled and
    not (Assigned(FPanel) and FPanel.AlignDisabled);
end;

procedure TFormScrollContent.HoldLayout(AHold: Boolean);
begin
  if AHold then
  begin
    FForm.DisableAlign;
    if Assigned(FPanel) then
    begin
      FPanel.DisableAlign;
    end;
  end
  else
  begin
    if Assigned(FPanel) then
    begin
      FPanel.EnableAlign;
    end;
    FForm.EnableAlign;
  end;
end;

function TFormScrollContent.StaysPut(AContainer, AChild: Vcl.Base.Controls.TControl): Boolean;
begin
  Result := AChild.KeepsPlace or (AChild = FPanel) or (AChild is TScrollStrip);
end;

procedure TFormScrollContent.AnchorSize(AContainer: Vcl.Base.Controls.TControl; var AWidth, AHeight: Single);
begin
  { 오른쪽·아래에 앵커를 건 것이 막대 밑에 깔리지 않게 }
  if FLaidV then
  begin
    AWidth := AWidth - FController.EffectiveScrollBarWidth;
  end;

  if FLaidH then
  begin
    AHeight := AHeight - FController.EffectiveScrollBarWidth;
  end;
end;

procedure TFormScrollContent.TakeBars(AContainer: Vcl.Base.Controls.TControl; var AArea: TRectF);
begin
  if FLaidV then
  begin
    AArea.Right := AArea.Right - FController.EffectiveScrollBarWidth;
  end;

  if FLaidH then
  begin
    AArea.Bottom := AArea.Bottom - FController.EffectiveScrollBarWidth;
  end;
end;

procedure TFormScrollContent.Measure;
begin
  FindBetween;
  FLaidView := FBetween;
  if FLaidV then
  begin
    Dec(FLaidView.Right, FController.EffectiveScrollBarWidth);
  end;
  if FLaidH then
  begin
    Dec(FLaidView.Bottom, FController.EffectiveScrollBarWidth);
  end;

  inherited;
end;

procedure TFormScrollContent.Start(AHorz, AVert: TControlScrollBar);
begin
  if AHorz.FHeldVisible then
  begin
    FController.ScrollBarVisible := if AVert.FHeldVisible then sbvBoth else sbvHorizontal;
  end
  else
  begin
    FController.ScrollBarVisible := if AVert.FHeldVisible then sbvVertical else sbvNone;
  end;

  var LPosition := Point(AHorz.FHeldPosition, AVert.FHeldPosition);
  Attach(AHorz, AVert);

  { 막대가 없는 지금의 배치를 먼저 — 앵커는 거기서부터 따라간다 }
  TFormReach(FForm).LayoutChildren;
  FController.OffsetX := LPosition.X;
  FController.OffsetY := LPosition.Y;
end;

function TFormScrollContent.ClipsTo(AContainer: Vcl.Base.Controls.TControl; out AView: TRectF): Boolean;
begin
  AView := Default(TRectF);
  Result := FController.HasV or FController.HasH;
  if Result then
  begin
    AView := TRectF.Create(FController.ViewportRect);
    if AContainer <> FForm then
    begin
      AView.Offset(-AContainer.Left, -AContainer.Top);
    end;
  end;
end;

procedure TFormScrollContent.FindBetween;

  { AContainer 의 가장자리에 놓여 자리를 지키는 것들을 뺀다 }
  procedure Cut(AContainer: Vcl.Base.Controls.TControl; AX, AY: Integer);
  begin
    for var I := 0 to AContainer.ControlCount - 1 do
    begin
      var LChild: Vcl.Base.Controls.TControl := AContainer.Controls[I];
      if not LChild.Visible or not LChild.KeepsPlace or (LChild = FPanel) then
      begin
        Continue;
      end;

      var LSpace := TControlReach(LChild).AlignMargins;
      case LChild.Align of
        alTop:
          FBetween.Top := Max(FBetween.Top, Ceil(LChild.Top + LChild.Height + LSpace.Bottom) + AY);
        alBottom:
          FBetween.Bottom := Min(FBetween.Bottom, Floor(LChild.Top - LSpace.Top) + AY);
        alLeft:
          FBetween.Left := Max(FBetween.Left, Ceil(LChild.Left + LChild.Width + LSpace.Right) + AX);
        alRight:
          FBetween.Right := Min(FBetween.Right, Floor(LChild.Left - LSpace.Left) + AX);
      else
      end;
    end;
  end;

begin
  FBetween := Rect(0, 0, Round(Vcl.Base.Controls.TControl(FForm).Width), Round(Vcl.Base.Controls.TControl(FForm).Height));
  if not Assigned(FPanel) then
  begin
    { 폼이 스스로 그리는 가장자리 }
    var LEdge := FForm.EdgeSpace;
    Dec(FBetween.Right, Round(LEdge.Right));
    Dec(FBetween.Bottom, Round(LEdge.Bottom));
  end;
  Cut(FForm, 0, 0);

  if Assigned(FPanel) and FPanel.Visible then
  begin
    { 창의 테두리로 남긴 자리 }
    var LSpace := TWinReach(FPanel).AlignMargins;
    Inc(FBetween.Left, Round(LSpace.Left));
    Inc(FBetween.Top, Round(LSpace.Top));
    Dec(FBetween.Right, Round(LSpace.Right));
    Dec(FBetween.Bottom, Round(LSpace.Bottom));
    Cut(FPanel, FPanel.Left, FPanel.Top);
  end;

  FBetween.Right := Max(FBetween.Left, FBetween.Right);
  FBetween.Bottom := Max(FBetween.Top, FBetween.Bottom);
end;

procedure TFormScrollContent.SyncBars;
begin
  FindBetween;

  { 막대 하나가 생기면 그만큼 좁아져 다른 하나도 필요해질 수 있다 }
  var LBar := FController.EffectiveScrollBarWidth;
  var LWidth := FController.ContentWidth;
  var LHeight := FController.ContentHeight;
  var LMayV := FController.ScrollBarVisible in [sbvVertical, sbvBoth];
  var LMayH := FController.ScrollBarVisible in [sbvHorizontal, sbvBoth];

  var LVertical := LMayV and (LHeight > FBetween.Height);
  var LHorizontal := LMayH and (LWidth > FBetween.Width - (if LVertical then LBar else 0));
  if LHorizontal and not LVertical then
  begin
    LVertical := LMayV and (LHeight > FBetween.Height - LBar);
  end;

  var LView := FBetween;
  if LVertical then
  begin
    LView.Right := Max(LView.Left, LView.Right - LBar);
  end;
  if LHorizontal then
  begin
    LView.Bottom := Max(LView.Top, LView.Bottom - LBar);
  end;

  FController.SetViewport(LView);
  FController.SetBarBounds(FBetween);
end;

procedure TFormScrollContent.ControllerScrolled(ASender: TObject);
begin
  Shift;
  FBars.Invalidate;
end;

function TFormScrollContent.FormColor: TColor;
begin
  Result := if Assigned(FPanel) then FPanel.ColorForChildren else FForm.ColorForChildren;
end;

procedure TFormScrollContent.EndsOf(AContainer, AChild: Vcl.Base.Controls.TControl; out ARight, ABottom: Integer);
begin
  ARight := 0;
  ABottom := 0;
  if not AChild.Visible or StaysPut(AContainer, AChild) then
  begin
    Exit;
  end;

  { 보이는 곳의 왼쪽 위에서부터 }
  var LFromLeft := FShiftedX - FLaidView.Left;
  var LFromTop := FShiftedY - FLaidView.Top;
  if AContainer <> FForm then
  begin
    Inc(LFromLeft, Round(AContainer.Left));
    Inc(LFromTop, Round(AContainer.Top));
  end;

  if AChild.Align in [alNone, alLeft] then
  begin
    ARight := Round(AChild.Left + AChild.Width) + LFromLeft;
  end;
  if AChild.Align in [alNone, alTop] then
  begin
    ABottom := Round(AChild.Top + AChild.Height) + LFromTop;
  end;

  { 가장자리를 따라다니는 것은 밖에 있을 때만 }
  if AChild.Align = alNone then
  begin
    if (akRight in AChild.Anchors) and (ARight <= FLaidView.Width) then
    begin
      ARight := 0;
    end;
    if (akBottom in AChild.Anchors) and (ABottom <= FLaidView.Height) then
    begin
      ABottom := 0;
    end;
  end;
end;

function TFormScrollContent.WantedSize: TSize;
begin
  Result := inherited;

  { 판의 안쪽 여백은 끝까지 굴렸을 때도 남는다. 넘치지 않으면 여백 때문에 막대가 생기지는 않는다 }
  if Assigned(FPanel) and (FPanel.ControlCount > 0) then
  begin
    if Result.cx > FBetween.Width then
    begin
      Inc(Result.cx, FPanel.Padding.Right);
    end;
    if Result.cy > FBetween.Height then
    begin
      Inc(Result.cy, FPanel.Padding.Bottom);
    end;
  end;
end;

procedure TFormScrollContent.Apply;
begin
  { 막대가 생기거나 없어지면 정렬과 앵커가 달라지니 다시 배치하고 다시 잰다. 막대는 많아야 둘이다 }
  for var I := 1 to 3 do
  begin
    var LSize := WantedSize;
    FController.SetContentSize(LSize.cx, LSize.cy);
    { 새 크기로 막대를 정한다 }
    FBars.Sync;

    if (FController.HasV = FLaidV) and (FController.HasH = FLaidH) then
    begin
      Shift;
      FBars.Place;
      Break;
    end;

    FLaidV := FController.HasV;
    FLaidH := FController.HasH;
    HoldLayout(True);
    try
      Shift;
      FBars.Place;
    finally
      HoldLayout(False);
    end;
    Measure;
  end;

  FForm.Invalidate;
end;

function TFormScrollContent.Wheel(AShift: TShiftState; ADelta: Integer): Boolean;
begin
  FBars.Sync;
  Result := FController.MouseWheel(AShift, ADelta);
end;

function TFormScrollContent.DragMove(AShift: TShiftState; X, Y: Integer): Boolean;
begin
  Result := FController.IsDragging;
  if Result then
  begin
    FBars.Sync;
    FController.MouseMove(AShift, X, Y);
    FBars.Invalidate;
  end;
end;

function TFormScrollContent.DragEnd(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer): Boolean;
begin
  { 화살표를 누르고 있던 것도 여기서 끝난다 }
  Result := FController.MouseUp(AButton, AShift, X, Y);
  FBars.Invalidate;
end;

{$ENDREGION}

end.
