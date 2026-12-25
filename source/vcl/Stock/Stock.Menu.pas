/// <summary>주식 차트의 기본 문맥 메뉴 — 누른 자리에 맞는 항목과 차트 종류, 도구, 지표, 표시.</summary>
unit Stock.Menu;

interface

{$REGION 'uses'}
uses
  System.Types,
  Vcl.Bar,
  Stock.Scene,
  Vcl.StockChart;
{$ENDREGION}

type
  /// <summary>주식 차트의 기본 메뉴를 짓는다. TStockChart.ChartMenu 가 켜져 있으면 차트가 부른다.</summary>
  TStockMenu = class sealed
  public const
    /// <summary>이 유닛이 넣은 항목의 Name 은 모두 이것으로 시작한다.</summary>
    PREFIX = 'StockChartMenu';
  public
    /// <summary>전에 넣은 항목을 걷는다. 앱이 넣은 것은 그대로다.</summary>
    class procedure Clear(AMenu: TPopupMenu); static;
    /// <summary>전에 넣은 항목을 걷고 지금 상태로 다시 넣는다. 앱이 넣은 항목이 있으면 그 뒤에 구분선과 함께 붙는다.</summary>
    /// <param name="AAt">누른 자리(96DPI 의 px).</param>
    /// <param name="AHasPlace">누른 자리가 있는지. 글쇠로 띄우면 없다 — 그때는 고른 도구의 항목만 앞에 온다.</param>
    class procedure Fill(AChart: TStockChart; AMenu: TPopupMenu; const AAt: TPointF; AHasPlace: Boolean); static;
    /// <summary>화면에 보일 차트 종류의 이름.</summary>
    class function KindCaption(AKind: TStockChartKind): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.StrUtils,
  System.Math,
  System.Lang,
  System.Generics.Collections,
  Vcl.ActionTargets,
  Vcl.Dialogs,
  Stock.Types,
  Stock.Map,
  Stock.Indicators.Types,
  Stock.Drawings,
  Stock.Alerts,
  Stock.Replay;
{$ENDREGION}

resourcestring
  SStockKindCandle = '봉';
  SStockKindBar = '시고저종 막대';
  SStockKindHlcBar = '고저종 막대';
  SStockKindHeikinAshi = '하이킨아시';
  SStockKindLine = '선';
  SStockKindArea = '영역';
  SStockKindRenko = '렌코';
  SStockKindLineBreak = '삼선전환도';
  SStockKindEnvelope = '봉 감싸기';
  SStockKindEquiVolume = '이퀴볼륨';
  SStockKindCandleVolume = '캔들볼륨';
  SStockKindFlow = '플로우';
  SStockKindScatter = '점';
  SStockKindMesh = '그물망';
  SStockKindSwing = '스윙';
  SStockKindZigZag = '지그재그';
  SStockKindKagi = '카기';
  SStockKindPointFigure = '점수도';
  SStockMenuStopDrawing = '그리기 그만두기';
  SStockMenuDuplicate = '복제';
  SStockMenuLocked = '잠금';
  SStockMenuToFront = '맨 앞으로';
  SStockMenuToBack = '맨 뒤로';
  SStockMenuDelete = '삭제';
  SStockMenuAddLineFmt = '%s에 선 긋기';
  SStockMenuRemoveLineFmt = '%s 선 지우기';
  SStockMenuAddAlertFmt = '%s에 알림 걸기';
  SStockMenuRearmAlert = '알림 다시 걸기';
  SStockMenuRemoveAlert = '알림 지우기';
  SStockMenuHighlight = '이 봉 강조';
  SStockMenuUnhighlight = '이 봉 강조 지우기';
  SStockMenuRemoveFmt = '%s 지우기';
  SStockMenuKind = '차트 종류';
  SStockMenuTools = '그리기 도구';
  SStockMenuLines = '선';
  SStockMenuShapes = '도형';
  SStockMenuFib = '되돌림·피보나치';
  SStockMenuGann = '갠·피치포크';
  SStockMenuNotes = '글·표시';
  SStockMenuAnalysis = '측정·분석';
  SStockMenuHideTools = '그린 것 숨기기';
  SStockMenuClearTools = '그린 것 모두 지우기';
  SStockMenuIndicators = '지표';
  SStockMenuShow = '표시';
  SStockMenuVolume = '거래량';
  SStockMenuLog = '로그 축';
  SStockMenuCrosshair = '십자선';
  SStockMenuBarTip = '봉 정보 상자';
  SStockMenuLastChange = '등락률';
  SStockMenuExtremes = '최고가·최저가';
  SStockMenuTodayBar = '오늘의 봉';
  SStockMenuProfile = '매물대';
  SStockMenuLevels = '지지·저항선';
  SStockMenuTrends = '추세선 찾기';
  SStockMenuReplay = '여기부터 다시 보기';
  SStockMenuReplayPlay = '재생';
  SStockMenuReplayPause = '멈춤';
  SStockMenuReplayStop = '다시 보기 끝내기';
  SStockMenuMinimap = '미니맵';
  SStockMenuLatest = '최근 봉으로';
  SStockMenuAll = '모두 보기';
  SStockMenuCopy = '그림 복사';
  SStockMenuSave = '그림 저장...';
  SStockMenuSaveFilter = 'PNG 그림|*.png|SVG 그림|*.svg';

