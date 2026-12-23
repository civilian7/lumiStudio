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

function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;
begin
  if (AStart < -1) or (AStart >= ACount) then
    AStart := -1;
  for var I := 1 to ACount do
  begin
    Result := (AStart + I) mod ACount;
    var LText := AGetText(Result);
    if if AExact then SameText(LText, AText) else LText.StartsWith(AText, True) then
      Exit;
  end;
  Result := -1;
end;

end.
