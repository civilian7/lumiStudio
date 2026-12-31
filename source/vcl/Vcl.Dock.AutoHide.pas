unit Vcl.Dock.AutoHide;

{
  SC docking component — auto-hide edge strip.

  An unpinned tool window leaves the dock layout and folds into a title tab on the thin strip of the edge (left, right,
  top, bottom) it was attached to. Clicking the tab pops the panel out from the edge, and pinning it again returns it
  to the dock (the manager handles the pop-out/return state machine). This unit only handles rendering and hit testing
  of strip tabs.

  [SC* base]
  Derived from TPanel — D2D rendering and theme tokens. The tab shape is drawn with the same TTabStyleRenderer as
  document tabs (TPageControl default tsLine). The whole strip is viewed in a "horizontal tab row" coordinate system
  and that row is rotated to fit the edge — -90 degrees for the left strip, +90 for the right, top and bottom strips
  as is (bottom strip is tbpBottom). On any edge the open side of the tab (content side) faces the side the panel
  unfolds to.

  Design: LumiReport/docs/design/25-sc-docking-component.md §2·§3
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Panel,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Dock.Types,
  Vcl.Color;
{$ENDREGION}

type
  TAutoHideStrip = class;

  /// <summary>Strip tab click notification.</summary>
  TAutoHideTabEvent = procedure(ASender: TAutoHideStrip; const APanelId: string) of object;

  /// <summary>
  ///   Strip drawing the title tabs of the tool windows folded on one edge.
  /// </summary>
  TAutoHideStrip = class(TPanel)
  private
    type
      TTab = record
        PanelId: string;
        Title: string;
        { the first tab of another group (hidden from another dock zone): a gap before it }
        GroupStart: Boolean;
        Rect: TRect;   // Strip local coordinates (filled by Paint)
      end;
  private
    FActiveTabId: string;
    FEdge: TDockArea;
    FHotIndex: Integer;
    FTabs: TList<TTab>;
    FOnTabClick: TAutoHideTabEvent;
    function  Scaled(AValue: Integer): Integer;
    procedure SetActiveTabId(const AValue: string);
    /// <summary>Whether it is a vertical edge (left/right).</summary>
    function  IsVertical: Boolean;
    /// <summary>Lays out the tab rectangles (shared by Paint and hit testing).</summary>
    procedure LayoutTabs;
    /// <summary>Length of the strip in the tab direction (px) — height on vertical edges, width on horizontal ones.</summary>
    function  StripLength: Integer;
    function  TabAt(AX, AY: Integer): Integer;
    /// <summary>Start position (px) of one tab in the "tab row coordinate system". The left strip has the row flipped.</summary>
    function  TabBarStart(const ATab: TTab): Integer;
    /// <summary>Length of one tab in the tab direction (px).</summary>
    function  TabLength(const ATab: TTab): Integer;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure DoTabClick(const APanelId: string); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Empties all tabs.</summary>
    procedure ClearTabs;
    /// <summary>Adds a tab.</summary>
    procedure AddTab(const APanelId, ATitle: string; AGroupStart: Boolean = False);
    /// <summary>Number of tabs.</summary>
    function  TabCount: Integer;
    /// <summary>Thickness (px) this strip needs — width on vertical edges, height on horizontal ones.</summary>
    function  Thickness: Integer;

    /// <summary>
    ///   Panel ID of the tab to draw as active — the currently popped-out panel. If empty, all tabs look inactive.
    ///   As with document tabs, only the active tab has a filled background and outline.
    /// </summary>
    property ActiveTabId: string read FActiveTabId write SetActiveTabId;
    /// <summary>Rectangle of one tab (strip coordinates, lays out right away) — for tests.</summary>
    function  TabBounds(AIndex: Integer): TRect;
    function  TabPanelId(AIndex: Integer): string;
    /// <summary>Edge this strip attaches to.</summary>
    property Edge: TDockArea read FEdge write FEdge;
    /// <summary>Tab click notification.</summary>
    property OnTabClick: TAutoHideTabEvent read FOnTabClick write FOnTabClick;
  end;

const
  /// <summary>Strip thickness (96 DPI logical) — outer margin of the tab shape (3) + rounded head + text height.</summary>
  AUTOHIDE_THICKNESS = 26;
  /// <summary>Left and right (top and bottom after rotation) margin of tab text (96 DPI logical).</summary>
  AUTOHIDE_TAB_PADDING = 10;
  /// <summary>Margin before the first tab (96 DPI logical). Enough that the first tab's shoulder curve is not cut at the strip end.</summary>
  AUTOHIDE_MARGIN = 12;
  { between the tabs of two groups }
  AUTOHIDE_GROUP_GAP = 10;
  /// <summary>Width (left/right) or height (top/bottom) when unfolding an auto-hide panel (96 DPI logical).</summary>
  DOCK_POPOUT_EXTENT = 260;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.D2D1,
  Vcl.TabStyleRenderer;
{$ENDREGION}

const
  // 문서 탭(TPageControl 기본)과 같은 모양 — 모양 수치도 렌더러 기본값을 그대로 쓴다.
  AUTOHIDE_TAB_STYLE = tsLine;

{$REGION 'TAutoHideStrip'}

constructor TAutoHideStrip.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTabs := TList<TTab>.Create;
  FHotIndex := -1;
  FEdge := daLeft;
  UseThemeColor := True;
end;

destructor TAutoHideStrip.Destroy;
begin
  FreeAndNil(FTabs);
  inherited;
end;

function TAutoHideStrip.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TAutoHideStrip.SetActiveTabId(const AValue: string);
begin
  if SameText(FActiveTabId, AValue) then
  begin
    Exit;
  end;

  FActiveTabId := AValue;
  Invalidate;
end;

function TAutoHideStrip.IsVertical: Boolean;
begin
  Result := FEdge in [daLeft, daRight];
end;

procedure TAutoHideStrip.ClearTabs;
begin
  FTabs.Clear;
  FHotIndex := -1;
  Invalidate;
end;

procedure TAutoHideStrip.AddTab(const APanelId, ATitle: string; AGroupStart: Boolean);
begin
  var LTab: TTab;
  LTab.PanelId := APanelId;
  LTab.Title := ATitle;
  LTab.GroupStart := AGroupStart;
  LTab.Rect := TRect.Empty;
  FTabs.Add(LTab);
  Invalidate;
end;

function TAutoHideStrip.TabBounds(AIndex: Integer): TRect;
begin
  LayoutTabs;
  Result := FTabs[AIndex].Rect;
end;

function TAutoHideStrip.TabPanelId(AIndex: Integer): string;
begin
  Result := FTabs[AIndex].PanelId;
end;

function TAutoHideStrip.TabCount: Integer;
begin
  Result := FTabs.Count;
end;

function TAutoHideStrip.Thickness: Integer;
begin
  Result := Scaled(AUTOHIDE_THICKNESS);
end;

function TAutoHideStrip.StripLength: Integer;
begin
  if IsVertical then
  begin
    Result := ClientHeight;
  end
  else
  begin
    Result := ClientWidth;
  end;
end;

function TAutoHideStrip.TabLength(const ATab: TTab): Integer;
begin
  if IsVertical then
  begin
    Result := ATab.Rect.Height;
  end
  else
  begin
    Result := ATab.Rect.Width;
  end;
end;

function TAutoHideStrip.TabBarStart(const ATab: TTab): Integer;
begin
  // 왼쪽 띠는 탭 줄을 −90도 돌려 얹으므로 줄의 시작(u=0)이 띠의 <b>아래</b> 끝이다.
  // 탭은 위에서부터 늘어서야 하므로 줄 위에서는 끝에서부터 거꾸로 놓인다.
  case FEdge of
    daLeft:
      begin
        Result := StripLength - ATab.Rect.Bottom;
      end;

    daRight:
      begin
        Result := ATab.Rect.Top;
      end;
  else
    begin
      Result := ATab.Rect.Left;
    end;
  end;
end;

procedure TAutoHideStrip.LayoutTabs;
begin
  { 문서 탭과 같이 탭을 붙여 늘어세운다 — 활성 탭의 어깨가 이웃 탭 위로 살짝 물린다(활성 탭만
    외곽선을 두르고 마지막에 그리므로 선이 엇갈리지 않는다). }
  var LGap := 0;
  var LPad := Scaled(AUTOHIDE_TAB_PADDING);
  var LPos := Scaled(AUTOHIDE_MARGIN);
  var LThick := Thickness;

  for var I := 0 to FTabs.Count - 1 do
  begin
    var LTab := FTabs[I];
    if LTab.GroupStart and (I > 0) then
      Inc(LPos, Scaled(AUTOHIDE_GROUP_GAP));
    // 글자를 탭과 함께 돌려 쓰므로 탭 길이는 가로로 잰 글자 폭 그대로다.
    var LLen := MeasureTextWidth(LTab.Title) + 2 * LPad;

    if IsVertical then
    begin
      LTab.Rect := TRect.Create(0, LPos, LThick, LPos + LLen);
    end
    else
    begin
      LTab.Rect := TRect.Create(LPos, 0, LPos + LLen, LThick);
    end;

    Inc(LPos, LLen + LGap);
    FTabs[I] := LTab;
  end;
end;

function TAutoHideStrip.TabAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  // 히트테스트는 Paint 를 기다리지 않는다 — 탭 사각형을 즉시 재계산한다(Paint 가 아직 안 돌아
  // FTabs[i].Rect 가 비어 있으면 클릭이 무시되던 버그 방지).
  LayoutTabs;
  var LPoint := TPoint.Create(AX, AY);
  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Rect.Contains(LPoint) then
    begin
      Exit(I);
    end;
  end;
end;

procedure TAutoHideStrip.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var LHot := TabAt(AX, AY);
  if FHotIndex <> LHot then
  begin
    FHotIndex := LHot;
    ChangeHotPart(LHot);   { 탭 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TAutoHideStrip.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  if FHotIndex <> -1 then
  begin
    FHotIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TAutoHideStrip.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LIndex := TabAt(AX, AY);
  if LIndex >= 0 then
  begin
    DoTabClick(FTabs[LIndex].PanelId);
  end;
end;

procedure TAutoHideStrip.DoTabClick(const APanelId: string);
begin
  if Assigned(FOnTabClick) then
  begin
    FOnTabClick(Self, APanelId);
  end;
end;

procedure TAutoHideStrip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 테마 토큰. 바탕은 문서 탭 줄과 같은 tab.bar 다. }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('tab.bar'), LBg);
  var LBorder: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LBorder);
  var LFg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LFg);
  ACanvas.Clear(LBg);

  LayoutTabs;

  // 아래 띠만 탭 줄이 내용 위에 놓인다 — 문서 탭의 tpBottom 과 같아 글자는 바로 선다.
  var LPosition := tbpTop;
  if FEdge = daBottom then
  begin
    LPosition := tbpBottom;
  end;

  var LShape := TTabStyleRenderer.DefaultParams(AUTOHIDE_TAB_STYLE, LPosition, CurrentPPI / 96);
  var LFlare := System.Math.Max(0, LShape.Px(LShape.ShoulderWidth) - LShape.Px(LShape.Inset));
  var LLen := StripLength;

  var LThick := ClientHeight;
  if IsVertical then
  begin
    LThick := ClientWidth;
  end;

  { 띠 전체를 가로 탭 줄(u: 줄 방향, v: 0=바깥 · LThick=내용 쪽)로 보고 에지에 맞게 돌려 얹는다.
    주의: 모양을 손으로 다시 그리지 않고 렌더러를 그대로 부르는 것이 요점이다 — 따로 그리면 문서 탭의
    어깨·반경·반 픽셀 보정이 바뀔 때 이 띠만 어긋난다. 90도 회전은 정수 좌표를 정수로 보내므로
    렌더러의 반 픽셀 보정도 그대로 산다. (D2D 행벡터: x' = u·_11 + v·_21 + _31, y' = u·_12 + v·_22 + _32) }
  var LM := TD2D1Matrix3x2F.Identity;
  case FEdge of
    daLeft:
      begin
        // −90도: 내용 쪽(v=LThick)이 오른쪽, 줄 시작(u=0)이 아래, 글자 머리가 바깥(왼쪽).
        LM._11 := 0;
        LM._12 := -1;
        LM._21 := 1;
        LM._22 := 0;
        LM._31 := 0;
        LM._32 := LLen;
      end;

    daRight:
      begin
        // +90도: 내용 쪽이 왼쪽, 줄 시작이 위, 글자 머리가 바깥(오른쪽).
        LM._11 := 0;
        LM._12 := 1;
        LM._21 := -1;
        LM._22 := 0;
        LM._31 := LThick;
        LM._32 := 0;
      end;
  end;

  ACanvas.PushTransform(LM);
  try
    { 주의: <b>문서 탭(워크스페이스)과 똑같이 그린다</b>: 활성 탭(지금 펼쳐진 판)만
      판 바탕으로 채우고 외곽선을 두르며, 나머지는 문서 탭의 비활성 모양이다. 탭 줄 가로선은 내용 쪽
      변에 긋고 활성 탭 자리(어깨 끝까지)만 끊는다 — 활성 탭이 내용으로 열려 보이게. }
    var LBaseV := LThick - 1;
    if LPosition = tbpBottom then
    begin
      LBaseV := 0;
    end;

    var LActive := -1;
    for var I := 0 to FTabs.Count - 1 do
    begin
      if SameText(FTabs[I].PanelId, FActiveTabId) then
      begin
        LActive := I;
      end;
    end;

    // 탭 줄 가로선 — 내용 쪽 변에 긋고, 탭 자리(어깨 끝까지)마다 끊어 탭이 내용으로 열려 보이게 한다.
    var LFrom := 0;
    for var LTab in FTabs do
    begin
      var LU := TabBarStart(LTab);
      var LCutFrom := LU - LFlare;
      if LCutFrom > LFrom then
      begin
        ACanvas.DrawHLine(LFrom, LCutFrom, LBaseV, LBorder);
      end;

      LFrom := System.Math.Max(LFrom, LU + TabLength(LTab) + LFlare);
    end;

    if LFrom < LLen then
    begin
      ACanvas.DrawHLine(LFrom, LLen, LBaseV, LBorder);
    end;

    { 주의: <b>평상시에도 탭 모양(외곽선)을 그리고, 강조는 색으로만 한다</b>.
      평상시 = 비활성 색(tab.inactive), 마우스를 올렸거나 펼친 탭 = 활성 탭 색(판 바탕). 강조된 탭을
      마지막에 그려 그 어깨가 이웃 위로 물리게 한다(문서 탭의 활성 탭과 같다). }
    for var LPass := 0 to 1 do
    begin
      for var I := 0 to FTabs.Count - 1 do
      begin
        var LIsActive := I = LActive;
        var LIsHover := I = FHotIndex;
        var LLit := LIsActive or LIsHover;
        if LLit <> (LPass = 1) then
        begin
          Continue;
        end;

        var LTab := FTabs[I];
        var LU := TabBarStart(LTab);
        var LTabRect := TRect.Create(LU, 0, LU + TabLength(LTab), LThick);

        var LOverlay := HotPartStyle('tab', I, LIsActive);
        if LOverlay.Bg = clNone then
        begin
          if LLit then
          begin
            LOverlay.Bg := Theme('bg');
          end
          else
          begin
            LOverlay.Bg := Theme('tab.inactive');
          end;
        end;

        // 모양은 늘 「활성 탭」 모양(채움 + 내용 쪽만 열린 외곽선)이다 — 문서 탭의 비활성 모양은 글자뿐이라
        // 띠에 쓰면 탭이 보이지 않는다.
        TTabStyleRenderer.PaintBackground(ACanvas, LTabRect, AUTOHIDE_TAB_STYLE, True, False,
          LShape, LOverlay);

        var LTextColor: TColor;
        if LLit then
        begin
          ResolveStyleColor(LOverlay.Fg, LFg, LTextColor);
        end
        else
        begin
          ResolveStyleColor(LOverlay.Fg, Theme('text.secondary'), LTextColor);
        end;

        // 글자는 모양이 보이는 쪽에 가운데 — 문서 탭이 바깥 쪽 4px 를 비우는 것과 같다.
        var LTextRect := LTabRect;
        if LPosition = tbpBottom then
        begin
          Dec(LTextRect.Bottom, LShape.Px(4));
        end
        else
        begin
          Inc(LTextRect.Top, LShape.Px(4));
        end;

        ACanvas.DrawTextRect(LTextRect, LTab.Title, taCenter, LTextColor);
      end;
    end;
  finally
    ACanvas.PopTransform;
  end;
end;

{$ENDREGION}

end.
