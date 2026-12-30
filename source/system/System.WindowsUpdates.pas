/// <summary>
///   Reads the state of Windows Update: whether a restart is needed, the install history, and the remaining updates.
///   Does not download or install.
/// </summary>
/// <remarks>
///   <code>
///   if TWindowsUpdates.RestartRequired then
///     Memo1.Lines.Add('Windows 를 다시 시작해야 합니다.');
///
///   FSearch := TWindowsUpdates.SearchAsync(
///     procedure(const ASearch: IUpdateSearch)
///     begin
///       if ASearch.State = usDone then
///         ShowCount(Length(ASearch.Updates));
///     end);
///   </code>
///
///   <para>Searching is slow. It asks the Windows Update server (WSUS in a company) and may take several minutes. An
///   app with a screen uses <c>SearchAsync</c> and calls <c>Cancel</c> when the window is closed.</para>
///   <para>Administrator rights are not needed. May be called from any thread. Raises an exception (<c>EOSError</c>)
///   if it cannot read.</para>
/// </remarks>
unit System.WindowsUpdates;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Result of an install history entry.</summary>
  TUpdateOutcome = (uoUnknown, uoInProgress, uoSucceeded, uoSucceededWithErrors, uoFailed, uoAborted);

  /// <summary>One install history entry.</summary>
  TUpdateRecord = record
    Title: string;
    /// <summary>When it finished. Time of this PC.</summary>
    Time: TDateTime;
    Outcome: TUpdateOutcome;
    /// <summary>Whether it is a removal record. If False, an installation.</summary>
    IsRemoval: Boolean;
    /// <summary>The number (HRESULT) when it failed. Otherwise 0.</summary>
    ErrorCode: Integer;
  end;

  /// <summary>One remaining update.</summary>
  TPendingUpdate = record
    Title: string;
    Description: string;
    /// <summary>Article numbers such as <c>KB5030219</c>.</summary>
    Articles: TArray<string>;
    /// <summary>Security rating such as <c>Critical</c> or <c>Important</c>. Empty if none.</summary>
    Severity: string;
    IsDriver: Boolean;
    IsMandatory: Boolean;
    IsDownloaded: Boolean;
    /// <summary>Maximum download size (bytes).</summary>
    MaxDownloadSize: Int64;
  end;

  TUpdateSearchState = (usRunning, usDone, usCancelled, usFailed);

  /// <summary>A search running on a worker thread.</summary>
  IUpdateSearch = interface
    ['{5B0B7B63-1C5E-4C0B-9B66-6B7A2C0F4E11}']
    function GetErrorText: string;
    function GetState: TUpdateSearchState;
    function GetUpdates: TArray<TPendingUpdate>;

    /// <summary>Stops it. Returns at once and the end comes later. No notification arrives after the call.</summary>
    procedure Cancel;

    /// <summary>The reason when <c>usFailed</c>.</summary>
    property ErrorText: string read GetErrorText;
    property State: TUpdateSearchState read GetState;
    /// <summary>The result when <c>usDone</c>.</summary>
    property Updates: TArray<TPendingUpdate> read GetUpdates;
  end;

  TUpdateSearchEvent = reference to procedure(const ASearch: IUpdateSearch);

  /// <summary>Windows Update query.</summary>
  TWindowsUpdates = class
  public
    /// <summary>Whether a restart is needed to finish updates.</summary>
    class function RestartRequired: Boolean; static;

    /// <summary>Install history. Newest first, and includes antivirus virus definitions.</summary>
    /// <param name="AMaxCount">Maximum number to read.</param>
    class function History(AMaxCount: Integer = 100): TArray<TUpdateRecord>; static;

    /// <summary>Searches for uninstalled updates and waits until it finishes. Hidden ones are excluded.</summary>
    /// <param name="AOnline">Ask the server. If False, searches in the answer from when this PC last asked: fast, but
    /// it may be old.</param>
    /// <param name="ACancelled">Called every 0.1 seconds. If it returns True, the search stops and <c>EAbort</c> is
    /// raised.</param>
    class function Search(AOnline: Boolean = True; const ACancelled: TFunc<Boolean> = nil): TArray<TPendingUpdate>; static;

    /// <summary>Searches on a worker thread and notifies on the main thread when done.</summary>
    /// <remarks>A program without a message loop gets no notification, so use <c>Search</c>.</remarks>
    class function SearchAsync(const AOnDone: TUpdateSearchEvent; AOnline: Boolean = True): IUpdateSearch; static;
  end;

