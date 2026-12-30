/// <summary>
///   A folder of the disk as a file system (System.VirtualFiles): the program sees what is in it and nothing beside it.
/// </summary>
/// <remarks>
///   What is written is on the disk at once, there is nothing to Commit. A link in the folder (a symbolic link, a
///   junction) leads out of it: it is not listed and not followed, unless the file system was made with
///   ffoFollowLinks. Names Windows' own programs cannot use ('aux.', 'a ') are not listed either.
/// </remarks>
unit System.VirtualFiles.Folder;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.VirtualFiles;
{$ENDREGION}

type
  TFolderOption = (
    /// <summary>Nothing is written.</summary>
    ffoReadOnly,
    /// <summary>Links are followed, also out of the folder. Only for a folder whose contents the program trusts.</summary>
    ffoFollowLinks,
    /// <summary>Makes the folder when it is not there.</summary>
    ffoCreate
  );
  TFolderOptions = set of TFolderOption;

  /// <summary>A folder of the disk.</summary>
  TFolderFileSystem = class(TFileSystemBase)
  strict private
    FRoot: string;
    FOptions: TFolderOptions;
    function Locate(const APath: string; out ADisk: string; out AInfo: TVirtualFileInfo): Boolean;
    function DiskPath(const APath: string): string;
    function IsHiddenLink(const ADisk: string; AAttributes: Integer): Boolean;
    { the disk's place of a path whose folder is there }
    function PlaceFor(const APath: string): string;
  protected
    function GetReadOnly: Boolean; override;
    function DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean; override;
    function DoList(const AFolder: string): TArray<TVirtualFileInfo>; override;
    function DoOpenRead(const APath: string): TStream; override;
    function DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream; override;
    procedure DoCreateFolder(const APath: string); override;
    procedure DoDelete(const APath: string; ARecursive: Boolean); override;
    procedure DoRename(const APath, ANewPath: string; AReplace: Boolean); override;
    procedure DoSetModified(const APath: string; AModifiedUtc: TDateTime); override;
  public
    /// <summary>ffNotFound when the folder is not there (and ffoCreate is not given).</summary>
    constructor Create(const AFolder: string; AOptions: TFolderOptions = []);

    /// <summary>The folder on the disk.</summary>
    property Folder: string read FRoot;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Internal.OsApi,
  System.Lang;
{$ENDREGION}

const
  { ERROR_SHARING_VIOLATION, ERROR_LOCK_VIOLATION: the same numbers wherever OsApi reports them }
  ERROR_SHARED = 32;
  ERROR_LOCKED = 33;

{ what the disk said, as the file systems say it }
procedure RaiseDisk(AError: Cardinal; const APath: string);
begin
  case AError of
    ERROR_SHARED, ERROR_LOCKED:
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
  else
    raise EFileSystemError.Create(ffFailed, APath + ': ' + SysErrorMessage(AError));
  end;
end;

constructor TFolderFileSystem.Create(const AFolder: string; AOptions: TFolderOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FRoot := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
  if not DirectoryExists(FRoot) and not ((ffoCreate in AOptions) and ForceDirectories(FRoot)) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [FRoot]));
  end;
end;

function TFolderFileSystem.GetReadOnly: Boolean;
begin
  Result := ffoReadOnly in FOptions;
end;

function TFolderFileSystem.DiskPath(const APath: string): string;
begin
  if APath = TVirtualPath.Root then
  begin
    Exit(IncludeTrailingPathDelimiter(FRoot));
  end;

  Result := IncludeTrailingPathDelimiter(FRoot) + StringReplace(Copy(APath, 2, MaxInt), '/', PathDelim, [rfReplaceAll]);
end;

function TFolderFileSystem.IsHiddenLink(const ADisk: string; AAttributes: Integer): Boolean;
begin
  Result := ((AAttributes and faSymLink) <> 0) and not (ffoFollowLinks in FOptions) and OsIsLink(ADisk);
end;

