/// <summary>
///   Several file systems in one tree (<c>TMountFileSystem</c>), and changes laid over one that stays as it is
///   (<c>TOverlayFileSystem</c>). See System.VirtualFiles.
/// </summary>
unit System.VirtualFiles.Mount;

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
  /// <summary>A file system others can be mounted in.</summary>
  IMountTable = interface(IFileSystem)
    ['{3C7D7F52-2E8B-4B69-8F0B-7B1C2B0A6E44}']
    /// <summary>
    ///   Shows a file system as the folder APath (made for it, with those above). What was there is hidden meanwhile. '/'
    ///   gives the tree a root; without one the root has only the mounted folders. With AReadOnly nothing is written to it
    ///   through this tree.
    /// </summary>
    procedure Mount(const APath: string; const AFileSystem: IFileSystem; AReadOnly: Boolean = False);
    /// <summary>Takes it away again; changes that were not committed stay with the file system.</summary>
    procedure Unmount(const APath: string);
    /// <summary>The folders something is mounted at.</summary>
    function MountPoints: TArray<string>;
  end;

  /// <summary>
  ///   Several file systems in one tree. Commit and Rollback go to all of them, one after the other: each is written in
  ///   one step, all together are not. Files are not renamed from one to another; copy them (TVirtualFiles.Copy).
  /// </summary>
  TMountFileSystem = class(TFileSystemBase, IMountTable)
  strict private
    type
      TMounted = record
        Path: string;
        FileSystem: IFileSystem;
        ReadOnly: Boolean;
      end;
  strict private
    FLock: TLightweightMREW;
    { the longest path first: the first that fits is the right one }
    FMounted: TArray<TMounted>;
    function Mounted: TArray<TMounted>;
    { whose path it is, and how it is called there }
    function Route(const APath: string; out AMounted: TMounted; out AInner: string): Boolean;
    function RouteToWrite(const APath: string; out AInner: string): IFileSystem;
    function PathOf(const AMounted: TMounted; const AInner: string): string;
    { a mounted folder, or one above a mounted one }
    function IsPoint(const APath: string; out AName: string): Boolean;
  protected
    function GetHasChanges: Boolean; override;
    function DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean; override;
    function DoList(const AFolder: string): TArray<TVirtualFileInfo>; override;
    function DoOpenRead(const APath: string): TStream; override;
    function DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream; override;
    procedure DoCreateFolder(const APath: string); override;
    procedure DoDelete(const APath: string; ARecursive: Boolean); override;
    procedure DoRename(const APath, ANewPath: string; AReplace: Boolean); override;
    procedure DoSetModified(const APath: string; AModifiedUtc: TDateTime); override;
  public
    procedure Mount(const APath: string; const AFileSystem: IFileSystem; AReadOnly: Boolean = False);
    procedure Unmount(const APath: string);
    function MountPoints: TArray<string>;
    procedure Commit; override;
    procedure Rollback; override;
  end;

  /// <summary>
  ///   A file system that stays as it is, with changes in another one: a file is read from the changes when it is there,
  ///   else from the base. The first change of a file copies it whole into the changes; renaming a folder copies what is in
  ///   it. What was deleted is noted in the file <c>DeletedName</c> at the root of the changes, so that the changes can be
  ///   kept (in a folder, in an archive) and laid over the base again.
  /// </summary>
  TOverlayFileSystem = class(TFileSystemBase)
  public
    const
      /// <summary>The file of the changes that has the deleted paths; no file of the overlay can have this name.</summary>
      DeletedName = '.overlay-deleted';
  strict private
    FBase: IFileSystem;
    FChanges: IFileSystem;
    FLock: TLightweightMREW;
    { keys of paths: of the base nothing is seen from there down }
    FDeleted: TDictionary<string, string>;
    procedure LoadDeleted;
    procedure SaveDeleted;
    procedure NoteDeleted(const APath: string);
    function IsHidden(const APath: string): Boolean;
    function InBase(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
    { the folder in the changes, made as it is in the base }
    procedure NeedFolder(const APath: string);
    procedure CheckName(const APath: string);
  protected
    function GetReadOnly: Boolean; override;
    function GetHasChanges: Boolean; override;
    function DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean; override;
    function DoList(const AFolder: string): TArray<TVirtualFileInfo>; override;
    function DoOpenRead(const APath: string): TStream; override;
    function DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream; override;
    procedure DoCreateFolder(const APath: string); override;
    procedure DoDelete(const APath: string; ARecursive: Boolean); override;
    procedure DoRename(const APath, ANewPath: string; AReplace: Boolean); override;
    procedure DoSetModified(const APath: string; AModifiedUtc: TDateTime); override;
  public
    /// <summary>ABase is only read. AChanges takes what is written; it may have changes of an earlier time.</summary>
    constructor Create(const ABase, AChanges: IFileSystem);
    destructor Destroy; override;

    /// <summary>Commits the file system with the changes; the base stays as it is.</summary>
    procedure Commit; override;
    /// <summary>What the changes' file system forgets, the overlay forgets.</summary>
    procedure Rollback; override;
  end;

resourcestring
  SVfsMountTwice = '이미 연결된 폴더입니다: %s';
  SVfsMountNone = '연결된 폴더가 아닙니다: %s';
  SVfsMountAcross = '서로 다른 파일 시스템 사이에서는 이름을 바꿀 수 없습니다. 복사하십시오: %s';
  SVfsMountPoint = '다른 파일 시스템이 연결된 폴더입니다: %s';

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Lang;
{$ENDREGION}

{$REGION 'TMountFileSystem'}
function TMountFileSystem.Mounted: TArray<TMounted>;
begin
  { the array is never changed, only replaced }
  FLock.BeginRead;
  try
    Result := FMounted;
  finally
    FLock.EndRead;
  end;
end;

procedure TMountFileSystem.Mount(const APath: string; const AFileSystem: IFileSystem; AReadOnly: Boolean);
begin
  var LNew: TMounted;
  LNew.Path := TVirtualPath.Normalize(APath);
  LNew.FileSystem := AFileSystem;
  LNew.ReadOnly := AReadOnly;
  FLock.BeginWrite;
  try
    for var LItem in FMounted do
    begin
      if TVirtualPath.Same(LItem.Path, LNew.Path) then
      begin
        raise EFileSystemError.Create(ffExists, SRes(@SVfsMountTwice, [LNew.Path]));
      end;
    end;

    var LItems := FMounted + [LNew];
    TArray.Sort<TMounted>(LItems, TComparer<TMounted>.Construct(
      function(const ALeft, ARight: TMounted): Integer
      begin
        Result := Length(ARight.Path) - Length(ALeft.Path);
      end));
    FMounted := LItems;
  finally
    FLock.EndWrite;
  end;
end;

procedure TMountFileSystem.Unmount(const APath: string);
begin
  var LPath := TVirtualPath.Normalize(APath);
  FLock.BeginWrite;
  try
    var LItems: TArray<TMounted> := nil;
    for var LItem in FMounted do
    begin
      if not TVirtualPath.Same(LItem.Path, LPath) then
      begin
        LItems := LItems + [LItem];
      end;
    end;

    if Length(LItems) = Length(FMounted) then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsMountNone, [LPath]));
    end;

    FMounted := LItems;
  finally
    FLock.EndWrite;
  end;
