unit Vcl.TextEditor.SQL;

{$REGION 'uses'}
interface

uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Range and text of one SQL statement. Lines are 0-based, characters 1-based (editor TextPosition
///   convention).</summary>
  TSQLStatement = record
    StartLine: Integer;
    StartChar: Integer;
    EndLine: Integer;
    EndChar: Integer;
    Text: string;
  end;

  TSQLStatements = TArray<TSQLStatement>;

  /// <summary>SQL dialect. Used to select keyword and function dictionaries and for compatibility modes.</summary>
  TSQLDialect = (sdGeneric, sdOracle, sdPostgreSQL, sdMySQL, sdMariaDB, sdSQLServer, sdFirebird, sdInterBase, sdSQLite);

  /// <summary>SQL column metadata: used for auto completion candidates and hover display.</summary>
  TSQLColumnInfo = record
    ColumnName: string;
    DataType: string;
    Nullable: Boolean;
    IsPK: Boolean;
    Comment: string;
    /// <summary>Table and column the foreign key points to. Blank if not a foreign key: used for JOIN … ON condition
///   candidates.</summary>
    FKTable: string;
    FKColumn: string;
  end;

  /// <summary>SQL table metadata.</summary>
  TSQLTableInfo = record
    Schema: string;
    TableName: string;
    TableType: string; // 'TABLE' | 'VIEW' and so on
    Columns: TArray<TSQLColumnInfo>;
    Comment: string;
  end;

  /// <summary>SQL function metadata: shows signature and description in auto completion.</summary>
  TSQLFunctionInfo = record
    Name: string;          // 'COUNT'
    Signature: string;     // 'COUNT(expr)' or 'COUNT(*)'
    Description: string;   // '행 수 집계'
    Category: string;      // 'Aggregate' | 'String' | 'Date' | 'Math' | 'Window' | ...
    class function Create(const AName, ASignature, ADescription, ACategory: string): TSQLFunctionInfo; static;
  end;

  /// <summary>Per-dialect keyword and function dictionary: each dialect unit registers it in initialization.</summary>
  TSQLDialectDescriptor = record
    Dialect: TSQLDialect;
    Name: string;
    Keywords: TArray<string>;
    Functions: TArray<TSQLFunctionInfo>;
  end;

  /// <summary>Dialect registry: self-registration pattern. Adding a new dialect only needs writing a new unit and
  /// calling RegisterDialect in initialization (no change to registry or editor code).</summary>
  TSQLDialectRegistry = class
  strict private
    class var FDescriptors: TDictionary<TSQLDialect, TSQLDialectDescriptor>;
    class constructor Create;
    class destructor Destroy;
  public
    class procedure RegisterDialect(const ADescriptor: TSQLDialectDescriptor); static;
    class function Find(const ADialect: TSQLDialect; out ADescriptor: TSQLDialectDescriptor): Boolean; static;
    class function Keywords(const ADialect: TSQLDialect): TArray<string>; static;
    class function Functions(const ADialect: TSQLDialect): TArray<TSQLFunctionInfo>; static;
    class function RegisteredDialects: TArray<TSQLDialect>; static;
  end;

  /// <summary>SQL metadata provider interface: abstracts the host-editor boundary.
  /// The default implementation is an in-memory cache (TSQLSchemaCache adapter). For a host to attach a real DB
  /// layer, implement this interface and assign it to TSQLEditor.MetadataProvider (it decides lazy load, refresh and
  /// cache policy itself).</summary>
  ISQLMetadataProvider = interface
    ['{F8C20B40-5E4F-4F02-A7C3-3C61F4F50A11}']
    function GetTables(const ASchemaName: string = ''): TArray<TSQLTableInfo>;
    function FindTable(const AName: string; out AInfo: TSQLTableInfo): Boolean;
    function FindColumns(const ATableName: string): TArray<TSQLColumnInfo>;
    procedure Invalidate;
  end;

  /// <summary>Schema cache: table and column metadata filled by the host (DB layer).
  /// TSQLEditor queries it for context-aware auto completion and hover. Also exposed as ISQLMetadataProvider through
  /// an adapter (TSQLSchemaCacheProvider).</summary>
  TSQLSchemaCache = class
  strict private
    FDialect: TSQLDialect;
    FTables: TDictionary<string, TSQLTableInfo>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure AddTable(const AInfo: TSQLTableInfo);
    function FindTable(const AName: string; out AInfo: TSQLTableInfo): Boolean;
    function FindColumns(const ATableName: string): TArray<TSQLColumnInfo>;
    function GetTableNames(const AFilter: string = ''): TArray<string>;
    function GetTables(const AFilter: string = ''): TArray<TSQLTableInfo>;
    property Dialect: TSQLDialect read FDialect write FDialect;
  end;

  /// <summary>Ref-counted adapter exposing TSQLSchemaCache as ISQLMetadataProvider.
  /// Used as TSQLEditor's default provider. The host can replace it with a real DB provider.</summary>
  TSQLSchemaCacheProvider = class(TInterfacedObject, ISQLMetadataProvider)
  strict private
    FCache: TSQLSchemaCache;
  public
    constructor Create(const ACache: TSQLSchemaCache);
    function GetTables(const ASchemaName: string = ''): TArray<TSQLTableInfo>;
    function FindTable(const AName: string; out AInfo: TSQLTableInfo): Boolean;
    function FindColumns(const ATableName: string): TArray<TSQLColumnInfo>;
    procedure Invalidate;
  end;

/// <summary>Splits SQL text into executable statements.</summary>
/// <param name="ALines">SQL line list to split (editor Lines)</param>
/// <returns>Statement array. Sections of only blanks and comments, and DELIMITER commands, are excluded.</returns>
/// <remarks>Recognizes strings('...'), identifiers("..."/`...`), line comments(--), block comments(/* */, nested),
///  PostgreSQL dollar quotes($$..$$ / $tag$..$tag$) and MySQL DELIMITER changes.</remarks>
function SplitSQLStatements(const ALines: TStrings): TSQLStatements;

/// <summary>Index of the statement containing the position (0-based line, 1-based character). -1 if none.</summary>
function SQLStatementIndexAt(const AStatements: TSQLStatements; const ALine, AChar: Integer): Integer;

implementation

{$REGION 'TSQLSplitter'}
type
  TSQLSplitterState = (ssNormal, ssLineComment, ssBlockComment, ssSingle, ssDouble, ssBacktick, ssDollar);

  TSQLSplitter = class
  strict private
    FLines: TStrings;
    FList: TList<TSQLStatement>;
    FState: TSQLSplitterState;
    FLine: Integer;          // 현재 줄(0-base)
    FCol: Integer;           // 현재 열(1-base)
    FDelimiter: string;      // 문장 종결자(기본 ';', DELIMITER 로 변경 가능)
    FBlockDepth: Integer;    // 블록주석 중첩 깊이
    FDollarTag: string;      // 달러쿼트 종료 태그(예: '$$', '$body$')
    FHasContent: Boolean;    // 현재 문장에 코드 내용이 있는지
    FStartLine: Integer;
    FStartChar: Integer;
    FEndLine: Integer;
    FEndChar: Integer;
    function CurrentLine: string; inline;
    procedure MarkContent;   // 현재 위치를 문장 내용으로 표시(시작/끝 갱신)
    procedure Emit;          // 누적 문장 방출(내용 있을 때만)
    function ExtractText: string;
    function TryDelimiterCommand: Boolean;
    function MatchesDelimiter: Boolean;
    function TryDollarOpen(out ATag: string): Boolean;
    procedure ProcessNormal;
  public
    function Split(const ALines: TStrings): TSQLStatements;
  end;

function IsLetterOrUnderscore(const ACh: Char): Boolean; inline;
begin
  Result := (ACh = '_') or ((ACh >= 'A') and (ACh <= 'Z')) or ((ACh >= 'a') and (ACh <= 'z'));
end;

function IsIdentChar(const ACh: Char): Boolean; inline;
begin
  Result := IsLetterOrUnderscore(ACh) or ((ACh >= '0') and (ACh <= '9'));
end;

function TSQLSplitter.CurrentLine: string;
begin
  Result := FLines[FLine];
end;

procedure TSQLSplitter.MarkContent;
begin
  if not FHasContent then
  begin
    FHasContent := True;
    FStartLine := FLine;
    FStartChar := FCol;
  end;

  FEndLine := FLine;
  FEndChar := FCol;
end;

function TSQLSplitter.ExtractText: string;
begin
  if FStartLine = FEndLine then
    Exit(Copy(FLines[FStartLine], FStartChar, FEndChar - FStartChar + 1));

  Result := Copy(FLines[FStartLine], FStartChar, MaxInt);

  for var LIndex := FStartLine + 1 to FEndLine - 1 do
    Result := Result + sLineBreak + FLines[LIndex];

  Result := Result + sLineBreak + Copy(FLines[FEndLine], 1, FEndChar);
end;

procedure TSQLSplitter.Emit;
begin
  if FHasContent then
  begin
    var LStatement: TSQLStatement;
    LStatement.StartLine := FStartLine;
    LStatement.StartChar := FStartChar;
    LStatement.EndLine := FEndLine;
    LStatement.EndChar := FEndChar;
    LStatement.Text := ExtractText;
    FList.Add(LStatement);
  end;

  FHasContent := False;
end;

function TSQLSplitter.TryDelimiterCommand: Boolean;
const
  LKeyword = 'DELIMITER';
begin
  Result := False;

  var LText := CurrentLine;
  if FCol + LKeyword.Length - 1 > LText.Length then
    Exit;

  if not SameText(Copy(LText, FCol, LKeyword.Length), LKeyword) then
    Exit;

  var LPos := FCol + LKeyword.Length;

  // 'DELIMITER' 뒤에 공백(또는 줄 끝)이 와야 명령으로 인정(DELIMITERX 같은 식별자 배제)
  if (LPos <= LText.Length) and (LText[LPos] > ' ') then
    Exit;

  while (LPos <= LText.Length) and (LText[LPos] <= ' ') do
    Inc(LPos);

  var LNewDelimiter := '';
  while (LPos <= LText.Length) and (LText[LPos] > ' ') do
  begin
    LNewDelimiter := LNewDelimiter + LText[LPos];
    Inc(LPos);
  end;

  if LNewDelimiter <> '' then
    FDelimiter := LNewDelimiter;

  FCol := LText.Length + 1; // 줄 나머지 소비(명령은 문장으로 방출하지 않음)
  Result := True;
end;

function TSQLSplitter.MatchesDelimiter: Boolean;
begin
  var LText := CurrentLine;
  Result := (FDelimiter <> '') and (FCol + FDelimiter.Length - 1 <= LText.Length) and
    (Copy(LText, FCol, FDelimiter.Length) = FDelimiter);
end;

function TSQLSplitter.TryDollarOpen(out ATag: string): Boolean;
begin
  Result := False;
  ATag := '';

  var LText := CurrentLine; // LText[FCol] = '$'
  var LPos := FCol + 1;

  // 선택적 태그: [A-Za-z_][A-Za-z0-9_]*
  if (LPos <= LText.Length) and IsLetterOrUnderscore(LText[LPos]) then
    while (LPos <= LText.Length) and IsIdentChar(LText[LPos]) do
      Inc(LPos);

  if (LPos <= LText.Length) and (LText[LPos] = '$') then
  begin
    ATag := Copy(LText, FCol, LPos - FCol + 1); // 양끝 '$' 포함
    Result := True;
  end;
end;

procedure TSQLSplitter.ProcessNormal;
begin
  var LText := CurrentLine;
  var LCh := LText[FCol];

  // 문장 시작 지점에서만 DELIMITER 명령 인식
  if not FHasContent and (LCh > ' ') and TryDelimiterCommand then
    Exit;

  // 문장 종결자
  if MatchesDelimiter then
  begin
    Emit;
    Inc(FCol, FDelimiter.Length);
    Exit;
  end;

  // 주석 시작
  if (LCh = '-') and (FCol < LText.Length) and (LText[FCol + 1] = '-') then
  begin
    FState := ssLineComment;
    Inc(FCol, 2);
    Exit;
  end;

  if (LCh = '/') and (FCol < LText.Length) and (LText[FCol + 1] = '*') then
  begin
    FState := ssBlockComment;
    FBlockDepth := 1;
    Inc(FCol, 2);
    Exit;
  end;

  // 문자열/식별자
  if LCh = '''' then
  begin
    MarkContent;
    FState := ssSingle;
    Inc(FCol);
    Exit;
  end;

  if LCh = '"' then
  begin
    MarkContent;
    FState := ssDouble;
    Inc(FCol);
    Exit;
  end;

  if LCh = '`' then
  begin
    MarkContent;
    FState := ssBacktick;
    Inc(FCol);
    Exit;
  end;

  // 달러쿼트(PostgreSQL)
  if LCh = '$' then
  begin
    var LTag: string;
    if TryDollarOpen(LTag) then
    begin
      MarkContent; // 여는 '$' 부터 내용
      FDollarTag := LTag;
      FState := ssDollar;
      FEndChar := FCol + LTag.Length - 1; // 여는 태그 전체를 내용 끝으로
      Inc(FCol, LTag.Length);
      Exit;
    end;
  end;

  // 일반 문자: 비공백이면 내용
  if LCh > ' ' then
    MarkContent;

  Inc(FCol);
end;

function TSQLSplitter.Split(const ALines: TStrings): TSQLStatements;
begin
  FLines := ALines;
  FList := TList<TSQLStatement>.Create;
  try
    FState := ssNormal;
    FDelimiter := ';';
    FHasContent := False;

    for var LLineIndex := 0 to FLines.Count - 1 do
    begin
      FLine := LLineIndex; // for 제어변수는 로컬이어야 하므로 필드에 복사
      FCol := 1;
      var LText := CurrentLine;

      while FCol <= LText.Length do
        case FState of
          ssNormal:
            ProcessNormal;

          ssLineComment:
            FCol := LText.Length + 1; // 줄 끝까지 무시(줄 끝에서 normal 복귀)

          ssBlockComment:
            begin
              if (LText[FCol] = '*') and (FCol < LText.Length) and (LText[FCol + 1] = '/') then
              begin
                Dec(FBlockDepth);
                Inc(FCol, 2);
                if FBlockDepth <= 0 then
                  FState := ssNormal;
              end
              else
              if (LText[FCol] = '/') and (FCol < LText.Length) and (LText[FCol + 1] = '*') then
              begin
                Inc(FBlockDepth); // 중첩(PostgreSQL)
                Inc(FCol, 2);
              end
              else
                Inc(FCol);
            end;

          ssSingle:
            begin
              MarkContent;
              if LText[FCol] = '''' then
              begin
                if (FCol < LText.Length) and (LText[FCol + 1] = '''') then
                begin
                  Inc(FCol); // '' 이스케이프 — 한 문자 더 소비
                  FEndChar := FCol;
                  Inc(FCol);
                end
                else
                begin
                  FState := ssNormal;
                  Inc(FCol);
                end;
              end
              else
                Inc(FCol);
            end;

          ssDouble:
            begin
              MarkContent;
              if LText[FCol] = '"' then
              begin
                if (FCol < LText.Length) and (LText[FCol + 1] = '"') then
                begin
                  Inc(FCol);
                  FEndChar := FCol;
                  Inc(FCol);
                end
                else
                begin
                  FState := ssNormal;
                  Inc(FCol);
                end;
              end
              else
                Inc(FCol);
            end;

          ssBacktick:
            begin
              MarkContent;
              if LText[FCol] = '`' then
                FState := ssNormal;
              Inc(FCol);
            end;

          ssDollar:
            begin
              MarkContent;
              if (LText[FCol] = '$') and (FCol + FDollarTag.Length - 1 <= LText.Length) and
                (Copy(LText, FCol, FDollarTag.Length) = FDollarTag) then
              begin
                FEndChar := FCol + FDollarTag.Length - 1;
                Inc(FCol, FDollarTag.Length);
                FState := ssNormal;
              end
              else
                Inc(FCol);
            end;
        end;

      // 줄 끝: 줄주석은 종료. 문자열/블록주석/달러쿼트는 다음 줄로 이어짐.
      if FState = ssLineComment then
        FState := ssNormal;
    end;

    Emit; // 종결자 없이 끝난 마지막 문장
    Result := FList.ToArray;
  finally
    FList.Free;
  end;
end;
{$ENDREGION}

function SplitSQLStatements(const ALines: TStrings): TSQLStatements;
begin
  if (ALines = nil) or (ALines.Count = 0) then
    Exit(nil);

  var LSplitter := TSQLSplitter.Create;
  try
    Result := LSplitter.Split(ALines);
  finally
    LSplitter.Free;
  end;
end;

function SQLStatementIndexAt(const AStatements: TSQLStatements; const ALine, AChar: Integer): Integer;
begin
  Result := -1;

  for var LIndex := 0 to High(AStatements) do
  begin
    var LStatement := AStatements[LIndex];

    // (ALine, AChar) 가 [Start .. End] 범위 안인가
    var LAfterStart := (ALine > LStatement.StartLine) or
      ((ALine = LStatement.StartLine) and (AChar >= LStatement.StartChar));
    var LBeforeEnd := (ALine < LStatement.EndLine) or
      ((ALine = LStatement.EndLine) and (AChar <= LStatement.EndChar + 1)); // 끝 직후 캐럿 포함

    if LAfterStart and LBeforeEnd then
      Exit(LIndex);
  end;
end;

class function TSQLFunctionInfo.Create(const AName, ASignature, ADescription, ACategory: string): TSQLFunctionInfo;
begin
  Result.Name := AName;
  Result.Signature := ASignature;
  Result.Description := ADescription;
  Result.Category := ACategory;
end;

{$REGION 'TSQLDialectRegistry'}
class constructor TSQLDialectRegistry.Create;
begin
  FDescriptors := TDictionary<TSQLDialect, TSQLDialectDescriptor>.Create;
end;

class destructor TSQLDialectRegistry.Destroy;
begin
  FreeAndNil(FDescriptors);
end;

class procedure TSQLDialectRegistry.RegisterDialect(const ADescriptor: TSQLDialectDescriptor);
begin
  if Assigned(FDescriptors) then
    FDescriptors.AddOrSetValue(ADescriptor.Dialect, ADescriptor);
end;

class function TSQLDialectRegistry.Find(const ADialect: TSQLDialect;
  out ADescriptor: TSQLDialectDescriptor): Boolean;
begin
  Result := Assigned(FDescriptors) and FDescriptors.TryGetValue(ADialect, ADescriptor);
end;

class function TSQLDialectRegistry.Keywords(const ADialect: TSQLDialect): TArray<string>;
begin
  var LDescriptor: TSQLDialectDescriptor;
  if Find(ADialect, LDescriptor) then
    Result := LDescriptor.Keywords
  else
  if (ADialect <> sdGeneric) and Find(sdGeneric, LDescriptor) then
    Result := LDescriptor.Keywords // 등록 안 된 방언은 sdGeneric 으로 폴백
  else
    Result := nil;
end;

class function TSQLDialectRegistry.Functions(const ADialect: TSQLDialect): TArray<TSQLFunctionInfo>;
begin
  var LDescriptor: TSQLDialectDescriptor;
  if Find(ADialect, LDescriptor) then
    Result := LDescriptor.Functions
  else
  if (ADialect <> sdGeneric) and Find(sdGeneric, LDescriptor) then
    Result := LDescriptor.Functions
  else
    Result := nil;
end;

class function TSQLDialectRegistry.RegisteredDialects: TArray<TSQLDialect>;
begin
  if not Assigned(FDescriptors) then
    Exit(nil);

  SetLength(Result, FDescriptors.Count);
  var LIndex := 0;
  for var LKey in FDescriptors.Keys do
  begin
    Result[LIndex] := LKey;
    Inc(LIndex);
  end;
end;
{$ENDREGION}

{$REGION 'TSQLSchemaCache'}
constructor TSQLSchemaCache.Create;
begin
  inherited;
  FTables := TDictionary<string, TSQLTableInfo>.Create;
  FDialect := sdGeneric;
end;

destructor TSQLSchemaCache.Destroy;
begin
  FTables.Free;
  inherited;
end;

procedure TSQLSchemaCache.Clear;
begin
  FTables.Clear;
end;

procedure TSQLSchemaCache.AddTable(const AInfo: TSQLTableInfo);
begin
  FTables.AddOrSetValue(AInfo.TableName.ToUpper, AInfo);
end;

function TSQLSchemaCache.FindTable(const AName: string; out AInfo: TSQLTableInfo): Boolean;
begin
  Result := FTables.TryGetValue(AName.ToUpper, AInfo);
end;

function TSQLSchemaCache.FindColumns(const ATableName: string): TArray<TSQLColumnInfo>;
begin
  var LInfo: TSQLTableInfo;
  if FTables.TryGetValue(ATableName.ToUpper, LInfo) then
    Result := LInfo.Columns
  else
    Result := nil;
end;

function TSQLSchemaCache.GetTableNames(const AFilter: string): TArray<string>;
begin
  var LList := TList<string>.Create;
  try
    var LUpperFilter := AFilter.ToUpper;
    for var LInfo in FTables.Values do
      if (AFilter = '') or (Pos(LUpperFilter, LInfo.TableName.ToUpper) > 0) then
        LList.Add(LInfo.TableName);
    LList.Sort;
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TSQLSchemaCache.GetTables(const AFilter: string): TArray<TSQLTableInfo>;
begin
  var LList := TList<TSQLTableInfo>.Create;
  try
    var LUpperFilter := AFilter.ToUpper;
    for var LInfo in FTables.Values do
      if (AFilter = '') or (Pos(LUpperFilter, LInfo.TableName.ToUpper) > 0) then
        LList.Add(LInfo);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TSQLSchemaCacheProvider'}
constructor TSQLSchemaCacheProvider.Create(const ACache: TSQLSchemaCache);
begin
  inherited Create;
  FCache := ACache;
end;

function TSQLSchemaCacheProvider.GetTables(const ASchemaName: string): TArray<TSQLTableInfo>;
begin
  // 현재 캐시는 schema 분리 없음 — schema 인자는 향후 확장용(무시).
  Result := FCache.GetTables('');
end;

function TSQLSchemaCacheProvider.FindTable(const AName: string; out AInfo: TSQLTableInfo): Boolean;
begin
  Result := FCache.FindTable(AName, AInfo);
end;

function TSQLSchemaCacheProvider.FindColumns(const ATableName: string): TArray<TSQLColumnInfo>;
begin
  Result := FCache.FindColumns(ATableName);
end;

procedure TSQLSchemaCacheProvider.Invalidate;
begin
  // in-memory 캐시는 호스트가 직접 채움 — 어댑터에선 무동작(필요 시 FCache.Clear 로 변경).
end;
{$ENDREGION}

procedure RegisterGenericDialect;
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := sdGeneric;
  LDescriptor.Name := 'SQL (Standard)';
  LDescriptor.Keywords := [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'FULL', 'CROSS', 'ON', 'USING',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'BETWEEN', 'IN', 'EXISTS', 'ANY', 'ALL', 'SOME',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'SCHEMA', 'DROP', 'ALTER', 'ADD', 'COLUMN', 'RENAME',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'CHECK', 'DEFAULT', 'CONSTRAINT',
    'BEGIN', 'END', 'IF', 'ELSE', 'CASE', 'WHEN', 'THEN', 'COMMIT', 'ROLLBACK',
    'DECLARE', 'RETURN', 'PROCEDURE', 'FUNCTION', 'RETURNS', 'TRIGGER',
    'DISTINCT', 'UNION', 'INTERSECT', 'EXCEPT', 'LIMIT', 'OFFSET', 'FETCH',
    'TRUE', 'FALSE', 'CAST', 'CONVERT'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('MIN', 'MIN(expr)', '최소', 'Aggregate'),
    TSQLFunctionInfo.Create('MAX', 'MAX(expr)', '최대', 'Aggregate'),
    TSQLFunctionInfo.Create('UPPER', 'UPPER(s)', '대문자 변환', 'String'),
    TSQLFunctionInfo.Create('LOWER', 'LOWER(s)', '소문자 변환', 'String'),
    TSQLFunctionInfo.Create('LENGTH', 'LENGTH(s)', '문자열 길이', 'String'),
    TSQLFunctionInfo.Create('SUBSTRING', 'SUBSTRING(s, pos, len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('TRIM', 'TRIM(s)', '양끝 공백 제거', 'String'),
    TSQLFunctionInfo.Create('COALESCE', 'COALESCE(a, b, ...)', '첫 NOT NULL 값', 'Conditional'),
    TSQLFunctionInfo.Create('NULLIF', 'NULLIF(a, b)', 'a=b 면 NULL', 'Conditional'),
    TSQLFunctionInfo.Create('CURRENT_DATE', 'CURRENT_DATE', '현재 날짜', 'Date'),
    TSQLFunctionInfo.Create('CURRENT_TIMESTAMP', 'CURRENT_TIMESTAMP', '현재 시각', 'Date')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  RegisterGenericDialect;

end.
