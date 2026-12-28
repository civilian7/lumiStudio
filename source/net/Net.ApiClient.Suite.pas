/// <summary>
///   lumi-api 실행 묶음 — 요청 하나를 보내고 값 추출과 검사까지 한 결과, 그리고 폴더의 요청을 차례로.
/// </summary>
/// <remarks>
///   <para>모두 사본으로 돈다: 만든 뒤에는 컬렉션을 고치거나 지워도 된다.</para>
/// </remarks>
unit Net.ApiClient.Suite;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner,
  Net.ApiClient.Checks;

type
  /// <summary>요청 하나의 결과.</summary>
  TApiOutcome = class
  public
    /// <summary>보낸 요청의 사본.</summary>
    Item: TApiItem;
    /// <summary>폴더부터의 이름.</summary>
    Path: string;
    Response: TApiResponse;
    Checks: TApiCheckResults;
    Captures: TApiCaptureResults;
    destructor Destroy; override;
    /// <summary>답을 받았고, 검사가 모두 맞았고, 꺼낼 값이 모두 있었는가. 검사가 없으면 상태가 400 미만이어야 한다.</summary>
    function Passed: Boolean;
    /// <summary>틀린 것의 수.</summary>
    function FailureCount: Integer;
  end;

  /// <summary>요청 하나가 끝났다. 돌고 있는 스레드에서 불린다.</summary>
  TApiStepEvent = reference to procedure(const AOutcome: TApiOutcome);

  /// <summary>폴더나 컬렉션의 요청들을 차례로 보낸다.</summary>
  TApiSuite = class
  strict private
    FItems: TObjectList<TApiItem>;
    FPaths: TArray<string>;
  public
    /// <param name="AItem">폴더(최상위면 컬렉션 전체)나 요청.</param>
    constructor Create(const AItem: TApiItem; const ACollection: TApiCollection);
    destructor Destroy; override;
    function Count: Integer;
    /// <summary>블로킹. 결과는 <c>AOnStep</c> 이 받아 해제한다. 끊으면 남은 것은 보내지 않는다.</summary>
    procedure Run(const ARunner: TApiRunner; const AContext: TApiContext; ACancel: TApiCancel;
      AStopOnFailure: Boolean; const AOnStep: TApiStepEvent);
  end;

/// <summary>사본 하나를 보내고 값을 꺼내고 검사한다. <c>AItem</c> 은 결과가 넘겨받는다.</summary>
function ApiExecute(const ARunner: TApiRunner; const AItem: TApiItem; const AContext: TApiContext;
  ACancel: TApiCancel = nil): TApiOutcome;

implementation

function ApiExecute(const ARunner: TApiRunner; const AItem: TApiItem; const AContext: TApiContext;
  ACancel: TApiCancel): TApiOutcome;
begin
  Result := TApiOutcome.Create;
  Result.Item := AItem;
  Result.Path := AItem.Name;
  try
    Result.Response := ARunner.Send(AItem, AContext, ACancel);
    { the values first: a check can compare with one }
    Result.Captures := ApiCaptureValues(Result.Response, AItem.Captures, AContext);
    Result.Checks := ApiCheckResponse(Result.Response, AItem.Checks, AContext);
  except
    Result.Free;
    raise;
  end;
end;

destructor TApiOutcome.Destroy;
begin
  Response.Free;
  Item.Free;
  inherited;
end;

function TApiOutcome.FailureCount: Integer;
begin
  Result := 0;
  for var LCheck in Checks do
  begin
    if not LCheck.Passed then
    begin
      Inc(Result);
    end;
  end;

  for var LCapture in Captures do
  begin
    if not LCapture.Found then
    begin
      Inc(Result);
    end;
  end;
end;

function TApiOutcome.Passed: Boolean;
begin
  Result := (Response.Error = '') and (FailureCount = 0) and ((Length(Checks) > 0) or (Response.StatusCode < 400));
end;

constructor TApiSuite.Create(const AItem: TApiItem; const ACollection: TApiCollection);
begin
  inherited Create;
  FItems := TObjectList<TApiItem>.Create(True);
  for var LRequest in AItem.Requests do
  begin
    FItems.Add(ApiSnapshot(LRequest, ACollection));
    FPaths := FPaths + [LRequest.Path];
  end;
end;

destructor TApiSuite.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TApiSuite.Count: Integer;
begin
  Result := Length(FPaths);
end;

procedure TApiSuite.Run(const ARunner: TApiRunner; const AContext: TApiContext; ACancel: TApiCancel;
  AStopOnFailure: Boolean; const AOnStep: TApiStepEvent);
begin
  for var I := 0 to High(FPaths) do
  begin
    if Assigned(ACancel) and ACancel.IsCancelled then
    begin
      Exit;
    end;

    var LOutcome := ApiExecute(ARunner, FItems.Extract(FItems[0]), AContext, ACancel);
    LOutcome.Path := FPaths[I];
    { asked before it is given away }
    var LPassed := LOutcome.Passed;
    AOnStep(LOutcome);
    if AStopOnFailure and not LPassed then
    begin
      Exit;
    end;
  end;
end;

end.