end;

function TMountFileSystem.MountPoints: TArray<string>;
begin
  Result := nil;
  for var LItem in Mounted do
  begin
    Result := Result + [LItem.Path];
  end;
end;

function TMountFileSystem.Route(const APath: string; out AMounted: TMounted; out AInner: string): Boolean;
begin
  for var LItem in Mounted do
  begin
    if TVirtualPath.IsWithin(APath, LItem.Path) then
    begin
      AMounted := LItem;
      AInner := APath;
      if LItem.Path <> TVirtualPath.Root then
      begin
        AInner := Copy(APath, Length(LItem.Path) + 1, MaxInt);
      end;

      if AInner = '' then
      begin
        AInner := TVirtualPath.Root;
      end;

      Exit(True);
    end;
  end;

  Result := False;
end;

function TMountFileSystem.RouteToWrite(const APath: string; out AInner: string): IFileSystem;
begin
  var LMounted: TMounted;
  if not Route(APath, LMounted, AInner) or LMounted.ReadOnly or LMounted.FileSystem.ReadOnly then
  begin
    raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsReadOnly));
  end;

  Result := LMounted.FileSystem;
end;

function TMountFileSystem.PathOf(const AMounted: TMounted; const AInner: string): string;
begin
  if AMounted.Path = TVirtualPath.Root then
  begin
    Exit(AInner);
  end;

  if AInner = TVirtualPath.Root then
  begin
    Exit(AMounted.Path);
  end;

  Result := AMounted.Path + AInner;
