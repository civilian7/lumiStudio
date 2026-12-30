{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Endian conversion: byte-swap + host↔BE/LE + buffer read/write helpers           }
{                                                                              }
{******************************************************************************}
unit Net.Endian;

{
  Endian utilities with no dependencies. Gathers the hand-written code scattered across protocols (MQTT/DNS/Packet)
  into one place.
  - Swap16/32/64: plain byte reversal.
  - HostToBE/BEToHost: host↔network (big-endian). A swap on the current target (x64=LE).
  - HostToLE/LEToHost: host↔little-endian. Identity on x64, but states the intent (porting/readability, future
    cross-platform).
  - Buffer Write*/Read*: append to the end of a TBytes / read while advancing the offset (out of range gives 0 and
    the offset is adjusted).

  Warning: the current build target is Win64 (little-endian), so the HostToLE family does no conversion. If extended
  to big-endian CPUs, add the host-endianness branches (compiler IFDEF) to the 'host <-> BE/LE' regions.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

// ── byte swap ──────────────────────────────────────────────────────────────
/// <summary>Reverses the byte order of a 16-bit value</summary>
function Swap16(const AValue: UInt16): UInt16; inline;
/// <summary>Reverses the byte order of a 32-bit value</summary>
function Swap32(const AValue: UInt32): UInt32; inline;
/// <summary>Reverses the byte order of a 64-bit value</summary>
function Swap64(const AValue: UInt64): UInt64; inline;

// ── host ↔ big-endian(network) ──────────────────────────────────────────────
/// <summary>Converts host → big-endian (network order), 16-bit. Reverses bytes on a little-endian host</summary>
function HostToBE16(const AValue: UInt16): UInt16; inline;
/// <summary>Converts host → big-endian (network order), 32-bit. Reverses bytes on a little-endian host</summary>
function HostToBE32(const AValue: UInt32): UInt32; inline;
/// <summary>Converts host → big-endian (network order), 64-bit. Reverses bytes on a little-endian host</summary>
function HostToBE64(const AValue: UInt64): UInt64; inline;
/// <summary>Converts big-endian (network order) → host, 16-bit. Reverses bytes on a little-endian host</summary>
function BEToHost16(const AValue: UInt16): UInt16; inline;
/// <summary>Converts big-endian (network order) → host, 32-bit. Reverses bytes on a little-endian host</summary>
function BEToHost32(const AValue: UInt32): UInt32; inline;
/// <summary>Converts big-endian (network order) → host, 64-bit. Reverses bytes on a little-endian host</summary>
function BEToHost64(const AValue: UInt64): UInt64; inline;

// ── host ↔ little-endian ────────────────────────────────────────────────────
/// <summary>Converts host → little-endian, 16-bit. The value unchanged on a little-endian host</summary>
function HostToLE16(const AValue: UInt16): UInt16; inline;
/// <summary>Converts host → little-endian, 32-bit. The value unchanged on a little-endian host</summary>
function HostToLE32(const AValue: UInt32): UInt32; inline;
/// <summary>Converts host → little-endian, 64-bit. The value unchanged on a little-endian host</summary>
function HostToLE64(const AValue: UInt64): UInt64; inline;
/// <summary>Converts little-endian → host, 16-bit. The value unchanged on a little-endian host</summary>
function LEToHost16(const AValue: UInt16): UInt16; inline;
/// <summary>Converts little-endian → host, 32-bit. The value unchanged on a little-endian host</summary>
function LEToHost32(const AValue: UInt32): UInt32; inline;
/// <summary>Converts little-endian → host, 64-bit. The value unchanged on a little-endian host</summary>
function LEToHost64(const AValue: UInt64): UInt64; inline;

// ── buffer write (appends to the end of a TBytes) ─────────────────────────────────────────────
/// <summary>Appends 1 byte to the end of the buffer</summary>
procedure WriteU8(var ABuf: TBytes; const AValue: Byte);
/// <summary>Appends a byte array to the end of the buffer. Does nothing for an empty array</summary>
procedure WriteBytes(var ABuf: TBytes; const AData: TBytes);
/// <summary>Appends a 16-bit value to the end of the buffer as big-endian</summary>
procedure WriteU16BE(var ABuf: TBytes; const AValue: UInt16);
/// <summary>Appends a 32-bit value to the end of the buffer as big-endian</summary>
procedure WriteU32BE(var ABuf: TBytes; const AValue: UInt32);
/// <summary>Appends a 64-bit value to the end of the buffer as big-endian</summary>
procedure WriteU64BE(var ABuf: TBytes; const AValue: UInt64);
/// <summary>Appends a 16-bit value to the end of the buffer as little-endian</summary>
procedure WriteU16LE(var ABuf: TBytes; const AValue: UInt16);
/// <summary>Appends a 32-bit value to the end of the buffer as little-endian</summary>
procedure WriteU32LE(var ABuf: TBytes; const AValue: UInt32);
/// <summary>Appends a 64-bit value to the end of the buffer as little-endian</summary>
procedure WriteU64LE(var ABuf: TBytes; const AValue: UInt64);

// ── buffer read (advances AOffset; returns 0 out of range) ──────────────────────────────
/// <summary>Reads 1 byte at AOffset of the buffer and advances AOffset by 1. Warning: out of range it returns 0 but AOffset still advances, so failure cannot be detected from the offset alone</summary>
function ReadU8(const ABuf: TBytes; var AOffset: Integer): Byte;
/// <summary>Reads a big-endian 16-bit value at AOffset of the buffer and advances AOffset by 2. Out-of-range bytes read as 0</summary>
function ReadU16BE(const ABuf: TBytes; var AOffset: Integer): UInt16;
/// <summary>Reads a big-endian 32-bit value at AOffset of the buffer and advances AOffset by 4. Out-of-range bytes read as 0</summary>
function ReadU32BE(const ABuf: TBytes; var AOffset: Integer): UInt32;
/// <summary>Reads a big-endian 64-bit value at AOffset of the buffer and advances AOffset by 8. Out-of-range bytes read as 0</summary>
function ReadU64BE(const ABuf: TBytes; var AOffset: Integer): UInt64;
/// <summary>Reads a little-endian 16-bit value at AOffset of the buffer and advances AOffset by 2. Out-of-range bytes read as 0</summary>
function ReadU16LE(const ABuf: TBytes; var AOffset: Integer): UInt16;
/// <summary>Reads a little-endian 32-bit value at AOffset of the buffer and advances AOffset by 4. Out-of-range bytes read as 0</summary>
function ReadU32LE(const ABuf: TBytes; var AOffset: Integer): UInt32;
/// <summary>Reads a little-endian 64-bit value at AOffset of the buffer and advances AOffset by 8. Out-of-range bytes read as 0</summary>
function ReadU64LE(const ABuf: TBytes; var AOffset: Integer): UInt64;

implementation

{$REGION 'byte swap'}
function Swap16(const AValue: UInt16): UInt16;
begin
  Result := UInt16((AValue shr 8) or (AValue shl 8));
end;

function Swap32(const AValue: UInt32): UInt32;
begin
  Result := (AValue shr 24)
    or ((AValue shr 8) and $0000FF00)
    or ((AValue shl 8) and $00FF0000)
    or (AValue shl 24);
end;

function Swap64(const AValue: UInt64): UInt64;
begin
  Result := (UInt64(Swap32(UInt32(AValue))) shl 32) or Swap32(UInt32(AValue shr 32));
end;
{$ENDREGION}

{$REGION 'host <-> BE/LE (host = little-endian, Win64)'}
function HostToBE16(const AValue: UInt16): UInt16; begin Result := Swap16(AValue); end;
function HostToBE32(const AValue: UInt32): UInt32; begin Result := Swap32(AValue); end;
function HostToBE64(const AValue: UInt64): UInt64; begin Result := Swap64(AValue); end;
function BEToHost16(const AValue: UInt16): UInt16; begin Result := Swap16(AValue); end;
function BEToHost32(const AValue: UInt32): UInt32; begin Result := Swap32(AValue); end;
function BEToHost64(const AValue: UInt64): UInt64; begin Result := Swap64(AValue); end;

function HostToLE16(const AValue: UInt16): UInt16; begin Result := AValue; end;
function HostToLE32(const AValue: UInt32): UInt32; begin Result := AValue; end;
function HostToLE64(const AValue: UInt64): UInt64; begin Result := AValue; end;
function LEToHost16(const AValue: UInt16): UInt16; begin Result := AValue; end;
function LEToHost32(const AValue: UInt32): UInt32; begin Result := AValue; end;
function LEToHost64(const AValue: UInt64): UInt64; begin Result := AValue; end;
{$ENDREGION}

{$REGION 'buffer write'}
procedure WriteU8(var ABuf: TBytes; const AValue: Byte);
begin
  SetLength(ABuf, Length(ABuf) + 1);
  ABuf[High(ABuf)] := AValue;
end;

procedure WriteBytes(var ABuf: TBytes; const AData: TBytes);
var
  LOld: Integer;
begin
  if (Length(AData) = 0) then Exit;
  LOld := Length(ABuf);
  SetLength(ABuf, LOld + Length(AData));
  Move(AData[0], ABuf[LOld], Length(AData));
end;

procedure WriteU16BE(var ABuf: TBytes; const AValue: UInt16);
begin
  WriteU8(ABuf, Byte(AValue shr 8));
  WriteU8(ABuf, Byte(AValue));
end;

procedure WriteU32BE(var ABuf: TBytes; const AValue: UInt32);
begin
  WriteU8(ABuf, Byte(AValue shr 24));
  WriteU8(ABuf, Byte(AValue shr 16));
  WriteU8(ABuf, Byte(AValue shr 8));
  WriteU8(ABuf, Byte(AValue));
end;

procedure WriteU64BE(var ABuf: TBytes; const AValue: UInt64);
begin
  WriteU32BE(ABuf, UInt32(AValue shr 32));
  WriteU32BE(ABuf, UInt32(AValue));
end;

procedure WriteU16LE(var ABuf: TBytes; const AValue: UInt16);
begin
  WriteU8(ABuf, Byte(AValue));
  WriteU8(ABuf, Byte(AValue shr 8));
end;

procedure WriteU32LE(var ABuf: TBytes; const AValue: UInt32);
begin
  WriteU8(ABuf, Byte(AValue));
  WriteU8(ABuf, Byte(AValue shr 8));
  WriteU8(ABuf, Byte(AValue shr 16));
  WriteU8(ABuf, Byte(AValue shr 24));
end;

procedure WriteU64LE(var ABuf: TBytes; const AValue: UInt64);
begin
  WriteU32LE(ABuf, UInt32(AValue));
  WriteU32LE(ABuf, UInt32(AValue shr 32));
end;
{$ENDREGION}

{$REGION 'buffer read'}
function ReadU8(const ABuf: TBytes; var AOffset: Integer): Byte;
begin
  if (AOffset >= 0) and (AOffset < Length(ABuf)) then Result := ABuf[AOffset] else Result := 0;
  Inc(AOffset);
end;

function ReadU16BE(const ABuf: TBytes; var AOffset: Integer): UInt16;
begin
  Result := UInt16(ReadU8(ABuf, AOffset)) shl 8;
  Result := Result or ReadU8(ABuf, AOffset);
end;

function ReadU32BE(const ABuf: TBytes; var AOffset: Integer): UInt32;
begin
  Result := UInt32(ReadU8(ABuf, AOffset)) shl 24;
  Result := Result or (UInt32(ReadU8(ABuf, AOffset)) shl 16);
  Result := Result or (UInt32(ReadU8(ABuf, AOffset)) shl 8);
  Result := Result or ReadU8(ABuf, AOffset);
end;

function ReadU64BE(const ABuf: TBytes; var AOffset: Integer): UInt64;
begin
  Result := UInt64(ReadU32BE(ABuf, AOffset)) shl 32;
  Result := Result or ReadU32BE(ABuf, AOffset);
end;

function ReadU16LE(const ABuf: TBytes; var AOffset: Integer): UInt16;
begin
  Result := ReadU8(ABuf, AOffset);
  Result := Result or (UInt16(ReadU8(ABuf, AOffset)) shl 8);
end;

function ReadU32LE(const ABuf: TBytes; var AOffset: Integer): UInt32;
begin
  Result := ReadU8(ABuf, AOffset);
  Result := Result or (UInt32(ReadU8(ABuf, AOffset)) shl 8);
  Result := Result or (UInt32(ReadU8(ABuf, AOffset)) shl 16);
  Result := Result or (UInt32(ReadU8(ABuf, AOffset)) shl 24);
end;

function ReadU64LE(const ABuf: TBytes; var AOffset: Integer): UInt64;
begin
  Result := ReadU32LE(ABuf, AOffset);
  Result := Result or (UInt64(ReadU32LE(ABuf, AOffset)) shl 32);
end;
{$ENDREGION}

end.
