unit DelphiMetafile;

{ Delphi's TMetafile and TMetafileCanvas for a converted project: Windows' enhanced metafiles, and old ones with a
  placeable header read as such. lumi migrate puts the unit into the project; it is the project's from then on. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, Vcl.Graphics;

type
  TMetafile = class(TGraphic)
  private
    FHandle: HENHMETAFILE;
    { in pixels of the screen; 0: what the file says }
    FWidth, FHeight: Integer;
    FEnhanced: Boolean;
    function ReadHeader(out AHeader: ENHMETAHEADER): Boolean;
    procedure SetHandle(AValue: HENHMETAFILE);
    function GetMMWidth: Integer;
    function GetMMHeight: Integer;
  protected
    function GetEmpty: Boolean; override;
    function GetWidth: Integer; override;
    function GetHeight: Integer; override;
    procedure SetWidth(AValue: Integer); override;
    procedure SetHeight(AValue: Integer); override;
    procedure Draw(ACanvas: TCanvas; const ARect: TRect); override;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    procedure Clear;
    class function CanLoadFromStream(AStream: TStream): Boolean; override;
    procedure LoadFromStream(AStream: TStream); override;
    { always an enhanced metafile }
    procedure SaveToStream(AStream: TStream); override;
    function ReleaseHandle: HENHMETAFILE;
    property Enhanced: Boolean read FEnhanced write FEnhanced;
    property Handle: HENHMETAFILE read FHandle write SetHandle;
    { in hundredths of a millimeter }
    property MMWidth: Integer read GetMMWidth;
    property MMHeight: Integer read GetMMHeight;
  end;

  { what is drawn on it is the metafile's when it is freed }
  TMetafileCanvas = class(TCanvas)
  private
    FMetafile: TMetafile;
  public
    constructor Create(AMetafile: TMetafile; AReferenceDevice: HDC);
    constructor CreateWithComment(AMetafile: TMetafile; AReferenceDevice: HDC; const ACreatedBy, ADescription: string);
    destructor Destroy; override;
  end;

  { Delphi's Picture.Metafile: the picture's metafile; an empty one takes the place of a picture of another kind }
  TPictureMetafile = class helper for TPicture
  private
    function GetMetafile: TMetafile;
    procedure SetMetafile(AValue: TMetafile);
  public
    property Metafile: TMetafile read GetMetafile write SetMetafile;
  end;

implementation

const
  EnhancedMark = $464D4520;
  PlaceableKey = $9AC6CDD7;

type
  TPlaceableHeader = packed record
    Key: Cardinal;
    Handle: Word;
    Left, Top, Right, Bottom: SmallInt;
    Inch: Word;
    Reserved: Cardinal;
    CheckSum: Word;
  end;

{ hundredths of a millimeter to the screen's pixels, and back }
function ScreenPixels(AHundredths, AResolution, AMillimeters: Integer): Integer;
begin
  var Device := GetDC(0);
  Result := MulDiv(AHundredths, GetDeviceCaps(Device, AResolution), GetDeviceCaps(Device, AMillimeters) * 100);
  ReleaseDC(0, Device);
end;

function Hundredths(APixels, AResolution, AMillimeters: Integer; ADevice: HDC): Integer;
begin
  Result := MulDiv(APixels, GetDeviceCaps(ADevice, AMillimeters) * 100, GetDeviceCaps(ADevice, AResolution));
end;

{ ---- TMetafile ---- }

constructor TMetafile.Create;
begin
  inherited;
  FEnhanced := True;
end;

destructor TMetafile.Destroy;
begin
  if FHandle <> 0 then
    DeleteEnhMetaFile(FHandle);
  inherited;
end;

function TMetafile.ReadHeader(out AHeader: ENHMETAHEADER): Boolean;
begin
  FillChar(AHeader, SizeOf(AHeader), 0);
  Result := (FHandle <> 0) and (GetEnhMetaFileHeader(FHandle, SizeOf(AHeader), @AHeader) <> 0);
end;

procedure TMetafile.SetHandle(AValue: HENHMETAFILE);
begin
  if (FHandle <> 0) and (FHandle <> AValue) then
    DeleteEnhMetaFile(FHandle);
  FHandle := AValue;
  FWidth := 0;
  FHeight := 0;
  Changed(Self);
end;

function TMetafile.ReleaseHandle: HENHMETAFILE;
begin
  Result := FHandle;
  FHandle := 0;
end;

procedure TMetafile.Clear;
begin
  SetHandle(0);
end;

procedure TMetafile.Assign(Source: TPersistent);
begin
  if Source = nil then
    Clear
  else if Source is TMetafile then
  begin
    var Other := TMetafile(Source);
    if Other = Self then
      Exit;
    SetHandle(if Other.FHandle = 0 then 0 else CopyEnhMetaFile(Other.FHandle, nil));
    FWidth := Other.FWidth;
    FHeight := Other.FHeight;
    FEnhanced := Other.FEnhanced;
  end
  else
    inherited;
end;

function TMetafile.GetEmpty: Boolean;
begin
  Result := FHandle = 0;
end;

function TMetafile.GetMMWidth: Integer;
begin
  var Header: ENHMETAHEADER;
  Result := if ReadHeader(Header) then Header.rclFrame.right - Header.rclFrame.left else 0;
end;

function TMetafile.GetMMHeight: Integer;
begin
  var Header: ENHMETAHEADER;
  Result := if ReadHeader(Header) then Header.rclFrame.bottom - Header.rclFrame.top else 0;
end;

function TMetafile.GetWidth: Integer;
begin
  Result := if FWidth > 0 then FWidth else ScreenPixels(MMWidth, HORZRES, HORZSIZE);
end;

function TMetafile.GetHeight: Integer;
begin
  Result := if FHeight > 0 then FHeight else ScreenPixels(MMHeight, VERTRES, VERTSIZE);
end;

procedure TMetafile.SetWidth(AValue: Integer);
begin
  FWidth := AValue;
  Changed(Self);
end;

procedure TMetafile.SetHeight(AValue: Integer);
begin
  FHeight := AValue;
  Changed(Self);
end;

procedure TMetafile.Draw(ACanvas: TCanvas; const ARect: TRect);
begin
  if FHandle = 0 then
    Exit;
  var Place := ARect;
  PlayEnhMetaFile(ACanvas.Handle, FHandle, Place);
end;

{ the mark is behind the bounds and the frame }
class function TMetafile.CanLoadFromStream(AStream: TStream): Boolean;
begin
  var Start := AStream.Position;
  var Head: array[0..10] of Cardinal;
  FillChar(Head, SizeOf(Head), 0);
  var Count := AStream.Read(Head, SizeOf(Head));
  AStream.Position := Start;
  Result := ((Count = SizeOf(Head)) and (Head[0] = 1) and (Head[10] = EnhancedMark)) or ((Count >= 22) and (Head[0] = PlaceableKey));
end;

procedure TMetafile.LoadFromStream(AStream: TStream);
begin
  if not CanLoadFromStream(AStream) then
    raise EInvalidGraphic.Create('The stream holds no metafile');
  var Bytes: TBytes := nil;
  SetLength(Bytes, AStream.Size - AStream.Position);
  AStream.ReadBuffer(Bytes[0], Length(Bytes));

  if PCardinal(@Bytes[0])^ <> PlaceableKey then
  begin
    { its own size: more may follow in the stream }
    var Size := PCardinal(@Bytes[48])^;
    if Size > Cardinal(Length(Bytes)) then
      raise EInvalidGraphic.Create('The metafile is cut short');
    AStream.Position := AStream.Position - Length(Bytes) + Integer(Size);
    SetHandle(SetEnhMetaFileBits(Size, @Bytes[0]));
    FEnhanced := True;
  end
  else
  begin
    var Header: TPlaceableHeader;
    Move(Bytes[0], Header, SizeOf(Header));
    var Inch := if Header.Inch = 0 then 96 else Header.Inch;
    var Size: METAFILEPICT;
    FillChar(Size, SizeOf(Size), 0);
    Size.mm := MM_ANISOTROPIC;
    Size.xExt := MulDiv(Header.Right - Header.Left, 2540, Inch);
    Size.yExt := MulDiv(Header.Bottom - Header.Top, 2540, Inch);
    SetHandle(SetWinMetaFileBits(Length(Bytes) - SizeOf(Header), @Bytes[SizeOf(Header)], 0, @Size));
    FEnhanced := False;
  end;
  if FHandle = 0 then
    raise EInvalidGraphic.Create('The metafile is not valid');
end;

procedure TMetafile.SaveToStream(AStream: TStream);
begin
  if FHandle = 0 then
    Exit;
  var Bytes: TBytes := nil;
  SetLength(Bytes, GetEnhMetaFileBits(FHandle, 0, nil));
  GetEnhMetaFileBits(FHandle, Length(Bytes), @Bytes[0]);
  AStream.WriteBuffer(Bytes[0], Length(Bytes));
end;

{ ---- TMetafileCanvas ---- }

constructor TMetafileCanvas.Create(AMetafile: TMetafile; AReferenceDevice: HDC);
begin
  CreateWithComment(AMetafile, AReferenceDevice, '', '');
end;

constructor TMetafileCanvas.CreateWithComment(AMetafile: TMetafile; AReferenceDevice: HDC; const ACreatedBy, ADescription: string);
begin
  inherited Create;
  FMetafile := AMetafile;
  var Screen := GetDC(0);
  try
    var Device := if AReferenceDevice <> 0 then AReferenceDevice else Screen;
    if FMetafile.Width = 0 then
      FMetafile.FWidth := GetDeviceCaps(Device, HORZRES);
    if FMetafile.Height = 0 then
      FMetafile.FHeight := GetDeviceCaps(Device, VERTRES);
    var Frame: TRect := Rect(0, 0, Hundredths(FMetafile.Width, HORZRES, HORZSIZE, Device), Hundredths(FMetafile.Height, VERTRES, VERTSIZE, Device));
    var Comment := ACreatedBy + #0 + ADescription + #0#0;
    Handle := CreateEnhMetaFile(Device, nil, @Frame, if ACreatedBy + ADescription = '' then nil else PChar(Comment));
  finally
    ReleaseDC(0, Screen);
  end;
end;

destructor TMetafileCanvas.Destroy;
begin
  var Device := Handle;
  { the canvas lets go of its pen, brush and font first }
  Handle := 0;
  if (Device <> 0) and Assigned(FMetafile) then
  begin
    var Width := FMetafile.FWidth;
    var Height := FMetafile.FHeight;
    FMetafile.Handle := CloseEnhMetaFile(Device);
    FMetafile.FWidth := Width;
    FMetafile.FHeight := Height;
  end;
  inherited;
end;

{ TPictureMetafile }

function TPictureMetafile.GetMetafile: TMetafile;
begin
  if not (Graphic is TMetafile) then
  begin
    { the picture keeps a copy }
    var Empty := autofree TMetafile.Create;
    Graphic := Empty;
  end;
  Result := Graphic as TMetafile;
end;

procedure TPictureMetafile.SetMetafile(AValue: TMetafile);
begin
  Graphic := AValue;
end;

initialization
  TPicture.RegisterFileFormat('emf', 'Enhanced Metafiles', TMetafile);
  TPicture.RegisterFileFormat('wmf', 'Metafiles', TMetafile);

finalization
  { a package with this unit may go before the program does }
  TPicture.UnregisterGraphicClass(TMetafile);

end.
