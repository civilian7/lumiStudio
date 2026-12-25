unit LumiTrace;

{ A small picture of points as shapes: the icon of a Delphi button or image list as an SVG text, which stays sharp at any
  scale. Colors that are nearly the same become one. Every color's points are blurred a little on a finer grid; where
  its value is the highest the place is its, which rounds the stairs of a slanted edge and keeps straight ones. The
  outline of each area is a path. A point alone, or the end of a line, weighs more: it would vanish otherwise. }

interface

type
  { a picture: $AARRGGBB, from the top row down }
  TPointPicture = record
    Width, Height: Integer;
    Points: TArray<Cardinal>;
    function IsEmpty: Boolean;
    { a part of it; what is outside is clear }
    function Part(ALeft, ATop, AWidth, AHeight: Integer): TPointPicture;
  end;

{ the picture as an SVG; '' for one without a point to be seen }
function TraceSvg(const APicture: TPointPicture): string;

implementation

uses
  System.SysUtils, System.Math;

const
  { places a point has on the finer grid, along a side }
  Fine = 8;
  { how near colors are one, as a distance in red, green, blue and a half of alpha }
  Nearness = 26;

type
  TPlace = record
    X, Y: Integer;
  end;

  TShade = record
    Red, Green, Blue, Alpha: Double;
    Count: Integer;
    { the one it went into; itself }
    Into: Integer;
  end;

function TPointPicture.IsEmpty: Boolean;
begin
  Result := (Width <= 0) or (Height <= 0);
  if Result then
    Exit;
  for var Point in Points do
    if (Point shr 24) >= 16 then
      Exit;
  Result := True;
end;

function TPointPicture.Part(ALeft, ATop, AWidth, AHeight: Integer): TPointPicture;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.Points := nil;
  SetLength(Result.Points, AWidth * AHeight);
  for var Y := 0 to AHeight - 1 do
    for var X := 0 to AWidth - 1 do
      if (ALeft + X >= 0) and (ATop + Y >= 0) and (ALeft + X < Width) and (ATop + Y < Height) then
        Result.Points[Y * AWidth + X] := Points[(ATop + Y) * Width + ALeft + X];
end;

{ the shades of a picture, and which one each point has; -1: not seen }
function ShadesOf(const APicture: TPointPicture; out AShadeOf: TArray<Integer>): TArray<TShade>;

  function Distance(const AOne, AOther: TShade): Double;
  begin
    Result := Sqrt(Sqr(AOne.Red - AOther.Red) + Sqr(AOne.Green - AOther.Green) + Sqr(AOne.Blue - AOther.Blue) + Sqr((AOne.Alpha - AOther.Alpha) / 2));
  end;

begin
  Result := nil;
  AShadeOf := nil;
  SetLength(AShadeOf, Length(APicture.Points));
  var Colors: TArray<Cardinal> := nil;
  for var I := 0 to High(APicture.Points) do
  begin
    var Point := APicture.Points[I];
    AShadeOf[I] := -1;
    if (Point shr 24) < 16 then
      Continue;
    var At := 0;
    while (At < Length(Colors)) and (Colors[At] <> Point) do
      Inc(At);
    if At = Length(Colors) then
    begin
      Colors := Colors + [Point];
      var Shade: TShade;
      Shade.Red := (Point shr 16) and $FF;
      Shade.Green := (Point shr 8) and $FF;
      Shade.Blue := Point and $FF;
      Shade.Alpha := Point shr 24;
      Shade.Count := 0;
      Shade.Into := At;
      Result := Result + [Shade];
    end;
    Inc(Result[At].Count);
    AShadeOf[I] := At;
  end;

  { the two nearest become one, until none are near }
  while True do
  begin
    var Best := 1.0 * Nearness;
    var One := -1;
    var Other := -1;
    for var I := 0 to High(Result) do
      if Result[I].Into = I then
        for var J := I + 1 to High(Result) do
          if (Result[J].Into = J) and (Distance(Result[I], Result[J]) < Best) then
          begin
            Best := Distance(Result[I], Result[J]);
            One := I;
            Other := J;
          end;
    if One < 0 then
      Break;
    var Whole := Result[One].Count + Result[Other].Count;
    var Share := Result[One].Count / Whole;
    Result[One].Red := Result[One].Red * Share + Result[Other].Red * (1 - Share);
    Result[One].Green := Result[One].Green * Share + Result[Other].Green * (1 - Share);
    Result[One].Blue := Result[One].Blue * Share + Result[Other].Blue * (1 - Share);
    Result[One].Alpha := Result[One].Alpha * Share + Result[Other].Alpha * (1 - Share);
    Result[One].Count := Whole;
    Result[Other].Into := One;
  end;
  for var I := 0 to High(AShadeOf) do
    if AShadeOf[I] >= 0 then
      while Result[AShadeOf[I]].Into <> AShadeOf[I] do
        AShadeOf[I] := Result[AShadeOf[I]].Into;
