unit Vcl.TextEditor.SQL.Oracle;

/// <summary>Registers the Oracle PL/SQL dialect.</summary>

interface

implementation

uses
  Vcl.TextEditor.SQL;

procedure RegisterOracle;
begin
  var LDescriptor: TSQLDialectDescriptor;
  LDescriptor.Dialect := sdOracle;
  LDescriptor.Name := 'Oracle PL/SQL';
  LDescriptor.Keywords := [
    'SELECT', 'FROM', 'WHERE', 'GROUP', 'ORDER', 'HAVING', 'BY', 'AS',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE', 'MERGE', 'USING', 'MATCHED',
    'JOIN', 'INNER', 'OUTER', 'LEFT', 'RIGHT', 'FULL', 'CROSS', 'NATURAL', 'ON',
    'AND', 'OR', 'NOT', 'NULL', 'IS', 'LIKE', 'BETWEEN', 'IN', 'EXISTS', 'ANY', 'ALL',
    'CREATE', 'TABLE', 'INDEX', 'VIEW', 'SEQUENCE', 'SYNONYM', 'DROP', 'ALTER', 'ADD', 'COLUMN',
    'PRIMARY', 'KEY', 'FOREIGN', 'REFERENCES', 'UNIQUE', 'CHECK', 'DEFAULT', 'CONSTRAINT',
    'BEGIN', 'END', 'IF', 'ELSIF', 'ELSE', 'CASE', 'WHEN', 'THEN', 'LOOP', 'WHILE', 'FOR',
    'COMMIT', 'ROLLBACK', 'SAVEPOINT',
    'DECLARE', 'RETURN', 'PROCEDURE', 'FUNCTION', 'PACKAGE', 'BODY', 'IS', 'TRIGGER',
    'DISTINCT', 'UNION', 'INTERSECT', 'MINUS', 'CONNECT', 'PRIOR', 'START', 'WITH',
    'ROWNUM', 'ROWID', 'LEVEL', 'DUAL',
    'TRUE', 'FALSE', 'CAST', 'NUMBER', 'VARCHAR2', 'NVARCHAR2', 'DATE', 'TIMESTAMP',
    'EXCEPTION', 'RAISE', 'CURSOR', 'OPEN', 'FETCH', 'CLOSE', 'INTO'
  ];
  LDescriptor.Functions := [
    TSQLFunctionInfo.Create('COUNT', 'COUNT(expr)', '행 수', 'Aggregate'),
    TSQLFunctionInfo.Create('SUM', 'SUM(expr)', '합계', 'Aggregate'),
    TSQLFunctionInfo.Create('AVG', 'AVG(expr)', '평균', 'Aggregate'),
    TSQLFunctionInfo.Create('LISTAGG', 'LISTAGG(expr, sep) WITHIN GROUP (...)', '문자열 집계', 'Aggregate'),
    TSQLFunctionInfo.Create('NVL', 'NVL(expr, repl)', 'NULL 대체', 'Conditional'),
    TSQLFunctionInfo.Create('NVL2', 'NVL2(expr, t, f)', 'NULL 분기', 'Conditional'),
    TSQLFunctionInfo.Create('DECODE', 'DECODE(expr, v1, r1, ..., default)', '값별 분기', 'Conditional'),
    TSQLFunctionInfo.Create('COALESCE', 'COALESCE(a, b, ...)', '첫 NOT NULL', 'Conditional'),
    TSQLFunctionInfo.Create('SUBSTR', 'SUBSTR(s, pos, len)', '부분 문자열', 'String'),
    TSQLFunctionInfo.Create('INSTR', 'INSTR(s, sub)', '서브문자열 위치', 'String'),
    TSQLFunctionInfo.Create('TO_CHAR', 'TO_CHAR(value, fmt)', '문자열 변환', 'String'),
    TSQLFunctionInfo.Create('TO_DATE', 'TO_DATE(s, fmt)', '날짜 변환', 'Date'),
    TSQLFunctionInfo.Create('TO_NUMBER', 'TO_NUMBER(s)', '숫자 변환', 'Math'),
    TSQLFunctionInfo.Create('SYSDATE', 'SYSDATE', '현재 날짜/시각', 'Date'),
    TSQLFunctionInfo.Create('SYSTIMESTAMP', 'SYSTIMESTAMP', '고정밀 현재 시각', 'Date'),
    TSQLFunctionInfo.Create('TRUNC', 'TRUNC(date, fmt)', '날짜/숫자 절단', 'Date'),
    TSQLFunctionInfo.Create('ROW_NUMBER', 'ROW_NUMBER() OVER (...)', '행 번호', 'Window'),
    TSQLFunctionInfo.Create('RANK', 'RANK() OVER (...)', '순위', 'Window')
  ];
  TSQLDialectRegistry.RegisterDialect(LDescriptor);
end;

initialization
  RegisterOracle;

end.
