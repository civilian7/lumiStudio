/// <summary>
///   Hiding the password in a connection string — pass through it before putting a connection address into
///   exception text or logs.
/// </summary>
unit Data.Sql.Redact;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  /// <summary>Text that goes where something was hidden.</summary>
  RedactedText = '***';

/// <summary>
///   Replaces passwords of connection addresses and connection strings mixed into text with <c>***</c>. User name,
///   host and database name remain.
/// </summary>
/// <param name="AText">Text in which a connection address may be mixed, such as a log line or exception
/// text.</param>
/// <returns>Text with passwords hidden. Unchanged if there is nothing to hide.</returns>
/// <remarks>
///   What is hidden: the password in a URI's <c>scheme://user:password@host</c> (up to the last <c>@</c> even if
///   the password contains <c>@</c>, <c>:</c> or <c>/</c> as is), and <c>name=value</c> whose name means a
///   password or key (<c>password</c>, <c>pwd</c>, <c>sslpassword</c>, <c>sslkey</c>,
///   <c>key</c>, <c>token</c>, <c>secret</c> and the like, case-insensitive) — up to <c>&amp;</c> if it is a URI
///   query argument, up to <c>;</c> if ODBC style, and values wrapped in
///   <c>{…}</c> or quotes up to the closing position. The same applies if the value is percent-encoded.
///   Warning: a URI within text is considered to end at a space — spaces in a password must be percent-encoded
///   (<c>%20</c>) (the URI <c>TDatabase</c> makes is). For text holding only a connection string,
///   <see cref="RedactConnectionString"/> is more accurate.
/// </remarks>
function RedactConnectionText(const AText: string): string;

/// <summary>
///   Replaces the password of one connection address (URI or ODBC connection string) with <c>***</c>.
/// </summary>
/// <param name="AConnection">String whose whole text is one connection address. Treated as one to the end even if
/// it contains spaces.</param>
function RedactConnectionString(const AConnection: string): string;

/// <summary>
///   Hides the connection's password in the error text received from a failed connection — for the case where a
///   driver puts the connection string or a piece of it into the text.
/// </summary>
/// <param name="AMessage">Error text returned by the driver or database library.</param>
/// <param name="AConnection">Address used for that connection (URI or connection string).</param>
/// <param name="APassword">Password passed separately from the address (an empty string if none).</param>
/// <returns>
///   Text where the places that literally show the secret values in the address (encoded and decoded forms) and
///   <paramref name="APassword"/> are hidden, and which has also passed through
///   <see cref="RedactConnectionText"/>. Values of fewer than three characters are not searched for literally.
/// </returns>
function RedactConnectionError(const AMessage, AConnection: string; const APassword: string = ''): string;

implementation

type
  { 가릴 구간: 1 부터 세는 시작과 길이 }
  TSecretSpan = record
    Start: Integer;
    Count: Integer;
    { URI 의 user:비밀번호@ 자리인가(아니면 이름=값의 값) }
    UserInfo: Boolean;
  end;

const
  { 글자 그대로 찾아 가리는 값의 최소 길이 — 더 짧으면 오류 글의 다른 낱말까지 지운다 }
  MinLiteralLength = 3;

function HexValue(AChar: Char): Integer;
begin
  case AChar of
    '0'..'9': Result := Ord(AChar) - Ord('0');
    'A'..'F': Result := Ord(AChar) - Ord('A') + 10;
    'a'..'f': Result := Ord(AChar) - Ord('a') + 10;
  else
    Result := -1;
  end;
end;

{ %XX 를 푼다(UTF-8). 잘못된 %XX 는 그대로 둔다. }
function PercentDecoded(const AText: string): string;
begin
  if Pos('%', AText) = 0 then
    Exit(AText);

  var LBytes: TBytes;
  var LSource := TEncoding.UTF8.GetBytes(AText);
  SetLength(LBytes, Length(LSource));
  var LCount := 0;
  var I := 0;
  while I < Length(LSource) do
  begin
    if (LSource[I] = Ord('%')) and (I + 2 < Length(LSource)) and (HexValue(Char(LSource[I + 1])) >= 0) and
      (HexValue(Char(LSource[I + 2])) >= 0) then
    begin
      LBytes[LCount] := Byte(HexValue(Char(LSource[I + 1])) * 16 + HexValue(Char(LSource[I + 2])));
      Inc(I, 3);
    end
    else
    begin
      LBytes[LCount] := LSource[I];
      Inc(I);
    end;

    Inc(LCount);
  end;

  SetLength(LBytes, LCount);
  try
    Result := TEncoding.UTF8.GetString(LBytes);
  except
    Result := AText;
  end;
end;

