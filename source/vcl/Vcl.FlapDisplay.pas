/// <summary>
///   Split-flap display control in the style of the Solari boards in airports and train stations. Renders with D2D a
///   display whose characters roll over like real flaps. Supports general text and number display and an internal
///   clock mode (<see cref="AutoClock"/>), and colors fall back to theme tokens.
/// </summary>
unit Vcl.FlapDisplay;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Classes,
  Winapi.Messages,  { TMessage, CM_TEXTCHANGED - hook for updating the displayed text }
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.PropertyTypes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Value record holding the scaled (physical px) sizes and resolved colors needed to draw one tile.</summary>
  TFlapMetrics = record
    TileW: Integer;
    TileH: Integer;
    Gap: Integer;
    Corner: Integer;
    SeamH: Integer;
    FontSize: Single;
    FontName: string;
    PanelTop: TColor;
    PanelBottom: TColor;
    Glyph: TColor;
    Seam: TColor;
    Bevel: TColor;
    Edge: TColor;
  end;

  TFlapDisplay = class;

  /// <summary>
  ///   Tile color group property. Values are delegated to the owning display's F fields and private setters.
  ///   If all are clNone, each color falls back to the fixed dark board tone (or the theme).
  /// </summary>
  TFlapColors = class(TProperty)
  private
    FDisp: TFlapDisplay;
    function  GetEdge: TColor;
    function  GetGlyph: TColor;
    function  GetPanelBottom: TColor;
    function  GetPanelTop: TColor;
    function  GetSeam: TColor;
    procedure SetEdge(const AValue: TColor);
    procedure SetGlyph(const AValue: TColor);
    procedure SetPanelBottom(const AValue: TColor);
    procedure SetPanelTop(const AValue: TColor);
    procedure SetSeam(const AValue: TColor);
  public
    /// <summary>Created from the owning display. Color values are delegated to the display's fields.</summary>
    constructor Create(ADisplay: TFlapDisplay); reintroduce;
  published
    /// <summary>Color of the bottom shadow (edge) overlay. clNone renders translucent black.</summary>
    property Edge: TColor read GetEdge write SetEdge default clNone;

    /// <summary>Glyph (digit and character) color. clNone uses the theme text token.</summary>
    property Glyph: TColor read GetGlyph write SetGlyph default clNone;

    /// <summary>Color of the lower half panel of a tile. clNone uses the theme bg.secondary token.</summary>
    property PanelBottom: TColor read GetPanelBottom write SetPanelBottom default clNone;

    /// <summary>Color of the upper half panel of a tile. clNone uses the theme bg.tertiary token.</summary>
    property PanelTop: TColor read GetPanelTop write SetPanelTop default clNone;

    /// <summary>Color of the middle split line (seam). clNone uses the theme border.strong token.</summary>
    property Seam: TColor read GetSeam write SetSeam default clNone;
  end;

  /// <summary>
  ///   Tile size group property (logical px at 96 DPI). Values are delegated to the owning display's F fields and
  ///   private setters.
  /// </summary>
  TFlapTiles = class(TProperty)
  private
    FDisp: TFlapDisplay;
    function  GetGap: Integer;
    function  GetHeight: Integer;
    function  GetWidth: Integer;
    procedure SetGap(const AValue: Integer);
    procedure SetHeight(const AValue: Integer);
    procedure SetWidth(const AValue: Integer);
  public
    /// <summary>Created from the owning display. Size values are delegated to the display's fields.</summary>
    constructor Create(ADisplay: TFlapDisplay); reintroduce;
  published
    /// <summary>Gap between tiles (logical px at 96 DPI).</summary>
    property Gap: Integer read GetGap write SetGap default 3;

    /// <summary>Reference height for the tile aspect ratio (logical px at 96 DPI). Actual rendering is fitted to the
/// size.</summary>
    property Height: Integer read GetHeight write SetHeight default 40;

    /// <summary>Reference width for the tile aspect ratio (logical px at 96 DPI). Actual rendering is fitted to the
