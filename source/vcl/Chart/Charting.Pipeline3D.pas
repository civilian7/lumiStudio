/// <summary>3D rendering pipeline: projects a figure's 3D traces (surface/scatter3d and so on) into a scene and
/// renders. Compute data ranges → build the scene → bounding box → traces. An entry point separate from the 2D
/// pipeline. Trace renderers are registered in the registry as IChartTrace3DRenderer, symmetrical with 2D
/// (TChartTraceRegistry).
/// Warning: link contract: as with 2D, renderer registration is self-registration in the initialization of each trace
/// unit (Charting.Traces.Surface3D and so on): the consumer (dpr/dpk) must link the trace units it uses itself.
/// Types not linked are not drawn and are reported with ChartWarn (once per type).</summary>
unit Charting.Pipeline3D;

interface

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Charting.Trace,
  Charting.Figure,
  Charting.Scene3D,
  Charting.Prim3D,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>3D trace renderer contract: one per type, registered in the registry.</summary>
  IChartTrace3DRenderer = interface
    ['{7E2B4D91-6C3A-4F58-9A1D-2E8F5B0C7346}']
    /// <summary>Adds primitives projected into the scene to the collector (for global depth sorting across
/// traces).</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList);
    /// <summary>Accumulates the data range of a trace into the scene bounds (for building axes/scene).</summary>
    procedure ExtendBounds(const ATrace: TChartTrace;
      var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double);
    /// <summary>Colorbar source candidate: if it provides one, returns True and scale/range/priority (lower is preferred).
    /// AZMin/AZMax are the z range of the whole scene (surface uses them as they are).</summary>
    function  TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
      out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean;
  end;

  /// <summary>Common base of 3D renderers: the default ExtendBounds scans points (X/Y/ZValues), and no colorbar is
  /// provided. Grid types (surface) and colorbar sources are overridden in subclasses.</summary>
  TChartTrace3DRendererBase = class(TInterfacedObject, IChartTrace3DRenderer)
  public
    /// <summary>Projects a trace into the scene and collects primitives into APrims. Implemented by
/// subclasses.</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList); virtual; abstract;
    /// <summary>Accumulates the X/Y/ZValues minimum and maximum of the trace points into the bounds. NaN points are
/// excluded. Grid traces override it.</summary>
    procedure ExtendBounds(const ATrace: TChartTrace;
      var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double); virtual;
    /// <summary>By default provides no colorbar and returns False.</summary>
    function  TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
      out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean; virtual;
  end;

  /// <summary>TraceType string → 3D renderer mapping. 3D trace units self-register in initialization.</summary>
  TChartTrace3DRegistry = class
  strict private
    class var GRenderers: TDictionary<string, IChartTrace3DRenderer>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Finds the 3D renderer of a type. nil if not registered.</summary>
    class function  Find(const ATraceType: string): IChartTrace3DRenderer;
    /// <summary>Whether a 3D renderer is registered for the type (= decides whether it is a 3D scene trace).</summary>
    class function  IsRegistered(const ATraceType: string): Boolean;
    /// <summary>Registers a renderer for a type string. The same type overwrites the existing registration.</summary>
    class procedure RegisterRenderer(const ATraceType: string; const ARenderer: IChartTrace3DRenderer);
    /// <summary>Removes all renderers in AModule (a package). The registry is in this package, so other packages that
    /// registered renderers leave them behind after they are unloaded.</summary>
    class procedure UnregisterModule(AModule: HMODULE);
    /// <summary>Reports an unregistered 3D type with ChartWarn: once per type (symmetrical with 2D
/// WarnUnregistered).</summary>
    class procedure WarnUnregistered(const ATraceType: string);
  end;

  /// <summary>Entry point of the 3D figure rendering pipeline. Used only through class methods, without an
/// instance.</summary>
  TChartPipeline3D = class
  public
    /// <summary>Whether the figure contains 3D traces.</summary>
    class function HasSceneTraces(AFigure: TChartFigure): Boolean;
    /// <summary>Renders a 3D figure. The caller wraps it in BeginDraw/EndDraw.</summary>
    class procedure Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
      AWidth, AHeight: Single);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Camera3D,
  Charting.Pipeline,
  Charting.Axes3D,
  Charting.Decor,
  Charting.Colorbar;
{$ENDREGION}

