/// <summary>
///   SQL tracing — records in <c>TLog</c> the statements a connection actually sent, with the time taken, row
///   count and errors.
/// </summary>
unit Data.Sql.Trace;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Provider,
  Data.Sql.QueryResult;
{$ENDREGION}

type
  /// <summary>
  ///   Turns SQL tracing on and off and records. Off by default; turn it on with <c>TSqlTrace.Enabled := True</c>
  ///   or the environment variable
  ///   <c>LUMI_SQL_TRACE=1</c>. Records go with the tag <c>SQL</c> (success is Debug, failure is Warning).
  /// </summary>
  /// <remarks>
  ///   Warning: for parameters only kind and length are kept — values may contain personal information. Parameter
  ///   values in error text are hidden too. String literals written directly in a statement are also hidden and
  ///   comments are removed. For statements that handle passwords (<c>PRAGMA key</c>,
  ///   <c>ATTACH … KEY</c>, <c>ALTER USER … PASSWORD</c>, <c>IDENTIFIED BY</c>), everything after those words is
  ///   hidden and the error text is not kept either. Text written in double quotes (usually names) and numbers
  ///   remain, so pass values as parameters.
  /// </remarks>
  TSqlTrace = class sealed
  private
    class var FEnabled: Boolean;
    class constructor Create;
    class procedure Write(const ASQL: string; const AParams: TArray<TParamValue>; const AOutcome: string;
      AFailed: Boolean); static;
    class function ElapsedText(AStarted: Int64): string; static;
    class function HideSecrets(const AStatement: string; var AHasSecret: Boolean): string; static;
  public
    const
      /// <summary>Tag of the records.</summary>
      Tag = 'SQL';

    /// <summary>Starts timing. Pass the returned value to the methods below.</summary>
    class function Start: Int64; static;
    /// <summary>Records a finished statement.</summary>
    class procedure Done(const ASQL: string; AStarted: Int64); overload; static;
    /// <summary>Records a statement with a result. If the result failed, records it as an error.</summary>
    class procedure Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      AResult: TQueryResult); overload; static;
    /// <summary>Records a statement of a result read one row at a time. If the result failed, records it as an
/// error.</summary>
    class procedure Done(const ASQL: string; AStarted: Int64; const AResult: IQueryResult); overload; static;
    /// <summary>Records a statement whose changed row count is known.</summary>
    class procedure Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      AChanges: Int64); overload; static;
    /// <summary>Records a statement that ended with an exception.</summary>
    class procedure Failed(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      const AError: string); static;

    /// <summary>Parameter names, kinds and lengths. No values.</summary>
    class function DescribeParams(const AParams: TArray<TParamValue>): string; static;
    /// <summary>
    ///   The statement that may be kept — replaces string literals with <c>'***'</c>, removes comments, and hides
    ///   the rest of statements that handle passwords.
    /// </summary>
    /// <param name="ALiterals">Contents of the string literals in the statement (to hide them in error text
    /// too).</param>
    /// <param name="AHasSecret">Whether there is a statement that handles passwords.</param>
    class function SafeSql(const ASQL: string; out ALiterals: TArray<string>; out AHasSecret: Boolean): string; static;
    /// <summary>Hides parameter values contained in text (databases sometimes put values in error text).</summary>
    class function MaskValues(const AText: string; const AParams: TArray<TParamValue>): string; static;

    /// <summary>Whether tracing (off by default).</summary>
    class property Enabled: Boolean read FEnabled write FEnabled;
  end;

implementation

{$REGION 'uses'}
uses
  System.Diagnostics,
  System.Log;
{$ENDREGION}

{$REGION 'TSqlTrace'}
class constructor TSqlTrace.Create;
begin
  FEnabled := GetEnvironmentVariable('LUMI_SQL_TRACE') = '1';
end;

class function TSqlTrace.Start: Int64;
begin
  Result := TStopwatch.GetTimeStamp;
end;

class function TSqlTrace.ElapsedText(AStarted: Int64): string;
begin
  var LMs := (TStopwatch.GetTimeStamp - AStarted) * 1000 / TStopwatch.Frequency;
  Result := FormatFloat('0.0', LMs, TFormatSettings.Invariant) + ' ms';
end;

class function TSqlTrace.DescribeParams(const AParams: TArray<TParamValue>): string;
begin
  Result := '';
  for var I := 0 to High(AParams) do
  begin
    var LKind := case AParams[I].Kind of
      pkText: 'text(' + IntToStr(Length(AParams[I].Value)) + ')';
      pkInteger: 'integer';
      pkFloat: 'float';
      pkBoolean: 'boolean';
      pkDateTime: 'datetime';
      pkBlob: 'blob(' + IntToStr(Length(AParams[I].BlobData)) + ')';
      else 'null';
    if AParams[I].Direction <> pdIn then
      LKind := LKind + ' out';

    if Result <> '' then
      Result := Result + ', ';
    if AParams[I].Name <> '' then
      Result := Result + AParams[I].Name + ' ' + LKind
    else
      Result := Result + IntToStr(I + 1) + ' ' + LKind;
  end;
