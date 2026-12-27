/// <summary>
///   <c>TPixelBuffer</c> ↔ VCL <c>TBitmap</c> 다리.
/// </summary>
/// <remarks>
///   <para>주의: <b>왜 갈라 두나.</b> <c>TPixelBuffer</c> 는 <c>FBCore</c>(requires <c>rtl</c> 뿐)에
///   있어야 콘솔·서비스·서버도 쓴다. VCL 을 아는 코드가 그 안에 들어가면 그 자격이 사라진다.
///   이 다리는 <b>VCL 을 이미 무는 곳</b>에 둔다.</para>
///
///   <para>주의: <b>경계에서 한 번만 치르는 값이다.</b> 1920×1080 에서 각 방향 <b>2.4~2.5 ms</b>
///   든다. 디코드·생성 때 한 번 담아 두고, 그 뒤로는 버퍼만 쓴다 —
///   매 프레임 오가면 만든 이유가 사라진다.</para>
/// </remarks>
unit Vcl.PixelBuffer.Vcl;

interface

{$REGION 'uses'}
uses
  Vcl.Graphics,
  Vcl.PixelBuffer;
{$ENDREGION}

/// <summary>VCL 비트맵의 화소를 버퍼로 가져옵니다.</summary>
/// <param name="ABuffer">받을 버퍼. 크기가 맞춰진다.</param>
/// <param name="ABitmap">원본. <c>pf32bit</c> 가 아니면 <b>32비트 사본을 거쳐</b> 가져온다.</param>
/// <returns>가져왔으면 <c>True</c>.</returns>
/// <remarks>
///   주의: <b>bottom-up 은 <c>TPixelBuffer.CopyFrom</c> 이 처리한다</b> — 여기서 다시 다루지 않는다.
///   그 지식이 두 곳에 있으면 언젠가 한 곳이 틀린다.
/// </remarks>
function PixelBufferFromBitmap(ABuffer: TPixelBuffer; ABitmap: TBitmap): Boolean;

/// <summary>버퍼의 화소를 VCL 비트맵에 씁니다.</summary>
/// <param name="ABuffer">원본 버퍼.</param>
/// <param name="ABitmap">받을 비트맵. <c>pf32bit</c> 로 맞춰지고 크기가 바뀐다.</param>
/// <returns>썼으면 <c>True</c>.</returns>
/// <remarks>
///   주의: <b>알파는 손대지 않는다.</b> VCL 이 그 넷째 바이트를 어떻게 볼지는 받는 쪽 사정이다 —
///   여기서 255 로 채우거나 곱하면 <b>「알파가 있는 그림」을 조용히 망가뜨린다</b>.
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
