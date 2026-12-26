/// <summary>
///   BLOB Phase 2 — 공통 Lazy 로드 헬퍼.
///   각 dialect 의 Query/Connection 이 단일 테이블 SELECT 를 감지하고
///   row 식별자 컬럼 (rowid / ctid / ROWID / %physloc%) 을 자동 부가하기 위한
///   공통 보수적 정규식 + SQL 재작성.
/// </summary>
unit Data.Sql.BlobLazy;

interface

const
  /// <summary>
  ///   BLOB 즉시 캐싱 임계값. 초과 시 Connection.ReadBlobChunk 로 Lazy 조회.
  ///   모든 dialect 공통.
  /// </summary>
  BLOB_EAGER_LIMIT = 5 * 1024 * 1024;

/// <summary>
///   이 스레드가 지금부터 읽는 결과는 크기와 상관없이 BLOB 바이트를 모두 담습니다(데이터셋이 쓴다 — 필드 값은 온전해야 한다).
///   <see cref="EndFullBlobs"/> 와 짝을 맞추며, 겹쳐 부를 수 있습니다.
/// </summary>
procedure BeginFullBlobs;
/// <summary><see cref="BeginFullBlobs"/> 를 끝냅니다.</summary>
procedure EndFullBlobs;
/// <summary>이 크기의 BLOB 을 결과에 바로 담을지: 임계값 이하이거나 BeginFullBlobs 안이면 True.</summary>
function KeepsBlobBytes(ASize: Int64): Boolean;

/// <summary>
///   SQL 이 단일 테이블 SELECT 인지 보수적으로 감지.
///   SELECT 절: 괄호/JOIN/FROM 키워드 미포함 (서브쿼리/JOIN 차단).
///   FROM 절: 단일 식별자 + 옵션 alias.
///   그 뒤: WHERE/ORDER/GROUP/HAVING/LIMIT 또는 끝.
///   DISTINCT 가 포함된 SELECT 는 제외 (행 고유 의사컬럼 주입 시 DISTINCT 의미가 깨지므로).
///   INTO 가 있으면 제외 (결과가 아니라 표를 만드는 문장이라 덧붙인 열이 문법 오류가 되고, 같은 문장을 두 번 보낸다).
///   False negative 일부 허용 (CASE 등 SELECT 절 괄호), false positive 회피 우선.
/// </summary>
function IsSingleTableSelect(const ASQL: string; out ATableName: string): Boolean;

/// <summary>
///   선택 목록의 끝(FROM 바로 앞)에 컬럼 표현식을 별칭과 함께 덧붙인다 — 위치 참조(ORDER BY 2)를 밀지 않게.
///   호출 측이 IsSingleTableSelect 가 True 일 때만 호출 (DISTINCT 쿼리는 그 단계에서 이미 제외됨).
///   방어적으로 DISTINCT 가 감지되면 원본 SQL 을 그대로 반환한다.
/// </summary>
/// <param name="ASQL">
///   원본 SQL
/// </param>
/// <param name="AColumnExpr">
///   삽입할 컬럼 표현식 (예: 'rowid', 'ctid', 'ROWID', '%%physloc%%')
/// </param>
/// <param name="AAlias">
///   결과 컬럼 별칭 (보통 ROWID_HIDDEN_COL)
/// </param>
function InjectColumnAfterSelect(const ASQL, AColumnExpr, AAlias: string): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.RegularExpressions;
{$ENDREGION}

threadvar
  { 0 에서 시작한다 — 이 유닛에는 초기화가 없다. }
  FullBlobDepth: Integer;

procedure BeginFullBlobs;
begin
  Inc(FullBlobDepth);
end;

procedure EndFullBlobs;
begin
  Dec(FullBlobDepth);
end;

function KeepsBlobBytes(ASize: Int64): Boolean;
begin
  Result := (ASize <= BLOB_EAGER_LIMIT) or (FullBlobDepth > 0);
end;

const
  // DISTINCT 는 의사컬럼 주입 시 의미가 바뀌므로(행마다 고유 → 중복제거 무력화)
  // 단일 테이블 SELECT 감지 대상에서 제외한다. DISTINCT 쿼리는 lazy 비활성 → eager 폴백.
  SINGLE_TABLE_SELECT_PATTERN =
    '^\s*SELECT\s+' +
    '(?:(?!\bDISTINCT\b|\bINTO\b|\bFROM\b|\bJOIN\b)[^()])+?' +
    '\s+FROM\s+' +
    '(?:"([^"]+)"|\[([^\]]+)\]|`([^`]+)`|(\w+))' +
    '(?:\s+(?:AS\s+)?\w+)?' +
    '(?:\s+(?:WHERE|ORDER|GROUP|HAVING|LIMIT)\b.*)?' +
    '\s*;?\s*$';

function IsSingleTableSelect(const ASQL: string; out ATableName: string): Boolean;
var
  LMatch: TMatch;
begin
  Result := False;
  ATableName := '';
  LMatch := TRegEx.Match(ASQL, SINGLE_TABLE_SELECT_PATTERN, [roIgnoreCase, roSingleLine]);
  if not LMatch.Success then
    Exit;

  for var I := 1 to 4 do
    if LMatch.Groups[I].Success and (LMatch.Groups[I].Value <> '') then
    begin
      ATableName := LMatch.Groups[I].Value;
      Result := True;
      Exit;
    end;
end;

function InjectColumnAfterSelect(const ASQL, AColumnExpr, AAlias: string): string;
begin
  // DISTINCT 직후에 행 고유 의사컬럼을 넣으면 중복 제거가 무력화되므로 주입하지 않고 원본 반환.
  if TRegEx.IsMatch(ASQL, '^\s*SELECT\s+DISTINCT\b', [roIgnoreCase]) then
  begin
    Exit(ASQL);
  end;

  // 주의: 선택 목록의 <b>끝</b>(FROM 바로 앞)에 붙인다 — 앞에 붙이면 ORDER BY 2·GROUP BY 1 같은 위치 참조가 한 칸씩
  //   밀려 오류 없이 엉뚱하게 정렬·묶였다. 받는 쪽은 열을 이름(ROWID_HIDDEN_COL)으로 찾으므로 자리는 상관없다.
  //   단일 테이블 SELECT 의 선택 목록에는 괄호도 FROM 낱말도 없으므로(IsSingleTableSelect) 첫 FROM 이 그 자리다.
  if not TRegEx.IsMatch(ASQL, '^\s*SELECT\s+', [roIgnoreCase]) then
  begin
    Exit(ASQL);
  end;

  var LFrom := TRegEx.Match(ASQL, '\s+FROM\s+', [roIgnoreCase]);
  if not LFrom.Success then
  begin
    Exit(ASQL);
  end;

  Result := Copy(ASQL, 1, LFrom.Index - 1) + ', ' + AColumnExpr + ' AS ' + AAlias + Copy(ASQL, LFrom.Index, MaxInt);
end;

end.
