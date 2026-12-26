unit Vcl.Image;

interface

{$REGION 'uses'}
uses
  System.Classes, System.SysUtils,
  Winapi.Windows,
  Vcl.Image.Types;
{$ENDREGION}

type
  /// <summary>
  ///   비트맵 한 장을 읽고·바꾸고·저장하는 인터페이스. 구현은 <see cref="TImageData"/> 이며
  ///   읽기·쓰기·크기 바꾸기는 윈도우 이미징 컴포넌트(WIC), 나머지 픽셀 작업은 이 유닛이 합니다.
  /// </summary>
  /// <remarks>
  ///   인터페이스이므로 수명은 참조 카운트가 관리합니다 — 직접 <c>Free</c> 하지 마십시오.
  ///   모든 메서드는 실패 시 <see cref="EImageError"/> 를 던집니다(오류 코드를 조용히
  ///   돌려주지 않습니다).
  /// </remarks>
  /// <example>
  ///   <code>
  ///   var LImg := TImageData.FromFile('photo.jpg');
  ///   LImg.Resize(800, 600);
  ///   LImg.ToGrayscale;
  ///   LImg.SaveToFile('out.png');
  ///   </code>
  /// </example>
  IImage = interface
    ['{B7E3D6F2-5E91-4F3A-9F31-9D2EAEC2D9A1}']
    /// <summary><see cref="Width"/> 의 게터.</summary>
    function  GetWidth: Integer;
    /// <summary><see cref="Height"/> 의 게터.</summary>
    function  GetHeight: Integer;
    /// <summary><see cref="PixelFormat"/> 의 게터.</summary>
    function  GetPixelFormat: TImagePixelFormat;
    /// <summary><see cref="IsEmpty"/> 의 게터.</summary>
    function  GetIsEmpty: Boolean;
    /// <summary><see cref="Info"/> 의 게터.</summary>
    function  GetInfo: TImageDataInfo;
    /// <summary><see cref="Handle"/> 의 게터.</summary>
    function  GetHandle: TImageHandle;

    /// <summary>파일에서 이미지를 읽어 현재 내용을 대체합니다.</summary>
    /// <param name="AFileName">읽을 파일 경로. 형식은 확장자가 아니라 <b>내용</b>으로 판별합니다.</param>
    /// <exception cref="EImageError">파일이 없거나 지원하지 않는 형식인 경우.</exception>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>스트림에서 이미지를 읽어 현재 내용을 대체합니다.</summary>
    /// <param name="AStream">읽을 스트림. <b>현재 위치부터 끝까지</b> 읽습니다.</param>
    /// <exception cref="EImageError">디코드에 실패한 경우.</exception>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>메모리 바이트 배열에서 이미지를 읽어 현재 내용을 대체합니다.</summary>
    /// <param name="ABytes">인코드된 이미지 바이트(PNG/JPEG 등).</param>
    /// <exception cref="EImageError">디코드에 실패한 경우.</exception>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>이미지를 파일로 저장합니다.</summary>
    /// <param name="AFileName">저장할 경로.</param>
    /// <param name="AFormat">
    ///   저장 형식. 기본 <c>ifAuto</c> 는 <b>확장자로</b> 형식을 고릅니다.
    /// </param>
    /// <param name="AQuality">손실 압축(JPEG 등) 품질 1~100. 무손실 형식에서는 무시됩니다.</param>
    /// <exception cref="EImageError">경로에 쓸 수 없거나 인코드에 실패한 경우.</exception>
    procedure SaveToFile(const AFileName: string; AFormat: TImageFormat = ifAuto; AQuality: Integer = 90);
    /// <summary>이미지를 인코드해 스트림에 씁니다.</summary>
    /// <param name="AStream">쓸 스트림. 현재 위치에 이어 씁니다.</param>
    /// <param name="AFormat">저장 형식(기본 PNG). <c>ifAuto</c> 는 스트림에 확장자가 없어 쓸 수 없습니다.</param>
    /// <param name="AQuality">손실 압축 품질 1~100.</param>
    /// <remarks>
    ///   주의: 네이티브가 메모리 인코드를 지원하지 않아 <b>임시 파일을 거칩니다</b>(TEMP 에 만들고
    ///   지웁니다). 큰 이미지를 반복 저장하는 경로에서는 비용을 감안하십시오.
    /// </remarks>
    /// <exception cref="EImageError">인코드에 실패한 경우.</exception>
    procedure SaveToStream(AStream: TStream;
      AFormat: TImageFormat = ifPNG; AQuality: Integer = 90);

    /// <summary>픽셀 형식을 바꿉니다(예: RGB8 → BGRA8).</summary>
    /// <param name="AFormat">바꿀 픽셀 형식.</param>
    /// <remarks>채널이 줄어드는 변환(알파 제거 등)은 되돌릴 수 없습니다.</remarks>
    /// <exception cref="EImageError">지원하지 않는 변환인 경우.</exception>
    procedure ConvertTo(AFormat: TImagePixelFormat);
    /// <summary>이미지 크기를 바꿉니다(가로세로 비율을 유지하지 않습니다).</summary>
    /// <param name="ANewWidth">새 너비(px). 1 이상이어야 합니다.</param>
    /// <param name="ANewHeight">새 높이(px). 1 이상이어야 합니다.</param>
    /// <param name="AFilter">재표본화 필터. 기본 <c>rfBicubic</c>.</param>
    /// <exception cref="EImageError">크기가 0 이하이거나 메모리가 부족한 경우.</exception>
    procedure Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter = rfBicubic);
    /// <summary>시계 방향으로 90도씩 회전합니다.</summary>
    /// <param name="AQuarterTurns">90도 회전 횟수(기본 1). 2 면 180도, 3 이면 270도입니다.</param>
    /// <remarks>홀수 번 돌리면 <see cref="Width"/> 와 <see cref="Height"/> 가 서로 바뀝니다.</remarks>
    procedure Rotate90(AQuarterTurns: Integer = 1);
    /// <summary>좌우로 뒤집습니다.</summary>
    procedure FlipHorizontal;
    /// <summary>위아래로 뒤집습니다.</summary>
    procedure FlipVertical;
    /// <summary>지정한 사각형만 남기고 잘라냅니다.</summary>
    /// <param name="AX">잘라낼 영역의 왼쪽(px).</param>
    /// <param name="AY">잘라낼 영역의 위쪽(px).</param>
    /// <param name="AWidth">잘라낼 너비(px).</param>
    /// <param name="AHeight">잘라낼 높이(px).</param>
    /// <exception cref="EImageError">영역이 이미지 밖으로 나가는 경우.</exception>
    procedure Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);

    /// <summary>흑백(그레이스케일)으로 바꿉니다. 알파 채널은 유지됩니다.</summary>
    procedure ToGrayscale;
    /// <summary>색을 반전합니다(네거티브). 알파 채널은 반전하지 않습니다.</summary>
    procedure Invert;
    /// <summary>밝기를 조정합니다.</summary>
    /// <param name="ADelta">
    ///   더할 밝기. -1.0 이면 완전한 검정, +1.0 이면 완전한 흰색입니다. 0 은 변화 없음.
    /// </param>
    procedure AdjustBrightness(ADelta: Double);

    /// <summary>픽셀 버퍼를 직접 읽고 쓸 수 있도록 잠급니다.</summary>
    /// <returns>버퍼 주소·스트라이드·크기·픽셀 형식이 담긴 정보.</returns>
    /// <remarks>
    ///   주의: 반드시 <see cref="Unlock"/> 과 짝지어 부르십시오 — 잠긴 동안 다른 메서드(Resize 등)를
    ///   호출하면 안 됩니다. 반환된 포인터는 <c>Unlock</c> 이후 무효입니다.
    ///   행 사이 간격은 너비가 아니라 <c>Stride</c> 입니다(패딩이 있을 수 있음).
    /// </remarks>
    /// <exception cref="EImageError">이미 잠겨 있거나 비어 있는 경우.</exception>
    function &Lock: TLockInfo;
    /// <summary><see cref="Lock"/> 으로 얻은 버퍼를 놓아 줍니다.</summary>
    procedure Unlock;
    /// <summary>같은 내용의 독립된 사본을 만듭니다.</summary>
    /// <returns>새 이미지. 원본과 픽셀을 공유하지 않습니다.</returns>
    function Clone: IImage;

    /// <summary>이미지 너비(px). 비어 있으면 0.</summary>
    property Width: Integer read GetWidth;
    /// <summary>이미지 높이(px). 비어 있으면 0.</summary>
    property Height: Integer read GetHeight;
    /// <summary>현재 픽셀 형식.</summary>
    property PixelFormat: TImagePixelFormat read GetPixelFormat;
    /// <summary>이미지가 비어 있는지(아직 아무것도 읽지 않았거나 크기가 0).</summary>
    property IsEmpty: Boolean read GetIsEmpty;
    /// <summary>크기·형식·채널 수 등을 한 번에 담은 정보 레코드.</summary>
    property Info: TImageDataInfo read GetInfo;
    /// <summary>
    ///   네이티브 이미지 핸들. 픽셀은 이 객체가 들고 있으므로 늘 <c>nil</c> 입니다(<c>lumiimage.dll</c>
    ///   을 쓰던 때의 것).
    /// </summary>
    property Handle: TImageHandle read GetHandle;
  end;

  /// <summary>
  ///   <see cref="IImage"/> 의 기본 구현. 픽셀을 메모리에 들고, 읽기·쓰기(JPEG·PNG·BMP·TIFF·GIF, 코덱이
  ///   있으면 WebP·HEIF·AVIF·JPEG XL)와 크기 바꾸기는 WIC 로 합니다. DLL 이 필요 없습니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TInterfacedObject</c> 파생이라 <b>인터페이스 변수로만</b> 보유하십시오
  ///   (객체 참조와 섞으면 조기·이중 해제가 납니다). 인스턴스를 만드는 정상 경로는
  ///   <c>Create</c> 가 아니라 <c>FromXxx</c>/<c>CreateBlank</c> 클래스 함수입니다.
  ///   <para>화면에 그림을 보이는 컨트롤은 <c>Vcl.ImageBox</c> 의 <c>TImageBox</c> 입니다. 이쪽은 화면에
  ///   놓는 것이 아니라 이미지 <b>데이터</b>입니다.</para>
  /// </remarks>
  TImageData = class(TInterfacedObject, IImage)
  strict private
    FWidth, FHeight: Integer;
    FFormat: TImagePixelFormat;
    { rows of FWidth * BytesPerPixel, no padding }
    FPixels: TBytes;
    FLocked: Boolean;
    function Stride: Integer;
    procedure CheckUnlocked;
    procedure CheckNotEmpty;
    procedure Encode(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
    procedure Assign(AWidth, AHeight: Integer; AFormat: TImagePixelFormat; const APixels: TBytes);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>파일을 읽어 새 이미지를 만듭니다.</summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    /// <returns>읽어들인 이미지.</returns>
    /// <exception cref="EImageError">파일이 없거나 지원하지 않는 형식인 경우.</exception>
    class function FromFile(const AFileName: string): IImage; static;
    /// <summary>스트림을 읽어 새 이미지를 만듭니다.</summary>
    /// <param name="AStream">읽을 스트림(현재 위치부터 끝까지).</param>
    /// <returns>읽어들인 이미지.</returns>
    /// <exception cref="EImageError">디코드에 실패한 경우.</exception>
    class function FromStream(AStream: TStream): IImage; static;
    /// <summary>메모리 바이트에서 새 이미지를 만듭니다.</summary>
    /// <param name="ABytes">인코드된 이미지 바이트(PNG/JPEG 등).</param>
    /// <returns>읽어들인 이미지.</returns>
    /// <exception cref="EImageError">디코드에 실패한 경우.</exception>
    class function FromBytes(const ABytes: TBytes): IImage; static;
    /// <summary>지정한 크기의 빈 이미지를 만듭니다.</summary>
    /// <param name="AWidth">너비(px).</param>
    /// <param name="AHeight">높이(px).</param>
    /// <param name="AFormat">픽셀 형식. 기본 <c>pfBGRA8</c>(윈도우 GDI/D2D 와 같은 배치).</param>
    /// <returns>새 이미지. 픽셀 초기값은 정의되지 않습니다 — 직접 채우십시오.</returns>
    /// <exception cref="EImageError">크기가 0 이하이거나 메모리가 부족한 경우.</exception>
    class function CreateBlank(AWidth, AHeight: Integer; AFormat: TImagePixelFormat = pfBGRA8): IImage; static;
    /// <summary>이미 가진 픽셀 버퍼를 <b>복사해</b> 새 이미지를 만듭니다.</summary>
    /// <param name="AData">픽셀 버퍼 시작 주소.</param>
    /// <param name="AWidth">너비(px).</param>
    /// <param name="AHeight">높이(px).</param>
    /// <param name="AStride">한 행의 바이트 수. 패딩이 있으면 너비×바이트수보다 큽니다.</param>
    /// <param name="AFormat">버퍼의 픽셀 형식.</param>
    /// <returns>새 이미지. 원본 버퍼와 메모리를 공유하지 <b>않으므로</b> 호출 후 버퍼를 놓아 줘도 됩니다.</returns>
    /// <exception cref="EImageError">인자가 서로 맞지 않거나 메모리가 부족한 경우.</exception>
    class function FromPixels(AData: PByte; AWidth, AHeight: Integer; AStride: Integer; AFormat: TImagePixelFormat): IImage; static;
    /// <summary>이미지를 다루는 바탕의 이름.</summary>
    /// <returns><c>"WIC"</c>.</returns>
    class function VersionString: string; static;

    /// <summary><see cref="IImage.Width"/> 참조.</summary>
    function  GetWidth: Integer;
    /// <summary><see cref="IImage.Height"/> 참조.</summary>
    function  GetHeight: Integer;
    /// <summary><see cref="IImage.PixelFormat"/> 참조.</summary>
    function  GetPixelFormat: TImagePixelFormat;
    /// <summary><see cref="IImage.IsEmpty"/> 참조.</summary>
    function  GetIsEmpty: Boolean;
    /// <summary><see cref="IImage.Info"/> 참조.</summary>
    function  GetInfo: TImageDataInfo;
    /// <summary><see cref="IImage.Handle"/> 참조.</summary>
    function  GetHandle: TImageHandle;
    /// <summary><see cref="IImage.LoadFromFile"/> 참조.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary><see cref="IImage.LoadFromStream"/> 참조.</summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary><see cref="IImage.LoadFromBytes"/> 참조.</summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary><see cref="IImage.SaveToFile"/> 참조.</summary>
    procedure SaveToFile(const AFileName: string; AFormat: TImageFormat = ifAuto; AQuality: Integer = 90);
    /// <summary><see cref="IImage.SaveToStream"/> 참조.</summary>
    procedure SaveToStream(AStream: TStream; AFormat: TImageFormat = ifPNG; AQuality: Integer = 90);
    /// <summary><see cref="IImage.ConvertTo"/> 참조.</summary>
    procedure ConvertTo(AFormat: TImagePixelFormat);
    /// <summary><see cref="IImage.Resize"/> 참조.</summary>
    procedure Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter = rfBicubic);
    /// <summary><see cref="IImage.Rotate90"/> 참조.</summary>
    procedure Rotate90(AQuarterTurns: Integer = 1);
    /// <summary><see cref="IImage.FlipHorizontal"/> 참조.</summary>
    procedure FlipHorizontal;
    /// <summary><see cref="IImage.FlipVertical"/> 참조.</summary>
    procedure FlipVertical;
    /// <summary><see cref="IImage.Crop"/> 참조.</summary>
    procedure Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);
    /// <summary><see cref="IImage.ToGrayscale"/> 참조.</summary>
    procedure ToGrayscale;
    /// <summary><see cref="IImage.Invert"/> 참조.</summary>
    procedure Invert;
    /// <summary><see cref="IImage.AdjustBrightness"/> 참조.</summary>
    procedure AdjustBrightness(ADelta: Double);
    /// <summary><see cref="IImage.Lock"/> 참조.</summary>
    function  &Lock: TLockInfo;
    /// <summary><see cref="IImage.Unlock"/> 참조.</summary>
    procedure Unlock;
    /// <summary><see cref="IImage.Clone"/> 참조.</summary>
    function  Clone: IImage;
  end;

