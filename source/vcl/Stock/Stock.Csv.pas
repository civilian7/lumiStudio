/// <summary>
///   CSV 봉 데이터 입출력. 헤더 자동 인식.
///   기본 컬럼: time, open, high, low, close, volume.
///   time은 yyyymmddhhnnss 형식 또는 yyyy-mm-dd 또는 yyyy-mm-dd hh:nn:ss.
/// </summary>
unit Stock.Csv;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Stock.Types;
{$ENDREGION}

type
  /// <summary>
  ///   CSV 파일과 봉 데이터 사이를 변환한다.
  /// </summary>
  TStockCsv = class
  private
    class function ColumnIndex(const AHeaders: TArray<string>;
      const ANames: array of string): Integer;
    class function FormatTime(ATime: Int64): string;
    class function ParseTime(const AStr: string): Int64;
    class function ParseNumber(const AText: string): Double;
    class function ReadText(const AFileName: string): string;
    class function SplitRow(const ARow: string; ADelimiter: Char): TArray<string>;
  public
    /// <summary>
    ///   CSV 파일에서 봉 데이터를 로드합니다.
    ///   첫 줄에 헤더가 있어야 합니다 (대소문자 무시). 한국어 열 이름(일자, 시가, 고가, 저가, 종가, 거래량)도 읽는다.
    ///   행의 순서는 상관없다 — 시간순으로 준다.
    ///   인식되는 컬럼명: time/date, open/o, high/h, low/l, close/c, volume/vol/v.
    /// </summary>
    class function LoadFromFile(const AFileName: string;
      ADelimiter: Char = ','): TStockBarArray;
    /// <summary>
    ///   봉 데이터를 CSV 파일로 저장합니다.
    /// </summary>
    class procedure SaveToFile(const AFileName: string; const ABars: TStockBarArray;
      ADelimiter: Char = ',');
  end;

implementation

var
  GInvariant: TFormatSettings;

{$REGION 'TStockCsv'}
class function TStockCsv.ColumnIndex(const AHeaders: TArray<string>;
  const ANames: array of string): Integer;
begin
  for var I := 0 to High(AHeaders) do
    for var N in ANames do
      if SameText(AHeaders[I], N) then
        Exit(I);

  Result := -1;
end;

class function TStockCsv.FormatTime(ATime: Int64): string;
begin
  Result := Format('%.14d', [ATime]);
end;

class function TStockCsv.LoadFromFile(const AFileName: string; ADelimiter: Char): TStockBarArray;
begin
  if not TFile.Exists(AFileName) then
    Exit(nil);

  var LLines := TStringList.Create;
  var LList := TList<TStockBar>.Create;
  try
    LLines.Text := ReadText(AFileName);
    if LLines.Count < 2 then
      Exit(nil);

    // 헤더 1줄 제외한 데이터 행 수만큼 미리 할당 — 반복 재할당 방지
    LList.Capacity := LLines.Count - 1;

    var LHeaders := SplitRow(LLines[0], ADelimiter);
    for var I := 0 to High(LHeaders) do
      LHeaders[I] := Trim(LHeaders[I]);

    var LIdxTime := ColumnIndex(LHeaders, ['time', 'date', 'datetime', 'timestamp', '일자', '날짜', '일시']);
    var LIdxO := ColumnIndex(LHeaders, ['open', 'o', '시가']);
    var LIdxH := ColumnIndex(LHeaders, ['high', 'h', '고가']);
    var LIdxL := ColumnIndex(LHeaders, ['low', 'l', '저가']);
    var LIdxC := ColumnIndex(LHeaders, ['close', 'c', '종가']);
    var LIdxV := ColumnIndex(LHeaders, ['volume', 'vol', 'v', '거래량']);

    // 봉의 열이 없는 파일은 빈 결과다
    if (LIdxTime < 0) or (LIdxO < 0) or (LIdxH < 0) or (LIdxL < 0) or (LIdxC < 0) then
      Exit(nil);

    var LMaxReqIdx := MaxIntValue([LIdxTime, LIdxO, LIdxH, LIdxL, LIdxC]);
    for var Row := 1 to LLines.Count - 1 do
    begin
      if Trim(LLines[Row]) = '' then
        Continue;

      var LFields := SplitRow(LLines[Row], ADelimiter);
      if Length(LFields) <= LMaxReqIdx then
        Continue;

      var LBar: TStockBar;
      LBar.Time := ParseTime(LFields[LIdxTime]);
      // Invariant '.' 소수점 — 로케일 무관 파싱
      LBar.Open  := ParseNumber(LFields[LIdxO]);
      LBar.High  := ParseNumber(LFields[LIdxH]);
      LBar.Low   := ParseNumber(LFields[LIdxL]);
      LBar.Close := ParseNumber(LFields[LIdxC]);
      if (LIdxV >= 0) and (Length(LFields) > LIdxV) then
        LBar.Volume := ParseNumber(LFields[LIdxV])
      else
        LBar.Volume := 0;
      LList.Add(LBar);
    end;
    // 최근 것부터 적은 파일이 많다: 봉은 시간순이어야 한다
    LList.Sort(TComparer<TStockBar>.Construct(
      function(const ALeft, ARight: TStockBar): Integer
      begin
        Result := CompareValue(ALeft.Time, ARight.Time);
      end));
    Result := LList.ToArray;
  finally
    LList.Free;
    LLines.Free;
  end;