resourcestring
  SUpdatesFailed = 'Windows 업데이트를 읽지 못했습니다: %s';
  SUpdatesDisabled = 'Windows Update 서비스가 꺼져 있어 읽지 못했습니다(사용 안 함).';
  SUpdatesSearchFailed = '업데이트를 찾지 못했습니다. 네트워크 연결을 확인하십시오: %s';

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.ComCalls,
  System.DateUtils,
  System.Lang,
  System.SyncObjs,
  Winapi.Windows,
  Win32.Foundation,
  Win32.System.Com,
  Win32.System.UpdateAgent,
  Win32.System.Variant;
{$ENDREGION}

const
  CLSID_UPDATE_SESSION: TGUID = '{4CB43D7F-7EEE-4906-8698-60DA1C38F2FE}';
  CLSID_SYSTEM_INFORMATION: TGUID = '{C01B9BA0-BEA7-41BA-B604-D0A36F469133}';
  STEP_MS = 100;

type
  { 찾기가 끝난 것을 알린다. Windows 의 스레드에서 온다. }
  TSearchDone = class(TInterfacedObject, ISearchCompletedCallback)
  private
    FDone: TEvent;
  public
    constructor Create;
    destructor Destroy; override;
    function Invoke(searchJob: ISearchJob; callbackArgs: ISearchCompletedCallbackArgs): HRESULT; stdcall;
  end;

  TUpdateSearch = class(TInterfacedObject, IUpdateSearch)
  private
    FCancelled: Boolean;
    FErrorText: string;
    FOnDone: TUpdateSearchEvent;
    FOnline: Boolean;
    FState: TUpdateSearchState;
    FUpdates: TArray<TPendingUpdate>;
    procedure Tell;
  public
    constructor Create(const AOnDone: TUpdateSearchEvent; AOnline: Boolean);
    procedure Cancel;
    procedure Execute;
    function  GetErrorText: string;
    function  GetState: TUpdateSearchState;
    function  GetUpdates: TArray<TPendingUpdate>;
  end;

procedure RaiseCode(const AMessage: string; ACode: HRESULT);
begin
  var Error := EOSError.Create(AMessage);
  Error.ErrorCode := ACode;
  raise Error;
end;

procedure Check(ACode: HRESULT; AMessage: PResStringRec = nil);
begin
  if ACode >= 0 then
    Exit;
  if Cardinal(ACode) = Cardinal(HRESULT_FROM_WIN32(ERROR_SERVICE_DISABLED)) then
    RaiseCode(SRes(@SUpdatesDisabled), ACode);
  if AMessage = nil then
    AMessage := @SUpdatesFailed;
  RaiseCode(SRes(AMessage, [ComErrorText(ACode)]), ACode);
end;

function OpenSearcher: IUpdateSearcher;
begin
  Result := nil;
  var Session: IUpdateSession := nil;
  Check(CoCreateInstance(CLSID_UPDATE_SESSION, nil, CLSCTX_INPROC_SERVER, IUpdateSession, Session));
  Check(Session.CreateUpdateSearcher(Result));
end;

{ Windows 가 준 UTC 를 이 PC 의 시각으로 }
function LocalTimeOf(AValue: Double): TDateTime;
begin
  Result := if AValue = 0 then 0 else TTimeZone.Local.ToLocalTime(AValue);
end;

function ReadRecord(const AEntry: IUpdateHistoryEntry): TUpdateRecord;
begin
  Result := Default(TUpdateRecord);
  var Raw: BSTR := nil;
  Check(AEntry.get_Title(Raw));
  Result.Title := TakeBstr(Raw);

  var Time: Double := 0;
  Check(AEntry.get_Date(Time));
  Result.Time := LocalTimeOf(Time);
  Check(AEntry.get_HResult(Result.ErrorCode));

  var Operation: UpdateOperation := uoInstallation;
  Check(AEntry.get_Operation(Operation));
  Result.IsRemoval := Operation = uoUninstallation;

  var Code: OperationResultCode := orcNotStarted;
  Check(AEntry.get_ResultCode(Code));
  case Code of
    orcInProgress: Result.Outcome := uoInProgress;
    orcSucceeded: Result.Outcome := uoSucceeded;
    orcSucceededWithErrors: Result.Outcome := uoSucceededWithErrors;
    orcFailed: Result.Outcome := uoFailed;
    orcAborted: Result.Outcome := uoAborted;
  end;