/// size.</summary>
    property Width: Integer read GetWidth write SetWidth default 26;
  end;

  /// <summary>
  ///   Split-flap (Solari board) display. Changing <see cref="Text"/> runs a flip animation toward the target
  ///   character of each tile. If <see cref="Rolling"/> is True it rolls through the intermediate characters along the
  ///   <see cref="FlapSet"/> sequence.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TFlapDisplay = class(TCustomControl, IAccessibleControl)
  private
    FAutoClock: Boolean;
    FColors: TFlapColors;
    FCount: Integer;
    FCur: TArray<Char>;
    FDigits: Integer;
    FEdgeColor: TColor;
    FFlapSet: string;
    FFlipDurationMs: Integer;
    FGlyphColor: TColor;
    FNext: TArray<Char>;
    FPanelBottomColor: TColor;
    FPanelTopColor: TColor;
    FPhase: TArray<Single>;
    FRolling: Boolean;
    FSeamColor: TColor;
    FTarget: TArray<Char>;
    FTileGap: Integer;
    FTileHeight: Integer;
    FTileWidth: Integer;
    FTiles: TFlapTiles;
    FTimeFormat: string;
    FTimer: TTimer;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;

    FOnFlipDone: TNotifyEvent;

    function  AnyAnimating: Boolean;
    function  BuildMetrics(out AMetrics: TFlapMetrics): Boolean;
    function  EffectiveText: string;
    function  ResolveColor(AColor, AFallback: TColor): TColor;
    function  StepChar(const ACur, ATarget: Char): Char;
    procedure AdvancePhases(out AChanged: Boolean);
    procedure ApplyTargets(const ATarget: string; AAnimate: Boolean);
    procedure DoTimer(Sender: TObject);
    procedure DrawFace(const AMetrics: TFlapMetrics; AX, AY: Integer; AChar: Char);
    procedure DrawTile(const AMetrics: TFlapMetrics; AX, AY: Integer; const ACur, ANext: Char; APhase: Single);
    procedure RebuildTiles;
    procedure ResizeTiles(ACount: Integer);
    procedure SetAutoClock(const AValue: Boolean);
    procedure SetDigits(const AValue: Integer);
    procedure SetEdgeColor(const AValue: TColor);
    procedure SetFlapSet(const AValue: string);
    procedure SetFlipDurationMs(const AValue: Integer);
    procedure SetGlyphColor(const AValue: TColor);
    procedure SetPanelBottomColor(const AValue: TColor);
    procedure SetPanelTopColor(const AValue: TColor);
    procedure SetRolling(const AValue: Boolean);
    procedure SetSeamColor(const AValue: TColor);
    procedure SetTileGap(const AValue: Integer);
    procedure SetTileHeight(const AValue: Integer);
    procedure SetTileWidth(const AValue: Integer);
    procedure SetTimeFormat(const AValue: string);
    procedure UpdateTimerState;
    function  IsFlapSetStored: Boolean;
    function  IsTimeFormatStored: Boolean;
  protected
    procedure CaptionChanged; override;
    procedure Loaded; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    // IAccessibleControl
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
  published
    /// <summary>If True, an internal timer shows the current time in the <see cref="TimeFormat"/> format.</summary>
    property AutoClock: Boolean read FAutoClock write SetAutoClock default False;

    /// <summary>Number of tiles (positions). 0 fits the <see cref="Text"/> length automatically. Ignored in clock
/// mode.</summary>
    property Digits: Integer read FDigits write SetDigits default 0;

    /// <summary>Tile color group (Edge/Glyph/PanelBottom/PanelTop/Seam). Each color falls back if clNone.</summary>
    property Colors: TFlapColors read FColors;

    /// <summary>Order of characters to roll through. The cascade goes from the current to the target character along
/// this sequence.</summary>
    property FlapSet: string read FFlapSet write SetFlapSet stored IsFlapSetStored;

    /// <summary>Time for one flap to turn over (milliseconds).</summary>
    property FlipDurationMs: Integer read FFlipDurationMs write SetFlipDurationMs default 110;

    /// <summary>If True, flips through the intermediate characters to the target (cascade); if False, one direct
/// flip.</summary>
    property Rolling: Boolean read FRolling write SetRolling default True;

    /// <summary>Displayed string. On change, sets the target of each tile and starts the flip animation.</summary>
    property Text;

    /// <summary>Tile size group (Gap/Height/Width, logical px at 96 DPI).</summary>
    property Tiles: TFlapTiles read FTiles;

    /// <summary>Time format of clock mode (<see cref="AutoClock"/>). Default 'hh:nn:ss'.</summary>
    property TimeFormat: string read FTimeFormat write SetTimeFormat stored IsTimeFormatStored;

    /// <summary>Raised when all tiles have settled on their targets (flip finished).</summary>
    property OnFlipDone: TNotifyEvent read FOnFlipDone write FOnFlipDone;

    property Align;
    property Anchors;
    property Enabled;
    property Visible;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;


implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,
  Winapi.D2D1,
  Vcl.UIAutomation;   { UIA_ValueValuePropertyId }

{$ENDREGION}

const
  // Arial Black — 두껍고 둥근 솔라리 보드 글리프 느낌.
  CFLAP_FONT = 'Arial Black';
  // 타이머 프레임 간격(ms). 16 ≈ 60fps.
  CFRAME_INTERVAL = 16;
  // 접힘 시작을 알리는 아주 작은 초기 위상값(0 은 '정지'로 해석되므로 구분).
  CPHASE_EPSILON = 0.0001;

  // split-flap 은 다크 보드가 정본이라 색 폴백을 테마 토큰이 아닌 고정 다크 보드 톤으로
  // 둔다. 특히 아래 절반 폴백을 테마 bg.secondary(≈배경색)로 두면 하단 타일이 컨트롤
  // 배경과 뭉개져 "아래 절반이 비어 보이는" 착시가 생긴다. 배경 위로 확실히 떠 보이도록
  // 살짝 밝은 차콜 톤을 쓴다. (TColor 는 $00BBGGRR 순서)
  // 위쪽 절반 패널(#3A3A3E).
  CBOARD_PANEL_TOP = TColor($003E3A3A);
  // 아래쪽 절반 패널(#2A2A2E).
  CBOARD_PANEL_BOTTOM = TColor($002E2A2A);
  // 글리프 — 따뜻한 밝은 화이트(#F2ECDD). 어두운 보드에서 또렷하게 빛난다.
  CBOARD_GLYPH = TColor($00DDECF2);
  // 가운데 분리선(seam) — 거의 검정(#141416)으로 두 플랩을 가른다.
  CBOARD_SEAM = TColor($00161414);
  // 보드(컨트롤) 배경 — 패널보다 약간 어두운 다크 톤(#202024)이라 타일이 배경 위로 뜬다.
  CBOARD_BG = TColor($00242020);

{$REGION 'TFlapDisplay'}
function TFlapDisplay.IsTimeFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FTimeFormat = 'hh:nn:ss');
end;

function TFlapDisplay.IsFlapSetStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FFlapSet = '0123456789');
end;

constructor TFlapDisplay.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];

  FDigits := 0;
  FFlapSet := '0123456789';
  FRolling := True;
  FFlipDurationMs := 110;
  FTileGap := 3;
  FTileWidth := 26;
  FTileHeight := 40;
  FTimeFormat := 'hh:nn:ss';
  FPanelTopColor := clNone;
  FPanelBottomColor := clNone;
  FGlyphColor := clNone;
  FSeamColor := clNone;
  FEdgeColor := clNone;

  // 96DPI 기준 논리 크기 — VCL PerMonitorV2 가 자동 스케일.
  Width := 260;
  Height := 64;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := CFRAME_INTERVAL;
  FTimer.Enabled := False;
  FTimer.OnTimer := DoTimer;

  // 평면 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 위 F필드/사설 세터에 위임한다.
  FColors := TFlapColors.Create(Self);
  FTiles := TFlapTiles.Create(Self);
end;

destructor TFlapDisplay.Destroy;
begin
  FreeAndNil(FColors);
  FreeAndNil(FTiles);

  inherited;
end;

procedure TFlapDisplay.AdvancePhases(out AChanged: Boolean);
begin
  AChanged := False;

  var LDt: Single := CFRAME_INTERVAL / 1000;
  var LDur: Single := FFlipDurationMs / 1000;
  if LDur <= 0 then
  begin
    LDur := 0.001;
  end;

  for var I := 0 to FCount - 1 do
  begin
    if FPhase[I] > 0 then
    begin
      AChanged := True;
      FPhase[I] := FPhase[I] + LDt / LDur;
      if FPhase[I] >= 1 then
      begin
        FCur[I] := FNext[I];
        if FCur[I] <> FTarget[I] then
        begin
          FNext[I] := StepChar(FCur[I], FTarget[I]);
          FPhase[I] := CPHASE_EPSILON;
        end
        else
        begin
          FPhase[I] := 0;
        end;
      end;
    end;
  end;
