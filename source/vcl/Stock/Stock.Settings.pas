/// <summary>주식 차트의 설정 가운데 속성 하나로 적히지 않는 것(지표, 영역의 높이, 가격선, 표시, 그린 도구, 장 시간, 찾는 조건)을
///   JSON 으로 적고 읽는다. TStockScene.ToJson 과 TStockChart 의 IJsonExtras 가 함께 쓴다.</summary>
unit Stock.Settings;

interface

{$REGION 'uses'}
uses
  System.Json,
  System.ObjectJson,
  Stock.Types,
  Stock.Scene;
{$ENDREGION}

type
  /// <summary>장면의 설정과 JSON 사이.</summary>
  TStockSettings = class
  public
    /// <summary>장면의 것을 AJson 에 더한다.</summary>
    /// <param name="AOptions">ojSkipDefaults 이면 비어 있거나 기본값인 것을 뺀다. 아니면 빈 것도 적어, 읽으면 그 상태로 돌아온다.</param>
    class procedure Save(AScene: TStockScene; AJson: TJsonObject; AOptions: TObjectJsonOptions); static;
    /// <summary>AJson 에 든 키만 장면에 넣는다. 키의 대소문자는 가리지 않는다.</summary>
    /// <param name="AProblems">읽지 못한 것이 더해진다. 목록의 한 항목이 틀리면 그 항목만 빠진다.</param>
    /// <param name="AHandledKeys">여기서 다룬 키가 AJson 에 적힌 그대로 더해진다.</param>
    /// <remarks>ojCheckOnly 이면 문제만 찾고 아무것도 바꾸지 않는다.</remarks>
    class procedure Apply(AScene: TStockScene; AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>); static;

    class procedure SaveColors(const AColors: TStockColors; AJson: TJsonObject); static;
    /// <summary>적힌 색만 바꾼다. APath 는 문제의 경로 앞에 붙는다.</summary>
    class procedure ApplyColors(AJson: TJsonObject; const APath: string; var AColors: TStockColors;
      var AProblems: TJsonProblems); static;
    class procedure SaveBarStyle(const AStyle: TStockBarStyle; AJson: TJsonObject); static;
    class procedure ApplyBarStyle(AJson: TJsonObject; const APath: string; var AStyle: TStockBarStyle;
      var AProblems: TJsonProblems); static;

    /// <summary>대소문자를 가리지 않고 찾은 키의 자리. 없으면 -1.</summary>
    class function IndexOfKey(AJson: TJsonObject; const AKey: string): Integer; static;
    class procedure AddProblem(var AProblems: TJsonProblems; const APath, ACode, AText, AExpected: string); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.SysUtils,
  System.StrUtils,
  System.Math,
  Vcl.Graphics,
  Vcl.ObjectJsonTypes,
  Stock.Levels,
  Stock.Drawings,
  Stock.Alerts,
  Stock.Indicators.Types,
  Stock.Indicators;
{$ENDREGION}

const
  NUMBER_TYPES = [jdtInt, jdtLong, jdtULong, jdtFloat];

class procedure TStockSettings.AddProblem(var AProblems: TJsonProblems; const APath, ACode, AText, AExpected: string);
begin
  var LProblem: TJsonProblem;
  LProblem.Path := APath;
  LProblem.Code := ACode;
  LProblem.Text := AText;
  LProblem.Expected := AExpected;
  AProblems := AProblems + [LProblem];
end;