function InfoFrom(const ASearch: TSearchRec; const AFolder: string): TVirtualFileInfo;
begin
  Result := Default(TVirtualFileInfo);
  Result.Name := ASearch.Name;
  Result.Path := TVirtualPath.Join(AFolder, ASearch.Name);
  Result.IsFolder := (ASearch.Attr and faDirectory) <> 0;
  if not Result.IsFolder then
  begin
    Result.Size := ASearch.Size;
  end;

  Result.Modified := ASearch.TimeStampUTC;
end;

{ goes down part by part: each has to be there and no link, and gives its name as the disk has it }
function TFolderFileSystem.Locate(const APath: string; out ADisk: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  AInfo := Default(TVirtualFileInfo);
  AInfo.Path := TVirtualPath.Root;
  AInfo.IsFolder := True;
  ADisk := FRoot;
  if APath = TVirtualPath.Root then
  begin
    ADisk := IncludeTrailingPathDelimiter(FRoot);
    Exit(True);
  end;

  for var LPart in Copy(APath, 2, MaxInt).Split(['/']) do
  begin
    if not AInfo.IsFolder then
    begin
      Exit(False);
    end;

    ADisk := IncludeTrailingPathDelimiter(ADisk) + LPart;
    var LSearch: TSearchRec;
    if FindFirst(ADisk, faAnyFile, LSearch) <> 0 then
    begin
      Exit(False);
    end;

    try
      if IsHiddenLink(ADisk, LSearch.Attr) then
      begin
        Exit(False);
      end;

      AInfo := InfoFrom(LSearch, AInfo.Path);
      ADisk := ExtractFilePath(ADisk) + LSearch.Name;
    finally
      FindClose(LSearch);
    end;
  end;

  Result := True;
end;

function TFolderFileSystem.PlaceFor(const APath: string): string;
begin
  var LInfo: TVirtualFileInfo;
  var LParent := TVirtualPath.ParentOf(APath);
  if not Locate(LParent, Result, LInfo) or not LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [LParent]));
  end;

  Result := IncludeTrailingPathDelimiter(Result) + TVirtualPath.NameOf(APath);
end;

function TFolderFileSystem.DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  var LDisk: string;
  Result := Locate(APath, LDisk, AInfo);
end;

function TFolderFileSystem.DoList(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  Result := nil;
  var LDisk: string;
  var LFolder: TVirtualFileInfo;
  if not Locate(AFolder, LDisk, LFolder) or not LFolder.IsFolder then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [AFolder]));
  end;

  LDisk := IncludeTrailingPathDelimiter(LDisk);
  var LCount := 0;
  var LSearch: TSearchRec;
  if FindFirst(LDisk + '*', faAnyFile, LSearch) <> 0 then
  begin
    Exit;
  end;

  try
    repeat
      if (TVirtualPath.NameProblem(LSearch.Name) <> '') or IsHiddenLink(LDisk + LSearch.Name, LSearch.Attr) then
      begin
        Continue;
      end;

      if LCount = Length(Result) then
      begin
        SetLength(Result, LCount * 2 + 16);
      end;

      Result[LCount] := InfoFrom(LSearch, LFolder.Path);
      Inc(LCount);
    until FindNext(LSearch) <> 0;
  finally
    FindClose(LSearch);
  end;

  SetLength(Result, LCount);
end;

function TFolderFileSystem.DoOpenRead(const APath: string): TStream;
begin
  var LDisk: string;
  var LInfo: TVirtualFileInfo;
  if not Locate(APath, LDisk, LInfo) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  if LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFile, [APath]));
  end;

  var LHandle := FileOpen(LDisk, fmOpenRead or fmShareDenyWrite);
  if LHandle = feInvalidHandle then
  begin
    RaiseDisk(GetLastOSError, APath);
  end;

  Result := TFileSystemStream.Create(TFileStream.Create(LHandle, LDisk), Self as IFileSystem, False, nil);
end;

