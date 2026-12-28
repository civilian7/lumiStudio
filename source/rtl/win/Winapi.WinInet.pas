unit Winapi.WinInet;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.WinInet: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. The Internet functions of wininet.dll: InternetOpen, InternetConnect,
  HttpOpenRequest, InternetReadFile (HINTERNET handles). New code uses Net.Http.Client. }

interface

uses
  Winapi.Windows,
  export Win32.Networking.WinInet,
  export Win32.Delphi;

type
  { wininet.h's handle and port types (the metadata has a plain pointer and a WORD where the SDK names them) }
  HINTERNET = Pointer;
  PHINTERNET = ^HINTERNET;
  INTERNET_PORT = Word;
  PINTERNET_PORT = ^INTERNET_PORT;

implementation

end.