end;

{ 따옴표 안의 구분자는 글이다 }
class function TStockCsv.SplitRow(const ARow: string; ADelimiter: Char): TArray<string>;
begin
  Result := nil;
  var LField := '';
  var LIsQuoted := False;
  for var LChar in ARow do
  begin
    if LChar = '"' then
    begin
      LIsQuoted := not LIsQuoted;
    end
    else if (LChar = ADelimiter) and not LIsQuoted then
    begin
      Result := Result + [LField];
      LField := '';
    end
    else
    begin
      LField := LField + LChar;
    end;
  end;

  Result := Result + [LField];
end;

{ 천 단위 쉼표를 걷고 읽는다. 소수점은 언제나 점이다 }
class function TStockCsv.ParseNumber(const AText: string): Double;
begin
  Result := StrToFloatDef(AText.Replace(',', '').Trim, 0, GInvariant);
end;

{ UTF-8 이 아니면 시스템의 코드 페이지(증권사의 파일은 949 가 많다) }
class function TStockCsv.ReadText(const AFileName: string): string;
begin
  var LBytes := TFile.ReadAllBytes(AFileName);
  try
    Result := TEncoding.UTF8.GetString(LBytes);
  except
    on EEncodingError do
      Result := #$FFFD;
  end;

  if Result.Contains(#$FFFD) then
  begin
    Result := TEncoding.ANSI.GetString(LBytes);
  end;

  Result := Result.TrimLeft([#$FEFF]);
end;

class function TStockCsv.ParseTime(const AStr: string): Int64;
begin
  // 형식: 14자리 yyyymmddhhnnss / 8자리 yyyymmdd / yyyy-mm-dd / yyyy-mm-dd hh:nn:ss
  var S := Trim(AStr);

  // 구분자 단일 패스 제거: '-' '/' ':' ' ' 'T' 를 건너뜀, 나머지만 복사
  var LSB := TStringBuilder.Create(Length(S));
  try
    for var I := 1 to Length(S) do
    begin
      var LC := S[I];
      if (LC <> '-') and (LC <> '/') and (LC <> ':') and (LC <> ' ') and (LC <> 'T') then
        LSB.Append(LC);
    end;

    S := LSB.ToString;
  finally
    LSB.Free;
  end;

  var Y := 0;
  var Mo := 0;
  var D := 0;
  var H := 0;
  var Mi := 0;
  var Sec := 0;
  if Length(S) >= 4 then
    Y := StrToIntDef(Copy(S, 1, 4), 0);
  if Length(S) >= 6 then
    Mo := StrToIntDef(Copy(S, 5, 2), 0);
  if Length(S) >= 8 then
    D := StrToIntDef(Copy(S, 7, 2), 0);
  if Length(S) >= 10 then
    H := StrToIntDef(Copy(S, 9, 2), 0);
  if Length(S) >= 12 then
    Mi := StrToIntDef(Copy(S, 11, 2), 0);
  if Length(S) >= 14 then
    Sec := StrToIntDef(Copy(S, 13, 2), 0);

  Result := Int64(Y) * 10000000000 +
            Int64(Mo) * 100000000 +
            Int64(D) * 1000000 +
            Int64(H) * 10000 +
            Int64(Mi) * 100 +
            Int64(Sec);
end;

class procedure TStockCsv.SaveToFile(const AFileName: string; const ABars: TStockBarArray;
  ADelimiter: Char);
begin
  var LSep := string(ADelimiter);
  var LLines := TStringList.Create;
  try
    LLines.Add(Format('time%sopen%shigh%slow%sclose%svolume',
      [LSep, LSep, LSep, LSep, LSep]));
    for var I := 0 to High(ABars) do
    begin
      var LBar := ABars[I];
      // Invariant '.' 소수점 — 로케일 무관 출력
      LLines.Add(Format('%s%s%s%s%s%s%s%s%s%s%s',
        [FormatTime(LBar.Time), LSep,
         FloatToStr(LBar.Open, GInvariant), LSep,
         FloatToStr(LBar.High, GInvariant), LSep,
         FloatToStr(LBar.Low, GInvariant), LSep,
         FloatToStr(LBar.Close, GInvariant), LSep,
         FloatToStr(LBar.Volume, GInvariant)]));
    end;
    LLines.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LLines.Free;
  end;
end;
{$ENDREGION}

initialization
  GInvariant := TFormatSettings.Invariant;

end.
