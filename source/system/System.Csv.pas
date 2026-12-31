/// <summary>
///   RFC 4180 CSV/TSV reader and writer. Streaming reader (accumulates quoted multiline records) +
///     auto-escaping writer + convenience bulk operations. Encoding is a TEncoding parameter (default UTF-8, BOM
///     detection).
/// </summary>
unit System.Csv;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  SCsvColumnNotFound = 'TCsvReader: 컬럼 없음 "%s"';

type
  /// <summary>Exception raised when the requested column name is not in the header.</summary>
  ECsvError = class(Exception);

  /// <summary>
  ///   CSV parsing and writing options.
  /// </summary>
  TCsvOptions = record
    Delimiter: Char;      // default ','
    Quote: Char;          // default '"'
    HasHeader: Boolean;   // default False
    TrimFields: Boolean;  // default False (trims unquoted fields only)

    /// <summary>Returns options with comma delimiter, double-quote quote character, header reading and trimming off.</summary>
    class function Default: TCsvOptions; static;
    /// <summary>Returns the default CSV options with only the delimiter changed to tab.</summary>
    class function Tsv: TCsvOptions; static;
  end;

  /// <summary>
  ///   Streaming CSV reader. Next reads one logical record at a time; fields are accessed by position or header name.
  /// </summary>
  TCsvReader = class
  strict private
    FCurrent: TArray<string>;
    FHeaderMap: TDictionary<string, Integer>;
    FHeaders: TArray<string>;
    FOptions: TCsvOptions;
    FOwnsStream: Boolean;
    FReader: TStreamReader;
    FStream: TStream;

    function ParseFields(const ABuf: string): TArray<string>;
    function QuoteOpenAfter(const ALine: string; AOpen: Boolean): Boolean;
  public
    constructor Create(AStream: TStream; AOwnsStream: Boolean; const AOptions: TCsvOptions; AEncoding: TEncoding = nil);
    destructor Destroy; override;

    /// <summary>Reads a field of the current record by header name. Raises ECsvError if there is no such name.</summary>
    /// <remarks>Warning: with duplicate names the first column is used, and if the current record has no field at that
    /// position an empty string is returned.</remarks>
    function Field(const AName: string): string;
    /// <summary>Reads a field of the current record by zero-based index.</summary>
    /// <remarks>Warning: returns an empty string if the index is out of range.</remarks>
    function FieldByIndex(AIndex: Integer): string;
    /// <summary>Opens a file read-only and creates a reader that owns the stream.</summary>
    /// <param name="AEncoding">Encoding used when there is no BOM. UTF-8 if nil.</param>
    class function FromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding = nil): TCsvReader; static;
    /// <summary>Creates a reader that reads the string converted to a UTF-8 memory stream.</summary>
    class function FromString(const AText: string; const AOptions: TCsvOptions): TCsvReader; static;
    /// <summary>Checks whether the given name is in the header that was read.</summary>
    /// <remarks>Warning: always returns False if HasHeader is off.</remarks>
    function HasColumn(const AName: string): Boolean;
    /// <summary>Reads the next logical record into Current; returns False when there is no record to read.</summary>
    /// <remarks>
    ///   Warning: line breaks inside quotes become LF.
    ///   Warning: if the input ends or the record buffer exceeds 16,777,216 UTF-16 code units, the record is returned
    ///   even with an unclosed quote.
    /// </remarks>
    function Next: Boolean;

    /// <summary>Field array of the last data record read.</summary>
    /// <remarks>Warning: the last record remains even after Next returns False.</remarks>
    property Current: TArray<string> read FCurrent;
    /// <summary>Column names read from the first record when HasHeader is on, in their original order.</summary>
    /// <remarks>Warning: renaming in this array does not update the header mapping used for lookup by name.</remarks>
    property Headers: TArray<string> read FHeaders;
  end;

  /// <summary>
  ///   CSV writer. WriteRow quotes only the fields that need it, doubles inner quotes and ends with CRLF.
  /// </summary>
  TCsvWriter = class
  strict private
    FOptions: TCsvOptions;
    FOwnsStream: Boolean;
    FStream: TStream;
    FWriter: TStreamWriter;

    function  EscapeField(const AValue: string): string;
  public
    /// <summary>Creates a CSV writer.</summary>
    /// <param name="AWriteBom">If False, suppresses writing the preamble (BOM) of UTF-8 family encodings.
    ///   The RTL TStreamWriter always writes the preamble when the stream Position is 0, so it is suppressed by
    ///   substituting a UTF-8 encoding with an empty preamble. Suppression is not supported for non-UTF-8 encodings;
    ///   their BOM is written.</param>
    constructor Create(AStream: TStream; AOwnsStream: Boolean; const AOptions: TCsvOptions; AEncoding: TEncoding = nil; AWriteBom: Boolean = True);
    destructor Destroy; override;

    /// <summary>Joins fields with the delimiter, quoting those that need it, doubling inner quotes, ending with CRLF.</summary>
    procedure WriteRow(const AFields: TArray<string>);
  end;

  /// <summary>
  ///   CSV convenience (class methods). Bulk read and write.
  /// </summary>
  TCsv = class
    /// <summary>
    ///   Guesses the delimiter from a sample of the leading records of CSV text. It does not change the read options
    ///   itself, so putting the result into <c>TCsvOptions.Delimiter</c> is the caller's choice (opt-in).
    /// </summary>
    /// <param name="AText">CSV text. Line breaks inside quotes do not split records.</param>
    /// <param name="AMaxRecords">Number of non-empty records to sample (at least 1).</param>
    /// <param name="AQuote">Quote character. Candidate characters inside quotes are not counted.</param>
    /// <param name="ADefault">Delimiter to return when no candidate qualifies.</param>
    /// <returns>
    ///   Among the candidates (<c>,</c> · tab · <c>;</c> · <c>|</c>), the character that appears the same number of
    ///   times in every sampled record and has the highest total count. On a tie, the earlier candidate.
    /// </returns>
    /// <remarks>
    ///   Warning: a one-line sample is decided only by "the most frequent character", so a semicolon file with many
    ///   commas in its values can be guessed wrong. The more records you pass, the better the equal-count condition
    ///   filters out wrong guesses.
    /// </remarks>
    class function DetectDelimiter(const AText: string; AMaxRecords: Integer = 5; AQuote: Char = '"';
      ADefault: Char = ','): Char; static;
    /// <summary>
    ///   Guesses the delimiter from a sample already split into lines. Same rules as <see cref="DetectDelimiter"/>.
    /// </summary>
    /// <param name="ALines">Sample lines. Lines with only whitespace are skipped.</param>
    /// <param name="AQuote">Quote character.</param>
    /// <param name="ADefault">Delimiter to return when no candidate qualifies.</param>
    /// <returns>The guessed delimiter.</returns>
    class function DetectDelimiterInLines(const ALines: TArray<string>; AQuote: Char = '"';
      ADefault: Char = ','): Char; static;
    /// <summary>Reads all data records of a string as field arrays. Excludes the first record if HasHeader is on.</summary>
    class function ReadAll(const AText: string; const AOptions: TCsvOptions): TArray<TArray<string>>; static;
    /// <summary>Reads all data records of a file as field arrays. Excludes the first record if HasHeader is on.</summary>
    /// <param name="AEncoding">Encoding used when there is no BOM. UTF-8 if nil.</param>
    class function ReadAllFromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding = nil): TArray<TArray<string>>; static;
    /// <summary>Writes each field array as a CRLF-terminated record and returns a string without BOM.</summary>
    /// <remarks>Warning: no header is written automatically even if HasHeader is on. If you need a header, pass it as
    /// the first record.</remarks>
    class function WriteAll(const ARows: TArray<TArray<string>>; const AOptions: TCsvOptions): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

