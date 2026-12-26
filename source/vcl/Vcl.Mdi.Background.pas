/// <summary>MDI 메인 폼의 배경 그림: 넣는 방식과 그리기.</summary>
/// <remarks>
///   제 유닛인 까닭: 실행 중의 작업 영역(<c>Vcl.Mdi.TMdiClient</c>, vclctrls 패키지)과 디자이너의 폼
///   (<c>Vcl.FormFile.Surface.TFormSurface</c>, designide 패키지)이 같은 것을 그린다.
/// </remarks>
unit Vcl.Mdi.Background;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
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

  /// <summary>배경 그림과 그것을 보이는 방법. 메인 폼과 디자이너의 폼이 하나씩 갖고, 작업 영역은 폼의 것을 그린다.</summary>
  /// <remarks>
  ///   채도를 바꾼 그림은 여기에 둔다. 그림(<c>TPicture</c>)에는 손대지 않으므로 같은 그림을 쓰는 다른 컨트롤은 그대로다.
  /// </remarks>
  TMdiBackground = class
  private
    FPicture: Vcl.Base.Graphics.TPicture;
    FStyle: TMdiBackgroundStyle;
    FSaturation: Integer;
    FOpacity: Integer;
    { 채도를 바꾼 비트맵과, 그것을 만든 원본·채도. 원본을 쥐고 있으므로 그림이나 타깃이 바뀌면 다른 원본이다.
      만들지 못했으면 FToned 만 nil 이다 — 그릴 때마다 다시 해 보지 않는다 }
    FToned: ID2D1Bitmap;
    FTonedSource: ID2D1Bitmap;
    FTonedSaturation: Integer;
    FTonedCount: Integer;
    FOnChange: TNotifyEvent;
    procedure Changed;
    procedure DropToned;
    procedure PictureChanged(ASender: TObject);
    procedure SetOpacity(AValue: Integer);
    procedure SetPicture(AValue: Vcl.Base.Graphics.TPicture);
    procedure SetSaturation(AValue: Integer);
    procedure SetStyle(AValue: TMdiBackgroundStyle);
    function  Toned(const ATarget: ID2D1RenderTarget; const ASource: ID2D1Bitmap): ID2D1Bitmap;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>그린다. 비었거나 읽을 수 없는 그림이면 아무것도 하지 않고, 그림이 덮지 않는 곳은 건드리지 않는다.</summary>
    /// <param name="ATarget">그리는 중인 렌더 타깃.</param>
    /// <param name="AGeneration">타깃의 세대(<c>TPicture.BitmapFor</c>).</param>
    /// <param name="AArea">작업 영역, 타깃의 좌표로. 그 밖에는 그리지 않는다.</param>
    procedure Paint(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; const AArea: TRectF);

    property Picture: Vcl.Base.Graphics.TPicture read FPicture write SetPicture;
    property Style: TMdiBackgroundStyle read FStyle write SetStyle;
    /// <summary>채도(퍼센트): 0 은 회색조, 100 은 원래 색. 범위 밖이면 <c>ERangeError</c>.</summary>
    property Saturation: Integer read FSaturation write SetSaturation;
    /// <summary>불투명도(퍼센트): 0 은 보이지 않고 100 은 그대로다. 범위 밖이면 <c>ERangeError</c>.</summary>
    property Opacity: Integer read FOpacity write SetOpacity;
    /// <summary>채도를 바꾼 비트맵을 만든 횟수(시험이 재사용을 확인한다).</summary>
    property TonedCount: Integer read FTonedCount;
    /// <summary>다시 그릴 일이 생겼다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Log,
  Win32.Macros,
  Win32.Graphics.Direct2D.Common,
  Win32.Graphics.Dxgi.Common;
{$ENDREGION}

