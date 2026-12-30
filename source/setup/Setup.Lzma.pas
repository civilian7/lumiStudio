unit Setup.Lzma;

{ LZMA2 from memory into memory: the LZMA SDK's decoder (Igor Pavlov, public domain) as one object linked in
  (third_party\src\lzma), so that Setup needs no DLL. And the filter in front of it for programs, Inno Setup's. }

interface

{ ASource (a raw LZMA2 stream to its end marker, its dictionary byte AProperty) into ATarget, ATargetSize bytes exactly;
  False: damaged }
function LzmaDecode(const ASource; ASourceSize: NativeInt; AProperty: Byte; var ATarget; ATargetSize: NativeInt): Boolean;

{ CALL and JMP: relative addresses made absolute for packing (AEncode), and back }
procedure TransformCallInstructions(var ABuffer; ASize: Cardinal; AEncode: Boolean);

implementation

{$L Setup.Lzma.obj}

type
  PSzAlloc = ^TSzAlloc;
  TSzAlloc = record
    Alloc: function(AAllocator: PSzAlloc; ASize: NativeUInt): Pointer; cdecl;
    Free: procedure(AAllocator: PSzAlloc; AAddress: Pointer); cdecl;
  end;

function LumiLzma2Decode(ADest: Pointer; ADestSize: NativeUInt; ASource: Pointer; ASourceSize: NativeUInt;
  AProperty: Cardinal; AAllocator: PSzAlloc): Integer; cdecl; external name 'LumiLzma2Decode';

{ all the decoder takes of a C runtime }
function CopyMemoryForC(ADest, ASource: Pointer; ASize: NativeUInt): Pointer; cdecl; public name 'memcpy';
begin
  Move(ASource^, ADest^, ASize);
  Result := ADest;
end;

function AllocForC(AAllocator: PSzAlloc; ASize: NativeUInt): Pointer; cdecl;
begin
  GetMem(Result, ASize);
end;

procedure FreeForC(AAllocator: PSzAlloc; AAddress: Pointer); cdecl;
begin
  if AAddress <> nil then
    FreeMem(AAddress);
end;

function LzmaDecode(const ASource; ASourceSize: NativeInt; AProperty: Byte; var ATarget; ATargetSize: NativeInt): Boolean;
begin
  var Allocator: TSzAlloc;
  Allocator.Alloc := @AllocForC;
  Allocator.Free := @FreeForC;
  Result := (AProperty <= 40) and
    (LumiLzma2Decode(@ATarget, ATargetSize, @ASource, ASourceSize, AProperty, @Allocator) = 0);
end;

{
  Inno Setup
  Copyright (C) 1997-2025 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  TransformCallInstructions of Compression.Base.pas (version 3), altered for lumi: the whole of a file at once.
}
procedure TransformCallInstructions(var ABuffer; ASize: Cardinal; AEncode: Boolean);
begin
  if ASize < 5 then
    Exit;
  Dec(ASize, 4);
  var P := PByte(@ABuffer);
  var Index: Cardinal := 0;
  while Index < ASize do
  begin
    { a CALL or JMP with a relative 32-bit address? }
    if (P[Index] = $E8) or (P[Index] = $E9) then
    begin
      Inc(Index);
      { the address's high byte $00 or $FF: else it most likely is none }
      if (P[Index + 3] = $00) or (P[Index + 3] = $FF) then
      begin
        { the lower three bytes relative to the buffer's start instead of to the next instruction }
        var Address: Cardinal := (Index + 4) and $FFFFFF;
        var Relative: Cardinal := P[Index] or (Cardinal(P[Index + 1]) shl 8) or (Cardinal(P[Index + 2]) shl 16);
        if not AEncode then
          Relative := (Relative - Address) and $FFFFFFFF;
        { the high byte $00 for jumps backward and forward alike: it is likely bit 23's sign extension }
        if Relative and $800000 <> 0 then
          P[Index + 3] := not P[Index + 3];
        if AEncode then
          Relative := (Relative + Address) and $FFFFFFFF;
        P[Index] := Byte(Relative);
        P[Index + 1] := Byte(Relative shr 8);
        P[Index + 2] := Byte(Relative shr 16);
      end;
      Inc(Index, 4);
    end
    else
      Inc(Index);
  end;
end;

end.