end;

{ which shade each place of the finer grid has }
function FineShades(const APicture: TPointPicture; const AShadeOf: TArray<Integer>; AShadeCount: Integer): TArray<Integer>;
const
  Reach = 2 * Fine;
var
  Weights: array[-Reach..Reach] of Double;
begin
  var Sum: Double := 0;
  for var I := -Reach to Reach do
  begin
    Weights[I] := Exp(-Sqr(I / (0.55 * Fine)) / 2);
    Sum := Sum + Weights[I];
  end;
  for var I := -Reach to Reach do
    Weights[I] := Weights[I] / Sum;

  var Width := APicture.Width;
  var Height := APicture.Height;
  var FineWidth := Width * Fine;
  var FineHeight := Height * Fine;
  Result := nil;
  SetLength(Result, FineWidth * FineHeight);
  var Highest: TArray<Double> := nil;
  SetLength(Highest, Length(Result));
  var Across: TArray<Double> := nil;
  SetLength(Across, FineWidth * Height);
  var Mine: TArray<Double> := nil;
  SetLength(Mine, Width * Height);

  for var Shade := -1 to AShadeCount - 1 do
  begin
    var IsUsed := False;
    for var Y := 0 to Height - 1 do
      for var X := 0 to Width - 1 do
      begin
        Mine[Y * Width + X] := 0;
        if AShadeOf[Y * Width + X] <> Shade then
          Continue;
        IsUsed := True;
        var Beside := 0;
        for var DownBy := -1 to 1 do
          for var RightBy := -1 to 1 do
            if ((DownBy <> 0) or (RightBy <> 0)) and InRange(X + RightBy, 0, Width - 1) and InRange(Y + DownBy, 0, Height - 1) and
              (AShadeOf[(Y + DownBy) * Width + X + RightBy] = Shade) then
              Inc(Beside);
        Mine[Y * Width + X] := if Shade < 0 then 1.0 else if Beside = 0 then 1.8 else if Beside = 1 then 1.5 else if Beside = 2 then 1.2 else 1.0;
      end;
    if not IsUsed then
      Continue;

    for var Y := 0 to Height - 1 do
      for var X := 0 to FineWidth - 1 do
      begin
        var Value: Double := 0;
        for var I := -Reach to Reach do
          Value := Value + Weights[I] * Mine[Y * Width + EnsureRange(X + I, 0, FineWidth - 1) div Fine];
        Across[Y * FineWidth + X] := Value;
      end;
    for var X := 0 to FineWidth - 1 do
      for var Y := 0 to FineHeight - 1 do
      begin
        var Value: Double := 0;
        for var I := -Reach to Reach do
          Value := Value + Weights[I] * Across[EnsureRange(Y + I, 0, FineHeight - 1) div Fine * FineWidth + X];
        var At := Y * FineWidth + X;
        if (Shade = -1) or (Value > Highest[At]) then
        begin
          Highest[At] := Value;
          Result[At] := Shade;
        end;
      end;
  end;
  { nothing is clear: the first shade began at nothing }
  for var I := 0 to High(Highest) do
    if Highest[I] = 0 then
      Result[I] := -1;
