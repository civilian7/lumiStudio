/// <summary>
///   Reads and writes pictures with the Windows Imaging Component (WIC) — replaces <c>Vcl.Imaging.*</c>.
/// </summary>
/// <remarks>
///   <para>
///     Warning: why WIC: <c>TPngImage</c> is a pure Pascal zlib decoder, so it is far slower than the system codec.
///     WIC uses the codecs the OS holds and gives things like scaled decoding (<c>IWICBitmapScaler</c>) for free —
///     when making a thumbnail there is no need to unpack the whole original.
///   </para>
///   <para>
///     Warning: this is not newly made but <u>gathered</u>. WIC was already used in five places —
///     <c>Vcl.Direct2D</c>, <c>SCLiveChat</c>, <c>Vcl.Direct2D</c>, <c>Vcl.SlideShow</c> and <c>Vcl.Printers</c> —
///     but each created its own factory and duplicated the "decoder → frame → format conversion" ritual four or
///     five times. New code is also the place to erase that duplication.
///   </para>
///   <para>
///     Warning: failure is <c>nil</c>/<c>False</c>, not an exception. A file the user picked being broken or having
///     no codec is a normal path — the screen must not die over one picture.
///   </para>
/// </remarks>
unit Vcl.Wic;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Wincodec,
  Vcl.Graphics;
{$ENDREGION}

type
  /// <summary>Format to choose when saving.</summary>
  TWicFormat = (
    wfPng,
    wfJpeg,
    wfBmp,
    wfTiff,
    wfGif
  );

  /// <summary>Reads and writes pictures with WIC.</summary>
  TWic = class
  public
    /// <summary>Whether it can be used (whether the factory can be created).</summary>
    /// <returns>True if usable.</returns>
    class function IsAvailable: Boolean; static;

    /// <summary>One imaging factory per process. <c>nil</c> if it cannot be created.</summary>
    /// <remarks>Warning: not created on every call — what five units each created is gathered here.</remarks>
    class function Factory: IWICImagingFactory; static;

    /// <summary>Orientation the camera wrote in the photo (EXIF Orientation), 1 to 8. 1 (as is) if not
/// written.</summary>
    /// <remarks>For HEIF the codec already gives it rotated, so it is always 1.</remarks>
    class function OrientationOf(const AFrame: IWICBitmapFrameDecode): Integer; static;

    /// <summary>Picture set upright according to the written orientation. <c>ASource</c> itself if there is nothing to