var
  MenuResStrings: array[0..63] of TResStringItem;

type
  TToggle = reference to procedure(AIsOn: Boolean);
  TWork = reference to procedure;

const
  LINES: array[0..9] of TStockDrawingKind = (dkTrendLine, dkRay, dkExtendedLine, dkHorizontalLine, dkVerticalLine, dkCrossLine,
    dkParallelChannel, dkThirds, dkQuarters, dkPriceSteps);
  SHAPES: array[0..4] of TStockDrawingKind = (dkRectangle, dkEllipse, dkCircle, dkArc, dkFreehand);
  FIBS: array[0..5] of TStockDrawingKind = (dkFibRetracement, dkFibExtension, dkFibFan, dkFibArc, dkFibTimeZone,
    dkPercentRetracement);
  GANNS: array[0..7] of TStockDrawingKind = (dkGannFan, dkGannBox, dkGannAngle, dkPitchfork, dkSchiffPitchfork, dkInsidePitchfork,
    dkSpeedFan, dkSpeedArc);
  NOTES: array[0..4] of TStockDrawingKind = (dkText, dkCallout, dkArrow, dkPriceLabel, dkBarPrice);
  ANALYSES: array[0..7] of TStockDrawingKind = (dkMeasure, dkLongPosition, dkShortPosition, dkRegressionLine, dkRegressionChannel,
    dkAnchoredVwap, dkElliottWave, dkCycle);

  { 자주 쓰는 지표. 나머지는 차트에 있을 때만 보인다 }
  COMMON: array[0..9] of string = ('PriceMA', 'BollingerBands', 'Ichimoku', 'PSAR', 'MACD', 'RSI', 'Stochastic', 'CCI', 'OBV',
    'Disparity');

type
  { 항목을 더할 곳: 메뉴의 맨 위 줄이거나 하위 메뉴 }
  TMenuPlace = record
    Menu: TPopupMenu;
    Group: TMenuItem;
    function Items: TMenuItems;
    function AddItem(const ACaption: string; AWork: TWork; const AShortcut: string): TMenuItem;
  end;

function TMenuPlace.Items: TMenuItems;
begin
  Result := if Group <> nil then Group.Items else Menu.Items;
end;

function TMenuPlace.AddItem(const ACaption: string; AWork: TWork; const AShortcut: string): TMenuItem;
begin
  var LClick: TMenuClickEvent := procedure(ASender: TObject)
    begin
      AWork();
    end;
  Result := if Group <> nil then Group.AddItem(ACaption, LClick, AShortcut) else Menu.AddItem(ACaption, LClick, AShortcut);
end;

{ 항목을 더한다. 값을 인자로 받아 처리기마다 제 것을 붙잡는다 }
function AddWork(AItems: TMenuPlace; const AName, ACaption: string; AWork: TWork; const AShortcut: string = ''): TMenuItem;
begin
  Result := AItems.AddItem(ACaption, AWork, AShortcut);
  Result.Name := TStockMenu.PREFIX + AName;
end;

function AddToggle(AItems: TMenuPlace; const AName, ACaption: string; AIsOn: Boolean; AToggle: TToggle): TMenuItem;
begin
  Result := AddWork(AItems, AName, ACaption,
    procedure
    begin
      AToggle(not AIsOn);
    end);
  Result.Checked := AIsOn;
end;

function AddGroup(AItems: TMenuPlace; const AName, ACaption: string): TMenuPlace;
begin
  Result := AItems;
  Result.Group := if AItems.Group <> nil then AItems.Group.AddSubmenu(ACaption) else AItems.Menu.AddSubmenu(ACaption);
  Result.Group.Name := TStockMenu.PREFIX + AName;
end;

procedure AddLine(AItems: TMenuPlace);
begin
  if AItems.Items.Count = 0 then
  begin
    Exit;
  end;

  var LLine := if AItems.Group <> nil then AItems.Group.AddSeparator else AItems.Menu.AddSeparator;
  LLine.Name := TStockMenu.PREFIX + 'Line';
end;

