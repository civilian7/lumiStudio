/// <summary>
///   Ruler for document editors. Adds paper, margin, indent and tab concepts on <see cref="TRuler"/> to make a word
///   processor style ruler. Margin and indent markers can be dragged, and changed values are reported by events.
/// </summary>
/// <remarks>
///   The coordinate unit follows <see cref="TRuler.Units"/> as is — for a document editor it is natural to leave it at
///   <c>ruMm</c> and specify paper and margins in millimeters.
///
///   <para>Scale 0 is the end of the left (top) margin. The margin section lies left of 0 and is shown without sign
///   when <see cref="TRuler.LabelsAbsolute"/> is on — this class sets the two values automatically, so there is no need
///   to touch them.</para>
///
///   <para>Warning: it does not know the document content — things like table cell boundaries or the current
///   paragraph's style are reflected by the editor putting values into <see cref="FirstIndent"/> and so on.
///   This boundary keeps the control from being tied to a particular editor model.</para>
/// </remarks>
unit Vcl.DocumentRuler;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.PropertyTypes,
  Vcl.Themes,
  Vcl.Ruler;
{$ENDREGION}

type
  /// <summary>
  ///   Paper margin group (left/right/top/bottom). The unit of values follows the ruler's <c>Units</c>.
  /// </summary>
  TRulerMargins = class(TProperty)
  strict private
    FBottom: Double;
    FLeft: Double;
    FRight: Double;
    FTop: Double;
    procedure SetBottom(const AValue: Double);
    procedure SetLeft(const AValue: Double);
    procedure SetRight(const AValue: Double);
    procedure SetSide(var AField: Double; const AValue: Double);
    procedure SetTop(const AValue: Double);
    function  IsBottomStored: Boolean;
    function  IsLeftStored: Boolean;
    function  IsRightStored: Boolean;
    function  IsTopStored: Boolean;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Left margin (unit value, default 25).</summary>
    property Left: Double read FLeft write SetLeft stored IsLeftStored;
    /// <summary>Right margin (unit value, default 20).</summary>
    property Right: Double read FRight write SetRight stored IsRightStored;
    /// <summary>Top margin (unit value, default 25).</summary>
    property Top: Double read FTop write SetTop stored IsTopStored;
    /// <summary>Bottom margin (unit value, default 20).</summary>
    property Bottom: Double read FBottom write SetBottom stored IsBottomStored;
  end;

  /// <summary>
  ///   Marker being dragged now. <c>drsNone</c> if not dragging.
  /// </summary>
  TDocumentRulerSlider = (
    drsNone,
    drsMarginLow,
    drsMarginHigh,
    drsFirstIndent,
    drsLeftIndent,
    drsRightIndent
  );

  /// <summary>Raised when margins change by dragging.</summary>
  /// <param name="ASender">The ruler.</param>
  /// <param name="ALow">New value (unit) of the start-side margin (horizontal = left, vertical = top).</param>
  /// <param name="AHigh">New value (unit) of the end-side margin (horizontal = right, vertical = bottom).</param>
  TRulerMarginEvent = procedure(ASender: TObject; const ALow, AHigh: Double) of object;

  /// <summary>Raised when indents change by dragging.</summary>
  /// <param name="ASender">The ruler.</param>
  /// <param name="AFirst">New first line indent value (unit).</param>
  /// <param name="ALeft">New left indent value (unit).</param>
  /// <param name="ARight">New right indent value (unit).</param>
  TRulerIndentEvent = procedure(ASender: TObject; const AFirst, ALeft, ARight: Double) of object;

  /// <summary>
  ///   Ruler for document editors that shows paper, margins, indents and tabs and allows adjusting by dragging.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDocumentRuler = class(TRuler)
  private
    FAllowDrag: Boolean;
    FCenterPaper: Boolean;
    FFirstIndent: Double;
    FLeftIndent: Double;
    FMargins: TRulerMargins;
    FPaperHeight: Double;
    FPaperWidth: Double;
    FRightIndent: Double;
    FShowIndents: Boolean;
    FShowPaper: Boolean;
    FShowTabs: Boolean;
    FSlider: TDocumentRulerSlider;
    FDragAnchor: Integer;
    { Value (unit) of that handle when dragging starts — the dragged distance is added to it to set anew each time. }
    FDragStart: Double;
    FTabWidth: Double;

    FOnIndentChange: TRulerIndentEvent;
    FOnMarginChange: TRulerMarginEvent;

    function  GetIndentRect(ASlider: TDocumentRulerSlider): TRect;
    function  HitSlider(AX, AY: Integer): TDocumentRulerSlider;
    procedure MarginsChanged(ASender: TObject);
    procedure SetCenterPaper(const AValue: Boolean);
    procedure SetIndent(var AField: Double; const AValue: Double);
    procedure SetFirstIndent(const AValue: Double);
    procedure SetLeftIndent(const AValue: Double);
    procedure SetMargins(const AValue: TRulerMargins);
    procedure SetPaperHeight(const AValue: Double);
    procedure SetPaperWidth(const AValue: Double);
    procedure SetRightIndent(const AValue: Double);
    procedure SetShowIndents(const AValue: Boolean);
    procedure SetShowPaper(const AValue: Boolean);
    procedure SetShowTabs(const AValue: Boolean);
    procedure SetTabWidth(const AValue: Double);
    function  IsPaperHeightStored: Boolean;
    function  IsPaperWidthStored: Boolean;
    function  IsTabWidthStored: Boolean;
  protected
    procedure DrawOverlay; override;
    procedure DrawUnderlay; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

    /// <summary>Raises <see cref="OnMarginChange"/> when margins changed by dragging.</summary>
    procedure DoMarginChange; virtual;
    /// <summary>Raises <see cref="OnIndentChange"/> when indents changed by dragging.</summary>
    procedure DoIndentChange; virtual;
    { Current value (unit) of the handle. }
    function  SliderValue(ASlider: TDocumentRulerSlider): Double;
    { Puts the indent value set by dragging and, if changed, redraws and reports. }
    procedure ApplyIndentDrag(var AField: Double; AValue: Double);
    /// <summary>Paper length in the main axis direction (unit value) — <c>PaperWidth</c> if horizontal, <c>PaperHeight</c> if vertical.</summary>
    function  PaperExtent: Double;
    /// <summary>Start-side margin (unit value) — <c>Margins.Left</c> if horizontal, <c>Margins.Top</c> if vertical.</summary>
    function  MarginLow: Double;
    /// <summary>End-side margin (unit value) — <c>Margins.Right</c> if horizontal, <c>Margins.Bottom</c> if vertical.</summary>
    function  MarginHigh: Double;
    /// <summary>Logical pixel position of the paper's left (top) end. With <see cref="CenterPaper"/> it is placed at the view center.</summary>
    function  PaperOrigin: Double;
    /// <summary>Recomputes the scale origin (= end of the start-side margin) and reflects it into the base.</summary>
    procedure SyncZeroPosition;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Converts a unit value to logical pixels.</summary>
    /// <param name="AValue">Value in the current <c>Units</c>.</param>
    /// <returns>Logical pixel value.</returns>
    function  UnitsToLogical(const AValue: Double): Double;
    /// <summary>Converts logical pixels to a unit value.</summary>
    /// <param name="ALogical">Logical pixel value.</param>
    /// <returns>Value in the current <c>Units</c>.</returns>
    function  LogicalToUnits(const ALogical: Double): Double;

    /// <summary>Marker being dragged now (<c>drsNone</c> if not dragging).</summary>
    property Slider: TDocumentRulerSlider read FSlider;
  published
    /// <summary>Whether margin and indent markers can be dragged. Default True.</summary>
    property AllowDrag: Boolean read FAllowDrag write FAllowDrag default True;
    /// <summary>
    ///   Whether to center the paper in the ruler. Default True — matches the common layout where editors center the
    ///   page. If False, the paper starts at the content origin (0).
    /// </summary>
    property CenterPaper: Boolean read FCenterPaper write SetCenterPaper default True;
    /// <summary>First line indent (unit value). A relative value added to the left indent.</summary>
    property FirstIndent: Double read FFirstIndent write SetFirstIndent;
    /// <summary>Left indent (unit value). Measured with the left margin end as 0.</summary>
    property LeftIndent: Double read FLeftIndent write SetLeftIndent;
    /// <summary>Paper margins (unit values).</summary>
    property Margins: TRulerMargins read FMargins write SetMargins;
    /// <summary>Paper height (unit value, default 297 = A4). Used by vertical rulers.</summary>
    property PaperHeight: Double read FPaperHeight write SetPaperHeight stored IsPaperHeightStored;
    /// <summary>Paper width (unit value, default 210 = A4). Used by horizontal rulers.</summary>
    property PaperWidth: Double read FPaperWidth write SetPaperWidth stored IsPaperWidthStored;
    /// <summary>Right indent (unit value). Measured with the right margin end as 0.</summary>
    property RightIndent: Double read FRightIndent write SetRightIndent;
    /// <summary>Whether to show indent markers. Default True (meaningful only on horizontal rulers).</summary>
    property ShowIndents: Boolean read FShowIndents write SetShowIndents default True;
    /// <summary>Whether to show the paper and margin areas. Default True.</summary>
    property ShowPaper: Boolean read FShowPaper write SetShowPaper default True;
    /// <summary>Whether to show tab stop marks. Default False.</summary>
    property ShowTabs: Boolean read FShowTabs write SetShowTabs default False;
    /// <summary>Tab stop interval (unit value, default 10). Used when <see cref="ShowTabs"/> is True.</summary>
    property TabWidth: Double read FTabWidth write SetTabWidth stored IsTabWidthStored;
    /// <summary>mm is the default for document rulers.</summary>
    property Units default ruMm;
    /// <summary>Reading margin sections without sign too is the default.</summary>
    property LabelsAbsolute default True;
    /// <summary>Recomputed every time from paper and margins (<c>SyncZeroPosition</c>), so it is not written to the <c>.dfm</c>.</summary>
    property ZeroPosition stored False;

    /// <summary>Raised when a value changes by dragging an indent marker.</summary>
    property OnIndentChange: TRulerIndentEvent read FOnIndentChange write FOnIndentChange;
    /// <summary>Raised when a value changes by dragging a margin boundary.</summary>
    property OnMarginChange: TRulerMarginEvent read FOnMarginChange write FOnMarginChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.Direct2D;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CMarkerHalf = 5;      // 들여쓰기 삼각형 반폭
  CMarkerBody = 5;      // 왼쪽 들여쓰기 사각 몸통 높이
  CMarginGrip = 3;      // 여백 경계 히트 허용(좌우 각각)
  CTabTickLen = 3;      // 탭 눈금 길이
  CPaperBandInset = 5;  // 용지 띠의 위/아래 여유