end;

function TFlapDisplay.AnyAnimating: Boolean;
begin
  Result := False;
  for var I := 0 to FCount - 1 do
  begin
    if FPhase[I] > 0 then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure TFlapDisplay.ApplyTargets(const ATarget: string; AAnimate: Boolean);
begin
  { 주의: 바뀐 것이 있을 때만 다시 그린다 — 시계 모드는 타이머 틱(16ms)마다 여기로 와서, 초가 그대로인 동안에도 초당 60번
    모든 타일을 다시 그렸다. }
  var LChanged := FCount <> Length(ATarget);
  ResizeTiles(Length(ATarget));

  for var I := 0 to FCount - 1 do
  begin
    var LCh := ATarget[I + 1];
    if FTarget[I] <> LCh then
    begin
      LChanged := True;
    end;

    FTarget[I] := LCh;
    if (FPhase[I] <= 0) and (FCur[I] <> LCh) then
    begin
      if AAnimate then
      begin
        FNext[I] := StepChar(FCur[I], LCh);
        FPhase[I] := CPHASE_EPSILON;
      end
      else
      begin
        FCur[I] := LCh;
        FNext[I] := LCh;
        FPhase[I] := 0;
      end;

      LChanged := True;
    end;
  end;

  UpdateTimerState;
  if LChanged then
  begin
    Invalidate;
  end;
end;

function TFlapDisplay.BuildMetrics(out AMetrics: TFlapMetrics): Boolean;
begin
  Result := False;
  if (FCount <= 0) or (FTileHeight <= 0) or (FTileWidth <= 0) then
  begin
    Exit;
  end;

  var LMargin := MulDiv(4, CurrentPPI, 96);
  var LGap := MulDiv(FTileGap, CurrentPPI, 96);

  // 크기-구동: 클라이언트 높이에서 타일 높이를 잡고, 종횡비로 너비 산출 후
  // 전체 폭이 넘치면 비례 축소해 컨트롤 안에 맞춘다.
  var LTileH := ClientHeight - 2 * LMargin;
  if LTileH <= 0 then
  begin
    Exit;
  end;

  var LTileW := Round(LTileH * FTileWidth / FTileHeight);
  if LTileW <= 0 then
  begin
    Exit;
  end;

  var LAvailW := ClientWidth - 2 * LMargin;
  var LTotalW := FCount * LTileW + (FCount - 1) * LGap;
  if (LAvailW > 0) and (LTotalW > LAvailW) then
  begin
    var LScale: Single := LAvailW / LTotalW;
    LTileW := Max(1, Round(LTileW * LScale));
    LTileH := Max(1, Round(LTileH * LScale));
    LGap := Round(LGap * LScale);
  end;

  AMetrics.TileW := LTileW;
  AMetrics.TileH := LTileH;
  AMetrics.Gap := LGap;
  AMetrics.Corner := Max(1, Round(LTileH * 0.22));
  AMetrics.SeamH := Max(1, Round(LTileH * 0.06));
  // 글리프를 타일 높이 대부분을 채우도록 크게 — em 픽셀 ≈ TileW*1.35(솔라리 보드 비율).
  // SetFont 는 pt 단위(px = pt*96/72)라 pt = px*0.75.
  AMetrics.FontSize := LTileW * 1.35 * 0.75;
  AMetrics.FontName := CFLAP_FONT;
  // 폴백은 테마 무관 고정 다크 보드 톤(프로퍼티로 오버라이드 가능).
  AMetrics.PanelTop := ResolveColor(FPanelTopColor, CBOARD_PANEL_TOP);
  AMetrics.PanelBottom := ResolveColor(FPanelBottomColor, CBOARD_PANEL_BOTTOM);
  AMetrics.Glyph := ResolveColor(FGlyphColor, CBOARD_GLYPH);
  AMetrics.Seam := ResolveColor(FSeamColor, CBOARD_SEAM);
  // 베벨(하이라이트)/엣지(그림자)는 반투명 오버레이 — clNone 이면 흰/검정을 알파로 얹는다.
  if FEdgeColor = clNone then
  begin
    AMetrics.Edge := clBlack;
  end
  else
  begin
    AMetrics.Edge := FEdgeColor;
  end;

  AMetrics.Bevel := clWhite;

  Result := True;