{$REGION '그린 것 하나'}
procedure AddDrawingItems(AChart: TStockChart; AItems: TMenuPlace; ADrawing: TStockDrawing);

  { 메뉴가 떠 있는 동안 사라졌으면 하지 않는다 }
  procedure AddFor(const AName, ACaption: string; AIsEnabled: Boolean; AWork: TWork; const AShortcut: string = '');
  begin
    AddWork(AItems, AName, ACaption,
      procedure
      begin
        if AChart.Drawings.IndexOf(ADrawing) >= 0 then
        begin
          AWork();
          AChart.Changed;
        end;
      end, AShortcut).Enabled := AIsEnabled;
  end;

begin
  AddFor('Duplicate', SStockMenuDuplicate, True,
    procedure
    begin
      var LJson := ADrawing.ToJson;
      try
        var LCopy := TStockDrawing.FromJson(LJson);
        if LCopy <> nil then
        begin
          LCopy.Locked := False;
          // 겹쳐서 안 보이지 않게 조금 비켜 놓는다
          LCopy.Drag(AChart.Scene.Panes[0].Map, Copy(LCopy.Points), -1, TPointF.Create(0, 0), TPointF.Create(16, 16));
          AChart.Drawings.AddLoaded(LCopy);
          AChart.Selected := LCopy;
        end;
      finally
        LJson.Free;
      end;
    end);
  AddFor('Locked', SStockMenuLocked, True,
    procedure
    begin
      ADrawing.Locked := not ADrawing.Locked;
    end);
  AItems.Items[AItems.Items.Count - 1].Checked := ADrawing.Locked;
  AddFor('ToFront', SStockMenuToFront, AChart.Drawings.Last <> ADrawing,
    procedure
    begin
      AChart.Drawings.Move(AChart.Drawings.IndexOf(ADrawing), AChart.Drawings.Count - 1);
    end);
  AddFor('ToBack', SStockMenuToBack, AChart.Drawings.First <> ADrawing,
    procedure
    begin
      AChart.Drawings.Move(AChart.Drawings.IndexOf(ADrawing), 0);
    end);
  AddFor('Delete', SStockMenuDelete, not ADrawing.Locked,
    procedure
    begin
      AChart.Selected := ADrawing;
      AChart.DeleteSelected;
    end, 'Del');
end;
{$ENDREGION}

{$REGION '누른 자리'}
procedure AddPriceItems(AChart: TStockChart; AItems: TMenuPlace; const AAt: TPointF);

  { 메뉴가 떠 있는 동안 사라졌으면 하지 않는다 }
  procedure AddAlertWork(const AName, ACaption: string; AAlert: TStockAlert; AWork: TWork);
  begin
    AddWork(AItems, AName, ACaption,
      procedure
      begin
        if AChart.Alerts.IndexOf(AAlert) >= 0 then
        begin
          AWork();
        end;
      end);
  end;

begin
  var LScene := AChart.Scene;
  var LAlert := LScene.AlertAt(AAt.X, AAt.Y);
  if LAlert <> nil then
  begin
    if LAlert.Triggered then
    begin
      AddAlertWork('RearmAlert', SStockMenuRearmAlert, LAlert,
        procedure
        begin
          AChart.RearmAlert(LAlert);
        end);
    end;

    AddAlertWork('RemoveAlert', SStockMenuRemoveAlert, LAlert,
      procedure
      begin
        AChart.RemoveAlert(LAlert);
      end);
    Exit;
  end;

  var LLine := LScene.PriceLineAt(AAt.X, AAt.Y);
  if LLine >= 0 then
  begin
    var LFound := LScene.PriceLines[LLine];
    var LTitle := if LFound.Text <> '' then LFound.Text else LScene.PriceText(LFound.Price);
    AddWork(AItems, 'RemoveLine', Format(SStockMenuRemoveLineFmt, [LTitle]),
      procedure
      begin
        LScene.RemovePriceLine(LLine);
        AChart.Changed;
      end);
    Exit;
  end;

  // 적히는 자릿수로 맞춘 값: 73,899.2314 같은 선이 되지 않는다
  var LPrice := LScene.RoundPrice(LScene.Panes[0].Map.ValueAt(AAt.Y));
  AddWork(AItems, 'AddLine', Format(SStockMenuAddLineFmt, [LScene.PriceText(LPrice)]),
    procedure
    begin
      AChart.AddPriceLine(LPrice);
    end);
  if LPrice > 0 then
  begin
    AddWork(AItems, 'AddAlert', Format(SStockMenuAddAlertFmt, [LScene.PriceText(LPrice)]),
      procedure
      begin
        AChart.AddAlert(LPrice);
      end);
  end;
end;