{$REGION 'TRulerMargins'}

constructor TRulerMargins.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  { A4 기본값(mm). 단위를 바꿔 쓰면 앱이 함께 갱신한다. }
  FLeft := 25;
  FRight := 20;
  FTop := 25;
  FBottom := 20;
end;

procedure TRulerMargins.Assign(ASource: TPersistent);
begin
  if ASource is TRulerMargins then
  begin
    var LSrc := TRulerMargins(ASource);
    FBottom := LSrc.FBottom;
    FLeft := LSrc.FLeft;
    FRight := LSrc.FRight;
    FTop := LSrc.FTop;
    Change(pcRepaint);

    Exit;
  end;

  inherited;
end;

procedure TRulerMargins.SetSide(var AField: Double; const AValue: Double);
begin
  { 음수 여백은 용지 밖을 가리켜 렌더가 뒤집힌다 — 0 으로 접는다. }
  var LValue := AValue;
  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if not SameValue(AField, LValue) then
  begin
    AField := LValue;
    Change(pcRepaint);
  end;
end;

procedure TRulerMargins.SetBottom(const AValue: Double);
begin
  SetSide(FBottom, AValue);
end;

function TRulerMargins.IsBottomStored: Boolean;
begin
  Result := not SameValue(FBottom, 20);