resourcestring
  SImageCreateBlankUnknownFormat = 'CreateBlank: 알 수 없는 픽셀 포맷';
  SImageFromPixelsUnknownFormat = 'FromPixels: 알 수 없는 픽셀 포맷';
  SImageNoWic = 'WIC 를 쓸 수 없습니다';
  SImageDecodeFailed = '이미지를 읽지 못했습니다';
  SImageEncodeFailed = '이미지를 저장하지 못했습니다';
  SImageFormatNotSupported = '이 형식으로는 저장할 수 없습니다';
  SImageEmpty = '이미지가 비어 있습니다';
  SImageLocked = '이미지가 잠겨 있습니다';
  SImageBadSize = '크기가 0 이하입니다';
  SImageBadRect = '잘라낼 영역이 이미지 밖입니다';

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.ActiveX,
  Winapi.Wincodec,
  System.Lang,
  Vcl.Wic;
{$ENDREGION}

{$REGION 'pixels'}

function BytesPerPixel(AFormat: TImagePixelFormat): Integer;
begin
  case AFormat of
    pfGray8:
      Result := 1;
    pfGrayA8:
      Result := 2;
    pfRGB8, pfBGR8:
      Result := 3;
    pfRGBA8, pfBGRA8:
      Result := 4;
  else
    Result := 0;
  end;
