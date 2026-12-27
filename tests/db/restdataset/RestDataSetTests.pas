unit RestDataSetTests;

interface

uses
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  System.Classes,
  Net.HttpServer,
  Data.Rest.Connection,
  Data.Rest.DataSet;

type
  TRestDataSetTests = class(TTestCase)
  strict private
    FServer: IHttpServer;
    FConnection: TRestConnection;
    FDataSet: TRestDataSet;
    FLog: TStringList;
    FNextId: Integer;
    FDone: Boolean;
    FDoneError: string;
    procedure OnDone(ASender: TObject; const AError: string);
    function WaitDone(AMs: Integer = 5000): Boolean;
    function NewDataSet: TRestDataSet;
    { double := id * 2 (dsInternalCalc), next := double + 1 (dsCalcFields) }
    procedure Calc(ADataSet: TDataSet);
    procedure AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind = fkData; ASize: Integer = 0);
    procedure AddCalcFields(AWithPerson: Boolean);
    function  Seen(const AField: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Open_ArrayAnswer_RowsAndFields;
    procedure Open_RootPath_TakesTheArrayInside;
    procedure Open_SingleObject_IsOneRow;
    procedure Open_ParamsGoInPathAndQuery;
    procedure Open_PostSelect_ParamsGoInBody;
    procedure Open_EmptyAnswer_IsEmpty;
    procedure Open_HttpFailure_RaisesWithStatus;
    procedure Open_FailureHandled_OpensEmpty;
    procedure Open_ErrorEnvelope_Raises;
    procedure Open_MissingPathValue_Raises;
    procedure Auth_Bearer_SendsTheTokenAndHeaders;
    procedure Auth_BearerWithoutToken_AsksTheHandler;
    procedure Auth_Basic_SendsCredentials;
    procedure Apply_Insert_PostsRowAndTakesTheNewId;
    procedure Apply_Update_PutsTheWholeRowByKey;
    procedure Apply_Update_PatchSendsChangedFieldsOnly;
    procedure Apply_Delete_DeletesByKey;
    procedure Apply_Order_DeletesThenUpdatesThenInserts;
    procedure Apply_FailureKeepsTheChanges;
    procedure Apply_NoKey_Raises;
    procedure Apply_NoChanges_SendsNothing;
    procedure Calc_IsNotSent;
    procedure Calc_IsNotSentToAService;
    procedure Calc_AnswerIsInIt;
    procedure Calc_OfEveryPage;
    procedure Calc_OfTheDetail;
    procedure Calc_WhenOpenedInTheBackground;
    procedure Paging_Offset_ReadsAllPages;
    procedure Paging_Page_ReadsAllPagesUnderRootPath;
    procedure Paging_NextLink_FollowsLinksAndStopsAtNone;
    procedure Paging_MaxPages_Stops;
    procedure Paging_NextLinkToAnotherHost_Refused;
    procedure OpenAsync_OpensWhenTheAnswerIsHere;
    procedure OpenAsync_Paged_ReadsAllPages;
    procedure OpenAsync_Failure_ReportsInOpenDone;
    procedure OpenAsync_Cancel_DropsTheAnswer;
    procedure OpenAsync_DataSetFreed_NothingBreaks;
    procedure OpenAsync_Service_Opens;
    procedure Service_Open_PostsServiceIdAndParams;
    procedure Service_LoadSchema_FillsFieldsKeyParamsAndSave;
    procedure Required_OfTheContract_UntouchedIsLeftToTheServer;
    procedure Required_OfTheContract_ClearedIsRefused;
    procedure Required_OfTheContract_UntouchedNullInAnOldRow_Goes;
    procedure Required_ByTheApplication_IsAsked;
  private
    procedure OpenWithContract;
  end;

implementation

uses
  System.SysUtils,
  System.Math,
  System.Json,
  Data.JsonDataSet,
  Net.HttpServer.Base;

const
  CustomersJson = '[{"id":1,"name":"Kim","age":30},{"id":2,"name":"Lee","age":41}]';

function BodyOf(const ARequest: IHttpRequest): string;
begin
  Result := '';
  if ARequest.Body is TStream then
  begin
    var Stream := TStream(ARequest.Body);
    var Bytes: TBytes;
    SetLength(Bytes, Stream.Size);
    Stream.Position := 0;
    if Length(Bytes) > 0 then
      Stream.ReadBuffer(Bytes, Length(Bytes));
    Result := TEncoding.UTF8.GetString(Bytes);
  end;
end;

procedure TRestDataSetTests.SetUp;
begin
  FLog := TStringList.Create;
  FNextId := 100;
  FServer := THttpServer.Create(1, False);
  FServer.Listen('127.0.0.1', 0);
  { one handler for the whole backend; each call is written in FLog as METHOD path|body|authorization }
  FServer.All('/*',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      var Body := BodyOf(ARequest);
      var Path := ARequest.RawPathAndParams;
      FLog.Add(ARequest.Method + ' ' + Path + '|' + Body + '|' + ARequest.Header['Authorization'] + '|' +
        ARequest.Header['X-Tenant']);
      var Route := ARequest.Path;
      if Route = '/customers' then
      begin
        if ARequest.Method = 'GET' then
          AResponse.Json(CustomersJson)
        else if ARequest.Method = 'POST' then
        begin
          var Row := TJsonObject.Parse(Body) as TJsonObject;
          try
            Inc(FNextId);
            Row.I['id'] := FNextId;
            AResponse.StatusCode := 201;
            AResponse.Json(Row.ToJSON(True));
          finally
            Row.Free;
          end;
        end;
      end
      else if Route = '/wrapped' then
        AResponse.Json('{"data":{"items":' + CustomersJson + '},"total":2}')
      else if Route = '/customers/1' then
      begin
        if ARequest.Method = 'GET' then
          AResponse.Json('{"id":1,"name":"Kim","age":30}')
        else if ARequest.Method = 'DELETE' then
          AResponse.SendStatus(204)
        else
          AResponse.Json(Body);
      end
      else if Route = '/customers/2' then
      begin
        if ARequest.Method = 'DELETE' then
          AResponse.SendStatus(204)
        else
          AResponse.Json(Body);
      end
      else if Route = '/people' then
      begin
        { 5 people, offset and limit }
        var Off := StrToIntDef(ARequest.Query['offset'], 0);
        var Lim := StrToIntDef(ARequest.Query['limit'], 100);
        var Pg := StrToIntDef(ARequest.Query['page'], 0);
        if Pg > 0 then
          Off := (Pg - 1) * Lim;
        var Out := '';
        for var I := Off + 1 to Min(5, Off + Lim) do
        begin
          if Out <> '' then
            Out := Out + ',';
          Out := Out + '{"id":' + IntToStr(I) + '}';
        end;
        if ARequest.Query['wrap'] = '1' then
          AResponse.Json('{"items":[' + Out + ']}')
        else
          AResponse.Json('[' + Out + ']');
      end
      else if Route = '/chain' then
      begin
        var N := StrToIntDef(ARequest.Query['n'], 1);
        var Nx := '"/chain?n=' + IntToStr(N + 1) + '"';
        if N >= 3 then
          Nx := 'null';
        if ARequest.Query['evil'] = '1' then
          Nx := '"http://other.example/x"';
        AResponse.Json('{"rows":[{"id":' + IntToStr(N) + '}],"next":' + Nx + '}');
      end
      else if Route = '/empty' then
        AResponse.SendStatus(204)
      else if Route = '/boom' then
      begin
        AResponse.StatusCode := 500;
        AResponse.Send('server broke');
      end
      else if Route = '/envelope' then
        AResponse.Json('{"code":"E42","msg":"not allowed","data":[]}')
      else if Route = '/svc/schema/customer.list' then
        AResponse.Json('{"serviceId":"customer.list","rootPath":"rows","params":[{"name":"q","type":"string"}],' +
          '"fields":[{"name":"id","type":"int32","key":true},{"name":"name","type":"string","size":20},' +
          '{"name":"age","type":"int32"}],"save":{"serviceId":"customer.save"}}')
      else if Route = '/svc/call' then
        AResponse.Json('{"rows":' + CustomersJson + '}')
      else
      begin
        AResponse.StatusCode := 404;
        AResponse.Send('no route');
      end;
    end);
  FServer.Start;
  FConnection := TRestConnection.Create(nil);
  FConnection.BaseUrl := Format('http://127.0.0.1:%d', [FServer.Port]);
  FConnection.TimeoutMs := 5000;
  FDataSet := NewDataSet;
end;

procedure TRestDataSetTests.TearDown;
begin
  FDataSet.Free;
  FConnection.Free;
  FServer := nil;
  FLog.Free;
end;

procedure TRestDataSetTests.OnDone(ASender: TObject; const AError: string);
begin
  FDone := True;
  FDoneError := AError;
end;

{ the main thread's queue pumped until the open is over (a console program has no message loop) }
function TRestDataSetTests.WaitDone(AMs: Integer): Boolean;
begin
  var Stop := GetTickCount64 + AMs;
  while not FDone and (GetTickCount64 < Stop) do
  begin
    CheckSynchronize(10);
  end;
  Result := FDone;
end;

function TRestDataSetTests.NewDataSet: TRestDataSet;
begin
  Result := TRestDataSet.Create(nil);
  Result.Connection := FConnection;
  Result.SelectEndpoint.Path := '/customers';
  Result.InsertEndpoint.Path := '/customers';
  Result.UpdateEndpoint.Path := '/customers/{id}';
  Result.DeleteEndpoint.Path := '/customers/{id}';
  Result.KeyFields := 'id';
end;

procedure TRestDataSetTests.Open_ArrayAnswer_RowsAndFields;
begin
  FDataSet.Open;
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
  Chk.AreEqual('Kim', FDataSet.FieldByName('name').AsString, 'first name');
  Chk.AreEqual(30, FDataSet.FieldByName('age').AsInteger, 'first age');
  FDataSet.Next;
  Chk.AreEqual('Lee', FDataSet.FieldByName('name').AsString, 'second name');
  Chk.AreEqual('GET /customers|||', FLog[0], 'the call');
end;

procedure TRestDataSetTests.Open_RootPath_TakesTheArrayInside;
begin
  FDataSet.SelectEndpoint.Path := '/wrapped';
  FDataSet.RootPath := 'data.items';
  FDataSet.Open;
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
  Chk.AreEqual('Lee', FDataSet.Lookup('id', 2, 'name'), 'a row by key');
end;

procedure TRestDataSetTests.Open_SingleObject_IsOneRow;
begin
  FDataSet.SelectEndpoint.Path := '/customers/{id}';
  FDataSet.Params.CreateParam(ftInteger, 'id', ptInput).AsInteger := 1;
  FDataSet.Open;
  Chk.AreEqual(1, FDataSet.RecordCount, 'rows');
  Chk.AreEqual('Kim', FDataSet.FieldByName('name').AsString, 'name');
  Chk.AreEqual('GET /customers/1|||', FLog[0], 'the call: the id is in the path, not the query');
end;

procedure TRestDataSetTests.Open_ParamsGoInPathAndQuery;
begin
  FDataSet.Params.CreateParam(ftString, 'q', ptInput).AsString := 'a b&c';
  FDataSet.Params.CreateParam(ftInteger, 'page', ptInput).AsInteger := 2;
  FDataSet.Params.CreateParam(ftString, 'unused', ptInput);
  FDataSet.Open;
  Chk.IsTrue(Pos('q=a%20b%26c', FLog[0]) > 0, 'q encoded: ' + FLog[0]);
  Chk.IsTrue(Pos('page=2', FLog[0]) > 0, 'page: ' + FLog[0]);
  Chk.IsTrue(Pos('unused', FLog[0]) = 0, 'a parameter without a value is not sent: ' + FLog[0]);
end;

procedure TRestDataSetTests.Open_PostSelect_ParamsGoInBody;
begin
  FDataSet.SelectEndpoint.Method := rhPost;
  FDataSet.SelectEndpoint.Path := '/customers';
  FDataSet.Params.CreateParam(ftString, 'filter', ptInput).AsString := 'x';
  try
    FDataSet.Open;
  except
    on E: Exception do
      ; { the stand-in backend answers a POST with a row: what is looked at is what was sent }
  end;
  Chk.IsTrue(Pos('POST /customers|{"filter":"x"}|', FLog[0]) = 1, 'the body: ' + FLog[0]);
end;

procedure TRestDataSetTests.Open_EmptyAnswer_IsEmpty;
begin
  FDataSet.SelectEndpoint.Path := '/empty';
  FDataSet.Open;
  Chk.IsTrue(FDataSet.Active, 'open');
  Chk.AreEqual(0, FDataSet.RecordCount, 'rows');
end;

procedure TRestDataSetTests.Open_HttpFailure_RaisesWithStatus;
var
  Raised: ERestError;
begin
  Raised := nil;
  FDataSet.SelectEndpoint.Path := '/boom';
  try
    FDataSet.Open;
  except
    on E: ERestError do
      Raised := ERestError.Create(E.Code, E.ServerMessage);
  end;
  try
    Chk.IsNotNull(Raised, 'raised');
    Chk.AreEqual('500', Raised.Code, 'code');
    Chk.AreEqual('server broke', Raised.ServerMessage, 'message');
  finally
    Raised.Free;
  end;
  Chk.IsFalse(FDataSet.Active, 'not open');
end;

type
  THandledProbe = class
  public
    Code: string;
    Msg: string;
    procedure OnError(ASender: TObject; const ACode, AMessage: string; var AHandled: Boolean);
  end;

procedure THandledProbe.OnError(ASender: TObject; const ACode, AMessage: string; var AHandled: Boolean);
begin
  Code := ACode;
  Msg := AMessage;
  AHandled := True;
end;

procedure TRestDataSetTests.Open_FailureHandled_OpensEmpty;
begin
  var Probe := THandledProbe.Create;
  try
    FDataSet.OnRestError := Probe.OnError;
    FDataSet.SelectEndpoint.Path := '/boom';
    FDataSet.Open;
    Chk.IsTrue(FDataSet.Active, 'open');
    Chk.AreEqual(0, FDataSet.RecordCount, 'rows');
    Chk.AreEqual('500', Probe.Code, 'code');
  finally
    FDataSet.OnRestError := nil;
    Probe.Free;
  end;
end;

procedure TRestDataSetTests.Open_ErrorEnvelope_Raises;
begin
  FConnection.ErrorCodePath := 'code';
  FConnection.ErrorMessagePath := 'msg';
  FConnection.SuccessValue := '0';
  FDataSet.SelectEndpoint.Path := '/envelope';
  Chk.WillRaise(procedure begin FDataSet.Open; end, ERestError, '[E42] not allowed');
end;

procedure TRestDataSetTests.Open_MissingPathValue_Raises;
begin
  FDataSet.SelectEndpoint.Path := '/customers/{id}';
  Chk.WillRaise(procedure begin FDataSet.Open; end, ERestError, '');
  Chk.AreEqual(0, FLog.Count, 'nothing was sent');
end;

procedure TRestDataSetTests.Auth_Bearer_SendsTheTokenAndHeaders;
begin
  FConnection.Auth := raBearer;
  FConnection.SetToken('tok-1', 0);
  FConnection.Headers.Add('X-Tenant=acme');
  FDataSet.Open;
  Chk.AreEqual('GET /customers||Bearer tok-1|acme', FLog[0], 'token and header');
  { a new token is used by the next call at once }
  FConnection.SetToken('tok-2', 0);
  FDataSet.Close;
  FDataSet.Open;
  Chk.IsTrue(Pos('Bearer tok-2', FLog[1]) > 0, 'the new token: ' + FLog[1]);
end;

type
  TTokenGiver = class
  public
    Asked: Integer;
    Connection: TRestConnection;
    procedure OnExpired(ASender: TObject);
  end;

procedure TTokenGiver.OnExpired(ASender: TObject);
begin
  Inc(Asked);
  Connection.SetToken('given', 0);
end;

procedure TRestDataSetTests.Auth_BearerWithoutToken_AsksTheHandler;
begin
  var Giver := TTokenGiver.Create;
  try
    Giver.Connection := FConnection;
    FConnection.Auth := raBearer;
    FConnection.OnTokenExpired := Giver.OnExpired;
    FDataSet.Open;
    Chk.AreEqual(1, Giver.Asked, 'asked once');
    Chk.IsTrue(Pos('Bearer given', FLog[0]) > 0, 'the token it gave: ' + FLog[0]);
  finally
    FConnection.OnTokenExpired := nil;
    Giver.Free;
  end;
end;

procedure TRestDataSetTests.Auth_Basic_SendsCredentials;
begin
  FConnection.Auth := raBasic;
  FConnection.UserName := 'dev';
  FConnection.SetPassword('pw');
  FDataSet.Open;
  { dev:pw }
  Chk.IsTrue(Pos('Basic ZGV2OnB3', FLog[0]) > 0, 'basic: ' + FLog[0]);
end;

procedure TRestDataSetTests.Apply_Insert_PostsRowAndTakesTheNewId;
begin
  FDataSet.Open;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'Park';
  FDataSet.FieldByName('age').AsInteger := 25;
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.AreEqual(1, FLog.Count, 'calls');
  Chk.IsTrue(Pos('POST /customers|', FLog[0]) = 1, 'a POST: ' + FLog[0]);
  Chk.IsTrue(Pos('"name":"Park"', FLog[0]) > 0, 'the row: ' + FLog[0]);
  Chk.AreEqual(101, FDataSet.FieldByName('id').AsInteger, 'the id the backend made');
  Chk.AreEqual(0, FDataSet.ChangeCount, 'changes cleared');
end;

procedure TRestDataSetTests.Apply_Update_PutsTheWholeRowByKey;
begin
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 31;
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.IsTrue(Pos('PUT /customers/1|', FLog[0]) = 1, 'a PUT by key: ' + FLog[0]);
  Chk.IsTrue(Pos('"name":"Kim"', FLog[0]) > 0, 'the whole row: ' + FLog[0]);
  Chk.IsTrue(Pos('"age":31', FLog[0]) > 0, 'the change: ' + FLog[0]);
  Chk.AreEqual(0, FDataSet.ChangeCount, 'changes cleared');
end;

procedure TRestDataSetTests.Apply_Update_PatchSendsChangedFieldsOnly;
begin
  FDataSet.UpdateEndpoint.Method := rhPatch;
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 32;
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.IsTrue(Pos('PATCH /customers/1|{"age":32}|', FLog[0]) = 1, 'only what changed: ' + FLog[0]);
end;

procedure TRestDataSetTests.Apply_Delete_DeletesByKey;
begin
  FDataSet.Open;
  FDataSet.Delete;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.AreEqual('DELETE /customers/1|||', Copy(FLog[0], 1, 22), 'a DELETE by key: ' + FLog[0]);
  Chk.AreEqual(0, FDataSet.ChangeCount, 'changes cleared');
end;

procedure TRestDataSetTests.Apply_Order_DeletesThenUpdatesThenInserts;
begin
  FDataSet.Open;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'New';
  FDataSet.Post;
  FDataSet.First;
  FDataSet.Next;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 50;
  FDataSet.Post;
  FDataSet.First;
  FDataSet.Delete;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.AreEqual(3, FLog.Count, 'calls');
  Chk.IsTrue(Pos('DELETE', FLog[0]) = 1, 'first: ' + FLog[0]);
  Chk.IsTrue(Pos('PUT', FLog[1]) = 1, 'second: ' + FLog[1]);
  Chk.IsTrue(Pos('POST', FLog[2]) = 1, 'third: ' + FLog[2]);
end;

procedure TRestDataSetTests.Apply_FailureKeepsTheChanges;
begin
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 99;
  FDataSet.Post;
  FDataSet.UpdateEndpoint.Path := '/boom/{id}';
  Chk.WillRaise(procedure begin FDataSet.ApplyUpdates; end, ERestError, '');
  Chk.AreEqual(1, FDataSet.ChangeCount, 'the change is kept');
  { the endpoint put right, the save goes }
  FDataSet.UpdateEndpoint.Path := '/customers/{id}';
  FDataSet.ApplyUpdates;
  Chk.AreEqual(0, FDataSet.ChangeCount, 'sent now');
end;

procedure TRestDataSetTests.Apply_NoKey_Raises;
begin
  FDataSet.KeyFields := '';
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 99;
  FDataSet.Post;
  Chk.WillRaise(procedure begin FDataSet.ApplyUpdates; end, ERestError, '');
  Chk.AreEqual(1, FDataSet.ChangeCount, 'the change is kept');
end;

procedure TRestDataSetTests.Apply_NoChanges_SendsNothing;
begin
  FDataSet.Open;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.AreEqual(0, FLog.Count, 'nothing sent');
end;

procedure TRestDataSetTests.Service_Open_PostsServiceIdAndParams;
begin
  FConnection.ServiceCallPath := '/svc/call';
  FDataSet.Mode := rmService;
  FDataSet.ServiceId := 'customer.list';
  FDataSet.RootPath := 'rows';
  FDataSet.Params.CreateParam(ftString, 'q', ptInput).AsString := 'k';
  FDataSet.Open;
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
  Chk.IsTrue(Pos('POST /svc/call|{"serviceId":"customer.list","params":{"q":"k"}}|', FLog[0]) = 1, 'the call: ' + FLog[0]);
end;

procedure TRestDataSetTests.Service_LoadSchema_FillsFieldsKeyParamsAndSave;
begin
  FConnection.ServiceCallPath := '/svc/call';
  FConnection.SchemaGetPath := '/svc/schema/{serviceId}';
  FDataSet.Mode := rmService;
  Chk.IsTrue(FDataSet.LoadSchema('customer.list'), 'loaded');
  Chk.AreEqual('customer.list', FDataSet.ServiceId, 'service id');
  Chk.AreEqual('rows', FDataSet.RootPath, 'root path');
  Chk.AreEqual('id', FDataSet.KeyFields, 'key');
  Chk.AreEqual('customer.save', FDataSet.SaveServiceId, 'save service');
  Chk.AreEqual(1, FDataSet.Params.Count, 'params');
  Chk.AreEqual(3, FDataSet.FieldDefs.Count, 'field defs');
  FDataSet.Open;
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
  Chk.AreEqual('Kim', FDataSet.FieldByName('name').AsString, 'the field by its definition');
end;

// id and age are not nullable: the server numbers the one and has a default for the other
procedure TRestDataSetTests.OpenWithContract;
begin
  FDataSet.FieldDefs.Add('id', ftInteger, 0, True);
  FDataSet.FieldDefs.Add('name', ftWideString, 50, False);
  FDataSet.FieldDefs.Add('age', ftInteger, 0, True);
  FDataSet.Open;
  Chk.IsTrue(FDataSet.FieldByName('id').Required, 'the field is Required');
end;

procedure TRestDataSetTests.Required_OfTheContract_UntouchedIsLeftToTheServer;
begin
  OpenWithContract;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'Park';
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.IsTrue(Pos('POST /customers|{"name":"Park"}', FLog[0]) = 1, 'neither goes: ' + FLog[0]);
  Chk.AreEqual(101, FDataSet.FieldByName('id').AsInteger, 'the number the server gave');
end;

procedure TRestDataSetTests.Required_OfTheContract_ClearedIsRefused;
begin
  OpenWithContract;
  FDataSet.Append;
  FDataSet.FieldByName('age').AsInteger := 3;
  FDataSet.FieldByName('age').Clear;
  Chk.WillRaise(
    procedure
    begin
      FDataSet.Post;
    end, EDatabaseError, 'a NULL would go');
  FDataSet.Cancel;
  FDataSet.First;
  FDataSet.Edit;
  FDataSet.FieldByName('age').Clear;
  Chk.WillRaise(
    procedure
    begin
      FDataSet.Post;
    end, EDatabaseError, 'an old row the same');
end;

procedure TRestDataSetTests.Required_OfTheContract_UntouchedNullInAnOldRow_Goes;
begin
  FDataSet.FieldDefs.Add('id', ftInteger, 0, True);
  FDataSet.FieldDefs.Add('name', ftWideString, 50, False);
  FDataSet.FieldDefs.Add('memo', ftWideString, 50, True);   // the server did not send it
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('name').AsString := 'Choi';
  FDataSet.Post;
  Chk.AreEqual('Choi', FDataSet.FieldByName('name').AsString, 'saved');
end;

procedure TRestDataSetTests.Required_ByTheApplication_IsAsked;
begin
  OpenWithContract;
  FDataSet.FieldByName('name').Required := True;
  FDataSet.Append;
  FDataSet.FieldByName('age').AsInteger := 3;
  Chk.WillRaise(
    procedure
    begin
      FDataSet.Post;
    end, EDatabaseError, 'the name was not given');
end;

procedure TRestDataSetTests.Calc(ADataSet: TDataSet);
begin
  if ADataSet.State = dsInternalCalc then
    ADataSet.FieldByName('double').AsInteger := ADataSet.FieldByName('id').AsInteger * 2
  else
    ADataSet.FieldByName('next').AsInteger := ADataSet.FieldByName('double').AsInteger + 1;
end;

procedure TRestDataSetTests.AddField(AClass: TFieldClass; const AName: string; AKind: TFieldKind; ASize: Integer);
begin
  var Field := AClass.Create(FDataSet);
  Field.FieldName := AName;
  Field.FieldKind := AKind;
  if ASize > 0 then
    Field.Size := ASize;
  Field.DataSet := FDataSet;
end;

procedure TRestDataSetTests.AddCalcFields(AWithPerson: Boolean);
begin
  AddField(TLargeintField, 'id');
  AddField(TIntegerField, 'double', fkInternalCalc);
  AddField(TIntegerField, 'next', fkCalculated);
  if AWithPerson then
  begin
    AddField(TWideStringField, 'name', fkData, 50);
    AddField(TLargeintField, 'age');
  end;
  FDataSet.OnCalcFields := Calc;
end;

function TRestDataSetTests.Seen(const AField: string): string;
begin
  Result := '';
  FDataSet.First;
  while not FDataSet.Eof do
  begin
    Result := Result + FDataSet.FieldByName(AField).AsString + ' ';
    FDataSet.Next;
  end;
end;

procedure TRestDataSetTests.Calc_IsNotSent;
begin
  AddCalcFields(True);
  FDataSet.Open;
  Chk.AreEqual('2 4 ', Seen('double'));
  FDataSet.Delete;
  FDataSet.First;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 31;
  FDataSet.Post;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'Park';
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.AreEqual(3, FLog.Count);
  Chk.IsTrue(FLog[1].Contains('"age":31'), FLog[1]);
  Chk.IsTrue(FLog[2].Contains('"name":"Park"'), FLog[2]);
  Chk.IsFalse(FLog.Text.Contains('double') or FLog.Text.Contains('next'), FLog.Text);
end;

procedure TRestDataSetTests.Calc_IsNotSentToAService;
begin
  AddCalcFields(True);
  FDataSet.ServiceId := 'customer.list';
  FDataSet.UpdateServiceId := 'customer.save';
  FDataSet.InsertServiceId := 'customer.save';
  FDataSet.Open;
  FDataSet.Edit;
  FDataSet.FieldByName('age').AsInteger := 31;
  FDataSet.Post;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'Park';
  FDataSet.Post;
  FLog.Clear;
  FDataSet.ApplyUpdates;
  Chk.IsTrue(FLog.Text.Contains('Park'), FLog.Text);
  Chk.IsFalse(FLog.Text.Contains('double') or FLog.Text.Contains('next'), FLog.Text);
end;

procedure TRestDataSetTests.Calc_AnswerIsInIt;
begin
  AddCalcFields(True);
  FDataSet.Open;
  FDataSet.Append;
  FDataSet.FieldByName('name').AsString := 'Park';
  FDataSet.Post;
  Chk.AreEqual(0, FDataSet.FieldByName('double').AsInteger);
  FDataSet.ApplyUpdates;
  Chk.AreEqual(202, FDataSet.FieldByName('double').AsInteger, 'from the id the backend made');
  Chk.AreEqual(203, FDataSet.FieldByName('next').AsInteger);
end;

procedure TRestDataSetTests.Calc_OfEveryPage;
begin
  AddCalcFields(False);
  FDataSet.SelectEndpoint.Path := '/people';
  FDataSet.Paging := rpOffset;
  FDataSet.PageSize := 2;
  FDataSet.IndexFieldNames := 'double DESC';
  FDataSet.Open;
  Chk.AreEqual('10 8 6 4 2 ', Seen('double'));
  Chk.AreEqual('11 9 7 5 3 ', Seen('next'));
end;

procedure TRestDataSetTests.Calc_OfTheDetail;
begin
  { the rows of another master: the same data set opened again }
  AddCalcFields(False);
  FDataSet.SelectEndpoint.Path := '/people';
  var Master := FDataSet.Params.CreateParam(ftInteger, 'offset', ptInput);
  FDataSet.Params.CreateParam(ftInteger, 'limit', ptInput).AsInteger := 2;
  Master.AsInteger := 0;
  FDataSet.Open;
  Chk.AreEqual('2 4 ', Seen('double'));
  Master.AsInteger := 2;
  FDataSet.Close;
  FDataSet.Open;
  Chk.AreEqual('6 8 ', Seen('double'));
  Chk.AreEqual('7 9 ', Seen('next'));
end;

procedure TRestDataSetTests.Calc_WhenOpenedInTheBackground;
begin
  AddCalcFields(False);
  FDataSet.SelectEndpoint.Path := '/people';
  FDataSet.Paging := rpOffset;
  FDataSet.PageSize := 2;
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  Chk.IsTrue(WaitDone, 'it ends');
  Chk.AreEqual('', FDoneError);
  Chk.AreEqual('2 4 6 8 10 ', Seen('double'));
end;

procedure TRestDataSetTests.Paging_Offset_ReadsAllPages;
begin
  FDataSet.SelectEndpoint.Path := '/people';
  FDataSet.Paging := rpOffset;
  FDataSet.PageSize := 2;
  FDataSet.Open;
  Chk.AreEqual(5, FDataSet.RecordCount, 'all rows');
  Chk.AreEqual(3, FLog.Count, 'pages: 2, 2, 1');
  Chk.IsTrue(Pos('offset=2', FLog[1]) > 0, 'the second: ' + FLog[1]);
  Chk.IsTrue(Pos('limit=2', FLog[1]) > 0, 'its size: ' + FLog[1]);
  FDataSet.Last;
  Chk.AreEqual(5, FDataSet.FieldByName('id').AsInteger, 'the last row');
end;

procedure TRestDataSetTests.Paging_Page_ReadsAllPagesUnderRootPath;
begin
  FDataSet.SelectEndpoint.Path := '/people';
  FDataSet.Params.CreateParam(ftString, 'wrap', ptInput).AsString := '1';
  FDataSet.RootPath := 'items';
  FDataSet.Paging := rpPage;
  FDataSet.PageSize := 2;
  FDataSet.Open;
  Chk.AreEqual(5, FDataSet.RecordCount, 'all rows');
  Chk.IsTrue(Pos('page=3', FLog[2]) > 0, 'the third: ' + FLog[2]);
end;

procedure TRestDataSetTests.Paging_NextLink_FollowsLinksAndStopsAtNone;
begin
  FDataSet.SelectEndpoint.Path := '/chain';
  FDataSet.RootPath := 'rows';
  FDataSet.Paging := rpNextLink;
  FDataSet.NextLinkPath := 'next';
  FDataSet.Open;
  Chk.AreEqual(3, FDataSet.RecordCount, 'rows');
  Chk.AreEqual(3, FLog.Count, 'calls');
  Chk.IsTrue(Pos('GET /chain?n=3', FLog[2]) = 1, 'the last: ' + FLog[2]);
end;

procedure TRestDataSetTests.Paging_MaxPages_Stops;
begin
  FDataSet.SelectEndpoint.Path := '/chain';
  FDataSet.RootPath := 'rows';
  FDataSet.Paging := rpNextLink;
  FDataSet.NextLinkPath := 'next';
  FDataSet.MaxPages := 2;
  FDataSet.Open;
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
end;

procedure TRestDataSetTests.Paging_NextLinkToAnotherHost_Refused;
begin
  FDataSet.SelectEndpoint.Path := '/chain';
  FDataSet.Params.CreateParam(ftString, 'evil', ptInput).AsString := '1';
  FDataSet.RootPath := 'rows';
  FDataSet.Paging := rpNextLink;
  FDataSet.NextLinkPath := 'next';
  Chk.WillRaise(procedure begin FDataSet.Open; end, ERestError, 'another host');
  Chk.AreEqual(1, FLog.Count, 'the sign-in did not go there');
end;

procedure TRestDataSetTests.OpenAsync_OpensWhenTheAnswerIsHere;
begin
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  Chk.IsTrue(FDataSet.Opening, 'under way');
  Chk.IsFalse(FDataSet.Active, 'not open yet');
  Chk.IsTrue(WaitDone, 'done');
  Chk.AreEqual('', FDoneError, 'no error');
  Chk.IsFalse(FDataSet.Opening, 'over');
  Chk.IsTrue(FDataSet.Active, 'open');
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
  Chk.AreEqual('Kim', FDataSet.FieldByName('name').AsString, 'name');
end;

procedure TRestDataSetTests.OpenAsync_Paged_ReadsAllPages;
begin
  FDataSet.SelectEndpoint.Path := '/people';
  FDataSet.Paging := rpOffset;
  FDataSet.PageSize := 2;
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  Chk.IsTrue(WaitDone, 'done');
  Chk.AreEqual(5, FDataSet.RecordCount, 'all rows');
end;

procedure TRestDataSetTests.OpenAsync_Failure_ReportsInOpenDone;
begin
  FDataSet.SelectEndpoint.Path := '/boom';
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  Chk.IsTrue(WaitDone, 'done');
  Chk.IsTrue(FDoneError <> '', 'the reason');
  Chk.IsFalse(FDataSet.Active, 'not open');
  Chk.IsFalse(FDataSet.Opening, 'over');
end;

procedure TRestDataSetTests.OpenAsync_Cancel_DropsTheAnswer;
begin
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  FDataSet.CancelOpen;
  Chk.IsFalse(FDataSet.Opening, 'not under way');
  { the answer comes and is dropped }
  var Stop := GetTickCount64 + 500;
  while GetTickCount64 < Stop do
    CheckSynchronize(10);
  Chk.IsFalse(FDone, 'OnOpenDone not called');
  Chk.IsFalse(FDataSet.Active, 'not open');
  { and an open after it still works }
  FDataSet.OpenAsync;
  Chk.IsTrue(WaitDone, 'done');
  Chk.IsTrue(FDataSet.Active, 'open');
end;

procedure TRestDataSetTests.OpenAsync_DataSetFreed_NothingBreaks;
begin
  var Other := NewDataSet;
  Other.OnOpenDone := OnDone;
  Other.OpenAsync;
  Other.Free;
  var Stop := GetTickCount64 + 500;
  while GetTickCount64 < Stop do
    CheckSynchronize(10);
  Chk.IsFalse(FDone, 'nobody was told');
end;

procedure TRestDataSetTests.OpenAsync_Service_Opens;
begin
  FConnection.ServiceCallPath := '/svc/call';
  FDataSet.Mode := rmService;
  FDataSet.ServiceId := 'customer.list';
  FDataSet.RootPath := 'rows';
  FDataSet.OnOpenDone := OnDone;
  FDataSet.OpenAsync;
  Chk.IsTrue(WaitDone, 'done');
  Chk.AreEqual(2, FDataSet.RecordCount, 'rows');
end;

initialization
  RegisterTest(TRestDataSetTests);

end.
