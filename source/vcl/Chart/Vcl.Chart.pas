/// <summary>TChart — figure 를 호스팅하는 VCL 차트 컨트롤.
/// Paint 에서 D2D DC 캔버스를 바인딩해 파이프라인을 실행한다. Figure 대입은 소유권 이전.
/// 마우스 휠 줌·드래그 팬·더블클릭 리셋(autorange) 인터랙션 지원.</summary>
unit Vcl.Chart;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Graphics,
  Vcl.Clipbrd,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Core.Json,
  Vcl.Chart.Interaction,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Svg,
  Vcl.Chart.Render.Pipeline,
  Vcl.Chart.Render.Pipeline3D;
{$ENDREGION}

type
  /// <summary>
  ///   차트 컨트롤. 생성 시 빈 figure 를 가지며, Figure 대입은 소유권 이전
  ///   (기존 figure 는 해제). 공유가 필요하면 호출자가 복제해서 넘긴다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TChart = class(TCustomControl, IAccessibleControl, IViewTarget, IEditTarget, IExportTarget)
  private
    FAnimPhase: Single;
    FAnimTimer: TTimer;
    FRevealPhase: Single;   // 로드 reveal 진행률(1=완료)
    FOffscreen: TD2DBitmapCanvas;
    FFigure: TChartFigure;
    FEmphasisIdx: Integer;
    FHoverIdx: Integer;
    FHoverTrace: TChartTrace;
    FDragIdx: Integer;      // 드래그 중인 점 인덱스(-1=없음)
    FDragTrace: TChartTrace;   // 드래그 중인 트레이스
    { 그리기 모드에서 마지막으로 점을 더한 트레이스와 시각 — 더블클릭의 첫 클릭이 더한 점을 걷어 낸다. }
    FDrawLastTrace: TChartTrace;
    FDrawLastTick: UInt64;
    FInteractive: Boolean;
    FLastInfo: TChartPlotInfo;
    FPanLast: TPoint;
    FPanning: Boolean;
    FSlideMode: Integer;    // 0=없음 1=창이동 2=좌핸들 3=우핸들
    FSlideStartX: Integer;
    FSlideStartLo: Double;
    FSlideStartHi: Double;
    FShowTooltip: Boolean;
    FThemeColors: Boolean;
    FFigureJson: TStrings;
    FOnViewChanged: TNotifyEvent;
    /// <summary>현재 Vcl.Themes 색을 Figure.Layout 에 매핑한다. 생성·테마 변경·ThemeColors 를 켤 때 호출.</summary>
    /// <remarks>주의: Figure 를 갈아 끼울 때는 부르지 않는다 — 새 figure 가 들고 온 배경·축 색(JSON 의
    ///   <c>backgroundColor</c> 등)을 지우지 않기 위해서다. 테마 색을 입히려면 대입 뒤 ThemeColors 를 껐다 켠다.</remarks>
    procedure ApplyThemeToLayout;
    /// <summary>호버·드래그가 가리키는 트레이스가 아직 figure 에 있는지 보고, 없으면 그 상태를 지운다.</summary>
    procedure DropStaleTraceRefs;
    procedure SetThemeColors(AValue: Boolean);
    procedure DoViewChanged;
    procedure SetFigure(AValue: TChartFigure);
    procedure SetFigureJson(AValue: TStrings);
    procedure FigureJsonChanged(ASender: TObject);
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    function  DeviceToLogical(AValue: Integer): Integer;
    function  PixelToDomainX(APx: Single; ATopAxis: Boolean = False): Double;
    function  PixelToDomainY(APy: Single; ARightAxis: Boolean = False): Double;
    function  DomainToPixelX(AValue: Double; ATopAxis: Boolean = False): Single;
    function  DomainToPixelY(AValue: Double; ARightAxis: Boolean = False): Single;
    procedure ApplyRangeX(const ARange: TChartRange);
    procedure ApplyRangeY(const ARange: TChartRange);
    procedure UpdateHover(AX, AY: Integer);
    procedure UpdateEmphasis(AX, AY: Integer);
    procedure DrawTooltip(const ACanvas: TCanvasBase);
    procedure AnimTick(ASender: TObject);
    procedure UpdateAnimation;
    procedure RenderToCanvas(const ACanvas: TCanvasBase; ALogW, ALogH: Single);
  protected
    /// <summary>테마가 바뀌면 Layout 의 '감싸는' 색(배경·축·격자·라벨)을 다시 매핑하고 재그린다.
    ///   데이터 계열 색(Colorway)은 건드리지 않는다 — 계열 구분은 테마가 아니라 데이터 표현이다.</summary>
    procedure ThemeChanged; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure DblClick; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;


    { IAccessibleControl — 차트는 UIA 상 '이미지'다. 스크린리더가 픽셀을 읽을 수는 없으므로,
      제목과 계열 구성을 Name/Value 로 노출해 "무엇을 보여주는 그림인지" 를 전달한다.
      데이터 점 하나하나를 자식 요소로 펼치지는 않는다 — 수천 점짜리 트레이스에서
      UIA 트리가 폭발하고, 스크린리더 탐색이 사실상 불가능해지기 때문이다. }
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

    /// <summary>현재 보기를 데이터 전체로 리셋(autorange 복원) 후 다시 그린다.</summary>
    procedure ResetView;
    /// <summary>보기 명령을 할 수 있는가(IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>보기 명령을 수행한다(IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    // IEditTarget — 복사만 한다(읽기 전용 표시). 나머지는 False 라 그 액션이 흐려진다.
    /// <summary>False — 잘라낼 수 없다.</summary>
    function  CanCut: Boolean;
    /// <summary>복사할 것이 있으면 True.</summary>
    function  CanCopy: Boolean;
    /// <summary>False — 붙여넣을 수 없다.</summary>
    function  CanPaste: Boolean;
    /// <summary>False — 지울 수 없다.</summary>
    function  CanDelete: Boolean;
    /// <summary>False — 전체 선택이 없다.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>아무것도 하지 않는다.</summary>
    procedure EditCut;
    /// <summary>복사한다.</summary>
    procedure EditCopy;
    /// <summary>아무것도 하지 않는다.</summary>
    procedure EditPaste;
    /// <summary>아무것도 하지 않는다.</summary>
    procedure EditDelete;
    /// <summary>아무것도 하지 않는다.</summary>
    procedure EditSelectAll;

    /// <summary>
    ///   X 가시 범위(뷰포트)를 [AMin, AMax] 로 설정(AutoRange=False)하고 다시 그린다.
    ///   범주 축이면 데이터 도메인 [-0.5, N-0.5] 으로 자동 클램프된다.
    /// </summary>
    procedure SetViewRangeX(AMin, AMax: Double);
    /// <summary>X 축을 AutoRange(전체 표시)로 되돌리고 다시 그린다.</summary>
    procedure SetViewAutoX;
    /// <summary>현재 X 가시 범위. AutoRange 면 마지막 렌더의 실제 범위를 반환.</summary>
    function ViewRangeX: TChartRange;
    /// <summary>X 범주 축의 범주 개수(범주 축이 아니면 0).</summary>
    function CategoryCountX: Integer;

    /// <summary>figure 가 3D 트레이스를 포함하는지(3D 파이프라인으로 렌더되는지).</summary>
    function Is3DScene: Boolean;

    /// <summary>현재 figure 를 PNG 파일로 저장한다. 애니메이션·강조·reveal 은 정지 상태(완료)로 렌더된다.</summary>
    /// <param name="APath">저장할 PNG 파일 경로.</param>
    /// <param name="AScale">해상도 배율(기본 1.0) — 1보다 크면 더 높은 해상도의 PNG 를 만든다.</param>
    procedure SaveToPng(const APath: string; AScale: Single = 1.0);
    /// <summary>현재 figure 를 비트맵으로 렌더해 클립보드에 복사한다. 애니메이션·강조·reveal 은 정지 상태로 렌더된다.</summary>
    /// <param name="AScale">해상도 배율(기본 1.0) — 1보다 크면 더 높은 해상도로 렌더 후 복사한다.</param>
    procedure CopyToClipboard(AScale: Single = 1.0);
    /// <summary>현재 figure 를 SVG 파일로 저장한다(벡터, 해상도 독립). 애니메이션·강조·reveal 은 정지 상태로 렌더된다.</summary>
    /// <param name="APath">저장할 SVG 파일 경로.</param>
    procedure SaveToSvg(const APath: string);
    /// <summary>이 형식으로 내보낼 수 있는가(IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>파일로 내보낸다(IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);

    /// <summary>차트 명세(모델 객체). 대입 시 소유권이 컨트롤로 이전되고 다시 그린다.
    /// 코드 전용 — DFM/Object Inspector 에는 노출되지 않는다(SSOT 는 FigureJson).</summary>
    property Figure: TChartFigure read FFigure write SetFigure;

  published
    /// <summary>
    ///   디자인타임 Plotly/ECharts option JSON — 설정 시 파싱해 Figure 로 표시(디자이너 미리보기).
    ///   DFM 에는 이 JSON 문자열만 저장된다(SSOT 유지).
    /// </summary>
    property FigureJson: TStrings read FFigureJson write SetFigureJson;

    /// <summary>휠 줌·드래그 팬·더블클릭 리셋 활성 (기본 True).</summary>
    property Interactive: Boolean read FInteractive write FInteractive default True;
    /// <summary>마우스 hover 시 최근접 점 강조+툴팁 (기본 True).</summary>
    property ShowTooltip: Boolean read FShowTooltip write FShowTooltip default True;
    /// <summary>
    ///   차트를 <b>감싸는</b> 색(배경·축·격자·라벨·제목·범례)을 현재 Vcl.Themes 에서 가져올지 여부 (기본 True).
    ///   테마가 바뀌면 자동으로 다시 매핑된다.
    ///   <para>주의: <b>figure 가 자기 색을 들고 오는 경우 False 로 둘 것</b> — True 이면 테마 적용이
    ///   Layout 의 해당 색들을 덮어쓰므로, JSON/코드로 지정한 <c>paper_bgcolor</c> 같은 값이 사라진다.
    ///   데이터 계열 색(<c>Colorway</c>)은 이 속성과 무관하게 <b>절대 건드리지 않는다</b>.</para>
    /// </summary>
    property ThemeColors: Boolean read FThemeColors write SetThemeColors default True;

    // 표준 레이아웃·외관 속성(디자이너 노출)
    property Align;
    property Anchors;
    property Color;
    property Constraints;
    property Cursor;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property Visible;

    /// <summary>드래그 팬·휠 줌으로 가시 범위가 바뀐 직후 발생(스크롤바 동기화용).</summary>
    property OnViewChanged: TNotifyEvent read FOnViewChanged write FOnViewChanged;

    // 표준 입력 이벤트(디자이너 노출) — 모든 마우스/키 override 가 inherited 를 호출하므로 발생함
    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnResize;
  end;

