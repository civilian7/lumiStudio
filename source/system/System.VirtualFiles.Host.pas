/// <summary>
///   Shows a file system of System.VirtualFiles to every program: as a folder of the disk and, if wanted, as a drive.
///   Read only.
/// </summary>
/// <remarks>
///   <para>Windows' Cloud Files (cldapi.dll, the part of Windows OneDrive uses) does it: Windows 10 1709 or newer, a folder
///     on an NTFS volume; no driver of ours, no administrator rights.</para>
///   <para><b>What is opened comes to lie on the disk.</b> The names cost next to nothing, but the first program that opens
///     a file has all of it unpacked into the folder, and it stays there until the host ends. A file system with
///     encrypted files is therefore refused, unless hoAllowDecrypted says that this is all right.</para>
///   <para>The folder is the host's own: made by it, and gone when it ends. Nobody can write into it meanwhile. After a
///     crash it is still there; the next host for the same folder clears it away first, or <c>TFolderHost.CleanUp</c>.</para>
///   <para>The program that shows it reads its files through its own IFileSystem. In the folder Windows shows them to this
///     one program as reparse points, which TDirectory and TFile's times take for links; others see plain files.</para>
///   <para>The file system must stay as it is while it is shown: its names and sizes are asked for once.</para>
/// </remarks>
unit System.VirtualFiles.Host;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.VirtualFiles;
{$ENDREGION}

