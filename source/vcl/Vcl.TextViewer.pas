/// <summary>
///   Lightweight read-only text viewer. Shows even large text quickly with D2D virtual rendering.
///   No caret, built-in scroll bar, supports selection and copy.
/// </summary>
unit Vcl.TextViewer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,

  Vcl.WinControls,
  Vcl.Clipbrd,

  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ScrollController,
  Vcl.Themes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Lightweight read-only text viewer
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTextViewer = class(TCustomControl, IAccessibleControl, IEditTarget)
  private
    FCharWidth: Integer;
    FLeftOffset: Integer;
    FLineHeight: Integer;
    FLines: TStringList;
    FScroll: TScrollController;
    FSelEnd: TPoint;
    FSelStart: TPoint;
    FSelecting: Boolean;
    FShowFocusRing: Boolean;
    FShowLineNumbers: Boolean;
    FVisibleCount: Integer;
    FWordWrap: Boolean;

    procedure CalcMetrics;
    function ColAtX(ALine, AX: Integer): Integer;
    /// <summary>Sets the number of visible lines and the scroll range from the measured line height and character
/// width.</summary>
    procedure FinishMetrics;
    function GetLineCount: Integer;
    function GetText: string;
    function GetTopIndex: Integer;
    function HitTest(AX, AY: Integer): TPoint;
    function IndexAtY(AY: Integer): Integer;
    function LineNumberWidth: Integer;
    /// <summary>Measures the line height and character width with the given canvas — does not open or close a
/// frame.</summary>
    procedure MeasureWith(ACanvas: TD2DCanvas);
    /// <summary>X where the body text starts (line number width + padding − horizontal scroll).</summary>
    /// <remarks>
    ///   Warning: drawing and column hit testing must see the same value — computed separately, the clicked column
    ///   is off by one cell when scrolled horizontally.
    /// </remarks>
    /// <returns>Body start X (pixels).</returns>
    function  TextOriginX: Integer;
    procedure SetShowFocusRing(AValue: Boolean);
    procedure SetShowLineNumbers(AValue: Boolean);
    procedure SetText(const AValue: string);
    procedure SetLines(AValue: TStringList);
    procedure LinesChanged(ASender: TObject);
    function  IsFontStored: Boolean;
    procedure SetTopIndex(AValue: Integer);
    procedure SetWordWrap(AValue: Boolean);
    procedure SyncViewport;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    /// <summary>Whether to write <see cref="Lines"/> to the <c>.dfm</c>. By default when there are lines.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsLinesStored: Boolean; virtual;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Measures the dimensions again when the font changes and the character size differs.</summary>
    /// <remarks>
    ///   Warning: <c>CalcMetrics</c> measures and keeps the line height, character width and number of visible lines.
    ///   The ancestor's default implementation only repaints, so without this hook the line height stays old after a
    ///   font change, and lines dig into each other or blank lines remain.
    ///   Warning: <c>CalcMetrics</c> falls back to GDI when there is no canvas, so it is safe during creation.
    /// </remarks>
    procedure MetricsChanged; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintLine(AD2D: TObject; const ALine: string; AX, AY: Integer; ADefaultColor: TColor); virtual;
    procedure Resize; override;
    procedure ThemeChanged; override;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl — read-only text viewer (Value=Text).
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

    /// <summary>Copies the selection to the clipboard. Does nothing without a selection.</summary>
    procedure CopySelection;
    // IEditTarget — read-only, so only copy and select all return true.
    /// <summary>Always false — the viewer is read-only.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is a selection.</summary>
    function  CanCopy: Boolean;
    /// <summary>Always false — the viewer is read-only.</summary>
    function  CanPaste: Boolean;
    /// <summary>Always false — the viewer is read-only.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is at least one line.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditCut;
    /// <summary>Calls <see cref="CopySelection"/>.</summary>
    procedure EditCopy;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditPaste;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditDelete;
    /// <summary>Calls <c>SelectAll</c>.</summary>
    procedure EditSelectAll;

    /// <summary>Selects the whole content.</summary>
    procedure SelectAll;

    /// <summary>Number of lines held now.</summary>
    property LineCount: Integer read GetLineCount;
    /// <summary>Index (from 0) of the line at the top of the screen. Assigning scrolls to that line.</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;
  published
    property Align;
    property Anchors;
    /// <summary>
    ///   Direct access to the line list. What you put here appears on screen as is.
    /// </summary>
    /// <remarks>
    ///   Warning: when filling in bulk, wrap it in <c>BeginUpdate</c>/<c>EndUpdate</c> — repainting on every added
    ///   line is noticeably slow.
    ///   <para>Lines entered at design time are saved with the form.</para>
    /// </remarks>
    property Lines: TStringList read FLines write SetLines stored IsLinesStored;
    /// <summary>Reads and writes the whole content as one string. Writing replaces the existing content.</summary>
    /// <remarks>
    ///   Warning: only <see cref="Lines"/> is stored in the <c>.dfm</c> — writing both would load the same text
    ///   twice.
    /// </remarks>
    property Text: string read GetText write SetText stored False;
    /// <summary>
    ///   Font. The constructor sets a fixed-width font (the language's <c>system.font.mono</c>, 10pt), and if
    ///   unchanged it is not written to the <c>.dfm</c>.
    /// </summary>
    /// <remarks>Warning: the color is decided by the theme, so it is excluded from the storage check.</remarks>
    property Font stored IsFontStored;
    /// <summary>Whether to draw an accent line (focus ring) at the edge when focused. Default True.</summary>
    /// <remarks>
    ///   Warning: where to turn it off: side viewers that are only looked at — places like a preview in a dialog
    ///   that you do not Tab into, only click to select text. A blue line there makes it look like "this is an input
    ///   box". The container draws the border.
    /// </remarks>
    property ShowFocusRing: Boolean read FShowFocusRing write SetShowFocusRing default True;
    /// <summary>Whether to show line numbers in the left margin.</summary>
    property ShowLineNumbers: Boolean read FShowLineNumbers write SetShowLineNumbers default False;
    property TabStop default True;
    property Visible;
    /// <summary>Whether to wrap long lines to the width. If off, a horizontal scroll bar appears.</summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
  end;


implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Style;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  TEXT_PAD_96 = 6;

{$REGION 'TTextViewer'}

constructor TTextViewer.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 소유 객체를 <b>가장 먼저</b> 만든다. 아래 <c>Font.Name := …</c> 이 CM_FONTCHANGED 를
    쏘고, 그것이 <c>TCustomControl.FontApplied</c> → <c>MetricsChanged</c> →
    <c>CalcMetrics</c> 로 이어져 <b>생성자가 끝나기 전에</b> FScroll·FLines 를 만진다.
    순서가 뒤집히면 nil 인 FScroll 의 필드를 써서 EAccessViolation 이 난다. 게다가 CalcMetrics 가
    <c>BeginD2DPaint</c> 로 <b>핸들을 만들어</b> WM_SIZE→Resize→CalcMetrics 로 한 번 더
    재진입하므로, <c>SyncViewport</c> 의 <c>HandleAllocated</c> 가드도 그때는 True 라 막지 못한다. }
  FLines := TStringList.Create;
  FLines.OnChange := LinesChanged;
  FScroll := TScrollController.Create(Self);
  FShowFocusRing := True;

  TabStop := True;
  Width := 400;
  Height := 200;
  Font.Name := SLang('system.font.mono');
  Font.Size := 10;
  FSelStart := Point(-1, -1);
  FSelEnd := Point(-1, -1);
  GiveColor(Theme('bg'));
  Font.Color := Theme('text');
end;

destructor TTextViewer.Destroy;
begin
  FreeAndNil(FScroll);
  FLines.Free;

  inherited;
end;

procedure TTextViewer.SyncViewport;
begin
  { 핸들 없으면 ClientWidth/Height 가 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    뷰포트는 Paint 에서 재동기되므로 핸들 있을 때만 동기화한다. }
  if HandleAllocated then
  begin
    FScroll.SetViewportSize(ClientWidth, ClientHeight);
  end;
end;

procedure TTextViewer.MetricsChanged;
begin
  // 주의: 줄 높이·글자 폭이 글꼴에서 나오므로 다시 재지 않으면 옛 값으로 그린다.
  CalcMetrics;

  inherited;
end;

