unit Net.Http.BodyFiles;

{ The file a body goes to while it comes in, from its making to its end: it is deleted unless somebody has moved it
  away.

  Two calls differ between the systems. Making a file that must not exist yet (NewFileHandle): created only if new,
  not inherited by child processes, readable by nobody else (on Linux 0600; a file system without permissions, such as
  a Windows disk under WSL, does not keep them). And the move of MoveTo, which must not take the place of a file: on
  Linux rename() would, so renameat2 with RENAME_NOREPLACE, or a hard link where that flag is unknown.

  The bytes are written by one thread at a time (the notice lane of the connection); moving away and deleting may come
  from two, so these are locked. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  Net.Types
  {$IFNDEF MSWINDOWS}, BaseUnix, syscall{$ENDIF};
{$ENDREGION}

type
  /// <summary>What was received could not be stored on disk.</summary>
  EBodyFile = class(ENetError)
  strict private
    FIsFull: Boolean;
  public
    constructor Create(const AText: string; AIsFull: Boolean = False);
    /// <summary>Whether the disk is full (quota too).</summary>
    property IsFull: Boolean read FIsFull;
  end;

  /// <summary>Creates a stream that writes a new file. The file must not exist yet.</summary>
  TBodyStreamMaker = reference to function(const AFileName: string): TStream;

  TBodyFile = class
  strict private
    FLock: TCriticalSection;
    FFolder: string;
    FMaker: TBodyStreamMaker;
    FStream: TStream;
    FFileName: string;
    FSize: Int64;
    FIsOver: Boolean;
    procedure CloseStream;
  protected
    { a rename; False: not possible, and then it is copied }
    function Rename(const ATarget: string): Boolean; virtual;
  public
    /// <summary>The folder must exist (BodyFolder). Open or the first Write creates the file.</summary>
    constructor Create(const AFolder: string; const AMaker: TBodyStreamMaker = nil);
    /// <summary>Deletes it unless it was moved.</summary>
    destructor Destroy; override;
    procedure Open;
    /// <summary>EBodyFile if it cannot be written.</summary>
    procedure Write(const AData: TBytes);
    /// <summary>Everything has been received. Others may now open it.</summary>
    procedure Close;
    /// <summary>Moves the file. An existing file is not overwritten. If False, the file stays and you can try again.</summary>
    function MoveTo(const ATarget: string): Boolean;
    /// <summary>The end. Deletes a file that was not moved. False if it could not be deleted (someone has it open).</summary>
    function Drop: Boolean;
    property FileName: string read FFileName;
    property Size: Int64 read FSize;
  end;

/// <summary>AGiven as is if present (the folder must exist), otherwise AUsual, otherwise under the temp folder. The
/// latter two are created if missing.</summary>
function BodyFolder(const AGiven, AUsual: string): string;
/// <summary>An unguessable name. Nothing sent by the peer goes into it.</summary>
function NewBodyFileName(const AFolder: string): string;
/// <summary>Fails if the file exists, and is not inherited by child processes. EBodyFile on failure.</summary>
function NewBodyStream(const AFileName: string): TFileStream;
/// <summary>Whether this system error means the disk is full.</summary>
function IsDiskFull(AError: Integer): Boolean;

implementation

{$IFDEF MSWINDOWS}
function f_open(AName: PWideChar; AAccess, AShare: Cardinal; ASecurity: Pointer; ACreation, AFlags: Cardinal;
  ATemplate: NativeUInt): THandle; stdcall; external 'kernel32.dll' name 'CreateFileW';

const
  AccessWrite = $40000000;
  ShareRead = 1;
  OnlyNew = 1;
  FlagsNormal = $80;

{ no security attributes: not inherited }
function NewFileHandle(const AFileName: string): THandle;
begin
  Result := f_open(PWideChar(AFileName), AccessWrite, ShareRead, nil, OnlyNew, FlagsNormal, 0);
end;

function IsDiskFull(AError: Integer): Boolean;
begin
  { ERROR_HANDLE_DISK_FULL, ERROR_DISK_FULL, ERROR_DISK_QUOTA_EXCEEDED }
  Result := (AError = 39) or (AError = 112) or (AError = 1295);
end;
{$ELSE}
const
  { the x86-64 values; the rtl units do not declare all of them }
  OpenCloseOnExec = $80000;
  Renameat2Call = 316;
  CurrentFolder = -100;
  RenameNoReplace = 1;

{ 0600 from the start: at no moment may another user read it }
function NewFileHandle(const AFileName: string): THandle;
begin
  var Name := UTF8Encode(AFileName);
  var Handle: cint;
  repeat
    Handle := fpOpen(PAnsiChar(Name), O_WRONLY or O_CREAT or O_EXCL or OpenCloseOnExec, &600);
  until (Handle >= 0) or (fpGetErrno <> ESysEINTR);
  Result := THandle(Handle);
end;

function IsDiskFull(AError: Integer): Boolean;
begin
  Result := (AError = ESysENOSPC) or (AError = ESysEDQUOT);
end;

{ a rename that never takes the place of a file: rename() would. Where the file system does not know the flag, a
  hard link says the same, since it fails on a name that is there }
function RenameToNew(const ASource, ATarget: string): Boolean;
begin
  var Source := UTF8Encode(ASource);
  var Target := UTF8Encode(ATarget);
  if do_syscall(Renameat2Call, TSysParam(CurrentFolder), TSysParam(PAnsiChar(Source)), TSysParam(CurrentFolder),
    TSysParam(PAnsiChar(Target)), TSysParam(RenameNoReplace)) = 0 then
    Exit(True);
  var Reason := fpGetErrno;
  if (Reason <> ESysEINVAL) and (Reason <> ESysENOSYS) and (Reason <> ESysEPERM) then
    Exit(False);
  Result := fpLink(PAnsiChar(Source), PAnsiChar(Target)) = 0;
  if Result then
    fpUnlink(PAnsiChar(Source));
end;

{ Where bodies go when no folder is named. The temporary folder is everybody's here: one folder for each user, which
  nobody else can read, and none at all if somebody else made it first }
function OwnUploadFolder: string;
var
  Info: Stat;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'lumi-uploads-' + IntToStr(fpGetUid));
  var Name := UTF8Encode(Result);
  fpMkdir(PAnsiChar(Name), &700);
  if (fpLstat(PAnsiChar(Name), Info) <> 0) or not fpS_ISDIR(Info.st_mode) or (Info.st_uid <> fpGetUid)
    or (Info.st_mode and &077 <> 0) then
    raise EBodyFile.Create('the upload folder is not ours alone: ' + Result);
