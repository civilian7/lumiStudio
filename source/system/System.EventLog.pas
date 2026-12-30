/// <summary>
///   Reads Windows event logs by condition, waits for new records and writes the app's records.
/// </summary>
/// <remarks>
///   <code>
///   var Query := TEventQuery.Create('System');
///   Query.Levels := [elCritical, elError];
///   Query.Since := Now - 1;
///   for var Item in TEventLog.Query(Query).Records do
///     Memo1.Lines.Add(DateTimeToStr(Item.TimeCreated) + ' ' + Item.Source + ': ' + Item.Text);
///   </code>
///   <para>Only administrators read the <c>Security</c> log. If it cannot be read, <see cref="EEventLog"/> is raised
///   rather than an empty list (<c>ErrorCode</c> 5).</para>
///   <para>Records without text. A record holds only values; the text comes from the resources of the program
///   that wrote it. If the program was removed or never registered its source, the text cannot be made. Even then
///   <c>Values</c> has the values and <c>MessageError</c> has the reason.</para>
/// </remarks>
unit System.EventLog;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when an event log cannot be read or written. <c>ErrorCode</c> is the Windows error code.</summary>
  EEventLog = class(EOSError);

  /// <summary>Level. A record with no level (0) is treated as information, like Event Viewer does.</summary>
  TEventLevel = (elCritical, elError, elWarning, elInformation, elVerbose);
  TEventLevels = set of TEventLevel;

  /// <summary>Kind of record to write.</summary>
  TEventReportKind = (erInformation, erWarning, erError);

  /// <summary>Read conditions. Empty ones do not filter.</summary>
  TEventQuery = record
    /// <summary>Name of the log: <c>Application</c>, <c>System</c>, <c>Security</c> or a name from <see cref="TEventLog.Logs"/>.</summary>
    LogName: string;
    /// <summary>Names of sources (programs that wrote records).</summary>
    Sources: TArray<string>;
    Levels: TEventLevels;
    /// <summary>From this time and to this time (this PC's time). 0 does not filter.</summary>
    Since: TDateTime;
    UpTo: TDateTime;
    EventIds: TArray<Integer>;
    /// <summary>Number to read at once. 0 means all.</summary>
    MaxCount: Integer;
    /// <summary>Newest first. If False, oldest first.</summary>
    NewestFirst: Boolean;
    /// <summary>Where to continue: a previously received <see cref="TEventPage.Bookmark"/>. Empty starts from the beginning.</summary>
    Bookmark: string;
    /// <summary>Also make the text. If the text is not needed, False is much faster.</summary>
    WithMessage: Boolean;

    /// <summary>100 from the newest, with text.</summary>
    class function Create(const ALogName: string): TEventQuery; static;
    /// <summary>The conditions as XPath to pass to Windows.</summary>
    /// <exception cref="EEventLog">A source name has both single and double quotes and cannot be written</exception>
    function ToXPath: string;
  end;

  /// <summary>One record.</summary>
  TEventRecord = record
    /// <summary>Number within the log. Counting restarts at 1 when the log is cleared.</summary>
    RecordId: UInt64;
    LogName: string;
    Source: string;
    EventId: Integer;
    Level: TEventLevel;
    /// <summary>Time recorded (this PC's time).</summary>
    TimeCreated: TDateTime;
    Computer: string;
    /// <summary>SID of the user who wrote the record. Empty string if none.</summary>
    UserSid: string;
    /// <summary>Process and thread that wrote the record. 0 if not written.</summary>
    ProcessId: Cardinal;
    ThreadId: Cardinal;
    /// <summary>Text. Empty string if it could not be made, with the reason in <c>MessageError</c>.</summary>
    MessageText: string;
    /// <summary>Windows error code of why the text could not be made. 0 if made or not requested.</summary>
    MessageError: Cardinal;
    /// <summary>Values in the record.</summary>
    Values: TArray<string>;

    /// <summary>Text to show: the values joined if there is no text.</summary>
    function Text: string;
  end;

  /// <summary>Result of one read.</summary>
  TEventPage = record
    Records: TArray<TEventRecord>;
    /// <summary>Position of the last record read. Put it in the same conditions to read from the next one. If nothing was