end;

function TMountFileSystem.IsPoint(const APath: string; out AName: string): Boolean;
begin
  for var LItem in Mounted do
  begin
    if (LItem.Path <> TVirtualPath.Root) and TVirtualPath.IsWithin(LItem.Path, APath) then
    begin
      AName := Copy(LItem.Path, 1, Length(APath));
      Exit(True);
    end;
  end;

  Result := False;
end;

function TMountFileSystem.GetHasChanges: Boolean;
begin
  for var LItem in Mounted do
  begin
    if LItem.FileSystem.HasChanges then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TMountFileSystem.DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  AInfo := Default(TVirtualFileInfo);
  var LMounted: TMounted;
  var LInner: string;
  if Route(APath, LMounted, LInner) and LMounted.FileSystem.TryInfo(LInner, AInfo) then
  begin
    AInfo.Path := PathOf(LMounted, AInfo.Path);
    AInfo.Name := TVirtualPath.NameOf(AInfo.Path);
    var LPoint: string;
    if AInfo.IsFolder or not IsPoint(APath, LPoint) then
    begin
      Exit(True);
    end;

    { a file where a folder above a mounted one has to be: it is hidden }
    AInfo := Default(TVirtualFileInfo);
  end;

  AInfo.IsFolder := True;
  if APath = TVirtualPath.Root then
  begin
    AInfo.Path := APath;
    Exit(True);
  end;

  Result := IsPoint(APath, AInfo.Path);
  AInfo.Name := TVirtualPath.NameOf(AInfo.Path);
end;

function TMountFileSystem.DoList(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  Result := nil;
  var LPoints := TDictionary<string, string>.Create;
  try
    var LDepth := Length(AFolder) + 1;
    if AFolder = TVirtualPath.Root then
    begin
      LDepth := 1;
    end;

    for var LItem in Mounted do
    begin
      if (Length(LItem.Path) > LDepth) and TVirtualPath.IsWithin(LItem.Path, AFolder) then
      begin
        var LName := Copy(LItem.Path, LDepth + 1, MaxInt);
        var LSlash := Pos('/', LName);
        if LSlash > 0 then
        begin
          SetLength(LName, LSlash - 1);
        end;

        LPoints.AddOrSetValue(TVirtualPath.Key(LName), LName);
      end;
    end;

    var LMounted: TMounted;
    var LInner: string;
    if Route(AFolder, LMounted, LInner) and LMounted.FileSystem.FolderExists(LInner) then
    begin
      Result := LMounted.FileSystem.List(LInner);
      var LCount := 0;
      for var I := 0 to High(Result) do
      begin
        { a mounted one hides what is there; the folder above one is the same as the one that is there }
        if LPoints.ContainsKey(TVirtualPath.Key(Result[I].Name)) then
        begin
          Continue;
        end;

        Result[LCount] := Result[I];
        Result[LCount].Path := TVirtualPath.Join(AFolder, Result[I].Name);
        Inc(LCount);
      end;

      SetLength(Result, LCount);
    end;

    for var LName in LPoints.Values do
    begin
      var LInfo: TVirtualFileInfo;
      if DoTryInfo(TVirtualPath.Join(AFolder, LName), LInfo) then
      begin
        Result := Result + [LInfo];
      end;
    end;
  finally
    LPoints.Free;
  end;
end;

function TMountFileSystem.DoOpenRead(const APath: string): TStream;
begin
  var LMounted: TMounted;
  var LInner: string;
  if not Route(APath, LMounted, LInner) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  Result := LMounted.FileSystem.OpenRead(LInner);
end;

function TMountFileSystem.DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream;
begin
  var LName, LInner: string;
  if IsPoint(APath, LName) then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsNotAFile, [APath]));
  end;

  var LFileSystem := RouteToWrite(APath, LInner);
  Result := LFileSystem.OpenWrite(LInner, AMode);
