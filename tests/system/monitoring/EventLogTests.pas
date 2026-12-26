unit EventLogTests;

{ TEventLog and TEventLogMonitor. One record is written, to the Application log, by a source that is not registered -
  so it is also the record whose text cannot be made. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring,
  System.EventLog,
  fpcunit,
  testregistry,
  TestChk,
  MonitoringHelp;
{$ENDREGION}

type
  TEventLogTests = class(TTestCase)
  private
    FMonitor: TEventLogMonitor;
    FReceived: TEventRecord;
    FTrace: TEventTrace;
    procedure Came(ASender: TObject; const ARecord: TEventRecord);
    procedure Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure XPath_Conditions;
    procedure XPath_Quotes;
    procedure Latest_NewestFirst;
    procedure Pages_FollowOneAnother;
    procedure Pages_OldestFirst;
    procedure Period_AndLevels;
    procedure Report_IsReadAndHeard;
    procedure Monitor_FromABookmark;
    procedure MissingLog_Raises;
    procedure Security_NeedsAnAdministrator;
    procedure BadBookmark_Raises;
    procedure Logs_HasTheUsualOnes;
    procedure Monitor_OnAndOff_LeavesNoHandleOrThread;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  Winapi.Windows,
  Winapi.ShlObj;
{$ENDREGION}

const
  SOURCE_NAME = 'Lumi monitoring test';

function Ids(const ARecords: TArray<TEventRecord>): string;
begin
  Result := '';
  for var Item in ARecords do
    Result := Result + Item.RecordId.ToString + ' ';
end;

procedure TEventLogTests.SetUp;
begin
  inherited;
  FTrace := TEventTrace.Create;
  FMonitor := TEventLogMonitor.Create(nil);
  FMonitor.OnRecord := Came;
  FMonitor.OnError := Failed;
end;

procedure TEventLogTests.TearDown;
begin
  FreeAndNil(FMonitor);
  FreeAndNil(FTrace);
  inherited;
end;

procedure TEventLogTests.Came(ASender: TObject; const ARecord: TEventRecord);
begin
  FReceived := ARecord;
  FTrace.Add(ARecord.RecordId.ToString);
end;

procedure TEventLogTests.Failed(ASender: TObject; ACode: Cardinal; const AMessage: string);
begin
  FTrace.Add('error ' + ACode.ToString);
end;

procedure TEventLogTests.XPath_Conditions;
begin
  var Query := TEventQuery.Create('System');
  Chk.AreEqual('*', Query.ToXPath);

  Query.Levels := [elError, elInformation];
  Query.EventIds := [7, 11];
  Query.Sources := ['disk'];
  Chk.AreEqual('*[System[Provider[@Name=''disk''] and (Level=2 or Level=4 or Level=0) and (EventID=7 or EventID=11)]]',
    Query.ToXPath);

  Query := TEventQuery.Create('System');
  Query.Since := TTimeZone.Local.ToLocalTime(EncodeDateTime(2026, 12, 27, 1, 2, 3, 4));
  Chk.AreEqual('*[System[TimeCreated[@SystemTime>=''2026-12-27T01:02:03.004Z'']]]', Query.ToXPath);
end;

procedure TEventLogTests.XPath_Quotes;
begin
  var Query := TEventQuery.Create('Application');
  Query.Sources := ['it''s'];
  Chk.AreEqual('*[System[Provider[@Name="it''s"]]]', Query.ToXPath);
  { it is a condition, and nothing has that name }
  Query.Sources := ['x'' or @Name!=''x'];
  Chk.AreEqual(0, Length(TEventLog.Query(Query).Records));

  Query.Sources := ['a''b"c'];
  Chk.WillRaise(
    procedure
    begin
      Query.ToXPath;
    end, EEventLog);
end;

procedure TEventLogTests.Latest_NewestFirst;
begin
  var Records := TEventLog.Latest('System', 30);
  Chk.AreEqual(30, Length(Records));
  for var I := 0 to High(Records) do
  begin
    Chk.AreEqual('System', Records[I].LogName);
    Chk.IsTrue(Records[I].Source <> '');
    Chk.IsTrue(Records[I].Computer <> '');
    Chk.IsTrue((Records[I].MessageText <> '') or (Records[I].MessageError <> 0));
    if I > 0 then
      Chk.IsTrue(Records[I].RecordId < Records[I - 1].RecordId);
  end;
  Chk.IsTrue(Records[0].TimeCreated <= Now + 1 / 1440);
end;

procedure TEventLogTests.Pages_FollowOneAnother;
begin
  var Query := TEventQuery.Create('System');
  Query.WithMessage := False;
  { nothing new comes between the two }
  Query.UpTo := Now - 1 / 24;
  Query.MaxCount := 20;
  var Whole := Ids(TEventLog.Query(Query).Records);

  Query.MaxCount := 10;
  var First := TEventLog.Query(Query);
  Chk.IsTrue(First.More);
  Query.Bookmark := First.Bookmark;
  Chk.AreEqual(Whole, Ids(First.Records) + Ids(TEventLog.Query(Query).Records));
end;

procedure TEventLogTests.Pages_OldestFirst;
begin
  var Query := TEventQuery.Create('System');
  Query.WithMessage := False;
  Query.NewestFirst := False;
  Query.MaxCount := 150;
  Query.Since := Now - 3;
  Query.UpTo := Now - 1 / 24;
  var Whole := TEventLog.Query(Query).Records;
  Chk.IsTrue(Length(Whole) > 20, Length(Whole).ToString);

  Query.MaxCount := 10;
  var First := TEventLog.Query(Query);
  Query.Bookmark := First.Bookmark;
  var Second := TEventLog.Query(Query);
  Chk.AreEqual(Ids(Copy(Whole, 0, 20)), Ids(First.Records) + Ids(Second.Records));

  { at the end: nothing, and the bookmark stays for the next time }
  Query.MaxCount := 0;
  Query.Bookmark := Second.Bookmark;
  var Rest := TEventLog.Query(Query);
  Chk.IsFalse(Rest.More);
  Query.Bookmark := Rest.Bookmark;
  var Nothing := TEventLog.Query(Query);
  Chk.AreEqual(0, Length(Nothing.Records));
  Chk.AreEqual(Rest.Bookmark, Nothing.Bookmark);
end;

procedure TEventLogTests.Period_AndLevels;
begin
  var Query := TEventQuery.Create('System');
  Query.WithMessage := False;
  Query.Since := Now - 5;
  Query.UpTo := Now - 1;
  Query.Levels := [elInformation];
  var Records := TEventLog.Query(Query).Records;
  Chk.IsTrue(Length(Records) > 0);
  for var Item in Records do
  begin
    Chk.IsTrue(Item.Level = elInformation);
    Chk.IsTrue((Item.TimeCreated >= Query.Since - 1 / 86400) and (Item.TimeCreated <= Query.UpTo + 1 / 86400));
  end;
end;

procedure TEventLogTests.Report_IsReadAndHeard;
begin
  var Query := TEventQuery.Create('Application');
  Query.Sources := [SOURCE_NAME];
  FMonitor.Query := Query;
  FMonitor.EventThread := etWorker;
  FMonitor.Active := True;

  var Text := '시험 기록 ' + GetTickCount64.ToString;
  TEventLog.Report(SOURCE_NAME, Text, erWarning, 77);

  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Count > 0;
    end, 10000, False), 'the monitor did not hear it');
  FMonitor.Active := False;
  Chk.AreEqual(1, FTrace.Count);
  Chk.AreEqual(Text, FReceived.Values[0]);
  Chk.IsTrue(FMonitor.Bookmark <> '');

  Query.EventIds := [77];
  Query.Levels := [elWarning];
  Query.MaxCount := 1;
  var Item := TEventLog.Query(Query).Records[0];
  Chk.AreEqual(Int64(FReceived.RecordId), Int64(Item.RecordId));
  Chk.AreEqual(SOURCE_NAME, Item.Source);
  Chk.AreEqual(77, Item.EventId);
  Chk.IsTrue(Item.Level = elWarning);
  Chk.IsTrue(Abs(Item.TimeCreated - Now) < 1 / 1440, DateTimeToStr(Item.TimeCreated));
  { no source, no text of its own: it says so and has the values }
  Chk.AreEqual('', Item.MessageText);
  Chk.IsTrue(Item.MessageError <> 0);
  Chk.AreEqual(Text, Item.Text);