end;

procedure TFlapDisplay.DoTimer(Sender: TObject);
begin
  var LWasAnimating := AnyAnimating;

  if FAutoClock then
  begin
    ApplyTargets(EffectiveText, True);
  end;

  var LChanged := False;
  AdvancePhases(LChanged);

  if LChanged then
  begin
    Invalidate;
  end;

  var LStillAnimating := AnyAnimating;
  if LWasAnimating and not LStillAnimating and Assigned(FOnFlipDone) then
  begin
    FOnFlipDone(Self);
  end;

  if not LStillAnimating and not FAutoClock then
  begin
    FTimer.Enabled := False;
  end;
end;

procedure TFlapDisplay.DrawFace(const AMetrics: TFlapMetrics; AX, AY: Integer; AChar: Char);
begin
  var LTile := Rect(AX, AY, AX + AMetrics.TileW, AY + AMetrics.TileH);
  var LMid := AY + AMetrics.TileH div 2;

  // 아래색으로 둥근 타일 전체를 채운다.
  D2D.FillRoundRect(LTile, AMetrics.Corner, AMetrics.PanelBottom);

  // 나머지는 둥근 클립 안에서 — 윗절반 윗색, 글리프, seam, 베벨, 엣지.
  D2D.PushLayer(LTile, AMetrics.Corner);
  try
    D2D.FillRect(Rect(AX, AY, AX + AMetrics.TileW, LMid), AMetrics.PanelTop);

    // 콜론(:)은 폰트 글리프에 의존하지 않고 seam 을 기준으로 대칭인 두 점으로 직접 그린다.
    // (아래 seam/베벨을 모두 그린 뒤 마지막에 그려 두 점의 색을 균일하게 유지한다.)
    if (AChar <> ' ') and (AChar <> ':') then
    begin
      D2D.SetFont(AMetrics.FontName, AMetrics.FontSize, True);
      // 숫자를 타일 박스에 중앙 정렬하되, seam(타일 중앙)이 숫자 허리를 지나도록 위로 살짝
      // 올린다. DrawTextRect 는 줄 상자를 세로 중앙에 놓는데, 숫자 잉크는 descent(빈 하단)만큼
      // 아래로 치우쳐 허리가 seam 아래로 내려가므로, 박스를 잉크 치우침만큼 위로 이동해 보정한다.
      var LNudge := Round(AMetrics.TileH * 0.08);
      var LTextRect := Rect(AX, AY - LNudge, AX + AMetrics.TileW, AY + AMetrics.TileH - LNudge);
      D2D.DrawTextRect(LTextRect, string(AChar), taCenter, AMetrics.Glyph, 1.0, 0, False);
    end;

    // 가운데 분리선.
    D2D.FillRect(Rect(AX, LMid - AMetrics.SeamH div 2, AX + AMetrics.TileW, LMid - AMetrics.SeamH div 2 + AMetrics.SeamH), AMetrics.Seam);

    // 입체감: 상단 베벨 + seam 바로 아래 하이라이트(반투명 흰).
    var LBevelH := Max(1, Round(AMetrics.TileH * 0.03));
    D2D.FillRect(Rect(AX, AY, AX + AMetrics.TileW, AY + LBevelH), AMetrics.Bevel, 0.19);
    D2D.FillRect(Rect(AX, LMid + AMetrics.SeamH div 2, AX + AMetrics.TileW, LMid + AMetrics.SeamH div 2 + Max(1, Round(AMetrics.TileH * 0.025))), AMetrics.Bevel, 0.19);

    // 하단 엣지(반투명 검정 그림자).
    var LEdgeH := Max(1, Round(AMetrics.TileH * 0.035));
    D2D.FillRect(Rect(AX, AY + AMetrics.TileH - LEdgeH, AX + AMetrics.TileW, AY + AMetrics.TileH), AMetrics.Edge, 0.31);

    // 콜론(:) — seam 위아래로 대칭인 두 점을 균일한 glyph 색으로 마지막에 그린다.
    if AChar = ':' then
    begin
      var LDotR := Max(2, Round(AMetrics.TileW * 0.09));
      var LDotOff := Round(AMetrics.TileH * 0.16);
      var LDotCX := AX + AMetrics.TileW div 2;
      D2D.FillCircle(LDotCX, LMid - LDotOff, LDotR, AMetrics.Glyph);
      D2D.FillCircle(LDotCX, LMid + LDotOff, LDotR, AMetrics.Glyph);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TFlapDisplay.DrawTile(const AMetrics: TFlapMetrics; AX, AY: Integer; const ACur, ANext: Char; APhase: Single);
