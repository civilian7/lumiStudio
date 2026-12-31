/// <summary>
///   Query execution result container independent of the DB engine.
/// </summary>
unit Data.Sql.QueryResult;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>
  ///   NULL cell representation. Distinguished from the ordinary text 'NULL' by the #1 prefix.
  ///   The grid uses this value to determine when to apply the NULL style.
  ///   Used identically by all DB Providers (SQLite/MySQL/PostgreSQL).
  /// </summary>
  NULL_MARKER = #1'NULL';

type
  /// <summary>
  ///   Column information of a query execution result
  /// </summary>
  TResultColumn = record
    Name: string;
    DeclType: string;
    /// <summary>Whether it is a DECIMAL or NUMERIC column of a table and its decimal places are known. Unknown for
/// results of expressions and NUMERIC without digit counts.</summary>
    HasDecimals: Boolean;
    /// <summary>The decimal places the column keeps. Meaningful only when HasDecimals.</summary>
    Decimals: Integer;
    /// <summary>Number of integer digits the column rounds away. numeric(5,-2) is 2 and Decimals is 0. Usually
/// 0.</summary>
    RoundedDigits: Integer;
    /// <summary>Number of significant digits a DECIMAL or NUMERIC column or expression can have. 0 (unknown) if the
/// server does not tell.</summary>
    /// <remarks>Also 0 with old driver DLLs without this function. Do not read 0 as 'short'.</remarks>
    Precision: Integer;
  end;

const
  /// <summary>
  ///   Alias of the rowid column for lazy BLOB queries. Data.Sql.SQLite.Query automatically adds
  ///   'rowid AS _rowid_' in front of the SQL when it detects a single-table SELECT. Hidden automatically by the
  ///   grid when showing results.
  /// </summary>
  ROWID_HIDDEN_COL = '_rowid_';

type
  /// <summary>
  ///   BLOB cell data (row/column based). Small BLOBs are cached whole in Data.
  ///   Above the threshold Data is empty and it is queried lazily with SourceTable/SourceColumn/RowId.
  /// </summary>
  TSqlBlobData = record
    Row: Integer;
    Col: Integer;
    Size: Integer;
    Data: TBytes;            { Cached whole data. nil above the threshold. }
    SourceTable: string;     { For lazy queries — filled by the SQLite Provider (single-table SELECT only) }
    SourceColumn: string;    { Column name in the table (not the alias). An empty string for an expression, and there is no RowKey either. }
    RowKey: string;          { empty string = unknown (lazy not possible). SQLite rowid integer string,
                               Oracle ROWID, PG ctid, MSSQL hex etc., free form per dialect. }
  end;

  /// <summary>
  ///   Query execution result (SELECT etc.). Independent of the DB engine.
  /// </summary>
  TQueryResult = class
  private
    FBlobIndex: TDictionary<Int64, Integer>;
    FBlobIndexCount: Integer;
    FBlobList: TList<TSqlBlobData>;
    FChanges: Int64;
    FChangesUnknown: Boolean;
    FColumns: TArray<TResultColumn>;
    FElapsedMs: Double;
    FErrorMessage: string;
    FHasMore: Boolean;
    FIsSelect: Boolean;
    FRows: TList<TArray<string>>;
    FSqlState: string;
    FSuccess: Boolean;

    /// <summary>
    ///   Ensures the cache for looking up (Row,Col) → FBlobList index.
    ///   FBlobList is append-only, so it is rebuilt when a change in Count is detected.
    ///   For duplicate (Row,Col) keys it keeps the lowest index, the same as a linear scan.
    /// </summary>
    procedure EnsureBlobIndex;
    function GetRowCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Returns the cached bytes of the first BLOB item by 0-based row and column index.</summary>
    /// <returns>nil if there is no item or the bytes are not cached.</returns>
    function GetBlobData(ARow, ACol: Integer): TBytes;
    /// <summary>Checks whether a BLOB item is registered at a 0-based row and column index.</summary>
    /// <remarks>True for an item without cached bytes too, if it is registered.</remarks>
    function HasBlob(ARow, ACol: Integer): Boolean;

    /// <summary>List holding the coordinates, size, cached data and query information of the BLOB cells registered in
