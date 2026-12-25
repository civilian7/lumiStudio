unit StockChartTests;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.UITypes,
  System.Classes,
  System.IOUtils,
  System.Math,
  System.Json,
  System.ObjectJson,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Svg,
  Stock.Types,
  Stock.Bars,
  Stock.Periods,
  Stock.Levels,
  Stock.Realtime,
  Stock.Csv,
  Stock.Map,
  Stock.Indicators.Types,
  Stock.Indicators.MA,
  Stock.Indicators.Calc,
  Stock.Indicators,
  Stock.Alerts,
  Stock.Drawings,
  Stock.Replay,
  Stock.Scene,
  Vcl.StockChart,
  Vcl.Bar,
  Stock.Menu,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TStockChartTests = class(TTestCase)
  private
    FScene: TStockScene;
    function Draw: string;
    procedure Picture(const AName: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure PeriodsStartWhereTheyShould;
    procedure BarsJoinIntoLongerOnes;
    procedure TheGapsTellThePeriod;
    procedure RenkoStepsByItsBox;
    procedure RenkoTakesOddPrices;
    procedure LineBreakTurnsOnlyPastThreeLines;
    procedure KagiTurnsByItsReversal;
    procedure ColumnsOfCrossesAndNoughts;
    procedure LiveBarsMatchJoinedOnes;
    procedure CsvReadsKoreanNewestFirst;
    procedure IndicatorsKnownValues;
    procedure EveryIndicatorCounts;
    procedure CountedAgainTheyAreTheSame;
    procedure PanesFollowTheIndicators;
    procedure DateNamesDoNotTouch;
    procedure ManyBarsAreJoinedByThePixel;
    procedure FlatPricesOnALogAxis;
    procedure TheCrossIsDrawnOverThePicture;
    procedure ASessionOverMidnight;
    procedure ClearGround;
    procedure ZoomHoldsTheBarUnderTheMouse;
    procedure ItFollowsNewBars;
    procedure EveryKindDraws;
    procedure LogAxisHasNames;
    procedure EveryToolIsHitWhereItIsDrawn;
    procedure WhatTheNewToolsTell;
    procedure ToolsStayAtTheirBars;
    procedure SettingsComeBack;
    procedure TheControlsSettingsAsJson;
    procedure TheMenuFitsThePlace;
    procedure AlertsRingOnce;
    procedure LongerBarsLieBehind;
    procedure TheMinimapMovesTheView;
    procedure AReplayKnowsNothingLater;
    procedure APeriodOutOfRangeGivesNoValues;
    procedure OldSettingsAreStillRead;
    procedure WhatCouldNotBeRead;
    procedure VolumeIsSharedOverItsPrices;
    procedure MarksLinesAndExtremes;
    procedure AnotherStockBesideIt;
    procedure PriceLinesAreFoundAndMoved;
    procedure PanesTouchAndTheirBorderIsDragged;
    procedure TradesRiseAndFade;
    procedure TheDayAsOneBar;
    procedure OrdersBesideTheDaysBar;
    procedure BarsThatStandOut;
    procedure LevelsThePriceKeepsComingBackTo;
    procedure TrendLinesNotYetBroken;
    procedure TheHoursOfTheMarket;
    procedure TheLimitsOfTheDay;
    procedure TheChangeAndTheBarUnderTheMouse;
    procedure DrawnWithTheMouse;
    procedure KeysAndSplitter;
    procedure ATickGrowsTheLastBar;
    procedure WithoutTheOtherChart;
  end;

implementation

const
  PICTURE_WIDTH = 900;
  PICTURE_HEIGHT = 560;

function Sample(ACount: Integer; AIsMinutes: Boolean = False): TStockBarArray;
begin
  SetLength(Result, ACount);
  var LClose: Double := 50000;
  var LDay := EncodeDate(2025, 3, 3);
  for var I := 0 to ACount - 1 do
  begin
    while DayOfWeek(LDay) in [1, 7] do
    begin
      LDay := LDay + 1;
    end;

    var LOpen := LClose;
    LClose := Round((LOpen + Sin(I * 0.07) * 600 + Sin(I * 1.7) * 500 + Sin(I * 0.9) * 300 + 20) / 100) * 100;
    var LTime := if AIsMinutes then EncodeDate(2025, 3, 3) + EncodeTime(9, 0, 0, 0) + I / MinsPerDay else LDay;
    var LReach := 200 + Round(Abs(Sin(I * 2.3)) * 5) * 100;
    Result[I] := TStockBar.Make(StockTime(LTime + 0.1 / SecsPerDay), LOpen, Max(LOpen, LClose) + LReach, Min(LOpen, LClose) - LReach,
      LClose, 800000 + Round(Abs(Sin(I * 1.1)) * 900000));
    LDay := LDay + 1;
  end;
end;

procedure TStockChartTests.SetUp;
begin
  FScene := TStockScene.Create;
  FScene.Bars.SetData(Sample(400));
end;

procedure TStockChartTests.TearDown;
begin
  FreeAndNil(FScene);
end;

function TStockChartTests.Draw: string;
begin
  var LSvg := TSvgCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
  try
    LSvg.BeginDraw;
    FScene.Render(LSvg, TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT));
    LSvg.EndDraw;
    Result := LSvg.AsSvg;
  finally
    LSvg.Free;
  end;
end;

procedure TStockChartTests.Picture(const AName: string);
begin
  var LFolder := GetEnvironmentVariable('LUMI_STOCK_PICTURES');
  if LFolder = '' then
  begin
    Exit;
  end;

  var LBitmap := TD2DBitmapCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
  try
    LBitmap.BeginDraw;
    FScene.Render(LBitmap, TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT));
    LBitmap.EndDraw;
    LBitmap.SaveToPng(TPath.Combine(LFolder, AName + '.png'));
  finally
    LBitmap.Free;
  end;
end;

procedure TStockChartTests.PeriodsStartWhereTheyShould;
begin
  AssertEquals('5 minutes', Int64(20250305093500), TStockPeriods.StartOf(20250305093959, stfMinute, 5));
  AssertEquals('90 minutes', Int64(20250305090000), TStockPeriods.StartOf(20250305102959, stfMinute, 90));
  AssertEquals('10 seconds', Int64(20250305093950), TStockPeriods.StartOf(20250305093959, stfSecond, 10));
  AssertEquals('day', Int64(20250305000000), TStockPeriods.StartOf(20250305093959, stfDay));
  AssertEquals('week, its Monday', Int64(20250303000000), TStockPeriods.StartOf(20250309235959, stfWeek));
  AssertEquals('week over a year''s end', Int64(20241230000000), TStockPeriods.StartOf(20250102000000, stfWeek));
  AssertEquals('month', Int64(20250301000000), TStockPeriods.StartOf(20250331093959, stfMonth));
  AssertEquals('year', Int64(20250101000000), TStockPeriods.StartOf(20251231093959, stfYear));
end;

procedure TStockChartTests.BarsJoinIntoLongerOnes;
begin
  var LJoined := TStockPeriods.Aggregate([TStockBar.Make(20250303000000, 10, 12, 9, 11, 100),
    TStockBar.Make(20250304000000, 11, 15, 10, 14, 50), TStockBar.Make(20250310000000, 14, 14, 8, 9, 30)], stfWeek);
  AssertEquals('weeks', 2, Length(LJoined));
  AssertEquals('open', 10.0, LJoined[0].Open, 0);
  AssertEquals('high', 15.0, LJoined[0].High, 0);
  AssertEquals('low', 9.0, LJoined[0].Low, 0);
  AssertEquals('close', 14.0, LJoined[0].Close, 0);
  AssertEquals('volume', 150.0, LJoined[0].Volume, 0);
  AssertEquals('5 minutes', 80, Length(TStockPeriods.Aggregate(Sample(400, True), stfMinute, 5)));
end;

procedure TStockChartTests.TheGapsTellThePeriod;
begin
  var LFrame: TStockTimeFrame;
  var LCount: Integer;
  TStockPeriods.Guess(Sample(30), LFrame, LCount);
  AssertTrue('days', (LFrame = stfDay) and (LCount = 1));
  TStockPeriods.Guess(TStockPeriods.Aggregate(Sample(60, True), stfMinute, 5), LFrame, LCount);
  AssertTrue('5 minutes', (LFrame = stfMinute) and (LCount = 5));
  TStockPeriods.Guess(TStockPeriods.Aggregate(Sample(200), stfWeek), LFrame, LCount);
  AssertTrue('weeks', LFrame = stfWeek);
  TStockPeriods.Guess(TStockPeriods.Aggregate(Sample(200), stfMonth), LFrame, LCount);
  AssertTrue('months', LFrame = stfMonth);
end;