begin
  var LMid := AY + AMetrics.TileH div 2;

  if APhase <= 0 then
  begin
    DrawFace(AMetrics, AX, AY, ACur);
    Exit;
  end;

  // 정적 배경 — 윗절반엔 새 문자, 아랫절반엔 현재 문자.
  D2D.PushClip(Rect(AX, AY, AX + AMetrics.TileW, LMid));
  try
    DrawFace(AMetrics, AX, AY, ANext);
  finally
    D2D.PopClip;
  end;

  D2D.PushClip(Rect(AX, LMid, AX + AMetrics.TileW, AY + AMetrics.TileH));
  try
    DrawFace(AMetrics, AX, AY, ACur);
  finally
    D2D.PopClip;
  end;

  // 접히는 플랩 — seam(y=LMid) 기준 세로 압축 + 그늘 오버레이.
  if APhase < 0.5 then
  begin
    var LScale: Single := Max(0.0, Cos(APhase * Pi));
    D2D.PushClip(Rect(AX, AY, AX + AMetrics.TileW, LMid));
    try
      D2D.PushTransform(TD2D1Matrix3x2F.Scale(1, LScale, D2D1PointF(0, LMid)));
      try
        DrawFace(AMetrics, AX, AY, ACur);
        var LShadeA: Single := (APhase / 0.5) * 0.65;
        D2D.FillRect(Rect(AX, AY, AX + AMetrics.TileW, LMid), clBlack, LShadeA);
      finally
        D2D.PopTransform;
      end;
    finally
      D2D.PopClip;
    end;
  end
  else
  begin
    var LScale: Single := Max(0.0, Cos((1 - APhase) * Pi));
    D2D.PushClip(Rect(AX, LMid, AX + AMetrics.TileW, AY + AMetrics.TileH));
    try
      D2D.PushTransform(TD2D1Matrix3x2F.Scale(1, LScale, D2D1PointF(0, LMid)));
      try
        DrawFace(AMetrics, AX, AY, ANext);
        var LShadeA: Single := (1 - (APhase - 0.5) / 0.5) * 0.65;
        D2D.FillRect(Rect(AX, LMid, AX + AMetrics.TileW, AY + AMetrics.TileH), clBlack, LShadeA);
      finally
        D2D.PopTransform;
      end;
    finally
      D2D.PopClip;
    end;
  end;
end;

function TFlapDisplay.EffectiveText: string;
begin
  if FAutoClock then
  begin
    // FormatDateTime 의 ':' 는 로케일 TimeSeparator 로 치환된다(예: '17.56.01').
    // 시계 모드는 항상 ':' 구분자를 쓰도록 로컬 서식 설정으로 강제한다.
    var LFmt := TFormatSettings.Create;
    LFmt.TimeSeparator := ':';
    Result := FormatDateTime(FTimeFormat, Now, LFmt);
    Exit;
  end;

  Result := Text;
  if FDigits > 0 then
  begin
    if Length(Result) > FDigits then
    begin
      Result := Copy(Result, 1, FDigits);
    end
    else
    begin
      while Length(Result) < FDigits do
      begin
        Result := Result + ' ';
      end;
    end;
  end;
end;

procedure TFlapDisplay.Loaded;
begin
  inherited;
  RebuildTiles;
end;

procedure TFlapDisplay.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // 테마 무관 고정 다크 보드 배경.
  D2D.Clear(CBOARD_BG);

  var LMetrics: TFlapMetrics;
  if not BuildMetrics(LMetrics) then
  begin
    Exit;
  end;

  var LTotalW := FCount * LMetrics.TileW + (FCount - 1) * LMetrics.Gap;
  var LX0 := (ClientWidth - LTotalW) div 2;
  var LY := (ClientHeight - LMetrics.TileH) div 2;

  for var I := 0 to FCount - 1 do
  begin
    var LX := LX0 + I * (LMetrics.TileW + LMetrics.Gap);
    DrawTile(LMetrics, LX, LY, FCur[I], FNext[I], FPhase[I]);
  end;