/// the result.</summary>
    /// <remarks>Warning: add items only at the end. Changing order or coordinates without changing the count may
    /// not be reflected in the lookup index.</remarks>
    property BlobList: TList<TSqlBlobData> read FBlobList;
    /// <summary>Number of rows affected by SQL execution.</summary>
    /// <remarks>Warning: with <c>SET NOCOUNT ON</c> on SQL Server it is 0 even if rows were changed. A statement
    /// that reads 0 as 'the row does not exist' should be run with
    ///   <c>IDbChangeCount.QueryCounted</c>, and <c>ChangesUnknown</c> should be checked too.</remarks>
    property Changes: Int64 read FChanges write FChanges;
    /// <summary>True if the row count of a statement run with <c>QueryCounted</c> could not be known. Then a 0 in
/// Changes means 'unknown'.</summary>
    property ChangesUnknown: Boolean read FChangesUnknown write FChangesUnknown;
    /// <summary>Column names and declared type information, in result column order.</summary>
    property Columns: TArray<TResultColumn> read FColumns write FColumns;
    /// <summary>Time taken to process the query (milliseconds).</summary>
    property ElapsedMs: Double read FElapsedMs write FElapsedMs;
    /// <summary>Error message raised during query execution or result reading.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>Indicates that there may be more rows to read after the current page.</summary>
    property HasMore: Boolean read FHasMore write FHasMore;
    /// <summary>Whether the query returns result columns. True if there are columns even with 0 result rows.</summary>
    property IsSelect: Boolean read FIsSelect write FIsSelect;
    /// <summary>Number of result rows currently held in Rows.</summary>
    property RowCount: Integer read GetRowCount;
    /// <summary>List storing each result row as a string array in column order. SQL NULL is marked with
/// NULL_MARKER.</summary>
    property Rows: TList<TArray<string>> read FRows;
    /// <summary>SQLSTATE code of the last error (e.g. '42601'). An empty string on success.</summary>
    property SqlState: string read FSqlState write FSqlState;
    /// <summary>Whether query execution succeeded.</summary>
    property Success: Boolean read FSuccess write FSuccess;
  end;

/// <summary>
///   Extracts :param patterns from SQL. (DB-engine independent)
/// </summary>
function ExtractSQLParams(const ASQL: string): TArray<string>;

/// <summary>Turns a date and time given by the driver as text into a value.</summary>
/// <remarks>
///   Warning: it does not rely on the system locale. The driver gives it in the form <c>yyyy-mm-dd hh:nn:ss</c>,
///   and reading that with <c>TryStrToDateTime</c> fails entirely on Windows with a different date format (the
///   English <c>M/d/yyyy</c>), so date columns appear as NULL — editing and saving that row writes NULL to the DB.
///   <para>Accepted forms: <c>yyyy-mm-dd</c>, <c>yyyy-mm-dd hh:nn[:ss[.fff]]</c> (a space or <c>T</c> in the
///   middle), <c>hh:nn[:ss[.fff]]</c>. A trailing time zone notation is discarded and the written time is used as
///   is. If it is none of these, it finally tries reading with the system locale.</para>
/// </remarks>
/// <param name="AText">Text the driver gave.</param>
/// <param name="AValue">Value read.</param>
/// <returns>True if read.</returns>
function TryParseDbDateTime(const AText: string; out AValue: TDateTime): Boolean;

implementation

{$REGION 'TryParseDbDateTime'}

/// 숫자 ACount 자리를 읽는다. 자리가 모자라거나 숫자가 아니면 False.
function ReadDigits(const AText: string; var APos: Integer; ACount: Integer; out AValue: Integer): Boolean;
begin
  AValue := 0;
  if APos + ACount - 1 > Length(AText) then
    Exit(False);

  for var I := 0 to ACount - 1 do
  begin
    var LCh := AText[APos + I];
    if (LCh < '0') or (LCh > '9') then
      Exit(False);
    AValue := AValue * 10 + (Ord(LCh) - Ord('0'));
  end;

  Inc(APos, ACount);
  Result := True;
end;

/// 「hh:nn[:ss[.fff…]]」 을 읽는다. 뒤에 붙은 시간대 표기(Z·+09·+09:00)는 읽지 않고 둔다.
function ReadIsoTime(const AText: string; var APos: Integer; out ATime: TDateTime): Boolean;
var
  LHour, LMin, LSec, LMSec: Integer;