class function TStockSettings.IndexOfKey(AJson: TJsonObject; const AKey: string): Integer;
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    if SameText(AJson.Names[I], AKey) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{$REGION '적기'}
procedure SaveParams(const AParams, ADefault: TStockLevelParams; AJson: TJsonObject; const AKey: string; AIsAll: Boolean);
begin
  var LIsSame := (AParams.SwingPercent = ADefault.SwingPercent) and (AParams.TolerancePercent = ADefault.TolerancePercent) and
    (AParams.MinTouches = ADefault.MinTouches) and (AParams.MaxCount = ADefault.MaxCount) and
    (AParams.Lookback = ADefault.Lookback) and (AParams.RangePercent = ADefault.RangePercent);
  if LIsSame and not AIsAll then
  begin
    Exit;
  end;

  var LItem := AJson.O[AKey];
  LItem.F['swingPercent'] := AParams.SwingPercent;
  LItem.F['tolerancePercent'] := AParams.TolerancePercent;
  LItem.I['minTouches'] := AParams.MinTouches;
  LItem.I['maxCount'] := AParams.MaxCount;
  LItem.I['lookback'] := AParams.Lookback;
  LItem.F['rangePercent'] := AParams.RangePercent;
end;

class procedure TStockSettings.Save(AScene: TStockScene; AJson: TJsonObject; AOptions: TObjectJsonOptions);
begin
  var LIsAll := not (ojSkipDefaults in AOptions);

  // A[] 와 O[] 는 없으면 만든다: 빈 것도 적을 때는 한 번 읽는 것으로 자리가 생긴다
  if LIsAll or (AScene.Indicators.Instances.Count > 0) then
  begin
    var LItems := AJson.A['indicators'];
    for var LIndicator in AScene.Indicators.Instances do
    begin
      var LItem := LItems.AddObject;
      LItem.S['type'] := LIndicator.IndicatorType;
      LItem.I['pane'] := LIndicator.PanelIndex;
      LItem.B['visible'] := LIndicator.Visible;
      var LDef: TStockIndicatorDef;
      if AScene.Indicators.TryGetDef(LIndicator.IndicatorType, LDef) then
      begin
        for var LParam in LDef.DefaultParams do
        begin
          LItem.O['params'].F[LParam.Key] := LIndicator.GetParam(LParam.Key, LParam.Value);
        end;
      end;
    end;
  end;

  // 영역의 높이: 이름은 영역의 번호
  if LIsAll or (AScene.PaneHeights.Count > 0) then
  begin
    var LHeights := AJson.O['heights'];
    for var LHeight in AScene.PaneHeights do
    begin
      LHeights.F[LHeight.Key.ToString] := LHeight.Value;
    end;
  end;

  if LIsAll or (AScene.PriceLines <> nil) then
  begin
    var LItems := AJson.A['priceLines'];
    for var LLine in AScene.PriceLines do
    begin
      var LItem := LItems.AddObject;
      LItem.F['price'] := LLine.Price;
      LItem.S['text'] := LLine.Text;
      if LLine.Color <> clNone then
      begin
        LItem.S['color'] := ColorToJsonText(LLine.Color);
      end;
    end;
  end;

  if LIsAll or (AScene.Marks <> nil) then
  begin
    var LItems := AJson.A['marks'];
    for var LMark in AScene.Marks do
    begin
      var LItem := LItems.AddObject;
      LItem.L['time'] := LMark.Time;
      LItem.S['kind'] := STOCK_MARK_KIND_NAMES[LMark.Kind];
      LItem.S['text'] := LMark.Text;
      if not IsNan(LMark.Price) then
      begin
        LItem.F['price'] := LMark.Price;
      end;
    end;
  end;

  if LIsAll or (AScene.Drawings.Count > 0) then
  begin
    AJson.A['drawings'] := AScene.Drawings.ToJson;
  end;

  if LIsAll or (AScene.Alerts.Count > 0) then
  begin
    var LItems := AJson.A['alerts'];
    for var LAlert in AScene.Alerts do
    begin
      var LItem := LItems.AddObject;
      if LAlert.IsPrice then
      begin
        LItem.F['price'] := LAlert.Value;
        LItem.B['triggered'] := LAlert.Triggered;
      end
      else
      begin
        LItem.S['indicator'] := LAlert.Indicator;
        LItem.S['output'] := LAlert.Output;
        LItem.S['other'] := LAlert.Other;
        LItem.F['value'] := LAlert.Value;
      end;

      LItem.S['op'] := STOCK_ALERT_OP_NAMES[LAlert.Op];
      LItem.S['text'] := LAlert.Text;
      LItem.B['active'] := LAlert.Active;
    end;
  end;

  if LIsAll or AScene.Session.IsOn then
  begin
    var LItem := AJson.O['session'];
    LItem.B['isOn'] := AScene.Session.IsOn;
    LItem.I['startMinute'] := AScene.Session.StartMinute;
    LItem.I['endMinute'] := AScene.Session.EndMinute;
    LItem.I['foldUntilMinute'] := AScene.Session.FoldUntilMinute;
  end;

  SaveParams(AScene.LevelParams, TStockLevelParams.Default, AJson, 'levelParams', LIsAll);
  SaveParams(AScene.TrendParams, TStockLevelParams.TrendDefault, AJson, 'trendParams', LIsAll);
