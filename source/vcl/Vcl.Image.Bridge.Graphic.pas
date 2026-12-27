unit Vcl.Image.Bridge.Graphic;

(*
  TImageGraphic — TGraphic 서브클래스
  TPicture.RegisterFileFormat에 등록되어 VCL TImage/TPicture에서
  코드 변경 없이 Vcl.Image 디코딩 사용
*)

interface

uses
  System.Classes,
  System.SysUtils,
  System.Types,

  Winapi.Windows,
  Vcl.Graphics,
  Vcl.Image,
  Vcl.Image.Types,
  Vcl.Image.Bridge;

type
  /// <summary>Vcl.Image 를 <c>TGraphic</c> 으로 감싼다. <c>TPicture</c> 에 파일 형식으로 등록해 VCL 컨트롤이 그대로 쓴다.</summary>
  TImageGraphic = class(TGraphic)
  strict private
    FBitmap: TBitmap;     // 캔버스 출력용 캐시
    FBitmapValid: Boolean;
    FTransparencyKnown: Boolean;
    FSeenThrough: Boolean;   // FTransparencyKnown 일 때만 뜻이 있다
    FImage: IImage;

    procedure EnsureBitmap;
    function  GetImage: IImage;
    procedure InvalidateBitmap;
  protected
    function  GetEmpty: Boolean; override;
    /// <summary>다 가리지 않는 점이 하나라도 있는가. 그림이 정하는 것이라 바꿀 수 없다.</summary>
    function  GetTransparent: Boolean; override;
    procedure SetTransparent(AValue: Boolean); override;
    function  GetHeight: Integer; override;
    function  GetWidth: Integer; override;
    procedure SetHeight(Value: Integer); override;
    procedure SetWidth(Value: Integer); override;
  public
    constructor Create; override;
    destructor Destroy; override;

    /// <summary><c>ARect</c> 에 맞춰 그린다 — 델파이의 <c>TPngImage.Draw</c> 처럼 직접 부를 수 있다.</summary>
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;

    /// <summary>스트림 머리 바이트로 JPEG·PNG·BMP·GIF 인지 본다. 스트림 위치는 그대로 둔다.</summary>
    class function CanLoadFromStream(Stream: TStream): Boolean; override;

    procedure Assign(Source: TPersistent); override;
    procedure AssignTo(Dest: TPersistent); override;
    /// <summary>스트림에서 Vcl.Image 를 읽어 그림을 바꾼다.</summary>
    procedure LoadFromStream(Stream: TStream); override;
    /// <summary>그림을 PNG 로 인코딩해 스트림에 쓴다. 빈 그림이면 아무것도 쓰지 않는다.</summary>
    /// <remarks>주의: Vcl.Image 에 스트림 인코더가 없어 TEMP 폴더의 임시 PNG 를 거쳐 복사한다. 형식은 항상 PNG 다.</remarks>
    procedure SaveToStream(Stream: TStream); override;
    /// <summary>
    ///   모듈의 <c>RT_RCDATA</c> 자원에서 읽는다 — 델파이 <c>TPngImage</c> 의 것. 형식은 스트림에서처럼 알아본다.
    /// </summary>
    /// <param name="Instance">자원이 든 모듈. 패키지 안에서도 <c>HInstance</c> 는 실행 파일이다 — 패키지의 자원은
    ///   <c>FindClassHInstance(ClassType)</c> 을 준다.</param>
    /// <remarks>자원이 없으면 그 이름을 말하는 <c>EResNotFound</c>. 있던 그림은 그대로다.</remarks>
    procedure LoadFromResourceName(Instance: THandle; const Name: string);
    procedure LoadFromResourceID(Instance: THandle; ResID: Integer);
    /// <summary>파일을 Vcl.Image 로 열어 그림을 바꾼다.</summary>
    procedure LoadFromFile(const Filename: string); override;
    /// <summary>확장자로 형식을 고른다(jpg·png·bmp·tga). 그 밖의 확장자는 자동 판별에 맡긴다. 빈 그림이면 아무것도 쓰지 않는다.</summary>
    procedure SaveToFile(const Filename: string); override;
    /// <summary>클립보드 읽기는 지원하지 않는다. 호출해도 아무 일도 하지 않는다.</summary>
    /// <remarks>주의: 예외 없이 무시된다. 클립보드를 쓰려면 <c>TBitmap</c> 을 쓴다.</remarks>
    procedure LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE); override;
    /// <summary>클립보드 쓰기는 지원하지 않는다. 호출해도 아무 일도 하지 않는다.</summary>
    /// <remarks>주의: 예외 없이 무시된다. 클립보드를 쓰려면 <c>TBitmap</c> 을 쓴다.</remarks>
    procedure SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE); override;

    /// <summary>현재 그림의 <c>IImage</c> 핸들. 그림을 읽지 않았으면 nil 이다.</summary>
    property Image: IImage read GetImage;
  end;