begin
  Result := False;
  LSec := 0;
  LMSec := 0;

  if not ReadDigits(AText, APos, 2, LHour) then
    Exit;
  if (APos > Length(AText)) or (AText[APos] <> ':') then
    Exit;
  Inc(APos);
  if not ReadDigits(AText, APos, 2, LMin) then
    Exit;

  if (APos <= Length(AText)) and (AText[APos] = ':') then
  begin
    Inc(APos);
    if not ReadDigits(AText, APos, 2, LSec) then
      Exit;

    if (APos <= Length(AText)) and CharInSet(AText[APos], ['.', ',']) then
    begin
      Inc(APos);
      // 소수 초는 자릿수가 제각각이다(3·6·9). 앞의 세 자리만 밀리초로 쓰고 나머지는 지나간다.
      var LScale := 100;
      var LDigits := 0;
      while (APos <= Length(AText)) and (AText[APos] >= '0') and (AText[APos] <= '9') do
      begin
        if LScale > 0 then
        begin
          Inc(LMSec, (Ord(AText[APos]) - Ord('0')) * LScale);
          LScale := LScale div 10;
        end;
        Inc(APos);
        Inc(LDigits);
      end;

      if LDigits = 0 then
        Exit;
    end;
  end;

  Result := TryEncodeTime(LHour, LMin, LSec, LMSec, ATime);
end;

function TryParseDbDateTime(const AText: string; out AValue: TDateTime): Boolean;
var
  LYear, LMonth, LDay: Integer;
  LDate, LTime: TDateTime;
begin
  AValue := 0;
  var LText := Trim(AText);
  if LText = '' then
    Exit(False);

  var LPos := 1;

  // 날짜가 앞에 오는 꼴: yyyy-mm-dd[ T]hh:nn…
  if (Length(LText) >= 10) and (LText[5] = '-') and (LText[8] = '-') then
  begin
    if ReadDigits(LText, LPos, 4, LYear) then
    begin
      Inc(LPos);
      if ReadDigits(LText, LPos, 2, LMonth) then
      begin
        Inc(LPos);
        if ReadDigits(LText, LPos, 2, LDay) and TryEncodeDate(LYear, LMonth, LDay, LDate) then
        begin
          if LPos > Length(LText) then
          begin
            AValue := LDate;
            Exit(True);
          end;

          if CharInSet(LText[LPos], [' ', 'T', 't']) then
          begin
            Inc(LPos);
            if ReadIsoTime(LText, LPos, LTime) then
            begin
              AValue := LDate + LTime;
              Exit(True);
            end;
          end;
        end;
      end;
    end;
  end
  else
  // 시각만: hh:nn[:ss]
  if (Length(LText) >= 5) and (LText[3] = ':') then
  begin
    if ReadIsoTime(LText, LPos, LTime) then
    begin
      AValue := LTime;
      Exit(True);
    end;
  end;

  // 그 밖의 꼴은 시스템 로캘로 읽어 본다(드라이버가 로캘 형식으로 준 값).
  Result := TryStrToDateTime(LText, AValue);
end;

{$ENDREGION}

{$REGION 'TQueryResult'}
constructor TQueryResult.Create;
begin
  inherited;

  FRows := TList<TArray<string>>.Create;
  FBlobList := TList<TSqlBlobData>.Create;
  FBlobIndex := TDictionary<Int64, Integer>.Create;
  FBlobIndexCount := -1;
  FSuccess := False;
  FIsSelect := False;
  FChanges := 0;
  FChangesUnknown := False;
  FElapsedMs := 0;
end;

destructor TQueryResult.Destroy;
begin
  FBlobIndex.Free;
  FBlobList.Free;
  FRows.Free;

  inherited;
end;

procedure TQueryResult.EnsureBlobIndex;
begin
  { FBlobList 는 append-only — Count 가 빌드 시점과 같으면 캐시 유효. }
  if FBlobIndexCount = FBlobList.Count then
    Exit;

  FBlobIndex.Clear;
  for var I := 0 to FBlobList.Count - 1 do
  begin
    var LKey := (Int64(FBlobList[I].Row) shl 32) or Cardinal(FBlobList[I].Col);
    { 중복 키는 선형 스캔의 "첫 매칭" 과 동일하게 최소 인덱스만 유지. }
    if not FBlobIndex.ContainsKey(LKey) then
      FBlobIndex.Add(LKey, I);
  end;
  FBlobIndexCount := FBlobList.Count;
end;

