/// <summary>MDI 메인 폼의 배경 그림: 넣는 방식과 그리기.</summary>
/// <remarks>
///   제 유닛인 까닭: 실행 중의 작업 영역(<c>Vcl.Mdi.TMdiClient</c>, vclctrls 패키지)과 디자이너의 폼
///   (<c>Vcl.FormFile.Surface.TFormSurface</c>, designide 패키지)이 같은 것을 그린다.
/// </remarks>
unit Vcl.Mdi.Background;

interface

{$REGION 'uses'}
uses
  System.Types,
  Win32.Graphics.Direct2D,
  Vcl.Base.Graphics;
{$ENDREGION}

type
  /// <summary>작업 영역의 배경 그림을 넣는 방식.</summary>
  /// <remarks>
  ///   <para><c>mdbTile</c>: 그림을 왼쪽 위부터 되풀이해 영역을 채운다.</para>
  ///   <para><c>mdbStretch</c>: 그림을 늘려 영역 전체를 채운다. 비율은 지키지 않는다.</para>
  ///   <para><c>mdbCenter</c>: 그림을 제 크기로 영역 가운데에 둔다. 영역보다 크면 가운데 부분만 보인다.</para>
  ///   <para>그림의 1픽셀은 1/96인치다(<c>TImage</c> 와 같다): 배율 150% 화면에서는 1.5배로 커진다.</para>
  /// </remarks>
  TMdiBackgroundStyle = (mdbTile, mdbStretch, mdbCenter);

/// <summary>작업 영역의 배경 그림을 그린다 — 실행 중에는 <see cref="TMdiClient"/>, 디자인 화면에서는 <c>TFormSurface</c> 가 부른다.</summary>
/// <param name="ATarget">그리는 중인 렌더 타깃.</param>
/// <param name="AGeneration">타깃의 세대(<c>TPicture.BitmapFor</c>).</param>
/// <param name="AArea">작업 영역, 타깃의 좌표로. 그 밖에는 그리지 않는다.</param>
/// <remarks>비었거나 읽을 수 없는 그림이면 아무것도 그리지 않는다. 그림이 덮지 않는 곳은 건드리지 않는다.</remarks>
procedure PaintMdiBackground(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; const AArea: TRectF;
  APicture: Vcl.Base.Graphics.TPicture; AStyle: TMdiBackgroundStyle);

implementation

{$REGION 'uses'}
uses
  Win32.Macros,
  Win32.Graphics.Direct2D.Common;
{$ENDREGION}

procedure PaintMdiBackground(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; const AArea: TRectF;
  APicture: Vcl.Base.Graphics.TPicture; AStyle: TMdiBackgroundStyle);

  { 화면 픽셀의 경계에 맞춘 자리 — 픽셀 사이에 걸리면 원래 크기의 그림이 흐려진다 }
  function Snapped(APlace, AScale, AOffset: Single): Single;
  begin
    Result := (Round(APlace * AScale + AOffset) - AOffset) / AScale;
  end;

begin
  if (ATarget = nil) or not Assigned(APicture) or (AArea.Width <= 0) or (AArea.Height <= 0) or not APicture.Readable then
    Exit;

  var ScaleX, ScaleY: Single;
  PixelsPerUnit(ATarget, ScaleX, ScaleY);
  if (ScaleX <= 0) or (ScaleY <= 0) then
    Exit;

  var Place := AArea;
  if AStyle <> mdbStretch then
  begin
    if AStyle = mdbCenter then
    begin
      var DpiX, DpiY: Single;
      ATarget.GetDpi(DpiX, DpiY);
      var Transform: D2D_MATRIX_3X2_F;
      ATarget.GetTransform(Transform);
      Place.Left := Snapped(AArea.Left + (AArea.Width - APicture.Width) / 2, ScaleX, Transform._31 * DpiX / 96);
      Place.Top := Snapped(AArea.Top + (AArea.Height - APicture.Height) / 2, ScaleY, Transform._32 * DpiY / 96);
    end;
    Place.Right := Place.Left + APicture.Width;
    Place.Bottom := Place.Top + APicture.Height;
  end;

  var PlaceWidth := Place.Right - Place.Left;
  var PlaceHeight := Place.Bottom - Place.Top;
  var Bitmap := APicture.BitmapFor(ATarget, AGeneration, PlaceWidth * ScaleX, PlaceHeight * ScaleY);
  if Bitmap = nil then
    Exit;

  ATarget.PushAxisAlignedClip(Vcl.Base.Graphics.RectF(AArea.Left, AArea.Top, AArea.Right, AArea.Bottom),
    D2D1_ANTIALIAS_MODE_ALIASED);
  try
    var Destination := Vcl.Base.Graphics.RectF(Place.Left, Place.Top, Place.Right, Place.Bottom);

    { 조각 하나가 영역을 덮으면 되풀이할 것이 없다 }
    if (AStyle = mdbTile) and ((PlaceWidth < AArea.Width) or (PlaceHeight < AArea.Height)) then
    begin
      var BrushProps: D2D1_BITMAP_BRUSH_PROPERTIES;
      BrushProps.extendModeX := D2D1_EXTEND_MODE_WRAP;
      BrushProps.extendModeY := D2D1_EXTEND_MODE_WRAP;
      BrushProps.interpolationMode := D2D1_BITMAP_INTERPOLATION_MODE_LINEAR;
      var Brush: ID2D1BitmapBrush;
      if Failed(ATarget.CreateBitmapBrush(Bitmap, @BrushProps, nil, Brush)) then
        Exit;

      { 비트맵의 크기는 그림의 크기가 아닐 수 있다(SVG, 줄인 그림) — 조각의 크기로 맞춘다 }
      var BitmapSize: D2D_SIZE_F;
      Bitmap.GetSize(BitmapSize);
      var Tiling := Default(D2D_MATRIX_3X2_F);
      Tiling._11 := PlaceWidth / BitmapSize.width;
      Tiling._22 := PlaceHeight / BitmapSize.height;
      Tiling._31 := Place.Left;
      Tiling._32 := Place.Top;
      Brush.SetTransform(Tiling);
      ATarget.FillRectangle(Vcl.Base.Graphics.RectF(AArea.Left, AArea.Top, AArea.Right, AArea.Bottom), Brush);
    end
    else
      ATarget.DrawBitmap(Bitmap, @Destination, 1, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, nil);
  finally
    ATarget.PopAxisAlignedClip;
  end;
end;

end.
