program LeakFrame;
{$APPTYPE CONSOLE}

{ A routine that keeps something else in the frame register, as optimized code does, allocates: the leak report's
  walk up the frames must not follow it past the stack. }
uses
  System.SysUtils, Winapi.Windows;

procedure GetCurrentThreadStackLimits(out ALow, AHigh: PtrUInt); stdcall; external 'kernel32.dll';

var
  Taken: Pointer;

procedure Take;
begin
  GetMem(Taken, 24);
end;

procedure TakeWithFrame(AFrame: Pointer); assembler; nostackframe;
asm
  push rbp
  sub rsp, 32
  mov rbp, rcx
  call Take
  add rsp, 32
  pop rbp
end;

begin
  var Low, High: PtrUInt;
  GetCurrentThreadStackLimits(Low, High);
  var Info: TMemoryBasicInformation;
  var Tried := 0;
  var Address := High;
  while Address < High + 960 * 1024 do
  begin
    VirtualQuery(Pointer(Address), Info, SizeOf(Info));
    if Info.State <> MEM_COMMIT then
    begin
      TakeWithFrame(Pointer(Address));
      FreeMem(Taken);
      Inc(Tried);
    end;
    Inc(Address, 65536);
  end;
  WriteLn('ok ', Tried);
end.
