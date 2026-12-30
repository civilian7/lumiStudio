/// <summary>
///   Folder monitoring component. Reports files created, changed, deleted and renamed under a folder.
/// </summary>
/// <remarks>
///   <code>
///   FolderMonitor1.Folder := 'D:\incoming';
///   FolderMonitor1.Filter := '*.csv;*.xml';
///   FolderMonitor1.OnChange := IncomingChange;
///   FolderMonitor1.OnOverflow := ScanAgain;
///   FolderMonitor1.Active := True;
///   </code>
///
///   <para>Reports in batches. Saving one file makes Windows report changes several times. It reports once after
///   no further change for <c>DelayMs</c>. A file created and deleted in between is not reported, and saving by
///   writing a temporary file and renaming it is reported as a single change of that file. A file being written
///   continuously is reported about every 2 seconds.</para>
///   <para>Missed changes are not hidden. If there are so many changes that Windows drops some,
///   <c>OnOverflow</c> arrives. What changed is unknown, so rescan the folder.</para>
///   <para>If the folder disappears (deleted, renamed, or a network drive disconnected), <c>OnError</c> reports
///   it and it tries to reopen every <c>RetryMs</c>. When it reopens, <c>OnRestored</c> arrives. Changes in between
///   are unknown, so rescan then too.</para>
///   <para>Warning: a reported change does not mean the file is fully written. If the writer still has the file open, it
///   may not be readable yet.</para>
/// </remarks>
unit System.FolderMonitor;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Monitoring;
{$ENDREGION}

type
  /// <summary>Exception when a folder cannot be monitored. <c>ErrorCode</c> is the Windows error code.</summary>
  EFolderMonitor = class(EOSError);

  /// <summary>Kind of change.</summary>
  TFolderChangeKind = (fcCreated, fcModified, fcDeleted, fcRenamed);

  /// <summary>One change.</summary>
  TFolderChange = record
    Kind: TFolderChangeKind;
    /// <summary>Full path. The new name if renamed.</summary>
    Path: string;
    /// <summary>Old path when renamed (<c>fcRenamed</c>). Otherwise an empty string.</summary>
    OldPath: string;
  end;

  /// <summary>Which changes to report.</summary>
  TFolderWatchItem = (fwFileName, fwFolderName, fwSize, fwLastWrite, fwAttributes, fwCreation, fwSecurity);
  TFolderWatchItems = set of TFolderWatchItem;

  TFolderChangeEvent = procedure(Sender: TObject; const AChange: TFolderChange) of object;

  /// <summary>Folder monitoring.</summary>
  /// <remarks>
  ///   Changes to the monitored folder itself are not reported. Nor is <c>fcModified</c> of folders inside it: it comes
  ///   along with every change of a file inside, so it means nothing. Moving to another folder arrives as deletion and
  ///   creation.
  /// </remarks>
  TFolderMonitor = class(TSystemMonitor)
  public const
    DefaultBufferSize = 64 * 1024;
    DefaultDelayMs = 200;
    DefaultRetryMs = 3000;
    DefaultWatch = [fwFileName, fwFolderName, fwSize, fwLastWrite];
  strict private
    FBufferSize: Integer;
    FDelayMs: Cardinal;
    FFilter: string;
    FFolder: string;
    FRetryMs: Cardinal;
    FSubfolders: Boolean;
    FWatch: TFolderWatchItems;

    FOnChange: TFolderChangeEvent;
    FOnOverflow: TNotifyEvent;
    FOnRestored: TNotifyEvent;
    procedure SetBufferSize(AValue: Integer);
    procedure SetDelayMs(AValue: Cardinal);
    procedure SetFilter(const AValue: string);
    procedure SetFolder(const AValue: string);
    procedure SetRetryMs(AValue: Cardinal);
    procedure SetSubfolders(AValue: Boolean);
    procedure SetWatch(AValue: TFolderWatchItems);
  protected
    function  CreateSession: IMonitorSession; override;
    procedure DoChange(const AChange: TFolderChange);
    procedure DoOverflow;
    procedure DoRestored;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Size of the buffer where Windows holds changes (bytes, 1024 or more). Network folders use at most 64KB.</summary>
    property BufferSize: Integer read FBufferSize write SetBufferSize default DefaultBufferSize;
    /// <summary>Time (ms) to batch consecutive changes of the same file. If 0, reports as they arrive without batching.</summary>
    property DelayMs: Cardinal read FDelayMs write SetDelayMs default DefaultDelayMs;
    /// <summary>Names to report, separated by semicolons like <c>*.csv;*.xml</c>. Empty means all. A rename is reported if the old or new name matches.</summary>
    property Filter: string read FFilter write SetFilter;
    /// <summary>Folder to monitor.</summary>
    property Folder: string read FFolder write SetFolder;
    /// <summary>Interval (ms) to retry opening a vanished folder. Its presence is also checked at this interval.</summary>
    property RetryMs: Cardinal read FRetryMs write SetRetryMs default DefaultRetryMs;
    /// <summary>Whether to monitor subfolders too.</summary>
    property Subfolders: Boolean read FSubfolders write SetSubfolders default True;
    /// <summary>Which changes to report.</summary>
    property Watch: TFolderWatchItems read FWatch write SetWatch default DefaultWatch;

    /// <summary>When a file or folder changed.</summary>
    property OnChange: TFolderChangeEvent read FOnChange write FOnChange;
    /// <summary>When there were too many changes and some were missed. Rescan the folder.</summary>
    property OnOverflow: TNotifyEvent read FOnOverflow write FOnOverflow;
    /// <summary>When monitoring of a vanished folder resumed. Rescan the folder.</summary>
    property OnRestored: TNotifyEvent read FOnRestored write FOnRestored;
  end;

