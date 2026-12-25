/// <summary>주식 차트의 다시 보기 — 지난 봉을 그때부터 하나씩 다시 보인다.</summary>
unit Stock.Replay;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Timers,
  Stock.Scene;
{$ENDREGION}

type
  /// <summary>꺼짐, 멈춤, 재생 중, 마지막 봉까지 보임.</summary>
  TStockReplayState = (srsOff, srsPaused, srsPlaying, srsFinished);

  /// <summary>다시 보기. TStockChart.Replay 로 얻는다. 봉은 그대로 두고 차트가 앞의 몇 봉까지만 보게 한다.</summary>
  /// <remarks>지표와 자동으로 찾는 선도 보인 봉만으로 셈하므로 그때 보였을 모습 그대로다. 그 뒤의 표시와 그린 것, 봉 강조, 견주는
  ///   종목의 값도 나오지 않는다. 다시 보는 동안 들어온 체결은 봉에 쌓이고 끝내면 보인다.
  ///   <para>주의: 그동안 알림은 울리지 않는다. Bars.SetData 로 봉을 통째로 바꾸면 끝난다.</para></remarks>
  TStockReplay = class
  private
    FScene: TStockScene;
    FTimer: TTimer;
    FNotify: TNotifyEvent;
    procedure TimerTick(ASender: TObject);
    function GetState: TStockReplayState;
    function GetShown: Integer;
    function GetTotal: Integer;
    function GetIntervalMs: Integer;
    procedure SetIntervalMs(AValue: Integer);
  public
    /// <param name="ANotify">보이는 봉이나 상태가 바뀐 뒤에 불린다.</param>
    constructor Create(AScene: TStockScene; ANotify: TNotifyEvent);
    destructor Destroy; override;

    /// <summary>처음 ABars 개만 보이고 멈춘 채 시작한다. 0 이면 50개(봉이 그보다 많지 않으면 하나).</summary>
    /// <returns>봉이 둘보다 적으면 시작하지 않고 False.</returns>
    function Start(ABars: Integer = 0): Boolean;
    /// <summary>그 시각의 봉까지 보이고 시작한다.</summary>
    function StartAt(ATime: TDateTime): Boolean;
    /// <summary>IntervalMs 마다 한 봉씩 더 보인다. 시작하지 않았으면 시작한다. 마지막 봉까지 보였으면 아무 일도 없다.</summary>
    procedure Play;
    procedure Pause;
    /// <summary>ABars 개 더 보인다. 음수이면 되돌아간다. 재생 중이면 이어서 재생한다.</summary>
    procedure Step(ABars: Integer = 1);
    /// <summary>처음 ABars 개만 보이게 옮긴다. 재생 중이면 멈춘다.</summary>
    procedure MoveTo(ABars: Integer);
    /// <summary>끝내고 모든 봉을 보인다.</summary>
    procedure Stop;

    property State: TStockReplayState read GetState;
    /// <summary>지금 보이는 봉의 수(넣은 봉으로 센다). 다시 보는 중이 아니면 0.</summary>
    property Shown: Integer read GetShown;
    property Total: Integer read GetTotal;
    /// <summary>재생할 때 한 봉의 시간(ms). 기본 500, 10 이상.</summary>
    property IntervalMs: Integer read GetIntervalMs write SetIntervalMs;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Stock.Types;
{$ENDREGION}

const
  START_BARS = 50;

{$REGION 'TStockReplay'}
constructor TStockReplay.Create(AScene: TStockScene; ANotify: TNotifyEvent);
begin
  inherited Create;
  FScene := AScene;
  FNotify := ANotify;
  FTimer := TTimer.Create(nil);
  FTimer.Enabled := False;
  FTimer.Interval := 500;
  FTimer.OnTimer := TimerTick;
end;

destructor TStockReplay.Destroy;
begin
  FTimer.Free;
  inherited;
end;

function TStockReplay.GetState: TStockReplayState;
begin
  if FScene.ReplayCount = 0 then
  begin
    Result := srsOff;
  end
  else if FScene.ReplayCount >= FScene.Bars.Count then
  begin
    Result := srsFinished;
  end
  else
  begin
    Result := if FTimer.Enabled then srsPlaying else srsPaused;
  end;
end;

function TStockReplay.GetShown: Integer;
begin
  Result := FScene.ReplayCount;
end;

function TStockReplay.GetTotal: Integer;
begin
  Result := FScene.Bars.Count;
end;

function TStockReplay.GetIntervalMs: Integer;
begin
  Result := FTimer.Interval;
end;

procedure TStockReplay.SetIntervalMs(AValue: Integer);
begin
  FTimer.Interval := Max(10, AValue);
end;

function TStockReplay.Start(ABars: Integer): Boolean;
begin
  Result := FScene.Bars.Count >= 2;
  if Result then
  begin
    MoveTo(if ABars > 0 then ABars else if FScene.Bars.Count > START_BARS then START_BARS else 1);
  end;
end;

function TStockReplay.StartAt(ATime: TDateTime): Boolean;
begin
  Result := Start(Max(1, FScene.Bars.IndexOfTimeGE(StockTime(ATime) + 1)));
end;

procedure TStockReplay.Play;
begin
  if (State = srsOff) and not Start then
  begin
    Exit;
  end;

  if State = srsPaused then
  begin
    FTimer.Enabled := True;
    FNotify(Self);
  end;
end;

procedure TStockReplay.Pause;
begin
  if State = srsPlaying then
  begin
    FTimer.Enabled := False;
    FNotify(Self);
  end;
end;

procedure TStockReplay.Step(ABars: Integer);
begin
  if (State = srsOff) or (ABars = 0) then
  begin
    Exit;
  end;

  FScene.SetReplay(EnsureRange(FScene.ReplayCount + ABars, 1, FScene.Bars.Count), ABars < 0);
  if State = srsFinished then
  begin
    FTimer.Enabled := False;
  end;

  FNotify(Self);
end;

procedure TStockReplay.MoveTo(ABars: Integer);
begin
  if FScene.Bars.Count < 2 then
  begin
    Exit;
  end;

  FTimer.Enabled := False;
  FScene.SetReplay(EnsureRange(ABars, 1, FScene.Bars.Count), True);
  FNotify(Self);
end;

procedure TStockReplay.Stop;
begin
  if State = srsOff then
  begin
    Exit;
  end;

  FTimer.Enabled := False;
  FScene.SetReplay(0, True);
  FNotify(Self);
end;

procedure TStockReplay.TimerTick(ASender: TObject);
begin
  Step;
end;
{$ENDREGION}

end.