implementation

{ TImageGraphic }

constructor TImageGraphic.Create;
begin
  inherited Create;

  FBitmap := TBitmap.Create;
  FBitmap.PixelFormat := pf32bit;
  FBitmapValid := False;
end;

destructor TImageGraphic.Destroy;
begin
  FreeAndNil(FBitmap);
  FImage := nil;

  inherited;
end;

procedure TImageGraphic.InvalidateBitmap;
begin
  FTransparencyKnown := False;
  FBitmapValid := False;
end;

procedure TImageGraphic.EnsureBitmap;
begin
  if FBitmapValid then
    Exit;

  if (FImage = nil) or FImage.IsEmpty then
  begin
    FBitmap.SetSize(0, 0);
    FBitmapValid := True;
    Exit;
  end;

  TImageBitmapBridge.CopyToBitmap(FImage, FBitmap);
  FBitmapValid := True;
end;

function TImageGraphic.GetImage: IImage;
begin
  Result := FImage;
end;

procedure TImageGraphic.Draw(ACanvas: TCanvas; const ARect: TRect);
begin
  EnsureBitmap;
  if (FBitmap.Width > 0) and (FBitmap.Height > 0) then
    ACanvas.StretchDraw(ARect, FBitmap);
end;

function TImageGraphic.GetTransparent: Boolean;
begin
  { 형식으로는 모른다: 그리려고 BGRA 로 바꾼 그림은 JPEG 도 알파 자리가 있다 }
  if not FTransparencyKnown then
  begin
    EnsureBitmap;
    FSeenThrough := False;
    for var LRow := 0 to FBitmap.Height - 1 do
    begin
      var LPoint := PByte(FBitmap.ScanLine[LRow]) + 3;
      for var LColumn := 0 to FBitmap.Width - 1 do
      begin
        if LPoint[LColumn * 4] < 255 then
        begin
          FSeenThrough := True;
          Break;
        end;
      end;
      if FSeenThrough then
        Break;
    end;
    FTransparencyKnown := True;
  end;
  Result := FSeenThrough;
end;

procedure TImageGraphic.SetTransparent(AValue: Boolean);
begin
end;

function TImageGraphic.GetEmpty: Boolean;
begin
  Result := (FImage = nil) or FImage.IsEmpty;
end;

function TImageGraphic.GetWidth: Integer;
begin
  if (FImage = nil) or FImage.IsEmpty then
    Result := 0
  else
    Result := FImage.Width;
end;

function TImageGraphic.GetHeight: Integer;
begin
  if (FImage = nil) or FImage.IsEmpty then
    Result := 0
  else
    Result := FImage.Height;
end;

procedure TImageGraphic.SetWidth(Value: Integer);
begin
  // SCImage는 임의 캔버스 크기 변경 미지원 (편집기에서 처리). 무시
end;

procedure TImageGraphic.SetHeight(Value: Integer);
begin
  // 동일
end;

procedure TImageGraphic.Assign(Source: TPersistent);
var
  LBmp: TBitmap;
  LSrcGraphic: TImageGraphic;
begin
  if Source = nil then
  begin
    FImage := nil;
    InvalidateBitmap;
    Changed(Self);
    Exit;
  end;

  if Source is TImageGraphic then
  begin
    LSrcGraphic := TImageGraphic(Source);
    if LSrcGraphic.FImage <> nil then
      FImage := LSrcGraphic.FImage.Clone
    else
      FImage := nil;

    InvalidateBitmap;
    Changed(Self);
    Exit;
  end;

  if Source is TBitmap then
  begin
    // TBitmap → IImage: 임시 BMP로 직렬화 후 디코드
    LBmp := TBitmap(Source);
    if (LBmp.Width = 0) or (LBmp.Height = 0) then
      Exit;

    var LStream := TMemoryStream.Create;
    try
      LBmp.SaveToStream(LStream);
      LStream.Position := 0;
      FImage := TImageData.Create;
      (FImage as IImage).LoadFromStream(LStream);
    finally
      LStream.Free;
    end;

    InvalidateBitmap;
    Changed(Self);

    Exit;
  end;

  inherited Assign(Source);
