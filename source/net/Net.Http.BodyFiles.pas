unit Net.Http.BodyFiles;

{ The file a body goes to while it comes in, from its making to its end: it is deleted unless somebody has moved it
  away.

  All of it is portable but one call, the making of a file that must not exist yet (NewFileHandle): the RTL has
  nothing for that. What another system has to give there: created only if new (O_EXCL), not inherited by child
  processes (O_CLOEXEC), and readable by nobody else (0600).

  The bytes are written by one thread at a time (the notice lane of the connection); moving away and deleting may come
  from two, so these are locked. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  Net.Types;
{$ENDREGION}

type
  /// <summary>받은 것을 디스크에 두지 못했다.</summary>
  EBodyFile = class(ENetError)
  strict private
    FIsFull: Boolean;
  public
    constructor Create(const AText: string; AIsFull: Boolean = False);
    /// <summary>디스크가 찼는가(할당량도).</summary>
    property IsFull: Boolean read FIsFull;
  end;

  /// <summary>새 파일을 쓰는 스트림을 만든다. 파일은 아직 없어야 한다.</summary>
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
    /// <summary>폴더는 있어야 한다(BodyFolder). 파일은 Open 이나 첫 Write 가 만든다.</summary>
    constructor Create(const AFolder: string; const AMaker: TBodyStreamMaker = nil);
    /// <summary>옮기지 않았으면 지운다.</summary>
    destructor Destroy; override;
    procedure Open;
    /// <summary>못 쓰면 EBodyFile.</summary>
    procedure Write(const AData: TBytes);
    /// <summary>다 받았다. 이제 다른 쪽이 열 수 있다.</summary>
    procedure Close;
    /// <summary>파일을 옮긴다. 있는 파일은 덮어쓰지 않는다. 거짓이면 파일은 그대로 있고, 다시 해 볼 수 있다.</summary>
    function MoveTo(const ATarget: string): Boolean;
    /// <summary>끝. 옮기지 않은 파일을 지운다. 거짓이면 지우지 못했다(누가 열어 두었다).</summary>
    function Drop: Boolean;
    property FileName: string read FFileName;
    property Size: Int64 read FSize;
  end;

/// <summary>AGiven 이 있으면 그대로(있어야 하는 폴더다), 없으면 AUsual, 그것도 없으면 임시 폴더 아래. 뒤의 둘은 없으면 만든다.</summary>
function BodyFolder(const AGiven, AUsual: string): string;
/// <summary>짐작할 수 없는 이름. 상대가 보낸 것은 아무것도 들어가지 않는다.</summary>
function NewBodyFileName(const AFolder: string): string;
/// <summary>있는 파일이면 실패하고, 자식 프로세스에 물려주지 않는다. 실패하면 EBodyFile.</summary>
function NewBodyStream(const AFileName: string): TFileStream;
/// <summary>이 시스템 오류가 디스크가 찼다는 것인가.</summary>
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
{$MESSAGE ERROR 'Net.Http.BodyFiles: making a file that must be new is not written for this system yet'}
{$ENDIF}

function BodyFolder(const AGiven, AUsual: string): string;
begin
  if AGiven <> '' then
    Exit(AGiven);
  Result := AUsual;
  if Result = '' then
    Result := TPath.Combine(TPath.GetTempPath, 'lumi-uploads');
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
  Result := RenameFile(FFileName, ATarget);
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