function Closes(const AValues: array of Double): TStockBarArray;
begin
  SetLength(Result, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    Result[I] := TStockBar.Make(StockTime(EncodeDate(2025, 3, 3) + I), AValues[I], AValues[I], AValues[I], AValues[I], 1);
  end;
end;

{ prices that are no numbers, or too far for the box, make no brick and raise nothing }
procedure TStockChartTests.RenkoTakesOddPrices;
begin
  var LBars := Closes([NaN, 100, 125, Infinity, 95]);
  for var I := 0 to High(LBars) do
  begin
    LBars[I].Volume := 10;
  end;

  var LBricks := TStockPeriods.Renko(LBars, 10);
  AssertEquals('bricks', 3, Length(LBricks));
  AssertEquals('from the first price that is one', 110.0, LBricks[0].Close, 0);
  AssertEquals('the volume up to its bar', 30.0, LBricks[0].Volume, 0);
  AssertEquals('once', 0.0, LBricks[1].Volume, 0);
  AssertEquals('and what passed since', 20.0, LBricks[2].Volume, 0);
  AssertEquals('the time of its bar', LBars[4].Time, LBricks[2].Time);
  AssertEquals('a price too far for the box', 0, Length(TStockPeriods.Renko(Closes([1e300, 1e300]), 1e-10)));
  AssertEquals('no price at all', 0, Length(TStockPeriods.Renko(Closes([NaN, NaN]), 10)));
end;

procedure TStockChartTests.RenkoStepsByItsBox;
begin
  var LBricks := TStockPeriods.Renko(Closes([100, 125, 118, 109, 95]), 10);
  // up to 110 and 120; 118 is inside; down only from the last brick's bottom (110): 109 is not a whole box, 95 is one
  AssertEquals('bricks', 3, Length(LBricks));
  AssertEquals('first', 110.0, LBricks[0].Close, 0);
  AssertEquals('second', 120.0, LBricks[1].Close, 0);
  AssertEquals('turned from', 110.0, LBricks[2].Open, 0);
  AssertEquals('turned to', 100.0, LBricks[2].Close, 0);
  AssertTrue('a box is chosen', TStockPeriods.BoxOf(Sample(50)) > 0);
end;

procedure TStockChartTests.KagiTurnsByItsReversal;
begin
  var LBars: TStockBarArray := nil;
  for var LClose in [100.0, 102, 110, 107, 112, 105, 103, 104, 109, 120] do
  begin
    LBars := LBars + [TStockBar.Make(20250301000000 + Length(LBars) * 1000000, LClose, LClose, LClose, LClose, 10)];
  end;

  // up to 112 (a fall of 3 does not turn it), down to 103, up to 120
  var LLines := TStockPeriods.Kagi(LBars, 5);
  AssertEquals('three lines', 3, Length(LLines));
  AssertTrue('the first', (LLines[0].Open = 100) and (LLines[0].Close = 112));
  AssertTrue('the second starts where it ended', (LLines[1].Open = 112) and (LLines[1].Close = 103));
  AssertTrue('the third', (LLines[2].Open = 103) and (LLines[2].Close = 120));
  AssertEquals('time of the turn', LBars[5].Time, LLines[1].Time);
  AssertEquals('no volume is lost', 100, LLines[0].Volume + LLines[1].Volume + LLines[2].Volume, 0);
  AssertEquals('never far enough: one line', 1, Length(TStockPeriods.Kagi(LBars, 1000)));
  AssertEquals('two in a hundred', 2.4, TStockPeriods.ReversalOf(LBars), 1E-9);
  AssertEquals('no reversal', 0, Length(TStockPeriods.Kagi(LBars, 0)));
end;

procedure TStockChartTests.ColumnsOfCrossesAndNoughts;
begin
  var LBars: TStockBarArray := nil;
  for var LClose in [100.0, 104.9, 131, 112, 108, 95, 101, 126] do
  begin
    LBars := LBars + [TStockBar.Make(20250301000000 + Length(LBars) * 1000000, LClose, LClose, LClose, LClose, 10)];
  end;

  // boxes of ten: crosses at 100..130; 112 is one box down, 108 two, 95 three: noughts at 120..100; 126 is two boxes up only
  var LColumns := TStockPeriods.PointFigure(LBars, 10, 3);
  AssertEquals('two columns', 2, Length(LColumns));
  AssertTrue('crosses', (LColumns[0].Low = 100) and (LColumns[0].High = 130) and (LColumns[0].Close = 130));
  AssertTrue('noughts, one box below the top', (LColumns[1].High = 120) and (LColumns[1].Low = 100) and (LColumns[1].Close = 100));
  AssertEquals('time of the turn', LBars[5].Time, LColumns[1].Time);

  // two boxes are enough when asked: down at 108, up again at 126
  LColumns := TStockPeriods.PointFigure(LBars, 10, 2);
  AssertEquals('three columns', 3, Length(LColumns));
  AssertTrue('one box above the bottom', (LColumns[2].Low = 110) and (LColumns[2].High = 120));
  AssertEquals('no box', 0, Length(TStockPeriods.PointFigure(LBars, 0)));
end;

procedure TStockChartTests.LineBreakTurnsOnlyPastThreeLines;
begin
  // three lines up (100-110-120-130): 115 does not turn it, 99 does and starts at the last line's open
  var LLines := TStockPeriods.LineBreak(Closes([100, 110, 120, 130, 115, 99]));
  AssertEquals('lines', 4, Length(LLines));
  AssertEquals('turned from', 120.0, LLines[3].Open, 0);
  AssertEquals('turned to', 99.0, LLines[3].Close, 0);
end;

procedure TStockChartTests.LiveBarsMatchJoinedOnes;
begin
  var LMade: TStockBarArray := nil;
  var LBuilder := TStockRealtimeBarBuilder.CreateTime(stfMinute, 5);
  try
    LBuilder.OnBarCompleted := procedure(const ABar: TStockBar)
      begin
        LMade := LMade + [ABar];
      end;
    var LTicks := Sample(31, True);
    for var LTick in LTicks do
    begin
      LBuilder.AddTick(LTick.Time, LTick.Close, LTick.Volume);
    end;

    var LFlat: TStockBarArray := nil;
    for var LTick in LTicks do
    begin
      LFlat := LFlat + [TStockBar.Make(LTick.Time, LTick.Close, LTick.Close, LTick.Close, LTick.Close, LTick.Volume)];
    end;

    var LJoined := TStockPeriods.Aggregate(LFlat, stfMinute, 5);
    AssertEquals('finished bars', Length(LJoined) - 1, Length(LMade));
    for var I := 0 to High(LMade) do
    begin
      AssertEquals('time', LJoined[I].Time, LMade[I].Time);
      AssertEquals('high', LJoined[I].High, LMade[I].High, 0);
      AssertEquals('volume', LJoined[I].Volume, LMade[I].Volume, 0);
    end;
  finally
    LBuilder.Free;
  end;
end;

procedure TStockChartTests.CsvReadsKoreanNewestFirst;
begin
  var LFile := TPath.Combine(TPath.GetTempPath, 'lumi-stock-test.csv');
  TFile.WriteAllText(LFile, '일자,시가,고가,저가,종가,거래량'#13#10'2025-03-04,"52,000","53,000","51,000","52,500","1,234"'#13#10 +
    '2025-03-03,51000,52000,50000,51500,900'#13#10, TEncoding.UTF8);
  try
    var LBars := TStockCsv.LoadFromFile(LFile);
    AssertEquals('bars', 2, Length(LBars));
    AssertEquals('oldest first', Int64(20250303000000), LBars[0].Time);
    AssertEquals('a number with commas', 52500.0, LBars[1].Close, 0);
    AssertEquals('volume', 1234.0, LBars[1].Volume, 0);
  finally
    TFile.Delete(LFile);
  end;
end;

procedure TStockChartTests.IndicatorsKnownValues;
begin
  var LBars := TStockBars.Create;
  var LManager := TStockIndicatorManager.Create;
  try
    LBars.SetData(Closes([44.34, 44.09, 44.15, 43.61, 44.33, 44.83, 45.10, 45.42, 45.84, 46.08, 45.89, 46.03, 45.61, 46.28, 46.28]));
    var LMean := LManager.Add('SMA');
    LMean.SetParam('period', 5);
    var LStrength := LManager.Add('RSI');
    LManager.Recalculate(LBars);
    AssertTrue('no mean before five', IsNan(LMean.Series[0].Values[3]));
    AssertEquals('mean of five', 44.104, LMean.Series[0].Values[4], 0.0001);
    // Wilder's worked example
    AssertEquals('RSI(14)', 70.46, LStrength.Series[0].Values[14], 0.1);
  finally
    LManager.Free;
    LBars.Free;
  end;
end;

procedure TStockChartTests.EveryIndicatorCounts;
begin
  for var LCount in TArray<Integer>.Create(0, 1, 7, 300) do
  begin
    var LBars := TStockBars.Create;
    var LManager := TStockIndicatorManager.Create;
    try
      LBars.SetData(Sample(LCount));
      for var LDef in LManager.ListDefs do
      begin
        LManager.Clear;
        var LIndicator := LManager.Add(LDef.TypeName);
        try
          LManager.Recalculate(LBars);
        except
          on E: Exception do
            Fail(Format('%s over %d bars: %s', [LDef.TypeName, LCount, E.Message]));
        end;

        if LCount < 300 then
        begin
          Continue;
        end;

        var LNumbers := 0;
        for var LSeries in LIndicator.Series do
        begin
          AssertFalse(LDef.TypeName + ' is shown', LSeries.Hidden);
          for var LValue in LSeries.Values do
          begin
            if IsInfinite(LValue) then
            begin
              Fail(LDef.TypeName + ': infinite');
            end;

            if not IsNan(LValue) then
            begin
              Inc(LNumbers);
            end;
          end;
        end;

        AssertTrue(LDef.TypeName + ' has values', LNumbers > 0);
      end;

      if LCount = 0 then
      begin
        AssertTrue('some 130', Length(LManager.ListDefs) > 120);
      end;
    finally
      LManager.Free;
      LBars.Free;
    end;
  end;
end;

{ a function's array that is not filled whole would show what an earlier count left there }
procedure TStockChartTests.CountedAgainTheyAreTheSame;
begin
  var LBars := TStockBars.Create;
  var LOther := TStockBars.Create;
  var LManager := TStockIndicatorManager.Create;
  try
    LBars.SetData(Sample(300));
    LOther.SetData(Closes([5, 9, 2, 7, 7, 1, 30, 4]));
    for var LDef in LManager.ListDefs do
    begin
      LManager.Clear;
      var LIndicator := LManager.Add(LDef.TypeName);
      LManager.Recalculate(LBars);
      var LFirst := LIndicator.Series;
      for var I := 0 to High(LFirst) do
      begin
        LFirst[I].Values := Copy(LFirst[I].Values);
      end;

      LManager.Recalculate(LOther);
      LManager.Recalculate(LBars);
      for var I := 0 to High(LFirst) do
      begin
        for var J := 0 to High(LFirst[I].Values) do
        begin
          var LWas := LFirst[I].Values[J];
          var LIs := LIndicator.Series[I].Values[J];
          if (IsNan(LWas) <> IsNan(LIs)) or (not IsNan(LWas) and (LWas <> LIs)) then
          begin
            Fail(Format('%s, series %d at %d: %g, then %g', [LDef.TypeName, I, J, LWas, LIs]));
          end;
        end;
      end;
    end;
  finally
    LManager.Free;
    LOther.Free;
    LBars.Free;
  end;
end;

procedure TStockChartTests.PanesFollowTheIndicators;
begin
  FScene.Indicators.Add('PriceMA');
  FScene.Indicators.Add('RSI');
  FScene.Indicators.Add('MACD');
  var LSvg := Draw;
  AssertEquals('price, volume, RSI, MACD', 4, Length(FScene.Panes));
  AssertEquals('RSI from 0', 0.0, FScene.Panes[2].Map.Low, 0);
  AssertEquals('RSI to 100', 100.0, FScene.Panes[2].Map.High, 0);
  for var LPane in FScene.Panes do
  begin
    AssertEquals('left', FScene.Panes[0].Map.Plot.Left, LPane.Map.Plot.Left, 0.01);
    AssertEquals('right', FScene.Panes[0].Map.Plot.Right, LPane.Map.Plot.Right, 0.01);
  end;

  AssertTrue('price is the tallest', FScene.Panes[0].Map.Plot.Height > 2 * FScene.Panes[1].Map.Plot.Height);
  AssertTrue('its name and number', LSvg.Contains('RSI (14)'));
  AssertTrue('and its value', LSvg.Contains('Signal '));
  Picture('panes-light');
  FScene.Colors := TStockColors.DefaultDark;
  FScene.Cross := Default(TStockCross);
  var LCross := FScene.Cross;
  LCross.IsOn := True;
  LCross.X := 400;
  LCross.Y := 200;
  FScene.Cross := LCross;
  Picture('panes-dark-cross');
  FScene.ShowVolume := False;
  Draw;
  AssertEquals('without the volume', 3, Length(FScene.Panes));
end;

procedure TStockChartTests.DateNamesDoNotTouch;
begin
  for var LCount in TArray<Integer>.Create(20, 100, 400) do
  begin
    FScene.ShowLast(LCount);
    var LSvg := Draw;
    AssertTrue('a month or a year is named', LSvg.Contains('2025/') or LSvg.Contains('>2026<') or LSvg.Contains('/'));
    Picture('days-' + LCount.ToString);
  end;

  FScene.Bars.SetData(Sample(400, True));
  FScene.ShowLast(200);
  AssertTrue('hours', Draw.Contains('>15:00<'));
  Picture('minutes');
end;

{ a clear picture has the paper nowhere, but the same bars }
procedure TStockChartTests.ClearGround;
begin
  FScene.Bars.SetData(Sample(60, True));
  FScene.ShowLast(0);
  var LPainted := Draw;
  FScene.IsClear := True;
  var LClear := Draw;
  AssertTrue('less is painted', Length(LClear) < Length(LPainted));
  FScene.IsClear := False;
  AssertEquals('and back again', LPainted, Draw);
end;

{ 20,000 bars in some 850 px: a line passes a px twice at most, and its highest value is still there }
procedure TStockChartTests.ManyBarsAreJoinedByThePixel;
begin
  FScene.Bars.SetData(Sample(20000, True));
  FScene.Indicators.Add('SMA');
  FScene.ShowLast(0);
  AssertTrue('a small picture', Length(Draw) < 400000);
  FScene.Kind := sckLine;
  AssertTrue('a small line', Length(Draw) < 400000);
end;

{ a halted stock: every price the same, and an average that differs from it in the last place only }
procedure TStockChartTests.FlatPricesOnALogAxis;
const
  AVERAGES: array[0..3] of string = ('GMMA', 'ALMA', 'MAMA', 'T3');
begin
  var LBars := Sample(300);
  for var I := 0 to High(LBars) do
  begin
    LBars[I] := TStockBar.Make(LBars[I].Time, 100, 100, 100, 100, 0);
  end;

  FScene.Bars.SetData(LBars);
  FScene.IsLog := True;
  for var LName in AVERAGES do
  begin
    FScene.Indicators.Add(LName);
    AssertTrue(LName + ' is drawn', Length(Draw) > 1000);
    var LMap := FScene.Panes[0].Map;
    AssertTrue(LName + ' has room about the price', (LMap.Low < 99.5) and (LMap.High > 100.5));
  end;
end;

{ what follows the mouse is apart from the picture, so that moving it does not draw the bars again }
procedure TStockChartTests.TheCrossIsDrawnOverThePicture;

  function Drawn(AIsGround, AIsOver: Boolean): Integer;
  begin
    var LSvg := TSvgCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
    try
      var LArea := TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT);
      LSvg.BeginDraw;
      if AIsGround then
      begin
        FScene.RenderGround(LSvg, LArea);
      end;

      if AIsOver then
      begin
        FScene.RenderOver(LSvg, LArea);
      end;

      LSvg.EndDraw;
      Result := Length(LSvg.AsSvg);
    finally
      LSvg.Free;
    end;
  end;

begin
  var LEmpty := Drawn(False, False);
  var LWhole := Drawn(True, False);
  AssertEquals('nothing over it without a cross', LEmpty, Drawn(False, True));
  AssertEquals('all of it is the picture', LWhole, Length(Draw));

  var LCross := Default(TStockCross);
  LCross.IsOn := True;
  LCross.X := 300;
  LCross.Y := 120;
  FScene.Cross := LCross;
  var LGround := Drawn(True, False);
  var LOver := Drawn(False, True);
  AssertTrue('the values leave the picture', LGround < LWhole);
  AssertTrue('and follow the cross', LOver > LEmpty + 500);
  { but for the numbers of the clips, which are counted anew in each picture }
  AssertEquals('both make the whole', Length(Draw) - LEmpty, (LGround - LEmpty) + (LOver - LEmpty), 100);

  LCross.X := 310;
  FScene.Cross := LCross;
  AssertEquals('the picture stays as the cross moves', LGround, Drawn(True, False));

  FScene.Bars.SetData(Sample(50));
  AssertTrue('new bars need the picture again', FScene.NeedsGround);
  AssertEquals('and nothing is drawn over the old one', LEmpty, Drawn(False, True));
end;

procedure TStockChartTests.ZoomHoldsTheBarUnderTheMouse;
begin
  Draw;
  var LBefore := FScene.Panes[0].Map.BarAt(300);
  FScene.Zoom(300, 0.8);
  Draw;
  AssertEquals('the same bar', LBefore, FScene.Panes[0].Map.BarAt(300), 0.01);
  FScene.Pan(-100000);
  Draw;
  AssertTrue('some bars stay in sight', FScene.First + FScene.VisibleCount >= 5);
  FScene.Pan(100000);
  AssertTrue('and at the end', FScene.First <= 400);
  for var I := 1 to 60 do
  begin
    FScene.Zoom(300, 0.8);
  end;

  AssertTrue('not to nothing', FScene.VisibleCount >= 5);
end;

procedure TStockChartTests.ItFollowsNewBars;
begin
  FScene.ShowLast(50);
  var LFirst := FScene.First;
  FScene.Bars.Append(TStockBar.Make(20300101000000, 1, 2, 1, 2, 5));
  Draw;
  AssertEquals('one bar on', LFirst + 1, FScene.First, 0.001);
  FScene.Pan(-100);
  LFirst := FScene.First;
  FScene.Bars.Append(TStockBar.Make(20300102000000, 1, 2, 1, 2, 5));
  Draw;
  AssertEquals('looking at the past it stays', LFirst, FScene.First, 0.001);
end;

procedure TStockChartTests.EveryKindDraws;
begin
  for var LKind := Low(TStockChartKind) to High(TStockChartKind) do
  begin
    FScene.Kind := LKind;
    var LSvg := Draw;
    AssertTrue(STOCK_CHART_KIND_NAMES[LKind], FScene.Shown.Count > 0);
    AssertFalse(STOCK_CHART_KIND_NAMES[LKind] + ': a number', LSvg.Contains('NAN') or LSvg.Contains('INF'));
    Picture('kind-' + STOCK_CHART_KIND_NAMES[LKind]);
  end;

  // a pixel for several bars, and prices that never move
  for var LKind := Low(TStockChartKind) to High(TStockChartKind) do
  begin
    FScene.Kind := LKind;
    FScene.Bars.SetData(Sample(6000));
    FScene.ShowLast(0);
    AssertFalse(STOCK_CHART_KIND_NAMES[LKind] + ': many', Draw.Contains('NAN'));
    var LFlat: TStockBarArray := nil;
    for var I := 0 to 9 do
    begin
      LFlat := LFlat + [TStockBar.Make(20250301000000 + I * 1000000, 100, 100, 100, 100, 0)];
    end;

    FScene.Bars.SetData(LFlat);
    AssertFalse(STOCK_CHART_KIND_NAMES[LKind] + ': flat', Draw.Contains('NAN'));
  end;

  FScene.Bars.SetData(Sample(400));
  FScene.Kind := sckCandle;
  FScene.Frame := stfWeek;
  Draw;
  AssertEquals('weeks', 80, FScene.Shown.Count);
  FScene.Bars.Clear;
  Draw;
  AssertEquals('empty', 0, FScene.Shown.Count);
end;

procedure TStockChartTests.LogAxisHasNames;
begin
  FScene.IsLog := True;
  Draw;
  var LMap := FScene.Panes[0].Map;
  AssertTrue('log', LMap.IsLog);
  AssertEquals('there and back', 50000.0, LMap.ValueAt(LMap.Y(50000)), 1);
  Picture('log');
end;

function PointAt(ABar: TStockBar; APrice: Double): TStockPoint;
begin
  Result := Default(TStockPoint);
  Result.Time := ABar.Time;
  Result.Price := APrice;
end;

procedure TStockChartTests.WhatTheNewToolsTell;

  function TextOf(AKind: TStockDrawingKind; const APrices: array of Double): string;
  begin
    FScene.Drawings.Clear;
    var LPoints: TStockPoints := nil;
    for var I := 0 to High(APrices) do
    begin
      LPoints := LPoints + [PointAt(FScene.Shown[320 + I * 20], APrices[I])];
    end;

    Result := '';
    for var LLabel in FScene.Drawings.Add(AKind, LPoints).ShapeOn(FScene.Panes[0].Map, '0').Labels do
    begin
      Result := Result + LLabel.Text + '|';
    end;
  end;

begin
  FScene.ShowLast(100);
  Draw;
  var LText := TextOf(dkLongPosition, [100, 120, 90]);
  AssertTrue('gain: ' + LText, LText.Contains('120 (+20.00%)') and LText.Contains('90 (-10.00%)') and LText.Contains('2.00|'));
  LText := TextOf(dkShortPosition, [100, 80, 110]);
  AssertTrue('sold first: ' + LText, LText.Contains('80 (+20.00%)') and LText.Contains('110 (-10.00%)'));
  AssertTrue('no risk, no ratio', TextOf(dkLongPosition, [100, 120, 100]).EndsWith('-|'));
  AssertEquals('steps', '-10%  900|-5%  950|1000|+5%  1050|+10%  1100|', TextOf(dkPriceSteps, [1000]));
  AssertEquals('back from the end', '0%  400|33.3%  300|50%  250|66.7%  200|100%  100|', TextOf(dkPercentRetracement, [100, 400]));

  // the fitted line is the middle of the channel
  var LFrom := PointAt(FScene.Shown[320], 100);
  var LTo := PointAt(FScene.Shown[360], 100);
  var LMap := FScene.Panes[0].Map;
  var LLine := FScene.Drawings.Add(dkRegressionLine, [LFrom, LTo]).ShapeOn(LMap, '0').Strokes[0];
  var LMiddle := FScene.Drawings.Add(dkRegressionChannel, [LFrom, LTo]).ShapeOn(LMap, '0').Strokes[2];
  AssertEquals('starts', LMiddle.Points[0].Y, LLine.Points[0].Y, 0.01);
  AssertEquals('ends', LMiddle.Points[1].Y, LLine.Points[1].Y, 0.01);
  AssertTrue('too few bars still draw', FScene.Drawings.Add(dkRegressionLine, [LFrom, LFrom]).ShapeOn(LMap, '0').Strokes <> nil);

  // an arc bulges upwards whichever end comes first
  for var LIsBack in [False, True] do
  begin
    var LLeft := PointAt(FScene.Shown[330], LMap.Low);
    var LRight := PointAt(FScene.Shown[350], LMap.Low);
    var LEnds: TStockPoints := if LIsBack then [LRight, LLeft] else [LLeft, LRight];
    var LArc := FScene.Drawings.Add(dkArc, LEnds).ShapeOn(LMap, '0').Strokes[0].Points;
    AssertTrue('upwards', LArc[32].Y < LArc[0].Y - 5);
  end;
end;

procedure TStockChartTests.EveryToolIsHitWhereItIsDrawn;
begin
  FScene.ShowLast(100);
  Draw;
  for var LKind := Low(TStockDrawingKind) to High(TStockDrawingKind) do
  begin
    FScene.Drawings.Clear;
    FScene.Selected := nil;
    var LMap := FScene.Panes[0].Map;
    var LPoints: TStockPoints := nil;
    for var I := 0 to Max(2, LKind.PointsNeeded) - 1 do
    begin
      if (I < LKind.PointsNeeded) or (LKind = dkFreehand) then
      begin
        var LPart := if Odd(I) then 0.65 else 0.35 + I * 0.02;
        LPoints := LPoints + [PointAt(FScene.Shown[320 + I * 11], LMap.Low + (LMap.High - LMap.Low) * LPart)];
      end;
    end;

    var LDrawing := FScene.Drawings.Add(LKind, LPoints);
    LDrawing.Text := 'text';
    Draw;
    LMap := FScene.Panes[0].Map;
    var LShape := LDrawing.ShapeOn(LMap, '0');
    AssertTrue(LKind.Name + ' draws', (LShape.Strokes <> nil) or (LShape.Labels <> nil));
    AssertTrue(LKind.Name + ' has a name', LKind.Caption <> '');
    var LAt := if LShape.Labels <> nil then LShape.Labels[0].At else TPointF.Create(0, 0);
    if LShape.Strokes <> nil then
    begin
      // the middle of a piece of it that is in sight
      for var LStroke in LShape.Strokes do
      begin
        for var J := 1 to High(LStroke.Points) do
        begin
          for var K := 1 to 9 do
          begin
            var LTry := TPointF.Create(LStroke.Points[J - 1].X + (LStroke.Points[J].X - LStroke.Points[J - 1].X) * K / 10,
              LStroke.Points[J - 1].Y + (LStroke.Points[J].Y - LStroke.Points[J - 1].Y) * K / 10);
            if LMap.Plot.Contains(LTry) then
            begin
              LAt := LTry;
            end;
          end;
        end;
      end;
    end;

    var LPoint: Integer;
    AssertTrue(LKind.Name + ' is hit', FScene.DrawingAt(LAt.X + 1, LAt.Y, LPoint) = LDrawing);
    AssertTrue(LKind.Name + ' is not hit away from it', FScene.DrawingAt(LMap.Plot.Left + 1, LMap.Plot.Bottom - 1, LPoint) = nil);
    FScene.Selected := LDrawing;
    Picture('tool-' + LKind.Name);
  end;
end;

procedure TStockChartTests.ToolsStayAtTheirBars;
begin
  Draw;
  var LBar := FScene.Shown[350];
  var LPoint := PointAt(LBar, 50000);
  FScene.Drawings.Add(dkHorizontalLine, [LPoint]);
  AssertEquals('its bar', 350.0, FScene.Panes[0].Map.BarOf(LPoint), 0);
  // earlier bars come: the number changes, the tool does not
  FScene.Bars.UpdateOrInsert(TStockBar.Make(20240101000000, 50000, 50100, 49900, 50000, 10));
  Draw;
  AssertEquals('after an earlier bar', 351.0, FScene.Panes[0].Map.BarOf(LPoint), 0);
  FScene.Frame := stfMonth;
  Draw;
  var LMonth := FScene.Shown[Round(FScene.Panes[0].Map.BarOf(LPoint))].Time;
  AssertEquals('in its month', LBar.Time div 100000000, LMonth div 100000000);
end;

procedure TStockChartTests.SettingsComeBack;
begin
  FScene.Kind := sckHeikinAshi;
  FScene.Frame := stfWeek;
  FScene.IsLog := True;
  FScene.Indicators.Add('RSI').SetParam('period', 9);
  Draw;
  FScene.DragSplitter(0, FScene.Panes[0].Map.Plot.Bottom - 60);
  var LDrawing := FScene.Drawings.Add(dkFibRetracement, [PointAt(FScene.Shown[10], 50000), PointAt(FScene.Shown[20], 52000.5)]);
  LDrawing.Color := $112233;
  LDrawing.Dash := sdDot;
  LDrawing.Locked := True;
  Draw;
  var LHeight := FScene.Panes[1].Map.Plot.Height;
  var LJson := FScene.ToJson;
  var LOther := TStockScene.Create;
  try
    LOther.LoadJson(LJson);
    AssertEquals('the same again', LJson, LOther.ToJson);
    AssertTrue('kind', (LOther.Kind = sckHeikinAshi) and (LOther.Frame = stfWeek) and LOther.IsLog);
    AssertEquals('parameter', 9.0, LOther.Indicators.Instances[0].GetParam('period', 0), 0);
    AssertEquals('color', $112233, Integer(LOther.Drawings[0].Color));
    AssertEquals('price', 52000.5, LOther.Drawings[0].Points[1].Price, 0);
    AssertTrue('dash and lock', (LOther.Drawings[0].Dash = sdDot) and LOther.Drawings[0].Locked);
    FScene.Free;
    FScene := LOther;
    LOther := nil;
    FScene.Bars.SetData(Sample(400));
    Draw;
    AssertEquals('pane height', LHeight, FScene.Panes[1].Map.Plot.Height, 1);
  finally
    LOther.Free;
  end;

  try
    FScene.LoadJson('{ not json');
    Fail('not JSON is refused');
  except
    on E: EArgumentException do
      AssertTrue('refused', True);
  end;
end;

function MouseAt(AX, AY: Single): LPARAM;
begin
  Result := MakeLong(Round(AX), Round(AY));
end;

procedure Send(AChart: TStockChart; AMessage: Cardinal; AKeys: WPARAM; AX, AY: Single);
begin
  SendMessage(GetParentForm(AChart).Handle, AMessage, AKeys, MouseAt(AX, AY));
end;

procedure Drag(AChart: TStockChart; AFromX, AFromY, AToX, AToY: Single);
begin
  Send(AChart, WM_LBUTTONDOWN, MK_LBUTTON, AFromX, AFromY);
  Send(AChart, WM_MOUSEMOVE, MK_LBUTTON, (AFromX + AToX) / 2, (AFromY + AToY) / 2);
  Send(AChart, WM_MOUSEMOVE, MK_LBUTTON, AToX, AToY);
  Send(AChart, WM_LBUTTONUP, 0, AToX, AToY);
end;

function NewChart(AForm: TForm): TStockChart;
begin
  AForm.BorderStyle := bsNone;
  AForm.SetBounds(-4000, 0, 940, 640);
  Result := TStockChart.Create(AForm);
  Result.Parent := AForm;
  Result.SetBounds(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT);
  Result.Bars.SetData(Sample(400));
  AForm.Show;
  Result.SaveToSvg(TPath.Combine(TPath.GetTempPath, 'lumi-stock-test.svg'));
end;

type
  TReplayLog = class
    Count: Integer;
    procedure Note(ASender: TObject);
  end;

procedure TReplayLog.Note(ASender: TObject);
begin
  Inc(Count);
end;

type
  { the mouse, without a window under it }
  TChartMouse = class(TStockChart);

procedure TStockChartTests.TheMinimapMovesTheView;
var
  LChart: TChartMouse;

  { from one place to another over the minimap, in pixels of a chart at 96 dots per inch }
  procedure Drag(AFrom, ATo: Single);
  begin
    var LFrom := Round(AFrom * LChart.CurrentPPI / 96);
    var LTo := Round(ATo * LChart.CurrentPPI / 96);
    var LAtY := MulDiv(380, LChart.CurrentPPI, 96);
    LChart.MouseDown(mbLeft, [], LFrom, LAtY);
    LChart.MouseMove([ssLeft], LTo, LAtY);
    LChart.MouseUp(mbLeft, [], LTo, LAtY);
  end;

  procedure Render;
  begin
    var LSvg := TSvgCanvas.Create(600, 400);
    try
      LSvg.BeginDraw;
      LChart.Scene.Render(LSvg, TRectF.Create(0, 0, 600, 400));
      LSvg.EndDraw;
    finally
      LSvg.Free;
    end;
  end;

begin
  { in the scene: where things are }
  FScene.Bars.SetData(Sample(400));
  FScene.ShowLast(100);
  Draw;
  AssertTrue('none', FScene.MinimapAt(300, PICTURE_HEIGHT - 20) = smpNone);
  var LTall := FScene.Panes[High(FScene.Panes)].Map.Plot.Bottom;
  FScene.ShowMinimap := True;
  AssertFalse('a number', Draw.Contains('NAN'));
  Picture('minimap');
  AssertTrue('room is made', FScene.Panes[High(FScene.Panes)].Map.Plot.Bottom < LTall - 40);
  AssertTrue('outside the view', FScene.MinimapAt(100, PICTURE_HEIGHT - 20) = smpElsewhere);
  var LJson := FScene.ToJson;
  FScene.LongerBars := '1w';
  FScene.AddAlert(1, saoBelow);
  FScene.ShowMinimap := False;
  FScene.LoadJson(LJson);
  AssertTrue('read back', FScene.ShowMinimap and (FScene.LongerBars = '') and (FScene.Alerts.Count = 0));

  var LForm := TForm.CreateNew(nil);
  try
    LChart := TChartMouse.Create(LForm);
    LChart.Parent := LForm;
    LChart.SetBounds(0, 0, MulDiv(600, LChart.CurrentPPI, 96), MulDiv(400, LChart.CurrentPPI, 96));
    LChart.Bars.SetData(Sample(400));
    LChart.ShowMinimap := True;
    LChart.Scene.SetView(99.5, 100);
    Render;
    var LPlot := LChart.Scene.Panes[0].Map.Plot;
    var LEach := LPlot.Width / 400;
    AssertTrue('its left end', LChart.Scene.MinimapAt(LPlot.Left + 100 * LEach, 380) = smpLeft);
    AssertTrue('its right end', LChart.Scene.MinimapAt(LPlot.Left + 200 * LEach, 380) = smpRight);
    Drag(LPlot.Left + 150 * LEach, LPlot.Left + 200 * LEach);
    AssertEquals('moved', 149.5, LChart.Scene.First, 1.5);
    AssertEquals('as wide', 100, LChart.Scene.VisibleCount, 0.01);
    Drag(LPlot.Left + 150 * LEach, LPlot.Left + 50 * LEach);
    AssertEquals('wider on the left', 49.5, LChart.Scene.First, 1.5);
    AssertEquals('the right end stays', 249.5, LChart.Scene.First + LChart.Scene.VisibleCount, 1.5);
    Drag(LPlot.Left + 250 * LEach, LPlot.Left + 10 * LEach);
    AssertEquals('five bars at the least', 5, LChart.Scene.VisibleCount, 0.01);
    LChart.Scene.SetView(49.5, 100);
    Render;
    Drag(LPlot.Left + 300 * LEach, LPlot.Left + 300 * LEach);
    AssertEquals('there at once', 249.5, LChart.Scene.First, 1.5);

    { not in a picture }
    LChart.SaveToSvg(TPath.Combine(TPath.GetTempPath, 'lumi-stock-minimap.svg'));
    AssertTrue('left out', LChart.Scene.MinimapAt(LPlot.Left + 300 * LEach, 380) = smpNone);
    AssertTrue('still on', LChart.ShowMinimap);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.AReplayKnowsNothingLater;

  { the chart as someone would have seen it on that day }
  procedure Dress(AScene: TStockScene);
  begin
    AScene.Indicators.Add('RSI');
    AScene.Indicators.Add('BollingerBands');
    AScene.ShowAutoLevels := True;
    AScene.ShowProfile := True;
    AScene.ShowMinimap := True;
  end;

begin
  var LBars := Sample(300);
  var LForm := TForm.CreateNew(nil);
  var LLog := TReplayLog.Create;
  try
    var LChart := TStockChart.Create(LForm);
    LChart.OnReplay := LLog.Note;
    AssertFalse('no bars', LChart.Replay.Start);
    LChart.Bars.SetData(LBars);
    Dress(LChart.Scene);
    LChart.ShowLast(100);
    var LSpan := LChart.Scene.VisibleCount;

    { every value the replay shows is that of a chart given the first 120 bars only }
    AssertTrue('started', LChart.Replay.Start(120));
    AssertTrue('paused', LChart.Replay.State = srsPaused);
    FScene.Bars.SetData(Copy(LBars, 0, 120));
    Dress(FScene);
    FScene.ShowLast(100);
    Draw;
    AssertEquals('bars', 120, LChart.Scene.Shown.Count);
    AssertEquals('the same view', FScene.First, LChart.Scene.First, 1E-6);
    AssertEquals('levels', Length(FScene.AutoLevels), Length(LChart.AutoLevels));
    for var K := 0 to 1 do
    begin
      var LThere := FScene.Indicators.Instances[K].Series[0].Values;
      var LHere := LChart.Indicators.Instances[K].Series[0].Values;
      AssertEquals('as many', Length(LThere), Length(LHere));
      AssertEquals('the last value', LThere[119], LHere[119], 1E-9);
    end;

    { what belongs to later bars is not there yet: the picture is the same but for the label }
    LChart.AddMark(LBars[200].Time, smkNote, 'LATER-MARK');
    LChart.AddMark(LBars[100].Time, smkNote, 'EARLIER-MARK');
    LChart.AddCompare('other', LBars);
    var LSvg := TSvgCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
    try
      LSvg.BeginDraw;
      LChart.Scene.Render(LSvg, TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT));
      LSvg.EndDraw;
      AssertFalse('a later mark', LSvg.AsSvg.Contains('LATER-MARK'));
      AssertTrue('an earlier one', LSvg.AsSvg.Contains('EARLIER-MARK'));
      AssertTrue('how far', LSvg.AsSvg.Contains('120 / 300'));
    finally
      LSvg.Free;
    end;

    { a week not over yet: the stock compared, the same one, is where the bars are and not at the end of that week }
    LChart.Replay.MoveTo(118);
    LChart.Frame := stfWeek;
    LChart.ShowLast(20);
    var LLast := LChart.Scene.Shown.Count - 1;
    AssertTrue('it moves on in that week', LBars[119].Close <> LBars[117].Close);
    AssertEquals('the week so far', LBars[117].Close, LChart.Scene.Shown[LLast].Close, 1E-9);
    var LWeeks := TSvgCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
    try
      LWeeks.BeginDraw;
      LChart.Scene.Render(LWeeks, TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT));
      LWeeks.EndDraw;
    finally
      LWeeks.Free;
    end;

    AssertEquals('compared up to there', LBars[117].Close, LChart.Scene.CompareValue(0, LLast), 1E-6);
    LChart.Frame := stfTick;
    LChart.ShowLast(100);
    LChart.Replay.MoveTo(120);

    { a step at a time, and back; narrow at the start, as wide as before once there are bars enough }
    LChart.Replay.Step;
    AssertEquals('one more', 121, LChart.Scene.Shown.Count);
    LChart.Replay.Step(-3);
    AssertEquals('back', 118, LChart.Replay.Shown);
    LChart.Replay.MoveTo(10);
    AssertTrue('narrow', LChart.Scene.VisibleCount < 20);
    LChart.Replay.MoveTo(150);
    AssertEquals('wide again', LSpan, LChart.Scene.VisibleCount, 0.01);

    { trades go on behind it, and ring nothing }
    var LAlert := LChart.Scene.AddAlert(1, saoAbove);
    LChart.Bars.UpdateLast(LBars[299]);
    AssertFalse('no alert', LAlert.Triggered);
    AssertEquals('not shown', 150, LChart.Scene.Shown.Count);

    LChart.Replay.MoveTo(299);
    LChart.Replay.Play;
    AssertTrue('playing', LChart.Replay.State = srsPlaying);
    LChart.Replay.Step;
    AssertTrue('to the end', LChart.Replay.State = srsFinished);
    LChart.Replay.Stop;
    AssertTrue('off', (LChart.Replay.State = srsOff) and (LChart.Scene.Shown.Count = 300));
    AssertEquals('told each time', 11, LLog.Count);
    LChart.Bars.UpdateLast(LBars[299]);
    AssertTrue('alerts again', LAlert.Triggered);

    { from a date, and other bars end it }
    LChart.Replay.StartAt(StockDate(LBars[80].Time));
    AssertEquals('up to that day', 81, LChart.Replay.Shown);
    LChart.Bars.SetData(Copy(LBars, 0, 30));
    AssertTrue('ended', LChart.Replay.State = srsOff);
    AssertEquals('all of the new', 30, LChart.Scene.Shown.Count);
  finally
    LLog.Free;
    LForm.Free;
  end;