type
  /// <summary>preamble(BOM)이 빈 UTF-8 인코딩 — TCsvWriter 의 BOM 억제용(유닛 내부 전용).</summary>
  TUTF8NoBomEncoding = class(TUTF8Encoding)
  public
    function GetPreamble: TBytes; override;
  end;

var
  { BOM 억제 UTF-8 인코딩 싱글톤 — initialization 에서 생성, finalization 에서 해제 }
  GUtf8NoBom: TUTF8NoBomEncoding;

{$REGION 'TUTF8NoBomEncoding'}

function TUTF8NoBomEncoding.GetPreamble: TBytes;
begin
  Result := nil;   // 빈 preamble — TStreamWriter 가 BOM 을 기록하지 않게 한다
end;

{$ENDREGION}

{$REGION 'TCsvOptions'}

class function TCsvOptions.Default: TCsvOptions;
begin
  Result.Delimiter := ',';
  Result.Quote := '"';
  Result.HasHeader := False;
  Result.TrimFields := False;
end;

class function TCsvOptions.Tsv: TCsvOptions;
begin
  Result := Default;
  Result.Delimiter := #9;
end;

{$ENDREGION}

{$REGION 'TCsvReader'}

constructor TCsvReader.Create(AStream: TStream; AOwnsStream: Boolean; const AOptions: TCsvOptions; AEncoding: TEncoding);
begin
  inherited Create;

  FStream := AStream;
  FOwnsStream := AOwnsStream;
  FOptions := AOptions;
  if AEncoding = nil then
    AEncoding := TEncoding.UTF8;

  FReader := TStreamReader.Create(FStream, AEncoding, True);   // DetectBOM
  FHeaderMap := TDictionary<string, Integer>.Create;
  if FOptions.HasHeader and Next then
  begin
    FHeaders := FCurrent;
    for var I := 0 to System.Length(FHeaders) - 1 do
      if not FHeaderMap.ContainsKey(FHeaders[I]) then
        FHeaderMap.Add(FHeaders[I], I);

    FCurrent := nil;   // 헤더는 데이터 아님
  end;