end;

{ the corners an outline needs: those farther than ATolerance from the line without them }
function Simple(const APlaces: TArray<TPlace>; ATolerance: Double): TArray<TPlace>;

  procedure Keep(const AStays: TArray<Boolean>; AFrom, ATo: Integer);
  begin
    var Farthest := ATolerance;
    var At := -1;
    var First := APlaces[AFrom];
    var Last := APlaces[ATo mod Length(APlaces)];
    var Span := Sqrt(Sqr(1.0 * (Last.X - First.X)) + Sqr(1.0 * (Last.Y - First.Y)));
    for var I := AFrom + 1 to ATo - 1 do
    begin
      var Away := if Span = 0 then Sqrt(Sqr(1.0 * (APlaces[I].X - First.X)) + Sqr(1.0 * (APlaces[I].Y - First.Y)))
        else Abs(1.0 * (Last.X - First.X) * (First.Y - APlaces[I].Y) - 1.0 * (First.X - APlaces[I].X) * (Last.Y - First.Y)) / Span;
      if Away > Farthest then
      begin
        Farthest := Away;
        At := I;
      end;
    end;
    if At < 0 then
      Exit;
    AStays[At] := True;
    Keep(AStays, AFrom, At);
    Keep(AStays, At, ATo);
  end;

begin
  { a closed line: from its first place to the one farthest from it, and back }
  var Opposite := 0;
  var Farthest: Int64 := -1;
  for var I := 1 to High(APlaces) do
  begin
    var Away := Sqr(Int64(APlaces[I].X - APlaces[0].X)) + Sqr(Int64(APlaces[I].Y - APlaces[0].Y));
    if Away > Farthest then
    begin
      Farthest := Away;
      Opposite := I;
    end;
  end;
  var Stays: TArray<Boolean> := nil;
  SetLength(Stays, Length(APlaces));
  Stays[0] := True;
  Stays[Opposite] := True;
  Keep(Stays, 0, Opposite);
  Keep(Stays, Opposite, Length(APlaces));
  Result := nil;
  for var I := 0 to High(APlaces) do
    if Stays[I] then
      Result := Result + [APlaces[I]];
end;

function TraceSvg(const APicture: TPointPicture): string;
type
  { the way an outline goes on from a corner, its area at the right hand }
  TWay = (wyRight, wyDown, wyLeft, wyUp);
const
  StepX: array[TWay] of Integer = (1, 0, -1, 0);
  StepY: array[TWay] of Integer = (0, 1, 0, -1);
