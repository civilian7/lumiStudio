/// <summary>
///   FBExport 통합 데이터 내보내기 — 핵심 추상(소스/포맷/옵션).
///   포맷 원시(System.Csv/SCXlsx)와 분리된 오케스트레이션 계층의 계약을 정의한다.
/// </summary>
unit Data.Export.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

const
  /// <summary>
  ///   NULL 마커. SCQueryResult.NULL_MARKER(FBDatabase)와 동일 값을 유지한다.
  ///   FBExport 는 FBDatabase 에 의존하지 않으므로 값을 인라인으로 둔다.
  /// </summary>
  EXPORT_NULL = #1'NULL';

  /// <summary>
  ///   HTML 문서 내보내기(<c>THtmlExportOptions.Document</c>)의 기본 스타일시트.
  ///   <c>THtmlExportOptions.Css</c> 를 비워 두면 이것이 쓰인다. 규칙을 덧붙이려면 이 값 뒤에 이어 적는다.
  /// </summary>
  EXPORT_HTML_CSS = '''
    body{font-family:"Segoe UI",sans-serif;font-size:13px;margin:20px;color:#333}
    .meta{font-size:11px;color:#888;margin-bottom:12px}
    table{border-collapse:collapse;width:100%}
    th,td{border:1px solid #ddd;padding:6px 10px;text-align:left}
    th{background:#f0f0f0;font-weight:600;position:sticky;top:0}
    tr:nth-child(even){background:#fafafa}
    tr:hover{background:#e8f0fe}
    @media print{tr:hover{background:inherit}th{background:#f0f0f0!important;-webkit-print-color-adjust:exact}}
    ''';

