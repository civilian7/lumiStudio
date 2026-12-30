unit Vcl.Shell.VirtualFiles;

{ Files that are not on the disk (in an archive, a database, on a server) dragged out to Explorer: it gets only names
  and sizes, and each file's contents when it asks for them, which it then writes to where they were dropped - no copy
  in the temporary folder (the shell's "virtual files": CFSTR_FILEDESCRIPTOR and CFSTR_FILECONTENTS). Most other
  programs take only files on the disk: for them the caller may give a data object of such files, to which everything is
  passed on then. The simplest use is DragVirtualFilesOut. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.ActiveX;
{$ENDREGION}

type
  { one file or folder that is offered. Name: below the folder it is dropped on, with '\' }
  TVirtualFile = record
    Name: string;
    Folder: Boolean;
    { the caller's own; -1: a folder that only the names of others have }
    Index: Integer;
    { exactly what will be written }
    Size: Int64;
    { 0: not known }
    Modified: TDateTime;
    constructor Create(const AName: string; AIndex: Integer; ASize: Int64; AModified: TDateTime = 0;
      AFolder: Boolean = False);
  end;

  { writes the contents of AFile to AStream, from the beginning to the end, on a thread of its own; two files may be
    asked for at once. An exception: the target sees an error, not half a file. The stream raises EAbort when the target
    wants no more }
  TVirtualFileWrite = reference to procedure(const AFile: TVirtualFile; AStream: TStream);

  TVirtualFilesData = class(TInterfacedObject, IDataObject, IDataObjectAsyncCapability)
  private
    FFiles: IDataObject;
    FMoveFiles: Boolean;
    FEntries: TArray<TVirtualFile>;
    FWrite: TVirtualFileWrite;
    FWanted: TFunc<Boolean>;
    FDropped: Boolean;
    FVirtualDrop: Boolean;
    FZone: Integer;
    FAsync: Boolean;
    FInOperation: Boolean;
    FDescriptorFormat: Word;
    FContentsFormat: Word;
    FEffectFormat: Word;
    FZoneFormat: Word;
    FFileFormats: TArray<Word>;
    function Descriptors: HGLOBAL;
    function OpenEntry(AIndex: Integer; out AStream: Pointer): HRESULT;
  public
    { AFiles: as WithFolders gives them; nil: there are no virtual files, only AOnDisk. AOnDisk: for other targets
      (ShellDataObject); nil: they get nothing. AWanted: is what is under the pointer a target of virtual files; nil:
      each is }
    constructor Create(const AFiles: TArray<TVirtualFile>; const AWrite: TVirtualFileWrite;
      const AOnDisk: IDataObject = nil; const AWanted: TFunc<Boolean> = nil);
    { the files with the folders their names have, each before what is in it. False: they cannot be offered - a name
      that is too long for the shell (260), leaves the folder, or is there twice }
    class function WithFolders(const AFiles: TArray<TVirtualFile>; out AAll: TArray<TVirtualFile>): Boolean; static;
    { whether the target under the pointer gets virtual files }
    function IsVirtual: Boolean;
    { the button was let go: what was answered now stays. True: virtual files, no files on the disk are needed }
    function Drop: Boolean;
    { other files on the disk in place of those the drag began with, on the drive they are dropped on: the target is
      asked to move them. Before the drop is told }
    procedure ReplaceFiles(const AFiles: IDataObject);

    { the mark of the web the files get (3: from the Internet); -1: none }
    property Zone: Integer read FZone write FZone;

    function GetData(constref pformatetcIn: FORMATETC; out pmedium: STGMEDIUM): HRESULT; stdcall;
    function GetDataHere(constref pformatetc: FORMATETC; out pmedium: STGMEDIUM): HRESULT; stdcall;
    function QueryGetData(constref pformatetc: FORMATETC): HRESULT; stdcall;
    function GetCanonicalFormatEtc(constref pformatectIn: FORMATETC; out pformatetcOut: FORMATETC): HRESULT; stdcall;
    function SetData(constref pformatetc: FORMATETC; var pmedium: STGMEDIUM; fRelease: BOOL): HRESULT; stdcall;
    function EnumFormatEtc(dwDirection: Longint; out ppenumFormatEtc: IEnumFORMATETC): HRESULT; stdcall;
    function DAdvise(constref pformatetc: FORMATETC; aAdvf: Longint; const pAdvSink: IAdviseSink;
      out pdwConnection: Longint): HRESULT; stdcall;
    function DUnadvise(dwConnection: Longint): HRESULT; stdcall;
    function EnumDAdvise(out ppenumAdvise: IEnumSTATDATA): HRESULT; stdcall;

    function SetAsyncMode(fDoOpAsync: BOOL): HRESULT; stdcall;
    function GetAsyncMode(out pfIsOpAsync: BOOL): HRESULT; stdcall;
    function StartOperation(pbcReserved: IBindCtx): HRESULT; stdcall;
    function InOperation(out pfInAsyncOp: BOOL): HRESULT; stdcall;
    function EndOperation(aHResult: HRESULT; pbcReserved: IBindCtx; dwEffects: Cardinal): HRESULT; stdcall;
  end;

{ drags the files out with OLE until the button is let go: the effect the target took, DROPEFFECT_COPY or
  DROPEFFECT_NONE. Called while the left button is down (a control's drag start). Explorer copies on after this has
  returned: what AWrite reads from has to live as long as AWrite does. EArgumentException: see WithFolders }
function DragVirtualFilesOut(const AFiles: TArray<TVirtualFile>; const AWrite: TVirtualFileWrite): DWORD;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Generics.Collections,
  Winapi.ShlObj,
  Vcl.Shell.DragFiles;
{$ENDREGION}

const
  { FD_ATTRIBUTES, FD_WRITESTIME, FD_FILESIZE, FD_PROGRESSUI, FD_UNICODE }
  DescriptorFlags = Cardinal($00000004 or $00000020 or $00000040 or $00004000 or $80000000);
  { a file's name in a descriptor, with its end }
  NameRoom = 260;

type
  { the writing end of the pipe }
  TPipeWriter = class(TStream)
  private
    FPipe: THandle;
    FCount: Int64;
  public
    constructor Create(APipe: THandle);
    function Read(var ABuffer; ACount: Longint): Longint; override;
    function Write(const ABuffer; ACount: Longint): Longint; override;
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
  end;

  { one file's contents: a thread writes into a pipe, Explorer reads from it }
  TEntryStream = class(TInterfacedObject, IStream)
  private
    { it keeps what writes }
    FOwner: IDataObject;
    FRead: THandle;
    FWrite: THandle;
    FSize: Int64;
    FPosition: Int64;
    { all was written; set before the thread ends }
    FComplete: Boolean;
    FWorker: TThread;
    function Fill(ABuffer: PByte; ACount: Cardinal): Cardinal;
  public
    constructor Create(const AOwner: IDataObject; const AWrite: TVirtualFileWrite;
      const AFile: TVirtualFile);
    destructor Destroy; override;
    function Read(pv: Pointer; cb: DWORD; pcbRead: PDWORD): HRESULT; stdcall;
    function Write(pv: Pointer; cb: DWORD; pcbWritten: PDWORD): HRESULT; stdcall;
    function Seek(dlibMove: LargeInt; dwOrigin: DWORD; out libNewPosition: LargeUInt): HRESULT; stdcall;
    function SetSize(libNewSize: LargeUInt): HRESULT; stdcall;
    function CopyTo(stm: IStream; cb: LargeUInt; out cbRead: LargeUInt; out cbWritten: LargeUInt): HRESULT; stdcall;
    function Commit(grfCommitFlags: DWORD): HRESULT; stdcall;
    function Revert: HRESULT; stdcall;
    function LockRegion(libOffset: LargeUInt; cb: LargeUInt; dwLockType: DWORD): HRESULT; stdcall;
    function UnlockRegion(libOffset: LargeUInt; cb: LargeUInt; dwLockType: DWORD): HRESULT; stdcall;
    function Stat(out statstg: TStatStg; grfStatFlag: DWORD): HRESULT; stdcall;
    function Clone(out stm: IStream): HRESULT; stdcall;
  end;

{ TPipeWriter }

constructor TPipeWriter.Create(APipe: THandle);
begin
  inherited Create;
  FPipe := APipe;
end;

function TPipeWriter.Read(var ABuffer; ACount: Longint): Longint;
begin
  Result := 0;
end;

function TPipeWriter.Write(const ABuffer; ACount: Longint): Longint;
begin
  var Place := PByte(@ABuffer);
  var Left := ACount;
  while Left > 0 do
  begin
    var Written: DWORD := 0;
    { fails when the reader has gone }
    if not WriteFile(FPipe, Place^, Left, Written, nil) then
      Abort;
    Inc(Place, Written);
    Dec(Left, Written);
  end;
  Inc(FCount, ACount);
  Result := ACount;
end;

function TPipeWriter.Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64;
begin
  Result := FCount;
end;

{ TEntryStream }

constructor TEntryStream.Create(const AOwner: IDataObject; const AWrite: TVirtualFileWrite; const AFile: TVirtualFile);
begin
  inherited Create;
  FOwner := AOwner;
  FSize := AFile.Size;
  if not CreatePipe(FRead, FWrite, nil, 1 shl 20) then
    RaiseLastOSError;
  var Writer := AWrite;
  var Entry := AFile;
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        var Pipe := TPipeWriter.Create(FWrite);
        try
          Writer(Entry, Pipe);
          FComplete := True;
        except
          { the reader gets STG_E_READFAULT }
        end;
        Pipe.Free;
      finally
        { the reader sees the end }
        CloseHandle(FWrite);
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FWorker.Start;
end;

destructor TEntryStream.Destroy;
begin
  { a writer that waits for room fails now }
  if FRead <> 0 then
    CloseHandle(FRead);
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FWorker.Free;
  end;
  inherited;
end;

function TEntryStream.Fill(ABuffer: PByte; ACount: Cardinal): Cardinal;
begin
  Result := 0;
  while Result < ACount do
  begin
    var Got: DWORD := 0;
    if not ReadFile(FRead, ABuffer[Result], ACount - Result, Got, nil) or (Got = 0) then
      Break;
    Inc(Result, Got);
  end;
end;

function TEntryStream.Read(pv: Pointer; cb: DWORD; pcbRead: PDWORD): HRESULT;
begin
  if pcbRead <> nil then
    pcbRead^ := 0;
  var Got := Fill(pv, cb);
  Inc(FPosition, Got);
  { the checksum is compared after the last byte: that one is not given before it is known to be right }
  if (Got < cb) or (FPosition >= FSize) then
  begin
    FWorker.WaitFor;
    if not FComplete or (FPosition <> FSize) then
      Exit(STG_E_READFAULT);
  end;
  if pcbRead <> nil then
    pcbRead^ := Got;
  Result := if Got = cb then S_OK else S_FALSE;
end;

function TEntryStream.Seek(dlibMove: LargeInt; dwOrigin: DWORD; out libNewPosition: LargeUInt): HRESULT;
begin
  libNewPosition := FPosition;
  { only where it is already }
  var Target := case dwOrigin of STREAM_SEEK_SET: dlibMove; STREAM_SEEK_CUR: FPosition + dlibMove; else FSize + dlibMove;
  Result := if Target = FPosition then S_OK else STG_E_INVALIDFUNCTION;
end;

function TEntryStream.Stat(out statstg: TStatStg; grfStatFlag: DWORD): HRESULT;
begin
  statstg := Default(TStatStg);
  statstg.dwType := 2; { STGTY_STREAM }
  statstg.cbSize := LargeUInt(FSize);
  Result := S_OK;
end;

function TEntryStream.CopyTo(stm: IStream; cb: LargeUInt; out cbRead: LargeUInt; out cbWritten: LargeUInt): HRESULT;
begin
  cbRead := 0;
  cbWritten := 0;
  var Buffer: TBytes;
  SetLength(Buffer, 1 shl 16);
  while cb > 0 do
  begin
    var Got: DWORD := 0;
    var Wanted: DWORD := if cb > LargeUInt(Length(Buffer)) then DWORD(Length(Buffer)) else DWORD(cb);
    Result := Read(@Buffer[0], Wanted, @Got);
    if Failed(Result) then
      Exit;
    if Got = 0 then
      Break;
    var Written: DWORD := 0;
    Result := stm.Write(@Buffer[0], Got, @Written);
    if Failed(Result) then
      Exit;
    Inc(cbRead, Got);
    Inc(cbWritten, Written);
    Dec(cb, Got);
  end;
  Result := S_OK;
end;

function TEntryStream.Write(pv: Pointer; cb: DWORD; pcbWritten: PDWORD): HRESULT;
begin
  Result := STG_E_ACCESSDENIED;
end;

function TEntryStream.SetSize(libNewSize: LargeUInt): HRESULT;
begin
  Result := STG_E_ACCESSDENIED;
end;

function TEntryStream.Commit(grfCommitFlags: DWORD): HRESULT;
begin
  Result := S_OK;
end;

function TEntryStream.Revert: HRESULT;
begin
  Result := S_OK;
end;

function TEntryStream.LockRegion(libOffset: LargeUInt; cb: LargeUInt; dwLockType: DWORD): HRESULT;
begin
  Result := STG_E_INVALIDFUNCTION;
end;

function TEntryStream.UnlockRegion(libOffset: LargeUInt; cb: LargeUInt; dwLockType: DWORD): HRESULT;
begin
  Result := STG_E_INVALIDFUNCTION;
end;

function TEntryStream.Clone(out stm: IStream): HRESULT;
begin
  stm := nil;
  Result := E_NOTIMPL;
end;

{ TVirtualFile }

constructor TVirtualFile.Create(const AName: string; AIndex: Integer; ASize: Int64; AModified: TDateTime;
  AFolder: Boolean);
begin
  Name := AName;
  Index := AIndex;
  Size := ASize;
  Modified := AModified;
  Folder := AFolder;
end;

{ TVirtualFilesData }

constructor TVirtualFilesData.Create(const AFiles: TArray<TVirtualFile>; const AWrite: TVirtualFileWrite;
  const AOnDisk: IDataObject; const AWanted: TFunc<Boolean>);
begin
  inherited Create;
  FEntries := AFiles;
  FWrite := AWrite;
  FWanted := AWanted;
  FZone := -1;
  FAsync := True;
  FFiles := AOnDisk;
  { an empty one keeps what the shell stores in the object of a drag }
  if FFiles = nil then
  begin
    var Empty: Pointer := nil;
    if Failed(SHCreateDataObject(nil, 0, nil, nil, IDataObject, Empty)) then
      raise EOutOfMemory.Create('SHCreateDataObject');
    FFiles := IDataObject(Empty);
    IDataObject(Empty)._Release;
  end;
  FDescriptorFormat := RegisterClipboardFormat('FileGroupDescriptorW');
  FContentsFormat := RegisterClipboardFormat('FileContents');
  FEffectFormat := RegisterClipboardFormat('Preferred DropEffect');
  FZoneFormat := RegisterClipboardFormat('ZoneIdentifier');
  FFileFormats := [CF_HDROP, RegisterClipboardFormat('Shell IDList Array'), RegisterClipboardFormat('FileName'),
    RegisterClipboardFormat('FileNameW')];
end;

class function TVirtualFilesData.WithFolders(const AFiles: TArray<TVirtualFile>;
  out AAll: TArray<TVirtualFile>): Boolean;
begin
  AAll := nil;
  Result := False;
  { name -> is it a folder }
  var Seen := TDictionary<string, Boolean>.Create;
  var Entries := TList<TVirtualFile>.Create;
  try
    for var Item in AFiles do
    begin
      if (Item.Name = '') or (Length(Item.Name) >= NameRoom) or (Item.Size < 0) then
        Exit;
      for var Part in Item.Name.Split(['\']) do
        if (Part = '') or (Part = '.') or (Part = '..') or (Part.IndexOfAny(['/', ':']) >= 0) then
          Exit;

      { the folders above it first, each once }
      var IsFolder: Boolean;
      var Cut := Item.Name.IndexOf('\');
      while Cut >= 0 do
      begin
        var Above := Copy(Item.Name, 1, Cut);
        if not Seen.TryGetValue(Above.ToUpper, IsFolder) then
        begin
          Seen.Add(Above.ToUpper, True);
          Entries.Add(TVirtualFile.Create(Above, -1, 0, 0, True));
        end
        else if not IsFolder then
          Exit;
        Cut := Item.Name.IndexOf('\', Cut + 1);
      end;

      if Seen.TryGetValue(Item.Name.ToUpper, IsFolder) then
      begin
        if IsFolder and Item.Folder then
          Continue;
        Exit;
      end;
      Seen.Add(Item.Name.ToUpper, Item.Folder);
      Entries.Add(Item);
    end;
    AAll := Entries.ToArray;
    Result := True;
  finally
    Entries.Free;
    Seen.Free;
  end;
end;

function TVirtualFilesData.IsVirtual: Boolean;
begin
  Result := if FDropped then FVirtualDrop else (FEntries <> nil) and (not Assigned(FWanted) or FWanted());
end;

function TVirtualFilesData.Drop: Boolean;
begin
  Result := IsVirtual;
  FVirtualDrop := Result;
  FDropped := True;
end;

procedure TVirtualFilesData.ReplaceFiles(const AFiles: IDataObject);
begin
  FFiles := AFiles;
  FMoveFiles := True;
end;

function TVirtualFilesData.Descriptors: HGLOBAL;
begin
  var Bytes := SizeOf(Cardinal) + Length(FEntries) * SizeOf(FILEDESCRIPTORW);
  Result := GlobalAlloc(GMEM_MOVEABLE or GMEM_ZEROINIT, Bytes);
  if Result = 0 then
    Exit;
  var Start := PByte(GlobalLock(Result));
  PCardinal(Start)^ := Length(FEntries);
  for var I := 0 to High(FEntries) do
  begin
    var Target := PByte(Start + SizeOf(Cardinal) + I * SizeOf(FILEDESCRIPTORW));
    var Descriptor := Default(FILEDESCRIPTORW);
    var Entry := FEntries[I];
    Descriptor.dwFlags := DescriptorFlags;
    Descriptor.dwFileAttributes := if Entry.Folder then FILE_ATTRIBUTE_DIRECTORY else FILE_ATTRIBUTE_NORMAL;
    Descriptor.nFileSizeHigh := Cardinal(Entry.Size shr 32);
    Descriptor.nFileSizeLow := Cardinal(Entry.Size);
    if Entry.Modified > 0 then
    begin
      { 100 ns steps since 1601, UTC }
      var Ticks: Int64 := (DateTimeToUnix(Entry.Modified, False) + 11644473600) * 10000000;
      Descriptor.ftLastWriteTime := PFileTime(@Ticks)^;
    end
    else
      Descriptor.dwFlags := Descriptor.dwFlags and not Cardinal($00000020);
    Move(PChar(Entry.Name)^, Descriptor.cFileName[0], Length(Entry.Name) * SizeOf(Char));
    Move(Descriptor, Target^, SizeOf(Descriptor));
  end;
  GlobalUnlock(Result);
end;

function Number(AValue: Cardinal): HGLOBAL;
begin
  Result := GlobalAlloc(GMEM_MOVEABLE, SizeOf(AValue));
  if Result = 0 then
    Exit;
  PCardinal(GlobalLock(Result))^ := AValue;
  GlobalUnlock(Result);
end;

function TVirtualFilesData.OpenEntry(AIndex: Integer; out AStream: Pointer): HRESULT;
begin
  AStream := nil;
  if (AIndex < 0) or (AIndex > High(FEntries)) or FEntries[AIndex].Folder then
    Exit(DV_E_LINDEX);
  try
    var Stream: IStream := TEntryStream.Create(Self, FWrite, FEntries[AIndex]);
    IStream(AStream) := Stream;
    Result := S_OK;
  except
    Result := STG_E_READFAULT;
  end;
end;

function TVirtualFilesData.GetData(constref pformatetcIn: FORMATETC; out pmedium: STGMEDIUM): HRESULT;
begin
  FillChar(pmedium, SizeOf(pmedium), 0);
  var Format := pformatetcIn.cfFormat;
  { asked for after the drop, wherever the pointer is by then }
  if (FEntries <> nil) and (Format = FContentsFormat) then
  begin
    if pformatetcIn.tymed and TYMED_ISTREAM = 0 then
      Exit(DV_E_TYMED);
    var Stream: Pointer;
    Result := OpenEntry(pformatetcIn.lindex, Stream);
    if Result = S_OK then
    begin
      pmedium.tymed := TYMED_ISTREAM;
      pmedium.u.pstm := Stream;
    end;
    Exit;
  end;
  if not IsVirtual then
  begin
    { chosen while the files were on another drive, the target would copy them }
    if FMoveFiles and (Format = FEffectFormat) then
    begin
      var Effect := Number(DROPEFFECT_MOVE);
      if Effect = 0 then
        Exit(E_OUTOFMEMORY);
      pmedium.tymed := TYMED_HGLOBAL;
      pmedium.u.hGlobal := Effect;
      Exit(S_OK);
    end;
    Exit(FFiles.GetData(pformatetcIn, pmedium));
  end;

  for var FileFormat in FFileFormats do
    if Format = FileFormat then
      Exit(DV_E_FORMATETC);
  var Data: HGLOBAL := 0;
  if Format = FDescriptorFormat then
    Data := Descriptors
  else if Format = FEffectFormat then
    Data := Number(DROPEFFECT_COPY)
  else if (Format = FZoneFormat) and (FZone >= 0) then
    Data := Number(FZone)
  else
    Exit(FFiles.GetData(pformatetcIn, pmedium));
  if Data = 0 then
    Exit(E_OUTOFMEMORY);
  pmedium.tymed := TYMED_HGLOBAL;
  pmedium.u.hGlobal := Data;
  Result := S_OK;
end;

function TVirtualFilesData.QueryGetData(constref pformatetc: FORMATETC): HRESULT;
begin
  var Format := pformatetc.cfFormat;
  if not IsVirtual then
  begin
    if FMoveFiles and (Format = FEffectFormat) then
      Exit(S_OK);
    Exit(FFiles.QueryGetData(pformatetc));
  end;
  for var FileFormat in FFileFormats do
    if Format = FileFormat then
      Exit(DV_E_FORMATETC);
  if (Format = FDescriptorFormat) or (Format = FContentsFormat) or (Format = FEffectFormat) or
    (Format = FZoneFormat) and (FZone >= 0) then
    Exit(S_OK);
  Result := FFiles.QueryGetData(pformatetc);
end;

function TVirtualFilesData.EnumFormatEtc(dwDirection: Longint; out ppenumFormatEtc: IEnumFORMATETC): HRESULT;
begin
  if (dwDirection <> DATADIR_GET) or not IsVirtual then
    Exit(FFiles.EnumFormatEtc(dwDirection, ppenumFormatEtc));
  var Formats: array[0..3] of FORMATETC;
  var Count := 0;
  var Add: TProc<Word, Cardinal> := procedure(AFormat: Word; AKind: Cardinal)
    begin
      Formats[Count].cfFormat := AFormat;
      Formats[Count].ptd := nil;
      Formats[Count].dwAspect := DVASPECT_CONTENT;
      Formats[Count].lindex := -1;
      Formats[Count].tymed := AKind;
      Inc(Count);
    end;
  Add(FDescriptorFormat, TYMED_HGLOBAL);
  Add(FContentsFormat, TYMED_ISTREAM);
  Add(FEffectFormat, TYMED_HGLOBAL);
  if FZone >= 0 then
    Add(FZoneFormat, TYMED_HGLOBAL);
  Result := SHCreateStdEnumFmtEtc(Count, PFORMATETC(@Formats[0]), ppenumFormatEtc);
end;

function TVirtualFilesData.GetDataHere(constref pformatetc: FORMATETC; out pmedium: STGMEDIUM): HRESULT;
begin
  Result := FFiles.GetDataHere(pformatetc, pmedium);
end;

function TVirtualFilesData.GetCanonicalFormatEtc(constref pformatectIn: FORMATETC; out pformatetcOut: FORMATETC): HRESULT;
begin
  Result := FFiles.GetCanonicalFormatEtc(pformatectIn, pformatetcOut);
end;

function TVirtualFilesData.SetData(constref pformatetc: FORMATETC; var pmedium: STGMEDIUM; fRelease: BOOL): HRESULT;
begin
  { the shell keeps the picture of the drag and what was done in the data object }
  Result := FFiles.SetData(pformatetc, pmedium, fRelease);
end;

function TVirtualFilesData.DAdvise(constref pformatetc: FORMATETC; aAdvf: Longint; const pAdvSink: IAdviseSink;
  out pdwConnection: Longint): HRESULT;
begin
  Result := FFiles.DAdvise(pformatetc, aAdvf, pAdvSink, pdwConnection);
end;

function TVirtualFilesData.DUnadvise(dwConnection: Longint): HRESULT;
begin
  Result := FFiles.DUnadvise(dwConnection);
end;

function TVirtualFilesData.EnumDAdvise(out ppenumAdvise: IEnumSTATDATA): HRESULT;
begin
  Result := FFiles.EnumDAdvise(ppenumAdvise);
end;

{ Explorer copies on a thread of its own then, and this program's windows stay usable }
function TVirtualFilesData.SetAsyncMode(fDoOpAsync: BOOL): HRESULT;
begin
  FAsync := fDoOpAsync;
  Result := S_OK;
end;

function TVirtualFilesData.GetAsyncMode(out pfIsOpAsync: BOOL): HRESULT;
begin
  pfIsOpAsync := FAsync and IsVirtual;
  Result := S_OK;
end;

function TVirtualFilesData.StartOperation(pbcReserved: IBindCtx): HRESULT;
begin
  FInOperation := True;
  Result := S_OK;
end;

function TVirtualFilesData.InOperation(out pfInAsyncOp: BOOL): HRESULT;
begin
  pfInAsyncOp := FInOperation;
  Result := S_OK;
end;

function TVirtualFilesData.EndOperation(aHResult: HRESULT; pbcReserved: IBindCtx; dwEffects: Cardinal): HRESULT;
begin
  FInOperation := False;
  Result := S_OK;
end;

function DragVirtualFilesOut(const AFiles: TArray<TVirtualFile>; const AWrite: TVirtualFileWrite): DWORD;
begin
  Result := DROPEFFECT_NONE;
  if AFiles = nil then
    Exit;
  var Entries: TArray<TVirtualFile>;
  if not TVirtualFilesData.WithFolders(AFiles, Entries) then
    raise EArgumentException.Create('DragVirtualFilesOut');

  { OLE's drag needs OLE, not only COM, on this thread (once more is counted and harmless) }
  OleInitialize(nil);
  var Data: IDataObject := TVirtualFilesData.Create(Entries, AWrite);
  var Source: IDropSource := TFileDropSource.Create;
  var Effect: DROPEFFECT := DROPEFFECT_NONE;
  if DoDragDrop(Data, Source, DROPEFFECT_COPY, Effect) = DRAGDROP_S_DROP then
    Result := Effect;
end;

end.
