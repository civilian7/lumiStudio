/// <summary>
///   바코드 인코딩 엔진 — 네이티브 결과를 델파이 값 타입으로 옮긴다. VCL 무의존.
/// </summary>
/// <remarks>
///   주의: 네이티브 포인터를 들고 있지 않는다. 인코딩 직후 <b>값 복사</b>하고 즉시 해제한다 —
///   그래야 결과를 캐시하거나 스레드 사이로 옮겨도 안전하다(sc_html·sc_quickjs 에서
///   콜백 수명 문제를 겪은 전례를 따르지 않는다).
/// </remarks>
unit Vcl.Barcode.Engine;

interface

{$REGION 'uses'}
uses
  Vcl.Barcode.Types;
{$ENDREGION}

type
  /// <summary>바코드 인코더. 상태가 없어 전부 class 메서드다.</summary>
  TBarcodeEngine = class
  public
    /// <summary>데이터를 인코딩해 모듈 단위 기하를 돌려줍니다.</summary>
    /// <param name="ASymbology">심볼로지.</param>
    /// <param name="AData">인코딩할 데이터. UTF-8 로 변환해 넘긴다.</param>
    /// <param name="AOptions">옵션. <c>TBarcodeOptions.Create</c> 로 기본값을 얻는다.</param>
    /// <returns>기하. 실패해도 <b>예외를 던지지 않는다</b> — <c>ErrorCode</c>/<c>ErrorText</c> 를 본다.</returns>
    /// <remarks>
    ///   메인 스레드가 아니어도 된다 — 네이티브 호출은 상태를 공유하지 않고 결과는 값이다.
    /// </remarks>
    class function Encode(ASymbology: TBarcodeSymbology; const AData: string;
      const AOptions: TBarcodeOptions): TBarcodeGeometry; static;

    /// <summary>기본 옵션으로 인코딩합니다.</summary>
    /// <param name="ASymbology">심볼로지.</param>
    /// <param name="AData">인코딩할 데이터.</param>
    /// <returns>기하.</returns>
    class function EncodeDefault(ASymbology: TBarcodeSymbology;
      const AData: string): TBarcodeGeometry; static;

    /// <summary>네이티브 DLL 을 쓸 수 있는지.</summary>
    class function IsAvailable: Boolean; static;

    /// <summary>DLL 을 못 쓸 때의 사유(쓸 수 있으면 빈 문자열).</summary>
    class function UnavailableReason: string; static;

    /// <summary>감싼 zint 버전(예: '2.16.0'). DLL 이 없으면 빈 문자열.</summary>
    class function ZintVersion: string; static;

    /// <summary>심볼로지가 이 빌드에서 지원되는지.</summary>
    class function IsSupported(ASymbology: TBarcodeSymbology): Boolean; static;

    /// <summary>심볼로지 능력 — zint 에게 물어서 돌려준다.</summary>
    class function Caps(ASymbology: TBarcodeSymbology): TBarcodeCaps; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Barcode.Api,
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
  Result := SCBarcodeApiAvailable;
end;

class function TBarcodeEngine.UnavailableReason: string;
begin
  if SCBarcodeApiAvailable then
  begin
    Result := '';
  end
  else
  begin
    Result := SCBarcodeApiLoadError;
  end;
end;

class function TBarcodeEngine.ZintVersion: string;
begin
  if not SCBarcodeApiAvailable then
  begin
    Exit('');
  end;

  { 버전 문자열은 ASCII 지만 시스템 코드페이지를 타지 않도록 UTF-8 로 해석한다 —
    다른 문자열 경로(오류 메시지·HRT)와 규칙을 하나로 맞춘다. }
  Result := UTF8ToString(RawByteString(sc_bc_version));
end;

