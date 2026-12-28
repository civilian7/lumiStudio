unit Win32NamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.CommonTypes,
  Winapi.Security.Credentials,
  Winapi.UI.Notifications,
  Winapi.UrlMon,
  Winapi.WinRT,
  System.SysUtils,
  System.Types,
  System.Variants,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.MMSystem,
  Winapi.WinSpool,
  Winapi.WinSvc,
  Winapi.IpTypes,
  Winapi.TlHelp32,
  Winapi.CommCtrl,
  Winapi.CommDlg,
  Winapi.ShellAPI,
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
    { DeleteFileA, GetTextExtentPoint32A and most of the ANSI functions were not there (2026-12-27) }
    procedure AnsiFiles;
    procedure AnsiText;
    procedure AnsiWindows;
    procedure AnsiRegistry;
    procedure AnsiProcess;
    { ShellExecuteA, DragQueryFileA, SHGetPathFromIDListA, GetOpenFileNameA: the same (2026-12-27) }
    procedure AnsiShell;
    procedure AnsiDroppedFiles;
    { these would start a program or show a dialog: they only have to compile }
    procedure AnsiWithAWindow_Compiles;
    { TShellExecuteInfo.Wnd was not there: Delphi's names of fields the SDK calls something else (2026-12-27) }
    procedure FieldsByDelphisNames;
    { TToolInfo was only TTTTOOLINFO, LPSTR_TEXTCALLBACK was not there (2026-12-27) }
    procedure ToolInfo_InAToolTip;
    { winuser.h's macros that Delphi has as functions were not there (2026-12-27) }
    procedure CreateWindow_IsAFunction;
    procedure Dialogs_WithoutAParameter;
    procedure MacrosOfTheHeaders;
    { the name without a letter is the W function's still }
    procedure PlainNamesAreWide;
    procedure Result_PartsAreDelphis;
    procedure Enumerations_HaveWindowsSize;
    procedure UrlMon_IsDelphis;
    { _OVERLAPPED, tagVARIANT and SIZE were not there: their sizes are dcc64's (2026-12-28) }
    procedure Tags_OfTheOtherUnits;
    procedure SmallNames;
    { Winapi.Windows' SIZE is the same word as Size: names of one's own go first }
    procedure Size_StaysAName;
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

procedure TWin32NamesTests.AnsiFiles;
begin
  var Folder: array[0..MAX_PATH] of AnsiChar;
  Chk.IsTrue(GetTempPathA(MAX_PATH, Folder) > 0, 'GetTempPathA');
  var FileName: array[0..MAX_PATH] of AnsiChar;
  Chk.IsTrue(GetTempFileNameA(Folder, 'lmi', 0, FileName) <> 0, 'GetTempFileNameA');

  var Found: TWin32FindDataA;
  var Search := FindFirstFileA(FileName, Found);
  Chk.IsTrue(Search <> INVALID_HANDLE_VALUE, 'FindFirstFileA');
  Chk.IsFalse(FindNextFileA(Search, Found), 'FindNextFileA');
  FindClose(Search);
  Search := FindFirstFileA(FileName, @Found);
  Chk.IsTrue(Search <> INVALID_HANDLE_VALUE, 'FindFirstFileA, by its address');
  FindClose(Search);

  var Name: AnsiString := AnsiString(FileName);
  var Copied: AnsiString := Name + '.copy';
  Chk.IsTrue(CopyFileA(PAnsiChar(Name), PAnsiChar(Copied), True), 'CopyFileA');
  Chk.IsTrue(MoveFileExA(PAnsiChar(Copied), PAnsiChar(Name), MOVEFILE_REPLACE_EXISTING), 'MoveFileExA');
  Chk.IsTrue(DeleteFileA(PAnsiChar(Name)), 'DeleteFileA');
  Chk.IsFalse(DeleteFileA(FileName), 'it is gone');

  var FilePart: PAnsiChar;
  Chk.IsTrue(GetFullPathNameA('here.txt', MAX_PATH, Folder, FilePart) > 0, 'GetFullPathNameA');
  Chk.AreEqual('here.txt', string(AnsiString(FilePart)), 'its name');
end;

procedure TWin32NamesTests.AnsiText;
begin
  var Context := CreateCompatibleDC(0);
  try
    var Text: AnsiString := 'Lumi';
    var ByReference, ByAddress, Wide: TSize;
    Chk.IsTrue(GetTextExtentPoint32A(Context, PAnsiChar(Text), Length(Text), ByReference), 'out TSize');
    Chk.IsTrue(GetTextExtentPoint32A(Context, PAnsiChar(Text), Length(Text), @ByAddress), 'PSize');
    Chk.IsTrue(GetTextExtentPoint32(Context, 'Lumi', 4, Wide), 'the W one');
    Chk.AreEqual(Wide.cx, ByReference.cx, 'the same width');
    Chk.AreEqual(Wide.cx, ByAddress.cx, 'and by its address');

    var Metrics: TTextMetricA;
    Chk.IsTrue(GetTextMetricsA(Context, Metrics), 'GetTextMetricsA');
    var LogFont: TLogFontA;
    FillChar(LogFont, SizeOf(LogFont), 0);
    var Font := CreateFontIndirectA(LogFont);
    Chk.IsTrue(Font <> 0, 'CreateFontIndirectA');
    Chk.AreEqual(SizeOf(LogFont), GetObjectA(Font, SizeOf(LogFont), @LogFont), 'GetObjectA');
    DeleteObject(Font);
    var Area := TRect.Create(0, 0, 100, 100);
    Chk.IsTrue(DrawTextA(Context, PAnsiChar(Text), -1, Area, DT_CALCRECT) > 0, 'DrawTextA');
    Chk.IsTrue(ExtTextOutA(Context, 0, 0, 0, nil, PAnsiChar(Text), Length(Text), nil), 'ExtTextOutA');
  finally
    DeleteDC(Context);
  end;
end;

procedure TWin32NamesTests.AnsiWindows;
begin
  var Window := CreateWindowExA(0, 'STATIC', 'before', WS_POPUP, 0, 0, 10, 10, 0, 0, HInstance, nil);
  Chk.IsTrue(Window <> 0, 'CreateWindowExA');
  try
    Chk.IsTrue(SetWindowTextA(Window, 'after'), 'SetWindowTextA');
    var Text: array[0..63] of AnsiChar;
    Chk.AreEqual(5, GetWindowTextA(Window, Text, Length(Text)), 'GetWindowTextA');
    Chk.AreEqual('after', string(AnsiString(Text)));
    Chk.IsTrue(GetClassNameA(Window, Text, Length(Text)) > 0, 'GetClassNameA');
    var ClassInfo: TWndClassA;
    Chk.IsTrue(GetClassInfoA(0, 'STATIC', ClassInfo), 'GetClassInfoA');
    Chk.IsTrue(PostMessageA(Window, WM_NULL, 0, 0), 'PostMessageA');
    var Message: TMsg;
    Chk.IsTrue(PeekMessageA(Message, Window, WM_NULL, WM_NULL, PM_REMOVE), 'PeekMessageA');
    Chk.IsTrue(FindWindowA('no such class', nil) = 0, 'FindWindowA with nil');
  finally
    DestroyWindow(Window);
  end;
end;

procedure TWin32NamesTests.AnsiRegistry;
begin
  { read only }
  var Key: HKEY;
  Chk.AreEqual(ERROR_SUCCESS, RegOpenKeyExA(HKEY_LOCAL_MACHINE, 'SOFTWARE\Microsoft\Windows NT\CurrentVersion', 0, KEY_READ, Key),
    'RegOpenKeyExA');
  try
    var Kind, Size: DWORD;
    Chk.AreEqual(ERROR_SUCCESS, RegQueryValueExA(Key, 'SystemRoot', nil, @Kind, nil, @Size), 'the size alone: nil');
    var Value: AnsiString;
    SetLength(Value, Size);
    Chk.AreEqual(ERROR_SUCCESS, RegQueryValueExA(Key, 'SystemRoot', nil, @Kind, PByte(PAnsiChar(Value)), @Size), 'RegQueryValueExA');
    Chk.AreEqual(Integer(REG_SZ), Integer(Kind), 'a text');
  finally
    RegCloseKey(Key);
  end;
end;

procedure TWin32NamesTests.AnsiProcess;
begin
  Chk.IsTrue(GetModuleHandleA(nil) = GetModuleHandle(nil), 'GetModuleHandleA with nil');
  Chk.IsTrue(LoadLibraryA('kernel32.dll') <> 0, 'LoadLibraryA');
  var Name: array[0..255] of AnsiChar;
  var Size: DWORD := Length(Name);
  Chk.IsTrue(GetUserNameA(Name, Size), 'GetUserNameA');
  var Event := CreateEventA(nil, True, False, nil);
  Chk.IsTrue(Event <> 0, 'CreateEventA with nil');
  CloseHandle(Event);

  var Startup := Default(TStartupInfoA);
  Startup.cb := SizeOf(Startup);
  var Process: TProcessInformation;
  Chk.IsFalse(CreateProcessA('no such program', nil, nil, nil, False, 0, nil, nil, Startup, Process), 'CreateProcessA');
end;

procedure TWin32NamesTests.AnsiShell;
begin
  var Folder: array[0..MAX_PATH] of AnsiChar;
  Chk.IsTrue(GetWindowsDirectoryA(Folder, MAX_PATH) > 0, 'GetWindowsDirectoryA');
  var Items := ILCreateFromPathA(Folder);
  Chk.IsTrue(Items <> nil, 'ILCreateFromPathA');
  try
    var Path: array[0..MAX_PATH] of AnsiChar;
    Chk.IsTrue(SHGetPathFromIDListA(Items, Path), 'SHGetPathFromIDListA');
    Chk.AreEqual(LowerCase(string(AnsiString(Folder))), LowerCase(string(AnsiString(Path))), 'the same folder');
  finally
    ILFree(Items);
  end;

  var Info: TSHFileInfoA;
  Chk.IsTrue(SHGetFileInfoA('a.txt', FILE_ATTRIBUTE_NORMAL, Info, SizeOf(Info), SHGFI_TYPENAME or SHGFI_USEFILEATTRIBUTES) <> 0,
    'SHGetFileInfoA');
  Chk.IsTrue(Info.szTypeName[0] <> #0, 'the type''s name');

  var Title: array[0..MAX_PATH] of AnsiChar;
  Chk.AreEqual(0, Integer(GetFileTitleA('C:\folder\a.txt', Title, MAX_PATH)), 'GetFileTitleA');
  Chk.IsTrue(AnsiString(Title).StartsWith('a'), 'the title');
end;

procedure TWin32NamesTests.AnsiDroppedFiles;
const
  Names: AnsiString = 'C:\one.txt'#0'C:\two.txt'#0#0;
begin
  { what WM_DROPFILES brings: the names as ANSI text behind the structure }
  var Memory := GlobalAlloc(GHND, SizeOf(TDropFiles) + Length(Names));
  var Drop: PDropFiles := GlobalLock(Memory);
  Drop.pFiles := SizeOf(TDropFiles);
  Drop.fWide := False;
  Move(Names[1], (PByte(Drop) + SizeOf(TDropFiles))^, Length(Names));
  GlobalUnlock(Memory);
  try
    Chk.AreEqual(2, Integer(DragQueryFileA(Memory, $FFFFFFFF, nil, 0)), 'their number: nil');
    var Name: array[0..MAX_PATH] of AnsiChar;
    Chk.AreEqual(10, Integer(DragQueryFileA(Memory, 1, Name, MAX_PATH)), 'the length');
    Chk.AreEqual('C:\two.txt', string(AnsiString(Name)), 'DragQueryFileA');
  finally
    GlobalFree(Memory);
  end;
end;

procedure TWin32NamesTests.FieldsByDelphisNames;
begin
  { as Delphi code writes it; the program is not started }
  var Info: TShellExecuteInfo;
  FillChar(Info, SizeOf(Info), 0);
  with Info do
  begin
    cbSize := SizeOf(TShellExecuteInfo);
    Wnd := 11;
    lpFile := 'notepad.exe';
    nShow := SW_SHOWNORMAL;
  end;
  Chk.IsTrue(Info.hwnd = 11, 'TShellExecuteInfo.Wnd');
  Info.hwnd := 12;
  Chk.IsTrue(Info.Wnd = 12, 'and read');
  var InfoA := Default(TShellExecuteInfoA);
  InfoA.Wnd := 13;
  Chk.IsTrue(InfoA.hwnd = 13, 'TShellExecuteInfoA.Wnd');

  var Files := Default(TSHFileOpStruct);
  Files.Wnd := 14;
  Chk.IsTrue(Files.hwnd = 14, 'TSHFileOpStruct.Wnd');
  var FilesA := Default(TSHFileOpStructA);
  FilesA.Wnd := 15;
  Chk.IsTrue(FilesA.hwnd = 15, 'TSHFileOpStructA.Wnd');

  var Port := Default(TDCB);
  Port.BaudRate := 9600;
  Port.Flags := Port.Flags or $1011;
  { DCBlength, BaudRate, then the bits }
  Chk.AreEqual($1011, PInteger(PByte(@Port) + 8)^, 'TDCB.Flags');

  var Region: TMemoryBasicInformation;
  Chk.IsTrue(VirtualQuery(Pointer(HInstance), Region, SizeOf(Region)) <> 0, 'asked');
  Chk.IsTrue(Region.Type_9 = MEM_IMAGE, 'TMemoryBasicInformation.Type_9: a module');

  var Header := PImageDosHeader(HInstance);
  Chk.AreEqual($4550, PInteger(PByte(Header) + Header._lfanew)^, 'TImageDosHeader._lfanew: PE');
end;

procedure TWin32NamesTests.AnsiWithAWindow_Compiles;
begin
  var Execute := Default(TShellExecuteInfoA);
  Execute.cbSize := SizeOf(Execute);
  Execute.lpFile := 'none';
  var Open := Default(TOpenFilenameA);
  Open.lStructSize := SizeOf(Open);
  var Color := Default(TChooseColorA);
  var Icon := Default(TNotifyIconDataA);
  Icon.Wnd := 0;
  Chk.AreEqual(SizeOf(TShellExecuteInfoW), SizeOf(Execute), 'TShellExecuteInfoA');
  Chk.AreEqual(SizeOf(TOpenFilenameW), SizeOf(Open), 'TOpenFilenameA');
  Chk.AreEqual(SizeOf(TChooseColorW), SizeOf(Color), 'TChooseColorA');

  { never }
  if Execute.cbSize <> 0 then
    Exit;
  ShellExecuteA(0, 'open', 'none', nil, nil, SW_SHOWNORMAL);
  ShellExecuteExA(Execute);
  ShellExecuteExA(@Execute);
  GetOpenFileNameA(Open);
  GetOpenFileNameA(@Open);
  GetSaveFileNameA(Open);
  ChooseColorA(Color);
  Shell_NotifyIconA(NIM_ADD, @Icon);
end;

procedure TWin32NamesTests.PlainNamesAreWide;
begin
  var Text: string := '한글';
  Chk.AreEqual(2, lstrlen(PChar(Text)), 'lstrlen');
  Chk.IsFalse(DeleteFile(PChar(Text + '?')), 'DeleteFile');
  Chk.IsTrue(GetModuleHandle('kernel32.dll') = GetModuleHandleW('kernel32.dll'), 'GetModuleHandle');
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

procedure TWin32NamesTests.ToolInfo_InAToolTip;
begin
  Chk.AreEqual(72, SizeOf(TToolInfo), 'commctrl.h''s size with lpReserved');
  Chk.AreEqual(NativeInt(-1), NativeInt(LPSTR_TEXTCALLBACK), 'the callback');
  Chk.AreEqual(NativeInt(-1), NativeInt(LPSTR_TEXTCALLBACKA), 'the ANSI one');

  InitCommonControls;
  var Tip := CreateWindowEx(0, TOOLTIPS_CLASS, nil, WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
  Chk.IsTrue(Tip <> 0, 'a tooltip');
  try
    var Info := Default(TToolInfo);
    Info.cbSize := SizeOf(TToolInfo);
    Info.hwnd := Tip;
    Info.uId := 7;
    Info.Rect := Rect(1, 2, 30, 40);
    Info.hInst := HInstance;
    Info.lpszText := 'the tip';
    Chk.IsTrue(SendMessage(Tip, TTM_ADDTOOL, 0, LPARAM(PToolInfo(@Info))) <> 0, 'added');
    Chk.AreEqual(1, Integer(SendMessage(Tip, TTM_GETTOOLCOUNT, 0, 0)), 'one tool');

    var Buffer: array[0..79] of Char;
    var Found := Default(TToolInfoW);
    Found.cbSize := SizeOf(Found);
    Found.lpszText := @Buffer[0];
    Chk.IsTrue(SendMessage(Tip, TTM_ENUMTOOLS, 0, LPARAM(@Found)) <> 0, 'read back');
    Chk.AreEqual('the tip', string(PChar(@Buffer[0])), 'the text');
    Chk.AreEqual(7, Integer(Found.uId), 'uId');
    Chk.AreEqual(40, Found.Rect.Bottom, 'Rect');
  finally
    DestroyWindow(Tip);
  end;
end;

procedure TWin32NamesTests.CreateWindow_IsAFunction;
begin
  var Window := CreateWindow('STATIC', 'the text', WS_POPUP, 1, 2, 30, 40, 0, 0, HInstance, nil);
  Chk.IsTrue(Window <> 0, 'CreateWindow');
  try
    var Buffer: array[0..31] of Char;
    GetWindowText(Window, @Buffer[0], 32);
    Chk.AreEqual('the text', string(PChar(@Buffer[0])), 'its text');
    Chk.AreEqual(GetCurrentThreadId, DWORD(GetWindowTask(Window)), 'GetWindowTask');
    var Behind := GetNextWindow(Window, GW_HWNDNEXT);
    Chk.IsTrue(Behind = GetWindow(Window, GW_HWNDNEXT), 'GetNextWindow');
  finally
    DestroyWindow(Window);
  end;
  Window := CreateWindowA('STATIC', 'ansi', WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
  Chk.IsTrue(Window <> 0, 'CreateWindowA');
  DestroyWindow(Window);
end;

function AnswerAtOnce(Dialog: HWND; Msg: UINT; WParam: WPARAM; LParam: LPARAM): INT_PTR; stdcall;
begin
  Result := 0;
  if Msg = WM_INITDIALOG then
  begin
    EndDialog(Dialog, 17);
    Result := 1;
  end;
end;

procedure TWin32NamesTests.Dialogs_WithoutAParameter;
type
  { a dialog without items: no menu, the usual class, no title }
  TEmptyDialog = packed record
    Head: DLGTEMPLATE;
    Menu, ClassNumber, Title: Word;
  end;
begin
  var Template := Default(TEmptyDialog);
  Template.Head.style := WS_POPUP;
  Template.Head.cx := 10;
  Template.Head.cy := 10;
  Chk.AreEqual(17, Integer(DialogBoxIndirect(HInstance, Template.Head, 0, @AnswerAtOnce)), 'DialogBoxIndirect');
  var Dialog := CreateDialogIndirect(HInstance, Template.Head, 0, @AnswerAtOnce);
  Chk.IsTrue(Dialog <> 0, 'CreateDialogIndirect');
  DestroyWindow(Dialog);
  Chk.IsTrue(CreateDialog(HInstance, 'NO_SUCH_DIALOG', 0, @AnswerAtOnce) = 0, 'CreateDialog');
  Chk.AreEqual(-1, Integer(DialogBox(HInstance, 'NO_SUCH_DIALOG', 0, @AnswerAtOnce)), 'DialogBox');
end;

procedure TWin32NamesTests.MacrosOfTheHeaders;
begin
  Chk.AreEqual($10412, Integer(MAKELCID($0412, 1)), 'MAKELCID');
  Chk.AreEqual($0412, Integer(LANGIDFROMLCID($10412)), 'LANGIDFROMLCID');
  Chk.AreEqual(1, Integer(SORTIDFROMLCID($10412)), 'SORTIDFROMLCID');
  Chk.AreEqual($02030201, Integer(PALETTERGB(1, 2, 3)), 'PALETTERGB');
  Chk.AreEqual($01000007, Integer(PALETTEINDEX(7)), 'PALETTEINDEX');
  Chk.AreEqual($01020304, Integer(CMYK(1, 2, 3, 4)), 'CMYK');
  Chk.AreEqual(1, Integer(GetCValue(CMYK(1, 2, 3, 4))), 'GetCValue');
  Chk.AreEqual(4, Integer(GetKValue(CMYK(1, 2, 3, 4))), 'GetKValue');
  Chk.IsTrue(MAKEROP4(SRCCOPY, PATCOPY) = DWORD(((DWORD(PATCOPY) shl 8) and $FF000000) or DWORD(SRCCOPY)), 'MAKEROP4');

  var Pending := Default(TOverlapped);
  Chk.IsTrue(HasOverlappedIoCompleted(Pending), 'ended');
  Pending.Internal := STATUS_PENDING;
  Chk.IsFalse(HasOverlappedIoCompleted(Pending), 'not yet');

  Chk.IsTrue(PostAppMessage(GetCurrentThreadId, WM_APP + 5, 6, 7), 'PostAppMessage');
  var Msg: TMsg;
  Chk.IsTrue(PeekMessage(Msg, HWND(-1), WM_APP + 5, WM_APP + 5, PM_REMOVE), 'to the thread');
  Chk.AreEqual(6, Integer(Msg.wParam), 'its wParam');

  var Block := GlobalAlloc(GMEM_MOVEABLE, 100);
  Chk.IsTrue(GlobalDiscard(Block) <> 0, 'GlobalDiscard');
  Chk.AreEqual(0, Integer(GlobalSize(Block)), 'has nothing any more');
  GlobalFree(Block);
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

procedure TWin32NamesTests.UrlMon_IsDelphis;
begin
  var Download: function(Caller: IUnknown; URL, FileName: PChar; Reserved: DWORD; StatusCB: IBindStatusCallback): HResult; stdcall
    := URLDownloadToFile;
  Chk.IsTrue(Assigned(Download));
  { this program as a file: address }
  var Copied := ChangeFileExt(ParamStr(0), '.copy');
  Chk.AreEqual(S_OK, URLDownloadToFile(nil, PChar('file:///' + StringReplace(ParamStr(0), '\', '/', [rfReplaceAll])), PChar(Copied), 0, nil));
  Chk.IsTrue(FileExists(Copied));
  SysUtils.DeleteFile(Copied);
  Chk.AreEqual(5, BINDSTATUS_DOWNLOADINGDATA);
  Chk.AreEqual(Integer($800C0008), INET_E_DOWNLOAD_FAILURE);
end;

procedure TWin32NamesTests.Enumerations_HaveWindowsSize;
begin
  { Windows writes four bytes into an "out" one }
  Chk.AreEqual(4, SizeOf(JOBOBJECTINFOCLASS));
  Chk.AreEqual(4, SizeOf(Winapi.CommonTypes.AsyncStatus));
  Chk.AreEqual(4, SizeOf(Winapi.Security.Credentials.UI_UserConsentVerificationResult));
  Chk.AreEqual(4, SizeOf(Winapi.Security.Credentials.UI_UserConsentVerifierAvailability));
  Chk.AreEqual(4, SizeOf(Winapi.UI.Notifications.NotificationSetting));
  Chk.AreEqual(4, SizeOf(Winapi.WinRT.TrustLevel));
  Chk.AreEqual(4, SizeOf(Winapi.WinRT.RO_INIT_TYPE));
end;

procedure TWin32NamesTests.Result_PartsAreDelphis;
begin
  { the values of Delphi 13 }
  Chk.AreEqual(Integer($88760005), Integer(MakeResult(1, $876, 5)));
  Chk.AreEqual(Integer($80070005), Integer(HResultFromWin32(ERROR_ACCESS_DENIED)));
  Chk.AreEqual(Integer($80070005), Integer(HResultFromWin32(Integer($80070005))));
  Chk.AreEqual(5, HResultCode(E_ACCESSDENIED));
  Chk.AreEqual(7, HResultFacility(E_ACCESSDENIED));
  Chk.AreEqual(1, HResultSeverity(E_ACCESSDENIED));
  Chk.IsTrue(IsError(E_ACCESSDENIED) and not IsError(S_OK));
end;

procedure TWin32NamesTests.Tags_OfTheOtherUnits;
begin
  Chk.AreEqual(40, SizeOf(_RTL_CRITICAL_SECTION), '_RTL_CRITICAL_SECTION');
  Chk.AreEqual(8, SizeOf(tagPOINT), 'tagPOINT');
  Chk.AreEqual(8, SizeOf(_FILETIME), '_FILETIME');
  Chk.AreEqual(24, SizeOf(_SECURITY_ATTRIBUTES), '_SECURITY_ATTRIBUTES');
  Chk.AreEqual(32, SizeOf(_OVERLAPPED), '_OVERLAPPED');
  Chk.AreEqual(592, SizeOf(_WIN32_FIND_DATAW), '_WIN32_FIND_DATAW');
  Chk.AreEqual(144, SizeOf(_JOBOBJECT_EXTENDED_LIMIT_INFORMATION), '_JOBOBJECT_EXTENDED_LIMIT_INFORMATION');
  Chk.AreEqual(24, SizeOf(tagVARIANT), 'tagVARIANT');
  Chk.AreEqual(32, SizeOf(tagFORMATETC), 'tagFORMATETC');
  Chk.AreEqual(112, SizeOf(_SHELLEXECUTEINFOW), '_SHELLEXECUTEINFOW');
  Chk.AreEqual(136, SizeOf(_PRINTER_INFO_2W), '_PRINTER_INFO_2W');
  Chk.AreEqual(28, SizeOf(_SERVICE_STATUS), '_SERVICE_STATUS');
  Chk.AreEqual(704, SizeOf(_IP_ADAPTER_INFO), '_IP_ADAPTER_INFO');
  { the W structures, as TProcessEntry32 }
  Chk.AreEqual(SizeOf(TProcessEntry32W), SizeOf(tagPROCESSENTRY32), 'tagPROCESSENTRY32');
  { the same type, not one like it }
  var Times: _FILETIME;
  GetSystemTimeAsFileTime(Times);
  Chk.IsTrue(Times.dwHighDateTime <> 0, 'a time');
end;

procedure TWin32NamesTests.SmallNames;
begin
  var Access: ACCESS_MASK := KEY_READ;
  Chk.IsTrue(Access = DWORD(KEY_READ), 'ACCESS_MASK');
  var Code: FOURCC := $46464952;
  Chk.AreEqual(4, SizeOf(Code), 'FOURCC');
  Chk.AreEqual(3, Integer(CLSCTX_INPROC), 'CLSCTX_INPROC');
  Chk.AreEqual($49, varObject, 'varObject');

  var Text: TBStr := SysAllocString('lumi');
  var Place: PBStr := @Text;
  Chk.AreEqual('lumi', string(Place^), 'TBStr, PBStr');
  Chk.AreEqual(4, Integer(SysStringLen(Text)), 'an automation string');
  SysFreeString(Text);
end;

procedure TWin32NamesTests.Size_StaysAName;
begin
  { Winapi.Windows had SIZE = TSize for a day: it hid the function }
  var Extent: TSize := Size(3, 4);
  Chk.AreEqual(4, Extent.cy, 'the function of System.Types');
  var Size := 5;
  Chk.AreEqual(5, Size, 'a variable');
end;

initialization
  RegisterTest(TWin32NamesTests);

end.
