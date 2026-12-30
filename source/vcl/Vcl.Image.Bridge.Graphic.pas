unit Vcl.Image.Bridge.Graphic;

(*
  TImageGraphic: a TGraphic subclass
  Registered with TPicture.RegisterFileFormat so that VCL TImage/TPicture
  use Vcl.Image decoding without code changes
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
  /// <summary>Wraps Vcl.Image as a <c>TGraphic</c>. Registered as a file format with <c>TPicture</c> so VCL controls use it as is.</summary>
  TImageGraphic = class(TGraphic)
  strict private
    FBitmap: TBitmap;     // cache for canvas output
    FBitmapValid: Boolean;
    FTransparencyKnown: Boolean;
    FSeenThrough: Boolean;   // meaningful only when FTransparencyKnown
    FImage: IImage;

    procedure EnsureBitmap;
    function  GetImage: IImage;
    procedure InvalidateBitmap;
  protected
    function  GetEmpty: Boolean; override;
    /// <summary>Whether there is even one pixel that does not fully cover. Determined by the picture, so it cannot be changed.</summary>
    function  GetTransparent: Boolean; override;
    procedure SetTransparent(AValue: Boolean); override;
    function  GetHeight: Integer; override;
    function  GetWidth: Integer; override;
    procedure SetHeight(Value: Integer); override;
    procedure SetWidth(Value: Integer); override;
  public
    constructor Create; override;
    destructor Destroy; override;

    /// <summary>Draws to fit <c>ARect</c>: can be called directly like Delphi's <c>TPngImage.Draw</c>.</summary>
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;

    /// <summary>Looks at the stream's header bytes to see if it is JPEG, PNG, BMP or GIF. The stream position is left as is.</summary>
    class function CanLoadFromStream(Stream: TStream): Boolean; override;

    procedure Assign(Source: TPersistent); override;
    procedure AssignTo(Dest: TPersistent); override;
    /// <summary>Reads Vcl.Image from the stream and replaces the picture.</summary>
    procedure LoadFromStream(Stream: TStream); override;
    /// <summary>Encodes the picture as PNG and writes it to the stream. Writes nothing for an empty picture.</summary>
    /// <remarks>Warning: Vcl.Image has no stream encoder, so it copies through a temporary PNG in the TEMP folder. The format is always PNG.</remarks>
    procedure SaveToStream(Stream: TStream); override;
    /// <summary>
    ///   Reads from an <c>RT_RCDATA</c> resource of a module: that of Delphi's <c>TPngImage</c>. The format is detected as from a stream.
    /// </summary>
    /// <param name="Instance">Module holding the resource. <c>HInstance</c> is the module of the calling unit (the package if in one),
    ///   <c>MainInstance</c> is the executable.</param>
    /// <remarks>If there is no resource, <c>EResNotFound</c> naming it. The existing picture stays as is.</remarks>
    procedure LoadFromResourceName(Instance: THandle; const Name: string);
    procedure LoadFromResourceID(Instance: THandle; ResID: Integer);
    /// <summary>Opens a file with Vcl.Image and replaces the picture.</summary>
    procedure LoadFromFile(const Filename: string); override;
    /// <summary>Picks the format by extension (jpg, png, bmp, tga). Other extensions are left to auto-detection. Writes nothing for an empty picture.</summary>
    procedure SaveToFile(const Filename: string); override;
    /// <summary>Reading from the clipboard is not supported. Calling it does nothing.</summary>
    /// <remarks>Warning: ignored without an exception. Use <c>TBitmap</c> for the clipboard.</remarks>
    procedure LoadFromClipboardFormat(AFormat: Word; AData: THandle; APalette: HPALETTE); override;
    /// <summary>Writing to the clipboard is not supported. Calling it does nothing.</summary>
    /// <remarks>Warning: ignored without an exception. Use <c>TBitmap</c> for the clipboard.</remarks>
    procedure SaveToClipboardFormat(var AFormat: Word; var AData: THandle; var APalette: HPALETTE); override;

    /// <summary><c>IImage</c> handle of the current picture. nil if no picture has been read.</summary>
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
