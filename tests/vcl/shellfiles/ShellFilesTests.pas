unit ShellFilesTests;

{ The data object of virtual files is asked as Explorer asks it; nothing is dragged and no window is shown. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  System.MalwareScan,
  Vcl.Shell.ShellCtrls,
  Vcl.Shell.DragFiles,
  Vcl.Shell.VirtualFiles,
  Vcl.TaskbarProgress,
  fpcunit,
  testregistry,
  Testing.Checks;
{$ENDREGION}

type
  TShellFilesTests = class(TTestCase)
  protected
    procedure SetUp; override;
  published
    procedure FoldersComeFirst;
    procedure NamesThatCannotBeOffered;
    procedure DescriptorsTellNamesAndSizes;
    procedure ContentsAreWrittenWhenAsked;
    procedure EmptyFile;
    procedure FailedWriterIsAnError;
    procedure ShortWriterIsAnError;
    procedure ReaderThatStopsEndsTheWriter;
    procedure FoldersHaveNoContents;
    procedure ZoneIsToldWhenGiven;
    procedure OtherTargetsGetFilesOnDisk;
    procedure DropKeepsTheAnswer;
    procedure IconsByNameAndOnDisk;
    procedure TaskbarWithoutButton;
    procedure CleanDataIsNoMalware;
  end;

implementation

const
  Big = 3 * 1024 * 1024 + 17;

function Pattern(ACount: Integer): TBytes;
begin
  Result := nil;
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := Byte(I * 7 + I shr 9);
end;

function FormatOf(const AName: string; AKind: Cardinal; AIndex: Integer = -1): FORMATETC;
begin
  Result := Default(FORMATETC);
  Result.cfFormat := RegisterClipboardFormat(PChar(AName));
  Result.dwAspect := DVASPECT_CONTENT;
  Result.lindex := AIndex;
  Result.tymed := AKind;
end;

function PatternData(const AWanted: TFunc<Boolean> = nil; const AOnDisk: IDataObject = nil): TVirtualFilesData;
begin
  var Files: TArray<TVirtualFile>;
  TCheck.IsTrue(TVirtualFilesData.WithFolders([TVirtualFile.Create('a\b\big.bin', 7, Big, EncodeDate(2024, 5, 6)),
    TVirtualFile.Create('empty.txt', 8, 0)], Files), 'offered');
  Result := TVirtualFilesData.Create(Files,
    procedure(const AFile: TVirtualFile; AStream: TStream)
    begin
      if AFile.Index = 7 then
      begin
        var Data := Pattern(Big);
        AStream.WriteBuffer(Data[0], Length(Data));
      end;
    end, AOnDisk, AWanted);
end;

{ one file whose writer is given }
function OneFile(ASize: Int64; const AWrite: TVirtualFileWrite): IDataObject;
begin
  Result := TVirtualFilesData.Create([TVirtualFile.Create('one.bin', 0, ASize)], AWrite);
end;

function Contents(const AData: IDataObject; AIndex: Integer): IStream;
begin
  var Medium: STGMEDIUM;
  TCheck.Equal(Integer(S_OK), Integer(AData.GetData(FormatOf('FileContents', TYMED_ISTREAM, AIndex), Medium)), 'GetData');
  Result := IStream(Medium.u.pstm);
  ReleaseStgMedium(Medium);
end;

{ to the end or the first error }
function ReadAll(const AStream: IStream; out AData: TBytes): HRESULT;
begin
  AData := nil;
  var Buffer: TBytes;
  SetLength(Buffer, 100000);
  repeat
    var Got: DWORD := 0;
    Result := AStream.Read(@Buffer[0], Length(Buffer), @Got);
    if Failed(Result) then
      Exit;
    AData := AData + Copy(Buffer, 0, Got);
    if Got = 0 then
      Break;
  until Result <> S_OK;
end;

procedure TShellFilesTests.SetUp;
begin
  OleInitialize(nil);
end;

procedure TShellFilesTests.FoldersComeFirst;
begin
  var Files: TArray<TVirtualFile>;
  TCheck.IsTrue(TVirtualFilesData.WithFolders([TVirtualFile.Create('A\x.txt', 0, 1),
    TVirtualFile.Create('a\B\y.txt', 1, 2), TVirtualFile.Create('a', 2, 0, 0, True)], Files));
  var Names := '';
  for var Item in Files do
    Names := Names + Item.Name + (if Item.Folder then '/' else '') + IntToStr(Item.Index) + ' ';
  TCheck.Equal('A/-1 A\x.txt0 a\B/-1 a\B\y.txt1 ', Names);
end;

procedure TShellFilesTests.NamesThatCannotBeOffered;
begin
  var Files: TArray<TVirtualFile>;
  for var Name in ['', '..\x', 'a\..\x', '\x', 'a\\x', 'C:\x', 'a/x', 'x:stream', StringOfChar('n', 260)] do
    TCheck.IsFalse(TVirtualFilesData.WithFolders([TVirtualFile.Create(Name, 0, 1)], Files), Name);
  TCheck.IsFalse(TVirtualFilesData.WithFolders([TVirtualFile.Create('x', 0, 1), TVirtualFile.Create('X', 1, 1)],
    Files), 'twice');
  TCheck.IsFalse(TVirtualFilesData.WithFolders([TVirtualFile.Create('x', 0, 1), TVirtualFile.Create('x\y', 1, 1)],
    Files), 'a file as a folder');
  TCheck.IsTrue(TVirtualFilesData.WithFolders([TVirtualFile.Create(StringOfChar('n', 259), 0, 1)], Files), '259');
end;

procedure TShellFilesTests.DescriptorsTellNamesAndSizes;
begin
  var Data: IDataObject := PatternData;
  var Medium: STGMEDIUM;
  TCheck.Equal(Integer(S_OK), Integer(Data.GetData(FormatOf('FileGroupDescriptorW', TYMED_HGLOBAL), Medium)));
  var Start := PByte(GlobalLock(Medium.u.hGlobal));
  TCheck.Equal(4, Integer(PCardinal(Start)^), 'count');
  var First := PFileDescriptorW(Start + SizeOf(Cardinal))^;
  var Third := PFileDescriptorW(Start + SizeOf(Cardinal) + 2 * SizeOf(FILEDESCRIPTORW))^;
  TCheck.Equal('a', string(PWideChar(@First.cFileName[0])));
  TCheck.Equal(Integer(FILE_ATTRIBUTE_DIRECTORY), Integer(First.dwFileAttributes));
  TCheck.Equal('a\b\big.bin', string(PWideChar(@Third.cFileName[0])));
  TCheck.Equal(Big, Integer(Third.nFileSizeLow));
  TCheck.IsTrue(Third.dwFlags and $20 <> 0, 'time');
  TCheck.IsTrue(First.dwFlags and $20 = 0, 'no time');
  GlobalUnlock(Medium.u.hGlobal);
  ReleaseStgMedium(Medium);
end;

procedure TShellFilesTests.ContentsAreWrittenWhenAsked;
begin
  var Data: IDataObject := PatternData;
  var Stream := Contents(Data, 2);
  { the stream keeps what it needs }
  Data := nil;
  var Got: TBytes;
  TCheck.IsTrue(Succeeded(ReadAll(Stream, Got)), 'read');
  var Wanted := Pattern(Big);
  TCheck.Equal(Length(Wanted), Length(Got));
  TCheck.IsTrue(CompareMem(@Wanted[0], @Got[0], Length(Wanted)), 'the same');
end;

procedure TShellFilesTests.EmptyFile;
begin
  var Got: TBytes;
  TCheck.IsTrue(Succeeded(ReadAll(Contents(PatternData, 3), Got)));
  TCheck.Equal(0, Length(Got));
end;

procedure TShellFilesTests.FailedWriterIsAnError;
begin
  var Data := OneFile(1000,
    procedure(const AFile: TVirtualFile; AStream: TStream)
    begin
      var Bytes := Pattern(1000);
      AStream.WriteBuffer(Bytes[0], 1000);
      { as a checksum that is wrong: known after the last byte }
      raise EReadError.Create('');
    end);
  var Got: TBytes;
  TCheck.IsTrue(Failed(ReadAll(Contents(Data, 0), Got)));
end;

procedure TShellFilesTests.ShortWriterIsAnError;
begin
  var Data := OneFile(1000,
    procedure(const AFile: TVirtualFile; AStream: TStream)
    begin
      var Bytes := Pattern(999);
      AStream.WriteBuffer(Bytes[0], 999);
    end);
  var Got: TBytes;
  TCheck.IsTrue(Failed(ReadAll(Contents(Data, 0), Got)));
end;

procedure TShellFilesTests.ReaderThatStopsEndsTheWriter;
begin
  var Ended := 0;
  var Data := OneFile(Int64(1) shl 40,
    procedure(const AFile: TVirtualFile; AStream: TStream)
    begin
      var Bytes := Pattern(1 shl 20);
      try
        while True do
          AStream.WriteBuffer(Bytes[0], Length(Bytes));
      except
        on EAbort do
          TInterlocked.Increment(Ended);
      end;
    end);
  var Stream := Contents(Data, 0);
  var Buffer: TBytes;
  SetLength(Buffer, 10);
  TCheck.Equal(Integer(S_OK), Integer(Stream.Read(@Buffer[0], 10, nil)));
  Stream := nil;
  TCheck.Equal(1, Ended);
end;

procedure TShellFilesTests.FoldersHaveNoContents;
begin
  var Data: IDataObject := PatternData;
  var Medium: STGMEDIUM;
  for var Index in [-1, 0, 4] do
    TCheck.Equal(Integer(DV_E_LINDEX),
      Integer(Data.GetData(FormatOf('FileContents', TYMED_ISTREAM, Index), Medium)), IntToStr(Index));
end;

procedure TShellFilesTests.ZoneIsToldWhenGiven;
begin
  var Files := PatternData;
  var Data: IDataObject := Files;
  TCheck.IsTrue(Data.QueryGetData(FormatOf('ZoneIdentifier', TYMED_HGLOBAL)) <> S_OK, 'none');
  Files.Zone := 3;
  var Medium: STGMEDIUM;
  TCheck.Equal(Integer(S_OK), Integer(Data.GetData(FormatOf('ZoneIdentifier', TYMED_HGLOBAL), Medium)));
  TCheck.Equal(3, Integer(PCardinal(GlobalLock(Medium.u.hGlobal))^));
  GlobalUnlock(Medium.u.hGlobal);
  ReleaseStgMedium(Medium);
end;

procedure TShellFilesTests.OtherTargetsGetFilesOnDisk;
begin
  var OnDisk := ShellDataObject([ParamStr(0)]);
  var Virtual := True;
  var Data: IDataObject := PatternData(function: Boolean begin Result := Virtual; end, OnDisk);
  var Dropped := Default(FORMATETC);
  Dropped.cfFormat := CF_HDROP;
  Dropped.dwAspect := DVASPECT_CONTENT;
  Dropped.lindex := -1;
  Dropped.tymed := TYMED_HGLOBAL;
  TCheck.IsTrue(Data.QueryGetData(Dropped) <> S_OK, 'virtual: no files');
  TCheck.Equal(Integer(S_OK), Integer(Data.QueryGetData(FormatOf('FileGroupDescriptorW', TYMED_HGLOBAL))));
  Virtual := False;
  TCheck.Equal(Integer(S_OK), Integer(Data.QueryGetData(Dropped)), 'files');
  var Medium: STGMEDIUM;
  TCheck.Equal(Integer(S_OK), Integer(Data.GetData(Dropped, Medium)), 'files');
  TCheck.IsTrue(Medium.tymed = TYMED_HGLOBAL);
  ReleaseStgMedium(Medium);
end;

procedure TShellFilesTests.DropKeepsTheAnswer;
begin
  var Virtual := True;
  var Files := PatternData(function: Boolean begin Result := Virtual; end);
  var Data: IDataObject := Files;
  TCheck.IsTrue(Files.Drop);
  Virtual := False;
  TCheck.IsTrue(Files.IsVirtual);
  Data := nil;
  Files := nil;
end;

procedure TShellFilesTests.IconsByNameAndOnDisk;
begin
  TCheck.Equal(FileIconIndex('one.txt', False), FileIconIndex('TWO.TXT', False));
  TCheck.IsTrue(FileIconIndex('one.txt', False) <> FileIconIndex('one.txt', True), 'folder');
  TCheck.Equal(FileIconIndex('x.txt', False), DiskIconIndex('Z?\not there.txt'), 'not there');
  TCheck.IsTrue(DiskIconIndex(GetEnvironmentVariable('SystemRoot')) <> FileIconIndex('x', False), 'on disk');
end;

procedure TShellFilesTests.TaskbarWithoutButton;
begin
  var Window := CreateWindowEx(0, 'STATIC', '', WS_POPUP, 0, 0, 10, 10, 0, 0, HInstance, nil);
  try
    var Progress := TTaskbarProgress.Create(Window);
    try
      for var State in [tpBusy, tpNormal, tpPaused, tpError, tpNone] do
        Progress.Show(State, 50);
    finally
      Progress.Free;
    end;
  finally
    DestroyWindow(Window);
  end;
  TCheck.IsTrue(True, 'no window of the taskbar is needed');
end;

procedure TShellFilesTests.CleanDataIsNoMalware;
begin
  var Scanner := TMalwareScanner.Create('ShellFilesTest');
  try
    var Data := TEncoding.UTF8.GetBytes('a line of ordinary text');
    var Verdict := Scanner.Scan(@Data[0], Length(Data), 'text.txt');
    { a computer without a scanner gives no answer }
    TCheck.IsTrue(Verdict <> svMalware);
    TCheck.IsTrue(Scanner.Scan(nil, 0, 'empty') = svClean, 'empty');
  finally
    Scanner.Free;
  end;
  TCheck.IsTrue(TMalwareScanner.VerdictOf(0) = svClean);
  TCheck.IsTrue(TMalwareScanner.VerdictOf(1) = svClean);
  TCheck.IsTrue(TMalwareScanner.VerdictOf(32767) = svClean);
  TCheck.IsTrue(TMalwareScanner.VerdictOf(32768) = svMalware);
end;

initialization
  RegisterTest(TShellFilesTests);

end.
