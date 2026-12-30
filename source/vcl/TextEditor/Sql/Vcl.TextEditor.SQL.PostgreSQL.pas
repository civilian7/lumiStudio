unit Vcl.TextEditor.SQL.PostgreSQL;

/// <summary>Registers the PostgreSQL dialect: registered automatically in initialization when in uses.</summary>
/// <remarks>When the host writes `uses Vcl.TextEditor.SQL.PostgreSQL;`, TSQLEditor uses this dialect's keywords and
///  functions for auto completion when Dialect:=sdPostgreSQL.</remarks>

interface

implementation

uses
  Vcl.TextEditor.SQL;

procedure RegisterPostgreSQL;
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := sdPostgreSQL;
  LDescriptor.Name := 'PostgreSQL';
  LDescriptor.Keywords := [
    // 표준 SQL
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'FULL', 'CROSS', 'ON', 'USING', 'LATERAL',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'ILIKE', 'SIMILAR', 'BETWEEN', 'IN', 'EXISTS', 'ANY', 'ALL',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'MATERIALIZED', 'SCHEMA', 'SEQUENCE', 'DROP', 'ALTER', 'ADD', 'COLUMN', 'RENAME',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'CHECK', 'DEFAULT', 'CONSTRAINT',
    'BEGIN', 'END', 'IF', 'ELSE', 'CASE', 'WHEN', 'THEN', 'COMMIT', 'ROLLBACK', 'SAVEPOINT',
    'DECLARE', 'RETURN', 'PROCEDURE', 'FUNCTION', 'RETURNS', 'TRIGGER', 'LANGUAGE',
    'DISTINCT', 'UNION', 'INTERSECT', 'EXCEPT', 'LIMIT', 'OFFSET',
    'TRUE', 'FALSE', 'CAST', 'WITH', 'RECURSIVE', 'RETURNING', 'CONFLICT', 'DO', 'NOTHING',
    'WINDOW', 'OVER', 'PARTITION', 'ROW', 'ROWS', 'RANGE', 'UNBOUNDED', 'PRECEDING', 'FOLLOWING',
    'COPY', 'EXPLAIN', 'ANALYZE', 'VACUUM', 'GRANT', 'REVOKE', 'ROLE'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('STRING_AGG', 'STRING_AGG(expr, delim)', '문자열 연결 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('ARRAY_AGG', 'ARRAY_AGG(expr)', '배열로 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('CONCAT', 'CONCAT(s1, s2, ...)', '문자열 연결', 'String'),
    TSQLFunctionInfo.Create('SUBSTRING', 'SUBSTRING(s FROM pos FOR len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('REGEXP_REPLACE', 'REGEXP_REPLACE(s, pat, repl)', '정규식 치환', 'String'),
    TSQLFunctionInfo.Create('NOW', 'NOW()', '현재 시각(timestamp)', 'Date'),
    TSQLFunctionInfo.Create('DATE_TRUNC', 'DATE_TRUNC(field, ts)', '시간 절단', 'Date'),
    TSQLFunctionInfo.Create('EXTRACT', 'EXTRACT(field FROM ts)', '시간 필드 추출', 'Date'),
    TSQLFunctionInfo.Create('AGE', 'AGE(ts1, ts2)', '시간 차이(interval)', 'Date'),
    TSQLFunctionInfo.Create('COALESCE', 'COALESCE(a, b, ...)', '첫 NOT NULL', 'Conditional'),
    TSQLFunctionInfo.Create('GREATEST', 'GREATEST(a, b, ...)', '최대값', 'Math'),
    TSQLFunctionInfo.Create('LEAST', 'LEAST(a, b, ...)', '최소값', 'Math'),
    TSQLFunctionInfo.Create('ROW_NUMBER', 'ROW_NUMBER() OVER (...)', '행 번호', 'Window'),
    TSQLFunctionInfo.Create('RANK', 'RANK() OVER (...)', '순위', 'Window'),
    TSQLFunctionInfo.Create('DENSE_RANK', 'DENSE_RANK() OVER (...)', '조밀 순위', 'Window'),
    TSQLFunctionInfo.Create('LAG', 'LAG(expr, n)', '이전 행 값', 'Window'),
    TSQLFunctionInfo.Create('LEAD', 'LEAD(expr, n)', '다음 행 값', 'Window'),
    TSQLFunctionInfo.Create('JSON_AGG', 'JSON_AGG(expr)', 'JSON 배열로 집계', 'JSON'),
    TSQLFunctionInfo.Create('JSONB_BUILD_OBJECT', 'JSONB_BUILD_OBJECT(k, v, ...)', 'JSONB 객체 생성', 'JSON')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  RegisterPostgreSQL;

end.