end;

procedure Fail(const AMessage: string);
begin
  raise EImageError.Create(-1, AMessage);
end;

{ ITU-R BT.601 }
function Luminance(ARed, AGreen, ABlue: Integer): Byte; inline;
begin
  Result := (ARed * 299 + AGreen * 587 + ABlue * 114 + 500) div 1000;
end;

procedure ReadPixel(AFormat: TImagePixelFormat; APixel: PByte; out ARed, AGreen, ABlue, AAlpha: Byte);
begin
  AAlpha := 255;
  case AFormat of
    pfGray8:
      begin
        ARed := APixel[0];
        AGreen := ARed;
        ABlue := ARed;
      end;
    pfGrayA8:
      begin
        ARed := APixel[0];
        AGreen := ARed;
        ABlue := ARed;
        AAlpha := APixel[1];
      end;
    pfRGB8, pfRGBA8:
      begin
        ARed := APixel[0];
        AGreen := APixel[1];
        ABlue := APixel[2];
        if AFormat = pfRGBA8 then
          AAlpha := APixel[3];
      end;
  else
    begin
      ABlue := APixel[0];
      AGreen := APixel[1];
      ARed := APixel[2];
      if AFormat = pfBGRA8 then
        AAlpha := APixel[3];
    end;
  end;