end;

{ not zeros, which would draw a line along the bottom, nor what was left of the values worked out before }
procedure TStockChartTests.APeriodOutOfRangeGivesNoValues;

  procedure NothingIn(const AName: string; const AValues: TArray<Double>);
  begin
    AssertEquals(AName + ': one a bar', 100, Length(AValues));
    for var LValue in AValues do
    begin
      AssertTrue(AName, IsNaN(LValue));
    end;
  end;

begin
  FScene.Bars.SetData(Sample(100));
  var LBars := FScene.Bars;
  var LCloses := TStockIndicatorCalc.Closes(LBars);
  AssertFalse('a value before', IsNaN(TStockMACalc.T3(LCloses, 1)[99]));
  NothingIn('VIDYA', TStockMACalc.VIDYA(LCloses, 1));
  NothingIn('FRAMA', TStockMACalc.FRAMA(LBars, 3));
  NothingIn('SMA', TStockMACalc.SMA(LCloses, 0));
  NothingIn('EMA', TStockMACalc.EMA(LCloses, -1));
  NothingIn('TII', TStockIndicatorCalc.TII(LCloses, 0, 5));
  NothingIn('NATR', TStockIndicatorCalc.NATR(LBars, 0));
  NothingIn('VWMA', TStockIndicatorCalc.VWMA(LBars, 0));
  var LLong, LShort: TArray<Double>;
  TStockIndicatorCalc.ChandeKrollStop(LBars, 0, 1, 9, LLong, LShort);
  NothingIn('long stop', LLong);
  NothingIn('short stop', LShort);