procedure TTextViewer.CalcMetrics;
begin
  { 주의: <c>MetricsChanged</c> 는 조상 생성자가 글꼴을 건드리기만 해도 불린다 — 그 시점엔
    이 클래스의 필드가 아직 없다. 위의 생성 순서 수정으로 흔한 경로는 막았지만, 훅이
    <b>내 생성자보다 앞</b>에서 불리는 경로는 순서로 막을 수 없으므로 여기서 물러난다.
    아직 잴 것이 없을 뿐이라 건너뛰어도 잃는 것이 없다 — 값은 첫 Paint 에서 다시 잡힌다. }
  if not (Assigned(FScroll) and Assigned(FLines)) then
  begin
    Exit;
  end;

  if BeginD2DPaint then
  begin
    try
      MeasureWith(D2D);
    finally
      D2D.EndDraw;
    end;
  end
  else
  begin
    { 주의: <c>Canvas.TextHeight</c> 를 쓰지 않는다. <c>TControlCanvas</c> 는 DC 를 얻으려고
      <c>Handle</c> 을 읽어 <b>창을 만들고</b>, Parent 가 없으면 거기서
      "Control has no parent window" 로 죽는다 — 이 else 가지는 <b>바로 그 상황</b>
      (창이 아직 없다)에서 타는 길이라 GDI 로 재는 것이 특히 위험했다.
      둘 다 D2D 로 재면 창 없이도 안전하고, 그리기와 같은 준비를 거치므로 값도 일치한다. }
    FLineHeight := MeasureTextHeight('Wg') + Sc(2);
    FCharWidth := MeasureTextWidth('M');
  end;

  FinishMetrics;
end;

procedure TTextViewer.MeasureWith(ACanvas: TD2DCanvas);
begin
  ACanvas.SetFont(Font.Name, Font.Size, False);
  FLineHeight := ACanvas.TextHeight('Wg') + Sc(2);
  FCharWidth := ACanvas.TextWidth('M');
end;

procedure TTextViewer.FinishMetrics;
begin
  if FLineHeight < 1 then
  begin
    FLineHeight := Sc(16);
  end;

  if FCharWidth < 1 then
  begin
    FCharWidth := Sc(8);
  end;

  { 주의: <c>ClientHeight</c> 도 창을 만든다(GetClientRect→Handle). 창이 없으면 보이는 줄
    수를 셀 이유도 없으므로 1로 두고, 창이 생길 때 오는 Resize 가 제 값으로 채운다. }
  if HandleAllocated then
  begin
    FVisibleCount := Max(1, ClientHeight div FLineHeight);
  end
  else
  begin
    FVisibleCount := 1;
  end;

  SyncViewport;
  FScroll.SetContentSize(0, FLines.Count * FLineHeight);
end;

function TTextViewer.TextOriginX: Integer;
begin
  Result := LineNumberWidth + Sc(TEXT_PAD_96) - FLeftOffset;
end;

function TTextViewer.ColAtX(ALine, AX: Integer): Integer;
begin
  if (ALine < 0) or (ALine >= FLines.Count) then
    Exit(0);

  var LTextX := TextOriginX;
  var LRelX := AX - LTextX;

  if LRelX <= 0 then
    Exit(0);

  { D2D로 정확한 문자 위치 측정 }
  var LLine := FLines[ALine];
  if LLine = '' then
    Exit(0);

  { DirectWrite 히트테스트로 한 번에 구한다 — 문자마다 TextWidth 를 돌면 O(n) 레이아웃이 생긴다.
    측정·히트테스트는 레이아웃만 쓰므로 렌더타깃을 열지 않고 InitD2D 로 캔버스만 확보한다
    (드래그 선택 중 마우스 이동마다 페인트 사이클을 열지 않는다). }
  InitD2D;

  if D2D <> nil then
  begin
    D2D.SetFont(Font.Name, Font.Size, False);

    var LTrailing: Boolean;
    var LPos := D2D.HitTestPoint(LLine, NOWRAP_WIDTH, LRelX, 0, LTrailing);

    { 반환값은 0-based 삽입 위치이고 trailing 보정이 이미 되어 있다(다시 더하면 안 됨).
      ColAtX 의 반환 규약(0..Length)과 동일하다. }
    if LPos >= 0 then
    begin
      Exit(EnsureRange(LPos, 0, Length(LLine)));
    end;
  end;

  Result := Min(LRelX div FCharWidth, Length(LLine));
end;

function TTextViewer.HitTest(AX, AY: Integer): TPoint;
begin
  var LLine := IndexAtY(AY);
  var LCol := ColAtX(LLine, AX);
  Result := Point(LCol, LLine);
end;

function TTextViewer.GetLineCount: Integer;
begin
  Result := FLines.Count;