end;

procedure TEventLogTests.Monitor_FromABookmark;
begin
  { the records after an old one come as if they were new }
  var Query := TEventQuery.Create('System');
  Query.WithMessage := False;
  Query.UpTo := Now - 1 / 24;
  Query.MaxCount := 11;
  var Page := TEventLog.Query(Query);
  var Newer := Ids(Copy(Page.Records, 0, 10));

  FMonitor.Query := Query;
  FMonitor.StartBookmark := Page.Bookmark;
  FMonitor.Active := True;
  Chk.IsTrue(WaitUntil(
    function: Boolean
    begin
      Result := FTrace.Count >= 10;
    end), FTrace.Text);

  var Backwards := '';
  for var Line in FTrace.Text.Split(['|']) do
    Backwards := Line + ' ' + Backwards;
  Chk.AreEqual(Newer, Backwards);
end;

procedure TEventLogTests.MissingLog_Raises;
begin
  try
    TEventLog.Latest('Lumi no such log');
    Fail('no exception');
  except
    on E: EEventLog do
    begin
      Chk.AreEqual(15007, E.ErrorCode);
      Chk.Contains(E.Message, 'Lumi no such log');
    end;
  end;

  FMonitor.Query := TEventQuery.Create('Lumi no such log');
  Chk.WillRaise(
    procedure
    begin
      FMonitor.Active := True;
    end, EEventLog);
end;

procedure TEventLogTests.Security_NeedsAnAdministrator;
begin
  if IsUserAnAdmin then
    Exit;

  try
    TEventLog.Latest('Security', 1);
    Fail('no exception');
  except
    on E: EEventLog do
      Chk.AreEqual(5, E.ErrorCode);
  end;
end;

procedure TEventLogTests.BadBookmark_Raises;
begin
  var Query := TEventQuery.Create('System');
  Query.Bookmark := 'not a bookmark';
  Chk.WillRaise(
    procedure
    begin
      TEventLog.Query(Query);
    end, EEventLog);
end;

procedure TEventLogTests.Logs_HasTheUsualOnes;
begin
  var Names := '|' + string.Join('|', TEventLog.Logs) + '|';
  Chk.Contains(Names, '|Application|');
  Chk.Contains(Names, '|System|');
end;

procedure TEventLogTests.Monitor_OnAndOff_LeavesNoHandleOrThread;
begin
  var Handles := 0;
  var Threads := 0;
  for var I := 1 to 60 do
  begin
    FMonitor.Active := True;
    FMonitor.Active := False;
    if I = 10 then
    begin
      Handles := HandleCount;
      Threads := ThreadCount;
    end;
  end;
  Chk.IsTrue(HandleCount <= Handles + 10, Format('handles %d, then %d', [Handles, HandleCount]));
  Chk.IsTrue(ThreadCount <= Threads + 4, Format('threads %d, then %d', [Threads, ThreadCount]));
end;

initialization
  RegisterTest(TEventLogTests);

end.
