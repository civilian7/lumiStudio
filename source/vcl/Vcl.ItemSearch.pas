/// <summary>항목을 글자로 찾기 — 목록·콤보·리스트 뷰가 같은 규칙을 쓴다(Win32 의 LB_FINDSTRING·CB_FINDSTRING).</summary>
unit Vcl.ItemSearch;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>
///   <c>AStart</c> 다음 항목부터 한 바퀴 돌아 찾는다(-1 이면 처음부터). 대소문자를 가리지 않는다. 없으면 -1.
/// </summary>
/// <param name="AExact">True 면 전체가 같아야 하고, False 면 그 글자로 시작하면 된다.</param>
function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Win32.Globalization;
{$ENDREGION}

function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;
begin
  if (AStart < -1) or (AStart >= ACount) then
    AStart := -1;
  var LSought := Length(AText);
  for var I := 1 to ACount do
  begin
    Result := (AStart + I) mod ACount;
    var LText := AGetText(Result);
    if (Length(LText) < LSought) or (AExact and (Length(LText) <> LSought)) then
      Continue;
    { SameText·StartsWith 는 A..Z 의 대소문자만 같게 본다 — Win32 의 목록은 É 와 é 도 같다.
      주의: 대소문자 인자는 1 이어야 한다 — True(-1)는 이 함수가 거절한다(0, ERROR_INVALID_PARAMETER). }
    if CompareStringOrdinal(PWideChar(LText), LSought, PWideChar(AText), LSought, BOOL(1)) = CSTR_EQUAL then
      Exit;
  end;
  Result := -1;
end;

end.
