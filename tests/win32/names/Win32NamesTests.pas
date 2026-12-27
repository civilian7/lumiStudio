unit Win32NamesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.TlHelp32,
  Winapi.CommDlg,
  Winapi.RichEdit,
  Winapi.ShlObj,
  Win32.Graphics.DirectWrite,
  Win32.Media.Speech,
  Win32.System.Com,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TWin32NamesTests = class(TTestCase)
  published
    { TProcessEntry32 was the ANSI record and Process32First was not there (2026-12-24) }
    procedure Processes;
    procedure Modules;
    { the base's fields were in a field of their own: Info.cbSize did not compile (2026-12-27) }
    procedure DerivedRecords;
    { it was the ANSI block }
    procedure EnvironmentBlock;
    { the RTL's own, that reads the ANSI block }
    procedure EnvironmentOfTheRtl;
    procedure Types;
    { HINST was not there: hInst: HINST was "Type identifier expected" (2026-12-24) }
    procedure Handles;
    procedure Records;
    { System.SysUtils had an ANSI GetTempFileName that hid the W function (2026-12-26) }
    procedure TempFileName;
    { C's structure tags, as Delphi's Winapi.Windows has them (2026-12-26) }
    procedure Tags;
    { Winapi.RichEdit was not there (2026-12-26) }
    procedure RichEditRecords;
    procedure RichEditConstants;
  end;

  { a parameter named as its type, as the SDK's headers have it }
  TInitProc = function(hInst: HINST; hDesk: HDESK): HWINSTA; stdcall;

implementation

function InitOf(hInst: HINST; hDesk: HDESK): HWINSTA; stdcall;
begin
  Result := hInst + hDesk;
end;

procedure TWin32NamesTests.Handles;
begin
  var Init: TInitProc := InitOf;
  var Module: HINST := GetModuleHandle(nil);
  var Context: HGLRC := 0;
  Chk.IsTrue(Init(Module, Context) = HWINSTA(Module), 'a module is an instance');
  Chk.AreEqual(SizeOf(THandle), SizeOf(HGLRC), 'the size of a handle');
end;

procedure TWin32NamesTests.Records;
begin
  var Triple: TRGBTriple;
  Triple.rgbtBlue := 1;
  Chk.AreEqual(3, SizeOf(Triple), 'three bytes');
  var Color: TColorRef := RGB(1, 2, 3);
  Chk.AreEqual($030201, Integer(Color), 'a colour');
  { structures named like their functions }
  Chk.AreEqual(SizeOf(TPrintDlgW), SizeOf(TPrintDlg), 'PrintDlg');
  Chk.AreEqual(SizeOf(TChooseColorW), SizeOf(TChooseColor), 'ChooseColor');
  Chk.AreEqual(SizeOf(TChooseFontW), SizeOf(TChooseFont), 'ChooseFont');
  Chk.AreEqual(SizeOf(TPageSetupDlgW), SizeOf(TPageSetupDlg), 'PageSetupDlg');
end;

procedure TWin32NamesTests.DerivedRecords;
begin
  var Info := Default(TMonitorInfoEx);
  Info.cbSize := SizeOf(Info);
  Chk.IsTrue(GetMonitorInfo(MonitorFromWindow(0, MONITOR_DEFAULTTOPRIMARY), @Info), 'GetMonitorInfo');
  Chk.IsTrue(Info.rcMonitor.Width >= Info.rcWork.Width, 'rcMonitor, rcWork');
  Chk.IsTrue(Info.dwFlags and MONITORINFOF_PRIMARY <> 0, 'dwFlags');
  Chk.IsTrue(string(Info.szDevice).StartsWith('\\.\'), 'szDevice');
  Chk.AreEqual(104, SizeOf(TMonitorInfoExW), 'TMonitorInfoExW');
  Chk.AreEqual(72, SizeOf(TMonitorInfoExA), 'TMonitorInfoExA');

  { where MSVC has the first field behind the base (offsetof, SDK 10.0.26100) }
  var Mouse: TMouseHookStructEx;
  Chk.AreEqual(32, Integer(PByte(@Mouse.mouseData) - PByte(@Mouse)), 'MOUSEHOOKSTRUCTEX');
  var Options: BIND_OPTS3;
  Chk.AreEqual(16, Integer(PByte(@Options.dwTrackFlags) - PByte(@Options)), 'BIND_OPTS2');
  Chk.AreEqual(40, Integer(PByte(@Options.hwnd) - PByte(@Options)), 'BIND_OPTS3');
  var Run: DWRITE_COLOR_GLYPH_RUN1;
  Chk.AreEqual(88, Integer(PByte(@Run.glyphImageFormat) - PByte(@Run)), 'DWRITE_COLOR_GLYPH_RUN1');
  var Phrase: SPPHRASE;
  Chk.AreEqual(160, Integer(PByte(@Phrase.pSML) - PByte(@Phrase)), 'SPPHRASE');
  var Heard: SPRECORESULTINFOEX;
  Chk.AreEqual(80, Integer(PByte(@Heard.ullStreamTimeStart) - PByte(@Heard)), 'SPRECORESULTINFOEX');
end;

procedure TWin32NamesTests.TempFileName;
var
  Folder, FileName: array[0..MAX_PATH] of WideChar;
begin
  Chk.IsTrue(GetTempPath(MAX_PATH, Folder) > 0, 'GetTempPath');
  { as Delphi code has it, with System.SysUtils behind Winapi.Windows }
  Chk.IsTrue(GetTempFileName(Folder, PWideChar('한글'), 0, FileName) <> 0, 'GetTempFileName');
  var Made: string := FileName;
  Chk.IsTrue(FileExists(Made), 'the file is made');
  Chk.IsTrue(DeleteFile(Made), 'and deleted');
  Chk.AreEqual('한글', Copy(ExtractFileName(Made), 1, 2), 'the prefix, in Unicode');
  { the RTL's own stay beside it }
  Chk.IsTrue(ExtractFileName(System.SysUtils.GetTempFileName('', 'abc')).StartsWith('abc'), 'the RTL''s with a folder and a prefix');
  Chk.IsTrue(GetTempFileName <> '', 'the RTL''s without');
end;

procedure TWin32NamesTests.Tags;
begin
  var RecordOfText: array[0..127] of Byte;
  var Data: Pointer := @RecordOfText[0];
  FillChar(RecordOfText, SizeOf(RecordOfText), 0);
  tagENHMETARECORD(Data^).iType := EMR_EXTTEXTOUTW;
  tagEMREXTTEXTOUTA(Data^).EMRText.offString := 76;
  Chk.AreEqual(76, Integer(TEMRExtTextOut(Data^).EMRText.offString), 'the same record');
  Chk.AreEqual(Integer(EMR_EXTTEXTOUTW), Integer(PEnhMetaRecord(Data)^.iType), 'its type');
  Chk.AreEqual(SizeOf(TLogFontW), SizeOf(tagLOGFONTW), 'tagLOGFONTW');
  Chk.AreEqual(SizeOf(TTrackMouseEvent), SizeOf(tagTRACKMOUSEEVENT), 'a structure named as its function');
  Chk.AreEqual(SizeOf(TMsg), SizeOf(tagMSG), 'tagMSG');
end;

procedure TWin32NamesTests.RichEditRecords;
begin
  { the sizes and places that Delphi 13 and MSVC have }
  Chk.AreEqual(56, SizeOf(TFormatRange), 'TFormatRange');
  Chk.AreEqual(8, SizeOf(TCharRange), 'TCharRange');
  Chk.AreEqual(8, SizeOf(TGetTextLengthEx), 'TGetTextLengthEx');
  Chk.AreEqual(28, SizeOf(TGetTextEx), 'TGetTextEx');
  Chk.AreEqual(92, SizeOf(TCharFormat), 'TCharFormat');
  Chk.AreEqual(116, SizeOf(TCharFormat2), 'TCharFormat2');
  Chk.AreEqual(156, SizeOf(TParaFormat), 'TParaFormat');
  Chk.AreEqual(188, SizeOf(TParaFormat2), 'TParaFormat2');
  Chk.AreEqual(20, SizeOf(TEditStream), 'TEditStream');
  Chk.AreEqual(52, SizeOf(TENLink), 'TENLink');
  Chk.AreEqual(44, SizeOf(TMsgFilter), 'TMsgFilter');
  Chk.AreEqual(40, SizeOf(TReqSize), 'TReqSize');
  Chk.AreEqual(24, SizeOf(TFindTextEx), 'TFindTextEx');
  Chk.AreEqual(16, SizeOf(TFindText), 'TFindText');

  { a structure C++ derives from another has its fields as its own }
  var Format := Default(TCharFormat2);
  Format.cbSize := SizeOf(Format);
  Format.dwMask := CFM_WEIGHT;
  Format.lid := 1042;
  Format.dwReserved := 5;
  Chk.AreEqual(1042, Integer(Format.lcid), 'lid is the header''s lcid');
  Chk.AreEqual(5, Integer(Format.dwCookie), 'dwReserved is dwCookie');
  { where the window reads it: C++ rounds CHARFORMATW up to 92 bytes }
  Chk.AreEqual(92, Integer(NativeUInt(@Format.wWeight) - NativeUInt(@Format)), 'the place of wWeight');
  Chk.AreEqual(96, Integer(NativeUInt(@Format.crBackColor) - NativeUInt(@Format)), 'the place of crBackColor');
  var Paragraph := Default(TParaFormat2);
  Chk.AreEqual(156, Integer(NativeUInt(@Paragraph.dySpaceBefore) - NativeUInt(@Paragraph)), 'the place of dySpaceBefore');
end;

procedure TWin32NamesTests.RichEditConstants;
begin
  Chk.AreEqual(WM_USER + 57, Integer(EM_FORMATRANGE), 'EM_FORMATRANGE');
  Chk.AreEqual(WM_USER + 95, Integer(EM_GETTEXTLENGTHEX), 'EM_GETTEXTLENGTHEX');
  Chk.AreEqual(8, Integer(GTL_NUMCHARS), 'GTL_NUMCHARS');
  Chk.AreEqual('RichEdit20W', string(RICHEDIT_CLASS), 'the class name is the W one');
  Chk.AreEqual(4, Integer(PFE_KEEPNEXT), 'PFE_KEEPNEXT');
  Chk.AreEqual($FF, CFU_CF1UNDERLINE, 'CFU_CF1UNDERLINE');
end;

procedure TWin32NamesTests.Processes;
begin
  var Entry: TProcessEntry32;
  Chk.AreEqual(SizeOf(TProcessEntry32W), SizeOf(Entry), 'the record');
  Entry.dwSize := SizeOf(Entry);
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  try
    var Name := '';
    var More := Process32First(Snapshot, Entry);
    while More do
    begin
      if Entry.th32ProcessID = GetCurrentProcessId then
        Name := PChar(@Entry.szExeFile[0]);
      More := Process32Next(Snapshot, Entry);
    end;
    Chk.AreEqual(ExtractFileName(ParamStr(0)).ToLower, Name.ToLower, 'this process');
  finally
    CloseHandle(Snapshot);
  end;
end;

procedure TWin32NamesTests.Modules;
begin
  var Entry: TModuleEntry32;
  Chk.AreEqual(SizeOf(TModuleEntry32W), SizeOf(Entry), 'the record');
  Entry.dwSize := SizeOf(Entry);
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, GetCurrentProcessId);
  try
    Chk.IsTrue(Module32First(Snapshot, Entry), 'the first');
    Chk.AreEqual(ExtractFileName(ParamStr(0)).ToLower, string(PChar(@Entry.szModule[0])).ToLower, 'the program');
    Chk.IsTrue(Module32Next(Snapshot, Entry), 'the next');
  finally
    CloseHandle(Snapshot);
  end;
end;

procedure TWin32NamesTests.EnvironmentBlock;
begin
  SetEnvironmentVariable('LUMI_NAMES_TEST', '한글');
  var Block := GetEnvironmentStrings;
  try
    var Found := False;
    var Line: PChar := Block;
    while Line^ <> #0 do
    begin
      if string(Line) = 'LUMI_NAMES_TEST=한글' then
        Found := True;
      Inc(Line, StrLen(Line) + 1);
    end;
    Chk.IsTrue(Found, 'the variable, in Unicode');
  finally
    FreeEnvironmentStrings(Block);
  end;
end;

procedure TWin32NamesTests.EnvironmentOfTheRtl;
begin
  Chk.IsTrue(GetEnvironmentVariableCount > 5, 'the count');
  Chk.IsTrue(GetEnvironmentString(1) <> '', 'the first');
end;

procedure TWin32NamesTests.Types;
begin
  var Link: IShellLink := nil;
  var Wide: IShellLinkW := Link;
  Chk.IsTrue(Wide = nil, 'IShellLink');
  Chk.AreEqual(Integer(SHARD_PATHW), Integer(SHARD_PATH), 'SHARD_PATH');
  var Pick: FONTENUMPROC := nil;
  Chk.IsTrue(not Assigned(Pick), 'FONTENUMPROC');
end;

initialization
  RegisterTest(TWin32NamesTests);

end.