procedure AddBarItems(AChart: TStockChart; AItems: TMenuPlace; const AAt: TPointF);
begin
  var LScene := AChart.Scene;
  var LIndex := Round(LScene.Panes[0].Map.BarAt(AAt.X));
  if (LIndex < 0) or (LIndex >= LScene.Shown.Count) or (LScene.Kind in STOCK_TIMELESS_KINDS) or
    (AAt.X > LScene.BarsRight) then
  begin
    Exit;
  end;

  // 마지막 봉까지 다 보이는 자리에서는 다시 볼 것이 없다
  if (AChart.Replay.State = srsOff) and (LIndex < LScene.Shown.Count - 1) then
  begin
    var LCount := AChart.Bars.IndexOfTimeGE(LScene.Shown[LIndex + 1].Time);
    AddWork(AItems, 'Replay', SStockMenuReplay,
      procedure
      begin
        AChart.Replay.Start(LCount);
      end);
  end;

  // 묶어 보는 봉이면 그 안의 어느 시각에 붙은 것이든 이 봉의 것이다
  var LTime := LScene.Shown[LIndex].Time;
  var LNext := if LIndex < LScene.Shown.Count - 1 then LScene.Shown[LIndex + 1].Time else High(Int64);
  var LTimes: TArray<Int64> := nil;
  for var LHighlight in LScene.Highlights do
  begin
    if (LHighlight.Time >= LTime) and (LHighlight.Time < LNext) then
    begin
      LTimes := LTimes + [LHighlight.Time];
    end;
  end;

  if LTimes = nil then
  begin
    AddWork(AItems, 'Highlight', SStockMenuHighlight,
      procedure
      begin
        AChart.HighlightBar(StockDate(LTime), sheMarker, AChart.Colors.UpColor);
      end);
    Exit;
  end;

  AddWork(AItems, 'Unhighlight', SStockMenuUnhighlight,
    procedure
    begin
      for var LEach in LTimes do
      begin
        AChart.RemoveHighlight(StockDate(LEach));
      end;
    end);
end;

procedure AddReplayItems(AChart: TStockChart; AItems: TMenuPlace);
begin
  case AChart.Replay.State of
    srsOff:
      Exit;
    srsPaused:
      AddWork(AItems, 'ReplayPlay', SStockMenuReplayPlay,
        procedure
        begin
          AChart.Replay.Play;
        end, 'Space');
    srsPlaying:
      AddWork(AItems, 'ReplayPause', SStockMenuReplayPause,
        procedure
        begin
          AChart.Replay.Pause;
        end, 'Space');
  end;

  AddWork(AItems, 'ReplayStop', SStockMenuReplayStop,
    procedure
    begin
      AChart.Replay.Stop;
    end);
  AddLine(AItems);
end;

procedure RemoveIndicators(AChart: TStockChart; const AIds: TArray<string>);
begin
  for var LId in AIds do
  begin
    AChart.Indicators.Remove(LId);
  end;

  AChart.Changed;
end;

function TitleOf(AChart: TStockChart; const AType: string): string;
begin
  var LDef: TStockIndicatorDef;
  Result := if AChart.Indicators.TryGetDef(AType, LDef) then LDef.DisplayName else AType;
end;

procedure AddPaneItems(AChart: TStockChart; AItems: TMenuPlace; APane: Integer);

  procedure AddRemove(const AId, AType: string);
  begin
    AddWork(AItems, 'RemoveIndicator', Format(SStockMenuRemoveFmt, [TitleOf(AChart, AType)]),
      procedure
      begin
        RemoveIndicators(AChart, [AId]);
      end);
  end;

begin
  for var LIndicator in AChart.Indicators.Instances do
  begin
    if LIndicator.Visible and (LIndicator.PanelIndex = APane) then
    begin
      AddRemove(LIndicator.Id, LIndicator.IndicatorType);
    end;
  end;
end;
{$ENDREGION}

{$REGION '차트 전체'}
procedure AddKinds(AChart: TStockChart; AItems: TMenuPlace);

  procedure AddKind(AKind: TStockChartKind);
  begin
    var LItem := AddWork(AItems, 'Kind_' + STOCK_CHART_KIND_NAMES[AKind], TStockMenu.KindCaption(AKind),
      procedure
      begin
        AChart.Kind := AKind;
      end);
    LItem.RadioItem := True;
    LItem.Checked := AChart.Kind = AKind;
  end;

begin
  for var LKind := Low(TStockChartKind) to High(TStockChartKind) do
  begin
    AddKind(LKind);
  end;
end;

