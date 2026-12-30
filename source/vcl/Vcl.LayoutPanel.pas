/// <summary>
///   A grid container whose layout the user can change at run time.
/// </summary>
/// <remarks>
///   Adds two things on top of what <see cref="TGridPanel"/> already does (column/row bands, cell fixing, merging):
///   dragging children to other cells in edit mode, and saving and restoring that layout.
///   <para>Warning: the place DevExpress <c>LayoutControl</c> filled. Instead of writing anew it inherits the grid
///   panel, because the layout calculation, merging and band size rules are already proven — with two sets of the same
///   rules, the day comes when only one gets fixed.</para>
///
///   <para>Warning: it intercepts the mouse only in edit mode. When on, a transparent cover (overlay) is put
///   over the children to receive clicks — otherwise clicks go to child controls first and dragging does not start
///   (pressing a button to drag it presses the button). When off, the cover is hidden and it behaves as usual.</para>
/// </remarks>
unit Vcl.LayoutPanel;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Controls,          { TCustomControl: base of the cover (overlay) }
  Vcl.Direct2D,
  Vcl.GridPanel;
{$ENDREGION}

type
  TLayoutPanel = class;

  /// <summary>
  ///   Transparent cover receiving the mouse in edit mode. The drag guide line is drawn here too.
  /// </summary>
  /// <remarks>Warning: it is separate because <see cref="TLayoutPanel"/> is a container and does not receive clicks
  ///   over itself — the children take them first.</remarks>
  TLayoutOverlay = class(TCustomControl)
  public
    destructor Destroy; override;
  private
    FOwnerPanel: TLayoutPanel;
    { The panel appearance captured just before showing the cover: the cover draws on top of this. }
    FSnapshot: TBitmap;
  protected
    procedure CancelPointerTracking; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>A grid container with run-time layout editing.</summary>
  [ComponentPlatforms(pfidWindows)]
  TLayoutPanel = class(TGridPanel)
  private
    FCustomizing: Boolean;
    FDragControl: TControl;
    FDropCol: Integer;
    FDropRow: Integer;
    FOverlay: TLayoutOverlay;

    FOnLayoutChanged: TNotifyEvent;
    procedure SetCustomizing(AValue: Boolean);
    { Captures the appearance of the children under the cover (hiding the cover briefly). }
    procedure TakeOverlaySnapshot;
    { Captures the appearance of this panel's client area into ATarget (already sized). }
    function  CaptureClient(ATarget: Vcl.Graphics.TBitmap): Boolean;
  protected
    procedure Resize; override;
    /// <summary>Raises <see cref="OnLayoutChanged"/> after the layout changes by user action.</summary>
    procedure DoLayoutChanged; virtual;
    /// <summary>Cell (column, row) at client coordinates. Both -1 outside the grid.</summary>
    procedure CellAt(AX, AY: Integer; out ACol, ARow: Integer);
    /// <summary>The child placed there (nil if none).</summary>
    function  ChildAt(AX, AY: Integer): TControl;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Exports the current layout as JSON: holds child <c>Name</c>, cell and span counts.
    /// </summary>
    /// <returns>Layout JSON.</returns>
    /// <remarks>
    ///   Warning: children without a name are not included — no match can be found when restoring. Give a
    ///   <c>Name</c> to controls created at run time.
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   Restores the layout from JSON made by <see cref="SaveLayout"/>.
    /// </summary>
    /// <param name="AJson">Saved JSON. Does nothing if an empty string.</param>
    /// <remarks>Children not in the JSON are not touched (so newly added controls do not disappear).</remarks>
    procedure LoadLayout(const AJson: string);
  published
    /// <summary>
    ///   Edit mode: when on, children can be dragged to other cells (default False).
    /// </summary>
    /// <remarks>
    ///   Warning: while on, children receive no clicks (the cover takes the mouse).
    ///   Be sure to turn it off when done editing.
    /// </remarks>
    property Customizing: Boolean read FCustomizing write SetCustomizing default False;
    /// <summary>Raised after the user moves a child and the layout changes.</summary>
    property OnLayoutChanged: TNotifyEvent read FOnLayoutChanged write FOnLayoutChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Winapi.WinSpool,   { PrintWindow }
  System.Json,
  System.JsonHelpers,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

{$REGION 'TLayoutOverlay'}

destructor TLayoutOverlay.Destroy;
begin
  FSnapshot.Free;

  inherited;
end;

procedure TLayoutOverlay.CancelPointerTracking;
begin
  inherited;

  { 주의: 캡처를 잃으면(Alt+Tab·모달) 끌기를 내린다 — 남겨 두면 놓을 칸 강조가 단추 없이 커서를 따라다니고, 다른 칸에서
    아무 단추나 떼면 그 칸으로 옮겨졌다. }
  if Assigned(FOwnerPanel) and Assigned(FOwnerPanel.FDragControl) then
  begin
    FOwnerPanel.FDragControl := nil;
    FOwnerPanel.FDropCol := -1;
    FOwnerPanel.FDropRow := -1;
    Invalidate;
  end;
end;

procedure TLayoutOverlay.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or (FOwnerPanel = nil) then
  begin
    Exit;
  end;

  FOwnerPanel.FDragControl := FOwnerPanel.ChildAt(AX, AY);
  FOwnerPanel.FDropCol := -1;
  FOwnerPanel.FDropRow := -1;

  Invalidate;
end;

procedure TLayoutOverlay.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (FOwnerPanel = nil) or (FOwnerPanel.FDragControl = nil) then
  begin
    Exit;
  end;

  var LCol: Integer;
  var LRow: Integer;
  FOwnerPanel.CellAt(AX, AY, LCol, LRow);

  if (LCol <> FOwnerPanel.FDropCol) or (LRow <> FOwnerPanel.FDropRow) then
  begin
    FOwnerPanel.FDropCol := LCol;
    FOwnerPanel.FDropRow := LRow;
    Invalidate;
  end;
end;

procedure TLayoutOverlay.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  // 끌기는 왼쪽 단추로만 시작하고 끝난다 — 끄는 중 다른 단추를 뗀 것으로 놓지 않는다.
  if (AButton <> mbLeft) or (FOwnerPanel = nil) then
  begin
    Exit;
  end;

  var LCtrl := FOwnerPanel.FDragControl;
  var LCol := FOwnerPanel.FDropCol;
  var LRow := FOwnerPanel.FDropRow;

  { 상태를 먼저 턴다 — 아래에서 재배치가 일어나며 다시 그리기가 돌기 때문이다. }
  FOwnerPanel.FDragControl := nil;
  FOwnerPanel.FDropCol := -1;
  FOwnerPanel.FDropRow := -1;

  Invalidate;

  if (LCtrl = nil) or (LCol < 0) or (LRow < 0) then
  begin
    Exit;
  end;

  { 주의: 병합 수를 지킨다 — 빼면 SetCell 의 기본값(1)으로 병합이 풀렸다. 놓을 칸에 다른 자식이 있으면 자리를 바꾼다 —
    그대로 놓으면 둘이 같은 칸에 포개졌다(디자인 중 끌어 놓기와 같은 규칙). }
  var LOld := FOwnerPanel.PlacementOf(LCtrl);
  var LCellRect := FOwnerPanel.CellRect(LCol, LRow);
  var LOther := FOwnerPanel.ChildAt(LCellRect.CenterPoint.X, LCellRect.CenterPoint.Y);
  if LOther = LCtrl then
  begin
    LOther := nil;
  end;

  FOwnerPanel.DisableAlign;
  try
    if Assigned(LOther) then
    begin
      var LTheirs := FOwnerPanel.PlacementOf(LOther);
      FOwnerPanel.SetCell(LOther, LOld.Col, LOld.Row, LTheirs.ColSpan, LTheirs.RowSpan);
    end;

    FOwnerPanel.SetCell(LCtrl, LCol, LRow, System.Math.Max(1, LOld.ColSpan), System.Math.Max(1, LOld.RowSpan));
  finally
    FOwnerPanel.EnableAlign;
  end;

  FOwnerPanel.TakeOverlaySnapshot;
  FOwnerPanel.DoLayoutChanged;
end;

procedure TLayoutOverlay.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 덮개는 보이지 않아야 한다 — 덮기 직전 떠 둔 패널 모습을 바탕으로 깔고 안내선을 그린다.
    주의: 아무것도 칠하지 않으면 투명해지지 않는다 — 창 렌더타깃은 칠하지 않은 자리가 검게 남고, 형제 창은 서로를
    잘라내(WS_CLIPSIBLINGS) 아래 자식이 비치지도 않아, 편집 모드를 켜면 패널이 통째로 검게 덮였다. }
  if Assigned(FSnapshot) and not FSnapshot.Empty then
  begin
    D2D.DrawBitmap(FSnapshot, Rect(0, 0, FSnapshot.Width, FSnapshot.Height), False);
  end
  else
  begin
    D2D.Clear(BackgroundColor(clBtnFace));
  end;

  if (FOwnerPanel = nil) or (FOwnerPanel.FDragControl = nil) then
  begin
    Exit;
  end;

  if (FOwnerPanel.FDropCol < 0) or (FOwnerPanel.FDropRow < 0) then
  begin
    Exit;
  end;

  { 놓을 칸을 테두리로 표시한다. }
  var LRect := FOwnerPanel.CellRect(FOwnerPanel.FDropCol, FOwnerPanel.FDropRow);
  if not LRect.IsEmpty then
  begin
    D2D.FillRect(LRect, Theme('selection'), 0.25);
    D2D.DrawRect(LRect, Theme('accent'), 1.0, 2);
  end;