function TFolderFileSystem.DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream;
begin
  var LDisk: string;
  var LInfo: TVirtualFileInfo;
  var LThere := Locate(APath, LDisk, LInfo);
  if LThere and LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsNotAFile, [APath]));
  end;

  if LThere and (AMode = vomCreateNew) then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [APath]));
  end;

  if not LThere then
  begin
    if AMode = vomEdit then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
    end;

    LDisk := PlaceFor(APath);
    { a link of this name that is not shown }
    if System.SysUtils.FileExists(LDisk, False) or DirectoryExists(LDisk, False) then
    begin
      raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [APath]));
    end;
  end;

  { one that is there is opened first and emptied then: it keeps its rights, and stays whole when it cannot be opened }
  var LHandle: THandle;
  if LThere then
  begin
    LHandle := FileOpen(LDisk, fmOpenReadWrite or fmShareExclusive);
  end
  else
  begin
    LHandle := FileCreate(LDisk, fmShareExclusive, 0);
  end;

  if LHandle = feInvalidHandle then
  begin
    RaiseDisk(GetLastOSError, APath);
  end;

  var LStream := TFileStream.Create(LHandle, LDisk);
  try
    if LThere and (AMode = vomReplace) then
    begin
      LStream.Size := 0;
    end;

    if AMode = vomAppend then
    begin
      LStream.Seek(0, soEnd);
    end;
  except
    LStream.Free;
    raise;
  end;

  Result := TFileSystemStream.Create(LStream, Self as IFileSystem, True, nil);
end;

procedure TFolderFileSystem.DoCreateFolder(const APath: string);
begin
  var LDisk := PlaceFor(APath);
  if not CreateDir(LDisk) then
  begin
    var LError := GetLastOSError;
    var LInfo: TVirtualFileInfo;
    { another thread or program was faster }
    if DoTryInfo(APath, LInfo) and LInfo.IsFolder then
    begin
      Exit;
    end;

    RaiseDisk(LError, APath);
  end;
end;

procedure TFolderFileSystem.DoDelete(const APath: string; ARecursive: Boolean);
begin
  var LDisk: string;
  var LInfo: TVirtualFileInfo;
  if not Locate(APath, LDisk, LInfo) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  var LDone: Boolean;
  var LError: Cardinal := 0;
  if not LInfo.IsFolder then
  begin
    LDone := System.SysUtils.DeleteFile(LDisk);
  end
  else if not ARecursive then
  begin
    LDone := RemoveDir(LDisk);
  end
  else
  begin
    { links in it are taken away, not what they lead to }
    try
      TDirectory.Delete(LDisk, True);
      LDone := True;
    except
      on E: EInOutError do
      begin
        LDone := False;
        LError := E.ErrorCode;
      end;
    end;
  end;

  if not LDone then
  begin
    if LError = 0 then
    begin
      LError := GetLastOSError;
    end;

    RaiseDisk(LError, APath);
  end;
end;

procedure TFolderFileSystem.DoRename(const APath, ANewPath: string; AReplace: Boolean);
begin
  var LDisk: string;
  var LInfo: TVirtualFileInfo;
  if not Locate(APath, LDisk, LInfo) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  var LTarget := PlaceFor(ANewPath);
  var LError: Cardinal;
  if not AReplace or LInfo.IsFolder then
  begin
    if not RenameFile(LDisk, LTarget) then
    begin
      RaiseDisk(GetLastOSError, APath);
    end;
  end
  else if not OsMoveFile(LDisk, LTarget, False, LError) then
  begin
    { onto an open file the system says "access denied" }
    if OsIsBusyError(LError) and System.SysUtils.FileExists(LTarget) then
    begin
      var LHandle := FileOpen(LTarget, fmOpenRead or fmShareExclusive);
      if LHandle = feInvalidHandle then
      begin
        LError := GetLastOSError;
      end
      else
      begin
        FileClose(LHandle);
      end;
    end;

    RaiseDisk(LError, ANewPath);
  end;
end;

procedure TFolderFileSystem.DoSetModified(const APath: string; AModifiedUtc: TDateTime);
begin
  var LDisk: string;
  var LInfo: TVirtualFileInfo;
  if not Locate(APath, LDisk, LInfo) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  try
    TFile.SetLastWriteTimeUtc(LDisk, AModifiedUtc);
  except
    on E: EInOutError do
      raise EFileSystemError.Create(ffFailed, E.Message);
  end;
end;

end.