end;

function TTextViewer.GetText: string;
begin
  Result := FLines.Text;
end;

function TTextViewer.GetTopIndex: Integer;
begin
  if FLineHeight > 0 then
  begin
    Result := FScroll.OffsetY div FLineHeight;
  end
  else
  begin
    Result := 0;
  end;
end;

function TTextViewer.IndexAtY(AY: Integer): Integer;
begin
  { AY 는 컨트롤 클라이언트 좌표 (픽셀). OffsetY mod FLineHeight 만큼 첫 줄이 위로 밀려 있다 }
  var LPixelY := FScroll.OffsetY + AY;
  if FLineHeight > 0 then
  begin
    Result := LPixelY div FLineHeight;
  end
  else
  begin
    Result := 0;
  end;

  if Result >= FLines.Count then
  begin
    Result := FLines.Count - 1;
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TTextViewer.LineNumberWidth: Integer;
begin
  if FShowLineNumbers then
    // 글자는 배율만큼 커지므로 칸도 같이 키운다 — 고정 8·12 는 고배율에서 번호가 본문을 덮었다.
    Result := Length(IntToStr(FLines.Count)) * Sc(8) + Sc(12)
  else
    Result := 0;
end;

procedure TTextViewer.SetShowFocusRing(AValue: Boolean);
begin
  if FShowFocusRing = AValue then
  begin
    Exit;
  end;

  FShowFocusRing := AValue;
  Invalidate;
end;

procedure TTextViewer.SetShowLineNumbers(AValue: Boolean);
begin
  if FShowLineNumbers = AValue then
    Exit;

  FShowLineNumbers := AValue;
  Invalidate;
end;

function TTextViewer.IsLinesStored: Boolean;
begin
  Result := FLines.Count > 0;
end;

