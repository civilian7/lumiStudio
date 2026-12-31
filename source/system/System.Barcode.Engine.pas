/// <summary>
///   Barcode encoding engine: moves native results into Delphi value types. No VCL dependency.
/// </summary>
/// <remarks>
///   Warning: holds no native pointers. Right after encoding it copies the values and frees at once:
///   then caching the result or moving it between threads is safe (avoids callback lifetime problems).
/// </remarks>
unit System.Barcode.Engine;

interface

{$REGION 'uses'}
uses
  System.Barcode.Types;
{$ENDREGION}

type
  /// <summary>Barcode encoder. Stateless, so all class methods.</summary>
  TBarcodeEngine = class
  public
    /// <summary>Encodes data and returns geometry in module units.</summary>
    /// <param name="ASymbology">Symbology.</param>
    /// <param name="AData">Data to encode. Converted to UTF-8 and passed.</param>
    /// <param name="AOptions">Options. Get defaults with <c>TBarcodeOptions.Create</c>.</param>
    /// <returns>Geometry. Does not raise even on failure: look at <c>ErrorCode</c>/<c>ErrorText</c>.</returns>
    /// <remarks>
    ///   May be called off the main thread: the native call shares no state and the result is a value.
    /// </remarks>
    class function Encode(ASymbology: TBarcodeSymbology; const AData: string;
      const AOptions: TBarcodeOptions): TBarcodeGeometry; static;

    /// <summary>Encodes with default options.</summary>
    /// <param name="ASymbology">Symbology.</param>
    /// <param name="AData">Data to encode.</param>
    /// <returns>Geometry.</returns>
    class function EncodeDefault(ASymbology: TBarcodeSymbology;
      const AData: string): TBarcodeGeometry; static;

    /// <summary>Whether the native DLL can be used.</summary>
    class function IsAvailable: Boolean; static;

    /// <summary>Why the DLL cannot be used (empty string if it can).</summary>
    class function UnavailableReason: string; static;

    /// <summary>Version of the wrapped zint (e.g. '2.16.0'). Empty string without the DLL.</summary>
    class function ZintVersion: string; static;

    /// <summary>Whether a symbology is supported by this build.</summary>
    class function IsSupported(ASymbology: TBarcodeSymbology): Boolean; static;

    /// <summary>Symbology capabilities: asked of zint and returned.</summary>
    class function Caps(ASymbology: TBarcodeSymbology): TBarcodeCaps; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Barcode.Api,
  System.Lang;
{$ENDREGION}

resourcestring
  SBarcodeApiUnavailable = '바코드 엔진을 쓸 수 없습니다: %s';
  SBarcodeEmptyData = '인코딩할 데이터가 비어 있습니다.';

{ 네이티브 텍스트 풀에서 오프셋 위치의 NUL 종결 UTF-8 문자열을 읽는다. }
function PoolText(APool: PAnsiChar; AOffset: Integer): string;
begin
  if (APool = nil) or (AOffset < 0) then
  begin
    Exit('');
  end;

  Result := UTF8ToString(RawByteString(PAnsiChar(APool + AOffset)));
end;

class function TBarcodeEngine.IsAvailable: Boolean;
begin
  Result := BarcodeApiAvailable;
end;

class function TBarcodeEngine.UnavailableReason: string;
begin
  if BarcodeApiAvailable then
  begin
    Result := '';
  end
  else
  begin
    Result := BarcodeApiLoadError;
  end;
end;

class function TBarcodeEngine.ZintVersion: string;
begin
  if not BarcodeApiAvailable then
  begin
    Exit('');
  end;

  { 버전 문자열은 ASCII 지만 시스템 코드페이지를 타지 않도록 UTF-8 로 해석한다 —
    다른 문자열 경로(오류 메시지·HRT)와 규칙을 하나로 맞춘다. }
  Result := UTF8ToString(RawByteString(lumi_bc_version));
end;

