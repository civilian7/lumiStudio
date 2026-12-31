unit Reporting.PictureFiles;

{ The dots of a picture without Windows' own decoders, for the reports of a server on Linux: PNG, GIF (its first
  picture) and BMP. A JPEG goes into a PDF as it is, so of one only the size is read. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ AColors: red, green, blue; AAlphas: 255 is opaque, nil when all of it is. Of a JPEG only the size: both are nil.
  False: no picture of these kinds, or a broken one }
function ReadPictureFile(const ABytes: TBytes; out AWidth, AHeight: Integer; out AColors, AAlphas: TBytes): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.ImageFiles,
  System.Math,
  System.ZLib;
{$ENDREGION}

const
  { more dots than any paper needs: a small file can ask for all the memory there is }
  MostDots = 200000000;

type
  EPictureFile = class(Exception);

  { a file's bytes; one that is not there means that the file is broken }
  TPictureBytes = record
    Bytes: TBytes;
    function At(APlace: Int64): Byte;
    function Big16(APlace: Int64): Integer;
    function Big32(APlace: Int64): Cardinal;
    function Little16(APlace: Int64): Integer;
    function Little32(APlace: Int64): Cardinal;
  end;

  TPictureDots = record
    Width, Height: Integer;
    Colors, Alphas: TBytes;
    procedure Make(AWidth, AHeight: Int64);
    procedure Put(APlace: Integer; ARed, AGreen, ABlue, AAlpha: Byte); inline;
  end;

{$REGION 'TPictureBytes, TPictureDots'}
function TPictureBytes.At(APlace: Int64): Byte;
begin
  if (APlace < 0) or (APlace >= Length(Bytes)) then
    raise EPictureFile.Create('the picture ends too early');
  Result := Bytes[APlace];
end;

function TPictureBytes.Big16(APlace: Int64): Integer;
begin
  Result := At(APlace) shl 8 or At(APlace + 1);
end;

function TPictureBytes.Big32(APlace: Int64): Cardinal;
begin
  Result := Cardinal(Big16(APlace)) shl 16 or Cardinal(Big16(APlace + 2));
end;

function TPictureBytes.Little16(APlace: Int64): Integer;
begin
  Result := At(APlace + 1) shl 8 or At(APlace);
end;

function TPictureBytes.Little32(APlace: Int64): Cardinal;
begin
  Result := Cardinal(Little16(APlace + 2)) shl 16 or Cardinal(Little16(APlace));
end;

procedure TPictureDots.Make(AWidth, AHeight: Int64);
begin
  if (AWidth <= 0) or (AHeight <= 0) or (AWidth > MostDots) or (AHeight > MostDots) or (AWidth * AHeight > MostDots) then
    raise EPictureFile.Create('the picture has no usable size');
  Width := AWidth;
  Height := AHeight;
  SetLength(Colors, AWidth * AHeight * 3);
  SetLength(Alphas, AWidth * AHeight);
end;

procedure TPictureDots.Put(APlace: Integer; ARed, AGreen, ABlue, AAlpha: Byte);
begin
  Colors[APlace * 3] := ARed;
  Colors[APlace * 3 + 1] := AGreen;
  Colors[APlace * 3 + 2] := ABlue;
  Alphas[APlace] := AAlpha;
end;
{$ENDREGION}

{$REGION 'PNG'}
function InflatedBytes(const AData: TBytes; ASize: Int64): TBytes;
begin
  var Source := autofree TBytesStream.Create(AData);
  var Reader := autofree TZDecompressionStream.Create(Source);
  SetLength(Result, ASize);
  var Done: Int64 := 0;
  try
    while Done < ASize do
    begin
      var Count := Reader.Read(Result[Done], Min(ASize - Done, 1 shl 20));
      if Count <= 0 then
        Break;
      Inc(Done, Count);
    end;
  except
    { a file cut short: what came before is shown, as every program does }
    on Error: EStreamError do
      if Done = 0 then
        raise;
    on Error: EZLibError do
      if Done = 0 then
        raise;
  end;
  if Done = 0 then
    raise EPictureFile.Create('the PNG has no dots');
end;

{ a row as it was before its filter (ISO/IEC 15948, 9): ARow is written over; APlace - AStride is the row above }
procedure Unfilter(var ARaw: TBytes; APlace, AStride: Int64; ABytesPerDot, AFilter: Integer; AIsFirst: Boolean);
begin
  if AFilter > 4 then
    raise EPictureFile.Create('the PNG has an unknown filter');
  for var I := 0 to Integer(AStride) - 1 do
  begin
    var Left := if I >= ABytesPerDot then Integer(ARaw[APlace + I - ABytesPerDot]) else 0;
    { the filter's own byte stands between two rows }
    var Up := if AIsFirst then 0 else Integer(ARaw[APlace + I - AStride - 1]);
    var UpLeft := if AIsFirst or (I < ABytesPerDot) then 0 else Integer(ARaw[APlace + I - AStride - 1 - ABytesPerDot]);
    var Guess := 0;
    case AFilter of
      1: Guess := Left;
      2: Guess := Up;
      3: Guess := (Left + Up) div 2;
      4:
      begin
        var ToLeft := Abs(Up - UpLeft);
        var ToUp := Abs(Left - UpLeft);
        var ToUpLeft := Abs(Left + Up - 2 * UpLeft);
        Guess := if (ToLeft <= ToUp) and (ToLeft <= ToUpLeft) then Left else if ToUp <= ToUpLeft then Up else UpLeft;
      end;
    end;
    ARaw[APlace + I] := (ARaw[APlace + I] + Guess) and $FF;
  end;
end;

procedure ReadPng(const AFile: TPictureBytes; var ADots: TPictureDots);
const
  { Adam7: where each pass begins and how far its dots are apart; the last line: a picture that is not interlaced }
  Passes: array[0..7] of array[0..3] of Integer = ((0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4),
    (1, 0, 2, 2), (0, 1, 1, 2), (0, 0, 1, 1));
begin
  ADots.Make(AFile.Big32(16), AFile.Big32(20));
  var Depth: Integer := AFile.At(24);
  var Kind: Integer := AFile.At(25);
  var IsInterlaced := AFile.At(28) = 1;
  var Channels := 0;
  case Kind of
    0, 3: Channels := 1;
    2: Channels := 3;
    4: Channels := 2;
    6: Channels := 4;
  end;
  if (Channels = 0) or not (Depth in [1, 2, 4, 8, 16]) or ((Channels > 1) and (Depth < 8)) or
    ((Kind = 3) and (Depth = 16)) then
    raise EPictureFile.Create('the PNG has an unknown kind of colours');

  var Palette, Clear: TBytes;
  var Data := autofree TBytesStream.Create;
  var Place: Int64 := 8;
  while Place + 12 <= Length(AFile.Bytes) do
  begin
    var Size: Int64 := AFile.Big32(Place);
    var Tag := AFile.Big32(Place + 4);
    Size := Min(Size, Length(AFile.Bytes) - Place - 8);
    case Tag of
      $504C5445 {PLTE}: Palette := Copy(AFile.Bytes, Place + 8, Size);
      $74524E53 {tRNS}: Clear := Copy(AFile.Bytes, Place + 8, Size);
      $49444154 {IDAT}:
        if Size > 0 then
          Data.WriteBuffer(AFile.Bytes[Place + 8], Size);
      $49454E44 {IEND}: Break;
    end;
    Inc(Place, 12 + Size);
  end;
  if (Kind = 3) and (Palette = nil) then
    raise EPictureFile.Create('the PNG has no palette');

  var FirstPass := if IsInterlaced then 0 else 7;
  var LastPass := if IsInterlaced then 6 else 7;
  var Total: Int64 := 0;
  for var I := FirstPass to LastPass do
  begin
    var Across: Int64 := (ADots.Width - Passes[I][0] + Passes[I][2] - 1) div Passes[I][2];
    var Down: Int64 := (ADots.Height - Passes[I][1] + Passes[I][3] - 1) div Passes[I][3];
    if (Across > 0) and (Down > 0) then
      Inc(Total, ((Across * Channels * Depth + 7) div 8 + 1) * Down);
  end;
  var Raw := InflatedBytes(Copy(Data.Bytes, 0, Data.Size), Total);

  { the one colour that is clear, in a picture without an alpha of its own }
  var ClearIsKnown := (Kind in [0, 2]) and (Length(Clear) >= Channels * 2);
  var ClearValues: array[0..2] of Integer := (0, 0, 0);
  if ClearIsKnown then
    for var I := 0 to Channels - 1 do
      ClearValues[I] := (Clear[I * 2] shl 8 or Clear[I * 2 + 1]) and ((1 shl Depth) - 1);

  var BytesPerDot := Max(Channels * Depth div 8, 1);
  var Highest := (1 shl Depth) - 1;
  var Start: Int64 := 0;
  for var I := FirstPass to LastPass do
  begin
    var Across: Int64 := (ADots.Width - Passes[I][0] + Passes[I][2] - 1) div Passes[I][2];
    var Down: Int64 := (ADots.Height - Passes[I][1] + Passes[I][3] - 1) div Passes[I][3];
    if (Across <= 0) or (Down <= 0) then
      Continue;
    var Stride := (Across * Channels * Depth + 7) div 8;
    for var J := 0 to Integer(Down) - 1 do
    begin
      Unfilter(Raw, Start + 1, Stride, BytesPerDot, Raw[Start], J = 0);
      for var K := 0 to Integer(Across) - 1 do
      begin
        var Values: array[0..3] of Integer;
        for var Channel := 0 to Channels - 1 do
          case Depth of
            8: Values[Channel] := Raw[Start + 1 + K * Channels + Channel];
            16: Values[Channel] := Raw[Start + 1 + (K * Channels + Channel) * 2] shl 8 or
              Raw[Start + 2 + (K * Channels + Channel) * 2];
          else
            Values[Channel] := Raw[Start + 1 + K * Depth div 8] shr (8 - Depth - K * Depth mod 8) and Highest;
          end;

        var IsClear := ClearIsKnown;
        for var Channel := 0 to Channels - 1 do
          IsClear := IsClear and (Values[Channel] = ClearValues[Channel]);
        var Dot := (Passes[I][1] + J * Passes[I][3]) * ADots.Width + Passes[I][0] + K * Passes[I][2];
        if Kind = 3 then
        begin
          var Entry := Values[0];
          if Entry * 3 + 2 >= Length(Palette) then
            Entry := 0;
          ADots.Put(Dot, Palette[Entry * 3], Palette[Entry * 3 + 1], Palette[Entry * 3 + 2],
            if Entry < Length(Clear) then Clear[Entry] else 255);
          Continue;
        end;

        for var Channel := 0 to Channels - 1 do
          Values[Channel] := (Values[Channel] * 255 + Highest div 2) div Highest;
        var Alpha := if Kind = 4 then Values[1] else if Kind = 6 then Values[3] else if IsClear then 0 else 255;
        if Kind in [0, 4] then
          ADots.Put(Dot, Values[0], Values[0], Values[0], Alpha)
        else
          ADots.Put(Dot, Values[0], Values[1], Values[2], Alpha);
      end;
      Inc(Start, Stride + 1);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'GIF'}
{ the numbers of the colours, by LZW with codes that grow to 12 bits }
function GifIndexes(const AData: TBytes; ABits, ACount: Integer): TBytes;
var
  Before: array[0..4095] of Integer;
  Last, First: array[0..4095] of Byte;
  Text: array[0..4095] of Byte;
begin
  if not (ABits in [1..11]) then
    raise EPictureFile.Create('the GIF has an unknown code size');
  SetLength(Result, ACount);
  var ClearCode := 1 shl ABits;
  for var I := 0 to ClearCode - 1 do
  begin
    Before[I] := -1;
    Last[I] := I and $FF;
    First[I] := I and $FF;
  end;

  var Next := ClearCode + 2;
  var CodeBits := ABits + 1;
  var Previous := -1;
  var Held: Cardinal := 0;
  var HeldBits := 0;
  var Place := 0;
  var Written := 0;
  while Written < ACount do
  begin
    while HeldBits < CodeBits do
    begin
      { cut short: what is there is shown, as every program does }
      if Place >= Length(AData) then
        Exit;
      Held := Held or Cardinal(AData[Place]) shl HeldBits;
      Inc(HeldBits, 8);
      Inc(Place);
    end;
    var Code := Integer(Held and ((1 shl CodeBits) - 1));
    Held := Held shr CodeBits;
    Dec(HeldBits, CodeBits);

    if Code = ClearCode then
    begin
      Next := ClearCode + 2;
      CodeBits := ABits + 1;
      Previous := -1;
      Continue;
    end;
    if Code = ClearCode + 1 then
      Exit;
    if (Code > Next) or ((Code = Next) and (Previous < 0)) then
      raise EPictureFile.Create('the GIF is broken');

    { a code that is only being made: the one before and its own first colour }
    var Shown := if Code = Next then Previous else Code;
    if (Previous >= 0) and (Next < 4096) then
    begin
      Before[Next] := Previous;
      First[Next] := First[Previous];
      Last[Next] := First[Shown];
      Inc(Next);
      if (Next = 1 shl CodeBits) and (CodeBits < 12) then
        Inc(CodeBits);
      Shown := Code;
    end
    else if Code >= Next then
      raise EPictureFile.Create('the GIF is broken');
    var Count := 0;
    var Walked := Shown;
    while Walked >= 0 do
    begin
      Text[Count] := Last[Walked];
      Inc(Count);
      Walked := Before[Walked];
    end;
    while (Count > 0) and (Written < ACount) do
    begin
      Dec(Count);
      Result[Written] := Text[Count];
      Inc(Written);
    end;
    Previous := Code;
  end;
end;

procedure ReadGif(const AFile: TPictureBytes; var ADots: TPictureDots);
const
  Starts: array[0..3] of Integer = (0, 4, 2, 1);
  Steps: array[0..3] of Integer = (8, 8, 4, 2);
begin
  var Flags := AFile.At(10);
  var Palette: Int64 := 13;
  var Colors := if Flags and $80 <> 0 then 2 shl (Flags and 7) else 0;
  var Place: Int64 := 13 + Colors * 3;
  var Clear := -1;
  while AFile.At(Place) <> $2C do
  begin
    if AFile.At(Place) <> $21 then
      raise EPictureFile.Create('the GIF has no picture');
    if (AFile.At(Place + 1) = $F9) and (AFile.At(Place + 3) and 1 <> 0) then
      Clear := AFile.At(Place + 6);
    Inc(Place, 2);
    while AFile.At(Place) <> 0 do
      Inc(Place, AFile.At(Place) + 1);
    Inc(Place);
  end;

  ADots.Make(AFile.Little16(Place + 5), AFile.Little16(Place + 7));
  Flags := AFile.At(Place + 9);
  Inc(Place, 10);
  if Flags and $80 <> 0 then
  begin
    Palette := Place;
    Colors := 2 shl (Flags and 7);
    Inc(Place, Colors * 3);
  end;
  var Bits := AFile.At(Place);
  Inc(Place);
  var Data := autofree TBytesStream.Create;
  while (Place < Length(AFile.Bytes)) and (AFile.At(Place) <> 0) do
  begin
    var Size := Min(Int64(AFile.At(Place)), Length(AFile.Bytes) - Place - 1);
    if Size > 0 then
      Data.WriteBuffer(AFile.Bytes[Place + 1], Size);
    Inc(Place, Size + 1);
  end;

  var Indexes := GifIndexes(Copy(Data.Bytes, 0, Data.Size), Bits, ADots.Width * ADots.Height);
  var Source := 0;
  for var I := 0 to (if Flags and $40 <> 0 then 3 else 0) do
  begin
    var Row := if Flags and $40 <> 0 then Starts[I] else 0;
    while Row < ADots.Height do
    begin
      for var J := 0 to ADots.Width - 1 do
      begin
        var Entry: Integer := Indexes[Source];
        Inc(Source);
        if Entry >= Colors then
          ADots.Put(Row * ADots.Width + J, 0, 0, 0, if Entry = Clear then 0 else 255)
        else
          ADots.Put(Row * ADots.Width + J, AFile.At(Palette + Entry * 3), AFile.At(Palette + Entry * 3 + 1),
            AFile.At(Palette + Entry * 3 + 2), if Entry = Clear then 0 else 255);
      end;
      Inc(Row, if Flags and $40 <> 0 then Steps[I] else 1);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'BMP'}
{ a colour's part of a dot, its bits told by AMask, as 0..255 }
function MaskedPart(AValue, AMask: Cardinal): Byte;
begin
  if AMask = 0 then
    Exit(0);
  while AMask and 1 = 0 do
  begin
    AMask := AMask shr 1;
    AValue := AValue shr 1;
  end;
  Result := (UInt64(AValue and AMask) * 255 + AMask div 2) div AMask;
end;

{ the numbers of the colours of a run-length encoded one (4 or 8 bits), the rows from the bottom }
function RunLengthIndexes(const AFile: TPictureBytes; APlace: Int64; ABits, AWidth, AHeight: Integer): TBytes;
begin
  SetLength(Result, AWidth * AHeight);
  var Column := 0;
  var Row := 0;
  while Row < AHeight do
  begin
    var Count: Integer := AFile.At(APlace);
    var Value: Integer := AFile.At(APlace + 1);
    Inc(APlace, 2);
    if Count > 0 then
    begin
      for var I := 0 to Count - 1 do
      begin
        if Column < AWidth then
          Result[Row * AWidth + Column] := if ABits = 8 then Value else if I and 1 = 0 then Value shr 4 else Value and 15;
        Inc(Column);
      end;
      Continue;
    end;
    case Value of
      0:
      begin
        Column := 0;
        Inc(Row);
      end;
      1: Exit;
      2:
      begin
        Inc(Column, AFile.At(APlace));
        Inc(Row, AFile.At(APlace + 1));
        Inc(APlace, 2);
      end;
    else
      for var I := 0 to Value - 1 do
      begin
        var Part: Integer := if ABits = 8 then AFile.At(APlace + I) else AFile.At(APlace + I div 2);
        if ABits = 4 then
          Part := if I and 1 = 0 then Part shr 4 else Part and 15;
        if Column < AWidth then
          Result[Row * AWidth + Column] := Part;
        Inc(Column);
      end;
      { to an even place }
      Inc(APlace, (if ABits = 8 then Value + 1 else (Value + 1) div 2 + 1) and not 1);
    end;
  end;
end;

procedure ReadBmp(const AFile: TPictureBytes; var ADots: TPictureDots);
begin
  var Start: Int64 := AFile.Little32(10);
  var HeaderSize: Int64 := AFile.Little32(14);
  var IsOld := HeaderSize = 12;
  var Down: Int64 := if IsOld then AFile.Little16(20) else Integer(AFile.Little32(22));
  ADots.Make(if IsOld then Int64(AFile.Little16(18)) else Int64(Integer(AFile.Little32(18))), Abs(Down));
  var Bits := AFile.Little16(if IsOld then 24 else 28);
  var Packing: Cardinal := if IsOld then 0 else AFile.Little32(30);
  if not (Bits in [1, 4, 8, 16, 24, 32]) or not (Packing in [0..3, 6]) or ((Packing = 1) and (Bits <> 8)) or
    ((Packing = 2) and (Bits <> 4)) or ((Packing in [3, 6]) and not (Bits in [16, 32])) then
    raise EPictureFile.Create('the BMP is of an unknown kind');

  var Masks: array[0..3] of Cardinal;
  Masks[0] := if Bits = 16 then $7C00 else $FF0000;
  Masks[1] := if Bits = 16 then $3E0 else $FF00;
  Masks[2] := if Bits = 16 then $1F else $FF;
  Masks[3] := 0;
  if Packing in [3, 6] then
    for var I := 0 to (if (HeaderSize >= 56) or (Packing = 6) then 3 else 2) do
      Masks[I] := AFile.Little32(54 + I * 4);

  var Palette := 14 + HeaderSize;
  var EntrySize := if IsOld then 3 else 4;
  var Colors: Int64 := 0;
  if Bits <= 8 then
  begin
    Colors := if IsOld then 0 else AFile.Little32(46);
    if (Colors <= 0) or (Colors > 1 shl Bits) then
      Colors := 1 shl Bits;
  end;

  var Indexes: TBytes;
  if Packing in [1, 2] then
    Indexes := RunLengthIndexes(AFile, Start, Bits, ADots.Width, ADots.Height);
  var Stride := (Int64(ADots.Width) * Bits + 31) div 32 * 4;
  for var I := 0 to ADots.Height - 1 do
  begin
    var Row := Start + Stride * I;
    var Target := (if Down < 0 then I else ADots.Height - 1 - I) * ADots.Width;
    for var J := 0 to ADots.Width - 1 do
    begin
      if Bits <= 8 then
      begin
        var Entry: Int64 := if Indexes <> nil then Indexes[I * ADots.Width + J] else
          AFile.At(Row + Int64(J) * Bits div 8) shr (8 - Bits - J * Bits mod 8) and ((1 shl Bits) - 1);
        if Entry >= Colors then
          Entry := 0;
        ADots.Put(Target + J, AFile.At(Palette + Entry * EntrySize + 2), AFile.At(Palette + Entry * EntrySize + 1),
          AFile.At(Palette + Entry * EntrySize), 255);
      end
      else if Bits = 24 then
        ADots.Put(Target + J, AFile.At(Row + J * 3 + 2), AFile.At(Row + J * 3 + 1), AFile.At(Row + J * 3), 255)
      else
      begin
        var Value: Cardinal := if Bits = 16 then AFile.Little16(Row + J * 2) else AFile.Little32(Row + Int64(J) * 4);
        ADots.Put(Target + J, MaskedPart(Value, Masks[0]), MaskedPart(Value, Masks[1]), MaskedPart(Value, Masks[2]),
          if Masks[3] = 0 then 255 else MaskedPart(Value, Masks[3]));
      end;
    end;
  end;
end;
{$ENDREGION}

procedure ReadJpegSize(const AFile: TPictureBytes; out AWidth, AHeight: Integer);
begin
  var Place: Int64 := 2;
  repeat
    if AFile.At(Place) <> $FF then
      raise EPictureFile.Create('the JPEG is broken');
    var Marker := AFile.At(Place + 1);
    { any number of $FF may stand before a marker }
    if Marker = $FF then
    begin
      Inc(Place);
      Continue;
    end;
    if (Marker in [$C0..$CF]) and not (Marker in [$C4, $C8, $CC]) then
    begin
      AHeight := AFile.Big16(Place + 5);
      AWidth := AFile.Big16(Place + 7);
      if (AWidth = 0) or (AHeight = 0) then
        raise EPictureFile.Create('the JPEG has no size');
      Exit;
    end;
    Inc(Place, 2 + AFile.Big16(Place + 2));
  until False;
end;

function ReadPictureFile(const ABytes: TBytes; out AWidth, AHeight: Integer; out AColors, AAlphas: TBytes): Boolean;
begin
  Result := False;
  AWidth := 0;
  AHeight := 0;
  AColors := nil;
  AAlphas := nil;
  var Source: TPictureBytes;
  Source.Bytes := ABytes;
  var Dots := Default(TPictureDots);
  try
    case ImageFileKindOf(ABytes) of
      ikPng: ReadPng(Source, Dots);
      ikGif: ReadGif(Source, Dots);
      ikBmp: ReadBmp(Source, Dots);
      ikJpeg:
      begin
        ReadJpegSize(Source, AWidth, AHeight);
        Exit(True);
      end;
    else
      Exit;
    end;
  except
    { a picture somebody gave: a broken one is told by the result }
    on Error: EPictureFile do
      Exit;
    on Error: EStreamError do
      Exit;
    on Error: EZLibError do
      Exit;
  end;

  AWidth := Dots.Width;
  AHeight := Dots.Height;
  AColors := Dots.Colors;
  for var Alpha in Dots.Alphas do
    if Alpha <> 255 then
    begin
      AAlphas := Dots.Alphas;
      Break;
    end;
  Result := True;
end;

end.