/// rotate or it cannot be rotated.</summary>
    /// <param name="ASource">Picture. If it is to be shrunk, pass it after shrinking — rotating unpacks it all into
    ///   memory.</param>
    /// <param name="AOrientation">Value of <c>OrientationOf</c>. For 5 to 8 width and height are swapped.</param>
    class function Upright(const ASource: IWICBitmapSource; AOrientation: Integer): IWICBitmapSource; static;

    /// <summary>Reads from a file and gives a 32 bit <c>TBitmap</c>. <c>nil</c> on failure.</summary>
    /// <remarks>All reading functions give the photo set upright (<c>OrientationOf</c>).</remarks>
    /// <param name="AFileName">Picture file. The format is told by content, not extension.</param>
    /// <returns>A bitmap the caller owns. <c>nil</c> on failure.</returns>
    class function LoadFromFile(const AFileName: string): TBitmap; static;

    /// <summary>Reads from a stream. <c>nil</c> on failure.</summary>
    class function LoadFromStream(AStream: TStream): TBitmap; static;

    /// <summary>Reads from bytes. <c>nil</c> on failure.</summary>
    class function LoadFromBytes(const ABytes: TBytes): TBitmap; static;

    /// <summary>Whether the pixels of the first picture can be decoded. <c>False</c> when only the size can be read and
    ///   the pixels cannot be decoded (a broken file, HEIC or AVIF without a codec).</summary>
    /// <remarks>Decodes the whole picture once. WIC draws a truncated PNG as far as there is data, so it is
    ///   <c>True</c>.</remarks>
    class function CanDecode(const ABytes: TBytes): Boolean; static;

    /// <summary>
    ///   Reads it shrunk to fit inside a box — for thumbnails.
    /// </summary>
    /// <param name="AFileName">Picture file.</param>
    /// <param name="AMaxWidth">Width limit (px).</param>
    /// <param name="AMaxHeight">Height limit (px).</param>
    /// <returns>Bitmap shrunk keeping the ratio. <c>nil</c> on failure.</returns>
    /// <remarks>
    ///   Warning: it does not unpack the whole original and then shrink. <c>IWICBitmapScaler</c> shrinks at the
    ///   decode stage, so the larger the photo the greater the value — this is where it differs most from
    ///   <c>TPngImage</c>+<c>StretchDraw</c>.
    /// </remarks>
    class function LoadThumbnail(const AFileName: string;
      AMaxWidth, AMaxHeight: Integer): TBitmap; static;

    /// <summary>Writes a bitmap to a file.</summary>
    /// <param name="ABitmap">Bitmap to write.</param>
    /// <param name="AFileName">Path to save.</param>
    /// <param name="AFormat">Format.</param>
    /// <param name="AQuality">JPEG quality 0 to 100. Ignored for other formats.</param>
    /// <returns>True on success.</returns>
    class function SaveToFile(ABitmap: TBitmap; const AFileName: string;
      AFormat: TWicFormat = wfPng; AQuality: Integer = 90): Boolean; static;

    /// <summary>Writes a bitmap to a stream.</summary>
    /// <param name="ABitmap">Bitmap to write.</param>
    /// <param name="AStream">Stream to write. Writes from the current position.</param>
    /// <param name="AFormat">Format.</param>
    /// <param name="AQuality">JPEG quality 0 to 100. Ignored for other formats.</param>
    /// <returns>True on success.</returns>
    /// <remarks>
    ///   Warning: this is the replacement of <c>TPngImage.SaveToStream</c>. The stream position moves while the
    ///   encoder writes, so to read after writing the caller must restore <c>Position</c>.
    /// </remarks>
    class function SaveToStream(ABitmap: TBitmap; AStream: TStream;
      AFormat: TWicFormat = wfPng; AQuality: Integer = 90): Boolean; static;

    /// <summary>Releases the held factory. It is created again on the next call.</summary>
    /// <remarks>
    ///   Warning: there is no need to call this for shutdown — this unit releases it itself with <c>AddExitProc</c>
    ///   before unwinding (see the explanation of <c>ReleaseFactoryAtExit</c> in the implementation).
    ///   <para>There are two places to call it: (1) when you want the factory recreated after swapping codecs,
    ///   (2) a host that calls <c>CoUninitialize</c> itself, before that call.</para>
    /// </remarks>
    class procedure Release; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  { an OleVariant's assignments: without it they call nothing }
  System.Variants,
  Win32.System.Com,
  Winapi.ActiveX;
{$ENDREGION}

var
  GFactory: IWICImagingFactory = nil;
  GMtaKept: Boolean = False;
  GTried: Boolean = False;
  GLock: TRTLCriticalSection;

{ 주의: <b>팩토리는 <c>finalization</c> <u>보다 먼저</u> 놓아야 한다 — <c>finalization</c> 은
  이미 늦다.</b>
  이 주석은 오래 「finalization 에서 놓으면 된다」고 적고 있었지만 <b>그것으로는 안 된다</b>.
  <c>System.Win.ComObj</c> 가 제 <c>finalization</c> 에서 <c>CoUninitialize</c> 를 부르는데,
  그 유닛이 이 유닛보다 <b>늦게</b> 초기화되면(이 유닛은 <c>ComObj</c> 에 의존하지 않으므로
  순서가 정해지지 않는다) 되감기는 역순이라 <b>CoUninitialize 가 먼저</b> 돈다. 내려간
  아파트에서 COM 객체를 놓으면 <c>System.@IntfClear</c> 안에서 AV 가 나고, 그것이
  <b>Runtime error 217</b> 로 나온다.
  주의: <b>명시적인 <c>GFactory := nil</c> 을 지우는 것으로는 고쳐지지 않는다</b> — 컴파일러가
  유닛 전역 인터페이스의 정리 코드를 같은 <c>finalization</c> 블록에 <b>어차피 생성</b>한다.
  주의: 그래서 <c>AddExitProc</c> 을 쓴다. 그 사슬은 <c>FinalizeUnits</c> <b>앞</b>에서 돌므로
  (<c>System.pas</c> 의 <c>_Halt0</c>: ExitProc 사슬 → <c>FinalizeUnits</c>) 어느 유닛의
  되감기보다도 먼저다 — 아파트가 확실히 살아 있는 시점이다.
  finalization 에서 놓으면 <c>wic</c> 경로가 0xC0000005 로 죽는다. <c>AddExitProc</c> 에서
  놓으면 정상 종료한다. }
procedure ReleaseFactoryAtExit;
begin
  TWic.Release;
end;

{$REGION 'TWic'}

class function TWic.Factory: IWICImagingFactory;
begin
  EnterCriticalSection(GLock);
  try
    { 아파트를 열지 않은 스레드는 이 뒤로 모두 MTA 에 든다. 스레드마다 CoInitializeEx 를 부르면 짝이 되는
      CoUninitialize 가 없어 새고, 처음 온 스레드만 부르면 다른 워커의 디코더·인코더가 CO_E_NOTINITIALIZED 로 실패한다.
      이미 STA 를 연 스레드(폼이 있는 주 스레드)와 나중에 여는 스레드는 그대로다. 프로세스가 끝날 때까지 놓지 않는다. }
    if not GMtaKept then
    begin
      var LCookie: CO_MTA_USAGE_COOKIE;
      GMtaKept := Succeeded(CoIncrementMTAUsage(LCookie));
    end;

    if not GTried then
    begin
      var LFactory: IWICImagingFactory;
      var LHr := CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER,
        IID_IWICImagingFactory, LFactory);
      if LHr = S_OK then
      begin
        GFactory := LFactory;
        GTried := True;
      end
      else
      if LHr = REGDB_E_CLASSNOTREG then
      begin
        { 주의: <b>WIC 가 없다</b>는 확정 실패만 기억한다 — 그림마다 CoCreateInstance 를 되풀이하지 않게.
          COM 을 초기화하지 않은 스레드의 CO_E_NOTINITIALIZED 같은 일시 실패를 기억하면 그 한 번으로
          프로세스 내내 WIC 가 「없는」 것이 된다. }
        GTried := True;
      end;
    end;

    Result := GFactory;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