end;

function TRulerMargins.IsLeftStored: Boolean;
begin
  Result := not SameValue(FLeft, 25);
end;

function TRulerMargins.IsRightStored: Boolean;
begin
  Result := not SameValue(FRight, 20);
end;

function TRulerMargins.IsTopStored: Boolean;
begin
  Result := not SameValue(FTop, 25);
end;

procedure TRulerMargins.SetLeft(const AValue: Double);
begin
  SetSide(FLeft, AValue);
end;

procedure TRulerMargins.SetRight(const AValue: Double);
begin
  SetSide(FRight, AValue);
end;

procedure TRulerMargins.SetTop(const AValue: Double);
begin
  SetSide(FTop, AValue);
end;

{$ENDREGION}

{$REGION 'TDocumentRuler'}

constructor TDocumentRuler.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FMargins := TRulerMargins.Create(Self);
  FMargins.OnChanged := MarginsChanged;

  FAllowDrag := True;
  FCenterPaper := True;
  FPaperWidth := 210;    // A4
  FPaperHeight := 297;
  FShowIndents := True;
  FShowPaper := True;
  FShowTabs := False;
  FTabWidth := 10;

  { 문서 눈금자의 기본 눈금 체계 — mm 단위에 1cm 간격, 2칸마다 숫자.
    여백 구간(0 왼쪽)도 부호 없이 읽히도록 절대값 레이블을 켠다. }
  Units := ruMm;
  Tick.SetBaseline(10, 0, 2);
  LabelsAbsolute := True;

  SyncZeroPosition;
