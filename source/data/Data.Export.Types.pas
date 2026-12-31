/// <summary>
///   FBExport unified data export — core abstractions (source/format/options).
///   Defines the contracts of the orchestration layer, separated from the format primitives (System.Csv/SCXlsx).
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
  ///   NULL marker. Keeps the same value as SCQueryResult.NULL_MARKER (FBDatabase).
  ///   FBExport does not depend on FBDatabase, so the value is inline.
  /// </summary>
  EXPORT_NULL = #1'NULL';

  /// <summary>
  ///   Default stylesheet of the HTML document export (<c>THtmlExportOptions.Document</c>).
  ///   Used when <c>THtmlExportOptions.Css</c> is left empty. To add rules, append them after this value.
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
  /// <summary>Export error.</summary>
  EExportError = class(Exception);

  /// <summary>
  ///   Export progress notification. <c>APercent</c> is 0..100.
  /// </summary>
  TExportProgressProc = reference to procedure(APercent: Integer);

  /// <summary>
  ///   Column value type hint. Format writers use it for formatting (xlsx cell types, JSON number/boolean etc.).
  /// </summary>
  TExportColType = (
    ectText,
    ectInteger,
    ectFloat,
    ectBoolean,
    ectDate,
    ectDateTime,
    /// <summary>Binary (BLOB) — the value is hexadecimal text starting with <c>0x</c>. The SQL writer writes it as an
/// unquoted BLOB literal.</summary>
    ectBinary
  );

  /// <summary>
  ///   Export data supplier. Provides column metadata + row streaming (O(1) memory for large data).
  ///   Values are string representations; IsNull distinguishes NULL from an empty string.
  /// </summary>
  IExportSource = interface
    ['{6E4B1D2A-9F53-4C87-A1E6-2B7C0D9F5A31}']
    /// <summary>Number of columns.</summary>
    function  ColumnCount: Integer;
    /// <summary>Column name (header).</summary>
    function  ColumnName(AIndex: Integer): string;
    /// <summary>Column value type hint.</summary>
    function  ColumnType(AIndex: Integer): TExportColType;
    /// <summary>Advances the cursor to the next row. False if there are no more.</summary>
    function  MoveNext: Boolean;
    /// <summary>Column value of the current row (string).</summary>
    function  Value(AIndex: Integer): string;
    /// <summary>Whether the column of the current row is NULL.</summary>
    function  IsNull(AIndex: Integer): Boolean;
    /// <summary>Moves the cursor back to the start (reuse).</summary>
    procedure Reset;
  end;

  /// <summary>JSON format options.</summary>
  TJsonExportOptions = record
    Pretty: Boolean;   // indentation
    Typed: Boolean;    // output number/bool/null by ColumnType (False=all strings)
  end;

  /// <summary>xlsx format options.</summary>
  /// <remarks>Warning: there is no cell formatting (bold header, number format) — the xlsx engine has no
  ///   formatting API. Date cells go out with the engine's default date format (date and time if there is a
  ///   time).</remarks>
  TXlsxExportOptions = record
    SheetName: string;
  end;

  /// <summary>Literal form the SQL writer uses for BLOB (<c>ectBinary</c>) values.</summary>
  TSqlBinaryStyle = (
    sbsHexString,   // X'0A1B' — SQL standard. SQLite, MySQL, MariaDB
    sbs0x,          // 0x0A1B — SQL Server
    sbsPgBytea,     // '\x0A1B'::bytea — PostgreSQL (X'..' is a bit string, not bytea)
    sbsHexToRaw     // HEXTORAW('0A1B') — Oracle
  );

  /// <summary>SQL (INSERT) format options.</summary>
  TSqlExportOptions = record
    TableName: string;   // target table name (default 'data')
    QuoteChar: Char;     // identifier quote character (default '"' — ANSI). With '[' the closing one is ']' (SQL Server)
    /// <summary>
    ///   If True, backslashes inside string literals are also written twice (default False). Turn it on for a file
    ///   to be loaded back into MySQL or MariaDB.
    /// </summary>
    /// <remarks>
    ///   Warning: MySQL's default sql_mode reads a backslash inside a literal as an escape. With this off, a value
    ///   ending in <c>x\</c> swallows the closing quote, so the next column value may be executed as SQL. Turned on
    ///   for another DB, backslashes go in doubled.
    /// </remarks>
    BackslashEscape: Boolean;
    /// <summary>BLOB (<c>ectBinary</c>) literal form (default <c>sbsHexString</c>). Match it to the target
