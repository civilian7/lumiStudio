unit ApiClientWindowTests;

{ The API client's window (source\Experts\APIClient) against a server inside the test (127.0.0.1 only): a folder with
  everything a request can have, sent, run and changed by the window's own commands, by clicks and by keys. }

interface

uses
  System.SysUtils, System.Classes, fpcunit, testregistry, Vcl.Forms, IdeApiClientPages, IdeApiClientWindow;

type
  TApiClientWindowTests = class(TTestCase)
  strict private
    FFolder: string;
    FWindow: TApiClientWindow;
    procedure Pump;
    procedure TypeKeys(const AText: string);
    { the page's request came back within five seconds }
    function Answered(APage: TApiPage): Boolean;
    procedure Check(const AName: string; AOk: Boolean; const ADetail: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RequestsSentRunAndKept;
    procedure ClosedWhileSending;
    procedure TitleSaysTheFileAndTheChange;
  end;

implementation

uses
  Winapi.Windows, Winapi.Messages, System.IOUtils, System.Diagnostics, Net.Http.Server, Net.Http.Exchange,
  Net.ApiClient.Model;

procedure TApiClientWindowTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-api-window-' + TGUID.NewGuid.ToString);
  ForceDirectories(FFolder);
  FWindow := TApiClientWindow.Create(nil);
  { not the user's history }
  FWindow.View.History.FileName := TPath.Combine(FFolder, 'api-history.jsonl');
  FWindow.View.OnConfirm := function(const AText: string): Boolean begin Result := True end;
  FWindow.Show;
  Pump;
end;

procedure TApiClientWindowTests.TearDown;
begin
  FWindow.Free;
  CheckSynchronize;
  TDirectory.Delete(FFolder, True);
end;

procedure TApiClientWindowTests.Pump;
begin
  for var Round := 1 to 3 do
    Application.ProcessMessages;
end;

procedure TApiClientWindowTests.TypeKeys(const AText: string);
begin
  for var Ch in AText do
  begin
    SendMessage(FWindow.Handle, WM_KEYDOWN, Lo(VkKeyScan(Ch)), 1);
    SendMessage(FWindow.Handle, WM_CHAR, WPARAM(Ord(Ch)), 1);
  end;
end;

function TApiClientWindowTests.Answered(APage: TApiPage): Boolean;
begin
  var Watch := TStopwatch.StartNew;
  while APage.IsSending and (Watch.ElapsedMilliseconds < 5000) do
  begin
    CheckSynchronize(10);
    Application.ProcessMessages;
  end;
  Pump;
  Result := not APage.IsSending;
end;

procedure TApiClientWindowTests.Check(const AName: string; AOk: Boolean; const ADetail: string);
begin
  AssertTrue(AName + ': ' + ADetail, AOk);
end;

procedure TApiClientWindowTests.RequestsSentRunAndKept;
begin
  var View := FWindow.View;
  Check('a new collection', (View.Collection.Items.Count = 1) and (View.PageCount = 1), IntToStr(View.PageCount));

  { not the user's history }
  View.History.FileName := TPath.Combine(FFolder, 'api-history.jsonl');
  var Server := autofree THttpServer.Create;
  Server.Router.Add('*', '/items', procedure(AContext: THttpContext)
    begin
      AContext.Reply.Headers['Set-Cookie'] := 'sid=s1; Path=/';
      AContext.Reply.Json('{"id":42,"token":"t-1","items":[{"name":"first","price":1.10},{"name":"second","price":20}]}');
    end);
  Server.Router.Get('/items/42', procedure(AContext: THttpContext)
    begin
      AContext.Reply.Json('{"name":"first","auth":"' + AContext.Request.Header('Authorization') + '"}');
    end);
  Server.Router.Get('/slow', procedure(AContext: THttpContext)
    begin
      Sleep(1500);
      AContext.Reply.Json('{}');
    end);
  if not Server.Start('127.0.0.1', 0).Ok then
    Fail('the test server');

  var Items := TApiCollection.Create;
  Items.Name := 'Shop';
  Items.Variables := [TApiKeyValue.Create('base', 'http://127.0.0.1:' + IntToStr(Server.Port))];
  Items.Auth.Kind := aakBearer;
  Items.Auth.Token := 'literal-token';
  var Orders := Items.Root.AddFolder('Orders');
  var First := Orders.AddRequest('Create', 'POST', '{{base}}/items');
  First.Headers := [TApiKeyValue.Create('Accept', 'application/json'), TApiKeyValue.Create('X-Off', '1', False)];
  First.Body.Kind := abkJson;
  First.Body.Text := '{"name":"first","price":{{price}}}';
  First.Checks := [TApiCheck.Create(acsStatus, '', actEqual, '200'), TApiCheck.Create(acsJson, 'items[0].name', actEqual, 'first'),
    TApiCheck.Create(acsJson, 'items[1].price', actAtMost, '10')];
  var Capture := Default(TApiCapture);
  Capture.Enabled := True;
  Capture.Name := 'id';
  Capture.Path := 'id';
  First.Captures := [Capture];
  var Second := Orders.AddRequest('Read', 'GET', '{{base}}/items/{{id}}');
  View.TakeCollection(Items);
  Pump;

  View.SelectItem(First, True);
  var Page := View.ActivePage as TApiRequestPage;
  View.SendOrCancel;
  var Came := Answered(Page) and (View.LastResponse <> nil) and (View.LastResponse.StatusCode = 200) and
    (Page.Outcome.FailureCount = 1) and Page.Response.Body.Text.Contains('"price": 1.10');
  Check('a request sent', Came, Page.Response.StatusLabel.Caption);
  Page.Response.Tabs.TabIndex := 4;
  Page.RequestTabs.TabIndex := 2;
  Page.RequestTabs.TabIndex := 4;
  Page.RequestTabs.TabIndex := 6;

  { the selection takes the tab over until it is put to use; the answer of the first stays }
  View.SelectItem(Second);
  View.SelectItem(Items.Root);
  View.SelectItem(Second);
  View.SendOrCancel;
  Answered(View.ActivePage);
  Check('a value taken out of an answer', (View.LastResponse <> nil) and
    (View.LastResponse.BodyText = '{"name":"first","auth":"Bearer literal-token"}') and (Page.Outcome <> nil),
    'tabs=' + IntToStr(View.PageCount));

  View.SelectItem(Orders);
  View.RunSelected;
  var RunPage := View.ActivePage as TApiRunPage;
  Answered(RunPage);
  Check('a folder run', (RunPage.Outcomes.Count = 2) and not RunPage.Outcomes[0].Passed and
    RunPage.Outcomes[1].Passed, IntToStr(RunPage.Outcomes.Count));

  { the tree: copied, moved, renamed by its editor's event, deleted }
  View.SelectItem(First);
  View.DuplicateSelected;
  var Copied := (Orders.Items.Count = 3) and (Orders.Items[1].Method = 'POST') and (Orders.Items[1] <> First);
  View.MoveSelected(True);
  var Moved := Orders.Items[1] = Second;
  View.Tree.SelectedNode.Text := 'Renamed';
  View.Tree.OnNodeEdited(View.Tree.SelectedNode);
  var Renamed := Orders.Items[2].Name = 'Renamed';
  View.DeleteSelected;
  Check('the tree', Copied and Moved and Renamed and (Orders.Items.Count = 2) and (First.Parent = Orders),
    Format('copied=%s moved=%s renamed=%s', [BoolToStr(Copied, True), BoolToStr(Moved, True), BoolToStr(Renamed, True)]));

  { by the keys: a row typed into the table, Enter in the address, Esc while it is sent }
  View.SelectItem(Second);
  Page := View.ActivePage as TApiRequestPage;
  Page.RequestTabs.TabIndex := 0;
  Page.Query.Grid.SetFocus;
  Page.Query.Grid.Col := 1;
  Pump;
  { the letter that opens the cell's editor is posted to it: the next one waits for it, as at a keyboard }
  TypeKeys('p');
  Pump;
  TypeKeys('age');
  SendMessage(FWindow.Handle, WM_KEYDOWN, VK_TAB, 1);
  TypeKeys('2');
  Pump;
  var Typed := Page.Query.Pairs;
  var RowTyped := (Length(Typed) = 1) and (Typed[0].Name = 'page') and (Typed[0].Value = '2') and Typed[0].Enabled and
    (Page.Query.Grid.RowCount = 2);
  Page.UrlEdit.SetFocus;
  Page.UrlEdit.Text := '{{base}}/slow?from=a%20b';
  SendMessage(FWindow.Handle, WM_KEYDOWN, VK_RETURN, 1);
  var Entered := Page.IsSending and (Page.UrlEdit.Text = '{{base}}/slow') and (Length(Second.Query) = 2) and
    (Second.Query[1].Value = 'a b');
  SendMessage(FWindow.Handle, WM_KEYDOWN, VK_ESCAPE, 1);
  Answered(Page);
  Check('the keys', RowTyped and Entered and (Page.Outcome <> nil) and (Page.Outcome.Response.Error <> '') and
    (Page.Outcome.Response.ElapsedMs < 1400), Format('row=%s (%d) entered=%s %s', [BoolToStr(RowTyped, True), Length(Typed),
    BoolToStr(Entered, True), Page.Response.StatusLabel.Caption]));

  View.SelectItem(Items.Root, True);
  (View.ActivePage as TApiCollectionPage).Tabs.TabIndex := 1;
  (View.ActivePage as TApiCollectionPage).Tabs.TabIndex := 2;
  View.Envs.Add('dev');
  View.Envs.SetVariables('dev', [TApiKeyValue.Create('price', '5'), TApiKeyValue.Create('pw', 'env-secret')]);
  View.EnvironmentsChanged('dev');
  View.EditEnvironments;

  View.ImportCurl('curl -X PUT "' + Items.Variables[0].Value + '/items?a=1" -H "Accept: text/plain" -d x=1');
  Check('curl', (View.ActivePage.Item.Method = 'PUT') and (Length(View.ActivePage.Item.Query) = 1) and
    (View.ActivePage.Item.Parent = Items.Root), View.ActivePage.Item.Url);

  var FileName := TPath.Combine(FFolder, 'api-check' + API_EXT);
  View.SaveFile(FileName);
  var Saved := TFile.Exists(FileName) and not View.Modified and not TFile.ReadAllText(FileName).Contains('literal-token');
  View.OpenFile(FileName);
  Check('saved and opened', Saved and (View.Collection.Auth.Token = 'literal-token') and
    (Length(View.Collection.AllRequests) = 3) and View.Envs.Has('dev') and not View.Modified, FileName);

  View.LeftTabs.TabIndex := 1;
  var Kept := View.HistoryTree.RootNodes.Count;
  var Hidden := not TFile.ReadAllText(View.History.FileName).Contains('literal-token');
  if Kept > 0 then
    View.HistoryTree.OnNodeDblClick(View.HistoryTree.RootNodes[0]);
  { a run is not kept, the three sent alone are }
  Check('the history', (Kept = 3) and Hidden and (Length(View.Collection.AllRequests) = 4),
    Format('%d entries, hidden=%s', [Kept, BoolToStr(Hidden, True)]));
  View.LeftTabs.TabIndex := 0;

  var Postman := TPath.Combine(FFolder, 'postman.json');
  TFile.WriteAllText(Postman, '{"info":{"name":"Imported","schema":"https://schema.getpostman.com/json/collection/v2.1.0/collection.json"},' +
    '"item":[{"name":"F","item":[{"name":"R","request":{"method":"DELETE","url":{"raw":"{{base}}/x?y=1"}}}]}]}');
  var Imported := View.ImportFile(Postman) and (View.Collection.Name = 'Imported') and (View.PageCount = 1) and
    (View.ActivePage.Item.Method = 'DELETE') and View.Modified and (View.FileName = '');
  TFile.WriteAllText(Postman, '{"some":"thing"}');
  Check('a file imported', Imported and not View.ImportFile(Postman) and (View.Collection.Name = 'Imported'),
    View.Collection.Name);
  Server.Stop;
end;

{ its thread ends with the window }
procedure TApiClientWindowTests.ClosedWhileSending;
begin
  var Server := autofree THttpServer.Create;
  Server.Router.Get('/slow', procedure(AContext: THttpContext)
    begin
      Sleep(1500);
      AContext.Reply.Json('{}');
    end);
  AssertTrue('the test server', Server.Start('127.0.0.1', 0).Ok);
  FWindow.View.ImportCurl('curl http://127.0.0.1:' + IntToStr(Server.Port) + '/slow');
  FWindow.View.SendOrCancel;
  var Sending := FWindow.View.ActivePage.IsSending;
  var Watch := TStopwatch.StartNew;
  FreeAndNil(FWindow);
  Check('closed', Sending and (Watch.ElapsedMilliseconds < 1400), IntToStr(Watch.ElapsedMilliseconds) + ' ms');
  Server.Stop;
end;

procedure TApiClientWindowTests.TitleSaysTheFileAndTheChange;
begin
  var FileName := TPath.Combine(FFolder, 'shop' + API_EXT);
  FWindow.View.SaveFile(FileName);
  FWindow.OpenCollection(FileName);
  Check('saved', FWindow.Caption.StartsWith('shop' + API_EXT + ' - '), FWindow.Caption);
  FWindow.View.AddRequest;
  Check('changed', FWindow.Caption.StartsWith('shop' + API_EXT + ' * - '), FWindow.Caption);
  FWindow.Save;
  Check('saved again', FWindow.Caption.StartsWith('shop' + API_EXT + ' - '), FWindow.Caption);
end;

initialization
  RegisterTest(TApiClientWindowTests);

end.