/// <summary>축 종류를 따르는 휠 줌 — 로그 축은 log10 공간에서 피벗을 고정해 당기고 민다.</summary>
/// <remarks>주의: 로그 축을 선형으로 줌하면 축소 한 번에 최솟값이 0 이하로 내려가 그림이 통째로 사라진다.</remarks>
function CPZoomAxisRange(const ARange: TChartRange; APivot, AFactor: Double;
  AType: TChartAxisType): TChartRange;
/// <summary>축 종류를 따르는 팬 — AFrom 에 있던 값이 ATo 로 가도록 옮긴다(로그 축은 비율로).</summary>
function CPPanAxisRange(const ARange: TChartRange; AFrom, ATo: Double;
  AType: TChartAxisType): TChartRange;
/// <summary>dataZoom 슬라이더 끌기 — 시작 창 [ALo, AHi](%)를 ADeltaPct 만큼 옮기거나(AMode=1) 왼쪽(2)·오른쪽(3)
/// 핸들을 움직인 새 창. 결과는 언제나 0..100 안이고, 핸들로 줄일 때는 폭 2% 를 남긴다.</summary>
/// <remarks>주의: 시작 창이 이미 범위를 벗어나 있어도(JSON 의 start/end) 0..100 으로 접는다. 창이 2% 보다 좁은 채
///   끝에 붙어 있으면 핸들 한계가 범위 밖이 되는데, EnsureRange 로 자르면 음수 시작·100 넘는 끝이 나온다.</remarks>
function CPSlideZoomWindow(AMode: Integer; ALo, AHi, ADeltaPct: Double): TChartRange;

implementation

{$REGION 'uses'}
uses
  // FigureJson 은 ECharts option JSON 을 받는 계약 — 정적 링크(-U)에서도 어댑터의
  // GCPOptionParser 배선(initialization)이 dead-strip 되지 않도록 여기서 링크를 보장한다.
  Vcl.Chart.Adapter.ECharts,
  // the trace renderers register themselves in their initialization: a program that uses only TChart (a form
  // with one dropped on it) had none linked, and every figure drew empty
  Vcl.Chart.Traces.All;
{$ENDREGION}

{$REGION 'TChart'}
constructor TChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  Width := 400;
  Height := 300;
  FInteractive := True;
  FShowTooltip := True;
  FThemeColors := True;
  FHoverIdx := -1;
  FEmphasisIdx := -1;
  FDragIdx := -1;
  FRevealPhase := 1;
  // FOffscreen 은 Paint 에서 클라이언트 크기에 맞춰 lazy 생성
  FFigure := TChartFigure.Create;
  FFigureJson := TStringList.Create;
  TStringList(FFigureJson).OnChange := FigureJsonChanged;

  FAnimTimer := TTimer.Create(Self);
  FAnimTimer.Enabled := False;
  FAnimTimer.Interval := 33;   // ~30fps
  FAnimTimer.OnTimer := AnimTick;

  { 생성 직후 현재 테마를 반영한다 — 이후 변경은 IThemeObserver(ThemeChanged) 로 들어온다. }
  ApplyThemeToLayout;
end;

destructor TChart.Destroy;
begin
  FreeAndNil(FAnimTimer);
  FreeAndNil(FFigureJson);
  FreeAndNil(FFigure);
  FreeAndNil(FOffscreen);
  inherited;
end;

// 애니메이션 트레이스(effectscatter 등) 존재 시 타이머 on
procedure TChart.UpdateAnimation;
begin
  var LCycle := False;   // effectScatter 등 순환 애니메이션
  if FFigure <> nil then
  begin
    for var LTrace in FFigure.Data do
    begin
      if TChartTraceRegistry.HasTrait(LTrace.TraceType, cptCycleAnimation) then
      begin
        LCycle := True;
        Break;
      end;
    end;
  end;

  // 순환 애니메이션이 있거나, 로드 reveal 이 진행 중이면 타이머를 돌린다.
  if Assigned(FAnimTimer) then
  begin
    FAnimTimer.Enabled := LCycle or (FRevealPhase < 1);
  end;
end;

{$REGION 'TChart — IAccessibleControl'}
function TChart.UIARole: TUIARole;
begin
  { 차트는 '그려진 정보'다 — UIA 표준도 차트를 Image 로 매핑하고 설명은 Name 에 싣는다. }
  Result := urImage;
end;

function TChart.UIAName: string;
begin
  if Assigned(FFigure) and (Trim(FFigure.Layout.Title) <> '') then
  begin
    Result := FFigure.Layout.Title;
  end
  else
  begin
    Result := Hint;
  end;

  if Trim(Result) = '' then
  begin
    Result := '차트';
  end;
end;

function TChart.UIAValue: string;
begin
  { 계열 구성 요약 — 스크린리더가 "무엇이 몇 개 그려져 있는지" 를 읽어줄 수 있게 한다. }
  Result := '';
  if not Assigned(FFigure) then
  begin
    Exit;
  end;

  var LNames := TStringList.Create;
  try
    for var I := 0 to FFigure.Data.Count - 1 do
    begin
      var LTrace := FFigure.Data[I];
      if not Assigned(LTrace) then
      begin
        Continue;
      end;

      var LName := Trim(LTrace.Name);
      if LName = '' then
      begin
        LName := Format('계열 %d', [I + 1]);
      end;

      LNames.Add(LName);
    end;

    if LNames.Count = 0 then
    begin
      Result := '데이터 없음';
      Exit;
    end;

    Result := Format('%d개 계열: %s', [LNames.Count, String.Join(', ', LNames.ToStringArray)]);
  finally
    LNames.Free;
  end;
end;

function TChart.UIAPatterns: TUIAPatterns;
begin
  { 읽기 전용 그림 — Invoke/Toggle/Value 편집 어느 것도 지원하지 않는다.
    휠 줌·드래그 팬은 마우스 전용 편의이지 UIA 패턴으로 노출할 의미 단위가 아니다. }
  Result := [];
end;

function TChart.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TChart.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TChart.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TChart.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TChart.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TChart.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TChart.UIAElements: TUIAElements;
begin
  { 데이터 점을 자식 요소로 펼치지 않는다(선언부 주석 참조). }
  Result := nil;
end;

procedure TChart.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TChart.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TChart.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음 — 무동작.
end;

function TChart.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TChart.UIASelectSelf;
begin
  // 선택 개념 없음 — 무동작.
end;

procedure TChart.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

function TChart.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TChart.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TChart.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TChart.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;
{$ENDREGION}

procedure TChart.ApplyThemeToLayout;
begin
  if (not FThemeColors) or (not Assigned(FFigure)) then
  begin
    Exit;
  end;

  { TColor(테마) → TColorArgb(차트) 변환은 SCToArgb 가 유일한 경계다 — 시스템 색 해석과
    바이트 순서 스왑을 여기서만 처리한다(Vcl.Canvas 의 색 모델 주석 참조). }
  var LLayout := FFigure.Layout;
  LLayout.PaperColor := SCToArgb(Theme('chart.paper.bg'));
  LLayout.PlotColor := SCToArgb(Theme('chart.plot.bg'));
  LLayout.AxisColor := SCToArgb(Theme('chart.axis'));
  LLayout.GridColor := SCToArgb(Theme('chart.grid'));
  LLayout.LabelColor := SCToArgb(Theme('chart.label'));
  LLayout.TitleColor := SCToArgb(Theme('chart.title'));
  LLayout.SubtitleColor := SCToArgb(Theme('chart.subtitle'));
  LLayout.BorderColor := SCToArgb(Theme('chart.border'));
  LLayout.LegendColor := SCToArgb(Theme('chart.legend.fg'));
  LLayout.LegendBorderColor := SCToArgb(Theme('chart.legend.border'));