end;

class procedure TStockSettings.SaveColors(const AColors: TStockColors; AJson: TJsonObject);
begin
  AJson.S['background'] := ColorToJsonText(AColors.Background);
  AJson.S['text'] := ColorToJsonText(AColors.TextColor);
  AJson.S['grid'] := ColorToJsonText(AColors.GridColor);
  AJson.S['up'] := ColorToJsonText(AColors.UpColor);
  AJson.S['down'] := ColorToJsonText(AColors.DownColor);
  AJson.S['crosshair'] := ColorToJsonText(AColors.CrosshairColor);
  AJson.S['volumeUp'] := ColorToJsonText(AColors.VolumeUpColor);
  AJson.S['volumeDown'] := ColorToJsonText(AColors.VolumeDownColor);
  AJson.S['extremeHigh'] := ColorToJsonText(AColors.ExtremeHighColor);
  AJson.S['extremeLow'] := ColorToJsonText(AColors.ExtremeLowColor);
  AJson.S['font'] := AColors.FontName;
end;

class procedure TStockSettings.SaveBarStyle(const AStyle: TStockBarStyle; AJson: TJsonObject);
begin
  AJson.B['fillUpBody'] := AStyle.FillUpBody;
  AJson.B['fillDownBody'] := AStyle.FillDownBody;
  AJson.F['borderWidth'] := AStyle.BorderWidth;
  AJson.F['wickWidth'] := AStyle.WickWidth;
end;
{$ENDREGION}

{$REGION '읽기'}
function IsNumberAt(AJson: TJsonObject; AIndex: Integer; const APath: string; var AProblems: TJsonProblems): Boolean;
begin
  Result := AJson.Items[AIndex].Typ in NUMBER_TYPES;
  if not Result then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.' + AJson.Names[AIndex], jpBadValue, 'not a number', 'a number');
  end;
end;

function IsBoolAt(AJson: TJsonObject; AIndex: Integer; const APath: string; var AProblems: TJsonProblems): Boolean;
begin
  Result := AJson.Items[AIndex].Typ = jdtBool;
  if not Result then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.' + AJson.Names[AIndex], jpBadValue, 'not true or false', 'true or false');
  end;
end;

{ 색 하나: 글이거나, 옛 파일의 정수 }
function TryColor(AValue: PJsonDataValue; out AColor: TColor): Boolean;
begin
  if AValue.Typ in [jdtInt, jdtLong] then
  begin
    AColor := TColor(AValue.IntValue);
    Exit(True);
  end;

  Result := (AValue.Typ = jdtString) and TryJsonTextToColor(AValue.Value, AColor);
end;

