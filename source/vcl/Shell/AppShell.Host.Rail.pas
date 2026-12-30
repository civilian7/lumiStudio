/// <summary>
///   Icon strip of the shell sidebar: lines up pane icons vertically (horizontally for the bottom area) at the outer
///   edge of a workbench area.
/// </summary>
/// <remarks>
///   <para>Pressing an icon brings its pane forward. Pressing again the <b>icon of a pane already visible</b> collapses
///   the area and leaves only the strip. Pressing any icon while collapsed expands it and shows that pane (the same as
///   the VS Code activity bar).</para>
///   <para>The strip's items are the workbench panes whose <c>DefaultArea</c> is this strip's area. Even if a pane is
///   dragged to another area, the icon stays in the strip of the default area: pressing it brings the pane forward
///   where it is now.</para>
///   <para>Warning: the collapsed state (<see cref="TShellRail.Collapsed"/>) is held by the strip and saved by the
///   shell layout document (<c>TShellLayout</c>): it is not put in the workbench JSON.</para>
/// </remarks>
unit AppShell.Host.Rail;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Workbench;
{$ENDREGION}

const
  /// <summary>Thickness of the strip (width of a vertical strip, height of a horizontal one), 96dpi logical
/// value.</summary>
  SHELL_RAIL_SIZE = 40;

type
  /// <summary>One icon on the strip: corresponds to one pane.</summary>
  TShellRailItem = record
    /// <summary>Pane ID.</summary>
    PanelId: string;
    /// <summary>Pane title (tooltip).</summary>
    Caption: string;
    /// <summary>SVG icon name. If empty, the first letter of the title is drawn.</summary>
    Icon: string;
  end;

  /// <summary>
  ///   Icon strip of the shell sidebar (D2D). Uses only the workbench's public API (<c>AreaVisible</c>,
  ///   <c>ShowPanel</c>, <c>IsPanelShown</c>).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShellRail = class(TCustomControl)
  private
    FArea: TWorkbenchArea;
    FCollapsed: Boolean;
    FHoverIndex: Integer;
    FItemFilter: TFunc<string, Boolean>;
    FWorkbench: TWorkbench;

    FOnCollapsedChanged: TNotifyEvent;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    function  IsVertical: Boolean;
    function  ItemExtent: Integer;
    procedure SetArea(AValue: TWorkbenchArea);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetWorkbench(AValue: TWorkbench);
  protected
    /// <summary>The collapsed state changed. Calls <see cref="OnCollapsedChanged"/>.</summary>
    procedure DoCollapsedChanged; virtual;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Makes the strip of the left area. The workbench is empty.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   The same as pressing the icon: if collapsed, expands and shows the pane; if the pane is already visible,
    ///   collapses; otherwise shows the pane.
    /// </summary>
    /// <param name="APanelId">Pane ID. Even a pane not on this strip is shown if it is on the workbench.</param>
    procedure ActivateItem(const APanelId: string);
    /// <summary>The first pane of this strip among the panes visible now. An empty string if none.</summary>
    function  ActivePanelId: string;
    /// <summary>Ordinal of the icon at that point. -1 if none.</summary>
    function  ItemAt(AX, AY: Integer): Integer;
    /// <summary>Rectangle of an icon (client coordinates).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary>Icons of the strip (in workbench registration order).</summary>
    function  Items: TArray<TShellRailItem>;
    /// <summary>
    ///   If the area became visible again on the workbench side (a pane command showed a pane), clears the collapsed
    ///   state. No notification.
    /// </summary>
    procedure SyncFromWorkbench;

    /// <summary>
    ///   Whether the area is collapsed. Setting <c>True</c> hides the area (<c>AreaVisible = False</c>) and leaves only
    ///   the strip.
    /// </summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed;
    /// <summary>Receives a pane ID and answers whether to put it on the strip. If empty, all panes whose default area
/// matches are put on.</summary>
    property ItemFilter: TFunc<string, Boolean> read FItemFilter write FItemFilter;
  published
    property Align;
    property Anchors;
    /// <summary>Area this strip handles. For the bottom area the strip lies horizontally.</summary>
    property Area: TWorkbenchArea read FArea write SetArea default waLeft;
    property ShowHint default True;
    property Visible;
    /// <summary>Workbench from which panes are read and moved.</summary>
    property Workbench: TWorkbench read FWorkbench write SetWorkbench;
    /// <summary>When the collapsed state changed (by icon, command or code).</summary>
    property OnCollapsedChanged: TNotifyEvent read FOnCollapsedChanged write FOnCollapsedChanged;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms,
  Vcl.Svg,
  Vcl.Themes;
{$ENDREGION}