end;

destructor TDocumentRuler.Destroy;
begin
  FreeAndNil(FMargins);

  inherited;
end;

function TDocumentRuler.UnitsToLogical(const AValue: Double): Double;
begin
  Result := AValue * Units.ToPixels;
end;

function TDocumentRuler.LogicalToUnits(const ALogical: Double): Double;
begin
  var LPx := Units.ToPixels;
  if LPx <= 0 then
  begin
    Exit(0);
  end;

  Result := ALogical / LPx;
end;

function TDocumentRuler.PaperExtent: Double;
begin
  if Orientation = roHorizontal then
  begin
    Exit(FPaperWidth);
  end;

  Result := FPaperHeight;
end;

function TDocumentRuler.MarginLow: Double;
begin
  if Orientation = roHorizontal then
  begin
    Exit(FMargins.Left);
  end;

  Result := FMargins.Top;
end;

function TDocumentRuler.MarginHigh: Double;
begin
  if Orientation = roHorizontal then
  begin
    Exit(FMargins.Right);
  end;

  Result := FMargins.Bottom;
end;

function TDocumentRuler.PaperOrigin: Double;
begin
  if not FCenterPaper then
  begin
    Exit(0);
  end;

  { 눈금자에 보이는 영역(코너 제외)의 논리 폭 한가운데에 용지를 놓는다. }
  var LExtent: Integer;
  if Orientation = roHorizontal then
  begin
    LExtent := Width;
  end
  else
  begin
    LExtent := Height;
  end;

  var LViewLogical := (LExtent - Offset) / EffectiveScale;
  Result := Max(0, (LViewLogical - UnitsToLogical(PaperExtent)) / 2);
end;

procedure TDocumentRuler.SyncZeroPosition;
begin
  { 눈금 0 = 시작쪽 여백 끝. 용지 위치가 바뀌면 함께 움직인다. }
  ZeroPosition := PaperOrigin + UnitsToLogical(MarginLow);
end;