procedure ApplyParams(AJson: TJsonObject; const APath: string; var AParams: TStockLevelParams; var AProblems: TJsonProblems);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LAt := IndexText(LName, ['swingPercent', 'tolerancePercent', 'minTouches', 'maxCount', 'lookback', 'rangePercent']);
    if LAt < 0 then
    begin
      TStockSettings.AddProblem(AProblems, APath + '.' + LName, jpUnknownKey, 'unknown key', '');
      Continue;
    end;

    if not IsNumberAt(AJson, I, APath, AProblems) then
    begin
      Continue;
    end;

    case LAt of
      0:
        AParams.SwingPercent := AJson.F[LName];
      1:
        AParams.TolerancePercent := AJson.F[LName];
      2:
        AParams.MinTouches := AJson.I[LName];
      3:
        AParams.MaxCount := AJson.I[LName];
      4:
        AParams.Lookback := AJson.I[LName];
      5:
        AParams.RangePercent := AJson.F[LName];
    end;
  end;
end;

procedure ApplySession(AJson: TJsonObject; var ASession: TStockSession; var AProblems: TJsonProblems);
begin
  // 시간만 적혀 있으면 정해 둔 것으로 본다
  if TStockSettings.IndexOfKey(AJson, 'startMinute') >= 0 then
  begin
    ASession.IsOn := True;
  end;

  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LAt := IndexText(LName, ['isOn', 'startMinute', 'endMinute', 'foldUntilMinute']);
    if LAt < 0 then
    begin
      TStockSettings.AddProblem(AProblems, 'session.' + LName, jpUnknownKey, 'unknown key', '');
      Continue;
    end;

    if LAt = 0 then
    begin
      if IsBoolAt(AJson, I, 'session', AProblems) then
      begin
        ASession.IsOn := AJson.B[LName];
      end;

      Continue;
    end;

    if not IsNumberAt(AJson, I, 'session', AProblems) then
    begin
      Continue;
    end;

    var LMinute := EnsureRange(AJson.I[LName], 0, MinsPerDay);
    case LAt of
      1:
        ASession.StartMinute := LMinute;
      2:
        ASession.EndMinute := LMinute;
      3:
        ASession.FoldUntilMinute := LMinute;
    end;
  end;
end;

procedure ApplyIndicator(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
  var AProblems: TJsonProblems);
begin
  var LDef: TStockIndicatorDef;
  // 이 판에 없는 지표는 건너뛴다
  if not AScene.Indicators.TryGetDef(AJson.S['type'], LDef) then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.type', jpBadValue, $'unknown indicator "{AJson.S['type']}"', 'an indicator''s name');
    Exit;
  end;

  if AIsCheck then
  begin
    Exit;
  end;

  var LIndicator := AScene.Indicators.Add(AJson.S['type']);
  LIndicator.Visible := not AJson.Contains('visible') or AJson.B['visible'];
  if AJson.Contains('pane') then
  begin
    LIndicator.PanelIndex := Max(0, AJson.I['pane']);
  end;

  if not AJson.Contains('params') then
  begin
    Exit;
  end;

  for var LParam in LDef.DefaultParams do
  begin
    if AJson.O['params'].Contains(LParam.Key) then
    begin
      LIndicator.SetParam(LParam.Key, AJson.O['params'].F[LParam.Key]);
    end;
  end;
end;

procedure ApplyPriceLine(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
  var AProblems: TJsonProblems);
begin
  var LAt := AJson.IndexOf('price');
  if LAt < 0 then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.price', jpBadValue, 'no price', 'a number');
    Exit;
  end;

  if not IsNumberAt(AJson, LAt, APath, AProblems) then
  begin
    Exit;
  end;

  var LColor := clNone;
  if AJson.Contains('color') and not TryColor(AJson.Items[AJson.IndexOf('color')], LColor) then
  begin
    LColor := clNone;
    TStockSettings.AddProblem(AProblems, APath + '.color', jpBadValue, 'not a color', 'a color');
  end;

  if not AIsCheck then
  begin
    AScene.AddPriceLine(AJson.F['price'], AJson.S['text'], LColor);
  end;