procedure AddTools(AChart: TStockChart; AItems: TMenuPlace);

  procedure AddTool(ATo: TMenuPlace; AKind: TStockDrawingKind);
  begin
    AddWork(ATo, 'Tool_' + AKind.Name, AKind.Caption,
      procedure
      begin
        AChart.StartDrawing(AKind);
      end);
  end;

  procedure AddToolGroup(const AName, ACaption: string; const AKinds: array of TStockDrawingKind);
  begin
    var LGroup := AddGroup(AItems, AName, ACaption);
    for var LKind in AKinds do
    begin
      AddTool(LGroup, LKind);
    end;
  end;

begin
  AddToolGroup('Lines', SStockMenuLines, LINES);
  AddToolGroup('Shapes', SStockMenuShapes, SHAPES);
  AddToolGroup('Fib', SStockMenuFib, FIBS);
  AddToolGroup('Gann', SStockMenuGann, GANNS);
  AddToolGroup('Notes', SStockMenuNotes, NOTES);
  AddToolGroup('Analysis', SStockMenuAnalysis, ANALYSES);
  if AChart.Drawings.Count = 0 then
  begin
    Exit;
  end;

  var LIsHidden := True;
  for var LDrawing in AChart.Drawings do
  begin
    LIsHidden := LIsHidden and not LDrawing.Visible;
  end;

  AddLine(AItems);
  AddToggle(AItems, 'HideTools', SStockMenuHideTools, LIsHidden,
    procedure(AIsOn: Boolean)
    begin
      for var LDrawing in AChart.Drawings do
      begin
        LDrawing.Visible := not AIsOn;
      end;

      AChart.Selected := nil;
      AChart.Changed;
    end);
  AddWork(AItems, 'ClearTools', SStockMenuClearTools,
    procedure
    begin
      AChart.Selected := nil;
      for var I := AChart.Drawings.Count - 1 downto 0 do
      begin
        // 잠근 것은 남는다
        if not AChart.Drawings[I].Locked then
        begin
          AChart.Drawings.Delete(I);
        end;
      end;

      AChart.Changed;
    end);
end;

procedure AddIndicators(AChart: TStockChart; AItems: TMenuPlace);

  procedure AddIndicator(const AType: string);
  begin
    var LIds: TArray<string> := nil;
    for var LIndicator in AChart.Indicators.Instances do
    begin
      if SameText(LIndicator.IndicatorType, AType) then
      begin
        LIds := LIds + [LIndicator.Id];
      end;
    end;

    AddToggle(AItems, 'Indicator_' + AType, TitleOf(AChart, AType), LIds <> nil,
      procedure(AIsOn: Boolean)
      begin
        if AIsOn then
        begin
          AChart.Indicators.Add(AType);
          AChart.Changed;
        end
        else
        begin
          RemoveIndicators(AChart, LIds);
        end;
      end);
  end;

begin
  for var LType in COMMON do
  begin
    AddIndicator(LType);
  end;

  var LOthers: TArray<string> := nil;
  for var LIndicator in AChart.Indicators.Instances do
  begin
    if (IndexText(LIndicator.IndicatorType, COMMON) < 0) and (IndexText(LIndicator.IndicatorType, LOthers) < 0) then
    begin
      LOthers := LOthers + [LIndicator.IndicatorType];
    end;
  end;

  if LOthers <> nil then
  begin
    AddLine(AItems);
    for var LType in LOthers do
    begin
      AddIndicator(LType);
    end;
  end;
end;

procedure AddShows(AChart: TStockChart; AItems: TMenuPlace);
begin
  AddToggle(AItems, 'Volume', SStockMenuVolume, AChart.ShowVolume,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowVolume := AIsOn;
    end);
  AddToggle(AItems, 'Log', SStockMenuLog, AChart.LogScale,
    procedure(AIsOn: Boolean)
    begin
      AChart.LogScale := AIsOn;
    end);
  AddToggle(AItems, 'Crosshair', SStockMenuCrosshair, AChart.ShowCrosshair,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowCrosshair := AIsOn;
    end);
  AddToggle(AItems, 'BarTip', SStockMenuBarTip, AChart.ShowBarTip,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowBarTip := AIsOn;
    end);
  AddToggle(AItems, 'LastChange', SStockMenuLastChange, AChart.ShowLastChange,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowLastChange := AIsOn;
    end);
  AddToggle(AItems, 'Extremes', SStockMenuExtremes, AChart.ShowExtremes,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowExtremes := AIsOn;
    end);
  AddToggle(AItems, 'TodayBar', SStockMenuTodayBar, AChart.ShowTodayBar,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowTodayBar := AIsOn;
    end);
  AddToggle(AItems, 'Profile', SStockMenuProfile, AChart.ShowVolumeProfile,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowVolumeProfile := AIsOn;
    end);
  AddToggle(AItems, 'Levels', SStockMenuLevels, AChart.ShowAutoLevels,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowAutoLevels := AIsOn;
    end);
  AddToggle(AItems, 'Trends', SStockMenuTrends, AChart.ShowAutoTrends,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowAutoTrends := AIsOn;
    end);
  AddToggle(AItems, 'Minimap', SStockMenuMinimap, AChart.ShowMinimap,
    procedure(AIsOn: Boolean)
    begin
      AChart.ShowMinimap := AIsOn;
    end);