procedure TDocumentRuler.DrawUnderlay;
begin
  { 배치가 크기·배율·여백에 모두 달려 있어, 그리기 직전에 원점을 다시 맞춘다. 주의: 용지를 그리지 않을 때도 맞춘다 —
    눈금 숫자의 0 은 이것을 따르고 들여쓰기 마커는 매번 새로 계산하므로, 빠지면 크기·배율을 바꾼 뒤 둘이 어긋났다. }
  SyncZeroPosition;

  if not FShowPaper then
  begin
    Exit;
  end;

  var LPPI := GetRulerPPI;
  var LHorizontal := Orientation = roHorizontal;
  var LThickness: Integer;
  if LHorizontal then
  begin
    LThickness := Height;
  end
  else
  begin
    LThickness := Width;
  end;

  var LPaperStart := LogicalToScreen(PaperOrigin);
  var LPaperEnd := LogicalToScreen(PaperOrigin + UnitsToLogical(PaperExtent));
  var LTextStart := LogicalToScreen(PaperOrigin + UnitsToLogical(MarginLow));
  var LTextEnd := LogicalToScreen(PaperOrigin + UnitsToLogical(PaperExtent - MarginHigh));

  { 용지 띠는 눈금 영역 안쪽에 얇게 — 눈금·레이블을 가리지 않을 만큼만 차지한다. }
  var LInset := MulDiv(CPaperBandInset, LPPI, 96);
  var LBandLow := LInset;
  var LBandHigh := LThickness - 1 - LInset;
  if LBandHigh <= LBandLow then
  begin
    Exit;
  end;

  var LPaperColor := Theme('surface');
  var LMarginColor := Theme('bg.subtle');
  var LBorderColor := Theme('border');

  { ① 용지 전체(여백 포함) — 밝게 }
  if LPaperEnd > LPaperStart then
  begin
    if LHorizontal then
    begin
      D2D.FillRect(Rect(LPaperStart, LBandLow, LPaperEnd, LBandHigh), LPaperColor, 1.0);
      D2D.DrawRect(Rect(LPaperStart, LBandLow, LPaperEnd, LBandHigh), LBorderColor, 1.0);
    end
    else
    begin
      D2D.FillRect(Rect(LBandLow, LPaperStart, LBandHigh, LPaperEnd), LPaperColor, 1.0);
      D2D.DrawRect(Rect(LBandLow, LPaperStart, LBandHigh, LPaperEnd), LBorderColor, 1.0);
    end;
  end;

  { ② 여백 구간 — 어둡게 덮어 본문 영역이 도드라지게 한다.
    (본문을 칠하지 않고 여백을 칠하는 쪽이 용지 색을 그대로 살린다) }
  if LHorizontal then
  begin
    if LTextStart > LPaperStart then
    begin
      D2D.FillRect(Rect(LPaperStart, LBandLow, LTextStart, LBandHigh), LMarginColor, 1.0);
    end;

    if LPaperEnd > LTextEnd then
    begin
      D2D.FillRect(Rect(LTextEnd, LBandLow, LPaperEnd, LBandHigh), LMarginColor, 1.0);
    end;
  end
  else
  begin
    if LTextStart > LPaperStart then
    begin
      D2D.FillRect(Rect(LBandLow, LPaperStart, LBandHigh, LTextStart), LMarginColor, 1.0);
    end;

    if LPaperEnd > LTextEnd then
    begin
      D2D.FillRect(Rect(LBandLow, LTextEnd, LBandHigh, LPaperEnd), LMarginColor, 1.0);
    end;
  end;

  { ③ 탭 정지 눈금 — 본문 영역 안쪽에만 }
  if FShowTabs and (FTabWidth > 0) then
  begin
    var LTabLen := MulDiv(CTabTickLen, LPPI, 96);
    var LTabLog := UnitsToLogical(FTabWidth);
    var LBase := PaperOrigin + UnitsToLogical(MarginLow);
    var LLimit := PaperOrigin + UnitsToLogical(PaperExtent - MarginHigh);

    var LPos := LBase + LTabLog;
    { 탭 간격이 화면에서 2px 미만이면 촘촘해 의미가 없다 — 통째로 건너뛴다. }
    if LTabLog * EffectiveScale >= 2 then
    begin
      while LPos < LLimit do
      begin
        var LScreen := LogicalToScreen(LPos);
        if LHorizontal then
        begin
          D2D.DrawVLine(LScreen, LBandHigh - LTabLen, LBandHigh, LBorderColor, 1.0);
        end
        else
        begin
          D2D.DrawHLine(LBandHigh - LTabLen, LBandHigh, LScreen, LBorderColor, 1.0);
        end;

        LPos := LPos + LTabLog;
      end;
    end;
  end;
end;

function TDocumentRuler.GetIndentRect(ASlider: TDocumentRulerSlider): TRect;
begin
  Result := TRect.Empty;

  if Orientation <> roHorizontal then
  begin
    Exit;
  end;

  var LPPI := GetRulerPPI;
  var LHalf := MulDiv(CMarkerHalf, LPPI, 96);
  var LBody := MulDiv(CMarkerBody, LPPI, 96);
  var LZero := PaperOrigin + UnitsToLogical(MarginLow);
  var LTextEnd := PaperOrigin + UnitsToLogical(PaperExtent - MarginHigh);

  var LX: Integer;
  case ASlider of
    drsFirstIndent:
      begin
        LX := LogicalToScreen(LZero + UnitsToLogical(FLeftIndent + FFirstIndent));

        Exit(Rect(LX - LHalf, 0, LX + LHalf, LHalf * 2));
      end;

    drsLeftIndent:
      begin
        LX := LogicalToScreen(LZero + UnitsToLogical(FLeftIndent));

        Exit(Rect(LX - LHalf, Height - LHalf * 2 - LBody, LX + LHalf, Height - 1));
      end;

    drsRightIndent:
      begin
        LX := LogicalToScreen(LTextEnd - UnitsToLogical(FRightIndent));

        Exit(Rect(LX - LHalf, Height - LHalf * 2, LX + LHalf, Height - 1));
      end;
  end;