end;

procedure ApplyMark(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
  var AProblems: TJsonProblems);
begin
  var LKind := smkNote;
  var LAt := IndexText(AJson.S['kind'], STOCK_MARK_KIND_NAMES);
  if LAt >= 0 then
  begin
    LKind := TStockMarkKind(LAt);
  end
  else if AJson.Contains('kind') then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.kind', jpBadValue, $'unknown kind "{AJson.S['kind']}"', 'one of buy, sell, note');
  end;

  if AJson.L['time'] <= 0 then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.time', jpBadValue, 'no time', 'yyyymmddhhnnss');
    Exit;
  end;

  if not AIsCheck then
  begin
    AScene.AddMark(AJson.L['time'], LKind, AJson.S['text'], if AJson.Contains('price') then AJson.F['price'] else NaN);
  end;
end;

procedure ApplyDrawing(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
  var AProblems: TJsonProblems);
begin
  var LDrawing := TStockDrawing.FromJson(AJson);
  if LDrawing = nil then
  begin
    TStockSettings.AddProblem(AProblems, APath, jpBadValue, $'not a drawing: kind "{AJson.S['kind']}"',
      'a known kind with enough points');
    Exit;
  end;

  if AIsCheck then
  begin
    LDrawing.Free;
  end
  else
  begin
    AScene.Drawings.AddLoaded(LDrawing);
  end;
end;

procedure ApplyAlert(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
  var AProblems: TJsonProblems);
begin
  var LOp := IndexText(AJson.S['op'], STOCK_ALERT_OP_NAMES);
  var LIsPrice := not AJson.Contains('indicator');
  if (LOp < 0) or LIsPrice and (LOp > Ord(saoBelow)) then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.op', jpBadValue, $'unknown condition "{AJson.S['op']}"',
      if LIsPrice then 'above or below' else 'one of above, below, crossUp, crossDown');
    Exit;
  end;

  var LKey := if LIsPrice then 'price' else 'value';
  var LAt := AJson.IndexOf(LKey);
  if LAt >= 0 then
  begin
    if not IsNumberAt(AJson, LAt, APath, AProblems) then
    begin
      Exit;
    end;
  end
  else if LIsPrice or (AJson.S['other'] = '') then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.' + LKey, jpBadValue, 'no ' + LKey, 'a number');
    Exit;
  end;

  if LIsPrice and not (AJson.F['price'] > 0) then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.price', jpBadValue, 'not above 0', 'a price');
    Exit;
  end;

  var LDef: TStockIndicatorDef;
  if not LIsPrice and not AScene.Indicators.TryGetDef(AJson.S['indicator'], LDef) then
  begin
    TStockSettings.AddProblem(AProblems, APath + '.indicator', jpBadValue, $'unknown indicator "{AJson.S['indicator']}"',
      'an indicator''s name');
    Exit;
  end;

  if AIsCheck then
  begin
    Exit;
  end;

  // 울린 표시까지 되살리므로 하나씩 채운다. 기준은 다 읽은 뒤에 잡는다
  var LAlert := TStockAlert.Create;
  LAlert.Op := TStockAlertOp(LOp);
  LAlert.Value := if LAt >= 0 then AJson.F[LKey] else 0;
  LAlert.Indicator := AJson.S['indicator'];
  LAlert.Output := AJson.S['output'];
  LAlert.Other := AJson.S['other'];
  LAlert.Text := AJson.S['text'];
  LAlert.Active := not AJson.Contains('active') or AJson.B['active'];
  LAlert.Triggered := AJson.B['triggered'];
  AScene.Alerts.Add(LAlert);
end;

type
  TApplyItem = procedure(AScene: TStockScene; AJson: TJsonObject; const APath: string; AIsCheck: Boolean;
    var AProblems: TJsonProblems);

