/// <summary>주식 차트의 알림 — 값이 어느 가격에 닿거나 지표가 조건에 맞으면 한 번 알린다. 판정은 TStockScene.CheckAlerts.</summary>
unit Stock.Alerts;

interface

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>알림의 조건. 가격 알림에는 앞의 둘만 쓴다. 교차는 앞 봉과 이 봉 사이에 넘은 것이다.</summary>
  TStockAlertOp = (saoAbove, saoBelow, saoCrossUp, saoCrossDown);

const
  STOCK_ALERT_OP_NAMES: array[TStockAlertOp] of string = ('above', 'below', 'crossUp', 'crossDown');

type
  /// <summary>알림 하나. Indicator 가 비어 있으면 가격 알림이다.</summary>
  TStockAlert = class
  public
    /// <summary>지표의 이름(RSI 따위). 차트에 있는 그 이름의 첫 지표를 본다. 비면 가격.</summary>
    Indicator: string;
    /// <summary>지표의 어느 값인지(MACD 의 Signal 따위). 비면 첫째 것.</summary>
    Output: string;
    /// <summary>교차에서 견줄 같은 지표의 다른 값. 비면 Value 에 견준다.</summary>
    Other: string;
    Op: TStockAlertOp;
    /// <summary>가격, 또는 지표의 값이 견줄 수.</summary>
    Value: Double;
    /// <summary>알릴 때 함께 넘길 글.</summary>
    Text: string;
    /// <summary>끄면 판정하지 않는다.</summary>
    Active: Boolean;
    /// <summary>울린 가격 알림. Rearm 하기 전까지 다시 울리지 않는다.</summary>
    Triggered: Boolean;
    /// <summary>건 때의 마지막 봉(yyyymmddhhnnss). 이보다 뒤에 시작한 봉만 고가와 저가로도 본다.</summary>
    ArmedBar: Int64;
    /// <summary>지표 알림이 마지막으로 맞은 봉. 같은 봉에서 두 번 울리지 않는다.</summary>
    LastBar: Int64;
    /// <summary>지표 알림이 지금의 봉으로 기준을 잡았는지. 이미 맞아 있던 봉에서는 울리지 않게 한다.</summary>
    IsBased: Boolean;
    constructor Create;
    function IsPrice: Boolean;
    /// <summary>지표의 값 AValues 가 봉 AIndex 에서 조건에 맞는지. 값이 없거나(NaN) 교차에서 앞 봉이 없으면 False.</summary>
    /// <param name="AOthers">견줄 다른 값. nil 이면 Value.</param>
    function Meets(const AValues, AOthers: TArray<Double>; AIndex: Integer): Boolean;
  end;

  TStockAlerts = class(TObjectList<TStockAlert>);

  /// <summary>울린 것 하나.</summary>
  TStockAlertHit = record
    Alert: TStockAlert;
    /// <summary>사람이 읽는 글: 조건, 그리고 알림의 Text.</summary>
    Text: string;
    /// <summary>울린 봉의 시각(yyyymmddhhnnss).</summary>
    Time: Int64;
    /// <summary>그때의 가격. 지표 알림이면 마지막 종가.</summary>
    Price: Double;
  end;

implementation

{$REGION 'TStockAlert'}
constructor TStockAlert.Create;
begin
  inherited Create;
  Active := True;
end;

function TStockAlert.IsPrice: Boolean;
begin
  Result := Indicator = '';
end;

function TStockAlert.Meets(const AValues, AOthers: TArray<Double>; AIndex: Integer): Boolean;
begin
  Result := False;
  if (AIndex < 0) or (AIndex > High(AValues)) or IsNan(AValues[AIndex]) then
  begin
    Exit;
  end;

  case Op of
    saoAbove:
      Exit(AValues[AIndex] >= Value);
    saoBelow:
      Exit(AValues[AIndex] <= Value);
  end;

  if (AIndex = 0) or ((AOthers <> nil) and (AIndex > High(AOthers))) then
  begin
    Exit;
  end;

  var LBefore := AValues[AIndex - 1];
  var LNow := AValues[AIndex];
  var LOtherBefore := if AOthers <> nil then AOthers[AIndex - 1] else Value;
  var LOtherNow := if AOthers <> nil then AOthers[AIndex] else Value;
  if IsNan(LBefore) or IsNan(LOtherBefore) or IsNan(LOtherNow) then
  begin
    Exit;
  end;

  Result := if Op = saoCrossUp then (LBefore <= LOtherBefore) and (LNow > LOtherNow)
    else (LBefore >= LOtherBefore) and (LNow < LOtherNow);
end;
{$ENDREGION}

end.