{$REGION 'TChartTrace3DRendererBase'}
procedure TChartTrace3DRendererBase.ExtendBounds(const ATrace: TChartTrace;
  var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double);
begin
  // 점 기반 기본 구현 — scatter3d/line3d/mesh3d/cone 공통(X/Y/ZValues 스캔)
  var LN := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.ZValues)));
  for var I := 0 to LN - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(ATrace.ZValues[I]) then
    begin
      Continue;
    end;

    AXMin := Min(AXMin, ATrace.X[I]);
    AXMax := Max(AXMax, ATrace.X[I]);
    AYMin := Min(AYMin, ATrace.Y[I]);
    AYMax := Max(AYMax, ATrace.Y[I]);
    AZMin := Min(AZMin, ATrace.ZValues[I]);
    AZMax := Max(AZMax, ATrace.ZValues[I]);
  end;
end;

function TChartTrace3DRendererBase.TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
  out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean;
begin
  AScale := '';
  AMin := 0;
  AMax := 0;
  APriority := MaxInt;
  Result := False;
end;
{$ENDREGION}

{$REGION 'TChartTrace3DRegistry'}
class constructor TChartTrace3DRegistry.Create;
begin
  GRenderers := TDictionary<string, IChartTrace3DRenderer>.Create;
end;

class destructor TChartTrace3DRegistry.Destroy;
begin
  FreeAndNil(GRenderers);
end;

class function TChartTrace3DRegistry.Find(const ATraceType: string): IChartTrace3DRenderer;
begin
  if not GRenderers.TryGetValue(ATraceType, Result) then
  begin
    Result := nil;
  end;
end;

class function TChartTrace3DRegistry.IsRegistered(const ATraceType: string): Boolean;
begin
  Result := GRenderers.ContainsKey(ATraceType);
end;

class procedure TChartTrace3DRegistry.RegisterRenderer(const ATraceType: string;
  const ARenderer: IChartTrace3DRenderer);
begin
  GRenderers.AddOrSetValue(ATraceType, ARenderer);
end;

class procedure TChartTrace3DRegistry.UnregisterModule(AModule: HMODULE);
begin
  for var LType in GRenderers.Keys.ToArray do
  begin
    if FindClassHInstance((GRenderers[LType] as TObject).ClassType) = AModule then
    begin
      GRenderers.Remove(LType);
    end;
  end;
end;

class procedure TChartTrace3DRegistry.WarnUnregistered(const ATraceType: string);
begin
  ChartWarnOnce('renderer3d:' + ATraceType,
    Format('3D 렌더러 미등록 트레이스 타입 ''%s'' — 트레이스가 그려지지 않습니다(3D 트레이스 유닛 uses 누락 여부 확인)', [ATraceType]));
end;
{$ENDREGION}

{$REGION 'TChartPipeline3D'}
class function TChartPipeline3D.HasSceneTraces(AFigure: TChartFigure): Boolean;
begin
  Result := False;
  for var LTrace in AFigure.Data do
  begin
    if TChartTrace3DRegistry.IsRegistered(LTrace.TraceType) then
    begin
      Exit(True);
    end;
  end;
end;

class procedure TChartPipeline3D.Render(AFigure: TChartFigure; const ACanvas: TCanvasBase;
  AWidth, AHeight: Single);