function IsNameChar(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.', '%']);
end;

{ 비밀번호·열쇠를 뜻하는 이름인가: password, pwd, sslpassword, sslkey, key, hexkey, token, client_secret ... }
function IsSecretName(const AName: string): Boolean;
begin
  var LName := PercentDecoded(AName).ToLower.Replace('_', '').Replace('-', '').Replace('.', '');
  Result := LName.Contains('password') or LName.Contains('passwd') or LName.Contains('passphrase') or
    LName.Contains('pwd') or LName.Contains('secret') or LName.Contains('token') or LName.EndsWith('key') or
    (LName = 'pass');
end;

function IsLineEnd(AChar: Char): Boolean;
begin
  Result := (AChar = #10) or (AChar = #13);
end;

// 값이 끝난 다음 자리. AInQuery: URI 의 쿼리 인자(& 까지), 아니면 ODBC 식(; 까지, 중괄호와 따옴표로 감싼 값은 닫는 자리까지).
//   ASecretStart·ASecretStop: 가릴 구간(끝은 다음 자리) — 감싼 값은 중괄호·따옴표를 남기고 그 안만 가린다
//   (가린 글을 다시 거쳐도 같은 결과가 나온다).
function ValueEnd(const AText: string; AStart: Integer; AInQuery: Boolean; out ASecretStart, ASecretStop: Integer): Integer;
begin
  var LLength := Length(AText);
  Result := AStart;
  ASecretStart := AStart;
  ASecretStop := AStart;
  if Result > LLength then
    Exit;

  if AInQuery then
  begin
    while (Result <= LLength) and (AText[Result] > ' ') and (AText[Result] <> '&') and (AText[Result] <> '#') do
      Inc(Result);

    ASecretStop := Result;
    Exit;
  end;

  if AText[Result] = '{' then
  begin
    // ODBC: 닫는 중괄호까지. 값 안의 닫는 중괄호는 두 번 쓴다.
    Inc(Result);
    ASecretStart := Result;
    while (Result <= LLength) and not IsLineEnd(AText[Result]) do
    begin
      if AText[Result] <> '}' then
        Inc(Result)
      else if (Result < LLength) and (AText[Result + 1] = '}') then
        Inc(Result, 2)
      else
      begin
        ASecretStop := Result;
        Inc(Result);
        Exit;
      end;
    end;

    { 닫히지 않았다: 줄 끝까지 }
    ASecretStop := Result;
    Exit;
  end;

  if (AText[Result] = '''') or (AText[Result] = '"') then
  begin
    { 따옴표: 닫는 따옴표까지. 값 안의 따옴표는 두 번 쓰거나 \ 를 앞에 둔다. }
    var LQuote := AText[Result];
    Inc(Result);
    ASecretStart := Result;
    while (Result <= LLength) and not IsLineEnd(AText[Result]) do
    begin
      if (AText[Result] = '\') and (Result < LLength) and not IsLineEnd(AText[Result + 1]) then
        Inc(Result, 2)
      else if AText[Result] <> LQuote then
        Inc(Result)
      else if (Result < LLength) and (AText[Result + 1] = LQuote) then
        Inc(Result, 2)
      else
      begin
        ASecretStop := Result;
        Inc(Result);
        Exit;
      end;
    end;

    { 닫히지 않았다: 줄 끝까지 }
    ASecretStop := Result;
    Exit;
  end;

  while (Result <= LLength) and (AText[Result] <> ';') and not IsLineEnd(AText[Result]) do
    Inc(Result);

  ASecretStop := Result;
end;

procedure AddSpan(var ASpans: TArray<TSecretSpan>; AStart, ACount: Integer; AUserInfo: Boolean);
begin
  if ACount <= 0 then
    Exit;

  var LSpan: TSecretSpan;
  LSpan.Start := AStart;
  LSpan.Count := ACount;
  LSpan.UserInfo := AUserInfo;
  ASpans := ASpans + [LSpan];
end;

{ 이름=값 에서 이름이 비밀번호·열쇠인 값 }
procedure AddNamedValueSpans(const AText: string; var ASpans: TArray<TSecretSpan>);
begin
  var LLength := Length(AText);
  var LAt := 1;
  while LAt <= LLength do
  begin
    if AText[LAt] <> '=' then
    begin
      Inc(LAt);
      Continue;
    end;

    { 이름: = 앞의 공백을 건너 이름 글자가 이어지는 데까지 }
    var LNameEnd := LAt - 1;
    while (LNameEnd >= 1) and (AText[LNameEnd] = ' ') do
      Dec(LNameEnd);

    var LNameStart := LNameEnd + 1;
    while (LNameStart > 1) and IsNameChar(AText[LNameStart - 1]) do
      Dec(LNameStart);

    Inc(LAt);
    if (LNameStart > LNameEnd) or not IsSecretName(Copy(AText, LNameStart, LNameEnd - LNameStart + 1)) then
      Continue;

    var LInQuery := (LNameStart > 1) and ((AText[LNameStart - 1] = '?') or (AText[LNameStart - 1] = '&'));
    var LValueStart := LAt;
    if not LInQuery then
    begin
      while (LValueStart <= LLength) and (AText[LValueStart] = ' ') do
        Inc(LValueStart);
    end;

    var LSecretStart: Integer;
    var LSecretStop: Integer;
    var LValueEnd := ValueEnd(AText, LValueStart, LInQuery, LSecretStart, LSecretStop);
    AddSpan(ASpans, LSecretStart, LSecretStop - LSecretStart, False);
    if LValueEnd > LAt then
      LAt := LValueEnd;
  end;
end;

{ [AStart, AStop) 에서 사용자 정보가 끝나는 @ — 쿼리(?·#) 앞의 마지막 @. AIgnoreQuery 면 구간의 마지막 @. 없으면 0. }
function UserInfoEnd(const AText: string; AStart, AStop: Integer; AIgnoreQuery: Boolean): Integer;
begin
  Result := 0;
  for var I := AStart to AStop - 1 do
  begin
    if AText[I] = '@' then
      Result := I
    else if not AIgnoreQuery and ((AText[I] = '?') or (AText[I] = '#')) then
      Exit;
  end;
end;

{ @ 가 안 보이는데 주소 앞머리가 "이름:숫자 아닌 것" 인가 — host:port 가 아니라 비밀번호가 ?·#·공백에서 잘린 것으로 본다. }
function LooksCutShort(const AText: string; AStart, AStop: Integer): Boolean;
begin
  Result := False;
  var LAt := AStart;

  { IPv6 주소 [::1] 는 건너뛴다 }
  if (LAt < AStop) and (AText[LAt] = '[') then
  begin
    while (LAt < AStop) and (AText[LAt] <> ']') do
      Inc(LAt);
  end;

  while (LAt < AStop) and (AText[LAt] <> ':') do
  begin
    if CharInSet(AText[LAt], ['/', '?', '#']) then
      Exit;
    Inc(LAt);
  end;

  if LAt >= AStop then
    Exit;

  Inc(LAt);
  var LTailStart := LAt;
  while (LAt < AStop) and not CharInSet(AText[LAt], ['/', '?', '#']) do
  begin
    if not CharInSet(AText[LAt], ['0'..'9']) then
      Result := True;
    Inc(LAt);
  end;

  if LAt = LTailStart then
    Result := False;
end;

{ scheme://user:비밀번호@ 의 비밀번호. AWhole: 글 전체가 주소 하나(공백에서 끊지 않는다). }
procedure AddUserInfoSpans(const AText: string; AWhole: Boolean; var ASpans: TArray<TSecretSpan>);
begin
  var LLength := Length(AText);
  var LFrom := 1;
  while True do
  begin
    var LMark := Pos('://', AText, LFrom);
    if LMark = 0 then
      Break;

    LFrom := LMark + 3;
    if (LMark = 1) or not CharInSet(AText[LMark - 1], ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) then
      Continue;

    var LStart := LMark + 3;
    var LLineEnd := LStart;
    while (LLineEnd <= LLength) and not IsLineEnd(AText[LLineEnd]) do
      Inc(LLineEnd);

    var LTokenEnd := LStart;
    while (LTokenEnd < LLineEnd) and (AText[LTokenEnd] > ' ') do
      Inc(LTokenEnd);

    if AWhole then
    begin
      LLineEnd := LLength + 1;
      LTokenEnd := LLength + 1;
    end;

    var LAtSign := UserInfoEnd(AText, LStart, LTokenEnd, False);
    if (LAtSign = 0) and LooksCutShort(AText, LStart, LTokenEnd) then
      LAtSign := UserInfoEnd(AText, LStart, LLineEnd, True);

    if LAtSign = 0 then
      Continue;

    var LColon := LStart;
    while (LColon < LAtSign) and (AText[LColon] <> ':') do
      Inc(LColon);

    if LColon < LAtSign then
      AddSpan(ASpans, LColon + 1, LAtSign - LColon - 1, True);

    LFrom := LAtSign + 1;
  end;
end;

{ 가릴 구간을 시작 순서로, 겹치는 것은 합쳐서 돌려준다. }
function SecretSpans(const AText: string; AWhole: Boolean): TArray<TSecretSpan>;
begin
  var LSpans: TArray<TSecretSpan> := [];
  AddNamedValueSpans(AText, LSpans);

  { 주의: 사용자 정보는 이름=값을 지운 글에서 찾는다 — 값에 든 @ 를 사용자 정보의 끝으로 잘못 보면
    (Server=tcp:h;PWD=p@ss) 그 값의 뒷부분이 남는다. 자리는 그대로 두려고 같은 길이의 글자로 채운다. }
  var LMasked := AText;
  for var I := 0 to High(LSpans) do
  begin
    for var J := LSpans[I].Start to LSpans[I].Start + LSpans[I].Count - 1 do
      LMasked[J] := 'x';
  end;

  AddUserInfoSpans(LMasked, AWhole, LSpans);

  { 시작 순서로(몇 개뿐이다) }
  for var I := 1 to High(LSpans) do
  begin
    var LSpan := LSpans[I];
    var J := I - 1;
    while (J >= 0) and (LSpans[J].Start > LSpan.Start) do
    begin
      LSpans[J + 1] := LSpans[J];
      Dec(J);
    end;

    LSpans[J + 1] := LSpan;
  end;

  Result := [];
  for var I := 0 to High(LSpans) do
  begin
    var LLast := High(Result);
    if (LLast >= 0) and (LSpans[I].Start <= Result[LLast].Start + Result[LLast].Count) then
    begin
      var LStop := LSpans[I].Start + LSpans[I].Count;
      if LStop > Result[LLast].Start + Result[LLast].Count then
        Result[LLast].Count := LStop - Result[LLast].Start;
      Result[LLast].UserInfo := Result[LLast].UserInfo or LSpans[I].UserInfo;
    end
    else
      Result := Result + [LSpans[I]];
  end;
end;

function Redacted(const AText: string; AWhole: Boolean): string;
begin
  var LSpans := SecretSpans(AText, AWhole);
  if Length(LSpans) = 0 then
    Exit(AText);

  var LBuilder := TStringBuilder.Create;
  try
    var LAt := 1;
    for var I := 0 to High(LSpans) do
    begin
      LBuilder.Append(Copy(AText, LAt, LSpans[I].Start - LAt)).Append(RedactedText);
      LAt := LSpans[I].Start + LSpans[I].Count;
    end;

    LBuilder.Append(Copy(AText, LAt, MaxInt));
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function RedactConnectionText(const AText: string): string;
begin
  Result := Redacted(AText, False);
end;

function RedactConnectionString(const AConnection: string): string;
begin
  Result := Redacted(AConnection, True);
end;

procedure AddLiteral(var ALiterals: TArray<string>; const AValue: string);
begin
  if (Length(AValue) < MinLiteralLength) or (AValue = RedactedText) then
    Exit;

  for var I := 0 to High(ALiterals) do
  begin
    if ALiterals[I] = AValue then
      Exit;
  end;

  ALiterals := ALiterals + [AValue];
end;

// 값 하나의 여러 꼴: 그대로, %XX 를 푼 것, 겹쳐 쓴 닫는 중괄호·따옴표를 하나로 한 것
procedure AddLiteralForms(var ALiterals: TArray<string>; const AValue: string);
begin
  AddLiteral(ALiterals, AValue);
  AddLiteral(ALiterals, PercentDecoded(AValue));
  AddLiteral(ALiterals, AValue.Replace('}}', '}'));
  AddLiteral(ALiterals, AValue.Replace('''''', ''''));
end;

function RedactConnectionError(const AMessage, AConnection: string; const APassword: string): string;
begin
  Result := AMessage;
  if Result = '' then
    Exit;

  var LLiterals: TArray<string> := [];
  AddLiteral(LLiterals, APassword);

  for var LSpan in SecretSpans(AConnection, True) do
  begin
    var LValue := Copy(AConnection, LSpan.Start, LSpan.Count);
    AddLiteralForms(LLiterals, LValue);

    { 주의: 비밀번호에 @·/·: 가 그대로 들어 있으면 드라이버는 주소를 다르게 끊어 읽고, 그 조각을 호스트 이름이나
      포트로 여겨 오류 글에 넣는다("could not translate host name …") — 조각도 가린다. }
    if LSpan.UserInfo then
    begin
      for var LPiece in LValue.Split(['@', '/', ':', '?', '#']) do
        AddLiteralForms(LLiterals, LPiece);
    end;
  end;

  { 긴 것부터: 짧은 조각이 긴 값의 일부를 먼저 지우면 나머지가 남는다 }
  for var I := 1 to High(LLiterals) do
  begin
    var LLiteral := LLiterals[I];
    var J := I - 1;
    while (J >= 0) and (Length(LLiterals[J]) < Length(LLiteral)) do
    begin
      LLiterals[J + 1] := LLiterals[J];
      Dec(J);
    end;

    LLiterals[J + 1] := LLiteral;
  end;

  for var I := 0 to High(LLiterals) do
    Result := Result.Replace(LLiterals[I], RedactedText);

  Result := RedactConnectionText(Result);
end;

end.
