/// <summary>
///   A data set over a REST backend: it is opened by calling an endpoint (a method and a path), and its changes go back
///   by the endpoints of insert, update and delete, a row at a time. It is a TJsonDataSet, so the fields, sort and
///   filter are that one's.
///   Service mode (Mode rmService) keeps the call shape of the platform service contract: every call is a POST of
///   {serviceId, params} to the connection's ServiceCallPath, a save sent as one call or by kind.
/// </summary>
/// <remarks>
///   A login that was cancelled is no error: Open gives an empty data set, ApplyUpdates goes out quietly with the
///   changes kept. A failure of the backend goes to OnRestError first; handled, Open opens empty and ApplyUpdates goes
///   out with nothing cleared; not handled, the exception goes on.
/// </remarks>
unit Data.Rest.DataSet;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  System.Json,
  System.Async,
  Data.JsonDataSet,
  Data.Rest.Connection,
  Data.Rest.Schema;
{$ENDREGION}

type
  TRestMethod = (rhGet, rhPost, rhPut, rhPatch, rhDelete);

  /// <summary>
  ///   How a long answer is read page by page: not paged, a size and an offset in the query (rpOffset), a page number
  ///   (rpPage), or the next call named in the answer itself (rpNextLink: a URL or a path, or a cursor token).
  /// </summary>
  TRestPaging = (rpNone, rpOffset, rpPage, rpNextLink);

  TRestOpenDoneEvent = procedure(ASender: TObject; const AError: string) of object;

  /// <summary>What a fetch gave (internal: the data set hands it from a thread to the main one).</summary>
  IRestFetchResult = interface
    ['{2F6C1A84-9B35-4E7D-8A10-C3D5E7F90B42}']
    function Failed: Boolean;
    function Code: string;
    function ServerMessage: string;
    function ErrorMessage: string;
    function TakeRows: TJsonArray;
    function TakeSingle: TJsonBaseObject;
  end;

  /// <summary>Whether an open still wants its answer (internal).</summary>
  IRestOpenGuard = interface
    ['{5D8E3B17-4A62-4C90-B1F3-7E2A9C6D0845}']
    function Alive: Boolean;
    function Token: ICancellationToken;
    procedure Cancel;
  end;

  /// <summary>Everything a fetch needs, copied when it starts (internal).</summary>
  TRestFetchPlan = class
  public
    Connection: TRestConnection;
    IsService: Boolean;
    ServiceId: string;
    ServiceRequest: TJsonObject;
    Method: TRestMethod;
    PathTemplate: string;
    Values: TJsonObject;
    Paging: TRestPaging;
    PageSize: Integer;
    PageParam: string;
    SizeParam: string;
    NextLinkPath: string;
    MaxPages: Integer;
    RootPath: string;
    destructor Destroy; override;
  end;


  /// <summary>Resource mode: a call by method and path. Service mode: the service contract's calls.</summary>
  TRestMode = (rmResource, rmService);

  /// <summary>One call of the backend: a method and a path ('/customers/{id}', {name} filled from the data).</summary>
  TRestEndpoint = class(TPersistent)
  strict private
    FDefaultMethod: TRestMethod;
    FMethod: TRestMethod;
    FPath: string;
    function IsMethodStored: Boolean;
  public
    constructor Create(ADefaultMethod: TRestMethod);
    procedure Assign(ASource: TPersistent); override;
    function IsEmpty: Boolean;
    /// <summary>GET, POST ... as it is sent.</summary>
    function MethodName: string;
  published
    property Method: TRestMethod read FMethod write FMethod stored IsMethodStored;
    property Path: string read FPath write FPath;
  end;

  /// <summary>Opens one path of a REST backend as a dataset. Inserts, edits and deletes are sent row by row to their paths.</summary>
  [ComponentPlatforms(pfidWindows)]
  TRestDataSet = class(TJsonDataSet, IPendingUpdates)
  strict private
    FConnection: TRestConnection;
    FDeleteEndpoint: TRestEndpoint;
    FInsertEndpoint: TRestEndpoint;
    FInsertItemIdx: TList<Int64>;      // the ItemIdx of the rows an ApplyUpdates sent as inserted, in that order
    FMode: TRestMode;
    FParams: TParams;
    FPendingPostState: TDataSetState;  // Insert or Edit, carried from DoBeforePost to DoAfterPost
    FSaveServiceId: string;
    FSelectEndpoint: TRestEndpoint;
    FServiceId: string;
    FUpdateEndpoint: TRestEndpoint;
    FUpdateItemIdx: TList<Int64>;
    FMaxPages: Integer;
    FOnOpenDone: TRestOpenDoneEvent;
    FOpenGuard: IRestOpenGuard;
    FOpening: Boolean;
    FPrefetched: Boolean;
    FNextLinkPath: string;
    FPageParam: string;
    FPageSize: Integer;
    FPaging: TRestPaging;
    FSizeParam: string;
    FOnRestError: TRestErrorEvent;
    function ActiveConnection: TRestConnection;
    procedure ApplyJsonObjectToRow(ASrc: TJsonObject);
    procedure ApplyReturned(AResp: TJsonObject);
    procedure ApplyReturnedGroup(AList: TJsonArray; AItemIdx: TList<Int64>);
    function BuildServiceRequest: TJsonObject;
    function EndpointOf(AKind: TSaveKind): TRestEndpoint;
    function GotoItemIdx(AItemIdx: Int64): Boolean;
    function IsParamsStored: Boolean;
    function ItemIdxFromBookmark(const ABookmark: TBookmark): Int64;
    function ParamsAsJson: TJsonObject;
    procedure AttachFetched(AResult: IRestFetchResult);
    procedure FailOpen(const AMessage: string);
    procedure FinishOpen(const AResult: IRestFetchResult);
    function MakePlan: TRestFetchPlan;
    procedure SaveResource(AConnection: TRestConnection);
    procedure SaveService(AConnection: TRestConnection);
    function HandleError(E: ERestError): Boolean;
    procedure SetDeleteEndpoint(AValue: TRestEndpoint);
    procedure SetInsertEndpoint(AValue: TRestEndpoint);
    procedure SetParams(AValue: TParams);
    procedure SetSelectEndpoint(AValue: TRestEndpoint);
    procedure SetUpdateEndpoint(AValue: TRestEndpoint);
    procedure ShiftItemIdxAfterDelete(AList: TList<Int64>; ADeletedIdx: Int64);
  protected
    procedure DoAfterPost; override;
    procedure DoBeforePost; override;
    procedure InternalDelete; override;
    procedure InternalOpen; override;
    { What the contract calls not nullable and nobody touched does not go to the server: the server numbers it or
      puts its default in. A field the application made Required itself is not left to it. }
    function LeavesToServer(AField: TField): Boolean; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject; override;
    function SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function HasPerKindSave: Boolean; override;

    /// <summary>
    ///   The changes sent: resource mode by the Insert, Update and Delete endpoints, a row each (deletes first, then
    ///   updates, then inserts); service mode as SaveServiceId, or by kind. What the backend answers for a row (a new id)
    ///   goes into the row. Only what went is cleared from the changes. A row being edited is posted first.
    /// </summary>
    /// <exception cref="ERestError">
    ///   No connection, no endpoint or service to send a kind to, no key for an update or a delete, or a call failed and
    ///   OnRestError did not handle it. The changes are kept.
    /// </exception>
    procedure ApplyUpdates;
    { IPendingUpdates: the changes for an action, whatever the data set's class }
    function CanSaveUpdates: Boolean;
    function HasUpdates: Boolean;
    procedure SaveUpdates;
    procedure DropUpdates;

    /// <summary>
    ///   Open without waiting: the call runs on a thread of its own (async/await, System.Async) and the data set opens
    ///   when the answer is here, on the main thread; OnOpenDone then tells how it went. The login window, if one is
    ///   needed, is asked first and here. An open that is running is cancelled by this call. A message pump must run (a
    ///   console program: CheckSynchronize).
    /// </summary>
    procedure OpenAsync;
    /// <summary>
    ///   An open under way is no longer wanted: its answer is dropped. The call in flight ends by its time limit
    ///   (TimeoutMs), not at once; its pages stop at the next page.
    /// </summary>
    procedure CancelOpen;
    /// <summary>An OpenAsync is under way.</summary>
    property Opening: Boolean read FOpening;

    /// <summary>
    ///   What a service contract says (Data.Rest.Schema) set on the data set: fields, key, parameters, the root path, the
    ///   save services. The data set must be closed.
    /// </summary>
    procedure ApplySchema(const ASchema: TRestServiceSchema);
    /// <summary>
    ///   The contract of AServiceId (empty: ServiceId) asked of the connection and applied. False when the login was
    ///   cancelled or the answer is no contract.
    /// </summary>
    function LoadSchema(const AServiceId: string = ''): Boolean;
  published
    property Connection: TRestConnection read FConnection write FConnection;
    /// <summary>Resource mode: where a row is deleted (DELETE, a key in its path).</summary>
    property DeleteEndpoint: TRestEndpoint read FDeleteEndpoint write SetDeleteEndpoint;
    property InsertEndpoint: TRestEndpoint read FInsertEndpoint write SetInsertEndpoint;
    property Mode: TRestMode read FMode write FMode default rmResource;
    /// <summary>Resource mode: pages after the first are read until the last (MaxPages is the stop).</summary>
    property Paging: TRestPaging read FPaging write FPaging default rpNone;
    /// <summary>The rows asked per page (rpOffset, rpPage; with rpNextLink, sent when SizeParam is set).</summary>
    property PageSize: Integer read FPageSize write FPageSize default 100;
    /// <summary>The query name of the offset or page number (offset, page).</summary>
    property PageParam: string read FPageParam write FPageParam;
    /// <summary>The query name of the page size (limit).</summary>
    property SizeParam: string read FSizeParam write FSizeParam;
    /// <summary>rpNextLink: where the next call is in the answer (a dotted path: next, links.next).</summary>
    property NextLinkPath: string read FNextLinkPath write FNextLinkPath;
    /// <summary>The most pages read: a backend that never ends does not fill the memory.</summary>
    property MaxPages: Integer read FMaxPages write FMaxPages default 100;
    /// <summary>
    ///   What a call takes. Resource mode: a {name} in a path takes the one of that name; what is left goes in the
    ///   query for GET and DELETE, in the JSON body for the others. Service mode: {"params": {...}}. Without a value, a
    ///   parameter is not sent.
    /// </summary>
    property Params: TParams read FParams write SetParams stored IsParamsStored;
    /// <summary>Service mode: the service a save goes to as one call.</summary>
    property SaveServiceId: string read FSaveServiceId write FSaveServiceId;
    /// <summary>Resource mode: what opens the data set.</summary>
    property SelectEndpoint: TRestEndpoint read FSelectEndpoint write SetSelectEndpoint;
    /// <summary>Service mode: the service that opens it ({serviceId} of the connection's ServiceCallPath).</summary>
    property ServiceId: string read FServiceId write FServiceId;
    property UpdateEndpoint: TRestEndpoint read FUpdateEndpoint write SetUpdateEndpoint;
    property KeyFields;
    property InsertServiceId;
    property UpdateServiceId;
    property DeleteServiceId;
    property InsertCallMode;
    property UpdateCallMode;
    property DeleteCallMode;
    property SendOriginalValues;
    property OnRestError: TRestErrorEvent read FOnRestError write FOnRestError;
    /// <summary>OpenAsync is over: AError is empty when the data set is open, else why it is not.</summary>
    property OnOpenDone: TRestOpenDoneEvent read FOnOpenDone write FOnOpenDone;
  end;

/// <summary>A path's {name} filled from AValues (a value taken is removed from them); one missing: ERestError.</summary>
function ExpandRestPath(const APath: string; AValues: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Variants,
  Data.FmtBcd,
  System.NetEncoding,
  System.JsonHelpers;
{$ENDREGION}

const
  MethodNames: array[TRestMethod] of string = ('GET', 'POST', 'PUT', 'PATCH', 'DELETE');

function ExpandRestPath(const APath: string; AValues: TJsonObject): string;
begin
  Result := '';
  var Index := 1;
  while Index <= Length(APath) do
  begin
    var Open := APath[Index];
    if Open <> '{' then
    begin
      Result := Result + Open;
      Inc(Index);
      Continue;
    end;
    var Close := Pos('}', APath, Index);
    if Close = 0 then
      raise ERestError.Create('', 'The path "' + APath + '" has a { with no }.');
    var Name := Copy(APath, Index + 1, Close - Index - 1);
    if (AValues = nil) or not AValues.Contains(Name) or (AValues.Types[Name] = jdtNone) then
      raise ERestError.Create('', 'The path "' + APath + '" has no value for {' + Name + '}.');
    Result := Result + EncodeRestSegment(AValues.S[Name]);
    AValues.Remove(Name);
    Index := Close + 1;
  end;
end;

{ a space as %20, not '+' (a '+' of the value is %2B): the one form every backend reads the same }
function QueryPart(const AValue: string): string;
begin
  Result := StringReplace(TNetEncoding.URL.Encode(AValue), '+', '%20', [rfReplaceAll]);
end;

{ the query a value list makes: name=value&..., each encoded }
function QueryOf(AValues: TJsonObject): string;
begin
  Result := '';
  for var I := 0 to AValues.Count - 1 do
  begin
    if AValues.Types[AValues.Names[I]] = jdtNone then
      Continue;
    if Result <> '' then
      Result := Result + '&';
    Result := Result + QueryPart(AValues.Names[I]) + '=' + QueryPart(AValues.S[AValues.Names[I]]);
  end;
end;

{$REGION 'TRestEndpoint'}
constructor TRestEndpoint.Create(ADefaultMethod: TRestMethod);
begin
  inherited Create;
  FDefaultMethod := ADefaultMethod;
  FMethod := ADefaultMethod;
end;

procedure TRestEndpoint.Assign(ASource: TPersistent);
begin
  if ASource is TRestEndpoint then
  begin
    FMethod := TRestEndpoint(ASource).FMethod;
    FPath := TRestEndpoint(ASource).FPath;
  end
  else
    inherited Assign(ASource);
end;

function TRestEndpoint.IsMethodStored: Boolean;
begin
  Result := FMethod <> FDefaultMethod;
end;

function TRestEndpoint.IsEmpty: Boolean;
begin
  Result := FPath = '';
end;

function TRestEndpoint.MethodName: string;
begin
  Result := MethodNames[FMethod];
end;
{$ENDREGION}

{$REGION 'TRestDataSet'}
constructor TRestDataSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FParams := TParams.Create(Self);
  FInsertItemIdx := TList<Int64>.Create;
  FUpdateItemIdx := TList<Int64>.Create;
  FPageSize := 100;
  FMaxPages := 100;
  FSelectEndpoint := TRestEndpoint.Create(rhGet);
  FInsertEndpoint := TRestEndpoint.Create(rhPost);
  FUpdateEndpoint := TRestEndpoint.Create(rhPut);
  FDeleteEndpoint := TRestEndpoint.Create(rhDelete);
end;

destructor TRestDataSet.Destroy;
begin
  CancelOpen;
  FreeAndNil(FParams);
  FreeAndNil(FInsertItemIdx);
  FreeAndNil(FUpdateItemIdx);
  FreeAndNil(FSelectEndpoint);
  FreeAndNil(FInsertEndpoint);
  FreeAndNil(FUpdateEndpoint);
  FreeAndNil(FDeleteEndpoint);
  inherited Destroy;
end;

procedure TRestDataSet.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  { a connection gone first is only let go of (not owned) }
  if (AOperation = opRemove) and (AComponent = FConnection) then
    FConnection := nil;
end;

function TRestDataSet.ActiveConnection: TRestConnection;
begin
  Result := FConnection;
  if Result = nil then
    Result := TRestConnection.DefaultConnection;
  if Result = nil then
    raise ERestError.Create('', 'Connection is not set.');
end;

function TRestDataSet.IsParamsStored: Boolean;
begin
  Result := Params.Count > 0;
end;

procedure TRestDataSet.SetParams(AValue: TParams);
begin
  { Assign, not AssignValues: that one moves a value only to a parameter the target has, so into an empty list the
    definitions (names, types) would all be lost }
  FParams.Assign(AValue);
end;

procedure TRestDataSet.SetSelectEndpoint(AValue: TRestEndpoint);
begin
  FSelectEndpoint.Assign(AValue);
end;

procedure TRestDataSet.SetInsertEndpoint(AValue: TRestEndpoint);
begin
  FInsertEndpoint.Assign(AValue);
end;

procedure TRestDataSet.SetUpdateEndpoint(AValue: TRestEndpoint);
begin
  FUpdateEndpoint.Assign(AValue);
end;

procedure TRestDataSet.SetDeleteEndpoint(AValue: TRestEndpoint);
begin
  FDeleteEndpoint.Assign(AValue);
end;

function TRestDataSet.EndpointOf(AKind: TSaveKind): TRestEndpoint;
begin
  case AKind of
    skInsert: Result := FInsertEndpoint;
    skUpdate: Result := FUpdateEndpoint;
  else
    Result := FDeleteEndpoint;
  end;
end;

{ the amount a decimal parameter holds; False when it holds none, or more than a Currency }
function TryBcdAsCurrency(AParam: TParam; out AAmount: Currency): Boolean;
begin
  AAmount := 0;
  if not (AParam.DataType in [ftBCD, ftFMTBcd]) then
    Exit(False);

  var Number := AParam.AsFMTBCD;
  Result := BCDToCurr(Number, AAmount) and (BcdCompare(CurrToBCD(AAmount), Number) = 0);
end;

{ the parameters with a value, as JSON (caller's); an unsupported type goes as its string }
function TRestDataSet.ParamsAsJson: TJsonObject;
begin
  var Amount: Currency;
  Result := TJsonObject.Create;
  try
    for var I := 0 to FParams.Count - 1 do
    begin
      var Param := FParams[I];
      { not sent without a value: that is the nearest to "an optional parameter not used" - a backend that wants an
        explicit null needs this branch changed }
      if Param.IsNull then
        Continue;
      case Param.DataType of
        ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftMemo, ftWideMemo, ftGuid:
          Result.S[Param.Name] := Param.AsString;
        ftInteger, ftSmallint, ftWord, ftShortint, ftByte, ftAutoInc:
          Result.I[Param.Name] := Param.AsInteger;
        ftLargeint, ftLongWord:
          Result.L[Param.Name] := Param.AsLargeInt;
        ftFloat, ftCurrency, ftBCD, ftFMTBcd, ftSingle:
          if VarType(Param.Value) = varCurrency then
            Result.C[Param.Name] := Param.AsCurrency
          else if TryBcdAsCurrency(Param, Amount) then
            Result.C[Param.Name] := Amount
          else
            Result.F[Param.Name] := Param.AsFloat;
        ftBoolean:
          Result.B[Param.Name] := Param.AsBoolean;
        ftDate, ftTime, ftDateTime, ftTimeStamp:
          Result.D[Param.Name] := Param.AsDateTime;
      else
        Result.S[Param.Name] := Param.AsString;
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TRestDataSet.BuildServiceRequest: TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    Result.S['serviceId'] := FServiceId;
    var Values := ParamsAsJson;
    { the object is taken in as the "params" }
    Result.O['params'] := Values;
  except
    Result.Free;
    raise;
  end;
end;

{ an error of the backend to the app first: True when it was handled }
function TRestDataSet.HandleError(E: ERestError): Boolean;
begin
  Result := False;
  if Assigned(FOnRestError) then
    FOnRestError(Self, E.Code, E.ServerMessage, Result);
end;

{$REGION 'fetch'}
type
  { an open's liveness: Cancel (or the data set's end) says its answer is no longer wanted; the token goes to the fetch }
  TRestOpenGuard = class(TInterfacedObject, IRestOpenGuard)
  strict private
    FAlive: Boolean;
    FToken: ICancellationToken;
  public
    constructor Create;
    function Alive: Boolean;
    function Token: ICancellationToken;
    procedure Cancel;
  end;

constructor TRestOpenGuard.Create;
begin
  inherited Create;
  FAlive := True;
  FToken := TAsync.NewCancellationToken;
end;

function TRestOpenGuard.Alive: Boolean;
begin
  Result := FAlive;
end;

function TRestOpenGuard.Token: ICancellationToken;
begin
  Result := FToken;
end;

procedure TRestOpenGuard.Cancel;
begin
  FAlive := False;
  FToken.Cancel;
end;

type

  { the rows or the answer a fetch made, or what stopped it; JSON not taken by the data set is freed with this }
  TRestFetchResult = class(TInterfacedObject, IRestFetchResult)
  strict private
    FCode: string;
    FFailed: Boolean;
    FMessage: string;
    FRows: TJsonArray;
    FServerMessage: string;
    FSingle: TJsonBaseObject;
  public
    destructor Destroy; override;
    function Failed: Boolean;
    function Code: string;
    function ServerMessage: string;
    function ErrorMessage: string;
    function TakeRows: TJsonArray;
    function TakeSingle: TJsonBaseObject;
    procedure SetRows(AValue: TJsonArray);
    procedure SetSingle(AValue: TJsonBaseObject);
    procedure SetError(const ACode, AServerMessage, AMessage: string);
  end;

destructor TRestFetchPlan.Destroy;
begin
  ServiceRequest.Free;
  Values.Free;
  inherited Destroy;
end;

destructor TRestFetchResult.Destroy;
begin
  FRows.Free;
  FSingle.Free;
  inherited Destroy;
end;

function TRestFetchResult.Failed: Boolean;
begin
  Result := FFailed;
end;

function TRestFetchResult.Code: string;
begin
  Result := FCode;
end;

function TRestFetchResult.ServerMessage: string;
begin
  Result := FServerMessage;
end;

function TRestFetchResult.ErrorMessage: string;
begin
  Result := FMessage;
end;

function TRestFetchResult.TakeRows: TJsonArray;
begin
  Result := FRows;
  FRows := nil;
end;

function TRestFetchResult.TakeSingle: TJsonBaseObject;
begin
  Result := FSingle;
  FSingle := nil;
end;

procedure TRestFetchResult.SetRows(AValue: TJsonArray);
begin
  FRows := AValue;
end;

procedure TRestFetchResult.SetSingle(AValue: TJsonBaseObject);
begin
  FSingle := AValue;
end;

procedure TRestFetchResult.SetError(const ACode, AServerMessage, AMessage: string);
begin
  FFailed := True;
  FCode := ACode;
  FServerMessage := AServerMessage;
  FMessage := AMessage;
end;

{ the rows of one answer: the array itself, or the one at RootPath; nil when it has none }
function PageRowsOf(AAnswer: TJsonBaseObject; const ARootPath: string): TJsonArray;
begin
  Result := nil;
  if AAnswer is TJsonArray then
    Result := TJsonArray(AAnswer)
  else if (AAnswer is TJsonObject) and (ARootPath <> '') then
    Result := TJsonObject(AAnswer).PathArr(ARootPath);
end;

{ the next call an answer names (a path, to the connection's base); empty: the last page.
  A link to another host is refused: the sign-in would go with it. }
function NextPathOf(APlan: TRestFetchPlan; AAnswer: TJsonBaseObject): string;
begin
  Result := '';
  if (APlan.NextLinkPath = '') or not (AAnswer is TJsonObject) then
    Exit;
  Result := Trim(TJsonObject(AAnswer).PathStr(APlan.NextLinkPath, ''));
  if (Pos('://', Result) > 0) then
  begin
    var Base := APlan.Connection.BaseUrl;
    if (Base = '') or not SameText(Copy(Result, 1, Length(Base)), Base) then
      raise ERestError.Create('', 'The next page is at another host: ' + Result);
    Result := Copy(Result, Length(Base) + 1, MaxInt);
  end;
end;

function OrDefault(const AValue, ADefault: string): string;
begin
  Result := AValue;
  if Result = '' then
    Result := ADefault;
end;

{ the calls of a plan; the rows or the one answer go into AResult. A login that was cancelled leaves it empty.
  Runs on any thread: it reads the plan and the connection only. Raises ERestError. }
procedure RunFetch(APlan: TRestFetchPlan; const AToken: ICancellationToken; AResult: TRestFetchResult);
begin
  if APlan.IsService then
  begin
    var Answer := APlan.Connection.CallService(APlan.ServiceId, APlan.ServiceRequest);
    AResult.SetSingle(Answer);
    Exit;
  end;
  var Rows: TJsonArray := nil;
  var Single: TJsonBaseObject := nil;
  try
    var Page := 0;
    var Next := '';
    while True do
    begin
      if Assigned(AToken) and AToken.IsCancelled then
        Break;
      var Values := APlan.Values.Clone as TJsonObject;
      var Answer: TJsonBaseObject := nil;
      try
        var Path: string;
        var Query := '';
        var Method := MethodNames[APlan.Method];
        var Body: TJsonBaseObject := nil;
        if Next <> '' then
        begin
          Path := Next;
          Method := 'GET';
        end
        else
        begin
          Path := ExpandRestPath(APlan.PathTemplate, Values);
          case APlan.Paging of
            rpOffset:
              begin
                Values.I[OrDefault(APlan.PageParam, 'offset')] := Page * APlan.PageSize;
                Values.I[OrDefault(APlan.SizeParam, 'limit')] := APlan.PageSize;
              end;
            rpPage:
              begin
                Values.I[OrDefault(APlan.PageParam, 'page')] := Page + 1;
                Values.I[OrDefault(APlan.SizeParam, 'limit')] := APlan.PageSize;
              end;
          end;
          if APlan.Method in [rhGet, rhDelete] then
            Query := QueryOf(Values)
          else if Values.Count > 0 then
            Body := Values;
        end;
        APlan.Connection.Send(Method, Path, Query, Body, Answer);
        if Answer = nil then
          Break;
        if APlan.Paging = rpNone then
        begin
          Single := Answer;
          Answer := nil;
          Break;
        end;
        var PageArray := PageRowsOf(Answer, APlan.RootPath);
        if PageArray = nil then
          raise ERestError.Create('', 'A page has no rows: RootPath "' + APlan.RootPath + '" is not in the answer.');
        if Rows = nil then
          Rows := TJsonArray.Create;
        for var I := 0 to PageArray.Count - 1 do
          if PageArray.Types[I] = jdtObject then
            Rows.Add(PageArray.O[I].Clone as TJsonObject);
        Inc(Page);
        { the end: no more rows than a page holds (offset, page), no link (next link), or the page limit }
        if (Page >= APlan.MaxPages) or (PageArray.Count = 0) then
          Break;
        if APlan.Paging = rpNextLink then
        begin
          Next := NextPathOf(APlan, Answer);
          if Next = '' then
            Break;
        end
        else if PageArray.Count < APlan.PageSize then
          Break;
      finally
        Answer.Free;
        Values.Free;
      end;
    end;
  except
    Rows.Free;
    Single.Free;
    raise;
  end;
  { cancelled in between: nothing is given }
  if Assigned(AToken) and AToken.IsCancelled then
  begin
    Rows.Free;
    Single.Free;
    Exit;
  end;
  AResult.SetRows(Rows);
  AResult.SetSingle(Single);
end;

{ RunFetch with a failure kept in the result: what a worker thread hands over }
function FetchToResult(APlan: TRestFetchPlan; const AToken: ICancellationToken): IRestFetchResult;
begin
  var Made := TRestFetchResult.Create;
  Result := Made;
  try
    RunFetch(APlan, AToken, Made);
  except
    on E: ERestError do
      Made.SetError(E.Code, E.ServerMessage, E.Message);
    on E: Exception do
      Made.SetError('', E.Message, E.Message);
  end;
end;
{$ENDREGION}

function TRestDataSet.MakePlan: TRestFetchPlan;
begin
  Result := TRestFetchPlan.Create;
  try
    Result.Connection := ActiveConnection;
    Result.RootPath := RootPath;
    if FMode = rmService then
    begin
      if FServiceId = '' then
        raise ERestError.Create('', 'ServiceId is empty.');
      Result.IsService := True;
      Result.ServiceId := FServiceId;
      Result.ServiceRequest := BuildServiceRequest;
    end
    else
    begin
      if FSelectEndpoint.IsEmpty then
        raise ERestError.Create('', 'SelectEndpoint.Path is empty.');
      Result.Method := FSelectEndpoint.Method;
      Result.PathTemplate := FSelectEndpoint.Path;
      Result.Values := ParamsAsJson;
      Result.Paging := FPaging;
      Result.PageSize := FPageSize;
      Result.PageParam := FPageParam;
      Result.SizeParam := FSizeParam;
      Result.NextLinkPath := FNextLinkPath;
      Result.MaxPages := FMaxPages;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ what a fetch gave, attached (before the inherited open: an attach refuses while the data set is active) }
procedure TRestDataSet.AttachFetched(AResult: IRestFetchResult);
begin
  var Rows := AResult.TakeRows;
  var Single := AResult.TakeSingle;
  if Rows <> nil then
  begin
    AttachArray(Rows, True);
    Exit;
  end;
  if Single = nil then
  begin
    { a login cancelled, a failure handled, an empty answer: an empty data set }
    AttachArray(TJsonArray.Create, True);
    Exit;
  end;
  try
    if Single is TJsonArray then
      AttachArray(TJsonArray(Single), True)
    else if (RootPath <> '') or (FMode = rmService) then
      AttachJson(Single, RootPath, True)
    else
    begin
      { an object with no RootPath is one row }
      var One := TJsonArray.Create;
      One.Add(TJsonObject(Single));
      Single := nil;
      AttachArray(One, True);
    end;
    Single := nil;
  except
    { a root path that is not found keeps the answer the caller's: freed here, once }
    Single.Free;
    raise;
  end;
end;

procedure TRestDataSet.InternalOpen;
begin
  { a new open ends the tracking of the saves before }
  FInsertItemIdx.Clear;
  FUpdateItemIdx.Clear;
  if FPrefetched then
    { OpenAsync attached the rows already }
    FPrefetched := False
  else
  begin
    var Plan := MakePlan;
    try
      var Result_ := FetchToResult(Plan, nil);
      if Result_.Failed then
      begin
        var Failed := ERestError.Create(Result_.Code, Result_.ServerMessage);
        try
          { an error of the backend goes to the app first; handled, the data set opens empty }
          if not HandleError(Failed) then
          begin
            var Raising := Failed;
            Failed := nil;
            raise Raising;
          end;
        finally
          Failed.Free;
        end;
      end;
      AttachFetched(Result_);
    finally
      Plan.Free;
    end;
  end;
  inherited InternalOpen;
end;

procedure TRestDataSet.OpenAsync;
begin
  CancelOpen;
  if Active then
    Close;
  var Plan := MakePlan;
  var Link := Plan.Connection;
  { the login window is the user's: asked here, on the thread of the window, never on the worker }
  var LoggedIn := False;
  try
    LoggedIn := Link.EnsureToken;
  except
    Plan.Free;
    raise;
  end;
  if not LoggedIn then
  begin
    Plan.Free;
    AttachArray(TJsonArray.Create, True);
    FPrefetched := True;
    Open;
    if Assigned(FOnOpenDone) then
      FOnOpenDone(Self, '');
    Exit;
  end;
  { the guard says whether this open still wants its answer: cancelled, or the data set gone. Held by the
    interface, in the work as well: CancelOpen lets go of the data set's reference, and an answer still on its
    way must read a guard that is there (a class reference kept no count: it read freed memory) }
  var Mine: IRestOpenGuard := TRestOpenGuard.Create;
  FOpenGuard := Mine;
  FOpening := True;
  { async/await: the work runs on its own thread (Run), the fetch is awaited there, the answer is posted to the
    main thread }
  TAsync.Run(
    procedure
    begin
      var Fetched: IRestFetchResult;
      try
        Fetched := TAsync.Await<IRestFetchResult>(
          function: IRestFetchResult
          begin
            Result := FetchToResult(Plan, Mine.Token);
          end);
      finally
        Plan.Free;
      end;
      TAsync.Post(
        procedure
        begin
          if Mine.Alive then
            FinishOpen(Fetched)
        end);
    end,
    nil,
    procedure(E: Exception)
    begin
      if Mine.Alive then
        FailOpen(E.Message);
    end);
end;

procedure TRestDataSet.FailOpen(const AMessage: string);
begin
  FOpening := False;
  FOpenGuard := nil;
  if Assigned(FOnOpenDone) then
    FOnOpenDone(Self, AMessage)
  else
    raise ERestError.Create('', AMessage);
end;

procedure TRestDataSet.FinishOpen(const AResult: IRestFetchResult);
begin
  FOpening := False;
  FOpenGuard := nil;
  if AResult.Failed then
  begin
    var Failed := ERestError.Create(AResult.Code, AResult.ServerMessage);
    try
      if not HandleError(Failed) then
      begin
        if not Assigned(FOnOpenDone) then
          raise ERestError.Create(AResult.Code, AResult.ServerMessage);
        FOnOpenDone(Self, AResult.ErrorMessage);
        Exit;
      end;
    finally
      Failed.Free;
    end;
  end;
  AttachFetched(AResult);
  FPrefetched := True;
  Open;
  if Assigned(FOnOpenDone) then
    FOnOpenDone(Self, '');
end;

procedure TRestDataSet.CancelOpen;
begin
  if FOpenGuard <> nil then
    FOpenGuard.Cancel;
  FOpenGuard := nil;
  FOpening := False;
end;

function TRestDataSet.HasPerKindSave: Boolean;
begin
  { resource mode always sends by kind }
  Result := (FMode = rmResource) or inherited HasPerKindSave;
end;

function TRestDataSet.SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string;
begin
  if FMode = rmService then
    Exit(inherited SaveTargetOf(AKind, AMode));
  { a resource is saved a row at a time; the "id" is the endpoint's path (empty: no place for that kind) }
  AMode := smEachRow;
  Result := EndpointOf(AKind).Path;
end;

{ resource mode: an insert has a row, an update a key, values and a row, a delete a key }
function TRestDataSet.PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
begin
  Result := inherited PayloadOf(AKind, AObj, AKeys);
  if FMode = rmService then
    Exit;
  case AKind of
    skInsert:
      begin
        var Inner := Result;
        Result := TJsonObject.Create;
        Result.O['row'] := Inner;
      end;
    skUpdate:
      Result.O['row'] := SentCopy(AObj);
  end;
end;

procedure TRestDataSet.SaveResource(AConnection: TRestConnection);
var
  Failed: ERestError;
  Error: string;
begin
  Failed := nil;
  try
    ApplyChangesPerKind(
      function(const APath: string; APayload: TJsonObject; out AResponse: TJsonObject; out AError: string): Boolean
      begin
        AResponse := nil;
        AError := '';
        Result := True;
        { which kind this call is: its payload says (a delete has a key only, an insert a row only) }
        var Kind := skUpdate;
        if not APayload.Contains('key') then
          Kind := skInsert
        else if not APayload.Contains('row') then
          Kind := skDelete;
        var Endpoint := EndpointOf(Kind);
        var Values := ParamsAsJson;
        try
          { the path takes from the row's key (the row for an insert), then the parameters }
          var Source := TJsonObject.Create;
          try
            for var I := 0 to Values.Count - 1 do
              Source.Values[Values.Names[I]] := Values.Values[Values.Names[I]];
            var Row: TJsonObject := nil;
            if APayload.Contains('row') then
              Row := APayload.O['row'];
            if Row <> nil then
              for var I := 0 to Row.Count - 1 do
                Source.Values[Row.Names[I]] := Row.Values[Row.Names[I]];
            if APayload.Contains('key') then
              for var I := 0 to APayload.O['key'].Count - 1 do
                Source.Values[APayload.O['key'].Names[I]] := APayload.O['key'].Values[APayload.O['key'].Names[I]];
            var Path := ExpandRestPath(Endpoint.Path, Source);
            var Body: TJsonBaseObject := nil;
            case Kind of
              skInsert: Body := Row;
              skUpdate:
                if Endpoint.Method = rhPatch then
                  Body := APayload.O['values']
                else
                  Body := Row;
            end;
            if Endpoint.Method in [rhGet, rhDelete] then
              Body := nil;
            var Answer: TJsonBaseObject := nil;
            try
              Result := AConnection.Send(Endpoint.MethodName, Path, '', Body, Answer);
              if not Result then
                AError := 'cancelled';
              { an object answer is the row as the backend has it (an id it made); the rest is of no use }
              if Answer is TJsonObject then
              begin
                AResponse := TJsonObject(Answer);
                Answer := nil;
              end;
            finally
              Answer.Free;
            end;
          finally
            Source.Free;
          end;
        except
          on E: ERestError do
          begin
            Failed.Free;
            Failed := ERestError.Create(E.Code, E.ServerMessage);
            AError := E.Message;
            Result := False;
          end;
        end;
        Values.Free;
      end, Error);
    if Assigned(Failed) then
    begin
      if not HandleError(Failed) then
      begin
        var Raising := Failed;
        Failed := nil;
        raise Raising;
      end;
    end
    else if (Error <> '') and (Error <> 'cancelled') then
      raise ERestError.Create('', Error);
  finally
    Failed.Free;
  end;
end;

procedure TRestDataSet.SaveService(AConnection: TRestConnection);
var
  Failed: ERestError;
  Error: string;
begin
  { by kind: deletes, updates, inserts - a failure the app may take over, as one call's is }
  if inherited HasPerKindSave then
  begin
    Failed := nil;
    try
      ApplyChangesPerKind(
        function(const AServiceId: string; APayload: TJsonObject; out AResponse: TJsonObject; out AError: string): Boolean
        begin
          AResponse := nil;
          AError := '';
          try
            AResponse := AConnection.CallService(AServiceId, APayload);
          except
            on E: ERestError do
            begin
              Failed.Free;
              Failed := ERestError.Create(E.Code, E.ServerMessage);
              AError := E.Message;
              Exit(False);
            end;
          end;
          { nil: the login was cancelled - it stops as a failure, the rest of the changes kept }
          Result := Assigned(AResponse);
          if not Result then
            AError := 'cancelled';
        end, Error);
      if Assigned(Failed) then
      begin
        if not HandleError(Failed) then
        begin
          var Raising := Failed;
          Failed := nil;
          raise Raising;
        end;
      end
      else if (Error <> '') and (Error <> 'cancelled') then
        raise ERestError.Create('', Error);
    finally
      Failed.Free;
    end;
    if ChangeCount = 0 then
    begin
      FInsertItemIdx.Clear;
      FUpdateItemIdx.Clear;
    end;
    Exit;
  end;

  if FSaveServiceId = '' then
    raise ERestError.Create('', 'SaveServiceId is empty: there is no place to save to.');
  { the Post before the count: a cell changed in a grid and a save at once has no change counted yet }
  if State in dsEditModes then
    Post;
  if ChangeCount = 0 then
    Exit;
  var Request := ChangesToJson;
  try
    Request.S['serviceId'] := FSaveServiceId;
    var Answer: TJsonObject;
    try
      Answer := AConnection.CallService(FSaveServiceId, Request);
    except
      on E: ERestError do
      begin
        if not HandleError(E) then
          raise;
        { handled is still failed: clearing would lose the changes }
        Exit;
      end;
    end;
    if Answer = nil then
      Exit;
    try
      { the rows first, then ClearChanges: the other way round, which row is new is lost }
      ApplyReturned(Answer);
      ClearChanges;
      FInsertItemIdx.Clear;
      FUpdateItemIdx.Clear;
    finally
      Answer.Free;
    end;
  finally
    Request.Free;
  end;
end;

procedure TRestDataSet.ApplyUpdates;
begin
  var Link := ActiveConnection;
  if FMode = rmService then
    SaveService(Link)
  else
    SaveResource(Link);
end;

function TRestDataSet.CanSaveUpdates: Boolean;
begin
  Result := True;
end;

function TRestDataSet.HasUpdates: Boolean;
begin
  Result := ChangeCount > 0;
end;

procedure TRestDataSet.SaveUpdates;
begin
  ApplyUpdates;
end;

procedure TRestDataSet.DropUpdates;
begin
  CancelUpdates;
end;

function TRestDataSet.LeavesToServer(AField: TField): Boolean;
begin
  var Place := FieldDefs.IndexOf(AField.FieldName);
  Result := (Place >= 0) and FieldDefs[Place].Required;
end;

procedure TRestDataSet.ApplySchema(const ASchema: TRestServiceSchema);
begin
  if Active then
    raise ERestError.Create('', 'ApplySchema: close the data set first.');
  FServiceId := ASchema.ServiceId;
  if ASchema.RootPath <> '' then
    RootPath := ASchema.RootPath;
  RestApplyToFieldDefs(ASchema, FieldDefs);
  for var Spec in ASchema.Params do
  begin
    if (Spec.ParamName = '') or (FParams.FindParam(Spec.ParamName) <> nil) then
      Continue;
    var Param := FParams.CreateParam(Spec.DataType, Spec.ParamName, ptInput);
    Param.Size := Spec.Size;
  end;
  RestApplySave(ASchema, Self);
  if ASchema.Save.ServiceId <> '' then
    FSaveServiceId := ASchema.Save.ServiceId;
end;

function TRestDataSet.LoadSchema(const AServiceId: string): Boolean;
begin
  var Id := AServiceId;
  if Id = '' then
    Id := FServiceId;
  if Id = '' then
    raise ERestError.Create('', 'LoadSchema: no service id.');
  var Answer := ActiveConnection.GetServiceSchema(Id);
  if Answer = nil then
    Exit(False);
  try
    var Schema: TRestServiceSchema;
    var Warnings: TArray<string>;
    Result := RestParseSchema(Answer, Schema, Warnings);
    if Result then
      ApplySchema(Schema);
  finally
    Answer.Free;
  end;
end;

procedure TRestDataSet.ApplyJsonObjectToRow(ASrc: TJsonObject);
begin
  { into the object as it came, not by field assignment: that writes the value through the field's type and changes how it
    is written (a datetime by its zone, a decimal as a Double), and the backend's concurrency key it gave would differ }
  ReplaceCurrentRowValues(ASrc);
end;

procedure TRestDataSet.ApplyReturnedGroup(AList: TJsonArray; AItemIdx: TList<Int64>);
begin
  if AList = nil then
    Exit;
  { a backend that gives another count than it was sent broke the contract: the rows are paired in order as far as both
    go, never into a row it was not for }
  var Count := System.Math.Min(AList.Count, AItemIdx.Count);
  for var I := 0 to Count - 1 do
  begin
    if AList.Types[I] <> jdtObject then
      Continue;
    if not GotoItemIdx(AItemIdx[I]) then
      Continue;
    ApplyJsonObjectToRow(AList.O[I]);
  end;
end;

procedure TRestDataSet.ApplyReturned(AResp: TJsonObject);
begin
  var Returned := AResp.PathObj('returned');
  { no "returned": nothing to do }
  if Returned = nil then
    Exit;
  ApplyReturnedGroup(Returned.PathArr('inserted'), FInsertItemIdx);
  ApplyReturnedGroup(Returned.PathArr('updated'), FUpdateItemIdx);
end;

function TRestDataSet.ItemIdxFromBookmark(const ABookmark: TBookmark): Int64;
begin
  Result := PInt64(@ABookmark[0])^;
end;

function TRestDataSet.GotoItemIdx(AItemIdx: Int64): Boolean;
begin
  var Mark: TBookmark;
  SetLength(Mark, SizeOf(Int64));
  PInt64(@Mark[0])^ := AItemIdx;
  Result := BookmarkValid(Mark);
  if not Result then
    Exit;
  try
    { BookmarkValid sees the array only: a row a filter took out of the view is in range and not in it, and the move
      raises - that is a row skipped, not a save stopped }
    Bookmark := Mark;
  except
    on EDatabaseError do
      Result := False;
  end;
end;

procedure TRestDataSet.ShiftItemIdxAfterDelete(AList: TList<Int64>; ADeletedIdx: Int64);
begin
  for var I := 0 to AList.Count - 1 do
    if AList[I] > ADeletedIdx then
      AList[I] := AList[I] - 1;
end;

procedure TRestDataSet.DoBeforePost;
begin
  { Insert or Edit told now: at DoAfterPost the state is browse already }
  FPendingPostState := State;
  inherited DoBeforePost;
end;

procedure TRestDataSet.DoAfterPost;
begin
  inherited DoAfterPost;
  { TDataSet.Post has set browse and resynced before this: the bookmark is the row just posted }
  if FPendingPostState = dsInsert then
    FInsertItemIdx.Add(ItemIdxFromBookmark(Bookmark))
  else if FPendingPostState = dsEdit then
  begin
    var Idx := ItemIdxFromBookmark(Bookmark);
    { a row changed after it was inserted stays an insert }
    if (FInsertItemIdx.IndexOf(Idx) < 0) and (FUpdateItemIdx.IndexOf(Idx) < 0) then
      FUpdateItemIdx.Add(Idx);
  end;
end;

procedure TRestDataSet.InternalDelete;
begin
  var Deleted := ItemIdxFromBookmark(Bookmark);
  inherited InternalDelete;
  { a bookmark is the row's place in the array: all after a deleted one move up by one }
  FInsertItemIdx.Remove(Deleted);
  FUpdateItemIdx.Remove(Deleted);
  ShiftItemIdxAfterDelete(FInsertItemIdx, Deleted);
  ShiftItemIdxAfterDelete(FUpdateItemIdx, Deleted);
end;
{$ENDREGION}

end.