end;

{$ENDREGION}

{$REGION 'TLayoutPanel'}

constructor TLayoutPanel.Create(AOwner: TComponent);
begin
  inherited;

  FCustomizing := False;
  FDropCol := -1;
  FDropRow := -1;
end;

procedure TLayoutPanel.CellAt(AX, AY: Integer; out ACol, ARow: Integer);
begin
  ACol := -1;
  ARow := -1;

  for var C := 0 to ColumnCollection.Count - 1 do
  begin
    for var R := 0 to RowCollection.Count - 1 do
    begin
      var LRect := CellRect(C, R);
      if PtInRect(LRect, Point(AX, AY)) then
      begin
        ACol := C;
        ARow := R;

        Exit;
      end;
    end;
  end;
end;

function TLayoutPanel.ChildAt(AX, AY: Integer): TControl;
begin
  Result := nil;

  { 뒤에서부터 본다 — 나중에 놓인 것이 위에 있다. }
  for var I := ControlCount - 1 downto 0 do
  begin
    var LCtrl := Controls[I];

    { 덮개 자신은 건너뛴다 — 안 그러면 늘 덮개가 잡힌다. }
    if LCtrl = FOverlay then
    begin
      Continue;
    end;

    if LCtrl.Visible and PtInRect(LCtrl.BoundsRect, Point(AX, AY)) then
    begin
      Exit(LCtrl);
    end;
  end;