end;

procedure TFlapDisplay.RebuildTiles;
begin
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  var LAnimate := not (csDesigning in ComponentState) and HandleAllocated;
  ApplyTargets(EffectiveText, LAnimate);
end;

function TFlapDisplay.ResolveColor(AColor, AFallback: TColor): TColor;
begin
  if AColor = clNone then
  begin
    Result := AFallback;
  end
  else
  begin
    Result := AColor;
  end;
end;

procedure TFlapDisplay.ResizeTiles(ACount: Integer);
begin
  if ACount < 0 then
  begin
    ACount := 0;
  end;

  if ACount = FCount then
  begin
    Exit;
  end;

  var LOld := FCount;
  SetLength(FCur, ACount);
  SetLength(FNext, ACount);
  SetLength(FTarget, ACount);
  SetLength(FPhase, ACount);

  for var I := LOld to ACount - 1 do
  begin
    FCur[I] := ' ';
    FNext[I] := ' ';
    FTarget[I] := ' ';
    FPhase[I] := 0;
  end;

  FCount := ACount;
end;

procedure TFlapDisplay.SetAutoClock(const AValue: Boolean);
begin
  if AValue = FAutoClock then
  begin
    Exit;
  end;

  FAutoClock := AValue;
  RebuildTiles;
  UpdateTimerState;
end;

procedure TFlapDisplay.SetDigits(const AValue: Integer);
begin
  if AValue = FDigits then
  begin
    Exit;
  end;

  FDigits := AValue;
  RebuildTiles;
end;

procedure TFlapDisplay.SetEdgeColor(const AValue: TColor);
begin
  if AValue = FEdgeColor then
  begin
    Exit;
  end;

  FEdgeColor := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetFlapSet(const AValue: string);
begin
  if AValue = FFlapSet then
  begin
    Exit;
  end;

  FFlapSet := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetFlipDurationMs(const AValue: Integer);
begin
  if AValue = FFlipDurationMs then
  begin
    Exit;
  end;

  FFlipDurationMs := AValue;
end;

procedure TFlapDisplay.SetGlyphColor(const AValue: TColor);
begin
  if AValue = FGlyphColor then
  begin
    Exit;
  end;

  FGlyphColor := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetPanelBottomColor(const AValue: TColor);
begin
  if AValue = FPanelBottomColor then
  begin
    Exit;
  end;

  FPanelBottomColor := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetPanelTopColor(const AValue: TColor);
begin
  if AValue = FPanelTopColor then
  begin
    Exit;
  end;

  FPanelTopColor := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetRolling(const AValue: Boolean);
begin
  if AValue = FRolling then
  begin
    Exit;
  end;

  FRolling := AValue;
end;

procedure TFlapDisplay.SetSeamColor(const AValue: TColor);
begin
  if AValue = FSeamColor then
  begin
    Exit;
  end;

  FSeamColor := AValue;
  Invalidate;
end;

procedure TFlapDisplay.CaptionChanged;
begin
  inherited;

  var LUIANew := UIAValue;
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, LUIANew);
  FUIAValueLast := LUIANew;

  if not FAutoClock then
  begin
    RebuildTiles;
  end;
end;

procedure TFlapDisplay.SetTileGap(const AValue: Integer);
begin
  if AValue = FTileGap then
  begin
    Exit;
  end;

  FTileGap := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetTileHeight(const AValue: Integer);
begin
  if AValue = FTileHeight then
  begin
    Exit;
  end;

  FTileHeight := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetTileWidth(const AValue: Integer);
begin
  if AValue = FTileWidth then
  begin
    Exit;
  end;

  FTileWidth := AValue;
  Invalidate;
end;

procedure TFlapDisplay.SetTimeFormat(const AValue: string);
begin
  if AValue = FTimeFormat then
  begin
    Exit;
  end;

  FTimeFormat := AValue;
  if FAutoClock then
  begin
    RebuildTiles;
  end;
end;