///   read, what the conditions had.</summary>
    Bookmark: string;
    /// <summary>True if there may be more: stopped because <c>MaxCount</c> was filled.</summary>
    More: Boolean;
  end;

  /// <summary>Reading and writing event logs.</summary>
  TEventLog = class
  public
    /// <summary>Reads the records matching the conditions.</summary>
    class function Query(const AQuery: TEventQuery): TEventPage; static;
    /// <summary>Some of the newest records of a log.</summary>
    class function Latest(const ALogName: string; ACount: Integer = 100): TArray<TEventRecord>; static;
    /// <summary>Names of the logs of this PC.</summary>
    class function Logs: TArray<string>; static;

    /// <summary>Writes one record. Administrator rights are not needed.</summary>
    /// <param name="ASource">Source name. If not registered, the record goes to the <c>Application</c> log, and Event Viewer shows the text with a note that the description cannot be found.</param>
    /// <remarks>Registering a source needs administrator rights and stays on the PC, so it is the installer's job. It is not done here.</remarks>
    class procedure Report(const ASource, AText: string; AKind: TEventReportKind = erInformation; AEventId: Word = 0;
      ACategory: Word = 0); static;
  end;

  TEventRecordEvent = procedure(Sender: TObject; const ARecord: TEventRecord) of object;

  /// <summary>Reports new records matching the conditions.</summary>
  /// <remarks>
  ///   <para>Only records after turning on arrive. To also receive those from while the app was off, save
  ///   <c>Bookmark</c> in <c>OnRecord</c> and put it in <c>StartBookmark</c> next time. If records were deleted in
  ///   between and some are missing, <c>OnError</c> reports it and the remaining ones arrive.</para>
  ///   <para>The conditions' <c>MaxCount</c>, <c>NewestFirst</c> and <c>Bookmark</c> are not used.</para>
  /// </remarks>
  TEventLogMonitor = class(TSystemMonitor)
  strict private
    FBookmark: string;
    FQuery: TEventQuery;
    FStartBookmark: string;

    FOnRecord: TEventRecordEvent;
    procedure SetQuery(const AValue: TEventQuery);
    procedure SetStartBookmark(const AValue: string);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoRecord(const ARecord: TEventRecord; const ABookmark: string);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Position of the last record reported.</summary>
    property Bookmark: string read FBookmark;
    /// <summary>Conditions to receive. Changing them while on turns it on again.</summary>
    property Query: TEventQuery read FQuery write SetQuery;
    /// <summary>When turned on, receives from the record after this position. If empty, records after turning on.</summary>
    property StartBookmark: string read FStartBookmark write SetStartBookmark;
  published
    /// <summary>For each new record.</summary>
    property OnRecord: TEventRecordEvent read FOnRecord write FOnRecord;
  end;

resourcestring
  SEventLogReadFailed = '이벤트 기록 "%s": %s';
  SEventLogDenied = '이벤트 기록 "%s": 읽을 권한이 없습니다. 관리자로 실행해야 할 수 있습니다.';
  SEventLogBadSource = '원본 이름에 작은따옴표와 큰따옴표가 함께 있어 조건으로 쓸 수 없습니다: %s';
  SEventLogBadBookmark = '이벤트 기록의 북마크가 올바르지 않습니다.';
  SEventLogMissed = '이벤트 기록 "%s": 기록이 지워져 일부를 받지 못했습니다.';
  SEventLogLost = '이벤트 기록 "%s": 구독이 끊겨 다시 연결합니다: %s';
  SEventLogWriteFailed = '이벤트 기록을 쓰지 못했습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Generics.Collections,
  System.Lang,
  Winapi.Windows,
  Win32.Foundation,
  Win32.Security.Authorization,
  Win32.System.EventLog;
{$ENDREGION}

const
  BATCH_SIZE = 64;
  RECONNECT_MS = 5000;

  { 받는 쪽이 밀리면 Windows 쪽에 두고 기다린다 }
  MAX_PENDING = 1000;

type
  { EvtRender 가 채우는 값들 }
  PEventValues = ^TEventValues;
  TEventValues = array[0..$FFFF] of EVT_VARIANT;

  { 기록의 핸들을 레코드로 바꾼다. 원본마다의 글 자원을 들고 있는다. }
  TEventReader = class
  strict private
    FBuffer: TBytes;
    FPublishers: TDictionary<string, EVT_HANDLE>;
    FSystemContext: EVT_HANDLE;
    FUserContext: EVT_HANDLE;
    procedure FillMessage(AEvent: EVT_HANDLE; var ARecord: TEventRecord);
    function  PublisherOf(const ASource: string): EVT_HANDLE;
    { 값의 수를 돌려준다. 값은 FBuffer 에 있다. }
    function  Render(AContext, AEvent: EVT_HANDLE): Integer;
  public
    constructor Create;
    destructor Destroy; override;

    function  Convert(AEvent: EVT_HANDLE; AWithMessage: Boolean): TEventRecord;
  end;

  TEventLogSession = class(TMonitorSession)
  strict private
    FBookmark: EVT_HANDLE;
    FHasBookmark: Boolean;
    FLogName: string;
    FMonitor: TEventLogMonitor;
    FReader: TEventReader;
    FSignal: THandle;
    FStartBookmark: string;
    FSubscription: EVT_HANDLE;
    FWithMessage: Boolean;
    FXPath: string;
    procedure CloseSubscription;
    procedure Drain;
    procedure Lost(ACode: Cardinal);
    procedure PostMissed(ACode: Cardinal);
    procedure PostRecord(const ARecord: TEventRecord; const ABookmark: string);
    { Windows 오류 코드. 0 이면 됐다. }
    function  Subscribe(AStrict: Boolean): Cardinal;
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TEventLogMonitor);
  end;