end;

class function TSqlTrace.HideSecrets(const AStatement: string; var AHasSecret: Boolean): string;

  function IsWordChar(AChar: Char): Boolean;
  begin
    Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9', '_']);
  end;

begin
  Result := AStatement;
  var LVerb := '';
  var LObject := '';
  var LAt := 1;
  while LAt <= Length(AStatement) do
  begin
    if not IsWordChar(AStatement[LAt]) then
    begin
      Inc(LAt);
      Continue;
    end;

    var LStart := LAt;
    while (LAt <= Length(AStatement)) and IsWordChar(AStatement[LAt]) do
      Inc(LAt);
    var LWord := UpperCase(Copy(AStatement, LStart, LAt - LStart));

    var LSecret := False;
    if LVerb = '' then
    begin
      LVerb := LWord;
      if not ((LVerb = 'PRAGMA') or (LVerb = 'ATTACH') or (LVerb = 'CREATE') or (LVerb = 'ALTER') or (LVerb = 'SET') or
        (LVerb = 'GRANT')) then
        Exit;
    end
    else if LVerb = 'PRAGMA' then
      { key, rekey, hexkey, textkey, hexrekey … — foreign_key_list 같은 것은 KEY 로 끝나지 않는다. }
      LSecret := LWord.EndsWith('KEY')
    else
    begin
      if LObject = '' then
      begin
        LObject := LWord;
        { 표의 열 이름이 password 이거나 PRIMARY KEY 가 있는 것은 암호가 아니다. }
        if (LVerb <> 'ATTACH') and ((LObject = 'TABLE') or (LObject = 'INDEX') or (LObject = 'VIEW') or
          (LObject = 'UNIQUE') or (LObject = 'TRIGGER')) then
          Exit;
      end;
      LSecret := (LWord = 'KEY') or (LWord = 'PASSWORD') or (LWord = 'PWD') or (LWord = 'IDENTIFIED') or
        (LWord = 'SECRET');
    end;

    if LSecret then
    begin
      AHasSecret := True;
      Exit(Copy(AStatement, 1, LAt - 1) + ' ***');
    end;
  end;
end;