const
  // 96dpi 논리값
  ICON_SIZE_96 = 20;
  ACCENT_96 = 2;

{$REGION 'TShellRail'}
constructor TShellRail.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FArea := waLeft;
  FHoverIndex := -1;
  ShowHint := True;
  Width := SHELL_RAIL_SIZE;
  Height := 200;
  Align := alLeft;
end;

function TShellRail.IsVertical: Boolean;
begin
  Result := FArea <> waBottom;
end;

function TShellRail.ItemExtent: Integer;
begin
  Result := Sc(SHELL_RAIL_SIZE);
end;

procedure TShellRail.SetArea(AValue: TWorkbenchArea);
begin
  if FArea = AValue then
  begin
    Exit;
  end;

  if Assigned(FWorkbench) then
  begin
    FWorkbench.AutoHideStrips[FArea] := True;
    FWorkbench.AutoHideStrips[AValue] := False;
  end;

  FArea := AValue;
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  // 영역이 바뀌면 붙는 쪽도 바뀐다 — 줄은 영역의 바깥 가장자리에 선다.
  case FArea of
    waRight:
      begin
        Align := alRight;
      end;
    waBottom:
      begin
        Align := alBottom;
      end;
  else
    Align := alLeft;
  end;

  Invalidate;
end;

procedure TShellRail.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then
  begin
    Exit;
  end;

  FCollapsed := AValue;
  if Assigned(FWorkbench) and not (csDesigning in ComponentState) then
  begin
    if not AValue and FWorkbench.HiddenAll then
    begin
      FWorkbench.HiddenAll := False;
    end;

    FWorkbench.AreaVisible[FArea] := not AValue;
  end;

  Invalidate;
  DoCollapsedChanged;
end;

procedure TShellRail.SetWorkbench(AValue: TWorkbench);
begin
  if FWorkbench = AValue then
  begin
    Exit;
  end;

  if Assigned(FWorkbench) then
  begin
    FWorkbench.RemoveFreeNotification(Self);
    FWorkbench.AutoHideStrips[FArea] := True;
  end;

  FWorkbench := AValue;
  if Assigned(FWorkbench) then
  begin
    FWorkbench.FreeNotification(Self);
    // 이 줄이 판 아이콘을 보이므로 자동숨김 탭 띠는 겹친다 — 끈다.
    FWorkbench.AutoHideStrips[FArea] := False;
  end;

  Invalidate;
end;

procedure TShellRail.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FWorkbench) then
  begin
    FWorkbench := nil;
  end;
end;

procedure TShellRail.DoCollapsedChanged;
begin
  if Assigned(FOnCollapsedChanged) then
  begin
    FOnCollapsedChanged(Self);
  end;
end;

function TShellRail.Items: TArray<TShellRailItem>;
var
  LItem: TShellRailItem;
begin
  Result := nil;
  if not Assigned(FWorkbench) then
  begin
    Exit;
  end;

  for var I := 0 to FWorkbench.PanelCount - 1 do
  begin
    var LPanel := FWorkbench.Panels[I];
    if (LPanel.DefaultArea <> FArea) or (Assigned(FItemFilter) and not FItemFilter(LPanel.PanelId)) then
    begin
      Continue;
    end;

    LItem.PanelId := LPanel.PanelId;
    LItem.Caption := LPanel.Caption;
    LItem.Icon := LPanel.IconName;
    Result := Result + [LItem];
  end;
end;

function TShellRail.ItemRect(AIndex: Integer): TRect;
begin
  var LExtent := ItemExtent;
  if IsVertical then
  begin
    Result := Rect(0, AIndex * LExtent, ClientWidth, (AIndex + 1) * LExtent);
  end
  else
  begin
    Result := Rect(AIndex * LExtent, 0, (AIndex + 1) * LExtent, ClientHeight);
  end;
end;

