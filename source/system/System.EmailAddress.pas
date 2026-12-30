/// <summary>
///   Format check and normalization of email addresses. Works on values only, without controls.
/// </summary>
/// <remarks>
///   An input box's <c>Rule := 'email'</c> (<c>System.ValidationRules</c>) judges with this.
/// </remarks>
unit System.EmailAddress;

interface

{$REGION '이메일'}
/// <summary>Checks whether an email address is well formed.</summary>
/// <param name="AValue">The address.</param>
/// <returns>True if the format is right.</returns>
/// <remarks>
///   Warning: this does not implement RFC 5322 as is. That grammar allows even quoted local parts, comments and
///   IP literals, which written as a regular expression becomes something nobody can read, while such addresses
///   do not show up in practice. Only the forms actually used pass here: the local part has no spaces, control
///   characters, special characters (<c>( ) &lt; &gt; , ; : \ " [ ]</c>), consecutive dots or leading or trailing dots,
///   and the domain has at least one dot with each label non-empty and not starting or ending with a hyphen.
///   <para>Warning: this does not mean the address can be sent to; only actually sending tells.</para>
/// </remarks>
function IsValidEmail(const AValue: string): Boolean;

/// <summary>Normalizes an email address (trims spaces and lowercases the domain).</summary>
/// <param name="AValue">The address.</param>
/// <returns>The normalized address.</returns>
/// <remarks>
///   Warning: the local part is not lowercased: by RFC the local part is case-sensitive.
///   It is only that most services do not distinguish, and relying on that practice to change the value breaks login
///   on servers that do. Only the domain is lowercased.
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