procedure RaiseEventLog(const AText: string; ACode: Cardinal);
begin
  var Error := EEventLog.Create(AText);
  Error.ErrorCode := ACode;
  raise Error;
end;

procedure RaiseLog(const ALogName: string; ACode: Cardinal);
begin
  if ACode = ERROR_ACCESS_DENIED then
    RaiseEventLog(SRes(@SEventLogDenied, [ALogName]), ACode);
  RaiseEventLog(SRes(@SEventLogReadFailed, [ALogName, SysErrorMessage(ACode)]), ACode);
end;

{ 기록이 지워져 북마크의 자리가 없다 }
function IsMissing(ACode: Cardinal): Boolean;
begin
  Result := (ACode = ERROR_EVT_QUERY_RESULT_STALE) or (ACode = ERROR_EVT_QUERY_RESULT_INVALID_POSITION) or
    (ACode = ERROR_NOT_FOUND);
end;

function OpenBookmark(const AText: string): EVT_HANDLE;
begin
  var Source: PWideChar := nil;
  if AText <> '' then
    Source := PWideChar(AText);

  Result := EvtCreateBookmark(Source);
  if Result = 0 then
    RaiseEventLog(SRes(@SEventLogBadBookmark), GetLastError);
end;

function BookmarkText(ABookmark: EVT_HANDLE): string;
begin
  var Buffer: array[0..2047] of WideChar;
  var Used: Cardinal := 0;
  var Ignored: Cardinal := 0;
  if EvtRender(0, ABookmark, Cardinal(EvtRenderBookmark), SizeOf(Buffer), @Buffer[0], Used, Ignored) then
    Exit(PWideChar(@Buffer[0]));

  if GetLastError <> ERROR_INSUFFICIENT_BUFFER then
    RaiseLastOSError;
  var Large: TBytes;
  SetLength(Large, Used);
  if not EvtRender(0, ABookmark, Cardinal(EvtRenderBookmark), Used, @Large[0], Used, Ignored) then
    RaiseLastOSError;
  Result := PWideChar(@Large[0]);
end;

function UtcOf(AFileTime: UInt64): TDateTime;
begin
  { 1601-01-01 부터 100ns 단위 }
  Result := EncodeDate(1601, 1, 1) + AFileTime / 864000000000.0;
end;

function SidText(ASid: PSID): string;
begin
  Result := '';
  if ASid = nil then
    Exit;

  var Text: PWideChar := nil;
  if ConvertSidToStringSidW(ASid, Text) then
  begin
    Result := Text;
    LocalFree(HLOCAL(Text));
  end;
end;

function HexText(AData: PByte; ASize: Integer): string;
const
  Digits: array[0..15] of Char = '0123456789ABCDEF';
begin
  SetLength(Result, ASize * 2);
  for var I := 0 to ASize - 1 do
  begin
    Result[I * 2 + 1] := Digits[AData[I] shr 4];
    Result[I * 2 + 2] := Digits[AData[I] and 15];
  end;
end;