end;

const
  { PrintWindow 플래그(Winapi.Windows 에 없다). }
  PW_RENDERFULLCONTENT = 2;

function TLayoutPanel.CaptureClient(ATarget: Vcl.Graphics.TBitmap): Boolean;
begin
  { 주의: 최상위 창을 PrintWindow(PW_RENDERFULLCONTENT)로 떠서 이 패널 자리만 잘라 낸다 — 자식 창에 걸면 검은 화면이
    나온다. 그것이 거부되면(창이 화면 합성 대상이 아닐 때 등) 이 창의 DC 에서 바로 읽는다 — 화면 합성 아래에서는 창의
    표면을 읽으므로 자식(창 렌더타깃 포함)까지 담긴다. }
  Result := False;
  var LRoot := GetAncestor(Handle, GA_ROOT);
  var LWinRect: TRect;
  if (LRoot <> 0) and GetWindowRect(LRoot, LWinRect) then
  begin
    var LFull := Vcl.Graphics.TBitmap.Create;
    try
      LFull.PixelFormat := pf32bit;
      LFull.SetSize(LWinRect.Width, LWinRect.Height);
      if PrintWindow(LRoot, LFull.Canvas.Handle, PW_RENDERFULLCONTENT) then
      begin
        var LOrigin := ClientToScreen(Point(0, 0));
        Result := BitBlt(ATarget.Canvas.Handle, 0, 0, ATarget.Width, ATarget.Height, LFull.Canvas.Handle,
          LOrigin.X - LWinRect.Left, LOrigin.Y - LWinRect.Top, SRCCOPY);
      end;
    finally
      LFull.Free;
    end;
  end;

  if Result then
  begin
    Exit;
  end;

  var LDC := GetDC(Handle);
  if LDC = 0 then
  begin
    Exit;
  end;

  try
    Result := BitBlt(ATarget.Canvas.Handle, 0, 0, ATarget.Width, ATarget.Height, LDC, 0, 0, SRCCOPY);
  finally
    ReleaseDC(Handle, LDC);
  end;
end;