function TShellRail.ItemAt(AX, AY: Integer): Integer;
begin
  var LItems := Items;
  for var I := 0 to High(LItems) do
  begin
    if ItemRect(I).Contains(Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TShellRail.ActivePanelId: string;
begin
  Result := '';
  if not Assigned(FWorkbench) or FCollapsed then
  begin
    Exit;
  end;

  for var LItem in Items do
  begin
    if FWorkbench.IsPanelShown(LItem.PanelId) then
    begin
      Exit(LItem.PanelId);
    end;
  end;
end;

procedure TShellRail.ActivateItem(const APanelId: string);
begin
  if not Assigned(FWorkbench) or (FWorkbench.FindPanel(APanelId) = nil) then
  begin
    Exit;
  end;

  if FCollapsed then
  begin
    Collapsed := False;
    FWorkbench.ShowPanel(APanelId);
  end
  else
  if FWorkbench.IsPanelShown(APanelId) then
  begin
    Collapsed := True;
  end
  else
  begin
    FWorkbench.ShowPanel(APanelId);
  end;

  Invalidate;
end;

procedure TShellRail.SyncFromWorkbench;
begin
  if not Assigned(FWorkbench) then
  begin
    Exit;
  end;

  // 주의: 한쪽으로만 맞춘다 — 영역이 감춰졌다고 접힘으로 보지 않는다. 「모든 패널 숨기기」는 그 자리의 임시 상태라
  //   접힘으로 옮겨 적으면 숨기기를 풀어도 영역이 돌아오지 않는다.
  if FCollapsed and FWorkbench.AreaVisible[FArea] and not FWorkbench.HiddenAll then
  begin
    FCollapsed := False;
  end;

  Invalidate;
end;

procedure TShellRail.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LIndex := ItemAt(AX, AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  ActivateItem(Items[LIndex].PanelId);
end;

procedure TShellRail.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := ItemAt(AX, AY);
  if LIndex = FHoverIndex then
  begin
    Exit;
  end;

  FHoverIndex := LIndex;
  if LIndex >= 0 then
  begin
    Hint := Items[LIndex].Caption;
  end
  else
  begin
    Hint := '';
  end;

  Application.CancelHint;
  Invalidate;
end;

procedure TShellRail.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    Invalidate;
  end;
end;

procedure TShellRail.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBg := ThemeColorOr('sidebar.bg', Theme('bg'));
  ACanvas.Clear(LBg);

  var LText := Theme('text');
  var LDim := Theme('text.secondary');
  var LAccent := Theme('accent');
  var LHover := Theme('tab.hover');
  var LActive := ActivePanelId;
  var LIcon := Sc(ICON_SIZE_96);
  var LItems := Items;

  for var I := 0 to High(LItems) do
  begin
    var LRect := ItemRect(I);
    var LIsActive := SameText(LItems[I].PanelId, LActive);

    if I = FHoverIndex then
    begin
      ACanvas.FillRect(LRect, LHover);
    end;

    // 활성 표시는 바깥 가장자리의 막대다 — 아이콘 색만으로는 접힌 줄에서 무엇이 마지막이었는지 안 보인다.
    if LIsActive then
    begin
      var LBar := LRect;
      case FArea of
        waRight:
          begin
            LBar.Left := LBar.Right - Sc(ACCENT_96);
          end;
        waBottom:
          begin
            LBar.Top := LBar.Bottom - Sc(ACCENT_96);
          end;
      else
        LBar.Right := LBar.Left + Sc(ACCENT_96);
      end;

      ACanvas.FillRect(LBar, LAccent);
    end;

    var LColor := LDim;
    if LIsActive or (I = FHoverIndex) then
    begin
      LColor := LText;
    end;

    var LX := LRect.Left + (LRect.Width - LIcon) div 2;
    var LY := LRect.Top + (LRect.Height - LIcon) div 2;
    if LItems[I].Icon <> '' then
    begin
      SvgIcons.Draw(LItems[I].Icon, ACanvas, LX, LY, LIcon, LColor);
    end
    else
    if LItems[I].Caption <> '' then
    begin
      var LChar := Copy(LItems[I].Caption, 1, 1);
      ACanvas.DrawText(LChar, LRect.Left + (LRect.Width - ACanvas.TextWidth(LChar)) div 2,
        LRect.Top + (LRect.Height - ACanvas.TextHeight(LChar)) div 2, LColor);
    end;
  end;

  // 안쪽 가장자리의 선 — 판과 줄을 가른다.
  var LLine := ClientRect;
  case FArea of
    waRight:
      begin
        LLine.Right := LLine.Left + 1;
      end;
    waBottom:
      begin
        LLine.Bottom := LLine.Top + 1;
      end;
  else
    LLine.Left := LLine.Right - 1;
  end;

  ACanvas.FillRect(LLine, Theme('border'));
end;
{$ENDREGION}

end.
