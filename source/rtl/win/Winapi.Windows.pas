unit Winapi.Windows;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.Windows: the platform's Windows API (Win32.*, generated from Microsoft's metadata by
  tools\win32gen) under the names Delphi code uses. A compatibility unit only - it declares nothing of the API
  itself: the namespaces Delphi's unit covers (kernel, user, GDI, security, registry, services, ...) passed on,
  the SDK macros (Win32.Macros), and Delphi's names of them (Win32.Delphi, last: SendMessage for SendMessageW,
  TWndClassEx, TSecurityAttributes). Here only what Delphi's unit has and the SDK has not: the DLL names, the
  integer type names the metadata does not keep, and Delphi's own spellings. }

interface

{ System.Internal.SharedTypes, not Types: this unit is in the windows package, below the rtl (TRect and TPoint are
  System.Internal.SharedTypes' there, the same types as Types') }
uses
  { the RTL's TRect, TPoint, TSize, TFileTime (Delphi's unit has them: the same types) }
  export System.Internal.SharedTypes,
  { first: a name qualified with this unit (Winapi.Windows.MonitorFromRect) finds Delphi's forms of it }
  export Win32.Delphi,
  export Win32.Types,
  export Win32.Foundation,
  export Win32.Graphics.Gdi,
  { the GDI print jobs: StartDoc, EndDoc, StartPage, EndPage (Delphi's Winapi.Windows has them) }
  export Win32.Storage.Xps,
  export Win32.Security,
  export Win32.System.Registry,
  export Win32.System.Power,
  export Win32.System.IO,
  export Win32.Core.Shell,
  export Win32.UI.WindowsAndMessaging,
  export Win32.System.Threading,
  export Win32.System.Memory,
  export Win32.System.Console,
  export Win32.System.SystemServices,
  export Win32.UI.Input.KeyboardAndMouse,
  export Win32.System.Performance,
  export Win32.Storage.FileSystem,
  export Win32.System.SystemInformation,
  export Win32.Globalization,
  export Win32.System.Diagnostics.Debug,
  export Win32.System.DataExchange,
  export Win32.System.Kernel,
  export Win32.System.Time,
  export Win32.System.Environment,
  export Win32.System.LibraryLoader,
  export Win32.System.Services,
  export Win32.System.EventLog,
  export Win32.System.Diagnostics.ToolHelp,
  export Win32.UI.Input,
  export Win32.UI.Input.Touch,
  export Win32.UI.Input.Pointer,
  export Win32.System.Pipes,
  export Win32.System.WindowsProgramming,
  export Win32.UI.HiDpi,
  { ProcessIdToSessionId, WTSGetActiveConsoleSessionId }
  export Win32.System.RemoteDesktop,
  export Win32.Macros;

const
  { Delphi has both spellings of the dialog results (IDOK and ID_OK) }
  ID_OK = IDOK;
  ID_CANCEL = IDCANCEL;
  ID_ABORT = IDABORT;
  ID_RETRY = IDRETRY;
  ID_IGNORE = IDIGNORE;
  ID_YES = IDYES;
  ID_NO = IDNO;
  ID_CLOSE = IDCLOSE;
  ID_HELP = IDHELP;
  ID_TRYAGAIN = IDTRYAGAIN;
  ID_CONTINUE = IDCONTINUE;

  { THighContrast.dwFlags of SPI_GETHIGHCONTRAST; the metadata keeps them in Win32.UI.Accessibility, Delphi here }
  HCF_HIGHCONTRASTON = $00000001;
  HCF_AVAILABLE = $00000002;
  HCF_HOTKEYACTIVE = $00000004;
  HCF_CONFIRMHOTKEY = $00000008;
  HCF_HOTKEYSOUND = $00000010;
  HCF_INDICATOR = $00000020;
  HCF_HOTKEYAVAILABLE = $00000040;

  kernel32 = 'kernel32.dll';
  user32 = 'user32.dll';
  gdi32 = 'gdi32.dll';
  advapi32 = 'advapi32.dll';
  shell32 = 'shell32.dll';
  comctl32 = 'comctl32.dll';
  version = 'version.dll';
  msimg32 = 'msimg32.dll';
  winspl = 'winspool.drv';

type
  { integer types the SDK names and the metadata keeps as plain integers }
  SIZE_T = NativeUInt;
  SSIZE_T = NativeInt;
  INT_PTR = NativeInt;
  UINT_PTR = NativeUInt;
  LONG_PTR = NativeInt;
  ULONG_PTR = NativeUInt;
  DWORD_PTR = NativeUInt;
  PSIZE_T = ^SIZE_T;
  PULONG_PTR = ^ULONG_PTR;
  PDWORD_PTR = ^DWORD_PTR;
  UINT = Cardinal;
  ULONG = Cardinal;
  LONG = Longint;
  USHORT = Word;
  SHORT = Smallint;
  UCHAR = Byte;
  ACCESS_MASK = DWORD;
  PACCESS_MASK = ^ACCESS_MASK;
  ULONGLONG = UInt64;
  LONGLONG = Int64;
  LANGID = Word;
  LCID = Cardinal;
  LCTYPE = Cardinal;
  ATOM = Word;
  { Delphi's name of it }
  TAtom = Word;
  HFILE = Integer;
  { Delphi's: without HINST a parameter hInst: HINST is taken for its own type (4003) }
  HINST = THandle;
  HDESK = THandle;
  HWINSTA = THandle;
  HGLRC = THandle;
  TColorRef = COLORREF;
  PColorRef = ^TColorRef;
  PUINT = ^UINT;
  PULONG = ^ULONG;
  PLONG = ^LONG;
  PUSHORT = ^USHORT;
  LPVOID = Pointer;
  LPCVOID = Pointer;
  LPBYTE = PByte;
  LPWORD = PWord;
  LPDWORD = PDWord;
  LPWSTR = PWideChar;
  LPCWSTR = PWideChar;
  LPSTR = PAnsiChar;
  LPCSTR = PAnsiChar;
  PLPWSTR = ^LPWSTR;
  { Delphi's: the generic (W) string pointers, a GUID's pointer, System's PWChar }
  LPTSTR = PWideChar;
  LPCTSTR = PWideChar;
  LPGUID = ^TGUID;
  PWChar = PWideChar;

  { the SDK's name of TSize. Pascal ignores case: a type Size is this one where the unit is used }
  SIZE = TSize;
  { C's structure tags of what the RTL declares (those of the generated structures are Win32.Delphi's) }
  tagPOINT = TPoint;
  _RTL_CRITICAL_SECTION = TRTLCriticalSection;

  { GetKeyboardState's buffer }
  TKeyboardState = array[0..255] of Byte;
  PKeyboardState = ^TKeyboardState;

  { Delphi's untyped procedure pointers }
  TFarProc = Pointer;
  TFNWndProc = Pointer;
  TFNDlgProc = Pointer;
  TFNHookProc = Pointer;
  TFNTimerProc = Pointer;
  TFNTopLevelExceptionFilter = Pointer;
  TFNThreadStartRoutine = Pointer;

  { Delphi's LARGE_INTEGER: the union (the metadata passes an Int64) }
  _LARGE_INTEGER = record
    case Integer of
      0: (LowPart: Cardinal; HighPart: Longint);
      1: (QuadPart: Int64);
  end;
  LARGE_INTEGER = _LARGE_INTEGER;
  TLargeInteger = Int64;
  PLargeInteger = ^TLargeInteger;
  _ULARGE_INTEGER = record
    case Integer of
      0: (LowPart: Cardinal; HighPart: Cardinal);
      1: (QuadPart: UInt64);
  end;
  ULARGE_INTEGER = _ULARGE_INTEGER;
  TULargeInteger = ULARGE_INTEGER;
  PULargeInteger = ^TULargeInteger;

  { Delphi's spelling of INPUT (the type field is Itype) }
  TInput = record
    Itype: Cardinal;
    case Integer of
      0: (mi: TMouseInput);
      1: (ki: TKeybdInput);
      2: (hi: THardwareInput);
  end;
  PInput = ^TInput;

function SendInput(cInputs: UINT; var pInputs: TInput; cbSize: Integer): UINT; overload; stdcall;
  external user32 name 'SendInput';
function SendInput(cInputs: UINT; pInputs: PInput; cbSize: Integer): UINT; overload; stdcall;
  external user32 name 'SendInput';

{ Delphi code that lists Winapi.Windows after System.Types still calls the Rect() and Point() functions }
function Rect(Left, Top, Right, Bottom: Integer): TRect; overload; inline;
function Rect(const TopLeft, BottomRight: TPoint): TRect; overload; inline;
function Point(X, Y: Integer): TPoint; inline;

{ Delphi passes a string where DrawText takes the text }
function DrawText(DC: HDC; const Text: string; Count: Integer; var Rect: TRect; Format: UINT): Integer; overload;
function DrawText(DC: HDC; Text: PWideChar; Count: Integer; var Rect: TRect; Format: UINT): Integer; overload;

function InterlockedExchangePointer(var Target: Pointer; Value: Pointer): Pointer; inline;

{ job objects }
type
  { 4 bytes, as Windows reads it }
  {$MINENUMSIZE 4}
  JOBOBJECTINFOCLASS = (JobObjectInfoClassPadding0, JobObjectBasicAccountingInformation,
    JobObjectBasicLimitInformation, JobObjectBasicProcessIdList, JobObjectBasicUIRestrictions,
    JobObjectSecurityLimitInformation, JobObjectEndOfJobTimeInformation,
    JobObjectAssociateCompletionPortInformation, JobObjectBasicAndIoAccountingInformation,
    JobObjectExtendedLimitInformation);
  {$MINENUMSIZE DEFAULT}
  _JOBOBJECTINFOCLASS = JOBOBJECTINFOCLASS;
  TJobObjectInfoClass = JOBOBJECTINFOCLASS;
  JOBOBJECT_BASIC_ACCOUNTING_INFORMATION = record
    TotalUserTime: LARGE_INTEGER;
    TotalKernelTime: LARGE_INTEGER;
    ThisPeriodTotalUserTime: LARGE_INTEGER;
    ThisPeriodTotalKernelTime: LARGE_INTEGER;
    TotalPageFaultCount: DWORD;
    TotalProcesses: DWORD;
    ActiveProcesses: DWORD;
    TotalTerminatedProcesses: DWORD;
  end;
  JOBOBJECT_BASIC_LIMIT_INFORMATION = record
    PerProcessUserTimeLimit: LARGE_INTEGER;
    PerJobUserTimeLimit: LARGE_INTEGER;
    LimitFlags: DWORD;
    MinimumWorkingSetSize: SIZE_T;
    MaximumWorkingSetSize: SIZE_T;
    ActiveProcessLimit: DWORD;
    Affinity: ULONG_PTR;
    PriorityClass: DWORD;
    SchedulingClass: DWORD;
  end;
  IO_COUNTERS = record
    ReadOperationCount: UInt64;
    WriteOperationCount: UInt64;
    OtherOperationCount: UInt64;
    ReadTransferCount: UInt64;
    WriteTransferCount: UInt64;
    OtherTransferCount: UInt64;
  end;
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION = record
    BasicLimitInformation: JOBOBJECT_BASIC_LIMIT_INFORMATION;
    IoInfo: IO_COUNTERS;
    ProcessMemoryLimit: SIZE_T;
    JobMemoryLimit: SIZE_T;
    PeakProcessMemoryUsed: SIZE_T;
    PeakJobMemoryUsed: SIZE_T;
  end;
  _JOBOBJECT_BASIC_LIMIT_INFORMATION = JOBOBJECT_BASIC_LIMIT_INFORMATION;
  _IO_COUNTERS = IO_COUNTERS;
  _JOBOBJECT_EXTENDED_LIMIT_INFORMATION = JOBOBJECT_EXTENDED_LIMIT_INFORMATION;

const
  JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = $00002000;
  JOB_OBJECT_LIMIT_BREAKAWAY_OK = $00000800;
  JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK = $00001000;
  REPLACEFILE_WRITE_THROUGH = $00000001;
  REPLACEFILE_IGNORE_MERGE_ERRORS = $00000002;
  REPLACEFILE_IGNORE_ACL_ERRORS = $00000004;
  PROCESSOR_ARCHITECTURE_INTEL = 0;
  PROCESSOR_ARCHITECTURE_ARM = 5;
  PROCESSOR_ARCHITECTURE_IA64 = 6;
  PROCESSOR_ARCHITECTURE_AMD64 = 9;
  PROCESSOR_ARCHITECTURE_ARM64 = 12;
  PROCESSOR_ARCHITECTURE_UNKNOWN = $FFFF;
  { the SDK's old aliases the metadata leaves out (winbase.h) }
  GMEM_DDESHARE = $2000;
  GMEM_SHARE = $2000;
  GMEM_LOWER = $1000;

function CreateJobObject(lpJobAttributes: PSecurityAttributes; lpName: PWideChar): THandle; overload; stdcall;
  external kernel32 name 'CreateJobObjectW';
function CreateJobObject(var lpJobAttributes: TSecurityAttributes; lpName: PWideChar): THandle; overload; stdcall;
  external kernel32 name 'CreateJobObjectW';
function CreateJobObjectW(lpJobAttributes: PSecurityAttributes; lpName: PWideChar): THandle; overload; stdcall;
  external kernel32 name 'CreateJobObjectW';
function CreateJobObjectW(var lpJobAttributes: TSecurityAttributes; lpName: PWideChar): THandle; overload; stdcall;
  external kernel32 name 'CreateJobObjectW';
function AssignProcessToJobObject(hJob, hProcess: THandle): BOOL; stdcall; external kernel32 name 'AssignProcessToJobObject';
function TerminateJobObject(hJob: THandle; uExitCode: UINT): BOOL; stdcall; external kernel32 name 'TerminateJobObject';
function SetInformationJobObject(hJob: THandle; JobObjectInformationClass: JOBOBJECTINFOCLASS;
  lpJobObjectInformation: Pointer; cbJobObjectInformationLength: DWORD): BOOL; stdcall;
  external kernel32 name 'SetInformationJobObject';
function QueryInformationJobObject(hJob: THandle; JobObjectInformationClass: JOBOBJECTINFOCLASS;
  lpJobObjectInformation: Pointer; cbJobObjectInformationLength: DWORD; lpReturnLength: PDWORD): BOOL; stdcall;
  external kernel32 name 'QueryInformationJobObject';

function ReplaceFileW(lpReplacedFileName, lpReplacementFileName, lpBackupFileName: PWideChar;
  dwReplaceFlags: DWORD; lpExclude, lpReserved: Pointer): BOOL; stdcall; external kernel32 name 'ReplaceFileW';
function ReplaceFile(lpReplacedFileName, lpReplacementFileName, lpBackupFileName: PWideChar;
  dwReplaceFlags: DWORD; lpExclude, lpReserved: Pointer): BOOL; stdcall; external kernel32 name 'ReplaceFileW';

{ Delphi's: an untyped pointer (@Fn := GetProcAddress(...)); the metadata's FARPROC is a function type }
function GetProcAddress(hModule: HMODULE; lpProcName: PAnsiChar): Pointer; overload; stdcall;
  external kernel32 name 'GetProcAddress';
{ Delphi's: the name as a string (export names are ASCII) }
function GetProcAddress(hModule: HMODULE; lpProcName: PWideChar): Pointer; overload;

{ TSmallPoint (mouse messages' coordinates) and TPoint }
function SmallPointToPoint(const P: TSmallPoint): TPoint; inline;
function PointToSmallPoint(const P: TPoint): TSmallPoint; inline;

{ winuser.h's macros that Delphi has as functions. CreateWindow is CreateWindowEx without an extended style; a dialog's
  without Param has no initial parameter. A dialog's procedure is a function by its name, or its address }
type
  TDlgTemplate = DLGTEMPLATE;

function CreateWindow(lpClassName, lpWindowName: PWideChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
function CreateWindowW(lpClassName, lpWindowName: PWideChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
function CreateWindowA(lpClassName, lpWindowName: PAnsiChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
function CreateDialog(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialog(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBox(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBox(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;
function CreateDialogW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialogW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBoxW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBoxW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;
function CreateDialogA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialogA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBoxA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBoxA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;
function CreateDialogIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialogIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBoxIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBoxIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;
function CreateDialogIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialogIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBoxIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBoxIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;
function CreateDialogIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND; overload;
function CreateDialogIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND; overload;
function DialogBoxIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR; overload;
function DialogBoxIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR; overload;

{ the names a program for the 16 bit Windows used, which the SDK keeps as macros: a task is a thread now (GetWindowTask gives
  the window's thread's number) }
function GetWindowTask(hWnd: HWND): THandle;
function EnumTaskWindows(hTask: THandle; lpfn: Pointer; lParam: LPARAM): BOOL;
function PostAppMessage(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
function PostAppMessageW(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
function PostAppMessageA(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
function GetNextWindow(hWnd: HWND; uCmd: UINT): HWND;
function CopyCursor(pcur: HCURSOR): HCURSOR;
function MakeProcInstance(Proc: Pointer; Instance: THandle): Pointer;
procedure FreeProcInstance(Proc: Pointer);
function GlobalDiscard(h: HGLOBAL): HGLOBAL;
function LocalDiscard(h: HLOCAL): HLOCAL;

{ the user signed off, the computer shut down or started again (EWX_LOGOFF, EWX_SHUTDOWN, EWX_REBOOT ...): ExitWindows is
  the sign off }
function ExitWindowsEx(uFlags: UINT; dwReason: DWORD): BOOL; stdcall; external user32 name 'ExitWindowsEx';
function ExitWindows(dwReserved: DWORD; Code: UINT): BOOL;

{ winnt.h: a locale made of a language and a way to sort, and its parts }
function MAKELCID(wLanguageID, wSortID: Word): DWORD;
function MAKESORTLCID(wLanguageID, wSortID, wSortVersion: Word): DWORD;
function LANGIDFROMLCID(lcid: LCID): Word;
function SORTIDFROMLCID(lcid: LCID): Word;

{ wingdi.h: a color by its place in a palette or the nearest one in it, one of cyan, magenta, yellow and black, a
  ternary operation for MaskBlt }
function PALETTEINDEX(i: Word): COLORREF;
function PALETTERGB(r, g, b: Byte): COLORREF;
function CMYK(c, m, y, k: Byte): COLORREF;
function GetKValue(cmyk: COLORREF): Byte;
function GetYValue(cmyk: COLORREF): Byte;
function GetMValue(cmyk: COLORREF): Byte;
function GetCValue(cmyk: COLORREF): Byte;
function MAKEROP4(fore, back: DWORD): DWORD;

const
  { winerror.h: in an HRESULT made of an NTSTATUS }
  FACILITY_NT_BIT = $10000000;

{ winerror.h: an HRESULT and its parts, by Delphi's names. The parts are shifted as a DWORD: severity is 0 or 1 }
function IsError(Status: HRESULT): BOOL;
function HResultCode(hr: HRESULT): Integer;
function HResultFacility(hr: HRESULT): Integer;
function HResultSeverity(hr: HRESULT): Integer;
function MakeResult(Severity, Facility, Code: Integer): HRESULT;
{ what is an HRESULT already (negative) stays as it is, as the SDK has it; Delphi's makes another error of it }
function HResultFromWin32(x: Integer): HRESULT;
function HResultFromNT(x: Integer): HRESULT;

{ minwinbase.h: the overlapped operation has ended }
function HasOverlappedIoCompleted(const Overlapped: TOverlapped): BOOL;

{$IFDEF CPUX64}
const
  { the CONTEXT flags of this processor (the metadata names them per processor) }
  CONTEXT_CONTROL = CONTEXT_CONTROL_AMD64;
  CONTEXT_INTEGER = CONTEXT_INTEGER_AMD64;
  CONTEXT_SEGMENTS = CONTEXT_SEGMENTS_AMD64;
  CONTEXT_FLOATING_POINT = CONTEXT_FLOATING_POINT_AMD64;
  CONTEXT_DEBUG_REGISTERS = CONTEXT_DEBUG_REGISTERS_AMD64;
  CONTEXT_FULL = CONTEXT_FULL_AMD64;
  CONTEXT_ALL = CONTEXT_ALL_AMD64;
{$ENDIF}

implementation

function GetProcAddress(hModule: HMODULE; lpProcName: PWideChar): Pointer;
begin
  { an ordinal (MAKEINTRESOURCE) passes as it is }
  if NativeUInt(lpProcName) <= $FFFF then
    Exit(GetProcAddress(hModule, PAnsiChar(lpProcName)));
  var AnsiName := AnsiString(UnicodeString(lpProcName));
  Result := GetProcAddress(hModule, PAnsiChar(AnsiName));
end;

function SmallPointToPoint(const P: TSmallPoint): TPoint;
begin
  Result.X := P.X;
  Result.Y := P.Y;
end;

function PointToSmallPoint(const P: TPoint): TSmallPoint;
begin
  Result.X := P.X;
  Result.Y := P.Y;
end;

function Rect(Left, Top, Right, Bottom: Integer): TRect;
begin
  Result.Left := Left;
  Result.Top := Top;
  Result.Right := Right;
  Result.Bottom := Bottom;
end;

function Rect(const TopLeft, BottomRight: TPoint): TRect;
begin
  Result.Left := TopLeft.X;
  Result.Top := TopLeft.Y;
  Result.Right := BottomRight.X;
  Result.Bottom := BottomRight.Y;
end;

function Point(X, Y: Integer): TPoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

function DrawText(DC: HDC; const Text: string; Count: Integer; var Rect: TRect; Format: UINT): Integer;
begin
  Result := Win32.Graphics.Gdi.DrawTextW(DC, PWideChar(UnicodeString(Text)), Count, Rect, Format);
end;

function DrawText(DC: HDC; Text: PWideChar; Count: Integer; var Rect: TRect; Format: UINT): Integer;
begin
  Result := Win32.Graphics.Gdi.DrawTextW(DC, Text, Count, Rect, Format);
end;

function InterlockedExchangePointer(var Target: Pointer; Value: Pointer): Pointer;
begin
  Result := System.InterlockedExchange(Target, Value);
end;

function CreateWindow(lpClassName, lpWindowName: PWideChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
begin
  Result := CreateWindowExW(WINDOW_EX_STYLE(0), lpClassName, lpWindowName, WINDOW_STYLE(dwStyle), X, Y, nWidth, nHeight, hWndParent,
    hMenu, hInstance, lpParam);
end;

function CreateWindowW(lpClassName, lpWindowName: PWideChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
begin
  Result := CreateWindowExW(WINDOW_EX_STYLE(0), lpClassName, lpWindowName, WINDOW_STYLE(dwStyle), X, Y, nWidth, nHeight, hWndParent,
    hMenu, hInstance, lpParam);
end;

function CreateWindowA(lpClassName, lpWindowName: PAnsiChar; dwStyle: DWORD; X, Y, nWidth, nHeight: Integer;
  hWndParent: HWND; hMenu: HMENU; hInstance: HINST; lpParam: Pointer): HWND;
begin
  Result := CreateWindowExA(WINDOW_EX_STYLE(0), lpClassName, lpWindowName, WINDOW_STYLE(dwStyle), X, Y, nWidth, nHeight, hWndParent,
    hMenu, hInstance, lpParam);
end;

function CreateDialog(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialog(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBox(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBox(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxW(hInstance: HINST; lpTemplateName: PWideChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxParamW(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogParamA(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogParamA(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxParamA(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxA(hInstance: HINST; lpTemplateName: PAnsiChar; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxParamA(hInstance, lpTemplateName, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogIndirectParamW(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function CreateDialogIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogIndirectParamW(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxIndirectParamW(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function DialogBoxIndirect(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxIndirectParamW(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogIndirectParamW(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function CreateDialogIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogIndirectParamW(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxIndirectParamW(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function DialogBoxIndirectW(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxIndirectParamW(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function CreateDialogIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): HWND;
begin
  Result := CreateDialogIndirectParamA(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function CreateDialogIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): HWND;
begin
  Result := CreateDialogIndirectParamA(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function DialogBoxIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: DLGPROC): INT_PTR;
begin
  Result := DialogBoxIndirectParamA(hInstance, @lpTemplate, hWndParent, Pointer(lpDialogFunc), 0);
end;

function DialogBoxIndirectA(hInstance: HINST; const lpTemplate: TDlgTemplate; hWndParent: HWND;
  lpDialogFunc: Pointer): INT_PTR;
begin
  Result := DialogBoxIndirectParamA(hInstance, @lpTemplate, hWndParent, lpDialogFunc, 0);
end;

function GetWindowTask(hWnd: HWND): THandle;
begin
  Result := GetWindowThreadProcessId(hWnd, nil);
end;

function EnumTaskWindows(hTask: THandle; lpfn: Pointer; lParam: LPARAM): BOOL;
begin
  Result := EnumThreadWindows(DWORD(hTask), WNDENUMPROC(lpfn), lParam);
end;

function PostAppMessage(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
begin
  Result := PostThreadMessageW(idThread, Msg, wParam, lParam);
end;

function PostAppMessageW(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
begin
  Result := PostThreadMessageW(idThread, Msg, wParam, lParam);
end;

function PostAppMessageA(idThread: DWORD; Msg: UINT; wParam: WPARAM; lParam: LPARAM): BOOL;
begin
  Result := PostThreadMessageA(idThread, Msg, wParam, lParam);
end;

function GetNextWindow(hWnd: HWND; uCmd: UINT): HWND;
begin
  Result := GetWindow(hWnd, GET_WINDOW_CMD(uCmd));
end;

function CopyCursor(pcur: HCURSOR): HCURSOR;
begin
  Result := HCURSOR(CopyIcon(HICON(pcur)));
end;

function MakeProcInstance(Proc: Pointer; Instance: THandle): Pointer;
begin
  Result := Proc;
end;

procedure FreeProcInstance(Proc: Pointer);
begin
  { MakeProcInstance made nothing }
end;

function GlobalDiscard(h: HGLOBAL): HGLOBAL;
begin
  Result := GlobalReAlloc(h, 0, GMEM_MOVEABLE);
end;

function LocalDiscard(h: HLOCAL): HLOCAL;
begin
  Result := LocalReAlloc(h, 0, LMEM_MOVEABLE);
end;

function ExitWindows(dwReserved: DWORD; Code: UINT): BOOL;
begin
  Result := ExitWindowsEx(0, $FFFFFFFF);
end;

function MAKELCID(wLanguageID, wSortID: Word): DWORD;
begin
  Result := (DWORD(wSortID) shl 16) or wLanguageID;
end;

function MAKESORTLCID(wLanguageID, wSortID, wSortVersion: Word): DWORD;
begin
  Result := MAKELCID(wLanguageID, wSortID) or (DWORD(wSortVersion) shl 20);
end;

function LANGIDFROMLCID(lcid: LCID): Word;
begin
  Result := Word(lcid);
end;

function SORTIDFROMLCID(lcid: LCID): Word;
begin
  Result := Word((lcid shr 16) and $F);
end;

function PALETTEINDEX(i: Word): COLORREF;
begin
  Result := $01000000 or COLORREF(i);
end;

function PALETTERGB(r, g, b: Byte): COLORREF;
begin
  Result := $02000000 or RGB(r, g, b);
end;

function CMYK(c, m, y, k: Byte): COLORREF;
begin
  Result := k or (COLORREF(y) shl 8) or (COLORREF(m) shl 16) or (COLORREF(c) shl 24);
end;

function GetKValue(cmyk: COLORREF): Byte;
begin
  Result := Byte(cmyk);
end;

function GetYValue(cmyk: COLORREF): Byte;
begin
  Result := Byte(cmyk shr 8);
end;

function GetMValue(cmyk: COLORREF): Byte;
begin
  Result := Byte(cmyk shr 16);
end;

function GetCValue(cmyk: COLORREF): Byte;
begin
  Result := Byte(cmyk shr 24);
end;

function MAKEROP4(fore, back: DWORD): DWORD;
begin
  Result := ((back shl 8) and $FF000000) or fore;
end;

function IsError(Status: HRESULT): BOOL;
begin
  Result := Status < 0;
end;

function HResultCode(hr: HRESULT): Integer;
begin
  Result := hr and $FFFF;
end;

function HResultFacility(hr: HRESULT): Integer;
begin
  Result := Integer((DWORD(hr) shr 16) and $1FFF);
end;

function HResultSeverity(hr: HRESULT): Integer;
begin
  Result := Integer(DWORD(hr) shr 31);
end;

function MakeResult(Severity, Facility, Code: Integer): HRESULT;
begin
  Result := HRESULT((DWORD(Severity) shl 31) or (DWORD(Facility) shl 16) or DWORD(Code));
end;

function HResultFromWin32(x: Integer): HRESULT;
begin
  Result := HRESULT_FROM_WIN32(DWORD(x));
end;

function HResultFromNT(x: Integer): HRESULT;
begin
  Result := x or FACILITY_NT_BIT;
end;

function HasOverlappedIoCompleted(const Overlapped: TOverlapped): BOOL;
begin
  Result := Overlapped.Internal <> STATUS_PENDING;
end;

end.
