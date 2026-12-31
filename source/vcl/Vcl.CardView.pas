/// <summary>
///   Card view: shows one record as one card and flows the cards into a grid.
/// </summary>
/// <remarks>
///   It is for data that would be long horizontally as a table (rows and columns) because of many columns: inside a
///   card, name: value pairs are stacked vertically (corresponds to the DevExpress Card View).
///   <para>Warning: why it is a separate control and not built on <see cref="TGrid"/>: the grid's layout, merging,
///   fixed columns and editors all rest on the premise "one row is one line". A card breaks that premise, so making
///   one control serve both layouts would put the grid side at risk.</para>
///   <para>Warning: data is received through events (virtual): objects are not made per card.</para>
/// </remarks>
unit Vcl.CardView;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Canvas,        { TCanvasBase: canvas of IPrintable.PrintPage }
  Vcl.Direct2D,
  Vcl.Printers,         { IPrintable: printing contract }
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Color;   { IAccessibleControl: accessibility contract }
{$ENDREGION}

type
  /// <summary>Event that fills the value of one card.</summary>
  /// <param name="ASender">Card view.</param>
  /// <param name="ACardIndex">Card number to fill (0 based).</param>
  /// <param name="AFieldIndex">Line number of <see cref="TCardView.Fields"/>.</param>
  /// <param name="AValue">Value to show on that line.</param>
  TCardGetValueEvent = procedure(ASender: TObject; ACardIndex, AFieldIndex: Integer;
    var AValue: string) of object;

  /// <summary>Card related event.</summary>
  TCardEvent = procedure(ASender: TObject; ACardIndex: Integer) of object;

  /// <summary>Anonymous method with the same arguments as <see cref="TCardGetValueEvent"/>: wrap it with