end;

procedure TImageGraphic.AssignTo(Dest: TPersistent);
begin
  if Dest is TBitmap then
  begin
    EnsureBitmap;
    TBitmap(Dest).Assign(FBitmap);
    Exit;
  end;

  if Dest is TImageGraphic then
  begin
    Dest.Assign(Self);
    Exit;
  end;

  inherited AssignTo(Dest);
end;

procedure TImageGraphic.LoadFromStream(Stream: TStream);
begin
  FImage := TImageData.Create;
  (FImage as IImage).LoadFromStream(Stream);
  InvalidateBitmap;
  Changed(Self);
end;

procedure TImageGraphic.LoadFromResourceName(Instance: THandle; const Name: string);
begin
  var Resource := TResourceStream.Create(Instance, Name, PChar(NativeUInt(10)) { RT_RCDATA });
  try
    LoadFromStream(Resource);
  finally
    Resource.Free;
  end;
end;

procedure TImageGraphic.LoadFromResourceID(Instance: THandle; ResID: Integer);
begin
  var Resource := TResourceStream.CreateFromID(Instance, ResID, PChar(NativeUInt(10)) { RT_RCDATA });
  try
    LoadFromStream(Resource);
  finally
    Resource.Free;
  end;
end;

procedure TImageGraphic.SaveToStream(Stream: TStream);
begin
  if (FImage = nil) or FImage.IsEmpty then
    Exit;

  // SCImage는 스트림 인코딩이 아직 없으므로 임시 파일 경유
  var LTempFile := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'scimage_' + IntToStr(GetTickCount) + '.png';
  try
    var LFmt := ifPNG;
    FImage.SaveToFile(LTempFile, LFmt, 90);

    var LFs := TFileStream.Create(LTempFile, fmOpenRead);
    try
      Stream.CopyFrom(LFs, LFs.Size);
    finally
      LFs.Free;
    end;
  finally
    if FileExists(LTempFile) then
      System.SysUtils.DeleteFile(LTempFile);
  end;
end;

procedure TImageGraphic.LoadFromFile(const Filename: string);
begin
  FImage := TImageData.FromFile(Filename);
  InvalidateBitmap;
  Changed(Self);
end;

procedure TImageGraphic.SaveToFile(const Filename: string);
begin
  if (FImage = nil) or FImage.IsEmpty then
    Exit;

  var LExt := LowerCase(ExtractFileExt(Filename));
  var LFmt: TImageFormat;
  if (LExt = '.jpg') or (LExt = '.jpeg') then
    LFmt := ifJPEG
  else
  if LExt = '.png' then
    LFmt := ifPNG
  else
  if LExt = '.bmp' then
    LFmt := ifBMP
  else
  if LExt = '.tga' then
    LFmt := ifTGA
  else
    LFmt := ifAuto;

  FImage.SaveToFile(Filename, LFmt, 90);
end;

procedure TImageGraphic.LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE);
begin
  // 미구현 (TBitmap 클립보드 사용 권장)
end;

procedure TImageGraphic.SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE);
begin
  // 미구현
end;

class function TImageGraphic.CanLoadFromStream(Stream: TStream): Boolean;
var
  LMagic: array[0..7] of Byte;
  LPos: Int64;
  LRead: Integer;
begin
  Result := False;

  LPos := Stream.Position;
  try
    LRead := Stream.Read(LMagic, SizeOf(LMagic));
    if LRead < 4 then
      Exit;

    // JPEG: FF D8 FF
    if (LMagic[0] = $FF) and (LMagic[1] = $D8) and (LMagic[2] = $FF) then
      Exit(True);

    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (LMagic[0] = $89) and (LMagic[1] = $50) and (LMagic[2] = $4E) and (LMagic[3] = $47) then
      Exit(True);

    // 주의: BMP(42 4D)는 받지 않는다 — TBitmap 의 것이다. 받으면 TPicture.LoadFromStream 이 BMP 를 이 클래스로 읽고,
    //   그 뒤 Picture.Bitmap 을 부르는 순간 형식이 바뀌며 그림이 비워진다(Registrar 가 'bmp' 확장자를 등록하지 않는
    //   것과 같은 이유).

    // GIF: GIF8
    if (LMagic[0] = $47) and (LMagic[1] = $49) and (LMagic[2] = $46) and (LMagic[3] = $38) then
      Exit(True);
  finally
    Stream.Position := LPos;
  end;
end;

end.