type
  /// <summary>내보내기 오류.</summary>
  EExportError = class(Exception);

  /// <summary>
  ///   내보내기 진행률 알림. <c>APercent</c> 는 0..100.
  /// </summary>
  TExportProgressProc = reference to procedure(APercent: Integer);

  /// <summary>
  ///   컬럼 값 타입 힌트. 포맷 라이터가 서식(xlsx 셀 타입, JSON 숫자/불리언 등)에 활용한다.
  /// </summary>
  TExportColType = (
    ectText,
    ectInteger,
    ectFloat,
    ectBoolean,
    ectDate,
    ectDateTime,
    /// <summary>이진(BLOB) — 값은 <c>0x</c> 로 시작하는 16진 글자다. SQL 라이터는 따옴표 없는 BLOB 리터럴로 쓴다.</summary>
    ectBinary
  );

  /// <summary>
  ///   내보내기 데이터 공급원. 컬럼 메타 + 행 스트리밍(대용량 O(1) 메모리)을 제공한다.
  ///   값은 문자열 표현이며, IsNull 로 NULL 과 빈 문자열을 구분한다.
  /// </summary>
  IExportSource = interface
    ['{6E4B1D2A-9F53-4C87-A1E6-2B7C0D9F5A31}']
    /// <summary>컬럼 수.</summary>
    function  ColumnCount: Integer;
    /// <summary>컬럼 이름(헤더).</summary>
    function  ColumnName(AIndex: Integer): string;
    /// <summary>컬럼 값 타입 힌트.</summary>
    function  ColumnType(AIndex: Integer): TExportColType;
    /// <summary>다음 행으로 커서 전진. 더 없으면 False.</summary>
    function  MoveNext: Boolean;
    /// <summary>현재 행의 컬럼 값(문자열).</summary>
    function  Value(AIndex: Integer): string;
    /// <summary>현재 행의 컬럼이 NULL 인지.</summary>
    function  IsNull(AIndex: Integer): Boolean;
    /// <summary>커서를 처음으로 되돌린다(재사용).</summary>
    procedure Reset;
  end;

  /// <summary>JSON 포맷 옵션.</summary>
  TJsonExportOptions = record
    Pretty: Boolean;   // 들여쓰기
    Typed: Boolean;    // ColumnType 으로 number/bool/null 출력(False=전부 문자열)
  end;

  /// <summary>xlsx 포맷 옵션.</summary>
  /// <remarks>주의: 셀 서식(굵은 헤더·숫자 서식)은 두지 않는다 — xlsx 엔진에 서식 API 가 없다.
  ///   날짜 셀은 엔진의 기본 날짜 서식(시각이 있으면 날짜·시각)으로 나간다.</remarks>
  TXlsxExportOptions = record
    SheetName: string;
  end;

  /// <summary>SQL 라이터가 BLOB(<c>ectBinary</c>) 값을 쓰는 리터럴 꼴.</summary>
  TSqlBinaryStyle = (
    sbsHexString,   // X'0A1B' — SQL 표준. SQLite·MySQL·MariaDB
    sbs0x,          // 0x0A1B — SQL Server
    sbsPgBytea,     // '\x0A1B'::bytea — PostgreSQL(X'..' 는 bytea 가 아니라 비트 문자열이다)
    sbsHexToRaw     // HEXTORAW('0A1B') — Oracle
  );

  /// <summary>SQL(INSERT) 포맷 옵션.</summary>
  TSqlExportOptions = record
    TableName: string;   // 대상 테이블명(기본 'data')
    QuoteChar: Char;     // 식별자 인용 문자(기본 '"' — ANSI). '[' 이면 닫는 쪽은 ']'(SQL Server)
    /// <summary>
    ///   True 면 문자열 리터럴 안의 역슬래시도 두 번 쓴다(기본 False). MySQL·MariaDB 로 되돌려 넣을 파일이면 켠다.
    /// </summary>
    /// <remarks>
    ///   주의: MySQL 의 기본 sql_mode 는 리터럴 안의 역슬래시를 이스케이프로 읽는다. 끄면 <c>x\</c> 로 끝나는 값이
    ///   닫는 따옴표를 먹어, 다음 컬럼 값이 SQL 로 실행될 수 있다. 다른 DB 에서 켜면 역슬래시가 두 개씩 들어간다.
    /// </remarks>
    BackslashEscape: Boolean;
    /// <summary>BLOB(<c>ectBinary</c>) 리터럴 꼴(기본 <c>sbsHexString</c>). 대상 DB 에 맞춘다.</summary>
    BinaryStyle: TSqlBinaryStyle;
    /// <summary>
    ///   True(기본)면 <c>TDbExport</c> 가 연결의 방언으로 <c>QuoteChar</c>·<c>BackslashEscape</c>·<c>BinaryStyle</c>·
    ///   <c>BeginStatement</c> 를 채운다. 호출자가 기본값에서 바꿔 둔 항목은 건드리지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: 「바꿔 둔 항목」은 기본값과 다른지로 가린다. 기본값과 같은 값을 일부러 고른 것이면(예: MySQL 대상인데
    ///   <c>QuoteChar = '"'</c>) 이것을 False 로 두어야 그대로 나간다.
    ///   주의: 연결 없이 내는 SQL(<c>TDataExport</c>·그리드·피벗 내보내기)은 이 값을 보지 않고 ANSI 기본값으로 낸다.
    ///   MySQL·MariaDB 로 넣을 파일이면 <c>BackslashEscape</c> 를 직접 켠다.
    /// </remarks>
    AutoDialect: Boolean;
    /// <summary>
    ///   True 면 INSERT 문 전체를 트랜잭션 시작 문장과 <c>COMMIT;</c> 사이에 둔다(기본 False).
    /// </summary>
    WithTransaction: Boolean;
    /// <summary>
    ///   <c>WithTransaction</c> 일 때 앞에 둘 시작 문장(세미콜론 없이). 빈 문자열이면 <c>BEGIN TRANSACTION</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 기본 문장은 SQLite·PostgreSQL·SQL Server 에서 통한다. MySQL 은 <c>START TRANSACTION</c>,
    ///   Oracle 은 문장 없이 시작하므로 그 대상으로 낼 파일이면 이 값을 바꾼다.
    /// </remarks>
    BeginStatement: string;
  end;

  /// <summary>HTML 포맷 옵션.</summary>
  THtmlExportOptions = record
    /// <summary>
    ///   True 면 표를 <c>&lt;!DOCTYPE html&gt;</c> 문서(제목·스타일·안내 줄 포함)로 감싼다.
    ///   False(기본)면 <c>&lt;table&gt;</c> 조각만 낸다.
    /// </summary>
    Document: Boolean;
    /// <summary>문서 제목(<c>&lt;title&gt;</c>). 빈 문자열이면 제목 요소를 두지 않는다.</summary>
    Title: string;
    /// <summary>문서의 <c>&lt;style&gt;</c> 내용. 빈 문자열이면 <c>EXPORT_HTML_CSS</c>.</summary>
    Css: string;
    /// <summary>표 위에 둘 안내 한 줄(<c>class="meta"</c>). HTML 이스케이프해 넣는다. 빈 문자열이면 생략.</summary>
    Caption: string;
  end;

  /// <summary>
  ///   내보내기 옵션. 공통 항목 + 포맷별 항목(해당 라이터만 참조).
  /// </summary>
  TExportOptions = record
    // 공통
    IncludeHeader: Boolean;   // 헤더행 포함
    Encoding: TEncoding;      // 텍스트 포맷 인코딩(nil=UTF-8). xlsx 는 무시
    NullText: string;         // 텍스트 포맷의 NULL 표현(기본 빈 문자열)
    // CSV/TSV
    CsvDelimiter: Char;
    CsvQuote: Char;
    CsvBom: Boolean;          // UTF-8 BOM(Excel 한글 호환)
    /// <summary>
    ///   True(기본)면 = + - @ 탭 CR 로 시작하는 글자 값 앞에 작은따옴표를 붙여 글자로 둔다(CSV 수식 주입 방지).
    ///   숫자('-0.5' 같은 음수)는 건드리지 않는다.
    /// </summary>
    /// <remarks>주의: 끄면 '=HYPERLINK(...)' 같은 값이 Excel 에서 열자마자 수식으로 실행된다.</remarks>
    CsvFormulaGuard: Boolean;
    // 포맷별
    Json: TJsonExportOptions;
    Xlsx: TXlsxExportOptions;
    Sql: TSqlExportOptions;
    Html: THtmlExportOptions;

    /// <summary>기본 옵션(CSV 콤마·헤더 포함·UTF-8·JSON typed).</summary>
    class function Default: TExportOptions; static;
    /// <summary>TSV 프리셋(탭 구분).</summary>
    class function Tsv: TExportOptions; static;
  end;

  /// <summary>
  ///   포맷 라이터. WriteFile/WriteStream 이원화 — 하위는 네이티브 한쪽만 구현하고
  ///   나머지는 TExportFormatBase 브리지가 제공한다.
  /// </summary>
  IExportFormat = interface
    ['{A2C8E1F4-7B60-49D3-B5A2-8E1F3C6D0B92}']
    /// <summary>포맷 이름(소문자, 예: 'csv'/'xlsx'/'json').</summary>
    function  FormatName: string;
    /// <summary>기본 파일 확장자(점 없이, 예: 'csv').</summary>
    function  FileExtension: string;
    /// <summary>파일로 내보내기.</summary>
    procedure WriteFile(const ASource: IExportSource; const AFileName: string; const AOptions: TExportOptions);
    /// <summary>스트림으로 내보내기.</summary>
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
  end;

