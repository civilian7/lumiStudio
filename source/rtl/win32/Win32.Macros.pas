unit Win32.Macros;

{ The Windows SDK macros that the metadata cannot carry (they are C
  preprocessor macros, not declarations). Hand-written; win32gen copies this
  file next to the generated units and puts it in the win32 package. Names and
  results follow the SDK headers (minwindef.h, winerror.h, windowsx.h). }

{ part of the windows package, below the RTL: compiled with the RTL's options, so it says its mode }
{$mode objfpc}{$H+}

interface

uses
  Win32.Foundation;

const
  { timezoneapi.h: GetTimeZoneInformation's failure }
  TIME_ZONE_ID_INVALID = Cardinal($FFFFFFFF);
  { winuser.h's resource types the metadata leaves out (MAKEINTRESOURCE(RT_ICON + DIFFERENCE), ...) }
  RT_STRING = PWSTR(6);
  RT_RCDATA = PWSTR(10);
  RT_GROUP_CURSOR = PWSTR(12);
  RT_GROUP_ICON = PWSTR(14);
  RT_MANIFEST = PWSTR(24);

function SUCCEEDED(hr: HRESULT): Boolean; inline;
function FAILED(hr: HRESULT): Boolean; inline;
function HRESULT_FROM_WIN32(x: Cardinal): HRESULT; inline;

function LOWORD(l: NativeUInt): Word; inline;
function HIWORD(l: NativeUInt): Word; inline;
function LOBYTE(w: NativeUInt): Byte; inline;
function HIBYTE(w: NativeUInt): Byte; inline;
function MAKEWORD(a, b: Byte): Word; inline;
function MAKELONG(a, b: Word): Cardinal; inline;
function MAKEWPARAM(l, h: Word): WPARAM; inline;
function MAKELPARAM(l, h: Word): LPARAM; inline;
function MAKELRESULT(l, h: Word): LRESULT; inline;

{ windowsx.h: signed coordinates from a mouse message }
function GET_X_LPARAM(lp: LPARAM): Integer; inline;
function GET_Y_LPARAM(lp: LPARAM): Integer; inline;
function GET_WHEEL_DELTA_WPARAM(wp: WPARAM): SmallInt; inline;
function GET_KEYSTATE_WPARAM(wp: WPARAM): Word; inline;

{ winuser.h: an integer resource identifier where a name is expected }
function MAKEINTRESOURCEW(i: Word): PWideChar; inline;
function MAKEINTRESOURCEA(i: Word): PAnsiChar; inline;
{ the UNICODE name (winuser.h: MAKEINTRESOURCE is MAKEINTRESOURCEW) }
function MAKEINTRESOURCE(i: Word): PWideChar; inline;
function IS_INTRESOURCE(p: Pointer): Boolean; inline;
{ winbase.h: an atom where a string is expected (a window class by its atom); Delphi's MakeIntAtom }
function MAKEINTATOM(i: Word): PWideChar; inline;

{ wingdi.h: a COLORREF (0x00bbggrr) and its parts }
function RGB(r, g, b: Byte): COLORREF; inline;
function GetRValue(rgb: COLORREF): Byte; inline;
function GetGValue(rgb: COLORREF): Byte; inline;
function GetBValue(rgb: COLORREF): Byte; inline;

{ winnt.h: a language identifier and its parts }
function MAKELANGID(p, s: Word): Word; inline;
function PRIMARYLANGID(lgid: Word): Word; inline;
function SUBLANGID(lgid: Word): Word; inline;

{ winbase.h / minwinbase.h: the memory macros (RtlZeroMemory, RtlFillMemory, RtlCopyMemory, RtlMoveMemory) }
procedure ZeroMemory(Destination: Pointer; Length: NativeUInt); inline;
procedure FillMemory(Destination: Pointer; Length: NativeUInt; Fill: Byte); inline;
procedure CopyMemory(Destination: Pointer; Source: Pointer; Length: NativeUInt); inline;
procedure MoveMemory(Destination: Pointer; Source: Pointer; Length: NativeUInt); inline;

implementation

function SUCCEEDED(hr: HRESULT): Boolean;
begin
  Result := hr >= 0;
end;

function FAILED(hr: HRESULT): Boolean;
begin
  Result := hr < 0;
end;

function HRESULT_FROM_WIN32(x: Cardinal): HRESULT;
begin
  if HRESULT(x) <= 0 then
    Result := HRESULT(x)
  else
    Result := HRESULT((x and $0000FFFF) or (7 shl 16) or $80000000);
end;

function LOWORD(l: NativeUInt): Word;
begin
  Result := Word(l and $FFFF);
end;

function HIWORD(l: NativeUInt): Word;
begin
  Result := Word((l shr 16) and $FFFF);
end;

function LOBYTE(w: NativeUInt): Byte;
begin
  Result := Byte(w and $FF);
end;

function HIBYTE(w: NativeUInt): Byte;
begin
  Result := Byte((w shr 8) and $FF);
end;

function MAKEWORD(a, b: Byte): Word;
begin
  Result := Word(a) or (Word(b) shl 8);
end;

function MAKELONG(a, b: Word): Cardinal;
begin
  Result := Cardinal(a) or (Cardinal(b) shl 16);
end;

function MAKEWPARAM(l, h: Word): WPARAM;
begin
  Result := WPARAM(MAKELONG(l, h));
end;

function MAKELPARAM(l, h: Word): LPARAM;
begin
  Result := LPARAM(MAKELONG(l, h));
end;

function MAKELRESULT(l, h: Word): LRESULT;
begin
  Result := LRESULT(MAKELONG(l, h));
end;

function GET_X_LPARAM(lp: LPARAM): Integer;
begin
  Result := SmallInt(LOWORD(NativeUInt(lp)));
end;

function GET_Y_LPARAM(lp: LPARAM): Integer;
begin
  Result := SmallInt(HIWORD(NativeUInt(lp)));
end;

function GET_WHEEL_DELTA_WPARAM(wp: WPARAM): SmallInt;
begin
  Result := SmallInt(HIWORD(wp));
end;

function GET_KEYSTATE_WPARAM(wp: WPARAM): Word;
begin
  Result := LOWORD(wp);
end;

function MAKEINTRESOURCEW(i: Word): PWideChar;
begin
  Result := PWideChar(NativeUInt(i));
end;

function MAKEINTRESOURCEA(i: Word): PAnsiChar;
begin
  Result := PAnsiChar(NativeUInt(i));
end;

function MAKEINTRESOURCE(i: Word): PWideChar;
begin
  Result := PWideChar(NativeUInt(i));
end;

function MAKEINTATOM(i: Word): PWideChar;
begin
  Result := PWideChar(NativeUInt(i));
end;

function IS_INTRESOURCE(p: Pointer): Boolean;
begin
  Result := (NativeUInt(p) shr 16) = 0;
end;

function RGB(r, g, b: Byte): COLORREF;
begin
  Result := COLORREF(r or (Cardinal(g) shl 8) or (Cardinal(b) shl 16));
end;

function GetRValue(rgb: COLORREF): Byte;
begin
  Result := Byte(rgb);
end;

function GetGValue(rgb: COLORREF): Byte;
begin
  Result := Byte(rgb shr 8);
end;

function GetBValue(rgb: COLORREF): Byte;
begin
  Result := Byte(rgb shr 16);
end;

function MAKELANGID(p, s: Word): Word;
begin
  Result := (s shl 10) or p;
end;

function PRIMARYLANGID(lgid: Word): Word;
begin
  Result := lgid and $3FF;
end;

function SUBLANGID(lgid: Word): Word;
begin
  Result := lgid shr 10;
end;

procedure ZeroMemory(Destination: Pointer; Length: NativeUInt);
begin
  FillChar(Destination^, Length, 0);
end;

procedure FillMemory(Destination: Pointer; Length: NativeUInt; Fill: Byte);
begin
  FillChar(Destination^, Length, Fill);
end;

procedure CopyMemory(Destination: Pointer; Source: Pointer; Length: NativeUInt);
begin
  Move(Source^, Destination^, Length);
end;

procedure MoveMemory(Destination: Pointer; Source: Pointer; Length: NativeUInt);
begin
  Move(Source^, Destination^, Length);
end;

end.
