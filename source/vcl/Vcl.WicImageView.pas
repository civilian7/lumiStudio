/// <summary>
///   Light image display control that decodes with WIC and draws with D2D.
/// </summary>
/// <remarks>
///   Warning: use it instead of <c>TImageBox</c> (Vcl.ImageBox) — that one decodes with <c>lumiimage.dll</c>
///   (8.8MB, a dozen or so codecs linked statically), which is too much for places that only show one image, such
///   as BLOB previews and logos. The Windows built-in WIC decodes PNG, JPEG, GIF, BMP, TIFF and ICO, and WebP and
///   HEIF too if the image extensions are installed.
///   The BLOB preview of grid cells uses the same WIC path. The grid BLOB viewer window (Vcl.GridBlobViewer) uses
///   it too — so apps that use a grid do not carry lumiimage.dll.
/// </remarks>
unit Vcl.WicImageView;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.D2D1,
  Vcl.Controls,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>Control that draws one image centered in its area keeping the ratio.</summary>
  TWicImageView = class(TCustomControl)
  private
    FAllowUpscale: Boolean;
    FBitmap: ID2D1Bitmap;
    FData: TBytes;
    FDeviceGeneration: Cardinal;
    { Could not make a bitmap on the target of FDeviceGeneration — not decoded again on the same target. }
    FBuildFailed: Boolean;
    FImageHeight: Integer;
    FImageWidth: Integer;
    procedure SetAllowUpscale(const AValue: Boolean);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Reads and shows the bytes of an image file. Whether it can be decoded is checked here with WIC.
    /// </summary>
    /// <param name="AData">Bytes of an image file such as PNG or JPEG. If empty, the display is cleared.</param>
    /// <returns>True if it is an image WIC can read. If False nothing is drawn.</returns>
    function  LoadFromBytes(const AData: TBytes): Boolean;
    /// <summary>Reads from the start to the end of the stream as an image file and shows it.</summary>
    /// <param name="AStream">Image file stream. Rewound to the start and read.</param>
    /// <returns>True if it is an image WIC can read.</returns>
    function  LoadFromStream(AStream: TStream): Boolean;

    /// <summary>
    ///   Whether to draw larger than the original when the area is larger than the image. Default False — so that a
    ///   small image in a BLOB preview is not smeared, it stays at its original size.
    /// </summary>
    property AllowUpscale: Boolean read FAllowUpscale write SetAllowUpscale;
    /// <summary>Original image height (px). 0 if it could not be read.</summary>
    property ImageHeight: Integer read FImageHeight;
    /// <summary>Original image width (px). 0 if it could not be read.</summary>
    property ImageWidth: Integer read FImageWidth;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Wincodec,
  Vcl.WinControls,
  Vcl.Themes,
  Vcl.Wic;
{$ENDREGION}

/// <summary>WIC 로 첫 프레임의 크기만 읽는다 — 화면에 그리기 전에 정보 줄과 표시 여부를 정해야 한다.</summary>
function ReadImageSize(const AData: TBytes; out AWidth, AHeight: Integer): Boolean;
begin
  AWidth := 0;
  AHeight := 0;
  Result := False;

  if (Length(AData) = 0) or not TWic.IsAvailable then
  begin
    Exit;
  end;

  var LStream := TStreamAdapter.Create(TBytesStream.Create(AData), soOwned) as IStream;

  var LDecoder: IWICBitmapDecoder;
  if Failed(TWic.Factory.CreateDecoderFromStream(LStream, GUID_NULL, WICDecodeMetadataCacheOnDemand,
    LDecoder)) then
  begin
    Exit;
  end;

  var LFrame: IWICBitmapFrameDecode;
  if Failed(LDecoder.GetFrame(0, LFrame)) then
  begin
    Exit;
  end;

  var LW: UINT := 0;
  var LH: UINT := 0;
  if Failed(LFrame.GetSize(LW, LH)) or (LW = 0) or (LH = 0) then
  begin
    Exit;
  end;

  { the size it is drawn in: a photo is turned upright }
  var Turned := TWic.OrientationOf(LFrame) >= 5;
  AWidth := if Turned then LH else LW;
  AHeight := if Turned then LW else LH;
  Result := True;
end;

{$REGION 'TWicImageView'}
constructor TWicImageView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];
end;

procedure TWicImageView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.FillRect(ClientRect, Theme('bg'));

  if (FImageWidth <= 0) or (FImageHeight <= 0) then
  begin
    Exit;
  end;

  { 주의: D2D 비트맵은 렌더 타깃에 묶인다 — 장치를 잃어 타깃이 다시 만들어지면(DeviceGeneration 변경) 옛 비트맵은
    쓸 수 없으므로 다시 만든다. 디코딩은 그때와 처음 한 번뿐이다. }
  { 주의: 만들지 못한 것(타깃 최대 크기를 넘는 그림, 잘린 파일)은 같은 타깃에서 다시 시도하지 않는다 — 다시 하면
    그릴 때마다 그림 전체를 디코딩해 화면이 멈칫거리면서 여전히 아무것도 보이지 않았다. }
  if ACanvas.DeviceGeneration <> FDeviceGeneration then
  begin
    FBitmap := nil;
    FBuildFailed := False;
  end;

  if (FBitmap = nil) and not FBuildFailed then
  begin
    FBitmap := ACanvas.CreateBitmapFromBytes(FData);
    FDeviceGeneration := ACanvas.DeviceGeneration;
    FBuildFailed := FBitmap = nil;
  end;

  if FBitmap = nil then
  begin
    Exit;
  end;

  var LScale := System.Math.Min(ClientWidth / FImageWidth, ClientHeight / FImageHeight);
  if not FAllowUpscale then
  begin
    LScale := System.Math.Min(LScale, 1.0);
  end;

  var LW := System.Math.Max(1, Round(FImageWidth * LScale));
  var LH := System.Math.Max(1, Round(FImageHeight * LScale));
  var LLeft := (ClientWidth - LW) div 2;
  var LTop := (ClientHeight - LH) div 2;

  ACanvas.DrawBitmap(FBitmap, Rect(LLeft, LTop, LLeft + LW, LTop + LH), 1.0, bqHighCubic);
end;

function TWicImageView.LoadFromBytes(const AData: TBytes): Boolean;
begin
  FBitmap := nil;
  FBuildFailed := False;
  { 주의: 복사해 둔다 — 동적 배열은 참조로 나뉘어, 같은 버퍼를 다음 BLOB 으로 채워 쓰는 호출자가 있으면 장치를 잃은
    뒤 다시 만들 때 다른 그림이 나왔다. }
  FData := Copy(AData);

  Result := ReadImageSize(FData, FImageWidth, FImageHeight);
  if not Result then
  begin
    FData := nil;
  end;

  Invalidate;
end;

function TWicImageView.LoadFromStream(AStream: TStream): Boolean;
begin
  var LData: TBytes;
  SetLength(LData, AStream.Size);
  AStream.Position := 0;
  if Length(LData) > 0 then
  begin
    AStream.ReadBuffer(LData[0], Length(LData));
  end;

  Result := LoadFromBytes(LData);
end;

procedure TWicImageView.SetAllowUpscale(const AValue: Boolean);
begin
  if FAllowUpscale = AValue then
  begin
    Exit;
  end;

  FAllowUpscale := AValue;
  Invalidate;
end;
{$ENDREGION}

function TWicImageView.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

end.
