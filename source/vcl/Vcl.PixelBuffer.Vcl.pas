/// <summary>
///   Bridge between <c>TPixelBuffer</c> and VCL <c>TBitmap</c>.
/// </summary>
/// <remarks>
///   <para>Warning: <c>why it is split off.</c> <c>TPixelBuffer</c> must be in <c>FBCore</c> (requires only
///   <c>rtl</c>) so that console, services and servers use it too. If code that knows VCL went into it, that
///   qualification would be lost. This bridge is put <c>where VCL is already pulled in</c>.</para>
///
///   <para>Warning: <c>it is a price paid once at the boundary.</c> At 1920×1080 each direction takes
///   <c>2.4~2.5 ms</c>. Put it in once at decode or creation and use only the buffer afterwards: going back and forth
///   every frame loses the reason it was made.</para>
/// </remarks>
unit Vcl.PixelBuffer.Vcl;

interface

{$REGION 'uses'}
uses
  Vcl.Graphics,
  Vcl.PixelBuffer;
{$ENDREGION}

/// <summary>Takes the pixels of a VCL bitmap into the buffer.</summary>
/// <param name="ABuffer">Buffer to receive. Its size is adjusted.</param>
/// <param name="ABitmap">Source. If not <c>pf32bit</c>, taken <c>through a 32-bit copy</c>.</param>
/// <returns><c>True</c> if taken.</returns>
/// <remarks>
///   Warning: <c>bottom-up is handled by <c>TPixelBuffer.CopyFrom</c></c>: it is not dealt with again here.
///   With that knowledge in two places, one will someday be wrong.
/// </remarks>
function PixelBufferFromBitmap(ABuffer: TPixelBuffer; ABitmap: TBitmap): Boolean;

/// <summary>Writes the buffer's pixels to a VCL bitmap.</summary>
/// <param name="ABuffer">Source buffer.</param>
/// <param name="ABitmap">Bitmap to receive. Set to <c>pf32bit</c> and its size changes.</param>
/// <returns><c>True</c> if written.</returns>
/// <remarks>
///   Warning: <c>alpha is not touched.</c> How VCL views that fourth byte is the receiver's business:
///   filling it with 255 or multiplying here would <c>silently break "pictures with alpha"</c>.
/// </remarks>
function PixelBufferToBitmap(ABuffer: TPixelBuffer; ABitmap: TBitmap): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

function VclStride(ABitmap: TBitmap): Integer;
begin
  { 주의: VCL 의 pf32bit DIB 는 bottom-up 이라 이 값이 <b>음수</b>다. 줄이 하나뿐이면 부호가
    뜻이 없으므로 양수로 둔다(ScanLine[1] 이 없기도 하다). }
  if ABitmap.Height > 1 then
  begin
    Result := NativeInt(ABitmap.ScanLine[1]) - NativeInt(ABitmap.ScanLine[0]);
  end
  else
  begin
    Result := ABitmap.Width * 4;
  end;
end;

function PixelBufferFromBitmap(ABuffer: TPixelBuffer; ABitmap: TBitmap): Boolean;
var
  LSrc: TBitmap;
  LOwned: Boolean;
begin
  Result := False;

  if not Assigned(ABuffer) or not Assigned(ABitmap)
    or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  { 화소당 4바이트가 아니면 원본을 건드리지 않고 사본을 거친다. }
  LOwned := ABitmap.PixelFormat <> pf32bit;
  if LOwned then
  begin
    LSrc := TBitmap.Create;
  end
  else
  begin
    LSrc := ABitmap;
  end;

  try
    if LOwned then
    begin
      LSrc.PixelFormat := pf32bit;
      LSrc.Canvas.Brush.Style := bsClear;   { 새 비트맵의 흰 바탕이 아니라 0(투명)에서 시작한다 }
      LSrc.SetSize(ABitmap.Width, ABitmap.Height);
      LSrc.Canvas.Draw(0, 0, ABitmap);
    end;

    ABuffer.CopyFrom(PByte(LSrc.ScanLine[0]), VclStride(LSrc), LSrc.Width, LSrc.Height);
    Result := True;
  finally
    if LOwned then
    begin
      LSrc.Free;
    end;
  end;
end;

function PixelBufferToBitmap(ABuffer: TPixelBuffer; ABitmap: TBitmap): Boolean;
begin
  Result := False;

  if not Assigned(ABuffer) or not Assigned(ABitmap) or ABuffer.IsEmpty then
  begin
    Exit;
  end;

  ABitmap.PixelFormat := pf32bit;
  ABitmap.SetSize(ABuffer.Width, ABuffer.Height);

  { 버퍼는 top-down, VCL 은 bottom-up — 줄마다 제자리를 찾아 옮긴다. }
  for var Y := 0 to ABuffer.Height - 1 do
  begin
    Move(ABuffer.ScanLine(Y)^, ABitmap.ScanLine[Y]^, ABuffer.Width * 4);
  end;

  Result := True;
end;

end.