end;

class function TCsvReader.FromString(const AText: string; const AOptions: TCsvOptions): TCsvReader;
begin
  Result := TCsvReader.Create(TStringStream.Create(AText, TEncoding.UTF8), True, AOptions, TEncoding.UTF8);
end;

class function TCsvReader.FromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding): TCsvReader;
begin
  Result := TCsvReader.Create(TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite), True, AOptions, AEncoding);
end;

destructor TCsvReader.Destroy;
begin
  FReader.Free;
  FHeaderMap.Free;
  if FOwnsStream then
    FStream.Free;

  inherited;
end;

function TCsvReader.ParseFields(const ABuf: string): TArray<string>;
type
  TState = (sStart, sUnquoted, sQuoted, sQuoteEnd);
var
  LState: TState;
  LField: TStringBuilder;
  LList: TList<string>;
  LWasQuoted: Boolean;
  LCh: Char;

  procedure AddField;
  var
    LVal: string;
  begin
    LVal := LField.ToString;
    if FOptions.TrimFields and (not LWasQuoted) then
      LVal := Trim(LVal);

    LList.Add(LVal);
    LField.Clear;
    LWasQuoted := False;
  end;

begin
  LField := TStringBuilder.Create;
  LList := TList<string>.Create;
  try
    LState := sStart;
    LWasQuoted := False;
    for var I := 1 to System.Length(ABuf) do
    begin
      LCh := ABuf[I];
      case LState of
        sStart:
          if LCh = FOptions.Quote then
          begin
            LState := sQuoted;
            LWasQuoted := True;
          end
          else
          if LCh = FOptions.Delimiter then
            AddField   // 빈 필드, sStart 유지
          else
          begin
            LField.Append(LCh);
            LState := sUnquoted;
          end;
        sUnquoted:
          if LCh = FOptions.Delimiter then
          begin
            AddField;
            LState := sStart;
          end
          else
            LField.Append(LCh);
        sQuoted:
          if LCh = FOptions.Quote then
            LState := sQuoteEnd
          else
            LField.Append(LCh);   // 임베드 구분자/개행 포함
        sQuoteEnd:
          if LCh = FOptions.Quote then
          begin
            LField.Append(FOptions.Quote);   // "" → "
            LState := sQuoted;
          end
          else
          if LCh = FOptions.Delimiter then
          begin
            AddField;
            LState := sStart;
          end
          else
          begin
            LField.Append(LCh);   // 관대: 닫는 따옴표 뒤 문자
            LState := sUnquoted;
          end;
      end;
    end;

    AddField;        // 마지막 필드 마감(닫히지 않은 따옴표도 여기서 끝낸다)
    Result := LList.ToArray;
  finally
    LList.Free;
    LField.Free;
  end;