end;
{$ENDIF}

function BodyFolder(const AGiven, AUsual: string): string;
begin
  if AGiven <> '' then
    Exit(AGiven);
  Result := AUsual;
  if Result = '' then
  begin
    {$IFDEF MSWINDOWS}
    Result := TPath.Combine(TPath.GetTempPath, 'lumi-uploads');
    {$ELSE}
    Exit(OwnUploadFolder);
    {$ENDIF}
  end;
  ForceDirectories(Result);
end;

function NewBodyFileName(const AFolder: string): string;
begin
  Result := TPath.Combine(AFolder, 'upload-' + TGUID.NewGuid.ToString.Trim(['{', '}']) + '.tmp');
end;

function NewBodyStream(const AFileName: string): TFileStream;
begin
  var Handle := NewFileHandle(AFileName);
  if Handle = THandle(-1) then
  begin
    var Reason := GetLastOSError;
    raise EBodyFile.Create(Format('%s: %s', [AFileName, SysErrorMessage(Reason)]), IsDiskFull(Reason));
  end;
  Result := TFileStream.Create(Handle, AFileName);
end;

{ a virus scanner may have it open for a moment }
function DeleteSurely(const AFileName: string): Boolean;
const
  Tries = 20;
begin
  for var I := 1 to Tries do
  begin
    if System.SysUtils.DeleteFile(AFileName) or not FileExists(AFileName) then
      Exit(True);
    Sleep(10);
  end;
  Result := False;
end;

{ EBodyFile }

constructor EBodyFile.Create(const AText: string; AIsFull: Boolean);
begin
  inherited Create(AText);
  FIsFull := AIsFull;
end;

{ TBodyFile }

constructor TBodyFile.Create(const AFolder: string; const AMaker: TBodyStreamMaker);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FFolder := AFolder;
  FMaker := AMaker;
end;

destructor TBodyFile.Destroy;
begin
  if FLock <> nil then
    Drop;
  FLock.Free;
  inherited;
end;

procedure TBodyFile.Open;
begin
  if (FStream <> nil) or FIsOver then
    Exit;
  var Fresh := NewBodyFileName(FFolder);
  FStream := if Assigned(FMaker) then FMaker(Fresh) else NewBodyStream(Fresh);
  { ours to delete only now that it is ours }
  FFileName := Fresh;
end;

procedure TBodyFile.Write(const AData: TBytes);
begin
  if FIsOver then
    Exit;
  Open;
  var Done := 0;
  while Done < Length(AData) do
  begin
    var Count := FStream.Write(AData[Done], Length(AData) - Done);
    if Count <= 0 then
    begin
      var Reason := GetLastOSError;
      raise EBodyFile.Create(Format('%s: %s', [FFileName, SysErrorMessage(Reason)]), IsDiskFull(Reason));
    end;
    Inc(Done, Count);
    Inc(FSize, Count);
  end;
end;

procedure TBodyFile.CloseStream;
begin
  var Stream := FStream;
  FStream := nil;
  Stream.Free;
end;

procedure TBodyFile.Close;
begin
  FLock.Enter;
  try
    CloseStream;
  finally
    FLock.Leave;
  end;
end;

function TBodyFile.Rename(const ATarget: string): Boolean;
begin
  {$IFDEF MSWINDOWS}
  Result := RenameFile(FFileName, ATarget);
  {$ELSE}
  Result := RenameToNew(FFileName, ATarget);
  {$ENDIF}
end;

function TBodyFile.MoveTo(const ATarget: string): Boolean;
begin
  FLock.Enter;
  try
    if FIsOver or (FFileName = '') or (FStream <> nil) or FileExists(ATarget) then
      Exit(False);
    Result := Rename(ATarget);
    if not Result then
    begin
      { another volume, most likely; a folder that is missing shows here as well }
      var Copied := False;
      try
        var Target := NewBodyStream(ATarget);
        try
          try
            var Source := TFileStream.Create(FFileName, fmOpenRead or fmShareDenyNone);
            try
              Copied := Target.CopyFrom(Source, 0) = FSize;
            finally
              Source.Free;
            end;
          except
            on Exception do;
          end;
        finally
          Target.Free;
          { half a file is worse than none }
          if not Copied then
            System.SysUtils.DeleteFile(ATarget);
        end;
      except
        on Exception do;
      end;
      if not Copied then
        Exit(False);
      DeleteSurely(FFileName);
      Result := True;
    end;
    FIsOver := True;
    FFileName := ATarget;
  finally
    FLock.Leave;
  end;
end;

function TBodyFile.Drop: Boolean;
begin
  FLock.Enter;
  try
    Result := True;
    if FIsOver then
      Exit;
    FIsOver := True;
    try
      CloseStream;
    except
      { of a stand-in; the file goes anyway }
      on Exception do;
    end;
    if FFileName <> '' then
      Result := DeleteSurely(FFileName);
  finally
    FLock.Leave;
  end;
end;

end.
