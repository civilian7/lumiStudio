/// <summary>
///   <c>TGraphic</c> 을 불투명 비트맵으로 굽는 <b>단 하나의 자리</b>.
/// </summary>
/// <remarks>
///   <para>주의: <b>여기가 GDI 인 까닭 — 그리고 여기 <u>말고는</u> GDI 가 없어야 하는 까닭.</b>
///   <c>TGraphic.Draw(ACanvas: TCanvas)</c> 는 <b>가상 디스패치</b>다. 넘어온 그림이
///   어느 클래스인지 부르는 쪽은 모르고(리포트 그래픽 레지스트리는 외부 등록도 받는다),
///   <c>TCanvasBase</c> 에는 <c>TGraphic</c> 을 받는 계약이 없다. 그래서 이 한 동작만은
///   D2D 로 옮길 수 없다 — <b>옮길 수 없는 것을 한 곳에 모아 두는 것</b>이 이 유닛의 전부다.</para>
///
///   <para>주의: 「배경 칠하고 → 그림 얹기」는 여기서만 한다(<c>SCReport.Classes</c>·
///   <c>PictureGraphics</c>·<c>PNGGraphics</c>·<c>BarcodeQR</c>·<c>Vcl.Barcode</c>·
///   <c>SCGenogram.Export.Image</c> 가 이것을 부른다). 자리마다 베끼면 배경색·<c>Canvas.Lock</c>·
///   <c>Brush.Style</c> 가 조금씩 달라져 무엇이 의도인지 가릴 수 없게 된다.</para>
///
///   <para>주의: <b>단색 채우기(<see cref="SCFillBitmap32"/>)에는 GDI 가 필요 없다.</b> DIB 에
///   직접 쓰는 쪽이 빠르고, D2D 렌더타깃을 열지 못하는 상황에서도 결과가 보장된다.</para>
/// </remarks>
unit Vcl.BitmapRaster;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Graphics;
{$ENDREGION}

/// <summary><c>pf32bit</c> 비트맵을 단색으로 채웁니다(GDI 를 쓰지 않습니다).</summary>
/// <param name="ABitmap">채울 비트맵. <c>nil</c> 이거나 크기가 0 이면 아무 일도 하지 않습니다.</param>
/// <param name="AColor">채울 색. 시스템 색은 <c>ColorToRGB</c> 로 풀립니다.</param>
/// <param name="AOpaque">넷째 바이트를 255 로 채울지. <c>False</c> 면 0 — GDI
///   <c>FillRect</c> 와 같은 결과라, 알파를 보는 경로로 넘길 그림에만 <c>True</c> 를 줍니다.</param>
/// <remarks>
///   주의: <c>pf32bit</c> 가 아니면 <b>아무것도 하지 않습니다</b> — <c>ScanLine</c> 의 화소 폭이
///   달라 조용히 엉뚱한 곳을 덮어씁니다. 부르기 전에 <c>PixelFormat</c> 을 맞추십시오.
/// </remarks>
procedure SCFillBitmap32(ABitmap: TBitmap; AColor: TColor; AOpaque: Boolean = False);

/// <summary>
///   그림을 <b>불투명 배경 위에</b> 구워 새 <c>pf32bit</c> 비트맵으로 돌려줍니다.
/// </summary>
/// <param name="AGraphic">구울 그림. <c>nil</c> 이거나 비어 있으면 <c>nil</c> 을 돌려줍니다.</param>
/// <param name="AWidth">결과 비트맵 폭(px). 1 미만이면 1 로 올립니다.</param>
/// <param name="AHeight">결과 비트맵 높이(px). 1 미만이면 1 로 올립니다.</param>
/// <param name="ABackColor">배경색. 알파가 없는 그림(BMP·JPEG)이 통째로 투명해지는 것을 막습니다.</param>
/// <returns>호출자가 소유하는 비트맵. 실패하면 <c>nil</c>.</returns>
/// <remarks>
///   주의: 원본 크기와 다르면 <c>StretchDraw</c> 로 늘립니다 — <b>비율은 맞추지 않습니다</b>.
///   맞춰야 하면 부르는 쪽이 크기를 계산해 넘깁니다.
/// </remarks>
function SCRasterizeGraphic(AGraphic: TGraphic; AWidth, AHeight: Integer;
  ABackColor: TColor): TBitmap;