end;

function TCsvReader.QuoteOpenAfter(const ALine: string; AOpen: Boolean): Boolean;
type
  TState = (sStart, sUnquoted, sQuoted, sQuoteEnd);
var
  LState: TState;
begin
  // ParseFields 와 같은 상태 기계를 따옴표가 열려 있는지만 보며 돈다.
  if AOpen then
  begin
    LState := sQuoted;
  end
  else
  begin
    LState := sStart;
  end;

  for var LCh in ALine do
  begin
    case LState of
      sStart:
        if LCh = FOptions.Quote then
        begin
          LState := sQuoted;
        end
        else
        if LCh <> FOptions.Delimiter then
        begin
          LState := sUnquoted;
        end;
      sUnquoted:
        if LCh = FOptions.Delimiter then
        begin
          LState := sStart;
        end;
      sQuoted:
        if LCh = FOptions.Quote then
        begin
          LState := sQuoteEnd;
        end;
      sQuoteEnd:
        if LCh = FOptions.Quote then
        begin
          LState := sQuoted;
        end
        else
        if LCh = FOptions.Delimiter then
        begin
          LState := sStart;
        end
        else
        begin
          LState := sUnquoted;
        end;
    end;
  end;

  Result := LState = sQuoted;
end;

function TCsvReader.Next: Boolean;
const
  MAX_RECORD_LEN = 16 * 1024 * 1024;   // 16MB — 미종료 따옴표로 한 레코드가 파일 전체를 누적하는 DoS 방어
var
  LBuf: TStringBuilder;
  LOpen: Boolean;