begin
  Result := '';
  if APicture.IsEmpty then
    Exit;
  var ShadeOf: TArray<Integer>;
  var Shades := ShadesOf(APicture, ShadeOf);
  var Grid := FineShades(APicture, ShadeOf, Length(Shades));
  var Width := APicture.Width * Fine;
  var Height := APicture.Height * Fine;

  { the largest first: a later one lies over the edge of those before it }
  var Order: TArray<Integer> := nil;
  for var I := 0 to High(Shades) do
    if Shades[I].Into = I then
    begin
      var At := Length(Order);
      while (At > 0) and (Shades[Order[At - 1]].Count < Shades[I].Count) do
        Dec(At);
      Insert(I, Order, At);
    end;
  var Rank: TArray<Integer> := nil;
  SetLength(Rank, Length(Shades));
  for var I := 0 to High(Order) do
    Rank[Order[I]] := I;

  var Format := TFormatSettings.Invariant;
  var Paths := '';
  var Inside: TArray<Boolean> := nil;
  SetLength(Inside, Length(Grid));
  for var Shade in Order do
  begin
    var IsSolid := Shades[Shade].Alpha > 250;
    for var Y := 0 to Height - 1 do
      for var X := 0 to Width - 1 do
      begin
        var At := Y * Width + X;
        Inside[At] := Grid[At] = Shade;
        { a little under those that come later, or a light line shows between them }
        if not Inside[At] and IsSolid and (Grid[At] >= 0) and (Rank[Grid[At]] > Rank[Shade]) and (Shades[Grid[At]].Alpha > 250) then
          Inside[At] := ((X > 0) and (Grid[At - 1] = Shade)) or ((X < Width - 1) and (Grid[At + 1] = Shade)) or
            ((Y > 0) and (Grid[At - Width] = Shade)) or ((Y < Height - 1) and (Grid[At + Width] = Shade));
      end;

    var IsIn := function(AX, AY: Integer): Boolean
      begin
        Result := (AX >= 0) and (AY >= 0) and (AX < Width) and (AY < Height) and Inside[AY * Width + AX];
      end;

    { every upper edge belongs to one outline, taken once }
    var Taken: TArray<Boolean> := nil;
    SetLength(Taken, Length(Grid));
    var Line := '';
    for var StartY := 0 to Height - 1 do
      for var StartX := 0 to Width - 1 do
      begin
        if Taken[StartY * Width + StartX] or not IsIn(StartX, StartY) or IsIn(StartX, StartY - 1) then
          Continue;
        var Places: TArray<TPlace> := nil;
        var Count := 0;
        var X := StartX;
        var Y := StartY;
        var Way := wyRight;
        repeat
          if Way = wyRight then
            Taken[Y * Width + X] := True;
          Inc(X, StepX[Way]);
          Inc(Y, StepY[Way]);
          { the cells before the corner, at the left and the right hand of the way }
          var IsLeft: Boolean;
          var IsRight: Boolean;
          case Way of
            wyRight:
              begin
                IsLeft := IsIn(X, Y - 1);
                IsRight := IsIn(X, Y);
              end;
            wyDown:
              begin
                IsLeft := IsIn(X, Y);
                IsRight := IsIn(X - 1, Y);
              end;
            wyLeft:
              begin
                IsLeft := IsIn(X - 1, Y);
                IsRight := IsIn(X - 1, Y - 1);
              end;
          else
            IsLeft := IsIn(X - 1, Y - 1);
            IsRight := IsIn(X, Y - 1);
          end;
          var Next := if not IsRight then TWay((Ord(Way) + 1) mod 4) else if IsLeft then TWay((Ord(Way) + 3) mod 4) else Way;
          if Count = Length(Places) then
            SetLength(Places, Count * 2 + 16);
          Places[Count].X := X;
          Places[Count].Y := Y;
          Inc(Count);
          Way := Next;
        until (X = StartX) and (Y = StartY) and (Way = wyRight);
        SetLength(Places, Count);
        Places := Simple(Places, 0.8);
        if Length(Places) < 3 then
          Continue;
        for var I := 0 to High(Places) do
          Line := Line + (if I = 0 then 'M' else 'L') + FloatToStr(RoundTo(Places[I].X / Fine, -2), Format) + ' ' + FloatToStr(RoundTo(Places[I].Y / Fine, -2), Format);
        Line := Line + 'Z';
      end;
    if Line = '' then
      Continue;
    Paths := Paths + '<path fill="#' + IntToHex(Round(Shades[Shade].Red), 2) + IntToHex(Round(Shades[Shade].Green), 2) + IntToHex(Round(Shades[Shade].Blue), 2) + '"' +
      (if IsSolid then '' else ' fill-opacity="' + FloatToStr(RoundTo(Shades[Shade].Alpha / 255, -2), Format) + '"') + ' fill-rule="evenodd" d="' + Line + '"/>'#10;
  end;
  if Paths = '' then
    Exit;
  Result := '<svg xmlns="http://www.w3.org/2000/svg" width="' + IntToStr(APicture.Width) + '" height="' + IntToStr(APicture.Height) + '" viewBox="0 0 ' + IntToStr(APicture.Width) + ' ' +
    IntToStr(APicture.Height) + '">'#10 + Paths + '</svg>'#10;
end;

end.