{ 목록 하나: 항목마다 따로 읽어, 하나가 틀려도 나머지는 들어간다 }
procedure ApplyItems(AScene: TStockScene; AItems: TJsonArray; const AKey: string; AIsCheck: Boolean; AApply: TApplyItem;
  var AProblems: TJsonProblems);
begin
  for var I := 0 to AItems.Count - 1 do
  begin
    var LPath := $'{AKey}[{I}]';
    if AItems.Types[I] <> jdtObject then
    begin
      TStockSettings.AddProblem(AProblems, LPath, jpBadValue, 'not an object', 'an object');
      Continue;
    end;

    try
      AApply(AScene, AItems.O[I], LPath, AIsCheck, AProblems);
    except
      // 글이 있을 자리의 객체처럼 바꿔 읽지 못하는 값
      on E: Exception do
      begin
        TStockSettings.AddProblem(AProblems, LPath, jpBadValue, E.Message, '');
      end;
    end;
  end;
end;

procedure ApplyHeights(AScene: TStockScene; AJson: TJsonObject; AIsCheck: Boolean; var AProblems: TJsonProblems);
begin
  if not AIsCheck then
  begin
    AScene.PaneHeights.Clear;
  end;

  for var I := 0 to AJson.Count - 1 do
  begin
    var LPane: Integer;
    if not TryStrToInt(AJson.Names[I], LPane) then
    begin
      TStockSettings.AddProblem(AProblems, 'heights.' + AJson.Names[I], jpUnknownKey, 'not a pane''s number', '');
      Continue;
    end;

    if IsNumberAt(AJson, I, 'heights', AProblems) and not AIsCheck then
    begin
      AScene.PaneHeights.AddOrSetValue(LPane, AJson.F[AJson.Names[I]]);
    end;
  end;
end;

class procedure TStockSettings.Apply(AScene: TStockScene; AJson: TJsonObject; AOptions: TObjectJsonOptions;
  var AProblems: TJsonProblems; var AHandledKeys: TArray<string>);
const
  KEYS: array[0..8] of string = (
    'indicators', 'heights', 'priceLines', 'marks', 'drawings', 'session', 'levelParams', 'trendParams',
    'alerts');
  { 앞의 것 가운데 목록인 것 }
  LISTS = [0, 2, 3, 4, 8];
begin
  var LIsCheck := ojCheckOnly in AOptions;
  for var I := 0 to High(KEYS) do
  begin
    var LAt := IndexOfKey(AJson, KEYS[I]);
    if LAt < 0 then
    begin
      Continue;
    end;

    var LName := AJson.Names[LAt];
    AHandledKeys := AHandledKeys + [LName];
    var LWanted := if I in LISTS then jdtArray else jdtObject;
    if AJson.Types[LName] <> LWanted then
    begin
      AddProblem(AProblems, KEYS[I], jpBadValue, 'the wrong kind of value', if I in LISTS then 'an array' else 'an object');
      Continue;
    end;

    case I of
      0:
        begin
          if not LIsCheck then
          begin
            AScene.Indicators.Clear;
          end;

          ApplyItems(AScene, AJson.A[LName], KEYS[I], LIsCheck, ApplyIndicator, AProblems);
        end;
      1:
        ApplyHeights(AScene, AJson.O[LName], LIsCheck, AProblems);
      2:
        begin
          if not LIsCheck then
          begin
            AScene.ClearPriceLines;
          end;

          ApplyItems(AScene, AJson.A[LName], KEYS[I], LIsCheck, ApplyPriceLine, AProblems);
        end;
      3:
        begin
          if not LIsCheck then
          begin
            AScene.ClearMarks;
          end;

          ApplyItems(AScene, AJson.A[LName], KEYS[I], LIsCheck, ApplyMark, AProblems);
        end;
      4:
        begin
          if not LIsCheck then
          begin
            AScene.ClearDrawings;
          end;

          ApplyItems(AScene, AJson.A[LName], KEYS[I], LIsCheck, ApplyDrawing, AProblems);
        end;
      5:
        begin
          var LSession := AScene.Session;
          ApplySession(AJson.O[LName], LSession, AProblems);
          if not LIsCheck then
          begin
            AScene.Session := LSession;
          end;
        end;
      6:
        begin
          var LParams := AScene.LevelParams;
          ApplyParams(AJson.O[LName], KEYS[I], LParams, AProblems);
          if not LIsCheck then
          begin
            AScene.LevelParams := LParams;
          end;
        end;
      7:
        begin
          var LParams := AScene.TrendParams;
          ApplyParams(AJson.O[LName], KEYS[I], LParams, AProblems);
          if not LIsCheck then
          begin
            AScene.TrendParams := LParams;
          end;
        end;
      8:
        begin
          if not LIsCheck then
          begin
            AScene.Alerts.Clear;
          end;

          ApplyItems(AScene, AJson.A[LName], KEYS[I], LIsCheck, ApplyAlert, AProblems);
        end;
    end;
  end;

  if not LIsCheck then
  begin
    AScene.Changed;
    AScene.ResetAlerts;
  end;
