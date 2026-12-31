unit Testing.Memory;

{ How many blocks of memory are allocated, for the leak check of a test (Testing.Cases). The heap's own numbers do not
  tell: it asks the system for memory in large pieces. The memory manager is wrapped once, before the first test, and
  counts while a test is measured. }

interface

{ the memory manager is counted from now on }
procedure CountMemory;
{ the blocks allocated less those freed, since the last call began to count }
procedure BeginBlocks;
function EndBlocks: Integer;
{ what the runner itself keeps meanwhile is not the test's }
procedure PauseBlocks;
procedure ResumeBlocks;

implementation

{$IFDEF MSWINDOWS}
{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}
{$ENDIF}

var
  Inner, Counting: TMemoryManager;
  IsWrapped, IsCounting, IsPaused: Boolean;
  Blocks: Integer;

procedure Change(ABy: Integer); inline;
begin
  if IsCounting then
    InterlockedExchangeAdd(Blocks, ABy);
end;

function CountedGetMem(ASize: PtrUInt): Pointer;
begin
  Result := Inner.Getmem(ASize);
  if Result <> nil then
    Change(1);
end;

function CountedAllocMem(ASize: PtrUInt): Pointer;
begin
  Result := Inner.AllocMem(ASize);
  if Result <> nil then
    Change(1);
end;

function CountedFreeMem(ABlock: Pointer): PtrUInt;
begin
  if ABlock <> nil then
    Change(-1);
  Result := Inner.Freemem(ABlock);
end;

function CountedFreeMemSize(ABlock: Pointer; ASize: PtrUInt): PtrUInt;
begin
  if ABlock <> nil then
    Change(-1);
  Result := Inner.FreememSize(ABlock, ASize);
end;

function CountedReAllocMem(var ABlock: Pointer; ASize: PtrUInt): Pointer;
begin
  var Had := ABlock <> nil;
  Result := Inner.ReAllocMem(ABlock, ASize);
  if Had and (Result = nil) then
    Change(-1)
  else if not Had and (Result <> nil) then
    Change(1);
end;

procedure CountMemory;
begin
  if IsWrapped then
    Exit;
  IsWrapped := True;
  GetMemoryManager(Inner);
  Counting := Inner;
  Counting.Getmem := @CountedGetMem;
  Counting.Freemem := @CountedFreeMem;
  Counting.FreememSize := @CountedFreeMemSize;
  Counting.AllocMem := @CountedAllocMem;
  Counting.ReAllocMem := @CountedReAllocMem;
  SetMemoryManager(Counting);
end;

{ Windows' UI Automation holds the providers of controls that are gone for a while, when some program on the PC
  listens (a screen reader, a file manager): disconnected, they are freed now and are not counted as the test's leak.
  Before the count too, so that what an earlier test left there is not taken off this one's }
procedure ReleaseAutomation;
{$IFDEF MSWINDOWS}
type
  TDisconnectAll = function: HRESULT; stdcall;
begin
  var Module := GetModuleHandleW('uiautomationcore.dll');
  if Module = 0 then
    Exit;
  var Disconnect := TDisconnectAll(GetProcAddress(Module, 'UiaDisconnectAllProviders'));
  if Assigned(Disconnect) then
    Disconnect();
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure BeginBlocks;
begin
  ReleaseAutomation;
  Blocks := 0;
  IsCounting := True;
end;

function EndBlocks: Integer;
begin
  ReleaseAutomation;
  IsCounting := False;
  Result := Blocks;
end;

procedure PauseBlocks;
begin
  IsPaused := IsCounting;
  IsCounting := False;
end;

procedure ResumeBlocks;
begin
  IsCounting := IsPaused;
end;

initialization

finalization
  if IsWrapped then
    SetMemoryManager(Inner);
end.