function TTextViewer.IsFontStored: Boolean;
begin
  Result := not (SameText(Font.Name, SLang('system.font.mono')) and (Font.Size = 10) and (Font.Style = [])
    and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

procedure TTextViewer.LinesChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TTextViewer.SetLines(AValue: TStringList);
begin
  { Assign 이 OnChange 로 다시 그리기를 부른다. 위치·선택은 SetText 와 같게 처음으로 돌린다. }
  FLines.Assign(AValue);
  FScroll.OffsetY := 0;
  FLeftOffset := 0;
  FSelStart := Point(-1, -1);
  FSelEnd := Point(-1, -1);
end;

procedure TTextViewer.SetText(const AValue: string);
begin
  FLines.Text := AValue;
  FScroll.OffsetY := 0;
  FLeftOffset := 0;
  FSelStart := Point(-1, -1);
  FSelEnd := Point(-1, -1);
  Invalidate;
end;

procedure TTextViewer.SetTopIndex(AValue: Integer);
begin
  FScroll.OffsetY := AValue * FLineHeight;
end;

procedure TTextViewer.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then
    Exit;

  FWordWrap := AValue;
  Invalidate;
end;

function TTextViewer.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  SyncViewport;
  Result := FScroll.MouseWheel(AShift, AWheelDelta);
end;

procedure TTextViewer.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  case AKey of
  VK_UP:
    begin
      SetTopIndex(GetTopIndex - 1);
    end;
  VK_DOWN:
    begin
      SetTopIndex(GetTopIndex + 1);
    end;
  VK_PRIOR:
    begin
      SetTopIndex(GetTopIndex - FVisibleCount);
    end;
  VK_NEXT:
    begin
      SetTopIndex(GetTopIndex + FVisibleCount);
    end;
  VK_HOME:
    begin
      if ssCtrl in AShift then
      begin
        SetTopIndex(0);
      end;
    end;
  VK_END:
    begin
      if ssCtrl in AShift then
      begin
        SetTopIndex(FLines.Count);
      end;
    end;
  Ord('A'):
    begin
      if ssCtrl in AShift then
      begin
        SelectAll;
      end;
    end;
  Ord('C'):
    begin
      if ssCtrl in AShift then
      begin
        CopySelection;
      end;
    end;
  end;
end;

procedure TTextViewer.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not Focused then
    SetFocus;

  SyncViewport;
  if FScroll.MouseDown(AButton, AShift, AX, AY) then
  begin
    Exit;
  end;

  { 텍스트 선택 시작 }
  FSelStart := HitTest(AX, AY);
  FSelEnd := FSelStart;
  FSelecting := True;
  Invalidate;
end;

procedure TTextViewer.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SyncViewport;
  if FScroll.MouseMove(AShift, AX, AY) then
  begin
    Exit;
  end;

  if FSelecting then
  begin
    FSelEnd := HitTest(AX, AY);
    Invalidate;
  end;
end;

procedure TTextViewer.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  SyncViewport;
  FScroll.MouseUp(AButton, AShift, AX, AY);
  FSelecting := False;
end;

procedure TTextViewer.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  FScroll.MouseEnter;
end;

procedure TTextViewer.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FScroll.MouseLeave;
end;

procedure TTextViewer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b>여기서 <c>CalcMetrics</c> 를 부르지 않는다</b>. 그것은 스스로
    <c>BeginD2DPaint</c>…<c>EndDraw</c> 를 하므로, 베이스가 이미 연 프레임 안에서 부르면
    <b>그 프레임을 닫아 버려</b> 아래의 배경·글자가 한 줄도 나오지 않는다. 열린 캔버스로 재기만 한다. }
  if Assigned(FScroll) and Assigned(FLines) then
  begin
    MeasureWith(ACanvas);
    FinishMetrics;
  end;

  { 콘텐츠 배경 box — 미지정 시 기존 Color = 회귀 0. ResolvedStyle 은 라인 루프
    밖에서 1회만 호출(핫패스). 라인/선택 렌더는 기존 색 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(PlainColor);
  end;

  D2D.SetFont(Font.Name, Font.Size, False);

  var LLnW := LineNumberWidth;
  var LTextX := TextOriginX;

  { 픽셀 기반 시작 라인과 첫 줄 Y 오프셋 계산 }
  var LStartLine := FScroll.OffsetY div FLineHeight;
  var LFirstLineYOffset := -(FScroll.OffsetY mod FLineHeight);

  { 포커스가 없을 때 선택 강조를 죽이는 알파(Windows 표준). 주의: 그대로 진하면 키보드가 지금
    어디로 가는지 알 수 없다. 지우지는 않는다 — 어디를 골랐는지는 여전히 읽혀야 한다. }
  var LSelAlpha: Single := 0.4;
  if not Focused then
  begin
    LSelAlpha := 0.18;
  end;

  { 선택 정규화 (Start < End 보장) }
  var LSel1 := FSelStart;
  var LSel2 := FSelEnd;
  if (LSel1.Y > LSel2.Y) or ((LSel1.Y = LSel2.Y) and (LSel1.X > LSel2.X)) then
  begin
    var LTmp := LSel1;
    LSel1 := LSel2;
    LSel2 := LTmp;
  end;

  { 행 렌더링 }
  for var I := 0 to FVisibleCount do
  begin
    var LIdx := LStartLine + I;
    if LIdx >= FLines.Count then
    begin
      Break;
    end;

    var LY := LFirstLineYOffset + I * FLineHeight;
    var LLine := FLines[LIdx];

    { 선택 배경 — 문자 단위 }
    if (LSel1.Y >= 0) and (LIdx >= LSel1.Y) and (LIdx <= LSel2.Y) then
    begin
      var LSelColStart := 0;
      var LSelColEnd := Length(LLine);

      if LIdx = LSel1.Y then
      begin
        LSelColStart := LSel1.X;
      end;

      if LIdx = LSel2.Y then
      begin
        LSelColEnd := LSel2.X;
      end;

      if LSelColEnd > LSelColStart then
      begin
        { 주의: 히트테스트로 고른 열을 잘라 재는 폭으로 되돌리면 둘이 어긋난다 —
          같은 레이아웃에 묻는다(커닝·이모지 경계). }
        var LX1 := LTextX + Round(D2D.TextPrefixWidth(LLine, LSelColStart));
        var LX2 := LTextX + Round(D2D.TextPrefixWidth(LLine, LSelColEnd));
        D2D.FillRect(Rect(LX1, LY, LX2, LY + FLineHeight), Theme('accent'), LSelAlpha);
      end
      else
      if (LIdx > LSel1.Y) and (LIdx < LSel2.Y) then
        { 중간 행 전체 선택 }
        D2D.FillRect(Rect(LLnW, LY, ClientWidth, LY + FLineHeight), Theme('accent'), LSelAlpha);
    end;

    { 줄 번호 }
    if FShowLineNumbers then
      D2D.DrawText(IntToStr(LIdx + 1), Sc(4), LY + 1, Theme('text.secondary'));

    { 텍스트 }
    PaintLine(D2D, LLine, LTextX, LY + 1, Font.Color);
  end;

  { 포커스 링 — 항목 커서를 그릴 자리가 없는 문서형 뷰어라 <b>테두리</b>로 알린다.
    주의: 없으면 탭으로 들어와도 화면이 전혀 달라지지 않아 키가 어디로 가는지 알 수 없다. }
  if Focused and FShowFocusRing then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;

  { 오버레이 스크롤바 (컨트롤러가 호버+오버플로 조건 처리) }
  SyncViewport;
  FScroll.Paint(D2D);
end;

procedure TTextViewer.PaintLine(AD2D: TObject; const ALine: string; AX, AY: Integer; ADefaultColor: TColor);
begin
  TD2DCanvas(AD2D).DrawText(ALine, AX, AY, ADefaultColor);
end;

procedure TTextViewer.Resize;
begin
  inherited;

  CalcMetrics;
  Invalidate;
end;

procedure TTextViewer.ThemeChanged;
begin
  GiveColor(Theme('bg'));
  Font.Color := Theme('text');

  inherited;
end;

procedure TTextViewer.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TTextViewer.CopySelection;
begin
  if (FSelStart.Y < 0) or (FSelEnd.Y < 0) then
    Exit;

  { 정규화 }
  var LSel1 := FSelStart;
  var LSel2 := FSelEnd;
  if (LSel1.Y > LSel2.Y) or ((LSel1.Y = LSel2.Y) and (LSel1.X > LSel2.X)) then
  begin
    var LTmp := LSel1;
    LSel1 := LSel2;
    LSel2 := LTmp;
  end;

  var LSB := TStringBuilder.Create;
  try
    for var I := LSel1.Y to LSel2.Y do
    begin
      if I >= FLines.Count then
        Break;

      var LLine := FLines[I];
      var LColStart := 0;
      var LColEnd := Length(LLine);

      if I = LSel1.Y then
        LColStart := LSel1.X;

      if I = LSel2.Y then
        LColEnd := LSel2.X;

      if I > LSel1.Y then
        LSB.AppendLine;

      LSB.Append(Copy(LLine, LColStart + 1, LColEnd - LColStart));
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TTextViewer.SelectAll;
begin
  if FLines.Count = 0 then
    Exit;

  FSelStart := Point(0, 0);
  // 마지막 줄 끝(열=줄 길이)까지 선택해야 마지막 줄 본문이 선택/복사에 포함된다.
  FSelEnd := Point(Length(FLines[FLines.Count - 1]), FLines.Count - 1);
  Invalidate;
end;

function TTextViewer.UIARole: TUIARole;
begin
  Result := urText;
end;

function TTextViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTextViewer.UIAValue: string;
begin
  Result := GetText;
end;

function TTextViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TTextViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTextViewer.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TTextViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTextViewer.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TTextViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTextViewer.UIASetValue(const AValue: string);
begin
  // 읽기 전용 뷰어 — Value 설정 무시(no-op).
end;

function TTextViewer.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TTextViewer.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TTextViewer.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TTextViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TTextViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TTextViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TTextViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TTextViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TTextViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TTextViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TTextViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TTextViewer (IEditTarget)'}
function TTextViewer.CanCut: Boolean;
begin
  { 읽기 전용 — 잘라낼 수 없다. }
  Result := False;
end;

function TTextViewer.CanCopy: Boolean;
begin
  Result := (FSelStart.Y >= 0) and (FSelEnd.Y >= 0);
end;

function TTextViewer.CanPaste: Boolean;
begin
  Result := False;
end;

function TTextViewer.CanDelete: Boolean;
begin
  Result := False;
end;

function TTextViewer.CanSelectAll: Boolean;
begin
  Result := FLines.Count > 0;
end;

procedure TTextViewer.EditCut;
begin
  { 읽기 전용 — 아무 일도 하지 않는다(CanCut 이 이미 False 다). }
end;

procedure TTextViewer.EditCopy;
begin
  CopySelection;
end;

procedure TTextViewer.EditPaste;
begin
  { 읽기 전용. }
end;

procedure TTextViewer.EditDelete;
begin
  { 읽기 전용. }
end;

procedure TTextViewer.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

end.