resourcestring
  SFolderMonitorNoFolder = '감시할 폴더를 정하지 않았습니다.';
  SFolderMonitorOpenFailed = '폴더를 감시할 수 없습니다: %s (%s)';
  SFolderMonitorLost = '폴더 감시가 끊겼습니다: %s (%s)';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Lang,
  System.Masks,
  Winapi.Windows,
  Win32.Storage.FileSystem,
  Win32.System.IO;
{$ENDREGION}

const
  { 계속 바뀌는 파일도 이만큼 지나면 알린다 }
  MAX_HOLD_MS = 2000;

  { 네트워크 폴더에서 쓸 수 있는 가장 큰 버퍼 }
  NETWORK_BUFFER_SIZE = 64 * 1024;

  { 받는 쪽이 이만큼 밀리면 메모리를 더 쓰지 않고 넘친 것으로 알린다 }
  MAX_PENDING = 100000;

type
  { 알리기를 기다리는 변경 }
  TMergedChange = class
  public
    Dropped: Boolean;
    First: UInt64;
    Kind: TFolderChangeKind;
    Last: UInt64;
    OldPath: string;
    Path: string;
  end;

  TMergedChangeProc = reference to procedure(AItem: TMergedChange);

  { 같은 파일의 잇단 변경을 하나로 모은다. }
  TChangeMerger = class
  strict private
    FItems: TObjectList<TMergedChange>;
    { 경로마다 마지막 변경 }
    FLatest: TDictionary<string, TMergedChange>;
    procedure Append(AKind: TFolderChangeKind; const APath, AOldPath: string; ATick: UInt64);
    procedure Drop(AItem: TMergedChange);
    procedure Forget(AItem: TMergedChange);
    function  LatestOf(const APath: string): TMergedChange;
    procedure MoveChildren(const AOldPath, ANewPath: string);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Add(AKind: TFolderChangeKind; const APath, AOldPath: string; ATick: UInt64);
    { 때가 된 것을 차례대로 내보낸다. 다음 것까지 남은 시간을 돌려준다(없으면 INFINITE). }
    function  Flush(ATick: UInt64; ADelayMs: Cardinal; AAll: Boolean; const AEmit: TMergedChangeProc): Cardinal;
  end;

  TFolderSession = class(TMonitorSession)
  strict private
    FBuffers: array[0..1] of TArray<Cardinal>;
    FBufferSize: Cardinal;
    FCurrent: Integer;
    FDelayMs: Cardinal;
    FFinalPath: string;
    FHandle: THandle;
    FMasks: TArray<string>;
    FMerger: TChangeMerger;
    FMonitor: TFolderMonitor;
    FNextCheck: UInt64;
    FOverflowPosted: Boolean;
    FOverlapped: OVERLAPPED;
    FReadEvent: THandle;
    FReading: Boolean;
    { 이름 바꾸기의 옛 이름. 새 이름이 다음 버퍼로 넘어갈 수 있어 들고 있는다. }
    FRenamedFrom: string;
    FRenamedTick: UInt64;
    FRetryMs: Cardinal;
    FRoot: string;
    FSubfolders: Boolean;
    FWatchFlags: Cardinal;
    procedure AddRaw(AAction: Cardinal; const ARelative: string);
    procedure CheckFolder;
    procedure CloseFolder;
    procedure Emit(AItem: TMergedChange);
    procedure EmitNow;
    procedure EndRename;
    function  FinalPath: string;
    function  Flush(AAll: Boolean): Cardinal;
    procedure Lost(AErrorCode: Cardinal);
    function  Matches(const APath: string): Boolean;
    { 둘 다 Windows 오류 코드를 돌려준다. 0 이면 됐다. }
    function  BeginRead: Cardinal;
    function  OpenFolder: Cardinal;
    procedure Overflow;
    procedure Parse(const ABuffer: TArray<Cardinal>; ASize: Cardinal);
    procedure ReadCompleted;
    function  UntilCheck(ATick: UInt64): Cardinal;
  protected
    procedure Close; override;
    procedure Open; override;
    procedure Run; override;
  public
    constructor Create(AMonitor: TFolderMonitor);
    destructor Destroy; override;
  end;

