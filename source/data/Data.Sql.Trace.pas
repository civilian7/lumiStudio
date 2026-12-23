/// <summary>
///   SQL 추적 — 연결이 실제로 보낸 문장을 걸린 시간·행 수·오류와 함께 <c>TLog</c> 에 남깁니다.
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
  ///   SQL 추적의 켬·끔과 기록. 기본은 꺼져 있고, <c>TSqlTrace.Enabled := True</c> 나 환경 변수
  ///   <c>LUMI_SQL_TRACE=1</c> 로 켭니다. 기록은 태그 <c>SQL</c> 로 갑니다(성공은 Debug, 실패는 Warning).
  /// </summary>
  /// <remarks>
  ///   주의: 매개변수는 종류와 길이만 남깁니다 — 값에는 개인 정보가 들 수 있습니다. 오류 글에 든 매개변수 값도 가립니다.
  ///   문장에 직접 써 넣은 문자열 리터럴도 가리고 주석은 뺍니다. 암호를 다루는 문장(<c>PRAGMA key</c>,
  ///   <c>ATTACH … KEY</c>, <c>ALTER USER … PASSWORD</c>, <c>IDENTIFIED BY</c>)은 그 낱말 뒤를 모두 가리고 오류 글도 남기지
  ///   않습니다. 큰따옴표로 쓴 글(보통 이름)과 숫자는 남으므로, 값은 매개변수로 넘기십시오.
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
      /// <summary>기록의 태그.</summary>
      Tag = 'SQL';

    /// <summary>시간을 재기 시작합니다. 돌려준 값을 아래 메서드에 넘깁니다.</summary>
    class function Start: Int64; static;
    /// <summary>끝난 문장을 남깁니다.</summary>
    class procedure Done(const ASQL: string; AStarted: Int64); overload; static;
    /// <summary>결과가 있는 문장을 남깁니다. 결과가 실패면 오류로 남깁니다.</summary>
    class procedure Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      AResult: TQueryResult); overload; static;
    /// <summary>행을 하나씩 읽는 결과의 문장을 남깁니다. 결과가 실패면 오류로 남깁니다.</summary>
    class procedure Done(const ASQL: string; AStarted: Int64; const AResult: IQueryResult); overload; static;
    /// <summary>바뀐 행 수를 아는 문장을 남깁니다.</summary>
    class procedure Done(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      AChanges: Int64); overload; static;
    /// <summary>예외로 끝난 문장을 남깁니다.</summary>
    class procedure Failed(const ASQL: string; const AParams: TArray<TParamValue>; AStarted: Int64;
      const AError: string); static;

    /// <summary>매개변수의 이름·종류·길이. 값은 없습니다.</summary>
    class function DescribeParams(const AParams: TArray<TParamValue>): string; static;
    /// <summary>
    ///   남겨도 되는 문장 — 문자열 리터럴을 <c>'***'</c> 로 바꾸고, 주석을 빼고, 암호를 다루는 문장의 뒷부분을 가립니다.
    /// </summary>
    /// <param name="ALiterals">문장에 있던 문자열 리터럴의 내용(오류 글에서도 가리려고).</param>
    /// <param name="AHasSecret">암호를 다루는 문장이 있는가.</param>
    class function SafeSql(const ASQL: string; out ALiterals: TArray<string>; out AHasSecret: Boolean): string; static;
    /// <summary>글에 든 매개변수 값을 가립니다(데이터베이스가 오류 글에 값을 넣기도 합니다).</summary>
    class function MaskValues(const AText: string; const AParams: TArray<TParamValue>): string; static;

    /// <summary>추적하는가(기본 꺼짐).</summary>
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