end;

procedure TDocumentRuler.DrawOverlay;
begin
  if not FShowIndents or (Orientation <> roHorizontal) then
  begin
    Exit;
  end;

  var LAccent := Theme('accent');
  var LBorder := Theme('border');
  var LPPI := GetRulerPPI;
  var LHalf := MulDiv(CMarkerHalf, LPPI, 96);

  { 삼각형은 공용 글리프(DrawArrow)로 그린다 — 컨트롤이 도형을 직접 그리지 않는다는
    UI 규칙(R3) 때문이기도 하고, 모양·DPI 처리가 다른 컨트롤과 어긋나지 않게 하려는 것이다. }

  { 첫 줄 들여쓰기 — 아래를 향하는 삼각형(위쪽 변에 매달린다) }
  var LRect := GetIndentRect(drsFirstIndent);
  if not LRect.IsEmpty then
  begin
    D2D.DrawArrow((LRect.Left + LRect.Right) div 2, (LRect.Top + LRect.Bottom) div 2,
      adDown, LAccent, LHalf);
  end;

  { 왼쪽 들여쓰기 — 위를 향하는 삼각형 + 사각 몸통(끌기 쉬운 손잡이) }
  LRect := GetIndentRect(drsLeftIndent);
  if not LRect.IsEmpty then
  begin
    var LBodyTop := LRect.Top + LHalf * 2;
    D2D.DrawArrow((LRect.Left + LRect.Right) div 2, LRect.Top + LHalf,
      adUp, LAccent, LHalf);
    D2D.FillRect(Rect(LRect.Left, LBodyTop, LRect.Right, LRect.Bottom), LAccent, 1.0);
    D2D.DrawRect(Rect(LRect.Left, LBodyTop, LRect.Right, LRect.Bottom), LBorder, 1.0);
  end;

  { 오른쪽 들여쓰기 — 위를 향하는 삼각형 }
  LRect := GetIndentRect(drsRightIndent);
  if not LRect.IsEmpty then
  begin
    D2D.DrawArrow((LRect.Left + LRect.Right) div 2, (LRect.Top + LRect.Bottom) div 2,
      adUp, LAccent, LHalf);
  end;
end;

function TDocumentRuler.HitSlider(AX, AY: Integer): TDocumentRulerSlider;
begin
  Result := drsNone;

  if not FAllowDrag then
  begin
    Exit;
  end;

  { 들여쓰기 마커가 여백 경계보다 먼저다 — 마커는 경계 위에 겹쳐 그려지므로
    경계를 먼저 잡으면 마커를 영영 끌 수 없다. }
  if FShowIndents and (Orientation = roHorizontal) then
  begin
    for var LSlider := drsFirstIndent to drsRightIndent do
    begin
      if GetIndentRect(LSlider).Contains(Point(AX, AY)) then
      begin
        Exit(LSlider);
      end;
    end;
  end;

  if not FShowPaper then
  begin
    Exit;
  end;

  var LGrip := MulDiv(CMarginGrip, GetRulerPPI, 96);
  var LMain: Integer;
  if Orientation = roHorizontal then
  begin
    LMain := AX;
  end
  else
  begin
    LMain := AY;
  end;

  if Abs(LMain - LogicalToScreen(PaperOrigin + UnitsToLogical(MarginLow))) <= LGrip then
  begin
    Exit(drsMarginLow);
  end;

  if Abs(LMain - LogicalToScreen(PaperOrigin + UnitsToLogical(PaperExtent - MarginHigh))) <= LGrip then
  begin
    Exit(drsMarginHigh);
  end;
