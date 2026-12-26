/// <summary>3D 렌더 파이프라인 — figure 의 3D 트레이스(surface/scatter3d 등)를 씬에 투영해 렌더.
/// 데이터 범위 산출 → 씬 구성 → 경계박스 → 트레이스. 2D 파이프라인과 분기된 진입점.
/// 트레이스 렌더러는 IChartTrace3DRenderer 로 레지스트리에 등록 — 2D(TChartTraceRegistry)와 대칭.
/// 주의: 링크 계약: 2D 와 마찬가지로 렌더러 등록은 각 트레이스 유닛(Charting.Traces.Surface3D 등)의
/// initialization 자가 등록 — 소비자(dpr/dpk)가 사용할 트레이스 유닛을 직접 링크해야 한다.
/// 미링크 타입은 그려지지 않고 ChartWarn 으로 알린다(타입당 1회).</summary>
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
  /// <summary>3D 트레이스 렌더러 계약 — 타입별 1개, 레지스트리에 등록.</summary>
  IChartTrace3DRenderer = interface
    ['{7E2B4D91-6C3A-4F58-9A1D-2E8F5B0C7346}']
    /// <summary>씬에 투영한 프리미티브를 수집기에 추가(트레이스 간 전역 깊이 정렬용).</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList);
    /// <summary>트레이스의 데이터 범위를 씬 경계에 누적(축/씬 구성용).</summary>
    procedure ExtendBounds(const ATrace: TChartTrace;
      var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double);
    /// <summary>컬러바 소스 후보 — 제공하면 True 와 scale/범위/우선순위(낮을수록 우선)를 반환.
    /// AZMin/AZMax 는 씬 전체 z 범위(surface 가 그대로 사용).</summary>
    function  TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
      out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean;
  end;

  /// <summary>3D 렌더러 공통 베이스 — ExtendBounds 기본 구현은 점(X/Y/ZValues) 스캔,
  /// 컬러바 미제공. 격자형(surface)·컬러바 소스는 서브클래스가 override.</summary>
  TChartTrace3DRendererBase = class(TInterfacedObject, IChartTrace3DRenderer)
  public
    /// <summary>트레이스를 씬에 투영해 프리미티브를 APrims 에 모은다. 서브클래스가 구현한다.</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList); virtual; abstract;
    /// <summary>트레이스 점의 X/Y/ZValues 최소·최대를 경계에 누적한다. NaN 점은 제외한다. 격자형 트레이스는 override 한다.</summary>
    procedure ExtendBounds(const ATrace: TChartTrace;
      var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double); virtual;
    /// <summary>기본은 컬러바를 제공하지 않아 False 를 반환한다.</summary>
    function  TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
      out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean; virtual;
  end;

  /// <summary>TraceType 문자열 → 3D 렌더러 매핑. 3D 트레이스 유닛이 initialization 에서 자가 등록.</summary>
  TChartTrace3DRegistry = class
  strict private
    class var GRenderers: TDictionary<string, IChartTrace3DRenderer>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>타입의 3D 렌더러를 찾는다. 등록이 없으면 nil.</summary>
    class function  Find(const ATraceType: string): IChartTrace3DRenderer;
    /// <summary>3D 렌더러가 등록된 타입인지(= 3D 씬 트레이스 판정).</summary>
    class function  IsRegistered(const ATraceType: string): Boolean;
    /// <summary>타입 문자열에 렌더러를 등록한다. 같은 타입이면 기존 등록을 덮어쓴다.</summary>
    class procedure RegisterRenderer(const ATraceType: string; const ARenderer: IChartTrace3DRenderer);
    /// <summary>AModule(패키지)에 든 렌더러를 모두 뺀다. 등록표는 이 패키지에 있어, 렌더러를 등록한 다른 패키지가
    /// 내려간 뒤에도 남는다.</summary>
    class procedure UnregisterModule(AModule: HMODULE);
    /// <summary>미등록 3D 타입을 ChartWarn 으로 알린다 — 타입당 1회(2D WarnUnregistered 와 대칭).</summary>
    class procedure WarnUnregistered(const ATraceType: string);
  end;

  /// <summary>3D figure 렌더 파이프라인 진입점. 인스턴스 없이 클래스 메서드로만 쓴다.</summary>
  TChartPipeline3D = class
  public
    /// <summary>figure 가 3D 트레이스를 포함하는지.</summary>
    class function HasSceneTraces(AFigure: TChartFigure): Boolean;
    /// <summary>3D figure 렌더. 호출자가 BeginDraw/EndDraw 를 감싼다.</summary>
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