end;

class procedure TStockSettings.ApplyColors(AJson: TJsonObject; const APath: string; var AColors: TStockColors;
  var AProblems: TJsonProblems);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LAt := IndexText(LName, ['font', 'background', 'text', 'grid', 'up', 'down', 'crosshair', 'volumeUp', 'volumeDown',
      'extremeHigh', 'extremeLow']);
    if LAt < 0 then
    begin
      AddProblem(AProblems, APath + '.' + LName, jpUnknownKey, 'unknown key', '');
      Continue;
    end;

    if LAt = 0 then
    begin
      if AJson.Types[LName] = jdtString then
      begin
        AColors.FontName := AJson.S[LName];
      end
      else
      begin
        AddProblem(AProblems, APath + '.' + LName, jpBadValue, 'not a string', 'a font''s name');
      end;

      Continue;
    end;

    var LColor: TColor;
    if not TryColor(AJson.Items[I], LColor) then
    begin
      AddProblem(AProblems, APath + '.' + LName, jpBadValue, 'not a color', 'a color');
      Continue;
    end;

    case LAt of
      1:
        AColors.Background := LColor;
      2:
        AColors.TextColor := LColor;
      3:
        AColors.GridColor := LColor;
      4:
        AColors.UpColor := LColor;
      5:
        AColors.DownColor := LColor;
      6:
        AColors.CrosshairColor := LColor;
      7:
        AColors.VolumeUpColor := LColor;
      8:
        AColors.VolumeDownColor := LColor;
      9:
        AColors.ExtremeHighColor := LColor;
      10:
        AColors.ExtremeLowColor := LColor;
    end;
  end;
end;

class procedure TStockSettings.ApplyBarStyle(AJson: TJsonObject; const APath: string; var AStyle: TStockBarStyle;
  var AProblems: TJsonProblems);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var LAt := IndexText(LName, ['fillUpBody', 'fillDownBody', 'borderWidth', 'wickWidth']);
    if LAt < 0 then
    begin
      AddProblem(AProblems, APath + '.' + LName, jpUnknownKey, 'unknown key', '');
      Continue;
    end;

    var LIsRight := if LAt < 2 then IsBoolAt(AJson, I, APath, AProblems) else IsNumberAt(AJson, I, APath, AProblems);
    if not LIsRight then
    begin
      Continue;
    end;

    case LAt of
      0:
        AStyle.FillUpBody := AJson.B[LName];
      1:
        AStyle.FillDownBody := AJson.B[LName];
      2:
        AStyle.BorderWidth := EnsureRange(AJson.F[LName], 0, 20);
      3:
        AStyle.WickWidth := EnsureRange(AJson.F[LName], 0, 20);
    end;
  end;
end;
{$ENDREGION}

end.
