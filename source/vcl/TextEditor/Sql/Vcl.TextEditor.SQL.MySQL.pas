unit Vcl.TextEditor.SQL.MySQL;

/// <summary>Registers the MySQL/MariaDB dialect (automatic when in uses).</summary>

interface

implementation

uses
  Vcl.TextEditor.SQL;

procedure RegisterDescriptor(const ADialect: TSQLDialect; const AName: string);
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := ADialect;
  LDescriptor.Name := AName;
  LDescriptor.Keywords := [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE', 'REPLACE',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'CROSS', 'STRAIGHT_JOIN', 'ON', 'USING',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'RLIKE', 'REGEXP', 'BETWEEN', 'IN', 'EXISTS',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'DROP', 'ALTER', 'ADD', 'COLUMN', 'RENAME',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'AUTO_INCREMENT', 'DEFAULT', 'CONSTRAINT',
    'ENGINE', 'CHARSET', 'COLLATE', 'TEMPORARY', 'IF', 'EXISTS', 'NOT',
    'BEGIN', 'END', 'CASE', 'WHEN', 'THEN', 'ELSE', 'COMMIT', 'ROLLBACK', 'START', 'TRANSACTION',
    'DELIMITER', 'PROCEDURE', 'FUNCTION', 'RETURNS', 'TRIGGER',
    'DISTINCT', 'UNION', 'LIMIT', 'OFFSET', 'LOCK', 'FOR', 'UPDATE',
    'TRUE', 'FALSE', 'CAST', 'CONVERT', 'SHOW', 'EXPLAIN', 'ANALYZE'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('GROUP_CONCAT', 'GROUP_CONCAT(expr SEPARATOR s)', '문자열 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('CONCAT', 'CONCAT(s1, s2, ...)', '문자열 연결', 'String'),
    TSQLFunctionInfo.Create('CONCAT_WS', 'CONCAT_WS(sep, s1, s2, ...)', '구분자 연결', 'String'),
    TSQLFunctionInfo.Create('SUBSTRING', 'SUBSTRING(s, pos, len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('NOW', 'NOW()', '현재 시각', 'Date'),
    TSQLFunctionInfo.Create('CURDATE', 'CURDATE()', '현재 날짜', 'Date'),
    TSQLFunctionInfo.Create('DATE_FORMAT', 'DATE_FORMAT(date, fmt)', '날짜 포맷', 'Date'),
    TSQLFunctionInfo.Create('DATE_ADD', 'DATE_ADD(date, INTERVAL n unit)', '날짜 더하기', 'Date'),
    TSQLFunctionInfo.Create('IFNULL', 'IFNULL(expr, default)', 'NULL 대체', 'Conditional'),
    TSQLFunctionInfo.Create('IF', 'IF(cond, t, f)', '조건 분기', 'Conditional'),
    TSQLFunctionInfo.Create('LAST_INSERT_ID', 'LAST_INSERT_ID()', '마지막 자동증가 ID', 'System'),
    TSQLFunctionInfo.Create('JSON_OBJECT', 'JSON_OBJECT(k, v, ...)', 'JSON 객체', 'JSON'),
    TSQLFunctionInfo.Create('JSON_EXTRACT', 'JSON_EXTRACT(json, path)', 'JSON 값 추출', 'JSON')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  // MariaDB 는 MySQL 과 거의 동일한 키워드/함수 — 동일 사전 등록(향후 분리 가능)
  RegisterDescriptor(sdMySQL, 'MySQL');
  RegisterDescriptor(sdMariaDB, 'MariaDB');

end.