end;

procedure SavePicture(AChart: TStockChart);
begin
  var LDialog := TSaveDialog.Create(nil);
  try
    LDialog.Filter := SStockMenuSaveFilter;
    LDialog.DefaultExt := 'png';
    if not LDialog.Execute then
    begin
      Exit;
    end;

    if SameText(ExtractFileExt(LDialog.FileName), '.svg') then
    begin
      AChart.SaveToSvg(LDialog.FileName);
    end
    else
    begin
      AChart.SaveToPng(LDialog.FileName);
    end;
  finally
    LDialog.Free;
  end;
end;

procedure AddChartItems(AChart: TStockChart; AItems: TMenuPlace);
begin
  AddKinds(AChart, AddGroup(AItems, 'Kind', SStockMenuKind));
  AddTools(AChart, AddGroup(AItems, 'Tools', SStockMenuTools));
  AddIndicators(AChart, AddGroup(AItems, 'Indicators', SStockMenuIndicators));
  AddShows(AChart, AddGroup(AItems, 'Show', SStockMenuShow));
  AddLine(AItems);
  AddWork(AItems, 'Latest', SStockMenuLatest,
    procedure
    begin
      AChart.ShowLast(Max(1, Round(AChart.Scene.VisibleCount)));
    end);
  AddWork(AItems, 'All', SStockMenuAll,
    procedure
    begin
      AChart.ExecuteView(vwZoomFit);
    end);
  AddLine(AItems);
  AddWork(AItems, 'Copy', SStockMenuCopy,
    procedure
    begin
      AChart.CopyToClipboard;
    end);
  AddWork(AItems, 'Save', SStockMenuSave,
    procedure
    begin
      SavePicture(AChart);
    end);
end;
{$ENDREGION}

{$REGION 'TStockMenu'}
class function TStockMenu.KindCaption(AKind: TStockChartKind): string;
begin
  case AKind of
    sckCandle: Result := SStockKindCandle;
    sckBar: Result := SStockKindBar;
    sckHlcBar: Result := SStockKindHlcBar;
    sckHeikinAshi: Result := SStockKindHeikinAshi;
    sckLine: Result := SStockKindLine;
    sckArea: Result := SStockKindArea;
    sckRenko: Result := SStockKindRenko;
    sckLineBreak: Result := SStockKindLineBreak;
    sckEnvelope: Result := SStockKindEnvelope;
    sckEquiVolume: Result := SStockKindEquiVolume;
    sckCandleVolume: Result := SStockKindCandleVolume;
    sckFlow: Result := SStockKindFlow;
    sckScatter: Result := SStockKindScatter;
    sckMesh: Result := SStockKindMesh;
    sckSwing: Result := SStockKindSwing;
    sckZigZag: Result := SStockKindZigZag;
    sckKagi: Result := SStockKindKagi;
  else
    Result := SStockKindPointFigure;
  end;
end;

class procedure TStockMenu.Clear(AMenu: TPopupMenu);
begin
  for var I := AMenu.Items.Count - 1 downto 0 do
  begin
    if AMenu.Items[I].Name.StartsWith(PREFIX) then
    begin
      AMenu.Items.Delete(I);
    end;
  end;
end;

class procedure TStockMenu.Fill(AChart: TStockChart; AMenu: TPopupMenu; const AAt: TPointF; AHasPlace: Boolean);
begin
  Clear(AMenu);
  var LItems := Default(TMenuPlace);
  LItems.Menu := AMenu;
  AddLine(LItems);
  if AChart.IsDrawing then
  begin
    AddWork(LItems, 'StopDrawing', SStockMenuStopDrawing,
      procedure
      begin
        AChart.CancelDrawing;
      end, 'Esc');
    Exit;
  end;

  if AChart.Bars.Count > 0 then
  begin
    var LBefore := LItems.Items.Count;
    var LPane := if AHasPlace then AChart.Scene.PaneAt(AAt.X, AAt.Y) else -1;
    if AHasPlace then
    begin
      var LPoint: Integer;
      var LDrawing := AChart.Scene.DrawingAt(AAt.X, AAt.Y, LPoint);
      if LDrawing <> nil then
      begin
        AChart.Selected := LDrawing;
        AddDrawingItems(AChart, LItems, LDrawing);
        Exit;
      end;
    end
    else if AChart.Selected <> nil then
    begin
      AddDrawingItems(AChart, LItems, AChart.Selected);
      Exit;
    end;

    AddReplayItems(AChart, LItems);
    LBefore := LItems.Items.Count;
    if LPane = 0 then
    begin
      AddPriceItems(AChart, LItems, AAt);
    end
    else if LPane > 0 then
    begin
      AddPaneItems(AChart, LItems, AChart.Scene.Panes[LPane].Id);
    end;

    if LPane >= 0 then
    begin
      AddBarItems(AChart, LItems, AAt);
    end;

    if LItems.Items.Count > LBefore then
    begin
      AddLine(LItems);
    end;
  end;

  AddChartItems(AChart, LItems);
