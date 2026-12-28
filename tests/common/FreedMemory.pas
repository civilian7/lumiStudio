unit FreedMemory;

{ Shows what goes on with memory that was freed: between FillFreed and EndFillFreed a freed block is filled and not used
  again, so an object that is gone has no method table to call by and no pointer to follow. Reading it is an access
  violation then, every time, and not once in many runs. }

interface

procedure FillFreed;
procedure EndFillFreed;

implementation

type
  PBlock = ^TBlock;
  { in the freed block itself, after its first word: that is where an object has its class }
  TBlock = record
    Filled: PtrUInt;
    Next: PBlock;
  end;

const
  { no address of a program: reading there fails }
  Fill = $F0;

var
  Inner, Filling: TMemoryManager;
  Kept: PBlock;
  Lock: TRTLCriticalSection;
  IsOn: Boolean;

function KeepBlock(ABlock: Pointer): PtrUInt;
begin
  if ABlock = nil then
    Exit(0);
  Result := Inner.MemSize(ABlock);
  if Result < SizeOf(TBlock) then
    Exit(Inner.FreeMem(ABlock));
  FillChar(ABlock^, Result, Fill);
  EnterCriticalSection(Lock);
  PBlock(ABlock)^.Next := Kept;
  Kept := ABlock;
  LeaveCriticalSection(Lock);
end;

function KeepBlockOfSize(ABlock: Pointer; ASize: PtrUInt): PtrUInt;
begin
  Result := KeepBlock(ABlock);
end;

procedure FillFreed;
begin
  if IsOn then
    Exit;
  IsOn := True;
  GetMemoryManager(Inner);
  Filling := Inner;
  Filling.FreeMem := @KeepBlock;
  Filling.FreeMemSize := @KeepBlockOfSize;
  SetMemoryManager(Filling);
end;

procedure EndFillFreed;
begin
  if not IsOn then
    Exit;
  IsOn := False;
  SetMemoryManager(Inner);
  while Kept <> nil do
  begin
    var Block := Kept;
    Kept := Block^.Next;
    Inner.FreeMem(Block);
  end;
end;

initialization
  InitCriticalSection(Lock);

finalization
  EndFillFreed;
  DoneCriticalSection(Lock);
end.