end;

procedure TChart.SetThemeColors(AValue: Boolean);
begin
  if FThemeColors = AValue then
  begin
    Exit;
  end;

  FThemeColors := AValue;
  { True 로 켜는 순간에만 다시 매핑한다. False 로 끌 때는 이미 칠해진 색을 그대로 둔다 —
    끄는 행위가 색을 되돌린다는 뜻은 아니기 때문이다(원래 색을 알고 있지도 않다). }
  ApplyThemeToLayout;
  Invalidate;
end;

procedure TChart.ThemeChanged;
begin
  inherited;
  ApplyThemeToLayout;
  Invalidate;
end;

procedure TChart.AnimTick(ASender: TObject);
begin
  FAnimPhase := FAnimPhase + 0.025;
  if FAnimPhase >= 1 then
  begin
    FAnimPhase := FAnimPhase - 1;
  end;

  // 로드 reveal 진행(약 0.7초에 완료). 완료되면 타이머 중지 재평가.
  if FRevealPhase < 1 then
  begin
    FRevealPhase := FRevealPhase + 0.05;
    if FRevealPhase > 1 then
    begin
      FRevealPhase := 1;
    end;

    if FRevealPhase >= 1 then
    begin
      UpdateAnimation;   // reveal 완료 → 순환 애니메이션 없으면 타이머 off
    end;
  end;

  Invalidate;
end;

procedure TChart.SetFigureJson(AValue: TStrings);
begin
  FFigureJson.Assign(AValue);   // OnChange 가 FigureJsonChanged 호출
end;

procedure TChart.FigureJsonChanged(ASender: TObject);
begin
  var LText := Trim(FFigureJson.Text);
  if LText = '' then
  begin
    Exit;
  end;

  // 파싱 실패 시 기존 figure 유지 (디자이너에서 입력 중 깨진 JSON 방어)
  var LFig := TChartJson.FromJson(LText);
  if LFig.Data.Count > 0 then
  begin
    SetFigure(LFig);
  end
  else
  begin
    LFig.Free;
  end;
end;

procedure TChart.SetFigure(AValue: TChartFigure);
begin
  if AValue = FFigure then
  begin
    Exit;
  end;

  // 기존 figure(및 소유 트레이스) 해제 전에 이를 가리키는 상태를 반드시 리셋 —
  // 안 하면 다음 Paint 의 DrawTooltip/MouseMove 가 해제된 트레이스를 역참조(UAF).
  FHoverTrace := nil;
  FHoverIdx := -1;
  FEmphasisIdx := -1;
  FDragTrace := nil;
  FDragIdx := -1;
  FDrawLastTrace := nil;
  FLastInfo.Valid := False;
  { 누르고 있던 드래그(팬·슬라이더)도 접는다 — 남기면 손을 떼기 전 움직임이 새 figure 의 범위·DataZoom 을 바꾼다. }
  FPanning := False;
  FSlideMode := 0;

  FreeAndNil(FFigure);
  FFigure := AValue;
  // 새 figure 로드 시 애니메이션이 켜져 있으면 reveal 을 처음부터 재생.
  if (FFigure <> nil) and FFigure.Layout.Animation then
  begin
    FRevealPhase := 0;
  end
  else
  begin
    FRevealPhase := 1;
  end;

  UpdateAnimation;
  Invalidate;
end;

function IsLogRange(const ARange: TChartRange; AType: TChartAxisType): Boolean;
begin
  Result := (AType = cpatLog) and (ARange.Min > 0) and (ARange.Max > 0);
end;

function CPZoomAxisRange(const ARange: TChartRange; APivot, AFactor: Double;
  AType: TChartAxisType): TChartRange;
begin
  if not (IsLogRange(ARange, AType) and (APivot > 0)) then
  begin
    Exit(CPZoomRange(ARange, APivot, AFactor));
  end;

  var LP := Log10(APivot);
  Result.Min := Power(10, LP + (Log10(ARange.Min) - LP) * AFactor);
  Result.Max := Power(10, LP + (Log10(ARange.Max) - LP) * AFactor);
end;

function CPPanAxisRange(const ARange: TChartRange; AFrom, ATo: Double;
  AType: TChartAxisType): TChartRange;
begin
  if not (IsLogRange(ARange, AType) and (AFrom > 0) and (ATo > 0)) then
  begin
    Exit(CPPanRange(ARange, AFrom - ATo));
  end;

  var LRatio := AFrom / ATo;
  Result.Min := ARange.Min * LRatio;
  Result.Max := ARange.Max * LRatio;
end;

function CPSlideZoomWindow(AMode: Integer; ALo, AHi, ADeltaPct: Double): TChartRange;
const
  MIN_WIDTH = 2;
begin
  var LLo := EnsureRange(Min(ALo, AHi), 0.0, 100.0);
  var LHi := EnsureRange(Max(ALo, AHi), 0.0, 100.0);
  case AMode of
    1:
      begin
        var LW := LHi - LLo;
        LLo := EnsureRange(LLo + ADeltaPct, 0.0, 100 - LW);
        LHi := LLo + LW;
      end;

    2:
      begin
        LLo := Max(0.0, Min(LLo + ADeltaPct, LHi - MIN_WIDTH));
      end;

    3:
      begin
        LHi := Min(100.0, Max(LHi + ADeltaPct, LLo + MIN_WIDTH));
      end;
  end;

  Result.Min := LLo;
  Result.Max := LHi;
end;

procedure TChart.DropStaleTraceRefs;
begin
  { 주의: 앱이 Figure 를 그대로 두고 Data 를 비우고 다시 채우면(스트리밍 갱신) 호버·드래그 포인터가
    해제된 트레이스를 가리킨다 — 쓰기 전에 아직 figure 에 있는지 본다. }
  if (FHoverTrace <> nil) and ((FFigure = nil) or (FFigure.Data.IndexOf(FHoverTrace) < 0)) then
  begin
    FHoverTrace := nil;
    FHoverIdx := -1;
  end;

  if (FDragTrace <> nil) and ((FFigure = nil) or (FFigure.Data.IndexOf(FDragTrace) < 0)) then
  begin
    FDragTrace := nil;
    FDragIdx := -1;
  end;
end;