/// DB.</summary>
    BinaryStyle: TSqlBinaryStyle;
    /// <summary>
    ///   If True (default), <c>TDBExport</c> fills <c>QuoteChar</c>, <c>BackslashEscape</c>, <c>BinaryStyle</c> and
    ///   <c>BeginStatement</c> from the connection's dialect. Items the caller changed from the default are not
    ///   touched.
    /// </summary>
    /// <remarks>
    ///   Warning: a "changed item" is judged by whether it differs from the default. If you deliberately chose a
    ///   value equal to the default (e.g. a MySQL target with <c>QuoteChar = '"'</c>), set this to False so that it
    ///   goes out as is.
    ///   Warning: SQL produced without a connection (<c>TDataExport</c>, grid and pivot export) ignores this value
    ///   and uses the ANSI defaults. For a file to be loaded into MySQL or MariaDB, turn
    ///   <c>BackslashEscape</c> on yourself.
    /// </remarks>
    AutoDialect: Boolean;
    /// <summary>
    ///   If True, the whole INSERT statements are placed between a transaction start statement and <c>COMMIT;</c>
    ///   (default False).
    /// </summary>
    WithTransaction: Boolean;
    /// <summary>
    ///   The start statement to put first when <c>WithTransaction</c> (without a semicolon). An empty string means
    ///   <c>BEGIN TRANSACTION</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the default statement works in SQLite, PostgreSQL and SQL Server. MySQL uses
    ///   <c>START TRANSACTION</c> and Oracle starts without a statement, so change this value for a file aimed at
    ///   those targets.
    /// </remarks>
    BeginStatement: string;
  end;

  /// <summary>HTML format options.</summary>
  THtmlExportOptions = record
    /// <summary>
    ///   If True, the table is wrapped in a <c>&lt;!DOCTYPE html&gt;</c> document (with title, style and note line).
    ///   If False (default), only the <c>&lt;table&gt;</c> fragment is output.
    /// </summary>
    Document: Boolean;
    /// <summary>Document title (<c>&lt;title&gt;</c>). An empty string leaves out the title element.</summary>
    Title: string;
    /// <summary>Content of the document's <c>&lt;style&gt;</c>. An empty string means <c>EXPORT_HTML_CSS</c>.</summary>
    Css: string;
    /// <summary>One note line to put above the table (<c>class="meta"</c>). Put in HTML-escaped. Omitted if
/// empty.</summary>
    Caption: string;
  end;

  /// <summary>
  ///   Export options. Common items + per-format items (read only by the corresponding writer).
  /// </summary>
  TExportOptions = record
    // common
    IncludeHeader: Boolean;   // include the header row
    Encoding: TEncoding;      // text format encoding (nil=UTF-8). Ignored by xlsx
    NullText: string;         // NULL representation in text formats (default empty string)
    // CSV/TSV
    CsvDelimiter: Char;
    CsvQuote: Char;
    CsvBom: Boolean;          // UTF-8 BOM (Excel Korean compatibility)
    /// <summary>
    ///   If True (default), a single quote is put before a text value starting with = + - @ tab CR so that it stays
    ///   text (prevents CSV formula injection). Numbers (negatives such as '-0.5') are not touched.
    /// </summary>
    /// <remarks>Warning: with this off, a value such as '=HYPERLINK(...)' runs as a formula as soon as it is
    /// opened in Excel.</remarks>
    CsvFormulaGuard: Boolean;
    // per format
    Json: TJsonExportOptions;
    Xlsx: TXlsxExportOptions;
    Sql: TSqlExportOptions;
    Html: THtmlExportOptions;

    /// <summary>Default options (CSV comma, header included, UTF-8, JSON typed).</summary>
    class function Default: TExportOptions; static;
    /// <summary>TSV preset (tab separated).</summary>
    class function Tsv: TExportOptions; static;
  end;

  /// <summary>
  ///   Format writer. Split into WriteFile/WriteStream — a descendant implements only the native one, and the
  ///   TExportFormatBase bridge provides the rest.
  /// </summary>
  IExportFormat = interface
    ['{A2C8E1F4-7B60-49D3-B5A2-8E1F3C6D0B92}']
    /// <summary>Format name (lowercase, e.g. 'csv'/'xlsx'/'json').</summary>
    function  FormatName: string;
    /// <summary>Default file extension (without the dot, e.g. 'csv').</summary>
    function  FileExtension: string;
    /// <summary>Exports to a file.</summary>
    procedure WriteFile(const ASource: IExportSource; const AFileName: string; const AOptions: TExportOptions);
    /// <summary>Exports to a stream.</summary>
    procedure WriteStream(const ASource: IExportSource; AStream: TStream; const AOptions: TExportOptions);
  end;

/// <summary>
///   Whether the value is a canonical notation that may be written as a number as is — the JSON number grammar
///   (-?(0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?).
/// </summary>
/// <remarks>
///   Warning: even in a numeric column, anything else is written as text. Writing the postal code '00123' as a
///   number breaks JSON and loses the 0 in SQL and xlsx. The grid infers types from values, so such values do
///   come into numeric columns.
/// </remarks>
function ExportIsPlainNumber(const AValue: string): Boolean;

/// <summary>Prevents CSV formula injection — puts a single quote before a text value starting with = + - @ tab CR.
/// Numbers stay as they are.</summary>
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