end;

function ReadUpdate(const AUpdate: IUpdate): TPendingUpdate;
begin
  Result := Default(TPendingUpdate);
  var Raw: BSTR := nil;
  Check(AUpdate.get_Title(Raw));
  Result.Title := TakeBstr(Raw);
  Check(AUpdate.get_Description(Raw));
  Result.Description := TakeBstr(Raw);
  Check(AUpdate.get_MsrcSeverity(Raw));
  Result.Severity := TakeBstr(Raw);

  var Flag: VARIANT_BOOL := 0;
  Check(AUpdate.get_IsMandatory(Flag));
  Result.IsMandatory := Flag <> 0;
  Check(AUpdate.get_IsDownloaded(Flag));
  Result.IsDownloaded := Flag <> 0;

  var Kind: UpdateType := utSoftware;
  Check(AUpdate.get_Type(Kind));
  Result.IsDriver := Kind = utDriver;

  { 크기는 소수 자리가 없는 DECIMAL 이다 }
  var Size := Default(DECIMAL);
  Check(AUpdate.get_MaxDownloadSize(Size));
  Result.MaxDownloadSize := Int64(Size.Lo64);

  var Articles: IStringCollection := nil;
  Check(AUpdate.get_KBArticleIDs(Articles));
  var Count := 0;
  Check(Articles.get_Count(Count));
  for var I := 0 to Count - 1 do
  begin
    Check(Articles.get_Item(I, Raw));
    Result.Articles := Result.Articles + ['KB' + TakeBstr(Raw)];
  end;
end;

{ 비동기로 찾고 0.1초마다 그만둘지 본다 }
function FindPending(AOnline: Boolean; const ACancelled: TFunc<Boolean>): TArray<TPendingUpdate>;
begin
  Result := nil;
  var Searcher := OpenSearcher;
  Check(Searcher.put_Online(if AOnline then VARIANT_BOOL(-1) else VARIANT_BOOL(0)));

  var Callback := TSearchDone.Create;
  var KeepCallback: ISearchCompletedCallback := Callback;
  var Job: ISearchJob := nil;
  Check(Searcher.BeginSearch(AsBstr('IsInstalled=0 and IsHidden=0'), KeepCallback, Default(VARIANT_), Job), @SUpdatesSearchFailed);

  var Stopped := False;
  while Callback.FDone.WaitFor(STEP_MS) = wrTimeout do
  begin
    if not Stopped and Assigned(ACancelled) and ACancelled() then
    begin
      Stopped := True;
      Job.RequestAbort;
    end;
  end;

  { 끝난 것은 그만두었더라도 거두어야 한다 }
  var Found: ISearchResult := nil;
  var Code := Searcher.EndSearch(Job, Found);
  Job.CleanUp;
  if Stopped or (Assigned(ACancelled) and ACancelled()) then
    Abort;
  Check(Code, @SUpdatesSearchFailed);

  var List: IUpdateCollection := nil;
  Check(Found.get_Updates(List));
  var Count := 0;
  Check(List.get_Count(Count));
  for var I := 0 to Count - 1 do
  begin
    var Item: IUpdate := nil;
    Check(List.get_Item(I, Item));
    Result := Result + [ReadUpdate(Item)];
  end;
end;

{$REGION 'TSearchDone'}
constructor TSearchDone.Create;
begin
  inherited Create;
  FDone := TEvent.Create(nil, True, False, '');
end;

destructor TSearchDone.Destroy;
begin
  FDone.Free;
  inherited;
end;

function TSearchDone.Invoke(searchJob: ISearchJob; callbackArgs: ISearchCompletedCallbackArgs): HRESULT;
begin
  FDone.SetEvent;
  Result := S_OK;
end;
{$ENDREGION}

{$REGION 'TUpdateSearch'}
constructor TUpdateSearch.Create(const AOnDone: TUpdateSearchEvent; AOnline: Boolean);
begin
  inherited Create;
  FOnDone := AOnDone;
  FOnline := AOnline;
end;

procedure TUpdateSearch.Cancel;
begin
  FCancelled := True;