function TQueryResult.GetBlobData(ARow, ACol: Integer): TBytes;
begin
  Result := nil;
  EnsureBlobIndex;
  var LKey := (Int64(ARow) shl 32) or Cardinal(ACol);
  var LIdx: Integer;
  if FBlobIndex.TryGetValue(LKey, LIdx) then
    Result := FBlobList[LIdx].Data;
end;

function TQueryResult.GetRowCount: Integer;
begin
  Result := FRows.Count;
end;

function TQueryResult.HasBlob(ARow, ACol: Integer): Boolean;
begin
  EnsureBlobIndex;
  var LKey := (Int64(ARow) shl 32) or Cardinal(ACol);
  Result := FBlobIndex.ContainsKey(LKey);
end;
{$ENDREGION}

{$REGION 'Standalone'}
function ExtractSQLParams(const ASQL: string): TArray<string>;
begin
  var LNames := TList<string>.Create;
  try
    var LLen := Length(ASQL);
    // 현재 문자열 리터럴 안인지와 그 종료 문자(작은/큰따옴표). #0 이면 리터럴 밖.
    var LQuoteChar := #0;
    var I := 1;
    while I <= LLen do
    begin
      // 문자열 리터럴 내부: 종료 따옴표를 만날 때까지 모든 문자를 무시(파라미터/주석 비인식).
      if LQuoteChar <> #0 then
      begin
        if ASQL[I] = LQuoteChar then
        begin
          LQuoteChar := #0;
        end;

        Inc(I);
        Continue;
      end;

      var LCh := ASQL[I];

      // 라인 주석 '--' : 줄 끝(개행)까지 스킵.
      if (LCh = '-') and (I < LLen) and (ASQL[I + 1] = '-') then
      begin
        Inc(I, 2);
        while (I <= LLen) and (ASQL[I] <> #10) and (ASQL[I] <> #13) do
          Inc(I);

        Continue;
      end;

      // 블록 주석 '/* ... */' : 종료 시퀀스까지 스킵(중첩은 고려하지 않음).
      if (LCh = '/') and (I < LLen) and (ASQL[I + 1] = '*') then
      begin
        Inc(I, 2);
        while (I < LLen) and not ((ASQL[I] = '*') and (ASQL[I + 1] = '/')) do
          Inc(I);

        Inc(I, 2);
        Continue;
      end;

      // PostgreSQL dollar-quoting '$tag$ ... $tag$' : 시작 태그와 동일 태그로 닫힐 때까지 스킵.
      if LCh = '$' then
      begin
        var LTagEnd := I + 1;
        while (LTagEnd <= LLen) and CharInSet(ASQL[LTagEnd], ['A'..'Z','a'..'z','0'..'9','_']) do
          Inc(LTagEnd);

        if (LTagEnd <= LLen) and (ASQL[LTagEnd] = '$') then
        begin
          var LTag := Copy(ASQL, I, LTagEnd - I + 1);
          var LBodyStart := LTagEnd + 1;
          var LClose := Pos(LTag, ASQL, LBodyStart);
          if LClose > 0 then
          begin
            I := LClose + Length(LTag);
          end
          else
          begin
            I := LLen + 1;
          end;

          Continue;
        end;
      end;

      // 문자열 리터럴 시작.
      if (LCh = '''') or (LCh = '"') then
      begin
        LQuoteChar := LCh;
        Inc(I);
        Continue;
      end;

      // PostgreSQL 캐스트 '::' : 두 콜론 모두 소비하여 뒤따르는 타입명이 파라미터로 오인되지 않게 함.
      if (LCh = ':') and (I < LLen) and (ASQL[I + 1] = ':') then
      begin
        Inc(I, 2);
        Continue;
      end;

      // 바인드 파라미터 ':name'.
      if (LCh = ':') and (I < LLen) and
         CharInSet(ASQL[I + 1], ['A'..'Z','a'..'z','0'..'9','_']) then
      begin
        var LStart := I + 1;
        Inc(I);
        while (I <= LLen) and CharInSet(ASQL[I], ['A'..'Z','a'..'z','0'..'9','_']) do
          Inc(I);

        var LName := Copy(ASQL, LStart, I - LStart);
        if not LNames.Contains(LName) then
        begin
          LNames.Add(LName);
        end;

        Continue;
      end;

      Inc(I);
    end;

    Result := LNames.ToArray;
  finally
    LNames.Free;
  end;
end;
{$ENDREGION}

end.