function ValueText(const AValue: EVT_VARIANT): string;
begin
  Result := '';
  var Kind := AValue.&Type;

  { 배열은 문자열만 푼다. 다른 배열을 담는 기록은 드물다. }
  if Kind and 128 <> 0 then
  begin
    if Kind and 127 <> Cardinal(EvtVarTypeString) then
      Exit;
    var Item: ^PWideChar := Pointer(AValue.StringArr);
    for var I := 1 to Integer(AValue.Count) do
    begin
      if I > 1 then
        Result := Result + ', ';
      Result := Result + string(Item^);
      Inc(Item);
    end;
    Exit;
  end;

  case Kind of
    Cardinal(EvtVarTypeString), Cardinal(EvtVarTypeEvtXml): Result := string(AValue.StringVal);
    Cardinal(EvtVarTypeAnsiString): Result := string(AnsiString(PAnsiChar(AValue.AnsiStringVal)));
    Cardinal(EvtVarTypeSByte): Result := IntToStr(AValue.SByteVal);
    Cardinal(EvtVarTypeByte): Result := IntToStr(AValue.ByteVal);
    Cardinal(EvtVarTypeInt16): Result := IntToStr(AValue.Int16Val);
    Cardinal(EvtVarTypeUInt16): Result := IntToStr(AValue.UInt16Val);
    Cardinal(EvtVarTypeInt32): Result := IntToStr(AValue.Int32Val);
    Cardinal(EvtVarTypeUInt32): Result := UIntToStr(AValue.UInt32Val);
    Cardinal(EvtVarTypeInt64): Result := IntToStr(AValue.Int64Val);
    Cardinal(EvtVarTypeUInt64), Cardinal(EvtVarTypeSizeT): Result := UIntToStr(AValue.UInt64Val);
    Cardinal(EvtVarTypeSingle): Result := FloatToStr(AValue.SingleVal);
    Cardinal(EvtVarTypeDouble): Result := FloatToStr(AValue.DoubleVal);
    Cardinal(EvtVarTypeBoolean): Result := if AValue.UInt32Val <> 0 then 'true' else 'false';
    Cardinal(EvtVarTypeBinary): Result := HexText(PByte(AValue.BinaryVal), AValue.Count);
    Cardinal(EvtVarTypeGuid):
      if AValue.GuidVal <> nil then
        Result := GUIDToString(PGUID(AValue.GuidVal)^);
    Cardinal(EvtVarTypeFileTime): Result := DateToISO8601(UtcOf(AValue.FileTimeVal), True);
    Cardinal(EvtVarTypeSid): Result := SidText(AValue.SidVal);
    Cardinal(EvtVarTypeHexInt32): Result := '0x' + IntToHex(AValue.UInt32Val, 1);
    Cardinal(EvtVarTypeHexInt64): Result := '0x' + IntToHex(Int64(AValue.UInt64Val), 1);
    Cardinal(EvtVarTypeSysTime):
      if AValue.SysTimeVal <> nil then
        Result := DateToISO8601(SystemTimeToDateTime(PSystemTime(AValue.SysTimeVal)^), True);
  end;
end;

function LevelOf(AValue: Byte): TEventLevel;
begin
  case AValue of
    1: Result := elCritical;
    2: Result := elError;
    3: Result := elWarning;
    0, 4: Result := elInformation;
  else
    Result := elVerbose;
  end;
end;

