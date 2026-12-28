unit Winapi.MMSystem;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.MMSystem: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. Multimedia: waveOut, timeBeginPeriod, PlaySound. }

interface

uses
  Winapi.Windows,
  export Win32.Media,
  export Win32.Media.Audio,
  export Win32.Delphi;

type
  { four characters in a DWORD (MMIOINFO.fccIOProc, mmioDescend) }
  FOURCC = DWORD;

implementation

end.