end;

procedure TDocumentRuler.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  FSlider := HitSlider(AX, AY);
  if FSlider = drsNone then
  begin
    Exit;
  end;

  if Orientation = roHorizontal then
  begin
    FDragAnchor := AX;
  end
  else
  begin
    FDragAnchor := AY;
  end;

  FDragStart := SliderValue(FSlider);
end;

function TDocumentRuler.SliderValue(ASlider: TDocumentRulerSlider): Double;
begin
  case ASlider of
    drsMarginLow:
      Result := MarginLow;
    drsMarginHigh:
      Result := MarginHigh;
    drsFirstIndent:
      Result := FFirstIndent;
    drsLeftIndent:
      Result := FLeftIndent;
    drsRightIndent:
      Result := FRightIndent;
  else
    Result := 0;
  end;
end;

procedure TDocumentRuler.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: 왼쪽 단추가 떼어져 있으면 끌기를 내린다 — 이 컨트롤은 TCustomWinControl 이라 캡처를 잃었을 때 내려 주는 길
    (CancelPointerTracking)이 없다. Alt+Tab·변경 이벤트가 띄운 모달로 MouseUp 을 놓치면, 단추 없이 움직여도 여백이
    커서를 따라 바뀌고 이벤트가 연달아 났다. }
  if (FSlider <> drsNone) and not (ssLeft in AShift) then
  begin
    FSlider := drsNone;
  end;

  if FSlider = drsNone then
  begin
    { 끌 수 있는 자리 위에서는 커서로 알린다. }
    if HitSlider(AX, AY) = drsNone then
    begin
      Cursor := crDefault;
    end
    else
    if Orientation = roHorizontal then
    begin
      Cursor := crSizeWE;
    end
    else
    begin
      Cursor := crSizeNS;
    end;

    Exit;
  end;

  var LMain: Integer;
  if Orientation = roHorizontal then
  begin
    LMain := AX;
  end
  else
  begin
    LMain := AY;
  end;

  { 끈 거리를 시작 값에 더해 매번 새로 정한다(화면 → 논리 → 단위). 주의: 증분을 쌓지 않는다 — 한계에 막힌 뒤에도 기준점이
    움직이면 손잡이가 커서에서 떨어진 채 따라왔다. }
  var LDelta := LogicalToUnits((LMain - FDragAnchor) / EffectiveScale);
  var LContent := PaperExtent - MarginLow - MarginHigh;

  { 주의: 한계 — 여백은 0 부터 상대 여백을 뺀 용지까지, 들여쓰기는 본문 폭이 음수가 되지 않을 만큼만. 막지 않으면 왼쪽 여백을
    오른쪽 여백 너머로 끌어 본문 폭이 음수인 값이 이벤트로 나가고 띠가 뒤집혀 그려졌다. }
  case FSlider of
    drsMarginLow:
      begin
        var LValue := EnsureRange(FDragStart + LDelta, 0, Max(0, PaperExtent - MarginHigh));
        if SameValue(LValue, MarginLow) then
        begin
          Exit;
        end;

        if Orientation = roHorizontal then
        begin
          FMargins.Left := LValue;
        end
        else
        begin
          FMargins.Top := LValue;
        end;

        DoMarginChange;
      end;

    drsMarginHigh:
      begin
        { 끝쪽 여백은 반대 방향 — 오른쪽으로 끌면 여백이 줄어든다. }
        var LValue := EnsureRange(FDragStart - LDelta, 0, Max(0, PaperExtent - MarginLow));
        if SameValue(LValue, MarginHigh) then
        begin
          Exit;
        end;

        if Orientation = roHorizontal then
        begin
          FMargins.Right := LValue;
        end
        else
        begin
          FMargins.Bottom := LValue;
        end;

        DoMarginChange;
      end;

    drsFirstIndent:
      begin
        // 첫 줄은 왼쪽 들여쓰기에 대한 상대값이다 — 첫 줄 자리가 [왼쪽 여백 끝, 오른쪽 들여쓰기] 안에 있게 한다.
        var LValue := EnsureRange(FDragStart + LDelta, -MarginLow - FLeftIndent,
          Max(-MarginLow - FLeftIndent, LContent - FRightIndent - FLeftIndent));
        ApplyIndentDrag(FFirstIndent, LValue);
      end;

    drsLeftIndent:
      begin
        { 왼쪽 들여쓰기를 옮기면 첫 줄 들여쓰기는 상대값이라 함께 따라간다 —
          사용자가 보기에 두 마커의 간격이 유지된다. }
        var LValue := EnsureRange(FDragStart + LDelta, -MarginLow, Max(-MarginLow, LContent - FRightIndent));
        ApplyIndentDrag(FLeftIndent, LValue);
      end;

    drsRightIndent:
      begin
        var LValue := EnsureRange(FDragStart - LDelta, -MarginHigh, Max(-MarginHigh, LContent - FLeftIndent));
        ApplyIndentDrag(FRightIndent, LValue);
      end;
  end;