begin
  if (AFigure = nil) or (ACanvas = nil) then
  begin
    Exit;
  end;

  // 1) 데이터 범위 산출 (모든 3D 트레이스) — 렌더러의 ExtendBounds 계약으로 위임
  var LXMin: Double := Infinity;
  var LXMax: Double := NegInfinity;
  var LYMin: Double := Infinity;
  var LYMax: Double := NegInfinity;
  var LZMin: Double := Infinity;
  var LZMax: Double := NegInfinity;

  for var LTrace in AFigure.Data do
  begin
    var LRenderer := TChartTrace3DRegistry.Find(LTrace.TraceType);
    if Assigned(LRenderer) then
    begin
      LRenderer.ExtendBounds(LTrace, LXMin, LXMax, LYMin, LYMax, LZMin, LZMax);
    end;
  end;

  if (LXMin > LXMax) or (LYMin > LYMax) or (LZMin > LZMax) then
  begin
    Exit;
  end;

  // 2) 씬 구성
  var LPad: Single := 10;
  var LLayout := AFigure.Layout;
  var LTitleBandTop := LLayout.OuterMargin.Top + LLayout.TitleTop;
  var LPlotTop := LPad;
  if LLayout.Title <> '' then
  begin
    LPlotTop := LTitleBandTop + TitleBandHeight(ACanvas, LLayout);
  end;

  var LPlotRect := TRectF.Create(LPad, LPlotTop, AWidth - LPad, AHeight - LPad);
  var LScene := BuildScene3D(AFigure.Layout.Scene3D, LPlotRect,
    LXMin, LXMax, LYMin, LYMax, LZMin, LZMax);

  // 3) 배경 + 경계박스 + 축 눈금/라벨(레이아웃 폰트 주입)
  ACanvas.Clear(AFigure.Layout.PaperColor);
  TChartAxes3DRenderer.DrawBox(LScene, ACanvas);
  TChartAxes3DRenderer.DrawTicks(LScene, ACanvas, AFigure.Layout.XAxis.LabelFontName);

  // 4) 3D 트레이스 — 모든 트레이스의 프리미티브를 한 수집기에 모아 전역 깊이 정렬 후 렌더
  var LPrims := TChartPrim3DList.Create;
  try
    LPrims.DepthCue := AFigure.Layout.Scene3D.DepthCue;
    for var LTrace in AFigure.Data do
    begin
      if not LTrace.Visible then
      begin
        Continue;
      end;

      var LRenderer := TChartTrace3DRegistry.Find(LTrace.TraceType);
      if Assigned(LRenderer) then
      begin
        LRenderer.Collect(LTrace, LScene, LPrims);
      end
      else
      if TChartTraceRegistry.Find(LTrace.TraceType) = nil then
      begin
        // 2D 레지스트리에도 없는 완전 미등록 타입 — 조용한 소실 방지(2D 와 대칭)
        TChartTrace3DRegistry.WarnUnregistered(LTrace.TraceType);
      end;
    end;

    LPrims.Flush(ACanvas);
  finally
    LPrims.Free;
  end;

  // 5) 컬러바 — 렌더러가 제공하는 소스 중 우선순위 최소(동순위면 먼저 온 트레이스) 채택
  //    (surface=z 범위 우선, cone=벡터 크기 — 우선순위는 렌더러가 선언)
  var LCbScale := '';
  var LCbMin: Single := 0;
  var LCbMax: Single := 0;
  var LBestPrio := MaxInt;
  var LHasCb := False;
  for var LTrace in AFigure.Data do
  begin
    if not LTrace.Visible then
    begin
      Continue;
    end;

    var LRenderer := TChartTrace3DRegistry.Find(LTrace.TraceType);
    if not Assigned(LRenderer) then
    begin
      Continue;
    end;

    var LScl: string;
    var LMn: Single;
    var LMx: Single;
    var LPrio: Integer;
    if LRenderer.TryGetColorbar(LTrace, LZMin, LZMax, LScl, LMn, LMx, LPrio)
      and (LPrio < LBestPrio) then
    begin
      LCbScale := LScl;
      LCbMin := LMn;
      LCbMax := LMx;
      LBestPrio := LPrio;
      LHasCb := True;
    end;
  end;

  if LHasCb then
  begin
    TChartColorbarRenderer.Draw(LPlotRect, LCbScale, LCbMin, LCbMax, ACanvas,
      AFigure.Layout.XAxis.LabelFontName);
  end;

  // 6) 제목/부제 — 2D 와 같은 자리(씬은 그 아래에서 시작한다)
  DrawTitle(ACanvas, LLayout, TRectF.Create(0, 0, AWidth, AHeight), LPad, LTitleBandTop);
end;
{$ENDREGION}

end.