type
  THostOption = (
    /// <summary>Encrypted files too: opened, they lie on the disk decrypted until the host ends.</summary>
    hoAllowDecrypted,
    /// <summary>
    ///   A folder's names are made when a program first looks into it, instead of all at the start (which takes a
    ///   second or two for 10,000 files). Only for the other programs: Windows does not ask a program for the names
    ///   it wants itself, so this one would find the folders empty.
    /// </summary>
    hoNamesOnDemand
  );
  THostOptions = set of THostOption;

  /// <summary>A file system as a folder (and a drive) for every program, as long as this object lives.</summary>
  /// <example>
  ///   <code>
  ///   var LHost := TFolderHost.Create(TZipFileSystem.Create('C:\Data\manual.zip'), 'C:\Data\manual', 'M');
  ///   try
  ///     ShellExecute('M:\index.html');
  ///     ...
  ///   finally
  ///     LHost.Free;
  ///   end;
  ///   </code>
  /// </example>
  TFolderHost = class
  strict private
    FFiles: IFileSystem;
    FFolder: string;
    FDrive: string;
    FOptions: THostOptions;
    FConnection: Int64;
    FConnected: Boolean;
    FActive: Integer;
    FLock: TCriticalSection;
    FLastProblem: string;
    { a file's identity for Windows is its place in here }
    FPaths: TList<string>;
    procedure CheckSource;
    procedure Connect;
    procedure PlaceNames(const AFolder: string);
    function PathOf(AInfo: Pointer): string;
    { the identities of a folder's things, new ones }
    function NewIdentities(const AItems: TArray<TVirtualFileInfo>): TArray<Int64>;
    procedure Remember(const AProblem: string);
    function GetLastProblem: string;
  private
    procedure Serve(AType: Integer; AInfo, AParameters: Pointer);
    procedure SendData(AInfo, AParameters: Pointer);
    procedure SendNames(AInfo: Pointer);
  public
    /// <summary>
    ///   Shows AFiles in AFolder, which must not exist yet or be empty; the folder above it must exist. ADrive: a free
    ///   letter to show it under too ('' none).
    /// </summary>
    constructor Create(const AFiles: IFileSystem; const AFolder: string; const ADrive: string = '';
      AOptions: THostOptions = []);
    destructor Destroy; override;
    /// <summary>
    ///   Ends it: drive, folder and registration are gone. False when a program still holds a file of it open; what is
    ///   left goes with <c>CleanUp</c>, or with the next host for this folder.
    /// </summary>
    function Close: Boolean;

    /// <summary>Whether this Windows can do it (Windows Server without the part, or an older Windows, cannot).</summary>
    class function IsSupported: Boolean; static;
    /// <summary>
    ///   Clears away what a crashed host left at this folder; True when nothing is left. Any other folder, and one whose
    ///   host is still running, is left alone.
    /// </summary>
    class function CleanUp(const AFolder: string): Boolean; static;
    /// <summary>A letter no drive has, from Z backwards; '' when all are taken.</summary>
    class function FreeDrive: string; static;

    property Folder: string read FFolder;
    /// <summary>'M:', or '' without a drive.</summary>
    property Drive: string read FDrive;
    /// <summary>Why the last file could not be handed out (the program that wanted it only sees Windows' own message).</summary>
    property LastProblem: string read GetLastProblem;
  end;

implementation

{$REGION 'uses'}
uses
  Win32.Foundation,
  Win32.Security,
  Win32.Security.Authorization,
  Win32.Storage.FileSystem,
  System.DateUtils,
  System.IOUtils,
  System.Lang,
  System.DllLoader;
{$ENDREGION}

{$REGION 'cldapi.dll (cfapi.h)'}
const
  CLDAPI = 'cldapi.dll';

  CF_REGISTER_FLAG_DISABLE_ON_DEMAND_POPULATION_ON_ROOT = 2;
  CF_REGISTER_FLAG_MARK_IN_SYNC_ON_ROOT = 4;
  CF_CREATE_FLAG_STOP_ON_ERROR = 1;
  CF_HYDRATION_POLICY_FULL = 2;
  CF_POPULATION_POLICY_FULL = 2;
  CF_CONNECT_FLAG_REQUIRE_FULL_FILE_PATH = 4;
  CF_PLACEHOLDER_CREATE_FLAG_DISABLE_ON_DEMAND_POPULATION = 1;
  CF_PLACEHOLDER_CREATE_FLAG_MARK_IN_SYNC = 2;
  CF_OPERATION_TRANSFER_PLACEHOLDERS_FLAG_DISABLE_ON_DEMAND_POPULATION = 2;
  CF_PROVIDER_STATUS_DISCONNECTED = 0;
  { its program ended without a word }
  CF_PROVIDER_STATUS_TERMINATED = $C0000001;
  CF_SYNC_ROOT_INFO_PROVIDER = 2;

  CF_CALLBACK_TYPE_FETCH_DATA = 0;
  CF_CALLBACK_TYPE_FETCH_PLACEHOLDERS = 3;
  CF_CALLBACK_TYPE_NOTIFY_DELETE = 9;
  CF_CALLBACK_TYPE_NOTIFY_RENAME = 11;
  CF_CALLBACK_TYPE_NONE = -1;

  CF_OPERATION_TYPE_TRANSFER_DATA = 0;
  CF_OPERATION_TYPE_TRANSFER_PLACEHOLDERS = 4;
  CF_OPERATION_TYPE_ACK_DELETE = 6;
  CF_OPERATION_TYPE_ACK_RENAME = 7;

  STATUS_CLOUD_FILE_UNSUCCESSFUL = Integer($C000CF12);
  STATUS_CLOUD_FILE_ACCESS_DENIED = Integer($C000CF18);

  { data goes over in pieces: each one starts Windows' 60 seconds again. A multiple of 4 KB }
  PIECE_SIZE = 1024 * 1024;

type
  TCfCallbackInfo = record
    StructSize: Cardinal;
    ConnectionKey: Int64;
    CallbackContext: Pointer;
    VolumeGuidName: PWideChar;
    VolumeDosName: PWideChar;
    VolumeSerialNumber: Cardinal;
    SyncRootFileId: Int64;
    SyncRootIdentity: Pointer;
    SyncRootIdentityLength: Cardinal;
    FileId: Int64;
    FileSize: Int64;
    FileIdentity: Pointer;
    FileIdentityLength: Cardinal;
    NormalizedPath: PWideChar;
    TransferKey: Int64;
    PriorityHint: Byte;
    CorrelationVector: Pointer;
    ProcessInfo: Pointer;
    RequestKey: Int64;
  end;
  PCfCallbackInfo = ^TCfCallbackInfo;

  { CF_CALLBACK_PARAMETERS with its member FetchData }
  TCfFetchData = record
    ParamSize: Cardinal;
    { the union begins at 8 }
    Alignment: Cardinal;
    Flags: Cardinal;
    RequiredFileOffset: Int64;
    RequiredLength: Int64;
    OptionalFileOffset: Int64;
    OptionalLength: Int64;
  end;
  PCfFetchData = ^TCfFetchData;

  TCfOperationInfo = record
    StructSize: Cardinal;
    OperationType: Integer;
    ConnectionKey: Int64;
    TransferKey: Int64;
    CorrelationVector: Pointer;
    SyncStatus: Pointer;
    RequestKey: Int64;
  end;

  { CF_OPERATION_PARAMETERS with one member of its union each }
  TCfTransferData = record
    ParamSize: Cardinal;
    Alignment: Cardinal;
    Flags: Cardinal;
    CompletionStatus: Integer;
    Buffer: Pointer;
    Offset: Int64;
    Length: Int64;
  end;

  TCfTransferPlaceholders = record
    ParamSize: Cardinal;
    Alignment: Cardinal;
    Flags: Cardinal;
    CompletionStatus: Integer;
    TotalCount: Int64;
    Items: Pointer;
    Count: Cardinal;
    Processed: Cardinal;
  end;

  TCfAcknowledge = record
    ParamSize: Cardinal;
    Alignment: Cardinal;
    Flags: Cardinal;
    CompletionStatus: Integer;
  end;

  TCfPlaceholder = record
    RelativeFileName: PWideChar;
    CreationTime: Int64;
    LastAccessTime: Int64;
    LastWriteTime: Int64;
    ChangeTime: Int64;
    FileAttributes: Cardinal;
    FileSize: Int64;
    FileIdentity: Pointer;
    FileIdentityLength: Cardinal;
    Flags: Cardinal;
    ItemResult: HRESULT;
    CreateUsn: Int64;
  end;

  TCfRegistration = record
    StructSize: Cardinal;
    ProviderName: PWideChar;
    ProviderVersion: PWideChar;
    SyncRootIdentity: Pointer;
    SyncRootIdentityLength: Cardinal;
    FileIdentity: Pointer;
    FileIdentityLength: Cardinal;
    ProviderId: TGUID;
  end;

  TCfPolicies = record
    StructSize: Cardinal;
    HydrationPrimary: Word;
    HydrationModifier: Word;
    PopulationPrimary: Word;
    PopulationModifier: Word;
    InSync: Cardinal;
    HardLink: Cardinal;
    PlaceholderManagement: Cardinal;
  end;

  TCfProviderInfo = record
    ProviderStatus: Cardinal;
    ProviderName: array[0..255] of WideChar;
    ProviderVersion: array[0..255] of WideChar;
  end;

  TCfCallback = procedure(AInfo, AParameters: Pointer); stdcall;

  TCfCallbackEntry = record
    CallbackType: Integer;
    Callback: TCfCallback;
  end;

function CfRegisterSyncRoot(APath: PWideChar; const ARegistration: TCfRegistration; const APolicies: TCfPolicies;
  AFlags: Cardinal): HRESULT; stdcall; external CLDAPI delayed;
function CfUnregisterSyncRoot(APath: PWideChar): HRESULT; stdcall; external CLDAPI delayed;
function CfConnectSyncRoot(APath: PWideChar; ATable: Pointer; AContext: Pointer; AFlags: Cardinal;
  out AKey: Int64): HRESULT; stdcall; external CLDAPI delayed;
function CfDisconnectSyncRoot(AKey: Int64): HRESULT; stdcall; external CLDAPI delayed;
function CfExecute(const AOperation: TCfOperationInfo; AParameters: Pointer): HRESULT; stdcall; external CLDAPI delayed;
function CfCreatePlaceholders(AFolder: PWideChar; AItems: Pointer; ACount, AFlags: Cardinal;
  AProcessed: PCardinal): HRESULT; stdcall; external CLDAPI delayed;
function CfGetSyncRootInfoByPath(APath: PWideChar; AClass: Integer; ABuffer: Pointer; ALength: Cardinal;
  AReturned: PCardinal): HRESULT; stdcall; external CLDAPI delayed;
{$ENDREGION}

const
  PROVIDER_NAME = 'lumi.VirtualFiles';
  PROVIDER_ID: TGUID = '{5B1D3C52-7E0B-4B52-9D0E-2B6A54C0E7A1}';

resourcestring
  SVfsHostUnsupported = '이 Windows에서는 압축 파일을 폴더로 보여줄 수 없습니다';
  SVfsHostVolume = 'NTFS 디스크의 폴더여야 합니다: %s';
  SVfsHostFolderTaken = '비어 있는 새 폴더여야 합니다: %s';
  SVfsHostSyncFolder = '클라우드 동기화 폴더 안에는 만들 수 없습니다: %s';
  SVfsHostRunning = '이미 다른 프로그램이 보여주고 있는 폴더입니다: %s';
  SVfsHostEncrypted = '암호화된 파일이 풀린 채로 디스크에 남게 됩니다: %s';
  SVfsHostDrive = '쓸 수 없는 드라이브 문자입니다: %s';
  SVfsHostFailed = '폴더로 보여줄 수 없습니다: %s';
  SVfsHostChanged = '보여주는 동안 파일이 바뀌었습니다: %s';

var
  GResStrings: array[0..8] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SVfsHostUnsupported; GResStrings[0].Name := 'SVfsHostUnsupported';
  GResStrings[1].Res := @SVfsHostVolume; GResStrings[1].Name := 'SVfsHostVolume';
  GResStrings[2].Res := @SVfsHostFolderTaken; GResStrings[2].Name := 'SVfsHostFolderTaken';
  GResStrings[3].Res := @SVfsHostSyncFolder; GResStrings[3].Name := 'SVfsHostSyncFolder';
  GResStrings[4].Res := @SVfsHostRunning; GResStrings[4].Name := 'SVfsHostRunning';
  GResStrings[5].Res := @SVfsHostEncrypted; GResStrings[5].Name := 'SVfsHostEncrypted';
  GResStrings[6].Res := @SVfsHostDrive; GResStrings[6].Name := 'SVfsHostDrive';
  GResStrings[7].Res := @SVfsHostFailed; GResStrings[7].Name := 'SVfsHostFailed';
  GResStrings[8].Res := @SVfsHostChanged; GResStrings[8].Name := 'SVfsHostChanged';
  RegisterLangStrings('System.VirtualFiles.Host', GResStrings);
end;

{$REGION 'helpers'}
procedure Check(AResult: HRESULT);
begin
  if AResult < 0 then
  begin
    raise EFileSystemError.Create(ffFailed, SRes(@SVfsHostFailed, [SysErrorMessage(Cardinal(AResult))]));
  end;
end;

{ the name of whom this folder, or one above it, is the sync root of }
function SyncRootOf(const AFolder: string; out AProvider: string; out AStatus: Cardinal): Boolean;
begin
  var LInfo := Default(TCfProviderInfo);
  Result := CfGetSyncRootInfoByPath(PWideChar(AFolder), CF_SYNC_ROOT_INFO_PROVIDER, @LInfo, SizeOf(LInfo), nil) >= 0;
  AProvider := LInfo.ProviderName;
  AStatus := LInfo.ProviderStatus;
end;

function IsRunning(AStatus: Cardinal): Boolean;
begin
  Result := (AStatus <> CF_PROVIDER_STATUS_DISCONNECTED) and (AStatus <> CF_PROVIDER_STATUS_TERMINATED);
end;

function IsNtfs(const AFolder: string): Boolean;
begin
  var LVolume: array[0..1023] of WideChar;
  var LName: array[0..63] of WideChar;
  Result := GetVolumePathNameW(PWideChar(AFolder), @LVolume[0], Length(LVolume)) and
    GetVolumeInformationW(@LVolume[0], nil, 0, nil, nil, nil, @LName[0], Length(LName)) and
    SameText(PWideChar(@LName[0]), 'NTFS');
end;

{ nobody makes or changes a file in it, whoever they are: what is written there would be lost }
procedure DenyWriting(const AFolder: string);
begin
  var LEveryone: array[0..127] of Byte;
  var LSize: Cardinal := SizeOf(LEveryone);
  if not CreateWellKnownSid(WinWorldSid, nil, @LEveryone[0], @LSize) then
  begin
    RaiseLastOSError;
  end;

  var LDescriptor: PSECURITY_DESCRIPTOR := nil;
  var LOld: PACL := nil;
  var LNew: PACL := nil;
  var LError := GetNamedSecurityInfoW(PWideChar(AFolder), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nil, nil, @LOld, nil,
    LDescriptor);
  try
    if LError = ERROR_SUCCESS then
    begin
      var LEntry := Default(EXPLICIT_ACCESS_W);
      LEntry.grfAccessPermissions := FILE_WRITE_DATA or FILE_APPEND_DATA or FILE_WRITE_EA;
      LEntry.grfAccessMode := DENY_ACCESS;
      LEntry.grfInheritance := SUB_CONTAINERS_AND_OBJECTS_INHERIT;
      LEntry.Trustee.TrusteeForm := TRUSTEE_IS_SID;
      LEntry.Trustee.ptstrName := PWideChar(@LEveryone[0]);
      LError := SetEntriesInAclW(1, @LEntry, LOld, @LNew);
    end;

    if LError = ERROR_SUCCESS then
    begin
      LError := SetNamedSecurityInfoW(PWideChar(AFolder), SE_FILE_OBJECT, DACL_SECURITY_INFORMATION, nil, nil, LNew);
    end;
  finally
    LocalFree(HLOCAL(LNew));
    LocalFree(HLOCAL(LDescriptor));
  end;

  if LError <> ERROR_SUCCESS then
  begin
    RaiseLastOSError(Integer(LError));
  end;
end;

{ the thing itself, not what a link leads to; read only or not. Opening it this way unpacks nothing }
function RemoveOne(const APath: string): Boolean;
const
  FILE_DISPOSITION_INFO_EX_CLASS = 21;
  { delete, at once even when others have it open for sharing, read only or not }
  DISPOSITION: Cardinal = $1 or $2 or $10;
begin
  var LHandle := CreateFileW(PWideChar(APath), Cardinal($00010000 { DELETE }), FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT or FILE_FLAG_BACKUP_SEMANTICS, 0);
  Result := LHandle <> INVALID_HANDLE_VALUE;
  if Result then
  begin
    var LFlags := DISPOSITION;
    Result := SetFileInformationByHandle(LHandle, FILE_INFO_BY_HANDLE_CLASS(FILE_DISPOSITION_INFO_EX_CLASS), @LFlags,
      SizeOf(LFlags));
    CloseHandle(LHandle);
  end;
end;

function RemoveInside(const AFolder: string): Boolean;
begin
  var LData: WIN32_FIND_DATAW;
  var LFind := FindFirstFileW(PWideChar(AFolder + '\*'), LData);
  if LFind = INVALID_HANDLE_VALUE then
  begin
    { nobody ever looked into it, and Windows cannot ask for its names any more: there are none on the disk }
    Exit(True);
  end;

  var LFolders: TArray<string> := nil;
  var LFiles: TArray<string> := nil;
  repeat
    var LName := string(PWideChar(@LData.cFileName[0]));
    if (LName = '.') or (LName = '..') then
    begin
      continue;
    end;

    { a link goes, and what it leads to stays }
    if (LData.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0) and
      not ((LData.dwFileAttributes and FILE_ATTRIBUTE_REPARSE_POINT <> 0) and (LData.dwReserved0 and $20000000 <> 0)) then
    begin
      LFolders := LFolders + [AFolder + '\' + LName];
    end
    else
    begin
      LFiles := LFiles + [AFolder + '\' + LName];
    end;
  until not FindNextFileW(LFind, LData);
  FindClose(LFind);

  Result := True;
  for var LFile in LFiles do
  begin
    Result := RemoveOne(LFile) and Result;
  end;

  for var LFolder in LFolders do
  begin
    { an empty one goes at once }
    Result := (RemoveOne(LFolder) or (RemoveInside(LFolder) and RemoveOne(LFolder))) and Result;
  end;
end;

{ of a folder whose host is not running any more. The registration goes last: by it a folder is recognized the next time,
  and without it Windows may not let go of what is left }
function RemoveHosted(const AFolder: string): Boolean;
begin
  { always with the prefix: what lies in it may be longer than 260 letters }
  var LFolder := '\\?\' + AFolder;
  if not RemoveInside(LFolder) then
  begin
    Exit(False);
  end;

  CfUnregisterSyncRoot(PWideChar(AFolder));
  Result := RemoveOne(LFolder);
end;

function DosTarget(const ADrive: string): string;
begin
  var LTarget: array[0..2047] of WideChar;
  Result := '';
  if QueryDosDeviceW(PWideChar(ADrive), @LTarget[0], Length(LTarget)) <> 0 then
  begin
    Result := PWideChar(@LTarget[0]);
  end;
end;

procedure RemoveDrives(const AFolder: string);
begin
  for var I := Ord('A') to Ord('Z') do
  begin
    var LDrive := Chr(I) + ':';
    if SameText(DosTarget(LDrive), '\??\' + AFolder) then
    begin
      DefineDosDeviceW(DDD_REMOVE_DEFINITION or DDD_EXACT_MATCH_ON_REMOVE, PWideChar(LDrive), PWideChar(AFolder));
    end;
  end;
end;

function FileTimeOf(AUtc: TDateTime): Int64;
begin
  if AUtc < EncodeDate(1980, 1, 1) then
  begin
    AUtc := EncodeDate(1980, 1, 1);
  end;

  { 100 ns since 1601 }
  Result := Round((AUtc - EncodeDate(1601, 1, 1)) * MSecsPerDay) * 10000;
end;

{ they point into AItems and AIdentities, which have to live as long.
  Every identity has the same few bytes: in one call Windows makes a wrong placeholder, one nobody can open or delete, of
  each thing that comes with a short identity behind one with a long one (seen with 2 bytes behind 200; the call says
  that all is well) }
function PlacesOf(const AItems: TArray<TVirtualFileInfo>; const AIdentities: TArray<Int64>;
  AFolderFlags: Cardinal): TArray<TCfPlaceholder>;
begin
  Result := nil;
  SetLength(Result, Length(AItems));
  for var I := 0 to High(AItems) do
  begin
    var LPlace: ^TCfPlaceholder := @Result[I];
    LPlace.RelativeFileName := PWideChar(AItems[I].Name);
    LPlace.FileIdentity := @AIdentities[I];
    LPlace.FileIdentityLength := SizeOf(Int64);
    LPlace.Flags := CF_PLACEHOLDER_CREATE_FLAG_MARK_IN_SYNC;
    LPlace.LastWriteTime := FileTimeOf(AItems[I].Modified);
    LPlace.CreationTime := LPlace.LastWriteTime;
    LPlace.LastAccessTime := LPlace.LastWriteTime;
    LPlace.ChangeTime := LPlace.LastWriteTime;
    if AItems[I].IsFolder then
    begin
      LPlace.FileAttributes := Cardinal(FILE_ATTRIBUTE_DIRECTORY);
      LPlace.Flags := LPlace.Flags or AFolderFlags;
    end
    else
    begin
      LPlace.FileAttributes := Cardinal(FILE_ATTRIBUTE_READONLY);
      LPlace.FileSize := AItems[I].Size;
    end;
  end;
end;

function Execute(AInfo: PCfCallbackInfo; AType: Integer; AParameters: Pointer): HRESULT;
begin
  var LOperation := Default(TCfOperationInfo);
  LOperation.StructSize := SizeOf(LOperation);
  LOperation.OperationType := AType;
  LOperation.ConnectionKey := AInfo.ConnectionKey;
  LOperation.TransferKey := AInfo.TransferKey;
  LOperation.CorrelationVector := AInfo.CorrelationVector;
  LOperation.RequestKey := AInfo.RequestKey;
  Result := CfExecute(LOperation, AParameters);
end;

{ Windows calls these on threads of its own }
procedure FetchData(AInfo, AParameters: Pointer); stdcall;
begin
  TFolderHost(PCfCallbackInfo(AInfo).CallbackContext).Serve(CF_CALLBACK_TYPE_FETCH_DATA, AInfo, AParameters);
end;

procedure FetchPlaceholders(AInfo, AParameters: Pointer); stdcall;
begin
  TFolderHost(PCfCallbackInfo(AInfo).CallbackContext).Serve(CF_CALLBACK_TYPE_FETCH_PLACEHOLDERS, AInfo, AParameters);
end;

procedure NotifyDelete(AInfo, AParameters: Pointer); stdcall;
begin
  TFolderHost(PCfCallbackInfo(AInfo).CallbackContext).Serve(CF_CALLBACK_TYPE_NOTIFY_DELETE, AInfo, AParameters);
end;

procedure NotifyRename(AInfo, AParameters: Pointer); stdcall;
begin
  TFolderHost(PCfCallbackInfo(AInfo).CallbackContext).Serve(CF_CALLBACK_TYPE_NOTIFY_RENAME, AInfo, AParameters);
end;

const
  CALLBACKS: array[0..4] of TCfCallbackEntry = (
    (CallbackType: CF_CALLBACK_TYPE_FETCH_DATA; Callback: @FetchData),
    (CallbackType: CF_CALLBACK_TYPE_FETCH_PLACEHOLDERS; Callback: @FetchPlaceholders),
    (CallbackType: CF_CALLBACK_TYPE_NOTIFY_DELETE; Callback: @NotifyDelete),
    (CallbackType: CF_CALLBACK_TYPE_NOTIFY_RENAME; Callback: @NotifyRename),
    (CallbackType: CF_CALLBACK_TYPE_NONE; Callback: nil));
{$ENDREGION}

{$REGION 'TFolderHost'}
constructor TFolderHost.Create(const AFiles: IFileSystem; const AFolder, ADrive: string; AOptions: THostOptions);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPaths := TList<string>.Create;
  FFiles := AFiles;
  FOptions := AOptions;
  if not IsSupported then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsHostUnsupported));
  end;

  CheckSource;
  var LFolder := ExcludeTrailingPathDelimiter(TPath.GetFullPath(AFolder));
  var LParent := ExtractFileDir(LFolder);
  var LProvider: string;
  var LStatus: Cardinal;
  { a name in a host of our own that this program cannot see counts too }
  var LAbove := LParent;
  while (GetFileAttributesW(PWideChar(LAbove)) = INVALID_FILE_ATTRIBUTES) and (ExtractFileDir(LAbove) <> LAbove) do
  begin
    LAbove := ExtractFileDir(LAbove);
  end;

  if SyncRootOf(LAbove, LProvider, LStatus) then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsHostSyncFolder, [LFolder]));
  end;

  if not System.SysUtils.DirectoryExists(LParent) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [LParent]));
  end;

  if not IsNtfs(LParent) then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsHostVolume, [LFolder]));
  end;

  var LDrive := UpperCase(Copy(ADrive, 1, 1));
  if ADrive <> '' then
  begin
    LDrive := LDrive + ':';
    if not CharInSet(LDrive[1], ['A'..'Z']) or (Length(ADrive) > 2) or ((Length(ADrive) = 2) and (ADrive[2] <> ':')) then
    begin
      raise EFileSystemError.Create(ffName, SRes(@SVfsHostDrive, [ADrive]));
    end;
  end;

  if System.SysUtils.DirectoryExists(LFolder) and SyncRootOf(LFolder, LProvider, LStatus) then
  begin
    if (LProvider = PROVIDER_NAME) and IsRunning(LStatus) then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsHostRunning, [LFolder]));
    end;

    CleanUp(LFolder);
  end;

  if System.SysUtils.FileExists(LFolder) or
    (System.SysUtils.DirectoryExists(LFolder) and not TDirectory.IsEmpty(LFolder)) then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsHostFolderTaken, [LFolder]));
  end;

  if (LDrive <> '') and (DosTarget(LDrive) <> '') then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsHostDrive, [LDrive]));
  end;

  if not ForceDirectories(LFolder) then
  begin
    RaiseLastOSError;
  end;

  { from here on there is something to take back }
  FFolder := LFolder;
  Connect;
  if LDrive <> '' then
  begin
    if not DefineDosDeviceW(0, PWideChar(LDrive), PWideChar(FFolder)) then
    begin
      RaiseLastOSError;
    end;

    FDrive := LDrive;
  end;