end;

procedure TDocumentRuler.ApplyIndentDrag(var AField: Double; AValue: Double);
begin
  // 값이 그대로면(한계에 막힘) 이벤트를 내지 않는다.
  if SameValue(AField, AValue) then
  begin
    Exit;
  end;

  AField := AValue;
  Invalidate;
  DoIndentChange;
end;

procedure TDocumentRuler.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FSlider := drsNone;
end;

procedure TDocumentRuler.DoMarginChange;
begin
  SyncZeroPosition;
  Invalidate;

  if Assigned(FOnMarginChange) then
  begin
    FOnMarginChange(Self, MarginLow, MarginHigh);
  end;
end;

procedure TDocumentRuler.DoIndentChange;
begin
  if Assigned(FOnIndentChange) then
  begin
    FOnIndentChange(Self, FFirstIndent, FLeftIndent, FRightIndent);
  end;
end;

procedure TDocumentRuler.MarginsChanged(ASender: TObject);
begin
  SyncZeroPosition;
  Invalidate;
end;

procedure TDocumentRuler.SetMargins(const AValue: TRulerMargins);
begin
  FMargins.Assign(AValue);
end;

procedure TDocumentRuler.SetCenterPaper(const AValue: Boolean);
begin
  if FCenterPaper <> AValue then
  begin
    FCenterPaper := AValue;
    SyncZeroPosition;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetIndent(var AField: Double; const AValue: Double);
begin
  if not SameValue(AField, AValue) then
  begin
    AField := AValue;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetFirstIndent(const AValue: Double);
begin
  SetIndent(FFirstIndent, AValue);
end;

procedure TDocumentRuler.SetLeftIndent(const AValue: Double);
begin
  SetIndent(FLeftIndent, AValue);
end;

procedure TDocumentRuler.SetRightIndent(const AValue: Double);
begin
  SetIndent(FRightIndent, AValue);
end;

procedure TDocumentRuler.SetPaperHeight(const AValue: Double);
begin
  if not SameValue(FPaperHeight, AValue) then
  begin
    FPaperHeight := Max(0, AValue);
    SyncZeroPosition;
    Invalidate;
  end;
end;

function TDocumentRuler.IsPaperHeightStored: Boolean;
begin
  Result := not SameValue(FPaperHeight, 297);
end;

function TDocumentRuler.IsPaperWidthStored: Boolean;
begin
  Result := not SameValue(FPaperWidth, 210);
end;

function TDocumentRuler.IsTabWidthStored: Boolean;
begin
  Result := not SameValue(FTabWidth, 10);
end;

procedure TDocumentRuler.SetPaperWidth(const AValue: Double);
begin
  if not SameValue(FPaperWidth, AValue) then
  begin
    FPaperWidth := Max(0, AValue);
    SyncZeroPosition;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetShowIndents(const AValue: Boolean);
begin
  if FShowIndents <> AValue then
  begin
    FShowIndents := AValue;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetShowPaper(const AValue: Boolean);
begin
  if FShowPaper <> AValue then
  begin
    FShowPaper := AValue;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetShowTabs(const AValue: Boolean);
begin
  if FShowTabs <> AValue then
  begin
    FShowTabs := AValue;
    Invalidate;
  end;
end;

procedure TDocumentRuler.SetTabWidth(const AValue: Double);
begin
  if not SameValue(FTabWidth, AValue) then
  begin
    FTabWidth := Max(0, AValue);
    Invalidate;
  end;
end;

{$ENDREGION}

end.