procedure TLayoutPanel.TakeOverlaySnapshot;
begin
  if (FOverlay = nil) or not HandleAllocated then
  begin
    if Assigned(FOverlay) then
    begin
      FOverlay.Visible := True;
      FOverlay.BringToFront;
    end;

    Exit;
  end;

  { 덮개를 잠깐 감추고 자식들을 다 그리게 한 뒤 그 모습을 뜬다. 주의: PrintWindow(PW_RENDERFULLCONTENT) 로 뜬다 — 자식이
    창 렌더타깃(D2D)으로 그리므로 GDI 의 PaintTo·BitBlt 로는 빈 화면이 나온다(Vcl.Direct2D 참조). }
  FOverlay.Visible := False;
  RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_UPDATENOW or RDW_ALLCHILDREN);

  if not Assigned(FOverlay.FSnapshot) then
  begin
    FOverlay.FSnapshot := Vcl.Graphics.TBitmap.Create;
    FOverlay.FSnapshot.PixelFormat := pf32bit;
  end;

  FOverlay.FSnapshot.SetSize(System.Math.Max(1, ClientWidth), System.Math.Max(1, ClientHeight));
  if not CaptureClient(FOverlay.FSnapshot) then
  begin
    FOverlay.FSnapshot.SetSize(0, 0);   // 못 떴으면 바탕색으로 칠한다
  end;

  FOverlay.Visible := True;
  FOverlay.BringToFront;
  FOverlay.Invalidate;
end;

procedure TLayoutPanel.Resize;
begin
  inherited;

  // 편집 중 크기가 바뀌면 칸 배치가 달라지므로 다시 뜬다.
  if FCustomizing and Assigned(FOverlay) and FOverlay.Visible then
  begin
    TakeOverlaySnapshot;
  end;
end;

procedure TLayoutPanel.DoLayoutChanged;
begin
  if Assigned(FOnLayoutChanged) then
  begin
    FOnLayoutChanged(Self);
  end;
end;

procedure TLayoutPanel.SetCustomizing(AValue: Boolean);
begin
  if FCustomizing = AValue then
  begin
    Exit;
  end;

  FCustomizing := AValue;

  if FCustomizing then
  begin
    if FOverlay = nil then
    begin
      FOverlay := TLayoutOverlay.Create(Self);
      FOverlay.Parent := Self;          // Parent 를 가장 먼저
      FOverlay.FOwnerPanel := Self;
      FOverlay.Align := alClient;
    end;

    TakeOverlaySnapshot;
  end
  else
  if FOverlay <> nil then
  begin
    FOverlay.Visible := False;
  end;

  Invalidate;
end;

function TLayoutPanel.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := 1;

    var LArr := LRoot.A['items'];
    for var I := 0 to ControlCount - 1 do
    begin
      var LCtrl := Controls[I];
      if (LCtrl = FOverlay) or (LCtrl.Name = '') then
      begin
        Continue;
      end;

      var LPlace := PlacementOf(LCtrl);

      var LObj := LArr.AddObject;
      LObj.S['name'] := LCtrl.Name;
      LObj.I['col'] := LPlace.Col;
      LObj.I['row'] := LPlace.Row;
      LObj.I['colSpan'] := LPlace.ColSpan;
      LObj.I['rowSpan'] := LPlace.RowSpan;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TLayoutPanel.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  { 주의: TryParseObj 는 깨진 JSON 에 예외 대신 nil 을 준다 — 저장해 둔 배치가 망가져
    있어도 화면은 기본 배치로 떠야 한다. }
  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LArr := LRoot.PathArr('items');
    if LArr = nil then
    begin
      Exit;
    end;

    for var I := 0 to LArr.Count - 1 do
    begin
      var LObj := LArr.O[I];

      var LName := LObj.Str('name');
      if LName = '' then
      begin
        Continue;
      end;

      { 이름으로 짝을 찾는다 — 인덱스로 맞추면 자식을 하나 더한 순간 전부 밀린다. }
      for var K := 0 to ControlCount - 1 do
      begin
        if SameText(Controls[K].Name, LName) then
        begin
          { 주의: 기본값을 반드시 준다 — 0 은 「0번 칸」이라는 뜻이 있는 값이라,
            없는 키를 0 으로 받으면 배치가 무너진다. }
          { 주의: 칸 번호가 없거나(-1) 지금 격자 밖이면 그 항목은 두고 넘어간다 — SetCell 은 음수를 0 으로 접어, 키가
            빠진 항목이 0번 칸으로 가 기존 자식과 겹쳤다. 저장 뒤 열·행 수가 줄어든 경우도 같다. }
          var LCol := LObj.Int('col', -1);
          var LRow := LObj.Int('row', -1);
          if (LCol >= 0) and (LRow >= 0) and (LCol < ColumnCollection.Count) and (LRow < RowCollection.Count) then
          begin
            SetCell(Controls[K], LCol, LRow, LObj.Int('colSpan', 1), LObj.Int('rowSpan', 1));
          end;

          Break;
        end;
      end;
    end;
  finally
    LRoot.Free;
  end;
end;

{$ENDREGION}

function TLayoutOverlay.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

end.