end;

type
  TAlertLog = class
    Hits: TArray<string>;
    procedure Note(ASender: TObject; const AHit: TStockAlertHit);
  end;

procedure TAlertLog.Note(ASender: TObject; const AHit: TStockAlertHit);
begin
  Hits := Hits + [AHit.Alert.Text];
end;

procedure TStockChartTests.AlertsRingOnce;
begin
  var LForm := TForm.CreateNew(nil);
  var LLog := TAlertLog.Create;
  try
    var LChart := TStockChart.Create(LForm);
    LChart.OnAlert := LLog.Note;
    { minutes; the last one has been as high as 120 and is at 100 }
    LChart.Bars.SetData([TStockBar.Make(20250303090000, 100, 100, 100, 100, 1), TStockBar.Make(20250303090100, 100, 120, 80, 100, 1)]);
    var LUpper := LChart.AddAlert(110, 'up');
    var LLower := LChart.AddAlert(90, 'down');
    AssertTrue('the side', (LUpper.Op = saoAbove) and (LLower.Op = saoBelow));

    var LTime := EncodeDate(2025, 3, 3) + EncodeTime(9, 1, 30, 0);
    LChart.AddTick(LTime, 105);
    AssertEquals('what the bar saw before is not counted', 0, Length(LLog.Hits));
    LChart.AddTick(LTime, 110);
    LChart.AddTick(LTime, 115);
    AssertEquals('once', 'up', string.Join(',', LLog.Hits));
    AssertEquals('the bar stands out', 1, Length(LChart.Scene.Highlights));
    LChart.RearmAlert(LUpper);
    LChart.AddTick(LTime, 112);
    AssertEquals('again once armed', 'up,up', string.Join(',', LLog.Hits));

    { a whole bar at a time: a low passed inside the new one counts }
    LChart.Bars.Append(TStockBar.Make(20250303090200, 100, 101, 89, 100, 1));
    AssertEquals('the low of a later bar', 'up,up,down', string.Join(',', LLog.Hits));

    { other bars altogether ring nothing }
    LChart.RearmAlert(LUpper);
    LChart.Bars.SetData([TStockBar.Make(20250304090000, 200, 200, 200, 200, 1)]);
    AssertEquals('not by new data', 3, Length(LLog.Hits));

    { an indicator: a moving average of three, over 100 already }
    LLog.Hits := nil;
    LChart.ClearAlerts;
    LChart.Bars.SetData(Sample(60));
    LChart.Indicators.Add('RSI').SetParam('period', 5);
    LChart.Changed;
    LChart.AddIndicatorAlert('RSI', '', saoAbove, 0, '', 'always');
    LChart.AddIndicatorAlert('RSI', 'RSI', saoCrossDown, 50, '', 'low');
    var LLast := LChart.Bars[59];
    LChart.Bars.UpdateLast(LLast);
    AssertEquals('true already: not on this bar', 0, Length(LLog.Hits));
    var LNext := TStockPeriods.StartOf(StockTime(StockDate(LLast.Time) + 1), stfDay);
    LChart.Bars.Append(TStockBar.Make(LNext, LLast.Close, LLast.Close * 2, LLast.Close, LLast.Close * 2, 1));
    LChart.Bars.UpdateLast(TStockBar.Make(LNext, LLast.Close, LLast.Close * 2, LLast.Close, LLast.Close * 2, 1));
    AssertEquals('once a bar', 'always', string.Join(',', LLog.Hits));
    LNext := TStockPeriods.StartOf(StockTime(StockDate(LNext) + 1), stfDay);
    LChart.Bars.Append(TStockBar.Make(LNext, LLast.Close, LLast.Close, LLast.Close * 0.01, LLast.Close * 0.01, 1));
    AssertEquals('the cross', 'always,always,low', string.Join(',', LLog.Hits));

    var LRefused := 0;
    try
      LChart.AddIndicatorAlert('RSI', 'Signal', saoAbove, 1);
    except
      on EArgumentException do
      begin
        Inc(LRefused);
      end;
    end;

    try
      LChart.AddIndicatorAlert('Nothing', '', saoAbove, 1);
    except
      on EArgumentException do
      begin
        Inc(LRefused);
      end;
    end;

    AssertEquals('wrong names are refused', 2, LRefused);

    { kept with the settings }
    LChart.AddAlert(LLast.Close * 3, 'far').Triggered := True;
    var LJson := LChart.SettingsToJson;
    LChart.ClearAlerts;
    AssertEquals('read back', 0, Length(LChart.LoadSettings(LJson)));
    AssertEquals('all of them', 3, LChart.Alerts.Count);
    AssertTrue('as they were', LChart.Alerts[2].Triggered and LChart.Alerts[2].IsPrice and (LChart.Alerts[1].Op = saoCrossDown) and
      (LChart.Alerts[1].Value = 50));
    AssertEquals('a wrong one is told', 1, Length(LChart.LoadSettings('{"alerts":[{"price":5,"op":"crossUp"},{"price":5,"op":"above"}]}')));
    AssertEquals('the right one is in', 1, LChart.Alerts.Count);
  finally
    LLog.Free;
    LForm.Free;
  end;
end;

procedure TStockChartTests.LongerBarsLieBehind;

  function Boxes: Integer;
  begin
    var LSvg := Draw;
    { the areas drawing is kept to are not boxes }
    Result := Length(LSvg.Split(['<rect'])) - Length(LSvg.Split(['<clipPath']));
  end;

begin
  var LPeriods := TStockPeriod.ParseList(' 5m, 4h,w ,1MO');
  AssertEquals('four', 4, Length(LPeriods));
  AssertTrue('hours are minutes', (LPeriods[1].Frame = stfMinute) and (LPeriods[1].Count = 240));
  AssertTrue('a month, not a minute', LPeriods[3].Frame = stfMonth);
  var LRefused := 0;
  for var LBad in ['2d', '5', '0m', '5x'] do
  begin
    try
      TStockPeriod.ParseList(LBad);
    except
      on EArgumentException do
      begin
        Inc(LRefused);
      end;
    end;
  end;

  AssertEquals('refused', 4, LRefused);

  FScene.Bars.SetData(Sample(200));
  FScene.ShowLast(60);
  var LPlain := Boxes;
  FScene.LongerBars := '1d';
  AssertEquals('no longer than the bars: nothing', LPlain, Boxes);
  FScene.LongerBars := '1w, 1mo';
  { sixty weekdays: twelve weeks and three months or so, each a body and what sticks out of it }
  AssertTrue('more is drawn', Boxes >= LPlain + 15 * 3);
  AssertFalse('a number', Draw.Contains('NAN'));
  Picture('longer');
  FScene.Kind := sckRenko;
  var LRenko := Boxes;
  FScene.LongerBars := '';
  AssertEquals('not without time', Boxes, LRenko);

  var LForm := TForm.CreateNew(nil);
  try
    var LChart := TStockChart.Create(LForm);
    AssertEquals('read', 0, Length(LChart.LoadSettings('{"LongerBars":"1h, 1d"}')));
    AssertEquals('kept', '1h, 1d', LChart.LongerBars);
    AssertEquals('a wrong one is told', 1, Length(LChart.LoadSettings('{"LongerBars":"7q"}')));
    AssertEquals('and leaves it', '1h, 1d', LChart.LongerBars);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.TheMenuFitsThePlace;
var
  LChart: TStockChart;
  LMenu: TPopupMenu;

  procedure Render;
  begin
    var LSvg := TSvgCanvas.Create(PICTURE_WIDTH, PICTURE_HEIGHT);
    try
      LSvg.BeginDraw;
      LChart.Scene.Render(LSvg, TRectF.Create(0, 0, PICTURE_WIDTH, PICTURE_HEIGHT));
      LSvg.EndDraw;
    finally
      LSvg.Free;
    end;
  end;

  function Has(const AName: string): Boolean;
  begin
    Result := LMenu.FindByName(TStockMenu.PREFIX + AName) <> nil;
  end;

  procedure ClickItem(const AName: string);
  begin
    AssertTrue(AName, Has(AName));
    var LItem := LMenu.FindByName(TStockMenu.PREFIX + AName);
    LItem.DoClick(LItem);
  end;