/// <see cref="MapEvent"/> and attach it to <c>OnGetValue</c>.</summary>
  /// <remarks>
  ///   In virtual mode the app must attach this callback in code: there is no need to make a method on the form.
  /// </remarks>
  TCardGetValueProc = reference to procedure(ASender: TObject; ACardIndex, AFieldIndex: Integer;
    var AValue: string);

  /// <summary>Card view control.</summary>
  /// <remarks>
  ///   Warning: accessibility: one card is one list item (<c>urList</c> + <c>urListItem</c>).
  ///   The name a screen reader reads is the title line, or "name: value" of the first line if none: it must be the
  ///   same text as what looks large on screen so that "the third card" can be pointed to by voice.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TCardView = class(TScrollControl, IPrintable, IAccessibleControl)
  private
    FCardCount: Integer;
    FCardHeight: Integer;
    FCardWidth: Integer;
    FFields: TStringList;
    FGap: Integer;
    FPrintCols: Integer;      // Values measured by PreparePrint: PrintPage uses them as they are
    FPrintRows: Integer;
    FSelectedIndex: Integer;
    FTitleField: Integer;

    FOnCardClick: TCardEvent;
    FOnSelectionChanged: TNotifyEvent;
    FOnGetValue: TCardGetValueEvent;
    procedure FieldsChanged(ASender: TObject);
    procedure SetCardCount(AValue: Integer);
    procedure SetCardHeight(AValue: Integer);
    procedure SetCardWidth(AValue: Integer);
    procedure SetFields(AValue: TStringList);
    procedure SetGap(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTitleField(AValue: Integer);
  protected
    /// <summary>Number of cards per row (at least 1).</summary>
    function  CardsPerRow: Integer;
    /// <summary>Rectangle the card occupies (client coordinates).</summary>
    function  CardRect(AIndex: Integer): TRect;
    /// <summary>Card number at that position (-1 if none).</summary>
    function  CardAt(AX, AY: Integer): Integer;
    /// <summary>Asks the event for one value.</summary>
    function  ValueOf(ACardIndex, AFieldIndex: Integer): string;
    /// <summary>Name used when a screen reader or tooltip points at a card (title line, or the first line if none).
/// </summary>
    function  CardCaption(AIndex: Integer): string;
    /// <summary>Sets the content size again to fit the number and size of cards.</summary>
    procedure UpdateContentSize;

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Arrows move between cards and Enter/Space selects.</summary>
    /// <remarks>
    ///   Warning: if <c>TabStop</c> is on, keys must be handled: otherwise tabbing in only takes focus and arrows do
    ///   nothing, so the only thing to do after entering is to leave. A control that declares it takes focus must
    ///   respond to keys.
    ///   <para>Being a grid layout, ←/→ move one and ↑/↓ move <see cref="CardsPerRow"/>: the same rule as the
    ///   positions seen.</para>
    /// </remarks>
    /// <param name="AKey">Virtual key code pressed. Set to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Measures the content size when the handle is created: the calculation deferred without a handle is
/// done here.</summary>
    procedure CreateWnd; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { IPrintable: fits the cards into a grid matched to the paper width. }
    /// <summary>
    ///   Calculates the print layout for the given page and returns the total number of pages (<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">Page information.</param>
    /// <returns>Total number of pages. 0 if there are no cards or not even one fits.</returns>
    /// <remarks>Warning: how many fit in a row is counted again by the paper width: carrying over the screen's
    ///   wrapping would run off the paper.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page onto the canvas with the calculated layout (<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">Canvas to draw on.</param>
    /// <param name="APage">Page information to draw.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    { IAccessibleControl: card list (Selection FragmentRoot + card fragments). }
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
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    /// <summary>Number of cards to show. Values are supplied by <see cref="OnGetValue"/>.</summary>
    property CardCount: Integer read FCardCount write SetCardCount default 0;
    /// <summary>Card height (96 DPI logical value). The default is 120.</summary>
    property CardHeight: Integer read FCardHeight write SetCardHeight default 120;
    /// <summary>Card width (96 DPI logical value). The default is 200.</summary>
    property CardWidth: Integer read FCardWidth write SetCardWidth default 200;
    /// <summary>
    ///   Line names to stack vertically in a card. One per line.
    /// </summary>
    /// <remarks>Values are answered by <see cref="OnGetValue"/> with the line number.</remarks>
    property Fields: TStringList read FFields write SetFields;
    /// <summary>Gap between cards (96 DPI logical value). The default is 8.</summary>
    property Gap: Integer read FGap write SetGap default 8;
    /// <summary>Selected card number (-1 = none).</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;
    /// <summary>
    ///   Line number used as the card title. That line appears large without its name and is left out of the other
    ///   lines. With <c>-1</c> (default) there is no title and all lines are shown with names.
    /// </summary>
    property TitleField: Integer read FTitleField write SetTitleField default -1;

    /// <summary>Occurs when a card is pressed.</summary>
    property OnCardClick: TCardEvent read FOnCardClick write FOnCardClick;
    /// <summary>Occurs when the user changed the selected card by keyboard or mouse (not on assigning SelectedIndex in
/// code).</summary>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    /// <summary>Supplies the value to show on one line of a card.</summary>
    property OnGetValue: TCardGetValueEvent read FOnGetValue write FOnGetValue;

    property Align;
    property Anchors;
    property Color;
    property Font;
    property Height;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property Width;
  end;

/// <summary>Turns a lambda into a <see cref="TCardGetValueEvent"/> (<c>OnGetValue</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda, usually the card view itself. The lambda is
///   released when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TCardGetValueProc): TCardGetValueEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Controls,
  Vcl.Style,
  Vcl.Themes,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TCardGetValueEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TCardGetValueAdapter = class(TComponent)
  public
    Proc: TCardGetValueProc;
    procedure Invoke(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
  end;

procedure TCardGetValueAdapter.Invoke(ASender: TObject; ACardIndex, AFieldIndex: Integer; var AValue: string);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, ACardIndex, AFieldIndex, AValue);
end;

function MapEvent(AOwner: TComponent; const AProc: TCardGetValueProc): TCardGetValueEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TCardGetValueAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

constructor TCardView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FFields := TStringList.Create;
  FFields.OnChange := FieldsChanged;

  FCardWidth := 200;
  FCardHeight := 120;
  FGap := 8;
  FSelectedIndex := -1;
  FTitleField := -1;

  ScrollBarVisible := sbvVertical;
  TabStop := True;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 420;
  Height := 300;
end;

destructor TCardView.Destroy;
begin
  inherited;

  { 주의: inherited 이후 — 소멸 중 Paint 경로가 목록을 만질 수 있다(KI-1 패턴). }
  FreeAndNil(FFields);
end;

function TCardView.CardsPerRow: Integer;
begin
  var LW := MulDiv(FCardWidth, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);

  if LW + LGap <= 0 then
  begin
    Exit(1);
  end;

  Result := Max(1, (ClientWidth - LGap) div (LW + LGap));
end;

function TCardView.CardRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FCardCount) then
  begin
    Exit;
  end;

  var LW := MulDiv(FCardWidth, CurrentPPI, 96);
  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);
  var LPerRow := CardsPerRow;

  var LCol := AIndex mod LPerRow;
  var LRow := AIndex div LPerRow;

  var LX := LGap + LCol * (LW + LGap);
  var LY := LGap + LRow * (LH + LGap) - ScrollTop;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