end;

destructor TFolderHost.Destroy;
begin
  Close;
  FPaths.Free;
  FLock.Free;
  inherited;
end;

procedure TFolderHost.CheckSource;
begin
  if hoAllowDecrypted in FOptions then
  begin
    Exit;
  end;

  for var LItem in FFiles.ListAll do
  begin
    if LItem.IsEncrypted then
    begin
      raise EFileSystemError.Create(ffLocked, SRes(@SVfsHostEncrypted, [LItem.Path]));
    end;
  end;
end;

procedure TFolderHost.Connect;
begin
  var LRegistration := Default(TCfRegistration);
  LRegistration.StructSize := SizeOf(LRegistration);
  LRegistration.ProviderName := PROVIDER_NAME;
  LRegistration.ProviderVersion := '1';
  LRegistration.ProviderId := PROVIDER_ID;
  var LPolicies := Default(TCfPolicies);
  LPolicies.StructSize := SizeOf(LPolicies);
  LPolicies.HydrationPrimary := CF_HYDRATION_POLICY_FULL;
  LPolicies.PopulationPrimary := CF_POPULATION_POLICY_FULL;
  var LFlags: Cardinal := CF_REGISTER_FLAG_MARK_IN_SYNC_ON_ROOT;
  if not (hoNamesOnDemand in FOptions) then
  begin
    LFlags := LFlags or CF_REGISTER_FLAG_DISABLE_ON_DEMAND_POPULATION_ON_ROOT;
  end;

  Check(CfRegisterSyncRoot(PWideChar(FFolder), LRegistration, LPolicies, LFlags));
  DenyWriting(FFolder);
  Check(CfConnectSyncRoot(PWideChar(FFolder), @CALLBACKS[0], Self, CF_CONNECT_FLAG_REQUIRE_FULL_FILE_PATH, FConnection));
  FConnected := True;
  if not (hoNamesOnDemand in FOptions) then
  begin
    PlaceNames('/');
  end;