function TFlapDisplay.StepChar(const ACur, ATarget: Char): Char;
begin
  if not FRolling then
  begin
    Result := ATarget;
    Exit;
  end;

  var LiCur := Pos(ACur, FFlapSet);
  var LiTgt := Pos(ATarget, FFlapSet);
  if (LiCur > 0) and (LiTgt > 0) then
  begin
    Result := FFlapSet[(LiCur mod Length(FFlapSet)) + 1];
  end
  else
  begin
    Result := ATarget;
  end;
end;

procedure TFlapDisplay.UpdateTimerState;
begin
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FAutoClock or AnyAnimating then
  begin
    FTimer.Enabled := True;
  end
  else
  begin
    FTimer.Enabled := False;
  end;
end;

function TFlapDisplay.UIARole: TUIARole;
begin
  Result := urText;
end;

function TFlapDisplay.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TFlapDisplay.UIAValue: string;
begin
  Result := EffectiveText;
end;

function TFlapDisplay.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TFlapDisplay.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TFlapDisplay.UIAInvoke;
begin
  // 표시 전용 — Invoke 미지원(no-op).
end;

function TFlapDisplay.UIAToggleState: TUIAToggle;
begin
  // Toggle 패턴 미지원 — 기본값.
  Result := utOff;
end;

procedure TFlapDisplay.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TFlapDisplay.UIAReadOnly: Boolean;
begin
  // 표시 전용 — 값은 읽기 전용.
  Result := True;
end;

procedure TFlapDisplay.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — Value 설정 미지원(no-op).
end;

function TFlapDisplay.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TFlapDisplay.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TFlapDisplay.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TFlapDisplay.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음(no-op).
end;

function TFlapDisplay.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TFlapDisplay.UIASelectSelf;
begin
  // 선택 항목형 아님(no-op).
end;

procedure TFlapDisplay.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

function TFlapDisplay.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TFlapDisplay.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TFlapDisplay.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TFlapDisplay.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원(no-op).
end;
{$ENDREGION}

{$REGION 'TFlapColors'}
constructor TFlapColors.Create(ADisplay: TFlapDisplay);
begin
  inherited Create(ADisplay);
  FDisp := ADisplay;
end;

function TFlapColors.GetEdge: TColor;
begin
  Result := FDisp.FEdgeColor;
end;

function TFlapColors.GetGlyph: TColor;
begin
  Result := FDisp.FGlyphColor;
end;

function TFlapColors.GetPanelBottom: TColor;
begin
  Result := FDisp.FPanelBottomColor;
end;

function TFlapColors.GetPanelTop: TColor;
begin
  Result := FDisp.FPanelTopColor;
end;

function TFlapColors.GetSeam: TColor;
begin
  Result := FDisp.FSeamColor;
end;

procedure TFlapColors.SetEdge(const AValue: TColor);
begin
  FDisp.SetEdgeColor(AValue);
end;

procedure TFlapColors.SetGlyph(const AValue: TColor);
begin
  FDisp.SetGlyphColor(AValue);
end;

procedure TFlapColors.SetPanelBottom(const AValue: TColor);
begin
  FDisp.SetPanelBottomColor(AValue);
end;

procedure TFlapColors.SetPanelTop(const AValue: TColor);
begin
  FDisp.SetPanelTopColor(AValue);
end;

procedure TFlapColors.SetSeam(const AValue: TColor);
begin
  FDisp.SetSeamColor(AValue);
end;
{$ENDREGION}

{$REGION 'TFlapTiles'}
constructor TFlapTiles.Create(ADisplay: TFlapDisplay);
begin
  inherited Create(ADisplay);
  FDisp := ADisplay;
end;

function TFlapTiles.GetGap: Integer;
begin
  Result := FDisp.FTileGap;
end;

function TFlapTiles.GetHeight: Integer;
begin
  Result := FDisp.FTileHeight;
end;

function TFlapTiles.GetWidth: Integer;
begin
  Result := FDisp.FTileWidth;
end;

procedure TFlapTiles.SetGap(const AValue: Integer);
begin
  FDisp.SetTileGap(AValue);
end;

procedure TFlapTiles.SetHeight(const AValue: Integer);
begin
  FDisp.SetTileHeight(AValue);
end;

procedure TFlapTiles.SetWidth(const AValue: Integer);
begin
  FDisp.SetTileWidth(AValue);
end;
{$ENDREGION}

end.