function TChart.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TChart.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  DropStaleTraceRefs;

  if (FFigure = nil) or (ClientWidth <= 0) or (ClientHeight <= 0) then
  begin
    ACanvas.FillRect(ClientRect, Color);
    Exit;
  end;

  // 오프스크린(WIC) 표면에 렌더한 뒤 GDI DC 로 blit.
  // ID2D1DCRenderTarget(화면 직접 렌더)은 PushAxisAlignedClip 내부의 fill(막대 등)이
  // 화면에 나오지 않는 문제가 있어, 검증된 오프스크린 경로로 그린 후 비트맵을 화면에 복사한다.
  // High-DPI: 표면은 디바이스 픽셀 크기 + CurrentPPI 를 렌더 타겟 DPI 로 — 파이프라인은
  // 96DPI 논리 좌표로 렌더하고 타겟이 확대(텍스트·선·마진 전부 선명 스케일, PerMonitorV2).
  // IsTargetValid=False = EndDraw 실패로 렌더 타겟이 폐기된 표면 — 재생성해야 복구된다
  // (안 하면 이후 모든 프레임이 no-op 으로 마지막 비트맵만 blit 되는 영구 정지).
  if (not Assigned(FOffscreen)) or (FOffscreen.BitmapWidth <> ClientWidth)
    or (FOffscreen.BitmapHeight <> ClientHeight) or (FOffscreen.Dpi <> CurrentPPI)
    or (not Assigned(FOffscreen.CurrentTarget)) then
  begin
    FreeAndNil(FOffscreen);
    try
      FOffscreen := TD2DBitmapCanvas.Create(ClientWidth, ClientHeight, CurrentPPI);
    except
      // D2D/WIC 표면 생성 실패(드라이버/리소스) — Paint 에서 예외를 전파하면 WM_PAINT 가
      // 무한 재시도된다. 배경만 칠하고 이번 프레임 렌더를 포기(다음 Paint 에서 재시도).
      on E: Exception do
      begin
        // 실패 지속 시 WM_PAINT 마다 재시도되므로 1회만 경고(로그 폭주 방지)
        CPWarnOnce('chart-offscreen', Format('차트 오프스크린 표면 생성 실패: %s: %s',
          [E.ClassName, E.Message]));
        ACanvas.FillRect(ClientRect, Color);
        Exit;
      end;
    end;
  end;

  // 파이프라인에 넘기는 렌더 크기는 논리(96DPI) 단위 — FLastInfo(히트테스트)도 논리 좌표가 된다
  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;

  if not FOffscreen.BeginDraw then
  begin
    // 타겟 무효(직전 EndDraw 실패 직후 등) — 이번 프레임은 배경만, 다음 Paint 에서 재생성 경로
    ACanvas.FillRect(ClientRect, Color);
    Exit;
  end;

  try
    if TChartPipeline3D.HasSceneTraces(FFigure) then
    begin
      TChartPipeline3D.Render(FFigure, FOffscreen, LLogW, LLogH);
      FLastInfo.Valid := False;   // 3D 는 2D hover/zoom 비대상
    end
    else
    begin
      FLastInfo := TChartPipeline.Render(FFigure, FOffscreen, LLogW, LLogH,
        FAnimPhase, FEmphasisIdx, FRevealPhase);
      if FShowTooltip and (FHoverTrace <> nil) and (FHoverIdx >= 0) then
      begin
        DrawTooltip(FOffscreen);
      end;
    end;
  finally
    FOffscreen.EndDraw;
  end;

  { the surface onto the control's frame: the platform's controls draw in the D2D frame their parent opens (a
    windowless control has no DC of its own to blit to - SC's BlitToDC(Canvas.Handle) drew nothing) }
  var LPixels: TArray<Cardinal>;
  SetLength(LPixels, FOffscreen.BitmapWidth * FOffscreen.BitmapHeight);
  if not FOffscreen.CopyPixelsTo(PByte(LPixels), FOffscreen.BitmapWidth * 4) then
  begin
    Exit;
  end;

  var LBitmap := ACanvas.CreateBitmapFromBuffer(@LPixels[0], FOffscreen.BitmapWidth, FOffscreen.BitmapHeight);
  if LBitmap <> nil then
  begin
    ACanvas.DrawBitmap(LBitmap, ClientRect, 1.0, bqNearest);
  end;
end;

/// <summary>Paint 와 동일한 3D/2D 파이프라인 분기를 수행하되, export 용으로 정지 상태(애니메이션
/// 완료·강조 없음·reveal 완료)로 렌더한다. 툴팁은 export 대상이 아니므로 그리지 않는다.</summary>
procedure TChart.RenderToCanvas(const ACanvas: TCanvasBase; ALogW, ALogH: Single);
begin
  if TChartPipeline3D.HasSceneTraces(FFigure) then
  begin
    TChartPipeline3D.Render(FFigure, ACanvas, ALogW, ALogH);
  end
  else
  begin
    TChartPipeline.Render(FFigure, ACanvas, ALogW, ALogH, 0, -1, 1.0);
  end;
end;

/// <summary>현재 figure 를 PNG 파일로 저장한다.</summary>
procedure TChart.SaveToPng(const APath: string; AScale: Single);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;
  var LPxW := Round(ClientWidth * AScale);
  var LPxH := Round(ClientHeight * AScale);
  var LDpi := CurrentPPI * AScale;

  var LOff := TD2DBitmapCanvas.Create(LPxW, LPxH, LDpi);
  try
    LOff.BeginDraw;
    try
      RenderToCanvas(LOff, LLogW, LLogH);
    finally
      LOff.EndDraw;
    end;

    LOff.SaveToPng(APath);
  finally
    LOff.Free;
  end;
end;

/// <summary>현재 figure 를 비트맵으로 렌더해 클립보드에 복사한다.</summary>
procedure TChart.CopyToClipboard(AScale: Single);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;
  var LPxW := Round(ClientWidth * AScale);
  var LPxH := Round(ClientHeight * AScale);
  var LDpi := CurrentPPI * AScale;

  var LOff := TD2DBitmapCanvas.Create(LPxW, LPxH, LDpi);
  try
    LOff.BeginDraw;
    try
      RenderToCanvas(LOff, LLogW, LLogH);
    finally
      LOff.EndDraw;
    end;

    var LBmp := TBitmap.Create;
    try
      LBmp.PixelFormat := pf32bit;
      LBmp.SetSize(LPxW, LPxH);
      LOff.BlitToDC(LBmp.Canvas.Handle);
      Vcl.Clipbrd.Clipboard.Assign(LBmp);
    finally
      LBmp.Free;
    end;
  finally
    LOff.Free;
  end;
end;

/// <summary>현재 figure 를 SVG 파일로 저장한다(논리 96DPI 좌표 — 벡터, 해상도 독립).</summary>
procedure TChart.SaveToSvg(const APath: string);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  var LLogW: Single := ClientWidth * 96 / CurrentPPI;
  var LLogH: Single := ClientHeight * 96 / CurrentPPI;

  var LSvg := TSvgCanvas.Create(Round(LLogW), Round(LLogH));
  try
    LSvg.BeginDraw;
    try
      RenderToCanvas(LSvg, LLogW, LLogH);
    finally
      LSvg.EndDraw;
    end;

    LSvg.SaveToFile(APath);
  finally
    LSvg.Free;
  end;
end;

type
  /// <summary>도메인→픽셀 변환 사전계산 — 핫루프(호버/강조/드래그 탐색)가 트레이스당 1회
  /// 구성해 포인트 루프의 축 선택 분기·Log10 재계산을 제거한다. 로그축의 비양수 값은
  /// NaN 반환 — 렌더(TChartLogScale.Map)와 동일 의미로, 그려지지 않은 점은 히트 대상이 아니다.</summary>
  TChartAxisXform = record
    IsLog: Boolean;
    Base: Double;      // 선형: Min / 로그: Log10(Min)
    InvSpan: Double;   // 1/스팬(로그는 로그 스팬). 퇴화 도메인이면 0.
    PxBase: Single;
    PxSpan: Single;    // Y 축은 음수(아래→위 반전)
    function Apply(AValue: Double): Single;
  end;

function TChartAxisXform.Apply(AValue: Double): Single;
begin
  if IsLog then
  begin
    if AValue <= 0 then
    begin
      Exit(NaN);   // 렌더와 동일 — 로그축의 비양수 점은 미렌더이므로 히트 제외
    end;

    Exit(PxBase + (Log10(AValue) - Base) * InvSpan * PxSpan);
  end;

  Result := PxBase + (AValue - Base) * InvSpan * PxSpan;
end;

// 축 도메인+픽셀 구간 → 변환 레코드(로그면 Log10 을 여기서 1회만 계산)
function BuildXform(const ADom: TChartAxisDomain; APxBase, APxSpan: Single): TChartAxisXform;
begin
  Result.PxBase := APxBase;
  Result.PxSpan := APxSpan;
  Result.IsLog := (ADom.AxisType = cpatLog) and (ADom.Min > 0) and (ADom.Max > 0);

  var LSpan: Double;
  if Result.IsLog then
  begin
    Result.Base := Log10(ADom.Min);
    LSpan := Log10(ADom.Max) - Result.Base;
  end
  else
  begin
    Result.Base := ADom.Min;
    LSpan := ADom.Max - ADom.Min;
  end;

  if LSpan = 0 then
  begin
    Result.InvSpan := 0;
  end
  else
  begin
    Result.InvSpan := 1 / LSpan;
  end;
end;

// 0..1 분율 → 도메인 값(픽셀→도메인 역변환용). 로그축 비양수 도메인은 선형 폴백 —
// 줌/팬 range 계산에 NaN 이 유입되면 안 되므로 히트테스트(NaN 규약)와 달리 방어적.
function AxisLerp(AFrac, AMin, AMax: Double; AAxisType: TChartAxisType): Double;
begin
  if (AAxisType = cpatLog) and (AMin > 0) and (AMax > 0) then
  begin
    Exit(Power(10, Log10(AMin) + AFrac * (Log10(AMax) - Log10(AMin))));
  end;

  Result := AMin + AFrac * (AMax - AMin);
end;

// 단발 변환 — 핫루프는 BuildXform 을 직접 써서 트레이스당 1회만 구성할 것.
function TChart.DomainToPixelX(AValue: Double; ATopAxis: Boolean): Single;
begin
  Result := BuildXform(FLastInfo.DomainX(ATopAxis), FLastInfo.PlotRect.Left,
    FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left).Apply(AValue);
end;

function TChart.DomainToPixelY(AValue: Double; ARightAxis: Boolean): Single;
begin
  Result := BuildXform(FLastInfo.DomainY(ARightAxis), FLastInfo.PlotRect.Bottom,
    FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom).Apply(AValue);
end;

// cartesian 트레이스들에서 마우스 최근접 점 탐색
procedure TChart.UpdateHover(AX, AY: Integer);
begin
  var LOldTrace := FHoverTrace;
  var LOldIdx := FHoverIdx;
  var LOldEmph := FEmphasisIdx;
  FHoverTrace := nil;
  FHoverIdx := -1;
  FEmphasisIdx := -1;

  if (FFigure = nil) or (not FLastInfo.Valid) then
  begin
    Exit;
  end;

  var LBestD2: Single := 12 * 12;   // 12px 임계
  for var LTrace in FFigure.Data do
  begin
    if (not LTrace.Visible) or (Length(LTrace.X) = 0) or (Length(LTrace.Y) = 0) then
    begin
      Continue;
    end;

    var LN := Length(LTrace.X);
    if Length(LTrace.Y) < LN then
    begin
      LN := Length(LTrace.Y);
    end;

    // 트레이스당 1회 변환 사전계산 — 포인트 루프에서 축 분기/Log10 반복 제거(핫패스)
    var LXf := BuildXform(FLastInfo.DomainX(LTrace.HAxis = chaTop),
      FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
    var LYf := BuildXform(FLastInfo.DomainY(LTrace.VAxis = cvaRight),
      FLastInfo.PlotRect.Bottom, FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom);

    for var I := 0 to LN - 1 do
    begin
      var LPx := LXf.Apply(LTrace.X[I]);
      var LPy := LYf.Apply(LTrace.Y[I]);
      var LDx := LPx - AX;
      var LDy := LPy - AY;
      var LD2 := LDx * LDx + LDy * LDy;
      if LD2 <= LBestD2 then
      begin
        LBestD2 := LD2;
        FHoverTrace := LTrace;
        FHoverIdx := I;
      end;
    end;
  end;

  // 라인 근접 호버 — 점 근처가 아니어도 선(세그먼트)에 가까우면 그 선의 X-최근접 점을 툴팁 대상으로.
  if FHoverTrace = nil then
  begin
    var LSegBest: Single := 8 * 8;   // 8px 임계
    for var LTrace in FFigure.Data do
    begin
      if (not LTrace.Visible) or not (LTrace.Mode in [cptmLines, cptmLinesMarkers]) then
      begin
        Continue;
      end;

      var LN := Min(Length(LTrace.X), Length(LTrace.Y));
      var LXf := BuildXform(FLastInfo.DomainX(LTrace.HAxis = chaTop),
        FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
      var LYf := BuildXform(FLastInfo.DomainY(LTrace.VAxis = cvaRight),
        FLastInfo.PlotRect.Bottom, FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom);
      for var I := 0 to LN - 2 do
      begin
        if IsNan(LTrace.X[I]) or IsNan(LTrace.Y[I])
          or IsNan(LTrace.X[I + 1]) or IsNan(LTrace.Y[I + 1]) then
        begin
          Continue;
        end;

        var LAx := LXf.Apply(LTrace.X[I]);
        var LAy := LYf.Apply(LTrace.Y[I]);
        var LBx := LXf.Apply(LTrace.X[I + 1]);
        var LBy := LYf.Apply(LTrace.Y[I + 1]);
        var LVX := LBx - LAx;
        var LVY := LBy - LAy;
        var LSeg := LVX * LVX + LVY * LVY;
        var LTt: Single := 0;
        if LSeg > 0 then
        begin
          LTt := Max(0, Min(1, (( AX - LAx) * LVX + (AY - LAy) * LVY) / LSeg));
        end;

        var LProjX := LAx + LTt * LVX;
        var LProjY := LAy + LTt * LVY;
        var LSD2 := Sqr(LProjX - AX) + Sqr(LProjY - AY);
        if LSD2 <= LSegBest then
        begin
          LSegBest := LSD2;
          FHoverTrace := LTrace;
          if Abs(LAx - AX) <= Abs(LBx - AX) then
          begin
            FHoverIdx := I;
          end
          else
          begin
            FHoverIdx := I + 1;
          end;
        end;
      end;
    end;
  end;

  // 막대/축 호버 — 점·선에 안 잡혀도(막대 몸통 등) axis-trigger 면 커서 X 가 속한 범주 슬롯의
  // 점을 툴팁 대상으로(ECharts axis trigger = 컬럼 전체). 플롯 안에서만.
  if (FHoverTrace = nil) and FFigure.Layout.AxisPointer and FLastInfo.Valid
    and (AX >= FLastInfo.PlotRect.Left) and (AX <= FLastInfo.PlotRect.Right)
    and (AY >= FLastInfo.PlotRect.Top) and (AY <= FLastInfo.PlotRect.Bottom) then
  begin
    var LColBest: Single := 1E30;
    for var LTrace in FFigure.Data do
    begin
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LN := Min(Length(LTrace.X), Length(LTrace.Y));
      var LXf := BuildXform(FLastInfo.DomainX(LTrace.HAxis = chaTop),
        FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
      for var I := 0 to LN - 1 do
      begin
        if IsNan(LTrace.X[I]) then
        begin
          Continue;
        end;

        var LColDx := Abs(LXf.Apply(LTrace.X[I]) - AX);
        if LColDx < LColBest then
        begin
          LColBest := LColDx;
          FHoverTrace := LTrace;
          FHoverIdx := I;
        end;
      end;
    end;
  end;

  // 강조 대상 시리즈 — 선분(연속 두 점) 근접으로 판정(점 사이에서도 안정적).
  // 시리즈가 2개 이상일 때만 활성(단일 시리즈는 흐림 대상이 없어 무의미).
  UpdateEmphasis(AX, AY);

  if (FHoverTrace <> LOldTrace) or (FHoverIdx <> LOldIdx) or (FEmphasisIdx <> LOldEmph) then
  begin
    Invalidate;
  end;
end;

// 커서에 가장 가까운 시리즈(선분 근접)를 FEmphasisIdx 에 설정. 시리즈 2개 이상일 때만.
procedure TChart.UpdateEmphasis(AX, AY: Integer);
begin
  var LVisCount := 0;
  for var LT in FFigure.Data do
  begin
    if LT.Visible then
    begin
      Inc(LVisCount);
    end;
  end;

  if LVisCount < 2 then
  begin
    Exit;
  end;

  var LBest: Single := 10 * 10;   // 10px 임계(선분까지 거리)
  var LDataIdx := -1;
  for var LTrace in FFigure.Data do
  begin
    Inc(LDataIdx);
    if (not LTrace.Visible) or (Length(LTrace.X) = 0) or (Length(LTrace.Y) = 0) then
    begin
      Continue;
    end;

    var LN := Length(LTrace.X);
    if Length(LTrace.Y) < LN then
    begin
      LN := Length(LTrace.Y);
    end;

    if LN = 1 then
    begin
      var LPx := DomainToPixelX(LTrace.X[0], LTrace.HAxis = chaTop);
      var LPy := DomainToPixelY(LTrace.Y[0], LTrace.VAxis = cvaRight);
      var LD2 := Sqr(LPx - AX) + Sqr(LPy - AY);
      if LD2 <= LBest then
      begin
        LBest := LD2;
        FEmphasisIdx := LDataIdx;
      end;

      Continue;
    end;

    var LXf := BuildXform(FLastInfo.DomainX(LTrace.HAxis = chaTop),
      FLastInfo.PlotRect.Left, FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left);
    var LYf := BuildXform(FLastInfo.DomainY(LTrace.VAxis = cvaRight),
      FLastInfo.PlotRect.Bottom, FLastInfo.PlotRect.Top - FLastInfo.PlotRect.Bottom);
    for var I := 0 to LN - 2 do
    begin
      var LAx := LXf.Apply(LTrace.X[I]);
      var LAy := LYf.Apply(LTrace.Y[I]);
      var LBx := LXf.Apply(LTrace.X[I + 1]);
      var LBy := LYf.Apply(LTrace.Y[I + 1]);

      // 점(AX,AY)에서 선분 (LA)-(LB) 까지의 제곱거리
      var LVX := LBx - LAx;
      var LVY := LBy - LAy;
      var LWX := AX - LAx;
      var LWY := AY - LAy;
      var LSeg := LVX * LVX + LVY * LVY;
      var LT: Single := 0;
      if LSeg > 0 then
      begin
        LT := (LWX * LVX + LWY * LVY) / LSeg;
        if LT < 0 then
        begin
          LT := 0;
        end;

        if LT > 1 then
        begin
          LT := 1;
        end;
      end;

      var LProjX := LAx + LT * LVX;
      var LProjY := LAy + LT * LVY;
      var LD2 := Sqr(LProjX - AX) + Sqr(LProjY - AY);
      if LD2 <= LBest then
      begin
        LBest := LD2;
        FEmphasisIdx := LDataIdx;
      end;
    end;
  end;
end;

procedure TChart.DrawTooltip(const ACanvas: TCanvasBase);
begin
  // 호버 인덱스는 UpdateHover 시점 기준 — 이후 앱이 트레이스 데이터를 축소했을 수 있어 재검증.
  if (FHoverIdx < 0) or (FHoverIdx >= Length(FHoverTrace.X)) or (FHoverIdx >= Length(FHoverTrace.Y)) then
  begin
    Exit;
  end;

  var LVx := FHoverTrace.X[FHoverIdx];
  var LVy := FHoverTrace.Y[FHoverIdx];
  var LPx := DomainToPixelX(LVx, FHoverTrace.HAxis = chaTop);
  var LPy := DomainToPixelY(LVy, FHoverTrace.VAxis = cvaRight);

  // axisPointer — hover X 에 세로 크로스헤어(점선) 또는 범주 너비 회색 밴드(shadow) + X축 범주 라벨
  if FFigure.Layout.AxisPointer then
  begin
    var LApTop := FLastInfo.PlotRect.Top;
    var LApBot := FLastInfo.PlotRect.Bottom;
    if FFigure.Layout.AxisPointerShadow then
    begin
      // shadow — 범주 [Vx-0.5, Vx+0.5] 너비의 옅은 회색 밴드(막대 뒤, 트레이스 이전이 아니라 여기선 위에 옅게)
      var LBandL := DomainToPixelX(LVx - 0.5, FHoverTrace.HAxis = chaTop);
      var LBandR := DomainToPixelX(LVx + 0.5, FHoverTrace.HAxis = chaTop);
      if LBandL < FLastInfo.PlotRect.Left then
      begin
        LBandL := FLastInfo.PlotRect.Left;
      end;

      if LBandR > FLastInfo.PlotRect.Right then
      begin
        LBandR := FLastInfo.PlotRect.Right;
      end;

      ACanvas.FillRect(TRectF.Create(LBandL, LApTop, LBandR, LApBot), SCArgb($30909090));
    end
    else
    begin
      var LApY := LApTop;
      while LApY < LApBot do
      begin
        ACanvas.DrawLine(LPx, LApY, LPx, Min(LApY + 4, LApBot), SCArgb($FF999999), 1);
        LApY := LApY + 7;
      end;
    end;

    var LCatTxt := '';
    if FFigure.Layout.XAxis.AxisType = cpatCategory then
    begin
      var LApIdx := Round(LVx);
      if (LApIdx >= 0) and (LApIdx < Length(FFigure.Layout.XAxis.Categories)) then
      begin
        LCatTxt := FFigure.Layout.XAxis.Categories[LApIdx];
      end;
    end
    else
    begin
      LCatTxt := Format('%g', [LVx]);
    end;

    if LCatTxt <> '' then
    begin
      ACanvas.SetFont(FFigure.Layout.XAxis.LabelFontName, 10);
      var LCatSz := ACanvas.MeasureText(LCatTxt);
      var LCbW := LCatSz.Width + 12;
      var LCbH := LCatSz.Height + 6;
      var LCbL := LPx - LCbW / 2;
      var LCbT := LApBot + 2;
      ACanvas.FillRect(TRectF.Create(LCbL, LCbT, LCbL + LCbW, LCbT + LCbH), SCArgb($FF7581BD));
      ACanvas.DrawText(LCatTxt, LCbL + 6, LCbT + 3, SCArgb($FFFFFFFF));
    end;
  end;

  // 강조 마커
  ACanvas.FillCircle(LPx, LPy, 5, SCArgb($FF333333));
  ACanvas.FillCircle(LPx, LPy, 3, SCArgb($FFFFFFFF));

  ACanvas.SetFont(FFigure.Layout.XAxis.LabelFontName, 11);
  var LPrefix := '';
  if FHoverTrace.Name <> '' then
  begin
    LPrefix := FHoverTrace.Name + ': ';
  end;

  var LText := Format('%s(%g, %g)', [LPrefix, LVx, LVy]);
  var LSize := ACanvas.MeasureText(LText);
  var LBoxW := LSize.Width + 12;
  var LBoxH := LSize.Height + 8;
  var LBoxL := LPx + 10;
  var LBoxT := LPy - LBoxH - 6;
  if LBoxL + LBoxW > FLastInfo.PlotRect.Right then
  begin
    LBoxL := LPx - LBoxW - 10;
  end;

  if LBoxT < FLastInfo.PlotRect.Top then
  begin
    LBoxT := LPy + 8;
  end;

  ACanvas.FillRect(TRectF.Create(LBoxL, LBoxT, LBoxL + LBoxW, LBoxT + LBoxH), SCArgb($F0333333));
  ACanvas.DrawText(LText, LBoxL + 6, LBoxT + 4, SCArgb($FFFFFFFF));
end;

function TChart.PixelToDomainX(APx: Single; ATopAxis: Boolean): Double;
begin
  var LDom := FLastInfo.DomainX(ATopAxis);
  var LW := FLastInfo.PlotRect.Right - FLastInfo.PlotRect.Left;
  if LW <= 0 then
  begin
    Exit(LDom.Min);
  end;

  // 축 종류 반영 역보간 — 로그축에서 줌 앵커가 커서 위치의 실제 도메인 값이 되게 한다
  Result := AxisLerp((APx - FLastInfo.PlotRect.Left) / LW, LDom.Min, LDom.Max, LDom.AxisType);
end;

function TChart.PixelToDomainY(APy: Single; ARightAxis: Boolean): Double;
begin
  var LDom := FLastInfo.DomainY(ARightAxis);
  var LH := FLastInfo.PlotRect.Bottom - FLastInfo.PlotRect.Top;
  if LH <= 0 then
  begin
    Exit(LDom.Min);
  end;

  // Y 픽셀 위(top)가 최댓값
  Result := AxisLerp(1 - (APy - FLastInfo.PlotRect.Top) / LH, LDom.Min, LDom.Max, LDom.AxisType);
end;

procedure TChart.ApplyRangeX(const ARange: TChartRange);
begin
  var LMin := ARange.Min;
  var LMax := ARange.Max;

  // 범주 축이면 가시 폭을 [최소 1 범주, 전체] 로 제한하고 데이터 도메인 [-0.5, N-0.5] 안으로
  // 평행이동한다. 줌아웃은 전체에서, 줌인은 1 범주에서 멈춘다(막대 하나가 영역보다 커지지 않게).
  if (FFigure.Layout.XAxis.AxisType = cpatCategory) then
  begin
    var LN := Length(FFigure.Layout.XAxis.Categories);
    if LN > 0 then
    begin
      var LMinVisible := 1.0;          // 줌인 하한: 최소 1 범주
      var LFullMin := -0.5;
      var LFullMax := LN - 0.5;
      var LFullW := LFullMax - LFullMin;
      var LW := LMax - LMin;

      if LW >= LFullW then
      begin
        // 줌아웃 상한: 전체보다 넓으면 전체로
        LMin := LFullMin;
        LMax := LFullMax;
      end
      else
      begin
        // 줌인 하한: 너무 좁으면 중심 기준 최소 폭으로 되돌린다
        if LW < LMinVisible then
        begin
          var LCenter := (LMin + LMax) * 0.5;
          LMin := LCenter - LMinVisible * 0.5;
          LMax := LCenter + LMinVisible * 0.5;
        end;

        // 도메인 밖이면 안으로 평행이동(폭 유지)
        if LMin < LFullMin then
        begin
          LMax := LMax + (LFullMin - LMin);
          LMin := LFullMin;
        end;

        if LMax > LFullMax then
        begin
          LMin := LMin - (LMax - LFullMax);
          LMax := LFullMax;
        end;
      end;
    end;
  end;

  FFigure.Layout.XAxis.SetRange(LMin, LMax);
end;

procedure TChart.ApplyRangeY(const ARange: TChartRange);
begin
  FFigure.Layout.YAxis.SetRange(ARange.Min, ARange.Max);
end;

function TChart.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result or (not FInteractive) or (FFigure = nil) then
  begin
    Exit;
  end;

  // 휠 위 = 확대(0.85), 아래 = 축소(1/0.85)
  var LFactor: Double := 0.85;
  if AWheelDelta < 0 then
  begin
    LFactor := 1 / 0.85;
  end;

  // 3D: 카메라 돌리(distance)
  if Is3DScene then
  begin
    var LSpec := FFigure.Layout.Scene3D;
    LSpec.Camera.Distance := CPDollyDistance(LSpec.Camera.Distance, LFactor);
    FFigure.Layout.Scene3D := LSpec;
    Invalidate;
    Exit(True);
  end;

  if not FLastInfo.Valid then
  begin
    Exit;
  end;

  var LP := ScreenToClient(AMousePos);
  // 논리(96DPI) 좌표로 — FLastInfo/PixelToDomain 과 동일 좌표계
  LP.X := DeviceToLogical(LP.X);
  LP.Y := DeviceToLogical(LP.Y);
  var LRx: TChartRange;
  LRx.Min := FLastInfo.XMin;
  LRx.Max := FLastInfo.XMax;
  ApplyRangeX(CPZoomAxisRange(LRx, PixelToDomainX(LP.X), LFactor, FLastInfo.DomainX(False).AxisType));

  // 보조 상단 X 축도 같은 픽셀 앵커·배율로 줌(멀티축 동기화).
  if FLastInfo.HasXTop and (FLastInfo.PlotRect.Width > 0) then
  begin
    var LRtop: TChartRange;
    LRtop.Min := FLastInfo.XTopMin;
    LRtop.Max := FLastInfo.XTopMax;
    var LNewTop := CPZoomAxisRange(LRtop, PixelToDomainX(LP.X, True), LFactor, FLastInfo.DomainX(True).AxisType);
    FFigure.Layout.XAxisTop.SetRange(LNewTop.Min, LNewTop.Max);
  end;

  { 범주 X 축은 X 만 줌하고 Y 는 AutoRange 유지 → Y 가 보이는 범주에 맞춰 자동 조정. }
  if FFigure.Layout.XAxis.AxisType <> cpatCategory then
  begin
    var LRy: TChartRange;
    LRy.Min := FLastInfo.YMin;
    LRy.Max := FLastInfo.YMax;
    ApplyRangeY(CPZoomAxisRange(LRy, PixelToDomainY(LP.Y), LFactor, FLastInfo.DomainY(False).AxisType));

    // 보조 우측 Y 축도 같은 픽셀 앵커·배율로 줌.
    if FLastInfo.HasYRight and (FLastInfo.PlotRect.Height > 0) then
    begin
      var LRright: TChartRange;
      LRright.Min := FLastInfo.YRightMin;
      LRright.Max := FLastInfo.YRightMax;
      var LNewRight := CPZoomAxisRange(LRright, PixelToDomainY(LP.Y, True), LFactor, FLastInfo.DomainY(True).AxisType);
      FFigure.Layout.YAxisRight.SetRange(LNewRight.Min, LNewRight.Max);
    end;
  end;

  Invalidate;
  DoViewChanged;
  Result := True;
end;

function TChart.Is3DScene: Boolean;
begin
  Result := (FFigure <> nil) and TChartPipeline3D.HasSceneTraces(FFigure);
end;

// 디바이스 픽셀(마우스) → 논리(96DPI) 좌표. FLastInfo/렌더가 논리 좌표계이므로
// 모든 히트테스트·픽셀↔도메인 변환 전에 마우스 좌표를 이걸로 통일한다. 96DPI 에선 항등.
function TChart.DeviceToLogical(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, 96, CurrentPPI);
end;

procedure TChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  // 이하 히트테스트는 전부 논리(96DPI) 좌표 — 렌더 정보(FLastInfo)와 동일 좌표계로 통일
  AX := DeviceToLogical(AX);
  AY := DeviceToLogical(AY);

  // dataZoom 슬라이더 히트테스트 — 창/핸들 드래그로 스크롤·줌.
  // Valid 필수: 3D 렌더/figure 교체는 Valid 만 False 로 만들므로, 검사 없이는 이전 2D
  // 차트의 스테일 SliderRect 가 히트되어 3D 궤도 드래그를 가로채고 DataZoom 을 변조한다.
  FSlideMode := 0;
  if FInteractive and (AButton = mbLeft) and FLastInfo.Valid and FLastInfo.HasSlider
    and (AY >= FLastInfo.SliderRect.Top - 5) and (AY <= FLastInfo.SliderRect.Bottom + 5)
    and (AX >= FLastInfo.SliderRect.Left - 8) and (AX <= FLastInfo.SliderRect.Right + 8) then
  begin
    if Abs(AX - FLastInfo.SliderWinL) <= 6 then
    begin
      FSlideMode := 2;   // 좌 핸들
    end
    else
    if Abs(AX - FLastInfo.SliderWinR) <= 6 then
    begin
      FSlideMode := 3;   // 우 핸들
    end
    else
    if (AX > FLastInfo.SliderWinL) and (AX < FLastInfo.SliderWinR) then
    begin
      FSlideMode := 1;   // 창 이동
    end;

    if FSlideMode <> 0 then
    begin
      FSlideStartX := AX;
      FSlideStartLo := FFigure.Layout.DataZoomStart;
      FSlideStartHi := FFigure.Layout.DataZoomEnd;
      Exit;
    end;
  end;

  // 그리기(펜) 모드 — 플롯 안 클릭 시 첫 라인 트레이스에 점 추가(팬 대신).
  if FInteractive and (AButton = mbLeft) and (FFigure <> nil)
    and FFigure.Layout.DrawMode and FLastInfo.Valid
    and (AX >= FLastInfo.PlotRect.Left) and (AX <= FLastInfo.PlotRect.Right)
    and (AY >= FLastInfo.PlotRect.Top) and (AY <= FLastInfo.PlotRect.Bottom) then
  begin
    var LDx := PixelToDomainX(AX);
    var LDy := PixelToDomainY(AY);
    for var LT in FFigure.Data do
    begin
      if LT.Visible and (LT.Mode in [cptmLines, cptmLinesMarkers]) then
      begin
        LT.X := LT.X + [LDx];
        LT.Y := LT.Y + [LDy];
        FDrawLastTrace := LT;
        FDrawLastTick := GetTickCount64;
        Break;
      end;
    end;

    Invalidate;
    Exit;
  end;

  // 데이터 점 드래그 모드 — 점 근처(히트 임계 15px)를 누르면 그 점을 끌기 시작(팬 대신).
  if FInteractive and (AButton = mbLeft) and (FFigure <> nil)
    and FFigure.Layout.Draggable and FLastInfo.Valid then
  begin
    var LBestD := 15.0;
    var LFoundT: TChartTrace := nil;
    var LFoundI := -1;
    for var LT in FFigure.Data do
    begin
      if not LT.Visible then
      begin
        Continue;
      end;

      var LN := Min(Length(LT.X), Length(LT.Y));
      for var I := 0 to LN - 1 do
      begin
        if IsNan(LT.X[I]) or IsNan(LT.Y[I]) then
        begin
          Continue;
        end;

        var LPx := DomainToPixelX(LT.X[I], LT.HAxis = chaTop);
        var LPy := DomainToPixelY(LT.Y[I], LT.VAxis = cvaRight);
        var LDist := Sqrt(Sqr(LPx - AX) + Sqr(LPy - AY));
        if LDist < LBestD then
        begin
          LBestD := LDist;
          LFoundT := LT;
          LFoundI := I;
        end;
      end;
    end;

    if LFoundT <> nil then
    begin
      FDragTrace := LFoundT;
      FDragIdx := LFoundI;
      Exit;
    end;
  end;

  // 3D 는 궤도 드래그, 2D 는 마지막 렌더 정보가 있을 때 팬
  if FInteractive and (AButton = mbLeft) and (Is3DScene or FLastInfo.Valid) then
  begin
    FPanning := True;
    FPanLast := Point(AX, AY);
  end;
end;

procedure TChart.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  // 이하 히트테스트/드래그는 전부 논리(96DPI) 좌표(MouseDown 과 동일 규약)
  AX := DeviceToLogical(AX);
  AY := DeviceToLogical(AY);

  // dataZoom 슬라이더 드래그 — 창 이동/핸들 리사이즈로 start/end(%) 갱신 후 재렌더.
  if (FSlideMode <> 0) and (FFigure <> nil) then
  begin
    var LSpanPx := FLastInfo.SliderRect.Right - FLastInfo.SliderRect.Left;
    if LSpanPx < 1 then
    begin
      LSpanPx := 1;
    end;

    var LDeltaPct := (AX - FSlideStartX) / LSpanPx * 100;
    var LWin := CPSlideZoomWindow(FSlideMode, FSlideStartLo, FSlideStartHi, LDeltaPct);
    FFigure.Layout.DataZoomStart := LWin.Min;
    FFigure.Layout.DataZoomEnd := LWin.Max;
    if FFigure.Layout.XAxis.AxisType <> cpatCategory then
    begin
      FFigure.Layout.XAxis.AutoRange := True;   // 휠·팬으로 정한 범위 대신 슬라이더를 따른다
    end;

    Invalidate;
    DoViewChanged;
    Exit;
  end;

  // 데이터 점 드래그 — 커서 위치로 X/Y 이동(축 범위 내 클램프) 후 재렌더.
  // 트레이스가 배정된 축(보조축 포함)의 도메인으로 변환·클램프.
  DropStaleTraceRefs;
  if (FDragIdx >= 0) and (FDragTrace <> nil)
    and (FDragIdx < Length(FDragTrace.X)) and (FDragIdx < Length(FDragTrace.Y)) then
  begin
    var LTop := FDragTrace.HAxis = chaTop;
    var LRight := FDragTrace.VAxis = cvaRight;
    var LDomX := FLastInfo.DomainX(LTop);
    var LDomY := FLastInfo.DomainY(LRight);
    // 주의: Inverse Y 축은 DomainY 의 Min > Max 다 — 정렬해 자른다(EnsureRange 는 AMin > AMax 면 늘 AMax 쪽으로 쏠린다).
    var LNx := EnsureRange(PixelToDomainX(AX, LTop), Min(LDomX.Min, LDomX.Max), Max(LDomX.Min, LDomX.Max));
    var LNy := EnsureRange(PixelToDomainY(AY, LRight), Min(LDomY.Min, LDomY.Max), Max(LDomY.Min, LDomY.Max));
    var LXArr := FDragTrace.X;
    var LYArr := FDragTrace.Y;
    LXArr[FDragIdx] := LNx;
    LYArr[FDragIdx] := LNy;
    FDragTrace.X := LXArr;
    FDragTrace.Y := LYArr;
    Invalidate;
    Exit;
  end;

  // 3D: Shift+드래그=평행이동(팬), 그냥 드래그=궤도 회전
  if FPanning and Is3DScene then
  begin
    var LSpec := FFigure.Layout.Scene3D;
    if ssShift in AShift then
    begin
      // 픽셀→월드 환산: 카메라 거리에 비례(줌인 시 더 느리게)
      var LScale := LSpec.Camera.Distance / Max(Height, 1);
      LSpec.Camera.Target := CPPanTarget(LSpec.Camera.Target,
        LSpec.Camera.Azimuth, LSpec.Camera.Elevation,
        AX - FPanLast.X, AY - FPanLast.Y, LScale);
    end
    else
    begin
      LSpec.Camera.Azimuth := CPOrbitAzimuth(LSpec.Camera.Azimuth, (AX - FPanLast.X) * 0.01);
      LSpec.Camera.Elevation := CPOrbitElevation(LSpec.Camera.Elevation, (AY - FPanLast.Y) * 0.01);
    end;

    FFigure.Layout.Scene3D := LSpec;
    FPanLast := Point(AX, AY);
    Invalidate;
    Exit;
  end;

  if not (FPanning and FLastInfo.Valid) then
  begin
    // 팬 중이 아니면 hover 탐색(툴팁 표시 여부와 무관 — 시리즈 강조에도 사용).
    // 툴팁 렌더는 Paint 에서 FShowTooltip 으로 별도 게이트된다.
    UpdateHover(AX, AY);
    Exit;
  end;

  // 픽셀 이동 → 도메인 이동(반대 방향으로 끌기)
  var LRx: TChartRange;
  LRx.Min := FFigure.Layout.XAxis.RangeMin;
  LRx.Max := FFigure.Layout.XAxis.RangeMax;
  ApplyRangeX(CPPanAxisRange(LRx, PixelToDomainX(FPanLast.X), PixelToDomainX(AX), FLastInfo.DomainX(False).AxisType));

  // 보조 상단 X 축도 같은 픽셀 이동만큼 팬(멀티축 동기화).
  if FLastInfo.HasXTop and (FLastInfo.PlotRect.Width > 0) then
  begin
    var LRtop: TChartRange;
    LRtop.Min := FFigure.Layout.XAxisTop.RangeMin;
    LRtop.Max := FFigure.Layout.XAxisTop.RangeMax;
    var LNewTop := CPPanAxisRange(LRtop, PixelToDomainX(FPanLast.X, True), PixelToDomainX(AX, True),
      FLastInfo.DomainX(True).AxisType);
    FFigure.Layout.XAxisTop.SetRange(LNewTop.Min, LNewTop.Max);
  end;

  { 범주 X 축은 X 만 팬하고 Y 는 AutoRange 유지(가시 범주에 맞춰 자동). }
  if FFigure.Layout.XAxis.AxisType <> cpatCategory then
  begin
    var LRy: TChartRange;
    LRy.Min := FFigure.Layout.YAxis.RangeMin;
    LRy.Max := FFigure.Layout.YAxis.RangeMax;
    ApplyRangeY(CPPanAxisRange(LRy, PixelToDomainY(FPanLast.Y), PixelToDomainY(AY), FLastInfo.DomainY(False).AxisType));

    // 보조 우측 Y 축도 같은 픽셀 이동만큼 팬.
    if FLastInfo.HasYRight and (FLastInfo.PlotRect.Height > 0) then
    begin
      var LRright: TChartRange;
      LRright.Min := FFigure.Layout.YAxisRight.RangeMin;
      LRright.Max := FFigure.Layout.YAxisRight.RangeMax;
      var LNewRight := CPPanAxisRange(LRright, PixelToDomainY(FPanLast.Y, True), PixelToDomainY(AY, True),
        FLastInfo.DomainY(True).AxisType);
      FFigure.Layout.YAxisRight.SetRange(LNewRight.Min, LNewRight.Max);
    end;
  end;

  FPanLast := Point(AX, AY);
  Invalidate;
  DoViewChanged;
end;

procedure TChart.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPanning := False;
  FSlideMode := 0;
  if FDragIdx >= 0 then
  begin
    FDragIdx := -1;
    FDragTrace := nil;
    DoViewChanged;
  end;
end;

// 커서가 컨트롤을 벗어나면 호버/강조 상태를 해제해 흐림·툴팁 잔상이 남지 않게 한다.
procedure TChart.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if (FHoverTrace <> nil) or (FEmphasisIdx >= 0) then
  begin
    FHoverTrace := nil;
    FHoverIdx := -1;
    FEmphasisIdx := -1;
    Invalidate;
  end;
end;

procedure TChart.DblClick;
begin
  inherited;
  if not FInteractive then
  begin
    Exit;
  end;

  // 그리기 모드면 더블클릭으로 해제, 아니면 뷰 리셋.
  if (FFigure <> nil) and FFigure.Layout.DrawMode then
  begin
    { 주의: VCL 은 더블클릭의 첫 클릭을 보통 MouseDown 으로 먼저 보낸다 — 그때 더한 점은 해제 동작의 일부라 걷어 낸다. }
    if (FDrawLastTrace <> nil) and (FFigure.Data.IndexOf(FDrawLastTrace) >= 0)
      and (GetTickCount64 - FDrawLastTick <= GetDoubleClickTime)
      and (Length(FDrawLastTrace.X) > 0) and (Length(FDrawLastTrace.X) = Length(FDrawLastTrace.Y)) then
    begin
      FDrawLastTrace.X := Copy(FDrawLastTrace.X, 0, Length(FDrawLastTrace.X) - 1);
      FDrawLastTrace.Y := Copy(FDrawLastTrace.Y, 0, Length(FDrawLastTrace.Y) - 1);
    end;

    FDrawLastTrace := nil;
    FFigure.Layout.DrawMode := False;
    Invalidate;
  end
  else
  begin
    ResetView;
  end;
end;

procedure TChart.ResetView;
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  FFigure.Layout.XAxis.AutoRange := True;
  FFigure.Layout.YAxis.AutoRange := True;
  // 보조축(상단 X / 우측 Y)도 함께 autorange 로 리셋 — 멀티축 동기화.
  FFigure.Layout.XAxisTop.AutoRange := True;
  FFigure.Layout.YAxisRight.AutoRange := True;
  Invalidate;
end;

procedure TChart.DoViewChanged;
begin
  if Assigned(FOnViewChanged) then
  begin
    FOnViewChanged(Self);
  end;
end;

function TChart.CategoryCountX: Integer;
begin
  Result := 0;
  if (FFigure <> nil) and (FFigure.Layout.XAxis.AxisType = cpatCategory) then
  begin
    Result := Length(FFigure.Layout.XAxis.Categories);
  end;
end;

procedure TChart.SetViewRangeX(AMin, AMax: Double);
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  // 범주 축이면 데이터 도메인 [-0.5, N-0.5] 으로 클램프(폭 유지). ApplyRangeX 가 처리.
  ApplyRangeX(CPRange(AMin, AMax));
  Invalidate;
end;

procedure TChart.SetViewAutoX;
begin
  if FFigure = nil then
  begin
    Exit;
  end;

  FFigure.Layout.XAxis.AutoRange := True;
  Invalidate;
end;

function TChart.ViewRangeX: TChartRange;
begin
  if (FFigure <> nil) and (not FFigure.Layout.XAxis.AutoRange) then
  begin
    Result := CPRange(FFigure.Layout.XAxis.RangeMin, FFigure.Layout.XAxis.RangeMax);
  end
  else
  begin
    Result := CPRange(FLastInfo.XMin, FLastInfo.XMax);
  end;
end;

// 모니터 간 이동 등 DPI 변경 — 오프스크린을 새 PPI 로 재생성해 선명 스케일 유지(PerMonitorV2).
// 렌더 수치는 전부 96DPI 논리값이라 자체 메트릭 재계산은 없다(타겟 DPI 가 배율 담당).
procedure TChart.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  if isDpiChange then
  begin
    FreeAndNil(FOffscreen);   // 다음 Paint 에서 CurrentPPI 로 재생성
    Invalidate;
  end;
end;

procedure TChart.Resize;
begin
  inherited;
  Invalidate;
end;

procedure TChart.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  // 전면을 D2D 가 다시 그리므로 GDI 배경 지우기 생략 — 깜빡임 방지
  AMessage.Result := 1;
end;
{$ENDREGION}

{$REGION 'TChart (보기·복사)'}
function TChart.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwZoomReset, vwZoomFit];
end;

procedure TChart.ExecuteView(ACommand: TViewCommand);
begin
  if ACommand in [vwZoomReset, vwZoomFit] then
  begin
    ResetView;
  end;
end;

function TChart.CanCut: Boolean;
begin
  Result := False;
end;

function TChart.CanCopy: Boolean;
begin
  Result := True;
end;

function TChart.CanPaste: Boolean;
begin
  Result := False;
end;

function TChart.CanDelete: Boolean;
begin
  Result := False;
end;

function TChart.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TChart.EditCut;
begin
end;

procedure TChart.EditCopy;
begin
  CopyToClipboard;
end;

procedure TChart.EditPaste;
begin
end;

procedure TChart.EditDelete;
begin
end;

procedure TChart.EditSelectAll;
begin
end;
{$ENDREGION}

{$REGION 'TChart (IExportTarget)'}
function TChart.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exPng, exSvg];
end;

procedure TChart.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exPng:
      SaveToPng(AFileName);
    exSvg:
      SaveToSvg(AFileName);
  end;
end;
{$ENDREGION}

initialization
  { found by its class name in a form file (GetClass), as every component: see Vcl.Labels }
  RegisterClasses([TChart]);

end.