begin
  var LForm := TForm.CreateNew(nil);
  try
    LChart := TStockChart.Create(LForm);
    LMenu := TPopupMenu.Create(LForm);
    LMenu.AddItem('mine');
    LChart.Bars.SetData(Sample(200));
    LChart.Indicators.Add('RSI');
    LChart.ShowLast(100);

    Render;

    { on the prices: a line at that price, and gone again }
    var LMap := LChart.Scene.Panes[0].Map;
    var LAt := TPointF.Create(LMap.X(150), LMap.Plot.Top + 40);
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    var LCount := LMenu.Items.Count;
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    AssertEquals('filled again, not twice', LCount, LMenu.Items.Count);
    AssertEquals('the app''s own is first', 'mine', LMenu.Items[0].Caption);
    ClickItem('AddLine');
    AssertEquals('a line', 1, Length(LChart.Scene.PriceLines));
    AssertEquals('of a price as it is written', Round(LChart.Scene.PriceLines[0].Price), LChart.Scene.PriceLines[0].Price, 1E-9);
    TStockMenu.Fill(LChart, LMenu, TPointF.Create(LAt.X, LMap.Y(LChart.Scene.PriceLines[0].Price)), True);
    AssertFalse('on the line', Has('AddLine'));
    ClickItem('RemoveLine');
    AssertEquals('no line', 0, Length(LChart.Scene.PriceLines));

    TStockMenu.Fill(LChart, LMenu, LAt, True);
    ClickItem('AddAlert');
    AssertEquals('an alert', 1, LChart.Alerts.Count);
    TStockMenu.Fill(LChart, LMenu, TPointF.Create(LAt.X, LMap.Y(LChart.Alerts[0].Value)), True);
    AssertFalse('it has not rung', Has('RearmAlert'));
    ClickItem('RemoveAlert');
    AssertEquals('no alert', 0, LChart.Alerts.Count);

    { the bar }
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    ClickItem('Highlight');
    AssertEquals('that bar', LChart.Scene.Shown[150].Time, LChart.Scene.Highlights[0].Time);
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    ClickItem('Unhighlight');
    AssertEquals('no highlight', 0, Length(LChart.Scene.Highlights));

    { each item does its own, not the last one's }
    ClickItem('Kind_kagi');
    AssertTrue('kind', LChart.Kind = sckKagi);
    ClickItem('Kind_candle');
    AssertTrue('kind again', LChart.Kind = sckCandle);
    ClickItem('Tool_ray');
    AssertTrue('drawing', LChart.IsDrawing);
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    AssertFalse('only a way out while drawing', Has('Kind'));
    ClickItem('StopDrawing');
    AssertFalse('stopped', LChart.IsDrawing);
    Render;
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    ClickItem('Log');
    AssertTrue('log', LChart.LogScale);
    ClickItem('Indicator_MACD');
    AssertEquals('one more', 2, LChart.Indicators.Count);
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    AssertTrue('checked', LMenu.FindByName(TStockMenu.PREFIX + 'Indicator_MACD').Checked);
    ClickItem('Indicator_MACD');
    AssertEquals('one less', 1, LChart.Indicators.Count);

    { every tool is in the menu }
    for var LTool := Low(TStockDrawingKind) to High(TStockDrawingKind) do
    begin
      AssertTrue(LTool.Name, Has('Tool_' + LTool.Name));
    end;

    { the pane of an indicator }
    Render;
    var LPane := LChart.Scene.Panes[High(LChart.Scene.Panes)].Map.Plot;
    TStockMenu.Fill(LChart, LMenu, LPane.CenterPoint, True);
    AssertFalse('no price here', Has('AddLine'));
    ClickItem('RemoveIndicator');
    AssertEquals('no indicator', 0, LChart.Indicators.Count);

    { on a drawing }
    Render;
    LMap := LChart.Scene.Panes[0].Map;
    LChart.Drawings.Add(dkHorizontalLine, [LMap.PointAt(LAt.X, LAt.Y)]);
    Render;
    TStockMenu.Fill(LChart, LMenu, LAt, True);
    AssertTrue('picked', LChart.Selected = LChart.Drawings[0]);
    AssertFalse('nothing of the chart', Has('Kind'));
    ClickItem('Duplicate');
    AssertEquals('two', 2, LChart.Drawings.Count);
    AssertTrue('beside it', LChart.Drawings[1].Points[0].Price <> LChart.Drawings[0].Points[0].Price);
    ClickItem('Locked');
    AssertTrue('locked', LChart.Drawings[0].Locked);
    TStockMenu.Fill(LChart, LMenu, LAt, False);
    AssertTrue('by key: the one picked', Has('Delete'));
    LChart.Selected := nil;
    TStockMenu.Fill(LChart, LMenu, LAt, False);
    AssertFalse('by key: no place', Has('AddLine'));
    ClickItem('ClearTools');
    AssertEquals('the locked one stays', 1, LChart.Drawings.Count);

    TStockMenu.Clear(LMenu);
    AssertEquals('only the app''s own is left', 1, LMenu.Items.Count);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.TheControlsSettingsAsJson;
begin
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := TStockChart.Create(LForm);
    var LOther := TStockChart.Create(LForm);
    LChart.Kind := sckHlcBar;
    LChart.Frame := stfMinute;
    LChart.FrameCount := 5;
    LChart.LogScale := True;
    LChart.ShowVolume := False;
    LChart.ShowAutoLevels := True;
    LChart.RegularOnly := True;
    LChart.TickEffectMs := 900;
    LChart.PriceFormat := '#,##0.0';
    LChart.Session := TStockSession.Korea;
    var LParams := LChart.LevelParams;
    LParams.SwingPercent := 0.3;
    LChart.LevelParams := LParams;
    LChart.IndicatorList.Add('RSI period=9');
    LChart.AddPriceLine(50000, 'mine', $3366CC);
    LChart.AddMark(20250303090000, smkBuy, 'bought');
    var LPoint := Default(TStockPoint);
    LPoint.Time := 20250303090000;
    LPoint.Price := 50000;
    LChart.Drawings.Add(dkHorizontalLine, [LPoint]).Color := $112233;
    var LColors := TStockColors.DefaultDark;
    LColors.UpColor := $0000FF;
    LChart.Colors := LColors;
    var LStyle := LChart.BarStyle;
    LStyle.FillUpBody := False;
    LChart.BarStyle := LStyle;
    LChart.Visible := False;

    var LJson := LChart.SettingsToJson;
    AssertFalse('not the control''s own', LJson.Contains('"Visible"') or LJson.Contains('"Width"') or LJson.Contains('"IndicatorList"') or
      LJson.Contains('"Tag"') or LJson.Contains('"Font"') or LJson.Contains('"Style"'));
    AssertEquals('all of it is read', 0, Length(LOther.LoadSettings(LJson)));
    AssertEquals('the same again', LJson, LOther.SettingsToJson);
    AssertTrue('session', LOther.Session.IsOn and (LOther.Session.EndMinute = 930));
    AssertEquals('swing', 0.3, LOther.LevelParams.SwingPercent, 0);
    AssertEquals('parameter', 9.0, LOther.Indicators.Instances[0].GetParam('period', 0), 0);
    AssertTrue('colours', not LOther.ThemeColors and (LOther.Colors.UpColor = $0000FF) and not LOther.BarStyle.FillUpBody);

    { one key changes one thing }
    LOther.LoadSettings('{"ShowVolume": true}');
    AssertTrue('only that', LOther.ShowVolume and LOther.LogScale and (LOther.Drawings.Count = 1));

    { the example in help/charts.md }
    AssertEquals('as in the manual', 0, Length(LOther.LoadSettings('{"Kind":"candle","Frame":"minute","FrameCount":5,' +
      '"LogScale":true,"ShowAutoLevels":true,"levelParams":{"swingPercent":0.3},' +
      '"session":{"startMinute":540,"endMinute":930,"foldUntilMinute":931},' +
      '"indicators":[{"type":"RSI","pane":2,"params":{"period":9}}],' +
      '"priceLines":[{"price":52000,"text":"mine","color":"#CC6633"}]}')));
    AssertEquals('its colour', $3366CC, Integer(LOther.Scene.PriceLines[0].Color));

    { and the settings of a plain chart bring a changed one back to plain }
    var LPlain := TStockChart.Create(LForm);
    var LPlainJson := LPlain.SettingsToJson;
    AssertEquals('read', 0, Length(LOther.LoadSettings(LPlainJson)));
    AssertEquals('plain again', LPlainJson, LOther.SettingsToJson);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.OldSettingsAreStillRead;
begin
  FScene.Kind := sckHlcBar;
  FScene.Frame := stfWeek;
  FScene.IsLog := True;
  FScene.ShowProfile := True;
  FScene.Indicators.Add('RSI').SetParam('period', 9);
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := TStockChart.Create(LForm);
    LChart.ShowExtremes := True;
    LChart.AddPriceLine(1, 'goes');
    AssertEquals('all of it is read', 0, Length(LChart.LoadSettings(FScene.ToJson)));
    AssertTrue('kind and frame', (LChart.Kind = sckHlcBar) and (LChart.Frame = stfWeek));
    AssertTrue('switches', LChart.LogScale and LChart.ShowVolume and LChart.ShowVolumeProfile);
    AssertEquals('indicator', 1, LChart.Indicators.Instances.Count);
    AssertFalse('what it left out is off', LChart.ShowExtremes);
    AssertEquals('and empty', 0, Length(LChart.Scene.PriceLines));

    { as written before: a colour was a number }
    LChart.LoadSettings('{"priceLines":[{"price":5,"text":"","color":3368652}]}');
    AssertEquals('colour', $3366CC, Integer(LChart.Scene.PriceLines[0].Color));
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.WhatCouldNotBeRead;
const
  MIXED = '{"LogScale":true,"Knd":"sckLine","indicators":[{"type":"NoSuch"},{"type":"RSI"}],"marks":7,' +
    '"drawings":[{"kind":"horizontalLine","points":[]}],"session":{"startMinute":"nine"}}';
begin
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := TStockChart.Create(LForm);
    var LJson := TJsonObject.Parse(MIXED) as TJsonObject;
    try
      var LFound := TObjectJson.Apply(LChart, LJson, [ojCheckOnly]);
      AssertEquals('found without setting', 5, Length(LFound));
      AssertFalse('nothing is set', LChart.LogScale or (LChart.Indicators.Instances.Count > 0));
    finally
      LJson.Free;
    end;

    var LProblems := LChart.LoadSettings(MIXED);
    var LPaths := '';
    for var LProblem in LProblems do
    begin
      LPaths := LPaths + LProblem.Path + ' ' + LProblem.Code + ';';
    end;

    AssertEquals('where and what', 'indicators[0].type badValue;marks badValue;drawings[0] badValue;session.startMinute badValue;' +
      'Knd unknownKey;', LPaths);
    AssertTrue('the rest is in', LChart.LogScale and (LChart.Indicators.Instances.Count = 1));
    try
      LChart.LoadSettings('[1]');
      Fail('not an object is refused');
    except
      on E: EArgumentException do
        AssertTrue('refused', LChart.LogScale);
    end;
  finally
    LForm.Free;
  end;
end;

procedure Redraw(AChart: TStockChart);
begin
  AChart.SaveToSvg(TPath.Combine(TPath.GetTempPath, 'lumi-stock-test.svg'));
end;

procedure TStockChartTests.VolumeIsSharedOverItsPrices;
begin
  var LBars: TStockBarArray;
  SetLength(LBars, 3);
  for var I := 0 to 2 do
  begin
    LBars[I] := Default(TStockBar);
    LBars[I].Time := 20250303000000 + I * 1000000;
  end;

  { from 10 to 20, a hundred; at 15 only, fifty; no volume at all }
  LBars[0].Low := 10; LBars[0].High := 20; LBars[0].Volume := 100;
  LBars[1].Low := 15; LBars[1].High := 15; LBars[1].Volume := 50;
  LBars[2].Low := 12; LBars[2].High := 13; LBars[2].Volume := 0;
  var LStore := TStockBars.Create;
  try
    LStore.SetData(LBars);
    var LLow, LHigh: Double;
    var LRows := StockProfile(LStore, 0, 2, 2, LLow, LHigh);
    AssertEquals('rows', 2, Length(LRows));
    AssertEquals('from the lowest', 10, LLow, 0);
    AssertEquals('to the highest', 20, LHigh, 0);
    AssertEquals('half of the long bar', 50, LRows[0], 1E-9);
    AssertEquals('the other half and the flat bar', 100, LRows[1], 1E-9);

    LRows := StockProfile(LStore, 0, 2, 4, LLow, LHigh);
    AssertEquals('nothing is lost', 150, LRows[0] + LRows[1] + LRows[2] + LRows[3], 1E-9);
    AssertEquals('a quarter to a row', 25, LRows[0], 1E-9);

    AssertEquals('one price has no rows', 0, Length(StockProfile(LStore, 1, 1, 4, LLow, LHigh)));
    AssertEquals('no bars, no rows', 0, Length(StockProfile(LStore, 5, 9, 4, LLow, LHigh)));
  finally
    LStore.Free;
  end;
end;

procedure TStockChartTests.AnotherStockBesideIt;
begin
  FScene.ShowLast(50);
  var LPlain := Draw;
  var LShown := FScene.Shown;
  { the first bar in sight: room is left after the last }
  var LFirst := Max(0, Floor(FScene.First));

  { twice the price, and rising one percent a bar from the first in sight: the same height there, above after }
  var LOther: TStockBarArray;
  SetLength(LOther, LShown.Count);
  for var I := 0 to High(LOther) do
  begin
    var LClose := 2 * LShown[LFirst].Close * Power(1.01, I - LFirst);
    LOther[I] := TStockBar.Make(LShown[I].Time, LClose, LClose, LClose, LClose, 0);
  end;

  FScene.AddCompare('the other', LOther);
  var LDrawn := Draw;
  AssertTrue('a line more', Length(LDrawn) > Length(LPlain));
  AssertTrue('named', LDrawn.Contains('the other'));
  AssertEquals('one', 1, Length(FScene.Compares));
  AssertEquals('the same height at the first bar in sight', LShown[LFirst].Close, FScene.CompareValue(0, LFirst), 1E-6);
  AssertEquals('nothing gained there', 0, FScene.CompareChange(0, LFirst), 1E-9);
  AssertEquals('one percent a bar', (Power(1.01, 10) - 1) * 100, FScene.CompareChange(0, LFirst + 10), 1E-6);
  AssertEquals('on the axis of the prices', LShown[LFirst].Close * Power(1.01, 10), FScene.CompareValue(0, LFirst + 10), 1E-6);
  AssertTrue('nothing beyond the bars', IsNan(FScene.CompareValue(0, LShown.Count)) and IsNan(FScene.CompareValue(1, 0)));
  Picture('compare');

  { seen from later, the heights meet later }
  FScene.ShowLast(20);
  Draw;
  AssertTrue('a later bar', Floor(FScene.First) > LFirst);
  AssertEquals('the base follows the view', 0, FScene.CompareChange(0, Floor(FScene.First)), 1E-9);

  { bars of a day against bars of a week: the last close of the week }
  FScene.Frame := stfWeek;
  FScene.ShowLast(0);
  Draw;
  var LWeeks := FScene.Shown;
  var LLastDay := LOther[High(LOther)].Close;
  AssertEquals('a close to a week', LWeeks.Count, Length(FScene.Compares[0].Closes));
  AssertEquals('the last of them', LLastDay, FScene.Compares[0].Closes[LWeeks.Count - 1], 1E-6);

  FScene.ClearCompares;
  AssertEquals('gone', 0, Length(FScene.Compares));
end;

procedure TStockChartTests.TheChangeAndTheBarUnderTheMouse;
begin
  // bars of a day: against the bar before
  FScene.ShowLast(60);
  Draw;
  var LCount := FScene.Shown.Count;
  AssertEquals('the close before', FScene.Shown[LCount - 2].Close, FScene.LastBase, 0);

  // minutes of two days: against the last close of the day before, not the minute before
  var LBars := Sample(90, True);
  for var I := 60 to 89 do
  begin
    LBars[I].Time := LBars[I].Time + 1000000;
  end;

  FScene.Bars.SetData(LBars);
  FScene.ShowLast(40);
  FScene.ShowLastChange := True;
  FScene.ShowBarTip := True;
  var LPlain := Length(Draw);
  AssertEquals('the day before', LBars[59].Close, FScene.LastBase, 0);
  FScene.ShowLastChange := False;
  AssertTrue('the box is drawn', LPlain > Length(Draw));

  // the bar under the mouse: on it, not above it, not in another pane
  var LMap := FScene.Panes[0].Map;
  var LIndex := 80;
  var LCross: TStockCross;
  LCross.IsOn := True;
  LCross.X := LMap.X(LIndex);
  LCross.Y := (LMap.Y(LBars[LIndex].High) + LMap.Y(LBars[LIndex].Low)) / 2;
  FScene.Cross := LCross;
  AssertEquals('on the bar', LIndex, FScene.BarUnderCross);
  var LWithTip := Length(Draw);
  FScene.ShowBarTip := False;
  AssertTrue('the tip is drawn', LWithTip > Length(Draw));
  FScene.ShowBarTip := True;

  LCross.Y := LMap.Y(LBars[LIndex].High) - 30;
  FScene.Cross := LCross;
  AssertEquals('above the bar', -1, FScene.BarUnderCross);
  LCross.Y := FScene.Panes[1].Map.Plot.Top + 10;
  FScene.Cross := LCross;
  AssertEquals('in the volume', -1, FScene.BarUnderCross);
  LCross.IsOn := False;
  FScene.Cross := LCross;
  AssertEquals('no cross', -1, FScene.BarUnderCross);

  // both are kept with the settings
  FScene.ShowLastChange := True;
  var LKept := FScene.ToJson;
  FScene.ShowLastChange := False;
  FScene.ShowBarTip := False;
  FScene.LoadJson(LKept);
  AssertTrue('kept', FScene.ShowLastChange and FScene.ShowBarTip);
end;

procedure TStockChartTests.TheLimitsOfTheDay;
begin
  FScene.ShowLast(60);
  var LPlain := Draw;
  var LLast := FScene.Shown[FScene.Shown.Count - 1].Close;
  var LBase := FScene.Shown[FScene.Shown.Count - 2].Close;

  // far from the bars: no line, but the gauge tells
  FScene.SetPriceLimits(LBase * 3, LBase / 3);
  AssertEquals('out of sight', LPlain, Draw);
  FScene.ShowLimitGauge := True;
  var LGauge := Draw;
  AssertTrue('both ends', LGauge.Contains(FormatFloat('#,##0', LBase * 3)));
  AssertTrue('the price and its change', LGauge.Contains(FormatFloat('+0.00;-0.00;0.00', (LLast - LBase) / LBase * 100) + '%)'));
  Picture('limits');
  FScene.Frame := stfWeek;
  AssertFalse('the bar before is not the day before', Draw.Contains('%)'));
  FScene.Frame := stfTick;
  FScene.ShowLast(60);
  FScene.ShowLimitGauge := False;

  // in sight: a line each
  FScene.SetPriceLimits(LLast + 1, LLast - 1);
  var LLines := Draw;
  AssertTrue('two lines', LLines.Contains('상한가') and LLines.Contains('하한가'));

  // one of them, none of them
  FScene.SetPriceLimits(LLast + 1, NaN);
  FScene.ShowLimitGauge := True;
  LLines := Draw;
  AssertTrue('only the upper', LLines.Contains('상한가') and not LLines.Contains('하한가') and not LLines.Contains('%)'));
  FScene.ClearPriceLimits;
  AssertEquals('gone', LPlain, Draw);
end;

procedure TStockChartTests.TheHoursOfTheMarket;

  function Minute(ADay, AHour, AMinute: Integer; AClose: Double): TStockBar;
  begin
    Result := TStockBar.Make(Int64(20250300 + ADay) * 1000000 + AHour * 10000 + AMinute * 100, AClose, AClose + 1, AClose - 1, AClose, 5);
  end;

begin
  var LKorea := TStockSession.Korea;
  AssertFalse('before the open', LKorea.Holds(20250303085900));
  AssertTrue('the open', LKorea.Holds(20250303090000));
  AssertTrue('the last minute', LKorea.Holds(20250303152900));
  AssertTrue('the closing auction', LKorea.Holds(20250303153000) and LKorea.Folds(20250303153000));
  AssertFalse('after it', LKorea.Holds(20250303153100));
  AssertTrue('no hours given: always', TStockSession.None.Holds(20250303030000));

  // two days: before the open, the session, the closing auction, after hours
  var LBars: TStockBarArray := [
    Minute(3, 8, 30, 100), Minute(3, 9, 0, 101), Minute(3, 15, 29, 105), Minute(3, 15, 30, 106), Minute(3, 16, 10, 109),
    Minute(4, 8, 30, 110), Minute(4, 9, 0, 111), Minute(4, 9, 1, 112)];

  // only the session is left, and the auction has gone into the last bar of the day
  var LKept := TStockPeriods.InSession(LBars, LKorea);
  AssertEquals('four bars', 4, Length(LKept));
  AssertEquals('the last of the first day', Int64(20250303152900), LKept[1].Time);
  AssertEquals('closes at the auction', 106, LKept[1].Close, 0);
  AssertEquals('with its volume', 10, LKept[1].Volume, 0);
  AssertEquals('nothing changes without hours', 8, Length(TStockPeriods.InSession(LBars, TStockSession.None)));

  // the change is against the bar before the day without hours, against the session's close with them
  FScene.Bars.SetData(LBars);
  FScene.ShowLast(Length(LBars));
  Draw;
  AssertEquals('the bar before the day', 109, FScene.LastBase, 0);
  FScene.Session := LKorea;
  AssertEquals('the close of the session', 106, FScene.LastBase, 0);

  // the shade and the lines are drawn when asked for
  var LPlain := Length(Draw);
  FScene.ShowSessionShade := True;
  var LShaded := Length(Draw);
  AssertTrue('shaded', LShaded > LPlain);
  FScene.ShowSessionPrices := True;
  AssertTrue('lines', Length(Draw) > LShaded);
  FScene.Session := TStockSession.None;
  AssertEquals('nothing without hours', LPlain, Length(Draw));

  // trades: the auction goes into the last bar of the session; outside the hours they can be left out
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := NewChart(LForm);
    LChart.Session := LKorea;
    LChart.Bars.SetData([Minute(3, 15, 27, 100), Minute(3, 15, 28, 101), Minute(3, 15, 29, 102)]);
    AssertTrue('the auction', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(15, 30, 10, 0), 104, 9) = strUpdated);
    AssertEquals('no new bar', 3, LChart.Bars.Count);
    AssertEquals('the close', 104, LChart.Bars[2].Close, 0);
    LChart.RegularOnly := True;
    AssertTrue('after hours', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(16, 0, 0, 0), 107, 1) = strIgnored);
    LChart.RegularOnly := False;
    AssertTrue('taken', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(16, 0, 0, 0), 107, 1) = strAppended);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.ASessionOverMidnight;

  function Bar(ADay, AHour, AMinute: Integer; AClose: Double): TStockBar;
  begin
    Result := TStockBar.Make(Int64(20250300 + ADay) * 1000000 + AHour * 10000 + AMinute * 100, AClose, AClose + 1, AClose - 1, AClose, 5);
  end;

