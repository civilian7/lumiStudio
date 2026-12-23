unit Server.Counts;

{ What the server counts of its requests: for each route and for all of them. In memory only, from zero at each start;
  to keep numbers over time is another program's work. }

interface

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.Json;
{$ENDREGION}

type
  TRequestCounts = class
  strict private type
    PSecond = ^TSecond;
    TSecond = record
      { the tick, in seconds, the numbers are of }
      Moment: Int64;
      Requests, Failures: Integer;
      Microseconds: Int64;
    end;
  strict private
    FGuard: TCriticalSection;
    FClientErrors, FFailures, FRequests: Int64;
    FLongest, FMicroseconds: Int64;
    { of the last minute, each second at its place }
    FSeconds: array[0..59] of TSecond;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(AStatus: Integer; AMicroseconds: Int64);
    { requests, clientErrors (4xx), failures (5xx), averageMs, longestMs and the same of the last minute }
    procedure WriteTo(AJson: TJsonObject);
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

function CurrentSecond: Int64;
begin
  Result := Int64(GetTickCount64 div 1000);
end;

{ milliseconds with two places }
function AverageMs(AMicroseconds, ARequests: Int64): Double;
begin
  Result := if ARequests = 0 then 0.0 else Round(AMicroseconds / ARequests / 10) / 100;
end;

constructor TRequestCounts.Create;
begin
  inherited Create;
  FGuard := TCriticalSection.Create;
end;

destructor TRequestCounts.Destroy;
begin
  FGuard.Free;
  inherited Destroy;
end;

procedure TRequestCounts.Add(AStatus: Integer; AMicroseconds: Int64);
begin
  var Moment := CurrentSecond;
  FGuard.Enter;
  try
    Inc(FRequests);
    Inc(FMicroseconds, AMicroseconds);
    if AMicroseconds > FLongest then
      FLongest := AMicroseconds;
    if AStatus >= 500 then
      Inc(FFailures)
    else if AStatus >= 400 then
      Inc(FClientErrors);

    var Second: PSecond := @FSeconds[Moment mod 60];
    if Second^.Moment <> Moment then
    begin
      Second^ := Default(TSecond);
      Second^.Moment := Moment;
    end;
    Inc(Second^.Requests);
    Inc(Second^.Microseconds, AMicroseconds);
    if AStatus >= 500 then
      Inc(Second^.Failures);
  finally
    FGuard.Leave;
  end;
end;

procedure TRequestCounts.WriteTo(AJson: TJsonObject);
begin
  var Moment := CurrentSecond;
  FGuard.Enter;
  try
    AJson.L['requests'] := FRequests;
    AJson.L['clientErrors'] := FClientErrors;
    AJson.L['failures'] := FFailures;
    AJson.F['averageMs'] := AverageMs(FMicroseconds, FRequests);
    AJson.F['longestMs'] := AverageMs(FLongest, 1);

    var Requests, Failures: Integer;
    var Microseconds: Int64 := 0;
    Requests := 0;
    Failures := 0;
    for var I := 0 to High(FSeconds) do
      if FSeconds[I].Moment > Moment - 60 then
      begin
        Inc(Requests, FSeconds[I].Requests);
        Inc(Failures, FSeconds[I].Failures);
        Inc(Microseconds, FSeconds[I].Microseconds);
      end;
    var Minute := AJson.O['lastMinute'];
    Minute.I['requests'] := Requests;
    Minute.I['failures'] := Failures;
    Minute.F['averageMs'] := AverageMs(Microseconds, Requests);
  finally
    FGuard.Leave;
  end;
end;

end.