class procedure TWic.Release;
begin
  EnterCriticalSection(GLock);
  try
    GFactory := nil;
    GTried := False;
  finally
    LeaveCriticalSection(GLock);
  end;
end;

class function TWic.IsAvailable: Boolean;
begin
  Result := Factory <> nil;
end;

class function TWic.OrientationOf(const AFrame: IWICBitmapFrameDecode): Integer;
begin
  Result := 1;
  if AFrame = nil then
    Exit;

  { no reader: the format has no metadata (BMP) }
  var Reader: IWICMetadataQueryReader;
  if AFrame.GetMetadataQueryReader(Reader) <> S_OK then
    Exit;

  var Container: TGUID;
  if (Reader.GetContainerFormat(Container) <> S_OK) or IsEqualGUID(Container, GUID_ContainerFormatHeif) then
    Exit;

  { the photo policy's name: it finds the tag where each format keeps it }
  var Value := Default(PROPVARIANT);
  if Reader.GetMetadataByName('System.Photo.Orientation', Value) <> S_OK then
    Exit;
  if (Value.vt = VT_UI2) and InRange(Value.uiVal, 1, 8) then
    Result := Value.uiVal;
  PropVariantClear(Value);
end;

class function TWic.Upright(const ASource: IWICBitmapSource; AOrientation: Integer): IWICBitmapSource;
const
  { by the EXIF value: what brings the stored picture upright }
  Transforms: array[2..8] of Cardinal = (
    Ord(WICBitmapTransformFlipHorizontal),
    Ord(WICBitmapTransformRotate180),
    Ord(WICBitmapTransformFlipVertical),
    Ord(WICBitmapTransformRotate270) or Ord(WICBitmapTransformFlipHorizontal),
    Ord(WICBitmapTransformRotate90),
    Ord(WICBitmapTransformRotate90) or Ord(WICBitmapTransformFlipHorizontal),
    Ord(WICBitmapTransformRotate270));
begin
  Result := ASource;
  var Wic := Factory;
  if (Wic = nil) or (ASource = nil) or not InRange(AOrientation, 2, 8) then
    Exit;

  { decoded first: a turned row is a column of the file, and the decoder would start over for each }
  var Decoded: IWICBitmap;
  var Rotator: IWICBitmapFlipRotator;
  if (Wic.CreateBitmapFromSource(ASource, WICBitmapCacheOnLoad, Decoded) = S_OK) and
    (Wic.CreateBitmapFlipRotator(Rotator) = S_OK) and
    (Rotator.Initialize(Decoded, WICBitmapTransformOptions(Transforms[AOrientation])) = S_OK) then
    Result := Rotator;
end;

{ 프레임을 32bpp PBGRA 로 바꿔 TBitmap 에 붓는다. 실패하면 nil. }
function FrameToBitmap(const AFrame: IWICBitmapSource): TBitmap;
begin
  Result := nil;

  var LWic := TWic.Factory;
  if (LWic = nil) or (AFrame = nil) then
  begin
    Exit;
  end;

  var LConv: IWICFormatConverter;
  if LWic.CreateFormatConverter(LConv) <> S_OK then
  begin
    Exit;
  end;

  { 주의: 프리멀티플라이드 BGRA — TBitmap 의 pf32bit + AlphaFormat=afPremultiplied 와 같은 배치다.
    여기서 형식을 맞춰 두면 아래 CopyPixels 가 줄 단위 복사로 끝난다. }
  if LConv.Initialize(AFrame, GUID_WICPixelFormat32bppPBGRA,
    WICBitmapDitherTypeNone, nil, 0.0, WICBitmapPaletteTypeCustom) <> S_OK then
  begin
    Exit;
  end;

  var LW: UINT := 0;
  var LH: UINT := 0;
  if (LConv.GetSize(LW, LH) <> S_OK) or (LW = 0) or (LH = 0) then
  begin
    Exit;
  end;

  var LBmp := TBitmap.Create;
  try
    LBmp.PixelFormat := pf32bit;
    LBmp.AlphaFormat := afPremultiplied;
    LBmp.SetSize(Integer(LW), Integer(LH));

    { 주의: <b>아래에서 위로</b> 붓는다. WIC 는 위에서 아래로 주는데 TBitmap 의 DIB 는
      기본이 상하 반전이라, ScanLine[0] 이 <u>첫 줄</u>이고 줄 간격이 <b>음수</b>다.
      그대로 CopyPixels 에 넘기면 그림이 뒤집힌다. }
    var LStride := Integer(LW) * SizeOf(Cardinal);
    for var Y := 0 to Integer(LH) - 1 do
    begin
      var LRect: WICRect;
      LRect.X := 0;
      LRect.Y := Y;
      LRect.Width := Integer(LW);
      LRect.Height := 1;

      if LConv.CopyPixels(@LRect, LStride, LStride, LBmp.ScanLine[Y]) <> S_OK then
      begin
        LBmp.Free;
        Exit;
      end;
    end;

    Result := LBmp;
  except
    LBmp.Free;
    raise;
  end;
end;

function UprightFrame(const AFrame: IWICBitmapFrameDecode): TBitmap;
begin
  Result := FrameToBitmap(TWic.Upright(AFrame, TWic.OrientationOf(AFrame)));
end;

{ 파일/스트림 공통 — 디코더에서 첫 프레임을 꺼낸다. }
function FirstFrame(const ADecoder: IWICBitmapDecoder): IWICBitmapFrameDecode;
begin
  Result := nil;
  if ADecoder = nil then
  begin
    Exit;
  end;

  var LFrame: IWICBitmapFrameDecode;
  if ADecoder.GetFrame(0, LFrame) <> S_OK then
  begin
    Exit;
  end;

  Result := LFrame;
end;

function DecoderFromFile(const AFileName: string): IWICBitmapDecoder;
begin
  Result := nil;

  var LWic := TWic.Factory;
  if LWic = nil then
  begin
    Exit;
  end;

  var LDecoder: IWICBitmapDecoder;
  if LWic.CreateDecoderFromFilename(PWideChar(AFileName), GUID_NULL, GENERIC_READ,
    WICDecodeMetadataCacheOnLoad, LDecoder) <> S_OK then
  begin
    Exit;
  end;

  Result := LDecoder;
end;

class function TWic.LoadFromFile(const AFileName: string): TBitmap;
begin
  Result := UprightFrame(FirstFrame(DecoderFromFile(AFileName)));
end;

class function TWic.LoadFromStream(AStream: TStream): TBitmap;
begin
  Result := nil;

  var LWic := Factory;
  if (LWic = nil) or (AStream = nil) then
  begin
    Exit;
  end;

  { 주의: 스트림을 <b>소유하지 않는다</b>(soReference) — 호출자 것이다. }
  var LStm := TStreamAdapter.Create(AStream, soReference) as IStream;

  var LDecoder: IWICBitmapDecoder;
  if LWic.CreateDecoderFromStream(LStm, GUID_NULL, WICDecodeMetadataCacheOnLoad,
    LDecoder) <> S_OK then
  begin
    Exit;
  end;

  Result := UprightFrame(FirstFrame(LDecoder));
end;

class function TWic.LoadFromBytes(const ABytes: TBytes): TBitmap;
begin
  Result := nil;
  if Length(ABytes) = 0 then
  begin
    Exit;
  end;

  var LStream := TBytesStream.Create(ABytes);
  try
    Result := LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

class function TWic.CanDecode(const ABytes: TBytes): Boolean;
begin
  if (Length(ABytes) = 0) or (Factory = nil) then
  begin
    Exit(False);
  end;

  var LStream := TStreamAdapter.Create(TBytesStream.Create(ABytes), soOwned) as IStream;
  var LDecoder: IWICBitmapDecoder;
  if Factory.CreateDecoderFromStream(LStream, GUID_NULL, WICDecodeMetadataCacheOnDemand, LDecoder) <> S_OK then
  begin
    Exit(False);
  end;

  var LFrame := FirstFrame(LDecoder);
  var LWidth: UINT := 0;
  var LHeight: UINT := 0;
  if (LFrame = nil) or (LFrame.GetSize(LWidth, LHeight) <> S_OK) or (LWidth = 0) or (LHeight = 0) then
  begin
    Exit(False);
  end;

  { 마지막 줄을 풀려면 그 앞을 모두 풀어야 한다. 한 점은 가장 큰 형식이 16바이트다. }
  var LRow: TBytes;
  SetLength(LRow, LWidth * 16);
  var LRect: WICRect;
  LRect.X := 0;
  LRect.Y := Integer(LHeight) - 1;
  LRect.Width := Integer(LWidth);
  LRect.Height := 1;
  Result := LFrame.CopyPixels(@LRect, Length(LRow), Length(LRow), @LRow[0]) = S_OK;
end;

class function TWic.LoadThumbnail(const AFileName: string;
  AMaxWidth, AMaxHeight: Integer): TBitmap;
begin
  Result := nil;

  var LWic := Factory;
  if (LWic = nil) or (AMaxWidth <= 0) or (AMaxHeight <= 0) then
  begin
    Exit;
  end;

  var LFrame := FirstFrame(DecoderFromFile(AFileName));
  if LFrame = nil then
  begin
    Exit;
  end;

  var LW: UINT := 0;
  var LH: UINT := 0;
  if (LFrame.GetSize(LW, LH) <> S_OK) or (LW = 0) or (LH = 0) then
  begin
    Exit;
  end;

  { 상자는 바로 세운 그림의 것이다: 옆으로 누운 사진은 상자를 돌려서 잰다. }
  var LOrientation := OrientationOf(LFrame);
  if LOrientation >= 5 then
  begin
    var LTurned := AMaxWidth;
    AMaxWidth := AMaxHeight;
    AMaxHeight := LTurned;
  end;

  { 비율을 지켜 상자 안에 넣는다. 이미 작으면 그대로 둔다(늘리지 않는다). }
  var LScale := Min(AMaxWidth / Integer(LW), AMaxHeight / Integer(LH));
  if LScale >= 1 then
  begin
    Result := FrameToBitmap(Upright(LFrame, LOrientation));
    Exit;
  end;

  var LScaler: IWICBitmapScaler;
  if LWic.CreateBitmapScaler(LScaler) <> S_OK then
  begin
    Exit;
  end;

  if LScaler.Initialize(LFrame, Max(1, Round(LW * LScale)), Max(1, Round(LH * LScale)),
    WICBitmapInterpolationModeFant) <> S_OK then
  begin
    Exit;
  end;

  Result := FrameToBitmap(Upright(LScaler, LOrientation));
end;

{ 주의: <c>GUID_ContainerFormat*</c> 은 <b>타입 상수</b>라 다른 타입 상수 배열을 초기화할 수 없다
  (E2026). 그래서 표가 아니라 함수다. }
function ContainerOf(AFormat: TWicFormat): TGUID;
begin
  case AFormat of
    wfJpeg: Result := GUID_ContainerFormatJpeg;
    wfBmp:  Result := GUID_ContainerFormatBmp;
    wfTiff: Result := GUID_ContainerFormatTiff;
    wfGif:  Result := GUID_ContainerFormatGif;
  else
    Result := GUID_ContainerFormatPng;
  end;
end;

{ 원본 32비트 행이 실제로 담은 알파의 뜻에 맞는 WIC 형식.
  주의: TBitmap 의 알파는 세 갈래다 — 프리멀티플라이드(afPremultiplied, WIC 로 읽은 그림)·스트레이트(afDefined)·
  없음(afIgnored, GDI 로 그린 그림은 알파가 0). 없는 알파를 BGRA 로 쓰면 PNG·TIFF 가 통째로 투명해진다.
  afIgnored 라도 알파가 하나라도 0 이 아니면 손으로 채운 스트레이트 알파로 본다. 다만 새 비트맵의 흰 바탕(알파 255) 위에
  GDI 로 그린 그림(알파 0)은 0 과 255 만 있어도 알파가 아니다. }
type
  TGroundBitmap = class(TBitmap);

function SourcePixelFormat(ABitmap: TBitmap; AConverted: Boolean): TGUID;
begin
  if AConverted then
  begin
    Exit(GUID_WICPixelFormat32bppBGR);
  end;

  case ABitmap.AlphaFormat of
    afPremultiplied:
      Exit(GUID_WICPixelFormat32bppPBGRA);
    afDefined:
      Exit(GUID_WICPixelFormat32bppBGRA);
  end;

  var LDrawnGround := TGroundBitmap(ABitmap).HasDrawnGround;
  for var Y := 0 to ABitmap.Height - 1 do
  begin
    var LRow := PCardinal(ABitmap.ScanLine[Y]);
    for var X := 0 to ABitmap.Width - 1 do
    begin
      var LAlpha := LRow^ shr 24;
      if (LAlpha <> 0) and not (LDrawnGround and (LAlpha = 255)) then
      begin
        Exit(GUID_WICPixelFormat32bppBGRA);
      end;

      Inc(LRow);
    end;
  end;

  Result := GUID_WICPixelFormat32bppBGR;
end;

function IsIndexedFormat(const AFormat: TGUID): Boolean;
begin
  Result := IsEqualGUID(AFormat, GUID_WICPixelFormat1bppIndexed)
    or IsEqualGUID(AFormat, GUID_WICPixelFormat2bppIndexed)
    or IsEqualGUID(AFormat, GUID_WICPixelFormat4bppIndexed)
    or IsEqualGUID(AFormat, GUID_WICPixelFormat8bppIndexed);
end;

{ 파일·스트림 공통 인코드 본체 — 어디에 쓸지(IStream)만 다르다. }
function EncodeTo(const ATarget: IStream; ABitmap: TBitmap;
  AFormat: TWicFormat; AQuality: Integer): Boolean;
begin
  Result := False;

  var LWic := TWic.Factory;
  if (LWic = nil) or (ATarget = nil) or (not Assigned(ABitmap)) or ABitmap.Empty then
  begin
    Exit;
  end;

  var LStream := ATarget;
  var LEncoder: IWICBitmapEncoder;
  if LWic.CreateEncoder(ContainerOf(AFormat), GUID_NULL, LEncoder) <> S_OK then
  begin
    Exit;
  end;

  if LEncoder.Initialize(LStream, WICBitmapEncoderNoCache) <> S_OK then
  begin
    Exit;
  end;

  var LFrame: IWICBitmapFrameEncode;
  var LProps: IPropertyBag2;
  if LEncoder.CreateNewFrame(LFrame, LProps) <> S_OK then
  begin
    Exit;
  end;

  { 주의: JPEG 품질은 <b>프레임을 Initialize 하기 전</b>에 프로퍼티 백으로 넣어야 한다 —
    그 뒤에 넣으면 조용히 무시되고 기본 품질로 저장된다. }
  if (AFormat = wfJpeg) and (LProps <> nil) then
  begin
    var LName: TPropBag2;
    FillChar(LName, SizeOf(LName), 0);
    LName.dwType := 1;   { PROPBAG2_TYPE_DATA }
    LName.vt := VT_R4;
    LName.pstrName := PWideChar('ImageQuality');

    { 주의: VT_R4 를 손으로 넣는다 — Single 을 variant 에 대입하면 Double 이 되고, 인코더는 그것을 받지 않아
      <b>품질이 조용히 무시된다</b>. }
    var LValue: OleVariant;
    TVarData(LValue).VType := varSingle;
    TVarData(LValue).VSingle := EnsureRange(AQuality, 0, 100) / 100;
    if LProps.Write(1, @LName, @LValue) <> S_OK then
    begin
      Exit;
    end;
  end;

  if LFrame.Initialize(LProps) <> S_OK then
  begin
    Exit;
  end;

  var LW := ABitmap.Width;
  var LH := ABitmap.Height;
  if LFrame.SetSize(LW, LH) <> S_OK then
  begin
    Exit;
  end;

  { 원본이 32비트가 아니면 한 번 옮겨 담는다 — ScanLine 배치를 맞추기 위해서다. }
  var LSrc := ABitmap;
  var LTemp: TBitmap := nil;
  try
    if ABitmap.PixelFormat <> pf32bit then
    begin
      LTemp := TBitmap.Create;
      LTemp.PixelFormat := pf32bit;
      LTemp.Canvas.Brush.Style := bsClear;   { 새 비트맵의 흰 바탕이 아니라 0 에서 시작한다 }
      LTemp.SetSize(LW, LH);
      LTemp.Canvas.Draw(0, 0, ABitmap);
      LSrc := LTemp;
    end;

    var LSrcFormat := SourcePixelFormat(LSrc, LTemp <> nil);

    { 주의: SetPixelFormat 은 요청을 <b>인코더가 받는 가장 가까운 형식으로 바꿔 돌려준다</b>(JPEG 은 24bpp,
      GIF 는 8bpp 색인). 바뀌었으면 32비트 행을 그대로 쓰면 안 되고 변환기를 거쳐야 한다. }
    var LPixelFormat := LSrcFormat;
    if LFrame.SetPixelFormat(LPixelFormat) <> S_OK then
    begin
      Exit;
    end;

    var LStride := LW * SizeOf(Cardinal);
    if IsEqualGUID(LPixelFormat, LSrcFormat) then
    begin
      for var Y := 0 to LH - 1 do
      begin
        if LFrame.WritePixels(1, LStride, LStride, LSrc.ScanLine[Y]) <> S_OK then
        begin
          Exit;
        end;
      end;
    end
    else
    begin
      { 아래에서 위로 쌓인 DIB 라도 ScanLine[LH-1] 이 가장 낮은 주소다 — 위에서 아래 순서의 버퍼로 옮긴다. }
      var LPixels: TBytes;
      SetLength(LPixels, LStride * LH);
      for var Y := 0 to LH - 1 do
      begin
        Move(LSrc.ScanLine[Y]^, LPixels[Y * LStride], LStride);
      end;

      var LMem: IWICBitmap;
      if LWic.CreateBitmapFromMemory(LW, LH, LSrcFormat, LStride, Length(LPixels),
        @LPixels[0], LMem) <> S_OK then
      begin
        Exit;
      end;

      var LConverter: IWICFormatConverter;
      if LWic.CreateFormatConverter(LConverter) <> S_OK then
      begin
        Exit;
      end;

      var LPalette: IWICPalette := nil;
      var LPaletteType := WICBitmapPaletteTypeCustom;
      if IsIndexedFormat(LPixelFormat) then
      begin
        { 색인 형식(GIF)은 팔레트가 있어야 변환된다 — 원본에서 뽑아 프레임과 변환기에 함께 준다. }
        if (LWic.CreatePalette(LPalette) <> S_OK)
          or (LPalette.InitializeFromBitmap(LMem, 256, not IsEqualGUID(LSrcFormat, GUID_WICPixelFormat32bppBGR)) <> S_OK)
          or (LFrame.SetPalette(LPalette) <> S_OK) then
        begin
          Exit;
        end;
      end;

      if LConverter.Initialize(LMem, LPixelFormat, WICBitmapDitherTypeNone, LPalette, 0,
        LPaletteType) <> S_OK then
      begin
        Exit;
      end;

      if LFrame.WriteSource(LConverter, nil) <> S_OK then
      begin
        Exit;
      end;
    end;
  finally
    LTemp.Free;
  end;

  if LFrame.Commit <> S_OK then
  begin
    Exit;
  end;

  Result := LEncoder.Commit = S_OK;
end;

class function TWic.SaveToFile(ABitmap: TBitmap; const AFileName: string;
  AFormat: TWicFormat; AQuality: Integer): Boolean;
begin
  Result := False;

  var LWic := Factory;
  if LWic = nil then
  begin
    Exit;
  end;

  var LStream: IWICStream;
  if LWic.CreateStream(LStream) <> S_OK then
  begin
    Exit;
  end;

  if LStream.InitializeFromFilename(PWideChar(AFileName), GENERIC_WRITE) <> S_OK then
  begin
    Exit;
  end;

  Result := EncodeTo(LStream, ABitmap, AFormat, AQuality);
end;

class function TWic.SaveToStream(ABitmap: TBitmap; AStream: TStream;
  AFormat: TWicFormat; AQuality: Integer): Boolean;
begin
  Result := False;
  if AStream = nil then
  begin
    Exit;
  end;

  { 주의: 스트림을 <b>소유하지 않는다</b>(soReference) — 호출자 것이다. }
  var LStm := TStreamAdapter.Create(AStream, soReference) as IStream;
  Result := EncodeTo(LStm, ABitmap, AFormat, AQuality);
end;

{$ENDREGION}

initialization
  InitializeCriticalSection(GLock);
  AddExitProc(ReleaseFactoryAtExit);

finalization
  { 주의: 여기서는 이미 늦다(위 ReleaseFactoryAtExit 의 설명 참조). ExitProc 이 먼저 돌아
    GFactory 는 이 시점에 nil 이므로, 이 대입과 컴파일러가 생성하는 전역 인터페이스
    정리는 둘 다 아무 일도 하지 않는다 — 그래도 남겨 둔다. ExitProc 사슬을 타지 않는
    경로(라이브러리로 링크돼 DLL 이 떼어지는 경우)에서는 이것이 마지막 그물이다. }
  GFactory := nil;

end.