begin
  // from six in the evening to five in the morning: the small hours belong to the day before
  var LNight := TStockSession.Make(18, 0, 5, 0, 1);
  AssertTrue('over midnight', LNight.CrossesMidnight);
  AssertFalse('Korea is not', TStockSession.Korea.CrossesMidnight);
  AssertTrue('the evening', LNight.Holds(20250303180000));
  AssertTrue('midnight', LNight.Holds(20250304000000));
  AssertTrue('the last minute', LNight.Holds(20250304045900));
  AssertTrue('the closing auction', LNight.Holds(20250304050000) and LNight.Folds(20250304050000));
  AssertFalse('the morning', LNight.Holds(20250304050100));
  AssertFalse('before it opens', LNight.Holds(20250304175900));
  AssertEquals('the evening''s day', 20250303, LNight.DayOf(20250303180000));
  AssertEquals('midnight is still that day', 20250303, LNight.DayOf(20250304000000));
  AssertEquals('over the end of a month', 20250228, LNight.DayOf(20250301030000));
  AssertEquals('just before the next one opens', 20250304, LNight.DayOf(20250304170000));
  AssertEquals('Korea by the calendar', 20250304, TStockSession.Korea.DayOf(20250304000000));

  // two nights, and a bar between them that belongs to neither
  var LBars: TStockBarArray := [
    Bar(3, 18, 0, 100), Bar(3, 23, 59, 101), Bar(4, 0, 0, 102), Bar(4, 4, 59, 105), Bar(4, 5, 0, 106), Bar(4, 7, 0, 109),
    Bar(4, 18, 0, 110), Bar(4, 23, 59, 111), Bar(5, 0, 0, 112), Bar(5, 0, 1, 113)];
  var LKept := TStockPeriods.InSession(LBars, LNight);
  AssertEquals('the auction joins over midnight, the morning goes', 8, Length(LKept));
  AssertEquals('closes at the auction', 106, LKept[3].Close, 0);

  var LDays := TStockPeriods.Aggregate(LBars, stfDay, 1, LNight);
  AssertEquals('two days, not three', 2, Length(LDays));
  AssertEquals('named by the evening', Int64(20250304000000), LDays[1].Time);
  AssertEquals('to the small hours', 113, LDays[1].Close, 0);
  AssertEquals('by the calendar without hours', 3, Length(TStockPeriods.Aggregate(LBars, stfDay)));

  // bars of a day are days already
  var LDaily: TStockBarArray := [Bar(3, 0, 0, 100), Bar(4, 0, 0, 101), Bar(5, 0, 0, 102)];
  LDays := TStockPeriods.Aggregate(LDaily, stfDay, 1, LNight);
  AssertEquals('kept', 3, Length(LDays));
  AssertEquals('on their own days', Int64(20250303000000), LDays[0].Time);

  // the bar of the day and the change
  FScene.Bars.SetData(LBars);
  FScene.ShowLast(Length(LBars));
  Draw;
  var LToday: TStockTodayBar;
  AssertTrue('a day', FScene.TodayBar(LToday));
  AssertEquals('since midnight', 8, LToday.FirstIndex);
  FScene.Session := LNight;
  AssertTrue('to be drawn again', FScene.NeedsGround);
  Draw;
  AssertTrue('a night', FScene.TodayBar(LToday));
  AssertEquals('since the evening', 6, LToday.FirstIndex);
  AssertEquals('against the close of the night before', 106, FScene.LastBase, 0);

  // a trade after midnight goes into the bar of the day before
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := NewChart(LForm);
    LChart.Session := LNight;
    LChart.Bars.SetData(LDaily);
    AssertTrue('same night', LChart.AddTick(EncodeDate(2025, 3, 6) + EncodeTime(3, 0, 0, 0), 104, 9) = strUpdated);
    AssertTrue('the next', LChart.AddTick(EncodeDate(2025, 3, 6) + EncodeTime(18, 0, 0, 0), 105, 9) = strAppended);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.TrendLinesNotYetBroken;
const
  { lows that rise by two every ten bars (100, 102, 104, 106), highs ten above them, the last swing still going }
  TURNS: array[0..8] of Double = (100, 111, 102, 113, 104, 115, 106, 117, 112);
begin
  var LBars: TStockBarArray := nil;
  var LTime: Int64 := 20240101000000;
  var LPrice := 105.0;
  for var LTurn in TURNS do
  begin
    for var I := 1 to 5 do
    begin
      var LNext := LPrice + (LTurn - LPrice) * I / 5;
      LBars := LBars + [TStockBar.Make(LTime, LNext, LNext, LNext, LNext, 1)];
      LTime := LTime + 1000000;
      if LTime mod 100000000 > 28000000 then
      begin
        LTime := LTime - 28000000 + 100000000;
      end;
    end;

    LPrice := LTurn;
  end;

  FScene.Bars.SetData(LBars);
  FScene.ShowLast(Length(LBars));
  Draw;

  // one under the lows and one over the highs, the support first
  var LLines := FScene.AutoTrends;
  AssertEquals('two lines', 2, Length(LLines));
  AssertFalse('the support', LLines[0].IsResistance);
  AssertEquals('from the first low', 4, LLines[0].Bar1);
  AssertEquals('rising', 0.2, LLines[0].Slope, 0.0001);
  AssertEquals('four lows on it', 4, LLines[0].Touches);
  AssertEquals('its value now', 108, LLines[0].ValueAt(44), 0.001);
  AssertTrue('the resistance', LLines[1].IsResistance);
  AssertEquals('four highs on it', 4, LLines[1].Touches);

  // a bar that falls through the support takes it away; the resistance stays
  LBars[High(LBars)] := TStockBar.Make(LBars[High(LBars)].Time, 112, 112, 101, 103, 1);
  FScene.Bars.SetData(LBars);
  FScene.ShowLast(Length(LBars));
  Draw;
  LLines := FScene.AutoTrends;
  AssertEquals('one left', 1, Length(LLines));
  AssertTrue('the resistance stays', LLines[0].IsResistance);

  // drawn when asked for, and kept with the settings
  var LPlain := Length(Draw);
  FScene.ShowAutoTrends := True;
  AssertTrue('drawn', Length(Draw) > LPlain);
  var LKept := FScene.ToJson;
  FScene.ShowAutoTrends := False;
  FScene.LoadJson(LKept);
  AssertTrue('kept', FScene.ShowAutoTrends);
end;

procedure TStockChartTests.LevelsThePriceKeepsComingBackTo;
const
  { a price that turns at 120 three times and at 100 three times, then goes off to 140 }
  TURNS: array[0..7] of Double = (100, 120, 100.4, 120.5, 100.2, 119.8, 110, 140);
begin
  var LBars: TStockBarArray := nil;
  var LTime: Int64 := 20240101000000;
  var LPrice := 110.0;
  for var LTurn in TURNS do
  begin
    for var I := 1 to 5 do
    begin
      var LNext := LPrice + (LTurn - LPrice) * I / 5;
      LBars := LBars + [TStockBar.Make(LTime, LNext, LNext, LNext, LNext, 1)];
      LTime := LTime + 1000000;
      if LTime mod 100000000 > 28000000 then
      begin
        LTime := LTime - 28000000 + 100000000;
      end;
    end;

    LPrice := LTurn;
  end;

  FScene.Bars.SetData(LBars);
  FScene.ShowLast(Length(LBars));
  Draw;

  // the turns: the first bar as a high, then seven turns and the end still on its way
  var LPivots := TStockLevels.Pivots(FScene.Shown, 0, 3);
  AssertEquals('turns', 9, Length(LPivots));
  AssertTrue('the start is a high', LPivots[0].IsPeak);
  AssertFalse('then a low', LPivots[1].IsPeak);
  AssertEquals('at 100', 100, LPivots[1].Price, 0.001);
  AssertTrue('then a high', LPivots[2].IsPeak);

  // two levels, the lower first; the close of 140 is above both, so both hold the price up
  var LLevels := FScene.AutoLevels;
  AssertEquals('levels', 2, Length(LLevels));
  AssertEquals('about 100', 100.2, LLevels[0].Price, 0.001);
  AssertEquals('three touches', 3, LLevels[0].Touches);
  AssertEquals('about 120', 120.1, LLevels[1].Price, 0.001);
  AssertFalse('under the close', LLevels[1].IsResistance);
  AssertEquals('first touched', 4, LLevels[0].First);

  // asking for more touches, or for prices near the close only, leaves none
  var LParams := TStockLevelParams.Default;
  LParams.MinTouches := 4;
  FScene.LevelParams := LParams;
  AssertEquals('four touches', 0, Length(FScene.AutoLevels));
  LParams := TStockLevelParams.Default;
  LParams.RangePercent := 20;
  FScene.LevelParams := LParams;
  AssertEquals('near the close', 1, Length(FScene.AutoLevels));
  LParams.RangePercent := 0;
  LParams.MaxCount := 1;
  FScene.LevelParams := LParams;
  AssertEquals('the strongest', 1, Length(FScene.AutoLevels));

  // drawn when asked for, and kept with the settings
  FScene.LevelParams := TStockLevelParams.Default;
  var LPlain := Length(Draw);
  FScene.ShowAutoLevels := True;
  AssertTrue('drawn', Length(Draw) > LPlain);
  var LKept := FScene.ToJson;
  FScene.ShowAutoLevels := False;
  FScene.LoadJson(LKept);
  AssertTrue('kept', FScene.ShowAutoLevels);