function TCardView.CardAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to FCardCount - 1 do
  begin
    var LR := CardRect(I);

    { 화면 아래로 넘어갔으면 더 볼 것이 없다 — 카드는 위에서 아래로 순서대로 놓인다. }
    if LR.Top > Height then
    begin
      Exit;
    end;

    if PtInRect(LR, Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

function TCardView.ValueOf(ACardIndex, AFieldIndex: Integer): string;
begin
  Result := '';
  if Assigned(FOnGetValue) then
  begin
    FOnGetValue(Self, ACardIndex, AFieldIndex, Result);
  end;
end;

procedure TCardView.UpdateContentSize;
begin
  { 주의: 핸들이 없으면 재지 않는다 — ClientWidth 가 핸들을 강제로 만들어, 부모가 아직 없으면
    「has no parent window」 로 터진다. 코드로 만든 카드 뷰에 부모를 붙이기 전에 CardCount 를
    넣거나 데이터 소스를 이으면 그 길을 탄다. 핸들이 생길 때 CreateWnd 가 다시 잰다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LH := MulDiv(FCardHeight, CurrentPPI, 96);
  var LGap := MulDiv(FGap, CurrentPPI, 96);
  var LPerRow := CardsPerRow;
  var LRows := (FCardCount + LPerRow - 1) div LPerRow;

  SetContentSize(ClientWidth, LGap + LRows * (LH + LGap));
end;

procedure TCardView.FieldsChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCardView.SetCardCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCardCount = AValue then
  begin
    Exit;
  end;

  FCardCount := AValue;

  if FSelectedIndex >= FCardCount then
  begin
    FSelectedIndex := -1;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCardView.SetCardHeight(AValue: Integer);
begin
  if AValue < 24 then
  begin
    AValue := 24;
  end;

  if FCardHeight <> AValue then
  begin
    FCardHeight := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetCardWidth(AValue: Integer);
begin
  if AValue < 40 then
  begin
    AValue := 40;
  end;

  if FCardWidth <> AValue then
  begin
    FCardWidth := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetFields(AValue: TStringList);
begin
  FFields.Assign(AValue);
end;

procedure TCardView.SetGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FGap <> AValue then
  begin
    FGap := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCardView.SetSelectedIndex(AValue: Integer);
begin
  if (AValue < -1) or (AValue >= FCardCount) then
  begin
    AValue := -1;
  end;

  if FSelectedIndex <> AValue then
  begin
    FSelectedIndex := AValue;
    Invalidate;
  end;
end;

procedure TCardView.SetTitleField(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FTitleField <> AValue then
  begin
    FTitleField := AValue;
    Invalidate;
  end;
end;

function TCardView.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  FPrintCols := 0;
  FPrintRows := 0;

  if (FCardCount <= 0) or (FCardWidth <= 0) or (FCardHeight <= 0) then
  begin
    Exit(0);
  end;

  { 종이 폭·높이로 다시 센다 — 화면 배치를 그대로 옮기면 종이 밖으로 나간다. }
  FPrintCols := Trunc((APage.ContentRect.Width + FGap) / (FCardWidth + FGap));
  FPrintRows := Trunc((APage.ContentRect.Height + FGap) / (FCardHeight + FGap));

  if (FPrintCols <= 0) or (FPrintRows <= 0) then
  begin
    Exit(0);
  end;

  var LPerPage := FPrintCols * FPrintRows;
  Result := (FCardCount + LPerPage - 1) div LPerPage;
end;

procedure TCardView.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_FONT_PT = 9;
  PRINT_TITLE_PT = 11;
  PRINT_PAD = 6;
  PRINT_LINE_H = 15;
begin
  if (FPrintCols <= 0) or (FPrintRows <= 0) then
  begin
    Exit;
  end;

  var LPerPage := FPrintCols * FPrintRows;
  var LFirst := (APage.PageIndex - 1) * LPerPage;

  for var I := 0 to LPerPage - 1 do
  begin
    var LIndex := LFirst + I;
    if LIndex >= FCardCount then
    begin
      Break;
    end;

    var LCol := I mod FPrintCols;
    var LRow := I div FPrintCols;

    var LLeft := APage.ContentRect.Left + LCol * (FCardWidth + FGap);
    var LTop := APage.ContentRect.Top + LRow * (FCardHeight + FGap);
    var LRect := TRectF.Create(LLeft, LTop, LLeft + FCardWidth, LTop + FCardHeight);

    ACanvas.StrokeRect(LRect, TColorArgb.FromColor(clGray), 0.5);

    var LY := LTop + PRINT_PAD;

    { 제목 줄은 큰 글씨로 먼저 — 화면과 같은 규칙이라야 종이에서 헷갈리지 않는다. }
    if (FTitleField >= 0) and (FTitleField < FFields.Count) then
    begin
      ACanvas.SetFont(Font.Name, PRINT_TITLE_PT, True);
      ACanvas.DrawText(ValueOf(LIndex, FTitleField), LLeft + PRINT_PAD, LY,
        TColorArgb.FromColor(clBlack));
      LY := LY + PRINT_LINE_H + 2;
    end;

    ACanvas.SetFont(Font.Name, PRINT_FONT_PT);
    for var F := 0 to FFields.Count - 1 do
    begin
      if F = FTitleField then
      begin
        Continue;                     { 제목으로 이미 찍었다 }
      end;

      if LY + PRINT_LINE_H > LTop + FCardHeight then
      begin
        Break;                        { 카드 밖으로 넘치면 자른다 }
      end;

      ACanvas.DrawText(Format('%s: %s', [FFields[F], ValueOf(LIndex, F)]),
        LLeft + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));
      LY := LY + PRINT_LINE_H;
    end;
  end;
end;

procedure TCardView.CreateWnd;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCardView.Resize;
begin
  inherited;

  { 폭이 바뀌면 한 줄에 들어가는 카드 수가 달라진다 — 높이를 다시 잰다. }
  UpdateContentSize;
end;

procedure TCardView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FCardCount > 0 then
  begin
    var LNew := FSelectedIndex;

    case AKey of
      VK_LEFT:  LNew := FSelectedIndex - 1;
      VK_RIGHT: LNew := FSelectedIndex + 1;
      VK_UP:    LNew := FSelectedIndex - CardsPerRow;
      VK_DOWN:  LNew := FSelectedIndex + CardsPerRow;
      VK_HOME:  LNew := 0;
      VK_END:   LNew := FCardCount - 1;
    end;

    if LNew <> FSelectedIndex then
    begin
      { 아직 아무것도 고르지 않았으면 첫 카드부터 — 그래야 키보드로 처음 들어왔을 때
        움직일 자리가 생긴다. }
      if FSelectedIndex < 0 then
      begin
        LNew := 0;
      end;

      { 끝에서 순환하지 않는다(트리·칸반과 같은 규칙). }
      if (LNew >= 0) and (LNew < FCardCount) then
      begin
        SelectedIndex := LNew;

        { 주의: 키로 옮긴 카드가 보이게 굴린다 — 그러지 않으면 선택이 화면 밖으로 내려가 어디 있는지 모른다. }
        var LRect := CardRect(LNew);
        if LRect.Top < 0 then
        begin
          ScrollTop := ScrollTop + LRect.Top - MulDiv(FGap, CurrentPPI, 96);
        end
        else
        if LRect.Bottom > ClientHeight then
        begin
          ScrollTop := ScrollTop + (LRect.Bottom - ClientHeight) + MulDiv(FGap, CurrentPPI, 96);
        end;

        if Assigned(FOnSelectionChanged) then
        begin
          FOnSelectionChanged(Self);
        end;
      end;

      AKey := 0;
      Exit;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TCardView.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로챈다. }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TCardView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  var LIndex := CardAt(AX, AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LChanged := FSelectedIndex <> LIndex;
  SelectedIndex := LIndex;

  if LChanged and Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;

  if Assigned(FOnCardClick) then
  begin
    FOnCardClick(Self, LIndex);
  end;
end;

procedure TCardView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.SetFont(Font.Name, Font.Size);

  var LBg := PlainColor;
  if (LBg = clNone) or (LBg = clDefault) then
  begin
    { 시트(background-color)가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로 }
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  end;

  D2D.FillRect(ClientRect, LBg);

  var LPad := MulDiv(8, CurrentPPI, 96);
  var LLineH := Round(D2D.TextHeight('Ag') * 1.25);
  if LLineH <= 0 then
  begin
    LLineH := MulDiv(16, CurrentPPI, 96);
  end;

  { 화면에 걸친 첫 줄부터 그린다 — 0번부터 세면 아래로 내려갈수록 지나간 카드 수만큼 헛돈다. }
  var LRowPitch := MulDiv(FCardHeight, CurrentPPI, 96) + MulDiv(FGap, CurrentPPI, 96);
  var LFirst := 0;
  if LRowPitch > 0 then
  begin
    LFirst := System.Math.Max(0, (ScrollTop div LRowPitch) - 1) * CardsPerRow;
  end;

  for var I := LFirst to FCardCount - 1 do
  begin
    var LR := CardRect(I);

    { 화면 위로 지나간 카드는 건너뛰고, 아래로 넘어가면 멈춘다. }
    if LR.Bottom < 0 then
    begin
      Continue;
    end;

    if LR.Top > Height then
    begin
      Break;
    end;

    { 반경·포커스 inset 도 CardRect 와 같은 배율로 올린다. }
    var LRadius := MulDiv(6, CurrentPPI, 96);
    D2D.FillRoundRect(LR, LRadius, Theme('bg.card'));

    var LBorder := Theme('border');
    var LBorderAlpha: Single := 1.0;
    if I = FSelectedIndex then
    begin
      LBorder := Theme('accent');

      { 주의: 포커스가 없으면 선택 테두리를 죽인다(Windows 표준) — 그대로 진하면 키보드가
        지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. }
      if not Focused then
      begin
        LBorderAlpha := 0.45;
      end;
    end;

    D2D.DrawRoundRectOutline(LR, LRadius, LBorder, LBorderAlpha, 1);

    { 키보드 커서 — 화살표가 옮기는 카드를 점선으로 두른다. Focused 일 때만. }
    if Focused and (I = FSelectedIndex) then
    begin
      var LInset := MulDiv(2, CurrentPPI, 96);
      D2D.DrawFocusRect(Rect(LR.Left + LInset, LR.Top + LInset, LR.Right - LInset, LR.Bottom - LInset),
        Theme('text'), 0.55);
    end;

    var LY := LR.Top + LPad;

    { 제목 줄 — 이름 없이 크게. }
    if (FTitleField >= 0) and (FTitleField < FFields.Count) then
    begin
      D2D.DrawTextRect(Rect(LR.Left + LPad, LY, LR.Right - LPad, LY + LLineH),
        ValueOf(I, FTitleField), taLeftJustify, Theme('text'), 1.0, 0, True);

      Inc(LY, LLineH);
      D2D.DrawHLine(LR.Left + LPad, LR.Right - LPad, LY, Theme('border.subtle'), 0.6);
      Inc(LY, LPad div 2);
    end;

    { 나머지 줄 — "이름: 값". 카드 밖으로 넘치면 그만 그린다. }
    for var F := 0 to FFields.Count - 1 do
    begin
      if F = FTitleField then
      begin
        Continue;
      end;

      if LY + LLineH > LR.Bottom - LPad then
      begin
        Break;
      end;

      var LNameW := (LR.Width - LPad * 2) div 3;

      D2D.DrawTextRect(Rect(LR.Left + LPad, LY, LR.Left + LPad + LNameW, LY + LLineH),
        FFields[F], taLeftJustify, Theme('text.secondary'), 1.0, 0, True);

      D2D.DrawTextRect(Rect(LR.Left + LPad + LNameW, LY, LR.Right - LPad, LY + LLineH),
        ValueOf(I, F), taLeftJustify, Theme('text'), 1.0, 0, True);

      Inc(LY, LLineH);
    end;
  end;

  PaintScrollBars(D2D);
end;

{$REGION 'IAccessibleControl'}

{ 주의: 카드 <b>한 장이 목록 항목 하나</b>다. 안의 「이름: 값」 줄까지 요소로 내지는 않는다 —
  낭독기가 카드 하나를 읽을 때 줄을 다 읽어 주는 편이 낫고, 줄을 따로 요소로 내면
  화살표 이동이 카드가 아니라 줄 단위가 되어 <b>키보드 조작과 어긋난다</b>. }

function TCardView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCardView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCardView.UIAValue: string;
begin
  // 목록 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCardView.UIAPatterns: TUIAPatterns;
begin
  { 주의: <b>줄 수 있는 것만 광고한다.</b> 광고는 약속이라, 없는 패턴을 적으면 클라이언트가
    「있다」고 믿고 요청했다가 실패한다(check-uia-patterns.py 가 그것을 막는다). }
  Result := [upSelection, upScroll];
end;

function TCardView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCardView.UIAInvoke;
begin
  // 목록 루트는 Invoke 대상이 아니다.
end;

function TCardView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCardView.UIAToggle;
begin
  // no-op.
end;

function TCardView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCardView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

{ 카드의 읽을 이름 — 제목 줄이 있으면 그 값, 없으면 첫 줄의 「이름: 값」. }
function TCardView.CardCaption(AIndex: Integer): string;
begin
  if (FTitleField >= 0) and (FTitleField < FFields.Count) then
  begin
    Result := ValueOf(AIndex, FTitleField);
    if Result <> '' then
    begin
      Exit;
    end;
  end;

  if FFields.Count > 0 then
  begin
    Result := FFields[0] + ': ' + ValueOf(AIndex, 0);
    Exit;
  end;

  Result := '';
end;

function TCardView.UIAElements: TUIAElements;
begin
  Result := nil;
  if FCardCount = 0 then
  begin
    Exit;
  end;

  { 주의: 카드가 적으면 <b>전부</b> 낸다 — 화면 밖을 빼면 「세 번째 카드를 고르라」가
    스크롤 위치에 따라 갈리고 선택 통지도 반쪽이 된다. 많으면 보이는 것만 낸다
    (전체 순회는 값을 이벤트로 묻는 구조라 특히 비싸다). }
  var LFirst := 0;
  var LLast := FCardCount - 1;
  if not UIAEmitAll(FCardCount) then
  begin
    var LPerRow := CardsPerRow;
    var LH := MulDiv(FCardHeight + FGap, CurrentPPI, 96);
    if LH <= 0 then
    begin
      LH := 1;
    end;

    LFirst := (ScrollTop div LH) * LPerRow;
    LLast := LFirst + ((ClientHeight div LH) + 2) * LPerRow;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    if LLast > FCardCount - 1 then
    begin
      LLast := FCardCount - 1;
    end;
  end;

  for var I := LFirst to LLast do
  begin
    var LRect := CardRect(I);
    var LTopLeft := ClientToScreen(LRect.TopLeft);
    var LBotRight := ClientToScreen(LRect.BottomRight);

    var LElement := Default(TUIAElement);
    LElement.Id := I;
    LElement.Role := urListItem;
    LElement.Name := CardCaption(I);
    LElement.Value := '';
    LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    LElement.Patterns := [upSelectionItem, upInvoke];
    LElement.Row := -1;
    LElement.Col := -1;
    LElement.Selected := I = FSelectedIndex;
    LElement.Enabled := True;
    LElement.Level := -1;
    LElement.ParentId := -1;

    Result := Result + [LElement];
  end;
end;

procedure TCardView.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FCardCount) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
  if Assigned(FOnCardClick) then
  begin
    FOnCardClick(Self, AId);
  end;
end;

procedure TCardView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FCardCount) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
end;

procedure TCardView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 카드는 펼침이 없다.
end;

function TCardView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCardView.UIASelectSelf;
begin
  // no-op.
end;

procedure TCardView.UIAElementToggle(const AId: Integer);
begin
  // 카드는 체크 상태가 없다.
end;

function TCardView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCardView.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCardView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCardView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