{ ASource 와 크기·DPI 가 같고 채도만 바뀐 비트맵. nil: 만들지 못했다.
  그리는 중인 타깃은 건드리지 않는다 — 같은 디바이스에서 따로 만든 컨텍스트로 굽는다(TD2DCanvas 의 그림자와 같은 길).
  채도 이펙트는 상수항이 없는 행렬이라 premultiplied 화소에 그대로 써도 가장자리의 색이 틀어지지 않는다. }
function SaturatedBitmap(const ATarget: ID2D1RenderTarget; const ASource: ID2D1Bitmap; ASaturation: Single): ID2D1Bitmap;
begin
  Result := nil;

  var Drawing: ID2D1DeviceContext;
  if not Supports(ATarget, ID2D1DeviceContext, Drawing) then
    Exit;
  var Device: ID2D1Device;
  Drawing.GetDevice(Device);
  var Context: ID2D1DeviceContext;
  if (Device = nil) or Failed(Device.CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, Context)) then
    Exit;

  var Size: D2D_SIZE_U;
  ASource.GetPixelSize(Size);
  var Props := Default(D2D1_BITMAP_PROPERTIES1);
  Props.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  Props.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  Props.bitmapOptions := D2D1_BITMAP_OPTIONS_TARGET;
  { 원본의 DPI 로: 원본의 화소 하나가 결과의 화소 하나다 }
  ASource.GetDpi(Props.dpiX, Props.dpiY);
  Context.SetDpi(Props.dpiX, Props.dpiY);
  var Baked: ID2D1Bitmap1;
  if Failed(Context.CreateBitmap(Size, nil, 0, Props, Baked)) then
    Exit;

  var Effect: ID2D1Effect;
  if Failed(Context.CreateEffect(CLSID_D2D1Saturation, Effect)) then
    Exit;
  Effect.SetInput(0, ASource as ID2D1Image, True);
  if Failed(Effect.SetValue(D2D1_SATURATION_PROP_SATURATION, D2D1_PROPERTY_TYPE_FLOAT, PByte(@ASaturation),
    SizeOf(Single))) then
    Exit;
  var Output: ID2D1Image;
  Effect.GetOutput(Output);

  Context.SetTarget(Baked as ID2D1Image);
  Context.BeginDraw;
  var Nothing := Vcl.Base.Graphics.ColorF(0, 0);
  Context.Clear(@Nothing);
  Context.DrawImage(Output, nil, nil, D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR, D2D1_COMPOSITE_MODE_SOURCE_OVER);
  if Succeeded(Context.EndDraw) then
    Result := Baked;
end;

{ 조용히 자르면 잘못 쓴 값이 드러나지 않는다 }
procedure CheckPercent(const AName: string; AValue: Integer);
begin
  if (AValue < 0) or (AValue > 100) then
    raise ERangeError.CreateFmt('%s: %d is not within 0 .. 100', [AName, AValue]);
end;

{ ---- TMdiBackground ---- }

constructor TMdiBackground.Create;
begin
  inherited Create;
  FSaturation := 100;
  FOpacity := 100;
  FPicture := Vcl.Base.Graphics.TPicture.Create;
  FPicture.OnChange := PictureChanged;
end;

destructor TMdiBackground.Destroy;
begin
  FreeAndNil(FPicture);
  inherited;
end;

procedure TMdiBackground.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TMdiBackground.DropToned;
begin
  FToned := nil;
  FTonedSource := nil;
end;

procedure TMdiBackground.PictureChanged(ASender: TObject);
begin
  DropToned;
  Changed;
end;

procedure TMdiBackground.SetPicture(AValue: Vcl.Base.Graphics.TPicture);
begin
  FPicture.Assign(AValue);
end;

procedure TMdiBackground.SetStyle(AValue: TMdiBackgroundStyle);
begin
  if FStyle = AValue then
    Exit;

  FStyle := AValue;
  Changed;
end;

procedure TMdiBackground.SetSaturation(AValue: Integer);
begin
  CheckPercent('MDIBackgroundSaturation', AValue);
  if FSaturation = AValue then
    Exit;

  FSaturation := AValue;
  DropToned;
  Changed;
end;