end;

procedure TStockChartTests.BarsThatStandOut;
begin
  FScene.ShowLast(60);
  Draw;
  var LTime := FScene.Shown[FScene.Shown.Count - 5].Time;
  AssertFalse('none yet', FScene.HasHighlights(0));

  // one that stays, one that blinks, one that goes after two seconds
  FScene.AddHighlight(LTime, sheOutline, clRed, 1000);
  FScene.AddHighlight(LTime, sheRing, clBlue, 1000, True);
  FScene.AddHighlight(LTime + 1, sheMarker, clGreen, 1000, False, 2000, 'A');
  AssertEquals('three', 3, Length(FScene.Highlights));
  AssertTrue('some move', FScene.HighlightsMove);
  AssertEquals('whole', 1, FScene.HighlightAlpha(0, 5000), 0.001);

  // blinking: 0.7 at the start of a second, 1 a quarter in, 0.4 three quarters in
  AssertEquals('start', 0.7, FScene.HighlightAlpha(1, 1000), 0.001);
  AssertEquals('brightest', 1.0, FScene.HighlightAlpha(1, 1250), 0.001);
  AssertEquals('dimmest', 0.4, FScene.HighlightAlpha(1, 1750), 0.001);

  // fading over five seconds once its time is over
  AssertEquals('still whole', 1, FScene.HighlightAlpha(2, 3000), 0.001);
  AssertEquals('half gone', 0.5, FScene.HighlightAlpha(2, 5500), 0.001);
  AssertTrue('there', FScene.HasHighlights(7900));
  AssertEquals('three still', 3, Length(FScene.Highlights));
  AssertTrue('swept', FScene.HasHighlights(8100));
  AssertEquals('two left', 2, Length(FScene.Highlights));

  // the same bar and way again takes the place of the first
  FScene.AddHighlight(LTime, sheOutline, clGreen, 9000);
  AssertEquals('still two', 2, Length(FScene.Highlights));
  AssertTrue('the new colour', FScene.Highlights[0].Color = clGreen);

  // drawing them does not fail, on a bar in sight or one that is not there
  FScene.AddHighlight(19000101000000, sheFill, clRed, 9000);
  FScene.OverAt := 9000;
  Draw;

  FScene.RemoveHighlights(LTime);
  AssertEquals('one left', 1, Length(FScene.Highlights));
  AssertFalse('nothing moves', FScene.HighlightsMove);
  FScene.ClearHighlights;
  AssertFalse('none', FScene.HasHighlights(9000));

  // by why they stand out: an alert over the rest whatever came first, each with a colour of its own
  FScene.AddHighlight(LTime, sheRing, clDefault, 0, False, 0, '', shsAlert);
  FScene.AddHighlight(LTime, sheRing, clDefault, 0);
  FScene.AddHighlight(LTime + 1, sheRing, clRed, 0, False, 0, '', shsSignal);
  FScene.AddHighlight(LTime + 2, sheRing, clRed, 0);
  AssertEquals('one bar, two reasons', 4, Length(FScene.Highlights));
  AssertTrue('the user''s first', (FScene.Highlights[0].Source = shsUser) and (FScene.Highlights[0].Time = LTime));
  AssertTrue('in the order they came', FScene.Highlights[1].Time = LTime + 2);
  AssertTrue('then the signal', FScene.Highlights[2].Source = shsSignal);
  AssertTrue('the alert on top', FScene.Highlights[3].Source = shsAlert);
  AssertTrue('a colour for each reason', (FScene.Highlights[0].Color = STOCK_HIGHLIGHT_COLORS[shsUser]) and
    (FScene.Highlights[3].Color = STOCK_HIGHLIGHT_COLORS[shsAlert]));
  AssertTrue('or the one given', FScene.Highlights[2].Color = clRed);
  FScene.ClearHighlights(shsUser);
  AssertEquals('only the user''s go', 2, Length(FScene.Highlights));
  FScene.ClearHighlights;
end;

procedure TStockChartTests.OrdersBesideTheDaysBar;
begin
  FScene.Bars.SetData(Sample(60, True));
  FScene.ShowLast(30);
  FScene.ShowTodayBar := True;
  Draw;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  AssertTrue('the day''s bar', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth));
  var LNarrow := LSlot.Width;
  AssertEquals('no orders, no bars', 0, Length(FScene.OrderBookBars));

  // three steps a side around the last price; one of them has nothing, one is far above what is in sight
  var LPrice := FScene.Shown[FScene.Shown.Count - 1].Close;
  var LFar := LPrice + 5000;
  FScene.SetOrderBook(
    [TStockBookLevel.Make(LPrice + 100, 300), TStockBookLevel.Make(LPrice + 200, 0), TStockBookLevel.Make(LFar, 600)],
    [TStockBookLevel.Make(LPrice - 100, 150), TStockBookLevel.Make(LPrice - 200, 450), TStockBookLevel.Make(LPrice - 300, NaN)]);
  AssertTrue('to be drawn again', FScene.NeedsGround);
  Draw;
  var LMap := FScene.Panes[0].Map;
  AssertTrue('the strip is wider', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth) and (LSlot.Width > LNarrow));
  AssertTrue('the axis holds the far step', LMap.Y(LFar) >= LMap.Plot.Top - 0.5);

  var LBars := FScene.OrderBookBars;
  AssertEquals('the steps that have something', 4, Length(LBars));
  var LLongest: Single := 0;
  for var LBar in LBars do
  begin
    AssertTrue('right of the body', LBar.Rect.Left > LCenter + LBodyWidth / 2);
    AssertTrue('inside the prices', LBar.Rect.Right <= LMap.Plot.Right);
    AssertEquals('at its price', LMap.Y(LBar.Level.Price), (LBar.Rect.Top + LBar.Rect.Bottom) / 2, 1.5);
    AssertEquals('asks above the price', LBar.Level.Price > LPrice, LBar.IsAsk);
    LLongest := Max(LLongest, LBar.Rect.Width);
  end;

  for var LBar in LBars do
  begin
    // lengths in proportion to the largest of both sides (600)
    AssertEquals('as long as its volume', LLongest * LBar.Level.Volume / 600, LBar.Rect.Width, 1);
  end;

  // the first has nothing to differ from; the next tells how much the totals moved
  AssertEquals('nothing yet', 0, FScene.AskChange, 0);
  FScene.SetOrderBook([TStockBookLevel.Make(LPrice + 100, 1000)], [TStockBookLevel.Make(LPrice - 100, 600)]);
  AssertEquals('asks grew', 100, FScene.AskChange, 0);
  AssertEquals('bids did not move', 0, FScene.BidChange, 0);
  FScene.SetOrderBook([TStockBookLevel.Make(LPrice + 100, 1000)], [TStockBookLevel.Make(LPrice - 100, 500)]);
  AssertEquals('the last change stays', 100, FScene.AskChange, 0);
  AssertEquals('bids shrank', -100, FScene.BidChange, 0);

  // a trade rises outside the totals written over the bars, not over them
  Draw;
  LBars := FScene.OrderBookBars;
  FScene.NoteTick(LPrice, 5, 0);
  var LPlaces := FScene.TickEffectPlaces(0);
  var LTop := LBars[0].Rect.Top;
  for var LBar in LBars do
  begin
    LTop := Min(LTop, LBar.Rect.Top);
  end;

  AssertTrue('over the bars', LPlaces[0].X > LCenter + LBodyWidth / 2);
  AssertTrue('above the totals of the asks', LPlaces[0].Y < LTop - 8 - 12);

  FScene.ClearOrderBook;
  Draw;
  AssertEquals('cleared', 0, Length(FScene.OrderBookBars));
  AssertTrue('narrow again', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth) and (Abs(LSlot.Width - LNarrow) < 0.01));
end;

procedure TStockChartTests.TheDayAsOneBar;
begin
  // bars of a day and no time: no bar for the day
  var LToday: TStockTodayBar;
  FScene.ShowTodayBar := True;
  Draw;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  if FScene.Shown[FScene.Shown.Count - 1].Time mod 1000000 = 0 then
  begin
    AssertFalse('daily bars have none', FScene.TodayBar(LToday));
    AssertFalse('and no place', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth));
  end;

  // two days of minutes: the second day is the one
  var LBars := Sample(90, True);
  for var I := 60 to 89 do
  begin
    LBars[I].Time := LBars[I].Time + 1000000;
  end;

  FScene.Bars.SetData(LBars);
  FScene.ShowLast(20);
  Draw;
  AssertTrue('minutes have one', FScene.TodayBar(LToday));
  AssertEquals('from the first bar of the day', 60, LToday.FirstIndex);
  AssertEquals('to the last', 89, LToday.LastIndex);
  AssertEquals('opens with the first', LBars[60].Open, LToday.Open, 0);
  AssertEquals('closes with the last', LBars[89].Close, LToday.Close, 0);
  AssertEquals('the close before', LBars[88].Close, LToday.PreviousClose, 0);
  var LHigh := LBars[60].High;
  var LLow := LBars[60].Low;
  var LHighTime := LBars[60].Time;
  var LVolume: Double := 0;
  for var I := 60 to 89 do
  begin
    if LBars[I].High > LHigh then
    begin
      LHigh := LBars[I].High;
      LHighTime := LBars[I].Time;
    end;

    LLow := Min(LLow, LBars[I].Low);
    LVolume := LVolume + LBars[I].Volume;
  end;

  AssertEquals('the high of the day', LHigh, LToday.High, 0);
  AssertEquals('when it first came', LHighTime, LToday.HighTime);
  AssertEquals('the low of the day', LLow, LToday.Low, 0);
  AssertEquals('its volume', LVolume, LToday.Volume, 0.5);

  // at the right end of the prices, and the axis holds the whole day though only twenty bars are in sight
  var LMap := FScene.Panes[0].Map;
  AssertTrue('has a place', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth));
  AssertEquals('at the right end', LMap.Plot.Right, LSlot.Right, 0.01);
  AssertTrue('a body of 9 to 21, odd', (LBodyWidth >= 9) and (LBodyWidth <= 21) and Odd(Round(LBodyWidth)));
  AssertTrue('inside its strip', (LCenter > LSlot.Left) and (LCenter < LSlot.Right));
  AssertTrue('the high is in sight', LMap.Y(LToday.High) >= LMap.Plot.Top - 0.5);
  AssertTrue('the low is in sight', LMap.Y(LToday.Low) <= LMap.Plot.Bottom + 0.5);

  // the last bar stands left of the strip, and going back leaves no bar under it
  AssertEquals('the bars end at the strip', LSlot.Left, FScene.BarsRight, 0.01);
  AssertTrue('the last bar beside the strip', (LMap.X(89) < LSlot.Left) and (LMap.X(89) > LSlot.Left - 5 * LMap.Pitch));
  AssertEquals('as many bars as asked for', LMap.Plot.Left + FScene.VisibleCount * LMap.Pitch, LSlot.Left, 6);
  FScene.First := 40;
  Draw;
  LMap := FScene.Panes[0].Map;
  var LHidden := Round(LMap.BarAt((LSlot.Left + LSlot.Right) / 2));
  AssertTrue('there would be a bar', (LHidden > 40) and (LHidden < 90));
  var LCross: TStockCross;
  LCross.IsOn := True;
  LCross.X := LMap.X(LHidden);
  LCross.Y := LMap.Y((LBars[LHidden].High + LBars[LHidden].Low) / 2);
  FScene.Cross := LCross;
  AssertEquals('no bar to point at in the strip', -1, FScene.BarUnderCross);
  FScene.Cross := Default(TStockCross);
  FScene.ShowLast(20);
  Draw;
  LMap := FScene.Panes[0].Map;

  // a trade rises from the body of the day's bar
  FScene.NoteTick(LToday.Close, 5, 0);
  var LPlaces := FScene.TickEffectPlaces(0);
  AssertEquals('over the day''s bar', LCenter, LPlaces[0].X, 0.01);
  AssertEquals('above its body', LMap.Y(Max(LToday.Open, LToday.Close)) - 8, LPlaces[0].Y, 0.01);
  FScene.ClearTickEffects;

  // the volume of each bar, from the first at the bottom to the last at the top
  var LRows := FScene.TodayVolumeRows;
  AssertEquals('a row for each pixel of the day', Round(LMap.Y(LToday.Low)) - Round(LMap.Y(LToday.High)), Length(LRows));
  AssertEquals('from the low', Round(LMap.Y(LToday.Low)), LRows[0].Bottom, 0.01);
  var LMost: Double := 0;
  var LBuying: Double := 0;
  for var I := 60 to 89 do
  begin
    LMost := Max(LMost, LBars[I].Volume);
    if LBars[I].Close >= LBars[I].Open then
    begin
      LBuying := LBuying + LBars[I].Volume;
    end;
  end;

  var LRoom := LCenter - Trunc(LBodyWidth) div 2 - 1 - LSlot.Left;
  AssertEquals('the first bar', LBars[60].Volume / LMost * LRoom, LRows[0].Width, 1);
  AssertEquals('the last bar', LBars[89].Volume / LMost * LRoom, LRows[High(LRows)].Width, 1);

  // the two sides by the way the bars went: sold above, bought below
  AssertEquals('bought', LBuying, LToday.BuyVolume, 0.5);
  var LSell, LBuy: TRectF;
  AssertTrue('two sides', FScene.TodaySidePlaces(LSell, LBuy));
  AssertEquals('one on the other', LSell.Bottom, LBuy.Top, 0.01);
  AssertEquals('by their share', LBuying / LToday.Volume, LBuy.Height / (LSell.Height + LBuy.Height), 0.03);
  AssertTrue('in the volume pane', (LSell.Top >= FScene.Panes[1].Map.Plot.Top) and
    (Abs(LBuy.Bottom - FScene.Panes[1].Map.Plot.Bottom) < 0.01));

  FScene.ShowTodayVolume := False;
  AssertEquals('off: no rows', 0, Length(FScene.TodayVolumeRows));
  AssertFalse('off: no sides', FScene.TodaySidePlaces(LSell, LBuy));
  var LSaved := FScene.ToJson;
  FScene.ShowTodayVolume := True;
  FScene.LoadJson(LSaved);
  AssertFalse('kept in the settings', FScene.ShowTodayVolume);
  FScene.ShowTodayVolume := True;

  FScene.ShowTodayBar := False;
  AssertEquals('no bar, no rows', 0, Length(FScene.TodayVolumeRows));
  AssertFalse('off: no place', FScene.TodayBarPlace(LSlot, LCenter, LBodyWidth));
