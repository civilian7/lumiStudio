{
    The platform's addition to the FPC run time library (not an FPC unit).

    The Windows API as the RTL's FPC sources name it, on the platform's
    generated bindings (source\rtl\win32, Win32.*) instead of FPC's windows
    unit.

 **********************************************************************}
unit System.Internal.WinRtl;

{ sysutils, classes and the other RTL units that called FPC's windows unit use
  this one instead: their code stays FPC's (one changed uses clause each, so
  they compare cleanly with FPC's), and the rtl package holds no Windows
  binding of FPC's. What this unit adds is only what FPC's names differ in
  (TSystemTime for SYSTEMTIME, ...) - everything else is the Win32.* units'. }

{$mode unleashed}

interface

uses export
  System.Internal.SharedTypes,
  Win32.Types,
  Win32.Foundation,
  Win32.Globalization,
  Win32.Storage.FileSystem,
  Win32.System.Console,
  Win32.System.Diagnostics.Debug,
  Win32.System.Environment,
  Win32.System.Kernel,
  Win32.System.LibraryLoader,
  Win32.System.Memory,
  Win32.System.SystemInformation,
  Win32.System.SystemServices,
  Win32.System.Threading,
  Win32.System.Time,
  Win32.System.WindowsProgramming,
  Win32.System.Registry,
  Win32.System.IO,
  Win32.NetworkManagement.WNet,
  Win32.Security,
  Win32.UI.WindowsAndMessaging,
  Win32.Macros;

{ FPC's windows unit names (its "T" record names and other spellings) for the SDK's }
type
  TExceptionRecord = EXCEPTION_RECORD;
  PExceptionRecord = ^EXCEPTION_RECORD;
  LCID = Cardinal;
  ULONG = Cardinal;
  USHORT = Word;
  LPWSTR = PWideChar;
  TTimeZoneInformation = TIME_ZONE_INFORMATION;
  PTimeZoneInformation = ^TIME_ZONE_INFORMATION;
  TDynamicTimeZoneInformation = DYNAMIC_TIME_ZONE_INFORMATION;
  PDynamicTimeZoneInformation = ^DYNAMIC_TIME_ZONE_INFORMATION;
  TRemoteNameInfoW = REMOTE_NAME_INFOW;
  PRemoteNameInfoW = ^REMOTE_NAME_INFOW;
  PWChar = PWideChar;
  WINBOOL = BOOL;
  CALID = Cardinal;
  TCPInfo = CPINFO;
  TStartupInfoW = STARTUPINFOW;
  TProcessInformation = PROCESS_INFORMATION;
  TOSVersionInfo = OSVERSIONINFOW;
  TOSVersionInfoW = OSVERSIONINFOW;
  TMsg = MSG;
  TMemoryBasicInformation = MEMORY_BASIC_INFORMATION;
  UINT = Cardinal;
  LONG_PTR = NativeInt;
  PVOID = Pointer;
  TWin32FindDataW = WIN32_FIND_DATAW;
  PWin32FindDataW = ^WIN32_FIND_DATAW;
  TLargeInteger = Int64;
  PLargeInteger = ^Int64;
  TFINDEX_INFO_LEVELS = FINDEX_INFO_LEVELS;
  PVSFixedFileInfo = ^VS_FIXEDFILEINFO;

{ FPC's signatures where the SDK's (as the bindings have them) differ: the RTL's code calls these }
function GetDiskFreeSpaceExW(Directory: PWideChar; var FreeAvailable, TotalSpace: TLargeInteger;
  TotalFree: PLargeInteger): BOOL; stdcall;
function VerQueryValue(pBlock: Pointer; lpSubBlock: PWideChar; out lplpBuffer; out puLen: Cardinal): BOOL; inline;
function GetDiskFreeSpace(lpRootPathName: PWideChar; var lpSectorsPerCluster, lpBytesPerSector, lpNumberOfFreeClusters,
  lpTotalNumberOfClusters: Cardinal): BOOL; inline;
function DosDateTimeToFileTime(wFatDate, wFatTime: Word; lpFileTime: PFileTime): BOOL; inline;
function GetVersionEx(var lpVersionInformation: OSVERSIONINFOW): BOOL; inline;
function GetModuleHandle(lpModuleName: PWideChar): HMODULE; inline;
function GetEnvironmentStringsA: PAnsiChar; inline;
function DuplicateHandle(hSourceProcessHandle, hSourceHandle, hTargetProcessHandle: HANDLE; lpTargetHandle: PHANDLE;
  dwDesiredAccess: Cardinal; bInheritHandle: BOOL; dwOptions: Cardinal): BOOL; inline;
function VirtualQuery(lpAddress: Pointer; var lpBuffer: MEMORY_BASIC_INFORMATION; dwLength: NativeUInt): NativeUInt; overload; inline;
function VirtualQuery(lpAddress: Pointer; lpBuffer: PMEMORY_BASIC_INFORMATION; dwLength: NativeUInt): NativeUInt; overload; inline;
function GetModuleFileName(hModule: HMODULE; lpFilename: PWideChar; nSize: Cardinal): Cardinal; inline;
function PeekMessage(out lpMsg: MSG; aHWnd: HWND; wMsgFilterMin, wMsgFilterMax, wRemoveMsg: Cardinal): BOOL; inline;
function ReadFile(hFile: HANDLE; out Buffer; nNumberOfBytesToRead: Cardinal; var lpNumberOfBytesRead: Cardinal;
  lpOverlapped: POVERLAPPED): BOOL; inline;
function WriteFile(hFile: HANDLE; const Buffer; nNumberOfBytesToWrite: Cardinal; var lpNumberOfBytesWritten: Cardinal;
  lpOverlapped: POVERLAPPED): BOOL; inline;

implementation

function DosDateTimeToFileTime(wFatDate, wFatTime: Word; lpFileTime: PFileTime): BOOL;
begin
  Result := Win32.System.WindowsProgramming.DosDateTimeToFileTime(wFatDate, wFatTime, lpFileTime^);
end;

function GetVersionEx(var lpVersionInformation: OSVERSIONINFOW): BOOL;
begin
  Result := GetVersionExW(lpVersionInformation);
end;

function PeekMessage(out lpMsg: MSG; aHWnd: HWND; wMsgFilterMin, wMsgFilterMax, wRemoveMsg: Cardinal): BOOL;
begin
  Result := PeekMessageW(lpMsg, aHWnd, wMsgFilterMin, wMsgFilterMax, PEEK_MESSAGE_REMOVE_TYPE(wRemoveMsg));
end;

function DuplicateHandle(hSourceProcessHandle, hSourceHandle, hTargetProcessHandle: HANDLE; lpTargetHandle: PHANDLE;
  dwDesiredAccess: Cardinal; bInheritHandle: BOOL; dwOptions: Cardinal): BOOL;
begin
  Result := Win32.Foundation.DuplicateHandle(hSourceProcessHandle, hSourceHandle, hTargetProcessHandle, lpTargetHandle^,
    dwDesiredAccess, bInheritHandle, DUPLICATE_HANDLE_OPTIONS(dwOptions));
end;

function VirtualQuery(lpAddress: Pointer; var lpBuffer: MEMORY_BASIC_INFORMATION; dwLength: NativeUInt): NativeUInt;
begin
  Result := Win32.System.Memory.VirtualQuery(lpAddress, @lpBuffer, dwLength);
end;

function VirtualQuery(lpAddress: Pointer; lpBuffer: PMEMORY_BASIC_INFORMATION; dwLength: NativeUInt): NativeUInt;
begin
  Result := Win32.System.Memory.VirtualQuery(lpAddress, lpBuffer, dwLength);
end;

function GetModuleFileName(hModule: HMODULE; lpFilename: PWideChar; nSize: Cardinal): Cardinal;
begin
  Result := GetModuleFileNameW(hModule, lpFilename, nSize);
end;

{ kernel32's ANSI export has no A suffix (the bindings' GetEnvironmentStrings is the W one, as Delphi's) }
function AnsiEnvironmentStrings: PAnsiChar; stdcall; external 'kernel32.dll' name 'GetEnvironmentStrings';

function GetEnvironmentStringsA: PAnsiChar;
begin
  Result := AnsiEnvironmentStrings;
end;

function GetModuleHandle(lpModuleName: PWideChar): HMODULE;
begin
  Result := GetModuleHandleW(lpModuleName);
end;

function GetDiskFreeSpace(lpRootPathName: PWideChar; var lpSectorsPerCluster, lpBytesPerSector, lpNumberOfFreeClusters,
  lpTotalNumberOfClusters: Cardinal): BOOL;
begin
  Result := GetDiskFreeSpaceW(lpRootPathName, @lpSectorsPerCluster, @lpBytesPerSector, @lpNumberOfFreeClusters,
    @lpTotalNumberOfClusters);
end;

function ReadFile(hFile: HANDLE; out Buffer; nNumberOfBytesToRead: Cardinal; var lpNumberOfBytesRead: Cardinal;
  lpOverlapped: POVERLAPPED): BOOL;
begin
  Result := Win32.Storage.FileSystem.ReadFile(hFile, @Buffer, nNumberOfBytesToRead, @lpNumberOfBytesRead, lpOverlapped);
end;

function WriteFile(hFile: HANDLE; const Buffer; nNumberOfBytesToWrite: Cardinal; var lpNumberOfBytesWritten: Cardinal;
  lpOverlapped: POVERLAPPED): BOOL;
begin
  Result := Win32.Storage.FileSystem.WriteFile(hFile, @Buffer, nNumberOfBytesToWrite, @lpNumberOfBytesWritten, lpOverlapped);
end;

function VerQueryValue(pBlock: Pointer; lpSubBlock: PWideChar; out lplpBuffer; out puLen: Cardinal): BOOL;
begin
  Result := VerQueryValueW(pBlock, lpSubBlock, lplpBuffer, puLen);
end;

function GetDiskFreeSpaceExW(Directory: PWideChar; var FreeAvailable, TotalSpace: TLargeInteger;
  TotalFree: PLargeInteger): BOOL; stdcall;
begin
  Result := Win32.Storage.FileSystem.GetDiskFreeSpaceExW(Directory, PUInt64(@FreeAvailable), PUInt64(@TotalSpace),
    PUInt64(TotalFree));
end;

end.