{ 260자가 넘는 경로도 받는 꼴 }
function ExtendedPath(const APath: string): string;
begin
  if APath.StartsWith('\\?\') or APath.StartsWith('\\.\') then
    Exit(APath);
  if APath.StartsWith('\\') then
    Exit('\\?\UNC\' + APath.Substring(2));
  Result := '\\?\' + APath;
end;

{ 짧은 이름(ABCDEF~1)으로 온 것을 긴 이름으로. 이미 없는 파일은 그대로 둔다. }
function LongPath(const APath: string): string;
begin
  Result := APath;
  if Pos('~', APath) = 0 then
    Exit;

  var Source := ExtendedPath(APath);
  var Size := GetLongPathNameW(PWideChar(Source), nil, 0);
  if Size = 0 then
    Exit;

  var Buffer: TArray<WideChar>;
  SetLength(Buffer, Size);
  var Count := GetLongPathNameW(PWideChar(Source), @Buffer[0], Size);
  if (Count = 0) or (Count >= Size) then
    Exit;

  var Text: string;
  SetString(Text, PWideChar(@Buffer[0]), Count);
  Result := APath.Substring(0, APath.Length - ExtractFileName(APath).Length);
  { 앞부분은 감시하는 쪽이 적은 그대로 두고, 앞부분에도 짧은 이름이 있으면 통째로 바꾼다 }
  if Pos('~', Result) = 0 then
    Exit(Result + ExtractFileName(Text));

  if Text.StartsWith('\\?\UNC\') then
    Exit('\\' + Text.Substring(8));
  if Text.StartsWith('\\?\') and not APath.StartsWith('\\?\') then
    Exit(Text.Substring(4));
  Result := Text;
end;

{$REGION 'TChangeMerger'}
constructor TChangeMerger.Create;
begin
  inherited;
  FItems := TObjectList<TMergedChange>.Create(False);
  FLatest := TDictionary<string, TMergedChange>.Create;
end;

destructor TChangeMerger.Destroy;
begin
  for var Item in FItems do
    Item.Free;
  FItems.Free;
  FLatest.Free;
  inherited;
end;

procedure TChangeMerger.Add(AKind: TFolderChangeKind; const APath, AOldPath: string; ATick: UInt64);
begin
  var Latest := LatestOf(if AKind = fcRenamed then AOldPath else APath);

  case AKind of
    fcCreated:
      begin
        if (Latest <> nil) and (Latest.Kind = fcCreated) then
        begin
          Latest.Last := ATick;
          Exit;
        end;

        { 지우고 다시 만들었다: 바뀐 것이다 }
        if (Latest <> nil) and (Latest.Kind = fcDeleted) then
        begin
          Latest.Kind := fcModified;
          Latest.Last := ATick;
          Exit;
        end;
      end;

    fcModified:
      begin
        if (Latest <> nil) and (Latest.Kind in [fcCreated, fcModified]) then
        begin
          Latest.Last := ATick;
          Exit;
        end;
      end;

    fcDeleted:
      begin
        if (Latest <> nil) and (Latest.Kind = fcCreated) then
        begin
          Drop(Latest);
          Exit;
        end;

        if (Latest <> nil) and (Latest.Kind = fcModified) then
          Drop(Latest);
      end;

    fcRenamed:
      begin
        MoveChildren(AOldPath, APath);

        { 임시 이름으로 만들어 이름을 바꿨다: 새 이름으로 생긴 것이다 }
        if (Latest <> nil) and (Latest.Kind = fcCreated) then
        begin
          Drop(Latest);
          Add(fcCreated, APath, '', ATick);
          Exit;
        end;

        if (Latest <> nil) and (Latest.Kind = fcModified) then
        begin
          Drop(Latest);
          Append(fcRenamed, APath, AOldPath, ATick);
          Append(fcModified, APath, '', ATick);
          Exit;
        end;

        if (Latest <> nil) and (Latest.Kind = fcRenamed) then
        begin
          var Origin := Latest.OldPath;
          Drop(Latest);
          if Origin <> APath then
            Append(fcRenamed, APath, Origin, ATick);
          Exit;
        end;
      end;
  end;

  Append(AKind, APath, AOldPath, ATick);
end;

procedure TChangeMerger.Append(AKind: TFolderChangeKind; const APath, AOldPath: string; ATick: UInt64);
begin
  var Item := TMergedChange.Create;
  Item.Kind := AKind;
  Item.Path := APath;
  Item.OldPath := AOldPath;
  Item.First := ATick;
  Item.Last := ATick;
  FItems.Add(Item);
  FLatest.AddOrSetValue(AnsiUpperCase(APath), Item);
end;

procedure TChangeMerger.Drop(AItem: TMergedChange);
begin
  AItem.Dropped := True;
  Forget(AItem);
end;

function TChangeMerger.Flush(ATick: UInt64; ADelayMs: Cardinal; AAll: Boolean; const AEmit: TMergedChangeProc): Cardinal;
begin
  Result := INFINITE;
  var Kept := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    var Item := FItems[I];
    var Due := Item.Last + ADelayMs;
    if Due > Item.First + MAX_HOLD_MS + ADelayMs then
      Due := Item.First + MAX_HOLD_MS + ADelayMs;

    if not Item.Dropped and not AAll and (ATick < Due) then
    begin
      if Due - ATick < Result then
        Result := Cardinal(Due - ATick);
      FItems[Kept] := Item;
      Inc(Kept);
      Continue;
    end;

    if not Item.Dropped then
    begin
      Forget(Item);
      AEmit(Item);
    end;
    Item.Free;
  end;

  FItems.Count := Kept;
end;

procedure TChangeMerger.Forget(AItem: TMergedChange);
begin
  var Key := AnsiUpperCase(AItem.Path);
  var Latest: TMergedChange;
  if FLatest.TryGetValue(Key, Latest) and (Latest = AItem) then
    FLatest.Remove(Key);
end;

function TChangeMerger.LatestOf(const APath: string): TMergedChange;
begin
  if not FLatest.TryGetValue(AnsiUpperCase(APath), Result) then
    Result := nil;
end;

procedure TChangeMerger.MoveChildren(const AOldPath, ANewPath: string);
begin
  { 폴더 이름이 바뀌면 그 안에서 기다리던 것의 경로도 바뀐다 }
  var Prefix := AOldPath + PathDelim;
  for var Item in FItems do
  begin
    if Item.Dropped or (Item.Path.Length <= Prefix.Length) or not Item.Path.StartsWith(Prefix, True) then
      Continue;

    var WasLatest := LatestOf(Item.Path) = Item;
    Forget(Item);
    Item.Path := ANewPath + PathDelim + Item.Path.Substring(Prefix.Length);
    if WasLatest then
      FLatest.AddOrSetValue(AnsiUpperCase(Item.Path), Item);
  end;
end;
{$ENDREGION}

{$REGION 'TFolderSession'}
constructor TFolderSession.Create(AMonitor: TFolderMonitor);
const
  Flags: array[TFolderWatchItem] of Cardinal = (FILE_NOTIFY_CHANGE_FILE_NAME, FILE_NOTIFY_CHANGE_DIR_NAME,
    FILE_NOTIFY_CHANGE_SIZE, FILE_NOTIFY_CHANGE_LAST_WRITE, FILE_NOTIFY_CHANGE_ATTRIBUTES,
    FILE_NOTIFY_CHANGE_CREATION, FILE_NOTIFY_CHANGE_SECURITY);
begin
  inherited Create(AMonitor);
  FMonitor := AMonitor;
  FHandle := INVALID_HANDLE_VALUE;
  FMerger := TChangeMerger.Create;

  FBufferSize := (Cardinal(AMonitor.BufferSize) + 3) and not Cardinal(3);
  FDelayMs := AMonitor.DelayMs;
  FRetryMs := AMonitor.RetryMs;
  FSubfolders := AMonitor.Subfolders;

  for var Item in AMonitor.Watch do
    FWatchFlags := FWatchFlags or Flags[Item];

  for var Mask in AMonitor.Filter.Split([';']) do
  begin
    { *.* 는 Windows 에서 모든 이름이다 }
    if Mask.Trim <> '' then
      FMasks := FMasks + [if Mask.Trim = '*.*' then '*' else Mask.Trim];
  end;

  if AMonitor.Folder.Trim <> '' then
    FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(AMonitor.Folder.Trim));
end;

destructor TFolderSession.Destroy;
begin
  FMerger.Free;
  inherited;
end;

procedure TFolderSession.AddRaw(AAction: Cardinal; const ARelative: string);
begin
  var Tick := GetTickCount64;
  var Path := LongPath(IncludeTrailingPathDelimiter(FRoot) + ARelative);

  if AAction = FILE_ACTION_RENAMED_NEW_NAME then
  begin
    var OldPath := FRenamedFrom;
    FRenamedFrom := '';
    if OldPath = '' then
      FMerger.Add(fcCreated, Path, '', Tick)
    else
      FMerger.Add(fcRenamed, Path, OldPath, Tick);
    EmitNow;
    Exit;
  end;

  EndRename;
  case AAction of
    FILE_ACTION_ADDED: FMerger.Add(fcCreated, Path, '', Tick);
    FILE_ACTION_REMOVED: FMerger.Add(fcDeleted, Path, '', Tick);
    FILE_ACTION_MODIFIED: FMerger.Add(fcModified, Path, '', Tick);
    FILE_ACTION_RENAMED_OLD_NAME:
      begin
        FRenamedFrom := Path;
        FRenamedTick := Tick;
      end;
  end;

  EmitNow;
end;

function TFolderSession.BeginRead: Cardinal;
begin
  FOverlapped := Default(OVERLAPPED);
  FOverlapped.hEvent := FReadEvent;
  ResetEvent(FReadEvent);

  if ReadDirectoryChangesW(FHandle, @FBuffers[FCurrent][0], FBufferSize, FSubfolders, FWatchFlags, nil,
    @FOverlapped, nil) then
  begin
    FReading := True;
    Exit(0);
  end;

  Result := GetLastError;
  if (Result = ERROR_INVALID_PARAMETER) and (FBufferSize > NETWORK_BUFFER_SIZE) then
  begin
    FBufferSize := NETWORK_BUFFER_SIZE;
    Result := BeginRead;
  end;
end;

procedure TFolderSession.CheckFolder;
begin
  { 감시하던 폴더의 이름이 바뀌면 Windows 는 알리지 않고 새 자리의 변경을 계속 보낸다 }
  if (FFinalPath <> '') and not SameText(FinalPath, FFinalPath) then
    Lost(ERROR_PATH_NOT_FOUND);
end;

procedure TFolderSession.Close;
begin
  CloseFolder;
  if FReadEvent <> 0 then
    CloseHandle(FReadEvent);
  FReadEvent := 0;
end;

procedure TFolderSession.CloseFolder;
begin
  if FHandle = INVALID_HANDLE_VALUE then
    Exit;

  if FReading then
  begin
    { 취소가 끝나야 Windows 가 버퍼에서 손을 뗀다 }
    CancelIoEx(FHandle, @FOverlapped);
    var Ignored: Cardinal;
    GetOverlappedResult(FHandle, FOverlapped, Ignored, True);
    FReading := False;
  end;

  CloseHandle(FHandle);
  FHandle := INVALID_HANDLE_VALUE;
end;

procedure TFolderSession.Emit(AItem: TMergedChange);
begin
  if not Matches(AItem.Path) and ((AItem.Kind <> fcRenamed) or not Matches(AItem.OldPath)) then
    Exit;

  if AItem.Kind = fcModified then
  begin
    var Attributes := GetFileAttributesW(PWideChar(ExtendedPath(AItem.Path)));
    if (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0) then
      Exit;
  end;

  if PendingCount >= MAX_PENDING then
  begin
    Overflow;
    Exit;
  end;

  var Change: TFolderChange;
  Change.Kind := AItem.Kind;
  Change.Path := AItem.Path;
  Change.OldPath := AItem.OldPath;
  var Monitor := FMonitor;
  Post(
    procedure
    begin
      Monitor.DoChange(Change);
    end);
end;

procedure TFolderSession.EmitNow;
begin
  { 모으지 않을 때는 한 버퍼로 함께 온 것도 하나씩 알린다 }
  if FDelayMs = 0 then
    FMerger.Flush(GetTickCount64, 0, True, Emit);
end;

procedure TFolderSession.EndRename;
begin
  { 새 이름이 오지 않았다: 감시하는 범위 밖으로 나간 것이다 }
  if FRenamedFrom = '' then
    Exit;

  var Path := FRenamedFrom;
  FRenamedFrom := '';
  FMerger.Add(fcDeleted, Path, '', GetTickCount64);
end;

function TFolderSession.FinalPath: string;
begin
  Result := '';
  var Size := GetFinalPathNameByHandleW(FHandle, nil, 0, FILE_NAME_NORMALIZED);
  if Size = 0 then
    Exit;

  var Buffer: TArray<WideChar>;
  SetLength(Buffer, Size + 1);
  var Count := GetFinalPathNameByHandleW(FHandle, @Buffer[0], Size + 1, FILE_NAME_NORMALIZED);
  if (Count > 0) and (Count <= Size) then
    SetString(Result, PWideChar(@Buffer[0]), Count);
end;

function TFolderSession.Flush(AAll: Boolean): Cardinal;
begin
  var Tick := GetTickCount64;
  if (FRenamedFrom <> '') and (AAll or (Tick - FRenamedTick >= 100)) then
    EndRename;

  Result := FMerger.Flush(Tick, FDelayMs, AAll, Emit);
  if (FRenamedFrom <> '') and (Result > 100) then
    Result := 100;
end;

procedure TFolderSession.Lost(AErrorCode: Cardinal);
begin
  Flush(True);
  CloseFolder;
  FNextCheck := GetTickCount64 + FRetryMs;
  PostError(AErrorCode, SRes(@SFolderMonitorLost, [FRoot, SysErrorMessage(AErrorCode)]));
end;

function TFolderSession.Matches(const APath: string): Boolean;
begin
  if FMasks = nil then
    Exit(True);

  var FileName := ExtractFileName(APath);
  for var Mask in FMasks do
  begin
    if MatchesMask(FileName, Mask) then
      Exit(True);
  end;
  Result := False;
end;

procedure TFolderSession.Open;
begin
  if FRoot = '' then
    raise EFolderMonitor.Create(SRes(@SFolderMonitorNoFolder));

  { 틀린 필터는 켤 때 알린다 }
  Matches('x');

  FReadEvent := CreateEvent(nil, True, False, nil);
  if FReadEvent = 0 then
    RaiseLastOSError;

  var ErrorCode := OpenFolder;
  if ErrorCode = 0 then
    Exit;

  var Error := EFolderMonitor.Create(SRes(@SFolderMonitorOpenFailed, [FRoot, SysErrorMessage(ErrorCode)]));
  Error.ErrorCode := ErrorCode;
  raise Error;
end;

function TFolderSession.OpenFolder: Cardinal;
begin
  { 드라이브의 뿌리는 끝의 \ 가 있어야 폴더다 }
  var Path := ExtendedPath(FRoot);
  if Path.EndsWith(':') then
    Path := Path + PathDelim;

  FHandle := CreateFileW(PWideChar(Path), FILE_LIST_DIRECTORY, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS or FILE_FLAG_OVERLAPPED, 0);
  if FHandle = INVALID_HANDLE_VALUE then
    Exit(GetLastError);

  { 파일도 이렇게 열린다 }
  var Attributes := GetFileAttributesW(PWideChar(Path));
  if (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_DIRECTORY = 0) then
  begin
    CloseFolder;
    Exit(ERROR_DIRECTORY);
  end;

  FCurrent := 0;
  for var I := 0 to 1 do
    SetLength(FBuffers[I], FBufferSize div SizeOf(Cardinal));

  Result := BeginRead;
  if Result <> 0 then
  begin
    CloseFolder;
    Exit;
  end;

  FFinalPath := FinalPath;
  FNextCheck := GetTickCount64 + FRetryMs;
end;

procedure TFolderSession.Overflow;
begin
  { 아직 전하지 못한 것이 있으면 그것으로 충분하다 }
  if FOverflowPosted then
    Exit;

  FOverflowPosted := True;
  var Monitor := FMonitor;
  Post(
    procedure
    begin
      { 처리기가 훑는 동안 또 넘친 것은 다시 알린다 }
      FOverflowPosted := False;
      Monitor.DoOverflow;
    end);
end;

procedure TFolderSession.Parse(const ABuffer: TArray<Cardinal>; ASize: Cardinal);
begin
  var Offset: Cardinal := 0;
  while Offset < ASize do
  begin
    var Entry: ^FILE_NOTIFY_INFORMATION := Pointer(PByte(@ABuffer[0]) + Offset);
    var Relative: string;
    SetString(Relative, PWideChar(@Entry.FileName[0]), Entry.FileNameLength div SizeOf(WideChar));
    AddRaw(Entry.Action, Relative);

    if Entry.NextEntryOffset = 0 then
      Exit;
    Inc(Offset, Entry.NextEntryOffset);
  end;
end;

procedure TFolderSession.ReadCompleted;
begin
  var Size: Cardinal := 0;
  var ErrorCode: Cardinal := 0;
  if not GetOverlappedResult(FHandle, FOverlapped, Size, False) then
    ErrorCode := GetLastError;
  FReading := False;

  if (ErrorCode <> 0) and (ErrorCode <> ERROR_NOTIFY_ENUM_DIR) then
  begin
    Lost(ErrorCode);
    Exit;
  end;

  { 받은 것을 풀기 전에 다음 읽기를 건다 — 그 사이의 변경은 Windows 의 버퍼에 쌓인다 }
  var Filled := FCurrent;
  FCurrent := 1 - FCurrent;
  var NextError := BeginRead;

  if (ErrorCode <> 0) or (Size = 0) then
  begin
    Flush(True);
    { 지워진 폴더도 빈 답을 준다. 그때는 넘친 것이 아니다. }
    if NextError = 0 then
      Overflow;
  end
  else
    Parse(FBuffers[Filled], Size);

  if NextError <> 0 then
    Lost(NextError);
end;

procedure TFolderSession.Run;
begin
  while True do
  begin
    var Timeout := Flush(False);
    var UntilNext := UntilCheck(GetTickCount64);
    if UntilNext < Timeout then
      Timeout := UntilNext;

    var Ignored: Integer;
    var Reason: TMonitorWait;
    if FReading then
      Reason := Wait([FReadEvent], Timeout, Ignored)
    else
      Reason := Wait([], Timeout, Ignored);

    if Reason = mwStopped then
      Exit;
    if Reason = mwSignaled then
      ReadCompleted;

    if UntilCheck(GetTickCount64) > 0 then
      Continue;

    FNextCheck := GetTickCount64 + FRetryMs;
    if FHandle <> INVALID_HANDLE_VALUE then
    begin
      CheckFolder;
      Continue;
    end;

    if OpenFolder <> 0 then
      Continue;

    var Monitor := FMonitor;
    Post(
      procedure
      begin
        Monitor.DoRestored;
      end);
  end;
end;

function TFolderSession.UntilCheck(ATick: UInt64): Cardinal;
begin
  Result := 0;
  if FNextCheck > ATick then
    Result := Cardinal(FNextCheck - ATick);
end;
{$ENDREGION}

{$REGION 'TFolderMonitor'}
constructor TFolderMonitor.Create(AOwner: TComponent);
begin
  inherited;
  FBufferSize := DefaultBufferSize;
  FDelayMs := DefaultDelayMs;
  FRetryMs := DefaultRetryMs;
  FSubfolders := True;
  FWatch := DefaultWatch;
end;

function TFolderMonitor.CreateSession: IMonitorSession;
begin
  Result := TFolderSession.Create(Self);
end;

procedure TFolderMonitor.DoChange(const AChange: TFolderChange);
begin
  if Assigned(FOnChange) then
    FOnChange(Self, AChange);
end;

procedure TFolderMonitor.DoOverflow;
begin
  if Assigned(FOnOverflow) then
    FOnOverflow(Self);
end;

procedure TFolderMonitor.DoRestored;
begin
  if Assigned(FOnRestored) then
    FOnRestored(Self);
end;

procedure TFolderMonitor.SetBufferSize(AValue: Integer);
begin
  if AValue < 1024 then
    AValue := 1024;
  if FBufferSize = AValue then
    Exit;

  FBufferSize := AValue;
  Restart;
end;

procedure TFolderMonitor.SetDelayMs(AValue: Cardinal);
begin
  if FDelayMs = AValue then
    Exit;

  FDelayMs := AValue;
  Restart;
end;

procedure TFolderMonitor.SetFilter(const AValue: string);
begin
  if FFilter = AValue then
    Exit;

  FFilter := AValue;
  Restart;
end;

procedure TFolderMonitor.SetFolder(const AValue: string);
begin
  if FFolder = AValue then
    Exit;

  FFolder := AValue;
  Restart;
end;

procedure TFolderMonitor.SetRetryMs(AValue: Cardinal);
begin
  if AValue < 100 then
    AValue := 100;
  if FRetryMs = AValue then
    Exit;

  FRetryMs := AValue;
  Restart;
end;

procedure TFolderMonitor.SetSubfolders(AValue: Boolean);
begin
  if FSubfolders = AValue then
    Exit;

  FSubfolders := AValue;
  Restart;
end;

procedure TFolderMonitor.SetWatch(AValue: TFolderWatchItems);
begin
  if FWatch = AValue then
    Exit;

  FWatch := AValue;
  Restart;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  FolderMonitorResStrings: array[0..2] of TResStringItem;

initialization
  FolderMonitorResStrings[0].Res := @SFolderMonitorNoFolder; FolderMonitorResStrings[0].Name := 'SFolderMonitorNoFolder';
  FolderMonitorResStrings[1].Res := @SFolderMonitorOpenFailed; FolderMonitorResStrings[1].Name := 'SFolderMonitorOpenFailed';
  FolderMonitorResStrings[2].Res := @SFolderMonitorLost; FolderMonitorResStrings[2].Name := 'SFolderMonitorLost';
  RegisterLangStrings('System.FolderMonitor', FolderMonitorResStrings);

finalization
  UnregisterLangStrings(FolderMonitorResStrings);

end.