end;

procedure TFolderHost.PlaceNames(const AFolder: string);
begin
  var LItems := FFiles.List(AFolder);
  var LIdentities := NewIdentities(LItems);
  var LPlaces := PlacesOf(LItems, LIdentities, CF_PLACEHOLDER_CREATE_FLAG_DISABLE_ON_DEMAND_POPULATION);
  if LPlaces = nil then
  begin
    Exit;
  end;

  var LDisk := ExcludeTrailingPathDelimiter(FFolder + AFolder.Replace('/', '\'));
  { the API takes a long path with its prefix }
  if Length(LDisk) > 200 then
  begin
    LDisk := '\\?\' + LDisk;
  end;

  Check(CfCreatePlaceholders(PWideChar(LDisk), @LPlaces[0], Length(LPlaces), CF_CREATE_FLAG_STOP_ON_ERROR, nil));
  for var LItem in LItems do
  begin
    if LItem.IsFolder then
    begin
      PlaceNames(LItem.Path);
    end;
  end;
end;

function TFolderHost.Close: Boolean;
begin
  if FDrive <> '' then
  begin
    DefineDosDeviceW(DDD_REMOVE_DEFINITION or DDD_EXACT_MATCH_ON_REMOVE, PWideChar(FDrive), PWideChar(FFolder));
    FDrive := '';
  end;

  if FConnected then
  begin
    FConnected := False;
    CfDisconnectSyncRoot(FConnection);
    { those that are still at it }
    while TInterlocked.CompareExchange(FActive, 0, 0) > 0 do
    begin
      Sleep(1);
    end;
  end;

  Result := (FFolder = '') or RemoveHosted(FFolder);
  if Result then
  begin
    FFolder := '';
  end;
end;

function TFolderHost.PathOf(AInfo: Pointer): string;
begin
  var LInfo: PCfCallbackInfo := AInfo;
  { the root has none }
  if LInfo.FileIdentityLength <> SizeOf(Int64) then
  begin
    Exit('/');
  end;

  FLock.Enter;
  try
    Result := FPaths[Integer(PInt64(LInfo.FileIdentity)^)];
  finally
    FLock.Leave;
  end;
end;

function TFolderHost.NewIdentities(const AItems: TArray<TVirtualFileInfo>): TArray<Int64>;
begin
  Result := nil;
  SetLength(Result, Length(AItems));
  FLock.Enter;
  try
    for var I := 0 to High(AItems) do
    begin
      Result[I] := FPaths.Add(AItems[I].Path);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TFolderHost.Remember(const AProblem: string);
begin
  FLock.Enter;
  try
    FLastProblem := AProblem;
  finally
    FLock.Leave;
  end;
end;

function TFolderHost.GetLastProblem: string;
begin
  FLock.Enter;
  try
    Result := FLastProblem;
  finally
    FLock.Leave;
  end;
end;

procedure TFolderHost.Serve(AType: Integer; AInfo, AParameters: Pointer);
begin
  TInterlocked.Increment(FActive);
  try
    { nothing may leave a function Windows calls }
    try
      case AType of
        CF_CALLBACK_TYPE_FETCH_DATA:
          SendData(AInfo, AParameters);
        CF_CALLBACK_TYPE_FETCH_PLACEHOLDERS:
          SendNames(AInfo);
      else
        begin
          { deleting, renaming: no }
          var LAnswer := Default(TCfAcknowledge);
          LAnswer.ParamSize := SizeOf(LAnswer);
          LAnswer.CompletionStatus := STATUS_CLOUD_FILE_ACCESS_DENIED;
          if AType = CF_CALLBACK_TYPE_NOTIFY_DELETE then
          begin
            Execute(AInfo, CF_OPERATION_TYPE_ACK_DELETE, @LAnswer);
          end
          else
          begin
            Execute(AInfo, CF_OPERATION_TYPE_ACK_RENAME, @LAnswer);
          end;
        end;
      end;
    except
      on E: Exception do
        Remember(E.Message);
    end;
  finally
    TInterlocked.Decrement(FActive);
  end;
end;

procedure TFolderHost.SendData(AInfo, AParameters: Pointer);
begin
  var LInfo: PCfCallbackInfo := AInfo;
  var LFetch: PCfFetchData := AParameters;
  var LAt := LFetch.RequiredFileOffset;
  var LEnd := LAt + LFetch.RequiredLength;
  var LAnswer := Default(TCfTransferData);
  LAnswer.ParamSize := SizeOf(LAnswer);
  try
    var LPath := PathOf(LInfo);
    var LFile := FFiles.Info(LPath);
    if LFile.IsEncrypted and not (hoAllowDecrypted in FOptions) then
    begin
      raise EFileSystemError.Create(ffLocked, SRes(@SVfsHostEncrypted, [LPath]));
    end;

    if LFile.Size <> LInfo.FileSize then
    begin
      raise EFileSystemError.Create(ffConflict, SRes(@SVfsHostChanged, [LPath]));
    end;

    var LStream := FFiles.OpenRead(LPath);
    try
      var LBuffer: TBytes := nil;
      SetLength(LBuffer, PIECE_SIZE);
      LStream.Position := LAt;
      while LAt < LEnd do
      begin
        var LCount: Int64 := LEnd - LAt;
        if LCount > PIECE_SIZE then
        begin
          LCount := PIECE_SIZE;
        end;

        LStream.ReadBuffer(LBuffer[0], LCount);
        LAnswer.Buffer := @LBuffer[0];
        LAnswer.Offset := LAt;
        LAnswer.Length := LCount;
        Check(Execute(LInfo, CF_OPERATION_TYPE_TRANSFER_DATA, @LAnswer));
        Inc(LAt, LCount);
      end;
    finally
      LStream.Free;
    end;
  except
    on E: Exception do
    begin
      Remember(E.Message);
      { the program that waits gets an error at once, not after a minute }
      LAnswer.CompletionStatus := STATUS_CLOUD_FILE_UNSUCCESSFUL;
      LAnswer.Buffer := nil;
      LAnswer.Offset := LAt;
      LAnswer.Length := LEnd - LAt;
      Execute(LInfo, CF_OPERATION_TYPE_TRANSFER_DATA, @LAnswer);
    end;
  end;
end;

procedure TFolderHost.SendNames(AInfo: Pointer);
begin
  var LInfo: PCfCallbackInfo := AInfo;
  var LAnswer := Default(TCfTransferPlaceholders);
  LAnswer.ParamSize := SizeOf(LAnswer);
  try
    var LItems := FFiles.List(PathOf(LInfo));
    var LIdentities := NewIdentities(LItems);
    var LPlaces := PlacesOf(LItems, LIdentities, 0);
    LAnswer.Flags := CF_OPERATION_TRANSFER_PLACEHOLDERS_FLAG_DISABLE_ON_DEMAND_POPULATION;
    LAnswer.TotalCount := Length(LPlaces);
    LAnswer.Count := Length(LPlaces);
    if LPlaces <> nil then
    begin
      LAnswer.Items := @LPlaces[0];
    end;

    Check(Execute(LInfo, CF_OPERATION_TYPE_TRANSFER_PLACEHOLDERS, @LAnswer));
  except
    on E: Exception do
    begin
      Remember(E.Message);
      LAnswer := Default(TCfTransferPlaceholders);
      LAnswer.ParamSize := SizeOf(LAnswer);
      LAnswer.CompletionStatus := STATUS_CLOUD_FILE_UNSUCCESSFUL;
      Execute(LInfo, CF_OPERATION_TYPE_TRANSFER_PLACEHOLDERS, @LAnswer);
    end;
  end;
end;

class function TFolderHost.IsSupported: Boolean;
begin
  Result := TDllLoader.HasSystemLibrary(CLDAPI);
end;

class function TFolderHost.CleanUp(const AFolder: string): Boolean;
begin
  var LFolder := ExcludeTrailingPathDelimiter(TPath.GetFullPath(AFolder));
  if not System.SysUtils.DirectoryExists(LFolder) then
  begin
    RemoveDrives(LFolder);
    Exit(True);
  end;

  var LProvider: string;
  var LStatus: Cardinal;
  if not IsSupported or not SyncRootOf(LFolder, LProvider, LStatus) or (LProvider <> PROVIDER_NAME) or
    IsRunning(LStatus) then
  begin
    Exit(False);
  end;

  { a folder inside one is not one }
  var LAbove: string;
  if SyncRootOf(ExtractFileDir(LFolder), LAbove, LStatus) then
  begin
    Exit(False);
  end;

  RemoveDrives(LFolder);
  Result := RemoveHosted(LFolder);
end;

class function TFolderHost.FreeDrive: string;
begin
  var LUsed := GetLogicalDrives;
  for var I := Ord('Z') downto Ord('D') do
  begin
    Result := Chr(I) + ':';
    if (LUsed and (Cardinal(1) shl (I - Ord('A'))) = 0) and (DosTarget(Result) = '') then
    begin
      Exit;
    end;
  end;

  Result := '';
end;
{$ENDREGION}

initialization
  RegisterResStrings;

finalization
  UnregisterLangStrings(GResStrings);

end.
