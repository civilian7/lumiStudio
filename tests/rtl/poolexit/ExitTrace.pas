{ What a program does to its end, one line each with the time. The first unit of the program: it is finalized last. }
unit ExitTrace;

interface

var
  Began, Done: Integer;
  { the last finalization has begun: work that is still there has been left }
  Leaving: Boolean;

procedure Mark(const AText: string);

implementation

uses
  Winapi.Windows, System.SysUtils;

var
  Start: UInt64;

{ straight to the handle: the text files of the program may be closed }
procedure Mark(const AText: string);
begin
  var Line := UTF8Encode(Format('%d %s'#10, [GetTickCount64 - Start, AText]));
  var Written: DWORD := 0;
  WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), PAnsiChar(Line)^, Length(Line), Written, nil);
end;

initialization
  Start := GetTickCount64;

finalization
  Mark(Format('last finalization, began %d done %d', [Began, Done]));
  Leaving := True;
  Sleep(50);

end.
