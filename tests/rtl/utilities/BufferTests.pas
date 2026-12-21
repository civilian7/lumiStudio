/// <summary>System.Buffer: the byte buffer (SC's tests), the ring buffer and the array pool.</summary>
unit BufferTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.Buffer;
{$ENDREGION}

type
  TBufferTests = class(TTestCase)
  published
    procedure ReadBytes_WithinLength_ReturnsBytes;
    procedure ReadBytes_PastEnd_Raises;
    procedure ReadBytes_HugeCountAfterAdvance_Raises;
    procedure ReadU32_PastEnd_Raises;
    procedure Numbers_RoundTrip_BothByteOrders;
    procedure String_RoundTrip_Utf8;
    procedure Ring_FifoAndFull;
    procedure Ring_Wraps;
    procedure Pool_RentAtLeastAndReuses;
  end;

implementation

procedure TBufferTests.ReadBytes_WithinLength_ReturnsBytes;
begin
  var Buffer := TByteBuffer.Create;
  try
    Buffer.WriteU32($04030201);
    var Bytes := Buffer.ReadBytes(4);
    Chk.AreEqual(4, Integer(Length(Bytes)));
    Chk.AreEqual(1, Integer(Bytes[0]));
    Chk.AreEqual(0, Buffer.Remaining);
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.ReadBytes_PastEnd_Raises;
begin
  var Buffer := TByteBuffer.Create;
  try
    Buffer.WriteU32(1);
    Chk.WillRaise(
      procedure
      begin
        Buffer.ReadBytes(5);
      end, EBufferError);
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.ReadBytes_HugeCountAfterAdvance_Raises;
begin
  { position 20 + MaxInt - 10 overflows 32 bits }
  var Buffer := TByteBuffer.Create;
  try
    for var I := 1 to 8 do
      Buffer.WriteU32(I);
    Buffer.ReadBytes(20);
    Chk.WillRaise(
      procedure
      begin
        Buffer.ReadBytes(MaxInt - 10);
      end, EBufferError);
    Chk.AreEqual(20, Buffer.Position);
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.ReadU32_PastEnd_Raises;
begin
  var Buffer := TByteBuffer.Create;
  try
    Buffer.WriteU16(7);
    Chk.WillRaise(
      procedure
      begin
        Buffer.ReadU32;
      end, EBufferError);
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.Numbers_RoundTrip_BothByteOrders;
begin
  var Buffer := TByteBuffer.Create;
  try
    Buffer.WriteU16($1234, enBig);
    Buffer.WriteI32(-5, enLittle);
    Buffer.WriteI64(Low(Int64), enBig);
    Buffer.WriteDouble(3.25, enBig);
    Buffer.WriteSingle(-1.5);
    var Bytes := Buffer.ToBytes;
    Chk.AreEqual($12, Integer(Bytes[0]), 'big endian: high byte first');
    Chk.AreEqual($34, Integer(Bytes[1]));
    Chk.AreEqual($1234, Integer(Buffer.ReadU16(enBig)));
    Chk.AreEqual(-5, Buffer.ReadI32);
    Chk.AreEqual(Low(Int64), Buffer.ReadI64(enBig));
    Chk.AreEqual(3.25, Buffer.ReadDouble(enBig), 0);
    Chk.AreEqual(-1.5, Buffer.ReadSingle, 0);
    Chk.AreEqual(0, Buffer.Remaining);
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.String_RoundTrip_Utf8;
begin
  var Buffer := TByteBuffer.Create;
  try
    Buffer.WriteString('가a');
    Chk.AreEqual(4, Buffer.Length, 'UTF-8 by default: 3 + 1 bytes');
    Chk.AreEqual('가a', TEncoding.UTF8.GetString(Buffer.ToBytes));
  finally
    Buffer.Free;
  end;
end;

procedure TBufferTests.Ring_FifoAndFull;
begin
  var Ring := TRingBuffer<Integer>.Create(2);
  try
    Chk.IsTrue(Ring.IsEmpty);
    Ring.Push(1);
    Ring.Push(2);
    Chk.IsTrue(Ring.IsFull);
    Chk.IsFalse(Ring.TryPush(3), 'full: TryPush refuses');
    Chk.AreEqual(1, Ring.Peek);
    Chk.AreEqual(1, Ring.Pop);
    Chk.AreEqual(2, Ring.Pop);
    var Item: Integer;
    Chk.IsFalse(Ring.TryPop(Item), 'empty: TryPop refuses');
  finally
    Ring.Free;
  end;
end;

procedure TBufferTests.Ring_Wraps;
begin
  var Ring := TRingBuffer<Integer>.Create(3);
  try
    for var I := 1 to 3 do
      Ring.Push(I);
    Ring.Pop;
    Ring.Push(4);
    var Items := Ring.ToArray;
    Chk.AreEqual(3, Integer(Length(Items)));
    Chk.AreEqual(2, Items[0], 'oldest first across the wrap');
    Chk.AreEqual(4, Items[2]);
  finally
    Ring.Free;
  end;
end;

procedure TBufferTests.Pool_RentAtLeastAndReuses;
begin
  var Pool := TByteArrayPool.Create;
  try
    var Bytes := Pool.Rent(100);
    Chk.IsTrue(Length(Bytes) >= 100, 'at least the size asked for');
    Bytes[0] := 7;
    var First := Pointer(Bytes);
    Pool.Return(Bytes, True);
    Bytes := nil;
    var Again := Pool.Rent(100);
    Chk.IsTrue(Pointer(Again) = First, 'the returned array is rented again');
    Chk.AreEqual(0, Integer(Again[0]), 'cleared on return when asked');
  finally
    Pool.Free;
  end;
end;

initialization
  RegisterTest(TBufferTests);

end.