begin
  if FReader.EndOfStream then
    Exit(False);

  // 주의: 레코드가 끝났는지는 새 줄만 훑어 따옴표 상태를 이어 가며 가린다 — 줄마다 누적 버퍼 전체를 다시
  //   파싱하면 닫히지 않은 따옴표 뒤의 짧은 줄 수십만 개가 O(n^2) 로 멈춘 것처럼 보인다.
  LBuf := TStringBuilder.Create;
  try
    LOpen := False;
    repeat
      if LOpen then
      begin
        // 따옴표 필드 안의 줄바꿈. TStreamReader.ReadLine 이 종단자(CRLF/CR/LF)를 삼키므로 LF 로 맞춘다.
        LBuf.Append(#10);
      end;

      var LLine := FReader.ReadLine;
      LBuf.Append(LLine);
      LOpen := QuoteOpenAfter(LLine, LOpen);
    until (not LOpen) or FReader.EndOfStream or (LBuf.Length > MAX_RECORD_LEN);

    FCurrent := ParseFields(LBuf.ToString);
  finally
    LBuf.Free;
  end;

  Result := True;
end;

function TCsvReader.FieldByIndex(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < System.Length(FCurrent)) then
    Result := FCurrent[AIndex]
  else
    Result := '';
end;

function TCsvReader.Field(const AName: string): string;
var
  LIdx: Integer;
begin
  if not FHeaderMap.TryGetValue(AName, LIdx) then
    raise ECsvError.Create(SRes(@SCsvColumnNotFound, [AName]));

  Result := FieldByIndex(LIdx);
end;

function TCsvReader.HasColumn(const AName: string): Boolean;
begin
  Result := FHeaderMap.ContainsKey(AName);
end;

{$ENDREGION}

{$REGION 'TCsvWriter'}

constructor TCsvWriter.Create(AStream: TStream; AOwnsStream: Boolean; const AOptions: TCsvOptions; AEncoding: TEncoding; AWriteBom: Boolean);
begin
  inherited Create;

  FStream := AStream;
  FOwnsStream := AOwnsStream;
  FOptions := AOptions;
  if AEncoding = nil then
    AEncoding := TEncoding.UTF8;

  { AWriteBom=False — TStreamWriter 가 Position=0 스트림에 무조건 preamble 을 쓰므로
    preamble 이 빈 UTF-8 인코딩 싱글톤으로 대체해 BOM 을 억제한다(UTF-8 계열만 지원). }
  if (not AWriteBom) and (AEncoding is TUTF8Encoding) then
  begin
    AEncoding := GUtf8NoBom;
  end;

  FWriter := TStreamWriter.Create(FStream, AEncoding);
  { 줄마다 내보내지 않는다(기본값은 줄마다 파일 쓰기 한 번) — 끝에서 Free 가 내보낸다 }
  FWriter.AutoFlush := False;
end;

destructor TCsvWriter.Destroy;
begin
  FWriter.Free;   // flush
  if FOwnsStream then
    FStream.Free;

  inherited;
end;

function TCsvWriter.EscapeField(const AValue: string): string;
begin
  if (Pos(FOptions.Delimiter, AValue) > 0) or (Pos(FOptions.Quote, AValue) > 0) or (Pos(#13, AValue) > 0) or (Pos(#10, AValue) > 0) then
    Result :=
      FOptions.Quote +
      AValue.Replace(FOptions.Quote, FOptions.Quote + FOptions.Quote, [rfReplaceAll]) +
      FOptions.Quote
  else
    Result := AValue;
end;

procedure TCsvWriter.WriteRow(const AFields: TArray<string>);
begin
  var LSb := TStringBuilder.Create;
  try
    for var I := 0 to System.Length(AFields) - 1 do
    begin
      if I > 0 then
        LSb.Append(FOptions.Delimiter);

      LSb.Append(EscapeField(AFields[I]));
    end;

    FWriter.Write(LSb.ToString + #13#10);
  finally
    LSb.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TCsv'}

class function TCsv.DetectDelimiter(const AText: string; AMaxRecords: Integer; AQuote: Char;
  ADefault: Char): Char;
const
  // 한 레코드가 끝없이 따옴표 안에 머무는 텍스트(짝이 안 맞는 따옴표)에서 전체를 훑지 않게 한다.
  MAX_SCAN_CHARS = 64 * 1024;
begin
  var LSamples := TList<string>.Create;
  try
    var LLimit := AMaxRecords;
    if LLimit < 1 then
    begin
      LLimit := 1;
    end;

    var LScanEnd := System.Length(AText);
    if LScanEnd > MAX_SCAN_CHARS then
    begin
      LScanEnd := MAX_SCAN_CHARS;
    end;

    var LStart := 1;
    var LInQuote := False;
    var I := 1;
    while (I <= LScanEnd) and (LSamples.Count < LLimit) do
    begin
      var LCh := AText[I];
      if LCh = AQuote then
      begin
        LInQuote := not LInQuote;
      end
      else
      if (not LInQuote) and ((LCh = #13) or (LCh = #10)) then
      begin
        var LRecord := Copy(AText, LStart, I - LStart);
        if LRecord.Trim <> '' then
        begin
          LSamples.Add(LRecord);
        end;

        if (LCh = #13) and (I < LScanEnd) and (AText[I + 1] = #10) then
        begin
          Inc(I);
        end;

        LStart := I + 1;
      end;

      Inc(I);
    end;

    // 표본을 다 채우기 전에 텍스트가 끝났으면 마지막 레코드(끝 줄바꿈 없음)도 표본이다.
    if (LSamples.Count < LLimit) and (LStart <= LScanEnd) then
    begin
      var LRecord := Copy(AText, LStart, LScanEnd - LStart + 1);
      if LRecord.Trim <> '' then
      begin
        LSamples.Add(LRecord);
      end;
    end;

    Result := DetectDelimiterInLines(LSamples.ToArray, AQuote, ADefault);
  finally
    LSamples.Free;
  end;
end;

class function TCsv.DetectDelimiterInLines(const ALines: TArray<string>; AQuote: Char; ADefault: Char): Char;
const
  CANDIDATES: array[0..3] of Char = (',', #9, ';', '|');
var
  LConsistent: array[0..3] of Boolean;
  LFirstCount: array[0..3] of Integer;
  LTotalCount: array[0..3] of Integer;
begin
  Result := ADefault;

  for var I := 0 to High(CANDIDATES) do
  begin
    LFirstCount[I] := 0;
    LTotalCount[I] := 0;
    LConsistent[I] := True;
  end;

  var LSeenFirst := False;
  for var LLine in ALines do
  begin
    if LLine.Trim = '' then
    begin
      Continue;
    end;

    for var I := 0 to High(CANDIDATES) do
    begin
      var LCount := 0;
      var LInQuote := False;
      for var LCh in LLine do
      begin
        if LCh = AQuote then
        begin
          LInQuote := not LInQuote;
        end
        else
        if (not LInQuote) and (LCh = CANDIDATES[I]) then
        begin
          Inc(LCount);
        end;
      end;

      // 구분자라면 레코드마다 개수가 같아야 한다 — 값 안에 우연히 섞인 문자를 이것으로 걸러 낸다.
      if not LSeenFirst then
      begin
        LFirstCount[I] := LCount;
      end
      else
      if LCount <> LFirstCount[I] then
      begin
        LConsistent[I] := False;
      end;

      Inc(LTotalCount[I], LCount);
    end;

    LSeenFirst := True;
  end;

  var LBestCount := 0;
  for var I := 0 to High(CANDIDATES) do
  begin
    if LConsistent[I] and (LFirstCount[I] > 0) and (LTotalCount[I] > LBestCount) then
    begin
      Result := CANDIDATES[I];
      LBestCount := LTotalCount[I];
    end;
  end;
end;

class function TCsv.ReadAll(const AText: string; const AOptions: TCsvOptions): TArray<TArray<string>>;
begin
  var LReader := TCsvReader.FromString(AText, AOptions);
  var LList := TList<TArray<string>>.Create;
  try
    while LReader.Next do
      LList.Add(LReader.Current);

    Result := LList.ToArray;
  finally
    LList.Free;
    LReader.Free;
  end;
end;

class function TCsv.ReadAllFromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding): TArray<TArray<string>>;
begin
  var LReader := TCsvReader.FromFile(AFileName, AOptions, AEncoding);
  var LList := TList<TArray<string>>.Create;
  try
    while LReader.Next do
      LList.Add(LReader.Current);
    Result := LList.ToArray;
  finally
    LList.Free;
    LReader.Free;
  end;
end;

class function TCsv.WriteAll(const ARows: TArray<TArray<string>>; const AOptions: TCsvOptions): string;
begin
  var LSs := TStringStream.Create('', TEncoding.UTF8);
  try
    var LWriter := TCsvWriter.Create(LSs, False, AOptions, TEncoding.UTF8);
    try
      for var I := 0 to System.Length(ARows) - 1 do
        LWriter.WriteRow(ARows[I]);
    finally
      LWriter.Free;   // flush → LSs
    end;

    Result := LSs.DataString;
    if (System.Length(Result) > 0) and (Result[1] = #$FEFF) then
      Delete(Result, 1, 1);   // TStreamWriter UTF-8 preamble 제거(문자열 출력용)
  finally
    LSs.Free;
  end;
end;

{$ENDREGION}

var
  CsvResStrings: array[0..0] of TResStringItem;

initialization
  CsvResStrings[0].Res := @SCsvColumnNotFound; CsvResStrings[0].Name := 'SCsvColumnNotFound';
  RegisterLangStrings('System.Csv', CsvResStrings);
  GUtf8NoBom := TUTF8NoBomEncoding.Create;

finalization
  FreeAndNil(GUtf8NoBom);
  UnregisterLangStrings(CsvResStrings);

end.