/// <summary>이미 만들어 둔 비트맵에 배경을 깔고 그림을 굽습니다.</summary>
/// <param name="ABitmap">받을 비트맵. 크기도 <c>PixelFormat</c> 도 <b>바꾸지 않습니다</b>.</param>
/// <param name="AGraphic">구울 그림. <c>nil</c> 이면 배경만 칠합니다.</param>
/// <param name="ABackColor">배경색.</param>
/// <remarks>
///   <para>주의: 크기·포맷을 건드리지 않으므로 <b>부르기 전에</b> 맞춰 두십시오 —
///   <see cref="SCRasterizeGraphic"/> 과 달리 이쪽은 남이 쥔 비트맵을 받는 자리용이고,
///   받는 쪽이 <c>pf24bit</c> 같은 포맷을 <b>의도해서</b> 고른 경우가 있습니다
///   (<c>SCReport.Graphics.PictureGraphics.ConvertToBitmapSize</c>).</para>
///
///   <para>주의: 그래서 배경 채우기도 갈립니다 — <c>pf32bit</c> 이면 DIB 에 직접 쓰고,
///   그 밖에는 <c>Canvas.FillRect</c> 로 칠합니다.</para>
/// </remarks>
procedure SCRasterizeGraphicTo(ABitmap: TBitmap; AGraphic: TGraphic; ABackColor: TColor);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

procedure SCFillBitmap32(ABitmap: TBitmap; AColor: TColor; AOpaque: Boolean);
begin
  if not Assigned(ABitmap) or (ABitmap.PixelFormat <> pf32bit) then
  begin
    Exit;
  end;

  if (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  var LRgb := ColorToRGB(AColor);
  var LFill := (Cardinal(GetRValue(LRgb)) shl 16) or
    (Cardinal(GetGValue(LRgb)) shl 8) or Cardinal(GetBValue(LRgb));
  if AOpaque then
  begin
    LFill := LFill or $FF000000;
  end;

  for var Y := 0 to ABitmap.Height - 1 do
  begin
    var LRow := PCardinal(ABitmap.ScanLine[Y]);
    for var X := 0 to ABitmap.Width - 1 do
    begin
      LRow^ := LFill;
      Inc(LRow);
    end;
  end;
end;

procedure SCRasterizeGraphicTo(ABitmap: TBitmap; AGraphic: TGraphic; ABackColor: TColor);
begin
  if not Assigned(ABitmap) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  var LDest := Rect(0, 0, ABitmap.Width, ABitmap.Height);

  if ABitmap.PixelFormat = pf32bit then
  begin
    SCFillBitmap32(ABitmap, ABackColor);
  end
  else
  begin
    ABitmap.Canvas.Brush.Color := ABackColor;
    ABitmap.Canvas.Brush.Style := bsSolid;
    ABitmap.Canvas.FillRect(LDest);
  end;

  if not Assigned(AGraphic) or AGraphic.Empty then
  begin
    Exit;
  end;

  { 주의: 여기가 이 유닛이 존재하는 이유다 — 이 한 줄만은 D2D 로 옮길 수 없다.
    유닛 머리 주석 참조. }
  ABitmap.Canvas.Lock;
  try
    if (AGraphic.Width = ABitmap.Width) and (AGraphic.Height = ABitmap.Height) then
    begin
      ABitmap.Canvas.Draw(0, 0, AGraphic);
    end
    else
    begin
      ABitmap.Canvas.StretchDraw(LDest, AGraphic);
    end;
  finally
    ABitmap.Canvas.Unlock;
  end;
end;

function SCRasterizeGraphic(AGraphic: TGraphic; AWidth, AHeight: Integer;
  ABackColor: TColor): TBitmap;
begin
  Result := nil;
  if not Assigned(AGraphic) or AGraphic.Empty then
  begin
    Exit;
  end;

  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(Max(1, AWidth), Max(1, AHeight));
    SCRasterizeGraphicTo(Result, AGraphic, ABackColor);
  except
    FreeAndNil(Result);
    raise;
  end;
end;

end.