end;

procedure TMountFileSystem.DoCreateFolder(const APath: string);
begin
  var LInner: string;
  var LFileSystem := RouteToWrite(APath, LInner);
  LFileSystem.CreateFolder(LInner);
end;

procedure TMountFileSystem.DoDelete(const APath: string; ARecursive: Boolean);
begin
  var LName, LInner: string;
  if IsPoint(APath, LName) then
  begin
    raise EFileSystemError.Create(ffBusy, SRes(@SVfsMountPoint, [LName]));
  end;

  var LFileSystem := RouteToWrite(APath, LInner);
  LFileSystem.Delete(LInner, ARecursive);
end;

procedure TMountFileSystem.DoRename(const APath, ANewPath: string; AReplace: Boolean);
begin
  var LName, LInner, LNewInner: string;
  if IsPoint(APath, LName) then
  begin
    raise EFileSystemError.Create(ffBusy, SRes(@SVfsMountPoint, [LName]));
  end;

  var LFrom := RouteToWrite(APath, LInner);
  var LTo := RouteToWrite(ANewPath, LNewInner);
  if LFrom <> LTo then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsMountAcross, [ANewPath]));
  end;

  LFrom.Rename(LInner, LNewInner, AReplace);
end;

procedure TMountFileSystem.DoSetModified(const APath: string; AModifiedUtc: TDateTime);
begin
  var LInner: string;
  var LFileSystem := RouteToWrite(APath, LInner);
  LFileSystem.SetModified(LInner, AModifiedUtc);
end;

procedure TMountFileSystem.Commit;
begin
  for var LItem in Mounted do
  begin
    if LItem.FileSystem.HasChanges and not LItem.ReadOnly then
    begin
      LItem.FileSystem.Commit;
    end;
  end;
end;

procedure TMountFileSystem.Rollback;
begin
  for var LItem in Mounted do
  begin
    if LItem.FileSystem.HasChanges and not LItem.ReadOnly then
    begin
      LItem.FileSystem.Rollback;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TOverlayFileSystem'}
constructor TOverlayFileSystem.Create(const ABase, AChanges: IFileSystem);
begin
  inherited Create;
  FBase := ABase;
  FChanges := AChanges;
  FDeleted := TDictionary<string, string>.Create;
  LoadDeleted;
end;

destructor TOverlayFileSystem.Destroy;
begin
  FDeleted.Free;
  inherited;
end;

