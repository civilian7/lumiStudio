unit Vcl.TextEditor.SQL.SQLite;

/// <summary>Registers the SQLite dialect (automatic when in uses).</summary>

interface

implementation

uses
  Vcl.TextEditor.SQL;

procedure RegisterSQLite;
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := sdSQLite;
  LDescriptor.Name := 'SQLite';
  LDescriptor.Keywords := [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE', 'REPLACE',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'CROSS', 'NATURAL', 'ON', 'USING',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'GLOB', 'MATCH', 'BETWEEN', 'IN', 'EXISTS',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'DROP', 'ALTER', 'ADD', 'COLUMN', 'RENAME',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'CHECK', 'DEFAULT', 'AUTOINCREMENT',
    'CONSTRAINT', 'WITHOUT', 'ROWID', 'IF', 'EXISTS',
    'BEGIN', 'END', 'CASE', 'WHEN', 'THEN', 'ELSE', 'COMMIT', 'ROLLBACK', 'TRANSACTION',
    'DISTINCT', 'UNION', 'INTERSECT', 'EXCEPT', 'LIMIT', 'OFFSET',
    'TRUE', 'FALSE', 'CAST', 'WITH', 'RECURSIVE', 'RETURNING',
    'PRAGMA', 'ATTACH', 'DETACH', 'VACUUM', 'ANALYZE', 'EXPLAIN'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('GROUP_CONCAT', 'GROUP_CONCAT(expr, sep)', '문자열 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('TOTAL', 'TOTAL(expr)', '합계(0 반환, SUM 과 차이)', 'Aggregate'),
    TSQLFunctionInfo.Create('LENGTH', 'LENGTH(s)', '문자열 길이', 'String'),
    TSQLFunctionInfo.Create('SUBSTR', 'SUBSTR(s, pos, len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('REPLACE', 'REPLACE(s, find, repl)', '문자열 치환', 'String'),
    TSQLFunctionInfo.Create('DATE', 'DATE(ts, ''modifier'')', '날짜 변환', 'Date'),
    TSQLFunctionInfo.Create('DATETIME', 'DATETIME(ts, ''modifier'')', '시각 변환', 'Date'),
    TSQLFunctionInfo.Create('STRFTIME', 'STRFTIME(fmt, ts)', '시각 포맷', 'Date'),
    TSQLFunctionInfo.Create('IFNULL', 'IFNULL(a, b)', 'a NULL 이면 b', 'Conditional'),
    TSQLFunctionInfo.Create('COALESCE', 'COALESCE(a, b, ...)', '첫 NOT NULL', 'Conditional'),
    TSQLFunctionInfo.Create('JSON_EXTRACT', 'JSON_EXTRACT(json, path)', 'JSON 추출', 'JSON'),
    TSQLFunctionInfo.Create('JSON_OBJECT', 'JSON_OBJECT(k, v, ...)', 'JSON 객체', 'JSON'),
    TSQLFunctionInfo.Create('RANDOM', 'RANDOM()', '임의 정수', 'Math'),
    TSQLFunctionInfo.Create('LAST_INSERT_ROWID', 'LAST_INSERT_ROWID()', '마지막 INSERT 의 rowid', 'System')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  RegisterSQLite;

end.