class function TBarcodeEngine.IsSupported(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := SCBarcodeApiAvailable and
    (sc_bc_symbology_supported(SC_BARCODE_ZINT_ID[ASymbology]) <> 0);
end;

class function TBarcodeEngine.Caps(ASymbology: TBarcodeSymbology): TBarcodeCaps;
begin
  if not SCBarcodeApiAvailable then
  begin
    Exit([]);
  end;

  Result := SCBarcodeCapsFromBits(sc_bc_symbology_caps(SC_BARCODE_ZINT_ID[ASymbology]));
end;

class function TBarcodeEngine.EncodeDefault(ASymbology: TBarcodeSymbology;
  const AData: string): TBarcodeGeometry;
begin
  Result := Encode(ASymbology, AData, TBarcodeOptions.Create);
end;

class function TBarcodeEngine.Encode(ASymbology: TBarcodeSymbology;
  const AData: string; const AOptions: TBarcodeOptions): TBarcodeGeometry;
var
  LNative: PSCBcNativeResult;
  LOpt: TBcNativeOptions;
  LErr: array[0..SC_BC_ERRMSG_LEN - 1] of AnsiChar;
  LUtf8: RawByteString;
  LPrimary: RawByteString;
begin
  Result := Default(TBarcodeGeometry);

  if not SCBarcodeApiAvailable then
  begin
    Result.ErrorCode := SC_BC_ERROR;
    Result.ErrorText := Format(SRes(@SBarcodeApiUnavailable), [SCBarcodeApiLoadError]);
    Exit;
  end;

  if AData = '' then
  begin
    Result.ErrorCode := SC_BC_ERROR;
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

  Result.ErrorCode := sc_bc_encode(SC_BARCODE_ZINT_ID[ASymbology],
    PByte(PAnsiChar(LUtf8)), Length(LUtf8), @LOpt, LNative, @LErr[0], SizeOf(LErr));
  Result.ErrorText := UTF8ToString(RawByteString(PAnsiChar(@LErr[0])));

  if (LNative = nil) or (Result.ErrorCode >= SC_BC_ERROR) then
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
      var LR := PSCBcNativeRect(PByte(LNative^.Rects) + I * SizeOf(TBcNativeRect));
      Result.Rects[I].X := LR^.X;
      Result.Rects[I].Y := LR^.Y;
      Result.Rects[I].W := LR^.W;
      Result.Rects[I].H := LR^.H;
    end;

    SetLength(Result.Hexagons, LNative^.HexagonCount);
    for var I := 0 to LNative^.HexagonCount - 1 do
    begin
      var LH := PSCBcNativeHexagon(PByte(LNative^.Hexagons) + I * SizeOf(TBcNativeHexagon));
      Result.Hexagons[I].CX := LH^.CX;
      Result.Hexagons[I].CY := LH^.CY;
      Result.Hexagons[I].Diameter := LH^.Diameter;
      Result.Hexagons[I].Rotation := LH^.Rotation;
    end;

    SetLength(Result.Circles, LNative^.CircleCount);
    for var I := 0 to LNative^.CircleCount - 1 do
    begin
      var LC := PSCBcNativeCircle(PByte(LNative^.Circles) + I * SizeOf(TBcNativeCircle));
      Result.Circles[I].CX := LC^.CX;
      Result.Circles[I].CY := LC^.CY;
      Result.Circles[I].Diameter := LC^.Diameter;
      Result.Circles[I].Width := LC^.Width;
    end;

    SetLength(Result.Texts, LNative^.TextCount);
    for var I := 0 to LNative^.TextCount - 1 do
    begin
      var LT := PSCBcNativeText(PByte(LNative^.Texts) + I * SizeOf(TBcNativeText));
      Result.Texts[I].X := LT^.X;
      Result.Texts[I].Y := LT^.Y;
      Result.Texts[I].FontSize := LT^.FontSize;
      Result.Texts[I].Align := LT^.Align;
      Result.Texts[I].Rotation := LT^.Rotation;
      Result.Texts[I].Text := PoolText(LNative^.TextPool, LT^.TextOffset);
    end;
  finally
    { 주의: 값 복사가 끝나면 즉시 해제한다 — 포인터를 들고 나가지 않는다. }
    sc_bc_free(LNative);
  end;
end;

end.