procedure TOverlayFileSystem.LoadDeleted;
begin
  FDeleted.Clear;
  if not FChanges.FileExists('/' + DeletedName) then
  begin
    Exit;
  end;

  for var LLine in FChanges.ReadText('/' + DeletedName).Split([#10]) do
  begin
    var LPath, LReason: string;
    if (LLine <> '') and TVirtualPath.TryNormalize(LLine, LPath, LReason) then
    begin
      FDeleted.AddOrSetValue(TVirtualPath.Key(LPath), LPath);
    end;
  end;
end;

procedure TOverlayFileSystem.SaveDeleted;
begin
  var LText := TStringBuilder.Create;
  try
    for var LPath in FDeleted.Values do
    begin
      LText.Append(LPath).Append(#10);
    end;

    FChanges.WriteText('/' + DeletedName, LText.ToString);
  finally
    LText.Free;
  end;
end;

{ called with the lock held }
function TOverlayFileSystem.IsHidden(const APath: string): Boolean;
begin
  if FDeleted.Count = 0 then
  begin
    Exit(False);
  end;

  var LPath := TVirtualPath.Key(APath);
  while LPath <> TVirtualPath.Root do
  begin
    if FDeleted.ContainsKey(LPath) then
    begin
      Exit(True);
    end;

    LPath := TVirtualPath.ParentOf(LPath);
  end;

  Result := False;
end;

function TOverlayFileSystem.InBase(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  FLock.BeginRead;
  try
    Result := not IsHidden(APath) and FBase.TryInfo(APath, AInfo);
  finally
    FLock.EndRead;
  end;
end;

procedure TOverlayFileSystem.NoteDeleted(const APath: string);
begin
  FLock.BeginWrite;
  try
    var LInfo: TVirtualFileInfo;
    if IsHidden(APath) or not FBase.TryInfo(APath, LInfo) then
    begin
      Exit;
    end;

    { those below are said with it }
    for var LKey in FDeleted.Keys.ToArray do
    begin
      if TVirtualPath.IsWithin(LKey, TVirtualPath.Key(APath)) then
      begin
        FDeleted.Remove(LKey);
      end;
    end;

    FDeleted.Add(TVirtualPath.Key(APath), APath);
    SaveDeleted;
  finally
    FLock.EndWrite;
  end;
end;

procedure TOverlayFileSystem.CheckName(const APath: string);
begin
  if TVirtualPath.Same(APath, '/' + DeletedName) then
  begin
    raise EFileSystemError.Create(ffName, SRes(@SVfsBadName, [APath, SRes(@SVfsNameReserved)]));
  end;
end;

function TOverlayFileSystem.GetReadOnly: Boolean;
begin
  Result := FChanges.ReadOnly;
end;

function TOverlayFileSystem.GetHasChanges: Boolean;
begin
  Result := FChanges.HasChanges;
end;

function TOverlayFileSystem.DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  if TVirtualPath.Same(APath, '/' + DeletedName) then
  begin
    AInfo := Default(TVirtualFileInfo);
    Exit(False);
  end;

  Result := FChanges.TryInfo(APath, AInfo) or InBase(APath, AInfo);
end;

function TOverlayFileSystem.DoList(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  Result := nil;
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    if FChanges.FolderExists(AFolder) then
    begin
      for var LItem in FChanges.List(AFolder) do
      begin
        if TVirtualPath.Same(LItem.Path, '/' + DeletedName) then
        begin
          Continue;
        end;

        LSeen.Add(TVirtualPath.Key(LItem.Name), True);
        Result := Result + [LItem];
      end;
    end;

    var LInfo: TVirtualFileInfo;
    if InBase(AFolder, LInfo) and LInfo.IsFolder then
    begin
      var LItems := FBase.List(AFolder);
      var LCount := Length(Result);
      SetLength(Result, LCount + Length(LItems));
      FLock.BeginRead;
      try
        for var LItem in LItems do
        begin
          var LKey := TVirtualPath.Key(LItem.Name);
          if not LSeen.ContainsKey(LKey) and
            not FDeleted.ContainsKey(TVirtualPath.Key(TVirtualPath.Join(AFolder, LItem.Name))) then
          begin
            Result[LCount] := LItem;
            Inc(LCount);
          end;
        end;
      finally
        FLock.EndRead;
      end;

      SetLength(Result, LCount);
    end;
  finally
    LSeen.Free;
  end;
end;

function TOverlayFileSystem.DoOpenRead(const APath: string): TStream;
begin
  CheckName(APath);
  var LInfo: TVirtualFileInfo;
  if not FChanges.TryInfo(APath, LInfo) and InBase(APath, LInfo) then
  begin
    Exit(FBase.OpenRead(APath));
  end;

  Result := FChanges.OpenRead(APath);
end;

procedure TOverlayFileSystem.NeedFolder(const APath: string);
begin
  var LInfo: TVirtualFileInfo;
  if FChanges.TryInfo(APath, LInfo) then
  begin
    Exit;
  end;

  if not InBase(APath, LInfo) or not LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;

  { with the letters the base has }
  FChanges.CreateFolder(LInfo.Path);
end;

function TOverlayFileSystem.DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream;
begin
  CheckName(APath);
  var LInfo: TVirtualFileInfo;
  if FChanges.TryInfo(APath, LInfo) then
  begin
    Exit(FChanges.OpenWrite(APath, AMode));
  end;

  var LBelow := InBase(APath, LInfo);
  if LBelow and LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsNotAFile, [APath]));
  end;

  if LBelow and (AMode = vomCreateNew) then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [APath]));
  end;

  NeedFolder(TVirtualPath.ParentOf(APath));
  if LBelow and (AMode in [vomEdit, vomAppend]) then
  begin
    TVirtualFiles.Copy(FBase, APath, FChanges, LInfo.Path);
  end;

  Result := FChanges.OpenWrite(if LBelow then LInfo.Path else APath, AMode);
end;

procedure TOverlayFileSystem.DoCreateFolder(const APath: string);
begin
  CheckName(APath);
  NeedFolder(TVirtualPath.ParentOf(APath));
  FChanges.CreateFolder(APath);
end;

procedure TOverlayFileSystem.DoDelete(const APath: string; ARecursive: Boolean);
begin
  var LInfo: TVirtualFileInfo;
  if FChanges.TryInfo(APath, LInfo) then
  begin
    FChanges.Delete(APath, ARecursive);
  end;

  NoteDeleted(APath);
end;

procedure TOverlayFileSystem.DoRename(const APath, ANewPath: string; AReplace: Boolean);
begin
  CheckName(ANewPath);
  var LInfo: TVirtualFileInfo;
  var LBelow := InBase(APath, LInfo);
  NeedFolder(TVirtualPath.ParentOf(ANewPath));
  if not LBelow then
  begin
    { all of it is in the changes }
    FChanges.Rename(APath, ANewPath, AReplace);
    Exit;
  end;

  { what the base has of it goes up; what is there already is the newer one }
  if LInfo.IsFolder then
  begin
    FChanges.CreateFolder(LInfo.Path);
    for var LItem in ListAll(APath) do
    begin
      var LThere: TVirtualFileInfo;
      if FChanges.TryInfo(LItem.Path, LThere) then
      begin
        Continue;
      end;

      if LItem.IsFolder then
      begin
        FChanges.CreateFolder(LItem.Path);
      end
      else
      begin
        TVirtualFiles.Copy(FBase, LItem.Path, FChanges, LItem.Path);
      end;
    end;
  end
  else if not FChanges.FileExists(APath) then
  begin
    NeedFolder(TVirtualPath.ParentOf(APath));
    TVirtualFiles.Copy(FBase, APath, FChanges, LInfo.Path);
  end;

  FChanges.Rename(APath, ANewPath, AReplace);
  NoteDeleted(APath);
end;

procedure TOverlayFileSystem.DoSetModified(const APath: string; AModifiedUtc: TDateTime);
begin
  var LInfo: TVirtualFileInfo;
  if not FChanges.TryInfo(APath, LInfo) and InBase(APath, LInfo) then
  begin
    if LInfo.IsFolder then
    begin
      FChanges.CreateFolder(LInfo.Path);
    end
    else
    begin
      NeedFolder(TVirtualPath.ParentOf(APath));
      TVirtualFiles.Copy(FBase, APath, FChanges, LInfo.Path);
    end;
  end;

  FChanges.SetModified(APath, AModifiedUtc);
end;

procedure TOverlayFileSystem.Commit;
begin
  FChanges.Commit;
end;

procedure TOverlayFileSystem.Rollback;
begin
  FChanges.Rollback;
  FLock.BeginWrite;
  try
    LoadDeleted;
  finally
    FLock.EndWrite;
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  VfsMountResStrings: array[0..3] of TResStringItem;

initialization
  VfsMountResStrings[0].Res := @SVfsMountTwice; VfsMountResStrings[0].Name := 'SVfsMountTwice';
  VfsMountResStrings[1].Res := @SVfsMountNone; VfsMountResStrings[1].Name := 'SVfsMountNone';
  VfsMountResStrings[2].Res := @SVfsMountAcross; VfsMountResStrings[2].Name := 'SVfsMountAcross';
  VfsMountResStrings[3].Res := @SVfsMountPoint; VfsMountResStrings[3].Name := 'SVfsMountPoint';
  RegisterLangStrings('System.VirtualFiles.Mount', VfsMountResStrings);

finalization
  UnregisterLangStrings(VfsMountResStrings);

end.
