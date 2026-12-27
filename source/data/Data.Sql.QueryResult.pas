/// <summary>
///   DB 엔진에 독립적인 쿼리 실행 결과 컨테이너.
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
  ///   NULL 셀 표현. #1 접두어로 일반 텍스트 'NULL'과 구분.
  ///   그리드에서 NULL 스타일 적용 시 이 값으로 판별합니다.
  ///   모든 DB Provider (SQLite/MySQL/PostgreSQL)에서 동일하게 사용.
  /// </summary>
  NULL_MARKER = #1'NULL';

type
  /// <summary>
  ///   쿼리 실행 결과의 컬럼 정보
  /// </summary>
  TResultColumn = record
    Name: string;
    DeclType: string;
    /// <summary>표의 DECIMAL·NUMERIC 열이고 소수 자리를 아는지. 식의 결과와 자릿수 없는 NUMERIC 은 모릅니다.</summary>
    HasDecimals: Boolean;
    /// <summary>열이 지키는 소수 자리. HasDecimals 일 때만 뜻이 있습니다.</summary>
    Decimals: Integer;
    /// <summary>열이 반올림해 버리는 정수 자리의 수. numeric(5,-2) 는 2 이고 Decimals 는 0 입니다. 보통은 0.</summary>
    RoundedDigits: Integer;
    /// <summary>DECIMAL·NUMERIC 열이나 식이 가질 수 있는 유효 숫자의 수. 서버가 알리지 않으면 0(모름)입니다.</summary>
    /// <remarks>이 함수가 없는 옛 드라이버 DLL 에서도 0 입니다. 0 을 「짧다」로 읽지 마십시오.</remarks>
    Precision: Integer;
  end;

const
  /// <summary>
  ///   BLOB Lazy 조회용 rowid 컬럼 별칭. Data.Sql.SQLite.Query 가 단일 테이블 SELECT 감지 시
  ///   SQL 앞에 'rowid AS _rowid_' 를 자동 부가. 결과 표시 시 그리드에서 자동 숨김.
  /// </summary>
  ROWID_HIDDEN_COL = '_rowid_';