end;

procedure TStockChartTests.TradesRiseAndFade;
begin
  FScene.ShowLast(60);
  FScene.TickEffectMs := 1000;
  Draw;
  var LMap := FScene.Panes[0].Map;
  var LLast := FScene.Shown[FScene.Shown.Count - 1];
  AssertFalse('none yet', FScene.HasTickEffects(0));

  // the first trade has no trade before it: it counts as a rise
  FScene.NoteTick(LLast.Close, 7, 1000);
  var LPlaces := FScene.TickEffectPlaces(1000);
  AssertEquals('one', 1, Length(LPlaces));
  AssertEquals('its volume', '7', LPlaces[0].Text);
  AssertTrue('above', LPlaces[0].IsUp);
  AssertEquals('starts beside the bar', 8, LPlaces[0].Rise, 0.001);
  AssertEquals('whole', 1, LPlaces[0].Alpha, 0.001);
  AssertEquals('over the high', LMap.Y(LLast.High) - 8, LPlaces[0].Y, 0.01);

  // half way: three quarters of the way there (ease-out), half as clear
  LPlaces := FScene.TickEffectPlaces(1500);
  AssertEquals('risen', 8 + 16.5, LPlaces[0].Rise, 0.001);
  AssertEquals('fading', 0.5, LPlaces[0].Alpha, 0.001);

  // a lower trade goes below; one at the same price follows the side before it; no volume, no effect
  FScene.NoteTick(LLast.Close - 1, 3, 1500);
  FScene.NoteTick(LLast.Close - 1, 2, 1500);
  FScene.NoteTick(LLast.Close - 1, 0, 1500);
  LPlaces := FScene.TickEffectPlaces(1500);
  AssertEquals('three', 3, Length(LPlaces));
  AssertFalse('the newest first, below', LPlaces[0].IsUp);
  AssertEquals('beside the bar', 8, LPlaces[0].Rise, 0.001);
  AssertEquals('under the low', LMap.Y(LLast.Low) + 8, LPlaces[0].Y, 0.01);
  AssertFalse('the same side', LPlaces[1].IsUp);
  AssertEquals('twelve apart', 20, LPlaces[1].Rise, 0.001);

  AssertTrue('still some', FScene.HasTickEffects(2400));
  AssertEquals('the first has gone', 2, Length(FScene.TickEffectPlaces(2400)));
  AssertFalse('all gone', FScene.HasTickEffects(2500));

  // no more than twelve at a time
  for var I := 1 to 20 do
  begin
    FScene.NoteTick(LLast.Close + I, 1, 3000);
  end;

  AssertEquals('twelve', 12, Length(FScene.TickEffectPlaces(3000)));
  FScene.ClearTickEffects;
  AssertFalse('cleared', FScene.HasTickEffects(3000));
end;

procedure TStockChartTests.PanesTouchAndTheirBorderIsDragged;
begin
  FScene.ShowVolume := True;
  FScene.ShowLast(60);
  Draw;
  var LPrice := FScene.Panes[0].Map.Plot;
  var LVolume := FScene.Panes[1].Map.Plot;
  AssertEquals('no gap between the plots', LPrice.Bottom, LVolume.Top, 0.6);

  var LX := (LPrice.Left + LPrice.Right) / 2;
  AssertEquals('the border is found', 0, FScene.SplitterAt(LX, LPrice.Bottom));
  AssertEquals('not inside a plot', -1, FScene.SplitterAt(LX, LPrice.Bottom - 20));
  FScene.DragSplitter(0, LPrice.Bottom - 40);
  Draw;
  AssertEquals('the upper one is shorter', LPrice.Height - 40, FScene.Panes[0].Map.Plot.Height, 1.5);
  AssertEquals('the lower one is taller', LVolume.Height + 40, FScene.Panes[1].Map.Plot.Height, 1.5);
  AssertEquals('still touching', FScene.Panes[0].Map.Plot.Bottom, FScene.Panes[1].Map.Plot.Top, 0.6);
end;

procedure TStockChartTests.PriceLinesAreFoundAndMoved;
begin
  FScene.ShowLast(60);
  Draw;
  var LMap := FScene.Panes[0].Map;
  var LMiddle := LMap.ValueAt((LMap.Plot.Top + LMap.Plot.Bottom) / 2);
  var LAbove := LMap.ValueAt(LMap.Plot.Top + LMap.Plot.Height / 4);
  FScene.AddPriceLine(LMiddle, 'middle');
  FScene.AddPriceLine(LAbove, 'above');
  Draw;
  LMap := FScene.Panes[0].Map;
  var LX := (LMap.Plot.Left + LMap.Plot.Right) / 2;
  AssertEquals('the first', 0, FScene.PriceLineAt(LX, LMap.Y(LMiddle) + 2));
  AssertEquals('the second', 1, FScene.PriceLineAt(LX, LMap.Y(LAbove) - 3));
  AssertEquals('none between them', -1, FScene.PriceLineAt(LX, (LMap.Y(LMiddle) + LMap.Y(LAbove)) / 2));
  AssertEquals('none beside the plot', -1, FScene.PriceLineAt(LMap.Plot.Right + 20, LMap.Y(LMiddle)));

  FScene.MovePriceLine(0, LAbove);
  AssertEquals('moved', LAbove, FScene.PriceLines[0].Price, 1E-9);
  AssertEquals('the later one first where they meet', 1, FScene.PriceLineAt(LX, LMap.Y(LAbove)));
  FScene.MovePriceLine(5, 1);
  FScene.RemovePriceLine(5);
  AssertEquals('nothing for a number that is not there', 2, Length(FScene.PriceLines));
  FScene.RemovePriceLine(0);
  AssertEquals('one left', 1, Length(FScene.PriceLines));
  AssertEquals('the other one', 'above', FScene.PriceLines[0].Text);
end;

procedure TStockChartTests.MarksLinesAndExtremes;
begin
  FScene.ShowLast(100);
  var LPlain := Draw;
  var LBars := FScene.Shown;
  var LBought := LBars[LBars.Count - 40];
  FScene.ShowExtremes := True;
  FScene.ShowProfile := True;
  FScene.ProfileRows := 30;
  FScene.AddMark(LBought.Time, smkBuy, 'bought here');
  FScene.AddMark(LBars[LBars.Count - 10].Time, smkSell, 'sold here', LBars[LBars.Count - 10].Close);
  { before the first bar: nowhere to stand }
  FScene.AddMark(19990101000000, smkNote, 'long ago');
  FScene.AddPriceLine(LBought.Close, 'my price', $3366CC);
  FScene.AddPriceLine(LBought.Close * 100, 'far away');
  var LDrawn := Draw;
  AssertTrue('more is drawn', Length(LDrawn) > Length(LPlain));
  AssertTrue('the marks are named', LDrawn.Contains('bought here') and LDrawn.Contains('sold here'));
  AssertFalse('not one without a bar', LDrawn.Contains('long ago'));
  AssertTrue('the line in sight is named', LDrawn.Contains('my price'));
  AssertFalse('not the one out of sight', LDrawn.Contains('far away'));
  Picture('marks');

  var LJson := FScene.ToJson;
  var LOther := TStockScene.Create;
  try
    LOther.LoadJson(LJson);
    AssertEquals('the same again', LJson, LOther.ToJson);
    AssertTrue('switches', LOther.ShowExtremes and LOther.ShowProfile and (LOther.ProfileRows = 30));
    AssertEquals('marks', 3, Length(LOther.Marks));
    AssertTrue('a price only where one was given', IsNan(LOther.Marks[0].Price) and not IsNan(LOther.Marks[1].Price));
    AssertEquals('lines', 2, Length(LOther.PriceLines));
    AssertEquals('colour', $3366CC, Integer(LOther.PriceLines[0].Color));
    AssertTrue('no colour stays none', LOther.PriceLines[1].Color = clNone);

    LOther.LoadJson('{}');
    AssertFalse('off unless asked', LOther.ShowExtremes or LOther.ShowProfile);
    AssertEquals('and nothing kept', 0, Length(LOther.Marks) + Length(LOther.PriceLines));
  finally
    LOther.Free;
  end;

  FScene.ClearMarks;
  FScene.ClearPriceLines;
  AssertFalse('gone', Draw.Contains('bought here'));
end;

procedure TStockChartTests.DrawnWithTheMouse;
begin
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := NewChart(LForm);
    LChart.StartDrawing(dkTrendLine);
    Drag(LChart, 200, 200, 400, 120);
    AssertEquals('pressed and dragged', 1, LChart.Drawings.Count);
    AssertFalse('done', LChart.IsDrawing);
    AssertEquals('two points', 2, Length(LChart.Drawings[0].Points));

    LChart.StartDrawing(dkParallelChannel);
    for var I := 0 to 2 do
    begin
      Send(LChart, WM_LBUTTONDOWN, MK_LBUTTON, 500 + I * 60, 150 + (I mod 2) * 40);
      Send(LChart, WM_LBUTTONUP, 0, 500 + I * 60, 150 + (I mod 2) * 40);
    end;

    AssertEquals('three clicks', 2, LChart.Drawings.Count);
    AssertEquals('three points', 3, Length(LChart.Drawings[1].Points));

    LChart.StartDrawing(dkFreehand);
    Drag(LChart, 100, 100, 160, 140);
    AssertTrue('the pencil', Length(LChart.Drawings[2].Points) >= 3);

    LChart.StartDrawing(dkPitchfork);
    Send(LChart, WM_LBUTTONDOWN, MK_LBUTTON, 300, 200);
    Send(LChart, WM_LBUTTONUP, 0, 300, 200);
    LChart.CancelDrawing;
    AssertEquals('given up', 3, LChart.Drawings.Count);

    // an end of the first line, then the whole of it
    LChart.Selected := LChart.Drawings[0];
    Redraw(LChart);
    var LMap := LChart.Scene.Panes[0].Map;
    var LFrom := LMap.PointOf(LChart.Drawings[0].Points[1]);
    var LOther := LChart.Drawings[0].Points[0];
    Drag(LChart, LFrom.X, LFrom.Y, LFrom.X + 40, LFrom.Y + 30);
    var LTo := LMap.PointOf(LChart.Drawings[0].Points[1]);
    AssertEquals('an end moved', LFrom.Y + 30, LTo.Y, 1);
    AssertEquals('the other stayed', LOther.Price, LChart.Drawings[0].Points[0].Price, 0);
    LChart.DeleteSelected;
    AssertEquals('deleted', 2, LChart.Drawings.Count);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.KeysAndSplitter;
begin
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := NewChart(LForm);
    LChart.IndicatorList.Text := 'PriceMA'#13#10'RSI period=9'#13#10'NoSuchThing x=1';
    AssertEquals('from the lines', 2, LChart.Indicators.Count);
    AssertEquals('with its number', 9.0, LChart.Indicators.Instances[1].GetParam('period', 0), 0);
    Redraw(LChart);
    var LFirst := LChart.Scene.First;
    Drag(LChart, 300, 200, 400, 200);
    AssertTrue('dragged into the past', LChart.Scene.First < LFirst);
    LFirst := LChart.Scene.First;
    LChart.Perform(WM_KEYDOWN, VK_LEFT, 0);
    AssertEquals('one bar back', LFirst - 1, LChart.Scene.First, 0.001);
    LChart.Perform(WM_KEYDOWN, VK_END, 0);
    AssertTrue('to the end', LChart.Scene.First + LChart.Scene.VisibleCount > 400);

    var LPrice := LChart.Scene.Panes[0].Map.Plot;
    var LVolume := LChart.Scene.Panes[1].Map.Plot;
    Drag(LChart, 300, (LPrice.Bottom + LVolume.Top) / 2, 300, (LPrice.Bottom + LVolume.Top) / 2 - 50);
    Redraw(LChart);
    AssertEquals('the border went up', LVolume.Height + 50, LChart.Scene.Panes[1].Map.Plot.Height, 2);
    AssertTrue('an image with a name', (LChart.UIAName <> '') and (LChart.UIAValue <> ''));
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.ATickGrowsTheLastBar;
begin
  var LForm := TForm.CreateNew(nil);
  try
    var LChart := NewChart(LForm);
    LChart.Bars.SetData(Sample(10, True));
    LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 9, 30, 0), 99000, 7);
    AssertEquals('the same minute', 10, LChart.Bars.Count);
    AssertEquals('its high', 99000.0, LChart.Bars[9].High, 0);
    LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 10, 5, 0), 98000, 3);
    AssertEquals('the next minute', 11, LChart.Bars.Count);
    AssertEquals('starts on it', Int64(20250303091000), LChart.Bars[10].Time);

    // a trade of a bar that has passed, or one that makes no sense, is left out
    var LClose := LChart.Bars[10].Close;
    AssertTrue('late', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 8, 59, 0), 50000, 9) = strIgnored);
    AssertTrue('no price', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 10, 20, 0), 0, 1) = strIgnored);
    AssertTrue('not a number', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 10, 20, 0), NaN, 1) = strIgnored);
    AssertTrue('less than nothing', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 10, 20, 0), 98500, -1) = strIgnored);
    AssertEquals('nothing was added', 11, LChart.Bars.Count);
    AssertEquals('nor changed', LClose, LChart.Bars[10].Close, 0);
    AssertEquals('the bar before is as it was', 99000.0, LChart.Bars[9].High, 0);
    AssertTrue('the same bar', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 10, 40, 0), 98200, 2) = strUpdated);
    AssertTrue('a new bar', LChart.AddTick(EncodeDate(2025, 3, 3) + EncodeTime(9, 11, 0, 0), 98300, 2) = strAppended);
    LChart.Bars.Clear;
    LChart.AddTick(Now, 100);
    LChart.AddTick(Now, 101);
    AssertTrue('from nothing', LChart.Bars.Count in [1, 2]);
  finally
    LForm.Free;
  end;
end;

procedure TStockChartTests.WithoutTheOtherChart;
begin
  AssertTrue('the shared part', GetModuleHandleW('vclchartbase.fpl') <> 0);
  AssertTrue('the stock chart', GetModuleHandleW('vclstock.fpl') <> 0);
  AssertTrue('not the other', GetModuleHandleW('vclchart.fpl') = 0);
end;

initialization
  RegisterTest(TStockChartTests);

end.