end;
{$ENDREGION}

initialization
  MenuResStrings[0].Res := @SStockKindCandle; MenuResStrings[0].Name := 'SStockKindCandle';
  MenuResStrings[1].Res := @SStockKindBar; MenuResStrings[1].Name := 'SStockKindBar';
  MenuResStrings[2].Res := @SStockKindHlcBar; MenuResStrings[2].Name := 'SStockKindHlcBar';
  MenuResStrings[3].Res := @SStockKindHeikinAshi; MenuResStrings[3].Name := 'SStockKindHeikinAshi';
  MenuResStrings[4].Res := @SStockKindLine; MenuResStrings[4].Name := 'SStockKindLine';
  MenuResStrings[5].Res := @SStockKindArea; MenuResStrings[5].Name := 'SStockKindArea';
  MenuResStrings[6].Res := @SStockKindRenko; MenuResStrings[6].Name := 'SStockKindRenko';
  MenuResStrings[7].Res := @SStockKindLineBreak; MenuResStrings[7].Name := 'SStockKindLineBreak';
  MenuResStrings[8].Res := @SStockKindEnvelope; MenuResStrings[8].Name := 'SStockKindEnvelope';
  MenuResStrings[9].Res := @SStockKindEquiVolume; MenuResStrings[9].Name := 'SStockKindEquiVolume';
  MenuResStrings[10].Res := @SStockKindCandleVolume; MenuResStrings[10].Name := 'SStockKindCandleVolume';
  MenuResStrings[11].Res := @SStockKindFlow; MenuResStrings[11].Name := 'SStockKindFlow';
  MenuResStrings[12].Res := @SStockKindScatter; MenuResStrings[12].Name := 'SStockKindScatter';
  MenuResStrings[13].Res := @SStockKindMesh; MenuResStrings[13].Name := 'SStockKindMesh';
  MenuResStrings[14].Res := @SStockKindSwing; MenuResStrings[14].Name := 'SStockKindSwing';
  MenuResStrings[15].Res := @SStockKindZigZag; MenuResStrings[15].Name := 'SStockKindZigZag';
  MenuResStrings[16].Res := @SStockKindKagi; MenuResStrings[16].Name := 'SStockKindKagi';
  MenuResStrings[17].Res := @SStockKindPointFigure; MenuResStrings[17].Name := 'SStockKindPointFigure';
  MenuResStrings[18].Res := @SStockMenuStopDrawing; MenuResStrings[18].Name := 'SStockMenuStopDrawing';
  MenuResStrings[19].Res := @SStockMenuDuplicate; MenuResStrings[19].Name := 'SStockMenuDuplicate';
  MenuResStrings[20].Res := @SStockMenuLocked; MenuResStrings[20].Name := 'SStockMenuLocked';
  MenuResStrings[21].Res := @SStockMenuToFront; MenuResStrings[21].Name := 'SStockMenuToFront';
  MenuResStrings[22].Res := @SStockMenuToBack; MenuResStrings[22].Name := 'SStockMenuToBack';
  MenuResStrings[23].Res := @SStockMenuDelete; MenuResStrings[23].Name := 'SStockMenuDelete';
  MenuResStrings[24].Res := @SStockMenuAddLineFmt; MenuResStrings[24].Name := 'SStockMenuAddLineFmt';
  MenuResStrings[25].Res := @SStockMenuRemoveLineFmt; MenuResStrings[25].Name := 'SStockMenuRemoveLineFmt';
  MenuResStrings[26].Res := @SStockMenuHighlight; MenuResStrings[26].Name := 'SStockMenuHighlight';
  MenuResStrings[27].Res := @SStockMenuUnhighlight; MenuResStrings[27].Name := 'SStockMenuUnhighlight';
  MenuResStrings[28].Res := @SStockMenuRemoveFmt; MenuResStrings[28].Name := 'SStockMenuRemoveFmt';
  MenuResStrings[29].Res := @SStockMenuKind; MenuResStrings[29].Name := 'SStockMenuKind';
  MenuResStrings[30].Res := @SStockMenuTools; MenuResStrings[30].Name := 'SStockMenuTools';
  MenuResStrings[31].Res := @SStockMenuLines; MenuResStrings[31].Name := 'SStockMenuLines';
  MenuResStrings[32].Res := @SStockMenuShapes; MenuResStrings[32].Name := 'SStockMenuShapes';
  MenuResStrings[33].Res := @SStockMenuFib; MenuResStrings[33].Name := 'SStockMenuFib';
  MenuResStrings[34].Res := @SStockMenuGann; MenuResStrings[34].Name := 'SStockMenuGann';
  MenuResStrings[35].Res := @SStockMenuNotes; MenuResStrings[35].Name := 'SStockMenuNotes';
  MenuResStrings[36].Res := @SStockMenuAnalysis; MenuResStrings[36].Name := 'SStockMenuAnalysis';
  MenuResStrings[37].Res := @SStockMenuHideTools; MenuResStrings[37].Name := 'SStockMenuHideTools';
  MenuResStrings[38].Res := @SStockMenuClearTools; MenuResStrings[38].Name := 'SStockMenuClearTools';
  MenuResStrings[39].Res := @SStockMenuIndicators; MenuResStrings[39].Name := 'SStockMenuIndicators';
  MenuResStrings[40].Res := @SStockMenuShow; MenuResStrings[40].Name := 'SStockMenuShow';
  MenuResStrings[41].Res := @SStockMenuVolume; MenuResStrings[41].Name := 'SStockMenuVolume';
  MenuResStrings[42].Res := @SStockMenuLog; MenuResStrings[42].Name := 'SStockMenuLog';
  MenuResStrings[43].Res := @SStockMenuCrosshair; MenuResStrings[43].Name := 'SStockMenuCrosshair';
  MenuResStrings[44].Res := @SStockMenuBarTip; MenuResStrings[44].Name := 'SStockMenuBarTip';
  MenuResStrings[45].Res := @SStockMenuLastChange; MenuResStrings[45].Name := 'SStockMenuLastChange';
  MenuResStrings[46].Res := @SStockMenuExtremes; MenuResStrings[46].Name := 'SStockMenuExtremes';
  MenuResStrings[47].Res := @SStockMenuTodayBar; MenuResStrings[47].Name := 'SStockMenuTodayBar';
  MenuResStrings[48].Res := @SStockMenuProfile; MenuResStrings[48].Name := 'SStockMenuProfile';
  MenuResStrings[49].Res := @SStockMenuLevels; MenuResStrings[49].Name := 'SStockMenuLevels';
  MenuResStrings[50].Res := @SStockMenuTrends; MenuResStrings[50].Name := 'SStockMenuTrends';
  MenuResStrings[51].Res := @SStockMenuLatest; MenuResStrings[51].Name := 'SStockMenuLatest';
  MenuResStrings[52].Res := @SStockMenuAll; MenuResStrings[52].Name := 'SStockMenuAll';
  MenuResStrings[53].Res := @SStockMenuCopy; MenuResStrings[53].Name := 'SStockMenuCopy';
  MenuResStrings[54].Res := @SStockMenuSave; MenuResStrings[54].Name := 'SStockMenuSave';
  MenuResStrings[55].Res := @SStockMenuSaveFilter; MenuResStrings[55].Name := 'SStockMenuSaveFilter';
  MenuResStrings[56].Res := @SStockMenuAddAlertFmt; MenuResStrings[56].Name := 'SStockMenuAddAlertFmt';
  MenuResStrings[57].Res := @SStockMenuRearmAlert; MenuResStrings[57].Name := 'SStockMenuRearmAlert';
  MenuResStrings[58].Res := @SStockMenuRemoveAlert; MenuResStrings[58].Name := 'SStockMenuRemoveAlert';
  MenuResStrings[59].Res := @SStockMenuMinimap; MenuResStrings[59].Name := 'SStockMenuMinimap';
  MenuResStrings[60].Res := @SStockMenuReplay; MenuResStrings[60].Name := 'SStockMenuReplay';
  MenuResStrings[61].Res := @SStockMenuReplayPlay; MenuResStrings[61].Name := 'SStockMenuReplayPlay';
  MenuResStrings[62].Res := @SStockMenuReplayPause; MenuResStrings[62].Name := 'SStockMenuReplayPause';
  MenuResStrings[63].Res := @SStockMenuReplayStop; MenuResStrings[63].Name := 'SStockMenuReplayStop';
  RegisterLangStrings('Stock.Menu', MenuResStrings);

finalization
  UnregisterLangStrings(MenuResStrings);

end.
