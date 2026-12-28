unit CrashTrace;

{ Writes where an access violation happens: thread, address, module, stack. Everything is done with calls of the
  system alone, because the run-time library may already be half gone. Names of functions: addresses.py. }

interface

/// <summary>ENDING_TRACE 에 폴더가 있으면 켠다. 파일 이름은 프로세스 번호다.</summary>
procedure StartCrashTrace;

implementation

{$IFNDEF MSWINDOWS}
{ nothing is written on Linux: a fault shows in the exit code and in what the program prints }
procedure StartCrashTrace;
begin
end;
{$ELSE}
{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows;
{$ENDREGION}

type
  PExceptionInfo = ^TExceptionInfo;
  TExceptionInfo = record
    Exception: ^TExceptionStart;
    Context: PByte;
  end;
  TExceptionStart = record
    Code: Cardinal;
    Flags: Cardinal;
    Following: Pointer;
    Address: Pointer;
    ParameterCount: Cardinal;
    Parameters: array[0..14] of NativeUInt;
  end;

const
  ContextSize = $4D0;
  RspAt = $98;
  RipAt = $F8;

function AddVectoredExceptionHandler(AFirst: Cardinal; AHandler: Pointer): Pointer; stdcall; external 'kernel32.dll';
function RtlLookupFunctionEntry(APc: NativeUInt; out ABase: NativeUInt; AHistory: Pointer): Pointer; stdcall;
  external 'kernel32.dll';
function RtlVirtualUnwind(AKind: Cardinal; ABase, APc: NativeUInt; AEntry, AContext: Pointer; out AData: Pointer;
  out AFrame: NativeUInt; APointers: Pointer): Pointer; stdcall; external 'kernel32.dll';
function ModuleOf(AFlags: Cardinal; AAddress: Pointer; out AModule: NativeUInt): LongBool; stdcall;
  external 'kernel32.dll' name 'GetModuleHandleExW';
function ModuleName(AModule: NativeUInt; AName: PWideChar; ASize: Cardinal): Cardinal; stdcall;
  external 'kernel32.dll' name 'GetModuleFileNameW';
function OpenForWriting(AName: PWideChar; AAccess, AShare: Cardinal; ASecurity: Pointer; AHow, AFlags: Cardinal;
  ATemplate: NativeUInt): NativeUInt; stdcall; external 'kernel32.dll' name 'CreateFileW';
function WriteBytes(AFile: NativeUInt; AData: Pointer; ACount: Cardinal; out ADone: Cardinal; AOverlapped: Pointer): LongBool;
  stdcall; external 'kernel32.dll' name 'WriteFile';

var
  FileName: array[0..519] of WideChar;
  MainThread: Cardinal;
  Taken: Integer;
  Text: array[0..32767] of AnsiChar;
  TextLength: Integer;
  { aligned to 16 in the handler }
  Frames: array[0..ContextSize + 15] of Byte;

procedure Put(const AText: PAnsiChar);
begin
  var Place := AText;
  while (Place^ <> #0) and (TextLength < High(Text)) do
  begin
    Text[TextLength] := Place^;
    Inc(TextLength);
    Inc(Place);
  end;
end;

procedure PutHex(AValue: NativeUInt);
const
  Digits: PAnsiChar = '0123456789ABCDEF';
var
  Buffer: array[0..16] of AnsiChar;
begin
  Buffer[16] := #0;
  var Place := 16;
  repeat
    Dec(Place);
    Buffer[Place] := Digits[AValue and 15];
    AValue := AValue shr 4;
  until AValue = 0;
  Put(@Buffer[Place]);
end;

procedure PutAddress(AAddress: NativeUInt);
var
  Module: NativeUInt;
  Name: array[0..259] of WideChar;
begin
  Put('  ');
  PutHex(AAddress);
  { from the address, without counting a reference }
  if ModuleOf(6, Pointer(AAddress), Module) then
  begin
    var Count := Integer(ModuleName(Module, @Name[0], 260));
    var Start := Count;
    while (Start > 0) and (Name[Start - 1] <> '\') do
      Dec(Start);
    Put(' ');
    for var I := Start to Count - 1 do
      if TextLength < High(Text) then
      begin
        Text[TextLength] := AnsiChar(Ord(Name[I]) and 127);
        Inc(TextLength);
      end;
    Put(' +');
    PutHex(AAddress - Module);
  end
  else
    Put(' (no module)');
  Put(#13#10);
end;

function Caught(AInfo: PExceptionInfo): Integer; stdcall;
var
  Base, Frame: NativeUInt;
  Data: Pointer;
  Output: NativeUInt;

  { after every line: the program may be gone at any moment }
  procedure Flush;
  var
    Done: Cardinal;
  begin
    WriteBytes(Output, @Text[0], Cardinal(TextLength), Done, nil);
    TextLength := 0;
  end;

begin
  Result := 0;
  if AInfo.Exception.Code <> $C0000005 then
    Exit;
  if InterlockedExchange(Taken, 1) = 1 then
    Exit;

  Output := OpenForWriting(@FileName[0], $40000000, 1, nil, 2, $80, 0);
  Put('thread ');
  PutHex(GetCurrentThreadId);
  if GetCurrentThreadId = MainThread then
    Put(' (main)');
  Put(' touched ');
  PutHex(AInfo.Exception.Parameters[1]);
  Put(' way ');
  PutHex(AInfo.Exception.Parameters[0]);
  Put(#13#10);
  PutAddress(NativeUInt(AInfo.Exception.Address));
  Flush;

  var Context := PByte((NativeUInt(@Frames[0]) + 15) and not NativeUInt(15));
  for var I := 0 to ContextSize - 1 do
    Context[I] := AInfo.Context[I];
  for var I := 1 to 60 do
  begin
    var Pc := PNativeUInt(Context + RipAt)^;
    if Pc = 0 then
      Break;
    { the first is written already }
    if I > 1 then
    begin
      PutAddress(Pc);
      Flush;
    end;
    var Entry := RtlLookupFunctionEntry(Pc, Base, nil);
    if Entry = nil then
    begin
      { a leaf: the return address is on top of the stack }
      var Stack := PNativeUInt(PNativeUInt(Context + RspAt)^);
      PNativeUInt(Context + RipAt)^ := Stack^;
      Inc(PNativeUInt(Context + RspAt)^, 8);
    end
    else
      RtlVirtualUnwind(0, Base, Pc, Entry, Context, Data, Frame, nil);
  end;

  CloseHandle(Output);
end;

procedure StartCrashTrace;
begin
  var Folder := GetEnvironmentVariable('ENDING_TRACE');
  if Folder = '' then
    Exit;
  StrPLCopy(@FileName[0], Folder + '\' + IntToStr(GetCurrentProcessId) + '.txt', High(FileName));
  MainThread := GetCurrentThreadId;
  AddVectoredExceptionHandler(1, @Caught);
end;
{$ENDIF}

end.