{ XPath 1.0 의 문자열에는 따옴표를 적는 방법이 없다: 들어 있지 않은 쪽의 따옴표로 감싼다 }
function XPathText(const AText: string): string;
begin
  if Pos('''', AText) = 0 then
    Exit('''' + AText + '''');
  if Pos('"', AText) = 0 then
    Exit('"' + AText + '"');
  RaiseEventLog(SRes(@SEventLogBadSource, [AText]), ERROR_INVALID_PARAMETER);
end;

function XPathTime(ATime: TDateTime): string;
begin
  Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz"Z"', TTimeZone.Local.ToUniversalTime(ATime));
end;

{$REGION 'TEventQuery'}
class function TEventQuery.Create(const ALogName: string): TEventQuery;
begin
  Result := Default(TEventQuery);
  Result.LogName := ALogName;
  Result.MaxCount := 100;
  Result.NewestFirst := True;
  Result.WithMessage := True;
end;

function TEventQuery.ToXPath: string;
const
  LevelTests: array[TEventLevel] of string = ('Level=1', 'Level=2', 'Level=3', 'Level=4 or Level=0', 'Level=5');
begin
  var Tests: TArray<string> := nil;

  var Names: TArray<string> := nil;
  for var Source in Sources do
    Names := Names + ['@Name=' + XPathText(Source)];
  if Names <> nil then
    Tests := Tests + ['Provider[' + string.Join(' or ', Names) + ']'];

  var LevelList: TArray<string> := nil;
  for var Level in Levels do
    LevelList := LevelList + [LevelTests[Level]];
  if LevelList <> nil then
    Tests := Tests + ['(' + string.Join(' or ', LevelList) + ')'];

  var Ids: TArray<string> := nil;
  for var EventId in EventIds do
    Ids := Ids + ['EventID=' + EventId.ToString];
  if Ids <> nil then
    Tests := Tests + ['(' + string.Join(' or ', Ids) + ')'];

  var Times: TArray<string> := nil;
  if Since <> 0 then
    Times := Times + ['@SystemTime>=''' + XPathTime(Since) + ''''];
  if UpTo <> 0 then
    Times := Times + ['@SystemTime<=''' + XPathTime(UpTo) + ''''];
  if Times <> nil then
    Tests := Tests + ['TimeCreated[' + string.Join(' and ', Times) + ']'];

  if Tests = nil then
    Exit('*');
  Result := '*[System[' + string.Join(' and ', Tests) + ']]';
end;
{$ENDREGION}

{$REGION 'TEventRecord'}
function TEventRecord.Text: string;
begin
  Result := MessageText;
  if Result = '' then
    Result := string.Join(' ', Values).Trim;
end;
{$ENDREGION}

{$REGION 'TEventReader'}
constructor TEventReader.Create;
begin
  inherited;
  FPublishers := TDictionary<string, EVT_HANDLE>.Create;
  SetLength(FBuffer, 16 * 1024);

  FSystemContext := EvtCreateRenderContext(0, nil, Cardinal(EvtRenderContextSystem));
  if FSystemContext = 0 then
    RaiseLastOSError;
  FUserContext := EvtCreateRenderContext(0, nil, Cardinal(EvtRenderContextUser));
  if FUserContext = 0 then
    RaiseLastOSError;
end;

destructor TEventReader.Destroy;
begin
  if FPublishers <> nil then
  begin
    for var Publisher in FPublishers.Values do
    begin
      if Publisher <> 0 then
        EvtClose(Publisher);
    end;
  end;
  FPublishers.Free;

  if FUserContext <> 0 then
    EvtClose(FUserContext);
  if FSystemContext <> 0 then
    EvtClose(FSystemContext);
  inherited;
end;

function TEventReader.Convert(AEvent: EVT_HANDLE; AWithMessage: Boolean): TEventRecord;

  { 값이 없는 자리는 타입이 Null 이다 }
  function Has(AProperty: EVT_SYSTEM_PROPERTY_ID): Boolean;
  begin
    Result := PEventValues(@FBuffer[0])[Ord(AProperty)].&Type <> Cardinal(EvtVarTypeNull);
  end;

begin
  Result := Default(TEventRecord);
  Result.Level := elInformation;

  Render(FSystemContext, AEvent);
  var Values := PEventValues(@FBuffer[0]);
  if Has(EvtSystemProviderName) then
    Result.Source := string(Values[Ord(EvtSystemProviderName)].StringVal);
  if Has(EvtSystemEventID) then
    Result.EventId := Values[Ord(EvtSystemEventID)].UInt16Val;
  if Has(EvtSystemLevel) then
    Result.Level := LevelOf(Values[Ord(EvtSystemLevel)].ByteVal);
  if Has(EvtSystemTimeCreated) then
    Result.TimeCreated := TTimeZone.Local.ToLocalTime(UtcOf(Values[Ord(EvtSystemTimeCreated)].FileTimeVal));
  if Has(EvtSystemEventRecordId) then
    Result.RecordId := Values[Ord(EvtSystemEventRecordId)].UInt64Val;
  if Has(EvtSystemProcessID) then
    Result.ProcessId := Values[Ord(EvtSystemProcessID)].UInt32Val;
  if Has(EvtSystemThreadID) then
    Result.ThreadId := Values[Ord(EvtSystemThreadID)].UInt32Val;
  if Has(EvtSystemChannel) then
    Result.LogName := string(Values[Ord(EvtSystemChannel)].StringVal);
  if Has(EvtSystemComputer) then
    Result.Computer := string(Values[Ord(EvtSystemComputer)].StringVal);
  if Has(EvtSystemUserID) then
    Result.UserSid := SidText(Values[Ord(EvtSystemUserID)].SidVal);

  var Count := Render(FUserContext, AEvent);
  Values := PEventValues(@FBuffer[0]);
  SetLength(Result.Values, Count);
  for var I := 0 to Count - 1 do
    Result.Values[I] := ValueText(Values[I]);

  if AWithMessage then
    FillMessage(AEvent, Result);
end;

procedure TEventReader.FillMessage(AEvent: EVT_HANDLE; var ARecord: TEventRecord);
begin
  var Publisher := PublisherOf(ARecord.Source);
  var Buffer: TArray<WideChar>;
  SetLength(Buffer, 1024);
  var Used: Cardinal := 0;

  for var I := 1 to 2 do
  begin
    var Code: Cardinal := 0;
    if not EvtFormatMessage(Publisher, AEvent, 0, 0, nil, Cardinal(EvtFormatMessageEvent), Length(Buffer), @Buffer[0],
      Used) then
      Code := GetLastError;

    if (Code = ERROR_INSUFFICIENT_BUFFER) and (I = 1) then
    begin
      SetLength(Buffer, Used);
      Continue;
    end;

    { 값 몇 개를 넣지 못한 글도 글이다 }
    if (Code = 0) or (Code = ERROR_EVT_UNRESOLVED_VALUE_INSERT) or (Code = ERROR_EVT_UNRESOLVED_PARAMETER_INSERT) or
      (Code = ERROR_EVT_MAX_INSERTS_REACHED) then
      ARecord.MessageText := string(PWideChar(@Buffer[0])).TrimRight
    else
      ARecord.MessageError := Code;
    Exit;
  end;
end;

function TEventReader.PublisherOf(const ASource: string): EVT_HANDLE;
begin
  if FPublishers.TryGetValue(ASource, Result) then
    Exit;

  { 없는 원본도 0 으로 적어 둔다: 기록마다 다시 찾지 않는다 }
  Result := EvtOpenPublisherMetadata(0, PWideChar(ASource), nil, 0, 0);
  FPublishers.Add(ASource, Result);
end;

function TEventReader.Render(AContext, AEvent: EVT_HANDLE): Integer;
begin
  var Used: Cardinal := 0;
  var Count: Cardinal := 0;
  if not EvtRender(AContext, AEvent, Cardinal(EvtRenderEventValues), Length(FBuffer), @FBuffer[0], Used, Count) then
  begin
    if GetLastError <> ERROR_INSUFFICIENT_BUFFER then
      RaiseLastOSError;
    SetLength(FBuffer, Used);
    if not EvtRender(AContext, AEvent, Cardinal(EvtRenderEventValues), Length(FBuffer), @FBuffer[0], Used, Count) then
      RaiseLastOSError;
  end;
  Result := Integer(Count);
end;
{$ENDREGION}

{$REGION 'TEventLog'}
class function TEventLog.Latest(const ALogName: string; ACount: Integer): TArray<TEventRecord>;
begin
  var Wanted := TEventQuery.Create(ALogName);
  Wanted.MaxCount := ACount;
  Result := Query(Wanted).Records;
end;

class function TEventLog.Logs: TArray<string>;
begin
  Result := nil;
  var Channels := EvtOpenChannelEnum(0, 0);
  if Channels = 0 then
    RaiseLog('*', GetLastError);

  try
    var Buffer: TArray<WideChar>;
    SetLength(Buffer, 512);
    while True do
    begin
      var Used: Cardinal := 0;
      if EvtNextChannelPath(Channels, Length(Buffer), @Buffer[0], Used) then
      begin
        Result := Result + [string(PWideChar(@Buffer[0]))];
        Continue;
      end;

      var Code := GetLastError;
      if Code = ERROR_NO_MORE_ITEMS then
        Exit;
      if Code <> ERROR_INSUFFICIENT_BUFFER then
        RaiseLog('*', Code);
      SetLength(Buffer, Used);
    end;
  finally
    EvtClose(Channels);
  end;
end;

class function TEventLog.Query(const AQuery: TEventQuery): TEventPage;
begin
  Result := Default(TEventPage);
  Result.Bookmark := AQuery.Bookmark;

  var XPath := AQuery.ToXPath;
  var Flags := Cardinal(EvtQueryChannelPath);
  if AQuery.NewestFirst then
    Flags := Flags or Cardinal(EvtQueryReverseDirection)
  else
    Flags := Flags or Cardinal(EvtQueryForwardDirection);

  var Bookmark := OpenBookmark(AQuery.Bookmark);
  var Results: EVT_HANDLE := 0;
  var Reader: TEventReader := nil;
  try
    Results := EvtQuery(0, PWideChar(AQuery.LogName), PWideChar(XPath), Flags);
    if Results = 0 then
      RaiseLog(AQuery.LogName, GetLastError);

    { 북마크의 기록이 지워졌으면 그 자리에서 가장 가까운 것부터 읽는다 }
    if (AQuery.Bookmark <> '') and
      not EvtSeek(Results, 1, Bookmark, 0, Cardinal(EvtSeekRelativeToBookmark)) then
      RaiseLog(AQuery.LogName, GetLastError);

    Reader := TEventReader.Create;
    var Found := TList<TEventRecord>.Create;
    try
      var Events: array[0..BATCH_SIZE - 1] of EVT_HANDLE;
      while (AQuery.MaxCount = 0) or (Found.Count < AQuery.MaxCount) do
      begin
        var Wanted: Cardinal := BATCH_SIZE;
        if (AQuery.MaxCount > 0) and (AQuery.MaxCount - Found.Count < BATCH_SIZE) then
          Wanted := AQuery.MaxCount - Found.Count;

        var Count: Cardinal := 0;
        if not EvtNext(Results, Wanted, @Events[0], INFINITE, 0, @Count) then
        begin
          var Code := GetLastError;
          if Code = ERROR_NO_MORE_ITEMS then
            Break;
          RaiseLog(AQuery.LogName, Code);
        end;

        try
          for var I := 0 to Integer(Count) - 1 do
            Found.Add(Reader.Convert(Events[I], AQuery.WithMessage));
          EvtUpdateBookmark(Bookmark, Events[Count - 1]);
        finally
          for var I := 0 to Integer(Count) - 1 do
            EvtClose(Events[I]);
        end;
      end;

      Result.Records := Found.ToArray;
      Result.More := (AQuery.MaxCount > 0) and (Found.Count >= AQuery.MaxCount);
    finally
      Found.Free;
    end;

    if Result.Records <> nil then
      Result.Bookmark := BookmarkText(Bookmark);
  finally
    Reader.Free;
    if Results <> 0 then
      EvtClose(Results);
    EvtClose(Bookmark);
  end;
end;

class procedure TEventLog.Report(const ASource, AText: string; AKind: TEventReportKind; AEventId, ACategory: Word);
const
  Kinds: array[TEventReportKind] of REPORT_EVENT_TYPE = (EVENTLOG_INFORMATION_TYPE, EVENTLOG_WARNING_TYPE,
    EVENTLOG_ERROR_TYPE);
begin
  var Code: Cardinal := 0;
  var Target := RegisterEventSourceW(nil, PWideChar(ASource));
  if Target = 0 then
    Code := GetLastError
  else
  begin
    var Text := PWideChar(AText);
    if not ReportEventW(Target, Kinds[AKind], ACategory, AEventId, nil, 1, 0, @Text, nil) then
      Code := GetLastError;
    DeregisterEventSource(Target);
  end;

  if Code <> 0 then
    RaiseEventLog(SRes(@SEventLogWriteFailed, [SysErrorMessage(Code)]), Code);
end;
{$ENDREGION}

{$REGION 'TEventLogSession'}
constructor TEventLogSession.Create(AMonitor: TEventLogMonitor);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FLogName := AMonitor.Query.LogName;
  FStartBookmark := AMonitor.StartBookmark;
  FWithMessage := AMonitor.Query.WithMessage;
  FXPath := AMonitor.Query.ToXPath;
end;

procedure TEventLogSession.Close;
begin
  CloseSubscription;
  FreeAndNil(FReader);
  if FBookmark <> 0 then
    EvtClose(FBookmark);
  FBookmark := 0;
  if FSignal <> 0 then
    CloseHandle(FSignal);
  FSignal := 0;
end;

procedure TEventLogSession.CloseSubscription;
begin
  if FSubscription <> 0 then
    EvtClose(FSubscription);
  FSubscription := 0;
end;

procedure TEventLogSession.Drain;
begin
  var Events: array[0..15] of EVT_HANDLE;
  while not Stopping and (PendingCount < MAX_PENDING) do
  begin
    var Count: Cardinal := 0;
    if not EvtNext(FSubscription, Length(Events), @Events[0], 0, 0, @Count) then
    begin
      var Code := GetLastError;
      if (Code <> ERROR_NO_MORE_ITEMS) and (Code <> ERROR_TIMEOUT) then
        Lost(Code);
      Exit;
    end;

    try
      for var I := 0 to Integer(Count) - 1 do
      begin
        EvtUpdateBookmark(FBookmark, Events[I]);
        FHasBookmark := True;
        PostRecord(FReader.Convert(Events[I], FWithMessage), BookmarkText(FBookmark));
      end;
    finally
      for var I := 0 to Integer(Count) - 1 do
        EvtClose(Events[I]);
    end;
  end;
end;

procedure TEventLogSession.Lost(ACode: Cardinal);
begin
  CloseSubscription;
  if IsMissing(ACode) then
  begin
    PostMissed(ACode);
    if Subscribe(False) = 0 then
      Exit;
  end;

  PostError(ACode, SRes(@SEventLogLost, [FLogName, SysErrorMessage(ACode)]));
end;

procedure TEventLogSession.Open;
begin
  FSignal := CreateEvent(nil, True, False, nil);
  if FSignal = 0 then
    RaiseLastOSError;

  FBookmark := OpenBookmark(FStartBookmark);
  FHasBookmark := FStartBookmark <> '';
  FReader := TEventReader.Create;

  var Code := Subscribe(True);
  if (Code <> 0) and FHasBookmark and IsMissing(Code) then
  begin
    PostMissed(Code);
    Code := Subscribe(False);
  end;
  if Code <> 0 then
    RaiseLog(FLogName, Code);
end;

procedure TEventLogSession.PostMissed(ACode: Cardinal);
begin
  PostError(ACode, SRes(@SEventLogMissed, [FLogName]));
end;

procedure TEventLogSession.PostRecord(const ARecord: TEventRecord; const ABookmark: string);
begin
  var Monitor := FMonitor;
  var Item := ARecord;
  var Place := ABookmark;
  Post(
    procedure
    begin
      Monitor.DoRecord(Item, Place);
    end);
end;

procedure TEventLogSession.Run;
begin
  while True do
  begin
    var Ignored: Integer;
    if FSubscription = 0 then
    begin
      if Wait([], RECONNECT_MS, Ignored) = mwStopped then
        Exit;
      if Subscribe(False) <> 0 then
        Continue;
    end;

    { 받는 쪽이 밀려 남겨 둔 것이 있으면 신호를 기다리지 않는다 }
    var Behind := PendingCount >= MAX_PENDING;
    var Reason: TMonitorWait;
    if Behind then
      Reason := Wait([], 50, Ignored)
    else
      Reason := Wait([FSignal], INFINITE, Ignored);
    if Reason = mwStopped then
      Exit;

    { 꺼내기 전에 신호를 내린다: 꺼내는 사이에 온 것이 다시 깨운다 }
    ResetEvent(FSignal);
    Drain;
    if PendingCount >= MAX_PENDING then
      SetEvent(FSignal);
  end;
end;

function TEventLogSession.Subscribe(AStrict: Boolean): Cardinal;
begin
  var Flags := Cardinal(EvtSubscribeToFutureEvents);
  var Place: EVT_HANDLE := 0;
  if FHasBookmark then
  begin
    Flags := Cardinal(EvtSubscribeStartAfterBookmark);
    Place := FBookmark;
    if AStrict then
      Flags := Flags or Cardinal(EvtSubscribeStrict);
  end;

  FSubscription := EvtSubscribe(0, FSignal, PWideChar(FLogName), PWideChar(FXPath), Place, nil, nil, Flags);
  Result := 0;
  if FSubscription = 0 then
    Result := GetLastError
  else
    { Windows 는 한 번 다 꺼낸 뒤에 온 것부터 신호를 준다: 처음은 스스로 꺼내 본다 }
    SetEvent(FSignal);
end;
{$ENDREGION}

{$REGION 'TEventLogMonitor'}
constructor TEventLogMonitor.Create(AOwner: TComponent);
begin
  inherited;
  FQuery := TEventQuery.Create('Application');
end;

function TEventLogMonitor.CreateSession: IMonitorSession;
begin
  Result := TEventLogSession.Create(Self);
end;

procedure TEventLogMonitor.DoRecord(const ARecord: TEventRecord; const ABookmark: string);
begin
  FBookmark := ABookmark;
  if Assigned(FOnRecord) then
    FOnRecord(Self, ARecord);
end;

procedure TEventLogMonitor.SetQuery(const AValue: TEventQuery);
begin
  FQuery := AValue;
  Restart;
end;

procedure TEventLogMonitor.SetStartBookmark(const AValue: string);
begin
  if FStartBookmark = AValue then
    Exit;

  FStartBookmark := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  EventLogResStrings: array[0..6] of TResStringItem;

initialization
  EventLogResStrings[0].Res := @SEventLogReadFailed; EventLogResStrings[0].Name := 'SEventLogReadFailed';
  EventLogResStrings[1].Res := @SEventLogDenied; EventLogResStrings[1].Name := 'SEventLogDenied';
  EventLogResStrings[2].Res := @SEventLogBadSource; EventLogResStrings[2].Name := 'SEventLogBadSource';
  EventLogResStrings[3].Res := @SEventLogBadBookmark; EventLogResStrings[3].Name := 'SEventLogBadBookmark';
  EventLogResStrings[4].Res := @SEventLogMissed; EventLogResStrings[4].Name := 'SEventLogMissed';
  EventLogResStrings[5].Res := @SEventLogLost; EventLogResStrings[5].Name := 'SEventLogLost';
  EventLogResStrings[6].Res := @SEventLogWriteFailed; EventLogResStrings[6].Name := 'SEventLogWriteFailed';
  RegisterLangStrings('System.EventLog', EventLogResStrings);

finalization
  UnregisterLangStrings(EventLogResStrings);

end.
