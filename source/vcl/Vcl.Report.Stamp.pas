unit Vcl.Report.Stamp;

{ The seals of a report, as pressed on the paper by hand: the ink lets the text under it through, is thinner here and
  there, and its edge is not quite even. One picture with a clear ground, the same on the screen, on paper and in a
  file. In a program with Vcl.Report. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Engine;
{$ENDREGION}

{ a PNG }
function DrawReportStamp(const AStamp: TReportStampData): TBytes;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Vcl.Canvas,
  Vcl.Direct2D,
  Win32.Graphics.DirectWrite,
  Reporting.Model;
{$ENDREGION}

const
  { the canvas' units }
  UnitsPerMm = 96 / 25.4;
  PrintDpi = 600;
  MaxDots = 4000000;
  { how much of the paper the thickest ink covers }
  Cover = 0.84;
  { what a seal is cut in }
  SealFont = 'Gungsuh';

type
  { how much ink is at each dot, 0 to 1 }
  TInkPlate = record
    Width, Height: Integer;
    Ink: TArray<Single>;
    function At(ALeft, ATop: Single): Single;
    procedure Soften(AReach: Integer);
  end;

function TInkPlate.At(ALeft, ATop: Single): Single;

  function Dot(AColumn, ARow: Integer): Single;
  begin
    Result := if (AColumn < 0) or (ARow < 0) or (AColumn >= Width) or (ARow >= Height) then 0 else
      Ink[ARow * Width + AColumn];
  end;

begin
  var Column := Floor(ALeft);
  var Row := Floor(ATop);
  var Across := ALeft - Column;
  var Down := ATop - Row;
  Result := (Dot(Column, Row) * (1 - Across) + Dot(Column + 1, Row) * Across) * (1 - Down) +
    (Dot(Column, Row + 1) * (1 - Across) + Dot(Column + 1, Row + 1) * Across) * Down;
end;

{ each dot the mean of those around it }
procedure TInkPlate.Soften(AReach: Integer);

  procedure Pass(ACount, ALength, AStep, ALineStep: Integer);
  begin
    var Line: TArray<Single>;
    SetLength(Line, ALength);
    for var I := 0 to ACount - 1 do
    begin
      var Start := I * ALineStep;
      for var J := 0 to ALength - 1 do
        Line[J] := Ink[Start + J * AStep];
      var Total: Single := 0;
      for var J := 0 to Min(AReach, ALength) - 1 do
        Total := Total + Line[J];
      for var J := 0 to ALength - 1 do
      begin
        if J + AReach < ALength then
          Total := Total + Line[J + AReach];
        if J - AReach - 1 >= 0 then
          Total := Total - Line[J - AReach - 1];
        Ink[Start + J * AStep] := Total / (2 * AReach + 1);
      end;
    end;
  end;

begin
  if AReach < 1 then
    Exit;
  Pass(Height, Width, 1, Width);
  Pass(Width, Height, Width, 1);
end;

{$REGION 'the grain'}
{$push}{$Q-}{$R-}
function SeedOf(const AText: string): Cardinal;
begin
  Result := 2166136261;
  for var Letter in AText do
    Result := (Result xor Ord(Letter)) * 16777619;
end;

function Grain(AColumn, ARow: Integer; ASeed: Cardinal): Single;
begin
  var Mixed := Cardinal(AColumn) * 374761393 + Cardinal(ARow) * 668265263 + ASeed * 2246822519;
  Mixed := (Mixed xor (Mixed shr 13)) * 1274126177;
  Mixed := Mixed xor (Mixed shr 16);
  Result := (Mixed and $FFFF) / $FFFF;
end;
{$pop}

{ 0 to 1, smooth between points a unit apart: the same place and seed, the same value }
function Noise(ALeft, ATop: Single; ASeed: Cardinal): Single;
begin
  var Column := Floor(ALeft);
  var Row := Floor(ATop);
  var Across := ALeft - Column;
  var Down := ATop - Row;
  Across := Across * Across * (3 - 2 * Across);
  Down := Down * Down * (3 - 2 * Down);
  var Upper := Grain(Column, Row, ASeed) * (1 - Across) + Grain(Column + 1, Row, ASeed) * Across;
  var Lower := Grain(Column, Row + 1, ASeed) * (1 - Across) + Grain(Column + 1, Row + 1, ASeed) * Across;
  Result := Upper * (1 - Down) + Lower * Down;
end;

function Between(AValue, ALow, AHigh: Single): Single;
begin
  Result := EnsureRange((AValue - ALow) / (AHigh - ALow), 0.0, 1.0);
  Result := Result * Result * (3 - 2 * Result);
end;
{$ENDREGION}

{$REGION 'the seal as it is cut'}
type
  { draws in millimetres, black on white }
  TSealCutter = class
  private
    FCanvas: TD2DBitmapCanvas;
    FFontName: string;
    procedure Outline(const AArea: TRectF; ARadiusX, ARadiusY, AWidth: Single);
    { one letter, as large as its cell }
    procedure Letter(const ALetter: string; const ACell: TRectF);
    { ADown: columns from the right, each read down; else rows }
    procedure Letters(const AText: string; const AArea: TRectF; ADown: Boolean);
    procedure Ring(const AText: string; const ACenter: TPointF; AInner, AOuter: Single);
  public
    procedure Cut(const AStamp: TReportStampData; const AArea: TRectF);
  end;

procedure TSealCutter.Outline(const AArea: TRectF; ARadiusX, ARadiusY, AWidth: Single);
const
  Bend = 0.5523;
begin
  var Area := AArea;
  Area.Inflate(-AWidth / 2, -AWidth / 2);
  var RadiusX := Max(Min(ARadiusX, Area.Width / 2), 0.01);
  var RadiusY := Max(Min(ARadiusY, Area.Height / 2), 0.01);
  var CurveX := RadiusX * (1 - Bend);
  var CurveY := RadiusY * (1 - Bend);
  FCanvas.BeginPath;
  FCanvas.MoveTo(Area.Left + RadiusX, Area.Top);
  FCanvas.LineTo(Area.Right - RadiusX, Area.Top);
  FCanvas.BezierTo(Area.Right - CurveX, Area.Top, Area.Right, Area.Top + CurveY, Area.Right, Area.Top + RadiusY);
  FCanvas.LineTo(Area.Right, Area.Bottom - RadiusY);
  FCanvas.BezierTo(Area.Right, Area.Bottom - CurveY, Area.Right - CurveX, Area.Bottom, Area.Right - RadiusX, Area.Bottom);
  FCanvas.LineTo(Area.Left + RadiusX, Area.Bottom);
  FCanvas.BezierTo(Area.Left + CurveX, Area.Bottom, Area.Left, Area.Bottom - CurveY, Area.Left, Area.Bottom - RadiusY);
  FCanvas.LineTo(Area.Left, Area.Top + RadiusY);
  FCanvas.BezierTo(Area.Left, Area.Top + CurveY, Area.Left + CurveX, Area.Top, Area.Left + RadiusX, Area.Top);
  FCanvas.ClosePath;
  var Stroke: TStrokeStyle;
  FCanvas.StrokePathEx(TColorArgb.FromValue($FF000000), AWidth, Stroke);
end;

procedure TSealCutter.Letter(const ALetter: string; const ACell: TRectF);
const
  Room = 200;
begin
  var Layout := TD2DTextLayout.Create(ALetter, FFontName, 48, 700, False);
  try
    Layout.SetWordWrap(False);
    Layout.SetMaxSize(Room, Room);
    var Beyond: DWRITE_OVERHANG_METRICS;
    if not Layout.IsValid or (Layout.Native.GetOverhangMetrics(Beyond) < 0) then
      Exit;
    { where the letter's own lines are }
    var InkLeft := -Beyond.left;
    var InkTop := -Beyond.top;
    var InkWidth := Room + Beyond.right - InkLeft;
    var InkHeight := Room + Beyond.bottom - InkTop;
    if (InkWidth <= 0) or (InkHeight <= 0) then
      Exit;

    { filled, but a narrow letter is not pulled out of shape }
    var ScaleX := ACell.Width / InkWidth;
    var ScaleY := ACell.Height / InkHeight;
    ScaleX := Min(ScaleX, ScaleY * 1.7);
    ScaleY := Min(ScaleY, ScaleX * 1.7);
    var Middle := ACell.CenterPoint;
    FCanvas.TranslateBy(Middle.X - InkWidth * ScaleX / 2, Middle.Y - InkHeight * ScaleY / 2);
    FCanvas.ScaleBy(ScaleX, ScaleY);
    try
      Layout.DrawTo(TCanvasBase(FCanvas), -InkLeft, -InkTop, TColorArgb.FromValue($FF000000));
    finally
      FCanvas.PopTransform;
      FCanvas.PopTransform;
    end;
  finally
    Layout.Free;
  end;
end;

{ the letters without the spaces, a pair of surrogates one }
function LettersOf(const AText: string): TArray<string>;
begin
  Result := nil;
  var Position := 1;
  while Position <= Length(AText) do
  begin
    var Units := if (AText[Position] >= #$D800) and (AText[Position] <= #$DBFF) then 2 else 1;
    if AText[Position] > ' ' then
      Result := Result + [Copy(AText, Position, Units)];
    Inc(Position, Units);
  end;
end;

procedure TSealCutter.Letters(const AText: string; const AArea: TRectF; ADown: Boolean);
begin
  var Each := LettersOf(AText);
  var Count := Length(Each);
  if Count = 0 then
    Exit;
  var Rows := Ceil(Sqrt(Count));
  var Columns := (Count + Rows - 1) div Rows;
  { a letter or two short of a full seal: what a seal says at its end }
  var Missing := Rows * Columns - Count;
  var IsHangul := (Each[Count - 1] >= #$AC00) and (Each[Count - 1] <= #$D7A3);
  if IsHangul and (Each[Count - 1] <> '인') then
    if Missing = 1 then
      Each := Each + ['인']
    else if Missing = 2 then
      Each := Each + ['의', '인'];
  Count := Length(Each);

  { a line short of letters has larger ones }
  var LineLength := if ADown then Rows else Columns;
  var LineCount := (Count + LineLength - 1) div LineLength;
  for var I := 0 to Count - 1 do
  begin
    var Line := I div LineLength;
    var InLine := Min(LineLength, Count - Line * LineLength);
    var Place := I mod LineLength;
    var Cell: TRectF;
    if ADown then
    begin
      Cell.Right := AArea.Right - Line * AArea.Width / LineCount;
      Cell.Left := Cell.Right - AArea.Width / LineCount;
      Cell.Top := AArea.Top + Place * AArea.Height / InLine;
      Cell.Bottom := Cell.Top + AArea.Height / InLine;
    end
    else
    begin
      Cell.Left := AArea.Left + Place * AArea.Width / InLine;
      Cell.Right := Cell.Left + AArea.Width / InLine;
      Cell.Top := AArea.Top + Line * AArea.Height / LineCount;
      Cell.Bottom := Cell.Top + AArea.Height / LineCount;
    end;
    Cell.Inflate(-Cell.Width * 0.05, -Cell.Height * 0.05);
    Letter(Each[I], Cell);
  end;
end;

procedure TSealCutter.Ring(const AText: string; const ACenter: TPointF; AInner, AOuter: Single);
begin
  { a star at the bottom parts the end from the beginning }
  var Each := LettersOf(AText) + ['★'];
  var Count := Length(Each);
  var Height := AOuter - AInner;
  var Middle := (AInner + AOuter) / 2;
  var Width := Min(Height, 2 * Pi * Middle / Count * 0.88);
  for var I := 0 to Count - 1 do
  begin
    var IsStar := I = Count - 1;
    var Size := if IsStar then 0.45 else 1.0;
    FCanvas.RotateAround(ACenter.X, ACenter.Y, 180 + (I + 1) * 360 / Count);
    try
      Letter(Each[I], RectF(ACenter.X - Width * Size / 2, ACenter.Y - Middle - Height * Size / 2,
        ACenter.X + Width * Size / 2, ACenter.Y - Middle + Height * Size / 2));
    finally
      FCanvas.PopTransform;
    end;
  end;
end;

procedure TSealCutter.Cut(const AStamp: TReportStampData; const AArea: TRectF);

  { of the size, around the middle }
  function Middle(AWidth, AHeight: Single): TRectF;
  begin
    var Center := AArea.CenterPoint;
    Result := RectF(Center.X - AWidth / 2, Center.Y - AHeight / 2, Center.X + AWidth / 2, Center.Y + AHeight / 2);
  end;

begin
  FFontName := if AStamp.FontName = '' then SealFont else AStamp.FontName;
  var Side := Min(AArea.Width, AArea.Height);
  case AStamp.Kind of
    skOval:
      begin
        var Width := Min(AArea.Width, AArea.Height * 0.72);
        var Height := Min(AArea.Height, Width / 0.72);
        Outline(Middle(Width, Height), Width, Height, Width * 0.055);
        { one column }
        var Each := LettersOf(AStamp.Text);
        var Inside := Middle(Width * 0.62, Height * 0.84);
        for var I := 0 to High(Each) do
        begin
          var Cell := RectF(Inside.Left, Inside.Top + I * Inside.Height / Length(Each), Inside.Right,
            Inside.Top + (I + 1) * Inside.Height / Length(Each));
          Cell.Inflate(0, -Cell.Height * 0.05);
          Letter(Each[I], Cell);
        end;
      end;

    skSquare:
      begin
        Outline(Middle(Side, Side), Side * 0.04, Side * 0.04, Side * 0.045);
        Letters(AStamp.Text, Middle(Side * 0.82, Side * 0.82), False);
      end;

    skCompany:
      begin
        Outline(Middle(Side, Side), Side, Side, Side * 0.035);
        Outline(Middle(Side * 0.58, Side * 0.58), Side, Side, Side * 0.018);
        Ring(AStamp.Text, AArea.CenterPoint, Side * 0.31, Side * 0.455);
        Letters(AStamp.Title, Middle(Side * 0.42, Side * 0.42), False);
      end;
  else
    Outline(Middle(Side, Side), Side, Side, Side * 0.045);
    Letters(AStamp.Text, Middle(Side * 0.72, Side * 0.74), True);
  end;
end;

function CutSeal(const AStamp: TReportStampData; AWidth, AHeight: Integer; ADpi: Single; const AArea: TRectF): TInkPlate;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
  SetLength(Result.Ink, AWidth * AHeight);
  var Cutter := TSealCutter.Create;
  var Canvas := TD2DBitmapCanvas.Create(AWidth, AHeight, ADpi);
  try
    Cutter.FCanvas := Canvas;
    Canvas.BeginDraw;
    try
      Canvas.FillRect(RectF(0, 0, AWidth, AHeight), TColorArgb.FromValue($FFFFFFFF));
      Canvas.ScaleBy(UnitsPerMm, UnitsPerMm);
      try
        Cutter.Cut(AStamp, AArea);
      finally
        Canvas.PopTransform;
      end;
    finally
      Canvas.EndDraw;
    end;

    var Width, Height: Integer;
    var Dots: TArray<Cardinal>;
    if DecodeImageToBuffer(Canvas.ToPngBytes, Width, Height, Dots) then
      for var I := 0 to High(Result.Ink) do
        Result.Ink[I] := 1 - ((Dots[I] shr 8) and $FF) / 255;
  finally
    Canvas.Free;
    Cutter.Free;
  end;
end;
{$ENDREGION}

{$REGION 'a seal scanned'}
{ the paper taken out: how much ink is at each dot, and AColor what the ink's own colour is }
function ReadSeal(const APicture: TBytes; out APlate: TInkPlate; out AColor: Cardinal): Boolean;
begin
  var Dots: TArray<Cardinal>;
  Result := DecodeImageToBuffer(APicture, APlate.Width, APlate.Height, Dots) and (Length(Dots) > 0);
  if not Result then
    Exit;
  SetLength(APlate.Ink, Length(Dots));

  { the paper of a scan is not quite white: its commonest light }
  var Counts: array[0..255] of Integer;
  FillChar(Counts, SizeOf(Counts), 0);
  var IsClear := False;
  for var Dot in Dots do
  begin
    IsClear := IsClear or (Dot shr 24 < 250);
    Inc(Counts[(Dot shr 8) and $FF]);
  end;
  var Paper := 255;
  for var I := 254 downto 160 do
    if Counts[I] > Counts[Paper] then
      Paper := I;

  var Red, Green, Blue, Weight: Double;
  Red := 0;
  Green := 0;
  Blue := 0;
  Weight := 0;
  for var I := 0 to High(Dots) do
  begin
    var DotRed: Single := (Dots[I] shr 16) and $FF;
    var DotGreen: Single := (Dots[I] shr 8) and $FF;
    var DotBlue: Single := Dots[I] and $FF;
    if IsClear then
      APlate.Ink[I] := (Dots[I] shr 24) / 255
    else
    begin
      { red ink keeps green and blue from the paper }
      var Light := Min(DotRed, Min(DotGreen, DotBlue)) / Paper;
      APlate.Ink[I] := Between(1 - Light, 0.1, 0.75);
    end;
    { of its thickest places }
    if APlate.Ink[I] > 0.8 then
    begin
      Red := Red + DotRed;
      Green := Green + DotGreen;
      Blue := Blue + DotBlue;
      Weight := Weight + 1;
    end;
  end;
  AColor := if Weight = 0 then $FFC8281E else $FF000000 or (Cardinal(Round(Red / Weight)) shl 16) or
    (Cardinal(Round(Green / Weight)) shl 8) or Cardinal(Round(Blue / Weight));
end;
{$ENDREGION}

function DrawReportStamp(const AStamp: TReportStampData): TBytes;
begin
  Result := nil;
  if (AStamp.Width < 0.5) or (AStamp.Height < 0.5) then
    Exit;
  var DotsPerMm: Double := PrintDpi / 25.4;
  if AStamp.Width * AStamp.Height * Sqr(DotsPerMm) > MaxDots then
    DotsPerMm := Sqrt(MaxDots / (AStamp.Width * AStamp.Height));
  var Width := Max(Round(AStamp.Width * DotsPerMm), 1);
  var Height := Max(Round(AStamp.Height * DotsPerMm), 1);

  { the seal within the room left for its slant }
  var Area := RectF(AStamp.Margin, AStamp.Margin, AStamp.Width - AStamp.Margin, AStamp.Height - AStamp.Margin);
  var Plate: TInkPlate;
  var Color := AStamp.Color;
  var IsScan := AStamp.Picture <> nil;
  if IsScan then
  begin
    var Own: Cardinal;
    if not ReadSeal(AStamp.Picture, Plate, Own) then
      Exit;
    if Color = 0 then
      Color := Own;
  end
  else
    Plate := CutSeal(AStamp, Width, Height, DotsPerMm * 25.4, Area);
  if Color = 0 then
    Color := $FFC8281E;

  var Seed := SeedOf(AStamp.Text + AStamp.Title);
  var Wear: Single := EnsureRange(AStamp.Wear, 0, 100) / 100;
  { ink spreads a little into the paper }
  if not IsScan then
    Plate.Soften(Round(0.035 * DotsPerMm));

  { from the paper back to the seal: turned, and a scan in its own dots. No two seals are pressed at one angle }
  var Turn: Double := AStamp.Tilt;
  if Turn <> 0 then
    Turn := Turn + (Grain(1, 1, Seed) - 0.5) * 3;
  var Radians: Double := DegToRad(Turn);
  var CosA := Cos(Radians);
  var SinA := Sin(Radians);
  var Step: Double := 1;
  if IsScan then
    Step := Max(Plate.Width / (Area.Width * DotsPerMm), Plate.Height / (Area.Height * DotsPerMm));

  var Print: TInkPlate;
  Print.Width := Width;
  Print.Height := Height;
  SetLength(Print.Ink, Width * Height);
  { the hand presses one side more }
  var Side: Double := Grain(2, 2, Seed) * 2 * Pi;
  for var Row := 0 to Height - 1 do
    for var Column := 0 to Width - 1 do
    begin
      var Left := Column + 0.5 - Width / 2;
      var Top := Row + 0.5 - Height / 2;
      var InMmX: Single := Column / DotsPerMm;
      var InMmY: Single := Row / DotsPerMm;
      { the edge strays by a few hundredths of a millimetre }
      var StrayX := (Noise(InMmX / 0.3, InMmY / 0.3, Seed + 1) - 0.5) * 0.16 * Wear * DotsPerMm;
      var StrayY := (Noise(InMmX / 0.3, InMmY / 0.3, Seed + 2) - 0.5) * 0.16 * Wear * DotsPerMm;
      var SourceX := (Left * CosA + Top * SinA + StrayX) * Step + Plate.Width / 2 - 0.5;
      var SourceY := (Top * CosA - Left * SinA + StrayY) * Step + Plate.Height / 2 - 0.5;
      var Ink := Plate.At(SourceX, SourceY);
      Print.Ink[Row * Width + Column] := if IsScan then Ink else Between(Ink, 0.3, 0.62);
    end;

  { inside or near the edge: pressed ink gathers there }
  var Around := Print;
  Around.Ink := Copy(Print.Ink);
  Around.Soften(Max(Round(0.12 * DotsPerMm), 1));

  { the colour that, over white, is the one asked for }
  var Pigment: array[0..2] of Cardinal;
  for var I := 0 to 2 do
  begin
    var Wanted := (Color shr (I * 8)) and $FF;
    Pigment[I] := Cardinal(EnsureRange(Round((Wanted - (1 - Cover) * 255) / Cover), 0, 255));
  end;
  var Ground := Pigment[0] or (Pigment[1] shl 8) or (Pigment[2] shl 16);

  var Dots: TArray<Cardinal>;
  SetLength(Dots, Width * Height);
  for var Row := 0 to Height - 1 do
    for var Column := 0 to Width - 1 do
    begin
      var Index := Row * Width + Column;
      var Ink := Print.Ink[Index];
      if Ink <= 0.004 then
        Continue;
      var InMmX: Single := Column / DotsPerMm;
      var InMmY: Single := Row / DotsPerMm;
      var Lean: Single := ((InMmX / AStamp.Width - 0.5) * Cos(Side) + (InMmY / AStamp.Height - 0.5) * Sin(Side)) + 0.5;
      { 0: pressed well, 1: hardly }
      var Light := 0.55 * Noise(InMmX / 3.5, InMmY / 3.5, Seed + 3) + 0.45 * Lean;
      var Fibre := 0.6 * Noise(InMmX / 0.1, InMmY / 0.1, Seed + 4) + 0.4 * Noise(InMmX / 0.28, InMmY / 0.28, Seed + 5);
      { where the ink did not take: specks, more of them where it was hardly pressed }
      var Bare := Wear * (0.18 + 0.5 * Light);
      var Taken := Between(Fibre, Bare - 0.12, Bare + 0.12);
      var Edge := EnsureRange((Ink - Around.Ink[Index]) * 1.6, 0.0, 1.0);
      var Amount := (1 - Wear * 0.5 * Light) * (1 - Wear * (1 - Taken)) + Edge * 0.18 * Wear;
      var Alpha := Round(Ink * EnsureRange(Amount, 0.0, 1.0) * Cover * 255);
      Dots[Index] := Ground or (Cardinal(EnsureRange(Alpha, 0, 255)) shl 24);
    end;
  Result := EncodeBufferToPng(Dots, Width, Height);
end;

initialization
  ReportStampDrawer := DrawReportStamp;

finalization
  ReportStampDrawer := nil;

end.
