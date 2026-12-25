unit Winapi.Winsock2;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.Winsock2: the generated Win32.* units passed on (tools\win32gen); Delphi's names and
  parameter forms come from Win32.Delphi. Windows Sockets 2. }

interface

uses
  Winapi.Windows,
  export Win32.Networking.WinSock,
  export Win32.Delphi;

type
  { Delphi's name (the metadata's SOCKET is SOCKET_: the function socket has the name); in6_addr is the
    metadata's IN6_ADDR already (Pascal ignores case) }
  TSocket = SOCKET_;
  { winsock2.h's integer names, as Delphi's unit has them (a C long is 32 bits on Windows) }
  u_char = Byte;
  u_short = Word;
  u_int = Cardinal;
  u_long = Cardinal;

{ FD_SET's macro (Delphi's _FD_SET) }
procedure _FD_SET(Socket: TSocket; var FDSet: TFDSet); inline;

implementation

procedure _FD_SET(Socket: TSocket; var FDSet: TFDSet);
begin
  if FDSet.fd_count < Length(FDSet.fd_array) then
  begin
    FDSet.fd_array[FDSet.fd_count] := Socket;
    Inc(FDSet.fd_count);
  end;
end;

end.