class function TBarcodeEngine.IsSupported(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := BarcodeApiAvailable and
    (lumi_bc_symbology_supported(BARCODE_ZINT_ID[ASymbology]) <> 0);
end;

class function TBarcodeEngine.Caps(ASymbology: TBarcodeSymbology): TBarcodeCaps;
begin
  if not BarcodeApiAvailable then
  begin
    Exit([]);
  end;

  Result := BarcodeCapsFromBits(lumi_bc_symbology_caps(BARCODE_ZINT_ID[ASymbology]));
end;

class function TBarcodeEngine.EncodeDefault(ASymbology: TBarcodeSymbology;
  const AData: string): TBarcodeGeometry;
begin
  Result := Encode(ASymbology, AData, TBarcodeOptions.Create);
end;

class function TBarcodeEngine.Encode(ASymbology: TBarcodeSymbology;
  const AData: string; const AOptions: TBarcodeOptions): TBarcodeGeometry;
var
  LNative: PBcNativeResult;
  LOpt: TBcNativeOptions;
  LErr: array[0..BC_ERRMSG_LEN - 1] of AnsiChar;
  LUtf8: RawByteString;
  LPrimary: RawByteString;
begin
  Result := Default(TBarcodeGeometry);

  if not BarcodeApiAvailable then
  begin
    Result.ErrorCode := BC_ERROR;
    Result.ErrorText := Format(SRes(@SBarcodeApiUnavailable), [BarcodeApiLoadError]);
    Exit;
  end;

  if AData = '' then
  begin
    Result.ErrorCode := BC_ERROR;
    Result.ErrorText := SRes(@SBarcodeEmptyData);
    Exit;
  end;

  LUtf8 := UTF8Encode(AData);

  LOpt := Default(TBcNativeOptions);
  LOpt.Height := AOptions.Height;
  LOpt.WhitespaceWidth := AOptions.WhitespaceWidth;
  LOpt.WhitespaceHeight := AOptions.WhitespaceHeight;
  LOpt.BorderWidth := AOptions.BorderWidth;
  LOpt.OutputOptions := AOptions.OutputOptions;
  LOpt.InputMode := AOptions.InputMode;
  LOpt.Eci := AOptions.Eci;
  LOpt.Option1 := AOptions.Option1;
  LOpt.Option2 := AOptions.Option2;
  LOpt.Option3 := AOptions.Option3;
  LOpt.ShowHrt := Ord(AOptions.ShowText);
  { 0 이 아니라 -1 이 "zint 기본" 이다 — 셰임이 그렇게 읽는다. }
  LOpt.DotSize := -1;
  LOpt.GuardDescent := -1;
  LOpt.TextGap := -1;

  { 주의: 1차 메시지는 지역 <c>RawByteString</c> 이 소유한다 — 셰임이 호출 중에만 읽으므로
    이 함수가 끝날 때까지 살아 있으면 된다. 리터럴을 바로 캐스팅하면 임시값이 먼저
    풀려 <b>대개는 동작하고 가끔 쓰레기를 읽는다</b>. }
  LPrimary := UTF8Encode(AOptions.Primary);
  if LPrimary <> '' then
  begin
    LOpt.Primary := PAnsiChar(LPrimary);
  end;

  FillChar(LErr, SizeOf(LErr), 0);
  LNative := nil;

  Result.ErrorCode := lumi_bc_encode(BARCODE_ZINT_ID[ASymbology],
    PByte(PAnsiChar(LUtf8)), Length(LUtf8), @LOpt, LNative, @LErr[0], SizeOf(LErr));
  Result.ErrorText := UTF8ToString(RawByteString(PAnsiChar(@LErr[0])));

  if (LNative = nil) or (Result.ErrorCode >= BC_ERROR) then
  begin
    { 실패면 기하가 없다. 네이티브가 *out 을 설정하지 않으므로 해제할 것도 없다. }
    Exit;
  end;

  try
    Result.Width := LNative^.Width;
    Result.Height := LNative^.Height;
    Result.Rows := LNative^.Rows;
    Result.Columns := LNative^.Columns;

    SetLength(Result.Rects, LNative^.RectCount);
    for var I := 0 to LNative^.RectCount - 1 do
    begin
      var LR := PBcNativeRect(PByte(LNative^.Rects) + I * SizeOf(TBcNativeRect));
      Result.Rects[I].X := LR^.X;
      Result.Rects[I].Y := LR^.Y;
      Result.Rects[I].W := LR^.W;
      Result.Rects[I].H := LR^.H;
    end;

    SetLength(Result.Hexagons, LNative^.HexagonCount);
    for var I := 0 to LNative^.HexagonCount - 1 do
    begin
      var LH := PBcNativeHexagon(PByte(LNative^.Hexagons) + I * SizeOf(TBcNativeHexagon));
      Result.Hexagons[I].CX := LH^.CX;
      Result.Hexagons[I].CY := LH^.CY;
      Result.Hexagons[I].Diameter := LH^.Diameter;
      Result.Hexagons[I].Rotation := LH^.Rotation;
    end;

    SetLength(Result.Circles, LNative^.CircleCount);
    for var I := 0 to LNative^.CircleCount - 1 do
    begin
      var LC := PBcNativeCircle(PByte(LNative^.Circles) + I * SizeOf(TBcNativeCircle));
      Result.Circles[I].CX := LC^.CX;
      Result.Circles[I].CY := LC^.CY;
      Result.Circles[I].Diameter := LC^.Diameter;
      Result.Circles[I].Width := LC^.Width;
    end;

    SetLength(Result.Texts, LNative^.TextCount);
    for var I := 0 to LNative^.TextCount - 1 do
    begin
      var LT := PBcNativeText(PByte(LNative^.Texts) + I * SizeOf(TBcNativeText));
      Result.Texts[I].X := LT^.X;
      Result.Texts[I].Y := LT^.Y;
      Result.Texts[I].FontSize := LT^.FontSize;
      Result.Texts[I].Align := LT^.Align;
      Result.Texts[I].Rotation := LT^.Rotation;
      Result.Texts[I].Text := PoolText(LNative^.TextPool, LT^.TextOffset);
    end;
  finally
    { 주의: 값 복사가 끝나면 즉시 해제한다 — 포인터를 들고 나가지 않는다. }
    lumi_bc_free(LNative);
  end;
end;

end.
