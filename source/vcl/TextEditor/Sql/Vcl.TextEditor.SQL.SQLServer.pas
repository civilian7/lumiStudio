unit Vcl.TextEditor.SQL.SQLServer;

/// <summary>Registers the Microsoft SQL Server (T-SQL) dialect.</summary>

interface

implementation

uses
  Vcl.TextEditor.SQL;

procedure RegisterSQLServer;
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := sdSQLServer;
  LDescriptor.Name := 'SQL Server (T-SQL)';
  LDescriptor.Keywords := [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS', 'TOP',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE', 'MERGE', 'OUTPUT',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'FULL', 'CROSS', 'APPLY', 'ON',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'BETWEEN', 'IN', 'EXISTS',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'SCHEMA', 'DROP', 'ALTER', 'ADD', 'COLUMN',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'CHECK', 'DEFAULT', 'CONSTRAINT', 'IDENTITY',
    'BEGIN', 'END', 'IF', 'ELSE', 'CASE', 'WHEN', 'THEN', 'TRY', 'CATCH', 'THROW',
    'COMMIT', 'ROLLBACK', 'TRANSACTION', 'TRAN', 'SAVE',
    'DECLARE', 'RETURN', 'PROCEDURE', 'FUNCTION', 'RETURNS', 'TRIGGER',
    'DISTINCT', 'UNION', 'INTERSECT', 'EXCEPT', 'OFFSET', 'FETCH', 'NEXT',
    'TRUE', 'FALSE', 'CAST', 'CONVERT', 'WITH', 'CTE', 'PIVOT', 'UNPIVOT',
    'GO', 'USE', 'EXEC', 'EXECUTE', 'PRINT', 'RAISERROR'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('STRING_AGG', 'STRING_AGG(expr, sep)', '문자열 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('LEN', 'LEN(s)', '문자열 길이(우측 공백 제외)', 'String'),
    TSQLFunctionInfo.Create('DATALENGTH', 'DATALENGTH(s)', '바이트 길이', 'String'),
    TSQLFunctionInfo.Create('SUBSTRING', 'SUBSTRING(s, pos, len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('CONCAT', 'CONCAT(s1, s2, ...)', '문자열 연결', 'String'),
    TSQLFunctionInfo.Create('GETDATE', 'GETDATE()', '현재 시각', 'Date'),
    TSQLFunctionInfo.Create('SYSDATETIME', 'SYSDATETIME()', '고정밀 현재 시각', 'Date'),
    TSQLFunctionInfo.Create('DATEADD', 'DATEADD(unit, n, date)', '날짜 더하기', 'Date'),
    TSQLFunctionInfo.Create('DATEDIFF', 'DATEDIFF(unit, d1, d2)', '날짜 차이', 'Date'),
    TSQLFunctionInfo.Create('FORMAT', 'FORMAT(value, fmt)', '값 포맷팅', 'String'),
    TSQLFunctionInfo.Create('ISNULL', 'ISNULL(expr, repl)', 'NULL 대체', 'Conditional'),
    TSQLFunctionInfo.Create('COALESCE', 'COALESCE(a, b, ...)', '첫 NOT NULL', 'Conditional'),
    TSQLFunctionInfo.Create('IIF', 'IIF(cond, t, f)', '조건 분기', 'Conditional'),
    TSQLFunctionInfo.Create('ROW_NUMBER', 'ROW_NUMBER() OVER (...)', '행 번호', 'Window'),
    TSQLFunctionInfo.Create('RANK', 'RANK() OVER (...)', '순위', 'Window'),
    TSQLFunctionInfo.Create('NEWID', 'NEWID()', '새 GUID', 'System'),
    TSQLFunctionInfo.Create('SCOPE_IDENTITY', 'SCOPE_IDENTITY()', '현재 스코프 IDENTITY 값', 'System')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  RegisterSQLServer;

end.