class function TSqlTrace.SafeSql(const ASQL: string; out ALiterals: TArray<string>; out AHasSecret: Boolean): string;
begin
  ALiterals := nil;
  AHasSecret := False;
  Result := '';
  var LStatement := '';
  var LAt := 1;
  var LLength := Length(ASQL);
  while LAt <= LLength do
  begin
    var LChar := ASQL[LAt];
    var LNext := if LAt < LLength then ASQL[LAt + 1] else #0;

    if (LChar = '-') and (LNext = '-') then
    begin
      while (LAt <= LLength) and not CharInSet(ASQL[LAt], [#13, #10]) do
        Inc(LAt);
    end
    else if (LChar = '/') and (LNext = '*') then
    begin
      Inc(LAt, 2);
      while (LAt <= LLength) and not ((ASQL[LAt] = '*') and (LAt < LLength) and (ASQL[LAt + 1] = '/')) do
        Inc(LAt);
      Inc(LAt, 2);
      LStatement := LStatement + ' ';
    end
    else if LChar = '"' then
    begin
      { 이름 — 그 안의 작은따옴표나 -- 를 글로 읽지 않게 통째로 넘긴다. }
      var LStart := LAt;
      Inc(LAt);
      while (LAt <= LLength) and (ASQL[LAt] <> '"') do
        Inc(LAt);
      Inc(LAt);
      LStatement := LStatement + Copy(ASQL, LStart, LAt - LStart);
    end
    else if LChar = '''' then
    begin
      Inc(LAt);
      var LStart := LAt;
      var LUnsure := False;
      while LAt <= LLength do
      begin
        if ASQL[LAt] <> '''' then
          Inc(LAt)
        else if (LAt < LLength) and (ASQL[LAt + 1] = '''') then
          Inc(LAt, 2)
        else
        begin
          { \' 가 끝인지 이어지는지는 데이터베이스마다 다르다 — 모르면 나머지를 모두 가린다. }
          LUnsure := (LAt > LStart) and (ASQL[LAt - 1] = '\');
          Break;
        end;
      end;
      if LUnsure then
        LAt := LLength + 1;
      ALiterals := ALiterals + [Copy(ASQL, LStart, LAt - LStart)];
      Inc(LAt);
      LStatement := LStatement + '''***''';
    end
    else if (LChar = '$') and ((LNext = '$') or CharInSet(LNext, ['A'..'Z', 'a'..'z', '_'])) then
    begin
      { PostgreSQL 의 $태그$…$태그$ — 태그가 아니면($name 매개변수) 그대로 둔다. }
      var LEnd := LAt + 1;
      while (LEnd <= LLength) and CharInSet(ASQL[LEnd], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(LEnd);
      if (LEnd > LLength) or (ASQL[LEnd] <> '$') then
      begin
        LStatement := LStatement + Copy(ASQL, LAt, LEnd - LAt);
        LAt := LEnd;
      end
      else
      begin
        var LTag := Copy(ASQL, LAt, LEnd - LAt + 1);
        var LClose := ASQL.IndexOf(LTag, LEnd);
        ALiterals := ALiterals + [if LClose < 0 then Copy(ASQL, LEnd + 1) else Copy(ASQL, LEnd + 1, LClose - LEnd)];
        LAt := if LClose < 0 then LLength + 1 else LClose + 1 + Length(LTag);
        LStatement := LStatement + '''***''';
      end;
    end
    else
    begin
      if LChar = ';' then
      begin
        Result := Result + HideSecrets(LStatement, AHasSecret) + ';';
        LStatement := '';
      end
      else
        LStatement := LStatement + LChar;
      Inc(LAt);
    end;
  end;

  Result := (Result + HideSecrets(LStatement, AHasSecret)).Trim;
end;

class function TSqlTrace.MaskValues(const AText: string; const AParams: TArray<TParamValue>): string;
begin
  Result := AText;
  for var LParam in AParams do
  begin
    var LValue := case LParam.Kind of
      pkText: LParam.Value;
      pkInteger: IntToStr(LParam.IntValue);
      else '';
    { 한 글자는 가리지 않는다 — 오류 글의 다른 글자까지 뭉갠다. }
    if Length(LValue) > 1 then
      Result := Result.Replace(LValue, '***');
  end;
end;

class procedure TSqlTrace.Write(const ASQL: string; const AParams: TArray<TParamValue>; const AOutcome: string;
  AFailed: Boolean);
begin
  var LLevel := if AFailed then llWarning else llDebug;
  if not TLog.Instance.Enabled(LLevel) then
    Exit;

  var LParams := DescribeParams(AParams);
  var LLiterals: TArray<string>;
  var LHasSecret: Boolean;
  var LSQL := SafeSql(ASQL, LLiterals, LHasSecret);
  { 한 줄 글 — 줄을 이어 붙인다. 줄을 살린 문장은 여러 줄일 때 상세로 함께 남는다. }
  var LLine := '';
  for var LPart in LSQL.Split([#13, #10]) do
    if LPart.Trim <> '' then
      LLine := LLine + (if LLine = '' then '' else ' ') + LPart.Trim;

  var LText := AOutcome + ' | ' + LLine;
  if LParams <> '' then
    LText := LText + ' | ' + LParams;
  if LSQL.IndexOf(#10) >= 0 then
    TLog.Instance.LogDetail(LText, LSQL, LLevel, Tag, 'sql')
  else
    TLog.Instance.Log(LText, LLevel, Tag);
end;

class procedure TSqlTrace.Done(const ASQL: string; AStarted: Int64);
begin
  Write(ASQL, nil, ElapsedText(AStarted), False);
end;

class procedure TSqlTrace.Done(const ASQL: string; AStarted: Int64; const AResult: IQueryResult);
begin
  if Assigned(AResult) and not AResult.Success then
    Failed(ASQL, nil, AStarted, AResult.ErrorMessage)
  else if Assigned(AResult) and AResult.IsSelect then
    Write(ASQL, nil, ElapsedText(AStarted) + ', ' + IntToStr(AResult.RowCount) + ' rows', False)
  else if Assigned(AResult) then
    Done(ASQL, nil, AStarted, AResult.Changes)
  else
    Done(ASQL, AStarted);
end;

class procedure TSqlTrace.Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
  AResult: TQueryResult);
begin
  if AResult = nil then
    Write(ASQL, AParams, ElapsedText(AStarted), False)
  else if not AResult.Success then
    Failed(ASQL, AParams, AStarted, AResult.ErrorMessage)
  else if AResult.IsSelect then
    Write(ASQL, AParams, ElapsedText(AStarted) + ', ' + IntToStr(AResult.RowCount) +
      (if AResult.HasMore then '+ rows' else ' rows'), False)
  else
    Done(ASQL, AParams, AStarted, AResult.Changes);
end;

class procedure TSqlTrace.Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
  AChanges: Int64);
begin
  Write(ASQL, AParams, ElapsedText(AStarted) + ', ' + IntToStr(AChanges) + ' changed', False);
end;

class procedure TSqlTrace.Failed(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
  const AError: string);
begin
  var LLiterals: TArray<string>;
  var LHasSecret: Boolean;
  SafeSql(ASQL, LLiterals, LHasSecret);
  { 암호를 다루는 문장의 오류 글은 문장의 어느 토막이든 옮겨 적을 수 있다. }
  var LError := if LHasSecret then '***' else MaskValues(AError, AParams);
  for var LLiteral in LLiterals do
    if Length(LLiteral) > 1 then
      LError := LError.Replace(LLiteral, '***');
  Write(ASQL, AParams, ElapsedText(AStarted) + ', failed: ' + LError, True);
end;
{$ENDREGION}

end.
