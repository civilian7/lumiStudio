/// <summary>
///   셸 사이드바의 아이콘 줄 — 워크벤치 영역 바깥 가장자리에 판 아이콘을 세로(아래 영역은 가로)로 늘어놓는다.
/// </summary>
/// <remarks>
///   <para>아이콘을 누르면 그 판을 앞에 낸다. <b>이미 보이는 판의 아이콘</b>을 다시 누르면 영역을 접고 줄만 남긴다.
///   접힌 채 아무 아이콘이나 누르면 펼치고 그 판을 낸다(VS Code 의 활동 막대와 같다).</para>
///   <para>줄의 항목은 워크벤치의 판 가운데 <c>DefaultArea</c> 가 이 줄의 영역인 것이다. 판을 끌어 다른 영역으로 옮겨도
///   아이콘은 기본 영역의 줄에 남는다 — 누르면 판이 지금 있는 자리에서 앞으로 나온다.</para>
///   <para>주의: 접힘(<see cref="TShellRail.Collapsed"/>)은 줄이 들고 있고 셸 배치 문서(<c>TShellLayout</c>)가
///   저장한다 — 워크벤치 JSON 에는 넣지 않는다.</para>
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
  /// <summary>줄의 굵기(세로 줄의 폭·가로 줄의 높이), 96dpi 논리값.</summary>
  SHELL_RAIL_SIZE = 40;

type
  /// <summary>줄에 놓이는 아이콘 하나 — 판 하나에 해당한다.</summary>
  TShellRailItem = record
    /// <summary>판 ID.</summary>
    PanelId: string;
    /// <summary>판 제목(툴팁).</summary>
    Caption: string;
    /// <summary>SVG 아이콘 이름. 비면 제목 첫 글자를 그린다.</summary>
    Icon: string;
  end;

  /// <summary>
  ///   셸 사이드바의 아이콘 줄(D2D). 워크벤치의 공개 API(<c>AreaVisible</c>·<c>ShowPanel</c>·<c>IsPanelShown</c>)만 쓴다.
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
    /// <summary>접힘이 바뀌었다. <see cref="OnCollapsedChanged"/> 를 부른다.</summary>
    procedure DoCollapsedChanged; virtual;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>왼쪽 영역의 줄을 만든다. 워크벤치는 비어 있다.</summary>
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   아이콘을 누른 것과 같다 — 접혀 있으면 펼치고 그 판을 내고, 그 판이 이미 보이면 접고, 아니면 그 판을 낸다.
    /// </summary>
    /// <param name="APanelId">판 ID. 이 줄에 없는 판이어도 워크벤치에 있으면 낸다.</param>
    procedure ActivateItem(const APanelId: string);
    /// <summary>지금 보이는 판 가운데 이 줄의 첫 판. 없으면 빈 문자열.</summary>
    function  ActivePanelId: string;
    /// <summary>그 점에 있는 아이콘의 순번. 없으면 -1.</summary>
    function  ItemAt(AX, AY: Integer): Integer;
    /// <summary>아이콘의 사각형(클라이언트 좌표).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary>줄의 아이콘들(워크벤치 등록 차례).</summary>
    function  Items: TArray<TShellRailItem>;
    /// <summary>
    ///   워크벤치 쪽에서 영역이 다시 보이게 됐으면(판 명령으로 판을 낸 경우) 접힘을 푼다. 통지는 내지 않는다.
    /// </summary>
    procedure SyncFromWorkbench;

    /// <summary>
    ///   영역을 접었는가. <c>True</c> 로 두면 영역을 감추고(<c>AreaVisible = False</c>) 줄만 남긴다.
    /// </summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed;
    /// <summary>판 ID 를 받아 줄에 올릴지 답한다. 비우면 기본 영역이 맞는 판을 모두 올린다.</summary>
    property ItemFilter: TFunc<string, Boolean> read FItemFilter write FItemFilter;
  published
    property Align;
    property Anchors;
    /// <summary>이 줄이 맡는 영역. 아래 영역이면 줄이 가로로 놓인다.</summary>
    property Area: TWorkbenchArea read FArea write SetArea default waLeft;
    property ShowHint default True;
    property Visible;
    /// <summary>판을 읽고 움직일 워크벤치.</summary>
    property Workbench: TWorkbench read FWorkbench write SetWorkbench;
    /// <summary>접힘이 바뀌었을 때(아이콘·명령·코드 어느 쪽이든).</summary>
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