end;

procedure WritePixel(AFormat: TImagePixelFormat; APixel: PByte; ARed, AGreen, ABlue, AAlpha: Byte);
begin
  case AFormat of
    pfGray8:
      APixel[0] := Luminance(ARed, AGreen, ABlue);
    pfGrayA8:
      begin
        APixel[0] := Luminance(ARed, AGreen, ABlue);
        APixel[1] := AAlpha;
      end;
    pfRGB8, pfRGBA8:
      begin
        APixel[0] := ARed;
        APixel[1] := AGreen;
        APixel[2] := ABlue;
        if AFormat = pfRGBA8 then
          APixel[3] := AAlpha;
      end;
  else
    begin
      APixel[0] := ABlue;
      APixel[1] := AGreen;
      APixel[2] := ARed;
      if AFormat = pfBGRA8 then
        APixel[3] := AAlpha;
    end;
  end;
end;

{ APixels (AWidth x AHeight in AFrom) in AInto }
function Converted(const APixels: TBytes; AWidth, AHeight: Integer; AFrom, AInto: TImagePixelFormat): TBytes;
begin
  if AFrom = AInto then
    Exit(Copy(APixels));
  var FromSize := BytesPerPixel(AFrom);
  var IntoSize := BytesPerPixel(AInto);
  SetLength(Result, AWidth * AHeight * IntoSize);
  for var Index := 0 to AWidth * AHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(AFrom, @APixels[Index * FromSize], Red, Green, Blue, Alpha);
    WritePixel(AInto, @Result[Index * IntoSize], Red, Green, Blue, Alpha);
  end;
end;

{$ENDREGION}

{$REGION 'WIC'}

function Factory: IWICImagingFactory;
begin
  Result := TWic.Factory;
  if Result = nil then
    Fail(SRes(@SImageNoWic));
end;

