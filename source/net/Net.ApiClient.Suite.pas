/// <summary>
///   lumi-api run suite: the result of sending one request including value extraction and checks, and running the
///   requests of a folder in order.
/// </summary>
/// <remarks>
///   <para>Everything runs on copies: after creation the collection may be modified or freed.</para>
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
  /// <summary>The result of one request.</summary>
  TApiOutcome = class
  public
    /// <summary>A copy of the sent request.</summary>
    Item: TApiItem;
    /// <summary>The name starting from the folder.</summary>
    Path: string;
    Response: TApiResponse;
    Checks: TApiCheckResults;
    Captures: TApiCaptureResults;
    destructor Destroy; override;
    /// <summary>Whether an answer was received, all checks passed and all values to extract existed. With no checks the
/// status must be below 400.</summary>
    function Passed: Boolean;
    /// <summary>Number of failures.</summary>
    function FailureCount: Integer;
  end;

  /// <summary>One request has finished. Called on the running thread.</summary>
  TApiStepEvent = reference to procedure(const AOutcome: TApiOutcome);

  /// <summary>Sends the requests of a folder or collection in order.</summary>
  TApiSuite = class
  strict private
    FItems: TObjectList<TApiItem>;
    FPaths: TArray<string>;
  public
    /// <param name="AItem">A folder (the whole collection if top level) or a request.</param>
    constructor Create(const AItem: TApiItem; const ACollection: TApiCollection);
    destructor Destroy; override;
    function Count: Integer;
    /// <summary>Blocking. <c>AOnStep</c> receives and frees the results. If cancelled, the remaining ones are not sent.</summary>
    procedure Run(const ARunner: TApiRunner; const AContext: TApiContext; ACancel: TApiCancel;
      AStopOnFailure: Boolean; const AOnStep: TApiStepEvent);
  end;

/// <summary>Sends one copy, extracts values and checks. The result takes ownership of <c>AItem</c>.</summary>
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
