/// <summary>
///   이메일 주소의 형식 검사와 정규화. 컨트롤 없이 값만 다룬다.
/// </summary>
/// <remarks>
///   입력 칸의 <c>Rule := 'email'</c>(<c>System.ValidationRules</c>)이 이것으로 판정한다.
/// </remarks>
unit System.EmailAddress;

interface

{$REGION '이메일'}
/// <summary>이메일 주소가 형식상 올바른지 검사합니다.</summary>
/// <param name="AValue">주소.</param>
/// <returns>형식이 맞으면 True.</returns>
/// <remarks>
///   주의: <b>RFC 5322 를 그대로 구현하지 않는다.</b> 그 문법은 따옴표 붙은 로컬파트·주석·
///   IP 리터럴까지 허용해 <b>정규식으로 쓰면 아무도 못 읽는 물건</b>이 되는데, 실무에서
///   그런 주소는 들어오지 않는다. 여기서는 <b>실제로 쓰이는 모양</b>만 통과시킨다:
///   로컬파트에 공백·제어 문자·특수 문자(<c>( ) &lt; &gt; , ; : \ " [ ]</c>)·연속 점·양끝 점이 없고,
///   도메인에 점이 하나 이상 있으며 각 라벨이
///   비어 있지 않고 하이픈으로 시작·끝나지 않을 것.
///   <para>주의: <b>보낼 수 있는 주소라는 뜻은 아니다</b> — 그것은 실제로 보내 봐야 안다.</para>
/// </remarks>
function IsValidEmail(const AValue: string): Boolean;

/// <summary>이메일 주소를 정규화합니다(공백 제거 + 도메인 소문자).</summary>
/// <param name="AValue">주소.</param>
/// <returns>정규화된 주소.</returns>
/// <remarks>
///   주의: <b>로컬파트는 소문자로 만들지 않는다</b> — RFC 상 로컬파트는 <b>대소문자를 구분</b>한다.
///   대부분의 서비스가 구분하지 않을 뿐이고, 그 관행에 기대어 값을 바꾸면 구분하는
///   서버에서 로그인이 안 된다. 도메인만 소문자로 만든다.
/// </remarks>
function NormalizeEmail(const AValue: string): string;
{$ENDREGION}

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Character;
{$ENDREGION}

{$REGION '이메일'}
/// <summary>도메인 라벨 하나가 쓸 만한지.</summary>
function IsValidDomainLabel(const ALabel: string): Boolean;
begin
  Result := False;

  if (ALabel = '') or (Length(ALabel) > 63) then
  begin
    Exit;
  end;

  if (ALabel[Low(string)] = '-') or (ALabel[High(ALabel)] = '-') then
  begin
    Exit;
  end;

  for var I := Low(string) to High(ALabel) do
  begin
    var LCh := ALabel[I];
    if not (LCh.IsLetterOrDigit or (LCh = '-')) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

function IsValidEmail(const AValue: string): Boolean;
begin
  Result := False;

  var LText := AValue.Trim;
  if (LText = '') or (Length(LText) > 254) then
  begin
    Exit;
  end;

  var LAt := LText.LastIndexOf('@');
  if LAt <= 0 then
  begin
    Exit;
  end;

  var LLocal := LText.Substring(0, LAt);
  var LDomain := LText.Substring(LAt + 1);

  { 로컬파트 — 공백·연속 점·양끝 점을 막는다. }
  if (LLocal = '') or (Length(LLocal) > 64) then
  begin
    Exit;
  end;

  if LLocal.StartsWith('.') or LLocal.EndsWith('.') or LLocal.Contains('..') then
  begin
    Exit;
  end;

  { 주의: 제어 문자와 따옴표 없는 로컬파트에 못 오는 특수 문자(RFC 5322 specials)도 막는다 — 「a,b@x.com」 이
    통과하면 받는 쪽이 To 머리글에 넣을 때 주소 둘로 갈라지고, 제어 문자는 머리글을 깨뜨린다. }
  for var I := Low(string) to High(LLocal) do
  begin
    var LCh := LLocal[I];
    if LCh.IsWhiteSpace or LCh.IsControl or (Ord(LCh) = 127) or
       CharInSet(LCh, ['@', '(', ')', '<', '>', ',', ';', ':', '\', '"', '[', ']']) then
    begin
      Exit;
    end;
  end;

  { 도메인 — 점이 하나 이상, 각 라벨이 성립할 것. }
  if not LDomain.Contains('.') then
  begin
    Exit;
  end;

  var LLabels := LDomain.Split(['.']);
  for var LLabel in LLabels do
  begin
    if not IsValidDomainLabel(LLabel) then
    begin
      Exit;
    end;
  end;

  { 최상위 라벨은 숫자로만 되어 있을 수 없다. }
  var LTld := LLabels[High(LLabels)];
  if Length(LTld) < 2 then
  begin
    Exit;
  end;

  for var I := Low(string) to High(LTld) do
  begin
    if LTld[I].IsDigit then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

function NormalizeEmail(const AValue: string): string;
begin
  Result := AValue.Trim;

  var LAt := Result.LastIndexOf('@');
  if LAt <= 0 then
  begin
    Exit;
  end;

  { 주의: 로컬파트는 그대로 둔다 — RFC 상 대소문자를 구분한다. 도메인만 내린다. }
  Result := Result.Substring(0, LAt + 1) + Result.Substring(LAt + 1).ToLower;
end;
{$ENDREGION}

end.