{ the first frame of ADecoder as 8-bit straight BGRA rows }
procedure DecodeFrame(const ADecoder: IWICBitmapDecoder; out AWidth, AHeight: Integer; out APixels: TBytes);
begin
  var Frame: IWICBitmapFrameDecode;
  var Converter: IWICFormatConverter;
  if (ADecoder = nil) or (ADecoder.GetFrame(0, Frame) <> S_OK) or
    (Factory.CreateFormatConverter(Converter) <> S_OK) or
    (Converter.Initialize(TWic.Upright(Frame, TWic.OrientationOf(Frame)), GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nil, 0.0,
      WICBitmapPaletteTypeCustom) <> S_OK) then
    Fail(SRes(@SImageDecodeFailed));
  var FrameWidth, FrameHeight: Cardinal;
  if (Converter.GetSize(FrameWidth, FrameHeight) <> S_OK) or (FrameWidth = 0) or (FrameHeight = 0) then
    Fail(SRes(@SImageDecodeFailed));
  AWidth := FrameWidth;
  AHeight := FrameHeight;
  SetLength(APixels, AWidth * AHeight * 4);
  if Converter.CopyPixels(nil, AWidth * 4, Length(APixels), @APixels[0]) <> S_OK then
    Fail(SRes(@SImageDecodeFailed));
end;

{ the pixels (8-bit straight BGRA) as a WIC bitmap: a copy, the WIC bitmap owns it }
function WicBitmap(AWidth, AHeight: Integer; const APixels: TBytes): IWICBitmap;
begin
  if Factory.CreateBitmapFromMemory(AWidth, AHeight, GUID_WICPixelFormat32bppBGRA, AWidth * 4, Length(APixels),
    @APixels[0], Result) <> S_OK then
    Fail(SRes(@SImageEncodeFailed));
end;

{ the container WIC writes AFormat in; False for the formats WIC has no encoder for }
function ContainerOf(AFormat: TImageFormat; out AContainer: TGUID): Boolean;
begin
  Result := True;
  case AFormat of
    ifJPEG:
      AContainer := GUID_ContainerFormatJpeg;
    ifPNG:
      AContainer := GUID_ContainerFormatPng;
    ifBMP:
      AContainer := GUID_ContainerFormatBmp;
    ifTIFF:
      AContainer := GUID_ContainerFormatTiff;
    ifGIF:
      AContainer := GUID_ContainerFormatGif;
    ifWebP:
      AContainer := GUID_ContainerFormatWebp;
    ifHEIF:
      AContainer := GUID_ContainerFormatHeif;
    ifJXL:
      AContainer := GUID_ContainerFormatJpegXL;
  else
    Result := False;
  end;
end;

function FormatOfFileName(const AFileName: string): TImageFormat;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if (Extension = '.jpg') or (Extension = '.jpeg') or (Extension = '.jpe') then
    Result := ifJPEG
  else if (Extension = '.bmp') or (Extension = '.dib') then
    Result := ifBMP
  else if (Extension = '.tif') or (Extension = '.tiff') then
    Result := ifTIFF
  else if Extension = '.gif' then
    Result := ifGIF
  else if Extension = '.webp' then
    Result := ifWebP
  else if (Extension = '.heic') or (Extension = '.heif') then
    Result := ifHEIF
  else if Extension = '.avif' then
    Result := ifAVIF
  else if Extension = '.jxl' then
    Result := ifJXL
  else
    Result := ifPNG;
end;

function IsIndexed(const AFormat: TGUID): Boolean;
begin
  Result := IsEqualGUID(AFormat, GUID_WICPixelFormat1bppIndexed) or IsEqualGUID(AFormat, GUID_WICPixelFormat2bppIndexed) or
    IsEqualGUID(AFormat, GUID_WICPixelFormat4bppIndexed) or IsEqualGUID(AFormat, GUID_WICPixelFormat8bppIndexed);
end;

{$ENDREGION}

{ TImageData }

{$REGION 'TImageData'}

constructor TImageData.Create;
begin
  inherited Create;
  FFormat := pfBGRA8;
end;

destructor TImageData.Destroy;
begin
  FPixels := nil;
  inherited;
end;

function TImageData.Stride: Integer;
begin
  Result := FWidth * BytesPerPixel(FFormat);
end;

procedure TImageData.CheckUnlocked;
begin
  if FLocked then
    Fail(SRes(@SImageLocked));
end;

procedure TImageData.CheckNotEmpty;
begin
  CheckUnlocked;
  if GetIsEmpty then
    Fail(SRes(@SImageEmpty));
end;

procedure TImageData.Assign(AWidth, AHeight: Integer; AFormat: TImagePixelFormat; const APixels: TBytes);
begin
  FWidth := AWidth;
  FHeight := AHeight;
  FFormat := AFormat;
  FPixels := APixels;
end;

function TImageData.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TImageData.GetHeight: Integer;
begin
  Result := FHeight;
end;

function TImageData.GetPixelFormat: TImagePixelFormat;
begin
  Result := FFormat;
end;

function TImageData.GetIsEmpty: Boolean;
begin
  Result := (FWidth <= 0) or (FHeight <= 0);
end;

function TImageData.GetInfo: TImageDataInfo;
begin
  Result.Width := FWidth;
  Result.Height := FHeight;
  Result.Stride := Stride;
  Result.Format := FFormat;
  Result.Premultiplied := False;
