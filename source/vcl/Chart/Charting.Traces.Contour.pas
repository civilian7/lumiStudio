/// <summary>contour 트레이스 — Z 격자에 marching squares 로 등고선(iso line).
/// 레벨별 colorscale 색. X/Y 없으면 인덱스 좌표. 'contour' 자가 등록.</summary>
unit Charting.Traces.Contour;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>contour 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartContourRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Z 를 marching squares 로 훑어 레벨 7개의 등고선을 그린다. 레벨 색은 colorscale 에서 얻는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Color;
{$ENDREGION}

const
  CP_LEVELS = 7;

{$REGION 'TChartContourRenderer'}
procedure TChartContourRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
var
  LRows: Integer;
  LCols: Integer;
  LLevel: Double;
  LColor: TChartColor;

  // 데이터 인덱스(열 c, 행 r) → 화면 좌표
  function SX(AC: Double): Single;
  begin
    if Length(ATrace.X) >= LCols then
    begin
      var LI := Min(Floor(AC), LCols - 1);
      var LHi := Min(LI + 1, LCols - 1);
      Result := ACtx.XScale.Map(ATrace.X[LI] + (ATrace.X[LHi] - ATrace.X[LI]) * (AC - LI));
    end
    else
    begin
      Result := ACtx.XScale.Map(AC);
    end;
  end;

  function SY(AR: Double): Single;
  begin
    if Length(ATrace.Y) >= LRows then
    begin
      var LI := Min(Floor(AR), LRows - 1);
      var LHi := Min(LI + 1, LRows - 1);
      Result := ACtx.YScale.Map(ATrace.Y[LI] + (ATrace.Y[LHi] - ATrace.Y[LI]) * (AR - LI));
    end
    else
    begin
      Result := ACtx.YScale.Map(AR);
    end;
  end;

  function Lerp(V0, V1, AC0, AC1: Double): Double;
  begin
    if V1 = V0 then
    begin
      Result := AC0;
    end
    else
    begin
      Result := AC0 + (LLevel - V0) / (V1 - V0) * (AC1 - AC0);
    end;
  end;

  procedure Seg(AX0, AY0, AX1, AY1: Double);
  begin
    ACanvas.DrawLine(SX(AX0), SY(AY0), SX(AX1), SY(AY1), LColor, 1.5);
  end;

begin
  LRows := Length(ATrace.Z);
  if LRows < 2 then
  begin
    Exit;
  end;

  // 컬럼 수 = 전 행의 최소 길이 — jagged 입력의 범위 밖 접근 방지.
  LCols := Length(ATrace.Z[0]);
  for var R := 1 to LRows - 1 do
  begin
    LCols := Min(LCols, Length(ATrace.Z[R]));
  end;

  if LCols < 2 then
  begin
    Exit;
  end;

  var LMin := Infinity;
  var LMax := NegInfinity;
  for var R := 0 to LRows - 1 do
  begin
    for var C := 0 to LCols - 1 do
    begin
      LMin := Min(LMin, ATrace.Z[R][C]);
      LMax := Max(LMax, ATrace.Z[R][C]);
    end;
  end;

  if LMax <= LMin then
  begin
    Exit;
  end;

  for var L := 1 to CP_LEVELS do
  begin
    LLevel := LMin + (LMax - LMin) * L / (CP_LEVELS + 1);
    LColor := CPColorscale(ATrace.Colorscale, L / (CP_LEVELS + 1));

    for var R := 0 to LRows - 2 do
    begin
      for var C := 0 to LCols - 2 do
      begin
        var LBl := ATrace.Z[R][C];
        var LBr := ATrace.Z[R][C + 1];
        var LTr := ATrace.Z[R + 1][C + 1];
        var LTl := ATrace.Z[R + 1][C];

        var LCase := 0;
        if LBl >= LLevel then
        begin
          LCase := LCase or 1;
        end;

        if LBr >= LLevel then
        begin
          LCase := LCase or 2;
        end;

        if LTr >= LLevel then
        begin
          LCase := LCase or 4;
        end;

        if LTl >= LLevel then
        begin
          LCase := LCase or 8;
        end;

        if (LCase = 0) or (LCase = 15) then
        begin
          Continue;
        end;

        var LBotX := Lerp(LBl, LBr, C, C + 1);
        var LTopX := Lerp(LTl, LTr, C, C + 1);
        var LLeftY := Lerp(LBl, LTl, R, R + 1);
        var LRightY := Lerp(LBr, LTr, R, R + 1);
        var LBotY: Double := R;
        var LTopY: Double := R + 1;
        var LLeftX: Double := C;
        var LRightX: Double := C + 1;

        case LCase of
          1, 14:
            begin
              Seg(LLeftX, LLeftY, LBotX, LBotY);
            end;

          2, 13:
            begin
              Seg(LBotX, LBotY, LRightX, LRightY);
            end;

          3, 12:
            begin
              Seg(LLeftX, LLeftY, LRightX, LRightY);
            end;

          4, 11:
            begin
              Seg(LTopX, LTopY, LRightX, LRightY);
            end;

          6, 9:
            begin
              Seg(LBotX, LBotY, LTopX, LTopY);
            end;

          7, 8:
            begin
              Seg(LLeftX, LLeftY, LTopX, LTopY);
            end;

          5:
            begin
              Seg(LLeftX, LLeftY, LBotX, LBotY);
              Seg(LTopX, LTopY, LRightX, LRightY);
            end;

          10:
            begin
              Seg(LLeftX, LLeftY, LTopX, LTopY);
              Seg(LBotX, LBotY, LRightX, LRightY);
            end;
        end;
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('contour', TChartContourRenderer.Create, [cptGridDomain]);

end.