/// <summary>
///   값이 숫자로 그대로 옮겨 써도 되는 정규 표기인지 — JSON 숫자 문법(-?(0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?).
/// </summary>
/// <remarks>
///   주의: 숫자 컬럼이라도 이것이 아니면 글자로 쓴다. 우편번호 '00123' 을 숫자로 쓰면 JSON 이 깨지고
///   SQL·xlsx 에서는 0 이 사라진다. 그리드는 값으로 타입을 추정하므로 이런 값이 숫자 컬럼에 들어온다.
/// </remarks>
function ExportIsPlainNumber(const AValue: string): Boolean;

/// <summary>CSV 수식 주입 방지 — = + - @ 탭 CR 로 시작하는 글자 값 앞에 작은따옴표를 붙인다. 숫자는 그대로.</summary>
function ExportGuardFormula(const AValue: string): string;

implementation

function ExportIsPlainNumber(const AValue: string): Boolean;
begin
  Result := False;
  var LLen := Length(AValue);
  var I := 1;
  if (I <= LLen) and (AValue[I] = '-') then
  begin
    Inc(I);
  end;

  if (I > LLen) or not CharInSet(AValue[I], ['0'..'9']) then
  begin
    Exit;
  end;

  // 정수부 — 0 하나이거나 0 이 아닌 숫자로 시작
  if AValue[I] = '0' then
  begin
    Inc(I);
  end
  else
  begin
    while (I <= LLen) and CharInSet(AValue[I], ['0'..'9']) do
    begin
      Inc(I);
    end;
  end;

  if (I <= LLen) and (AValue[I] = '.') then
  begin
    Inc(I);
    if (I > LLen) or not CharInSet(AValue[I], ['0'..'9']) then
    begin
      Exit;
    end;

    while (I <= LLen) and CharInSet(AValue[I], ['0'..'9']) do
    begin
      Inc(I);
    end;
  end;

  if (I <= LLen) and CharInSet(AValue[I], ['e', 'E']) then
  begin
    Inc(I);
    if (I <= LLen) and CharInSet(AValue[I], ['+', '-']) then
    begin
      Inc(I);
    end;

    if (I > LLen) or not CharInSet(AValue[I], ['0'..'9']) then
    begin
      Exit;
    end;

    while (I <= LLen) and CharInSet(AValue[I], ['0'..'9']) do
    begin
      Inc(I);
    end;
  end;

  Result := I > LLen;
end;

function ExportGuardFormula(const AValue: string): string;
begin
  Result := AValue;
  if (AValue = '') or not CharInSet(AValue[1], ['=', '+', '-', '@', #9, #13]) then
  begin
    Exit;
  end;

  if ExportIsPlainNumber(AValue) then
  begin
    Exit;
  end;

  Result := '''' + AValue;
end;

{$REGION 'TExportOptions'}

class function TExportOptions.Default: TExportOptions;
begin
  Result.IncludeHeader := True;
  Result.Encoding := nil;   // UTF-8
  Result.NullText := '';
  Result.CsvDelimiter := ',';
  Result.CsvQuote := '"';
  Result.CsvBom := True;
  Result.CsvFormulaGuard := True;
  Result.Json.Pretty := False;
  Result.Json.Typed := True;
  Result.Xlsx.SheetName := 'Sheet1';
  Result.Sql.TableName := 'data';
  Result.Sql.QuoteChar := '"';
  Result.Sql.BackslashEscape := False;
  Result.Sql.BinaryStyle := sbsHexString;
  Result.Sql.AutoDialect := True;
  Result.Sql.WithTransaction := False;
  Result.Sql.BeginStatement := '';
  Result.Html.Document := False;
  Result.Html.Title := '';
  Result.Html.Css := '';
  Result.Html.Caption := '';
end;

class function TExportOptions.Tsv: TExportOptions;
begin
  Result := TExportOptions.Default;
  Result.CsvDelimiter := #9;
end;

{$ENDREGION}

end.