end;

procedure TUpdateSearch.Execute;
begin
  var Outcome := usDone;
  try
    FUpdates := TWindowsUpdates.Search(FOnline,
      function: Boolean
      begin
        Result := FCancelled;
      end);
  except
    on EAbort do
      Outcome := usCancelled;
    on E: Exception do
    begin
      FErrorText := E.Message;
      Outcome := usFailed;
    end;
  end;
  FState := Outcome;
end;

procedure TUpdateSearch.Tell;
begin
  { 메인 스레드다: Cancel 을 메인에서 부르면 그 뒤로는 확실히 오지 않는다 }
  if not FCancelled and Assigned(FOnDone) then
    FOnDone(Self);
  FOnDone := nil;
end;

function TUpdateSearch.GetErrorText: string;
begin
  Result := FErrorText;
end;

function TUpdateSearch.GetState: TUpdateSearchState;
begin
  Result := FState;
end;

function TUpdateSearch.GetUpdates: TArray<TPendingUpdate>;
begin
  Result := if FState = usDone then FUpdates else nil;
end;
{$ENDREGION}

{$REGION 'TWindowsUpdates'}
class function TWindowsUpdates.RestartRequired: Boolean;
begin
  var Answer := False;
  InCom(
    procedure
    begin
      var Info: ISystemInformation := nil;
      Check(CoCreateInstance(CLSID_SYSTEM_INFORMATION, nil, CLSCTX_INPROC_SERVER, ISystemInformation, Info));
      var Flag: VARIANT_BOOL := 0;
      Check(Info.get_RebootRequired(Flag));
      Answer := Flag <> 0;
    end);
  Result := Answer;
end;

class function TWindowsUpdates.History(AMaxCount: Integer): TArray<TUpdateRecord>;
begin
  var Items: TArray<TUpdateRecord> := nil;
  InCom(
    procedure
    begin
      var Searcher := OpenSearcher;
      var Total := 0;
      Check(Searcher.GetTotalHistoryCount(Total));
      { 0 개를 달라고 하면 오류다 }
      var Wanted := if AMaxCount < Total then AMaxCount else Total;
      if Wanted <= 0 then
        Exit;

      var List: IUpdateHistoryEntryCollection := nil;
      Check(Searcher.QueryHistory(0, Wanted, List));
      var Count := 0;
      Check(List.get_Count(Count));
      for var I := 0 to Count - 1 do
      begin
        var Entry: IUpdateHistoryEntry := nil;
        Check(List.get_Item(I, Entry));
        Items := Items + [ReadRecord(Entry)];
      end;
    end);
  Result := Items;
end;

class function TWindowsUpdates.Search(AOnline: Boolean; const ACancelled: TFunc<Boolean>): TArray<TPendingUpdate>;
begin
  var Items: TArray<TPendingUpdate> := nil;
  InCom(
    procedure
    begin
      Items := FindPending(AOnline, ACancelled);
    end);
  Result := Items;
end;

class function TWindowsUpdates.SearchAsync(const AOnDone: TUpdateSearchEvent; AOnline: Boolean): IUpdateSearch;
begin
  var Search := TUpdateSearch.Create(AOnDone, AOnline);
  var Keep: IUpdateSearch := Search;
  TThread.CreateAnonymousThread(
    procedure
    begin
      Search.Execute;
      { Keep 이 알림이 끝날 때까지 객체를 붙든다 }
      TThread.Queue(nil,
        procedure
        begin
          if Keep <> nil then
            Search.Tell;
        end);
    end).Start;
  Result := Keep;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  WindowsUpdatesResStrings: array[0..2] of TResStringItem;

initialization
  WindowsUpdatesResStrings[0].Res := @SUpdatesFailed; WindowsUpdatesResStrings[0].Name := 'SUpdatesFailed';
  WindowsUpdatesResStrings[1].Res := @SUpdatesDisabled; WindowsUpdatesResStrings[1].Name := 'SUpdatesDisabled';
  WindowsUpdatesResStrings[2].Res := @SUpdatesSearchFailed; WindowsUpdatesResStrings[2].Name := 'SUpdatesSearchFailed';
  RegisterLangStrings('System.WindowsUpdates', WindowsUpdatesResStrings);

finalization
  UnregisterLangStrings(WindowsUpdatesResStrings);

end.