end;

function TImageData.GetHandle: TImageHandle;
begin
  Result := nil;
end;

procedure TImageData.LoadFromFile(const AFileName: string);
begin
  CheckUnlocked;
  var Decoder: IWICBitmapDecoder;
  if Factory.CreateDecoderFromFilename(PWideChar(AFileName), GUID_NULL, GENERIC_READ, WICDecodeMetadataCacheOnLoad,
    Decoder) <> S_OK then
    Fail(SRes(@SImageDecodeFailed) + ': ' + AFileName);
  var Width, Height: Integer;
  var Pixels: TBytes;
  DecodeFrame(Decoder, Width, Height, Pixels);
  Assign(Width, Height, pfBGRA8, Pixels);
end;

procedure TImageData.LoadFromStream(AStream: TStream);
begin
  CheckUnlocked;
  { the stream is the caller's (soReference) }
  var Adapter := TStreamAdapter.Create(AStream, soReference) as IStream;
  var Decoder: IWICBitmapDecoder;
  if Factory.CreateDecoderFromStream(Adapter, GUID_NULL, WICDecodeMetadataCacheOnLoad, Decoder) <> S_OK then
    Fail(SRes(@SImageDecodeFailed));
  var Width, Height: Integer;
  var Pixels: TBytes;
  DecodeFrame(Decoder, Width, Height, Pixels);
  Assign(Width, Height, pfBGRA8, Pixels);
end;

procedure TImageData.LoadFromBytes(const ABytes: TBytes);
begin
  if Length(ABytes) = 0 then
    Fail(SRes(@SImageDecodeFailed));
  var Stream := TBytesStream.Create(ABytes);
  try
    LoadFromStream(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TImageData.Encode(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
begin
  CheckNotEmpty;
  var Container: TGUID;
  if not ContainerOf(AFormat, Container) then
    Fail(SRes(@SImageFormatNotSupported));
  var Wic := Factory;
  var Encoder: IWICBitmapEncoder;
  if Wic.CreateEncoder(Container, GUID_NULL, Encoder) <> S_OK then
    Fail(SRes(@SImageFormatNotSupported));
  var Adapter := TStreamAdapter.Create(AStream, soReference) as IStream;
  var Frame: IWICBitmapFrameEncode;
  var Options: IPropertyBag2;
  if (Encoder.Initialize(Adapter, WICBitmapEncoderNoCache) <> S_OK) or
    (Encoder.CreateNewFrame(Frame, Options) <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
  { the quality before the frame's Initialize: after it, it is ignored }
  if (AFormat in [ifJPEG, ifHEIF, ifWebP, ifJXL]) and (Options <> nil) then
  begin
    var Name: TPropBag2;
    FillChar(Name, SizeOf(Name), 0);
    Name.dwType := 1;   { PROPBAG2_TYPE_DATA }
    Name.vt := VT_R4;
    Name.pstrName := PWideChar('ImageQuality');
    { VT_R4 set by hand: a Single put into a variant becomes a Double, which the encoder does not take - it went on with
      its own quality }
    var Value: OleVariant;
    TVarData(Value).VType := varSingle;
    TVarData(Value).VSingle := EnsureRange(AQuality, 0, 100) / 100;
    if Options.Write(1, @Name, @Value) <> S_OK then
      Fail(SRes(@SImageEncodeFailed));
  end;
  var Bgra := Converted(FPixels, FWidth, FHeight, FFormat, pfBGRA8);
  var Source := WicBitmap(FWidth, FHeight, Bgra);
  var PixelFormat := GUID_WICPixelFormat32bppBGRA;
  if (Frame.Initialize(Options) <> S_OK) or (Frame.SetSize(FWidth, FHeight) <> S_OK) or
    (Frame.SetPixelFormat(PixelFormat) <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
  { the encoder takes the nearest it has (JPEG 24 bits, GIF 8-bit indexed): converted to it }
  var Written: HRESULT;
  if IsEqualGUID(PixelFormat, GUID_WICPixelFormat32bppBGRA) then
    Written := Frame.WritePixels(FHeight, FWidth * 4, Length(Bgra), @Bgra[0])
  else
  begin
    var Palette: IWICPalette := nil;
    var Converter: IWICFormatConverter;
    if IsIndexed(PixelFormat) and ((Wic.CreatePalette(Palette) <> S_OK) or
      (Palette.InitializeFromBitmap(Source, 256, True) <> S_OK) or (Frame.SetPalette(Palette) <> S_OK)) then
      Fail(SRes(@SImageEncodeFailed));
    if (Wic.CreateFormatConverter(Converter) <> S_OK) or (Converter.Initialize(Source, PixelFormat,
      WICBitmapDitherTypeNone, Palette, 0, WICBitmapPaletteTypeCustom) <> S_OK) then
      Fail(SRes(@SImageEncodeFailed));
    Written := Frame.WriteSource(Converter, nil);
  end;
  if (Written <> S_OK) or (Frame.Commit <> S_OK) or (Encoder.Commit <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
end;

procedure TImageData.SaveToFile(const AFileName: string; AFormat: TImageFormat; AQuality: Integer);
begin
  CheckNotEmpty;
  var Format := if AFormat = ifAuto then FormatOfFileName(AFileName) else AFormat;
  { in memory first: a failed encode leaves no half-written file }
  var Encoded := TMemoryStream.Create;
  try
    Encode(Encoded, Format, AQuality);
    Encoded.SaveToFile(AFileName);
  finally
    Encoded.Free;
  end;
end;

procedure TImageData.SaveToStream(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
begin
  Encode(AStream, if AFormat = ifAuto then ifPNG else AFormat, AQuality);
end;

procedure TImageData.ConvertTo(AFormat: TImagePixelFormat);
begin
  CheckUnlocked;
  if BytesPerPixel(AFormat) = 0 then
    Fail(SRes(@SImageFromPixelsUnknownFormat));
  FPixels := Converted(FPixels, FWidth, FHeight, FFormat, AFormat);
  FFormat := AFormat;
end;

procedure TImageData.Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter);
begin
  CheckNotEmpty;
  if (ANewWidth <= 0) or (ANewHeight <= 0) then
    Fail(SRes(@SImageBadSize));
  if (ANewWidth = FWidth) and (ANewHeight = FHeight) then
    Exit;
  var Mode: WICBitmapInterpolationMode;
  case AFilter of
    rfNearest:
      Mode := WICBitmapInterpolationModeNearestNeighbor;
    rfBilinear, rfTriangle:
      Mode := WICBitmapInterpolationModeLinear;
    rfBox:
      Mode := WICBitmapInterpolationModeFant;
  else
    { the cubic and windowed-sinc kernels (Lanczos, Mitchell ...): WIC's best }
    Mode := WICBitmapInterpolationModeHighQualityCubic;
  end;
  var Original := FFormat;
  var Scaler: IWICBitmapScaler;
  if (Factory.CreateBitmapScaler(Scaler) <> S_OK) or (Scaler.Initialize(WicBitmap(FWidth, FHeight,
    Converted(FPixels, FWidth, FHeight, FFormat, pfBGRA8)), ANewWidth, ANewHeight, Mode) <> S_OK) then
    Fail(SRes(@SImageBadSize));
  var Scaled: TBytes;
  SetLength(Scaled, ANewWidth * ANewHeight * 4);
  if Scaler.CopyPixels(nil, ANewWidth * 4, Length(Scaled), @Scaled[0]) <> S_OK then
    Fail(SRes(@SImageBadSize));
  Assign(ANewWidth, ANewHeight, pfBGRA8, Scaled);
  ConvertTo(Original);
end;

procedure TImageData.Rotate90(AQuarterTurns: Integer);
begin
  CheckUnlocked;
  var Turns := ((AQuarterTurns mod 4) + 4) mod 4;
  if (Turns = 0) or GetIsEmpty then
    Exit;
  var Size := BytesPerPixel(FFormat);
  var NewWidth := if Odd(Turns) then FHeight else FWidth;
  var NewHeight := if Odd(Turns) then FWidth else FHeight;
  var Rotated: TBytes;
  SetLength(Rotated, Length(FPixels));
  for var Y := 0 to FHeight - 1 do
    for var X := 0 to FWidth - 1 do
    begin
      { clockwise: (X, Y) to (H-1-Y, X); twice, (W-1-X, H-1-Y); three times, (Y, W-1-X) }
      var ToX, ToY: Integer;
      case Turns of
        1:
          begin
            ToX := FHeight - 1 - Y;
            ToY := X;
          end;
        2:
          begin
            ToX := FWidth - 1 - X;
            ToY := FHeight - 1 - Y;
          end;
      else
        begin
          ToX := Y;
          ToY := FWidth - 1 - X;
        end;
      end;
      Move(FPixels[(Y * FWidth + X) * Size], Rotated[(ToY * NewWidth + ToX) * Size], Size);
    end;
  Assign(NewWidth, NewHeight, FFormat, Rotated);
end;

procedure TImageData.FlipHorizontal;
begin
  CheckUnlocked;
  var Size := BytesPerPixel(FFormat);
  var Pixel: array[0..3] of Byte;
  for var Y := 0 to FHeight - 1 do
    for var X := 0 to FWidth div 2 - 1 do
    begin
      var Left := (Y * FWidth + X) * Size;
      var Right := (Y * FWidth + FWidth - 1 - X) * Size;
      Move(FPixels[Left], Pixel, Size);
      Move(FPixels[Right], FPixels[Left], Size);
      Move(Pixel, FPixels[Right], Size);
    end;
end;

procedure TImageData.FlipVertical;
begin
  CheckUnlocked;
  var RowSize := Stride;
  var Row: TBytes;
  SetLength(Row, RowSize);
  for var Y := 0 to FHeight div 2 - 1 do
  begin
    var Top := Y * RowSize;
    var Bottom := (FHeight - 1 - Y) * RowSize;
    Move(FPixels[Top], Row[0], RowSize);
    Move(FPixels[Bottom], FPixels[Top], RowSize);
    Move(Row[0], FPixels[Bottom], RowSize);
  end;
end;

procedure TImageData.Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);
begin
  CheckNotEmpty;
  if (AX < 0) or (AY < 0) or (AWidth = 0) or (AHeight = 0) or (Int64(AX) + AWidth > FWidth) or
    (Int64(AY) + AHeight > FHeight) then
    Fail(SRes(@SImageBadRect));
  var Size := BytesPerPixel(FFormat);
  var Cropped: TBytes;
  SetLength(Cropped, Integer(AWidth) * Integer(AHeight) * Size);
  for var Y := 0 to Integer(AHeight) - 1 do
    Move(FPixels[((AY + Y) * FWidth + AX) * Size], Cropped[Y * Integer(AWidth) * Size], Integer(AWidth) * Size);
  Assign(AWidth, AHeight, FFormat, Cropped);
end;

procedure TImageData.ToGrayscale;
begin
  CheckUnlocked;
  if FFormat in [pfGray8, pfGrayA8] then
    Exit;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    var Gray := Luminance(Red, Green, Blue);
    WritePixel(FFormat, @FPixels[Index * Size], Gray, Gray, Gray, Alpha);
  end;
end;

procedure TImageData.Invert;
begin
  CheckUnlocked;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    WritePixel(FFormat, @FPixels[Index * Size], 255 - Red, 255 - Green, 255 - Blue, Alpha);
  end;
end;

procedure TImageData.AdjustBrightness(ADelta: Double);
begin
  CheckUnlocked;
  var Delta := Round(EnsureRange(ADelta, -1.0, 1.0) * 255);
  if Delta = 0 then
    Exit;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    WritePixel(FFormat, @FPixels[Index * Size], EnsureRange(Red + Delta, 0, 255), EnsureRange(Green + Delta, 0, 255),
      EnsureRange(Blue + Delta, 0, 255), Alpha);
  end;
end;

function TImageData.Lock: TLockInfo;
begin
  CheckNotEmpty;
  FLocked := True;
  Result.Pixels := @FPixels[0];
  Result.Stride := Stride;
  Result.Width := FWidth;
  Result.Height := FHeight;
  Result.Format := FFormat;
end;

procedure TImageData.Unlock;
begin
  FLocked := False;
end;

function TImageData.Clone: IImage;
begin
  var Copied := TImageData.Create;
  Result := Copied;
  Copied.Assign(FWidth, FHeight, FFormat, Copy(FPixels));
end;

class function TImageData.FromFile(const AFileName: string): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromFile(AFileName);
end;

class function TImageData.FromStream(AStream: TStream): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromStream(AStream);
end;

class function TImageData.FromBytes(const ABytes: TBytes): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromBytes(ABytes);
end;

class function TImageData.CreateBlank(AWidth, AHeight: Integer; AFormat: TImagePixelFormat): IImage;
begin
  if BytesPerPixel(AFormat) = 0 then
    Fail(SRes(@SImageCreateBlankUnknownFormat));
  if (AWidth <= 0) or (AHeight <= 0) then
    Fail(SRes(@SImageBadSize));
  var Image := TImageData.Create;
  Result := Image;
  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight * BytesPerPixel(AFormat));
  FillChar(Pixels[0], Length(Pixels), 0);
  Image.Assign(AWidth, AHeight, AFormat, Pixels);
end;

class function TImageData.FromPixels(AData: PByte; AWidth, AHeight, AStride: Integer; AFormat: TImagePixelFormat): IImage;
begin
  var Size := BytesPerPixel(AFormat);
  if Size = 0 then
    Fail(SRes(@SImageFromPixelsUnknownFormat));
  if (AData = nil) or (AWidth <= 0) or (AHeight <= 0) or (AStride < AWidth * Size) then
    Fail(SRes(@SImageBadSize));
  var Image := TImageData.Create;
  Result := Image;
  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight * Size);
  for var Y := 0 to AHeight - 1 do
    Move((AData + NativeInt(Y) * AStride)^, Pixels[Y * AWidth * Size], AWidth * Size);
  Image.Assign(AWidth, AHeight, AFormat, Pixels);
end;

class function TImageData.VersionString: string;
begin
  Result := 'WIC';
end;

{$ENDREGION}

var
  ImageResStrings: array[0..9] of TResStringItem;

initialization
  ImageResStrings[0].Res := @SImageCreateBlankUnknownFormat; ImageResStrings[0].Name := 'SImageCreateBlankUnknownFormat';
  ImageResStrings[1].Res := @SImageFromPixelsUnknownFormat; ImageResStrings[1].Name := 'SImageFromPixelsUnknownFormat';
  ImageResStrings[2].Res := @SImageNoWic; ImageResStrings[2].Name := 'SImageNoWic';
  ImageResStrings[3].Res := @SImageDecodeFailed; ImageResStrings[3].Name := 'SImageDecodeFailed';
  ImageResStrings[4].Res := @SImageEncodeFailed; ImageResStrings[4].Name := 'SImageEncodeFailed';
  ImageResStrings[5].Res := @SImageFormatNotSupported; ImageResStrings[5].Name := 'SImageFormatNotSupported';
  ImageResStrings[6].Res := @SImageEmpty; ImageResStrings[6].Name := 'SImageEmpty';
  ImageResStrings[7].Res := @SImageLocked; ImageResStrings[7].Name := 'SImageLocked';
  ImageResStrings[8].Res := @SImageBadSize; ImageResStrings[8].Name := 'SImageBadSize';
  ImageResStrings[9].Res := @SImageBadRect; ImageResStrings[9].Name := 'SImageBadRect';
  RegisterLangStrings('Vcl.Image', ImageResStrings);

finalization
  UnregisterLangStrings(ImageResStrings);

end.