type
  /// <summary>
  ///   BLOB 셀 데이터 (행, 열 기반). 작은 BLOB 은 Data 에 전체 캐싱.
  ///   임계값 초과 시 Data 는 비어있고 SourceTable/SourceColumn/RowId 로 Lazy 조회.
  /// </summary>
  TSqlBlobData = record
    Row: Integer;
    Col: Integer;
    Size: Integer;
    Data: TBytes;            { 캐싱된 전체 데이터. 임계값 초과 시 nil. }
    SourceTable: string;     { Lazy 조회용 — SQLite Provider 가 채움 (단일 테이블 SELECT 한정) }
    SourceColumn: string;    { 표에서의 열 이름(별칭이 아님). 식이면 빈 문자열이고 RowKey 도 없다. }
    RowKey: string;          { 빈 문자열 = 알 수 없음 (Lazy 불가). SQLite rowid 정수문자열,
                               Oracle ROWID, PG ctid, MSSQL hex 등 dialect 별 자유 형식. }
  end;

  /// <summary>
  ///   쿼리 실행 결과 (SELECT 등). DB 엔진에 독립적.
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
    ///   (Row,Col) → FBlobList 인덱스 조회용 캐시를 보장합니다.
    ///   FBlobList 는 append-only 이므로 Count 변동을 감지하면 다시 빌드합니다.
    ///   중복 (Row,Col) 키는 선형 스캔과 동일하게 최소 인덱스를 유지합니다.
    /// </summary>
    procedure EnsureBlobIndex;
    function GetRowCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>0부터 시작하는 행·열 인덱스로 첫 BLOB 항목의 캐시된 바이트를 반환합니다.</summary>
    /// <returns>항목이 없거나 바이트가 캐시되지 않았으면 nil.</returns>
    function GetBlobData(ARow, ACol: Integer): TBytes;
    /// <summary>0부터 시작하는 행·열 인덱스에 BLOB 항목이 등록되어 있는지 확인합니다.</summary>
    /// <remarks>캐시된 바이트가 없는 항목도 등록되어 있으면 True.</remarks>
    function HasBlob(ARow, ACol: Integer): Boolean;

    /// <summary>결과에 등록된 BLOB 셀의 좌표, 크기, 캐시 데이터 및 조회 정보를 담는 목록.</summary>
    /// <remarks>주의: 항목은 끝에만 추가합니다. 개수를 바꾸지 않고 순서나 좌표를 변경하면 조회 인덱스에 반영되지 않을 수 있습니다.</remarks>
    property BlobList: TList<TSqlBlobData> read FBlobList;
    /// <summary>SQL 실행으로 영향을 받은 행 수.</summary>
    /// <remarks>주의: SQL Server 에서 <c>SET NOCOUNT ON</c> 이면 바뀐 행이 있어도 0 이다. 0 을 「그 행이 없다」로 읽을 문장은
    ///   <c>IDbChangeCount.QueryCounted</c> 로 실행하고 <c>ChangesUnknown</c> 도 볼 것.</remarks>
    property Changes: Int64 read FChanges write FChanges;
    /// <summary><c>QueryCounted</c> 로 실행한 문장의 행 수를 알 수 없었으면 True. 그때 Changes 의 0 은 「모름」이다.</summary>
    property ChangesUnknown: Boolean read FChangesUnknown write FChangesUnknown;
    /// <summary>결과 열 순서대로 담은 열 이름과 선언 타입 정보.</summary>
    property Columns: TArray<TResultColumn> read FColumns write FColumns;
    /// <summary>쿼리 처리에 걸린 시간 (밀리초).</summary>
    property ElapsedMs: Double read FElapsedMs write FElapsedMs;
    /// <summary>쿼리 실행이나 결과 읽기 중 발생한 오류 메시지.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>현재 페이지 뒤에 더 읽을 행이 있을 가능성을 나타냅니다.</summary>
    property HasMore: Boolean read FHasMore write FHasMore;
    /// <summary>쿼리가 결과 열을 반환하는지 여부. 결과가 0행이어도 열이 있으면 True.</summary>
    property IsSelect: Boolean read FIsSelect write FIsSelect;
    /// <summary>현재 Rows에 담긴 결과 행 수.</summary>
    property RowCount: Integer read GetRowCount;
    /// <summary>각 결과 행을 열 순서의 문자열 배열로 저장한 목록. SQL NULL은 NULL_MARKER로 표시.</summary>
    property Rows: TList<TArray<string>> read FRows;
    /// <summary>마지막 오류의 SQLSTATE 코드 (예: '42601'). 성공 시 빈 문자열.</summary>
    property SqlState: string read FSqlState write FSqlState;
    /// <summary>쿼리 실행 성공 여부.</summary>
    property Success: Boolean read FSuccess write FSuccess;
  end;

/// <summary>
///   SQL에서 :param 패턴을 추출합니다. (DB 엔진 무관)
/// </summary>
function ExtractSQLParams(const ASQL: string): TArray<string>;

/// <summary>드라이버가 글자로 준 날짜·시각을 값으로 바꾼다.</summary>
/// <remarks>
///   주의: <b>시스템 로캘에 기대지 않는다.</b> 드라이버는 <c>yyyy-mm-dd hh:nn:ss</c> 꼴로 주는데, 그것을
///   <c>TryStrToDateTime</c> 으로 읽으면 날짜 형식이 다른 Windows(영어권의 <c>M/d/yyyy</c>)에서 전부 실패해
///   날짜 컬럼이 NULL 로 보인다 — 그 행을 고쳐 저장하면 NULL 이 DB 에 쓰인다.
///   <para>받는 꼴: <c>yyyy-mm-dd</c>, <c>yyyy-mm-dd hh:nn[:ss[.fff]]</c>(가운데는 공백이나 <c>T</c>),
///   <c>hh:nn[:ss[.fff]]</c>. 뒤에 붙은 시간대 표기는 버리고 적힌 시각을 그대로 쓴다.
///   이 꼴이 아니면 마지막으로 시스템 로캘로 읽어 본다.</para>
/// </remarks>
/// <param name="AText">드라이버가 준 글자.</param>
/// <param name="AValue">읽은 값.</param>
/// <returns>읽었으면 True.</returns>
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
