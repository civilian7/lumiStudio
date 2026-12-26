/// <summary>
///   RFC 4180 CSV/TSV 리더·라이터. 스트리밍 리더(따옴표 멀티라인 레코드 누적) +
///     자동 escape 라이터 + 편의 일괄. 인코딩 TEncoding 파라미터(기본 UTF-8, BOM 감지).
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
  /// <summary>요청한 열 이름이 헤더에 없을 때 발생하는 예외입니다.</summary>
  ECsvError = class(Exception);

  /// <summary>
  ///   CSV 파싱/쓰기 옵션.
  /// </summary>
  TCsvOptions = record
    Delimiter: Char;      // 기본 ','
    Quote: Char;          // 기본 '"'
    HasHeader: Boolean;   // 기본 False
    TrimFields: Boolean;  // 기본 False (비-따옴표 필드만 트림)

    /// <summary>구분자는 쉼표, 인용 문자는 큰따옴표로 설정하고 헤더 읽기와 필드 공백 제거를 끈 옵션을 반환합니다.</summary>
    class function Default: TCsvOptions; static;
    /// <summary>기본 CSV 옵션에서 구분자만 탭으로 바꾼 옵션을 반환합니다.</summary>
    class function Tsv: TCsvOptions; static;
  end;

  /// <summary>
  ///   스트리밍 CSV 리더. Next 로 논리 레코드 단위 읽기, 위치/헤더명 필드 접근.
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

    /// <summary>헤더 이름으로 현재 레코드의 필드 값을 읽습니다. 이름이 없으면 ECsvError 가 발생합니다.</summary>
    /// <remarks>주의: 같은 이름이 여럿이면 첫 열을 사용하며, 현재 레코드에 해당 위치가 없으면 빈 문자열을 반환합니다.</remarks>
    function Field(const AName: string): string;
    /// <summary>0부터 시작하는 인덱스로 현재 레코드의 필드 값을 읽습니다.</summary>
    /// <remarks>주의: 인덱스가 범위를 벗어나면 빈 문자열을 반환한다.</remarks>
    function FieldByIndex(AIndex: Integer): string;
    /// <summary>파일을 읽기 전용으로 열고 스트림을 소유하는 리더를 생성합니다.</summary>
    /// <param name="AEncoding">BOM 이 없을 때 사용할 인코딩입니다. nil 이면 UTF-8 을 사용합니다.</param>
    class function FromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding = nil): TCsvReader; static;
    /// <summary>문자열을 UTF-8 메모리 스트림으로 변환해 읽는 리더를 생성합니다.</summary>
    class function FromString(const AText: string; const AOptions: TCsvOptions): TCsvReader; static;
    /// <summary>지정한 이름이 읽어 둔 헤더에 있는지 확인합니다.</summary>
    /// <remarks>주의: HasHeader 가 꺼져 있으면 항상 False 를 반환합니다.</remarks>
    function HasColumn(const AName: string): Boolean;
    /// <summary>다음 논리 레코드를 읽어 Current 를 갱신하고, 읽을 레코드가 없으면 False 를 반환합니다.</summary>
    /// <remarks>
    ///   주의: 따옴표 안의 줄바꿈은 LF 로 바뀝니다.
    ///   주의: 입력이 끝나거나 레코드 버퍼가 16,777,216 UTF-16 코드 단위를 넘으면 닫히지 않은 따옴표가 있어도 레코드를 반환합니다.
    /// </remarks>
    function Next: Boolean;

    /// <summary>마지막으로 읽은 데이터 레코드의 필드 배열입니다.</summary>
    /// <remarks>주의: Next 가 False 를 반환해도 마지막 레코드가 남습니다.</remarks>
    property Current: TArray<string> read FCurrent;
    /// <summary>HasHeader 가 켜져 있을 때 첫 레코드에서 읽은 열 이름을 원래 순서대로 담은 배열입니다.</summary>
    /// <remarks>주의: 배열에서 이름을 바꿔도 이름으로 조회할 때 쓰는 헤더 매핑은 갱신되지 않습니다.</remarks>
    property Headers: TArray<string> read FHeaders;
  end;

  /// <summary>
  ///   CSV 라이터. WriteRow 가 필요한 필드만 따옴표로 감싸고 내부 따옴표 이중화, CRLF 종료.
  /// </summary>
  TCsvWriter = class
  strict private
    FOptions: TCsvOptions;
    FOwnsStream: Boolean;
    FStream: TStream;
    FWriter: TStreamWriter;

    function  EscapeField(const AValue: string): string;
  public
    /// <summary>CSV 라이터를 생성합니다.</summary>
    /// <param name="AWriteBom">False 면 UTF-8 계열 인코딩의 preamble(BOM) 기록을 억제합니다.
    ///   RTL TStreamWriter 는 스트림 Position=0 이면 무조건 preamble 을 기록하므로, preamble 이
    ///   빈 UTF-8 인코딩으로 대체해 억제합니다. UTF-8 외 인코딩은 억제를 지원하지 않아 BOM 이 그대로 기록됩니다.</param>
    constructor Create(AStream: TStream; AOwnsStream: Boolean; const AOptions: TCsvOptions; AEncoding: TEncoding = nil; AWriteBom: Boolean = True);
    destructor Destroy; override;

    /// <summary>필드를 구분자로 연결하고 필요한 필드를 따옴표로 감싸며, 내부 따옴표는 이중화하고 레코드는 CRLF 로 끝냅니다.</summary>
    procedure WriteRow(const AFields: TArray<string>);
  end;

  /// <summary>
  ///   CSV 편의(클래스 메서드). 일괄 읽기/쓰기.
  /// </summary>
  TCsv = class
    /// <summary>
    ///   CSV 텍스트의 앞부분 레코드를 표본으로 구분자를 추정합니다. 읽기 옵션을 스스로 바꾸지 않으므로
    ///   결과를 <c>TCsvOptions.Delimiter</c> 에 넣는 것은 호출자의 선택입니다(옵트인).
    /// </summary>
    /// <param name="AText">CSV 텍스트. 따옴표 안의 줄바꿈은 레코드를 나누지 않습니다.</param>
    /// <param name="AMaxRecords">표본으로 삼을 비어 있지 않은 레코드 수(최소 1).</param>
    /// <param name="AQuote">따옴표 문자. 따옴표 안의 후보 문자는 세지 않습니다.</param>
    /// <param name="ADefault">어느 후보도 성립하지 않을 때 돌려줄 구분자.</param>
    /// <returns>
    ///   후보(<c>,</c> · 탭 · <c>;</c> · <c>|</c>) 가운데 표본의 모든 레코드에 같은 개수로 나타나고
    ///   전체 개수가 가장 많은 문자. 동률이면 앞의 후보.
    /// </returns>
    /// <remarks>
    ///   주의: 한 줄짜리 표본은 「가장 많이 나온 문자」로만 정해진다 — 값 안에 쉼표가 많은 세미콜론
    ///   파일이면 틀릴 수 있다. 여러 레코드를 넘길수록 개수 일치 조건이 오판을 걸러 낸다.
    /// </remarks>
    class function DetectDelimiter(const AText: string; AMaxRecords: Integer = 5; AQuote: Char = '"';
      ADefault: Char = ','): Char; static;
    /// <summary>
    ///   이미 줄 단위로 나눈 표본으로 구분자를 추정합니다. 규칙은 <see cref="DetectDelimiter"/> 와 같습니다.
    /// </summary>
    /// <param name="ALines">표본 줄. 공백뿐인 줄은 건너뜁니다.</param>
    /// <param name="AQuote">따옴표 문자.</param>
    /// <param name="ADefault">어느 후보도 성립하지 않을 때 돌려줄 구분자.</param>
    /// <returns>추정한 구분자.</returns>
    class function DetectDelimiterInLines(const ALines: TArray<string>; AQuote: Char = '"';
      ADefault: Char = ','): Char; static;
    /// <summary>문자열의 모든 데이터 레코드를 필드 배열로 읽습니다. HasHeader 가 켜져 있으면 첫 레코드를 제외합니다.</summary>
    class function ReadAll(const AText: string; const AOptions: TCsvOptions): TArray<TArray<string>>; static;
    /// <summary>파일의 모든 데이터 레코드를 필드 배열로 읽습니다. HasHeader 가 켜져 있으면 첫 레코드를 제외합니다.</summary>
    /// <param name="AEncoding">BOM 이 없을 때 사용할 인코딩입니다. nil 이면 UTF-8 을 사용합니다.</param>
    class function ReadAllFromFile(const AFileName: string; const AOptions: TCsvOptions; AEncoding: TEncoding = nil): TArray<TArray<string>>; static;
    /// <summary>각 필드 배열을 CRLF 로 끝나는 레코드로 써서 BOM 없는 문자열로 반환합니다.</summary>
    /// <remarks>주의: HasHeader 를 켜도 헤더를 자동으로 쓰지 않습니다. 헤더가 필요하면 첫 레코드로 전달합니다.</remarks>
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
