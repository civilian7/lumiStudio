unit DelphiImage;

{ Delphi's TImage for a converted project: Picture with its Bitmap, Graphic and Icon, a Canvas to draw on, AutoSize,
  Center, Stretch, Proportional and Transparent. It is the platform's TImage, which shows the picture; what the form
  file says of the picture is read there. lumi migrate puts the unit into the project; it is the project's from then on. }

interface

uses
  Winapi.Windows, System.Classes, System.SysUtils, System.Types, System.UITypes, Vcl.Graphics, Vcl.Base.Graphics,
  Vcl.WinControls, Vcl.Base.Controls, Vcl.Base.StdCtrls;

type
  TDelphiImage = class(Vcl.Base.StdCtrls.TImage)
  private
    FPicture: Vcl.Graphics.TPicture;
    FAutoSize, FCenter, FStretch, FFits, FTransparent: Boolean;
    { the picture has changed since it was given to the platform's }
    FIsStale: Boolean;
    { the platform's picture is being set from here: no news }
    FIsGiving: Boolean;
    FOnMouseDown, FOnMouseUp: Vcl.WinControls.TMouseEvent;
    FOnMouseMove: Vcl.WinControls.TMouseMoveEvent;
    procedure PressedAt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure ReleasedAt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
    procedure MovedAt(Sender: TObject; Shift: TShiftState; X, Y: Single);
    procedure Give;
    procedure FormPictureChanged(Sender: TObject);
    procedure PictureChanged(Sender: TObject);
    procedure CanvasChanged(Sender: TObject);
    procedure FitSize;
    function GetPicture: Vcl.Graphics.TPicture;
    procedure SetPicture(AValue: Vcl.Graphics.TPicture);
    function GetCanvas: Vcl.Graphics.TCanvas;
    procedure SetAutoSize(AValue: Boolean);
    procedure SetCenter(AValue: Boolean);
    procedure SetStretch(AValue: Boolean);
    procedure SetFits(AValue: Boolean);
    procedure SetTransparent(AValue: Boolean);
    function GetLeft: Integer;
    procedure SetLeft(AValue: Integer);
    function GetTop: Integer;
    procedure SetTop(AValue: Integer);
    function GetWidth: Integer;
    procedure SetWidth(AValue: Integer);
    function GetHeight: Integer;
    procedure SetHeight(AValue: Integer);
  protected
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { where the picture is in the control }
    function DestRect: TRect;
    { of Picture.Bitmap, which is made in the control's size when there is no picture }
    property Canvas: Vcl.Graphics.TCanvas read GetCanvas;
    property Picture: Vcl.Graphics.TPicture read GetPicture write SetPicture;
    { whole numbers, as Delphi's }
    property Left: Integer read GetLeft write SetLeft;
    property Top: Integer read GetTop write SetTop;
    property Width: Integer read GetWidth write SetWidth;
    property Height: Integer read GetHeight write SetHeight;
  published
    property AutoSize: Boolean read FAutoSize write SetAutoSize default False;
    property Center: Boolean read FCenter write SetCenter default False;
    property Proportional: Boolean read FFits write SetFits default False;
    property Stretch: Boolean read FStretch write SetStretch default False;
    { a bitmap's: the color of its lowest left pixel is not drawn }
    property Transparent: Boolean read FTransparent write SetTransparent default False;
    { whole numbers, as Delphi's }
    property OnMouseDown: Vcl.WinControls.TMouseEvent read FOnMouseDown write FOnMouseDown;
    property OnMouseUp: Vcl.WinControls.TMouseEvent read FOnMouseUp write FOnMouseUp;
    property OnMouseMove: Vcl.WinControls.TMouseMoveEvent read FOnMouseMove write FOnMouseMove;
  end;

implementation

uses
  System.Math,
  { JPEG, PNG and GIF for Picture }
  Vcl.Image.Bridge.Registrar, Vcl.Image.Bridge.Graphic, Vcl.FormFile;

constructor TDelphiImage.Create(AOwner: TComponent);
begin
  inherited;
  FPicture := Vcl.Graphics.TPicture.Create;
  FPicture.OnChange := PictureChanged;
  inherited Picture.OnChange := FormPictureChanged;
  inherited OnMouseDown := PressedAt;
  inherited OnMouseUp := ReleasedAt;
  inherited OnMouseMove := MovedAt;
  Width := 105;
  Height := 105;
end;

destructor TDelphiImage.Destroy;
begin
  if Assigned(FPicture) then
    FPicture.OnChange := nil;
  FreeAndNil(FPicture);
  inherited;
end;

{ ---- the mouse ---- }

procedure TDelphiImage.PressedAt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  if Assigned(FOnMouseDown) then
    FOnMouseDown(Self, Button, Shift, Floor(X), Floor(Y));
end;

procedure TDelphiImage.ReleasedAt(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  if Assigned(FOnMouseUp) then
    FOnMouseUp(Self, Button, Shift, Floor(X), Floor(Y));
end;

procedure TDelphiImage.MovedAt(Sender: TObject; Shift: TShiftState; X, Y: Single);
begin
  if Assigned(FOnMouseMove) then
    FOnMouseMove(Self, Shift, Floor(X), Floor(Y));
end;

{ ---- the picture ---- }

{ the form file filled the platform's picture: the code sees the same }
procedure TDelphiImage.FormPictureChanged(Sender: TObject);
begin
  if FIsGiving then
    Exit;
  FIsGiving := True;
  try
    if inherited Picture.Empty then
      FPicture.Graphic := nil
    else
    begin
      var Stream := TBytesStream.Create(inherited Picture.Data);
      try
        { a bitmap is a TBitmap, as in Delphi: the class for the other formats would take it as well }
        if (Stream.Size > 2) and (Stream.Bytes[0] = Ord('B')) and (Stream.Bytes[1] = Ord('M')) then
          FPicture.Bitmap.LoadFromStream(Stream)
        else
          FPicture.LoadFromStream(Stream);
      finally
        Stream.Free;
      end;
    end;
  finally
    FIsGiving := False;
  end;
  FIsStale := FTransparent;
  FitSize;
  Changed;
end;

procedure TDelphiImage.PictureChanged(Sender: TObject);
begin
  if FIsGiving then
    Exit;
  FIsStale := True;
  FitSize;
  Changed;
end;

procedure TDelphiImage.CanvasChanged(Sender: TObject);
begin
  if FIsGiving then
    Exit;
  FIsStale := True;
  Changed;
end;

{ a bitmap as a file with an alpha channel, its key color clear }
function KeyedFile(ABitmap: Vcl.Graphics.TBitmap): TBytes;
begin
  Result := nil;
  var Copied := Vcl.Graphics.TBitmap.Create;
  try
    Copied.PixelFormat := pf32bit;
    { from nothing, not from the white of a new bitmap }
    Copied.Canvas.Brush.Style := bsClear;
    Copied.SetSize(ABitmap.Width, ABitmap.Height);
    Copied.Canvas.Draw(0, 0, ABitmap);

    var FileHeader: BITMAPFILEHEADER;
    var Header: BITMAPV5HEADER;
    FillChar(FileHeader, SizeOf(FileHeader), 0);
    FillChar(Header, SizeOf(Header), 0);
    var RowSize := Copied.Width * 4;
    FileHeader.bfType := $4D42;
    FileHeader.bfOffBits := SizeOf(FileHeader) + SizeOf(Header);
    FileHeader.bfSize := FileHeader.bfOffBits + DWORD(RowSize * Copied.Height);
    Header.bV5Size := SizeOf(Header);
    Header.bV5Width := Copied.Width;
    Header.bV5Height := Copied.Height;
    Header.bV5Planes := 1;
    Header.bV5BitCount := 32;
    Header.bV5Compression := BI_BITFIELDS;
    Header.bV5RedMask := $00FF0000;
    Header.bV5GreenMask := $0000FF00;
    Header.bV5BlueMask := $000000FF;
    Header.bV5AlphaMask := $FF000000;
    Header.bV5CSType := $73524742;
    SetLength(Result, FileHeader.bfSize);
    Move(FileHeader, Result[0], SizeOf(FileHeader));
    Move(Header, Result[SizeOf(FileHeader)], SizeOf(Header));

    var Key := PCardinal(Copied.ScanLine[Copied.Height - 1])^ and $FFFFFF;
    for var I := 0 to Copied.Height - 1 do
    begin
      var Source := PCardinal(Copied.ScanLine[Copied.Height - 1 - I]);
      var Target := PCardinal(@Result[Integer(FileHeader.bfOffBits) + I * RowSize]);
      for var J := 0 to Copied.Width - 1 do
      begin
        var Pixel := Source^ and $FFFFFF;
        Target^ := if Pixel = Key then 0 else Pixel or $FF000000;
        Inc(Source);
        Inc(Target);
      end;
    end;
  finally
    Copied.Free;
  end;
end;

{ the picture as it is now to the platform's, which draws it }
procedure TDelphiImage.Give;
begin
  if not FIsStale then
    Exit;
  FIsStale := False;
  var Graphic := FPicture.Graphic;
  FIsGiving := True;
  try
    if not Assigned(Graphic) or (Graphic.Width = 0) or (Graphic.Height = 0) then
      inherited Picture.Clear
    else if Graphic is TIcon then
      inherited Picture.LoadFromIcon(TIcon(Graphic).Handle)
    else if (Graphic is Vcl.Graphics.TBitmap) and (FTransparent or Vcl.Graphics.TBitmap(Graphic).Transparent) then
      inherited Picture.LoadFromBytes(KeyedFile(Vcl.Graphics.TBitmap(Graphic)))
    else if not (Graphic is Vcl.Graphics.TBitmap) and not (Graphic is TImageGraphic) then
    begin
      { one only Windows can draw (a metafile), on white }
      var Drawn := Vcl.Graphics.TBitmap.Create;
      try
        Drawn.SetSize(Graphic.Width, Graphic.Height);
        Drawn.Canvas.Brush.Color := clWhite;
        Drawn.Canvas.FillRect(Rect(0, 0, Drawn.Width, Drawn.Height));
        Drawn.Canvas.Draw(0, 0, Graphic);
        var DrawnStream := TBytesStream.Create;
        try
          Drawn.SaveToStream(DrawnStream);
          inherited Picture.LoadFromBytes(Copy(DrawnStream.Bytes, 0, DrawnStream.Size));
        finally
          DrawnStream.Free;
        end;
      finally
        Drawn.Free;
      end;
    end
    else
    begin
      var Stream := TBytesStream.Create;
      try
        Graphic.SaveToStream(Stream);
        inherited Picture.LoadFromBytes(Copy(Stream.Bytes, 0, Stream.Size));
      finally
        Stream.Free;
      end;
    end;
  finally
    FIsGiving := False;
  end;
end;

{ code may draw on a bitmap it gets from here, which nobody tells }
function TDelphiImage.GetPicture: Vcl.Graphics.TPicture;
begin
  Result := FPicture;
  if not FIsGiving and ((FPicture.Graphic = nil) or (FPicture.Graphic is Vcl.Graphics.TBitmap)) then
    CanvasChanged(Self);
end;

procedure TDelphiImage.SetPicture(AValue: Vcl.Graphics.TPicture);
begin
  FPicture.Assign(AValue);
  PictureChanged(Self);
end;

function TDelphiImage.GetCanvas: Vcl.Graphics.TCanvas;
begin
  if FPicture.Graphic = nil then
  begin
    var Fresh := FPicture.Bitmap;
    Fresh.SetSize(Width, Height);
    Fresh.Canvas.Brush.Color := clWhite;
    Fresh.Canvas.FillRect(Rect(0, 0, Width, Height));
  end;
  if not (FPicture.Graphic is Vcl.Graphics.TBitmap) then
    raise EInvalidOperation.Create('An image has a canvas only when its picture is a bitmap');
  Result := FPicture.Bitmap.Canvas;
  Result.OnChange := CanvasChanged;
  CanvasChanged(Self);
end;

{ ---- its place ---- }

procedure TDelphiImage.FitSize;
begin
  if not FAutoSize or (csLoading in ComponentState) or (FPicture.Width = 0) or (FPicture.Height = 0) then
    Exit;
  if not (Align in [alTop, alBottom, alClient]) then
    inherited Width := FPicture.Width;
  if not (Align in [alLeft, alRight, alClient]) then
    inherited Height := FPicture.Height;
end;

function TDelphiImage.DestRect: TRect;
begin
  var PictureWidth := FPicture.Width;
  var PictureHeight := FPicture.Height;
  if FStretch or (FFits and ((PictureWidth > Width) or (PictureHeight > Height))) then
  begin
    if FFits and (PictureWidth > 0) and (PictureHeight > 0) then
    begin
      var Scale: Double := Width / PictureWidth;
      if PictureHeight * Scale > Height then
        Scale := Height / PictureHeight;
      PictureWidth := Round(PictureWidth * Scale);
      PictureHeight := Round(PictureHeight * Scale);
    end
    else
    begin
      PictureWidth := Width;
      PictureHeight := Height;
    end;
  end;
  Result := Rect(0, 0, PictureWidth, PictureHeight);
  if FCenter then
    Result.Offset((Width - PictureWidth) div 2, (Height - PictureHeight) div 2);
end;

procedure TDelphiImage.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
begin
  FitSize;
  ACanvas.PaintBox(0, 0, Width, Height, ComputedStyle);
  Give;
  if inherited Picture.Empty then
    Exit;
  var Place := DestRect;
  ACanvas.PushClip(0, 0, Width, Height);
  try
    ACanvas.DrawPicture(inherited Picture, Place.Left, Place.Top, Place.Width, Place.Height);
  finally
    ACanvas.PopClip;
  end;
end;

procedure TDelphiImage.SetAutoSize(AValue: Boolean);
begin
  FAutoSize := AValue;
  FitSize;
end;

procedure TDelphiImage.SetCenter(AValue: Boolean);
begin
  FCenter := AValue;
  Changed;
end;

procedure TDelphiImage.SetStretch(AValue: Boolean);
begin
  FStretch := AValue;
  Changed;
end;

procedure TDelphiImage.SetFits(AValue: Boolean);
begin
  FFits := AValue;
  Changed;
end;

procedure TDelphiImage.SetTransparent(AValue: Boolean);
begin
  if FTransparent = AValue then
    Exit;
  FTransparent := AValue;
  FIsStale := True;
  Changed;
end;

function TDelphiImage.GetLeft: Integer;
begin
  Result := Round(inherited Left);
end;

procedure TDelphiImage.SetLeft(AValue: Integer);
begin
  inherited Left := AValue;
end;

function TDelphiImage.GetTop: Integer;
begin
  Result := Round(inherited Top);
end;

procedure TDelphiImage.SetTop(AValue: Integer);
begin
  inherited Top := AValue;
end;

function TDelphiImage.GetWidth: Integer;
begin
  { a bitmap does not tell of its new size: asked here }
  FitSize;
  Result := Round(inherited Width);
end;

procedure TDelphiImage.SetWidth(AValue: Integer);
begin
  inherited Width := AValue;
end;

function TDelphiImage.GetHeight: Integer;
begin
  FitSize;
  Result := Round(inherited Height);
end;

procedure TDelphiImage.SetHeight(AValue: Integer);
begin
  inherited Height := AValue;
end;

initialization
  RegisterFormClasses([TDelphiImage], 'Delphi');

end.