procedure TMdiBackground.SetOpacity(AValue: Integer);
begin
  CheckPercent('MDIBackgroundOpacity', AValue);
  if FOpacity = AValue then
    Exit;

  FOpacity := AValue;
  Changed;
end;

function TMdiBackground.Toned(const ATarget: ID2D1RenderTarget; const ASource: ID2D1Bitmap): ID2D1Bitmap;
begin
  if FSaturation = 100 then
    Exit(ASource);

  if (Pointer(FTonedSource) <> Pointer(ASource)) or (FTonedSaturation <> FSaturation) then
  begin
    FToned := SaturatedBitmap(ATarget, ASource, FSaturation / 100);
    FTonedSource := ASource;
    FTonedSaturation := FSaturation;
    Inc(FTonedCount);
    if FToned = nil then
      TLog.Instance.Warn('the saturation of the MDI background could not be changed', 'Picture');
  end;

  { 만들지 못하면 원래 색으로 }
  Result := if Assigned(FToned) then FToned else ASource;
end;

procedure TMdiBackground.Paint(const ATarget: ID2D1RenderTarget; AGeneration: Cardinal; const AArea: TRectF);

  { 화면 픽셀의 경계에 맞춘 자리 — 픽셀 사이에 걸리면 원래 크기의 그림이 흐려진다 }
  function Snapped(APlace, AScale, AOffset: Single): Single;
  begin
    Result := (Round(APlace * AScale + AOffset) - AOffset) / AScale;
  end;

begin
  if (ATarget = nil) or (FOpacity = 0) or (AArea.Width <= 0) or (AArea.Height <= 0) or not FPicture.Readable then
    Exit;

  var ScaleX, ScaleY: Single;
  PixelsPerUnit(ATarget, ScaleX, ScaleY);
  if (ScaleX <= 0) or (ScaleY <= 0) then
    Exit;

  var Place := AArea;
  if FStyle <> mdbStretch then
  begin
    if FStyle = mdbCenter then
    begin
      var DpiX, DpiY: Single;
      ATarget.GetDpi(DpiX, DpiY);
      var Transform: D2D_MATRIX_3X2_F;
      ATarget.GetTransform(Transform);
      Place.Left := Snapped(AArea.Left + (AArea.Width - FPicture.Width) / 2, ScaleX, Transform._31 * DpiX / 96);
      Place.Top := Snapped(AArea.Top + (AArea.Height - FPicture.Height) / 2, ScaleY, Transform._32 * DpiY / 96);
    end;
    Place.Right := Place.Left + FPicture.Width;
    Place.Bottom := Place.Top + FPicture.Height;
  end;

  var PlaceWidth := Place.Right - Place.Left;
  var PlaceHeight := Place.Bottom - Place.Top;
  var Bitmap := FPicture.BitmapFor(ATarget, AGeneration, PlaceWidth * ScaleX, PlaceHeight * ScaleY);
  if Bitmap = nil then
    Exit;
  Bitmap := Toned(ATarget, Bitmap);

  ATarget.PushAxisAlignedClip(Vcl.Base.Graphics.RectF(AArea.Left, AArea.Top, AArea.Right, AArea.Bottom),
    D2D1_ANTIALIAS_MODE_ALIASED);
  try
    var Destination := Vcl.Base.Graphics.RectF(Place.Left, Place.Top, Place.Right, Place.Bottom);

    { 조각 하나가 영역을 덮으면 되풀이할 것이 없다 }
    if (FStyle = mdbTile) and ((PlaceWidth < AArea.Width) or (PlaceHeight < AArea.Height)) then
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
      Brush.SetOpacity(FOpacity / 100);
      ATarget.FillRectangle(Vcl.Base.Graphics.RectF(AArea.Left, AArea.Top, AArea.Right, AArea.Bottom), Brush);
    end
    else
      ATarget.DrawBitmap(Bitmap, @Destination, FOpacity / 100, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, nil);
  finally
    ATarget.PopAxisAlignedClip;
  end;
end;

end.
